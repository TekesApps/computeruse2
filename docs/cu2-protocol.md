# CU2 串口指令协议 v1

更新日期：2026-09-18。本文是 Mac 控制端（`Sources/CU2Protocol`）与 RP2040 固件（`firmware/cu2-rp2040/cu2_protocol.c`）共同遵循的协议，两端实现改动时必须同步更新本文。

## 1. USB 设备身份

固件把板子枚举为一个 USB 复合设备（Full Speed）：

| 接口 | 用途 |
|---|---|
| CDC ACM（2 个接口：通信 + 数据） | 指令/回执串口，macOS 下出现为 `/dev/cu.usbmodem*` |
| HID（1 个接口，2 个 Report ID） | Report ID 1 = 键盘（8 字节，Boot 兼容布局），Report ID 2 = 鼠标（相对位移）；`bCountryCode` = 33（US），避免 macOS 弹键盘设置助理 |

| 字段 | 值 | 说明 |
|---|---|---|
| idVendor | `0xCAFE` | TinyUSB 原型测试 VID，未注册 |
| idProduct | `0x4005` | TinyUSB 约定：`0x4000 \| CDC(0x01) \| HID(0x04)` |
| Manufacturer | `CU2` | |
| Product | `CU2 RP2040-Zero HID Bridge` | |
| Serial | RP2040 Flash 唯一 ID（16 位十六进制） | 控制端用它做稳定身份，同时接多块板时用 `--device` 指定 |

控制端只连接 VID/PID/Manufacturer 均匹配的串口，并且必须先 `ping` 收到 `proto:1` 回执后才允许发送动作。

> 注：`0xCAFE:0x4005` 是 TinyUSB 未注册的开发/原型 VID/PID；若用于商业量产或对外分发硬件，请自行申请并更换为已注册的 VID/PID（详见 [THIRD_PARTY_LICENSES.md](../THIRD_PARTY_LICENSES.md)）。

## 2. 帧格式

- 双向均为 **换行分隔（`\n`）的 UTF-8 JSON 对象**，一行一条消息。`\r` 忽略。
- 每行最长 **1024 字节**（含换行）。超长行整行丢弃，固件回 `error line_too_long`（`id` 为 `null`），并丢弃直到下一个换行。
- 固件对每条指令按顺序回 `accepted`，随后回 `completed` 或 `error`。解析阶段就失败的指令只回一条 `error`。
- 固件可主动发送 `event` 消息（无 `id`），控制端必须容忍并忽略未知事件。
- 未知字段两端都忽略。

## 3. 指令（Mac → 板）

公共字段：`v`（整数，必须为 1）、`id`（字符串，1–32 个可打印 ASCII 字符，不含 `"` 和 `\`）、`op`（字符串）。

| op | 参数 | 动作 | 限制 |
|---|---|---|---|
| `ping` | 无 | 不产生 HID 报告 | |
| `key` | `key`（键名），可选 `modifiers`（修饰键名数组） | 按下修饰键+键，再全部释放 | |
| `hotkey` | 同 `key`，`modifiers` 必填且非空 | 同上 | |
| `type` | `keys`：`[[modifier, keycode], ...]` | 逐个按下/释放 | 1–64 项；`modifier` 0–255，`keycode` 1–231 |
| `mouse_move` | `dx`、`dy`，可选 `step` | 相对位移，拆成每报告 ≤`step` 单位 | 各 −4096…4096；`step` 1–127，默认 4（实测 macOS 指针加速在 ≤4 时接近 1:1，127 会触发最大加速） |
| `mouse_click` | `button`，可选 `count` | 按下/释放 `count` 次 | `count` 1–3，默认 1 |
| `mouse_down` | `button` | 按住，直到 `mouse_up`/`release_all` | |
| `mouse_up` | `button` | 释放 | |
| `mouse_scroll` | 可选 `dy`、`dx` | 滚轮（`dy` 正=向上），拆成 ±127 报告 | 各 −1024…1024，至少一个非零 |
| `release_all` | 无 | 发送键盘全零和鼠标无按钮报告，清空队列中的后续指令 | |

`type` 使用 HID 用量 ID，由控制端从文本编码（`HIDKeyboard.KeyboardReport` 的 US 布局映射）。换行不属于 `type`，控制端应拆成 `key ENTER`。

### 3.1 键名

修饰键：`CTRL` `SHIFT` `ALT` `GUI` `RCTRL` `RSHIFT` `RALT` `RGUI`。`GUI` 即 Mac 的 Command，`ALT` 即 Option。

键名（大小写不敏感）：

- 字母 `A`–`Z`，数字 `0`–`9`，功能键 `F1`–`F12`
- `ENTER` `ESC` `TAB` `SPACE` `BACKSPACE` `DELETE` `INSERT` `CAPSLOCK`
- `UP` `DOWN` `LEFT` `RIGHT` `HOME` `END` `PAGEUP` `PAGEDOWN`
- `MINUS` `EQUAL` `LBRACKET` `RBRACKET` `BACKSLASH` `SEMICOLON` `QUOTE` `GRAVE` `COMMA` `PERIOD` `SLASH`

鼠标按钮：`left` `right` `middle`。

## 4. 回执与事件（板 → Mac）

```json
{"v":1,"id":"7","status":"accepted"}
{"v":1,"id":"7","status":"completed"}
{"v":1,"id":"1","status":"completed","proto":1,"fw":"0.2.0","board":"waveshare_rp2040_zero","serial":"E6614C311B4A7A2B"}
{"v":1,"id":"9","status":"error","code":"bad_arg","message":"unknown key name"}
{"v":1,"event":"ready","proto":1,"fw":"0.2.0"}
```

| status | 含义 |
|---|---|
| `accepted` | 已校验并入队 |
| `completed` | 该指令的全部 HID 报告（含最后的释放报告）已交给 USB 端点且端点已确认发送完成。**不表示 App 已收到或已执行**，上层需截图确认。 |
| `error` | 未执行或被中止；`code` 见下表 |

错误码：

| code | 说明 |
|---|---|
| `bad_json` | 不是合法 JSON 对象 |
| `bad_version` | `v` 缺失或不为 1 |
| `missing_id` | `id` 缺失、为空或超长/含非法字符 |
| `duplicate_id` | 本次 CDC 连接内最近 32 条指令已使用该 `id`（不重复执行） |
| `unknown_op` | `op` 未知 |
| `bad_arg` | 参数缺失、越界或键名未知 |
| `line_too_long` | 行超过 1024 字节 |
| `busy` | 队列已满（深度 8） |
| `not_ready` | USB 未挂载或处于挂起状态 |
| `cancelled` | 指令在执行前/中被 `release_all`、CDC 断开或 USB 挂起清除 |

事件：`ready`（CDC DTR 置位、即控制端打开串口时发出；此时固件已清空队列、释放全部按键、清空重复 ID 记录）。

## 5. 执行语义

- 一次只执行一条指令；指令内报告顺序固定，指令间不会交错。
- 键盘：按下报告保持 ≥ 20 ms 后发送释放报告；`type` 中每个字符按下 12 ms、释放 12 ms。
- 鼠标点击：按下 30 ms、释放 40 ms。
- 每个报告等待 HID 端点空闲（`tud_hid_ready`）后再发送。
- 固件不持久化任何状态；重启、重新枚举、CDC 重新打开后不会重放旧指令。重复 ID 记录仅在单次 CDC 连接内有效。
- CDC DTR 撤销（控制端关闭串口/退出/崩溃）、USB 挂起、USB 卸载：立即清空队列，发送键盘/鼠标释放报告（若 USB 仍可用），队列中指令回 `error cancelled`（若 CDC 仍可写）。
- 上电后默认空闲，不自动发送任何报告。

## 6. 控制端超时策略

- `accepted` 超时 1 s，`completed` 超时 = 1 s + 指令预计耗时 × 2。
- 超时后**不重试**点击、Enter 等有副作用的指令；控制端应报告"结果不明确"，由上层截图判断。
- 重连后不重放未确认指令。
