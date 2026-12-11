#!/bin/sh
# Linux/Omarchy Touchbar Antigravity hook: records live Gemini Antigravity session state.
# Usage (from ~/.gemini/config/hooks.json): antigravitybar-hook-linux.sh idle|working|waiting|done|end
# Writes ~/.gemini/antigravitybar/sessions/<conversation_id> as: state since workStart updated tool
# Always prints {} on stdout and exits 0.

state="$1"
dir="$HOME/.gemini/antigravitybar/sessions"
mkdir -p "$dir" 2>/dev/null

input=$(cat)

parsed=$(printf '%s' "$input" | python3 -c '
import json, re, sys
try:
    d = json.loads(sys.stdin.read() or "{}")
except Exception:
    d = {}
if not isinstance(d, dict):
    d = {}
sid = re.sub(r"[^A-Za-z0-9_-]", "", str(d.get("conversationId") or "")) or "default"
tc = d.get("toolCall") if isinstance(d.get("toolCall"), dict) else {}
tool = re.sub(r"[^A-Za-z0-9_.-]", "", str(tc.get("name") or ""))
event = re.sub(r"[^A-Za-z0-9_]", "", str(d.get("hookEventName") or ""))
reason = re.sub(r"[^A-Za-z0-9_]", "", str(d.get("terminationReason") or ""))
print(f"{sid}|{tool}|{event}|{reason}")
' 2>/dev/null || printf 'default|||\n')

IFS='|' read -r sid tool event reason <<EOF
$parsed
EOF
[ -z "$sid" ] && sid="default"

if [ "$event" = "PreToolUse" ] && { [ "$tool" = "ask_question" ] || [ "$tool" = "notify_user" ]; }; then
  state="waiting"
fi
if [ "$event" = "Stop" ] && [ "$reason" = "USER_CANCELED" ]; then
  state="idle"
fi

f="$dir/$sid"
if [ "$state" = "end" ]; then
  rm -f "$f"
  printf '{}\n'
  exit 0
fi

now=$(date +%s)
pstate=""
psince=$now
pwork=$now
if [ -f "$f" ]; then
  read -r pstate psince pwork _rest < "$f"
fi

since=$now
work=$now
case "$state" in
  working)
    if [ "$pstate" = "working" ] || [ "$pstate" = "waiting" ]; then work=$pwork; fi
    [ "$pstate" = "working" ] && since=$psince
    ;;
  waiting|done)
    if [ "$pstate" = "working" ] || [ "$pstate" = "waiting" ]; then work=$pwork; fi
    [ "$pstate" = "$state" ] && since=$psince
    ;;
esac

printf '%s %s %s %s %s\n' "$state" "$since" "$work" "$now" "$tool" > "$f.tmp" && mv -f "$f.tmp" "$f"
printf '{}\n'
exit 0
