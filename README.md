# Computer Use 2 (CU2)

English | [简体中文](README.zh-CN.md)

[![CI](https://github.com/TekesApps/computeruse2/actions/workflows/ci.yml/badge.svg)](https://github.com/TekesApps/computeruse2/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![macOS 13+](https://img.shields.io/badge/macOS-13%2B-lightgrey.svg)](Package.swift)

**Computer Use 2 (CU2)** is a hardware USB HID keyboard and mouse bridge for macOS, built around a single **Waveshare RP2040-Zero** board, a data-capable USB-C cable, and a Swift CLI + stdio MCP server (`cu2-mcp`).

Because the board enumerates as a standard USB composite device (**CDC ACM serial + HID keyboard + HID mouse**), keystrokes and pointer actions are delivered as real hardware USB HID input — requiring **zero** macOS Accessibility or Input Monitoring permissions.

> Computer Use 2 is an independent open-source project by TekesApps and is not affiliated with or endorsed by Anthropic, Apple, Raspberry Pi, or Waveshare.
>
> Looking for a pure-software macOS MCP server using Accessibility and ScreenCaptureKit instead? See [TekesApps/TekesComputerUse](https://github.com/TekesApps/TekesComputerUse).

## Architecture

```text
Same target Mac
┌──────────────────────────────────────────────────────────┐
│ Agent / MCP Host (e.g. Claude Code / Claude Desktop)     │
│   └─ cu2-mcp (stdio JSON-RPC) or cu2ctl (CLI)            │
│        ├─ Screen capture (Screen Recording permission)   │
│        ├─ Clipboard API (arbitrary Unicode / CJK text)   │
│        └─ USB CDC serial (newline-delimited JSON v1)     │
│                     │                                    │
│                     │ single USB-C data cable            │
│                     ▼                                    │
│           Waveshare RP2040-Zero (fw v0.2.0)              │
│           CDC command parser → queue → USB HID reports   │
│                     │                                    │
│                     ▼                                    │
│           macOS HID stack → active target app            │
└──────────────────────────────────────────────────────────┘
```

## Requirements

- **Hardware**:
  - 1 × [Waveshare RP2040-Zero](https://www.waveshare.com/product/rp2040-zero.htm) (no headers required — do **not** use RP2040-PiZero)
  - 1 × **data-capable** USB-C to USB-C cable (charge-only cables will not work)
- **Software**:
  - macOS 13 or later
  - Xcode Command Line Tools with Swift 6.0+ (`swift --version`)

## Quick Start

### 1. Build `cu2-mcp` (and optionally `cu2ctl`)

```sh
git clone https://github.com/TekesApps/computeruse2.git
cd computeruse2
swift build -c release --product cu2-mcp
swift build -c release --product cu2ctl   # optional CLI test tool
```

### 2. Register with your MCP client

**Claude Code CLI:**

```sh
claude mcp add -s user cu2 -- "$(pwd)/.build/release/cu2-mcp"
```

**Claude Desktop** (`~/Library/Application Support/Claude/claude_desktop_config.json`):

```json
{
  "mcpServers": {
    "cu2": {
      "command": "/absolute/path/to/computeruse2/.build/release/cu2-mcp"
    }
  }
}
```

> **Restart your session/client after registering.** MCP tool lists are loaded at session startup. In a new session, call `cu2_status` to confirm the server is loaded.

### 3. Flash the RP2040-Zero firmware

Only required for a bare board or when upgrading firmware:

1. Hold the **BOOT** button on the RP2040-Zero while plugging it into your Mac (or hold BOOT and tap RESET while plugged in), then release. Finder mounts the `RPI-RP2` volume.
2. Call the `cu2_flash` MCP tool (which writes the embedded `cu2_rp2040.uf2`, waits for reboot and re-enumeration, and verifies with `ping`), **or** manually copy `cu2_rp2040.uf2` (from the [v0.2.0 Release](https://github.com/TekesApps/computeruse2/releases/tag/v0.2.0) or `Sources/CU2MCP/Resources/cu2_rp2040.uf2`) to `/Volumes/RPI-RP2`.

Once flashed, plug the board in normally — no Finder volume or UI appears. That is expected.

## MCP Tools (14)

`cu2-mcp` is a zero-dependency stdio JSON-RPC 2.0 server exposing 14 tools:

| Tool | Description |
|---|---|
| `cu2_status` | Show serial path, USB identity, firmware/protocol versions, `ready` event state, and Keyboard Setup Assistant status |
| `cu2_flash` | Flash the embedded `cu2_rp2040.uf2` to `/Volumes/RPI-RP2`, wait for re-enumeration, and verify with `ping` |
| `cu2_type` | Type ASCII text via USB HID keyboard (US layout); auto-switches IME to ABC/US and restores afterward; optional `chars_per_second` pacing |
| `cu2_paste_text` | Paste arbitrary Unicode (including CJK & emoji) via `NSPasteboard` + `Command+V`; optional `chars_per_second` chunked pacing |
| `cu2_key` | Press and release a key with optional modifiers (`GUI` = Command, `ALT` = Option) |
| `cu2_hotkey` | Send a modifier combination such as `GUI+V` or `GUI+SHIFT+Z` |
| `cu2_mouse_position` | Read current cursor position in screen points (top-left origin) |
| `cu2_mouse_move` | Send relative HID mouse movement (`-4096…4096`, firmware defaults to `step=4` units/report) |
| `cu2_mouse_move_to` | Move cursor to screen coordinates `(x, y)` using a cubic Bézier curve with easing, jitter, off-screen check, and closed-loop correction (`straight: true` for straight line) |
| `cu2_click` | Click `left`/`right`/`middle` (1–3 times) at the current cursor position |
| `cu2_scroll` | Scroll vertically/horizontally (`dy` positive = up) |
| `cu2_release_all` | Release all keys and mouse buttons and clear the firmware command queue |
| `cu2_keyboard_assistant` | If macOS `KeyboardSetupAssistant` is running, sends `Z`, `/`, and `Enter` to select ANSI layout (no-op otherwise) |
| `cu2_screenshot` | Capture the main display via `screencapture` (default scaled width `1440`) and return PNG + coordinate scale factor |

**Environment variables for `cu2-mcp`:**

- `CU2_SERIAL=<serial>` — Select a specific board when multiple CU2 boards are connected.
- `CU2_UF2=/path/to/cu2_rp2040.uf2` — Override the embedded firmware used by `cu2_flash`.

## `cu2ctl` CLI

For direct hardware testing without an MCP host:

```sh
swift run cu2ctl list                      # List serial ports and highlight CU2 boards
swift run cu2ctl ping                      # Connect and print firmware/protocol info
swift run cu2ctl --delay 3 type "hello"    # Wait 3 s for focus in a blank TextEdit window
swift run cu2ctl hotkey GUI+V              # Send Command+V
swift run cu2ctl demo-mouse                # Move in a square and return
swift run cu2ctl release                   # Release all keys/buttons and clear queue
```

## Permissions, Safety & Caveats

| Capability | macOS Permission Required | Notes |
|---|---|---|
| Keyboard & mouse input (via RP2040) | **None** | Standard USB HID device; no Accessibility or Input Monitoring needed |
| Read cursor position (`CGEvent`) | None | |
| Switch input source (TIS API) | None | Automatically switches to ABC/US around `cu2_type` |
| Clipboard write (`cu2_paste_text`) | None | **Overwrites** the current clipboard |
| Screenshots (`cu2_screenshot`) | **Screen Recording** | Grant to the host app launching `cu2-mcp` (Terminal, iTerm, Claude Desktop, etc.) |

Key operational notes:

- **`completed` does not mean the app acted.** It only means all HID reports (including release) were accepted by the USB endpoint. Always verify state via screenshot.
- **Exclusive serial access (`TIOCEXCL`).** Only one process can open the board at a time; each MCP session keeps the port open after its first tool call. If another session reports `Resource busy`, check `pgrep -fl cu2-mcp`.
- **Keyboard Setup Assistant (`bCountryCode = 33`).** Firmware v0.2.0 advertises US ANSI layout (`bCountryCode = 33`); first-plug verification on a brand-new Mac that has never seen this board is still pending.
- **No blind retries.** On timeout or ambiguous completion, inspect the screen instead of re-sending clicks or `Enter`.
- **Safety boundary.** CU2 is built for authorized automation on your own machine. It is **not** intended for bypassing CAPTCHAs or anti-bot checks. See [SECURITY.md](SECURITY.md).

## Building Firmware from Source

The embedded image at `Sources/CU2MCP/Resources/cu2_rp2040.uf2` is firmware `v0.2.0` (`proto: 1`):

- **SHA-256**: `062d6f06b1ad76e8313ff79c0a131346ef02f8a5560178d7c54e00d1a696bb87`
- **Build inputs**: Raspberry Pi Pico SDK `2.1.1` (TinyUSB `86ad6e5`) + Arm GNU Toolchain `15.3.rel1`

To run host unit tests (no cross-compiler required) or rebuild the UF2 from source:

```sh
sh scripts/test-firmware-host.sh    # clang/cc + ASan/UBSan protocol & action tests
sh scripts/build-firmware.sh        # requires cmake + arm-none-eabi-gcc (outputs outputs/cu2_rp2040.uf2)
```

> **USB VID/PID notice**: The firmware uses `0xCAFE:0x4005` (TinyUSB's unregistered development/prototype VID/PID). Commercial hardware redistributions must obtain their own registered VID/PID. See [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).

## Verification Status (Firmware `v0.2.0`)

| Layer | Status |
|---|---|
| Swift tests (`swift test`) | 31 XCTest cases passing (HID encoding, protocol, discovery, MCP server, mouse path) |
| Firmware host tests (`scripts/test-firmware-host.sh`) | Passing with `-Wall -Wextra -Werror` and ASan/UBSan |
| Firmware cross-compilation (`scripts/build-firmware.sh`) | Passing (Pico SDK `2.1.1`, UF2 77,824 bytes) |
| Hardware enumeration & `ping` | Verified on Waveshare RP2040-Zero (`fw=0.2.0`, `proto=1`, `ready` event received) |
| `cu2_flash` end-to-end | Verified (`RPI-RP2` write → reboot → re-enumerate → `ping`) |
| Keyboard / clipboard / IME | Verified in blank TextEdit (ASCII, repeats, modifiers, CJK + emoji paste, ABC switch) |
| Mouse / cancellation / disconnect | Verified (curve & straight `move_to`, `step=4`, `release_all` cancel, DTR-drop auto-release, no replay) |
| Fresh-Mac Keyboard Setup Assistant check | Pending verification on a Mac that has never seen the board |

Detailed logs and history live in [docs/HANDOFF.md](docs/HANDOFF.md).

## Project Layout & Docs

- `Sources/HIDKeyboard/` — US-layout HID keyboard report encoding
- `Sources/CU2Protocol/` — Protocol v1 constants, command encoding, response/event parsing
- `Sources/CU2Transport/` — IOKit USB discovery, exclusive POSIX serial port, session & input source helpers
- `Sources/CU2MCP/` + `Sources/cu2-mcp/` — Zero-dependency stdio MCP server and 14 `cu2_*` tools (embeds `cu2_rp2040.uf2`)
- `Sources/cu2ctl/` — Direct CLI test tool
- `firmware/cu2-rp2040/` — RP2040-Zero C firmware (Pico SDK + TinyUSB) and C host tests
- `Tests/` — XCTest suites (`HIDKeyboardTests`, `CU2ProtocolTests`, `CU2MCPTests`)
- `scripts/` — `test-firmware-host.sh` and `build-firmware.sh`

Documentation (in Chinese):
- [docs/cu2-protocol.md](docs/cu2-protocol.md) — Serial JSON protocol v1 specification
- [docs/MCP-INSTALL.md](docs/MCP-INSTALL.md) — Agent-friendly MCP installation guide
- [docs/AGENT-PROMPT.md](docs/AGENT-PROMPT.md) — Setup, permissions, and safety prompt for agents
- [docs/HANDOFF.md](docs/HANDOFF.md) — Design history, architecture rationale, and hardware verification log

## Contributing & Security

- [CONTRIBUTING.md](CONTRIBUTING.md)
- [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)
- [SECURITY.md](SECURITY.md)
- [CHANGELOG.md](CHANGELOG.md)

## License

MIT License — see [LICENSE](LICENSE).

Third-party attributions and full license texts for Raspberry Pi Pico SDK, TinyUSB, and Arm GNU Toolchain runtime libraries are provided in [NOTICE](NOTICE) and [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).
