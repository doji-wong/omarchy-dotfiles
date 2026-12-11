#!/usr/bin/env python3
"""Manage custom and multi-account AI agent usage records.

Reads ~/.config/omarchy/agents/accounts.json and collects data for
custom-defined accounts (e.g. secondary Codex home, custom LLM, etc.).
"""

import argparse
import json
import os
import subprocess
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path


def process_accounts(write=False):
    config_file = Path.home() / ".config" / "omarchy" / "agents" / "accounts.json"
    if not config_file.is_file():
        return

    try:
        data = json.loads(config_file.read_text(encoding="utf-8"))
    except Exception as exc:
        print(f"Error reading accounts.json: {exc}", file=sys.stderr)
        return

    accounts = data.get("accounts", [])
    usage_dir = Path(os.environ.get("XDG_STATE_HOME") or (Path.home() / ".local" / "state")) / "omarchy" / "agents" / "usage"
    usage_dir.mkdir(parents=True, exist_ok=True)

    now = datetime.now()
    today = now.strftime("%Y-%m-%d")
    recent_dates = [(now - timedelta(days=offset)).strftime("%Y-%m-%d") for offset in range(6, -1, -1)]

    for acc in accounts:
        acc_id = acc.get("id")
        acc_type = acc.get("type")
        enabled = acc.get("enabled", True)

        if not acc_id or not enabled:
            # If disabled and file exists, we can remove it so it doesn't show in the panel
            target = usage_dir / f"{acc_id}.json"
            if not enabled and target.exists() and acc_id not in ("codex", "claude", "fireworks", "antigravity"):
                target.unlink(missing_ok=True)
            continue

        # Skip default codex/antigravity/claude handled by primary collectors
        if acc_id in ("codex", "antigravity", "claude", "fireworks") and not acc.get("codexHome"):
            continue

        record = None

        # Handle secondary Codex accounts with custom CODEX_HOME
        if acc_type == "codex" and acc.get("codexHome"):
            custom_home = str(Path(os.path.expanduser(acc["codexHome"])).resolve())
            env = os.environ.copy()
            env["CODEX_HOME"] = custom_home
            try:
                proc = subprocess.run(
                    ["/usr/bin/omarchy-agent-usage-codex"],
                    stdout=subprocess.PIPE,
                    stderr=subprocess.DEVNULL,
                    text=True,
                    env=env,
                    timeout=15
                )
                if proc.returncode == 0 and proc.stdout.strip():
                    record = json.loads(proc.stdout)
                    record["id"] = acc_id
                    record["name"] = acc.get("name", acc_id)
            except Exception as exc:
                print(f"Failed to collect secondary codex account {acc_id}: {exc}", file=sys.stderr)

        # Handle custom / generic LLM accounts
        elif acc_type == "custom":
            record = {
                "schemaVersion": 1,
                "id": acc_id,
                "name": acc.get("name", acc_id),
                "updatedAt": datetime.now(timezone.utc).isoformat(),
                "ready": True,
                "hasLocalStats": True,
                "todayPrompts": acc.get("todayPrompts", 0),
                "todaySessions": acc.get("todaySessions", 0),
                "todayTotalTokens": acc.get("todayTotalTokens", 0),
                "todayTokensByModel": acc.get("todayTokensByModel", {}),
                "recentDays": acc.get("recentDays") or [
                    {"date": d, "messageCount": 0} for d in recent_dates
                ],
                "totalPrompts": acc.get("totalPrompts", 0),
                "totalSessions": acc.get("totalSessions", 0),
                "activeDays": acc.get("activeDays", 1),
                "activeDates": [today],
                "modelUsage": acc.get("modelUsage", {}),
                "limits": acc.get("limits", []),
                "tierLabel": acc.get("tierLabel", "Custom"),
                "usageStatusText": acc.get("usageStatusText", ""),
                "authHelpText": acc.get("authHelpText", "")
            }
            if acc.get("balance"):
                record["balance"] = acc["balance"]

        if record and write:
            target = usage_dir / f"{acc_id}.json"
            tmp = target.with_suffix(".tmp")
            tmp.write_text(json.dumps(record, separators=(",", ":")) + "\n", encoding="utf-8")
            tmp.replace(target)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    process_accounts(write=args.write)


if __name__ == "__main__":
    main()
