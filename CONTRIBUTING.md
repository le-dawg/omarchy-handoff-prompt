# Contributing

Contributions, translations, and bug reports are welcome!

## Development

1. Clone the repository and copy it to `~/.config/omarchy/plugins/le-dawg.handoff-prompt` (note: `omarchy plugin validate` rejects symlinks inside a plugin directory).
2. Run the test suite before opening a PR:
   ```bash
   bash tests/test-plugin.sh
   ```
3. Ensure every QML `Text` and `TextEdit` explicitly sets `textFormat: Text.PlainText` / `TextEdit.PlainText` and `paste.sh` stays dependency-light pure bash.
4. Keep translation keys in sync across all files in `i18n/` (`en.json`, `de.json`, `es.json`, `da.json`).
