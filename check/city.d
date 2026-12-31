module check.city;

import check.caves : Over, enterOver;
import check.citysides : laidIn;
import check.claims : Measure, Topic, claim;
import climb = check.climb;
import check.grounds : ensurePort;
import check.script : Script, degrees;
import walk = check.walk : apartOn;
import base.maybe : Maybe;
import base.numbers : lowerOf;
import base.units : Length;
import client.hosting : ensureRisingTag;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.material : Material;
import common.position : Position;
import common.worldgen.climatehere : ensurePlaneHeight;
import common.worldgen.horospheres : HorosphereId, ROOT, edgeOf, ensureHorosphereOver;
import common.worldgen.site : Turn;
import common.worldgen.structure : SiteFrame, edgeCells, forwarded, moveToLevel, rootSite, siteOf, turnSite;
import common.worldgen.tags : KindTag;
import plugins.controls.keys : Key;
import plugins.footpath.plugin : footpathScene;
import plugins.grounds.tags : CITY;
import plugins.pharmacology.collector : SEALED_GAIN, sealedGainAt;
import plugins.road.plugin : roadScene;

enum float SEALED_DIVE = 2.6f;
enum float SEALED_REACH = 0.1f;

float sealedGainHere(ref Script world) {
    world.game.generateWithin(world.game.characterState.position, Length(SEALED_REACH));
    Graph* graph = &world.game.world.graph;
    return sealedGainAt(*graph, graph.slotOf(world.game.characterState.position.node).value).value;
}

void structureSealedAir(ref Script world) {
    enterOver(world, Over.city);
    walk.spawn(world);
    float surface = sealedGainHere(world);
    world.mode(MovementMode.noclip);
    world.press(SEALED_DIVE / walk.NOCLIP_SPEED, Key.sink);
    float sealed = sealedGainHere(world);
    world.claim(Topic.air, "Sealed means kept: under a built ground, below where its sealed caves begin, a collector gathers the air at the sealed gain, and on the street above it at none.", surface == 1 && sealed == SEALED_GAIN.value, Measure.of("gain on the street", surface), Measure.of("gain this far down", SEALED_DIVE), Measure.of("gain there", sealed), Measure.of("the sealed gain", SEALED_GAIN.value));
}

enum uint SURVEYED_CITIES = 5;
enum size_t STREET_VERTICES = 96;
enum size_t RISING_VERTICES = 512;
enum size_t MOST_GATHERED = 64;
enum uint STACKED_CITIES = 6;
enum int STREET_REACH = 10;
enum float PAVED_DEPTH = 1;
enum float LEAST_UNDER_DEPTH = 2;
enum float MOST_UNDER_DEPTH = 4;
immutable float[2] STREET_FAR = [6.5f, -6.5f];
immutable float[2] STREET_NEAR = [2.5f, -2.5f];

struct StreetSurvey {
    uint columns;
    uint paved;
    uint holed;
    uint holedVertex;
    float holedX = 0;
    float holedY = 0;
    float holedDepth = 0;
}

void surveyColumn(ref Script world, HorosphereId city, SiteFrame up, float x, float y, uint vertex, ref StreetSurvey survey) {
    Graph* graph = &world.game.world.graph;
    float cell = graph.view.edgeOf() / edgeCells(graph.layout.dimension);
    uint paved = 0;
    uint holes = 0;
    float hollow = 0;
    foreach (z; -STREET_REACH .. STREET_REACH + 1) {
        Position at = walk.columnPosition(world, up, x, y, z + 0.5f);
        world.game.generateWithin(at, Length(0));
        Maybe!Material held = walk.generatedAt(world, at);
        float depth = -graph.view.ensurePlaneHeight(city, at) / cell;
        if (held.exists && depth > 0 && depth <= PAVED_DEPTH && held.value != Material.none) {
            paved += 1;
        } else if (held.exists && depth >= LEAST_UNDER_DEPTH && depth <= MOST_UNDER_DEPTH && held.value == Material.none) {
            holes += 1;
            hollow = depth;
        }
    }
    survey.columns += 1;
    if (paved > 0) {
        survey.paved += 1;
        if (holes > 0) {
            if (survey.holed == 0) {
                survey.holedVertex = vertex;
                survey.holedX = x;
                survey.holedY = y;
                survey.holedDepth = hollow;
            }
            survey.holed += 1;
        }
    }
}

StreetSurvey surveyStreets(ref Script world, HorosphereId city, SiteFrame foot) {
    Graph* graph = &world.game.world.graph;
    SiteFrame[STREET_VERTICES] sites;
    sites[0] = foot;
    size_t count = 1;
    size_t next = 0;
    StreetSurvey survey;
    while (next < count) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        SiteFrame up = graph.view.turnSite(site, Turn.pitchUp);
        foreach (x; STREET_FAR) {
            foreach (y; STREET_NEAR) {
                surveyColumn(world, city, up, x, y, cast(uint) next, survey);
            }
        }
        if (count + 3 <= STREET_VERTICES) {
            SiteFrame ahead = forwarded(site, 1);
            sites[count] = ahead;
            sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
            sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
            count += 3;
        }
    }
    return survey;
}

void structureStreets(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    SiteFrame[walk.MOST_PORT_SITES] sites;
    sites[0] = rootSite(graph.anchorSlot);
    size_t count = 1;
    size_t next = 0;
    HorosphereId[SURVEYED_CITIES] surveyed;
    uint cities = 0;
    while (cities < SURVEYED_CITIES && next < count && !world.isFailed) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        if (graph.view.ensureRisingTag(siteOf(site), ROOT) == CITY) {
            Maybe!HorosphereId city = graph.view.ensureHorosphereOver(site.node, site.corner, ROOT);
            if (city.exists && !isAmongGrounds(surveyed[0 .. cities], city.value)) {
                surveyed[cities] = city.value;
                SiteFrame foot = graph.horospheres.horosphere(city.value).foot;
                StreetSurvey survey = surveyStreets(world, city.value, foot);
                world.claim(Topic.structures, "Wherever a city risen over the default world's ground is paved, there is ground under the paving.", survey.paved > 0 && survey.holed == 0, Measure.of("city", cities), Measure.of("columns surveyed", survey.columns), Measure.of("paved", survey.paved), Measure.of("paved over open air", survey.holed), Measure.of("first at vertex", survey.holedVertex), Measure.of("x", survey.holedX), Measure.of("y", survey.holedY), Measure.of("open cells down", survey.holedDepth));
                cities += 1;
            }
        }
        if (count + 3 <= sites.length) {
            SiteFrame ahead = forwarded(site, 1);
            sites[count] = ahead;
            sites[count + 1] = graph.view.turnSite(ahead, Turn.left);
            sites[count + 2] = graph.view.turnSite(ahead, Turn.right);
            count += 3;
        }
    }
    world.check(world.isFailed || cities == SURVEYED_CITIES, "only %u cities rose among the ground vertices searched from spawn", cities);
}

uint gatherRisings(ref Script world, HorosphereId over, SiteFrame from, HorosphereId[] into, uint count, KindTag wanted) {
    Graph* graph = &world.game.world.graph;
    SiteFrame[RISING_VERTICES] sites;
    sites[0] = from;
    size_t held = 1;
    size_t next = 0;
    uint made = count;
    while (made < into.length && next < held) {
        SiteFrame site = graph.view.moveToLevel(sites[next], 0);
        next += 1;
        KindTag tag = graph.view.ensureRisingTag(siteOf(site), over);
        if (tag.exists && (!wanted.exists || tag == wanted)) {
            Maybe!HorosphereId ground = graph.view.ensureHorosphereOver(site.node, site.corner, over);
            if (ground.exists && !isAmongGrounds(into[0 .. made], ground.value)) {
                into[made] = ground.value;
                made += 1;
            }
        }
        if (held + 3 <= sites.length) {
            SiteFrame ahead = forwarded(site, 1);
            sites[held] = ahead;
            sites[held + 1] = graph.view.turnSite(ahead, Turn.left);
            sites[held + 2] = graph.view.turnSite(ahead, Turn.right);
            held += 3;
        }
    }
    return made;
}

void structureStackedStreets(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    HorosphereId[MOST_GATHERED] first;
    HorosphereId[MOST_GATHERED] lower;
    HorosphereId[MOST_GATHERED] stacked;
    uint firsts = gatherRisings(world, ROOT, rootSite(graph.anchorSlot), first[], 0, KindTag.init);
    uint lowers = 0;
    foreach (ground; first[0 .. firsts]) {
        lowers = gatherRisings(world, ground, graph.horospheres.horosphere(ground).foot, lower[], lowers, CITY);
    }
    uint stacks = 0;
    foreach (ground; lower[0 .. lowers]) {
        stacks = gatherRisings(world, ground, graph.horospheres.horosphere(ground).foot, stacked[], stacks, CITY);
    }
    uint surveyed = lowerOf(stacks, STACKED_CITIES);
    world.check(surveyed > 0, "no city rose from another city among %u cities found", lowers);
    foreach (index, ground; stacked[0 .. surveyed]) {
        if (!world.isFailed) {
            StreetSurvey survey = surveyStreets(world, ground, graph.horospheres.horosphere(ground).foot);
            world.claim(Topic.structures, "A city that rose from another city has whole streets: no building of the city below stands up through its paving.", survey.paved > 0 && survey.holed == 0, Measure.of("city", index), Measure.of("edges above the one below", graph.horospheres.horosphere(ground).edges), Measure.of("columns surveyed", survey.columns), Measure.of("paved", survey.paved), Measure.of("paved over open air", survey.holed));
        }
    }
}

bool isAmongGrounds(const(HorosphereId)[] grounds, HorosphereId wanted) {
    size_t index = 0;
    while (index < grounds.length && grounds[index] != wanted) {
        index += 1;
    }
    return index < grounds.length;
}

enum size_t ENTRY_STOPS = 2;
enum size_t STOPS_PER_STORY = 8;
enum size_t ROUTE_STORIES = 2;
enum float CITY_LEAST_CLIMB = 0.25f;

bool isStreet(ref const Script world, Maybe!Material below) {
    return walk.isOf(below, laidIn(world).road) || walk.isOf(below, laidIn(world).marking);
}

void structureCity(ref Script world) {
    enterOver(world, Over.city);
    walk.spawn(world);
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    const(char)[] spawned = walk.nameOf(world, world.targetMaterial());
    world.check(isStreet(world, world.targetMaterial()), "spawned on %.*s instead of the street", cast(int) spawned.length, spawned.ptr);
    world.look(degrees(0), degrees(-walk.STRAIGHT_DOWN_DEGREES));
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    float ground = world.altitude().value;
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    world.check(reached == ENTRY_STOPS + ROUTE_STORIES * STOPS_PER_STORY, "reached %zu stops from the street up the stairs", reached);
    world.check(world.isOnGround(), "standing upstairs");
    world.check(world.altitude().value - ground >= CITY_LEAST_CLIMB, "climbed only %.3f", world.altitude().value - ground);
    world.claim(Topic.structures, "A city world starts the body on its street, and a building's stairs can be walked up two stories.", !world.isFailed, Measure.of("started on", spawned), Measure.of("stops walked", reached), Measure.of("climbed", world.altitude().value - ground));
}

enum float ENDLESS_FLIGHT = 5;
enum uint ENDLESS_SAMPLES = 10;

void structureEndless(ref Script world) {
    enterOver(world, Over.city);
    world.mode(MovementMode.noclip);
    foreach (sample; 1 .. ENDLESS_SAMPLES + 1) {
        world.press(ENDLESS_FLIGHT / ENDLESS_SAMPLES / walk.NOCLIP_SPEED, Key.forward);
        world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
        world.step();
        Maybe!Material below = world.targetMaterial();
        const(char)[] name = walk.nameOf(world, below);
        world.claim(Topic.structures, "Flying over the city there is always city below, and never bare ground.", below.exists && !walk.isOf(below, world.base.dirt), Measure.of("flown", sample * ENDLESS_FLIGHT / ENDLESS_SAMPLES), Measure.of("below", name));
        world.look(degrees(0), degrees(-walk.STRAIGHT_DOWN_DEGREES));
    }
}

void structureRoad(ref Script world) {
    world.scene(roadScene(&world.content.places.road));
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    size_t reached = climb.follow(world, Maybe!size_t.init);
    world.wait(walk.SETTLE_SECONDS);
    world.check(world.isOnGround(), "standing on the road after %zu waypoints", reached);
    world.check(!world.routeWaypoint(reached + 1).exists, "stopped after %zu waypoints", reached);
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    const(char)[] below = walk.nameOf(world, world.targetMaterial());
    world.check(isStreet(world, world.targetMaterial()), "standing on %.*s instead of the road", cast(int) below.length, below.ptr);
    world.claim(Topic.structures, "A road can be walked to its end along its route, standing on its paving.", !world.isFailed, Measure.of("waypoints", reached), Measure.of("standing on", below));
}

enum size_t TRAIL_STOPS = 12;
enum float MOST_STRAIGHTNESS = 0.8f;

size_t stopCount(ref Script world) {
    size_t count = 0;
    while (world.routeWaypoint(count + 1).exists) {
        count += 1;
    }
    return count;
}

void structureFootpath(ref Script world) {
    world.scene(footpathScene(&world.content.places.trail));
    size_t built = stopCount(world);
    world.enterRoute();
    world.wait(walk.SETTLE_SECONDS);
    float start = world.traveled().value;
    size_t reached = climb.follow(world, Maybe!size_t.of(TRAIL_STOPS));
    world.wait(walk.SETTLE_SECONDS);
    world.check(reached == TRAIL_STOPS, "walked %zu of %zu trail stops", reached, TRAIL_STOPS);
    world.check(stopCount(world) > built, "the trail did not grow past its first %zu stops as the world grew", built);
    float back = world.needWaypoint(1).horizontal.value;
    float walked = world.traveled().value - start;
    world.check(back < MOST_STRAIGHTNESS * walked, "the trail ran straight: %.3f back to its start after walking %.3f", back, walked);
    world.look(degrees(0), degrees(walk.STRAIGHT_DOWN_DEGREES));
    const(char)[] below = walk.nameOf(world, world.targetMaterial());
    world.check(walk.isOf(world.targetMaterial(), world.content.places.trail.path), "standing on %.*s instead of the trail", cast(int) below.length, below.ptr);
    world.claim(Topic.structures, "A footpath grows as it is walked, winds rather than running straight, and is gravel underfoot.", !world.isFailed, Measure.of("stops walked", reached), Measure.of("stops built at first", built), Measure.of("now", stopCount(world)), Measure.of("back to its start", back), Measure.of("walked", walked));
}

enum float PIT_WIDTH = 0.36f;

void structureCityPort(ref Script world) {
    enterOver(world, Over.city);
    Maybe!Position port = ensurePort(world);
    world.check(port.exists, "found no port among the vertices nearest the city's start");
    if (!world.isFailed) {
        Maybe!Position steel = walk.ensureNearest(world, port.value, laidIn(world).frame, 0);
        float away = float.infinity;
        if (steel.exists) {
            away = apartOn(world, port.value, steel.value);
        }
        world.claim(Topic.structures, "In the city a port is dressed as a pit under a steel frame: steel stands within the pit's width of the port's vertex.", away < PIT_WIDTH, Measure.of("nearest steel to the port's vertex", away), Measure.of("the pit's width", PIT_WIDTH));
    }
}
