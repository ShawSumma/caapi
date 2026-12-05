module plugins.ship.materials;

import plugins.api.api : Material;
import plugins.api.binding : List, bound;
import plugins.api.content : Content;

struct Materials {
    Material door;
    Material foundersPlate;
    Material anchorPlate;
    Material track;
    Material meter;
    Material reference;
    Material plateA1;
    Material plateA3;
    Material plateB2;
    Material plateP1;
    Material handleRest;
    Material deadLamp;
    Material busCard;
    Material conversionGauge;
    Material pumpGauge;
    Material logbook;
    Material airBoard;
    Material lockScale;
    Material stackConsole;
    Material breakerClosed;
    Material breakerOpen;
    Material valveHalf;
    Material valveFull;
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
    Material pane;
    Material cloud;
    Material haze;
    Material templeStone;
    Material templeFlame;
    List!(Material, AURORA_COLORS) auroras;
    Material kickFrame;
    Material sulfurCrust;
    Material ventFire;
    Material ventBloom;
    List!(Material, MOST_CROPS) crops;
    List!(Material, MOST_SHOP_PIECES) lightShop;
    List!(Material, MOST_SHOP_PIECES) middleShop;
    List!(Material, DIGITS) digits;
    List!(Material, CABIN_TRIMS) decks;
    List!(Material, CABIN_TRIMS) furnitures;
    List!(Material, CABIN_TRIMS) seats;
    List!(Material, CABIN_TRIMS) metals;
    List!(Material, CABIN_TRIMS) papers;
    Material weightBand;
}

enum size_t CABIN_TRIMS = 3;
enum size_t AURORA_COLORS = 4;

struct Trim {
    Material deck;
    Material furniture;
    Material seat;
    Material metal;
    Material paper;
}

Trim trimOf(uint cabin) {
    return Trim(materials.decks.items[cabin], materials.furnitures.items[cabin], materials.seats.items[cabin], materials.metals.items[cabin], materials.papers.items[cabin]);
}

enum size_t DIGITS = 10;
enum size_t MOST_CROPS = 8;
enum size_t MOST_SHOP_PIECES = 4;

__gshared Materials materials;

void resolveMaterials(const(Content)* content) {
    materials = content.bound!Materials("ship:materials");
}
