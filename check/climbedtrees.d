module check.climbedtrees;

import core.stdc.math : cosf, sinf, sqrt;
import check.canopy : loadAround, materialAt, towerSpot;
import check.claims : Measure, Topic, claim;
import climb = check.climb;
import check.script : Script, degrees;
import walk = check.walk;
import base.maybe : Maybe;
import base.numbers : PI;
import base.units : Length;
import client.sights : Corners;
import common.character.controller : MovementMode;
import common.material : Material;
import common.position : Position;
import common.worldgen.greattree : GreatTree;
import common.worldgen.horospheres : Horosphere, HorosphereStage;
import common.worldgen.site : SitePart;
import common.worldgen.blueprint : RouteStop;
import common.worldgen.structure : ColumnSpot, SiteFrame, columnPoint, edgeCells, ensureSiteHash, rootSite;
import plugins.arbor.arbor : DECK_EVERY, EVERYTHING, Habit, Habits, RAIL_IN, Storey, WayUp, firstDeck, habitOf, storeyAt;
import plugins.arbor.plugin : arborScene;
import plugins.grounds.tags : TREE;
import plugins.tree.tree : Growth, isSplitAt;

enum uint COUNTED_VERTICES = 600;

const(GreatTree)* treeShape(ref const Script world) {
    return &world.content.places.arbor.tree;
}

Growth growthAt(ref Script world, SiteFrame foot) {
    return Growth(world.game.world.graph.view.ensureSiteHash(foot, SitePart.vertex), 0, treeShape(world));
}

enum int LOWEST_SHOWN_SPLIT = 1;
enum int HIGHEST_SHOWN_SPLIT = 40;
enum float SPLIT_SEEN_FROM = 11;
enum double SPLIT_PITCH = 30;

void splitView(ref Script view) {
    view.defaultWorld();
    walk.spawn(view);
    double edge = edgeCells(view.game.world.graph.layout.dimension);
    Maybe!SiteFrame foot;
    int segment = 0;
    size_t index = 0;
    while (!foot.exists && index < view.game.world.graph.horospheres.horospheres.length) {
        Horosphere risen = view.game.world.graph.horospheres.horospheres.ptr[index];
        if (risen.stage != HorosphereStage.free && view.game.world.graph.horospheres.kinds.ptr[risen.kind].tag == TREE) {
            Growth growth = growthAt(view, risen.foot);
            Habit habit = habitOf(growth.tree, Habits.init);
            segment = LOWEST_SHOWN_SPLIT;
            while (segment <= HIGHEST_SHOWN_SPLIT && !(isSplitAt(growth, segment, edge) && storeyAt(growth, habit, segment, edge) == Storey.open)) {
                segment += 1;
            }
            if (segment <= HIGHEST_SHOWN_SPLIT) {
                foot = Maybe!SiteFrame.of(risen.foot);
            }
        }
        index += 1;
    }
    view.check(foot.exists, "no stored great tree splits between segments %d and %d", LOWEST_SHOWN_SPLIT, HIGHEST_SHOWN_SPLIT);
    if (!view.isFailed) {
        float height = cast(float)((segment + 0.5) * edge);
        view.mode(MovementMode.noclip);
        view.game.placeAt(towerSpot(view, foot.value, SPLIT_SEEN_FROM, 0, height - SPLIT_SEEN_FROM / 2), Length(0));
        view.look(climb.waypointTo(view, towerSpot(view, foot.value, 0, 0, height)).yaw, degrees(SPLIT_PITCH));
        loadAround(view);
        view.step();
    }
}

struct Deck {
    SiteFrame site;
    float z = 0;
}

Maybe!Deck plankDeck(ref Script world) {
    world.scene(arborScene(&world.content.places.arbor));
    walk.spawn(world);
    SiteFrame site = walk.ensureStart(world);
    double edge = edgeCells(world.game.world.graph.layout.dimension);
    Growth growth = growthAt(world, site);
    Habit habit = habitOf(growth.tree, EVERYTHING);
    int segment = firstDeck(growth, edge);
    while (segment < DECKS_SEARCHED * DECK_EVERY && storeyAt(growth, habit, segment, edge) != Storey.planks) {
        segment += DECK_EVERY;
    }
    if (segment < DECKS_SEARCHED * DECK_EVERY) {
        return Maybe!Deck.of(Deck(site, cast(float)(segment * edge)));
    } else {
        return Maybe!Deck.init;
    }
}

enum int DECKS_SEARCHED = 20;
enum float CREEPERS_SEEN_FROM = 16;
enum float CREEPERS_BELOW = 3;
enum double CREEPERS_PITCH = -10;

void creepersView(ref Script view) {
    Maybe!Deck deck = plankDeck(view);
    view.check(deck.exists, "no deck of planks on the scene's tree");
    if (!view.isFailed) {
        float z = deck.value.z - CREEPERS_BELOW;
        view.mode(MovementMode.noclip);
        view.game.placeAt(towerSpot(view, deck.value.site, CREEPERS_SEEN_FROM, 0, z), Length(0));
        view.look(climb.waypointTo(view, towerSpot(view, deck.value.site, 0, 0, z)).yaw, degrees(CREEPERS_PITCH));
        loadAround(view);
        view.step();
    }
}

enum float DECK_SEEN_FROM = 15;
enum float DECK_SEEN_ABOVE = 9;
enum double DECK_PITCH = 30;

void deckView(ref Script view) {
    Maybe!Deck deck = plankDeck(view);
    view.check(deck.exists, "no deck of planks on the scene's tree");
    if (!view.isFailed) {
        view.mode(MovementMode.noclip);
        view.game.placeAt(towerSpot(view, deck.value.site, -DECK_SEEN_FROM, 0, deck.value.z + DECK_SEEN_ABOVE), Length(0));
        view.look(climb.waypointTo(view, towerSpot(view, deck.value.site, 0, 0, deck.value.z)).yaw, degrees(DECK_PITCH));
        loadAround(view);
        view.step();
    }
}

void deckKept(ref Script world) {
    Maybe!Deck deck = plankDeck(world);
    world.check(deck.exists, "no deck of planks on the scene's tree");
    if (!world.isFailed) {
        uint chests = 0;
        uint lanterns = 0;
        foreach (turn; 0 .. CREEPER_ANGLES) {
            float angle = turn * 2 * PI / CREEPER_ANGLES;
            Maybe!Material held = materialAt(world, towerSpot(world, deck.value.site, cast(float) RAIL_IN * cosf(angle), cast(float) RAIL_IN * sinf(angle), deck.value.z + 1.5f));
            if (walk.isOf(held, world.content.places.arbor.canopy.materials.chest)) {
                chests += 1;
            } else if (walk.isOf(held, world.content.places.arbor.canopy.materials.lantern)) {
                lanterns += 1;
            }
        }
        world.claim(Topic.structures, "A deck of planks on a great tree is lived on: it is lit, and holds a chest among what is kept there.", chests > 0 && lanterns > 0, Measure.of("directions with a chest", chests), Measure.of("directions with a lantern", lanterns));
    }
}

enum float CREEPER_RADIUS = 9;
enum float ON_DECK = 7;
enum uint CREEPER_ANGLES = 96;

void deckCreepers(ref Script world) {
    Maybe!Deck deck = plankDeck(world);
    world.check(deck.exists, "no deck of planks on the scene's tree");
    if (!world.isFailed) {
        Material leaves = world.base.willowLeaves;
        uint hanging = 0;
        foreach (turn; 0 .. CREEPER_ANGLES) {
            float angle = turn * 2 * PI / CREEPER_ANGLES;
            Maybe!Material under = materialAt(world, towerSpot(world, deck.value.site, CREEPER_RADIUS * cosf(angle), CREEPER_RADIUS * sinf(angle), deck.value.z - 0.5f));
            if (under.exists && under.value == leaves) {
                hanging += 1;
            }
        }
        Maybe!Material floor = materialAt(world, towerSpot(world, deck.value.site, 0, ON_DECK, deck.value.z + 0.5f));
        world.claim(Topic.structures, "Some storeys of a great tree are decks of planks, and creepers hang from their rims.", walk.isOf(floor, world.base.woodPlanks) && hanging > 0, Measure.of("the deck is", walk.nameOf(world, floor)), Measure.of("directions round its rim with a creeper under it", hanging), Measure.of("directions looked", CREEPER_ANGLES));
    }
}

enum int CLEAR_OVER_TREAD = 3;

Position overStop(ref Script world, size_t index, float over) {
    RouteStop stop = world.game.world.graph.structures.blueprint.route.ptr[index];
    ColumnSpot spot = stop.spot;
    spot.z += over;
    return world.game.ensureSitePosition(stop.site, columnPoint(world.game.world.graph.layout, spot));
}

void stairWhole(ref Script world) {
    world.scene(arborScene(&world.content.places.arbor));
    walk.spawn(world);
    uint broken = 0;
    uint blocked = 0;
    size_t first = 0;
    const(char)[] found = "nothing";
    size_t stops = world.game.world.graph.structures.blueprint.route.length;
    foreach (tread; 1 .. stops) {
        Maybe!Material step = materialAt(world, overStop(world, tread, -0.5f));
        Maybe!Material over = Maybe!Material.of(Material.none);
        foreach (up; 0 .. CLEAR_OVER_TREAD) {
            Maybe!Material held = materialAt(world, overStop(world, tread, up + 0.5f));
            if (held != Maybe!Material.of(Material.none)) {
                over = held;
            }
        }
        if (!walk.isOf(step, world.base.sprucePlanks)) {
            if (broken + blocked == 0) {
                first = tread;
                found = walk.nameOf(world, step);
            }
            broken += 1;
        } else if (over != Maybe!Material.of(Material.none)) {
            if (broken + blocked == 0) {
                first = tread;
                found = walk.nameOf(world, over);
            }
            blocked += 1;
        }
    }
    world.claim(Topic.structures, "The stair round a great tree is whole: past decks, islands and limbs every tread is there with room over it for a body.", broken == 0 && blocked == 0, Measure.of("treads looked at", stops - 1), Measure.of("missing", broken), Measure.of("blocked", blocked), Measure.of("the first", first), Measure.of("where it is", found));
}

enum uint CENSUS_SEGMENTS = 12;
enum double CENSUS_SIGMAS = 3;

bool isNearOdds(uint hits, uint tries, double odds) {
    double share = hits / cast(double) tries;
    double spread = CENSUS_SIGMAS * sqrt(odds * (1 - odds) / tries);
    return share > odds - spread && share < odds + spread;
}

void treeCensus(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    double edge = edgeCells(world.game.world.graph.layout.dimension);
    Habits habits;
    Corners corners = Corners.from(world.game.world.graph.view, rootSite(world.game.world.graph.anchorSlot));
    uint trees = 0;
    uint stairs = 0;
    uint both = 0;
    uint without = 0;
    uint islanded = 0;
    uint segments = 0;
    uint splits = 0;
    while (trees < COUNTED_VERTICES && corners.hasNext()) {
        Growth growth = growthAt(world, corners.ensureNext(world.game.world.graph.view));
        Habit habit = habitOf(growth.tree, habits);
        trees += 1;
        if (habit.waysUp.has(WayUp.stair)) {
            stairs += 1;
        }
        if (habit.waysUp.has(WayUp.stair) && habit.waysUp.has(WayUp.vine)) {
            both += 1;
        }
        if (!habit.waysUp.has(WayUp.stair) && !habit.waysUp.has(WayUp.vine)) {
            without += 1;
        }
        if (habit.islands > 0) {
            islanded += 1;
        }
        foreach (index; 1 .. CENSUS_SEGMENTS + 1) {
            segments += 1;
            if (isSplitAt(growth, index, edge)) {
                splits += 1;
            }
        }
    }
    corners.release();
    world.claim(Topic.structures, "Great trees are one kind that varies: over the ground vertices a tree may stand on, each has a stair, a vine or both and none has neither, about half bear islands, and a segment splits rarely, about one in eight.", without == 0 && both > 0 && isNearOdds(stairs, trees, habits.stair) && isNearOdds(islanded, trees, habits.islanded) && isNearOdds(splits, segments, treeShape(world).splits), Measure.of("trees", trees), Measure.of("with a stair", stairs), Measure.of("with a stair and a vine", both), Measure.of("with neither", without), Measure.of("with islands", islanded), Measure.of("segments", segments), Measure.of("splits", splits));
}
