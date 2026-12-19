module plugins.game.restart;

import base.maybe : MaybeIndex;
import common.character.controller : Footing;
import client.plugins : registry, sceneCount, sceneNameAt, worldCount;
import client.structures : StructureProblem, WorldStep, growthProblem, placeWorldStructure, worldgenAt;
import common.worldgen.generation : StructureWorld, Worldgen, WorldgenKind;
import plugins.game.finding : startAtSight;
import plugins.game.game : Game, PickKind, WorldPick;
import plugins.game.hud : worldNameOf;

StructureProblem placeStructure(ref Game game) {
    StructureProblem problem = placeWorldStructure(game.world.graph);
    if (problem.isPresent) {
        return problem;
    } else if (game.placeAtSpawn() == Footing.airborne) {
        return StructureProblem.fromMessage(worldNameOf(game.world.graph.worldgen),"the body set down at the start finds no ground to stand on");
    } else {
        if (game.worlds.startAt.exists) {
            startAtSight(game, game.worlds.startAt.value);
            game.worlds.startAt = MaybeIndex!uint.init;
        }
        return growthProblem(game.world.graph);
    }
}

StructureProblem restartGame(ref Game game, Worldgen worldgen) {
    game.rebuildWorld(worldgen);
    return placeStructure(game);
}

Worldgen worldgenOf(WorldPick pick) {
    final switch (pick.kind) {
        case PickKind.world:
            return worldgenAt(pick.index);
        case PickKind.scene:
            StructureWorld scene = StructureWorld.fromName(sceneNameAt(pick.index));
            scene.choices = pick.choices;
            return Worldgen.fromStructure(scene);
    }
}

uint countOf(PickKind kind) {
    final switch (kind) {
        case PickKind.world:
            return worldCount();
        case PickKind.scene:
            return sceneCount();
    }
}

WorldPick stepped(WorldPick pick, WorldStep direction) {
    uint count = countOf(pick.kind);
    uint step = count - 1;
    if (direction == WorldStep.next) {
        step = 1;
    }
    return WorldPick((pick.index + step) % count, pick.kind);
}

MaybeIndex!uint worldIndexNamed(const(char)[] name) {
    uint index = 0;
    while (index < worldCount() && !isWorldNamed(index, name)) {
        index += 1;
    }
    if (index < worldCount()) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

bool isWorldNamed(uint index, const(char)[] name) {
    Worldgen worldgen = worldgenAt(index);
    return worldNameOf(worldgen) == name;
}

const(char)[] pickWorldName(WorldPick pick) {
    Worldgen worldgen = worldgenOf(pick);
    return worldNameOf(worldgen);
}

uint indexAmong(const(string)[] names, const(char)[] name) {
    uint index = 0;
    while (index < names.length && names[index] != name) {
        index += 1;
    }
    return index;
}

WorldPick pickOf(Worldgen worldgen) {
    const(string)[] worlds = registry().allNames();
    const(string)[] scenes = registry().allDebugNames();
    if (worldgen.kind != WorldgenKind.structure) {
        return WorldPick(0, PickKind.world);
    } else if (indexAmong(worlds, worldgen.structureName()) < worlds.length) {
        return WorldPick(indexAmong(worlds, worldgen.structureName()), PickKind.world);
    } else if (indexAmong(scenes, worldgen.structureName()) < scenes.length) {
        return WorldPick(indexAmong(scenes, worldgen.structureName()), PickKind.scene, worldgen.choices());
    } else {
        return WorldPick(0, PickKind.world);
    }
}
