module plugins.blocks.blocks;

import contract.api : Api, dataOf;
import contract.binding : List, bound, settingsOf;
import contract.content : Content;
import contract.grounds : Risen;
import contract.material : Material;
import contract.site : Site, SitePart, Span;
import plugins.buildings.building : BuildingMaterials = Materials, Traits;
import plugins.buildings.types : buildingsOf;
import plugins.connector.connector : Connection;
import plugins.connector.settings : ConnectorMaterials = Materials, connectorOf;
import plugins.turtle.turtle : Turtle, boxOf, higherOf, mixed, ownerAround, strongestAround;

enum ulong DISTRICT_SALT = 0x7B1D0F29;
enum size_t MOST_PALETTES = 8;
enum size_t MOST_MARKS = 8;
enum size_t MOST_TYPES = 16;
enum size_t MOST_DISTRICTS = 8;
enum uint AROUND = 4;
enum int ROAD_HALF = 2;
enum int SIDEWALK_WIDTH = 2;
enum int FRONT = ROAD_HALF + SIDEWALK_WIDTH;

struct District {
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
    uint pondPercent;
    uint fountainPercent;
    double stationOdds;
    double abandonedOdds;
    double nicheOdds;
    double floodOdds;
}

const(District)* districtAt(Turtle corner, ref const Zoning zoning) {
    return &zoning.districts.items[mixed(strongestAround(corner), DISTRICT_SALT) % zoning.districts.count];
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
    Material entrance;
    Material stop;
    Material go;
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
    size_t index = 1;
    while (index < AROUND && quarters[index].probeHash(SitePart.face) < mine) {
        index += 1;
    }
    return index == AROUND;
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
