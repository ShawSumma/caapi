module common.worldgen.measure;

import core.stdc.math : floorf, sinh;
import base.numbers : floorDivision, higherOf, lowerOf;
import common.graph : Graph;
import common.position : Position;
import common.view : GraphView;
import common.worldgen.climatehere : ClimateHere, ensureHorosphereHeight;
import common.worldgen.horospheres : Fill, Ground, Grounds, Horosphere, HorosphereId, HorosphereRef, HorosphereStage, MOST_GROUNDS, edgeOf, ensureAirSideNode;
import common.worldgen.plane : PlaneMeasure;
import common.worldgen.structure : ColumnSpot, SiteFrame, columnPoint, edgeCells, forwarded, groundSite, moveToLevel, sitePlacement, turnSite;
import common.worldgen.site : Span, Turn;
import geometry.honeycomb : NODE_RADIUS;
import geometry.lorentz : Motion, Point, Vec4;

enum int COLUMN_GROUND_EDGES = 3;

struct Governing {
    uint ground;
    double sinhAltitude = 0;
}

struct GroundSurfaces {
    Grounds grounds;
    PlaneMeasure[MOST_GROUNDS] planes;

    static GroundSurfaces of(ref const Grounds grounds) {
        GroundSurfaces made;
        made.grounds = grounds;
        foreach (index; 0 .. grounds.count) {
            made.planes[index] = grounds.items[index].surface.measure();
        }
        return made;
    }

    GroundSurfaces movedBy(Motion!double motion) const {
        GroundSurfaces made = this;
        foreach (index; 0 .. grounds.count) {
            made.planes[index].normal = motion * planes[index].normal;
        }
        return made;
    }

    Governing governingAt(Vec4!double point) const {
        Governing made = Governing(0, planes[0].sinhDistanceAt(point));
        foreach (index; 1 .. grounds.count) {
            double sinhAltitude = planes[index].sinhDistanceAt(point);
            if (sinhAltitude < made.sinhAltitude) {
                made = Governing(index, sinhAltitude);
            }
        }
        return made;
    }

    double sinhSurfaceOf(uint index, ClimateHere here) const {
        const(Ground)* ground = &grounds.items[index];
        final switch (ground.fill) {
            case Fill.none:
                return -double.infinity;
            case Fill.flat:
                return 0;
            case Fill.terrain:
                return sinh(here.over(ground.dress).relief);
        }
    }

    bool isUnder(Governing governing, ClimateHere here) const {
        return governing.sinhAltitude < sinhSurfaceOf(governing.ground, here);
    }
}

Position ensureCellOnLine(ref GraphView view, SiteFrame line, int cell) {
    Point!float inSite = sitePlacement(line, view.layout) * columnPoint(view.layout, ColumnSpot(0, 0, cell + 0.5f));
    return view.ensureNormalized(Position(view.idAt(line.node), Motion!float.shiftTo(inSite)));
}

int ensureGroundAlong(ref GraphView view, SiteFrame line, HorosphereId horosphere, int span) {
    int cell = -span;
    while (cell < span && view.ensureHorosphereHeight(horosphere, view.ensureCellOnLine(line, cell)) < 0) {
        cell += 1;
    }
    return cell;
}

bool probeRisenNearer(ref GraphView view, SiteFrame line, HorosphereId horosphere, int cell) {
    Position at = view.ensureCellOnLine(line, cell);
    float risen = view.ensureHorosphereHeight(horosphere, at);
    float lower = view.ensureHorosphereHeight(view.horospheres.horosphere(horosphere).parent, at);
    return risen < lower;
}

int ensureBalanceAlong(ref GraphView view, SiteFrame line, HorosphereId horosphere, int most) {
    int nearer = 0;
    int farther = 1;
    while (farther < most && view.probeRisenNearer(line, horosphere, farther)) {
        nearer = farther;
        farther = lowerOf(farther * 2, most);
    }
    if (farther == most && view.probeRisenNearer(line, horosphere, most)) {
        return most;
    } else {
        while (farther - nearer > 1) {
            int middle = (nearer + farther) / 2;
            if (view.probeRisenNearer(line, horosphere, middle)) {
                nearer = middle;
            } else {
                farther = middle;
            }
        }
        return farther;
    }
}

struct RiseMeasure {
    int ground;
    int balance;
}

RiseMeasure ensureMeasure(ref GraphView view, HorosphereId horosphere) {
    Horosphere measured = view.horospheres.horosphere(horosphere);
    if (view.horospheres.isSunken(horosphere) || view.horospheres.isHanging(horosphere)) {
        return RiseMeasure.init;
    } else if (view.horospheres.isUpright(horosphere)) {
        int reach = COLUMN_GROUND_EDGES * edgeCells(view.layout.dimension);
        return RiseMeasure(view.ensureGroundAlong(view.turnSite(measured.foot, Turn.pitchUp), measured.parent, reach), 0);
    } else {
        int span = measured.edges * edgeCells(view.layout.dimension);
        return RiseMeasure(0, view.ensureBalanceAlong(view.turnSite(measured.foot, Turn.pitchUp), horosphere, span));
    }
}

void storeMeasure(ref Graph graph, HorosphereId horosphere, RiseMeasure measure) {
    Horosphere* stored = &graph.horospheres.horospheres.ptr[horosphere.index];
    stored.ground = measure.ground;
    stored.balance = measure.balance;
    stored.stage = HorosphereStage.measured;
}

ref const(Horosphere) ensureMeasured(ref Graph graph, HorosphereId horosphere) {
    if (!graph.horospheres.horosphere(horosphere).isMeasured) {
        graph.storeMeasure(horosphere, graph.view.ensureMeasure(horosphere));
    }
    return graph.horospheres.horosphere(horosphere);
}

int ensureLowestSegment(ref GraphView view, HorosphereId horosphere) {
    const(Horosphere)* found = &view.horospheres.horosphere(horosphere);
    int ground = found.ground;
    if (!found.isMeasured) {
        ground = view.ensureMeasure(horosphere).ground;
    }
    return lowerOf(0, floorDivision(ground, edgeCells(view.layout.dimension)) - 1);
}

Span ensureSegmentsNear(ref GraphView view, ref const HorosphereRef near) {
    float edge = view.edgeOf();
    float height = near.plane.height;
    int low = cast(int) floorf((height - NODE_RADIUS) / edge) - 2;
    int high = cast(int) floorf((height + NODE_RADIUS) / edge) + 1;
    if (view.horospheres.isSunken(near.horosphere)) {
        return Span(low, lowerOf(0, high));
    } else {
        return Span(higherOf(view.ensureLowestSegment(near.horosphere), low), high);
    }
}

SiteFrame ensureColumnSite(ref Graph graph, SiteFrame site) {
    SiteFrame at = graph.view.moveToLevel(site, 0);
    return graph.view.turnSite(groundSite(graph.view.ensureAirSideNode(at.node, at.corner, at.ySide), at.corner, at.ySide), Turn.pitchUp);
}

SiteFrame ensureSegmentSite(ref GraphView view, HorosphereId horosphere, int segment) {
    const(Horosphere)* found = &view.horospheres.horosphere(horosphere);
    return view.moveToLevel(forwarded(view.turnSite(found.foot, Turn.pitchUp), segment), 0);
}
