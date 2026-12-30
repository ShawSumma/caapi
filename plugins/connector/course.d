module plugins.connector.course;

import common.worldgen.site : Span;
import plugins.turtle.turtle : Offset, Tread, floorMod, middle, negated;

enum uint QUARTERS = 4;
enum uint MOST_PARTS = 2;
enum uint MOST_WALKS = 2;
enum uint MOST_STEPS = 16;
enum int FLIGHT_STEPS = 6;
enum int TREAD_RUN = 2;
enum int FLIGHT_FROM = -FLIGHT_STEPS * TREAD_RUN / 2;
enum int FLIGHT_CROSSING = 1 + FLIGHT_STEPS / 2;
enum float LANDING_MIDDLE = 7.5f;

enum Gate : ubyte {
    none,
    west,
    north,
    east,
    south,
}

struct Step {
    Tread[MOST_PARTS] parts;
    Offset[MOST_WALKS] walk;
    uint partCount;
    uint walkCount;
    Gate gate;

    static Step of(Tread tread, Gate gate = Gate.none) {
        Step made;
        made.parts[0] = tread;
        made.partCount = 1;
        made.walk[0] = Offset(middle(tread.x), middle(tread.y));
        made.walkCount = 1;
        made.gate = gate;
        return made;
    }

    static Step paired(Tread first, Tread second) {
        Step made = Step.of(first);
        made.parts[1] = second;
        made.partCount = 2;
        return made;
    }

    static Step landing(Tread tread, Offset entry, Offset exit, Gate gate) {
        Step made = Step.of(tread, gate);
        made.walk[0] = entry;
        made.walk[1] = exit;
        made.walkCount = 2;
        return made;
    }

    Offset arrival() const {
        return walk[0];
    }

    Offset departure() const {
        return walk[walkCount - 1];
    }
}

struct Course {
    Step[MOST_STEPS] steps;
    int period;
    int crossing;

    void add(Step step) {
        steps[period] = step;
        period += 1;
    }

    ref const(Step) stepAt(int position) const return {
        return steps[floorMod(position, period)];
    }
}

Offset quartered(Offset at, uint quarters) {
    Offset turned = at;
    foreach (_; 0 .. quarters % QUARTERS) {
        turned = Offset(turned.y, -turned.x);
    }
    return turned;
}

Tread quartered(Tread tread, uint quarters) {
    Tread turned = tread;
    foreach (_; 0 .. quarters % QUARTERS) {
        turned = Tread(turned.y, negated(turned.x));
    }
    return turned;
}

Gate quartered(Gate gate, uint quarters) {
    if (gate == Gate.none) {
        return gate;
    } else {
        return cast(Gate)(Gate.west + (gate - Gate.west + quarters) % QUARTERS);
    }
}

uint quartersOf(Gate gate) {
    assert(gate != Gate.none);
    return gate - Gate.west;
}

Step quartered(Step step, uint quarters) {
    Step turned = step;
    foreach (index; 0 .. step.partCount) {
        turned.parts[index] = quartered(step.parts[index], quarters);
    }
    foreach (index; 0 .. step.walkCount) {
        turned.walk[index] = quartered(step.walk[index], quarters);
    }
    turned.gate = quartered(step.gate, quarters);
    return turned;
}

Course turnedAround(const(Step)[] quarter) {
    Course course;
    foreach (turn; 0 .. QUARTERS) {
        foreach (step; quarter) {
            course.add(quartered(step, turn));
        }
    }
    return course;
}

Course tightCourse() {
    Step[2] quarter = [Step.of(Tread(Span(-3, -2), Span(-1, 0)), Gate.west), Step.of(Tread(Span(-3, -2), Span(1, 2)))];
    return turnedAround(quarter[]);
}

Course grandCourse() {
    Span lane = Span(-7, -4);
    Step[4] quarter = [
        Step.of(Tread(lane, Span(-1, 0)), Gate.west),
        Step.of(Tread(lane, Span(1, 2))),
        Step.of(Tread(lane, Span(3, 6))),
        Step.of(quartered(Tread(lane, Span(-3, -2)), 1)),
    ];
    Course course = turnedAround(quarter[]);
    course.crossing = 1;
    return course;
}

Span flightRun(int step) {
    int low = FLIGHT_FROM + step * TREAD_RUN;
    return Span(low, low + TREAD_RUN - 1);
}

Course imperialCourse() {
    Span centre = Span(-4, 3);
    Span near = Span(-9, -6);
    Span far = Span(5, 8);
    Span across = Span(near.low, far.high);
    Course course;
    course.add(Step.landing(Tread(Span(-9, -7), across), Offset(-LANDING_MIDDLE, middle(near)), Offset(-LANDING_MIDDLE, middle(centre)), Gate.west));
    foreach (step; 0 .. FLIGHT_STEPS) {
        course.add(Step.of(Tread(flightRun(step), centre)));
    }
    course.add(Step.landing(Tread(Span(6, 8), across), Offset(LANDING_MIDDLE, middle(centre)), Offset(LANDING_MIDDLE, middle(near)), Gate.east));
    foreach_reverse (step; 0 .. FLIGHT_STEPS) {
        course.add(Step.paired(Tread(flightRun(step), near), Tread(flightRun(step), far)));
    }
    course.crossing = FLIGHT_CROSSING;
    return course;
}

immutable Course TIGHT = tightCourse();
immutable Course GRAND = grandCourse();
immutable Course IMPERIAL = imperialCourse();
