cmake_minimum_required(VERSION 3.13)

# 板型：Waveshare RP2040-Zero（pico-sdk 自带板级头 waveshare_rp2040_zero.h）。
# 不要改成 RP2040-PiZero。
set(PICO_BOARD waveshare_rp2040_zero CACHE STRING "Board type")

# 拉取 pico-sdk（PICO_SDK_PATH 或 PICO_SDK_FETCH_FROM_GIT）
include(pico_sdk_import.cmake)

project(cu2_rp2040 C CXX ASM)
set(CMAKE_C_STANDARD 11)
set(CMAKE_CXX_STANDARD 17)

pico_sdk_init()

add_executable(cu2_rp2040
    main.c
    usb_descriptors.c
    cu2_protocol.c
    cu2_keys.c
    cu2_actions.c
)

target_include_directories(cu2_rp2040 PRIVATE ${CMAKE_CURRENT_LIST_DIR})

target_compile_definitions(cu2_rp2040 PRIVATE
    BOARD_TUD_RHPORT=0
)

# 不链接 pico_stdio_usb：USB 栈由本固件自己的描述符管理，避免重复管理。
target_link_libraries(cu2_rp2040 PRIVATE
    pico_stdlib
    pico_unique_id
    tinyusb_device
)

pico_enable_stdio_usb(cu2_rp2040 0)
pico_enable_stdio_uart(cu2_rp2040 0)

# 生成 UF2 等产物
pico_add_extra_outputs(cu2_rp2040)
