module plugins.game.stacking;

import core.stdc.math : cosf, roundf, sinf;
import base.hashmap : FIBONACCI_MULTIPLIER;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : PI, clamped, lowerOf;
import base.splitmix : SplitMix;
import base.stdio : printed;
import base.units : Time;
import client.sights : Probed, probeSight, sightAt, sightCount;
import common.content.graph : ContentGraph;
import common.material : MaterialSet, has;
import common.node : ChunkId;
import common.position : Position;
import contract.material : Material;
import plugins.game.finding : firstArrivalOf;
import plugins.game.game : Game;
import plugins.game.hud : Box, Column, DIM, Hud, LINE_CAPACITY, Panel, WHITE, rgba;
import plugins.game.input : CLOSE_LABEL;
import plugins.game.marks : MOST_MARKS, Mark;
import plugins.game.names : NAME_CAPACITY, spanText;
import plugins.game.naming : Label;
import plugins.game.notes : NOTE_CAPACITY;
import plugins.game.roles : STACK_CONSOLE_ROLE, blocksFilling;
import plugins.game.save : Reader, Remap, Section, Writer;
import plugins.game.ui : UiAction, UiKind;
import plugins.game.widgets : actOn, buttonRow, titled;

enum uint FIELD_SIDE = 16;
enum uint FIELD_CELLS = FIELD_SIDE * FIELD_SIDE;
enum uint ARMS = 6;
enum uint ARM_REACH = 5;
enum float SIGNAL = 1;
enum float NOISE = 4;
enum uint MOST_FRAMES = 81;
enum uint MOST_STACKS = 1 << 10;
enum float DARKEST_SHOWN = -0.4f;
enum float BRIGHTEST_SHOWN = 1.2f;
enum ulong STACK_SALT = 0x53_5441_434B;
enum ulong DRIFT_OF_FRAME_SALT = 0x4452_4946;
enum ulong NOISE_SALT = 0x4E_4F49_5345;
enum ulong ASTRAY_SALT = 0x41_5354_5241_59;
enum uint STACK_CORNER_SHIFT = 32;
enum uint FRAMES_THAT_FIND = 27;
enum ulong FOUND_SALT = 0x46_4F55_4E44;
enum string STACK_FOUND_NOTHING = "The picture shows a place, but not where it is.";
enum string STACKS_SECTION = "game:stacks";

enum Reference : ubyte {
    notch,
    guideStar,
    plateEdge,
}

enum uint REFERENCES = Reference.max + 1;
immutable string[REFERENCES] REFERENCE_NAMES = [Reference.notch: "notch", Reference.guideStar: "guide star", Reference.plateEdge: "plate edge"];

struct Field {
    float[FIELD_CELLS] values = 0;
}

struct Shift {
    uint x;
    uint y;
}

struct KeptStack {
    ChunkId chunk;
    uint cell;
    uint frames;
    Reference reference;
    Time first;
    Time last;
}

bool isStackConsole(ref const Game game, Material material) {
    return game.tables.stackConsoles.has(material);
}

void buildStacking(ref ContentGraph graph, ref MaterialSet consoles) {
    consoles = blocksFilling(graph, STACK_CONSOLE_ROLE);
}

ulong plateSeed(ChunkId chunk, uint cell) {
    ulong place = (cast(ulong) chunk.corner << STACK_CORNER_SHIFT) | cell;
    return chunk.node.spice() ^ STACK_SALT ^ ((place + 1) * FIBONACCI_MULTIPLIER);
}

Reference trueReference(ulong seed) {
    return cast(Reference)(SplitMix(seed).next() % REFERENCES);
}

Field subjectOf(ulong seed) {
    Field subject;
    float turned = SplitMix(seed).roll() * 2 * PI / ARMS;
    float center = FIELD_SIDE / 2;
    foreach (arm; 0 .. ARMS) {
        foreach (reach; 0 .. ARM_REACH + 1) {
            float angle = turned + arm * 2 * PI / ARMS;
            uint x = cast(uint) roundf(center + reach * cosf(angle));
            uint y = cast(uint) roundf(center + reach * sinf(angle));
            subject.values[y * FIELD_SIDE + x] = SIGNAL;
        }
    }
    return subject;
}

Shift shiftFrom(ulong seed) {
    SplitMix rng = SplitMix(seed);
    uint x = cast(uint)(rng.next() % FIELD_SIDE);
    uint y = cast(uint)(rng.next() % FIELD_SIDE);
    return Shift(x, y);
}

Shift driftOfFrame(ulong seed, uint frame) {
    return shiftFrom(seed ^ DRIFT_OF_FRAME_SALT ^ ((frame + 1) * FIBONACCI_MULTIPLIER));
}

Shift measuredShift(ulong seed, uint frame, Reference reference) {
    if (reference == trueReference(seed)) {
        return driftOfFrame(seed, frame);
    } else {
        return shiftFrom(seed ^ ASTRAY_SALT ^ reference ^ ((frame + 1) * FIBONACCI_MULTIPLIER));
    }
}

Field frameOfPlate(ulong seed, uint frame) {
    Field subject = subjectOf(seed);
    Shift drift = driftOfFrame(seed, frame);
    SplitMix noise = SplitMix(seed ^ NOISE_SALT ^ ((frame + 1) * FIBONACCI_MULTIPLIER));
    Field made;
    foreach (y; 0 .. FIELD_SIDE) {
        foreach (x; 0 .. FIELD_SIDE) {
            uint fromX = (x + FIELD_SIDE - drift.x) % FIELD_SIDE;
            uint fromY = (y + FIELD_SIDE - drift.y) % FIELD_SIDE;
            made.values[y * FIELD_SIDE + x] = subject.values[fromY * FIELD_SIDE + fromX] + NOISE * (2 * noise.roll() - 1);
        }
    }
    return made;
}

Field stackedPlate(ulong seed, uint frames, Reference reference) {
    Field sum;
    foreach (frame; 0 .. frames) {
        Field exposed = frameOfPlate(seed, frame);
        Shift measured = measuredShift(seed, frame, reference);
        foreach (y; 0 .. FIELD_SIDE) {
            foreach (x; 0 .. FIELD_SIDE) {
                sum.values[y * FIELD_SIDE + x] += exposed.values[(y + measured.y) % FIELD_SIDE * FIELD_SIDE + (x + measured.x) % FIELD_SIDE] / frames;
            }
        }
    }
    return sum;
}

MaybeIndex!uint stackAt(ref const Game game, ChunkId chunk, uint cell) {
    uint index = 0;
    while (index < game.stacks.length && !(game.stacks.ptr[index].chunk == chunk && game.stacks.ptr[index].cell == cell)) {
        index += 1;
    }
    if (index < game.stacks.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

void chooseReference(ref Game game, uint chosen) {
    MaybeIndex!uint found = stackAt(game, game.machine, game.machineCell);
    KeptStack fresh = KeptStack(game.machine, game.machineCell, 0, cast(Reference) chosen);
    if (!found.exists && game.stacks.length < MOST_STACKS) {
        game.stacks.append(fresh);
    } else if (found.exists && game.stacks.ptr[found.value].reference != fresh.reference) {
        game.stacks.ptr[found.value] = fresh;
    }
}

void addExposure(ref Game game, uint index) {
    MaybeIndex!uint found = stackAt(game, game.machine, game.machineCell);
    if (found.exists && game.stacks.ptr[found.value].frames < MOST_FRAMES) {
        KeptStack* kept = &game.stacks.ptr[found.value];
        if (kept.frames == 0) {
            kept.first = game.time;
        }
        kept.last = game.time;
        kept.frames += 1;
        if (kept.frames == FRAMES_THAT_FIND && kept.reference == trueReference(plateSeed(kept.chunk, kept.cell))) {
            markFound(game, plateSeed(kept.chunk, kept.cell));
        }
    }
}

Label labelOf(const(char)[] text) {
    Label made;
    foreach (letter; text) {
        made.append(letter);
    }
    return made;
}

void markFound(ref Game game, ulong seed) {
    char[NOTE_CAPACITY] buffer;
    game.world.joinAhead();
    uint sights = sightCount(game.world.graph);
    Maybe!Position found;
    const(char)[] title;
    if (sights > 0 && game.marks.length < MOST_MARKS) {
        uint index = cast(uint)(SplitMix(seed ^ FOUND_SALT).next() % sights);
        Probed probed = probeSight(game.world.graph, index, firstArrivalOf(game, index));
        title = sightAt(game.world.graph, index).title;
        if (probed.found.exists && game.world.graph.slotOf(probed.found.value.stand.node).exists) {
            found = Maybe!Position.of(probed.found.value.stand);
        }
    }
    if (found.exists) {
        game.world.graph.reference(game.world.graph.slotOf(found.value.node).value);
        game.marks.append(Mark(found.value, labelOf(title)));
        game.write(0, printed(buffer[], "The picture shows a place that is now marked on your map: %.*s.", cast(int) title.length, title.ptr));
    } else {
        game.write(0, STACK_FOUND_NOTHING);
    }
}

uint shadeOf(float value) {
    uint level = cast(uint)(255 * clamped((value - DARKEST_SHOWN) / (BRIGHTEST_SHOWN - DARKEST_SHOWN), 0.0f, 1.0f));
    return rgba(level, level, level, 255);
}

void drawField(ref Hud hud, ref const Field field, Box area) {
    float side = lowerOf(area.w, area.h) / FIELD_SIDE;
    foreach (y; 0 .. FIELD_SIDE) {
        foreach (x; 0 .. FIELD_SIDE) {
            hud.rect(area.x + x * side, area.y + y * side, side, side, shadeOf(field.values[y * FIELD_SIDE + x]));
        }
    }
}

void buildStack(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    Box content = titled(hud, area, "Stacking console", CLOSE_LABEL, closing);
    float controls = (content.w - hud.padding()) / 2;
    Box left = Box(content.x, content.y, controls, content.h);
    Box right = Box(content.x + controls + hud.padding(), content.y, controls, content.h);
    Panel panel = hud.scrollPanel(left, Column.first);
    MaybeIndex!uint found = stackAt(game, game.machine, game.machineCell);
    char[LINE_CAPACITY] buffer;
    hud.row(panel, "Choose how to line up the exposures. Only 1 of these ways gives a picture.", DIM);
    foreach (reference; 0 .. REFERENCES) {
        string name = REFERENCE_NAMES[reference];
        buttonRow(hud, panel, printed(buffer[], "Line up by %.*s", cast(int) name.length, name.ptr), Maybe!UiAction.of(actOn(&chooseReference, reference)));
    }
    if (found.exists) {
        KeptStack kept = game.stacks.ptr[found.value];
        string name = REFERENCE_NAMES[kept.reference];
        buttonRow(hud, panel, "Add 1 exposure", Maybe!UiAction.of(actOn(&addExposure, 0)));
        hud.row(panel, printed(buffer[], "Exposures lined up by %.*s: %u. The picture is ready at %u.", cast(int) name.length, name.ptr, kept.frames, FRAMES_THAT_FIND), WHITE);
        if (kept.frames > 0) {
            char[NAME_CAPACITY] firstNamed;
            char[NAME_CAPACITY] lastNamed;
            const(char)[] first = spanText(kept.first, firstNamed[]);
            const(char)[] last = spanText(kept.last, lastNamed[]);
            hud.row(panel, printed(buffer[], "Taken between %.*s and %.*s into this world.", cast(int) first.length, first.ptr, cast(int) last.length, last.ptr), DIM);
            Field shown = stackedPlate(plateSeed(game.machine, game.machineCell), kept.frames, kept.reference);
            drawField(hud, shown, right);
        }
    }
    hud.closeScroll(panel, left, Column.first);
}

void writeStacks(ref const Game game, ref Writer writer) {
    uint count = cast(uint) game.stacks.length;
    writer.put(count);
    writer.putAll(game.stacks.slice());
}

void readStacks(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count) && count <= MOST_STACKS;
    uint taken = 0;
    while (whole && taken < count) {
        KeptStack kept;
        whole = reader.take(kept);
        if (whole) {
            game.stacks.append(kept);
        }
        taken += 1;
    }
}

immutable Section STACKS = Section(STACKS_SECTION, &writeStacks, &readStacks);
