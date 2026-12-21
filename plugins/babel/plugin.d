module plugins.babel.plugin;

import contract.api : Api, dataOf, entryOf;
import contract.binding : bound;
import contract.content : Content, FIRST_VERSION, Manifest, ON_BASE, stateOf;
import contract.grounds : HorosphereForm, KindId, Risen, RisingKind, typedTile;
import contract.material : Material;
import contract.registry : Entered, Registry;
import contract.site : Rhythm, Site, Span, Spot;
import contract.tags : tagNamed;
import plugins.turtle.turtle : Tread, Turtle, boxOf, floorMod, higherOf, lawn, middle, treadAround;

enum int CORE = 3;
enum int RING = 5;
enum int SIDE_TREADS = 3;
enum int TREADS = 4 * (SIDE_TREADS + 1);
enum int TREAD_DEPTH = 3;
enum int PLAZA = 12;
enum int BAND_EVERY = 64;
enum int ROUTE_TURNS = 2;
enum int FOOTING = 12;
immutable Spot SPAWN = Spot(-PLAZA, 0, 1);
enum double COLUMN_SHARE = 0.1;
enum uint COLUMN_EDGES = 2;
enum uint COLUMN_TAG = tagNamed("babel:column");
enum string LOOK = "babel:look";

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

void core(Turtle tower, Span rising, int lifted, ref const Materials materials) {
    Span wall = Span(-CORE, CORE - 1);
    Span room = Span(-CORE + 1, CORE - 2);
    tower.paint(materials.wall, boxOf(wall, wall, rising));
    tower.paint(materials.band, boxOf(wall, wall, rising), Rhythm(BAND_EVERY, floorMod(BAND_EVERY - 1 - lifted, BAND_EVERY), 1));
    tower.paint(Material.none, boxOf(room, room, rising), Rhythm(TREADS, floorMod(2 - lifted, TREADS), TREADS - 1));
    tower.paint(materials.light, boxOf(Span(-1, 0), Span(-1, 0), rising), Rhythm(TREADS, floorMod(-lifted, TREADS), 1));
    tower.paint(Material.none, boxOf(Span(0, 1), Span(CORE - 1, CORE - 1), rising), Rhythm(TREADS, floorMod(2 - lifted, TREADS), 3));
    Span corner = Span(-CORE + 1, -CORE + 1);
    tower.paint(materials.step, boxOf(corner, corner, rising), Rhythm(TREADS, floorMod(2 - lifted, TREADS), 1));
    tower.paint(materials.reading, boxOf(corner, corner, rising), Rhythm(TREADS, floorMod(3 - lifted, TREADS), 1));
}

void stair(Turtle tower, Span rising, int lifted, ref const Materials materials) {
    foreach (index; 0 .. TREADS) {
        Tread tread = treadAround(CORE, RING, SIDE_TREADS, index);
        tower.paint(materials.step, boxOf(tread.x, tread.y, rising), Rhythm(TREADS, floorMod(index - TREAD_DEPTH + 1 - lifted, TREADS), TREAD_DEPTH));
    }
}

void route(Turtle tower) {
    tower.stop(CORE + RING + 1.5f, middle(treadAround(CORE, RING, SIDE_TREADS, 0).y), 1);
    foreach (index; 0 .. ROUTE_TURNS * TREADS) {
        Tread tread = treadAround(CORE, RING, SIDE_TREADS, index);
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

void landmark(const(Api)* api, Site site, const(void)* data) {
    const(Materials)* materials = babelIn(data);
    KindId kind = api.horosphere(api, 0, HorosphereForm.upright, COLUMN_TAG, &column, &materials, materials.sizeof);
    api.openHorosphere(api, site, kind, COLUMN_EDGES);
}

void world(const(Api)* api, Site site, const(void)* data) {
    landmark(api, site, data);
    api.tile(api, &typedTile!(lawn, Material), &babelIn(data).lawn, Material.sizeof);
    api.worldLook(api, LOOK);
    Turtle tower = Turtle(api, site).columnSite();
    route(tower);
    tower.entrance(SPAWN.x, SPAWN.y, SPAWN.z);
}

immutable Manifest MANIFEST = Manifest("babel", FIRST_VERSION, ON_BASE[], null, &resolve, null, null, import("plugins/babel/babel.decl"), import("plugins/babel/babel.content"), Materials.sizeof);

pragma(mangle, entryOf!__MODULE__) void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    registry.addDebug(registry, "babel", "Babel", &world);
    RisingKind rising = RisingKind(COLUMN_SHARE, HorosphereForm.upright, COLUMN_TAG, &column, LOOK);
    registry.addKind(registry, "babel", &rising);
    registry.addLandmark(registry, "babel", &landmark);
}
