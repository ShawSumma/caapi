module plugins.worlds.tuning;

import contract.material : Material;
import plugins.canopy.plan : Canopy;
import caves = plugins.caves.graph;
import plugins.caves.tables : Caves;
import plugins.escher.escher : Escher;
import plugins.grounds.grounds : GroundTables;
import plugins.lattice.weave : Lattice;
import plugins.palace.palace : PalaceMaterials = Materials;
import plugins.ship.materials : ShipMaterials = Materials;
import plugins.staircases.staircases : StairMaterials = Materials;
import plugins.turtle.turtle : Hashes;
import plugins.worlds.finds : FindsMaterials;
import plugins.worlds.ruins : RuinMaterials;
import plugins.worlds.sights : GroundSights;
import plugins.worlds.templedesign : TempleMaterials;
import plugins.worlds.towers : TowerMaterials;
import plugins.worlds.underground : GroundRules, RisenLibrary, Voids;

struct Tuning {
    double riseOdds;
    double treeOdds;
    double canopyOdds;
    double towerOdds;
    double crownOdds;
    double palaceOdds;
    double mazeOdds;
    int mazeEdges;
    double rootCrust;
    double rootThinCrust;
    double risenCrust;
    double rootAbyss;
    double risenAbyss;
    double libraryCrust;
    double libraryAbyss;
    double shipOdds;
    double shipLowest;
    double shipHighest;
    double staircaseOdds;
}

struct Fixtures {
    Material watchLamp;
    Material trail;
    Material cairn;
    Material ladder;
    Material mazeChest;
}

struct Worlds {
    GroundTables groundTables;
    Caves caves;
    Lattice lattice;
    PalaceMaterials palace;
    ShipMaterials ship;
    FindsMaterials finds;
    RuinMaterials ruins;
    TempleMaterials temples;
    TowerMaterials towers;
    Canopy canopy;
    Escher escher;
    StairMaterials staircases;
    Tuning tuning;
    Fixtures fixtures;
    Voids voids;
    RisenLibrary library;
    GroundRules grounds;
    GroundSights sights;
}

struct Land {
    caves.Root root;
    const(Worlds)* worlds;
    Hashes standing;
}
