module plugins.pharmacology.tape;

import base.maybe : Maybe;
import base.units : Ratio;
import plugins.pharmacology.molecule : CONJUGATED_BIT, FRAGMENT_MASK, Fragment, GRID_CELLS, Molecule, fragmentAt, fragmentCount, withFragment;
import plugins.pharmacology.pocket : Pocket, PocketCell;

enum uint TAPE_LENGTH = 2 * GRID_CELLS;
enum uint POCKET_START = 0;
enum uint LIGAND_START = GRID_CELLS;
enum uint MOST_RUN_STEPS = 729;
enum uint OP_COUNT = 16;
enum uint WANTED_SHIFT = 2;

enum Op : ubyte {
    none,
    left,
    right,
    otherLeft,
    otherRight,
    decrease,
    increase,
    copyOut,
    copyIn,
    loop,
    loopEnd,
}

struct Tape {
    ubyte[TAPE_LENGTH] cells;
}

struct Run {
    Tape before;
    Tape after;
    uint steps;
    uint rewritten;

    Ratio turn() const {
        return Ratio(cast(float) rewritten / GRID_CELLS);
    }
}

ubyte symbolOf(PocketCell cell) {
    return cast(ubyte)(cell.kind | cell.wanted << WANTED_SHIFT);
}

Tape tapeOf(ref const Pocket pocket, Molecule pose) {
    Tape tape;
    foreach (cell; 0 .. GRID_CELLS) {
        tape.cells[POCKET_START + cell] = symbolOf(pocket.cells[cell]);
        tape.cells[LIGAND_START + cell] = pose.fragmentAt(cell).bits;
    }
    return tape;
}

Maybe!Molecule productOf(ref const Run run, Molecule pose) {
    Molecule made;
    made.packed[1] = pose.packed[1] & CONJUGATED_BIT;
    foreach (cell; 0 .. GRID_CELLS) {
        made = made.withFragment(cell, Fragment(cast(ubyte)(run.after.cells[LIGAND_START + cell] & FRAGMENT_MASK)));
    }
    if (made == pose || fragmentCount(made) == 0) {
        return Maybe!Molecule.init;
    } else {
        return Maybe!Molecule.of(made);
    }
}

enum uint MOST_PROGRAM = 64;
enum uint FLAG_CELL = GRID_CELLS;
enum uint MOLECULE_BYTES = GRID_CELLS + 1;
enum ubyte RIGHT_BYTE = 2;
enum ubyte DECREASE_BYTE = 5;
enum ubyte INCREASE_BYTE = 6;
enum ubyte LOOP_BYTE = 11;
enum ubyte LOOP_END_BYTE = 14;

struct Program {
    ubyte[MOST_PROGRAM] bytes;
    uint length;

    void add(ubyte symbol, uint times) {
        foreach (_; 0 .. times) {
            assert(length < MOST_PROGRAM);
            bytes[length] = symbol;
            length += 1;
        }
    }
}

Molecule reworkedBy(ref const Program program, Molecule molecule) {
    ubyte[MOST_PROGRAM + MOLECULE_BYTES] cells = 0;
    foreach (index; 0 .. program.length) {
        cells[index] = program.bytes[index];
    }
    foreach (cell; 0 .. GRID_CELLS) {
        cells[program.length + cell] = molecule.fragmentAt(cell).bits;
    }
    if ((molecule.packed[1] & CONJUGATED_BIT) != 0) {
        cells[program.length + FLAG_CELL] = 1;
    }
    ubyte[] tape = cells[0 .. program.length + MOLECULE_BYTES];
    executed(tape, program.length, 0);
    Molecule made;
    foreach (cell; 0 .. GRID_CELLS) {
        made = made.withFragment(cell, Fragment(cast(ubyte)(tape[program.length + cell] & FRAGMENT_MASK)));
    }
    if (tape[program.length + FLAG_CELL] != 0) {
        made.packed[1] |= CONJUGATED_BIT;
    }
    return made;
}

immutable Op[OP_COUNT] OPS = [Op.none, Op.left, Op.right, Op.otherLeft, Op.otherRight, Op.decrease, Op.increase, Op.copyOut, Op.copyIn, Op.right, Op.left, Op.loop, Op.copyOut, Op.otherRight, Op.loopEnd, Op.increase];

Op opOf(ubyte symbol) {
    return OPS[symbol % OP_COUNT];
}

bool isRewritten(ref const Run run, uint cell) {
    return run.after.cells[POCKET_START + cell] != run.before.cells[POCKET_START + cell];
}

uint wrapped(int at, size_t length) {
    return cast(uint)((at % cast(int) length + cast(int) length) % cast(int) length);
}

uint matchForward(const(ubyte)[] tape, uint from) {
    uint depth = 1;
    uint at = from + 1;
    while (at < tape.length && depth > 0) {
        if (opOf(tape[at]) == Op.loop) {
            depth += 1;
        } else if (opOf(tape[at]) == Op.loopEnd) {
            depth -= 1;
        }
        at += 1;
    }
    return at;
}

uint matchBack(const(ubyte)[] tape, uint from) {
    uint depth = 1;
    int at = cast(int) from - 1;
    while (at >= 0 && depth > 0) {
        if (opOf(tape[at]) == Op.loopEnd) {
            depth += 1;
        } else if (opOf(tape[at]) == Op.loop) {
            depth -= 1;
        }
        at -= 1;
    }
    if (depth > 0) {
        return cast(uint) tape.length;
    } else {
        return cast(uint)(at + 1);
    }
}

uint executed(ubyte[] tape, uint start, uint otherStart) {
    uint steps = 0;
    uint ip = 0;
    uint head = start;
    uint other = otherStart;
    while (ip < tape.length && steps < MOST_RUN_STEPS) {
        uint next = ip + 1;
        final switch (opOf(tape[ip])) {
            case Op.none:
                break;
            case Op.left:
                head = wrapped(cast(int) head - 1, tape.length);
                break;
            case Op.right:
                head = wrapped(cast(int) head + 1, tape.length);
                break;
            case Op.otherLeft:
                other = wrapped(cast(int) other - 1, tape.length);
                break;
            case Op.otherRight:
                other = wrapped(cast(int) other + 1, tape.length);
                break;
            case Op.decrease:
                tape[head] = cast(ubyte)(tape[head] - 1);
                break;
            case Op.increase:
                tape[head] = cast(ubyte)(tape[head] + 1);
                break;
            case Op.copyOut:
                tape[other] = tape[head];
                break;
            case Op.copyIn:
                tape[head] = tape[other];
                break;
            case Op.loop:
                if (tape[head] == 0) {
                    next = matchForward(tape, ip);
                }
                break;
            case Op.loopEnd:
                if (tape[head] != 0) {
                    next = matchBack(tape, ip);
                }
                break;
        }
        ip = next;
        steps += 1;
    }
    return steps;
}

Run ran(ref const Pocket pocket, Molecule pose) {
    Run run;
    run.before = tapeOf(pocket, pose);
    Tape tape = run.before;
    run.steps = executed(tape.cells[], POCKET_START, LIGAND_START);
    run.after = tape;
    foreach (cell; 0 .. GRID_CELLS) {
        if (run.isRewritten(cell)) {
            run.rewritten += 1;
        }
    }
    return run;
}
