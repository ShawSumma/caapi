module plugins.game.hud;

import core.stdc.math : asinhf, cosf, fabsf, floorf, sin, sinf, sqrt, sqrtf;
import core.stdc.string : memcpy;
import base.array : Array;
import base.clock : FrameClock, MILLISECONDS_PER_SECOND;
import base.maybe : Maybe, MaybeIndex;
import base.names : ENUM_NAMES, textFor;
import base.numbers : PI, RADIANS_PER_DEGREE, clamped, higherOf, lowerOf;
import base.splitmix : SplitMix;
import base.stdio : printed, snprintf;
import base.units : Angle, Length, Ratio, Time;
import base.vector3 : Vec3, ZERO_VECTOR, dot, magnitude, minus, plus, scaled;
import geometry.cube : Cell, DIRECTIONS;
import geometry.honeycomb : FACE_COUNT, Face, cubeToNode;
import geometry.lorentz : Mat4, Motion, Point, Vec4;
import common.node : ChunkLayout;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.material : ByteColor, families, joined, materialNames;
import common.perception : CHANNEL_COUNT, Channel, MOST_SENSES, presets;
import common.position : Position;
import common.traversal : NearbyScratch;
import common.worldgen.generation : Worldgen, WorldgenKind;
import common.worldgen.lineage : Heft, Lineage, TENTHS;
import common.worldgen.structure : nodeToNode;
import client.camera : CAMERA_FORWARD, Quaternion;
import client.drawing : HudVertex, MOST_VERTICES, Marker, MarkerLook, OPEN_CORNERS, ScreenPoint;
import client.text : AtlasGlyph, FIRST_CHARACTER, GlyphAtlas, LAST_CHARACTER, WHITE_TEXEL, emPixelsFor, texelOf;
import client.world : LocalWorld;
import plugins.api.api : Material;
import plugins.crafting.crafting : Product, Recipe, Reward, Station, recipes, stations, upgrades;
import plugins.crafting.inventory : Cycle, HOTBAR_SLOTS, Inventory, Stack;
import plugins.crafting.items : Item, ItemKind, colorOf, contentNameOf, itemOf;
import plugins.game.air : airAround, airBoards, isAirBoard, isUnlit;
import plugins.game.areas : AREA_TOAST, Finding, Toast, hasUnseen, pathText;
import plugins.game.around : BlockSearch, BlockSpot, blocksWithin, coordsOfBlock;
import plugins.game.figure : FIGURE_TALL, FigureVoxel, visitFigure;
import plugins.game.chipping : isChippable;
import plugins.game.roles : chiselItem;
import plugins.game.bindings : Action, Rules;
import plugins.game.config : ClientConfig;
import plugins.game.clones : Clone, Taping, cloneIndexOf, figureTurn;
import plugins.game.game : AimKind, BeaconSighting, CraftKind, Crafting, Game, MARK_REACH, MOST_NOTES, Mineable, NOTE_SECONDS, Note, NoteKind, Screen, USABLES, UiAction, craftStationOf, isUsable, requiredTierOf, timeOf, toolFor, usableOf;
import plugins.game.guide : buildGoalPanel;
import plugins.game.icons : DRAWINGS, Drawing, ICON_SIDE, iconOf;
import plugins.game.input : Controls, keyLabel;
import plugins.game.journal : hasJournalNews;
import plugins.game.mining : materialTitles;
import plugins.game.pipes : Parcel, shareMoved, spotBeside;
import plugins.game.screens : buildScreen, isOverWorld;
import plugins.game.signals : isSignalBlock, signalText;
import plugins.game.switching : isCard;
import plugins.game.turning : isSprung, isTurnable, turnedInto;
import plugins.game.weighing : isWeighing, weightText;

enum uint GROWTH_STEPS = 5;
enum float SENSE_BLOCKS = 12;
enum float PART_SHARE = 0.4f;
enum size_t MOST_DISK_NODES = 1 << 14;
enum uint QUAD_VERTICES = 6;
enum uint CIRCLE_SEGMENTS = 48;
enum uint BASE_HEIGHT = 360;
enum float MARGIN = 8;
enum float TEXT_PADDING = 3;
enum float COLUMN_SHARE = 0.5f;
enum float BAR_SHARE = 0.2f;
enum float HOTBAR_SHARE = 0.07f;
enum float BEACON_NEEDLE_SHARE = 0.7f;
enum uint EFFECT_COLUMNS = 18;
enum float SWATCH_INSET_SHARE = 0.15f;
enum float DROPPED_SHARE = 0.4f;
enum float PARCEL_SHARE = 0.5f;
enum char ICON_INK = '#';
enum float ICON_SHARE = 0.85f;
enum float ICON_EDGE_SHADE = 0.3f;
enum size_t COUNT_LABEL_CAPACITY = 12;
enum float BAR_BACK_SHARE = 0.25f;
enum size_t LINE_CAPACITY = 128;
enum uint MOST_NOTE_LINES = 3;
enum size_t NAME_CAPACITY = 32;
enum float DISK_SHARE = 0.13f;
enum float COMPASS_SHARE = 0.07f;
enum float DISK_BAND = 1.2f;
enum float DISK_FARTHEST_W = 200;
enum float NEEDLE_THICKNESS = 1.5f;
enum float LINK_THICKNESS = 0.7f;
enum float UNEXPLORED_SHARE = 0.25f;
enum float MARK_HALF = 0.03f;
enum float ROUTE_CORRIDOR = 0.06f;
enum float ROUTE_DOT = 2;
enum float PLACE_DOT = 1.5f;
enum float FIXTURE_DOT = 1.5f;
enum double STATUS_INTERVAL_SECONDS = 1.0;
enum size_t STATUS_CAPACITY = 256;
enum Time NOTE_FADE = Time(1);
enum float MINING_RING_SHARE = 0.03f;
enum float EFFECT_SHOWN = 0.05f;
enum float EFFECT_FULL = 1;
enum string SENSING = "sensing";
enum uint STRIP_CELLS = 16;
enum uint NIBBLES_PER_SEED_SHOWN = 4;
enum uint LETTER_COLOR_MULTIPLIER = 0x9E3779B1;
enum uint MARK_COLOR_FLOOR = 60;
enum uint MARK_COLOR_MASK = 0x7F;
enum float BUNDLE_BAND_SHARE = 0.5f;
enum uint WHITE = rgba(255, 255, 255, 255);
enum uint BLACK = rgba(0, 0, 0, 255);
enum uint PANEL = rgba(12, 16, 26, 190);
enum uint SOLID = rgba(18, 22, 32, 245);
enum uint RAISED = rgba(48, 56, 74, 235);
enum uint HOVERED = rgba(78, 90, 118, 245);
enum uint RIM = rgba(225, 225, 215, 210);
enum uint GOLD = rgba(255, 205, 90, 255);
enum uint CYAN = rgba(120, 225, 255, 255);
enum uint RED = rgba(240, 110, 90, 255);
enum uint TRASH = rgba(150, 36, 30, 245);
enum uint DIM = rgba(170, 175, 185, 255);
enum uint ROUTE_COLOR = rgba(150, 240, 140, 255);
enum uint COLD = rgba(205, 232, 255, 120);
enum float COLD_SHARE = 0.09f;
enum uint COLD_BANDS = 24;
enum float STRAY_SLACK = 1.5f;
enum string VOWELS = "aeiouAEIOU";
enum Angle MOST_MARKER_ANGLE = Angle(cast(float)(5 * RADIANS_PER_DEGREE));

struct FigureMarkers {
    Array!Marker* markers;
    Mat4!float standing;
    float voxel;
    float halfHeight;

    void visitVoxel(FigureVoxel made) {
        Vec3!float low = Vec3!float(made.at.x * voxel, made.at.y * voxel - halfHeight, made.at.z * voxel);
        Vec3!float high = Vec3!float(low.x + voxel, low.y + voxel, low.z + voxel);
        markers.append(Marker(standing, low, MarkerLook.block, high, rgba(made.tint.red, made.tint.green, made.tint.blue, 255), made.occlusion));
    }
}

struct Display {
    Ratio function(ref const Game game) busy;
    bool function(ref Hud hud, ref const Game game, ref const Controls controls, const(char)[] name) target;
    const(char)[] function(ref const Game game, ref const Stack stack, char[] buffer) strain;
    bool function(ref Hud hud, ref const Game game, Box content, Station station) station;
    void function(ref Hud hud, ref const Game game, ref Panel panel, uint slot) surroundings;
}

__gshared Array!Display displays;

uint rgba(uint r, uint g, uint b, uint a) {
    return r | (g << 8) | (b << 16) | (a << 24);
}

uint faded(uint color, float share) {
    return (color & 0x00FFFFFF) | (cast(uint)((color >> 24) * share) << 24);
}

uint shaded(uint color, float share) {
    uint red = cast(uint)((color & 0xFF) * share);
    uint green = cast(uint)(((color >> 8) & 0xFF) * share);
    uint blue = cast(uint)(((color >> 16) & 0xFF) * share);
    return rgba(red, green, blue, color >> 24);
}

uint swatchOf(Item item) {
    ByteColor color = colorOf(item);
    return rgba(color.red, color.green, color.blue, 255);
}

uint markColor(uint mixed) {
    return rgba(MARK_COLOR_FLOOR + (mixed & MARK_COLOR_MASK), MARK_COLOR_FLOOR + ((mixed >> 8) & MARK_COLOR_MASK), MARK_COLOR_FLOOR + ((mixed >> 16) & MARK_COLOR_MASK), 255);
}

uint letterColor(ushort letter) {
    return markColor(cast(uint)(letter * LETTER_COLOR_MULTIPLIER));
}

uint strainColor(Lineage genes) {
    ulong mixed = 0;
    foreach (seed; genes.seeds) {
        mixed = SplitMix(mixed ^ seed).next();
    }
    return markColor(cast(uint) mixed);
}

void geneStrip(ref Hud hud, float x, float y, float cell, Lineage genes) {
    foreach (nibble; 0 .. STRIP_CELLS) {
        ulong value = genes.seeds[nibble / NIBBLES_PER_SEED_SHOWN] >> (4 * (nibble % NIBBLES_PER_SEED_SHOWN));
        hud.rect(x + nibble * cell, y, cell - hud.scale, hud.atlas.lineHeight, letterColor(cast(ushort)(value & 0xF)));
    }
}

const(char)[] spacedName(const(char)[] name, char[] buffer) {
    size_t length = 0;
    foreach (character; name) {
        if (character >= 'A' && character <= 'Z') {
            buffer[length] = ' ';
            buffer[length + 1] = cast(char)(character - 'A' + 'a');
            length += 2;
        } else {
            buffer[length] = character;
            length += 1;
        }
    }
    return buffer[0 .. length];
}

const(char)[] materialName(Material material, char[] buffer) {
    if (materialTitles.ptr[material.id].length > 0) {
        return materialTitles.ptr[material.id];
    } else {
        return displayName(materialNames.ptr[material.id], buffer);
    }
}

const(char)[] displayName(const(char)[] name, char[] buffer) {
    size_t start = 0;
    while (start < name.length && name[start] != ':') {
        start += 1;
    }
    if (start < name.length) {
        start += 1;
    } else {
        start = 0;
    }
    size_t length = lowerOf(name.length - start, buffer.length);
    foreach (index; 0 .. length) {
        char character = name[start + index];
        if (character == '-') {
            character = ' ';
        }
        buffer[index] = character;
    }
    return buffer[0 .. length];
}

const(char)[] shownName(const(char)[] name, char[] buffer) {
    const(char)[] spaced = displayName(name, buffer);
    if (spaced.length > 0 && spaced[0] >= 'a' && spaced[0] <= 'z') {
        buffer[0] = cast(char)(spaced[0] - 'a' + 'A');
    }
    return spaced;
}

const(char)[] itemName(Item item, char[] buffer) {
    final switch (item.kind) {
        case ItemKind.nothing:
            return printed(buffer, "nothing");
        case ItemKind.block:
            return materialName(item.block, buffer);
        case ItemKind.ware:
            return displayName(contentNameOf(item), buffer);
    }
}

const(char)[] toolName(Item tool, char[] buffer) {
    if (tool.kind == ItemKind.nothing) {
        return "a tool no recipe makes";
    } else {
        char[NAME_CAPACITY] storage;
        return withArticle(itemName(tool, storage[]), buffer);
    }
}

bool isVowel(char letter) {
    size_t index = 0;
    while (index < VOWELS.length && VOWELS[index] != letter) {
        index += 1;
    }
    return index < VOWELS.length;
}

const(char)[] withArticle(const(char)[] name, char[] buffer) {
    if (name.length > 0 && isVowel(name[0])) {
        return printed(buffer, "an %.*s", cast(int) name.length, name.ptr);
    } else {
        return printed(buffer, "a %.*s", cast(int) name.length, name.ptr);
    }
}

const(char)[] stackName(ref const Game game, Stack stack, char[] buffer) {
    char[NAME_CAPACITY] storage;
    char[NAME_CAPACITY] strainStorage;
    const(char)[] name = itemName(stack.item, storage[]);
    const(char)[] strain;
    foreach (ref display; displays.slice()) {
        if (stack.strainCount > 0 && strain.length == 0) {
            strain = display.strain(game, stack, strainStorage[]);
        }
    }
    if (stack.tape.exists && game.tapes.ptr[stack.tape.value].weight.exists) {
        return printed(buffer, "%.*s with a recording made at %.1f g", cast(int) name.length, name.ptr, cast(double) game.tapes.ptr[stack.tape.value].weight.value.value);
    } else if (stack.tape.exists) {
        return printed(buffer, "%.*s with a copy of a recording, %u from the first", cast(int) name.length, name.ptr, game.tapes.ptr[stack.tape.value].copies);
    } else if (stack.strainCount > 0 && stack.bred != Heft.of(1)) {
        return printed(buffer, "%.*s bred for %.1f g", cast(int) name.length, name.ptr, cast(double)(stack.bred.tenths / TENTHS));
    } else if (stack.isBundle) {
        return printed(buffer, "%.*s, a bundle of %u kinds", cast(int) name.length, name.ptr, stack.strainCount);
    } else if (strain.length > 0) {
        return printed(buffer, "%.*s, %.*s", cast(int) name.length, name.ptr, cast(int) strain.length, strain.ptr);
    } else {
        return printed(buffer, "%.*s", cast(int) name.length, name.ptr);
    }
}

const(char)[] craftLabel(ref const Crafting crafting, char[] buffer) {
    char[NAME_CAPACITY] storage;
    final switch (crafting.kind) {
        case CraftKind.recipe:
            const(Recipe)* recipe = &recipes()[crafting.index];
            const(char)[] name = rewardTitle(recipe.made, storage[]);
            final switch (recipe.made.product) {
                case Product.item:
                    return printed(buffer, "%u %.*s", recipe.yield, cast(int) name.length, name.ptr);
                case Product.upgrade:
                    return printed(buffer, "%.*s", cast(int) name.length, name.ptr);
            }
        case CraftKind.work:
            return crafting.work.label(crafting, buffer);
    }
}

const(char)[] rewardTitle(Reward reward, char[] buffer) {
    final switch (reward.product) {
        case Product.upgrade:
            return upgrades()[reward.upgrade.id].title;
        case Product.item:
            return itemName(reward.item, buffer);
    }
}

const(char)[] craftWait(ref const Game game, ref const Crafting crafting, const(char)[] name, char[] buffer) {
    Station station = craftStationOf(crafting);
    char[NAME_CAPACITY] place;
    char[NAME_CAPACITY] named;
    const(char)[] where = withArticle(stationName(station, place[]), named[]);
    if (!game.isStationReady(station)) {
        return printed(buffer, "%.*s waits for you at %.*s", cast(int) name.length, name.ptr, cast(int) where.length, where.ptr);
    } else if (isUnlit(game, station)) {
        return printed(buffer, "%.*s waits for air that will light %.*s", cast(int) name.length, name.ptr, cast(int) where.length, where.ptr);
    } else {
        return printed(buffer, "%.*s waits for the steps before it", cast(int) name.length, name.ptr);
    }
}

void craftIcon(ref Hud hud, Box box, ref const Crafting crafting, float strength) {
    if (crafting.kind == CraftKind.recipe && recipes()[crafting.index].made.product == Product.item) {
        hud.itemIcon(box, recipes()[crafting.index].made.item, strength);
    } else {
        hud.rect(box.x, box.y, box.w, box.h, faded(CYAN, strength));
    }
}

const(char)[] stationName(Station station, char[] buffer) {
    Maybe!Item block = blockItemOf(station);
    if (block.exists) {
        return itemName(block.value, buffer);
    } else {
        return printed(buffer, "hand");
    }
}

Maybe!Item blockItemOf(Station station) {
    Material block = stations()[station.id].block;
    if (block == Material.none) {
        return Maybe!Item.init;
    } else {
        return Maybe!Item.of(itemOf(block));
    }
}

const(char)[] signalTitle(const(char)[] name, const(char)[] signals, char[] buffer) {
    return printed(buffer, "%.*s: %.*s", cast(int) name.length, name.ptr, cast(int) signals.length, signals.ptr);
}

const(char)[] describe(ref const Note note, char[] buffer) {
    char[NAME_CAPACITY] storage;
    char[NAME_CAPACITY] itemStorage;
    const(char)[] name = materialName(note.material, storage[]);
    const(char)[] item = itemName(note.item, itemStorage[]);
    int length = cast(int) name.length;
    int itemLength = cast(int) item.length;
    int labelLength = cast(int) note.label.length;
    char[NAME_CAPACITY] familyStorage;
    char[LINE_CAPACITY] articled;
    final switch (note.kind) {
        case NoteKind.revealed:
            const(char)[] appearing = displayName(families.ptr[note.family].name, familyStorage[]);
            return printed(buffer, "%.*s blocks appear", cast(int) appearing.length, appearing.ptr);
        case NoteKind.faded:
            const(char)[] fading = displayName(families.ptr[note.family].name, familyStorage[]);
            return printed(buffer, "%.*s blocks fade", cast(int) fading.length, fading.ptr);
        case NoteKind.inventoryFull:
            return printed(buffer, "inventory full, lost %.0f %.*s", cast(double) note.amount, itemLength, item.ptr);
        case NoteKind.crafted:
            return printed(buffer, "+%.0f %.*s", cast(double) note.amount, itemLength, item.ptr);
        case NoteKind.upgraded:
            const(char)[] upgrade = withArticle(note.label, articled[]);
            return printed(buffer, "you now have %.*s", cast(int) upgrade.length, upgrade.ptr);
        case NoteKind.missingIngredients:
            const(char)[] missing = displayName(note.label, familyStorage[]);
            return printed(buffer, "need %.0f more %.*s", cast(double) note.amount, cast(int) missing.length, missing.ptr);
        case NoteKind.needsTier:
            const(char)[] tool = toolName(note.item, itemStorage[]);
            return printed(buffer, "%.*s needs %.*s equipped", length, name.ptr, cast(int) tool.length, tool.ptr);
        case NoteKind.upgradeQueued:
            return printed(buffer, "the %.*s is already yours or queued", labelLength, note.label.ptr);
        case NoteKind.learned:
            return printed(buffer, "noticed: %.*s (journal)", labelLength, note.label.ptr);
        case NoteKind.written:
            return note.written();
        case NoteKind.told:
            return printed(buffer, "%.*s", labelLength, note.label.ptr);
        case NoteKind.marked:
            return printed(buffer, "marked this place, mark %.0f", cast(double) note.amount);
        case NoteKind.unmarked:
            return printed(buffer, "took away mark %.0f", cast(double) note.amount);
        case NoteKind.marksFull:
            return printed(buffer, "%.0f marks is all you can keep; stand on one and unmark it", cast(double) note.amount);
        case NoteKind.recording:
            return printed(buffer, "recording a clone");
        case NoteKind.cloned:
            return printed(buffer, "clone %.0f set going; it has the tools you used, so give it what it should place", cast(double) note.amount);
        case NoteKind.lacksTool:
            const(char)[] used = withArticle(item, articled[]);
            return printed(buffer, "clone %.0f used %.*s, and you have none to give it", cast(double) note.amount, cast(int) used.length, used.ptr);
        case NoteKind.spooled:
            return printed(buffer, "recorded onto a spool; set it down to start a clone there");
        case NoteKind.cloneDeleted:
            return printed(buffer, "clone %.0f deleted", cast(double) note.amount);
        case NoteKind.needsLens:
            return printed(buffer, "a lens would carry you to what you zoomed in on");
        case NoteKind.reached:
            return printed(buffer, "reached: %.*s (journal)", labelLength, note.label.ptr);
        case NoteKind.worldMissing:
            return printed(buffer, "that save's world is in no plugin that is loaded");
        case NoteKind.leading:
            if (note.code == 0) {
                return printed(buffer, "the route is off");
            } else if (note.amount == 0) {
                return printed(buffer, "the map leads to where you started");
            } else {
                return printed(buffer, "the map leads to mark %.0f", cast(double) note.amount);
            }
    }
}

struct Effect {
    float share;
    string label;
    MaybeIndex!uint family;
}

immutable string[2][CHANNEL_COUNT] EFFECT_WORDS = [
    Channel.walkSpeed: ["faster", "slower"],
    Channel.gravity: ["heavier", "lighter"],
    Channel.jumpHeight: ["higher jumps", "lower jumps"],
    Channel.fieldOfView: ["wider view", "narrower view"],
    Channel.eyeOffset: ["outside yourself", "outside yourself"],
    Channel.warp: ["swaying", "swaying"],
    Channel.warpFrequency: ["tight ripples", "wide ripples"],
    Channel.warpSpeed: ["quick sway", "slow sway"],
    Channel.firstEyeRed: ["colors shifted", "colors shifted"],
    Channel.firstEyeGreen: ["colors shifted", "colors shifted"],
    Channel.firstEyeBlue: ["colors shifted", "colors shifted"],
    Channel.firstEyeFourth: ["colors shifted", "colors shifted"],
    Channel.firstEyeFifth: ["colors shifted", "colors shifted"],
    Channel.secondEyeRed: ["colors shifted", "colors shifted"],
    Channel.secondEyeGreen: ["colors shifted", "colors shifted"],
    Channel.secondEyeBlue: ["colors shifted", "colors shifted"],
    Channel.secondEyeFourth: ["colors shifted", "colors shifted"],
    Channel.secondEyeFifth: ["colors shifted", "colors shifted"],
    Channel.thirdEyeRed: ["colors shifted", "colors shifted"],
    Channel.thirdEyeGreen: ["colors shifted", "colors shifted"],
    Channel.thirdEyeBlue: ["colors shifted", "colors shifted"],
    Channel.thirdEyeFourth: ["colors shifted", "colors shifted"],
    Channel.thirdEyeFifth: ["colors shifted", "colors shifted"],
    Channel.afterimage: ["trails", "trails"],
    Channel.textureSharpen: ["sharp textures", "soft textures"],
    Channel.textureSharpenScale: ["broad sharpening", "fine sharpening"],
    Channel.flatten: ["flattened", "flattened"],
    Channel.shapeFrequency: ["shape tune up", "shape tune down"],
    Channel.shapeWidth: ["wide shape band", "tight shape band"],
    Channel.shapeGain: ["craggy shapes", "smoothed shapes"],
    Channel.shapeReach: ["shapes reach far", "shapes held in"],
    Channel.shapeDistance: ["shapes seen far", "shapes seen near"],
    Channel.patchFrequency: ["patch tune up", "patch tune down"],
    Channel.patchWidth: ["wide patch band", "tight patch band"],
    Channel.patchGain: ["blotchy blocks", "bleeding colors"],
    Channel.patchDistance: ["patches seen far", "patches seen near"],
    Channel.spectrumBand: ["spectrum aim up", "spectrum aim down"],
    Channel.spectrumWidth: ["wide spectrum cut", "thin spectrum cut"],
    Channel.spectrumGain: ["loud hue band", "muted hue band"],
    Channel.spectrumShift: ["hues slid up", "hues slid down"],
    Channel.grainFrequency: ["grain tune up", "grain tune down"],
    Channel.grainWidth: ["wide grain band", "tight grain band"],
    Channel.grainGain: ["gritty grain", "hushed grain"],
    Channel.grainShift: ["grain made finer", "grain made coarser"],
    Channel.cornerShading: ["deep corners", "faint corners"],
    Channel.oreSight: ["seeing ore", "seeing ore"],
    Channel.oreSightGrey: ["brighter ore sight", "darker ore sight"],
    Channel.starCount: ["more stars", "fewer stars"],
    Channel.starSize: ["bigger stars", "smaller stars"],
    Channel.soughtHueSpread: ["motley marks", "uniform marks"],
    Channel.soughtHueRate: ["flickering marks", "steady marks"],
    Channel.markRim: ["bold marks", "fine marks"],
    Channel.nightSight: ["night sight", "night blindness"],
    Channel.darkColor: ["colors in the dark", "grey in dim light"],
];

uint effectsOf(ref const Game game, Effect[] effects) {
    uint count = 0;
    foreach (index; 0 .. CHANNEL_COUNT) {
        float level = game.perception.level[index].value;
        if (fabsf(level) > EFFECT_SHOWN && count < effects.length) {
            string label = EFFECT_WORDS[index][0];
            if (level < 0) {
                label = EFFECT_WORDS[index][1];
            }
            uint same = 0;
            while (same < count && effects[same].label != label) {
                same += 1;
            }
            if (same < count) {
                effects[same].share = higherOf(effects[same].share, fabsf(level) / EFFECT_FULL);
            } else {
                effects[count] = Effect(fabsf(level) / EFFECT_FULL, label);
                count += 1;
            }
        }
    }
    foreach (index; 0 .. cast(uint) families.length) {
        float level = game.perception.reveal[index].value;
        if (fabsf(level) > EFFECT_SHOWN && count < effects.length) {
            effects[count] = Effect(fabsf(level) / EFFECT_FULL, SENSING, MaybeIndex!uint.of(index));
            count += 1;
        }
    }
    return count;
}

const(char)[] effectLabel(ref const Effect effect, char[] buffer) {
    if (effect.family.exists) {
        char[NAME_CAPACITY] storage;
        const(char)[] sensed = displayName(families.ptr[effect.family.value].name, storage[]);
        return printed(buffer, "%.*s %.*s", cast(int) effect.label.length, effect.label.ptr, cast(int) sensed.length, sensed.ptr);
    } else {
        return effect.label;
    }
}

const(char)[] placeTitle(ref const Game game, uint index, char[] buffer) {
    if (index == 0) {
        return "home";
    } else if (game.marks.ptr[index - 1].name.length > 0) {
        return printed(buffer, "%.*s", cast(int) game.marks.ptr[index - 1].name.length, game.marks.ptr[index - 1].name.text.ptr);
    } else {
        return printed(buffer, "mark %u", index);
    }
}

const(char)[] cloneTitle(ref const Clone clone, char[] buffer) {
    if (clone.name.length > 0) {
        return printed(buffer, "%.*s", cast(int) clone.name.length, clone.name.text.ptr);
    } else {
        return printed(buffer, "clone %u", clone.id);
    }
}

const(char)[] worldNameOf(ref const Worldgen worldgen) {
    final switch (worldgen.kind) {
        case WorldgenKind.plane:
            return "plane";
        case WorldgenKind.structure:
            return worldgen.structureName();
    }
}

enum MouseCapture : ubyte {
    released,
    captured,
}

enum Anchor : ubyte {
    topLeft,
    topRight,
    bottomLeft,
    bottomRight,
}

enum uint ANCHOR_COUNT = Anchor.max + 1;

bool isTop(Anchor anchor) {
    return anchor == Anchor.topLeft || anchor == Anchor.topRight;
}

bool isLeft(Anchor anchor) {
    return anchor == Anchor.topLeft || anchor == Anchor.bottomLeft;
}

Anchor facing(Anchor anchor) {
    final switch (anchor) {
        case Anchor.topLeft:
            return Anchor.bottomLeft;
        case Anchor.topRight:
            return Anchor.bottomRight;
        case Anchor.bottomLeft:
            return Anchor.topLeft;
        case Anchor.bottomRight:
            return Anchor.topRight;
    }
}

struct FrameMeter {
    double last = 0;
    float fps = 0;
    float worstFrameMs = 0;
    uint frames;

    static FrameMeter startingAt(double now) {
        FrameMeter meter;
        meter.last = now;
        return meter;
    }

    bool tick(double now, ref FrameClock clock) {
        frames += 1;
        bool refreshed = now - last >= STATUS_INTERVAL_SECONDS;
        if (refreshed) {
            fps = cast(float)(frames / (now - last));
            worstFrameMs = cast(float)(clock.worst * MILLISECONDS_PER_SECOND);
            clock.worst = 0;
            frames = 0;
            last = now;
        }
        return refreshed;
    }
}

char[STATUS_CAPACITY] statusLine(ref const Game game, MouseCapture mouse, ref const FrameMeter meter) {
    char[STATUS_CAPACITY] text;
    char[NAME_CAPACITY] named;
    const(char)[] world = shownName(worldNameOf(game.world.graph.worldgen), named[]);
    string rules = ENUM_NAMES!Rules[game.rules];
    final switch (mouse) {
        case MouseCapture.captured:
            snprintf(text.ptr, text.length, "caapi - %.*s - %.*s - Esc opens the menu - %.0f fps",cast(int) world.length, world.ptr, cast(int) rules.length, rules.ptr, cast(double) meter.fps);
            break;
        case MouseCapture.released:
            snprintf(text.ptr, text.length, "caapi - %.*s - %.*s - click to play - %.0f fps", cast(int) world.length, world.ptr, cast(int) rules.length, rules.ptr, cast(double) meter.fps);
            break;
    }
    return text;
}

struct Growth {
    Array!uint seen;
    Array!uint placeOf;
    Array!uint queue;
    uint[GROWTH_STEPS + 1] within;
    uint generation;
    MaybeIndex!uint countedSlot;
    uint countedVersion;
    uint countedEpoch;
    size_t countedNodes;

    void update(ref const LocalWorld world) {
        MaybeIndex!uint start = world.graph.slotOf(world.cameraPosition.node);
        size_t nodes = world.nearby[world.published].nodes.length;
        if (start != countedSlot || world.nearbyVersion != countedVersion || world.epoch != countedEpoch || nodes > 2 * countedNodes) {
            count(world, start.value);
            countedSlot = start;
            countedVersion = world.nearbyVersion;
            countedEpoch = world.epoch;
            countedNodes = nodes;
        }
    }

    void count(ref const LocalWorld world, uint start) {
        const(Graph)* graph = &world.graph;
        const(NearbyScratch)* nearby = &world.nearby[world.published];
        generation += 1;
        seen.resize(graph.slotCount);
        placeOf.resize(graph.slotCount);
        queue.clear();
        visit(start);
        size_t first = 0;
        foreach (step; 0 .. GROWTH_STEPS + 1) {
            within[step] = cast(uint) queue.length;
            size_t end = queue.length;
            if (step < GROWTH_STEPS) {
                foreach (index; first .. end) {
                    uint slot = queue.ptr[index];
                    foreach (face; 0 .. FACE_COUNT) {
                        MaybeIndex!uint next = graph.neighborSlot(slot, cast(Face) face);
                        if (next.exists && seen.ptr[next.value] != generation && nearby.indexOf(next.value).exists) {
                            visit(next.value);
                        }
                    }
                }
            }
            first = end;
        }
    }

    void visit(uint slot) {
        seen.ptr[slot] = generation;
        placeOf.ptr[slot] = cast(uint) queue.length;
        queue.append(slot);
    }

    bool isCounted(uint slot) const {
        return slot < seen.length && seen.ptr[slot] == generation;
    }

    void release() {
        seen.release();
        placeOf.release();
        queue.release();
    }
}

struct DiskPoint {
    ScreenPoint at;
    float share;
}

struct Panel {
    float x;
    float y;
    float row;
    float width;
    uint left;
    uint skip;
    uint cut;

    bool takes(uint rows) {
        if (skip > 0) {
            skip -= lowerOf(skip, rows);
            return false;
        } else if (cut == 0 && left >= rows) {
            return true;
        } else {
            cut += rows;
            return false;
        }
    }

    void advance() {
        y += row;
        left -= 1;
    }
}

string useVerb(Material material) {
    MaybeIndex!uint usable = usableOf(material);
    if (usable.exists) {
        return USABLES[usable.value].verb;
    } else if (isSprung(turnedInto.ptr[material.id])) {
        return "hold";
    } else {
        return "use";
    }
}

struct Box {
    float x;
    float y;
    float w;
    float h;

    bool holds(ScreenPoint point) const {
        return point.x >= x && point.x < x + w && point.y >= y && point.y < y + h;
    }
}

struct Hotspot {
    Box box;
    UiAction action;
}

enum Column : ubyte {
    first,
    second,
}

enum Pointing : ubyte {
    unknown,
    known,
}

enum uint COLUMN_COUNT = Column.max + 1;
enum uint WHEEL_ROWS = 3;

struct Scrolled {
    Box box = Box(0, 0, 0, 0);
    uint above;
    uint below;
}

struct Panning {
    Box box = Box(0, 0, 0, 0);
    ScreenPoint by = ScreenPoint(0, 0);
    Maybe!ScreenPoint grabbed;
}

struct Overruns {
    uint cuts;
    uint strays;
    char[LINE_CAPACITY] first = 0;

    void cut(const(char)[] line) {
        if (cuts == 0) {
            size_t length = lowerOf(line.length, first.length - 1);
            memcpy(first.ptr, line.ptr, length);
            first[length] = 0;
        }
        cuts += 1;
    }
}

struct Hud {
    Array!HudVertex vertices;
    Array!Marker markers;
    Array!DiskPoint disk;
    Array!Hotspot hotspots;
    Array!Box windows;
    Growth growth;
    GlyphAtlas atlas;
    float[ANCHOR_COUNT] used = 0;
    Scrolled[COLUMN_COUNT] scrolled;
    Panning panning;
    ScreenPoint cursor = ScreenPoint(0, 0);
    float width = 0;
    float height = 0;
    float scale = 1;
    Screen shownScreen;
    uint shownAdded;
    uint shownPage;
    Maybe!Item shownItem;
    Maybe!uint shownPlace;
    Pointing pointing;
    Overruns overruns;
    ClientConfig config;

    void rect(float x, float y, float w, float h, uint color) {
        quad(ScreenPoint(x, y), ScreenPoint(x + w, y), ScreenPoint(x + w, y + h), ScreenPoint(x, y + h), color);
    }

    void outline(Box box, float thickness, uint color) {
        rect(box.x, box.y, box.w, thickness, color);
        rect(box.x, box.y + box.h - thickness, box.w, thickness, color);
        rect(box.x, box.y, thickness, box.h, color);
        rect(box.x + box.w - thickness, box.y, thickness, box.h, color);
    }

    void quad(ScreenPoint a, ScreenPoint b, ScreenPoint c, ScreenPoint d, uint color) {
        texturedQuad(a, b, c, d, color, [WHITE_TEXEL, WHITE_TEXEL, WHITE_TEXEL, WHITE_TEXEL]);
    }

    void texturedQuad(ScreenPoint a, ScreenPoint b, ScreenPoint c, ScreenPoint d, uint color, uint[4] texels) {
        if (vertices.length + QUAD_VERTICES <= MOST_VERTICES) {
            vertex(a, color, texels[0]);
            vertex(b, color, texels[1]);
            vertex(c, color, texels[2]);
            vertex(c, color, texels[2]);
            vertex(d, color, texels[3]);
            vertex(a, color, texels[0]);
        }
    }

    void vertex(ScreenPoint at, uint color, uint texel) {
        if (at.x < -STRAY_SLACK || at.y < -STRAY_SLACK || at.x > width + STRAY_SLACK || at.y > height + STRAY_SLACK) {
            overruns.strays += 1;
        }
        vertices.append(HudVertex(ScreenPoint(2 * at.x / width - 1, 2 * at.y / height - 1), color, texel));
    }

    void text(float x, float top, const(char)[] line, uint color) {
        float pen = floorf(x);
        float baseline = floorf(top) + atlas.ascent;
        foreach (character; line) {
            if (character >= FIRST_CHARACTER && character <= LAST_CHARACTER) {
                AtlasGlyph glyph = atlas.glyphs[character - FIRST_CHARACTER];
                if (glyph.box.width > 0 && glyph.box.height > 0) {
                    float left = pen + glyph.box.left;
                    float upper = baseline + glyph.box.top;
                    float right = left + glyph.box.width;
                    float lower = upper + glyph.box.height;
                    uint atlasRight = glyph.atlasX + glyph.box.width;
                    uint atlasLower = glyph.atlasY + glyph.box.height;
                    texturedQuad(ScreenPoint(left, upper), ScreenPoint(right, upper), ScreenPoint(right, lower), ScreenPoint(left, lower), color, [texelOf(glyph.atlasX, glyph.atlasY), texelOf(atlasRight, glyph.atlasY), texelOf(atlasRight, atlasLower), texelOf(glyph.atlasX, atlasLower)]);
                }
            }
            pen += atlas.advance;
        }
    }

    const(char)[] fitting(const(char)[] line, float room) {
        size_t characters = cast(size_t) higherOf(floorf(room / atlas.advance), 0.0f);
        if (characters < line.length) {
            overruns.cut(line);
        }
        return line[0 .. lowerOf(line.length, characters)];
    }

    void clippedText(float x, float top, float room, const(char)[] line, uint color) {
        text(x, top, fitting(line, room), color);
    }

    void put(ref const Panel panel, float offset, const(char)[] line, uint color) {
        clippedText(panel.x + offset, panel.y, panel.width - offset, line, color);
    }

    float textWidth(const(char)[] line) const {
        return cast(float) line.length * atlas.advance;
    }

    float columns(uint characters) const {
        return cast(float) characters * atlas.advance;
    }

    float margin() const {
        return MARGIN * scale;
    }

    float padding() const {
        return TEXT_PADDING * scale;
    }

    float rowHeight() const {
        return atlas.lineHeight + padding();
    }

    float columnLimit() const {
        return width * COLUMN_SHARE - 1.5f * margin();
    }

    void line(ScreenPoint from, ScreenPoint to, float thickness, uint color) {
        float dx = to.x - from.x;
        float dy = to.y - from.y;
        float length = sqrtf(dx * dx + dy * dy);
        if (length > 0) {
            float nx = -dy / length * thickness * 0.5f;
            float ny = dx / length * thickness * 0.5f;
            quad(ScreenPoint(from.x + nx, from.y + ny), ScreenPoint(to.x + nx, to.y + ny), ScreenPoint(to.x - nx, to.y - ny), ScreenPoint(from.x - nx, from.y - ny), color);
        }
    }

    void circle(ScreenPoint center, float radius, uint fill, uint rim) {
        foreach (segment; 0 .. CIRCLE_SEGMENTS) {
            ScreenPoint a = onCircle(center, radius, segment);
            ScreenPoint b = onCircle(center, radius, segment + 1);
            if (vertices.length + 3 <= MOST_VERTICES) {
                vertex(center, fill, WHITE_TEXEL);
                vertex(a, fill, WHITE_TEXEL);
                vertex(b, fill, WHITE_TEXEL);
            }
            line(a, b, scale, rim);
        }
    }

    void arc(ScreenPoint center, float radius, float share, float thickness, uint color) {
        uint segments = cast(uint)(CIRCLE_SEGMENTS * clamped(share, 0.0f, 1.0f));
        foreach (segment; 0 .. segments) {
            line(onArc(center, radius, segment), onArc(center, radius, segment + 1), thickness, color);
        }
    }

    ScreenPoint place(Anchor anchor, float w, float h) {
        float x = width - margin() - w;
        if (anchor.isLeft) {
            x = margin();
        }
        float y = height - margin() - used[anchor] - h;
        if (anchor.isTop) {
            y = margin() + used[anchor];
        }
        used[anchor] += h + margin();
        return ScreenPoint(x, y);
    }

    uint rowsFree(Anchor anchor) const {
        float free = height - margin() - used[anchor] - used[anchor.facing] - 2 * padding();
        return cast(uint) higherOf(floorf(free / rowHeight()), 0.0f);
    }

    float panelWidth(float wanted) const {
        return lowerOf(wanted, columnLimit() - 2 * padding());
    }

    Panel openPanel(Anchor anchor, float wanted, uint rows) {
        float w = panelWidth(wanted);
        uint shown = lowerOf(rows, rowsFree(anchor));
        float h = shown * rowHeight() + padding();
        ScreenPoint at = place(anchor, w + 2 * padding(), h);
        rect(at.x, at.y, w + 2 * padding(), h, PANEL);
        return Panel(at.x + padding(), at.y + padding(), rowHeight(), w, shown);
    }

    uint linesIn(const(char)[] shown, float room) const {
        size_t characters = charactersIn(room);
        uint count = 0;
        size_t start = 0;
        while (start < shown.length) {
            start = nextLineStart(shown, lineEnd(shown, start, characters));
            count += 1;
        }
        return count;
    }

    void row(ref Panel panel, const(char)[] shown, uint color) {
        rowOver(panel, shown, color, Maybe!uint.init);
    }

    void rowOver(ref Panel panel, const(char)[] shown, uint color, Maybe!uint mark) {
        size_t characters = charactersIn(panel.width);
        size_t start = 0;
        while (start < shown.length) {
            size_t end = lineEnd(shown, start, characters);
            if (panel.takes(1)) {
                if (mark.exists) {
                    rect(panel.x - padding(), panel.y, 2 * scale, panel.row, mark.value);
                }
                put(panel, 0, shown[start .. end], color);
                panel.advance();
            }
            start = nextLineStart(shown, end);
        }
    }

    void wrapTaken(ref Panel panel, float indent, const(char)[] shown, uint color) {
        size_t characters = charactersIn(panel.width - indent);
        size_t start = 0;
        while (start < shown.length) {
            size_t end = lineEnd(shown, start, characters);
            put(panel, indent, shown[start .. end], color);
            panel.advance();
            start = nextLineStart(shown, end);
        }
    }

    uint rowsIn(Box box) const {
        return cast(uint) higherOf(floorf(box.h / rowHeight()), 0.0f);
    }

    float scrollBar() const {
        return 2 * scale;
    }

    Panel scrollPanel(Box box, Column column) const {
        return Panel(box.x, box.y, rowHeight(), box.w - scrollBar() - padding(), rowsIn(box), scrolled[column].above);
    }

    void closeScroll(ref const Panel panel, Box box, Column column) {
        Scrolled* kept = &scrolled[column];
        kept.box = box;
        kept.above -= panel.skip;
        kept.below = panel.cut;
        uint shown = rowsIn(box);
        if (shown > 0 && kept.above + kept.below > 0) {
            uint total = kept.above + shown + kept.below;
            float x = box.x + box.w - scrollBar();
            rect(x, box.y, scrollBar(), box.h, faded(WHITE, BAR_BACK_SHARE));
            rect(x, box.y + box.h * kept.above / total, scrollBar(), box.h * shown / total, RIM);
        }
    }

    void wheel(ref Game game, Cycle direction) {
        if (!game.turnBundleAt(actionAt(), direction)) {
            scroll(direction);
        }
    }

    void scroll(Cycle direction) {
        if (panning.box.holds(cursor)) {
            float rows = WHEEL_ROWS * rowHeight();
            final switch (direction) {
                case Cycle.back:
                    panning.by.y += rows;
                    break;
                case Cycle.ahead:
                    panning.by.y -= rows;
                    break;
            }
        }
        foreach (ref kept; scrolled) {
            if (kept.box.holds(cursor)) {
                final switch (direction) {
                    case Cycle.back:
                        kept.above -= lowerOf(kept.above, WHEEL_ROWS);
                        break;
                    case Cycle.ahead:
                        kept.above += lowerOf(kept.below, WHEEL_ROWS);
                        break;
                }
            }
        }
    }

    void fillBar(float x, float y, float w, float share, uint color) {
        rect(x, y, w, atlas.lineHeight, faded(WHITE, BAR_BACK_SHARE));
        rect(x, y, w * clamped(share, 0.0f, 1.0f), atlas.lineHeight, color);
    }

    bool isUnderCursor(Box box) const {
        return pointing == Pointing.known && box.holds(cursor);
    }

    void hotspot(Box box, UiAction action) {
        hotspots.append(Hotspot(box, action));
    }

    void button(Box box, const(char)[] label, Maybe!UiAction action) {
        uint color = DIM;
        uint fill = PANEL;
        if (action.exists) {
            color = WHITE;
            fill = RAISED;
            hotspot(box, action.value);
        }
        if (action.exists && isUnderCursor(box)) {
            fill = HOVERED;
        }
        rect(box.x, box.y, box.w, box.h, fill);
        clippedText(box.x + padding(), box.y + (box.h - atlas.lineHeight) / 2, box.w - 2 * padding(), label, color);
    }

    void pointAt(float x, float y) {
        if (panning.grabbed.exists) {
            panning.by = ScreenPoint(panning.by.x + x - panning.grabbed.value.x, panning.by.y + y - panning.grabbed.value.y);
            panning.grabbed = Maybe!ScreenPoint.of(ScreenPoint(x, y));
        }
        cursor = ScreenPoint(x, y);
        pointing = Pointing.known;
    }

    void grab() {
        if (pointing == Pointing.known && panning.box.holds(cursor)) {
            panning.grabbed = Maybe!ScreenPoint.of(cursor);
        }
    }

    void letGo() {
        panning.grabbed = Maybe!ScreenPoint.init;
    }

    bool isOverWindow() const {
        size_t index = 0;
        while (index < windows.length && !windows.ptr[index].holds(cursor)) {
            index += 1;
        }
        return index < windows.length;
    }

    Maybe!UiAction actionAt() const {
        size_t index = hotspots.length;
        while (index > 0 && !hotspots.ptr[index - 1].box.holds(cursor)) {
            index -= 1;
        }
        if (index > 0) {
            return Maybe!UiAction.of(hotspots.ptr[index - 1].action);
        } else {
            return Maybe!UiAction.init;
        }
    }

    void buildMarkers(ref const Game game) {
        markers.clear();
        if (game.world.cameraNearbyIndex().exists) {
            const(NearbyScratch)* nearby = &game.world.nearby[game.world.published];
            Point!float eye = nearbyEyeOf(game.world);
            foreach (clone; game.clones.slice()) {
                addFigure(game, nearby, *clone);
            }
            float cellHalf = game.blockLength().value / 2;
            foreach (ref item; game.dropped.slice()) {
                addMarker(game, nearby, eye, item.position, cellHalf * DROPPED_SHARE, swatchOf(item.stack.item), MarkerLook.block);
            }
            foreach (ref parcel; game.pipes.parcels.slice()) {
                addParcel(game, nearby, eye, parcel);
            }
            foreach (ref place; game.sought.slice()) {
                addMarker(game, nearby, eye, place, cellHalf, WHITE, MarkerLook.sought);
            }
            foreach (index, ref mark; game.marks.slice()) {
                uint color = GOLD;
                if (game.led == MaybeIndex!uint.of(cast(uint) index + 1)) {
                    color = ROUTE_COLOR;
                }
                addMarker(game, nearby, eye, mark.at, MARK_HALF, color, MarkerLook.flat);
            }
        }
    }

    void addParcel(ref const Game game, const(NearbyScratch)* nearby, Point!float eye, ref const Parcel parcel) {
        MaybeIndex!uint slot = game.world.graph.slotOf(parcel.at.chunk.node);
        if (slot.exists) {
            float moved = shareMoved(game, parcel);
            BlockSpot drawn = parcel.at;
            Vec3!float off = ZERO_VECTOR;
            if (parcel.from.exists && game.world.graph.slotOf(parcel.from.value.chunk.node).exists) {
                if (moved < 0.5f) {
                    drawn = parcel.from.value;
                    off = wayTo(game, drawn, parcel.at).scaled(moved);
                } else {
                    off = wayTo(game, drawn, parcel.from.value).scaled(1 - moved);
                }
            }
            addWithin(game, nearby, eye, drawn, off, PARCEL_SHARE, swatchOf(parcel.stack.item), MarkerLook.block);
        }
    }

    void addWithin(ref const Game game, const(NearbyScratch)* nearby, Point!float eye, BlockSpot spot, Vec3!float off, float share, uint color, MarkerLook look) {
        MaybeIndex!uint index = nearby.indexOf(game.world.graph.slotOf(spot.chunk.node).value);
        if (index.exists) {
            ChunkLayout layout = game.world.graph.layout;
            Cell cell = coordsOfBlock(game, spot);
            float inset = (1 - share) / 2;
            Vec3!float at = Vec3!float(cell.x + off.x, cell.y + off.y, cell.z + off.z);
            Vec3!float low = Vec3!float(layout.gridToCube(at.x + inset), layout.gridToCube(at.y + inset), layout.gridToCube(at.z + inset));
            Vec3!float high = Vec3!float(layout.gridToCube(at.x + 1 - inset), layout.gridToCube(at.y + 1 - inset), layout.gridToCube(at.z + 1 - inset));
            markers.append(narrowed(Marker(nearby.nodes.ptr[index.value].transform.m * spot.chunk.corner.cubeToNode, low, look, high, color, OPEN_CORNERS, Material.none.id), eye));
        }
    }

    void addFigure(ref const Game game, const(NearbyScratch)* nearby, ref const Clone clone) {
        MaybeIndex!uint slot = game.world.graph.slotOf(clone.state.position.node);
        if (slot.exists) {
            MaybeIndex!uint index = nearby.indexOf(slot.value);
            if (index.exists) {
                Motion!float standing = nearby.nodes.ptr[index.value].transform * clone.state.position.local * figureTurn(clone);
                FigureMarkers made = FigureMarkers(&markers, standing.m, clone.tape.body.height.value / FIGURE_TALL, clone.tape.body.halfHeight.value);
                visitFigure(clone.gait, clone.camera.pitch, made);
            }
        }
    }

    void addMarker(ref const Game game, const(NearbyScratch)* nearby, Point!float eye, Position position, float half, uint color, MarkerLook look) {
        MaybeIndex!uint slot = game.world.graph.slotOf(position.node);
        if (slot.exists) {
            MaybeIndex!uint index = nearby.indexOf(slot.value);
            if (index.exists) {
                markers.append(narrowed(Marker.cube((nearby.nodes.ptr[index.value].transform * position.local).m, half, color, look), eye));
            }
        }
    }

    void build(ref const Game game, ref const Controls controls, uint pixelsWide, uint pixelsHigh) {
        vertices.clear();
        hotspots.clear();
        windows.clear();
        overruns = Overruns.init;
        used[] = 0;
        if (game.screen != shownScreen) {
            pointing = Pointing.unknown;
        }
        if (game.screen != shownScreen || game.addedScreen != shownAdded) {
            shownPlace = Maybe!uint.init;
            panning = Panning.init;
        }
        panning.box = Box(0, 0, 0, 0);
        foreach (ref kept; scrolled) {
            kept.box = Box(0, 0, 0, 0);
            kept.below = 0;
            if (game.screen != shownScreen || game.addedScreen != shownAdded) {
                kept.above = 0;
            }
        }
        if (game.guidePage != shownPage || game.guideItem != shownItem) {
            scrolled[Column.second].above = 0;
        }
        shownPage = game.guidePage;
        shownItem = game.guideItem;
        shownScreen = game.screen;
        shownAdded = game.addedScreen;
        width = pixelsWide;
        height = pixelsHigh;
        scale = higherOf(1u, pixelsHigh / BASE_HEIGHT);
        atlas.ensure(emPixelsFor(pixelsHigh));
        if (game.screen == Screen.none) {
            buildCold(game);
        }
        float band = 0;
        if (!game.isOutsideWorld()) {
            band = buildHotbar(game, controls);
            buildCompass(game, band);
            buildPoincareDisk(game);
        }
        if (game.screen == Screen.none) {
            buildUnseen(game, controls);
            buildMiningRing(game);
            buildMode(game);
            buildEffects(game);
            buildTarget(game, controls);
            buildRecording(game, controls);
            buildGoalPanel(this, game, controls);
            buildToast(game);
            buildCrafting(game);
            buildNotes(game, MOST_NOTES);
        } else {
            if (!isOverWorld(game.screen)) {
                rect(0, 0, width, height, faded(BLACK, config.backdropShade.value));
            }
            float noteRow = rowHeight() + padding() + margin();
            buildScreen(this, game, controls, Box(margin(), margin(), width - 2 * margin(), height - band - noteRow - 2 * margin()));
            buildNotes(game, 1);
            buildCarried(game);
        }
    }

    void buildCold(ref const Game game) {
        float helium = airAround(game).helium;
        if (helium > 0) {
            float deep = COLD_SHARE * height / COLD_BANDS;
            foreach (band; 0 .. COLD_BANDS) {
                float inset = band * deep;
                uint color = faded(COLD, helium * (COLD_BANDS - band) / COLD_BANDS);
                rect(inset, inset, width - 2 * inset, deep, color);
                rect(inset, height - inset - deep, width - 2 * inset, deep, color);
                rect(inset, inset + deep, deep, height - 2 * inset - 2 * deep, color);
                rect(width - inset - deep, inset + deep, deep, height - 2 * inset - 2 * deep, color);
            }
        }
    }

    void buildUnseen(ref const Game game, ref const Controls controls) {
        if (hasUnseen(game)) {
            unseenLine(controls, "new on the map", Action.mark);
        }
        if (hasJournalNews(game)) {
            unseenLine(controls, "new in the journal", Action.journal);
        }
    }

    void unseenLine(ref const Controls controls, const(char)[] what, Action opens) {
        char[LINE_CAPACITY] buffer;
        const(char)[] key = keyLabel(controls.bindings.keys[opens].slice());
        const(char)[] line = printed(buffer[], "%.*s (%.*s)", cast(int) what.length, what.ptr, cast(int) key.length, key.ptr);
        Panel panel = openPanel(Anchor.topRight, textWidth(line), linesIn(line, panelWidth(textWidth(line))));
        row(panel, line, GOLD);
    }

    void buildMiningRing(ref const Game game) {
        float share = game.miningShare().value;
        foreach (ref display; displays.slice()) {
            share = higherOf(share, display.busy(game).value);
        }
        if (share > 0) {
            ScreenPoint center = ScreenPoint(width / 2, height / 2);
            float radius = MINING_RING_SHARE * height;
            arc(center, radius, 1, 2 * scale, faded(BLACK, 0.4f));
            arc(center, radius, share, 2 * scale, WHITE);
        }
    }

    void buildMode(ref const Game game) {
        if (game.rules == Rules.creative) {
            char[LINE_CAPACITY] buffer;
            string mode = ENUM_NAMES!MovementMode[game.mode];
            size_t length = printed(buffer[], "creative: %.*s, seeing", cast(int) mode.length, mode.ptr).length;
            foreach (index, ref preset; presets.slice()) {
                if (game.isSeeing(cast(uint) index)) {
                    char[NAME_CAPACITY] named;
                    const(char)[] name = displayName(preset.name, named[]);
                    length += printed(buffer[length .. $], " %.*s", cast(int) name.length, name.ptr).length;
                }
            }
            const(char)[] line = buffer[0 .. length];
            Panel panel = openPanel(Anchor.topLeft, textWidth(line), linesIn(line, panelWidth(textWidth(line))));
            row(panel, line, DIM);
        }
    }

    void buildEffects(ref const Game game) {
        Effect[MOST_SENSES] effects;
        char[LINE_CAPACITY] buffer;
        uint count = effectsOf(game, effects[]);
        if (count > 0) {
            float label = columns(EFFECT_COLUMNS);
            Panel panel = openPanel(Anchor.topLeft, label + BAR_SHARE * height / 2, count);
            float bar = higherOf(panel.width - label, 0.0f);
            foreach (ref effect; effects[0 .. count]) {
                if (panel.takes(1)) {
                    put(panel, 0, effectLabel(effect, buffer[]), WHITE);
                    fillBar(panel.x + label, panel.y, bar, effect.share, CYAN);
                    panel.advance();
                }
            }
        }
    }

    void buildRecording(ref const Game game, ref const Controls controls) {
        if (game.taping == Taping.recording) {
            char[LINE_CAPACITY] buffer;
            const(char)[] key = keyLabel(controls.bindings.keys[Action.record].slice());
            const(char)[] line = printed(buffer[], "recording a clone: %.1f seconds, %.*s to finish", cast(double) game.recording.duration().value, cast(int) key.length, key.ptr);
            Panel panel = openPanel(Anchor.topLeft, textWidth(line), linesIn(line, panelWidth(textWidth(line))));
            row(panel, line, RED);
        }
    }

    void buildTarget(ref const Game game, ref const Controls controls) {
        char[NAME_CAPACITY] storage;
        char[LINE_CAPACITY] buffer;
        char[2 * LINE_CAPACITY] titled;
        const(char)[] name = materialName(game.aim.material, storage[]);
        const(char)[] use = keyLabel(controls.bindings.keys[Action.use].slice());
        uint drawn = 0;
        foreach (ref display; displays.slice()) {
            if (game.aim.kind != AimKind.nothing && game.aim.kind != AimKind.clone && drawn == 0 && display.target(this, game, controls, name)) {
                drawn += 1;
            }
        }
        if (drawn == 0) {
            final switch (game.aim.kind) {
                case AimKind.nothing:
                    break;
                case AimKind.clone:
                    char[NAME_CAPACITY] named;
                    MaybeIndex!uint seen = cloneIndexOf(game, game.aim.clone);
                    if (seen.exists) {
                        targetLines(cloneTitle(*game.clones.ptr[seen.value], named[]), printed(buffer[], "%.*s: open", cast(int) use.length, use.ptr));
                    }
                    break;
                case AimKind.block:
                    blockLines(game, name, use);
                    break;
                case AimKind.usable:
                    const(char)[] verb = useVerb(game.aim.material);
                    if (isSignalBlock(game.aim.material)) {
                        char[LINE_CAPACITY] signals;
                        name = signalTitle(name, signalText(game, game.aim.spot.value, signals[]), titled[]);
                    }
                    targetLines(name, printed(buffer[], "%.*s: %.*s", cast(int) use.length, use.ptr, cast(int) verb.length, verb.ptr));
                    break;
                case AimKind.readable:
                    targetLines(name, printed(buffer[], "%.*s: read", cast(int) use.length, use.ptr));
                    break;
            }
        }
    }

    void blockLines(ref const Game game, const(char)[] name, const(char)[] use) {
        char[LINE_CAPACITY] buffer;
        if (game.inventory.held() == chiselItem && isChippable(game.aim.material)) {
            targetLines(name, printed(buffer[], "hold %.*s: chip a piece off", cast(int) use.length, use.ptr));
        } else if (isWeighing(game.aim.material)) {
            targetLines(name, weightText(game, game.aim.spot.value, buffer[]));
        } else {
            final switch (game.mineableOf(game.aim.material)) {
                case Mineable.yes:
                    targetLines(name, null);
                    break;
                case Mineable.tooHard:
                    char[NAME_CAPACITY] named;
                    const(char)[] tool = toolName(toolFor(requiredTierOf(game.aim.material)), named[]);
                    targetLines(name, printed(buffer[], "needs %.*s equipped", cast(int) tool.length, tool.ptr));
                    break;
                case Mineable.never:
                    targetLines(name, "cannot be broken");
                    break;
            }
        }
    }

    void targetLines(const(char)[] name, const(char)[] hint) {
        float wanted = higherOf(textWidth(name), textWidth(hint));
        float w = panelWidth(wanted);
        Panel panel = openPanel(Anchor.topRight, wanted, linesIn(name, w) + linesIn(hint, w));
        row(panel, name, WHITE);
        row(panel, hint, DIM);
    }

    void buildCrafting(ref const Game game) {
        if (game.crafts.length > 0 && rowsFree(Anchor.bottomLeft) > 0) {
            char[LINE_CAPACITY] storage;
            char[LINE_CAPACITY] buffer;
            MaybeIndex!uint active = game.activeCraft();
            const(Crafting)* shownCraft = &game.crafts.ptr[0];
            if (active.exists) {
                shownCraft = &game.crafts.ptr[active.value];
            }
            const(char)[] name = craftLabel(*shownCraft, storage[]);
            const(char)[] shown;
            if (active.exists) {
                shown = printed(buffer[], "making %.*s, %zu in the queue", cast(int) name.length, name.ptr, game.crafts.length);
            } else {
                shown = craftWait(game, *shownCraft, name, buffer[]);
            }
            shown = fitting(shown, columnLimit() - 2 * padding());
            float w = higherOf(textWidth(shown), columns(EFFECT_COLUMNS));
            ScreenPoint at = place(Anchor.bottomLeft, w + 2 * padding(), rowHeight() + 2 * padding());
            rect(at.x, at.y, w + 2 * padding(), rowHeight() + 2 * padding(), PANEL);
            float done = 1 - (shownCraft.left / timeOf(*shownCraft)).value;
            rect(at.x, at.y + rowHeight() + padding(), (w + 2 * padding()) * clamped(done, 0.0f, 1.0f), padding(), GOLD);
            uint color = WHITE;
            if (!active.exists) {
                color = DIM;
            }
            text(at.x + padding(), at.y + padding(), shown, color);
        }
    }

    void buildNotes(ref const Game game, size_t most) {
        char[LINE_CAPACITY] buffer;
        size_t index = game.notes.length;
        size_t drawn = 0;
        while (index > 0 && drawn < most) {
            index -= 1;
            const(Note)* note = &game.notes.ptr[index];
            Time age = game.time - note.at;
            if (age < NOTE_SECONDS) {
                const(char)[][MOST_NOTE_LINES] lines;
                uint count = wrapLines(describe(*note, buffer[]), charactersIn(columnLimit() - 2 * padding()), lines);
                if (rowsFree(Anchor.bottomLeft) >= count) {
                    drawn += 1;
                    float share = clamped(((NOTE_SECONDS - age) / NOTE_FADE).value, 0.0f, 1.0f);
                    float wide = 0;
                    foreach (line; lines[0 .. count]) {
                        wide = higherOf(wide, textWidth(line));
                    }
                    float high = count * rowHeight() + padding();
                    ScreenPoint at = place(Anchor.bottomLeft, wide + 2 * padding(), high);
                    rect(at.x, at.y, wide + 2 * padding(), high, faded(PANEL, share));
                    foreach (row, line; lines[0 .. count]) {
                        text(at.x + padding(), at.y + padding() + row * rowHeight(), line, faded(WHITE, share));
                    }
                }
            }
        }
    }

    void buildToast(ref const Game game) {
        if (game.areas.toast.exists && rowsFree(Anchor.topLeft) > 0) {
            const(Toast)* toast = &game.areas.toast.value();
            Time age = game.time - toast.at;
            if (age < AREA_TOAST) {
                float share = clamped(((AREA_TOAST - age) / NOTE_FADE).value, 0.0f, 1.0f);
                char[LINE_CAPACITY] storage;
                char[LINE_CAPACITY] buffer;
                const(char)[] path = pathText(toast.path, storage[]);
                const(char)[] line = path;
                uint color = WHITE;
                final switch (toast.finding) {
                    case Finding.discovered:
                        line = printed(buffer[], "new: %.*s", cast(int) path.length, path.ptr);
                        color = GOLD;
                        break;
                    case Finding.revisited:
                        break;
                }
                line = fitting(line, columnLimit() - 2 * padding());
                float wide = textWidth(line) + 2 * padding();
                float high = rowHeight() + padding();
                ScreenPoint at = place(Anchor.topLeft, wide, high);
                rect(at.x, at.y, wide, high, faded(PANEL, share));
                text(at.x + padding(), at.y + padding(), line, faded(color, share));
            }
        }
    }

    size_t charactersIn(float room) const {
        return cast(size_t) higherOf(floorf(room / atlas.advance), 1.0f);
    }

    void buildCarried(ref const Game game) {
        if (!game.carried.isEmpty) {
            float side = hotbarSide();
            stackCell(Box(cursor.x - side / 2, cursor.y - side / 2, side, side), game.carried, faded(PANEL, 0));
        }
    }

    void iconRuns(ref const Drawing drawing, ScreenPoint corner, float pixel, float spread, uint color) {
        foreach (row, line; drawing) {
            size_t column = 0;
            while (column < line.length) {
                size_t end = column;
                while (end < line.length && line[end] == ICON_INK) {
                    end += 1;
                }
                if (end > column) {
                    rect(corner.x + column * pixel - spread, corner.y + row * pixel - spread, (end - column) * pixel + 2 * spread, pixel + 2 * spread, color);
                }
                column = end + 1;
            }
        }
    }

    void drawIcon(Box box, ref const Drawing drawing, uint edge) {
        float pixel = higherOf(floorf(box.w * ICON_SHARE / ICON_SIDE), 1.0f);
        float side = pixel * ICON_SIDE;
        ScreenPoint corner = ScreenPoint(floorf(box.x + (box.w - side) / 2), floorf(box.y + (box.h - side) / 2));
        iconRuns(drawing, corner, pixel, higherOf(floorf(pixel / 2), 1.0f), edge);
        iconRuns(drawing, corner, pixel, 0, WHITE);
    }

    void itemIcon(Box box, Item item, float strength) {
        if (item.kind != ItemKind.nothing) {
            uint color = swatchOf(item);
            rect(box.x, box.y, box.w, box.h, faded(color, strength));
            drawIcon(box, DRAWINGS[iconOf(item)], faded(shaded(color, ICON_EDGE_SHADE), strength));
        }
    }

    void stackCell(Box box, Stack stack, uint fill) {
        rect(box.x, box.y, box.w, box.h, fill);
        if (!stack.isEmpty) {
            float inset = box.w * SWATCH_INSET_SHARE;
            itemIcon(Box(box.x + inset, box.y + inset, box.w - 2 * inset, box.h - 2 * inset), stack.item, 1);
            if (stack.isBundle) {
                float wide = (box.w - 2 * inset) / stack.strainCount;
                foreach (index, ref run; stack.strains[0 .. stack.strainCount]) {
                    rect(box.x + inset + index * wide, box.y + inset, wide - scale, (box.h - 2 * inset) * BUNDLE_BAND_SHARE, strainColor(run.genes));
                }
            }
            if (stack.count > 1) {
                char[COUNT_LABEL_CAPACITY] buffer;
                const(char)[] label = printed(buffer[], "%u", stack.count);
                rect(box.x + box.w - textWidth(label), box.y + box.h - atlas.lineHeight, textWidth(label), atlas.lineHeight, PANEL);
                text(box.x + box.w - textWidth(label), box.y + box.h - atlas.lineHeight, label, WHITE);
            }
        }
    }

    float hotbarSide() const {
        return lowerOf(HOTBAR_SHARE * height, (width - 2 * margin() - (HOTBAR_SLOTS - 1) * padding()) / HOTBAR_SLOTS);
    }

    float hotbarWidth() const {
        return HOTBAR_SLOTS * hotbarSide() + (HOTBAR_SLOTS - 1) * padding();
    }

    float buildHotbar(ref const Game game, ref const Controls controls) {
        const(Inventory)* inventory = &game.inventory;
        float side = hotbarSide();
        float gap = padding();
        float total = hotbarWidth();
        float left = floorf((width - total) / 2);
        float top = height - margin() - side;
        foreach (slot; 0 .. HOTBAR_SLOTS) {
            Box box = Box(left + slot * (side + gap), top, side, side);
            stackCell(box, inventory.slots[slot], PANEL);
            const(char)[] key = fitting(keyLabel(controls.bindings.keys[Action.slot1 + slot].slice()), side / 2);
            text(box.x + gap, box.y, key, faded(WHITE, 0.6f));
            if (slot == inventory.selected) {
                outline(box, NEEDLE_THICKNESS * scale, GOLD);
            }
        }
        char[LINE_CAPACITY] storage;
        Item held = inventory.held();
        float label = top - rowHeight() - 2 * padding();
        if (held.kind != ItemKind.nothing && game.screen == Screen.none) {
            const(char)[] name = fitting(stackName(game, inventory.slots[inventory.selected], storage[]), total);
            float w = textWidth(name) + 2 * padding();
            float x = floorf((width - w) / 2);
            rect(x, label, w, rowHeight() + padding(), PANEL);
            text(x + padding(), label + padding(), name, WHITE);
        }
        float band = height - label;
        used[Anchor.bottomLeft] = band;
        return band;
    }

    void buildCompass(ref const Game game, float band) {
        float radius = COMPASS_SHARE * height;
        float hotbarRight = (width + hotbarWidth()) / 2;
        if (width - margin() - 2 * radius < hotbarRight + margin()) {
            used[Anchor.bottomRight] = band;
        }
        ScreenPoint corner = place(Anchor.bottomRight, 2 * radius, 2 * radius);
        ScreenPoint center = ScreenPoint(corner.x + radius, corner.y + radius);
        circle(center, radius, PANEL, RIM);
        float off = game.compassOff().value;
        ScreenPoint ahead = ScreenPoint(center.x, center.y - radius * 0.8f);
        line(center, ahead, scale, faded(WHITE, 0.45f));
        ScreenPoint tip = ScreenPoint(center.x - sinf(off) * radius * 0.92f, center.y - cosf(off) * radius * 0.92f);
        line(center, tip, NEEDLE_THICKNESS * scale, GOLD);
        Maybe!BeaconSighting route = game.route();
        if (route.exists && route.value.distance > MARK_REACH) {
            float toward = game.yawToward(route.value.direction).value;
            ScreenPoint end = ScreenPoint(center.x - sinf(toward) * radius * BEACON_NEEDLE_SHARE, center.y - cosf(toward) * radius * BEACON_NEEDLE_SHARE);
            line(center, end, NEEDLE_THICKNESS * scale, ROUTE_COLOR);
            char[LINE_CAPACITY] buffer;
            float rise = riseOf(game, route.value);
            char[NAME_CAPACITY] named;
            const(char)[] ledName = placeTitle(game, game.led.value, named[]);
            const(char)[] label = printed(buffer[], "%.*s: %.1f away, %.1f %s", cast(int) ledName.length, ledName.ptr, cast(double) route.value.distance.value, cast(double) fabsf(rise), textFor(rise >= 0, "up", "down"));
            float wide = textWidth(label) + 2 * padding();
            ScreenPoint at = place(Anchor.bottomRight, wide, atlas.lineHeight);
            rect(center.x + radius - wide, at.y, wide, atlas.lineHeight, PANEL);
            text(center.x + radius - wide + padding(), at.y, label, ROUTE_COLOR);
        }
        Maybe!float nearest;
        foreach (beacon; game.beacons.slice()) {
            BeaconSighting sighting = game.sightingOf(beacon);
            float toward = game.yawToward(sighting.direction).value;
            ScreenPoint end = ScreenPoint(center.x - sinf(toward) * radius * BEACON_NEEDLE_SHARE, center.y - cosf(toward) * radius * BEACON_NEEDLE_SHARE);
            line(center, end, NEEDLE_THICKNESS * scale, CYAN);
            if (!nearest.exists || sighting.distance.value < nearest.value) {
                nearest = Maybe!float.of(sighting.distance.value);
            }
        }
        if (nearest.exists) {
            char[COUNT_LABEL_CAPACITY] buffer;
            const(char)[] label = printed(buffer[], "%.1f", cast(double) nearest.value);
            float wide = textWidth(label) + 2 * padding();
            ScreenPoint at = place(Anchor.bottomRight, wide, atlas.lineHeight);
            rect(center.x - wide / 2, at.y, wide, atlas.lineHeight, PANEL);
            text(center.x - textWidth(label) / 2, at.y, label, CYAN);
        }
    }

    void buildPoincareDisk(ref const Game game) {
        float radius = lowerOf(DISK_SHARE * height, columnLimit() / 2);
        ScreenPoint corner = place(Anchor.topRight, 2 * radius, 2 * radius);
        drawDisk(game, ScreenPoint(corner.x + radius, corner.y + radius), radius);
    }

    void drawDisk(ref const Game game, ScreenPoint center, float radius) {
        circle(center, radius, PANEL, RIM);
        if (game.world.cameraNearbyIndex().exists) {
            growth.update(game.world);
            drawDiskNodes(game, center, radius);
            drawRoute(game, center, radius);
            drawFixtures(game, center, radius);
            drawPlaces(game, center, radius);
        }
        line(center, ScreenPoint(center.x, center.y - 4 * scale), NEEDLE_THICKNESS * scale, GOLD);
        rect(center.x - scale, center.y - scale, 2 * scale, 2 * scale, WHITE);
    }

    ScreenPoint onDiskOf(ref const Game game, Position target) const {
        const(LocalWorld)* world = &game.world;
        const(NearbyScratch)* nearby = &world.nearby[world.published];
        MaybeIndex!uint camera = world.cameraNearbyIndex();
        uint cameraSlot = nearby.nodes.ptr[camera.value].slot;
        uint targetSlot = world.graph.slotOf(target.node).value;
        Vec4!float inFrame = (nearby.nodes.ptr[camera.value].transform * world.graph.ownView.nodeToNode(targetSlot, cameraSlot) * target.local * Point!float.origin()).v;
        return diskOf(diskLevel(game) * inFrame);
    }

    void drawPlaces(ref const Game game, ScreenPoint center, float radius) {
        foreach (index; 0 .. game.marks.length + 1) {
            Maybe!Position target = game.placeOf(cast(uint) index);
            if (target.exists) {
                uint color = GOLD;
                if (index == 0) {
                    color = WHITE;
                }
                if (game.led == MaybeIndex!uint.of(cast(uint) index)) {
                    color = ROUTE_COLOR;
                }
                ScreenPoint at = placed(center, radius, onDiskOf(game, target.value));
                rect(at.x - PLACE_DOT * scale, at.y - PLACE_DOT * scale, 2 * PLACE_DOT * scale, 2 * PLACE_DOT * scale, color);
            }
        }
    }

    void drawFixtures(ref const Game game, ScreenPoint center, float radius) {
        float half = FIXTURE_DOT * scale;
        foreach (ref placing; game.placings.slice()) {
            MaybeIndex!uint slot = game.world.graph.slotOf(placing.at.chunk.node);
            if (slot.exists && growth.isCounted(slot.value)) {
                Maybe!Material there = game.materialAt(placing.at.chunk, placing.at.cell);
                if (there.exists && isUsable(there.value)) {
                    Position at = Position(placing.at.chunk.node, Motion!float.shiftTo(game.blockCenter(placing.at.chunk, placing.at.cell)));
                    ScreenPoint spot = placed(center, radius, onDiskOf(game, at));
                    rect(spot.x - half - scale, spot.y - half - scale, 2 * (half + scale), 2 * (half + scale), BLACK);
                    rect(spot.x - half, spot.y - half, 2 * half, 2 * half, swatchOf(itemOf(there.value)));
                }
            }
        }
    }

    void drawDiskNodes(ref const Game game, ScreenPoint center, float radius) {
        const(LocalWorld)* world = &game.world;
        const(Graph)* graph = &world.graph;
        const(NearbyScratch)* nearby = &world.nearby[world.published];
        Motion!float level = diskLevel(game);
        const(uint)[] nearest = growth.queue.slice()[0 .. lowerOf(growth.queue.length, MOST_DISK_NODES)];
        disk.resize(nearest.length);
        foreach (index, slot; nearest) {
            disk.ptr[index] = onDisk(level * nearby.nodes.ptr[nearby.indexOf(slot).value].transform.m.column(3));
        }
        foreach (index, slot; nearest) {
            DiskPoint from = disk.ptr[index];
            if (from.share > 0) {
                foreach (face; 0 .. FACE_COUNT) {
                    MaybeIndex!uint next = graph.neighborSlot(slot, cast(Face) face);
                    if (next.exists && next.value > slot && growth.isCounted(next.value) && growth.placeOf.ptr[next.value] < nearest.length && disk.ptr[growth.placeOf.ptr[next.value]].share > 0) {
                        DiskPoint to = disk.ptr[growth.placeOf.ptr[next.value]];
                        float share = lowerOf(from.share, to.share);
                        uint color = faded(CYAN, share * UNEXPLORED_SHARE);
                        if (game.isExplored(graph.idAt(slot)) && game.isExplored(graph.idAt(next.value))) {
                            color = faded(GOLD, share);
                        }
                        line(placed(center, radius, from.at), placed(center, radius, to.at), LINK_THICKNESS * scale, color);
                    }
                }
            }
        }
    }

    Motion!float diskLevel(ref const Game game) const {
        return Quaternion.fromAxisAngle(Vec3!float(1, 0, 0), game.camera.pitch.value).toMotion() * game.world.cameraInNearbyFrame().inverse();
    }

    void drawRoute(ref const Game game, ScreenPoint center, float radius) {
        Maybe!Position target = game.ledTo();
        if (target.exists) {
            ScreenPoint end = onDiskOf(game, target.value);
            foreach (index; 0 .. disk.length) {
                DiskPoint node = disk.ptr[index];
                if (node.share > 0 && apartFromRoute(node.at, end) < ROUTE_CORRIDOR) {
                    ScreenPoint at = placed(center, radius, node.at);
                    rect(at.x - ROUTE_DOT * scale, at.y - ROUTE_DOT * scale, 2 * ROUTE_DOT * scale, 2 * ROUTE_DOT * scale, faded(ROUTE_COLOR, node.share));
                }
            }
            ScreenPoint tip = placed(center, radius, end);
            line(center, tip, NEEDLE_THICKNESS * scale, ROUTE_COLOR);
            rect(tip.x - 2 * ROUTE_DOT * scale, tip.y - 2 * ROUTE_DOT * scale, 4 * ROUTE_DOT * scale, 4 * ROUTE_DOT * scale, ROUTE_COLOR);
        }
    }

    void release() {
        vertices.release();
        markers.release();
        disk.release();
        hotspots.release();
        windows.release();
        growth.release();
        atlas.release();
    }
}

Point!float nearbyEyeOf(ref const LocalWorld world) {
    return (world.cameraInNearbyFrame() * Motion!float.shift(CAMERA_FORWARD.scaled(-world.view.eyeBack.value))) * Point!float.origin();
}

double sinhApart(Vec4!float one, Vec4!float other) {
    double coshApart = one.as!double().toPoint().coshDistance(other.as!double().toPoint());
    return sqrt(coshApart * coshApart - 1);
}

Marker narrowed(Marker marker, Point!float eye) {
    Vec3!float middle = marker.low.plus(marker.high).scaled(0.5f);
    Vec4!float centre = marker.frame * Vec4!float([middle.x, middle.y, middle.z, 1]);
    double reach = sinhApart(centre, marker.frame * Vec4!float([marker.high.x, marker.high.y, marker.high.z, 1]));
    double most = sin(MOST_MARKER_ANGLE.value) * sinhApart(centre, eye.v);
    Marker made = marker;
    if (reach > most) {
        float share = cast(float)(most / reach);
        made.low = middle.plus(marker.low.minus(middle).scaled(share));
        made.high = middle.plus(marker.high.minus(middle).scaled(share));
    }
    return made;
}

Vec3!float wayTo(ref const Game game, BlockSpot from, BlockSpot to) {
    Vec3!float way = ZERO_VECTOR;
    foreach (side, direction; DIRECTIONS) {
        Maybe!BlockSpot beside = spotBeside(game, from, side);
        if (beside.exists && beside.value == to) {
            way = ZERO_VECTOR;
            way[direction.axis] = direction.sign;
        }
    }
    return way;
}

float riseOf(ref const Game game, BeaconSighting sighting) {
    float length = sighting.direction.magnitude;
    if (length > 0) {
        return sighting.direction.dot(game.characterState.up) / length * sighting.distance.value;
    } else {
        return 0;
    }
}

size_t lineEnd(const(char)[] text, size_t start, size_t room) {
    size_t end = lowerOf(start + room, text.length);
    if (end == text.length) {
        return end;
    } else {
        size_t space = end;
        while (space > start && text[space] != ' ') {
            space -= 1;
        }
        if (space > start) {
            return space;
        } else {
            return end;
        }
    }
}

size_t nextLineStart(const(char)[] text, size_t end) {
    size_t start = end;
    while (start < text.length && text[start] == ' ') {
        start += 1;
    }
    return start;
}

uint wrapLines(const(char)[] text, size_t room, ref const(char)[][MOST_NOTE_LINES] lines) {
    uint count = 0;
    size_t start = 0;
    while (start < text.length && count < MOST_NOTE_LINES) {
        size_t end = lineEnd(text, start, room);
        lines[count] = text[start .. end];
        count += 1;
        start = nextLineStart(text, end);
    }
    return count;
}

ScreenPoint onCircle(ScreenPoint center, float radius, uint segment) {
    float angle = segment * 2 * PI / CIRCLE_SEGMENTS;
    return ScreenPoint(center.x + cosf(angle) * radius, center.y + sinf(angle) * radius);
}

ScreenPoint onArc(ScreenPoint center, float radius, uint segment) {
    float angle = segment * 2 * PI / CIRCLE_SEGMENTS;
    return ScreenPoint(center.x + sinf(angle) * radius, center.y - cosf(angle) * radius);
}

ScreenPoint placed(ScreenPoint center, float radius, ScreenPoint at) {
    return ScreenPoint(center.x + at.x * radius, center.y + at.y * radius);
}

ScreenPoint diskOf(Vec4!float point) {
    float foot = sqrtf(1 + point.c[1] * point.c[1]);
    float over = 1 / (foot + point.c[3]);
    return ScreenPoint(point.c[0] * over, point.c[2] * over);
}

DiskPoint onDisk(Vec4!float point) {
    float height = asinhf(point.c[1]);
    float share = 1 - height * height / (DISK_BAND * DISK_BAND);
    if (!(point.c[3] < DISK_FARTHEST_W) || !(share > 0)) {
        return DiskPoint(ScreenPoint(0, 0), 0);
    } else {
        return DiskPoint(diskOf(point), share);
    }
}

float apartFromRoute(ScreenPoint point, ScreenPoint end) {
    float length = end.x * end.x + end.y * end.y;
    float along = 0;
    if (length > 0) {
        along = clamped((point.x * end.x + point.y * end.y) / length, 0.0f, 1.0f);
    }
    float dx = point.x - along * end.x;
    float dy = point.y - along * end.y;
    return sqrtf(dx * dx + dy * dy);
}
