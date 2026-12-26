module plugins.pharmacology.player;

import core.stdc.math : expf;
import core.stdc.stdlib : free, malloc;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf, lowerOf;
import base.units : Ratio, Time;
import base.vector3 : Vec3, magnitude, scaled;
import common.content.graph : ContentGraph;
import common.edits : BlockRecord;
import common.material : MATERIAL_KIND, hiddenFamilyOf;
import common.node : cellIndex;
import common.perception : Perception;
import common.position : Position;
import common.raycast.graph : GraphCastHit;
import contract.content : ContentRef, Holder;
import contract.material : Material;
import geometry.cube : Cell;
import geometry.lorentz : Motion;
import plugins.game.air : Air, PLAIN_AIR, airAround;
import plugins.game.around : BlockSpot, spotAt;
import plugins.game.bindings : ActionInfo, Extra, Rules;
import plugins.game.game : AimKind, Extension, Game;
import plugins.game.screens : isAddedShown, toggleLinked;
import plugins.game.ui : Screen;
import plugins.pharmacology.bench : chooseFirstPlants, mutationOddsAt;
import plugins.pharmacology.collector : gatheredBy, machineFilled, machineGathered;
import plugins.pharmacology.compounds : assay, assayAll, dosing, taped;
import plugins.pharmacology.doses : combine, consume, offer;
import plugins.pharmacology.drips : stepDrips;
import plugins.pharmacology.drives : Drives, ailing, felt, feltThrough, lingering;
import plugins.pharmacology.eating : bite, chew, letGo;
import plugins.pharmacology.grounds : Decompression;
import plugins.pharmacology.harvest : broke, livingReadingAt, placed;
import plugins.pharmacology.kinetics : Route;
import plugins.pharmacology.life : liveWild, releaseWilds;
import plugins.pharmacology.living : blockPosition;
import plugins.pharmacology.machines : Machines;
import plugins.pharmacology.molecule : Molecule;
import plugins.pharmacology.organism : Dose, Organism;
import plugins.pharmacology.panels : buildBench, buildBody, buildCatalog, buildCollector;
import plugins.pharmacology.plugin : NAME;
import plugins.pharmacology.signaling : SIGNAL_COUNT;
import plugins.pharmacology.sowing : quicken, spreadLife;
import plugins.pharmacology.state : Bite, Eating, LivingReading, Pharma, ReceptorsShown, Sight, hasAssay, organism, pharma, pharmacy;
import plugins.pharmacology.tables : PharmacologyTables;
import plugins.pharmacology.taps : drain, tappedAt;

enum Ratio LEAST_CLEARING = Ratio(0.25f);

Organism starterOf(ref const Game game) {
    return Organism.make(game.pharmacy.starter.genome, game.pharmacy.starter.vital);
}

void attach(ref Game game) {
    Pharma* made = cast(Pharma*) malloc(Pharma.sizeof);
    *made = Pharma.init;
    made.organism = game.starterOf();
    game.guests[game.guestOf(&EXTENSION)] = made;
}

void detach(ref Game game) {
    Pharma* own = &pharma(game);
    own.organism.release();
    own.compounds.release();
    own.drips.release();
    own.ripened.release();
    releaseWilds(*own);
    free(own);
    game.guests[game.guestOf(&EXTENSION)] = null;
}

void startOver(ref Game game) {
    Pharma* own = &pharma(game);
    own.compounds.clear();
    own.drips.clear();
    own.ripened.clear();
    releaseWilds(*own);
    own.wildOwed = Time(0);
    own.settled = 1;
    own.chosenCompound = MaybeIndex!uint.init;
    own.chosen[] = MaybeIndex!uint.init;
    own.eating = Maybe!Eating.init;
    own.organism.release();
    own.organism = game.starterOf();
    own.historyCount = 0;
}

void decompress(ref Game game, float around, Time dt) {
    Pharma* own = &pharma(game);
    const(Decompression)* decompression = &game.pharmacy.grounds.decompression;
    own.settled = around + (own.settled - around) * expf(-dt.value / decompression.settlesSeconds);
    float over = own.settled / higherOf(around, PLAIN_AIR.pressure) - decompression.safeRatio;
    if (over > 0) {
        own.organism.harm = Ratio(lowerOf(own.organism.harm.value + decompression.harmRate * over * dt.value, 1.0f));
    }
}

void step(ref Game game, Time dt) {
    Air around = airAround(game);
    breatheVapor(game, around.vapor, dt);
    decompress(game, around.pressure, dt);
    Pharma* own = &pharma(game);
    if (hasAssay(game)) {
        Maybe!Material seen = game.world.lensSeenMaterial();
        if (seen.exists && game.loaded.materials.hiddenFamilyOf(seen.value).exists) {
            game.noticeConfirming(game.loaded.materials.hiddenFamilyOf(seen.value).value);
        }
    }
    own.sight = Sight.nothing;
    own.organism.clearing = clearingAt(game);
    stepDrips(game, dt);
    quicken(game, dt);
    spreadLife(game, dt);
    liveWild(game, dt);
    own.organism.advance(dt);
    own.remember(dt);
    if (own.bite != Bite.none && game.screen == Screen.none) {
        chew(game, dt);
        own.bite = Bite.held;
    } else {
        own.eating = Maybe!Eating.init;
        if (own.bite == Bite.held) {
            own.bite = Bite.fresh;
        }
    }
    if (isAddedShown(game, &buildCollector)) {
        own.machineAir = machineGathered(game);
        own.machineFill = machineFilled(game);
    }
    if (isAddedShown(game, &buildCatalog)) {
        assay(game, own.catalog);
    }
}

Perception feel(ref const Game game, Perception base) {
    const(Organism)* body = &pharma(game).organism;
    const(Drives)* drives = &game.pharmacy.drives;
    Ratio[SIGNAL_COUNT] signals = body.signaling.signals();
    return (*drives).ailing((*drives).lingering((*drives).feltThrough((*drives).felt(base, signals[]), body.receptors.slice(), body.activity.slice()), body.receptors.slice(), body.lasting.slice()), body.harm);
}

Ratio clearingAt(ref const Game game) {
    return Ratio(higherOf(game.characterState.pull.magnitude, LEAST_CLEARING.value));
}

void upgraded(ref Game game) {
    assayAll(game);
}

void aim(ref Game game, ref const GraphCastHit hit, Material target) {
    Pharma* own = &pharma(game);
    const(Machines)* machines = &game.pharmacy.machines;
    Cell coords = hit.voxelCoords;
    uint cell = cast(uint) cellIndex(game.world.graph.layout.dimension, coords.x, coords.y, coords.z);
    uint slot = game.world.graph.slotOf(hit.chunk.node).value;
    BlockRecord* record = game.world.graph.edits.recordAt(hit.chunk, cell);
    Maybe!LivingReading reading = livingReadingAt(game, hit.chunk, cell, target);
    if (reading.exists) {
        own.living = reading.value;
        own.sight = Sight.living;
    } else if (target == machines.collectorBlock && record !is null) {
        own.gathered = gatheredBy(game, *record, slot);
        own.sight = Sight.collector;
        game.aim.kind = AimKind.usable;
    } else if (target == machines.benchBlock) {
        own.mutation = mutationOddsAt(game, blockPosition(game, hit.chunk, cell));
        own.sight = Sight.bench;
        game.aim.kind = AimKind.usable;
    } else if (target == machines.tapBlock) {
        own.tapped = tappedAt(game, hit.chunk, cell);
        own.sight = Sight.tap;
        game.aim.kind = AimKind.usable;
    }
}

bool use(ref Game game, Material target) {
    const(Machines)* machines = &game.pharmacy.machines;
    if (target == machines.benchBlock) {
        chooseFirstPlants(game);
        game.openAdded(&buildBench);
        return true;
    } else if (target == machines.collectorBlock) {
        game.openAdded(&buildCollector);
        return true;
    } else if (target == machines.catalogBlock) {
        game.openAdded(&buildCatalog);
        return true;
    } else if (target == machines.tapBlock) {
        drain(game, game.machine, game.machineCell);
        return true;
    } else {
        return false;
    }
}

void buildFumes(ref ContentGraph graph, ref Array!float fumes) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            fumes.append(cast(float) graph.number(ContentRef(node, Holder.node), "fumes"));
        }
    }
}

float fumesUnderfoot(ref const Game game) {
    if (!game.characterState.isOnGround()) {
        return 0;
    } else {
        Position at = game.characterState.position;
        Vec3!float down = game.characterState.up.scaled(-(game.character.halfHeight.value + game.blockLength().value / 2));
        Maybe!BlockSpot spot = spotAt(game, Position(at.node, at.local * Motion!float.shift(down)));
        if (!spot.exists) {
            return 0;
        } else {
            Maybe!Material under = game.materialAt(spot.value.chunk, spot.value.cell);
            if (under.exists) {
                return game.pharmacy.fumes.ptr[under.value.id];
            } else {
                return 0;
            }
        }
    }
}

void breatheVapor(ref Game game, float carried, Time dt) {
    float vapor = carried + fumesUnderfoot(game);
    Maybe!Molecule breathed = game.pharmacy.starter.breathed;
    if (vapor > 0 && breathed.exists) {
        organism(game).dose(Dose(breathed.value, Ratio(vapor * dt.value), Route.inhaled));
    }
}

immutable Extension EXTENSION = Extension(NAME, &attach, &detach, &startOver, &step, &feel, &broke, &placed, &use, &aim, &upgraded, &taped, &dosing, &offer, &consume, &combine);

void toggleBody(ref Game game) {
    toggleLinked(game, &buildBody);
}

void toggleReceptors(ref Game game, uint index) {
    final switch (pharma(game).receptorsShown) {
        case ReceptorsShown.none:
            pharma(game).receptorsShown = ReceptorsShown.all;
            break;
        case ReceptorsShown.all:
            pharma(game).receptorsShown = ReceptorsShown.none;
            break;
    }
}

immutable Extra EAT = Extra("eat", ActionInfo("Eat or drink the item in your hand (hold)", "f", Rules.survival), &bite, &letGo);
immutable Extra BODY = Extra("body", ActionInfo("Body", "x", Rules.survival), &toggleBody, null);
