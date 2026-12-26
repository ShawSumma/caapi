module plugins.blocks.blocks;

import contract.api : Api, dataOf;
import contract.binding : List, bound, settingsOf;
import contract.content : Content;
import contract.grounds : Risen;
import contract.material : Material;
import contract.site : Site, SitePart, Span;
import contract.trees : GreatTree;
import plugins.buildings.building : BuildingMaterials = Materials, Traits;
import plugins.buildings.types : buildingsOf;
import plugins.connector.connector : Connection;
import plugins.connector.settings : ConnectorMaterials = Materials, connectorOf;
import plugins.turtle.turtle : CORNER_WAYS, Turtle, boxOf, higherOf, mixed, ownerAround, roll, strongestNear;

enum ulong DISTRICT_SALT = 0x7B1D0F29;
enum ulong RIVER_SALT = 0x52495645;
enum size_t MOST_PALETTES = 8;
enum size_t MOST_MARKS = 8;
enum size_t MOST_BEDS = 8;
enum size_t MOST_SHRUBS = 6;
enum size_t MOST_PARK_TREES = 6;
enum size_t MOST_CRYSTALS = 8;
enum size_t MOST_TYPES = 16;
enum size_t MOST_DISTRICTS = 16;
enum int ROAD_HALF = 2;
enum int SIDEWALK_WIDTH = 2;
enum int FRONT = ROAD_HALF + SIDEWALK_WIDTH;

enum Streets : ubyte {
    paved,
    paths,
}

struct District {
    Streets streets;
    double streetTrees;
    double ports;
    uint parkPercent;
    uint plazaPercent;
    uint parkingPercent;
    int mostStories;
    List!(Traits, MOST_TYPES) types;
}

struct Zoning {
    List!(District, MOST_DISTRICTS) districts;
    Traits route;
}

struct Tuning {
    uint fountainPercent;
    double riverOdds;
    double lampOdds;
    double lineOdds;
    double arcadeOdds;
    double plantOdds;
    double stationOdds;
    double abandonedOdds;
    double nicheOdds;
    double floodOdds;
    double serviceDoorOdds;
    double serviceWayOdds;
    double breachOdds;
}

const(District)* districtAt(Turtle face, ref const Zoning zoning) {
    return &zoning.districts.items[mixed(strongestNear(face), DISTRICT_SALT) % zoning.districts.count];
}

bool hasPaths(Turtle face, ref const Zoning zoning) {
    return districtAt(face, zoning).streets == Streets.paths;
}

bool isRiver(Turtle along, ref const Tuning tuning) {
    return roll(along.probeHash(SitePart.line), RIVER_SALT) < tuning.riverOdds;
}

bool isOnRiver(Turtle corner, ref const Tuning tuning) {
    return isRiver(corner, tuning) || isRiver(corner.right(), tuning);
}

struct Materials {
    Material road;
    Material sidewalk;
    Material marking;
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
    Material entrance;
    Material stop;
    Material go;
    Material bench;
    Material tablet;
    Material letter;
    Material rubble;
    Material quay;
    Material bridge;
    Material path;
    Material outcrop;
    Material pipe;
    Material soil;
    Material litter;
    Material flower;
    Material pavilionRoof;
    Material locker;
    Material stove;
    Material workbench;
    Material anvil;
    Material bedding;
    Material pamphlet;
    Material lever;
    Material wire;
    Material signalLamp;
    Material ladder;
    List!(Material, MOST_CRYSTALS) crystals;
    List!(Material, MOST_SHRUBS) shrubs;
    List!(GreatTree, MOST_PARK_TREES) parkTrees;
    GreatTree streetTree;
    List!(Material, MOST_BEDS) beds;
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

    bool isRisen() const {
        return risen.hasRisen;
    }

    ref const(Materials) materials() const return {
        return blocks.materials;
    }

    ref const(Tuning) tuning() const return {
        return blocks.tuning;
    }
}

bool probeOwner(ref const Turtle[CORNER_WAYS] quarters) {
    ulong mine = quarters[0].probeHash(SitePart.face);
    size_t index = 1;
    while (index < CORNER_WAYS && quarters[index].probeHash(SitePart.face) < mine) {
        index += 1;
    }
    return index == CORNER_WAYS;
}

double mostPortShare(ref const Zoning zoning) {
    double most = 0;
    foreach (ref district; zoning.districts.slice()) {
        most = higherOf(most, district.ports);
    }
    return most;
}

bool portAt(const(Api)* api, Site vertex, double rolled, const(void)* data) {
    const(Blocks)* blocks = dataOf!(const(Blocks)*)(data);
    Turtle at = Turtle(api, vertex);
    return !isOnRiver(at, blocks.tuning) && rolled < districtAt(ownerAround(at), blocks.zoning).ports;
}

bool probeRootVertex(Turtle site, ref const Root root) {
    ulong own = site.probeHash(SitePart.vertex);
    return own == root.vertex;
}

void bend(Turtle tower, Material material, Span across, Span z) {
    Span whole = Span(0, across.high);
    tower.paint(material, boxOf(across, whole, z));
    tower.paint(material, boxOf(whole, across, z));
}

Span inward(Turtle tower, int from, int to) {
    int far = tower.column().high;
    return Span(far - to, far - from);
}

Root rootAt(Turtle site, const(Blocks)* blocks) {
    return Root(site.probeHash(SitePart.vertex), site.probeHash(SitePart.face), Risen.init, Connection.rolled(&blocks.connector), 0, blocks);
}

Root risenRootAt(Turtle foot, ref const Risen risen, uint tag, Connection how, const(Blocks)* blocks) {
    return Root(foot.probeHash(SitePart.vertex), foot.probeHash(SitePart.face), risen, how, tag, blocks);
}

Root rootless(Connection how, const(Blocks)* blocks) {
    return Root(0, 0, Risen.init, how, 0, blocks);
}
