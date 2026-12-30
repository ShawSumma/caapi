module plugins.ship.materials;

import base.list : List;
import common.material : Material;
import common.worldgen.greattree : GreatTree;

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
    List!(Material, SPINS) spinControls;
    List!(Material, WAYS_DOWN) downSigns;
    Material hingeSign;
    Material shipSign;
    List!(Material, DECK_SIGNS) deckSigns;
    Material moonAltar;
    Material moonOffering;
    Material haze;
    Material templeStone;
    Material templeFlame;
    List!(Material, AURORA_COLORS) auroras;
    Material roofChest;
    Material sulfurCrust;
    Material ventFire;
    Material ventBloom;
    List!(Material, MOST_CROPS) crops;
    Material locker;
    Material pamphlet;
    List!(Material, MOST_SHOP_PIECES) lightShop;
    List!(Material, MOST_SHOP_PIECES) middleShop;
    List!(Material, CABIN_TRIMS) decks;
    List!(Material, CABIN_TRIMS) furnitures;
    List!(Material, CABIN_TRIMS) seats;
    List!(Material, CABIN_TRIMS) metals;
    List!(Material, CABIN_TRIMS) papers;
    Material weightBand;
    GreatTree arch;
    List!(Material, MOST_SHACK_WALLS) shackWalls;
    Material mastCounter;
    Material mastLamp;
    List!(Material, MAST_PLACES) mastDigits;
}

enum size_t MOST_SHACK_WALLS = 6;
enum size_t MAST_PLACES = 3;

enum size_t CABIN_TRIMS = 3;
enum size_t SPINS = 2;
enum size_t WAYS_DOWN = 4;
enum size_t DECK_SIGNS = 4;
enum size_t AURORA_COLORS = 7;

struct Trim {
    Material deck;
    Material furniture;
    Material seat;
    Material metal;
    Material paper;
}

Trim trimOf(uint cabin, ref const Materials materials) {
    return Trim(materials.decks.items[cabin], materials.furnitures.items[cabin], materials.seats.items[cabin], materials.metals.items[cabin], materials.papers.items[cabin]);
}

enum size_t MOST_CROPS = 8;
enum size_t MOST_SHOP_PIECES = 4;
