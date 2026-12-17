#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

echo "[1/6] Checking manifest.json and i18n/*.json..."
jq -e '.schemaVersion == 1 and (.id | length > 0) and (.name | length > 0) and (.version | length > 0) and (.kinds | index("overlay") != null) and (.entryPoints.overlay == "HandoffPrompt.qml")' \
  "$ROOT_DIR/manifest.json" >/dev/null || fail "manifest.json schema check failed"

for f in "$ROOT_DIR"/i18n/*.json "$ROOT_DIR/defaults/prompts.json"; do
  jq -e . "$f" >/dev/null || fail "Invalid JSON: $f"
done

# Ensure every locale has every key from en.json.
en_keys=$(jq -r 'keys_unsorted[]' "$ROOT_DIR/i18n/en.json" | sort)
for f in "$ROOT_DIR"/i18n/*.json; do
  keys=$(jq -r 'keys_unsorted[]' "$f" | sort)
  [[ "$keys" == "$en_keys" ]] || fail "Key mismatch in $f vs en.json"
done

echo "[2/6] Checking for symlinks..."
link=$(find "$ROOT_DIR" -name .git -prune -o -type l -print -quit)
[[ -z $link ]] || fail "Symlink not allowed: $link"

echo "[3/6] Checking bash syntax..."
for sh in "$ROOT_DIR/paste.sh" "$ROOT_DIR/scripts/bind-keys.sh" "$ROOT_DIR/tests/test-plugin.sh"; do
  bash -n "$sh" || fail "bash -n failed on $sh"
done
if command -v shellcheck >/dev/null 2>&1; then
  shellcheck "$ROOT_DIR/paste.sh" "$ROOT_DIR/scripts/bind-keys.sh" "$ROOT_DIR/tests/test-plugin.sh"
fi

echo "[4/6] Running static QML safety audit..."
python3 - <<PY
import pathlib, re, sys

qml = pathlib.Path("$ROOT_DIR/HandoffPrompt.qml").read_text(encoding="utf-8")
if re.search(r'\beval\s*\(', qml):
    sys.exit("FAIL: eval() found in HandoffPrompt.qml")

# Verify every Text { ... } sets textFormat: Text.PlainText and TextEdit { ... } sets textFormat: TextEdit.PlainText.
for kind, expected in [("Text", "Text.PlainText"), ("TextEdit", "TextEdit.PlainText")]:
    for m in re.finditer(rf'\b{kind}\s*\{{', qml):
        start = m.end()
        depth = 1
        pos = start
        while pos < len(qml) and depth > 0:
            if qml[pos] == '{':
                depth += 1
            elif qml[pos] == '}':
                depth -= 1
            pos += 1
        block = qml[start:pos]
        if f"textFormat: {expected}" not in block:
            sys.exit(f"FAIL: {kind} block missing 'textFormat: {expected}'")
print("QML safety checks passed.")
PY

echo "[5/6] Testing paste.sh template expansion & edge cases with mocked Wayland clipboard..."
tmp_home=$(mktemp -d)
tmp_bin=$(mktemp -d)
tmp_repo=$(mktemp -d)
trap 'rm -rf "$tmp_home" "$tmp_bin" "$tmp_repo"' EXIT

git -C "$tmp_repo" init -q
git -C "$tmp_repo" checkout -q -b feat/viral-test

cat >"$tmp_bin/wl-copy" <<'EOF'
#!/bin/bash
set -euo pipefail
state="${MOCK_CLIP_FILE:?}"
if [[ ${1:-} == "--clear" ]]; then
  rm -f "$state"
  exit 0
fi
cat > "$state"
EOF
cat >"$tmp_bin/wl-paste" <<'EOF'
#!/bin/bash
set -euo pipefail
state="${MOCK_CLIP_FILE:?}"
if [[ ${1:-} == "--list-types" ]]; then
  [[ -f $state ]] && printf 'text/plain;charset=utf-8\n'
  exit 0
fi
[[ -f $state ]] || exit 1
cat "$state"
EOF
cat >"$tmp_bin/hyprctl" <<'EOF'
#!/bin/bash
if [[ ${1:-} == "dispatch" && ${2:-} == "o.universal_paste" ]]; then
  cat "${MOCK_CLIP_FILE:?}" > "${MOCK_PASTED_FILE:?}"
  exit 0
fi
exit 1
EOF
chmod +x "$tmp_bin/wl-copy" "$tmp_bin/wl-paste" "$tmp_bin/hyprctl"

export MOCK_CLIP_FILE="$tmp_home/clip.bin"
export MOCK_PASTED_FILE="$tmp_home/pasted.bin"
mkdir -p "$tmp_home/.config/omarchy"

# Case A: Paste with {{branch}}, {{cwd}}, {{clipboard}}, leading '--', and verify clipboard restore.
printf 'prior-user-clip' > "$MOCK_CLIP_FILE"
cat > "$tmp_home/.config/omarchy/handoff-prompts.json" <<'EOF'
{
  "version": 1,
  "activeId": "s1",
  "slots": [
    {"id": "s1", "name": "One", "text": "--leading-dashes {{branch}} {{cwd}} [{{clipboard}}]"},
    {"id": "s2", "name": "Two", "text": "Slot two body"}
  ]
}
EOF

PATH="$tmp_bin:$PATH" XDG_CONFIG_HOME="$tmp_home/.config" HANDOFF_PROMPT_CWD="$tmp_repo" \
  "$ROOT_DIR/paste.sh"

expected="--leading-dashes feat/viral-test $tmp_repo [prior-user-clip]"
actual=$(cat "$MOCK_PASTED_FILE")
[[ "$actual" == "$expected" ]] || fail "Template expansion mismatch: got '$actual', expected '$expected'"

restored=$(cat "$MOCK_CLIP_FILE")
[[ "$restored" == "prior-user-clip" ]] || fail "Clipboard was not restored: got '$restored'"

# Case B: --slot 2 --copy-only selects slot 2 cleanly.
PATH="$tmp_bin:$PATH" XDG_CONFIG_HOME="$tmp_home/.config" HANDOFF_PROMPT_CWD="$tmp_repo" \
  "$ROOT_DIR/paste.sh" --slot 2 --copy-only
slot2=$(cat "$MOCK_CLIP_FILE")
[[ "$slot2" == "Slot two body" ]] || fail "--slot 2 mismatch: got '$slot2'"

# Case C: Empty prompt exits non-zero and preserves existing clipboard.
printf 'keep-me' > "$MOCK_CLIP_FILE"
printf '   \n' > "$tmp_home/.config/omarchy/handoff-prompt.txt"
rm -f "$tmp_home/.config/omarchy/handoff-prompts.json"
if PATH="$tmp_bin:$PATH" XDG_CONFIG_HOME="$tmp_home/.config" "$ROOT_DIR/paste.sh" 2>/dev/null; then
  fail "Expected empty prompt to exit non-zero"
fi
[[ "$(cat "$MOCK_CLIP_FILE")" == "keep-me" ]] || fail "Empty prompt clobbered clipboard"

echo "[6/6] Running omarchy plugin validate (if available)..."
if command -v omarchy >/dev/null 2>&1; then
  omarchy plugin validate "$ROOT_DIR" || fail "omarchy plugin validate failed"
fi

echo "ALL TESTS PASSED"
