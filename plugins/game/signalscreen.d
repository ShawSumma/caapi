module plugins.game.signalscreen;

import base.maybe : Maybe;
import base.stdio : printed;
import common.material : MaterialSet, has, including, joined, without;
import contract.material : Material;
import plugins.game.around : BlockSpot;
import plugins.game.game : Game;
import plugins.game.hud : Box, CYAN, Column, DIM, Hud, LINE_CAPACITY, Panel, WHITE;
import plugins.game.names : NAME_CAPACITY, materialName;
import plugins.game.naming : NameOwner;
import plugins.game.signallang : LineState, Readings, signalName;
import plugins.game.signals : PROGRAM_LINES, Playing, Reads, SignalBlock, SignalPart, TAKES_LINE, isNetworkRead, keepSignalBlock, readingsFor;
import plugins.game.ui : UiAction, UiKind;
import plugins.game.widgets : actOn, buttonRow, choiceRows, isNaming, titled;

immutable string[Reads.max + 1] READS_TITLES = [
    Reads.nothing: "nothing",
    Reads.contents: "what it holds",
    Reads.passing: "each item as it passes",
];

immutable string[Playing.max + 1] PLAYING_TITLES = [
    Playing.loops: "always loops",
    Playing.starts: "signal starts a loop",
    Playing.runs: "only while signaled",
];

void setLine(ref Game game, uint line) {
    const(uint)* found = game.signals.blockAt.find(BlockSpot(game.machine, game.machineCell));
    if (found !is null) {
        game.startNaming(NameOwner.program, line, game.signals.blocks.ptr[*found].text[line]);
    }
}

string askFor(SignalPart part, uint line) {
    if (part == SignalPart.logic) {
        return "line";
    } else if (part == SignalPart.container && line == TAKES_LINE) {
        return "takes items when";
    } else if (part == SignalPart.container) {
        return "gives items when";
    } else if (part == SignalPart.display && line == 0) {
        return "show";
    } else if (part == SignalPart.display) {
        return "digit";
    } else if (line == 0) {
        return "when";
    } else {
        return "only";
    }
}

uint linesOf(SignalPart part) {
    final switch (part) {
        case SignalPart.none:
        case SignalPart.conductor:
        case SignalPart.lever:
        case SignalPart.tally:
            return 0;
        case SignalPart.logic:
            return PROGRAM_LINES;
        case SignalPart.reactor:
        case SignalPart.spool:
        case SignalPart.works:
            return 1;
        case SignalPart.conveyor:
        case SignalPart.display:
        case SignalPart.container:
        case SignalPart.pipe:
            return 2;
    }
}

bool isNamedOnly(SignalPart part, uint line) {
    return (part == SignalPart.conveyor || part == SignalPart.pipe) && line == 1;
}

uint readsOf(SignalPart part) {
    if (part == SignalPart.container) {
        return Reads.contents + 1;
    } else if (part == SignalPart.pipe || part == SignalPart.conveyor) {
        return Reads.max + 1;
    } else {
        return 0;
    }
}

bool isSender(SignalPart part) {
    return readsOf(part) > 0 || part == SignalPart.logic || part == SignalPart.tally;
}

SignalBlock* shownBlock(ref Game game) {
    uint* found = game.signals.blockAt.find(BlockSpot(game.machine, game.machineCell));
    if (found is null) {
        return null;
    } else {
        return &game.signals.blocks.ptr[*found];
    }
}

const(SignalBlock)* blockShown(ref const Game game) {
    const(uint)* found = game.signals.blockAt.find(BlockSpot(game.machine, game.machineCell));
    if (found is null) {
        return null;
    } else {
        return &game.signals.blocks.ptr[*found];
    }
}

const(char)[] readsTitle(ref const Game game, uint index, char[] buffer) {
    return READS_TITLES[index];
}

bool isReadsChosen(ref const Game game, uint index) {
    const(SignalBlock)* block = blockShown(game);
    return block !is null && block.reads == index;
}

void chooseReads(ref Game game, uint index) {
    SignalBlock* block = shownBlock(game);
    if (block !is null) {
        block.reads = cast(Reads) index;
    }
}

const(char)[] wireTitle(ref const Game game, uint index, char[] buffer) {
    return game.materialName(game.tables.signals.wires.ptr[index], buffer);
}

bool isHeard(ref const Game game, uint index) {
    const(SignalBlock)* block = blockShown(game);
    return block !is null && !block.unheard.has(game.tables.signals.wires.ptr[index]);
}

bool isSent(ref const Game game, uint index) {
    const(SignalBlock)* block = blockShown(game);
    return block !is null && !block.unsent.has(game.tables.signals.wires.ptr[index]);
}

void turnIn(ref MaterialSet set, Material material) {
    MaterialSet alone = MaterialSet.init.including(material);
    if (set.has(material)) {
        set = set.without(alone);
    } else {
        set = set.joined(alone);
    }
}

void turnHeard(ref Game game, uint index) {
    SignalBlock* block = shownBlock(game);
    if (block !is null) {
        turnIn(block.unheard, game.tables.signals.wires.ptr[index]);
    }
}

void turnSent(ref Game game, uint index) {
    SignalBlock* block = shownBlock(game);
    if (block !is null) {
        turnIn(block.unsent, game.tables.signals.wires.ptr[index]);
    }
}

const(char)[] playingTitle(ref const Game game, uint index, char[] buffer) {
    return PLAYING_TITLES[index];
}

bool isPlayingChosen(ref const Game game, uint index) {
    const(uint)* found = game.signals.blockAt.find(BlockSpot(game.machine, game.machineCell));
    return found !is null && game.signals.blocks.ptr[*found].playing == index;
}

void choosePlaying(ref Game game, uint index) {
    const(uint)* found = game.signals.blockAt.find(BlockSpot(game.machine, game.machineCell));
    if (found !is null) {
        game.signals.blocks.ptr[*found].playing = cast(Playing) index;
    }
}

void openSignals(ref Game game) {
    Maybe!Material shown = game.materialAt(game.machine, game.machineCell);
    if (shown.exists) {
        keepSignalBlock(game, BlockSpot(game.machine, game.machineCell), shown.value);
    }
    game.openAdded(&buildSignalScreen);
}

void buildSignalScreen(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    Maybe!Material held = game.materialAt(game.machine, game.machineCell);
    const(uint)* found = game.signals.blockAt.find(BlockSpot(game.machine, game.machineCell));
    if (!held.exists || found is null) {
        titled(hud, area, "that block is gone", "close", closing);
    } else {
        char[NAME_CAPACITY] named;
        const(SignalBlock)* block = &game.signals.blocks.ptr[*found];
        Box content = titled(hud, area, game.materialName(held.value, named[]), "close", closing);
        Panel panel = hud.scrollPanel(content, Column.first);
        Readings known;
        readingsFor(game, *block, known);
        foreach (reading; known.items.slice()) {
            char[NAME_CAPACITY] storage;
            char[LINE_CAPACITY] buffer;
            const(char)[] name = signalName(game, reading.signal, storage[]);
            hud.row(panel, printed(buffer[], "%.*s: %d", cast(int) name.length, name.ptr, reading.value), CYAN);
        }
        if (known.items.length == 0) {
            hud.row(panel, "no signal reaches it", DIM);
        }
        known.release();
        if (block.part == SignalPart.spool) {
            choiceRows(hud, game, panel, "plays", Playing.max + 1, &playingTitle, &isPlayingChosen, &choosePlaying);
        }
        if (readsOf(block.part) > 0) {
            choiceRows(hud, game, panel, "reads", readsOf(block.part), &readsTitle, &isReadsChosen, &chooseReads);
        }
        uint wires = cast(uint) game.tables.signals.wires.length;
        if (isNetworkRead(block.part)) {
            choiceRows(hud, game, panel, "hears", wires, &wireTitle, &isHeard, &turnHeard);
        }
        if (isSender(block.part)) {
            choiceRows(hud, game, panel, "sends", wires, &wireTitle, &isSent, &turnSent);
        }
        foreach (line; 0 .. linesOf(block.part)) {
            char[LINE_CAPACITY] buffer;
            string ask = askFor(block.part, line);
            if (isNaming(game, NameOwner.program, line)) {
                const(char)[] typed = game.naming.value.text.slice();
                hud.row(panel, printed(buffer[], "%.*s: %.*s_  (enter keeps it, escape cancels)", cast(int) ask.length, ask.ptr, cast(int) typed.length, typed.ptr), WHITE);
            } else {
                const(char)[] text = block.text[line].slice();
                string wrong = "";
                if (text.length > 0 && block.lines[line].state == LineState.wrong && !isNamedOnly(block.part, line)) {
                    wrong = " (not understood)";
                }
                buttonRow(hud, panel, printed(buffer[], "%.*s: %.*s%.*s", cast(int) ask.length, ask.ptr, cast(int) text.length, text.ptr, cast(int) wrong.length, wrong.ptr), Maybe!UiAction.of(actOn(&setLine, line)));
            }
        }
        hintRows(hud, panel, block.part);
        hud.closeScroll(panel, content, Column.first);
    }
}

void hintRows(ref Hud hud, ref Panel panel, SignalPart part) {
    final switch (part) {
        case SignalPart.none:
        case SignalPart.lever:
        case SignalPart.conductor:
        case SignalPart.tally:
            break;
        case SignalPart.logic:
            hud.row(panel, "click a line, type, enter keeps it: c = a + 2, d = iron-ore > 20", DIM);
            hud.row(panel, "ops: + - * / rest > < equals and or. A name is a-z or an item", DIM);
            hud.row(panel, "reads the wires of the colors it hears, writes on those it sends", DIM);
            hud.row(panel, "a name it makes keeps its last value, so c = c + 1 counts", DIM);
            break;
        case SignalPart.reactor:
        case SignalPart.spool:
            hud.row(panel, "a condition reads: iron-ore above 20", DIM);
            hud.row(panel, "left empty, any signal above nothing holds", DIM);
            break;
        case SignalPart.display:
            hud.row(panel, "show: a signal or a sum, as iron-ore plus a. Left empty, the first signal there is", DIM);
            hud.row(panel, "digit: 0 for ones, 1 for tens, 2 for hundreds", DIM);
            break;
        case SignalPart.container:
            hud.row(panel, "inlets and outlets obey these. Left empty, always", DIM);
            break;
        case SignalPart.pipe:
            hud.row(panel, "when: it holds what it carries while this does not hold. Left empty, it always carries", DIM);
            hud.row(panel, "only: the item it lets in, as iron-ore. Left empty, any", DIM);
            break;
        case SignalPart.conveyor:
            hud.row(panel, "when: a condition. With no signal block beside it, it always works", DIM);
            hud.row(panel, "only: the item it moves, as iron-ore. Left empty, any", DIM);
            break;
        case SignalPart.works:
            hud.row(panel, "when: its clockwork works while this holds, as a > 0. Left empty, any signal above nothing holds", DIM);
            hud.row(panel, "with no wire, lever or tally touching the station, it always works", DIM);
            break;
    }
}
