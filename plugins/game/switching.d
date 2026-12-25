module plugins.game.switching;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.stdio : printed;
import client.world : Placement;
import common.content.graph : ContentGraph, targetOf;
import common.material : MATERIAL_KIND, MaterialSet, has, including, joined, materialOfNode;
import common.node : ChunkId;
import contract.content : ContentRef, Holder;
import contract.material : Material;
import geometry.cube : DIRECTIONS;
import plugins.game.around : BlockSearch, BlockSpot, NearBlock, coordsOfBlock, searchAround;
import plugins.game.game : Game, Held;
import plugins.game.hud : Box, CYAN, Column, DIM, Hud, LINE_CAPACITY, Panel, WHITE;
import plugins.game.input : CLOSE_LABEL;
import plugins.game.naming : Label, NameOwner;
import plugins.game.save : Reader, Remap, Section, Writer;
import plugins.game.turning : Turning, isTurnable, targetedBy;
import plugins.game.ui : UiAction, UiKind;
import plugins.game.widgets : actOn, buttonRow, isNaming, titled, typedName;

enum string CARD_KIND = "switching-card";
enum string SWITCHING_SECTION = "game:switching";
enum string STEP_EDGE = "step";
enum uint MOST_STEPS = 12;
enum uint MOST_TURNS_IN_A_CYCLE = 8;
enum uint MOST_CARD_STATES = 1 << 12;
enum uint CARD_STEPS = 16;

struct CardStep {
    const(char)[] text;
    Material wants;
    Material plate;
    Material holding;
}

struct SwitchingCard {
    const(char)[] title;
    CardStep[MOST_STEPS] steps;
    uint count;
    Material dark;
    Material lit;
}

struct CardState {
    ChunkId chunk;
    uint cell;
    uint done;
    Label note;
}

struct Switching {
    Array!SwitchingCard cards;
    Array!(MaybeIndex!uint) cardOfMaterial;
    MaterialSet cardBlocks;
    MaterialSet cardDevices;
    MaterialSet plates;
}

bool isCard(ref const Switching switching, Material material) {
    return switching.cardBlocks.has(material);
}

const(SwitchingCard)* cardOf(ref const Switching switching, Material material) {
    return &switching.cards.ptr[switching.cardOfMaterial.ptr[material.id].value];
}

void addCard(ref ContentGraph graph, uint node, ref Switching switching) {
    SwitchingCard made;
    made.title = graph.textAt(ContentRef(node, Holder.node), "title");
    made.dark = targetedBy(graph, node, "dark");
    made.lit = targetedBy(graph, node, "lit");
    foreach (edge; graph.edgesFrom(node)) {
        if (graph.isEdgeKind(edge, STEP_EDGE)) {
            uint step = graph.edges.ptr[edge].to;
            if (made.count == MOST_STEPS) {
                char[LINE_CAPACITY] buffer;
                const(char)[] name = graph.nameOf(node);
                graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "Card '%.*s' has more than %u steps.", cast(int) name.length, name.ptr, MOST_STEPS));
            } else {
                made.steps[made.count] = CardStep(graph.textAt(ContentRef(step, Holder.node), "text"), targetedBy(graph, step, "wants"), targetedBy(graph, step, "plate"), targetedBy(graph, step, "holding"));
                made.count += 1;
            }
        }
    }
    switching.cards.append(made);
}

MaterialSet cycleOf(ref const Turning turning, Material material) {
    MaterialSet made;
    Material at = material;
    foreach (_; 0 .. MOST_TURNS_IN_A_CYCLE) {
        made = made.including(at);
        if (turning.isTurnable(at)) {
            at = turning.turnedInto.ptr[at.id];
        }
    }
    return made;
}

void buildSwitching(ref ContentGraph graph, ref const Turning turning, ref Switching made) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, CARD_KIND)) {
            addCard(graph, node, made);
        }
    }
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            if (graph.number(ContentRef(node, Holder.node), "plate") != 0) {
                made.plates = made.plates.including(graph.materialOfNode(node));
            }
            MaybeIndex!uint card = targetOf(graph, node, "card");
            if (card.exists) {
                made.cardOfMaterial.append(MaybeIndex!uint.of(graph.ordinalOf(card.value)));
                made.cardBlocks = made.cardBlocks.including(graph.materialOfNode(node));
            } else {
                made.cardOfMaterial.append(MaybeIndex!uint.init);
            }
        }
    }
    foreach (ref card; made.cards.slice()) {
        foreach (ref step; card.steps[0 .. card.count]) {
            made.cardDevices = made.cardDevices.joined(turning.cycleOf(step.wants));
            if (step.holding != Material.none) {
                made.cardDevices = made.cardDevices.including(step.holding);
            }
        }
    }
}

Material plateOn(ref const Game game, BlockSpot device) {
    Placement at = Placement(device.chunk, coordsOfBlock(game, device));
    Material plate = Material.none;
    foreach (direction; DIRECTIONS) {
        Maybe!Held beside = game.heldBeside(at, direction);
        if (beside.exists && game.tables.switching.plates.has(beside.value.material)) {
            plate = beside.value.material;
        }
    }
    return plate;
}

bool isNamedOn(ref const SwitchingCard card, Material plate) {
    uint index = 0;
    while (index < card.count && card.steps[index].plate != plate) {
        index += 1;
    }
    return index < card.count;
}

Maybe!NearBlock nearestPlated(ref const Game game, ref const BlockSearch devices, MaterialSet cycle, Material plate) {
    Maybe!NearBlock best;
    foreach (ref device; devices.found.slice()) {
        if (!best.exists && cycle.has(device.material) && plateOn(game, device.at) == plate) {
            best = Maybe!NearBlock.of(device);
        }
    }
    return best;
}

Maybe!NearBlock nearestUnnamed(ref const Game game, ref const SwitchingCard card, ref const BlockSearch devices, MaterialSet cycle) {
    Maybe!NearBlock best;
    foreach (ref device; devices.found.slice()) {
        if (!best.exists && cycle.has(device.material)) {
            Material plate = plateOn(game, device.at);
            if (plate != Material.none && !isNamedOn(card, plate)) {
                best = Maybe!NearBlock.of(device);
            }
        }
    }
    return best;
}

Maybe!NearBlock deviceFor(ref const Game game, ref const SwitchingCard card, ref const BlockSearch devices, CardStep step) {
    MaterialSet cycle = game.tables.turning.cycleOf(step.wants);
    Maybe!NearBlock named = nearestPlated(game, devices, cycle, step.plate);
    if (named.exists || step.plate == Material.none) {
        return named;
    } else {
        return nearestUnnamed(game, card, devices, cycle);
    }
}

MaybeIndex!uint stateOf(ref const Game game, BlockSpot card) {
    uint index = 0;
    while (index < game.cardStates.length && !(game.cardStates.ptr[index].chunk == card.chunk && game.cardStates.ptr[index].cell == card.cell)) {
        index += 1;
    }
    if (index < game.cardStates.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

uint ensureState(ref Game game, BlockSpot card) {
    MaybeIndex!uint found = stateOf(game, card);
    if (found.exists) {
        return found.value;
    } else {
        game.cardStates.append(CardState(card.chunk, card.cell));
        return cast(uint) game.cardStates.length - 1;
    }
}

uint stepsDone(ref const Game game, BlockSpot card) {
    MaybeIndex!uint found = stateOf(game, card);
    if (found.exists) {
        return game.cardStates.ptr[found.value].done;
    } else {
        return 0;
    }
}

bool isShown(ref const BlockSearch devices, Material material) {
    size_t index = 0;
    while (index < devices.found.length && devices.found.ptr[index].material != material) {
        index += 1;
    }
    return index < devices.found.length;
}

bool isStepDone(ref const Game game, ref const SwitchingCard card, ref const BlockSearch devices, uint index) {
    Material holding = card.steps[index].holding;
    if (holding != Material.none && !isShown(devices, holding)) {
        return false;
    } else {
        Maybe!NearBlock device = deviceFor(game, card, devices, card.steps[index]);
        return device.exists && device.value.material == card.steps[index].wants;
    }
}

void restorePower(ref Game game, BlockSpot at, ref const SwitchingCard card) {
    MaterialSet dark;
    BlockSearch lamps = searchAround(game, at, CARD_STEPS, dark.including(card.dark));
    foreach (ref lamp; lamps.found.slice()) {
        game.world.setVoxel(lamp.at.chunk, coordsOfBlock(game, lamp.at), card.lit);
    }
    lamps.release();
}

void followCard(ref Game game, BlockSpot at, Material held) {
    const(SwitchingCard)* card = game.tables.switching.cardOf(held);
    uint done = stepsDone(game, at);
    uint reached = done;
    BlockSearch devices = searchAround(game, at, CARD_STEPS, game.tables.switching.cardDevices);
    while (reached < card.count && isStepDone(game, *card, devices, reached)) {
        reached += 1;
    }
    devices.release();
    if (reached > done) {
        uint state = ensureState(game, at);
        game.cardStates.ptr[state].done = reached;
        if (reached == card.count) {
            restorePower(game, at, *card);
        }
    }
}

void followCards(ref Game game, BlockSpot turned) {
    BlockSearch cards = searchAround(game, turned, CARD_STEPS, game.tables.switching.cardBlocks);
    foreach (ref card; cards.found.slice()) {
        followCard(game, card.at, card.material);
    }
    cards.release();
}

void writeCardNote(ref Game game, uint index) {
    uint state = ensureState(game, BlockSpot(game.machine, game.machineCell));
    game.startNaming(NameOwner.cardNote, state, game.cardStates.ptr[state].note);
}

void buildCard(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    Maybe!Material held = game.materialAt(game.machine, game.machineCell);
    if (!held.exists || !game.tables.switching.isCard(held.value)) {
        titled(hud, area, "This card is no longer there", CLOSE_LABEL, closing);
    } else {
        const(SwitchingCard)* card = game.tables.switching.cardOf(held.value);
        Box content = titled(hud, area, card.title, CLOSE_LABEL, closing);
        Panel panel = hud.scrollPanel(content, Column.first);
        BlockSpot at = BlockSpot(game.machine, game.machineCell);
        uint done = stepsDone(game, at);
        hud.row(panel, "Do these steps in order.", WHITE);
        foreach (index; 0 .. card.count) {
            char[LINE_CAPACITY] buffer;
            uint color = DIM;
            string mark = " ";
            if (index < done) {
                color = CYAN;
                mark = "x";
            } else if (index == done) {
                color = WHITE;
            }
            hud.row(panel, printed(buffer[], "[%.*s] %u. %.*s", cast(int) mark.length, mark.ptr, index + 1, cast(int) card.steps[index].text.length, card.steps[index].text.ptr), color);
        }
        if (done == card.count) {
            hud.row(panel, "This section has power now.", CYAN);
        }
        MaybeIndex!uint state = stateOf(game, at);
        if (state.exists && isNaming(game, NameOwner.cardNote, state.value)) {
            char[LINE_CAPACITY] typing;
            hud.row(panel, typedName(game, typing[]), WHITE);
        } else if (state.exists && game.cardStates.ptr[state.value].note.length > 0) {
            char[LINE_CAPACITY] buffer;
            const(char)[] note = game.cardStates.ptr[state.value].note.slice();
            hud.row(panel, printed(buffer[], "Note: %.*s", cast(int) note.length, note.ptr), WHITE);
        }
        buttonRow(hud, panel, "Write a note on the card", Maybe!UiAction.of(actOn(&writeCardNote, 0)));
        hud.closeScroll(panel, content, Column.first);
    }
}

void writeSwitching(ref const Game game, ref Writer writer) {
    uint count = cast(uint) game.cardStates.length;
    writer.put(count);
    writer.putAll(game.cardStates.slice());
    uint sprung = cast(uint) game.sprung.length;
    writer.put(sprung);
    writer.putAll(game.sprung.slice());
}

void readSwitching(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count) && count <= MOST_CARD_STATES;
    uint taken = 0;
    while (whole && taken < count) {
        CardState state;
        whole = reader.take(state);
        if (whole) {
            game.cardStates.append(state);
        }
        taken += 1;
    }
    uint sprung;
    whole = whole && reader.take(sprung) && sprung <= MOST_CARD_STATES;
    taken = 0;
    while (whole && taken < sprung) {
        BlockSpot spot;
        whole = reader.take(spot);
        if (whole) {
            game.sprung.append(spot);
        }
        taken += 1;
    }
}

immutable Section SWITCHING = Section(SWITCHING_SECTION, &writeSwitching, &readSwitching);
