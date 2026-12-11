#!/usr/bin/env python3
"""
Lightweight, zero-dependency coding-agent status poller for Omarchy Rise Bar V3.
Monitors hooks, JSONL transcripts (Antigravity, Claude Code, Codex, Cursor),
T3 Code SQLite (v2/v1), and OpenCode SQLite using (mtime, size) caching.
Emits a single JSON line to stdout only when state changes (or --once for testing).
"""

import argparse
import datetime
import json
import math
import os
import re
import sqlite3
import sys
import time
from pathlib import Path

HOME = Path.home()
DONE_HOLD = 60.0
STALE_WORKING = 180.0
STALE_WAITING = 600.0
POLL_INTERVAL = 1.0
DEFAULT_TODO_DIR = Path(os.environ.get("MASCOT_TODO_DIR") or (HOME / "Documents/Vault/to-do")).expanduser()
TODO_SCAN_INTERVAL = 5.0
TODO_MAX_ITEMS = 20
TODO_MAX_CHARS = 120

_DATE_NOTE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}\.md$")
_TODO_OPEN_RE = re.compile(r"^\s*[-*]\s*\[\s\]\s+(.+)$")
_TODO_DONE_RE = re.compile(r"^\s*[-*]\s*\[[xX]\]\s+")
_MD_LINK_RE = re.compile(r"\[([^\]]+)\]\([^)]+\)")
_WIKI_LINK_RE = re.compile(r"\[\[(?:[^|\]]+\|)?([^\]]+)\]\]")
_MD_STYLE_RE = re.compile(r"(\*\*|__|~~|`|\*)")

SPINNER_VERBS = [
    "Forging", "Brewing", "Crafting", "Orbiting", "Thinking",
    "Hatching", "Tinkering", "Wrangling", "Pondering", "Simmering",
]

_transcript_cache = {}
_sqlite_cache = {}
_todo_cache = {"checked_at": 0.0, "dir": None, "path": None, "stamp": None, "items": [], "all_done": False}


# Discovery is slower than live status: keep polling known recent transcripts
# every second, but walk historical directories only once per five seconds.
# New/resumed sessions without hooks appear within DISCOVERY_INTERVAL.
DISCOVERY_INTERVAL = 5.0
_discovery_cache = {}


def recent_transcript_paths(root, pattern, now):
    key = (str(root), pattern)
    tick = time.monotonic()
    cached = _discovery_cache.get(key)
    if cached is not None and tick - cached[0] < DISCOVERY_INTERVAL:
        return cached[1]
    recent = []
    try:
        for path in root.glob(pattern):
            try:
                if now - path.stat().st_mtime < 600:
                    recent.append(path)
            except OSError:
                continue
    except OSError:
        pass
    _discovery_cache[key] = (tick, recent)
    return recent


def parse_iso(ts):
    if not ts or not isinstance(ts, str):
        return None
    try:
        s = ts.strip()
        if s.endswith("Z"):
            s = s[:-1] + "+00:00"
        return datetime.datetime.fromisoformat(s).timestamp()
    except Exception:
        return None


def parse_t3_ts(raw):
    if not raw:
        return None
    s = str(raw).strip()
    if not s:
        return None
    try:
        num = float(s)
        return num / 1000.0 if num > 10_000_000_000 else num
    except ValueError:
        return parse_iso(s)


def read_tail_lines(path, size, max_bytes=65536):
    try:
        with open(path, "rb") as fh:
            if size > max_bytes:
                fh.seek(size - max_bytes)
                data = fh.read(max_bytes)
                nl = data.find(b"\n")
                if nl >= 0:
                    data = data[nl + 1:]
            else:
                data = fh.read()
        return [line for line in data.splitlines() if line.strip()]
    except OSError:
        return []


def safe_str(val, limit=48):
    if not isinstance(val, str):
        return ""
    cleaned = "".join(ch for ch in val if ch.isprintable() and ch not in "<>&")
    return cleaned.strip()[:limit]


def read_hook_sessions(now):
    sessions = {}
    hook_dirs = [
        (HOME / ".gemini/antigravitybar/sessions", "gemini"),
        (HOME / ".claude/claudebar/sessions", "claude"),
    ]
    for hdir, agent in hook_dirs:
        if not hdir.is_dir():
            continue
        try:
            entries = list(hdir.iterdir())
        except OSError:
            continue
        for p in entries:
            if p.name.startswith(".") or not p.is_file():
                continue
            try:
                parts = p.read_text(encoding="utf-8", errors="ignore").strip().split(None, 4)
                if len(parts) < 4:
                    continue
                state = parts[0]
                since = float(parts[1])
                work_start = float(parts[2])
                updated = float(parts[3])
                tool = safe_str(parts[4] if len(parts) > 4 else "")
            except Exception:
                continue
            if now - updated > 12 * 3600:
                continue
            if state == "working" and now - updated > STALE_WORKING:
                state = "idle"
            elif state == "waiting" and now - updated > STALE_WAITING:
                state = "idle"
            sessions[p.name] = {
                "id": p.name, "state": state, "since": since,
                "workStart": work_start, "updated": updated,
                "tool": tool, "agent": agent,
                "completedAt": since if state == "done" else None,
            }
    return sessions


def read_antigravity_transcripts(now):
    out = []
    gemini = HOME / ".gemini"
    for product in ("antigravity-cli", "antigravity", "antigravity-ide"):
        brain = gemini / product / "brain"
        if not brain.is_dir():
            continue
        for t_path in recent_transcript_paths(brain, "*/.system_generated/logs/transcript.jsonl", now):
            conv = t_path.parents[2]
            try:
                st = t_path.stat()
            except OSError:
                continue
            mtime = st.st_mtime
            if now - mtime >= 600:
                continue
            key = str(t_path)
            cached = _transcript_cache.get(key)
            if cached and cached[0] == mtime and cached[1] == st.st_size:
                sess = dict(cached[2])
                if sess["state"] == "working" and now - mtime > STALE_WORKING:
                    sess["state"] = "idle"
                if sess["state"] == "waiting" and now - mtime > STALE_WAITING:
                    sess["state"] = "idle"
                out.append(sess)
                continue

            last_obj = None
            last_user_start = mtime
            for raw in read_tail_lines(key, st.st_size):
                try:
                    obj = json.loads(raw)
                except Exception:
                    continue
                if not isinstance(obj, dict):
                    continue
                last_obj = obj
                if obj.get("type") == "USER_INPUT":
                    ts = parse_iso(obj.get("created_at"))
                    if ts:
                        last_user_start = ts
            if not last_obj:
                continue
            ev_type = last_obj.get("type", "")
            state = "idle"
            tool = ""
            since = parse_iso(last_obj.get("created_at")) or mtime
            if ev_type == "USER_INPUT":
                state = "working" if (now - mtime < 120) else "idle"
            elif ev_type == "PLANNER_RESPONSE":
                calls = last_obj.get("tool_calls")
                if isinstance(calls, list) and calls:
                    tool = safe_str(calls[-1].get("name", "") if isinstance(calls[-1], dict) else "")
                    if tool in ("ask_question", "notify_user"):
                        state = "waiting"
                    elif now - mtime < STALE_WORKING:
                        state = "working"
                else:
                    state = "done"
            elif ev_type == "GENERIC":
                state = "working" if (now - mtime < 120) else "idle"

            sess = {
                "id": conv.name, "state": state,
                "since": mtime if state == "done" else since,
                "workStart": last_user_start, "updated": mtime,
                "tool": tool, "agent": "gemini",
                "completedAt": parse_iso(last_obj.get("created_at")) if state == "done" else None,
            }
            _transcript_cache[key] = (mtime, st.st_size, sess)
            out.append(sess)
    return out


def read_claude_transcripts(now):
    out = []
    root = HOME / ".claude/projects"
    if not root.is_dir():
        return out
    for item in recent_transcript_paths(root, "*/*.jsonl", now):
        try:
            st = item.stat()
        except OSError:
            continue
        mtime = st.st_mtime
        if now - mtime >= 600:
            continue
        key = str(item)
        cached = _transcript_cache.get(key)
        if cached and cached[0] == mtime and cached[1] == st.st_size:
            sess = dict(cached[2])
            if sess["state"] == "working" and now - mtime > STALE_WORKING:
                sess["state"] = "idle"
            out.append(sess)
            continue
        last_obj = None
        last_user = mtime
        for raw in read_tail_lines(key, st.st_size):
            try:
                obj = json.loads(raw)
            except Exception:
                continue
            if not isinstance(obj, dict) or obj.get("isSidechain") is True:
                continue
            t = obj.get("type")
            if t in ("user", "assistant"):
                last_obj = obj
            if t == "user":
                msg = obj.get("message")
                if isinstance(msg, dict) and isinstance(msg.get("content"), str):
                    ts = parse_iso(obj.get("timestamp"))
                    if ts:
                        last_user = ts
        if not last_obj:
            continue
        t = last_obj.get("type")
        state = "idle"
        tool = ""
        if t == "user":
            state = "working" if (now - mtime < 120) else "idle"
        elif t == "assistant":
            msg = last_obj.get("message") or {}
            content = msg.get("content") if isinstance(msg, dict) else None
            tool_use = None
            if isinstance(content, list):
                for block in content:
                    if isinstance(block, dict) and block.get("type") == "tool_use":
                        tool_use = block
            if tool_use:
                tool = safe_str(tool_use.get("name", ""))
                state = "working" if (now - mtime < STALE_WORKING) else "idle"
            else:
                state = "done"
        final_message = last_obj.get("message")
        completed_at = None
        if state == "done" and isinstance(final_message, dict) and final_message.get("stop_reason") == "end_turn":
            completed_at = parse_iso(last_obj.get("timestamp"))
        sess = {
            "id": item.stem, "state": state, "since": mtime,
            "workStart": last_user, "updated": mtime,
            "tool": tool, "agent": "claude",
            "completedAt": completed_at,
        }
        _transcript_cache[key] = (mtime, st.st_size, sess)
        out.append(sess)
    return out


def read_codex_transcripts(now):
    out = []
    root = HOME / ".codex/sessions"
    if not root.is_dir():
        return out
    for item in recent_transcript_paths(root, "**/*.jsonl", now):
        try:
            st = item.stat()
        except OSError:
            continue
        mtime = st.st_mtime
        if now - mtime >= 600:
            continue
        key = str(item)
        cached = _transcript_cache.get(key)
        if cached and cached[0] == mtime and cached[1] == st.st_size:
            sess = dict(cached[2])
            if sess["state"] == "working" and now - mtime > STALE_WORKING:
                sess["state"] = "idle"
            out.append(sess)
            continue
        state = "idle"
        tool = ""
        last_user = mtime
        completed_at = None
        for raw in read_tail_lines(key, st.st_size):
            try:
                obj = json.loads(raw)
            except Exception:
                continue
            if not isinstance(obj, dict):
                continue
            t = obj.get("type")
            payload = obj.get("payload") if isinstance(obj.get("payload"), dict) else {}
            pt = payload.get("type")
            if (t == "event_msg" and pt in ("user_message", "task_started", "turn_started")) or (
                t == "response_item" and pt == "message" and payload.get("role") == "user"
            ):
                ts = parse_iso(obj.get("timestamp"))
                if ts:
                    last_user = ts
                state = "working" if (now - mtime < 120) else "idle"
                tool = ""
                completed_at = None
            elif t == "response_item" and pt in ("function_call", "custom_tool_call"):
                tool = safe_str(payload.get("name", ""))
                state = "working" if (now - mtime < STALE_WORKING) else "idle"
            elif (t == "response_item" and pt in ("function_call_output", "custom_tool_call_output", "reasoning")) or (
                t == "event_msg" and pt == "item_completed"
            ):
                tool = ""
                state = "working" if (now - mtime < 120) else "idle"
            elif (t == "event_msg" and pt in ("agent_message", "task_complete", "turn_complete")) or (
                t == "response_item" and pt == "message" and payload.get("role") == "assistant"
            ):
                tool = ""
                state = "done"
                if t == "event_msg" and pt in ("task_complete", "turn_complete"):
                    completed_at = completed_at or parse_iso(obj.get("timestamp"))
            elif t == "event_msg" and pt == "turn_aborted":
                tool = ""
                state = "idle"
                completed_at = None
        sess = {
            "id": item.stem, "state": state, "since": mtime,
            "workStart": last_user, "updated": mtime,
            "tool": tool, "agent": "codex",
            "completedAt": completed_at,
        }
        _transcript_cache[key] = (mtime, st.st_size, sess)
        out.append(sess)
    return out


def agent_from_t3(raw):
    s = (raw or "").lower()
    if "claude" in s or "anthropic" in s:
        return "claude"
    if "codex" in s or "openai" in s or "gpt" in s:
        return "codex"
    if "gemini" in s or "antigravity" in s or "neon" in s:
        return "gemini"
    return "claude"


def read_t3_sessions(now):
    candidates = [
        HOME / ".t3/userdata/statev2.sqlite",
        HOME / ".t3/userdata/state.sqlite",
        HOME / ".config/t3code-v2/userdata/statev2.sqlite",
    ]
    out = []
    for db_path in candidates:
        if not db_path.is_file():
            continue
        wal = Path(str(db_path) + "-wal")
        try:
            st = db_path.stat()
            wst = wal.stat() if wal.is_file() else None
        except OSError:
            continue
        mtime = max(st.st_mtime, wst.st_mtime if wst else 0)
        if now - mtime >= 600:
            continue
        stamp = (mtime, st.st_size + (wst.st_size if wst else 0))
        key = str(db_path)
        cached = _sqlite_cache.get(key)
        if cached and cached[0] == stamp:
            for s in cached[1]:
                sc = dict(s)
                if sc["state"] == "working" and now - sc["updated"] > 300:
                    sc["state"] = "idle"
                if sc["state"] == "waiting" and now - sc["updated"] > 600:
                    sc["state"] = "idle"
                if now - sc["updated"] < 600:
                    out.append(sc)
            break

        found = []
        conn = None
        try:
            conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True, timeout=0.05)
            cur = conn.cursor()
            tables = {r[0] for r in cur.execute("SELECT name FROM sqlite_master WHERE type='table'")}
            if "orchestration_v2_projection_runs" in tables:
                cols = {r[1] for r in cur.execute("PRAGMA table_info(orchestration_v2_projection_runs)")}
                if "thread_id" in cols and "status" in cols:
                    order_col = "ordinal" if "ordinal" in cols else "rowid"
                    sql = f"""
                        WITH latest AS (
                            SELECT r1.* FROM orchestration_v2_projection_runs r1
                            WHERE r1.{order_col} = (
                                SELECT MAX(r2.{order_col}) FROM orchestration_v2_projection_runs r2
                                WHERE r2.thread_id = r1.thread_id
                            )
                        )
                        SELECT thread_id, COALESCE(status,''), COALESCE(provider,''),
                               {'COALESCE(CAST(requested_at AS TEXT), "")' if 'requested_at' in cols else '""'},
                               {'COALESCE(CAST(completed_at AS TEXT), "")' if 'completed_at' in cols else '""'}
                        FROM latest
                    """
                    for tid, status, prov, req_at, comp_at in cur.execute(sql):
                        st_low = (status or "").lower()
                        req_ts = parse_t3_ts(req_at)
                        comp_ts = parse_t3_ts(comp_at)
                        eff = max(comp_ts or 0, req_ts or 0) or mtime
                        if now - eff >= 600:
                            continue
                        if st_low in ("waiting",) or "approval" in st_low or "input" in st_low:
                            state = "waiting"
                        elif st_low in ("running", "working", "streaming", "in_progress", "pending", "queued", "starting"):
                            state = "working" if (now - eff < 300) else "idle"
                        elif st_low in ("ready", "completed", "done", "succeeded"):
                            done_at = comp_ts or eff
                            state = "done" if (now - done_at < DONE_HOLD) else "idle"
                        else:
                            state = "idle"
                        found.append({
                            "id": f"t3:{tid}", "state": state,
                            "since": (comp_ts or eff) if state == "done" else (req_ts or eff),
                            "workStart": req_ts or eff, "updated": eff,
                            "tool": "", "agent": agent_from_t3(prov),
                            "completionAgent": "t3",
                            "completedAt": comp_ts if state == "done" else None,
                        })
        except Exception:
            pass
        finally:
            if conn:
                conn.close()
        _sqlite_cache[key] = (stamp, found)
        out.extend(found)
        break
    return out


def clean_todo_text(raw):
    s = _WIKI_LINK_RE.sub(r"\1", raw)
    s = _MD_LINK_RE.sub(r"\1", s)
    s = _MD_STYLE_RE.sub("", s)
    s = safe_str(" ".join(s.split()), limit=10_000)
    if len(s) <= TODO_MAX_CHARS:
        return s
    # The notch marquee shows the whole string, so never end mid-word.
    cut = s[:TODO_MAX_CHARS - 1]
    if " " in cut:
        cut = cut[:cut.rindex(" ")]
    return cut.rstrip(" ,;:-") + "…"


def find_active_todo_file(todo_dir):
    if not todo_dir or not todo_dir.is_dir():
        return None
    today_file = todo_dir / f"{datetime.date.today().isoformat()}.md"
    if today_file.is_file():
        return today_file
    try:
        md_files = [
            p for p in todo_dir.iterdir()
            if p.is_file() and p.suffix.lower() == ".md" and not p.name.startswith(".")
        ]
    except OSError:
        return None
    if not md_files:
        return None
    dated = [p for p in md_files if _DATE_NOTE_RE.match(p.name)]
    if dated:
        return max(dated, key=lambda p: p.name)
    try:
        return max(md_files, key=lambda p: p.stat().st_mtime)
    except OSError:
        return md_files[0]


def read_todo_items(now, todo_dir):
    if not todo_dir:
        return [], False
    dir_key = str(todo_dir)
    if _todo_cache["dir"] == dir_key and (now - _todo_cache["checked_at"]) < TODO_SCAN_INTERVAL:
        return _todo_cache["items"], _todo_cache["all_done"]

    _todo_cache["checked_at"] = now
    _todo_cache["dir"] = dir_key

    target = find_active_todo_file(todo_dir)
    if target is None:
        _todo_cache.update({"path": None, "stamp": None, "items": [], "all_done": False})
        return [], False

    try:
        st = target.stat()
    except OSError:
        _todo_cache.update({"path": None, "stamp": None, "items": [], "all_done": False})
        return [], False

    stamp = (st.st_mtime, st.st_size)
    path_key = str(target)
    if _todo_cache["path"] == path_key and _todo_cache["stamp"] == stamp:
        return _todo_cache["items"], _todo_cache["all_done"]

    items = []
    done_count = 0
    try:
        text = target.read_text(encoding="utf-8", errors="ignore")
    except OSError:
        _todo_cache.update({"path": None, "stamp": None, "items": [], "all_done": False})
        return [], False

    for line in text.splitlines():
        m_open = _TODO_OPEN_RE.match(line)
        if m_open:
            cleaned = clean_todo_text(m_open.group(1))
            if cleaned and len(items) < TODO_MAX_ITEMS:
                items.append(cleaned)
        elif _TODO_DONE_RE.match(line):
            done_count += 1

    all_done = (len(items) == 0 and done_count > 0)
    _todo_cache.update({"path": path_key, "stamp": stamp, "items": items, "all_done": all_done})
    return items, all_done


def read_sessions(now):
    # Do not retain parsed conversations indefinitely in a long-lived shell.
    for key, cached in list(_transcript_cache.items()):
        if now - cached[0] >= 600:
            del _transcript_cache[key]
    by_id = {(s["agent"], s["id"]): s for s in read_hook_sessions(now).values()}
    for reader in (read_antigravity_transcripts, read_claude_transcripts, read_codex_transcripts, read_t3_sessions):
        for s in reader(now):
            key = (s["agent"], s["id"])
            ex = by_id.get(key)
            if ex and ex["updated"] >= s["updated"]:
                continue
            by_id[key] = s
    return list(by_id.values())


class CompletionCounter:
    """Count fresh completions independently of the session shown in the notch."""

    def __init__(self):
        self.started_at = None
        self.last_completion = {}
        self.total = 0
        self.by_agent = {}

    def update(self, sessions, now):
        if self.started_at is None:
            self.started_at = now
            return self.total

        self.last_completion = {
            key: value for key, value in self.last_completion.items()
            if now - value[0] < DONE_HOLD
        }
        for session in sessions:
            completed_at = session.get("completedAt")
            if not completed_at or not math.isfinite(completed_at):
                continue
            # A hook timestamp in the startup second may predate the poller.
            if completed_at <= self.started_at or not 0 <= now - completed_at < DONE_HOLD:
                continue
            key = (session["agent"], session["id"])
            work_start = session["workStart"]
            previous = self.last_completion.get(key)
            if previous:
                previous_end, previous_start = previous
                if completed_at <= previous_end or work_start == previous_start:
                    continue
                # Antigravity can report the same turn via a transcript and a
                # whole-second hook. A new turn has to start after that finish.
                if session["agent"] == "gemini" and math.isfinite(work_start) and int(work_start) < math.ceil(previous_end):
                    continue
            self.last_completion[key] = (completed_at, work_start)
            speaker = session.get("completionAgent", session["agent"])
            self.by_agent[speaker] = self.by_agent.get(speaker, 0) + 1
            self.total += 1
        return self.total


def compute_snapshot(now, todo_dir=DEFAULT_TODO_DIR, completions=None):
    sessions = read_sessions(now)
    waiting = [s for s in sessions if s["state"] == "waiting"]
    working = [s for s in sessions if s["state"] == "working"]
    done = [s for s in sessions if s["state"] == "done" and (now - s["since"]) < DONE_HOLD]

    if waiting:
        focus = max(waiting, key=lambda s: s["updated"])
        mood = "waiting"
        active_count = len(waiting)
    elif working:
        focus = max(working, key=lambda s: s["updated"])
        mood = "working"
        active_count = len(working)
    elif done:
        focus = max(done, key=lambda s: s["updated"])
        mood = "done"
        active_count = len(done)
    elif sessions:
        focus = max(sessions, key=lambda s: s["updated"])
        mood = "idle"
        active_count = 0
    else:
        focus = None
        mood = "idle"
        active_count = 0

    agent = focus["agent"] if focus else "gemini"
    tool = focus["tool"] if focus else ""
    verb = SPINNER_VERBS[int(now // 5) % len(SPINNER_VERBS)] if mood == "working" else ""

    # Per-agent mood map so multiple desktop Mascot cards each reflect their own agent.
    by_agent = {}
    grouped = {}
    for s in sessions:
        ag = str(s.get("agent") or "gemini")
        grouped.setdefault(ag, []).append(s)

    for ag, ag_sessions in grouped.items():
        ag_wait = [s for s in ag_sessions if s["state"] == "waiting"]
        ag_work = [s for s in ag_sessions if s["state"] == "working"]
        ag_done = [s for s in ag_sessions if s["state"] == "done" and (now - s["since"]) < DONE_HOLD]
        if ag_wait:
            af = max(ag_wait, key=lambda s: s["updated"])
            am = "waiting"
        elif ag_work:
            af = max(ag_work, key=lambda s: s["updated"])
            am = "working"
        elif ag_done:
            af = max(ag_done, key=lambda s: s["updated"])
            am = "done"
        else:
            af = max(ag_sessions, key=lambda s: s["updated"])
            am = "idle"
        by_agent[ag] = {
            "mood": am,
            "verb": SPINNER_VERBS[int(now // 5) % len(SPINNER_VERBS)] if am == "working" else "",
            "tool": af.get("tool", "") if af else "",
        }

    return {
        "mood": mood,
        "agent": agent,
        "verb": verb,
        "tool": tool,
        "activeCount": active_count,
        "byAgent": by_agent,
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--once", action="store_true", help="Emit one snapshot and exit")
    parser.add_argument("--todo-dir", default=None, help="Directory of daily to-do markdown notes")
    args = parser.parse_args()

    todo_dir = Path(args.todo_dir).expanduser() if args.todo_dir else DEFAULT_TODO_DIR

    if args.once:
        print(json.dumps(compute_snapshot(time.time(), todo_dir=todo_dir), separators=(",", ":")), flush=True)
        return

    last_payload = None
    completions = CompletionCounter()
    while True:
        try:
            snap = compute_snapshot(time.time(), todo_dir=todo_dir, completions=completions)
            payload = json.dumps(snap, separators=(",", ":"))
            if payload != last_payload:
                print(payload, flush=True)
                last_payload = payload
        except Exception:
            pass
        time.sleep(POLL_INTERVAL)


if __name__ == "__main__":
    main()
