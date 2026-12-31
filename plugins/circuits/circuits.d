module plugins.circuits.circuits;

import base.array : Array;
import base.maybe : Maybe;
import base.numbers : higherOf;
import base.stdio : printed;
import base.units : Length;
import base.vector3 : Vec3, cross, dot, magnitude, plus, rejectAlong, scaled;
import client.camera : CAMERA_FORWARD;
import client.world : Placement;
import common.character.controller : movedBy;
import common.chunks : Cause;
import common.material : Material;
import common.node : ChunkId, ChunkSlot;
import common.position : Position;
import common.settings : CHUNK_DIMENSION;
import common.worldgen.gravity : stepUpIn;
import geometry.cube : AXIS_COUNT, Cell;
import geometry.lorentz : Motion;
import plugins.circuits.circuitlang : Circuit, CircuitFault, ShownAs, circuitOf;
import plugins.circuits.circuitwiring : LogicProgram, ShownSignal, Wiring, numbered, spareSignals, wiringOf;
import plugins.circuits.signals : CircuitBlock, SignalBlock, keepSignalBlock;
import plugins.journal.notes : NOTE_CAPACITY;
import plugins.map.beacons : sightingOfPosition;
import plugins.mining.around : BlockSpot, spotAt, spotOf;
import plugins.screens.naming : Label;
import plugins.session.game : ChunkSupply, Game;

enum int SIDE = CHUNK_DIMENSION;
enum int ROW_PITCH = 3;
enum int FIRST_UP = 1;
enum int FIRST_DEEP = 2;
enum uint ROWS_UP = 4;
enum uint ROWS_DEEP = 3;
enum uint ROWS = ROWS_UP * ROWS_DEEP;
enum int INPUTS_APART = 2;
enum float SPOT_REACH_CELLS = 12;
immutable float[4] AWAY_CELLS = [17, 21, 26, 32];
immutable float[5] OVER_CELLS = [3, 8, 14, 20, 26];

struct CircuitSource {
    const(char)[] title;
    const(char)[] text;
}

immutable CircuitSource[4] BUILT_IN_CIRCUITS = [
    CircuitSource("Counter", import("plugins/circuits/sources/counter.circuit")),
    CircuitSource("Clock", import("plugins/circuits/sources/clock.circuit")),
    CircuitSource("Random numbers", import("plugins/circuits/sources/random.circuit")),
    CircuitSource("Computer", import("plugins/circuits/sources/computer.circuit")),
];

struct Within {
    int along;
    int up;
    int deep;
}

struct LaidPart {
    Within at;
    CircuitBlock block;
    LogicProgram program;
}

struct Plan {
    Array!LaidPart parts;
    bool[SIDE][SIDE][SIDE] taken;
    int[ROWS] reach;
    bool isTooLarge;

    static Within wireAt(uint row, int along) {
        return Within(along, FIRST_UP + ROW_PITCH * cast(int)(row % ROWS_UP), FIRST_DEEP + ROW_PITCH * cast(int)(row / ROWS_UP));
    }

    bool isFree(Within at) const {
        return at.along >= 0 && at.along < SIDE && at.up >= 0 && at.up < SIDE && at.deep >= 0 && at.deep < SIDE && !taken[at.along][at.up][at.deep];
    }

    void add(Within at, CircuitBlock block) {
        LaidPart part;
        part.at = at;
        part.block = block;
        taken[at.along][at.up][at.deep] = true;
        parts.append(part);
    }

    void addBeside(uint row, Within at, CircuitBlock block, ref const LogicProgram program) {
        reach[row] = higherOf(reach[row], at.along);
        add(at, block);
        parts.ptr[parts.length - 1].program = program;
    }

    void layShown(const(ShownSignal)[] shown) {
        uint row = 0;
        int along = 1;
        foreach (ref each; shown) {
            if (along + cast(int) each.digits > SIDE) {
                row += 1;
                along = 1;
            }
            if (row == ROWS_UP) {
                isTooLarge = true;
            } else {
                layOne(each, row, along);
                along += each.digits + 1;
            }
        }
    }

    void layOne(ref const ShownSignal shown, uint row, int along) {
        CircuitBlock block = CircuitBlock.display;
        if (shown.kind == ShownAs.lamp) {
            block = CircuitBlock.lamp;
        }
        foreach (place; 0 .. shown.digits) {
            Within at = wireAt(row, along + cast(int) place);
            at.up += 1;
            LogicProgram program;
            program.rules[0].worth = shown.signal;
            program.count = 1;
            if (shown.kind == ShownAs.digits) {
                program.rules[1].worth = numbered(shown.digits - 1 - place);
                program.count = 2;
            }
            addBeside(row, at, block, program);
        }
    }

    void layInputs(const(LogicProgram)[] inputs) {
        uint row = 0;
        int along = 1;
        foreach (ref program; inputs) {
            if (along >= SIDE) {
                row += 1;
                along = 1;
            }
            if (row == ROWS_UP) {
                isTooLarge = true;
            } else {
                Within at = wireAt(row, along);
                at.deep -= 1;
                addBeside(row, at, CircuitBlock.logic, program);
                at.deep -= 1;
                add(at, CircuitBlock.lever);
                along += INPUTS_APART;
            }
        }
    }

    Within sideOf(uint row, int along, uint side) const {
        Within at = wireAt(row, along);
        if (side == 0) {
            at.up -= 1;
        } else if (side == 1) {
            at.deep += 1;
        } else if (side == 2) {
            at.deep -= 1;
        } else {
            at.up += 1;
        }
        return at;
    }

    void layLogic(const(LogicProgram)[] logic) {
        size_t next = 0;
        foreach (row; 0 .. ROWS) {
            foreach (along; 1 .. SIDE) {
                foreach (side; 0 .. 4) {
                    Within at = sideOf(row, along, side);
                    if (next < logic.length && isFree(at)) {
                        addBeside(row, at, CircuitBlock.logic, logic[next]);
                        next += 1;
                    }
                }
            }
        }
        if (next < logic.length) {
            isTooLarge = true;
        }
    }

    void addWire(Within at) {
        if (isFree(at)) {
            add(at, CircuitBlock.wire);
        }
    }

    void layWires() {
        int deepest = FIRST_DEEP;
        foreach (row; 0 .. ROWS) {
            if (reach[row] > 0) {
                Within end = wireAt(row, 0);
                foreach (along; 1 .. reach[row] + 1) {
                    addWire(Within(along, end.up, end.deep));
                }
                foreach (up; FIRST_UP .. end.up + 1) {
                    addWire(Within(0, up, end.deep));
                }
                deepest = higherOf(deepest, end.deep);
            }
        }
        foreach (deep; FIRST_DEEP .. deepest + 1) {
            addWire(Within(0, FIRST_UP, deep));
        }
    }

    static Plan of(ref const Wiring wiring) {
        Plan plan;
        plan.layShown(wiring.shown.slice());
        plan.layInputs(wiring.inputs.slice());
        plan.layLogic(wiring.logic.slice());
        plan.layWires();
        return plan;
    }

    void release() {
        parts.release();
    }
}

struct Run {
    size_t axis;
    int sign;

    int coordinate(int along) const {
        if (sign > 0) {
            return along;
        } else {
            return SIDE - 1 - along;
        }
    }
}

struct Stand {
    ChunkId chunk;
    Run along;
    Run up;
    Run deep;

    Cell cellOf(Within at) const {
        Cell cell;
        cell[along.axis] = cast(ubyte) along.coordinate(at.along);
        cell[up.axis] = cast(ubyte) up.coordinate(at.up);
        cell[deep.axis] = cast(ubyte) deep.coordinate(at.deep);
        return cell;
    }
}

Vec3!float seenAt(ref const Game game, ChunkId chunk, Cell cell) {
    uint index = spotOf(game, Placement(chunk, cell)).cell;
    return sightingOfPosition(game, Position(chunk.node, Motion!float.shiftTo(game.blockCenter(chunk, index)))).direction;
}

Run runToward(ref const Game game, ChunkId chunk, Vec3!float wanted, size_t skipped, size_t alsoSkipped) {
    enum ubyte MIDDLE = SIDE / 2;
    Vec3!float from = seenAt(game, chunk, Cell(MIDDLE, MIDDLE, MIDDLE));
    Run best;
    float most = -float.infinity;
    foreach (axis; 0 .. AXIS_COUNT) {
        if (axis != skipped && axis != alsoSkipped) {
            Cell next = Cell(MIDDLE, MIDDLE, MIDDLE);
            next[axis] += 1;
            float toward = seenAt(game, chunk, next).plus(from.scaled(-1)).dot(wanted);
            foreach (sign; [-1, 1]) {
                if (toward * sign > most) {
                    most = toward * sign;
                    best = Run(axis, sign);
                }
            }
        }
    }
    return best;
}

Stand standIn(ref const Game game, ChunkId chunk) {
    Vec3!int rising = game.world.graph.stepUpIn(ChunkSlot(game.world.graph.slotOf(chunk.node).value, chunk.corner));
    Vec3!float up = game.characterState.up;
    Vec3!float ahead = game.camera.heading.rotate(CAMERA_FORWARD).rejectAlong(up);
    Stand stand;
    stand.chunk = chunk;
    stand.up = runToward(game, chunk, up, AXIS_COUNT, AXIS_COUNT);
    foreach (axis; 0 .. AXIS_COUNT) {
        if (rising[axis] != 0) {
            stand.up = Run(axis, rising[axis]);
        }
    }
    stand.along = runToward(game, chunk, ahead.cross(up), stand.up.axis, AXIS_COUNT);
    stand.deep = runToward(game, chunk, ahead, stand.up.axis, stand.along.axis);
    return stand;
}

bool hasRoom(ref const Game game, ref const Stand stand, ref const Plan plan) {
    size_t index = 0;
    while (index < plan.parts.length && game.materialAt(stand.chunk, spotOf(game, Placement(stand.chunk, stand.cellOf(plan.parts.ptr[index].at))).cell) == Maybe!Material.of(Material.none)) {
        index += 1;
    }
    return index == plan.parts.length;
}

Maybe!Stand standFor(ref Game game, ref const Plan plan) {
    Vec3!float up = game.characterState.up;
    Vec3!float ahead = game.camera.heading.rotate(CAMERA_FORWARD).rejectAlong(up);
    Vec3!float level = ahead.scaled(1 / ahead.magnitude);
    float cell = game.blockLength().value;
    Maybe!BlockSpot own = spotAt(game, game.characterState.position);
    Maybe!Stand found;
    foreach (over; OVER_CELLS) {
        foreach (away; AWAY_CELLS) {
            if (!found.exists) {
                Position at = game.world.graph.movedBy(game.characterState.position, level.scaled(away * cell).plus(up.scaled(over * cell)));
                if (game.supply == ChunkSupply.onDemand) {
                    game.generateWithin(at, Length(SPOT_REACH_CELLS * cell));
                }
                Maybe!BlockSpot spot = spotAt(game, at);
                if (spot.exists && !(own.exists && own.value.chunk == spot.value.chunk)) {
                    Stand stand = standIn(game, spot.value.chunk);
                    if (hasRoom(game, stand, plan)) {
                        found = Maybe!Stand.of(stand);
                    }
                }
            }
        }
    }
    return found;
}

struct LaidCircuit {
    Wiring wiring;
    Array!BlockSpot levers;
    BlockSpot wire;
    CircuitFault fault;
    Stand stand;

    bool isLaid() const {
        return !fault.isPresent();
    }

    void fail(string message) {
        fault.line = 1;
        printed(fault.text[], "%s", message.ptr);
    }

    void release() {
        wiring.release();
        levers.release();
    }
}

BlockSpot layPart(ref Game game, ref const Stand stand, ref const LaidPart part) {
    Placement spot = Placement(stand.chunk, stand.cellOf(part.at));
    BlockSpot at = spotOf(game, spot);
    Material material = game.tables.signals.circuitBlocks[part.block];
    game.world.setVoxel(spot.chunk, spot.coords, material, Cause.player);
    keepSignalBlock(game, at, material);
    const(uint)* found = game.signals.blockAt.find(at);
    if (found !is null) {
        SignalBlock* block = &game.signals.blocks.ptr[*found];
        foreach (line, ref rule; part.program.rules[0 .. part.program.count]) {
            block.sent[line] = rule.sent;
            block.text[line] = rule.worth;
            block.when[line] = rule.when;
        }
    }
    return at;
}

LaidCircuit layCircuit(ref Game game, const(char)[] source) {
    LaidCircuit laid;
    Circuit circuit = circuitOf(source);
    laid.fault = circuit.fault;
    if (laid.isLaid()) {
        Array!Label spare = spareSignals(game);
        laid.wiring = wiringOf(circuit, spare.slice());
        laid.fault = laid.wiring.fault;
        spare.release();
    }
    if (laid.isLaid()) {
        Plan plan = Plan.of(laid.wiring);
        if (plan.isTooLarge) {
            laid.fail("it does not fit in one chunk");
        } else {
            Maybe!Stand stand = standFor(game, plan);
            if (!stand.exists) {
                laid.fail("there is no room for it ahead of you");
            } else {
                laid.stand = stand.value;
                foreach (ref part; plan.parts.slice()) {
                    BlockSpot at = layPart(game, stand.value, part);
                    if (part.block == CircuitBlock.lever) {
                        laid.levers.append(at);
                    } else if (part.block == CircuitBlock.wire) {
                        laid.wire = at;
                    }
                }
            }
        }
        plan.release();
    }
    circuit.release();
    return laid;
}

uint circuitCount(ref const Game game) {
    return cast(uint)(BUILT_IN_CIRCUITS.length + game.circuits.length);
}

CircuitSource circuitAt(ref const Game game, uint index) {
    if (index < BUILT_IN_CIRCUITS.length) {
        return BUILT_IN_CIRCUITS[index];
    } else {
        const(OwnCircuit)* own = &game.circuits.ptr[index - BUILT_IN_CIRCUITS.length];
        return CircuitSource(own.title.slice(), cast(const(char)[]) own.text.slice());
    }
}

struct OwnCircuit {
    Label title;
    Array!ubyte text;
}

void layChosen(ref Game game, uint index) {
    CircuitSource source = circuitAt(game, index);
    LaidCircuit laid = layCircuit(game, source.text);
    char[NOTE_CAPACITY] buffer;
    if (laid.isLaid()) {
        game.closeScreen();
        game.write(0, printed(buffer[], "%.*s is built ahead of you.", cast(int) source.title.length, source.title.ptr));
    } else {
        game.write(0, printed(buffer[], "%.*s, line %u: %s.", cast(int) source.title.length, source.title.ptr, laid.fault.line, laid.fault.text.ptr));
    }
    laid.release();
}
