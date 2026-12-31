module check.areapaths;

import base.array : Array;
import base.clock : nowMilliseconds;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : lowerOf;
import base.units : Length;
import check.script : Script, StepHook;
import walk = check.walk;
import common.graph : Graph;
import common.material : Material;
import common.position : Position;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.site : Turn;
import common.worldgen.structure : SiteFrame, turnSite;
import common.worldgen.tags : KindTag, RoomTag;
import plugins.map.areas : AreaId, AreaPath, Finding, Toast, areaOfGround, areaOfRoom, areaPathAt, areaUnder, chainOf, crossingIndex, pathText, withChain;
import plugins.session.game : Game;

Maybe!AreaId areaOf(ref const Game game, RoomTag room) {
    return game.tables.areaKinds.slice().areaOfRoom(room);
}

AreaPath pathAt(ref Script world, Position at) {
    world.game.world.graph.ensureGravityAt(at);
    return areaPathAt(world.game, at);
}

Maybe!AreaId areaOf(ref const Game game, KindTag ground) {
    return game.tables.areaKinds.slice().areaOfGround(ground);
}

AreaPath pathOf(Tag)(ref const Game game, Tag place) {
    return game.tables.areaKinds.slice().chainOf(areaOf(game, place).value);
}

AreaPath pathUnder(ref const Game game, KindTag ground, KindTag layer) {
    AreaPath path = pathOf(game, ground);
    path.add(game.tables.areaKinds.slice().areaUnder(layer, ground).value);
    return path;
}

AreaPath pathOn(ref const Game game, KindTag ground, RoomTag room) {
    return withChain(pathOf(game, ground), pathOf(game, room));
}

enum double SETTLED_SECONDS = 1.5;

struct Watched {
    Array!Toast toasts;
    Maybe!Toast seen;
    AreaPath current;
    uint changes;

    void release() {
        toasts.release();
    }
}

void watchAreas(ref Script world, void* context) {
    Watched* watched = cast(Watched*) context;
    Maybe!Toast toast = world.game.areas.toast;
    if (toast.exists && toast != watched.seen) {
        watched.toasts.append(toast.value);
        watched.seen = toast;
    }
    if (world.game.areas.current != watched.current) {
        watched.changes += 1;
        watched.current = world.game.areas.current;
    }
}

void watch(ref Script world, ref Watched watched) {
    watched.current = world.game.areas.current;
    watched.seen = world.game.areas.toast;
    world.onStep(StepHook(&watchAreas, &watched));
}

const(char)[] lastShown(ref const Game game, ref const Watched watched, char[] buffer) {
    if (watched.toasts.length == 0) {
        return "";
    } else {
        return shown(game, watched.toasts.ptr[watched.toasts.length - 1].path, buffer);
    }
}

uint toastsMatching(ref const Watched watched, const(AreaPath)[] wanted) {
    uint matched = 0;
    foreach (index, ref toast; watched.toasts.slice()) {
        if (index < wanted.length && toast.path == wanted[index] && toast.finding == Finding.discovered) {
            matched += 1;
        }
    }
    return matched;
}

uint crossedBetween(ref Script world, AreaPath one, AreaPath other) {
    MaybeIndex!uint index = crossingIndex(world.game, one.leaf().value, other.leaf().value);
    if (index.exists) {
        return world.game.areas.crossings.ptr[index.value].count;
    } else {
        return 0;
    }
}

const(char)[] shown(ref const Game game, ref const AreaPath path, char[] buffer) {
    return game.tables.areaKinds.slice().pathText(path.slice(), buffer);
}

enum uint COST_CALLS = 40;
enum uint COST_ROUNDS = 5;
enum double MICROSECONDS_PER_MILLISECOND = 1000;
enum double CHECK_MICROSECONDS = 15;

struct Cost {
    double place = double.infinity;
    size_t depth;
}

Cost costAt(ref Script world, Position at) {
    world.game.generateWithin(at, world.game.blockLength());
    Cost least;
    least.depth = areaPathAt(world.game, at).count;
    foreach (round; 0 .. COST_ROUNDS) {
        double start = nowMilliseconds();
        foreach (call; 0 .. COST_CALLS) {
            AreaPath path = areaPathAt(world.game, at);
        }
        double end = nowMilliseconds();
        least.place = lowerOf(least.place, (end - start) * MICROSECONDS_PER_MILLISECOND / COST_CALLS);
    }
    return least;
}

bool isInArea(ref Script world, SiteFrame column, float x, float y, float z, RoomTag room) {
    return pathAt(world, walk.columnPosition(world, column, x, y, z)).leaf() == Maybe!AreaId.of(areaOf(world.game, room).value);
}

SiteFrame upright(ref Graph graph, SiteFrame site) {
    return graph.view.turnSite(graph.view.turnSite(site, Turn.pitchUp), Turn.rollRight);
}

Maybe!Material generatedCell(ref Script world, SiteFrame column, int x, int y, int z) {
    Position at = walk.cellPosition(world, column, x, y, z);
    world.game.generateWithin(at, Length(0));
    return walk.generatedAt(world, at);
}

bool isOpenCell(ref Script world, SiteFrame column, int x, int y, int z) {
    Maybe!Material held = generatedCell(world, column, x, y, z);
    return held.exists && held.value == Material.none;
}

bool isSolidCell(ref Script world, SiteFrame column, int x, int y, int z) {
    Maybe!Material held = generatedCell(world, column, x, y, z);
    return held.exists && held.value != Material.none;
}
