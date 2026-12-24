module plugins.pharmacology.assay;

import base.array : Array;
import base.names : enumNamed;
import base.stdio : printed;
import common.content.graph : ContentGraph, PROBLEM_CAPACITY, targetOf;
import contract.content : ContentRef;
import plugins.crafting.crafting : nodeRef;
import plugins.crafting.items : Item, itemOfNode;
import plugins.pharmacology.molecule : GRID_CELLS, Molecule, Property, fragmentAt, propertyBit;
import plugins.pharmacology.organism : Starter;
import plugins.pharmacology.pocket : PocketKind;
import plugins.pharmacology.tables : PharmacologyTables;

enum string TEST_KIND = "reagent-test";
enum uint MOST_TESTS = 32;

struct ReagentTest {
    const(char)[] name;
    Item reagent;
    Property detects;
}

enum Screening : ubyte {
    untested,
    suspect,
    marked,
    cleared,
}

immutable string[Screening.max + 1] SCREENING_TEXTS = [
    Screening.untested: "Not tested for harm yet.",
    Screening.suspect: "It may harm you. Try the other reagents to be sure.",
    Screening.marked: "It is likely to harm you.",
    Screening.cleared: "It lacks a piece that causes harm, so it is safe.",
];

void buildTests(ref ContentGraph graph, ref Array!ReagentTest testTable) {
    foreach (node, ref record; graph.nodes.slice()) {
        if (graph.isKind(cast(uint) node, TEST_KIND) && testTable.length < MOST_TESTS) {
            ContentRef at = nodeRef(cast(uint) node);
            testTable.append(ReagentTest(graph.nameOf(cast(uint) node), itemOfNode(graph, targetOf(graph, cast(uint) node, "reagent").value).value, enumNamed!Property(graph.textAt(at, "detects")).value));
        } else if (graph.isKind(cast(uint) node, TEST_KIND)) {
            char[PROBLEM_CAPACITY] buffer;
            const(char)[] name = graph.nameOf(cast(uint) node);
            graph.report(record.owner, printed(buffer[], "'%.*s' is one reagent test more than the %u a compound keeps results for", cast(int) name.length, name.ptr, MOST_TESTS));
        }
    }
}

bool turnsOn(ref const ReagentTest test, Molecule molecule) {
    uint cell = 0;
    while (cell < GRID_CELLS && !(molecule.fragmentAt(cell).isPresent && molecule.fragmentAt(cell).has(test.detects))) {
        cell += 1;
    }
    return cell < GRID_CELLS;
}

ubyte harmfulProperties(ref const Starter starter) {
    ubyte wanted = 0;
    if (starter.vital.exists) {
        foreach (cell; starter.vital.value.cells) {
            if (cell.kind == PocketKind.open) {
                wanted |= cell.wanted;
            }
        }
    }
    return wanted;
}

bool bearsOnHarm(ref const Starter starter, ref const ReagentTest test) {
    return (starter.harmfulProperties() & propertyBit(test.detects)) != 0;
}

bool hasBit(uint bits, size_t index) {
    return ((bits >> index) & 1) != 0;
}

Screening screeningOf(ref const PharmacologyTables tables, uint tested, uint turned) {
    uint bearing = 0;
    uint tried = 0;
    uint positive = 0;
    foreach (index, ref test; tables.tests.slice()) {
        if (tables.starter.bearsOnHarm(test)) {
            bearing += 1;
            if (hasBit(tested, index)) {
                tried += 1;
            }
            if (hasBit(tested, index) && hasBit(turned, index)) {
                positive += 1;
            }
        }
    }
    if (tried > positive) {
        return Screening.cleared;
    } else if (tried == 0) {
        return Screening.untested;
    } else if (tried == bearing) {
        return Screening.marked;
    } else {
        return Screening.suspect;
    }
}
