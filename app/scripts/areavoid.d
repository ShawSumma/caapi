module app.scripts.areavoid;

import app.script : Script, StepHook;
import app.scripts.areapaths : SETTLED_SECONDS, WILD_AREA, Watched, areaOf, shown, watch;
import app.scripts.claims : Measure, Topic, claim;
import walk = app.scripts.walk;
import app.voidregions : MOST_PLACE_SAMPLES, RegionRule, Regioned, kindNameOf;
import app.voidsites : Sample, VOID_MARGIN_EDGES, VoidSection = Section, axesAt, belowCrust, isInSection, nextVertex, sampleVoid, seedUnderSpawn;
import base.array : Array;
import base.maybe : Maybe;
import base.units : Length;
import common.character.controller : MovementMode;
import common.content.load : Loaded;
import common.graph : Graph;
import common.worldgen.structure : SiteFrame, edgeCells, ensureSiteHash;
import contract.site : SitePart;
import plugins.game.areas : AreaId, AreaPath;
import plugins.game.game : Game;
import plugins.game.hud : LINE_CAPACITY;

immutable string[3] VOID_AREAS = ["worlds:upper-area", "worlds:middle-area", "worlds:deep-area"];
immutable string[6] REGION_KINDS = ["lattice:works", "lattice:gardens", "lattice:grove", "lattice:islands", "lattice:rocks", "lattice:open"];
immutable string[6] REGION_AREAS = ["lattice:works-area", "lattice:gardens-area", "lattice:grove-area", "lattice:islands-area", "lattice:rocks-area", "lattice:open-area"];
enum float REGION_STAND_CELLS = 2.5f;

alias RegionSeeds = Maybe!SiteFrame[REGION_KINDS.length];

RegionSeeds regionSeeds(ref Graph graph, Loaded* loaded) {
    RegionSeeds found;
    Maybe!SiteFrame first = seedUnderSpawn(graph);
    if (first.exists) {
        Array!Sample samples;
        sampleVoid(graph, first.value, MOST_PLACE_SAMPLES, samples);
        RegionRule rule = RegionRule.make(loaded);
        foreach (ref sample; samples.slice()) {
            Regioned region = rule.regionOf(graph, sample.at, sample.vertex);
            if (region.distance == 0 && region.kind < rule.weights.kinds.count) {
                const(char)[] name = kindNameOf(&rule.api, region.kind, rule.weights.kinds.count);
                foreach (index, kind; REGION_KINDS) {
                    if (name == kind && !found[index].exists) {
                        found[index] = Maybe!SiteFrame.of(sample.up);
                    }
                }
            }
        }
        rule.release();
        samples.release();
    }
    return found;
}

bool isVoidLayer(ref const Game game, AreaId area) {
    size_t index = 0;
    while (index < VOID_AREAS.length && areaOf(game, VOID_AREAS[index]).value != area) {
        index += 1;
    }
    return index < VOID_AREAS.length;
}

bool isRegionPath(ref const Game game, ref const AreaPath path, string area) {
    return path.count == 3 && path.areas[0] == areaOf(game, WILD_AREA).value && isVoidLayer(game, path.areas[1]) && path.areas[2] == areaOf(game, area).value;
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
    Graph* graph = &world.game.world.graph;
    RegionSeeds seeds = regionSeeds(*graph, world.game.loaded);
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
    world.claim(Topic.navigation, "In the void under Worlds' crust the area names the kind of place the body is in after the void's layer: set down at the seed of the nearest place of each of the six kinds under spawn, the area is wild ground, the layer, then that kind's place and no other.", found == REGION_KINDS.length && named == found, Measure.of("kinds found within the vertices searched", found), Measure.of("named as their kind", named), Measure.of("first named otherwise", wrong));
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

AreaId areaOfKind(ref const Game game, const(char)[] name) {
    size_t index = 0;
    while (REGION_KINDS[index] != name) {
        index += 1;
    }
    return areaOf(game, REGION_AREAS[index]).value;
}

Maybe!Border borderNear(ref Script world) {
    Graph* graph = &world.game.world.graph;
    Maybe!Border found;
    Maybe!SiteFrame first = seedUnderSpawn(*graph);
    if (first.exists) {
        Array!Sample samples;
        sampleVoid(*graph, first.value, MOST_PLACE_SAMPLES, samples);
        RegionRule rule = RegionRule.make(world.game.loaded);
        size_t index = 0;
        while (!found.exists && index < samples.length) {
            Sample sample = samples.ptr[index];
            Regioned region = rule.regionOf(*graph, sample.at, sample.vertex);
            foreach (axis; axesAt(*graph, sample.at)) {
                SiteFrame beside = nextVertex(*graph, axis);
                Regioned other = rule.regionOf(*graph, beside, graph.view.ensureSiteHash(beside, SitePart.vertex));
                if (!found.exists && region.kind < rule.weights.kinds.count && other.kind < rule.weights.kinds.count && other.kind != region.kind && belowCrust(*graph, beside) > VOID_MARGIN_EDGES && isInSection(*graph, beside, VoidSection.broken)) {
                    found = Maybe!Border.of(Border(axis, areaOfKind(world.game, kindNameOf(&rule.api, region.kind, rule.weights.kinds.count)), areaOfKind(world.game, kindNameOf(&rule.api, other.kind, rule.weights.kinds.count))));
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
