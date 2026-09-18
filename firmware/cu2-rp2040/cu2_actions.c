#include "cu2_actions.h"
#include <stdlib.h>
#include <string.h>

static unsigned chunks_for(int16_t dx, int16_t dy, unsigned step) {
    unsigned ax = (unsigned)abs(dx), ay = (unsigned)abs(dy);
    unsigned m = ax > ay ? ax : ay;
    return m == 0 ? 0 : (m + step - 1) / step;
}

static unsigned move_step(const cu2_cmd_t *cmd) { return cmd->step ? cmd->step : CU2_MOVE_STEP_DEFAULT; }

// 第 i 块（共 n 块）在总量 total 上的增量，均匀分配且总和精确等于 total。
static int8_t chunk_delta(int16_t total, unsigned i, unsigned n) {
    long a = (long)total * (long)(i + 1) / (long)n;
    long b = (long)total * (long)i / (long)n;
    return (int8_t)(a - b);
}

unsigned cu2_step_count(const cu2_cmd_t *cmd) {
    switch (cmd->op) {
        case CU2_OP_PING: return 0;
        case CU2_OP_KEY: return 2;
        case CU2_OP_TYPE: return cmd->key_count * 2u;
        case CU2_OP_MOUSE_MOVE: return chunks_for(cmd->dx, cmd->dy, move_step(cmd));
        case CU2_OP_MOUSE_CLICK: return cmd->count * 2u;
        case CU2_OP_MOUSE_DOWN: return 1;
        case CU2_OP_MOUSE_UP: return 1;
        case CU2_OP_MOUSE_SCROLL: return chunks_for(cmd->dx, cmd->dy, 127);
        case CU2_OP_RELEASE_ALL: return 2;
    }
    return 0;
}

static void kb(cu2_step_t *s, uint8_t mod, uint8_t key, uint16_t hold) {
    memset(s, 0, sizeof *s);
    s->report_id = CU2_REPORT_ID_KEYBOARD;
    s->modifier = mod;
    s->keycode = key;
    s->hold_ms = hold;
}

static void mouse(cu2_step_t *s, uint8_t buttons, int8_t x, int8_t y, int8_t wheel, int8_t pan, uint16_t hold) {
    memset(s, 0, sizeof *s);
    s->report_id = CU2_REPORT_ID_MOUSE;
    s->buttons = buttons;
    s->x = x; s->y = y; s->wheel = wheel; s->pan = pan;
    s->hold_ms = hold;
}

void cu2_step_at(const cu2_cmd_t *cmd, unsigned idx, cu2_exec_state_t *st, cu2_step_t *out) {
    unsigned n;
    switch (cmd->op) {
        case CU2_OP_KEY:
            if (idx == 0) kb(out, cmd->modifiers, cmd->keycode, CU2_KEY_PRESS_MS);
            else kb(out, 0, 0, CU2_KEY_RELEASE_MS);
            return;
        case CU2_OP_TYPE:
            if ((idx & 1) == 0) kb(out, cmd->keys[idx / 2][0], cmd->keys[idx / 2][1], CU2_TYPE_PRESS_MS);
            else kb(out, 0, 0, CU2_TYPE_RELEASE_MS);
            return;
        case CU2_OP_MOUSE_MOVE:
            n = chunks_for(cmd->dx, cmd->dy, move_step(cmd));
            mouse(out, st->held_buttons, chunk_delta(cmd->dx, idx, n), chunk_delta(cmd->dy, idx, n), 0, 0, CU2_MOUSE_STEP_MS);
            return;
        case CU2_OP_MOUSE_CLICK:
            if ((idx & 1) == 0) {
                st->held_buttons |= cmd->button;
                mouse(out, st->held_buttons, 0, 0, 0, 0, CU2_CLICK_PRESS_MS);
            } else {
                st->held_buttons &= (uint8_t)~cmd->button;
                mouse(out, st->held_buttons, 0, 0, 0, 0, CU2_CLICK_RELEASE_MS);
            }
            return;
        case CU2_OP_MOUSE_DOWN:
            st->held_buttons |= cmd->button;
            mouse(out, st->held_buttons, 0, 0, 0, 0, CU2_CLICK_PRESS_MS);
            return;
        case CU2_OP_MOUSE_UP:
            st->held_buttons &= (uint8_t)~cmd->button;
            mouse(out, st->held_buttons, 0, 0, 0, 0, CU2_CLICK_RELEASE_MS);
            return;
        case CU2_OP_MOUSE_SCROLL:
            n = chunks_for(cmd->dx, cmd->dy, 127);
            mouse(out, st->held_buttons, 0, 0, chunk_delta(cmd->dy, idx, n), chunk_delta(cmd->dx, idx, n), CU2_MOUSE_STEP_MS);
            return;
        case CU2_OP_RELEASE_ALL:
            st->held_buttons = 0;
            if (idx == 0) kb(out, 0, 0, CU2_KEY_RELEASE_MS);
            else mouse(out, 0, 0, 0, 0, 0, CU2_CLICK_RELEASE_MS);
            return;
        case CU2_OP_PING:
        default:
            memset(out, 0, sizeof *out);
            return;
    }
}

unsigned cu2_estimated_ms(const cu2_cmd_t *cmd) {
    unsigned total = 0;
    cu2_exec_state_t st = {0};
    unsigned n = cu2_step_count(cmd);
    for (unsigned i = 0; i < n; i++) {
        cu2_step_t s;
        cu2_step_at(cmd, i, &st, &s);
        total += s.hold_ms;
    }
    return total;
}
