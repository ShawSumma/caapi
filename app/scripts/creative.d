module app.scripts.creative;

import app.script : Script, degrees, materialNamed, named;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.tests : SCREEN_SIZES, measureFit;
import walk = app.scripts.walk;
import base.maybe : Maybe;
import base.numbers : higherOf;
import base.stdio : printed;
import client.sights : Arrival, Corners, MOST_CORNERS_OF_A_GROUND, arrivalsOf, sightAt, sightCount;
import common.graph : Graph;
import common.raycast.graph : GraphCastHit;
import client.hosting : ensureRisingTag;
import common.worldgen.horospheres : HorosphereId, ROOT, ensureHorosphereOver;
import common.worldgen.structure : SiteFrame, rootSite, siteOf;
import contract.flags : Flags;
import contract.material : Material;
import contract.tags : KindTag, tagNamed;
import plugins.crafting.inventory : Inventory;
import plugins.crafting.items : ItemKind, itemOf;
import plugins.game.bindings : Rules;
import plugins.game.finding : goToSight, visitOf;
import plugins.game.ui : Screen;
import plugins.game.hud : Hud;
import plugins.game.input : Controls;
import plugins.game.keys : KeyStroke;
import plugins.game.landing : nearestGroundTag;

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
        world.game.world.setVoxel(hit.value.chunk, hit.value.voxelCoords, world.game.materialNamed("game:lever-on"));
        world.step();
        controls.keyDown(world.game, PICK_KEY, KeyStroke.first);
        bool rested = world.game.inventory.held() == world.game.named("game:lever");
        world.claim(Topic.blocks, "In creative the middle mouse button puts the block that is looked at in the hand, once however often it is pressed, and a block in a state gives the block it rests as.", picked && stacks == 1 && rested, Measure.of("stacks after picking twice", stacks), Measure.of("a lever that is on gave a lever", cast(int) rested));
        world.game.rules = Rules.survival;
        world.game.inventory = Inventory.init;
        controls.keyDown(world.game, PICK_KEY, KeyStroke.first);
        world.claim(Topic.blocks, "In survival the middle mouse button gives no block.", world.game.inventory.held().kind == ItemKind.nothing, Measure.of("blocks held", world.game.inventory.slots[0].count));
    }
}

enum uint LEAST_SIGHTS = 27;
enum size_t SIGHT_REPORT_CAPACITY = 900;

struct Evidence {
    string title;
    string block;
}

immutable Evidence[5] SIGHT_EVIDENCE = [Evidence("a buried bunker", "game:sieve"), Evidence("a buried lab", "pharmacology:lab"), Evidence("a crystal geode", "worlds:crystal"), Evidence("a ruin on bottom rock", "worlds:crystal"), Evidence("a watchtower", "worlds:watch-lamp")];

bool hasEvidence(ref Script world, const(char)[] title) {
    size_t index = 0;
    while (index < SIGHT_EVIDENCE.length && SIGHT_EVIDENCE[index].title != title) {
        index += 1;
    }
    return index == SIGHT_EVIDENCE.length || walk.nearestAround(world, world.game.characterState.position, world.game.materialNamed(SIGHT_EVIDENCE[index].block)).exists;
}

const(char)* sightShortfall(ref Script world, uint index, Arrival arrival) {
    const(char)[] title = sightAt(world.game.world.graph, index).title;
    if (!goToSight(world.game, index, arrival)) {
        return "found nothing";
    } else if (world.game.isBodyInside(world.game.character.solid)) {
        return "left the body inside rock";
    } else if (arrival == Arrival.upon && nearestGroundTag(world.game) != sightAt(world.game.world.graph, index).ground) {
        return "arrived over another ground";
    } else if (arrival == Arrival.below && !walk.nearestAround(world, world.game.characterState.position, world.game.materialNamed("game:collating-desk")).exists) {
        return "has no collating desk near";
    } else if (arrival == Arrival.beside && !hasEvidence(world, title)) {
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
    uint longest = 0;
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
                    longest = higherOf(longest, visitOf(world.game, index).corners);
                } else {
                    written += printed(report[written .. $], "; %.*s (way %u) %s", cast(int) title.length, title.ptr, each, short_).length;
                }
            }
        }
    }
    world.check(written == 0, "%.*s", cast(int) written, report.ptr);
    world.claim(Topic.navigation, "In creative every place, structure and kind of ground the default world declares can be gone to from the map, and the body arrives in the open.", declared >= LEAST_SIGHTS && reached == wanted, Measure.of("sights declared", declared), Measure.of("ways to go", wanted), Measure.of("arrived", reached), Measure.of("most corners searched", longest));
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

enum uint RARITY_CORNERS = 2187;
enum uint RARITY_LIBRARIES = 9;

void libraryRarity(ref Script world) {
    world.defaultWorld();
    Graph* graph = &world.game.world.graph;
    KindTag library = KindTag.of(tagNamed("library:library"));
    KindTag stacks = KindTag.of(tagNamed("library:stacks"));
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
        if (graph.view.ensureRisingTag(siteOf(corner), ROOT) == library) {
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
                    if (graph.view.ensureRisingTag(siteOf(on), ground.value) == stacks) {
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
