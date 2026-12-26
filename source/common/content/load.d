module common.content.load;

import base.array : Array;
import common.content.content : defineEngine, defineMods, reportProblems, resolveMods;
import common.content.graph : ContentGraph, ENGINE_OWNER, Phase;
import common.content.mods : ModOrder;
import common.material : Materials, buildMaterials, declareMaterials;
import common.perception : Lenses, buildPerception, declarePerception;
import common.worldgen.palette : NamedForm, Palette, buildPalette, declarePalette;
import contract.content : Hook, Manifest;

struct Loaded {
    ContentGraph graph;
    Materials materials;
    Lenses lenses;
    Palette palette;
    Array!Hook hooks;
    const(Manifest)[] manifests;
    void*[] states;

    ref const(ContentGraph) content() const return {
        assert(graph.phase == Phase.frozen);
        return graph;
    }

    const(void)* stateNamed(const(char)[] name) const {
        size_t index = 0;
        while (manifests[index].name != name) {
            index += 1;
        }
        return states[index];
    }
}

void loadContent(ref Loaded loaded, const(Manifest)[] manifests, ref ModOrder order, const(char)[] overrides, const(NamedForm)[] forms, void*[] states) {
    loaded.manifests = manifests;
    loaded.states = states;
    defineEngine(loaded.graph);
    declareMaterials(loaded.graph);
    declarePalette(loaded.graph);
    declarePerception(loaded.graph);
    defineMods(loaded, manifests, order.order.slice(), overrides);
    loaded.graph.freeze();
    uint reported = reportProblems(loaded.graph, 0);
    buildMaterials(loaded.graph, loaded.materials);
    buildPerception(loaded.graph, loaded.materials, loaded.lenses);
    buildPalette(loaded.graph, loaded.graph.intern(ENGINE_OWNER), forms, loaded.materials, loaded.palette);
    resolveMods(loaded, manifests, order);
    reportProblems(loaded.graph, reported);
}
