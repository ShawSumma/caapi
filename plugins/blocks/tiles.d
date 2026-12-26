module plugins.blocks.tiles;

import contract.api : Api;
import contract.grounds : Risen;
import contract.material : Material;
import contract.site : Site, SitePart, Span;
import plugins.blocks.blocks : District, FRONT, ROAD_HALF, Root, SIDEWALK_WIDTH, Streets, bend, districtAt, inward;
import plugins.blocks.lots : Planning, TilePlan, planTile, plantLot;
import plugins.blocks.parks : parkTrees, parkland, streetTree;
import plugins.blocks.river : river;
import plugins.blocks.service : service;
import plugins.blocks.subway : Below, Five, belowOf, entrancesOf, hasEntrances, subway;
import plugins.turtle.turtle : FACE_CORNERS, Turtle, at, boxOf, cornersOf, mixed, probeTaken, roll, upright;

enum ulong TREES_SALT = 0x297A2D39;
enum ulong LAMP_SALT = 0x4C414D50;
enum int TREE_ALONG = 4;
enum int LAMP_TOP = 5;

enum Kerbside : ubyte {
    free,
    kept,
}

void streetLamp(Turtle tower, int cell, ref const Root root) {
    tower.paint(root.materials.frame, boxOf(at(cell), at(cell), Span(1, LAMP_TOP - 1)));
    tower.paint(root.materials.tunnelLight, boxOf(at(cell), at(cell), at(LAMP_TOP)));
}

void crossing(Turtle tower, ref const Root root) {
    Span road = inward(tower, 0, ROAD_HALF - 1);
    foreach (away; [ROAD_HALF, FRONT]) {
        Span line = inward(tower, away, away);
        tower.paint(root.materials.marking, boxOf(road, line, at(-1)));
        tower.paint(root.materials.marking, boxOf(line, road, at(-1)));
    }
}

Span sidewalkOf(Turtle tower) {
    return inward(tower, ROAD_HALF, FRONT - 1);
}

ulong quarterHash(Turtle corner) {
    return mixed(corner.probeHash(SitePart.vertex), corner.probeHash(SitePart.face));
}

void paved(Turtle corner, Kerbside kerbside, ref const Root root) {
    Turtle tower = upright(corner);
    Span road = inward(tower, 0, ROAD_HALF - 1);
    Span sidewalk = sidewalkOf(tower);
    bend(tower, root.materials.sidewalk, sidewalk, Span(-1, 0));
    bend(tower, root.materials.road, road, at(-1));
    tower.paint(Material.none, boxOf(at(sidewalk.high), at(sidewalk.high), at(0)));
    tower.paint(root.materials.road, boxOf(at(sidewalk.high), at(sidewalk.high), at(-1)));
    crossing(tower, root);
    final switch (kerbside) {
        case Kerbside.free:
            if (roll(quarterHash(corner), LAMP_SALT) < root.tuning.lampOdds) {
                streetLamp(tower, sidewalk.low, root);
            }
            break;
        case Kerbside.kept:
            break;
    }
}

Kerbside kerbsideAt(Turtle corner, uint index, Five entrances, ref const Root root) {
    if (entrances.has(index) || probeTaken(corner, root.risen)) {
        return Kerbside.kept;
    } else {
        return Kerbside.free;
    }
}

void streets(ref const Turtle[FACE_CORNERS] corners, Five entrances, ref const Root root) {
    foreach (index, corner; corners) {
        paved(corner, kerbsideAt(corner, cast(uint) index, entrances, root), root);
    }
}

void streetTrees(ref const Turtle[FACE_CORNERS] corners, ref const District district, Five entrances, ref const Root root) {
    foreach (index, corner; corners) {
        if (kerbsideAt(corner, cast(uint) index, entrances, root) == Kerbside.free && roll(quarterHash(corner), TREES_SALT) < district.streetTrees) {
            int kerb = sidewalkOf(upright(corner)).high;
            streetTree(corner, kerb, TREE_ALONG, root.materials);
            streetTree(corner, TREE_ALONG, kerb, root.materials);
        }
    }
}

void tile(const(Api)* api, Site site, ref const Risen risen, ref const Root root) {
    tileAt(Turtle(api, site), root);
}

void tileAt(Turtle face, ref const Root root) {
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    const(District)* district = districtAt(face, root.blocks.zoning);
    Below below = belowOf(corners, *district, root.tuning);
    Five entrances;
    if (hasEntrances(below)) {
        entrances = entrancesOf(corners, root);
    }
    final switch (district.streets) {
        case Streets.paved:
            streets(corners, entrances, root);
            break;
        case Streets.paths:
            parkland(corners, root);
            break;
    }
    foreach (index, corner; corners) {
        subway(corners, cast(uint) index, below, entrances, root);
        service(corners, cast(uint) index, below, root);
        river(corner, root);
    }
    TilePlan plan;
    planTile!(Planning.painting)(corners, *district, root, plan);
    final switch (district.streets) {
        case Streets.paved:
            streetTrees(corners, *district, entrances, root);
            break;
        case Streets.paths:
            parkTrees(corners, *district, root);
            break;
    }
    foreach (ref lot; plan.slice()) {
        plantLot(lot, root.materials);
    }
}
