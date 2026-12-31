module plugins.circuits.standing;

import base.array : Array;
import base.numbers : higherOf;
import common.material : Material, Materials;
import plugins.circuits.circuitlang : Circuit, circuitOf;
import plugins.circuits.circuits : LaidPart, Plan, Within;
import plugins.circuits.circuitwiring : LogicProgram, Wiring, wiringOf;
import plugins.circuits.signals : CircuitBlock, SignalPart;
import plugins.crafting.blocks : GameBlocks;
import plugins.crafting.facts : Facts, ProgramLine;
import plugins.earth.blocks : lit, solid;

struct StandingPart {
    Within at;
    Material material;
}

struct Programmed {
    Material material;
    CircuitBlock block;
    LogicProgram program;
    size_t firstLine;
}

struct StandingCircuit {
    Array!StandingPart parts;
    Array!Programmed programmed;
    Array!ProgramLine lines;
    Within size;

    void release() {
        parts.release();
        programmed.release();
        lines.release();
    }
}

Material programmedBlock(ref Materials materials, CircuitBlock block) {
    final switch (block) {
        case CircuitBlock.logic:
            return materials.lit("logic block", 0x32343c, 0.03f);
        case CircuitBlock.display:
            return materials.lit("digit display", 0x101418);
        case CircuitBlock.lamp:
            return materials.solid("signal lamp", 0x3c3a34, 0.04f);
        case CircuitBlock.wire:
        case CircuitBlock.lever:
            assert(false);
    }
}

Material usualBlock(ref const GameBlocks blocks, CircuitBlock block) {
    final switch (block) {
        case CircuitBlock.wire:
            return blocks.thinWire;
        case CircuitBlock.logic:
            return blocks.logicBlock;
        case CircuitBlock.lever:
            return blocks.lever;
        case CircuitBlock.display:
            return blocks.signalDisplay;
        case CircuitBlock.lamp:
            return blocks.signalLamp;
    }
}

bool isDisplayAt(ref const Plan plan, Within at) {
    size_t index = 0;
    while (index < plan.parts.length && !(plan.parts.ptr[index].at == at && plan.parts.ptr[index].block == CircuitBlock.display)) {
        index += 1;
    }
    return index < plan.parts.length;
}

Within stoodOnEnd(ref const Plan plan, ref const LaidPart part) {
    int height = part.at.along;
    if (part.block == CircuitBlock.display) {
        int first = height;
        while (isDisplayAt(plan, Within(first - 1, part.at.up, part.at.deep))) {
            first -= 1;
        }
        int last = height;
        while (isDisplayAt(plan, Within(last + 1, part.at.up, part.at.deep))) {
            last += 1;
        }
        height = first + last - height;
    }
    return Within(part.at.up, height, part.at.deep);
}

StandingCircuit layStanding(ref Materials materials, ref const GameBlocks blocks, const(char)[] source) {
    StandingCircuit made;
    Circuit circuit = circuitOf(source);
    Wiring wiring = wiringOf(circuit, null);
    assert(!circuit.fault.isPresent() && !wiring.fault.isPresent());
    Plan plan = Plan.of(wiring);
    foreach (ref part; plan.parts.slice()) {
        Material material = usualBlock(blocks, part.block);
        if (part.program.count > 0) {
            material = programmedBlock(materials, part.block);
            made.programmed.append(Programmed(material, part.block, part.program));
        }
        Within at = stoodOnEnd(plan, part);
        made.parts.append(StandingPart(at, material));
        made.size = Within(higherOf(made.size.along, at.along + 1), higherOf(made.size.up, at.up + 1), higherOf(made.size.deep, at.deep + 1));
    }
    foreach (ref each; made.programmed.slice()) {
        each.firstLine = made.lines.length;
        foreach (ref rule; each.program.rules[0 .. each.program.count]) {
            made.lines.append(ProgramLine(rule.sent.slice(), rule.worth.slice(), rule.when.slice()));
        }
    }
    plan.release();
    wiring.release();
    circuit.release();
    return made;
}

SignalPart partOfBlock(CircuitBlock block) {
    final switch (block) {
        case CircuitBlock.wire:
            return SignalPart.conductor;
        case CircuitBlock.logic:
            return SignalPart.logic;
        case CircuitBlock.lever:
            return SignalPart.lever;
        case CircuitBlock.display:
            return SignalPart.display;
        case CircuitBlock.lamp:
            return SignalPart.reactor;
    }
}

void describeStanding(ref Facts known, ref const GameBlocks blocks, ref const StandingCircuit standing, string told) {
    foreach (ref each; standing.programmed.slice()) {
        with (known.of(each.material)) {
            breakSeconds = 0.5f;
            signal = partOfBlock(each.block);
            rests = usualBlock(blocks, each.block);
            program = standing.lines.slice()[each.firstLine .. each.firstLine + each.program.count];
            about = told;
        }
        if (each.block == CircuitBlock.lamp) {
            known.of(each.material).lights = blocks.signalLampLit;
        }
    }
}
