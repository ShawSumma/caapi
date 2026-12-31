module check.journal;

import check.claims : Measure, Topic, claim, link;
import check.script : Script, degrees;
import walk = check.walk;
import base.numbers : lowerOf;
import base.units : Time;
import client.sights : sightAt, sightCount;
import common.worldgen.sighting : SightKind;
import plugins.controls.input : Controls;
import plugins.crafting.crafting : IdSet, Insight;
import plugins.crafting.inventory : Cycle;
import plugins.journal.guide : currentQuest, reach;
import plugins.journal.journal : Freshness, foldTopic, glowOf, hasJournalNews, isTopicDone, topicStart;
import plugins.journal.landing : reachPlace;
import plugins.screens.hud : Box, Column, Hud;
import plugins.screens.ui : Click, Screen, UiAction, UiKind;
import plugins.session.game : Game;
import plugins.session.save : SaveData, Writer, readGame, writeGame;

enum uint EARLY_QUESTS = 2;
enum Time EARLY_PACE = Time(40);
enum uint LONG_QUESTS = 17;
enum uint LONG_INSIGHTS = 14;
enum uint LONG_PLACES = 3;
enum Time LONG_PACE = Time(97);
enum uint JOURNAL_WIDTH = 1280;
enum uint JOURNAL_HEIGHT = 720;
enum uint NARROW_WIDTH = 400;
enum uint NARROW_HEIGHT = 360;

void passTime(ref Game game, Time pace) {
    game.time = game.time + pace;
}

void earlyJournal(ref Script world) {
    foreach (quest; 0 .. lowerOf(EARLY_QUESTS, cast(uint) world.game.tables.guide.quests.length)) {
        passTime(world.game, EARLY_PACE);
        reach(world.game, quest);
    }
}

void longQuests(ref Script world, uint from, uint to) {
    foreach (quest; from .. lowerOf(to, cast(uint) world.game.tables.guide.quests.length)) {
        passTime(world.game, LONG_PACE);
        reach(world.game, quest);
    }
}

void longInsights(ref Script world, uint from, uint to) {
    uint last = lowerOf(LONG_INSIGHTS, cast(uint) world.game.crafting.insights.length);
    foreach (step; from .. lowerOf(to, last)) {
        passTime(world.game, LONG_PACE);
        world.game.learn(Insight(last - 1 - step));
    }
}

void longPlaces(ref Script world) {
    uint reached = 0;
    foreach (index; 0 .. sightCount(world.game.world.graph)) {
        if (sightAt(world.game.world.graph, index).kind == SightKind.ground && reached < LONG_PLACES) {
            passTime(world.game, LONG_PACE);
            reachPlace(world.game, sightAt(world.game.world.graph, index).ground);
            reached += 1;
        }
    }
}

void longJournal(ref Script world) {
    longQuests(world, 0, LONG_QUESTS / 2);
    longInsights(world, 0, LONG_INSIGHTS / 2);
    world.game.openScreen(Screen.journal);
    world.game.closeScreen();
    longQuests(world, LONG_QUESTS / 2, LONG_QUESTS);
    longInsights(world, LONG_INSIGHTS / 2, LONG_INSIGHTS);
    longPlaces(world);
}

uint glowingVertices(ref Script world, ref Hud hud, ref Controls controls) {
    hud.build(world.game, controls, JOURNAL_WIDTH, JOURNAL_HEIGHT);
    uint glow = glowOf(Freshness.fresh).value;
    uint count = 0;
    foreach (ref vertex; hud.vertices.slice()) {
        if (vertex.color == glow) {
            count += 1;
        }
    }
    return count;
}

void addFolds(ref const Hud hud, ref IdSet folds) {
    foreach (ref spot; hud.hotspots.slice()) {
        if (spot.action.kind == UiKind.act && spot.action.act is &foldTopic) {
            folds.set(spot.action.index);
        }
    }
}

uint foldedTopics(ref Script world, ref Hud hud, ref Controls controls) {
    IdSet folds;
    hud.build(world.game, controls, JOURNAL_WIDTH, JOURNAL_HEIGHT);
    addFolds(hud, folds);
    while (hud.scrolled[Column.first].below > 0) {
        Box shown = hud.scrolled[Column.first].box;
        hud.pointAt(shown.x + shown.w / 2, shown.y + shown.h / 2);
        hud.scroll(Cycle.ahead);
        hud.build(world.game, controls, JOURNAL_WIDTH, JOURNAL_HEIGHT);
        addFolds(hud, folds);
    }
    uint count = 0;
    foreach (quest; 0 .. cast(uint) world.game.tables.guide.quests.length) {
        if (folds.has(quest) && isTopicDone(world.game, quest)) {
            count += 1;
        }
    }
    return count;
}

uint finishedTopics(ref const Game game) {
    uint count = 0;
    foreach (first; 0 .. cast(uint) game.tables.guide.quests.length) {
        if (topicStart(game.tables.guide, first) == first && isTopicDone(game, first)) {
            count += 1;
        }
    }
    return count;
}

void uiJournal(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    longJournal(world);
    Hud hud;
    Controls controls = Controls.make(world.game.linkage.extras);
    world.game.openScreen(Screen.journal);
    world.game.closeScreen();
    bool quiet = !hasJournalNews(world.game);
    world.game.openScreen(Screen.journal);
    uint unchanged = glowingVertices(world, hud, controls);
    world.game.closeScreen();
    uint next = LONG_INSIGHTS;
    world.check(next < world.game.crafting.insights.length, "the long journal leaves no insight to notice");
    world.game.learn(Insight(next));
    bool told = hasJournalNews(world.game);
    world.game.openScreen(Screen.journal);
    uint marked = glowingVertices(world, hud, controls);
    uint freshNoticed = world.game.noticed.count() - world.game.journal.fresh.noticed;
    world.game.closeScreen();
    bool settled = !hasJournalNews(world.game);
    world.claim(Topic.screens, "The journal marks what is new since it was last opened, and only that: opened again with nothing new it marks nothing; one more thing noticed is marked, and the HUD says the journal has news until it is opened.", quiet && unchanged == 0 && told && marked > 0 && freshNoticed == 1 && settled, Measure.of("marks with nothing new", unchanged), Measure.of("marks with one thing noticed", marked), Measure.of("new among the noticed", freshNoticed));
    world.game.openScreen(Screen.journal);
    uint folded = foldedTopics(world, hud, controls);
    uint finished = finishedTopics(world.game);
    uint first = 0;
    while (first < world.game.tables.guide.quests.length && !(topicStart(world.game.tables.guide, first) == first && isTopicDone(world.game, first))) {
        first += 1;
    }
    bool unfolded = false;
    if (first < world.game.tables.guide.quests.length) {
        UiAction opening = {kind: UiKind.act, index: first, act: &foldTopic};
        world.game.apply(opening, Click.primary);
        unfolded = world.game.journal.unfolded.has(first);
    }
    world.claim(Topic.learning, "A finished topic of quests is one line of the journal, which a click unfolds into the quests done in it; the current quest stays open with what to do.", finished > 0 && folded == finished && unfolded && currentQuest(world.game).exists, Measure.of("topics finished", finished), Measure.of("folded lines", folded));
    hud.build(world.game, controls, JOURNAL_WIDTH, JOURNAL_HEIGHT);
    bool beside = hud.scrolled[Column.second].box.w > 0;
    hud.build(world.game, controls, NARROW_WIDTH, NARROW_HEIGHT);
    bool stacked = hud.scrolled[Column.second].box.w == 0;
    uint cut = hud.overruns.cuts + hud.overruns.strays;
    uint pages = 0;
    while (hud.scrolled[Column.first].below > 0) {
        Box shown = hud.scrolled[Column.first].box;
        hud.pointAt(shown.x + shown.w / 2, shown.y + shown.h / 2);
        hud.scroll(Cycle.ahead);
        hud.build(world.game, controls, NARROW_WIDTH, NARROW_HEIGHT);
        cut += hud.overruns.cuts + hud.overruns.strays;
        pages += 1;
    }
    world.claim(Topic.screens, "On a narrow window the journal's two columns stack in one scroll, which reaches everything without cutting a line; on a wide one they stand side by side.", beside && stacked && pages > 0 && cut == 0, Measure.of("narrow width", NARROW_WIDTH), Measure.of("scrolls to the end", pages), Measure.of("lines cut or off the window", cut));
    world.game.closeScreen();
    Writer writer;
    writeGame(world.game, writer);
    SaveData data;
    const(char)* problem = readGame(writer.bytes.slice(), world.game, data);
    bool same = problem is null && data.noticed.slice() == world.game.noticed.slice();
    world.link(Topic.saves, Topic.learning, "The order in which things were noticed is in the save: read back, it is the order they were noticed in, newest last.", same, Measure.of("noticed", world.game.noticed.count()), Measure.of("read back", data.noticed.length));
    data.release();
    writer.bytes.release();
    hud.release();
}
