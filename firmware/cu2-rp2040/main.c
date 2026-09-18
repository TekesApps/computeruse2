// CU2 RP2040-Zero 固件主循环：CDC 收指令 → 校验/排队 → HID 键鼠报告。
// 上电默认空闲；只有收到合法指令才发送 HID 报告。
#include <stdio.h>
#include <string.h>

#include "pico/stdlib.h"
#include "pico/time.h"
#include "tusb.h"

#include "cu2_actions.h"
#include "cu2_protocol.h"
#include "usb_descriptors.h"

#define BOARD_NAME "waveshare_rp2040_zero"

const char *cu2_usb_serial_string(void);   // usb_descriptors.c

// ---------- 指令队列 ----------
static cu2_cmd_t queue[CU2_QUEUE_DEPTH];
static unsigned q_head, q_count;

static bool q_push(const cu2_cmd_t *c) {
    if (q_count >= CU2_QUEUE_DEPTH) return false;
    queue[(q_head + q_count) % CU2_QUEUE_DEPTH] = *c;
    q_count++;
    return true;
}

static bool q_pop(cu2_cmd_t *out) {
    if (q_count == 0) return false;
    *out = queue[q_head];
    q_head = (q_head + 1) % CU2_QUEUE_DEPTH;
    q_count--;
    return true;
}

// ---------- 执行器 ----------
static struct {
    bool active;
    bool silent;          // 内部释放动作，不回执
    cu2_cmd_t cmd;
    unsigned step;
    unsigned step_total;
    uint32_t not_before;  // 下一步最早发送时间（ms）
    bool waiting_final;   // 最后一步已发送，等待端点空闲后回 completed
} exec;

static cu2_exec_state_t exec_state;
static cu2_linebuf_t linebuf;
static cu2_recent_ids_t recent;
static bool cdc_connected;

static uint32_t now_ms(void) { return to_ms_since_boot(get_absolute_time()); }

static bool hid_usable(void) { return tud_mounted() && !tud_suspended(); }

// ---------- CDC 输出 ----------
static void cdc_send(const char *s, int len) {
    if (len <= 0 || !cdc_connected) return;
    if (tud_cdc_write_available() < (uint32_t)len) {
        // 主机没在读或积压过多：丢弃本条，避免阻塞 USB 任务
        return;
    }
    tud_cdc_write(s, (uint32_t)len);
    tud_cdc_write_flush();
}

static void reply_status(const char *id, const char *status, const char *extra) {
    char buf[256];
    cdc_send(buf, cu2_format_response(buf, sizeof buf, id, status, extra));
}

static void reply_error(const char *id, cu2_err_t err) {
    char buf[256];
    cdc_send(buf, cu2_format_error(buf, sizeof buf, id, err));
}

static void send_event(const char *event) {
    char extra[96], buf[192];
    snprintf(extra, sizeof extra, ",\"proto\":%d,\"fw\":\"%s\"", CU2_PROTO_VERSION, CU2_FW_VERSION);
    cdc_send(buf, cu2_format_event(buf, sizeof buf, event, extra));
}

static void reply_ping(const char *id) {
    char extra[160];
    snprintf(extra, sizeof extra, ",\"proto\":%d,\"fw\":\"%s\",\"board\":\"%s\",\"serial\":\"%s\"",
             CU2_PROTO_VERSION, CU2_FW_VERSION, BOARD_NAME, cu2_usb_serial_string());
    reply_status(id, "completed", extra);
}

// ---------- 取消与释放 ----------
static void start_cmd(const cu2_cmd_t *c, bool silent) {
    exec.active = true;
    exec.silent = silent;
    exec.cmd = *c;
    exec.step = 0;
    exec.step_total = cu2_step_count(c);
    exec.not_before = now_ms();
    exec.waiting_final = false;
}

// 清空当前与排队指令（回 cancelled），然后若 USB 可用则发送释放报告。
static void cancel_all(bool send_release) {
    if (exec.active && !exec.silent) reply_error(exec.cmd.id, CU2_ERR_CANCELLED);
    exec.active = false;
    cu2_cmd_t c;
    while (q_pop(&c)) reply_error(c.id, CU2_ERR_CANCELLED);
    exec_state.held_buttons = 0;
    if (send_release && hid_usable()) {
        cu2_cmd_t rel;
        memset(&rel, 0, sizeof rel);
        rel.op = CU2_OP_RELEASE_ALL;
        start_cmd(&rel, true);
    }
}

// ---------- 指令接收 ----------
static void handle_cmd(const cu2_cmd_t *c) {
    if (cu2_recent_contains(&recent, c->id)) { reply_error(c->id, CU2_ERR_DUPLICATE_ID); return; }
    if (c->op != CU2_OP_PING && !hid_usable()) { reply_error(c->id, CU2_ERR_NOT_READY); return; }

    if (c->op == CU2_OP_RELEASE_ALL) {
        cu2_recent_add(&recent, c->id);
        cancel_all(false);
        reply_status(c->id, "accepted", NULL);
        start_cmd(c, false);
        return;
    }
    if (!q_push(c)) { reply_error(c->id, CU2_ERR_BUSY); return; }
    cu2_recent_add(&recent, c->id);
    reply_status(c->id, "accepted", NULL);
}

static void on_line(const char *line, size_t len, void *ctx) {
    (void)ctx;
    cu2_cmd_t c;
    cu2_err_t err = cu2_parse_line(line, len, &c);
    if (err != CU2_OK) {
        reply_error(c.id[0] ? c.id : NULL, err);
        return;
    }
    handle_cmd(&c);
}

static void on_overflow(void *ctx) {
    (void)ctx;
    reply_error(NULL, CU2_ERR_LINE_TOO_LONG);
}

static void cdc_poll(void) {
    if (!tud_cdc_connected()) return;
    uint8_t buf[64];
    while (tud_cdc_available()) {
        uint32_t n = tud_cdc_read(buf, sizeof buf);
        if (n == 0) break;
        cu2_linebuf_push(&linebuf, buf, n, on_line, on_overflow, NULL);
    }
}

// ---------- 执行 ----------
static bool send_step(const cu2_step_t *s) {
    if (s->report_id == CU2_REPORT_ID_KEYBOARD) {
        uint8_t keycode[6] = { s->keycode, 0, 0, 0, 0, 0 };
        return tud_hid_keyboard_report(REPORT_ID_KEYBOARD, s->modifier, keycode);
    }
    return tud_hid_mouse_report(REPORT_ID_MOUSE, s->buttons, s->x, s->y, s->wheel, s->pan);
}

static void exec_poll(void) {
    if (!exec.active) {
        cu2_cmd_t c;
        if (!q_pop(&c)) return;
        if (c.op == CU2_OP_PING) { reply_ping(c.id); return; }
        start_cmd(&c, false);
    }

    if (!hid_usable()) {
        // USB 掉线/挂起：由 tud_umount_cb / tud_suspend_cb 处理，这里不再推进
        return;
    }
    if (!tud_hid_ready()) return;   // 上一报告仍在端点中
    if ((int32_t)(now_ms() - exec.not_before) < 0) return;

    if (exec.waiting_final || exec.step >= exec.step_total) {
        // 全部报告已交给端点且端点已空闲
        exec.active = false;
        if (!exec.silent) reply_status(exec.cmd.id, "completed", NULL);
        return;
    }

    cu2_step_t s;
    cu2_step_at(&exec.cmd, exec.step, &exec_state, &s);
    if (!send_step(&s)) return;   // 下轮再试
    exec.step++;
    exec.not_before = now_ms() + s.hold_ms;
    if (exec.step >= exec.step_total) exec.waiting_final = true;
}

// ---------- TinyUSB 回调 ----------
void tud_mount_cb(void) {}

void tud_umount_cb(void) {
    cancel_all(false);
}

void tud_suspend_cb(bool remote_wakeup_en) {
    (void)remote_wakeup_en;
    cancel_all(false);
}

void tud_resume_cb(void) {}

// DTR 置位 = 控制端打开串口；撤销 = 关闭/退出/崩溃
void tud_cdc_line_state_cb(uint8_t itf, bool dtr, bool rts) {
    (void)itf; (void)rts;
    if (dtr && !cdc_connected) {
        cdc_connected = true;
        cancel_all(true);
        cu2_linebuf_init(&linebuf);
        cu2_recent_clear(&recent);
        send_event("ready");
    } else if (!dtr && cdc_connected) {
        cdc_connected = false;
        cancel_all(true);
        cu2_linebuf_init(&linebuf);
    }
}

void tud_cdc_rx_cb(uint8_t itf) { (void)itf; }

uint16_t tud_hid_get_report_cb(uint8_t instance, uint8_t report_id, hid_report_type_t report_type,
                               uint8_t *buffer, uint16_t reqlen) {
    (void)instance; (void)report_id; (void)report_type; (void)buffer; (void)reqlen;
    return 0;
}

// 主机下发键盘 LED 状态（CapsLock 等），忽略
void tud_hid_set_report_cb(uint8_t instance, uint8_t report_id, hid_report_type_t report_type,
                           uint8_t const *buffer, uint16_t bufsize) {
    (void)instance; (void)report_id; (void)report_type; (void)buffer; (void)bufsize;
}

// ---------- 入口 ----------
int main(void) {
    cu2_linebuf_init(&linebuf);
    cu2_recent_clear(&recent);
    memset(&exec, 0, sizeof exec);
    memset(&exec_state, 0, sizeof exec_state);

    tud_init(BOARD_TUD_RHPORT);

    for (;;) {
        tud_task();
        cdc_poll();
        exec_poll();
    }
}
