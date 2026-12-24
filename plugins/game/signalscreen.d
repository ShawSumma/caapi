module plugins.game.signalscreen;

import base.maybe : Maybe;
import base.stdio : printed;
import common.material : MaterialSet, has, including, joined, without;
import contract.material : Material;
import plugins.game.around : BlockSpot;
import plugins.game.game : Game;
import plugins.game.hud : Box, CYAN, Column, DIM, Hud, LINE_CAPACITY, Panel, RED, WHITE;
import plugins.game.input : CLOSE_LABEL, NAMING_KEYS;
import plugins.game.names : NAME_CAPACITY, materialName;
import plugins.game.naming : Label, NameOwner;
import plugins.game.signallang : LineState, Readings, faultText, resultOf, signalName;
import plugins.game.signals : DIGIT_LINE, MOST_DIGITS, PROGRAM_LINES, Playing, Reads, SignalBlock, SignalPart, TAKES_LINE, isNamedOnly, isNetworkRead, keepLine, keepSignalBlock, readingsFor;
import plugins.game.ui : UiAction, UiKind;
import plugins.game.widgets : actOn, buttonRow, choiceRows, heading, isNaming, titled;

immutable string[Reads.max + 1] READS_TITLES = [
    Reads.nothing: "Nothing",
    Reads.contents: "Items inside",
    Reads.passing: "Items passing through",
];

immutable string[Playing.max + 1] PLAYING_TITLES = [
    Playing.loops: "Always",
    Playing.starts: "Start on a signal",
    Playing.runs: "Only during a signal",
];

immutable string[MOST_DIGITS + 1] DIGIT_TITLES = ["Ones", "Tens", "Hundreds", "Thousands", "10 thousands", "100 thousands", "Millions", "10 millions", "100 millions", "Billions"];
immutable string[PROGRAM_LINES] RULE_TITLES = ["Rule 1", "Rule 2", "Rule 3", "Rule 4", "Rule 5", "Rule 6"];

void setLine(ref Game game, uint line) {
    const(uint)* found = game.signals.blockAt.find(BlockSpot(game.machine, game.machineCell));
    if (found !is null) {
        game.startNaming(NameOwner.program, line, game.signals.blocks.ptr[*found].text[line]);
    }
}

string askFor(SignalPart part, uint line) {
    if (part == SignalPart.logic) {
        return RULE_TITLES[line];
    } else if (part == SignalPart.container && line == TAKES_LINE) {
        return "Take items while";
    } else if (part == SignalPart.container) {
        return "Give items while";
    } else if (part == SignalPart.display) {
        return "Show";
    } else if (isNamedOnly(part, line)) {
        return "Only this item";
    } else {
        return "Works while";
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
        case SignalPart.display:
            return 1;
        case SignalPart.conveyor:
        case SignalPart.container:
        case SignalPart.pipe:
            return 2;
    }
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

const(char)[] digitTitle(ref const Game game, uint index, char[] buffer) {
    return DIGIT_TITLES[index];
}

bool isDigitChosen(ref const Game game, uint index) {
    const(SignalBlock)* block = blockShown(game);
    if (block is null) {
        return false;
    } else if (block.lines[DIGIT_LINE].state == LineState.empty) {
        return index == 0;
    } else {
        Readings none;
        return block.lines[DIGIT_LINE].state == LineState.works && resultOf(block.lines[DIGIT_LINE], none) == index;
    }
}

void chooseDigit(ref Game game, uint index) {
    Label chosen;
    chosen.append(cast(char)('0' + index));
    keepLine(game, DIGIT_LINE, chosen);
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
        titled(hud, area, "This block is no longer there", CLOSE_LABEL, closing);
    } else {
        char[NAME_CAPACITY] named;
        const(SignalBlock)* block = &game.signals.blocks.ptr[*found];
        Box content = titled(hud, area, game.materialName(held.value, named[]), CLOSE_LABEL, closing);
        Panel panel = hud.scrollPanel(content, Column.first);
        Readings known;
        readingsFor(game, *block, known);
        heading(hud, panel, "Signals here");
        foreach (reading; known.items.slice()) {
            char[NAME_CAPACITY] storage;
            char[LINE_CAPACITY] buffer;
            const(char)[] name = signalName(game, reading.signal, storage[]);
            hud.row(panel, printed(buffer[], "%.*s = %d", cast(int) name.length, name.ptr, reading.value), CYAN);
        }
        if (known.items.length == 0) {
            hud.row(panel, "No signal", DIM);
        }
        known.release();
        if (block.part == SignalPart.spool) {
            choiceRows(hud, game, panel, "Loop",Playing.max + 1, &playingTitle, &isPlayingChosen, &choosePlaying);
        }
        if (readsOf(block.part) > 0) {
            choiceRows(hud, game, panel, "Reports", readsOf(block.part), &readsTitle, &isReadsChosen, &chooseReads);
        }
        uint wires = cast(uint) game.tables.signals.wires.length;
        if (isNetworkRead(block.part)) {
            choiceRows(hud, game, panel, "Input wires", wires, &wireTitle, &isHeard, &turnHeard);
        }
        if (isSender(block.part)) {
            choiceRows(hud, game, panel, "Output wires", wires, &wireTitle, &isSent, &turnSent);
        }
        if (block.part == SignalPart.display) {
            choiceRows(hud, game, panel, "Digit", MOST_DIGITS + 1, &digitTitle, &isDigitChosen, &chooseDigit);
        }
        if (linesOf(block.part) > 0) {
            heading(hud, panel, "Rules");
        }
        foreach (line; 0 .. linesOf(block.part)) {
            lineRow(hud, game, panel, *block, line);
        }
        hintRows(hud, panel, block.part);
        hud.closeScroll(panel, content, Column.first);
    }
}

void lineRow(ref Hud hud, ref const Game game, ref Panel panel, ref const SignalBlock block, uint line) {
    char[LINE_CAPACITY] buffer;
    string ask = askFor(block.part, line);
    if (isNaming(game, NameOwner.program, line)) {
        const(char)[] typed = game.naming.value.text.slice();
        hud.row(panel, printed(buffer[], "%.*s: %.*s_  %s", cast(int) ask.length, ask.ptr, cast(int) typed.length, typed.ptr, NAMING_KEYS.ptr), WHITE);
    } else {
        const(char)[] text = block.text[line].slice();
        buttonRow(hud, panel, printed(buffer[], "%.*s: %.*s", cast(int) ask.length, ask.ptr, cast(int) text.length, text.ptr), Maybe!UiAction.of(actOn(&setLine, line)));
        if (block.lines[line].state == LineState.wrong) {
            hud.row(panel, faultText(block.lines[line], text, buffer[]), RED);
        }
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
            hud.row(panel, "Click a rule and type, such as c = a + 2 or d = iron ore > 20.", DIM);
            hud.row(panel, "You can use + - * / % > >= < <= = != and or not, and parentheses.", DIM);
            hud.row(panel, "Values are signals a to z, item names and numbers.", DIM);
            hud.row(panel, "It reads signals from the input wires and sends its results to the output wires.", DIM);
            hud.row(panel, "Results keep their last value, so c = c + 1 counts up 60 times a second.", DIM);
            break;
        case SignalPart.reactor:
        case SignalPart.spool:
            hud.row(panel, "Example: iron ore > 20", DIM);
            hud.row(panel, "Leave it empty to react to any signal above 0.", DIM);
            break;
        case SignalPart.display:
            hud.row(panel, "What to show, such as a + 2. Leave it empty to show the first signal.", DIM);
            break;
        case SignalPart.container:
            hud.row(panel, "Inlets and outlets work only while these are true. Leave them empty for always.", DIM);
            break;
        case SignalPart.pipe:
            hud.row(panel, "Items move only while this is true. Leave it empty to always move items.", DIM);
            hud.row(panel, "Only this item gets in, such as iron ore. Leave it empty for any item.", DIM);
            break;
        case SignalPart.conveyor:
            hud.row(panel, "It works only while this is true. With no signal block next to it, it always works.", DIM);
            hud.row(panel, "Only this item is moved, such as iron ore. Leave it empty for any item.", DIM);
            break;
        case SignalPart.works:
            hud.row(panel, "Example: a > 0. Leave it empty to work on any signal above 0.", DIM);
            hud.row(panel, "With no signal block next to the station, it always works.", DIM);
            break;
    }
}
