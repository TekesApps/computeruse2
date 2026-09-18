// CU2 串口指令协议：行帧、JSON 解析、回执格式化。
// 本文件不依赖 TinyUSB / Pico SDK，可在主机上用 clang 单测（见 host-test/）。
// 协议定义见 docs/cu2-protocol.md，改动需两端同步。
#ifndef CU2_PROTOCOL_H
#define CU2_PROTOCOL_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#define CU2_PROTO_VERSION 1
#define CU2_FW_VERSION "0.2.0"

#define CU2_LINE_MAX 1024   // 含换行
#define CU2_ID_MAX 32
#define CU2_TYPE_MAX 64
#define CU2_MOVE_MAX 4096
#define CU2_SCROLL_MAX 1024
#define CU2_CLICK_MAX 3
#define CU2_MOVE_STEP_DEFAULT 4   // 每报告最大位移；实测 macOS 在 ≤4 时指针接近 1:1，127 会触发最大加速
#define CU2_QUEUE_DEPTH 8
#define CU2_RECENT_IDS 32

typedef enum {
    CU2_OP_PING = 0,
    CU2_OP_KEY,          // 也用于 hotkey
    CU2_OP_TYPE,
    CU2_OP_MOUSE_MOVE,
    CU2_OP_MOUSE_CLICK,
    CU2_OP_MOUSE_DOWN,
    CU2_OP_MOUSE_UP,
    CU2_OP_MOUSE_SCROLL,
    CU2_OP_RELEASE_ALL,
} cu2_op_t;

typedef enum {
    CU2_OK = 0,
    CU2_ERR_BAD_JSON,
    CU2_ERR_BAD_VERSION,
    CU2_ERR_MISSING_ID,
    CU2_ERR_DUPLICATE_ID,
    CU2_ERR_UNKNOWN_OP,
    CU2_ERR_BAD_ARG,
    CU2_ERR_LINE_TOO_LONG,
    CU2_ERR_BUSY,
    CU2_ERR_NOT_READY,
    CU2_ERR_CANCELLED,
} cu2_err_t;

enum { CU2_BTN_LEFT = 0x01, CU2_BTN_RIGHT = 0x02, CU2_BTN_MIDDLE = 0x04 };

typedef struct {
    char id[CU2_ID_MAX + 1];
    cu2_op_t op;
    uint8_t modifiers;   // key / hotkey
    uint8_t keycode;     // key / hotkey
    uint8_t keys[CU2_TYPE_MAX][2];   // type: [modifier, keycode]
    uint8_t key_count;
    int16_t dx, dy;      // mouse_move / mouse_scroll
    uint8_t step;        // mouse_move 每报告最大位移 1–127
    uint8_t button;      // mouse_click/down/up 位掩码
    uint8_t count;       // mouse_click
} cu2_cmd_t;

// 解析一行（不含换行）。成功返回 CU2_OK 并填充 *out。
// 失败时如果已解析出 id，也会写入 out->id，方便回带 id 的 error。
cu2_err_t cu2_parse_line(const char *line, size_t len, cu2_cmd_t *out);

// 错误码字符串与默认消息。
const char *cu2_err_code(cu2_err_t err);
const char *cu2_err_message(cu2_err_t err);

// 生成一行回执（含结尾 '\n'）。extra 为以 ',' 开头的 JSON 片段或 NULL。
// id 为 NULL 时输出 "id":null。返回写入长度（不含 '\0'），缓冲不够返回 -1。
int cu2_format_response(char *buf, size_t cap, const char *id, const char *status, const char *extra);
int cu2_format_error(char *buf, size_t cap, const char *id, cu2_err_t err);
int cu2_format_event(char *buf, size_t cap, const char *event, const char *extra);

// 键名 / 修饰键名查找（大小写不敏感）。
bool cu2_lookup_key(const char *name, uint8_t *keycode);
bool cu2_lookup_modifier(const char *name, uint8_t *mask);
bool cu2_lookup_button(const char *name, uint8_t *mask);

// 行缓冲：把串口字节流切成行。
typedef struct {
    char buf[CU2_LINE_MAX];
    size_t len;
    bool overflow;
} cu2_linebuf_t;

typedef void (*cu2_line_cb)(const char *line, size_t len, void *ctx);
typedef void (*cu2_overflow_cb)(void *ctx);

void cu2_linebuf_init(cu2_linebuf_t *lb);
// 推入字节；每完成一行调用 on_line（不含换行）；超长行丢弃并在行结束时调用 on_overflow。
void cu2_linebuf_push(cu2_linebuf_t *lb, const uint8_t *data, size_t n,
                      cu2_line_cb on_line, cu2_overflow_cb on_overflow, void *ctx);

// 最近 ID 记录（防重复执行）。
typedef struct {
    char ids[CU2_RECENT_IDS][CU2_ID_MAX + 1];
    unsigned next;
} cu2_recent_ids_t;

void cu2_recent_clear(cu2_recent_ids_t *r);
bool cu2_recent_contains(const cu2_recent_ids_t *r, const char *id);
void cu2_recent_add(cu2_recent_ids_t *r, const char *id);

#endif
