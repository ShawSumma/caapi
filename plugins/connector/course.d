module plugins.connector.course;

import contract.site : Span;
import plugins.turtle.turtle : Offset, Tread, floorMod, middle;

enum uint MOST_PARTS = 2;
enum uint MOST_WALKS = 2;
enum uint MOST_STEPS = 16;
enum int TIGHT_STEPS = 3;
enum int TIGHT_FROM = -TIGHT_STEPS;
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

uint quartersOf(Gate gate) {
    assert(gate != Gate.none);
    return gate - Gate.west;
}

Span tightRun(int step) {
    int low = TIGHT_FROM + step * TREAD_RUN;
    return Span(low, low + TREAD_RUN - 1);
}

Course tightCourse() {
    Span whole = Span(-5, 4);
    Span first = Span(-5, -1);
    Span second = Span(0, 4);
    Course course;
    course.add(Step.landing(Tread(Span(-5, -4), whole), Offset(-4, middle(second)), Offset(-4, middle(first)), Gate.west));
    foreach (step; 0 .. TIGHT_STEPS) {
        course.add(Step.of(Tread(tightRun(step), first)));
    }
    course.add(Step.landing(Tread(Span(3, 4), whole), Offset(4, middle(first)), Offset(4, middle(second)), Gate.east));
    foreach_reverse (step; 0 .. TIGHT_STEPS) {
        course.add(Step.of(Tread(tightRun(step), second)));
    }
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
immutable Course IMPERIAL = imperialCourse();
