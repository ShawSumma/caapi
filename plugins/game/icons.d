module plugins.game.icons;

import base.array : Array;
import base.maybe : Maybe;
import base.names : enumNamed;
import common.content.graph : ContentGraph;
import common.material : MATERIAL_KIND, has, materialOfNode;
import contract.content : ContentRef, Holder;
import contract.material : Material;
import plugins.crafting.crafting : stationOf;
import plugins.crafting.items : Item, itemOfNode;
import plugins.game.pipes : Conveys;
import plugins.game.signals : isSignalBlock;
import plugins.game.storage : isContainer;
import plugins.game.tables : GameTables;

enum uint ICON_SIDE = 9;

enum Icon : ubyte {
    none,
    made,
    station,
    storage,
    electrical,
    stone,
    plant,
    liquid,
    part,
    tool,
    frame,
    instrument,
    vial,
    thinLine,
    doubleLine,
    thickLine,
    dottedLine,
    coredLine,
}

alias Drawing = string[ICON_SIDE];

immutable Drawing[Icon.max + 1] DRAWINGS = [
    Icon.none: [
        ".........",
        ".........",
        ".........",
        ".........",
        ".........",
        ".........",
        ".........",
        ".........",
        ".........",
    ],
    Icon.made: [
        "####.####",
        "####.####",
        "####.####",
        ".........",
        "##.###.##",
        "##.###.##",
        ".........",
        "####.####",
        "####.####",
    ],
    Icon.station: [
        ".######..",
        ".#######.",
        ".######..",
        "...##....",
        "...##....",
        "...##....",
        "...##....",
        "...##....",
        "...##....",
    ],
    Icon.storage: [
        "#########",
        "#.......#",
        "#########",
        ".........",
        "###...###",
        "###...###",
        "#########",
        "#########",
        "#########",
    ],
    Icon.electrical: [
        ".....##..",
        "....##...",
        "...##....",
        "..######.",
        ".######..",
        "....##...",
        "...##....",
        "..##.....",
        "..#......",
    ],
    Icon.stone: [
        ".........",
        "....#....",
        "...###...",
        "...###...",
        "..#####..",
        "..#####.#",
        ".########",
        "#########",
        "#########",
    ],
    Icon.plant: [
        ".......##",
        "##...####",
        "###..####",
        "####.###.",
        ".######..",
        "...###...",
        "....#....",
        "....#....",
        "....#....",
    ],
    Icon.liquid: [
        "....#....",
        "....#....",
        "...###...",
        "...###...",
        "..#####..",
        ".#######.",
        ".#######.",
        ".#######.",
        "..#####..",
    ],
    Icon.part: [
        "...###...",
        ".#.###.#.",
        ".#######.",
        "###...###",
        "###...###",
        "###...###",
        ".#######.",
        ".#.###.#.",
        "...###...",
    ],
    Icon.tool: [
        "..#####..",
        "....####.",
        ".....####",
        "....#####",
        "...###.##",
        "..###..##",
        ".###....#",
        "###......",
        "##.......",
    ],
    Icon.frame: [
        "....#....",
        "...###...",
        "..#####..",
        ".#######.",
        "####.####",
        "###...###",
        "##.....##",
        "#.......#",
        ".........",
    ],
    Icon.instrument: [
        "..#####..",
        ".##...##.",
        "##.....##",
        "#.....#.#",
        "#....#..#",
        "#...#...#",
        "##.....##",
        ".##...##.",
        "..#####..",
    ],
    Icon.vial: [
        "..#####..",
        "...#.#...",
        "...#.#...",
        "...#.#...",
        "..#...#..",
        ".#######.",
        "#########",
        "#########",
        ".#######.",
    ],
    Icon.thinLine: [
        ".........",
        ".........",
        ".........",
        ".........",
        "#########",
        ".........",
        ".........",
        ".........",
        ".........",
    ],
    Icon.doubleLine: [
        ".........",
        ".........",
        ".........",
        "#########",
        ".........",
        "#########",
        ".........",
        ".........",
        ".........",
    ],
    Icon.thickLine: [
        ".........",
        ".........",
        ".........",
        "#########",
        "#########",
        "#########",
        ".........",
        ".........",
        ".........",
    ],
    Icon.dottedLine: [
        ".........",
        ".........",
        ".........",
        "##.###.##",
        "##.###.##",
        "##.###.##",
        ".........",
        ".........",
        ".........",
    ],
    Icon.coredLine: [
        ".........",
        ".........",
        "#########",
        ".........",
        "#########",
        ".........",
        "#########",
        ".........",
        ".........",
    ],
];

struct WireIcon {
    string mark;
    Icon icon;
}

immutable WireIcon[5] WIRE_ICONS = [WireIcon("thin", Icon.thinLine), WireIcon("double", Icon.doubleLine), WireIcon("thick", Icon.thickLine), WireIcon("dotted", Icon.dottedLine), WireIcon("cored", Icon.coredLine)];

Icon groupOf(Icon icon) {
    size_t index = 0;
    while (index < WIRE_ICONS.length && WIRE_ICONS[index].icon != icon) {
        index += 1;
    }
    if (index < WIRE_ICONS.length) {
        return Icon.electrical;
    } else {
        return icon;
    }
}

Icon signalIconOf(const(char)[] mark) {
    size_t index = 0;
    while (index < WIRE_ICONS.length && WIRE_ICONS[index].mark != mark) {
        index += 1;
    }
    if (index < WIRE_ICONS.length) {
        return WIRE_ICONS[index].icon;
    } else {
        return Icon.electrical;
    }
}

immutable Drawing TRASH_DRAWING = [
    "...###...",
    "#########",
    ".........",
    ".#######.",
    ".#.#.#.#.",
    ".#.#.#.#.",
    ".#.#.#.#.",
    ".#.#.#.#.",
    ".#######.",
];

Icon iconOf(ref const GameTables tables, Item item) {
    if (item.id < tables.icons.length) {
        return tables.icons.ptr[item.id];
    } else {
        return Icon.none;
    }
}

bool isLaidBy(ref const ContentGraph graph, uint edge, string kind) {
    return graph.isEdgeKind(edge, "lays") && graph.isKind(graph.edges.ptr[edge].from, kind);
}

bool isStoneEdge(ref const ContentGraph graph, uint edge) {
    return isLaidBy(graph, edge, "rock-layer") || isLaidBy(graph, edge, "soil-rule") || isLaidBy(graph, edge, "cover-rule") || graph.isEdgeKind(edge, "vein-in");
}

bool isPlantEdge(ref const ContentGraph graph, uint edge) {
    return graph.isEdgeKind(edge, "wood") || graph.isEdgeKind(edge, "leaves") || graph.isEdgeKind(edge, "heart") || isLaidBy(graph, edge, "plant-rule");
}

bool isPlant(ref const ContentGraph graph, uint node) {
    const(uint)[] edges = graph.edgesTo(node);
    size_t index = 0;
    while (index < edges.length && !isPlantEdge(graph, edges[index])) {
        index += 1;
    }
    return index < edges.length;
}

bool isStone(ref const ContentGraph graph, uint node) {
    const(uint)[] laying = graph.edgesTo(node);
    const(uint)[] lying = graph.edgesFrom(node);
    size_t index = 0;
    while (index < laying.length && !isStoneEdge(graph, laying[index])) {
        index += 1;
    }
    size_t vein = 0;
    while (vein < lying.length && !graph.isEdgeKind(lying[vein], "vein-in")) {
        vein += 1;
    }
    return index < laying.length || vein < lying.length;
}

Icon blockIconOf(ref const GameTables tables, ref const ContentGraph graph, uint node, Material material) {
    if ((*tables.crafting).stationOf(material).exists) {
        return Icon.station;
    } else if (graph.textAt(ContentRef(node, Holder.node), "equips") == "frame") {
        return Icon.frame;
    } else if (tables.storage.isContainer(material)) {
        return Icon.storage;
    } else if (tables.signals.isSignalBlock(material) || tables.pipes.conveysOf.ptr[material.id] != Conveys.none) {
        return signalIconOf(graph.textAt(ContentRef(node, Holder.node), "mark"));
    } else if (tables.materials.fluids.has(material)) {
        return Icon.liquid;
    } else if (isPlant(graph, node)) {
        return Icon.plant;
    } else if (isStone(graph, node)) {
        return Icon.stone;
    } else {
        return Icon.made;
    }
}

Icon wareIconOf(ref const ContentGraph graph, uint node) {
    ContentRef at = ContentRef(node, Holder.node);
    const(char)[] equips = graph.textAt(at, "equips");
    if (graph.number(at, "mining-tier") > 0) {
        return Icon.tool;
    } else if (equips == "frame") {
        return Icon.frame;
    } else if (equips == "instrument") {
        return Icon.instrument;
    } else {
        return Icon.part;
    }
}

Icon ownIconOf(ref const GameTables tables, ref const ContentGraph graph, uint node) {
    Maybe!Icon given = enumNamed!Icon(graph.textAt(ContentRef(node, Holder.node), "icon"));
    if (given.exists && given.value != Icon.none) {
        return given.value;
    } else if (graph.isKind(node, MATERIAL_KIND)) {
        return tables.blockIconOf(graph, node, graph.materialOfNode(node));
    } else {
        return wareIconOf(graph, node);
    }
}

void buildIcons(ref ContentGraph graph, ref const GameTables tables, ref Array!Icon icons) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        Maybe!Item item = itemOfNode(graph, node);
        if (item.exists) {
            while (icons.length <= item.value.id) {
                icons.append(Icon.none);
            }
            icons.ptr[item.value.id] = tables.ownIconOf(graph, node);
        }
    }
}
