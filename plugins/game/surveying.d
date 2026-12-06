module plugins.game.surveying;

import core.stdc.math : acosf, fabsf, sinhf, sqrtf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : PI, clamped, higherOf, lowerOf;
import base.stdio : printed;
import base.units : Length;
import base.vector3 : Vec3, cross, dot, magnitude, rejectAlong, scaled;
import common.character.controller : movedBy;
import common.content.graph : ContentGraph, PROBLEM_CAPACITY;
import common.material : MATERIAL_KIND, MaterialSet, has, including, materialOfNode;
import common.position : Position;
import common.worldgen.structure : nodeToNode;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.api.api : Material;
import plugins.crafting.crafting : Insight, Upgrade, insights, nodeRef;
import plugins.game.around : BlockSpot, spotAt;
import plugins.game.game : BeaconSighting, Game, MARK_REACH, Mark;
import plugins.game.guide : noticeSurveyed;
import plugins.game.save : Reader, Remap, Section, Writer, putName, takeName;

enum string SURVEY_SECTION = "game:survey";
enum string INSIGHT_KIND = "insight";
enum string GEOMETRY_SENSE = "game:geometry-sense";
enum uint SQUARE_LEGS = 4;
enum uint TRIANGLE_LEGS = 3;
enum uint LOOP_MARKS = 2;
enum float SLACK_WIDTHS = 2;
enum float GAPE_WIDTHS = SQUARE_LEGS * SLACK_WIDTHS + (SQUARE_LEGS - 1) * SLACK_WIDTHS;
enum float RIGHT_ANGLE = PI / 2;
enum float STRAIGHT_ANGLE = PI;
enum float FULL_TURN = 2 * PI;
enum Length HORIZON_BOUND = Length(1);
enum uint SIGHT_SAMPLES = 3;

enum Finding : ubyte {
    squareCloses,
    squareGapes,
    circleFlat,
    circleWide,
    triangleSightsShort,
    trianglePacesShort,
    markStaysSeen,
    waterPacesFlat,
    waterPacesShort,
}

immutable string[Finding.max + 1] FINDING_NAMES = [
    "square-closes",
    "square-gapes",
    "circle-flat",
    "circle-wide",
    "triangle-sights-short",
    "triangle-paces-short",
    "mark-stays-seen",
    "water-paces-flat",
    "water-paces-short",
];

enum Shore : ubyte {
    dry,
    wet,
}

enum Nearness : ubyte {
    near,
    away,
}

enum Range : ubyte {
    within,
    beyond,
}

enum Sweep : ubyte {
    unset,
    leftward,
    rightward,
    both,
}

struct MarkSurvey {
    Vec3!float up = Vec3!float(0, 1, 0);
    Length paced;
    Nearness nearness;
    Range range;
    Shore shore;
}

struct Progress {
    Length rope;
    Length least;
    Length most;
    Sweep sweep;
}

struct Survey {
    Array!Insight footnotes;
    Progress progress;
}

__gshared Array!(Maybe!Finding) findingOfInsight;
__gshared Upgrade geometrySense;
__gshared MaterialSet fluids;

bool isFluidAt(ref const Game game, Position at) {
    Maybe!BlockSpot spot = spotAt(game, at);
    if (!spot.exists) {
        return false;
    } else {
        Maybe!Material there = game.materialAt(spot.value.chunk, spot.value.cell);
        return there.exists && fluids.has(there.value);
    }
}

Shore shoreOf(ref const Game game) {
    Position feet = game.world.graph.movedBy(game.characterState.position, game.characterState.up.scaled(-(game.bodyExtent().value - game.blockLength().value / 2)));
    if (isFluidAt(game, feet) || isFluidAt(game, game.underFoot())) {
        return Shore.wet;
    } else {
        return Shore.dry;
    }
}

bool isAllWet(const(Mark)[] figure) {
    size_t index = 0;
    while (index < figure.length && figure[index].survey.shore == Shore.wet) {
        index += 1;
    }
    return index == figure.length;
}

Maybe!Finding findingNamed(const(char)[] name) {
    uint index = 0;
    while (index < FINDING_NAMES.length && FINDING_NAMES[index] != name) {
        index += 1;
    }
    if (index < FINDING_NAMES.length) {
        return Maybe!Finding.of(cast(Finding) index);
    } else {
        return Maybe!Finding.init;
    }
}

Maybe!Finding findingAt(ref ContentGraph graph, uint node) {
    const(char)[] named = graph.textAt(nodeRef(node), "surveyed");
    Maybe!Finding found = findingNamed(named);
    if (named.length > 0 && !found.exists) {
        char[PROBLEM_CAPACITY] buffer;
        const(char)[] name = graph.nameOf(node);
        graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "'%.*s' is surveyed by '%.*s', which is no finding surveying makes", cast(int) name.length, name.ptr, cast(int) named.length, named.ptr));
    }
    return found;
}

void buildSurvey(ref ContentGraph graph) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, INSIGHT_KIND)) {
            findingOfInsight.append(findingAt(graph, node));
        } else if (graph.isKind(node, MATERIAL_KIND) && graph.number(nodeRef(node), "fluid") != 0) {
            fluids = fluids.including(graph.materialOfNode(node));
        }
    }
    geometrySense = Upgrade(cast(ubyte) graph.ordinalOf(graph.nodeNamed(GEOMETRY_SENSE).value));
}

MaybeIndex!uint footnoteOf(ref const Game game, uint insight) {
    uint index = 0;
    while (index < game.survey.footnotes.length && game.survey.footnotes.ptr[index].id != insight) {
        index += 1;
    }
    if (index < game.survey.footnotes.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

uint find(ref Game game, Finding finding) {
    uint fresh = 0;
    foreach (index, found; findingOfInsight.slice()) {
        if (found.exists && found.value == finding && !game.noticed.has(cast(uint) index)) {
            game.survey.footnotes.append(Insight(cast(ubyte) index));
            game.learn(Insight(cast(ubyte) index));
            fresh += 1;
        }
    }
    noticeSurveyed(game, finding);
    return fresh;
}

float widthOf(ref const Game game) {
    return higherOf(2 * game.character.radius.value, game.blockLength().value);
}

struct Sighting {
    Vec3!float toward;
    float distance = 0;
}

Sighting sightingBetween(ref Game game, Position from, Position to) {
    Motion!float across = game.world.graph.view.nodeToNode(game.world.graph.slotOf(to.node).value, game.world.graph.slotOf(from.node).value);
    Point!float seen = from.local.inverse() * (across * (to.local * Point!float.origin()));
    return Sighting(seen.v.spatial(), seen.distanceFromOrigin());
}

float angleBetween(Vec3!float first, Vec3!float second) {
    return acosf(clamped(first.dot(second) / (first.magnitude * second.magnitude), -1.0f, 1.0f));
}

struct Paced {
    float shortest = float.infinity;
    float longest = 0;
    float mostOffRight = 0;
    float sightedSum = 0;
    float pacedSum = 0;
    uint leftward;
    uint rightward;
}

void addLeg(ref Paced paced, float leg) {
    paced.shortest = lowerOf(paced.shortest, leg);
    paced.longest = higherOf(paced.longest, leg);
}

void addTurn(ref Paced paced, ref Game game, ref const Mark at, Position before, Position after) {
    Sighting back = sightingBetween(game, at.at, before);
    Sighting on = sightingBetween(game, at.at, after);
    Vec3!float up = at.survey.up;
    float level = angleBetween(back.toward.rejectAlong(up), on.toward.rejectAlong(up));
    paced.sightedSum += angleBetween(back.toward, on.toward);
    paced.pacedSum += level;
    paced.mostOffRight = higherOf(paced.mostOffRight, fabsf(level - RIGHT_ANGLE));
    if (up.dot(back.toward.cross(on.toward)) > 0) {
        paced.leftward += 1;
    } else {
        paced.rightward += 1;
    }
}

Paced pacedRound(ref Game game, const(Mark)[] figure) {
    Paced paced;
    foreach (index; 0 .. figure.length) {
        Position before = figure[(index + figure.length - 1) % figure.length].at;
        Position after = figure[(index + 1) % figure.length].at;
        addLeg(paced, sightingBetween(game, figure[index].at, after).distance);
        addTurn(paced, game, figure[index], before, after);
    }
    return paced;
}

bool hasEqualLegs(ref const Game game, ref const Paced paced) {
    return paced.shortest > MARK_REACH.value && paced.longest - paced.shortest <= SLACK_WIDTHS * widthOf(game);
}

float turnSlack(ref const Game game, ref const Paced paced) {
    return SLACK_WIDTHS * widthOf(game) / paced.shortest;
}

void closeSquare(ref Game game, const(Mark)[] figure) {
    Paced paced = pacedRound(game, figure);
    if (hasEqualLegs(game, paced) && paced.mostOffRight <= turnSlack(game, paced)) {
        find(game, Finding.squareCloses);
    }
}

void closeTriangle(ref Game game, const(Mark)[] figure) {
    Paced paced = pacedRound(game, figure);
    float allowed = TRIANGLE_LEGS * turnSlack(game, paced);
    float pacedShort = STRAIGHT_ANGLE - paced.pacedSum;
    float sightedShort = STRAIGHT_ANGLE - paced.sightedSum;
    if (paced.shortest > MARK_REACH.value) {
        if (fabsf(pacedShort) <= allowed && sightedShort > allowed) {
            find(game, Finding.triangleSightsShort);
        } else if (pacedShort > allowed) {
            find(game, Finding.trianglePacesShort);
        }
        if (isAllWet(figure) && fabsf(pacedShort) <= allowed) {
            find(game, Finding.waterPacesFlat);
        } else if (isAllWet(figure) && pacedShort > allowed) {
            find(game, Finding.waterPacesShort);
        }
    }
}

bool isOneWay(Sweep sweep) {
    return sweep == Sweep.leftward || sweep == Sweep.rightward;
}

void closeLoop(ref Game game) {
    const(Mark)* centre = &game.marks.ptr[game.marks.length - LOOP_MARKS];
    const(Mark)* rim = &game.marks.ptr[game.marks.length - 1];
    const(Progress)* progress = &game.survey.progress;
    float slack = SLACK_WIDTHS * widthOf(game);
    float walkedOut = rim.survey.paced.value - centre.survey.paced.value;
    float around = game.traveled.value - rim.survey.paced.value + game.sightingOfPlace(rim.at).distance.value;
    float least = progress.least.value * walkedOut / progress.rope.value;
    float most = progress.most.value * walkedOut / progress.rope.value;
    bool told = FULL_TURN * most + slack < FULL_TURN * sinhf(least) - slack;
    if (isOneWay(progress.sweep) && told) {
        if (around >= FULL_TURN * least - slack && around <= FULL_TURN * most + slack) {
            find(game, Finding.circleFlat);
        } else if (around >= FULL_TURN * sinhf(least) - slack && around <= FULL_TURN * sinhf(most) + slack) {
            find(game, Finding.circleWide);
        }
    }
}

void closeFigure(ref Game game, size_t first) {
    size_t legs = game.marks.length - first;
    if (legs == SQUARE_LEGS) {
        closeSquare(game, game.marks.slice()[first .. $]);
    } else if (legs == TRIANGLE_LEGS) {
        closeTriangle(game, game.marks.slice()[first .. $]);
    } else if (legs == 1 && game.marks.length >= LOOP_MARKS) {
        closeLoop(game);
    }
}

void gapeSquare(ref Game game) {
    const(Mark)[] walked = game.marks.slice()[game.marks.length - SQUARE_LEGS - 1 .. $];
    Paced paced;
    foreach (index; 0 .. SQUARE_LEGS) {
        addLeg(paced, sightingBetween(game, walked[index].at, walked[index + 1].at).distance);
    }
    foreach (index; 1 .. SQUARE_LEGS) {
        addTurn(paced, game, walked[index], walked[index - 1].at, walked[index + 1].at);
    }
    float gap = sightingBetween(game, walked[SQUARE_LEGS].at, walked[0].at).distance;
    bool oneWay = paced.leftward == 0 || paced.rightward == 0;
    if (hasEqualLegs(game, paced) && paced.mostOffRight <= turnSlack(game, paced) && oneWay && gap > GAPE_WIDTHS * widthOf(game)) {
        find(game, Finding.squareGapes);
    }
}

void surveyMark(ref Game game) {
    Mark* made = &game.marks.ptr[game.marks.length - 1];
    Progress* progress = &game.survey.progress;
    made.survey = MarkSurvey(game.characterState.up, game.traveled);
    made.survey.shore = shoreOf(game);
    progress.rope = Length(0);
    if (game.marks.length >= LOOP_MARKS) {
        progress.rope = game.sightingOfPlace(game.marks.ptr[game.marks.length - LOOP_MARKS].at).distance;
    }
    progress.least = progress.rope;
    progress.most = progress.rope;
    progress.sweep = Sweep.unset;
    if (game.marks.length > SQUARE_LEGS) {
        gapeSquare(game);
    }
}

Sweep joined(Sweep had, Sweep now) {
    if (had == Sweep.unset || had == now) {
        return now;
    } else {
        return Sweep.both;
    }
}

void followRope(ref Game game) {
    Progress* progress = &game.survey.progress;
    BeaconSighting centre = game.sightingOfPlace(game.marks.ptr[game.marks.length - LOOP_MARKS].at);
    Vec3!float velocity = game.characterState.velocity;
    float side = game.characterState.up.dot(velocity.cross(centre.direction));
    progress.least = lowerOf(progress.least, centre.distance);
    progress.most = higherOf(progress.most, centre.distance);
    if (velocity.magnitude > game.character.walkSpeed.value / 2 && fabsf(side) > velocity.magnitude * centre.direction.magnitude * sqrtf(0.5f)) {
        if (side > 0) {
            progress.sweep = joined(progress.sweep, Sweep.leftward);
        } else {
            progress.sweep = joined(progress.sweep, Sweep.rightward);
        }
    }
}

float altitudeOf(ref Game game, Point!float inNode) {
    uint slot = game.world.graph.slotOf(game.characterState.position.node).value;
    return game.world.graph.horospheres.gravitySign() * game.world.graph.ensureState(slot).surface.distanceTo(inNode);
}

bool isFootInSight(ref Game game, ref const Mark mark) {
    Position body = game.characterState.position;
    Motion!float across = game.world.graph.view.nodeToNode(game.world.graph.slotOf(mark.at.node).value, game.world.graph.slotOf(body.node).value);
    Vec4!float eye = (body.local * (Motion!float.shift(game.characterState.up.scaled(game.camera.eyeOffset.value)) * Point!float.origin())).v;
    Vec4!float foot = (across * (mark.at.local * (Motion!float.shift(mark.survey.up.scaled(-game.bodyExtent().value)) * Point!float.origin()))).v;
    uint clear = 0;
    foreach (sample; 1 .. SIGHT_SAMPLES + 1) {
        float share = cast(float) sample / (SIGHT_SAMPLES + 1);
        Vec4!float along;
        foreach (axis; 0 .. 4) {
            along.c[axis] = eye.c[axis] * (1 - share) + foot.c[axis] * share;
        }
        float size = sqrtf(-along.minkowski(along));
        foreach (axis; 0 .. 4) {
            along.c[axis] = along.c[axis] / size;
        }
        if (altitudeOf(game, Point!float(along)) > 0) {
            clear += 1;
        }
    }
    return clear == SIGHT_SAMPLES;
}

void watchNearMarks(ref Game game) {
    size_t count = game.marks.length;
    size_t first = count - lowerOf(count, cast(size_t) SQUARE_LEGS);
    foreach (index; first .. count) {
        Mark* mark = &game.marks.ptr[index];
        Length distance = game.sightingOfPlace(mark.at).distance;
        Nearness now = Nearness.near;
        if (distance > MARK_REACH) {
            now = Nearness.away;
        }
        Nearness was = mark.survey.nearness;
        mark.survey.nearness = now;
        if (was == Nearness.away && now == Nearness.near) {
            closeFigure(game, index);
        }
        Range range = Range.within;
        if (distance > HORIZON_BOUND) {
            range = Range.beyond;
        }
        if (mark.survey.range == Range.within && range == Range.beyond && isFootInSight(game, *mark)) {
            find(game, Finding.markStaysSeen);
        }
        mark.survey.range = range;
    }
    if (count >= LOOP_MARKS && game.marks.ptr[count - 1].survey.nearness == Nearness.away) {
        followRope(game);
    }
}

void stepSurvey(ref Game game) {
    watchNearMarks(game);
}

void writeSurvey(ref const Game game, ref Writer writer) {
    uint count = cast(uint) game.survey.footnotes.length;
    writer.put(count);
    foreach (insight; game.survey.footnotes.slice()) {
        writer.putName(insights()[insight.id].name);
    }
    writer.put(game.traveled);
    writer.put(game.survey.progress);
}

void readSurvey(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    game.survey.footnotes.clear();
    while (whole && taken < count) {
        const(char)[] name;
        whole = reader.takeName(name);
        foreach (index, ref rule; insights()) {
            if (whole && rule.name == name) {
                game.survey.footnotes.append(Insight(cast(ubyte) index));
            }
        }
        taken += 1;
    }
    Length traveled;
    Progress progress;
    if (whole && reader.take(traveled) && reader.take(progress)) {
        game.traveled = traveled;
        game.survey.progress = progress;
    }
}

immutable Section SURVEY = Section(SURVEY_SECTION, &writeSurvey, &readSurvey);
