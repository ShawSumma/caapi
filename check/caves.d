module check.caves;

import core.stdc.math : ceil, fabs;
import check.cavewalks : CaveCell, CaveCount, Cover, Ledges, UPPER_CAVES, WALKED_CAVES, WalkCount, WalkReach, WalkSpread, cellFloor, countCaves, countWalks, isOpenCell, isRoofed, overOf, standingUnder, walkFrom;
import check.claims : Measure, Place, Topic, Trip, claim, passage;
import climb = check.climb;
import check.drains : drainWorld;
import grounds = check.grounds;
import check.scenes : twoEdgesWorld, wayInWorld;
import check.script : Script, StepHook, degrees;
import walk = check.walk : apartOn, solidCellsAt, standAt;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import base.units : Length;
import base.vector3 : Vec3, scaled;
import common.character.controller : MovementMode, movedBy;
import common.graph : Graph;
import common.material : Material;
import common.node : ChunkSlot, ChunkState;
import common.position : Position;
import common.worldgen.blueprint : RouteStop;
import common.worldgen.climatehere : ensurePlaneHeight, ensureUndersideAt;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.horospheres : ROOT, edgeOf, ensureReliefAt;
import common.worldgen.site : SitePart, Turn;
import common.worldgen.structure : SiteFrame, edgeCells, edgeSitesOf, ensureSiteHash, forwarded, moveToLevel, rootSite, turnSite;
import common.worldgen.world : Choices, World;
import geometry.honeycomb : CORNER_COUNT;
import plugins.backrooms.plugin : backroomsWorld;
import plugins.caves.plugin : addCaveScenes, cavesWorld;
import plugins.caves.tables : GALLERY_DEPTH, GALLERY_GRADE, GALLERY_SALT, ROCK_MARGIN;
import plugins.city.plugin : cityWorld;
import plugins.controls.keys : Key;
import plugins.session.game : RouteWaypoint;
import plugins.turtle.turtle : roll;
import plugins.vaults.plugin : vaultsWorld;

enum CaveScene : uint {
    underground,
    mouth,
    wellStair,
}

enum MouthKind : ubyte {
    sinkhole,
    tunnel,
}

enum Over : ubyte {
    city,
    backrooms,
    vaults,
}

World sceneOf(ref const Script world, CaveScene which) {
    Array!World scenes;
    scenes.addCaveScenes(&world.content.places.caves);
    World chosen = scenes.ptr[which];
    scenes.release();
    return chosen;
}

void enterCaves(ref Script world) {
    world.scene(cavesWorld(&world.content.places.caves));
}

void enterOver(ref Script world, Over over) {
    final switch (over) {
        case Over.city:
            world.scene(cityWorld(&world.content.places.city));
            break;
        case Over.backrooms:
            world.scene(backroomsWorld(&world.content.places.backroomsWorld));
            break;
        case Over.vaults:
            world.scene(vaultsWorld(&world.content.places.vaultsWorld));
            break;
    }
}

Material stairUnder(ref const Script world, Over over) {
    final switch (over) {
        case Over.city:
            return world.base.limeBrick;
        case Over.backrooms:
            return world.base.concrete;
        case Over.vaults:
            return world.base.marble;
    }
}

enum int WAY_DOWN_DECK_LOW = -6;
enum int WAY_DOWN_DECK_HIGH = 5;
enum uint WAY_DOWN_LEAST_DECK = 72;
enum uint WAY_DOWN_MOST_SITES = 600;
enum float WAY_DOWN_DEEPEST_EDGES = 5;

uint deckCellsAt(ref Script world, SiteFrame up, int z) {
    world.game.generateWithin(walk.cellPosition(world, up, 0, 0, z), Length(walk.TREAD_REACH_CELLS * 2 * world.game.blockLength().value));
    uint found = 0;
    foreach (x; WAY_DOWN_DECK_LOW .. WAY_DOWN_DECK_HIGH + 1) {
        foreach (y; WAY_DOWN_DECK_LOW .. WAY_DOWN_DECK_HIGH + 1) {
            if (walk.isOf(walk.generatedAt(world, walk.cellPosition(world, up, x, y, z)), world.base.sprucePlanks)) {
                found += 1;
            }
        }
    }
    return found;
}

void structureWayDown(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    int cells = edgeCells(graph.layout.dimension);
    SiteFrame[walk.MOST_PORT_SITES] sites;
    sites[0] = rootSite(graph.anchorSlot);
    size_t count = 1;
    size_t next = 0;
    uint deck = 0;
    float crust = 0;
    while (deck < WAY_DOWN_LEAST_DECK && next < count && next < WAY_DOWN_MOST_SITES) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        crust = graph.view.ensureUndersideAt(ROOT, walk.ensureVertex(*graph, site)) / graph.view.edgeOf();
        if (crust < WAY_DOWN_DEEPEST_EDGES) {
            deck = deckCellsAt(world, graph.view.turnSite(site, Turn.pitchUp), -cast(int) ceil(crust) * cells);
        }
        if (count + 3 <= walk.MOST_PORT_SITES) {
            SiteFrame ahead = forwarded(site, 1);
            sites[count] = ahead;
            sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
            sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
            count += 3;
        }
    }
    world.claim(Topic.structures, "Under the default world a way down from the caves, a drain or a well, comes out where the rock ends: under one of the ground vertices nearest spawn, the first vertex past the rock's underside carries a deck of their wood.", deck >= WAY_DOWN_LEAST_DECK, Measure.of("ground vertices searched", next), Measure.of("deck cells of the wood found", deck), Measure.of("rock ends this many edges down there", crust));
}

enum float GALLERY_SEARCH = 1.2f;
enum float GALLERY_LOOK_CELLS = 2;

bool isGalleryEnd(ref Graph graph, Position at) {
    float edge = graph.view.edgeOf();
    double depth = -graph.view.ensurePlaneHeight(ROOT, at) / edge;
    double crust = graph.view.ensureUndersideAt(ROOT, at) / edge;
    return depth >= GALLERY_DEPTH && depth <= crust - ROCK_MARGIN;
}

void structureGallery(ref Script world) {
    world.defaultWorld();
    Maybe!Position deep = grounds.ensureUnderGround(world, grounds.Beneath.rock);
    world.check(deep.exists, "found no place under the default world's ground still in rock");
    if (!world.isFailed) {
        world.game.generateWithin(deep.value, Length(GALLERY_SEARCH));
        Graph* graph = &world.game.world.graph;
        float edge = graph.view.edgeOf();
        int cells = edgeCells(graph.layout.dimension);
        uint galleries = 0;
        uint hollow = 0;
        foreach (slot; 0 .. graph.slotCount) {
            if (graph.nodeAt(slot).hasState) {
                foreach (site; graph.view.edgeSitesOf(slot)) {
                    if (roll(graph.view.ensureSiteHash(site, SitePart.line), GALLERY_SALT) < world.content.places.caves.tuning.galleryOdds) {
                        Position near = walk.columnPosition(world, site, 0, 0, 0);
                        Position far = walk.columnPosition(world, site, 0, 0, cells);
                        float rise = graph.view.ensurePlaneHeight(ROOT, far) - graph.view.ensurePlaneHeight(ROOT, near);
                        Position line = walk.columnPosition(world, site, 0, 0, cells / 2 + 0.5f);
                        if (fabs(rise) < GALLERY_GRADE * edge && isGalleryEnd(*graph, near) && isGalleryEnd(*graph, far) && walk.generatedAt(world, line).exists) {
                            Position middle = graph.ensureNormalized((*graph).movedBy(line, (*graph).ensureGravityAt(line).up.scaled(GALLERY_LOOK_CELLS * world.game.blockLength().value)));
                            Maybe!Material held = walk.generatedAt(world, middle);
                            if (held.exists) {
                                galleries += 1;
                                if (held.value == Material.none) {
                                    hollow += 1;
                                }
                            }
                        }
                    }
                }
            }
        }
        world.claim(Topic.structures, "Under the default world a line of edges that rolls a gallery is a tunnel through the rock: on every such edge deep inside the rock near spawn, there is air over the middle of the edge, where a body walks.", galleries > 0 && hollow == galleries, Measure.of("gallery edges found", galleries), Measure.of("hollow at the middle", hollow));
    }
}

enum float FORCED_ROUTE_BELOW_EDGES = 0.5f;
enum float FORCED_ROUTE_SLACK_EDGES = 0.5f;
enum size_t LEAST_FORCED_STOPS = 3;
enum size_t DRAIN_VIEW_AHEAD = 3;

Array!Position drainPath(ref Script world) {
    world.scene(drainWorld(&world.content.places.worlds));
    Graph* graph = &world.game.world.graph;
    Array!Position path;
    foreach (stop; graph.structures.blueprint.route.slice()) {
        Position at = walk.columnPosition(world, stop.site, stop.spot.x, stop.spot.y, stop.spot.z);
        if (graph.view.ensurePlaneHeight(ROOT, at) < -FORCED_ROUTE_BELOW_EDGES * graph.view.edgeOf()) {
            path.append(at);
        }
    }
    return path;
}

void drainPathView(ref Script view) {
    Array!Position path = drainPath(view);
    size_t halfway = path.length / 2;
    standAt(view, path.ptr[halfway]);
    view.look(climb.waypointTo(view, path.ptr[halfway + DRAIN_VIEW_AHEAD]).yaw, degrees(0));
    view.step();
    path.release();
}

void structureForcedRoute(ref Script world) {
    Array!Position path = drainPath(world);
    Graph* graph = &world.game.world.graph;
    float edge = graph.view.edgeOf();
    world.check(path.length >= LEAST_FORCED_STOPS, "the route has %zu stops under the ground, too few for a route down through its caves", path.length);
    if (!world.isFailed) {
        size_t walked = path.length - 2;
        standAt(world, path.ptr[0]);
        size_t reached = climb.followPath(world, path.slice()[0 .. walked]);
        tellShort(world, path.slice()[0 .. walked], reached);
        world.claim(Topic.structures, "The drain route can be walked: from the first passage under the sinkhole the character gets to every stop short of the chute by its own steps and jumps.", reached == walked, Measure.of("stops to walk", walked), Measure.of("stops reached", reached));
        world.mode(MovementMode.noclip);
        world.game.placeAt(path.ptr[walked], Length(0));
        world.mode(MovementMode.walk);
        world.wait(walk.LANDING_SECONDS + walk.SETTLE_SECONDS);
        Position at = world.game.characterState.position;
        float depth = -graph.view.ensurePlaneHeight(ROOT, at);
        float underside = graph.view.ensureUndersideAt(ROOT, at);
        bool landed = world.isOnGround() && fabs(depth - underside) < FORCED_ROUTE_SLACK_EDGES * edge;
        world.claim(Topic.structures, "In a world laid as the default one is, a way leads from a sinkhole's chamber down through its caves to a drain: a body let go at the top of that drain's chute falls through it and stands where the rock ends, within half an edge of the underside.", landed, Measure.of("stops under the ground", path.length), Measure.of("standing on", walk.nameOf(world, walk.lookBelow(world))), Measure.of("depth in edges", depth / edge), Measure.of("underside there in edges", underside / edge));
        world.passage(Place.caves, Place.underRock, Trip.fell, landed);
    }
    path.release();
}

uint placesOf(ref Script world, Position from, Material material) {
    if (walk.nearestAround(world, from, material).exists) {
        return 1;
    } else {
        return 0;
    }
}

struct StackLook {
    float edges;
    Material own;
    Material open;
}

StackLook stackLookOf(ref const Script world, Over over) {
    final switch (over) {
        case Over.city:
            return StackLook(2.85f, world.content.laid.caves.fluorite, world.base.siltyLoam);
        case Over.backrooms:
            return StackLook(3.85f, world.base.lava, world.base.glass);
        case Over.vaults:
            return StackLook(2.85f, world.base.ferricSandstone, world.base.siltyLoam);
    }
}

void caveStack(Over over, string law)(ref Script world) {
    enterOver(world, over);
    Maybe!Position port = grounds.ensurePort(world);
    world.check(port.exists, "found no port among the vertices nearest the world's root");
    if (!world.isFailed) {
        StackLook look = stackLookOf(world, over);
        world.mode(MovementMode.noclip);
        world.game.placeAt(port.value, Length(-look.edges * world.game.world.graph.view.edgeOf()));
        Position chamber = world.game.characterState.position;
        uint found = placesOf(world, chamber, look.own);
        uint other = placesOf(world, chamber, look.open);
        world.claim(Topic.structures, law, found == 1 && other == 0, Measure.of("edges down the well", look.edges), Measure.of("its own material", walk.nameOf(world, Maybe!Material.of(look.own))), Measure.of("found within reach", found), Measure.of("the open caves' material", walk.nameOf(world, Maybe!Material.of(look.open))), Measure.of("found within reach of it", other));
    }
}

enum float NETWORK_RADIUS = 2.5f;
enum double MOST_OF_THE_CAVES = 0.8;

void structureCaveNetwork(ref Script world) {
    enterCaves(world);
    world.game.generateWithin(Position.origin(), Length(NETWORK_RADIUS));
    CaveCount root = countCaves(world.game.world.graph, UPPER_CAVES);
    world.claim(Topic.structures, "Within 2.5 units of the caves world's root, most of the cave air in a band of rock under the ground is one connected space.", root.largestShare() > MOST_OF_THE_CAVES, Measure.of("separate spaces", root.spaces), Measure.of("cells of cave air", root.cells), Measure.of("in the largest space", root.largest), Measure.of("its share", root.largestShare()));
}

enum float CAVE_WALK_RADIUS = 2.5f;
enum double LEAST_JOINED_FLOOR = 0.5;
enum float LEAST_CAVE_WALK_DEPTH = 2.5f;

void structureCaveWalk(ref Script world) {
    enterCaves(world);
    world.game.generateWithin(Position.origin(), Length(CAVE_WALK_RADIUS));
    Graph* graph = &world.game.world.graph;
    size_t stops = graph.structures.blueprint.route.length;
    RouteStop turn = graph.structures.blueprint.route.ptr[stops / 2 - 2];
    standAt(world, walk.columnPosition(world, turn.site, turn.spot.x, turn.spot.y, turn.spot.z));
    Maybe!CaveCell start = (*graph).standingUnder(world.game.characterState.position);
    world.check(start.exists, "no floor where the entrance's route ends under the ground");
    if (!world.isFailed) {
        WalkCount all = countWalks(*graph, WALKED_CAVES, Cover.roofed);
        WalkSpread spread;
        WalkReach reach = walkFrom(*graph, start.value, WALKED_CAVES, Ledges.taken, spread);
        double share = cast(double) reach.scored / higherOf(all.cells, cast(size_t) 1);
        world.claim(Topic.structures, "By the walk measure, which steps and drops up to two cells within the jump height with two cells of headroom, the floor joined to the passage at the foot of the entrance is more than half of the roofed cave floor within 1.6 units of the caves world's root, and runs more than two and a half edges down.", share > LEAST_JOINED_FLOOR && reach.deepest > LEAST_CAVE_WALK_DEPTH, Measure.of("separate walkable floors", all.spaces), Measure.of("roofed cave floor cells", all.cells), Measure.of("reached on foot from the entrance", reach.cells), Measure.of("its share", share), Measure.of("edges down it reaches", reach.deepest));
        spread.release();
    }
}

void structureCaveFloor(ref Script world) {
    world.defaultWorld();
    world.game.generateWithin(Position.origin(), Length(CAVE_WALK_RADIUS));
    WalkCount count = countWalks(world.game.world.graph, WALKED_CAVES, Cover.roofed);
    world.claim(Topic.structures, "By the same walk measure, one connected floor under the default world's ground holds more than half of all the roofed cave floor within 1.6 units of spawn.", count.largestShare() > LEAST_JOINED_FLOOR, Measure.of("separate walkable floors", count.spaces), Measure.of("roofed cave floor cells", count.cells), Measure.of("in the largest", count.largest), Measure.of("its share", count.largestShare()), Measure.of("edges down it reaches", count.largestDeepest));
}

enum float LEAST_MOUTH_DESCENT = 0.75f;
enum float MOUTH_HOME_TOLERANCE = 0.12f;

void tellShort(ref Script world, const(Position)[] stops, size_t reached) {
    if (reached < stops.length) {
        RouteWaypoint short_ = climb.waypointTo(world, stops[reached]);
        const(char)[] below = walk.nameOf(world, walk.lookBelow(world));
        const(char)[] ahead = walk.nameOf(world, world.targetMaterial());
        world.fail("stopped at stop %zu of %zu, %.4f away and %.4f up, altitude %.3f, on %.*s facing %.*s", reached, stops.length, short_.horizontal.value, short_.rise.value, world.altitude().value, cast(int) below.length, below.ptr, cast(int) ahead.length, ahead.ptr);
    }
}

void caveMouth(MouthKind kind, string law)(ref Script world) {
    Choices choices;
    choices.picked[0] = kind;
    world.scene(sceneOf(world, CaveScene.mouth), choices);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing outside the entrance");
    float start = world.altitude().value;
    float lowest = start;
    world.onStep(StepHook(&lowestHook, &lowest));
    Graph* graph = &world.game.world.graph;
    Array!Position stops;
    foreach (stop; graph.structures.blueprint.route.slice()) {
        stops.append(walk.columnPosition(world, stop.site, stop.spot.x, stop.spot.y, stop.spot.z));
    }
    size_t reached = climb.followPath(world, stops.slice());
    tellShort(world, stops.slice(), reached);
    world.wait(walk.SETTLE_SECONDS);
    world.onStep(StepHook.init);
    float edge = graph.view.edgeOf();
    world.claim(Topic.structures, law, reached == stops.length && world.isOnGround() && (start - lowest) / edge >= LEAST_MOUTH_DESCENT && fabs(world.altitude().value - start) < MOUTH_HOME_TOLERANCE, Measure.of("stops reached", reached), Measure.of("stops", stops.length), Measure.of("edges gone down", (start - lowest) / edge), Measure.of("came back this far off in height", fabs(world.altitude().value - start)));
    stops.release();
}

void structureTwoEdges(ref Script world) {
    world.scene(twoEdgesWorld(&world.content.game.base));
    world.step();
    Position here = world.game.characterState.position;
    Material[2] marks = [world.base.limestone, world.base.firedBrick];
    uint found = 0;
    foreach (mark; marks) {
        found += placesOf(world, here, mark);
    }
    world.claim(Topic.structures, "A world may give the engine more than one edge tile, and each of them runs: on a rig with two, each marks the start of the edges near spawn with its own stone.", found == marks.length, Measure.of("edge tiles", marks.length), Measure.of("marks found near spawn", found));
}

enum float SKIN_REACH = 1.6f;
enum uint SKIN_VERTICES = 243;

bool isTopCaveFloor(ref Script world, Material held) {
    return held == world.base.iceSlush || held == world.base.caveGrass;
}

enum float MOUTH_NEAR = 1.0f;

bool isUnderMouth(ref Script world, Position floor) {
    bool under = false;
    foreach (material; [world.base.gravel, world.base.limestone]) {
        Maybe!Position found = walk.nearestAround(world, floor, material);
        under = under || (found.exists && apartOn(world, floor, found.value) < MOUTH_NEAR);
    }
    return under;
}

SiteFrame lowestGroundNear(ref Script world, uint wanted) {
    Graph* graph = &world.game.world.graph;
    SiteFrame[walk.MOST_PORT_SITES] sites;
    sites[0] = graph.view.moveToLevel(rootSite(graph.anchorSlot), 0);
    size_t count = 1;
    size_t next = 0;
    Array!ulong seen;
    SiteFrame lowest = sites[0];
    float least = float.infinity;
    while (seen.length < wanted && next < count) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        ulong hash = graph.view.ensureSiteHash(site, SitePart.vertex);
        size_t index = 0;
        while (index < seen.length && seen.ptr[index] != hash) {
            index += 1;
        }
        if (index == seen.length) {
            seen.append(hash);
            float relief = graph.view.ensureReliefAt(site, ROOT);
            if (relief < least) {
                least = relief;
                lowest = site;
            }
            if (count + 3 <= sites.length) {
                SiteFrame ahead = forwarded(site, 1);
                sites[count] = ahead;
                sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
                sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
                count += 3;
            }
        }
    }
    seen.release();
    return lowest;
}

struct OpenFloors {
    uint floors;
    uint mouthed;
    Array!Position open;

    void release() {
        open.release();
    }
}

OpenFloors exposedUnder(ref Script world, SiteFrame valley) {
    world.game.generateWithin(walk.columnPosition(world, valley, 0, 0, 0), Length(SKIN_REACH));
    Graph* graph = &world.game.world.graph;
    ubyte dimension = graph.layout.dimension;
    OpenFloors found;
    Array!Position exposed;
    foreach (index; 0 .. cast(size_t) graph.slotCount * CORNER_COUNT) {
        ChunkSlot slot = ChunkSlot.fromIndex(index);
        if (graph.chunks.at(slot).state == ChunkState.populated && graph.nodeAt(slot.slot).hasState && !graph.chunks.at(slot).voxels.isUniform()) {
            foreach (cell; 0 .. dimension * dimension * dimension) {
                if (isTopCaveFloor(world, graph.chunks.at(slot).voxels.at(cell))) {
                    CaveCell at = CaveCell(slot, Vec3!int(cell % dimension, cell / dimension % dimension, cell / (dimension * dimension)));
                    Maybe!CaveCell above = (*graph).overOf(at);
                    if (above.exists && (*graph).isOpenCell(above.value)) {
                        found.floors += 1;
                        if (!(*graph).isRoofed(above.value)) {
                            exposed.append((*graph).cellFloor(at));
                        }
                    }
                }
            }
        }
    }
    foreach (floor; exposed.slice()) {
        if (isUnderMouth(world, floor)) {
            found.mouthed += 1;
        } else {
            found.open.append(floor);
        }
    }
    exposed.release();
    return found;
}

void cavesSkin(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    SiteFrame valley = lowestGroundNear(world, SKIN_VERTICES);
    OpenFloors found = exposedUnder(world, valley);
    world.claim(Topic.structures, "Caves keep their roof under the ground: around the lowest ground near the default world's start, no floor of the upper caves lies open to the sky except under the mouth of an entrance.", found.floors > 0 && found.open.length == 0, Measure.of("relief of that ground", world.game.world.graph.view.ensureReliefAt(valley, ROOT)), Measure.of("cave floors with air over them", found.floors), Measure.of("open under a mouth", found.mouthed), Measure.of("open elsewhere", found.open.length));
    found.release();
}

enum float CAVES_LEAST_DESCENT = 0.9f;
enum float CAVES_HOME_TOLERANCE = 0.05f;

void lowestHook(ref Script world, void* context) {
    float* lowest = cast(float*) context;
    *lowest = lowerOf(*lowest, world.altitude().value);
}

void structureCaves(ref Script world) {
    enterCaves(world);
    walk.spawn(world);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing on the rim of the sinkhole");
    float start = world.altitude().value;
    float lowest = start;
    world.onStep(StepHook(&lowestHook, &lowest));
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    world.onStep(StepHook.init);
    world.check(!world.routeWaypoint(reached + 1).exists, "stopped after %zu waypoints down the sinkhole and back", reached);
    world.check(world.isOnGround(), "standing on the rim again after %zu waypoints", reached);
    world.check(start - lowest >= CAVES_LEAST_DESCENT, "went down only %.3f into the cave", start - lowest);
    world.check(fabs(world.altitude().value - start) < CAVES_HOME_TOLERANCE, "came back up to %.3f from %.3f", world.altitude().value, start);
    world.claim(Topic.structures, "A sinkhole into the caves is walked down its route and back up out of it to where the walk began.", !world.isFailed, Measure.of("waypoints", reached), Measure.of("went down", start - lowest), Measure.of("ended this far from the start's height", fabs(world.altitude().value - start)));
}

Array!Position wayIntoCaves(ref Script world) {
    Graph* graph = &world.game.world.graph;
    float edge = graph.view.edgeOf();
    Array!Position path;
    foreach (stop; graph.structures.blueprint.route.slice()) {
        Position at = walk.columnPosition(world, stop.site, stop.spot.x, stop.spot.y, stop.spot.z);
        if (path.length == 0 || graph.view.ensurePlaneHeight(ROOT, path.ptr[path.length - 1]) > -CAVES_LEAST_DESCENT * edge) {
            if (path.length > 0 && !(apartOn(world, path.ptr[path.length - 1], at) <= edge)) {
                path.clear();
            }
            path.append(at);
        }
    }
    return path;
}

void structureSinkhole(ref Script world) {
    world.scene(wayInWorld(&world.content.places.worlds));
    Array!Position path = wayIntoCaves(world);
    Graph* graph = &world.game.world.graph;
    standAt(world, path.ptr[0]);
    float start = graph.view.ensurePlaneHeight(ROOT, world.game.characterState.position);
    size_t reached = climb.followPath(world, path.slice());
    float down = (start - graph.view.ensurePlaneHeight(ROOT, world.game.characterState.position)) / graph.view.edgeOf();
    world.claim(Topic.structures, "In a world laid as the default one is, a way into the caves is walked: from the open ground a body goes down it on foot, most of an edge below where it began.", reached == path.length && down >= CAVES_LEAST_DESCENT - MOUTH_HOME_TOLERANCE, Measure.of("stops", path.length), Measure.of("stops reached", reached), Measure.of("began this many edges up", start / graph.view.edgeOf()), Measure.of("edges gone down", down), Measure.of("stops on the whole route", graph.structures.blueprint.route.length));
    world.passage(Place.sinkholeRim, Place.caves, Trip.walked, reached == path.length);
    path.release();
}

enum float WELL_ASIDE = 0.11f;
enum float WELL_DOWN = 1.0f;
enum float WELL_TURN = 0.36f;

struct WellDrop {
    float from = 0;
    float fell = 0;
}

WellDrop dropIntoWell(ref Script world, Position port) {
    world.mode(MovementMode.noclip);
    world.game.placeAt(port, Length(0));
    world.press(WELL_ASIDE / walk.NOCLIP_SPEED, Key.forward);
    world.press(WELL_DOWN / walk.NOCLIP_SPEED, Key.sink);
    float start = world.altitude().value;
    world.mode(MovementMode.walk);
    world.wait(walk.LANDING_SECONDS);
    return WellDrop(start, start - world.altitude().value);
}

void structureWell(ref Script world) {
    enterOver(world, Over.city);
    Maybe!Position port = grounds.ensurePort(world);
    world.check(port.exists, "found no port among the vertices nearest the city's root");
    if (!world.isFailed) {
        WellDrop drop = dropIntoWell(world, port.value);
        Maybe!Material below = walk.lookBelow(world);
        const(char)[] name = walk.nameOf(world, below);
        world.claim(Topic.structures, "Under a port in the city's streets a stair well runs down through the rock: a body let go in it most of an edge below the street drops less than one turn of the stair and lands on a lime brick tread, the city's own.", world.isOnGround() && drop.fell > 0 && drop.fell < WELL_TURN && walk.isOf(below, stairUnder(world, Over.city)), Measure.of("let go this far below the street", -drop.from), Measure.of("dropped", drop.fell), Measure.of("one turn of the stair", WELL_TURN), Measure.of("landed on", name));
    }
}

void structureVaultWell(ref Script world) {
    enterOver(world, Over.vaults);
    Maybe!Position port = grounds.ensurePort(world);
    world.check(port.exists, "found no port among the vertices nearest the vaults' start");
    if (!world.isFailed) {
        WellDrop drop = dropIntoWell(world, port.value);
        Maybe!Material below = walk.lookBelow(world);
        const(char)[] name = walk.nameOf(world, below);
        world.claim(Topic.structures, "A well's stair is made of its ground's own stone: under the vaults a body let go in a port's well lands on a marble tread.", world.isOnGround() && drop.fell > 0 && drop.fell < WELL_TURN && walk.isOf(below, stairUnder(world, Over.vaults)), Measure.of("let go this far below the floor", -drop.from), Measure.of("dropped", drop.fell), Measure.of("landed on", name));
    }
}

enum int WELL_RIG_EDGES = 3;
enum float WELL_RIG_SHORT = 0.25f;

void structureWellStair(ref Script world) {
    world.scene(sceneOf(world, CaveScene.wellStair));
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing on the top tread of the rig's well");
    float start = world.altitude().value;
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    float descended = (start - world.altitude().value) / world.game.world.graph.view.edgeOf();
    const(char)[] below = walk.nameOf(world, walk.lookBelow(world));
    world.claim(Topic.structures, "A well's stair can be walked down past the joints between its edges: a body follows it on foot from the mouth to its last tread three edges down.", !world.routeWaypoint(reached + 1).exists && world.isOnGround() && descended > WELL_RIG_EDGES - WELL_RIG_SHORT, Measure.of("stops reached", reached), Measure.of("edges descended", descended), Measure.of("standing on", below));
}

enum int FLIGHT_EDGES = 3;
enum double LEAST_TREAD_TURN = 15;
enum double MOST_TREAD_TURN = 75;

double turnBetween(double from, double to) {
    double turn = to - from;
    if (turn > 180) {
        return turn - 360;
    } else if (turn <= -180) {
        return turn + 360;
    } else {
        return turn;
    }
}

void checkFlight(ref Script world, Material stair) {
    Maybe!SiteFrame port = grounds.ensurePortSite(world);
    world.check(port.exists, "found no port among the vertices nearest the world's root");
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        SiteFrame up = graph.view.turnSite(port.value, Turn.pitchUp);
        int cells = edgeCells(graph.layout.dimension);
        int deepest = FLIGHT_EDGES * cells;
        if (!graph.horospheres.crustOf(ROOT).isBottomless()) {
            float crust = graph.view.ensureUndersideAt(ROOT, walk.ensureVertex(*graph, port.value)) / graph.view.edgeOf();
            deepest = lowerOf(deepest, cast(int)(crust * cells));
        }
        walk.TreadSeen above = walk.treadIn(world, up, stair, -1);
        double way = 0;
        uint broken = 0;
        int firstBroken = 0;
        uint brokenCells = 0;
        Maybe!Material brokenBy;
        int z = -2;
        while (z >= -deepest) {
            walk.TreadSeen here = walk.treadIn(world, up, stair, z);
            double turn = turnBetween(above.degrees, here.degrees);
            if (way == 0) {
                way = turn;
            }
            bool stepped = here.cells > 0 && above.cells > 0 && turn * way > 0 && fabs(turn) >= LEAST_TREAD_TURN && fabs(turn) <= MOST_TREAD_TURN;
            if (!stepped) {
                if (broken == 0) {
                    firstBroken = -z;
                    brokenCells = here.cells;
                    brokenBy = here.other;
                }
                broken += 1;
            }
            above = here;
            z -= 1;
        }
        world.claim(Topic.structures, "A well's stair is one flight: going down its shaft a cell at a time through the rock, the tread moves on round the shaft by one step, the same way round every time, across the joints between the edges it is painted in.", broken == 0, Measure.of("stair", walk.nameOf(world, Maybe!Material.of(stair))), Measure.of("cells down the shaft read", deepest), Measure.of("steps that broke the flight", broken), Measure.of("first broken this many cells down", firstBroken), Measure.of("tread cells there", brokenCells), Measure.of("also there", walk.nameOf(world, brokenBy)));
    }
}

void wellFlight(Over over)(ref Script world) {
    enterOver(world, over);
    checkFlight(world, stairUnder(world, over));
}

Material wildStair(ref Script world) {
    Maybe!SiteFrame port = grounds.ensurePortSite(world);
    if (port.exists && walk.treadIn(world, world.game.world.graph.view.turnSite(port.value, Turn.pitchUp), world.base.sprucePlanks, -1).cells > 0) {
        return world.base.sprucePlanks;
    } else {
        return world.base.limestone;
    }
}

void wildWellFlight(ref Script world) {
    world.defaultWorld();
    checkFlight(world, wildStair(world));
}

enum float VOID_DEPTH = 6.6f;
enum double VOID_FALL_SECONDS = 1;
enum float VOID_LEAST_FALL = 0.2f;

void structureVoid(ref Script world) {
    world.defaultWorld();
    world.mode(MovementMode.noclip);
    world.press(VOID_DEPTH / walk.NOCLIP_SPEED, Key.sink);
    float start = world.altitude().value;
    world.mode(MovementMode.walk);
    world.wait(VOID_FALL_SECONDS);
    float fell = start - world.altitude().value;
    world.claim(Topic.structures, "The default world's ground has a bottom: a body let go far enough under it is in the open and falls.", fell >= VOID_LEAST_FALL, Measure.of("let go this far below the ground", -start), Measure.of("fell in a second", fell));
}

enum double WINDOW_FALL_SECONDS = 1;

float undersideEdges(ref Script world, Position at) {
    return world.game.world.graph.view.ensureUndersideAt(ROOT, at) / world.game.world.graph.view.edgeOf();
}

void structureWindow(ref Script world) {
    world.defaultWorld();
    Maybe!Position window = grounds.ensureUnderGround(world, grounds.Beneath.open);
    world.check(window.exists, "no node %d and a half edges under a ground vertex near spawn is in the open void", grounds.BENEATH_EDGES);
    if (!world.isFailed) {
        float rock = undersideEdges(world, window.value);
        world.mode(MovementMode.noclip);
        world.game.placeAt(window.value, Length(0));
        uint solid = solidCellsAt(world, world.game.characterState.position);
        float start = world.altitude().value;
        world.mode(MovementMode.walk);
        world.wait(WINDOW_FALL_SECONDS);
        float fell = start - world.altitude().value;
        world.claim(Topic.structures, "Near spawn the default world's crust is thin in places: a body let go three and a half edges under the ground there is in the open and falls.", solid == 0 && fell >= VOID_LEAST_FALL, Measure.of("let go this far below the ground", -start), Measure.of("rock ends there this many edges down", rock), Measure.of("solid cells where it was let go", solid), Measure.of("fell in a second", fell));
    }
}

void structureShield(ref Script world) {
    world.defaultWorld();
    Maybe!Position shield = grounds.ensureUnderGround(world, grounds.Beneath.rock);
    world.check(shield.exists, "no node %d and a half edges under a ground vertex near spawn is in rock", grounds.BENEATH_EDGES);
    if (!world.isFailed) {
        float rock = undersideEdges(world, shield.value);
        world.mode(MovementMode.noclip);
        world.game.placeAt(shield.value, Length(0));
        uint solid = solidCellsAt(world, world.game.characterState.position);
        world.claim(Topic.structures, "Near spawn the default world's crust is thick in places: three and a half edges under the ground there, a body is inside solid rock.", solid > 0, Measure.of("placed this far below the ground", -world.altitude().value), Measure.of("rock ends there this many edges down", rock), Measure.of("solid cells where the body is", solid));
    }
}
