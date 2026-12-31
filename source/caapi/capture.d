module caapi.capture;

import core.stdc.stdio : FILE, fwrite;
import base.flags : Flags;
import base.maybe : MaybeIndex;
import base.stdio : snprintf;
import base.units : Length, Ratio, Time;
import client.camera : Camera;
import client.plugins : Worlds;
import client.structures : StructureProblem;
import common.character.controller : CharacterState, MovementMode;
import common.node : BlockShape;
import common.worldgen.generation : Worldgen, WorldgenKind;
import plugins.clones.clones : cloneIndexOf;
import plugins.controls.bindings : Rules;
import plugins.controls.clicks : HudClick, clickHud, pointHud;
import plugins.controls.input : Controls, isButtonName, typeText;
import plugins.controls.keys : FrameInput, Key, KeyStroke;
import plugins.crafting.crafting : IdSet;
import plugins.journal.notes : NoteKind;
import plugins.lenses.senses : sensed;
import plugins.screens.hud : Hud;
import plugins.screens.ui : Screen;
import plugins.session.game : Game;
import plugins.session.restart : countOf, pickOf, placeStructure, worldgenOf;
import plugins.session.save : Reader, SAVE_FORMAT, SaveData, WORLDGEN_VERSION, Writer, applyEdits, applyState, putText, readGame, takeText, writeGame;
import plugins.session.worldmenu : MenuStage, SaveEntry, Saving, WorldMenu, WorldPick;

enum uint CAPTURE_MAGIC = 0x63617074;
enum uint CAPTURE_FORMAT = 10;
enum size_t PROBLEM_CAPACITY = 1280;
enum string OTHER_VERSION = "was recorded with another version of the game and cannot be played.";
enum string DAMAGED = "is damaged and cannot be played.";

enum Captured : ubyte {
    keyframe,
    frame,
    keyDown,
    keyUp,
    letGo,
    pointer,
    click,
    menu,
    listed,
    failure,
    note,
    typed,
    closed,
}

struct CaptureHeader {
    uint magic;
    uint format;
    uint saveFormat;
    uint worldgen;
    Length reach;
    Ratio comfort;
    float renderRadius = 0;
    uint width;
    uint height;
}

struct CapturedWorld {
    WorldPick pick;
    float groundTiltRadians = 0;
    WorldgenKind kind;
    BlockShape shape;

    static CapturedWorld of(ref const Worlds worlds, Worldgen worldgen) {
        return CapturedWorld(worlds.pickOf(worldgen), worldgen.groundTiltRadians, worldgen.kind, worldgen.shape);
    }

    bool isIn(ref const Worlds worlds) const {
        return pick.index < worlds.countOf(pick.kind);
    }

    Worldgen worldgenIn(ref const Worlds worlds) const {
        Worldgen made = worlds.worldgenOf(pick);
        made.groundTiltRadians = groundTiltRadians;
        made.kind = kind;
        made.shape = shape;
        return made;
    }
}

struct Keyframe {
    CapturedWorld world;
    CharacterState body;
    Camera camera;
    Controls controls;
    IdSet seeing;
    Flags!Key lastHeld;
    Rules rules;
    MovementMode mode;
    uint saveBytes;
    uint clones;
}

struct ClonePose {
    CharacterState state;
    Camera camera;
    Flags!Key lastHeld;
    uint id;
    uint frame;
}

struct CapturedFrame {
    CharacterState body;
    Camera camera;
    FrameInput input;
    Time dt;
    uint width;
    uint height;
}

struct Listing {
    MaybeIndex!uint current;
    MaybeIndex!uint picked;
    Saving saving;
    uint count;
}

struct PointedAt {
    float x = 0;
    float y = 0;
}

CaptureHeader captureHeaderOf(ref const Game game, Length reach, uint width, uint height) {
    return CaptureHeader(CAPTURE_MAGIC, CAPTURE_FORMAT, SAVE_FORMAT, WORLDGEN_VERSION, reach, game.comfort, game.world.renderRadius, width, height);
}

const(char)* headerProblem(const(ubyte)[] bytes, ref CaptureHeader header) {
    Reader reader = Reader(bytes);
    if (!reader.take(header) || header.magic != CAPTURE_MAGIC) {
        return "is not a Caapi recording.";
    } else if (header.format != CAPTURE_FORMAT || header.saveFormat != SAVE_FORMAT || header.worldgen != WORLDGEN_VERSION) {
        return OTHER_VERSION;
    } else {
        return null;
    }
}

struct CaptureWriter {
    Writer written;

    void start(CaptureHeader header) {
        written.put(header);
    }

    void mark(Captured kind) {
        written.put(kind);
    }

    void keyframe(ref const Game game, ref const Controls controls) {
        Writer save;
        writeGame(game, save);
        Keyframe kept = Keyframe(CapturedWorld.of(*game.plugins, game.world.graph.worldgen), game.characterState, game.camera, controls, game.seeing, game.lastHeld, game.rules, game.mode, cast(uint) save.bytes.length, cast(uint) game.clones.length);
        mark(Captured.keyframe);
        written.put(kept);
        written.putAll(save.bytes.slice());
        save.bytes.release();
        foreach (clone; game.clones.slice()) {
            ClonePose pose = ClonePose((*clone).state, (*clone).camera, (*clone).lastHeld, (*clone).id, (*clone).frame);
            written.put(pose);
        }
    }

    void frame(ref const Game game, FrameInput input, Time dt, uint width, uint height) {
        CapturedFrame made = CapturedFrame(game.characterState, game.camera, input, dt, width, height);
        mark(Captured.frame);
        written.put(made);
    }

    void keyDown(const(char)[] name, KeyStroke stroke) {
        mark(Captured.keyDown);
        written.put(stroke);
        written.putText(name);
    }

    void keyUp(const(char)[] name) {
        mark(Captured.keyUp);
        written.putText(name);
    }

    void typed(char made) {
        mark(Captured.typed);
        written.put(made);
    }

    void letGo() {
        mark(Captured.letGo);
    }

    void closed() {
        mark(Captured.closed);
    }

    void pointer(float x, float y) {
        PointedAt at = PointedAt(x, y);
        mark(Captured.pointer);
        written.put(at);
    }

    void click(HudClick clicked) {
        mark(Captured.click);
        written.put(clicked);
    }

    void menu(MenuStage stage) {
        mark(Captured.menu);
        written.put(stage);
    }

    void listed(ref const WorldMenu worlds) {
        Listing listing = Listing(worlds.current, worlds.pickedSave, worlds.saving, cast(uint) worlds.saves.length);
        mark(Captured.listed);
        written.put(listing);
        written.putAll(worlds.saves.slice());
    }

    void failure(ref const StructureProblem problem) {
        mark(Captured.failure);
        written.put(problem);
    }

    void note(NoteKind kind) {
        mark(Captured.note);
        written.put(kind);
    }

    bool flushTo(FILE* file) {
        size_t wrote = fwrite(written.bytes.ptr, 1, written.bytes.length, file);
        bool whole = wrote == written.bytes.length;
        written.bytes.clear();
        return whole;
    }

    void release() {
        written.bytes.release();
    }
}

enum Advance : ubyte {
    read,
    stepped,
    ended,
    failed,
}

struct Replay {
    Game* game;
    Reader reader;
    Controls controls;
    Hud hud;
    Time dt;
    uint width;
    uint height;
    char[PROBLEM_CAPACITY] problem = 0;

    static Replay of(Game* game, const(ubyte)[] bytes) {
        Replay made;
        made.game = game;
        made.reader = Reader(bytes, CaptureHeader.sizeof);
        made.controls = Controls.make(game.linkage.extras);
        return made;
    }

    Advance fail(const(char)* told) {
        snprintf(problem.ptr, problem.length, "%s", told);
        return Advance.failed;
    }

    Advance next() {
        Advance advanced = Advance.read;
        while (advanced == Advance.read) {
            advanced = readRecord();
        }
        return advanced;
    }

    Advance readRecord() {
        Captured kind;
        if (reader.at == reader.bytes.length) {
            return Advance.ended;
        } else if (!reader.take(kind)) {
            return fail(DAMAGED);
        } else {
            final switch (kind) {
                case Captured.keyframe:
                    return readKeyframe();
                case Captured.frame:
                    return readFrame();
                case Captured.keyDown:
                    return readKeyDown();
                case Captured.keyUp:
                    return readKeyUp();
                case Captured.letGo:
                    hud.letGo();
                    controls.letGoAll(*game);
                    return Advance.read;
                case Captured.pointer:
                    return readPointer();
                case Captured.click:
                    return readClick();
                case Captured.menu:
                    return readMenu();
                case Captured.listed:
                    return readListing();
                case Captured.failure:
                    return readFailure();
                case Captured.note:
                    return readNote();
                case Captured.typed:
                    return readTyped();
                case Captured.closed:
                    game.closeScreen();
                    return Advance.read;
            }
        }
    }

    Advance readKeyframe() {
        Keyframe kept;
        if (!reader.take(kept) || reader.at + kept.saveBytes > reader.bytes.length) {
            return fail(DAMAGED);
        } else if (!kept.world.isIn(*game.plugins)) {
            return fail(OTHER_VERSION);
        } else {
            const(ubyte)[] save = reader.bytes[reader.at .. reader.at + kept.saveBytes];
            reader.at += kept.saveBytes;
            game.rules = kept.rules;
            game.rebuildWorld(kept.world.worldgenIn(*game.plugins));
            game.startOver();
            SaveData saved;
            const(char)* refused = readGame(save, *game, saved);
            Advance advanced = Advance.read;
            if (refused !is null) {
                snprintf(problem.ptr, problem.length, "holds a save that %s", refused);
                advanced = Advance.failed;
            } else {
                applyEdits(*game, saved);
                StructureProblem placed = placeStructure(*game);
                if (placed.isPresent) {
                    snprintf(problem.ptr, problem.length, "holds a world that did not start: %s", placed.text.ptr);
                    advanced = Advance.failed;
                } else {
                    applyState(*game, saved);
                    pose(kept);
                    advanced = readClonePoses(kept.clones);
                }
            }
            saved.release();
            return advanced;
        }
    }

    void pose(ref const Keyframe kept) {
        controls = kept.controls;
        game.mode = kept.mode;
        game.seeing = kept.seeing;
        game.lastHeld = kept.lastHeld;
        game.characterState = kept.body;
        game.camera = kept.camera;
        game.altitude = game.ensureAltitude();
        game.perception = sensed(*game);
        game.reveal.update(game.perception, game.loaded.materials);
        game.updateView();
    }

    Advance readClonePoses(uint count) {
        uint read = 0;
        bool whole = true;
        while (whole && read < count) {
            ClonePose pose;
            whole = reader.take(pose);
            if (whole) {
                MaybeIndex!uint found = cloneIndexOf(*game, pose.id);
                if (found.exists) {
                    game.clones.ptr[found.value].state = pose.state;
                    game.clones.ptr[found.value].camera = pose.camera;
                    game.clones.ptr[found.value].lastHeld = pose.lastHeld;
                    game.clones.ptr[found.value].frame = pose.frame;
                }
            }
            read += 1;
        }
        if (whole) {
            return Advance.read;
        } else {
            return fail(DAMAGED);
        }
    }

    Advance readFrame() {
        CapturedFrame captured;
        if (!reader.take(captured)) {
            return fail(DAMAGED);
        } else {
            game.step(captured.input, captured.dt);
            if (!game.world.graph.slotOf(captured.body.position.node).exists) {
                snprintf(problem.ptr, problem.length, "lost the body at %.2f seconds", cast(double) game.time.value);
                return Advance.failed;
            } else {
                game.characterState = captured.body;
                game.camera = captured.camera;
                game.altitude = game.ensureAltitude();
                game.updateView();
                dt = captured.dt;
                if (captured.width > 0 && captured.height > 0) {
                    width = captured.width;
                    height = captured.height;
                }
                hud.build(*game, controls, width, height);
                return Advance.stepped;
            }
        }
    }

    Advance readKeyDown() {
        KeyStroke stroke;
        const(char)[] name;
        if (!reader.take(stroke) || !reader.takeText(name)) {
            return fail(DAMAGED);
        } else {
            controls.keyDown(*game, name, stroke);
            return Advance.read;
        }
    }

    Advance readKeyUp() {
        const(char)[] name;
        if (!reader.takeText(name)) {
            return fail(DAMAGED);
        } else {
            if (isButtonName(name)) {
                hud.letGo();
            }
            controls.keyUp(*game, name);
            return Advance.read;
        }
    }

    Advance readTyped() {
        char made;
        if (!reader.take(made)) {
            return fail(DAMAGED);
        } else {
            typeText(*game, made);
            return Advance.read;
        }
    }

    Advance readMenu() {
        MenuStage stage;
        if (!reader.take(stage)) {
            return fail(DAMAGED);
        } else {
            game.openScreen(Screen.menu);
            game.worlds.stage = stage;
            return Advance.read;
        }
    }

    Advance readPointer() {
        PointedAt at;
        if (!reader.take(at)) {
            return fail(DAMAGED);
        } else {
            pointHud(*game, hud, at.x, at.y);
            return Advance.read;
        }
    }

    Advance readClick() {
        HudClick clicked;
        if (!reader.take(clicked)) {
            return fail(DAMAGED);
        } else {
            clickHud(*game, hud, controls, clicked);
            return Advance.read;
        }
    }

    Advance readListing() {
        Listing listing;
        if (!reader.take(listing)) {
            return fail(DAMAGED);
        } else {
            game.worlds.saves.clear();
            uint read = 0;
            bool whole = true;
            while (whole && read < listing.count) {
                SaveEntry entry;
                whole = reader.take(entry);
                if (whole) {
                    game.worlds.saves.append(entry);
                }
                read += 1;
            }
            game.worlds.current = listing.current;
            game.worlds.pickedSave = listing.picked;
            game.worlds.saving = listing.saving;
            if (whole) {
                return Advance.read;
            } else {
                return fail(DAMAGED);
            }
        }
    }

    Advance readFailure() {
        StructureProblem told;
        if (!reader.take(told)) {
            return fail(DAMAGED);
        } else {
            game.worlds.failure = told;
            return Advance.read;
        }
    }

    Advance readNote() {
        NoteKind kind;
        if (!reader.take(kind)) {
            return fail(DAMAGED);
        } else {
            game.post(kind);
            return Advance.read;
        }
    }

    void release() {
        hud.release();
    }
}
