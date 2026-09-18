// 键名表。必须与 Sources/CU2Protocol/KeyName.swift 及 docs/cu2-protocol.md §3.1 一致。
#include "cu2_protocol.h"
#include <ctype.h>
#include <string.h>

typedef struct { const char *name; uint8_t code; } key_entry_t;

// HID Usage Table, Keyboard/Keypad Page (0x07)
static const key_entry_t KEYS[] = {
    {"ENTER", 0x28}, {"ESC", 0x29}, {"BACKSPACE", 0x2A}, {"TAB", 0x2B}, {"SPACE", 0x2C},
    {"MINUS", 0x2D}, {"EQUAL", 0x2E}, {"LBRACKET", 0x2F}, {"RBRACKET", 0x30}, {"BACKSLASH", 0x31},
    {"SEMICOLON", 0x33}, {"QUOTE", 0x34}, {"GRAVE", 0x35}, {"COMMA", 0x36}, {"PERIOD", 0x37}, {"SLASH", 0x38},
    {"CAPSLOCK", 0x39},
    {"F1", 0x3A}, {"F2", 0x3B}, {"F3", 0x3C}, {"F4", 0x3D}, {"F5", 0x3E}, {"F6", 0x3F},
    {"F7", 0x40}, {"F8", 0x41}, {"F9", 0x42}, {"F10", 0x43}, {"F11", 0x44}, {"F12", 0x45},
    {"INSERT", 0x49}, {"HOME", 0x4A}, {"PAGEUP", 0x4B}, {"DELETE", 0x4C}, {"END", 0x4D}, {"PAGEDOWN", 0x4E},
    {"RIGHT", 0x4F}, {"LEFT", 0x50}, {"DOWN", 0x51}, {"UP", 0x52},
};

static bool ieq(const char *a, const char *b) {
    while (*a && *b) {
        if (toupper((unsigned char)*a) != toupper((unsigned char)*b)) return false;
        a++; b++;
    }
    return *a == '\0' && *b == '\0';
}

bool cu2_lookup_key(const char *name, uint8_t *keycode) {
    if (!name || !*name) return false;
    size_t n = strlen(name);
    if (n == 1) {
        unsigned char c = (unsigned char)toupper((unsigned char)name[0]);
        if (c >= 'A' && c <= 'Z') { *keycode = (uint8_t)(0x04 + (c - 'A')); return true; }
        if (c >= '1' && c <= '9') { *keycode = (uint8_t)(0x1E + (c - '1')); return true; }
        if (c == '0') { *keycode = 0x27; return true; }
        return false;
    }
    for (size_t i = 0; i < sizeof(KEYS) / sizeof(KEYS[0]); i++) {
        if (ieq(name, KEYS[i].name)) { *keycode = KEYS[i].code; return true; }
    }
    return false;
}

bool cu2_lookup_modifier(const char *name, uint8_t *mask) {
    static const key_entry_t MODS[] = {
        {"CTRL", 0x01}, {"SHIFT", 0x02}, {"ALT", 0x04}, {"GUI", 0x08},
        {"RCTRL", 0x10}, {"RSHIFT", 0x20}, {"RALT", 0x40}, {"RGUI", 0x80},
    };
    if (!name) return false;
    for (size_t i = 0; i < sizeof(MODS) / sizeof(MODS[0]); i++) {
        if (ieq(name, MODS[i].name)) { *mask = MODS[i].code; return true; }
    }
    return false;
}

bool cu2_lookup_button(const char *name, uint8_t *mask) {
    if (!name) return false;
    if (ieq(name, "left")) { *mask = CU2_BTN_LEFT; return true; }
    if (ieq(name, "right")) { *mask = CU2_BTN_RIGHT; return true; }
    if (ieq(name, "middle")) { *mask = CU2_BTN_MIDDLE; return true; }
    return false;
}
