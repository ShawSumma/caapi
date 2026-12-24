module app.scripts.ruins;

import core.stdc.math : floor;
import base.array : Array;
import base.maybe : Maybe;
import base.units : Length;
import client.growing : worldHost;
import client.sights : Corners, ensureSpot, nearestBlock, sightAt, sightCount;
import client.structures : KeptSight, StructureHost;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.climatehere : ensureBottomAt;
import common.worldgen.horospheres : ROOT, edgeOf;
import common.worldgen.structure : SiteFrame, forwarded, frameOf, moveToLevel, rootSite, siteOf, turnSite;
import contract.material : Material;
import contract.sights : Sighting;
import contract.site : Turn;
import app.script : Script, materialNamed;
import app.scripts.caves : faceToward;
import app.scripts.claims : Measure, Topic, claim;
import walk = app.scripts.walk;

enum string RUIN_SIGHT = "Ruin on the bottom rock";
enum string RUIN_CRYSTAL = "worlds:crystal";
enum string RUIN_PLINTH = "base:slate";
enum float PLINTH_BLOCKS = 5;
enum string TEMPLE_ALTAR = "worlds:altar";
enum uint PLACES = 6;
enum uint LEAST_WITH_RUIN = 5;
enum uint LEAST_WITH_TEMPLE = 3;
enum float SEEN_REACH = 3.5f;
enum uint MOST_RUIN_CORNERS = 4000;

Position ensureOnBottom(ref Graph graph, SiteFrame ground) {
    Position vertex = walk.ensureVertex(graph, ground);
    int edges = cast(int) floor(graph.view.ensureBottomAt(ROOT, vertex) / graph.view.edgeOf());
    return walk.ensureVertex(graph, graph.view.moveToLevel(forwarded(graph.view.turnSite(ground, Turn.pitchUp), -edges), 0));
}

void bottomBuildings(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    Material crystal = world.game.materialNamed(RUIN_CRYSTAL);
    Material plinth = world.game.materialNamed(RUIN_PLINTH);
    Material altar = world.game.materialNamed(TEMPLE_ALTAR);
    Corners corners = Corners.from(graph.view, rootSite(graph.anchorSlot));
    uint withRuin = 0;
    uint withTemple = 0;
    foreach (place; 0 .. PLACES) {
        Position at = ensureOnBottom(*graph, graph.view.moveToLevel(corners.ensureNext(graph.view), 0));
        world.game.generateWithin(at, Length(SEEN_REACH));
        Maybe!Position shard = nearestBlock(*graph, at, crystal, Length(SEEN_REACH));
        if (shard.exists && nearestBlock(*graph, shard.value, plinth, Length(PLINTH_BLOCKS * world.game.blockLength().value)).exists) {
            withRuin += 1;
        }
        if (nearestBlock(*graph, at, altar, Length(SEEN_REACH)).exists) {
            withTemple += 1;
        }
    }
    corners.release();
    world.claim(Topic.structures, "Buildings stand close together on the bottom rock: around most places on it under spawn, a ruin stands well within what is loaded around a body, and around half of them a temple does.", withRuin >= LEAST_WITH_RUIN && withTemple >= LEAST_WITH_TEMPLE, Measure.of("places on the rock", PLACES), Measure.of("with a ruin", withRuin), Measure.of("with a temple", withTemple), Measure.of("reach searched", SEEN_REACH));
}

Maybe!Sighting ruinNumbered(ref Script world, uint wanted) {
    Graph* graph = &world.game.world.graph;
    uint index = 0;
    while (index < sightCount(*graph) && sightAt(*graph, index).title != RUIN_SIGHT) {
        index += 1;
    }
    StructureHost* host = worldHost(*graph);
    host.builder.graph = graph;
    KeptSight* kept = &host.sights.ptr[index];
    Corners corners = Corners.from(graph.view, rootSite(graph.anchorSlot));
    Maybe!Sighting found;
    uint passed = 0;
    uint looked = 0;
    while (!found.exists && looked < MOST_RUIN_CORNERS && corners.hasNext()) {
        SiteFrame corner = corners.ensureNext(graph.view);
        Sighting seen;
        looked += 1;
        host.rules += 1;
        bool matched = kept.declared.rule(&host.declare.api, siteOf(corner), &seen, kept.data.ptr);
        host.rules -= 1;
        host.takeRefusal();
        if (matched && passed == wanted) {
            found = Maybe!Sighting.of(seen);
        } else if (matched) {
            passed += 1;
        }
    }
    corners.release();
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
