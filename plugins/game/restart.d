module plugins.game.restart;

import base.array : Array;
import base.maybe : MaybeIndex;
import common.character.controller : Footing;
import client.growing : WorldStep, growthProblem, placeWorldStructure, worldgenAt;
import client.plugins : Worlds;
import client.structures : StructureProblem;
import common.graph : Graph;
import common.worldgen.generation : StructureWorld, Worldgen, WorldgenKind;
import plugins.game.destinations : Destination, listDestinations, startAtDestination;
import plugins.game.game : Game;
import plugins.game.names : worldNameOf;
import plugins.game.worldmenu : PickKind, StartTitle, WorldPick;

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

Worldgen worldgenOf(ref const Worlds worlds, WorldPick pick) {
    final switch (pick.kind) {
        case PickKind.world:
            return worlds.worldgenAt(pick.index);
        case PickKind.scene:
            StructureWorld scene = StructureWorld.fromName(worlds.sceneNameAt(pick.index));
            scene.choices = pick.choices;
            return Worldgen.fromStructure(scene);
    }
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

MaybeIndex!uint worldIndexNamed(ref const Worlds worlds, const(char)[] name) {
    uint index = 0;
    while (index < worlds.worldCount() && !worlds.isWorldNamed(index, name)) {
        index += 1;
    }
    return MaybeIndex!uint.within(index, worlds.worldCount());
}

bool isWorldNamed(ref const Worlds worlds, uint index, const(char)[] name) {
    Worldgen worldgen = worlds.worldgenAt(index);
    return worldNameOf(worldgen, worlds.loaded.palette) == name;
}

const(char)[] pickWorldName(ref const Worlds worlds, WorldPick pick) {
    Worldgen worldgen = worlds.worldgenOf(pick);
    return worldNameOf(worldgen, worlds.loaded.palette);
}

uint indexAmong(const(string)[] names, const(char)[] name) {
    uint index = 0;
    while (index < names.length && names[index] != name) {
        index += 1;
    }
    return index;
}

WorldPick pickOf(ref const Worlds worlds, Worldgen worldgen) {
    const(string)[] listed = worlds.allNames();
    const(string)[] scenes = worlds.allDebugNames();
    const(char)[] name = worldgen.structureName(worlds.loaded.palette);
    if (worldgen.kind != WorldgenKind.structure) {
        return WorldPick(0, PickKind.world);
    } else if (indexAmong(listed, name) < listed.length) {
        return WorldPick(indexAmong(listed, name), PickKind.world);
    } else if (indexAmong(scenes, name) < scenes.length) {
        return WorldPick(indexAmong(scenes, name), PickKind.scene, worldgen.choices());
    } else {
        return WorldPick(0, PickKind.world);
    }
}
