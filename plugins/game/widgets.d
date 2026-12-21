module plugins.game.widgets;

import core.stdc.math : floorf;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import base.stdio : printed;
import plugins.crafting.inventory : ALL_SLOTS, HOTBAR_SLOTS, Inventory, PACK_ROWS, SLOT_COUNT, Stack, Wears, wearsOf;
import plugins.crafting.items : Item;
import plugins.game.equipment : slotTitle;
import plugins.game.game : Game;
import plugins.game.guide : aboutOf;
import plugins.game.hud : BAR_SHARE, Box, CYAN, DIM, GOLD, Hud, LINE_CAPACITY, Panel, RAISED, RIM, SOLID, STRIP_CELLS, WHITE, faded, geneStrip, lineEnd, nextLineStart, stackName, strainColor;
import plugins.game.names : NAME_CAPACITY;
import plugins.game.naming : NameOwner;
import plugins.game.ui : Act, UiAction, UiKind;

enum string FOLDED_SIGN = "+";
enum string UNFOLDED_SIGN = "-";
enum uint WINDOW_COLUMNS = 80;
enum uint LABEL_COLUMNS = 10;
enum uint CHEAT_LABEL_COLUMNS = 7;
enum uint STRAIN_COLUMNS = 22;

alias NameAt = const(char)[] function(ref const Game game, uint index, char[] buffer);

bool isNaming(ref const Game game, NameOwner owner, uint id) {
    return game.naming.exists && game.naming.value.owner == owner && game.naming.value.id == id;
}

const(char)[] typedName(ref const Game game, char[] buffer) {
    return printed(buffer, "name: %.*s_  (Enter keeps it, Esc cancels)", cast(int) game.naming.value.text.length, game.naming.value.text.text.ptr);
}

struct RowButton {
    const(char)[] label;
    UiAction action;
}

void labelledButtons(ref Hud hud, ref Panel panel, const(char)[] label, uint color, const(RowButton)[] buttons) {
    float pad = hud.padding();
    size_t longest = 0;
    foreach (ref button; buttons) {
        longest = higherOf(longest, button.label.length);
    }
    float each = hud.columns(cast(uint) longest + 2);
    float all = buttons.length * (each + pad) - pad;
    if (hud.textWidth(label) + pad + all > panel.width) {
        hud.row(panel, label, color);
        label = "";
    }
    if (panel.takes(1)) {
        if (label.length > 0) {
            hud.clippedText(panel.x, panel.y, panel.width - all - pad, label, color);
        }
        float width = lowerOf(each, (panel.width - pad * (buttons.length - 1)) / buttons.length);
        float x = panel.x + panel.width - buttons.length * (width + pad) + pad;
        foreach (ref button; buttons) {
            hud.button(Box(x, panel.y, width, panel.row - hud.scale), button.label, Maybe!UiAction.of(button.action));
            x += width + pad;
        }
        panel.advance();
    }
}

UiAction actOn(Act act, uint index) {
    UiAction made = {kind: UiKind.act, index: index, act: act};
    return made;
}

struct Choice {
    const(char)[] label;
    UiAction action;
    ChoiceMark mark;
}

enum ChoiceMark : ubyte {
    plain,
    chosen,
}

alias ChoiceAt = Choice delegate(uint index, char[] buffer);

void choiceGrid(ref Hud hud, ref Panel panel, float indent, const(char)[] label, uint count, scope ChoiceAt choiceAt) {
    char[LINE_CAPACITY] buffer;
    float pad = hud.padding();
    size_t longest = 0;
    foreach (index; 0 .. count) {
        longest = higherOf(longest, choiceAt(index, buffer[]).label.length);
    }
    float room = panel.width - indent;
    uint across = higherOf(cast(uint) floorf((room + pad) / (hud.columns(cast(uint) longest + 2) + pad)), 1u);
    float width = (room - (across - 1) * pad) / across;
    uint first = 0;
    while (first < count) {
        if (panel.takes(1)) {
            if (first == 0 && label.length > 0) {
                hud.clippedText(panel.x, panel.y, indent - pad, label, GOLD);
            }
            foreach (index; first .. lowerOf(first + across, count)) {
                Box cell = Box(panel.x + indent + (index - first) * (width + pad), panel.y, width, panel.row - hud.scale);
                Choice choice = choiceAt(index, buffer[]);
                hud.button(cell, choice.label, Maybe!UiAction.of(choice.action));
                final switch (choice.mark) {
                    case ChoiceMark.plain:
                        break;
                    case ChoiceMark.chosen:
                        hud.outline(cell, 2 * hud.scale, GOLD);
                        break;
                }
            }
            panel.advance();
        }
        first += across;
    }
}

ChoiceMark markOf(bool chosen) {
    if (chosen) {
        return ChoiceMark.chosen;
    } else {
        return ChoiceMark.plain;
    }
}

alias IsChosen = bool function(ref const Game game, uint index);

void choiceRows(ref Hud hud, ref const Game game, ref Panel panel, const(char)[] label, uint count, NameAt nameAt, IsChosen isChosen, Act act) {
    Choice choiceAt(uint index, char[] buffer) {
        return Choice(nameAt(game, index, buffer), actOn(act, index), markOf(isChosen(game, index)));
    }
    choiceGrid(hud, panel, hud.columns(CHEAT_LABEL_COLUMNS), label, count, &choiceAt);
}

const(char)[] closingTitle(const(char)[] title, const(char)[] key, char[] buffer) {
    return printed(buffer, "%.*s  (%.*s or Esc closes)", cast(int) title.length, title.ptr, cast(int) key.length, key.ptr);
}

Box centered(Box area, float w, float h) {
    return Box(floorf(area.x + (area.w - w) / 2), floorf(area.y + (area.h - h) / 2), w, h);
}

void frame(ref Hud hud, Box box) {
    hud.rect(box.x, box.y, box.w, box.h, faded(SOLID | 0xFF000000, hud.config.menuOpacity.value));
    hud.outline(box, hud.scale, RIM);
    hud.windows.append(box);
}

Box tooltipBox(ref Hud hud, float w, float h) {
    float x = lowerOf(hud.cursor.x + 2 * hud.margin(), hud.width - hud.margin() - w);
    float y = lowerOf(hud.cursor.y + 2 * hud.margin(), hud.height - hud.margin() - h);
    hud.rect(x, y, w, h, SOLID | 0xFF000000);
    hud.outline(Box(x, y, w, h), hud.scale, RIM);
    return Box(x, y, w, h);
}

void tooltip(ref Hud hud, const(char)[] shown) {
    float pad = hud.padding();
    const(char)[] line = hud.fitting(shown, hud.width - 2 * hud.margin() - 2 * pad);
    Box box = tooltipBox(hud, hud.textWidth(line) + 2 * pad, hud.rowHeight() + pad);
    hud.text(box.x + pad, box.y + pad, line, WHITE);
}

enum uint TIP_COLUMNS = 44;
enum uint MOST_TIPS = 8;

struct Tip {
    const(char)[] text;
    uint color;
}

const(char)[] nextTipLine(const(char)[] text, size_t room, ref size_t start) {
    size_t from = start;
    size_t end = lineEnd(text, from, room);
    start = nextLineStart(text, end);
    return text[from .. end];
}

void tooltipLines(ref Hud hud, const(Tip)[] tips) {
    float pad = hud.padding();
    size_t room = lowerOf(hud.charactersIn(hud.width - 2 * hud.margin() - 2 * pad), cast(size_t) TIP_COLUMNS);
    uint lines = 0;
    float wide = 0;
    foreach (ref tip; tips) {
        size_t start = 0;
        while (start < tip.text.length) {
            wide = higherOf(wide, hud.textWidth(nextTipLine(tip.text, room, start)));
            lines += 1;
        }
    }
    Box box = tooltipBox(hud, wide + 2 * pad, lines * hud.rowHeight() + pad);
    float y = box.y + pad;
    foreach (ref tip; tips) {
        size_t start = 0;
        while (start < tip.text.length) {
            hud.text(box.x + pad, y, nextTipLine(tip.text, room, start), tip.color);
            y += hud.rowHeight();
        }
    }
}

const(char)[] wearText(ref const Game game, Item item) {
    final switch (game.tables.worn().wearsOf(item)) {
        case Wears.nothing:
            return null;
        case Wears.tool:
            return "goes in the tool slot";
        case Wears.frame:
            return "goes in the frame slot";
        case Wears.instrument:
            return "goes in an instrument slot";
    }
}

void itemTooltip(ref Hud hud, ref const Game game, const(char)[] title, Item item) {
    Tip[3] tips = [Tip(title, WHITE), Tip(game.tables.guide.aboutOf(item), DIM), Tip(game.wearText(item), CYAN)];
    tooltipLines(hud, tips[]);
}

void stackTooltip(ref Hud hud, ref const Game game, Stack stack) {
    char[LINE_CAPACITY] named;
    char[LINE_CAPACITY] buffer;
    const(char)[] name = stackName(game, stack, named[]);
    const(char)[] title = printed(buffer[], "%.*s x%u", cast(int) name.length, name.ptr, stack.count);
    if (stack.strainCount > 0) {
        float pad = hud.padding();
        float row = hud.rowHeight();
        float cell = hud.atlas.lineHeight / 2;
        float strip = STRIP_CELLS * cell;
        const(char)[] line = hud.fitting(title, hud.width - 2 * hud.margin() - 2 * pad);
        float runs = row + strip + pad + hud.columns(STRAIN_COLUMNS);
        Box box = tooltipBox(hud, higherOf(hud.textWidth(line), runs) + 2 * pad, (stack.strainCount + 1) * row + pad);
        hud.text(box.x + pad, box.y + pad, line, WHITE);
        foreach (index, ref run; stack.strains[0 .. stack.strainCount]) {
            char[LINE_CAPACITY] counted;
            char[NAME_CAPACITY] makes;
            float top = box.y + pad + (index + 1) * row;
            hud.rect(box.x + pad, top, hud.atlas.lineHeight, hud.atlas.lineHeight, strainColor(run.genes));
            geneStrip(hud, box.x + pad + row, top, cell, run.genes);
            Stack alone = Stack.ofLiving(stack.item, run.count, run.genes, stack.bred);
            const(char)[] made;
            foreach (ref display; game.linkage.displays) {
                if (made.length == 0) {
                    made = display.strain(game, alone, makes[]);
                }
            }
            float after = box.x + pad + row + strip + pad;
            hud.clippedText(after, top, box.x + box.w - pad - after, printed(counted[], "x%u %.*s", run.count, cast(int) made.length, made.ptr), DIM);
            if (index == 0 && stack.isBundle) {
                hud.outline(Box(box.x + pad, top, box.w - 2 * pad, hud.atlas.lineHeight), hud.scale, GOLD);
            }
        }
    } else {
        itemTooltip(hud, game, title, stack.item);
    }
}

void heading(ref Hud hud, ref Panel panel, const(char)[] shown) {
    hud.row(panel, shown, GOLD);
}

void barRow(ref Hud hud, ref Panel panel, const(char)[] label, float share, uint color, const(char)[] after) {
    if (panel.takes(1)) {
        float labelWidth = hud.columns(LABEL_COLUMNS + 4);
        float bar = higherOf(lowerOf(BAR_SHARE * hud.height, panel.width - labelWidth - hud.columns(12)), 0.0f);
        hud.put(panel, 0, label, WHITE);
        hud.fillBar(panel.x + labelWidth, panel.y, bar, share, color);
        hud.put(panel, labelWidth + bar + hud.padding(), after, DIM);
        panel.advance();
    }
}

void buttonRow(ref Hud hud, ref Panel panel, const(char)[] label, Maybe!UiAction action) {
    if (panel.takes(1)) {
        hud.button(Box(panel.x, panel.y, panel.width, panel.row - hud.scale), label, action);
        panel.advance();
    }
}

Box window(ref Hud hud, Box area) {
    float w = lowerOf(area.w, hud.columns(WINDOW_COLUMNS) + 2 * hud.padding());
    Box box = centered(area, w, area.h);
    frame(hud, box);
    return box;
}

float titleButton(ref const Hud hud, const(char)[] label, float room) {
    return lowerOf(hud.columns(cast(uint) label.length + 2), room / 3);
}

Box titled(ref Hud hud, Box area, const(char)[] title, const(char)[] label, UiAction action) {
    return titledIn(hud, window(hud, area), title, label, action);
}

Box titledIn(ref Hud hud, Box box, const(char)[] title, const(char)[] label, UiAction action) {
    RowButton[1] buttons = [RowButton(label, action)];
    return titledAmong(hud, box, title, buttons[]);
}

Box titledAmong(ref Hud hud, Box box, const(char)[] title, const(RowButton)[] buttons) {
    float pad = hud.padding();
    float row = hud.rowHeight();
    float right = box.x + box.w - pad;
    foreach_reverse (ref button; buttons) {
        float wide = lowerOf(hud.columns(cast(uint) button.label.length + 2), box.w / (buttons.length + 2));
        right -= wide;
        hud.button(Box(right, box.y + pad, wide, row), button.label, Maybe!UiAction.of(button.action));
        right -= pad;
    }
    hud.clippedText(box.x + pad, box.y + pad, right - box.x - pad, title, GOLD);
    return Box(box.x + pad, box.y + row + 3 * pad, box.w - 2 * pad, box.h - row - 4 * pad);
}

void slotGrid(ref Hud hud, ref const Inventory inventory, UiKind kind, float x, float y, float cell, ref Maybe!Stack hovered) {
    float pad = hud.padding();
    foreach (row; 0 .. PACK_ROWS + 1) {
        foreach (column; 0 .. HOTBAR_SLOTS) {
            uint slot = cast(uint)(HOTBAR_SLOTS * (row + 1) + column);
            float top = y + row * (cell + pad);
            if (row == PACK_ROWS) {
                slot = cast(uint) column;
                top += pad;
            }
            Box box = Box(x + column * (cell + pad), top, cell, cell);
            hud.stackCell(box, inventory.slots[slot], RAISED);
            UiAction click = {kind: kind, index: slot};
            hud.hotspot(box, click);
            if (kind == UiKind.slot && slot == inventory.selected) {
                hud.outline(box, hud.scale, GOLD);
            }
            if (hud.isUnderCursor(box)) {
                hud.outline(box, hud.scale, WHITE);
                hovered = Maybe!Stack.of(inventory.slots[slot]);
            }
        }
    }
}

void equipmentRow(ref Hud hud, ref const Inventory inventory, UiKind kind, float x, float y, float cell, ref Maybe!Stack hovered) {
    float pad = hud.padding();
    foreach (slot; SLOT_COUNT .. ALL_SLOTS) {
        Box box = Box(x + (slot - SLOT_COUNT) * (cell + pad), y, cell, cell);
        hud.stackCell(box, inventory.slots[slot], RAISED);
        UiAction click = {kind: kind, index: slot};
        hud.hotspot(box, click);
        if (hud.isUnderCursor(box)) {
            hud.outline(box, hud.scale, WHITE);
            hovered = Maybe!Stack.of(inventory.slots[slot]);
            if (inventory.slots[slot].isEmpty) {
                tooltip(hud, slotTitle(slot));
            }
        }
    }
}
