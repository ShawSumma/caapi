module plugins.game.roles;

import common.content.graph : ContentGraph;
import common.material : MATERIAL_KIND, MaterialSet, including, materialOfNode;
import plugins.api.api : Material;
import plugins.api.content : Content;
import plugins.crafting.items : Item, placedBlock;
import plugins.crafting.roles : FILLS, ROLE_KIND, fillerOf;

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
__gshared Item tagReaderItem;
__gshared Item airCellItem;
__gshared Item votiveItem;
__gshared MaterialSet altarBlocks;

enum string TAG_READER_ROLE = "game:tag-reader-role";
enum string AIR_CELL_ROLE = "game:air-cell-role";

enum string AIR_BOARD_ROLE = "game:air-board-role";
enum string STACK_CONSOLE_ROLE = "game:stack-console-role";
enum string ALTAR_ROLE = "game:altar-role";
enum string VOTIVE_ROLE = "game:votive-role";
enum string CLOCKWORK_ROLE = "game:clockwork-role";

__gshared Item clockworkItem;

MaterialSet blocksFilling(ref ContentGraph graph, const(char)[] role) {
    MaterialSet filling;
    foreach (edge; graph.edgesTo(graph.nodeNamed(role).value)) {
        uint from = graph.edges.ptr[edge].from;
        if (graph.isEdgeKind(edge, FILLS) && graph.isKind(from, MATERIAL_KIND)) {
            filling = filling.including(graph.materialOfNode(from));
        }
    }
    return filling;
}

void defineRoles(const(Content)* content) {
    content.node(content, ROLE_KIND, TAG_READER_ROLE);
    content.node(content, ROLE_KIND, AIR_CELL_ROLE);
    content.node(content, ROLE_KIND, AIR_BOARD_ROLE);
    content.node(content, ROLE_KIND, STACK_CONSOLE_ROLE);
    content.node(content, ROLE_KIND, GLIDER_ROLE);
    content.node(content, ROLE_KIND, BEACON_ROLE);
    content.node(content, ROLE_KIND, LENS_ROLE);
    content.node(content, ROLE_KIND, SPOOL_ROLE);
    content.node(content, ROLE_KIND, SPOOL_EDITOR_ROLE);
    content.node(content, ROLE_KIND, MOTION_STRIP_ROLE);
    content.node(content, ROLE_KIND, COLLATING_DESK_ROLE);
    content.node(content, ROLE_KIND, CHISEL_ROLE);
    content.node(content, ROLE_KIND, ALTAR_ROLE);
    content.node(content, ROLE_KIND, VOTIVE_ROLE);
    content.node(content, ROLE_KIND, CLOCKWORK_ROLE);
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
    tagReaderItem = fillerOf(graph, TAG_READER_ROLE);
    airCellItem = fillerOf(graph, AIR_CELL_ROLE);
    votiveItem = fillerOf(graph, VOTIVE_ROLE);
    clockworkItem = fillerOf(graph, CLOCKWORK_ROLE);
    altarBlocks = blocksFilling(graph, ALTAR_ROLE);
}
