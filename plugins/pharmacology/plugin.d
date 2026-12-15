module plugins.pharmacology.plugin;

import common.content.content : graphOf;
import common.content.graph : ContentGraph;
import plugins.api.api : Registry;
import plugins.api.content : Content, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import plugins.game.bindings : addAction;
import plugins.game.game : extend;
import plugins.game.hud : displays;
import game = plugins.game.plugin;
import plugins.game.save : sections;
import plugins.game.screens : Cheat, Sheet, addMachineScreen, cheats, extraSheets, fixedName;
import plugins.pharmacology.assay : buildTests;
import plugins.pharmacology.breeding : buildHabits;
import plugins.pharmacology.drips : buildDrips;
import plugins.pharmacology.drives : buildCatalystDrives, buildDrives, buildHarmDrives, buildReceptorDrives;
import plugins.pharmacology.machines : buildMachines, defineMachines;
import plugins.pharmacology.organism : buildOrganism;
import plugins.pharmacology.panels : BODY_SHEET, CHEMISTRY_SHEET, DISPLAY, MICROSCOPE_SHEET, buildBench, buildBody, buildCatalog, buildChemistry, buildCollector, buildMicroscope;
import plugins.pharmacology.grounds : buildGrounds;
import plugins.pharmacology.player : DOSE, EAT, EXTENSION, benchScreen, buildDrinks, buildFumes, catalogScreen, clearBody, collectorScreen, doseNext, doseNextName, guest;
import plugins.pharmacology.saved : SECTION;
import plugins.pharmacology.synthesis : buildRoutes, buildSyntheses;

enum string NAME = "pharmacology";

void resolve(const(Content)* content) {
    ContentGraph* graph = &graphOf(content);
    buildOrganism(*graph);
    buildHabits(*graph);
    buildDrives(*graph);
    buildReceptorDrives(*graph);
    buildHarmDrives(*graph);
    buildCatalystDrives(*graph);
    buildSyntheses(*graph);
    buildRoutes(*graph);
    buildMachines(*graph);
    buildFumes(*graph);
    buildDrinks(*graph);
    buildGrounds(*graph);
    buildTests(*graph);
    buildDrips(*graph);
}

immutable Dependency[1] NEEDS = [dependencyOn(game.NAME)];
immutable Manifest MANIFEST = Manifest(NAME, FIRST_VERSION, NEEDS[], &defineMachines, &resolve, null, null, import("plugins/pharmacology/pharmacology.decl"), import("plugins/pharmacology/pharmacology.content"));

void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    guest = extend(EXTENSION);
    displays.append(DISPLAY);
    extraSheets.append(Sheet(BODY_SHEET, &buildBody));
    extraSheets.append(Sheet(CHEMISTRY_SHEET, &buildChemistry));
    extraSheets.append(Sheet(MICROSCOPE_SHEET, &buildMicroscope));
    benchScreen = addMachineScreen(&buildBench);
    collectorScreen = addMachineScreen(&buildCollector);
    catalogScreen = addMachineScreen(&buildCatalog);
    sections.append(SECTION);
    addAction(EAT);
    addAction(DOSE);
    cheats.append(Cheat(&doseNextName, &doseNext));
    cheats.append(Cheat(&fixedName!"clear your body", &clearBody));
}
