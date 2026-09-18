// 把一条指令展开为按顺序发送的 HID 报告步骤。不依赖 TinyUSB，可主机单测。
#ifndef CU2_ACTIONS_H
#define CU2_ACTIONS_H

#include "cu2_protocol.h"

#define CU2_REPORT_ID_KEYBOARD 1
#define CU2_REPORT_ID_MOUSE 2

// 时序（毫秒）
#define CU2_KEY_PRESS_MS 20
#define CU2_KEY_RELEASE_MS 20
#define CU2_TYPE_PRESS_MS 12
#define CU2_TYPE_RELEASE_MS 12
#define CU2_CLICK_PRESS_MS 30
#define CU2_CLICK_RELEASE_MS 40
#define CU2_MOUSE_STEP_MS 8

typedef struct {
    uint8_t report_id;
    // 键盘：modifier, keycode；鼠标：buttons, x, y, wheel, pan
    uint8_t modifier;
    uint8_t keycode;
    uint8_t buttons;
    int8_t x, y, wheel, pan;
    uint16_t hold_ms;   // 发送后至少等待多久再发下一步
} cu2_step_t;

// 执行器状态：跨指令保持的鼠标按钮。
typedef struct {
    uint8_t held_buttons;
} cu2_exec_state_t;

// 指令共多少步。
unsigned cu2_step_count(const cu2_cmd_t *cmd);

// 生成第 idx 步（0 <= idx < cu2_step_count）。会根据步骤更新 state->held_buttons。
void cu2_step_at(const cu2_cmd_t *cmd, unsigned idx, cu2_exec_state_t *state, cu2_step_t *out);

// 指令预计耗时（毫秒），用于控制端超时估算。
unsigned cu2_estimated_ms(const cu2_cmd_t *cmd);

#endif
