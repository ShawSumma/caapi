module plugins.game.session;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import client.structures : StructureProblem, WorldStep, growthProblem;
import plugins.game.bindings : Rules;
import plugins.game.game : Game, MenuStage, NoteKind, PickKind, SaveEntry, SaveName, Saving, Screen, UiAction, UiKind, WorldPick;
import plugins.game.restart : pickWorldName, placeStructure, stepped, worldIndexNamed, worldgenOf;
import plugins.game.save : SaveData, SaveHeader, Writer, applyEdits, applyState, entryOf, freshName, indexNamed, latestOf, readGame, sortByRecent, writeGame;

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
    void function(void* host, SaveName name, const(ubyte)[] bytes) write;
    void function(void* host, SaveName name) remove;
}

struct SessionHooks {
    void* host;
    void function(void* host, MenuStage stage) menuOpened;
    void function(void* host, ref const Game game) listed;
    void function(void* host, StructureProblem problem) failed;
    void function(void* host, NoteKind note) noted;
    void function(void* host, ref const Game game) entered;
    void function(void* host, StructureProblem problem) stopped;
    void function(void* host, const(char)* problem) refused;
}

struct WorldFlow {
    SaveStore store;
    SessionHooks hooks;
    SaveName saveName;
    WorldPick current;
    WorldPick standing;
    Rules rules;
    Rules standingRules;
    Saving saving;
    Standing place;

    bool isInWorld() const {
        return place == Standing.inWorld;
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
        const(char)[] world = pickWorldName(current);
        MaybeIndex!uint latest = latestOf(game.worlds.saves.slice(), world, rules);
        if (current.kind == PickKind.scene) {
            saving = Saving.scene;
        } else if (latest.exists) {
            useName(game.worlds.saves.ptr[latest.value].name);
        } else {
            useName(freshName(game.worlds.saves.slice(), world));
        }
    }

    Saved loadEdits(ref Game game, ref SaveData saved) {
        if (saving != Saving.enabled) {
            return Saved.absent;
        } else {
            Maybe!(Array!ubyte) bytes = store.read(store.host, saveName);
            if (!bytes.exists) {
                return Saved.absent;
            } else {
                const(char)* problem = readGame(bytes.value.slice(), game, saved);
                bytes.value.release();
                if (problem !is null) {
                    hooks.refused(hooks.host, problem);
                    saving = Saving.refused;
                    return Saved.absent;
                } else {
                    applyEdits(game, saved);
                    return Saved.present;
                }
            }
        }
    }

    void writeSave(ref const Game game) {
        if (saving == Saving.enabled && isInWorld()) {
            Writer writer;
            writeGame(game, writer);
            store.write(store.host, saveName, writer.bytes.slice());
            writer.bytes.release();
        }
    }

    StructureProblem startIn(ref Game game) {
        chooseSave(game);
        standingRules = rules;
        SaveData saved;
        Saved loaded = loadEdits(game, saved);
        StructureProblem problem = placeStructure(game);
        if (!problem.isPresent) {
            settle(game, saved, loaded);
            listSaves(game);
        }
        saved.release();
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
        hooks.entered(hooks.host, game);
    }

    void switchWorld(ref Game game, WorldStep direction) {
        writeSave(game);
        current = stepped(current, direction);
        chooseSave(game);
        begin(game);
    }

    void enterSave(ref Game game, uint index) {
        SaveEntry entry = game.worlds.saves.ptr[index];
        MaybeIndex!uint world = worldIndexNamed(entry.worldName());
        if (!world.exists) {
            hooks.noted(hooks.host, NoteKind.worldMissing);
            game.post(NoteKind.worldMissing);
        } else {
            current = WorldPick(world.value, PickKind.world);
            rules = entry.rules;
            useName(entry.name);
            begin(game);
        }
    }

    void enterFresh(ref Game game, WorldPick pick, Rules chosen) {
        current = pick;
        rules = chosen;
        if (pick.kind == PickKind.scene) {
            saving = Saving.scene;
        } else {
            useName(freshName(game.worlds.saves.slice(), pickWorldName(pick)));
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
        game.rebuildWorld(worldgenOf(current));
        game.startOver();
        game.worlds.failure = StructureProblem.init;
        SaveData saved;
        Saved loaded = loadEdits(game, saved);
        StructureProblem problem = placeStructure(game);
        if (!problem.isPresent) {
            settle(game, saved, loaded);
            writeSave(game);
        }
        saved.release();
        listSaves(game);
        return problem;
    }

    void retreat(ref Game game, StructureProblem failure) {
        hooks.failed(hooks.host, failure);
        current = standing;
        rules = standingRules;
        chooseSave(game);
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
                standing = WorldPick.init;
                retreat(game, grown);
            }
        }
    }

    void deleteSave(ref Game game, uint index) {
        store.remove(store.host, game.worlds.saves.ptr[index].name);
        if (game.worlds.current == MaybeIndex!uint.of(index)) {
            saving = Saving.enabled;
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
