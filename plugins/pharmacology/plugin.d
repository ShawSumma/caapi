module plugins.pharmacology.plugin;

import base.units : Time;
import common.loaded : Loaded;
import common.material : MaterialSet, joined, materialCount;
import common.perception : Perception;
import common.worldgen.palette : Palette;
import plugins.cheats.cheats : Cheat, CheatGroup, fixedName;
import plugins.controls.bindings : Action, Extra;
import plugins.crafting.crafting : CraftingTables, Group;
import plugins.crafting.facts : Facts;
import plugins.crafting.goods : counted, told;
import plugins.crafting.items : itemOf;
import plugins.earth.blocks : BaseBlocks;
import plugins.journal.guide : GuidePage, GuideTables, Quest, QuestId, extraKeyFor, keyFor;
import plugins.pharmacology.assay : ReagentTest;
import plugins.pharmacology.blocks : LabBlocks;
import plugins.pharmacology.breeding : Habits, Strand, Thrives, coreFor;
import plugins.pharmacology.compounds : resetBody;
import plugins.pharmacology.drips : DripRule;
import plugins.pharmacology.drives : addDrives;
import plugins.pharmacology.goods : IRON_PER_LAB, LabGroups, LabStations, LabWares, PLANKS_PER_PRESS, addLabGroups, addLabInsights, addLabRecipes, addLabStations, addLabWares, describeLabBlocks, describeLabWares;
import plugins.pharmacology.kinetics : Route;
import plugins.pharmacology.molecule : Fragment, Molecule, Property, propertyBit;
import plugins.pharmacology.organism : ReceptorHalf, starterBody;
import plugins.pharmacology.panels : BODY_COLUMNS, BODY_NAME, DISPLAY, buildBody;
import plugins.pharmacology.player : BODY, EAT;
import plugins.pharmacology.pocket : PocketKind;
import plugins.pharmacology.saved : SECTION;
import plugins.pharmacology.synthesis : DoseRoute, Reaction, Syntheses, SynthesisRule;
import plugins.pharmacology.tables : PharmacologyTables;
import plugins.screens.hud : Display;
import plugins.screens.screens : LinkedScreen;
import plugins.session.plugin : GameContent;
import plugins.session.save : Section;

enum LabExtra : uint {
    eat,
    body,
}

immutable Section[1] SECTIONS = [SECTION];
immutable Extra[LabExtra.max + 1] EXTRAS = [LabExtra.eat: EAT, LabExtra.body: BODY];
immutable Display[1] DISPLAYS = [DISPLAY];
immutable Cheat[1] CHEATS = [Cheat(&fixedName!"Reset your body", &resetBody, CheatGroup.body)];
immutable LinkedScreen[1] LINKED = [LinkedScreen(BODY_NAME, BODY_NAME, &buildBody, LabExtra.body, BODY_COLUMNS)];

struct LabContent {
    LabBlocks blocks;
    LabWares wares;
    LabStations stations;
    LabGroups groups;
    QuestId pressQuest;
    QuestId labQuest;
}

LabContent addPharmacology(ref CraftingTables craft, ref Facts known, ref GuideTables guide, ref PharmacologyTables tables, ref Loaded loaded, ref const GameContent game, LabBlocks blocks, Group oxidants) {
    LabContent lab;
    lab.blocks = blocks;
    lab.wares = addLabWares(craft);
    lab.stations = addLabStations(craft, blocks);
    lab.groups = addLabGroups(craft, game.base, oxidants);
    addLabInsights(craft, game, blocks, lab.groups);
    addLabRecipes(craft, game, blocks, lab.wares, lab.stations, lab.groups);
    describeLabWares(known, lab.wares);
    describeLabBlocks(known, game.base, blocks);
    addLabQuests(guide, game, lab);
    addLabPages(guide, game);
    addLenses(loaded, game.base, blocks);
    growOnRock(loaded.palette, game.base);
    tables.cover(loaded.materials.materialCount());
    tables.starter = starterBody();
    addDrives(tables.drives, game.base.families);
    addLife(tables, game.base);
    addSyntheses(tables.syntheses, lab.wares, lab.stations);
    addMachines(tables, game.base, lab);
    return lab;
}

void addLenses(ref Loaded loaded, ref const BaseBlocks base, ref const LabBlocks blocks) {
    Perception plain;
    Perception mist = plain.revealing(base.families.mist);
    Perception tide = plain.revealing(base.families.tide);
    Perception ember = plain.revealing(base.families.ember);
    loaded.lenses.add(blocks.mistLens, mist, loaded.materials);
    loaded.lenses.add(blocks.tideLens, tide, loaded.materials);
    loaded.lenses.add(blocks.emberLens, ember, loaded.materials);
}

void growOnRock(ref Palette palette, ref const BaseBlocks base) {
    palette.rootPlant(base.manyhead, base.rockGround());
    palette.rootPlant(base.hangvine, base.stones().joined(MaterialSet.of(base.ironOre, base.copperOre, base.sulfur, base.woodPlanks, base.firedBrick, base.limeBrick, base.concrete)));
}

void addLife(ref PharmacologyTables tables, ref const BaseBlocks base) {
    Molecule mistOpening = coreFor(tables.starter.genome, PocketKind.brake, ReceptorHalf.a);
    Molecule mistClosing = coreFor(tables.starter.genome, PocketKind.trigger, ReceptorHalf.a);
    Molecule swayer = coreFor(tables.starter.genome, PocketKind.brake, ReceptorHalf.b);
    Molecule lifting = coreFor(tables.starter.genome, PocketKind.brake, ReceptorHalf.a, ReceptorHalf.b);
    Molecule dulling = coreFor(tables.starter.genome, PocketKind.trigger, ReceptorHalf.c);
    with (tables.habits) {
        addLiving(base.oakLeaves, base.birchLeaves, base.spruceLeaves, base.jungleLeaves, base.acaciaLeaves, base.cherryLeaves, base.mapleLeaves, base.willowLeaves);
        addLiving(base.grass, base.lushGrass, base.coarseGrass, base.dryGrass, base.mudGrass, base.caveGrass);
        addLiving(base.oakLog, base.birchLog, base.spruceLog, base.jungleLog, base.acaciaLog, base.cherryLog, base.mapleLog, base.mushroomStem, base.flowerStem);
        addLiving(base.cactus, base.mushroomCap, base.petals, base.pollen, base.berries, base.hangfruit);
        addPlant(base.fern, Thrives.wet);
        addPlant(base.flower);
        addPlant(base.thornbush, Thrives.arid);
        addPlant(base.moss, Thrives.cold);
        addPlant(base.rockglow, Thrives.wet);
        addPlant(base.manyheadBud);
        addHanging(base.hangvine, 6, Strand(base.hangfruit, 0.25f, 4, 14));
        addBranching(base.manyhead, base.manyheadBud);
        addMakers(swayer, base.cactus, base.mushroomCap, base.manyheadBud);
        addMakers(lifting, base.petals, base.pollen, base.berries, base.flower, base.hangfruit);
        addMakers(mistOpening, base.fern);
        addMakers(mistClosing, base.thornbush);
        addMakers(dulling, base.moss, base.rockglow);
        drinks = MaterialSet.of(base.water);
        purgers = MaterialSet.of(base.sunlight);
    }
    tables.quenching.ptr[base.water.id] = 1;
    tables.tapped = base.woods();
}

void addSyntheses(ref Syntheses made, ref const LabWares wares, ref const LabStations at) {
    made.rules.append(SynthesisRule("Get extract", Reaction.extract, at.press, Time(2)));
    made.rules.append(SynthesisRule("Make a dose", Reaction.press, at.press, Time(2), 3));
    made.rules.append(SynthesisRule("Separate", Reaction.separate, at.column, Time(6)));
    made.rules.append(SynthesisRule("Oxidize", Reaction.oxidize, at.lab, Time(3), 1, wares.oxidizer));
    made.rules.append(SynthesisRule("Wear off faster", Reaction.conjugate, at.lab, Time(3), 1, wares.conjugant));
    made.rules.append(SynthesisRule("Cut off a piece", Reaction.cleave, at.lab, Time(4), 1, wares.cleaver));
    made.rules.append(SynthesisRule("Add polar piece", Reaction.attach, at.lab, Time(4), 1, wares.polarPiece, Fragment.of(propertyBit(Property.polar))));
    made.rules.append(SynthesisRule("Add charged piece", Reaction.attach, at.lab, Time(4), 1, wares.chargedPiece, Fragment.of(propertyBit(Property.charged))));
    made.rules.append(SynthesisRule("Add bulky piece", Reaction.attach, at.lab, Time(4), 1, wares.bulkyPiece, Fragment.of(propertyBit(Property.bulky))));
    DoseRoute swallow = {filled: wares.dose, route: Route.ingested};
    DoseRoute inhale = {filled: wares.filledInhaler, device: wares.inhaler, route: Route.inhaled};
    DoseRoute inject = {filled: wares.filledSyringe, device: wares.syringe, uses: 1, route: Route.injected};
    made.routes.append(swallow);
    made.routes.append(inhale);
    made.routes.append(inject);
}

void addMachines(ref PharmacologyTables tables, ref const BaseBlocks base, ref const LabContent lab) {
    with (tables.machines) {
        collectorBlock = lab.blocks.collector;
        benchBlock = lab.blocks.bench;
        catalogBlock = lab.blocks.bookFinder;
        tapBlock = lab.blocks.tap;
        mutagenItem = itemOf(base.sulfur);
        doseItem = lab.wares.dose;
        extractItem = lab.wares.extract;
        assayItems.append(lab.wares.assayKit);
    }
    tables.tests.append(ReagentTest(lab.wares.chargeReagent, Property.charged));
    tables.tests.append(ReagentTest(lab.wares.bulkReagent, Property.bulky));
    tables.tests.append(ReagentTest(lab.wares.polarReagent, Property.polar));
    tables.dripRules.ptr[lab.blocks.drip.id] = DripRule(0.2f, 0.4f, 0.6f);
}

void addLabQuests(ref GuideTables guide, ref const GameContent game, ref LabContent lab) {
    Quest press = {topic: game.topics.firstSteps, title: "Make an extract press", text: told!("Make it at the workbench from " ~ counted!PLANKS_PER_PRESS ~ " planks and 3 stone. It gets extract out of leaves, plants and other living blocks, and makes doses from the extract."), made: itemOf(lab.blocks.press)};
    lab.pressQuest = guide.addQuest(press, game.quests.stone);
    Quest labs = {topic: game.topics.firstSteps, title: "Make a lab", text: told!("Make it at the anvil from " ~ counted!IRON_PER_LAB ~ " iron bars and 3 glass. It changes compounds, and makes an assay kit that shows what they do to you."), made: itemOf(lab.blocks.lab)};
    lab.labQuest = guide.addQuest(labs, game.quests.ironPickaxe);
    Quest clockwork = {topic: game.topics.pipes, title: "Make a clockwork", text: "Make it at a lab from 1 logic block and 6 steel. It works a station for you: open the station and click Clockwork to install it.", made: game.wares.clockwork};
    guide.addQuest(clockwork, lab.labQuest, game.quests.logic, game.quests.steel);
}

void addLabPages(ref GuideTables guide, ref const GameContent game) {
    guide.addPage(GuidePage(game.sections.life, "Living things", told!("Leaves, grass, wood, ferns, flowers, thornbush, moss, cactus and mushrooms are living. Each has genes, and the genes decide which compound it makes. 2 plants of the same kind can make different ones.|A plant that you place ripens after a while. A ripe plant gives more the better the climate suits it. A wild plant gives only 1. Fern likes wet ground, thornbush dry ground and moss the cold. The map (" ~ keyFor!(Action.map) ~ ") names the plants that grow best where you are.|If you leave a ripe plant alone, it dies in the end and seeds the ground next to it, so plants spread. How fast they grow depends on the air. On Ochre it takes minutes.|A stack can hold several kinds of one plant, each with its own colored mark. Point at the stack to compare their genes. Press " ~ keyFor!(Action.turnBundle) ~ " to change which kind is on top.")));
    guide.addPage(GuidePage(game.sections.life, "Breeding", "At a breeding bench, click 2 of your plants to choose them. Crossing them gives a plant with genes from both. The bench shows the mutation chance. It is higher in some air, and with sulfur in your inventory.|Taking an enzyme uses up the first plant. Your body can then work on compounds that it left alone before."));
    guide.addPage(GuidePage(game.sections.life, "Compounds", told!("Hold " ~ extraKeyFor!(LabExtra.eat) ~ " to eat the living block in your hand. An extract press squeezes drops of extract out of living blocks instead, and makes 27 drops into a dose. Extracts and doses are items. Keep them in a chest like anything else.|Hold a dose and press " ~ keyFor!(Action.use) ~ " to swallow it. Some of a swallowed dose is lost in the stomach. To inhale or inject it, pick it up in your inventory and click an inhaler or a syringe with it. Once you have taken a compound, point at it to read what it does to you.|A compound is made of pieces, and its pieces decide which receptors it fits, and so what it does to you. A lab can add a piece, which is polar, charged or bulky. It can also cut a piece off, change whether a piece is polar, or make the compound wear off faster. Each change uses up something made at the lab.|An assay kit in an instrument slot shows what a compound does before you take it. An air collector fills with the air around it for you to breathe in. In the library, a book finder shows which shelf has the book about a compound.")));
    guide.addPage(GuidePage(game.sections.life, "Testing and drips", "Reagents are cheaper than an assay kit. Click a dose with a reagent in your inventory. Each one changes color on a compound with 1 kind of piece, and the dose then tells what you found. If a reagent changes color, the compound may be harmful. If the charge reagent or the bulk reagent stays clear, it is safe.|A column, made at a lab, gives the full amount of every compound in a living block.|A drip gives you its compound while you stand next to it and keeps the level in your blood steady. Use a dose on it to load it. Your receptors still lose sensitivity, so take breaks and drink water. If you take a lot of a compound, an aftereffect stays. It fades only once the receptor is empty.|The place changes a dose. In dense air you inhale more, in low gravity your blood clears more slowly, and some air oxidizes what you inhale."));
    guide.addPage(GuidePage(game.sections.clones, "Clones and compounds", "A clone needs the same compounds in its body that you had when you started the recording. When you place its spool, it takes 1 dose of each from your inventory.|If you do not have them, the clone goes on without them. It then falls through hidden stones, which only a sense shows."));
    guide.addPage(GuidePage(game.sections.life, "Receptors", told!("Your body has receptors. Each is made of 2 halves and is named after them, such as AB. Each controls something of its own, such as your speed, your weight or the colors you see. A compound that fits a receptor switches it up or down, or blocks it.|What you feel is listed on the left of the view. The Body screen (" ~ extraKeyFor!(LabExtra.body) ~ ") also shows what is in your body. Its details show each active receptor with what it does to you. The bar shows how full a receptor is, and the thin strip under it how strongly it is switched.|A receptor that stays full loses sensitivity, and works the other way for a while once it is empty. Water slows that down. Some compounds injure you. Injuries heal with time. Eating a sun lamp removes all compounds from your body.")));
}
