module plugins.game.signalscreen;

import base.maybe : Maybe;
import base.numbers : lowerOf;
import base.stdio : printed;
import common.material : MaterialSet, has, including, joined, without;
import contract.material : Material;
import plugins.crafting.items : itemOf;
import plugins.game.around : BlockSpot;
import plugins.game.game : Game;
import plugins.game.hud : Box, CYAN, Column, DIM, GOLD, HOVERED, Hud, LINE_CAPACITY, Lettering, PANEL, Panel, RAISED, RED, WHITE;
import plugins.game.input : CLOSE_LABEL;
import plugins.game.names : NAME_CAPACITY, materialName;
import plugins.game.naming : LABEL_CAPACITY, Label, NameOwner;
import plugins.game.signallang : LETTERS, Line, LineState, Readings, Signal, faultText, resultOf, signalName;
import plugins.game.signals : DIGIT_LINE, MOST_DIGITS, PROGRAM_LINES, Playing, Reads, RulePart, SignalBlock, SignalPart, TAKES_LINE, Touching, adoptCircuit, allows, conducts, fieldIn, fieldOf, holds, isNamedOnly, isNetworkRead, keepLine, keepSignalBlock, networksOn, readLines, readingsFor;
import plugins.game.ui : UiAction, UiKind;
import plugins.game.widgets : Choice, ChoiceMark, RowButton, actOn, buttonRow, choiceGrid, choiceRows, heading, isNaming, labelledButtons, titled;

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

struct Word {
    string text;
    string title;
}

immutable Word[15] WORDS = [
    Word(">", "> more than"),
    Word("<", "< less than"),
    Word("=", "= equal to"),
    Word("!=", "!= not equal"),
    Word(">=", ">= at least"),
    Word("<=", "<= at most"),
    Word("+", "+ plus"),
    Word("-", "- minus"),
    Word("*", "* times"),
    Word("/", "/ divided by"),
    Word("and", "and"),
    Word("or", "or"),
    Word("not", "not"),
    Word("(", "("),
    Word(")", ")"),
];

enum uint WIRE_NAME_COLUMNS = 12;
enum uint SWITCH_COLUMNS = 9;
enum uint RULE_LABEL_COLUMNS = 6;
enum uint ASK_COLUMNS = 18;
enum uint SENT_COLUMNS = 16;
enum uint REMOVE_COLUMNS = 8;
enum float UNCONNECTED_STRENGTH = 0.35f;
enum string NOT_CONNECTED = "Not connected";
enum string FIRST_WORTH = "1";

enum Switch : ubyte {
    on,
    off,
    unconnected,
}

string askFor(SignalPart part, uint line) {
    if (part == SignalPart.container && line == TAKES_LINE) {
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

string unwrittenOf(SignalPart part, uint field) {
    if (part == SignalPart.logic) {
        final switch (cast(RulePart)(field % (RulePart.max + 1))) {
            case RulePart.sent:
                return "Choose";
            case RulePart.worth:
                return "Choose a value";
            case RulePart.when:
                return "Always";
        }
    } else if (isNamedOnly(part, field / (RulePart.max + 1))) {
        return "Any item";
    } else if (part == SignalPart.display) {
        return "The first signal";
    } else if (part == SignalPart.container || part == SignalPart.pipe || part == SignalPart.conveyor) {
        return "Always";
    } else {
        return "Any signal is above 0";
    }
}

uint linesOf(SignalPart part) {
    final switch (part) {
        case SignalPart.none:
        case SignalPart.conductor:
        case SignalPart.lever:
        case SignalPart.tally:
        case SignalPart.logic:
            return 0;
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

inout(SignalBlock)* shownBlock(ref inout Game game) {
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
    const(SignalBlock)* block = shownBlock(game);
    return block !is null && block.reads == index;
}

void chooseReads(ref Game game, uint index) {
    SignalBlock* block = shownBlock(game);
    if (block !is null) {
        block.reads = cast(Reads) index;
    }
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
    const(SignalBlock)* block = shownBlock(game);
    return block !is null && block.playing == index;
}

void choosePlaying(ref Game game, uint index) {
    SignalBlock* block = shownBlock(game);
    if (block !is null) {
        block.playing = cast(Playing) index;
    }
}

const(char)[] digitTitle(ref const Game game, uint index, char[] buffer) {
    return DIGIT_TITLES[index];
}

bool isDigitChosen(ref const Game game, uint index) {
    const(SignalBlock)* block = shownBlock(game);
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

bool isWritten(ref const SignalBlock block, uint line) {
    return block.sent[line].length > 0 || block.text[line].length > 0 || block.when[line].length > 0;
}

uint firstUnwritten(ref const SignalBlock block) {
    uint line = 0;
    while (line < PROGRAM_LINES && isWritten(block, line)) {
        line += 1;
    }
    return line;
}

bool isSentBy(ref const SignalBlock block, Signal signal) {
    uint line = 0;
    while (line < PROGRAM_LINES && !(block.lines[line].state != LineState.empty && block.lines[line].target == signal)) {
        line += 1;
    }
    return line < PROGRAM_LINES;
}

uint unusedLetter(ref const SignalBlock block, ref const Readings known) {
    uint letter = 0;
    while (letter + 1 < LETTERS && (known.has(Signal(letter + 1)) || isSentBy(block, Signal(letter + 1)))) {
        letter += 1;
    }
    return letter;
}

void addRule(ref Game game, uint) {
    SignalBlock* block = shownBlock(game);
    if (block !is null && firstUnwritten(*block) < PROGRAM_LINES) {
        uint line = firstUnwritten(*block);
        Readings known;
        readingsFor(game, *block, known);
        block.sent[line].append(cast(char)('a' + unusedLetter(*block, known)));
        block.text[line] = Label.of(FIRST_WORTH);
        known.release();
        readLines(game, *block);
    }
}

void removeRule(ref Game game, uint line) {
    SignalBlock* block = shownBlock(game);
    if (block !is null) {
        block.sent[line] = Label.init;
        block.text[line] = Label.init;
        block.when[line] = Label.init;
        readLines(game, *block);
    }
}

bool isWriting(ref const Game game) {
    return game.naming.exists && game.naming.value.owner == NameOwner.program;
}

void finishWriting(ref Game game, uint) {
    if (isWriting(game)) {
        game.finishNaming();
    }
}

void setField(ref Game game, uint field) {
    finishWriting(game, 0);
    SignalBlock* block = shownBlock(game);
    if (block !is null) {
        game.startNaming(NameOwner.program, field, fieldIn(*block, field));
    }
}

void writeWord(ref Game game, const(char)[] word) {
    if (isWriting(game)) {
        Label* text = &game.naming.value.text;
        if (text.length + word.length + 2 <= LABEL_CAPACITY) {
            if (text.length > 0 && text.text[text.length - 1] != ' ') {
                text.append(' ');
            }
            foreach (letter; word) {
                text.append(letter);
            }
            text.append(' ');
        }
    }
}

void writeSignal(ref Game game, uint code) {
    char[NAME_CAPACITY] named;
    writeWord(game, signalName(game, Signal(code), named[]));
}

void writeSign(ref Game game, uint index) {
    writeWord(game, WORDS[index].text);
}

void writeLetter(ref Game game, uint letter) {
    if (isWriting(game)) {
        game.naming.value.text = Label.init;
        game.naming.value.text.append(cast(char)('a' + letter));
        game.finishNaming();
    }
}

void eraseWord(ref Game game, uint) {
    if (isWriting(game)) {
        Label* text = &game.naming.value.text;
        while (text.length > 0 && text.text[text.length - 1] == ' ') {
            text.erase();
        }
        while (text.length > 0 && text.text[text.length - 1] != ' ') {
            text.erase();
        }
    }
}

void openSignals(ref Game game) {
    BlockSpot opened = BlockSpot(game.machine, game.machineCell);
    Maybe!Material shown = game.materialAt(opened.chunk, opened.cell);
    if (shown.exists) {
        keepSignalBlock(game, opened, shown.value);
        adoptCircuit(game, opened);
    }
    game.openAdded(&buildSignalScreen);
}

void buildSignalScreen(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    Maybe!Material held = game.materialAt(game.machine, game.machineCell);
    const(SignalBlock)* block = shownBlock(game);
    if (!held.exists || block is null) {
        titled(hud, area, "This block is no longer there", CLOSE_LABEL, closing);
    } else {
        char[NAME_CAPACITY] named;
        Box content = titled(hud, area, game.materialName(held.value, named[]), CLOSE_LABEL, closing);
        Panel panel = hud.scrollPanel(content, Column.first);
        if (block.part == SignalPart.logic) {
            ruleRows(hud, game, panel, *block);
        } else if (linesOf(block.part) > 0) {
            settingRows(hud, game, panel, *block);
        }
        if (block.part == SignalPart.spool) {
            choiceRows(hud, game, panel, "Loop", Playing.max + 1, &playingTitle, &isPlayingChosen, &choosePlaying);
        }
        if (block.part == SignalPart.display) {
            choiceRows(hud, game, panel, "Digit", MOST_DIGITS + 1, &digitTitle, &isDigitChosen, &chooseDigit);
        }
        if (readsOf(block.part) > 0) {
            choiceRows(hud, game, panel, "Reports", readsOf(block.part), &readsTitle, &isReadsChosen, &chooseReads);
        }
        if (isNetworkRead(block.part) || isSender(block.part)) {
            wireRows(hud, game, panel, *block);
        }
        if (!isNetworkRead(block.part)) {
            carriedRows(hud, game, panel, *block);
        }
        hud.closeScroll(panel, content, Column.first);
    }
}

void carriedRows(ref Hud hud, ref const Game game, ref Panel panel, ref const SignalBlock block) {
    Readings known;
    readingsFor(game, block, known);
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
}

const(char)[] signalList(ref const Game game, ref const Readings known, size_t room, char[] buffer) {
    size_t length = 0;
    foreach (reading; known.items.slice()) {
        char[NAME_CAPACITY] storage;
        char[LINE_CAPACITY] single;
        const(char)[] name = signalName(game, reading.signal, storage[]);
        const(char)[] shown = printed(single[], "%.*s = %d  ", cast(int) name.length, name.ptr, reading.value);
        if (length + shown.length <= lowerOf(room + 2, buffer.length)) {
            foreach (index, letter; shown) {
                buffer[length + index] = letter;
            }
            length += shown.length;
        }
    }
    return buffer[0 .. length];
}

void wireRows(ref Hud hud, ref const Game game, ref Panel panel, ref const SignalBlock block) {
    heading(hud, panel, "Wires");
    uint touching = 0;
    const(Material)[] wires = game.tables.signals.wires.slice();
    foreach (index, wire; wires) {
        if (networksOn(game, block, wire).count > 0) {
            wireRow(hud, game, panel, block, cast(uint) index);
            touching += 1;
        }
    }
    MaterialSet shown;
    foreach (join; block.joins) {
        if (game.signals.wired && join.exists) {
            const(SignalBlock)* beside = &game.signals.blocks.ptr[join.value];
            if (conducts(beside.part) && beside.part != SignalPart.conductor && !shown.has(beside.shown)) {
                besideRow(hud, game, panel, block, beside.shown);
                shown = shown.including(beside.shown);
            }
        }
    }
    if (touching == 0) {
        hud.row(panel, "Put a wire next to this block to connect it.", DIM);
    }
    foreach (index, wire; wires) {
        if (networksOn(game, block, wire).count == 0) {
            wireRow(hud, game, panel, block, cast(uint) index);
        }
    }
}

void readNetworks(ref const Game game, Touching networks, ref Readings known) {
    foreach (network; networks.slice()) {
        known.addAll(game.signals.networks.ptr[network]);
    }
}

void besideRow(ref Hud hud, ref const Game game, ref Panel panel, ref const SignalBlock block, Material beside) {
    if (panel.takes(1)) {
        carrierIn(hud, game, panel, beside, networksOn(game, block, beside), 0);
        panel.advance();
    }
}

void carrierIn(ref Hud hud, ref const Game game, ref const Panel panel, Material carrier, Touching networks, float taken) {
    char[NAME_CAPACITY] storage;
    char[LINE_CAPACITY] buffer;
    float side = panel.row - hud.scale;
    uint color = WHITE;
    float strength = 1;
    if (networks.count == 0) {
        color = DIM;
        strength = UNCONNECTED_STRENGTH;
    }
    hud.itemIcon(Box(panel.x, panel.y, side, side), itemOf(carrier), strength);
    float top = besideButton(hud, panel);
    hud.clippedOpening(panel.x + side + 2 * hud.padding(), top, hud.columns(WIRE_NAME_COLUMNS), game.materialName(carrier, storage[]), color);
    float after = side + 2 * hud.padding() + hud.columns(WIRE_NAME_COLUMNS);
    float room = panel.width - after - taken;
    if (room >= hud.columns(cast(uint) NOT_CONNECTED.length) && networks.count == 0) {
        hud.text(panel.x + after, top, NOT_CONNECTED, DIM);
    } else if (room >= hud.columns(cast(uint) NOT_CONNECTED.length)) {
        Readings known;
        readNetworks(game, networks, known);
        const(char)[] listed = signalList(game, known, hud.charactersIn(room), buffer[]);
        known.release();
        if (listed.length == 0) {
            listed = "No signal";
        }
        hud.text(panel.x + after, top, listed, CYAN);
    }
}

Switch switchOf(uint networks, bool turnedOff) {
    if (networks == 0) {
        return Switch.unconnected;
    } else if (turnedOff) {
        return Switch.off;
    } else {
        return Switch.on;
    }
}

void wireRow(ref Hud hud, ref const Game game, ref Panel panel, ref const SignalBlock block, uint index) {
    if (panel.takes(1)) {
        Material wire = game.tables.signals.wires.ptr[index];
        Touching networks = networksOn(game, block, wire);
        float wide = hud.columns(SWITCH_COLUMNS);
        float x = panel.x + panel.width;
        if (isSender(block.part)) {
            string label = "Sends";
            if (block.unsent.has(wire)) {
                label = "Silent";
            }
            x -= wide;
            switchButton(hud, Box(x, panel.y, wide, panel.row - hud.scale), label, actOn(&turnSent, index), switchOf(networks.count, block.unsent.has(wire)));
            x -= hud.padding();
        }
        if (isNetworkRead(block.part)) {
            string label = "Reads";
            if (block.unheard.has(wire)) {
                label = "Ignored";
            }
            x -= wide;
            switchButton(hud, Box(x, panel.y, wide, panel.row - hud.scale), label, actOn(&turnHeard, index), switchOf(networks.count, block.unheard.has(wire)));
            x -= hud.padding();
        }
        carrierIn(hud, game, panel, wire, networks, panel.x + panel.width - x);
        panel.advance();
    }
}

void switchButton(ref Hud hud, Box box, const(char)[] label, UiAction action, Switch state) {
    final switch (state) {
        case Switch.on:
            hud.button(box, label, Maybe!UiAction.of(action));
            hud.outline(box, 2 * hud.scale, GOLD);
            break;
        case Switch.off:
            hud.button(box, label, Maybe!UiAction.of(action));
            break;
        case Switch.unconnected:
            quietButton(hud, box, label, action);
            break;
    }
}

void quietButton(ref Hud hud, Box box, const(char)[] label, UiAction action) {
    uint fill = PANEL;
    if (hud.isUnderCursor(box)) {
        fill = RAISED;
    }
    hud.rect(box.x, box.y, box.w, box.h, fill);
    hud.outline(box, hud.scale, RAISED);
    hud.clippedOpening(box.x + hud.padding(), box.y + (box.h - hud.atlas.lineHeight) / 2, box.w - 2 * hud.padding(), label, DIM);
    hud.hotspot(box, action);
}

void fieldBox(ref Hud hud, ref const Game game, Box box, ref const SignalBlock block, uint field) {
    size_t room = hud.charactersIn(box.w - 2 * hud.padding());
    const(char)[] text = fieldIn(block, field).slice();
    if (isNaming(game, NameOwner.program, field)) {
        char[LINE_CAPACITY] buffer;
        const(char)[] typed = game.naming.value.text.slice();
        const(char)[] shown = printed(buffer[], "%.*s_", cast(int) typed.length, typed.ptr);
        hud.rect(box.x, box.y, box.w, box.h, HOVERED);
        hud.outline(box, hud.scale, GOLD);
        hud.text(box.x + hud.padding(), box.y + (box.h - hud.atlas.lineHeight) / 2, shown[shown.length - lowerOf(shown.length, room) .. $], WHITE);
    } else if (text.length == 0) {
        quietButton(hud, box, unwrittenOf(block.part, field), actOn(&setField, field));
    } else {
        hud.listButton(box, text[0 .. lowerOf(text.length, room)], Maybe!UiAction.of(actOn(&setField, field)), Lettering.exact);
    }
}

float besideButton(ref const Hud hud, ref const Panel panel) {
    return panel.y + (panel.row - hud.scale - hud.atlas.lineHeight) / 2;
}

void fieldRow(ref Hud hud, ref const Game game, ref Panel panel, ref const SignalBlock block, uint field, const(char)[] label, uint labelColumns) {
    if (panel.takes(1)) {
        float indent = hud.columns(labelColumns);
        hud.clippedOpening(panel.x, besideButton(hud, panel), indent, label, DIM);
        fieldBox(hud, game, Box(panel.x + indent, panel.y, panel.width - indent, panel.row - hud.scale), block, field);
        panel.advance();
    }
    wordRows(hud, game, panel, block, field);
}

void faultRow(ref Hud hud, ref Panel panel, ref const Line line, const(char)[] text) {
    if (line.state == LineState.wrong) {
        char[LINE_CAPACITY] buffer;
        hud.row(panel, faultText(line, text, buffer[]), RED);
    }
}

void wordRows(ref Hud hud, ref const Game game, ref Panel panel, ref const SignalBlock block, uint field) {
    if (isNaming(game, NameOwner.program, field)) {
        RowButton[2] buttons = [RowButton("Erase", actOn(&eraseWord, 0)), RowButton("Done", actOn(&finishWriting, 0))];
        labelledButtons(hud, panel, "Type, or click words", DIM, buttons[]);
        if (block.part == SignalPart.logic && field % (RulePart.max + 1) == RulePart.sent) {
            Choice letterAt(uint index, char[] buffer) {
                buffer[0] = cast(char)('a' + index);
                return Choice(buffer[0 .. 1], actOn(&writeLetter, index), ChoiceMark.plain, Lettering.exact);
            }
            choiceGrid(hud, panel, 0, "", LETTERS, &letterAt);
        } else {
            Readings known;
            readingsFor(game, block, known);
            foreach (ref line; block.lines) {
                if (block.part == SignalPart.logic && line.state == LineState.works) {
                    known.set(line.target, block.output.valueOf(line.target));
                }
            }
            Choice signalChoice(uint index, char[] buffer) {
                char[NAME_CAPACITY] storage;
                const(char)[] name = signalName(game, known.items.ptr[index].signal, storage[]);
                return Choice(printed(buffer, "%.*s (%d now)", cast(int) name.length, name.ptr, known.items.ptr[index].value), actOn(&writeSignal, known.items.ptr[index].signal.code), ChoiceMark.plain, Lettering.exact);
            }
            choiceGrid(hud, panel, 0, "", cast(uint) known.items.length, &signalChoice);
            if (!isNamedOnly(block.part, field / (RulePart.max + 1))) {
                Choice signAt(uint index, char[] buffer) {
                    return Choice(WORDS[index].title, actOn(&writeSign, index), ChoiceMark.plain, Lettering.exact);
                }
                choiceGrid(hud, panel, 0, "", cast(uint) WORDS.length, &signAt);
            }
            known.release();
        }
    }
}

void ruleRows(ref Hud hud, ref const Game game, ref Panel panel, ref const SignalBlock block) {
    heading(hud, panel, "Rules");
    uint written = 0;
    foreach (line; 0 .. PROGRAM_LINES) {
        if (isWritten(block, line)) {
            sentRow(hud, game, panel, block, line);
            fieldRow(hud, game, panel, block, fieldOf(line, RulePart.worth), "as", RULE_LABEL_COLUMNS);
            faultRow(hud, panel, block.lines[line], block.text[line].slice());
            fieldRow(hud, game, panel, block, fieldOf(line, RulePart.when), "when", RULE_LABEL_COLUMNS);
            faultRow(hud, panel, block.conditions[line], block.when[line].slice());
            written += 1;
        }
    }
    if (written == 0) {
        hud.row(panel, "A rule sends a signal to the wires while something is true.", DIM);
    }
    if (written < PROGRAM_LINES) {
        buttonRow(hud, panel, "+ Add a rule", Maybe!UiAction.of(actOn(&addRule, 0)));
    }
}

void sentRow(ref Hud hud, ref const Game game, ref Panel panel, ref const SignalBlock block, uint line) {
    if (panel.takes(1)) {
        float indent = hud.columns(RULE_LABEL_COLUMNS);
        float height = panel.row - hud.scale;
        float remove = hud.columns(REMOVE_COLUMNS);
        float wide = lowerOf(hud.columns(SENT_COLUMNS), panel.width - indent - remove - hud.padding());
        hud.rect(panel.x, panel.y - hud.scale, panel.width, hud.scale, HOVERED);
        hud.clippedOpening(panel.x, besideButton(hud, panel), indent, "send", DIM);
        fieldBox(hud, game, Box(panel.x + indent, panel.y, wide, height), block, fieldOf(line, RulePart.sent));
        hud.button(Box(panel.x + panel.width - remove, panel.y, remove, height), "Remove", Maybe!UiAction.of(actOn(&removeRule, line)));
        if (block.lines[line].state == LineState.works) {
            char[LINE_CAPACITY] buffer;
            const(char)[] now = printed(buffer[], "%d now", block.output.valueOf(block.lines[line].target));
            if (hud.textWidth(now) + 4 * hud.padding() < panel.width - indent - wide - remove) {
                hud.text(panel.x + indent + wide + 2 * hud.padding(), besideButton(hud, panel), now, CYAN);
            }
        }
        panel.advance();
    }
    wordRows(hud, game, panel, block, fieldOf(line, RulePart.sent));
}

void settingRows(ref Hud hud, ref const Game game, ref Panel panel, ref const SignalBlock block) {
    heading(hud, panel, "Settings");
    foreach (line; 0 .. linesOf(block.part)) {
        fieldRow(hud, game, panel, block, fieldOf(line, RulePart.worth), askFor(block.part, line), ASK_COLUMNS);
        faultRow(hud, panel, block.lines[line], block.text[line].slice());
    }
    if (block.part == SignalPart.reactor || block.part == SignalPart.spool) {
        nowRow(hud, panel, holds(game, block, 0));
    } else if (block.part == SignalPart.conveyor || block.part == SignalPart.pipe) {
        nowRow(hud, panel, allows(game, block.at, 0));
    } else if (block.part == SignalPart.works) {
        hud.row(panel, "With no signal block next to the station, it always works.", DIM);
    }
}

void nowRow(ref Hud hud, ref Panel panel, bool met) {
    if (met) {
        hud.row(panel, "This is true now.", CYAN);
    } else {
        hud.row(panel, "This is not true now.", DIM);
    }
}
