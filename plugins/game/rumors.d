module plugins.game.rumors;

import base.hashmap : FIBONACCI_MULTIPLIER;
import base.maybe : Maybe;
import base.splitmix : SplitMix;
import common.node : ChunkId;
import contract.material : Material;
import plugins.crafting.crafting : Insight, InsightRule, Trigger;
import plugins.crafting.inventory : isAmong;
import plugins.crafting.items : Item, itemOf;
import plugins.game.game : Game;

enum ulong RUMOR_SALT = 0x52_554D_4F52;
enum uint CORNER_SHIFT = 32;

bool isReadIn(const(InsightRule)[] insights, uint insight, Item item) {
    return insights[insight].trigger == Trigger.read && item.isAmong(insights[insight].noticed);
}

uint rumorsIn(const(InsightRule)[] insights, Item item) {
    uint count = 0;
    foreach (index; 0 .. insights.length) {
        if (insights.isReadIn(cast(uint) index, item)) {
            count += 1;
        }
    }
    return count;
}

Maybe!Insight rumorAt(ref const Game game, Material held, ChunkId chunk, uint cell) {
    const(InsightRule)[] insights = game.crafting.insights.slice();
    Item item = itemOf(held);
    uint count = insights.rumorsIn(item);
    if (count == 0) {
        return Maybe!Insight.init;
    } else {
        ulong place = (cast(ulong) chunk.corner << CORNER_SHIFT) | cell;
        ulong left = SplitMix(chunk.node.spice() ^ RUMOR_SALT ^ ((place + 1) * FIBONACCI_MULTIPLIER)).next() % count;
        uint index = 0;
        while (!(insights.isReadIn(index, item) && left == 0)) {
            if (insights.isReadIn(index, item)) {
                left -= 1;
            }
            index += 1;
        }
        return Maybe!Insight.of(Insight(cast(ubyte) index));
    }
}
