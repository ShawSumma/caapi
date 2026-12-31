module check.finds;

import core.stdc.math : cos, sin;
import check.cavewalks : CaveCell, Ledges, WalkSpread, cellFloor, standingUnder, walkFrom;
import check.claims : Measure, Topic, claim;
import check.lattice : OPEN_BAND;
import check.script : Script;
import walk = check.walk : apartOn;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : RADIANS_PER_DEGREE;
import base.units : Length;
import client.sights : Arrival, Probed, ensureSpot, nearestBlock, probeSight, sightAt, sightLeadingTo;
import common.graph : Graph;
import common.material : Material;
import common.position : Position;
import common.worldgen.horospheres : edgeOf;
import common.worldgen.site : Spot;
import common.worldgen.structure : SiteFrame, frameOf;
import common.worldgen.tags : KindTag;
import plugins.worlds.tags : BUNKER, BURIED_LAB, GEODE;

enum float FIND_REACH = 1.3f;
enum uint AROUND = 12;
enum float WING_OUT = 7.5f;
enum float RING_OUT = 5.5f;
enum float CHAMBER_OUT = 2.5f;
enum float MOST_ASIDE_CELLS = 2.5f;
enum uint BUNKER_WINGS = 4;
enum int DEEPEST_FIND = -96;
enum size_t MOST_HELD = 4;
enum float FARTHEST_EDGES = 8;

struct FindWalk {
    SiteFrame site;
    float floor = 0;
    WalkSpread spread;
}

float heightOn(ref Script world, SiteFrame site, Position at) {
    Graph* graph = &world.game.world.graph;
    float nearest = float.infinity;
    float height = 0;
    foreach (z; DEEPEST_FIND .. 0) {
        float away = apartOn(world, at, ensureSpot(*graph, site, Spot(0, 0, z)));
        if (away < nearest) {
            nearest = away;
            height = z;
        }
    }
    return height;
}

Maybe!FindWalk walkFind(ref Script world, KindTag place) {
    Graph* graph = &world.game.world.graph;
    MaybeIndex!uint index = sightLeadingTo(*graph, place);
    world.check(index.exists, "Worlds declares no sight that leads to the find");
    Maybe!FindWalk made;
    if (index.exists) {
        const(char)[] title = sightAt(*graph, index.value).title;
        Probed probed = probeSight(*graph, index.value, Arrival.beside);
        world.check(probed.found.exists, "no %.*s lies near where Worlds starts", cast(int) title.length, title.ptr);
        if (probed.found.exists) {
            FindWalk found;
            found.site = frameOf(probed.found.value.column);
            Position start = probed.found.value.stand;
            found.floor = heightOn(world, found.site, start);
            world.game.generateWithin(start, Length(FIND_REACH));
            Maybe!CaveCell under = (*graph).standingUnder(start);
            world.check(under.exists, "nothing to stand on in the %.*s", cast(int) title.length, title.ptr);
            if (under.exists) {
                walkFrom(*graph, under.value, OPEN_BAND, Ledges.taken, found.spread);
                made = Maybe!FindWalk.of(found);
            }
        }
    }
    return made;
}

bool isTrodden(ref Script world, ref const FindWalk walked, float away, float degrees) {
    Graph* graph = &world.game.world.graph;
    float angle = degrees * RADIANS_PER_DEGREE;
    Position at = ensureSpot(*graph, walked.site, Spot(away * cos(angle), away * sin(angle), walked.floor));
    float reach = MOST_ASIDE_CELLS * world.game.blockLength().value;
    size_t index = 0;
    while (index < walked.spread.cells.length && !(apartOn(world, at, (*graph).cellFloor(walked.spread.cells.ptr[index].cell)) < reach)) {
        index += 1;
    }
    return index < walked.spread.cells.length;
}

uint troddenAround(ref Script world, ref const FindWalk walked, float away, uint places) {
    uint count = 0;
    foreach (place; 0 .. places) {
        if (isTrodden(world, walked, away, 360.0f * place / places)) {
            count += 1;
        }
    }
    return count;
}

struct Buried {
    KindTag place;
    Material[MOST_HELD] held;
    uint count;
}

Buried[3] buriedIn(ref const Script world) {
    return [
        Buried(GEODE, [world.content.laid.worlds.crystal, Material.none, Material.none, Material.none], 1),
        Buried(BUNKER, [world.blocks.spool, world.blocks.sieve, world.blocks.chest, world.content.laid.worlds.packedDirt], 4),
        Buried(BURIED_LAB, [world.content.laid.labs.lab, world.content.laid.labs.press, world.blocks.chest, world.content.laid.worlds.crystal], 4),
    ];
}

void holdBuried(ref Script world) {
    foreach (ref buried; buriedIn(world)) {
        world.defaultWorld();
        Graph* graph = &world.game.world.graph;
        MaybeIndex!uint index = sightLeadingTo(*graph, buried.place);
        world.check(index.exists, "Worlds declares no sight that leads to the find");
        if (!world.isFailed) {
            const(char)[] title = sightAt(*graph, index.value).title;
            Probed probed = probeSight(*graph, index.value, Arrival.beside);
            world.check(probed.found.exists, "no %.*s lies near where Worlds starts", cast(int) title.length, title.ptr);
            if (!world.isFailed) {
                Position at = probed.found.value.stand;
                world.game.generateWithin(at, Length(FIND_REACH));
                uint wanted = buried.count;
                uint found = 0;
                foreach (material; buried.held[0 .. buried.count]) {
                    if (nearestBlock(*graph, at, material, Length(FIND_REACH)).exists) {
                        found += 1;
                    }
                }
                float edges = apartOn(world, walk.ensureVertex(*graph, walk.ensureStart(world)), at) / graph.view.edgeOf();
                world.claim(Topic.structures, "Under the default world there are things to dig into near spawn: a geode lined with crystal, a bunker with a spool, a sieve, a chest and packed dirt in its way out, and a lab with a bench, a press, a chest and a crystal.", found == wanted && edges < FARTHEST_EDGES, Measure.of("looked at", title), Measure.of("things it should hold", wanted), Measure.of("found there", found), Measure.of("edges from the start", edges));
            }
        }
    }
}

enum int RUNGS_LOOKED = 90;
enum float BESIDE_HATCH = 4.5f;
immutable float[2][4] AXIS_CELLS = [[0.5f, 0.5f], [-0.5f, 0.5f], [0.5f, -0.5f], [-0.5f, -0.5f]];

bool isRungAt(ref Script world, SiteFrame site, int z) {
    size_t index = 0;
    bool found = false;
    while (index < AXIS_CELLS.length && !found) {
        Position at = ensureSpot(world.game.world.graph, site, Spot(AXIS_CELLS[index][0], AXIS_CELLS[index][1], z + 0.5f));
        world.game.generateWithin(at, Length(0));
        found = walk.isOf(walk.generatedAt(world, at), world.content.laid.city.ladder);
        index += 1;
    }
    return found;
}

void bunkerLadder(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    Probed probed = probeSight(*graph, sightLeadingTo(*graph, BUNKER).value, Arrival.beside);
    world.check(probed.found.exists, "no bunker lies near where Worlds starts");
    if (!world.isFailed) {
        SiteFrame site = frameOf(probed.found.value.column);
        int foot = cast(int) heightOn(world, site, probed.found.value.stand);
        int top = foot;
        while (top < foot + RUNGS_LOOKED && isRungAt(world, site, top)) {
            top += 1;
        }
        world.game.placeAt(ensureSpot(*graph, site, Spot(0.5f, 0.5f, top + 0.5f)), Length(0));
        float above = world.altitude().value / world.game.blockLength().value;
        world.game.placeAt(ensureSpot(*graph, site, Spot(BESIDE_HATCH, BESIDE_HATCH, top + BESIDE_HATCH)), Length(0));
        world.wait(walk.LANDING_SECONDS);
        float land = world.altitude().value / world.game.blockLength().value - 1;
        world.claim(Topic.structures, "The ladder of a buried bunker leads out: its rungs run without a gap from the hall's floor up a shaft to a hatch over the land.", top > foot + 1 && above > land, Measure.of("rungs", top - foot), Measure.of("blocks of the top over the plane", above), Measure.of("blocks of the land over the plane", land));
    }
}

void walkBuried(ref Script world) {
    world.defaultWorld();
    Maybe!FindWalk bunker = walkFind(world, BUNKER);
    if (bunker.exists) {
        uint wings = troddenAround(world, bunker.value, WING_OUT, BUNKER_WINGS);
        world.claim(Topic.structures, "A buried bunker is a round hall with a wing on each of its four sides, and a body in the hall walks into all four.", wings == BUNKER_WINGS, Measure.of("wings walked into", wings), Measure.of("cells walked", bunker.value.spread.cells.length));
        bunker.value.spread.release();
    }
    Maybe!FindWalk lab = walkFind(world, BURIED_LAB);
    if (lab.exists) {
        uint ring = troddenAround(world, lab.value, RING_OUT, AROUND);
        uint chamber = troddenAround(world, lab.value, CHAMBER_OUT, AROUND);
        world.claim(Topic.structures, "A buried lab is a ring round a crystal behind glass: a body walks the whole way round the ring, and through a door in the glass to the crystal.", ring == AROUND && chamber > 0, Measure.of("places round the ring", AROUND), Measure.of("walked to", ring), Measure.of("places by the crystal walked to", chamber), Measure.of("cells walked", lab.value.spread.cells.length));
        lab.value.spread.release();
    }
}
