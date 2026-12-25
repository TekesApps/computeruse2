# Changelog

All notable changes to Computer Use 2 (CU2) are documented in this file.

This project follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.2.0] - 2026-12-25

First public MIT release under `TekesApps/computeruse2`.

### Added

- **License & open-source release preparation**: MIT `LICENSE` (`Copyright (c) 2026 TekesApps`), `NOTICE`, `THIRD_PARTY_LICENSES.md` (Pico SDK 2.1.1 BSD-3-Clause, TinyUSB MIT, Arm GNU Toolchain runtime notices, embedded UF2 SHA-256 provenance, USB VID/PID notice), `SECURITY.md`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, issue/PR templates, and GitHub Actions CI (`macos-15` Swift build/test/MCP smoke test + `ubuntu-latest` firmware host tests and RP2040 UF2 cross-build).
- **Bilingual README**: English `README.md` and Chinese `README.zh-CN.md`, mutually linked.
- **RP2040-Zero firmware `v0.2.0`** (`firmware/cu2-rp2040/`): USB CDC ACM + HID composite device (Keyboard Report ID 1 / Mouse Report ID 2), newline-delimited JSON protocol v1, command queue (depth 8), duplicate-ID suppression (window 32), `release_all` cancellation, automatic release on CDC DTR drop / USB suspend / unmount, `bCountryCode = 33` (US ANSI), and `mouse_move` per-report splitting (default `step = 4`, configurable `1–127`) to stay near 1:1 under macOS pointer acceleration.
- **Protocol v1** (`docs/cu2-protocol.md`, `Sources/CU2Protocol`): Shared specification, command validation/encoding, response/event parsing, line framing, and session ID generator.
- **Swift HID & transport libraries** (`Sources/HIDKeyboard`, `Sources/CU2Transport`): US-layout HID encoding, IOKit USB identity discovery (`0xCAFE:0x4005`, manufacturer `CU2`, Flash unique serial), exclusive POSIX serial port (`TIOCEXCL`) preserving firmware `ready` events, synchronous request/response without blind retries on timeout, and automatic ABC/US input-source switching around `typeText`.
- **CLI tool** (`cu2ctl`): Explicit actions for `list`, `ping`, `type`, `key`, `hotkey`, `move`, `click`, `down`, `up`, `scroll`, `release`, `raw`, and `demo-mouse`.
- **stdio MCP server** (`cu2-mcp` / `Sources/CU2MCP`): Zero-dependency JSON-RPC 2.0 server exposing 14 `cu2_*` tools (`cu2_status`, `cu2_flash`, `cu2_type`, `cu2_paste_text`, `cu2_key`, `cu2_hotkey`, `cu2_mouse_position`, `cu2_mouse_move`, `cu2_mouse_move_to`, `cu2_click`, `cu2_scroll`, `cu2_release_all`, `cu2_keyboard_assistant`, `cu2_screenshot`), embedded UF2 flashing, cubic Bézier closed-loop cursor positioning with off-screen bounds checks, `chars_per_second` pacing for typing/pasting, and scaled screenshots.

### Changed

- Aligned `CU2Tools.version` (`cu2-mcp` `serverInfo.version`) from `0.1.0` to `0.2.0` to match firmware `CU2_FW_VERSION` and release tag `v0.2.0`.
- Restored Raspberry Pi BSD-3-Clause copyright header in `firmware/cu2-rp2040/pico_sdk_import.cmake` and added TinyUSB MIT attribution comments in `usb_descriptors.c` and `tusb_config.h`.
- Sanitized machine-specific paths and internal notes across `docs/HANDOFF.md`, `docs/MCP-INSTALL.md`, and `docs/AGENT-PROMPT.md`.
- Hardened `.gitignore` for Xcode, editor, environment, and temporary files.
