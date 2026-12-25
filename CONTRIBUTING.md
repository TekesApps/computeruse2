# Contributing

Thank you for contributing to Computer Use 2 (CU2).

## Build and Test

```sh
swift build                      # Debug build
swift test                       # Swift unit tests
sh scripts/test-firmware-host.sh # Firmware protocol/action C host tests (ASan/UBSan)
sh scripts/build-firmware.sh     # RP2040-Zero UF2 build (requires cmake + arm-none-eabi-gcc)
```

## Guidelines

1. **Keep the protocol synchronized.** Changes to command/response schemas,
   key names, limits, or timing must be updated together across:
   - `docs/cu2-protocol.md`
   - `Sources/CU2Protocol/`
   - `firmware/cu2-rp2040/`
2. **Do not commit generated artifacts or personal data.** Never commit
   `.build/`, `work/`, `outputs/`, screenshots, or machine-specific paths. Only
   update `Sources/CU2MCP/Resources/cu2_rp2040.uf2` together with a firmware
   version bump and an updated SHA-256 checksum in `THIRD_PARTY_LICENSES.md`.
3. **Report verification levels accurately.** In pull requests, clearly
   separate:
   - Unit / host tests (`swift test`, `scripts/test-firmware-host.sh`)
   - Firmware cross-compilation (`scripts/build-firmware.sh`)
   - Hardware USB enumeration (`cu2ctl list` / `ping`)
   - Real HID input on a harmless local target (e.g., blank TextEdit)
   - Target app result verification (screenshot)

   Do not claim hardware workflows pass without real hardware evidence.
4. **Never send automated test messages to real chats.** Use a blank TextEdit
   document or harmless local UI for input testing.
5. **Security impact note.** Changes touching USB descriptors, protocol
   parsing, input dispatch, firmware flashing, clipboard/screenshot handling, or
   MCP tool schemas require corresponding tests and a security-impact note in
   the pull request.
