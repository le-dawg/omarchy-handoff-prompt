# Changelog

All notable changes to this project will be documented in this file.

## [1.1.0] - 2026-12-17

### Added
- Automatic clipboard snapshot & restoration (including binary/image clipboards) around `o.universal_paste`, with `--copy-only` and `--no-restore` flags in `paste.sh`.
- Dynamic `wl-paste` ownership polling before dispatching paste, explicit Hyprland `o.universal_paste` stdout verification, and desktop error alerts via `omarchy-notification-send`.
- Atomic `0600` writes for `~/.config/omarchy/handoff-prompt.txt` and single shared `default-prompt.txt` fallback.
- Additional translations (`de`, `es`, `da`) alongside `en`.
- Opt-in `scripts/bind-keys.sh` helper, `tests/test-plugin.sh`, GitHub Actions CI, `SECURITY.md`, and `preview.png`.

## [1.0.0] - 2026-12-17

### Added
- Initial release of `le-dawg.handoff-prompt` with minimalist `Handoff Prompt` overlay editor and `paste.sh`.
