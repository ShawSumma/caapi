module check.rigs;

import common.material : Material;
import common.worldgen.api : Api, Declare, dataOf;
import common.worldgen.grounds : GroundKind, HorosphereForm, PortRule, Risen, Tile;
import common.worldgen.site : Down, Site, SitePart, Span, Weight;
import common.worldgen.tags : KindTag, kindTag;
import common.worldgen.world : Entered, World;
import plugins.earth.blocks : BaseBlocks;
import plugins.turtle.turtle : Turtle, at, boxOf, centered, mixed, ownerAround, roll;

enum uint VERTEX_MARK_CELLS = 4;
enum Span INLAY_ACROSS = centered(2);
enum int INLAY_DEPTH = 3;
enum double EVERY_VERTEX = 1;
enum ulong FACED_SALT = 0x46414345;
enum double FACED_SHARE = 0.5;
enum double OVERREACH_CELLS = 24;
enum int OVERREACH_EDGES = 6;
enum int BACKGROWTH_EDGES = 3;
enum int COUSINS_AWAY = 10;
enum int COUSINS_SHARED_FROM = 6;
enum Span COUSINS_ACROSS = centered(6);
enum Span COUSINS_ALONG = Span(2, 8);

struct RigGround {
}

enum KindTag RIG = kindTag!RigGround;

ref const(BaseBlocks) baseOf(const(Entered)* entered) {
    return *cast(const(BaseBlocks)*) entered.state;
}

void solidGround(const(Declare)* declare, Tile tile, const(void)* data, size_t size) {
    GroundKind land = {tag: RIG, form: HorosphereForm.solid, tile: tile, data: data, size: size};
    declare.horosphere(declare, &land);
    declare.rooted(declare, RIG);
}

World vertexMarksWorld(const(BaseBlocks)* base) {
    return World("vertexmarks", "Vertex marks", &enterVertexMarks, base);
}

void enterVertexMarks(const(Declare)* declare, Site site, const(Entered)* entered) {
    solidGround(declare, null, null, 0);
    declare.tileVertices(declare, &markVertex, &baseOf(entered).limestone, Material.sizeof);
}

void markVertex(const(Api)* api, Site vertex, const(Risen)* risen, const(void)* data) {
    Turtle(api, vertex).pitchUp().paint(dataOf!Material(data), boxOf(at(0), at(0), Span(0, VERTEX_MARK_CELLS - 1)));
}

World inlayWorld(const(BaseBlocks)* base) {
    return World("inlay", "Inlay", &enterInlay, base);
}

void enterInlay(const(Declare)* declare, Site site, const(Entered)* entered) {
    solidGround(declare, null, null, 0);
    Turtle(&declare.api, site).pitchUp().replace(baseOf(entered).limestone, boxOf(INLAY_ACROSS, INLAY_ACROSS, centered(INLAY_DEPTH)));
}

World portsWorld(alias rule)(const(BaseBlocks)* base) {
    return World("ports", "Ports", &enterPorts!rule, base);
}

void enterPorts(alias rule)(const(Declare)* declare, Site site, const(Entered)* entered) {
    enterVertexMarks(declare, site, entered);
    declare.portRule(declare, RIG, EVERY_VERTEX, &rule, null, 0);
}

bool everyPort(const(Api)* api, Site site, double rolled, const(void)* data) {
    return true;
}

bool facedPort(const(Api)* api, Site site, double rolled, const(void)* data) {
    return roll(ownerAround(Turtle(api, site)).probeHash(SitePart.face), FACED_SALT) < FACED_SHARE;
}

bool rolledPort(const(Api)* api, Site site, double rolled, const(void)* data) {
    return api.random(api) < FACED_SHARE;
}

World overreachWorld(const(BaseBlocks)* base) {
    return World("overreach", "Overreach", &enterOverreach, base);
}

void enterOverreach(const(Declare)* declare, Site site, const(Entered)* entered) {
    solidGround(declare, &paintFarAbove, &baseOf(entered).limestone, Material.sizeof);
    declare.tileReach(declare, RIG, OVERREACH_CELLS, OVERREACH_CELLS);
}

void paintFarAbove(const(Api)* api, Site face, const(Risen)* risen, const(void)* data) {
    Turtle up = Turtle(api, face).pitchUp();
    up.paint(dataOf!Material(data), boxOf(at(0), at(0), at(OVERREACH_EDGES * up.edgeCells())));
}

World backgrowthWorld(const(BaseBlocks)* base) {
    return World("backgrowth", "Backgrowth", &enterBackgrowth, base);
}

void enterBackgrowth(const(Declare)* declare, Site site, const(Entered)* entered) {
    solidGround(declare, null, null, 0);
    Turtle(&declare.api, site).forward(BACKGROWTH_EDGES).grow(&paintBehind, &baseOf(entered).limestone, Material.sizeof);
}

void paintBehind(const(Api)* api, Site site, const(void)* data) {
    Turtle start = Turtle(api, site);
    start.paint(dataOf!Material(data), boxOf(at(0), at(0), Span(-2 * start.edgeCells(), -1)));
}

struct Cousin {
    Material material;
    double weight;
    int ahead;
}

World cousinsWorld(const(BaseBlocks)* base) {
    return World("cousins", "Cousins", &enterCousins, base);
}

void enterCousins(const(Declare)* declare, Site site, const(Entered)* entered) {
    solidGround(declare, null, null, 0);
    Turtle start = Turtle(&declare.api, site);
    Cousin grown = Cousin(baseOf(entered).limestone, 1.4, COUSINS_SHARED_FROM);
    Cousin placed = Cousin(baseOf(entered).firedBrick, 2, 0);
    if (!start.forward(COUSINS_AWAY).grow(&layCousin, &grown, Cousin.sizeof)) {
        start.fail("the cousin that grows was not kept until someone comes near");
    }
    if (!start.forward(COUSINS_AWAY + COUSINS_SHARED_FROM).place(&layCousin, &placed, Cousin.sizeof)) {
        start.fail("the cousin placed ahead was not placed");
    }
}

void layCousin(const(Api)* api, Site site, const(void)* data) {
    const(Cousin)* cousin = &dataOf!Cousin(data);
    Turtle met = Turtle(api, site).forward(cousin.ahead);
    met.paint(cousin.material, boxOf(COUSINS_ACROSS, COUSINS_ACROSS, COUSINS_ALONG));
    met.zone(boxOf(COUSINS_ACROSS, COUSINS_ACROSS, COUSINS_ALONG), Down.yLow, Weight(cousin.weight, cousin.weight));
}
