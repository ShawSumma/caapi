module app.session;

import core.atomic : atomicLoad, atomicStore;
import core.stdc.stdio : FILE, SEEK_END, SEEK_SET, fclose, fopen, fprintf, fread, fscanf, fseek, ftell, fwrite, remove, snprintf, stderr;
import app.capture : CaptureWriter, captureHeaderOf;
import app.drive : DriveEventKind, DriveHost, DriveInput, DriveKey, LEFT_BUTTON;
import app.linked : LINKAGE;
import app.main : Arguments, WorldChoice;
import base.array : Array;
import base.clock : FrameClock, MILLISECONDS_PER_SECOND, nowSeconds;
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
import client.images : RGBA_BYTES, copyAsRgba;
import client.png : writePng;
import client.spare : spendSpare;
import client.structures : StructureProblem;
import client.system : dataPathOf, handleStopSignals, makeParentDirectories, visitFiles;
import client.tasks : usableWorkers;
import client.window : Button1, Button3, ButtonEvent, KeyAction, KeyEvent, PointerGrab, WindowEvents, WindowSize;
import client.world : DISPLAY_FRAME_MILLISECONDS;
import common.settings : CHUNK_DIMENSION;
import contract.flags : Flags;
import plugins.game.bindings : Rules;
import plugins.game.circuits : OwnCircuit;
import plugins.game.clicks : HudClick, clickHud, hudClickOf, pointHud;
import plugins.game.config : ClientConfig;
import plugins.game.game : Game, MOST_STEP_SECONDS;
import plugins.game.hud : Hud;
import plugins.game.input : BUTTON_NAME_CAPACITY, Controls, Request, buttonName, typeText;
import plugins.game.keys : FrameInput, KeyStroke, frameInputOf;
import plugins.game.markers : buildMarkers;
import plugins.game.menuscreen : settingOf, settingValueOf;
import plugins.game.naming : Label;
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
enum string CIRCUIT_DIRECTORY = "circuits";
enum string CIRCUIT_SUFFIX = ".circuit";

version (Windows) {
    import core.sys.windows.psapi : GetProcessMemoryInfo, PROCESS_MEMORY_COUNTERS;
    import core.sys.windows.winbase : GetCurrentProcess;
    import client.win32 : NativeWindow = Win32Window;

    enum string WINDOW_REQUIREMENT = "Could not open a window.";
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

    enum string WINDOW_REQUIREMENT = "Could not open a window.";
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
    import bindings.platform : mallinfo2;
    import client.x11 : NativeWindow = X11Window;

    enum string WINDOW_REQUIREMENT = "Could not open a window. Caapi needs an X11 display with XInput 2.1 or newer.";
    enum string NULL_DEVICE = "/dev/null";
    enum string STATM_PATH = "/proc/self/statm";
    enum size_t BYTES_PER_KILOBYTE = 1024;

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

void loadCircuits(ref Game game) {
    char[PATH_CAPACITY] directory = 0;
    dataPathOf(CIRCUIT_DIRECTORY.ptr, directory[]);
    void add(const(char)[] file) {
        if (file.length > CIRCUIT_SUFFIX.length && file[$ - CIRCUIT_SUFFIX.length .. $] == CIRCUIT_SUFFIX) {
            char[PATH_CAPACITY] path = 0;
            snprintf(path.ptr, path.length, "%s/%.*s", directory.ptr, cast(int) file.length, file.ptr);
            Maybe!(Array!ubyte) text = readFile(path.ptr);
            if (text.exists) {
                game.circuits.append(OwnCircuit(Label.of(file[0 .. $ - CIRCUIT_SUFFIX.length]), text.value));
            }
        }
    }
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
    NativeWindow window;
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
                    keyDown(DRIVE_KEYS[event.key], KeyStroke.first);
                    break;
                case DriveEventKind.release:
                    keyUp(DRIVE_KEYS[event.key]);
                    break;
                case DriveEventKind.click:
                    char[BUTTON_NAME_CAPACITY] name;
                    keyDown(buttonName(driveButton(event.button), name[]), KeyStroke.first);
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
        flow.useConfig(config, renderer.far.subpixels);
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
        loadCircuits(game);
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

    void saveConfig() {
        config.bindings = controls.bindings;
        Array!char text;
        config.write(LINKAGE.extras, text);
        if (!writeFile(configPath, cast(const(ubyte)[]) text.slice())) {
            fprintf(stderr, "Could not save the settings to %s. Check the free space and the permissions.\n", configPath);
        }
        text.release();
    }

    ExitStatus openWindow() {
        return exitStatus(window.open(WINDOW_WIDTH, WINDOW_HEIGHT));
    }

    version (OSX) {
        SurfaceSource surfaceSource() const {
            return SurfaceSource(window.metalLayer());
        }
    } else version (Windows) {
        SurfaceSource surfaceSource() {
            return SurfaceSource(window.instance, window.handle);
        }
    } else {
        SurfaceSource surfaceSource() {
            return SurfaceSource(window.display, window.handle);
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
        if (grab == PointerGrab.held || game.screen != Screen.none) {
            mouse = MouseCapture.captured;
            marks.set(SessionMark.titleStale);
        }
    }

    void releasePointer() {
        if (grab == PointerGrab.held) {
            freePointer();
        }
        mouse = MouseCapture.released;
        marks.set(SessionMark.titleStale);
        letGoAll();
    }

    void holdPointer() {
        grab = window.capturePointer();
    }

    void freePointer() {
        window.releasePointer();
        grab = PointerGrab.freed;
    }

    void handleKey(KeyEvent key) {
        if (!isDriven) {
            final switch (key.action) {
                case KeyAction.pressed:
                    keyDown(key.name, KeyStroke.first);
                    break;
                case KeyAction.repeated:
                    keyDown(key.name, KeyStroke.repeated);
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
        if (!isDriven) {
            pointAtWindow(x, y);
        }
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

    void keyDown(const(char)[] name, KeyStroke press) {
        if (isCaptured) {
            if (isCapturing) {
                capture.keyDown(name, press);
            }
            Request request = controls.keyDown(game, name, press);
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
            keyDown(buttonName(button, name[]), KeyStroke.first);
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
            flow.useConfig(config, renderer.far.subpixels);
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
        window.setTitle(title.ptr);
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
