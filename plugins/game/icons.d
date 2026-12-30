module plugins.game.icons;

import base.array : Array;
import common.material : MOST_MATERIALS, Mark, Material, MaterialSet, has, including;
import common.worldgen.palette : Palette;
import plugins.crafting.crafting : stationOf;
import plugins.crafting.inventory : Wears;
import plugins.crafting.items : Item;
import plugins.game.facts : Facts, WareFacts;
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

immutable Icon[Mark.max + 1] MARK_ICONS = [
    Mark.none: Icon.electrical,
    Mark.thin: Icon.thinLine,
    Mark.thick: Icon.thickLine,
    Mark.double_: Icon.doubleLine,
    Mark.dotted: Icon.dottedLine,
    Mark.cored: Icon.coredLine,
];

Icon groupOf(Icon icon) {
    size_t index = 0;
    while (index < MARK_ICONS.length && MARK_ICONS[index] != icon) {
        index += 1;
    }
    if (index < MARK_ICONS.length) {
        return Icon.electrical;
    } else {
        return icon;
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

struct Natural {
    MaterialSet plants;
    MaterialSet stones;

    static Natural of(ref const Palette palette) {
        Natural made;
        foreach (ref tree; palette.trees.slice()) {
            made.plants = made.plants.including(tree.wood).including(tree.leaves).including(tree.heart);
        }
        foreach (ref tree; palette.greatTrees.slice()) {
            made.plants = made.plants.including(tree.wood).including(tree.leaves);
        }
        foreach (ref rule; palette.plants.slice()) {
            made.plants = made.plants.including(rule.material);
        }
        foreach (ref rule; palette.cover.slice()) {
            made.stones = made.stones.including(rule.material);
        }
        foreach (ref rule; palette.soil.slice()) {
            made.stones = made.stones.including(rule.material);
        }
        foreach (ref band; palette.rocks) {
            foreach (ref wetness; band) {
                foreach (rock; wetness) {
                    made.stones = made.stones.including(rock);
                }
            }
        }
        foreach (rock, ore; palette.ores) {
            if (ore != Material.none) {
                made.stones = made.stones.including(ore).including(Material(cast(ubyte) rock));
            }
        }
        return made;
    }
}

Icon blockIconOf(ref const GameTables tables, ref const Natural natural, Wears wears, Material material) {
    if ((*tables.crafting).stationOf(material).exists) {
        return Icon.station;
    } else if (wears == Wears.frame) {
        return Icon.frame;
    } else if (tables.storage.isContainer(material)) {
        return Icon.storage;
    } else if (tables.signals.isSignalBlock(material) || tables.pipes.conveysOf.ptr[material.id] != Conveys.none) {
        return MARK_ICONS[tables.materials.marks.ptr[material.id]];
    } else if (tables.materials.fluids.has(material)) {
        return Icon.liquid;
    } else if (natural.plants.has(material)) {
        return Icon.plant;
    } else if (natural.stones.has(material)) {
        return Icon.stone;
    } else {
        return Icon.made;
    }
}

Icon wareIconOf(ref const WareFacts ware) {
    if (ware.icon != Icon.none) {
        return ware.icon;
    } else if (ware.tier > 0) {
        return Icon.tool;
    } else {
        final switch (ware.wears) {
            case Wears.frame:
                return Icon.frame;
            case Wears.instrument:
                return Icon.instrument;
            case Wears.nothing:
            case Wears.tool:
                return Icon.part;
        }
    }
}

void buildIcons(ref const Facts facts, ref const Palette palette, ref const GameTables tables, ref Array!Icon icons) {
    Natural natural = Natural.of(palette);
    icons.resize(MOST_MATERIALS + facts.wares.length);
    foreach (index, ref block; facts.blocks.slice()) {
        if (block.icon != Icon.none) {
            icons.ptr[index] = block.icon;
        } else {
            icons.ptr[index] = tables.blockIconOf(natural, block.wears, Material(cast(ubyte) index));
        }
    }
    foreach (index, ref ware; facts.wares.slice()) {
        icons.ptr[MOST_MATERIALS + index] = wareIconOf(ware);
    }
}
