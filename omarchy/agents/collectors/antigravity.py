#!/usr/bin/env python3
"""Collect Antigravity usage into one display-ready JSON record.

Scans ~/.gemini/antigravity-cli/brain/ and ~/.gemini/antigravity-ide/brain/
for conversation transcripts and aggregates token counts, models, and dates,
and queries `agy -p /usage --output-format json` for authoritative rate limits.
"""

import argparse
import json
import os
import re
import subprocess
import sys
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path

AGENT_ID = "antigravity"
AGENT_NAME = "Antigravity"
SCAN_REUSE_SECONDS = 20
LIMITS_ONLY_REUSE_SECONDS = 900
LIMITS_CACHE_SECONDS = 20


def configured_profiles():
    """Return validated local profiles; profile metadata never contains secrets."""
    config = Path.home() / ".config" / "omarchy" / "agents" / "antigravity-profiles.json"
    try:
        data = json.loads(config.read_text(encoding="utf-8"))
        profiles = data.get("profiles", [])
    except Exception:
        return [{"id": "primary", "label": "Primary", "nativeHome": True}]
    valid = []
    for profile in profiles:
        ident = str(profile.get("id", "")) if isinstance(profile, dict) else ""
        if re.fullmatch(r"[a-z0-9][a-z0-9_-]{0,63}", ident) and profile.get("enabled", True):
            valid.append(profile)
    return valid or [{"id": "primary", "label": "Primary", "nativeHome": True}]


def profile_home(profile):
    if profile.get("nativeHome") is True:
        return Path.home()
    return Path(os.path.expanduser(str(profile.get("root", "")))).resolve()


def profile_record_id(profile_id):
    return "antigravity" if profile_id == "primary" else "antigravity-" + profile_id


def collect_all_profiles(args):
    output_dir = Path(os.environ.get("XDG_STATE_HOME") or (Path.home() / ".local" / "state")) / "omarchy" / "agents" / "usage"
    output_dir.mkdir(parents=True, exist_ok=True)
    script = str(Path(__file__).resolve())
    for profile in configured_profiles():
        ident = str(profile["id"])
        home = profile_home(profile)
        # An unopened backup has no account state. Emit a clear, safe record
        # instead of starting an authentication flow during background refresh.
        if not profile.get("nativeHome") and not (home / ".gemini" / "antigravity-cli").exists():
            record = {
                "schemaVersion": 1, "id": profile_record_id(ident), "providerId": "antigravity",
                "name": str(profile.get("label", ident)), "accountId": ident,
                "accountName": str(profile.get("label", ident)), "scope": "account",
                "ready": False, "hasLocalStats": True, "limits": [], "tierLabel": "",
                "usageStatusText": "Profile not signed in", "authHelpText": "Run 'antigravity-profile login " + ident + "' to sign in",
                "updatedAt": datetime.now(timezone.utc).isoformat(),
            }
            target = output_dir / (profile_record_id(ident) + ".json")
            target.write_text(json.dumps(record, separators=(",", ":")) + "\n", encoding="utf-8")
            continue
        env = os.environ.copy()
        if not profile.get("nativeHome"):
            env.update({
                "HOME": str(home), "XDG_CONFIG_HOME": str(home / ".config"),
                "XDG_DATA_HOME": str(home / ".local/share"), "XDG_STATE_HOME": str(home / ".local/state"),
                "XDG_CACHE_HOME": str(home / ".cache"),
            })
        env["ANTIGRAVITY_PROFILE_REAL"] = "1"
        command = [sys.executable, script, "--single-profile", "--profile-id", ident,
                   "--profile-label", str(profile.get("label", ident)), "--output-dir", str(output_dir)]
        if args.force:
            command.append("--force")
        if args.limits_only:
            command.append("--limits-only")
        try:
            subprocess.run(command, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=30, check=False)
        except Exception:
            pass


def get_default_model():
    settings_file = Path.home() / ".gemini" / "antigravity-cli" / "settings.json"
    if settings_file.is_file():
        try:
            data = json.loads(settings_file.read_text(encoding="utf-8"))
            if data.get("model"):
                return str(data["model"])
        except Exception:
            pass
    return "Gemini 3.8 Flash (High)"


ANSI_RE = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]")


def get_available_models():
    fallback_models = [
        "Gemini 4 Argon (High)",
        "Gemini 4 Argon (Medium)",
        "Gemini 4 Argon (Low)",
        "Gemini 4 Hydrogen (High)",
        "Gemini 4 Hydrogen (XHigh)",
        "Gemini 4 Hydrogen (Medium)",
        "Gemini 4 Hydrogen (Low)",
        "Orchestrator (Argon)",
        "Gemini 3.8 Flash (High)",
        "Gemini 3.8 Flash (Medium)",
        "Gemini 3.8 Flash (Low)",
        "Claude Sonnet 5.5 (High)",
        "Claude Sonnet 5.5 (Medium)",
        "Claude Sonnet 5.5 (Low)",
        "Claude Opus 5.5 (High)",
        "Claude Opus 5.5 (Medium)",
        "Claude Opus 5.5 (Low)",
        "GPT-OSS 120B (Medium)",
    ]
    models_cache = Path.home() / ".cache" / "omarchy" / "agent-usage" / "antigravity-models.json"
    models_cache.parent.mkdir(parents=True, exist_ok=True)

    try:
        res = subprocess.run(["agy", "models"], capture_output=True, text=True, timeout=8)
        discovered = []
        seen = set()
        for raw_line in res.stdout.splitlines():
            clean = ANSI_RE.sub("", raw_line)
            for segment in clean.split("\r"):
                line = segment.strip()
                if not line or "Fetching available models" in line:
                    continue
                parts = line.split(maxsplit=1)
                if len(parts) == 2 and parts[1].strip():
                    name = parts[1].strip()
                    if name not in seen:
                        seen.add(name)
                        discovered.append(name)
        if discovered:
            try:
                models_cache.write_text(json.dumps(discovered), encoding="utf-8")
            except Exception:
                pass
            return discovered
    except Exception:
        pass

    if models_cache.is_file():
        try:
            cached = json.loads(models_cache.read_text(encoding="utf-8"))
            if isinstance(cached, list) and cached:
                return [str(m) for m in cached if str(m).strip()]
        except Exception:
            pass

    return fallback_models


def scan_antigravity_stats():
    now = datetime.now().astimezone()
    today = now.strftime("%Y-%m-%d")
    recent_dates = [(now - timedelta(days=offset)).strftime("%Y-%m-%d") for offset in range(6, -1, -1)]
    recent = {day: {"date": day, "messageCount": 0} for day in recent_dates}
    today_tokens_by_model = {}
    model_usage = {}
    available_models = get_available_models()
    for m in available_models:
        model_usage[m] = {
            "inputTokens": 0,
            "outputTokens": 0,
            "cacheReadInputTokens": 0,
            "cacheCreationInputTokens": 0
        }
    today_sessions = set()
    total_sessions = set()
    active_days = set()
    daily_tokens = {}
    today_prompts = 0
    today_total_tokens = 0
    total_prompts = 0

    default_model = get_default_model()

    roots = [
        Path.home() / ".gemini" / "antigravity-cli" / "brain",
        Path.home() / ".gemini" / "antigravity-ide" / "brain"
    ]

    for root in roots:
        if not root.is_dir():
            continue
        try:
            for convo in os.listdir(root):
                convo_dir = root / convo
                if not convo_dir.is_dir():
                    continue
                t_file = convo_dir / ".system_generated" / "logs" / "transcript.jsonl"
                if not t_file.is_file():
                    continue

                session_id = convo
                current_model = default_model

                with t_file.open("r", encoding="utf-8", errors="replace") as f:
                    for line in f:
                        if not line.strip():
                            continue
                        try:
                            step = json.loads(line)
                        except Exception:
                            continue

                        # Check for user setting model changes
                        content = step.get("content")
                        if isinstance(content, str) and "USER_SETTINGS_CHANGE" in content:
                            match = re.search(r"Model Selection[`\s]+from\s+.*?\s+to\s+([A-Za-z0-9. _()-]+?)(?:\.\s+|$)", content)
                            if match:
                                current_model = match.group(1).strip().strip("`")

                        if step.get("type") == "PLANNER_RESPONSE" and step.get("status") == "DONE":
                            in_tok = int(step.get("input_tokens") or 0)
                            out_tok = int(step.get("output_tokens") or 0)
                            cache_tok = int(step.get("cache_read_tokens") or 0)
                            tot = in_tok + out_tok + cache_tok
                            if tot == 0:
                                continue

                            created = step.get("created_at") or ""
                            try:
                                dt = datetime.fromisoformat(created.replace("Z", "+00:00")).astimezone()
                                day = dt.strftime("%Y-%m-%d")
                            except Exception:
                                day = today

                            total_prompts += 1
                            total_sessions.add(session_id)
                            active_days.add(day)
                            daily_tokens[day] = daily_tokens.get(day, 0) + tot

                            m = model_usage.setdefault(current_model, {
                                "inputTokens": 0,
                                "outputTokens": 0,
                                "cacheReadInputTokens": 0,
                                "cacheCreationInputTokens": 0
                            })
                            m["inputTokens"] += in_tok
                            m["outputTokens"] += out_tok
                            m["cacheReadInputTokens"] += cache_tok

                            if day in recent:
                                recent[day]["messageCount"] += tot
                            if day == today:
                                today_prompts += 1
                                today_sessions.add(session_id)
                                today_total_tokens += tot
                                today_tokens_by_model[current_model] = today_tokens_by_model.get(current_model, 0) + tot
        except Exception:
            pass

    merged_models = list(available_models)
    seen_models = set(merged_models)
    for extra in [default_model, *model_usage.keys(), *today_tokens_by_model.keys()]:
        if extra and extra not in seen_models:
            seen_models.add(extra)
            merged_models.append(extra)
            model_usage.setdefault(extra, {
                "inputTokens": 0,
                "outputTokens": 0,
                "cacheReadInputTokens": 0,
                "cacheCreationInputTokens": 0
            })

    return {
        "schemaVersion": 1,
        "id": AGENT_ID,
        "name": AGENT_NAME,
        "ready": True,
        "hasLocalStats": True,
        "todayPrompts": today_prompts,
        "todaySessions": len(today_sessions),
        "todayTotalTokens": today_total_tokens,
        "todayTokensByModel": today_tokens_by_model,
        "recentDays": [recent[day] for day in recent_dates],
        "totalPrompts": total_prompts,
        "totalSessions": len(total_sessions),
        "activeDays": len(active_days),
        "activeDates": sorted(active_days),
        "dailyTokens": daily_tokens,
        "modelUsage": model_usage,
        "currentModel": default_model,
        "availableModels": merged_models,
    }


def fetch_real_limits(force=False):
    limits_cache = Path.home() / ".cache" / "omarchy" / "agent-usage" / "antigravity-limits.json"
    limits_cache.parent.mkdir(parents=True, exist_ok=True)

    if not force and limits_cache.exists():
        try:
            mtime = limits_cache.stat().st_mtime
            if time.time() - mtime < LIMITS_CACHE_SECONDS:
                return json.loads(limits_cache.read_text(encoding="utf-8"))
        except Exception:
            pass

    try:
        res = subprocess.run(
            ["agy", "-p", "/usage", "--output-format", "json"],
            capture_output=True,
            text=True,
            timeout=8
        )
        if res.returncode == 0 and res.stdout.strip():
            data = json.loads(res.stdout)
            cmd_data = data.get("command", {}).get("data", {})
            groups = cmd_data.get("groups", [])
            tier_label = "Pro"

            limits = []
            for g in groups:
                g_name = str(g.get("name", "")).strip()
                name = g_name.lower()
                desc = str(g.get("description", "")).lower()
                buckets = g.get("buckets", [])
                buckets_by_win = {b.get("window"): b for b in buckets}

                if "gemini models" in name or "flash" in desc:
                    if "5h" in buckets_by_win:
                        b = buckets_by_win["5h"]
                        rem = float(b.get("remaining_fraction", 1.0))
                        used = round(max(0.0, min(1.0, 1.0 - rem)), 4)
                        limits.append({
                            "label": "Session (5-hour)",
                            "title": "5h Session",
                            "percent": used,
                            "resetsAt": b.get("reset_time", "")
                        })
                    if "weekly" in buckets_by_win:
                        b = buckets_by_win["weekly"]
                        rem = float(b.get("remaining_fraction", 1.0))
                        used = round(max(0.0, min(1.0, 1.0 - rem)), 4)
                        limits.append({
                            "label": "Weekly (7-day)",
                            "title": "Weekly",
                            "percent": used,
                            "resetsAt": b.get("reset_time", "")
                        })
                elif "claude" in name or "gpt" in name:
                    if "5h" in buckets_by_win:
                        b = buckets_by_win["5h"]
                        rem = float(b.get("remaining_fraction", 1.0))
                        used = round(max(0.0, min(1.0, 1.0 - rem)), 4)
                        limits.append({
                            "label": "Claude & GPT (5-hour)",
                            "title": "Claude & GPT 5h",
                            "percent": used,
                            "resetsAt": b.get("reset_time", ""),
                            "modelId": "claude"
                        })
                    if "weekly" in buckets_by_win:
                        b = buckets_by_win["weekly"]
                        rem = float(b.get("remaining_fraction", 1.0))
                        used = round(max(0.0, min(1.0, 1.0 - rem)), 4)
                        limits.append({
                            "label": "Claude & GPT Weekly",
                            "title": "Claude & GPT Weekly",
                            "percent": used,
                            "resetsAt": b.get("reset_time", ""),
                            "modelId": "claude"
                        })
                elif "argon" in name:
                    for b in buckets:
                        rem = float(b.get("remaining_fraction", 1.0))
                        used = round(max(0.0, min(1.0, 1.0 - rem)), 4)
                        limits.append({
                            "label": "Gemini 4 Argon Weekly",
                            "title": "Argon Weekly",
                            "percent": used,
                            "resetsAt": b.get("reset_time", ""),
                            "modelId": "argon"
                        })
                else:
                    slug = re.sub(r"[^a-z0-9]+", "-", name).strip("-") or "custom"
                    for b in buckets:
                        rem = float(b.get("remaining_fraction", 1.0))
                        used = round(max(0.0, min(1.0, 1.0 - rem)), 4)
                        win = str(b.get("window") or "").strip()
                        win_label = "5-hour" if win == "5h" else ("Weekly" if win == "weekly" else win)
                        label = f"{g_name} ({win_label})".strip() if win_label else g_name
                        title = f"{g_name} {win}".strip() if win else g_name
                        limits.append({
                            "label": label,
                            "title": title,
                            "percent": used,
                            "resetsAt": b.get("reset_time", ""),
                            "modelId": slug
                        })

            result = {
                "limits": limits,
                "tierLabel": tier_label,
                "usageStatusText": "",
                "authHelpText": ""
            }
            try:
                limits_cache.write_text(json.dumps(result), encoding="utf-8")
            except Exception:
                pass
            return result
    except Exception as exc:
        pass

    if limits_cache.exists():
        try:
            return json.loads(limits_cache.read_text(encoding="utf-8"))
        except Exception:
            pass

    return {
        "limits": [],
        "tierLabel": "Pro",
        "usageStatusText": "Antigravity limits unavailable",
        "authHelpText": "Run `agy -p /usage` to check limits"
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--limits-only", action="store_true")
    parser.add_argument("--write", action="store_true", help="Write directly to ~/.local/state/omarchy/agents/usage/antigravity.json")
    parser.add_argument("--single-profile", action="store_true", help=argparse.SUPPRESS)
    parser.add_argument("--profile-id", default="primary", help=argparse.SUPPRESS)
    parser.add_argument("--profile-label", default="Primary", help=argparse.SUPPRESS)
    parser.add_argument("--output-dir", default="", help=argparse.SUPPRESS)
    args = parser.parse_args()

    if not args.single_profile:
        collect_all_profiles(args)
        return

    cache_file = Path.home() / ".cache" / "omarchy" / "agent-usage" / "antigravity-scan.json"
    cache_file.parent.mkdir(parents=True, exist_ok=True)

    scan_max_age = 0 if args.force else (LIMITS_ONLY_REUSE_SECONDS if args.limits_only else SCAN_REUSE_SECONDS)

    stats = None
    if scan_max_age > 0 and cache_file.exists():
        try:
            mtime = cache_file.stat().st_mtime
            if time.time() - mtime < scan_max_age:
                stats = json.loads(cache_file.read_text(encoding="utf-8"))
        except Exception:
            pass

    if stats is None:
        stats = scan_antigravity_stats()
        try:
            cache_file.write_text(json.dumps(stats, separators=(",", ":")), encoding="utf-8")
        except Exception:
            pass

    limits_info = fetch_real_limits(force=args.force)

    record = dict(stats)
    record["id"] = profile_record_id(args.profile_id)
    record["name"] = args.profile_label
    record["providerId"] = "antigravity"
    record["accountId"] = args.profile_id
    record["accountName"] = args.profile_label
    record["scope"] = "account"
    record["updatedAt"] = datetime.now(timezone.utc).isoformat()
    record["limits"] = limits_info.get("limits", [])
    record["tierLabel"] = limits_info.get("tierLabel", "Pro")
    record["usageStatusText"] = limits_info.get("usageStatusText", "")
    record["authHelpText"] = limits_info.get("authHelpText", "")

    output_json = json.dumps(record, separators=(",", ":"))
    if args.write or args.output_dir:
        target_dir = Path(args.output_dir) if args.output_dir else Path(os.environ.get("XDG_STATE_HOME") or (Path.home() / ".local" / "state")) / "omarchy" / "agents" / "usage"
        target = target_dir / (profile_record_id(args.profile_id) + ".json")
        target.parent.mkdir(parents=True, exist_ok=True)
        tmp = target.with_suffix(".tmp")
        tmp.write_text(output_json + "\n", encoding="utf-8")
        tmp.replace(target)

    print(output_json)


if __name__ == "__main__":
    main()
