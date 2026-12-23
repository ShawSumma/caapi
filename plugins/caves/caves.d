module plugins.caves.caves;

import core.stdc.math : asinh, atan2, ceil, fabs, floor, sin, sqrt, tanh;
import contract.material : Material, Surface;
import contract.site : Pen, SitePart;
import contract.tags : MaybeIndex;
import plugins.carve.carve : Choice, MOST_ROW, Slab, Triad, aimed, axisOf, carried, centerOf, chartOf, edgeHash, fromAlong, penCarried, physicalOf, triadAt;
import plugins.caves.graph : Bed, Openness, Vertex, bandOf, daylightOf, depthOf, downOf, entranceOf, isAlongWell, isLevelWay, isOpenedBy, isSurface, jointOf, neighborOf, placeOf, probeWell, themeOf;
import plugins.caves.tables : ADIT_HALL, ADIT_PATH, ADIT_STOPS, ADIT_TALL, ARM_SALT, ARM_TILT, BEAM_FLOOR, BEAM_HEIGHT, BEAM_ROOT, BEAM_SKEW, BEAM_STRIDE, BEAM_TILT, BULGE_SALT, BURROW_RADIUS, CAVERN_RADIUS, CAVERN_SALT, CELL_SALT, CHANDELIER_ATTEMPTS, CHANDELIER_REACH, CHANDELIER_SALT_STEP, CLEARANCE, COLUMN_STEP, CORRIDOR_HALF, CUT_DEEPEST, CUT_SALT, CUT_SPREAD, CUT_SWAY, CUT_WALL, CUT_WAVE, DOME_SALT, DOME_SPREAD, Entrance, FIRST_BAND, FLOOR_SALT, FORM_SALT, Form, GROWTH_COUNT_SALT, GROWTH_STRIDE, GULLY_BACK_RUN, GULLY_HEADROOM, GULLY_LONG, GULLY_MIDDLE, GULLY_RUN, GULLY_TURN, GULLY_WIDE, Growing, Growth, HAND_SKEW, HANG_REACH, HUB_DROP, JUNCTION_MARGIN, Joint, LEAST_BULGE, LEAST_DOME_HEIGHT, LEAST_RADIUS, LEAST_STAND_ASIDE, LEAST_SWAY, LEAST_TIP_HEIGHT, LEDGE_INSET, LEDGE_RADIUS, LEDGE_RISE, LEDGE_THICKNESS, LOWERED, Leads, MOST_BULGE, MOST_DOME, MOST_DOME_HEIGHT, MOST_FORMATIONS, MOST_RADIUS, MOST_SWAY, MOUTH_DEEP, MOUTH_HIGH, MOUTH_LOW, MOUTH_ROOM, MOUTH_TOP, MOUTH_WIDE, Mouth, NOISE_SCALE, OPEN_DEEPEST, PAD_FROM, PAD_GRADE, PAD_UNTIL, PLUS_WAYS, Place, RAMP_THICKNESS, RELIEF_REACH, RELIEF_ROW, RELIEF_SLACK, RELIEF_SPACING, RIFT_HALF, RIFT_TALL, RIM_LOBES, RIM_MEAN, RIM_SALT, RIM_SWAYS, RIM_WAVES, ROOF_KEEP, RUBBLE_PATCH, Rules, SALT_STRIDE, SKIN, SOIL_DEPTH, STAND_REACH, STYLE_SALT, SURFACE_KEPT, SWAY_SALT, Shape, Skin, Space, TIGHT_JUNCTION, TUBE_HEIGHT, Top, WellPass, choiceOf, countIn, lengthIn, pickIn, widthIn, Caves, Materials, Tuning;
import plugins.turtle.turtle : Around, Drawing, EDGE_FACES, Found, Hashed, PI, PORT, TURN_TREADS, Turtle, WAYS, WAY_COUNT, Way, along, between, clamped, hashedAround, higherOf, lowerOf, opposite, signOf, smoothed, unitOf;
import plugins.turtle.vectors : Vec, crossed, dot, latticeHash, length, minus, mixed, noiseAt, normalized, plus, rejected, scaled, squared;

struct Tube {
    Vec axis;
    Vec upFar;
    Vec liftNear;
    Vec liftFar;
    Vec start;
    Vec turn;
    Vec side;
    double radius = 0;
    double bulge = 0;
    double sway = 0;
    double lift = 0;
    double rim = 0;
    double reach = 0;
    Form form;
    Top top;
    Leads leads;
}

enum uint ALONG_STEPS = MOST_ROW + 2;

struct Bent {
    Vec stray;
    Vec lifted;
    double radius = 0;
}

struct Bends {
    Bent[ALONG_STEPS] steps;

    static Bends of(ref const Tube tube, Vec up, double edge) {
        Bends made;
        foreach (index; 0 .. ALONG_STEPS) {
            made.steps[index] = bentAt(tube, up, index + 0.5, edge);
        }
        return made;
    }

    Bent at(ref const Tube tube, Vec up, double along, double edge) const {
        double shifted = along - 0.5;
        if (shifted >= 0 && shifted < ALONG_STEPS && floor(shifted) == shifted) {
            return steps[cast(size_t) shifted];
        } else {
            return bentAt(tube, up, along, edge);
        }
    }
}

Bent bentAt(ref const Tube tube, Vec up, double along, double edge) {
    double share = along / edge;
    return Bent(strayAt(tube, up, along, edge), liftedAt(tube, up, share), tube.radius + tube.bulge * sin(PI * share));
}

struct Formation {
    Vec base;
    Vec direction;
    double length = 0;
    double width = 0;
    Material material;
    Shape shape;
}

struct Relief {
    double[RELIEF_ROW * RELIEF_ROW] lift = 0;
    Vec origin;
    Vec u;
    Vec v;
    Vec up;
}

struct Cut {
    Vec up;
    Vec outward;
    Vec lift;
    ulong hash;
    double daylight = 0;
    double edge = 0;
}

struct Scene {
    Vertex at;
    Triad triad;
    Tube[WAY_COUNT] tubes;
    Bends[WAY_COUNT] bends;
    Formation[MOST_FORMATIONS] formations;
    WellPass well;
    Relief relief;
    Cut cut;
    Surface ground;
    double[RIM_WAVES] sways = 0;
    double[RIM_WAVES] phases = 0;
    ulong seed;
    double dome = 0;
    double domeHeight = 0;
    double bowl = 0;
    double edge = 0;
    double low = 0;
    double high = 0;
    double wide = 0;
    double beams = 0;
    double roof = 0;
    Skin skin;
    uint count;
    uint formationCount;
    MaybeIndex!Tube landing;
    Place place;
    Entrance entrance;
    const(Rules)* rule;
    const(Caves)* caves;

    void add(Formation formation) {
        if (formationCount < MOST_FORMATIONS) {
            formations[formationCount] = formation;
            formationCount += 1;
            double far = sqrt(formation.base.squared) + formation.length + formation.width + SKIN;
            if (formation.shape == Shape.beam && far > beams) {
                beams = far;
            }
        }
    }
}

double liftOf(ref const Vertex at, ref const Vertex to, Way way) {
    double half = at.frame.edgeCells() / 2.0;
    double bowed = (at.height + to.height) / 2 - aimed(at.pen, way).forward(half).height();
    return bowed * mixed(at.up, to.up, 0.5).normalized.rejected(axisOf(way)).length;
}

double radiusOf(ref const Vertex near, ref const Vertex far, ref const Tuning tuning) {
    double depth = depthOf(near);
    if (depthOf(far) > depth) {
        depth = depthOf(far);
    }
    return tuning.tubeRadii[bandOf(depth)];
}

bool isCavern(ref const Vertex at, ulong hash, ref const Tuning tuning) {
    return !isSurface(at) && depthOf(at) >= FIRST_BAND && unitOf(hash, CAVERN_SALT) < tuning.cavernOdds;
}

bool isWalking(Form form) {
    final switch (form) {
        case Form.passage:
        case Form.rift:
        case Form.ledged:
            return true;
        case Form.gully:
            return false;
    }
}

Vec handed(Vec aside, ref const Vertex at, Way way) {
    Helix helix = helixOf(along(at.frame, way));
    if (aside.dot(fromAlong(way, helix.start).plus(fromAlong(way, helix.turn).scaled(HAND_SKEW))) < 0) {
        return aside.scaled(-1);
    } else {
        return aside;
    }
}

void shapePassage(ref Tube tube, ref const Vertex at, ref const Vertex to, Way way, ref const Tuning tuning) {
    ulong mine = at.frame.probeHash(SitePart.vertex);
    ulong theirs = to.frame.probeHash(SitePart.vertex);
    ulong hash = edgeHash(at.frame, way);
    double hand = 1;
    if (theirs < mine) {
        hand = -1;
    }
    tube.lift = liftOf(at, to, way);
    tube.form = Form.passage;
    if (isCavern(at, mine, tuning) || isCavern(to, theirs, tuning)) {
        tube.radius = CAVERN_RADIUS;
    } else {
        double chosen = unitOf(along(at.frame, way).probeHash(SitePart.line), STYLE_SALT);
        if (chosen >= tuning.riftOdds && chosen < tuning.riftOdds + tuning.ledgeOdds + tuning.burrowOdds) {
            tube.side = handed(crossed(tube.axis, mixed(at.up, to.up, 0.5)).normalized, at, way);
        }
        if (chosen < tuning.riftOdds) {
            tube.form = Form.rift;
            tube.radius = RIFT_HALF;
        } else if (chosen < tuning.riftOdds + tuning.ledgeOdds) {
            tube.form = Form.ledged;
            tube.radius = LEDGE_RADIUS;
        } else if (chosen < tuning.riftOdds + tuning.ledgeOdds + tuning.burrowOdds) {
            tube.radius = BURROW_RADIUS;
            tube.sway = hand * between(hash, SWAY_SALT, LEAST_SWAY, MOST_SWAY);
        } else {
            tube.radius = radiusOf(at, to, tuning);
            tube.bulge = clamped(between(hash, BULGE_SALT, LEAST_BULGE, MOST_BULGE), LEAST_RADIUS - tube.radius, MOST_RADIUS - tube.radius);
        }
    }
}

void shapeVertical(ref Tube tube, ref const Vertex at, Way way) {
    tube.form = Form.gully;
    tube.radius = GULLY_LONG;
    Helix helix = helixOf(along(at.frame, way));
    tube.start = fromAlong(way, helix.start);
    tube.turn = fromAlong(way, helix.turn);
}

void shapeEntrance(ref Tube tube, ref const Vertex at, Way way, ref const Vertex surface, ref Bed bed) {
    shapeVertical(tube, at, way);
    final switch (entranceOf(surface, bed)) {
        case Entrance.adit:
            aimAtDaylight(tube, surface);
            break;
        case Entrance.gully:
            tube.rim = gullyRimOf(surface);
            break;
        case Entrance.none:
            break;
    }
}

Way wayOf(Vec direction) {
    uint index = 0;
    while (index < WAY_COUNT && axisOf(WAYS[index]).dot(direction) < 0.5) {
        index += 1;
    }
    return WAYS[index];
}

Drawing stepped(Drawing pen, Way way, double cells) {
    if (cells < 0) {
        return penCarried(pen, opposite(way), -cells);
    } else {
        return penCarried(pen, way, cells);
    }
}

double gullyRimOf(ref const Vertex surface) {
    Way down = downOf(surface);
    Helix helix = helixOf(along(surface.frame, down));
    Drawing start = stepped(surface.pen, wayOf(fromAlong(down, helix.start)), -GULLY_LONG);
    Drawing lane = stepped(start, wayOf(fromAlong(down, helix.turn)), GULLY_MIDDLE);
    return clamped(lane.relief() - lane.height(), MOUTH_LOW, MOUTH_HIGH);
}

Relief reliefAround(Drawing pen, Vec up, Way u, Way v, Vec origin) {
    Relief made;
    made.origin = origin;
    made.u = axisOf(u);
    made.v = axisOf(v);
    made.up = up;
    foreach (i; 0 .. RELIEF_ROW) {
        Drawing row = stepped(pen, u, (i - RELIEF_REACH) * RELIEF_SPACING);
        foreach (j; 0 .. RELIEF_ROW) {
            Drawing at = stepped(row, v, (j - RELIEF_REACH) * RELIEF_SPACING);
            made.lift[i * RELIEF_ROW + j] = at.relief() - at.height();
        }
    }
    return made;
}

double surfaceAt(ref const Relief relief, Vec point) {
    Vec local = point.minus(relief.origin);
    double a = clamped(local.dot(relief.u) / RELIEF_SPACING + RELIEF_REACH, 0.0, RELIEF_ROW - 1.0);
    double b = clamped(local.dot(relief.v) / RELIEF_SPACING + RELIEF_REACH, 0.0, RELIEF_ROW - 1.0);
    int i = lowerOf(cast(int) floor(a), RELIEF_ROW - 2);
    int j = lowerOf(cast(int) floor(b), RELIEF_ROW - 2);
    double across = a - i;
    double along = b - j;
    double nearLow = relief.lift[i * RELIEF_ROW + j];
    double nearHigh = relief.lift[i * RELIEF_ROW + j + 1];
    double farLow = relief.lift[(i + 1) * RELIEF_ROW + j];
    double farHigh = relief.lift[(i + 1) * RELIEF_ROW + j + 1];
    double near = nearLow + (nearHigh - nearLow) * along;
    double far = farLow + (farHigh - farLow) * along;
    Vec column = relief.origin.plus(relief.u.scaled((a - RELIEF_REACH) * RELIEF_SPACING)).plus(relief.v.scaled((b - RELIEF_REACH) * RELIEF_SPACING));
    return column.dot(relief.up) + near + (far - near) * across;
}

Way levelAcross(Vec up) {
    if (fabs(up.x) < fabs(up.y)) {
        return Way.xPlus;
    } else {
        return Way.yPlus;
    }
}

Cut cutOf(Vec up, Way outward, ulong hash, double daylight, double edge) {
    Vec axis = axisOf(outward);
    return Cut(up, axis, up.rejected(axis).normalized, hash, daylight, edge);
}

double cutFloor(ref const Cut cut, double along) {
    double flat = ADIT_STOPS[0];
    return cut.daylight * smoothed(clamped((along - flat) / (cut.edge - flat), 0.0, 1.0));
}

double cutSway(ref const Cut cut, double along) {
    return CUT_SWAY * sin(2 * PI * (along / CUT_WAVE + unitOf(cut.hash, CUT_SALT)));
}

Space cutSpaceOf(ref const Cut cut, ref const Relief relief, Vec point) {
    double along = point.dot(cut.outward);
    double height = point.dot(cut.up);
    double surface = surfaceAt(relief, point);
    double floor = cutFloor(cut, along);
    if (!(along > 0) || !(height > floor) || !(height < surface + MOUTH_ROOM)) {
        return Space.rock;
    } else {
        double side = point.rejected(cut.outward).rejected(cut.lift).length;
        double half = ADIT_PATH + cutSway(cut, along);
        if (surface - floor > CUT_DEEPEST) {
            double share = side / half;
            if (share < 1 && height < floor + ADIT_TALL * sqrt(1 - share * share)) {
                return Space.air;
            } else {
                return Space.rock;
            }
        } else {
            double ground = floor;
            if (side > half) {
                ground = floor + CUT_WALL + (side - half) / CUT_SPREAD;
            }
            if (height > ground && ground < surface - LOWERED) {
                return Space.air;
            } else {
                return Space.rock;
            }
        }
    }
}

Choice floorDressed(ref const Surface ground, double depth, double patch, Material rubble) {
    if (depth < SOIL_DEPTH) {
        return Choice.dress(ground.cover);
    } else if (patch > RUBBLE_PATCH) {
        return Choice.dress(rubble);
    } else {
        return Choice.keep();
    }
}

Choice underDressed(ref const Surface ground, double depth) {
    if (depth < SOIL_DEPTH) {
        return Choice.dress(ground.soil);
    } else {
        return Choice.keep();
    }
}

void aimAtDaylight(ref Tube tube, ref const Vertex surface) {
    Vec out_ = axisOf(daylightOf(surface).way);
    Vec aside = handed(crossed(axisOf(downOf(surface)), out_), surface, downOf(surface));
    tube.start = out_.scaled(-1);
    tube.turn = aside;
}

double reachOf(ref const Tube tube) {
    if (tube.form == Form.rift) {
        return RIFT_TALL + tube.radius + fabs(tube.lift) + SKIN;
    } else {
        return TUBE_HEIGHT * (tube.radius + fabs(tube.bulge)) + fabs(tube.sway) + fabs(tube.lift) + SKIN;
    }
}

Tube tubeTo(ref const Vertex at, ref const Vertex to, Way way, Joint joint, ref Bed bed) {
    Tube tube;
    tube.axis = axisOf(way);
    tube.upFar = to.up;
    tube.liftNear = at.up.rejected(tube.axis);
    tube.liftFar = to.up.rejected(tube.axis);
    final switch (joint) {
        case Joint.level:
            shapePassage(tube, at, to, way, bed.tuning);
            break;
        case Joint.climb:
            shapeVertical(tube, at, way);
            tube.leads = Leads.deeper;
            break;
        case Joint.entrance:
            if (isSurface(at)) {
                shapeEntrance(tube, at, way, at, bed);
            } else {
                shapeEntrance(tube, at, way, to, bed);
            }
            break;
        case Joint.none:
            assert(false);
    }
    tube.top = Top.far;
    if (at.height > to.height) {
        tube.top = Top.near;
    }
    tube.reach = reachOf(tube);
    return tube;
}

struct Helix {
    Vec start;
    Vec turn;
}

immutable Vec[4] PENTAGON_DIRECTIONS = [Vec(1, 0, 0), Vec(0, -1, 0), Vec(-1, 0, 0), Vec(0, 1, 0)];

Helix helixOf(Turtle shaft) {
    Hashed rolls = hashedAround(shaft, Around.rolled);
    uint next = (rolls.least + 1) % EDGE_FACES;
    uint previous = (rolls.least + EDGE_FACES - 1) % EDGE_FACES;
    uint turn = next;
    if (rolls.hashes[previous] < rolls.hashes[next]) {
        turn = previous;
    }
    return Helix(PENTAGON_DIRECTIONS[rolls.least], PENTAGON_DIRECTIONS[turn]);
}

double bowlOf(ref const Vertex at) {
    Pen pen = at.pen.pen;
    double sinh = pen.ground[0] * pen.frame[12] + pen.ground[1] * pen.frame[13] + pen.ground[2] * pen.frame[14] - pen.ground[3] * pen.frame[15];
    double depth = asinh(sinh);
    return fabs(tanh(depth)) / 2 * depth / at.height;
}

Scene sceneAt(ref const Vertex at, ref Bed bed) {
    Scene scene;
    scene.at = at;
    scene.caves = bed.root.caves;
    scene.edge = at.frame.edgeCells();
    if (isSurface(at)) {
        scene.entrance = entranceOf(at, bed);
    } else {
        scene.bowl = bowlOf(at);
    }
    scene.triad = triadAt(at.frame);
    scene.seed = at.frame.probeHash(SitePart.vertex);
    if (!isSurface(at) && bed.mouth == Mouth.open && !isCavern(at, scene.seed, bed.tuning)) {
        roofOver(scene, at);
    }
    scene.place = placeOf(at);
    scene.rule = themeOf(at, bed);
    if (!isSurface(at)) {
        scene.well = probeWell(at, bed);
    }
    double widest = 0;
    foreach (way; WAYS) {
        if (!isAlongWell(scene.well, way)) {
            Vertex to = neighborOf(at, way);
            Joint joint = jointOf(at, to, way, bed);
            if (joint != Joint.none) {
                Tube tube = tubeTo(at, to, way, joint, bed);
                if (isWalking(tube.form) && tube.radius + tube.bulge > widest) {
                    widest = tube.radius + tube.bulge;
                } else if (!isWalking(tube.form) && tube.top == Top.far) {
                    scene.landing = MaybeIndex!Tube.of(scene.count);
                }
                scene.tubes[scene.count] = tube;
                if (isWalking(tube.form)) {
                    scene.bends[scene.count] = Bends.of(tube, at.up, scene.edge);
                }
                scene.count += 1;
            }
        }
    }
    if (scene.place == Place.chamber) {
        uint band = bandOf(depthOf(at));
        double dome = widest + JUNCTION_MARGIN;
        if ((scene.count >= 3 && widest > TIGHT_JUNCTION) || unitOf(scene.seed, DOME_SALT) < bed.tuning.chamberOdds || isOpenedBy(scene.well, bed)) {
            dome = bed.tuning.domeSizes[band] + between(scene.seed, DOME_SALT + 1, -DOME_SPREAD, DOME_SPREAD);
        }
        if (scene.rule.dome > 0) {
            dome = scene.rule.dome;
        }
        if (hasGully(scene) || isCavern(at, scene.seed, bed.tuning)) {
            dome = MOST_DOME;
        }
        if (dome < widest + JUNCTION_MARGIN) {
            dome = widest + JUNCTION_MARGIN;
        }
        if (dome > MOST_DOME) {
            dome = MOST_DOME;
        }
        scene.dome = dome;
        scene.domeHeight = dome * between(scene.seed, DOME_SALT + 2, LEAST_DOME_HEIGHT, MOST_DOME_HEIGHT);
        double highest = MOST_DOME - scene.bowl * dome * dome;
        if (scene.domeHeight > highest) {
            scene.domeHeight = highest;
        }
        scene.low = -SKIN;
        scene.high = scene.domeHeight + scene.bowl * dome * dome + SKIN;
        scene.wide = (dome + SKIN) * (dome + SKIN);
        if (!scene.landing.exists) {
            addFormations(scene);
        }
    } else {
        scene.low = MOUTH_LOW - MOUTH_DEEP - SKIN;
        scene.high = MOUTH_TOP + SKIN;
        scene.wide = MOUTH_WIDE * MOUTH_WIDE;
        shapeMouth(scene);
    }
    return scene;
}

bool hasGully(ref const Scene scene) {
    return entranceTubeOf(scene) < scene.count;
}

Way[2] levelWaysOf(Way down) {
    Way[2] level;
    uint count = 0;
    foreach (way; PLUS_WAYS) {
        if (isLevelWay(way, down)) {
            level[count] = way;
            count += 1;
        }
    }
    return level;
}

void shapeMouth(ref Scene scene) {
    Way[2] level = levelWaysOf(downOf(scene.at));
    scene.relief = reliefAround(scene.at.pen, scene.at.up, level[0], level[1], Vec(0, 0, 0));
    scene.ground = scene.at.pen.surface();
    foreach (index; 0 .. RIM_WAVES) {
        scene.sways[index] = RIM_SWAYS[index] * unitOf(scene.seed, RIM_SALT + index);
        scene.phases[index] = 2 * PI * unitOf(scene.seed, RIM_SALT + RIM_WAVES + index);
    }
    if (scene.entrance == Entrance.adit) {
        Way outward = daylightOf(scene.at).way;
        scene.cut = cutOf(scene.at.up, outward, edgeHash(scene.at.frame, outward), along(scene.at.frame, outward).forward(1).probeRelief(), scene.edge);
    }
}

double rimAt(ref const Scene scene, double turn) {
    double angle = turn * 2 * PI / TURN_TREADS;
    double rim = RIM_MEAN;
    foreach (index; 0 .. RIM_WAVES) {
        rim += scene.sways[index] * sin(RIM_LOBES[index] * angle + scene.phases[index]);
    }
    return rim;
}

enum uint ROOF_VERTICES = 1 + 4 + 4 * 3;

struct RoofProbes {
    ulong[ROOF_VERTICES] seen;
    uint count;
    double lowest = double.infinity;

    void consider(Turtle vertex) {
        ulong hash = vertex.probeHash(SitePart.vertex);
        uint index = 0;
        while (index < count && seen[index] != hash) {
            index += 1;
        }
        if (index == count) {
            seen[count] = hash;
            count += 1;
            lowest = lowerOf(lowest, vertex.probeRelief());
        }
    }
}

void roofOver(ref Scene scene, ref const Vertex at) {
    RoofProbes probes;
    probes.consider(at.frame);
    Way down = downOf(at);
    foreach (way; WAYS) {
        if (isLevelWay(way, down)) {
            Turtle beside = carried(at.frame, way);
            probes.consider(beside);
            foreach (onward; WAYS) {
                if (isLevelWay(onward, down) && onward != opposite(way)) {
                    probes.consider(carried(beside, onward));
                }
            }
        }
    }
    double lowest = probes.lowest;
    scene.skin = Skin.kept;
    scene.roof = lowest - RELIEF_SLACK - at.height - SURFACE_KEPT;
}

Vec horizontalOf(ref const Scene scene, ulong salt) {
    Vec physical = Vec(between(scene.seed, salt, -1, 1), between(scene.seed, salt + 1, -1, 1), between(scene.seed, salt + 2, -1, 1));
    return chartOf(scene.triad, physical).rejected(scene.at.up).normalized;
}

double rayDistance(Vec point, Vec axis) {
    double along = point.dot(axis);
    if (along <= 0) {
        return sqrt(point.squared);
    } else {
        return sqrt(point.minus(axis.scaled(along)).squared);
    }
}

bool isClear(ref const Scene scene, Vec floorPoint) {
    uint index = 0;
    while (index < scene.count && !isBesideTube(scene.tubes[index], floorPoint)) {
        index += 1;
    }
    return index == scene.count;
}

bool isBesideTube(ref const Tube tube, Vec floorPoint) {
    return rayDistance(floorPoint, tube.axis) < tube.radius + tube.bulge + fabs(tube.sway) + fabs(tube.lift) + CLEARANCE;
}

bool isClearOverhead(ref const Scene scene, Vec foot) {
    Vec floor = floorAt(scene, foot);
    double top = ceilingAt(scene, sqrt(foot.squared)) + CLEARANCE;
    uint index = 0;
    while (index < scene.count && !(scene.tubes[index].top == Top.far && isOpenOver(scene, index, floor, top))) {
        index += 1;
    }
    return index == scene.count;
}

bool isOpenOver(ref const Scene scene, uint tube, Vec floor, double top) {
    double height = 0;
    while (height <= top && tubeSpace(scene, tube, floor.plus(scene.at.up.scaled(height))) == Space.rock) {
        height += COLUMN_STEP;
    }
    return height <= top;
}

double ceilingAt(ref const Scene scene, double across) {
    double share = across / scene.dome;
    return scene.domeHeight * sqrt(1 - share * share);
}

Vec floorAt(ref const Scene scene, Vec foot) {
    return foot.plus(scene.at.up.scaled(scene.bowl * foot.squared));
}

void hang(ref Scene scene, ulong salt, ref const Growth growth) {
    Vec side = horizontalOf(scene, salt);
    double across = scene.dome * pickIn(scene.seed, salt + 3, HANG_REACH);
    Vec foot = side.scaled(across);
    if (isClearOverhead(scene, foot)) {
        double ceiling = ceilingAt(scene, across);
        double length = lengthIn(scene.seed, salt + 4, growth);
        if (length > ceiling - LEAST_TIP_HEIGHT) {
            length = ceiling - LEAST_TIP_HEIGHT;
        }
        if (length > 1) {
            Vec base = floorAt(scene, foot).plus(scene.at.up.scaled(ceiling + 1));
            scene.add(Formation(base, scene.at.up.scaled(-1), length + 1, widthIn(scene.seed, salt + 5, growth), growth.material, Shape.cone));
        }
    }
}

void stand(ref Scene scene, ulong salt, ref const Growth growth) {
    Vec side = horizontalOf(scene, salt);
    double width = widthIn(scene.seed, salt + 5, growth);
    double across = scene.dome * pickIn(scene.seed, salt + 3, STAND_REACH);
    Vec foot = side.scaled(across);
    if (across >= width + LEAST_STAND_ASIDE && isClear(scene, foot)) {
        double length = lengthIn(scene.seed, salt + 4, growth);
        if (length > ceilingAt(scene, across) - 1) {
            length = ceilingAt(scene, across) - 1;
        }
        scene.add(Formation(floorAt(scene, foot).minus(scene.at.up), scene.at.up, length + 1, width, growth.material, Shape.cone));
    }
}

void chandelier(ref Scene scene, ulong salt, uint arms, ref const Growth growth) {
    Vec side = horizontalOf(scene, salt);
    double across = scene.dome * pickIn(scene.seed, salt + 3, CHANDELIER_REACH);
    Vec foot = side.scaled(across);
    if (isClearOverhead(scene, foot)) {
        double ceiling = ceilingAt(scene, across);
        double lowest = ceiling - LEAST_TIP_HEIGHT - HUB_DROP;
        Vec hub = floorAt(scene, foot).plus(scene.at.up.scaled(ceiling - HUB_DROP));
        foreach (arm; 0 .. arms) {
            ulong armSalt = salt + ARM_SALT + arm * SALT_STRIDE;
            Vec outward = horizontalOf(scene, armSalt);
            double tilt = pickIn(scene.seed, armSalt + 3, ARM_TILT);
            Vec direction = scene.at.up.scaled(-1).plus(outward.scaled(tilt)).normalized;
            double length = lengthIn(scene.seed, armSalt + 4, growth);
            double sinking = -direction.dot(scene.at.up);
            if (sinking * length > lowest) {
                length = lowest / sinking;
            }
            if (length > 1) {
                scene.add(Formation(hub, direction, length, widthIn(scene.seed, armSalt + 5, growth), growth.material, Shape.cone));
            }
        }
    }
}

void crystal(ref Scene scene, ulong salt, ref const Growth growth) {
    Vec side = horizontalOf(scene, salt);
    Vec across = horizontalOf(scene, salt + SALT_STRIDE);
    double height = BEAM_FLOOR + pickIn(scene.seed, salt + 3, BEAM_HEIGHT) * (scene.domeHeight - BEAM_FLOOR);
    double tilt = pickIn(scene.seed, salt + 4, BEAM_TILT);
    Vec base = floorAt(scene, side.scaled(scene.dome * BEAM_ROOT)).plus(scene.at.up.scaled(height));
    Vec direction = side.scaled(-1).plus(across.scaled(BEAM_SKEW)).plus(scene.at.up.scaled(tilt)).normalized;
    double length = lengthIn(scene.seed, salt + 5, growth);
    scene.add(Formation(base, direction, length, widthIn(scene.seed, salt + 6, growth), growth.material, Shape.beam));
}

void grow(ref Scene scene, ulong salt, ref const Growth growth) {
    uint count = countIn(scene.seed, salt + GROWTH_COUNT_SALT, growth);
    final switch (growth.growing) {
        case Growing.hanging:
            foreach (index; 0 .. count) {
                hang(scene, salt + index * SALT_STRIDE, growth);
            }
            break;
        case Growing.standing:
            foreach (index; 0 .. count) {
                stand(scene, salt + index * SALT_STRIDE, growth);
            }
            break;
        case Growing.chandelier:
            uint attempt = 0;
            uint before = scene.formationCount;
            while (attempt < CHANDELIER_ATTEMPTS && scene.formationCount == before) {
                chandelier(scene, salt + attempt * CHANDELIER_SALT_STEP, count, growth);
                attempt += 1;
            }
            break;
        case Growing.beam:
            foreach (index; 0 .. count) {
                crystal(scene, salt + index * BEAM_STRIDE, growth);
            }
            break;
    }
}

void addFormations(ref Scene scene) {
    foreach (index, ref growth; scene.rule.formations.slice()) {
        grow(scene, FORM_SALT + index * GROWTH_STRIDE, growth);
    }
}

Vec liftedAt(ref const Tube tube, Vec up, double share) {
    return mixed(tube.liftNear, tube.liftFar, share).normalized;
}

double floorHeight(ref const Tube tube, Vec point, Vec up, double edge) {
    double along = point.dot(tube.axis);
    Vec across = point.minus(tube.axis.scaled(along));
    return across.dot(liftedAt(tube, up, along / edge));
}

Vec strayAt(ref const Tube tube, Vec up, double along, double edge) {
    double share = clamped(along / edge, 0.0, 1.0);
    return tube.side.scaled(tube.sway * sin(2 * PI * share)).plus(liftedAt(tube, up, share).scaled(4 * tube.lift * share * (1 - share)));
}

Vec straightened(ref const Tube tube, Vec point, Vec up, double edge) {
    return point.minus(strayAt(tube, up, point.dot(tube.axis), edge));
}

bool isUnderRamp(ref const Scene scene, Vec point) {
    uint index = 0;
    while (index < scene.count && !isUnderRampOf(scene, scene.tubes[index], point)) {
        index += 1;
    }
    return index < scene.count;
}

bool isUnderRampOf(ref const Scene scene, ref const Tube tube, Vec point) {
    double along = point.dot(tube.axis);
    if (!isWalking(tube.form) || tube.top != Top.far || !(along > 0)) {
        return false;
    } else {
        double reach = tube.radius + tube.bulge + 1;
        Vec straight = straightened(tube, point, scene.at.up, scene.edge);
        return straight.minus(tube.axis.scaled(along)).squared < reach * reach && floorHeight(tube, straight, scene.at.up, scene.edge) < 0;
    }
}

bool isInCorridor(ref const Tube tube, Vec point, Vec up, double edge) {
    Vec straight = straightened(tube, point, up, edge);
    double along = straight.dot(tube.axis);
    double height = floorHeight(tube, straight, up, edge);
    return straight.minus(tube.axis.scaled(along)).squared - height * height < CORRIDOR_HALF * CORRIDOR_HALF;
}

Space passageSpace(ref const Tube tube, ref const Bends bends, Vec point, Vec up, double edge) {
    double along = point.dot(tube.axis);
    double core = tube.reach - SKIN;
    if (!(point.squared - along * along < core * core)) {
        return Space.rock;
    } else {
        return bentSpace(tube, bends.at(tube, up, along, edge), point, edge);
    }
}

Space bentSpace(ref const Tube tube, Bent bent, Vec point, double edge) {
    double core = tube.reach - SKIN;
    Vec straight = point.minus(bent.stray);
    double along = straight.dot(tube.axis);
    Vec across = straight.minus(tube.axis.scaled(along));
    double height = -1;
    if (across.squared < core * core) {
        height = across.dot(bent.lifted);
    }
    if (height < 0) {
        return Space.rock;
    } else if (tube.form == Form.rift) {
        return riftSpace(tube, across.squared - height * height, height);
    } else {
        double share = along / edge;
        double radius = bent.radius;
        double side = across.squared - height * height;
        double tall = radius * TUBE_HEIGHT;
        if (!(side / (radius * radius) + height * height / (tall * tall) < 1)) {
            return Space.rock;
        } else if (tube.form == Form.ledged && isOnLedge(across.dot(tube.side), height, share)) {
            return Space.rock;
        } else {
            return Space.air;
        }
    }
}

Space riftSpace(ref const Tube tube, double side, double height) {
    double share = height / RIFT_TALL;
    if (!(share < 1)) {
        return Space.rock;
    } else {
        double width = tube.radius * (1 - share * share * share * share);
        if (side < width * width) {
            return Space.air;
        } else {
            return Space.rock;
        }
    }
}

bool isOnLedge(double lateral, double height, double share) {
    double ledge = LEDGE_RISE * sin(PI * share);
    return lateral > LEDGE_INSET && height < ledge && height >= ledge - LEDGE_THICKNESS;
}

Vec acrossOf(ref const Tube tube, Vec point) {
    return point.minus(tube.axis.scaled(point.dot(tube.axis)));
}

Space tubeSpace(ref const Scene scene, uint index, Vec point) {
    const(Tube)* tube = &scene.tubes[index];
    Vec up = scene.at.up;
    double edge = scene.edge;
    double along = point.dot(tube.axis);
    if (along < 0) {
        return Space.rock;
    } else if (isWalking(tube.form)) {
        return passageSpace(*tube, scene.bends[index], point, up, edge);
    } else if (along > edge) {
        return Space.rock;
    } else {
        double down = along;
        if (tube.top == Top.far) {
            down = edge - along;
        }
        return gullySpace(*tube, acrossOf(*tube, point), down);
    }
}

double turnOf(ref const Tube tube, Vec across) {
    double angle = atan2(across.dot(tube.turn), across.dot(tube.start));
    if (angle < 0) {
        angle += 2 * PI;
    }
    return angle / (2 * PI) * TURN_TREADS;
}

double gullySlope(double rim, double x, double y) {
    double half = TURN_TREADS / 2;
    if (y >= 0) {
        return (half + rim) * clamped((x + GULLY_LONG) / GULLY_RUN, 0.0, 1.0) - rim;
    } else {
        return half + half * clamped((GULLY_TURN - x) / GULLY_BACK_RUN, 0.0, 1.0);
    }
}

double gullyFloor(double rim, double x, double y) {
    return ceil(gullySlope(rim, x, y) - 0.5);
}

bool isOverGully(double x, double y) {
    return fabs(x) < GULLY_LONG && fabs(y) < GULLY_WIDE;
}

Space gullySpace(ref const Tube tube, Vec across, double down) {
    double x = across.dot(tube.start);
    double y = across.dot(tube.turn);
    if (!isOverGully(x, y)) {
        return Space.rock;
    } else {
        double floorDown = gullyFloor(tube.rim, x, y);
        if (!(down > floorDown - GULLY_HEADROOM)) {
            return Space.rock;
        } else if (down < floorDown) {
            return Space.air;
        } else if (down < floorDown + RAMP_THICKNESS) {
            return Space.ramp;
        } else {
            return Space.rock;
        }
    }
}

uint entranceTubeOf(ref const Scene scene) {
    uint index = 0;
    while (index < scene.count && isWalking(scene.tubes[index].form)) {
        index += 1;
    }
    return index;
}

Space laneAt(ref const Tube tube, double x, double y, double height, double surface) {
    if (!isOverGully(x, y)) {
        return Space.rock;
    } else {
        double floor = -gullyFloor(tube.rim, x, y);
        if (!(height > floor)) {
            if (height > floor - RAMP_THICKNESS && !(height > surface)) {
                return Space.ramp;
            } else {
                return Space.rock;
            }
        } else if (surface - floor < OPEN_DEEPEST || height < lowerOf(floor + GULLY_HEADROOM, surface - ROOF_KEEP)) {
            return Space.air;
        } else {
            return Space.rock;
        }
    }
}

Space bankAt(ref const Scene scene, ref const Tube tube, double x, double y, double height, double surface) {
    double lane = -gullyFloor(tube.rim, clamped(x, -GULLY_LONG, GULLY_LONG), GULLY_MIDDLE);
    if (!(surface - lane < OPEN_DEEPEST)) {
        return Space.rock;
    } else {
        double off = higherOf(0.0, fabs(y - GULLY_MIDDLE) - GULLY_MIDDLE) + higherOf(0.0, x - GULLY_LONG);
        double sway = rimAt(scene, (x + GULLY_LONG) * TURN_TREADS / (2 * GULLY_LONG)) - RIM_MEAN;
        double ground = lane + higherOf(0.0, CUT_WALL + sway) + off / CUT_SPREAD;
        if (height > ground && ground < surface - LOWERED) {
            return Space.air;
        } else {
            return Space.rock;
        }
    }
}

Space gullyAt(ref const Scene scene, ref const Tube tube, Vec point, double height, double surface) {
    Vec side = acrossOf(tube, point);
    double x = side.dot(tube.start);
    double y = side.dot(tube.turn);
    Space lane = laneAt(tube, x, y, height, surface);
    if (lane != Space.rock) {
        return lane;
    } else {
        return bankAt(scene, tube, x, y, height, surface);
    }
}

Space aditAt(ref const Scene scene, ref const Tube tube, Vec point, double height, double surface) {
    Vec side = acrossOf(tube, point);
    double along = point.dot(tube.axis);
    if (!(height > 0) && !(along < 0)) {
        Space shaft = gullySpace(tube, side, along);
        if (shaft == Space.rock) {
            return cutSpaceOf(scene.cut, scene.relief, point);
        } else if (shaft == Space.ramp && height > surface) {
            return Space.air;
        } else {
            return shaft;
        }
    } else {
        double hall = ADIT_HALL + higherOf(0.0, rimAt(scene, turnOf(tube, side)) - RIM_MEAN);
        double tall = lowerOf(ADIT_TALL, surface - ROOF_KEEP);
        if (height > 0 && tall > 0 && side.squared / (hall * hall) + height * height / (tall * tall) < 1) {
            return Space.air;
        } else {
            return cutSpaceOf(scene.cut, scene.relief, point);
        }
    }
}

Space mouthAt(ref const Scene scene, Vec point) {
    uint index = entranceTubeOf(scene);
    double height = point.dot(scene.at.up);
    double surface = surfaceAt(scene.relief, point);
    if (index == scene.count || !(height < surface + MOUTH_ROOM)) {
        return Space.rock;
    } else {
        const(Tube)* tube = &scene.tubes[index];
        final switch (scene.entrance) {
            case Entrance.gully:
                return gullyAt(scene, *tube, point, height, surface);
            case Entrance.adit:
                return aditAt(scene, *tube, point, height, surface);
            case Entrance.none:
                return Space.rock;
        }
    }
}

enum Pad : ubyte {
    none,
    under,
    over,
}

Pad footPadAt(ref const Scene scene, Vec point, double raw, double height) {
    if (!scene.landing.exists || !(height < 0)) {
        return Pad.none;
    } else {
        const(Tube)* tube = &scene.tubes[scene.landing.value];
        Vec side = acrossOf(*tube, point);
        double x = side.dot(tube.start);
        if (!(x < PAD_FROM) || !(fabs(side.dot(tube.turn)) < GULLY_WIDE)) {
            return Pad.none;
        } else if (raw < PAD_GRADE * lowerOf(0.0, x - PAD_UNTIL)) {
            return Pad.under;
        } else if (raw >= 0 && x > PAD_UNTIL) {
            return Pad.over;
        } else {
            return Pad.none;
        }
    }
}

Space spaceAt(ref const Scene scene, Vec point, uint near) {
    final switch (scene.place) {
        case Place.mouth:
            return mouthAt(scene, point);
        case Place.chamber:
            return chamberAt(scene, point, near);
    }
}

Space chamberAt(ref const Scene scene, Vec point, uint near) {
    double raw = point.dot(scene.at.up);
    double across = point.squared - raw * raw;
    double height = raw - scene.bowl * across;
    Space found = Space.rock;
    if (height >= 0 && across / (scene.dome * scene.dome) + height * height / (scene.domeHeight * scene.domeHeight) < 1) {
        found = Space.air;
    }
    Found ramped = Found.none;
    Pad pad = footPadAt(scene, point, raw, height);
    if (pad == Pad.over) {
        found = Space.air;
        ramped = Found.some;
    }
    Space inside = Space.rock;
    uint index = 0;
    while (index < scene.count && inside != Space.ramp) {
        const(Tube)* tube = &scene.tubes[index];
        inside = Space.rock;
        if (isAmong(near, index) && !(pad == Pad.under && isWalking(tube.form))) {
            inside = tubeSpace(scene, index, point);
        }
        if (inside == Space.air) {
            found = Space.air;
            if (!isWalking(tube.form) || tube.top == Top.far || isInCorridor(*tube, point, scene.at.up, scene.edge)) {
                ramped = Found.some;
            }
        }
        index += 1;
    }
    if (inside == Space.ramp) {
        return Space.ramp;
    } else if (found == Space.air && ramped == Found.none && isUnderRamp(scene, point)) {
        return Space.rock;
    } else {
        return found;
    }
}

bool isInside(ref const Formation formation, Vec point) {
    Vec offset = point.minus(formation.base);
    double along = offset.dot(formation.direction);
    if (along < 0 || along > formation.length) {
        return false;
    } else {
        double side = offset.squared - along * along;
        double width = formation.width;
        final switch (formation.shape) {
            case Shape.cone:
                width = formation.width * (1 - along / formation.length);
                break;
            case Shape.beam:
                double tip = (formation.length - along) / formation.width;
                if (tip < 1) {
                    width = formation.width * tip;
                }
                break;
        }
        return side < width * width;
    }
}

ulong cellKey(ref const Scene scene, Vec point) {
    Vec physical = physicalOf(scene.triad, point);
    return latticeHash(scene.seed ^ CELL_SALT, cast(long) floor(physical.x), cast(long) floor(physical.y), cast(long) floor(physical.z));
}

double patchAt(ref const Scene scene, Vec point) {
    return noiseAt(scene.seed ^ FLOOR_SALT, physicalOf(scene.triad, point), NOISE_SCALE);
}

double cellRoll(ref const Scene scene, Vec point) {
    return unitOf(cellKey(scene, point), CELL_SALT);
}

Choice floorChoice(ref const Scene scene, Vec point) {
    const(Rules)* rule = scene.rule;
    if (patchAt(scene, point) > rule.floorThreshold) {
        return choiceOf(rule.patched);
    } else {
        return choiceOf(rule.elsewhere);
    }
}

Choice ceilingChoice(ref const Scene scene, Vec point) {
    const(Rules)* rule = scene.rule;
    double odds = rule.ceilingOdds * (1 - rule.patchiness + rule.patchiness * patchAt(scene, point));
    double roll = cellRoll(scene, point);
    if (roll < odds) {
        return Choice.dress(rule.lit);
    } else if (roll < odds + rule.veinOdds) {
        return Choice.dress(rule.veined);
    } else {
        return Choice.keep();
    }
}

bool isInWell(ref const Scene scene, Vec point) {
    if (scene.well.found == Found.none) {
        return false;
    } else {
        Vec axis = axisOf(scene.well.up);
        double height = point.dot(axis);
        Vec side = point.minus(axis.scaled(height));
        return (height > 0 || scene.well.depth < scene.well.well.edges) && fabs(side.x) < PORT && fabs(side.y) < PORT && fabs(side.z) < PORT;
    }
}

bool isNear(ref const Tube tube, Vec point, double far) {
    double along = point.dot(tube.axis);
    return along > -SKIN && far - along * along < tube.reach * tube.reach;
}

bool isBeyond(ref const Scene scene, Vec point, uint near) {
    double far = point.squared;
    double raw = point.dot(scene.at.up);
    if (raw > scene.low && raw < scene.high && far - raw * raw < scene.wide) {
        return false;
    } else if (far < scene.beams * scene.beams) {
        return false;
    } else {
        uint index = 0;
        while (index < scene.count && !(isAmong(near, index) && isNear(scene.tubes[index], point, far))) {
            index += 1;
        }
        return index == scene.count;
    }
}

enum int BLOCK = 4;
enum double BLOCK_REACH = 2.6;
enum uint BLOCK_ROW = MOST_ROW / BLOCK;
enum uint EVERY_TUBE = (1 << WAY_COUNT) - 1;
enum uint CORE = 1 << WAY_COUNT;
enum int STEPS_BESIDE = BLOCK / 2 + 1;
enum double ACROSS_REACH = 3;
static assert(BLOCK_REACH * BLOCK_REACH > 3 * ((BLOCK - 1) / 2.0) * ((BLOCK - 1) / 2.0));
static assert(ACROSS_REACH * ACROSS_REACH > ((BLOCK + 1) / 2.0) * ((BLOCK + 1) / 2.0) + ((BLOCK - 1) / 2.0) * ((BLOCK - 1) / 2.0));

bool isAmong(uint near, uint tube) {
    return (near & (1u << tube)) != 0;
}

double offAxis(Vec point, double along) {
    return sqrt(higherOf(0.0, point.squared - along * along));
}

uint nearBlock(ref const Scene scene, Vec middle) {
    uint made = 0;
    double raw = middle.dot(scene.at.up);
    bool level = raw + BLOCK_REACH > scene.low && raw - BLOCK_REACH < scene.high && offAxis(middle, raw) - BLOCK_REACH < sqrt(scene.wide);
    if (level || middle.length - BLOCK_REACH < scene.beams) {
        made |= CORE;
    }
    foreach (index; 0 .. scene.count) {
        double along = middle.dot(scene.tubes[index].axis);
        if (along + BLOCK_REACH > -SKIN && offAxis(middle, along) - BLOCK_REACH < scene.tubes[index].reach && (!isWalking(scene.tubes[index].form) || isByPassage(scene.tubes[index], scene.bends[index], middle, along))) {
            made |= 1u << index;
        }
    }
    return made;
}

bool isByPassage(ref const Tube tube, ref const Bends bends, Vec middle, double along) {
    int step = higherOf(cast(int) floor(along) - STEPS_BESIDE, 0);
    int end = lowerOf(cast(int) floor(along) + STEPS_BESIDE, cast(int) ALONG_STEPS);
    Vec across = middle.minus(tube.axis.scaled(along));
    while (step < end && !isByBent(tube, bends.steps[step], across)) {
        step += 1;
    }
    return step < end;
}

bool isByBent(ref const Tube tube, ref const Bent bent, Vec across) {
    Vec straight = across.minus(bent.stray);
    double height = straight.dot(bent.lifted);
    double tall = bent.radius * TUBE_HEIGHT;
    if (tube.form == Form.rift) {
        tall = RIFT_TALL;
    }
    double wide = bent.radius + ACROSS_REACH;
    return height > -ACROSS_REACH && height < tall + ACROSS_REACH && straight.squared - height * height < wide * wide;
}

bool isUnderSurface(ref const Scene scene, Vec point) {
    final switch (scene.skin) {
        case Skin.broken:
            return true;
        case Skin.kept:
            return point.dot(scene.at.up) < scene.roof || isInEntrance(scene, point);
    }
}

bool isInEntrance(ref const Scene scene, Vec point) {
    uint index = 0;
    while (index < scene.count && !isInShaftUp(scene, index, point)) {
        index += 1;
    }
    return index < scene.count;
}

bool isInShaftUp(ref const Scene scene, uint index, Vec point) {
    const(Tube)* tube = &scene.tubes[index];
    return !isWalking(tube.form) && tube.leads == Leads.outside && tube.top == Top.far && tubeSpace(scene, index, point) != Space.rock;
}

Choice choiceAt(ref const Scene scene, ref SpaceGrid grid, Vec point) {
    uint near = grid.nearOf(cellOf(point));
    if (near == 0 || isBeyond(scene, point, near) || isInWell(scene, point) || !isUnderSurface(scene, point)) {
        return Choice.keep();
    } else {
        return carvedAt(scene, grid, point);
    }
}

struct Cell3 {
    int x;
    int y;
    int z;

    Vec center() const {
        return centerOf(x, y, z);
    }

    Cell3 offset(Cell3 by, int sign) const {
        return Cell3(x + sign * by.x, y + sign * by.y, z + sign * by.z);
    }
}

Cell3 cellOf(Vec point) {
    return Cell3(cast(int) floor(point.x), cast(int) floor(point.y), cast(int) floor(point.z));
}

Cell3 nearestStep(Vec up) {
    if (fabs(up.x) >= fabs(up.y) && fabs(up.x) >= fabs(up.z)) {
        return Cell3(signOf(up.x), 0, 0);
    } else if (fabs(up.y) >= fabs(up.z)) {
        return Cell3(0, signOf(up.y), 0);
    } else {
        return Cell3(0, 0, signOf(up.z));
    }
}

struct SpaceGrid {
    Slab slab;
    Cell3 up;
    ubyte[MOST_ROW * MOST_ROW * MOST_ROW] known;
    ubyte[MOST_ROW * MOST_ROW * MOST_ROW] caveAir;
    ubyte[BLOCK_ROW * BLOCK_ROW * BLOCK_ROW] near;

    static SpaceGrid of(ref const Scene scene, Slab slab) {
        SpaceGrid grid;
        grid.slab = slab;
        grid.up = nearestStep(scene.at.up);
        foreach (z; 0 .. BLOCK_ROW) {
            foreach (y; 0 .. BLOCK_ROW) {
                foreach (x; 0 .. BLOCK_ROW) {
                    Vec middle = Vec(slab.x.low + (x + 0.5) * BLOCK, slab.y.low + (y + 0.5) * BLOCK, slab.z.low + (z + 0.5) * BLOCK);
                    grid.near[(z * BLOCK_ROW + y) * BLOCK_ROW + x] = cast(ubyte) nearBlock(scene, middle);
                }
            }
        }
        return grid;
    }

    uint nearOf(Cell3 cell) const {
        return near[((cell.z - slab.z.low) / BLOCK * BLOCK_ROW + (cell.y - slab.y.low) / BLOCK) * BLOCK_ROW + (cell.x - slab.x.low) / BLOCK];
    }

    bool isBlankRow(int y, int z) const {
        uint row = ((z - slab.z.low) / BLOCK * BLOCK_ROW + (y - slab.y.low) / BLOCK) * BLOCK_ROW;
        uint block = 0;
        while (block < BLOCK_ROW && near[row + block] == 0) {
            block += 1;
        }
        return block == BLOCK_ROW;
    }

    bool isInside(Cell3 cell) const {
        return cell.x >= slab.x.low && cell.x <= slab.x.high && cell.y >= slab.y.low && cell.y <= slab.y.high && cell.z >= slab.z.low && cell.z <= slab.z.high;
    }

    size_t indexOf(Cell3 cell) const {
        return ((cell.z - slab.z.low) * MOST_ROW + (cell.y - slab.y.low)) * MOST_ROW + (cell.x - slab.x.low);
    }

    Space spaceOf(ref const Scene scene, Cell3 cell) {
        if (!isInside(cell)) {
            return spaceAt(scene, cell.center(), EVERY_TUBE);
        } else {
            size_t index = indexOf(cell);
            if (known[index] == 0) {
                known[index] = cast(ubyte)(spaceAt(scene, cell.center(), nearOf(cell)) + 1);
            }
            return cast(Space)(known[index] - 1);
        }
    }

    bool isCaveAir(ref const Scene scene, Cell3 cell) {
        if (!isInside(cell)) {
            return isUnderSurface(scene, cell.center()) && spaceOf(scene, cell) == Space.air;
        } else {
            size_t index = indexOf(cell);
            if (caveAir[index] == Openness.closed + 1 || caveAir[index] == Openness.open + 1) {
                return caveAir[index] == Openness.open + 1;
            } else {
                Openness judged = Openness.closed;
                if (isUnderSurface(scene, cell.center()) && spaceOf(scene, cell) == Space.air) {
                    judged = Openness.open;
                }
                caveAir[index] = cast(ubyte)(judged + 1);
                return judged == Openness.open;
            }
        }
    }
}

Choice carvedAt(ref const Scene scene, ref SpaceGrid grid, Vec point) {
    Cell3 cell = cellOf(point);
    Space here = grid.spaceOf(scene, cell);
    final switch (here) {
        case Space.ramp:
            return Choice.of(scene.caves.materials.rubble);
        case Space.air:
            uint formation = 0;
            while (formation < scene.formationCount && !isInside(scene.formations[formation], point)) {
                formation += 1;
            }
            if (formation < scene.formationCount) {
                return Choice.dress(scene.formations[formation].material);
            } else {
                return Choice.of(Material.none);
            }
        case Space.rock:
            uint beam = 0;
            while (beam < scene.formationCount && !(scene.formations[beam].shape == Shape.beam && isInside(scene.formations[beam], point))) {
                beam += 1;
            }
            if (beam < scene.formationCount) {
                return Choice.dress(scene.formations[beam].material);
            } else {
                return rockAt(scene, grid, cell, point);
            }
    }
}

Choice rockAt(ref const Scene scene, ref SpaceGrid grid, Cell3 cell, Vec point) {
    Cell3 above = cell.offset(grid.up, 1);
    final switch (scene.place) {
        case Place.chamber:
            if (grid.isCaveAir(scene, above)) {
                return floorChoice(scene, point);
            } else if (grid.isCaveAir(scene, cell.offset(grid.up, -1))) {
                return ceilingChoice(scene, point);
            } else {
                return Choice.keep();
            }
        case Place.mouth:
            double depth = surfaceAt(scene.relief, point) - point.dot(scene.at.up) - 0.5;
            if (grid.isCaveAir(scene, above)) {
                return floorDressed(scene.ground, depth, patchAt(scene, point), scene.caves.materials.rubble);
            } else if (grid.spaceOf(scene, above) == Space.rock && grid.isCaveAir(scene, above.offset(grid.up, 1))) {
                return underDressed(scene.ground, depth);
            } else {
                return Choice.keep();
            }
    }
}

