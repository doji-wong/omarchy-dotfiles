#!/bin/bash
# Master updater for all AI agent usage collectors

set -u

# 1. Run standard Omarchy agent usage update (excluding agy since antigravity.py collects rich Antigravity stats)
if [[ -x /usr/bin/omarchy-agent-usage-update ]]; then
  /usr/bin/omarchy-agent-usage-update --except agy "$@" 2>/dev/null || true
fi
rm -f "${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/agents/usage/agy.json"

# 2. Run Antigravity collector
if [[ -x "$HOME/.config/omarchy/agents/collectors/antigravity.py" ]]; then
  "$HOME/.config/omarchy/agents/collectors/antigravity.py" --write "$@" >/dev/null 2>&1 || true
fi

# 3. Run Custom / Multi-account collector
if [[ -x "$HOME/.config/omarchy/agents/collectors/custom_account.py" ]]; then
  "$HOME/.config/omarchy/agents/collectors/custom_account.py" --write >/dev/null 2>&1 || true
fi

exit 0
