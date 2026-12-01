module plugins.game.records;

import core.stdc.math : fabsf, floorf, roundf, sinf;
import base.array : Array;
import base.hashmap : FIBONACCI_MULTIPLIER;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : PI, higherOf, lowerOf;
import base.splitmix : SplitMix;
import base.stdio : printed;
import base.units : Time;
import common.content.graph : ContentGraph, PROBLEM_CAPACITY, targetOf;
import common.material : MATERIAL_KIND, MaterialSet, has, including, materialOfNode;
import common.node : ChunkId;
import plugins.api.api : Material;
import plugins.api.content : ContentRef, Holder;
import plugins.crafting.crafting : Insight, Upgrade;
import plugins.game.around : BlockSearch, BlockSpot, searchAround;
import plugins.game.bindings : Rules;
import plugins.game.game : Game, Label, NameOwner, UiAction, UiKind;
import plugins.game.hud : Box, CYAN, Column, DIM, Hud, LINE_CAPACITY, Panel, RED, WHITE;
import plugins.game.save : Reader, Remap, Section, Writer;
import plugins.game.screens : actOn, buttonRow, isNaming, titled, typedName;

enum string INSTRUMENT_KIND = "instrument";
enum string PARTS_INSIGHT = "game:the-parts";
enum string PENCIL_UPGRADE = "game:pencil";
enum string GAUGE_SENSE_UPGRADE = "game:gauge-sense";
enum string GAUGE_SENSE_INSIGHT = "game:caught-lies";
enum uint LIES_FOR_SENSE = 3;
enum string FAILING_PART = "game:failing-part";

bool isFailingInside(ref const Game game, BlockSpot spot) {
    Maybe!Material there = game.materialAt(spot.chunk, spot.cell);
    if (!there.exists || !isGauge(there.value) || isMeter(*instrumentOf(there.value))) {
        return false;
    } else {
        Reading reading = readingOf(*instrumentOf(there.value), spot.chunk, spot.cell, game.time);
        return hasPartOver(reading, instrumentOf(there.value).limit);
    }
}
enum string RECORDS_SECTION = "game:records";
enum uint MOST_PARTS = 6;
enum uint MOST_LOG_ROWS = 1 << 12;
enum ulong GAUGE_SALT = 0x4741_5547_4553;
enum uint PLACE_CORNER_SHIFT = 32;
enum float SHOWN_STEPS = 10;
enum uint GAUGE_STEPS = 7;
enum uint SECONDS_IN_A_MINUTE = 60;
enum uint SERIES_ROWS = 3;
enum float SECONDS_IN_AN_HOUR = 3600;
enum ulong DRIFT_SALT = 0x44_5249_4654;
enum float LEAST_DRIFT_SHARE = 0.5f;
enum uint NOTE_COLUMNS = 6;

struct Instrument {
    const(char)[] title;
    const(char)[] part;
    const(char)[] unit;
    float nominal;
    float spread;
    float limit;
    Time period;
    float faultShare;
    uint parts;
    float driftPerHour;
}

struct Trim {
    ChunkId chunk;
    uint cell;
    Time at;
}

struct Reading {
    float[MOST_PARTS] parts;
    float average;
    uint count;
}

enum Provenance : ubyte {
    measured,
    filled,
    derived,
}

enum PointShape : ubyte {
    solid,
    hollow,
    bar,
}

struct LogRow {
    ChunkId book;
    uint cell;
    Time at;
    float seen;
    Material gauge;
    Label note;
    Provenance provenance;
}

PointShape shapeOf(Provenance provenance) {
    final switch (provenance) {
        case Provenance.measured:
            return PointShape.solid;
        case Provenance.filled:
            return PointShape.hollow;
        case Provenance.derived:
            return PointShape.bar;
    }
}

string wordOf(Provenance provenance) {
    final switch (provenance) {
        case Provenance.measured:
            return "measured";
        case Provenance.filled:
            return "filled in";
        case Provenance.derived:
            return "derived";
    }
}

__gshared Array!Instrument instruments;
__gshared Array!(MaybeIndex!uint) instrumentOfMaterial;
__gshared MaterialSet gauges;
__gshared MaterialSet references;
__gshared Array!(MaybeIndex!uint) referencedByMaterial;
__gshared MaterialSet logbooks;
__gshared Insight partsInsight;
__gshared Insight gaugeSenseInsight;
__gshared Upgrade pencilUpgrade;
__gshared Upgrade gaugeSenseUpgrade;
__gshared Material failingPart;
__gshared uint gaugeScreen;
__gshared uint logbookScreen;

bool isGauge(Material material) {
    return instrumentOfMaterial.ptr[material.id].exists;
}

bool isLogbook(Material material) {
    return logbooks.has(material);
}

bool hasRoomUnderLimit(ref const Instrument instrument) {
    return (instrument.limit - instrument.nominal) * (1 - 1.0f / instrument.parts) > instrument.spread * (1 + 2.0f / instrument.parts);
}

void addInstrument(ref ContentGraph graph, uint node) {
    ContentRef at = ContentRef(node, Holder.node);
    Instrument made = Instrument(graph.textAt(at, "title"), graph.textAt(at, "part"), graph.textAt(at, "unit"), cast(float) graph.number(at, "nominal"), cast(float) graph.number(at, "spread"), cast(float) graph.number(at, "limit"), Time(cast(float) graph.number(at, "swing-seconds")), cast(float) graph.number(at, "fault-share"), cast(uint) graph.number(at, "parts"), cast(float) graph.number(at, "drift-per-hour"));
    if (made.faultShare > 0 && !hasRoomUnderLimit(made)) {
        char[PROBLEM_CAPACITY] buffer;
        const(char)[] name = graph.nameOf(node);
        graph.report(graph.nodes.ptr[node].owner, printed(buffer[], "the average of '%.*s' could pass its limit with one part over it; widen the limit or narrow the spread", cast(int) name.length, name.ptr));
    }
    instruments.append(made);
}

void buildRecords(ref ContentGraph graph) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, INSTRUMENT_KIND)) {
            addInstrument(graph, node);
        }
    }
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            MaybeIndex!uint shown = targetOf(graph, node, INSTRUMENT_KIND);
            if (shown.exists) {
                instrumentOfMaterial.append(MaybeIndex!uint.of(graph.ordinalOf(shown.value)));
                gauges = gauges.including(graph.materialOfNode(node));
            } else {
                instrumentOfMaterial.append(MaybeIndex!uint.init);
            }
            MaybeIndex!uint certifies = targetOf(graph, node, "reference-for");
            if (certifies.exists) {
                referencedByMaterial.append(MaybeIndex!uint.of(graph.ordinalOf(certifies.value)));
                references = references.including(graph.materialOfNode(node));
            } else {
                referencedByMaterial.append(MaybeIndex!uint.init);
            }
            if (graph.number(ContentRef(node, Holder.node), "logbook") != 0) {
                logbooks = logbooks.including(graph.materialOfNode(node));
            }
        }
    }
    partsInsight = Insight(cast(ubyte) graph.ordinalOf(graph.nodeNamed(PARTS_INSIGHT).value));
    gaugeSenseInsight = Insight(cast(ubyte) graph.ordinalOf(graph.nodeNamed(GAUGE_SENSE_INSIGHT).value));
    pencilUpgrade = Upgrade(cast(ubyte) graph.ordinalOf(graph.nodeNamed(PENCIL_UPGRADE).value));
    gaugeSenseUpgrade = Upgrade(cast(ubyte) graph.ordinalOf(graph.nodeNamed(GAUGE_SENSE_UPGRADE).value));
    failingPart = graph.materialOfNode(graph.nodeNamed(FAILING_PART).value);
}

bool isGreenWashed(ref const Instrument instrument, ref const Reading reading) {
    return reading.average <= instrument.limit && hasPartOver(reading, instrument.limit);
}

bool isLyingGauge(ref const Game game, BlockSpot spot) {
    Maybe!Material there = game.materialAt(spot.chunk, spot.cell);
    if (!there.exists || !isGauge(there.value)) {
        return false;
    } else {
        const(Instrument)* instrument = instrumentOf(there.value);
        if (isMeter(*instrument)) {
            return fabsf(driftOf(game, *instrument, spot)) > instrument.spread;
        } else {
            Reading reading = readingOf(*instrument, spot.chunk, spot.cell, game.time);
            return isGreenWashed(*instrument, reading);
        }
    }
}

bool isCaught(ref const Game game, BlockSpot spot) {
    size_t index = 0;
    while (index < game.caught.length && game.caught.ptr[index] != spot) {
        index += 1;
    }
    return index < game.caught.length;
}

bool hasLogbookNear(ref const Game game, BlockSpot spot) {
    BlockSearch search = searchAround(game, spot, GAUGE_STEPS, logbooks);
    bool found = search.found.length > 0;
    search.release();
    return found;
}

void catchLie(ref Game game, BlockSpot spot) {
    if (!isCaught(game, spot)) {
        game.caught.append(spot);
        if (game.caught.length >= LIES_FOR_SENSE) {
            game.learn(gaugeSenseInsight);
        }
    }
}

void writeMeterAgainstReference(ref Game game, uint index) {
    BlockSpot meter = BlockSpot(game.machine, game.machineCell);
    if (canWriteDown(game) && hasLogbookNear(game, meter) && isLyingGauge(game, meter)) {
        catchLie(game, meter);
    }
}

const(Instrument)* instrumentOf(Material material) {
    return &instruments.ptr[instrumentOfMaterial.ptr[material.id].value];
}

Reading readingOf(ref const Instrument instrument, ChunkId chunk, uint cell, Time time) {
    ulong place = (cast(ulong) chunk.corner << PLACE_CORNER_SHIFT) | cell;
    SplitMix rng = SplitMix(chunk.node.spice() ^ GAUGE_SALT ^ ((place + 1) * FIBONACCI_MULTIPLIER));
    bool faulty = rng.roll() < instrument.faultShare;
    uint failing = cast(uint)(rng.next() % instrument.parts);
    Reading made;
    made.count = instrument.parts;
    float sum = 0;
    foreach (index; 0 .. instrument.parts) {
        float base = 2 * rng.roll() - 1;
        float swing = rng.roll();
        float phase = rng.roll();
        float value = instrument.nominal + instrument.spread / 2 * (base + swing * sinf(2 * PI * (time.value / instrument.period.value + phase)));
        if (faulty && index == failing) {
            value += instrument.limit - instrument.nominal + 2 * instrument.spread;
        }
        made.parts[index] = value;
        sum += value;
    }
    made.average = sum / instrument.parts;
    return made;
}

float shownValue(float value) {
    return roundf(value * SHOWN_STEPS) / SHOWN_STEPS;
}

bool hasPartOver(ref const Reading reading, float limit) {
    uint index = 0;
    while (index < reading.count && !(reading.parts[index] > limit)) {
        index += 1;
    }
    return index < reading.count;
}

bool isMeter(ref const Instrument instrument) {
    return instrument.driftPerHour > 0;
}

bool hasReference(ref const Game game, BlockSpot meter, uint instrument) {
    BlockSearch search = searchAround(game, meter, GAUGE_STEPS, references);
    size_t index = 0;
    while (index < search.found.length && referencedByMaterial.ptr[search.found.ptr[index].material.id].value != instrument) {
        index += 1;
    }
    bool found = index < search.found.length;
    search.release();
    return found;
}

MaybeIndex!uint trimOf(ref const Game game, BlockSpot meter) {
    uint index = 0;
    while (index < game.trims.length && !(game.trims.ptr[index].chunk == meter.chunk && game.trims.ptr[index].cell == meter.cell)) {
        index += 1;
    }
    if (index < game.trims.length) {
        return MaybeIndex!uint.of(index);
    } else {
        return MaybeIndex!uint.init;
    }
}

float driftOf(ref const Game game, ref const Instrument instrument, BlockSpot meter) {
    ulong place = (cast(ulong) meter.chunk.corner << PLACE_CORNER_SHIFT) | meter.cell;
    SplitMix rng = SplitMix(meter.chunk.node.spice() ^ DRIFT_SALT ^ ((place + 1) * FIBONACCI_MULTIPLIER));
    float way = -1;
    if (rng.roll() < 0.5f) {
        way = 1;
    }
    float share = LEAST_DRIFT_SHARE + (1 - LEAST_DRIFT_SHARE) * rng.roll();
    MaybeIndex!uint trimmed = trimOf(game, meter);
    Time since = game.time;
    if (trimmed.exists) {
        since = game.time - game.trims.ptr[trimmed.value].at;
    }
    return way * share * instrument.driftPerHour * since.value / SECONDS_IN_AN_HOUR;
}

Reading meterReading(ref const Game game, Material material, BlockSpot meter) {
    const(Instrument)* instrument = instrumentOf(material);
    Reading made = readingOf(*instrument, meter.chunk, meter.cell, game.time);
    if (hasReference(game, meter, instrumentOfMaterial.ptr[material.id].value)) {
        made.parts[0 .. made.count] = instrument.nominal;
        made.average = instrument.nominal;
    }
    float drift = driftOf(game, *instrument, meter);
    foreach (ref part; made.parts[0 .. made.count]) {
        part += drift;
    }
    made.average += drift;
    return made;
}

Maybe!Reading gaugeReading(ref const Game game, ChunkId chunk, uint cell) {
    Maybe!Material there = game.materialAt(chunk, cell);
    if (!there.exists || !isGauge(there.value)) {
        return Maybe!Reading.init;
    } else if (isMeter(*instrumentOf(there.value))) {
        return Maybe!Reading.of(meterReading(game, there.value, BlockSpot(chunk, cell)));
    } else {
        return Maybe!Reading.of(readingOf(*instrumentOf(there.value), chunk, cell, game.time));
    }
}

bool trimMeter(ref Game game, BlockSpot meter) {
    Maybe!Material there = game.materialAt(meter.chunk, meter.cell);
    if (!there.exists || !isGauge(there.value) || !hasReference(game, meter, instrumentOfMaterial.ptr[there.value.id].value)) {
        return false;
    } else {
        MaybeIndex!uint trimmed = trimOf(game, meter);
        if (trimmed.exists) {
            game.trims.ptr[trimmed.value].at = game.time;
        } else {
            game.trims.append(Trim(meter.chunk, meter.cell, game.time));
        }
        return true;
    }
}

void trimOpen(ref Game game, uint index) {
    trimMeter(game, BlockSpot(game.machine, game.machineCell));
}

void buildMeterRows(ref Hud hud, ref const Game game, ref Panel panel, Material material) {
    BlockSpot meter = BlockSpot(game.machine, game.machineCell);
    MaybeIndex!uint trimmed = trimOf(game, meter);
    if (trimmed.exists) {
        char[LINE_CAPACITY] buffer;
        uint seconds = cast(uint) floorf(game.trims.ptr[trimmed.value].at.value);
        hud.row(panel, printed(buffer[], "last trimmed at %u:%02u", seconds / SECONDS_IN_A_MINUTE, seconds % SECONDS_IN_A_MINUTE), DIM);
    } else {
        hud.row(panel, "never trimmed", DIM);
    }
    if (hasReference(game, meter, instrumentOfMaterial.ptr[material.id].value)) {
        buttonRow(hud, panel, "trim against the reference", Maybe!UiAction.of(actOn(&trimOpen, 0)));
        if (canWriteDown(game) && hasLogbookNear(game, meter)) {
            buttonRow(hud, panel, "write it in the logbook beside the reference", Maybe!UiAction.of(actOn(&writeMeterAgainstReference, 0)));
        }
    } else {
        buttonRow(hud, panel, "no reference is within reach", Maybe!UiAction.init);
    }
}

Maybe!BlockSpot gaugeBeside(ref const Game game, BlockSpot book) {
    BlockSearch search = searchAround(game, book, GAUGE_STEPS, gauges);
    Maybe!BlockSpot nearest;
    if (search.found.length > 0) {
        nearest = Maybe!BlockSpot.of(search.found.ptr[0].at);
    }
    search.release();
    return nearest;
}

bool canWriteDown(ref const Game game) {
    return game.rules == Rules.creative || game.owned.has(pencilUpgrade.id);
}

bool isOfBook(ref const LogRow row, ChunkId chunk, uint cell) {
    return row.book == chunk && row.cell == cell;
}

bool writeRow(ref Game game) {
    if (!game.gaugeNear.exists || !canWriteDown(game) || game.logRows.length == MOST_LOG_ROWS) {
        return false;
    } else {
        BlockSpot spot = game.gaugeNear.value;
        Maybe!Reading reading = gaugeReading(game, spot.chunk, spot.cell);
        if (!reading.exists) {
            return false;
        } else {
            game.logRows.append(LogRow(game.machine, game.machineCell, game.time, shownValue(reading.value.average), game.materialAt(spot.chunk, spot.cell).value));
            return true;
        }
    }
}

struct Gap {
    uint before;
    uint after;
}

Maybe!Gap lastGap(ref const Game game, ChunkId chunk, uint cell) {
    Maybe!uint before;
    Maybe!uint after;
    foreach (index; 0 .. cast(uint) game.logRows.length) {
        const(LogRow)* row = &game.logRows.ptr[index];
        if (isOfBook(*row, chunk, cell) && row.provenance == Provenance.measured) {
            before = after;
            after = Maybe!uint.of(index);
        }
    }
    if (before.exists && after.exists) {
        return Maybe!Gap.of(Gap(before.value, after.value));
    } else {
        return Maybe!Gap.init;
    }
}

bool writeBetween(ref Game game, Provenance provenance) {
    Maybe!Gap gap = lastGap(game, game.machine, game.machineCell);
    if (!gap.exists || !canWriteDown(game) || game.logRows.length == MOST_LOG_ROWS) {
        return false;
    } else {
        LogRow before = game.logRows.ptr[gap.value.before];
        LogRow after = game.logRows.ptr[gap.value.after];
        LogRow made = before;
        made.at = Time((before.at.value + after.at.value) / 2);
        made.note = Label.init;
        made.provenance = provenance;
        if (provenance == Provenance.derived) {
            made.seen = shownValue((before.seen + after.seen) / 2);
        }
        game.logRows.append(made);
        return true;
    }
}

void fillIn(ref Game game, uint index) {
    writeBetween(game, Provenance.filled);
}

void deriveBetween(ref Game game, uint index) {
    writeBetween(game, Provenance.derived);
}

void drawPoint(ref Hud hud, float x, float y, float side, PointShape shape) {
    final switch (shape) {
        case PointShape.solid:
            hud.rect(x - side / 2, y - side / 2, side, side, CYAN);
            break;
        case PointShape.hollow:
            hud.outline(Box(x - side / 2, y - side / 2, side, side), hud.scale, WHITE);
            break;
        case PointShape.bar:
            hud.rect(x - side / 2, y - hud.scale / 2, side, hud.scale, DIM);
            break;
    }
}

void drawSeries(ref Hud hud, ref const Game game, ref Panel panel) {
    float earliest = float.infinity;
    float latest = -float.infinity;
    float least = float.infinity;
    float most = -float.infinity;
    uint points = 0;
    foreach (ref row; game.logRows.slice()) {
        if (isOfBook(row, game.machine, game.machineCell)) {
            earliest = lowerOf(earliest, row.at.value);
            latest = higherOf(latest, row.at.value);
            least = lowerOf(least, row.seen);
            most = higherOf(most, row.seen);
            points += 1;
        }
    }
    if (points > 1 && panel.takes(SERIES_ROWS)) {
        float side = hud.padding() * 2;
        float wide = panel.width - side;
        float high = SERIES_ROWS * panel.row - side;
        foreach (ref row; game.logRows.slice()) {
            if (isOfBook(row, game.machine, game.machineCell)) {
                float across = (row.at.value - earliest) / higherOf(latest - earliest, 1.0f);
                float up = (row.seen - least) / higherOf(most - least, 1 / SHOWN_STEPS);
                drawPoint(hud, panel.x + side / 2 + across * wide, panel.y + side / 2 + (1 - up) * high, side, shapeOf(row.provenance));
            }
        }
        foreach (_; 0 .. SERIES_ROWS) {
            panel.advance();
        }
    }
}

void dropRows(ref Game game, ChunkId chunk, uint cell) {
    size_t kept = 0;
    foreach (index; 0 .. game.logRows.length) {
        if (!isOfBook(game.logRows.ptr[index], chunk, cell)) {
            game.logRows.ptr[kept] = game.logRows.ptr[index];
            kept += 1;
        }
    }
    game.logRows.length = kept;
}

void openDetail(ref Game game, uint index) {
    game.sheet = 1;
    Maybe!Material there = game.materialAt(game.machine, game.machineCell);
    Maybe!Reading reading = gaugeReading(game, game.machine, game.machineCell);
    if (reading.exists && isGreenWashed(*instrumentOf(there.value), reading.value)) {
        game.learn(partsInsight);
        catchLie(game, BlockSpot(game.machine, game.machineCell));
    }
}

void writeDown(ref Game game, uint index) {
    writeRow(game);
}

void noteRow(ref Game game, uint row) {
    game.startNaming(NameOwner.logRow, row, game.logRows.ptr[row].note);
}

uint verdictColor(float value, float limit) {
    if (value > limit) {
        return RED;
    } else {
        return CYAN;
    }
}

string verdictWord(float value, float limit) {
    if (value > limit) {
        return "over its limit";
    } else {
        return "green";
    }
}

void buildGauge(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    Maybe!Reading reading = gaugeReading(game, game.machine, game.machineCell);
    if (!reading.exists) {
        titled(hud, area, "that gauge is gone", "close", closing);
    } else {
        const(Instrument)* instrument = instrumentOf(game.materialAt(game.machine, game.machineCell).value);
        Box content = titled(hud, area, instrument.title, "close", closing);
        Panel panel = hud.scrollPanel(content, Column.first);
        char[LINE_CAPACITY] buffer;
        float average = shownValue(reading.value.average);
        string verdict = verdictWord(average, instrument.limit);
        hud.row(panel, printed(buffer[], "average %.1f %.*s: %.*s", cast(double) average, cast(int) instrument.unit.length, instrument.unit.ptr, cast(int) verdict.length, verdict.ptr), verdictColor(average, instrument.limit));
        hud.row(panel, printed(buffer[], "limit %.1f %.*s", cast(double) instrument.limit, cast(int) instrument.unit.length, instrument.unit.ptr), DIM);
        if (isMeter(*instrument)) {
            buildMeterRows(hud, game, panel, game.materialAt(game.machine, game.machineCell).value);
        } else if (game.sheet == 0) {
            buttonRow(hud, panel, "open the detail", Maybe!UiAction.of(actOn(&openDetail, 0)));
        } else {
            foreach (index; 0 .. reading.value.count) {
                float part = shownValue(reading.value.parts[index]);
                hud.row(panel, printed(buffer[], "%.*s %u: %.1f %.*s", cast(int) instrument.part.length, instrument.part.ptr, index + 1, cast(double) part, cast(int) instrument.unit.length, instrument.unit.ptr), verdictColor(reading.value.parts[index], instrument.limit));
            }
        }
        hud.closeScroll(panel, content, Column.first);
    }
}

const(char)[] rowText(ref const LogRow row, char[] buffer) {
    const(Instrument)* instrument = instrumentOf(row.gauge);
    uint seconds = cast(uint) floorf(row.at.value);
    string kind = "";
    if (row.provenance != Provenance.measured) {
        kind = wordOf(row.provenance);
    }
    return printed(buffer, "%u:%02u  %.*s  %.1f %.*s  %.*s  %.*s", seconds / SECONDS_IN_A_MINUTE, seconds % SECONDS_IN_A_MINUTE, cast(int) instrument.title.length, instrument.title.ptr, cast(double) row.seen, cast(int) instrument.unit.length, instrument.unit.ptr, cast(int) kind.length, kind.ptr, cast(int) row.note.length, row.note.text.ptr);
}

void buildLogbook(ref Hud hud, ref const Game game, Box area) {
    UiAction closing = {kind: UiKind.close};
    Box content = titled(hud, area, "logbook", "close", closing);
    Panel panel = hud.scrollPanel(content, Column.first);
    drawSeries(hud, game, panel);
    uint written = 0;
    foreach (index; 0 .. cast(uint) game.logRows.length) {
        const(LogRow)* row = &game.logRows.ptr[index];
        if (isOfBook(*row, game.machine, game.machineCell)) {
            written += 1;
            if (panel.takes(1)) {
                char[LINE_CAPACITY] buffer;
                char[LINE_CAPACITY] typing;
                const(char)[] shown = rowText(*row, buffer[]);
                if (isNaming(game, NameOwner.logRow, index)) {
                    shown = typedName(game, typing[]);
                }
                float button = hud.columns(NOTE_COLUMNS);
                hud.clippedText(panel.x, panel.y, panel.width - button - hud.padding(), shown, WHITE);
                hud.button(Box(panel.x + panel.width - button, panel.y, button, panel.row - hud.scale), "note", Maybe!UiAction.of(actOn(&noteRow, index)));
                panel.advance();
            }
        }
    }
    if (written == 0) {
        hud.row(panel, "nothing is written here yet", DIM);
    }
    if (!canWriteDown(game)) {
        buttonRow(hud, panel, "you have no pencil", Maybe!UiAction.init);
    } else if (!game.gaugeNear.exists) {
        buttonRow(hud, panel, "no gauge is within reach of this book", Maybe!UiAction.init);
    } else {
        buttonRow(hud, panel, "write down what the gauge shows", Maybe!UiAction.of(actOn(&writeDown, 0)));
    }
    if (canWriteDown(game) && lastGap(game, game.machine, game.machineCell).exists) {
        buttonRow(hud, panel, "fill in a reading between the last two", Maybe!UiAction.of(actOn(&fillIn, 0)));
        buttonRow(hud, panel, "work out the value between them", Maybe!UiAction.of(actOn(&deriveBetween, 0)));
    }
    hud.closeScroll(panel, content, Column.first);
}

void openLogbook(ref Game game) {
    game.gaugeNear = gaugeBeside(game, BlockSpot(game.machine, game.machineCell));
    game.openMachine(logbookScreen);
}

void writeRecords(ref const Game game, ref Writer writer) {
    uint count = cast(uint) game.logRows.length;
    writer.put(count);
    writer.putAll(game.logRows.slice());
    uint trimmed = cast(uint) game.trims.length;
    writer.put(trimmed);
    writer.putAll(game.trims.slice());
    uint caught = cast(uint) game.caught.length;
    writer.put(caught);
    writer.putAll(game.caught.slice());
}

void readRecords(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count) && count <= MOST_LOG_ROWS;
    uint taken = 0;
    while (whole && taken < count) {
        LogRow row;
        whole = reader.take(row);
        if (whole) {
            row.gauge = remap.material(row.gauge);
            if (isGauge(row.gauge)) {
                game.logRows.append(row);
            }
        }
        taken += 1;
    }
    uint trimmed;
    whole = whole && reader.take(trimmed) && trimmed <= MOST_LOG_ROWS;
    uint read = 0;
    while (whole && read < trimmed) {
        Trim trim;
        whole = reader.take(trim);
        if (whole) {
            game.trims.append(trim);
        }
        read += 1;
    }
    uint caught;
    whole = whole && reader.take(caught) && caught <= MOST_LOG_ROWS;
    uint kept = 0;
    while (whole && kept < caught) {
        BlockSpot spot;
        whole = reader.take(spot);
        if (whole) {
            game.caught.append(spot);
        }
        kept += 1;
    }
}

immutable Section RECORDS = Section(RECORDS_SECTION, &writeRecords, &readRecords);
