module plugins.blocks.river;

import contract.material : Material;
import contract.site : SitePart, Span;
import plugins.blocks.blocks : FRONT, Materials, ROAD_HALF, Root, SIDEWALK_WIDTH, Streets, hasPaths, isRiver;
import plugins.blocks.subway : Arm, Service;
import plugins.turtle.turtle : Along, Turtle, at, mixed, roll, upright;

enum ulong LANDING_SALT = 0x4C414E44;
enum ulong BRIDGE_SALT = 0x42524944;
enum double LANDING_ODDS = 0.5;
enum int CHANNEL = 6;
enum int BED = -6;
enum Span WATER = Span(-5, -4);
enum Span OVER_WATER = Span(-3, 0);
enum Span UNDER_DECK = Span(-3, -2);
enum int LANDING_STEPS = 4;
enum int LANDING_DEPTH = 2;
enum Span LANDING_WIDTH = Span(CHANNEL - 2, CHANNEL - 1);
enum int CHORD = 4;
enum int CHORD_END = 4;
enum int PARAPET_PIER = 3;
enum int GIRDER_POSTS = 3;
enum int RAIL = 2;
enum int LAMP_POST = 4;

void bank(ref const Arm arm, int far, ref const Materials materials) {
    arm.paint(materials.quay, Span(0, CHANNEL), Span(0, far), Span(BED, 0));
    arm.paint(materials.sidewalk, at(CHANNEL + 1), Span(0, far - FRONT), Span(-1, 0));
    arm.paint(materials.frame, at(CHANNEL), Span(0, far - FRONT), at(1));
}

void channel(ref const Arm arm, int far, ref const Materials materials) {
    Span wide = Span(0, CHANNEL - 1);
    Span reach = Span(0, far);
    arm.paint(materials.pondBed, wide, reach, at(BED));
    arm.paint(materials.water, wide, reach, WATER);
    arm.paint(Material.none, wide, reach, OVER_WATER);
}

void landing(ref const Arm arm, ref const Materials materials) {
    foreach (step; 0 .. LANDING_STEPS) {
        int from = step * LANDING_DEPTH;
        arm.paint(materials.quay, LANDING_WIDTH, Span(from, from + LANDING_DEPTH - 1), Span(BED, -step - 1));
    }
    arm.paint(Material.none, at(CHANNEL), Span(0, LANDING_DEPTH - 1), at(1));
}

enum BridgeKind : ubyte {
    truss,
    arch,
    timber,
    girder,
}

BridgeKind bridgeKindOf(Turtle edge) {
    return cast(BridgeKind)(mixed(edge.probeHash(SitePart.edge), BRIDGE_SALT) % (BridgeKind.max + 1));
}

Streets crossedBy(Turtle face, Turtle beside, ref const Root root) {
    if (hasPaths(face, root.blocks.zoning) && hasPaths(beside, root.blocks.zoning)) {
        return Streets.paths;
    } else {
        return Streets.paved;
    }
}

void bridge(ref const Arm arm, int far, BridgeKind kind, Streets street, ref const Materials materials) {
    Span road = Span(far - ROAD_HALF + 1, far);
    Span walk = Span(road.low - SIDEWALK_WIDTH, road.low - 1);
    Span wide = Span(0, CHANNEL);
    Span edge = at(walk.low);
    arm.paint(Material.none, wide, Span(walk.low, far), at(0));
    final switch (street) {
        case Streets.paved:
            arm.paint(materials.road, wide, road, at(-1));
            arm.paint(materials.sidewalk, wide, walk, Span(-1, 0));
            break;
        case Streets.paths:
            arm.paint(materials.bench, wide, Span(walk.low, far), Span(-1, 0));
            break;
    }
    final switch (kind) {
        case BridgeKind.truss:
            truss(arm, wide, edge, materials);
            break;
        case BridgeKind.arch:
            arch(arm, wide, edge, Span(walk.low, far), materials);
            break;
        case BridgeKind.timber:
            timber(arm, edge, materials);
            break;
        case BridgeKind.girder:
            girder(arm, wide, edge, materials);
            break;
    }
}

void arch(ref const Arm arm, Span wide, Span edge, Span deck, ref const Materials materials) {
    arm.paint(materials.quay, wide, edge, at(1));
    arm.paint(materials.quay, at(0), edge, Span(1, PARAPET_PIER));
    arm.paint(materials.quay, at(CHANNEL), edge, Span(1, PARAPET_PIER));
    arm.paint(materials.quay, Span(CHANNEL - 3, CHANNEL - 1), deck, at(-2));
    arm.paint(materials.quay, at(CHANNEL - 1), deck, at(-3));
}

void timber(ref const Arm arm, Span edge, ref const Materials materials) {
    int post = 0;
    while (post <= CHANNEL) {
        arm.paint(materials.trunk, at(post), edge, Span(1, RAIL));
        post += 2;
    }
    arm.paint(materials.bench, Span(0, CHANNEL), edge, at(RAIL));
    arm.paint(materials.trunk, at(CHANNEL), edge, Span(1, LAMP_POST - 1));
    arm.paint(materials.boreLight, at(CHANNEL), edge, at(LAMP_POST));
}

void girder(ref const Arm arm, Span wide, Span edge, ref const Materials materials) {
    arm.paint(materials.frame, wide, edge, at(1));
    int post = 0;
    while (post <= CHANNEL) {
        arm.paint(materials.frame, at(post), edge, Span(1, RAIL));
        post += GIRDER_POSTS;
    }
    arm.paint(materials.tunnelLight, at(CHANNEL), edge, at(RAIL + 1));
}

void truss(ref const Arm arm, Span wide, Span edge, ref const Materials materials) {
    arm.paint(materials.bridge, wide, edge, at(1));
    arm.paint(materials.bridge, at(0), edge, Span(1, CHORD));
    arm.paint(materials.bridge, Span(0, CHORD_END), edge, at(CHORD));
    arm.paint(materials.bridge, at(CHORD_END + 1), edge, Span(1, CHORD - 1));
}

void river(Turtle corner, ref const Root root) {
    Turtle tower = upright(corner);
    int far = tower.column().high;
    ulong own = mixed(corner.probeHash(SitePart.face), corner.probeHash(SitePart.vertex));
    Arm[2] arms = [Arm(tower, Along.x, Service.idle, own), Arm(tower, Along.y, Service.idle, own)];
    if (isRiver(corner, root.tuning)) {
        arms[0].service = Service.running;
    }
    if (isRiver(corner.right(), root.tuning)) {
        arms[1].service = Service.running;
    }
    foreach (ref arm; arms) {
        if (arm.isRunning()) {
            bank(arm, far, root.materials);
        }
    }
    foreach (ref arm; arms) {
        if (arm.isRunning()) {
            channel(arm, far, root.materials);
        }
    }
    Turtle[2] edges = [corner, corner.right()];
    Turtle[2] beside = [corner.left(), corner.right()];
    foreach (index, ref arm; arms) {
        if (arm.isRunning()) {
            bridge(arm, far, bridgeKindOf(edges[index]), crossedBy(corner, beside[index], root), root.materials);
            if (!arms[1 - index].isRunning() && roll(own, LANDING_SALT) < LANDING_ODDS) {
                landing(arm, root.materials);
            }
        }
    }
}
