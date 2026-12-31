module plugins.map.disk;

import core.stdc.math : asinhf, sqrtf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : lowerOf;
import base.stdio : printed;
import base.vector3 : Vec3;
import client.camera : Quaternion;
import client.drawing : ScreenPoint;
import client.world : LocalWorld;
import common.graph : Graph;
import common.position : Position;
import common.traversal : NearbyScratch;
import common.worldgen.structure : nodeToNode;
import common.material : Material;
import geometry.honeycomb : FACE_COUNT, Face;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.crafting.items : itemOf;
import plugins.map.areas : markLedTo, spotLedTo;
import plugins.map.beacons : sightingOfPosition;
import plugins.map.marks : isStartMark;
import plugins.map.walked : route, wayAhead;
import plugins.screens.hud : Anchor, BLACK, CYAN, GOLD, Hud, LINE_CAPACITY, NEEDLE_THICKNESS, PANEL, Panel, RIM, ROUTE_COLOR, WHITE, faded, swatchOf;
import plugins.screens.names : NAME_CAPACITY;
import plugins.screens.overlays : inBlocks, riseOf, routeTitle;
import plugins.session.game : Game;
import plugins.using.usables : isUsable;

enum uint GROWTH_STEPS = 5;
enum size_t MOST_DISK_NODES = 1 << 14;
enum float DISK_SHARE = 0.1f;
enum float DISK_BAND = 1.2f;
enum float DISK_FARTHEST_W = 200;
enum float LINK_THICKNESS = 0.7f;
enum float UNEXPLORED_SHARE = 0.25f;
enum size_t MOST_SHOWN_CRUMBS = 48;
enum float ROUTE_DOT = 3;
enum float GOAL_DOT = 1.5f;
enum float FIXTURE_DOT = 1.5f;

struct DiskReach {
    Array!uint seen;
    Array!uint orderOf;
    Array!uint queue;
    uint[GROWTH_STEPS + 1] within;
    uint generation;
    MaybeIndex!uint countedSlot;
    uint countedVersion;
    uint countedEpoch;
    size_t countedNodes;

    void update(ref const LocalWorld world) {
        MaybeIndex!uint start = world.graph.slotOf(world.cameraPosition.node);
        size_t nodes = world.nearby[world.published].nodes.length;
        if (start != countedSlot || world.nearbyVersion != countedVersion || world.epoch != countedEpoch || nodes > 2 * countedNodes) {
            count(world, start.value);
            countedSlot = start;
            countedVersion = world.nearbyVersion;
            countedEpoch = world.epoch;
            countedNodes = nodes;
        }
    }

    void count(ref const LocalWorld world, uint start) {
        const(Graph)* graph = &world.graph;
        const(NearbyScratch)* nearby = &world.nearby[world.published];
        generation += 1;
        seen.resize(graph.slotCount);
        orderOf.resize(graph.slotCount);
        queue.clear();
        visit(start);
        size_t first = 0;
        foreach (step; 0 .. GROWTH_STEPS + 1) {
            within[step] = cast(uint) queue.length;
            size_t end = queue.length;
            if (step < GROWTH_STEPS) {
                foreach (index; first .. end) {
                    uint slot = queue.ptr[index];
                    foreach (face; 0 .. FACE_COUNT) {
                        MaybeIndex!uint next = graph.neighborSlot(slot, cast(Face) face);
                        if (next.exists && seen.ptr[next.value] != generation && nearby.indexOf(next.value).exists) {
                            visit(next.value);
                        }
                    }
                }
            }
            first = end;
        }
    }

    void visit(uint slot) {
        seen.ptr[slot] = generation;
        orderOf.ptr[slot] = cast(uint) queue.length;
        queue.append(slot);
    }

    bool isCounted(uint slot) const {
        return slot < seen.length && seen.ptr[slot] == generation;
    }

    void release() {
        seen.release();
        orderOf.release();
        queue.release();
    }
}

struct DiskPoint {
    ScreenPoint at;
    float share;
}

void buildPoincareDisk(ref Hud hud, ref const Game game) {
    float radius = lowerOf(DISK_SHARE * hud.height, hud.columnLimit() / 2);
    ScreenPoint corner = hud.place(Anchor.topRight, 2 * radius, 2 * radius);
    drawDisk(hud, game, ScreenPoint(corner.x + radius, corner.y + radius), radius);
    buildRouteLine(hud, game);
}

void drawDisk(ref Hud hud, ref const Game game, ScreenPoint center, float radius) {
    hud.circle(center, radius, PANEL, RIM);
    if (game.world.cameraNearbyIndex().exists) {
        hud.growth.update(game.world);
        drawDiskNodes(hud, game, center, radius);
        drawRoute(hud, game, center, radius);
        drawFixtures(hud, game, center, radius);
        drawBeacons(hud, game, center, radius);
        drawGoals(hud, game, center, radius);
    }
    hud.line(center, ScreenPoint(center.x, center.y - 4 * hud.scale), NEEDLE_THICKNESS * hud.scale, GOLD);
    hud.rect(center.x - hud.scale, center.y - hud.scale, 2 * hud.scale, 2 * hud.scale, WHITE);
}

ScreenPoint onDiskOf(ref const Game game, Position target) {
    const(LocalWorld)* world = &game.world;
    const(NearbyScratch)* nearby = &world.nearby[world.published];
    MaybeIndex!uint camera = world.cameraNearbyIndex();
    uint cameraSlot = nearby.nodes.ptr[camera.value].slot;
    uint targetSlot = world.graph.slotOf(target.node).value;
    Vec4!float inFrame = (nearby.nodes.ptr[camera.value].transform * world.graph.ownView.nodeToNode(targetSlot, cameraSlot) * target.local * Point!float.origin()).v;
    return diskOf(diskLevel(game) * inFrame);
}

void drawGoals(ref Hud hud, ref const Game game, ScreenPoint center, float radius) {
    foreach (index, ref mark; game.marks.slice()) {
        uint color = GOLD;
        if (isStartMark(cast(uint) index)) {
            color = WHITE;
        }
        if (markLedTo(game) == MaybeIndex!uint.of(cast(uint) index)) {
            color = ROUTE_COLOR;
        }
        ScreenPoint at = placed(center, radius, onDiskOf(game, mark.at));
        hud.rect(at.x - GOAL_DOT * hud.scale, at.y - GOAL_DOT * hud.scale, 2 * GOAL_DOT * hud.scale, 2 * GOAL_DOT * hud.scale, color);
    }
}

void drawFixtures(ref Hud hud, ref const Game game, ScreenPoint center, float radius) {
    float half = FIXTURE_DOT * hud.scale;
    foreach (ref placing; game.placings.slice()) {
        MaybeIndex!uint slot = game.world.graph.slotOf(placing.at.chunk.node);
        if (slot.exists && hud.growth.isCounted(slot.value)) {
            Maybe!Material there = game.materialAt(placing.at.chunk, placing.at.cell);
            if (there.exists && game.isUsable(there.value)) {
                Position at = Position(placing.at.chunk.node, Motion!float.shiftTo(game.blockCenter(placing.at.chunk, placing.at.cell)));
                ScreenPoint spot = placed(center, radius, onDiskOf(game, at));
                hud.rect(spot.x - half - hud.scale, spot.y - half - hud.scale, 2 * (half + hud.scale), 2 * (half + hud.scale), BLACK);
                hud.rect(spot.x - half, spot.y - half, 2 * half, 2 * half, swatchOf(*game.tables, itemOf(there.value)));
            }
        }
    }
}

void drawDiskNodes(ref Hud hud, ref const Game game, ScreenPoint center, float radius) {
    const(LocalWorld)* world = &game.world;
    const(Graph)* graph = &world.graph;
    const(NearbyScratch)* nearby = &world.nearby[world.published];
    Motion!float level = diskLevel(game);
    const(uint)[] nearest = hud.growth.queue.slice()[0 .. lowerOf(hud.growth.queue.length, MOST_DISK_NODES)];
    hud.disk.resize(nearest.length);
    foreach (index, slot; nearest) {
        hud.disk.ptr[index] = onDisk(level * nearby.nodes.ptr[nearby.indexOf(slot).value].transform.m.column(3));
    }
    foreach (index, slot; nearest) {
        DiskPoint from = hud.disk.ptr[index];
        if (from.share > 0) {
            foreach (face; 0 .. FACE_COUNT) {
                MaybeIndex!uint next = graph.neighborSlot(slot, cast(Face) face);
                if (next.exists && next.value > slot && hud.growth.isCounted(next.value) && hud.growth.orderOf.ptr[next.value] < nearest.length && hud.disk.ptr[hud.growth.orderOf.ptr[next.value]].share > 0) {
                    DiskPoint to = hud.disk.ptr[hud.growth.orderOf.ptr[next.value]];
                    float share = lowerOf(from.share, to.share);
                    uint color = faded(CYAN, share * UNEXPLORED_SHARE);
                    if (game.isExplored(graph.idAt(slot)) && game.isExplored(graph.idAt(next.value))) {
                        color = faded(GOLD, share);
                    }
                    hud.line(placed(center, radius, from.at), placed(center, radius, to.at), LINK_THICKNESS * hud.scale, color);
                }
            }
        }
    }
}

Motion!float diskLevel(ref const Game game) {
    return Quaternion.fromAxisAngle(Vec3!float(1, 0, 0), game.camera.pitch.value).toMotion() * game.world.cameraInNearbyFrame().inverse();
}

void drawRoute(ref Hud hud, ref const Game game, ScreenPoint center, float radius) {
    Maybe!Position goal = spotLedTo(game);
    if (goal.exists) {
        const(uint)[] ahead = wayAhead(game);
        ScreenPoint from = center;
        foreach (crumb; ahead[0 .. lowerOf(ahead.length, MOST_SHOWN_CRUMBS)]) {
            ScreenPoint to = placed(center, radius, onDiskOf(game, game.walked.crumbs.ptr[crumb].at));
            hud.line(from, to, NEEDLE_THICKNESS * hud.scale, ROUTE_COLOR);
            from = to;
        }
        ScreenPoint tip = placed(center, radius, onDiskOf(game, goal.value));
        if (ahead.length <= MOST_SHOWN_CRUMBS) {
            hud.line(from, tip, NEEDLE_THICKNESS * hud.scale, ROUTE_COLOR);
        }
        hud.rect(tip.x - ROUTE_DOT * hud.scale, tip.y - ROUTE_DOT * hud.scale, 2 * ROUTE_DOT * hud.scale, 2 * ROUTE_DOT * hud.scale, ROUTE_COLOR);
    }
}

const(char)[] riseText(double rise, char[] buffer) {
    if (rise >= 1) {
        return printed(buffer, ", %.0f up", rise);
    } else if (rise <= -1) {
        return printed(buffer, ", %.0f down", -rise);
    } else {
        return null;
    }
}

void buildRouteLine(ref Hud hud, ref const Game game) {
    Maybe!Position goal = spotLedTo(game);
    if (goal.exists) {
        char[LINE_CAPACITY] buffer;
        char[NAME_CAPACITY] named;
        char[NAME_CAPACITY] raised;
        const(char)[] title = routeTitle(game, named[]);
        const(char)[] rise = riseText(game.inBlocks(riseOf(game, game.sightingOfPosition(goal.value))), raised[]);
        const(char)[] line = printed(buffer[], "%.*s: %.0f blocks%.*s", cast(int) title.length, title.ptr, game.inBlocks(game.route().value.distance.value), cast(int) rise.length, rise.ptr);
        Panel panel = hud.openPanel(Anchor.topRight, hud.textWidth(line), hud.linesIn(line, hud.panelWidth(hud.textWidth(line))));
        hud.row(panel, line, ROUTE_COLOR);
    }
}

void drawBeacons(ref Hud hud, ref const Game game, ScreenPoint center, float radius) {
    foreach (beacon; game.beacons.slice()) {
        Position at = Position(beacon.chunk.node, Motion!float.shiftTo(game.blockCenter(beacon.chunk, beacon.cell)));
        ScreenPoint spot = placed(center, radius, onDiskOf(game, at));
        hud.rect(spot.x - GOAL_DOT * hud.scale, spot.y - GOAL_DOT * hud.scale, 2 * GOAL_DOT * hud.scale, 2 * GOAL_DOT * hud.scale, CYAN);
    }
}

ScreenPoint placed(ScreenPoint center, float radius, ScreenPoint at) {
    return ScreenPoint(center.x + at.x * radius, center.y + at.y * radius);
}

ScreenPoint diskOf(Vec4!float point) {
    float foot = sqrtf(1 + point.c[1] * point.c[1]);
    float over = 1 / (foot + point.c[3]);
    return ScreenPoint(point.c[0] * over, point.c[2] * over);
}

DiskPoint onDisk(Vec4!float point) {
    float height = asinhf(point.c[1]);
    float share = 1 - height * height / (DISK_BAND * DISK_BAND);
    if (!(point.c[3] < DISK_FARTHEST_W) || !(share > 0)) {
        return DiskPoint(ScreenPoint(0, 0), 0);
    } else {
        return DiskPoint(diskOf(point), share);
    }
}
