module app.scripts.content;

import app.script : Script, degrees, insightNamed, named;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.tests : CHARRING;
import common.content.data : loadData;
import common.content.declarations : declare;
import common.content.graph : ContentGraph;
import contract.content : ContentRef, Happening, Holder;
import plugins.game.notes : NoteKind;
import plugins.game.play : BROKE, Play;
import walk = app.scripts.walk;

enum string HOOK_GIFT = "game:charcoal";
enum string HOOK_NOTE = "a mod heard the block break";
enum double GROUND_PITCH = 60;

void hearBreaks(const(void)* host, Happening happening) {
    const(Play)* play = cast(const(Play)*) host;
    if (happening.event == BROKE) {
        play.give(play, HOOK_GIFT, 1);
        play.learn(play, CHARRING);
        play.note(play, HOOK_NOTE);
    }
}

void contentHooks(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.loaded.hooks.append(&hearBreaks);
    world.look(degrees(0), degrees(GROUND_PITCH));
    bool broke = world.breakBlock();
    world.game.loaded.hooks.length -= 1;
    world.check(broke, "broke the ground underfoot");
    uint gifts = world.game.inventory.countOf(world.game.named(HOOK_GIFT));
    world.claim(Topic.mods, "A mod can hear a block break and give the player an item in answer.", gifts == 1, Measure.of("given", gifts), Measure.of("item", HOOK_GIFT));
    world.check(world.game.noticed.has(world.game.insightNamed(CHARRING).id), "the hook taught charring, which breaking ground does not");
    size_t index = 0;
    while (index < world.game.notes.length && !(world.game.notes.ptr[index].kind == NoteKind.told && world.game.notes.ptr[index].label == HOOK_NOTE)) {
        index += 1;
    }
    world.check(index < world.game.notes.length, "the hook's note was not posted");
}

enum string LANGUAGE_DECLARATIONS = `
kind lamp {
    color: color
    bright: flag
    height: range 0..10 ?
    shape: "round" | "beamed" { beam: one -> lamp }
    label: text = ""
    near: many -> lamp
}
`;

ContentGraph languageGraph(string text) {
    ContentGraph graph;
    graph.ownedBy("sample");
    declare(graph, LANGUAGE_DECLARATIONS, "sample");
    loadData(graph, text, "sample");
    graph.freeze();
    return graph;
}

size_t problemsIn(string text) {
    ContentGraph graph = languageGraph(text);
    size_t count = graph.problems.length;
    graph.release();
    return count;
}

void contentLanguage(ref Script world) {
    world.plane(degrees(0));
    ContentGraph graph = languageGraph(`
let most = 4
template plain { color: #102030, shape: round }
lamp a like plain { bright, height: 2..5, label: "holds {sample:b.red}" }
table lamp [color: shape:] { b [#040506 round] }
lamp c { color: #010203, shape: beamed { beam -> a }, near -> [{ color: #000000, shape: round } a] }
extend lamp a { label += "!", near -> b }
`);
    ContentRef a = ContentRef(graph.nodeNamed("sample:a").value, Holder.node);
    foreach (ref problem; graph.problems.slice()) {
        world.check(false, "the sample content has a problem: %.*s", cast(int) problem.message.length, problem.message.ptr);
    }
    world.claim(Topic.mods, "Content names its own things without the mod's name, and templates, tables, colors, ranges, flags and guarded choices become plain attributes and links.", graph.number(a, "red") == 16 && graph.number(a, "bright") == 1 && graph.number(a, "height-above") == 2 && graph.number(a, "height-below") == 5 && graph.number(ContentRef(graph.nodeNamed("sample:b").value, Holder.node), "blue") == 6, Measure.of("problems", graph.problems.length));
    world.claim(Topic.mods, "A number of one thing written into another's text is the number that thing has, and += adds to a text.", graph.textAt(a, "label") == "holds four!");
    graph.release();
    size_t clean = problemsIn(`lamp a { color: #102030, shape: round }`);
    size_t misspelled = problemsIn(`extend lamp absent { bright }`);
    size_t twice = problemsIn(`lamp a { color: #102030, shape: round } lamp a { color: #102030, shape: round }`);
    size_t again = problemsIn(`lamp a { color: #102030, shape: round } extend lamp a { shape: round }`);
    size_t replaced = problemsIn(`lamp a { color: #102030, shape: round } extend lamp a { shape = round }`);
    size_t quoted = problemsIn(`lamp a { color: #102030, shape: "round" }`);
    size_t unguarded = problemsIn(`lamp a { color: #102030, shape: round, beam -> a }`);
    size_t unmet = problemsIn(`lamp a { color: #102030, shape: beamed }`);
    size_t unnamed = problemsIn(`lamp a { color: #102030, shape: round, label: "{sample:gone.red}" }`);
    world.claim(Topic.mods, "Content that extends what is not there, defines a thing twice, sets a field again without saying so, quotes a choice, uses a field its choice does not have, leaves out one it needs or names a number that is not there is reported.", clean == 0 && misspelled > 0 && twice > 0 && again > 0 && replaced == 0 && quoted > 0 && unguarded > 0 && unmet > 0 && unnamed > 0, Measure.of("clean", clean), Measure.of("absent", misspelled), Measure.of("twice", twice), Measure.of("again", again), Measure.of("replaced", replaced), Measure.of("quoted", quoted), Measure.of("unguarded", unguarded), Measure.of("unmet", unmet), Measure.of("unnamed", unnamed));
}
