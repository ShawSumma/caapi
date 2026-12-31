module check.creative;

import check.bench : SCREEN_SIZES, measureFit;
import check.claims : Measure, Topic, claim;
import check.script : Script, degrees;
import walk = check.walk;
import base.flags : Flags;
import base.array : Array;
import base.maybe : Maybe;
import base.stdio : printed;
import base.units : Length;
import client.sights : Arrival, Corners, MOST_CORNERS_OF_A_GROUND, arrivalsOf, nearestBlock, sightAt, sightCount;
import common.graph : Graph;
import common.position : Position;
import common.raycast.graph : GraphCastHit;
import client.hosting : ensureRisingTag;
import common.worldgen.horospheres : HorosphereId, ROOT, ensureHorosphereOver;
import common.worldgen.structure : SiteFrame, rootSite, siteOf;
import common.material : Material;
import common.worldgen.tags : KindTag;
import geometry.cube : Cell;
import plugins.cheats.cheats : visitPlace;
import plugins.cheats.destinations : Destination, goToDestination, listDestinations;
import plugins.controls.bindings : Rules;
import plugins.controls.input : Controls;
import plugins.controls.keys : Key, KeyStroke;
import plugins.crafting.inventory : Inventory;
import plugins.crafting.items : ItemKind, itemOf;
import plugins.journal.landing : nearestGroundTag;
import plugins.library.tags : LIBRARY, STACKS;
import plugins.map.areas : AreaKind, Occurrence;
import plugins.map.finding : goToSight;
import plugins.map.mapgraph : visitMark;
import plugins.map.marks : START_MARK, toggleMark;
import plugins.mining.around : BlockSpot, spotAt;
import plugins.screens.hud : Hud;
import plugins.screens.ui : Screen;
import plugins.worlds.tags : BUNKER, BURIED_LAB, GEODE, RUIN, WATCHTOWER;

enum double PICK_PITCH = 60;
enum string PICK_KEY = "button2";

void creativePick(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    Controls controls = Controls.make(world.game.linkage.extras);
    world.game.rules = Rules.creative;
    world.look(degrees(0), degrees(PICK_PITCH));
    world.step();
    Maybe!Material ground = world.targetMaterial();
    world.check(ground.exists, "looking at the ground finds no block");
    if (!world.isFailed) {
        world.game.inventory = Inventory.init;
        controls.keyDown(world.game, PICK_KEY, KeyStroke.first);
        bool picked = world.game.inventory.held() == itemOf(ground.value);
        controls.keyDown(world.game, PICK_KEY, KeyStroke.first);
        uint stacks = 0;
        foreach (ref stack; world.game.inventory.slots) {
            if (!stack.isEmpty) {
                stacks += 1;
            }
        }
        Maybe!GraphCastHit hit = world.game.world.castCenterRay();
        world.game.world.setVoxel(hit.value.chunk, hit.value.voxelCoords, world.blocks.leverOn);
        world.step();
        controls.keyDown(world.game, PICK_KEY, KeyStroke.first);
        bool rested = world.game.inventory.held() == itemOf(world.blocks.lever);
        world.claim(Topic.blocks, "In creative the middle mouse button puts the block that is looked at in the hand, once however often it is pressed, and a block in a state gives the block it rests as.", picked && stacks == 1 && rested, Measure.of("stacks after picking twice", stacks), Measure.of("a lever that is on gave a lever", cast(int) rested));
        world.game.rules = Rules.survival;
        world.game.inventory = Inventory.init;
        controls.keyDown(world.game, PICK_KEY, KeyStroke.first);
        world.claim(Topic.blocks, "In survival the middle mouse button gives no block.", world.game.inventory.held().kind == ItemKind.nothing, Measure.of("blocks held", world.game.inventory.slots[0].count));
    }
}

enum uint LEAST_SIGHTS = 27;
enum size_t SIGHT_REPORT_CAPACITY = 900;
enum Length EVIDENCE_REACH = Length(1);

struct Evidence {
    KindTag place;
    Material block;
}

bool hasEvidence(ref Script world, KindTag place) {
    Material crystal = world.content.laid.worlds.crystal;
    Evidence[5] evidence = [Evidence(BUNKER, world.blocks.sieve), Evidence(BURIED_LAB, world.content.laid.labs.lab), Evidence(GEODE, crystal), Evidence(RUIN, crystal), Evidence(WATCHTOWER, world.content.laid.worlds.watchLamp)];
    size_t index = 0;
    while (index < evidence.length && evidence[index].place != place) {
        index += 1;
    }
    if (index == evidence.length) {
        return true;
    } else {
        Position here = world.game.characterState.position;
        world.game.generateWithin(here, EVIDENCE_REACH);
        return nearestBlock(world.game.world.graph, here, evidence[index].block, EVIDENCE_REACH).exists;
    }
}

const(char)* sightShortfall(ref Script world, uint index, Arrival arrival) {
    if (!goToSight(world.game, index, arrival)) {
        return "found nothing";
    } else if (world.game.isBodyInside(world.game.character.solid)) {
        return "left the body inside rock";
    } else if (arrival == Arrival.upon && nearestGroundTag(world.game) != sightAt(world.game.world.graph, index).ground) {
        return "arrived over another ground";
    } else if (arrival == Arrival.below && !walk.nearestAround(world, world.game.characterState.position, world.blocks.collatingDesk).exists) {
        return "has no collating desk near";
    } else if (arrival == Arrival.beside && !hasEvidence(world, sightAt(world.game.world.graph, index).leads)) {
        return "arrived without what it names";
    } else {
        return null;
    }
}

void creativeSights(ref Script world) {
    world.defaultWorld();
    world.game.rules = Rules.creative;
    uint declared = sightCount(world.game.world.graph);
    uint wanted = 0;
    uint reached = 0;
    char[SIGHT_REPORT_CAPACITY] report = 0;
    size_t written = 0;
    foreach (index; 0 .. declared) {
        const(char)[] title = sightAt(world.game.world.graph, index).title;
        Flags!Arrival offered = arrivalsOf(world.game.world.graph, index);
        if (offered == Flags!Arrival.init) {
            written += printed(report[written .. $], "; %.*s offers no way", cast(int) title.length, title.ptr).length;
        }
        foreach (each; 0 .. Arrival.max + 1) {
            if (offered.has(cast(Arrival) each)) {
                wanted += 1;
                const(char)* short_ = sightShortfall(world, index, cast(Arrival) each);
                if (short_ is null) {
                    reached += 1;
                } else {
                    written += printed(report[written .. $], "; %.*s (way %u) %s", cast(int) title.length, title.ptr, each, short_).length;
                }
            }
        }
    }
    world.check(written == 0, "%.*s", cast(int) written, report.ptr);
    world.claim(Topic.navigation, "In creative every place, structure and kind of ground the default world declares can be gone to from the map, and the body arrives in the open.", declared >= LEAST_SIGHTS && reached == wanted, Measure.of("sights declared", declared), Measure.of("ways to go", wanted), Measure.of("arrived", reached));
    if (!world.isFailed) {
        Hud hud;
        Controls controls = Controls.make(world.game.linkage.extras);
        world.game.openScreen(Screen.map);
        uint broken = 0;
        measureFit(world, hud, controls, broken);
        world.game.openScreen(Screen.cheats);
        measureFit(world, hud, controls, broken);
        world.claim(Topic.screens, "The map with everything in the default world listed, and the cheats that open it, fit at every size.", broken == 0, Measure.of("sizes each", SCREEN_SIZES.length), Measure.of("that overran", broken));
        hud.release();
        world.game.rules = Rules.survival;
        world.check(!goToSight(world.game, 0, Arrival.beside), "survival went to a sight");
    }
}

enum size_t AREA_REPORT_CAPACITY = 2400;

enum size_t PLACE_PARTS = 4;

void creativeAreas(size_t part)(ref Script world) {
    world.defaultWorld();
    world.game.rules = Rules.creative;
    const(AreaKind)[] kinds = world.game.tables.areaKinds.slice();
    Array!Destination list;
    listDestinations(world.game.world.graph, kinds, list);
    char[AREA_REPORT_CAPACITY] report = 0;
    size_t written = 0;
    uint wanted = 0;
    uint listed = 0;
    foreach (ref kind; kinds) {
        if (kind.occurs == Occurrence.anywhere) {
            wanted += 1;
            size_t index = 0;
            while (index < list.length && list.ptr[index].title != kind.title) {
                index += 1;
            }
            if (index < list.length) {
                listed += 1;
            } else {
                written += printed(report[written .. $], "; %.*s is not listed", cast(int) kind.title.length, kind.title.ptr).length;
            }
        }
    }
    uint tried = 0;
    uint reached = 0;
    foreach (index, ref to; list.slice()) {
        if (index % PLACE_PARTS == part) {
            tried += 1;
            if (goToDestination(world.game, cast(uint) index) && isInOpen(world)) {
                reached += 1;
            } else {
                written += printed(report[written .. $], "; %.*s is not reached", cast(int) to.title.length, to.title.ptr).length;
            }
        }
    }
    world.check(written == 0, "%.*s", cast(int) written, report.ptr);
    world.claim(Topic.navigation, "Every kind of place the map can name in Worlds is in the list of places to go to, and going to each leaves the body in the open there: where a sight leads to the place it leads there, and any other is looked for around the place it lies in until the body stands in it.", listed == wanted && tried > 0 && reached == tried, Measure.of("kinds of place", wanted), Measure.of("listed", listed), Measure.of("places in the list", list.length), Measure.of("gone to in this part", tried), Measure.of("reached", reached));
    list.release();
}

enum double BETWEEN_VISITS_SECONDS = 0.08;

void fillBody(ref Script world, Material filling) {
    BlockSpot spot = spotAt(world.game, world.game.characterState.position).value;
    uint dimension = world.game.world.graph.layout.dimension;
    Cell cell = Cell(cast(ubyte)(spot.cell % dimension), cast(ubyte)(spot.cell / dimension % dimension), cast(ubyte)(spot.cell / (dimension * dimension)));
    world.game.world.joinAhead();
    world.game.world.setVoxel(spot.chunk, cell, filling);
}

bool isInOpen(ref Script world) {
    return world.game.screen == Screen.none && !world.game.isBodyInside(world.game.character.solid);
}

void creativeVisits(ref Script world) {
    world.defaultWorld();
    world.live();
    world.game.rules = Rules.creative;
    world.game.toggleMark();
    fillBody(world, world.base.firedBrick);
    bool filled = world.game.isBodyInside(world.game.character.solid);
    uint visits = 0;
    uint open = 0;
    Array!Destination list;
    listDestinations(world.game.world.graph, world.game.tables.areaKinds.slice(), list);
    size_t places = list.length;
    list.release();
    foreach (index; 0 .. cast(uint) places) {
        if (!world.isFailed) {
            world.game.openScreen(Screen.cheats);
            visitPlace(world.game, index);
            visits += 1;
            if (isInOpen(world)) {
                open += 1;
            }
            world.press(BETWEEN_VISITS_SECONDS, Key.forward);
            world.game.openScreen(Screen.map);
            visitMark(world.game, START_MARK + 1);
            visits += 1;
            if (isInOpen(world)) {
                open += 1;
            }
            world.press(BETWEEN_VISITS_SECONDS, Key.forward);
        }
    }
    world.game.openScreen(Screen.map);
    visitMark(world.game, START_MARK);
    visits += 1;
    if (isInOpen(world)) {
        open += 1;
    }
    world.wait(BETWEEN_VISITS_SECONDS);
    world.claim(Topic.navigation, "In creative the cheats list and the map's buttons go from place to place while the world loads, close their screen, and leave the body in the open even where a mark was built over.", filled && open == visits, Measure.of("visits", visits), Measure.of("in the open", open), Measure.of("the mark was filled", cast(int) filled));
}

enum uint RARITY_CORNERS = 2187;
enum uint RARITY_LIBRARIES = 9;

void libraryRarity(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    Corners corners = Corners.from(graph.view, rootSite(graph.anchorSlot));
    uint looked = 0;
    uint libraries = 0;
    uint asked = 0;
    uint over = 0;
    uint shafts = 0;
    uint shafted = 0;
    uint nearest = 0;
    while (looked < RARITY_CORNERS && corners.hasNext()) {
        SiteFrame corner = corners.ensureNext(graph.view);
        looked += 1;
        if (graph.view.ensureRisingTag(siteOf(corner), ROOT) == LIBRARY) {
            libraries += 1;
            if (nearest == 0) {
                nearest = looked;
            }
            Maybe!HorosphereId ground = graph.view.ensureHorosphereOver(corner.node, corner.corner, ROOT);
            if (ground.exists && asked < RARITY_LIBRARIES) {
                asked += 1;
                Corners inside = Corners.from(graph.view, graph.horospheres.horosphere(ground.value).foot);
                uint here = 0;
                uint found = 0;
                while (here < MOST_CORNERS_OF_A_GROUND && inside.hasNext()) {
                    SiteFrame on = inside.ensureNext(graph.view);
                    here += 1;
                    if (graph.view.ensureRisingTag(siteOf(on), ground.value) == STACKS) {
                        found += 1;
                    }
                }
                inside.release();
                over += here;
                shafts += found;
                if (found > 0) {
                    shafted += 1;
                }
            }
        }
    }
    corners.release();
    world.claim(Topic.structures, "What makes the library's end hard to come across is finding a library: few corners of the ground by the start hold one, while every library searched has a shaft down into its stacks.", asked == RARITY_LIBRARIES && libraries * 27 < looked && shafted == asked,Measure.of("corners of ground", looked), Measure.of("libraries", libraries), Measure.of("corners until the first", nearest), Measure.of("libraries searched", asked), Measure.of("corners on them", over), Measure.of("shafts", shafts), Measure.of("libraries with a shaft", shafted));
}
