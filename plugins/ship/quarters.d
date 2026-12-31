module plugins.ship.quarters;

import common.material : Material;
import common.worldgen.site : SitePart, Span;
import plugins.ship.materials : Materials, Trim;
import plugins.ship.plan : DECK_PITCH;
import plugins.turtle.turtle : Turtle, at, boxOf, mixed;

enum int CABIN_CELLS = 8;
enum int CORRIDOR_WALL = 7;
enum Span CABIN_DOOR = Span(3, 4);
enum Span CORRIDOR_LAMP = Span(6, 7);
enum int ROOM_TOP = DECK_PITCH - 1;
enum ulong QUARTERS_SALT = 0x5155_4152;

enum Quarters : ubyte {
    single,
    bunks,
    study,
    garden,
    nook,
}

enum Side : ubyte {
    low,
    high,
}

struct Cabin {
    Turtle site;
    Side side;
    int floor;
    int from;

    Span outward(Span deep) const {
        Span column = (cast(Turtle) site).column();
        final switch (side) {
            case Side.low:
                return Span(column.low + 1 + deep.low, column.low + 1 + deep.high);
            case Side.high:
                return Span(column.high - 1 - deep.high, column.high - 1 - deep.low);
        }
    }

    void put(Material material, Span deep, Span high, Span along) {
        site.paint(material, boxOf(outward(deep), Span(floor + high.low, floor + high.high), Span(from + along.low, from + along.high)));
    }
}

void quarters(Turtle site, int floor, Trim trim, ref const Materials materials) {
    ulong hash = site.probeHash(SitePart.edge);
    foreach (side; 0 .. Side.max + 1) {
        foreach (index; 0 .. site.edgeCells() / CABIN_CELLS) {
            ulong own = mixed(hash, QUARTERS_SALT + (floor * CABIN_CELLS + index) * 2 + side);
            layCabin(Cabin(site, cast(Side) side, floor, index * CABIN_CELLS), cast(Quarters)(own % (Quarters.max + 1)), own, trim, materials);
        }
    }
}

void layCabin(Cabin cabin, Quarters which, ulong hash, Trim trim, ref const Materials materials) {
    Span room = Span(1, ROOM_TOP);
    Span whole = Span(0, CABIN_CELLS - 1);
    Material crop = materials.crops.slice()[(hash / CABIN_CELLS) % materials.crops.count];
    cabin.put(trim.paper, Span(0, CORRIDOR_WALL), room, at(0));
    cabin.put(trim.furniture, Span(0, CORRIDOR_WALL), at(1), at(0));
    if (which != Quarters.nook) {
        cabin.put(trim.paper, at(CORRIDOR_WALL), room, whole);
        cabin.put(trim.furniture, at(CORRIDOR_WALL), at(1), whole);
        cabin.put(materials.door, at(CORRIDOR_WALL), room, CABIN_DOOR);
        cabin.put(materials.lamp, at(CORRIDOR_WALL), at(ROOM_TOP), CORRIDOR_LAMP);
    }
    final switch (which) {
        case Quarters.single:
            cabin.put(trim.seat, Span(0, 1), at(1), Span(1, 4));
            cabin.put(trim.furniture, Span(0, 1), Span(1, 2), at(1));
            cabin.put(trim.furniture, Span(0, 1), at(1), at(6));
            cabin.put(trim.seat, at(2), at(1), at(6));
            cabin.put(materials.locker, at(0), at(1), at(7));
            break;
        case Quarters.bunks:
            cabin.put(trim.metal, Span(0, 1), room, at(1));
            cabin.put(trim.seat, Span(0, 1), at(1), Span(2, 5));
            cabin.put(trim.seat, Span(0, 1), at(ROOM_TOP), Span(2, 5));
            cabin.put(materials.locker, Span(0, 1), Span(1, 2), at(7));
            break;
        case Quarters.study:
            cabin.put(trim.furniture, at(0), at(1), Span(1, 6));
            cabin.put(trim.paper, at(0), Span(2, ROOM_TOP), Span(1, 2));
            cabin.put(trim.seat, at(1), at(1), at(4));
            cabin.put(materials.pamphlet, at(0), at(2), at(5));
            cabin.put(trim.seat, Span(3, 6), at(1), at(7));
            break;
        case Quarters.garden:
            cabin.put(materials.soil, at(0), at(1), Span(1, 6));
            cabin.put(crop, at(0), at(2), Span(1, 6));
            cabin.put(trim.seat, Span(2, 5), at(1), at(1));
            cabin.put(materials.locker, Span(2, 3), at(1), at(7));
            break;
        case Quarters.nook:
            cabin.put(trim.seat, at(0), at(1), Span(1, 7));
            cabin.put(trim.furniture, Span(2, 3), at(1), Span(3, 5));
            cabin.put(materials.soil, at(CORRIDOR_WALL), at(1), at(1));
            cabin.put(crop, at(CORRIDOR_WALL), at(2), at(1));
            break;
    }
}
