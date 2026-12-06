module plugins.game.guide;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.names : ENUM_NAMES;
import base.stdio : printed;
import common.content.graph : ContentGraph, targetOf;
import common.material : has;
import plugins.api.api : Material;
import plugins.api.content : ContentRef;
import plugins.crafting.crafting : Product, Recipe, nodeRef, recipes, stationOf;
import plugins.crafting.inventory : isAmong;
import plugins.crafting.items : Item, ItemKind, itemOf, itemOfNode, placedBlock;
import plugins.game.bindings : Bound, Rules, boundNamed;
import plugins.game.game : Game, Screen, UiAction, UiKind, requiredTierOf, tierOf, toolFor;
import plugins.game.hud : Anchor, Box, CYAN, Column, DIM, GOLD, Hud, LINE_CAPACITY, NAME_CAPACITY, Panel, WHITE, displayName, itemName, rewardTitle, stationName, toolName;
import plugins.game.input : Controls, keyLabel;
import plugins.game.mining : breakSeconds, unbreakable;
import plugins.game.save : Reader, Remap, Section, Writer, putName, takeName;
import plugins.game.screens : Mark, actOn, heading, markOf, progressRow, titled;
import plugins.game.signals : restingForm;
import plugins.game.surveying : Finding, findingAt;

enum string GUIDE_PAGE_KIND = "guide-page";
enum string GOAL_KIND = "goal";
enum string GUIDE_SECTION = "game:goals";
enum char PARAGRAPH_END = '|';
enum char KEY_OPENS = '{';
enum char KEY_CLOSES = '}';
enum size_t TEXT_CAPACITY = 1280;
enum float LIST_SHARE = 0.3f;
enum uint GOAL_COLUMNS = 36;
enum uint FIRST_PAGE = 0;

struct GuidePage {
    const(char)[] title;
    const(char)[] text;
    const(char)[] topic;
}

struct Goal {
    const(char)[] name;
    const(char)[] title;
    const(char)[] text;
    const(char)[] opened;
    const(char)[] topic;
    Item made;
    Material placed;
    uint firstBroken;
    uint brokenCount;
    Cloning cloning;
    Material used;
    Maybe!Finding surveyed;
    Maybe!Deed deed;
    Where where;
}

enum Cloning : ubyte {
    unneeded,
    needed,
}

enum Deed : ubyte {
    tagged,
}

enum Where : ubyte {
    anywhere,
}

struct GuideTables {
    Array!GuidePage pages;
    Array!uint order;
    Array!Goal goals;
    Array!Item broken;
    Array!(const(char)[]) abouts;
}

__gshared GuideTables guide;

void buildGuide(ref ContentGraph graph) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        ContentRef at = nodeRef(node);
        if (graph.isKind(node, GUIDE_PAGE_KIND)) {
            guide.pages.append(GuidePage(graph.textAt(at, "title"), graph.textAt(at, "text"), graph.textAt(at, "topic")));
        } else if (graph.isKind(node, GOAL_KIND)) {
            buildGoal(graph, node);
        }
    }
    buildAbouts(graph);
    if (guide.pages.length > FIRST_PAGE) {
        guide.order.append(FIRST_PAGE);
    }
    orderPages();
}

void buildGoal(ref ContentGraph graph, uint node) {
    ContentRef at = nodeRef(node);
    Goal goal = Goal(graph.nameOf(node), graph.textAt(at, "title"), graph.textAt(at, "text"), graph.textAt(at, "opened"), graph.textAt(at, "topic"));
    if (graph.number(at, "cloned") != 0) {
        goal.cloning = Cloning.needed;
    }
    MaybeIndex!uint made = targetOf(graph, node, "made");
    if (made.exists) {
        goal.made = itemOfNode(made.value).value;
    }
    MaybeIndex!uint placed = targetOf(graph, node, "placed");
    if (placed.exists) {
        goal.placed = itemOfNode(placed.value).value.block;
    }
    MaybeIndex!uint used = targetOf(graph, node, "used");
    if (used.exists) {
        goal.used = itemOfNode(used.value).value.block;
    }
    goal.surveyed = findingAt(graph, node);
    if (graph.number(at, "tagged") != 0) {
        goal.deed = Maybe!Deed.of(Deed.tagged);
    }
    goal.firstBroken = cast(uint) guide.broken.length;
    MaybeIndex!uint broke = targetOf(graph, node, "broke");
    if (broke.exists) {
        Maybe!Item single = itemOfNode(broke.value);
        if (single.exists) {
            guide.broken.append(single.value);
        } else {
            foreach (edge; graph.edgesFrom(broke.value)) {
                Maybe!Item member = itemOfNode(graph.edges.ptr[edge].to);
                if (graph.isEdgeKind(edge, "member") && member.exists) {
                    guide.broken.append(member.value);
                }
            }
        }
    }
    goal.brokenCount = cast(uint) guide.broken.length - goal.firstBroken;
    guide.goals.append(goal);
}

void buildAbouts(ref ContentGraph graph) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        Maybe!Item item = itemOfNode(node);
        if (item.exists) {
            while (guide.abouts.length <= item.value.id) {
                guide.abouts.append(null);
            }
            guide.abouts.ptr[item.value.id] = graph.textAt(nodeRef(node), "about");
        }
    }
}

const(char)[] aboutOf(Item item) {
    if (item.id < guide.abouts.length) {
        return guide.abouts.ptr[item.id];
    } else {
        return null;
    }
}

const(Item)[] brokenFor(ref const Goal goal) {
    return guide.broken.slice()[goal.firstBroken .. goal.firstBroken + goal.brokenCount];
}

void reach(ref Game game, uint goal) {
    if (!game.goalsDone.has(goal)) {
        char[LINE_CAPACITY] buffer;
        const(char)[] title = guide.goals.ptr[goal].title;
        game.goalsDone.set(goal);
        game.write(0, printed(buffer[], "done: %.*s", cast(int) title.length, title.ptr));
    }
}

void noticeMade(ref Game game, Item item) {
    foreach (index, ref goal; guide.goals.slice()) {
        if (goal.made.kind != ItemKind.nothing && goal.made == item) {
            reach(game, cast(uint) index);
        }
    }
}

void noticeBroke(ref Game game, Material material) {
    foreach (index, ref goal; guide.goals.slice()) {
        if (itemOf(material).isAmong(brokenFor(goal))) {
            reach(game, cast(uint) index);
        }
    }
}

void noticePlaced(ref Game game, Material material) {
    foreach (index, ref goal; guide.goals.slice()) {
        if (goal.placed != Material.none && goal.placed == material) {
            reach(game, cast(uint) index);
        }
    }
}

bool isMetHere(ref const Game game, ref const Goal goal) {
    final switch (goal.where) {
        case Where.anywhere:
            return true;
    }
}

void noticeUsed(ref Game game, Material material) {
    foreach (index, ref goal; guide.goals.slice()) {
        if (goal.used != Material.none && goal.used == material && isMetHere(game, goal)) {
            reach(game, cast(uint) index);
        }
    }
}

void noticeSurveyed(ref Game game, Finding finding) {
    foreach (index, ref goal; guide.goals.slice()) {
        if (goal.surveyed.exists && goal.surveyed.value == finding && isMetHere(game, goal)) {
            reach(game, cast(uint) index);
        }
    }
}

void noticeDeed(ref Game game, Deed deed) {
    foreach (index, ref goal; guide.goals.slice()) {
        if (goal.deed.exists && goal.deed.value == deed && isMetHere(game, goal)) {
            reach(game, cast(uint) index);
        }
    }
}

void noticeCloned(ref Game game) {
    foreach (index, ref goal; guide.goals.slice()) {
        if (goal.cloning == Cloning.needed) {
            reach(game, cast(uint) index);
        }
    }
}

void noticeOpened(ref Game game, Screen screen) {
    foreach (index, ref goal; guide.goals.slice()) {
        if (goal.opened.length > 0 && goal.opened == ENUM_NAMES!Screen[screen]) {
            reach(game, cast(uint) index);
        }
    }
}

MaybeIndex!uint currentGoal(ref const Game game) {
    uint index = 0;
    while (index < guide.goals.length && game.goalsDone.has(index)) {
        index += 1;
    }
    if (index < guide.goals.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

const(char)[] withKeys(const(char)[] text, ref const Controls controls, char[] buffer) {
    size_t length = 0;
    size_t index = 0;
    while (index < text.length && length < buffer.length) {
        size_t close = index;
        if (text[index] == KEY_OPENS) {
            while (close < text.length && text[close] != KEY_CLOSES) {
                close += 1;
            }
        }
        Maybe!Bound bound;
        if (close > index && close < text.length) {
            bound = boundNamed(text[index + 1 .. close]);
        }
        if (bound.exists) {
            const(char)[] key = keyLabel(controls.bindings.keys[bound.value.id].slice());
            length += printed(buffer[length .. $], "%.*s", cast(int) key.length, key.ptr).length;
            index = close + 1;
        } else {
            buffer[length] = text[index];
            length += 1;
            index += 1;
        }
    }
    return buffer[0 .. length];
}

void paragraphs(ref Hud hud, ref Panel panel, const(char)[] text, uint color) {
    size_t start = 0;
    while (start < text.length) {
        size_t end = start;
        while (end < text.length && text[end] != PARAGRAPH_END) {
            end += 1;
        }
        hud.row(panel, text[start .. end], color);
        space(panel);
        start = end + 1;
    }
}

void space(ref Panel panel) {
    if (panel.takes(1)) {
        panel.advance();
    }
}

void buildGoalPanel(ref Hud hud, ref const Game game, ref const Controls controls) {
    MaybeIndex!uint current = currentGoal(game);
    if (current.exists && game.rules == Rules.survival) {
        char[TEXT_CAPACITY] buffer;
        char[LINE_CAPACITY] hinted;
        const(Goal)* goal = &guide.goals.ptr[current.value];
        const(char)[] text = withKeys(goal.text, controls, buffer[]);
        const(char)[] hint = withKeys("{guide}: guide", controls, hinted[]);
        float wide = hud.panelWidth(hud.columns(GOAL_COLUMNS));
        Panel panel = hud.openPanel(Anchor.topLeft, hud.columns(GOAL_COLUMNS), hud.linesIn(goal.title, wide) + hud.linesIn(text, wide) + hud.linesIn(hint, wide));
        hud.row(panel, goal.title, GOLD);
        hud.row(panel, text, WHITE);
        hud.row(panel, hint, DIM);
    }
}

void showPage(ref Game game, uint page) {
    game.guidePage = page;
    game.guideItem = Maybe!Item.init;
}

void showItem(ref Game game, uint id) {
    game.guideItem = Maybe!Item.of(Item(cast(ushort) id));
}

bool isShownPage(ref const Game game, uint page) {
    return !game.guideItem.exists && game.guidePage == page;
}

void pageButton(ref Hud hud, ref Panel panel, const(char)[] title, UiAction action, Mark mark) {
    if (panel.takes(1)) {
        Box box = Box(panel.x, panel.y, panel.width, panel.row - hud.scale);
        hud.button(box, title, Maybe!UiAction.of(action));
        if (mark == Mark.chosen) {
            hud.outline(box, 2 * hud.scale, GOLD);
        }
        panel.advance();
    }
}

void itemButton(ref Hud hud, ref const Game game, ref Panel panel, Item item) {
    char[NAME_CAPACITY] named;
    pageButton(hud, panel, itemName(item, named[]), actOn(&showItem, item.id), markOf(game.guideItem.exists && game.guideItem.value == item));
}

bool isFirstOf(ref const Game game, size_t slot) {
    size_t index = 0;
    while (index < slot && (game.inventory.slots[index].isEmpty || game.inventory.slots[index].item != game.inventory.slots[slot].item)) {
        index += 1;
    }
    return index == slot;
}

void buildGuideList(ref Hud hud, ref const Game game, ref Panel panel) {
    heading(hud, panel, "you carry");
    foreach (slot, ref stack; game.inventory.slots) {
        if (!stack.isEmpty && isFirstOf(game, slot)) {
            itemButton(hud, game, panel, stack.item);
        }
    }
    if (game.aim.material != Material.none) {
        heading(hud, panel, "you look at");
        itemButton(hud, game, panel, itemOf(restingForm(game.aim.material)));
    }
    heading(hud, panel, "systems");
    foreach (index; guide.order.slice()) {
        pageButton(hud, panel, guide.pages.ptr[index].title, actOn(&showPage, index), markOf(isShownPage(game, index)));
    }
}

bool isListedBefore(ref const GuidePage page, ref const GuidePage other) {
    if (page.topic != other.topic) {
        return isBefore(page.topic, other.topic);
    } else {
        return isBefore(page.title, other.title);
    }
}

bool isBefore(const(char)[] text, const(char)[] other) {
    size_t index = 0;
    while (index < text.length && index < other.length && text[index] == other[index]) {
        index += 1;
    }
    if (index < text.length && index < other.length) {
        return text[index] < other[index];
    } else {
        return text.length < other.length;
    }
}

void orderPages() {
    foreach (index; 0 .. cast(uint) guide.pages.length) {
        if (index != FIRST_PAGE) {
            size_t at = guide.order.length;
            guide.order.append(index);
            while (at > 1 && isListedBefore(guide.pages.ptr[index], guide.pages.ptr[guide.order.ptr[at - 1]])) {
                guide.order.ptr[at] = guide.order.ptr[at - 1];
                at -= 1;
            }
            guide.order.ptr[at] = index;
        }
    }
}

bool isFirstOfTopic(uint goal) {
    uint index = 0;
    while (index < goal && guide.goals.ptr[index].topic != guide.goals.ptr[goal].topic) {
        index += 1;
    }
    return index == goal;
}

void buildQuests(ref Hud hud, ref const Game game, ref const Controls controls, ref Panel panel) {
    MaybeIndex!uint current = currentGoal(game);
    foreach (first; 0 .. cast(uint) guide.goals.length) {
        if (isFirstOfTopic(first)) {
            const(char)[] topic = guide.goals.ptr[first].topic;
            uint done = 0;
            uint total = 0;
            foreach (index, ref goal; guide.goals.slice()) {
                if (goal.topic == topic) {
                    total += 1;
                    if (game.goalsDone.has(cast(uint) index)) {
                        done += 1;
                    }
                }
            }
            heading(hud, panel, topic);
            progressRow(hud, panel, "done", done, total, GOLD);
            foreach (index, ref goal; guide.goals.slice()) {
                if (goal.topic == topic) {
                    goalRows(hud, game, controls, panel, cast(uint) index, current);
                }
            }
        }
    }
}

void goalRows(ref Hud hud, ref const Game game, ref const Controls controls, ref Panel panel, uint index, MaybeIndex!uint current) {
    char[TEXT_CAPACITY] buffer;
    char[LINE_CAPACITY] line;
    const(Goal)* goal = &guide.goals.ptr[index];
    if (game.goalsDone.has(index)) {
        hud.row(panel, printed(line[], "done: %.*s", cast(int) goal.title.length, goal.title.ptr), DIM);
    } else {
        if (current == MaybeIndex!uint.of(index)) {
            hud.row(panel, goal.title, CYAN);
            hud.row(panel, withKeys(goal.text, controls, buffer[]), DIM);
        } else {
            hud.row(panel, goal.title, WHITE);
        }
    }
}

void buildGoalRows(ref Hud hud, ref const Game game, ref const Controls controls, ref Panel panel) {
    heading(hud, panel, "first things to do");
    MaybeIndex!uint current = currentGoal(game);
    foreach (index, ref goal; guide.goals.slice()) {
        if (goal.topic == guide.goals.ptr[0].topic) {
            goalRows(hud, game, controls, panel, cast(uint) index, current);
        }
    }
    space(panel);
}

void buildPage(ref Hud hud, ref const Game game, ref const Controls controls, ref Panel panel) {
    if (game.guidePage < guide.pages.length) {
        char[TEXT_CAPACITY] buffer;
        const(GuidePage)* page = &guide.pages.ptr[game.guidePage];
        heading(hud, panel, page.title);
        paragraphs(hud, panel, withKeys(page.text, controls, buffer[]), WHITE);
        if (game.guidePage == FIRST_PAGE) {
            buildGoalRows(hud, game, controls, panel);
        }
    }
}

bool makes(ref const Recipe recipe, Item item) {
    return recipe.made.product == Product.item && recipe.made.item == item;
}

bool takes(ref const Recipe recipe, Item item) {
    uint need = 0;
    while (need < recipe.needed && !item.isAmong(recipe.needs[need].accepted)) {
        need += 1;
    }
    return need < recipe.needed;
}

const(char)[] needsText(ref const Recipe recipe, char[] buffer) {
    size_t length = 0;
    foreach (need; 0 .. recipe.needed) {
        char[NAME_CAPACITY] named;
        const(char)[] label = displayName(recipe.needs[need].label, named[]);
        string separator = "";
        if (need > 0) {
            separator = " and ";
        }
        length += printed(buffer[length .. $], "%.*s%u %.*s", cast(int) separator.length, separator.ptr, recipe.needs[need].count, cast(int) label.length, label.ptr).length;
    }
    return buffer[0 .. length];
}

void recipeRow(ref Hud hud, ref Panel panel, ref const Recipe recipe) {
    char[NAME_CAPACITY] madeBuffer;
    char[NAME_CAPACITY] stationBuffer;
    char[LINE_CAPACITY] needsBuffer;
    char[2 * LINE_CAPACITY] buffer;
    const(char)[] made = rewardTitle(recipe.made, madeBuffer[]);
    const(char)[] at = stationName(recipe.station, stationBuffer[]);
    const(char)[] from = needsText(recipe, needsBuffer[]);
    hud.row(panel, printed(buffer[], "%u %.*s from %.*s, at: %.*s", recipe.yield, cast(int) made.length, made.ptr, cast(int) from.length, from.ptr, cast(int) at.length, at.ptr), WHITE);
}

void ingredientButtons(ref Hud hud, ref const Game game, ref Panel panel, ref const Recipe recipe) {
    foreach (ref need; recipe.needs[0 .. recipe.needed]) {
        if (need.accepted.length > 0) {
            itemButton(hud, game, panel, need.accepted[0]);
        }
    }
}

void blockRows(ref Hud hud, ref Panel panel, Material block) {
    char[LINE_CAPACITY] buffer;
    char[NAME_CAPACITY] named;
    if (unbreakable.has(block)) {
        hud.row(panel, "a block that cannot be broken", DIM);
    } else if (requiredTierOf(block) > 0) {
        const(char)[] tool = toolName(toolFor(requiredTierOf(block)), named[]);
        hud.row(panel, printed(buffer[], "a block; breaking it needs %.*s equipped, or a better one", cast(int) tool.length, tool.ptr), DIM);
    } else {
        hud.row(panel, printed(buffer[], "a block; bare hands break it in %.1f seconds", cast(double) breakSeconds.ptr[block.id]), DIM);
    }
    if (stationOf(block).exists) {
        hud.row(panel, "set it down and use it to see what is made at it", DIM);
    }
}

void buildItemPage(ref Hud hud, ref const Game game, ref Panel panel, Item item) {
    char[NAME_CAPACITY] named;
    heading(hud, panel, itemName(item, named[]));
    if (aboutOf(item).length > 0) {
        hud.row(panel, aboutOf(item), WHITE);
    }
    Material block = placedBlock(item);
    if (block != Material.none) {
        blockRows(hud, panel, block);
    } else if (tierOf(item) > 0) {
        hud.row(panel, "a tool; it works equipped or in your hand", DIM);
    } else {
        hud.row(panel, "not a block: it cannot be set down", DIM);
    }
    space(panel);
    uint made = 0;
    foreach (ref recipe; recipes()) {
        if (makes(recipe, item)) {
            if (made == 0) {
                heading(hud, panel, "made as");
            }
            recipeRow(hud, panel, recipe);
            ingredientButtons(hud, game, panel, recipe);
            made += 1;
        }
    }
    if (made == 0) {
        hud.row(panel, "no recipe makes it; it is found", DIM);
    }
    uint used = 0;
    foreach (ref recipe; recipes()) {
        if (takes(recipe, item)) {
            if (used == 0) {
                space(panel);
                heading(hud, panel, "goes into");
            }
            recipeRow(hud, panel, recipe);
            if (recipe.made.product == Product.item) {
                itemButton(hud, game, panel, recipe.made.item);
            }
            used += 1;
        }
    }
}

void buildGuideScreen(ref Hud hud, ref const Game game, ref const Controls controls, Box area) {
    UiAction closing = {kind: UiKind.close};
    Box content = titled(hud, area, "guide", "close", closing);
    float gap = 3 * hud.padding();
    float listed = content.w * LIST_SHARE;
    Box list = Box(content.x, content.y, listed, content.h);
    Box shown = Box(content.x + listed + gap, content.y, content.w - listed - gap, content.h);
    Panel first = hud.scrollPanel(list, Column.first);
    buildGuideList(hud, game, first);
    hud.closeScroll(first, list, Column.first);
    Panel second = hud.scrollPanel(shown, Column.second);
    if (game.guideItem.exists) {
        buildItemPage(hud, game, second, game.guideItem.value);
    } else {
        buildPage(hud, game, controls, second);
    }
    hud.closeScroll(second, shown, Column.second);
}

void writeGoals(ref const Game game, ref Writer writer) {
    uint count = 0;
    foreach (index; 0 .. cast(uint) guide.goals.length) {
        if (game.goalsDone.has(index)) {
            count += 1;
        }
    }
    writer.put(count);
    foreach (index, ref goal; guide.goals.slice()) {
        if (game.goalsDone.has(cast(uint) index)) {
            writer.putName(goal.name);
        }
    }
}

void readGoals(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        const(char)[] name;
        whole = reader.takeName(name);
        foreach (index, ref goal; guide.goals.slice()) {
            if (whole && goal.name == name) {
                game.goalsDone.set(cast(uint) index);
            }
        }
        taken += 1;
    }
}

immutable Section GOALS = Section(GUIDE_SECTION, &writeGoals, &readGoals);
