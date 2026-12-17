#!/bin/bash
set -euo pipefail
umask 077

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy"
LIBRARY_FILE="$CONFIG_DIR/handoff-prompts.json"
LEGACY_FILE="$CONFIG_DIR/handoff-prompt.txt"
DEFAULT_LIBRARY="$SCRIPT_DIR/defaults/prompts.json"

copy_only=false
restore_clipboard=true
slot_arg=""

usage() {
  cat <<'EOF'
Usage: paste.sh [OPTIONS]

Copy the active (or selected) Handoff Prompt slot to the Wayland clipboard,
expand template tokens ({{date}}, {{time}}, {{cwd}}, {{branch}}, {{clipboard}}),
paste at the focused cursor via Hyprland o.universal_paste, and restore the
previous clipboard contents.

Options:
  --slot <id|index|name>  Use a specific prompt slot (1-based index, id, or name)
  --copy-only             Copy expanded prompt to clipboard without pasting/restoring
  --no-restore            Do not restore the previous clipboard after pasting
  -h, --help              Show this help message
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
    --slot)
      if (( $# < 2 )); then
        notify_err "--slot requires a value"
        exit 2
      fi
      slot_arg="$2"
      shift 2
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

for cmd in wl-copy wl-paste python3; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    notify_err "Missing required dependency: $cmd (install wl-clipboard and python3)"
    exit 1
  fi
done

if [[ $copy_only != true ]] && ! command -v hyprctl >/dev/null 2>&1; then
  notify_err "Missing required dependency: hyprctl"
  exit 1
fi

tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT

# Snapshot current clipboard before modifying it (for {{clipboard}} and restore).
has_prev_clip=0
prev_mime=""
prev_is_text=0
if clip_types=$(timeout 1s wl-paste --list-types 2>/dev/null || true); then
  if grep -qE '^(text/|UTF8_STRING|STRING|TEXT)' <<<"$clip_types"; then
    if grep -qxF 'text/plain;charset=utf-8' <<<"$clip_types"; then
      prev_mime='text/plain;charset=utf-8'
    elif grep -qxF 'text/plain' <<<"$clip_types"; then
      prev_mime='text/plain'
    else
      prev_mime=$(grep -m1 -E '^(text/|UTF8_STRING|STRING|TEXT)' <<<"$clip_types")
    fi
    if timeout 1s wl-paste --type "$prev_mime" --no-newline >"$tmp_dir/prev_clip" 2>/dev/null; then
      has_prev_clip=1
      prev_is_text=1
    fi
  elif [[ -n ${clip_types//[[:space:]]/} ]]; then
    if grep -qxF 'image/png' <<<"$clip_types"; then
      prev_mime='image/png'
    else
      prev_mime=$(head -n1 <<<"$clip_types")
    fi
    if timeout 1s wl-paste --type "$prev_mime" >"$tmp_dir/prev_clip" 2>/dev/null && [[ -s "$tmp_dir/prev_clip" ]]; then
      has_prev_clip=1
    fi
  fi
fi

# Resolve raw prompt + safe template expansion in Python (no shell eval/interpolation).
export HP_LIBRARY_FILE="$LIBRARY_FILE"
export HP_LEGACY_FILE="$LEGACY_FILE"
export HP_DEFAULT_LIBRARY="$DEFAULT_LIBRARY"
export HP_SLOT_ARG="$slot_arg"
export HP_PREV_CLIP="$tmp_dir/prev_clip"
export HP_PREV_IS_TEXT="$prev_is_text"
export HP_OUT_FILE="$tmp_dir/expanded.txt"

set +e
python3 - <<'PY'
import datetime
import json
import os
import pathlib
import subprocess
import sys

library_path = pathlib.Path(os.environ["HP_LIBRARY_FILE"])
legacy_path = pathlib.Path(os.environ["HP_LEGACY_FILE"])
default_path = pathlib.Path(os.environ["HP_DEFAULT_LIBRARY"])
slot_arg = os.environ.get("HP_SLOT_ARG", "").strip()
prev_clip_path = pathlib.Path(os.environ["HP_PREV_CLIP"])
prev_is_text = os.environ.get("HP_PREV_IS_TEXT") == "1"
out_path = pathlib.Path(os.environ["HP_OUT_FILE"])


def load_json(path):
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        if isinstance(data, dict) and isinstance(data.get("slots"), list) and data["slots"]:
            return data
    except Exception:
        pass
    return None


def pick_slot(slots, active_id, selector):
    if selector:
        if selector.isdigit():
            idx = int(selector) - 1
            if 0 <= idx < len(slots):
                return slots[idx]
        low = selector.lower()
        for s in slots:
            if str(s.get("id", "")).lower() == low or str(s.get("name", "")).lower() == low:
                return s
        return None
    if active_id:
        for s in slots:
            if s.get("id") == active_id:
                return s
    return slots[0] if slots else None


raw_text = None
lib = load_json(library_path) if library_path.is_file() else None
if lib is not None:
    chosen = pick_slot(lib["slots"], lib.get("activeId", ""), slot_arg)
    if chosen is None:
        print(f"Slot not found: {slot_arg}", file=sys.stderr)
        sys.exit(3)
    raw_text = str(chosen.get("text", ""))
else:
    default_lib = load_json(default_path)
    default_slots = default_lib["slots"] if default_lib else []
    legacy_text = legacy_path.read_text(encoding="utf-8") if legacy_path.is_file() else None
    if not slot_arg:
        if legacy_text is not None:
            raw_text = legacy_text
        elif default_slots:
            raw_text = str(default_slots[0].get("text", ""))
    else:
        if legacy_text is not None and default_slots:
            default_slots[0]["text"] = legacy_text
        chosen = pick_slot(default_slots, "", slot_arg)
        if chosen is None:
            print(f"Slot not found: {slot_arg}", file=sys.stderr)
            sys.exit(3)
        raw_text = str(chosen.get("text", ""))

if not raw_text or not raw_text.strip():
    print("Active prompt is empty. Press Super+Alt+V to add text.", file=sys.stderr)
    sys.exit(4)


def resolve_cwd():
    env_cwd = os.environ.get("HANDOFF_PROMPT_CWD", "").strip()
    if env_cwd:
        return env_cwd
    try:
        out = subprocess.check_output(["hyprctl", "activewindow", "-j"], stderr=subprocess.DEVNULL, timeout=0.6, text=True)
        pid = json.loads(out).get("pid")
        if isinstance(pid, int) and pid > 0:
            # Prefer a shell/editor child process cwd (e.g. foot/alacritty spawns child shell).
            children_file = pathlib.Path(f"/proc/{pid}/task/{pid}/children")
            candidate_pids = []
            if children_file.is_file():
                for tok in reversed(children_file.read_text().split()):
                    if tok.isdigit():
                        candidate_pids.append(int(tok))
            candidate_pids.append(pid)
            for cpid in candidate_pids:
                cwd_link = pathlib.Path(f"/proc/{cpid}/cwd")
                if cwd_link.exists():
                    return str(cwd_link.resolve())
    except Exception:
        pass
    return os.getcwd()


def resolve_branch(cwd_path):
    for args in (["symbolic-ref", "--short", "HEAD"], ["rev-parse", "--abbrev-ref", "HEAD"]):
        try:
            out = subprocess.check_output(
                ["git", "-C", cwd_path] + args,
                stderr=subprocess.DEVNULL,
                timeout=0.6,
                text=True,
            ).strip()
            if out:
                return out
        except Exception:
            pass
    return "no-git"


expanded = raw_text
if "{{" in raw_text:
    now = datetime.datetime.now()
    real_cwd = resolve_cwd()
    home = str(pathlib.Path.home())
    display_cwd = "~" + real_cwd[len(home):] if real_cwd == home or real_cwd.startswith(home + "/") else real_cwd
    clip_text = ""
    if prev_is_text and prev_clip_path.is_file():
        clip_text = prev_clip_path.read_text(encoding="utf-8", errors="replace")
    branch = resolve_branch(real_cwd) if "{{branch}}" in raw_text else ""

    replacements = {
        "{{date}}": now.strftime("%Y-%m-%d"),
        "{{time}}": now.strftime("%H:%M"),
        "{{cwd}}": display_cwd,
        "{{branch}}": branch,
        "{{clipboard}}": clip_text,
    }
    for token, val in replacements.items():
        if token in expanded:
            expanded = expanded.replace(token, val)

out_path.write_text(expanded, encoding="utf-8")
PY
py_rc=$?
set -e

if (( py_rc != 0 )); then
  if (( py_rc == 3 )); then
    notify_err "Prompt slot '$slot_arg' not found."
  elif (( py_rc == 4 )); then
    notify_err "Active prompt is empty. Press Super+Alt+V to add text."
  else
    notify_err "Failed to load or expand prompt (exit $py_rc)."
  fi
  exit 1
fi

if ! wl-copy --type text/plain < "$tmp_dir/expanded.txt" >/dev/null 2>&1; then
  notify_err "wl-copy failed to set clipboard."
  exit 1
fi

# Wait until Wayland clipboard reflects our bytes instead of relying on a fixed blind sleep.
ready=0
for _ in $(seq 1 25); do
  if timeout 0.2s wl-paste --no-newline 2>/dev/null | cmp -s "$tmp_dir/expanded.txt" -; then
    ready=1
    break
  fi
  sleep 0.02
done

if (( ready == 0 )) && [[ $copy_only == true ]]; then
  notify_err "Clipboard did not update in time after wl-copy."
  exit 1
fi

if [[ $copy_only == true ]]; then
  exit 0
fi

if ! hyprctl dispatch 'o.universal_paste' >/dev/null 2>&1; then
  notify_err "Hyprland paste dispatch (o.universal_paste) failed."
  exit 1
fi

if [[ $restore_clipboard == true ]]; then
  sleep 0.16
  if (( has_prev_clip == 1 )) && [[ -n $prev_mime ]]; then
    wl-copy --type "$prev_mime" < "$tmp_dir/prev_clip" >/dev/null 2>&1 || true
  else
    wl-copy --clear >/dev/null 2>&1 || true
  fi
fi
