module plugins.blocks.river;

import contract.material : Material;
import contract.site : SitePart, Span;
import plugins.blocks.blocks : FRONT, Materials, ROAD_HALF, Root, SIDEWALK_WIDTH, isRiver;
import plugins.blocks.subway : Arm, Service, at;
import plugins.turtle.turtle : Along, Turtle, mixed, roll, upright;

enum ulong LANDING_SALT = 0x4C414E44;
enum double LANDING_SHARE = 0.5;
enum int CHANNEL = 6;
enum int BED = -6;
enum Span WATER = Span(-5, -4);
enum Span OVER_WATER = Span(-3, 0);
enum Span UNDER_DECK = Span(-3, -2);
enum int LANDING_TREADS = 4;
enum int LANDING_TREAD = 2;
enum Span LANDING_WIDTH = Span(CHANNEL - 2, CHANNEL - 1);
enum int CHORD = 4;
enum int CHORD_END = 4;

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
    foreach (step; 0 .. LANDING_TREADS) {
        int from = step * LANDING_TREAD;
        arm.paint(materials.quay, LANDING_WIDTH, Span(from, from + LANDING_TREAD - 1), Span(BED, -step - 1));
    }
    arm.paint(Material.none, at(CHANNEL), Span(0, LANDING_TREAD - 1), at(1));
}

void bridge(ref const Arm arm, int far, ref const Materials materials) {
    Span road = Span(far - ROAD_HALF + 1, far);
    Span walk = Span(road.low - SIDEWALK_WIDTH, road.low - 1);
    Span wide = Span(0, CHANNEL);
    Span edge = at(walk.low);
    arm.paint(Material.none, wide, Span(walk.low, far), at(0));
    arm.paint(materials.road, wide, road, at(-1));
    arm.paint(materials.sidewalk, wide, walk, Span(-1, 0));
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
    foreach (index, ref arm; arms) {
        if (arm.isRunning()) {
            bridge(arm, far, root.materials);
            if (!arms[1 - index].isRunning() && roll(own, LANDING_SALT) < LANDING_SHARE) {
                landing(arm, root.materials);
            }
        }
    }
}
