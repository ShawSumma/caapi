module app.main;

import client.meshing : Lighting;
import core.atomic : atomicLoad, atomicStore;
import core.bitop : bsf;
import core.stdc.math : asinf, coshf, floorf, sinhf, tanf;
import core.stdc.stdio : FILE, SEEK_END, SEEK_SET, fclose, fflush, fopen, fprintf, fread, fscanf, fseek, ftell, fwrite, printf, remove, snprintf, stderr;
import core.stdc.stdlib : free, malloc;
import base.array : Array;
import base.clock : FrameClock, MILLISECONDS_PER_SECOND, PhaseTimes, nowSeconds, threadCpuMilliseconds;
import base.crash : reportCrashes, reportHangAfter;
import base.flags : Bits, Readiness;
import base.hashmap : HashMap, HashSlot;
import base.heap : WorkHeap;
import base.maybe : Maybe, MaybeIndex;
import base.names : ENUM_NAMES, textFor;
import base.numbers : higherOf, lowerOf;
import base.parallel : ConcurrentQueue, QueueCell;
import base.slab : RunPool, SLAB_SIZE, Slab;
import base.units : Angle, Speed, Time;
import app.linked : LINKED;
import app.farcheck : GroundRays, groundRays;
import bindings.platform : VkExtent2D;
import client.arguments : ArgumentCursor, ExitStatus, HELP_OPTION, NOT_A_NUMBER, OUTPUT_OPTION, OptionSpec, REPORT_UNOPENED, StartupError, UNKNOWN_OPTION, VERSION_OPTION, VERSION_TEXT, WORLDGEN_OPTION, WorldgenArgument, closeReport, exitStatus, numberIn, openReport, parseOptions, sliceOf, usageOf;
import client.frames : RenderTimes;
import client.graphics.core : SurfaceSource;
import client.graphics.renderer : CaptureMark, FrameTimes, Renderer;
import client.graphics.uniforms : HALF_VERTICAL_FOV;
import client.graphics.voxels.meshes : ChunkMeshes;
import client.meshing : Mesher;
import client.plugins : gatherWorlds, registry, worldCount, worldNameAt;
import client.png : writePng;
import client.sampler : Sampler;
import client.streaming : Pacing, Streamer;
import client.structures : StructureHost, StructureProblem, TileCounts, WorldStep, growthProblem, tileCounts;
import client.system : handleStopSignals, makeDirectory, pauseFor, visitFiles;
import client.tasks : TaskQueues;
import client.tiles : PlanOutputs, TileHost, TilePainter, TileWork;
import client.world : LocalWorld, NearbyStage, NearbyStats, RENDER_RADIUS, StepPhases, fogVisibility;
import common.character.controller : MovementMode;
import common.eviction : isResident;
import common.worldgen.store : holdsTouch;
import common.worldgen.blueprint : EdgeRecord;
import common.graph : Graph, Node, NodeContent, childParentFaces;
import common.neighbors : chunkNeighborSlot, needsMesh;
import common.node : Chunk, ChunkSlot, ChunkState, cellCount;
import common.settings : CHUNK_DIMENSION;
import common.traversal : Collected, NearbyNode, NearbyScratch;
import common.view : GraphView;
import common.worldgen.blueprint : Blueprint, Brush, LineRun, RunRef, TileRecord;
import common.worldgen.building : Building;
import common.worldgen.generation : NodeState, StructureWorld, Worldgen, WorldgenKind;
import common.worldgen.horospheres : HorosphereKind, HorosphereStage, Horospheres, NearGround, NodeHorospheres, NodeRises, ROOT, isGravityKnown, nearestGround;
import common.worldgen.store : NodeStructure, StructureStore;
import common.worldgen.structure : nodeToNode;
import geometry.cube : DIRECTIONS;
import geometry.honeycomb : CORNER_COUNT, CUBE_RADIUS, Corner, FACE_COUNT, Face, NODE_RADIUS, cubeCenter, mirror;
import geometry.lorentz : Motion, Point;
import plugins.api.api : ENTRY, HorosphereForm, Material;
import plugins.api.flags : Flags;
import plugins.crafting.crafting : IdSet;
import plugins.crafting.inventory : Cycle;
import plugins.game.bindings : Action, Bindings, Bound, Rules, extraOf, isExtra;
import plugins.game.config : ClientConfig, PitchAxis;
import plugins.game.screens : settingOf, settingValueOf;
import app.capture : Advance, CaptureHeader, CaptureWriter, Replay, captureHeaderOf, headerProblem;
import plugins.game.clicks : HudClick, clickHud, hudClickOf;
import plugins.game.restart : placeStructure;
import app.drive : DriveEventKind, DriveHost, DriveInput, DriveKey, LEFT_BUTTON, NamedDrive;
import plugins.game.game : ChunkSupply, Click, FrameInput, Game, Key, KeyStroke, MOST_STEP_SECONDS, MenuStage, NoteKind, PickKind, SaveEntry, SaveName, Saving, Screen, UiAction, UiKind, WorldPick, frameInputOf;
import plugins.game.hud : Box, FrameMeter, Hud, MouseCapture, STATUS_CAPACITY, statusLine, worldNameOf;
import plugins.game.input : BUTTON_NAME_CAPACITY, Controls, Request, buttonName, typeText;
import plugins.game.restart : pickOf, restartGame;
import plugins.game.session : SaveStore, SessionHooks, WorldFlow;
import app.script : NamedScript, Script, StepHook, named;
import app.scripts.drives : DRIVES;
import app.scripts.films : FILMS, NamedFilm;
import app.scripts.tests : LOAD_PLACES;
import app.scripts.views : VIEWS;
import app.farcheck : FarMatch, Frame, HedgeSight, Struck, hedgeSight, LEAST_SEAM_PIXELS, Seam, Shimmer, ZONE_FAR, ZONE_VOXELS, addFlicker, addShimmer, eyeInNodeOf, eyeToAnchorOf, farMatch, farSeam, frameOf, unzonedOf, zonesOf;
import common.graph : NodeId;
import core.stdc.string : memcpy;

enum uint SHIMMER_FRAMES = 8;
enum float SHIMMER_TURN = 0.002f;
enum float SHIMMER_SECONDS = 1.0f / 60;
import core.stdc.math : acosh;
import geometry.lorentz : Vec4;
import client.graphics.voxels.drawlist : lampReach;
import client.structures : cellLengthOf;
import common.worldgen.shell : MOST_SHELL_REGIONS;

enum double FAR_LEAST_MATCH = 0.9;
enum double FAR_SEAM_TOLERANCE = 0.1;

enum uint WINDOW_WIDTH = 1280;
enum uint WINDOW_HEIGHT = 720;
enum uint SCREENSHOT_WIDTH = 640;
enum uint SCREENSHOT_HEIGHT = 360;
enum uint FILM_WIDTH = 1280;
enum uint FILM_HEIGHT = 720;
enum double REPLAY_FRAME_SECONDS = 1.0 / 30;
enum size_t PATH_CAPACITY = 4096;
enum double BENCH_FRAME_SECONDS = 1.0 / 60.0;
enum uint BENCH_MOVE_FRAMES = 300;
enum uint BENCH_FLIGHT_LEGS = 6;
enum uint BENCH_SETTLE_FRAMES = 3600;
enum uint BENCH_PROGRESS_FRAMES = 600;
immutable float[2] CENSUS_RADII = [2.0f, 4.0f];
enum uint CENSUS_INTERVAL = 10;
enum uint STALE_MESHES_SHOWN = 8;
enum double FRAME_DEADLINE_MS = 1000.0 / 60.0;
enum uint SLOW_FRAMES_SHOWN = 6;
enum uint BENCH_TIME_LIMIT_SECONDS = 300;
enum size_t BYTES_PER_MEGABYTE = 1024 * 1024;
enum string DEFAULT_CONFIG = "caapi.cfg";
enum string SAVE_DIRECTORY = "saves";
enum string SAVE_SUFFIX = ".save";
enum double AUTOSAVE_SECONDS = 30;
template PlaceNamesFrom(size_t index) {
    static if (index + 1 == LOAD_PLACES.length) {
        enum string PlaceNamesFrom = LOAD_PLACES[index].name;
    } else {
        enum string PlaceNamesFrom = LOAD_PLACES[index].name ~ ", " ~ PlaceNamesFrom!(index + 1);
    }
}

enum string PLACE_NAMES = PlaceNamesFrom!0;
enum string UNKNOWN_PLACE = "unknown place, the places are " ~ PLACE_NAMES ~ ", not";
enum string USAGE ="usage: caapi [options] [view or film]\n" ~ usageOf(OPTIONS[]);

enum Option : ubyte {
    worldgen,
    config,
    sensitivity,
    invertY,
    renderRadius,
    capture,
    replay,
    screenshot,
    film,
    drive,
    benchLoad,
    profile,
    from,
    brief,
    flightSpeed,
    legs,
    width,
    height,
    renderScale,
    output,
    save,
    creative,
    help,
    showVersion,
}

immutable OptionSpec[Option.max + 1] OPTIONS = [
    Option.worldgen: WORLDGEN_OPTION,
    Option.config: OptionSpec("--config", "<file>", "settings file (default " ~ DEFAULT_CONFIG ~ " in the working directory)"),
    Option.sensitivity: OptionSpec("--sensitivity", "<number>", "mouse turn in radians per count"),
    Option.invertY: OptionSpec("--invert-y", "", "invert vertical mouse look"),
    Option.renderRadius: OptionSpec("--render-radius", "<units>", "how far to draw"),
    Option.capture: OptionSpec("--capture", "<file>", "capture the session as it is played, for --replay to render"),
    Option.replay: OptionSpec("--replay", "<capture>", "render a captured session offscreen instead of a film, a numbered PNG for each thirtieth of a second, into the --film directory"),
    Option.screenshot: OptionSpec("--screenshot", "<png>", "run the named view (app/scripts/views.d) and render it offscreen"),
    Option.film: OptionSpec("--film", "<directory>", "render every step of the named film (app/scripts/films.d) offscreen to numbered PNGs"),
    Option.drive: OptionSpec("--drive", "<name>", "play a drive (app/scripts/drives.d) in the window"),
    Option.benchLoad: OptionSpec("--bench-load", "", "load and flight benchmark"),
    Option.profile: OptionSpec("--profile", "", "sample the threads during the benchmark"),
    Option.from: OptionSpec("--from", "<place>", "start the benchmark at one of these places instead of where the world starts: " ~ PLACE_NAMES),
    Option.brief: OptionSpec("--brief", "", "print only the lines of the benchmark that two runs are compared by"),
    Option.flightSpeed: OptionSpec("--flight-speed", "<units/s>", "how fast the benchmark flies"),
    Option.legs: OptionSpec("--legs", "<count>", "how many legs of five seconds the benchmark flies (default 6), each reported with its frame times, memory and loaded nodes"),
    Option.width: OptionSpec("--width", "<pixels>", "the benchmark's or screenshot's image width (default 640)"),
    Option.height: OptionSpec("--height", "<pixels>", "the benchmark's or screenshot's image height (default 360)"),
    Option.renderScale: OptionSpec("--render-scale", "<scale>", "the benchmark's scene pixels per image pixel along each axis (default the setting's default)"),
    Option.output: OUTPUT_OPTION,
    Option.save: OptionSpec("--save", "<file>", "save to this file instead of " ~ SAVE_DIRECTORY ~ "/<world>-<number>.save"),
    Option.creative: OptionSpec("--creative", "", "creative mode: take any block from the catalog, mine fast, fly, noclip, change worlds, test doses"),
    Option.help: HELP_OPTION,
    Option.showVersion: VERSION_OPTION,
];

version (OSX) {
    version = OwnWindow;
} else version (Windows) {
    version = OwnWindow;
}

version (OwnWindow) {
    import client.window : Button1, Button3, Button4, Button5, ButtonEvent, KeyAction, KeyEvent, WindowEvents, WindowSize;

    enum string WINDOW_REQUIREMENT = "cannot open a window";
}

version (Windows) {
    import core.sys.windows.psapi : GetProcessMemoryInfo, PROCESS_MEMORY_COUNTERS;
    import core.sys.windows.winbase : GetCurrentProcess;
    import client.win32 : NativeWindow = Win32Window;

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
    import bindings.platform : Atom, BUTTON_PRESS_EVENTS, BUTTON_RELEASE_EVENTS, Button1, Button3, Button4, Button5, ButtonPress, ButtonRelease, ClientMessage, CurrentTime, Cursor, Display, FOCUS_EVENTS, False, FocusOut, GenericEvent, GrabModeAsync, GrabSuccess, KEY_PRESS_EVENTS, KEY_RELEASE_EVENTS, KeyPress, KeyRelease, KeySym, MotionNotify, POINTER_MOTION_EVENTS, Pixmap, STRUCTURE_EVENTS, Success, True, UnmapNotify, Window, XBlackPixel, XCloseDisplay, XColor, XCreateBitmapFromData, XCreatePixmapCursor, XCreateSimpleWindow, XDefaultScreen, XDestroyWindow, XDisplayHeight, XDisplayWidth, XEvent, XFlush, XFreeCursor, XFreeEventData, XFreePixmap, XGenericEventCookie, XGetEventData, XGrabPointer, XIAllMasterDevices, XIDeviceInfo, XIEventMask, XIFreeDeviceInfo, XIModeAbsolute, XIQueryDevice, XIQueryVersion, XIRawEvent, XISelectEvents, XIValuatorClass, XIValuatorClassInfo, XI_DeviceChanged, XI_RawMotion, XInternAtom, XKeysymToString, XLookupKeysym, XLookupString, XMapWindow, XNextEvent, XOpenDisplay, XPending, XQueryExtension, XRootWindow, XSelectInput, XSetWMProtocols, XStoreName, XUngrabPointer, XWarpPointer, XkbSetDetectableAutoRepeat, mallinfo2;

    enum string WINDOW_REQUIREMENT = "cannot open a window: needs an X display with XInput 2.1";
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

enum RunKind : ubyte {
    play,
    help,
    showVersion,
    benchLoad,
}

enum Profiling : ubyte {
    off,
    on,
}

enum Detail : ubyte {
    full,
    brief,
}

enum Saved : ubyte {
    absent,
    present,
}

enum SessionMark : ubyte {
    driven,
    stopped,
    titleStale,
    capturing,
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

enum WorldChoice : ubyte {
    picked,
    given,
}

struct Arguments {
    StartupError error;
    const(char)* program;
    const(char)* configPath = DEFAULT_CONFIG;
    const(char)* capturePath;
    const(char)* replayPath;
    const(char)* screenshotPath;
    const(char)* filmPath;
    const(char)* reportPath;
    const(char)* savePath;
    const(char)* viewName;
    const(NamedScript)* view;
    const(NamedFilm)* film;
    const(NamedDrive)* drive;
    const(NamedScript)* from;
    Worldgen worldgen;
    Maybe!float sensitivity;
    float renderRadius = RENDER_RADIUS;
    float flightSpeed = 0;
    float flightLegs = BENCH_FLIGHT_LEGS;
    float benchWidth = SCREENSHOT_WIDTH;
    float benchHeight = SCREENSHOT_HEIGHT;
    Maybe!float renderScale;
    PitchAxis pitchAxis;
    RunKind kind;
    Profiling profiling;
    Detail detail;
    Rules rules;
    WorldChoice worldChoice;

    bool isWorldGiven() const {
        return worldChoice == WorldChoice.given || savePath !is null;
    }

    static Arguments fromArgv(int argc, char** argv) {
        Arguments arguments = Arguments(StartupError.init, argv[0]);
        arguments.worldgen = Worldgen.makeDefault();
        arguments.parseOptions!Option(OPTIONS[], argc, argv);
        return arguments;
    }

    void apply(Option option, ref ArgumentCursor cursor) {
        final switch (option) {
            case Option.worldgen:
                parseWorldgen(cursor);
                break;
            case Option.config:
                configPath = cursor.next();
                break;
            case Option.sensitivity:
                parseSensitivity(cursor.next());
                break;
            case Option.invertY:
                pitchAxis = PitchAxis.inverted;
                break;
            case Option.renderRadius:
                parsePositive(renderRadius, option, cursor.next());
                break;
            case Option.capture:
                capturePath = cursor.next();
                break;
            case Option.replay:
                replayPath = cursor.next();
                break;
            case Option.screenshot:
                screenshotPath = cursor.next();
                break;
            case Option.film:
                filmPath = cursor.next();
                break;
            case Option.drive:
                parseDrive(cursor.next());
                break;
            case Option.benchLoad:
                kind = RunKind.benchLoad;
                break;
            case Option.profile:
                profiling = Profiling.on;
                break;
            case Option.from:
                parseFrom(cursor.next());
                break;
            case Option.brief:
                detail = Detail.brief;
                break;
            case Option.flightSpeed:
                parsePositive(flightSpeed, option, cursor.next());
                break;
            case Option.legs:
                parsePositive(flightLegs, option, cursor.next());
                break;
            case Option.width:
                parsePositive(benchWidth, option, cursor.next());
                break;
            case Option.height:
                parsePositive(benchHeight, option, cursor.next());
                break;
            case Option.renderScale:
                float scale = 0;
                parsePositive(scale, option, cursor.next());
                renderScale = Maybe!float.of(scale);
                break;
            case Option.output:
                reportPath = cursor.next();
                break;
            case Option.save:
                savePath = cursor.next();
                break;
            case Option.creative:
                rules = Rules.creative;
                break;
            case Option.help:
                kind = RunKind.help;
                cursor.stop();
                break;
            case Option.showVersion:
                kind = RunKind.showVersion;
                cursor.stop();
                break;
        }
    }

    void applyPositional(const(char)* argument) {
        if (argument[0] == '-') {
            error = StartupError(null, UNKNOWN_OPTION, argument);
        } else if (viewName !is null) {
            error = StartupError(null, "only one view is rendered, unexpected", argument);
        } else {
            viewName = argument;
            view = named(VIEWS, sliceOf(argument));
            film = named(FILMS, sliceOf(argument));
            if (view is null && film is null) {
                error = StartupError(null, "unknown view or film", argument);
            }
        }
    }

    void parseWorldgen(ref ArgumentCursor cursor) {
        WorldgenArgument parsed = WorldgenArgument.from(cursor);
        worldgen = parsed.worldgen;
        error = parsed.error;
        worldChoice = WorldChoice.given;
    }

    void parseDrive(const(char)* text) {
        drive = named(DRIVES, sliceOf(text));
        if (drive is null) {
            error = StartupError(null, "unknown drive", text);
        }
    }

    void parseFrom(const(char)* text) {
        from = named(LOAD_PLACES[], sliceOf(text));
        if (from is null) {
            error = StartupError(null, UNKNOWN_PLACE.ptr, text);
        }
    }

    void parseSensitivity(const(char)* text) {
        sensitivity = numberIn(text);
        if (!sensitivity.exists) {
            error = StartupError(null, NOT_A_NUMBER, text, OPTIONS[Option.sensitivity].name);
        }
    }

    void parsePositive(ref float into, Option option, const(char)* text) {
        Maybe!float number = numberIn(text);
        if (number.exists && number.value > 0) {
            into = number.value;
        } else {
            error = StartupError(null, "needs a positive number, got", text, OPTIONS[option].name);
        }
    }

    StartupError onlyFor(Option option, Option tool) const {
        return StartupError(null, "is only for", OPTIONS[tool].name.ptr, OPTIONS[option].name);
    }

    StartupError mixed(Option other) const {
        return StartupError(null, "does not mix with", OPTIONS[other].name.ptr, OPTIONS[Option.drive].name);
    }

    bool isTool() const {
        return screenshotPath !is null || filmPath !is null || drive !is null || kind == RunKind.benchLoad;
    }

    StartupError usageError() const {
        if (kind == RunKind.help || kind == RunKind.showVersion) {
            return StartupError.init;
        } else if (profiling == Profiling.on && kind != RunKind.benchLoad) {
            return onlyFor(Option.profile, Option.benchLoad);
        } else if (from !is null && kind != RunKind.benchLoad) {
            return onlyFor(Option.from, Option.benchLoad);
        } else if (detail == Detail.brief && kind != RunKind.benchLoad) {
            return onlyFor(Option.brief, Option.benchLoad);
        } else if (flightSpeed > 0 && kind != RunKind.benchLoad) {
            return onlyFor(Option.flightSpeed, Option.benchLoad);
        } else if (flightLegs != BENCH_FLIGHT_LEGS && kind != RunKind.benchLoad) {
            return onlyFor(Option.legs, Option.benchLoad);
        } else if ((benchWidth != SCREENSHOT_WIDTH || benchHeight != SCREENSHOT_HEIGHT) && kind != RunKind.benchLoad && screenshotPath is null) {
            return StartupError(null, "is only for --bench-load and --screenshot", null, OPTIONS[Option.width].name);
        } else if (renderScale.exists && kind != RunKind.benchLoad) {
            return onlyFor(Option.renderScale, Option.benchLoad);
        } else if (drive !is null && screenshotPath !is null) {
            return mixed(Option.screenshot);
        } else if (drive !is null && kind == RunKind.benchLoad) {
            return mixed(Option.benchLoad);
        } else if (screenshotPath !is null && view is null) {
            return StartupError(null, "needs a view", null, OPTIONS[Option.screenshot].name);
        } else if (replayPath !is null && filmPath is null) {
            return StartupError(null, "needs --film <directory> to say where its frames go", null, OPTIONS[Option.replay].name);
        } else if (replayPath !is null && film !is null) {
            return StartupError(null, "renders a capture, not a named film:", viewName, OPTIONS[Option.replay].name);
        } else if (filmPath !is null && film is null && replayPath is null) {
            return StartupError(null, "needs a film", null, OPTIONS[Option.film].name);
        } else if (screenshotPath is null && filmPath is null && viewName !is null) {
            return StartupError(null, "nothing was asked to render this view or film", viewName);
        } else if (!isTool() && reportPath !is null) {
            return StartupError(null, "is only for a tool, not for playing", null, OPTIONS[Option.output].name);
        } else if (isTool() && savePath !is null) {
            return StartupError(null, "is only for playing, not for a tool", null, OPTIONS[Option.save].name);
        } else if (isTool() && capturePath !is null) {
            return StartupError(null, "is only for playing, not for a tool", null, OPTIONS[Option.capture].name);
        } else {
            return StartupError.init;
        }
    }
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
    snprintf(path.ptr, path.length, "%s/%.*s%s", SAVE_DIRECTORY.ptr, cast(int) name.length, name.text.ptr, SAVE_SUFFIX.ptr);
}

void currentPathOf(ref const Session own, SaveName name, ref char[PATH_CAPACITY] path) {
    if (own.chosenSave !is null) {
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
    visitFiles(SAVE_DIRECTORY.ptr, &add);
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

void saveGame(void* host, SaveName name, const(ubyte)[] bytes) {
    Session* own = cast(Session*) host;
    if (!own.isDriven) {
        char[PATH_CAPACITY] path = 0;
        currentPathOf(*own, name, path);
        makeDirectory(SAVE_DIRECTORY.ptr);
        if (!writeFile(path.ptr, bytes)) {
            fprintf(stderr, "cannot write the save %s\n", path.ptr);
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
    own.chosenSave = null;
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

void refused(void* host, const(char)* problem) {
    fprintf(stderr, "the save %s; playing without saving so it is kept\n", problem);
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
    double lastSave = 0;
    ClientConfig config;
    Controls controls;
    DriveHost drive;
    FrameMeter meter;
    const(char)* configPath;
    const(char)* chosenSave;
    WorldFlow flow;
    Flags!SessionMark marks;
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
                StartupError(null, "cannot open the capture file", arguments.capturePath).report(arguments.program);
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
            fprintf(stderr, "cannot write the capture; it ends here\n");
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
            const(char)* problem = renderer.setup(surfaceSource(), CHUNK_DIMENSION);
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

    ExitStatus runGame(Arguments arguments) {
        if (isDriven) {
            fprintf(drive.report, "drive: frames %s for the display\n", textFor(renderer.core.isPresentWaitable(), "wait", "cannot wait"));
        }
        flow.store = SaveStore(&this, &savedNames, &savedStart, &savedGame, &saveGame, &removeSaved);
        flow.hooks = SessionHooks(&this, &menuOpened, &listed, &failed, &noted, &entered, &stopped, &refused);
        game = Game.make(arguments.worldgen, config.reach);
        game.comfort = config.comfort;
        game.rules = flow.rules;
        game.world.graph.bindView();
        flow.current = pickOf(arguments.worldgen);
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
            StructureProblem problem = flow.startIn(game);
            if (problem.isPresent && !isDriven) {
                flow.retreat(game, problem);
            } else if (problem.isPresent) {
                fprintf(stderr, "%s\n", problem.text.ptr);
                status = ExitStatus.failed;
            }
        }
        if (status == ExitStatus.ok) {
            runLoop();
            status = grownStatus(game, arguments);
            writeSave();
        }
        hud.release();
        game.release();
        return status;
    }

    void openMenu() {
        flow.pause(game);
        lastSave = nowSeconds();
    }

    void writeSave() {
        flow.writeSave(game);
        lastSave = nowSeconds();
    }

    void saveConfig() {
        config.bindings = controls.bindings;
        Array!char text;
        config.write(text);
        if (!writeFile(configPath, cast(const(ubyte)[]) text.slice())) {
            fprintf(stderr, "cannot write the settings to %s\n", configPath);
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
            if (pointer.deviceId != Maybe!int.of(raw.deviceid)) {
                loadPointerAxes(raw.deviceid);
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
                if (keysDown.has(keycode)) {
                    keyDown(keysymName(XLookupKeysym(&event.xkey, 0)), KeyStroke.repeated);
                } else {
                    keyDown(keysymName(XLookupKeysym(&event.xkey, 0)), KeyStroke.first);
                }
                keysDown.set(keycode);
                char[TYPED_CAPACITY] typed = 0;
                int count = XLookupString(&event.xkey, typed.ptr, cast(int) typed.length, null, null);
                if (count == 1) {
                    passText(typed[0]);
                }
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

    void keyDown(const(char)[] name, KeyStroke press) {
        if (isCaptured) {
            if (isCapturing) {
                capture.keyDown(name, press);
            }
            Request request = controls.keyDown(game, name, press);
            if (press == KeyStroke.first) {
                marks.set(SessionMark.titleStale);
            }
            handle(request);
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
            saveConfig();
        } else {
            chosenSave = null;
            flow.takeAction(game, action.value);
            lastSave = nowSeconds();
        }
    }

    void pointHudAt(float x, float y) {
        if (isCapturing) {
            capture.pointer(x, y);
        }
        hud.pointAt(x, y);
    }

    void letGoAll() {
        if (isCapturing) {
            capture.letGo();
        }
        controls.letGoAll(game);
    }

    void handle(Request request) {
        final switch (request) {
            case Request.nothing:
                break;
            case Request.previousWorld:
                flow.switchWorld(game, WorldStep.previous);
                break;
            case Request.nextWorld:
                flow.switchWorld(game, WorldStep.next);
                break;
            case Request.menu:
                openMenu();
                break;
            case Request.bindingsChanged:
                saveConfig();
                break;
        }
    }

    void syncPointer() {
        if (isCaptured && !isDriven && game.screen != Screen.none && grab == PointerGrab.held) {
            freePointer();
        } else if (isCaptured && !isDriven && game.screen == Screen.none && grab == PointerGrab.freed) {
            holdPointer();
        }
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
        lastSave = started;
        while (isRunning) {
            double waitStart = nowSeconds();
            renderer.waitForDisplay();
            renderer.beginFrame();
            double now = nowSeconds();
            if (renderer.core.isPresentWaitable()) {
                game.world.paceBy((now - waitStart) * MILLISECONDS_PER_SECOND);
            }
            game.world.joinAhead();
            Time dt = Time(cast(float) clock.tick(now, MOST_STEP_SECONDS));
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
                if (now - lastSave > AUTOSAVE_SECONDS) {
                    writeSave();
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
                double renderStart = nowSeconds();
                if (isDriven) {
                    drive.record(now, dt.value, (renderStart - stepStart) * MILLISECONDS_PER_SECOND, driven, game.world.cameraPosition, game.world.graph);
                    renderer.captureMarks.put(CaptureMark.wanted, drive.wantsImage());
                }
                hud.buildMarkers(game);
                hud.config = config;
                hud.build(game, controls, renderer.swapchain.extent.width, renderer.swapchain.extent.height);
                renderer.hudVertices = hud.vertices.slice();
                renderer.markers = hud.markers.slice();
                renderer.atlas = &hud.atlas;
                if (isInWorld()) {
                    renderer.render(game.world);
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

void paceFrame(ref LocalWorld world, double frameStart) {
    world.paceBy((BENCH_FRAME_SECONDS - (nowSeconds() - frameStart)) * MILLISECONDS_PER_SECOND);
}

void sleepUntilFrameEnd(double frameStart) {
    double remaining = BENCH_FRAME_SECONDS - (nowSeconds() - frameStart);
    if (remaining > 0) {
        pauseFor(remaining);
    }
}

void pauseUntilFrameEnd(ref LocalWorld world, double frameStart) {
    paceFrame(world, frameStart);
    sleepUntilFrameEnd(frameStart);
}

ExitStatus withOffscreen(alias work)(Arguments arguments, uint width, uint height) {
    FILE* report = openReport(arguments.reportPath);
    if (report is null) {
        StartupError(null, REPORT_UNOPENED, arguments.reportPath).report(arguments.program);
        return ExitStatus.failed;
    } else {
        Renderer* renderer = cast(Renderer*) malloc(Renderer.sizeof);
        *renderer = Renderer.init;
        ClientConfig config;
        renderer.swapchain.scaleSetting = config.renderScale.value;
        if (arguments.renderScale.exists) {
            renderer.swapchain.scaleSetting = arguments.renderScale.value;
        }
        const(char)* problem = renderer.setupOffscreen(VkExtent2D(width, height), CHUNK_DIMENSION);
        ExitStatus status = ExitStatus.failed;
        if (problem !is null) {
            StartupError(null, problem, null).report(arguments.program);
        } else {
            status = work(report, *renderer);
            renderer.cleanup();
        }
        free(renderer);
        closeReport(report);
        return status;
    }
}

ExitStatus withOnDemandGame(alias work)(Arguments arguments, uint width, uint height) {
    ExitStatus onRenderer(FILE* report, ref Renderer renderer) {
        ClientConfig config;
        Game game = Game.make(arguments.worldgen, config.reach);
        game.world.renderRadius = arguments.renderRadius;
        game.supply = ChunkSupply.onDemand;
        ExitStatus status = placedStatus(game, arguments);
        if (status == ExitStatus.ok) {
            status = work(report, renderer, game);
        }
        game.release();
        return status;
    }
    return withOffscreen!onRenderer(arguments, width, height);
}

ExitStatus renderScreenshot(Arguments arguments) {
    ExitStatus work(FILE* report, ref Renderer renderer, ref Game game) {
        return captureScreenshot(arguments, report, renderer, game);
    }
    return withOnDemandGame!work(arguments, cast(uint) arguments.benchWidth, cast(uint) arguments.benchHeight);
}

ExitStatus captureScreenshot(Arguments arguments, FILE* report, ref Renderer renderer, ref Game game) {
    Script script = Script.make(&game, report);
    ExitStatus ran = script.run(arguments.view.run);
    if (ran != ExitStatus.ok) {
        fprintf(report, "screenshot: not taken, the view failed\n");
        return ExitStatus.failed;
    } else {
        return renderSettled(arguments, report, renderer, game, script.hovered);
    }
}

void makeParentDirectories(const(char)* path) {
    char[PATH_CAPACITY] prefix = 0;
    size_t index = 0;
    while (path[index] != '\0' && index + 1 < prefix.length) {
        if (path[index] == '/' && index > 0) {
            makeDirectory(prefix.ptr);
        }
        prefix[index] = path[index];
        index += 1;
    }
}

ExitStatus renderSettled(Arguments arguments, FILE* report, ref Renderer renderer, ref Game game, Maybe!UiAction hovered) {
    uint width = cast(uint) arguments.benchWidth;
    uint height = cast(uint) arguments.benchHeight;
    SettledFrame frame = SettledFrame.of(renderer, game, report, width, height);
    frame.hovered = hovered;
    ExitStatus settled = frame.render();
    makeParentDirectories(arguments.screenshotPath);
    ExitStatus written = exitStatus(writePng(arguments.screenshotPath, width, height, renderer.capture()));
    fprintf(report, "screenshot: %s after %u frames (%u chunks meshed, %u faces, %u of them with surface detail)\n", textFor(written == ExitStatus.ok, "written", "failed"), frame.frames, renderer.meshes.meshedChunks, renderer.meshes.allocator.used(), renderer.meshes.detailAllocator.used());
    fprintf(report, "screenshot: the medium at the camera: air reach %.2f, view radius %.2f, load radius %.2f, deep radius %.2f\n", game.world.airRadius(), game.world.viewRadius(), game.world.loadRadius(), game.world.deepRadius());
    GroundRays rays = groundRays(game.world, width, height);
    fprintf(report, "screenshot: rays meeting one of the camera node's %u ground planes: %u of %u pixels, nearest at %.2f, farthest at %.2f\n", rays.grounds, rays.hit, rays.pixels, rays.nearest, rays.farthest);
    bool matching = true;
    if (game.world.graph.structures.blueprint.shell.exists) {
        double switchAt = lampReach(cast(float) cellLengthOf(game.world.graph.layout), height, HALF_VERTICAL_FOV.value);
        FarMatch match = farMatch(game.world, renderer.shellColors, renderer.capture(), width, height, switchAt);
        matching = match.edgesSeen >= FAR_LEAST_MATCH * match.edges;
        fprintf(report, "screenshot: far field against the CPU's regions: %u of %u predicted borders seen, %u of %u predicted insides even, from %.2f out of the centre\n", match.edgesSeen, match.edges, match.flatsSeen, match.flats, acosh((eyeToAnchorOf(game.world) * Vec4!double.origin()).c[3]));
        HedgeSight sight = hedgeSight(game.world, renderer.capture(), width, height, switchAt);
        if (sight.pixels > 0) {
            fprintf(report, "screenshot: rays through the generator past the switch: %u pixels, mean elevation cosine %.3f, hedge standing over the hit %.3f, first struck floor %.3f hedge %.3f other %.3f nothing %.3f\n", sight.pixels, sight.elevation / sight.pixels, cast(double) sight.covered / sight.pixels, cast(double) sight.struck[Struck.floor] / sight.pixels, cast(double) sight.struck[Struck.hedge] / sight.pixels, cast(double) sight.struck[Struck.other] / sight.pixels, cast(double) sight.struck[Struck.nothing] / sight.pixels);
        }
        if (sight.voxels[Struck.floor].count > 0 && sight.voxels[Struck.hedge].count > 0) {
            fprintf(report, "screenshot: voxels before the switch by the generator's first struck: floor %u pixels luminance %.4f spread %.4f, hedge %u pixels luminance %.4f spread %.4f\n", sight.voxels[Struck.floor].count, sight.voxels[Struck.floor].mean(), sight.voxels[Struck.floor].spread(), sight.voxels[Struck.hedge].count, sight.voxels[Struck.hedge].mean(), sight.voxels[Struck.hedge].spread());
        }
        if (sight.far[Struck.floor].count > 0 && sight.far[Struck.hedge].count > 0 && sight.voxels[Struck.floor].count > 0 && sight.voxels[Struck.hedge].count > 0) {
            fprintf(report, "screenshot: by class across the switch: floor far field %.4f against voxels %.4f (ratio %.3f), hedge far field %.4f against voxels %.4f (ratio %.3f)\n", sight.far[Struck.floor].mean(), sight.voxels[Struck.floor].mean(), sight.far[Struck.floor].mean() / sight.voxels[Struck.floor].mean(), sight.far[Struck.hedge].mean(), sight.voxels[Struck.hedge].mean(), sight.far[Struck.hedge].mean() / sight.voxels[Struck.hedge].mean());
        }
        bool isMixMeasured = sight.pixels >= LEAST_SEAM_PIXELS && sight.predictedFar() > 0;
        if (isMixMeasured) {
            double mixRatio = sight.farSum / sight.pixels / sight.predictedFar();
            fprintf(report, "screenshot: far field past the switch %.4f against the voxels' class luminances at its footprints' own mix (floor %.3f hedge %.3f other %.3f) %.4f, ratio %.3f\n", sight.farSum / sight.pixels, sight.footprintShares[Struck.floor] / sight.pixels, sight.footprintShares[Struck.hedge] / sight.pixels, sight.footprintShares[Struck.other] / sight.pixels, sight.predictedFar(), mixRatio);
            fprintf(report, "screenshot: far field's spread between pixels %.4f against the spread of the voxels' class luminances at each pixel's footprint %.4f, ratio %.3f\n", sight.farSpread(), sight.predictedSpread(), sight.farSpread() / sight.predictedSpread());
            if (!(mixRatio > 1 - FAR_SEAM_TOLERANCE) || !(mixRatio < 1 + FAR_SEAM_TOLERANCE)) {
                matching = false;
            }
        }
        if (sight.besideHedge.count > 0 && sight.openFloor.count > 0) {
            fprintf(report, "screenshot: voxel floor within a block of a hedge %u pixels luminance %.4f, farther %u pixels luminance %.4f\n", sight.besideHedge.count, sight.besideHedge.mean(), sight.openFloor.count, sight.openFloor.mean());
        }
        Seam seam = farSeam(game.world, renderer.capture(), width, height, switchAt, cellLengthOf(game.world.graph.layout));
        foreach (region; 0 .. MOST_SHELL_REGIONS) {
            if (seam.voxels[region].count >= LEAST_SEAM_PIXELS && seam.far[region].count >= LEAST_SEAM_PIXELS) {
                double ratio = seam.far[region].mean() / seam.voxels[region].mean();
                double spreads = seam.far[region].cellSpread() / seam.voxels[region].cellSpread();
                fprintf(report, "screenshot: region %u across the switch at %.2f: voxels %u pixels luminance %.4f spread %.4f (a cell's %.4f), far field %u pixels luminance %.4f spread %.4f (a cell's %.4f), luminance ratio %.3f, cell spread ratio %.3f\n", region, switchAt, seam.voxels[region].count, seam.voxels[region].mean(), seam.voxels[region].spread(), seam.voxels[region].cellSpread(), seam.far[region].count, seam.far[region].mean(), seam.far[region].spread(), seam.far[region].cellSpread(), ratio, spreads);
                if (!isMixMeasured && (!(ratio > 1 - FAR_SEAM_TOLERANCE) || !(ratio < 1 + FAR_SEAM_TOLERANCE))) {
                    matching = false;
                }
            }
        }
        sight.release();
    }
    if (settled == ExitStatus.ok) {
        double switchAt = lampReach(cast(float) cellLengthOf(game.world.graph.layout), height, HALF_VERTICAL_FOV.value);
        size_t pixels = cast(size_t) width * height;
        ubyte[] zones = (cast(ubyte*) malloc(pixels))[0 .. pixels];
        if (game.world.graph.structures.blueprint.shell.exists) {
            zonesOf(game.world, width, height, switchAt, zones);
        } else {
            unzonedOf(width, height, zones);
        }
        Array!ubyte before;
        before.resize(pixels * 4);
        memcpy(before.ptr, renderer.capture().ptr, pixels * 4);
        Shimmer shimmer;
        Frame shape = frameOf(game.world, width, height);
        Array!ubyte older;
        older.resize(pixels * 4);
        NodeId olderNode = game.world.cameraPosition.node;
        Motion!double eyeOlder = eyeInNodeOf(game.world);
        foreach (step; 0 .. SHIMMER_FRAMES) {
            NodeId node = game.world.cameraPosition.node;
            Motion!double eyeBefore = eyeInNodeOf(game.world);
            game.step(FrameInput(Angle(SHIMMER_TURN), Angle(0), Flags!Key.init), Time(SHIMMER_SECONDS));
            frame.render();
            const(ubyte)[] after = renderer.capture()[0 .. pixels * 4];
            Motion!double eyeNow = eyeInNodeOf(game.world);
            if (game.world.cameraPosition.node == node) {
                addShimmer(shimmer, zones, shape, before.slice(), after, eyeBefore.inverse() * eyeNow);
                if (step > 0 && olderNode == node) {
                    addFlicker(shimmer, zones, shape, older.slice(), before.slice(), after, eyeOlder.inverse() * eyeNow, eyeBefore.inverse() * eyeNow);
                }
            } else {
                shimmer.skipped += 1;
            }
            memcpy(older.ptr, before.ptr, pixels * 4);
            olderNode = node;
            eyeOlder = eyeBefore;
            memcpy(before.ptr, after.ptr, pixels * 4);
        }
        older.release();
        fprintf(report, "screenshot: flicker, the second difference along each pixel's track over three frames: voxels %.5f over %u, far field %.5f over %u\n", shimmer.flicker[ZONE_VOXELS] / higherOf(shimmer.tracked[ZONE_VOXELS], 1u), shimmer.tracked[ZONE_VOXELS], shimmer.flicker[ZONE_FAR] / higherOf(shimmer.tracked[ZONE_FAR], 1u), shimmer.tracked[ZONE_FAR]);
        fprintf(report, "screenshot: shimmer turning %.4f rad a frame over %u frames (%u skipped, eye moved at most %.6f): voxels %.5f a pixel a frame explained by neither the turn nor the screen, %.5f unturned, over %u; far field %.5f, %.5f unturned, over %u\n", cast(double) SHIMMER_TURN, SHIMMER_FRAMES, shimmer.skipped, shimmer.moved, shimmer.change[ZONE_VOXELS] / higherOf(shimmer.pixels[ZONE_VOXELS], 1u), shimmer.raw[ZONE_VOXELS] / higherOf(shimmer.pixels[ZONE_VOXELS], 1u), shimmer.pixels[ZONE_VOXELS], shimmer.change[ZONE_FAR] / higherOf(shimmer.pixels[ZONE_FAR], 1u), shimmer.raw[ZONE_FAR] / higherOf(shimmer.pixels[ZONE_FAR], 1u), shimmer.pixels[ZONE_FAR]);
        before.release();
        free(zones.ptr);
    }
    frame.release();
    return exitStatus(written == ExitStatus.ok && settled == ExitStatus.ok && matching);
}

struct SettledFrame {
    Hud hud;
    Renderer* renderer;
    Game* game;
    FILE* report;
    Maybe!UiAction hovered;
    uint width;
    uint height;
    uint frames;

    static SettledFrame of(ref Renderer renderer, ref Game game, FILE* report, uint width, uint height) {
        SettledFrame frame;
        frame.renderer = &renderer;
        frame.game = &game;
        frame.report = report;
        frame.width = width;
        frame.height = height;
        return frame;
    }

    ExitStatus render() {
        ExitStatus settled = settleWorld(*game, report);
        hud.buildMarkers(*game);
        Controls shown = Controls.make();
        hud.build(*game, shown, width, height);
        if (hovered.exists) {
            size_t spot = 0;
            while (spot < hud.hotspots.length && !(hud.hotspots.ptr[spot].action.kind == hovered.value.kind && hud.hotspots.ptr[spot].action.index == hovered.value.index)) {
                spot += 1;
            }
            if (spot < hud.hotspots.length) {
                Box over = hud.hotspots.ptr[spot].box;
                hud.pointAt(over.x + over.w / 2, over.y + over.h / 2);
                hud.build(*game, shown, width, height);
            } else {
                fprintf(report, "screenshot: the view hovers over a control that is not on the screen\n");
            }
        }
        frames = drawSettled(*renderer, *game, hud);
        return settled;
    }

    void release() {
        hud.release();
    }
}

ExitStatus settleWorld(ref Game game, FILE* report) {
    while (!game.world.isWorldgenSettled()) {
        game.world.update(Pacing.unbudgeted);
        game.world.streamer.settle(game.world.graph);
    }
    StructureProblem grown = growthProblem(game.world.graph);
    if (grown.isPresent) {
        fprintf(report, "%s\n", grown.text.ptr);
    }
    return exitStatus(!grown.isPresent);
}

uint drawSettled(ref Renderer renderer, ref Game game, ref Hud hud) {
    renderer.hudVertices = hud.vertices.slice();
    renderer.markers = hud.markers.slice();
    renderer.atlas = &hud.atlas;
    renderer.beginFrame();
    renderer.render(game.world);
    uint frames = 1;
    while (renderer.meshBacklog() > 0) {
        game.world.joinAhead();
        renderer.beginFrame();
        renderer.render(game.world);
        frames += 1;
    }
    game.world.joinAhead();
    return frames;
}

ExitStatus renderReplay(Arguments arguments) {
    Maybe!(Array!ubyte) bytes = readFile(arguments.replayPath);
    CaptureHeader header;
    const(char)* problem = "cannot be read";
    if (bytes.exists) {
        problem = headerProblem(bytes.value.slice(), header);
    }
    ExitStatus status = ExitStatus.failed;
    if (problem !is null) {
        fprintf(stderr, "%s: the capture %s %s\n", arguments.program, arguments.replayPath, problem);
    } else {
        makeParentDirectories(arguments.filmPath);
        makeDirectory(arguments.filmPath);
        ExitStatus work(FILE* report, ref Renderer renderer) {
            return replayFrames(arguments, report, renderer, header, bytes.value.slice());
        }
        status = withOffscreen!work(arguments, header.width, header.height);
    }
    if (bytes.exists) {
        bytes.value.release();
    }
    return status;
}

ExitStatus replayFrames(Arguments arguments, FILE* report, ref Renderer renderer, CaptureHeader header, const(ubyte)[] bytes) {
    Game game = Game.make(Worldgen.makeDefault(), header.reach);
    game.comfort = header.comfort;
    game.world.renderRadius = header.renderRadius;
    game.supply = ChunkSupply.onDemand;
    Replay replay = Replay.of(&game, bytes);
    double elapsed = 0;
    double due = 0;
    uint written = 0;
    uint failures = 0;
    Advance advanced = replay.next();
    while (advanced == Advance.stepped) {
        elapsed += replay.dt.value;
        while (!(due > elapsed)) {
            if (settleWorld(game, report) != ExitStatus.ok) {
                failures += 1;
            }
            replay.hud.buildMarkers(game);
            replay.hud.build(game, replay.controls, replay.width, replay.height);
            drawSettled(renderer, game, replay.hud);
            char[PATH_CAPACITY] path;
            snprintf(path.ptr, path.length, "%s/frame%05u.png", arguments.filmPath, written);
            if (!writePng(path.ptr, header.width, header.height, renderer.capture())) {
                fprintf(report, "replay: could not write %s\n", path.ptr);
                failures += 1;
            }
            written += 1;
            due += REPLAY_FRAME_SECONDS;
        }
        advanced = replay.next();
    }
    if (advanced == Advance.failed) {
        fprintf(report, "replay: the capture %s\n", replay.problem.ptr);
        failures += 1;
    }
    fprintf(report, "replay: %u frames in %s\n", written, arguments.filmPath);
    replay.release();
    game.release();
    return exitStatus(failures == 0);
}

struct FilmRoll {
    SettledFrame frame;
    const(char)* directory;
    uint written;
    uint failures;
}

void filmFrame(ref Script script, void* context) {
    FilmRoll* roll = cast(FilmRoll*) context;
    ExitStatus settled = roll.frame.render();
    if (settled != ExitStatus.ok) {
        roll.failures += 1;
    }
    char[PATH_CAPACITY] path;
    snprintf(path.ptr, path.length, "%s/frame%05u.png", roll.directory, roll.written);
    ExitStatus written = exitStatus(writePng(path.ptr, FILM_WIDTH, FILM_HEIGHT, roll.frame.renderer.capture()));
    if (written != ExitStatus.ok) {
        fprintf(roll.frame.report, "film: could not write %s\n", path.ptr);
        roll.failures += 1;
    }
    roll.written += 1;
}

ExitStatus renderFilm(Arguments arguments) {
    makeParentDirectories(arguments.filmPath);
    makeDirectory(arguments.filmPath);
    ExitStatus work(FILE* report, ref Renderer renderer, ref Game game) {
        return filmShots(arguments, report, renderer, game);
    }
    return withOnDemandGame!work(arguments, FILM_WIDTH, FILM_HEIGHT);
}

ExitStatus filmShots(Arguments arguments, FILE* report, ref Renderer renderer, ref Game game) {
    FilmRoll roll = FilmRoll(SettledFrame.of(renderer, game, report, FILM_WIDTH, FILM_HEIGHT), arguments.filmPath);
    foreach (ref shot; arguments.film.shots) {
        size_t before = roll.written;
        Script script = Script.make(&game, report);
        script.camera = StepHook(&filmFrame, &roll);
        ExitStatus ran = script.run(shot.run);
        if (ran != ExitStatus.ok) {
            roll.failures += 1;
        }
        fprintf(report, "%.*s: %zu frames\n", cast(int) shot.name.length, shot.name.ptr, roll.written - before);
        fflush(report);
    }
    fprintf(report, "film: %u frames in %s\n", roll.written, arguments.filmPath);
    roll.frame.release();
    return exitStatus(roll.failures == 0);
}

struct RenderBreakdown {
    PhaseTimes fenceWait;
    PhaseTimes chunkUpdate;
    PhaseTimes gpuFrame;
    PhaseTimes gpuCull;

    void add(FrameTimes times) {
        fenceWait.add(times.fenceWaitMs);
        chunkUpdate.add(times.chunkUpdateMs);
        gpuFrame.add(times.gpu.frameMs);
        gpuCull.add(times.gpu.cullMs);
    }

    void print(FILE* report) const {
        fprintf(report, "  fence wait avg=%.2fms worst=%.2fms, chunk update avg=%.2fms worst=%.2fms\n", fenceWait.averageMs(), fenceWait.worstMs, chunkUpdate.averageMs(), chunkUpdate.worstMs);
        fprintf(report, "  gpu frame avg=%.2fms worst=%.2fms, gpu cull avg=%.3fms worst=%.3fms\n", gpuFrame.averageMs(), gpuFrame.worstMs, gpuCull.averageMs(), gpuCull.worstMs);
    }
}

ExitStatus benchLoad(Arguments arguments) {
    ExitStatus work(FILE* report, ref Renderer renderer) {
        return benchLoadWith(arguments, report, renderer);
    }
    return withOffscreen!work(arguments, cast(uint) arguments.benchWidth, cast(uint) arguments.benchHeight);
}

ExitStatus benchLoadWith(Arguments arguments, FILE* report, ref Renderer renderer) {
    ClientConfig config;
    Game game = Game.make(arguments.worldgen, config.reach);
    game.world.renderRadius = arguments.renderRadius;
    ExitStatus status = placedStatus(game, arguments);
    if (status == ExitStatus.ok && arguments.from !is null) {
        status = goTo(report, game, *arguments.from);
    }
    Sampler sampler;
    if (status == ExitStatus.ok) {
        if (arguments.profiling == Profiling.on) {
            sampler.start();
        }
        reportHangAfter(BENCH_TIME_LIMIT_SECONDS);
        measureLoad(report, renderer, game, arguments.detail);
        if (arguments.profiling == Profiling.on) {
            sampler.report(report, "load");
            sampler.start();
        }
        fflush(report);
        if (arguments.flightSpeed > 0) {
            game.character.noclipSpeed = Speed(arguments.flightSpeed);
        }
        measureFlight(report, renderer, game, arguments.detail, cast(uint) arguments.flightLegs);
        if (arguments.profiling == Profiling.on) {
            sampler.report(report, "flight");
            sampler.start();
        }
        measureSettle(report, renderer, game, arguments.detail);
        if (arguments.profiling == Profiling.on) {
            sampler.report(report, "settle");
        }
    }
    sampler.release();
    if (status == ExitStatus.ok) {
        status = grownStatus(game, arguments);
    }
    game.release();
    return status;
}

ExitStatus goTo(FILE* report, ref Game game, ref const NamedScript place) {
    game.supply = ChunkSupply.onDemand;
    double start = nowSeconds();
    Script script = Script.make(&game, report);
    ExitStatus status = script.run(place.run);
    fprintf(report, "went to %.*s in %.2fs, which grew %zu brushes\n", cast(int) place.name.length, place.name.ptr, nowSeconds() - start, game.world.graph.structures.blueprint.placed.brushes.length);
    game.supply = ChunkSupply.streamed;
    return status;
}

ExitStatus placedStatus(ref Game game, Arguments arguments) {
    StructureProblem problem = game.placeStructure();
    if (problem.isPresent) {
        StartupError(null, problem.text.ptr, null).report(arguments.program);
    }
    return exitStatus(!problem.isPresent);
}

ExitStatus grownStatus(ref const Game game, Arguments arguments) {
    StructureProblem problem = growthProblem(game.world.graph);
    if (problem.isPresent) {
        StartupError(null, problem.text.ptr, null).report(arguments.program);
    }
    return exitStatus(!problem.isPresent);
}

uint reachedBy(Maybe!uint seen, uint lastFrame) {
    if (seen.exists) {
        return seen.value;
    } else {
        return lastFrame;
    }
}

void measureLoad(FILE* report, ref Renderer renderer, ref Game game, Detail detail) {
    PhaseTimes step;
    PhaseTimes render;
    PhaseTimes frame;
    RenderBreakdown breakdown;
    uint frames = 0;
    Maybe!uint nearbyFrame;
    Maybe!uint generatedFrame;
    game.world.phases = StepPhases.init;
    PhaseTimes stepCpu;
    double start = nowSeconds();
    do {
        double frameStart = nowSeconds();
        double cpuStart = threadCpuMilliseconds();
        game.step(FrameInput.init, Time(cast(float) BENCH_FRAME_SECONDS));
        stepCpu.add(threadCpuMilliseconds() - cpuStart);
        double stepped = nowSeconds();
        renderer.beginFrame();
        renderer.render(game.world);
        double rendered = nowSeconds();
        step.add((stepped - frameStart) * MILLISECONDS_PER_SECOND);
        render.add((rendered - stepped) * MILLISECONDS_PER_SECOND);
        frame.add((rendered - frameStart) * MILLISECONDS_PER_SECOND);
        breakdown.add(renderer.frameTimes);
        frames += 1;
        if (!nearbyFrame.exists && game.world.nearbyStage != NearbyStage.initial) {
            nearbyFrame = Maybe!uint.of(frames);
        }
        if (!generatedFrame.exists && game.world.isWorldgenSettled()) {
            generatedFrame = Maybe!uint.of(frames);
        }
        if (frames % BENCH_PROGRESS_FRAMES == 0) {
            fprintf(report, "loading: frame %u at %.1fs, nearby %zu nodes, %u chunks in flight, %u meshes queued\n", frames, nowSeconds() - start, game.world.cachedNodes.length, game.world.streamer.inFlight, renderer.meshBacklog());
            fflush(report);
        }
        pauseUntilFrameEnd(game.world, frameStart);
    } while (renderer.meshBacklog() > 0 || !game.world.isWorldgenSettled());
    double elapsed = nowSeconds() - start;
    uint dense = 0;
    foreach (index; 0 .. cast(size_t) game.world.graph.chunks.blockCount * CORNER_COUNT) {
        if (!game.world.graph.chunks.records.at(index).voxels.isUniform()) {
            dense += 1;
        }
    }
    fprintf(report, "bench-load frames=%u wall=%.2fs nodes=%u dense_chunks=%u meshed=%u faces=%u\n", frames, elapsed, game.world.graph.slotCount, dense, renderer.meshes.meshedChunks, renderer.meshes.allocator.used());
    fprintf(report, "nearby set complete at frame %u, worldgen settled at frame %u, meshing done at frame %u\n", reachedBy(nearbyFrame, frames), reachedBy(generatedFrame, frames), frames);
    checkMeshes(report, renderer, game.world.graph);
    printMemory(report, game.world);
    final switch (detail) {
        case Detail.full:
            printMemoryParts(report, game.world, renderer);
            printShells(report, game.world, renderer);
            printWorldStats(report, game.world);
            break;
        case Detail.brief:
            printTileCounts(report, game.world);
            break;
    }
    fprintf(report, "frame avg=%.2fms worst=%.2fms\n", frame.averageMs(), frame.worstMs);
    fprintf(report, "step avg=%.2fms worst=%.2fms, of which main thread cpu avg=%.2fms\n", step.averageMs(), step.worstMs, stepCpu.averageMs());
    fprintf(report, "render avg=%.2fms worst=%.2fms\n", render.averageMs(), render.worstMs);
    breakdown.print(report);
}

void checkMeshes(FILE* report, ref const Renderer renderer, ref const Graph graph) {
    Mesher mesher;
    mesher.setup(graph.layout.dimension);
    uint checked = 0;
    uint stale = 0;
    uint lacking = 0;
    foreach (slot; 0 .. graph.slotCount) {
        if (graph.isLive(slot) && graph.chunks.has(slot)) {
            foreach (index; 0 .. CORNER_COUNT) {
                ChunkSlot chunk = ChunkSlot(slot, cast(Corner) index);
                if (graph.chunks.at(chunk).state == ChunkState.populated && !graph.isBesideDropped(chunk)) {
                    size_t expected = 0;
                    if (graph.needsMesh(chunk)) {
                        expected = mesher.mesh(graph, chunk, Lighting.lit, renderer.meshes.levelOf(graph.chunks.blockOf(slot), chunk.corner)).quads.length;
                    }
                    uint drawn = renderer.meshes.faceCountOf(graph.chunks.blockOf(slot), chunk.corner);
                    checked += 1;
                    if (drawn < expected) {
                        if (lacking < STALE_MESHES_SHOWN) {
                            fprintf(report, "  stale mesh: slot %u corner %u draws %u faces, should draw %zu\n", slot, index, drawn, expected);
                        }
                        lacking += 1;
                        stale += 1;
                    } else if (drawn > expected) {
                        if (stale - lacking < STALE_MESHES_SHOWN) {
                            fprintf(report, "  stale mesh: slot %u corner %u draws %u faces, should draw %zu\n", slot, index, drawn, expected);
                        }
                        stale += 1;
                    }
                }
            }
        }
    }
    fprintf(report, "meshes checked=%u stale=%u, of which %u draw fewer faces than they should\n", checked, stale, lacking);
    mesher.release();
}

bool isSettledSolid(const(Chunk)* chunk) {
    return chunk.state == ChunkState.populated && chunk.voxels.isOpaqueFill() && !chunk.isEdited && !chunk.isQueued;
}

bool isBesideDropped(ref const Graph graph, ChunkSlot chunk) {
    foreach (direction; DIRECTIONS) {
        Maybe!ChunkSlot neighbor = graph.chunkNeighborSlot(chunk, direction);
        if (neighbor.exists && graph.chunks.at(neighbor.value).state == ChunkState.dropped) {
            return true;
        }
    }
    return false;
}

void measureFlight(FILE* report, ref Renderer renderer, ref Game game, Detail detail, uint legs) {
    game.mode = MovementMode.noclip;
    uint late = 0;
    foreach (leg; 0 .. legs) {
        fprintf(report, "flight leg %u from depth %u, %.2f above the ground:\n", leg + 1, game.world.graph.depthOf(game.world.graph.slotOf(game.characterState.position.node).value), cast(double) game.altitude.value);
        late += measureLeg(report, renderer, game, detail);
        printMemory(report, game.world);
        printTileCounts(report, game.world);
        printStuckTiles(report, game.world);
        fflush(report);
    }
    fprintf(report, "flight: %u of %u frames over %.1fms\n", late, legs * BENCH_MOVE_FRAMES, FRAME_DEADLINE_MS);
}

void settleFrame(ref Renderer renderer, ref Game game) {
    double frameStart = nowSeconds();
    game.step(FrameInput.init, Time(cast(float) BENCH_FRAME_SECONDS));
    renderer.beginFrame();
    renderer.render(game.world);
    pauseUntilFrameEnd(game.world, frameStart);
}

void measureSettle(FILE* report, ref Renderer renderer, ref Game game, Detail detail) {
    settleFrame(renderer, game);
    uint frames = 1;
    while (frames < BENCH_SETTLE_FRAMES && (renderer.meshBacklog() > 0 || !game.world.isWorldgenSettled())) {
        settleFrame(renderer, game);
        frames += 1;
    }
    LoadedAround around;
    around.count(game.world);
    fprintf(report, "stopped after the flight for %u frames (at most %u): %s, nearby %zu nodes reaching %.2f\n", frames, BENCH_SETTLE_FRAMES, textFor(game.world.isWorldgenSettled(), "settled", "still loading"), game.world.cachedNodes.length, cast(double)(game.world.loadRadius() - game.world.radiusCut));
    around.print(report);
    around.release();
    checkMeshes(report, renderer, game.world.graph);
    printMemory(report, game.world);
    if (detail == Detail.full) {
        printMemoryParts(report, game.world, renderer);
        printShells(report, game.world, renderer);
    }
}

enum Shortfall : ubyte {
    generating,
    building,
    unscanned,
    scanned,
    unlisted,
    unmade,
    buried,
}

struct LoadedAround {
    Array!NearbyNode queue;
    Array!uint seen;
    uint generation;
    ulong[CENSUS_RADII.length] total;
    Maybe!uint[CENSUS_RADII.length] least;
    ulong[Shortfall.max + 1] missed;
    uint samples;

    void count(ref const LocalWorld world) {
        const(Graph)* graph = &world.graph;
        generation += 1;
        if (seen.length < graph.slotCount) {
            seen.resize(graph.slotCount);
        }
        Point!float eye = world.cameraPosition.local * Point!float.origin();
        float nodeReach = coshf(CENSUS_RADII[$ - 1] + NODE_RADIUS + CUBE_RADIUS);
        float outer = coshf(CENSUS_RADII[$ - 1]);
        float[CENSUS_RADII.length] within;
        foreach (radius, distance; CENSUS_RADII) {
            within[radius] = coshf(distance);
        }
        uint[CENSUS_RADII.length] loaded;
        queue.clear();
        uint first = graph.slotOf(world.cameraPosition.node).value;
        queue.append(NearbyNode(Motion!float.identity(), first));
        seen.ptr[first] = generation;
        size_t head = 0;
        while (head < queue.length) {
            NearbyNode current = queue.ptr[head];
            head += 1;
            Shortfall waiting = Shortfall.unlisted;
            if (graph.structures.at(current.slot).isBuildingQueued) {
                waiting = Shortfall.building;
            } else if (world.nearby[world.published].indexOf(current.slot).exists) {
                waiting = Shortfall.scanned;
                if (world.streamer.isScanPending(current.slot)) {
                    waiting = Shortfall.unscanned;
                }
            }
            foreach (index; 0 .. CORNER_COUNT) {
                Corner corner = cast(Corner) index;
                ChunkState state = graph.chunks.at(ChunkSlot(current.slot, corner)).state;
                float product = eye.coshDistance(current.transform * corner.cubeCenter);
                foreach (radius, threshold; within) {
                    if (isResident(state) && !(product > threshold)) {
                        loaded[radius] += 1;
                    }
                }
                if (!isResident(state) && !(product > outer)) {
                    Shortfall reason = waiting;
                    if (state == ChunkState.generating) {
                        reason = Shortfall.generating;
                    } else if (graph.nodeAt(current.slot).content == NodeContent.deep) {
                        reason = Shortfall.buried;
                    }
                    missed[reason] += 1;
                }
            }
            foreach (index; 0 .. FACE_COUNT) {
                Face face = cast(Face) index;
                MaybeIndex!uint neighbor = graph.neighborSlot(current.slot, face);
                Motion!float transform = current.transform * face.mirror;
                if (!neighbor.exists && bsf(childParentFaces(graph.nodeAt(current.slot).parentFaces, face)) == index) {
                    foreach (corner; 0 .. CORNER_COUNT) {
                        if (!(eye.coshDistance(transform * (cast(Corner) corner).cubeCenter) > outer)) {
                            missed[Shortfall.unmade] += 1;
                        }
                    }
                } else if (neighbor.exists && seen.ptr[neighbor.value] != generation && !(eye.coshDistance(transform * Point!float.origin()) > nodeReach)) {
                    seen.ptr[neighbor.value] = generation;
                    queue.append(NearbyNode(transform, neighbor.value));
                }
            }
        }
        foreach (radius; 0 .. CENSUS_RADII.length) {
            total[radius] += loaded[radius];
            if (!least[radius].exists || loaded[radius] < least[radius].value) {
                least[radius] = Maybe!uint.of(loaded[radius]);
            }
        }
        samples += 1;
    }

    void print(FILE* report) const {
        fprintf(report, "  chunks loaded around the camera:");
        foreach (radius, distance; CENSUS_RADII) {
            fprintf(report, " within %.0f avg %.0f least %u", cast(double) distance, cast(double) total[radius] / samples, least[radius].value);
        }
        fprintf(report, "\n  not loaded within %.0f avg:", cast(double) CENSUS_RADII[$ - 1]);
        foreach (kind, name; ENUM_NAMES!Shortfall) {
            fprintf(report, " %.*s %.0f", cast(int) name.length, name.ptr, cast(double) missed[kind] / samples);
        }
        fprintf(report, "\n");
    }

    void release() {
        queue.release();
        seen.release();
    }
}

struct SlowFrames {
    uint count;
    uint shown;

    void note(FILE* report, uint frame, double stepMs, double renderMs, ref const LocalWorld world, NearbyStats before, FrameTimes times, Detail detail) {
        if (stepMs + renderMs > FRAME_DEADLINE_MS) {
            count += 1;
            if (detail == Detail.full && shown < SLOW_FRAMES_SHOWN) {
                const(StepPhases)* phases = &world.phases;
                double phased = phases.paint.lastMs + phases.nearby.lastMs + phases.streamer.lastMs + phases.evict.lastMs;
                fprintf(report, "  slow frame %u: %.1fms, step %.1f (paint ahead %.1f, nearby %.1f, streamer %.1f, evict %.1f, the rest %.1f), render %.1f (chunk update %.1f)%s%s%s\n", frame, stepMs + renderMs, stepMs, phases.paint.lastMs, phases.nearby.lastMs, phases.streamer.lastMs, phases.evict.lastMs, stepMs - phased, renderMs, times.chunkUpdateMs, textFor(world.nearbyStats.rebases != before.rebases, " rebased", ""), textFor(world.nearbyStats.publishes != before.publishes, " published", ""), textFor(world.nearbyStats.grown != before.grown, " started a rebuild", ""));
                shown += 1;
            }
        }
    }
}

uint measureLeg(FILE* report, ref Renderer renderer, ref Game game, Detail detail) {
    PhaseTimes moving;
    PhaseTimes movingStep;
    PhaseTimes movingRender;
    RenderBreakdown breakdown;
    LoadedAround around;
    SlowFrames slow;
    uint backloggedFrames = 0;
    FrameInput forward;
    forward.held.set(Key.forward);
    game.world.phases = StepPhases.init;
    PhaseTimes stepCpu;
    NearbyStats start = game.world.nearbyStats;
    foreach (frame; 0 .. BENCH_MOVE_FRAMES) {
        double frameStart = nowSeconds();
        double cpuStart = threadCpuMilliseconds();
        NearbyStats before = game.world.nearbyStats;
        game.step(forward, Time(cast(float) BENCH_FRAME_SECONDS));
        stepCpu.add(threadCpuMilliseconds() - cpuStart);
        double stepped = nowSeconds();
        renderer.beginFrame();
        renderer.render(game.world);
        double rendered = nowSeconds();
        moving.add((rendered - frameStart) * MILLISECONDS_PER_SECOND);
        movingStep.add((stepped - frameStart) * MILLISECONDS_PER_SECOND);
        movingRender.add((rendered - stepped) * MILLISECONDS_PER_SECOND);
        slow.note(report, frame, (stepped - frameStart) * MILLISECONDS_PER_SECOND, (rendered - stepped) * MILLISECONDS_PER_SECOND, game.world, before, renderer.frameTimes, detail);
        breakdown.add(renderer.frameTimes);
        if (renderer.meshBacklog() > 0 || !game.world.isWorldgenSettled()) {
            backloggedFrames += 1;
        }
        paceFrame(game.world, frameStart);
        if (frame % CENSUS_INTERVAL == 0) {
            around.count(game.world);
        }
        sleepUntilFrameEnd(frameStart);
    }
    fprintf(report, "moving noclip: frame avg=%.2fms worst=%.2fms, %u of %u frames with loading pending, %u over %.1fms\n", moving.averageMs(), moving.worstMs, backloggedFrames, BENCH_MOVE_FRAMES, slow.count, FRAME_DEADLINE_MS);
    if (detail == Detail.full) {
        fprintf(report, "moving step avg=%.2fms worst=%.2fms (main thread cpu avg=%.2fms), render avg=%.2fms worst=%.2fms\n", movingStep.averageMs(), movingStep.worstMs, stepCpu.averageMs(), movingRender.averageMs(), movingRender.worstMs);
        around.print(report);
        printRebuilds(report, start, game.world.nearbyStats);
        breakdown.print(report);
        fprintf(report, "  drawable chunks %u, %zu of them waiting for their node\n", renderer.meshes.drawableCount, renderer.meshes.unlisted.length);
        printMemory(report, game.world);
        printWorldStats(report, game.world);
    }
    around.release();
    return slow.count;
}

void printRebuilds(FILE* report, NearbyStats start, NearbyStats end) {
    uint rebuilt = end.publishes - end.recoveries - end.abandons - (start.publishes - start.recoveries - start.abandons);
    uint abandoned = end.abandons - start.abandons;
    if (rebuilt == 0) {
        fprintf(report, "  no rebuild published, %u abandoned, %u frames pending and %.0fms of nearby time\n", abandoned, end.pendingFrames - start.pendingFrames, end.slicedMilliseconds - start.slicedMilliseconds);
    } else {
        fprintf(report, "  rebuilds published %u and abandoned %u, each published one %.0f frames pending and %.1fms of nearby time while the camera moved %.2f\n", rebuilt, abandoned, cast(double)(end.pendingFrames - start.pendingFrames) / rebuilt, (end.slicedMilliseconds - start.slicedMilliseconds) / rebuilt, (end.pendingTravel - start.pendingTravel) / rebuilt);
    }
}

enum Holding : ubyte {
    routed,
    unfinished,
    otherTouch,
}

void printStuckTiles(FILE* report, ref const LocalWorld world) {
    const(Graph)* graph = &world.graph;
    const(Blueprint)* blueprint = &graph.structures.blueprint;
    uint[Holding.max + 1] held;
    uint stuck = 0;
    foreach (tile; blueprint.droppedTiles.slice()) {
        Maybe!Holding why;
        if (blueprint.tiles.ptr[tile].isRouted) {
            why = Maybe!Holding.of(Holding.routed);
        }
        foreach (edge; blueprint.tiles.ptr[tile].edges.slice()) {
            const(EdgeRecord)* record = blueprint.touchedEdges.find(edge);
            foreach (index, node; record.nodes) {
                MaybeIndex!uint slot = graph.slotOf(node);
                if (!why.exists && slot.exists) {
                    if (!graph.structures.at(slot.value).isFinished) {
                        why = Maybe!Holding.of(Holding.unfinished);
                    } else if (!(*graph).holdsTouch(slot.value, record.touches[index])) {
                        why = Maybe!Holding.of(Holding.otherTouch);
                    }
                }
            }
        }
        if (why.exists) {
            stuck += 1;
            held[why.value] += 1;
        }
    }
    fprintf(report, "dropped tiles %zu, %u held, by the first condition that keeps them:", blueprint.droppedTiles.length, stuck);
    foreach (kind, name; ENUM_NAMES!Holding) {
        fprintf(report, " %.*s %u", cast(int) name.length, name.ptr, held[kind]);
    }
    fprintf(report, "\n");
}

void printTileCounts(FILE* report, ref const LocalWorld world) {
    TileCounts tiles = tileCounts(world.graph);
    fprintf(report, "tiles painted ahead on all threads %u, painted when needed %u; because a thread could not see enough, %u tiles painted a second time and %u nodes put off while planning; %u grown structures waiting for someone to come near\n", tiles.prepared, tiles.fallback, tiles.repainted, tiles.replanned, tiles.sprouts);}

void printWorldStats(FILE* report, ref const LocalWorld world) {
    fprintf(report, "evicted %u nodes, dropped %u far chunks and %u tiles, forgot %u tiles\n", world.evictor.evicted, world.evictor.dropped, world.evictor.droppedTiles, world.evictor.forgottenTiles);
    fprintf(report, "step phases avg/worst: paint ahead %.2f/%.2fms ", world.phases.paint.averageMs(), world.phases.paint.worstMs);
    fprintf(report, "nearby %.2f/%.2fms (cpu %.2f) ", world.phases.nearby.averageMs(), world.phases.nearby.worstMs, world.phases.nearbyCpu.averageMs());
    fprintf(report, "streamer %.2f/%.2fms (cpu %.2f) ", world.phases.streamer.averageMs(), world.phases.streamer.worstMs, world.phases.streamerCpu.averageMs());
    fprintf(report, "evict %.2f/%.2fms\n", world.phases.evict.averageMs(), world.phases.evict.worstMs);
    fprintf(report, "parallel jobs %u, main waited %.0fms for other threads to finish them\n", world.streamer.pool.runs, world.streamer.pool.waitedMs);
    printTileCounts(report, world);
    fprintf(report, "nearby %zu nodes, %u published, %u recoveries (%.0fms), %.0fms sliced\n", world.cachedNodes.length, world.nearbyStats.publishes, world.nearbyStats.recoveries, world.nearbyStats.recoveryMilliseconds, world.nearbyStats.slicedMilliseconds);
    fprintf(report, "nearby sets grown from the last %u, keeping %zu nodes as they were and expanding %zu again; %u moved to the camera\n", world.nearbyStats.grown, world.nearby[0].keptNodes + world.nearby[1].keptNodes, world.nearby[0].reexpandedNodes + world.nearby[1].reexpandedNodes, world.nearbyStats.rebases);
    fprintf(report, "nearby rebuilds narrowed after the camera outran them %u, abandoned for a fresh set at the camera %u, now reaching %.2f of %.2f\n", world.nearbyStats.narrowings, world.nearbyStats.abandons, cast(double)(world.loadRadius() - world.radiusCut), cast(double) world.loadRadius());
}

void printMemory(FILE* report, ref const LocalWorld world) {
    const(Graph)* graph = &world.graph;
    size_t buildings = 0;
    size_t buildingBytes = 0;
    size_t holding = 0;
    size_t unknownHorospheres = 0;
    size_t stated = 0;
    size_t touched = 0;
    size_t referenced = 0;
    size_t parents = 0;
    size_t recent = 0;
    foreach (slot; 0 .. graph.slotCount) {
        const(Node)* node = graph.nodeAt(slot);
        const(Building)* building = graph.structures.buildingAt(slot);
        if (building !is null) {
            buildings += 1;
            buildingBytes += building.paintBytes();
        }
        if (graph.chunks.has(slot)) {
            holding += 1;
            if (!graph.horospheres.hasHorospheresAt(slot)) {
                unknownHorospheres += 1;
            }
        }
        if (node.hasState) {
            stated += 1;
        }
        if (graph.structures.touchesAt(slot).length > 0) {
            touched += 1;
        }
        if (node.references > 0) {
            referenced += 1;
        }
        if (node.liveChildren > 0) {
            parents += 1;
        }
        if (slot < world.evictor.recent.count && world.evictor.recent.has(slot)) {
            recent += 1;
        }
    }
    size_t denseBytes = 0;
    foreach (index; 0 .. cast(size_t) graph.chunks.blockCount * CORNER_COUNT) {
        if (!graph.chunks.records.at(index).voxels.isUniform()) {
            denseBytes += cellCount(graph.layout.dimension) * Material.sizeof;
        }
    }
    size_t liveHorospheres = 0;
    size_t tiledHorospheres = 0;
    foreach (ref horosphere; graph.horospheres.horospheres.slice()) {
        if (horosphere.stage != HorosphereStage.free) {
            liveHorospheres += 1;
        }
        if (horosphere.tiles > 0) {
            tiledHorospheres += 1;
        }
    }
    fprintf(report, "horospheres live=%zu with tiles=%zu\n", liveHorospheres, tiledHorospheres);
    size_t solidBlocks = 0;
    foreach (slot; 0 .. graph.slotCount) {
        if (graph.isLive(slot) && graph.chunks.has(slot)) {
            uint corner = 0;
            while (corner < CORNER_COUNT && isSettledSolid(graph.chunks.at(ChunkSlot(slot, cast(Corner) corner)))) {
                corner += 1;
            }
            if (corner == CORNER_COUNT) {
                solidBlocks += 1;
            }
        }
    }
    fprintf(report, "chunk blocks whose chunks are all settled and filled with something opaque: %zu\n", solidBlocks);
    fprintf(report, "nodes holding chunks=%zu (horospheres never stored %zu) with state=%zu, structure-touched=%zu referenced=%zu with children=%zu recent=%zu\n", holding, unknownHorospheres, stated, touched, referenced, parents, recent);
    size_t nodeBytes = cast(size_t) graph.slotCount * (Node.sizeof + NodeState.sizeof + NodeStructure.sizeof + NodeHorospheres.sizeof + NodeRises.sizeof + uint.sizeof);
    size_t chunkBytes = cast(size_t) graph.chunks.blockCount * CORNER_COUNT * Chunk.sizeof;
    HeapBytes heap = heapBytes();
    fprintf(report, "memory: rss now=%zuMB peak=%zuMB, malloc in use %zuMB and free but held %zuMB, nodes=%u of %u slots (%zuMB), %u chunk blocks (%zuMB) buildings=%zu (%zuMB) dense voxels %zuMB\n", residentBytes() / BYTES_PER_MEGABYTE, peakResidentBytes() / BYTES_PER_MEGABYTE, heap.used / BYTES_PER_MEGABYTE, heap.held / BYTES_PER_MEGABYTE, graph.liveCount, graph.slotCount, nodeBytes / BYTES_PER_MEGABYTE, graph.chunks.blockCount, chunkBytes / BYTES_PER_MEGABYTE, buildings, buildingBytes / BYTES_PER_MEGABYTE, denseBytes / BYTES_PER_MEGABYTE);
    const(Blueprint)* blueprint = &graph.structures.blueprint;
    size_t brushBytes = bytesIn(blueprint.placed.brushes) + bytesIn(blueprint.placed.rhythms) + bytesIn(blueprint.placed.runs);
    foreach (ref tile; blueprint.tiles.slice()) {
        brushBytes += bytesIn(tile.painted.brushes) + bytesIn(tile.painted.rhythms) + bytesIn(tile.painted.runs);
    }
    size_t runBytes = 0;
    foreach (ref listed; blueprint.runsOn.slice()) {
        runBytes += listed.capacity * RunRef.sizeof;
    }
    fprintf(report, "blueprint: %zu lines (%zu free), %zu brushes (%zuMB, line runs %zuMB), %zu edges, tiles %zu live %zu dropped %zu free, %u painted again\n", blueprint.lines.length, blueprint.freeLines.length, blueprint.brushTotal(), brushBytes / BYTES_PER_MEGABYTE, runBytes / BYTES_PER_MEGABYTE, blueprint.edgeCount(), blueprint.liveTiles.length, blueprint.droppedTiles.length, blueprint.freeTiles.length, blueprint.restoredTiles);
}

size_t bytesIn(T)(ref const Array!T array) {
    return array.capacity * T.sizeof;
}

size_t bytesIn(K, V)(ref const HashMap!(K, V) map) {
    return (map.current.capacity + map.previous.capacity) * (HashSlot!(K, V).sizeof + 1);
}

size_t bytesIn(T)(ref const Slab!T slab) {
    size_t blocks = 0;
    foreach (block; slab.blocks.slice()) {
        if (block !is null) {
            blocks += 1;
        }
    }
    return blocks * SLAB_SIZE * T.sizeof + bytesIn(slab.blocks) + bytesIn(slab.noted);
}

size_t bytesIn(T)(ref const RunPool!T pool) {
    size_t bytes = bytesIn(pool.items);
    foreach (ref list; pool.free) {
        bytes += bytesIn(list);
    }
    return bytes;
}

size_t bytesIn(T)(ref const ConcurrentQueue!T queue) {
    return (queue.mask + 1) * QueueCell!T.sizeof;
}

size_t bytesIn(T)(ref const WorkHeap!T heap) {
    return bytesIn(heap.entries) + bytesIn(heap.items) + bytesIn(heap.spare);
}

size_t bytesIn(ref const NearbyScratch scratch) {
    size_t bytes = bytesIn(scratch.nodes) + bytesIn(scratch.collected) + bytesIn(scratch.candidates) + bytesIn(scratch.kinds) + bytesIn(scratch.blocks) + bytesIn(scratch.around) + bytesIn(scratch.chain) + bytesIn(scratch.claimed) + bytesIn(scratch.rederived.words) + bytesIn(scratch.derived) + bytesIn(scratch.outputs);
    foreach (ref batch; scratch.derived.slice()) {
        bytes += bytesIn(batch);
    }
    foreach (ref output; scratch.outputs.slice()) {
        bytes += bytesIn(output.found) + bytesIn(output.unknown) + bytesIn(output.missing);
    }
    return bytes + bytesIn(scratch.serial.found) + bytesIn(scratch.serial.unknown) + bytesIn(scratch.serial.missing);
}

size_t bytesIn(ref const GraphView view) {
    return bytesIn(view.nodes) + bytesIn(view.wanted) + bytesIn(view.wantedPaths) + bytesIn(view.virtualIds) + bytesIn(view.missingChildren) + bytesIn(view.statesOfSlots) + bytesIn(view.refs) + bytesIn(view.refsOfNodes) + bytesIn(view.risingFound) + bytesIn(view.rising) + bytesIn(view.choices) + bytesIn(view.storedSlots) + bytesIn(view.risingKeys) + bytesIn(view.choiceKeys);
}

size_t bytesIn(ref const TileWork work) {
    size_t bytes = bytesIn(work.hosts) + bytesIn(work.tasks) + bytesIn(work.paths) + bytesIn(work.outputOf) + bytesIn(work.lineIndices) + bytesIn(work.covered) + bytesIn(work.planning) + bytesIn(work.blocked) + bytesIn(work.taskOf);
    foreach (host; work.hosts.slice()) {
        const(TilePainter)* painter = &host.painter;
        const(PlanOutputs)* plan = &host.plan;
        bytes += TileHost.sizeof + bytesIn(painter.known) + bytesIn(painter.lines) + bytesIn(painter.brushes) + bytesIn(painter.touches) + bytesIn(painter.stops) + bytesIn(painter.strokes) + bytesIn(painter.paths) + bytesIn(painter.outputs);
        bytes += bytesIn(plan.tiles) + bytesIn(plan.paths) + bytesIn(plan.results) + bytesIn(plan.usedRecords) + bytesIn(plan.measures);
    }
    return bytes;
}

size_t megabytes(size_t bytes) {
    return bytes / BYTES_PER_MEGABYTE;
}

void printMemoryParts(FILE* report, ref const LocalWorld world, ref const Renderer renderer) {
    const(Graph)* graph = &world.graph;
    const(StructureStore)* structures = &graph.structures;
    const(Horospheres)* horospheres = &graph.horospheres;
    const(Blueprint)* blueprint = &structures.blueprint;
    size_t perSlot = bytesIn(graph.nodes) + bytesIn(graph.states) + bytesIn(structures.nodes) + bytesIn(horospheres.nodes) + bytesIn(horospheres.rises) + bytesIn(graph.chunks.blocks);
    size_t denseBytes = 0;
    foreach (index; 0 .. cast(size_t) graph.chunks.blockCount * CORNER_COUNT) {
        if (!graph.chunks.records.at(index).voxels.isUniform()) {
            denseBytes += cellCount(graph.layout.dimension) * Material.sizeof;
        }
    }
    fprintf(report, "memory by part (MB):\n");
    fprintf(report, "  graph: per-slot records %zu, id map %zu, free slots %zu, chunk records %zu, dense voxels %zu, chunk queues %zu\n", megabytes(perSlot), megabytes(bytesIn(graph.slots)), megabytes(bytesIn(graph.freeSlots.words) + bytesIn(graph.freeSlots.summary)), megabytes(bytesIn(graph.chunks.records)), megabytes(denseBytes), megabytes(bytesIn(graph.chunks.changed) + bytesIn(graph.chunks.restores)));
    size_t reachBytes = bytesIn(structures.strokes.lists) + bytesIn(structures.strokes.reaches) + bytesIn(structures.strokes.freeLists) + bytesIn(structures.strokes.found) + bytesIn(structures.strokes.walk.visits) + bytesIn(structures.strokes.walk.seen);
    foreach (ref list; structures.strokes.reaches.slice()) {
        reachBytes += bytesIn(list);
    }
    size_t buildingBytes = bytesIn(structures.buildings) + bytesIn(structures.freeBuildings);
    size_t builtStrokeBytes = 0;
    foreach (slot; 0 .. graph.slotCount) {
        const(Building)* building = structures.buildingAt(slot);
        if (building !is null) {
            buildingBytes += building.paintBytes() + bytesIn(building.materials);
            builtStrokeBytes += bytesIn(building.strokes);
        }
    }
    size_t brushBytes = bytesIn(blueprint.placed.brushes) + bytesIn(blueprint.placed.runs);
    size_t paintedStrokeBytes = bytesIn(blueprint.placed.strokes) + bytesIn(blueprint.placed.strokeRuns) + bytesIn(blueprint.placed.reached);
    size_t recordBytes = bytesIn(blueprint.tiles) + bytesIn(blueprint.liveTiles) + bytesIn(blueprint.droppedTiles) + bytesIn(blueprint.freeTiles);
    foreach (ref tile; blueprint.tiles.slice()) {
        brushBytes += bytesIn(tile.painted.brushes) + bytesIn(tile.painted.runs);
        paintedStrokeBytes += bytesIn(tile.painted.strokes) + bytesIn(tile.painted.strokeRuns) + bytesIn(tile.painted.reached);
        recordBytes += bytesIn(tile.edges);
    }
    size_t pendingBytes = bytesIn(structures.pending) + bytesIn(structures.pendingTouches);
    fprintf(report, "  structures: touches %zu, pending touches %zu, tiled faces %zu, buildings %zu; strokes in tiles %zu, reach index %zu, in buildings %zu\n", megabytes(bytesIn(structures.touches)), megabytes(pendingBytes), megabytes(bytesIn(structures.tiledFaces)), megabytes(buildingBytes), megabytes(paintedStrokeBytes), megabytes(reachBytes), megabytes(builtStrokeBytes));
    size_t runBytes = bytesIn(blueprint.runsOn);
    foreach (ref listed; blueprint.runsOn.slice()) {
        runBytes += bytesIn(listed);
    }
    fprintf(report, "  blueprint: brushes %zu, runs on lines %zu, lines %zu, tiles %zu, line index %zu, touched edges %zu, claims %zu\n", megabytes(brushBytes), megabytes(runBytes), megabytes(bytesIn(blueprint.lines) + bytesIn(blueprint.lineStates) + bytesIn(blueprint.freeLines)), megabytes(recordBytes), megabytes(bytesIn(blueprint.lineIndex)), megabytes(bytesIn(blueprint.touchedEdges)), megabytes(bytesIn(blueprint.claims)));
    fprintf(report, "  horospheres: refs %zu, horospheres %zu, rising %zu, others %zu\n", megabytes(bytesIn(horospheres.refs)), megabytes(bytesIn(horospheres.horospheres)), megabytes(bytesIn(horospheres.risingFrom) + bytesIn(horospheres.rising)), megabytes(bytesIn(horospheres.forced) + bytesIn(horospheres.horosphereOf) + bytesIn(horospheres.freeHorospheres)));
    size_t viewBytes = bytesIn(graph.ownView);
    foreach (ref view; graph.threadViews.views.slice()) {
        viewBytes += bytesIn(view);
    }
    size_t tileBytes = 0;
    if (structures.grower.context !is null) {
        tileBytes = bytesIn((cast(const(StructureHost)*) structures.grower.context).tiles);
    }
    fprintf(report, "  scratch: nearby sets %zu and %zu, graph views %zu, tile painting %zu\n", megabytes(bytesIn(world.nearby[0])), megabytes(bytesIn(world.nearby[1])), megabytes(viewBytes), megabytes(tileBytes));
    const(Streamer)* streamer = &world.streamer;
    size_t streamBytes = bytesIn(streamer.buildingSlots) + bytesIn(streamer.urgentBuildingSlots) + bytesIn(streamer.planned) + bytesIn(streamer.made) + bytesIn(streamer.facts) + bytesIn(streamer.waiting) + bytesIn(streamer.nearCamera) + bytesIn(streamer.integrator.arrivals);
    const(TaskQueues)* queues = streamer.queues;
    size_t queueBytes = bytesIn(queues.generations) + bytesIn(queues.buildings) + bytesIn(queues.generated) + bytesIn(queues.built);
    fprintf(report, "  streaming: rescan marks %zu, work lists %zu, task queues %zu, eviction marks %zu\n", megabytes(bytesIn(streamer.rescanAt)), megabytes(streamBytes), megabytes(queueBytes), megabytes(bytesIn(world.evictor.recent.words) + bytesIn(world.evictor.stack)));
    const(ChunkMeshes)* meshes = &renderer.meshes;
    size_t drawBytes = bytesIn(meshes.renderBlocks) + bytesIn(meshes.freeRenderBlocks) + bytesIn(meshes.drawableChunks) + bytesIn(meshes.drawableRecords) + bytesIn(meshes.placedVersions) + bytesIn(meshes.unlisted);
    size_t allocatorBytes = bytesIn(meshes.allocator.ranges) + bytesIn(meshes.allocator.spare) + bytesIn(meshes.allocator.starts) + bytesIn(meshes.allocator.ends);
    size_t mappedBytes = cast(size_t)(meshes.staging.size + meshes.cubeFrames.size + meshes.nodes.size + meshes.drawables.size);
    fprintf(report, "  rendering: chunk records %zu, draw lists %zu, face allocator %zu, mapped buffers %zu; on the device faces %zu, draw buffers %zu\n", megabytes(bytesIn(meshes.chunks)), megabytes(drawBytes), megabytes(allocatorBytes), megabytes(mappedBytes), megabytes(cast(size_t) meshes.faces.size), megabytes(cast(size_t)(meshes.transforms.size + meshes.commands.size)));
}

enum uint SHELL_COUNT = 14;
enum uint OUTSIDE_SHELLS = SHELL_COUNT;

struct Shell {
    size_t nodes;
    size_t holding;
    size_t singleFill;
    size_t dense;
    size_t faces;
    size_t buildings;
    size_t buildingBytes;
    size_t tiles;
    size_t unlistedTiles;
    size_t edgeTiles;
    size_t blankTiles;
    size_t blankEdgeTiles;
    size_t brushes;
    size_t[NodeContent.max + 1] contents;
}

bool isBlank(ref const TileRecord tile) {
    return tile.painted.brushes.length == 0 && tile.painted.strokes.length == 0 && tile.edges.length == 0;
}

bool isEdgeTile(ref const TileRecord tile) {
    return tile.feature >= FACE_COUNT + CORNER_COUNT;
}

uint shellAt(Point!float eye, Point!float center) {
    return lowerOf(cast(uint) floorf(eye.distance(center)), SHELL_COUNT - 1);
}

bool isSingleFill(ref const Graph graph, uint slot) {
    const(Chunk)* first = graph.chunks.at(ChunkSlot(slot, Corner.first));
    uint corner = 0;
    while (corner < CORNER_COUNT && isFilledLike(graph.chunks.at(ChunkSlot(slot, cast(Corner) corner)), first)) {
        corner += 1;
    }
    return corner == CORNER_COUNT;
}

bool isFilledLike(const(Chunk)* chunk, const(Chunk)* first) {
    return chunk.state == ChunkState.populated && chunk.voxels.isUniform() && !chunk.isEdited && !chunk.isQueued && chunk.voxels.bits == first.voxels.bits && chunk.hasDeferredMaterials == first.hasDeferredMaterials;
}

void printShells(FILE* report, ref const LocalWorld world, ref const Renderer renderer) {
    const(Graph)* graph = &world.graph;
    const(NearbyScratch)* nearby = &world.nearby[world.published];
    Point!float eye = world.cameraInNearbyFrame() * Point!float.origin();
    Shell[SHELL_COUNT + 1] shells;
    foreach (ref node; nearby.nodes.slice()) {
        Shell* shell = &shells[shellAt(eye, node.transform * Point!float.origin())];
        shell.nodes += 1;
        shell.contents[graph.nodeAt(node.slot).content] += 1;
        if (graph.chunks.has(node.slot)) {
            shell.holding += 1;
            if (isSingleFill(*graph, node.slot)) {
                shell.singleFill += 1;
            }
            foreach (index; 0 .. CORNER_COUNT) {
                Corner corner = cast(Corner) index;
                if (!graph.chunks.at(ChunkSlot(node.slot, corner)).voxels.isUniform()) {
                    shell.dense += 1;
                }
                shell.faces += renderer.meshes.faceCountOf(graph.chunks.blockOf(node.slot), corner);
            }
        }
        const(Building)* building = graph.structures.buildingAt(node.slot);
        if (building !is null) {
            shell.buildings += 1;
            shell.buildingBytes += building.paintBytes();
        }
    }
    shells[OUTSIDE_SHELLS].nodes = graph.liveCount - nearby.nodes.length;
    uint cameraSlot = graph.slotOf(world.cameraPosition.node).value;
    Point!float cameraEye = world.cameraPosition.local * Point!float.origin();
    foreach (ref tile; graph.structures.blueprint.tiles.slice()) {
        if (!tile.isDropped) {
            MaybeIndex!uint slot = graph.slotOf(tile.face);
            uint shell = OUTSIDE_SHELLS;
            if (slot.exists) {
                shell = shellAt(cameraEye, graph.ownView.nodeToNode(slot.value, cameraSlot) * Point!float.origin());
                if (!nearby.indexOf(slot.value).exists) {
                    shells[shell].unlistedTiles += 1;
                }
            }
            shells[shell].tiles += 1;
            shells[shell].brushes += tile.painted.brushes.length;
            if (isEdgeTile(tile)) {
                shells[shell].edgeTiles += 1;
            }
            if (isBlank(tile)) {
                shells[shell].blankTiles += 1;
                if (isEdgeTile(tile)) {
                    shells[shell].blankEdgeTiles += 1;
                }
            }
        }
    }
    size_t nodeBytes = Node.sizeof + NodeState.sizeof + NodeStructure.sizeof + NodeHorospheres.sizeof + NodeRises.sizeof + uint.sizeof + 2 * (NearbyNode.sizeof + Collected.sizeof);
    float pixelAngle = 2 * tanf(HALF_VERTICAL_FOV.value) / WINDOW_HEIGHT;
    fprintf(report, "world by distance from the camera (node bytes count slot records and both nearby sets; tiles by their face node, outside the set or gone at the end):\n");
    foreach (index, ref shell; shells) {
        size_t bytes = shell.nodes * nodeBytes + shell.holding * CORNER_COUNT * Chunk.sizeof + shell.dense * cellCount(graph.layout.dimension) + shell.buildingBytes + shell.brushes * Brush.sizeof;
        if (index == OUTSIDE_SHELLS) {
            fprintf(report, "  outside the nearby set, or no longer a node:");
        } else {
            float inner = cast(float) index;
            float chunkPixels = 2 * asinf(lowerOf(1.0f, sinhf(CUBE_RADIUS) / sinhf(higherOf(inner, CUBE_RADIUS)))) / pixelAngle;
            fprintf(report, "  %u-%u: fog leaves %.3f, chunk %.1fpx:", cast(uint) index, cast(uint) index + 1, cast(double) fogVisibility(inner, world.seenDensity()), cast(double) chunkPixels);
        }
        fprintf(report, " nodes %zu holding chunks %zu (one uniform fill %zu), dense chunks %zu, faces %zu, buildings %zu (%zuMB), tiles %zu (%zu outside the set), brushes %zu, about %zuMB\n", shell.nodes, shell.holding, shell.singleFill, shell.dense, shell.faces, shell.buildings, megabytes(shell.buildingBytes), shell.tiles, shell.unlistedTiles, shell.brushes, megabytes(bytes));
        fprintf(report, "    tiles that painted nothing %zu, edge tiles %zu of which %zu painted nothing; nodes by content:", shell.blankTiles, shell.edgeTiles, shell.blankEdgeTiles);
        foreach (kind, name; ENUM_NAMES!NodeContent) {
            fprintf(report, " %.*s %zu", cast(int) name.length, name.ptr, shell.contents[kind]);
        }
        fprintf(report, "\n");
    }
    printGrounds(report, world, renderer);
}

struct GroundShare {
    size_t nodes;
    size_t dense;
    size_t faces;
    size_t buildings;
}

void printGrounds(FILE* report, ref const LocalWorld world, ref const Renderer renderer) {
    const(Graph)* graph = &world.graph;
    const(Horospheres)* horospheres = &graph.horospheres;
    Array!GroundShare shares;
    shares.resize((horospheres.kinds.length + 1) * 2);
    GroundShare unknown;
    foreach (ref node; world.nearby[world.published].nodes.slice()) {
        if (graph.chunks.has(node.slot)) {
            GroundShare* share = &unknown;
            if (world.graph.isGravityKnown(node.slot)) {
                NearGround nearest = world.graph.nearestGround(node.slot, Point!float.origin());
                size_t row = 0;
                if (nearest.horosphere != ROOT) {
                    row = horospheres.horosphere(nearest.horosphere).kind + 1;
                }
                size_t side = 0;
                if (nearest.altitude < 0) {
                    side = 1;
                }
                share = &shares.ptr[row * 2 + side];
            }
            share.nodes += 1;
            foreach (index; 0 .. CORNER_COUNT) {
                Corner corner = cast(Corner) index;
                if (!graph.chunks.at(ChunkSlot(node.slot, corner)).voxels.isUniform()) {
                    share.dense += 1;
                }
                share.faces += renderer.meshes.faceCountOf(graph.chunks.blockOf(node.slot), corner);
            }
            if (graph.structures.buildingAt(node.slot) !is null) {
                share.buildings += 1;
            }
        }
    }
    fprintf(report, "nodes holding chunks by the ground nearest their center (above it, then below it):\n");
    foreach (row; 0 .. horospheres.kinds.length + 1) {
        const(GroundShare)* above = &shares.ptr[row * 2];
        const(GroundShare)* below = &shares.ptr[row * 2 + 1];
        if (above.nodes + below.nodes > 0) {
            if (row == 0) {
                fprintf(report, "  the root:");
            } else {
                const(HorosphereKind)* kind = &horospheres.kinds.ptr[row - 1];
                const(char)[] form = ENUM_NAMES!HorosphereForm[kind.form];
                fprintf(report, "  kind %zu (%.*s, tag %x, crust %.1f):", row - 1, cast(int) form.length, form.ptr, kind.tag, cast(double) kind.crust.thick);
            }
            fprintf(report, " nodes %zu and %zu, dense chunks %zu and %zu, faces %zu and %zu, buildings %zu and %zu\n", above.nodes, below.nodes, above.dense, below.dense, above.faces, below.faces, above.buildings, below.buildings);
        }
    }
    fprintf(report, "  grounds not known: nodes %zu, dense chunks %zu, faces %zu, buildings %zu\n", unknown.nodes, unknown.dense, unknown.faces, unknown.buildings);
    shares.release();
}

ExitStatus runWindowed(Arguments arguments) {
    stopOnSignals();
    Session* session = cast(Session*) malloc(Session.sizeof);
    *session = Session.init;
    session.config = ClientConfig.fromFile(arguments.configPath);
    session.configPath = arguments.configPath;
    session.controls.bindings = session.config.bindings;
    session.chosenSave = arguments.savePath;
    session.flow.rules = arguments.rules;
    if (arguments.drive !is null) {
        session.flow.rules = Rules.creative;
    }
    if (arguments.sensitivity.exists) {
        session.config.mouseTurnPerCount = Angle(arguments.sensitivity.value);
    }
    if (arguments.pitchAxis == PitchAxis.inverted) {
        session.config.pitchAxis = PitchAxis.inverted;
    }
    ExitStatus status = session.run(arguments);
    free(session);
    return status;
}

extern (C) int main(int argc, char** argv) {
    reportCrashes();
    gatherWorlds(LINKED[]);
    Arguments arguments = Arguments.fromArgv(argc, argv);
    if (arguments.error.isPresent()) {
        arguments.error.report(argv[0]);
        return ExitStatus.usage;
    } else if (arguments.kind == RunKind.help) {
        printf("%.*s", cast(int) USAGE.length, USAGE.ptr);
        return ExitStatus.ok;
    } else if (arguments.kind == RunKind.showVersion) {
        printf("%s", VERSION_TEXT.ptr);
        return ExitStatus.ok;
    } else if (arguments.kind == RunKind.benchLoad) {
        return benchLoad(arguments);
    } else if (arguments.screenshotPath !is null) {
        return renderScreenshot(arguments);
    } else if (arguments.replayPath !is null) {
        return renderReplay(arguments);
    } else if (arguments.filmPath !is null) {
        return renderFilm(arguments);
    } else {
        return runWindowed(arguments);
    }
}
