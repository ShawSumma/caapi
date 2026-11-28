module plugins.game.turning;

import base.array : Array;
import base.maybe : MaybeIndex;
import common.content.graph : ContentGraph, targetOf;
import common.material : MATERIAL_KIND, MaterialSet, including, materialOfNode;
import plugins.api.api : Material;
import plugins.api.content : ContentRef, Holder;

enum string TURNS = "turns";

enum string SPRINGS = "springs";

__gshared Array!Material turnedInto;
__gshared Array!Material sprungBack;
__gshared MaterialSet turningTogether;

Material targetedBy(ref ContentGraph graph, uint node, const(char)[] edge) {
    MaybeIndex!uint target = targetOf(graph, node, edge);
    if (target.exists) {
        return graph.materialOfNode(target.value);
    } else {
        return Material.none;
    }
}

void buildTurning(ref ContentGraph graph) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            if (graph.number(ContentRef(node, Holder.node), "turns-together") != 0) {
                turningTogether = turningTogether.including(graph.materialOfNode(node));
            }
            turnedInto.append(targetedBy(graph, node, TURNS));
            sprungBack.append(targetedBy(graph, node, SPRINGS));
        }
    }
}

bool isSprung(Material material) {
    return sprungBack.ptr[material.id] != Material.none;
}

bool isTurnable(Material material) {
    return turnedInto.ptr[material.id] != Material.none;
}
