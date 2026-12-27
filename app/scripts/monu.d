module app.scripts.monu;

import core.stdc.math : ceil, cos, coshf, fabsf, floorf, sin;
import app.script : Script, materialNamed;
import app.scripts.claims : Measure, Topic, claim, link;
import app.scripts.moon : MOON_OVER, MoonWalker, ontoMoon, walkMoon;
import app.scripts.tests : SHIP_HEAVY, SHIP_LIGHT, heldAt, turnAt;
import app.scripts.views : aimAt;
import walk = app.scripts.walk;
import base.maybe : Maybe;
import base.numbers : PI, higherOf, lowerOf;
import base.units : Length;
import base.vector3 : Vec3, cross, plus, scaled;
import client.growing : growthProblem;
import client.hosting : probeRelief;
import client.sights : ensureSpot, firstCorner, nearestBlock;
import client.structures : StructureProblem;
import common.character.controller : MovementMode, perpendicularTo;
import common.graph : Graph;
import common.look : Air;
import common.position : Position;
import common.worldgen.climatehere : ensurePlaneHeight;
import common.worldgen.gravity : ensureGravityAt, lookOfGround;
import common.worldgen.horospheres : ROOT;
import common.worldgen.palette : Palette, dressNamed;
import common.worldgen.structure : SiteFrame, ensureSiteHash, forwarded, siteOf, turnSite;
import contract.material : Material;
import contract.site : SitePart, Spot, Turn;
import plugins.game.air : airAt;
import plugins.game.around : BlockSpot, spotAt;
import plugins.game.bindings : Rules;
import plugins.game.signallang : Signal;
import plugins.game.signals : signalAt;
import plugins.ship.ravines : RAVINE_EDGES, RAVINE_ODDS, RAVINE_SALT;
import plugins.ship.settlements : MAST_ODDS, MAST_SALT;
import plugins.turtle.turtle : roll;

enum size_t BAND_CORNERS = 6000;
enum float BAND_REACH_CELLS = 26;
enum float BAND_LIFT_CELLS = 3;

struct Band {
    string name;
    float low;
    float high;
    string[2] has;
}

immutable Band[6] BANDS = [
    Band("the peroxide sea", -60, -6, ["ship:peroxide", ""]),
    Band("the short houses on the valley floor", 0, 1, ["base:steel", "base:concrete"]),
    Band("the city", 12, 40, ["base:steel", "base:concrete"]),
    Band("the run-down houses", 49, 55, ["base:steel", "base:concrete"]),
    Band("the near-space slum", 61, 78, ["base:light-panel", ""]),
    Band("the barren plateau", 98, 130, ["base:regolith", ""]),
];

struct BandPlace {
    MoonWalker walker;
    SiteFrame up;
    float relief = 0;
    bool found;
}

BandPlace bandPlace(ref Script world, float low, float high) {
    BandPlace made;
    made.walker = ontoMoon(world, SHIP_HEAVY);
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        ulong foot = graph.view.ensureSiteHash(graph.horospheres.horosphere(made.walker.moon).foot, SitePart.vertex);
        bool isWithinBand(SiteFrame corner) {
            float relief = cast(float) graph.view.probeRelief(siteOf(corner), made.walker.moon);
            return !(relief < low) && relief < high && graph.view.ensureSiteHash(corner, SitePart.vertex) != foot;
        }
        Maybe!SiteFrame corner = firstCorner!isWithinBand(*graph, graph.horospheres.horosphere(made.walker.moon).foot, BAND_CORNERS);
        if (corner.exists) {
            made.up = graph.view.turnSite(corner.value, Turn.pitchUp);
            made.relief = cast(float) graph.view.probeRelief(siteOf(corner.value), made.walker.moon);
            made.found = true;
        }
    }
    return made;
}

void bands(ref Script world) {
    float thinnest = float.infinity;
    foreach (ref band; BANDS) {
        BandPlace place = bandPlace(world, band.low, band.high);
        world.check(place.found, "no vertex of a Monu lies in the band of %s", band.name.ptr);
        if (!world.isFailed) {
            Position at = world.game.world.graph.ensureSpot(place.up, Spot(0.5f, 0.5f, place.relief + BAND_LIFT_CELLS));
            Length reach = Length(BAND_REACH_CELLS * world.game.blockLength().value);
            world.game.generateWithin(at, reach);
            uint wanted = 0;
            uint held = 0;
            foreach (name; band.has) {
                if (name.length > 0) {
                    wanted += 1;
                    if (nearestBlock(world.game.world.graph, at, world.game.materialNamed(name), reach).exists) {
                        held += 1;
                    }
                }
            }
            float pressure = airAt(world.game, at).pressure;
            world.claim(Topic.structures, "A Monu is settled by height: a peroxide sea lies over its lowest land, short houses stand on its valley floor, a city climbs the cliffs, run-down houses stand over that, a slum over those, and on top lies a barren plateau, each in thinner air than the one under it.", held == wanted && !(pressure > thinnest), Measure.of("looked for", band.name), Measure.of("cells over the plane", place.relief), Measure.of("things it should have", wanted), Measure.of("found", held), Measure.of("pressure of the air", pressure));
            thinnest = pressure;
        }
    }
}

enum uint COLUMNS = 160;
enum float COLUMN_TOP_CELLS = 116;
enum float COLUMN_CLEAR_CELLS = 5;
enum float COLUMN_STEP_CELLS = 2;
enum float COLUMN_WIDE_CELLS = 3;
immutable string[10] MONU_LAND = ["base:basalt", "base:andesite", "base:slate", "base:gravel", "base:ferric-sand", "ship:mesa-sand", "base:regolith", "ship:meteoric-iron", "base:granite", "base:gabbro"];

void noneAdrift(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    uint looked = 0;
    uint columns = 0;
    uint adrift = 0;
    float highest = 0;
    Maybe!Material stray;
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        bool isEnough(SiteFrame corner) {
            float relief = cast(float) graph.view.probeRelief(siteOf(corner), walker.moon);
            SiteFrame up = graph.view.turnSite(corner, Turn.pitchUp);
            float height = relief + COLUMN_CLEAR_CELLS;
            while (height < COLUMN_TOP_CELLS) {
                Position at = (*graph).ensureSpot(up, Spot(0.5f, 0.5f, height));
                world.game.generateWithin(at, Length(COLUMN_WIDE_CELLS * world.game.blockLength().value));
                looked += 1;
                Maybe!Material held = walk.generatedAt(world, at);
                if (walk.isOneOf(world, held, MONU_LAND[])) {
                    adrift += 1;
                    highest = height - relief;
                    stray = held;
                }
                height += COLUMN_STEP_CELLS;
            }
            columns += 1;
            return columns == COLUMNS;
        }
        firstCorner!isEnough(*graph, graph.horospheres.horosphere(walker.moon).foot, COLUMNS);
    }
    world.claim(Topic.structures, "Nothing of a Monu's land floats: over the ground at every place looked at, up past its highest plateau, there is none of the stuff its land is made of.", columns == COLUMNS && adrift == 0, Measure.of("columns", columns), Measure.of("cells looked at over their ground", looked), Measure.of("of land", adrift), Measure.of("the highest, in cells over its ground", highest), Measure.of("made of", walk.nameOf(world, stray)));
}

void skyHeights(ref Script world) {
    MoonWalker light = ontoMoon(world, SHIP_LIGHT);
    Air ochre = skyOver(world, light);
    float ochreScale = scaleOver(world, light);
    MoonWalker heavy = ontoMoon(world, SHIP_HEAVY);
    float monuScale = scaleOver(world, heavy);
    Air plain = lookOfGround(world.game.world.graph, ROOT).air;
    float plainScale = plain.scaleUnder(world.game.world.graph.horospheres.weightOf(ROOT));
    float[3] reaches = plain.reachesOver(plainScale);
    world.claim(Topic.air, "How high a sky reaches follows from its air's pressure over its ground's gravity: an Ochre is buried in its own, a Monu's is a wisp, and the starting ground's lies between them.", ochre.isGlowing() && ochreScale > 5 * plainScale && plainScale > 5 * monuScale, Measure.of("over an Ochre", ochreScale), Measure.of("over the starting ground", plainScale), Measure.of("over a Monu", monuScale));
    world.claim(Topic.air, "Going up through the starting ground's sky its blue ends first, then its green and its red last, so a sunset lies between the blue and the stars.", reaches[2] < reaches[1] && reaches[1] < reaches[0], Measure.of("the red falls by e in", reaches[0]), Measure.of("the green", reaches[1]), Measure.of("the blue", reaches[2]));
}

Air skyOver(ref Script world, ref const MoonWalker walker) {
    return lookOfGround(world.game.world.graph, walker.moon).air;
}

float scaleOver(ref Script world, ref const MoonWalker walker) {
    return skyOver(world, walker).scaleUnder(world.game.world.graph.horospheres.weightOf(walker.moon));
}

enum uint CLIMBED_LEVELS = 8;
enum uint CLIMB_HEADINGS = 6;
enum uint CLIMB_STRIDES = 60;
enum float MOST_STRETCH = 12;
enum size_t CLIMB_CORNERS = 6000;
enum float STEP_CELLS = 1;
enum float LEVEL_SHARE = 0.2f;

struct Climbed {
    bool[CLIMBED_LEVELS] levels;

    uint count() const {
        uint found = 0;
        foreach (each; levels) {
            if (each) {
                found += 1;
            }
        }
        return found;
    }

    bool isWantedAt(float height) const {
        int level = cast(int) floorf(height);
        bool wanted = false;
        foreach (near; level - 1 .. level + 1) {
            wanted = wanted || (near >= 0 && near < cast(int) CLIMBED_LEVELS && !levels[near]);
        }
        return wanted;
    }
}

void followSlope(ref Script world, MoonWalker walker, uint strides, float terrace, float block, ref Climbed climbed) {
    float lowest = 0;
    float highest = 0;
    float before = 0;
    foreach (step; 0 .. strides) {
        float ground = world.game.world.graph.view.ensurePlaneHeight(walker.moon, walker.at) - MOON_OVER;
        if (step == 0 || fabsf(ground - before) > STEP_CELLS * block) {
            lowest = ground;
            highest = ground;
        }
        lowest = lowerOf(lowest, ground);
        highest = higherOf(highest, ground);
        before = ground;
        foreach (level, ref each; climbed.levels) {
            if (lowest < (level + LEVEL_SHARE) * terrace && highest > (level + 1 - LEVEL_SHARE) * terrace) {
                each = true;
            }
        }
        walkMoon(world, walker, block, 1);
    }
}

void climbable(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    Climbed climbed;
    uint corners = 0;
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        const(Palette)* palette = &world.game.loaded.palette;
        float terrace = palette.dresses.ptr[(*palette).dressNamed("ship:monu-ground").value].terrace;
        float block = world.game.blockLength().value;
        bool isAllClimbed(SiteFrame corner) {
            float relief = cast(float) graph.view.probeRelief(siteOf(corner), walker.moon);
            if (climbed.isWantedAt(relief * block / terrace + 0.5f)) {
                MoonWalker from = walker;
                from.at = (*graph).ensureSpot(graph.view.turnSite(corner, Turn.pitchUp), Spot(0.5f, 0.5f, relief + 1));
                Vec3!float up = (*graph).ensureGravityAt(from.at).up;
                Vec3!float ahead = perpendicularTo(up);
                Vec3!float side = cross(ahead, up);
                uint strides = cast(uint)(CLIMB_STRIDES * lowerOf(coshf(relief * block), MOST_STRETCH));
                foreach (turn; 0 .. CLIMB_HEADINGS) {
                    double angle = 2 * PI * turn / CLIMB_HEADINGS;
                    from.heading = ahead.scaled(cast(float) cos(angle)).plus(side.scaled(cast(float) sin(angle)));
                    followSlope(world, from, strides, terrace, block, climbed);
                }
                corners += 1;
            }
            return climbed.count() == CLIMBED_LEVELS;
        }
        firstCorner!isAllClimbed(*graph, graph.horospheres.horosphere(walker.moon).foot, CLIMB_CORNERS);
    }
    world.claim(Topic.structures, "A Monu can be climbed on foot from its sea to its highest plateau: from each of its levels to the next there is a slope that never rises more than a block in a stride.", climbed.count() == CLIMBED_LEVELS, Measure.of("levels", CLIMBED_LEVELS), Measure.of("with a slope to the next", climbed.count()), Measure.of("places searched from", corners));
}

enum size_t MAST_CORNERS = 60000;
enum float BARREN_CELLS = 97;
enum float MAST_UNITS_OVER = 5;
enum double MAST_SECONDS = 5.5;
enum uint LEAST_COUNTED = 4;
enum uint MOST_COUNTED = 6;
enum Signal MAST_COUNT = Signal('n' - 'a' + 1);

struct MastPlace {
    SiteFrame up;
    float foot = 0;
    bool found;
}

bool isRavineAlong(ref Graph graph, SiteFrame corner) {
    SiteFrame under = graph.view.turnSite(forwarded(graph.view.turnSite(corner, Turn.pitchDown), RAVINE_EDGES), Turn.pitchUp);
    return roll(graph.view.ensureSiteHash(under, SitePart.line), RAVINE_SALT) < RAVINE_ODDS;
}

MastPlace mastPlace(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    MastPlace made;
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        bool hasMast(SiteFrame corner) {
            return roll(graph.view.ensureSiteHash(corner, SitePart.vertex), MAST_SALT) < MAST_ODDS && !(graph.view.probeRelief(siteOf(corner), walker.moon) < BARREN_CELLS) && !isRavineAlong(*graph, corner) && !isRavineAlong(*graph, graph.view.turnSite(corner, Turn.right));
        }
        Maybe!SiteFrame corner = firstCorner!hasMast(*graph, graph.horospheres.horosphere(walker.moon).foot, MAST_CORNERS);
        if (corner.exists) {
            made.up = graph.view.turnSite(corner.value, Turn.pitchUp);
            made.foot =cast(float) ceil(graph.view.probeRelief(siteOf(corner.value), walker.moon));
            made.found = true;
        }
    }
    world.check(made.found, "no mast stands on the high plateaus of a Monu");
    return made;
}

Maybe!Position mastPiece(ref Script world, ref const MastPlace mast, string material) {
    Position at = world.game.world.graph.ensureSpot(mast.up, Spot(0, 0, mast.foot + MAST_UNITS_OVER));
    Length reach = Length(BAND_REACH_CELLS * world.game.blockLength().value);
    world.game.generateWithin(at, reach);
    return nearestBlock(world.game.world.graph, at, world.game.materialNamed(material), reach);
}

void mastCounts(ref Script world) {
    MastPlace mast = mastPlace(world);
    if (!world.isFailed) {
        Maybe!Position lever = mastPiece(world, mast, "game:lever");
        Maybe!Position counter = mastPiece(world, mast, "ship:mast-counter");
        Maybe!Position units = mastPiece(world, mast, "ship:mast-units");
        StructureProblem problem = growthProblem(world.game.world.graph);
        world.check(!problem.isPresent, "%s", problem.text.ptr);
        world.check(mastPiece(world, mast, "base:regolith").exists, "no land lies under the mast at %.2f", cast(double) mast.foot);
        world.check(lever.exists && counter.exists && units.exists, "a mast lacks its lever %d, its counter %d or its display %d", cast(int) lever.exists, cast(int) counter.exists, cast(int) units.exists);
        if (!world.isFailed) {
            BlockSpot switched = spotAt(world.game, lever.value).value;
            BlockSpot shown = spotAt(world.game, units.value).value;
            Material dark = heldAt(world, shown);
            turnAt(world, switched);
            world.wait(MAST_SECONDS);
            int counted = signalAt(world.game, shown, MAST_COUNT);
            Material lit = heldAt(world, shown);
            turnAt(world, switched);
            world.wait(1);
            int after = signalAt(world.game, shown, MAST_COUNT);
            world.link(Topic.structures, Topic.signals, "Now and then a mast stands on a Monu's highest plateau, too narrow to stand in, and its circuit works: its lever sets it counting seconds on its displays, and turning it off clears the count.", counted >= LEAST_COUNTED && counted <= MOST_COUNTED && lit != dark && after == 0, Measure.of("counted in five and a half seconds", counted), Measure.of("its display changed", lit != dark), Measure.of("count once turned off", after));
        }
    }
}

enum double BAND_LOAD_SECONDS = 6;

void bandView(float low, float high, float away, float over, float toward)(ref Script view) {
    BandPlace place = bandPlace(view, low, high);
    view.check(place.found, "no vertex of a Monu lies in the band looked for");
    if (!view.isFailed) {
        Graph* graph = &view.game.world.graph;
        view.game.rules = Rules.creative;
        view.mode(MovementMode.noclip);
        view.game.placeAt((*graph).ensureSpot(place.up, Spot(away, away, place.relief + over)), Length(0));
        aimAt(view, (*graph).ensureSpot(place.up, Spot(0, 0, place.relief + toward)));
        view.live();
        view.wait(BAND_LOAD_SECONDS);
    }
    view.step();
}

void mastCloseView(ref Script view) {
    MastPlace mast = mastPlace(view);
    if (!view.isFailed) {
        Maybe!Position lever = mastPiece(view, mast, "game:lever");
        if (lever.exists) {
            turnAt(view, spotAt(view.game, lever.value).value);
        }
        Graph* graph = &view.game.world.graph;
        view.game.rules = Rules.creative;
        view.mode(MovementMode.noclip);
        view.game.placeAt((*graph).ensureSpot(mast.up, Spot(9, 2, mast.foot + 5)), Length(0));
        aimAt(view, (*graph).ensureSpot(mast.up, Spot(0, 0, mast.foot + 7)));
        view.wait(BAND_LOAD_SECONDS);
    }
    view.step();
}
