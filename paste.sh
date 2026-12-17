#!/bin/bash
set -euo pipefail
umask 077

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy"
PROMPT_FILE="$CONFIG_DIR/handoff-prompt.txt"
DEFAULT_FILE="$SCRIPT_DIR/default-prompt.txt"

copy_only=false
restore_clipboard=true
restore_delay="${HANDOFF_RESTORE_DELAY:-0.25}"

usage() {
  cat <<'EOF'
Usage: paste.sh [OPTIONS]

Copy the saved Handoff Prompt verbatim to the Wayland clipboard, paste at the
focused cursor via Hyprland o.universal_paste, and restore the previous
clipboard contents (single primary MIME type).

Options:
  --copy-only     Copy prompt to clipboard without pasting or restoring
  --no-restore    Do not restore the previous clipboard after pasting
  -h, --help      Show this help message
EOF
}

notify_err() {
  local msg="$1"
  echo "handoff-prompt: $msg" >&2
  if command -v omarchy-notification-send >/dev/null 2>&1; then
    omarchy-notification-send -u critical "Handoff Prompt" "$msg" >/dev/null 2>&1 || true
  fi
}

while (( $# > 0 )); do
  case "$1" in
    --copy-only)
      copy_only=true
      shift
      ;;
    --no-restore)
      restore_clipboard=false
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      notify_err "Unknown option: $1"
      exit 2
      ;;
  esac
done

for cmd in wl-copy wl-paste; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    notify_err "Missing required dependency: $cmd (install wl-clipboard)"
    exit 1
  fi
done

if [[ $copy_only != true ]] && ! command -v hyprctl >/dev/null 2>&1; then
  notify_err "Missing required dependency: hyprctl"
  exit 1
fi

src_file=""
if [[ -f $PROMPT_FILE ]]; then
  src_file="$PROMPT_FILE"
elif [[ -f $DEFAULT_FILE ]]; then
  src_file="$DEFAULT_FILE"
else
  notify_err "No prompt file found ($PROMPT_FILE)."
  exit 1
fi

MAX_BYTES=1048576
tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT

head -c "$MAX_BYTES" "$src_file" > "$tmp_dir/payload"
if [[ -z $(tr -d '[:space:]' < "$tmp_dir/payload") ]]; then
  notify_err "Prompt is empty. Press Super+Alt+V to add text."
  exit 1
fi

# Snapshot current primary clipboard MIME (capped at 1 MiB) before overwriting.
has_prev_clip=0
prev_mime=""
if [[ $copy_only != true && $restore_clipboard == true ]]; then
  if clip_types=$(timeout 1s wl-paste --list-types 2>/dev/null || true); then
    if grep -qE '^(text/|UTF8_STRING|STRING|TEXT)' <<<"$clip_types"; then
      if grep -qxF 'text/plain;charset=utf-8' <<<"$clip_types"; then
        prev_mime='text/plain;charset=utf-8'
      elif grep -qxF 'text/plain' <<<"$clip_types"; then
        prev_mime='text/plain'
      else
        prev_mime=$(grep -m1 -E '^(text/|UTF8_STRING|STRING|TEXT)' <<<"$clip_types")
      fi
      if timeout 1s wl-paste --type "$prev_mime" --no-newline 2>/dev/null | head -c "$MAX_BYTES" >"$tmp_dir/prev_clip"; then
        if [[ -s "$tmp_dir/prev_clip" ]]; then
          has_prev_clip=1
        fi
      fi
    elif [[ -n ${clip_types//[[:space:]]/} ]]; then
      if grep -qxF 'image/png' <<<"$clip_types"; then
        prev_mime='image/png'
      else
        prev_mime=$(head -n1 <<<"$clip_types")
      fi
      if timeout 1s wl-paste --type "$prev_mime" 2>/dev/null | head -c "$MAX_BYTES" >"$tmp_dir/prev_clip"; then
        if [[ -s "$tmp_dir/prev_clip" ]]; then
          has_prev_clip=1
        fi
      fi
    fi
  fi
fi

if ! wl-copy -- < "$tmp_dir/payload" >/dev/null 2>&1; then
  notify_err "wl-copy failed to set clipboard."
  exit 1
fi

# Poll Wayland clipboard ownership before dispatching paste.
ready=0
for _ in $(seq 1 25); do
  if timeout 0.2s wl-paste --no-newline 2>/dev/null | cmp -s "$tmp_dir/payload" -; then
    ready=1
    break
  fi
  sleep 0.02
done

if (( ready == 0 )); then
  notify_err "Clipboard did not update in time after wl-copy."
  exit 1
fi

if [[ $copy_only == true ]]; then
  exit 0
fi

disp_out=$(hyprctl dispatch 'o.universal_paste' 2>&1 || true)
if [[ -n $disp_out && $disp_out != "ok" ]]; then
  notify_err "Hyprland paste failed ($disp_out). Ensure Omarchy provides o.universal_paste."
  exit 1
fi

if [[ $restore_clipboard == true ]]; then
  sleep "$restore_delay"
  if (( has_prev_clip == 1 )) && [[ -n $prev_mime ]]; then
    wl-copy --type "$prev_mime" -- < "$tmp_dir/prev_clip" >/dev/null 2>&1 || true
  else
    wl-copy --clear >/dev/null 2>&1 || true
  fi
fi
