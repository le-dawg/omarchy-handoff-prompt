#!/bin/bash
set -euo pipefail

# Opt-in helper to add Handoff Prompt shortcuts to ~/.config/hypr/bindings.lua.
# Never runs automatically on plugin install; creates a timestamped backup first.

BINDINGS_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/bindings.lua"
ASSUME_YES=0

if [[ ${1:-} == "--yes" || ${1:-} == "-y" ]]; then
  ASSUME_YES=1
elif [[ ${1:-} == "-h" || ${1:-} == "--help" ]]; then
  echo "Usage: $(basename "$0") [--yes]"
  echo "Adds SUPER + SHIFT + V (paste) and SUPER + ALT + V (edit) to $BINDINGS_FILE."
  exit 0
fi

if [[ ! -f $BINDINGS_FILE ]]; then
  echo "Error: $BINDINGS_FILE not found." >&2
  exit 1
fi

if grep -qF 'le-dawg.handoff-prompt' "$BINDINGS_FILE"; then
  echo "Handoff Prompt bindings are already present in $BINDINGS_FILE."
  exit 0
fi

if (( ASSUME_YES == 0 )); then
  if [[ ! -t 0 ]]; then
    echo "Refusing to edit $BINDINGS_FILE non-interactively without --yes." >&2
    exit 1
  fi
  read -r -p "Add SUPER+SHIFT+V and SUPER+ALT+V to $BINDINGS_FILE? [y/N] " reply
  [[ $reply =~ ^[Yy]$ ]] || { echo "Aborted."; exit 0; }
fi

backup="${BINDINGS_FILE}.bak.$(date +%s)"
cp "$BINDINGS_FILE" "$backup"
echo "Backed up $BINDINGS_FILE to $backup"

cat >>"$BINDINGS_FILE" <<'EOF'

-- Handoff prompt: paste saved text at cursor, or edit it in an overlay.
o.bind("SUPER + SHIFT + V", "Paste handoff prompt", (os.getenv("HOME") or "") .. "/.config/omarchy/plugins/le-dawg.handoff-prompt/paste.sh")
o.bind("SUPER + ALT + V", "Edit handoff prompt", { panel = "le-dawg.handoff-prompt" })
EOF

if command -v hyprctl >/dev/null 2>&1; then
  hyprctl reload >/dev/null
  errors=$(hyprctl configerrors || true)
  if [[ -n $errors ]]; then
    echo "Hyprland config errors detected:" >&2
    echo "$errors" >&2
    exit 1
  fi
fi

echo "Added Handoff Prompt bindings and reloaded Hyprland."
