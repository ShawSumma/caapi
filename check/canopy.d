module check.canopy;

import core.stdc.math : acosf, tanhf;
import check.aiming : aimAt;
import check.claims : Measure, Topic, claim;
import climb = check.climb;
import check.crowns : Branch, Grown, branchWith, overFloor, positionOf;
import check.going : goTo;
import check.script : Script, degrees;
import walk = check.walk;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : PI, higherOf, lowerOf;
import base.units : Length;
import base.vector3 : Vec3, dot, magnitude, minus, scaled;
import client.sights : ensureSpot;
import common.character.controller : MovementMode, movedBy, wayTo;
import common.graph : Graph;
import common.material : Material;
import common.position : Position;
import common.worldgen.gravity : ensureGravityAt, ensureGravityKnown, gravityAt, nearestGround;
import common.worldgen.horospheres : HorosphereId, ROOT, ensurePlaneIn;
import common.worldgen.site : Spot, Turn;
import common.worldgen.structure : SiteFrame, nodeToNode, turnSite;
import common.worldgen.tags : KindTag;
import geometry.lorentz : Point;
import plugins.arbor.arbor : Fork, Joined, MOST_DECK;
import plugins.arbor.boughs : Climb, Course, Half, bridgeFloor, isStaired;
import plugins.arbor.plugin : arborScene;
import plugins.canopy.huts : HUT_AWAY;
import plugins.canopy.plan : Built, CANOPY, FLOOR_OVER, Perch, Use, builtFor;
import plugins.controls.keys : Key;
import plugins.session.game : RouteWaypoint;
import plugins.turtle.seat : Seat;

enum float STAND_OVER = 1.5f;
enum float BELOW_FEET = 1.2f;
enum double LOAD_SECONDS = 8;
enum int STOREYS = 6;
enum uint GENERATIONS = 3;

void loadAround(ref Script view) {
    view.live();
    view.wait(LOAD_SECONDS);
}

Position towerSpot(ref Script world, SiteFrame site, float x, float y, float z) {
    return world.game.world.graph.ensureSpot(world.game.world.graph.view.turnSite(site, Turn.pitchUp), Spot(x, y, z));
}

Maybe!Material materialAt(ref Script world, Position at) {
    world.game.generateWithin(at, Length(world.game.blockLength().value));
    return walk.generatedAt(world, at);
}

Maybe!Material underFeet(ref Script world) {
    return materialAt(world, world.game.world.graph.movedBy(world.game.characterState.position, gravityAt(world.game.world.graph, world.game.characterState.position).up.scaled(-BELOW_FEET * world.game.blockLength().value)));
}

void placeBeside(ref Script view, Position axis, Position toward, float away) {
    Maybe!(Vec3!float) way = view.game.world.graph.wayTo(axis, toward);
    view.mode(MovementMode.noclip);
    view.game.placeAt(view.game.world.graph.view.ensureNormalized(view.game.world.graph.movedBy(axis, way.value.scaled(tanhf(away) / magnitude(way.value)))), Length(0));
}

Grown inScene(ref Script world) {
    world.scene(arborScene(&world.content.places.arbor));
    walk.spawn(world);
    Maybe!Grown found = Grown.near(world);
    world.check(found.exists, "the great tree's scene has no tree");
    if (found.exists) {
        return found.value;
    } else {
        return Grown.init;
    }
}

void finish(ref Script view, ref Grown grown) {
    grown.release();
    loadAround(view);
    view.step();
}

Position overDeck(ref Script world, ref const Grown grown, int storey, double turn, double away, double over) {
    Branch deck = grown.deck(storey);
    Fork fork = grown.forkOf(deck);
    Perch perch = fork.perch(grown.crown.cell);
    return overFloor(world, perch, turn, away, over);
}

void seenFrom(int storey, double over, float aside, double turn, double toward)(ref Script view) {
    Grown grown = inScene(view);
    if (!view.isFailed) {
        int from = grown.lowest + storey;
        placeBeside(view, overDeck(view, grown, from, 0, 0, over), overDeck(view, grown, from, turn, 1, over), aside);
        aimAt(view, overDeck(view, grown, from, 0, 0, over + toward));
        finish(view, grown);
    }
}

enum float FOOT_ASIDE = 2.2f;
enum double FOOT_EYE = 10;

void fromLand(ref Script view) {
    Grown grown = inScene(view);
    if (!view.isFailed) {
        double down = grown.lowest * grown.crown.edge + FLOOR_OVER - FOOT_EYE;
        placeBeside(view, overDeck(view, grown, grown.lowest, 0, 0, -down), overDeck(view, grown, grown.lowest, 45, 1, -down), FOOT_ASIDE);
        aimAt(view, overDeck(view, grown, grown.lowest + 1, 0, 0, 0));
        finish(view, grown);
    }
}

enum double EYE_OVER = 5;
enum double WAY_SEEN_TURN = 70;
enum double WAY_SEEN_FROM = 15;
enum double PERCH_SEEN_FROM = 17;
enum double PERCH_SEEN_OVER = 8;

Use useOn(ref const Grown grown, ref const Branch branch) {
    Fork fork = grown.forkOf(branch);
    return fork.perch(grown.crown.cell).use;
}

void perchView(Use use)(ref Script view) {
    Grown grown = inScene(view);
    if (!view.isFailed) {
        Maybe!Branch found = branchWith!((ref const Grown tree, ref const Branch branch) => useOn(tree, branch) == use)(grown, STOREYS, GENERATIONS + 1);
        view.check(found.exists, "no fork of the scene's tree holds what is wanted");
        if (found.exists) {
            Fork fork = grown.forkOf(found.value);
            Perch perch = fork.perch(grown.crown.cell);
            view.mode(MovementMode.noclip);
            view.game.placeAt(overFloor(view, perch, perch.open + 50, PERCH_SEEN_FROM, PERCH_SEEN_OVER), Length(0));
            aimAt(view, overFloor(view, perch, perch.open, HUT_AWAY / 2, 1));
        }
        finish(view, grown);
    }
}

void deckView(ref Script view) {
    Grown grown = inScene(view);
    if (!view.isFailed) {
        Branch deck = grown.deck(grown.lowest);
        Fork fork = grown.forkOf(deck);
        Perch perch = fork.perch(grown.crown.cell);
        view.mode(MovementMode.noclip);
        view.game.placeAt(overFloor(view, perch, perch.open - 30, MOST_DECK + 5, PERCH_SEEN_OVER), Length(0));
        aimAt(view, overFloor(view, perch, 0, 0, 1));
        finish(view, grown);
    }
}

enum Way : ubyte {
    stair,
    vine,
    bridge,
}

struct Found {
    Joined joined;
    Way way;
}

Maybe!Found wayOf(ref const Grown grown, Way wanted) {
    Array!Branch branches = grown.branches(STOREYS, GENERATIONS);
    Maybe!Found found;
    size_t index = 0;
    while (index < branches.length && !found.exists) {
        Fork fork = grown.forkOf(branches.ptr[index]);
        foreach (ref joined; fork.joinings.limbs[0 .. fork.joinings.limbCount]) {
            Way way = Way.vine;
            if (isStaired(joined.course, joined.from, joined.to)) {
                way = Way.stair;
            }
            if (!found.exists && way == wanted && joined.half == Half.near) {
                found = Maybe!Found.of(Found(joined, way));
            }
        }
        if (!found.exists && wanted == Way.bridge && fork.joinings.bridgeCount > 0) {
            found = Maybe!Found.of(Found(fork.joinings.bridges[0], Way.bridge));
        }
        index += 1;
    }
    branches.release();
    return found;
}

void wayView(Way wanted, double looked = 0.5, double from = WAY_SEEN_FROM, double turn = WAY_SEEN_TURN)(ref Script view) {
    Grown grown = inScene(view);
    if (!view.isFailed) {
        Maybe!Found found = wayOf(grown, wanted);
        view.check(found.exists, "the scene's tree has no way of the kind wanted");
        if (found.exists) {
            const(Course)* course = &found.value.joined.course;
            Seat middle = Seat.upright(course.at(looked, course.altitudeAt(looked) + FLOOR_OVER));
            view.mode(MovementMode.noclip);
            view.game.placeAt(positionOf(view, middle.spot(turn, from, EYE_OVER)), Length(0));
            aimAt(view, positionOf(view, middle.spot(0, 0, 0)));
        }
        finish(view, grown);
    }
}

double floorAt(ref const Joined joined, Way way, double share) {
    const(Course)* course = &joined.course;
    double along = (share * course.run() - joined.from) / (course.run() - joined.from - joined.to);
    final switch (way) {
        case Way.stair:
        case Way.vine:
            return course.low + FLOOR_OVER + course.rise() * lowerOf(higherOf(along, 0.0), 1.0);
        case Way.bridge:
            return bridgeFloor(*course, along);
    }
}

enum uint WALK_STOPS = 16;
enum double STOP_OVER = 0.3;
enum float ARRIVED_BLOCKS = 4;

void walkWay(ref Script world, ref const Grown grown, Way way, string law) {
    Maybe!Found found = wayOf(grown, way);
    world.check(found.exists, "the scene's tree has no way of the kind wanted");
    if (found.exists) {
        Joined joined = found.value.joined;
        float block = world.game.blockLength().value;
        Array!Position stops;
        double begins = joined.from / joined.course.run();
        double ends = 1 - joined.to / joined.course.run();
        foreach (stop; 0 .. WALK_STOPS + 1) {
            double share = begins + (ends - begins) * stop / WALK_STOPS;
            stops.append(positionOf(world, joined.course.at(share, floorAt(joined, way, share) + STOP_OVER)));
        }
        world.game.placeAt(stops.ptr[0], Length(2 * block));
        world.wait(walk.LANDING_SECONDS);
        bool started = world.isOnGround();
        RouteWaypoint first = climb.waypointTo(world, stops.ptr[1]);
        size_t reached = climb.followPath(world, stops.slice()[1 .. $]);
        world.wait(walk.SETTLE_SECONDS);
        RouteWaypoint left = climb.waypointTo(world, stops.ptr[WALK_STOPS]);
        world.claim(Topic.structures, law, started && reached == WALK_STOPS && world.isOnGround() && left.horizontal.value < ARRIVED_BLOCKS * block, Measure.of("stops along it", WALK_STOPS), Measure.of("reached", reached), Measure.of("blocks up", joined.course.rise()), Measure.of("blocks along", joined.course.run()), Measure.of("blocks left", left.horizontal.value / block), Measure.of("blocks from the next stop", climb.waypointTo(world, stops.ptr[lowerOf(reached + 1, cast(size_t) WALK_STOPS)]).horizontal.value / block), Measure.of("blocks under it", climb.waypointTo(world, stops.ptr[lowerOf(reached + 1, cast(size_t) WALK_STOPS)]).rise.value / block), Measure.of("faces", walk.nameOf(world, world.targetMaterial())), Measure.of("started on a floor", started), Measure.of("blocks from the first stop", first.horizontal.value / block), Measure.of("blocks up to it", first.rise.value / block),Measure.of("stands on", walk.nameOf(world, underFeet(world))));
        stops.release();
    }
}

void walkLimb(ref Script world) {
    Grown grown = inScene(world);
    if (!world.isFailed) {
        walkWay(world, grown, Way.stair, "Steps are cut along a great tree's gentler limbs: a body walks up them from one fork to the next.");
        grown.release();
    }
}

void crossBridge(ref Script world) {
    Grown grown = inScene(world);
    if (!world.isFailed) {
        walkWay(world, grown, Way.bridge, "Bridges join forks of a great tree that no limb joins: a body walks over one from fork to fork.");
        grown.release();
    }
}

enum double MOST_CLIMB_SECONDS = 60;
enum double OFF_VINE_SECONDS = 3;
enum double AHEAD_CELLS = 2;
enum float ON_VINE = 0.01f;

void climbLimb(ref Script world) {
    Grown grown = inScene(world);
    if (!world.isFailed) {
        Maybe!Found found = wayOf(grown, Way.vine);
        world.check(found.exists, "the scene's tree has no steep limb");
        if (found.exists) {
            Joined joined = found.value.joined;
            Climb vine = Climb.of(joined.course, joined.thick);
            float block = world.game.blockLength().value;
            double top = joined.course.rise() + FLOOR_OVER;
            world.game.placeAt(positionOf(world, vine.at(FLOOR_OVER + 1)), Length(0));
            double climbed = 0;
            double height = FLOOR_OVER;
            double low = world.altitude().value;
            world.hold(Key.jump);
            while (!world.isFailed && height < top + 1 && climbed < MOST_CLIMB_SECONDS) {
                RouteWaypoint beside = climb.waypointTo(world, positionOf(world, vine.at(lowerOf(height + AHEAD_CELLS, top + 1))));
                world.release(Key.forward);
                if (beside.horizontal.value > ON_VINE) {
                    world.look(beside.yaw, degrees(0));
                    world.hold(Key.forward);
                }
                world.step();
                climbed += world.timestep.value;
                height = FLOOR_OVER + 1 + (world.altitude().value - low) / block;
            }
            world.release(Key.jump, Key.forward);
            Position floor = positionOf(world, joined.course.at(1, joined.course.high + FLOOR_OVER + 1));
            world.look(climb.waypointTo(world, floor).yaw, degrees(0));
            world.hold(Key.forward);
            double stepping = 0;
            while (!world.isFailed && (climb.isHolding(world) || !world.isOnGround()) && stepping < OFF_VINE_SECONDS) {
                world.step();
                stepping += world.timestep.value;
            }
            world.release(Key.forward);
            world.wait(walk.SETTLE_SECONDS);
            world.claim(Topic.structures, "A vine runs along a great tree's steeper limbs: a body that holds it climbs from one fork to the next and steps off onto its floor.", world.isOnGround() && !climb.isHolding(world) && height >= top, Measure.of("blocks to climb", joined.course.rise()), Measure.of("blocks climbed", height - FLOOR_OVER), Measure.of("seconds", climbed), Measure.of("faces", walk.nameOf(world, world.targetMaterial())), Measure.of("stands on", walk.nameOf(world, underFeet(world))));
        }
        grown.release();
    }
}

enum float PULL_ASIDE = 2.5f;
enum uint PULL_STEPS = 60;
enum float MOST_PULL_OFF = 0.01f;

void oneDown(ref Script world) {
    Grown grown = inScene(world);
    if (!world.isFailed) {
        float off = 0;
        float weakest = 1;
        uint looked = 0;
        foreach (storey; 0 .. STOREYS) {
            Position axis = overDeck(world, grown, grown.lowest + storey, 0, 0, 0);
            Position toward = overDeck(world, grown, grown.lowest + storey, 45, 1, 0);
            Vec3!float way = world.game.world.graph.wayTo(axis, toward).value;
            foreach (step; 0 .. PULL_STEPS) {
                Position at = world.game.world.graph.view.ensureNormalized(world.game.world.graph.movedBy(axis, way.scaled(tanhf(PULL_ASIDE * step / PULL_STEPS) / magnitude(way))));
                auto pull = world.game.world.graph.ensureGravityAt(at);
                Vec3!float land = world.game.world.graph.view.ensurePlaneIn(ROOT, world.game.world.graph.slotOf(at.node).value).upAt(at.local);
                off = higherOf(off, acosf(lowerOf(pull.up.dot(land), 1.0f)));
                weakest = lowerOf(weakest, pull.strength);
                looked += 1;
            }
        }
        world.claim(Topic.structures, "A great tree has no pull of its own: from its trunk out past its crown, at every height, down is the way down to the land it stands on and a body weighs what it does there.", off < MOST_PULL_OFF && weakest > 1 - MOST_PULL_OFF, Measure.of("places looked at", looked), Measure.of("most degrees off the land's down", off * 180 / PI), Measure.of("least pull", weakest));
        grown.release();
    }
}

enum double DOWN_TURN = 45;
enum uint DOWN_TURNS = 8;
enum float WORLDS_STRIDE = 0.1f;
enum uint WORLDS_STEPS = 100;
enum float LEAST_TURNED = 0.05f;

void downInWorlds(ref Script world) {
    goToCanopy(world);
    Maybe!Grown found = Grown.near(world);
    world.check(found.exists, "no great tree stands where its canopy is");
    if (found.exists) {
        Grown grown = found.value;
        Graph* graph = &world.game.world.graph;
        uint looked = 0;
        uint turned = 0;
        uint unexplained = 0;
        float nearest = float.infinity;
        float most = 0;
        KindTag toward;
        foreach (storey; 0 .. STOREYS) {
            Position axis = overDeck(world, grown, grown.lowest + storey, 0, 0, EYE_OVER);
            (*graph).ensureGravityKnown(axis);
            HorosphereId land = nearestGround(*graph, graph.slotOf(axis.node).value, axis.local * Point!float.origin()).horosphere;
            foreach (turn; 0 .. DOWN_TURNS) {
                Vec3!float way = (*graph).wayTo(axis, overDeck(world, grown, grown.lowest + storey, turn * DOWN_TURN, 1, EYE_OVER)).value;
                Position at = axis;
                foreach (step; 0 .. WORLDS_STEPS) {
                    float aside = WORLDS_STRIDE * (step + 1);
                    at = graph.view.ensureNormalized((*graph).movedBy(at, way.scaled(tanhf(WORLDS_STRIDE) / magnitude(way))));
                    Vec3!float up = (*graph).ensureGravityAt(at).up;
                    uint slot = graph.slotOf(at.node).value;
                    float off = acosf(lowerOf(up.dot(graph.view.ensurePlaneIn(land, slot).upAt(at.local)), 1.0f));
                    looked += 1;
                    if (off > LEAST_TURNED) {
                        turned += 1;
                        most = higherOf(most, off);
                        HorosphereId other = nearestGround(*graph, slot, at.local * Point!float.origin()).horosphere;
                        if (other == land) {
                            unexplained += 1;
                        } else if (aside < nearest) {
                            nearest = aside;
                            toward = graph.horospheres.tagOf(other);
                        }
                    }
                }
            }
        }
        world.claim(Topic.structures, "A great tree of Worlds has no pull of its own either: ten units out from its trunk, on eight sides and at six heights, down is the land's wherever no other ground is nearer.", looked > 0 && unexplained == 0, Measure.of("places looked at", looked), Measure.of("where down turned", turned), Measure.of("with the land still nearest", unexplained), Measure.of("nearest of them to the trunk", nearest), Measure.of("kind of ground there", toward.bits), Measure.of("most degrees", most * 180 / PI));
        grown.release();
    }
}

enum float MOST_HALVES_APART = 0.1f;

float blocksApart(ref Script world, Position one, Position other) {
    const(Graph)* graph = &world.game.world.graph;
    Point!float there = graph.ownView.nodeToNode(graph.slotOf(other.node).value, graph.slotOf(one.node).value) * other.local * Point!float.origin();
    return there.distance(one.local * Point!float.origin()) / world.game.blockLength().value;
}

void halvesMeet(ref Script world) {
    Grown grown = inScene(world);
    if (!world.isFailed) {
        uint met = 0;
        float limbs = 0;
        Array!Branch found = grown.branches(STOREYS, GENERATIONS);
        foreach (ref branch; found.slice()) {
            Fork fork = grown.forkOf(branch);
            Array!Branch above;
            grown.addAbove(branch, above);
            foreach (ref upper; above.slice()) {
                Fork far = grown.forkOf(upper);
                float least = float.infinity;
                foreach (ref joined; fork.joinings.limbs[0 .. fork.joinings.limbCount]) {
                    foreach (ref other; far.joinings.limbs[0 .. far.joinings.limbCount]) {
                        if (joined.half == Half.near && other.half == Half.far) {
                            least = lowerOf(least, blocksApart(world, positionOf(world, joined.course.on(0.5)), positionOf(world, other.course.on(0.5))));
                        }
                    }
                }
                met += 1;
                limbs = higherOf(limbs, least);
            }
            above.release();
        }
        found.release();
        world.claim(Topic.structures, "The two forks a limb of a great tree joins lay it as one: halfway along it the half each lays is at the same place.", met > 0 && limbs < MOST_HALVES_APART, Measure.of("limbs", met), Measure.of("most blocks apart", limbs));
        grown.release();
    }
}

enum int HIGH_STOREY = 12;
enum uint MOST_GENERATIONS = 9;

void goesOn(ref Script world) {
    Grown grown = inScene(world);
    if (!world.isFailed) {
        uint[MOST_GENERATIONS + 1] counts;
        double widest = 0;
        double wide = 0;
        Array!Branch found = grown.branches(2, MOST_GENERATIONS);
        foreach (ref branch; found.slice()) {
            counts[branch.life.generation] += 1;
            double aside = branch.at.openPen().fromFoot();
            widest = higherOf(widest, aside);
            if (branch.life.generation <= GENERATIONS) {
                wide = higherOf(wide, aside);
            }
        }
        found.release();
        uint high = 0;
        foreach (storey; HIGH_STOREY .. HIGH_STOREY + 4) {
            Array!Branch above;
            Branch deck = grown.deck(grown.lowest + storey);
            grown.addAbove(deck, above);
            high += above.length;
            above.release();
        }
        world.claim(Topic.structures, "A great tree's limbs go on without end: those of two storeys alone still fork nine forks out, more of them than three forks out, and reach farther from the trunk. New limbs leave the trunk as high as anyone looks.", counts[MOST_GENERATIONS] > counts[GENERATIONS] && widest > wide && high > 0, Measure.of("limbs one fork out", counts[1]), Measure.of("three forks out", counts[GENERATIONS]), Measure.of("nine forks out", counts[MOST_GENERATIONS]), Measure.of("blocks from the trunk three forks out", wide), Measure.of("nine forks out", widest), Measure.of("limbs leaving four storeys far up", high));
        grown.release();
    }
}

void census(ref Script world) {
    Grown grown = inScene(world);
    if (!world.isFailed) {
        uint[Built.max + 1] built;
        uint bridges = 0;
        uint stairs = 0;
        uint vines = 0;
        Array!Branch found = grown.branches(STOREYS, GENERATIONS);
        foreach (ref branch; found.slice()) {
            if (!branch.life.isTrunk) {
                built[builtFor(useOn(grown, branch))] += 1;
            }
            Fork fork = grown.forkOf(branch);
            bridges += fork.joinings.bridgeCount;
            foreach (ref joined; fork.joinings.limbs[0 .. fork.joinings.limbCount]) {
                if (joined.half == Half.near && isStaired(joined.course, joined.from, joined.to)) {
                    stairs += 1;
                } else if (joined.half == Half.near) {
                    vines += 1;
                }
            }
        }
        found.release();
        world.claim(Topic.structures, "A great tree is lived in: within three forks of its first six decks there are huts, open platforms and gardens, limbs with steps and limbs with vines, and bridges.", built[Built.hut] > 0 && built[Built.platform] > 0 && built[Built.earth] > 0 && stairs > 0 && vines > 0 && bridges > 0, Measure.of("huts", built[Built.hut]), Measure.of("platforms", built[Built.platform]), Measure.of("gardens", built[Built.earth]), Measure.of("bare forks", built[Built.fork]), Measure.of("limbs with steps", stairs), Measure.of("limbs with vines", vines), Measure.of("ends of bridges", bridges));
        grown.release();
    }
}

void asideInWorlds(int storey, float aside)(ref Script view) {
    goToCanopy(view);
    if (!view.isFailed) {
        Maybe!Grown found = Grown.near(view);
        view.check(found.exists, "no great tree stands where its canopy is");
        if (found.exists) {
            Grown grown = found.value;
            Position axis = overDeck(view, grown, grown.lowest + storey, 0, 0, EYE_OVER);
            placeBeside(view, axis, overDeck(view, grown, grown.lowest + storey, 45, 1, EYE_OVER), aside);
            aimAt(view, axis);
            finish(view, grown);
        }
    }
}

void goToCanopy(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    goTo(world, CANOPY);
}

void inWorlds(ref Script view) {
    goToCanopy(view);
    if (!view.isFailed) {
        view.wait(walk.LANDING_SECONDS);
        loadAround(view);
        view.step();
    }
}
