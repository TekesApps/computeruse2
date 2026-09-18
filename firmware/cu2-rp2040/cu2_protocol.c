// CU2 协议：极简 JSON 解析（只支持协议需要的扁平对象）、回执格式化、行缓冲、重复 ID 记录。
#include "cu2_protocol.h"
#include <stdio.h>
#include <string.h>

// ---------- 极简 JSON 解析 ----------

typedef struct { const char *p; const char *end; } jp_t;

#define JP_MAX_DEPTH 4
#define JP_STR_MAX 64

static void jp_ws(jp_t *j) {
    while (j->p < j->end && (*j->p == ' ' || *j->p == '\t' || *j->p == '\r' || *j->p == '\n')) j->p++;
}

static bool jp_peek(jp_t *j, char c) { return j->p < j->end && *j->p == c; }

static bool jp_expect(jp_t *j, char c) {
    jp_ws(j);
    if (!jp_peek(j, c)) return false;
    j->p++;
    return true;
}

// 解析字符串到 out（容量 cap，含 '\0'）。只支持 \" \\ \/ \n \r \t 转义；\u 拒绝。
static bool jp_string(jp_t *j, char *out, size_t cap) {
    jp_ws(j);
    if (!jp_peek(j, '"')) return false;
    j->p++;
    size_t n = 0;
    while (j->p < j->end) {
        char c = *j->p++;
        if (c == '"') { out[n] = '\0'; return true; }
        if (c == '\\') {
            if (j->p >= j->end) return false;
            char e = *j->p++;
            switch (e) {
                case '"': c = '"'; break;
                case '\\': c = '\\'; break;
                case '/': c = '/'; break;
                case 'n': c = '\n'; break;
                case 'r': c = '\r'; break;
                case 't': c = '\t'; break;
                default: return false;
            }
        } else if ((unsigned char)c < 0x20) {
            return false;
        }
        if (n + 1 >= cap) return false;
        out[n++] = c;
    }
    return false;
}

static bool jp_int(jp_t *j, long *out) {
    jp_ws(j);
    bool neg = false;
    if (jp_peek(j, '-')) { neg = true; j->p++; }
    if (j->p >= j->end || *j->p < '0' || *j->p > '9') return false;
    long v = 0;
    int digits = 0;
    while (j->p < j->end && *j->p >= '0' && *j->p <= '9') {
        if (++digits > 9) return false;
        v = v * 10 + (*j->p - '0');
        j->p++;
    }
    // 不接受小数/指数
    if (j->p < j->end && (*j->p == '.' || *j->p == 'e' || *j->p == 'E')) return false;
    *out = neg ? -v : v;
    return true;
}

static bool jp_literal(jp_t *j, const char *lit) {
    size_t n = strlen(lit);
    if ((size_t)(j->end - j->p) < n || memcmp(j->p, lit, n) != 0) return false;
    j->p += n;
    return true;
}

static bool jp_skip_value(jp_t *j, int depth);

static bool jp_skip_container(jp_t *j, char open, char close, int depth) {
    if (depth >= JP_MAX_DEPTH) return false;
    j->p++;  // open
    jp_ws(j);
    if (jp_peek(j, close)) { j->p++; return true; }
    for (;;) {
        if (open == '{') {
            char k[JP_STR_MAX];
            if (!jp_string(j, k, sizeof k)) return false;
            if (!jp_expect(j, ':')) return false;
        }
        if (!jp_skip_value(j, depth + 1)) return false;
        jp_ws(j);
        if (jp_peek(j, ',')) { j->p++; continue; }
        if (jp_peek(j, close)) { j->p++; return true; }
        return false;
    }
}

static bool jp_skip_value(jp_t *j, int depth) {
    jp_ws(j);
    if (j->p >= j->end) return false;
    char c = *j->p;
    if (c == '"') { char tmp[JP_STR_MAX]; return jp_string(j, tmp, sizeof tmp); }
    if (c == '{') return jp_skip_container(j, '{', '}', depth);
    if (c == '[') return jp_skip_container(j, '[', ']', depth);
    if (c == 't') return jp_literal(j, "true");
    if (c == 'f') return jp_literal(j, "false");
    if (c == 'n') return jp_literal(j, "null");
    long v;
    return jp_int(j, &v);
}

// ---------- 指令解析 ----------

static bool id_char_ok(char c) { return c >= 0x21 && c <= 0x7E && c != '"' && c != '\\'; }

static bool id_valid(const char *id) {
    size_t n = strlen(id);
    if (n == 0 || n > CU2_ID_MAX) return false;
    for (size_t i = 0; i < n; i++) if (!id_char_ok(id[i])) return false;
    return true;
}

typedef struct {
    bool has_v, has_id, has_op;
    long v;
    char op[JP_STR_MAX];
    char key[JP_STR_MAX];   bool has_key;
    uint8_t modifiers;      bool has_modifiers; bool modifiers_bad;
    long dx, dy, count;     bool has_dx, has_dy, has_count;
    long step;              bool has_step;
    char button[JP_STR_MAX]; bool has_button;
    bool has_keys, keys_bad;
} fields_t;

static bool parse_modifiers(jp_t *j, fields_t *f) {
    if (!jp_expect(j, '[')) return false;
    f->has_modifiers = true;
    jp_ws(j);
    if (jp_peek(j, ']')) { j->p++; return true; }
    for (;;) {
        char name[JP_STR_MAX];
        if (!jp_string(j, name, sizeof name)) return false;
        uint8_t m;
        if (cu2_lookup_modifier(name, &m)) f->modifiers |= m; else f->modifiers_bad = true;
        jp_ws(j);
        if (jp_peek(j, ',')) { j->p++; continue; }
        if (jp_peek(j, ']')) { j->p++; return true; }
        return false;
    }
}

static bool parse_keys(jp_t *j, fields_t *f, cu2_cmd_t *out) {
    if (!jp_expect(j, '[')) return false;
    f->has_keys = true;
    out->key_count = 0;
    jp_ws(j);
    if (jp_peek(j, ']')) { j->p++; return true; }
    for (;;) {
        long m, k;
        if (!jp_expect(j, '[') || !jp_int(j, &m) || !jp_expect(j, ',') || !jp_int(j, &k) || !jp_expect(j, ']')) return false;
        if (m < 0 || m > 255 || k < 1 || k > 231) f->keys_bad = true;
        else if (out->key_count >= CU2_TYPE_MAX) f->keys_bad = true;
        else {
            out->keys[out->key_count][0] = (uint8_t)m;
            out->keys[out->key_count][1] = (uint8_t)k;
            out->key_count++;
        }
        jp_ws(j);
        if (jp_peek(j, ',')) { j->p++; continue; }
        if (jp_peek(j, ']')) { j->p++; return true; }
        return false;
    }
}

static bool key_eq(const char *k, const char *lit) { return strcmp(k, lit) == 0; }

cu2_err_t cu2_parse_line(const char *line, size_t len, cu2_cmd_t *out) {
    memset(out, 0, sizeof *out);
    fields_t f;
    memset(&f, 0, sizeof f);
    jp_t j = { line, line + len };

    if (!jp_expect(&j, '{')) return CU2_ERR_BAD_JSON;
    jp_ws(&j);
    if (!jp_peek(&j, '}')) {
        for (;;) {
            char k[JP_STR_MAX];
            if (!jp_string(&j, k, sizeof k)) return CU2_ERR_BAD_JSON;
            if (!jp_expect(&j, ':')) return CU2_ERR_BAD_JSON;
            jp_ws(&j);
            if (key_eq(k, "v")) {
                if (!jp_int(&j, &f.v)) return CU2_ERR_BAD_JSON;
                f.has_v = true;
            } else if (key_eq(k, "id")) {
                char tmp[JP_STR_MAX];
                if (jp_peek(&j, '"')) {
                    if (!jp_string(&j, tmp, sizeof tmp)) return CU2_ERR_BAD_JSON;
                } else {
                    long v;
                    if (!jp_int(&j, &v)) return CU2_ERR_BAD_JSON;
                    snprintf(tmp, sizeof tmp, "%ld", v);
                }
                f.has_id = true;
                if (id_valid(tmp)) strcpy(out->id, tmp);
            } else if (key_eq(k, "op")) {
                if (!jp_string(&j, f.op, sizeof f.op)) return CU2_ERR_BAD_JSON;
                f.has_op = true;
            } else if (key_eq(k, "key")) {
                if (!jp_string(&j, f.key, sizeof f.key)) return CU2_ERR_BAD_JSON;
                f.has_key = true;
            } else if (key_eq(k, "modifiers")) {
                if (!parse_modifiers(&j, &f)) return CU2_ERR_BAD_JSON;
            } else if (key_eq(k, "keys")) {
                if (!parse_keys(&j, &f, out)) return CU2_ERR_BAD_JSON;
            } else if (key_eq(k, "dx")) {
                if (!jp_int(&j, &f.dx)) return CU2_ERR_BAD_JSON;
                f.has_dx = true;
            } else if (key_eq(k, "dy")) {
                if (!jp_int(&j, &f.dy)) return CU2_ERR_BAD_JSON;
                f.has_dy = true;
            } else if (key_eq(k, "step")) {
                if (!jp_int(&j, &f.step)) return CU2_ERR_BAD_JSON;
                f.has_step = true;
            } else if (key_eq(k, "count")) {
                if (!jp_int(&j, &f.count)) return CU2_ERR_BAD_JSON;
                f.has_count = true;
            } else if (key_eq(k, "button")) {
                if (!jp_string(&j, f.button, sizeof f.button)) return CU2_ERR_BAD_JSON;
                f.has_button = true;
            } else {
                if (!jp_skip_value(&j, 0)) return CU2_ERR_BAD_JSON;
            }
            jp_ws(&j);
            if (jp_peek(&j, ',')) { j.p++; continue; }
            if (jp_peek(&j, '}')) break;
            return CU2_ERR_BAD_JSON;
        }
    }
    j.p++;  // '}'
    jp_ws(&j);
    if (j.p != j.end) return CU2_ERR_BAD_JSON;

    if (!f.has_v || f.v != CU2_PROTO_VERSION) return CU2_ERR_BAD_VERSION;
    if (!f.has_id || out->id[0] == '\0') return CU2_ERR_MISSING_ID;
    if (!f.has_op) return CU2_ERR_UNKNOWN_OP;

    if (key_eq(f.op, "ping")) {
        out->op = CU2_OP_PING;
    } else if (key_eq(f.op, "key") || key_eq(f.op, "hotkey")) {
        out->op = CU2_OP_KEY;
        if (!f.has_key || f.modifiers_bad) return CU2_ERR_BAD_ARG;
        if (!cu2_lookup_key(f.key, &out->keycode)) return CU2_ERR_BAD_ARG;
        if (key_eq(f.op, "hotkey") && f.modifiers == 0) return CU2_ERR_BAD_ARG;
        out->modifiers = f.modifiers;
    } else if (key_eq(f.op, "type")) {
        out->op = CU2_OP_TYPE;
        if (!f.has_keys || f.keys_bad || out->key_count == 0) return CU2_ERR_BAD_ARG;
    } else if (key_eq(f.op, "mouse_move")) {
        out->op = CU2_OP_MOUSE_MOVE;
        if (!f.has_dx && !f.has_dy) return CU2_ERR_BAD_ARG;
        if (f.dx < -CU2_MOVE_MAX || f.dx > CU2_MOVE_MAX || f.dy < -CU2_MOVE_MAX || f.dy > CU2_MOVE_MAX) return CU2_ERR_BAD_ARG;
        out->dx = (int16_t)f.dx; out->dy = (int16_t)f.dy;
        long step = f.has_step ? f.step : CU2_MOVE_STEP_DEFAULT;
        if (step < 1 || step > 127) return CU2_ERR_BAD_ARG;
        out->step = (uint8_t)step;
    } else if (key_eq(f.op, "mouse_click") || key_eq(f.op, "mouse_down") || key_eq(f.op, "mouse_up")) {
        out->op = key_eq(f.op, "mouse_click") ? CU2_OP_MOUSE_CLICK
                : key_eq(f.op, "mouse_down") ? CU2_OP_MOUSE_DOWN : CU2_OP_MOUSE_UP;
        if (!f.has_button || !cu2_lookup_button(f.button, &out->button)) return CU2_ERR_BAD_ARG;
        long count = f.has_count ? f.count : 1;
        if (count < 1 || count > CU2_CLICK_MAX) return CU2_ERR_BAD_ARG;
        out->count = (uint8_t)count;
    } else if (key_eq(f.op, "mouse_scroll")) {
        out->op = CU2_OP_MOUSE_SCROLL;
        if (!f.has_dx && !f.has_dy) return CU2_ERR_BAD_ARG;
        if (f.dx < -CU2_SCROLL_MAX || f.dx > CU2_SCROLL_MAX || f.dy < -CU2_SCROLL_MAX || f.dy > CU2_SCROLL_MAX) return CU2_ERR_BAD_ARG;
        if (f.dx == 0 && f.dy == 0) return CU2_ERR_BAD_ARG;
        out->dx = (int16_t)f.dx; out->dy = (int16_t)f.dy;
    } else if (key_eq(f.op, "release_all")) {
        out->op = CU2_OP_RELEASE_ALL;
    } else {
        return CU2_ERR_UNKNOWN_OP;
    }
    return CU2_OK;
}

// ---------- 错误码 ----------

const char *cu2_err_code(cu2_err_t err) {
    switch (err) {
        case CU2_OK: return "ok";
        case CU2_ERR_BAD_JSON: return "bad_json";
        case CU2_ERR_BAD_VERSION: return "bad_version";
        case CU2_ERR_MISSING_ID: return "missing_id";
        case CU2_ERR_DUPLICATE_ID: return "duplicate_id";
        case CU2_ERR_UNKNOWN_OP: return "unknown_op";
        case CU2_ERR_BAD_ARG: return "bad_arg";
        case CU2_ERR_LINE_TOO_LONG: return "line_too_long";
        case CU2_ERR_BUSY: return "busy";
        case CU2_ERR_NOT_READY: return "not_ready";
        case CU2_ERR_CANCELLED: return "cancelled";
    }
    return "unknown";
}

const char *cu2_err_message(cu2_err_t err) {
    switch (err) {
        case CU2_OK: return "ok";
        case CU2_ERR_BAD_JSON: return "line is not a JSON object";
        case CU2_ERR_BAD_VERSION: return "v must be 1";
        case CU2_ERR_MISSING_ID: return "id missing or invalid";
        case CU2_ERR_DUPLICATE_ID: return "id already used on this connection";
        case CU2_ERR_UNKNOWN_OP: return "unknown op";
        case CU2_ERR_BAD_ARG: return "missing, out-of-range or unknown argument";
        case CU2_ERR_LINE_TOO_LONG: return "line exceeds 1024 bytes";
        case CU2_ERR_BUSY: return "command queue full";
        case CU2_ERR_NOT_READY: return "usb not mounted or suspended";
        case CU2_ERR_CANCELLED: return "cancelled before completion";
    }
    return "unknown error";
}

// ---------- 回执 ----------

static int put(char *buf, size_t cap, size_t *n, const char *s) {
    size_t l = strlen(s);
    if (*n + l >= cap) return -1;
    memcpy(buf + *n, s, l);
    *n += l;
    return 0;
}

// id 已限定为可打印 ASCII 且不含 " 和 \，无需转义。
int cu2_format_response(char *buf, size_t cap, const char *id, const char *status, const char *extra) {
    size_t n = 0;
    if (put(buf, cap, &n, "{\"v\":1,\"id\":")) return -1;
    if (id) {
        if (put(buf, cap, &n, "\"") || put(buf, cap, &n, id) || put(buf, cap, &n, "\"")) return -1;
    } else if (put(buf, cap, &n, "null")) {
        return -1;
    }
    if (put(buf, cap, &n, ",\"status\":\"") || put(buf, cap, &n, status) || put(buf, cap, &n, "\"")) return -1;
    if (extra && put(buf, cap, &n, extra)) return -1;
    if (put(buf, cap, &n, "}\n")) return -1;
    buf[n] = '\0';
    return (int)n;
}

int cu2_format_error(char *buf, size_t cap, const char *id, cu2_err_t err) {
    char extra[128];
    snprintf(extra, sizeof extra, ",\"code\":\"%s\",\"message\":\"%s\"", cu2_err_code(err), cu2_err_message(err));
    return cu2_format_response(buf, cap, id, "error", extra);
}

int cu2_format_event(char *buf, size_t cap, const char *event, const char *extra) {
    size_t n = 0;
    if (put(buf, cap, &n, "{\"v\":1,\"event\":\"") || put(buf, cap, &n, event) || put(buf, cap, &n, "\"")) return -1;
    if (extra && put(buf, cap, &n, extra)) return -1;
    if (put(buf, cap, &n, "}\n")) return -1;
    buf[n] = '\0';
    return (int)n;
}

// ---------- 行缓冲 ----------

void cu2_linebuf_init(cu2_linebuf_t *lb) { lb->len = 0; lb->overflow = false; }

void cu2_linebuf_push(cu2_linebuf_t *lb, const uint8_t *data, size_t n,
                      cu2_line_cb on_line, cu2_overflow_cb on_overflow, void *ctx) {
    for (size_t i = 0; i < n; i++) {
        char c = (char)data[i];
        if (c == '\n') {
            if (lb->overflow) {
                lb->overflow = false;
                if (on_overflow) on_overflow(ctx);
            } else if (lb->len > 0) {
                lb->buf[lb->len] = '\0';
                on_line(lb->buf, lb->len, ctx);
            }
            lb->len = 0;
            continue;
        }
        if (c == '\r' || lb->overflow) continue;
        if (lb->len + 1 >= CU2_LINE_MAX) {   // 预留 '\0' 与换行位
            lb->overflow = true;
            lb->len = 0;
            continue;
        }
        lb->buf[lb->len++] = c;
    }
}

// ---------- 最近 ID ----------

void cu2_recent_clear(cu2_recent_ids_t *r) { memset(r, 0, sizeof *r); }

bool cu2_recent_contains(const cu2_recent_ids_t *r, const char *id) {
    for (unsigned i = 0; i < CU2_RECENT_IDS; i++) {
        if (r->ids[i][0] && strcmp(r->ids[i], id) == 0) return true;
    }
    return false;
}

void cu2_recent_add(cu2_recent_ids_t *r, const char *id) {
    strncpy(r->ids[r->next], id, CU2_ID_MAX);
    r->ids[r->next][CU2_ID_MAX] = '\0';
    r->next = (r->next + 1) % CU2_RECENT_IDS;
}
