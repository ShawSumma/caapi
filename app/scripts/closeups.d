module app.scripts.closeups;

import app.script : Script, degrees, materialNamed;
import app.scripts.areapaths : areaOf, generatedCell, pathAt, upright;
import app.scripts.citysides : Sided, isUnderBridge;
import app.scripts.grounds : groundsAround;
import app.scripts.views : viewColumn;
import walk = app.scripts.walk;
import base.array : Array;
import base.maybe : Maybe;
import client.tilepaint : FACE_CORNERS;
import common.graph : Graph;
import common.worldgen.structure : SiteFrame, faceSite, forwarded, turnSite;
import contract.material : Material;
import contract.site : Turn;
import geometry.honeycomb : Face;
import plugins.game.areas : AreaId;
import plugins.library.flights : LIBRARY_STORY;

enum size_t CLOSEUP_FACES = 400;
enum int BRIDGE_WALK_Z = 8;
enum int BRIDGE_RAIL = 2;
enum string OFFICES_AREA = "blocks:offices-area";
enum float OFFICE_ACROSS = 5.5f;
enum float OFFICE_HEIGHT = 2.5f;
enum int LIBRARY_BOTTOM = -12;
enum int LIBRARY_STORIES = 4;
enum int RACK_X = 2;
enum int RACK_Y = 2;
enum int RACK_Z = 2;
enum int RIM_CELL = 7;
enum int RIM_Z = 3;

struct Quarter {
    SiteFrame column;
    int floor;
}

bool isBridgeOf(string rail)(ref Script world, Sided end) {
    return isUnderBridge(world, end) && end.holds(world, 0, BRIDGE_RAIL, BRIDGE_WALK_Z, rail);
}

bool isCellOf(ref Script world, SiteFrame column, int x, int y, int z, string material) {
    return generatedCell(world, column, x, y, z) == Maybe!Material.of(world.game.materialNamed(material));
}

Maybe!int officeFloor(ref Script world, SiteFrame column) {
    if (pathAt(world, walk.columnPosition(world, column, OFFICE_ACROSS, OFFICE_ACROSS, OFFICE_HEIGHT)).leaf() == Maybe!AreaId.of(areaOf(world.game, OFFICES_AREA).value)) {
        return Maybe!int.of(0);
    } else {
        return Maybe!int.init;
    }
}

Maybe!int stockFloor(string held)(ref Script world, SiteFrame column) {
    int story = 0;
    while (story < LIBRARY_STORIES && !isCellOf(world, column, RACK_X, RACK_Y, LIBRARY_BOTTOM + story * LIBRARY_STORY + RACK_Z, held)) {
        story += 1;
    }
    if (story < LIBRARY_STORIES) {
        return Maybe!int.of(LIBRARY_BOTTOM + story * LIBRARY_STORY);
    } else {
        return Maybe!int.init;
    }
}

Maybe!int hungFloor(string hanging)(ref Script world, SiteFrame column) {
    if (isCellOf(world, column, RIM_CELL, RIM_CELL, RIM_Z, hanging)) {
        return Maybe!int.of(0);
    } else {
        return Maybe!int.init;
    }
}

Maybe!Quarter ensureQuarter(alias floorIn, size_t faces = CLOSEUP_FACES)(ref Script view) {
    Graph* graph = &view.game.world.graph;
    Array!uint grounds = groundsAround(view, faces);
    Maybe!Quarter found;
    foreach (ground; grounds.slice()) {
        SiteFrame corner = faceSite(ground, Face.first);
        foreach (index; 0 .. FACE_CORNERS) {
            if (!found.exists) {
                SiteFrame column = upright(*graph, corner);
                Maybe!int floor = floorIn(view, column);
                if (floor.exists) {
                    found = Maybe!Quarter.of(Quarter(column, floor.value));
                }
                corner = graph.view.turnSite(forwarded(corner, 1), Turn.right);
            }
        }
    }
    grounds.release();
    return found;
}

void quarterView(string world, alias floorIn, float x, float y, float z, float toX, float toY, double pitch)(ref Script view) {
    view.structure(world);
    Maybe!Quarter found = ensureQuarter!floorIn(view);
    view.check(found.exists, "no such room lies among the %zu faces nearest the start of %s", CLOSEUP_FACES, world.ptr);
    if (found.exists) {
        float eye = found.value.floor + z;
        viewColumn(view, found.value.column, x, y, eye, toX, toY, eye);
        view.look(degrees(0), degrees(pitch));
        view.step();
    }
}
