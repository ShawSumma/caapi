module plugins.session.restart;

import base.array : Array;
import base.maybe : MaybeIndex;
import common.character.controller : Footing;
import client.growing : WorldStep, growthProblem, placeWorldStructure, worldgenAt;
import client.plugins : Worlds;
import client.structures : StructureProblem;
import common.graph : Graph;
import common.worldgen.generation : Worldgen;
import common.worldgen.world : World;
import plugins.cheats.destinations : Destination, listDestinations, startAtDestination;
import plugins.session.game : Game;
import plugins.session.worldmenu : PickKind, StartTitle, WorldPick;

StructureProblem placeStructure(ref Game game) {
    StructureProblem problem = placeWorldStructure(game.world.graph, game.plugins);
    if (problem.isPresent) {
        return problem;
    } else {
        Footing footing = game.placeAtSpawn();
        StructureProblem growth = growthProblem(game.world.graph);
        if (growth.isPresent) {
            return growth;
        } else if (footing == Footing.airborne) {
            return StructureProblem.toPlayer("This world has no ground at the starting place.");
        } else {
            if (game.worlds.startAt.exists) {
                startAtDestination(game, game.worlds.startAt.value);
                game.worlds.startAt = MaybeIndex!uint.init;
            }
            return growthProblem(game.world.graph);
        }
    }
}

StructureProblem restartGame(ref Game game, Worldgen worldgen) {
    game.rebuildWorld(worldgen);
    return placeStructure(game);
}

const(World)* pickedWorld(ref const Worlds worlds, WorldPick pick) {
    final switch (pick.kind) {
        case PickKind.world:
            return &worlds.worlds.ptr[pick.index];
        case PickKind.scene:
            return &worlds.scenes.ptr[pick.index];
    }
}

Worldgen worldgenOf(ref const Worlds worlds, WorldPick pick) {
    return Worldgen.fromWorld(worlds.pickedWorld(pick), pick.choices);
}

void listStarts(ref Game game, uint world) {
    game.worlds.starts.clear();
    game.worlds.startAt = MaybeIndex!uint.init;
    Graph scratch = Graph.make(game.world.graph.layout.dimension, (*game.plugins).worldgenAt(world), game.loaded);
    scratch.bindView();
    StructureProblem problem = placeWorldStructure(scratch, game.plugins);
    if (!problem.isPresent) {
        Array!Destination list;
        listDestinations(scratch, game.tables.areaKinds.slice(), list);
        foreach (ref to; list.slice()) {
            game.worlds.starts.append(StartTitle.of(to.title, to.groupTitle));
        }
        list.release();
    }
    scratch.release();
}

uint countOf(ref const Worlds worlds, PickKind kind) {
    final switch (kind) {
        case PickKind.world:
            return worlds.worldCount();
        case PickKind.scene:
            return worlds.sceneCount();
    }
}

WorldPick stepped(ref const Worlds worlds, WorldPick pick, WorldStep direction) {
    uint count = worlds.countOf(pick.kind);
    uint step = count - 1;
    if (direction == WorldStep.next) {
        step = 1;
    }
    return WorldPick((pick.index + step) % count, pick.kind);
}

MaybeIndex!uint worldSavedAs(ref const Worlds worlds, const(char)[] saveName) {
    uint index = 0;
    while (index < worlds.worldCount() && worlds.worlds.ptr[index].saveName != saveName) {
        index += 1;
    }
    return MaybeIndex!uint.within(index, worlds.worldCount());
}

MaybeIndex!uint placeAmong(const(World)[] listed, const(World)* world) {
    uint index = 0;
    while (index < listed.length && &listed[index] !is world) {
        index += 1;
    }
    return MaybeIndex!uint.within(index, listed.length);
}

WorldPick pickOf(ref const Worlds worlds, Worldgen worldgen) {
    MaybeIndex!uint world = worlds.worlds.slice().placeAmong(worldgen.world);
    MaybeIndex!uint scene = worlds.scenes.slice().placeAmong(worldgen.world);
    if (world.exists) {
        return WorldPick(world.value, PickKind.world);
    } else if (scene.exists) {
        return WorldPick(scene.value, PickKind.scene, worldgen.choices);
    } else {
        return WorldPick(0, PickKind.world);
    }
}
