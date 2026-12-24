module app.shots;

import core.stdc.math : acosh, asinh, cos, coshf, sin, sinh, sinhf, sqrt, sqrtf;
import core.stdc.stdio : FILE, fprintf, printf, snprintf, stderr;
import core.stdc.stdlib : free, malloc;
import core.stdc.string : memcpy;
import app.capture : Advance, CaptureHeader, Replay, headerProblem;
import app.farcheck : FarMatch, Frame, GroundRays, HedgeSight, LEAST_SEAM_PIXELS, Seam, Shimmer, Struck, ZONE_FAR, ZONE_VOXELS, addFlicker, addShimmer, eyeInNodeOf, eyeToAnchorOf, farMatch, farSeam, frameOf, groundRays, hedgeSight, unzonedOf, zonesOf;
import app.main : Arguments;
import app.script : Script;
import app.scripts.views : eyeOf, seenFromEye;
import app.session : PATH_CAPACITY, readFile;
import base.array : Array;
import base.clock : MILLISECONDS_PER_SECOND, nowSeconds;
import base.maybe : Maybe, MaybeIndex;
import base.names : textFor;
import base.numbers : PI, clamped, higherOf, lowerOf;
import base.units : Angle, Time;
import base.vector3 : scaled;
import bindings.platform : VkExtent2D;
import client.arguments : ExitStatus, REPORT_UNOPENED, StartupError, closeReport, exitStatus, openReport, sliceOf;
import client.camera : CAMERA_FORWARD;
import client.farfield : FarColor;
import client.farlamps : CONE_COUNT, CUBE_MEAN_SHADOW, CellKey, ChunkBlocks, FarLamp, FarLamps, LampAgreement, agreementWithin, blocksOf, cellKeyOf, lampSeen;
import client.graphics.farscene : RenderPace;
import client.graphics.renderer : Renderer;
import client.graphics.uniforms : HALF_VERTICAL_FOV, materialAtEye;
import client.graphics.voxels.drawlist : ChunkMark, RenderChunk, fineReachOf, subPixelReach;
import client.growing : growthProblem;
import client.hosting : cellLengthOf;
import client.png : writePng;
import client.streaming : Pacing;
import client.structures : StructureProblem;
import client.system : makeDirectory, makeParentDirectories;
import client.tasks : usableWorkers;
import client.world : LocalWorld;
import common.color : LUMA, srgbToLinear;
import common.graph : NodeId;
import common.lightfield : ChunkLight, OPEN_LEVEL, glowIn, skyIn;
import common.material : isSeeThrough;
import app.linked : LINKAGE;
import app.scripts.claims : Ledger;
import common.node : Chunk, ChunkSlot, ChunkState;
import common.neighbors : isBorderingVoid;
import common.raycast.graph : GraphCastHit;
import common.position : Position;
import common.settings : CHUNK_DIMENSION;
import common.worldgen.climatehere : ensurePlaneHeight, ensureUndersideAt;
import common.worldgen.generation : Worldgen;
import common.worldgen.horospheres : ROOT;
import common.worldgen.shell : MOST_SHELL_REGIONS;
import common.worldgen.structure : nodeToNode;
import geometry.honeycomb : CORNER_COUNT;
import contract.flags : Flags;
import contract.material : Material;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.game.config : ClientConfig;
import plugins.game.game : ChunkSupply, Game;
import plugins.game.hud : Box, Hud;
import plugins.game.input : Controls;
import plugins.game.keys : FrameInput, Key;
import plugins.game.markers : buildMarkers;
import plugins.game.restart : placeStructure, worldIndexNamed, worldgenOf;
import plugins.game.save : SaveData, SaveHeader, applyEdits, applyState, entryOf, readGame;
import plugins.game.ui : UiAction;
import plugins.game.worldmenu : PickKind, SaveEntry, WorldPick;

enum double FAR_LEAST_MATCH = 0.9;
enum double FAR_SEAM_TOLERANCE = 0.1;
enum double REPLAY_FRAME_SECONDS = 1.0 / 30;
enum uint SHIMMER_FRAMES = 8;
enum float SHIMMER_TURN = 0.002f;
enum float SHIMMER_SECONDS = 1.0f / 60;

ExitStatus withOffscreen(alias work)(Arguments arguments, uint width, uint height) {
    FILE* report = openReport(arguments.reportPath);
    if (report is null) {
        StartupError(null, REPORT_UNOPENED, arguments.reportPath).report(arguments.program);
        return ExitStatus.failed;
    } else {
        Renderer* renderer = cast(Renderer*) malloc(Renderer.sizeof);
        *renderer = Renderer.init;
        ClientConfig config;
        arguments.applySettings(config);
        renderer.far.subpixels = config.subpixels;
        renderer.swapchain.scaleSetting = config.renderScale.value;
        if (arguments.renderScale.exists) {
            renderer.swapchain.scaleSetting = arguments.renderScale.value;
        }
        const(char)* problem = renderer.setupOffscreen(VkExtent2D(width, height), CHUNK_DIMENSION, arguments.worlds.loaded.materials);
        ExitStatus status = ExitStatus.failed;
        if (problem !is null) {
            StartupError(null, problem, null).report(arguments.program);
        } else {
            status = work(report, *renderer);
            renderer.cleanup();
        }
        free(renderer);
        closeReport(report);
        return status;
    }
}

ExitStatus withOnDemandGame(alias work)(Arguments arguments, uint width, uint height) {
    ExitStatus onRenderer(FILE* report, ref Renderer renderer) {
        ClientConfig config;
        arguments.applySettings(config);
        Worldgen worldgen = arguments.worldgen;
        worldgen.shape = config.blockShape;
        Game game = Game.make(worldgen, config.reach, arguments.worlds, &LINKAGE, usableWorkers());
        game.world.renderRadius = arguments.renderRadius;
        game.supply = ChunkSupply.onDemand;
        ExitStatus status = placedStatus(game, arguments);
        if (status == ExitStatus.ok) {
            status = work(report, renderer, game);
        }
        game.release();
        return status;
    }
    return withOffscreen!onRenderer(arguments, width, height);
}

ExitStatus renderScreenshot(Arguments arguments) {
    if (arguments.savePath !is null) {
        return renderSaved(arguments);
    } else {
        ExitStatus work(FILE* report, ref Renderer renderer, ref Game game) {
            return captureScreenshot(arguments, report, renderer, game);
        }
        return withOnDemandGame!work(arguments, arguments.benchWidth, arguments.benchHeight);
    }
}

ExitStatus renderSaved(Arguments arguments) {
    Maybe!(Array!ubyte) bytes = readFile(arguments.savePath);
    if (!bytes.exists) {
        fprintf(stderr, "%s: cannot read the save %s\n", arguments.program, arguments.savePath);
        return ExitStatus.failed;
    } else {
        ExitStatus work(FILE* report, ref Renderer renderer) {
            return renderSave(arguments, report, renderer, bytes.value.slice());
        }
        ExitStatus status = withOffscreen!work(arguments, arguments.benchWidth, arguments.benchHeight);
        bytes.value.release();
        return status;
    }
}

ExitStatus renderSave(Arguments arguments, FILE* report, ref Renderer renderer, const(ubyte)[] bytes) {
    Maybe!SaveEntry entry = entryOf(sliceOf(arguments.savePath), bytes[0 .. lowerOf(bytes.length, SaveHeader.sizeof)]);
    MaybeIndex!uint world;
    if (entry.exists) {
        world = (*arguments.worlds).worldIndexNamed(entry.value.worldName());
    }
    if (!world.exists) {
        fprintf(report, "screenshot: the save %s is not of a playable world this build has\n", arguments.savePath);
        return ExitStatus.failed;
    } else {
        ClientConfig config;
        arguments.applySettings(config);
        Worldgen worldgen = (*arguments.worlds).worldgenOf(WorldPick(world.value, PickKind.world));
        worldgen.shape = entry.value.shape;
        Game game = Game.make(worldgen, config.reach, arguments.worlds, &LINKAGE, usableWorkers());
        game.rules = entry.value.rules;
        game.world.renderRadius = arguments.renderRadius;
        game.supply = ChunkSupply.onDemand;
        SaveData saved;
        const(char)* problem = readGame(bytes, game, saved);
        ExitStatus status = ExitStatus.failed;
        if (problem !is null) {
            fprintf(report, "screenshot: the save %s %s\n", arguments.savePath, problem);
        } else {
            applyEdits(game, saved);
            status = placedStatus(game, arguments);
            if (status == ExitStatus.ok) {
                applyState(game, saved);
                status = renderSettled(arguments, report, renderer, game, Maybe!UiAction.init, Maybe!Position.init);
            }
        }
        saved.release();
        game.release();
        return status;
    }
}

ExitStatus captureScreenshot(Arguments arguments, FILE* report, ref Renderer renderer, ref Game game) {
    Ledger ledger;
    Script script = Script.make(&game, report, &ledger);
    ExitStatus ran = script.run(arguments.view.run);
    ledger.release();
    if (ran != ExitStatus.ok) {
        fprintf(report, "screenshot: not taken, the view failed\n");
        return ExitStatus.failed;
    } else {
        return renderSettled(arguments, report, renderer, game, script.hovered, script.aimed);
    }
}

ExitStatus renderSettled(Arguments arguments, FILE* report, ref Renderer renderer, ref Game game, Maybe!UiAction hovered, Maybe!Position aimed) {
    uint width = arguments.benchWidth;
    uint height = arguments.benchHeight;
    SettledFrame frame = SettledFrame.of(renderer, game, report, width, height);
    frame.hovered = hovered;
    ExitStatus settled = frame.render(Time(0));
    makeParentDirectories(arguments.screenshotPath);
    ExitStatus written = exitStatus(writePng(arguments.screenshotPath, width, height, renderer.capture()));
    if (aimed.exists) {
        reportAimed(report, renderer, game.world, aimed.value, width, height);
    }
    fprintf(report, "screenshot: %s after %u frames (%u chunks meshed, %u faces, %u of them with surface detail)\n", textFor(written == ExitStatus.ok, "written", "failed"), frame.frames, renderer.meshes.meshedChunks, renderer.meshes.allocator.used(), renderer.meshes.detailAllocator.used());
    fprintf(report, "screenshot: the load around the camera: load radius %.2f, deep radius %.2f\n", game.world.loadRadius(), game.world.deepRadius());
    Maybe!Material aroundEye = materialAtEye(game.world);
    if (aroundEye.exists) {
        const(char)[] eyeIn = game.loaded.materials.names.ptr[aroundEye.value.id];
        fprintf(report, "screenshot: the eye is in %.*s\n", cast(int) eyeIn.length, eyeIn.ptr);
    }
    Maybe!Material looked = game.world.targetMaterial();
    if (looked.exists) {
        const(char)[] seen = game.loaded.materials.names.ptr[looked.value.id];
        const(char)[] standIn = game.loaded.materials.names.ptr[game.loaded.palette.standIn.id];
        fprintf(report, "screenshot: the crosshair is on %.*s (the stand-in for deferred rock is %.*s)\n", cast(int) seen.length, seen.ptr, cast(int) standIn.length, standIn.ptr);
        GraphCastHit hit = game.world.castCenterRay().value;
        ChunkSlot aimedChunk = ChunkSlot(game.world.graph.slotOf(hit.chunk.node).value, hit.chunk.corner);
        const(Chunk)* aimedAt = game.world.graph.chunks.at(aimedChunk);
        fprintf(report, "screenshot: its chunk's materials %s, %s the void, %s\n", textFor(aimedAt.hasDeferredMaterials, "deferred", "resolved"), textFor(game.world.graph.isBorderingVoid(aimedChunk), "bordering", "not bordering"), textFor(aimedAt.isResolving, "queued to resolve", "not queued"));
    }
    reportAhead(report, game.world);
    fprintf(report, "screenshot: mean luminance %.4f\n",meanLuminanceOf(renderer.capture(), width, height));
    GroundRays rays = groundRays(game.world, width, height);
    fprintf(report, "screenshot: rays meeting one of the camera node's %u ground planes: %u of %u pixels, nearest at %.2f, farthest at %.2f\n", rays.grounds, rays.hit, rays.pixels, rays.nearest, rays.farthest);
    bool matching = true;
    if (game.world.graph.structures.blueprint.shell.exists) {
        double switchAt = subPixelReach(cast(float) cellLengthOf(game.world.graph.layout), height, HALF_VERTICAL_FOV.value);
        FarMatch match = farMatch(game.world, renderer.far.shellColors, renderer.capture(), width, height, switchAt);
        matching = match.edgesSeen >= FAR_LEAST_MATCH * match.edges;
        fprintf(report, "screenshot: far field against the CPU's regions: %u of %u predicted borders seen, %u of %u predicted insides even, from %.2f out of the centre\n", match.edgesSeen, match.edges, match.flatsSeen, match.flats, acosh((eyeToAnchorOf(game.world) * Vec4!double.origin()).c[3]));
        HedgeSight sight = hedgeSight(game.world, renderer.capture(), width, height, switchAt);
        if (sight.pixels > 0) {
            fprintf(report, "screenshot: rays through the generator past the switch: %u pixels, mean elevation cosine %.3f, hedge standing over the hit %.3f, first struck floor %.3f hedge %.3f other %.3f nothing %.3f\n", sight.pixels, sight.elevation / sight.pixels, cast(double) sight.covered / sight.pixels, cast(double) sight.struck[Struck.floor] / sight.pixels, cast(double) sight.struck[Struck.hedge] / sight.pixels, cast(double) sight.struck[Struck.other] / sight.pixels, cast(double) sight.struck[Struck.nothing] / sight.pixels);
        }
        if (sight.voxels[Struck.floor].count > 0 && sight.voxels[Struck.hedge].count > 0) {
            fprintf(report, "screenshot: voxels before the switch by the generator's first struck: floor %u pixels luminance %.4f spread %.4f, hedge %u pixels luminance %.4f spread %.4f\n", sight.voxels[Struck.floor].count, sight.voxels[Struck.floor].mean(), sight.voxels[Struck.floor].spread(), sight.voxels[Struck.hedge].count, sight.voxels[Struck.hedge].mean(), sight.voxels[Struck.hedge].spread());
        }
        if (sight.far[Struck.floor].count > 0 && sight.far[Struck.hedge].count > 0 && sight.voxels[Struck.floor].count > 0 && sight.voxels[Struck.hedge].count > 0) {
            fprintf(report, "screenshot: by class across the switch: floor far field %.4f against voxels %.4f (ratio %.3f), hedge far field %.4f against voxels %.4f (ratio %.3f)\n", sight.far[Struck.floor].mean(), sight.voxels[Struck.floor].mean(), sight.far[Struck.floor].mean() / sight.voxels[Struck.floor].mean(), sight.far[Struck.hedge].mean(), sight.voxels[Struck.hedge].mean(), sight.far[Struck.hedge].mean() / sight.voxels[Struck.hedge].mean());
        }
        bool isMixMeasured = sight.pixels >= LEAST_SEAM_PIXELS && sight.predictedFar() > 0;
        if (isMixMeasured) {
            double mixRatio = sight.farSum / sight.pixels / sight.predictedFar();
            fprintf(report, "screenshot: far field past the switch %.4f against the voxels' class luminances at its footprints' own mix (floor %.3f hedge %.3f other %.3f) %.4f, ratio %.3f\n", sight.farSum / sight.pixels, sight.footprintShares[Struck.floor] / sight.pixels, sight.footprintShares[Struck.hedge] / sight.pixels, sight.footprintShares[Struck.other] / sight.pixels, sight.predictedFar(), mixRatio);
            fprintf(report, "screenshot: far field's spread between pixels %.4f against the spread of the voxels' class luminances at each pixel's footprint %.4f, ratio %.3f\n", sight.farSpread(), sight.predictedSpread(), sight.farSpread() / sight.predictedSpread());
            if (!(mixRatio > 1 - FAR_SEAM_TOLERANCE) || !(mixRatio < 1 + FAR_SEAM_TOLERANCE)) {
                matching = false;
            }
        }
        if (sight.besideHedge.count > 0 && sight.openFloor.count > 0) {
            fprintf(report, "screenshot: voxel floor within a block of a hedge %u pixels luminance %.4f, farther %u pixels luminance %.4f\n", sight.besideHedge.count, sight.besideHedge.mean(), sight.openFloor.count, sight.openFloor.mean());
        }
        Seam seam = farSeam(game.world, renderer.capture(), width, height, switchAt, cellLengthOf(game.world.graph.layout));
        foreach (region; 0 .. MOST_SHELL_REGIONS) {
            if (seam.voxels[region].count >= LEAST_SEAM_PIXELS && seam.far[region].count >= LEAST_SEAM_PIXELS) {
                double ratio = seam.far[region].mean() / seam.voxels[region].mean();
                double spreads = seam.far[region].cellSpread() / seam.voxels[region].cellSpread();
                fprintf(report, "screenshot: region %u across the switch at %.2f: voxels %u pixels luminance %.4f spread %.4f (a cell's %.4f), far field %u pixels luminance %.4f spread %.4f (a cell's %.4f), luminance ratio %.3f, cell spread ratio %.3f\n", region, switchAt, seam.voxels[region].count, seam.voxels[region].mean(), seam.voxels[region].spread(), seam.voxels[region].cellSpread(), seam.far[region].count, seam.far[region].mean(), seam.far[region].spread(), seam.far[region].cellSpread(), ratio, spreads);
                if (!isMixMeasured && (!(ratio > 1 - FAR_SEAM_TOLERANCE) || !(ratio < 1 + FAR_SEAM_TOLERANCE))) {
                    matching = false;
                }
            }
        }
        sight.release();
    }
    if (settled == ExitStatus.ok) {
        double switchAt = subPixelReach(cast(float) cellLengthOf(game.world.graph.layout), height, HALF_VERTICAL_FOV.value);
        size_t pixels = cast(size_t) width * height;
        ubyte[] zones = (cast(ubyte*) malloc(pixels))[0 .. pixels];
        if (game.world.graph.structures.blueprint.shell.exists) {
            zonesOf(game.world, width, height, switchAt, zones);
        } else {
            unzonedOf(width, height, zones);
        }
        Array!ubyte before;
        before.resize(pixels * 4);
        memcpy(before.ptr, renderer.capture().ptr, pixels * 4);
        Shimmer shimmer;
        Frame shape = frameOf(game.world, width, height);
        Array!ubyte older;
        older.resize(pixels * 4);
        NodeId olderNode = game.world.cameraPosition.node;
        Motion!double eyeOlder = eyeInNodeOf(game.world);
        foreach (step; 0 .. SHIMMER_FRAMES) {
            NodeId node = game.world.cameraPosition.node;
            Motion!double eyeBefore = eyeInNodeOf(game.world);
            game.step(FrameInput(Angle(SHIMMER_TURN), Angle(0), Flags!Key.init), Time(SHIMMER_SECONDS));
            frame.render(Time(SHIMMER_SECONDS));
            const(ubyte)[] after = renderer.capture()[0 .. pixels * 4];
            Motion!double eyeNow = eyeInNodeOf(game.world);
            if (game.world.cameraPosition.node == node) {
                addShimmer(shimmer, zones, shape, before.slice(), after, eyeBefore.inverse() * eyeNow);
                if (step > 0 && olderNode == node) {
                    addFlicker(shimmer, zones, shape, older.slice(), before.slice(), after, eyeOlder.inverse() * eyeNow, eyeBefore.inverse() * eyeNow);
                }
            } else {
                shimmer.skipped += 1;
            }
            memcpy(older.ptr, before.ptr, pixels * 4);
            olderNode = node;
            eyeOlder = eyeBefore;
            memcpy(before.ptr, after.ptr, pixels * 4);
        }
        older.release();
        fprintf(report, "screenshot: flicker, the second difference along each pixel's track over three frames: voxels %.5f over %u, far field %.5f over %u\n", shimmer.flicker[ZONE_VOXELS] / higherOf(shimmer.tracked[ZONE_VOXELS], 1u), shimmer.tracked[ZONE_VOXELS], shimmer.flicker[ZONE_FAR] / higherOf(shimmer.tracked[ZONE_FAR], 1u), shimmer.tracked[ZONE_FAR]);
        fprintf(report, "screenshot: shimmer turning %.4f rad a frame over %u frames (%u skipped, eye moved at most %.6f): voxels %.5f a pixel a frame explained by neither the turn nor the screen, %.5f unturned, over %u; far field %.5f, %.5f unturned, over %u\n", cast(double) SHIMMER_TURN, SHIMMER_FRAMES, shimmer.skipped, shimmer.moved, shimmer.change[ZONE_VOXELS] / higherOf(shimmer.pixels[ZONE_VOXELS], 1u), shimmer.raw[ZONE_VOXELS] / higherOf(shimmer.pixels[ZONE_VOXELS], 1u), shimmer.pixels[ZONE_VOXELS], shimmer.change[ZONE_FAR] / higherOf(shimmer.pixels[ZONE_FAR], 1u), shimmer.raw[ZONE_FAR] / higherOf(shimmer.pixels[ZONE_FAR], 1u), shimmer.pixels[ZONE_FAR]);
        before.release();
        free(zones.ptr);
    }
    frame.release();
    return exitStatus(written == ExitStatus.ok && settled == ExitStatus.ok && matching);
}

enum int AIMED_WINDOW = 3;
enum double AIMED_RING = 10;
enum uint AIMED_RING_POINTS = 16;

int brightestAt(const(ubyte)[] pixels, uint width, uint height, int column, int row) {
    int made = 0;
    if (column >= 0 && row >= 0 && column < width && row < height) {
        foreach (channel; 0 .. 3) {
            made = higherOf(made, cast(int) pixels[(cast(size_t) row * width + column) * 4 + channel]);
        }
    }
    return made;
}

struct Blocker {
    double at = 0;
    Maybe!Material material;
}

Blocker blockerBefore(ref LocalWorld world, Position aimed) {
    MaybeIndex!uint lampSlot = world.graph.slotOf(aimed.node);
    Point!float lamp = aimed.local * Point!float.origin();
    Point!float eye = world.graph.ownView.nodeToNode(world.graph.slotOf(world.cameraPosition.node).value, lampSlot.value) * eyeOf(world) * Point!float.origin();
    float coshApart = eye.coshDistance(lamp);
    double apart = acosh(coshApart);
    Vec4!float tangent = (lamp.v - eye.v * coshApart) * (1 / sqrtf(coshApart * coshApart - 1));
    double step = cellLengthOf(world.graph.layout) / 4;
    Blocker made;
    double travelled = step;
    while (!made.material.exists && travelled < apart) {
        Point!float at = (eye.v * coshf(cast(float) travelled) + tangent * sinhf(cast(float) travelled)).toPoint();
        Maybe!HeldCell held = heldAt(world, Position(aimed.node, Motion!float.shiftTo(at)));
        if (held.exists && !world.graph.materials().isSeeThrough(held.value.material)) {
            made = Blocker(travelled, Maybe!Material.of(held.value.material));
        }
        travelled += step;
    }
    return made;
}

struct HeldCell {
    ChunkSlot chunk;
    size_t cell;
    Material material;
}

Maybe!HeldCell heldAt(ref LocalWorld world, Position at) {
    Position placed = world.graph.ensureNormalized(at);
    Maybe!CellKey key = cellKeyOf(world.graph, placed.node, placed.local * Point!float.origin());
    Maybe!HeldCell made;
    if (key.exists) {
        ChunkSlot chunk = ChunkSlot(world.graph.slotOf(placed.node).value, key.value.chunk.corner);
        if (world.graph.chunks.at(chunk).state == ChunkState.populated) {
            made = Maybe!HeldCell.of(HeldCell(chunk, key.value.cell, world.graph.chunks.at(chunk).voxels.at(key.value.cell)));
        }
    }
    return made;
}

void reportAhead(FILE* report, ref LocalWorld world) {
    double step = cellLengthOf(world.graph.layout) / 4;
    double travelled = step;
    Maybe!HeldCell before;
    Maybe!HeldCell struck;
    double ungenerated = float.infinity;
    double highest = -float.infinity;
    double crustThere = 0;
    while (!struck.exists && travelled < world.loadRadius()) {
        Position at = Position(world.cameraPosition.node, eyeOf(world) * Motion!float.shift(CAMERA_FORWARD.scaled(cast(float) travelled)));
        Maybe!HeldCell held = heldAt(world, at);
        if (held.exists && !world.graph.materials().isSeeThrough(held.value.material)) {
            struck = held;
            const(char)[] name = world.graph.materials().names.ptr[held.value.material.id];
            Position hit = world.graph.ensureNormalized(at);
            fprintf(report, "screenshot: straight ahead, %.*s at %.2f, %.2f over the plane of the lowest ground, whose crust ends %.2f under it there\n", cast(int) name.length, name.ptr, travelled, cast(double) world.graph.view.ensurePlaneHeight(ROOT, hit), cast(double) world.graph.view.ensureUndersideAt(ROOT, hit));
        } else if (held.exists) {
            before = held;
        } else {
            ungenerated = lowerOf(ungenerated, travelled);
        }
        Position passed = world.graph.ensureNormalized(at);
        double height = world.graph.view.ensurePlaneHeight(ROOT, passed);
        if (height > highest) {
            highest = height;
            crustThere = world.graph.view.ensureUndersideAt(ROOT, passed);
        }
        travelled += step;
    }
    if (!struck.exists) {
        fprintf(report, "screenshot: straight ahead, nothing solid within %.2f; it rises to %.2f over the plane of the lowest ground, whose crust ends %.2f under it there, and first meets a cell not generated at %.2f\n", travelled, highest, crustThere, ungenerated);
    }
    if (struck.exists && before.exists) {
        const(ChunkLight)* light = world.graph.chunks.lightAt(before.value.chunk);
        ushort glow = light.glowAt(before.value.cell);
        fprintf(report, "screenshot: the air before it holds daylight %u of %u, glow %u %u %u, its surroundings %s\n", skyIn(light.airAt(before.value.cell)), cast(uint) OPEN_LEVEL, glowIn(glow, 0), glowIn(glow, 1), glowIn(glow, 2), textFor(light.isLightable(), "known", "not known"));
    }
}

void reportFarLamps(FILE* report, ref Renderer renderer, ref LocalWorld world, const(ubyte)[] pixels, Frame shape, uint width, uint height) {
    const(FarLamps)* far = &renderer.far.lamps;
    Motion!float camera = world.cameraInNearbyFrame() * Motion!float.shift(CAMERA_FORWARD.scaled(-world.view.eyeBack.value));
    Motion!float toEye = camera.inverse() * far.toNearby;
    uint shown = 0;
    uint drawnTwice = 0;
    uint missing = 0;
    uint pastDrawn = 0;
    uint insideUndrawn = 0;
    MaybeIndex!uint brightest;
    double brightestSeen = 0;
    float cell = cast(float) cellLengthOf(world.graph.layout);
    double pixelAngle = 2 * shape.halfTall / height;
    foreach (node; far.nodes.slice()) {
        foreach (lamp; node.lampStart .. node.lampStart + node.lampCount) {
            bool isBlock = blocksOf(world.graph, renderer.meshes, node.id, far.corners.ptr[lamp]) == ChunkBlocks.shown;
            Vec4!float seen = (toEye * far.lamps.ptr[lamp].point).v;
            double apart = asinh(sqrt(seen.c[0] * seen.c[0] + seen.c[1] * seen.c[1] + seen.c[2] * seen.c[2]));
            if (apart >= world.loadRadius() && isBlock) {
                pastDrawn += 1;
            } else if (apart < world.loadRadius() && !isBlock) {
                insideUndrawn += 1;
            }
            if (far.lamps.ptr[lamp].shown != 0) {
                shown += 1;
                if (isBlock) {
                    drawnTwice += 1;
                }
                double column = (seen.c[0] / -seen.c[2] / shape.halfWide + 1) / 2 * width;
                double row = (1 - seen.c[1] / -seen.c[2] / shape.halfTall) / 2 * height;
                if (seen.c[2] < 0 && column > AIMED_RING && row > AIMED_RING && column < width - AIMED_RING && row < height - AIMED_RING && (column - width / 2.0) * (column - width / 2.0) + (row - height / 2.0) * (row - height / 2.0) > AIMED_RING * AIMED_RING) {
                    FarColor color = far.lamps.ptr[lamp].color;
                    double seenHere = lampSeen(apart, higherOf(color.red, higherOf(color.green, color.blue)), CUBE_MEAN_SHADOW * cell * cell, pixelAngle) * clamped((far.reach - apart) / far.window, 0.0, 1.0);
                    if (seenHere > brightestSeen) {
                        Point!float inCameraNode = (world.cachedNodes[world.cameraNearbyIndex().value].transform.inverse() * far.toNearby) * far.lamps.ptr[lamp].point;
                        Position at = world.graph.ensureNormalized(Position(world.cameraPosition.node, Motion!float.shiftTo(inCameraNode)));
                        if (!blockerBefore(world, at).material.exists) {
                            brightestSeen = seenHere;
                            brightest = MaybeIndex!uint.of(lamp);
                        }
                    }
                }
            } else if (!isBlock) {
                missing += 1;
            }
        }
    }
    fprintf(report, "far lamps: %zu held, %u shown as points, %u of them also drawn as blocks, %u hidden with no block drawn; by distance to the load radius %u past it lie in drawn or known chunks, %u inside it in neither\n", far.lamps.length, shown, drawnTwice, missing, pastDrawn, insideUndrawn);
    if (brightest.exists) {
        FarLamp lamp = far.lamps.ptr[brightest.value];
        Vec4!float seen = (toEye * lamp.point).v;
        double apart = asinh(sqrt(seen.c[0] * seen.c[0] + seen.c[1] * seen.c[1] + seen.c[2] * seen.c[2]));
        double column = (seen.c[0] / -seen.c[2] / shape.halfWide + 1) / 2 * width;
        double row = (1 - seen.c[1] / -seen.c[2] / shape.halfTall) / 2 * height;
        int peak = 0;
        foreach (down; -AIMED_WINDOW .. AIMED_WINDOW + 1) {
            foreach (across; -AIMED_WINDOW .. AIMED_WINDOW + 1) {
                peak = higherOf(peak, brightestAt(pixels, width, height, cast(int) column + across, cast(int) row + down));
            }
        }
        double weight = clamped((far.reach - apart) / far.window, 0.0, 1.0);
        fprintf(report, "far lamps: the shown point with no generated cell before it predicted brightest at %.3f, column %.1f row %.1f, peak %d/255 (linear %.5f), predicted %.5f (weight %.3f, reach %.3f)\n", apart, column, row, peak, srgbToLinear(peak / 255.0), brightestSeen, weight, far.reach);
    }
}

void reportAimed(FILE* report, ref Renderer renderer, ref LocalWorld world, Position aimed, uint width, uint height) {
    Blocker blocker = blockerBefore(world, aimed);
    if (blocker.material.exists) {
        const(char)[] blocking = world.graph.materials().names.ptr[blocker.material.value.id];
        fprintf(report, "aimed: the first opaque cell along the line from the eye is %.*s at %.3f\n", cast(int) blocking.length, blocking.ptr, blocker.at);
    }
    Vec4!float seen = seenFromEye(world, aimed);
    double apart = asinh(sqrt(seen.c[0] * seen.c[0] + seen.c[1] * seen.c[1] + seen.c[2] * seen.c[2]));
    Frame shape = frameOf(world, width, height);
    double column = (seen.c[0] / -seen.c[2] / shape.halfWide + 1) / 2 * width;
    double row = (1 - seen.c[1] / -seen.c[2] / shape.halfTall) / 2 * height;
    const(ubyte)[] pixels = renderer.capture();
    int peak = 0;
    foreach (down; -AIMED_WINDOW .. AIMED_WINDOW + 1) {
        foreach (across; -AIMED_WINDOW .. AIMED_WINDOW + 1) {
            peak = higherOf(peak, brightestAt(pixels, width, height, cast(int) column + across, cast(int) row + down));
        }
    }
    double ring = 0;
    foreach (point; 0 .. AIMED_RING_POINTS) {
        double angle = 2 * PI * point / AIMED_RING_POINTS;
        ring += brightestAt(pixels, width, height, cast(int)(column + AIMED_RING * cos(angle)), cast(int)(row + AIMED_RING * sin(angle)));
    }
    ring /= AIMED_RING_POINTS;
    float cell = cast(float) cellLengthOf(world.graph.layout);
    double pixelAngle = 2 * shape.halfTall / height;
    double area = CUBE_MEAN_SHADOW * cell * cell;
    double covered = lowerOf(1.0, area / (sinh(apart) * sinh(apart) * pixelAngle * pixelAngle));
    Maybe!CellKey key = cellKeyOf(world.graph, aimed.node, aimed.local * Point!float.origin());
    MaybeIndex!uint slot = world.graph.slotOf(aimed.node);
    if (!key.exists || !slot.exists) {
        fprintf(report, "aimed: at %.3f, column %.1f row %.1f, peak %d, ring %.1f; its cell is not in a loaded node\n", apart, column, row, peak, ring);
    } else {
        ChunkSlot chunkSlot = ChunkSlot(slot.value, key.value.chunk.corner);
        const(Chunk)* chunk = world.graph.chunks.at(chunkSlot);
        double radiance = 0;
        const(char)[] held = "unpopulated";
        if (chunk.state == ChunkState.populated) {
            Material material = chunk.voxels.at(key.value.cell);
            held = world.graph.materials().names.ptr[material.id];
            FarColor color = renderer.far.lamps.surfaces.colors.ptr[material.id];
            radiance = higherOf(color.red, higherOf(color.green, color.blue));
        }
        const(char)* drawn = "not drawn";
        foreach (index; 0 .. renderer.meshes.renderBlockCount * CORNER_COUNT) {
            const(RenderChunk)* entry = renderer.meshes.chunks.at(index);
            if (entry.marks.has(ChunkMark.drawable) && entry.slot == chunkSlot.slot && index % CORNER_COUNT == chunkSlot.corner) {
                drawn = textFor(entry.marks.has(ChunkMark.coarse), "coarse", "fine");
                if (entry.marks.has(ChunkMark.nodeMissing)) {
                    drawn = "meshed, its node not listed nearby";
                }
            }
        }
        float fineReach = fineReachOf(cell, height, HALF_VERTICAL_FOV.value);
        double predicted = radiance * covered;
        fprintf(report, "aimed: %.*s at %.3f, column %.1f row %.1f; peak %d/255 (linear %.5f), ring %.1f/255; predicted %.5f linear (covered %.3f, radiance %.3f); chunk %s, mesh %s, glowing chunk %s, fine zone %s (reach %.2f), load radius %.2f\n", cast(int) held.length, held.ptr, apart, column, row, peak, srgbToLinear(peak / 255.0), ring, predicted, covered, radiance, textFor(chunk.state == ChunkState.populated, "populated", "not populated"), drawn, textFor(chunk.isGlowing(), "yes", "no"), textFor(renderer.meshes.batch.fine.holds(chunkSlot), "in", "out"), fineReach, world.loadRadius());
    }
    reportFarLamps(report, renderer, world, pixels, shape, width, height);
}

struct SettledFrame {
    Hud hud;
    Renderer* renderer;
    Game* game;
    FILE* report;
    Maybe!UiAction hovered;
    uint width;
    uint height;
    uint frames;
    double settleMs = 0;
    double drawMs = 0;

    static SettledFrame of(ref Renderer renderer, ref Game game, FILE* report, uint width, uint height) {
        SettledFrame frame;
        frame.renderer = &renderer;
        frame.game = &game;
        frame.report = report;
        frame.width = width;
        frame.height = height;
        return frame;
    }

    ExitStatus render(Time elapsed) {
        double start = nowSeconds();
        ExitStatus settled = settleWorld(*game, report);
        double built = nowSeconds();
        hud.buildMarkers(*game);
        Controls shown = Controls.make(game.linkage.extras);
        hud.build(*game, shown, width, height);
        if (hovered.exists) {
            size_t spot = 0;
            while (spot < hud.hotspots.length && !(hud.hotspots.ptr[spot].action.kind == hovered.value.kind && hud.hotspots.ptr[spot].action.index == hovered.value.index)) {
                spot += 1;
            }
            if (spot < hud.hotspots.length) {
                Box over = hud.hotspots.ptr[spot].box;
                hud.pointAt(over.x + over.w / 2, over.y + over.h / 2);
                hud.build(*game, shown, width, height);
            } else {
                fprintf(report, "screenshot: the view hovers over a control that is not on the screen\n");
            }
        }
        double drawn = nowSeconds();
        ExitStatus whole = drawSettled(report, *renderer, *game, hud, elapsed, frames);
        settleMs = (built - start) * MILLISECONDS_PER_SECOND;
        drawMs = (nowSeconds() - drawn) * MILLISECONDS_PER_SECOND;
        return exitStatus(settled == ExitStatus.ok && whole == ExitStatus.ok);
    }

    void release() {
        hud.release();
    }
}

ExitStatus settleWorld(ref Game game, FILE* report) {
    do {
        game.world.update(Pacing.unbudgeted);
        game.world.streamer.settle(game.world.graph);
    } while (!game.world.isWorldgenSettled());
    game.world.settleArrival();
    StructureProblem grown = growthProblem(game.world.graph);
    if (grown.isPresent) {
        fprintf(report, "%s\n", grown.text.ptr);
    }
    return exitStatus(!grown.isPresent);
}

enum uint SETTLE_STALL_RENDERS = 600;

struct SettleMark {
    uint backlog;
    uint meshed;
    size_t lampNodes;
    uint quiet;
    bool farShown;
}

SettleMark settleMarkOf(ref Renderer renderer) {
    return SettleMark(renderer.meshBacklog(), renderer.meshes.meshedChunks, renderer.far.lamps.nodes.length, renderer.far.lamps.quiet, renderer.far.view.isShown());
}

ExitStatus drawSettled(FILE* report, ref Renderer renderer, ref Game game, ref Hud hud, Time elapsed, ref uint frames) {
    renderer.hudVertices = hud.vertices.slice();
    renderer.markers = hud.markers.slice();
    renderer.atlas = &hud.atlas;
    renderer.pace = RenderPace.whole;
    renderer.beginFrame();
    renderer.render(game.world, game.character.walkSpeed, elapsed);
    frames = 1;
    uint stalled = 0;
    SettleMark mark = settleMarkOf(renderer);
    while (stalled < SETTLE_STALL_RENDERS && (renderer.meshBacklog() > 0 || !renderer.far.lamps.isSettled() || !renderer.far.view.isShown())) {
        settleWorld(game, report);
        renderer.beginFrame();
        renderer.render(game.world, game.character.walkSpeed, Time(0));
        frames += 1;
        SettleMark now = settleMarkOf(renderer);
        if (now == mark) {
            stalled += 1;
        } else {
            stalled = 0;
            mark = now;
        }
    }
    game.world.joinAhead();
    if (stalled >= SETTLE_STALL_RENDERS) {
        fprintf(report, "settle: no progress in %u renders, stopped after %u; still waiting on %u meshes queued, far lamps %s (%u of %u cones quiet, %zu nodes, %u cones cut at the view's cap), far view %s\n", SETTLE_STALL_RENDERS, frames, renderer.meshBacklog(), textFor(renderer.far.lamps.isSettled(), "settled", "unsettled"), renderer.far.lamps.quiet, CONE_COUNT, renderer.far.lamps.nodes.length, renderer.far.lamps.cut, textFor(renderer.far.view.isShown(), "shown", "not shown"));
    }
    if (renderer.far.lamps.frame.exists) {
        LampAgreement agreement = agreementWithin(renderer.far.lamps, game.world, renderer.far.lamps.inner);
        printf("far lamps: load radius %.3f, reach %.3f, walked to %.3f, window %.3f, %zu nodes, %zu lamp cells, %u cones cut at the view's cap, after %u frames; inside the load radius %u lie in generated cells, %u of them glowing\n", cast(double) renderer.far.lamps.inner, cast(double) renderer.far.lamps.reach, cast(double) renderer.far.lamps.walkReach(), cast(double) renderer.far.lamps.window, renderer.far.lamps.nodes.length, renderer.far.lamps.lamps.length, renderer.far.lamps.cut, frames, agreement.checked, agreement.glowing);
    }
    return exitStatus(stalled < SETTLE_STALL_RENDERS);
}

ExitStatus renderReplay(Arguments arguments) {
    Maybe!(Array!ubyte) bytes = readFile(arguments.replayPath);
    CaptureHeader header;
    const(char)* problem = "cannot be read";
    if (bytes.exists) {
        problem = headerProblem(bytes.value.slice(), header);
    }
    ExitStatus status = ExitStatus.failed;
    if (problem !is null) {
        fprintf(stderr, "%s: the capture %s %s\n", arguments.program, arguments.replayPath, problem);
    } else {
        makeParentDirectories(arguments.filmPath);
        makeDirectory(arguments.filmPath);
        ExitStatus work(FILE* report, ref Renderer renderer) {
            return replayFrames(arguments, report, renderer, header, bytes.value.slice());
        }
        status = withOffscreen!work(arguments, header.width, header.height);
    }
    if (bytes.exists) {
        bytes.value.release();
    }
    return status;
}

ExitStatus replayFrames(Arguments arguments, FILE* report, ref Renderer renderer, CaptureHeader header, const(ubyte)[] bytes) {
    Game game = Game.make(Worldgen.makeDefault(arguments.worlds.loaded.palette), header.reach, arguments.worlds, &LINKAGE, usableWorkers());
    game.comfort = header.comfort;
    game.world.renderRadius = header.renderRadius;
    game.supply = ChunkSupply.onDemand;
    Replay replay = Replay.of(&game, bytes);
    double elapsed = 0;
    double due = 0;
    uint written = 0;
    uint failures = 0;
    Advance advanced = replay.next();
    while (advanced == Advance.stepped) {
        elapsed += replay.dt.value;
        while (!(due > elapsed)) {
            if (settleWorld(game, report) != ExitStatus.ok) {
                failures += 1;
            }
            replay.hud.buildMarkers(game);
            replay.hud.build(game, replay.controls, replay.width, replay.height);
            uint frames = 0;
            if (drawSettled(report, renderer, game, replay.hud, Time(cast(float) REPLAY_FRAME_SECONDS), frames) != ExitStatus.ok) {
                failures += 1;
            }
            char[PATH_CAPACITY] path;
            snprintf(path.ptr, path.length, "%s/frame%05u.png", arguments.filmPath, written);
            if (!writePng(path.ptr, header.width, header.height, renderer.capture())) {
                fprintf(report, "replay: could not write %s\n", path.ptr);
                failures += 1;
            }
            written += 1;
            due += REPLAY_FRAME_SECONDS;
        }
        advanced = replay.next();
    }
    if (advanced == Advance.failed) {
        fprintf(report, "replay: the capture %s\n", replay.problem.ptr);
        failures += 1;
    }
    fprintf(report, "replay: %u frames in %s\n", written, arguments.filmPath);
    replay.release();
    game.release();
    return exitStatus(failures == 0);
}

double meanLuminanceOf(const(ubyte)[] pixels, uint width, uint height) {
    size_t count = cast(size_t) width * height;
    double sum = 0;
    foreach (pixel; 0 .. count) {
        foreach (channel; 0 .. 3) {
            sum += LUMA[channel] * srgbToLinear(pixels[pixel * 4 + channel] / 255.0);
        }
    }
    return sum / count;
}

ExitStatus placedStatus(ref Game game, Arguments arguments) {
    StructureProblem problem = game.placeStructure();
    if (problem.isPresent) {
        StartupError(null, problem.text.ptr, null).report(arguments.program);
    }
    return exitStatus(!problem.isPresent);
}
