# Security Policy

## Reporting a Vulnerability

Please report security issues privately via GitHub Security Advisories (`https://github.com/le-dawg/omarchy-handoff-prompt/security/advisories/new`) rather than opening a public issue.

## Design Guarantees & Scope

- **Plain-text QML sinks**: Every `Text` and `TextEdit` explicitly sets `textFormat: Text.PlainText` / `textFormat: TextEdit.PlainText`.
- **No `eval` or shell interpolation**: `paste.sh` streams `~/.config/omarchy/handoff-prompt.txt` verbatim via stdin/files without interpreting its contents.
- **File permissions**: `~/.config/omarchy/handoff-prompt.txt` is written atomically with `0600` permissions (`umask 077`).
- **No network access**: Zero network requests and zero telemetry.
- **Clipboard privacy note**: `paste.sh` writes to the Wayland clipboard transiently before dispatching `o.universal_paste`, so active clipboard history daemons (`omarchy.clipboard`, `cliphist`) observe that write.
