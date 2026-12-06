module plugins.pharmacology.assay;

import base.array : Array;
import base.names : enumNamed;
import base.stdio : printed;
import common.content.graph : ContentGraph, PROBLEM_CAPACITY, targetOf;
import plugins.api.content : ContentRef;
import plugins.crafting.crafting : nodeRef;
import plugins.crafting.items : Item, itemOfNode;
import plugins.pharmacology.molecule : GRID_CELLS, Molecule, Property, fragmentAt, propertyBit;
import plugins.pharmacology.organism : vital;
import plugins.pharmacology.pocket : PocketKind;

enum string TEST_KIND = "reagent-test";
enum uint MOST_TESTS = 32;

struct ReagentTest {
    const(char)[] name;
    const(char)[] title;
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
    Screening.untested: "no reagent that bears on harm tried yet",
    Screening.suspect: "a reagent turned: it may harm you, and the other reagents would tell",
    Screening.marked: "every reagent turned: it holds each kind of piece that harms",
    Screening.cleared: "a reagent stayed clear: it lacks a piece that harm needs",
];

__gshared Array!ReagentTest testTable;

const(ReagentTest)[] reagentTests() {
    return testTable.slice();
}

void buildTests(ref ContentGraph graph) {
    testTable.clear();
    foreach (node, ref record; graph.nodes.slice()) {
        if (graph.isKind(cast(uint) node, TEST_KIND) && testTable.length < MOST_TESTS) {
            ContentRef at = nodeRef(cast(uint) node);
            testTable.append(ReagentTest(graph.nameOf(cast(uint) node), graph.textAt(at, "title"), itemOfNode(targetOf(graph, cast(uint) node, "reagent").value).value, enumNamed!Property(graph.textAt(at, "detects")).value));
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

ubyte harmfulProperties() {
    ubyte wanted = 0;
    if (vital.exists) {
        foreach (cell; vital.value.cells) {
            if (cell.kind == PocketKind.open) {
                wanted |= cell.wanted;
            }
        }
    }
    return wanted;
}

bool bearsOnHarm(ref const ReagentTest test) {
    return (harmfulProperties() & propertyBit(test.detects)) != 0;
}

bool hasBit(uint bits, size_t index) {
    return ((bits >> index) & 1) != 0;
}

Screening screeningOf(uint tested, uint turned) {
    uint bearing = 0;
    uint tried = 0;
    uint positive = 0;
    foreach (index, ref test; reagentTests()) {
        if (bearsOnHarm(test)) {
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
