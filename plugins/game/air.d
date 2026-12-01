module plugins.game.air;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.stdio : printed;
import common.content.graph : ContentGraph, PROBLEM_CAPACITY;
import common.material : MATERIAL_KIND, MaterialSet, has, including, materialOfNode;
import common.position : Position;
import common.worldgen.horospheres : NearGround, isGravityKnown, nearestGround;
import common.worldgen.palette : dressNamed;
import common.worldgen.structure : edgeLength;
import common.worldgen.zones : zoneAt;
import geometry.lorentz : Motion, Point;
import plugins.api.api : Material;
import plugins.api.content : ContentRef, Holder;
import plugins.crafting.crafting : Station, stations;
import plugins.game.around : BlockSpot;
import plugins.game.bindings : Rules;
import plugins.game.game : Game, UiAction, UiKind;
import plugins.game.hud : Box, Column, DIM, Hud, LINE_CAPACITY, Panel, WHITE;
import plugins.game.records : canWriteDown, catchLie, hasLogbookNear, isLyingGauge;
import plugins.game.roles : airCellUpgrade;
import plugins.game.screens : actOn, buttonRow, titled;

enum float LEAST_BURN_THAT_LIGHTS = 0.1f;
enum string GROUND_DRESS_KIND = "ground-dress";

struct Air {
    float pressure = 1;
    float oxygen = 0.21f;
    float helium = 0;
    float burn = 1;
    float radiation = 0;
    float fabricated = 0;
    float vapor = 0;
    float catalysis = 0;
}

enum Air PLAIN_AIR = Air.init;

struct AirLayer {
    Air air;
    float from = 0;
    ubyte dress;
}

enum Fire : ubyte {
    none,
    burns,
}

__gshared Array!AirLayer airLayers;
__gshared Array!Fire fires;
__gshared MaterialSet airBoards;
__gshared uint airBoardScreen;

struct CellReading {
    float pressure;
    float oxygen;
    float residual;
}

struct BoardReading {
    float oxygen;
    float helium;
    float nitrogen;
}

CellReading cellReadingOf(Air air) {
    return CellReading(air.pressure, air.oxygen, 1 - air.oxygen);
}

BoardReading boardReadingOf(Air air) {
    return BoardReading(air.oxygen, air.helium - air.fabricated, 1 - air.oxygen - air.helium + air.fabricated);
}

bool isLyingAir(Air air) {
    return air.fabricated > 0;
}

bool isAirBoard(Material material) {
    return airBoards.has(material);
}

AirLayer airLayerOf(ref ContentGraph graph, uint node, ubyte dress) {
    ContentRef at = ContentRef(node, Holder.node);
    Air air = Air(cast(float) graph.number(at, "pressure"), cast(float) graph.number(at, "oxygen"), cast(float) graph.number(at, "helium"), cast(float) graph.number(at, "burn"), cast(float) graph.number(at, "radiation"), cast(float) graph.number(at, "fabricated"), cast(float) graph.number(at, "vapor"), cast(float) graph.number(at, "catalysis"));
    if (air.oxygen + air.helium > 1 || air.fabricated > air.helium) {
        char[PROBLEM_CAPACITY] buffer;
        const(char)[] name = graph.nameOf(node);
        graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "the air '%.*s' is more than all oxygen and helium, or books as nitrogen more helium than it has", cast(int) name.length, name.ptr));
    }
    return AirLayer(air, cast(float) graph.numberOr(at, "from", -float.infinity), dress);
}

void buildAir(ref ContentGraph graph) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            ContentRef at = ContentRef(node, Holder.node);
            fires.append(cast(Fire) cast(ubyte) graph.number(at, "burns"));
            if (graph.number(at, "air-board") != 0) {
                airBoards = airBoards.including(graph.materialOfNode(node));
            }
        } else if (graph.isKind(node, GROUND_DRESS_KIND)) {
            ubyte dress = dressNamed(graph.nameOf(node)).value;
            foreach (edge; graph.edgesFrom(node)) {
                if (graph.isEdgeKind(edge, "air")) {
                    airLayers.append(airLayerOf(graph, graph.edges.ptr[edge].to, dress));
                }
            }
        }
    }
}

Air airOver(ubyte dress, float edges) {
    Maybe!AirLayer found;
    foreach (ref layer; airLayers.slice()) {
        if (layer.dress == dress && !(layer.from > edges) && (!found.exists || layer.from > found.value.from)) {
            found = Maybe!AirLayer.of(layer);
        }
    }
    if (found.exists) {
        return found.value.air;
    } else {
        return PLAIN_AIR;
    }
}

Air airAround(ref const Game game) {
    return airAt(game, game.characterState.position);
}

Air airAt(ref const Game game, Position at) {
    uint slot = game.world.graph.slotOf(at.node).value;
    Point!float point = at.local * Point!float.origin();
    if (!game.world.graph.isGravityKnown(slot) || game.world.graph.zoneAt(slot, point).zone.exists) {
        return PLAIN_AIR;
    } else {
        NearGround nearest = game.world.graph.nearestGround(slot, point);
        MaybeIndex!ubyte dress = game.world.graph.horospheres.dressOf(nearest.horosphere);
        if (dress.exists) {
            return airOver(dress.value, nearest.altitude / edgeLength(game.world.graph.layout).value);
        } else {
            return PLAIN_AIR;
        }
    }
}

bool isBurning(Station station) {
    return fires.ptr[stations()[station.id].block.id] == Fire.burns;
}

float paceOf(ref const Game game, Station station) {
    if (isBurning(station)) {
        return airAround(game).burn;
    } else {
        return 1;
    }
}

bool isUnlit(ref const Game game, Station station) {
    return isBurning(station) && airAround(game).burn < LEAST_BURN_THAT_LIGHTS;
}

void buildAirBoard(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    Box content = titled(hud, area, "public atmospheric board", "close", closing);
    Panel panel = hud.scrollPanel(content, Column.first);
    BoardReading reading = boardReadingOf(airAround(game));
    char[LINE_CAPACITY] buffer;
    hud.row(panel, printed(buffer[], "oxygen %.0f%%", 100.0 * reading.oxygen), WHITE);
    hud.row(panel, printed(buffer[], "helium %.0f%%", 100.0 * reading.helium), WHITE);
    hud.row(panel, printed(buffer[], "nitrogen %.0f%%", 100.0 * reading.nitrogen), WHITE);
    hud.row(panel, "nitrogen is rising 0.3 a year", DIM);
    BlockSpot board = BlockSpot(game.machine, game.machineCell);
    if (hasAirCell(game)) {
        CellReading cell = cellReadingOf(airAround(game));
        hud.row(panel, printed(buffer[], "your air cell: oxygen %.0f%%, the rest one gas, %.0f%%", 100.0 * cell.oxygen, 100.0 * cell.residual), DIM);
        if (canWriteDown(game) && game.materialAt(board.chunk, board.cell).exists && hasLogbookNear(game, board)) {
            buttonRow(hud, panel, "write both in the logbook", Maybe!UiAction.of(actOn(&writeBoardAgainstCell, 0)));
        }
    }
    hud.closeScroll(panel, content, Column.first);
}

bool hasAirCell(ref const Game game) {
    return game.rules == Rules.creative || game.owned.has(airCellUpgrade.id);
}

void writeBoardAgainstCell(ref Game game, uint index) {
    BlockSpot board = BlockSpot(game.machine, game.machineCell);
    if (hasAirCell(game) && canWriteDown(game) && game.materialAt(board.chunk, board.cell).exists && hasLogbookNear(game, board) && isLyingAir(airAround(game))) {
        catchLie(game, board);
    }
}

Position blockAt(ref const Game game, BlockSpot spot) {
    return Position(spot.chunk.node, Motion!float.shiftTo(game.blockCenter(spot.chunk, spot.cell)));
}

bool isLyingInstrument(ref const Game game, BlockSpot spot, Material material) {
    if (isAirBoard(material)) {
        return isLyingAir(airAt(game, blockAt(game, spot)));
    } else {
        return isLyingGauge(game, spot);
    }
}
