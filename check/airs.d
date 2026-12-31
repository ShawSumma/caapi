module check.airs;

import core.stdc.math : fabs;
import base.maybe : Maybe;
import base.readiness : Readiness;
import base.units : Length, Time;
import check.claims : Measure, Topic, claim, link;
import check.moon : MoonWalker, ontoMoon, ontoMoonUnder, walkMoon;
import check.recipes : recipeOf, secondsOf;
import check.script : Script, degrees;
import check.shippaths : SHIP_HEAVY, SHIP_LIGHT, ShipFoot, enterShip, middleArmBeyond, otherTrunkUp, trunkUpFrom;
import walk = check.walk;
import common.character.controller : MovementMode;
import common.position : Position;
import common.worldgen.climatehere : ensurePlaneHeight;
import common.worldgen.gravity : Gravity, Hold, ensureGravityAt;
import common.worldgen.horospheres : edgeOf;
import common.worldgen.structure : SiteFrame;
import plugins.air.air : Air, PLAIN_AIR, airAround, airAt;
import plugins.controls.bindings : Rules;
import plugins.crafting.crafts : cancelCraft, craft;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.crafting.items : Item, itemOf;

enum uint AIR_PLACES = 7;
immutable float[AIR_PLACES] AIR_HEIGHTS_IN_EDGES = [-3, -1, 0.5f, 1.5f, 2.5f, 3.5f, 4.5f];
immutable float[AIR_PLACES] AIR_PACES = [5, 4, 1, 0.25f, 0, 0, 0];
enum float AIR_ASIDE_OF_TRUNK = 1;
enum uint AIR_STRIDES = 32;
enum double AIR_SETTLING_SECONDS = 1;
enum double AIR_TICK_SECONDS = 0.05;
enum double MOST_AIR_SECONDS = 12;
enum double AIR_SECONDS_SLACK = 0.1;
enum int AIR_CELLS_UP_THE_TRUNK = 12;

uint smeltingCopper(ref const Script world) {
    return recipeOf(world, world.wares.copperBar, itemOf(world.base.copperOre));
}

Maybe!double secondsToSmelt(ref Script world) {
    Item bar = world.wares.copperBar;
    world.game.inventory = Inventory.init;
    world.game.store(Stack(itemOf(world.base.copperOre), 3));
    bool queued = world.game.craft(smeltingCopper(world));
    Time began = world.game.time;
    Time last = began;
    Readiness stopped = Readiness.pending;
    while (queued && stopped == Readiness.pending && (world.game.time - began).value < MOST_AIR_SECONDS && world.game.inventory.countOf(bar) == 0) {
        world.wait(AIR_TICK_SECONDS);
        if (!(world.game.time > last)) {
            stopped = Readiness.ready;
        }
        last = world.game.time;
    }
    world.check(stopped == Readiness.pending, "game time stopped while a furnace smelted, on screen %d", cast(int) world.game.screen);
    if (queued && world.game.inventory.countOf(bar) > 0) {
        return Maybe!double.of((world.game.time - began).value);
    } else {
        while (world.game.crafts.length > 0) {
            world.game.cancelCraft(0);
        }
        return Maybe!double.init;
    }
}

void airBands(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    if (!world.isFailed) {
        walkMoon(world, walker, AIR_ASIDE_OF_TRUNK, AIR_STRIDES);
        world.game.rules = Rules.creative;
        world.game.mode = MovementMode.noclip;
        float edge = world.game.world.graph.view.edgeOf();
        double usual = secondsOf(world, smeltingCopper(world));
        float[AIR_PLACES] seconds = 0;
        uint right = 0;
        foreach (place; 0 .. AIR_PLACES) {
            float over = world.game.world.graph.view.ensurePlaneHeight(walker.moon, walker.at);
            world.game.placeAt(walker.at, Length(AIR_HEIGHTS_IN_EDGES[place] * edge - over));
            world.wait(AIR_SETTLING_SECONDS);
            float burn = airAround(world.game).burn;
            Maybe!double taken = secondsToSmelt(world);
            if (taken.exists) {
                seconds[place] = cast(float) taken.value;
            }
            bool asTold = !taken.exists;
            if (AIR_PACES[place] > 0) {
                asTold = taken.exists && fabs(taken.value - usual / AIR_PACES[place]) <= AIR_SECONDS_SLACK;
            }
            world.check(burn == AIR_PACES[place] && asTold, "%.1f edges over the Monu's level a furnace burned at %g and took %.2f s", cast(double) AIR_HEIGHTS_IN_EDGES[place], cast(double) burn, cast(double) seconds[place]);
            if (burn == AIR_PACES[place] && asTold) {
                right += 1;
            }
        }
        world.link(Topic.structures, Topic.crafting, "On a Monu the height sets how fast a furnace works: five times the usual pace deep under the ground, four times in the valleys, the usual pace on the mid slopes, a quarter on the high slopes, and on the high flats, among the peaks and on the barrens over them it does not light.", right == AIR_PLACES, Measure.of("seconds to smelt on the ground", usual), Measure.of("deep under", seconds[0]), Measure.of("in a valley", seconds[1]), Measure.of("on a mid slope", seconds[2]), Measure.of("on a high slope", seconds[3]), Measure.of("made on the high flats", seconds[4] > 0), Measure.of("among the peaks", seconds[5] > 0), Measure.of("on the barrens", seconds[6] > 0));
    }
}

void airIndoors(ref Script world) {
    enterShip(world);
    SiteFrame up = otherTrunkUp(world, ShipFoot.scene, SHIP_HEAVY);
    Position inside = walk.columnPosition(world, up, 0, 0, AIR_CELLS_UP_THE_TRUNK);
    world.game.rules = Rules.creative;
    world.game.mode = MovementMode.noclip;
    world.game.placeAt(inside, Length(0));
    world.wait(AIR_SETTLING_SECONDS);
    Gravity held = world.game.world.graph.ensureGravityAt(world.game.characterState.position);
    float burn = airAround(world.game).burn;
    double usual = secondsOf(world, smeltingCopper(world));
    Maybe!double taken = secondsToSmelt(world);
    double seconds = 0;
    if (taken.exists) {
        seconds = taken.value;
    }
    world.link(Topic.structures, Topic.crafting, "In a Monu's trunk a furnace works at its usual pace, whatever the air outside.", held.hold == Hold.declared && burn == 1 && taken.exists && fabs(seconds - usual) <= AIR_SECONDS_SLACK, Measure.of("seconds to smelt on the ground", usual), Measure.of("seconds to smelt in the trunk", seconds));
}

void airPlain(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.creative;
    Air air = airAround(world.game);
    double usual = secondsOf(world, smeltingCopper(world));
    Maybe!double taken = secondsToSmelt(world);
    double seconds = 0;
    if (taken.exists) {
        seconds = taken.value;
    }
    world.claim(Topic.air, "On the starting ground the air is plain: one atmosphere, about a fifth of it oxygen, no helium and no vapor, and a furnace works at its usual pace.", air == PLAIN_AIR && taken.exists && fabs(seconds - usual) <= AIR_SECONDS_SLACK, Measure.of("pressure", air.pressure), Measure.of("oxygen", air.oxygen), Measure.of("seconds to smelt", seconds), Measure.of("the recipe's seconds", usual));
}

void airMoons(ref Script world) {
    MoonWalker light = ontoMoon(world, SHIP_LIGHT);
    Air ochre = airAt(world.game, light.at);
    MoonWalker heavy = ontoMoon(world, SHIP_HEAVY);
    Air monu = airAt(world.game, heavy.at);
    enterShip(world);
    MoonWalker middle = ontoMoonUnder(world, trunkUpFrom(world, middleArmBeyond(world, ShipFoot.scene)));
    if (!world.isFailed) {
        Air toxic = airAt(world.game, middle.at);
        world.claim(Topic.air, "Each moon has air of its own: at its ground an Ochre's is denser than the starting ground's and a Monu's thinner, and only the toxic moon's carries vapor.", ochre.pressure > PLAIN_AIR.pressure && monu.pressure < PLAIN_AIR.pressure && toxic.vapor > 0 && ochre.vapor == 0 && monu.vapor == 0, Measure.of("pressure on an Ochre", ochre.pressure), Measure.of("on a Monu", monu.pressure), Measure.of("on the toxic moon", toxic.pressure), Measure.of("vapor on the toxic moon", toxic.vapor));
    }
}
