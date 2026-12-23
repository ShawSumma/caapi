module plugins.babel.babel;

import contract.api : Api, Declare, dataOf;
import contract.binding : bound;
import contract.content : Content, stateOf;
import contract.grounds : GroundKind, HorosphereForm, Risen, typedTile;
import contract.material : Material;
import contract.registry : Entered;
import contract.site : Rhythm, Site, Span, Spot;
import contract.tags : KindTag, kindNamed;
import plugins.turtle.turtle : Switchback, Tread, Turtle, boxOf, floorMod, higherOf, lawn, middle;

enum int CORE = 3;
enum int TREAD_THICKNESS = 3;
enum Switchback STAIR = Switchback(Span(CORE, CORE + 1), Span(CORE + 3, CORE + 4), -6, 6);
enum int TREADS = STAIR.period();
enum int DOOR_TREAD = 3;
enum int PLAZA = 12;
enum int BAND_EVERY = 64;
enum int ROUTE_TURNS = 2;
enum int FOOTING = 12;
immutable Spot SPAWN = Spot(-PLAZA, 0, 1);
enum double COLUMN_SHARE = 0.1;
enum uint COLUMN_EDGES = 2;
enum KindTag COLUMN_TAG = kindNamed("babel:column");

struct Materials {
    Material wall;
    Material step;
    Material band;
    Material light;
    Material plaza;
    Material lawn;
    Material reading;
}

void resolve(const(Content)* content, void* state) {
    stateOf!Materials(state) = content.bound!Materials("babel:materials");
}

Rhythm fromFloor(int above, int span, int lifted) {
    return Rhythm(TREADS, floorMod(DOOR_TREAD + above - lifted, TREADS), span);
}

void core(Turtle tower, Span rising, int lifted, ref const Materials materials) {
    Span wall = Span(-CORE, CORE - 1);
    Span room = Span(-CORE + 1, CORE - 2);
    tower.paint(materials.wall, boxOf(wall, wall, rising));
    tower.paint(materials.band, boxOf(wall, wall, rising), Rhythm(BAND_EVERY, floorMod(BAND_EVERY - 1 - lifted, BAND_EVERY), 1));
    tower.paint(Material.none, boxOf(room, room, rising), fromFloor(1, TREADS - 1, lifted));
    tower.paint(materials.light, boxOf(Span(-1, 0), Span(-1, 0), rising), fromFloor(-1, 1, lifted));
    tower.paint(Material.none, boxOf(Span(CORE - 1, CORE - 1), STAIR.treadAt(DOOR_TREAD).y, rising), fromFloor(1, 3, lifted));
    Span corner = Span(-CORE + 1, -CORE + 1);
    tower.paint(materials.step, boxOf(corner, corner, rising), fromFloor(1, 1, lifted));
    tower.paint(materials.reading, boxOf(corner, corner, rising), fromFloor(2, 1, lifted));
}

void stair(Turtle tower, Span rising, int lifted, ref const Materials materials) {
    foreach (index; 0 .. TREADS) {
        Tread tread = STAIR.treadAt(index);
        tower.paint(materials.step, boxOf(tread.x, tread.y, rising), Rhythm(TREADS, floorMod(index - TREAD_THICKNESS + 1 - lifted, TREADS), TREAD_THICKNESS));
    }
}

void route(Turtle tower) {
    tower.stop(STAIR.landing().high + 2.5f, middle(STAIR.treadAt(0).y), 1);
    foreach (index; 0 .. ROUTE_TURNS * TREADS) {
        Tread tread = STAIR.treadAt(index);
        tower.stop(middle(tread.x), middle(tread.y), index + 1);
    }
}

void column(const(Api)* api, Site base, const(Risen)* risen, const(void)* data) {
    const(Materials)* materials = dataOf!(const(Materials)*)(data);
    Turtle tower = Turtle(api, base);
    int length = tower.edgeCells();
    int lifted = risen.segment * length;
    int plaza = risen.ground - lifted;
    if (plaza >= 0 && plaza < length) {
        tower.fill(materials.wall, boxOf(Span(-PLAZA, PLAZA - 1), Span(-PLAZA, PLAZA - 1), Span(plaza - FOOTING, plaza - 1)));
        tower.paint(materials.plaza, boxOf(Span(-PLAZA, PLAZA - 1), Span(-PLAZA, PLAZA - 1), Span(plaza, plaza)));
    }
    if (plaza < length) {
        Span rising = Span(higherOf(0, plaza), length - 1);
        core(tower, rising, lifted, *materials);
        stair(tower, rising, lifted, *materials);
    }
}

const(Materials)* babelIn(const(void)* data) {
    return cast(const(Materials)*) dataOf!Entered(data).state;
}

void landmark(const(Declare)* declare, Site site, const(void)* data) {
    if (!declare.probeKind(declare, COLUMN_TAG)) {
        const(Materials)* materials = babelIn(data);
        GroundKind kind = {tag: COLUMN_TAG, form: HorosphereForm.upright, tile: &column, data: &materials, size: materials.sizeof};
        declare.horosphere(declare, &kind);
    }
    declare.openHorosphere(declare, site, COLUMN_TAG, COLUMN_EDGES);
}

void world(const(Declare)* declare, Site site, const(void)* data) {
    landmark(declare, site, data);
    declare.tile(declare, &typedTile!(lawn, Material), &babelIn(data).lawn, Material.sizeof);
    Turtle tower = Turtle(&declare.api, declare.columnSite(declare, site));
    route(tower);
    tower.entrance(SPAWN.x, SPAWN.y, SPAWN.z);
}
