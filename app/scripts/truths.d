module app.scripts.truths;

import base.maybe : Maybe;
import common.material : has, materialCount;
import common.perception : lensMaterials, lenses;
import common.raycast.graph : GraphCastHit;
import client.world : Placement;
import plugins.api.api : Material;
import plugins.crafting.crafting : Insight;
import plugins.crafting.inventory : Stack;
import plugins.game.bindings : Rules;
import app.script : Script, degrees, insightNamed, materialNamed, named;
import app.scripts.claims : Measure, Topic, claim;
import walk = app.scripts.walk;

enum double DOWN_AHEAD = 50;
enum string STONE = "base:mist-stone";
enum string TRUTH = "pharmacology:truth-mist";
enum string KIT = "pharmacology:assay-kit";
enum string EARNED = "pharmacology:tide-lens";

Maybe!Material lensRevealing(Material hidden) {
    Maybe!Material found;
    foreach (id; 0 .. materialCount()) {
        Material material = Material(cast(ubyte) id);
        if (!found.exists && lensMaterials.has(material) && lenses.ptr[id].reveals.has(hidden)) {
            found = Maybe!Material.of(material);
        }
    }
    return found;
}

void lensTruth(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.survival;
    world.game.inventory.gain(Stack(named(KIT), 1));
    Material stone = materialNamed(STONE);
    Maybe!Material lens = lensRevealing(stone);
    world.check(lens.exists, "no lens block reveals %.*s", cast(int) STONE.length, STONE.ptr);
    world.look(degrees(0), degrees(DOWN_AHEAD));
    world.step();
    Maybe!GraphCastHit ground = world.game.world.castCenterRay();
    world.check(ground.exists, "the ground ahead is not in reach");
    if (!world.isFailed) {
        Insight truth = insightNamed(TRUTH);
        world.check(world.game.world.setVoxel(ground.value.chunk, ground.value.voxelCoords, stone), "the hidden stone could not be laid");
        world.step();
        bool bare = world.game.noticed.has(truth.id);
        Maybe!Placement before = world.game.world.placementBeside(ground.value);
        world.check(before.exists, "the cell before the stone is not in reach");
        if (!world.isFailed) {
            world.check(world.game.world.setVoxel(before.value.chunk, before.value.coords, lens.value), "the lens could not be set down before the stone");
            world.step();
            bool through = world.game.noticed.has(truth.id);
            uint earned = world.game.inventory.countOf(named(EARNED));
            world.claim(Topic.perception, "A hidden stone looked at through a lens that reveals it, with the assay kit carried, becomes a truth in the journal and earns the lens of the next hidden kind; looked at without the lens it does not.", !bare && through && earned > 0, Measure.of("noticed with no lens", cast(int) bare), Measure.of("noticed through the lens", cast(int) through), Measure.of("tide lenses earned", earned));
        }
    }
}
