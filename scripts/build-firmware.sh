#!/bin/sh
# 可复现固件构建：产出 firmware/cu2-rp2040/build/cu2_rp2040.uf2
#
# 依赖（macOS）：
#   brew install cmake ninja
#   brew install --cask gcc-arm-embedded      # arm-none-eabi-gcc（需 sudo）
#   无 sudo 时：brew fetch --cask gcc-arm-embedded，再 pkgutil --expand-full <pkg> 到
#   ~/dev/toolchains/arm-gnu-toolchain-<ver>/（本脚本会自动加入 PATH）
#   （可选）brew install picotool
# Pico SDK：设置 PICO_SDK_PATH，或不设置则自动 clone 到 work/pico-sdk（含 TinyUSB 子模块）。
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FW="$ROOT/firmware/cu2-rp2040"
BUILD="$FW/build"
PICO_SDK_TAG="${PICO_SDK_TAG:-2.1.1}"     # 锁定版本；升级需回归测试

# 自动发现手动解包的 Arm 工具链
for tc in "$HOME"/dev/toolchains/arm-gnu-toolchain-*/bin; do
    [ -x "$tc/arm-none-eabi-gcc" ] && PATH="$tc:$PATH"
done
export PATH

for tool in cmake arm-none-eabi-gcc; do
    command -v "$tool" >/dev/null 2>&1 || { echo "缺少 $tool，见脚本头部安装说明" >&2; exit 1; }
done

if [ -z "${PICO_SDK_PATH:-}" ]; then
    PICO_SDK_PATH="$ROOT/work/pico-sdk"
    if [ ! -d "$PICO_SDK_PATH" ]; then
        mkdir -p "$ROOT/work"
        git clone --depth 1 --branch "$PICO_SDK_TAG" https://github.com/raspberrypi/pico-sdk "$PICO_SDK_PATH"
        git -C "$PICO_SDK_PATH" submodule update --init --depth 1 lib/tinyusb
    fi
fi
export PICO_SDK_PATH

GEN=""
command -v ninja >/dev/null 2>&1 && GEN="-G Ninja"

cmake -S "$FW" -B "$BUILD" $GEN -DCMAKE_BUILD_TYPE=Release -DPICO_BOARD=waveshare_rp2040_zero
cmake --build "$BUILD" --parallel
mkdir -p "$ROOT/outputs"
cp "$BUILD/cu2_rp2040.uf2" "$ROOT/outputs/cu2_rp2040.uf2"
cp "$BUILD/cu2_rp2040.uf2" "$ROOT/Sources/CU2MCP/Resources/cu2_rp2040.uf2"   # cu2-mcp 内嵌固件，随源码提交
echo "UF2: $ROOT/outputs/cu2_rp2040.uf2"
echo "烧录：按住 BOOT 插入 USB → 出现 RPI-RP2 卷 → 复制该 UF2 到卷中 → 板子自动重启并枚举。"
