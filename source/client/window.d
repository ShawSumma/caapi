module client.window;

enum uint Button1 = 1;
enum uint Button2 = 2;
enum uint Button3 = 3;
enum uint Button4 = 4;
enum uint Button5 = 5;

struct WindowSize {
    double width = 0;
    double height = 0;
}

enum KeyAction : ubyte {
    released,
    pressed,
    repeated,
}

enum PointerGrab : ubyte {
    freed,
    held,
}

enum WindowLife : ubyte {
    closed,
    opened,
}

struct KeyEvent {
    const(char)[] name;
    KeyAction action;
}

struct ButtonEvent {
    double x = 0;
    double y = 0;
    uint button;
    KeyAction action;
}

struct WindowEvents {
    void delegate(KeyEvent key) onKey;
    void delegate(ButtonEvent button) onButton;
    void delegate(double dx, double dy) onMotion;
    void delegate(double x, double y) onPointer;
    void delegate(char typed) onText;
}
