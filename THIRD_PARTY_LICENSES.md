# Third-Party Licenses and Binary Provenance

This document provides the third-party license notices, full license texts,
and provenance details for components derived from or linked into Computer Use 2
(CU2), including the embedded prebuilt firmware binary.

## Embedded Prebuilt Firmware Provenance

- **File**: `Sources/CU2MCP/Resources/cu2_rp2040.uf2`
- **Firmware version**: `0.2.0`
- **Protocol version**: `1`
- **SHA-256**: `062d6f06b1ad76e8313ff79c0a131346ef02f8a5560178d7c54e00d1a696bb87`
- **Target board**: Waveshare RP2040-Zero (`waveshare_rp2040_zero`)
- **Build inputs**:
  - Raspberry Pi Pico SDK `2.1.1`
  - TinyUSB submodule commit `86ad6e5`
  - Arm GNU Toolchain `15.3.rel1`

To rebuild the firmware from source instead of using the prebuilt image:

```sh
sh scripts/build-firmware.sh
```

To make `cu2_flash` use a custom or locally rebuilt UF2 file at runtime:

```sh
CU2_UF2=/path/to/cu2_rp2040.uf2 /path/to/cu2-mcp
```

## USB VID/PID Notice

The firmware uses `idVendor = 0xCAFE` and `idProduct = 0x4005`
(TinyUSB's convention: `0x4000 | CDC(0x01) | HID(0x04)`). This is TinyUSB's
unregistered development/prototype VID/PID. Anyone manufacturing, selling, or
broadly redistributing commercial hardware based on this firmware must obtain
and configure their own registered USB VID/PID.

---

## Raspberry Pi Pico SDK (BSD-3-Clause)

Used by `firmware/cu2-rp2040/pico_sdk_import.cmake` and statically linked into
`Sources/CU2MCP/Resources/cu2_rp2040.uf2`.

```text
Copyright 2020 (c) 2020 Raspberry Pi (Trading) Ltd.

Redistribution and use in source and binary forms, with or without modification, are permitted provided that the
following conditions are met:

1. Redistributions of source code must retain the above copyright notice, this list of conditions and the following
   disclaimer.

2. Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following
   disclaimer in the documentation and/or other materials provided with the distribution.

3. Neither the name of the copyright holder nor the names of its contributors may be used to endorse or promote products
   derived from this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES,
INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY,
WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF
THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

---

## TinyUSB (MIT License)

`firmware/cu2-rp2040/usb_descriptors.c` and `firmware/cu2-rp2040/tusb_config.h`
are derived from TinyUSB's `examples/device/hid_composite` example, and TinyUSB
is statically linked into `Sources/CU2MCP/Resources/cu2_rp2040.uf2`.

```text
The MIT License (MIT)

Copyright (c) 2018, hathach (tinyusb.org)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.
```

---

## Arm GNU Toolchain Runtime Libraries (`libgcc`, Newlib)

The prebuilt `Sources/CU2MCP/Resources/cu2_rp2040.uf2` image links against
standard compiler and C runtime support libraries from Arm GNU Toolchain
`15.3.rel1`:

- **`libgcc`**: Licensed under GPLv3 with the GCC Runtime Library Exception
  (version 3.1), which permits linking into binaries distributed under MIT or
  other licenses without imposing GPL obligations on the combined work.
- **Newlib / newlib-nano**: Distributed under a collection of permissive
  BSD-style, MIT-style, and public-domain licenses. Full texts are shipped with
  the Arm GNU Toolchain distribution (`share/doc/gcc-arm-none-eabi/` or
  upstream `sourceware.org/newlib`).
