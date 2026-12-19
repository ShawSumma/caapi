module web.main;

import core.stdc.stdlib : calloc;
import base.array : Array;
import base.clock : FrameClock, nowMilliseconds, nowSeconds;
import base.maybe : Maybe, MaybeIndex;
import base.names : ENUM_NAMES;
import base.stdio : printed;
import base.units : Time;
import app.linked : LINKED;
import client.plugins : Linked, gatherWorlds, worldCount, worldNameAt;
import client.structures : StructureProblem, WorldStep;
import common.settings : CHUNK_DIMENSION;
import plugins.api.flags : Flags;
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
import crown = plugins.crown.plugin;
import escher = plugins.escher.plugin;
import fixtures = plugins.fixtures.plugin;
import plugins.game.clicks : clickHud, hudClickOf;
import plugins.game.bindings : Rules;
import plugins.game.config : ClientConfig;
import plugins.game.screens : settingOf, settingValueOf;
import plugins.game.game : Game, KeyStroke, MOST_STEP_SECONDS, MenuStage, NoteKind, PickKind, SaveName, Screen, UiAction, UiKind, WorldPick, frameInputOf;
import plugins.game.hud : FrameMeter, Hud, MouseCapture, STATUS_CAPACITY, statusLine;
import plugins.game.input : BUTTON_NAME_CAPACITY, Controls, Request, buttonName, typeText;
import plugins.game.restart : worldgenOf;
import plugins.game.session : SaveStore, SessionHooks, WorldFlow;
import horospheres = plugins.horospheres.plugin;
import hollow = plugins.hollow.plugin;
import lattice = plugins.lattice.plugin;
import library = plugins.library.plugin;
import palace = plugins.palace.plugin;
import road = plugins.road.plugin;
import rooms = plugins.rooms.plugin;
import ship = plugins.ship.plugin;
import skies = plugins.skies.plugin;
import staircases = plugins.staircases.plugin;
import tower = plugins.tower.plugin;
import trail = plugins.trail.plugin;
import vaults = plugins.vaults.plugin;
import worlds = plugins.worlds.plugin;
import web.renderer : WebRenderer;

immutable Linked[28] WORLD_PLUGINS = [
    Linked("base", &base.plugin),
    Linked("blocks", &blocks.plugin),
    Linked("box", &box.plugin),
    Linked("canopy", &canopy.plugin),
    Linked("buildings", &buildings.plugin),
    Linked("connector", &connector.plugin),
    Linked("horospheres", &horospheres.plugin),
    Linked("rooms", &rooms.plugin),
    Linked("arbor", &arbor.plugin),
    Linked("babel", &babel.plugin),
    Linked("backrooms", &backrooms.plugin),
    Linked("caves", &caves.plugin),
    Linked("city", &city.plugin),
    Linked("crown", &crown.plugin),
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
    Linked("trail", &trail.plugin),
    Linked("vaults", &vaults.plugin),
    Linked("worlds", &worlds.plugin),
];
immutable Linked[LINKED.length + WORLD_PLUGINS.length] WEB_PLUGINS = LINKED[] ~ WORLD_PLUGINS[];

enum double FRAME_WORK_MILLISECONDS = 13.0;
enum double LEAST_TASK_MILLISECONDS = 2.0;
enum double AUTOSAVE_SECONDS = 30;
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
}

extern (C) nothrow @nogc {
    void web_status(const(char)* text);
    void web_fail(const(char)* text);
    void web_free_pointer();
    uint web_store_size(const(char)* key, uint keyLength);
    uint web_store_read(const(char)* key, uint keyLength, ubyte* into, uint capacity);
    void web_store_write(const(char)* key, uint keyLength, const(ubyte)* from, uint length);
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

void writeStored(const(char)[] key, const(ubyte)[] bytes) {
    web_store_write(key.ptr, cast(uint) key.length, bytes.ptr, cast(uint) bytes.length);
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

void storeSave(void* host, SaveName name, const(ubyte)[] bytes) {
    char[STORE_KEY_CAPACITY] key;
    writeStored(keyFor(name, key[]), bytes);
}

void removeSave(void* host, SaveName name) {
    char[STORE_KEY_CAPACITY] key;
    const(char)[] stored = keyFor(name, key[]);
    web_store_remove(stored.ptr, cast(uint) stored.length);
}

void menuOpened(void* host, MenuStage stage) {
}

void listed(void* host, ref const Game game) {
}

void failed(void* host, StructureProblem problem) {
}

void noted(void* host, NoteKind note) {
}

void refused(void* host, const(char)* problem) {
}

void entered(void* host, ref const Game game) {
    Session* own = cast(Session*) host;
    if (own.flow.current.kind == PickKind.world) {
        writeStored(WORLD_KEY, cast(const(ubyte)[]) worldNameAt(own.flow.current.index));
    }
    own.marks.set(SessionMark.titleStale);
}

void stopped(void* host, StructureProblem problem) {
    Session* own = cast(Session*) host;
    web_fail(problem.text.ptr);
    own.marks.set(SessionMark.stopped);
}

struct Session {
    Game game;
    WebRenderer renderer;
    Hud hud;
    ClientConfig config;
    Controls controls;
    FrameClock clock;
    FrameMeter meter;
    double mouseDx = 0;
    double mouseDy = 0;
    double lastSave = 0;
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
        flow.hooks = SessionHooks(&this, &menuOpened, &listed, &failed, &noted, &entered, &stopped, &refused);
        flow.rules = chosen;
        renderer.setup(CHUNK_DIMENSION, width, height);
        loadConfig();
        flow.current = WorldPick(storedWorld(), PickKind.world);
        game = Game.make(worldgenOf(flow.current), config.reach);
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
        lastSave = started;
        marks.set(SessionMark.titleStale);
    }

    uint storedWorld() {
        Maybe!(Array!ubyte) bytes = readStored(WORLD_KEY);
        uint index = 0;
        if (bytes.exists) {
            while (index < worldCount() && worldNameAt(index) != cast(const(char)[]) bytes.value.slice()) {
                index += 1;
            }
            bytes.value.release();
        }
        if (index < worldCount()) {
            return index;
        } else {
            return 0;
        }
    }

    void loadConfig() {
        Maybe!(Array!ubyte) bytes = readStored(CONFIG_KEY);
        if (bytes.exists) {
            config = ClientConfig.fromText(cast(const(char)[]) bytes.value.slice());
            bytes.value.release();
        } else {
            config = ClientConfig.make();
        }
        controls.bindings = config.bindings;
    }

    void saveConfig() {
        config.bindings = controls.bindings;
        Array!char text;
        config.write(text);
        writeStored(CONFIG_KEY, cast(const(ubyte)[]) text.slice());
        text.release();
    }

    void writeSave() {
        flow.writeSave(game);
        lastSave = nowSeconds();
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
        if (isRunning && now - lastSave > AUTOSAVE_SECONDS) {
            writeSave();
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
            handle(controls.keyDown(game, key, press));
        }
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
        marks.set(SessionMark.titleStale);
    }

    void openMenu() {
        flow.pause(game);
        lastSave = nowSeconds();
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
                saveConfig();
            } else if (action.exists) {
                flow.takeAction(game, action.value);
                lastSave = nowSeconds();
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
            openMenu();
        } else if (state == MouseCapture.captured && game.screen == Screen.menu && !game.isOutsideWorld()) {
            game.closeScreen();
        }
        marks.set(SessionMark.titleStale);
    }
}

__gshared Session* session;

uint flagOf(bool condition) {
    if (condition) {
        return 1;
    } else {
        return 0;
    }
}

extern (C) void web_start(uint width, uint height, float renderRadius, uint creative) {
    gatherWorlds(WEB_PLUGINS[]);
    session = cast(Session*) calloc(1, Session.sizeof);
    *session = Session.init;
    Rules rules = Rules.survival;
    if (creative != 0) {
        rules = Rules.creative;
    }
    session.start(width, height, renderRadius, rules);
}

extern (C) void web_enter(uint world) {
    session.flow.current = WorldPick(world, PickKind.world);
    session.flow.chooseSave(session.game);
    session.flow.begin(session.game);
}

extern (C) void web_frame() {
    if (session.isRunning) {
        session.frame();
    }
}

extern (C) void web_resize(uint width, uint height) {
    session.renderer.resize(width, height);
}

extern (C) char* web_name_buffer() {
    return session.name.ptr;
}

extern (C) uint web_takes_keys(uint captured) {
    return flagOf(captured != 0 || session.game.screen != Screen.none);
}

extern (C) void web_key_down(uint length, uint press) {
    session.keyDown(session.name[0 .. length], cast(KeyStroke) press);
}

extern (C) void web_text(uint typed) {
    if (session.takesKeys() && typed < char.max) {
        typeText(session.game, cast(char) typed);
    }
}

extern (C) void web_key_up(uint length) {
    session.controls.keyUp(session.game, session.name[0 .. length]);
}

extern (C) void web_button(uint pressed, float x, float y) {
    session.button(pressed, x, y);
}

extern (C) void web_button_up(uint released) {
    session.buttonUp(released);
}

extern (C) void web_pointer(float x, float y) {
    session.hud.pointAt(x, y);
}

extern (C) void web_motion(double dx, double dy) {
    session.motion(dx, dy);
}

extern (C) uint web_wants_lock() {
    return flagOf(session.wantsLock());
}

extern (C) void web_capture(uint state) {
    session.capture(cast(MouseCapture) state);
}

extern (C) void web_blur() {
    session.hud.letGo();
    session.controls.letGoAll(session.game);
}

extern (C) const(double)* web_frame_report() {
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
    return session.report.ptr;
}

extern (C) void web_save() {
    if (session.isRunning) {
        session.writeSave();
    }
}
