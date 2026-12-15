module app.main;

import core.atomic : atomicLoad, atomicStore;
import core.bitop : bsf;
import core.stdc.math : asinf, coshf, floorf, sinhf, tanf;
import core.stdc.stdio : FILE, SEEK_END, SEEK_SET, fclose, fflush, fopen, fprintf, fread, fscanf, fseek, ftell, fwrite, printf, remove, snprintf, stderr;
import core.stdc.stdlib : free, malloc;
import base.array : Array;
import base.clock : Deadline, FrameClock, MILLISECONDS_PER_SECOND, PhaseTimes, nowSeconds, threadCpuMilliseconds;
import base.crash : reportCrashes, reportHangAfter;
import base.flags : Bits, Readiness;
import base.hashmap : HashMap, HashSlot;
import base.heap : WorkHeap;
import base.maybe : Maybe, MaybeIndex;
import base.names : ENUM_NAMES, textFor;
import base.numbers : higherOf, lowerOf;
import base.parallel : ConcurrentQueue, ParallelJob, QueueCell;
import base.slab : RunPool, SLAB_SIZE, Slab;
import base.units : Angle, Speed, Time;
import app.linked : LINKED;
import app.farcheck : GroundRays, groundRays;
import bindings.platform : VkExtent2D;
import client.arguments : ArgumentCursor, ExitStatus, HELP_OPTION, NOT_A_NUMBER, OUTPUT_OPTION, OptionSpec, REPORT_UNOPENED, StartupError, UNKNOWN_OPTION, VERSION_OPTION, VERSION_TEXT, WORLDGEN_OPTION, WorldgenArgument, closeReport, exitStatus, numberIn, openReport, parseOptions, sliceOf, usageOf;
import client.farlamps : CONE_COUNT, CUBE_MEAN_SHADOW, CellKey, FarLamp, FarLamps, LampAgreement, agreementWithin, cellKeyOf, lampSeen;
import base.numbers : clamped;
import client.farfield : FarColor;
import client.graphics.uniforms : PostSettings, postSettings;
import common.chunks : Wake, WaitLink, Waits;
import client.graphics.voxels.drawlist : ChunkMark, DETAIL_MARGIN, FaceSky, Kept, Lack, MeshHistory, MeshKind, MeshTally, ARRIVAL_KINDS, GROUND_CAME, NODE_MADE, Pairing, RenderChunk, SkyChange, SkyFaces, SkyMeasure, fillSkyFaces, fineReachOf;
import common.color : linearToSrgb, srgbToLinear;
import client.texels : CHANNEL_MOST;
import client.world : FOG_VISIBILITY_THRESHOLD;
import core.stdc.math : pow;
import common.material : has, materialNames, seeThrough;
import common.position : Position;
import common.worldgen.structure : nodeToNode;
import app.scripts.views : eyeOf, seenFromEye;
import core.stdc.math : asinh, cos, sin, sinh, sinhf, sqrt, sqrtf, tanh;
import client.camera : CAMERA_FORWARD;
import base.vector3 : Vec3, scaled;
import base.numbers : PI;
import client.frames : RenderTimes;
import client.graphics.core : SurfaceSource;
import client.graphics.renderer : CaptureMark, FrameTimes, GpuTimes, RenderPace, Renderer;
import client.farlamps : isInBlocks;
import client.graphics.uniforms : HALF_VERTICAL_FOV;
import client.farview : farEyeOf;
import client.graphics.voxels.meshes : ChunkMeshes;
import client.meshing : CORNERS_PER_FACE, MeshCost, Mesher, PassTally, REGION_SPACING, Quad, SKY_BITS, SKY_MOST, SKY_REGIONS, cellsDigestOf, lightDigestOf, regionFacing, signOf, tangentToward, touchChunksTracing;
import common.node : Awaited, Chunk, Drawn, GROUND_PART, Glow, Level, RELIEF_PART;
import common.neighbors : Neighbourhood, hasGlowAround, touchChunksSurrounding;
import client.plugins : gatherWorlds, registry, worldCount, worldNameAt;
import client.png : writePng;
import client.sampler : Sampler;
import client.streaming : AwaitedTally, DriveTimes, Pacing, Rest, Streamer;
import client.structures : StructureHost, StructureProblem, TileCounts, WorldStep, growthProblem, tileCounts;
import client.system : handleStopSignals, makeDirectory, pauseFor, visitFiles;
import client.tasks : TaskQueues;
import client.tiles : PlanOutputs, TileHost, TilePainter, TileWork;
import client.world : LocalWorld, NearbyStage, NearbyStats, RENDER_RADIUS, StepPhases, StepTimes, fogVisibility;
import common.character.controller : MovementMode;
import common.eviction : isResident;
import common.worldgen.store : holdsTouch;
import common.worldgen.blueprint : EdgeRecord;
import common.graph : Exposure, Graph, Node, NodeContent, childParentFaces;
import common.neighbors : chunkNeighborSlot, needsMesh;
import common.node : Chunk, ChunkId, ChunkLayout, ChunkSlot, ChunkState, cellCount;
import common.perception : LIGHT_FLOOR;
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
import geometry.honeycomb : CORNER_COUNT, CUBE_RADIUS, Corner, FACE_COUNT, Face, NODE_RADIUS, cubeCenter, cubeToNode, isBeyond, mirror, nodeToCorner, normal;
import geometry.lorentz : Mat4, Motion, Normal, Point;
import geometry.ray : Ray;
import common.raycast.chunk : castThroughChunk;
import common.material : plainSolid;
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
import app.scripts.films : FILMS, NamedFilm, faceWays, onFace;
import app.scripts.tests : LOAD_PLACES, skyOnFace;
import app.scripts.views : VIEWS;
import app.farcheck : FarMatch, Frame, HedgeSight, Struck, hedgeSight, LEAST_SEAM_PIXELS, Seam, Shimmer, ZONE_FAR, ZONE_VOXELS, addFlicker, addShimmer, eyeInNodeOf, eyeToAnchorOf, farMatch, farSeam, frameOf, unzonedOf, zonesOf;
import common.graph : NodeId;
import core.stdc.string : memcpy;

enum uint SHIMMER_FRAMES = 8;
enum float SHIMMER_TURN = 0.002f;
enum float SHIMMER_SECONDS = 1.0f / 60;
import core.stdc.math : acosh, fabs, log;
import client.airlight : AirUniforms, LUMA, LitAirs, airUniformsOf, lightAtEye, skyAt, upShare;
import common.worldgen.horospheres : ChunkPoint, chunkPointOf;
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
enum uint BENCH_PLAY_FRAMES = 300;
enum uint BENCH_FLIGHT_LEGS = 6;
enum uint BENCH_SETTLE_FRAMES = 3600;
enum uint BENCH_PROGRESS_FRAMES = 600;
enum uint SETTLE_SNAPSHOT_FRAMES = 300;
immutable float[2] CENSUS_RADII = [2.0f, 4.0f];
enum uint CENSUS_INTERVAL = 10;
enum uint STALE_MESHES_SHOWN = 8;
enum uint FACE_CHANGES_SHOWN = 6;
enum uint READS_SHOWN = 16;
enum double FRAME_DEADLINE_MS = 1000.0 / 60.0;
enum double LOAD_SLOW_MS = 100.0;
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
    checks,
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
    Option.checks: OptionSpec("--checks", "", "print only the benchmark's settle times, frames over the deadline, flight light changes and mesh checks"),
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
    checks,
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
            case Option.checks:
                detail = Detail.checks;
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
            double now = nowSeconds();
            if (renderer.core.isPresentWaitable()) {
                game.world.paceBy((now - waitStart) * MILLISECONDS_PER_SECOND + renderer.frameTimes.fenceWaitMs);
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
                double stepEnd = nowSeconds();
                renderer.beginFrame();
                double renderStart = nowSeconds();
                if (isDriven) {
                    drive.record(now, dt.value, (stepEnd - stepStart) * MILLISECONDS_PER_SECOND, driven, game.world.cameraPosition, game.world.graph);
                    renderer.captureMarks.put(CaptureMark.wanted, drive.wantsImage());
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
        return renderSettled(arguments, report, renderer, game, script.hovered, script.aimed);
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

ExitStatus renderSettled(Arguments arguments, FILE* report, ref Renderer renderer, ref Game game, Maybe!UiAction hovered, Maybe!Position aimed) {
    uint width = cast(uint) arguments.benchWidth;
    uint height = cast(uint) arguments.benchHeight;
    SettledFrame frame = SettledFrame.of(renderer, game, report, width, height);
    frame.hovered = hovered;
    ExitStatus settled = frame.render(Time(0));
    makeParentDirectories(arguments.screenshotPath);
    ExitStatus written = exitStatus(writePng(arguments.screenshotPath, width, height, renderer.capture()));
    if (aimed.exists) {
        reportAimed(report, renderer, game.world, aimed.value, width, height);
    }
    fprintf(report, "screenshot: %s after %u frames (%u chunks meshed, %u faces, %u of them with surface detail)\n", textFor(written == ExitStatus.ok, "written", "failed"), frame.frames, renderer.meshes.meshedChunks, renderer.meshes.allocator.used(), renderer.meshes.detailAllocator.used());
    fprintf(report, "screenshot: the medium at the camera: air reach %.2f, view radius %.2f, load radius %.2f, deep radius %.2f\n", game.world.airRadius(), game.world.viewRadius(), game.world.loadRadius(), game.world.deepRadius());
    PostSettings seeing = postSettings(game.world, Time(0));
    double adapted = -1;
    if (game.world.adaptedLight.exists) {
        adapted = game.world.adaptedLight.value;
    }
    fprintf(report, "screenshot: the eye's gain %.3f, colour kept %.3f, light the eye adapted to %.4f; mean luminance %.4f\n", cast(double) seeing.gain, cast(double) seeing.colourful, adapted, meanLuminanceOf(renderer.capture(), width, height));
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
            frame.render(Time(SHIMMER_SECONDS));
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

enum int AIMED_WINDOW = 3;
enum double AIMED_RING = 10;
enum uint AIMED_RING_POINTS = 16;

int brightestAt(const(ubyte)[] pixels, uint width, uint height, int column, int row) {
    int made = 0;
    if (column >= 0 && row >= 0 && column < width && row < height) {
        foreach (channel; 0 .. 3) {
            made = higherOf(made, cast(int) pixels[(cast(size_t) row * width + column) * 4 + channel]);
        }
    }
    return made;
}

struct Blocker {
    double at = 0;
    Maybe!Material material;
}

Blocker blockerBefore(ref LocalWorld world, Position aimed) {
    MaybeIndex!uint lampSlot = world.graph.slotOf(aimed.node);
    Point!float lamp = aimed.local * Point!float.origin();
    Point!float eye = world.graph.ownView.nodeToNode(world.graph.slotOf(world.cameraPosition.node).value, lampSlot.value) * eyeOf(world) * Point!float.origin();
    float coshApart = eye.coshDistance(lamp);
    double apart = acosh(coshApart);
    Vec4!float tangent = (lamp.v - eye.v * coshApart) * (1 / sqrtf(coshApart * coshApart - 1));
    double step = cellLengthOf(world.graph.layout) / 4;
    Blocker made;
    double travelled = step;
    while (!made.material.exists && travelled < apart) {
        Point!float at = (eye.v * coshf(cast(float) travelled) + tangent * sinhf(cast(float) travelled)).toPoint();
        Position placed = world.graph.ensureNormalized(Position(aimed.node, Motion!float.shiftTo(at)));
        Maybe!CellKey key = cellKeyOf(world.graph, placed.node, placed.local * Point!float.origin());
        if (key.exists) {
            const(Chunk)* chunk = world.graph.chunks.at(ChunkSlot(world.graph.slotOf(placed.node).value, key.value.chunk.corner));
            if (chunk.state == ChunkState.populated) {
                Material held = chunk.voxels.at(key.value.cell);
                if (held != Material.none && !seeThrough.has(held)) {
                    made = Blocker(travelled, Maybe!Material.of(held));
                }
            }
        }
        travelled += step;
    }
    return made;
}

void reportFarLamps(FILE* report, ref Renderer renderer, ref LocalWorld world, const(ubyte)[] pixels, Frame shape, uint width, uint height, float gain) {
    const(FarLamps)* far = &renderer.farLamps;
    Motion!float camera = world.cameraInNearbyFrame() * Motion!float.shift(CAMERA_FORWARD.scaled(-world.view.eyeBack.value));
    Motion!float toEye = camera.inverse() * far.toNearby;
    uint shown = 0;
    uint drawnTwice = 0;
    uint missing = 0;
    uint pastDrawn = 0;
    uint insideUndrawn = 0;
    MaybeIndex!uint brightest;
    double brightestSeen = 0;
    float cell = cast(float) cellLengthOf(world.graph.layout);
    double pixelAngle = 2 * shape.halfTall / height;
    foreach (node; far.nodes.slice()) {
        foreach (lamp; node.lampStart .. node.lampStart + node.lampCount) {
            bool isBlock = isInBlocks(world.graph, renderer.meshes, node.id, far.corners.ptr[lamp]);
            Vec4!float seen = (toEye * far.lamps.ptr[lamp].point).v;
            double apart = asinh(sqrt(seen.c[0] * seen.c[0] + seen.c[1] * seen.c[1] + seen.c[2] * seen.c[2]));
            if (apart >= world.loadRadius() && isBlock) {
                pastDrawn += 1;
            } else if (apart < world.loadRadius() && !isBlock) {
                insideUndrawn += 1;
            }
            if (far.lamps.ptr[lamp].shown != 0) {
                shown += 1;
                if (isBlock) {
                    drawnTwice += 1;
                }
                double column = (seen.c[0] / -seen.c[2] / shape.halfWide + 1) / 2 * width;
                double row = (1 - seen.c[1] / -seen.c[2] / shape.halfTall) / 2 * height;
                if (seen.c[2] < 0 && column > AIMED_RING && row > AIMED_RING && column < width - AIMED_RING && row < height - AIMED_RING && (column - width / 2.0) * (column - width / 2.0) + (row - height / 2.0) * (row - height / 2.0) > AIMED_RING * AIMED_RING) {
                    FarColor color = far.lamps.ptr[lamp].color;
                    double seenHere = lampSeen(apart, world.seenDensity(), world.view.fogSharpness, gain, higherOf(color.red, higherOf(color.green, color.blue)), CUBE_MEAN_SHADOW * cell * cell, pixelAngle) * clamped((far.reach - apart) / far.window, 0.0, 1.0);
                    if (seenHere > brightestSeen) {
                        Point!float inCameraNode = (world.cachedNodes[world.cameraNearbyIndex().value].transform.inverse() * far.toNearby) * far.lamps.ptr[lamp].point;
                        Position at = world.graph.ensureNormalized(Position(world.cameraPosition.node, Motion!float.shiftTo(inCameraNode)));
                        if (!blockerBefore(world, at).material.exists) {
                            brightestSeen = seenHere;
                            brightest = MaybeIndex!uint.of(lamp);
                        }
                    }
                }
            } else if (!isBlock) {
                missing += 1;
            }
        }
    }
    fprintf(report, "far lamps: %zu held, %u shown as points, %u of them also drawn as blocks, %u hidden with no block drawn; by distance to the load radius %u past it lie in drawn or known chunks, %u inside it in neither\n", far.lamps.length, shown, drawnTwice, missing, pastDrawn, insideUndrawn);
    if (brightest.exists) {
        FarLamp lamp = far.lamps.ptr[brightest.value];
        Vec4!float seen = (toEye * lamp.point).v;
        double apart = asinh(sqrt(seen.c[0] * seen.c[0] + seen.c[1] * seen.c[1] + seen.c[2] * seen.c[2]));
        double column = (seen.c[0] / -seen.c[2] / shape.halfWide + 1) / 2 * width;
        double row = (1 - seen.c[1] / -seen.c[2] / shape.halfTall) / 2 * height;
        int peak = 0;
        foreach (down; -AIMED_WINDOW .. AIMED_WINDOW + 1) {
            foreach (across; -AIMED_WINDOW .. AIMED_WINDOW + 1) {
                peak = higherOf(peak, brightestAt(pixels, width, height, cast(int) column + across, cast(int) row + down));
            }
        }
        double weight = clamped((far.reach - apart) / far.window, 0.0, 1.0);
        fprintf(report, "far lamps: the shown point with no generated cell before it predicted brightest at %.3f, column %.1f row %.1f, peak %d/255 (linear %.5f), predicted %.5f (weight %.3f, reach %.3f)\n", apart, column, row, peak, srgbToLinear(peak / 255.0), brightestSeen, weight, far.reach);
    }
}

void reportAimed(FILE* report, ref Renderer renderer, ref LocalWorld world, Position aimed, uint width, uint height) {
    Blocker blocker = blockerBefore(world, aimed);
    if (blocker.material.exists) {
        fprintf(report, "aimed: the first opaque cell along the line from the eye is %s at %.3f\n", materialNames.ptr[blocker.material.value.id].ptr, blocker.at);
    }
    Vec4!float seen = seenFromEye(world, aimed);
    double apart = asinh(sqrt(seen.c[0] * seen.c[0] + seen.c[1] * seen.c[1] + seen.c[2] * seen.c[2]));
    Frame shape = frameOf(world, width, height);
    double column = (seen.c[0] / -seen.c[2] / shape.halfWide + 1) / 2 * width;
    double row = (1 - seen.c[1] / -seen.c[2] / shape.halfTall) / 2 * height;
    const(ubyte)[] pixels = renderer.capture();
    int peak = 0;
    foreach (down; -AIMED_WINDOW .. AIMED_WINDOW + 1) {
        foreach (across; -AIMED_WINDOW .. AIMED_WINDOW + 1) {
            peak = higherOf(peak, brightestAt(pixels, width, height, cast(int) column + across, cast(int) row + down));
        }
    }
    double ring = 0;
    foreach (point; 0 .. AIMED_RING_POINTS) {
        double angle = 2 * PI * point / AIMED_RING_POINTS;
        ring += brightestAt(pixels, width, height, cast(int)(column + AIMED_RING * cos(angle)), cast(int)(row + AIMED_RING * sin(angle)));
    }
    ring /= AIMED_RING_POINTS;
    float cell = cast(float) cellLengthOf(world.graph.layout);
    double pixelAngle = 2 * shape.halfTall / height;
    double area = CUBE_MEAN_SHADOW * cell * cell;
    double covered = lowerOf(1.0, area / (sinh(apart) * sinh(apart) * pixelAngle * pixelAngle));
    double kept = lampSeen(apart, world.seenDensity(), world.view.fogSharpness, 1, 1, area, pixelAngle) / covered;
    float gain = postSettings(world, Time(0)).gain;
    Maybe!CellKey key = cellKeyOf(world.graph, aimed.node, aimed.local * Point!float.origin());
    MaybeIndex!uint slot = world.graph.slotOf(aimed.node);
    if (!key.exists || !slot.exists) {
        fprintf(report, "aimed: at %.3f, column %.1f row %.1f, peak %d, ring %.1f; its cell is not in a loaded node\n", apart, column, row, peak, ring);
    } else {
        ChunkSlot chunkSlot = ChunkSlot(slot.value, key.value.chunk.corner);
        const(Chunk)* chunk = world.graph.chunks.at(chunkSlot);
        double radiance = 0;
        const(char)[] held = "unpopulated";
        if (chunk.state == ChunkState.populated) {
            Material material = chunk.voxels.at(key.value.cell);
            held = materialNames.ptr[material.id];
            FarColor color = renderer.farLamps.surfaces.colors.ptr[material.id];
            radiance = higherOf(color.red, higherOf(color.green, color.blue));
        }
        const(char)* drawn = "not drawn";
        foreach (index; 0 .. renderer.meshes.renderBlockCount * CORNER_COUNT) {
            const(RenderChunk)* entry = renderer.meshes.chunks.at(index);
            if (entry.marks.has(ChunkMark.drawable) && entry.slot == chunkSlot.slot && index % CORNER_COUNT == chunkSlot.corner) {
                drawn = textFor(entry.marks.has(ChunkMark.coarse), "coarse", "fine");
                if (entry.marks.has(ChunkMark.nodeMissing)) {
                    drawn = "meshed, its node not listed nearby";
                }
            }
        }
        float fineReach = fineReachOf(cell, height, HALF_VERTICAL_FOV.value);
        double predicted = gain * radiance * kept * covered;
        fprintf(report, "aimed: %.*s at %.3f, column %.1f row %.1f; peak %d/255 (linear %.5f), ring %.1f/255; predicted %.5f linear (gain %.3f, kept %.6f, covered %.3f, radiance %.3f); chunk %s, mesh %s, glowing chunk %s, fine zone %s (reach %.2f), load radius %.2f\n", cast(int) held.length, held.ptr, apart, column, row, peak, srgbToLinear(peak / 255.0), ring, predicted, gain, kept, covered, radiance, textFor(chunk.state == ChunkState.populated, "populated", "not populated"), drawn, textFor(chunk.isGlowing(), "yes", "no"), textFor(renderer.meshes.batch.fine.holds(chunkSlot), "in", "out"), fineReach, world.loadRadius());
    }
    reportFarLamps(report, renderer, world, pixels, shape, width, height, gain);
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
    double settleMs = 0;
    double drawMs = 0;

    static SettledFrame of(ref Renderer renderer, ref Game game, FILE* report, uint width, uint height) {
        SettledFrame frame;
        frame.renderer = &renderer;
        frame.game = &game;
        frame.report = report;
        frame.width = width;
        frame.height = height;
        return frame;
    }

    ExitStatus render(Time elapsed) {
        double start = nowSeconds();
        ExitStatus settled = settleWorld(*game, report);
        double built = nowSeconds();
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
        double drawn = nowSeconds();
        ExitStatus whole = drawSettled(report, *renderer, *game, hud, elapsed, frames);
        settleMs = (built - start) * MILLISECONDS_PER_SECOND;
        drawMs = (nowSeconds() - drawn) * MILLISECONDS_PER_SECOND;
        return exitStatus(settled == ExitStatus.ok && whole == ExitStatus.ok);
    }

    void release() {
        hud.release();
    }
}

ExitStatus settleWorld(ref Game game, FILE* report) {
    do {
        game.world.update(Pacing.unbudgeted);
        game.world.streamer.settle(game.world.graph);
    } while (!game.world.isWorldgenSettled());
    game.world.settleArrival();
    StructureProblem grown = growthProblem(game.world.graph);
    if (grown.isPresent) {
        fprintf(report, "%s\n", grown.text.ptr);
    }
    return exitStatus(!grown.isPresent);
}

enum uint SETTLE_STALL_RENDERS = 600;

struct SettleMark {
    uint backlog;
    uint meshed;
    size_t lampNodes;
    uint quiet;
    bool farShown;
}

SettleMark settleMarkOf(ref Renderer renderer) {
    return SettleMark(renderer.meshBacklog(), renderer.meshes.meshedChunks, renderer.farLamps.nodes.length, renderer.farLamps.quiet, renderer.farView.isShown());
}

ExitStatus drawSettled(FILE* report, ref Renderer renderer, ref Game game, ref Hud hud, Time elapsed, ref uint frames) {
    renderer.hudVertices = hud.vertices.slice();
    renderer.markers = hud.markers.slice();
    renderer.atlas = &hud.atlas;
    renderer.pace = RenderPace.whole;
    renderer.beginFrame();
    renderer.render(game.world, game.character.walkSpeed, elapsed);
    frames = 1;
    uint stalled = 0;
    SettleMark mark = settleMarkOf(renderer);
    while (stalled < SETTLE_STALL_RENDERS && (renderer.meshBacklog() > 0 || !renderer.farLamps.isSettled() || !renderer.farView.isShown())) {
        game.world.joinAhead();
        renderer.beginFrame();
        renderer.render(game.world, game.character.walkSpeed, Time(0));
        frames += 1;
        SettleMark now = settleMarkOf(renderer);
        if (now == mark) {
            stalled += 1;
        } else {
            stalled = 0;
            mark = now;
        }
    }
    game.world.joinAhead();
    if (stalled >= SETTLE_STALL_RENDERS) {
        fprintf(report, "settle: no progress in %u renders, stopped after %u; still waiting on %u meshes queued, far lamps %s (%u of %u cones quiet, %zu nodes, %u cones cut at the view's cap), far view %s\n", SETTLE_STALL_RENDERS, frames, renderer.meshBacklog(), textFor(renderer.farLamps.isSettled(), "settled", "unsettled"), renderer.farLamps.quiet, CONE_COUNT, renderer.farLamps.nodes.length, renderer.farLamps.cut, textFor(renderer.farView.isShown(), "shown", "not shown"));
    }
    if (renderer.farLamps.frame.exists) {
        LampAgreement agreement = agreementWithin(renderer.farLamps, game.world, renderer.farLamps.inner);
        printf("far lamps: load radius %.3f, reach %.3f, walked to %.3f, window %.3f, %zu nodes, %zu lamp cells, %u cones cut at the view's cap, after %u frames; inside the load radius %u lie in generated cells, %u of them glowing\n", cast(double) renderer.farLamps.inner, cast(double) renderer.farLamps.reach, cast(double) renderer.farLamps.walkReach(), cast(double) renderer.farLamps.window, renderer.farLamps.nodes.length, renderer.farLamps.lamps.length, renderer.farLamps.cut, frames, agreement.checked, agreement.glowing);
    }
    return exitStatus(stalled < SETTLE_STALL_RENDERS);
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
            uint frames = 0;
            if (drawSettled(report, renderer, game, replay.hud, Time(cast(float) REPLAY_FRAME_SECONDS), frames) != ExitStatus.ok) {
                failures += 1;
            }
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
    double light = 0;
    float gain = 0;
    double largestStep = 0;
    double largestGainStep = 0;
    Maybe!ChunkSlot eyeChunk;
    double faceBefore = 0;
    double faceAfter = 0;
    uint faceStage;
    double faceArriving = 0;
    double largestArrivingStep = 0;
    double largestBeforeStep = 0;
    double largestAfterStep = 0;
    uint bordersWritten;
    Array!ubyte previous;
    Maybe!FaceSample sample;
    double faceLeast = double.infinity;
    double faceMost = 0;
    double acrossLeast = double.infinity;
    double acrossMost = -double.infinity;
    double arrivingSteps = 0;
    double lastLight = -1;
    uint arrivingCount;
    float leastGain = float.infinity;
    float mostGain = 0;
    double patchLeast = double.infinity;
    double patchMost = 0;
    uint patchFrames;
    uint patchMissed;
    double lastEnd = 0;
    double eyeLight = -1;
    double largestEyeLightStep = 0;
    uint eyeLightStepFrame;
    double eyeLightStepFrom = 0;
    uint unsettled;
}

enum uint FACE_LIGHT_EVERY = 60;

struct FaceSample {
    Vec4!double point;
    Vec4!double facing;
    Vec4!double near;
    Vec4!double across;
    double border = 0;
    NodeId node;
    Maybe!NodeId acrossNode;
}

enum double FACE_BORDER_REACH = 1.5;
enum uint FACE_BORDER_STEPS = 600;

FaceSample faceSampleOf(ref LocalWorld world, Position face, Vec4!double eye) {
    import common.worldgen.horospheres : ChunkPoint, chunkPointOf;
    import geometry.honeycomb : cubeToNode;
    import core.stdc.math : cosh;
    Vec4!double point = (face.local * Point!float.origin()).v.as!double();
    ChunkPoint inChunk = chunkPointOf(face.local * Point!float.origin());
    uint axis = 0;
    float nearest = float.infinity;
    foreach (each; 0 .. 3) {
        float grid = world.graph.layout.cubeToGrid(inChunk.coords[each]);
        float off = fabs(grid - floorf(grid + 0.5f));
        if (off < nearest) {
            nearest = off;
            axis = each;
        }
    }
    Vec4!double[3] along;
    foreach (each; 0 .. 3) {
        Vec4!float unit;
        unit.c[each] = 1;
        Vec4!double toward = (cubeToNode(inChunk.corner) * unit).as!double();
        along[each] = toward + point * toward.minkowski(point);
    }
    Vec4!double first = along[(axis + 1) % 3];
    Vec4!double second = along[(axis + 2) % 3];
    second = second - first * (second.minkowski(first) / first.minkowski(first));
    Vec4!double facing = along[axis] - first * (along[axis].minkowski(first) / first.minkowski(first)) - second * (along[axis].minkowski(second) / second.minkowski(second));
    facing = facing * (1 / sqrt(facing.minkowski(facing)));
    uint slot = world.graph.slotOf(face.node).value;
    MaybeIndex!uint at = world.nearby[world.published].indexOf(slot);
    Vec4!double eyeHere = world.nearby[world.published].nodes.ptr[at.value].transform.as!double().inverse() * eye;
    if (facing.minkowski(eyeHere) < 0) {
        facing = facing * -1.0;
    }
    FaceSample made = FaceSample(point, facing, point, point, double.infinity, face.node);
    Vec4!double[4] ways = [first * (1 / sqrt(first.minkowski(first))), first * (-1 / sqrt(first.minkowski(first))), second * (1 / sqrt(second.minkowski(second))), second * (-1 / sqrt(second.minkowski(second)))];
    double cell = cellLengthOf(world.graph.layout);
    foreach (way; ways) {
        uint stepped = 1;
        bool crossed = false;
        while (!crossed && stepped <= FACE_BORDER_STEPS) {
            double apart = FACE_BORDER_REACH * stepped / FACE_BORDER_STEPS;
            Vec4!double moved = point * cosh(apart) + way * sinh(apart);
            Position placed = world.graph.ensureNormalized(Position(face.node, Motion!float.shiftTo(Point!float(moved.as!float()))));
            if (placed.node != face.node) {
                crossed = true;
                if (apart < made.border) {
                    made.border = apart;
                    made.near = point * cosh(apart - cell / 2) + way * sinh(apart - cell / 2);
                    made.across = point * cosh(apart + cell / 2) + way * sinh(apart + cell / 2);
                    made.acrossNode = Maybe!NodeId.of(placed.node);
                }
            }
            stepped += 1;
        }
    }
    return made;
}

void printFaceLight(ref FilmRoll roll, Position face, ref const LitAirs lit, Vec4!double eye) {
    LocalWorld* world = &roll.frame.game.world;
    MaybeIndex!uint slot = world.graph.slotOf(face.node);
    MaybeIndex!uint at;
    if (slot.exists) {
        at = world.nearby[world.published].indexOf(slot.value);
    }
    if (at.exists) {
        printListedFaceLight(roll, face, lit, eye, at.value);
    }
}

void printListedFaceLight(ref FilmRoll roll, Position face, ref const LitAirs lit, Vec4!double eye, uint at) {
    LocalWorld* world = &roll.frame.game.world;
    if (!roll.sample.exists) {
        roll.sample = Maybe!FaceSample.of(faceSampleOf(*world, face, eye));
    }
    FaceSample sample = roll.sample.value;
    Motion!double toNearby = world.nearby[world.published].nodes.ptr[at].transform.as!double();
    double light = skyOnFace(lit, roll.frame.renderer.airTables, toNearby * sample.point, toNearby * sample.facing);
    double near = skyOnFace(lit, roll.frame.renderer.airTables, toNearby * sample.near, toNearby * sample.facing);
    double across = skyOnFace(lit, roll.frame.renderer.airTables, toNearby * sample.across, toNearby * sample.facing);
    roll.faceLeast = lowerOf(roll.faceLeast, light);
    roll.faceMost = higherOf(roll.faceMost, light);
    roll.acrossLeast = lowerOf(roll.acrossLeast, across - near);
    roll.acrossMost = higherOf(roll.acrossMost, across - near);
    if (roll.written % FACE_LIGHT_EVERY == 0 || light != roll.lastLight) {
        fprintf(roll.frame.report, "face light: frame %u computed %.9f; on its plane half a cell either side of the node border %.4f away %.9f and %.9f; %u airs, %u turned away\n", roll.written, light, sample.border, near, across, lit.count, lit.turnedAway);
    }
    roll.lastLight = light;
}

double meanLuminanceOf(const(ubyte)[] pixels, uint width, uint height) {
    size_t count = cast(size_t) width * height;
    double sum = 0;
    foreach (pixel; 0 .. count) {
        foreach (channel; 0 .. 3) {
            sum += LUMA[channel] * srgbToLinear(pixels[pixel * 4 + channel] / 255.0);
        }
    }
    return sum / count;
}

enum int FACE_WINDOW = 1;
enum double FACE_SHOWN_STEP = 0.01;
enum uint FACE_BORDERS_WRITTEN = 3;
enum double FACE_FRAME_STEP = 0.03;
enum double GRADE_CONTRAST = 0.15;
enum double VIGNETTE_STRENGTH = 0.22;
enum double VIGNETTE_FROM = 0.4;
enum double VIGNETTE_TO = 0.85;
enum double PATCH_CELLS = 1.4;
enum uint UNGRADE_HALVINGS = 32;

double ungraded(double shown) {
    double low = 0;
    double high = 1;
    foreach (_; 0 .. UNGRADE_HALVINGS) {
        double middle = (low + high) / 2;
        if ((1 - GRADE_CONTRAST) * middle + GRADE_CONTRAST * middle * middle * (3 - 2 * middle) < shown) {
            low = middle;
        } else {
            high = middle;
        }
    }
    return (low + high) / 2;
}

bool printFace(ref FilmRoll roll, Position face, const(ubyte)[] pixels, float gain) {
    LocalWorld* world = &roll.frame.game.world;
    Vec4!float seen = seenFromEye(*world, face);
    Frame shape = frameOf(*world, FILM_WIDTH, FILM_HEIGHT);
    int column = cast(int)((seen.c[0] / -seen.c[2] / shape.halfWide + 1) / 2 * FILM_WIDTH);
    int row = cast(int)((1 - seen.c[1] / -seen.c[2] / shape.halfTall) / 2 * FILM_HEIGHT);
    double shown = 0;
    uint count = 0;
    foreach (down; -FACE_WINDOW .. FACE_WINDOW + 1) {
        foreach (across; -FACE_WINDOW .. FACE_WINDOW + 1) {
            int x = column + across;
            int y = row + down;
            if (x >= 0 && y >= 0 && x < FILM_WIDTH && y < FILM_HEIGHT) {
                foreach (channel; 0 .. 3) {
                    shown += LUMA[channel] * ungraded(srgbToLinear(pixels[(cast(size_t) y * FILM_WIDTH + x) * 4 + channel] / 255.0));
                }
                count += 1;
            }
        }
    }
    shown /= higherOf(count, 1u);
    Position eye = world.cameraPosition;
    ChunkPoint inChunk = chunkPointOf(eye.local * Point!float.origin());
    LitAirs lit = roll.frame.renderer.meshes.airsAround;
    AirUniforms airs = airUniformsOf(roll.frame.renderer.airTables, lit);
    Vec4!double eyePoint = filmEyeOf(*world);
    Maybe!float open = eyeShareOf(*world, *roll.frame.renderer);
    double arriving = -1;
    double opened = -1;
    if (open.exists) {
        opened = open.value;
        arriving = lightAtEye(lit, airs, eyePoint, open.value);
    }
    ChunkSlot chunk = ChunkSlot(world.graph.slotOf(eye.node).value, inChunk.corner);
    double before = shown / gain;
    double sky = skyAt(lit, airs, eyePoint, 0);
    double beforeStep = 0;
    double afterStep = 0;
    bool isCrossing = roll.eyeChunk.exists && roll.eyeChunk.value != chunk;
    if (roll.eyeChunk.exists) {
        beforeStep = fabs(log(before / roll.faceBefore));
        afterStep = fabs(log(shown / roll.faceAfter));
    }
    if (roll.eyeChunk.exists && arriving > 0 && roll.faceArriving > 0) {
        double arrivingStep = fabs(log(arriving / roll.faceArriving));
        if (arrivingStep > FACE_SHOWN_STEP) {
            fprintf(roll.frame.report, "eye: frame %u light the eye adapts toward %.5f from %.5f (log step %.4f), eye open %.4f, eye node %u chunk %u\n", roll.written, arriving, roll.faceArriving, arrivingStep, opened, chunk.slot, cast(uint) chunk.corner);
        }
        roll.largestArrivingStep = higherOf(roll.largestArrivingStep, arrivingStep);
        roll.arrivingSteps += arrivingStep;
        roll.arrivingCount += 1;
    }
    roll.faceArriving = arriving;
    roll.largestBeforeStep = higherOf(roll.largestBeforeStep, beforeStep);
    roll.largestAfterStep = higherOf(roll.largestAfterStep, afterStep);
    uint stage = roll.frame.renderer.meshes.detailFill.stage;
    if (!roll.eyeChunk.exists || isCrossing || beforeStep > FACE_SHOWN_STEP || stage != roll.faceStage) {
        Blocker blocker = blockerBefore(*world, face);
        const(char)[] hidden = "nothing";
        if (blocker.material.exists) {
            hidden = materialNames.ptr[blocker.material.value.id];
        }
        fprintf(roll.frame.report, "face: frame %u eye node %u chunk %u cell %.2f %.2f %.2f%s, detail stage %u, pixel %d %d, after gain %.5f (log step %.4f), before gain %.5f (log step %.4f), gain %.4f, sky at eye %.5f from %u airs, eye open %.4f, arriving %.5f, first opaque cell before the face %.*s at %.3f\n", roll.written, chunk.slot, cast(uint) chunk.corner, world.graph.layout.cubeToGrid(inChunk.coords[0]), world.graph.layout.cubeToGrid(inChunk.coords[1]), world.graph.layout.cubeToGrid(inChunk.coords[2]), textFor(isCrossing, " (crossed)", ""), stage, column, row, shown, afterStep, before, beforeStep, cast(double) gain, sky, lit.count, opened, arriving, cast(int) hidden.length, hidden.ptr, blocker.at);
    }
    printFaceLight(roll, face, lit, eyePoint);
    roll.eyeChunk = Maybe!ChunkSlot.of(chunk);
    roll.faceBefore = before;
    roll.faceAfter = shown;
    roll.faceStage = stage;
    return isCrossing || beforeStep > FACE_FRAME_STEP;
}

Vec4!double filmEyeOf(ref const LocalWorld world) {
    return ((world.cameraInNearbyFrame() * Motion!float.shift(CAMERA_FORWARD.scaled(-world.view.eyeBack.value))) * Point!float.origin()).v.as!double();
}

Maybe!float eyeShareOf(ref LocalWorld world, ref Renderer renderer) {
    return upShare(world, world.cameraPosition, renderer.eyeMesher);
}

double vignetteAt(int x, int y) {
    double across = (x + 0.5 - 0.5 * FILM_WIDTH) / FILM_HEIGHT;
    double down = (y + 0.5 - 0.5 * FILM_HEIGHT) / FILM_HEIGHT;
    double share = clamped((sqrt(across * across + down * down) - VIGNETTE_FROM) / (VIGNETTE_TO - VIGNETTE_FROM), 0.0, 1.0);
    return 1 - VIGNETTE_STRENGTH * share * share * (3 - 2 * share);
}

Maybe!double patchOf(ref const LocalWorld world, Position face, const(ubyte)[] pixels) {
    Vec4!double[2] ways = faceWays(world.graph, face);
    double reach = PATCH_CELLS * cellLengthOf(world.graph.layout);
    Frame shape = frameOf(world, FILM_WIDTH, FILM_HEIGHT);
    double[2][4] corners;
    bool ahead = true;
    foreach (corner; 0 .. 4) {
        double u = reach;
        double v = reach;
        if (corner == 1 || corner == 2) {
            u = -reach;
        }
        if (corner >= 2) {
            v = -reach;
        }
        Vec4!float seen = seenFromEye(world, onFace(face, ways, u, v));
        ahead = ahead && seen.c[2] < 0;
        corners[corner] = [(seen.c[0] / -seen.c[2] / shape.halfWide + 1) / 2 * FILM_WIDTH, (1 - seen.c[1] / -seen.c[2] / shape.halfTall) / 2 * FILM_HEIGHT];
    }
    double[2] low = corners[0];
    double[2] high = corners[0];
    foreach (corner; corners) {
        foreach (axis; 0 .. 2) {
            low[axis] = lowerOf(low[axis], corner[axis]);
            high[axis] = higherOf(high[axis], corner[axis]);
        }
    }
    Maybe!double made;
    if (ahead && low[0] >= 0 && low[1] >= 0 && high[0] < FILM_WIDTH && high[1] < FILM_HEIGHT) {
        double sum = 0;
        uint count = 0;
        foreach (y; cast(int) low[1] .. cast(int) high[1] + 1) {
            foreach (x; cast(int) low[0] .. cast(int) high[0] + 1) {
                if (isInsideQuad(corners, x + 0.5, y + 0.5)) {
                    foreach (channel; 0 .. 3) {
                        sum += LUMA[channel] * ungraded(srgbToLinear(pixels[(cast(size_t) y * FILM_WIDTH + x) * 4 + channel] / 255.0) / vignetteAt(x, y));
                    }
                    count += 1;
                }
            }
        }
        if (count > 0) {
            made = Maybe!double.of(sum / count);
        }
    }
    return made;
}

bool isInsideQuad(ref const double[2][4] corners, double x, double y) {
    uint positive = 0;
    uint negative = 0;
    foreach (corner; 0 .. 4) {
        const(double[2]) from = corners[corner];
        const(double[2]) to = corners[(corner + 1) % 4];
        double side = (to[0] - from[0]) * (y - from[1]) - (to[1] - from[1]) * (x - from[0]);
        if (side > 0) {
            positive += 1;
        } else if (side < 0) {
            negative += 1;
        }
    }
    return positive == 0 || negative == 0;
}

void filmFrame(ref Script script, void* context) {
    FilmRoll* roll = cast(FilmRoll*) context;
    double start = nowSeconds();
    double stepMs = 0;
    if (roll.lastEnd > 0) {
        stepMs = (start - roll.lastEnd) * MILLISECONDS_PER_SECOND;
    }
    ExitStatus settled = roll.frame.render(script.timestep);
    double rendered = nowSeconds();
    if (settled != ExitStatus.ok) {
        roll.failures += 1;
        roll.unsettled += 1;
    }
    const(ubyte)[] pixels = roll.frame.renderer.capture();
    double captured = nowSeconds();
    double light = meanLuminanceOf(pixels, FILM_WIDTH, FILM_HEIGHT);
    double measured = nowSeconds();
    LocalWorld* world = &roll.frame.game.world;
    PostSettings settings = postSettings(*world, Time(0));
    float gain = settings.gain;
    double step = 0;
    double gainStep = 0;
    if (roll.written > 0) {
        step = fabs(light - roll.light);
        gainStep = fabs(log(gain / roll.gain));
    }
    roll.largestStep = higherOf(roll.largestStep, step);
    roll.largestGainStep = higherOf(roll.largestGainStep, gainStep);
    roll.light = light;
    roll.gain = gain;
    roll.leastGain = lowerOf(roll.leastGain, gain);
    roll.mostGain = higherOf(roll.mostGain, gain);
    double adapted = -1;
    if (world.adaptedLight.exists) {
        adapted = world.adaptedLight.value;
    }
    double arriving = -1;
    Maybe!float open = eyeShareOf(*world, *roll.frame.renderer);
    if (open.exists) {
        LitAirs lit = roll.frame.renderer.meshes.airsAround;
        AirUniforms airs = airUniformsOf(roll.frame.renderer.airTables, lit);
        arriving = lightAtEye(lit, airs, filmEyeOf(*world), open.value);
        if (roll.eyeLight > 0 && fabs(log(arriving / roll.eyeLight)) > roll.largestEyeLightStep) {
            roll.largestEyeLightStep = fabs(log(arriving / roll.eyeLight));
            roll.eyeLightStepFrame = roll.written;
            roll.eyeLightStepFrom = roll.eyeLight;
        }
        roll.eyeLight = arriving;
    }
    fprintf(roll.frame.report, "film: frame %u mean luminance %.4f (change from the frame before %.4f), eye's gain %.3f (log change %.4f), colour kept %.3f, light at the eye %.4f, eye adapted to light %.4f; step %.2fms, settle %.2fms, %u renders %.2fms, gpu %.2fms, capture %.2fms, luminance %.2fms, eye %.2fms", roll.written, light, step, cast(double) gain, gainStep, cast(double) settings.colourful, arriving, adapted, stepMs, roll.frame.settleMs, roll.frame.frames, roll.frame.drawMs, roll.frame.renderer.frameTimes.gpu.frameMs, (captured - rendered) * MILLISECONDS_PER_SECOND, (measured - captured) * MILLISECONDS_PER_SECOND, (nowSeconds() - measured) * MILLISECONDS_PER_SECOND);
    if (script.aimed.exists) {
        Maybe!double patch = patchOf(*world, script.aimed.value, pixels);
        if (patch.exists) {
            roll.patchLeast = lowerOf(roll.patchLeast, patch.value);
            roll.patchMost = higherOf(roll.patchMost, patch.value);
            roll.patchFrames += 1;
            fprintf(roll.frame.report, ", aimed patch %.4f\n", patch.value);
        } else {
            roll.patchMissed += 1;
            fprintf(roll.frame.report, ", aimed patch out of the picture\n");
        }
        if (printFace(*roll, script.aimed.value, pixels, gain) && roll.bordersWritten < FACE_BORDERS_WRITTEN) {
            writeFilmFrame(*roll, roll.previous.slice(), roll.written - 1);
            writeFilmFrame(*roll, pixels, roll.written);
            roll.bordersWritten += 1;
        }
        roll.previous.resize(pixels.length);
        memcpy(roll.previous.ptr, pixels.ptr, pixels.length);
    } else {
        fprintf(roll.frame.report, "\n");
        writeFilmFrame(*roll, pixels, roll.written);
    }
    roll.written += 1;
    roll.lastEnd = nowSeconds();
}

void writeFilmFrame(ref FilmRoll roll, const(ubyte)[] pixels, uint index) {
    char[PATH_CAPACITY] path;
    snprintf(path.ptr, path.length, "%s/frame%05u.png", roll.directory, index);
    ExitStatus written = exitStatus(writePng(path.ptr, FILM_WIDTH, FILM_HEIGHT, pixels));
    if (written != ExitStatus.ok) {
        fprintf(roll.frame.report, "film: could not write %s\n", path.ptr);
        roll.failures += 1;
    }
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
    fprintf(report, "film: %u frames in %s; largest change of mean luminance between frames %.4f, of the eye's gain (log) %.4f; the eye's gain ranged %.4f to %.4f\n", roll.written, arguments.filmPath, roll.largestStep, roll.largestGainStep, cast(double) roll.leastGain, cast(double) roll.mostGain);
    fprintf(report, "film: largest log step between frames of the light at the eye %.4f, into frame %u from %.4f; %u frames made no settle progress\n", roll.largestEyeLightStep, roll.eyeLightStepFrame, roll.eyeLightStepFrom, roll.unsettled);
    if (roll.patchFrames > 0 || roll.patchMissed > 0) {
        fprintf(report, "film: the aimed patch ranged %.4f to %.4f over the %u frames it was in the picture (most over least less one %.4f), out of the picture in %u\n", roll.patchLeast, roll.patchMost, roll.patchFrames, roll.patchMost / roll.patchLeast - 1, roll.patchMissed);
    }
    if (roll.eyeChunk.exists) {
        fprintf(report, "face: largest log step between frames of the aimed face before the gain %.4f, after it %.4f, of the light the eye adapts toward %.4f (mean %.4f)\n", roll.largestBeforeStep, roll.largestAfterStep, roll.largestArrivingStep, roll.arrivingSteps / higherOf(roll.arrivingCount, 1u));
        fprintf(report, "face light: the aimed face's computed light ranged %.9f to %.9f over the film; across its nearest node border, the point half a cell beyond less the point half a cell before, %.9f to %.9f\n", roll.faceLeast, roll.faceMost, roll.acrossLeast, roll.acrossMost);
    }
    roll.previous.release();
    roll.frame.release();
    return exitStatus(roll.failures == 0);
}

struct RenderBreakdown {
    PhaseTimes fenceWait;
    PhaseTimes chunkUpdate;
    PhaseTimes gpuFrame;
    PhaseTimes gpuCull;
    PhaseTimes gpuScene;
    PhaseTimes gpuFarMesh;
    PhaseTimes gpuFar;
    PhaseTimes gpuFog;
    PhaseTimes gpuPost;

    void add(FrameTimes times) {
        fenceWait.add(times.fenceWaitMs);
        chunkUpdate.add(times.chunkUpdateMs);
        gpuFrame.add(times.gpu.frameMs);
        gpuCull.add(times.gpu.cullMs);
        gpuScene.add(times.gpu.sceneMs);
        gpuFarMesh.add(times.gpu.farMeshMs);
        gpuFar.add(times.gpu.farMs);
        gpuFog.add(times.gpu.fogMs);
        gpuPost.add(times.gpu.postMs);
    }

    void print(FILE* report) const {
        fprintf(report, "  fence wait avg=%.2fms worst=%.2fms, chunk update avg=%.2fms worst=%.2fms\n", fenceWait.averageMs(), fenceWait.worstMs, chunkUpdate.averageMs(), chunkUpdate.worstMs);
        fprintf(report, "  gpu frame avg=%.2fms worst=%.2fms, gpu cull avg=%.3fms worst=%.3fms, scene %.2f/%.2f (of which far mesh %.2f/%.2f), far field %.2f/%.2f, fog %.2f/%.2f, post %.2f/%.2f\n", gpuFrame.averageMs(), gpuFrame.worstMs, gpuCull.averageMs(), gpuCull.worstMs, gpuScene.averageMs(), gpuScene.worstMs, gpuFarMesh.averageMs(), gpuFarMesh.worstMs, gpuFar.averageMs(), gpuFar.worstMs, gpuFog.averageMs(), gpuFog.worstMs, gpuPost.averageMs(), gpuPost.worstMs);
    }

    void printGpu(FILE* report) const {
        fprintf(report, "  gpu frame avg=%.2fms worst=%.2fms, scene %.2f/%.2f, far mesh %.2f/%.2f, fence wait avg=%.2fms worst=%.2fms\n", gpuFrame.averageMs(), gpuFrame.worstMs, gpuScene.averageMs(), gpuScene.worstMs, gpuFarMesh.averageMs(), gpuFarMesh.worstMs, fenceWait.averageMs(), fenceWait.worstMs);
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
    FILE* noise = report;
    if (arguments.detail == Detail.checks) {
        noise = fopen(NULL_DEVICE, "w");
        if (noise is null) {
            fprintf(stderr, "cannot open %s\n", NULL_DEVICE.ptr);
            status = ExitStatus.failed;
        }
    }
    if (status == ExitStatus.ok && arguments.from !is null) {
        status = goTo(noise, game, *arguments.from);
    }
    Sampler sampler;
    if (status == ExitStatus.ok) {
        if (arguments.profiling == Profiling.on) {
            sampler.start();
        }
        reportHangAfter(BENCH_TIME_LIMIT_SECONDS);
        renderer.meshes.skyMeasure = SkyMeasure.on;
        BenchSummary summary;
        measureLoad(noise, report, renderer, game, arguments.detail, summary);
        if (arguments.profiling == Profiling.on) {
            sampler.report(report, "load");
            sampler.start();
        }
        Flags!Key forward;
        forward.set(Key.forward);
        measurePlay(noise, report, renderer, game, MovementMode.walk, Flags!Key.init, "still", arguments.detail, summary.still);
        measurePlay(noise, report, renderer, game, MovementMode.walk, forward, "walking", arguments.detail, summary.walking);
        measurePlay(noise, report, renderer, game, MovementMode.fly, forward, "flying", arguments.detail, summary.flying);
        if (arguments.profiling == Profiling.on) {
            sampler.report(report, "play");
            sampler.start();
        }
        fflush(report);
        if (arguments.flightSpeed > 0) {
            game.character.noclipSpeed = Speed(arguments.flightSpeed);
        }
        measureFlight(noise, report, renderer, game, arguments.detail, cast(uint) arguments.flightLegs, summary);
        if (arguments.profiling == Profiling.on) {
            sampler.report(report, "flight");
            sampler.start();
        }
        measureSettle(noise, report, renderer, game, arguments.detail, summary);
        if (arguments.profiling == Profiling.on) {
            sampler.report(report, "settle");
            sampler.start();
        }
        measurePlay(noise, report, renderer, game, game.mode, Flags!Key.init, "rest", arguments.detail, summary.rest);
        if (arguments.profiling == Profiling.on) {
            sampler.report(report, "rest");
        }
        summary.fallback = tileCounts(game.world.graph).fallback;
        summary.print(report);
    }
    if (noise !is null && noise != report) {
        fclose(noise);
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

immutable float[3] NEAR_RADII = [1, 2, 4];

enum Finish : ubyte {
    drawn,
    whole,
}

struct NearestDone {
    Maybe!uint[NEAR_RADII.length][Finish.max + 1] at;
    double milliseconds = 0;

    void note(ref const LocalWorld world, uint frame) {
        import base.clock : nowMilliseconds;
        double began = nowMilliseconds();
        foreach (finish; [Finish.drawn, Finish.whole]) {
            foreach (index, radius; NEAR_RADII) {
                if (!at[finish][index].exists && (index == 0 || at[finish][index - 1].exists) && isDrawnWithin(world, radius, finish)) {
                    at[finish][index] = Maybe!uint.of(frame);
                }
            }
        }
        milliseconds += nowMilliseconds() - began;
    }

    void print(FILE* output, uint frames) const {
        foreach (index, radius; NEAR_RADII) {
            fprintf(output, "nearest: chunks in range within %.0f of the camera all drawn lit and not queued at frame %u, all whole at frame %u, of %u frames (%u: not by then)\n", cast(double) radius, reachedBy(at[Finish.drawn][index], frames + 1), reachedBy(at[Finish.whole][index], frames + 1), frames, frames + 1);
        }
    }
}

bool isDrawnWithin(ref const LocalWorld world, float radius, Finish finish) {
    import core.stdc.math : coshf;
    import common.neighbors : needsMesh;
    import common.node : Chunk, ChunkSlot, ChunkState;
    import geometry.honeycomb : CORNER_COUNT, Corner, NODE_RADIUS, cubeToNode;
    import geometry.lorentz : Point, Vec4;
    if (!world.cameraNearbyIndex().exists) {
        return false;
    }
    const(Graph)* graph = &world.graph;
    Point!float camera = world.cameraInNearbyFrame() * Point!float.origin();
    float middle = graph.layout.gridToCube(graph.layout.dimension * 0.5f);
    foreach (ref node; world.cachedNodes) {
        if ((node.transform * Point!float.origin()).coshDistance(camera) < coshf(radius + NODE_RADIUS) && graph.chunks.has(node.slot)) {
            foreach (corner; 0 .. CORNER_COUNT) {
                ChunkSlot chunk = ChunkSlot(node.slot, cast(Corner) corner);
                Point!float centre = (node.transform.m * (cubeToNode(cast(Corner) corner) * Vec4!float([middle, middle, middle, 1]))).toPoint();
                if (centre.coshDistance(camera) < coshf(radius) && world.streamer.isInRange(*graph, node, cast(Corner) corner)) {
                    const(Chunk)* held = graph.chunks.at(chunk);
                    if (held.state != ChunkState.populated || ((*graph).needsMesh(chunk) && !isFinished(held, finish))) {
                        return false;
                    }
                }
            }
        }
    }
    return true;
}

bool isFinished(const(Chunk)* held, Finish finish) {
    final switch (finish) {
        case Finish.drawn:
            return held.drawn != Drawn.none && !held.isQueued;
        case Finish.whole:
            return held.drawn == Drawn.whole;
    }
}

uint reachedBy(Maybe!uint seen, uint lastFrame) {
    if (seen.exists) {
        return seen.value;
    } else {
        return lastFrame;
    }
}

void measureLoad(FILE* report, FILE* checks, ref Renderer renderer, ref Game game, Detail detail, ref BenchSummary summary) {
    PhaseTimes step;
    PhaseTimes render;
    PhaseTimes frame;
    RenderBreakdown breakdown;
    uint frames = 0;
    Maybe!uint nearbyFrame;
    Maybe!uint generatedFrame;
    NearestDone nearest;
    game.world.phases = StepPhases.init;
    PhaseTimes stepCpu;
    SlowFrames slow = SlowFrames(LOAD_SLOW_MS);
    SkyTally sky;
    SkyTally*[1] tallies = [&sky];
    renderer.meshes.batch.tally = PassTally.init;
    double start = nowSeconds();
    do {
        double frameStart = nowSeconds();
        double cpuStart = threadCpuMilliseconds();
        NearbyStats before = game.world.nearbyStats;
        game.step(FrameInput.init, Time(cast(float) BENCH_FRAME_SECONDS));
        stepCpu.add(threadCpuMilliseconds() - cpuStart);
        double stepped = nowSeconds();
        renderer.beginFrame();
        renderer.render(game.world, game.character.walkSpeed, Time(cast(float) BENCH_FRAME_SECONDS));
        double rendered = nowSeconds();
        drainSky(renderer, game.world, tallies[]);
        step.add((stepped - frameStart) * MILLISECONDS_PER_SECOND);
        render.add((rendered - stepped) * MILLISECONDS_PER_SECOND);
        frame.add((rendered - frameStart) * MILLISECONDS_PER_SECOND);
        breakdown.add(renderer.frameTimes);
        slow.note(report, frames, (stepped - frameStart) * MILLISECONDS_PER_SECOND, (rendered - stepped) * MILLISECONDS_PER_SECOND, game.world, before, renderer.frameTimes, detail);
        frames += 1;
        nearest.note(game.world, frames);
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
    double elapsed = nowSeconds() - start - nearest.milliseconds / MILLISECONDS_PER_SECOND;
    uint dense = 0;
    foreach (index; 0 .. cast(size_t) game.world.graph.chunks.blockCount * CORNER_COUNT) {
        if (!game.world.graph.chunks.records.at(index).voxels.isUniform()) {
            dense += 1;
        }
    }
    fprintf(checks, "bench-load frames=%u wall=%.2fs nodes=%u dense_chunks=%u meshed=%u faces=%u\n", frames, elapsed, game.world.graph.slotCount, dense, renderer.meshes.meshedChunks, renderer.meshes.allocator.used());
    fprintf(report, "nearby set complete at frame %u, worldgen settled at frame %u, meshing done at frame %u\n", reachedBy(nearbyFrame, frames), reachedBy(generatedFrame, frames), frames);
    nearest.print(checks, frames);
    sky.printSlowest(checks, "load");
    printPassTally(checks, "load", renderer.meshes.batch.tally);
    summary.loadFrames = frames;
    summary.loadSeconds = elapsed;
    summary.load = PhaseSummary.of(slow.count, renderer.meshes.meshedChunks, renderer.meshes.batch.tally);
    summary.loaded = checkMeshes(checks, renderer, game.world);
    printWaits(checks, "load", game.world.graph);
    sky.print(report, "load");
    sky.release();
    printMemory(report, game.world);
    final switch (detail) {
        case Detail.full:
            printMemoryParts(report, game.world, renderer);
            printShells(report, game.world, renderer);
            printWorldStats(report, game.world);
            break;
        case Detail.brief:
        case Detail.checks:
            printTileCounts(report, game.world);
            break;
    }
    fprintf(checks, "frame avg=%.2fms worst=%.2fms, %u over %.0fms\n", frame.averageMs(), frame.worstMs, slow.count, LOAD_SLOW_MS);
    summary.loadSlow = slow.count;
    summary.loadWorst = frame.worstMs;
    fprintf(report, "step avg=%.2fms worst=%.2fms, of which main thread cpu avg=%.2fms\n", step.averageMs(), step.worstMs, stepCpu.averageMs());
    fprintf(report, "render avg=%.2fms worst=%.2fms\n", render.averageMs(), render.worstMs);
    breakdown.print(report);
}

struct PlayTimes {
    PhaseTimes frame;
    PhaseTimes step;
    PhaseTimes render;
    PhaseTimes chunkUpdate;
    PhaseTimes fenceWait;
    PhaseTimes gpu;
    PhaseTimes cull;
    PhaseTimes scene;
    PhaseTimes farMesh;
    PhaseTimes far;
    PhaseTimes fog;
    PhaseTimes post;
    PhaseTimes readback;

    void addGpu(GpuTimes times) {
        readback.add(times.readbackMs);
        gpu.add(times.frameMs);
        cull.add(times.cullMs);
        scene.add(times.sceneMs);
        farMesh.add(times.farMeshMs);
        far.add(times.farMs);
        fog.add(times.fogMs);
        post.add(times.postMs);
    }
}

void measurePlay(FILE* report, FILE* checks, ref Renderer renderer, ref Game game, MovementMode mode, Flags!Key held, string name, Detail detail, ref PhaseSummary summary) {
    game.mode = mode;
    FrameInput input;
    input.held = held;
    PlayTimes times;
    PhaseTimes stepCpu;
    SlowFrames slow;
    SkyTally sky;
    SkyTally*[1] tallies = [&sky];
    double last = nowSeconds();
    double began = last;
    uint meshedBefore = renderer.meshes.meshedChunks;
    ulong requeuedBefore = game.world.graph.chunks.waits.requeued;
    ulong[Wake.max + 1] wokenBefore = game.world.graph.chunks.waits.requeuedBy;
    double travelBefore = game.world.streamer.travel;
    renderer.meshes.meshTally = MeshTally(renderer.meshes.meshedChunks);
    renderer.meshes.batch.tally = PassTally.init;
    game.world.phases = StepPhases.init;
    foreach (frame; 0 .. BENCH_PLAY_FRAMES) {
        double frameStart = nowSeconds();
        game.world.paceBy(renderer.frameTimes.fenceWaitMs);
        Time dt = Time(cast(float) lowerOf(frameStart - last, cast(double) MOST_STEP_SECONDS));
        last = frameStart;
        double cpuStart = threadCpuMilliseconds();
        NearbyStats before = game.world.nearbyStats;
        game.step(input, dt);
        stepCpu.add(threadCpuMilliseconds() - cpuStart);
        double stepped = nowSeconds();
        renderer.beginFrame();
        double begun = nowSeconds();
        renderer.render(game.world, game.character.walkSpeed, dt);
        double rendered = nowSeconds();
        drainSky(renderer, game.world, tallies[]);
        slow.note(report, frame, (stepped - frameStart) * MILLISECONDS_PER_SECOND, (rendered - stepped) * MILLISECONDS_PER_SECOND, game.world, before, renderer.frameTimes, detail);
        times.frame.add((rendered - frameStart) * MILLISECONDS_PER_SECOND);
        times.fenceWait.add(renderer.frameTimes.fenceWaitMs);
        times.step.add((stepped - frameStart) * MILLISECONDS_PER_SECOND);
        times.render.add((rendered - begun) * MILLISECONDS_PER_SECOND);
        times.chunkUpdate.add(renderer.frameTimes.chunkUpdateMs);
        times.addGpu(renderer.frameTimes.gpu);
        sleepUntilFrameEnd(frameStart);
    }
    double seconds = nowSeconds() - began;
    uint applied = renderer.meshes.meshedChunks - meshedBefore;
    ulong requeued = game.world.graph.chunks.waits.requeued - requeuedBefore;
    fprintf(checks, "%.*s: %u of %u frames over %.1fms; meshes applied %u (%.0f a second), requeued for what they lacked %llu, queued now %u; travel %.9f to %.9f\n", cast(int) name.length, name.ptr, slow.count, BENCH_PLAY_FRAMES, FRAME_DEADLINE_MS, applied, applied / seconds, requeued, renderer.meshBacklog(), travelBefore, game.world.streamer.travel);
    printMeshTally(checks, name, renderer.meshes.meshTally, wokenBefore, game.world.graph.chunks.waits.requeuedBy);
    printPassTally(checks, name, renderer.meshes.batch.tally);
    summary = PhaseSummary.of(slow.count, applied, renderer.meshes.batch.tally);
    summary.gpu = times.gpu.averageMs();
    sky.printSlowest(checks, name);
    const(StepPhases)* phases = &game.world.phases;
    fprintf(checks, "%.*s: step phases avg/worst paint ahead %.2f/%.2fms, nearby %.2f/%.2fms, streamer %.2f/%.2fms, evict %.2f/%.2fms\n", cast(int) name.length, name.ptr, phases.paint.averageMs(), phases.paint.worstMs, phases.nearby.averageMs(), phases.nearby.worstMs, phases.streamer.averageMs(), phases.streamer.worstMs, phases.evict.averageMs(), phases.evict.worstMs);
    fprintf(checks, "%.*s: frame avg=%.2fms worst=%.2fms (%.0f frames a second), fence wait %.2fms, step %.2fms (main thread cpu %.2f) worst %.2fms, render cpu %.2fms (chunk update %.2f) worst %.2fms\n", cast(int) name.length, name.ptr, times.frame.averageMs(), times.frame.worstMs, MILLISECONDS_PER_SECOND / times.frame.averageMs(), times.fenceWait.averageMs(), times.step.averageMs(), stepCpu.averageMs(), times.step.worstMs, times.render.averageMs(), times.chunkUpdate.averageMs(), times.render.worstMs);
    fprintf(report, "%.*s: gpu frame avg=%.2fms worst=%.2fms: cull %.2f, scene %.2f (of which far mesh %.2f), far field %.2f, fog %.2f, post %.2f, readback %.2f\n", cast(int) name.length, name.ptr, times.gpu.averageMs(), times.gpu.worstMs, times.cull.averageMs(), times.scene.averageMs(), times.farMesh.averageMs(), times.far.averageMs(), times.fog.averageMs(), times.post.averageMs(), times.readback.averageMs());
    sky.print(report, name);
    sky.release();
}

void printMeshTally(FILE* report, const(char)[] name, ref const MeshTally tally, ref const ulong[Wake.max + 1] before, ref const ulong[Wake.max + 1] after) {
    fprintf(report, "%.*s: meshes by kind: first %u, coarse to fine %u, fine to coarse %u, same level unchanged %u, same level changed %u; rebuilt identical to the drawn mesh and not applied %u; again in this phase %u; coarse for a node outside the list %u; coarse chunks marked by the fine zone %u (%u of them queued to mesh); requeued by a chunk %llu, a node made %llu, ground data %llu, put off %llu\n", cast(int) name.length, name.ptr, tally.by[MeshKind.first], tally.by[MeshKind.toFine], tally.by[MeshKind.toCoarse], tally.by[MeshKind.unchanged], tally.by[MeshKind.changed], tally.dropped, tally.repeats, tally.unlistedCoarse, tally.zoneMarked, tally.zoneQueued, after[Wake.chunk] - before[Wake.chunk], after[Wake.face] - before[Wake.face], after[Wake.ground] - before[Wake.ground], after[Wake.putOff] - before[Wake.putOff]);
}

enum size_t CHECK_BATCH = 1 << 16;

struct CheckedMesh {
    uint faces;
    uint digest;
    uint lackOffset;
    uint lackCount;
    uint worker;
}

struct CheckWorker {
    Mesher mesher;
    Array!Awaited lacked;
}

struct MeshCheck {
    const(Graph)* graph;
    const(Renderer)* renderer;
    Array!ChunkSlot chunks;
    Array!CheckedMesh results;
    Array!CheckWorker workers;

    void release() {
        foreach (ref worker; workers.slice()) {
            worker.mesher.release();
            worker.lacked.release();
        }
        workers.release();
        chunks.release();
        results.release();
    }

    const(Awaited)[] lackedOf(ref const CheckedMesh made) const {
        return workers.ptr[made.worker].lacked.slice()[made.lackOffset .. made.lackOffset + made.lackCount];
    }
}

void checkJob(void* context, size_t index, uint worker) {
    MeshCheck* check = cast(MeshCheck*) context;
    const(Graph)* graph = check.graph;
    ChunkSlot chunk = check.chunks.ptr[index];
    CheckWorker* own = &check.workers.ptr[worker];
    CheckedMesh made = CheckedMesh(0, 0, cast(uint) own.lacked.length, 0, worker);
    if ((*graph).needsMesh(chunk) || check.renderer.meshes.faceCountOf(graph.chunks.blockOf(chunk.slot), chunk.corner) > 0) {
        const(Quad)[] fresh = own.mesher.mesh(*graph, chunk, check.renderer.meshes.levelOf(graph.chunks.blockOf(chunk.slot), chunk.corner)).quads;
        made.lackCount = cast(uint) own.mesher.awaited.length;
        own.lacked.appendAll(own.mesher.awaited.slice());
        if ((*graph).needsMesh(chunk)) {
            made.faces = cast(uint) fresh.length;
            made.digest = lightDigestOf(fresh);
        }
    }
    check.results.ptr[index] = made;
}

void meshChecked(ref LocalWorld world, ref MeshCheck check) {
    foreach (ref worker; check.workers.slice()) {
        worker.lacked.clear();
    }
    check.results.resize(check.chunks.length);
    ParallelJob job = ParallelJob(&checkJob, &check, Deadline.init, check.chunks.length);
    world.streamer.executor().run(&job);
}

struct CheckCounts {
    uint checked;
    uint stale;
    uint lacking;
    uint relit;
    uint unknown;
    uint partial;
    uint mostMeshings;
    uint mostLightChanges;
    uint undrawn;
    LackTally partials;
    LackTally uncompared;
}

MeshChecks checkMeshes(FILE* report, ref const Renderer renderer, ref LocalWorld world) {
    world.joinAhead();
    double start = nowSeconds();
    MeshCheck check = MeshCheck(&world.graph, &renderer);
    foreach (worker; 0 .. world.streamer.executor().workers()) {
        check.workers.append(CheckWorker.init);
        check.workers.ptr[worker].mesher.setup(world.graph.layout.dimension);
    }
    Mesher mesher;
    mesher.setup(world.graph.layout.dimension);
    CheckCounts counts;
    foreach (slot; 0 .. world.graph.slotCount) {
        if (world.graph.isLive(slot) && world.graph.chunks.has(slot)) {
            foreach (index; 0 .. CORNER_COUNT) {
                ChunkSlot chunk = ChunkSlot(slot, cast(Corner) index);
                if (world.graph.chunks.at(chunk).state == ChunkState.populated && !world.graph.isBesideDropped(chunk)) {
                    check.chunks.append(chunk);
                }
            }
        }
        if (check.chunks.length >= CHECK_BATCH) {
            meshChecked(world, check);
            tallyChecked(report, renderer, world.graph, check, mesher, counts);
            check.chunks.clear();
        }
    }
    meshChecked(world, check);
    tallyChecked(report, renderer, world.graph, check, mesher, counts);
    const(Graph)* graph = &world.graph;
    fprintf(report, "meshes checked=%u stale=%u, of which %u draw fewer faces than they should, light differs=%u (checked in %.1fs)\n", counts.checked, counts.stale, counts.lacking, counts.relit, nowSeconds() - start);
    fprintf(report, "meshes drawn partial=%u, beside a chunk dropped or unloaded since meshing=%u, requeued for what they lacked %llu so far, most meshes of one drawn chunk %u; waits %zu in %zu KB\n", counts.partial, counts.unknown, graph.chunks.waits.requeued, counts.mostMeshings, graph.chunks.waits.count, waitBytesOf(graph.chunks.waits) / 1024);
    fprintf(report, "drawn light changes=%llu so far, most of one drawn chunk %u, changes of level %llu, not drawn while waiting %u\n", renderer.meshes.lightChangeCount, counts.mostLightChanges, renderer.meshes.levelChangeCount, counts.undrawn);
    counts.partials.print(report, "drawn partial");
    counts.uncompared.print(report, "uncompared");
    check.release();
    mesher.release();
    return MeshChecks(counts.stale, counts.relit, printUnwoken(report, renderer, world.graph));
}

void tallyChecked(FILE* report, ref const Renderer renderer, ref const Graph graph, ref const MeshCheck check, ref Mesher mesher, ref CheckCounts counts) {
    foreach (at, chunk; check.chunks.slice()) {
        uint slot = chunk.slot;
        uint index = chunk.corner;
        CheckedMesh made = check.results.ptr[at];
        size_t expected = made.faces;
        const(Awaited)[] lacked = check.lackedOf(made);
        Neighbourhood read = renderer.meshes.readOf(graph.chunks.blockOf(slot), chunk.corner);
        if (read == Neighbourhood.partial) {
            counts.partial += 1;
        }
        uint drawn = renderer.meshes.faceCountOf(graph.chunks.blockOf(slot), chunk.corner);
        counts.mostMeshings = higherOf(counts.mostMeshings, renderer.meshes.meshingsOf(graph.chunks.blockOf(slot), chunk.corner));
        counts.mostLightChanges = higherOf(counts.mostLightChanges, renderer.meshes.lightChangesOf(graph.chunks.blockOf(slot), chunk.corner));
        counts.checked += 1;
        if (read == Neighbourhood.partial) {
            counts.partials.add(graph, lacked);
        }
        if (!graph.isComparable(chunk, read, lacked) || graph.chunks.at(chunk).drawn == Drawn.lost) {
            counts.uncompared.add(graph, lacked);
            counts.unknown += 1;
            if (drawn == 0 && expected > 0) {
                counts.undrawn += 1;
            }
        } else {
            if (drawn == expected && drawn > 0 && renderer.meshes.digestOf(graph.chunks.blockOf(slot), chunk.corner) != made.digest) {
                if (counts.relit < STALE_MESHES_SHOWN) {
                    fprintf(report, "  stale light: slot %u corner %u, %u faces\n", slot, index, drawn);
                    printChecked(report, renderer, graph, chunk, mesher);
                }
                counts.relit += 1;
            }
            if (drawn < expected) {
                if (counts.lacking < STALE_MESHES_SHOWN) {
                    fprintf(report, "  stale mesh: slot %u corner %u draws %u faces, should draw %zu\n", slot, index, drawn, expected);
                    printChecked(report, renderer, graph, chunk, mesher);
                }
                counts.lacking += 1;
                counts.stale += 1;
            } else if (drawn > expected) {
                if (counts.stale - counts.lacking < STALE_MESHES_SHOWN) {
                    fprintf(report, "  stale mesh: slot %u corner %u draws %u faces, should draw %zu\n", slot, index, drawn, expected);
                    printChecked(report, renderer, graph, chunk, mesher);
                }
                counts.stale += 1;
            }
        }
    }
}

void printChecked(FILE* report, ref const Renderer renderer, ref const Graph graph, ChunkSlot chunk, ref Mesher mesher) {
    const(Quad)[] fresh = mesher.mesh(graph, chunk, renderer.meshes.levelOf(graph.chunks.blockOf(chunk.slot), chunk.corner)).quads;
    printHistory(report, renderer, graph, chunk, mesher.awaited.slice(), mesher, fresh);
}

uint printUnwoken(FILE* report, ref const Renderer renderer, ref const Graph graph) {
    uint unwoken = 0;
    uint readable = 0;
    foreach (slot; 0 .. graph.slotCount) {
        if (graph.isLive(slot) && graph.chunks.has(slot)) {
            foreach (index; 0 .. CORNER_COUNT) {
                ChunkSlot chunk = ChunkSlot(slot, cast(Corner) index);
                const(Chunk)* own = graph.chunks.at(chunk);
                if (own.state == ChunkState.populated && own.drawn == Drawn.partial && !own.isQueued && graph.chunks.waits.lackHeads.find(chunk) is null) {
                    const(SkyFaces)* held = renderer.meshes.skyFacesOf(graph.chunks.blockOf(slot), chunk.corner);
                    if (held !is null && isAllReadable(graph, held.awaited.slice())) {
                        readable += 1;
                    }
                    if (unwoken < STALE_MESHES_SHOWN) {
                        fprintf(report, "  unwoken: slot %u corner %u, chunk state %u, drawn partial, not queued, no wait held; uniform %s, needs a mesh %s, faces %u\n", slot, index, cast(uint) own.state, textFor(own.voxels.isUniform(), "yes", "no"), textFor(graph.needsMesh(chunk), "yes", "no"), renderer.meshes.faceCountOf(graph.chunks.blockOf(slot), chunk.corner));
                        if (held !is null) {
                            foreach (awaited; held.awaited.slice()) {
                                printAwaited(report, renderer, graph, chunk, "drawn mesh lacked", awaited);
                            }
                        }
                    }
                    unwoken += 1;
                }
            }
        }
    }
    fprintf(report, "drawn partial meshes not queued and waiting on nothing %u, of them every lack readable now %u\n", unwoken, readable);
    return unwoken;
}

bool isAllReadable(ref const Graph graph, const(Awaited)[] lacked) {
    foreach (awaited; lacked) {
        if (!isReadableNow(graph, awaited)) {
            return false;
        }
    }
    return true;
}

bool isReadableNow(ref const Graph graph, Awaited awaited) {
    if (!graph.isLive(awaited.slot)) {
        return false;
    } else if (awaited.part < CORNER_COUNT) {
        return graph.chunks.at(ChunkSlot(awaited.slot, cast(Corner) awaited.part)).state == ChunkState.populated;
    } else if (awaited.part < GROUND_PART) {
        return graph.neighborSlot(awaited.slot, cast(Face)(awaited.part - CORNER_COUNT)).exists;
    } else if (awaited.part == GROUND_PART) {
        return graph.nodeAt(awaited.slot).hasState && graph.horospheres.hasHorospheresAt(awaited.slot);
    } else {
        return graph.neighborSlot(awaited.slot, cast(Face)(awaited.part - RELIEF_PART)).exists;
    }
}

void printWaits(FILE* report, string name, ref const Graph graph) {
    const(Waits)* waits = &graph.chunks.waits;
    uint partial = 0;
    foreach (slot; 0 .. graph.slotCount) {
        if (graph.isLive(slot) && graph.chunks.has(slot)) {
            foreach (index; 0 .. CORNER_COUNT) {
                if (graph.chunks.at(ChunkSlot(slot, cast(Corner) index)).drawn == Drawn.partial) {
                    partial += 1;
                }
            }
        }
    }
    double perPartial = 0;
    if (partial > 0) {
        perPartial = cast(double) waits.count / partial;
    }
    fprintf(report, "%.*s waits: links %zu, lacks %zu, in %zu KB; drawn partial %u, links per drawn partial %.1f\n", cast(int) name.length, name.ptr, waits.count, waits.heads.current.used, waitBytesOf(*waits) / 1024, partial, perPartial);
}

size_t waitBytesOf(ref const Waits waits) {
    size_t links = waits.links.capacity * WaitLink.sizeof + waits.free.capacity * uint.sizeof;
    size_t heads = (waits.heads.current.capacity + waits.heads.previous.capacity) * (1 + HashSlot!(Awaited, uint).sizeof);
    size_t lackHeads = (waits.lackHeads.current.capacity + waits.lackHeads.previous.capacity) * (1 + HashSlot!(ChunkSlot, uint).sizeof);
    return links + heads + lackHeads;
}

void printHistory(FILE* report, ref const Renderer renderer, ref const Graph graph, ChunkSlot chunk, const(Awaited)[] fresh, ref const Mesher mesher, const(Quad)[] quads) {
    const(SkyFaces)* held = renderer.meshes.skyFacesOf(graph.chunks.blockOf(chunk.slot), chunk.corner);
    const(Chunk)* now = graph.chunks.at(chunk);
    if (held !is null) {
        MeshHistory past = held.history;
        fprintf(report, "    meshed at apply %u of %u, %s, read %s, drawn state %u, queued %s; own cells %s since; edited %s now %s, layered %s now %s, glowing %s now %s\n", past.sequence, renderer.meshes.meshedChunks, textFor(past.level == Level.fine, "fine", "coarse"), textFor(past.read == Neighbourhood.whole, "whole", "partial"), cast(uint) now.drawn, textFor(now.isQueued, "yes", "no"), textFor(past.cells == cellsDigestOf(now.voxels, graph.layout.dimension), "unchanged", "changed"), textFor(past.kept.has(Kept.edited), "yes", "no"), textFor(now.isEdited, "yes", "no"), textFor(past.kept.has(Kept.layered), "yes", "no"), textFor(now.isLayered, "yes", "no"), textFor(past.kept.has(Kept.glowing), "yes", "no"), textFor(now.isGlowing, "yes", "no"));
        fprintf(report, "      last rebuilt at apply %u; re-meshes not applied since %u; lamp light then %u emitters, record reused %u (0 none, 1 partly, 2 wholly); now %u emitters, %u lamp rays, lamps %s, glow around %s\n", past.rebuilt, past.unapplied, past.emitters, cast(uint) past.resumed, cast(uint) mesher.emitters.length, mesher.lampRays, textFor(graph.lamps == Glow.shown, "shown", "none"), textFor(graph.hasGlowAround(chunk), "yes", "no"));
        foreach (awaited; held.unappliedAwaited.slice()) {
            printAwaited(report, renderer, graph, chunk, "last re-mesh not applied lacked", awaited);
        }
        printFaceChanges(report, held.faces.slice(), quads);
        printReadsSince(report, renderer, graph, chunk, past.sequence, mesher.visited.list.slice());
        uint shared_ = 0;
        foreach (awaited; held.awaited.slice()) {
            if (isAmong(fresh, awaited)) {
                shared_ += 1;
            } else {
                printAwaited(report, renderer, graph, chunk, "drawn mesh lacked, fresh does not", awaited);
            }
        }
        foreach (awaited; fresh) {
            if (!isAmong(held.awaited.slice(), awaited)) {
                printAwaited(report, renderer, graph, chunk, "fresh mesh lacks, drawn did not", awaited);
            }
        }
        fprintf(report, "      lacked by both %u, of which a chunk said to be coming:\n", shared_);
        foreach (awaited; fresh) {
            if (awaited.part < CORNER_COUNT && renderer.meshes.batch.isComing(ChunkSlot(awaited.slot, cast(Corner) awaited.part)) && isAmong(held.awaited.slice(), awaited)) {
                printAwaited(report, renderer, graph, chunk, "both", awaited);
            }
        }
    }
}

void printFaceChanges(FILE* report, const(FaceSky)[] drawn, const(Quad)[] quads) {
    SkyFaces fresh;
    fillSkyFaces(fresh, quads, Flags!Lack.init);
    const(FaceSky)[] made = fresh.faces.slice();
    uint skyDiffers = 0;
    uint lampDiffers = 0;
    uint largestStep = 0;
    double largestLamp = 0;
    uint shown = 0;
    size_t first = 0;
    size_t second = 0;
    while (first < drawn.length && second < made.length) {
        if (drawn[first].place < made[second].place) {
            first += 1;
        } else if (drawn[first].place > made[second].place) {
            second += 1;
        } else {
            FaceSky was = drawn[first];
            FaceSky now = made[second];
            if (was.sky != now.sky) {
                skyDiffers += 1;
            }
            if (was.light != now.light) {
                lampDiffers += 1;
            }
            uint[CORNERS_PER_FACE] before;
            uint[CORNERS_PER_FACE] after;
            foreach (corner; 0 .. CORNERS_PER_FACE) {
                before[corner] = (was.sky >> (SKY_BITS * corner)) & SKY_MOST;
                after[corner] = (now.sky >> (SKY_BITS * corner)) & SKY_MOST;
                if (before[corner] > after[corner]) {
                    largestStep = higherOf(largestStep, before[corner] - after[corner]);
                } else {
                    largestStep = higherOf(largestStep, after[corner] - before[corner]);
                }
            }
            largestLamp = higherOf(largestLamp, fabs(cast(double) now.lamp - was.lamp));
            if ((was.sky != now.sky || was.light != now.light) && shown < FACE_CHANGES_SHOWN) {
                Quad quad = Quad(was.place);
                Vec3!int voxel = quad.voxel();
                fprintf(report, "        face at %d %d %d axis %zu sign %d: sky corners %u %u %u %u -> %u %u %u %u, lamp %.5f -> %.5f\n", voxel.x, voxel.y, voxel.z, quad.axis(), signOf(quad), before[0], before[1], before[2], before[3], after[0], after[1], after[2], after[3], cast(double) was.lamp, cast(double) now.lamp);
                shown += 1;
            }
            first += 1;
            second += 1;
        }
    }
    fprintf(report, "      faces drawn %zu, fresh %zu: sky differs on %u (largest corner step %u of %u), lamp light on %u (largest change %.5f)\n", drawn.length, made.length, skyDiffers, largestStep, SKY_MOST, lampDiffers, largestLamp);
    fresh.faces.release();
    fresh.awaited.release();
    fresh.unappliedAwaited.release();
}

void printReadsSince(FILE* report, ref const Renderer renderer, ref const Graph graph, ChunkSlot chunk, uint sequence, const(ChunkSlot)[] lampVisited) {
    Array!ChunkSlot reads;
    graph.touchChunksSurrounding(chunk, reads);
    touchChunksTracing(graph, chunk, reads);
    reads.appendAll(lampVisited);
    uint listed = 0;
    uint later = 0;
    foreach (index, read; reads.slice()) {
        if (!isAmongSlots(reads.slice()[0 .. index], read) && graph.isLive(read.slot) && graph.chunks.has(read.slot)) {
            listed += 1;
            const(Chunk)* other = graph.chunks.at(read);
            const(SkyFaces)* faces = renderer.meshes.skyFacesOf(graph.chunks.blockOf(read.slot), read.corner);
            if (faces !is null && (faces.history.sequence > sequence || faces.history.rebuilt > sequence)) {
                later += 1;
                if (later <= READS_SHOWN) {
                    MeshHistory past = faces.history;
                    fprintf(report, "        read slot %u corner %u: meshed at apply %u, rebuilt at %u, state %u, own cells %s since its mesh, layered %s now %s, glowing %s now %s\n", read.slot, cast(uint) read.corner, past.sequence, past.rebuilt, cast(uint) other.state, textFor(past.cells == cellsDigestOf(other.voxels, graph.layout.dimension), "unchanged", "changed"), textFor(past.kept.has(Kept.layered), "yes", "no"), textFor(other.isLayered, "yes", "no"), textFor(past.kept.has(Kept.glowing), "yes", "no"), textFor(other.isGlowing, "yes", "no"));
                }
            }
        }
    }
    fprintf(report, "      chunks around and on its lamp rays %u, of them meshed or rebuilt since %u\n", listed, later);
    reads.release();
}

bool isAmongSlots(const(ChunkSlot)[] list, ChunkSlot chunk) {
    foreach (held; list) {
        if (held == chunk) {
            return true;
        }
    }
    return false;
}

bool isAmong(const(Awaited)[] list, Awaited awaited) {
    foreach (held; list) {
        if (held == awaited) {
            return true;
        }
    }
    return false;
}

void printAwaited(FILE* report, ref const Renderer renderer, ref const Graph graph, ChunkSlot waiter, string label, Awaited awaited) {
    MaybeIndex!uint link = graph.chunks.waits.linkOf(awaited, waiter);
    int registration = -1;
    if (link.exists) {
        registration = graph.chunks.waits.links.ptr[link.value].registration;
    }
    fprintf(report, "      %.*s slot %u part %u (node %s), still awaited %s (registration %d: -1 none, 0 meshed, 1 carried, 2 deferred): ", cast(int) label.length, label.ptr, awaited.slot, awaited.part, textFor(graph.isLive(awaited.slot), "live", "free"), textFor(graph.chunks.waits.isAwaitingSinceMeshed(awaited, waiter), "yes", "no"), registration);
    if (!graph.isLive(awaited.slot)) {
        fprintf(report, "slot free\n");
    } else if (awaited.part < CORNER_COUNT) {
        ChunkSlot lacked = ChunkSlot(awaited.slot, cast(Corner) awaited.part);
        const(Streamer)* streamer = renderer.meshes.batch.streamer;
        MaybeIndex!uint index = renderer.meshes.batch.nearby.indexOf(awaited.slot);
        bool building = false;
        long shown = -1;
        if (index.exists) {
            shown = index.value;
            foreach (held; streamer.waiting.slice()) {
                if (held == index.value) {
                    building = true;
                }
            }
        }
        fprintf(report, "chunk state %u, coming %s, scan pending %s, node content %u, nearby index %lld of %zu, scan cursor %u, waiting on its building %s\n", cast(uint) graph.chunks.at(lacked).state, textFor(renderer.meshes.batch.isComing(lacked), "yes", "no"), textFor(streamer.isScanPending(awaited.slot), "yes", "no"), cast(uint) graph.nodeAt(awaited.slot).content, shown, renderer.meshes.batch.nearby.nodes.length, streamer.scanCursor, textFor(building, "yes", "no"));
    } else if (awaited.part < GROUND_PART) {
        fprintf(report, "neighbour across face %u %s\n", awaited.part - CORNER_COUNT, textFor(graph.neighborSlot(awaited.slot, cast(Face)(awaited.part - CORNER_COUNT)).exists, "made", "missing"));
    } else if (awaited.part > GROUND_PART) {
        fprintf(report, "neighbour for relief across face %u %s\n", awaited.part - RELIEF_PART, textFor(graph.neighborSlot(awaited.slot, cast(Face)(awaited.part - RELIEF_PART)).exists, "made", "missing"));
    } else {
        fprintf(report, "node state %s, grounds %s\n", textFor(graph.nodeAt(awaited.slot).hasState, "ready", "missing"), textFor(graph.horospheres.hasHorospheresAt(awaited.slot), "stored", "missing"));
    }
}

enum LackKind : ubyte {
    chunk,
    face,
    stateless,
    undiscovered,
}

struct LackTally {
    uint[LackKind.max + 1] by;
    uint groundOnly;

    void add(ref const Graph graph, const(Awaited)[] lacked) {
        Flags!LackKind kinds;
        foreach (awaited; lacked) {
            if (awaited.part < CORNER_COUNT) {
                kinds.set(LackKind.chunk);
            } else if (awaited.part != GROUND_PART) {
                kinds.set(LackKind.face);
            } else if (!graph.nodeAt(awaited.slot).hasState) {
                kinds.set(LackKind.stateless);
            } else {
                kinds.set(LackKind.undiscovered);
            }
        }
        foreach (kind; 0 .. LackKind.max + 1) {
            if (kinds.has(cast(LackKind) kind)) {
                by[kind] += 1;
            }
        }
        if (!kinds.has(LackKind.chunk) && !kinds.has(LackKind.face) && (kinds.has(LackKind.stateless) || kinds.has(LackKind.undiscovered))) {
            groundOnly += 1;
        }
    }

    void print(FILE* report, string name) const {
        fprintf(report, "  %.*s now lacking chunks %u, node faces %u, node state %u, node grounds %u, ground data alone %u\n", cast(int) name.length, name.ptr, by[LackKind.chunk], by[LackKind.face], by[LackKind.stateless], by[LackKind.undiscovered], groundOnly);
    }
}

bool isComparable(ref const Graph graph, ChunkSlot chunk, Neighbourhood drawn, const(Awaited)[] lacked) {
    if (drawn == Neighbourhood.whole) {
        return lacked.length == 0;
    } else {
        foreach (awaited; lacked) {
            if (!graph.chunks.waits.isAwaitingSinceMeshed(awaited, chunk)) {
                return false;
            }
        }
        return true;
    }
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

void measureFlight(FILE* report, FILE* checks, ref Renderer renderer, ref Game game, Detail detail, uint legs, ref BenchSummary summary) {
    game.mode = MovementMode.noclip;
    uint late = 0;
    SkyTally flight;
    ulong[Wake.max + 1] wokenBefore = game.world.graph.chunks.waits.requeuedBy;
    renderer.meshes.meshTally = MeshTally(renderer.meshes.meshedChunks);
    renderer.meshes.batch.tally = PassTally.init;
    foreach (leg; 0 .. legs) {
        fprintf(report, "flight leg %u from depth %u, %.2f above the ground, %.2f from the anchor:\n", leg + 1, game.world.graph.depthOf(game.world.graph.slotOf(game.characterState.position.node).value), cast(double) game.altitude.value, acosh(farEyeOf(game.world).c[3]));
        late += measureLeg(report, renderer, game, detail, flight, summary.within);
        summary.legs += 1;
        printWaits(checks, "leg", game.world.graph);
        printMemory(report, game.world);
        printTileCounts(report, game.world);
        printStuckTiles(report, game.world);
        fflush(report);
    }
    fprintf(checks, "flight: %u of %u frames over %.1fms\n", late, legs * BENCH_MOVE_FRAMES, FRAME_DEADLINE_MS);
    printMeshTally(checks, "flight", renderer.meshes.meshTally, wokenBefore, game.world.graph.chunks.waits.requeuedBy);
    printPassTally(checks, "flight", renderer.meshes.batch.tally);
    summary.flight = PhaseSummary.of(late, 0, renderer.meshes.batch.tally);
    flight.printSlowest(checks, "flight");
    flight.print(checks, "flight");
    flight.release();
}

void settleFrame(ref Renderer renderer, ref Game game, SkyTally*[] tallies) {
    double frameStart = nowSeconds();
    game.step(FrameInput.init, Time(cast(float) BENCH_FRAME_SECONDS));
    renderer.beginFrame();
    renderer.render(game.world, game.character.walkSpeed, Time(cast(float) BENCH_FRAME_SECONDS));
    drainSky(renderer, game.world, tallies);
    pauseUntilFrameEnd(game.world, frameStart);
}

void printUnsettled(FILE* report, ref const Renderer renderer, ref const LocalWorld world, uint frame) {
    const(Streamer)* streamer = &world.streamer;
    const(Graph)* graph = &world.graph;
    uint pendingScans = 0;
    foreach (ref node; world.cachedNodes) {
        if (streamer.isScanPending(node.slot)) {
            pendingScans += 1;
        }
    }
    fprintf(report, "unsettled at frame %u: nearby stage %u building %s, radius cut %.3f, published cut %.3f; chunks in flight %u, buildings in flight %u, queued %zu and urgent %zu, nodes waiting on a building %zu, scan cursor %u of %zu, nodes due a scan %u, awaited scans %zu, camera %s; meshes queued %u, put off for coming chunks %zu\n", frame, cast(uint) world.nearbyStage, textFor(world.nearby[world.published].isBuilding(), "yes", "no"), cast(double) world.radiusCut, cast(double) world.publishedCut, streamer.inFlight, streamer.buildingsInFlight, streamer.buildingSlots.length, streamer.urgentBuildingSlots.length, streamer.waiting.length, streamer.scanCursor, world.cachedNodes.length, pendingScans, streamer.awaited.length, textFor(streamer.rest == Rest.resting, "resting", "moving"), renderer.meshBacklog(), renderer.meshes.batch.held.length);
    uint shown = 0;
    foreach (index; streamer.waiting.slice()) {
        if (shown < STALE_MESHES_SHOWN && index < world.cachedNodes.length) {
            uint slot = world.cachedNodes[index].slot;
            fprintf(report, "  waiting node slot %u: building queued %s, urgent %s, building held %s, finished %s, content %u\n", slot, textFor(graph.structures.at(slot).isBuildingQueued, "yes", "no"), textFor(graph.structures.at(slot).isBuildingUrgent, "yes", "no"), textFor(graph.structures.buildingAt(slot) !is null, "yes", "no"), textFor(graph.isFinished(slot), "yes", "no"), cast(uint) graph.nodeAt(slot).content);
            shown += 1;
        }
    }
    uint[ChunkState.max + 1] states;
    uint[Drawn.max + 1] drawn;
    uint unlisted = 0;
    foreach (chunk; graph.chunks.pending()) {
        states[graph.chunks.at(chunk).state] += 1;
        drawn[graph.chunks.at(chunk).drawn] += 1;
        if (!world.nearby[world.published].indexOf(chunk.slot).exists) {
            unlisted += 1;
        }
    }
    fprintf(report, "  queued meshes by chunk state:");
    foreach (kind, name; ENUM_NAMES!ChunkState) {
        fprintf(report, " %.*s %u", cast(int) name.length, name.ptr, states[kind]);
    }
    fprintf(report, "; by drawn:");
    foreach (kind, name; ENUM_NAMES!Drawn) {
        fprintf(report, " %.*s %u", cast(int) name.length, name.ptr, drawn[kind]);
    }
    fprintf(report, "; outside the list %u\n", unlisted);
}

void printSettledSet(FILE* report, ref const LocalWorld world, AwaitedTally before, float cutBefore, NearbyStats statsBefore) {
    fprintf(report, "settle began with radius cut %.3f (published %.3f), rebuilds published %u, narrowed %u, abandoned %u\n", cast(double) cutBefore, cast(double) world.publishedCut, world.nearbyStats.publishes - statsBefore.publishes, world.nearbyStats.narrowings - statsBefore.narrowings, world.nearbyStats.abandons - statsBefore.abandons);
    const(Graph)* graph = &world.graph;
    const(NearbyScratch)* set = &world.nearby[world.published];
    const(Streamer)* streamer = &world.streamer;
    size_t[NodeContent.max + 1] contents;
    size_t inRange = 0;
    size_t outOfRange = 0;
    size_t missing = 0;
    size_t deepBuried = 0;
    size_t deepBlocking = 0;
    size_t deepBlockingBuried = 0;
    foreach (ref node; set.nodes.slice()) {
        contents[graph.nodeAt(node.slot).content] += 1;
        if (graph.nodeAt(node.slot).content == NodeContent.deep) {
            bool buried = graph.nodeAt(node.slot).exposure == Exposure.buried;
            if (buried) {
                deepBuried += 1;
            }
            uint open = 0;
            foreach (side; 0 .. FACE_COUNT) {
                MaybeIndex!uint neighbor = graph.neighborSlot(node.slot, cast(Face) side);
                if (!set.isInner(node) && set.isWithinReach(node, cast(Face) side) && (!neighbor.exists || !set.indexOf(neighbor.value).exists)) {
                    open += 1;
                }
            }
            if (open > 0) {
                deepBlocking += 1;
                if (buried) {
                    deepBlockingBuried += 1;
                }
            }
        }
        foreach (index; 0 .. CORNER_COUNT) {
            Corner corner = cast(Corner) index;
            ChunkState state = graph.chunks.at(ChunkSlot(node.slot, corner)).state;
            bool within = streamer.isInRange(*graph, node, corner);
            if (isResident(state) && within) {
                inRange += 1;
            } else if (isResident(state)) {
                outOfRange += 1;
            } else if (within) {
                missing += 1;
            }
        }
    }
    Bits reached;
    reached.cover(set.nodes.length);
    Array!uint queue;
    uint first = world.cameraNearbyIndex().value;
    queue.append(first);
    reached.set(first);
    size_t head = 0;
    size_t outside = 0;
    size_t unmade = 0;
    size_t unresolved = 0;
    while (head < queue.length) {
        NearbyNode current = set.nodes.ptr[queue.ptr[head]];
        head += 1;
        NodeContent content = graph.nodeAt(current.slot).content;
        if (!set.isInner(current) && (content == NodeContent.unknown || content == NodeContent.shallow)) {
            unresolved += 1;
        }
        if (set.isInner(current) || content == NodeContent.holding) {
            foreach (index; 0 .. FACE_COUNT) {
                Face side = cast(Face) index;
                if (set.isWithinReach(current, side)) {
                    MaybeIndex!uint neighbor = graph.neighborSlot(current.slot, side);
                    MaybeIndex!uint listed;
                    if (neighbor.exists) {
                        listed = set.indexOf(neighbor.value);
                    }
                    if (!neighbor.exists) {
                        unmade += 1;
                    } else if (!listed.exists) {
                        outside += 1;
                    } else if (!reached.has(listed.value)) {
                        reached.set(listed.value);
                        queue.append(listed.value);
                    }
                }
            }
        }
    }
    fprintf(report, "settled set: nodes %zu, reached afresh from the camera %zu (unresolved %zu, sides in reach to nodes outside the set %zu, unmade %zu); by content", set.nodes.length, queue.length, unresolved, outside, unmade);
    foreach (kind, name; ENUM_NAMES!NodeContent) {
        fprintf(report, " %.*s %zu", cast(int) name.length, name.ptr, contents[kind]);
    }
    AwaitedTally now = streamer.awaitedTally;
    fprintf(report, "; deep judged buried %zu, deep with a side in reach to a node outside the set %zu (judged buried %zu)", deepBuried, deepBlocking, deepBlockingBuried);
    fprintf(report, "; chunks resident in range %zu, resident out of range %zu, not loaded in range %zu; awaited scans asked %llu, nodes scanned %llu, chunks planned %llu (farthest %.2f) of %llu fresh chunks planned\n", inRange, outOfRange, missing, now.asked - before.asked, now.scanned - before.scanned, now.planned - before.planned, cast(double) now.farthest, now.freshPlans - before.freshPlans);
    queue.release();
    reached.release();
}

void measureSettle(FILE* report, FILE* checks, ref Renderer renderer, ref Game game, Detail detail, ref BenchSummary summary) {
    SkyTally sky;
    SkyTally*[1] tallies = [&sky];
    AwaitedTally awaitedBefore = game.world.streamer.awaitedTally;
    float cutBefore = game.world.radiusCut;
    NearbyStats statsBefore = game.world.nearbyStats;
    ulong[Wake.max + 1] wokenBefore = game.world.graph.chunks.waits.requeuedBy;
    renderer.meshes.meshTally = MeshTally(renderer.meshes.meshedChunks);
    renderer.meshes.batch.tally = PassTally.init;
    settleFrame(renderer, game, tallies[]);
    uint frames = 1;
    while (frames < BENCH_SETTLE_FRAMES && (renderer.meshBacklog() > 0 || !game.world.isWorldgenSettled())) {
        if (frames + SETTLE_SNAPSHOT_FRAMES == BENCH_SETTLE_FRAMES) {
            printUnsettled(checks, renderer, game.world, frames);
        }
        settleFrame(renderer, game, tallies[]);
        frames += 1;
    }
    if (frames == BENCH_SETTLE_FRAMES) {
        printUnsettled(checks, renderer, game.world, frames);
    }
    printMeshTally(checks, "settle", renderer.meshes.meshTally, wokenBefore, game.world.graph.chunks.waits.requeuedBy);
    printPassTally(checks, "settle", renderer.meshes.batch.tally);
    summary.settle = PhaseSummary.of(0, 0, renderer.meshes.batch.tally);
    summary.settleFrames = frames;
    sky.printSlowest(checks, "settle");
    sky.print(report, "settle");
    sky.release();
    LoadedAround around;
    around.count(game.world);
    fprintf(checks, "stopped after the flight for %u frames (at most %u): %s, nearby %zu nodes reaching %.2f\n", frames, BENCH_SETTLE_FRAMES, textFor(game.world.isWorldgenSettled(), "settled", "still loading"), game.world.cachedNodes.length, cast(double)(game.world.loadRadius() - game.world.radiusCut));
    printSettledSet(checks, game.world, awaitedBefore, cutBefore, statsBefore);
    around.print(report);
    around.release();
    summary.settled = checkMeshes(checks, renderer, game.world);
    printWaits(checks, "settle", game.world.graph);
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

enum uint STEP_BANDS = 5;
immutable double[STEP_BANDS - 1] STEP_EDGES = [1.5, 4.5, 15.5, 50.5];
enum uint DISTANCE_BANDS = 6;
enum double WEBER_FRACTION = 0.02;
enum double SEEING_ROWS = 1080;
enum double LEAST_CHUNK_PIXELS = 4;
enum double INSIDE_SKY = 0.1;
enum double LEVEL_TILT = 0.5;

enum float OPEN_NUDGE = 0.5f;
enum float ON_PLANE = 1e-4f;
enum uint MOST_SIGHT_NODES = 512;

enum FaceClass : ubyte {
    up,
    side,
    under,
    inside,
}

enum SkyMark : ubyte {
    placed,
    lamps,
    visible,
    crossed,
    lampVisible,
}

enum LampCause : ubyte {
    zone,
    arrived,
    other,
}

LampCause lampCauseOf(ref const SkyEvent event) {
    if (event.marks.has(SkyMark.crossed)) {
        return LampCause.zone;
    } else if (event.arrived[0] + event.arrived[1] + event.arrived[2] + event.arrived[4] + event.arrived[5] + event.arrived[6] + event.arrived[NODE_MADE] > 0) {
        return LampCause.arrived;
    } else {
        return LampCause.other;
    }
}

struct SkyEvent {
    double largest = 0;
    double mean = 0;
    double distance = 0;
    double change = 0;
    double lampChange = 0;
    double lampSteps = 0;
    double hidden = 0;
    ChunkId chunk;
    FaceClass face;
    Flags!Lack lacked;
    Flags!SkyMark marks;
    uint[ARRIVAL_KINDS] arrived;
}

enum Cause : ubyte {
    switched,
    deepMixed,
    deepAir,
    deepRock,
    chunk,
    nodeMade,
    groundData,
    other,
}

Cause causeOf(ref const SkyEvent event) {
    if (event.marks.has(SkyMark.crossed)) {
        return Cause.switched;
    } else if (event.arrived[6] > 0) {
        return Cause.deepMixed;
    } else if (event.arrived[5] > 0) {
        return Cause.deepAir;
    } else if (event.arrived[4] > 0) {
        return Cause.deepRock;
    } else if (event.arrived[0] + event.arrived[1] + event.arrived[2] > 0) {
        return Cause.chunk;
    } else if (event.arrived[NODE_MADE] > 0) {
        return Cause.nodeMade;
    } else if (event.arrived[GROUND_CAME] > 0) {
        return Cause.groundData;
    } else {
        return Cause.other;
    }
}

uint stepBand(double step) {
    uint band = 0;
    while (band < STEP_EDGES.length && step > STEP_EDGES[band]) {
        band += 1;
    }
    return band;
}

Vec4!double regionPoint(Mat4!float toNearby, ChunkLayout layout, Vec3!float grid) {
    Vec4!double made = (toNearby * Vec4!float([layout.gridToCube(grid.x), layout.gridToCube(grid.y), layout.gridToCube(grid.z), 1])).as!double();
    return made * (1 / sqrt(-made.minkowski(made)));
}

Vec4!double regionNormal(Mat4!float toNearby, ChunkLayout layout, Vec3!float grid, Vec4!double point, uint facing) {
    Vec4!double[3] along;
    foreach (axis; 0 .. 3) {
        Vec3!float moved = grid;
        moved[axis] += 0.5f;
        along[axis] = tangentToward(point, regionPoint(toNearby, layout, moved));
    }
    uint axis = facing / 2;
    Vec4!double first = along[(axis + 1) % 3];
    Vec4!double second = along[(axis + 2) % 3];
    second = second - first * (second.minkowski(first) / first.minkowski(first));
    Vec4!double normal = along[axis] - first * (along[axis].minkowski(first) / first.minkowski(first)) - second * (along[axis].minkowski(second) / second.minkowski(second));
    normal = normal * (1 / sqrt(normal.minkowski(normal)));
    if (facing % 2 == 0) {
        normal = normal * -1.0;
    }
    return normal;
}

FaceClass faceClassOf(double brighter, Vec4!double point, Vec4!double normal, ref const LitAirs lit) {
    if (brighter < INSIDE_SKY * SKY_MOST) {
        return FaceClass.inside;
    } else if (lit.count == 0) {
        return FaceClass.side;
    } else {
        Vec4!double up = lit.airs[0].normal + point * lit.airs[0].normal.minkowski(point);
        double tilt = normal.minkowski(up) / sqrt(up.minkowski(up));
        if (tilt > LEVEL_TILT) {
            return FaceClass.up;
        } else if (tilt < -LEVEL_TILT) {
            return FaceClass.under;
        } else {
            return FaceClass.side;
        }
    }
}

Maybe!Face leavingFace(Ray ray) {
    Maybe!Face found;
    foreach (index; 0 .. FACE_COUNT) {
        Face face = cast(Face) index;
        if (!found.exists && (isBeyond(face, ray.start) || (isOnPlane(face.normal, ray.start.v) && face.normal.minkowski(ray.heading.v) > 0))) {
            found = Maybe!Face.of(face);
        }
    }
    return found;
}

bool isSeenFrom(ref const LocalWorld world, Vec4!double target) {
    const(Graph)* graph = &world.graph;
    const(NearbyScratch)* nearby = &world.nearby[world.published];
    uint slot = graph.slotOf(world.cameraPosition.node).value;
    Motion!double fromNearby = nearby.nodes.ptr[world.cameraNearbyIndex().value].transform.as!double().inverse();
    Vec4!double start = (world.cameraPosition.local * Point!float.origin()).v.as!double();
    Vec4!double aim = fromNearby * target;
    aim = aim * (1 / sqrt(-aim.minkowski(aim)));
    Vec4!double toward = tangentToward(start, aim);
    Ray ray = Ray(Point!float(start.as!float()), Normal!float((toward * (1 / sqrt(toward.minkowski(toward)))).as!float()));
    float limit = cast(float) tanh(acosh(higherOf(-start.minkowski(aim), 1.0)));
    float along = 0;
    uint visited = 0;
    Maybe!Face outside = leavingFace(ray);
    while (outside.exists && visited < MOST_SIGHT_NODES) {
        MaybeIndex!uint over = graph.neighborSlot(slot, outside.value);
        if (over.exists) {
            slot = over.value;
            ray = ray.movedBy(outside.value.mirror);
            outside = leavingFace(ray);
        } else {
            outside = Maybe!Face.init;
        }
        visited += 1;
    }
    visited = 0;
    bool blocked = false;
    bool ended = false;
    while (!blocked && !ended && visited < MOST_SIGHT_NODES) {
        blocked = isBlockedIn(*graph, slot, ray, limit);
        Maybe!Face exit;
        float exitAt = limit;
        foreach (index; 0 .. FACE_COUNT) {
            Face face = cast(Face) index;
            Maybe!float crossed = ray.crossing(face.normal);
            if (face.normal.minkowski(ray.heading.v) > 0 && crossed.exists && crossed.value > along && crossed.value < exitAt) {
                exitAt = crossed.value;
                exit = Maybe!Face.of(face);
            }
        }
        foreach (index; 0 .. FACE_COUNT) {
            Face face = cast(Face) index;
            MaybeIndex!uint beside = graph.neighborSlot(slot, face);
            if (!blocked && beside.exists && isOnPlane(face.normal, ray.at(along)) && isOnPlane(face.normal, ray.at(exitAt))) {
                blocked = isBlockedIn(*graph, beside.value, ray.movedBy(face.mirror), limit);
            }
        }
        MaybeIndex!uint next;
        if (exit.exists) {
            next = graph.neighborSlot(slot, exit.value);
        }
        if (next.exists) {
            slot = next.value;
            ray = ray.movedBy(exit.value.mirror);
            along = exitAt;
        } else {
            ended = true;
        }
        visited += 1;
    }
    return !blocked;
}

bool isOnPlane(Normal!float plane, Vec4!float point) {
    return fabs(plane.minkowski(point)) <= ON_PLANE * point.c[3];
}

bool isBlockedIn(ref const Graph graph, uint slot, Ray ray, float limit) {
    bool blocked = false;
    if (graph.chunks.has(slot)) {
        foreach (index; 0 .. CORNER_COUNT) {
            Corner corner = cast(Corner) index;
            const(Chunk)* chunk = graph.chunks.at(ChunkSlot(slot, corner));
            if (!blocked && chunk.state == ChunkState.populated && castThroughChunk(chunk.voxels, graph.layout, ray.movedBy(corner.nodeToCorner), limit, plainSolid).exists) {
                blocked = true;
            }
        }
    }
    return blocked;
}

SkyEvent skyEventOf(ref const SkyChange change, ref Renderer renderer, ref const LocalWorld world) {
    SkyEvent made;
    made.chunk = ChunkId(world.graph.idAt(change.chunk.slot), change.chunk.corner);
    made.lacked = change.lacked;
    made.arrived = change.arrived;
    made.marks.put(SkyMark.lamps, change.lampsBefore != change.lampsAfter);
    made.marks.put(SkyMark.crossed, change.pairing == Pairing.crossed);
    made.largest = change.largest;
    if (change.compared > 0) {
        made.mean = cast(double) change.steps / change.compared;
    }
    const(NearbyScratch)* nearby = &world.nearby[world.published];
    MaybeIndex!uint index = nearby.indexOf(change.chunk.slot);
    if (index.exists) {
        made.marks.set(SkyMark.placed);
        Motion!float transform = nearby.nodes.ptr[index.value].transform;
        Point!float eye = world.cameraInNearbyFrame() * Point!float.origin();
        made.distance = acosh(higherOf(cast(double) eye.coshDistance(transform * change.chunk.corner.cubeCenter), 1.0));
        double chunkPixels = CHUNK_DIMENSION * cellLengthOf(world.graph.layout) * SEEING_ROWS / (2 * tanf(HALF_VERTICAL_FOV.value) * sinh(made.distance));
        if (chunkPixels >= LEAST_CHUNK_PIXELS) {
            double gain = postSettings(world, Time(0)).gain;
            Mat4!float toNearby = transform.m * cubeToNode(change.chunk.corner);
            Vec4!double camera = eye.v.as!double();
            const(LitAirs)* lit = &renderer.meshes.airsAround;
            foreach (region; 0 .. SKY_REGIONS) {
                if (change.corners[region] > 0 && change.cornersAfter[region] > 0) {
                    double before = cast(double) change.before[region] / change.corners[region];
                    double after = cast(double) change.after[region] / change.cornersAfter[region];
                    double lampBefore = change.lampBefore[region] / change.corners[region];
                    double lampAfter = change.lampAfter[region] / change.cornersAfter[region];
                    if (before != after || lampBefore != lampAfter) {
                        uint facing = regionFacing(region);
                        Vec3!float grid;
                        foreach (axis; 0 .. 3) {
                            grid[axis] = cast(float) change.places[region][axis] / change.corners[region];
                        }
                        grid[facing / 2] += OPEN_NUDGE * (cast(float)(facing % 2) * 2 - 1);
                        Vec4!double point = regionPoint(toNearby, world.graph.layout, grid);
                        Vec4!double normal = regionNormal(toNearby, world.graph.layout, grid, point, facing);
                        if (normal.minkowski(camera) > 0) {
                            double sky = skyOnFace(*lit, renderer.airTables, point, normal);
                            double lightBefore = before / SKY_MOST * sky + LIGHT_FLOOR;
                            double lightAfter = after / SKY_MOST * sky + LIGHT_FLOOR;
                            double shift = fabs(lightAfter - lightBefore) / higherOf(lightAfter, lightBefore);
                            double lampShift = fabs(lampAfter - lampBefore) / higherOf(lightAfter + lampAfter, lightBefore + lampBefore);
                            if (lampShift > WEBER_FRACTION && lampShift > made.lampChange && isSeenFrom(world, point)) {
                                made.lampChange = lampShift;
                                made.marks.set(SkyMark.lampVisible);
                                double kept = gain * pow(FOG_VISIBILITY_THRESHOLD, pow(made.distance * world.seenDensity(), world.view.fogSharpness));
                                made.lampSteps = CHANNEL_MOST * fabs(linearToSrgb(cast(float) lowerOf(kept * (lightAfter + lampAfter), 1.0)) - linearToSrgb(cast(float) lowerOf(kept * (lightBefore + lampBefore), 1.0)));
                            }
                            if (shift > WEBER_FRACTION && shift > made.change) {
                                if (isSeenFrom(world, point)) {
                                    made.change = shift;
                                    made.marks.set(SkyMark.visible);
                                    made.face = faceClassOf(higherOf(before, after), point, normal, *lit);
                                } else {
                                    made.hidden = higherOf(made.hidden, shift);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    return made;
}

struct SkyTally {
    ulong events;
    ulong unplaced;
    ulong hiddenChanges;
    ulong lampChanges;
    ulong[STEP_BANDS] byLargest;
    ulong[STEP_BANDS] byMean;
    ulong[DISTANCE_BANDS] byDistance;
    ulong visible;
    ulong crossedVisible;
    ulong[DISTANCE_BANDS] visibleByDistance;
    ulong[FaceClass.max + 1] visibleBy;
    ulong[Lack.max + 1] visibleLacked;
    ulong visibleWhole;
    ulong[ARRIVAL_KINDS] visibleArrived;
    ulong[Cause.max + 1] byCause;
    ulong[Cause.max + 1] lampsByCause;
    double[Cause.max + 1] shiftByCause = 0;
    double visibleShift = 0;
    double largestShift = 0;
    HashMap!(ChunkId, uint) seen;
    uint seenChunks;
    uint mostSeen;
    ulong lampVisible;
    ulong[LampCause.max + 1] lampByCause;
    double[LampCause.max + 1] lampShiftByCause = 0;
    double[LampCause.max + 1] lampStepsByCause = 0;
    double[LampCause.max + 1] mostLampSteps = 0;
    double[LampCause.max + 1] lampDistance = 0;
    ulong[LampCause.max + 1] lampStepped;
    double largestLampShift = 0;
    HashMap!(ChunkId, uint) lampSeen;
    uint lampChunks;
    uint mostLampSeen;
    MeshCost slowest;

    void printSlowest(FILE* report, const(char)[] name) const {
        fprintf(report, "%.*s: slowest mesh %.2fms, %u emitters, %u faces, %s\n", cast(int) name.length, name.ptr, slowest.milliseconds, slowest.emitters, slowest.faces, textFor(slowest.level == Level.fine, "fine", "coarse"));
    }

    void noteLamp(ref const SkyEvent event) {
        if (event.marks.has(SkyMark.placed) && event.marks.has(SkyMark.lampVisible)) {
            lampVisible += 1;
            LampCause cause = lampCauseOf(event);
            lampByCause[cause] += 1;
            lampShiftByCause[cause] += event.lampChange;
            largestLampShift = higherOf(largestLampShift, event.lampChange);
            lampStepsByCause[cause] += event.lampSteps;
            mostLampSteps[cause] = higherOf(mostLampSteps[cause], event.lampSteps);
            if (event.lampSteps >= 1) {
                lampStepped[cause] += 1;
            }
            lampDistance[cause] += event.distance;
            uint count = 1;
            uint* held = lampSeen.find(event.chunk);
            if (held !is null) {
                count = *held + 1;
            } else {
                lampChunks += 1;
            }
            lampSeen.insert(event.chunk, count);
            mostLampSeen = higherOf(mostLampSeen, count);
        }
    }

    void note(ref const SkyEvent event) {
        noteLamp(event);
        events += 1;
        byLargest[stepBand(event.largest)] += 1;
        byMean[stepBand(event.mean)] += 1;
        if (event.marks.has(SkyMark.lamps)) {
            lampChanges += 1;
        }
        if (!event.marks.has(SkyMark.visible) && event.hidden > 0) {
            hiddenChanges += 1;
        }
        if (!event.marks.has(SkyMark.placed)) {
            unplaced += 1;
        } else {
            uint band = lowerOf(cast(uint) event.distance, DISTANCE_BANDS - 1);
            byDistance[band] += 1;
            if (event.marks.has(SkyMark.visible)) {
                visible += 1;
                if (event.marks.has(SkyMark.crossed)) {
                    crossedVisible += 1;
                }
                visibleByDistance[band] += 1;
                visibleBy[event.face] += 1;
                visibleShift += event.change;
                largestShift = higherOf(largestShift, event.change);
                if (event.lacked.bits == 0) {
                    visibleWhole += 1;
                }
                foreach (kind; 0 .. ARRIVAL_KINDS) {
                    visibleArrived[kind] += event.arrived[kind];
                }
                Cause cause = causeOf(event);
                byCause[cause] += 1;
                shiftByCause[cause] += event.change;
                if (event.marks.has(SkyMark.lamps)) {
                    lampsByCause[cause] += 1;
                }
                foreach (lack; 0 .. Lack.max + 1) {
                    if (event.lacked.has(cast(Lack) lack)) {
                        visibleLacked[lack] += 1;
                    }
                }
                uint count = 1;
                uint* held = seen.find(event.chunk);
                if (held !is null) {
                    count = *held + 1;
                } else {
                    seenChunks += 1;
                }
                seen.insert(event.chunk, count);
                mostSeen = higherOf(mostSeen, count);
            }
        }
    }

    void print(FILE* report, const(char)[] name) const {
        fprintf(report, "%.*s light changes %llu (%llu with lamp light changed, %llu outside the nearby set); by largest step of a face corner's sky share kept in both meshes (of 255):", cast(int) name.length, name.ptr, events, lampChanges, unplaced);
        printSteps(report, byLargest);
        fprintf(report, "; by mean corner step:");
        printSteps(report, byMean);
        fprintf(report, "; by distance:");
        printDistances(report, byDistance);
        fprintf(report, "\n%.*s visible light changes %llu (same level and lighting %llu, across a change of level or lighting %llu) in %u chunks, most for one chunk %u, final light shift mean %.3f largest %.3f; by distance:", cast(int) name.length, name.ptr, visible, visible - crossedVisible, crossedVisible, seenChunks, mostSeen, visibleShift / higherOf(visible, 1UL), largestShift);
        printDistances(report, visibleByDistance);
        fprintf(report, "; faces up %llu, side %llu, under %llu, inside %llu; the mesh before lacked buried %llu, unmade %llu, dropped %llu, fresh %llu, ground data %llu, nothing %llu\n", visibleBy[FaceClass.up], visibleBy[FaceClass.side], visibleBy[FaceClass.under], visibleBy[FaceClass.inside], visibleLacked[Lack.buried], visibleLacked[Lack.unmade], visibleLacked[Lack.dropped], visibleLacked[Lack.fresh], visibleLacked[Lack.ground], visibleWhole);
        fprintf(report, "%.*s hidden from the eye by blocks %llu; chunks the visible changes' meshes lacked that came since: rock %llu, air %llu, mixed %llu, not yet %llu; of those in deep nodes rock %llu, air %llu, mixed %llu, not yet %llu\n", cast(int) name.length, name.ptr, hiddenChanges, visibleArrived[0], visibleArrived[1], visibleArrived[2], visibleArrived[3], visibleArrived[4], visibleArrived[5], visibleArrived[6], visibleArrived[7]);
        fprintf(report, "%.*s visible by what arrived since the earlier mesh (first that applies; count, mean shift, with lamp light changed too):", cast(int) name.length, name.ptr);
        foreach (cause, causeName; ENUM_NAMES!Cause) {
            fprintf(report, " %.*s %llu %.3f %llu;", cast(int) causeName.length, causeName.ptr, byCause[cause], shiftByCause[cause] / higherOf(byCause[cause], 1UL), lampsByCause[cause]);
        }
        fprintf(report, " nodes made %llu, ground data came %llu\n", visibleArrived[NODE_MADE], visibleArrived[GROUND_CAME]);
        fprintf(report, "%.*s visible lamp light changes %llu in %u chunks, most for one chunk %u, largest shift %.3f; by cause (count, mean shift, mean distance, final pixel's 8-bit step at most one face albedo: mean, largest, how many 1 or more):", cast(int) name.length, name.ptr, lampVisible, lampChunks, mostLampSeen, largestLampShift);
        foreach (cause, causeName; ENUM_NAMES!LampCause) {
            ulong count = higherOf(lampByCause[cause], 1UL);
            fprintf(report, " %.*s %llu %.3f %.2f %.2f %.2f %llu;", cast(int) causeName.length, causeName.ptr, lampByCause[cause], lampShiftByCause[cause] / count, lampDistance[cause] / count, lampStepsByCause[cause] / count, mostLampSteps[cause], lampStepped[cause]);
        }
        fprintf(report, "\n");
    }

    void release() {
        seen.release();
        lampSeen.release();
    }
}

void printSteps(FILE* report, ref const ulong[STEP_BANDS] counts) {
    fprintf(report, " 0-1 %llu, 2-4 %llu, 5-15 %llu, 16-50 %llu, over 50 %llu", counts[0], counts[1], counts[2], counts[3], counts[4]);
}

void printDistances(FILE* report, ref const ulong[DISTANCE_BANDS] counts) {
    foreach (band, count; counts) {
        if (band + 1 < DISTANCE_BANDS) {
            fprintf(report, " %zu-%zu %llu,", band, band + 1, count);
        } else {
            fprintf(report, " over %zu %llu", band, count);
        }
    }
}

void drainSky(ref Renderer renderer, ref const LocalWorld world, SkyTally*[] tallies) {
    foreach (ref change; renderer.meshes.skyChanges.slice()) {
        SkyEvent event = skyEventOf(change, renderer, world);
        foreach (tally; tallies) {
            tally.note(event);
        }
    }
    renderer.meshes.skyChanges.clear();
    foreach (tally; tallies) {
        if (renderer.meshes.batch.slowest.milliseconds > tally.slowest.milliseconds) {
            tally.slowest = renderer.meshes.batch.slowest;
        }
    }
    renderer.meshes.batch.slowest = MeshCost.init;
}

struct MeshChecks {
    uint stale;
    uint relit;
    uint unwoken;
}

struct PhaseSummary {
    uint late;
    uint applied;
    double perFrame = 0;
    double joinAverage = 0;
    double joinWorst = 0;
    double gpu = 0;
    double tailWorst = 0;
    double applyAverage = 0;
    double applyWorst = 0;

    static PhaseSummary of(uint late, uint applied, ref const PassTally tally) {
        return PhaseSummary(late, applied, tally.appliedBacklogged / cast(double) higherOf(tally.backlogged, 1u), tally.join.averageMs(), tally.join.worstMs, 0, tally.tail.worstMs, tally.applying.averageMs(), tally.applying.worstMs);
    }
}

struct BenchSummary {
    uint loadFrames;
    double loadSeconds = 0;
    uint loadSlow;
    double loadWorst = 0;
    MeshChecks loaded;
    MeshChecks settled;
    PhaseSummary load;
    PhaseSummary still;
    PhaseSummary walking;
    PhaseSummary flying;
    PhaseSummary flight;
    PhaseSummary settle;
    PhaseSummary rest;
    uint settleFrames;
    double within = 0;
    uint legs;
    uint fallback;

    void print(FILE* report) const {
        fprintf(report, "summary: load %u frames %.2fs worst %.1fms, %u over %.0fms, %.1f a frame, join %.2f/%.2fms; after load stale=%u light differs=%u unwoken %u; late of 300 still %u walking %u flying %u, applied a frame %.1f %.1f %.1f, join avg/worst %.3f/%.2f %.3f/%.2f %.3f/%.2f, gpu still %.2fms; flight late %u, %.1f a frame, join %.3f/%.2fms, meshing past the stop worst %.2fms, settle and apply %.3f/%.2fms, loaded within 4 avg %.0f; settle %u frames, %.1f a frame, join %.3f/%.2fms, stale=%u light differs=%u unwoken %u; rest late %u applied %u; tiles painted when needed %u\n", loadFrames, loadSeconds, loadWorst, loadSlow, LOAD_SLOW_MS, load.perFrame, load.joinAverage, load.joinWorst, loaded.stale, loaded.relit, loaded.unwoken, still.late, walking.late, flying.late, still.perFrame, walking.perFrame, flying.perFrame, still.joinAverage, still.joinWorst, walking.joinAverage, walking.joinWorst, flying.joinAverage, flying.joinWorst, still.gpu, flight.late, flight.perFrame, flight.joinAverage, flight.joinWorst, flight.tailWorst, flight.applyAverage, flight.applyWorst, within / higherOf(legs, 1u), settleFrames, settle.perFrame, settle.joinAverage, settle.joinWorst, settled.stale, settled.relit, settled.unwoken, rest.late, rest.applied, fallback);
    }
}

void printPassTally(FILE* report, const(char)[] name, ref const PassTally tally) {
    double backlogged = higherOf(tally.backlogged, 1u);
    double frames = higherOf(tally.frames, 1u);
    fprintf(report, "%.*s: meshing: %u of %u frames with a backlog, meshes applied a frame there %.1f; mesh calls %llu, worker time meshing %.1fms a frame, pass open %.2fms a frame; join avg=%.3fms worst=%.3fms over %u joins, meshing past the stop avg=%.3fms worst=%.3fms; paint ahead open across %u frames\n", cast(int) name.length, name.ptr, tally.backlogged, tally.frames, tally.appliedBacklogged / backlogged, tally.calls, tally.workerMilliseconds / frames, tally.openMilliseconds / frames, tally.join.averageMs(), tally.join.worstMs, tally.join.count, tally.tail.averageMs(), tally.tail.worstMs, tally.paintOpen);
}

struct SlowFrames {
    double threshold = FRAME_DEADLINE_MS;
    uint count;
    uint shown;

    void note(FILE* report, uint frame, double stepMs, double renderMs, ref const LocalWorld world, NearbyStats before, FrameTimes times, Detail detail) {
        if (stepMs + renderMs > threshold) {
            count += 1;
            if (detail == Detail.full && shown < SLOW_FRAMES_SHOWN) {
                const(StepPhases)* phases = &world.phases;
                double phased = phases.paint.lastMs + phases.nearby.lastMs + phases.streamer.lastMs + phases.evict.lastMs;
                fprintf(report, "  slow frame %u: %.1fms, step %.1f (paint ahead %.1f, nearby %.1f, streamer %.1f, evict %.1f, the rest %.1f), render %.1f (fence wait %.1f, chunk update %.1f of which far view %.1f, gpu %.1f)%s%s%s\n", frame, stepMs + renderMs, stepMs, phases.paint.lastMs, phases.nearby.lastMs, phases.streamer.lastMs, phases.evict.lastMs, stepMs - phased, renderMs, times.fenceWaitMs, times.chunkUpdateMs, times.farViewMs, times.gpu.frameMs, textFor(world.nearbyStats.rebases != before.rebases, " rebased", ""), textFor(world.nearbyStats.publishes != before.publishes, " published", ""), textFor(world.nearbyStats.grown != before.grown, " started a rebuild", ""));
                const(StepTimes)* parts = &world.times;
                fprintf(report, "    step: join ahead %.1f, paint ahead %.1f, nearby start %.1f, keep %.1f, advance %.1f, follow %.1f\n", parts.join, parts.paint, parts.start, parts.keep, parts.advance, parts.follow);
                const(DriveTimes)* drive = &world.streamer.times;
                fprintf(report, "    streamer: integrate %.1f, around %.1f, near %.1f (exposures %.1f), windows %.1f (facts %.1f, cover %.1f, paint %.1f), plan %.1f, submit %.1f\n", drive.integrate, drive.around, drive.near, drive.exposures, drive.windows, drive.facts, drive.cover, drive.paint, drive.plan, drive.submit);
                shown += 1;
            }
        }
    }
}

uint measureLeg(FILE* report, ref Renderer renderer, ref Game game, Detail detail, ref SkyTally flight, ref double within) {
    SkyTally sky;
    SkyTally*[2] tallies = [&sky, &flight];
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
        renderer.render(game.world, game.character.walkSpeed, Time(cast(float) BENCH_FRAME_SECONDS));
        double rendered = nowSeconds();
        drainSky(renderer, game.world, tallies[]);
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
    breakdown.printGpu(report);
    around.print(report);
    within += cast(double) around.total[CENSUS_RADII.length - 1] / higherOf(around.samples, 1u);
    fprintf(report, "  drawn chunks %u\n", renderer.meshes.drawableCount);
    sky.print(report, "leg");
    sky.release();
    if (detail == Detail.full) {
        fprintf(report, "moving step avg=%.2fms worst=%.2fms (main thread cpu avg=%.2fms), render avg=%.2fms worst=%.2fms\n", movingStep.averageMs(), movingStep.worstMs, stepCpu.averageMs(), movingRender.averageMs(), movingRender.worstMs);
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
