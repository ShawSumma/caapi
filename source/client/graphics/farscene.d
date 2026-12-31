module client.graphics.farscene;

import core.stdc.math : tanf;
import base.clock : Deadline, nowMilliseconds;
import base.maybe : Maybe;
import base.units : Speed;
import client.farfield : ShellColors;
import client.farlamps : FarLamps;
import client.farlands : FarLands, LandPlanes, settleAir;
import client.farview : FAR_MILLISECONDS, FarStage, FarView, GroundLands, PlacedLands;
import client.graphics.materialtable : MaterialTable, TableState;
import client.graphics.scenetable : SceneTable;
import client.graphics.uniforms : CommonUniforms, HALF_VERTICAL_FOV, commonUniforms;
import client.graphics.voxels.drawlist : PLANES_MILLISECONDS;
import client.stars : settleStars;
import client.texels : Subpixels;
import client.world : LocalWorld;
import common.material : Materials;

enum RenderPace : ubyte {
    paced,
    whole,
}

enum LandMap : ubyte {
    kept,
    changed,
}

enum StandIns : ubyte {
    hidden,
    shown,
}

enum StandIns STAND_INS = StandIns.hidden;

enum FarPart : ubyte {
    lamps,
    planes,
    view,
    lands,
}

Deadline pacedDeadline(RenderPace pace, double milliseconds) {
    final switch (pace) {
        case RenderPace.paced:
            return Deadline.at(nowMilliseconds() + milliseconds);
        case RenderPace.whole:
            return Deadline.init;
    }
}

float halfTangentOf(ref const LocalWorld world) {
    return tanf(HALF_VERTICAL_FOV.value) * world.view.fieldTangentScale.value;
}

struct FarScene {
    PlacedLands placed;
    GroundLands ground;
    FarView view;
    FarLands lands;
    FarLamps lamps;
    ShellColors shellColors;
    Subpixels subpixels;
    MaterialTable table;
    SceneTable scene;
    TableState tableState;
    Maybe!uint epoch;
    double[FarPart.max + 1] partMs = 0;

    void setup(ref const Materials materials) {
        lamps = FarLamps.make(materials);
    }

    void follow(ref LocalWorld world, uint pixelsTall) {
        if (epoch != Maybe!uint.of(world.epoch)) {
            world.evictor.releaseHeld();
            view.release();
            view = FarView.init;
            final switch (STAND_INS) {
                case StandIns.hidden:
                    view.stage = FarStage.shown;
                    break;
                case StandIns.shown:
                    view.begin(world, pixelsTall, HALF_VERTICAL_FOV.value, lamps.surfaces);
                    break;
            }
            placed.release();
            placed = PlacedLands.init;
            ground.release();
            ground = GroundLands.init;
            lands.forget();
            epoch = Maybe!uint.of(world.epoch);
        }
    }

    double timePart(FarPart part, double since) {
        double now = nowMilliseconds();
        partMs[part] = now - since;
        return now;
    }

    LandMap prepare(Meshes)(ref LocalWorld world, ref Meshes meshes, uint width, uint height, float scale, Speed walkSpeed, RenderPace pace, ref CommonUniforms uniforms) {
        double since = nowMilliseconds();
        follow(world, height);
        if (STAND_INS == StandIns.shown) {
            lamps.advance(world, halfTangentOf(world), height, walkSpeed);
        }
        timePart(FarPart.lamps, since);
        if (world.graph.structures.blueprint.shell.exists) {
            shellColors.settle(world.graph.structures.blueprint.shell, world.epoch, lamps.surfaces);
        }
        uniforms = commonUniforms(world, width, height, scale, meshes.detailFill.stage, shellColors, subpixels);
        since = nowMilliseconds();
        LandPlanes planes = meshes.settlePlanes(world, pacedDeadline(pace, PLANES_MILLISECONDS));
        since = timePart(FarPart.planes, since);
        scene.lay(world, planes, uniforms);
        tableState = table.refresh(world, scene.lenses.slice());
        uniforms.makesFrom = table.makesFrom;
        uniforms.dyesFrom = table.dyesFrom;
        uint placedBefore = placed.version_;
        final switch (STAND_INS) {
            case StandIns.hidden:
                uniforms.lands = lands.laid(planes);
                break;
            case StandIns.shown:
                view.advance(world, pacedDeadline(pace, FAR_MILLISECONDS), planes, placed);
                ground.advance(world, pacedDeadline(pace, FAR_MILLISECONDS), planes, lamps.surfaces, placed);
                since = timePart(FarPart.view, since);
                uniforms.lands = lands.uniformsOf(world, planes, lamps.surfaces);
                placed.place(uniforms.lands, world, planes);
                break;
        }
        settleAir(world, planes, uniforms.lands);
        settleStars(world, uniforms.lands);
        timePart(FarPart.lands, since);
        if (placed.version_ != placedBefore) {
            return LandMap.changed;
        } else {
            return LandMap.kept;
        }
    }

    void settleLamps(Meshes)(ref LocalWorld world, ref const Meshes meshes, size_t unloadedCount) {
        if (unloadedCount > 0 || world.listVersion != lamps.shownVersion) {
            lamps.showUndrawn(world.listVersion, world.graph, meshes);
        }
        lamps.settleShown(world.graph, meshes);
    }

    void hideDrawn(Meshes)(ref LocalWorld world, ref const Meshes meshes) {
        foreach (worker; meshes.batch.workers.slice()) {
            foreach (record; worker.records.slice()) {
                if (record.block.exists) {
                    lamps.hideIfDrawn(world.graph.idAt(record.slot.slot), record.slot.corner, world.graph, meshes);
                }
            }
        }
    }

    void release() {
        table.release();
        scene.release();
        placed.release();
        ground.release();
        lamps.release();
        view.release();
        lands.release();
    }
}
