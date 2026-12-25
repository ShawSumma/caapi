module client.win32;

version (Windows):

import core.sys.windows.basetsd : LONG_PTR;
import core.sys.windows.winbase : GetModuleHandleA;
import core.sys.windows.windef : HINSTANCE, HWND, LPARAM, LRESULT, POINT, RECT, UINT, WPARAM;
import core.sys.windows.winuser;
import base.maybe : Maybe;
import client.window : Button1, Button2, Button3, Button4, Button5, ButtonEvent, KeyAction, KeyEvent, PointerGrab, WindowEvents, WindowLife, WindowSize;

enum string WINDOW_CLASS = "caapi";
enum uint VIRTUAL_KEY_TO_SCAN_CODE = 0;
enum uint VIRTUAL_KEY_TO_CHARACTER = 2;
enum uint SCAN_CODE_SHIFT = 16;
enum uint SCAN_CODE_MASK = 0xFF;
enum uint WAS_DOWN_BIT = 1 << 30;
enum ushort GENERIC_DESKTOP_PAGE = 1;
enum ushort MOUSE_USAGE = 2;

struct NamedKey {
    uint key;
    string name;
}

immutable NamedKey[22] NAMED_KEYS = [
    NamedKey(VK_SPACE, "space"),
    NamedKey(VK_ESCAPE, "Escape"),
    NamedKey(VK_RETURN, "Return"),
    NamedKey(VK_BACK, "BackSpace"),
    NamedKey(VK_TAB, "Tab"),
    NamedKey(VK_LEFT, "Left"),
    NamedKey(VK_RIGHT, "Right"),
    NamedKey(VK_UP, "Up"),
    NamedKey(VK_DOWN, "Down"),
    NamedKey(VK_DELETE, "Delete"),
    NamedKey(VK_LSHIFT, "Shift_L"),
    NamedKey(VK_F1, "F1"),
    NamedKey(VK_F2, "F2"),
    NamedKey(VK_F3, "F3"),
    NamedKey(VK_F4, "F4"),
    NamedKey(VK_F5, "F5"),
    NamedKey(VK_F6, "F6"),
    NamedKey(VK_F7, "F7"),
    NamedKey(VK_F8, "F8"),
    NamedKey(VK_F9, "F9"),
    NamedKey(VK_F11, "F11"),
    NamedKey(VK_F12, "F12"),
];

struct NamedCharacter {
    char character;
    string name;
}

immutable NamedCharacter[11] NAMED_CHARACTERS = [
    NamedCharacter('[', "bracketleft"),
    NamedCharacter(']', "bracketright"),
    NamedCharacter('-', "minus"),
    NamedCharacter('=', "equal"),
    NamedCharacter('\\', "backslash"),
    NamedCharacter(';', "semicolon"),
    NamedCharacter('\'', "apostrophe"),
    NamedCharacter(',', "comma"),
    NamedCharacter('.', "period"),
    NamedCharacter('/', "slash"),
    NamedCharacter('`', "grave"),
];

immutable string LETTERS_AND_DIGITS = "abcdefghijklmnopqrstuvwxyz0123456789";

Maybe!string nameOfCharacter(char typed) {
    char character = typed;
    if (character >= 'A' && character <= 'Z') {
        character = cast(char)(character - 'A' + 'a');
    }
    size_t plain = 0;
    while (plain < LETTERS_AND_DIGITS.length && LETTERS_AND_DIGITS[plain] != character) {
        plain += 1;
    }
    size_t index = 0;
    while (index < NAMED_CHARACTERS.length && NAMED_CHARACTERS[index].character != character) {
        index += 1;
    }
    if (plain < LETTERS_AND_DIGITS.length) {
        return Maybe!string.of(LETTERS_AND_DIGITS[plain .. plain + 1]);
    } else if (index < NAMED_CHARACTERS.length) {
        return Maybe!string.of(NAMED_CHARACTERS[index].name);
    } else {
        return Maybe!string.init;
    }
}

Maybe!string keyNameOf(uint key) {
    size_t index = 0;
    while (index < NAMED_KEYS.length && NAMED_KEYS[index].key != key) {
        index += 1;
    }
    if (index < NAMED_KEYS.length) {
        return Maybe!string.of(NAMED_KEYS[index].name);
    } else {
        return nameOfCharacter(cast(char) MapVirtualKeyA(key, VIRTUAL_KEY_TO_CHARACTER));
    }
}

uint sidedKey(WPARAM key, LPARAM detail) {
    uint scanCode = (cast(uint) detail >> SCAN_CODE_SHIFT) & SCAN_CODE_MASK;
    if (key == VK_SHIFT && scanCode == MapVirtualKeyA(VK_LSHIFT, VIRTUAL_KEY_TO_SCAN_CODE)) {
        return VK_LSHIFT;
    } else {
        return cast(uint) key;
    }
}

double lowCoordinate(LPARAM packed) {
    return cast(short)(packed & 0xFFFF);
}

double highCoordinate(LPARAM packed) {
    return cast(short)((packed >> 16) & 0xFFFF);
}

struct Win32Window {
    HINSTANCE instance;
    HWND handle;
    WindowEvents events;
    WindowLife life;

    bool open(uint width, uint height) {
        instance = GetModuleHandleA(null);
        WNDCLASSA made;
        made.lpfnWndProc = &windowProcedure;
        made.hInstance = instance;
        made.hCursor = LoadCursorA(null, cast(const(char)*) IDC_ARROW);
        made.lpszClassName = WINDOW_CLASS.ptr;
        RegisterClassA(&made);
        RECT frame = RECT(0, 0, width, height);
        AdjustWindowRect(&frame, WS_OVERLAPPEDWINDOW, 0);
        handle = CreateWindowExA(0, WINDOW_CLASS.ptr, WINDOW_CLASS.ptr, WS_OVERLAPPEDWINDOW, CW_USEDEFAULT, CW_USEDEFAULT, frame.right - frame.left, frame.bottom - frame.top, null, null, instance, null);
        if (handle is null) {
            return false;
        } else {
            SetWindowLongPtrA(handle, GWLP_USERDATA, cast(LONG_PTR) &this);
            RAWINPUTDEVICE mouse = RAWINPUTDEVICE(GENERIC_DESKTOP_PAGE, MOUSE_USAGE, 0, handle);
            RegisterRawInputDevices(&mouse, 1, RAWINPUTDEVICE.sizeof);
            life = WindowLife.opened;
            ShowWindow(handle, SW_SHOW);
            return true;
        }
    }

    bool isOpen() const {
        return life == WindowLife.opened;
    }

    bool isFocused() {
        return GetForegroundWindow() is handle;
    }

    void setTitle(const(char)* title) {
        SetWindowTextA(handle, title);
    }

    WindowSize contentSize() {
        RECT inside;
        GetClientRect(handle, &inside);
        return WindowSize(inside.right, inside.bottom);
    }

    PointerGrab capturePointer() {
        RECT inside;
        GetClientRect(handle, &inside);
        POINT corner = POINT(0, 0);
        ClientToScreen(handle, &corner);
        OffsetRect(&inside, corner.x, corner.y);
        ClipCursor(&inside);
        ShowCursor(0);
        return PointerGrab.held;
    }

    void releasePointer() {
        ClipCursor(null);
        ShowCursor(1);
    }

    void poll(WindowEvents wanted) {
        events = wanted;
        MSG message;
        while (PeekMessageA(&message, null, 0, 0, PM_REMOVE) != 0) {
            TranslateMessage(&message);
            DispatchMessageA(&message);
        }
        events = WindowEvents.init;
    }

    void close() {
        DestroyWindow(handle);
    }

    bool take(UINT kind, WPARAM first, LPARAM second) {
        switch (kind) {
            case WM_CLOSE:
                life = WindowLife.closed;
                return true;
            case WM_KEYDOWN:
                KeyAction action = KeyAction.pressed;
                if ((cast(uint) second & WAS_DOWN_BIT) != 0) {
                    action = KeyAction.repeated;
                }
                passTyped();
                passKey(first, second, action);
                return true;
            case WM_KEYUP:
                passKey(first, second, KeyAction.released);
                return true;
            case WM_LBUTTONDOWN:
                SetCapture(handle);
                events.onButton(ButtonEvent(lowCoordinate(second), highCoordinate(second), Button1, KeyAction.pressed));
                return true;
            case WM_LBUTTONUP:
                ReleaseCapture();
                events.onButton(ButtonEvent(lowCoordinate(second), highCoordinate(second), Button1, KeyAction.released));
                return true;
            case WM_MBUTTONDOWN:
                SetCapture(handle);
                events.onButton(ButtonEvent(lowCoordinate(second), highCoordinate(second), Button2, KeyAction.pressed));
                return true;
            case WM_MBUTTONUP:
                ReleaseCapture();
                events.onButton(ButtonEvent(lowCoordinate(second), highCoordinate(second), Button2, KeyAction.released));
                return true;
            case WM_RBUTTONDOWN:
                SetCapture(handle);
                events.onButton(ButtonEvent(lowCoordinate(second), highCoordinate(second), Button3, KeyAction.pressed));
                return true;
            case WM_RBUTTONUP:
                ReleaseCapture();
                events.onButton(ButtonEvent(lowCoordinate(second), highCoordinate(second), Button3, KeyAction.released));
                return true;
            case WM_MOUSEWHEEL:
                passWheel(first, second);
                return true;
            case WM_MOUSEMOVE:
                events.onPointer(lowCoordinate(second), highCoordinate(second));
                return true;
            case WM_INPUT:
                passRawMotion(cast(HRAWINPUT) second);
                return false;
            default:
                return false;
        }
    }

    void passTyped() {
        MSG typed;
        while (PeekMessageA(&typed, handle, WM_CHAR, WM_CHAR, PM_REMOVE) != 0) {
            if (typed.wParam < char.max) {
                events.onText(cast(char) typed.wParam);
            }
        }
    }

    void passKey(WPARAM first, LPARAM second, KeyAction action) {
        Maybe!string name = keyNameOf(sidedKey(first, second));
        if (name.exists) {
            events.onKey(KeyEvent(name.value, action));
        }
    }

    void passWheel(WPARAM first, LPARAM second) {
        POINT at = POINT(cast(int) lowCoordinate(second), cast(int) highCoordinate(second));
        ScreenToClient(handle, &at);
        uint button = Button4;
        if (highCoordinate(cast(LPARAM) first) < 0) {
            button = Button5;
        }
        events.onButton(ButtonEvent(at.x, at.y, button, KeyAction.pressed));
        events.onButton(ButtonEvent(at.x, at.y, button, KeyAction.released));
    }

    void passRawMotion(HRAWINPUT source) {
        RAWINPUT raw;
        UINT size = RAWINPUT.sizeof;
        UINT got = GetRawInputData(source, RID_INPUT, &raw, &size, RAWINPUTHEADER.sizeof);
        if (got != UINT.max && raw.header.dwType == RIM_TYPEMOUSE && (raw.data.mouse.usFlags & MOUSE_MOVE_ABSOLUTE) == 0) {
            events.onMotion(raw.data.mouse.lLastX, raw.data.mouse.lLastY);
        }
    }
}

extern (Windows) LRESULT windowProcedure(HWND handle, UINT kind, WPARAM first, LPARAM second) nothrow {
    Win32Window* window = cast(Win32Window*) GetWindowLongPtrA(handle, GWLP_USERDATA);
    bool handled = false;
    if (window !is null && window.events.onKey !is null) {
        handled = (cast(bool delegate(UINT, WPARAM, LPARAM) nothrow) &window.take)(kind, first, second);
    } else if (window !is null && kind == WM_CLOSE) {
        window.life = WindowLife.closed;
        handled = true;
    }
    if (handled) {
        return 0;
    } else {
        return DefWindowProcA(handle, kind, first, second);
    }
}
