module app.scripts.moons;

import core.stdc.math : exp, fabs, tanhf;
import base.flags : Readiness;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf, lowerOf;
import base.units : Angle, Length, Ratio, Time;
import base.vector3 : Vec3, cross, dot, magnitude, minus, plus, rejectAlong, scaled;
import client.camera : CAMERA_FORWARD;
import client.world : Placement;
import common.character.controller : movedBy;
import common.graph : Graph;
import common.material : nameHashOf;
import common.position : Position;
import common.worldgen.lineage : Heft, Lineage;
import common.worldgen.palette : dressNamed;
import common.worldgen.structure : SiteFrame, forwarded, moveToLevel, rootSite, turnSite;
import geometry.cube : DIRECTIONS;
import plugins.api.api : Material, Turn;
import plugins.api.flags : Flags;
import plugins.crafting.inventory : Stack;
import plugins.game.air : Air, airOver, enclosedOver, openShare, tideOver, tidedOver;
import plugins.game.around : BlockSpot, coordsOfBlock, spotAt, spotOf;
import plugins.game.game : Beacon, Held, Key, ZOOM_REACH, glideReachIn;
import plugins.game.needle : trimCompass;
import plugins.game.spinning : Dial, isSpinControl, turnDial;
import plugins.game.weighing : weightAt;
import plugins.pharmacology.breeding : mixtureOf;
import plugins.pharmacology.grounds : Mark, decompression;
import plugins.pharmacology.kinetics : Route;
import plugins.pharmacology.molecule : Fragment, GRID_CELLS, Molecule, Property, fragmentAt, propertyBit, withFragment;
import plugins.pharmacology.organism : Dose, HYDRATION_PER_DRINK, Organism, breathedVapor, starterDoses, starterGenome, vaporMolecule;
import plugins.pharmacology.player : BASE_BREEDING_MUTATION, RADIATION_BREEDING_MUTATION, blockPosition, compounds, compoundIndexOf, isFittedTo, keepCompound, mark, organism, pharma;
import plugins.pharmacology.synthesis : Ladder, Oxidant, Reaction, Synthesis, ladderOf, rungOf, synthesisBy, synthesized, synthesizedWith;
import plugins.pharmacology.wild : cellGenes, irradiated, speciesGenes;
import app.script : Script, StepHook, degrees, insightNamed, materialNamed, named;
import app.scripts.claims : Measure, Topic, claim, link;
import app.scripts.machines : put;
import app.scripts.tests : BusRoom, SHIP_BUS_RISE, busBlock, busRoomOf, heldAt, turnAt;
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
    world.check(world.game.world.setVoxel(at.chunk, at.coords, materialNamed(name)), "a block of the rig could not be set");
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
            bool waited = heldAt(world, start) == materialNamed("ship:launch-car");
            float fastest = 0;
            world.onStep(StepHook(&fastestHook, &fastest));
            world.hold(Key.use);
            world.wait(RIG_RIDE_SECONDS);
            world.release(Key.use);
            world.onStep(StepHook.init);
            float carried = world.game.sightingOfPlace(from).distance.value / world.game.blockLength().value;
            bool arrived = heldAt(world, end) == materialNamed("ship:launch-car") && heldAt(world, start) == materialNamed("ship:car-rail");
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
        if (!found.exists && spot.exists && heldAt(world, spot.value) == materialNamed("ship:car-dead")) {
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
        world.check(breaker.exists && card.exists && heldAt(world, breaker.value) == materialNamed("ship:breaker-closed") && heldAt(world, card.value) == materialNamed("ship:lift-card"), "the lift's breaker and card are not beside its foot");
        if (!world.isFailed) {
            float dead = rideUp(world, car);
            turnAt(world, breaker.value);
            bool early = heldAt(world, car) == materialNamed("ship:car");
            turnAt(world, breaker.value);
            bool live = heldAt(world, car) == materialNamed("ship:car");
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
    world.check(!world.isFailed && isSpinControl(heldAt(world, control)), "the middle cabin's bus room has no spin control beside its card");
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
    world.game.inventory.slots[world.game.inventory.selected] = Stack(named(drink), 1);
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
    ubyte ochre = dressNamed("ship:ochre-ground").value;
    float ground = airOver(ochre, 0).pressure;
    float foot = enclosedOver(ochre, 0).pressure;
    float stage = enclosedOver(ochre, STAGE_EDGES).pressure;
    float top = enclosedOver(ochre, TRUNK_TOP_EDGES).pressure;
    world.claim(Topic.air, "Inside a trunk that stands on Ochre the air thins with height from the moon's pressure at the foot to plain air's.", fabs(foot - ground) < MOONS_SLACK && stage < foot && stage > 1 && fabs(top - 1) < MOONS_SLACK, Measure.of("pressure on Ochre", ground), Measure.of("in the trunk at its foot", foot), Measure.of("four and a half edges up", stage), Measure.of("at its top", top));
    float fast = harmFromSettled(world, ground);
    float staged = harmFromSettled(world, decompression.safeRatio - 0.1f);
    world.link(Topic.air, Topic.body, "A body settled to Ochre's pressure that comes straight into plain air is harmed; one that has settled to under the safe ratio first is not.", fast > 0 && !(staged > 0), Measure.of("safe ratio of the body's pressure to the air's", decompression.safeRatio), Measure.of("harm after two seconds straight from Ochre", fast), Measure.of("after settling on the way", staged));
}

void glide(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    float dense = airOver(dressNamed("ship:ochre-ground").value, 0).pressure;
    float thin = airOver(dressNamed("ship:monu-ground").value, 0).pressure;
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
    ubyte ochre = dressNamed("ship:ochre-ground").value;
    float low = BASE_BREEDING_MUTATION + RADIATION_BREEDING_MUTATION * airOver(ochre, 0).radiation;
    float terrace = BASE_BREEDING_MUTATION + RADIATION_BREEDING_MUTATION * airOver(ochre, TERRACE_EDGES).radiation;
    float heights = BASE_BREEDING_MUTATION + RADIATION_BREEDING_MUTATION * airOver(ochre, HEIGHTS_EDGES).radiation;
    world.link(Topic.air, Topic.plants, "On Ochre a cross mutates more the higher its bench stands: least on the low ground, more on the terraces, most on the heights.", low < terrace && terrace < heights && fabs(low - BASE_BREEDING_MUTATION) < MOONS_SLACK, Measure.of("mutation odds on the low ground", low), Measure.of("on the terraces", terrace), Measure.of("on the heights", heights));
}

enum float VALLEY_EDGES = 0.05f;
enum float SLOPE_EDGES = 0.5f;

void tide(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    ubyte monu = dressNamed("ship:monu-ground").value;
    float period = 0;
    float highest = 0;
    Time high = Time(0);
    foreach (second; 0 .. 3600) {
        float level = tideOver(monu, Time(second));
        if (level > highest) {
            highest = level;
            high = Time(second);
        }
        if (period == 0 && second > 0 && level < MOONS_SLACK) {
            period = second;
        }
    }
    Air ebb = tidedOver(monu, VALLEY_EDGES, Time(0));
    Air flooded = tidedOver(monu, VALLEY_EDGES, high);
    Air slope = tidedOver(monu, SLOPE_EDGES, high);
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
            if (beside.exists && world.game.world.setVoxel(beside.value.at.chunk, beside.value.at.coords, materialNamed("ship:meteoric-iron"))) {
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

uint starterEnzymeCount() {
    Array!Enzyme enzymes;
    Genome starter = starterGenome();
    enzymesOf(starter, enzymes);
    uint count = cast(uint) enzymes.length;
    enzymes.release();
    return count;
}

float harmAfter(Molecule breathed, Maybe!Molecule beside, double seconds) {
    Organism body = Organism.make(starterGenome());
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
    world.check(vaporMolecule.exists && breathedVapor.exists && breathedVapor.value != vaporMolecule.value, "the vapor the air carries is the harmful compound itself: no enzyme of the starter body makes it from another (vital site %d, starter enzymes %u)", cast(int) vaporMolecule.exists, starterEnzymeCount());
    if (!world.isFailed) {
        Molecule carried = breathedVapor.value;
        float direct = organism(world.game).dangerOf(vaporMolecule.value, Ratio(1)).value;
        float asBreathed = organism(world.game).dangerOf(carried, Ratio(1)).value;
        float alone = harmAfter(carried, Maybe!Molecule.init, VAPOR_SECONDS);
        float least = alone;
        Array!Enzyme enzymes;
        Genome starter = starterGenome();
        enzymesOf(starter, enzymes);
        foreach (ref enzyme; enzymes.slice()) {
            Maybe!Molecule made = enzyme.productOf(carried);
            if (made.exists) {
                foreach (cell; 0 .. GRID_CELLS) {
                    Fragment at = carried.fragmentAt(cell);
                    if (at.isPresent) {
                        Molecule lone = Molecule.init.withFragment(cell, at);
                        if (enzyme.productOf(lone).exists && !(organism(world.game).dangerOf(lone, Ratio(COMPETING_DOSE)).value > 0)) {
                            least = lowerOf(least, harmAfter(carried, Maybe!Molecule.of(lone), VAPOR_SECONDS));
                        }
                        foreach (flipped; [Property.bulky, Property.charged, Property.polar]) {
                            Molecule other = carried.withFragment(cell, Fragment.of(cast(ubyte)(at.properties ^ propertyBit(flipped))));
                            if (enzyme.productOf(other).exists && !(organism(world.game).dangerOf(other, Ratio(COMPETING_DOSE)).value > 0)) {
                                least = lowerOf(least, harmAfter(carried, Maybe!Molecule.of(other), VAPOR_SECONDS));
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
        Lineage genes = cellGenes(irradiated(speciesGenes(here, nameHashOf(species)), place, radiation), place);
        Molecule product = mixtureOf(species, genes).molecules[0];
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
    Material bloom = materialNamed("ship:vent-bloom");
    float sky = airOver(dressNamed("ship:toxic-ground").value, 0).radiation;
    uint quiet = kindsAmong(world, bloom, 0);
    uint irradiated = kindsAmong(world, bloom, sky);
    world.link(Topic.air, Topic.plants, "Under the toxic moon's sky the vent blooms of one ground make more kinds of compound than the same blooms would without it.", sky > 0 && irradiated > quiet, Measure.of("blooms read", BLOOMS), Measure.of("kinds of compound without the radiation", quiet), Measure.of("kinds under it", irradiated));
}

void ladder(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    MaybeIndex!uint oxidizing = synthesisBy(Reaction.oxidize);
    world.check(oxidizing.exists && starterDoses.length > 0, "no lab reaction oxidizes, or no mod defines a compound to oxidize");
    if (!world.isFailed) {
        Synthesis lab = Synthesis(cast(ubyte) oxidizing.value);
        Molecule foot = starterDoses.ptr[0].molecule;
        Ladder rungs = ladderOf(foot);
        uint climbing = 0;
        foreach (index; 1 .. rungs.count) {
            if (rungOf(rungs.rungs[index]) > rungOf(rungs.rungs[index - 1])) {
                climbing += 1;
            }
        }
        Maybe!Molecule once = synthesized(foot, lab);
        Maybe!Molecule twice = synthesized(once.value, lab);
        Maybe!Molecule sea = synthesizedWith(once.value, lab, Oxidant.sea);
        uint highest = rungOf(rungs.rungs[rungs.count - 1]);
        world.claim(Topic.chemistry, "Beside Monu's sea every oxidation adds, so a compound climbs its ladder to the top; a lab's oxidizer moves it once and a second pass brings it back, so the rungs past the first are the sea's.", rungs.count > 2 && climbing == rungs.count - 1 && once.exists && twice.exists && rungOf(twice.value) == rungOf(foot) && sea.exists && rungOf(sea.value) > rungOf(once.value), Measure.of("rungs of the ladder", rungs.count), Measure.of("rungs that stand higher than the one before", climbing), Measure.of("polar pieces the compound starts with", rungOf(foot)), Measure.of("at the top", highest), Measure.of("after one pass at a lab", rungOf(once.value)), Measure.of("after two", rungOf(twice.value)));
    }
}

void threeMoons(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.check(starterDoses.length > 0, "no mod defines a compound to mark");
    if (!world.isFailed) {
        Molecule compound = starterDoses.ptr[0].molecule;
        keepCompound(world.game, compound, 0, 1);
        Flags!Mark two;
        two.set(Mark.grown);
        two.set(Mark.oxidised);
        mark(world.game, compound, two);
        bool early = world.game.noticed.has(insightNamed("ship:three-moon-compound").id);
        Flags!Mark last;
        last.set(Mark.finished);
        mark(world.game, compound, last);
        bool keyed = world.game.noticed.has(insightNamed("ship:three-moon-compound").id);
        world.claim(Topic.chemistry, "A compound that carries the marks of two of the three grounds is not yet the three-moon compound; with the third it is, and it is noticed.", !early && keyed, Measure.of("marks before the last", 2));
    }
}
