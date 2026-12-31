module check.monu;

import core.stdc.math : ceil, cos, coshf, fabsf, floorf, sin;
import check.bench : heldAt, turnAt;
import check.claims : Measure, Topic, claim, link;
import check.moon : MOON_OVER, MoonWalker, ontoMoon, walkMoon;
import check.script : Script;
import check.shippaths : SHIP_HEAVY, SHIP_LIGHT, ShipFoot;
import walk = check.walk;
import base.maybe : Maybe;
import base.numbers : PI, higherOf, lowerOf;
import base.units : Length;
import base.vector3 : Vec3, cross, plus, scaled;
import client.growing : growthProblem;
import client.hosting : probeRelief;
import client.sights : ensureSpot, firstCorner, nearestBlock;
import client.structures : StructureProblem;
import common.character.controller : perpendicularTo;
import common.graph : Graph;
import common.look : Air;
import common.material : Material;
import common.position : Position;
import common.worldgen.climatehere : ensurePlaneHeight;
import common.worldgen.gravity : ensureGravityAt, lookOfGround;
import common.worldgen.horospheres : ROOT;
import common.worldgen.site : SitePart, Spot, Turn;
import common.worldgen.structure : SiteFrame, ensureSiteHash, forwarded, siteOf, turnSite;
import plugins.air.air : airAt;
import plugins.circuits.signallang : Signal;
import plugins.circuits.signals : signalAt;
import plugins.earth.blocks : BaseBlocks;
import plugins.mining.around : BlockSpot, spotAt;
import plugins.ship.ravines : RAVINE_EDGES, RAVINE_ODDS, RAVINE_SALT;
import plugins.ship.settlements : MAST_ODDS, MAST_SALT, isShrineRolled;
import plugins.turtle.turtle : roll;

enum size_t BAND_CORNERS = 6000;
enum float BAND_REACH_CELLS = 26;
enum float BAND_LIFT_CELLS = 3;

struct Band {
    string name;
    float low;
    float high;
    Material first;
    Material second;
}

enum uint BAND_COUNT = 6;

Band[BAND_COUNT] monuBands(ref const Script world) {
    const(BaseBlocks)* base = &world.content.game.base;
    return [
        Band("the peroxide sea", -60, -6, world.content.laid.ship.peroxide),
        Band("the short houses on the valley floor", 0, 1, base.limeBrick, base.concrete),
        Band("the city", 12, 40, base.limeBrick, base.concrete),
        Band("the run-down houses", 49, 55, base.limeBrick, base.concrete),
        Band("the near-space slum", 61, 78, base.lightPanel),
        Band("the barren plateau", 98, 130, base.regolith),
    ];
}

enum uint BAND_PLACES = 4;

struct BandPlace {
    float relief = 0;
    float pressure = 0;
    uint wanted;
    uint held;
    uint places;
}

BandPlace bandPlace(ref Script world, ref const Band band) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    BandPlace made;
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        ulong foot = graph.view.ensureSiteHash(graph.horospheres.horosphere(walker.moon).foot, SitePart.vertex);
        Length reach = Length(BAND_REACH_CELLS * world.game.blockLength().value);
        bool isSettled(SiteFrame corner) {
            float relief = cast(float) graph.view.probeRelief(siteOf(corner), walker.moon);
            if (!(relief < band.low) && relief < band.high && graph.view.ensureSiteHash(corner, SitePart.vertex) != foot) {
                Position at = (*graph).ensureSpot(graph.view.turnSite(corner, Turn.pitchUp), Spot(0.5f, 0.5f, relief + BAND_LIFT_CELLS));
                world.game.generateWithin(at, reach);
                made.relief = relief;
                made.pressure = airAt(world.game, at).pressure;
                made.places += 1;
                made.wanted = 0;
                made.held = 0;
                foreach (material; [band.first, band.second]) {
                    if (material != Material.none) {
                        made.wanted += 1;
                        if (nearestBlock(*graph, at, material, reach).exists) {
                            made.held += 1;
                        }
                    }
                }
            }
            return made.places == BAND_PLACES || (made.places > 0 && made.held == made.wanted);
        }
        firstCorner!isSettled(*graph, graph.horospheres.horosphere(walker.moon).foot, BAND_CORNERS);
    }
    return made;
}

void bands(ref Script world) {
    float thinnest = float.infinity;
    Band[BAND_COUNT] bands = monuBands(world);
    foreach (ref band; bands) {
        BandPlace place = bandPlace(world, band);
        world.check(place.places > 0, "no vertex of a Monu lies in the band of %s", band.name.ptr);
        if (!world.isFailed) {
            world.claim(Topic.structures, "A Monu is settled by height: a peroxide sea lies over its lowest land, short houses stand on its valley floor, a city climbs the cliffs, run-down houses stand over that, a slum over those, and on top lies a barren plateau, each in thinner air than the one under it.", place.held == place.wanted && !(place.pressure > thinnest), Measure.of("looked for", band.name), Measure.of("places looked at", place.places), Measure.of("cells over the plane", place.relief), Measure.of("things it should have", place.wanted), Measure.of("found", place.held), Measure.of("pressure of the air", place.pressure));
            thinnest = place.pressure;
        }
    }
}

enum uint COLUMNS = 160;
enum float COLUMN_TOP_CELLS = 116;
enum float COLUMN_CLEAR_CELLS = 5;
enum float COLUMN_STEP_CELLS = 2;
enum float COLUMN_WIDE_CELLS = 3;

void noneAdrift(ref Script world) {
    const(BaseBlocks)* base = &world.content.game.base;
    Material[10] land = [base.basalt, base.andesite, base.slate, base.gravel, base.ferricSand, world.content.laid.ship.mesaSand, base.regolith, world.content.laid.ship.wolfram, base.granite, base.gabbro];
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
                Maybe!Material under = walk.generatedAt(world, (*graph).ensureSpot(up, Spot(0.5f, 0.5f, height - COLUMN_STEP_CELLS)));
                if (walk.isAnyOf(held, land[]) && walk.isOf(under, Material.none)) {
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
        float terrace = world.game.loaded.palette.dresses.ptr[world.content.places.ship.dresses.monu.value].terrace;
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

MastPlace highPlace(alias stands)(ref Script world, ShipFoot foot) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY, foot);
    MastPlace made;
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        bool isStanding(SiteFrame corner) {
            return stands(graph.view.ensureSiteHash(corner, SitePart.vertex), graph.view.probeRelief(siteOf(corner), walker.moon)) && !isRavineAlong(*graph, corner) && !isRavineAlong(*graph, graph.view.turnSite(corner, Turn.right));
        }
        Maybe!SiteFrame corner = firstCorner!isStanding(*graph, graph.horospheres.horosphere(walker.moon).foot, MAST_CORNERS);
        if (corner.exists) {
            made.up = graph.view.turnSite(corner.value, Turn.pitchUp);
            made.foot = cast(float) ceil(graph.view.probeRelief(siteOf(corner.value), walker.moon));
            made.found = true;
        }
    }
    return made;
}

bool isMastRolled(ulong vertex, double relief) {
    return !(relief < BARREN_CELLS) && roll(vertex, MAST_SALT) < MAST_ODDS;
}

MastPlace mastPlace(ref Script world) {
    MastPlace made = highPlace!isMastRolled(world, ShipFoot.scene);
    world.check(made.found, "no mast stands on the high plateaus of a Monu");
    return made;
}

MastPlace shrinePlace(ref Script world, ShipFoot foot) {
    MastPlace made = highPlace!isShrineRolled(world, foot);
    world.check(made.found, "no shrine stands among the hills of a Monu");
    return made;
}

Maybe!Position mastPiece(ref Script world, ref const MastPlace mast, Material material) {
    Position at = world.game.world.graph.ensureSpot(mast.up, Spot(0, 0, mast.foot + MAST_UNITS_OVER));
    Length reach = Length(BAND_REACH_CELLS * world.game.blockLength().value);
    world.game.generateWithin(at, reach);
    return nearestBlock(world.game.world.graph, at, material, reach);
}

void mastCounts(ref Script world) {
    MastPlace mast = mastPlace(world);
    if (!world.isFailed) {
        Maybe!Position lever = mastPiece(world, mast, world.blocks.lever);
        Maybe!Position counter = mastPiece(world, mast, world.content.laid.ship.mastCounter);
        Maybe!Position units = mastPiece(world, mast, world.content.laid.ship.mastDigits[0]);
        StructureProblem problem = growthProblem(world.game.world.graph);
        world.check(!problem.isPresent, "%s", problem.text.ptr);
        world.check(mastPiece(world, mast, world.base.regolith).exists, "no land lies under the mast at %.2f", cast(double) mast.foot);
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
