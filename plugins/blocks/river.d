module plugins.blocks.river;

import common.material : Material;
import common.worldgen.site : SitePart, Span;
import plugins.blocks.blocks : FRONT, Materials, ROAD_HALF, Root, SIDEWALK_WIDTH, Streets, hasPaths, isRiver, probeRootVertex;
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

void bank(ref const Arm arm, Span reach, Span open, ref const Materials materials) {
    arm.paint(materials.quay, Span(0, CHANNEL), reach, Span(BED, WATER.high));
    arm.paint(materials.quay, Span(0, CHANNEL), open, OVER_WATER);
    Span walk = Span(open.low, reach.high - FRONT);
    if (walk.low <= walk.high) {
        arm.paint(materials.sidewalk, at(CHANNEL + 1), walk, Span(-1, 0));
    }
}

void rail(ref const Arm arm, int far, ref const Materials materials) {
    arm.paint(materials.frame, at(CHANNEL), Span(0, far - FRONT), at(1));
}

void channel(ref const Arm arm, Span reach, Span open, ref const Materials materials) {
    Span wide = Span(0, CHANNEL - 1);
    arm.paint(materials.pondBed, wide, reach, at(BED));
    arm.paint(materials.water, wide, reach, WATER);
    arm.paint(Material.none, wide, open, OVER_WATER);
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

int walkEdgeOf(int far) {
    return far - ROAD_HALF + 1 - SIDEWALK_WIDTH;
}

void deck(ref const Arm arm, int far, Streets street, ref const Materials materials) {
    Span road = Span(far - ROAD_HALF + 1, far);
    Span walk = Span(walkEdgeOf(far), road.low - 1);
    Span wide = Span(0, CHANNEL);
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
}

void parapet(ref const Arm arm, int far, BridgeKind kind, ref const Materials materials) {
    Span wide = Span(0, CHANNEL);
    Span edge = at(walkEdgeOf(far));
    final switch (kind) {
        case BridgeKind.truss:
            truss(arm, wide, edge, materials);
            break;
        case BridgeKind.arch:
            arch(arm, wide, edge, Span(edge.low, far), materials);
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

bool isCovered(Turtle corner, ref const Root root) {
    return probeRootVertex(corner, root) || corner.probeRising().exists;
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
    if (arms[0].isRunning() || arms[1].isRunning()) {
        Turtle[2] edges = [corner, corner.right()];
        Turtle[2] beside = [corner.left(), corner.right()];
        Streets[2] streets = [crossedBy(corner, beside[0], root), crossedBy(corner, beside[1], root)];
        if (isCovered(corner, root)) {
            waters(arms, Span(0, far), Span(walkEdgeOf(far), far), root.materials);
            decks(arms, far, streets, root.materials);
        } else {
            waters(arms, Span(0, far), Span(0, far), root.materials);
            decks(arms, far, streets, root.materials);
            shores(arms, far, own, edges, root.materials);
        }
    }
}

void waters(ref const Arm[2] arms, Span reach, Span open, ref const Materials materials) {
    foreach (ref arm; arms) {
        if (arm.isRunning()) {
            bank(arm, reach, open, materials);
        }
    }
    foreach (ref arm; arms) {
        if (arm.isRunning()) {
            channel(arm, reach, open, materials);
        }
    }
}

void decks(ref const Arm[2] arms, int far, Streets[2] streets, ref const Materials materials) {
    foreach (index, ref arm; arms) {
        if (arm.isRunning()) {
            deck(arm, far, streets[index], materials);
        }
    }
}

void shores(ref const Arm[2] arms, int far, ulong own, Turtle[2] edges, ref const Materials materials) {
    foreach (index, ref arm; arms) {
        if (arm.isRunning()) {
            rail(arm, far, materials);
            parapet(arm, far, bridgeKindOf(edges[index]), materials);
            if (!arms[1 - index].isRunning() && roll(own, LANDING_SALT) < LANDING_ODDS) {
                landing(arm, materials);
            }
        }
    }
}
