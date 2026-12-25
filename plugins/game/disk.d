module plugins.game.disk;

import core.stdc.math : asinhf, sqrtf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : clamped, lowerOf;
import base.vector3 : Vec3;
import client.camera : Quaternion;
import client.drawing : ScreenPoint;
import client.world : LocalWorld;
import common.graph : Graph;
import common.position : Position;
import common.traversal : NearbyScratch;
import common.worldgen.structure : nodeToNode;
import contract.material : Material;
import geometry.honeycomb : FACE_COUNT, Face;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.crafting.items : itemOf;
import plugins.game.game : Game;
import plugins.game.hud : Anchor, BLACK, CYAN, GOLD, Hud, NEEDLE_THICKNESS, PANEL, RIM, ROUTE_COLOR, WHITE, faded, swatchOf;
import plugins.game.marks : goalPosition, ledTo;
import plugins.game.usables : isUsable;

enum uint GROWTH_STEPS = 5;
enum size_t MOST_DISK_NODES = 1 << 14;
enum float DISK_SHARE = 0.13f;
enum float DISK_BAND = 1.2f;
enum float DISK_FARTHEST_W = 200;
enum float LINK_THICKNESS = 0.7f;
enum float UNEXPLORED_SHARE = 0.25f;
enum float ROUTE_CORRIDOR = 0.06f;
enum float ROUTE_DOT = 2;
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
}

void drawDisk(ref Hud hud, ref const Game game, ScreenPoint center, float radius) {
    hud.circle(center, radius, PANEL, RIM);
    if (game.world.cameraNearbyIndex().exists) {
        hud.growth.update(game.world);
        drawDiskNodes(hud, game, center, radius);
        drawRoute(hud, game, center, radius);
        drawFixtures(hud, game, center, radius);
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
    foreach (index; 0 .. game.marks.length + 1) {
        Maybe!Position target = game.goalPosition(cast(uint) index);
        if (target.exists) {
            uint color = GOLD;
            if (index == 0) {
                color = WHITE;
            }
            if (game.led == MaybeIndex!uint.of(cast(uint) index)) {
                color = ROUTE_COLOR;
            }
            ScreenPoint at = placed(center, radius, onDiskOf(game, target.value));
            hud.rect(at.x - GOAL_DOT * hud.scale, at.y - GOAL_DOT * hud.scale, 2 * GOAL_DOT * hud.scale, 2 * GOAL_DOT * hud.scale, color);
        }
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
    Maybe!Position target = game.ledTo();
    if (target.exists) {
        ScreenPoint end = onDiskOf(game, target.value);
        foreach (index; 0 .. hud.disk.length) {
            DiskPoint node = hud.disk.ptr[index];
            if (node.share > 0 && apartFromRoute(node.at, end) < ROUTE_CORRIDOR) {
                ScreenPoint at = placed(center, radius, node.at);
                hud.rect(at.x - ROUTE_DOT * hud.scale, at.y - ROUTE_DOT * hud.scale, 2 * ROUTE_DOT * hud.scale, 2 * ROUTE_DOT * hud.scale, faded(ROUTE_COLOR, node.share));
            }
        }
        ScreenPoint tip = placed(center, radius, end);
        hud.line(center, tip, NEEDLE_THICKNESS * hud.scale, ROUTE_COLOR);
        hud.rect(tip.x - 2 * ROUTE_DOT * hud.scale, tip.y - 2 * ROUTE_DOT * hud.scale, 4 * ROUTE_DOT * hud.scale, 4 * ROUTE_DOT * hud.scale, ROUTE_COLOR);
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

float apartFromRoute(ScreenPoint point, ScreenPoint end) {
    float length = end.x * end.x + end.y * end.y;
    float along = 0;
    if (length > 0) {
        along = clamped((point.x * end.x + point.y * end.y) / length, 0.0f, 1.0f);
    }
    float dx = point.x - along * end.x;
    float dy = point.y - along * end.y;
    return sqrtf(dx * dx + dy * dy);
}
