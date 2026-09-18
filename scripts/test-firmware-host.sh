#!/bin/sh
# 在 Mac 上用 clang 编译并运行固件协议模块的主机单测（无需 Pico SDK / 交叉工具链）。
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FW="$ROOT/firmware/cu2-rp2040"
OUT="$ROOT/work/host-test"
mkdir -p "$OUT"
cc -std=c11 -Wall -Wextra -Werror -O1 -fsanitize=address,undefined \
    -o "$OUT/test_protocol" \
    "$FW/host-test/test_protocol.c" "$FW/cu2_protocol.c" "$FW/cu2_keys.c" "$FW/cu2_actions.c"
"$OUT/test_protocol"
