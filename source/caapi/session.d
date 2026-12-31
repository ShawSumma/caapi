module caapi.session;

import base.array : Array;
import base.clock : FrameClock, MILLISECONDS_PER_SECOND, nowSeconds;
import base.flags : Flags;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf, lowerOf;
import base.stdio : FILE, fclose, fopen, fprintf, stderr;
import base.units : Time;
import bindings.platform : VkExtent2D;
import caapi.capture : CaptureWriter, captureHeaderOf;
import caapi.content : Content;
import caapi.drive : Drive, DriveHost, DriveInput, startsAtMenu;
import caapi.files : Path, fileStore, picturePath, readCircuits, readStart;
import caapi.options : Arguments, SCREENSHOT_HEIGHT, SCREENSHOT_WIDTH;
import caapi.pictures : writePicture;
import client.arguments : sliceOf;
import client.drawing : ScreenPoint;
import client.frames : RenderTimes;
import client.graphics.core : SurfaceSource;
import client.graphics.renderer : CaptureMark, FrameTimes, Renderer;
import client.growing : growthProblem;
import client.spare : spendSpare;
import client.structures : StructureProblem;
import client.system : StopSignals, makeParentDirectories, pauseFor;
import client.tasks : usableWorkers;
import client.window : Button1, ButtonEvent, KeyAction, KeyEvent, PointerGrab, WindowEvents, WindowSize;
import client.world : Arrival, DISPLAY_FRAME_MILLISECONDS, LocalWorld;
import common.settings : CHUNK_DIMENSION;
import common.worldgen.generation : Worldgen, WorldgenKind;
import plugins.controls.bindings : Rules;
import plugins.controls.clicks : HudClick, clickHud, hudClickOf, pointHud;
import plugins.controls.config : ClientConfig;
import plugins.controls.input : BUTTON_NAME_CAPACITY, Controls, buttonName, typeText;
import plugins.controls.keys : FrameInput, KeyStroke, frameInputOf;
import plugins.journal.notes : NoteKind;
import plugins.screens.hud : Box, Hotspot, Hud;
import plugins.screens.markers : buildMarkers;
import plugins.screens.menuscreen : settingOf, settingValueOf;
import plugins.screens.title : FrameMeter, MouseCapture, STATUS_CAPACITY, statusLine;
import plugins.screens.ui : Screen, UiAction, UiKind;
import plugins.session.game : Game, MOST_STEP_SECONDS;
import plugins.session.restart : pickOf, placeStructure, worldSavedAs, worldgenOf;
import plugins.session.save : SaveHeader, entryOf;
import plugins.session.session : Saved, SessionHooks, Standing, WorldFlow, tellSnapshot;
import plugins.session.worldmenu : MenuStage, PickKind, SaveEntry, SaveName, SaveState, Saving, WorldPick;

version (OSX) {
    import client.cocoa : PlatformWindow = CocoaWindow;

    SurfaceSource surfaceOf(ref const PlatformWindow window) {
        return SurfaceSource(window.metalLayer());
    }
} else version (Windows) {
    import client.win32 : PlatformWindow = Win32Window;

    SurfaceSource surfaceOf(ref PlatformWindow window) {
        return SurfaceSource(window.instance, window.handle);
    }
} else {
    import client.x11 : PlatformWindow = X11Window;

    SurfaceSource surfaceOf(ref PlatformWindow window) {
        return SurfaceSource(window.display, window.handle);
    }
}

enum string NO_WINDOW = "cannot open a window";
enum uint WINDOW_WIDTH = 1280;
enum uint WINDOW_HEIGHT = 720;
enum Time PICTURE_STEP = Time(1.0f / 60);
enum uint LEAST_PICTURE_FRAMES = 8;
enum double MOST_PICTURE_SECONDS = 40;
enum double MINIMIZED_SECONDS = 0.05;
enum double DISPLAY_FRAME_EASING = 1.05;

enum SessionMark : ubyte {
    stopped,
    titleStale,
    circuitsRead,
    capturing,
    driven,
    drivenFromMenu,
}

void menuOpened(void* host, MenuStage stage) {
    Session* own = cast(Session*) host;
    if (own.isCapturing()) {
        own.capture.menu(stage);
    }
}

void listed(void* host, ref const Game game) {
    Session* own = cast(Session*) host;
    if (own.isCapturing()) {
        own.capture.listed(game.worlds);
    }
}

void noted(void* host, NoteKind note) {
    Session* own = cast(Session*) host;
    if (own.isCapturing()) {
        own.capture.note(note);
    }
}

void failed(void* host, StructureProblem problem) {
    Session* own = cast(Session*) host;
    fprintf(stderr, "%s\n", problem.text.ptr);
    if (own.isCapturing()) {
        own.capture.failure(problem);
    }
}

void stopped(void* host, StructureProblem problem) {
    failed(host, problem);
    (cast(Session*) host).marks.set(SessionMark.stopped);
}

void entered(void* host, ref const Game game) {
    Session* own = cast(Session*) host;
    own.marks.set(SessionMark.titleStale);
    own.captureKeyframe();
}

void configChanged(void* host) {
    (cast(Session*) host).saveConfig();
}

void snapshot(void* host, ref Game game, Saved kept) {
    Session* own = cast(Session*) host;
    if (own.renderer.swapchain.isReadable()) {
        own.renderer.captureMarks.set(CaptureMark.wanted);
        own.pictured = Maybe!Saved.of(kept);
    } else {
        tellSnapshot(game, kept, Saved.absent);
    }
}

struct Session {
    Content* content;
    const(char)* configPath;
    Game game;
    PlatformWindow window;
    Renderer renderer;
    Hud hud;
    ClientConfig config;
    Controls controls;
    FrameClock clock;
    FrameMeter meter;
    WorldFlow flow;
    double mouseDx = 0;
    double mouseDy = 0;
    double displayFrame = DISPLAY_FRAME_MILLISECONDS;
    Maybe!Saved pictured;
    Flags!SessionMark marks;
    MouseCapture mouse;
    CaptureWriter capture;
    FILE* captureFile;
    DriveHost drive;

    bool isCapturing() const {
        return marks.has(SessionMark.capturing);
    }

    bool isDriven() const {
        return marks.has(SessionMark.driven);
    }

    void startDrive(Drive chosen, FILE* report) {
        drive = DriveHost.start(chosen, report, config.mouseTurnPerCount.value);
        if (startsAtMenu(chosen)) {
            marks.set(SessionMark.drivenFromMenu);
        } else {
            flow.rules = Rules.creative;
        }
        mouse = MouseCapture.captured;
        marks.set(SessionMark.driven);
    }

    bool openCapture(const(char)* path) {
        captureFile = fopen(path, "wb");
        return captureFile !is null;
    }

    void startCapture() {
        capture.start(captureHeaderOf(game, config.reach, renderer.swapchain.extent.width, renderer.swapchain.extent.height));
        marks.set(SessionMark.capturing);
    }

    void captureKeyframe() {
        if (isCapturing()) {
            capture.keyframe(game, controls);
        }
    }

    void flushCapture() {
        if (isCapturing() && !capture.flushTo(captureFile)) {
            fprintf(stderr, "Could not write to the recording, so it ends here. Check the free space.\n");
            marks.clear(SessionMark.capturing);
        }
    }

    void closeCapture() {
        flushCapture();
        capture.release();
        if (captureFile !is null) {
            fclose(captureFile);
        }
    }

    void begin(Content* made, ref const Arguments arguments) {
        content = made;
        configPath = arguments.configPath;
        flow.store = fileStore(arguments.savePath);
        SessionHooks hooks = {host: &this, menuOpened: &menuOpened, listed: &listed, noted: &noted, failed: &failed, stopped: &stopped, entered: &entered, configChanged: &configChanged, snapshot: &snapshot};
        flow.hooks = hooks;
        flow.rules = arguments.rules;
        config = arguments.config(content.linkage.extras);
        controls.bindings = config.bindings;
        flow.useConfig(config, renderer.far.subpixels);
        renderer.swapchain.scaleSetting = config.renderScale.value;
    }

    const(char)* openWindow() {
        if (!window.open(WINDOW_WIDTH, WINDOW_HEIGHT)) {
            return NO_WINDOW.ptr;
        } else {
            window.setTitle("Caapi");
            return renderer.setup(surfaceOf(window), CHUNK_DIMENSION, content.worlds.loaded.materials);
        }
    }

    const(char)* openPicture(ref const Arguments arguments) {
        VkExtent2D extent = VkExtent2D(SCREENSHOT_WIDTH, SCREENSHOT_HEIGHT);
        if (arguments.width.exists) {
            extent.width = arguments.width.value;
        }
        if (arguments.height.exists) {
            extent.height = arguments.height.value;
        }
        return renderer.setupOffscreen(extent, CHUNK_DIMENSION, content.worlds.loaded.materials);
    }

    void takeChosen(ref const Arguments arguments) {
        ubyte[SaveHeader.sizeof] start;
        size_t length = readStart(arguments.savePath, start[]);
        Maybe!SaveEntry entry = entryOf(sliceOf(arguments.savePath), start[0 .. length]);
        if (entry.exists && entry.value.state == SaveState.playable) {
            MaybeIndex!uint world = content.worlds.worldSavedAs(entry.value.worldName());
            if (world.exists && !arguments.worldgen.exists) {
                flow.current = WorldPick(world.value, PickKind.world);
            }
            flow.shape = entry.value.shape;
            if (flow.rules == Rules.survival) {
                flow.rules = entry.value.rules;
            }
        }
    }

    Worldgen firstWorldgen(ref const Arguments arguments) {
        flow.shape = flow.newShape;
        if (arguments.worldgen.exists) {
            flow.current = content.worlds.pickOf(arguments.worldgen.value);
        }
        if (arguments.savePath !is null) {
            takeChosen(arguments);
        }
        Worldgen made = content.worlds.worldgenOf(flow.current);
        if (arguments.worldgen.exists) {
            made = arguments.worldgen.value;
        }
        made.shape = flow.shape;
        return made;
    }

    StructureProblem start(ref const Arguments arguments) {
        Worldgen worldgen = firstWorldgen(arguments);
        game = Game.make(worldgen, config.reach, &content.worlds, &content.linkage, usableWorkers());
        game.world.renderRadius = arguments.renderRadius;
        game.comfort = config.comfort;
        game.rules = flow.rules;
        game.world.graph.bindView();
        flow.standing = flow.current;
        flow.standingRules = flow.rules;
        if (captureFile !is null) {
            startCapture();
        }
        flow.listSaves(game);
        double now = nowSeconds();
        clock = FrameClock.startingAt(now);
        meter = FrameMeter.startingAt(now);
        flow.lastSave = now;
        marks.set(SessionMark.titleStale);
        if (arguments.savePath !is null) {
            return flow.startFrom(game, SaveName.of(sliceOf(arguments.savePath)));
        } else if (isDriven() && !marks.has(SessionMark.drivenFromMenu)) {
            return standAtStart();
        } else if (!arguments.worldgen.exists) {
            flow.openMenu(game, MenuStage.opening);
            return StructureProblem.init;
        } else if (worldgen.kind == WorldgenKind.plane || arguments.screenshotPath !is null) {
            return standAtStart();
        } else {
            return flow.startIn(game);
        }
    }

    StructureProblem standAtStart() {
        StructureProblem problem = placeStructure(game);
        flow.saving = Saving.scene;
        flow.place = Standing.inWorld;
        if (!problem.isPresent) {
            captureKeyframe();
        }
        return problem;
    }

    bool hasEndedWell() const {
        return !marks.has(SessionMark.stopped);
    }

    bool isCaptured() const {
        return mouse == MouseCapture.captured;
    }

    bool takesKeys() const {
        return !isDriven() && (isCaptured() || game.screen != Screen.none);
    }

    void saveConfig() {
        config.bindings = controls.bindings;
        Array!char text;
        config.write(content.linkage.extras, text);
        FILE* file = fopen(configPath, "w");
        if (file is null) {
            fprintf(stderr, "Could not save the settings to %s. Check the free space and the permissions.\n", configPath);
        } else {
            fprintf(file, "%.*s", cast(int) text.length, text.ptr);
            fclose(file);
        }
        text.release();
    }

    void run(ref StopSignals signals) {
        while (window.isOpen() && hasEndedWell() && !signals.takeStop() && !(isDriven() && drive.isDone())) {
            frame();
        }
        if (hasEndedWell()) {
            flow.writeSave(game);
        }
    }

    void frame() {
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
        window.poll(WindowEvents(&onKey, &onButton, &onMotion, &onPointer, &onText));
        if (isDriven()) {
            driveFrame(now, dt);
        } else {
            settlePointer();
            advance(dt);
            draw(dt);
            settleSnapshot();
        }
        if (flow.isInWorld()) {
            flow.watchGrowth(game);
        } else if (game.screen == Screen.none) {
            flow.openMenu(game, MenuStage.opening);
        }
        if (flow.isSaveDue(now)) {
            flow.writeSave(game);
        }
        settleCircuits();
        settleTitle(now);
        if (renderer.swapchain.isMinimized()) {
            pauseFor(MINIMIZED_SECONDS);
        }
    }

    void driveFrame(double now, Time dt) {
        DriveInput input = drive.next();
        controls.held = input.held;
        if (input.acted.exists) {
            flow.handle(game, controls.run(game, input.acted.value));
        }
        if (input.tapped.length > 0) {
            flow.handle(game, controls.keyDown(game, input.tapped, KeyStroke.first));
            controls.keyUp(game, input.tapped);
        }
        if (input.clicked.exists) {
            clickButton(input.clicked.value);
        }
        mouseDx = input.moved.dx;
        mouseDy = input.moved.dy;
        double stepStart = nowSeconds();
        advance(dt);
        double stepEnd = nowSeconds();
        drive.record(now, dt.value, (stepEnd - stepStart) * MILLISECONDS_PER_SECOND, input.moved, game.world.cameraPosition, game.world.graph);
        renderer.captureMarks.put(CaptureMark.wanted, drive.wantsImage() || pictured.exists);
        draw(dt);
        FrameTimes times = renderer.frameTimes;
        RenderTimes rendered = RenderTimes((nowSeconds() - stepEnd) * MILLISECONDS_PER_SECOND, times.fenceWaitMs, times.chunkUpdateMs, times.acquireMs, times.presentMs, times.gpu.frameMs);
        drive.finishFrame(rendered, renderer.capturedImage(), renderer.capturedExtent.width, renderer.capturedExtent.height, renderer.capturedOrder());
        settleSnapshot();
    }

    void clickButton(UiAction wanted) {
        const(Hotspot)[] spots = hud.hotspots.slice();
        size_t index = 0;
        while (index < spots.length && !(spots[index].action.kind == wanted.kind && spots[index].action.index == wanted.index)) {
            index += 1;
        }
        drive.tellClick(wanted, index < spots.length);
        if (index < spots.length) {
            Box box = spots[index].box;
            pointScreen(ScreenPoint(box.x + box.w / 2, box.y + box.h / 2));
            clickScreen(Button1);
            hud.letGo();
        }
    }

    void advance(Time dt) {
        if (flow.isInWorld()) {
            FrameInput input = frameInputOf(config, controls.held, mouseDx, mouseDy, dt);
            game.step(input, dt);
            if (isCapturing()) {
                capture.frame(game, input, dt, renderer.swapchain.extent.width, renderer.swapchain.extent.height);
                flushCapture();
            }
        }
        mouseDx = 0;
        mouseDy = 0;
    }

    void draw(Time dt) {
        renderer.beginFrame();
        hud.buildMarkers(game);
        hud.config = config;
        if (!renderer.swapchain.isMinimized()) {
            hud.build(game, controls, renderer.swapchain.extent.width, renderer.swapchain.extent.height);
        }
        renderer.hudVertices = hud.vertices.slice();
        renderer.markers = hud.markers.slice();
        renderer.aimed = hud.aimed;
        renderer.atlas = &hud.atlas;
        if (flow.isInWorld()) {
            renderer.render(game.world, game.character.walkSpeed, dt);
        } else {
            renderer.renderHudOnly();
        }
    }

    void settleSnapshot() {
        if (renderer.captureMarks.has(CaptureMark.copying)) {
            renderer.captureMarks.clear(CaptureMark.wanted);
        }
        if (pictured.exists && renderer.captureMarks.has(CaptureMark.ready)) {
            Path path = picturePath();
            makeParentDirectories(path.ptr);
            bool written = writePicture(renderer, path.ptr, renderer.capturedImage(), renderer.capturedExtent);
            Saved picture = Saved.absent;
            if (written) {
                picture = Saved.present;
            }
            tellSnapshot(game, pictured.value, picture);
            pictured = Maybe!Saved.init;
        }
    }

    void settleCircuits() {
        if (game.screen != Screen.cheats) {
            marks.clear(SessionMark.circuitsRead);
        } else if (!marks.has(SessionMark.circuitsRead)) {
            readCircuits(game.circuits);
            marks.set(SessionMark.circuitsRead);
        }
    }

    void settleTitle(double now) {
        bool refreshed = meter.tick(now, clock);
        if (refreshed || marks.has(SessionMark.titleStale)) {
            char[STATUS_CAPACITY] text = statusLine(game, mouse, meter);
            window.setTitle(text.ptr);
            marks.clear(SessionMark.titleStale);
        }
    }

    void settlePointer() {
        if (isCaptured() && !window.isFocused()) {
            releasePointer();
            letGoAll();
            if (game.screen == Screen.none) {
                flow.pause(game);
            }
        } else if (isCaptured() && game.screen != Screen.none) {
            releasePointer();
            letGoAll();
        } else if (!isCaptured() && game.screen == Screen.none && flow.isInWorld() && window.isFocused() && window.capturePointer() == PointerGrab.held) {
            mouse = MouseCapture.captured;
            marks.set(SessionMark.titleStale);
        }
    }

    void releasePointer() {
        window.releasePointer();
        mouse = MouseCapture.released;
        marks.set(SessionMark.titleStale);
    }

    void letGoAll() {
        if (isCapturing()) {
            capture.letGo();
        }
        hud.letGo();
        controls.letGoAll(game);
    }

    ScreenPoint pixelsAt(double x, double y) {
        WindowSize size = window.contentSize();
        VkExtent2D extent = renderer.swapchain.extent;
        return ScreenPoint(cast(float)(x * extent.width / higherOf(size.width, 1.0)), cast(float)(y * extent.height / higherOf(size.height, 1.0)));
    }

    void keyDown(const(char)[] name, KeyStroke press) {
        if (takesKeys()) {
            if (isCapturing()) {
                capture.keyDown(name, press);
            }
            flow.handle(game, controls.keyDown(game, name, press));
            marks.set(SessionMark.titleStale);
        }
    }

    void keyUp(const(char)[] name) {
        if (isCapturing()) {
            capture.keyUp(name);
        }
        controls.keyUp(game, name);
    }

    void onKey(KeyEvent key) {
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

    void onText(char typed) {
        if (takesKeys()) {
            if (isCapturing()) {
                capture.typed(typed);
            }
            typeText(game, typed);
        }
    }

    void onButton(ButtonEvent button) {
        char[BUTTON_NAME_CAPACITY] named;
        const(char)[] name = buttonName(button.button, named[]);
        if (button.action == KeyAction.released) {
            hud.letGo();
            keyUp(name);
        } else if (game.screen != Screen.none && !controls.awaiting.exists) {
            pointScreen(pixelsAt(button.x, button.y));
            clickScreen(button.button);
        } else {
            keyDown(name, KeyStroke.first);
        }
    }

    void onMotion(double dx, double dy) {
        if (isCaptured() && !isDriven() && game.screen == Screen.none) {
            mouseDx += dx;
            mouseDy += dy;
        }
    }

    void onPointer(double x, double y) {
        if (!isCaptured()) {
            pointScreen(pixelsAt(x, y));
        }
    }

    void pointScreen(ScreenPoint at) {
        if (isCapturing()) {
            capture.pointer(at.x, at.y);
        }
        pointHud(game, hud, at.x, at.y);
    }

    void clickScreen(uint button) {
        if (!hud.actionAt().exists && game.screen == Screen.menu && game.carried.isEmpty && flow.isInWorld()) {
            if (isCapturing()) {
                capture.closed();
            }
            game.closeScreen();
        } else {
            HudClick clicked = hudClickOf(button, controls);
            if (isCapturing()) {
                capture.click(clicked);
            }
            Maybe!UiAction action = clickHud(game, hud, controls, clicked);
            if (action.exists && action.value.kind == UiKind.resetBindings) {
                saveConfig();
            } else if (action.exists && action.value.kind == UiKind.setting) {
                config.set(settingOf(action.value.index), settingValueOf(action.value.index));
                renderer.rescale(config.renderScale.value);
                flow.useConfig(config, renderer.far.subpixels);
                saveConfig();
            } else if (action.exists) {
                flow.takeAction(game, action.value);
            }
        }
    }

    bool isPictureReady() const {
        return !flow.isInWorld() || (game.world.arrival == Arrival.settled && game.world.meshing == Arrival.settled && renderer.meshBacklog() == 0);
    }

    bool takePicture(const(char)* path) {
        double latest = nowSeconds() + MOST_PICTURE_SECONDS;
        uint frames = 0;
        uint ready = 0;
        while (ready < LEAST_PICTURE_FRAMES && nowSeconds() < latest && !growthProblem(game.world.graph).isPresent) {
            advance(PICTURE_STEP);
            draw(PICTURE_STEP);
            frames += 1;
            if (isPictureReady()) {
                ready += 1;
            }
        }
        if (growthProblem(game.world.graph).isPresent) {
            failed(&this, growthProblem(game.world.graph));
            return false;
        } else {
            if (ready < LEAST_PICTURE_FRAMES) {
                tellUnsettled(frames);
            }
            return writePicture(renderer, path, renderer.capture(), renderer.swapchain.extent) && ready == LEAST_PICTURE_FRAMES;
        }
    }

    void tellUnsettled(uint frames) const {
        const(LocalWorld)* world = &game.world;
        fprintf(stderr, "the world was not settled after %u frames: arrival %u, meshing %u, %u chunks to mesh, nearby stage %u, scanned %u of %zu, %zu nodes waiting, %zu lights queued, %u chunks and %u buildings being made\n", frames, world.arrival, world.meshing, renderer.meshBacklog(), world.nearbyStage, world.streamer.scanCursor, world.cachedNodes.length, world.streamer.waiting.length, world.graph.chunks.lightQueued(), world.streamer.inFlight, world.streamer.buildingsInFlight);
    }

    void release() {
        game.release();
        hud.release();
        renderer.cleanup();
    }
}
