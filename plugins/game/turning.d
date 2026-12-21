module plugins.game.turning;

import base.array : Array;
import base.maybe : MaybeIndex;
import common.content.graph : ContentGraph, targetOf;
import common.material : MATERIAL_KIND, MaterialSet, including, materialOfNode;
import contract.content : ContentRef, Holder;
import contract.material : Material;

enum string TURNS = "turns";

enum string SPRINGS = "springs";

enum string UNSIGNALED = "unsignaled";

struct Turning {
    Array!Material turnedInto;
    Array!Material sprungBack;
    Array!Material restingOf;
    MaterialSet turningTogether;
}

Material targetedBy(ref ContentGraph graph, uint node, const(char)[] edge) {
    MaybeIndex!uint target = targetOf(graph, node, edge);
    if (target.exists) {
        return graph.materialOfNode(target.value);
    } else {
        return Material.none;
    }
}

void buildTurning(ref ContentGraph graph, ref Turning made) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            if (graph.number(ContentRef(node, Holder.node), "turns-together") != 0) {
                made.turningTogether = made.turningTogether.including(graph.materialOfNode(node));
            }
            made.turnedInto.append(targetedBy(graph, node, TURNS));
            made.sprungBack.append(targetedBy(graph, node, SPRINGS));
            made.restingOf.append(targetedBy(graph, node, UNSIGNALED));
        }
    }
}

Material restingForm(ref const Turning turning, Material material) {
    if (turning.restingOf.ptr[material.id] != Material.none) {
        return turning.restingOf.ptr[material.id];
    } else {
        return material;
    }
}

bool isSprung(ref const Turning turning, Material material) {
    return turning.sprungBack.ptr[material.id] != Material.none;
}

bool isTurnable(ref const Turning turning, Material material) {
    return turning.turnedInto.ptr[material.id] != Material.none;
}
