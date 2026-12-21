module plugins.caves.routes;

import core.stdc.math : atan2, cos, fabs, sin;
import contract.site : SitePart, Spot;
import plugins.carve.carve : Vec, WAYS, WAY_COUNT, Way, along, axisOf, dot, fromAlong, opposite, plus, scaled;
import plugins.caves.caves : Helix, Tube, gullyFloor, helixOf, strayAt, tubeTo;
import plugins.caves.graph : Bed, Memo, Root, Vertex, Ways, daylightOf, downOf, entranceOf, hasDaylightBeside, isLevelWay, isOpenVertex, isOverVoid, isSurface, jointOf, keepsInRock, neighborOf, probeSunk, probeWell, vertexAt;
import plugins.caves.tables : ADIT_RELIEF, ADIT_STOPS, CHUTE_ENTRY, DOOR_OUT, DRAIN_SALT, Entrance, Form, GULLY_LONG, GULLY_STOPS, Joint, LINK_STOPS, MOST_ADIT_SITES, MOST_DESCENT, MOST_ENTRY_TRIES, MOST_STOPS, RAMP_MIDDLE, RIM_STOP, SURFACE_BAND, TREAD_MIDDLE, TUBE_STOPS, WellShape;
import plugins.caves.tiles : isInOpen, treadOf;
import plugins.turtle.turtle : Flight, Found, Hashes, Lie, PI, TURN_TREADS, Tread, Turtle, VERTICAL_SLACK, flightAt, lieOf, middle, unitOf, wound;

void flightStops(Turtle mouth, WellShape shape, int edges) {
    Flight flight = flightAt(mouth);
    foreach (step; 0 .. edges * mouth.edgeCells()) {
        Tread tread = wound(treadOf(shape, step), flight.winding);
        flight.frame.stop(middle(tread.x), middle(tread.y), step);
    }
}

struct Entry {
    Vertex surface;
    Way down;
    Ways branches;
    Found found;
}

Entry entryAt(Turtle frame, ref const Root root) {
    Vertex surface = vertexAt(frame, frame.openPen());
    return entryUnder(surface, root);
}

Entry entryUnder(ref const Vertex surface, ref const Root root) {
    Entry entry;
    entry.surface = surface;
    entry.down = downOf(entry.surface);
    Vertex bottom = neighborOf(entry.surface, entry.down);
    Memo memo;
    Bed bed = Bed.ofSurface(&root, &memo);
    if (isOpenVertex(bottom, bed)) {
        foreach (way; WAYS) {
            if (isLevelWay(way, entry.down)) {
                Vertex child = neighborOf(bottom, way);
                if (child.height < bottom.height && jointOf(bottom, child, way, bed) == Joint.level) {
                    entry.branches.items[entry.branches.count] = way;
                    entry.branches.count += 1;
                    entry.found = Found.some;
                }
            }
        }
    }
    return entry;
}

Entry clearEntryAt(Turtle frame, ref const Root root) {
    Entry entry = entryAt(frame, root);
    if (entry.found == Found.some) {
        bool taken = root.blocked.contains(frame.probeHash(SitePart.vertex));
        if (!taken) {
            taken = frame.probeRising().exists;
        }
        if (taken) {
            entry.found = Found.none;
        }
    }
    return entry;
}

bool isAditSite(Turtle frame) {
    Vertex at = vertexAt(frame, frame.openPen());
    return isSurface(at) && frame.probeRelief() >= ADIT_RELIEF && !frame.probeRising().exists && hasDaylightBeside(at);
}

Entry mouthNear(Turtle start, ref const Root root, Entrance kind) {
    if (kind != Entrance.adit) {
        return entryNear(start, root);
    } else {
        Turtle[MOST_ADIT_SITES] sites;
        sites[0] = start;
        uint count = 1;
        uint next = 0;
        Entry found;
        while (found.found == Found.none && next < count) {
            if (isAditSite(sites[next])) {
                found = clearEntryAt(sites[next], root);
            }
            if (count + 3 <= MOST_ADIT_SITES) {
                Turtle ahead = sites[next].forward(1);
                sites[count] = ahead;
                sites[count + 1] = ahead.left();
                sites[count + 2] = ahead.right();
                count += 3;
            }
            next += 1;
        }
        return found;
    }
}

Entry entryNear(Turtle start, ref const Root root) {
    Turtle frame = start;
    Entry entry = clearEntryAt(frame, root);
    uint tries = 1;
    while (entry.found == Found.none && tries < MOST_ENTRY_TRIES) {
        frame = frame.forward(1);
        if (tries % 3 == 0) {
            frame = frame.right();
        }
        entry = clearEntryAt(frame, root);
        tries += 1;
    }
    return entry;
}

struct Stop {
    Turtle site;
    Spot spot;
}

struct Stops {
    Stop[MOST_STOPS] items;
    uint count;

    void add(Turtle site, double x, double y, double z) {
        assert(count < MOST_STOPS);
        items[count] = Stop(site, Spot(cast(float) x, cast(float) y, cast(float) z));
        count += 1;
    }
}

Vec onCircle(Helix helix, double radius, double angle) {
    return helix.start.scaled(radius * cos(angle)).plus(helix.turn.scaled(radius * sin(angle)));
}

double wedgeAngle(double wedge) {
    return (wedge + 0.5) * 2 * PI / TURN_TREADS;
}

Vec toAlong(Way way, Vec chart) {
    Vec x = fromAlong(way, Vec(1, 0, 0));
    Vec y = fromAlong(way, Vec(0, 1, 0));
    Vec z = fromAlong(way, Vec(0, 0, 1));
    return Vec(chart.dot(x), chart.dot(y), chart.dot(z));
}

double angleOf(Helix helix, Way down, Way way) {
    Vec branch = toAlong(down, axisOf(way));
    double angle = atan2(branch.dot(helix.turn), branch.dot(helix.start));
    if (angle < 0) {
        return angle + 2 * PI;
    } else {
        return angle;
    }
}

Vec passageStop(ref const Tube tube, Vec up, Way way, int cell, double edge) {
    Vec aside = toAlong(way, strayAt(tube, up, cell, edge));
    return aside.plus(Vec(0, 0, cell));
}

bool isHoled(ref const Vertex at, ref Bed bed) {
    uint index = 0;
    while (index < WAY_COUNT && !isShaftDown(at, WAYS[index], bed)) {
        index += 1;
    }
    return index < WAY_COUNT;
}

bool isShaftDown(ref const Vertex at, Way way, ref Bed bed) {
    Vertex to = neighborOf(at, way);
    return to.height < at.height && jointOf(at, to, way, bed) == Joint.climb;
}

Way clearestBranch(ref const Entry entry, ref const Vertex bottom, Helix helix, ref Bed bed) {
    Way branch = entry.branches.items[0];
    double best = double.infinity;
    foreach (way; entry.branches.items[0 .. entry.branches.count]) {
        Vertex child = neighborOf(bottom, way);
        double score = fabs(angleOf(helix, entry.down, way) - PI);
        if (isHoled(child, bed)) {
            score += 2 * PI;
        }
        if (score < best) {
            best = score;
            branch = way;
        }
    }
    return branch;
}

void descentStops(ref Stops stops, ref const Entry entry, ref const Tube tube, Helix helix, Entrance entrance) {
    Turtle shaft = along(entry.surface.frame, entry.down);
    final switch (entrance) {
        case Entrance.stair:
            Vec rim = onCircle(helix, RIM_STOP, wedgeAngle(0));
            stops.add(shaft, rim.x, rim.y, 0);
            foreach (tread; 0 .. TURN_TREADS) {
                Vec at = onCircle(helix, TREAD_MIDDLE, wedgeAngle(tread));
                stops.add(shaft, at.x, at.y, tread);
            }
            break;
        case Entrance.pit:
            Vec rim = onCircle(helix, RIM_STOP, wedgeAngle(0));
            stops.add(shaft, rim.x, rim.y, 0);
            foreach (tread; 0 .. TURN_TREADS) {
                Vec at = onCircle(helix, RAMP_MIDDLE, wedgeAngle(tread));
                stops.add(shaft, at.x, at.y, tread);
            }
            break;
        case Entrance.adit:
            Way out_ = daylightOf(entry.surface).way;
            foreach (cell; ADIT_STOPS) {
                stops.add(along(entry.surface.frame, out_), 0, 0, cell);
            }
            Vec aim = toAlong(entry.down, tube.start);
            Vec side = toAlong(entry.down, tube.turn);
            foreach (tread; 1 .. TURN_TREADS) {
                Vec at = onCircle(Helix(aim, side), RAMP_MIDDLE, wedgeAngle(tread));
                stops.add(shaft, at.x, at.y, tread);
            }
            break;
        case Entrance.gully:
            double top = gullyFloor(tube.rim, -GULLY_LONG - 0.5, GULLY_STOPS[0].y);
            Vec rim = helix.start.scaled(-GULLY_LONG - 0.5).plus(helix.turn.scaled(GULLY_STOPS[0].y));
            stops.add(shaft, rim.x, rim.y, top);
            foreach (stop; GULLY_STOPS) {
                Vec at = helix.start.scaled(stop.x).plus(helix.turn.scaled(stop.y));
                stops.add(shaft, at.x, at.y, gullyFloor(tube.rim, stop.x, stop.y));
            }
            break;
        case Entrance.none:
            assert(false);
    }
}

void route(ref const Entry entry, ref const Root root) {
    Turtle shaft = along(entry.surface.frame, entry.down);
    int edge = shaft.edgeCells();
    Memo memo;
    Bed bed = Bed.ofSurface(&root, &memo);
    Vertex bottom = neighborOf(entry.surface, entry.down);
    Entrance entrance = entranceOf(entry.surface, bed);
    Tube way = tubeTo(entry.surface, bottom, entry.down, Joint.entrance, bed);
    Helix helix = Helix(toAlong(entry.down, way.start), toAlong(entry.down, way.turn));
    Stops stops;
    descentStops(stops, entry, way, helix, entrance);
    if (entrance == Entrance.gully) {
        Vec leaving = helix.start.scaled(-GULLY_LONG + 0.5);
        stops.add(shaft, leaving.x, leaving.y, edge);
    } else {
        Vec foot = onCircle(helix, RAMP_MIDDLE, wedgeAngle(0));
        stops.add(shaft, foot.x, foot.y, edge);
        stops.add(shaft, 0, 0, edge);
    }
    Way branch = clearestBranch(entry, bottom, helix, bed);
    Vertex child = neighborOf(bottom, branch);
    Tube passage = tubeTo(bottom, child, branch, Joint.level, bed);
    Turtle tube = along(bottom.frame, branch);
    foreach (cell; TUBE_STOPS) {
        Vec at = passageStop(passage, bottom.up, branch, cell, edge);
        stops.add(tube, at.x, at.y, at.z);
    }
    foreach (index; 0 .. stops.count) {
        Stop stop = stops.items[index];
        stop.site.stop(stop.spot.x, stop.spot.y, stop.spot.z);
    }
    foreach_reverse (index; 0 .. stops.count - 1) {
        Stop stop = stops.items[index];
        stop.site.stop(stop.spot.x, stop.spot.y, stop.spot.z);
    }
}

struct Descent {
    Vertex at;
    uint parent;
    Way way;
    ulong hash;
}

bool isReached(const(Descent)[] reached, ulong hash) {
    size_t index = 0;
    while (index < reached.length && reached[index].hash != hash) {
        index += 1;
    }
    return index < reached.length;
}

bool isRoutedTo(ref const Vertex at, ref const Vertex child, Way way, ref Bed bed) {
    Joint joint = jointOf(at, child, way, bed);
    return joint == Joint.level || (joint != Joint.none && child.height < at.height);
}

bool hasChuteBelow(ref const Vertex at, ref Bed bed) {
    Turtle down = along(at.frame, downOf(at));
    Lie lie = lieOf(down);
    double edge = down.edgeCells();
    ulong hash = down.probeHash(SitePart.edge);
    if (!(fabs(fabs(lie.far - lie.near) - edge) < VERTICAL_SLACK && lie.near < -SURFACE_BAND && lie.far < -SURFACE_BAND && lie.far < lie.near)) {
        return false;
    } else if (!(unitOf(hash, DRAIN_SALT) < bed.tuning.drainOdds) || unitOf(hash, DRAIN_SALT + 1) < bed.tuning.drainStairOdds) {
        return false;
    } else {
        return isInOpen(down.forward(1), lie.far) && keepsInRock(at, at.frame.probeHash(SitePart.vertex), bed) && probeWell(at, bed).found == Found.none && isOpenVertex(at, bed);
    }
}

void helixStops(Turtle link, double middle, bool first) {
    Helix helix = helixOf(link);
    if (first) {
        Vec rim = onCircle(helix, RIM_STOP, wedgeAngle(0));
        link.stop(rim.x, rim.y, 0);
    }
    foreach (tread; 0 .. TURN_TREADS) {
        Vec on = onCircle(helix, middle, wedgeAngle(tread));
        link.stop(on.x, on.y, tread);
    }
}

void gullyStops(Turtle link, ref const Tube tube, Way way) {
    Helix helix = helixOf(link);
    foreach (index; 0 .. GULLY_STOPS.length) {
        Vec at = helix.start.scaled(GULLY_STOPS[index].x).plus(helix.turn.scaled(GULLY_STOPS[index].y));
        link.stop(at.x, at.y, gullyFloor(tube.rim, GULLY_STOPS[index].x, GULLY_STOPS[index].y));
    }
}

void linkStops(ref const Vertex upper, ref const Vertex lower, Way way, Joint joint, ref Bed bed, bool first) {
    Turtle link = along(upper.frame, way);
    Tube tube = tubeTo(upper, lower, way, joint, bed);
    final switch (tube.form) {
        case Form.passage:
        case Form.rift:
        case Form.ledged:
            foreach (cell; LINK_STOPS) {
                Vec at = passageStop(tube, upper.up, way, cell, link.edgeCells());
                link.stop(at.x, at.y, at.z);
            }
            break;
        case Form.stair:
            helixStops(link, TREAD_MIDDLE, first);
            break;
        case Form.ramp:
            helixStops(link, RAMP_MIDDLE, first);
            break;
        case Form.gully:
            gullyStops(link, tube, way);
            break;
    }
}

Found routeToDrain(ref const Entry entry, ref const Root root) {
    Memo memo;
    Bed bed = Bed.ofSurface(&root, &memo);
    Descent[MOST_DESCENT] reached;
    reached[0] = Descent(neighborOf(entry.surface, entry.down), 0, entry.down);
    reached[0].hash = reached[0].at.frame.probeHash(SitePart.vertex);
    if (!probeSunk(entry.surface, entry.surface.frame.probeHash(SitePart.vertex), bed) || isOverVoid(reached[0].at)) {
        return Found.none;
    }
    uint count = 1;
    uint next = 0;
    while (next < count && !hasChuteBelow(reached[next].at, bed)) {
        foreach (way; WAYS) {
            Vertex child = neighborOf(reached[next].at, way);
            ulong hash = child.frame.probeHash(SitePart.vertex);
            if (count < MOST_DESCENT && !isSurface(child) && !isReached(reached[0 .. count], hash) && isRoutedTo(reached[next].at, child, way, bed) && (!isOverVoid(child) || hasChuteBelow(child, bed))) {
                reached[count] = Descent(child, next, way, hash);
                count += 1;
            }
        }
        next += 1;
    }
    if (!(next < count && next > 0)) {
        return Found.none;
    } else {
        uint[MOST_DESCENT] path;
        uint steps = 0;
        uint at = next;
        while (at != 0) {
            path[steps] = at;
            steps += 1;
            at = reached[at].parent;
        }
        foreach_reverse (index; 0 .. steps) {
            Descent step = reached[path[index]];
            linkStops(reached[step.parent].at, step.at, step.way, jointOf(reached[step.parent].at, step.at, step.way, bed), bed, index == steps - 1);
        }
        Turtle chute = along(reached[next].at.frame, downOf(reached[next].at));
        chute.stop(0, 0, CHUTE_ENTRY);
        chute.stop(0, 0, chute.edgeCells() - 1);
        return Found.some;
    }
}

Vec gateOf(ref const Entry entry, ref const Root root) {
    Memo memo;
    Bed bed = Bed.ofSurface(&root, &memo);
    if (entranceOf(entry.surface, bed) == Entrance.adit) {
        return axisOf(daylightOf(entry.surface).way);
    } else {
        Helix helix = helixOf(along(entry.surface.frame, entry.down));
        return fromAlong(entry.down, helix.start);
    }
}

double doorOf(ref const Entry entry, ref const Root root) {
    Memo memo;
    Bed bed = Bed.ofSurface(&root, &memo);
    if (entranceOf(entry.surface, bed) == Entrance.adit) {
        return 0;
    } else {
        return DOOR_OUT;
    }
}

void enter(ref const Entry entry, ref const Root root) {
    Way rising = opposite(entry.down);
    Turtle upright = along(entry.surface.frame, rising);
    Vec inUpright = toAlong(rising, gateOf(entry, root));
    Turtle door = upright;
    Vec x = Vec(1, 0, 0);
    uint turns = 0;
    while (turns < 4 && x.dot(inUpright) > -0.5) {
        door = door.rollRight();
        x = Vec(x.y, -x.x, 0);
        turns += 1;
    }
    door.entrance(-doorOf(entry, root), 0, 0);
}
