module plugins.crafting.itemscreen;

import core.stdc.math : floorf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf, lowerOf;
import base.stdio : printed;
import common.material : isEmpty, isHidden;
import plugins.clockworks.clockworks : openClockwork;
import plugins.controls.bindings : Action, Rules;
import plugins.controls.input : CAP_CAPACITY, CLOSE_LABEL, Controls;
import plugins.crafting.craftable : CRAFTABLE_COUNT, Craftable, Listing, headingOf, isFiltering, listingsAt;
import plugins.crafting.crafting : HAND, Product, Recipe, Station, Taken;
import plugins.crafting.crafts : Crafting, RecipePlan, StationsNear, activeCraft, atHand, isRepeatedUpgrade, isSameCraft, isWorkable, planOf, timeOf;
import plugins.crafting.inventory : EQUIPMENT_SLOTS, HOTBAR_SLOTS, Inventory, PACK_ROWS, Stack;
import plugins.crafting.items : Item, ItemKind, itemAt, itemCount;
import plugins.crafting.slots : sortOf;
import plugins.journal.guide : aboutOf;
import plugins.mining.mining : toolFor;
import plugins.screens.hud : Box, CYAN, Column, DIM, GOLD, Hud, LINE_CAPACITY, Panel, RAISED, RED, TRASH, WHITE, craftIcon, craftLabel, faded;
import plugins.screens.icons : Icon, TRASH_DRAWING, groupOf, iconOf;
import plugins.screens.names : NAME_CAPACITY, itemName, stationName, toolName, withArticle;
import plugins.screens.overlays : craftWait;
import plugins.screens.screens : MOST_LINKED, linkLabel, openLinked;
import plugins.screens.ui : FEW_CRAFTS, Screen, UiAction, UiKind;
import plugins.screens.widgets : Folding, MOST_TIPS, RowButton, Tip, WIDE_COLUMNS, actOn, equipmentRow, foldRow, heading, itemTooltip, slotGrid, stackTooltip, titledAmong, tooltip, tooltipLines, windowOf;
import plugins.session.game : Game, isCatalogued;

struct CatalogGroup {
    Icon icon;
    string title;
}

immutable CatalogGroup[12] CATALOG_GROUPS = [
    CatalogGroup(Icon.made, "Building"),
    CatalogGroup(Icon.stone, "Stone and soil"),
    CatalogGroup(Icon.plant, "Plants"),
    CatalogGroup(Icon.liquid, "Liquids"),
    CatalogGroup(Icon.station, "Stations"),
    CatalogGroup(Icon.storage, "Storage"),
    CatalogGroup(Icon.electrical, "Signals and pipes"),
    CatalogGroup(Icon.tool, "Tools"),
    CatalogGroup(Icon.frame, "Frames"),
    CatalogGroup(Icon.instrument, "Instruments"),
    CatalogGroup(Icon.part, "Parts"),
    CatalogGroup(Icon.vial, "Compounds"),
];

enum uint ITEM_ROWS = 2;
enum float SLOTS_SHARE = 0.45f;
enum float LEAST_CELL_LINES = 1;
enum float GRID_SHARE = 0.45f;
enum uint CRAFT_COLUMNS = 28;
enum uint SORT_COLUMNS = 6;
enum float WAITING_SHADE = 0.35f;
enum float NEVER_SHADE = 0.55f;
enum string TRASH_HINT = "Trash. Items here are destroyed when you close the inventory.";

void buildInventory(ref Hud hud, ref const Game game, ref const Controls controls, Box area) {
    char[LINE_CAPACITY][MOST_LINKED] labels;
    char[LINE_CAPACITY] catalog;
    RowButton[MOST_LINKED + 2] buttons;
    uint count = 0;
    if (game.rules == Rules.creative) {
        buttons[count] = besideButton(hud, "All items", Action.catalog, Screen.catalog, catalog[]);
        count += 1;
    }
    foreach (index, ref linked; game.linkage.linked) {
        buttons[count] = RowButton(linkLabel(controls, linked, labels[index][]), actOn(&openLinked, cast(uint) index));
        count += 1;
    }
    UiAction closing = {kind: UiKind.close};
    buttons[count] = RowButton(CLOSE_LABEL, closing);
    count += 1;
    Box content = titledAmong(hud, windowOf(hud, squatIn(area), WIDE_COLUMNS), "Inventory", buttons[0 .. count]);
    buildItems(hud, game, content, HAND);
}

Box squatIn(Box area) {
    return Box(area.x, area.y, area.w, lowerOf(area.h, area.w));
}

RowButton besideButton(ref const Hud hud, const(char)[] name, Action action, Screen screen, char[] buffer) {
    char[CAP_CAPACITY] cap;
    const(char)[] key = hud.capOf(action, cap[]);
    UiAction opening = {kind: UiKind.open, index: screen};
    return RowButton(printed(buffer, "%.*s %.*s", cast(int) name.length, name.ptr, cast(int) key.length, key.ptr), opening);
}

void buildCatalogScreen(ref Hud hud, ref const Game game, Box area) {
    char[LINE_CAPACITY] back;
    UiAction closing = {kind: UiKind.close};
    RowButton[2] buttons = [besideButton(hud, "Inventory", Action.inventory, Screen.inventory, back[]), RowButton(CLOSE_LABEL, closing)];
    Box content = titledAmong(hud, windowOf(hud, area, WIDE_COLUMNS), "All items", buttons[]);
    buildCatalog(hud, game, content);
}

struct CatalogPanes {
    Box list;
    Box slots;
    float cell;
}

CatalogPanes catalogPanesOf(ref const Hud hud, Box content) {
    float pad = hud.padding();
    float gap = 2 * hud.inset();
    float beside = lowerOf(hud.hotbarSide(), floorf(content.w * SLOTS_SHARE / HOTBAR_SLOTS) - pad);
    if (beside >= hud.atlas.lineHeight * LEAST_CELL_LINES) {
        float wide = HOTBAR_SLOTS * (beside + pad) - pad;
        Box list = Box(content.x, content.y, content.w - wide - gap, content.h);
        return CatalogPanes(list, Box(content.x + content.w - wide, content.y, wide, content.h), beside);
    } else {
        float cell = lowerOf(hud.hotbarSide(), floorf((content.w + pad) / HOTBAR_SLOTS) - pad);
        float high = hud.rowHeight() + (PACK_ROWS + 1) * (cell + pad) + pad;
        Box list = Box(content.x, content.y, content.w, content.h - high - pad);
        return CatalogPanes(list, Box(content.x, content.y + content.h - high, content.w, high), cell);
    }
}

void cataloguedAs(ref const Game game, Icon icon, ref Array!Item items) {
    items.clear();
    foreach (index; 1 .. game.crafting.items.itemCount()) {
        Item item = game.crafting.items.itemAt(index);
        if (game.isCatalogued(item) && groupOf(iconOf(*game.tables, item)) == icon) {
            items.append(item);
        }
    }
}

Maybe!Item itemRows(ref Hud hud, ref Panel panel, const(Item)[] items) {
    float pad = hud.padding();
    float side = ITEM_ROWS * panel.row - pad;
    uint across = higherOf(cast(uint) floorf((panel.width + pad) / (side + pad)), 1u);
    Maybe!Item hovered;
    size_t first = 0;
    while (first < items.length) {
        if (panel.takes(ITEM_ROWS)) {
            foreach (index; first .. lowerOf(first + across, items.length)) {
                Box box = Box(panel.x + (index - first) * (side + pad), panel.y, side, side);
                hud.stackCell(box, Stack(items[index], 1), RAISED);
                UiAction take = {kind: UiKind.takeItem, index: items[index].id};
                hud.hotspot(box, take);
                if (hud.isUnderCursor(box)) {
                    hud.outline(box, hud.scale, WHITE);
                    hovered = Maybe!Item.of(items[index]);
                }
            }
            foreach (_; 0 .. ITEM_ROWS) {
                panel.advance();
            }
        }
        first += across;
    }
    return hovered;
}

void buildCatalog(ref Hud hud, ref const Game game, Box content) {
    CatalogPanes panes = catalogPanesOf(hud, content);
    Panel panel = hud.scrollPanel(panes.list, Column.first);
    hud.row(panel, "Click takes a stack. Right-click takes 1. Click dye again for its next color.", DIM);
    Maybe!Item hovered;
    Array!Item items;
    foreach (ref group; CATALOG_GROUPS) {
        cataloguedAs(game, group.icon, items);
        if (items.length > 0) {
            heading(hud, panel, group.title);
            Maybe!Item over = itemRows(hud, panel, items.slice());
            if (over.exists) {
                hovered = over;
            }
        }
    }
    items.release();
    hud.closeScroll(panel, panes.list, Column.first);
    Panel mine = Panel(panes.slots.x, panes.slots.y, hud.rowHeight(), panes.slots.w, 1);
    heading(hud, mine, "Your inventory");
    Maybe!Stack slotHovered;
    slotGrid(hud, game.inventory, UiKind.slot, panes.slots.x, mine.y, panes.cell, slotHovered);
    if (hovered.exists) {
        catalogTooltip(hud, game, hovered.value, game.itemName(hovered.value));
    } else if (slotHovered.exists && !slotHovered.value.isEmpty) {
        stackTooltip(hud, game, slotHovered.value);
    }
}

void catalogTooltip(ref Hud hud, ref const Game game, Item item, const(char)[] name) {
    if (item.kind == ItemKind.block && game.loaded.materials.isHidden(item.block)) {
        Tip[2] tips = [Tip(name, WHITE), Tip("You can see it only with its sense on. Turn that on under Cheats, Ways of seeing.", DIM)];
        tooltipLines(hud, tips[]);
    } else {
        itemTooltip(hud, game, name, item);
    }
}

void buildStation(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    RowButton[2] buttons = [RowButton("Clockwork", actOn(&openClockwork, 0)), RowButton(CLOSE_LABEL, closing)];
    Box content = titledAmong(hud, windowOf(hud, squatIn(area), WIDE_COLUMNS), game.stationName(game.workstation), buttons[]);
    uint built = 0;
    foreach (ref display; game.linkage.displays) {
        if (built == 0 && display.station(hud, game, content, game.workstation)) {
            built += 1;
        }
    }
    if (built == 0) {
        buildItems(hud, game, content, game.workstation);
    }
}

void clearTrash(ref Game game, uint index) {
    game.trash = Stack.init;
}

void trashRow(ref Hud hud, ref const Game game, float x, float y, float cell, ref Maybe!Stack hovered) {
    float step = cell + hud.padding();
    Box button = Box(x + EQUIPMENT_SLOTS * step, y, (HOTBAR_SLOTS - EQUIPMENT_SLOTS - 1) * step - hud.padding(), cell);
    Box slot = Box(x + (HOTBAR_SLOTS - 1) * step, y, cell, cell);
    hud.stackCell(slot, game.trash, TRASH);
    if (game.trash.isEmpty) {
        hud.drawIcon(slot, TRASH_DRAWING, WHITE, TRASH);
    } else {
        hud.button(button, "Destroy now", Maybe!UiAction.of(actOn(&clearTrash, 0)));
    }
    UiAction click = {kind: UiKind.trashSlot};
    hud.hotspot(slot, click);
    if (hud.isUnderCursor(slot)) {
        hud.outline(slot, hud.scale, WHITE);
        hovered = Maybe!Stack.of(game.trash);
        if (game.trash.isEmpty) {
            tooltip(hud, TRASH_HINT);
        }
    }
}

void buildItems(ref Hud hud, ref const Game game, Box content, Station station) {
    float pad = hud.padding();
    float row = hud.rowHeight();
    float least = hud.atlas.lineHeight * LEAST_CELL_LINES;
    float craftWidth = hud.columns(CRAFT_COLUMNS);
    uint gridRows = PACK_ROWS + 1;
    float beside = floorf((content.w - craftWidth - 2 * pad) / HOTBAR_SLOTS - pad);
    float cell = floorf(lowerOf(hud.hotbarSide(), (content.h - 3 * row - 2 * pad) / (gridRows + 1) - pad));
    Box crafting;
    if (lowerOf(beside, cell) >= least) {
        cell = lowerOf(beside, cell);
        float gridWidth = HOTBAR_SLOTS * (cell + pad);
        crafting = Box(content.x + gridWidth + pad, content.y, content.w - gridWidth - pad, content.h);
    } else {
        float shared_ = (GRID_SHARE * content.h - 3 * row - 2 * pad) / (gridRows + 1) - pad;
        cell = floorf(higherOf(lowerOf(lowerOf(cell, shared_), (content.w / HOTBAR_SLOTS) - pad), hud.atlas.lineHeight));
        float gridHigh = 3 * row + (gridRows + 1) * (cell + pad) + 2 * pad;
        crafting = Box(content.x, content.y + gridHigh + pad, content.w, content.h - gridHigh - pad);
    }
    char[NAME_CAPACITY] storage;
    char[LINE_CAPACITY] buffer;
    float gridWidth = HOTBAR_SLOTS * (cell + pad);
    float sorting = hud.columns(SORT_COLUMNS);
    hud.clippedText(content.x, content.y, gridWidth - sorting - pad, "Your inventory", GOLD);
    hud.button(Box(content.x + gridWidth - pad - sorting, content.y, sorting, row - hud.scale), "Sort", Maybe!UiAction.of(actOn(&sortOf, UiKind.slot)));
    hud.clippedText(content.x, content.y + row, gridWidth, miningLine(game, buffer[]), DIM);
    Maybe!Stack hovered;
    slotGrid(hud, game.inventory, UiKind.slot, content.x, content.y + 2 * row, cell, hovered);
    float worn = content.y + 2 * row + gridRows * (cell + pad) + 2 * pad;
    hud.clippedText(content.x, worn, gridWidth, "Equipped", GOLD);
    equipmentRow(hud, game.inventory, UiKind.slot, content.x, worn + row, cell, hovered);
    trashRow(hud, game, content.x, worn + row, cell, hovered);
    Panel panel = hud.scrollPanel(crafting, Column.first);
    Maybe!Run queued = buildQueue(hud, game, panel);
    Maybe!uint recipe = buildRecipes(hud, game, panel, station);
    if (station == HAND) {
        hud.row(panel, "Place a workbench, furnace or anvil to see more recipes.", DIM);
    }
    hud.closeScroll(panel, crafting, Column.first);
    if (hovered.exists && !hovered.value.isEmpty) {
        stackTooltip(hud, game, hovered.value);
    } else if (queued.exists) {
        queueTooltip(hud, game, queued.value, game.activeCraft());
    } else if (recipe.exists) {
        recipeTooltip(hud, game, recipe.value);
    }
}

const(char)[] miningLine(ref const Game game, char[] buffer) {
    if (game.miningTier() > 0) {
        char[NAME_CAPACITY] named;
        const(char)[] tool = game.toolName(game.tables.mining.toolFor(game.miningTier()), named[]);
        return printed(buffer, "You mine with %.*s.", cast(int) tool.length, tool.ptr);
    } else {
        return "No pickaxe in the tool slot.";
    }
}

void recipeTooltip(ref Hud hud, ref const Game game, uint recipe) {
    char[LINE_CAPACITY] titled;
    char[LINE_CAPACITY] planned;
    char[LINE_CAPACITY] hinted;
    const(Recipe)* chosen = &game.crafting.recipes.ptr[recipe];
    RecipePlan plan = game.planOf(recipe);
    Crafting shown = Crafting(Taken.init, chosen.time, recipe);
    Tip[MOST_TIPS] tips;
    uint count = 2;
    tips[0] = Tip(craftLabel(game, shown, titled[]), WHITE);
    if (chosen.made.product == Product.item) {
        tips[1] = Tip(game.tables.guide.aboutOf(chosen.made.item), DIM);
    }
    if (plan.shortfall.count > 0) {
        const(char)[] missing = plan.shortfall.label;
        tips[count] = Tip(printed(planned[], "Missing: %u %.*s", plan.shortfall.count, cast(int) missing.length, missing.ptr), RED);
        count += 1;
    } else if (plan.steps > 1) {
        tips[count] = Tip(printed(planned[], "Ingredients made first: %u", plan.steps - 1), CYAN);
        count += 1;
    }
    char[LINE_CAPACITY] placed;
    if (!chosen.within.isEmpty) {
        char[NAME_CAPACITY] named;
        const(char)[] within = withArticle(chosen.withinLabel, named[]);
        tips[count] = Tip(printed(placed[], "Made only while you stand inside %.*s", cast(int) within.length, within.ptr), CYAN);
        count += 1;
    }
    if (plan.shortfall.count == 0) {
        char[CAP_CAPACITY] cap;
        const(char)[] key = hud.capOf(Action.sink, cap[]);
        tips[count] = Tip(printed(hinted[], "Takes %.1f s. Right-click makes %u. Hold %.*s and click to make as many as you can.", cast(double) chosen.time.value, FEW_CRAFTS, cast(int) key.length, key.ptr), GOLD);
    } else {
        tips[count] = Tip(printed(hinted[], "Takes %.1f s.", cast(double) chosen.time.value), GOLD);
    }
    count += 1;
    tooltipLines(hud, tips[0 .. count]);
}

string ownership(ref const Game game, ref const Recipe recipe) {
    if (game.owned.has(recipe.made.upgrade.id)) {
        return "already owned";
    } else {
        return "in the queue";
    }
}

Maybe!uint buildRecipes(ref Hud hud, ref const Game game, ref Panel panel, Station station) {
    Maybe!uint hovered;
    Array!Listing listings = listingsAt(game, station);
    Inventory held = atHand(game);
    if (isFiltering(game)) {
        char[LINE_CAPACITY] buffer;
        const(char)[] name = game.itemName(game.carried.item);
        string told = "Recipes here that use";
        if (listings.length == 0) {
            told = "No recipe here uses";
        }
        hud.row(panel, printed(buffer[], "%.*s %.*s", cast(int) told.length, told.ptr, cast(int) name.length, name.ptr), CYAN);
    }
    foreach (standing; 0 .. CRAFTABLE_COUNT) {
        if (hasStanding(listings.slice(), cast(Craftable) standing) && isOpened(hud, game, panel, cast(Craftable) standing)) {
            Maybe!uint chosen = recipesIn(hud, game, panel, listings.slice(), cast(Craftable) standing, held);
            if (chosen.exists) {
                hovered = chosen;
            }
        }
    }
    listings.release();
    return hovered;
}

bool hasStanding(const(Listing)[] listings, Craftable standing) {
    size_t index = 0;
    while (index < listings.length && listings[index].standing != standing) {
        index += 1;
    }
    return index < listings.length;
}

bool isOpened(ref Hud hud, ref const Game game, ref Panel panel, Craftable standing) {
    if (standing != Craftable.never || isFiltering(game)) {
        heading(hud, panel, headingOf(standing));
        return true;
    } else {
        foldRow(hud, panel, headingOf(standing), game.neverMade, actOn(&foldNeverMade, 0));
        return game.neverMade == Folding.unfolded;
    }
}

void foldNeverMade(ref Game game, uint index) {
    final switch (game.neverMade) {
        case Folding.folded:
            game.neverMade = Folding.unfolded;
            break;
        case Folding.unfolded:
            game.neverMade = Folding.folded;
            break;
    }
}

Maybe!uint recipesIn(ref Hud hud, ref const Game game, ref Panel panel, const(Listing)[] listings, Craftable standing, ref const Inventory inventory) {
    float swatch = hud.atlas.lineHeight;
    Maybe!uint hovered;
    foreach (listing; listings) {
        uint index = listing.recipe;
        const(Recipe)* recipe = &game.crafting.recipes.ptr[index];
        if (listing.standing == standing) {
            char[LINE_CAPACITY] storage;
            char[LINE_CAPACITY] owning;
            char[LINE_CAPACITY] buffer;
            Crafting shown = Crafting(Taken.init, recipe.time, index);
            const(char)[] title = craftLabel(game, shown, storage[]);
            if (game.isRepeatedUpgrade(index)) {
                string owned = ownership(game, *recipe);
                title = printed(owning[], "%.*s, %.*s", cast(int) title.length, title.ptr, cast(int) owned.length, owned.ptr);
            }
            size_t length = 0;
            foreach (which, ref need; recipe.needs) {
                const(char)[] separator = "";
                if (which > 0) {
                    separator = ", ";
                }
                uint held = inventory.countAmong(need.accepted);
                length += printed(buffer[length .. $], "%.*s%u/%u %.*s", cast(int) separator.length, separator.ptr, lowerOf(held, need.count), need.count, cast(int) need.label.length, need.label.ptr).length;
            }
            float indent = swatch + hud.padding();
            uint lines = hud.linesIn(title, panel.width - indent) + hud.linesIn(buffer[0 .. length], panel.width - indent);
            if (panel.takes(lines)) {
                Box line = Box(panel.x, panel.y, panel.width, lines * panel.row);
                uint color = DIM;
                uint needColor = RED;
                float strength = 1;
                final switch (standing) {
                    case Craftable.now:
                        color = WHITE;
                        needColor = DIM;
                        hud.rect(line.x, line.y, line.w, line.h - hud.scale, RAISED);
                        break;
                    case Craftable.through:
                        color = WHITE;
                        needColor = CYAN;
                        hud.rect(line.x, line.y, line.w, line.h - hud.scale, RAISED);
                        break;
                    case Craftable.lacking:
                        if (game.isRepeatedUpgrade(index)) {
                            needColor = DIM;
                        }
                        break;
                    case Craftable.never:
                        color = faded(DIM, NEVER_SHADE);
                        needColor = faded(DIM, NEVER_SHADE);
                        strength = WAITING_SHADE;
                        break;
                }
                craftIcon(hud, game, Box(panel.x, panel.y, swatch, swatch), shown, strength);
                hud.wrapTaken(panel, indent, title, color);
                hud.wrapTaken(panel, indent, buffer[0 .. length], needColor);
                if (!game.isRepeatedUpgrade(index)) {
                    UiAction make = {kind: UiKind.craft, index: index};
                    hud.hotspot(line, make);
                    if (hud.isUnderCursor(line)) {
                        hud.outline(line, hud.scale, WHITE);
                        hovered = Maybe!uint.of(index);
                    }
                }
            }
        }
    }
    return hovered;
}

Maybe!Run buildQueue(ref Hud hud, ref const Game game, ref Panel panel) {
    Maybe!Run hovered;
    if (panel.takes(1)) {
        float side = panel.row - hud.scale;
        float label = hud.columns(6);
        hud.put(panel, 0, "Queue", GOLD);
        if (game.crafts.length == 0) {
            hud.put(panel, label, "Empty", DIM);
        }
        MaybeIndex!uint active = game.activeCraft();
        StationsNear near;
        float across = label;
        uint first = 0;
        while (first < game.crafts.length && panel.takes(1)) {
            uint length = runLength(game, first);
            if (across + side > panel.width && across > label) {
                panel.advance();
                across = label;
            } else {
                Box slot = Box(panel.x + across, panel.y, side, side);
                queueSlot(hud, game, slot, Run(first, length), active, near);
                if (hud.isUnderCursor(slot)) {
                    hovered = Maybe!Run.of(Run(first, length));
                }
                across += side + hud.padding();
                first += length;
            }
        }
        panel.advance();
    }
    return hovered;
}

struct Run {
    uint first;
    uint length;

    bool holds(MaybeIndex!uint index) const {
        return index.exists && index.value >= first && index.value < first + length;
    }
}

uint runLength(ref const Game game, uint first) {
    uint end = first + 1;
    while (end < game.crafts.length && isSameCraft(game.crafts.ptr[first], game.crafts.ptr[end])) {
        end += 1;
    }
    return end - first;
}

void queueSlot(ref Hud hud, ref const Game game, Box slot, Run run, MaybeIndex!uint active, ref StationsNear near) {
    char[LINE_CAPACITY] buffer;
    const(Crafting)* crafting = &game.crafts.ptr[run.first];
    float strength = 1;
    if (!game.isWorkable(*crafting, near)) {
        strength = WAITING_SHADE;
    }
    hud.rect(slot.x, slot.y, slot.w, slot.h, RAISED);
    craftIcon(hud, game, Box(slot.x + hud.scale, slot.y + hud.scale, slot.w - 2 * hud.scale, slot.h - 2 * hud.scale), *crafting, strength);
    if (run.length > 1) {
        hud.text(slot.x + hud.padding(), slot.y, printed(buffer[], "%u", run.length), WHITE);
    }
    if (run.holds(active)) {
        const(Crafting)* working = &game.crafts.ptr[active.value];
        float done = 1 - (working.left / game.timeOf(*working)).value;
        hud.rect(slot.x, slot.y + slot.h - hud.padding(), slot.w * done, hud.padding(), GOLD);
    }
    UiAction cancel = {kind: UiKind.cancelCraft, index: run.first + run.length - 1};
    hud.hotspot(slot, cancel);
    if (hud.isUnderCursor(slot)) {
        hud.outline(slot, hud.scale, WHITE);
    }
}

void queueTooltip(ref Hud hud, ref const Game game, Run run, MaybeIndex!uint active) {
    char[LINE_CAPACITY] storage;
    char[LINE_CAPACITY] counted;
    char[LINE_CAPACITY] buffer;
    const(Crafting)* crafting = &game.crafts.ptr[run.first];
    const(char)[] name = craftLabel(game, *crafting, storage[]);
    if (run.length > 1) {
        name = printed(counted[], "%.*s x%u", cast(int) name.length, name.ptr, run.length);
    }
    char[LINE_CAPACITY] waiting;
    const(char)[] state;
    if (run.holds(active)) {
        state = printed(waiting[], "Making %.*s", cast(int) name.length, name.ptr);
    } else {
        state = craftWait(game, *crafting, name, waiting[]);
    }
    char[CAP_CAPACITY] cap;
    const(char)[] key = hud.capOf(Action.sink, cap[]);
    Tip[2] tips = [Tip(state, WHITE), Tip(printed(buffer[], "Click cancels 1. Right-click cancels %u. Hold %.*s and click to cancel all.", FEW_CRAFTS, cast(int) key.length, key.ptr), DIM)];
    tooltipLines(hud, tips[]);
}
