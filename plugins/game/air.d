module plugins.game.air;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf;
import base.stdio : printed;
import base.units : Length;
import base.vector3 : Vec3, ZERO_VECTOR;
import common.character.features : CellRange, LocalFrame, visitCells;
import common.content.graph : ContentGraph, PROBLEM_CAPACITY;
import common.graph : Graph;
import common.material : MATERIAL_KIND, MaterialSet, has, including, materialOfNode;
import common.node : ChunkSlot, ChunkState, cellIndex;
import common.position : Position;
import geometry.honeycomb : Face;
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
import plugins.game.roles : AIR_BOARD_ROLE, airCellItem, blocksFilling;
import plugins.game.screens : actOn, buttonRow, titled;

enum float LEAST_BURN_THAT_LIGHTS = 0.1f;
enum float VAPOR_REACH_BLOCKS = 8;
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
__gshared Array!float ventings;
__gshared MaterialSet venting;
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
    airBoards = blocksFilling(graph, AIR_BOARD_ROLE);
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            ContentRef at = ContentRef(node, Holder.node);
            fires.append(cast(Fire) cast(ubyte) graph.number(at, "burns"));
            float vents = cast(float) graph.number(at, "vents");
            ventings.append(vents);
            if (vents > 0) {
                venting = venting.including(graph.materialOfNode(node));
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
            Air air = airOver(dress.value, nearest.altitude / edgeLength(game.world.graph.layout).value);
            if (air.vapor > 0) {
                air.vapor += ventedAt(game, at);
            }
            return air;
        } else {
            return PLAIN_AIR;
        }
    }
}

struct VaporGatherer {
    float block = 0;
    float vapor = 0;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        if (graph.chunks.at(slot).state == ChunkState.populated) {
            ubyte dimension = graph.layout.dimension;
            foreach (x; range.low.x .. range.high.x + 1) {
                foreach (y; range.low.y .. range.high.y + 1) {
                    foreach (z; range.low.z .. range.high.z + 1) {
                        Material material = graph.chunks.at(slot).voxels.at(cellIndex(dimension, x, y, z));
                        if (venting.has(material)) {
                            float away = higherOf(frame.cell(graph.layout, slot.corner, Vec3!int(x, y, z)).distanceTo(ZERO_VECTOR) / block, 1.0f);
                            vapor += ventings.ptr[material.id] * higherOf(1 / away - 1 / VAPOR_REACH_BLOCKS, 0.0f);
                        }
                    }
                }
            }
        }
    }
}

float ventedAt(ref const Game game, Position at) {
    VaporGatherer gatherer = VaporGatherer(game.blockLength().value);
    visitCells(game.world.graph, at, Length(VAPOR_REACH_BLOCKS * gatherer.block), gatherer);
    return gatherer.vapor;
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
    return game.rules == Rules.creative || game.inventory.isWearing(airCellItem);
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
