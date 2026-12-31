module check.truths;

import base.maybe : Maybe;
import check.claims : Measure, Topic, claim;
import check.recipes : insightConfirming;
import check.script : Script, degrees;
import walk = check.walk;
import client.world : Placement;
import common.material : Material, has, materialAt, materialCount;
import common.perception : Lenses, isLens;
import common.raycast.graph : GraphCastHit;
import plugins.controls.bindings : Rules;
import plugins.crafting.crafting : Insight;
import plugins.crafting.inventory : Stack;
import plugins.crafting.items : itemOf;

enum double DOWN_AHEAD = 50;

Maybe!Material lensRevealing(ref const Script world, Material hidden) {
    const(Lenses)* lenses = &world.game.loaded.lenses;
    Maybe!Material found;
    foreach (id; 0 .. world.game.loaded.materials.materialCount()) {
        Material material = materialAt(id);
        if (!found.exists && (*lenses).isLens(material) && lenses.lenses.ptr[id].reveals.has(hidden)) {
            found = Maybe!Material.of(material);
        }
    }
    return found;
}

void lensTruth(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.game.rules = Rules.survival;
    world.game.store(Stack(world.content.pharmacy.machines.assayItems.ptr[0], 1));
    Material stone = world.base.mistStone;
    Maybe!Material lens = lensRevealing(world, stone);
    world.check(lens.exists, "no lens block reveals mist stone");
    world.look(degrees(0), degrees(DOWN_AHEAD));
    world.step();
    Maybe!GraphCastHit ground = world.game.world.castCenterRay();
    world.check(ground.exists, "the ground ahead is not in reach");
    if (!world.isFailed) {
        Insight truth = insightConfirming(world, world.base.families.mist);
        world.check(world.game.world.setVoxel(ground.value.chunk, ground.value.voxelCoords, stone), "the hidden stone could not be laid");
        world.step();
        bool bare = world.game.noticed.has(truth.id);
        Maybe!Placement before = world.game.world.placementBeside(ground.value);
        world.check(before.exists, "the cell before the stone is not in reach");
        if (!world.isFailed) {
            world.check(world.game.world.setVoxel(before.value.chunk, before.value.coords, lens.value), "the lens could not be set down before the stone");
            world.step();
            bool through = world.game.noticed.has(truth.id);
            uint earned = world.game.inventory.countOf(itemOf(world.content.laid.labs.tideLens));
            world.claim(Topic.perception, "A hidden stone looked at through a lens that reveals it, with the assay kit carried, becomes a truth in the journal and earns the lens of the next hidden kind; looked at without the lens it does not.", !bare && through && earned > 0, Measure.of("noticed with no lens", cast(int) bare), Measure.of("noticed through the lens", cast(int) through), Measure.of("tide lenses earned", earned));
        }
    }
}
