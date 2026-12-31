module plugins.arbor.arbor;

import core.stdc.math : atanh, ceil, cosh, floor, sinh, sqrt;
import common.material : Material;
import common.worldgen.api : Api, Declare;
import common.worldgen.greattree : GreatTree, rootsOf;
import common.worldgen.grounds : GroundKind, HorosphereForm, Risen, typedTile;
import common.worldgen.sighting : Sighting;
import common.worldgen.site : Limb, Section, Site, SitePart, Spot;
import common.worldgen.tags : KindTag, RoomTag, roomTag;
import common.worldgen.world : Entered;
import plugins.arbor.boughs : Course, Half, bridge, bridgeCourse, isBridged, isStaired, limb, limbCourse, stairs, twig, vine;
import plugins.arbor.crown : CROWN_EDGES, Crown, Knot, Life, RAINBOW_STOREY, TREADS_A_TURN, stairTurnAt;
import plugins.canopy.perches : fitted, floors, fruits, grown, keep, rails;
import plugins.canopy.plan : CANOPY_AREA, Canopy, FLOOR_OVER, Perch, Use, fittedUse, radiusAt, useAt;
import plugins.connector.flight : besideTrunk, footSpread, leap;
import plugins.connector.settings : ConnectorMaterials = Materials;
import plugins.grounds.tags : GREAT_TREE_AREA, TREE, TREETOP_AREA, WILD;
import plugins.skies.garden : GARDEN;
import plugins.tree.tree : Painter, Rooting, TREE_HEIGHTS, rollsApart;
import plugins.turtle.seat : Seat, cellOf, cellsApart, pointedAt;
import plugins.turtle.turtle : Drawing, FULL_TURN, HALF_TURN, QUARTER_TURN, Turtle, WAYS, WAY_COUNT, along, between, higherOf, lawn, lowerOf, roll, signedKleinOf, upright;

struct TreeDeck {
}

struct TreeStairs {
}

enum RoomTag DECK_AREA = roomTag!TreeDeck;
enum RoomTag STAIR_AREA = roomTag!TreeStairs;
enum double LEAST_DECK = 11.5;
enum double MOST_DECK = 13;
enum ulong DECK_SALT = 0x4445_434B;
enum double DECK_WAY_FROM = 8.8;
enum double WAY_FROM = 2.5;
enum double TREAD_IN = 3;
enum double TREAD_OUT = 8.5;
enum double TREAD_IN_TRUNK = 1.3;
enum double TREAD_HALF = 1.5;
enum double TREAD_THICK = 2;
enum double TREAD_ROOM = 4;
enum double ROUTE_RADIUS = 6.5;
enum double TRUNK_SINK = 10;
enum double TRUNK_PIECE = 3;
enum double ROOTS_OVER = 2;
enum int BURIED_TREADS = 6;
enum int ROUTE_TREADS = 96;
enum uint TREE_EDGES = 2;
enum uint TIP_CLUMPS = 7;
enum uint FORK_CLUMPS = 4;
enum double LEAST_CLUMP = 2.6;
enum double MOST_CLUMP = 4.2;
enum double CLUMP_AWAY = 7;
enum double CLUMP_LOW = 12;
enum double CLUMP_HIGH = 14;
enum double TIP_LOW = -1;
enum double TIP_HIGH = 12;
enum double FORK_ASIDE = 50;
enum double TIP_ASIDE = 120;
enum double OPEN_STEP = 15;
enum double DECK_HEADROOM = 6;
enum double BESIDE_PERCH = 3;
enum double BESIDE_LIMB = 14;
enum ulong CLUMP_SALT = 0x434C_554D;
enum ulong RAINBOW_SALT = 0x5241_494E;
enum double RAINBOW_ODDS = 0.35;
immutable Spot SPAWN = Spot(10, 10, 0);

struct Materials {
    Material step;
    Material lawn;
}

struct Arbor {
    Materials materials;
    GreatTree tree;
    const(Canopy)* canopy;
    ConnectorMaterials connector;
}

struct Planted {
    const(Arbor)* arbor;
    double rainbows = RAINBOW_ODDS;
}

enum Relation : ubyte {
    lower,
    upper,
    beside,
}

struct Link {
    Knot far;
    Relation relation;
}

struct Links {
    Link[WAY_COUNT] items;
    uint count;
    uint uppers;

    void add(Link link) {
        items[count] = link;
        count += 1;
        if (link.relation == Relation.upper) {
            uppers += 1;
        }
    }

    const(Link)[] slice() const return {
        return items[0 .. count];
    }
}

Links linksOf(ref const Crown crown, Turtle at, Life own) {
    Links links;
    ulong below = 0;
    if (!own.isTrunk) {
        below = crown.lowerOf(at, own.vertex).value.vertex;
    }
    foreach (way; WAYS) {
        Turtle out_ = along(at, way).forward(1);
        Turtle there = out_.rebased();
        Life life = crown.lifeOf(there);
        if (life.isAlive && !(life.isTrunk && own.isTrunk)) {
            Relation relation = Relation.beside;
            if (life.vertex == below) {
                relation = Relation.lower;
            } else if (!life.isTrunk && crown.lowerOf(there, life.vertex).value.vertex == own.vertex) {
                relation = Relation.upper;
            }
            links.add(Link(crown.knotAt(there, out_.openPen(), life), relation));
        }
    }
    return links;
}

double floorRadius(Life life) {
    if (life.isTrunk) {
        return between(life.vertex, DECK_SALT, LEAST_DECK, MOST_DECK);
    } else {
        return radiusAt(life.vertex);
    }
}

double wayFrom(Life life) {
    if (life.isTrunk) {
        return DECK_WAY_FROM;
    } else {
        return WAY_FROM;
    }
}

struct Joined {
    Course course;
    Half half;
    double from = 0;
    double to = 0;
    double thick = 0;
    double thin = 0;
}

struct Opening {
    double turn = 0;
    double room = 0;
}

struct Joinings {
    Joined[WAY_COUNT] limbs;
    uint limbCount;
    Joined[WAY_COUNT] bridges;
    uint bridgeCount;
    double[2 * WAY_COUNT + 1] turns = 0;
    uint turnCount;

    void turnedTo(double turn) {
        turns[turnCount] = turn;
        turnCount += 1;
    }

    Opening opening() const {
        Opening best = Opening(0, -1);
        double turn = 0;
        while (turn < FULL_TURN) {
            double nearest = FULL_TURN;
            foreach (other; turns[0 .. turnCount]) {
                nearest = lowerOf(nearest, rollsApart(turn, other));
            }
            if (nearest > best.room) {
                best = Opening(turn, nearest);
            }
            turn += OPEN_STEP;
        }
        return best;
    }
}

Seat seatOf(ref const Crown crown, ref const Knot own, ref const Links links) {
    if (own.life.isTrunk) {
        return Seat.upright(own.joint);
    } else {
        uint index = 0;
        while (links.items[index].relation != Relation.lower) {
            index += 1;
        }
        return Seat.facing(limbCourse(own, links.items[index].far, crown.cell).line.pen);
    }
}

Joinings joinedAt(ref const Crown crown, ref const Knot own, ref const Links links, Seat seat) {
    Joinings joinings;
    if (own.life.isTrunk) {
        joinings.turnedTo(stairTurnAt(crown.storeyOf(own.joint)));
    }
    foreach (ref link; links.slice()) {
        final switch (link.relation) {
            case Relation.lower:
                joinings.limbs[joinings.limbCount] = limbBetween(link.far, own, Half.far, crown.cell);
                joinings.limbCount += 1;
                joinings.turnedTo(seat.turnTo(link.far.joint));
                break;
            case Relation.upper:
                Joined limb = limbBetween(own, link.far, Half.near, crown.cell);
                joinings.limbs[joinings.limbCount] = limb;
                joinings.limbCount += 1;
                joinings.turnedTo(seat.turnTo(link.far.joint));
                if (!isStaired(limb.course, limb.from, limb.to)) {
                    joinings.turnedTo(seat.turnTo(link.far.joint) + HALF_TURN);
                }
                break;
            case Relation.beside:
                Joined over = bridgeBetween(own, link.far, crown.cell);
                if (isBridged(own, link.far, over.course, over.from, over.to)) {
                    joinings.bridges[joinings.bridgeCount] = over;
                    joinings.bridgeCount += 1;
                    joinings.turnedTo(seat.turnTo(link.far.joint));
                }
                break;
        }
    }
    return joinings;
}

Joined limbBetween(ref const Knot lower, ref const Knot upper, Half half, double cell) {
    return Joined(limbCourse(lower, upper, cell), half, wayFrom(lower.life), wayFrom(upper.life), lower.life.girth, upper.life.girth);
}

struct Fork {
    Knot knot;
    Links links;
    Seat seat;
    Joinings joinings;

    static Fork at(ref const Crown crown, Turtle vertex, Life own) {
        Fork made;
        made.knot = crown.knotAt(vertex, vertex.openPen(), own);
        made.links = linksOf(crown, vertex, own);
        made.seat = seatOf(crown, made.knot, made.links);
        made.joinings = joinedAt(crown, made.knot, made.links, made.seat);
        return made;
    }

    Perch perch(double cell) const return {
        Life own = knot.life;
        Opening opening = joinings.opening();
        return Perch(seat, fittedUse(perchUse(own), opening.room), floorRadius(own), opening.turn, cell, own.vertex,joinings.turns[0 .. joinings.turnCount]);
    }
}

Joined bridgeBetween(ref const Knot own, ref const Knot far, double cell) {
    if (own.life.vertex < far.life.vertex) {
        return Joined(bridgeCourse(own, far, cell), Half.near, floorRadius(own.life) - 1, floorRadius(far.life) - 1);
    } else {
        return Joined(bridgeCourse(far, own, cell), Half.far, floorRadius(far.life) - 1, floorRadius(own.life) - 1);
    }
}

void clumps(ref const Perch perch, uint uppers, ref const Canopy canopy) {
    Seat seat = perch.seat;
    ulong hash = perch.hash;
    uint count = FORK_CLUMPS;
    double low = CLUMP_LOW;
    double high = CLUMP_HIGH;
    double aside = FORK_ASIDE;
    if (uppers == 0 && perch.use == Use.fork) {
        count = TIP_CLUMPS;
        low = TIP_LOW;
        high = TIP_HIGH;
        aside = TIP_ASIDE;
    }
    foreach (index; 0 .. count) {
        double turn = perch.open + between(hash, CLUMP_SALT + 4 * index, -aside, aside);
        double away = between(hash, CLUMP_SALT + 4 * index + 1, 0, CLUMP_AWAY);
        double over = between(hash, CLUMP_SALT + 4 * index + 2, low, high);
        double radius = between(hash, CLUMP_SALT + 4 * index + 3, LEAST_CLUMP, MOST_CLUMP);
        seat.spot(turn, away, over).leaves(canopy.materials.leaves, radius);
    }
}

void trunk(ref const Crown crown, Drawing axis, ref const Arbor arbor) {
    double half = crown.edge / 2.0;
    double base = axis.height();
    double from = higherOf(-half, crown.ground - TRUNK_SINK - base);
    if (from < half) {
        uint pieces = cast(uint) ceil((half - from) / TRUNK_PIECE);
        double step = (half - from) / pieces;
        foreach (piece; 0 .. pieces) {
            double begins = from + piece * step;
            double over = base + begins - crown.ground;
            axis.forward(begins).disc(arbor.tree.wood, step, arbor.tree.girthAt(over), arbor.tree.girthAt(over + step), Limb.built);
        }
        double rooted = crown.ground + ROOTS_OVER - base;
        if (rooted >= -half && rooted < half) {
            rootsOf(Painter(axis.forward(rooted), Rooting.inBuilt), arbor.tree, arbor.tree.girth);
        }
    }
}

double treadTurn(int storey, double overDeck) {
    return stairTurnAt(storey) + overDeck * FULL_TURN / TREADS_A_TURN;
}

void stair(ref const Crown crown, Seat seat, int storey, Material step) {
    int half = crown.edge / 2;
    foreach (tread; -half .. half) {
        int over = storey * crown.edge + tread - crown.ground;
        if (over >= -BURIED_TREADS) {
            Drawing top = seat.spot(treadTurn(storey, tread - FLOOR_OVER), (TREAD_IN + TREAD_OUT) / 2, tread);
            double reach = (TREAD_OUT - TREAD_IN) / 2;
            if (over >= 0 && tread + TREAD_ROOM <= half) {
                top.limbBoxed(Material.none, TREAD_ROOM, Section(-TREAD_HALF, TREAD_HALF, -reach, reach - TREAD_IN_TRUNK));
            }
            top.forward(-TREAD_THICK).limbBoxed(step, TREAD_THICK, Section(-TREAD_HALF, TREAD_HALF, -reach, reach));
        }
    }
}

bool hasUseForDeck(ref const Crown crown, Turtle at, Life own, int storey) {
    return storey == RAINBOW_STOREY || storey == firstDeck(crown) || linksOf(crown, at, own).count > 0;
}

bool isDecked(ref const Crown crown, int storey) {
    return storey * crown.edge - crown.ground >= crown.edge / 2;
}

void tile(const(Api)* api, Site site, ref const Risen risen, ref const(Arbor*) data) {
    const(Arbor)* arbor = data;
    Crown crown = Crown.over(api, risen);
    Turtle at = Turtle(api, site);
    Life own = crown.lifeOf(at);
    if (own.isAlive) {
        int storey = crown.storeyOf(at.openPen());
        if (own.isTrunk) {
            at = crown.trunkAt(storey);
        }
        if (!own.isTrunk || (isDecked(crown, storey) && hasUseForDeck(crown, at, own, storey))) {
            grow(crown, at, own, storey, *arbor);
        } else {
            Drawing axis = at.openPen();
            trunk(crown, axis, *arbor);
            stair(crown, Seat.upright(axis), storey, arbor.materials.step);
        }
    }
}

void grow(ref const Crown crown, Turtle at, Life own, int storey, ref const Arbor arbor) {
    const(Canopy)* canopy = arbor.canopy;
    Fork fork = Fork.at(crown, at, own);
    Perch perch = fork.perch(crown.cell);
    const(Joined)[] limbs = fork.joinings.limbs[0 .. fork.joinings.limbCount];
    floors(perch, canopy.materials);
    foreach (ref joined; limbs) {
        limb(joined.course, joined.thick, joined.thin, joined.half, crown.cell, canopy.materials);
    }
    if (own.isTrunk) {
        trunk(crown, fork.knot.joint, arbor);
        stair(crown, fork.seat, storey, arbor.materials.step);
    } else {
        clumps(perch, fork.links.uppers, *canopy);
        grown(perch, canopy.materials);
        foreach (index, ref joined; limbs) {
            twig(joined.course, own.vertex + index, joined.half, crown.cell, canopy.materials);
        }
    }
    foreach (ref joined; limbs) {
        if (isStaired(joined.course, joined.from, joined.to)) {
            stairs(joined.course, joined.from, joined.to, joined.half, canopy.materials);
        } else {
            vine(joined.course, joined.thick, joined.half, crown.cell, canopy.materials);
        }
    }
    foreach (ref joined; fork.joinings.bridges[0 .. fork.joinings.bridgeCount]) {
        bridge(joined.course, joined.from, joined.to, joined.half, canopy.materials);
    }
    if (own.isTrunk) {
        rails(perch, canopy.materials);
        fruits(perch, canopy.materials);
        keep(perch, 0, canopy.materials.bench);
        keep(perch, 1, canopy.materials.chest);
    } else {
        fitted(perch, canopy.materials);
    }
}

Use perchUse(Life life) {
    if (life.isTrunk) {
        return Use.fork;
    } else {
        return useAt(life.vertex);
    }
}

double edgeOf(Turtle site) {
    return 2 * atanh(site.gridKlein(site.edgeCells() / 2.0));
}

double[4] pointAt(Turtle site, Spot spot, double edge) {
    int cells = site.edgeCells();
    double level = floor(spot.z / cells);
    double local = spot.z - level * cells;
    double rise = site.gridKlein(local);
    if (local > cells / 2.0) {
        rise = -site.gridKlein(cells - local);
        level += 1;
    }
    double x = signedKleinOf(site, spot.x);
    double y = signedKleinOf(site, spot.y);
    double scale = 1 / sqrt(1 - x * x - y * y - rise * rise);
    double shift = level * edge;
    double[4] at = [x * scale, y * scale, rise * scale * cosh(shift) + scale * sinh(shift), rise * scale * sinh(shift) + scale * cosh(shift)];
    return at;
}

RoomTag trunkRoom(ref const Crown crown, Drawing body) {
    double aside = body.fromFoot();
    double height = body.height();
    int storey = crown.storeyOf(body);
    double overDeck = height - storey * crown.edge - FLOOR_OVER;
    if (height < crown.ground || aside < TREAD_IN) {
        return RoomTag.init;
    } else if (isDecked(crown, storey) && aside < MOST_DECK && overDeck > -BESIDE_PERCH && overDeck < DECK_HEADROOM) {
        return DECK_AREA;
    } else if (aside < TREAD_OUT) {
        return STAIR_AREA;
    } else {
        return RoomTag.init;
    }
}

RoomTag treeRoom(const(Api)* api, Site site, const(Risen)* risen, Spot at, const(void)* state, void* memo) {
    Crown crown = Crown.over(api, *risen);
    Turtle vertex = Turtle(api, site);
    Life life = crown.lifeOf(vertex);
    double[4] point = pointAt(vertex, at, edgeOf(vertex));
    Drawing body = pointedAt(vertex.openPen(), point, crown.cell);
    if (!life.isAlive) {
        return RoomTag.init;
    } else if (life.isTrunk) {
        return trunkRoom(crown, body);
    } else {
        double away = cellsApart(crown.knotAt(vertex, vertex.openPen(), life).joint, body, crown.cell);
        if (away < radiusAt(life.vertex) + BESIDE_PERCH) {
            if (useAt(life.vertex) == Use.fork) {
                return TREETOP_AREA;
            } else {
                return CANOPY_AREA;
            }
        } else if (away < BESIDE_LIMB) {
            return GREAT_TREE_AREA;
        } else {
            return RoomTag.init;
        }
    }
}

enum float ARRIVAL_OVER = 5;
enum float ARRIVAL_OUT = 6;
enum float ARRIVAL_TOWARD = 14;

int firstDeck(ref const Crown crown) {
    int storey = 0;
    while (!isDecked(crown, storey)) {
        storey += 1;
    }
    return storey;
}

Sighting probeDeck(Turtle vertex) {
    Crown crown = Crown(vertex.api, vertex.site, cast(int) ceil(vertex.probeRelief()), cellOf(vertex), vertex.edgeCells());
    Turtle trunk = upright(vertex).forward(firstDeck(crown)).rebased();
    float stand = cast(float) FLOOR_OVER + ARRIVAL_OVER;
    return Sighting(trunk.site, Spot(ARRIVAL_OUT, 0.5f, stand), Spot(ARRIVAL_TOWARD, 0.5f, stand));
}

void declareTree(const(Declare)* declare, double odds, Planted planted) {
    GroundKind kind = {tag: TREE, form: HorosphereForm.upright, odds: odds, crownEdges: CROWN_EDGES};
    declare.horosphere(declare, &kind);
    declare.crown(declare, TREE, &typedTile!(tile, const(Arbor*)), &planted.arbor, planted.arbor.sizeof);
    declare.heights(declare, TREE, TREE_HEIGHTS);
    declare.foot(declare, TREE, &typedTile!(foot, Planted), &planted, Planted.sizeof, footSpread());
}

bool hasRainbow(ulong tree, ref const Planted planted) {
    return roll(tree, RAINBOW_SALT) < planted.rainbows;
}

void foot(const(Api)* api, Site site, ref const Risen risen, ref const Planted planted) {
    Turtle tower = Turtle(api, site).pitchUp();
    if (hasRainbow(Turtle(api, risen.foot).probeHash(SitePart.vertex), planted) && isRainbowGround(risen.lower)) {
        double cell = cellOf(tower);
        double height = (RAINBOW_STOREY * tower.edgeCells() + FLOOR_OVER) * cell;
        leap(tower, risen.edges, besideTrunk(height, TREAD_OUT * cell), planted.arbor.connector);
    }
}

bool isRainbowGround(KindTag ground) {
    return ground == WILD || ground == GARDEN;
}

void route(Turtle tower) {
    Seat seat = Seat.upright(tower.openPen());
    Seat.upright(seat.spot(treadTurn(0, -FLOOR_OVER), MOST_DECK, 0)).level.turn(QUARTER_TURN, 0).stop();
    foreach (tread; 0 .. ROUTE_TREADS) {
        Seat.upright(seat.spot(treadTurn(0, tread - FLOOR_OVER), ROUTE_RADIUS, tread)).level.turn(QUARTER_TURN, 0).stop();
    }
}

void world(const(Declare)* declare, Site at, const(Entered)* entered) {
    const(Arbor)* arbor = cast(const(Arbor)*) entered.state;
    GroundKind land = {tag: WILD, form: HorosphereForm.solid, tile: &typedTile!(lawn, Material), data: &arbor.materials.lawn, size: Material.sizeof};
    declare.horosphere(declare, &land);
    declare.rooted(declare, WILD);
    declareTree(declare, 0, Planted(arbor, 1));
    declare.openHorosphere(declare, at, TREE, TREE_EDGES);
    Turtle tower = Turtle(&declare.api, declare.columnSite(declare, at));
    route(tower);
    tower.entrance(SPAWN.x, SPAWN.y, SPAWN.z);
}
