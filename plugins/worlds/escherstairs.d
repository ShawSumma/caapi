module plugins.worlds.escherstairs;

import common.material : Material;
import common.worldgen.api : Api, dataOf;
import common.worldgen.site : Site, SitePart, Span;
import escher = plugins.escher.escher;
import plugins.escher.halls : stoneworkOf;
import stairs = plugins.staircases.staircases;
import plugins.turtle.turtle : Turtle, at, boxOf, centered, roll, upright;
import plugins.worlds.tuning : Worlds;

enum int STAIRCASE_ROOM = 7;
enum Span SIDE_PASSAGE = at(-2);

const(Worlds)* worldsIn(const(void)* data) {
    return dataOf!(const(Worlds)*)(data);
}

bool isEscherRoom(const(Api)* api, Site vertex, const(void)* data) {
    return roll(Turtle(api, vertex).probeHash(SitePart.vertex), escher.ROOM_SALT) < worldsIn(data).built.escher.tuning.roomOdds;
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
    const(escher.Materials)* materials = &worlds.built.escher.materials;
    Turtle vertex = Turtle(api, site);
    Turtle tower = upright(vertex);
    tower.keepZone(boxOf(tower.column(), tower.column(), Span(escher.FLOOR + 1, escher.CEILING - 1)));
    final switch (staircaseOf(vertex.probeHash(SitePart.vertex))) {
        case Staircase.alwaysUp:
            staircaseRoom(tower, stoneworkOf(vertex.probeHash(SitePart.vertex), *materials), materials.walk);
            stairs.Seen seen = stairs.alwaysUp(vertex, *worlds.built.staircases);
            stairs.entryDown(seen, STAIRCASE_DROP, *worlds.built.staircases);
            break;
        case Staircase.mobius:
            staircaseRoom(tower, stoneworkOf(vertex.probeHash(SitePart.vertex), *materials), materials.walk);
            stairs.Seen seen = stairs.mobius(vertex, *worlds.built.staircases);
            stairs.entryDown(seen, STAIRCASE_DROP, *worlds.built.staircases);
            break;
        case Staircase.threeDowns:
            stairs.threeDownsAt(vertex, escher.FLOOR + 1, HALL_ESCHER_DOOR, *worlds.built.staircases);
            Span edge = at(tower.column().high);
            tower.paint(Material.none, boxOf(escher.DOORWAY, edge, Span(escher.FLOOR + 1, escher.HEAD)));
            tower.paint(materials.walk, boxOf(escher.DOORWAY, edge, at(escher.FLOOR)));
            break;
    }
}

void staircaseRoom(Turtle tower, ref const escher.Stonework stone, Material walk) {
    Span inner = centered(STAIRCASE_ROOM);
    Span column = tower.column();
    Span head = Span(escher.FLOOR + 1, escher.HEAD);
    Span floor = at(escher.FLOOR);
    tower.paint(Material.none, boxOf(inner, inner, Span(escher.FLOOR + 1, escher.CEILING - 1)));
    tower.paint(stone.floor, boxOf(inner, inner, floor));
    tower.paint(stone.ceiling, boxOf(inner, inner, at(escher.CEILING)));
    Span below = Span(column.low, -STAIRCASE_ROOM - 1);
    tower.paint(Material.none, boxOf(escher.DOORWAY, below, head));
    tower.paint(walk, boxOf(escher.DOORWAY, below, floor));
    Span[2] sides = [Span(column.low, -STAIRCASE_ROOM - 1), Span(STAIRCASE_ROOM, column.high)];
    foreach (side; sides) {
        tower.paint(Material.none, boxOf(side, SIDE_PASSAGE, head));
        tower.paint(walk, boxOf(side, SIDE_PASSAGE, floor));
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
