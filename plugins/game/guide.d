module plugins.game.guide;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.names : ENUM_NAMES;
import base.numbers : higherOf;
import base.stdio : printed;
import base.units : Time;
import common.content.graph : ContentGraph, targetOf;
import common.material : has;
import contract.content : ContentRef;
import contract.material : Material;
import plugins.crafting.crafting : Product, Recipe, nodeRef, stationOf;
import plugins.crafting.inventory : Inventory, isAmong;
import plugins.crafting.items : Item, ItemKind, itemOf, itemOfNode, placedBlock;
import plugins.game.around : BlockSpot;
import plugins.game.bindings : Bound, Extra, Rules, boundNamed;
import plugins.game.game : Game, System;
import plugins.game.hud : Anchor, Box, Column, DIM, GOLD, Hud, LINE_CAPACITY, Panel, WHITE;
import plugins.game.input : CAP_CAPACITY, CAP_CLOSES, CAP_OPENS, CLOSE_LABEL, Controls, keyCap;
import plugins.game.mining : MiningRules, requiredTierOf, tierOf, toolFor;
import plugins.game.names : NAME_CAPACITY, displayName, itemName, rewardTitle, stationName, toolName;
import plugins.game.save : Reader, Remap, Section, Writer, putName, takeName;
import plugins.game.turning : restingForm;
import plugins.game.ui : Screen, UiAction, UiKind;
import plugins.game.widgets : ChoiceMark, actOn, heading, markOf, titled;

enum string GUIDE_PAGE_KIND = "guide-page";
enum string QUEST_KIND = "quest";
enum char PARAGRAPH_END = '|';
enum char KEY_OPENS = '{';
enum char KEY_CLOSES = '}';
enum char FIXED_KEY_OPENS = '[';
enum char FIXED_KEY_CLOSES = ']';
enum size_t TEXT_CAPACITY = 1280;
enum float LIST_SHARE = 0.3f;
enum uint LIST_COLUMNS = 26;
enum uint QUEST_COLUMNS = 36;

struct GuidePage {
    const(char)[] title;
    const(char)[] text;
    const(char)[] topic;
    uint section;
    const(char)[] sectionTitle;
}

enum GuideShows : ubyte {
    page,
    item,
    quest,
}

struct GuideShown {
    GuideShows kind;
    uint id;
}

struct Quest {
    const(char)[] name;
    const(char)[] title;
    const(char)[] text;
    const(char)[] opened;
    const(char)[] topic;
    Item made;
    Material placed;
    uint firstBroken;
    uint brokenCount;
    uint firstAfter;
    uint afterCount;
    Cloning cloning;
    Material used;
    Maybe!Deed deed;
}

enum Cloning : ubyte {
    unneeded,
    needed,
}

enum Deed : ubyte {
    tagged,
}

struct GuideTables {
    Array!GuidePage pages;
    Array!Quest quests;
    Array!Item broken;
    Array!uint afters;
    Array!(const(char)[]) abouts;
}

void buildGuide(ref ContentGraph graph, ref GuideTables guide) {
    Array!uint questNodes;
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        ContentRef at = nodeRef(node);
        if (graph.isKind(node, GUIDE_PAGE_KIND)) {
            uint section = targetOf(graph, node, "section").value;
            addPage(guide, GuidePage(graph.textAt(at, "title"), graph.textAt(at, "text"), graph.textAt(at, "topic"), section, graph.textAt(nodeRef(section), "title")));
        } else if (graph.isKind(node, QUEST_KIND)) {
            buildQuest(graph, node, guide);
            questNodes.append(node);
        }
    }
    foreach (index, node; questNodes.slice()) {
        Quest* quest = &guide.quests.ptr[index];
        quest.firstAfter = cast(uint) guide.afters.length;
        foreach (edge; graph.edgesFrom(node)) {
            foreach (other, before; questNodes.slice()) {
                if (graph.isEdgeKind(edge, "after") && graph.edges.ptr[edge].to == before) {
                    guide.afters.append(cast(uint) other);
                }
            }
        }
        quest.afterCount = cast(uint) guide.afters.length - quest.firstAfter;
    }
    questNodes.release();
    buildAbouts(graph, guide);
}

void addPage(ref GuideTables guide, GuidePage page) {
    size_t at = guide.pages.length;
    guide.pages.append(page);
    while (at > 0 && page.section < guide.pages.ptr[at - 1].section) {
        guide.pages.ptr[at] = guide.pages.ptr[at - 1];
        at -= 1;
    }
    guide.pages.ptr[at] = page;
}

void buildQuest(ref ContentGraph graph, uint node, ref GuideTables guide) {
    ContentRef at = nodeRef(node);
    Quest quest = Quest(graph.nameOf(node), graph.textAt(at, "title"), graph.textAt(at, "text"), graph.textAt(at, "opened"), graph.textAt(at, "topic"));
    if (graph.number(at, "cloned") != 0) {
        quest.cloning = Cloning.needed;
    }
    MaybeIndex!uint made = targetOf(graph, node, "made");
    if (made.exists) {
        quest.made = itemOfNode(graph, made.value).value;
    }
    MaybeIndex!uint placed = targetOf(graph, node, "placed");
    if (placed.exists) {
        quest.placed = itemOfNode(graph, placed.value).value.block;
    }
    MaybeIndex!uint used = targetOf(graph, node, "used");
    if (used.exists) {
        quest.used = itemOfNode(graph, used.value).value.block;
    }
    if (graph.number(at, "tagged") != 0) {
        quest.deed = Maybe!Deed.of(Deed.tagged);
    }
    quest.firstBroken = cast(uint) guide.broken.length;
    MaybeIndex!uint broke = targetOf(graph, node, "broke");
    if (broke.exists) {
        Maybe!Item single = itemOfNode(graph, broke.value);
        if (single.exists) {
            guide.broken.append(single.value);
        } else {
            foreach (edge; graph.edgesFrom(broke.value)) {
                Maybe!Item member = itemOfNode(graph, graph.edges.ptr[edge].to);
                if (graph.isEdgeKind(edge, "member") && member.exists) {
                    guide.broken.append(member.value);
                }
            }
        }
    }
    quest.brokenCount = cast(uint) guide.broken.length - quest.firstBroken;
    guide.quests.append(quest);
}

void buildAbouts(ref ContentGraph graph, ref GuideTables guide) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        Maybe!Item item = itemOfNode(graph, node);
        if (item.exists) {
            while (guide.abouts.length <= item.value.id) {
                guide.abouts.append(null);
            }
            guide.abouts.ptr[item.value.id] = graph.textAt(nodeRef(node), "about");
        }
    }
}

const(char)[] aboutOf(ref const GuideTables guide, Item item) {
    if (item.id < guide.abouts.length) {
        return guide.abouts.ptr[item.id];
    } else {
        return null;
    }
}

const(Item)[] brokenFor(ref const GuideTables guide, ref const Quest quest) {
    return guide.broken.slice()[quest.firstBroken .. quest.firstBroken + quest.brokenCount];
}

void reach(ref Game game, uint quest) {
    if (!game.questsDone.has(quest)) {
        char[LINE_CAPACITY] buffer;
        const(char)[] title = game.tables.guide.quests.ptr[quest].title;
        game.questsDone.set(quest);
        game.write(0, printed(buffer[], "Quest done: %.*s.", cast(int) title.length, title.ptr));
    }
}

void noticeMade(ref Game game, Item item) {
    foreach (index, ref quest; game.tables.guide.quests.slice()) {
        if (quest.made.kind != ItemKind.nothing && quest.made == item) {
            reach(game, cast(uint) index);
        }
    }
}

void noticeHeld(ref Game game, Time) {
    if (game.rules == Rules.survival) {
        foreach (ref stack; game.inventory.slots) {
            if (!stack.isEmpty) {
                noticeMade(game, stack.item);
                noticeGot(game, stack.item);
            }
        }
    }
}

void noticeGot(ref Game game, Item item) {
    foreach (index, ref quest; game.tables.guide.quests.slice()) {
        if (item.isAmong(game.tables.guide.brokenFor(quest))) {
            reach(game, cast(uint) index);
        }
    }
}

void noticeBroke(ref Game game, ref Inventory, BlockSpot, Material material) {
    noticeGot(game, itemOf(material));
}

void noticePlaced(ref Game game, BlockSpot, Material material) {
    foreach (index, ref quest; game.tables.guide.quests.slice()) {
        if (quest.placed != Material.none && quest.placed == material) {
            reach(game, cast(uint) index);
        }
    }
}

void noticeUsed(ref Game game, Material material) {
    foreach (index, ref quest; game.tables.guide.quests.slice()) {
        if (quest.used != Material.none && quest.used == material) {
            reach(game, cast(uint) index);
        }
    }
}

void noticeDeed(ref Game game, Deed deed) {
    foreach (index, ref quest; game.tables.guide.quests.slice()) {
        if (quest.deed.exists && quest.deed.value == deed) {
            reach(game, cast(uint) index);
        }
    }
}

void noticeCloned(ref Game game) {
    foreach (index, ref quest; game.tables.guide.quests.slice()) {
        if (quest.cloning == Cloning.needed) {
            reach(game, cast(uint) index);
        }
    }
}

void noticeOpened(ref Game game, Screen screen) {
    foreach (index, ref quest; game.tables.guide.quests.slice()) {
        if (quest.opened.length > 0 && quest.opened == ENUM_NAMES!Screen[screen]) {
            reach(game, cast(uint) index);
        }
    }
}

bool isQuestOpen(ref const Game game, uint quest) {
    const(GuideTables)* guide = &game.tables.guide;
    const(uint)[] afters = guide.afters.slice()[guide.quests.ptr[quest].firstAfter .. guide.quests.ptr[quest].firstAfter + guide.quests.ptr[quest].afterCount];
    size_t met = 0;
    while (met < afters.length && game.questsDone.has(afters[met])) {
        met += 1;
    }
    return !game.questsDone.has(quest) && met == afters.length;
}

void followQuest(ref Game game, uint quest) {
    game.followed = MaybeIndex!uint.of(quest);
    game.guideShown = GuideShown(GuideShows.quest, quest);
}

MaybeIndex!uint currentQuest(ref const Game game) {
    const(GuideTables)* guide = &game.tables.guide;
    uint index = 0;
    while (index < guide.quests.length && !isQuestOpen(game, index)) {
        index += 1;
    }
    if (game.followed.exists && isQuestOpen(game, game.followed.value)) {
        return game.followed;
    } else if (index < guide.quests.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

const(char)[] withKeys(const(char)[] text, ref const Controls controls, const(Extra)[] extras, char[] buffer) {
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
            bound = boundNamed(extras, text[index + 1 .. close]);
        }
        if (bound.exists && length + CAP_CAPACITY <= buffer.length) {
            length += keyCap(controls.bindings.keys[bound.value.id].slice(), buffer[length .. $]).length;
            index = close + 1;
        } else if (text[index] == FIXED_KEY_OPENS) {
            buffer[length] = CAP_OPENS;
            length += 1;
            index += 1;
        } else if (text[index] == FIXED_KEY_CLOSES) {
            buffer[length] = CAP_CLOSES;
            length += 1;
            index += 1;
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

void buildQuestPanel(ref Hud hud, ref const Game game, ref const Controls controls) {
    MaybeIndex!uint current = currentQuest(game);
    if (current.exists && game.rules == Rules.survival) {
        char[TEXT_CAPACITY] buffer;
        char[LINE_CAPACITY] hinted;
        const(Quest)* quest = &game.tables.guide.quests.ptr[current.value];
        const(char)[] text = withKeys(quest.text, controls, game.linkage.extras, buffer[]);
        uint others = 0;
        foreach (index; 0 .. cast(uint) game.tables.guide.quests.length) {
            if (isQuestOpen(game, index)) {
                others += 1;
            }
        }
        const(char)[] hint = withKeys("Press {guide} for the guide.", controls, game.linkage.extras, hinted[]);
        if (others > 1) {
            char[LINE_CAPACITY] counted;
            hint = withKeys(printed(counted[], "Press {guide} for the guide and other quests (%u).", others - 1), controls, game.linkage.extras, hinted[]);
        }
        float wide = hud.panelWidth(hud.columns(QUEST_COLUMNS));
        Panel panel = hud.openPanel(Anchor.topLeft, hud.columns(QUEST_COLUMNS), hud.linesIn(quest.title, wide) + hud.linesIn(text, wide) + hud.linesIn(hint, wide));
        hud.row(panel, quest.title, GOLD);
        hud.row(panel, text, WHITE);
        hud.row(panel, hint, DIM);
    }
}

void showPage(ref Game game, uint page) {
    game.guideShown = GuideShown(GuideShows.page, page);
}

void showItem(ref Game game, uint id) {
    game.guideShown = GuideShown(GuideShows.item, id);
}

void pageButton(ref Hud hud, ref Panel panel, const(char)[] title, UiAction action, ChoiceMark mark) {
    if (panel.takes(1)) {
        Box box = Box(panel.x, panel.y, panel.width, panel.row - hud.scale);
        hud.button(box, title, Maybe!UiAction.of(action));
        if (mark == ChoiceMark.chosen) {
            hud.outline(box, 2 * hud.scale, GOLD);
        }
        panel.advance();
    }
}

void itemButton(ref Hud hud, ref const Game game, ref Panel panel, Item item) {
    char[NAME_CAPACITY] named;
    pageButton(hud, panel, itemName(game, item, named[]), actOn(&showItem, item.id), markOf(game.guideShown == GuideShown(GuideShows.item, item.id)));
}

bool isFirstOf(ref const Game game, size_t slot) {
    size_t index = 0;
    while (index < slot && (game.inventory.slots[index].isEmpty || game.inventory.slots[index].item != game.inventory.slots[slot].item)) {
        index += 1;
    }
    return index == slot;
}

void buildGuideList(ref Hud hud, ref const Game game, ref Panel panel) {
    if (game.aim.material != Material.none) {
        heading(hud, panel, "In front of you");
        itemButton(hud, game, panel, itemOf(game.tables.turning.restingForm(game.aim.material)));
    }
    if (game.rules == Rules.survival && currentQuest(game).exists) {
        heading(hud, panel, "Quests");
        foreach (index, ref quest; game.tables.guide.quests.slice()) {
            if (isQuestOpen(game, cast(uint) index)) {
                pageButton(hud, panel, quest.title, actOn(&followQuest, cast(uint) index), markOf(game.guideShown == GuideShown(GuideShows.quest, cast(uint) index)));
            }
        }
    }
    foreach (index, ref page; game.tables.guide.pages.slice()) {
        if (index == 0 || page.section != game.tables.guide.pages.ptr[index - 1].section) {
            heading(hud, panel, page.sectionTitle);
        }
        pageButton(hud, panel, page.title, actOn(&showPage, cast(uint) index), markOf(game.guideShown == GuideShown(GuideShows.page, cast(uint) index)));
    }
    heading(hud, panel, "Your items");
    foreach (slot, ref stack; game.inventory.slots) {
        if (!stack.isEmpty && isFirstOf(game, slot)) {
            itemButton(hud, game, panel, stack.item);
        }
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

void buildPage(ref Hud hud, ref const Game game, ref const Controls controls, ref Panel panel, const(char)[] title, const(char)[] text) {
    char[TEXT_CAPACITY] buffer;
    heading(hud, panel, title);
    paragraphs(hud, panel, withKeys(text, controls, game.linkage.extras, buffer[]), WHITE);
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
            separator = " + ";
        }
        length += printed(buffer[length .. $], "%.*s%u %.*s", cast(int) separator.length, separator.ptr, recipe.needs[need].count, cast(int) label.length, label.ptr).length;
    }
    return buffer[0 .. length];
}

void recipeRow(ref Hud hud, ref const Game game, ref Panel panel, ref const Recipe recipe) {
    char[NAME_CAPACITY] madeBuffer;
    char[NAME_CAPACITY] stationBuffer;
    char[LINE_CAPACITY] needsBuffer;
    char[2 * LINE_CAPACITY] buffer;
    const(char)[] made = rewardTitle(game, recipe.made, madeBuffer[]);
    const(char)[] at = stationName(game, recipe.station, stationBuffer[]);
    const(char)[] from = needsText(recipe, needsBuffer[]);
    hud.row(panel, printed(buffer[], "%.*s: %.*s -> %u %.*s", cast(int) at.length, at.ptr, cast(int) from.length, from.ptr, recipe.yield, cast(int) made.length, made.ptr), WHITE);
}

void ingredientButtons(ref Hud hud, ref const Game game, ref Panel panel, ref const Recipe recipe) {
    foreach (ref need; recipe.needs[0 .. recipe.needed]) {
        if (need.accepted.length > 0) {
            itemButton(hud, game, panel, need.accepted[0]);
        }
    }
}

void blockRows(ref Hud hud, ref const Game game, ref Panel panel, Material block) {
    const(MiningRules)* mining = &game.tables.mining;
    char[LINE_CAPACITY] buffer;
    char[NAME_CAPACITY] named;
    if (mining.unbreakable.has(block)) {
        hud.row(panel, "This block cannot be broken.", DIM);
    } else if ((*mining).requiredTierOf(block) > 0) {
        const(char)[] tool = toolName(game, (*mining).toolFor((*mining).requiredTierOf(block)), named[]);
        hud.row(panel, printed(buffer[], "You need %.*s or better to break it.", cast(int) tool.length, tool.ptr), DIM);
    } else {
        hud.row(panel, printed(buffer[], "Bare hands break it in %.1f s.", cast(double) mining.breakSeconds.ptr[block.id]), DIM);
    }
    if (game.crafting.stationOf(block).exists) {
        hud.row(panel, "Place it, then use it to see its recipes.", DIM);
    }
}

void buildItemPage(ref Hud hud, ref const Game game, ref Panel panel, Item item) {
    char[NAME_CAPACITY] named;
    heading(hud, panel, itemName(game, item, named[]));
    if (game.tables.guide.aboutOf(item).length > 0) {
        hud.row(panel, game.tables.guide.aboutOf(item), WHITE);
    }
    Material block = placedBlock(item);
    if (block != Material.none) {
        blockRows(hud, game, panel, block);
    } else if (game.tables.mining.tierOf(item) > 0) {
        hud.row(panel, "This is a tool. It works in the tool slot or in your hand.", DIM);
    } else {
        hud.row(panel, "This item cannot be placed.", DIM);
    }
    space(panel);
    uint made = 0;
    foreach (ref recipe; game.crafting.recipes.slice()) {
        if (makes(recipe, item)) {
            if (made == 0) {
                heading(hud, panel, "How to make it");
            }
            recipeRow(hud, game, panel, recipe);
            ingredientButtons(hud, game, panel, recipe);
            made += 1;
        }
    }
    if (made == 0) {
        hud.row(panel, "It cannot be crafted. You have to find it.", DIM);
    }
    uint used = 0;
    foreach (ref recipe; game.crafting.recipes.slice()) {
        if (takes(recipe, item)) {
            if (used == 0) {
                space(panel);
                heading(hud, panel, "Used to make");
            }
            recipeRow(hud, game, panel, recipe);
            if (recipe.made.product == Product.item) {
                itemButton(hud, game, panel, recipe.made.item);
            }
            used += 1;
        }
    }
}

void buildGuideScreen(ref Hud hud, ref const Game game, ref const Controls controls, Box area) {
    UiAction closing = {kind: UiKind.close};
    Box content = titled(hud, area, "Guide", CLOSE_LABEL, closing);
    float gap = 3 * hud.padding();
    float listed = higherOf(content.w * LIST_SHARE, hud.columns(LIST_COLUMNS));
    Box list = Box(content.x, content.y, listed, content.h);
    Box shown = Box(content.x + listed + gap, content.y, content.w - listed - gap, content.h);
    Panel first = hud.scrollPanel(list, Column.first);
    buildGuideList(hud, game, first);
    hud.closeScroll(first, list, Column.first);
    Panel second = hud.scrollPanel(shown, Column.second);
    uint id = game.guideShown.id;
    final switch (game.guideShown.kind) {
        case GuideShows.page:
            buildPage(hud, game, controls, second, game.tables.guide.pages.ptr[id].title, game.tables.guide.pages.ptr[id].text);
            break;
        case GuideShows.item:
            buildItemPage(hud, game, second, Item(cast(ushort) id));
            break;
        case GuideShows.quest:
            buildPage(hud, game, controls, second, game.tables.guide.quests.ptr[id].title, game.tables.guide.quests.ptr[id].text);
            break;
    }
    hud.closeScroll(second, shown, Column.second);
}

void writeQuests(ref const Game game, ref Writer writer) {
    const(GuideTables)* guide = &game.tables.guide;
    uint count = 0;
    foreach (index; 0 .. cast(uint) guide.quests.length) {
        if (game.questsDone.has(index)) {
            count += 1;
        }
    }
    writer.put(count);
    foreach (index, ref quest; guide.quests.slice()) {
        if (game.questsDone.has(cast(uint) index)) {
            writer.putName(quest.name);
        }
    }
    const(char)[] followed = "";
    if (game.followed.exists) {
        followed = guide.quests.ptr[game.followed.value].name;
    }
    writer.putName(followed);
}

void readQuests(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        const(char)[] name;
        whole = reader.takeName(name);
        foreach (index, ref quest; game.tables.guide.quests.slice()) {
            if (whole && quest.name == name) {
                game.questsDone.set(cast(uint) index);
            }
        }
        taken += 1;
    }
    const(char)[] followed;
    whole = whole && reader.takeName(followed);
    foreach (index, ref quest; game.tables.guide.quests.slice()) {
        if (whole && quest.name == followed) {
            game.followed = MaybeIndex!uint.of(cast(uint) index);
        }
    }
}

immutable System QUESTS_SYSTEM = {step: &noticeHeld, broke: &noticeBroke, placed: &noticePlaced};
immutable Section QUESTS = Section("game:quests",&writeQuests, &readQuests);
