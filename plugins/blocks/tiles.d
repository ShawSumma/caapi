module plugins.blocks.tiles;

import contract.api : Api;
import contract.grounds : Risen;
import contract.material : Material;
import contract.site : Site, SitePart, Span;
import plugins.blocks.blocks : District, FRONT, ROAD_HALF, Root, SIDEWALK_WIDTH, Streets, bend, districtAt, inward;
import plugins.blocks.lots : Planning, TilePlan, planTile;
import plugins.blocks.river : river;
import plugins.blocks.subway : Below, Five, belowOf, entrancesOf, hasEntrances, subway;
import plugins.turtle.turtle : FACE_CORNERS, Turtle, at, boxOf, cornersOf, mixed, roll, upright;

enum ulong TREES_SALT = 0x297A2D39;
enum ulong LAMP_SALT = 0x4C414D50;
enum int TREE_ALONG = 4;
enum int LAMP_TOP = 5;

enum Kerbside : ubyte {
    free,
    entrance,
}

void streetTree(Turtle tower, int x, int y, ref const Root root) {
    tower.paint(root.materials.leaves, boxOf(Span(x - 1, x + 1), Span(y - 1, y + 1), Span(5, 7)));
    tower.paint(root.materials.leaves, boxOf(at(x), at(y), at(8)));
    tower.paint(root.materials.trunk, boxOf(at(x), at(y), Span(1, 6)));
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

void paved(Turtle corner, ref const District district, Kerbside kerbside, ref const Root root) {
    Turtle tower = upright(corner);
    Span road = inward(tower, 0, ROAD_HALF - 1);
    Span sidewalk = inward(tower, ROAD_HALF, FRONT - 1);
    ulong hash = mixed(corner.probeHash(SitePart.vertex), corner.probeHash(SitePart.face));
    bend(tower, root.materials.sidewalk, sidewalk, Span(-1, 0));
    bend(tower, root.materials.road, road, at(-1));
    tower.paint(Material.none, boxOf(at(sidewalk.high), at(sidewalk.high), at(0)));
    tower.paint(root.materials.road, boxOf(at(sidewalk.high), at(sidewalk.high), at(-1)));
    crossing(tower, root);
    final switch (kerbside) {
        case Kerbside.free:
            if (roll(hash, TREES_SALT) < district.streetTrees) {
                streetTree(tower, sidewalk.high, TREE_ALONG, root);
                streetTree(tower, TREE_ALONG, sidewalk.high, root);
            }
            if (roll(hash, LAMP_SALT) < root.tuning.lampOdds) {
                streetLamp(tower, sidewalk.low, root);
            }
            break;
        case Kerbside.entrance:
            break;
    }
}

void paths(Turtle corner, ref const District district, Kerbside kerbside, ref const Root root) {
    Turtle tower = upright(corner);
    Span verge = inward(tower, ROAD_HALF, FRONT - 1);
    ulong hash = mixed(corner.probeHash(SitePart.vertex), corner.probeHash(SitePart.face));
    bend(tower, root.materials.park, verge, Span(-1, 0));
    bend(tower, root.materials.path, inward(tower, 0, ROAD_HALF - 1), Span(-1, 0));
    final switch (kerbside) {
        case Kerbside.free:
            if (roll(hash, TREES_SALT) < district.streetTrees) {
                streetTree(tower, verge.low, TREE_ALONG, root);
                streetTree(tower, TREE_ALONG, verge.low, root);
            }
            break;
        case Kerbside.entrance:
            break;
    }
}

void street(Turtle corner, ref const District district, Kerbside kerbside, ref const Root root) {
    final switch (district.streets) {
        case Streets.paved:
            paved(corner, district, kerbside, root);
            break;
        case Streets.paths:
            paths(corner, district, kerbside, root);
            break;
    }
}

void tile(const(Api)* api, Site site, ref const Risen risen, ref const Root root) {
    tileAt(Turtle(api, site), root);
}

void tileAt(Turtle face, ref const Root root) {
    Turtle[FACE_CORNERS] corners = cornersOf(face);
    const(District)* district = districtAt(face, root.blocks.zoning);
    Below below = belowOf(corners, root.tuning);
    Five entrances;
    if (hasEntrances(below)) {
        entrances = entrancesOf(corners, root);
    }
    foreach (index, corner; corners) {
        Kerbside kerbside = Kerbside.free;
        if (entrances.has(cast(uint) index)) {
            kerbside = Kerbside.entrance;
        }
        street(corner, *district, kerbside, root);
        subway(corners, cast(uint) index, below, entrances, root);
        river(corner, root);
    }
    TilePlan plan;
    planTile!(Planning.painting)(corners, *district, root, plan);
}
