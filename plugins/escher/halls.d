module plugins.escher.halls;

import core.stdc.math : cos, floor, sin, sqrt;
import common.material : Material;
import common.worldgen.site : Span;
import plugins.escher.escher : CEILING, FLOOR, Half, Materials, SIDE, Stonework, layer;
import plugins.turtle.turtle : PI, TREAD_DEPTH, at, between, middle, middleCell, mixed, roll;

enum ulong FLOOR_SALT = 0x464C4F52;
enum ulong CEILING_SALT = 0x4345494C;
enum ulong COLUMN_SALT = 0x434F4C55;
enum ulong SIZE_SALT = 0x53495A45;
enum ulong STONE_SALT = 0x53544F4E;
enum ulong CHEST_SALT = 0x43484553;
enum double COLUMN_ODDS = 0.5;
enum double CHEST_ODDS = 0.5;
enum Span FIELD_X = Span(-4, 7);
enum Span FIELD_Y = Span(-8, 3);
enum int RING = 2;
enum int MOST_RINGS = 3;
enum int BALCONY_HIGH = 4;
enum Span BALCONY_BACK = Span(-SIDE, -SIDE + 3);
enum Span BALCONY_SIDE = Span(SIDE - 4, SIDE - 1);
enum int CLIMB_FROM = -SIDE;
enum int CLIMB_END = CLIMB_FROM + RING * BALCONY_HIGH;
enum int DESCENT_FROM = SIDE - RING * BALCONY_HIGH;
enum double LEAST_BALL = 1.6;
enum double MOST_BALL = 2.6;
enum ulong TRUNK_SALT = 0x5452554E;
enum ulong CLUMP_SALT = 0x434C554D;
enum ulong TURN_SALT = 0x5455524E;
enum ulong OUT_SALT = 0x4F555453;
enum ulong OVER_SALT = 0x4F564552;
enum ulong LEAF_SALT = 0x4C454146;
enum int LEAST_TRUNK = 2;
enum int TRUNK_CHOICES = 2;
enum int CLUMPS = 5;
enum double LEAST_OUT = 0.6;
enum double MOST_OUT = 2.4;
enum double LEAST_CLUMP = 1.4;
enum double MOST_CLUMP = 2.1;
enum double LEAF_CORE = 0.6;
enum double LEAF_ODDS = 0.5;
immutable Span[3] COLUMN_X = [Span(6, 7), Span(6, 7), Span(-8, -7)];
immutable Span[3] COLUMN_Y = [Span(6, 7), Span(-8, -7), Span(-8, -7)];

enum Surface : ubyte {
    floor,
    ceiling,
}

enum Piece : ubyte {
    court,
    stage,
    pool,
    grove,
    balcony,
}

immutable Piece[6] ON_FLOORS = [Piece.balcony, Piece.balcony, Piece.court, Piece.stage, Piece.pool, Piece.grove];
immutable Piece[4] ON_CEILINGS = [Piece.court, Piece.stage, Piece.pool, Piece.grove];
immutable Piece[3] ON_HUNG_FLOORS = [Piece.balcony, Piece.stage, Piece.grove];
immutable Piece[2] ON_HUNG_CEILINGS = [Piece.stage, Piece.grove];

immutable Piece[2] ON_LOWEST_FLOORS = [Piece.stage, Piece.grove];

enum Setting : ubyte {
    inRock,
    hung,
    lowest,
}

struct Lay {
    const(Half)* half;
    const(Materials)* materials;
    const(Stonework)* stone;
    Surface surface;
    ulong hash;

    int heightOf(int over) const {
        final switch (surface) {
            case Surface.floor:
                return FLOOR + over;
            case Surface.ceiling:
                return CEILING - over;
        }
    }

    void slab(Material material, Span x, Span y, int low, int high) const {
        final switch (surface) {
            case Surface.floor:
                layer(*half, material, x, y, heightOf(low), heightOf(high));
                break;
            case Surface.ceiling:
                layer(*half, material, x, y, heightOf(high), heightOf(low));
                break;
        }
    }
}

Span inset(Span span, int by) {
    return Span(span.low + by, span.high - by);
}

struct Round {
    double x = 0;
    double y = 0;
    double over = 0;
    double radius = 0;

    double awayAt(int cellX, int cellY, int cellOver) const {
        double across = cellX + 0.5 - x;
        double along = cellY + 0.5 - y;
        double up = cellOver + 0.5 - over;
        return sqrt(across * across + along * along + up * up) / radius;
    }
}

Span reachOf(double middle, double radius) {
    return Span(cast(int) floor(middle - radius), cast(int) floor(middle + radius));
}

void eachCellIn(alias work)(ref const Round round) {
    Span ys = reachOf(round.y, round.radius);
    Span xs = reachOf(round.x, round.radius);
    Span overs = reachOf(round.over, round.radius);
    foreach (over; overs.low .. overs.high + 1) {
        foreach (y; ys.low .. ys.high + 1) {
            foreach (x; xs.low .. xs.high + 1) {
                if (round.awayAt(x, y, over) < 1) {
                    work(x, y, over);
                }
            }
        }
    }
}

void ball(ref const Lay lay, int over, Material material) {
    double size = between(lay.hash, SIZE_SALT, LEAST_BALL, MOST_BALL);
    Round round = Round(middle(FIELD_X), middle(FIELD_Y), over + size, size);
    void layCell(int x, int y, int height) {
        lay.slab(material, at(x), at(y), height, height);
    }
    eachCellIn!layCell(round);
}

ulong leafHash(ulong clump, int x, int y, int over) {
    return mixed(mixed(mixed(clump, x), y), over);
}

void foliage(ref const Lay lay, ref const Round round, ulong clump) {
    void leaf(int x, int y, int over) {
        if (round.awayAt(x, y, over) < LEAF_CORE || roll(leafHash(clump, x, y, over), LEAF_SALT) < LEAF_ODDS) {
            lay.slab(lay.materials.leaves, at(x), at(y), over, over);
        }
    }
    eachCellIn!leaf(round);
}

void tree(ref const Lay lay, int x, int y, int foot) {
    int top = foot + LEAST_TRUNK + cast(int)(mixed(lay.hash, TRUNK_SALT) % TRUNK_CHOICES);
    foreach (index; 0 .. CLUMPS) {
        ulong clump = mixed(lay.hash, CLUMP_SALT + index);
        double turned = 2 * PI * (index + roll(clump, TURN_SALT)) / CLUMPS;
        double aside = between(clump, OUT_SALT, LEAST_OUT, MOST_OUT);
        Round round = Round(x + 0.5 + aside * cos(turned), y + 0.5 + aside * sin(turned), top + between(clump, OVER_SALT, 0, 1), between(clump, SIZE_SALT, LEAST_CLUMP, MOST_CLUMP));
        foliage(lay, round, clump);
        lay.slab(lay.materials.wood, at(cast(int) floor((x + 0.5 + round.x) / 2)), at(cast(int) floor((y + 0.5 + round.y) / 2)), top - 1, top - 1);
    }
    lay.slab(lay.materials.wood, at(x), at(y), foot, top);
}

void court(ref const Lay lay) {
    int rings = MOST_RINGS - cast(int)(mixed(lay.hash, SIZE_SALT) % 2);
    foreach (ring; 1 .. rings + 1) {
        Span x = inset(FIELD_X, RING * (ring - 1));
        Span y = inset(FIELD_Y, RING * (ring - 1));
        lay.slab(Material.none, x, y, 1 - ring, 0);
        lay.slab(lay.stone.trim, x, y, -ring, -ring);
        lay.slab(lay.stone.floor, inset(x, 1), inset(y, 1), -ring, -ring);
    }
    if (rings < MOST_RINGS) {
        ball(lay, 1 - rings, lay.stone.trim);
    } else {
        Span x = inset(FIELD_X, RING * rings - 1);
        Span y = inset(FIELD_Y, RING * rings - 1);
        lay.slab(lay.materials.light, x, y, -rings, -rings);
    }
}

int stageRings(Surface surface) {
    final switch (surface) {
        case Surface.floor:
            return 2;
        case Surface.ceiling:
            return 1;
    }
}

void stage(ref const Lay lay) {
    int rings = stageRings(lay.surface);
    foreach (ring; 1 .. rings + 1) {
        lay.slab(lay.stone.trim, inset(FIELD_X, RING * ring), inset(FIELD_Y, RING * ring), ring, ring);
    }
    ball(lay, rings + 1, lay.stone.wall);
}

void pool(ref const Lay lay) {
    lay.slab(lay.stone.trim, FIELD_X, FIELD_Y, -2, 0);
    Span x = inset(FIELD_X, 1);
    Span y = inset(FIELD_Y, 1);
    lay.slab(lay.materials.water, x, y, -1, 0);
    int from = x.low + 1;
    int along = y.low + 1;
    while (from < x.high && along < y.high) {
        lay.slab(lay.stone.trim, Span(from, from + 1), Span(along, along + 1), -1, 0);
        from += RING + 1;
        along += RING + 1;
    }
}

void grove(ref const Lay lay) {
    Span x = inset(FIELD_X, RING);
    Span y = inset(FIELD_Y, RING);
    lay.slab(lay.stone.trim, x, y, 1, 1);
    lay.slab(lay.materials.soil, inset(x, 1), inset(y, 1), 1, 1);
    tree(lay, middleCell(x), middleCell(y), 2);
}

void balcony(ref const Lay lay) {
    foreach (step; 0 .. BALCONY_HIGH) {
        int up = CLIMB_FROM + RING * step;
        int down = SIDE - 1 - RING * step;
        lay.slab(lay.materials.tread, Span(up, up + RING - 1), BALCONY_BACK, 1, step + 1);
        lay.slab(lay.materials.tread, BALCONY_SIDE, Span(down - RING + 1, down), 1, step + 1);
    }
    lay.slab(lay.stone.trim, Span(CLIMB_END, BALCONY_SIDE.high), BALCONY_BACK, BALCONY_HIGH, BALCONY_HIGH);
    lay.slab(lay.stone.trim, BALCONY_SIDE, Span(BALCONY_BACK.low, DESCENT_FROM - 1), BALCONY_HIGH, BALCONY_HIGH);
    if (roll(lay.hash, CHEST_SALT) < CHEST_ODDS) {
        lay.slab(lay.materials.chest, at(BALCONY_SIDE.high), at(BALCONY_BACK.low), BALCONY_HIGH + 1, BALCONY_HIGH + 1);
    }
}

void columns(ref const Half half, Material shaft, Material capital) {
    foreach (index, x; COLUMN_X) {
        Span y = COLUMN_Y[index];
        layer(half, shaft, x, y, FLOOR + 1, CEILING - 1);
        layer(half, capital, Span(x.low - 1, x.high + 1), Span(y.low - 1, y.high + 1), FLOOR + 1, FLOOR + 1);
        layer(half, capital, Span(x.low - 1, x.high + 1), Span(y.low - 1, y.high + 1), CEILING - 1, CEILING - 1);
    }
}

void piece(ref const Lay lay, Piece chosen) {
    final switch (chosen) {
        case Piece.court:
            court(lay);
            break;
        case Piece.stage:
            stage(lay);
            break;
        case Piece.pool:
            pool(lay);
            break;
        case Piece.grove:
            grove(lay);
            break;
        case Piece.balcony:
            balcony(lay);
            break;
    }
}

Piece chosenFrom(const(Piece)[] pieces, ulong hash) {
    return pieces[hash % pieces.length];
}

ref const(Stonework) stoneworkOf(ulong vertex, ref const Materials materials) {
    return materials.stoneworks.slice()[mixed(vertex, STONE_SALT) % materials.stoneworks.count];
}

void ceilingPiece(ref const Half half, ulong vertex, Setting setting, ref const Materials materials) {
    Lay lay = Lay(&half, &materials, &stoneworkOf(vertex, materials), Surface.ceiling, mixed(vertex, CEILING_SALT));
    final switch (setting) {
        case Setting.inRock:
            piece(lay, chosenFrom(ON_CEILINGS[], lay.hash));
            break;
        case Setting.hung:
        case Setting.lowest:
            piece(lay, chosenFrom(ON_HUNG_CEILINGS[], lay.hash));
            break;
    }
}

Piece floorPieceOf(ulong vertex, Setting setting) {
    final switch (setting) {
        case Setting.inRock:
            return chosenFrom(ON_FLOORS[], mixed(vertex, FLOOR_SALT));
        case Setting.hung:
            return chosenFrom(ON_HUNG_FLOORS[], mixed(vertex, FLOOR_SALT));
        case Setting.lowest:
            return chosenFrom(ON_LOWEST_FLOORS[], mixed(vertex, FLOOR_SALT));
    }
}

enum Span RAINBOW_LANE = Span(4, SIDE - 1);
enum Span RAINBOW_OPENING = Span(2, SIDE - 1);

void rainbowUp(ref const Half half, ref const Materials materials) {
    layer(half, Material.none, RAINBOW_OPENING, RAINBOW_LANE, FLOOR, FLOOR);
    foreach (step; 0 .. half.cells + FLOOR) {
        int top = FLOOR - 1 - step;
        int from = SIDE - TREAD_DEPTH * (step + 1);
        foreach (int index, band; materials.bands) {
            layer(half, band, Span(from, from + TREAD_DEPTH - 1), RAINBOW_LANE, top - index, top - index);
        }
    }
}

void floorPiece(ref const Half half, ulong vertex, Setting setting, ref const Materials materials) {
    Lay lay = Lay(&half, &materials, &stoneworkOf(vertex, materials), Surface.floor, mixed(vertex, FLOOR_SALT));
    Piece chosen = floorPieceOf(vertex, setting);
    if (chosen != Piece.balcony && setting != Setting.lowest && roll(vertex, COLUMN_SALT) < COLUMN_ODDS) {
        columns(half, lay.stone.wall, lay.stone.trim);
    }
    piece(lay, chosen);
}
