module app.scripts.waysin;

import app.script : Script;
import app.scripts.claims : Measure, Topic, claim;
import walk = app.scripts.walk;
import base.maybe : Maybe;
import base.units : Length;
import client.growing : probeWorldPort;
import client.hosting : ensureRisingTag, probeRelief;
import client.sights : Corners;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.horospheres : ROOT;
import common.worldgen.structure : SiteFrame, rootSite, siteOf, turnSite;
import contract.material : Material;
import contract.site : Turn;
import plugins.caves.tables : ADIT_RELIEF, MOUTH_LOW;
import plugins.turtle.turtle : WELL_HIGHEST, WELL_LOWEST;

enum uint WAYS_LOOKED = 800;
enum float GULLY_LOOKED = 2;
enum float ADIT_LOOKED = 2;
enum uint WALKED_PER_WELL = 4;

struct WaysIn {
    uint gullies;
    uint tunnels;
    uint wells;
}

bool isOpenAbove(ref Script world, SiteFrame site, float height) {
    Graph* graph = &world.game.world.graph;
    Position at = walk.columnPosition(world, graph.view.turnSite(site, Turn.pitchUp), 0.5f, 0.5f, height);
    world.game.generateWithin(at, Length(0));
    return walk.generatedAt(world, at) == Maybe!Material.of(Material.none);
}

WaysIn waysInNearStart(ref Script world) {
    Graph* graph = &world.game.world.graph;
    Corners corners = Corners.from(graph.view, rootSite(graph.anchorSlot));
    WaysIn found;
    uint looked = 0;
    while (looked < WAYS_LOOKED && corners.hasNext()) {
        SiteFrame site = corners.ensureNext(graph.view);
        float relief = cast(float) graph.view.probeRelief(siteOf(site), ROOT);
        looked += 1;
        if ((*graph).probeWorldPort(siteOf(site))) {
            if (relief > WELL_LOWEST && relief < WELL_HIGHEST) {
                found.wells += 1;
            }
        } else if (!graph.view.ensureRisingTag(siteOf(site), ROOT).exists) {
            if (relief >= ADIT_RELIEF) {
                if (isOpenAbove(world, site, ADIT_LOOKED)) {
                    found.tunnels += 1;
                }
            } else if (relief > MOUTH_LOW && isOpenAbove(world, site, relief - GULLY_LOOKED)) {
                found.gullies += 1;
            }
        }
    }
    corners.release();
    return found;
}

void mostlyWalked(ref Script world) {
    world.defaultWorld();
    WaysIn found = waysInNearStart(world);
    world.claim(Topic.structures, "Most ways down from the wild ground are cave entrances a body walks into, a slot in the ground or a tunnel in a slope, and stair wells are rare.", found.gullies > 0 && found.tunnels > 0 && found.gullies + found.tunnels >= WALKED_PER_WELL * found.wells, Measure.of("ground vertices looked at", WAYS_LOOKED), Measure.of("slots", found.gullies), Measure.of("tunnels", found.tunnels), Measure.of("stair wells", found.wells));
}
