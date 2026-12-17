# Handoff Prompt

Minimalist Omarchy shell overlay plugin to store a reusable handoff prompt, paste it at the focused cursor with a single shortcut, and edit it in a `Super + K`-styled popup.

## Install

```bash
omarchy plugin add https://github.com/le-dawg/omarchy-handoff-prompt.git --enable
```

## Keybindings

Add to `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + SHIFT + V", "Paste handoff prompt", (os.getenv("HOME") or "") .. "/.config/omarchy/plugins/le-dawg.handoff-prompt/paste.sh")
o.bind("SUPER + ALT + V", "Edit handoff prompt", { panel = "le-dawg.handoff-prompt" })
```

## Usage

- **`SUPER + SHIFT + V`** — Copies the saved prompt to the Wayland clipboard and pastes it at the focused cursor via Omarchy's `o.universal_paste`.
- **`SUPER + ALT + V`** — Opens the **Handoff Prompt** overlay to edit the text.
  - `Ctrl+Enter` or `Ctrl+S` — Save and close
  - `Esc` — Cancel without saving

## Storage

Saved text lives in `~/.config/omarchy/handoff-prompt.txt` (or `$XDG_CONFIG_HOME/omarchy/handoff-prompt.txt`), outside the plugin directory so edits don't trigger a shell plugin reload.
