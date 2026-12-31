module plugins.tags.tags;

import base.array : Array;
import base.hashmap : FIBONACCI_MULTIPLIER;
import base.maybe : Maybe;
import base.splitmix : SplitMix;
import base.stdio : printed;
import base.units : Time;
import common.edits : ChunkEdits;
import common.material : Material;
import plugins.crafting.facts : Facts;
import plugins.mining.around : BlockSpot;
import plugins.screens.names : NAME_CAPACITY, spanText;
import plugins.screens.naming : Label;
import plugins.session.game : Game;
import plugins.session.save : Reader, Section, Writer;

enum uint MOST_PLACINGS = 1 << 20;
enum uint TAG_CAPACITY = 128;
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

void buildTags(ref const Facts facts, ref Array!Laying layings) {
    foreach (ref block; facts.blocks.slice()) {
        layings.append(block.laying);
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
    char[NAME_CAPACITY] spanned;
    const(char)[] at = spanText(tag.placing.when, spanned[]);
    final switch (tag.origin) {
        case Origin.asMade:
            return printed(buffer, "This block has always been here.");
        case Origin.changed:
            return printed(buffer, "This block was changed, but nobody placed it.");
        case Origin.laid:
            return printed(buffer, "Placed by %.*s, %.0f years before you came.", cast(int) tag.who.length, tag.who.ptr, cast(double) tag.years);
        case Origin.placed:
            if (tag.placing.by.clone == PLACED_BY_YOU) {
                return printed(buffer, "Placed by you, %.*s into this world.", cast(int) at.length, at.ptr);
            } else if (tag.placing.by.name.length > 0) {
                return printed(buffer, "Placed by your clone %.*s, %.*s into this world.", cast(int) tag.placing.by.name.length, tag.placing.by.name.text.ptr, cast(int) at.length, at.ptr);
            } else {
                return printed(buffer, "Placed by clone %u, %.*s into this world.", tag.placing.by.clone, cast(int) at.length, at.ptr);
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

void readTags(ref Game game, const(ubyte)[] bytes) {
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

immutable Section TAGS = Section(&writeTags, &readTags);
