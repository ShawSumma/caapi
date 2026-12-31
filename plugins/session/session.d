module plugins.session.session;

import base.array : Array;
import base.clock : nowSeconds;
import base.maybe : Maybe, MaybeIndex;
import base.stdio : printed;
import client.growing : WorldStep, growthProblem;
import client.hosting : MESSAGE_CAPACITY;
import client.structures : StructureProblem;
import client.texels : Subpixels;
import common.node : BlockShape;
import common.worldgen.generation : Worldgen;
import plugins.controls.bindings : Rules;
import plugins.controls.config : ClientConfig;
import plugins.controls.input : Request;
import plugins.journal.notes : NoteKind;
import plugins.screens.names : NAME_CAPACITY, savedTitle;
import plugins.screens.ui : Screen, UiAction, UiKind;
import plugins.session.game : Game;
import plugins.session.restart : pickedWorld, placeStructure, stepped, worldSavedAs, worldgenOf;
import plugins.session.save : SaveData, SaveHeader, Writer, applyEdits, applyState, entryOf, freshName, indexNamed, isSnapshot, latestOf, readGame, snapshotName, sortByRecent, writeGame;
import plugins.session.worldmenu : MenuStage, PickKind, SaveEntry, SaveName, Saving, WorldPick;

enum double AUTOSAVE_SECONDS = 30;
enum string NOT_SAVED = "Could not save. Check that there is free space.";

enum Saved : ubyte {
    absent,
    present,
}

enum Standing : ubyte {
    outside,
    inWorld,
}

struct SaveStore {
    void* host;
    void function(void* host, ref Array!SaveName names) names;
    size_t function(void* host, SaveName name, ubyte[] into) readStart;
    Maybe!(Array!ubyte) function(void* host, SaveName name) read;
    Saved function(void* host, SaveName name, const(ubyte)[] bytes) write;
    void function(void* host, SaveName name) remove;
}

void leaveStage(void* host, MenuStage stage) {
}

void leaveSession(void* host, ref const Game game) {
}

void leaveProblem(void* host, StructureProblem problem) {
}

void leaveNote(void* host, NoteKind note) {
}

StructureProblem unopened(SaveName name, const(char)* problem) {
    char[NAME_CAPACITY] named;
    char[MESSAGE_CAPACITY] buffer;
    const(char)[] shown = savedTitle(name.slice(), named[]);
    return StructureProblem.toPlayer(printed(buffer[], "%.*s %s", cast(int) shown.length, shown.ptr, problem));
}

void leaveConfig(void* host) {
}

void leavePicture(void* host, ref Game game, Saved kept) {
    tellSnapshot(game, kept, Saved.absent);
}

void tellSnapshot(ref Game game, Saved kept, Saved picture) {
    if (kept == Saved.present && picture == Saved.present) {
        game.write(0, "Game saved. Screenshot saved.");
    } else if (kept == Saved.present) {
        game.write(0, "Game saved, but the screenshot failed.");
    } else if (picture == Saved.present) {
        game.write(0, "Screenshot saved, but the game could not be saved.");
    } else {
        game.write(0, NOT_SAVED);
    }
}

struct SessionHooks {
    void* host;
    void function(void* host, MenuStage stage) menuOpened = &leaveStage;
    void function(void* host, ref const Game game) listed = &leaveSession;
    void function(void* host, StructureProblem problem) failed = &leaveProblem;
    void function(void* host, NoteKind note) noted = &leaveNote;
    void function(void* host, ref const Game game) entered = &leaveSession;
    void function(void* host, StructureProblem problem) stopped = &leaveProblem;
    void function(void* host) configChanged = &leaveConfig;
    void function(void* host, ref Game game, Saved kept) snapshot = &leavePicture;
}

struct WorldFlow {
    SaveStore store;
    SessionHooks hooks;
    SaveName saveName;
    WorldPick current;
    WorldPick standing;
    Rules rules;
    Rules standingRules;
    SaveName standingName;
    Saving standingSaving;
    double lastSave = 0;
    BlockShape newShape;
    BlockShape shape;
    BlockShape standingShape;
    Saving saving;
    Standing place;

    bool isInWorld() const {
        return place == Standing.inWorld;
    }

    void useConfig(ref const ClientConfig config, ref Subpixels shown) {
        shown = config.subpixels;
        newShape = config.blockShape;
    }

    bool isSaveDue(double now) const {
        return now - lastSave > AUTOSAVE_SECONDS;
    }

    void handle(ref Game game, Request request) {
        final switch (request) {
            case Request.nothing:
                break;
            case Request.previousWorld:
                switchWorld(game, WorldStep.previous);
                break;
            case Request.nextWorld:
                switchWorld(game, WorldStep.next);
                break;
            case Request.menu:
                pause(game);
                break;
            case Request.bindingsChanged:
                hooks.configChanged(hooks.host);
                break;
            case Request.snapshot:
                hooks.snapshot(hooks.host, game, keepSnapshot(game));
                break;
        }
    }

    void openMenu(ref Game game, MenuStage stage) {
        hooks.menuOpened(hooks.host, stage);
        game.openScreen(Screen.menu);
        game.worlds.stage = stage;
    }

    void pause(ref Game game) {
        writeSave(game);
        listSaves(game);
        openMenu(game, MenuStage.playing);
    }

    void fail(ref Game game, StructureProblem problem) {
        hooks.failed(hooks.host, problem);
        game.worlds.failure = problem;
    }

    void listSaves(ref Game game) {
        game.worlds.saves.clear();
        Array!SaveName names;
        store.names(store.host, names);
        foreach (name; names.slice()) {
            ubyte[SaveHeader.sizeof] start;
            size_t length = store.readStart(store.host, name, start[]);
            Maybe!SaveEntry entry = entryOf(name.slice(), start[0 .. length]);
            if (entry.exists) {
                game.worlds.saves.append(entry.value);
            }
        }
        names.release();
        sortByRecent(game.worlds.saves.slice());
        game.worlds.current = MaybeIndex!uint.init;
        if (saving != Saving.scene) {
            game.worlds.current = indexNamed(game.worlds.saves.slice(), saveName.slice());
        }
        game.worlds.saving = saving;
        hooks.listed(hooks.host, game);
    }

    void useName(SaveName name) {
        saveName = name;
        saving = Saving.enabled;
    }

    void chooseSave(ref const Game game) {
        const(char)[] world = (*game.plugins).pickedWorld(current).saveName;
        MaybeIndex!uint latest = latestOf(game.worlds.saves.slice(), world, rules);
        shape = newShape;
        if (current.kind == PickKind.scene) {
            saving = Saving.scene;
        } else if (latest.exists) {
            useName(game.worlds.saves.ptr[latest.value].name);
            shape = game.worlds.saves.ptr[latest.value].shape;
        } else {
            useName(freshName(game.worlds.saves.slice(), world));
        }
    }

    StructureProblem loadEdits(ref Game game, ref SaveData saved, ref Saved loaded) {
        if (saving != Saving.enabled) {
            return StructureProblem.init;
        } else {
            Maybe!(Array!ubyte) bytes = store.read(store.host, saveName);
            if (!bytes.exists) {
                return StructureProblem.init;
            } else {
                const(char)* problem = readGame(bytes.value.slice(), game, saved);
                bytes.value.release();
                if (problem !is null) {
                    return unopened(saveName, problem);
                } else {
                    applyEdits(game, saved);
                    loaded = Saved.present;
                    return StructureProblem.init;
                }
            }
        }
    }

    StructureProblem fill(ref Game game) {
        SaveData saved;
        Saved loaded;
        StructureProblem problem = loadEdits(game, saved, loaded);
        if (!problem.isPresent) {
            problem = placeStructure(game);
        }
        if (!problem.isPresent) {
            settle(game, saved, loaded);
        }
        saved.release();
        return problem;
    }

    Saved writeAs(ref const Game game, SaveName name) {
        Writer writer;
        writeGame(game, writer);
        Saved written = store.write(store.host, name, writer.bytes.slice());
        writer.bytes.release();
        return written;
    }

    void writeSave(ref Game game) {
        if (saving == Saving.enabled && isInWorld() && writeAs(game, saveName) == Saved.absent) {
            game.write(0, NOT_SAVED);
        }
        lastSave = nowSeconds();
    }

    Saved keepSnapshot(ref Game game) {
        if (saving == Saving.scene || !isInWorld()) {
            return Saved.absent;
        } else {
            listSaves(game);
            Saved kept = writeAs(game, snapshotName(game.worlds.saves.slice(), (*game.plugins).pickedWorld(current).saveName));
            listSaves(game);
            return kept;
        }
    }

    SaveName openedName(ref const Game game, ref const SaveEntry entry) {
        SaveName opened = entry.name;
        if (isSnapshot(entry)) {
            Maybe!(Array!ubyte) bytes = store.read(store.host, entry.name);
            if (bytes.exists) {
                opened = freshName(game.worlds.saves.slice(), entry.worldName());
                store.write(store.host, opened, bytes.value.slice());
                bytes.value.release();
            }
        }
        return opened;
    }

    StructureProblem startIn(ref Game game) {
        chooseSave(game);
        return start(game);
    }

    StructureProblem startFrom(ref Game game, SaveName name) {
        useName(name);
        return start(game);
    }

    StructureProblem start(ref Game game) {
        standingRules = rules;
        Worldgen worldgen = game.world.graph.worldgen;
        if (worldgen.shape != shape) {
            worldgen.shape = shape;
            game.rebuildWorld(worldgen);
        }
        StructureProblem problem = fill(game);
        if (!problem.isPresent) {
            listSaves(game);
        }
        return problem;
    }

    void settle(ref Game game, ref SaveData saved, Saved loaded) {
        if (loaded == Saved.present) {
            applyState(game, saved);
        }
        place = Standing.inWorld;
        game.worlds.stage = MenuStage.playing;
        standing = current;
        standingRules = rules;
        standingShape = shape;
        standingName = saveName;
        standingSaving = saving;
        hooks.entered(hooks.host, game);
    }

    void switchWorld(ref Game game, WorldStep direction) {
        writeSave(game);
        current = (*game.plugins).stepped(current, direction);
        chooseSave(game);
        begin(game);
    }

    void enterSave(ref Game game, uint index) {
        SaveEntry entry = game.worlds.saves.ptr[index];
        MaybeIndex!uint world = (*game.plugins).worldSavedAs(entry.worldName());
        if (!world.exists) {
            hooks.noted(hooks.host, NoteKind.worldMissing);
            game.post(NoteKind.worldMissing);
        } else {
            current = WorldPick(world.value, PickKind.world);
            rules = entry.rules;
            shape = entry.shape;
            useName(openedName(game, entry));
            begin(game);
        }
    }

    void enterFresh(ref Game game, WorldPick pick, Rules chosen) {
        current = pick;
        rules = chosen;
        shape = newShape;
        if (pick.kind == PickKind.scene) {
            saving = Saving.scene;
        } else {
            useName(freshName(game.worlds.saves.slice(), (*game.plugins).pickedWorld(pick).saveName));
        }
        begin(game);
    }

    void begin(ref Game game) {
        StructureProblem problem = enter(game);
        if (problem.isPresent && !isInWorld()) {
            openMenu(game, MenuStage.opening);
            fail(game, problem);
        } else if (problem.isPresent) {
            retreat(game, problem);
        }
    }

    StructureProblem enter(ref Game game) {
        game.rules = rules;
        Worldgen worldgen = (*game.plugins).worldgenOf(current);
        worldgen.shape = shape;
        game.rebuildWorld(worldgen);
        game.startOver();
        game.worlds.failure = StructureProblem.init;
        StructureProblem problem = fill(game);
        if (!problem.isPresent) {
            writeSave(game);
        }
        listSaves(game);
        return problem;
    }

    void retreat(ref Game game, StructureProblem failure) {
        current = standing;
        rules = standingRules;
        shape = standingShape;
        saveName = standingName;
        saving = standingSaving;
        enterInstead(game, failure);
    }

    void retreatHome(ref Game game, StructureProblem failure) {
        current = WorldPick.init;
        rules = standingRules;
        chooseSave(game);
        enterInstead(game, failure);
    }

    void enterInstead(ref Game game, StructureProblem failure) {
        hooks.failed(hooks.host, failure);
        StructureProblem problem = enter(game);
        if (problem.isPresent) {
            hooks.stopped(hooks.host, problem);
        } else {
            openMenu(game, MenuStage.playing);
            game.worlds.failure = failure;
        }
    }

    void watchGrowth(ref Game game) {
        StructureProblem grown = growthProblem(game.world.graph);
        if (grown.isPresent && !game.worlds.failure.isPresent) {
            if (current.isSameEntry(WorldPick.init)) {
                pause(game);
                fail(game, grown);
            } else {
                retreatHome(game, grown);
            }
        }
    }

    void deleteSave(ref Game game, uint index) {
        store.remove(store.host, game.worlds.saves.ptr[index].name);
        if (game.worlds.current == MaybeIndex!uint.of(index)) {
            saving = Saving.enabled;
            shape = newShape;
            begin(game);
        }
        listSaves(game);
        game.worlds.pickedSave = MaybeIndex!uint.init;
    }

    bool takeAction(ref Game game, UiAction action) {
        if (action.kind == UiKind.continueSave) {
            writeSave(game);
            enterSave(game, action.index);
            return true;
        } else if (action.kind == UiKind.startWorld) {
            writeSave(game);
            enterFresh(game, game.worlds.picked.value, game.worlds.newRules);
            return true;
        } else if (action.kind == UiKind.deleteSave) {
            deleteSave(game, action.index);
            return true;
        } else {
            return false;
        }
    }
}
