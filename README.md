<div align="center">

# Handoff Prompt

**A minimalist Omarchy shell overlay to edit a saved handoff prompt and paste it at the cursor without losing your clipboard.**

[![CI](https://github.com/le-dawg/omarchy-handoff-prompt/actions/workflows/ci.yml/badge.svg)](https://github.com/le-dawg/omarchy-handoff-prompt/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

</div>

![Handoff Prompt overlay in Omarchy](preview.png)

## How It Works

- **`Super + Shift + V`** — Reads `~/.config/omarchy/handoff-prompt.txt`, copies it to the Wayland clipboard, polls `wl-paste` until ready, pastes at the focused cursor via Hyprland's `o.universal_paste` (`Ctrl+Shift+V` in terminals, `Ctrl+V` everywhere else), and restores your previous clipboard.
- **`Super + Alt + V`** — Opens the small **Handoff Prompt** overlay (matched to your active Omarchy theme) to edit and save the text (`Ctrl+Enter` or `Ctrl+S` to save, `Esc` to cancel).

## Install

```bash
omarchy plugin add https://github.com/le-dawg/omarchy-handoff-prompt.git --enable
```

## Keybindings

Omarchy plugins cannot register Hyprland keybindings automatically. Add them either with the opt-in helper or manually:

### Option A: Opt-in helper (checks conflicts, backs up `bindings.lua`, rolls back on error)
```bash
~/.config/omarchy/plugins/le-dawg.handoff-prompt/scripts/bind-keys.sh
```

### Option B: Manual (`~/.config/hypr/bindings.lua`)
```lua
-- Handoff prompt: paste saved text at cursor, or edit it in an overlay.
o.bind("SUPER + SHIFT + V", "Paste handoff prompt", (os.getenv("HOME") or "") .. "/.config/omarchy/plugins/le-dawg.handoff-prompt/paste.sh")
o.bind("SUPER + ALT + V", "Edit handoff prompt", { panel = "le-dawg.handoff-prompt" })
```

Toggle the overlay anytime via IPC:
```bash
omarchy-shell shell toggle le-dawg.handoff-prompt
```

## CLI Options (`paste.sh`)

- `--copy-only` — Copy the prompt to the clipboard without pasting or restoring.
- `--no-restore` — Paste without restoring the previous clipboard.
- `HANDOFF_RESTORE_DELAY` — Seconds to wait after `o.universal_paste` before restoring the prior clipboard (default: `0.25`).

## Update & Remove

```bash
# Update
omarchy plugin update le-dawg.handoff-prompt

# Remove
omarchy plugin remove le-dawg.handoff-prompt
```

Then remove the `le-dawg.handoff-prompt` lines from `~/.config/hypr/bindings.lua` (`hyprctl reload`), and optionally remove `~/.config/omarchy/handoff-prompt.txt`.

## Dependencies

All required tools ship with a standard Omarchy desktop:
- `omarchy-shell` (Quickshell + `qs.Commons` / `qs.Ui`)
- `hyprland` (with Omarchy's `o.universal_paste` dispatcher)
- `wl-clipboard` (`wl-copy`, `wl-paste`)
- `omarchy-notification-send` *(optional, for desktop error alerts)*

UI strings ship in `en`, `de`, `es`, and `da`.

## Storage & Privacy

- Saved text lives at `~/.config/omarchy/handoff-prompt.txt` (`0600` atomic writes), outside the plugin folder so edits do not reload `omarchy-shell`.
- Polling verifies `wl-copy` owns the clipboard before pasting; restoration preserves the primary MIME type (`text/*` or binary such as `image/png`; multi-MIME selections flatten to their primary MIME).
- Clipboard history daemons (`omarchy.clipboard`, `cliphist`) observe transient `wl-copy` writes.
- See [SECURITY.md](SECURITY.md) for QML plain-text guarantees.

## Verification

```bash
bash tests/test-plugin.sh
```

## License

[MIT](LICENSE)
