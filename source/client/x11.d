module client.x11;

version (linux):

import base.bits : Bits;
import base.maybe : Maybe;
import bindings.platform : Atom, BUTTON_PRESS_EVENTS, BUTTON_RELEASE_EVENTS, ButtonPress, ButtonRelease, ClientMessage, ConfigureNotify, CurrentTime, Cursor, Display, FOCUS_EVENTS, False, FocusOut, GenericEvent, GrabModeAsync, GrabSuccess, KEY_PRESS_EVENTS, KEY_RELEASE_EVENTS, KeyPress, KeyRelease, KeySym, MotionNotify, POINTER_MOTION_EVENTS, Pixmap, STRUCTURE_EVENTS, Success, True, UnmapNotify, Window, XBlackPixel, XCloseDisplay, XColor, XCreateBitmapFromData, XCreatePixmapCursor, XCreateSimpleWindow, XDefaultScreen, XDestroyWindow, XDisplayHeight, XDisplayWidth, XEvent, XFlush, XFreeCursor, XFreeEventData, XFreePixmap, XGenericEventCookie, XGetEventData, XGrabPointer, XIAllMasterDevices, XIDeviceInfo, XIEventMask, XIFreeDeviceInfo, XIModeAbsolute, XIQueryDevice, XIQueryVersion, XIRawEvent, XISelectEvents, XIValuatorClass, XIValuatorClassInfo, XI_DeviceChanged, XI_RawMotion, XInternAtom, XKeysymToString, XLookupKeysym, XLookupString, XMapWindow, XNextEvent, XOpenDisplay, XPending, XQueryExtension, XRootWindow, XSelectInput, XSetWMProtocols, XStoreName, XUngrabPointer, XWarpPointer, XkbSetDetectableAutoRepeat;
import client.arguments : sliceOf;
import client.window : ButtonEvent, KeyAction, KeyEvent, PointerGrab, WindowEvents, WindowLife, WindowSize;

enum string DELETE_WINDOW_ATOM = "WM_DELETE_WINDOW";
enum string XINPUT_EXTENSION = "XInputExtension";
enum uint KEYCODE_COUNT = 256;
enum size_t TYPED_CAPACITY = 8;
enum uint CURSOR_BITMAP_SIZE = 8;
enum long INPUT_EVENT_MASK = KEY_PRESS_EVENTS | KEY_RELEASE_EVENTS | BUTTON_PRESS_EVENTS | BUTTON_RELEASE_EVENTS | POINTER_MOTION_EVENTS | STRUCTURE_EVENTS | FOCUS_EVENTS;
enum uint POINTER_GRAB_MASK = BUTTON_PRESS_EVENTS | BUTTON_RELEASE_EVENTS | POINTER_MOTION_EVENTS;
enum int XI_REQUIRED_MAJOR = 2;
enum int XI_REQUIRED_MINOR = 1;
enum size_t XI_MASK_BYTES = (XI_RawMotion >> 3) + 1;
enum uint POINTER_AXES = 2;
enum uint BITS_PER_BYTE = 8;

enum AxisMode : ubyte {
    relative,
    absolute,
}

enum Focus : ubyte {
    kept,
    lost,
}

struct PointerAxis {
    double countsPerValue = 1;
    Maybe!double last;
    AxisMode mode;

    double delta(double value) {
        if (mode == AxisMode.absolute) {
            Maybe!double previous = last;
            last = Maybe!double.of(value);
            if (previous.exists) {
                return (value - previous.value) * countsPerValue;
            } else {
                return 0;
            }
        } else {
            return value * countsPerValue;
        }
    }
}

struct RawPointer {
    PointerAxis[POINTER_AXES] axes;
    int opcode;
    Maybe!int deviceId;
}

bool isXInputVersionSufficient(int major, int minor) {
    return major > XI_REQUIRED_MAJOR || (major == XI_REQUIRED_MAJOR && minor >= XI_REQUIRED_MINOR);
}

void setEventBit(ubyte[] mask, int event) {
    mask[event / BITS_PER_BYTE] |= cast(ubyte)(1 << (event % BITS_PER_BYTE));
}

bool isEventBitSet(const(ubyte)* mask, int event) {
    return (mask[event / BITS_PER_BYTE] & (1 << (event % BITS_PER_BYTE))) != 0;
}

const(char)[] keysymName(KeySym symbol) {
    const(char)* text = XKeysymToString(symbol);
    if (text is null) {
        return null;
    } else {
        return sliceOf(text);
    }
}

struct X11Window {
    Display* display;
    Window handle;
    Cursor invisibleCursor;
    Atom deleteAtom;
    RawPointer pointer;
    WindowSize size;
    int screen;
    Bits keysDown;
    WindowLife life;
    Focus focus;

    bool open(uint width, uint height) {
        display = XOpenDisplay(null);
        if (display is null) {
            return false;
        } else {
            screen = XDefaultScreen(display);
            size = WindowSize(width, height);
            handle = XCreateSimpleWindow(display, XRootWindow(display, screen), 0, 0, width, height, 0, XBlackPixel(display, screen), XBlackPixel(display, screen));
            XSelectInput(display, handle, INPUT_EVENT_MASK);
            deleteAtom = XInternAtom(display, DELETE_WINDOW_ATOM, False);
            XSetWMProtocols(display, handle, &deleteAtom, 1);
            XkbSetDetectableAutoRepeat(display, True, null);
            char[CURSOR_BITMAP_SIZE] blank = 0;
            Pixmap bitmap = XCreateBitmapFromData(display, handle, blank.ptr, CURSOR_BITMAP_SIZE, CURSOR_BITMAP_SIZE);
            XColor black;
            invisibleCursor = XCreatePixmapCursor(display, bitmap, bitmap, &black, &black, 0, 0);
            XFreePixmap(display, bitmap);
            keysDown.cover(KEYCODE_COUNT);
            bool selected = selectRawPointer();
            if (selected) {
                XMapWindow(display, handle);
                XFlush(display);
                life = WindowLife.opened;
            } else {
                close();
            }
            return selected;
        }
    }

    bool selectRawPointer() {
        int firstEvent;
        int firstError;
        int found = XQueryExtension(display, XINPUT_EXTENSION, &pointer.opcode, &firstEvent, &firstError);
        if (found == 0) {
            return false;
        } else {
            int major = XI_REQUIRED_MAJOR;
            int minor = XI_REQUIRED_MINOR;
            int versionStatus = XIQueryVersion(display, &major, &minor);
            if (versionStatus != Success || !isXInputVersionSufficient(major, minor)) {
                return false;
            } else {
                ubyte[XI_MASK_BYTES] mask = 0;
                setEventBit(mask[], XI_RawMotion);
                setEventBit(mask[], XI_DeviceChanged);
                XIEventMask eventMask = XIEventMask(XIAllMasterDevices, cast(int) mask.length, mask.ptr);
                XISelectEvents(display, XRootWindow(display, screen), &eventMask, 1);
                return true;
            }
        }
    }

    bool isOpen() const {
        return life == WindowLife.opened;
    }

    bool isFocused() const {
        return focus == Focus.kept;
    }

    void setTitle(const(char)* title) {
        XStoreName(display, handle, title);
    }

    WindowSize contentSize() const {
        return size;
    }

    PointerGrab capturePointer() {
        int grabbed = XGrabPointer(display, handle, True, POINTER_GRAB_MASK, GrabModeAsync, GrabModeAsync, handle, invisibleCursor, CurrentTime);
        if (grabbed == GrabSuccess) {
            return PointerGrab.held;
        } else {
            return PointerGrab.freed;
        }
    }

    void releasePointer() {
        XUngrabPointer(display, CurrentTime);
        if (isFocused()) {
            XWarpPointer(display, 0, handle, 0, 0, 0, 0, cast(int)(size.width / 2), cast(int)(size.height / 2));
        }
    }

    void poll(WindowEvents events) {
        focus = Focus.kept;
        int pending = XPending(display);
        while (pending > 0) {
            XEvent event;
            XNextEvent(display, &event);
            handleEvent(&event, events);
            pending = XPending(display);
        }
    }

    void close() {
        XFreeCursor(display, invisibleCursor);
        XDestroyWindow(display, handle);
        XCloseDisplay(display);
        keysDown.release();
    }

    void handleEvent(XEvent* event, WindowEvents events) {
        if (event.type == KeyPress) {
            passPress(event, events);
        } else if (event.type == KeyRelease) {
            keysDown.clear(event.xkey.keycode % KEYCODE_COUNT);
            events.onKey(KeyEvent(keysymName(XLookupKeysym(&event.xkey, 0)), KeyAction.released));
        } else if (event.type == GenericEvent) {
            handleGenericEvent(&event.xcookie, events);
        } else if (event.type == ButtonPress) {
            events.onButton(ButtonEvent(event.xbutton.x, event.xbutton.y, event.xbutton.button, KeyAction.pressed));
        } else if (event.type == ButtonRelease) {
            events.onButton(ButtonEvent(event.xbutton.x, event.xbutton.y, event.xbutton.button, KeyAction.released));
        } else if (event.type == MotionNotify) {
            events.onPointer(event.xmotion.x, event.xmotion.y);
        } else if (event.type == ConfigureNotify) {
            size = WindowSize(event.xconfigure.width, event.xconfigure.height);
        } else if (event.type == FocusOut) {
            focus = Focus.lost;
            keysDown.clearAll();
        } else if (event.type == UnmapNotify) {
            focus = Focus.lost;
        } else if (event.type == ClientMessage && cast(Atom) event.xclient.data.l[0] == deleteAtom) {
            life = WindowLife.closed;
        }
    }

    void passPress(XEvent* event, WindowEvents events) {
        uint keycode = event.xkey.keycode % KEYCODE_COUNT;
        KeyAction action = KeyAction.pressed;
        if (keysDown.has(keycode)) {
            action = KeyAction.repeated;
        }
        char[TYPED_CAPACITY] typed = 0;
        if (XLookupString(&event.xkey, typed.ptr, cast(int) typed.length, null, null) == 1) {
            events.onText(typed[0]);
        }
        events.onKey(KeyEvent(keysymName(XLookupKeysym(&event.xkey, 0)), action));
        keysDown.set(keycode);
    }

    void handleGenericEvent(XGenericEventCookie* cookie, WindowEvents events) {
        if (cookie.extension == pointer.opcode) {
            int loaded = XGetEventData(display, cookie);
            if (loaded != 0) {
                if (cookie.evtype == XI_RawMotion) {
                    passRawMotion(cast(const(XIRawEvent)*) cookie.data, events);
                } else if (cookie.evtype == XI_DeviceChanged) {
                    pointer.deviceId = Maybe!int.init;
                }
                XFreeEventData(display, cookie);
            }
        }
    }

    void passRawMotion(const(XIRawEvent)* raw, WindowEvents events) {
        if (pointer.deviceId != Maybe!int.of(raw.sourceid)) {
            loadPointerAxes(raw.sourceid);
        }
        double[POINTER_AXES] delta = [0, 0];
        int valueIndex = 0;
        foreach (valuator; 0 .. raw.valuators.mask_len * BITS_PER_BYTE) {
            if (isEventBitSet(raw.valuators.mask, valuator)) {
                if (valuator < POINTER_AXES) {
                    delta[valuator] = pointer.axes[valuator].delta(raw.raw_values[valueIndex]);
                }
                valueIndex += 1;
            }
        }
        events.onMotion(delta[0], delta[1]);
    }

    void loadPointerAxes(int deviceId) {
        pointer.axes = PointerAxis.init;
        pointer.deviceId = Maybe!int.of(deviceId);
        double[POINTER_AXES] screenExtent = [XDisplayWidth(display, screen), XDisplayHeight(display, screen)];
        int count = 0;
        XIDeviceInfo* devices = XIQueryDevice(display, deviceId, &count);
        if (devices !is null) {
            foreach (device; devices[0 .. count]) {
                foreach (info; device.classes[0 .. device.num_classes]) {
                    if (info.type == XIValuatorClass) {
                        XIValuatorClassInfo* valuator = cast(XIValuatorClassInfo*) info;
                        if (valuator.number >= 0 && valuator.number < POINTER_AXES && valuator.mode == XIModeAbsolute && valuator.max > valuator.min) {
                            pointer.axes[valuator.number].mode = AxisMode.absolute;
                            pointer.axes[valuator.number].countsPerValue = screenExtent[valuator.number] / (valuator.max - valuator.min);
                        }
                    }
                }
            }
            XIFreeDeviceInfo(devices);
        }
    }
}
