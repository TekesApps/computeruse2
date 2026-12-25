## Summary

<!-- What does this change and why? -->

## Verification

Check all that apply and distinguish software tests from hardware evidence:

- [ ] `swift build`
- [ ] `swift test`
- [ ] `sh scripts/test-firmware-host.sh`
- [ ] `sh scripts/build-firmware.sh` (if firmware changed)
- [ ] Hardware USB enumeration (`cu2ctl list` / `ping`)
- [ ] Real HID input on a harmless target (e.g., blank TextEdit)
- [ ] Target app result verified by screenshot

## Protocol & firmware sync

<!-- Confirm docs/cu2-protocol.md, Sources/CU2Protocol/, and firmware/cu2-rp2040/ stay in sync, or write "N/A". -->

## Security impact

<!-- Required for changes touching USB descriptors, protocol parsing, input dispatch,
firmware flashing, clipboard/screenshot handling, or MCP schemas (see CONTRIBUTING.md).
Describe the impact and covering tests, or write "None". -->
