module check.tools;

import core.stdc.stdio : FILE, fprintf, fwrite, stderr;
import base.array : Array;
import base.maybe : MaybeIndex;
import caapi.content : Content;
import check.boulders : printBoulderCensus;
import check.censuses : printCaveCensus, printGroundCensus, printSurfaceCensus;
import check.claims : Ledger, isPrefixOf, isTopicName, namesTopic, writeProblems, writeTally, writeWiki;
import check.coarse : checkCoarseClimate, checkCoarseFootprints, checkCoarseRelief, checkCoarseSurface, checkCoarseUnderside;
import check.farmaps : checkFarMap, checkFarRefinement, checkFarSampling, writeFarImage;
import check.farmix : checkFarMix;
import check.heights : printHeightCensus;
import check.images : compareImages, measureRegion;
import check.lamps : checkFarLamps;
import check.lightmodel : checkLightModel;
import check.options : Arguments, Tool, isSelected;
import check.orders : checkOrder;
import check.pictures : playing;
import check.placed : checkContent;
import check.repaints : checkForget, checkRepaint, dumpStructure, printSlices;
import check.running : ClaimLines, Eye, runAll;
import check.script : Script;
import check.shells : checkShell;
import check.shimmer : measureShimmer;
import check.stress : benchEdits;
import check.tests : TESTS;
import check.views : VIEWS;
import check.virtualchunks : checkVirtualChunks;
import check.voids : printVoidCensus;
import check.wildcensus : printBiologyTables, printWildCensus;
import check.worldbench : benchDrive, benchGen, benchHashMap, benchMesh, benchNearby;
import check.worldhash : dumpWorld, printMaterialCensus, printWorldDigest;
import client.arguments : ExitStatus, REPORT_UNOPENED, closeReport, exitStatus, openReport, sliceOf;
import client.plugins : Worlds;
import common.settings : CHUNK_DIMENSION;
import plugins.controls.bindings : Rules;
import plugins.session.save : Writer, writeGame;

ExitStatus useTool(Content* content, ref const Arguments arguments) {
    if (arguments.tool.value == Tool.shellImage) {
        return runTool(content, arguments, stderr);
    } else {
        FILE* output = openReport(arguments.reportPath);
        if (output is null) {
            fprintf(stderr, "%s %s\n", REPORT_UNOPENED.ptr, arguments.reportPath);
            return ExitStatus.failed;
        } else {
            ExitStatus status = runTool(content, arguments, output);
            closeReport(output);
            return status;
        }
    }
}

ExitStatus runTool(Content* content, ref const Arguments arguments, FILE* output) {
    const(Worlds)* worlds = &content.worlds;
    float radius = arguments.toolRadius();
    final switch (arguments.tool.value) {
        case Tool.claims:
            return stateClaims(content, arguments, output, output, ClaimLines.shown);
        case Tool.wiki:
            return stateClaims(content, arguments, output, stderr, ClaimLines.hidden);
        case Tool.digest:
            return printWorldDigest(*worlds, output, radius, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.chunks:
            return dumpWorld(*worlds, output, radius, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.structure:
            return dumpStructure(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.slices:
            return printSlices(*worlds, output, CHUNK_DIMENSION, arguments.worldgen, arguments.level);
        case Tool.order:
            return checkOrder(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.repaint:
            return checkRepaint(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.forget:
            return checkForget(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.materials:
            return printMaterialCensus(*worlds, output, radius, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.surfaces:
            return printSurfaceCensus(*worlds, output, radius, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.heights:
            return printHeightCensus(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.caves:
            return printCaveCensus(*worlds, output, radius, CHUNK_DIMENSION, arguments.worldgen, content.game.base.sprucePlanks);
        case Tool.grounds:
            return printGroundCensus(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.voids:
            return printVoidCensus(output, content, arguments.worldgen, arguments.samples);
        case Tool.boulders:
            return printBoulderCensus(output, content, arguments.worldgen, arguments.samples);
        case Tool.save:
            return saveView(content, arguments, output);
        case Tool.content:
            return checkContent(content, output, CHUNK_DIMENSION);
        case Tool.biology:
            printBiologyTables(content.pharmacy, output);
            return ExitStatus.ok;
        case Tool.wild:
            printWildCensus(*content, output);
            return ExitStatus.ok;
        case Tool.compare:
            return compareImages(arguments.prefixes.slice(), output);
        case Tool.region:
            return measureRegion(arguments.prefixes.slice(), output);
        case Tool.shimmer:
            return measureShimmer(content, arguments, output);
        case Tool.virtual:
            return checkVirtualChunks(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.shell:
            return checkShell(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.shellImage:
            return writeFarImage(*worlds, output, arguments.reportPath, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.farMix:
            return checkFarMix(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.coarseClimate:
            return checkCoarseClimate(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.coarseFootprints:
            return checkCoarseFootprints(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.coarseRelief:
            return checkCoarseRelief(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.coarseSurface:
            return checkCoarseSurface(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.coarseUnderside:
            return checkCoarseUnderside(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.farMap:
            return checkFarMap(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.farRefinement:
            return checkFarRefinement(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.farSampling:
            return checkFarSampling(*worlds, output, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.farLamps:
            return checkFarLamps(output, content, arguments.worldgen, arguments.radius, arguments.samples);
        case Tool.lightModel:
            return checkLightModel(content, output, arguments.worldgen);
        case Tool.gen:
            return benchGen(*worlds, output, radius, CHUNK_DIMENSION, arguments.worldgen, arguments.profiling);
        case Tool.mesh:
            return benchMesh(*worlds, output, radius, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.drive:
            return benchDrive(*worlds, output, radius, CHUNK_DIMENSION, arguments.worldgen);
        case Tool.nearby:
            benchNearby(*worlds, output, radius, NEARBY_ITERATIONS, CHUNK_DIMENSION);
            return ExitStatus.ok;
        case Tool.hashmap:
            benchHashMap(output);
            return ExitStatus.ok;
        case Tool.edits:
            return benchEdits(output, content, arguments.worldgen);
    }
}

enum uint NEARBY_ITERATIONS = 50;

bool isKnownSelector(const(char)[] selector) {
    size_t index = 0;
    while (index < TESTS.length && !isPrefixOf(selector, TESTS[index].name)) {
        index += 1;
    }
    return isTopicName(selector) || index < TESTS.length;
}

ExitStatus stateClaims(Content* content, ref const Arguments arguments, FILE* output, FILE* progress, ClaimLines lines) {
    Array!(const(char)[]) selectors;
    foreach (prefix; arguments.prefixes.slice()) {
        selectors.append(sliceOf(prefix));
    }
    size_t known = 0;
    while (known < selectors.length && isKnownSelector(selectors.ptr[known])) {
        known += 1;
    }
    ExitStatus status = ExitStatus.usage;
    if (known < selectors.length) {
        fprintf(stderr, "No topic has the name %s, and no test has a name that starts so\n", arguments.prefixes.ptr[known]);
    } else {
        status = runClaims(content, arguments, selectors.slice(), output, progress, lines);
    }
    selectors.release();
    return status;
}

ExitStatus runClaims(Content* content, ref const Arguments arguments, const(const(char)[])[] selectors, FILE* output, FILE* progress, ClaimLines lines) {
    Array!uint chosen;
    foreach (index, ref test; TESTS) {
        if (namesTopic(selectors) || isSelected(test.name, arguments.prefixes.slice())) {
            chosen.append(cast(uint) index);
        }
    }
    Ledger ledger;
    runAll(content, ledger, TESTS, chosen.slice(), arguments.worldgen, Eye.unchecked, progress, lines, selectors);
    if (arguments.tool.value == Tool.wiki) {
        writeWiki(output, ledger, selectors);
    }
    writeTally(progress, ledger, selectors);
    uint problems = writeProblems(progress, ledger);
    ExitStatus status = exitStatus(problems == 0 && ledger.tallyOf(selectors).failedTests == 0);
    ledger.release();
    chosen.release();
    return status;
}

MaybeIndex!uint viewNamed(const(char)[] name) {
    uint index = 0;
    while (index < VIEWS.length && VIEWS[index].name != name) {
        index += 1;
    }
    return MaybeIndex!uint.within(index, cast(uint) VIEWS.length);
}

ExitStatus saveView(Content* content, ref const Arguments arguments, FILE* output) {
    MaybeIndex!uint view = viewNamed(sliceOf(arguments.prefixes.ptr[0]));
    if (!view.exists) {
        fprintf(stderr, "Unknown view %s\n", arguments.prefixes.ptr[0]);
        return ExitStatus.usage;
    } else {
        ExitStatus play(ref Script script) {
            ExitStatus status = script.run(VIEWS[view.value].run);
            if (status == ExitStatus.ok) {
                script.game.rules = Rules.creative;
                Writer writer;
                writeGame(script.game, writer);
                status = exitStatus(fwrite(writer.bytes.ptr, 1, writer.bytes.length, output) == writer.bytes.length);
                writer.bytes.release();
            }
            return status;
        }
        return playing!play(content);
    }
}
