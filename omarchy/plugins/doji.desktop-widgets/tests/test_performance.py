"""Regression checks for both independently deployed agent-status bridges."""
import importlib.util
import json
import os
from pathlib import Path
import tempfile
import time
import unittest
from unittest.mock import patch

PLUGIN = Path(__file__).resolve().parents[1]
# Prefer vendored sources in this dotfiles checkout; never follow the saved
# absolute deployment symlinks back into a contributor's live configuration.
VENDORED_NOTCH = PLUGIN.parent / 'touchbar-coding.agent/omarchy/agent-status-poller.py'
DEPLOYED_NOTCH = Path.home() / '.config/quickshell/bar/variants/V3/modules/agent-status-poller.py'
POLLERS = [PLUGIN / 'agent-status-poller.py',
           VENDORED_NOTCH if VENDORED_NOTCH.exists() else DEPLOYED_NOTCH]


class PollerPerformanceTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.home = Path(self.temp.name)
        self.modules = []
        for i, path in enumerate(POLLERS):
            spec = importlib.util.spec_from_file_location(f'poller_{i}', path)
            module = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(module)
            module.HOME = self.home
            self.modules.append(module)

    def transcript(self, name='session'):
        p = self.home / f'.codex/sessions/2026/12/12/{name}.jsonl'
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(json.dumps({'type': 'event_msg', 'payload': {'type': 'task_started'}}) + '\n')
        return p

    def test_discovery_reuses_listing_but_live_content_is_not_cached(self):
        p = self.transcript()
        now = time.time()
        for m in self.modules:
            with self.subTest(poller=m.__name__), patch.object(m.time, 'monotonic', return_value=100):
                first = m.read_codex_transcripts(now)
                self.assertEqual(first[0]['state'], 'working')
                with patch.object(Path, 'glob', side_effect=AssertionError('walked history again')):
                    p.write_text(json.dumps({'type': 'event_msg', 'payload': {'type': 'task_complete'}}) + '\n')
                    os.utime(p, (now + 1, now + 1))
                    self.assertEqual(m.read_codex_transcripts(now + 1)[0]['state'], 'done')
            # Restore the working fixture for the second deployed copy.
            p.write_text(json.dumps({'type': 'event_msg', 'payload': {'type': 'task_started'}}) + '\n')

    def test_new_and_resumed_sessions_appear_after_discovery_interval(self):
        p = self.transcript('old')
        now = time.time()
        os.utime(p, (now - 1000, now - 1000))
        for m in self.modules:
            with self.subTest(poller=m.__name__):
                with patch.object(m.time, 'monotonic', return_value=100):
                    self.assertEqual(m.recent_transcript_paths(p.parent, '*.jsonl', now), [])
                os.utime(p, (now, now))
                with patch.object(m.time, 'monotonic', return_value=101):
                    self.assertEqual(m.recent_transcript_paths(p.parent, '*.jsonl', now), [])
                with patch.object(m.time, 'monotonic', return_value=106):
                    self.assertEqual(m.recent_transcript_paths(p.parent, '*.jsonl', now), [p])
                p.unlink()
                with patch.object(m.time, 'monotonic', return_value=112):
                    self.assertEqual(m.recent_transcript_paths(p.parent, '*.jsonl', now), [])
                p = self.transcript('old')
                os.utime(p, (now - 1000, now - 1000))

    def test_stale_parse_cache_is_pruned_and_missing_roots_are_safe(self):
        for m in self.modules:
            with self.subTest(poller=m.__name__):
                m._transcript_cache['deleted'] = (time.time() - 601, 20, {})
                self.assertEqual(m.read_sessions(time.time()), [])
                self.assertNotIn('deleted', m._transcript_cache)
                self.assertEqual(m.recent_transcript_paths(self.home / 'missing', '**/*.jsonl', time.time()), [])

    def test_antigravity_session_identity_is_preserved(self):
        p = self.home / '.gemini/antigravity/brain/conversation-id/.system_generated/logs/transcript.jsonl'
        p.parent.mkdir(parents=True)
        p.write_text('{"type":"USER_INPUT"}\n')
        for m in self.modules:
            with self.subTest(poller=m.__name__):
                sessions = m.read_antigravity_transcripts(time.time())
                self.assertEqual(sessions[0]['id'], 'conversation-id')
                self.assertEqual(sessions[0]['state'], 'working')

    def test_claude_reader_keeps_multiple_projects(self):
        for project in ('one', 'two'):
            p = self.home / f'.claude/projects/{project}/{project}.jsonl'
            p.parent.mkdir(parents=True)
            p.write_text('{"type":"user","message":{"content":"hello"}}\n')
        for m in self.modules:
            with self.subTest(poller=m.__name__):
                self.assertEqual({s['id'] for s in m.read_claude_transcripts(time.time())}, {'one', 'two'})


if __name__ == '__main__':
    unittest.main()
