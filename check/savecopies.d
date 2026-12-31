module check.savecopies;

import check.script : Script;
import common.worldgen.generation : Worldgen;
import plugins.session.restart : placeStructure;
import plugins.session.save : SaveData, Writer, applyEdits, applyState, readGame;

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
