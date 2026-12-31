module plugins.ship.materials;

import base.own : Own;
import common.material : Material;
import common.worldgen.greattree : GreatTree;

enum size_t MAST_PLACES = 3;
enum size_t SPINS = 2;
enum size_t WAYS_DOWN = 4;
enum size_t AURORA_COLORS = 7;

struct Materials {
    Material door;
    Material track;
    Material lever;
    Material wire;
    Material signalLamp;
    Material hull;
    Material deck;
    Material rail;
    Material lamp;
    Material window;
    Material band;
    Material furniture;
    Material soil;
    Material seat;
    Material metal;
    Material paper;
    Material tank;
    Material foam;
    Material plaza;
    Material leg;
    Material footStep;
    Material mastStone;
    Material towerStone;
    Material sunlight;
    Material groveWood;
    Material groveLeaves;
    Material townWall;
    Material townRoof;
    Material townPath;
    Material townChest;
    Material pane;
    Material cloud;
    Material ringIce;
    Material carRail;
    Material car;
    Material launchCar;
    Own!Material spinControls;
    Own!Material downSigns;
    Material hingeSign;
    Material shipSign;
    Own!Material deckSigns;
    Own!Material roomSigns;
    Material moonAltar;
    Material moonOffering;
    Material haze;
    Material templeStone;
    Material templeFlame;
    Own!Material auroras;
    Material roofChest;
    Material sulfurCrust;
    Material ventFire;
    Material ventBloom;
    Own!Material crops;
    Material locker;
    Material pamphlet;
    Own!Material lightShop;
    Own!Material middleShop;
    Own!Material decks;
    Own!Material furnitures;
    Own!Material seats;
    Own!Material metals;
    Own!Material papers;
    Material weightBand;
    GreatTree arch;
    Own!Material shackWalls;
    Material mastCounter;
    Material mastLamp;
    Own!Material mastDigits;
}

struct Trim {
    Material deck;
    Material furniture;
    Material seat;
    Material metal;
    Material paper;
}

Trim trimOf(uint cabin, ref const Materials materials) {
    return Trim(materials.decks.at(cabin), materials.furnitures.at(cabin), materials.seats.at(cabin), materials.metals.at(cabin), materials.papers.at(cabin));
}
