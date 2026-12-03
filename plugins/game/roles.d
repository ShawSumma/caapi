module plugins.game.roles;

import common.content.graph : ContentGraph;
import plugins.api.api : Material;
import plugins.api.content : Content;
import plugins.crafting.crafting : Upgrade;
import plugins.crafting.items : Item, placedBlock;
import plugins.crafting.roles : ROLE_KIND, fillerOf;

enum string BEACON_ROLE = "game:beacon-role";
enum string LENS_ROLE = "game:lens-role";
enum string SPOOL_ROLE = "game:spool-role";
enum string SPOOL_EDITOR_ROLE = "game:spool-editor-role";
enum string MOTION_STRIP_ROLE = "game:motion-strip-role";
enum string COLLATING_DESK_ROLE = "game:collating-desk-role";
enum string CHISEL_ROLE = "game:chisel-role";
enum string GLIDER_ROLE = "game:glider-role";

__gshared Material beaconBlock;
__gshared Item lensItem;
__gshared Item spoolItem;
__gshared Material spoolEditorBlock;
__gshared Material collatingDeskBlock;
__gshared Item gliderItem;
__gshared Item motionStripItem;
__gshared Item chiselItem;
__gshared Upgrade tagReaderUpgrade;
__gshared Upgrade airCellUpgrade;

enum string TAG_READER_UPGRADE = "game:tag-reader";
enum string AIR_CELL_UPGRADE = "game:air-cell";

void defineRoles(const(Content)* content) {
    content.node(content, ROLE_KIND, GLIDER_ROLE);
    content.node(content, ROLE_KIND, BEACON_ROLE);
    content.node(content, ROLE_KIND, LENS_ROLE);
    content.node(content, ROLE_KIND, SPOOL_ROLE);
    content.node(content, ROLE_KIND, SPOOL_EDITOR_ROLE);
    content.node(content, ROLE_KIND, MOTION_STRIP_ROLE);
    content.node(content, ROLE_KIND, COLLATING_DESK_ROLE);
    content.node(content, ROLE_KIND, CHISEL_ROLE);
}

void buildRoles(ref ContentGraph graph) {
    beaconBlock = placedBlock(fillerOf(graph, BEACON_ROLE));
    lensItem = fillerOf(graph, LENS_ROLE);
    spoolItem = fillerOf(graph, SPOOL_ROLE);
    spoolEditorBlock = placedBlock(fillerOf(graph, SPOOL_EDITOR_ROLE));
    collatingDeskBlock = placedBlock(fillerOf(graph, COLLATING_DESK_ROLE));
    motionStripItem = fillerOf(graph, MOTION_STRIP_ROLE);
    chiselItem = fillerOf(graph, CHISEL_ROLE);
    gliderItem = fillerOf(graph, GLIDER_ROLE);
    tagReaderUpgrade = Upgrade(cast(ubyte) graph.ordinalOf(graph.nodeNamed(TAG_READER_UPGRADE).value));
    airCellUpgrade = Upgrade(cast(ubyte) graph.ordinalOf(graph.nodeNamed(AIR_CELL_UPGRADE).value));
}
