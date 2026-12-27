module plugins.worlds.start;

import core.stdc.math : ceil;
import plugins.turtle.turtle : Turtle, isWellGround, upright;
import plugins.worlds.homesteads : isKeptClear, isRisingAt, isStandingAround;
import plugins.worlds.tuning : Land;

enum uint MOST_START_TRIES = 243;
enum uint START_TURNS_EVERY = 3;
enum double START_DRY = 1;
enum int START_ABOVE = 4;

bool isDry(Turtle corner, ref const Land land) {
    double cell = corner.edgeLength() / corner.edgeCells();
    return corner.probeRelief() > land.worlds.groundTables.city.connector.sea.waterLevel / cell + START_DRY;
}

bool isOpenStart(Turtle corner, ref const Land land) {
    return isDry(corner, land) && isWellGround(corner.probeRelief()) && !isRisingAt(corner) && !isKeptClear(corner, land) && !isStandingAround(corner, land);
}

void enterNear(Turtle at, ref const Land land) {
    Turtle corner = at;
    uint tries = 0;
    while (tries < MOST_START_TRIES && !isOpenStart(corner, land)) {
        corner = corner.forward(1);
        tries += 1;
        if (tries % START_TURNS_EVERY == 0) {
            corner = corner.right();
        }
    }
    upright(corner).entrance(0, 0, cast(float) ceil(corner.probeRelief()) + START_ABOVE);
}
