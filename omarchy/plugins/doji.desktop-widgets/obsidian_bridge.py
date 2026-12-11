#!/usr/bin/env python3
"""
Safe local filesystem bridge for the Omarchy Obsidian desktop widget.
All arguments are passed via execvp (no shell interpolation), paths are
strictly confined to the resolved vault directory, and all writes are atomic.
"""

import datetime
import json
import os
import re
import sys
import tempfile
from pathlib import Path

SKIP_DIRS = {".obsidian", ".trash", ".git", "node_modules", ".venv", "__pycache__"}
TASK_RE = re.compile(r"^(\s*(?:[-*+]|\d+\.)\s+\[)([ xX])(\]\s+)(.*)$")
HEADING_RE = re.compile(r"^#{1,6}\s+(.*)$")
HR_RE = re.compile(r"^(?:---+|\*\*\*+|___+)\s*$")
TABLE_SEP_RE = re.compile(r"^\|?\s*:?-{2,}:?\s*(?:\|\s*:?-{2,}:?\s*)+\|?$")
META_LINE_RE = re.compile(
    r"^(?:prepared\s+for|prepared\s+by|date|author|status|version|doc(?:ument)?\s+id|owner|reviewers?|tags)\s*:\s*(.*)$",
    re.IGNORECASE,
)
PURPOSE_PREFIX_RE = re.compile(
    r"^(?:purpose|summary|overview|tl;dr|objective|goal|note)\s*:\s*",
    re.IGNORECASE,
)
TAG_RE = re.compile(r"(?:^|\s)(#[A-Za-z0-9_/-]+)")
TIME_RANGE_RE = re.compile(
    r"\b(\d{1,2}:\d{2})\s*(?:[-–—~]|to)\s*(\d{1,2}:\d{2})\b", re.IGNORECASE
)
SINGLE_TIME_RE = re.compile(r"\b(\d{1,2}:\d{2})\b")


def atomic_write(target: Path, content: str) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_path = tempfile.mkstemp(
        prefix="." + target.name + ".",
        suffix=".tmp",
        dir=str(target.parent),
    )
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(content)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp_path, target)
    except Exception:
        if os.path.exists(tmp_path):
            try:
                os.unlink(tmp_path)
            except OSError:
                pass
        raise


def resolve_in_vault(vault_path_str: str, rel_path_str: str) -> tuple[Path, Path, str]:
    vault_root = Path(vault_path_str).expanduser().resolve()
    if not vault_root.is_dir():
        raise ValueError(f"Vault directory not found: {vault_path_str}")
    cleaned = rel_path_str.strip().lstrip("/")
    if not cleaned:
        cleaned = "Inbox.md"
    if not cleaned.lower().endswith(".md"):
        cleaned += ".md"
    target = (vault_root / cleaned).resolve()
    if target != vault_root and vault_root not in target.parents:
        raise ValueError("Path escapes vault root")
    rel_norm = str(target.relative_to(vault_root)).replace("\\", "/")
    return vault_root, target, rel_norm


def format_note_datetime(mtime: int) -> tuple[str, str]:
    if mtime > 0:
        dt = datetime.datetime.fromtimestamp(mtime)
    else:
        dt = datetime.datetime.now()
    date_text = dt.strftime("%d.%m.%Y")
    time_text = dt.strftime("%H:%M")
    return date_text, time_text


def clean_markdown_inline(raw: str) -> str:
    """Strip inline markdown syntax into clean, human-readable prose."""
    s = raw.strip()
    s = re.sub(
        r"\[\[([^\]|]+)(?:\|([^\]]+))?\]\]",
        lambda m: m.group(2) or m.group(1),
        s,
    )
    s = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", s)
    s = re.sub(r"(\*\*|__|~~|`)", "", s)
    s = re.sub(r"^>+\s*", "", s)
    s = re.sub(r"^(?:[-*+]|\d+\.)\s+", "", s)
    return s.strip()


def extract_task_schedule(task_text: str) -> tuple[str, str, str]:
    """Extract optional start/end times from a task line while keeping clean display text."""
    m_range = TIME_RANGE_RE.search(task_text)
    if m_range:
        t_start = m_range.group(1)
        t_end = m_range.group(2)
        cleaned = (task_text[: m_range.start()] + task_text[m_range.end() :]).strip()
        cleaned = re.sub(r"^[-–—:·\s]+|[-–—:·\s]+$", "", cleaned).strip()
        return (cleaned or task_text), t_start, t_end

    m_single = SINGLE_TIME_RE.search(task_text)
    if m_single:
        t_start = m_single.group(1)
        return task_text, t_start, ""

    return task_text, "", ""


def parse_note_text(text: str, fallback_title: str) -> dict:
    lines = text.splitlines()
    tasks = []
    prose_paragraphs = []
    all_clean_lines = []
    tags_seen = []
    human_fallback = fallback_title.replace("_", " ").replace("-", " ").strip() or fallback_title
    title = human_fallback
    current_section = ""
    in_frontmatter = False
    in_code_block = False

    for idx, line in enumerate(lines):
        stripped = line.strip()

        if idx == 0 and stripped == "---":
            in_frontmatter = True
            continue
        if in_frontmatter:
            if stripped in ("---", "..."):
                in_frontmatter = False
            continue

        if stripped.startswith("```") or stripped.startswith("~~~"):
            in_code_block = not in_code_block
            continue
        if in_code_block:
            continue

        for m_tag in TAG_RE.finditer(line):
            tag_val = m_tag.group(1)
            if tag_val not in tags_seen:
                tags_seen.append(tag_val)

        m_task = TASK_RE.match(line)
        if m_task:
            checked = m_task.group(2).lower() == "x"
            raw_task_text = m_task.group(4).strip()
            clean_task_text = clean_markdown_inline(raw_task_text)
            display_text, t_start, t_end = extract_task_schedule(clean_task_text)
            tasks.append({
                "line": idx,
                "checked": checked,
                "text": display_text,
                "rawText": clean_task_text,
                "startTime": t_start,
                "endTime": t_end,
                "category": current_section,
            })
            continue

        if not stripped:
            continue

        if HR_RE.match(stripped) or TABLE_SEP_RE.match(stripped):
            continue

        m_head = HEADING_RE.match(stripped)
        if m_head:
            h_text = clean_markdown_inline(m_head.group(1))
            if title == human_fallback and idx < 15 and h_text:
                title = h_text
            elif h_text and h_text != title:
                current_section = h_text
            continue

        # Skip raw markdown tables from editorial summary so it stays clean prose
        if stripped.startswith("|") and stripped.endswith("|"):
            continue

        clean_line = clean_markdown_inline(stripped)
        if not clean_line:
            continue

        all_clean_lines.append(clean_line)

        # Skip boilerplate metadata lines (Date:, Prepared for:, Status:) when building editorial prose
        if META_LINE_RE.match(clean_line):
            continue

        prose_line = PURPOSE_PREFIX_RE.sub("", clean_line).strip()
        if prose_line and not prose_line.endswith(":"):
            prose_paragraphs.append(prose_line)

    # Build a crisp 2-3 sentence editorial summary (like Reference 3 Right)
    chosen_prose = prose_paragraphs if prose_paragraphs else all_clean_lines
    editorial_summary = " ".join(chosen_prose[:2]).strip()
    if len(editorial_summary) > 220:
        editorial_summary = editorial_summary[:217].rsplit(" ", 1)[0] + "…"

    body_lines = chosen_prose[:8]
    open_tasks = sum(1 for t in tasks if not t["checked"])
    done_tasks = sum(1 for t in tasks if t["checked"])

    return {
        "title": title,
        "tasks": tasks[:60],
        "openTasks": open_tasks,
        "doneTasks": done_tasks,
        "preview": editorial_summary,
        "bodyLines": body_lines,
        "tags": tags_seen[:16],
        "lineCount": len(lines),
    }


def cmd_vaults() -> dict:
    cfg_path = Path.home() / ".config" / "obsidian" / "obsidian.json"
    vaults_out = []
    seen_paths = set()
    if cfg_path.is_file():
        try:
            raw = json.loads(cfg_path.read_text(encoding="utf-8"))
            vaults_map = raw.get("vaults", {})
            for vid, info in vaults_map.items():
                if not isinstance(info, dict):
                    continue
                vpath = str(info.get("path", "")).strip()
                if not vpath:
                    continue
                p = Path(vpath)
                if not p.is_dir():
                    continue
                resolved_str = str(p.resolve())
                seen_paths.add(resolved_str)
                vaults_out.append({
                    "id": str(vid),
                    "name": p.name,
                    "path": resolved_str,
                    "open": bool(info.get("open", False)),
                    "ts": int(info.get("ts", 0) or 0),
                })
        except Exception as exc:
            return {"ok": False, "error": str(exc), "vaults": []}

    common_candidates = [
        Path.home() / "Documents" / "Obsidian",
        Path.home() / "Documents" / "Vault",
        Path.home() / "Obsidian",
        Path.home() / "Notes",
        Path.home() / ".local" / "share" / "omarchy" / "obsidian-vault",
    ]
    for cand in common_candidates:
        if cand.is_dir():
            resolved_str = str(cand.resolve())
            if resolved_str not in seen_paths:
                seen_paths.add(resolved_str)
                vaults_out.append({
                    "id": cand.name.lower(),
                    "name": cand.name,
                    "path": resolved_str,
                    "open": False,
                    "ts": int(cand.stat().st_mtime) if cand.exists() else 0,
                })

    if not vaults_out:
        fallback_dirs = [
            Path.home() / "Documents" / "Obsidian",
            Path(__file__).resolve().parent / "vault",
        ]
        for default_vault in fallback_dirs:
            try:
                default_vault.mkdir(parents=True, exist_ok=True)
                inbox_file = default_vault / "Inbox.md"
                if not inbox_file.exists():
                    sample_note = (
                        "# Things to do today\n\n"
                        "- [ ] 10:45 - 11:00 Design a new shot\n"
                        "- [x] Make a twitter post\n"
                        "- [ ] Finish UI updates on the web app\n"
                        "- [x] Drink water\n"
                        "- [ ] Grocery shopping\n"
                        "- [ ] Zoom call with Jordan\n\n"
                        "Don't forget to do a #daily-ui challenge!!!\n"
                    )
                    atomic_write(inbox_file, sample_note)
                resolved_str = str(default_vault.resolve())
                vaults_out.append({
                    "id": "default-obsidian",
                    "name": "Daily memo" if default_vault.name == "vault" else default_vault.name,
                    "path": resolved_str,
                    "open": True,
                    "ts": int(datetime.datetime.now().timestamp()),
                })
                break
            except OSError:
                continue

    vaults_out.sort(key=lambda v: (1 if v["open"] else 0, v["ts"]), reverse=True)
    return {"ok": True, "vaults": vaults_out}


def cmd_recent(vault_path_str: str, limit: int = 20) -> dict:
    vault_root = Path(vault_path_str).expanduser().resolve()
    if not vault_root.is_dir():
        return {"ok": False, "error": f"Vault not found: {vault_path_str}", "notes": []}

    candidates = []
    for root_dir, dirs, files in os.walk(vault_root):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS and not d.startswith(".")]
        for fname in files:
            if not fname.lower().endswith(".md") or fname.startswith("."):
                continue
            fpath = Path(root_dir) / fname
            try:
                st = fpath.stat()
            except OSError:
                continue
            candidates.append((st.st_mtime, fpath))

    total_notes = len(candidates)
    candidates.sort(key=lambda item: item[0], reverse=True)
    notes = []
    now_ts = datetime.datetime.now().timestamp()

    for mtime, fpath in candidates[: max(1, min(50, limit))]:
        rel_path = str(fpath.relative_to(vault_root)).replace("\\", "/")
        stem = fpath.stem
        try:
            content = fpath.read_text(encoding="utf-8", errors="replace")[:16384]
        except OSError:
            content = ""
        parsed = parse_note_text(content, stem)
        folder = str(fpath.parent.relative_to(vault_root)).replace("\\", "/")
        if folder == ".":
            folder = ""
        date_text, time_text = format_note_datetime(int(mtime))
        notes.append({
            "relPath": rel_path,
            "folder": folder,
            "name": stem,
            "title": parsed["title"],
            "mtime": int(mtime),
            "ageText": format_age(now_ts - mtime),
            "dateText": date_text,
            "timeText": time_text,
            "preview": parsed["preview"],
            "openTasks": parsed["openTasks"],
            "doneTasks": parsed["doneTasks"],
            "tags": parsed["tags"],
        })

    return {
        "ok": True,
        "vaultName": vault_root.name,
        "vaultPath": str(vault_root),
        "noteCount": total_notes,
        "notes": notes,
    }


def format_age(delta_sec: float) -> str:
    sec = max(0, int(delta_sec))
    if sec < 60:
        return "now"
    mins = sec // 60
    if mins < 60:
        return f"{mins}m"
    hrs = mins // 60
    if hrs < 24:
        return f"{hrs}h"
    days = hrs // 24
    if days < 30:
        return f"{days}d"
    months = days // 30
    return f"{months}mo"


def cmd_read(vault_path_str: str, rel_path_str: str) -> dict:
    vault_root, target, rel_norm = resolve_in_vault(vault_path_str, rel_path_str)
    exists = target.is_file()
    content = ""
    mtime = 0
    if exists:
        content = target.read_text(encoding="utf-8", errors="replace")
        try:
            mtime = int(target.stat().st_mtime)
        except OSError:
            mtime = 0
    parsed = parse_note_text(content, target.stem)
    date_text, time_text = format_note_datetime(mtime)
    return {
        "ok": True,
        "exists": exists,
        "vaultName": vault_root.name,
        "vaultPath": str(vault_root),
        "relPath": rel_norm,
        "name": target.stem,
        "title": parsed["title"],
        "content": content,
        "tasks": parsed["tasks"],
        "openTasks": parsed["openTasks"],
        "doneTasks": parsed["doneTasks"],
        "preview": parsed["preview"],
        "bodyLines": parsed["bodyLines"],
        "tags": parsed["tags"],
        "mtime": mtime,
        "dateText": date_text,
        "timeText": time_text,
    }


DAILY_TOKEN = "{{date}}"
ISO_DATE_RE = re.compile(r"\d{4}-\d{2}-\d{2}")


def resolve_daily(vault_path_str: str, pattern: str) -> tuple[str, str, str]:
    """Resolve a `{{date}}` pin to (today_rel, source_rel, source_date).

    source is today's note when it exists, otherwise the latest earlier dated
    note in the same folder (named like the pattern). With no notes at all,
    source falls back to today's (missing) path.
    """
    today = datetime.date.today().isoformat()
    _, today_target, today_rel = resolve_in_vault(vault_path_str, pattern.replace(DAILY_TOKEN, today))
    if today_target.is_file():
        return today_rel, today_rel, today

    name_pattern = Path(pattern).name
    if DAILY_TOKEN not in name_pattern:
        return today_rel, today_rel, today
    prefix, suffix = name_pattern.split(DAILY_TOKEN, 1)
    best = ""
    folder = today_target.parent
    if folder.is_dir():
        for entry in folder.iterdir():
            n = entry.name
            if not entry.is_file() or not n.startswith(prefix) or not n.endswith(suffix):
                continue
            middle = n[len(prefix):len(n) - len(suffix)] if suffix else n[len(prefix):]
            if ISO_DATE_RE.fullmatch(middle) and middle < today and middle > best:
                best = middle
    if not best:
        return today_rel, today_rel, today
    _, _, source_rel = resolve_in_vault(vault_path_str, pattern.replace(DAILY_TOKEN, best))
    return today_rel, source_rel, best


def cmd_read_daily(vault_path_str: str, pattern: str) -> dict:
    today_rel, source_rel, source_date = resolve_daily(vault_path_str, pattern)
    res = cmd_read(vault_path_str, source_rel)
    res.update({
        "daily": True,
        "dailyPattern": pattern,
        "todayRelPath": today_rel,
        "sourceDate": source_date,
        "stale": source_rel != today_rel,
    })
    return res


def carry_over_content(source_text: str, today: datetime.date, source_title: str) -> str:
    """Unchecked tasks (with their nested lines) under their original section headings."""
    prefix = "To-Do List"
    if " — " in source_title:
        prefix = source_title.split(" — ", 1)[0].strip() or prefix
    title = f"# {prefix} — {today.strftime('%A')}, {today.strftime('%B')} {today.day}, {today.year}"

    out = [title, ""]
    pending_heading = None
    in_code = False
    # Indentation of the current top-level task block, and whether it is carried over.
    # Lines nested deeper belong to that block: copied if it is open, dropped if done.
    block_indent = None
    block_keep = False
    for line in source_text.splitlines():
        stripped = line.strip()
        if stripped.startswith("```") or stripped.startswith("~~~"):
            in_code = not in_code
            block_indent = None
            continue
        if in_code or not stripped:
            continue
        indent = len(line) - len(line.lstrip())
        if block_indent is not None and indent > block_indent:
            m_child = TASK_RE.match(line)
            if block_keep and not (m_child and m_child.group(2) != " "):
                out.append(line)
            continue
        block_indent = None
        if HEADING_RE.match(stripped) and indent == 0:
            if not stripped.startswith("# "):
                pending_heading = stripped
            continue
        m_task = TASK_RE.match(line)
        if not m_task:
            continue
        block_indent = indent
        block_keep = m_task.group(2) == " "
        if not block_keep:
            continue
        if pending_heading:
            if len(out) > 2:
                out.append("")
            out.append(pending_heading)
            pending_heading = None
        out.append(line)
    return "\n".join(out).rstrip() + "\n"


def cmd_start_today(vault_path_str: str, pattern: str) -> dict:
    if DAILY_TOKEN not in pattern:
        raise ValueError("start-today needs a {{date}} pin")
    today_rel, source_rel, _ = resolve_daily(vault_path_str, pattern)
    _, target, _ = resolve_in_vault(vault_path_str, today_rel)
    if target.exists():
        res = cmd_read_daily(vault_path_str, pattern)
        res["created"] = False
        return res
    source_text = ""
    source_title = ""
    if source_rel != today_rel:
        _, source_target, _ = resolve_in_vault(vault_path_str, source_rel)
        source_text = source_target.read_text(encoding="utf-8", errors="replace")
        source_title = parse_note_text(source_text, source_target.stem)["title"]
    content = carry_over_content(source_text, datetime.date.today(), source_title)
    target.parent.mkdir(parents=True, exist_ok=True)
    if target.exists():  # never overwrite, even if created in the meantime
        raise ValueError(f"{today_rel} already exists")
    atomic_write(target, content)
    res = cmd_read_daily(vault_path_str, pattern)
    res["created"] = True
    return res


def cmd_toggle_task(vault_path_str: str, rel_path_str: str, line_index: int) -> dict:
    _, target, rel_norm = resolve_in_vault(vault_path_str, rel_path_str)
    if not target.is_file():
        return {"ok": False, "error": f"Note does not exist: {rel_norm}"}
    raw = target.read_text(encoding="utf-8", errors="replace")
    trailing_newline = raw.endswith("\n")
    lines = raw.splitlines()
    if line_index < 0 or line_index >= len(lines):
        return {"ok": False, "error": "Task line index out of range"}

    m = TASK_RE.match(lines[line_index])
    if not m:
        return {"ok": False, "error": "Target line is not a Markdown checkbox"}

    new_mark = " " if m.group(2).lower() == "x" else "x"
    lines[line_index] = f"{m.group(1)}{new_mark}{m.group(3)}{m.group(4)}"
    updated = "\n".join(lines) + ("\n" if trailing_newline or len(lines) > 0 else "")
    atomic_write(target, updated)
    return cmd_read(vault_path_str, rel_norm)


def cmd_save(vault_path_str: str, rel_path_str: str, content: str) -> dict:
    _, target, rel_norm = resolve_in_vault(vault_path_str, rel_path_str)
    atomic_write(target, content)
    return cmd_read(vault_path_str, rel_norm)


def cmd_capture(vault_path_str: str, rel_path_str: str, mode: str, text: str) -> dict:
    daily = DAILY_TOKEN in rel_path_str
    expanded_rel = rel_path_str.replace(
        DAILY_TOKEN, datetime.date.today().isoformat()
    )
    _, target, rel_norm = resolve_in_vault(vault_path_str, expanded_rel)
    cleaned = text.strip()

    def result() -> dict:
        return cmd_read_daily(vault_path_str, rel_path_str) if daily else cmd_read(vault_path_str, rel_norm)

    if not cleaned:
        return result()
    # Capturing into a not-yet-started day carries the previous day's open tasks over first.
    if daily and not target.exists():
        cmd_start_today(vault_path_str, rel_path_str)

    if mode == "task":
        if cleaned.startswith("- [ ] ") or cleaned.startswith("- [x] "):
            entry = cleaned
        else:
            entry = f"- [ ] {cleaned}"
    elif mode == "timestamp":
        stamp = datetime.datetime.now().strftime("%H:%M")
        entry = f"- **{stamp}** {cleaned}"
    else:
        entry = f"- {cleaned}" if not cleaned.startswith("-") else cleaned

    if target.is_file():
        existing = target.read_text(encoding="utf-8", errors="replace")
        if existing and not existing.endswith("\n"):
            existing += "\n"
        updated = existing + entry + "\n"
    else:
        heading = f"# {target.stem}\n\n"
        updated = heading + entry + "\n"

    atomic_write(target, updated)
    return result()


def main() -> int:
    if len(sys.argv) < 2:
        print(json.dumps({"ok": False, "error": "Missing subcommand"}))
        return 1

    cmd = sys.argv[1]
    try:
        if cmd == "vaults":
            res = cmd_vaults()
        elif cmd == "recent":
            if len(sys.argv) < 3:
                raise ValueError("Usage: recent <vault_path> [limit]")
            lim = int(sys.argv[3]) if len(sys.argv) >= 4 else 20
            res = cmd_recent(sys.argv[2], lim)
        elif cmd == "read":
            if len(sys.argv) < 4:
                raise ValueError("Usage: read <vault_path> <rel_path>")
            if DAILY_TOKEN in sys.argv[3]:
                res = cmd_read_daily(sys.argv[2], sys.argv[3])
            else:
                res = cmd_read(sys.argv[2], sys.argv[3])
        elif cmd == "start-today":
            if len(sys.argv) < 4:
                raise ValueError("Usage: start-today <vault_path> <pattern_with_{{date}}>")
            res = cmd_start_today(sys.argv[2], sys.argv[3])
        elif cmd == "toggle-task":
            if len(sys.argv) < 5:
                raise ValueError("Usage: toggle-task <vault_path> <rel_path> <line_index>")
            res = cmd_toggle_task(sys.argv[2], sys.argv[3], int(sys.argv[4]))
        elif cmd == "save":
            if len(sys.argv) < 4:
                raise ValueError("Usage: save <vault_path> <rel_path> [content]")
            body = sys.argv[4] if len(sys.argv) >= 5 else sys.stdin.read()
            res = cmd_save(sys.argv[2], sys.argv[3], body)
        elif cmd == "capture":
            if len(sys.argv) < 5:
                raise ValueError("Usage: capture <vault_path> <rel_path> <mode> [text]")
            body = sys.argv[5] if len(sys.argv) >= 6 else sys.stdin.read()
            res = cmd_capture(sys.argv[2], sys.argv[3], sys.argv[4], body)
        else:
            raise ValueError(f"Unknown subcommand: {cmd}")
    except Exception as exc:
        print(json.dumps({"ok": False, "error": str(exc)}))
        return 1

    print(json.dumps(res, ensure_ascii=False))
    return 0 if res.get("ok", False) else 1


if __name__ == "__main__":
    sys.exit(main())
