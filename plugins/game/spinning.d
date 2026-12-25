module plugins.game.spinning;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : clamped;
import base.stdio : printed;
import common.content.graph : ContentGraph;
import common.material : MATERIAL_KIND;
import common.worldgen.blueprint : Blueprint, LineKey, Spun, Zone;
import common.worldgen.zones : ZoneAt, zoneAt;
import contract.content : ContentRef, Holder;
import contract.material : Material;
import plugins.game.around : BlockSpot;
import plugins.game.game : Game;
import plugins.game.hud : Box, Column, DIM, Hud, LINE_CAPACITY, Panel, WHITE;
import plugins.game.input : CLOSE_LABEL;
import plugins.game.save : Reader, Remap, Section, Writer;
import plugins.game.ui : UiAction, UiKind;
import plugins.game.weighing : weightText;
import plugins.game.widgets : actOn, buttonRow, titled;

enum string SPINS_SECTION = "game:spins";
enum uint MOST_SPINS = 1 << 10;
enum float MOST_SPIN_CHANGE = 2;
enum float COARSE_SECONDS = 1;
enum float FINE_SECONDS = 0.1f;

enum SpinChange : uint {
    slower,
    faster,
    slightlySlower,
    slightlyFaster,
}

immutable float[SpinChange.max + 1] CHANGE_SECONDS = [SpinChange.slower: COARSE_SECONDS, SpinChange.faster: -COARSE_SECONDS, SpinChange.slightlySlower: FINE_SECONDS, SpinChange.slightlyFaster: -FINE_SECONDS];
immutable string[SpinChange.max + 1] CHANGE_TITLES = [SpinChange.slower: "1 s slower", SpinChange.faster: "1 s faster", SpinChange.slightlySlower: "0.1 s slower", SpinChange.slightlyFaster: "0.1 s faster"];

struct SpinSetting {
    BlockSpot control;
    LineKey line;
    int low;
    int high;
    float built = 0;
    float seconds = 0;

    float share() const {
        return built * built / (seconds * seconds);
    }
}

void buildSpinning(ref ContentGraph graph, ref Array!float turnSeconds) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            turnSeconds.append(cast(float) graph.number(ContentRef(node, Holder.node), "turn-seconds"));
        }
    }
}

bool isSpinControl(ref const Game game, Material material) {
    return game.tables.turnSeconds.ptr[material.id] > 0;
}

MaybeIndex!uint spinOf(ref const Game game, BlockSpot control) {
    uint index = 0;
    while (index < game.spins.length && game.spins.ptr[index].control != control) {
        index += 1;
    }
    if (index < game.spins.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

Maybe!SpinSetting settingAt(ref const Game game, BlockSpot control, Material material) {
    MaybeIndex!uint slot = game.world.graph.slotOf(control.chunk.node);
    if (!slot.exists) {
        return Maybe!SpinSetting.init;
    } else {
        ZoneAt found = game.world.graph.zoneAt(slot.value, game.blockCenter(control.chunk, control.cell));
        if (!found.zone.exists) {
            return Maybe!SpinSetting.init;
        } else {
            const(Blueprint)* blueprint = &game.world.graph.structures.blueprint;
            const(Zone)* zone = &blueprint.zones.ptr[found.zone.value];
            float built = game.tables.turnSeconds.ptr[material.id];
            return Maybe!SpinSetting.of(SpinSetting(control, blueprint.keyOf(found.line), zone.box.low.z, zone.box.high.z, built, built));
        }
    }
}

bool isOfCabin(ref const Zone zone, ref const Zone other, ref const SpinSetting setting) {
    return other.down == zone.down && other.box.low.x == zone.box.low.x && other.box.high.x == zone.box.high.x && other.box.low.y == zone.box.low.y && other.box.high.y == zone.box.high.y && other.box.low.z <= setting.high + 1 && other.box.high.z >= setting.low - 1;
}

void widen(ref SpinSetting setting, ref const Blueprint blueprint, uint line) {
    const(uint)[] onLine = blueprint.zonesOn[line].slice();
    size_t first = 0;
    while (first < onLine.length && !(blueprint.zones.ptr[onLine[first]].box.low.z <= setting.high && blueprint.zones.ptr[onLine[first]].box.high.z >= setting.low)) {
        first += 1;
    }
    if (first < onLine.length) {
        const(Zone)* zone = &blueprint.zones.ptr[onLine[first]];
        uint widened = 1;
        while (widened > 0) {
            widened = 0;
            foreach (index; onLine) {
                const(Zone)* other = &blueprint.zones.ptr[index];
                if (isOfCabin(*zone, *other, setting) && (other.box.low.z < setting.low || other.box.high.z > setting.high)) {
                    if (other.box.low.z < setting.low) {
                        setting.low = other.box.low.z;
                    }
                    if (other.box.high.z > setting.high) {
                        setting.high = other.box.high.z;
                    }
                    widened += 1;
                }
            }
        }
    }
}

void stepSpins(ref Game game) {
    Blueprint* blueprint = &game.world.graph.structures.blueprint;
    blueprint.spun.clear();
    foreach (ref setting; game.spins.slice()) {
        const(uint)* line = blueprint.lineIndex.find(setting.line);
        if (line !is null) {
            widen(setting, *blueprint, *line);
        }
        blueprint.spun.append(Spun(setting.line, setting.low, setting.high, setting.share()));
    }
}

void changeSpin(ref Game game, uint change) {
    BlockSpot control = BlockSpot(game.machine, game.machineCell);
    Maybe!Material there = game.materialAt(control.chunk, control.cell);
    if (there.exists && game.isSpinControl(there.value)) {
        MaybeIndex!uint kept = spinOf(game, control);
        if (!kept.exists) {
            Maybe!SpinSetting made = settingAt(game, control, there.value);
            if (made.exists) {
                game.spins.append(made.value);
                kept = MaybeIndex!uint.of(cast(uint) game.spins.length - 1);
            }
        }
        if (kept.exists) {
            SpinSetting* setting = &game.spins.ptr[kept.value];
            setting.seconds = clamped(setting.seconds + CHANGE_SECONDS[change], setting.built / MOST_SPIN_CHANGE, setting.built * MOST_SPIN_CHANGE);
            stepSpins(game);
        }
    }
}

float secondsAt(ref const Game game, BlockSpot control, Material material) {
    MaybeIndex!uint kept = spinOf(game, control);
    if (kept.exists) {
        return game.spins.ptr[kept.value].seconds;
    } else {
        return game.tables.turnSeconds.ptr[material.id];
    }
}

void buildSpinControl(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    BlockSpot control = BlockSpot(game.machine, game.machineCell);
    Maybe!Material there = game.materialAt(control.chunk, control.cell);
    if (!there.exists || !game.isSpinControl(there.value)) {
        titled(hud, area, "This control is no longer there", CLOSE_LABEL, closing);
    } else {
        Box content = titled(hud, area, "Spin control", CLOSE_LABEL, closing);
        Panel panel = hud.scrollPanel(content, Column.first);
        char[LINE_CAPACITY] buffer;
        hud.row(panel, printed(buffer[], "This cabin turns once every %.1f s.", cast(double) secondsAt(game, control, there.value)), WHITE);
        hud.row(panel, printed(buffer[], "The normal time is %.0f s. Turning faster makes you heavier.", cast(double) game.tables.turnSeconds.ptr[there.value.id]), DIM);
        hud.row(panel, weightText(game, control, buffer[]), WHITE);
        foreach (change; 0 .. cast(uint) CHANGE_TITLES.length) {
            buttonRow(hud, panel, CHANGE_TITLES[change], Maybe!UiAction.of(actOn(&changeSpin, change)));
        }
        hud.closeScroll(panel, content, Column.first);
    }
}

void openSpinControl(ref Game game) {
    game.openAdded(&buildSpinControl);
}

void writeSpins(ref const Game game, ref Writer writer) {
    uint count = cast(uint) game.spins.length;
    writer.put(count);
    writer.putAll(game.spins.slice());
}

void readSpins(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count) && count <= MOST_SPINS;
    uint taken = 0;
    while (whole && taken < count) {
        SpinSetting setting;
        whole = reader.take(setting);
        if (whole) {
            game.spins.append(setting);
        }
        taken += 1;
    }
}

immutable Section SPINS = Section(SPINS_SECTION, &writeSpins, &readSpins);
