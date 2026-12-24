module app.session;

import core.atomic : atomicLoad, atomicStore;
import core.stdc.stdio : FILE, SEEK_END, SEEK_SET, fclose, fopen, fprintf, fread, fscanf, fseek, ftell, fwrite, remove, snprintf, stderr;
import app.capture : CaptureWriter, captureHeaderOf;
import app.drive : DriveEventKind, DriveHost, DriveInput, DriveKey, LEFT_BUTTON;
import app.linked : LINKAGE;
import app.main : Arguments, WorldChoice;
import base.array : Array;
import base.clock : FrameClock, MILLISECONDS_PER_SECOND, nowSeconds;
import base.bits : Bits;
import base.maybe : Maybe, MaybeIndex;
import base.names : textFor;
import base.numbers : lowerOf;
import base.readiness : Readiness;
import base.units : Time;
import client.arguments : ExitStatus, REPORT_UNOPENED, StartupError, closeReport, exitStatus, openReport, sliceOf;
import client.frames : RenderTimes;
import client.graphics.core : SurfaceSource;
import client.graphics.renderer : CaptureMark, FrameTimes, Renderer;
import client.growing : growthProblem;
import client.structures : StructureProblem;
import client.images : RGBA_BYTES, copyAsRgba;
import client.png : writePng;
import client.spare : spendSpare;
import client.system : dataPathOf, handleStopSignals, makeParentDirectories, visitFiles;
import client.tasks : usableWorkers;
import client.world : DISPLAY_FRAME_MILLISECONDS;
import common.settings : CHUNK_DIMENSION;
import contract.flags : Flags;
import plugins.game.bindings : Rules;
import plugins.game.clicks : HudClick, clickHud, hudClickOf, pointHud;
import plugins.game.config : ClientConfig;
import plugins.game.game : Game, MOST_STEP_SECONDS;
import plugins.game.hud : Hud;
import plugins.game.input : BUTTON_NAME_CAPACITY, Controls, Request, buttonName, typeText;
import plugins.game.keys : FrameInput, KeyStroke, frameInputOf;
import plugins.game.markers : buildMarkers;
import plugins.game.menuscreen : settingOf, settingValueOf;
import plugins.game.notes : NoteKind;
import plugins.game.restart : pickOf, worldIndexNamed, worldgenOf;
import plugins.game.save : SaveHeader, entryOf;
import plugins.game.session : SaveStore, Saved, SessionHooks, WorldFlow, tellSnapshot;
import plugins.game.title : FrameMeter, MouseCapture, STATUS_CAPACITY, statusLine;
import plugins.game.ui : Screen, UiAction, UiKind;
import plugins.game.worldmenu : MenuStage, PickKind, SaveEntry, SaveName, SaveState, WorldPick;

enum uint WINDOW_WIDTH = 1280;
enum uint WINDOW_HEIGHT = 720;
enum double DISPLAY_FRAME_EASING = 1.05;
enum size_t PATH_CAPACITY = 4096;
enum string SAVE_DIRECTORY = "saves";
enum string SAVE_SUFFIX = ".save";
enum string PICTURE_DIRECTORY = "screenshots";

version (OSX) {
    version = OwnWindow;
} else version (Windows) {
    version = OwnWindow;
}

version (OwnWindow) {
    import client.window : Button1, Button3, Button4, Button5, ButtonEvent, KeyAction, KeyEvent, WindowEvents, WindowSize;

    enum string WINDOW_REQUIREMENT = "Could not open a window.";
}

version (Windows) {
    import core.sys.windows.psapi : GetProcessMemoryInfo, PROCESS_MEMORY_COUNTERS;
    import core.sys.windows.winbase : GetCurrentProcess;
    import client.win32 : NativeWindow = Win32Window;

    enum string NULL_DEVICE = "NUL";

    PROCESS_MEMORY_COUNTERS memoryCounters() {
        PROCESS_MEMORY_COUNTERS counters;
        GetProcessMemoryInfo(GetCurrentProcess(), &counters, PROCESS_MEMORY_COUNTERS.sizeof);
        return counters;
    }

    size_t residentBytes() {
        return memoryCounters().WorkingSetSize;
    }

    size_t peakResidentBytes() {
        return memoryCounters().PeakWorkingSetSize;
    }

    HeapBytes heapBytes() {
        return HeapBytes(memoryCounters().PagefileUsage, 0);
    }
} else version (OSX) {
    import client.cocoa : NativeWindow = CocoaWindow;

    enum string NULL_DEVICE = "/dev/null";

    enum int MACH_TASK_BASIC_INFO = 20;

    struct MachTaskBasicInfo {
        ulong virtualSize;
        ulong residentSize;
        ulong residentSizeMax;
        int[2] userTime;
        int[2] systemTime;
        int policy;
        int suspendCount;
    }

    extern (C) nothrow @nogc {
        extern __gshared uint mach_task_self_;
        int task_info(uint task, int flavor, int* info, uint* count);
    }

    MachTaskBasicInfo taskInfo() {
        MachTaskBasicInfo info;
        uint count = MachTaskBasicInfo.sizeof / int.sizeof;
        task_info(mach_task_self_, MACH_TASK_BASIC_INFO, cast(int*) &info, &count);
        return info;
    }

    size_t residentBytes() {
        return cast(size_t) taskInfo().residentSize;
    }

    size_t peakResidentBytes() {
        return cast(size_t) taskInfo().residentSizeMax;
    }

    struct MallocStatistics {
        uint blocksInUse;
        size_t sizeInUse;
        size_t maxSizeInUse;
        size_t sizeAllocated;
    }

    extern (C) void malloc_zone_statistics(void* zone, MallocStatistics* statistics) nothrow @nogc;

    HeapBytes heapBytes() {
        MallocStatistics statistics;
        malloc_zone_statistics(null, &statistics);
        return HeapBytes(statistics.sizeInUse, statistics.sizeAllocated - statistics.sizeInUse);
    }
} else {
    import core.sys.posix.sys.resource : RUSAGE_SELF, getrusage, rusage;
    import base.pages : pageSize;

    enum string NULL_DEVICE = "/dev/null";
    import bindings.platform : Atom, BUTTON_PRESS_EVENTS, BUTTON_RELEASE_EVENTS, Button1, Button3, Button4, Button5, ButtonPress, ButtonRelease, ClientMessage, CurrentTime, Cursor, Display, FOCUS_EVENTS, False, FocusOut, GenericEvent, GrabModeAsync, GrabSuccess, KEY_PRESS_EVENTS, KEY_RELEASE_EVENTS, KeyPress, KeyRelease, KeySym, MotionNotify, POINTER_MOTION_EVENTS, Pixmap, STRUCTURE_EVENTS, Success, True, UnmapNotify, Window, XBlackPixel, XCloseDisplay, XColor, XCreateBitmapFromData, XCreatePixmapCursor, XCreateSimpleWindow, XDefaultScreen, XDestroyWindow, XDisplayHeight, XDisplayWidth, XEvent, XFlush, XFreeCursor, XFreeEventData, XFreePixmap, XGenericEventCookie, XGetEventData, XGrabPointer, XIAllMasterDevices, XIDeviceInfo, XIEventMask, XIFreeDeviceInfo, XIModeAbsolute, XIQueryDevice, XIQueryVersion, XIRawEvent, XISelectEvents, XIValuatorClass, XIValuatorClassInfo, XI_DeviceChanged, XI_RawMotion, XInternAtom, XKeysymToString, XLookupKeysym, XLookupString, XMapWindow, XNextEvent, XOpenDisplay, XPending, XQueryExtension, XRootWindow, XSelectInput, XSetWMProtocols, XStoreName, XUngrabPointer, XWarpPointer, XkbSetDetectableAutoRepeat, mallinfo2;

    enum string WINDOW_REQUIREMENT = "Could not open a window. Caapi needs an X11 display with XInput 2.1 or newer.";
    enum string STATM_PATH = "/proc/self/statm";
    enum string DELETE_WINDOW_ATOM = "WM_DELETE_WINDOW";
    enum string XINPUT_EXTENSION = "XInputExtension";
    enum size_t BYTES_PER_KILOBYTE = 1024;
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

    size_t residentBytes() {
        FILE* statm = fopen(STATM_PATH, "r");
        size_t total = 0;
        size_t resident = 0;
        if (statm !is null) {
            fscanf(statm, "%zu %zu", &total, &resident);
            fclose(statm);
        }
        return resident * pageSize();
    }

    size_t peakResidentBytes() {
        rusage usage;
        getrusage(RUSAGE_SELF, &usage);
        return cast(size_t) usage.ru_maxrss * BYTES_PER_KILOBYTE;
    }

    HeapBytes heapBytes() {
        auto info = mallinfo2();
        return HeapBytes(info.uordblks + info.hblkhd, info.fordblks);
    }
}

struct HeapBytes {
    size_t used;
    size_t held;
}

enum SessionMark : ubyte {
    driven,
    stopped,
    titleStale,
    capturing,
    pictureAsked,
}

enum PointerGrab : ubyte {
    freed,
    held,
}

enum Interruption : ubyte {
    none,
    asked,
}

shared Interruption interruption;

extern (C) void askToStop(int signal) nothrow @nogc {
    atomicStore(interruption, Interruption.asked);
}

void stopOnSignals() {
    handleStopSignals(&askToStop);
}

bool isInterrupted() {
    return atomicLoad(interruption) == Interruption.asked;
}

immutable string[DriveKey.max + 1] DRIVE_KEYS = [
    DriveKey.w: "w",
    DriveKey.a: "a",
    DriveKey.s: "s",
    DriveKey.d: "d",
    DriveKey.space: "space",
    DriveKey.shift: "Shift_L",
    DriveKey.v: "v",
    DriveKey.n: "n",
    DriveKey.left: "Left",
    DriveKey.right: "Right",
    DriveKey.up: "Up",
    DriveKey.down: "Down",
    DriveKey.bracketLeft: "bracketleft",
    DriveKey.bracketRight: "bracketright",
    DriveKey.escape: "Escape",
    DriveKey.digit1: "1",
    DriveKey.digit2: "2",
    DriveKey.digit3: "3",
    DriveKey.digit4: "4",
    DriveKey.digit5: "5",
    DriveKey.digit6: "6",
    DriveKey.digit7: "7",
    DriveKey.digit8: "8",
    DriveKey.digit9: "9",
];

uint driveButton(uint button) {
    if (button == LEFT_BUTTON) {
        return Button1;
    } else {
        return Button3;
    }
}

void savePathOf(SaveName name, ref char[PATH_CAPACITY] path) {
    char[PATH_CAPACITY] directory = 0;
    dataPathOf(SAVE_DIRECTORY.ptr, directory[]);
    snprintf(path.ptr, path.length, "%s/%.*s%s", directory.ptr, cast(int) name.length, name.text.ptr, SAVE_SUFFIX.ptr);
}

void currentPathOf(ref const Session own, SaveName name, ref char[PATH_CAPACITY] path) {
    if (own.chosenSave !is null && name == SaveName.of(sliceOf(own.chosenSave))) {
        snprintf(path.ptr, path.length, "%s", own.chosenSave);
    } else {
        savePathOf(name, path);
    }
}

void savedNames(void* host, ref Array!SaveName names) {
    void add(const(char)[] file) {
        if (file.length > SAVE_SUFFIX.length && file[$ - SAVE_SUFFIX.length .. $] == SAVE_SUFFIX) {
            names.append(SaveName.of(file[0 .. $ - SAVE_SUFFIX.length]));
        }
    }
    char[PATH_CAPACITY] directory = 0;
    dataPathOf(SAVE_DIRECTORY.ptr, directory[]);
    visitFiles(directory.ptr, &add);
}

size_t savedStart(void* host, SaveName name, ubyte[] into) {
    char[PATH_CAPACITY] path = 0;
    savePathOf(name, path);
    return readStart(path.ptr, into);
}

Maybe!(Array!ubyte) savedGame(void* host, SaveName name) {
    char[PATH_CAPACITY] path = 0;
    currentPathOf(*cast(Session*) host, name, path);
    return readFile(path.ptr);
}

Saved saveGame(void* host, SaveName name, const(ubyte)[] bytes) {
    Session* own = cast(Session*) host;
    if (own.isDriven) {
        return Saved.absent;
    } else {
        char[PATH_CAPACITY] path = 0;
        currentPathOf(*own, name, path);
        makeParentDirectories(path.ptr);
        if (writeFile(path.ptr, bytes)) {
            return Saved.present;
        } else {
            fprintf(stderr, "Could not save the game to %s. Check the free space and the permissions.\n", path.ptr);
            return Saved.absent;
        }
    }
}

void removeSaved(void* host, SaveName name) {
    char[PATH_CAPACITY] path = 0;
    savePathOf(name, path);
    remove(path.ptr);
}

void menuOpened(void* host, MenuStage stage) {
    Session* own = cast(Session*) host;
    if (own.isCapturing) {
        own.capture.menu(stage);
    }
}

void listed(void* host, ref const Game game) {
    Session* own = cast(Session*) host;
    if (own.isCapturing) {
        own.capture.listed(game.worlds);
    }
}

void failed(void* host, StructureProblem problem) {
    Session* own = cast(Session*) host;
    fprintf(stderr, "%s\n", problem.text.ptr);
    if (own.isCapturing) {
        own.capture.failure(problem);
    }
}

void noted(void* host, NoteKind note) {
    Session* own = cast(Session*) host;
    if (own.isCapturing) {
        own.capture.note(note);
    }
}

void entered(void* host, ref const Game game) {
    Session* own = cast(Session*) host;
    own.captureKeyframe();
    own.marks.set(SessionMark.titleStale);
}

void stopped(void* host, StructureProblem problem) {
    Session* own = cast(Session*) host;
    fprintf(stderr, "%s\n", problem.text.ptr);
    own.marks.set(SessionMark.stopped);
}

void configChanged(void* host) {
    Session* own = cast(Session*) host;
    own.saveConfig();
}

void pictureAsked(void* host, ref Game game, Saved kept) {
    Session* own = cast(Session*) host;
    own.gameKept = kept;
    own.marks.set(SessionMark.pictureAsked);
}

void picturePathOf(uint number, ref char[PATH_CAPACITY] path) {
    char[PATH_CAPACITY] directory = 0;
    dataPathOf(PICTURE_DIRECTORY.ptr, directory[]);
    snprintf(path.ptr, path.length, "%s/%u.png", directory.ptr, number);
}

struct Session {
    Game game;
    Renderer renderer;
    Hud hud;
    version (OwnWindow) {
        NativeWindow window;
    } else {
        Display* display;
        Window window;
        Cursor invisibleCursor;
        Atom deleteAtom;
        RawPointer pointer;
        int screen;
        Bits keysDown;
    }
    double mouseDx = 0;
    double mouseDy = 0;
    ClientConfig config;
    Controls controls;
    DriveHost drive;
    FrameMeter meter;
    const(char)* configPath;
    const(char)* chosenSave;
    WorldFlow flow;
    Flags!SessionMark marks;
    Saved gameKept;
    MouseCapture mouse;
    PointerGrab grab;
    CaptureWriter capture;
    FILE* captureFile;

    bool isCaptured() const {
        return mouse == MouseCapture.captured;
    }

    bool isCapturing() const {
        return marks.has(SessionMark.capturing);
    }

    bool isDriven() const {
        return marks.has(SessionMark.driven);
    }

    bool isRunning() const {
        return !marks.has(SessionMark.stopped);
    }

    bool isInWorld() const {
        return flow.isInWorld();
    }

    ExitStatus run(Arguments arguments) {
        if (arguments.drive !is null) {
            return runDriven(arguments);
        } else if (arguments.capturePath is null) {
            return runWindow(arguments);
        } else {
            captureFile = fopen(arguments.capturePath, "wb");
            if (captureFile is null) {
                StartupError(null, "Could not open the recording file", arguments.capturePath).report(arguments.program);
                return ExitStatus.failed;
            } else {
                marks.set(SessionMark.capturing);
                ExitStatus status = runWindow(arguments);
                flushCapture();
                fclose(captureFile);
                capture.release();
                return status;
            }
        }
    }

    void flushCapture() {
        if (isCapturing && !capture.flushTo(captureFile)) {
            fprintf(stderr, "Could not write to the recording, so it ends here. Check the free space.\n");
            marks.clear(SessionMark.capturing);
        }
    }

    void captureKeyframe() {
        if (isCapturing) {
            capture.keyframe(game, controls);
        }
    }

    ExitStatus runDriven(Arguments arguments) {
        FILE* report = openReport(arguments.reportPath);
        if (report is null) {
            StartupError(null, REPORT_UNOPENED, arguments.reportPath).report(arguments.program);
            return ExitStatus.failed;
        } else {
            marks.set(SessionMark.driven);
            mouse = MouseCapture.captured;
            drive.start(arguments.drive.name.ptr, arguments.drive.actions, report, config.mouseTurnPerCount.value);
            ExitStatus status = runWindow(arguments);
            drive.finish();
            closeReport(report);
            if (drive.isFailed) {
                return ExitStatus.failed;
            } else {
                return status;
            }
        }
    }

    Readiness worldReadiness() const {
        if (game.world.isWorldgenSettled() && renderer.meshBacklog() == 0) {
            return Readiness.ready;
        } else {
            return Readiness.pending;
        }
    }

    DriveInput driveFrame() {
        DriveInput input = drive.next(worldReadiness());
        foreach (event; input.events) {
            final switch (event.kind) {
                case DriveEventKind.press:
                    keyDown(DRIVE_KEYS[event.key], KeyStroke.first, Maybe!char.init);
                    break;
                case DriveEventKind.release:
                    keyUp(DRIVE_KEYS[event.key]);
                    break;
                case DriveEventKind.click:
                    char[BUTTON_NAME_CAPACITY] name;
                    keyDown(buttonName(driveButton(event.button), name[]), KeyStroke.first, Maybe!char.init);
                    keyUp(buttonName(driveButton(event.button), name[]));
                    break;
            }
        }
        if (isCaptured) {
            mouseDx += input.dx;
            mouseDy += input.dy;
        }
        return input;
    }

    ExitStatus runWindow(Arguments arguments) {
        ExitStatus opened = openWindow();
        if (opened != ExitStatus.ok) {
            StartupError(null, WINDOW_REQUIREMENT, null).report(arguments.program);
            return ExitStatus.failed;
        } else {
            renderer.swapchain.scaleSetting = config.renderScale.value;
            const(char)* problem = renderer.setup(surfaceSource(), CHUNK_DIMENSION, arguments.worlds.loaded.materials);
            ExitStatus status = ExitStatus.failed;
            if (problem !is null) {
                StartupError(null, problem, null).report(arguments.program);
            } else {
                status = runGame(arguments);
                renderer.cleanup();
            }
            closeWindow();
            return status;
        }
    }

    void takeChosen(ref Arguments arguments) {
        ubyte[SaveHeader.sizeof] start;
        size_t length = readStart(chosenSave, start[]);
        Maybe!SaveEntry entry = entryOf(sliceOf(chosenSave), start[0 .. length]);
        if (entry.exists && entry.value.state == SaveState.playable) {
            MaybeIndex!uint world = (*arguments.worlds).worldIndexNamed(entry.value.worldName());
            if (world.exists && arguments.worldChoice == WorldChoice.picked) {
                arguments.worldgen = (*arguments.worlds).worldgenOf(WorldPick(world.value, PickKind.world));
            }
            flow.shape = entry.value.shape;
            if (flow.rules == Rules.survival) {
                flow.rules = entry.value.rules;
            }
        }
    }

    ExitStatus runGame(Arguments arguments) {
        if (isDriven) {
            fprintf(drive.report, "drive: frames %s for the display\n", textFor(renderer.core.isPresentWaitable(), "wait", "cannot wait"));
        }
        useConfig();
        flow.shape = flow.newShape;
        if (chosenSave !is null) {
            takeChosen(arguments);
        }
        flow.store = SaveStore(&this, &savedNames, &savedStart, &savedGame, &saveGame, &removeSaved);
        flow.hooks = SessionHooks(&this, &menuOpened, &listed, &failed, &noted, &entered, &stopped, &configChanged, &pictureAsked);
        game = Game.make(arguments.worldgen, config.reach, arguments.worlds, &LINKAGE, usableWorkers());
        game.comfort = config.comfort;
        game.rules = flow.rules;
        game.world.graph.bindView();
        flow.current = (*arguments.worlds).pickOf(arguments.worldgen);
        flow.standingRules = flow.rules;
        game.world.renderRadius = arguments.renderRadius;
        if (isCapturing) {
            capture.start(captureHeaderOf(game, config.reach, renderer.swapchain.extent.width, renderer.swapchain.extent.height));
        }
        flow.listSaves(game);
        ExitStatus status = ExitStatus.ok;
        if (!isDriven && !arguments.isWorldGiven()) {
            flow.openMenu(game, MenuStage.opening);
        } else {
            StructureProblem problem;
            if (chosenSave !is null) {
                problem = flow.startFrom(game, SaveName.of(sliceOf(chosenSave)));
            } else {
                problem = flow.startIn(game);
            }
            if (problem.isPresent && !isDriven && chosenSave is null) {
                flow.retreatHome(game, problem);
                status = exitStatus(flow.isInWorld());
            } else if (problem.isPresent) {
                fprintf(stderr, "%s\n", problem.text.ptr);
                status = ExitStatus.failed;
            }
        }
        if (status == ExitStatus.ok) {
            runLoop();
            status = grownStatus(game, arguments);
            flow.writeSave(game);
        }
        hud.release();
        game.release();
        return status;
    }

    void useConfig() {
        renderer.far.subpixels = config.subpixels;
        flow.newShape = config.blockShape;
    }

    void saveConfig() {
        config.bindings = controls.bindings;
        Array!char text;
        config.write(LINKAGE.extras, text);
        if (!writeFile(configPath, cast(const(ubyte)[]) text.slice())) {
            fprintf(stderr, "Could not save the settings to %s. Check the free space and the permissions.\n", configPath);
        }
        text.release();
    }

    version (OwnWindow) {
        ExitStatus openWindow() {
            return exitStatus(window.open(WINDOW_WIDTH, WINDOW_HEIGHT));
        }

        version (OSX) {
            SurfaceSource surfaceSource() const {
                return SurfaceSource(window.metalLayer());
            }
        } else {
            SurfaceSource surfaceSource() {
                return SurfaceSource(window.instance, window.handle);
            }
        }

        void closeWindow() {
            if (grab == PointerGrab.held) {
                freePointer();
            }
            window.close();
        }

        void pointAtWindow(double x, double y) {
            WindowSize size = window.contentSize();
            pointHudAt(cast(float)(x * renderer.swapchain.extent.width / size.width), cast(float)(y * renderer.swapchain.extent.height / size.height));
        }

        void capturePointer() {
            if (game.screen == Screen.none) {
                holdPointer();
            }
            mouse = MouseCapture.captured;
            marks.set(SessionMark.titleStale);
        }

        void releasePointer() {
            if (grab == PointerGrab.held) {
                window.releasePointer();
            }
            grab = PointerGrab.freed;
            mouse = MouseCapture.released;
            marks.set(SessionMark.titleStale);
            letGoAll();
        }

        void holdPointer() {
            window.capturePointer();
            grab = PointerGrab.held;
        }

        void freePointer() {
            window.releasePointer();
            grab = PointerGrab.freed;
        }

        void handleKey(KeyEvent key) {
            if (!isDriven) {
                final switch (key.action) {
                    case KeyAction.pressed:
                        keyDown(key.name, KeyStroke.first, Maybe!char.init);
                        break;
                    case KeyAction.repeated:
                        keyDown(key.name, KeyStroke.repeated, Maybe!char.init);
                        break;
                    case KeyAction.released:
                        keyUp(key.name);
                        break;
                }
            }
        }

        void handleWindowButton(ButtonEvent event) {
            if (!isDriven) {
                pointAtWindow(event.x, event.y);
                if (event.action == KeyAction.released) {
                    buttonUp(event.button);
                } else {
                    buttonDown(event.button);
                }
            }
        }

        void handleMotion(double dx, double dy) {
            if (isCaptured && !isDriven) {
                mouseDx += dx;
                mouseDy += dy;
            }
        }

        void handlePointer(double x, double y) {
            pointAtWindow(x, y);
        }

        void handleText(char typed) {
            if (!isDriven) {
                passText(typed);
            }
        }

        void pollEvents() {
            window.poll(WindowEvents(&handleKey, &handleWindowButton, &handleMotion, &handlePointer, &handleText));
            bool open = window.isOpen();
            bool focused = window.isFocused();
            if (!open) {
                marks.set(SessionMark.stopped);
            } else if (isCaptured && !isDriven && !focused) {
                releasePointer();
            }
        }

        void storeTitle(const(char)* title) {
            window.setTitle(title);
        }
    } else {
        ExitStatus openWindow() {
            display = XOpenDisplay(null);
            if (display is null) {
                return ExitStatus.failed;
            } else {
                screen = XDefaultScreen(display);
                window = XCreateSimpleWindow(display, XRootWindow(display, screen), 0, 0, WINDOW_WIDTH, WINDOW_HEIGHT, 0, XBlackPixel(display, screen), XBlackPixel(display, screen));
                XSelectInput(display, window, INPUT_EVENT_MASK);
                deleteAtom = XInternAtom(display, DELETE_WINDOW_ATOM, False);
                XSetWMProtocols(display, window, &deleteAtom, 1);
                XkbSetDetectableAutoRepeat(display, True, null);
                char[CURSOR_BITMAP_SIZE] blank = 0;
                Pixmap bitmap = XCreateBitmapFromData(display, window, blank.ptr, CURSOR_BITMAP_SIZE, CURSOR_BITMAP_SIZE);
                XColor black;
                invisibleCursor = XCreatePixmapCursor(display, bitmap, bitmap, &black, &black, 0, 0);
                XFreePixmap(display, bitmap);
                keysDown.cover(KEYCODE_COUNT);
                ExitStatus selected = selectRawPointer();
                if (selected != ExitStatus.ok) {
                    closeWindow();
                } else {
                    XMapWindow(display, window);
                    XFlush(display);
                }
                return selected;
            }
        }

        SurfaceSource surfaceSource() {
            return SurfaceSource(display, window);
        }

        ExitStatus selectRawPointer() {
            int firstEvent;
            int firstError;
            int found = XQueryExtension(display, XINPUT_EXTENSION, &pointer.opcode, &firstEvent, &firstError);
            if (found == 0) {
                return ExitStatus.failed;
            } else {
                int major = XI_REQUIRED_MAJOR;
                int minor = XI_REQUIRED_MINOR;
                int versionStatus = XIQueryVersion(display, &major, &minor);
                if (versionStatus != Success || !isXInputVersionSufficient(major, minor)) {
                    return ExitStatus.failed;
                } else {
                    ubyte[XI_MASK_BYTES] mask = 0;
                    setEventBit(mask[], XI_RawMotion);
                    setEventBit(mask[], XI_DeviceChanged);
                    XIEventMask eventMask = XIEventMask(XIAllMasterDevices, cast(int) mask.length, mask.ptr);
                    XISelectEvents(display, XRootWindow(display, screen), &eventMask, 1);
                    return ExitStatus.ok;
                }
            }
        }

        void closeWindow() {
            XFreeCursor(display, invisibleCursor);
            XDestroyWindow(display, window);
            XCloseDisplay(display);
            keysDown.release();
        }

        void capturePointer() {
            if (game.screen == Screen.none) {
                holdPointer();
            }
            if (grab == PointerGrab.held || game.screen != Screen.none) {
                mouse = MouseCapture.captured;
                marks.set(SessionMark.titleStale);
            }
        }

        void releasePointer() {
            if (grab == PointerGrab.held) {
                XUngrabPointer(display, CurrentTime);
            }
            grab = PointerGrab.freed;
            mouse = MouseCapture.released;
            marks.set(SessionMark.titleStale);
            letGoAll();
        }

        void holdPointer() {
            int grabbed = XGrabPointer(display, window, True, POINTER_GRAB_MASK, GrabModeAsync, GrabModeAsync, window, invisibleCursor, CurrentTime);
            if (grabbed == GrabSuccess) {
                grab = PointerGrab.held;
            }
        }

        void freePointer() {
            XUngrabPointer(display, CurrentTime);
            grab = PointerGrab.freed;
            int x = cast(int)(renderer.swapchain.extent.width / 2);
            int y = cast(int)(renderer.swapchain.extent.height / 2);
            XWarpPointer(display, 0, window, 0, 0, 0, 0, x, y);
            pointHudAt(x, y);
        }

        const(char)[] keysymName(KeySym symbol) {
            const(char)* text = XKeysymToString(symbol);
            if (text is null) {
                return null;
            } else {
                return sliceOf(text);
            }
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

        void handleRawMotion(const(XIRawEvent)* raw) {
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
            if (isCaptured) {
                mouseDx += delta[0];
                mouseDy += delta[1];
            }
        }

        void handleGenericEvent(XGenericEventCookie* cookie) {
            if (cookie.extension == pointer.opcode) {
                int loaded = XGetEventData(display, cookie);
                if (loaded != 0) {
                    if (cookie.evtype == XI_RawMotion) {
                        handleRawMotion(cast(const(XIRawEvent)*) cookie.data);
                    } else if (cookie.evtype == XI_DeviceChanged) {
                        pointer.deviceId = Maybe!int.init;
                    }
                    XFreeEventData(display, cookie);
                }
            }
        }

        void processEvent(XEvent* event) {
            if (event.type == KeyPress) {
                uint keycode = event.xkey.keycode % KEYCODE_COUNT;
                KeyStroke stroke = KeyStroke.first;
                if (keysDown.has(keycode)) {
                    stroke = KeyStroke.repeated;
                }
                char[TYPED_CAPACITY] typed = 0;
                Maybe!char text;
                if (XLookupString(&event.xkey, typed.ptr, cast(int) typed.length, null, null) == 1) {
                    text = Maybe!char.of(typed[0]);
                }
                keyDown(keysymName(XLookupKeysym(&event.xkey, 0)), stroke, text);
                keysDown.set(keycode);
            } else if (event.type == KeyRelease) {
                keysDown.clear(event.xkey.keycode % KEYCODE_COUNT);
                keyUp(keysymName(XLookupKeysym(&event.xkey, 0)));
            } else if (event.type == GenericEvent) {
                handleGenericEvent(&event.xcookie);
            } else if (event.type == ButtonPress) {
                pointHudAt(event.xbutton.x, event.xbutton.y);
                buttonDown(event.xbutton.button);
            } else if (event.type == ButtonRelease) {
                buttonUp(event.xbutton.button);
            } else if (event.type == MotionNotify) {
                pointHudAt(event.xmotion.x, event.xmotion.y);
            } else if (event.type == FocusOut) {
                releasePointer();
                keysDown.clearAll();
            } else if (event.type == UnmapNotify) {
                releasePointer();
            } else if (event.type == ClientMessage && cast(Atom) event.xclient.data.l[0] == deleteAtom) {
                marks.set(SessionMark.stopped);
            }
        }

        void pollEvents() {
            int pending = XPending(display);
            while (pending > 0) {
                XEvent event;
                XNextEvent(display, &event);
                if (!isDriven || event.type == ClientMessage) {
                    processEvent(&event);
                }
                pending = XPending(display);
            }
        }

        void storeTitle(const(char)* title) {
            XStoreName(display, window, title);
        }
    }

    void keyDown(const(char)[] name, KeyStroke press, Maybe!char typed) {
        if (isCaptured) {
            if (isCapturing) {
                if (typed.exists) {
                    capture.typed(typed.value);
                }
                capture.keyDown(name, press);
            }
            Request request = controls.keyPressed(game, name, press, typed);
            if (press == KeyStroke.first) {
                marks.set(SessionMark.titleStale);
            }
            flow.handle(game, request);
        }
    }

    void passText(char typed) {
        if (isCaptured) {
            if (isCapturing) {
                capture.typed(typed);
            }
            typeText(game, typed);
        }
    }

    void keyUp(const(char)[] name) {
        if (isCapturing) {
            capture.keyUp(name);
        }
        controls.keyUp(game, name);
    }

    void buttonDown(uint button) {
        char[BUTTON_NAME_CAPACITY] name;
        if (!isCaptured && isDriven) {
            mouse = MouseCapture.captured;
            marks.set(SessionMark.titleStale);
        } else if (!isCaptured) {
            capturePointer();
        } else if (game.screen != Screen.none && !controls.awaiting.exists) {
            clickScreen(button);
        } else {
            keyDown(buttonName(button, name[]), KeyStroke.first, Maybe!char.init);
        }
    }

    void buttonUp(uint button) {
        char[BUTTON_NAME_CAPACITY] name;
        hud.letGo();
        keyUp(buttonName(button, name[]));
    }

    void clickScreen(uint button) {
        HudClick clicked = hudClickOf(button, controls);
        if (isCapturing) {
            capture.click(clicked);
        }
        Maybe!UiAction action = clickHud(game, hud, controls, clicked);
        if (!action.exists) {
            marks.set(SessionMark.titleStale);
        } else if (action.value.kind == UiKind.resetBindings) {
            saveConfig();
        } else if (action.value.kind == UiKind.setting) {
            config.set(settingOf(action.value.index), settingValueOf(action.value.index));
            renderer.rescale(config.renderScale.value);
            useConfig();
            saveConfig();
        } else {
            flow.takeAction(game, action.value);
            flow.lastSave = nowSeconds();
        }
    }

    void pointHudAt(float x, float y) {
        if (isCapturing) {
            capture.pointer(x, y);
        }
        pointHud(game, hud, x, y);
    }

    void letGoAll() {
        if (isCapturing) {
            capture.letGo();
        }
        hud.letGo();
        controls.letGoAll(game);
    }

    void syncPointer() {
        if (isCaptured && !isDriven && game.screen != Screen.none && grab == PointerGrab.held) {
            freePointer();
        } else if (isCaptured && !isDriven && game.screen == Screen.none && grab == PointerGrab.freed) {
            holdPointer();
        }
    }

    void finishPicture() {
        if (renderer.capturedImage() !is null) {
            tellSnapshot(game, gameKept, writePicture(renderer.capturedImage()));
        } else if (marks.has(SessionMark.pictureAsked) && !renderer.captureMarks.has(CaptureMark.copying)) {
            tellSnapshot(game, gameKept, Saved.absent);
        }
        marks.clear(SessionMark.pictureAsked);
    }

    Saved writePicture(const(ubyte)[] image) {
        uint width = renderer.capturedExtent.width;
        uint height = renderer.capturedExtent.height;
        Array!ubyte pixels;
        pixels.resize(cast(size_t) width * height * RGBA_BYTES);
        copyAsRgba(pixels.slice(), image, renderer.capturedOrder());
        char[PATH_CAPACITY] path = 0;
        uint number = 1;
        picturePathOf(number, path);
        while (isFile(path.ptr)) {
            number += 1;
            picturePathOf(number, path);
        }
        makeParentDirectories(path.ptr);
        Saved written = Saved.present;
        if (!writePng(path.ptr, width, height, pixels.slice())) {
            fprintf(stderr, "Could not save the screenshot to %s. Check the free space and the permissions.\n", path.ptr);
            written = Saved.absent;
        }
        pixels.release();
        return written;
    }

    void updateWindowTitle() {
        char[STATUS_CAPACITY] title = statusLine(game, mouse, meter);
        storeTitle(title.ptr);
        marks.clear(SessionMark.titleStale);
    }

    void runLoop() {
        marks.set(SessionMark.titleStale);
        double started = nowSeconds();
        FrameClock clock = FrameClock.startingAt(started);
        meter = FrameMeter.startingAt(started);
        double displayFrame = DISPLAY_FRAME_MILLISECONDS;
        flow.lastSave = started;
        while (isRunning) {
            double waitStart = nowSeconds();
            spendSpare(game.world, displayFrame);
            renderer.waitForDisplay();
            double now = nowSeconds();
            if (renderer.core.isPresentWaitable()) {
                game.world.paceBy((now - waitStart) * MILLISECONDS_PER_SECOND + renderer.frameTimes.fenceWaitMs);
            }
            game.world.joinAhead();
            Time dt = Time(cast(float) clock.tick(now, MOST_STEP_SECONDS));
            displayFrame = lowerOf(DISPLAY_FRAME_MILLISECONDS, lowerOf(displayFrame * DISPLAY_FRAME_EASING, dt.value * MILLISECONDS_PER_SECOND));
            mouseDx = 0;
            mouseDy = 0;
            pollEvents();
            if (isInterrupted()) {
                marks.set(SessionMark.stopped);
            }
            DriveInput driven;
            if (isDriven && isRunning) {
                driven = driveFrame();
            }
            if (isRunning) {
                syncPointer();
                if (flow.isSaveDue(now)) {
                    flow.writeSave(game);
                }
                FrameInput frame = frameInputOf(config, controls.held, mouseDx, mouseDy, dt);
                double stepStart = nowSeconds();
                if (isInWorld()) {
                    game.step(frame, dt);
                    if (isCapturing) {
                        capture.frame(game, frame, dt, renderer.swapchain.extent.width, renderer.swapchain.extent.height);
                        flushCapture();
                    }
                    if (!isDriven) {
                        flow.watchGrowth(game);
                    }
                } else if (game.screen == Screen.none) {
                    flow.openMenu(game, MenuStage.opening);
                }
                double stepEnd = nowSeconds();
                renderer.beginFrame();
                double renderStart = nowSeconds();
                if (isDriven) {
                    drive.record(now, dt.value, (stepEnd - stepStart) * MILLISECONDS_PER_SECOND, driven, game.world.cameraPosition, game.world.graph);
                    renderer.captureMarks.put(CaptureMark.wanted, drive.wantsImage());
                } else {
                    renderer.captureMarks.put(CaptureMark.wanted, marks.has(SessionMark.pictureAsked));
                }
                hud.buildMarkers(game);
                hud.config = config;
                hud.build(game, controls, renderer.swapchain.extent.width, renderer.swapchain.extent.height);
                renderer.hudVertices = hud.vertices.slice();
                renderer.markers = hud.markers.slice();
                renderer.atlas = &hud.atlas;
                if (isInWorld()) {
                    renderer.render(game.world, game.character.walkSpeed, dt);
                } else {
                    renderer.renderHudOnly();
                }
                if (isDriven) {
                    FrameTimes times = renderer.frameTimes;
                    RenderTimes rendered = RenderTimes((nowSeconds() - renderStart) * MILLISECONDS_PER_SECOND, times.fenceWaitMs, times.chunkUpdateMs, times.acquireMs, times.presentMs, times.gpu.frameMs);
                    drive.finishFrame(rendered, renderer.capturedImage(), renderer.capturedExtent.width, renderer.capturedExtent.height, renderer.capturedOrder());
                    if (drive.isDone()) {
                        marks.set(SessionMark.stopped);
                    }
                } else {
                    finishPicture();
                }
                bool refreshed = meter.tick(now, clock);
                if (refreshed) {
                    marks.set(SessionMark.titleStale);
                }
                if (marks.has(SessionMark.titleStale)) {
                    updateWindowTitle();
                }
            }
        }
    }
}

bool isFile(const(char)* path) {
    FILE* file = fopen(path, "rb");
    if (file is null) {
        return false;
    } else {
        fclose(file);
        return true;
    }
}

bool writeFile(const(char)* path, const(ubyte)[] bytes) {
    FILE* file = fopen(path, "wb");
    if (file is null) {
        return false;
    } else {
        size_t written = fwrite(bytes.ptr, 1, bytes.length, file);
        fclose(file);
        return written == bytes.length;
    }
}

size_t readStart(const(char)* path, ubyte[] into) {
    FILE* file = fopen(path, "rb");
    if (file is null) {
        return 0;
    } else {
        size_t read = fread(into.ptr, 1, into.length, file);
        fclose(file);
        return read;
    }
}

Maybe!(Array!ubyte) readFile(const(char)* path) {
    FILE* file = fopen(path, "rb");
    if (file is null) {
        return Maybe!(Array!ubyte).init;
    } else {
        fseek(file, 0, SEEK_END);
        long size = ftell(file);
        fseek(file, 0, SEEK_SET);
        Array!ubyte bytes;
        bytes.resize(cast(size_t) size);
        size_t read = fread(bytes.ptr, 1, bytes.length, file);
        fclose(file);
        if (read != bytes.length) {
            bytes.release();
            return Maybe!(Array!ubyte).init;
        } else {
            return Maybe!(Array!ubyte).of(bytes);
        }
    }
}

ExitStatus grownStatus(ref const Game game, Arguments arguments) {
    StructureProblem problem = growthProblem(game.world.graph);
    if (problem.isPresent) {
        StartupError(null, problem.text.ptr, null).report(arguments.program);
    }
    return exitStatus(!problem.isPresent);
}
