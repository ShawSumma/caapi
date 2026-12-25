module plugins.worlds.templedesign;

import contract.binding : List, bound;
import contract.content : Content;
import contract.material : Material;
import plugins.turtle.turtle : Found, floorDiv;
import plugins.turtle.vectors : Vec;

enum size_t MOST_TEMPLE_STONES = 8;
enum int COLUMN = 1;
enum int PITCH = 3 * COLUMN;
enum int SHAFT = 5 * COLUMN;
enum int ABACUS_OUT = COLUMN;
enum int LEDGE = COLUMN;
enum int WALL = COLUMN;
enum int CORNICE_OUT = 2 * COLUMN;
enum int STEPS = 3;
enum int TREAD = 2;
enum int COURT = 2;
enum int APRON = 6;
enum int APPROACH = 4;
enum int APPROACH_HEADROOM = 3;
enum int PRONAOS = 2;
enum int DOOR_HALF = 1;
enum int DOOR_HIGH = 4;
enum int RAKE_IN = 2;
enum int RIDGE_HALF = 2;
enum int PLINTH_HALF = 1;
enum int ALTAR_FROM_WALL = 2;
enum int OFFERING_AHEAD = 2;
enum int STAND_AHEAD = 2;
enum double STAND_OVER = 1.5;
enum int DOOR_FLAME_HIGH = 2;
enum int SCONCE_HIGH = 3;
enum size_t MOST_APPROACH = 24;

struct TempleStone {
    Material stone;
    Material roof;
}

struct TempleMaterials {
    List!(TempleStone, MOST_TEMPLE_STONES) stones;
    Material frieze;
    Material iron;
    Material altar;
    Material offering;
    Material flame;
    double odds;
}

TempleMaterials templesOf(const(Content)* content) {
    return content.bound!TempleMaterials("worlds:temples");
}

enum Part : ubyte {
    outside,
    air,
    stone,
    frieze,
    roof,
    iron,
    altar,
    offering,
    flame,
    footing,
}

struct Layout {
    int across;
    int along;
    int shaftX;
    int shaftY;
    int stylobateX;
    int stylobateY;
    int baseX;
    int baseY;
    int courtX;
    int courtY;
    int apron;
    int approach;
    int footing;
    int wallX;
    int inner;
    int backWall;
    int antae;
    int frontWall;
    int altarY;
    int offeringY;
    int sconceY;
    int ceiling;
    int frieze;
    int cornice;
    int roof;
    int ridge;
    int top;
    int corniceX;
    int corniceY;
    int roofX;
}

Layout layoutOf()(int cells) {
    Layout made;
    int half = cells / 2;
    int reach = half - COURT - (STEPS - 1) * TREAD - LEDGE;
    int across = (2 * reach - 1) / PITCH + 1;
    if (across % 2 == 1) {
        across -= 1;
    }
    made.across = across;
    made.along = 2 * across + 1;
    made.shaftX = (PITCH * (across - 1) + 1) / 2;
    made.shaftY = PITCH * (made.along - 1) / 2;
    made.stylobateX = made.shaftX + LEDGE;
    made.stylobateY = made.shaftY + LEDGE;
    made.baseX = made.stylobateX + (STEPS - 1) * TREAD;
    made.baseY = made.stylobateY + (STEPS - 1) * TREAD;
    made.courtX = made.baseX + COURT;
    made.courtY = made.baseY + COURT;
    made.apron = made.courtY + APRON;
    made.approach = made.apron + APPROACH;
    made.footing = half;
    made.wallX = made.shaftX - PITCH + WALL;
    made.inner = made.wallX - WALL;
    made.backWall = -(made.shaftY - COLUMN - WALL);
    made.antae = made.shaftY - PITCH;
    made.frontWall = made.antae - 1 - PRONAOS;
    made.altarY = made.backWall + ALTAR_FROM_WALL;
    made.offeringY = made.altarY + OFFERING_AHEAD;
    made.sconceY = (made.offeringY + made.frontWall) / 2;
    made.ceiling = SHAFT + COLUMN;
    made.frieze = made.ceiling + COLUMN;
    made.cornice = made.frieze + COLUMN;
    made.roof = made.cornice + COLUMN;
    made.ridge = made.roof + COLUMN;
    made.top = made.ridge + COLUMN;
    made.corniceX = made.shaftX + CORNICE_OUT;
    made.corniceY = made.shaftY + CORNICE_OUT;
    made.roofX = made.corniceX - RAKE_IN;
    return made;
}

bool isWithinX()(int x, int half) {
    return x >= -half && x < half;
}

bool isWithinY()(int y, int half) {
    return y >= -half && y <= half;
}

int columnX()(ref const Layout layout, int i) {
    return -layout.shaftX + PITCH * i;
}

int columnY()(ref const Layout layout, int j) {
    return -layout.shaftY + PITCH * j;
}

bool isRingColumn()(ref const Layout layout, int i, int j) {
    return i == 0 || i == layout.across - 1 || j == 0 || j == layout.along - 1;
}

bool isColumn()(ref const Layout layout, int i, int j) {
    return isRingColumn(layout, i, j) || (j == layout.along - 2 && (i == 1 || i == layout.across - 2));
}

Vec standOf()(ref const Layout layout) {
    return Vec(0, layout.offeringY + STAND_AHEAD + 0.5, STAND_OVER);
}

Vec altarSpotOf()(ref const Layout layout) {
    return Vec(0.5, layout.altarY + 0.5, 1.5);
}

Vec offeringSpotOf()(ref const Layout layout) {
    return Vec(0.5, layout.offeringY + 0.5, 0.5);
}

struct Approach {
    Found found;
    int length;
    int[MOST_APPROACH] top;
}

struct Temple {
    Approach approach;
    Found found;
    double[16] anchor;
    int front = 1;
    int cells;
    double face = 0;
    TempleStone stone;
    Layout layout;
    const(TempleMaterials)* materials;
}

bool isColumnAt()(ref const Temple temple, int x, int y, int z) {
    const(Layout)* layout = &temple.layout;
    int i = floorDiv(x + layout.shaftX + ABACUS_OUT, PITCH);
    int j = floorDiv(y + layout.shaftY + ABACUS_OUT, PITCH);
    if (i < 0 || i >= layout.across || j < 0 || j >= layout.along || !isColumn(*layout, i, j)) {
        return false;
    } else if (z < SHAFT) {
        return x == columnX(*layout, i) && y == columnY(*layout, j);
    } else {
        return z == SHAFT && isCapitalAt(*layout, i, j, x - columnX(*layout, i), y - columnY(*layout, j));
    }
}

bool isCapitalAt()(ref const Layout layout, int i, int j, int dx, int dy) {
    return (dx == 0 || !isColumnIn(layout, i + dx, j)) && (dy == 0 || !isColumnIn(layout, i, j + dy));
}

bool isColumnIn()(ref const Layout layout, int i, int j) {
    return i >= 0 && i < layout.across && j >= 0 && j < layout.along && isColumn(layout, i, j);
}

bool isWallAt()(ref const Layout layout, int x, int y, int z) {
    if ((x == -layout.wallX || x == layout.wallX - 1) && y >= layout.backWall && y <= layout.antae) {
        return true;
    } else if (y == layout.backWall) {
        return isWithinX(x, layout.wallX);
    } else if (y == layout.frontWall) {
        return isWithinX(x, layout.inner) && !(isWithinX(x, DOOR_HALF) && z < DOOR_HIGH);
    } else {
        return false;
    }
}

bool isBetweenColumns()(ref const Temple temple, int x, int y) {
    const(Layout)* layout = &temple.layout;
    if ((x == -layout.shaftX || x == layout.shaftX - 1) && isWithinY(y, layout.shaftY) && (y + layout.shaftY) % PITCH != 0) {
        return true;
    } else {
        return (y == -layout.shaftY || y == layout.shaftY) && isWithinX(x, layout.shaftX) && (x + layout.shaftX) % PITCH != 0;
    }
}

bool isFlameAt()(ref const Temple temple, int x, int y, int z) {
    const(Layout)* layout = &temple.layout;
    if (z == SHAFT - 1) {
        return isBetweenColumns(temple, x, y);
    } else if (z == DOOR_FLAME_HIGH && y == layout.frontWall + 1) {
        return x == -layout.inner || x == layout.inner - 1;
    } else if (z == SCONCE_HIGH && (y == layout.offeringY || y == layout.sconceY)) {
        return x == -layout.inner || x == layout.inner - 1;
    } else {
        return false;
    }
}

bool isTriglyphAt()(ref const Layout layout, int x, int y) {
    if ((x == -layout.shaftX || x == layout.shaftX - 1) && (y + layout.shaftY) % PITCH == 0) {
        return true;
    } else {
        return (y == -layout.shaftY || y == layout.shaftY) && (x + layout.shaftX) % PITCH == 0;
    }
}

bool isAcroterionAt()(ref const Layout layout, int x, int y) {
    return (x == -layout.corniceX || x == layout.corniceX - 1) && (y == -layout.corniceY || y == layout.corniceY);
}

Part stepPart()(ref const Temple temple, int x, int y, int z) {
    const(Layout)* layout = &temple.layout;
    int inset = (z + STEPS) * TREAD;
    if (isWithinX(x, layout.baseX - inset) && isWithinY(y, layout.baseY - inset)) {
        return Part.stone;
    } else {
        return Part.air;
    }
}

Part lowerPart()(ref const Temple temple, int x, int y, int z) {
    const(Layout)* layout = &temple.layout;
    if (isColumnAt(temple, x, y, z) || isWallAt(*layout, x, y, z)) {
        return Part.stone;
    } else if (z == 0 && y == layout.altarY && isWithinX(x, PLINTH_HALF)) {
        return Part.iron;
    } else if (z == 1 && y == layout.altarY && x == 0) {
        return Part.altar;
    } else if (z == 0 && y == layout.offeringY && x == 0) {
        return Part.offering;
    } else if (isFlameAt(temple, x, y, z)) {
        return Part.flame;
    } else {
        return Part.air;
    }
}

Part upperPart()(ref const Temple temple, int x, int y, int z) {
    const(Layout)* layout = &temple.layout;
    if (z < layout.cornice) {
        if (!isWithinX(x, layout.shaftX) || !isWithinY(y, layout.shaftY)) {
            return Part.air;
        } else if (z == layout.frieze && isTriglyphAt(*layout, x, y)) {
            return Part.frieze;
        } else {
            return Part.stone;
        }
    } else if (z == layout.cornice) {
        if (isWithinX(x, layout.corniceX) && isWithinY(y, layout.corniceY)) {
            return Part.stone;
        } else {
            return Part.air;
        }
    } else if (z == layout.roof && isAcroterionAt(*layout, x, y)) {
        return Part.flame;
    } else {
        int half = layout.roofX;
        if (z == layout.ridge) {
            half = RIDGE_HALF;
        }
        if (!isWithinX(x, half) || !isWithinY(y, layout.corniceY)) {
            return Part.air;
        } else if (y == -layout.corniceY || y == layout.corniceY) {
            return Part.stone;
        } else {
            return Part.roof;
        }
    }
}

Part partAt()(ref const Temple temple, int x, int y, int z) {
    const(Layout)* layout = &temple.layout;
    if (z < -layout.footing || z >= layout.top) {
        return Part.outside;
    } else if (isWithinX(x, layout.courtX) && isWithinY(y, layout.courtY)) {
        return courtPart(temple, x, y, z);
    } else if (isWithinX(x, layout.baseX) && y > layout.courtY && y <= layout.courtY + temple.approach.length) {
        return approachPart(temple.approach.top[y - layout.courtY - 1], z);
    } else {
        return Part.outside;
    }
}

Part approachPart()(int top, int z) {
    if (z < top - 1) {
        return Part.footing;
    } else if (z < top) {
        return Part.stone;
    } else if (z < top + APPROACH_HEADROOM) {
        return Part.air;
    } else {
        return Part.outside;
    }
}

Part pavedPart()(int z) {
    if (z < -STEPS - 1) {
        return Part.footing;
    } else if (z < -STEPS) {
        return Part.stone;
    } else {
        return Part.outside;
    }
}

Part courtPart()(ref const Temple temple, int x, int y, int z) {
    const(Layout)* layout = &temple.layout;
    if (z < -STEPS) {
        return pavedPart(z);
    } else if (z < 0) {
        return stepPart(temple, x, y, z);
    } else if (z < layout.ceiling) {
        return lowerPart(temple, x, y, z);
    } else {
        return upperPart(temple, x, y, z);
    }
}

Material materialOf(ref const Temple temple, Part part) {
    final switch (part) {
        case Part.outside:
        case Part.air:
            return Material.none;
        case Part.stone:
        case Part.footing:
            return temple.stone.stone;
        case Part.frieze:
            return temple.materials.frieze;
        case Part.roof:
            return temple.stone.roof;
        case Part.iron:
            return temple.materials.iron;
        case Part.altar:
            return temple.materials.altar;
        case Part.offering:
            return temple.materials.offering;
        case Part.flame:
            return temple.materials.flame;
    }
}
