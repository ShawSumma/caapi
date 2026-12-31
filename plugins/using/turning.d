module plugins.using.turning;

import base.array : Array;
import common.material : Material, MaterialSet, materialAt;
import plugins.crafting.facts : Fact, Facts;

struct Turning {
    Array!Material turnedInto;
    Array!Material restingOf;
    MaterialSet turningTogether;
}

void buildTurning(ref const Facts facts, ref Turning made) {
    foreach (index, ref block; facts.blocks.slice()) {
        if (block.facts.has(Fact.turnsTogether)) {
            made.turningTogether.include(materialAt(index));
        }
        made.turnedInto.append(block.turns);
        made.restingOf.append(block.rests);
    }
}

Material restingForm(ref const Turning turning, Material material) {
    if (turning.restingOf.ptr[material.id] != Material.none) {
        return turning.restingOf.ptr[material.id];
    } else {
        return material;
    }
}

bool isTurnable(ref const Turning turning, Material material) {
    return turning.turnedInto.ptr[material.id] != Material.none;
}
