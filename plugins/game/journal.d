module plugins.game.journal;

import core.stdc.math : floorf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : lowerOf;
import base.stdio : printed;
import client.sights : sightAt, sightCount;
import contract.sights : SightKind;
import contract.tags : KindTag;
import plugins.crafting.crafting : IdSet, Insight, InsightRule, Reward;
import plugins.game.game : Game;
import plugins.game.guide : Goal, GuideTables, TEXT_CAPACITY, currentGoal, followGoal, isGoalOpen, space, withKeys;
import plugins.game.hud : Box, CYAN, Column, DIM, GOLD, Hud, LINE_CAPACITY, Panel, WHITE, rgba;
import plugins.game.input : CLOSE_LABEL, Controls;
import plugins.game.landing : Earning, earningOf, isFirstEarning, placeCount;
import plugins.game.names : NAME_CAPACITY, rewardTitle;
import plugins.game.notes : Note, describe;
import plugins.game.ui : UiAction, UiKind;
import plugins.game.widgets : FOLDED_SIGN, UNFOLDED_SIGN, actOn, buttonRow, centered, frame, heading, titledIn;

enum uint JOURNAL_COLUMNS = 120;
enum uint NEW_MARK = rgba(255, 160, 40, 255);
enum uint LEAST_SIDE_COLUMNS = 36;
enum uint SECONDS_PER_MINUTE_WHOLE = 60;
enum string ALL_DONE = "All quests are done.";
enum string NOTHING_NOTICED = "Nothing yet. Look closely at what you mine, what you make and where you stand.";
enum string PLACES_LEFT = "There are more places to find. Walk to one to add it here.";
enum string NOTHING_SAID = "No messages yet.";

enum Freshness : ubyte {
    seen,
    fresh,
}

struct JournalSeen {
    uint noticed;
    uint reached;
    uint said;
    IdSet goals;
}

struct Journal {
    JournalSeen seen;
    JournalSeen fresh;
    IdSet unfolded;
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
    return JournalSeen(game.noticed.count(), cast(uint) game.reached.length, cast(uint) game.chat.length, game.goalsDone);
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

uint topicStart(ref const GuideTables guide, uint goal) {
    uint index = 0;
    while (index < goal && guide.goals.ptr[index].topic != guide.goals.ptr[goal].topic) {
        index += 1;
    }
    return index;
}

bool isInTopic(ref const GuideTables guide, uint goal, uint first) {
    return guide.goals.ptr[goal].topic == guide.goals.ptr[first].topic;
}

TopicCount topicCountOf(ref const Game game, uint first) {
    const(GuideTables)* guide = &game.tables.guide;
    TopicCount count;
    foreach (index; first .. cast(uint) guide.goals.length) {
        if ((*guide).isInTopic(index, first)) {
            count.total += 1;
            if (game.goalsDone.has(index)) {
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

bool hasFreshGoal(ref const Game game, uint first) {
    const(GuideTables)* guide = &game.tables.guide;
    uint index = first;
    while (index < guide.goals.length && !((*guide).isInTopic(index, first) && isFreshGoal(game, index))) {
        index += 1;
    }
    return index < guide.goals.length;
}

bool isFreshGoal(ref const Game game, uint goal) {
    return game.goalsDone.has(goal) && !game.journal.fresh.goals.has(goal);
}

void doneRows(ref Hud hud, ref const Game game, ref Panel panel, uint first) {
    const(GuideTables)* guide = &game.tables.guide;
    foreach (index; first .. cast(uint) guide.goals.length) {
        if ((*guide).isInTopic(index, first) && game.goalsDone.has(index)) {
            char[LINE_CAPACITY] line;
            const(char)[] title = guide.goals.ptr[index].title;
            markedRow(hud, panel, printed(line[], "Quest done: %.*s", cast(int) title.length, title.ptr), DIM, freshnessOf(isFreshGoal(game, index)));
        }
    }
}

void countedHeading(ref Hud hud, ref Panel panel, const(char)[] title, uint done, uint total) {
    char[LINE_CAPACITY] buffer;
    heading(hud, panel, printed(buffer[], "%.*s: %u of %u", cast(int) title.length, title.ptr, done, total));
}

void openTopicRows(ref Hud hud, ref const Game game, ref const Controls controls, ref Panel panel, uint first, MaybeIndex!uint current) {
    const(GuideTables)* guide = &game.tables.guide;
    TopicCount count = topicCountOf(game, first);
    countedHeading(hud, panel, guide.goals.ptr[first].topic, count.done, count.total);
    if (current.exists && (*guide).topicStart(current.value) == first) {
        char[TEXT_CAPACITY] buffer;
        char[LINE_CAPACITY] line;
        const(Goal)* goal = &guide.goals.ptr[current.value];
        hud.row(panel, printed(line[], "Current quest: %.*s", cast(int) goal.title.length, goal.title.ptr), CYAN);
        hud.row(panel, withKeys(goal.text, controls, game.linkage.extras, buffer[]), WHITE);
        space(panel);
    }
    foreach (index; first .. cast(uint) guide.goals.length) {
        if ((*guide).isInTopic(index, first) && !game.goalsDone.has(index) && current != MaybeIndex!uint.of(index)) {
            if (isGoalOpen(game, index)) {
                buttonRow(hud, panel, guide.goals.ptr[index].title, Maybe!UiAction.of(actOn(&followGoal, index)));
            } else {
                hud.row(panel, guide.goals.ptr[index].title, DIM);
            }
        }
    }
    doneRows(hud, game, panel, first);
    space(panel);
}

void foldedTopicRows(ref Hud hud, ref const Game game, ref Panel panel, uint first) {
    char[LINE_CAPACITY] buffer;
    TopicCount count = topicCountOf(game, first);
    const(char)[] topic = game.tables.guide.goals.ptr[first].topic;
    string sign = FOLDED_SIGN;
    if (game.journal.unfolded.has(first)) {
        sign = UNFOLDED_SIGN;
    }
    const(char)[] label = printed(buffer[], "%.*s %.*s: %u of %u",cast(int) sign.length, sign.ptr, cast(int) topic.length, topic.ptr, count.done, count.total);
    if (panel.takes(1)) {
        Box box = Box(panel.x, panel.y, panel.width, panel.row - hud.scale);
        hud.button(box, label, Maybe!UiAction.of(actOn(&foldTopic, first)));
        if (hasFreshGoal(game, first)) {
            hud.outline(box, 2 * hud.scale, GOLD);
        }
        panel.advance();
    }
    if (game.journal.unfolded.has(first)) {
        doneRows(hud, game, panel, first);
    }
}

void questRows(ref Hud hud, ref const Game game, ref const Controls controls, ref Panel panel) {
    const(GuideTables)* guide = &game.tables.guide;
    MaybeIndex!uint current = currentGoal(game);
    if (current.exists) {
        openTopicRows(hud, game, controls, panel, (*guide).topicStart(current.value), current);
    } else {
        hud.row(panel, ALL_DONE, GOLD);
        space(panel);
    }
    foreach (first; 0 .. cast(uint) guide.goals.length) {
        if ((*guide).topicStart(first) == first && !isTopicDone(game, first) && !(current.exists && (*guide).topicStart(current.value) == first)) {
            openTopicRows(hud, game, controls, panel, first, current);
        }
    }
    foreach (first; 0 .. cast(uint) guide.goals.length) {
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
        markedRow(hud, panel, insights[order[at].id].title, CYAN, freshness);
        markedRow(hud, panel, insights[order[at].id].notice, WHITE, freshness);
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
            char[NAME_CAPACITY] named;
            markedRow(hud, panel, rewardTitle(game, one.reward, named[]), GOLD, freshnessOf(one.at >= game.journal.fresh.noticed));
        }
        foreach (index, ref rule; game.crafting.insights.slice()) {
            if (rule.earns.exists && game.isFirstEarning(cast(uint) index) && !earnedAt(game, rule.earns.value).exists) {
                char[NAME_CAPACITY] named;
                char[LINE_CAPACITY] buffer;
                Earning earning = earningOf(game, rule.earns.value);
                const(char)[] title = rewardTitle(game, rule.earns.value, named[]);
                hud.row(panel, printed(buffer[], "%.*s: noticed %u of %u", cast(int) title.length, title.ptr, earning.done, earning.needed), WHITE);
            }
        }
    }
    earned.release();
}

MaybeIndex!uint sightOfGround(ref const Game game, uint tag) {
    uint index = 0;
    while (index < sightCount(game.world.graph) && !(sightAt(game.world.graph, index).kind == SightKind.ground && sightAt(game.world.graph, index).ground == KindTag.of(tag))) {
        index += 1;
    }
    if (index < sightCount(game.world.graph)) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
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
        uint seconds = cast(uint) note.at.value;
        const(char)[] text = describe(game, *note, said[]);
        markedRow(hud, panel, printed(buffer[], "%u:%02u  %.*s", seconds / SECONDS_PER_MINUTE_WHOLE, seconds % SECONDS_PER_MINUTE_WHOLE, cast(int) text.length, text.ptr), WHITE, freshnessOf(index >= game.journal.fresh.said));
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
