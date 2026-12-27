module app.scripts.moon;

import core.stdc.math : cos, fabs, fabsf, roundf, sin;
import app.script : Script, degrees, materialNamed, named, recipeNamed, synthesisNamed;
import app.scripts.claims : Measure, Topic, claim, link;
import app.scripts.tests : AHEAD_DEGREES, MINING_SLACK_SECONDS, SHIP_HEAVY, SHIP_LIGHT, STATION_SLOT, ShipFoot, middleArmBeyond, otherTrunkUp, secondsOf, solidCellsAt, trunkUpFrom;
import walk = app.scripts.walk;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : PI, higherOf, lowerOf;
import base.units : Length;
import base.vector3 : Vec3, cross, magnitude, plus, rejectAlong, scaled;
import common.character.controller : MovementMode, perpendicularTo;
import common.graph : Graph;
import common.material : has, isSeeThrough;
import common.node : cellIndex;
import common.position : Position;
import common.raycast.graph : GraphCastHit;
import common.worldgen.climatehere : ensureHorosphereHeight, ensurePlaneHeight;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.horospheres : HorosphereId, ROOT, edgeOf;
import common.worldgen.palette : Palette, dressNamed;
import common.worldgen.structure : SiteFrame, edgeCells;
import contract.material : Material;
import geometry.lorentz : Shift = Motion;
import plugins.crafting.crafting : IdSet;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.crafting.items : Item, ItemKind;
import plugins.game.air : Air, VAPOR_REACH_BLOCKS, airAround, airAt, ventedAt;
import plugins.game.around : BlockSpot, spotAt;
import plugins.game.beacons : sightingOfPosition;
import plugins.game.bindings : Rules;
import plugins.game.crafts : craft;
import plugins.game.keys : Key;
import plugins.game.ui : Click, Screen;
import plugins.pharmacology.bench : mutationOddsAt;
import plugins.pharmacology.compounds : chooseCompound, compoundIndexOf, keepCompound, synthesize;
import plugins.pharmacology.doses : dosesHeld;
import plugins.pharmacology.harvest : livingReadingAt, wildGenesAt;
import plugins.pharmacology.living : GROWN_SECONDS;
import plugins.pharmacology.molecule : Molecule;
import plugins.pharmacology.panels : acting;
import plugins.pharmacology.state : LivingReading, Ripeness, chosenCompound, compounds, organism, pharmacy;
import plugins.pharmacology.synthesis : Reaction, Synthesis, synthesisBy, synthesized;
import plugins.pharmacology.wild : differingGenes;

enum float MOON_OVER = 0.1f;
enum float MOON_START_ASIDE = 10;
enum int MOON_LEVELLING = 40;

struct MoonWalker {
    HorosphereId moon;
    Position at;
    Vec3!float heading;
}

void stride(ref Script world, ref MoonWalker walker, Vec3!float way) {
    Graph* graph = &world.game.world.graph;
    walker.at = (*graph).ensureNormalized(Position(walker.at.node, (walker.at.local * Shift!float.shift(way)).orthonormalized()));
}

void level(ref Script world, ref MoonWalker walker) {
    Graph* graph = &world.game.world.graph;
    Vec3!float up = (*graph).ensureGravityAt(walker.at).up;
    float over = graph.view.ensureHorosphereHeight(walker.moon, walker.at);
    stride(world, walker, up.scaled(MOON_OVER - over));
    Vec3!float level = walker.heading.rejectAlong((*graph).ensureGravityAt(walker.at).up);
    walker.heading = level.scaled(1 / level.magnitude);
}

MoonWalker ontoMoon(ref Script world, uint kind, ShipFoot foot = ShipFoot.scene) {
    final switch (foot) {
        case ShipFoot.scene:
            world.structure("ship");
            break;
        case ShipFoot.found:
            world.defaultWorld();
            break;
    }
    return ontoMoonUnder(world, otherTrunkUp(world, foot, kind));
}

MoonWalker ontoMoonUnder(ref Script world, SiteFrame up) {
    Graph* graph = &world.game.world.graph;
    MoonWalker walker;
    walker.at = walk.columnPosition(world, up, MOON_START_ASIDE, MOON_START_ASIDE, 0);
    (*graph).ensureGravityAt(walker.at);
    foreach (near; graph.horospheres.horospheresAt(graph.slotOf(walker.at.node).value)) {
        if (graph.horospheres.isDropped(near.horosphere)) {
            walker.moon = near.horosphere;
        }
    }
    world.check(walker.moon != ROOT, "no ground at the foot of the light cabin's trunk");
    if (!world.isFailed) {
        walker.heading = perpendicularTo((*graph).ensureGravityAt(walker.at).up);
        foreach (_; 0 .. MOON_LEVELLING) {
            level(world, walker);
        }
    }
    return walker;
}

void walkMoon(ref Script world, ref MoonWalker walker, double distance, uint strides) {
    float length = cast(float)(distance / strides);
    foreach (_; 0 .. strides) {
        stride(world, walker, walker.heading.scaled(length));
        level(world, walker);
    }
}

enum uint MOON_SOUNDINGS = 24;
enum double MOON_CLEAR_OF_TRUNK = 1.5;
enum uint MOON_CLEAR_STRIDES = 96;
enum double MOON_SOUNDING_APART = 0.5;
enum uint MOON_SOUNDING_STRIDES = 32;
enum float MOON_SOUNDING_HIGH = 6;
enum float MOON_SOUNDING_LOW = -6;
enum float MOON_SOUNDING_REACH = 0.3f;

struct Soundings {
    uint tops;
    uint own;
    uint living;
    Maybe!Material stray;
}

Maybe!Material topUnder(ref Script world, ref MoonWalker walker) {
    Graph* graph = &world.game.world.graph;
    Vec3!float up = (*graph).ensureGravityAt(walker.at).up;
    float over = graph.view.ensureHorosphereHeight(walker.moon, walker.at);
    float block = world.game.blockLength().value;
    float height = MOON_SOUNDING_HIGH * block;
    while (height < over && isHeldOver(world, walker, up, height - over, block)) {
        height += block / 2;
    }
    Maybe!Material top;
    while (!top.exists && height > MOON_SOUNDING_LOW * block) {
        Maybe!Material held = heldOver(world, walker, up, height - over, block);
        if (held.exists && held.value != Material.none) {
            top = held;
        }
        height -= block / 2;
    }
    return top;
}

Maybe!Material heldOver(ref Script world, ref MoonWalker walker, Vec3!float up, float rise, float block) {
    Graph* graph = &world.game.world.graph;
    Position at = (*graph).ensureNormalized(Position(walker.at.node, (walker.at.local * Shift!float.shift(up.scaled(rise))).orthonormalized()));
    world.game.generateWithin(at, Length(MOON_SOUNDING_REACH * block));
    return walk.generatedAt(world, at);
}

bool isHeldOver(ref Script world, ref MoonWalker walker, Vec3!float up, float rise, float block) {
    Maybe!Material held = heldOver(world, walker, up, rise, block);
    return held.exists && held.value != Material.none;
}

Soundings soundMoon(ref Script world, uint kind, const(Material)[] its) {
    Soundings found;
    MoonWalker walker = ontoMoon(world, kind);
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        foreach (_; 0 .. MOON_SOUNDINGS) {
            walkMoon(world, walker, MOON_SOUNDING_APART, MOON_SOUNDING_STRIDES);
            Maybe!Material top = topUnder(world, walker);
            if (top.exists) {
                found.tops += 1;
                size_t index = 0;
                while (index < its.length && its[index] != top.value) {
                    index += 1;
                }
                if (index < its.length) {
                    found.own += 1;
                } else {
                    found.stray = top;
                }
                if (walk.isOneOf(world, top, MOON_NEVER_ON_TOP[])) {
                    found.living += 1;
                }
            }
        }
    }
    return found;
}

immutable string[4] MOON_NEVER_ON_TOP = ["base:grass", "base:lush-grass", "base:dry-grass", "base:coarse-grass"];

void moonGround(ref Script world) {
    Material[27] ochre = [world.game.materialNamed("ship:haze"), world.game.materialNamed("ship:turf"), world.game.materialNamed("ship:dry-turf"), world.game.materialNamed("base:clay"), world.game.materialNamed("base:ferric-sand"), world.game.materialNamed("base:sand"), world.game.materialNamed("base:ferric-sandstone"), world.game.materialNamed("base:water"), world.game.materialNamed("base:oak-log"), world.game.materialNamed("base:oak-leaves"), world.game.materialNamed("base:birch-log"), world.game.materialNamed("base:birch-leaves"), world.game.materialNamed("ship:fern-stalk"), world.game.materialNamed("base:fern"), world.game.materialNamed("base:mushroom-stem"), world.game.materialNamed("base:mushroom-cap"), world.game.materialNamed("base:flower-stem"), world.game.materialNamed("base:petals"), world.game.materialNamed("base:flower"), world.game.materialNamed("base:moss"), world.game.materialNamed("base:thornbush"), world.game.materialNamed("ship:cloud"), world.game.materialNamed("ship:oxygen-aurora"), world.game.materialNamed("base:dolomite"), world.game.materialNamed("base:glass"), world.game.materialNamed("base:light-panel"), world.game.materialNamed("ship:roof-chest")];
    Material[32] monu = [world.game.materialNamed("ship:mixed-aurora"), world.game.materialNamed("ship:faint-oxygen-aurora"), world.game.materialNamed("ship:dusk-aurora"),world.game.materialNamed("ship:thin-oxygen-aurora"), world.game.materialNamed("ship:nitrogen-ion-aurora"), world.game.materialNamed("ship:nitrogen-aurora"), world.game.materialNamed("base:dusty-regolith"), world.game.materialNamed("base:glass"), world.game.materialNamed("base:water"), world.game.materialNamed("base:dirt"), world.game.materialNamed("base:fern"), world.game.materialNamed("base:flower"), world.game.materialNamed("base:moss"), world.game.materialNamed("base:thornbush"), world.game.materialNamed("base:dyed-carpet"), world.game.materialNamed("base:wood-planks"), world.game.materialNamed("ship:town-chest"),world.game.materialNamed("base:steel"), world.game.materialNamed("base:concrete"), world.game.materialNamed("base:light-panel"), world.game.materialNamed("base:sandstone"), world.game.materialNamed("base:granite"), world.game.materialNamed("base:gabbro"), world.game.materialNamed("base:andesite"), world.game.materialNamed("base:basalt"), world.game.materialNamed("base:slate"), world.game.materialNamed("base:gravel"), world.game.materialNamed("base:ferric-sand"), world.game.materialNamed("ship:mesa-sand"), world.game.materialNamed("ship:meteoric-iron"), world.game.materialNamed("ship:peroxide"), world.game.materialNamed("ship:oxygen-aurora")];
    Soundings light = soundMoon(world, SHIP_LIGHT, ochre[]);
    Soundings heavy = soundMoon(world, SHIP_HEAVY, monu[]);
    bool bare = light.tops > 0 && heavy.tops > 0 && light.own == light.tops && heavy.own == heavy.tops && light.living == 0 && heavy.living == 0;
    world.claim(Topic.structures, "Each moon has ground of its own: on top, wherever it was sounded, an Ochre has turf, clay, sand or sandstone, water, its plants and great plants, its haze, its clouds or the stuff of its towers, and a Monu, but for the stone of the trunk's foot, its paths and what its towns are made of, andesite, basalt, slate, gravel, rusty sand, dark sand, meteoric iron or peroxide, with aurora over either and none of the starting ground's grass on them.", bare, Measure.of("places sounded on the Ochre", light.tops), Measure.of("with its own ground on top", light.own), Measure.of("places sounded on the Monu", heavy.tops), Measure.of("with its own ground on top there", heavy.own), Measure.of("a top of neither", walk.nameOf(world, heavy.stray)));
}

immutable float[3] CLOUD_SEARCH_HEIGHTS = [1.3f, 2, 2.8f];
enum uint CLOUD_SEARCH_RINGS = 6;
enum float CLOUD_DROP = 0.45f;
enum double CLOUD_LANDING_SECONDS = 3;
enum float CLOUD_STANDING_SLACK = 0.12f;

void moonClouds(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_LIGHT);
    Maybe!Position cloud;
    float found = 0;
    float rested = 0;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        foreach (probe; CLOUD_SEARCH_HEIGHTS) {
            if (!cloud.exists) {
                cloud = nearestAtHeight(world, walker, probe, "ship:cloud", CLOUD_SEARCH_RINGS);
            }
        }
    }
    if (cloud.exists) {
        Graph* graph = &world.game.world.graph;
        found = graph.view.ensurePlaneHeight(walker.moon, cloud.value);
        world.game.rules = Rules.survival;
        world.game.mode = MovementMode.walk;
        world.game.placeAt(cloud.value, Length(CLOUD_DROP));
        world.wait(CLOUD_LANDING_SECONDS);
        rested = graph.view.ensurePlaneHeight(walker.moon, world.game.characterState.position);
    }
    world.claim(Topic.structures, "An Ochre's clouds are ground: a body let go just over one, far above the moon, comes to rest on it and does not fall through.", cloud.exists && rested > found - CLOUD_STANDING_SLACK && rested < found + CLOUD_DROP + CLOUD_STANDING_SLACK, Measure.of("hops searched", CLOUD_SEARCH_RINGS), Measure.of("cloud found this far over the moon", found), Measure.of("body rested this far over it", rested));
}

enum float TREE_SEARCH_EDGES = 0.75f;
enum uint TREE_SEARCH_RINGS = 6;
enum float LEAST_TREE_CELLS = 9;

void moonTrees(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_LIGHT);
    Maybe!Position wood;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        wood = nearestAtHeight(world, walker, TREE_SEARCH_EDGES, "base:oak-leaves", TREE_SEARCH_RINGS);
    }
    float cells = 0;
    if (wood.exists) {
        Graph* graph = &world.game.world.graph;
        cells = graph.view.ensureHorosphereHeight(walker.moon, wood.value) * edgeCells(graph.layout.dimension) / graph.view.edgeOf();
    }
    world.claim(Topic.structures, "An Ochre grows great trees: searched from three quarters of an edge up, an oak's leaves are found more than nine cells over the ground under them, higher than the crown of any oak of the starting ground.", wood.exists && cells > LEAST_TREE_CELLS, Measure.of("hops searched", TREE_SEARCH_RINGS), Measure.of("oak leaves found", wood.exists), Measure.of("cells over their ground", cells));
}

immutable float[3] OCHRE_MUTATION_EDGES = [0.2f, 1.5f, 3];

void plantOchreHeights(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_LIGHT);
    float[3] odds = 0;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        world.game.rules = Rules.creative;
        world.game.mode = MovementMode.noclip;
        float edge = world.game.world.graph.view.edgeOf();
        foreach (index, height; OCHRE_MUTATION_EDGES) {
            float over = world.game.world.graph.view.ensurePlaneHeight(walker.moon, walker.at);
            world.game.placeAt(walker.at, Length(height * edge - over));
            odds[index] = world.game.mutationOddsAt(world.game.characterState.position).value;
        }
    }
    world.link(Topic.structures, Topic.plants, "On an Ochre the height sets how much crossing seeds mutates: little down in its dense air, more up its terraces, most on its heights.", odds[0] < odds[1] && odds[1] < odds[2], Measure.of("mutation near the ground", odds[0]), Measure.of("one and a half edges up", odds[1]), Measure.of("three edges up", odds[2]));
}

enum string OCHRE_PLANT = "base:fern";
enum double OCHRE_LANDING_SECONDS = 2;
enum double OCHRE_GROWTH_SLACK = 1;

void plantOchre(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_LIGHT);
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        world.game.placeAt(walker.at, Length(MOON_SEA_LIFT - world.game.world.graph.view.ensureHorosphereHeight(walker.moon, walker.at)));
        world.wait(OCHRE_LANDING_SECONDS);
        world.game.inventory.slots[0] = Stack(world.game.named(OCHRE_PLANT), 1);
        world.material(1);
        world.look(degrees(0), degrees(35));
        world.step();
        bool planted = world.placeBlock();
        world.step();
        Maybe!GraphCastHit hit = world.game.world.castCenterRay();
        world.check(planted && hit.exists && walk.isMaterial(world, world.targetMaterial(), OCHRE_PLANT), "could not plant on the Ochre");
        if (!world.isFailed) {
            uint cell = cast(uint) cellIndex(world.game.world.graph.layout.dimension, hit.value.voxelCoords.x, hit.value.voxelCoords.y, hit.value.voxelCoords.z);
            float pressure = airAround(world.game).pressure;
            double ripening = GROWN_SECONDS.value / pressure;
            world.wait(ripening - OCHRE_GROWTH_SLACK);
            Maybe!LivingReading early = livingReadingAt(world.game, hit.value.chunk, cell, world.game.materialNamed(OCHRE_PLANT));
            world.wait(2 * OCHRE_GROWTH_SLACK);
            Maybe!LivingReading late = livingReadingAt(world.game, hit.value.chunk, cell, world.game.materialNamed(OCHRE_PLANT));
            world.claim(Topic.structures, "A plant ripens as many times faster as the air it grows in is denser than plain air, so in Ochre's heavy air it is ripe well before it would be on the starting ground.", pressure > 1 && early.exists && early.value.growth == Ripeness.growing && late.exists && late.value.growth == Ripeness.ripe, Measure.of("air pressure where it grew", pressure), Measure.of("seconds to ripen there", ripening), Measure.of("seconds in plain air", GROWN_SECONDS.value));
        }
    }
}

enum float MONU_HOLLOW_EDGES = -1.5f;
enum uint MONU_CAVE_RINGS = 8;

void moonCaves(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY, ShipFoot.found);
    Maybe!Position lamp;
    Maybe!Position floor;
    Maybe!Position slush;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        world.game.rules = Rules.creative;
        world.game.mode = MovementMode.noclip;
        float edge = world.game.world.graph.view.edgeOf();
        float over = world.game.world.graph.view.ensurePlaneHeight(walker.moon, walker.at);
        world.game.placeAt(walker.at, Length(MONU_HOLLOW_EDGES * edge - over));
        Position under = world.game.characterState.position;
        lamp = walk.ensureNearest(world, under, world.game.materialNamed("base:light-panel"), MONU_CAVE_RINGS);
        floor = walk.ensureNearest(world, under, world.game.materialNamed("base:gravel"), MONU_CAVE_RINGS);
        slush = walk.ensureNearest(world, under, world.game.materialNamed("base:ice-slush"), MONU_CAVE_RINGS);
    }
    world.claim(Topic.structures, "A Monu has caves of its own: searched from under its ground, they hold their lamps and the gravel floors of Monu's hollows, and none of the ice slush the starting ground's upper caves lay.", lamp.exists && floor.exists && !slush.exists, Measure.of("hops searched", MONU_CAVE_RINGS), Measure.of("a cave lamp found", lamp.exists), Measure.of("gravel floor found", floor.exists), Measure.of("ice slush found", slush.exists));
}

enum string MONU_METAL = "ship:meteoric-iron";
enum uint MONU_METAL_RINGS = 6;
enum string MONU_STEEL = "ship:forge-meteoric-steel";

void moonMetal(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    Maybe!Position ore;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        ore = walk.ensureNearest(world, walker.at, world.game.materialNamed(MONU_METAL), MONU_METAL_RINGS);
    }
    world.claim(Topic.structures, "A Monu is a metal world: under its basalt lies meteoric iron, which no ground of the starting world lays.", ore.exists, Measure.of("hops searched", MONU_METAL_RINGS), Measure.of("meteoric iron found", ore.exists));
    world.game.inventory = Inventory.init;
    world.game.rules = Rules.creative;
    world.game.store(Stack(world.game.named(MONU_METAL), 3));
    bool queued = world.game.craft(world.game.recipeNamed(MONU_STEEL));
    world.wait(secondsOf(world, MONU_STEEL) + MINING_SLACK_SECONDS);
    uint steel = world.game.inventory.countOf(world.game.named("base:steel"));
    world.link(Topic.structures, Topic.crafting, "Three meteoric iron beat into a steel at an anvil, with no charcoal.", queued && steel == 1 && world.game.inventory.countOf(world.game.named(MONU_METAL)) == 0, Measure.of("steel made", steel));
}

enum string MOON_SEA = "ship:peroxide";
enum uint MOON_SEA_RINGS = 6;
enum float MOON_SEA_LIFT = 0.15f;
enum double MOON_SEA_LANDING_SECONDS = 2;
enum string MAKE_OXIDIZER = "pharmacology:make-oxidizer";
enum string MAKE_CLEAVER = "pharmacology:make-cleaver";
enum string LAB_OXIDIZE = "pharmacology:oxidize";

enum uint STEP_DROPS = 81;
enum uint STEP_HOLES = 3;
enum uint STEP_RAISES = 12;
enum float STEP_RAISE = 0.3f;
enum double STEP_STRIDE = 2.4;
enum uint STEP_STRIDES = 4;
enum float STEP_DROP_HEIGHT = 0.4f;
enum double STEP_FALL_SECONDS = 2;
enum float STEP_LEVEL_SLACK = 0.25f;
enum double STEP_STILL_SECONDS = 0.5;
enum float STEP_STILL = 0.005f;
enum float STEP_MESA = 1;

bool isMonuLevel(ref const Script world, float relief) {
    const(Palette)* palette = &world.game.loaded.palette;
    float terrace = palette.dresses.ptr[(*palette).dressNamed("ship:monu-ground").value].terrace;
    float levels = relief / terrace;
    return fabsf(levels - roundf(levels)) < STEP_LEVEL_SLACK;
}

void moonSteps(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    uint held = 0;
    uint level = 0;
    float lowest = float.infinity;
    float highest = -float.infinity;
    uint high = 0;
    float fallen = 0;
    if (!world.isFailed) {
        foreach (drop; 0 .. STEP_DROPS) {
            walkMoon(world, walker, STEP_STRIDE, STEP_STRIDES);
            float lift = STEP_DROP_HEIGHT - world.game.world.graph.view.ensureHorosphereHeight(walker.moon, walker.at);
            world.game.placeAt(walker.at, Length(lift));
            uint raised = 0;
            while (raised < STEP_RAISES && solidCellsAt(world, world.game.characterState.position) > 0) {
                raised += 1;
                world.game.placeAt(walker.at, Length(lift + raised * STEP_RAISE));
            }
            world.wait(STEP_FALL_SECONDS);
            float settled = world.game.world.graph.view.ensurePlaneHeight(walker.moon, world.game.characterState.position);
            world.wait(STEP_STILL_SECONDS);
            float after = world.game.world.graph.view.ensurePlaneHeight(walker.moon, world.game.characterState.position);
            float ground = after - walk.STANDING_ALTITUDE;
            fallen = higherOf(fallen, settled - after);
            lowest = lowerOf(lowest, ground);
            highest = higherOf(highest, ground);
            if (fabsf(settled - after) < STEP_STILL) {
                held += 1;
            }
            if (isMonuLevel(world, ground)) {
                level += 1;
            }
            if (ground > STEP_MESA) {
                high += 1;
            }
        }
    }
    world.claim(Topic.structures, "A Monu's ground is stepped and holds a body: dropped over places a long walk apart, a body comes to rest at all but the few that lie over an open shaft, at most places on one of its levels, a whole number of five-block terraces over the plane, and at some on mesas more than a unit high.", held + STEP_HOLES >= STEP_DROPS && level * 2 > STEP_DROPS && high > 0, Measure.of("places", STEP_DROPS), Measure.of("where the body came to rest", held), Measure.of("on a level", level), Measure.of("on a mesa", high), Measure.of("lowest ground", lowest), Measure.of("highest ground", highest), Measure.of("most fallen in the last half second", fallen));
}

enum float TOWN_SEARCH_EDGES = 0.1f;
enum uint TOWN_SEARCH_RINGS = 8;
enum float MOST_TOWN_CELLS = 14;

void moonTowns(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    Maybe!Position wall;
    Maybe!Position roof;
    float wallCells = 0;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        wall = nearestAtHeight(world, walker, TOWN_SEARCH_EDGES, "base:steel", TOWN_SEARCH_RINGS);
    }
    if (wall.exists) {
        Graph* graph = &world.game.world.graph;
        wallCells = graph.view.ensureHorosphereHeight(walker.moon, wall.value) * edgeCells(graph.layout.dimension) / graph.view.edgeOf();
        roof = walk.ensureNearest(world, wall.value, world.game.materialNamed("base:concrete"), 1);
    }
    world.claim(Topic.structures, "Towns of short metal houses stand on a Monu's valley floors: walked out from the Mast, a steel wall is found standing low on the floor, no more than three stories up, with a concrete roof beside it.", wall.exists && roof.exists && wallCells < MOST_TOWN_CELLS, Measure.of("hops searched", TOWN_SEARCH_RINGS), Measure.of("steel found", wall.exists), Measure.of("cells over its ground", wallCells), Measure.of("roof by it", roof.exists));
    Maybe!Position basin;
    uint open = 0;
    if (wall.exists) {
        basin = walk.ensureNearest(world, wall.value, world.game.materialNamed("base:water"), TOWN_BASIN_RINGS);
    }
    if (basin.exists) {
        open = openBlocksOver(world, basin.value, TOWN_OPEN_BLOCKS);
    }
    world.claim(Topic.structures, "A Monu town has courts and squares open to the sky: near its houses a basin of water lies in the floor, a courtyard's or a square's well, with nothing over it for a story and more.", basin.exists && open == TOWN_OPEN_BLOCKS, Measure.of("hops searched", TOWN_BASIN_RINGS), Measure.of("water found", basin.exists), Measure.of("open blocks over it", open), Measure.of("of", TOWN_OPEN_BLOCKS));
}

enum float TOWN_DROP_BLOCKS = 2.5f;
enum uint TOWN_HEADINGS = 8;
enum double TOWN_WALK_SECONDS = 5;
enum float TOWN_STREET_BLOCKS = 12;
enum float TOWN_LEVEL_BLOCKS = 1.5f;

void moonTownWalk(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    Maybe!Position basin;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        Maybe!Position wall = nearestAtHeight(world, walker, TOWN_SEARCH_EDGES, "base:steel", TOWN_SEARCH_RINGS);
        if (wall.exists) {
            basin = walk.ensureNearest(world, wall.value, world.game.materialNamed("base:water"), TOWN_BASIN_RINGS);
        }
    }
    world.check(basin.exists, "no basin of a Monu town found");
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        float block = world.game.blockLength().value;
        Position start = liftedOver(world, basin.value, TOWN_DROP_BLOCKS);
        uint streets = 0;
        float farthest = 0;
        world.game.rules = Rules.survival;
        foreach (heading; 0 .. TOWN_HEADINGS) {
            world.game.placeAt(start, Length(0));
            world.mode(MovementMode.walk);
            world.wait(walk.LANDING_SECONDS);
            float level = graph.view.ensurePlaneHeight(walker.moon, world.game.characterState.position);
            world.look(degrees(360.0 * heading / TOWN_HEADINGS), degrees(0));
            world.press(TOWN_WALK_SECONDS, Key.forward);
            world.look(degrees(-360.0 * heading / TOWN_HEADINGS), degrees(0));
            float gone = world.game.sightingOfPosition(start).distance.value / block;
            float rose = fabs(graph.view.ensurePlaneHeight(walker.moon, world.game.characterState.position) - level) / block;
            farthest = higherOf(farthest, gone);
            if (gone > TOWN_STREET_BLOCKS && rose < TOWN_LEVEL_BLOCKS && world.isOnGround()) {
                streets += 1;
            }
        }
        world.claim(Topic.structures, "A Monu town is walked on foot: from the basin of a court or square a body in survival walks out along the ground between the houses, more than twelve blocks in at least two directions, without climbing off the town's floor.", streets >= 2, Measure.of("directions tried", TOWN_HEADINGS), Measure.of("that led out along the floor", streets), Measure.of("farthest walked, in blocks", farthest));
    }
}

enum uint TOWN_BASIN_RINGS = 2;
enum uint TOWN_OPEN_BLOCKS = 6;

Maybe!Material generatedAlong(ref Script world, Position from, float shift) {
    Graph* graph = &world.game.world.graph;
    Vec3!float up = (*graph).ensureGravityAt(from).up;
    float block = world.game.blockLength().value;
    Position at = (*graph).ensureNormalized(Position(from.node, (from.local * Shift!float.shift(up.scaled(shift))).orthonormalized()));
    world.game.generateWithin(at, Length(MOON_SOUNDING_REACH * block));
    return walk.generatedAt(world, at);
}

uint openBlocksOver(ref Script world, Position from, uint blocks) {
    float block = world.game.blockLength().value;
    uint open = 0;
    foreach (step; 1 .. blocks + 1) {
        if (walk.isMaterial(world, generatedAlong(world, from, step * block), "engine:air")) {
            open += 1;
        }
    }
    return open;
}

enum float TEMPLE_SEARCH_CELLS = 40;
enum uint TEMPLE_ROOF_BLOCKS = 12;
enum uint TEMPLE_SEARCH_RINGS = 8;
enum uint TEMPLE_SEARCH_PLACES = 16;
enum double TEMPLE_SEARCH_APART = 2;

void moonTemple(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_LIGHT);
    Maybe!Position marble;
    float over = 0;
    bool veiled = false;
    uint places = 0;
    Maybe!Position flame;
    bool roofed = false;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        float edges = TEMPLE_SEARCH_CELLS / edgeCells(world.game.world.graph.layout.dimension);
        while (!marble.exists && places < TEMPLE_SEARCH_PLACES) {
            walkMoon(world, walker, TEMPLE_SEARCH_APART, MOON_SOUNDING_STRIDES);
            marble = nearestAtHeight(world, walker, edges, "base:marble", TEMPLE_SEARCH_RINGS);
            places += 1;
        }
    }
    if (marble.exists) {
        Graph* graph = &world.game.world.graph;
        over = graph.view.ensurePlaneHeight(walker.moon, marble.value);
        float block = world.game.blockLength().value;
        float down = block;
        while (!veiled && down < over) {
            veiled = walk.isMaterial(world, generatedAlong(world, marble.value, -down), "ship:cloud");
            down += block / 2;
        }
        flame = walk.ensureNearest(world, marble.value, world.game.materialNamed("base:sunlight"), 1);
    }
    if (flame.exists) {
        float block = world.game.blockLength().value;
        foreach (up; 1 .. TEMPLE_ROOF_BLOCKS + 1) {
            if (!roofed && walk.isMaterial(world, generatedAlong(world, flame.value, up * block), "base:marble")) {
                roofed = true;
            }
        }
    }
    world.claim(Topic.structures, "Inside a walled cloud high over an Ochre stands a marble temple that cannot be seen from the ground under it: searched for over the moon, its stone is found with a flame of sunlight by it under a roof of marble, and straight under it lies cloud.", marble.exists && veiled && flame.exists && roofed, Measure.of("flame found", flame.exists), Measure.of("roofed over", roofed), Measure.of("hops searched", TEMPLE_SEARCH_RINGS), Measure.of("places searched from, two units apart", places), Measure.of("marble found", marble.exists), Measure.of("this far over the moon's plane", over), Measure.of("cloud under it", veiled));
}

void moonSea(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    Material sea = world.game.materialNamed(MOON_SEA);
    Maybe!Position shore;
    if (!world.isFailed) {
        shore = walk.ensureNearest(world, walker.at, sea, MOON_SEA_RINGS);
    }
    world.check(shore.exists, "found no sea on the Monu within %u hops of its trunk", MOON_SEA_RINGS);
    if (!world.isFailed) {
        float over = world.game.world.graph.view.ensurePlaneHeight(walker.moon, shore.value);
        float level = world.game.loaded.palette.dresses.ptr[world.game.world.graph.horospheres.dressOf(walker.moon).value].seaLevel;
        bool pooled = world.game.world.graph.view.ensureHorosphereHeight(walker.moon, shore.value) < 0;
        if (pooled) {
            world.game.placeAt(shore.value, Length(MOON_SEA_LIFT));
        } else {
            world.game.placeAt(shore.value, Length(level + MOON_SEA_LIFT - over));
        }
        world.wait(MOON_SEA_LANDING_SECONDS);
        world.game.inventory = Inventory.init;
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        bool facing = walk.isMaterial(world, world.targetMaterial(), MOON_SEA);
        double breaking = world.game.breakTimeOf(sea).value;
        world.press(breaking + MINING_SLACK_SECONDS, Key.mine);
        uint held = world.game.inventory.countOf(world.game.named(MOON_SEA));
        world.link(Topic.structures, Topic.chemistry, "The peroxide of a Monu, in its sea and in the pools of its hollows, comes away by hand: a body that has no tools breaks a block of it and holds it.", facing && held == 1 && world.game.owned == IdSet.init, Measure.of("seconds to break it", breaking), Measure.of("blocks of it held", held), Measure.of("found in a hollow", pooled), Measure.of("found this far over the moon's plane", over), Measure.of("ended this far over it", world.game.world.graph.view.ensurePlaneHeight(walker.moon, world.game.characterState.position)));
    }
}

void moonOxidant(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.inventory = Inventory.init;
    world.game.inventory.slots[STATION_SLOT] = Stack(world.game.named("pharmacology:lab"), 1);
    world.material(STATION_SLOT + 1);
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.check(world.placeBlock() && walk.isMaterial(world, world.targetMaterial(), "pharmacology:lab"), "could not place the lab");
    world.interact();
    world.check(world.game.screen == Screen.station, "using the lab did not open it");
    world.game.closeScreen();
    Item sea = world.game.named(MOON_SEA);
    Item oxidizer = world.game.named("pharmacology:oxidizer");
    world.game.store(Stack(sea, 1));
    bool queued = world.game.craft(world.game.recipeNamed(MAKE_OXIDIZER));
    world.wait(secondsOf(world, MAKE_OXIDIZER) + MINING_SLACK_SECONDS);
    uint made = world.game.inventory.countOf(oxidizer);
    uint left = world.game.inventory.countOf(sea);
    Molecule starter = world.game.pharmacy.starter.doses.ptr[0].molecule;
    world.game.keepCompound(starter, 0, 1);
    world.game.apply(acting(&chooseCompound, 0), Click.primary);
    Synthesis oxidize = world.game.synthesisNamed(LAB_OXIDIZE);
    Molecule expected = world.game.pharmacy.syntheses.synthesized(starter, oxidize).value;
    bool reacting = world.game.synthesize(oxidize);
    world.wait(world.game.pharmacy.syntheses.rules.ptr[oxidize.id].time.value + MINING_SLACK_SECONDS);
    world.link(Topic.structures, Topic.chemistry, "At a lab, one block of Monu's sea makes three oxidizer, and one of those, in the lab's oxidize reaction, makes a dose of a compound into a dose of a different one.", queued && made == 3 && left == 0 && reacting && expected != starter && dosesHeld(world.game, expected) == 1 && world.game.inventory.countOf(oxidizer) == 2, Measure.of("oxidizer from one block", made), Measure.of("oxidizer after one reaction", world.game.inventory.countOf(oxidizer)), Measure.of("compound changed", expected != starter));
    world.game.store(Stack(sea, 1));
    world.game.store(Stack(world.game.named("game:iron-bar"), 1));
    bool cleaving = world.game.craft(world.game.recipeNamed(MAKE_CLEAVER));
    world.wait(secondsOf(world, MAKE_CLEAVER) + MINING_SLACK_SECONDS);
    uint cleavers = world.game.inventory.countOf(world.game.named("pharmacology:cleaver"));
    world.link(Topic.structures, Topic.crafting, "With an iron bar, one block of Monu's sea makes a cleaver at a lab.", cleaving && cleavers == 1 && world.game.inventory.countOf(sea) == 0, Measure.of("cleavers made", cleavers));
}

enum uint TOXIC_BREATHING_SECONDS = 60;
enum uint LEAST_IRRADIATED_GENES = 3;

Maybe!Molecule oxidizable(ref const Script world, Synthesis oxidize) {
    Maybe!Molecule found;
    foreach (ref given; world.game.pharmacy.starter.doses.slice()) {
        Maybe!Molecule product = world.game.pharmacy.syntheses.synthesized(given.molecule, oxidize);
        if (!found.exists && product.exists && product.value != given.molecule) {
            found = Maybe!Molecule.of(given.molecule);
        }
    }
    return found;
}

immutable string[5] TOXIC_COVERS = ["ship:sulfur-crust", "ship:salt-pan", "ship:vent-ash", "base:basalt", "base:lava"];

void moonToxic(ref Script world) {
    world.structure("ship");
    MoonWalker walker = ontoMoonUnder(world, trunkUpFrom(world, middleArmBeyond(world, ShipFoot.scene)));
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        world.game.placeAt(walker.at, Length(0));
        world.wait(walk.LANDING_SECONDS);
        Maybe!Material below = walk.lookBelow(world);
        Air air = airAround(world.game);
        float before = world.game.organism.harm.value;
        world.wait(TOXIC_BREATHING_SECONDS);
        float after = world.game.organism.harm.value;
        world.claim(Topic.structures, "Under a middle cabin's trunk hangs the toxic moon: its ground is sulfur crust, salt pan, ash, basalt and lava, and its air carries a vapor that settles in the body and harms it the longer it is breathed.", walk.isOneOf(world, below, TOXIC_COVERS[]) && air.vapor > 0 && after > before, Measure.of("standing on", walk.nameOf(world, below)), Measure.of("vapor breathed in a second", air.vapor), Measure.of("harm on landing", before), Measure.of("harm a minute later", after));
        Synthesis oxidize = Synthesis(cast(ubyte) world.game.pharmacy.syntheses.synthesisBy(Reaction.oxidize).value);
        Maybe!Molecule molecule = oxidizable(world, oxidize);
        world.game.inventory = Inventory.init;
        bool started = false;
        if (molecule.exists) {
            keepCompound(world.game, molecule.value, 0, 1);
            world.game.chosenCompound = compoundIndexOf(world.game, molecule.value);
            started = synthesize(world.game, oxidize);
        }
        world.link(Topic.structures, Topic.chemistry, "The toxic moon's air stands in for a lab's reagent: there a compound is oxidized with no oxidizer in hand.", world.game.pharmacy.syntheses.rules.ptr[oxidize.id].reagent.kind != ItemKind.nothing && air.catalysis >= 1 && started, Measure.of("catalysis of the air", air.catalysis), Measure.of("oxidation started without oxidizer", started));
        Maybe!BlockSpot here = spotAt(world.game, world.game.characterState.position);
        uint differing = 0;
        if (here.exists) {
            Material fern = world.game.materialNamed("base:fern");
            differing = differingGenes(wildGenesAt(world.game, here.value.chunk, here.value.cell, fern), wildGenesAt(world.game, here.value.chunk, here.value.cell + 1, fern));
        }
        world.link(Topic.structures, Topic.plants, "Under the toxic moon's sky wild genes do not hold: a plant that takes its genes from the place differs from one a cell away in at least three of its genes.", air.radiation > 0 && differing >= LEAST_IRRADIATED_GENES, Measure.of("radiation", air.radiation), Measure.of("genes differing between neighbors", differing));
    }
}

Maybe!Position nearestAtHeight(ref Script world, ref MoonWalker walker, float edges, string material, uint rings) {
    world.game.rules = Rules.creative;
    world.game.mode = MovementMode.noclip;
    float edge = world.game.world.graph.view.edgeOf();
    float over = world.game.world.graph.view.ensurePlaneHeight(walker.moon, walker.at);
    world.game.placeAt(walker.at, Length(edges * edge - over));
    return walk.ensureNearest(world, world.game.characterState.position, world.game.materialNamed(material), rings);
}

Position shiftedIn(ref Script world, Position from, Vec3!float shift) {
    return world.game.world.graph.ensureNormalized(Position(from.node, (from.local * Shift!float.shift(shift)).orthonormalized()));
}

Position liftedOver(ref Script world, Position from, float blocks) {
    return shiftedIn(world, from, world.game.world.graph.ensureGravityAt(from).up.scaled(blocks * world.game.blockLength().value));
}

enum int CUT_LOOK_BLOCKS = 24;
enum int CUT_DEEP_BLOCKS = 12;
enum int CUT_SHOULDER_BLOCKS = 8;
enum int CUT_SHOULDER_SUNK = 1;

int sunkAt(ref Script world, HorosphereId moon, Position at) {
    float block = world.game.blockLength().value;
    float over = world.game.world.graph.view.ensureHorosphereHeight(moon, at);
    int down = -1;
    int found = CUT_LOOK_BLOCKS;
    while (found == CUT_LOOK_BLOCKS && down < CUT_LOOK_BLOCKS) {
        Maybe!Material seen = generatedAlong(world, at, -over - down * block);
        if (seen.exists && seen.value != Material.none) {
            found = down;
        }
        down += 1;
    }
    return found;
}

enum float CUT_ALONG_BLOCKS = 4;
enum uint CUT_HEADINGS = 4;

Position awayOf(ref Script world, ref MoonWalker walker, double angle, float blocks) {
    Graph* graph = &world.game.world.graph;
    Vec3!float side = cross(walker.heading, (*graph).ensureGravityAt(walker.at).up);
    Vec3!float way = walker.heading.scaled(cast(float) cos(angle)).plus(side.scaled(cast(float) sin(angle)));
    return (*graph).ensureNormalized(Position(walker.at.node, (walker.at.local * Shift!float.shift(way.scaled(blocks * world.game.blockLength().value))).orthonormalized()));
}

bool isLongCut(ref Script world, ref MoonWalker walker) {
    bool long_ = false;
    if (sunkAt(world, walker.moon, walker.at) >= CUT_DEEP_BLOCKS) {
        foreach (heading; 0 .. CUT_HEADINGS) {
            double angle = PI * heading / CUT_HEADINGS;
            bool along = sunkAt(world, walker.moon, awayOf(world, walker, angle, CUT_ALONG_BLOCKS)) >= CUT_DEEP_BLOCKS && sunkAt(world, walker.moon, awayOf(world, walker, angle + PI, CUT_ALONG_BLOCKS)) >= CUT_DEEP_BLOCKS;
            bool flanked = sunkAt(world, walker.moon, awayOf(world, walker, angle + PI / 2, CUT_SHOULDER_BLOCKS)) <= CUT_SHOULDER_SUNK && sunkAt(world, walker.moon, awayOf(world, walker, angle - PI / 2, CUT_SHOULDER_BLOCKS)) <= CUT_SHOULDER_SUNK;
            if (along && flanked) {
                long_ = true;
            }
        }
    }
    return long_;
}

enum uint RAVINE_SOUNDINGS = 600;
enum double RAVINE_APART = 0.25;
enum uint RAVINE_STRIDES = 8;

void moonRavines(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    uint long_ = 0;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        foreach (_; 0 .. RAVINE_SOUNDINGS) {
            walkMoon(world, walker, RAVINE_APART, RAVINE_STRIDES);
            if (isLongCut(world, walker)) {
                long_ += 1;
            }
        }
    }
    world.claim(Topic.structures, "A Monu's ground is cut by ravines: sounded along a walk, at some places the ground lies twelve blocks or more down a cut that runs on four blocks both ways while the ground eight blocks to either side of it is at full height.", long_ > 0, Measure.of("places sounded", RAVINE_SOUNDINGS), Measure.of("in a long narrow cut", long_));
}

enum float HAZE_SEARCH_EDGES = 0.25f;
enum uint HAZE_SEARCH_RINGS = 6;

void moonHaze(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_LIGHT);
    Maybe!Position haze;
    float over = 0;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        haze = nearestAtHeight(world, walker, HAZE_SEARCH_EDGES, "ship:haze", HAZE_SEARCH_RINGS);
    }
    if (haze.exists) {
        Graph* graph = &world.game.world.graph;
        over = graph.view.ensureHorosphereHeight(walker.moon, haze.value) * edgeCells(graph.layout.dimension) / graph.view.edgeOf();
    }
    Material made = world.game.materialNamed("ship:haze");
    world.claim(Topic.structures, "Haze lies in banks low over an Ochre's ground, a mist a body walks through and sees through: found near the ground, it is passable and see-through.", haze.exists && !world.game.character.solid.has(made) && world.game.loaded.materials.isSeeThrough(made), Measure.of("hops searched", HAZE_SEARCH_RINGS), Measure.of("haze found", haze.exists), Measure.of("cells over its ground", over));
}

enum uint VENT_SEARCH_RINGS = 2;
enum uint VENT_SEARCH_PLACES = 24;
enum float OVER_THROAT_BLOCKS = 2;

void toxicVapor(ref Script world) {
    world.defaultWorld();
    MoonWalker walker = ontoMoonUnder(world, trunkUpFrom(world, middleArmBeyond(world, ShipFoot.found)));
    Maybe!Position throat;
    float near = 0;
    float away = 0;
    float vented = 0;
    uint places = 0;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        while (!throat.exists && places < VENT_SEARCH_PLACES) {
            walkMoon(world, walker, TEMPLE_SEARCH_APART, MOON_SOUNDING_STRIDES);
            throat = walk.ensureNearest(world, walker.at, world.game.materialNamed("ship:fuming-lava"), VENT_SEARCH_RINGS);
            places += 1;
        }
    }
    if (throat.exists) {
        Graph* graph = &world.game.world.graph;
        float block = world.game.blockLength().value;
        Vec3!float up = (*graph).ensureGravityAt(throat.value).up;
        Position over = (*graph).ensureNormalized(Position(throat.value.node, (throat.value.local * Shift!float.shift(up.scaled(OVER_THROAT_BLOCKS * block))).orthonormalized()));
        world.game.generateWithin(over, Length(VAPOR_REACH_BLOCKS * block));
        near = airAt(world.game, over).vapor;
        vented = ventedAt(world.game, over);
        away = airAt(world.game, walker.at).vapor - ventedAt(world.game, walker.at);
    }
    world.claim(Topic.structures, "The toxic moon's vapor is strongest at its live vents: two blocks over a vent's molten throat the air carries several times the vapor of the moon's air away from any vent.", throat.exists && near > 3 * away && away > 0, Measure.of("given by vents there", vented), Measure.of("hops searched", VENT_SEARCH_RINGS), Measure.of("places searched from, two units apart", places), Measure.of("throat found", throat.exists), Measure.of("vapor two blocks over it", near), Measure.of("of the air away from vents", away), Measure.of("reach of a vent in blocks", VAPOR_REACH_BLOCKS));
}

enum float TOXIC_CAVE_EDGES = -1.5f;
enum float TOXIC_LAMP_EDGES = -0.5f;

void toxicCaves(ref Script world) {
    world.defaultWorld();
    MoonWalker walker = ontoMoonUnder(world, trunkUpFrom(world, middleArmBeyond(world, ShipFoot.found)));
    Maybe!Position lamp;
    Maybe!Position vein;
    Maybe!Position slush;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        lamp = nearestAtHeight(world, walker, TOXIC_LAMP_EDGES, "base:light-panel", MONU_CAVE_RINGS);
        vein = nearestAtHeight(world, walker, TOXIC_CAVE_EDGES, "ship:sulfur-crust", MONU_CAVE_RINGS);
        slush = nearestAtHeight(world, walker, TOXIC_CAVE_EDGES, "base:ice-slush", MONU_CAVE_RINGS);
    }
    world.claim(Topic.structures, "The toxic moon has sulfur caves of its own: under its ground they hold their lamps and floors of sulfur crust, and none of the ice slush of the starting ground's upper caves.", lamp.exists && vein.exists && !slush.exists, Measure.of("hops searched", MONU_CAVE_RINGS), Measure.of("a cave lamp found half an edge down", lamp.exists), Measure.of("sulfur crust found an edge and a half down", vein.exists), Measure.of("ice slush found", slush.exists));
}
