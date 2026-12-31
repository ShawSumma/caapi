module check.areavoid;

import check.areapaths : SETTLED_SECONDS, Watched, areaOf, pathOf, pathUnder, shown, watch;
import check.claims : Measure, Topic, claim;
import check.script : Script, StepHook;
import check.voidsites : MOST_PLACE_SAMPLES, RegionRule, Regioned, Sample, VOID_MARGIN_EDGES, VoidSection = Section, axesAt, belowCrust, isInSection, nextVertex, sampleVoid, seedUnderSpawn;
import walk = check.walk;
import base.array : Array;
import base.maybe : Maybe;
import base.units : Length;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.worldgen.site : SitePart;
import common.worldgen.structure : SiteFrame, edgeCells, ensureSiteHash;
import common.worldgen.tags : KindTag, RoomTag;
import plugins.grounds.tags : WILD;
import plugins.lattice.tags : GARDENS_AREA, GROVE_AREA, ISLANDS_AREA, OPEN_AREA, ROCKS_AREA, WORKS_AREA;
import plugins.map.areas : AreaId, AreaPath;
import plugins.screens.hud : LINE_CAPACITY;
import plugins.session.game : Game;
import plugins.worlds.tags : DEEP_VOID, MIDDLE_VOID, UPPER_VOID;

immutable KindTag[3] VOID_LAYERS = [UPPER_VOID, MIDDLE_VOID, DEEP_VOID];
immutable RoomTag[6] REGION_AREAS = [WORKS_AREA, GARDENS_AREA, GROVE_AREA, ISLANDS_AREA, ROCKS_AREA, OPEN_AREA];
enum float REGION_STAND_CELLS = 2.5f;

alias RegionSeeds = Maybe!SiteFrame[REGION_AREAS.length];

RegionSeeds regionSeeds(ref Script world) {
    Graph* graph = &world.game.world.graph;
    RegionSeeds found;
    Maybe!SiteFrame first = seedUnderSpawn(*graph);
    if (first.exists) {
        Array!Sample samples;
        sampleVoid(*graph, first.value, MOST_PLACE_SAMPLES, samples);
        RegionRule rule = RegionRule.make(&world.content.places.lattice);
        foreach (ref sample; samples.slice()) {
            Regioned region = rule.regionOf(*graph, sample.at, sample.vertex);
            foreach (index, area; REGION_AREAS) {
                if (region.distance == 0 && region.area == area && !found[index].exists) {
                    found[index] = Maybe!SiteFrame.of(sample.up);
                }
            }
        }
        rule.release();
        samples.release();
    }
    return found;
}

bool isVoidLayer(ref const Game game, ref const AreaPath path) {
    size_t index = 0;
    while (index < VOID_LAYERS.length && path.areas[0 .. 2] != pathUnder(game, WILD, VOID_LAYERS[index]).slice()) {
        index += 1;
    }
    return index < VOID_LAYERS.length;
}

bool isRegionPath(ref const Game game, ref const AreaPath path, RoomTag area) {
    return path.count == 3 && isVoidLayer(game, path) && path.areas[2] == areaOf(game, area).value;
}

bool isVoidPath(ref const Game game, ref const AreaPath path) {
    size_t index = 0;
    while (index < REGION_AREAS.length && !isRegionPath(game, path, REGION_AREAS[index])) {
        index += 1;
    }
    return index < REGION_AREAS.length;
}

void voidPlaces(ref Script world) {
    world.defaultWorld();
    RegionSeeds seeds = regionSeeds(world);
    uint found = 0;
    uint named = 0;
    char[LINE_CAPACITY] buffer;
    const(char)[] wrong = "";
    foreach (index, seed; seeds) {
        if (seed.exists && !world.isFailed) {
            found += 1;
            world.mode(MovementMode.noclip);
            world.game.placeAt(walk.columnPosition(world, seed.value, 0.5f, 0.5f, REGION_STAND_CELLS), Length(0));
            world.wait(SETTLED_SECONDS);
            if (isRegionPath(world.game, world.game.areas.current, REGION_AREAS[index])) {
                named += 1;
            } else if (wrong.length == 0) {
                wrong = shown(world.game, world.game.areas.current, buffer[]);
            }
        }
    }
    world.claim(Topic.navigation, "In the void under Worlds' crust the area names the kind of place the body is in after the void's layer: set down at the seed of the nearest place of each of the six kinds under spawn, the area is wild ground, the layer, then that kind's place and no other.", found == REGION_AREAS.length && named == found, Measure.of("kinds found within the vertices searched", found), Measure.of("named as their kind", named), Measure.of("first named otherwise", wrong));
}

enum uint BORDER_STEPS = 16;
enum float BORDER_OFF_CELLS = 1.5f;
enum float BORDER_ALONG_CELLS = 0.5f;
enum double BORDER_STEP_SECONDS = 0.4;

struct Border {
    SiteFrame axis;
    AreaId near;
    AreaId far;
}

Maybe!Border borderNear(ref Script world) {
    Graph* graph = &world.game.world.graph;
    Maybe!Border found;
    Maybe!SiteFrame first = seedUnderSpawn(*graph);
    if (first.exists) {
        Array!Sample samples;
        sampleVoid(*graph, first.value, MOST_PLACE_SAMPLES, samples);
        RegionRule rule = RegionRule.make(&world.content.places.lattice);
        size_t index = 0;
        while (!found.exists && index < samples.length) {
            Sample sample = samples.ptr[index];
            Regioned region = rule.regionOf(*graph, sample.at, sample.vertex);
            foreach (axis; axesAt(*graph, sample.at)) {
                SiteFrame beside = nextVertex(*graph, axis);
                Regioned other = rule.regionOf(*graph, beside, graph.view.ensureSiteHash(beside, SitePart.vertex));
                if (!found.exists && region.area.exists && other.area.exists && other.kind != region.kind && belowCrust(*graph, beside) > VOID_MARGIN_EDGES && isInSection(*graph, beside, VoidSection.broken)) {
                    found = Maybe!Border.of(Border(axis, areaOf(world.game, region.area).value, areaOf(world.game, other.area).value));
                }
            }
            index += 1;
        }
        rule.release();
        samples.release();
    }
    return found;
}

void voidBorder(ref Script world) {
    world.defaultWorld();
    Maybe!Border border = borderNear(world);
    world.check(border.exists, "no two vertices of the open void under spawn lie in places of different kinds an edge apart");
    if (!world.isFailed) {
        float half = edgeCells(world.game.world.graph.layout.dimension) / 2.0f;
        Watched watched;
        world.mode(MovementMode.noclip);
        world.game.placeAt(walk.columnPosition(world, border.value.axis, 0.5f, 0.5f, half - BORDER_OFF_CELLS), Length(0));
        world.wait(SETTLED_SECONDS);
        AreaPath before = world.game.areas.current;
        watch(world, watched);
        foreach (step; 0 .. BORDER_STEPS) {
            float side = -BORDER_OFF_CELLS;
            if (step % 2 == 0) {
                side = BORDER_OFF_CELLS;
            }
            world.game.placeAt(walk.columnPosition(world, border.value.axis, 0.5f + step * BORDER_ALONG_CELLS, 0.5f, half + side), Length(0));
            world.wait(BORDER_STEP_SECONDS);
        }
        uint wobbled = watched.changes;
        size_t wobbleToasts = watched.toasts.length;
        world.game.placeAt(walk.columnPosition(world, border.value.axis, 0.5f, 0.5f, half + BORDER_OFF_CELLS), Length(0));
        world.wait(SETTLED_SECONDS);
        world.onStep(StepHook.init);
        char[LINE_CAPACITY] buffer;
        char[LINE_CAPACITY] after;
        bool held = before.leaf() == Maybe!AreaId.of(border.value.near) && wobbled == 0 && wobbleToasts == 0;
        bool crossed = world.game.areas.current.leaf() == Maybe!AreaId.of(border.value.far) && watched.changes == 1 && watched.toasts.length == 1;
        world.claim(Topic.navigation, "Going along the border between two places of the void, stepping from one side to the other every 0.4 seconds for six seconds, the area stays the place the body came from with no toast; once the body stays across, the area changes once to the other place with one toast.", held && crossed, Measure.of("before", shown(world.game, before, buffer[])), Measure.of("area changes along the border", wobbled), Measure.of("toasts along the border", wobbleToasts), Measure.of("after crossing", shown(world.game, world.game.areas.current, after[])), Measure.of("area changes in all", watched.changes));
        watched.release();
    }
}
