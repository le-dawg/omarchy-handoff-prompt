#!/bin/bash
set -euo pipefail

file="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/handoff-prompt.txt"
default_text="Generate massive MECE complete handoff starting prompt for new agent session to frontier model. Include all facts and sources etc."

if [[ -r $file ]]; then
  if [[ ! -s $file ]]; then
    exit 0
  fi
  wl-copy --type text/plain < "$file" >/dev/null 2>&1
else
  printf '%s' "$default_text" | wl-copy --type text/plain >/dev/null 2>&1
fi

if [[ ${1:-} == "--copy-only" ]]; then
  exit 0
fi

sleep 0.1
hyprctl dispatch 'o.universal_paste' >/dev/null 2>&1 || true
