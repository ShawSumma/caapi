module plugins.game.overlays;

import core.stdc.math : cosf, fabsf, floorf, sinf;
import base.maybe : Maybe, MaybeIndex;
import base.names : textFor;
import base.numbers : clamped, higherOf;
import base.stdio : printed;
import base.units : Time;
import base.vector3 : dot, magnitude;
import client.drawing : ScreenPoint;
import common.character.controller : MovementMode;
import common.material : has;
import common.perception : CHANNEL_COUNT, DIALS, MOST_SENSES;
import contract.material : Material;
import plugins.crafting.crafting : Station;
import plugins.crafting.inventory : HOTBAR_SLOTS, Inventory;
import plugins.crafting.items : Item, ItemKind;
import plugins.game.air : airAround, isUnlit;
import plugins.game.areas : AREA_TOAST, Finding, Toast, hasUnseen, pathText;
import plugins.game.beacons : BeaconSighting, sightingOf;
import plugins.game.bindings : Action, Rules;
import plugins.game.cheats : MODE_TITLES;
import plugins.game.chipping : isCutBy;
import plugins.game.clones : Taping, cloneIndexOf;
import plugins.game.crafts : Crafting, activeCraft, craftStationOf, isPlaceReady, isStationReady, timeOf;
import plugins.game.finishing : finishAt, finishedName;
import plugins.game.game : AimKind, Game, Mineable, NOTE_SECONDS;
import plugins.game.hud : Anchor, BAR_SHARE, BLACK, Box, CYAN, DIM, FINISHED_CAPACITY, GOLD, Hud, LINE_CAPACITY, MOST_NOTE_LINES, NEEDLE_THICKNESS, PANEL, Panel, RED, RIM, ROUTE_COLOR, WHITE, cloneTitle, craftLabel, faded, markTitle, rgba, stackName, wrapLines;
import plugins.game.input : CAP_CAPACITY, Controls, keyCap;
import plugins.game.journal : hasJournalNews;
import plugins.game.marks : MARK_REACH, route;
import plugins.game.mining : requiredTierOf, toolFor;
import plugins.game.names : NAME_CAPACITY, displayName, materialName, stationName, toolName, withArticle;
import plugins.game.notes : Note, describe;
import plugins.game.senses : isSeeing;
import plugins.game.signals : isSignalBlock, signalText;
import plugins.game.signs : writtenAt;
import plugins.game.ui : Screen;
import plugins.game.usables : USABLES, usableOf;
import plugins.game.weighing : isWeighing, weightText;

enum float BEACON_NEEDLE_SHARE = 0.7f;
enum uint EFFECT_COLUMNS = 28;
enum float COMPASS_SHARE = 0.07f;
enum Time NOTE_FADE = Time(1);
enum float MINING_RING_SHARE = 0.03f;
enum float EFFECT_SHOWN = 0.05f;
enum float EFFECT_FULL = 1;
enum string SENSING = "sense on";
enum uint COLD = rgba(205, 232, 255, 120);
enum float COLD_SHARE = 0.09f;
enum uint COLD_BANDS = 24;

const(char)[] craftWait(ref const Game game, ref const Crafting crafting, const(char)[] name, char[] buffer) {
    Station station = game.craftStationOf(crafting);
    char[NAME_CAPACITY] place;
    char[NAME_CAPACITY] named;
    const(char)[] where = withArticle(game.stationName(station, place[]), named[]);
    if (!game.isStationReady(station)) {
        return printed(buffer, "Go to %.*s to make %.*s", cast(int) where.length, where.ptr, cast(int) name.length, name.ptr);
    } else if (isUnlit(game, station)) {
        return printed(buffer, "%.*s: the air here cannot feed the fire of %.*s", cast(int) name.length, name.ptr, cast(int) where.length, where.ptr);
    } else if (!game.isPlaceReady(crafting)) {
        const(char)[] within = withArticle(displayName(game.crafting.recipes.ptr[crafting.index].withinLabel, place[]), named[]);
        return printed(buffer, "Stand inside %.*s to make %.*s", cast(int) within.length, within.ptr, cast(int) name.length, name.ptr);
    } else {
        return printed(buffer, "%.*s: waiting for its ingredients", cast(int) name.length, name.ptr);
    }
}

const(char)[] signalTitle(const(char)[] name, const(char)[] signals, char[] buffer) {
    return printed(buffer, "%.*s: %.*s", cast(int) name.length, name.ptr, cast(int) signals.length, signals.ptr);
}

struct Effect {
    float share;
    string label;
    MaybeIndex!uint family;
}

uint effectsOf(ref const Game game, Effect[] effects) {
    uint count = 0;
    foreach (index; 0 .. CHANNEL_COUNT) {
        float level = game.perception.level[index].value;
        if (fabsf(level) > EFFECT_SHOWN && count < effects.length) {
            string label = DIALS[index].raised;
            if (level < 0) {
                label = DIALS[index].lowered;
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
    foreach (index; 0 .. cast(uint) game.loaded.materials.families.length) {
        float level = game.perception.reveal[index].value;
        if (fabsf(level) > EFFECT_SHOWN && count < effects.length) {
            effects[count] = Effect(fabsf(level) / EFFECT_FULL, SENSING, MaybeIndex!uint.of(index));
            count += 1;
        }
    }
    return count;
}

const(char)[] effectLabel(ref const Game game, ref const Effect effect, char[] buffer) {
    if (effect.family.exists) {
        char[NAME_CAPACITY] storage;
        const(char)[] sensed = displayName(game.loaded.materials.families.ptr[effect.family.value].name, storage[]);
        return printed(buffer, "%.*s %.*s", cast(int) sensed.length, sensed.ptr, cast(int) effect.label.length, effect.label.ptr);
    } else {
        return effect.label;
    }
}

string useVerb(ref const Game game, Material material) {
    MaybeIndex!uint usable = game.usableOf(material);
    if (usable.exists) {
        return USABLES[usable.value].verb;
    } else {
        return "Use";
    }
}

double inBlocks(ref const Game game, float distance) {
    return distance / game.blockLength().value;
}

float riseOf(ref const Game game, BeaconSighting sighting) {
    float length = sighting.direction.magnitude;
    if (length > 0) {
        return sighting.direction.dot(game.characterState.up) / length * sighting.distance.value;
    } else {
        return 0;
    }
}

void buildCold(ref Hud hud, ref const Game game) {
    float helium = airAround(game).helium;
    if (helium > 0) {
        float deep = COLD_SHARE * hud.height / COLD_BANDS;
        foreach (band; 0 .. COLD_BANDS) {
            float inset = band * deep;
            uint color = faded(COLD, helium * (COLD_BANDS - band) / COLD_BANDS);
            hud.rect(inset, inset, hud.width - 2 * inset, deep, color);
            hud.rect(inset, hud.height - inset - deep, hud.width - 2 * inset, deep, color);
            hud.rect(inset, inset + deep, deep, hud.height - 2 * inset - 2 * deep, color);
            hud.rect(hud.width - inset - deep, inset + deep, deep, hud.height - 2 * inset - 2 * deep, color);
        }
    }
}

void buildUnseen(ref Hud hud, ref const Game game, ref const Controls controls) {
    char[LINE_CAPACITY] buffer;
    size_t length = 0;
    if (hasUnseen(game)) {
        length += unseenKey(controls, "Map", Action.map, buffer[]).length;
    }
    if (hasJournalNews(game)) {
        if (length > 0) {
            length += printed(buffer[length .. $], "  ").length;
        }
        length += unseenKey(controls, "Journal", Action.journal, buffer[length .. $]).length;
    }
    if (length > 0) {
        const(char)[] line = buffer[0 .. length];
        Panel panel = hud.openPanel(Anchor.topRight, hud.textWidth(line), hud.linesIn(line, hud.panelWidth(hud.textWidth(line))));
        hud.row(panel, line, DIM);
    }
}

const(char)[] unseenKey(ref const Controls controls, const(char)[] what, Action opens, char[] buffer) {
    char[CAP_CAPACITY] cap;
    const(char)[] key = keyCap(controls.bindings.keys[opens].slice(), cap[]);
    return printed(buffer, "%.*s %.*s", cast(int) what.length, what.ptr, cast(int) key.length, key.ptr);
}

void buildMiningRing(ref Hud hud, ref const Game game) {
    float share = game.miningShare().value;
    foreach (ref display; game.linkage.displays) {
        share = higherOf(share, display.busy(game).value);
    }
    if (share > 0) {
        ScreenPoint center = ScreenPoint(hud.width / 2, hud.height / 2);
        float radius = MINING_RING_SHARE * hud.height;
        hud.arc(center, radius, 1, 2 * hud.scale, faded(BLACK, 0.4f));
        hud.arc(center, radius, share, 2 * hud.scale, WHITE);
    }
}

void buildMode(ref Hud hud, ref const Game game) {
    if (game.rules == Rules.creative) {
        char[LINE_CAPACITY] buffer;
        size_t length = 0;
        if (game.mode != MovementMode.walk) {
            string mode = MODE_TITLES[game.mode];
            length = printed(buffer[], "%.*s", cast(int) mode.length, mode.ptr).length;
        }
        foreach (index, ref preset; game.loaded.lenses.presets.slice()) {
            if (index > 0 && game.isSeeing(cast(uint) index)) {
                char[NAME_CAPACITY] named;
                const(char)[] name = displayName(preset.name, named[]);
                if (length > 0) {
                    length += printed(buffer[length .. $], ", ").length;
                }
                length += printed(buffer[length .. $], "%.*s", cast(int) name.length, name.ptr).length;
            }
        }
        if (length > 0) {
            const(char)[] line = buffer[0 .. length];
            Panel panel = hud.openPanel(Anchor.topLeft, hud.textWidth(line), hud.linesIn(line, hud.panelWidth(hud.textWidth(line))));
            hud.row(panel, line, DIM);
        }
    }
}

void buildEffects(ref Hud hud, ref const Game game) {
    Effect[MOST_SENSES] effects;
    char[LINE_CAPACITY] buffer;
    uint count = effectsOf(game, effects[]);
    if (count > 0) {
        float label = hud.columns(EFFECT_COLUMNS);
        Panel panel = hud.openPanel(Anchor.topLeft, label + BAR_SHARE * hud.height / 2, count);
        float bar = higherOf(panel.width - label, 0.0f);
        foreach (ref effect; effects[0 .. count]) {
            if (panel.takes(1)) {
                hud.putOpening(panel, 0, effectLabel(game, effect, buffer[]), WHITE);
                hud.fillBar(panel.x + label, panel.y, bar, effect.share, CYAN);
                panel.advance();
            }
        }
    }
}

void buildRecording(ref Hud hud, ref const Game game, ref const Controls controls) {
    if (game.taping == Taping.recording) {
        char[LINE_CAPACITY] buffer;
        char[CAP_CAPACITY] cap;
        const(char)[] key = keyCap(controls.bindings.keys[Action.record].slice(), cap[]);
        const(char)[] line = printed(buffer[], "Recording: %.1f s. Press %.*s to stop.", cast(double) game.recording.duration().value, cast(int) key.length, key.ptr);
        Panel panel = hud.openPanel(Anchor.topLeft, hud.textWidth(line), hud.linesIn(line, hud.panelWidth(hud.textWidth(line))));
        hud.row(panel, line, RED);
    }
}

void buildTarget(ref Hud hud, ref const Game game, ref const Controls controls) {
    char[NAME_CAPACITY] storage;
    char[LINE_CAPACITY] buffer;
    char[2 * LINE_CAPACITY] titled;
    char[FINISHED_CAPACITY] finished;
    const(char)[] name = game.materialName(game.aim.material, storage[]);
    if (game.aim.spot.exists) {
        name = finishedName(game.loaded.materials, name, finishAt(game, game.aim.spot.value, game.aim.material), finished[]);
    }
    char[CAP_CAPACITY] useCap;
    char[CAP_CAPACITY] mineCap;
    const(char)[] use = keyCap(controls.bindings.keys[Action.use].slice(), useCap[]);
    const(char)[] mine = keyCap(controls.bindings.keys[Action.mine].slice(), mineCap[]);
    uint drawn = 0;
    foreach (ref display; game.linkage.displays) {
        if (game.aim.kind != AimKind.nothing && game.aim.kind != AimKind.clone && drawn == 0 && display.target(hud, game, controls, name)) {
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
                    targetLines(hud, cloneTitle(*game.clones.ptr[seen.value], named[]), printed(buffer[], "%.*s Open", cast(int) use.length, use.ptr));
                }
                break;
            case AimKind.block:
                char[LINE_CAPACITY] climbing;
                blockLines(hud, game, name, mine, climbText(game, controls, climbing[]));
                break;
            case AimKind.usable:
                const(char)[] verb = game.useVerb(game.aim.material);
                if (game.tables.signals.isSignalBlock(game.aim.material)) {
                    char[LINE_CAPACITY] signals;
                    name = signalTitle(name, signalText(game, game.aim.spot.value, signals[]), titled[]);
                } else if (writtenAt(game, game.aim.spot.value).length > 0) {
                    name = signalTitle(name, writtenAt(game, game.aim.spot.value), titled[]);
                }
                targetLines(hud, name, printed(buffer[], "%.*s %.*s", cast(int) use.length, use.ptr, cast(int) verb.length, verb.ptr));
                break;
            case AimKind.readable:
                targetLines(hud, name, printed(buffer[], "%.*s Read", cast(int) use.length, use.ptr));
                break;
        }
    }
}

const(char)[] climbText(ref const Game game, ref const Controls controls, char[] buffer) {
    if (!game.loaded.materials.climbable.has(game.aim.material)) {
        return null;
    } else {
        char[CAP_CAPACITY] upCap;
        char[CAP_CAPACITY] downCap;
        const(char)[] up = keyCap(controls.bindings.keys[Action.jump].slice(), upCap[]);
        const(char)[] down = keyCap(controls.bindings.keys[Action.sink].slice(), downCap[]);
        return printed(buffer, "%.*s Up  %.*s Down. Walk into it to hold on.", cast(int) up.length, up.ptr, cast(int) down.length, down.ptr);
    }
}

void blockLines(ref Hud hud, ref const Game game, const(char)[] name, const(char)[] mine, const(char)[] climbing) {
    char[LINE_CAPACITY] buffer;
    if (game.tables.cutters.isCutBy(game.inventory.held(), game.aim.material)) {
        targetLines(hud, name, printed(buffer[], "%.*s Cut off a piece", cast(int) mine.length, mine.ptr));
    } else if (game.isWeighing(game.aim.material)) {
        targetLines(hud, name, weightText(game, game.aim.spot.value, buffer[]));
    } else {
        final switch (game.mineableOf(game.aim.material)) {
            case Mineable.yes:
                targetLines(hud, name, climbing);
                break;
            case Mineable.tooHard:
                char[NAME_CAPACITY] named;
                const(char)[] tool = game.toolName(game.tables.mining.toolFor(game.tables.mining.requiredTierOf(game.aim.material)), named[]);
                targetLines(hud, name, printed(buffer[], "Needs %.*s or better", cast(int) tool.length, tool.ptr));
                break;
            case Mineable.never:
                targetLines(hud, name, "Cannot be broken");
                break;
        }
    }
}

void targetLines(ref Hud hud, const(char)[] name, const(char)[] hint) {
    float wanted = higherOf(hud.textWidth(name), hud.textWidth(hint));
    float w = hud.panelWidth(wanted);
    Panel panel = hud.openPanel(Anchor.topRight, wanted, hud.linesIn(name, w) + hud.linesIn(hint, w));
    hud.row(panel, name, WHITE);
    hud.row(panel, hint, DIM);
}

void buildCrafting(ref Hud hud, ref const Game game) {
    if (game.crafts.length > 0 && hud.rowsFree(Anchor.bottomLeft) > 0) {
        char[LINE_CAPACITY] storage;
        char[LINE_CAPACITY] buffer;
        MaybeIndex!uint active = game.activeCraft();
        const(Crafting)* shownCraft = &game.crafts.ptr[0];
        if (active.exists) {
            shownCraft = &game.crafts.ptr[active.value];
        }
        const(char)[] name = craftLabel(game, *shownCraft, storage[]);
        const(char)[] shown;
        if (active.exists && game.crafts.length > 1) {
            shown = printed(buffer[], "Making %.*s. %zu more in the queue.", cast(int) name.length, name.ptr, game.crafts.length - 1);
        } else if (active.exists) {
            shown = printed(buffer[], "Making %.*s.", cast(int) name.length, name.ptr);
        } else {
            shown = craftWait(game, *shownCraft, name, buffer[]);
        }
        shown = hud.fitting(shown, hud.columnLimit() - 2 * hud.padding());
        float w = higherOf(hud.textWidth(shown), hud.columns(EFFECT_COLUMNS));
        ScreenPoint at = hud.place(Anchor.bottomLeft, w + 2 * hud.padding(), hud.rowHeight() + 2 * hud.padding());
        hud.rect(at.x, at.y, w + 2 * hud.padding(), hud.rowHeight() + 2 * hud.padding(), PANEL);
        float done = 1 - (shownCraft.left / game.timeOf(*shownCraft)).value;
        hud.rect(at.x, at.y + hud.rowHeight() + hud.padding(), (w + 2 * hud.padding()) * clamped(done, 0.0f, 1.0f), hud.padding(), GOLD);
        uint color = WHITE;
        if (!active.exists) {
            color = DIM;
        }
        hud.opening(at.x + hud.padding(), at.y + hud.padding(), shown, color);
    }
}

void buildNotes(ref Hud hud, ref const Game game, size_t most) {
    char[LINE_CAPACITY] buffer;
    size_t index = game.notes.length;
    size_t drawn = 0;
    while (index > 0 && drawn < most) {
        index -= 1;
        const(Note)* note = &game.notes.ptr[index];
        Time age = game.time - note.at;
        if (age < NOTE_SECONDS && passingLines(hud, Anchor.bottomLeft, describe(game, *note, buffer[]), WHITE, NOTE_SECONDS - age) == Shown.whole) {
            drawn += 1;
        }
    }
}

enum Shown : ubyte {
    nothing,
    whole,
}

Shown passingLines(ref Hud hud, Anchor anchor, const(char)[] told, uint color, Time left) {
    const(char)[][MOST_NOTE_LINES] lines;
    uint count = wrapLines(told, hud.charactersIn(hud.columnLimit() - 2 * hud.padding()), lines);
    if (hud.rowsFree(anchor) < count) {
        return Shown.nothing;
    } else {
        float share = clamped((left / NOTE_FADE).value, 0.0f, 1.0f);
        float wide = 0;
        foreach (line; lines[0 .. count]) {
            wide = higherOf(wide, hud.textWidth(line));
        }
        float high = count * hud.rowHeight() + hud.padding();
        ScreenPoint at = hud.place(anchor, wide + 2 * hud.padding(), high);
        hud.rect(at.x, at.y, wide + 2 * hud.padding(), high, faded(PANEL, share));
        hud.opening(at.x + hud.padding(), at.y + hud.padding(), lines[0], faded(color, share));
        foreach (row; 1 .. count) {
            hud.text(at.x + hud.padding(), at.y + hud.padding() + row * hud.rowHeight(), lines[row], faded(color, share));
        }
        return Shown.whole;
    }
}

void buildToast(ref Hud hud, ref const Game game) {
    if (game.areas.toast.exists) {
        const(Toast)* toast = &game.areas.toast.value();
        Time age = game.time - toast.at;
        if (age < AREA_TOAST) {
            char[LINE_CAPACITY] storage;
            char[LINE_CAPACITY] buffer;
            const(char)[] path = pathText(game.tables.areaKinds.slice(), toast.path.slice(), storage[]);
            const(char)[] line = path;
            uint color = WHITE;
            final switch (toast.finding) {
                case Finding.discovered:
                    line = printed(buffer[], "New place: %.*s", cast(int) path.length, path.ptr);
                    color = GOLD;
                    break;
                case Finding.revisited:
                    break;
            }
            passingLines(hud, Anchor.topLeft, line, color, AREA_TOAST - age);
        }
    }
}

void buildCarried(ref Hud hud, ref const Game game) {
    if (!game.carried.isEmpty) {
        float side = hud.hotbarSide();
        hud.stackCell(Box(hud.cursor.x - side / 2, hud.cursor.y - side / 2, side, side), game.carried, faded(PANEL, 0));
    }
}

float buildHotbar(ref Hud hud, ref const Game game) {
    const(Inventory)* inventory = &game.inventory;
    float side = hud.hotbarSide();
    float gap = hud.padding();
    float total = hud.hotbarWidth();
    float left = floorf((hud.width - total) / 2);
    float top = hud.height - hud.margin() - side;
    foreach (slot; 0 .. HOTBAR_SLOTS) {
        Box box = Box(left + slot * (side + gap), top, side, side);
        hud.stackCell(box, inventory.slots[slot], PANEL);
        if (slot == inventory.selected) {
            hud.outline(box, NEEDLE_THICKNESS * hud.scale, GOLD);
        }
    }
    char[LINE_CAPACITY] storage;
    Item held = inventory.held();
    float label = top - hud.rowHeight() - 2 * hud.padding();
    if (held.kind != ItemKind.nothing && game.screen == Screen.none) {
        const(char)[] name = hud.fitting(stackName(game, inventory.slots[inventory.selected], storage[]), total);
        float w = hud.textWidth(name) + 2 * hud.padding();
        float x = floorf((hud.width - w) / 2);
        hud.rect(x, label, w, hud.rowHeight() + hud.padding(), PANEL);
        hud.opening(x + hud.padding(), label + hud.padding(), name, WHITE);
    }
    float band = hud.height - label;
    hud.used[Anchor.bottomLeft] = band;
    return band;
}

void buildCompass(ref Hud hud, ref const Game game, float band) {
    float radius = COMPASS_SHARE * hud.height;
    float hotbarRight = (hud.width + hud.hotbarWidth()) / 2;
    if (hud.width - hud.margin() - 2 * radius < hotbarRight + hud.margin()) {
        hud.used[Anchor.bottomRight] = band;
    }
    ScreenPoint corner = hud.place(Anchor.bottomRight, 2 * radius, 2 * radius);
    ScreenPoint center = ScreenPoint(corner.x + radius, corner.y + radius);
    hud.circle(center, radius, PANEL, RIM);
    float off = game.compassOff().value;
    ScreenPoint ahead = ScreenPoint(center.x, center.y - radius * 0.8f);
    hud.line(center, ahead, hud.scale, faded(WHITE, 0.45f));
    ScreenPoint tip = ScreenPoint(center.x - sinf(off) * radius * 0.92f, center.y - cosf(off) * radius * 0.92f);
    hud.line(center, tip, NEEDLE_THICKNESS * hud.scale, GOLD);
    Maybe!BeaconSighting route = game.route();
    if (route.exists && route.value.distance > MARK_REACH) {
        float toward = game.yawToward(route.value.direction).value;
        ScreenPoint end = ScreenPoint(center.x - sinf(toward) * radius * BEACON_NEEDLE_SHARE, center.y - cosf(toward) * radius * BEACON_NEEDLE_SHARE);
        hud.line(center, end, NEEDLE_THICKNESS * hud.scale, ROUTE_COLOR);
        char[LINE_CAPACITY] buffer;
        float rise = riseOf(game, route.value);
        char[NAME_CAPACITY] named;
        const(char)[] title = markTitle(game, game.leading.value, named[]);
        const(char)[] label = printed(buffer[], "%.*s: %.0f blocks away, %.0f %s", cast(int) title.length, title.ptr, game.inBlocks(route.value.distance.value), game.inBlocks(fabsf(rise)), textFor(rise >= 0, "up", "down"));
        float wide = hud.textWidth(label) + 2 * hud.padding();
        ScreenPoint at = hud.place(Anchor.bottomRight, wide, hud.atlas.lineHeight);
        hud.rect(center.x + radius - wide, at.y, wide, hud.atlas.lineHeight, PANEL);
        hud.opening(center.x + radius - wide + hud.padding(), at.y, label, ROUTE_COLOR);
    }
    Maybe!float nearest;
    foreach (beacon; game.beacons.slice()) {
        BeaconSighting sighting = game.sightingOf(beacon);
        float toward = game.yawToward(sighting.direction).value;
        ScreenPoint end = ScreenPoint(center.x - sinf(toward) * radius * BEACON_NEEDLE_SHARE, center.y - cosf(toward) * radius * BEACON_NEEDLE_SHARE);
        hud.line(center, end, NEEDLE_THICKNESS * hud.scale, CYAN);
        if (!nearest.exists || sighting.distance.value < nearest.value) {
            nearest = Maybe!float.of(sighting.distance.value);
        }
    }
    if (nearest.exists) {
        char[NAME_CAPACITY] buffer;
        const(char)[] label = printed(buffer[], "%.0f blocks", game.inBlocks(nearest.value));
        float wide = hud.textWidth(label) + 2 * hud.padding();
        ScreenPoint at = hud.place(Anchor.bottomRight, wide, hud.atlas.lineHeight);
        hud.rect(center.x + radius - wide, at.y, wide, hud.atlas.lineHeight, PANEL);
        hud.text(center.x + radius - wide + hud.padding(), at.y, label, CYAN);
    }
}
