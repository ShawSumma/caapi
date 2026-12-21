module app.scripts.moons;

import core.stdc.math : exp, fabs, tanhf;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf, lowerOf;
import base.readiness : Readiness;
import base.units : Angle, Length, Ratio, Time;
import base.vector3 : Vec3, cross, dot, magnitude, minus, plus, rejectAlong, scaled;
import client.camera : CAMERA_FORWARD;
import client.world : Placement;
import common.character.controller : movedBy;
import common.graph : Graph;
import common.material : nameHashOf;
import plugins.pharmacology.state : pharmacy;
import common.position : Position;
import common.worldgen.lineage : Heft, Lineage;
import common.worldgen.palette : dressNamed;
import common.worldgen.structure : SiteFrame, forwarded, moveToLevel, rootSite, turnSite;
import geometry.cube : DIRECTIONS;
import contract.flags : Flags;
import contract.material : Material;
import contract.site : Turn;
import plugins.crafting.inventory : Stack;
import plugins.game.air : Air, airOver, enclosedOver, openShare, tideOver, tidedOver;
import plugins.game.around : BlockSpot, coordsOfBlock, spotAt, spotOf;
import plugins.game.beacons : Beacon, sightingOf, sightingOfPlace;
import plugins.game.game : Held;
import plugins.game.gliding : ZOOM_REACH, glideReach, glideReachIn;
import plugins.game.keys : Key;
import plugins.game.needle : trimCompass;
import plugins.game.spinning : Dial, isSpinControl, turnDial;
import plugins.game.weighing : weightAt;
import plugins.pharmacology.breeding : mixtureOf;
import plugins.pharmacology.compounds : chooseCompound, compoundIndexOf, keepCompound, mark, pressLiving, synthesize;
import plugins.pharmacology.grounds : CompoundMark;
import plugins.pharmacology.harvest : isFittedTo, livingReadingAt;
import plugins.pharmacology.kinetics : Route;
import plugins.pharmacology.living : GROWN_SECONDS, blockPosition;
import plugins.pharmacology.molecule : Fragment, GRID_CELLS, Molecule, Property, fragmentAt, propertyBit, withFragment;
import plugins.pharmacology.organism : Dose, HYDRATION_PER_DRINK, Organism;
import plugins.pharmacology.sowing : BASE_BREEDING_MUTATION, RADIATION_BREEDING_MUTATION;
import plugins.pharmacology.state : LivingReading, Ripeness, compounds, organism, pharma;
import plugins.pharmacology.synthesis : Ladder, Oxidant, Reaction, Synthesis, SynthesisRule, ladderOf, rungOf, synthesisBy, synthesized, synthesizedWith;
import plugins.pharmacology.wild : cellGenes, irradiated, speciesGenes;
import app.script : Script, StepHook, degrees, insightNamed, materialNamed, named, stationNamed, synthesisNamed;
import app.scripts.claims : Measure, Topic, claim, link;
import app.scripts.machines : put;
import app.scripts.moon : MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES, MOON_SEA, MOON_SEA_LANDING_SECONDS, MOON_SEA_LIFT, MOON_SEA_RINGS, MoonWalker, OCHRE_LANDING_SECONDS, ontoMoonUnder, walkMoon;
import app.scripts.ship : BusRoom, SHIP_BUS_RISE, busBlock, busRoomOf;
import app.scripts.tests : AHEAD_DEGREES, MINING_SLACK_SECONDS, PRESS_DOSE, SHIP_HEAVY, SHIP_LIGHT, STATION_SLOT, ShipFoot, heldAt, middleArmBeyond, otherTrunkUp, trunkUpFrom, turnAt;
import base.names : textFor;
import common.raycast.graph : GraphCastHit;
import common.worldgen.climatehere : ensureHorosphereHeight, ensurePlaneHeight;
import common.worldgen.gravity : ensureGravityAt;
import plugins.crafting.inventory : Inventory, SLOT_COUNT;
import plugins.crafting.items : Item, ItemKind;
import plugins.game.air : airAround, paceAt;
import plugins.game.bindings : Rules;
import plugins.game.ui : Screen;
import walk = app.scripts.walk;

enum double MOONS_PITCH = 60;
enum float MOONS_SLACK = 1e-3f;
enum uint RIG_RAIL = 12;
enum double RIG_RIDE_SECONDS = 1;

Position centreOf(ref Script world, BlockSpot spot) {
    return blockPosition(world.game, spot.chunk, spot.cell);
}

Vec3!float seenBy(ref Script world, BlockSpot spot) {
    return world.game.sightingOf(Beacon(spot.chunk, spot.cell)).direction;
}

void setBlock(ref Script world, Placement at, const(char)[] name) {
    world.check(world.game.world.setVoxel(at.chunk, at.coords, world.game.materialNamed(name)), "a block of the rig could not be set");
}

Maybe!Placement levelAhead(ref Script world, Placement from) {
    Vec3!float up = world.game.characterState.up;
    Vec3!float ahead = world.game.camera.heading.rotate(CAMERA_FORWARD);
    Vec3!float here = seenBy(world, spotOf(world.game, from));
    Maybe!Placement best;
    float most = 0;
    foreach (direction; DIRECTIONS) {
        Maybe!Held beside = world.game.heldBeside(from, direction);
        if (beside.exists) {
            Vec3!float delta = seenBy(world, spotOf(world.game, beside.value.at)).minus(here);
            float toward = delta.rejectAlong(up).dot(ahead) / delta.magnitude;
            if (toward > most) {
                most = toward;
                best = Maybe!Placement.of(beside.value.at);
            }
        }
    }
    return best;
}

void standOver(ref Script world, BlockSpot block) {
    world.game.placeAt(centreOf(world, block), world.game.bodyExtent() + world.game.blockLength());
    world.wait(walk.SETTLE_SECONDS);
}

void faceAlong(ref Script world, Vec3!float toward) {
    world.game.camera.turn(world.game.yawToward(toward), Angle(0));
    world.game.updateView();
}

void fastestHook(ref Script world, void* context) {
    float* fastest = cast(float*) context;
    *fastest = higherOf(*fastest, world.speed().value);
}

void car(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.look(degrees(0), degrees(MOONS_PITCH));
    world.step();
    Maybe!Placement first = world.game.world.placementTarget();
    world.check(first.exists, "there is no open cell on the ground ahead to lay a rail in");
    if (!world.isFailed) {
        Placement[RIG_RAIL] rail;
        rail[0] = first.value;
        uint laid = 1;
        while (laid < RIG_RAIL && levelAhead(world, rail[laid - 1]).exists) {
            rail[laid] = levelAhead(world, rail[laid - 1]).value;
            laid += 1;
        }
        world.check(laid == RIG_RAIL, "only %u cells lie level ahead for the rail", laid);
        if (!world.isFailed) {
            foreach (cell; rail) {
                setBlock(world, cell, "ship:car-rail");
            }
            setBlock(world, rail[0], "ship:launch-car");
            BlockSpot start = spotOf(world.game, rail[0]);
            BlockSpot end = spotOf(world.game, rail[RIG_RAIL - 1]);
            standOver(world, start);
            Position from = world.game.characterState.position;
            bool boarded = world.isOnGround();
            faceAlong(world, seenBy(world, end).rejectAlong(world.game.characterState.up));
            world.wait(RIG_RIDE_SECONDS);
            bool waited = heldAt(world, start) == world.game.materialNamed("ship:launch-car");
            float fastest = 0;
            world.onStep(StepHook(&fastestHook, &fastest));
            world.hold(Key.use);
            world.wait(RIG_RIDE_SECONDS);
            world.release(Key.use);
            world.onStep(StepHook.init);
            float carried = world.game.sightingOfPlace(from).distance.value / world.game.blockLength().value;
            bool arrived = heldAt(world, end) == world.game.materialNamed("ship:launch-car") && heldAt(world, start) == world.game.materialNamed("ship:car-rail");
            world.claim(Topic.movement, "A car carries the body that stands on it along its rail toward where the body looks, only while use is held, and stops in the rail's last cell.", boarded && waited && arrived && carried > RIG_RAIL - 2, Measure.of("cells of rail", RIG_RAIL), Measure.of("blocks the body was carried", carried));
            world.claim(Topic.movement, "Where the rail ends the body goes on at the speed the car had.", fastest > world.game.character.walkSpeed.value, Measure.of("fastest the body went after the car stopped", fastest), Measure.of("walking speed", world.game.character.walkSpeed.value));
        }
    }
}

enum int LIFT_SCENE_AHEAD = 3;
enum int LIFT_X = -1;
enum int LIFT_Y = -7;
enum int LIFT_BREAKER_X = 2;
enum int LIFT_BREAKER_Y = -6;
enum uint ROLLS = 4;
enum double LIFT_RIDE_SECONDS = 2;
enum float LIFT_LEAST_BLOCKS = 12;
enum double LIFT_LOOK_UP = -85;

Maybe!BlockSpot blockIn(ref Script world, SiteFrame up, int x, int y, int z) {
    Position at = walk.cellPosition(world, up, x, y, z);
    world.game.generateWithin(at, world.game.blockLength());
    return spotAt(world.game, at);
}

Maybe!SiteFrame liftFrame(ref Script world) {
    Graph* graph = &world.game.world.graph;
    SiteFrame up = graph.view.turnSite(graph.view.moveToLevel(forwarded(rootSite(graph.anchorSlot), LIFT_SCENE_AHEAD), 0), Turn.pitchUp);
    Maybe!SiteFrame found;
    foreach (_; 0 .. ROLLS) {
        Maybe!BlockSpot spot = blockIn(world, up, LIFT_X, LIFT_Y, 0);
        if (!found.exists && spot.exists && heldAt(world, spot.value) == world.game.materialNamed("ship:car-dead")) {
            found = Maybe!SiteFrame.of(up);
        }
        up = graph.view.turnSite(up, Turn.rollRight);
    }
    return found;
}

float rideUp(ref Script world, BlockSpot under) {
    standOver(world, under);
    Position from = world.game.characterState.position;
    world.look(degrees(0), degrees(LIFT_LOOK_UP));
    world.hold(Key.use);
    world.wait(LIFT_RIDE_SECONDS);
    world.release(Key.use);
    world.look(degrees(0), degrees(-LIFT_LOOK_UP));
    return world.game.sightingOfPlace(from).distance.value / world.game.blockLength().value;
}

void lift(ref Script world) {
    world.structure("ship");
    Maybe!SiteFrame up = liftFrame(world);
    world.check(up.exists, "no dead lift car stands outside the trunk's hull at its foot");
    if (!world.isFailed) {
        BlockSpot car = blockIn(world, up.value, LIFT_X, LIFT_Y, 0).value;
        Maybe!BlockSpot breaker = blockIn(world, up.value, LIFT_BREAKER_X, LIFT_BREAKER_Y, 1);
        Maybe!BlockSpot card = blockIn(world, up.value, LIFT_BREAKER_X + 1, LIFT_BREAKER_Y, 1);
        world.check(breaker.exists && card.exists && heldAt(world, breaker.value) == world.game.materialNamed("ship:breaker-closed") && heldAt(world, card.value) == world.game.materialNamed("ship:lift-card"), "the lift's breaker and card are not beside its foot");
        if (!world.isFailed) {
            float dead = rideUp(world, car);
            turnAt(world, breaker.value);
            bool early = heldAt(world, car) == world.game.materialNamed("ship:car");
            turnAt(world, breaker.value);
            bool live = heldAt(world, car) == world.game.materialNamed("ship:car");
            float rode = rideUp(world, car);
            world.claim(Topic.structures, "A trunk's lift car is dead until its switching card's two steps are done at the breaker beside it, and then carries a body up the outside of the trunk while use is held.", dead < 1 && !early && live && rode > LIFT_LEAST_BLOCKS && world.isOnGround(), Measure.of("blocks risen on the dead car", dead), Measure.of("blocks risen in two seconds once it has power", rode));
        }
    }
}

enum float SPIN_CONTROL_ALONG = 2.5f;
enum uint SPIN_COARSE_TURNS = 6;
enum float BUILT_SECONDS = 43;
enum float MONU_WEIGHT = 2.0f;
enum float HEAVY_CABIN_WEIGHT = 1.8f;
enum float SPIN_SLACK = 0.01f;

void spin(ref Script world) {
    world.structure("ship");
    BusRoom room = busRoomOf(world);
    BlockSpot control = busBlock(world, room, SHIP_BUS_RISE, SPIN_CONTROL_ALONG);
    world.check(!world.isFailed && isSpinControl(world.game, heldAt(world, control)), "the middle cabin's bus room has no spin control beside its card");
    if (!world.isFailed) {
        world.step();
        float built = weightAt(world.game, control).value;
        world.game.machine = control.chunk;
        world.game.machineCell = control.cell;
        foreach (_; 0 .. SPIN_COARSE_TURNS) {
            turnDial(world.game, Dial.faster);
        }
        turnDial(world.game, Dial.slightlyFaster);
        world.step();
        float seconds = BUILT_SECONDS - SPIN_COARSE_TURNS - 0.1f;
        float predicted = built * BUILT_SECONDS * BUILT_SECONDS / (seconds * seconds);
        float set = weightAt(world.game, control).value;
        world.claim(Topic.gravity, "A cabin's spin control sets the seconds it turns once in, and its weight follows as the square of how much faster it turns.", fabs(set - predicted) < SPIN_SLACK && set > built, Measure.of("weight as built", built), Measure.of("seconds a turn set", seconds), Measure.of("weight then", set), Measure.of("predicted", predicted));
        world.link(Topic.gravity, Topic.plants, "No cabin as built is within a tenth of Monu's weight, so nothing bred in one sets seed there; a cabin spun up to 1.9 is, and a strain bred in it does.", isFittedTo(Heft.of(set), Heft.of(MONU_WEIGHT)) && !isFittedTo(Heft.of(HEAVY_CABIN_WEIGHT), Heft.of(MONU_WEIGHT)) && !isFittedTo(Heft.of(built), Heft.of(MONU_WEIGHT)), Measure.of("weight of the heaviest cabin as built", HEAVY_CABIN_WEIGHT), Measure.of("weight the control was set to", set), Measure.of("Monu's weight", MONU_WEIGHT));
    }
}


float hydrationFrom(ref Script world, const(char)[] drink) {
    organism(world.game).hydrated = Time(0);
    world.game.inventory.slots[world.game.inventory.selected] = Stack(world.game.named(drink), 1);
    world.check(world.eat(), "the body would not drink what it held");
    return organism(world.game).hydrated.value;
}

void ringIce(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    float water = hydrationFrom(world, "base:water");
    float ice = hydrationFrom(world, "ship:ring-ice");
    world.link(Topic.structures, Topic.body, "A piece of Ochre's ring ice waters the body as three drinks of water do.", ice > 2.9f * water && water > 0, Measure.of("seconds watered by one drink of water", water), Measure.of("by one piece of ring ice", ice), Measure.of("seconds a drink of water is worth", HYDRATION_PER_DRINK.value));
}

enum float STAGE_EDGES = 4.5f;
enum float TRUNK_TOP_EDGES = 43;
enum double STAGED_SECONDS = 2;

float harmFromSettled(ref Script world, float settled) {
    organism(world.game).harm = Ratio(0);
    pharma(world.game).settled = settled;
    world.wait(STAGED_SECONDS);
    return organism(world.game).harm.value;
}

void stagedAscent(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    ubyte ochre = world.game.loaded.palette.dressNamed("ship:ochre-ground").value;
    float ground = world.game.tables.atmosphere.airOver(ochre, 0).pressure;
    float foot = world.game.tables.atmosphere.enclosedOver(ochre, 0).pressure;
    float stage = world.game.tables.atmosphere.enclosedOver(ochre, STAGE_EDGES).pressure;
    float top = world.game.tables.atmosphere.enclosedOver(ochre, TRUNK_TOP_EDGES).pressure;
    world.claim(Topic.air, "Inside a trunk that stands on Ochre the air thins with height from the moon's pressure at the foot to plain air's.", fabs(foot - ground) < MOONS_SLACK && stage < foot && stage > 1 && fabs(top - 1) < MOONS_SLACK, Measure.of("pressure on Ochre", ground), Measure.of("in the trunk at its foot", foot), Measure.of("four and a half edges up", stage), Measure.of("at its top", top));
    float fast = harmFromSettled(world, ground);
    float staged = harmFromSettled(world, world.game.pharmacy.grounds.decompression.safeRatio - 0.1f);
    world.link(Topic.air, Topic.body, "A body settled to Ochre's pressure that comes straight into plain air is harmed; one that has settled to under the safe ratio first is not.", fast > 0 && !(staged > 0), Measure.of("safe ratio of the body's pressure to the air's", world.game.pharmacy.grounds.decompression.safeRatio), Measure.of("harm after two seconds straight from Ochre", fast), Measure.of("after settling on the way", staged));
}

void glide(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    float dense = world.game.tables.atmosphere.airOver(world.game.loaded.palette.dressNamed("ship:ochre-ground").value, 0).pressure;
    float thin = world.game.tables.atmosphere.airOver(world.game.loaded.palette.dressNamed("ship:monu-ground").value, 0).pressure;
    float plain = world.game.glideReach().value;
    float onOchre = glideReachIn(dense).value;
    float onMonu = glideReachIn(thin).value;
    world.link(Topic.air, Topic.movement, "A glide reaches as much further as the air is denser: further over Ochre than at home, and less far over Monu.", fabs(plain - ZOOM_REACH.value) < MOONS_SLACK && onOchre > plain && onMonu < plain, Measure.of("reach at home", plain), Measure.of("in Ochre's air", onOchre), Measure.of("in Monu's valley air", onMonu));
}

enum float TERRACE_EDGES = 1.5f;
enum float HEIGHTS_EDGES = 3;

void terraces(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    ubyte ochre = world.game.loaded.palette.dressNamed("ship:ochre-ground").value;
    float low = BASE_BREEDING_MUTATION + RADIATION_BREEDING_MUTATION * world.game.tables.atmosphere.airOver(ochre, 0).radiation;
    float terrace = BASE_BREEDING_MUTATION + RADIATION_BREEDING_MUTATION * world.game.tables.atmosphere.airOver(ochre, TERRACE_EDGES).radiation;
    float heights = BASE_BREEDING_MUTATION + RADIATION_BREEDING_MUTATION * world.game.tables.atmosphere.airOver(ochre, HEIGHTS_EDGES).radiation;
    world.link(Topic.air, Topic.plants, "On Ochre a cross mutates more the higher its bench stands: least on the low ground, more on the terraces, most on the heights.", low < terrace && terrace < heights && fabs(low - BASE_BREEDING_MUTATION) < MOONS_SLACK, Measure.of("mutation odds on the low ground", low), Measure.of("on the terraces", terrace), Measure.of("on the heights", heights));
}

enum float VALLEY_EDGES = 0.05f;
enum float SLOPE_EDGES = 0.5f;

void tide(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    ubyte monu = world.game.loaded.palette.dressNamed("ship:monu-ground").value;
    float period = 0;
    float highest = 0;
    Time high = Time(0);
    foreach (second; 0 .. 3600) {
        float level = world.game.tables.atmosphere.tideOver(monu, Time(second));
        if (level > highest) {
            highest = level;
            high = Time(second);
        }
        if (period == 0 && second > 0 && level < MOONS_SLACK) {
            period = second;
        }
    }
    Air ebb = world.game.tables.atmosphere.tidedOver(monu, VALLEY_EDGES, Time(0));
    Air flooded = world.game.tables.atmosphere.tidedOver(monu, VALLEY_EDGES, high);
    Air slope = world.game.tables.atmosphere.tidedOver(monu, SLOPE_EDGES, high);
    world.claim(Topic.air, "Monu's sea rises and falls: at high tide the valley floor is under it and nothing burns there, at low tide a furnace there burns faster than anywhere, and the slopes stay dry.", ebb.burn > 1 && !(ebb.flood > 0) && flooded.flood > 0 && !(flooded.burn > 0) && !(slope.flood > 0) && slope.burn > 0, Measure.of("seconds from one low tide to the next", period), Measure.of("edges the sea stands over the plane at high tide", highest), Measure.of("burn on the valley floor at low tide", ebb.burn), Measure.of("at high tide", flooded.burn));
}

enum double NEEDLE_TURN = 90;
enum double NEEDLE_SECONDS = 1;
enum float NEEDLE_LEAST = 0.002f;
enum float NEEDLE_SAME = 1e-4f;

void needle(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.resetCompass();
    world.look(degrees(NEEDLE_TURN), degrees(MOONS_PITCH));
    world.wait(NEEDLE_SECONDS);
    float before = world.compassOff().value;
    Maybe!Placement spot = world.game.world.placementTarget();
    world.check(spot.exists && put(world, spot.value, "ship:meteoric-iron"), "the iron could not be set down beside the body");
    world.wait(NEEDLE_SECONDS);
    float beside = world.compassOff().value;
    trimCompass(world.game);
    world.step();
    float trimmed = world.compassOff().value;
    world.claim(Topic.movement, "Meteoric iron set down to one side turns the compass needle toward it, and once the compass has been trimmed against a beacon it reads as it did before the iron.", fabs(beside - before) > NEEDLE_LEAST && fabs(trimmed - before) < NEEDLE_SAME && world.game.compassTrim == Readiness.ready, Measure.of("needle turned by the iron, in radians", fabs(beside - before)), Measure.of("off its first reading once trimmed", fabs(trimmed - before)));
}

void vault(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.look(degrees(0), degrees(MOONS_PITCH));
    world.step();
    Maybe!Placement cell = world.game.world.placementTarget();
    world.check(cell.exists, "there is no open cell ahead to wall in");
    if (!world.isFailed) {
        Position inside = centreOf(world, spotOf(world.game, cell.value));
        float open = openShare(world.game, inside);
        uint walled = 0;
        foreach (direction; DIRECTIONS) {
            Maybe!Held beside = world.game.heldBeside(cell.value, direction);
            if (beside.exists && world.game.world.setVoxel(beside.value.at.chunk, beside.value.at.coords, world.game.materialNamed("ship:meteoric-iron"))) {
                walled += 1;
            }
        }
        float closed = openShare(world.game, inside);
        world.link(Topic.structures, Topic.plants, "A cell walled on every side with Monu's iron lets no radiation in, so nothing bred or grown in it is mutated by the sky; the same cell in the open takes all of it.", walled == DIRECTIONS.length && fabs(open - 1) < MOONS_SLACK && !(closed > 0), Measure.of("share of the sky's radiation in the open", open), Measure.of("walls of iron set", walled), Measure.of("share inside them", closed));
    }
}

import base.array : Array;
import plugins.pharmacology.genome : Genome, enzymesOf;
import plugins.pharmacology.metabolism : Enzyme, productOf;

enum double VAPOR_SECONDS = 20;
enum float VAPOR_BREATHED = 1;
enum float COMPETING_DOSE = 3;

uint starterEnzymeCount(ref const Script world) {
    Array!Enzyme enzymes;
    Genome starter = world.game.pharmacy.starter.genome;
    enzymesOf(starter, enzymes);
    uint count = cast(uint) enzymes.length;
    enzymes.release();
    return count;
}

float harmAfter(ref const Script world, Molecule breathed,Maybe!Molecule beside, double seconds) {
    Organism body = Organism.make(world.game.pharmacy.starter.genome, world.game.pharmacy.starter.vital);
    body.dose(Dose(breathed, Ratio(VAPOR_BREATHED), Route.inhaled));
    if (beside.exists) {
        body.dose(Dose(beside.value, Ratio(COMPETING_DOSE), Route.injected));
    }
    body.advance(Time(cast(float) seconds));
    float harm = body.harm.value;
    body.release();
    return harm;
}

void vapor(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.check(world.game.pharmacy.starter.vapor.exists && world.game.pharmacy.starter.breathed.exists && world.game.pharmacy.starter.breathed.value != world.game.pharmacy.starter.vapor.value, "the vapor the air carries is the harmful compound itself: no enzyme of the starter body makes it from another (vital site %d, starter enzymes %u)", cast(int) world.game.pharmacy.starter.vapor.exists, starterEnzymeCount(world));
    if (!world.isFailed) {
        Molecule carried = world.game.pharmacy.starter.breathed.value;
        float direct = organism(world.game).dangerOf(world.game.pharmacy.starter.vapor.value, Ratio(1)).value;
        float asBreathed = organism(world.game).dangerOf(carried, Ratio(1)).value;
        float alone = harmAfter(world, carried,Maybe!Molecule.init, VAPOR_SECONDS);
        float least = alone;
        Array!Enzyme enzymes;
        Genome starter = world.game.pharmacy.starter.genome;
        enzymesOf(starter, enzymes);
        foreach (ref enzyme; enzymes.slice()) {
            Maybe!Molecule made = enzyme.productOf(carried);
            if (made.exists) {
                foreach (cell; 0 .. GRID_CELLS) {
                    Fragment at = carried.fragmentAt(cell);
                    if (at.isPresent) {
                        Molecule lone = Molecule.init.withFragment(cell, at);
                        if (enzyme.productOf(lone).exists && !(organism(world.game).dangerOf(lone, Ratio(COMPETING_DOSE)).value > 0)) {
                            least = lowerOf(least, harmAfter(world, carried, Maybe!Molecule.of(lone), VAPOR_SECONDS));
                        }
                        foreach (flipped; [Property.bulky, Property.charged, Property.polar]) {
                            Molecule other = carried.withFragment(cell, Fragment.of(cast(ubyte)(at.properties ^ propertyBit(flipped))));
                            if (enzyme.productOf(other).exists && !(organism(world.game).dangerOf(other, Ratio(COMPETING_DOSE)).value > 0)) {
                                least = lowerOf(least, harmAfter(world, carried, Maybe!Molecule.of(other), VAPOR_SECONDS));
                            }
                        }
                    }
                }
            }
        }
        enzymes.release();
        world.claim(Topic.body, "The vapor of the toxic moon does less harm as it is breathed than the compound the body makes of it.", asBreathed < direct && alone > 0, Measure.of("harm one dose of the vapor settles to", asBreathed), Measure.of("harm one dose of what the body makes of it settles to", direct), Measure.of("harm twenty seconds after a breath", alone));
        world.claim(Topic.body, "A harmless compound that the same enzyme reworks, taken beside the vapor, buys time: the harm twenty seconds after the breath is less.", least < alone, Measure.of("harm after the breath alone", alone), Measure.of("least with a competing compound in the blood", least));
    }
}

enum uint BLOOMS = 27;

uint kindsAmong(ref Script world, Material species, float radiation) {
    uint slot = world.game.world.graph.slotOf(world.game.characterState.position.node).value;
    Lineage here = world.game.world.graph.stateAt(slot).lineage;
    Molecule[BLOOMS] made;
    uint kinds = 0;
    foreach (place; 0 .. BLOOMS) {
        Lineage genes = cellGenes(irradiated(speciesGenes(here, world.game.loaded.materials.nameHashOf(species)), place, radiation), place);
        Molecule product = world.game.pharmacy.habits.mixtureOf(species, genes).molecules[0];
        uint index = 0;
        while (index < kinds && made[index] != product) {
            index += 1;
        }
        if (index == kinds) {
            made[kinds] = product;
            kinds += 1;
        }
    }
    return kinds;
}

void blooms(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.step();
    Material bloom = world.game.materialNamed("ship:vent-bloom");
    float sky = world.game.tables.atmosphere.airOver(world.game.loaded.palette.dressNamed("ship:toxic-ground").value, 0).radiation;
    uint quiet = kindsAmong(world, bloom, 0);
    uint irradiated = kindsAmong(world, bloom, sky);
    world.link(Topic.air, Topic.plants, "Under the toxic moon's sky the vent blooms of one ground make more kinds of compound than the same blooms would without it.", sky > 0 && irradiated > quiet, Measure.of("blooms read", BLOOMS), Measure.of("kinds of compound without the radiation", quiet), Measure.of("kinds under it", irradiated));
}

void ladder(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    MaybeIndex!uint oxidizing = world.game.pharmacy.syntheses.synthesisBy(Reaction.oxidize);
    world.check(oxidizing.exists && world.game.pharmacy.starter.doses.length > 0, "no lab reaction oxidizes, or no mod defines a compound to oxidize");
    if (!world.isFailed) {
        Synthesis lab = Synthesis(cast(ubyte) oxidizing.value);
        Molecule foot = world.game.pharmacy.starter.doses.ptr[0].molecule;
        Ladder rungs = ladderOf(foot);
        uint climbing = 0;
        foreach (index; 1 .. rungs.count) {
            if (rungOf(rungs.rungs[index]) > rungOf(rungs.rungs[index - 1])) {
                climbing += 1;
            }
        }
        Maybe!Molecule once = world.game.pharmacy.syntheses.synthesized(foot, lab);
        Maybe!Molecule twice = world.game.pharmacy.syntheses.synthesized(once.value, lab);
        Maybe!Molecule sea = world.game.pharmacy.syntheses.synthesizedWith(once.value, lab, Oxidant.sea);
        uint highest = rungOf(rungs.rungs[rungs.count - 1]);
        world.claim(Topic.chemistry, "Beside Monu's sea every oxidation adds, so a compound climbs its ladder to the top; a lab's oxidizer moves it once and a second pass brings it back, so the rungs past the first are the sea's.", rungs.count > 2 && climbing == rungs.count - 1 && once.exists && twice.exists && rungOf(twice.value) == rungOf(foot) && sea.exists && rungOf(sea.value) > rungOf(once.value), Measure.of("rungs of the ladder", rungs.count), Measure.of("rungs that stand higher than the one before", climbing), Measure.of("polar pieces the compound starts with", rungOf(foot)), Measure.of("at the top", highest), Measure.of("after one pass at a lab", rungOf(once.value)), Measure.of("after two", rungOf(twice.value)));
    }
}

enum uint STRAIN_PLANTS = 3;
enum uint MOST_STRAIN_PLACES = 256;
enum double PLANTING_PITCH = 35;
enum double PLANTING_TURN = 40;
enum double RIPENING_SLACK = 2;
enum string STRAIN_SPECIES = "base:fern";
enum string LAB_BLOCK = "pharmacology:lab";
enum string PRESS_BLOCK = "pharmacology:press";
enum string COLUMN_BLOCK = "pharmacology:column";
enum string RUN_COLUMN = "pharmacology:run-column";

Maybe!Molecule seaOxidised(ref const Script world, Molecule molecule) {
    Synthesis oxidize = Synthesis(cast(ubyte) world.game.pharmacy.syntheses.synthesisBy(Reaction.oxidize).value);
    Maybe!Molecule plain = world.game.pharmacy.syntheses.synthesized(molecule, oxidize);
    Maybe!Molecule sea = world.game.pharmacy.syntheses.synthesizedWith(molecule, oxidize, Oxidant.sea);
    if (plain.exists && plain.value == molecule) {
        return Maybe!Molecule.init;
    } else if (sea.exists && sea.value != molecule) {
        return sea;
    } else {
        return plain;
    }
}

MaybeIndex!uint labWorkOn(ref const Script world, Molecule molecule) {
    uint index = 0;
    while (index < world.game.pharmacy.syntheses.rules.length && !isLabWork(world, Synthesis(cast(ubyte) index), molecule)) {
        index += 1;
    }
    if (index < world.game.pharmacy.syntheses.rules.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

bool isLabWork(ref const Script world, Synthesis synthesis, Molecule molecule) {
    const(SynthesisRule)* rule = &world.game.pharmacy.syntheses.rules.ptr[synthesis.id];
    Maybe!Molecule made = world.game.pharmacy.syntheses.synthesized(molecule, synthesis);
    return rule.station == world.game.stationNamed("pharmacology:lab-station") && made.exists && made.value != molecule;
}

bool isThreeMoonStrain(ref const Script world, Material species, Lineage genes) {
    Maybe!Molecule oxidised = seaOxidised(world, world.game.pharmacy.habits.mixtureOf(species, genes).molecules[0]);
    return oxidised.exists && labWorkOn(world, oxidised.value).exists;
}

Maybe!Lineage threeMoonStrain(ref Script world, Material species) {
    uint slot = world.game.world.graph.slotOf(world.game.characterState.position.node).value;
    Lineage kind = speciesGenes(world.game.world.graph.stateAt(slot).lineage, world.game.loaded.materials.nameHashOf(species));
    uint place = 0;
    while (place < MOST_STRAIN_PLACES && !isThreeMoonStrain(world, species, cellGenes(kind, place))) {
        place += 1;
    }
    if (place < MOST_STRAIN_PLACES) {
        return Maybe!Lineage.of(cellGenes(kind, place));
    } else {
        return Maybe!Lineage.init;
    }
}

MaybeIndex!uint slotOfStrain(ref Script world, Item item, Lineage genes) {
    uint slot = 0;
    while (slot < SLOT_COUNT && !(world.game.inventory.slots[slot].item == item && world.game.inventory.slots[slot].genes.exists && world.game.inventory.slots[slot].genes.value == genes)) {
        slot += 1;
    }
    if (slot < SLOT_COUNT) {
        return MaybeIndex!uint.of(slot);
    } else {
        return MaybeIndex!uint.init;
    }
}

bool isNoticed(ref Script world) {
    return world.game.noticed.has(world.game.insightNamed("ship:three-moon-compound").id);
}

uint marksOn(ref Script world, Molecule molecule) {
    MaybeIndex!uint held = compoundIndexOf(world.game, molecule);
    uint count = 0;
    if (held.exists) {
        foreach (step; [CompoundMark.grown, CompoundMark.oxidised, CompoundMark.finished]) {
            if (compounds(world.game).ptr[held.value].marks.has(step)) {
                count += 1;
            }
        }
    }
    return count;
}

bool openedStation(ref Script world, string block) {
    world.game.inventory.slots[STATION_SLOT] = Stack(world.game.named(block), 1);
    world.material(STATION_SLOT + 1);
    bool placed = world.placeBlock() && walk.isMaterial(world,world.targetMaterial(), block) && world.interact() && world.game.screen == Screen.station;
    world.game.closeScreen();
    return placed;
}

bool workedAt(ref Script world, Molecule molecule, Synthesis synthesis) {
    MaybeIndex!uint held = compoundIndexOf(world.game, molecule);
    bool queued = false;
    if (held.exists) {
        chooseCompound(world.game, held.value);
        queued = synthesize(world.game, synthesis);
    }
    world.wait(world.game.pharmacy.syntheses.rules.ptr[synthesis.id].time.value + MINING_SLACK_SECONDS);
    return queued;
}

struct Harvest {
    uint planted;
    uint ripe;
    uint broken;
    float seconds = 0;
}

Harvest growOnOchre(ref Script world, Stack strain) {
    Harvest made;
    world.game.inventory.slots[0] = strain;
    world.material(1);
    world.look(degrees(0), degrees(PLANTING_PITCH));
    world.step();
    BlockSpot[STRAIN_PLANTS] plants;
    foreach (index; 0 .. STRAIN_PLANTS) {
        if (index > 0) {
            world.look(degrees(PLANTING_TURN), degrees(0));
            world.step();
        }
        Maybe!BlockSpot spot;
        if (world.placeBlock()) {
            world.step();
            Maybe!GraphCastHit hit = world.game.world.castCenterRay();
            if (hit.exists && walk.isMaterial(world,world.targetMaterial(), STRAIN_SPECIES)) {
                spot = Maybe!BlockSpot.of(spotOf(world.game, Placement(hit.value.chunk, hit.value.voxelCoords)));
            }
        }
        if (spot.exists) {
            plants[made.planted] = spot.value;
            made.planted += 1;
        }
    }
    if (made.planted == STRAIN_PLANTS) {
        made.seconds = GROWN_SECONDS.value / paceAt(world.game, centreOf(world, plants[0]));
        world.wait(made.seconds + RIPENING_SLACK);
        foreach (plant; plants) {
            Maybe!LivingReading reading = livingReadingAt(world.game, plant.chunk, plant.cell, world.game.materialNamed(STRAIN_SPECIES));
            if (reading.exists && reading.value.growth == Ripeness.ripe) {
                made.ripe += 1;
            }
        }
        foreach_reverse (index; 0 .. STRAIN_PLANTS) {
            if (world.breakBlock()) {
                made.broken += 1;
            }
            if (index > 0) {
                world.look(degrees(-PLANTING_TURN), degrees(0));
                world.step();
            }
        }
    }
    return made;
}

void threeMoonJourney(ref Script world) {
    world.structure("ship");
    world.game.rules = Rules.survival;
    world.game.inventory = Inventory.init;
    MoonWalker ochre = ontoMoonUnder(world, otherTrunkUp(world, ShipFoot.scene, SHIP_LIGHT));
    Maybe!Lineage genes;
    if (!world.isFailed) {
        walkMoon(world, ochre, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        float over = world.game.world.graph.view.ensurePlaneHeight(ochre.moon, ochre.at);
        world.game.placeAt(ochre.at, Length(world.game.altitude.value - over + MOON_SEA_LIFT));
        world.wait(OCHRE_LANDING_SECONDS);
        genes = threeMoonStrain(world, world.game.materialNamed(STRAIN_SPECIES));
    }
    world.check(genes.exists, "no strain of %s found among %u places makes a compound that Monu's sea oxidises and a lab works again", STRAIN_SPECIES.ptr, MOST_STRAIN_PLACES);
    if (!world.isFailed) {
        Item species = world.game.named(STRAIN_SPECIES);
        Molecule grown = world.game.pharmacy.habits.mixtureOf(world.game.materialNamed(STRAIN_SPECIES), genes.value).molecules[0];
        Molecule oxidised = seaOxidised(world, grown).value;
        Synthesis oxidize = Synthesis(cast(ubyte) world.game.pharmacy.syntheses.synthesisBy(Reaction.oxidize).value);
        Synthesis worked = Synthesis(cast(ubyte) labWorkOn(world, oxidised).value);
        Molecule finished = world.game.pharmacy.syntheses.synthesized(oxidised, worked).value;
        Heft here = Heft.of(world.game.world.graph.ensureGravityAt(world.game.characterState.position).strength);
        Harvest harvest = growOnOchre(world, Stack.ofLiving(species, STRAIN_PLANTS, genes.value, here));
        world.check(harvest.planted == STRAIN_PLANTS && harvest.ripe == STRAIN_PLANTS && harvest.broken == STRAIN_PLANTS, "on the Ochre %u of %u plants were set, %u ripened and %u were broken", harvest.planted, STRAIN_PLANTS, harvest.ripe, harvest.broken);
        MaybeIndex!uint carried = slotOfStrain(world, species, genes.value);
        uint pressed = 0;
        bool dosed = false;
        if (!world.isFailed && carried.exists && openedStation(world, COLUMN_BLOCK)) {
            while (pressed < STRAIN_PLANTS && pressLiving(world.game, slotOfStrain(world, species, genes.value).value)) {
                pressed += 1;
            }
            world.wait(STRAIN_PLANTS * world.game.pharmacy.syntheses.rules.ptr[world.game.synthesisNamed(RUN_COLUMN).id].time.value + MINING_SLACK_SECONDS);
            dosed = openedStation(world, PRESS_BLOCK) && workedAt(world, grown, world.game.synthesisNamed(PRESS_DOSE));
        }
        world.look(degrees(0), degrees(-PLANTING_PITCH));
        world.step();
        uint afterOchre = marksOn(world, grown);
        bool earlyOchre = isNoticed(world);
        world.check(pressed == STRAIN_PLANTS && dosed && afterOchre == 1, "the ripe harvest from the Ochre ran down the column %u times, %s pressed into a dose, and its compound carries %u marks", pressed, textFor(dosed, "was", "was not"), afterOchre);
        MoonWalker monu = ontoMoonUnder(world, otherTrunkUp(world, ShipFoot.scene, SHIP_HEAVY));
        Maybe!Position shore;
        if (!world.isFailed) {
            shore = walk.ensureNearest(world, monu.at, world.game.materialNamed(MOON_SEA), MOON_SEA_RINGS);
        }
        world.check(shore.exists, "found no sea on the Monu within %u hops of its trunk", MOON_SEA_RINGS);
        bool oxidising = false;
        if (!world.isFailed) {
            float over = world.game.world.graph.view.ensurePlaneHeight(monu.moon, shore.value);
            float level = world.game.loaded.palette.dresses.ptr[world.game.world.graph.horospheres.dressOf(monu.moon).value].seaLevel;
            if (world.game.world.graph.view.ensureHorosphereHeight(monu.moon, shore.value) < 0) {
                world.game.placeAt(shore.value, Length(MOON_SEA_LIFT));
            } else {
                world.game.placeAt(shore.value, Length(level + MOON_SEA_LIFT - over));
            }
            world.wait(MOON_SEA_LANDING_SECONDS);
            world.game.store(Stack(world.game.pharmacy.syntheses.rules.ptr[oxidize.id].reagent, 1));
            oxidising = labWorked(world, grown, oxidize);
        }
        uint afterMonu = marksOn(world, oxidised);
        bool earlyMonu = isNoticed(world);
        world.check(oxidising && afterMonu == 2, "beside the Monu's sea the oxidation %s and its product carries %u marks", textFor(oxidising, "ran", "did not run"), afterMonu);
        MoonWalker toxic;
        if (!world.isFailed) {
            toxic = ontoMoonUnder(world, trunkUpFrom(world, middleArmBeyond(world, ShipFoot.scene)));
        }
        bool finishing = false;
        float catalysis = 0;
        if (!world.isFailed) {
            walkMoon(world, toxic, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
            world.game.placeAt(toxic.at, Length(0));
            world.wait(walk.LANDING_SECONDS);
            catalysis = airAround(world.game).catalysis;
            finishing = labWorked(world, oxidised, worked);
        }
        uint afterToxic = marksOn(world, finished);
        world.claim(Topic.chemistry, "The three-moon compound is made in play: a strain harvested ripe on an Ochre gives extract marked as grown there, oxidised at a lab beside a Monu's sea it is marked again, and worked once more at a lab in the toxic moon's air it carries all three marks; the insight is noticed with the last step and not before.", harvest.ripe == STRAIN_PLANTS && afterOchre == 1 && !earlyOchre && oxidising && afterMonu == 2 && !earlyMonu && finishing && afterToxic == 3 && isNoticed(world), Measure.of("seconds the strain took to ripen on the Ochre", harvest.seconds), Measure.of("marks after the Ochre", afterOchre), Measure.of("after the Monu's sea", afterMonu), Measure.of("after the toxic moon", afterToxic), Measure.of("catalysis of the toxic moon's air", catalysis), Measure.of("noticed before the last step", earlyOchre || earlyMonu));
        uint reagents = world.game.inventory.countOf(world.game.pharmacy.syntheses.rules.ptr[worked.id].reagent);
        world.link(Topic.air, Topic.chemistry, "The last step of the three-moon compound takes no reagent: in the toxic moon's air the lab works it with none in hand.", finishing && reagents == 0 && world.game.pharmacy.syntheses.rules.ptr[worked.id].reagent.kind != ItemKind.nothing && catalysis >= 1, Measure.of("reaction worked last", world.game.pharmacy.syntheses.rules.ptr[worked.id].name), Measure.of("its reagent held", reagents), Measure.of("catalysis of the air", catalysis));
    }
}

bool labWorked(ref Script world, Molecule molecule, Synthesis synthesis) {
    world.look(degrees(0), degrees(AHEAD_DEGREES));
    world.step();
    bool done = openedStation(world, LAB_BLOCK) && workedAt(world, molecule, synthesis);
    world.look(degrees(0), degrees(-AHEAD_DEGREES));
    world.step();
    return done;
}

void threeMoons(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.check(world.game.pharmacy.starter.doses.length > 0, "no mod defines a compound to mark");
    if (!world.isFailed) {
        Molecule compound = world.game.pharmacy.starter.doses.ptr[0].molecule;
        keepCompound(world.game, compound, 0, 1);
        Flags!CompoundMark two;
        two.set(CompoundMark.grown);
        two.set(CompoundMark.oxidised);
        mark(world.game, compound, two);
        bool early = world.game.noticed.has(world.game.insightNamed("ship:three-moon-compound").id);
        Flags!CompoundMark last;
        last.set(CompoundMark.finished);
        mark(world.game, compound, last);
        bool keyed = world.game.noticed.has(world.game.insightNamed("ship:three-moon-compound").id);
        world.claim(Topic.chemistry, "A compound that carries the marks of two of the three grounds is not yet the three-moon compound; with the third it is, and it is noticed.", !early && keyed, Measure.of("marks before the last", 2));
    }
}
