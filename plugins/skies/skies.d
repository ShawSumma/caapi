module plugins.skies.skies;

import base.list : List;
import common.look : Look;
import common.material : Material;
import common.worldgen.api : Api, Declare, dataOf;
import common.worldgen.greattree : GreatTree;
import common.worldgen.grounds : GroundKind, HorosphereForm, Risen, Thickness, typedTile;
import common.worldgen.site : Site, SitePart, Spot;
import common.worldgen.tags : KindTag;
import common.worldgen.world : Entered;
import plugins.connector.connector : Connection, connect, probeUnderFlight;
import plugins.connector.settings : ConnectorMaterials = Materials;
import plugins.turtle.turtle : CORNER_WAYS, Turtle, aroundCorner, probeTaken, upright;

enum double RISING_SHARE = 1.0 / 3;
enum int FLOOR = -1;
enum size_t MOST_PALETTES = 8;
enum size_t MOST_PLANTS = 6;
immutable Spot SPAWN = Spot(9, 9, 0);

struct Palette {
    Material floor;
    Material step;
    Material accent;
    Material light;
}

struct Biome {
    Material paving;
    Material cover;
    Material path;
    Material stone;
    Material accent;
    Material light;
    List!(Material, MOST_PLANTS) plants;
    GreatTree tree;
}

struct Materials {
    Material water;
    List!(Palette, MOST_PALETTES) terraces;
    List!(Biome, MOST_PALETTES) garden;
    List!(Palette, MOST_PALETTES) trellis;
}

struct Tuning {
    double pitShare = 0.2;
    double moundShare = 0.35;
    double beaconOdds = 0.35;
    double formShare = 0.4;
    double plantOdds = 0.16;
    double treeOdds = 0.5;
    double plankShare = 0.4;
    double deckShare = 0.25;
    double stairOdds = 0.3;
    double lanternOdds = 0.3;
    double crust = 3;
    double abyss = 9;
}

struct Skies {
    Materials materials;
    Tuning tuning;
    ConnectorMaterials connector;
}

struct Root {
    ulong plain;
    const(Skies)* skies;
}

void risenTile(alias tile)(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    Root root = Root(0, dataOf!(const(Skies)*)(data));
    tile(api, site, *risen, root);
}

void foot(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    connect(Turtle(api, site), *risen, risen.tag, Connection.rolled(&dataOf!(const(Skies)*)(data).connector));
}

bool isByPlain(Turtle corner, ref const Root root) {
    Turtle[CORNER_WAYS] quarters = aroundCorner(corner);
    size_t index = 0;
    while (index < CORNER_WAYS && quarters[index].probeHash(SitePart.face) != root.plain) {
        index += 1;
    }
    return index < CORNER_WAYS;
}

bool probeKept(Turtle corner, ref const Risen risen, ref const Root root) {
    return isByPlain(corner, root) || probeHeld(corner, risen, root);
}

bool probeHeld(Turtle corner, ref const Risen risen, ref const Root root) {
    return corner.probePort() || probeTaken(corner, risen) || probeUnderFlight(corner, risen, root.skies.connector);
}

void world(alias tile, KindTag tag, alias lookOf)(const(Declare)* declare, Site site, const(Entered)* entered) {
    const(Skies)* skies = cast(const(Skies)*) entered.state;
    Look look = lookOf();
    Turtle at = Turtle(&declare.api, site);
    Root root = Root(at.probeHash(SitePart.face), skies);
    GroundKind kind = {tag: tag, form: HorosphereForm.solid, tile: &typedTile!(tile, Root), data: &root, size: Root.sizeof};
    declare.horosphere(declare, &kind);
    declare.rooted(declare, tag);
    declare.crust(declare, KindTag.init, Thickness.thick, skies.tuning.crust);
    declare.abyss(declare, KindTag.init, skies.tuning.abyss);
    declare.look(declare, tag, look);
    declare.worldLook(declare, look);
    upright(at).entrance(SPAWN.x, SPAWN.y, SPAWN.z);
}
