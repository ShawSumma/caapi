module plugins.game.roles;

import common.content.graph : ContentGraph;
import plugins.api.api : Material;
import plugins.api.content : Content;
import plugins.crafting.items : Item, placedBlock;
import plugins.crafting.roles : ROLE_KIND, fillerOf;

enum string BEACON_ROLE = "game:beacon-role";
enum string LENS_ROLE = "game:lens-role";
enum string SPOOL_ROLE = "game:spool-role";

__gshared Material beaconBlock;
__gshared Item lensItem;
__gshared Item spoolItem;

void defineRoles(const(Content)* content) {
    content.node(content, ROLE_KIND, BEACON_ROLE);
    content.node(content, ROLE_KIND, LENS_ROLE);
    content.node(content, ROLE_KIND, SPOOL_ROLE);
}

void buildRoles(ref ContentGraph graph) {
    beaconBlock = placedBlock(fillerOf(graph, BEACON_ROLE));
    lensItem = fillerOf(graph, LENS_ROLE);
    spoolItem = fillerOf(graph, SPOOL_ROLE);
}
