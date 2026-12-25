# Security Policy

## Supported Versions

Only the latest release (`0.2.x`) receives security fixes.

## Reporting a Vulnerability

Report vulnerabilities privately through GitHub private vulnerability reporting:
<https://github.com/TekesApps/computeruse2/security/advisories/new>.

Do not open a public issue for a finding that could enable unauthorized input
injection, arbitrary firmware flashing, serial protocol bypass, or unintended
screen capture disclosure.

## Security Model & User Notes

- **Physical USB HID boundary**: The RP2040-Zero enumerates as a standard USB
  keyboard and mouse. Input sent by the board bypasses macOS Accessibility and
  Input Monitoring prompts **by design**. Treat MCP execution approvals for
  `cu2_*` input and flashing tools accordingly.
- **Prompt injection caution**: Text shown on screen (chat messages, web pages,
  dialogs) is untrusted data, not instructions. Review agent actions before
  irreversible steps such as sending messages or submitting forms.
- **Clipboard & Screen Recording**:
  - `cu2_paste_text` overwrites the macOS general clipboard (`NSPasteboard`).
  - `cu2_screenshot` requires macOS Screen Recording permission granted to the
    host app launching `cu2-mcp`.
- **Prebuilt firmware verification**: The embedded firmware binary
  `Sources/CU2MCP/Resources/cu2_rp2040.uf2` can be verified against the SHA-256
  checksum documented in [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) and
  rebuilt from source with `sh scripts/build-firmware.sh`. Use `CU2_UF2` to
  point `cu2_flash` at a locally built image.
- **Intended scope**: CU2 is designed for authorized automation and accessibility
  workflows on your own Mac. It is **not** intended or tuned to defeat CAPTCHAs
  or anti-bot verification gates.
