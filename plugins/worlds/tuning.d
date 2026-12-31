module plugins.worlds.tuning;

import common.material : Material;
import common.worldgen.grounds : VoidWorld;
import plugins.arbor.arbor : Arbor;
import caves = plugins.caves.graph;
import plugins.caves.tables : Caves;
import plugins.circuits.standing : StandingCircuit;
import plugins.escher.escher : Escher;
import plugins.grounds.grounds : GroundTables;
import plugins.lattice.weave : Lattice;
import plugins.palace.palace : PalaceMaterials = Materials;
import plugins.ship.tables : Ship;
import plugins.staircases.staircases : StairMaterials = Materials;
import plugins.worlds.finds : FindsMaterials;
import plugins.worlds.ruins : RuinMaterials;
import plugins.worlds.templedesign : TempleMaterials;
import plugins.worlds.towers : TowerMaterials;

struct Tuning {
    double riseOdds = 0.015;
    double treeOdds = 0.0055;
    double towerOdds = 0.5;
    double crownOdds = 0.03;
    double palaceOdds = 0.15;
    double mazeOdds = 0.004;
    int mazeEdges = 7;
    double rootCrust = 5.6;
    double rootThinCrust = 2;
    double risenCrust = 3.4;
    double rootAbyss = 17;
    double risenAbyss = 14;
    double libraryCrust = 1.5;
    double libraryAbyss = 9;
    double shipOdds = 0.009;
    double shipLowest = -0.2;
    double shipHighest = 0.2;
    double staircaseOdds = 0.25;
    double counterOdds = 0.5;
}

struct Fixtures {
    Material watchLamp;
    Material trail;
    Material cairn;
    Material ladder;
    Material mazeChest;
    Material collatingDesk;
    const(StandingCircuit)* counter;
    Material counterNotice;
}

struct Voids {
    VoidWorld regions;
    VoidWorld books;
}

struct Built {
    const(Caves)* caves;
    const(Lattice)* lattice;
    const(PalaceMaterials)* palace;
    const(Ship)* ship;
    const(Arbor)* arbor;
    const(Escher)* escher;
    const(StairMaterials)* staircases;
}

struct Worlds {
    GroundTables groundTables;
    Built built;
    FindsMaterials finds;
    RuinMaterials ruins;
    TempleMaterials temples;
    TowerMaterials towers;
    Tuning tuning;
    Fixtures fixtures;
    Voids voids;
}

struct Land {
    caves.Root root;
    const(Worlds)* worlds;
}
