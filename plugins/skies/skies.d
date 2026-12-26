module plugins.skies.skies;

import contract.api : Api, Declare, dataOf;
import contract.binding : List, bound, settingsOf;
import contract.content : Content, stateOf;
import contract.grounds : GroundKind, HorosphereForm, Risen, Thickness, typedTile;
import contract.material : Material;
import contract.registry : Entered;
import contract.site : Site, SitePart, Spot;
import contract.tags : KindTag;
import contract.trees : GreatTree;
import plugins.connector.connector : Connection, connect, probeUnderFlight;
import plugins.connector.settings : ConnectorMaterials = Materials, connectorOf;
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
    double pitShare;
    double moundShare;
    double beaconOdds;
    double formShare;
    double plantOdds;
    double treeOdds;
    double plankShare;
    double deckShare;
    double stairOdds;
    double lanternOdds;
    double crust;
    double abyss;
}

struct Skies {
    Materials materials;
    Tuning tuning;
    ConnectorMaterials connector;
}

void resolve(const(Content)* content, void* state) {
    Skies* skies = &stateOf!Skies(state);
    skies.connector = connectorOf(content);
    skies.materials = content.bound!Materials("skies:materials");
    skies.tuning = content.settingsOf!Tuning("skies");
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
    connect(Turtle(api, site), *risen, risen.tag.value, Connection.rolled(&dataOf!(const(Skies)*)(data).connector));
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

void world(alias tile, KindTag tag, string look)(const(Declare)* declare, Site site, const(void)* data) {
    const(Skies)* skies = cast(const(Skies)*) dataOf!Entered(data).state;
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
