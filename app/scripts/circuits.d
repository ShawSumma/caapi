module app.scripts.circuits;

import app.script : Script, degrees;
import app.scripts.claims : Measure, Topic, claim, link;
import app.scripts.tests : heldAt, turnAt;
import app.scripts.views : aimAt, noclip;
import walk = app.scripts.walk;
import base.numbers : higherOf;
import base.units : Length, Time;
import common.character.controller : MovementMode;
import common.position : Position;
import geometry.lorentz : Motion;
import plugins.game.bindings : Rules;
import plugins.game.circuitlang : Circuit, CircuitRun, NameKind, circuitOf;
import plugins.game.circuits : BUILT_IN_CIRCUITS, LaidCircuit, layCircuit;
import plugins.game.keys : Key;
import plugins.game.signallang : signalCalled;
import plugins.game.signals : signalAt;

enum Time FINE_STEP = Time(1.0f / 128);
enum uint MOST_STEPS_WAITED = 60 * 128;
enum float CIRCUIT_RISE = 0.25f;
enum float CIRCUIT_NEARER = 0.4f;
enum float CIRCUIT_ASIDE = 0.2f;

struct Compared {
    uint steps;
    uint values;
    uint wrong;
    int most;
}

int slotValue(ref Script world, ref const LaidCircuit laid, uint slot) {
    return signalAt(world.game, laid.wire, signalCalled(world.game, laid.wiring.slots.ptr[slot].slice()).value);
}

int phaseOf(ref Script world, ref const LaidCircuit laid) {
    return signalAt(world.game, laid.wire, signalCalled(world.game, laid.wiring.phase.slice()).value);
}

int shownNow(ref Script world, ref const LaidCircuit laid) {
    return signalAt(world.game, laid.wire, signalCalled(world.game, laid.wiring.shown.ptr[0].signal.slice()).value);
}

bool waitForStep(ref Script world, ref const LaidCircuit laid) {
    uint waited = 0;
    int before = phaseOf(world, laid);
    int now = before;
    while (now >= before && waited < MOST_STEPS_WAITED) {
        before = now;
        world.step();
        now = phaseOf(world, laid);
        waited += 1;
    }
    return now < before;
}

void compare(ref Script world, ref const LaidCircuit laid, ref CircuitRun run, uint steps, ref Compared compared) {
    foreach (_; 0 .. steps) {
        if (waitForStep(world, laid)) {
            compared.steps += 1;
            run.step();
            foreach (slot; 0 .. run.circuit.slots) {
                compared.values += 1;
                if (slotValue(world, laid, slot) != run.state.ptr[slot]) {
                    compared.wrong += 1;
                }
            }
            compared.most = higherOf(compared.most, shownNow(world, laid));
        }
    }
}

void turnInput(ref Script world, ref const LaidCircuit laid, ref CircuitRun run, uint input) {
    turnAt(world, laid.levers.ptr[input]);
    uint seen = 0;
    foreach (ref named; run.circuit.names.slice()) {
        if (named.kind == NameKind.input) {
            if (seen == input) {
                run.given.ptr[named.first] = 1 - run.given.ptr[named.first];
            }
            seen += 1;
        }
    }
}

void openGround(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.creative;
    world.setTimestep(FINE_STEP);
    world.step();
}

LaidCircuit laidOnPlane(ref Script world, const(char)[] source) {
    openGround(world);
    LaidCircuit laid = layCircuit(world.game, source);
    world.check(laid.isLaid(), "line %u: %s", laid.fault.line, laid.fault.text.ptr);
    return laid;
}

string sourceNamed(string title) {
    size_t index = 0;
    while (BUILT_IN_CIRCUITS[index].title != title) {
        index += 1;
    }
    return cast(string) BUILT_IN_CIRCUITS[index].text;
}

Compared matched(string title, uint steps)(ref Script world) {
    Compared compared;
    LaidCircuit laid = laidOnPlane(world, sourceNamed(title));
    if (!world.isFailed) {
        Circuit circuit = circuitOf(sourceNamed(title));
        CircuitRun run = CircuitRun.of(circuit);
        compare(world, laid, run, 2, compared);
        turnInput(world, laid, run, 0);
        compare(world, laid, run, steps, compared);
        run.release();
        circuit.release();
    }
    laid.release();
    return compared;
}

enum uint COUNTED_STEPS = 12;
enum uint CLOCK_STEPS = 64;
enum uint COMPUTED_STEPS = 210;
enum int LARGEST_FIBONACCI = 987;

void counterBuilt(ref Script world) {
    Compared counter = matched!("Counter", COUNTED_STEPS)(world);
    world.claim(Topic.signals, "A counter written in the circuit language is built out of logic blocks, wires, displays and a lever, and step for step it holds what the source says.", counter.steps == COUNTED_STEPS + 2 && counter.wrong == 0 && counter.most == COUNTED_STEPS - 1, Measure.of("steps", counter.steps), Measure.of("values that differ", counter.wrong), Measure.of("counted to", counter.most));
}

void randomBuilt(ref Script world) {
    Compared random = matched!("Random numbers", COUNTED_STEPS)(world);
    world.claim(Topic.signals, "A maker of random numbers written in the circuit language draws the numbers its source says.", random.steps == COUNTED_STEPS + 2 && random.wrong == 0 && random.most > 0, Measure.of("steps", random.steps), Measure.of("values that differ", random.wrong), Measure.of("the largest", random.most));
}

void clockBuilt(ref Script world) {
    Compared clock = matched!("Clock", CLOCK_STEPS)(world);
    world.claim(Topic.signals, "A clock written in the circuit language carries from its seconds into its minutes as its source says.", clock.steps == CLOCK_STEPS + 2 && clock.wrong == 0, Measure.of("steps", clock.steps), Measure.of("values compared", clock.values), Measure.of("that differ", clock.wrong));
}

void computerBuilt(ref Script world) {
    Compared computer = matched!("Computer", COMPUTED_STEPS)(world);
    world.claim(Topic.signals, "A computer written in the circuit language, with a program, a memory and a sum, runs in the game: step for step its registers and its memory hold what the source says.", computer.steps == COMPUTED_STEPS + 2 && computer.wrong == 0 && computer.most == LARGEST_FIBONACCI, Measure.of("the largest number it showed", computer.most), Measure.of("steps", computer.steps), Measure.of("values compared", computer.values), Measure.of("that differ", computer.wrong));
}

enum string EVERYTHING = "in first\nin second\nreg total\nreg turned\nram held 3\nrom table = 5 -7 11 0 13\nlet place = total % 5\nlet far = (total * 3 - turned) / (place + 1) + (total + 1) * (turned + 2) - (place - 4) * (total - turned)\ntotal <- (total + table[place] * first + 1) % 97\nturned <- -turned + second when first or not second\nheld[total % 4] <- far when place > 0 and far != 3\nheld[1] <- held[2] + 1 when place >= 4\nshow far wide 4\nshow held[total % 3] wide 3\nlamp first and second\n";
enum uint MIXED_STEPS = 30;

void everyPart(ref Script world) {
    LaidCircuit laid = laidOnPlane(world, EVERYTHING);
    Compared compared;
    if (!world.isFailed) {
        Circuit circuit = circuitOf(EVERYTHING);
        CircuitRun run = CircuitRun.of(circuit);
        compare(world, laid, run, MIXED_STEPS, compared);
        turnInput(world, laid, run, 0);
        compare(world, laid, run, MIXED_STEPS, compared);
        turnInput(world, laid, run, 1);
        compare(world, laid, run, MIXED_STEPS, compared);
        turnInput(world, laid, run, 0);
        compare(world, laid, run, MIXED_STEPS, compared);
        run.release();
        circuit.release();
    }
    laid.release();
    world.claim(Topic.signals, "Every part of the circuit language means the same built as written: inputs turned while it runs, sums too long for one rule, tables, a memory written in two places, conditions and signs.", compared.steps == 4 * MIXED_STEPS && compared.wrong == 0, Measure.of("steps", compared.steps), Measure.of("values compared", compared.values), Measure.of("that differ", compared.wrong));
}

enum uint BIG_CELLS = 90;
enum uint BIG_STEPS = 12;

void bigCircuit(ref Script world) {
    enum string BIG = "in run\nreg at\nram held 90\nat <- (at + 1) % 90 when run\nheld[at] <- held[(at * 7) % 90] + at * at when run\nshow held[at] wide 4\n";
    LaidCircuit laid = laidOnPlane(world, BIG);
    Compared compared;
    if (!world.isFailed) {
        Circuit circuit = circuitOf(BIG);
        CircuitRun run = CircuitRun.of(circuit);
        turnInput(world, laid, run, 0);
        compare(world, laid, run, BIG_STEPS, compared);
        run.release();
        circuit.release();
    }
    world.claim(Topic.signals, "A circuit with a memory of ninety words is built in one chunk and still holds what its source says.", compared.steps == BIG_STEPS && compared.wrong == 0, Measure.of("logic blocks", laid.wiring.logic.length), Measure.of("steps", compared.steps), Measure.of("values that differ", compared.wrong));
    laid.release();
}

struct Mistake {
    string source;
    uint line;
}

immutable Mistake[9] MISTAKES = [
    Mistake("in run\nlet x = y + 1\n", 2),
    Mistake("reg a\nreg a\n", 2),
    Mistake("reg a\n\na <- (a + 1\n", 3),
    Mistake("let x = 1\nx <- 2\n", 2),
    Mistake("ram m 0\n", 1),
    Mistake("ram m 4\nlet x = m + 1\n", 2),
    Mistake("reg a\na + 1\n", 2),
    Mistake("show 1 wide 12\n", 1),
    Mistake("reg when\n", 1),
];

void mistakesTold(ref Script world) {
    uint told = 0;
    foreach (ref mistake; MISTAKES) {
        Circuit circuit = circuitOf(mistake.source);
        if (circuit.fault.line == mistake.line) {
            told += 1;
        }
        circuit.release();
    }
    world.claim(Topic.signals, "A mistake in the source of a circuit is told with the line it is on, and nothing is built.", told == MISTAKES.length, Measure.of("mistakes", MISTAKES.length), Measure.of("told on their line", told));
}

void circuitView(string title, double seconds)(ref Script view) {
    LaidCircuit laid = laidOnPlane(view, sourceNamed(title));
    if (!view.isFailed) {
        turnAt(view, laid.levers.ptr[0]);
        view.wait(seconds);
        Position at = Position(laid.wire.chunk.node, Motion!float.shiftTo(view.game.blockCenter(laid.wire.chunk, laid.wire.cell)));
        view.mode(MovementMode.noclip);
        noclip(view, CIRCUIT_RISE, Key.jump);
        aimAt(view, at);
        noclip(view, CIRCUIT_NEARER, Key.forward);
        noclip(view, CIRCUIT_ASIDE, Key.right);
    }
    laid.release();
    view.step();
}
