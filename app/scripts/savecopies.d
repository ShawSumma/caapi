module app.scripts.savecopies;

import app.script : Script;
import base.array : Array;
import common.worldgen.generation : Worldgen;
import plugins.game.areas : Discovery;
import plugins.game.game : Game, Linkage;
import plugins.game.restart : placeStructure;
import plugins.game.save : SaveData, Section, Writer, applyEdits, applyState, readGame, writeGame;

bool loadsBack(ref Script world, ref Writer writer) {
    SaveData data;
    const(char)* problem = readGame(writer.bytes.slice(), world.game, data);
    world.check(problem is null, "the save does not read back: it %s", problem);
    if (!world.isFailed) {
        Worldgen same = world.game.world.graph.worldgen;
        world.game.rebuildWorld(same);
        world.game.startOver();
        applyEdits(world.game, data);
        world.check(!placeStructure(world.game).isPresent, "the world did not start again to load the save into");
        applyState(world.game, data);
    }
    data.release();
    return !world.isFailed;
}

void withoutSection(ref const Section left, ref Game game, ref Writer writer) {
    Array!Section kept;
    foreach (section; game.linkage.sections) {
        if (section.name != left.name) {
            kept.append(section);
        }
    }
    const(Linkage)* whole = game.linkage;
    Linkage fewer = *whole;
    fewer.sections = kept.slice();
    game.linkage = &fewer;
    writeGame(game, writer);
    game.linkage = whole;
    kept.release();
}

bool isSameFound(const(Discovery)[] a, const(Discovery)[] b) {
    size_t index = 0;
    while (index < a.length && index < b.length && a[index].area == b[index].area && a[index].from == b[index].from && a[index].at == b[index].at && a[index].within == b[index].within) {
        index += 1;
    }
    return a.length == b.length && index == a.length;
}
