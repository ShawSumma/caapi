module app.capture;

import core.stdc.stdio : FILE, fwrite;
import base.maybe : Maybe, MaybeIndex;
import base.stdio : snprintf;
import base.units : Length, Ratio, Time;
import client.camera : Camera;
import client.structures : StructureProblem;
import common.character.controller : CharacterState, MovementMode;
import common.worldgen.generation : Worldgen;
import plugins.api.flags : Flags;
import plugins.crafting.crafting : IdSet;
import plugins.crafting.inventory : Cycle;
import plugins.game.bindings : Bindings, Bound, Rules;
import plugins.game.clones : cloneIndexOf;
import plugins.game.game : Click, FrameInput, Game, Key, KeyStroke, MenuStage, NoteKind, SaveEntry, Saving, Screen, UiAction, UiKind, WorldMenu;
import plugins.game.hud : Hud;
import plugins.game.input : Controls;
import plugins.game.restart : placeStructure;
import plugins.game.save : ENTRY_CAPACITY, Reader, SAVE_FORMAT, SaveData, WORLDGEN_VERSION, Writer, applyEdits, applyState, entryField, putName, readGame, takeName, writeGame;

enum uint CAPTURE_MAGIC = 0x63617074;
enum uint CAPTURE_FORMAT = 1;
enum size_t PROBLEM_CAPACITY = 1280;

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
}

enum Pressed : ubyte {
    button,
    wheelBack,
    wheelAhead,
}

struct HudClick {
    Pressed pressed;
    Click click;
}

struct CaptureHeader {
    uint magic;
    uint format;
    uint saveFormat;
    uint worldgen;
    char[ENTRY_CAPACITY] entry = 0;
    Length reach;
    Ratio comfort;
    float renderRadius = 0;
    uint width;
    uint height;
}

struct Keyframe {
    Worldgen worldgen;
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
    return CaptureHeader(CAPTURE_MAGIC, CAPTURE_FORMAT, SAVE_FORMAT, WORLDGEN_VERSION, entryField(), reach, game.comfort, game.world.renderRadius, width, height);
}

const(char)* headerProblem(const(ubyte)[] bytes, ref CaptureHeader header) {
    Reader reader = Reader(bytes);
    if (!reader.take(header) || header.magic != CAPTURE_MAGIC) {
        return "is not a caapi capture";
    } else if (header.format != CAPTURE_FORMAT) {
        return "was written by another capture format";
    } else if (header.saveFormat != SAVE_FORMAT) {
        return "was captured with another save format";
    } else if (header.worldgen != WORLDGEN_VERSION) {
        return "was captured with another version of world generation, so its world would not be the same";
    } else if (header.entry != entryField()) {
        return "was captured with another plugin interface version";
    } else {
        return null;
    }
}

Maybe!UiAction clickHud(ref Game game, ref Hud hud, ref Controls controls, HudClick clicked) {
    final switch (clicked.pressed) {
        case Pressed.wheelBack:
            hud.wheel(game, Cycle.back);
            return Maybe!UiAction.init;
        case Pressed.wheelAhead:
            hud.wheel(game, Cycle.ahead);
            return Maybe!UiAction.init;
        case Pressed.button:
            return clickButton(game, hud, controls, clicked.click);
    }
}

Maybe!UiAction clickButton(ref Game game, ref Hud hud, ref Controls controls, Click click) {
    Maybe!UiAction action = hud.actionAt();
    if (!action.exists) {
        return action;
    } else if (action.value.kind == UiKind.rebind) {
        controls.awaiting = Maybe!Bound.of(Bound(cast(ubyte) action.value.index));
        return Maybe!UiAction.init;
    } else if (action.value.kind == UiKind.resetBindings) {
        controls.bindings = Bindings.defaults();
        return action;
    } else if (action.value.kind == UiKind.continueSave || action.value.kind == UiKind.startWorld || action.value.kind == UiKind.deleteSave || action.value.kind == UiKind.setting) {
        return action;
    } else {
        game.apply(action.value, click);
        return Maybe!UiAction.init;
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
        Keyframe kept = Keyframe(game.world.graph.worldgen, game.characterState, game.camera, controls, game.seeing, game.lastHeld, game.rules, game.mode, cast(uint) save.bytes.length, cast(uint) game.clones.length);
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
        written.putName(name);
    }

    void keyUp(const(char)[] name) {
        mark(Captured.keyUp);
        written.putName(name);
    }

    void letGo() {
        mark(Captured.letGo);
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
        made.controls = Controls.make();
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
            return fail("is cut short in a record");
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
            }
        }
    }

    Advance readKeyframe() {
        Keyframe kept;
        if (!reader.take(kept) || reader.at + kept.saveBytes > reader.bytes.length) {
            return fail("is cut short in a keyframe");
        } else {
            const(ubyte)[] save = reader.bytes[reader.at .. reader.at + kept.saveBytes];
            reader.at += kept.saveBytes;
            game.rules = kept.rules;
            game.rebuildWorld(kept.worldgen);
            game.startOver();
            SaveData saved;
            const(char)* refused = readGame(save, *game, saved);
            Advance advanced = Advance.read;
            if (refused !is null) {
                snprintf(problem.ptr, problem.length, "holds a keyframe whose save %s", refused);
                advanced = Advance.failed;
            } else {
                applyEdits(*game, saved);
                StructureProblem placed = placeStructure(*game);
                if (placed.isPresent) {
                    snprintf(problem.ptr, problem.length, "holds a keyframe whose world did not start: %s", placed.text.ptr);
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
        game.perception = game.sensed();
        game.reveal.update(game.perception);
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
            return fail("is cut short in a keyframe's clones");
        }
    }

    Advance readFrame() {
        CapturedFrame captured;
        if (!reader.take(captured)) {
            return fail("is cut short in a frame");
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
                width = captured.width;
                height = captured.height;
                hud.build(*game, controls, width, height);
                return Advance.stepped;
            }
        }
    }

    Advance readKeyDown() {
        KeyStroke stroke;
        const(char)[] name;
        if (!reader.take(stroke) || !reader.takeName(name)) {
            return fail("is cut short in a key press");
        } else {
            controls.keyDown(*game, name, stroke);
            return Advance.read;
        }
    }

    Advance readKeyUp() {
        const(char)[] name;
        if (!reader.takeName(name)) {
            return fail("is cut short in a key release");
        } else {
            controls.keyUp(*game, name);
            return Advance.read;
        }
    }

    Advance readMenu() {
        MenuStage stage;
        if (!reader.take(stage)) {
            return fail("is cut short in opening the menu");
        } else {
            game.openScreen(Screen.menu);
            game.worlds.stage = stage;
            return Advance.read;
        }
    }

    Advance readPointer() {
        PointedAt at;
        if (!reader.take(at)) {
            return fail("is cut short in a pointer move");
        } else {
            hud.pointAt(at.x, at.y);
            return Advance.read;
        }
    }

    Advance readClick() {
        HudClick clicked;
        if (!reader.take(clicked)) {
            return fail("is cut short in a click");
        } else {
            clickHud(*game, hud, controls, clicked);
            return Advance.read;
        }
    }

    Advance readListing() {
        Listing listing;
        if (!reader.take(listing)) {
            return fail("is cut short in a list of saves");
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
                return fail("is cut short in a list of saves");
            }
        }
    }

    Advance readFailure() {
        StructureProblem told;
        if (!reader.take(told)) {
            return fail("is cut short in a failure");
        } else {
            game.worlds.failure = told;
            return Advance.read;
        }
    }

    Advance readNote() {
        NoteKind kind;
        if (!reader.take(kind)) {
            return fail("is cut short in a note");
        } else {
            game.post(kind);
            return Advance.read;
        }
    }

    void release() {
        hud.release();
    }
}
