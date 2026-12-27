module app.scripts.ruins;

import core.stdc.math : floor;
import app.script : Script, materialNamed;
import app.scripts.caves : faceToward;
import app.scripts.areapaths : areaOf, pathAt;
import app.scripts.claims : Measure, Topic, claim;
import walk = app.scripts.walk;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf;
import base.units : Length;
import client.growing : worldHost;
import client.hosting : ensureRisingTag;
import client.sights : Corners, ensureSpot, firstCorner, nearestBlock, probeRule, sightNamed;
import client.structures : KeptSight, StructureHost;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.climatehere : ensureBottomAt;
import common.worldgen.horospheres : HorosphereId, ROOT, edgeOf, ensureHorosphereOver;
import common.worldgen.structure : SiteFrame, forwarded, frameOf, moveToLevel, rootSite, siteOf, turnSite;
import contract.material : Material;
import contract.sights : Sighting;
import contract.site : Turn;
import contract.tags : KindTag;
import plugins.game.areas : AreaId;

enum string RUIN_SIGHT = "Ruin";
enum string RUIN_CRYSTAL = "worlds:crystal";
enum string RUIN_PLINTH = "base:slate";
enum float PLINTH_BLOCKS = 5;
enum string TEMPLE_ALTAR = "worlds:altar";
enum uint PLACES = 6;
enum uint LEAST_WITH_RUIN = 5;
enum uint LEAST_WITH_TEMPLE = 3;
enum float SEEN_REACH = 3.5f;
enum uint MOST_RUIN_CORNERS = 4000;

SiteFrame ensureUprightOnBottom(ref Graph graph, SiteFrame ground, HorosphereId horosphere) {
    int edges = cast(int) floor(graph.view.ensureBottomAt(horosphere, walk.ensureVertex(graph, ground)) / graph.view.edgeOf());
    return graph.view.moveToLevel(forwarded(graph.view.turnSite(ground, Turn.pitchUp), -edges), 0);
}

Position ensureOnBottom(ref Graph graph, SiteFrame ground) {
    return walk.ensureVertex(graph, ensureUprightOnBottom(graph, ground, ROOT));
}

struct BottomTally {
    uint withRuin;
    uint withTemple;
}

BottomTally tallyBottom(ref Script world) {
    Graph* graph = &world.game.world.graph;
    Material crystal = world.game.materialNamed(RUIN_CRYSTAL);
    Material plinth = world.game.materialNamed(RUIN_PLINTH);
    Material altar = world.game.materialNamed(TEMPLE_ALTAR);
    Corners corners = Corners.from(graph.view, rootSite(graph.anchorSlot));
    BottomTally tally;
    foreach (place; 0 .. PLACES) {
        Position at = ensureOnBottom(*graph, graph.view.moveToLevel(corners.ensureNext(graph.view), 0));
        world.game.generateWithin(at, Length(SEEN_REACH));
        Maybe!Position shard = nearestBlock(*graph, at, crystal, Length(SEEN_REACH));
        if (shard.exists && nearestBlock(*graph, shard.value, plinth, Length(PLINTH_BLOCKS * world.game.blockLength().value)).exists) {
            tally.withRuin += 1;
        }
        if (nearestBlock(*graph, at, altar, Length(SEEN_REACH)).exists) {
            tally.withTemple += 1;
        }
    }
    corners.release();
    return tally;
}

void bottomBuildings(ref Script world) {
    world.defaultWorld();
    BottomTally tally = tallyBottom(world);
    world.claim(Topic.structures, "Buildings stand close together on the bottom rock: around most places on it under spawn, a ruin stands well within what is loaded around a body, and around half of them a temple does.", tally.withRuin >= LEAST_WITH_RUIN && tally.withTemple >= LEAST_WITH_TEMPLE, Measure.of("places on the rock", PLACES), Measure.of("with a ruin", tally.withRuin), Measure.of("with a temple", tally.withTemple), Measure.of("reach searched", SEEN_REACH));
}

enum uint MOST_GROUND_CORNERS = 6561;
enum uint MOST_BOTTOM_CORNERS = 243;
enum float BUILT_REACH = 0.8f;
enum int BUILT_HIGH = 24;
enum int BUILT_STEP = 3;

struct TempleUnder {
    uint corners;
    Maybe!Position altar;
}

TempleUnder templeUnder(ref Script world, HorosphereId ground) {
    Graph* graph = &world.game.world.graph;
    Maybe!AreaId wanted = areaOf(world.game, "worlds:temple-area");
    TempleUnder seen;
    Position inside;
    bool isTempled(SiteFrame corner) {
        seen.corners += 1;
        SiteFrame up = ensureUprightOnBottom(*graph, corner, ground);
        int z = 0;
        while (z < BUILT_HIGH && pathAt(world, walk.columnPosition(world, up, 0.5f, 0.5f, z + 0.5f)).leaf() != wanted) {
            z += BUILT_STEP;
        }
        inside = walk.columnPosition(world, up, 0.5f, 0.5f, z + 0.5f);
        return z < BUILT_HIGH;
    }
    if (firstCorner!isTempled(*graph, graph.horospheres.horosphere(ground).foot, MOST_BOTTOM_CORNERS).exists) {
        world.game.generateWithin(inside, Length(BUILT_REACH));
        seen.altar = nearestBlock(*graph, inside, world.game.materialNamed(TEMPLE_ALTAR), Length(BUILT_REACH));
    }
    return seen;
}

void bottomsOfGrounds(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    uint bottomed = 0;
    uint templed = 0;
    uint farthest = 0;
    foreach (index; 0 .. graph.horospheres.kinds.length) {
        KindTag tag = graph.horospheres.kinds.ptr[index].tag;
        if (graph.horospheres.kinds.ptr[index].abyss.exists) {
            bool isRising(SiteFrame corner) {
                return graph.view.ensureRisingTag(siteOf(corner), ROOT) == tag;
            }
            Maybe!SiteFrame corner = firstCorner!isRising(*graph, rootSite(graph.anchorSlot), MOST_GROUND_CORNERS);
            if (corner.exists) {
                HorosphereId ground = graph.view.ensureHorosphereOver(corner.value.node, corner.value.corner, ROOT).value;
                TempleUnder temple = templeUnder(world, ground);
                bottomed += 1;
                farthest = higherOf(farthest, temple.corners);
                if (temple.altar.exists) {
                    templed += 1;
                }
            }
        }
    }
    world.claim(Topic.structures, "Every bottom has its temples: under each kind of ground that rises over the start and has rock at its bottom, a library among them, a temple with its altar stands on that rock, so no bottom is without a way back.", bottomed > 1 && templed == bottomed, Measure.of("kinds of ground with a bottom", bottomed), Measure.of("with a temple", templed), Measure.of("most corners of a ground looked under for its first temple", farthest));
}

Maybe!Sighting ruinNumbered(ref Script world, uint wanted) {
    Graph* graph = &world.game.world.graph;
    MaybeIndex!uint index = sightNamed(*graph, RUIN_SIGHT);
    world.check(index.exists, "no plugin declares %s", RUIN_SIGHT.ptr);
    Maybe!Sighting found;
    if (index.exists) {
        StructureHost* host = worldHost(*graph);
        host.builder.graph = graph;
        KeptSight* kept = &host.sights.ptr[index.value];
        uint passed = 0;
        bool isWanted(SiteFrame corner) {
            Sighting seen;
            bool matched = probeRule(host, *kept, corner, seen);
            if (matched && passed == wanted) {
                found = Maybe!Sighting.of(seen);
            } else if (matched) {
                passed += 1;
            }
            return found.exists;
        }
        firstCorner!isWanted(*graph, rootSite(graph.anchorSlot), MOST_RUIN_CORNERS);
    }
    return found;
}

void ruinView(uint wanted)(ref Script view) {
    view.defaultWorld();
    Maybe!Sighting found = ruinNumbered(view, wanted);
    view.check(found.exists, "fewer than %u ruins stand under the ground vertices near spawn", wanted + 1);
    if (!view.isFailed) {
        Graph* graph = &view.game.world.graph;
        SiteFrame site = frameOf(found.value.site);
        view.mode(MovementMode.noclip);
        view.game.placeAt(ensureSpot(*graph, site, found.value.stand), Length(0));
        view.step();
        faceToward(view, ensureSpot(*graph, site, found.value.toward));
        view.step();
    }
}
