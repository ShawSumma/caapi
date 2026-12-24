module web.main;

import core.stdc.math : coshf;
import core.stdc.stdlib : calloc;
import base.array : Array;
import base.clock : FrameClock, nowMilliseconds, nowSeconds;
import base.maybe : Maybe, MaybeIndex;
import base.names : ENUM_NAMES;
import base.stdio : printed;
import base.units : Time;
import app.linked : LINKAGE, LINKED;
import client.plugins : Linked, Worlds, gatherWorlds;
import client.structures : StructureProblem;
import client.world : LocalWorld;
import common.graph : Graph;
import common.neighbors : needsMesh;
import common.node : ChunkSlot, ChunkState, Drawn;
import common.settings : CHUNK_DIMENSION;
import common.traversal : NearbyScratch;
import contract.flags : Flags;
import geometry.honeycomb : CORNER_COUNT, Corner, cubeCenter;
import geometry.lorentz : Point;
import arbor = plugins.arbor.plugin;
import babel = plugins.babel.plugin;
import backrooms = plugins.backrooms.plugin;
import base = plugins.base.plugin;
import blocks = plugins.blocks.plugin;
import box = plugins.box.plugin;
import canopy = plugins.canopy.plugin;
import buildings = plugins.buildings.plugin;
import caves = plugins.caves.plugin;
import city = plugins.city.plugin;
import connector = plugins.connector.plugin;
import bastion = plugins.bastion.plugin;
import escher = plugins.escher.plugin;
import fixtures = plugins.fixtures.plugin;
import plugins.game.clicks : clickHud, hudClickOf, pointHud;
import plugins.game.bindings : Rules;
import plugins.game.config : ClientConfig;
import plugins.game.game : Game, MOST_STEP_SECONDS;
import plugins.game.hud : Hud;
import plugins.game.input : BUTTON_NAME_CAPACITY, Controls, buttonName, typeText;
import plugins.game.keys : KeyStroke, frameInputOf;
import plugins.game.markers : buildMarkers;
import plugins.game.menuscreen : settingOf, settingValueOf;
import plugins.game.restart : worldgenOf;
import plugins.game.session : SaveStore, Saved, SessionHooks, WorldFlow;
import plugins.game.title : FrameMeter, MouseCapture, STATUS_CAPACITY, statusLine;
import plugins.game.ui : Screen, UiAction, UiKind;
import plugins.game.worldmenu : MenuStage, PickKind, SaveName, WorldPick;
import grounds = plugins.grounds.plugin;
import hollow = plugins.hollow.plugin;
import lattice = plugins.lattice.plugin;
import library = plugins.library.plugin;
import palace = plugins.palace.plugin;
import road = plugins.road.plugin;
import ship = plugins.ship.plugin;
import skies = plugins.skies.plugin;
import staircases = plugins.staircases.plugin;
import tower = plugins.tower.plugin;
import footpath = plugins.footpath.plugin;
import vaults = plugins.vaults.plugin;
import worlds = plugins.worlds.plugin;
import web.renderer : WebRenderer;

immutable Linked[27] WORLD_PLUGINS = [
    Linked("base", &base.plugin),
    Linked("blocks", &blocks.plugin),
    Linked("box", &box.plugin),
    Linked("canopy", &canopy.plugin),
    Linked("buildings", &buildings.plugin),
    Linked("connector", &connector.plugin),
    Linked("grounds", &grounds.plugin),
    Linked("arbor", &arbor.plugin),
    Linked("babel", &babel.plugin),
    Linked("backrooms", &backrooms.plugin),
    Linked("caves", &caves.plugin),
    Linked("city", &city.plugin),
    Linked("bastion", &bastion.plugin),
    Linked("escher", &escher.plugin),
    Linked("fixtures", &fixtures.plugin),
    Linked("hollow", &hollow.plugin),
    Linked("lattice", &lattice.plugin),
    Linked("library", &library.plugin),
    Linked("palace", &palace.plugin),
    Linked("road", &road.plugin),
    Linked("ship", &ship.plugin),
    Linked("skies", &skies.plugin),
    Linked("staircases", &staircases.plugin),
    Linked("tower", &tower.plugin),
    Linked("footpath", &footpath.plugin),
    Linked("vaults", &vaults.plugin),
    Linked("worlds", &worlds.plugin),
];
immutable Linked[LINKED.length + WORLD_PLUGINS.length] WEB_PLUGINS = LINKED[] ~ WORLD_PLUGINS[];

enum double FRAME_WORK_MILLISECONDS = 13.0;
enum double LEAST_TASK_MILLISECONDS = 2.0;
enum float NEAR_REACH = 1.5f;
enum size_t NAME_CAPACITY = 32;
enum size_t STORE_KEY_CAPACITY = 128;
enum string CONFIG_KEY = "config";
enum string WORLD_KEY = "world";
enum string SAVE_PREFIX = "save:";

enum SessionMark : ubyte {
    stopped,
    titleStale,
}

enum FrameReport : uint {
    backlog,
    stepping,
    updating,
    painting,
    nearby,
    streaming,
    evicting,
    integrating,
    around,
    near,
    facts,
    covering,
    scanPainting,
    windows,
    planning,
    submitting,
    tasks,
    exposures,
    lightQueued,
    undrawnNear,
}

extern (C) nothrow @nogc {
    void web_status(const(char)* text);
    void web_fail(const(char)* text);
    void web_free_pointer();
    uint web_store_size(const(char)* key, uint keyLength);
    uint web_store_read(const(char)* key, uint keyLength, ubyte* into, uint capacity);
    bool web_store_write(const(char)* key, uint keyLength, const(ubyte)* from, uint length);
    void web_store_remove(const(char)* key, uint keyLength);
    uint web_store_names(const(char)* prefix, uint prefixLength, ubyte* into, uint capacity);
}

Maybe!(Array!ubyte) readStored(const(char)[] key) {
    uint size = web_store_size(key.ptr, cast(uint) key.length);
    if (size == 0) {
        return Maybe!(Array!ubyte).init;
    } else {
        Array!ubyte bytes;
        bytes.resize(size);
        web_store_read(key.ptr, cast(uint) key.length, bytes.ptr, size);
        return Maybe!(Array!ubyte).of(bytes);
    }
}

Saved writeStored(const(char)[] key, const(ubyte)[] bytes) {
    if (web_store_write(key.ptr, cast(uint) key.length, bytes.ptr, cast(uint) bytes.length)) {
        return Saved.present;
    } else {
        return Saved.absent;
    }
}

const(char)[] keyFor(SaveName name, char[] key) {
    return printed(key, "%s%.*s", SAVE_PREFIX.ptr, cast(int) name.length, name.text.ptr);
}

void storedNames(void* host, ref Array!SaveName names) {
    uint length = web_store_names(SAVE_PREFIX.ptr, cast(uint) SAVE_PREFIX.length, null, 0);
    Array!char text;
    text.resize(length);
    web_store_names(SAVE_PREFIX.ptr, cast(uint) SAVE_PREFIX.length, cast(ubyte*) text.ptr, length);
    size_t start = 0;
    while (start < length) {
        size_t end = start;
        while (end < length && text.ptr[end] != '\n') {
            end += 1;
        }
        names.append(SaveName.of(text.slice()[start .. end]));
        start = end + 1;
    }
    text.release();
}

size_t storedStart(void* host, SaveName name, ubyte[] into) {
    char[STORE_KEY_CAPACITY] key;
    const(char)[] stored = keyFor(name, key[]);
    return web_store_read(stored.ptr, cast(uint) stored.length, into.ptr, cast(uint) into.length);
}

Maybe!(Array!ubyte) storedSave(void* host, SaveName name) {
    char[STORE_KEY_CAPACITY] key;
    return readStored(keyFor(name, key[]));
}

Saved storeSave(void* host, SaveName name, const(ubyte)[] bytes) {
    char[STORE_KEY_CAPACITY] key;
    return writeStored(keyFor(name, key[]), bytes);
}

void removeSave(void* host, SaveName name) {
    char[STORE_KEY_CAPACITY] key;
    const(char)[] stored = keyFor(name, key[]);
    web_store_remove(stored.ptr, cast(uint) stored.length);
}

void entered(void* host, ref const Game game) {
    Session* own = cast(Session*) host;
    if (own.flow.current.kind == PickKind.world) {
        writeStored(WORLD_KEY, cast(const(ubyte)[]) own.worlds.worldNameAt(own.flow.current.index));
    }
    own.marks.set(SessionMark.titleStale);
}

void stopped(void* host, StructureProblem problem) {
    Session* own = cast(Session*) host;
    web_fail(problem.text.ptr);
    own.marks.set(SessionMark.stopped);
}

void configChanged(void* host) {
    Session* own = cast(Session*) host;
    own.saveConfig();
}

struct Session {
    Worlds* worlds;
    Game game;
    WebRenderer renderer;
    Hud hud;
    ClientConfig config;
    Controls controls;
    FrameClock clock;
    FrameMeter meter;
    double mouseDx = 0;
    double mouseDy = 0;
    Maybe!double lastFrameEnd;
    char[NAME_CAPACITY] name = 0;
    WorldFlow flow;
    Flags!SessionMark marks;
    MouseCapture mouse;
    double[FrameReport.max + 1] report = 0;

    bool isCaptured() const {
        return mouse == MouseCapture.captured;
    }

    bool isRunning() const {
        return !marks.has(SessionMark.stopped);
    }

    void start(uint width, uint height, float renderRadius, Rules chosen) {
        flow.store = SaveStore(&this, &storedNames, &storedStart, &storedSave, &storeSave, &removeSave);
        SessionHooks hooks = {host: &this, entered: &entered, stopped: &stopped, configChanged: &configChanged};
        flow.hooks = hooks;
        flow.rules = chosen;
        renderer.setup(CHUNK_DIMENSION, width, height, worlds.loaded.materials);
        loadConfig();
        flow.current = WorldPick(storedWorld(), PickKind.world);
        game = Game.make((*worlds).worldgenOf(flow.current), config.reach, worlds, &LINKAGE, 0);
        game.comfort = config.comfort;
        game.rules = chosen;
        game.world.graph.bindView();
        game.world.renderRadius = renderRadius;
        flow.standing = flow.current;
        flow.standingRules = chosen;
        flow.listSaves(game);
        flow.openMenu(game, MenuStage.opening);
        double started = nowSeconds();
        clock = FrameClock.startingAt(started);
        meter = FrameMeter.startingAt(started);
        flow.lastSave = started;
        marks.set(SessionMark.titleStale);
    }

    uint storedWorld() {
        Maybe!(Array!ubyte) bytes = readStored(WORLD_KEY);
        uint index = 0;
        if (bytes.exists) {
            while (index < worlds.worldCount() && worlds.worldNameAt(index) != cast(const(char)[]) bytes.value.slice()) {
                index += 1;
            }
            bytes.value.release();
        }
        if (index < worlds.worldCount()) {
            return index;
        } else {
            return 0;
        }
    }

    void loadConfig() {
        Maybe!(Array!ubyte) bytes = readStored(CONFIG_KEY);
        if (bytes.exists) {
            config = ClientConfig.fromText(LINKAGE.extras, cast(const(char)[]) bytes.value.slice());
            bytes.value.release();
        } else {
            config = ClientConfig.make(LINKAGE.extras);
        }
        controls.bindings = config.bindings;
        useConfig();
    }

    void useConfig() {
        renderer.far.subpixels = config.subpixels;
        flow.newShape = config.blockShape;
    }

    void saveConfig() {
        config.bindings = controls.bindings;
        Array!char text;
        config.write(LINKAGE.extras, text);
        writeStored(CONFIG_KEY, cast(const(ubyte)[]) text.slice());
        text.release();
    }

    void frame() {
        double frameStart = nowMilliseconds();
        double now = nowSeconds();
        Time dt = Time(cast(float) clock.tick(now, MOST_STEP_SECONDS));
        if (game.screen != Screen.none && isCaptured) {
            web_free_pointer();
        }
        if (flow.isInWorld() && lastFrameEnd.exists) {
            game.world.paceBy(frameStart - lastFrameEnd.value);
        }
        if (flow.isInWorld()) {
            double stepStart = nowMilliseconds();
            game.step(frameInputOf(config, controls.held, mouseDx, mouseDy, dt), dt);
            report[FrameReport.stepping] = nowMilliseconds() - stepStart;
        }
        mouseDx = 0;
        mouseDy = 0;
        hud.buildMarkers(game);
        hud.config = config;
        hud.build(game, controls, renderer.width, renderer.height);
        if (flow.isInWorld()) {
            renderer.render(game.world, hud.vertices.slice(), hud.markers.slice(), hud.atlas, config.renderScale.value, game.character.walkSpeed);
        } else {
            renderer.renderHudOnly(hud.vertices.slice(), hud.atlas);
        }
        double deadline = frameStart + FRAME_WORK_MILLISECONDS;
        double least = nowMilliseconds() + LEAST_TASK_MILLISECONDS;
        if (least > deadline) {
            deadline = least;
        }
        if (flow.isInWorld()) {
            double tasksStart = nowMilliseconds();
            game.world.streamer.runTasksUntil(deadline);
            report[FrameReport.tasks] = nowMilliseconds() - tasksStart;
            game.world.frameWork = nowMilliseconds() - game.world.frameBegan;
            flow.watchGrowth(game);
        } else if (game.screen == Screen.none) {
            flow.openMenu(game, MenuStage.opening);
        }
        if (isRunning && flow.isSaveDue(now)) {
            flow.writeSave(game);
        }
        bool refreshed = meter.tick(now, clock);
        if (refreshed) {
            marks.set(SessionMark.titleStale);
        }
        if (marks.has(SessionMark.titleStale)) {
            updateStatus();
        }
        lastFrameEnd = Maybe!double.of(nowMilliseconds());
    }

    void updateStatus() {
        char[STATUS_CAPACITY] text = statusLine(game, mouse, meter);
        web_status(text.ptr);
        marks.clear(SessionMark.titleStale);
    }

    bool takesKeys() const {
        return isCaptured || game.screen != Screen.none;
    }

    void keyDown(const(char)[] key, KeyStroke press) {
        if (takesKeys()) {
            flow.handle(game, controls.keyDown(game, key, press));
            marks.set(SessionMark.titleStale);
        }
    }

    void button(uint pressed, float x, float y) {
        char[BUTTON_NAME_CAPACITY] buttonText;
        hud.pointAt(x, y);
        if (game.screen != Screen.none && !controls.awaiting.exists) {
            clickScreen(pressed);
        } else if (isCaptured || controls.awaiting.exists) {
            keyDown(buttonName(pressed, buttonText[]), KeyStroke.first);
        }
    }

    void buttonUp(uint released) {
        char[BUTTON_NAME_CAPACITY] buttonText;
        hud.letGo();
        controls.keyUp(game, buttonName(released, buttonText[]));
    }

    void clickScreen(uint pressed) {
        if (!hud.actionAt().exists && game.screen == Screen.menu && game.carried.isEmpty && flow.isInWorld()) {
            game.closeScreen();
        } else {
            Maybe!UiAction action = clickHud(game, hud, controls, hudClickOf(pressed, controls));
            if (action.exists && action.value.kind == UiKind.resetBindings) {
                saveConfig();
            } else if (action.exists && action.value.kind == UiKind.setting) {
                config.set(settingOf(action.value.index), settingValueOf(action.value.index));
                useConfig();
                saveConfig();
            } else if (action.exists) {
                flow.takeAction(game, action.value);
                flow.lastSave = nowSeconds();
            }
        }
    }

    void motion(double dx, double dy) {
        if (isCaptured && game.screen == Screen.none) {
            mouseDx += dx;
            mouseDy += dy;
        }
    }

    bool wantsLock() const {
        return game.screen == Screen.none;
    }

    void capture(MouseCapture state) {
        mouse = state;
        if (state == MouseCapture.released && game.screen == Screen.none) {
            controls.letGoAll(game);
            flow.pause(game);
        } else if (state == MouseCapture.captured && game.screen == Screen.menu && !game.isOutsideWorld()) {
            game.closeScreen();
        }
        marks.set(SessionMark.titleStale);
    }
}

bool isUndrawn(ref const Graph graph, ChunkSlot chunk) {
    return graph.chunks.at(chunk).state != ChunkState.populated || (graph.needsMesh(chunk) && graph.chunks.at(chunk).drawn == Drawn.none);
}

uint undrawnWithin(ref const LocalWorld world, float reach) {
    const(NearbyScratch)* nearby = &world.nearby[world.published];
    float coshReach = coshf(reach);
    uint count = 0;
    if (world.cameraNearbyIndex().exists) {
        Point!float camera = world.cameraInNearbyFrame() * Point!float.origin();
        foreach (ref node; nearby.nodes.slice()) {
            foreach (index; 0 .. CORNER_COUNT) {
                Corner corner = cast(Corner) index;
                if (!(camera.coshDistance(node.transform * corner.cubeCenter) > coshReach) && isUndrawn(world.graph, ChunkSlot(node.slot, corner))) {
                    count += 1;
                }
            }
        }
    }
    return count;
}

uint flagOf(bool condition) {
    if (condition) {
        return 1;
    } else {
        return 0;
    }
}

extern (C) Session* web_start(uint width, uint height, float renderRadius, uint creative) {
    Session* session = cast(Session*) calloc(1, Session.sizeof);
    *session = Session.init;
    session.worlds = gatherWorlds(WEB_PLUGINS[]);
    Rules rules = Rules.survival;
    if (creative != 0) {
        rules = Rules.creative;
    }
    session.start(width, height, renderRadius, rules);
    return session;
}

extern (C) void web_enter(Session* session, uint world) {
    session.flow.current = WorldPick(world, PickKind.world);
    session.flow.chooseSave(session.game);
    session.flow.begin(session.game);
}

extern (C) void web_frame(Session* session) {
    if (session.isRunning) {
        session.frame();
    }
}

extern (C) void web_resize(Session* session, uint width, uint height) {
    session.renderer.resize(width, height);
}

extern (C) char* web_name_buffer(Session* session) {
    return session.name.ptr;
}

extern (C) uint web_takes_keys(Session* session, uint captured) {
    return flagOf(captured != 0 || session.game.screen != Screen.none);
}

extern (C) void web_key_down(Session* session, uint length, uint press) {
    session.keyDown(session.name[0 .. length], cast(KeyStroke) press);
}

extern (C) void web_text(Session* session, uint typed) {
    if (session.takesKeys() && typed < char.max) {
        typeText(session.game, cast(char) typed);
    }
}

extern (C) void web_key_up(Session* session, uint length) {
    session.controls.keyUp(session.game, session.name[0 .. length]);
}

extern (C) void web_button(Session* session, uint pressed, float x, float y) {
    session.button(pressed, x, y);
}

extern (C) void web_button_up(Session* session, uint released) {
    session.buttonUp(released);
}

extern (C) void web_pointer(Session* session, float x, float y) {
    pointHud(session.game, session.hud, x, y);
}

extern (C) void web_motion(Session* session, double dx, double dy) {
    session.motion(dx, dy);
}

extern (C) uint web_wants_lock(Session* session) {
    return flagOf(session.wantsLock());
}

extern (C) void web_capture(Session* session, uint state) {
    session.capture(cast(MouseCapture) state);
}

extern (C) void web_blur(Session* session) {
    session.hud.letGo();
    session.controls.letGoAll(session.game);
}

extern (C) const(double)* web_frame_report(Session* session) {
    double[] report = session.report[];
    report[FrameReport.backlog] = session.renderer.backlog;
    report[FrameReport.updating] = session.renderer.updateMilliseconds;
    report[FrameReport.painting] = session.game.world.phases.paint.lastMs;
    report[FrameReport.nearby] = session.game.world.phases.nearby.lastMs;
    report[FrameReport.streaming] = session.game.world.phases.streamer.lastMs;
    report[FrameReport.evicting] = session.game.world.phases.evict.lastMs;
    report[FrameReport.integrating] = session.game.world.streamer.times.integrate;
    report[FrameReport.around] = session.game.world.streamer.times.around;
    report[FrameReport.near] = session.game.world.streamer.times.near;
    report[FrameReport.facts] = session.game.world.streamer.times.facts;
    report[FrameReport.covering] = session.game.world.streamer.times.cover;
    report[FrameReport.scanPainting] = session.game.world.streamer.times.paint;
    report[FrameReport.windows] = session.game.world.streamer.times.windows;
    report[FrameReport.planning] = session.game.world.streamer.times.plan;
    report[FrameReport.submitting] = session.game.world.streamer.times.submit;
    report[FrameReport.exposures] = session.game.world.streamer.times.exposures;
    report[FrameReport.lightQueued] = session.game.world.graph.chunks.lightQueued();
    report[FrameReport.undrawnNear] = undrawnWithin(session.game.world, NEAR_REACH);
    return session.report.ptr;
}

extern (C) void web_save(Session* session) {
    if (session.isRunning) {
        session.flow.writeSave(session.game);
    }
}
