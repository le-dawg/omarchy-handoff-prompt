#!/bin/bash
set -euo pipefail

# Opt-in helper to add Handoff Prompt shortcuts to ~/.config/hypr/bindings.lua.
# Never runs automatically on plugin install; creates a timestamped backup and rolls
# back automatically if Hyprland reports any configuration errors.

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

has_paste=0
has_edit=0
grep -qE 'paste\.sh' "$BINDINGS_FILE" && has_paste=1
grep -qE 'panel\s*=\s*"le-dawg\.handoff-prompt"' "$BINDINGS_FILE" && has_edit=1

if (( has_paste == 1 && has_edit == 1 )); then
  echo "Both Handoff Prompt bindings are already present in $BINDINGS_FILE."
  exit 0
fi

if grep -qE 'SUPER \+ SHIFT \+ V|SUPER \+ ALT \+ V' "$BINDINGS_FILE"; then
  echo "Warning: $BINDINGS_FILE already references SUPER + SHIFT + V or SUPER + ALT + V." >&2
  echo "Add or rebind manually using o.rebind(...) to avoid overriding an existing binding." >&2
  exit 1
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

{
  echo ""
  echo "-- Handoff prompt: paste saved text at cursor, or edit it in an overlay."
  if (( has_paste == 0 )); then
    echo 'o.bind("SUPER + SHIFT + V", "Paste handoff prompt", (os.getenv("HOME") or "") .. "/.config/omarchy/plugins/le-dawg.handoff-prompt/paste.sh")'
  fi
  if (( has_edit == 0 )); then
    echo 'o.bind("SUPER + ALT + V", "Edit handoff prompt", { panel = "le-dawg.handoff-prompt" })'
  fi
} >>"$BINDINGS_FILE"

if command -v hyprctl >/dev/null 2>&1; then
  hyprctl reload >/dev/null
  errors=$(hyprctl configerrors || true)
  if [[ -n $errors ]]; then
    echo "Hyprland config errors detected; restoring $backup:" >&2
    echo "$errors" >&2
    cp "$backup" "$BINDINGS_FILE"
    hyprctl reload >/dev/null || true
    exit 1
  fi
fi

echo "Added Handoff Prompt bindings and reloaded Hyprland."
