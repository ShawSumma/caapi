module plugins.worlds.escherstairs;

import contract.api : Api, dataOf;
import contract.material : Material;
import contract.site : Site, SitePart, Span;
import escher = plugins.escher.escher;
import stairs = plugins.staircases.staircases;
import plugins.turtle.turtle : Turtle, boxOf, roll, upright;
import plugins.worlds.tuning : Worlds;

enum int STAIRCASE_ROOM = 7;
enum Span SIDE_PASSAGE = Span(-2, -2);

const(Worlds)* worldsIn(const(void)* data) {
    return dataOf!(const(Worlds)*)(data);
}

bool isEscherRoom(const(Api)* api, Site vertex, const(void)* data) {
    return roll(Turtle(api, vertex).probeHash(SitePart.vertex), escher.ROOM_SALT) < worldsIn(data).escher.tuning.roomOdds;
}

enum Staircase : ubyte {
    alwaysUp,
    mobius,
    threeDowns,
}

enum int STAIRCASE_DROP = -1 - escher.FLOOR;
enum Span HALL_ESCHER_DOOR = Span(-1, 0);

void escherStaircase(const(Api)* api, Site site, const(void)* data) {
    const(Worlds)* worlds = worldsIn(data);
    const(escher.Materials)* materials = &worlds.escher.materials;
    Turtle at = Turtle(api, site);
    Turtle tower = upright(at);
    final switch (staircaseOf(at.probeHash(SitePart.vertex))) {
        case Staircase.alwaysUp:
            staircaseRoom(tower, *materials);
            stairs.Seen seen = stairs.alwaysUp(at, worlds.staircases);
            stairs.entryDown(seen, STAIRCASE_DROP, worlds.staircases);
            break;
        case Staircase.mobius:
            staircaseRoom(tower, *materials);
            stairs.Seen seen = stairs.mobius(at, worlds.staircases);
            stairs.entryDown(seen, STAIRCASE_DROP, worlds.staircases);
            break;
        case Staircase.threeDowns:
            stairs.threeDownsAt(at, escher.FLOOR + 1, HALL_ESCHER_DOOR, worlds.staircases);
            Span edge = Span(tower.column().high, tower.column().high);
            tower.paint(Material.none, boxOf(escher.DOORWAY, edge, Span(escher.FLOOR + 1, escher.HEAD)));
            tower.paint(materials.walk, boxOf(escher.DOORWAY, edge, Span(escher.FLOOR, escher.FLOOR)));
            break;
    }
}

void staircaseRoom(Turtle tower, ref const escher.Materials materials) {
    Span inner = Span(-STAIRCASE_ROOM, STAIRCASE_ROOM - 1);
    Span column = tower.column();
    Span head = Span(escher.FLOOR + 1, escher.HEAD);
    Span floor = Span(escher.FLOOR, escher.FLOOR);
    tower.paint(Material.none, boxOf(inner, inner, Span(escher.FLOOR + 1, escher.CEILING - 1)));
    tower.paint(materials.floor, boxOf(inner, inner, floor));
    tower.paint(materials.ceiling, boxOf(inner, inner, Span(escher.CEILING, escher.CEILING)));
    Span below = Span(column.low, -STAIRCASE_ROOM - 1);
    tower.paint(Material.none, boxOf(escher.DOORWAY, below, head));
    tower.paint(materials.walk, boxOf(escher.DOORWAY, below, floor));
    Span[2] sides = [Span(column.low, -STAIRCASE_ROOM - 1), Span(STAIRCASE_ROOM, column.high)];
    foreach (side; sides) {
        tower.paint(Material.none, boxOf(side, SIDE_PASSAGE, head));
        tower.paint(materials.walk, boxOf(side, SIDE_PASSAGE, floor));
    }
}

Staircase staircaseOf()(ulong vertex) {
    return cast(Staircase)(vertex % (Staircase.max + 1));
}

stairs.Door staircaseDoor()(ulong vertex) {
    final switch (staircaseOf(vertex)) {
        case Staircase.alwaysUp:
            return stairs.ALWAYS_UP_DOOR;
        case Staircase.mobius:
            return stairs.MOBIUS_ENTRY;
        case Staircase.threeDowns:
            return stairs.Door(HALL_ESCHER_DOOR, stairs.HALL_LOW + stairs.HALL_SIDE, 1);
    }
}

int staircaseDrop()(ulong vertex) {
    final switch (staircaseOf(vertex)) {
        case Staircase.alwaysUp:
        case Staircase.mobius:
            return STAIRCASE_DROP;
        case Staircase.threeDowns:
            return 0;
    }
}
