// Derived from TinyUSB examples/device/hid_composite/src/usb_descriptors.c
// Copyright (c) 2019 Ha Thach (tinyusb.org), MIT License.
// See THIRD_PARTY_LICENSES.md for the full license text.
//
// USB 复合设备描述符：CDC ACM + HID（键盘 Report ID 1、鼠标 Report ID 2）。
// 由 TinyUSB hid_composite 示例改造，去掉 MSC 等无关接口。
#include "tusb.h"
#include "usb_descriptors.h"
#include "pico/unique_id.h"
#include <string.h>

#define USB_VID 0xCAFE
// TinyUSB 约定：0x4000 | CDC(bit0) | HID(bit2)
#define USB_PID 0x4005
#define USB_BCD 0x0200

// ---------- 设备描述符 ----------
static const tusb_desc_device_t desc_device = {
    .bLength = sizeof(tusb_desc_device_t),
    .bDescriptorType = TUSB_DESC_DEVICE,
    .bcdUSB = USB_BCD,
    // CDC 复合设备需要 IAD，使用 Misc 类
    .bDeviceClass = TUSB_CLASS_MISC,
    .bDeviceSubClass = MISC_SUBCLASS_COMMON,
    .bDeviceProtocol = MISC_PROTOCOL_IAD,
    .bMaxPacketSize0 = CFG_TUD_ENDPOINT0_SIZE,
    .idVendor = USB_VID,
    .idProduct = USB_PID,
    .bcdDevice = 0x0100,
    .iManufacturer = 0x01,
    .iProduct = 0x02,
    .iSerialNumber = 0x03,
    .bNumConfigurations = 0x01,
};

uint8_t const *tud_descriptor_device_cb(void) {
    return (uint8_t const *)&desc_device;
}

// ---------- HID 报告描述符 ----------
static const uint8_t desc_hid_report[] = {
    TUD_HID_REPORT_DESC_KEYBOARD(HID_REPORT_ID(REPORT_ID_KEYBOARD)),
    TUD_HID_REPORT_DESC_MOUSE(HID_REPORT_ID(REPORT_ID_MOUSE)),
};

uint8_t const *tud_hid_descriptor_report_cb(uint8_t instance) {
    (void)instance;
    return desc_hid_report;
}

// ---------- 配置描述符 ----------
enum {
    ITF_NUM_CDC = 0,
    ITF_NUM_CDC_DATA,
    ITF_NUM_HID,
    ITF_NUM_TOTAL,
};

#define EPNUM_CDC_NOTIF 0x81
#define EPNUM_CDC_OUT 0x02
#define EPNUM_CDC_IN 0x82
#define EPNUM_HID 0x83

#define CONFIG_TOTAL_LEN (TUD_CONFIG_DESC_LEN + TUD_CDC_DESC_LEN + TUD_HID_DESC_LEN)

static const uint8_t desc_configuration[] = {
    // 配置号 1，接口数，字符串索引 0，总长，属性，电流 100mA
    TUD_CONFIG_DESCRIPTOR(1, ITF_NUM_TOTAL, 0, CONFIG_TOTAL_LEN, 0x00, 100),
    // CDC：接口号，字符串索引 4，通知 EP，通知包 8，OUT EP，IN EP，包 64
    TUD_CDC_DESCRIPTOR(ITF_NUM_CDC, 4, EPNUM_CDC_NOTIF, 8, EPNUM_CDC_OUT, EPNUM_CDC_IN, 64),
    // HID：接口号，字符串索引 5，协议 none，报告描述符长度，IN EP，包 16，轮询 1ms。
    // 展开自 TUD_HID_DESCRIPTOR，唯一改动是 bCountryCode = 33（US）：macOS 见到 0 会弹"键盘设置助理"
    // 让用户按左右 Shift 旁的键识别布局；填 33 后按 ANSI 处理（待在未见过本板的 Mac 上验证）。
    9, TUSB_DESC_INTERFACE, ITF_NUM_HID, 0, 1, TUSB_CLASS_HID, 0, HID_ITF_PROTOCOL_NONE, 5,
    9, HID_DESC_TYPE_HID, U16_TO_U8S_LE(0x0111), HID_LOCAL_US, 1, HID_DESC_TYPE_REPORT, U16_TO_U8S_LE(sizeof(desc_hid_report)),
    7, TUSB_DESC_ENDPOINT, EPNUM_HID, TUSB_XFER_INTERRUPT, U16_TO_U8S_LE(CFG_TUD_HID_EP_BUFSIZE), 1,
};

uint8_t const *tud_descriptor_configuration_cb(uint8_t index) {
    (void)index;
    return desc_configuration;
}

// ---------- 字符串描述符 ----------
enum {
    STRID_LANGID = 0,
    STRID_MANUFACTURER,
    STRID_PRODUCT,
    STRID_SERIAL,
    STRID_CDC,
    STRID_HID,
};

static const char *string_desc_arr[] = {
    (const char[]){0x09, 0x04},        // 0: English (0x0409)
    "CU2",                             // 1: Manufacturer
    "CU2 RP2040-Zero HID Bridge",      // 2: Product
    NULL,                              // 3: Serial，运行时取 Flash 唯一 ID
    "CU2 Control Port",                // 4: CDC 接口
    "CU2 Keyboard Mouse",              // 5: HID 接口
};

static uint16_t _desc_str[32 + 1];

const char *cu2_usb_serial_string(void) {
    static char serial[2 * PICO_UNIQUE_BOARD_ID_SIZE_BYTES + 1];
    if (serial[0] == '\0') pico_get_unique_board_id_string(serial, sizeof serial);
    return serial;
}

uint16_t const *tud_descriptor_string_cb(uint8_t index, uint16_t langid) {
    (void)langid;
    size_t chr_count;

    if (index == STRID_LANGID) {
        memcpy(&_desc_str[1], string_desc_arr[0], 2);
        chr_count = 1;
    } else {
        const char *str;
        if (index == STRID_SERIAL) {
            str = cu2_usb_serial_string();
        } else {
            if (index >= sizeof(string_desc_arr) / sizeof(string_desc_arr[0])) return NULL;
            str = string_desc_arr[index];
            if (!str) return NULL;
        }
        chr_count = strlen(str);
        const size_t max_count = sizeof(_desc_str) / sizeof(_desc_str[0]) - 1;
        if (chr_count > max_count) chr_count = max_count;
        for (size_t i = 0; i < chr_count; i++) _desc_str[1 + i] = (uint16_t)str[i];
    }

    _desc_str[0] = (uint16_t)((TUSB_DESC_STRING << 8) | (2 * chr_count + 2));
    return _desc_str;
}
