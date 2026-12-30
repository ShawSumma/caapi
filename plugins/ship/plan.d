module plugins.ship.plan;

import common.worldgen.site : SitePart, Span;
import plugins.turtle.turtle : Turtle, negated;

enum int HUB_FLOOR = 4;
enum int HUB_CEILING = 11;
enum int DECK_PITCH = 4;
enum int MOST_DECKS = 5;
enum int STAIR_EDGE_EVERY = 5;
enum int FIRST_STAIR_EDGE = 1;
enum int HATCH_EDGE = 5;
enum int SWAPPED_EDGES = 5;
enum Span STAIR_LANE = Span(6, 9);
enum int FLIGHT_FROM = 4;
enum int STEP_DEEP = 2;
enum int OPEN_STEPS = 3;

enum CabinKind : ubyte {
    light,
    middle,
    heavy,
}

enum uint CABIN_KINDS = CabinKind.max + 1;

enum Keel : ubyte {
    hanging,
    grounded,
}

enum DeckUse : ubyte {
    meeting,
    housing,
    working,
    storing,
}

enum Layout : ubyte {
    ahead,
    swapped,
}

struct CabinPlan {
    int decks;
    int[MOST_DECKS] levels;
    DeckUse[MOST_DECKS] uses;
    Span court;
}

immutable CabinPlan[CABIN_KINDS] PLANS = [
    CabinKind.light: CabinPlan(5, [0, 1, 2, 3, 4], [DeckUse.meeting, DeckUse.housing, DeckUse.housing, DeckUse.working, DeckUse.storing], Span(3, 4)),
    CabinKind.middle: CabinPlan(4, [0, 1, 2, 4, 4], [DeckUse.meeting, DeckUse.housing, DeckUse.housing, DeckUse.working, DeckUse.working], Span(0, -1)),
    CabinKind.heavy: CabinPlan(3, [0, 2, 4, 4, 4], [DeckUse.meeting, DeckUse.working, DeckUse.storing, DeckUse.storing, DeckUse.storing], Span(8, 9)),
];

int deckCount(CabinKind kind) {
    return PLANS[kind].decks;
}

int deckFloor(CabinKind kind, int deck) {
    return HUB_FLOOR - PLANS[kind].levels[deck - 1] * DECK_PITCH;
}

int ceilingOver(CabinKind kind, int deck) {
    if (deck == 1) {
        return HUB_CEILING;
    } else {
        return deckFloor(kind, deck - 1);
    }
}

DeckUse useOf(CabinKind kind, int deck) {
    return PLANS[kind].uses[deck - 1];
}

Layout layoutOf(Turtle site, Keel keel) {
    if (keel == Keel.grounded || site.probeHash(SitePart.line) % 2 == 0) {
        return Layout.ahead;
    } else {
        return Layout.swapped;
    }
}

int plannedEdge(Layout layout, int within) {
    if (layout == Layout.ahead || within < 2 || isStairEdge(within)) {
        return within;
    } else if (within < 2 + SWAPPED_EDGES) {
        return within + SWAPPED_EDGES;
    } else {
        return within - SWAPPED_EDGES;
    }
}

bool isStairEdge(int within) {
    return within % STAIR_EDGE_EVERY == FIRST_STAIR_EDGE;
}

bool isCourt(CabinKind kind, int planned) {
    return planned >= PLANS[kind].court.low && planned <= PLANS[kind].court.high;
}

bool isBeforeHatch(CabinKind kind, int deck, int within) {
    return deck == deckCount(kind) && within == HATCH_EDGE;
}

enum Climb : ubyte {
    ahead,
    back,
}

struct Flight {
    Climb climb;
    int steps;
    int lower;
    int upper;

    Span lane() const {
        final switch (climb) {
            case Climb.ahead:
                return STAIR_LANE;
            case Climb.back:
                return negated(STAIR_LANE);
        }
    }

    Span treads(int first, int last) const {
        final switch (climb) {
            case Climb.ahead:
                return Span(FLIGHT_FROM + first * STEP_DEEP, FLIGHT_FROM + (last + 1) * STEP_DEEP - 1);
            case Climb.back:
                return Span(FLIGHT_FROM + (steps - 1 - last) * STEP_DEEP, FLIGHT_FROM + (steps - first) * STEP_DEEP - 1);
        }
    }

    Span opening() const {
        return treads(steps - OPEN_STEPS, steps - 1);
    }

    int pastLow() const {
        return FLIGHT_FROM - 1;
    }

    int pastHigh() const {
        return FLIGHT_FROM + steps * STEP_DEEP;
    }

    int foot() const {
        final switch (climb) {
            case Climb.ahead:
                return pastLow();
            case Climb.back:
                return pastHigh();
        }
    }

    int head() const {
        final switch (climb) {
            case Climb.ahead:
                return pastHigh();
            case Climb.back:
                return pastLow();
        }
    }
}

Flight flightUpTo(CabinKind kind, int deck) {
    Flight made;
    made.lower = deckFloor(kind, deck + 1);
    made.upper = deckFloor(kind, deck);
    made.steps = made.upper - made.lower - 1;
    if (deck % 2 == 1) {
        made.climb = Climb.ahead;
    } else {
        made.climb = Climb.back;
    }
    return made;
}
