module plugins.pharmacology.machines;

import base.array : Array;
import common.content.graph : ContentGraph;
import contract.content : Content, ContentRef, Holder;
import contract.material : Material;
import plugins.crafting.inventory : Inventory;
import plugins.crafting.items : Item, WARE_KIND, itemOfNode, placedBlock;
import plugins.crafting.roles : ROLE_KIND, fillerOf;

enum string COLLECTOR_ROLE = "pharmacology:collector-role";
enum string BENCH_ROLE = "pharmacology:bench-role";
enum string MUTAGEN_ROLE = "pharmacology:mutagen";
enum string CATALOG_ROLE = "pharmacology:catalog-role";

struct Machines {
    Material collectorBlock;
    Material benchBlock;
    Material catalogBlock;
    Item mutagenItem;
    Array!Item assayItems;
}

void defineMachines(const(Content)* content) {
    content.node(content, ROLE_KIND, COLLECTOR_ROLE);
    content.node(content, ROLE_KIND, BENCH_ROLE);
    content.node(content, ROLE_KIND, MUTAGEN_ROLE);
    content.node(content, ROLE_KIND, CATALOG_ROLE);
}

void buildMachines(ref ContentGraph graph, ref Machines made) {
    made.collectorBlock = placedBlock(fillerOf(graph, COLLECTOR_ROLE));
    made.benchBlock = placedBlock(fillerOf(graph, BENCH_ROLE));
    made.catalogBlock = placedBlock(fillerOf(graph, CATALOG_ROLE));
    made.mutagenItem = fillerOf(graph, MUTAGEN_ROLE);
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, WARE_KIND) && graph.number(ContentRef(node, Holder.node), "assays") != 0) {
            made.assayItems.append(itemOfNode(graph, node).value);
        }
    }
}

bool grantsAssay(ref const Machines machines, ref const Inventory worn) {
    const(Item)[] assayItems = machines.assayItems.slice();
    size_t index = 0;
    while (index < assayItems.length && !worn.isWearing(assayItems[index])) {
        index += 1;
    }
    return index < assayItems.length;
}
