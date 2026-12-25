module plugins.pharmacology.panels;

import core.stdc.math : fabsf, floorf, powf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.names : ENUM_NAMES;
import base.numbers : LN_TWO, clamped, higherOf, lowerOf;
import base.stdio : printed;
import base.units : Ratio, Time;
import client.drawing : ScreenPoint;
import common.material : materialCount;
import common.perception : DIALS, Dial, MOST_SENSES, Sense, SenseKind;
import common.worldgen.climate : Climate;
import common.worldgen.lineage : Lineage;
import contract.material : Material;
import plugins.crafting.crafting : Station;
import plugins.crafting.inventory : MOST_STRAINS, SLOT_COUNT, Stack;
import plugins.crafting.items : ItemKind;
import plugins.game.bindings : Action, Rules;
import plugins.game.game : Game;
import plugins.game.hud : Anchor, BAR_BACK_SHARE, Box, CYAN, Column, DIM, Display, GOLD, Hud, LINE_CAPACITY, Panel, RAISED, STRIP_CELLS, WHITE, faded, geneStrip, letterColor, markColor, rgba, stackName;
import plugins.game.input : CAP_CAPACITY, CLOSE_LABEL, Controls, keyCap;
import plugins.game.itemscreen : CRAFT_COLUMNS, buildQueue, buildRecipes, recipeTooltip;
import plugins.game.names : NAME_CAPACITY, displayName, itemName, materialName;
import plugins.game.naming : NameOwner;
import plugins.game.overlays : EFFECT_COLUMNS, Effect, effectLabel, effectsOf;
import plugins.game.ui : Act, UiAction, UiKind;
import plugins.game.widgets : FOLDED_SIGN, UNFOLDED_SIGN, WINDOW_COLUMNS, barRow, buttonRow, centered, frame, heading, typedName;
import plugins.pharmacology.air : AirMix, GAS_COUNT, GAS_NAMES, airOf;
import plugins.pharmacology.assay : SCREENING_TEXTS, hasBit, screeningOf;
import plugins.pharmacology.bench : choose, crossChosen, isBreedable, isChosenBreedable, mutationOddsAt, runOfPick, slotOfPick, spliceChosen, strainPick;
import plugins.pharmacology.breeding : Habits, expressionIn, isPlant, productOf;
import plugins.pharmacology.catalog : CALL_DIGITS, CELL_STATES, callNumber, digitOf;
import plugins.pharmacology.collector : COLLECTION_RATE, MOST_COLLECTED_SECONDS, breatheMachine;
import plugins.pharmacology.compounds : DOSE_SIZE, PLANT_DOSE, chooseCompound, extractionAt, isKnownProduct, isPressable, moleculeName, pressLiving, synthesize, takeDose, testCompound;
import plugins.pharmacology.drips : dripNear, loadDrip;
import plugins.pharmacology.drives : SIGNAL_NAMES;
import plugins.pharmacology.eating : eatingShare, mixtureText;
import plugins.pharmacology.genome : GeneKind, MOST_GENES, Receptor, enzymeOf;
import plugins.pharmacology.kinetics : Species, clearanceOf;
import plugins.pharmacology.living : blockPosition;
import plugins.pharmacology.metabolism : OPERATION_WORK;
import plugins.pharmacology.molecule : Fragment, GRID_CELLS, GRID_SIDE, Molecule, Property, fragmentAt, fragmentCount, isConjugated, rotated;
import plugins.pharmacology.organism : MOST_HYDRATION, Organism;
import plugins.pharmacology.player : toggleReceptors;
import plugins.pharmacology.pocket : Pocket, PocketCell, PocketKind, bindingOf;
import plugins.pharmacology.search : FoundCompound, cycleCatalogCell, gatherCompounds, isFoundBy, searchedText, startSearch, takeFound, toggleCatalogConjugation, toggleShape;
import plugins.pharmacology.signaling : SIGNAL_COUNT;
import plugins.pharmacology.state : CHOSEN_PLANTS, Compound, HISTORY_SAMPLES, LivingReading, Pharma, ReceptorsShown, Ripeness, ShapeFilter, Sight, chosen, chosenCompound, compounds, hasAssay, organism, pharma, pharmacy;
import plugins.pharmacology.synthesis : Reaction, Synthesis, SynthesisRule, actsOnCompounds, synthesisBy, synthesized;
import plugins.pharmacology.tape : Run, isRewritten, ran;

enum float PLOT_SHARE = 0.1f;
enum uint TARGET_COLUMNS = 34;
enum uint ASSAY_POINTS = 48;
enum float LEAST_ASSAY_DECADE = -3;
enum float ASSAY_DECADES = 4;
enum char FIRST_HALF_NAME = 'A';
enum Ratio BINDS_SHOWN = Ratio(0.1f);
enum Ratio HARM_SHOWN = Ratio(0.02f);
enum Ratio TOLERANT_SHOWN = Ratio(0.9f);
enum Ratio LASTING_SHOWN = Ratio(0.02f);
enum uint BENCH_FIXED_ROWS = 5;
enum uint BUTTON_COUNT = 3;
enum uint TWO_COLUMNS = 60;
enum string BODY_NAME = "Body";
enum string ASSAY_HINT = "Use an assay kit, made at a lab, to see what it does to you.";
enum size_t EFFECTS_CAPACITY = 512;
enum uint BODY_COLUMNS = 116;
enum uint TOLD_ROWS = 4;
enum uint CATALOG_ROWS = TOLD_ROWS + 4;
immutable string[CELL_STATES] PIECE_LETTERS = ["", "o", "B", "C", "BC", "P", "BP", "CP", "BCP"];
enum float CATALOG_CELL_ROWS = 1.2f;
enum uint LEAST_SHADE = 60;
enum uint SHADE_SPAN = 190;
enum uint WALL_SHADE = rgba(70, 72, 84, 255);
enum uint TRACE_ROWS = 4;
enum uint NAME_COLUMNS = 7;
enum uint ROW_BAR_COLUMNS = 10;
enum uint LEAST_TEXT_COLUMNS = 12;
enum float BAR_DOSES = 2;
enum float TURN_SHARE = 0.3f;
enum Ratio HELD_SHOWN = Ratio(0.01f);
enum uint PLANTS_SHOWN = 3;
enum uint LEAST_FEELING_BAR = 6;
enum string WIDEST_HELD = "9.9 doses in the stomach, half-life 999 s";
enum string WIDEST_RECEPTOR = "100% full, sensitivity 100%, aftereffect 100%";
immutable uint[SIGNAL_COUNT] SIGNAL_COLORS = [rgba(170, 200, 255, 255), rgba(255, 140, 200, 255), rgba(255, 210, 100, 255)];

UiAction acting(Act act, uint index) {
    UiAction made = {kind: UiKind.act, index: index, act: act};
    return made;
}

void actPress(ref Game game, uint pick) {
    game.inventory.slots[slotOfPick(pick)].bringToTop(runOfPick(pick));
    pressLiving(game, slotOfPick(pick));
}

void actCross(ref Game game, uint index) {
    crossChosen(game);
}

void actSplice(ref Game game, uint index) {
    spliceChosen(game);
}

void actBreathe(ref Game game, uint index) {
    breatheMachine(game);
}

void actSynthesize(ref Game game, uint synthesis) {
    synthesize(game, Synthesis(cast(ubyte) synthesis));
}

void actTakeDose(ref Game game, uint route) {
    takeDose(game, route);
}

const(char)[] receptorName(ref const Receptor receptor, char[] buffer) {
    buffer[0] = cast(char)(FIRST_HALF_NAME + receptor.firstHalf);
    buffer[1] = cast(char)(FIRST_HALF_NAME + receptor.secondHalf);
    return buffer[0 .. 2];
}

enum Push : ubyte {
    up,
    down,
    blocked,
}

immutable string[Push.max + 1] PUSH_NAMES = [Push.up: "up", Push.down: "down", Push.blocked: "blocked"];

Push pushOf(float efficacy) {
    if (efficacy > 0) {
        return Push.up;
    } else if (efficacy < 0) {
        return Push.down;
    } else {
        return Push.blocked;
    }
}

Ratio occupancyAt(Ratio concentration, Ratio affinity) {
    return Ratio(concentration.value / (concentration.value + affinity.value));
}

bool actsOnAny(Ratio dose, const(Ratio)[] affinity) {
    uint index = 0;
    while (index < affinity.length && !(occupancyAt(dose, affinity[index]) > BINDS_SHOWN)) {
        index += 1;
    }
    return index < affinity.length;
}

const(char)[] bindsOf(Ratio dose, const(Ratio)[] affinity, const(Ratio)[] efficacy, const(Receptor)[] receptors, Ratio danger, char[] buffer) {
    string opening = "Receptors:";
    if (danger.value > 0) {
        opening = "Harmful. Receptors:";
    }
    size_t length = printed(buffer, "%.*s", cast(int) opening.length, opening.ptr).length;
    foreach (index; 0 .. affinity.length) {
        if (occupancyAt(dose, affinity[index]) > BINDS_SHOWN) {
            char[2] name;
            receptorName(receptors[index], name[]);
            string joining = ",";
            if (length == opening.length) {
                joining = "";
            }
            string push = PUSH_NAMES[pushOf(efficacy[index].value)];
            length += printed(buffer[length .. $], "%.*s %c%c %.*s", cast(int) joining.length, joining.ptr, name[0], name[1], cast(int) push.length, push.ptr).length;
        }
    }
    if (length == opening.length && !(danger.value > 0)) {
        return printed(buffer, "No effect on you.");
    } else if (length == opening.length) {
        return printed(buffer, "Harmful, with no other effect.");
    } else {
        return buffer[0 .. length];
    }
}

char lowered(char letter) {
    if (letter >= 'A' && letter <= 'Z') {
        return cast(char)(letter - 'A' + 'a');
    } else {
        return letter;
    }
}

const(char)[] drivenLabel(ref const Game game, Sense sense, float level, char[] buffer) {
    final switch (sense.kind) {
        case SenseKind.channel:
            const(Dial)* dial = &DIALS[sense.index];
            if (level > 0) {
                return dial.raised;
            } else if (dial.least < 0) {
                return dial.lowered;
            } else {
                return null;
            }
        case SenseKind.family:
            if (level > 0) {
                const(char)[] name = displayName(game.loaded.materials.families.ptr[sense.index].name, buffer);
                return printed(buffer[name.length .. $], "%.*s sense on", cast(int) name.length, name.ptr);
            } else {
                return null;
            }
    }
}

size_t listed(const(char)[] label, size_t length, char[] buffer) {
    if (label.length == 0) {
        return 0;
    } else {
        string joining = ", ";
        if (length == 0) {
            joining = "";
        }
        return printed(buffer[length .. $], "%.*s%c%.*s", cast(int) joining.length, joining.ptr, lowered(label[0]), cast(int)(label.length - 1), label.ptr + 1).length;
    }
}

const(char)[] receptorEffects(ref const Game game, ref const Receptor receptor, Push push, char[] buffer) {
    float sign = 1;
    if (push == Push.down) {
        sign = -1;
    }
    size_t length = 0;
    foreach (ref drive; game.pharmacy.drives.receptors.slice()) {
        if (drive.isOn(receptor)) {
            char[LINE_CAPACITY] storage;
            length += listed(drivenLabel(game, drive.sense, sign * drive.gain, storage[]), length, buffer);
        }
    }
    foreach (ref drive; game.pharmacy.drives.catalysts.slice()) {
        if (drive.isOn(receptor) && push != Push.down) {
            length += listed("plants near you grow faster", length, buffer);
        }
    }
    return buffer[0 .. length];
}

void effectRow(ref Hud hud, ref const Game game, ref Panel panel, ref const Receptor receptor, Push push) {
    char[EFFECTS_CAPACITY] effects;
    char[EFFECTS_CAPACITY] buffer;
    char[2] named;
    const(char)[] shown = receptorEffects(game, receptor, push, effects[]);
    if (shown.length > 0) {
        receptorName(receptor, named[]);
        string which = PUSH_NAMES[push];
        hud.row(panel, printed(buffer[], "%c%c %.*s: %.*s", named[0], named[1], cast(int) which.length, which.ptr, cast(int) shown.length, shown.ptr), DIM);
    }
}

const(char)[] makeOf(ref const Game game, Molecule product, char[] buffer) {
    char[NAME_CAPACITY] storage;
    if (isKnownProduct(game, product)) {
        const(char)[] molecule = moleculeName(product, storage[]);
        return printed(buffer, "makes %.*s", cast(int) molecule.length, molecule.ptr);
    } else {
        return printed(buffer, "makes an unknown compound");
    }
}

const(char)[] stackMake(ref const Game game, ref const Stack stack, char[] buffer) {
    return makeOf(game, game.pharmacy.habits.productOf(stack.item.block, stack.strains[0].genes), buffer);
}

ScreenPoint assayPoint(float x, float y, float w, float h, uint point, float affinity) {
    float share = cast(float) point / (ASSAY_POINTS - 1);
    float concentration = powf(10, LEAST_ASSAY_DECADE + share * ASSAY_DECADES);
    float occupied = concentration / (concentration + affinity);
    return ScreenPoint(x + w * share, y + h * (1 - occupied));
}

void assayPlot(ref Hud hud, float x, float y, float w, float h, const(Ratio)[] affinity, const(Ratio)[] efficacy) {
    hud.rect(x, y, w, h, RAISED);
    foreach (index; 0 .. affinity.length) {
        uint color = faded(WHITE, BAR_BACK_SHARE * 2);
        if (efficacy[index].value > 0) {
            color = GOLD;
        } else if (efficacy[index].value < 0) {
            color = CYAN;
        }
        foreach (point; 1 .. ASSAY_POINTS) {
            hud.line(assayPoint(x, y, w, h, point - 1, affinity[index].value), assayPoint(x, y, w, h, point, affinity[index].value), hud.scale, color);
        }
    }
}

Ratio busy(ref const Game game) {
    return eatingShare(game);
}

bool target(ref Hud hud, ref const Game game, ref const Controls controls, const(char)[] name) {
    const(Pharma)* own = &pharma(game);
    if (own.sight != Sight.living) {
        return false;
    } else {
        char[LINE_CAPACITY] growthBuffer;
        char[EFFECTS_CAPACITY] effectBuffer;
        char[LINE_CAPACITY] carryBuffer;
        char[NAME_CAPACITY] storage;
        char[CAP_CAPACITY] cap;
        const(LivingReading)* reading = &own.living;
        const(char)[] mine = keyCap(controls.bindings.keys[Action.mine].slice(), cap[]);
        const(Ratio)[] affinity = reading.affinity[0 .. reading.receptors];
        float plot = PLOT_SHARE * hud.height;
        uint plotRows = cast(uint)(plot / hud.rowHeight()) + 1;
        if (!actsOnAny(PLANT_DOSE, affinity)) {
            plotRows = 0;
        }
        char[LINE_CAPACITY] mixed;
        char[LINE_CAPACITY] listed;
        const(char)[] make = makeOf(game, reading.product, storage[]);
        if (isKnownProduct(game, reading.product)) {
            const(char)[] made = mixtureText(game, reading.mixture, listed[]);
            make = printed(mixed[], "makes %.*s", cast(int) made.length, made.ptr);
        }
        const(char)[] growth;
        final switch (reading.growth) {
            case Ripeness.wild:
                growth = make;
                break;
            case Ripeness.ripe:
                growth = printed(growthBuffer[], "%.*s. Ripe. This climate suits it %.0f%%.", cast(int) make.length, make.ptr, cast(double) reading.fit.value * 100);
                break;
            case Ripeness.growing:
                growth = printed(growthBuffer[], "%.*s. Ripe in %.0f s.", cast(int) make.length, make.ptr, cast(double) reading.left.value);
                break;
        }
        const(char)[] effect = "Put it in an extract press to see what it makes.";
        if (hasAssay(game)) {
            effect = bindsOf(PLANT_DOSE, affinity, reading.efficacy[0 .. reading.receptors], own.organism.receptors.slice(), reading.danger, effectBuffer[]);
        } else if (isKnownProduct(game, reading.product)) {
            effect = ASSAY_HINT;
        }
        const(char)[] carry = printed(carryBuffer[], "%.*s Pick up", cast(int) mine.length, mine.ptr);
        float w = hud.panelWidth(hud.columns(TARGET_COLUMNS));
        uint rows = hud.linesIn(name, w) + hud.linesIn(growth, w) + hud.linesIn(effect, w) + hud.linesIn(carry, w);
        Panel panel = hud.openPanel(Anchor.topRight, hud.columns(TARGET_COLUMNS), rows + 1 + plotRows);
        hud.row(panel, name, WHITE);
        if (panel.takes(1)) {
            geneStrip(hud, panel.x, panel.y, hud.atlas.lineHeight / 2, reading.genes);
            panel.advance();
        }
        hud.row(panel, growth, CYAN);
        hud.row(panel, effect, DIM);
        hud.row(panel, carry, DIM);
        if (plotRows > 0 && panel.left >= plotRows) {
            assayPlot(hud, panel.x, panel.y, panel.width, plot, affinity, reading.efficacy[0 .. reading.receptors]);
        }
        return true;
    }
}

void compoundList(ref Hud hud, ref const Game game, ref Panel panel) {
    char[NAME_CAPACITY] storage;
    char[LINE_CAPACITY] buffer;
    heading(hud, panel, "Your compounds");
    if (game.compounds.length == 0) {
        hud.row(panel, "None. Use an extract press to get extract from living blocks.", WHITE);
    }
    foreach (index, ref compound; game.compounds.slice()) {
        if (panel.takes(1)) {
            Box line = Box(panel.x, panel.y, panel.width, panel.row);
            bool picked = game.chosenCompound.exists && game.chosenCompound.value == index;
            if (picked) {
                hud.rect(line.x, line.y, line.w, line.h - hud.scale, RAISED);
            }
            const(char)[] name = moleculeName(compound.molecule, storage[]);
            Panel written = Panel(panel.x, panel.y, panel.row, panel.width, 1);
            hud.row(written, printed(buffer[], "%-8.*s extract %.1f, doses %.0f", cast(int) name.length, name.ptr, cast(double) compound.raw, cast(double) compound.doses), CYAN);
            hud.hotspot(line, acting(&chooseCompound, cast(uint) index));
            if (picked) {
                hud.outline(line, hud.scale, GOLD);
            } else if (hud.isUnderCursor(line)) {
                hud.outline(line, hud.scale, WHITE);
            }
            panel.advance();
        }
    }
}

const(Compound)* chosenOf(ref const Game game) {
    if (game.chosenCompound.exists && game.chosenCompound.value < game.compounds.length) {
        return &game.compounds.ptr[game.chosenCompound.value];
    } else {
        return null;
    }
}

void compoundDetail(ref Hud hud, ref const Game game, ref Panel panel) {
    char[NAME_CAPACITY] storage;
    char[EFFECTS_CAPACITY] buffer;
    const(Compound)* compound = chosenOf(game);
    if (compound is null) {
        heading(hud, panel, "Choose a compound");
        hud.row(panel, "An extract press makes doses from extract.", DIM);
        hud.row(panel, "A lab adds pieces to a compound or cuts them off.", DIM);
    } else {
        const(char)[] name = moleculeName(compound.molecule, storage[]);
        heading(hud, panel, name);
        float half = LN_TWO / clearanceOf(compound.molecule).value;
        hud.row(panel, printed(buffer[], "Half of it leaves your blood every %.0f s.", cast(double) half), WHITE);
        if (hasAssay(game)) {
            const(Ratio)[] affinity = compound.affinity[0 .. compound.receptors];
            const(Ratio)[] efficacy = compound.efficacy[0 .. compound.receptors];
            const(Receptor)[] receptors = game.organism.receptors.slice();
            hud.row(panel, bindsOf(DOSE_SIZE, affinity, efficacy, receptors, compound.danger, buffer[]), DIM);
            foreach (index; 0 .. affinity.length) {
                if (occupancyAt(DOSE_SIZE, affinity[index]) > BINDS_SHOWN && efficacy[index].value != 0) {
                    effectRow(hud, game, panel, receptors[index], pushOf(efficacy[index].value));
                }
            }
        } else {
            hud.row(panel, ASSAY_HINT, DIM);
        }
    }
}

void compoundPlot(ref Hud hud, ref const Game game, ref Panel panel) {
    const(Compound)* compound = chosenOf(game);
    if (compound !is null && hasAssay(game)) {
        const(Ratio)[] affinity = compound.affinity[0 .. compound.receptors];
        float plot = PLOT_SHARE * hud.height;
        uint plotRows = cast(uint)(plot / hud.rowHeight()) + 1;
        if (actsOnAny(DOSE_SIZE, affinity) && panel.takes(plotRows)) {
            assayPlot(hud, panel.x, panel.y, panel.width, plot, affinity, compound.efficacy[0 .. compound.receptors]);
            foreach (_; 0 .. plotRows) {
                panel.advance();
            }
        }
    }
}

Box firstHalf(ref const Hud hud, Box content) {
    return Box(content.x, content.y, (content.w - hud.padding()) / 2, content.h);
}

Box secondHalf(ref const Hud hud, Box content) {
    float half = (content.w - hud.padding()) / 2;
    return Box(content.x + half + hud.padding(), content.y, half, content.h);
}

const(char)[] foundLabel(ref const Game game, ref const FoundCompound found, char[] buffer) {
    char[NAME_CAPACITY] storage;
    char[NAME_CAPACITY] makerStorage;
    const(char)[] name = moleculeName(found.molecule, storage[]);
    if (found.madeBy == Material.none) {
        return printed(buffer, "%.*s", cast(int) name.length, name.ptr);
    } else {
        const(char)[] maker = game.materialName(found.madeBy, makerStorage[]);
        return printed(buffer, "%.*s, from %.*s", cast(int) name.length, name.ptr, cast(int) maker.length, maker.ptr);
    }
}

void compoundSearch(ref Hud hud, ref const Game game, ref Panel panel) {
    char[LINE_CAPACITY] buffer;
    heading(hud, panel, "Find a compound");
    const(char)[] wanted = searchedText(game);
    if (game.naming.exists && game.naming.value.owner == NameOwner.search) {
        buttonRow(hud, panel, typedName(game, buffer[]), Maybe!UiAction.init);
    } else if (wanted.length == 0) {
        buttonRow(hud, panel, "Name: any", Maybe!UiAction.of(acting(&startSearch, 0)));
    } else {
        buttonRow(hud, panel, printed(buffer[], "Name contains \"%.*s\"", cast(int) wanted.length, wanted.ptr), Maybe!UiAction.of(acting(&startSearch, 0)));
    }
    final switch (pharma(game).shape) {
        case ShapeFilter.any:
            buttonRow(hud, panel, "Shape: any", Maybe!UiAction.of(acting(&toggleShape, 0)));
            break;
        case ShapeFilter.drawn:
            buttonRow(hud, panel, "Shape: as drawn at a book finder", Maybe!UiAction.of(acting(&toggleShape, 0)));
            break;
    }
    Array!FoundCompound found;
    gatherCompounds(game, found);
    uint shown = 0;
    foreach (index, ref compound; found.slice()) {
        if (isFoundBy(game, compound.molecule)) {
            buttonRow(hud, panel, foundLabel(game, compound, buffer[]), Maybe!UiAction.of(acting(&takeFound, cast(uint) index)));
            shown += 1;
        }
    }
    if (shown == 0) {
        hud.row(panel, "No matches.", DIM);
    }
    found.release();
}

void carriedRows(ref Hud hud, ref const Game game, ref Panel panel) {
    char[LINE_CAPACITY] buffer;
    compoundList(hud, game, panel);
    const(Compound)* compound = chosenOf(game);
    if (compound is null && game.compounds.length > 0) {
        hud.row(panel, "Click a compound to take it or test it.", DIM);
    } else if (compound !is null) {
        compoundDetail(hud, game, panel);
        compoundPlot(hud, game, panel);
        heading(hud, panel, "Take 1 dose");
        MaybeIndex!uint pressing = game.pharmacy.syntheses.synthesisBy(Reaction.press);
        if (compound.doses < 1 && pressing.exists) {
            hud.row(panel, printed(buffer[], "No doses. An extract press makes 1 from %.0f extract.", cast(double) game.pharmacy.syntheses.rules.ptr[pressing.value].extract), DIM);
        }
        foreach (index, ref route; game.pharmacy.syntheses.routes.slice()) {
            Maybe!UiAction take;
            if (compound.doses >= 1 && (route.device.kind == ItemKind.nothing || game.inventory.countOf(route.device) > 0)) {
                take = Maybe!UiAction.of(acting(&actTakeDose, cast(uint) index));
            }
            buttonRow(hud, panel, route.title, take);
        }
        MaybeIndex!uint drip = dripNear(game);
        if (drip.exists) {
            Maybe!UiAction load;
            if (compound.doses >= 1) {
                load = Maybe!UiAction.of(acting(&actLoadDrip, 0));
            }
            buttonRow(hud, panel, printed(buffer[], "Put 1 dose into the drip next to you (it holds %.1f)", cast(double) pharma(game).drips.ptr[drip.value].doses), load);
        }
        reagentRows(hud, game, panel, *compound);
    }
    if (game.rules == Rules.creative) {
        compoundSearch(hud, game, panel);
    }
}

string testResult(ref const Compound compound, uint index, uint held) {
    if (hasBit(compound.turned, index)) {
        return "changed color";
    } else if (hasBit(compound.tested, index)) {
        return "stayed clear";
    } else if (held > 0) {
        return "not tried yet";
    } else {
        return "you have none";
    }
}

void reagentRows(ref Hud hud, ref const Game game, ref Panel panel, ref const Compound compound) {
    char[LINE_CAPACITY] buffer;
    char[NAME_CAPACITY] storage;
    heading(hud, panel, "Test it for harm");
    foreach (index, ref test; game.pharmacy.tests.slice()) {
        Maybe!UiAction trying;
        uint held = game.inventory.countOf(test.reagent);
        if (held > 0) {
            trying = Maybe!UiAction.of(acting(&actTest, cast(uint) index));
        }
        const(char)[] reagent = game.itemName(test.reagent, storage[]);
        string result = testResult(compound, cast(uint) index, held);
        buttonRow(hud, panel, printed(buffer[], "%.*s: %.*s", cast(int) reagent.length, reagent.ptr, cast(int) result.length, result.ptr), trying);
    }
    hud.row(panel, SCREENING_TEXTS[game.pharmacy.screeningOf(compound.tested, compound.turned)], DIM);
}

void actTest(ref Game game, uint test) {
    testCompound(game, test);
}

void actLoadDrip(ref Game game, uint index) {
    loadDrip(game);
}

enum SynthesisStanding : ubyte {
    ready,
    lacking,
    useless,
}

immutable SynthesisStanding[3] SYNTHESIS_ORDER = [SynthesisStanding.ready, SynthesisStanding.lacking, SynthesisStanding.useless];

SynthesisStanding standingOf(ref const Game game, ref const Compound compound, Synthesis synthesis) {
    const(SynthesisRule)* rule = &game.pharmacy.syntheses.rules.ptr[synthesis.id];
    Maybe!Molecule product = game.pharmacy.syntheses.synthesized(compound.molecule, synthesis);
    if (rule.reaction == Reaction.press) {
        return SynthesisStanding.ready;
    } else if (!product.exists || product.value == compound.molecule) {
        return SynthesisStanding.useless;
    } else if (game.inventory.countOf(rule.reagent) == 0) {
        return SynthesisStanding.lacking;
    } else {
        return SynthesisStanding.ready;
    }
}

bool hasSyntheses(ref const Game game, Station station) {
    const(SynthesisRule)[] rules = game.pharmacy.syntheses.rules.slice();
    uint index = 0;
    while (index < rules.length && rules[index].station != station) {
        index += 1;
    }
    return index < rules.length;
}

bool station(ref Hud hud, ref const Game game, Box content, Station station) {
    if (!hasSyntheses(game, station)) {
        return false;
    } else {
        Box first = firstHalf(hud, content);
        Box second = secondHalf(hud, content);
        Panel left = hud.scrollPanel(first, Column.first);
        Panel right = hud.scrollPanel(second, Column.second);
        compoundList(hud, game, left);
        compoundDetail(hud, game, left);
        const(Compound)* compound = chosenOf(game);
        if (compound !is null) {
            foreach (wanted; SYNTHESIS_ORDER) {
                foreach (index, ref rule; game.pharmacy.syntheses.rules.slice()) {
                    if (rule.station == station && rule.actsOnCompounds && standingOf(game, *compound, Synthesis(cast(ubyte) index)) == wanted) {
                        synthesisButton(hud, game, left, *compound, Synthesis(cast(ubyte) index));
                    }
                }
            }
        }
        MaybeIndex!uint extraction = game.extractionAt(station);
        if (extraction.exists) {
            livingList(hud, game, left, extraction.value);
        }
        buildQueue(hud, game, right);
        Maybe!uint recipe = buildRecipes(hud, game, right, station);
        hud.closeScroll(left, first, Column.first);
        hud.closeScroll(right, second, Column.second);
        if (recipe.exists) {
            recipeTooltip(hud, game, recipe.value);
        }
        return true;
    }
}

void livingList(ref Hud hud, ref const Game game, ref Panel panel, uint extraction) {
    char[LINE_CAPACITY] storage;
    char[LINE_CAPACITY] buffer;
    const(SynthesisRule)* rule = &game.pharmacy.syntheses.rules.ptr[extraction];
    if (rule.reaction == Reaction.separate) {
        heading(hud, panel, printed(buffer[], "Separate a living block: %.0f extract of each compound in it", cast(double) rule.extract));
    } else {
        heading(hud, panel, printed(buffer[], "Squeeze a living block: %.0f extract", cast(double) rule.extract));
    }
    uint listed = 0;
    foreach (slot; 0 .. SLOT_COUNT) {
        if (isPressable(game, slot)) {
            Stack stack = game.inventory.slots[slot];
            foreach (run; 0 .. stack.strainCount) {
                char[NAME_CAPACITY] productStorage;
                const(char)[] name = game.itemName(stack.item, storage[]);
                const(char)[] make = makeOf(game, game.pharmacy.habits.productOf(stack.item.block, stack.strains[run].genes), productStorage[]);
                buttonRow(hud, panel, printed(buffer[], "%.*s x%u, %.*s", cast(int) name.length, name.ptr, stack.strains[run].count, cast(int) make.length, make.ptr), Maybe!UiAction.of(acting(&actPress, strainPick(slot, run))));
                listed += 1;
            }
        }
    }
    if (listed == 0) {
        hud.row(panel, "You have no living blocks. Break leaves, plants or cactus to get some.", DIM);
    }
}

void synthesisButton(ref Hud hud, ref const Game game, ref Panel panel, ref const Compound compound, Synthesis synthesis) {
    char[NAME_CAPACITY] storage;
    char[NAME_CAPACITY] reagentStorage;
    char[LINE_CAPACITY] buffer;
    const(SynthesisRule)* rule = &game.pharmacy.syntheses.rules.ptr[synthesis.id];
    const(char)[] label = rule.title;
    Maybe!Molecule product = game.pharmacy.syntheses.synthesized(compound.molecule, synthesis);
    Maybe!UiAction action;
    const(char)[] shown;
    if (rule.reaction == Reaction.press) {
        action = Maybe!UiAction.of(acting(&actSynthesize, synthesis.id));
        shown = printed(buffer[], "%.*s from %.0f extract", cast(int) label.length, label.ptr, cast(double) rule.extract);
    } else {
        final switch (standingOf(game, compound, synthesis)) {
            case SynthesisStanding.ready:
                const(char)[] name = moleculeName(product.value, storage[]);
                action = Maybe!UiAction.of(acting(&actSynthesize, synthesis.id));
                shown = printed(buffer[], "%.*s: makes %.*s", cast(int) label.length, label.ptr, cast(int) name.length, name.ptr);
                break;
            case SynthesisStanding.lacking:
                const(char)[] reagent = game.itemName(rule.reagent, reagentStorage[]);
                shown = printed(buffer[], "%.*s: needs 1 %.*s", cast(int) label.length, label.ptr, cast(int) reagent.length, reagent.ptr);
                break;
            case SynthesisStanding.useless:
                shown = printed(buffer[], "%.*s: changes nothing", cast(int) label.length, label.ptr);
                break;
        }
    }
    buttonRow(hud, panel, shown, action);
}

void buildBody(ref Hud hud, ref const Game game, Box content) {
    if (content.w >= hud.columns(TWO_COLUMNS)) {
        Box first = firstHalf(hud, content);
        Box second = secondHalf(hud, content);
        Panel left = hud.scrollPanel(first, Column.first);
        Panel right = hud.scrollPanel(second, Column.second);
        nowRows(hud, game, left);
        afterRows(hud, game, left);
        carriedRows(hud, game, right);
        hud.closeScroll(left, first, Column.first);
        hud.closeScroll(right, second, Column.second);
    } else {
        Panel panel = hud.scrollPanel(content, Column.first);
        nowRows(hud, game, panel);
        carriedRows(hud, game, panel);
        afterRows(hud, game, panel);
        hud.closeScroll(panel, content, Column.first);
    }
}

void nowRows(ref Hud hud, ref const Game game, ref Panel panel) {
    feelingRows(hud, game, panel);
    heldRows(hud, game, panel);
    receptorRows(hud, game, panel);
}

void afterRows(ref Hud hud, ref const Game game, ref Panel panel) {
    signalRows(hud, &pharma(game), panel);
    genomeRows(hud, game, panel);
}

void feelingRows(ref Hud hud, ref const Game game, ref Panel panel) {
    char[LINE_CAPACITY] buffer;
    heading(hud, panel, "How you feel");
    Effect[MOST_SENSES] effects;
    uint count = effectsOf(game, effects[]);
    const(Organism)* body = &game.organism;
    if (count == 0 && !(body.harm.value > HARM_SHOWN.value)) {
        hud.row(panel, "Normal", WHITE);
    }
    float pad = hud.padding();
    float label = hud.columns(EFFECT_COLUMNS + 1);
    float half = floorf((panel.width - 2 * pad) / 2);
    uint across = 1;
    float cell = panel.width;
    if (half >= label + hud.columns(LEAST_FEELING_BAR)) {
        across = 2;
        cell = half;
    }
    uint first = 0;
    while (first < count) {
        if (panel.takes(1)) {
            foreach (index; first .. lowerOf(first + across, count)) {
                float x = panel.x + (index - first) * (cell + 2 * pad);
                hud.clippedText(x, panel.y, label, effectLabel(game, effects[index], buffer[]), WHITE);
                hud.fillBar(x + label, panel.y, cell - label, effects[index].share, CYAN);
            }
            panel.advance();
        }
        first += across;
    }
    if (body.harm.value > HARM_SHOWN.value) {
        barRow(hud, panel, "Injury", body.harm.value, GOLD, "heals");
    }
    if (body.hydrated > Time(0)) {
        barRow(hud, panel, "Hydrated", body.hydrated.value / MOST_HYDRATION.value, CYAN, printed(buffer[], "%.0f s more", cast(double) body.hydrated.value));
    }
}

float glyphCellOf(ref const Hud hud) {
    return hud.atlas.lineHeight / GRID_SIDE;
}

struct RowParts {
    float glyph;
    float bar;
    float barWide;
    float text;
}

RowParts rowPartsOf(ref const Hud hud, ref const Panel panel) {
    float pad = hud.padding();
    float glyph = panel.x + hud.columns(NAME_COLUMNS);
    float bar = glyph + glyphWidth(hud, glyphCellOf(hud)) + pad;
    float wide = higherOf(lowerOf(hud.columns(ROW_BAR_COLUMNS), panel.x + panel.width - bar - hud.columns(LEAST_TEXT_COLUMNS)), 0.0f);
    return RowParts(glyph, bar, wide, bar + wide + pad);
}

void rowText(ref Hud hud, ref const Panel panel, ref const RowParts parts, string widest, const(char)[] full, const(char)[] brief) {
    float room = panel.x + panel.width - parts.text;
    if (hud.textWidth(widest) <= room) {
        hud.clippedText(parts.text, panel.y, room, full, DIM);
    } else {
        hud.clippedText(parts.text, panel.y, room, brief, DIM);
    }
}

void heldRows(ref Hud hud, ref const Game game, ref Panel panel) {
    const(Organism)* body = &game.organism;
    if (panel.takes(1)) {
        string title = "In your body";
        hud.put(panel, 0, title, GOLD);
        if (body.body.count > 0 || pharma(game).receptorsShown == ReceptorsShown.all) {
            float legend = panel.x + hud.textWidth(title) + 2 * hud.padding();
            foreach (property, name; ENUM_NAMES!Property) {
                hud.clippedText(legend, panel.y, panel.x + panel.width - legend, name, fragmentColor(Fragment.of(cast(ubyte)(1 << property))));
                legend += hud.textWidth(name) + hud.padding();
            }
        }
        panel.advance();
    }
    if (body.body.count == 0) {
        hud.row(panel, "Nothing. Eat something, breathe in a gas or take a dose.", WHITE);
    }
    foreach (held; 0 .. body.body.count) {
        heldRow(hud, panel, body, cast(uint) held);
    }
}

string whereOf(ref const Species species) {
    if (species.gut.value > species.blood.value) {
        return "stomach";
    } else if (species.lung.value > species.blood.value) {
        return "lungs";
    } else {
        return "blood";
    }
}

void heldRow(ref Hud hud, ref Panel panel, const(Organism)* body, uint held) {
    if (panel.takes(1)) {
        char[NAME_CAPACITY] storage;
        char[LINE_CAPACITY] buffer;
        char[LINE_CAPACITY] briefBuffer;
        RowParts parts = rowPartsOf(hud, panel);
        const(Species)* species = &body.body.species[held];
        Molecule molecule = species.molecule;
        float total = species.gut.value + species.lung.value + species.blood.value;
        float half = LN_TWO / clearanceOf(molecule).value;
        string where = whereOf(*species);
        hud.clippedText(panel.x, panel.y, parts.glyph - panel.x, moleculeName(molecule, storage[]), WHITE);
        moleculeGlyph(hud, parts.glyph, panel.y, glyphCellOf(hud), molecule);
        hud.fillBar(parts.bar, panel.y, parts.barWide, total / BAR_DOSES, speciesColor(molecule));
        const(char)[] full = printed(buffer[], "%.1f doses in the %.*s, half-life %.0f s", cast(double) total, cast(int) where.length, where.ptr, cast(double) half);
        const(char)[] brief = printed(briefBuffer[], "%.1f %.*s %.0f s", cast(double) total, cast(int) where.length, where.ptr, cast(double) half);
        rowText(hud, panel, parts, WIDEST_HELD, full, brief);
        panel.advance();
    }
}

bool isWorking(const(Organism)* body, size_t index) {
    return body.occupancy.ptr[index].value > HELD_SHOWN.value || body.reserve.ptr[index].value < TOLERANT_SHOWN.value || body.lasting.ptr[index].value > LASTING_SHOWN.value;
}

void receptorRows(ref Hud hud, ref const Game game, ref Panel panel) {
    char[LINE_CAPACITY] buffer;
    const(Organism)* body = &game.organism;
    ReceptorsShown shown = pharma(game).receptorsShown;
    uint resting = 0;
    foreach (index; 0 .. body.receptors.length) {
        if (!(shown == ReceptorsShown.all || isWorking(body, index))) {
            resting += 1;
        }
    }
    heading(hud, panel, "Receptors");
    if (resting < body.receptors.length) {
        hud.row(panel, "Each bar shows how full a receptor is. The strip along its bottom shows how strongly it is switched. White outlines mark the pieces it changes.", DIM);
    }
    foreach (index; 0 .. body.receptors.length) {
        if (shown == ReceptorsShown.all || isWorking(body, index)) {
            receptorRow(hud, panel, body, cast(uint) index);
            Push push = Push.up;
            if (body.activity.ptr[index].value < 0) {
                push = Push.down;
            }
            effectRow(hud, game, panel, body.receptors.ptr[index], push);
        }
    }
    final switch (shown) {
        case ReceptorsShown.working:
            if (resting == body.receptors.length) {
                buttonRow(hud, panel, printed(buffer[], "%.*s Show all %u", cast(int) FOLDED_SIGN.length, FOLDED_SIGN.ptr, resting), Maybe!UiAction.of(acting(&toggleReceptors, 0)));
            } else if (resting > 0) {
                buttonRow(hud, panel, printed(buffer[], "%.*s Show %u inactive", cast(int) FOLDED_SIGN.length, FOLDED_SIGN.ptr, resting), Maybe!UiAction.of(acting(&toggleReceptors, 0)));
            }
            break;
        case ReceptorsShown.all:
            buttonRow(hud, panel, printed(buffer[], "%.*s Show active only", cast(int) UNFOLDED_SIGN.length, UNFOLDED_SIGN.ptr), Maybe!UiAction.of(acting(&toggleReceptors, 0)));
            break;
    }
}

void receptorRow(ref Hud hud, ref Panel panel, const(Organism)* body, uint index) {
    if (panel.takes(1)) {
        char[LINE_CAPACITY] buffer;
        char[2] named;
        float cell = glyphCellOf(hud);
        float line = hud.atlas.lineHeight;
        RowParts parts = rowPartsOf(hud, panel);
        const(Receptor)* receptor = &body.receptors.ptr[index];
        hud.clippedText(panel.x, panel.y, parts.glyph - panel.x, receptorName(*receptor, named[]), WHITE);
        pocketGlyph(hud, parts.glyph, panel.y, cell, receptor.pocket);
        MaybeIndex!uint main = mainHeld(body, index);
        if (main.exists) {
            Molecule molecule = body.body.species[main.value].molecule;
            Run run = ran(receptor.pocket, molecule.rotated(bindingOf(receptor.pocket, molecule).pose));
            foreach (spot; 0 .. GRID_CELLS) {
                if (run.isRewritten(cast(uint) spot)) {
                    hud.outline(glyphCell(hud, parts.glyph, panel.y, cell, cast(uint) spot), hud.scale, WHITE);
                }
            }
        }
        float strip = higherOf(floorf(line * TURN_SHARE), hud.scale);
        hud.rect(parts.bar, panel.y, parts.barWide, line, faded(WHITE, BAR_BACK_SHARE));
        float filled = 0;
        foreach (held; 0 .. body.body.count) {
            float share = body.bound.ptr[index][held].value;
            hud.rect(parts.bar + filled, panel.y, parts.barWide * share, line - strip, speciesColor(body.body.species[held].molecule));
            filled += parts.barWide * share;
        }
        hud.rect(parts.bar, panel.y + line - strip, parts.barWide * clamped(fabsf(body.activity.ptr[index].value), 0.0f, 1.0f), strip, GOLD);
        char[NAME_CAPACITY] briefBuffer;
        float held = body.occupancy.ptr[index].value * 100;
        float left = body.reserve.ptr[index].value * 100;
        float lasting = body.lasting.ptr[index].value * 100;
        const(char)[] brief = printed(briefBuffer[], "%.0f%% full", cast(double) held);
        const(char)[] full = brief;
        if (body.lasting.ptr[index].value > LASTING_SHOWN.value) {
            full = printed(buffer[], "%.0f%% full, sensitivity %.0f%%, aftereffect %.0f%%", cast(double) held, cast(double) left, cast(double) lasting);
        } else if (body.reserve.ptr[index].value < TOLERANT_SHOWN.value) {
            full = printed(buffer[], "%.0f%% full, sensitivity %.0f%%", cast(double) held, cast(double) left);
        }
        rowText(hud, panel, parts, WIDEST_RECEPTOR, full, brief);
        panel.advance();
    }
}

void genomeRows(ref Hud hud, ref const Game game, ref Panel panel) {
    char[LINE_CAPACITY] buffer;
    const(Organism)* body = &game.organism;
    heading(hud, panel, "Your genome");
    size_t length = printed(buffer[], "Receptor halves:").length;
    char half = FIRST_HALF_NAME;
    foreach (ref gene; body.genome.slice()) {
        if (gene.kind == GeneKind.receptorHalf) {
            length += printed(buffer[length .. $], " %c", half).length;
            half += 1;
        }
    }
    hud.row(panel, buffer[0 .. length], WHITE);
    foreach (ref gene; body.genome.slice()) {
        if (gene.kind == GeneKind.enzyme) {
            string work = OPERATION_WORK[enzymeOf(gene).operation];
            hud.row(panel, printed(buffer[], "Enzyme: %.*s", cast(int) work.length, work.ptr), WHITE);
        }
    }
}

void surroundings(ref Hud hud, ref const Game game, ref Panel panel, uint slot) {
    char[LINE_CAPACITY] buffer;
    Climate climate = game.world.graph.stateAt(slot).climate.climate(game.world.graph.palette);
    const(Habits)* habits = &game.pharmacy.habits;
    AirMix air = airOf(game.world.graph.palette, climate);
    size_t length = printed(buffer[], "Gases in the air:").length;
    foreach (gas; 0 .. GAS_COUNT) {
        string separator = ",";
        if (gas == 0) {
            separator = "";
        }
        length += printed(buffer[length .. $], "%.*s %.*s %.0f%%", cast(int) separator.length, separator.ptr, cast(int) GAS_NAMES[gas].length, GAS_NAMES[gas].ptr, cast(double) air.fractions[gas].value * 100).length;
    }
    hud.row(panel, buffer[0 .. length], WHITE);
    Material[PLANTS_SHOWN] best;
    float[PLANTS_SHOWN] fits = 0;
    uint count = 0;
    foreach (id; 1 .. game.loaded.materials.materialCount()) {
        Material plant = Material(cast(ubyte) id);
        if ((*habits).isPlant(plant)) {
            float fit = (*habits).expressionIn(game.world.graph.palette, plant, climate);
            uint at = lowerOf(count, PLANTS_SHOWN - 1);
            if (count < PLANTS_SHOWN || fit > fits[at]) {
                count = lowerOf(count + 1, PLANTS_SHOWN);
                while (at > 0 && fits[at - 1] < fit) {
                    fits[at] = fits[at - 1];
                    best[at] = best[at - 1];
                    at -= 1;
                }
                fits[at] = fit;
                best[at] = plant;
            }
        }
    }
    length = printed(buffer[], "Plants that grow best here:").length;
    foreach (index; 0 .. count) {
        char[NAME_CAPACITY] storage;
        const(char)[] name = game.materialName(best[index], storage[]);
        string separator = ",";
        if (index == 0) {
            separator = "";
        }
        length += printed(buffer[length .. $], "%.*s %.*s", cast(int) separator.length, separator.ptr, cast(int) name.length, name.ptr).length;
    }
    if (count > 0) {
        hud.row(panel, buffer[0 .. length], WHITE);
    }
    hud.row(panel, printed(buffer[], "Mutation chance here: %.0f%%", cast(double) mutationOddsAt(game, game.characterState.position).value * 100), DIM);
}

char markOf(ref const Game game, uint slot) {
    char mark = ' ';
    foreach (index; 0 .. CHOSEN_PLANTS) {
        if (game.chosen[index] == MaybeIndex!uint.of(slot)) {
            mark = cast(char)('1' + index);
        }
    }
    return mark;
}

float stripLeft(ref const Hud hud, const(char)[] label, float room, float cell) {
    float strip = STRIP_CELLS * cell;
    if (hud.textWidth(label) + hud.padding() + strip <= room) {
        return room - strip;
    } else {
        return room;
    }
}

void buildBench(ref Hud hud, ref const Game game, Box area) {
    float pad = hud.padding();
    float row = hud.rowHeight();
    float inner = lowerOf(area.w - 2 * pad, hud.columns(WINDOW_COLUMNS));
    float half = (inner - pad) / 2;
    float cell = hud.atlas.lineHeight / 2;
    const(Organism)* own = &game.organism;
    uint fit = cast(uint) higherOf(floorf((area.h - 3 * pad) / row), 0.0f);
    uint listRows = 0;
    if (fit > BENCH_FIXED_ROWS) {
        listRows = fit - BENCH_FIXED_ROWS;
    }
    uint plants = 0;
    foreach (pick; 0 .. SLOT_COUNT * MOST_STRAINS) {
        if (isBreedable(game, pick)) {
            plants += 1;
        }
    }
    uint plantRows = lowerOf(plants, listRows);
    uint geneRows = lowerOf(own.genome.count, listRows);
    uint body = higherOf(higherOf(plantRows, geneRows), 1u);
    Box box = centered(area, inner + 2 * pad, (BENCH_FIXED_ROWS + body) * row + 3 * pad);
    frame(hud, box);
    float x = box.x + pad;
    float y = box.y + pad;
    char[LINE_CAPACITY] buffer;
    MaybeIndex!uint bench = game.world.graph.slotOf(game.machine.node);
    if (bench.exists) {
        float odds = mutationOddsAt(game, blockPosition(game, game.machine, game.machineCell)).value;
        hud.clippedText(x, y, inner, printed(buffer[], "Breeding bench. Mutation chance: %.0f%%", cast(double) odds * 100), GOLD);
    }
    y += row;
    hud.clippedText(x, y, inner, "Taking an enzyme uses up plant 1.", DIM);
    y += row;
    hud.clippedText(x, y, half, "Your plants (click 2)", DIM);
    hud.clippedText(x + half + pad, y, half, "Your genome", DIM);
    y += row;
    if (plants == 0) {
        hud.clippedText(x, y, half, "None. Break a plant.", WHITE);
    }
    uint listed = 0;
    foreach (pick; 0 .. SLOT_COUNT * MOST_STRAINS) {
        if (isBreedable(game, pick) && listed < plantRows) {
            Box line = Box(x, y + listed * row, half, row);
            if (listed + 1 == plantRows && plants > plantRows) {
                hud.clippedText(line.x, line.y, half, printed(buffer[], "%u more kinds", plants - plantRows + 1), DIM);
            } else {
                plantRow(hud, game, line, pick, cell);
            }
            listed += 1;
        }
    }
    char halfName = FIRST_HALF_NAME;
    foreach (shown, ref gene; own.genome.slice()) {
        const(char)[] label;
        final switch (gene.kind) {
            case GeneKind.receptorHalf:
                label = printed(buffer[], "Receptor half %c", halfName);
                halfName += 1;
                break;
            case GeneKind.enzyme:
                string work = OPERATION_WORK[enzymeOf(gene).operation];
                label = printed(buffer[], "Enzyme: %.*s", cast(int) work.length, work.ptr);
                break;
        }
        if (shown < geneRows) {
            float top = y + shown * row;
            float left = stripLeft(hud, label, half, cell);
            hud.clippedText(x + half + pad, top, left, label, WHITE);
            if (left < half) {
                foreach (letter; 0 .. lowerOf(cast(uint) gene.length, STRIP_CELLS)) {
                    hud.rect(x + half + pad + left + letter * cell, top, cell - hud.scale, hud.atlas.lineHeight, letterColor(gene.letters[letter]));
                }
            }
        }
    }
    y += body * row + pad;
    float wide = (inner - (BUTTON_COUNT - 1) * pad) / BUTTON_COUNT;
    Maybe!UiAction cross;
    if (isChosenBreedable(game, 0) && isChosenBreedable(game, 1)) {
        cross = Maybe!UiAction.of(acting(&actCross, 0));
    }
    Maybe!UiAction splice;
    if (isChosenBreedable(game, 0) && own.genome.count < MOST_GENES) {
        splice = Maybe!UiAction.of(acting(&actSplice, 0));
    }
    UiAction closing = {kind: UiKind.close};
    hud.button(Box(x, y, wide, row), "Cross plants", cross);
    hud.button(Box(x + wide + pad, y, wide, row), "Take enzyme", splice);
    hud.button(Box(x + 2 * (wide + pad), y, wide, row), CLOSE_LABEL, Maybe!UiAction.of(closing));
}

void plantRow(ref Hud hud, ref const Game game, Box line, uint pick, float cell) {
    Stack stack = game.inventory.slots[slotOfPick(pick)];
    Lineage genes = stack.strains[runOfPick(pick)].genes;
    char mark = markOf(game, pick);
    if (mark != ' ') {
        hud.rect(line.x, line.y, line.w, line.h - hud.scale, RAISED);
    }
    char[NAME_CAPACITY] plantStorage;
    char[NAME_CAPACITY] productStorage;
    char[LINE_CAPACITY] buffer;
    const(char)[] plant = game.itemName(stack.item, plantStorage[]);
    const(char)[] make = makeOf(game, game.pharmacy.habits.productOf(stack.item.block, genes), productStorage[]);
    const(char)[] text = printed(buffer[], "%c %-9.*s x%-2u %.*s", mark, cast(int) plant.length, plant.ptr, stack.strains[runOfPick(pick)].count, cast(int) make.length, make.ptr);
    float left = stripLeft(hud, text, line.w, cell);
    hud.clippedText(line.x, line.y, left, text, CYAN);
    if (left < line.w) {
        geneStrip(hud, line.x + left, line.y, cell, genes);
    }
    hud.hotspot(line, acting(&choose, pick));
    if (hud.isUnderCursor(line)) {
        hud.outline(line, hud.scale, WHITE);
    }
}

void buildCollector(ref Hud hud, ref const Game game, Box area) {
    const(Pharma)* own = &pharma(game);
    float pad = hud.padding();
    float row = hud.rowHeight();
    float inner = lowerOf(area.w - 2 * pad, hud.columns(CRAFT_COLUMNS + 16));
    Box box = centered(area, inner + 2 * pad, (GAS_COUNT + 5) * row + 3 * pad);
    frame(hud, box);
    Panel panel = Panel(box.x + pad, box.y + pad, row, inner, GAS_COUNT + 4);
    char[LINE_CAPACITY] buffer;
    heading(hud, panel, "Air collector");
    hud.row(panel, "It fills with the air around it.", DIM);
    barRow(hud, panel, "Full", own.machineFill.value, GOLD, printed(buffer[], "%.0f%%", cast(double) own.machineFill.value * 100));
    float most = (COLLECTION_RATE * MOST_COLLECTED_SECONDS).value;
    float total = 0;
    foreach (gas; 0 .. GAS_COUNT) {
        float amount = own.machineAir[gas].value;
        total += amount;
        barRow(hud, panel, GAS_NAMES[gas], amount / most, CYAN, printed(buffer[], "%.2f", cast(double) amount));
    }
    float wide = (inner - pad) / 2;
    float y = box.y + pad + (GAS_COUNT + 4) * row;
    Maybe!UiAction breathe;
    if (total > 0) {
        breathe = Maybe!UiAction.of(acting(&actBreathe, 0));
    }
    UiAction closing = {kind: UiKind.close};
    hud.button(Box(box.x + pad, y, wide, row), "Breathe in", breathe);
    hud.button(Box(box.x + 2 * pad + wide, y, wide, row), CLOSE_LABEL, Maybe!UiAction.of(closing));
}

void actCycleCell(ref Game game, uint cell) {
    cycleCatalogCell(game, cell);
}

void actConjugation(ref Game game, uint index) {
    toggleCatalogConjugation(game, index);
}

void buildCatalog(ref Hud hud, ref const Game game, Box area) {
    const(Compound)* draft = &pharma(game).catalog;
    float pad = hud.padding();
    float row = hud.rowHeight();
    float inner = lowerOf(area.w - 2 * pad, hud.columns(WINDOW_COLUMNS));
    float cell = row * CATALOG_CELL_ROWS;
    Box box = centered(area, inner + 2 * pad, CATALOG_ROWS * row + GRID_SIDE * cell + 3 * pad);
    frame(hud, box);
    float x = box.x + pad;
    float y = box.y + pad;
    char[EFFECTS_CAPACITY] buffer;
    char[CALL_DIGITS] call = callNumber(draft.molecule);
    hud.clippedText(x, y, inner, "Book finder. Draw a compound to find its book.", GOLD);
    y += row;
    hud.clippedText(x, y, inner, shelfText(call, buffer[]), CYAN);
    y += row;
    hud.clippedText(x, y, inner, "Pieces: B bulky, C charged, P polar, o plain", DIM);
    y += row;
    float layer = (inner - (GRID_SIDE - 1) * pad) / GRID_SIDE;
    foreach (cellIndex; 0 .. GRID_CELLS) {
        uint level = cellIndex / (GRID_SIDE * GRID_SIDE);
        uint across = cellIndex % GRID_SIDE;
        uint down = cellIndex / GRID_SIDE % GRID_SIDE;
        float side = layer / GRID_SIDE;
        Box spot = Box(x + level * (layer + pad) + across * side, y + down * cell, side - hud.scale, cell - hud.scale);
        hud.button(spot, PIECE_LETTERS[digitOf(draft.molecule.fragmentAt(cellIndex))], Maybe!UiAction.of(acting(&actCycleCell, cellIndex)));
    }
    y += GRID_SIDE * cell + pad;
    float half = LN_TWO / clearanceOf(draft.molecule).value;
    Panel told = Panel(x, y, row, inner, TOLD_ROWS);
    hud.row(told, printed(buffer[], "Pieces: %u. Half of it leaves the blood every %.0f s.", fragmentCount(draft.molecule), cast(double) half), WHITE);
    if (hasAssay(game)) {
        hud.row(told, bindsOf(DOSE_SIZE, draft.affinity[0 .. draft.receptors], draft.efficacy[0 .. draft.receptors], game.organism.receptors.slice(), draft.danger, buffer[]), DIM);
    } else {
        hud.row(told, ASSAY_HINT, DIM);
    }
    y += TOLD_ROWS * row;
    float wide = (inner - pad) / 2;
    const(char)[] conjugation = "Wears off: normal";
    if (isConjugated(draft.molecule)) {
        conjugation = "Wears off: faster";
    }
    UiAction closing = {kind: UiKind.close};
    hud.button(Box(x, y, wide, row), conjugation, Maybe!UiAction.of(acting(&actConjugation, 0)));
    hud.button(Box(x + wide + pad, y, wide, row), CLOSE_LABEL, Maybe!UiAction.of(closing));
}

const(char)[] shelfText(ref const char[CALL_DIGITS] call, char[] buffer) {
    size_t length = printed(buffer, "Shelf %c", call[0]).length;
    foreach (group; 0 .. GRID_CELLS / GRID_SIDE) {
        const(char)[] digits = call[1 + group * GRID_SIDE .. 1 + (group + 1) * GRID_SIDE];
        length += printed(buffer[length .. $], " %.*s", cast(int) digits.length, digits.ptr).length;
    }
    return buffer[0 .. length];
}

uint fragmentColor(Fragment fragment) {
    if (!fragment.isPresent) {
        return faded(WHITE, BAR_BACK_SHARE / 2);
    } else {
        return rgba(LEAST_SHADE + SHADE_SPAN * fragment.has(Property.bulky), LEAST_SHADE + SHADE_SPAN * fragment.has(Property.charged), LEAST_SHADE + SHADE_SPAN * fragment.has(Property.polar), 255);
    }
}

uint pocketColor(PocketCell cell) {
    final switch (cell.kind) {
        case PocketKind.wall:
            return WALL_SHADE;
        case PocketKind.open:
            return fragmentColor(Fragment.of(cell.wanted));
        case PocketKind.trigger:
            return GOLD;
        case PocketKind.brake:
            return CYAN;
    }
}

float glyphWidth(ref const Hud hud, float cell) {
    return GRID_SIDE * GRID_SIDE * cell + (GRID_SIDE - 1) * hud.padding();
}

Box glyphCell(ref const Hud hud, float x, float y, float cell, uint index) {
    uint level = index / (GRID_SIDE * GRID_SIDE);
    uint across = index % GRID_SIDE;
    uint down = index / GRID_SIDE % GRID_SIDE;
    return Box(x + level * (GRID_SIDE * cell + hud.padding()) + across * cell, y + down * cell, cell - hud.scale, cell - hud.scale);
}

void moleculeGlyph(ref Hud hud, float x, float y, float cell, Molecule molecule) {
    foreach (index; 0 .. GRID_CELLS) {
        Box spot = glyphCell(hud, x, y, cell, index);
        hud.rect(spot.x, spot.y, spot.w, spot.h, fragmentColor(molecule.fragmentAt(index)));
    }
}

void pocketGlyph(ref Hud hud, float x, float y, float cell, ref const Pocket pocket) {
    foreach (index; 0 .. GRID_CELLS) {
        Box spot = glyphCell(hud, x, y, cell, index);
        hud.rect(spot.x, spot.y, spot.w, spot.h, pocketColor(pocket.cells[index]));
    }
}

uint speciesColor(Molecule molecule) {
    return markColor(cast(uint) molecule.toHash());
}

ScreenPoint tracePoint(Box trace, uint sample, Ratio level) {
    float share = cast(float) sample / (HISTORY_SAMPLES - 1);
    float height = clamped(level.value, -1.0f, 1.0f);
    return ScreenPoint(trace.x + trace.w * share, trace.y + trace.h * (0.5f - height / 2));
}

void signalRows(ref Hud hud, const(Pharma)* own, ref Panel panel) {
    heading(hud, panel, "Body signals, last 60 s");
    if (panel.takes(1)) {
        float legend = panel.x;
        foreach (signal; 0 .. SIGNAL_COUNT) {
            hud.clippedText(legend, panel.y, panel.x + panel.width - legend, SIGNAL_NAMES[signal], SIGNAL_COLORS[signal]);
            legend += hud.columns(cast(uint) SIGNAL_NAMES[signal].length + 1);
        }
        panel.advance();
    }
    if (panel.takes(TRACE_ROWS)) {
        Box trace = Box(panel.x, panel.y, panel.width, TRACE_ROWS * panel.row - hud.padding());
        hud.rect(trace.x, trace.y, trace.w, trace.h, RAISED);
        hud.rect(trace.x, trace.y + trace.h / 2, trace.w, hud.scale, faded(WHITE, BAR_BACK_SHARE));
        foreach (signal; 0 .. SIGNAL_COUNT) {
            foreach (sample; 1 .. own.historyCount) {
                hud.line(tracePoint(trace, sample - 1, own.history[sample - 1][signal]), tracePoint(trace, sample, own.history[sample][signal]), hud.scale, SIGNAL_COLORS[signal]);
            }
        }
        foreach (_; 0 .. TRACE_ROWS) {
            panel.advance();
        }
    }
}

MaybeIndex!uint mainHeld(const(Organism)* body, uint receptor) {
    MaybeIndex!uint main;
    float most = 0;
    foreach (held; 0 .. body.body.count) {
        if (body.bound.ptr[receptor][held].value > most) {
            most = body.bound.ptr[receptor][held].value;
            main = MaybeIndex!uint.of(held);
        }
    }
    return main;
}

immutable Display DISPLAY = Display(&busy, &target, &stackMake, &station, &surroundings);
