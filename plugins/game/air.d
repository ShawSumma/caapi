module plugins.game.air;

import core.stdc.math : cosf, expf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : PI, clamped, higherOf;
import base.stdio : printed;
import base.units : Length, Time;
import base.vector3 : Vec3, ZERO_VECTOR;
import client.world : Placement;
import common.character.features : CellRange, LocalFrame, visitCells;
import common.content.graph : ContentGraph, PROBLEM_CAPACITY;
import common.graph : Graph;
import common.material : MATERIAL_KIND, MaterialSet, has, including, isEmpty, materialOfNode;
import common.node : ChunkSlot, ChunkState, cellIndex;
import common.position : Position;
import geometry.cube : DIRECTIONS, Direction;
import geometry.honeycomb : Face;
import common.worldgen.gravity : NearGround, isGravityKnown, nearestGround;
import common.worldgen.palette : Palette, dressNamed;
import common.worldgen.structure : edgeLength;
import common.worldgen.zones : zoneAt;
import geometry.lorentz : Motion, Point;
import contract.content : ContentRef, Holder;
import contract.material : Material;
import plugins.crafting.crafting : Station;
import plugins.game.around : BlockSpot, coordsOfBlock, spotAt;
import plugins.game.bindings : Rules;
import plugins.game.game : Game, Held;
import plugins.game.hud : Box, Column, DIM, Hud, LINE_CAPACITY, Panel, WHITE;
import plugins.game.input : CLOSE_LABEL;
import plugins.game.roles : AIR_BOARD_ROLE, blocksFilling;
import plugins.game.ui : UiAction, UiKind;
import plugins.game.widgets : actOn, buttonRow, titled;

enum float LEAST_BURN_THAT_LIGHTS = 0.1f;
enum float VAPOR_REACH_BLOCKS = 8;
enum uint SHIELD_REACH_BLOCKS = 4;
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
    float flood = 0;
}

enum Air PLAIN_AIR = Air.init;

struct AirLayer {
    Air air;
    float from = 0;
    ubyte dress;
    float thins = 0;
}

struct Tide {
    float height = 0;
    float seconds = 0;
    ubyte dress;
}

enum Fire : ubyte {
    none,
    burns,
}

struct Atmosphere {
    Array!AirLayer layers;
    Array!Tide tides;
    MaterialSet shielding;
    Array!Fire fires;
    Array!float ventings;
    MaterialSet venting;
    MaterialSet boards;
}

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

bool isAirBoard(ref const Atmosphere atmosphere, Material material) {
    return atmosphere.boards.has(material);
}

AirLayer airLayerOf(ref ContentGraph graph, uint node, ubyte dress) {
    ContentRef at = ContentRef(node, Holder.node);
    Air air = Air(cast(float) graph.number(at, "pressure"), cast(float) graph.number(at, "oxygen"), cast(float) graph.number(at, "helium"), cast(float) graph.number(at, "burn"), cast(float) graph.number(at, "radiation"), cast(float) graph.number(at, "fabricated"), cast(float) graph.number(at, "vapor"), cast(float) graph.number(at, "catalysis"));
    if (air.oxygen + air.helium > 1 || air.fabricated > air.helium) {
        char[PROBLEM_CAPACITY] buffer;
        const(char)[] name = graph.nameOf(node);
        graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "Air '%.*s': oxygen and helium add up to more than 1, or fabricated is more than helium.", cast(int) name.length, name.ptr));
    }
    return AirLayer(air, cast(float) graph.numberOr(at, "from", -float.infinity), dress, cast(float) graph.number(at, "thins"));
}

void buildAir(ref ContentGraph graph, ref const Palette palette, ref Atmosphere made) {
    made.boards = blocksFilling(graph, AIR_BOARD_ROLE);
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            ContentRef at = ContentRef(node, Holder.node);
            made.fires.append(cast(Fire) cast(ubyte) graph.number(at, "burns"));
            float vents = cast(float) graph.number(at, "vents");
            made.ventings.append(vents);
            if (vents > 0) {
                made.venting = made.venting.including(graph.materialOfNode(node));
            }
            if (graph.number(at, "shields") != 0) {
                made.shielding = made.shielding.including(graph.materialOfNode(node));
            }
        } else if (graph.isKind(node, GROUND_DRESS_KIND)) {
            ubyte dress = palette.dressNamed(graph.nameOf(node)).value;
            ContentRef ground = ContentRef(node, Holder.node);
            made.tides.append(Tide(cast(float) graph.number(ground, "tide-height"), cast(float) graph.number(ground, "tide-seconds"), dress));
            foreach (edge; graph.edgesFrom(node)) {
                if (graph.isEdgeKind(edge, "air")) {
                    made.layers.append(airLayerOf(graph, graph.edges.ptr[edge].to, dress));
                }
            }
        }
    }
}

Maybe!AirLayer layerOver(ref const Atmosphere atmosphere, ubyte dress, float edges) {
    Maybe!AirLayer found;
    foreach (ref layer; atmosphere.layers.slice()) {
        if (layer.dress == dress && !(layer.from > edges) && (!found.exists || layer.from > found.value.from)) {
            found = Maybe!AirLayer.of(layer);
        }
    }
    return found;
}

Maybe!AirLayer layerAbove(ref const Atmosphere atmosphere, ubyte dress, float from) {
    Maybe!AirLayer found;
    foreach (ref layer; atmosphere.layers.slice()) {
        if (layer.dress == dress && layer.from > from && (!found.exists || layer.from < found.value.from)) {
            found = Maybe!AirLayer.of(layer);
        }
    }
    return found;
}

Maybe!AirLayer layerBelow(ref const Atmosphere atmosphere, ubyte dress, float from) {
    Maybe!AirLayer found;
    foreach (ref layer; atmosphere.layers.slice()) {
        if (layer.dress == dress && layer.from < from && (!found.exists || layer.from > found.value.from)) {
            found = Maybe!AirLayer.of(layer);
        }
    }
    return found;
}

float middleOf(ref const Atmosphere atmosphere, ubyte dress, AirLayer layer) {
    Maybe!AirLayer next = atmosphere.layerAbove(dress, layer.from);
    if (!(layer.from > -float.infinity) && next.exists) {
        return next.value.from;
    } else if (!(layer.from > -float.infinity)) {
        return -float.infinity;
    } else if (next.exists) {
        return (layer.from + next.value.from) / 2;
    } else {
        return layer.from;
    }
}

float paceOf(Air air) {
    return air.pressure * (1 + air.catalysis);
}

float paceOver(ref const Atmosphere atmosphere, ubyte dress, float edges) {
    Maybe!AirLayer here = atmosphere.layerOver(dress, edges);
    if (!here.exists) {
        return paceOf(PLAIN_AIR);
    } else {
        float middle = atmosphere.middleOf(dress, here.value);
        Maybe!AirLayer other = atmosphere.layerAbove(dress, here.value.from);
        if (edges < middle) {
            other = atmosphere.layerBelow(dress, here.value.from);
        }
        if (!other.exists || !(middle > -float.infinity) || !(atmosphere.middleOf(dress, other.value) > -float.infinity) || middle == atmosphere.middleOf(dress, other.value)) {
            return paceOf(here.value.air);
        } else {
            float share = clamped((edges - middle) / (atmosphere.middleOf(dress, other.value) - middle), 0.0f, 1.0f);
            return paceOf(here.value.air) + (paceOf(other.value.air) - paceOf(here.value.air)) * share;
        }
    }
}

float paceAt(ref const Game game, Position at) {
    const(Atmosphere)* atmosphere = &game.tables.atmosphere;
    uint slot = game.world.graph.slotOf(at.node).value;
    Point!float point = at.local * Point!float.origin();
    if (!game.world.graph.isGravityKnown(slot)) {
        return paceOf(PLAIN_AIR);
    } else {
        NearGround nearest = game.world.graph.nearestGround(slot, point);
        MaybeIndex!ubyte dress = game.world.graph.horospheres.dressOf(nearest.horosphere);
        float edges = nearest.altitude / edgeLength(game.world.graph.layout).value;
        if (!dress.exists) {
            return paceOf(PLAIN_AIR);
        } else if (game.world.graph.zoneAt(slot, point).zone.exists) {
            return paceOf((*atmosphere).enclosedOver(dress.value, edges));
        } else {
            return (*atmosphere).paceOver(dress.value, edges);
        }
    }
}

Air airOver(ref const Atmosphere atmosphere, ubyte dress, float edges) {
    Maybe!AirLayer found = atmosphere.layerOver(dress, edges);
    if (found.exists) {
        return found.value.air;
    } else {
        return PLAIN_AIR;
    }
}

Air enclosedOver(ref const Atmosphere atmosphere, ubyte dress, float edges) {
    Maybe!AirLayer ground = atmosphere.layerOver(dress, 0);
    Air air = PLAIN_AIR;
    if (ground.exists && ground.value.thins > 0) {
        air.pressure = higherOf(ground.value.air.pressure * expf(-higherOf(edges, 0.0f) / ground.value.thins), PLAIN_AIR.pressure);
    }
    return air;
}

float tideOver(ref const Atmosphere atmosphere, ubyte dress, Time time) {
    const(Tide)[] tides = atmosphere.tides.slice();
    size_t index = 0;
    while (index < tides.length && tides[index].dress != dress) {
        index += 1;
    }
    if (index < tides.length && tides[index].seconds > 0) {
        return tides[index].height * (1 - cosf(2 * PI * time.value / tides[index].seconds)) / 2;
    } else {
        return 0;
    }
}

Air tidedOver(ref const Atmosphere atmosphere, ubyte dress, float edges, Time time) {
    Air air = atmosphere.airOver(dress, edges);
    if (!(edges < 0)) {
        air.flood = higherOf(atmosphere.tideOver(dress, time) - edges, 0.0f);
    }
    if (air.flood > 0) {
        air.burn = 0;
    }
    return air;
}

bool isShieldedAlong(ref const Game game, BlockSpot from, Direction direction) {
    MaterialSet shielding = game.tables.atmosphere.shielding;
    Maybe!Held beside = game.heldBeside(Placement(from.chunk, coordsOfBlock(game, from)), direction);
    uint steps = 1;
    while (steps < SHIELD_REACH_BLOCKS && beside.exists && !shielding.has(beside.value.material)) {
        beside = game.heldBeside(beside.value.at, direction);
        steps += 1;
    }
    return beside.exists && shielding.has(beside.value.material);
}

float openShare(ref const Game game, Position at) {
    Maybe!BlockSpot spot = spotAt(game, at);
    if (!spot.exists) {
        return 1;
    } else {
        uint open = 0;
        foreach (direction; DIRECTIONS) {
            if (!isShieldedAlong(game, spot.value, direction)) {
                open += 1;
            }
        }
        return cast(float) open / DIRECTIONS.length;
    }
}

Air airAround(ref const Game game) {
    return airAt(game, game.characterState.position);
}

MaybeIndex!ubyte dressAt(ref const Game game, Position at) {
    uint slot = game.world.graph.slotOf(at.node).value;
    if (!game.world.graph.isGravityKnown(slot)) {
        return MaybeIndex!ubyte.init;
    } else {
        return game.world.graph.horospheres.dressOf(game.world.graph.nearestGround(slot, at.local * Point!float.origin()).horosphere);
    }
}

Air airAt(ref const Game game, Position at) {
    const(Atmosphere)* atmosphere = &game.tables.atmosphere;
    uint slot = game.world.graph.slotOf(at.node).value;
    Point!float point = at.local * Point!float.origin();
    if (!game.world.graph.isGravityKnown(slot)) {
        return PLAIN_AIR;
    } else {
        NearGround nearest = game.world.graph.nearestGround(slot, point);
        MaybeIndex!ubyte dress = game.world.graph.horospheres.dressOf(nearest.horosphere);
        float edges = nearest.altitude / edgeLength(game.world.graph.layout).value;
        if (!dress.exists) {
            return PLAIN_AIR;
        } else if (game.world.graph.zoneAt(slot, point).zone.exists) {
            return (*atmosphere).enclosedOver(dress.value, edges);
        } else {
            Air air = (*atmosphere).tidedOver(dress.value, edges, game.time);
            if (air.vapor > 0) {
                air.vapor += ventedAt(game, at);
            }
            if (air.radiation > 0 && !atmosphere.shielding.isEmpty) {
                air.radiation *= openShare(game, at);
            }
            return air;
        }
    }
}

struct VaporGatherer {
    const(Atmosphere)* atmosphere;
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
                        if (atmosphere.venting.has(material)) {
                            float away = higherOf(frame.cell(graph.layout, slot.corner, Vec3!int(x, y, z)).distanceTo(ZERO_VECTOR) / block, 1.0f);
                            vapor += atmosphere.ventings.ptr[material.id] * higherOf(1 / away - 1 / VAPOR_REACH_BLOCKS, 0.0f);
                        }
                    }
                }
            }
        }
    }
}

float ventedAt(ref const Game game, Position at) {
    VaporGatherer gatherer = VaporGatherer(&game.tables.atmosphere, game.blockLength().value);
    visitCells(game.world.graph, at, Length(VAPOR_REACH_BLOCKS * gatherer.block), gatherer);
    return gatherer.vapor;
}

bool isBurning(ref const Game game, Station station) {
    return game.tables.atmosphere.fires.ptr[game.crafting.stations.ptr[station.id].block.id] == Fire.burns;
}

float paceIn(ref const Game game, Air air, Station station) {
    if (game.isBurning(station)) {
        return air.burn;
    } else {
        return 1;
    }
}

bool isUnlitIn(ref const Game game, Air air, Station station) {
    return game.isBurning(station) && air.burn < LEAST_BURN_THAT_LIGHTS;
}

float paceOf(ref const Game game, Station station) {
    return game.paceIn(airAround(game), station);
}

bool isUnlit(ref const Game game, Station station) {
    return game.isUnlitIn(airAround(game), station);
}

void buildAirBoard(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    Box content = titled(hud, area, "Air board", CLOSE_LABEL, closing);
    Panel panel = hud.scrollPanel(content, Column.first);
    BoardReading reading = boardReadingOf(airAround(game));
    char[LINE_CAPACITY] buffer;
    hud.row(panel, printed(buffer[], "Oxygen: %.0f%%", 100.0 * reading.oxygen), WHITE);
    hud.row(panel, printed(buffer[], "Helium: %.0f%%", 100.0 * reading.helium), WHITE);
    hud.row(panel, printed(buffer[], "Nitrogen: %.0f%%", 100.0 * reading.nitrogen), WHITE);
    hud.row(panel, "Nitrogen rises by 0.3% a year.", DIM);
    if (hasAirCell(game)) {
        CellReading cell = cellReadingOf(airAround(game));
        hud.row(panel, printed(buffer[], "Your own reading: %.0f%% oxygen, %.0f%% other gas", 100.0 * cell.oxygen, 100.0 * cell.residual), DIM);
    }
    hud.closeScroll(panel, content, Column.first);
}

bool hasAirCell(ref const Game game) {
    return game.rules == Rules.creative || game.inventory.isWearing(game.tables.roles.airCellItem);
}
