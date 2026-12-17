# Changelog

All notable changes to this project will be documented in this file.

## [1.1.0] - 2026-12-17

### Added
- Multi-slot prompt library (`~/.config/omarchy/handoff-prompts.json`) with quick-switch pills and `Alt+1..9` shortcuts while keeping `~/.config/omarchy/handoff-prompt.txt` synced.
- Safe template token expansion (`{{date}}`, `{{time}}`, `{{cwd}}`, `{{branch}}`, `{{clipboard}}`) with clickable token pills in the overlay.
- Automatic clipboard snapshot & restoration (including binary/image clipboards) around `o.universal_paste`, with `--copy-only`, `--no-restore`, and `--slot` flags in `paste.sh`.
- Dynamic Wayland clipboard ownership polling replacing fixed `sleep`, plus desktop error notifications via `omarchy-notification-send`.
- Approximate token + localized character counter, `Save & Paste` (`Ctrl+Shift+Enter`), and unsaved-edits discard guard.
- Additional translations (`de`, `es`, `da`) alongside `en`.
- Opt-in `scripts/bind-keys.sh` helper, `tests/test-plugin.sh`, GitHub Actions CI, and `preview.png`.

## [1.0.0] - 2026-12-17

### Added
- Initial release of `le-dawg.handoff-prompt` with minimalist `Super + K`-styled overlay editor and `paste.sh`.
