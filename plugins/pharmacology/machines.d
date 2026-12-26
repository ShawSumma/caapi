module plugins.pharmacology.machines;

import base.array : Array;
import common.content.graph : ContentGraph;
import contract.content : ContentRef, Define, Holder;
import contract.material : Material;
import plugins.crafting.inventory : Inventory;
import plugins.crafting.items : Item, WARE_KIND, itemOfNode, placedBlock;
import plugins.crafting.roles : ROLE_KIND, fillerOf;

enum string COLLECTOR_ROLE = "pharmacology:collector-role";
enum string BENCH_ROLE = "pharmacology:bench-role";
enum string MUTAGEN_ROLE = "pharmacology:mutagen";
enum string CATALOG_ROLE = "pharmacology:catalog-role";
enum string TAP_ROLE = "pharmacology:tap-role";
enum string DOSE_ROLE = "pharmacology:dose-role";
enum string EXTRACT_ROLE = "pharmacology:extract-role";

struct Machines {
    Material collectorBlock;
    Material benchBlock;
    Material catalogBlock;
    Material tapBlock;
    Item mutagenItem;
    Item doseItem;
    Item extractItem;
    Array!Item assayItems;
}

void defineMachines(const(Define)* define) {
    define.node(define, ROLE_KIND, COLLECTOR_ROLE);
    define.node(define, ROLE_KIND, BENCH_ROLE);
    define.node(define, ROLE_KIND, MUTAGEN_ROLE);
    define.node(define, ROLE_KIND, CATALOG_ROLE);
    define.node(define, ROLE_KIND, TAP_ROLE);
    define.node(define, ROLE_KIND, DOSE_ROLE);
    define.node(define, ROLE_KIND, EXTRACT_ROLE);
}

void buildMachines(ref ContentGraph graph, ref Machines made) {
    made.collectorBlock = placedBlock(fillerOf(graph, COLLECTOR_ROLE));
    made.benchBlock = placedBlock(fillerOf(graph, BENCH_ROLE));
    made.catalogBlock = placedBlock(fillerOf(graph, CATALOG_ROLE));
    made.tapBlock = placedBlock(fillerOf(graph, TAP_ROLE));
    made.mutagenItem = fillerOf(graph, MUTAGEN_ROLE);
    made.doseItem = fillerOf(graph, DOSE_ROLE);
    made.extractItem = fillerOf(graph, EXTRACT_ROLE);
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
