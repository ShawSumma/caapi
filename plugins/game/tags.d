module plugins.game.tags;

import core.stdc.math : floorf;
import base.array : Array;
import base.hashmap : FIBONACCI_MULTIPLIER;
import base.maybe : Maybe;
import base.splitmix : SplitMix;
import base.stdio : printed;
import base.units : Time;
import common.content.graph : ContentGraph;
import common.edits : ChunkEdits;
import common.material : MATERIAL_KIND;
import contract.content : ContentRef, Holder;
import contract.material : Material;
import plugins.game.around : BlockSpot;
import plugins.game.game : Game;
import plugins.game.naming : Label;
import plugins.game.save : Reader, Remap, Section, Writer;

enum string TAGS_SECTION = "game:tags";
enum uint MOST_PLACINGS = 1 << 20;
enum uint TAG_CAPACITY = 128;
enum uint TAG_SECONDS_IN_A_MINUTE = 60;
enum uint PLACED_BY_YOU = 0;
enum uint TAG_CORNER_SHIFT = 32;
enum ulong LAID_SALT = 0x4C_4149_44;

struct Placer {
    uint clone = PLACED_BY_YOU;
    Label name;
}

struct Placing {
    BlockSpot at;
    Time when;
    Placer by;
}

enum Origin : ubyte {
    asMade,
    changed,
    placed,
    laid,
}

struct Tag {
    Origin origin;
    Placing placing;
    const(char)[] who;
    float years = 0;
}

struct Laying {
    const(char)[] who;
    float years = 0;
    float over = 0;
}

void buildTags(ref ContentGraph graph, ref Array!Laying layings) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            ContentRef at = ContentRef(node, Holder.node);
            layings.append(Laying(graph.textAt(at, "laid-by"), cast(float) graph.number(at, "laid-years"), cast(float) graph.number(at, "laid-over")));
        }
    }
}

float yearsAt(Laying laying, BlockSpot at) {
    ulong place = (cast(ulong) at.chunk.corner << TAG_CORNER_SHIFT) | at.cell;
    return laying.years - laying.over * SplitMix(at.chunk.node.spice() ^ LAID_SALT ^ ((place + 1) * FIBONACCI_MULTIPLIER)).roll();
}

Tag madeTag(ref const Game game, BlockSpot at) {
    Maybe!Material material = game.materialAt(at.chunk, at.cell);
    if (material.exists && game.tables.layings.ptr[material.value.id].who.length > 0) {
        Laying laying = game.tables.layings.ptr[material.value.id];
        return Tag(Origin.laid, Placing.init, laying.who, yearsAt(laying, at));
    } else {
        return Tag(Origin.asMade);
    }
}

void keepPlacing(ref Game game, BlockSpot at, Placer by) {
    Placing made = Placing(at, game.time, by);
    uint* found = game.placingOf.find(at);
    if (found !is null) {
        game.placings.ptr[*found] = made;
    } else if (game.placings.length < MOST_PLACINGS) {
        game.placingOf.insert(at, cast(uint) game.placings.length);
        game.placings.append(made);
    }
}

bool isEdited(ref const Game game, BlockSpot at) {
    const(ChunkEdits)* edits = game.world.graph.edits.editsOf(at.chunk);
    if (edits is null) {
        return false;
    } else {
        size_t index = 0;
        while (index < edits.cells.length && edits.cells.ptr[index].cell != at.cell) {
            index += 1;
        }
        return index < edits.cells.length;
    }
}

Tag tagOf(ref const Game game, BlockSpot at) {
    const(uint)* found = game.placingOf.find(at);
    if (found !is null) {
        return Tag(Origin.placed, game.placings.ptr[*found]);
    } else if (isEdited(game, at)) {
        return Tag(Origin.changed);
    } else {
        return madeTag(game, at);
    }
}

const(char)[] tagText(Tag tag, char[] buffer) {
    final switch (tag.origin) {
        case Origin.asMade:
            return printed(buffer, "tag: part of the place as it was made");
        case Origin.changed:
            return printed(buffer, "tag: changed since the place was made, and nobody set it down");
        case Origin.laid:
            return printed(buffer, "tag: set down by %.*s, %.0f years before you came", cast(int) tag.who.length, tag.who.ptr, cast(double) tag.years);
        case Origin.placed:
            uint seconds = cast(uint) floorf(tag.placing.when.value);
            if (tag.placing.by.clone == PLACED_BY_YOU) {
                return printed(buffer, "tag: set down by you at %u:%02u", seconds / TAG_SECONDS_IN_A_MINUTE, seconds % TAG_SECONDS_IN_A_MINUTE);
            } else if (tag.placing.by.name.length > 0) {
                return printed(buffer, "tag: set down by your clone %.*s at %u:%02u", cast(int) tag.placing.by.name.length, tag.placing.by.name.text.ptr, seconds / TAG_SECONDS_IN_A_MINUTE, seconds % TAG_SECONDS_IN_A_MINUTE);
            } else {
                return printed(buffer, "tag: set down by clone %u at %u:%02u", tag.placing.by.clone, seconds / TAG_SECONDS_IN_A_MINUTE, seconds % TAG_SECONDS_IN_A_MINUTE);
            }
    }
}

void forgetPlacings(ref Game game) {
    game.placings.clear();
    game.placingOf.clear();
}

void writeTags(ref const Game game, ref Writer writer) {
    uint count = cast(uint) game.placings.length;
    writer.put(count);
    writer.putAll(game.placings.slice());
}

void readTags(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count) && count <= MOST_PLACINGS;
    uint taken = 0;
    while (whole && taken < count) {
        Placing placing;
        whole = reader.take(placing);
        if (whole) {
            game.placingOf.insert(placing.at, cast(uint) game.placings.length);
            game.placings.append(placing);
        }
        taken += 1;
    }
}

immutable Section TAGS = Section(TAGS_SECTION, &writeTags, &readTags);
