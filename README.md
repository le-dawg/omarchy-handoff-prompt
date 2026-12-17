<div align="center">

# Handoff Prompt

**A `Super + K`-native multi-slot prompt vault and instant cursor injector for [Omarchy](https://omarchy.org/).**

[![CI](https://github.com/le-dawg/omarchy-handoff-prompt/actions/workflows/ci.yml/badge.svg)](https://github.com/le-dawg/omarchy-handoff-prompt/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
![Omarchy Quattro](https://img.shields.io/badge/Omarchy-Quattro%20Overlay-brightgreen)

</div>

![Handoff Prompt overlay in Omarchy](preview.png)

## Why this instead of a 2-line bash alias?

| Problem with a bash + `wl-copy` + `wtype` snippet | How **Handoff Prompt** solves it |
| --- | --- |
| Overwrites and loses whatever you had copied | **Non-destructive clipboard**: snapshots your previous text or image clipboard, pastes, and restores it cleanly |
| `wtype` breaks when `SUPER` is physically held | Uses Hyprland's native `o.universal_paste` (`Ctrl+Shift+V` in terminals, `Ctrl+V` everywhere else) |
| Fixed `sleep 0.1` races on slow windows | **Polls Wayland clipboard ownership** before pasting instead of guessing a sleep |
| Hardcoded single string; editing means opening an editor | **Up to 9 named slots** (`Handoff`, `Review`, `Debug`, `+` custom) edited in a theme-matched `Super + K` overlay |
| Static text only | **Safe live tokens**: `{{date}}`, `{{time}}`, `{{cwd}}`, `{{branch}}`, `{{clipboard}}` expanded with zero `eval` |
| Silent failures when something is missing | Sends desktop error alerts via `omarchy-notification-send` |
| Editing files inside a plugin dir reloads `omarchy-shell` | Stores prompts externally in `~/.config/omarchy/` (`0600` permissions, atomic writes) |

---

## Features

- **1-keystroke injection (`Super + Shift + V`)** into any terminal, browser, or editor at the current cursor.
- **Theme-native overlay (`Super + Alt + V`)** built with Omarchy's `OverlayWindow`, `BorderSurface`, `Style`, `Commons.Color.menu`, and `Commons.Translations` (`en`, `de`, `es`, `da`).
- **Multi-slot vault**: switch slots with `Alt+1`–`Alt+9` or click pills, add/remove custom slots, or bind secondary hotkeys directly with `--slot`.
- **Live ~token & localized char count** plus an **unsaved-edits discard guard** (`Esc` twice to discard when dirty).
- **Save & Paste (`Ctrl+Shift+Enter`)** edits and injects immediately into the underlying window.
- **100% local & auditable**: zero network calls, zero background timers when closed, `Text.PlainText` / `TextEdit.PlainText` everywhere.

---

## Template Tokens

| Token | Expands to |
| --- | --- |
| `{{date}}` | Current local date (`YYYY-MM-DD`) |
| `{{time}}` | Current local time (`HH:MM`) |
| `{{cwd}}` | Working directory of the focused Hyprland window (`~`-shortened) |
| `{{branch}}` | Current git branch for `{{cwd}}` (`no-git` outside repos) |
| `{{clipboard}}` | Your prior text clipboard captured *before* pasting |

---

## Keyboard Shortcuts

### Inside the Overlay
| Key | Action |
| --- | --- |
| `Ctrl+Enter` / `Ctrl+S` | Save active slot & library and close |
| `Ctrl+Shift+Enter` | Save, close, and immediately paste at cursor |
| `Alt+1` … `Alt+9` | Switch prompt slots |
| `Esc` | Close (press twice to discard unsaved edits) |

---

## Install

```bash
omarchy plugin add https://github.com/le-dawg/omarchy-handoff-prompt.git --enable
```

## Keybindings

Omarchy plugins cannot register Hyprland keybindings automatically. Add them either with the opt-in helper or manually:

### Option A: Opt-in helper (creates a timestamped backup and reloads Hyprland)
```bash
~/.config/omarchy/plugins/le-dawg.handoff-prompt/scripts/bind-keys.sh
```

### Option B: Manual (`~/.config/hypr/bindings.lua`)
```lua
-- Handoff prompt: paste saved text at cursor, or edit it in an overlay.
o.bind("SUPER + SHIFT + V", "Paste handoff prompt", (os.getenv("HOME") or "") .. "/.config/omarchy/plugins/le-dawg.handoff-prompt/paste.sh")
o.bind("SUPER + ALT + V", "Edit handoff prompt", { panel = "le-dawg.handoff-prompt" })

-- Optional: bind slot 2 ("Review") directly to its own shortcut
-- o.bind("SUPER + SHIFT + R", "Paste review prompt", (os.getenv("HOME") or "") .. "/.config/omarchy/plugins/le-dawg.handoff-prompt/paste.sh --slot 2")
```

You can also toggle the overlay anytime via IPC:
```bash
omarchy-shell shell toggle le-dawg.handoff-prompt
```

---

## CLI Usage (`paste.sh`)

```text
Usage: paste.sh [OPTIONS]
  --slot <id|index|name>  Use a specific prompt slot (1-based index, id, or name)
  --copy-only             Copy expanded prompt to clipboard without pasting/restoring
  --no-restore            Do not restore the previous clipboard after pasting
  -h, --help              Show this help message
```

---

## Update & Remove

### Update
```bash
omarchy plugin update le-dawg.handoff-prompt
```

### Remove
1. Uninstall the plugin:
   ```bash
   omarchy plugin remove le-dawg.handoff-prompt
   ```
2. Remove the two `le-dawg.handoff-prompt` lines from `~/.config/hypr/bindings.lua` and run `hyprctl reload`.
3. Optionally delete your saved prompt files:
   ```bash
   rm -f ~/.config/omarchy/handoff-prompts.json ~/.config/omarchy/handoff-prompt.txt
   ```

---

## Dependencies

All required tools ship with a standard Omarchy desktop:
- `omarchy-shell` (Quickshell + `qs.Commons` / `qs.Ui`)
- `hyprland` (with Omarchy's `o.universal_paste` dispatcher)
- `wl-clipboard` (`wl-copy`, `wl-paste`)
- `python3` (safe template token expansion & JSON handling)
- `git` *(optional, for `{{branch}}`)*
- `omarchy-notification-send` *(optional, for error notifications)*

## Storage, Security & Privacy

- Prompt library: `~/.config/omarchy/handoff-prompts.json` (`0600` file permissions)
- Active-slot plain-text mirror: `~/.config/omarchy/handoff-prompt.txt` (`0600` file permissions)
- Zero network requests, zero telemetry, zero `eval`, and `Text.PlainText` / `TextEdit.PlainText` across all QML elements.

## Verification

Run the local test suite (manifest schema, i18n key parity, symlink check, `bash -n`, `shellcheck`, QML safety audit, and mocked Wayland clipboard/template tests):

```bash
bash tests/test-plugin.sh
```

## License

[MIT](LICENSE)
