// 主机单测：协议解析、回执、行缓冲、动作展开。不需要 Pico SDK。
// 运行：scripts/test-firmware-host.sh
#include "../cu2_actions.h"
#include "../cu2_protocol.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int failures;
#define CHECK(cond) do { if (!(cond)) { failures++; fprintf(stderr, "FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); } } while (0)

static cu2_err_t parse(const char *s, cu2_cmd_t *c) { return cu2_parse_line(s, strlen(s), c); }

static void test_parse_ok(void) {
    cu2_cmd_t c;
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"ping\"}", &c) == CU2_OK);
    CHECK(c.op == CU2_OP_PING && strcmp(c.id, "1") == 0);

    CHECK(parse("{\"v\":1,\"id\":\"2\",\"op\":\"key\",\"key\":\"ENTER\"}", &c) == CU2_OK);
    CHECK(c.op == CU2_OP_KEY && c.keycode == 0x28 && c.modifiers == 0);

    CHECK(parse("{\"v\":1,\"id\":\"3\",\"op\":\"hotkey\",\"modifiers\":[\"GUI\"],\"key\":\"V\"}", &c) == CU2_OK);
    CHECK(c.op == CU2_OP_KEY && c.keycode == 0x19 && c.modifiers == 0x08);

    CHECK(parse("{\"v\":1,\"id\":\"3b\",\"op\":\"hotkey\",\"modifiers\":[\"gui\",\"shift\"],\"key\":\"z\"}", &c) == CU2_OK);
    CHECK(c.modifiers == 0x0A && c.keycode == 0x1D);

    CHECK(parse("{\"v\":1,\"id\":\"4\",\"op\":\"mouse_move\",\"dx\":20,\"dy\":-10}", &c) == CU2_OK);
    CHECK(c.op == CU2_OP_MOUSE_MOVE && c.dx == 20 && c.dy == -10 && c.step == CU2_MOVE_STEP_DEFAULT);
    CHECK(parse("{\"v\":1,\"id\":\"4b\",\"op\":\"mouse_move\",\"dx\":20,\"dy\":0,\"step\":127}", &c) == CU2_OK);
    CHECK(c.step == 127);

    CHECK(parse("{\"v\":1,\"id\":\"5\",\"op\":\"mouse_click\",\"button\":\"left\"}", &c) == CU2_OK);
    CHECK(c.op == CU2_OP_MOUSE_CLICK && c.button == CU2_BTN_LEFT && c.count == 1);

    CHECK(parse("{\"v\":1,\"id\":\"5b\",\"op\":\"mouse_click\",\"button\":\"right\",\"count\":2}", &c) == CU2_OK);
    CHECK(c.button == CU2_BTN_RIGHT && c.count == 2);

    CHECK(parse("{\"v\":1,\"id\":\"6\",\"op\":\"mouse_scroll\",\"dy\":-1}", &c) == CU2_OK);
    CHECK(c.op == CU2_OP_MOUSE_SCROLL && c.dy == -1 && c.dx == 0);

    CHECK(parse("{\"v\":1,\"id\":\"7\",\"op\":\"release_all\"}", &c) == CU2_OK);
    CHECK(c.op == CU2_OP_RELEASE_ALL);

    CHECK(parse("{\"v\":1,\"id\":\"8\",\"op\":\"type\",\"keys\":[[0,11],[2,4],[0,44]]}", &c) == CU2_OK);
    CHECK(c.op == CU2_OP_TYPE && c.key_count == 3 && c.keys[1][0] == 2 && c.keys[1][1] == 4);

    // 未知字段忽略、空白容忍、数字 id、键顺序无关
    CHECK(parse("  { \"op\" : \"ping\" , \"extra\": {\"a\":[1,2,{\"b\":null}]}, \"id\": 42, \"v\": 1 } ", &c) == CU2_OK);
    CHECK(strcmp(c.id, "42") == 0);

    CHECK(parse("{\"v\":1,\"id\":\"9\",\"op\":\"mouse_down\",\"button\":\"middle\"}", &c) == CU2_OK);
    CHECK(c.op == CU2_OP_MOUSE_DOWN && c.button == CU2_BTN_MIDDLE);
}

static void test_parse_errors(void) {
    cu2_cmd_t c;
    CHECK(parse("", &c) == CU2_ERR_BAD_JSON);
    CHECK(parse("ping", &c) == CU2_ERR_BAD_JSON);
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"ping\"", &c) == CU2_ERR_BAD_JSON);
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"ping\"} x", &c) == CU2_ERR_BAD_JSON);
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"ping\",}", &c) == CU2_ERR_BAD_JSON);
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"ping\",\"x\":1.5}", &c) == CU2_ERR_BAD_JSON);

    CHECK(parse("{\"id\":\"1\",\"op\":\"ping\"}", &c) == CU2_ERR_BAD_VERSION);
    CHECK(parse("{\"v\":2,\"id\":\"1\",\"op\":\"ping\"}", &c) == CU2_ERR_BAD_VERSION);
    CHECK(strcmp(c.id, "1") == 0);   // 错误也回带 id

    CHECK(parse("{\"v\":1,\"op\":\"ping\"}", &c) == CU2_ERR_MISSING_ID);
    CHECK(parse("{\"v\":1,\"id\":\"\",\"op\":\"ping\"}", &c) == CU2_ERR_MISSING_ID);
    CHECK(parse("{\"v\":1,\"id\":\"a b\",\"op\":\"ping\"}", &c) == CU2_ERR_MISSING_ID);
    CHECK(parse("{\"v\":1,\"id\":\"123456789012345678901234567890123\",\"op\":\"ping\"}", &c) == CU2_ERR_MISSING_ID);

    CHECK(parse("{\"v\":1,\"id\":\"1\"}", &c) == CU2_ERR_UNKNOWN_OP);
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"format_disk\"}", &c) == CU2_ERR_UNKNOWN_OP);

    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"key\"}", &c) == CU2_ERR_BAD_ARG);
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"key\",\"key\":\"NOPE\"}", &c) == CU2_ERR_BAD_ARG);
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"key\",\"key\":\"A\",\"modifiers\":[\"HYPER\"]}", &c) == CU2_ERR_BAD_ARG);
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"hotkey\",\"key\":\"A\"}", &c) == CU2_ERR_BAD_ARG);
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"hotkey\",\"key\":\"A\",\"modifiers\":[]}", &c) == CU2_ERR_BAD_ARG);
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"type\",\"keys\":[]}", &c) == CU2_ERR_BAD_ARG);
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"type\",\"keys\":[[0,0]]}", &c) == CU2_ERR_BAD_ARG);
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"type\",\"keys\":[[256,4]]}", &c) == CU2_ERR_BAD_ARG);
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"mouse_move\"}", &c) == CU2_ERR_BAD_ARG);
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"mouse_move\",\"dx\":5000}", &c) == CU2_ERR_BAD_ARG);
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"mouse_move\",\"dx\":5,\"step\":0}", &c) == CU2_ERR_BAD_ARG);
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"mouse_move\",\"dx\":5,\"step\":128}", &c) == CU2_ERR_BAD_ARG);
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"mouse_click\"}", &c) == CU2_ERR_BAD_ARG);
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"mouse_click\",\"button\":\"x1\"}", &c) == CU2_ERR_BAD_ARG);
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"mouse_click\",\"button\":\"left\",\"count\":4}", &c) == CU2_ERR_BAD_ARG);
    CHECK(parse("{\"v\":1,\"id\":\"1\",\"op\":\"mouse_scroll\",\"dy\":0}", &c) == CU2_ERR_BAD_ARG);

    // 65 个按键超限
    char big[2048] = "{\"v\":1,\"id\":\"1\",\"op\":\"type\",\"keys\":[";
    for (int i = 0; i < 65; i++) strcat(big, i ? ",[0,4]" : "[0,4]");
    strcat(big, "]}");
    CHECK(parse(big, &c) == CU2_ERR_BAD_ARG);
}

static void test_format(void) {
    char buf[256];
    int n = cu2_format_response(buf, sizeof buf, "7", "accepted", NULL);
    CHECK(n > 0 && strcmp(buf, "{\"v\":1,\"id\":\"7\",\"status\":\"accepted\"}\n") == 0);

    n = cu2_format_error(buf, sizeof buf, NULL, CU2_ERR_LINE_TOO_LONG);
    CHECK(n > 0 && strcmp(buf, "{\"v\":1,\"id\":null,\"status\":\"error\",\"code\":\"line_too_long\",\"message\":\"line exceeds 1024 bytes\"}\n") == 0);

    n = cu2_format_event(buf, sizeof buf, "ready", ",\"proto\":1");
    CHECK(n > 0 && strcmp(buf, "{\"v\":1,\"event\":\"ready\",\"proto\":1}\n") == 0);

    CHECK(cu2_format_response(buf, 10, "7", "accepted", NULL) == -1);
}

// ---- 行缓冲 ----
static char lines[8][CU2_LINE_MAX];
static int line_n, overflow_n;
static void on_line(const char *l, size_t len, void *ctx) { (void)ctx; if (line_n < 8) { memcpy(lines[line_n], l, len); lines[line_n][len] = 0; } line_n++; }
static void on_overflow(void *ctx) { (void)ctx; overflow_n++; }

static void test_linebuf(void) {
    cu2_linebuf_t lb;
    cu2_linebuf_init(&lb);
    line_n = overflow_n = 0;
    const char *a = "{\"a\":1}\r\n{\"b\"";
    const char *b = ":2}\n\n\n{\"c\":3}\n";
    cu2_linebuf_push(&lb, (const uint8_t *)a, strlen(a), on_line, on_overflow, NULL);
    CHECK(line_n == 1 && strcmp(lines[0], "{\"a\":1}") == 0);
    cu2_linebuf_push(&lb, (const uint8_t *)b, strlen(b), on_line, on_overflow, NULL);
    CHECK(line_n == 3 && strcmp(lines[1], "{\"b\":2}") == 0 && strcmp(lines[2], "{\"c\":3}") == 0);
    CHECK(overflow_n == 0);

    // 超长行：丢弃，行结束时报告一次，之后恢复正常
    char *huge = malloc(CU2_LINE_MAX + 100);
    memset(huge, 'x', CU2_LINE_MAX + 50);
    huge[CU2_LINE_MAX + 50] = '\n';
    huge[CU2_LINE_MAX + 51] = 0;
    cu2_linebuf_push(&lb, (const uint8_t *)huge, strlen(huge), on_line, on_overflow, NULL);
    CHECK(overflow_n == 1 && line_n == 3);
    cu2_linebuf_push(&lb, (const uint8_t *)"ok\n", 3, on_line, on_overflow, NULL);
    CHECK(line_n == 4 && strcmp(lines[3], "ok") == 0);
    free(huge);

    // 恰好 CU2_LINE_MAX-1 字节 + 换行可接受
    cu2_linebuf_init(&lb);
    line_n = overflow_n = 0;
    char *edge = malloc(CU2_LINE_MAX + 1);
    memset(edge, 'y', CU2_LINE_MAX - 1);
    edge[CU2_LINE_MAX - 1] = '\n';
    cu2_linebuf_push(&lb, (const uint8_t *)edge, CU2_LINE_MAX, on_line, on_overflow, NULL);
    CHECK(line_n == 1 && overflow_n == 0);
    free(edge);
}

static void test_recent(void) {
    cu2_recent_ids_t r;
    cu2_recent_clear(&r);
    CHECK(!cu2_recent_contains(&r, "1"));
    cu2_recent_add(&r, "1");
    CHECK(cu2_recent_contains(&r, "1"));
    char id[16];
    for (int i = 0; i < CU2_RECENT_IDS; i++) { snprintf(id, sizeof id, "x%d", i); cu2_recent_add(&r, id); }
    CHECK(!cu2_recent_contains(&r, "1"));   // 被挤出
    CHECK(cu2_recent_contains(&r, "x31"));
    cu2_recent_clear(&r);
    CHECK(!cu2_recent_contains(&r, "x31"));
}

static void test_actions(void) {
    cu2_cmd_t c;
    cu2_exec_state_t st = {0};
    cu2_step_t s;

    // key: 按下 + 释放
    parse("{\"v\":1,\"id\":\"1\",\"op\":\"hotkey\",\"modifiers\":[\"GUI\"],\"key\":\"V\"}", &c);
    CHECK(cu2_step_count(&c) == 2);
    cu2_step_at(&c, 0, &st, &s);
    CHECK(s.report_id == CU2_REPORT_ID_KEYBOARD && s.modifier == 0x08 && s.keycode == 0x19 && s.hold_ms == CU2_KEY_PRESS_MS);
    cu2_step_at(&c, 1, &st, &s);
    CHECK(s.report_id == CU2_REPORT_ID_KEYBOARD && s.modifier == 0 && s.keycode == 0);

    // type: 重复字符之间有释放
    parse("{\"v\":1,\"id\":\"2\",\"op\":\"type\",\"keys\":[[0,15],[0,15]]}", &c);
    CHECK(cu2_step_count(&c) == 4);
    cu2_step_at(&c, 0, &st, &s); CHECK(s.keycode == 15);
    cu2_step_at(&c, 1, &st, &s); CHECK(s.keycode == 0);
    cu2_step_at(&c, 2, &st, &s); CHECK(s.keycode == 15);
    cu2_step_at(&c, 3, &st, &s); CHECK(s.keycode == 0);

    // mouse_move: 默认每报告 ≤4 单位，总和精确
    parse("{\"v\":1,\"id\":\"3\",\"op\":\"mouse_move\",\"dx\":300,\"dy\":-130}", &c);
    unsigned n = cu2_step_count(&c);
    CHECK(n == 75);
    long sx = 0, sy = 0;
    for (unsigned i = 0; i < n; i++) {
        cu2_step_at(&c, i, &st, &s);
        CHECK(s.report_id == CU2_REPORT_ID_MOUSE && s.buttons == 0);
        CHECK(s.x >= -4 && s.x <= 4 && s.y >= -4 && s.y <= 4);
        sx += s.x; sy += s.y;
    }
    CHECK(sx == 300 && sy == -130);

    // step=127 时退回大块拆分
    parse("{\"v\":1,\"id\":\"3a\",\"op\":\"mouse_move\",\"dx\":300,\"dy\":-130,\"step\":127}", &c);
    CHECK(cu2_step_count(&c) == 3);

    parse("{\"v\":1,\"id\":\"3b\",\"op\":\"mouse_move\",\"dx\":-4096,\"dy\":4096}", &c);
    n = cu2_step_count(&c);
    sx = sy = 0;
    CHECK(n == 1024);
    for (unsigned i = 0; i < n; i++) { cu2_step_at(&c, i, &st, &s); sx += s.x; sy += s.y; CHECK(s.x >= -4 && s.y <= 4); }
    CHECK(sx == -4096 && sy == 4096);

    // click ×2：按下/释放交替，结束后无按钮保持
    parse("{\"v\":1,\"id\":\"4\",\"op\":\"mouse_click\",\"button\":\"left\",\"count\":2}", &c);
    CHECK(cu2_step_count(&c) == 4);
    cu2_step_at(&c, 0, &st, &s); CHECK(s.buttons == CU2_BTN_LEFT);
    cu2_step_at(&c, 1, &st, &s); CHECK(s.buttons == 0);
    cu2_step_at(&c, 2, &st, &s); CHECK(s.buttons == CU2_BTN_LEFT);
    cu2_step_at(&c, 3, &st, &s); CHECK(s.buttons == 0);
    CHECK(st.held_buttons == 0);

    // down → move 携带按钮（拖拽）→ up
    parse("{\"v\":1,\"id\":\"5\",\"op\":\"mouse_down\",\"button\":\"left\"}", &c);
    cu2_step_at(&c, 0, &st, &s); CHECK(s.buttons == CU2_BTN_LEFT && st.held_buttons == CU2_BTN_LEFT);
    parse("{\"v\":1,\"id\":\"6\",\"op\":\"mouse_move\",\"dx\":10,\"dy\":0}", &c);
    CHECK(cu2_step_count(&c) == 3);
    cu2_step_at(&c, 0, &st, &s); CHECK(s.buttons == CU2_BTN_LEFT && s.x == 3);
    cu2_step_at(&c, 1, &st, &s); CHECK(s.buttons == CU2_BTN_LEFT && s.x == 3);
    cu2_step_at(&c, 2, &st, &s); CHECK(s.buttons == CU2_BTN_LEFT && s.x == 4);
    parse("{\"v\":1,\"id\":\"7\",\"op\":\"mouse_up\",\"button\":\"left\"}", &c);
    cu2_step_at(&c, 0, &st, &s); CHECK(s.buttons == 0 && st.held_buttons == 0);

    // scroll
    parse("{\"v\":1,\"id\":\"8\",\"op\":\"mouse_scroll\",\"dy\":-1}", &c);
    CHECK(cu2_step_count(&c) == 1);
    cu2_step_at(&c, 0, &st, &s); CHECK(s.wheel == -1 && s.pan == 0 && s.x == 0);

    // release_all 清掉按钮保持
    st.held_buttons = CU2_BTN_RIGHT;
    parse("{\"v\":1,\"id\":\"9\",\"op\":\"release_all\"}", &c);
    CHECK(cu2_step_count(&c) == 2);
    cu2_step_at(&c, 0, &st, &s); CHECK(s.report_id == CU2_REPORT_ID_KEYBOARD && s.modifier == 0 && s.keycode == 0);
    cu2_step_at(&c, 1, &st, &s); CHECK(s.report_id == CU2_REPORT_ID_MOUSE && s.buttons == 0);
    CHECK(st.held_buttons == 0);

    parse("{\"v\":1,\"id\":\"10\",\"op\":\"ping\"}", &c);
    CHECK(cu2_step_count(&c) == 0 && cu2_estimated_ms(&c) == 0);
}

static void test_keys(void) {
    uint8_t k;
    CHECK(cu2_lookup_key("a", &k) && k == 0x04);
    CHECK(cu2_lookup_key("Z", &k) && k == 0x1D);
    CHECK(cu2_lookup_key("1", &k) && k == 0x1E);
    CHECK(cu2_lookup_key("0", &k) && k == 0x27);
    CHECK(cu2_lookup_key("enter", &k) && k == 0x28);
    CHECK(cu2_lookup_key("F12", &k) && k == 0x45);
    CHECK(cu2_lookup_key("PageDown", &k) && k == 0x4E);
    CHECK(!cu2_lookup_key("", &k));
    CHECK(!cu2_lookup_key("?", &k));
    CHECK(!cu2_lookup_key("F13", &k));
    uint8_t m;
    CHECK(cu2_lookup_modifier("RGUI", &m) && m == 0x80);
    CHECK(!cu2_lookup_modifier("CMD", &m));
}

int main(void) {
    test_parse_ok();
    test_parse_errors();
    test_format();
    test_linebuf();
    test_recent();
    test_actions();
    test_keys();
    if (failures) { fprintf(stderr, "%d failure(s)\n", failures); return 1; }
    printf("firmware host tests: all passed\n");
    return 0;
}
