module plugins.game.roles;

import common.content.graph : ContentGraph;
import common.material : MATERIAL_KIND, MaterialSet, including, materialOfNode;
import contract.content : Content;
import contract.material : Material;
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
enum string TAG_READER_ROLE = "game:tag-reader-role";
enum string AIR_CELL_ROLE = "game:air-cell-role";
enum string AIR_BOARD_ROLE = "game:air-board-role";
enum string STACK_CONSOLE_ROLE = "game:stack-console-role";
enum string ALTAR_ROLE = "game:altar-role";
enum string VOTIVE_ROLE = "game:votive-role";
enum string CLOCKWORK_ROLE = "game:clockwork-role";

struct Roles {
    Material beaconBlock;
    Material spoolEditorBlock;
    Material collatingDeskBlock;
    Item lensItem;
    Item spoolItem;
    Item gliderItem;
    Item motionStripItem;
    Item chiselItem;
    Item tagReaderItem;
    Item airCellItem;
    Item votiveItem;
    Item clockworkItem;
    MaterialSet altarBlocks;
}

immutable string[15] ROLE_NAMES = [TAG_READER_ROLE, AIR_CELL_ROLE, GLIDER_ROLE, LENS_ROLE, SPOOL_ROLE, MOTION_STRIP_ROLE, CHISEL_ROLE, VOTIVE_ROLE, CLOCKWORK_ROLE, BEACON_ROLE, SPOOL_EDITOR_ROLE, COLLATING_DESK_ROLE, AIR_BOARD_ROLE, STACK_CONSOLE_ROLE, ALTAR_ROLE];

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
    foreach (name; ROLE_NAMES) {
        content.node(content, ROLE_KIND, name);
    }
}

void buildRoles(ref ContentGraph graph, ref Roles made) {
    made.beaconBlock = placedBlock(fillerOf(graph, BEACON_ROLE));
    made.spoolEditorBlock = placedBlock(fillerOf(graph, SPOOL_EDITOR_ROLE));
    made.collatingDeskBlock = placedBlock(fillerOf(graph, COLLATING_DESK_ROLE));
    made.lensItem = fillerOf(graph, LENS_ROLE);
    made.spoolItem = fillerOf(graph, SPOOL_ROLE);
    made.gliderItem = fillerOf(graph, GLIDER_ROLE);
    made.motionStripItem = fillerOf(graph, MOTION_STRIP_ROLE);
    made.chiselItem = fillerOf(graph, CHISEL_ROLE);
    made.tagReaderItem = fillerOf(graph, TAG_READER_ROLE);
    made.airCellItem = fillerOf(graph, AIR_CELL_ROLE);
    made.votiveItem = fillerOf(graph, VOTIVE_ROLE);
    made.clockworkItem = fillerOf(graph, CLOCKWORK_ROLE);
    made.altarBlocks = blocksFilling(graph, ALTAR_ROLE);
}
