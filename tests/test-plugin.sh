#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

echo "[1/7] Validating manifest schema (Omarchy plugin contract)..."
python3 - <<PY
import json, pathlib, re, sys

root = pathlib.Path("$ROOT_DIR")
manifest_path = root / "manifest.json"
m = json.loads(manifest_path.read_text(encoding="utf-8"))
if m.get("schemaVersion") != 1:
    sys.exit("FAIL: schemaVersion must be 1")
for field in ("id", "name", "version", "kinds", "entryPoints"):
    if field not in m:
        sys.exit(f"FAIL: missing field {field}")
pid = m["id"]
if not re.match(r"^[A-Za-z0-9][A-Za-z0-9._-]*$", pid) or ".." in pid or pid.startswith("omarchy."):
    sys.exit(f"FAIL: invalid id {pid}")
if not isinstance(m["kinds"], list) or not m["kinds"]:
    sys.exit("FAIL: kinds must be non-empty list")
ep = m["entryPoints"]
if not isinstance(ep, dict):
    sys.exit("FAIL: entryPoints must be object")
for k, v in ep.items():
    if not isinstance(v, str) or not v or v.startswith("/") or ".." in v or "\n" in v:
        sys.exit(f"FAIL: unsafe entryPoint {k}: {v}")
    if not (root / v).is_file():
        sys.exit(f"FAIL: missing entryPoint file {v}")
kind_map = {"bar": "bar", "bar-widget": "barWidget", "menu": "menu", "overlay": "overlay", "panel": "panel", "service": "service"}
for k in m["kinds"]:
    if k in kind_map and kind_map[k] not in ep:
        sys.exit(f"FAIL: kind {k} missing entryPoints.{kind_map[k]}")
print("Manifest schema contract passed.")
PY

echo "[2/7] Checking i18n/*.json and default-prompt.txt..."
[[ -s "$ROOT_DIR/default-prompt.txt" ]] || fail "default-prompt.txt missing or empty"
for f in "$ROOT_DIR"/i18n/*.json; do
  jq -e . "$f" >/dev/null || fail "Invalid JSON: $f"
done

en_keys=$(jq -r 'keys_unsorted[]' "$ROOT_DIR/i18n/en.json" | sort)
for f in "$ROOT_DIR"/i18n/*.json; do
  keys=$(jq -r 'keys_unsorted[]' "$f" | sort)
  [[ "$keys" == "$en_keys" ]] || fail "Key mismatch in $f vs en.json"
done

echo "[3/7] Checking for symlinks..."
link=$(find "$ROOT_DIR" -name .git -prune -o -type l -print -quit)
[[ -z $link ]] || fail "Symlink not allowed: $link"

echo "[4/7] Checking bash syntax & shellcheck..."
for sh in "$ROOT_DIR/paste.sh" "$ROOT_DIR/scripts/bind-keys.sh" "$ROOT_DIR/tests/test-plugin.sh"; do
  bash -n "$sh" || fail "bash -n failed on $sh"
done
if command -v shellcheck >/dev/null 2>&1; then
  shellcheck "$ROOT_DIR/paste.sh" "$ROOT_DIR/scripts/bind-keys.sh" "$ROOT_DIR/tests/test-plugin.sh"
fi

echo "[5/7] Running comment-aware QML safety audit..."
python3 - <<PY
import pathlib, re, sys

raw = pathlib.Path("$ROOT_DIR/HandoffPrompt.qml").read_text(encoding="utf-8")
stripped = re.sub(r'//[^\n]*', '', raw)
stripped = re.sub(r'/\*.*?\*/', '', stripped, flags=re.S)
if re.search(r'\beval\s*\(', stripped):
    sys.exit("FAIL: eval() found in HandoffPrompt.qml")

def scan_blocks(text, kind, expected):
    pattern = re.compile(rf'(?<![A-Za-z0-9_.]){kind}\s*\{{')
    for m in pattern.finditer(text):
        pos = m.end()
        depth = 1
        in_str = None
        esc = False
        while pos < len(text) and depth > 0:
            ch = text[pos]
            if in_str:
                if esc:
                    esc = False
                elif ch == '\\\\':
                    esc = True
                elif ch == in_str:
                    in_str = None
            else:
                if ch in ('"', "'"):
                    in_str = ch
                elif ch == '{':
                    depth += 1
                elif ch == '}':
                    depth -= 1
            pos += 1
        block = text[m.end():pos-1]
        if f"textFormat: {expected}" not in block:
            sys.exit(f"FAIL: {kind} block missing 'textFormat: {expected}'")

scan_blocks(stripped, "Text", "Text.PlainText")
scan_blocks(stripped, "TextEdit", "TextEdit.PlainText")
print("QML safety checks passed.")
PY

echo "[6/7] Testing paste.sh behavior & edge cases with mocked Wayland clipboard..."
tmp_home=$(mktemp -d)
tmp_bin=$(mktemp -d)
trap 'rm -rf "$tmp_home" "$tmp_bin"' EXIT

cat >"$tmp_bin/wl-copy" <<'EOF'
#!/bin/bash
set -euo pipefail
state="${MOCK_CLIP_FILE:?}"
mime_file="${MOCK_CLIP_MIME_FILE:?}"
if [[ ${1:-} == "--clear" ]]; then
  rm -f "$state" "$mime_file"
  exit 0
fi
mime="text/plain;charset=utf-8"
while (( $# > 0 )); do
  case "$1" in
    --type) mime="$2"; shift 2 ;;
    --) shift; break ;;
    *) shift ;;
  esac
done
printf '%s\n' "$mime" > "$mime_file"
cat > "$state"
EOF
cat >"$tmp_bin/wl-paste" <<'EOF'
#!/bin/bash
set -euo pipefail
state="${MOCK_CLIP_FILE:?}"
mime_file="${MOCK_CLIP_MIME_FILE:?}"
if [[ ${1:-} == "--list-types" ]]; then
  [[ -f $mime_file ]] && cat "$mime_file"
  exit 0
fi
[[ -f $state ]] || exit 1
if [[ ${MOCK_STALL_PASTE:-0} == "1" ]]; then
  printf 'stale'
  exit 0
fi
cat "$state"
EOF
cat >"$tmp_bin/hyprctl" <<'EOF'
#!/bin/bash
if [[ ${MOCK_HYPR_FAIL:-0} == "1" ]]; then
  echo "Invalid dispatcher"
  exit 0
fi
if [[ ${1:-} == "dispatch" && ${2:-} == "o.universal_paste" ]]; then
  cat "${MOCK_CLIP_FILE:?}" > "${MOCK_PASTED_FILE:?}"
  echo "ok"
  exit 0
fi
exit 1
EOF
cat >"$tmp_bin/omarchy-notification-send" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >> "${MOCK_NOTIFY_LOG:?}"
EOF
chmod +x "$tmp_bin/wl-copy" "$tmp_bin/wl-paste" "$tmp_bin/hyprctl" "$tmp_bin/omarchy-notification-send"

export MOCK_CLIP_FILE="$tmp_home/clip.bin"
export MOCK_CLIP_MIME_FILE="$tmp_home/clip.mime"
export MOCK_PASTED_FILE="$tmp_home/pasted.bin"
export MOCK_NOTIFY_LOG="$tmp_home/notify.log"
mkdir -p "$tmp_home/.config/omarchy"

# Case A: Verbatim paste (literal {{date}} and leading '--' stay untouched) + text clipboard restore.
printf 'prior-user-clip' > "$MOCK_CLIP_FILE"
printf 'text/plain;charset=utf-8\n' > "$MOCK_CLIP_MIME_FILE"
printf '%s' '--leading-dashes literal {{date}} prompt' > "$tmp_home/.config/omarchy/handoff-prompt.txt"

PATH="$tmp_bin:$PATH" XDG_CONFIG_HOME="$tmp_home/.config" HANDOFF_RESTORE_DELAY="0.01" \
  "$ROOT_DIR/paste.sh"

[[ "$(cat "$MOCK_PASTED_FILE")" == "--leading-dashes literal {{date}} prompt" ]] || fail "Case A verbatim paste mismatch"
[[ "$(cat "$MOCK_CLIP_FILE")" == "prior-user-clip" ]] || fail "Case A clipboard not restored"

# Case B: Binary image/png clipboard snapshot & restore.
printf '\x89PNG\r\n\x1a\nFAKEPNG' > "$MOCK_CLIP_FILE"
printf 'image/png\n' > "$MOCK_CLIP_MIME_FILE"
PATH="$tmp_bin:$PATH" XDG_CONFIG_HOME="$tmp_home/.config" HANDOFF_RESTORE_DELAY="0.01" \
  "$ROOT_DIR/paste.sh"
[[ "$(cat "$MOCK_CLIP_MIME_FILE")" == "image/png" ]] || fail "Case B binary MIME not restored"
cmp -s <(printf '\x89PNG\r\n\x1a\nFAKEPNG') "$MOCK_CLIP_FILE" || fail "Case B binary bytes corrupted"

# Case C: --no-restore leaves prompt in clipboard.
PATH="$tmp_bin:$PATH" XDG_CONFIG_HOME="$tmp_home/.config" "$ROOT_DIR/paste.sh" --no-restore
[[ "$(cat "$MOCK_CLIP_FILE")" == "--leading-dashes literal {{date}} prompt" ]] || fail "Case C --no-restore failed"

# Case D: Fallback to default-prompt.txt when user file does not exist (--copy-only).
rm -f "$tmp_home/.config/omarchy/handoff-prompt.txt"
PATH="$tmp_bin:$PATH" XDG_CONFIG_HOME="$tmp_home/.config" "$ROOT_DIR/paste.sh" --copy-only
cmp -s "$ROOT_DIR/default-prompt.txt" "$MOCK_CLIP_FILE" || fail "Case D default-prompt.txt fallback mismatch"

# Case E: Hyprland stdout 'Invalid dispatcher' with exit 0 must fail cleanly.
if MOCK_HYPR_FAIL=1 PATH="$tmp_bin:$PATH" XDG_CONFIG_HOME="$tmp_home/.config" "$ROOT_DIR/paste.sh" 2>/dev/null; then
  fail "Case E expected hyprctl stdout error to fail"
fi

# Case F: Clipboard polling timeout (ready == 0) must fail cleanly.
if MOCK_STALL_PASTE=1 PATH="$tmp_bin:$PATH" XDG_CONFIG_HOME="$tmp_home/.config" "$ROOT_DIR/paste.sh" 2>/dev/null; then
  fail "Case F expected polling failure to exit non-zero"
fi

# Case G: Empty prompt exits non-zero and preserves existing clipboard.
printf 'keep-me' > "$MOCK_CLIP_FILE"
printf 'text/plain\n' > "$MOCK_CLIP_MIME_FILE"
printf '   \n' > "$tmp_home/.config/omarchy/handoff-prompt.txt"
if PATH="$tmp_bin:$PATH" XDG_CONFIG_HOME="$tmp_home/.config" "$ROOT_DIR/paste.sh" 2>/dev/null; then
  fail "Case G expected empty prompt to fail"
fi
[[ "$(cat "$MOCK_CLIP_FILE")" == "keep-me" ]] || fail "Case G clobbered clipboard"

# Case H: Missing dependency check.
if PATH="/bin" XDG_CONFIG_HOME="$tmp_home/.config" "$ROOT_DIR/paste.sh" --copy-only 2>/dev/null; then
  fail "Case H expected missing wl-copy to fail"
fi

echo "[7/7] Running omarchy plugin validate (if available)..."
if command -v omarchy >/dev/null 2>&1; then
  omarchy plugin validate "$ROOT_DIR" || fail "omarchy plugin validate failed"
fi

echo "ALL TESTS PASSED"
