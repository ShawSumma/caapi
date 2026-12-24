module plugins.worlds.tuning;

import contract.material : Material;
import box = plugins.box.box;
import plugins.canopy.canopy : Canopy;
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
import plugins.worlds.temples : TempleMaterials;
import plugins.worlds.underground : GroundRules, RisenLibrary, Voids;

enum Pass : ubyte {
    paint,
    lamps,
}

struct Tuning {
    double riseOdds;
    double treeOdds;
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
}

struct Worlds {
    GroundTables groundTables;
    box.Palettes palettes;
    Caves caves;
    Lattice lattice;
    PalaceMaterials palace;
    ShipMaterials ship;
    FindsMaterials finds;
    RuinMaterials ruins;
    TempleMaterials temples;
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
