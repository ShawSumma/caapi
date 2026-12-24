module plugins.pharmacology.plugin;

import common.content.content : graphOf, loadedOf;
import common.content.graph : ContentGraph;
import common.content.load : Loaded;
import contract.content : Content, Dependency, FIRST_VERSION, Manifest, dependencyOn, stateOf;
import contract.registry : Registry;
import plugins.game.bindings : Extra;
import plugins.game.cheats : Cheat, CheatGroup, fixedName;
import plugins.game.hud : Display;
import game = plugins.game.plugin;
import plugins.game.save : Section;
import plugins.game.screens : LinkedScreen;
import plugins.pharmacology.assay : buildTests;
import plugins.pharmacology.breeding : buildHabits;
import plugins.pharmacology.compounds : clearBody, doseNext, doseNextName;
import plugins.pharmacology.drips : buildDrips;
import plugins.pharmacology.drives : buildCatalystDrives, buildDrives, buildHarmDrives, buildReceptorDrives;
import plugins.pharmacology.eating : buildDrinks;
import plugins.pharmacology.machines : buildMachines, defineMachines;
import plugins.pharmacology.organism : buildOrganism;
import plugins.pharmacology.panels : BODY_COLUMNS, BODY_NAME, DISPLAY, buildBody;
import plugins.pharmacology.grounds : buildGrounds;
import plugins.pharmacology.player : BODY, DOSE, EAT, buildFumes;
import plugins.pharmacology.saved : SECTION;
import plugins.pharmacology.synthesis : buildRoutes, buildSyntheses;
import plugins.pharmacology.tables : PharmacologyTables;

enum string NAME = "pharmacology";

void resolve(const(Content)* content, void* state) {
    ContentGraph* graph = &graphOf(content);
    Loaded* loaded = &loadedOf(content);
    PharmacologyTables* made = &stateOf!PharmacologyTables(state);
    buildOrganism(*graph, made.starter);
    buildHabits(*graph, loaded.materials, made.starter.genome, made.habits);
    buildDrives(*graph, loaded.materials, made.drives);
    buildReceptorDrives(*graph, loaded.materials, made.starter.halfNodes.slice(), made.drives);
    buildHarmDrives(*graph, loaded.materials, made.drives);
    buildCatalystDrives(*graph, made.starter.halfNodes.slice(), made.drives);
    buildSyntheses(*graph, made.syntheses);
    buildRoutes(*graph, made.syntheses);
    buildMachines(*graph, made.machines);
    buildFumes(*graph, made.fumes);
    buildDrinks(*graph, made.quenching);
    buildGrounds(*graph, loaded.palette, made.grounds);
    buildTests(*graph, made.tests);
    buildDrips(*graph, made.dripRules);
}

immutable Dependency[1] NEEDS = [dependencyOn(game.NAME)];
immutable Manifest MANIFEST = Manifest(NAME, FIRST_VERSION, NEEDS[], &defineMachines, &resolve, null, null, import("plugins/pharmacology/pharmacology.decl"), import("plugins/pharmacology/pharmacology.content"), PharmacologyTables.sizeof);

immutable Section[1] SECTIONS = [SECTION];
immutable Extra[3] EXTRAS = [EAT, DOSE, BODY];
immutable Display[1] DISPLAYS = [DISPLAY];
immutable Cheat[2] CHEATS = [Cheat(&doseNextName, &doseNext, CheatGroup.body), Cheat(&fixedName!"Remove all compounds from your body", &clearBody, CheatGroup.body)];
immutable LinkedScreen[1] LINKED = [LinkedScreen(BODY_NAME, BODY_NAME, &buildBody, BODY.name, BODY_COLUMNS)];

void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
}
