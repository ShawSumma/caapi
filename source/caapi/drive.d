module caapi.drive;

import core.stdc.stdio : FILE, fflush, fprintf;
import base.array : Array;
import base.clock : MILLISECONDS_PER_SECOND;
import base.flags : Flags;
import base.maybe : Maybe;
import base.names : ENUM_NAMES, textFor;
import client.frames : FrameRecord, FrameSummary, MouseCounts, MouseMotion, RenderTimes, cameraStep;
import client.images : ImageDifference, PixelOrder, RGBA_BYTES, copyAsRgba, differenceOf;
import client.png : writePng;
import client.system : makeParentDirectories;
import common.graph : Graph;
import common.position : Position;
import plugins.controls.bindings : ACTIONS, Action;
import plugins.controls.input : ESCAPE_KEY;
import plugins.controls.keys : Key;
import plugins.screens.ui : Screen, UiAction, UiKind;

enum Toggle : ubyte {
    off,
    on,
}

enum StepKind : ubyte {
    frames,
    move,
    hold,
    release,
    act,
    tap,
    click,
    capture,
    watch,
    log,
    summary,
}

struct DriveStep {
    StepKind kind;
    uint frames;
    MouseCounts moved;
    Key key;
    Action action;
    UiAction button;
    Toggle toggle;
    string text;
}

DriveStep framesOf(uint count) {
    DriveStep step = {kind: StepKind.frames, frames: count};
    return step;
}

DriveStep moveBy(MouseCounts moved, uint count) {
    DriveStep step = {kind: StepKind.move, frames: count, moved: moved};
    return step;
}

DriveStep holding(Key key) {
    DriveStep step = {kind: StepKind.hold, key: key};
    return step;
}

DriveStep releasing(Key key) {
    DriveStep step = {kind: StepKind.release, key: key};
    return step;
}

DriveStep acting(Action action) {
    DriveStep step = {kind: StepKind.act, action: action};
    return step;
}

DriveStep tapping(string key) {
    DriveStep step = {kind: StepKind.tap, text: key};
    return step;
}

DriveStep clicking(UiKind kind, uint index) {
    DriveStep step = {kind: StepKind.click, button: UiAction(index, kind)};
    return step;
}

DriveStep captureTo(string path) {
    DriveStep step = {kind: StepKind.capture, text: path};
    return step;
}

DriveStep watching(Toggle toggle) {
    DriveStep step = {kind: StepKind.watch, toggle: toggle};
    return step;
}

DriveStep logging(Toggle toggle) {
    DriveStep step = {kind: StepKind.log, toggle: toggle};
    return step;
}

DriveStep summaryOf(string title) {
    DriveStep step = {kind: StepKind.summary, text: title};
    return step;
}

enum uint LOAD_FRAMES = 300;
enum uint STILL_FRAMES = 30;
enum uint TURN_FRAMES = 60;
enum uint FLY_FRAMES = 180;
enum uint WALK_FRAMES = 300;
enum uint SCREEN_FRAMES = 10;
enum uint PICTURE_FRAMES = 30;
enum uint PLAYED_SAVE = 1;
enum MouseCounts TURN_COUNTS = MouseCounts(300, 0);
enum MouseCounts WALK_COUNTS = MouseCounts(1500, 0);

enum Drive : ubyte {
    walk,
    fly,
    turn,
    menus,
}

immutable DriveStep[] WALK = [
    framesOf(LOAD_FRAMES),
    summaryOf("loading"),
    logging(Toggle.on),
    watching(Toggle.on),
    holding(Key.forward),
    moveBy(WALK_COUNTS, WALK_FRAMES),
    releasing(Key.forward),
    logging(Toggle.off),
    summaryOf("walking and turning"),
];

immutable DriveStep[] FLY = [
    framesOf(LOAD_FRAMES),
    summaryOf("loading"),
    acting(Action.noclip),
    holding(Key.forward),
    logging(Toggle.on),
    framesOf(FLY_FRAMES),
    logging(Toggle.off),
    releasing(Key.forward),
    summaryOf("flying forward in noclip"),
];

immutable DriveStep[] TURN = [
    framesOf(LOAD_FRAMES),
    summaryOf("loading"),
    watching(Toggle.on),
    captureTo("build/screenshots/drivestill.png"),
    framesOf(STILL_FRAMES),
    summaryOf("standing still"),
    moveBy(TURN_COUNTS, TURN_FRAMES),
    summaryOf("turning by mouse"),
    captureTo("build/screenshots/driveturned.png"),
    framesOf(1),
    acting(Action.noclip),
    holding(Key.forward),
    framesOf(FLY_FRAMES),
    releasing(Key.forward),
    summaryOf("flying forward in noclip"),
    captureTo("build/screenshots/driveflown.png"),
    framesOf(1),
];

immutable DriveStep[] MENUS = [
    framesOf(SCREEN_FRAMES),
    captureTo("build/screenshots/drivemenu.png"),
    framesOf(1),
    clicking(UiKind.open, Screen.settings),
    framesOf(SCREEN_FRAMES),
    captureTo("build/screenshots/drivesettings.png"),
    framesOf(1),
    clicking(UiKind.open, Screen.menu),
    framesOf(SCREEN_FRAMES),
    clicking(UiKind.open, Screen.newWorld),
    framesOf(SCREEN_FRAMES),
    captureTo("build/screenshots/drivenewworld.png"),
    framesOf(1),
    clicking(UiKind.startWorld, 0),
    framesOf(LOAD_FRAMES),
    summaryOf("loading the first world"),
    holding(Key.forward),
    moveBy(WALK_COUNTS, WALK_FRAMES),
    releasing(Key.forward),
    summaryOf("walking and turning in it"),
    tapping(ACTIONS[Action.inventory].key),
    framesOf(SCREEN_FRAMES),
    captureTo("build/screenshots/driveinventory.png"),
    framesOf(1),
    tapping(ESCAPE_KEY),
    framesOf(SCREEN_FRAMES),
    tapping(ACTIONS[Action.snapshot].key),
    framesOf(PICTURE_FRAMES),
    captureTo("build/screenshots/drivesnapshot.png"),
    framesOf(1),
    tapping(ESCAPE_KEY),
    framesOf(SCREEN_FRAMES),
    clicking(UiKind.open, Screen.newWorld),
    framesOf(SCREEN_FRAMES),
    clicking(UiKind.startWorld, 0),
    framesOf(LOAD_FRAMES),
    summaryOf("loading the second world"),
    tapping(ESCAPE_KEY),
    framesOf(SCREEN_FRAMES),
    clicking(UiKind.pickSave, PLAYED_SAVE),
    framesOf(SCREEN_FRAMES),
    captureTo("build/screenshots/drivesaves.png"),
    framesOf(1),
    clicking(UiKind.continueSave, PLAYED_SAVE),
    framesOf(LOAD_FRAMES),
    summaryOf("loading the first world's save"),
    captureTo("build/screenshots/drivecontinued.png"),
    framesOf(1),
];

bool startsAtMenu(Drive drive) {
    return drive == Drive.menus;
}

const(DriveStep)[] stepsOf(Drive drive) {
    final switch (drive) {
        case Drive.menus:
            return MENUS;
        case Drive.walk:
            return WALK;
        case Drive.fly:
            return FLY;
        case Drive.turn:
            return TURN;
    }
}

struct DriveInput {
    Flags!Key held;
    Maybe!Action acted;
    Maybe!UiAction clicked;
    string tapped;
    MouseCounts moved;
}

enum DriveMark : ubyte {
    watching,
    logging,
    summaryAsked,
    drawn,
    drawnImaged,
    waitingImage,
    finished,
}

struct DriveHost {
    FILE* report;
    const(DriveStep)[] steps;
    size_t nextStep;
    Flags!Key held;
    MouseMotion motion;
    uint pendingFrames;
    uint frame;
    string asked;
    string drawnPath;
    string waitingPath;
    string summaryTitle;
    uint summaryFrame;
    Array!ubyte previous;
    Array!ubyte current;
    Position lastCamera;
    Maybe!double lastNow;
    FrameRecord drawn;
    FrameRecord waiting;
    FrameSummary summary;
    Flags!DriveMark marks;

    static DriveHost start(Drive drive, FILE* report, float turnPerCount) {
        string name = ENUM_NAMES!Drive[drive];
        fprintf(report, "drive: %.*s, the mouse turns %g radians per count\n", cast(int) name.length, name.ptr, cast(double) turnPerCount);
        DriveHost made;
        made.report = report;
        made.steps = stepsOf(drive);
        return made;
    }

    DriveInput next() {
        DriveInput input;
        while (pendingFrames == 0 && !marks.has(DriveMark.finished)) {
            if (nextStep == steps.length) {
                marks.set(DriveMark.finished);
            } else {
                apply(steps[nextStep], input);
                nextStep += 1;
            }
        }
        if (pendingFrames > 0) {
            pendingFrames -= 1;
            if (motion.isActive()) {
                input.moved = motion.next();
            }
        }
        input.held = held;
        return input;
    }

    void apply(ref const DriveStep step, ref DriveInput input) {
        final switch (step.kind) {
            case StepKind.frames:
                pendingFrames = step.frames;
                break;
            case StepKind.move:
                motion = MouseMotion(step.moved, MouseCounts.init, step.frames);
                pendingFrames = step.frames;
                break;
            case StepKind.hold:
                held.set(step.key);
                break;
            case StepKind.release:
                held.clear(step.key);
                break;
            case StepKind.act:
                input.acted = Maybe!Action.of(step.action);
                break;
            case StepKind.tap:
                input.tapped = step.text;
                break;
            case StepKind.click:
                input.clicked = Maybe!UiAction.of(step.button);
                break;
            case StepKind.capture:
                asked = step.text;
                break;
            case StepKind.watch:
                marks.put(DriveMark.watching, step.toggle == Toggle.on);
                previous.clear();
                break;
            case StepKind.log:
                marks.put(DriveMark.logging, step.toggle == Toggle.on);
                break;
            case StepKind.summary:
                askSummary(step.text);
                break;
        }
    }

    void tellClick(UiAction button, bool drawn) {
        string kind = ENUM_NAMES!UiKind[button.kind];
        fprintf(report, "frame %u: %s %.*s %u\n", frame, textFor(drawn, "clicked", "found no button for"), cast(int) kind.length, kind.ptr, button.index);
    }

    void record(double now, double dt, double stepMs, MouseCounts moved, Position camera, ref const Graph graph) {
        if (!marks.has(DriveMark.finished)) {
            FrameRecord made;
            made.frame = frame;
            made.dtMs = dt * MILLISECONDS_PER_SECOND;
            made.stepMs = stepMs;
            made.dx = moved.dx;
            made.dy = moved.dy;
            if (lastNow.exists) {
                made.intervalMs = Maybe!double.of((now - lastNow.value) * MILLISECONDS_PER_SECOND);
                made.step = graph.cameraStep(lastCamera, camera);
            }
            lastNow = Maybe!double.of(now);
            lastCamera = camera;
            frame += 1;
            drawnPath = asked;
            asked = null;
            drawn = made;
            marks.set(DriveMark.drawn);
            marks.put(DriveMark.drawnImaged, marks.has(DriveMark.watching) || drawnPath.length > 0);
        }
    }

    bool wantsImage() const {
        return marks.has(DriveMark.drawn) && marks.has(DriveMark.drawnImaged);
    }

    bool isDone() const {
        return marks.has(DriveMark.finished) && !marks.has(DriveMark.drawn) && !marks.has(DriveMark.waitingImage);
    }

    void finishFrame(RenderTimes render, const(ubyte)[] image, uint width, uint height, PixelOrder order) {
        if (marks.has(DriveMark.waitingImage)) {
            takeImage(image, width, height, order);
            print(waiting);
            marks.clear(DriveMark.waitingImage);
        }
        if (marks.has(DriveMark.drawn)) {
            drawn.render = render;
            if (marks.has(DriveMark.drawnImaged)) {
                waiting = drawn;
                waitingPath = drawnPath;
                marks.set(DriveMark.waitingImage);
            } else {
                print(drawn);
            }
            marks.clear(DriveMark.drawn);
        }
    }

    void takeImage(const(ubyte)[] image, uint width, uint height, PixelOrder order) {
        if (image is null && waitingPath.length > 0) {
            fprintf(report, "frame %u: not captured, the frame was not drawn or cannot be read back\n", waiting.frame);
        } else if (image !is null) {
            size_t pixels = cast(size_t) width * height;
            current.resize(pixels * RGBA_BYTES);
            copyAsRgba(current.slice(), image, order);
            if (marks.has(DriveMark.watching) && previous.length == current.length) {
                waiting.image = Maybe!ImageDifference.of(differenceOf(previous.slice(), current.slice(), RGBA_BYTES, pixels));
            }
            if (waitingPath.length > 0) {
                makeParentDirectories(waitingPath.ptr);
                bool written = writePng(waitingPath.ptr, width, height, current.slice());
                fprintf(report, "frame %u: %s %s\n", waiting.frame, textFor(written, "captured", "could not write"), waitingPath.ptr);
            }
            Array!ubyte swapped = previous;
            previous = current;
            current = swapped;
        }
    }

    void print(ref const FrameRecord made) {
        if (marks.has(DriveMark.summaryAsked) && made.frame >= summaryFrame) {
            printSummary();
        }
        if (marks.has(DriveMark.logging)) {
            made.print(report);
        }
        summary.add(made);
    }

    void askSummary(string title) {
        if (marks.has(DriveMark.summaryAsked)) {
            printSummary();
        }
        summaryTitle = title;
        summaryFrame = frame;
        marks.set(DriveMark.summaryAsked);
    }

    void printSummary() {
        fprintf(report, "== %.*s\n", cast(int) summaryTitle.length, summaryTitle.ptr);
        summary.print(report);
        summary = FrameSummary.init;
        marks.clear(DriveMark.summaryAsked);
    }

    void finish() {
        if (marks.has(DriveMark.summaryAsked)) {
            printSummary();
        }
        fflush(report);
        previous.release();
        current.release();
    }
}
