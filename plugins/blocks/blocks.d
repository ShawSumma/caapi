module plugins.blocks.blocks;

import contract.api : Api, dataOf;
import contract.binding : List, bound, settingsOf;
import contract.content : Content;
import contract.grounds : Risen;
import contract.material : Material;
import contract.site : Rhythm, Site, SitePart, Span;
import contract.tags : MaybeIndex;
import plugins.buildings.building : BuildingMaterials = Materials, Traits;
import plugins.buildings.types : buildingsOf;
import plugins.connector.connector : Connection;
import plugins.connector.settings : ConnectorMaterials = Materials, connectorOf;
import plugins.turtle.turtle : Turtle, boxOf, cornersOf, higherOf, mixed, ownerAround, roll, strongestAround;

enum ulong ISLAND_SALT = 0x51ED270B;
enum ulong DROPPED_SALT = 0x2C1B3C6D;
enum ulong TREES_SALT = 0x297A2D39;
enum ulong DISTRICT_SALT = 0x7B1D0F29;
enum size_t MOST_PALETTES = 8;
enum size_t MOST_MARKS = 8;
enum uint AROUND = 4;
enum Span ROAD = Span(-2, 1);
enum Span SIDEWALK = Span(2, 3);
enum Span FAR_SIDEWALK = Span(-4, -3);
enum int CROSSING = 1;
enum int TREE_SPACING = 8;
enum int CURB = SIDEWALK.low;
enum size_t MOST_TYPES = 16;
enum size_t MOST_LOT_RULES = 8;
enum size_t MOST_DISTRICTS = 8;

enum LotShape : ubyte {
    corner,
    run,
}

struct LotRule {
    uint lots;
    LotShape shape;
    int mostStories;
    List!(Traits, MOST_TYPES) types;
}

struct District {
    double streetTrees;
    double ports;
    uint parkPercent;
    uint plazaPercent;
    uint parkingPercent;
    List!(LotRule, MOST_LOT_RULES) rules;
    LotRule island;
}

struct Zoning {
    List!(District, MOST_DISTRICTS) districts;
    Traits route;
}

struct Tuning {
    double droppedStreet;
    double island;
    uint pondPercent;
    uint fountainPercent;
    uint alleyPercent;
    double stationOdds;
    double deepOdds;
    double abandonedOdds;
    double nicheOdds;
    double floodOdds;
    double trainOdds;
}

const(District)* districtAt(Turtle corner, ref const Zoning zoning) {
    return &zoning.districts.items[mixed(strongestAround(corner), DISTRICT_SALT) % zoning.districts.count];
}

MaybeIndex!LotRule ruleFor(ref const District district, uint lots) {
    uint index = 0;
    while (index < district.rules.count && district.rules.items[index].lots != lots) {
        index += 1;
    }
    if (index < district.rules.count) {
        return MaybeIndex!LotRule.of(index);
    } else {
        return MaybeIndex!LotRule.init;
    }
}

struct Materials {
    Material road;
    Material sidewalk;
    Material marking;
    Material leaves;
    Material trunk;
    Material basin;
    Material water;
    Material pondBed;
    Material lot;
    Material plaza;
    Material park;
    Material kerb;
    Material frame;
    Material tunnel;
    Material tunnelLight;
    Material boreLight;
    Material ballast;
    Material rail;
    Material platform;
    Material platformEdge;
    Material stationWall;
    Material stationCeiling;
    Material pillar;
    Material mezzanine;
    Material railing;
    Material entrance;
    Material transfer;
    Material stop;
    Material go;
    Material car;
    Material window;
    Material bench;
    Material tablet;
    Material letter;
    Material rubble;
    List!(Material, MOST_MARKS) graffiti;
    List!(StationPalette, MOST_PALETTES) palettes;
    StationPalette abandoned;
}

struct StationPalette {
    Material wall;
    Material band;
    Material trim;
}

struct Blocks {
    Materials materials;
    Zoning zoning;
    Tuning tuning;
    BuildingMaterials buildings;
    ConnectorMaterials connector;
}

void resolveBlocks(const(Content)* content, ref Blocks blocks) {
    blocks.buildings = buildingsOf(content);
    blocks.connector = connectorOf(content);
    blocks.materials = content.bound!Materials("blocks:materials");
    blocks.zoning = content.bound!Zoning("blocks:zoning");
    blocks.tuning = content.settingsOf!Tuning("blocks");
}

struct Root {
    ulong vertex;
    ulong face;
    Risen risen;
    Connection connection;
    uint tag;
    const(Blocks)* blocks;
    const(Tuning)* streets;

    bool isRisen() const {
        return risen.hasRisen;
    }

    ref const(Materials) materials() const return {
        return blocks.materials;
    }

    ref const(Tuning) tuning() const return {
        return *streets;
    }
}

Turtle[AROUND] quartersOf(Turtle corner) {
    Turtle[AROUND] quarters;
    Turtle turtle = corner;
    foreach (index; 0 .. AROUND) {
        quarters[index] = turtle;
        turtle = turtle.right();
    }
    return quarters;
}

bool probeOwner(ref const Turtle[AROUND] quarters) {
    ulong mine = quarters[0].probeHash(SitePart.face);
    foreach (quarter; quarters[1 .. $]) {
        ulong theirs = quarter.probeHash(SitePart.face);
        if (!(theirs < mine)) {
            return false;
        }
    }
    return true;
}

double mostPortShare(ref const Zoning zoning) {
    double most = 0;
    foreach (ref district; zoning.districts.slice()) {
        most = higherOf(most, district.ports);
    }
    return most;
}

bool portAt(const(Api)* api, Site vertex, double rolled, const(void)* data) {
    return rolled < districtAt(ownerAround(Turtle(api, vertex)), dataOf!(const(Blocks)*)(data).zoning).ports;
}

bool probeFoot(Turtle corner, ref const Risen risen) {
    ulong own = corner.probeHash(SitePart.vertex);
    ulong foot = Turtle(corner.api, risen.foot).probeHash(SitePart.vertex);
    return own == foot;
}

bool probeTaken(Turtle corner, ref const Risen risen) {
    bool taken = corner.probeRising().exists;
    if (!taken && risen.hasRisen) {
        taken = probeFoot(corner, risen);
    }
    return taken;
}

bool probeRootVertex(Turtle site, ref const Root root) {
    ulong own = site.probeHash(SitePart.vertex);
    return own == root.vertex;
}

bool probeIsland(Turtle face, ref const Root root) {
    double rolled = roll(face.probeHash(SitePart.face), ISLAND_SALT);
    if (rolled >= root.tuning.island) {
        return false;
    } else {
        foreach (corner; cornersOf(face)) {
            bool rooted = probeRootVertex(corner, root);
            if (!rooted) {
                rooted = corner.probePort();
            }
            if (rooted) {
                return false;
            }
        }
        return true;
    }
}

bool probePlannedStreet(Turtle edge, ref const Root root) {
    bool planned = probeRootVertex(edge, root);
    if (!planned) {
        planned = probeRootVertex(edge.forward(1), root);
    }
    if (!planned) {
        planned = probeIsland(edge, root);
    }
    if (!planned) {
        planned = probeIsland(edge.left(), root);
    }
    if (!planned) {
        double rolled = roll(edge.probeHash(SitePart.edge), DROPPED_SALT);
        planned = rolled >= root.tuning.droppedStreet;
    }
    return planned;
}

bool probeKeptForAccess(Turtle edge, ref const Root root) {
    ulong mine = edge.probeHash(SitePart.edge);
    Turtle turtle = edge.right();
    foreach (index; 1 .. AROUND) {
        bool planned = probePlannedStreet(turtle, root);
        if (planned) {
            return false;
        }
        ulong theirs = turtle.probeHash(SitePart.edge);
        if (!(theirs < mine)) {
            return false;
        }
        turtle = turtle.right();
    }
    return true;
}

bool probeStreet(Turtle edge, ref const Root root) {
    bool paved = probePlannedStreet(edge, root);
    if (!paved) {
        paved = probeKeptForAccess(edge, root);
    }
    if (!paved) {
        paved = probeKeptForAccess(edge.forward(1).right().right(), root);
    }
    return paved;
}

bool probeTrees(Turtle edge, ref const Zoning zoning) {
    double rolled = roll(edge.probeHash(SitePart.edge), TREES_SALT);
    return rolled < districtAt(edge, zoning).streetTrees;
}

void sidewalk(Turtle edge, Span x, int startGap, int endGap, ref const Materials materials) {
    edge.paint(materials.sidewalk, boxOf(x, Span(-1, 0), Span(startGap, edge.edgeCells() - 1 - endGap)));
}

void streetTrees(Turtle edge, ref const Materials materials) {
    int last = edge.edgeCells() - 1;
    Span planted = Span(CROSSING + 4, last - CROSSING - 4);
    Rhythm trunk = Rhythm(TREE_SPACING, 6, 1);
    edge.paint(materials.leaves, boxOf(Span(CURB - 1, CURB + 1), Span(5, 6), planted), Rhythm(TREE_SPACING, 4, 5));
    edge.paint(materials.leaves, boxOf(Span(CURB - 1, CURB + 1), Span(7, 7), planted), Rhythm(TREE_SPACING, 5, 3));
    edge.paint(materials.leaves, boxOf(Span(CURB, CURB), Span(8, 8), planted), trunk);
    edge.paint(materials.trunk, boxOf(Span(CURB, CURB), Span(1, 5), planted), trunk);
}

Turtle reversed(Turtle edge) {
    return edge.forward(1).right().right();
}

Root rootAt(Turtle site, const(Blocks)* blocks) {
    return Root(site.probeHash(SitePart.vertex), site.probeHash(SitePart.face), Risen.init, Connection.rolled(&blocks.connector), 0, blocks, &blocks.tuning);
}

Root risenRootAt(Turtle foot, ref const Risen risen, uint tag, Connection how, const(Blocks)* blocks) {
    return Root(foot.probeHash(SitePart.vertex), foot.probeHash(SitePart.face), risen, how, tag, blocks, &blocks.tuning);
}

Root streetsAt(ulong vertex, const(Tuning)* streets) {
    return Root(vertex, 0, Risen.init, Connection.init, 0, null, streets);
}
