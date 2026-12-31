module check.halls;

import core.stdc.math : asinh, atanh, cosh, sinh, sqrt;
import check.caves : Over, enterOver;
import check.claims : Measure, Topic, claim;
import check.script : Script;
import walk = check.walk;
import base.maybe : Maybe;
import base.numbers : lowerOf;
import common.graph : Graph;
import common.material : Material;
import common.node : ChunkSlot;
import common.position : Position;
import common.worldgen.structure : SiteFrame, sitePlacement;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.mining.around : BlockSpot, spotAt;

enum uint HALL_QUARTERS = 5;
enum double LOAD_SECONDS = 4;
enum double AIR_WALL = 5;
enum double FLOOR_WALL = 6.5;
enum double SPIRE_CLEAR = 7;
enum double AIR_LOW = 1.5;
enum double AIR_HIGH = 6.5;
enum double CLOSED_FROM = 7;
enum double LID = 22;
enum double SCAN_STEP = 0.5;
enum double UNDER_FLOOR = -0.5;
enum double OUTER_WALL = 0.5;
immutable double[3] WALL_ALONG = [4.5, 5.5, 6.5];
enum double WALL_HIGH = 11.5;
immutable double[3] BESIDE_MIDDLE = [9.5, 10.5, 11.5];
enum double STAIR_BAND_LOW = 2;
enum double STAIR_BAND_HIGH = 4;
enum double PAIR_HIGH = 19.5;
enum uint START_VIEW_BLOCKS = 12;
enum double CONTRAST_ALONG = 6.5;
enum double CONTRAST_HIGH = 5.5;
enum double BORDER_FROM = 3;

enum Mirror : ubyte {
    none,
    acrossX,
    acrossY,
    swap,
}

immutable Mirror[2][HALL_QUARTERS] QUARTER_MAPS = [[Mirror.none, Mirror.none], [Mirror.acrossX, Mirror.none], [Mirror.acrossY, Mirror.acrossX], [Mirror.acrossX, Mirror.acrossY], [Mirror.acrossY, Mirror.none]];
immutable Mirror[2][HALL_QUARTERS] BISECTOR_MAPS = [[Mirror.none, Mirror.none], [Mirror.swap, Mirror.acrossX], [Mirror.acrossY, Mirror.acrossX], [Mirror.acrossY, Mirror.none], [Mirror.swap, Mirror.none]];

struct Hall {
    SiteFrame site;
    double klein = 0;
    double edge = 0;
    double half = 0;
}

struct Tally {
    uint samples;
    uint unloaded;
    uint wrong;

    void note(Maybe!Material found, bool isWanted) {
        samples += 1;
        if (!found.exists) {
            unloaded += 1;
        } else if (!isWanted) {
            wrong += 1;
        }
    }

    void notePair(Maybe!Material first, Maybe!Material second) {
        samples += 1;
        if (!first.exists || !second.exists) {
            unloaded += 1;
        } else if (first.value != second.value) {
            wrong += 1;
        }
    }

    void noteApart(Maybe!Material first, Maybe!Material second) {
        samples += 1;
        if (!first.exists || !second.exists) {
            unloaded += 1;
        } else if (first.value == second.value) {
            wrong += 1;
        }
    }

    bool isClean() const {
        return samples > 0 && unloaded == 0 && wrong == 0;
    }
}

double kleinAt(ref const Graph graph, double grid) {
    return graph.layout.gridToKlein(cast(float) grid);
}

double lengthAt(ref const Hall hall, ref const Graph graph, double grid) {
    if (grid <= hall.half) {
        return atanh(kleinAt(graph, grid));
    } else {
        return hall.edge - atanh(kleinAt(graph, 2 * hall.half - grid));
    }
}

Vec4!double pointAt(double a, double b, double height) {
    double t = 1 / sqrt(1 - a * a - b * b);
    return Vec4!double([a * t * cosh(height), b * t * cosh(height), sinh(height), t * cosh(height)]);
}

Vec4!double mirrored(Vec4!double p, Mirror mirror, double k) {
    Vec4!double made = p;
    double normal = 1 / sqrt(1 - k * k);
    final switch (mirror) {
        case Mirror.none:
            break;
        case Mirror.acrossX:
            double acrossX = (p.c[0] - k * p.c[3]) * normal;
            made.c[0] -= 2 * acrossX * normal;
            made.c[3] -= 2 * acrossX * k * normal;
            break;
        case Mirror.acrossY:
            double acrossY = (p.c[1] - k * p.c[3]) * normal;
            made.c[1] -= 2 * acrossY * normal;
            made.c[3] -= 2 * acrossY * k * normal;
            break;
        case Mirror.swap:
            made.c[0] = p.c[1];
            made.c[1] = p.c[0];
            break;
    }
    return made;
}

Vec4!double mapped(Vec4!double p, Mirror[2] maps, double k) {
    return mirrored(mirrored(p, maps[0], k), maps[1], k);
}

Maybe!Material materialAt(ref Script world, ref const Hall hall, Vec4!double p) {
    Graph* graph = &world.game.world.graph;
    Point!float at = Vec4!float([cast(float) p.c[0], cast(float) p.c[1], cast(float) p.c[2], cast(float) p.c[3]]).toPoint();
    Position place = (*graph).ensureNormalized(Position(graph.idAt(hall.site.node), Motion!float.shiftTo(sitePlacement(hall.site, graph.layout) * at)));
    Maybe!BlockSpot spot = spotAt(world.game, place);
    if (!spot.exists) {
        return Maybe!Material.init;
    } else {
        return Maybe!Material.of(graph.chunks.at(ChunkSlot(graph.slotOf(spot.value.chunk.node).value, spot.value.chunk.corner)).voxels.at(spot.value.cell));
    }
}

bool isAir(Maybe!Material found) {
    return found.exists && found.value == Material.none;
}

bool isSolid(Maybe!Material found) {
    return found.exists && found.value != Material.none;
}

struct Column {
    double a = 0;
    double b = 0;
    double wall = 0;
    double centre = 0;
}

Column columnAt(ref const Hall hall, ref const Graph graph, double gx, double gy) {
    Column made = Column(kleinAt(graph, gx), kleinAt(graph, gy));
    double t = 1 / sqrt(1 - made.a * made.a - made.b * made.b);
    double k = hall.klein;
    made.wall = lowerOf(asinh(made.a * t), asinh(made.b * t));
    made.centre = (t - k * made.a * t - k * made.b * t) / sqrt(1 - 2 * k * k);
    return made;
}

bool isInRoom(ref const Hall hall, ref const Graph graph, ref const Column column) {
    return column.wall >= hall.lengthAt(graph, AIR_WALL) && column.centre >= cosh(hall.lengthAt(graph, SPIRE_CLEAR));
}

bool isOnStairBand(double gy) {
    return gy >= STAIR_BAND_LOW && gy < STAIR_BAND_HIGH;
}

uint openAhead(ref const Script world, uint most) {
    uint blocks = 0;
    while (blocks < most && world.isClearAhead(world.game.blockLength() * (blocks + 1))) {
        blocks += 1;
    }
    return blocks;
}

void vaultsHall(ref Script world) {
    enterOver(world, Over.vaults);
    world.live();
    world.wait(LOAD_SECONDS);
    uint open = openAhead(world, START_VIEW_BLOCKS);
    world.claim(Topic.structures, "The vaults start a body inside a hall looking across it: from where the world starts, the line of sight ahead at eye height runs through open air for half the hall's width.", open == START_VIEW_BLOCKS, Measure.of("blocks of open air", open), Measure.of("wanted", START_VIEW_BLOCKS), Measure.of("aiming at", walk.nameOf(world, world.targetMaterial())));
    Graph* graph = &world.game.world.graph;
    world.check(graph.structures.blueprint.route.length > 0, "the vaults laid no route to stand a hall's frame on");
    if (!world.isFailed) {
        Hall hall;
        hall.site = graph.structures.blueprint.route.ptr[graph.structures.blueprint.route.length - 1].site;
        hall.half = graph.layout.dimension;
        hall.klein = kleinAt(*graph, hall.half);
        hall.edge = 2 * atanh(hall.klein);
        Tally air;
        Tally floor;
        Tally closed;
        Tally walls;
        Tally pairs;
        Tally contrast;
        foreach (quarter; 0 .. HALL_QUARTERS) {
            Mirror[2] maps = QUARTER_MAPS[quarter];
            foreach (row; 0 .. cast(int) hall.half) {
                foreach (place; 0 .. cast(int) hall.half) {
                    double gx = place + 0.5;
                    double gy = row + 0.5;
                    Column column = columnAt(hall, *graph, gx, gy);
                    if (isInRoom(hall, *graph, column)) {
                        double g = AIR_LOW;
                        while (g <= AIR_HIGH) {
                            Maybe!Material inside = materialAt(world, hall, mapped(pointAt(column.a, column.b, hall.lengthAt(*graph, g)), maps, hall.klein));
                            air.note(inside, isAir(inside));
                            g += 1;
                        }
                        Maybe!Material roof;
                        g = CLOSED_FROM;
                        while (g < LID && !isSolid(roof)) {
                            roof = materialAt(world, hall, mapped(pointAt(column.a, column.b, hall.lengthAt(*graph, g)), maps, hall.klein));
                            g += SCAN_STEP;
                        }
                        closed.note(roof, isSolid(roof));
                        if (column.wall >= hall.lengthAt(*graph, FLOOR_WALL)) {
                            Maybe!Material under = materialAt(world, hall, mapped(pointAt(column.a, column.b, hall.lengthAt(*graph, UNDER_FLOOR)), maps, hall.klein));
                            floor.note(under, isSolid(under));
                        }
                    }
                }
            }
            foreach (along; WALL_ALONG) {
                double g = AIR_LOW;
                while (g <= WALL_HIGH) {
                    double height = hall.lengthAt(*graph, g);
                    Maybe!Material onB = materialAt(world, hall, mapped(pointAt(kleinAt(*graph, along), kleinAt(*graph, OUTER_WALL), height), maps, hall.klein));
                    Maybe!Material onA = materialAt(world, hall, mapped(pointAt(kleinAt(*graph, OUTER_WALL), kleinAt(*graph, along), height), maps, hall.klein));
                    walls.note(onB, isSolid(onB));
                    walls.note(onA, isSolid(onA));
                    g += 1;
                }
            }
            Maybe!Material face = materialAt(world, hall, mapped(pointAt(kleinAt(*graph, CONTRAST_ALONG), kleinAt(*graph, OUTER_WALL), hall.lengthAt(*graph, CONTRAST_HIGH)), maps, hall.klein));
            Maybe!Material border = materialAt(world, hall, mapped(pointAt(kleinAt(*graph, CONTRAST_ALONG), kleinAt(*graph, BORDER_FROM), hall.lengthAt(*graph, UNDER_FLOOR)), maps, hall.klein));
            contrast.noteApart(face, border);
            Mirror[2] bisector = BISECTOR_MAPS[quarter];
            foreach (gx; BESIDE_MIDDLE) {
                foreach (row; 0 .. cast(int) hall.half) {
                    double gy = row + 0.5;
                    if (!isOnStairBand(gy)) {
                        double g = 0.5;
                        while (g <= PAIR_HIGH) {
                            Vec4!double near = pointAt(kleinAt(*graph, gx), kleinAt(*graph, gy), hall.lengthAt(*graph, g));
                            Maybe!Material first = materialAt(world, hall, mapped(near, bisector, hall.klein));
                            Maybe!Material second = materialAt(world, hall, mapped(mirrored(near, Mirror.acrossX, hall.klein), bisector, hall.klein));
                            pairs.notePair(first, second);
                            g += 1;
                        }
                    }
                }
            }
        }
        world.claim(Topic.structures, "A hall of the vaults is open inside its outline: sampled on a grid of true points from a block over its floor to under its gallery, away from its walls, stair and spire, in all five quarters of its pentagon, every point is air.", air.isClean(), Measure.of("points sampled", air.samples), Measure.of("in no loaded chunk", air.unloaded), Measure.of("filled", air.wrong));
        world.claim(Topic.structures, "A hall of the vaults has a whole floor: under every sampled point of its open room, half a block below the floor's plane, the cell is solid.", floor.isClean(), Measure.of("points sampled", floor.samples), Measure.of("in no loaded chunk", floor.unloaded), Measure.of("holes", floor.wrong));
        world.claim(Topic.structures, "A hall of the vaults is closed above: rising from each sampled point of its open room, a solid vault is met before the hall's top.", closed.isClean(), Measure.of("columns sampled", closed.samples), Measure.of("in no loaded chunk", closed.unloaded), Measure.of("open to the top", closed.wrong));
        world.claim(Topic.structures, "A hall of the vaults is walled all round: the outer layer of its walls beside each corner is solid from the floor to above a body's reach.", walls.isClean(), Measure.of("points sampled", walls.samples), Measure.of("in no loaded chunk", walls.unloaded), Measure.of("open", walls.wrong));
        world.claim(Topic.structures, "A hall of the vaults is one room across its chunks: points mirrored across the plane from each wall's middle to the hall's centre, where the five corners' columns meet, hold the same material on both sides, from the floor to the vault, away from the one stair.", pairs.isClean(), Measure.of("pairs sampled", pairs.samples), Measure.of("in no loaded chunk", pairs.unloaded), Measure.of("pairs that differ", pairs.wrong));
        world.claim(Topic.structures, "A hall of the vaults shows its parts: each of its five walls is laid in a different material from the border of floor at its foot.", contrast.isClean(), Measure.of("walls sampled", contrast.samples), Measure.of("in no loaded chunk", contrast.unloaded), Measure.of("walls in the border's material", contrast.wrong));
    }
}
