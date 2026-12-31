module plugins.journal.journal;

import core.stdc.math : floorf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : lowerOf;
import base.stdio : printed;
import client.sights : sightAt, sightCount;
import common.worldgen.sighting : SightKind;
import common.worldgen.tags : KindTag;
import plugins.controls.input : CLOSE_LABEL, Controls;
import plugins.crafting.crafting : IdSet, Insight, InsightRule, Reward;
import plugins.journal.guide : GuideTables, Quest, TEXT_CAPACITY, currentQuest, followQuest, isQuestOpen, space, withKeys;
import plugins.journal.landing : Earning, earningOf, isFirstEarning, placeCount;
import plugins.journal.notes : Note, describe;
import plugins.screens.hud : Box, CYAN, Column, DIM, GOLD, Hud, LINE_CAPACITY, Panel, WHITE, rgba;
import plugins.screens.names : NAME_CAPACITY, rewardTitle, spanText;
import plugins.screens.ui : UiAction, UiKind;
import plugins.screens.widgets : Folding, actOn, buttonRow, centered, foldRow, foldingOf, frame, heading, titledIn;
import plugins.session.game : Game;

enum uint JOURNAL_COLUMNS = 120;
enum uint NEW_MARK = rgba(255, 160, 40, 255);
enum uint LEAST_SIDE_COLUMNS = 36;
enum string ALL_DONE = "All quests are done.";
enum string NOTHING_NOTICED = "Nothing yet. Look closely at what you mine, what you make and where you stand.";
enum string PLACES_LEFT = "There are more places to reach. Walk to one to add it here.";
enum string NOTHING_SAID = "No messages yet.";

enum Freshness : ubyte {
    seen,
    fresh,
}

struct JournalSeen {
    uint noticed;
    uint reached;
    uint said;
    IdSet quests;
}

struct Journal {
    JournalSeen seen;
    JournalSeen fresh;
    IdSet unfolded;
    IdSet reading;
}

struct TopicCount {
    uint done;
    uint total;
}

struct Earned {
    Reward reward;
    uint at;
}

JournalSeen journalNow(ref const Game game) {
    return JournalSeen(game.noticed.count(), cast(uint) game.reached.length, cast(uint) game.chat.length, game.questsDone);
}

bool hasJournalNews(ref const Game game) {
    return game.noticed.count() > game.journal.seen.noticed || game.reached.length > game.journal.seen.reached;
}

void openedJournal(ref Game game) {
    game.journal.fresh = game.journal.seen;
    game.journal.seen = journalNow(game);
}

void closedJournal(ref Game game) {
    game.journal.seen = journalNow(game);
}

void foldTopic(ref Game game, uint first) {
    game.journal.unfolded.flip(first);
}

void readNotice(ref Game game, uint insight) {
    game.journal.reading.flip(insight);
}

Freshness freshnessOf(bool fresh) {
    if (fresh) {
        return Freshness.fresh;
    } else {
        return Freshness.seen;
    }
}

Maybe!uint glowOf(Freshness freshness) {
    final switch (freshness) {
        case Freshness.seen:
            return Maybe!uint.init;
        case Freshness.fresh:
            return Maybe!uint.of(NEW_MARK);
    }
}

void markedRow(ref Hud hud, ref Panel panel, const(char)[] shown, uint color, Freshness freshness) {
    hud.rowOver(panel, shown, color, glowOf(freshness));
}

uint topicStart(ref const GuideTables guide, uint quest) {
    uint index = 0;
    while (index < quest && guide.quests.ptr[index].topic != guide.quests.ptr[quest].topic) {
        index += 1;
    }
    return index;
}

bool isInTopic(ref const GuideTables guide, uint quest, uint first) {
    return guide.quests.ptr[quest].topic == guide.quests.ptr[first].topic;
}

TopicCount topicCountOf(ref const Game game, uint first) {
    const(GuideTables)* guide = &game.tables.guide;
    TopicCount count;
    foreach (index; first .. cast(uint) guide.quests.length) {
        if ((*guide).isInTopic(index, first)) {
            count.total += 1;
            if (game.questsDone.has(index)) {
                count.done += 1;
            }
        }
    }
    return count;
}

bool isTopicDone(ref const Game game, uint first) {
    TopicCount count = topicCountOf(game, first);
    return count.done == count.total;
}

bool isTopicBegun(ref const Game game, uint first) {
    const(GuideTables)* guide = &game.tables.guide;
    uint index = first;
    while (index < guide.quests.length && !((*guide).isInTopic(index, first) && (game.questsDone.has(index) || isQuestOpen(game, index)))) {
        index += 1;
    }
    return index < guide.quests.length;
}

bool hasFreshQuest(ref const Game game, uint first) {
    const(GuideTables)* guide = &game.tables.guide;
    uint index = first;
    while (index < guide.quests.length && !((*guide).isInTopic(index, first) && isFreshQuest(game, index))) {
        index += 1;
    }
    return index < guide.quests.length;
}

bool isFreshQuest(ref const Game game, uint quest) {
    return game.questsDone.has(quest) && !game.journal.fresh.quests.has(quest);
}

void doneRows(ref Hud hud, ref const Game game, ref Panel panel, uint first) {
    const(GuideTables)* guide = &game.tables.guide;
    foreach (index; first .. cast(uint) guide.quests.length) {
        if ((*guide).isInTopic(index, first) && game.questsDone.has(index)) {
            markedRow(hud, panel, guide.quests.ptr[index].title, DIM, freshnessOf(isFreshQuest(game, index)));
        }
    }
}

void markedFold(ref Hud hud, ref Panel panel, const(char)[] title, Folding folding, UiAction turning, Freshness freshness) {
    float top = panel.y;
    foldRow(hud, panel, title, folding, turning);
    if (glowOf(freshness).exists && panel.y > top) {
        hud.rect(panel.x - hud.padding(), top, 2 * hud.scale, panel.row, glowOf(freshness).value);
    }
}

void doneFold(ref Hud hud, ref const Game game, ref Panel panel, uint first, const(char)[] title) {
    markedFold(hud, panel, title, foldingOf(game.journal.unfolded.has(first)), actOn(&foldTopic, first), freshnessOf(hasFreshQuest(game, first)));
    if (game.journal.unfolded.has(first)) {
        doneRows(hud, game, panel, first);
    }
}

void countedHeading(ref Hud hud, ref Panel panel, const(char)[] title, uint done, uint total) {
    char[LINE_CAPACITY] buffer;
    heading(hud, panel, printed(buffer[], "%.*s: %u of %u", cast(int) title.length, title.ptr, done, total));
}

void openTopicRows(ref Hud hud, ref const Game game, ref const Controls controls, ref Panel panel, uint first, MaybeIndex!uint current) {
    const(GuideTables)* guide = &game.tables.guide;
    TopicCount count = topicCountOf(game, first);
    countedHeading(hud, panel, guide.topics.ptr[guide.quests.ptr[first].topic.id], count.done, count.total);
    if (current.exists && (*guide).topicStart(current.value) == first) {
        char[TEXT_CAPACITY] buffer;
        char[LINE_CAPACITY] line;
        const(Quest)* quest = &guide.quests.ptr[current.value];
        hud.row(panel, printed(line[], "Current quest: %.*s", cast(int) quest.title.length, quest.title.ptr), CYAN);
        hud.row(panel, withKeys(quest.text, controls, buffer[]), WHITE);
        space(panel);
    }
    uint later = 0;
    foreach (index; first .. cast(uint) guide.quests.length) {
        if ((*guide).isInTopic(index, first) && !game.questsDone.has(index) && current != MaybeIndex!uint.of(index)) {
            if (isQuestOpen(game, index)) {
                buttonRow(hud, panel, guide.quests.ptr[index].title, Maybe!UiAction.of(actOn(&followQuest, index)));
            } else {
                later += 1;
            }
        }
    }
    char[LINE_CAPACITY] counted;
    if (later > 0) {
        hud.row(panel, printed(counted[], "%u more later", later), DIM);
    }
    if (count.done > 0) {
        doneFold(hud, game, panel, first, printed(counted[], "Done: %u", count.done));
    }
    space(panel);
}

void foldedTopicRows(ref Hud hud, ref const Game game, ref Panel panel, uint first) {
    char[LINE_CAPACITY] buffer;
    TopicCount count = topicCountOf(game, first);
    const(char)[] topic = game.tables.guide.topics.ptr[game.tables.guide.quests.ptr[first].topic.id];
    doneFold(hud, game, panel, first, printed(buffer[], "%.*s: %u of %u", cast(int) topic.length, topic.ptr, count.done, count.total));
}

void questRows(ref Hud hud, ref const Game game, ref const Controls controls, ref Panel panel) {
    const(GuideTables)* guide = &game.tables.guide;
    MaybeIndex!uint current = currentQuest(game);
    if (current.exists) {
        openTopicRows(hud, game, controls, panel, (*guide).topicStart(current.value), current);
    } else {
        hud.row(panel, ALL_DONE, GOLD);
        space(panel);
    }
    uint waiting = 0;
    foreach (first; 0 .. cast(uint) guide.quests.length) {
        if ((*guide).topicStart(first) == first && !isTopicDone(game, first) && !(current.exists && (*guide).topicStart(current.value) == first)) {
            if (isTopicBegun(game, first)) {
                openTopicRows(hud, game, controls, panel, first, current);
            } else {
                waiting += 1;
            }
        }
    }
    if (waiting > 0) {
        char[LINE_CAPACITY] counted;
        hud.row(panel, printed(counted[], "Topics that open later: %u", waiting), DIM);
        space(panel);
    }
    foreach (first; 0 .. cast(uint) guide.quests.length) {
        if ((*guide).topicStart(first) == first && isTopicDone(game, first)) {
            foldedTopicRows(hud, game, panel, first);
        }
    }
}

void noticedRows(ref Hud hud, ref const Game game, ref Panel panel) {
    const(InsightRule)[] insights = game.crafting.insights.slice();
    const(Insight)[] order = game.noticed.slice();
    countedHeading(hud, panel, "Noticed", game.noticed.count(), cast(uint) insights.length);
    if (order.length == 0) {
        hud.row(panel, NOTHING_NOTICED, WHITE);
    }
    size_t at = order.length;
    while (at > 0) {
        at -= 1;
        Freshness freshness = freshnessOf(at >= game.journal.fresh.noticed);
        uint insight = order[at].id;
        markedFold(hud, panel, insights[insight].title, foldingOf(game.journal.reading.has(insight)), actOn(&readNotice, insight), freshness);
        if (game.journal.reading.has(insight)) {
            markedRow(hud, panel, insights[insight].notice, WHITE, freshness);
        }
    }
}

bool isEarnedBy(ref const Game game, uint insight, Reward reward) {
    const(InsightRule)* rule = &game.crafting.insights.ptr[insight];
    return rule.earns.exists && rule.earns.value == reward;
}

MaybeIndex!uint earnedAt(ref const Game game, Reward reward) {
    const(Insight)[] order = game.noticed.slice();
    uint needed = earningOf(game, reward).needed;
    uint done = 0;
    uint at = 0;
    while (at < order.length && done < needed) {
        if (game.isEarnedBy(order[at].id, reward)) {
            done += 1;
        }
        at += 1;
    }
    if (needed > 0 && done == needed) {
        return MaybeIndex!uint.of(at - 1);
    } else {
        return MaybeIndex!uint.init;
    }
}

void earnedRows(ref Hud hud, ref const Game game, ref Panel panel) {
    Array!Earned earned;
    uint rewards = 0;
    foreach (index, ref rule; game.crafting.insights.slice()) {
        if (rule.earns.exists && game.isFirstEarning(cast(uint) index)) {
            rewards += 1;
            MaybeIndex!uint at = earnedAt(game, rule.earns.value);
            if (at.exists) {
                size_t place = earned.length;
                earned.append(Earned(rule.earns.value, at.value));
                while (place > 0 && earned.ptr[place - 1].at < at.value) {
                    earned.ptr[place] = earned.ptr[place - 1];
                    place -= 1;
                }
                earned.ptr[place] = Earned(rule.earns.value, at.value);
            }
        }
    }
    if (rewards > 0) {
        countedHeading(hud, panel, "Upgrades from noticing things", cast(uint) earned.length, rewards);
        foreach (ref one; earned.slice()) {
            markedRow(hud, panel, rewardTitle(game, one.reward), GOLD, freshnessOf(one.at >= game.journal.fresh.noticed));
        }
        foreach (index, ref rule; game.crafting.insights.slice()) {
            if (rule.earns.exists && game.isFirstEarning(cast(uint) index) && !earnedAt(game, rule.earns.value).exists) {
                char[LINE_CAPACITY] buffer;
                Earning earning = earningOf(game, rule.earns.value);
                const(char)[] title = rewardTitle(game, rule.earns.value);
                hud.row(panel, printed(buffer[], "%.*s: noticed %u of %u", cast(int) title.length, title.ptr, earning.done, earning.needed), WHITE);
            }
        }
    }
    earned.release();
}

MaybeIndex!uint sightOfGround(ref const Game game, KindTag tag) {
    uint index = 0;
    while (index < sightCount(game.world.graph) && !(sightAt(game.world.graph, index).kind == SightKind.ground && sightAt(game.world.graph, index).ground == tag)) {
        index += 1;
    }
    return MaybeIndex!uint.within(index, sightCount(game.world.graph));
}

void reachedRows(ref Hud hud, ref const Game game, ref Panel panel) {
    if (placeCount(game) > 0) {
        space(panel);
        countedHeading(hud, panel, "Places reached", cast(uint) game.reached.length, placeCount(game));
        size_t at = game.reached.length;
        while (at > 0) {
            at -= 1;
            MaybeIndex!uint sight = sightOfGround(game, game.reached.ptr[at]);
            if (sight.exists) {
                markedRow(hud, panel, sightAt(game.world.graph, sight.value).title, GOLD, freshnessOf(at >= game.journal.fresh.reached));
            }
        }
        if (game.reached.length < placeCount(game)) {
            hud.row(panel, PLACES_LEFT, DIM);
        }
    }
}

void messageRows(ref Hud hud, ref const Game game, ref Panel panel) {
    char[LINE_CAPACITY] counted;
    heading(hud, panel, printed(counted[], "Messages: %zu", game.chat.length));
    if (game.chat.length == 0) {
        hud.row(panel, NOTHING_SAID, DIM);
    }
    size_t index = game.chat.length;
    while (index > 0) {
        index -= 1;
        char[LINE_CAPACITY] said;
        char[LINE_CAPACITY] buffer;
        const(Note)* note = &game.chat.ptr[index];
        char[NAME_CAPACITY] clock;
        const(char)[] at = spanText(note.at, clock[]);
        const(char)[] text = describe(game, *note, said[]);
        markedRow(hud, panel, printed(buffer[], "%.*s: %.*s", cast(int) at.length, at.ptr, cast(int) text.length, text.ptr), WHITE, freshnessOf(index >= game.journal.fresh.said));
    }
}

void progressRows(ref Hud hud, ref const Game game, ref Panel panel) {
    noticedRows(hud, game, panel);
    space(panel);
    earnedRows(hud, game, panel);
    reachedRows(hud, game, panel);
    space(panel);
    messageRows(hud, game, panel);
}

bool isNarrow(ref const Hud hud, Box content) {
    return content.w < 2 * hud.columns(LEAST_SIDE_COLUMNS) + 3 * hud.padding();
}

void buildJournal(ref Hud hud, ref const Game game, ref const Controls controls, Box area) {
    float pad = hud.padding();
    UiAction closing = {kind: UiKind.close};
    Box box = centered(area, lowerOf(area.w, hud.columns(JOURNAL_COLUMNS) + 2 * pad), area.h);
    frame(hud, box);
    Box content = titledIn(hud, box, "Journal", CLOSE_LABEL, closing);
    if (isNarrow(hud, content)) {
        Panel panel = hud.scrollPanel(content, Column.first);
        questRows(hud, game, controls, panel);
        space(panel);
        progressRows(hud, game, panel);
        hud.closeScroll(panel, content, Column.first);
    } else {
        float gap = 3 * pad;
        float half = floorf((content.w - gap) / 2);
        Box left = Box(content.x, content.y, half, content.h);
        Box right = Box(content.x + half + gap, content.y, content.w - half - gap, content.h);
        Panel first = hud.scrollPanel(left, Column.first);
        questRows(hud, game, controls, first);
        hud.closeScroll(first, left, Column.first);
        Panel second = hud.scrollPanel(right, Column.second);
        progressRows(hud, game, second);
        hud.closeScroll(second, right, Column.second);
    }
}
