module app.scripts.grounds;

import app.script : Script, materialNamed;
import app.scripts.walk : LANDING_SECONDS, MOST_PORT_SITES, columnPosition, ensureStart, ensureVertex, generatedAt, hopped, nearestAround, treadIn, waysAt;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : PI;
import base.units : Length;
import base.vector3 : Vec3, scaled;
import client.growing : probeWorldPort;
import client.hosting : ensureRisingTag, probeRelief;
import client.sights : Corners, firstCorner;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.material : isSeeThrough;
import common.position : Position;
import common.worldgen.climatehere : ensurePlaneHeight, ensureUndersideAt;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.horospheres : Ground, Grounds, HorosphereId, ROOT, Rise, edgeOf, ensureAirSideNode, ensureGroundNode, ensureHorosphereOver, ensureRise, ensureVertexClimate, groundsIn;
import common.worldgen.structure : ColumnSpot, SiteFrame, columnPoint, edgeCells, ensureGroundRing, forwarded, groundSite, moveToLevel, rootSite, rootedCorner, sideAxis, siteOf, sitePlacement, turnSite;
import contract.material : Material;
import contract.site : Turn;
import contract.tags : KindTag, tagNamed;
import geometry.honeycomb : CORNER_COUNT, Corner, Face;
import geometry.lorentz : Point, Shift = Motion;
import plugins.turtle.turtle : WELL_HIGHEST, WELL_LOWEST;

enum int BENEATH_EDGES = 3;
enum float BENEATH_MARGIN_EDGES = 0.5f;
enum string POLE_STEP = "base:wood-planks";
enum int POLE_LINE_EDGES = 4;
enum uint MAZE_GROUND = tagNamed("lattice:maze");
enum float MAZE_ASIDE = 0.5f;
enum float MAZE_ALONG = 8;
enum string MAZE_DECK = "base:gravel";
enum size_t VALLEY_GROUNDS = 300;
enum float VALLEY_DRY = 0.15f;
enum float VALLEY_DROP = 0.3f;
enum float SURFACE_SEARCH = 1.0f;
enum uint PLANE_TURNS = 4;
enum float VALLEY_ASIDE_ANGLE = PI / 4;
enum float VALLEY_ASIDE_BLOCKS = 0.5f;

enum Beneath : ubyte {
    open,
    rock,
}

Array!uint groundsAround(ref Script world, size_t most) {
    Graph* graph = &world.game.world.graph;
    Array!uint grounds;
    grounds.append(graph.view.ensureGroundNode(graph.anchorSlot, ROOT));
    size_t head = 0;
    while (head < grounds.length && grounds.length < most) {
        foreach (beside; graph.view.ensureGroundRing(grounds.ptr[head], Face.first)) {
            size_t seen = 0;
            while (seen < grounds.length && grounds.ptr[seen] != beside) {
                seen += 1;
            }
            if (seen == grounds.length && grounds.length < most) {
                grounds.append(beside);
            }
        }
        head += 1;
    }
    return grounds;
}

struct Valley {
    SiteFrame floor;
    SiteFrame slope;
    float relief = 0;
    float depth = 0;
}

float reliefAtSite(ref Graph graph, SiteFrame site) {
    SiteFrame at = graph.view.moveToLevel(site, 0);
    return graph.view.ensureVertexClimate(graph.view.rootedCorner(at.node, at.corner).key.slot, at.corner).relief;
}

Maybe!Valley ensureValley(ref Script world) {
    Graph* graph = &world.game.world.graph;
    Array!uint grounds = groundsAround(world, VALLEY_GROUNDS);
    Maybe!Valley best;
    foreach (ground; grounds.slice()) {
        foreach (index; 0 .. CORNER_COUNT) {
            Corner corner = cast(Corner) index;
            if (sideAxis(corner, Face.first) < 3) {
                SiteFrame floor = groundSite(ground, corner, Face.first);
                float relief = (*graph).reliefAtSite(floor);
                if (relief > world.game.loaded.palette.shape.waterLevel + VALLEY_DRY) {
                    SiteFrame turned = floor;
                    SiteFrame slope = floor;
                    float highest = -float.infinity;
                    float around = 0;
                    foreach (turn; 0 .. PLANE_TURNS) {
                        turned = graph.view.turnSite(turned, Turn.right);
                        SiteFrame next = graph.view.moveToLevel(forwarded(turned, 1), 0);
                        float beside = (*graph).reliefAtSite(next);
                        around += beside / PLANE_TURNS;
                        if (beside > highest) {
                            highest = beside;
                            slope = next;
                        }
                    }
                    if (!best.exists || around - relief > best.value.depth) {
                        best = Maybe!Valley.of(Valley(floor, slope, relief, around - relief));
                    }
                }
            }
        }
    }
    grounds.release();
    return best;
}

void standInValley(ref Script world, Valley valley) {
    Position vertex = world.game.world.graph.ensureVertex(valley.floor);
    Position spot = hopped(world, vertex, VALLEY_ASIDE_ANGLE, VALLEY_ASIDE_BLOCKS * world.game.blockLength().value);
    float ground = surfaceAlong(world, spot, valley.relief);
    world.mode(MovementMode.noclip);
    world.game.placeAt(spot, Length(ground + VALLEY_DROP));
    world.mode(MovementMode.walk);
    world.wait(LANDING_SECONDS);
}

Position liftedAlong(ref Script world, Position from, Vec3!float up, float height) {
    return world.game.world.graph.ensureNormalized(Position(from.node, (from.local * Shift!float.shift(up.scaled(height))).orthonormalized()));
}

bool isSolidAt(ref Script world, Position at) {
    Maybe!Material held = generatedAt(world, at);
    return held.exists && held.value != Material.none && !world.game.loaded.materials.isSeeThrough(held.value);
}

float surfaceAlong(ref Script world, Position vertex, float expected) {
    Vec3!float up = world.game.world.graph.ensureGravityAt(vertex).up;
    float step = world.game.blockLength().value / 2;
    world.game.generateWithin(liftedAlong(world, vertex, up, expected), Length(SURFACE_SEARCH + step));
    float height = expected + SURFACE_SEARCH;
    while (height > expected - SURFACE_SEARCH && !isSolidAt(world, liftedAlong(world, vertex, up, height))) {
        height -= step;
    }
    return height;
}

Maybe!Position ensureLastFlat(ref Script world) {
    Graph* graph = &world.game.world.graph;
    const(SiteFrame)[] flats = graph.structures.blueprint.flats.slice();
    if (flats.length == 0) {
        return Maybe!Position.init;
    } else {
        return Maybe!Position.of((*graph).ensureVertex(flats[$ - 1]));
    }
}

Position ensureBelowVertex(ref Graph graph, SiteFrame site, int edges) {
    SiteFrame down = graph.view.moveToLevel(forwarded(graph.view.turnSite(site, Turn.pitchUp), -edges), 0);
    float center = graph.layout.dimension;
    Point!float spot = sitePlacement(down, graph.layout) * columnPoint(graph.layout, ColumnSpot(center, center, -center));
    return graph.ensureNormalized(Position(graph.idAt(down.node), Shift!float.shiftTo(spot)));
}

bool isBeneath(Beneath wanted, float depth, float underside, float margin) {
    final switch (wanted) {
        case Beneath.open:
            return depth > underside + margin;
        case Beneath.rock:
            return depth < underside - margin;
    }
}

Maybe!Position ensureUnderGround(ref Script world, Beneath wanted) {
    Graph* graph = &world.game.world.graph;
    float margin = BENEATH_MARGIN_EDGES * graph.view.edgeOf();
    Maybe!Position found;
    bool isWanted(SiteFrame site) {
        Position below = (*graph).ensureBelowVertex(site, BENEATH_EDGES);
        float depth = -graph.view.ensurePlaneHeight(ROOT, below);
        float underside = graph.view.ensureUndersideAt(ROOT, below);
        if (isBeneath(wanted, depth, underside, margin)) {
            found = Maybe!Position.of(below);
        }
        return found.exists;
    }
    firstCorner!isWanted(*graph, rootSite(graph.anchorSlot), MOST_PORT_SITES);
    return found;
}

bool probeStartPort(ref Script world) {
    return world.game.world.graph.probeWorldPort(siteOf(ensureStart(world)));
}

struct PortCensus {
    uint asked;
    uint agreeing;
    uint ports;
}

PortCensus censusPorts(ref Script world, uint most) {
    Graph* graph = &world.game.world.graph;
    Corners corners = Corners.from(graph.view, rootSite(graph.anchorSlot));
    PortCensus census;
    while (census.asked < most && corners.hasNext()) {
        SiteFrame site = corners.ensureNext(graph.view);
        bool lying = (*graph).probeWorldPort(siteOf(site));
        bool upright = (*graph).probeWorldPort(siteOf(graph.view.turnSite(site, Turn.pitchUp)));
        if (lying == upright) {
            census.agreeing += 1;
        }
        if (lying) {
            census.ports += 1;
        }
        census.asked += 1;
    }
    corners.release();
    return census;
}

Maybe!int stairPairOn(ref Script world, SiteFrame line, Material step, int cells, int first, int last) {
    Maybe!int found;
    uint below = 0;
    int edge = first;
    while (!found.exists && edge <= last) {
        if (treadIn(world, world.game.world.graph.view.moveToLevel(forwarded(line, edge), 0), step, cells / 2).cells > 0) {
            below += 1;
        } else {
            below = 0;
        }
        if (below >= 2) {
            found = Maybe!int.of(edge - 1);
        }
        edge += 1;
    }
    return found;
}

struct PoleStair {
    SiteFrame line;
    int edge;
}

Maybe!PoleStair ensurePoleStair(ref Script world) {
    Graph* graph = &world.game.world.graph;
    Material step = world.game.materialNamed(POLE_STEP);
    int cells = edgeCells(graph.layout.dimension);
    Maybe!PoleStair found;
    bool isStaired(SiteFrame site) {
        SiteFrame line = graph.view.turnSite(site, Turn.pitchUp);
        Maybe!int pair = stairPairOn(world, line, step, cells, 0, POLE_LINE_EDGES - 1);
        if (pair.exists) {
            found = Maybe!PoleStair.of(PoleStair(line, pair.value));
        }
        return pair.exists;
    }
    firstCorner!isStaired(*graph, rootSite(graph.anchorSlot), MOST_PORT_SITES);
    return found;
}

Maybe!SiteFrame ensureRisingFrom(ref Script world, SiteFrame from, HorosphereId over, KindTag wanted) {
    Graph* graph = &world.game.world.graph;
    bool isRising(SiteFrame site) {
        return graph.view.ensureRisingTag(siteOf(site), over) == wanted;
    }
    return firstCorner!isRising(*graph, from, MOST_PORT_SITES);
}

Maybe!Ground groundTagged(ref Script world, Position at, KindTag tag) {
    Graph* graph = &world.game.world.graph;
    Grounds grounds = (*graph).groundsIn(graph.slotOf(at.node).value);
    uint index = 0;
    while (index < grounds.count && graph.horospheres.tagOf(grounds.items[index].horosphere) != tag) {
        index += 1;
    }
    if (index < grounds.count) {
        return Maybe!Ground.of(grounds.items[index]);
    } else {
        return Maybe!Ground.init;
    }
}

struct RisenGround {
    SiteFrame foot;
    HorosphereId ground;
}

Maybe!RisenGround ensureRisen(ref Script world, uint tag) {
    Graph* graph = &world.game.world.graph;
    Maybe!SiteFrame rising = ensureRisingFrom(world, rootSite(graph.anchorSlot), ROOT, KindTag.of(tag));
    world.check(rising.exists, "no ground of that kind rises among the ground vertices searched from spawn");
    if (!rising.exists) {
        return Maybe!RisenGround.init;
    } else {
        SiteFrame site = rising.value;
        Rise rise = graph.view.ensureRise(site.node, site.corner, ROOT);
        SiteFrame top = graph.view.moveToLevel(forwarded(graph.view.turnSite(site, Turn.pitchUp), rise.edges), 0);
        Face label = top.zSide();
        SiteFrame foot = groundSite(graph.view.ensureAirSideNode(top.node, top.corner, label), top.corner, label);
        Maybe!HorosphereId ground = graph.view.ensureHorosphereOver(site.node, site.corner, ROOT);
        world.check(ground.exists, "the ground that rises from the vertex found has no horosphere");
        if (!ground.exists) {
            return Maybe!RisenGround.init;
        } else {
            return Maybe!RisenGround.of(RisenGround(foot, ground.value));
        }
    }
}

Maybe!SiteFrame ensureMazeSite(ref Script world) {
    Graph* graph = &world.game.world.graph;
    bool isMaze(SiteFrame site) {
        double relief = graph.view.probeRelief(siteOf(site), ROOT);
        return relief > WELL_LOWEST && relief < WELL_HIGHEST && graph.view.ensureRisingTag(siteOf(site), ROOT) == KindTag.of(MAZE_GROUND);
    }
    Maybe!SiteFrame site = firstCorner!isMaze(*graph, rootSite(graph.anchorSlot), MOST_PORT_SITES);
    world.check(site.exists, "no maze hangs under the %zu ground vertices nearest the start", MOST_PORT_SITES);
    return site;
}

Maybe!HorosphereId ensureMaze(ref Script world) {
    Maybe!SiteFrame site = ensureMazeSite(world);
    if (site.exists) {
        return world.game.world.graph.view.ensureHorosphereOver(site.value.node, site.value.corner, ROOT);
    } else {
        return Maybe!HorosphereId.init;
    }
}

Maybe!Position ensureMazeDeck(ref Script world, HorosphereId maze) {
    Graph* graph = &world.game.world.graph;
    SiteFrame[4] ways = waysAt(*graph, graph.horospheres.horosphere(maze).foot);
    Maybe!Position found;
    size_t index = 0;
    while (!found.exists && index < ways.length) {
        found = nearestAround(world, columnPosition(world, ways[index], MAZE_ASIDE, MAZE_ASIDE, MAZE_ALONG), world.game.materialNamed(MAZE_DECK));
        index += 1;
    }
    return found;
}

Maybe!Position ensurePort(ref Script world) {
    Maybe!SiteFrame site = ensurePortSite(world);
    if (site.exists) {
        return Maybe!Position.of(world.game.world.graph.ensureVertex(site.value));
    } else {
        return Maybe!Position.init;
    }
}

Maybe!SiteFrame ensurePortSite(ref Script world) {
    Graph* graph = &world.game.world.graph;
    bool isWell(SiteFrame site) {
        double relief = graph.view.probeRelief(siteOf(site), ROOT);
        return relief > WELL_LOWEST && relief < WELL_HIGHEST && (*graph).probeWorldPort(siteOf(site));
    }
    return firstCorner!isWell(*graph, rootSite(graph.anchorSlot), MOST_PORT_SITES);
}
