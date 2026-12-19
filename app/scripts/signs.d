module app.scripts.signs;

import app.script : Script;
import app.scripts.claims : Measure, Topic, claim;
import client.stencil : STENCIL_MARGIN, STENCIL_SIDE, Stencil;
import common.material : has, lettered, letterings, materialCount;
import plugins.api.api : Material;

enum uint LEAST_INKED_TEXELS = 500;
enum uint INK_THRESHOLD = 128;

uint inkedTexels(const(ubyte)[] coverage) {
    uint inked = 0;
    foreach (share; coverage) {
        if (share >= INK_THRESHOLD) {
            inked += 1;
        }
    }
    return inked;
}

bool isInkInside(const(ubyte)[] coverage) {
    size_t index = 0;
    while (index < coverage.length && (coverage[index] == 0 || isWithinMargin(cast(uint)(index % STENCIL_SIDE), cast(uint)(index / STENCIL_SIDE)))) {
        index += 1;
    }
    return index == coverage.length;
}

bool isWithinMargin(uint u, uint v) {
    return u >= STENCIL_MARGIN / 2 && u < STENCIL_SIDE - STENCIL_MARGIN / 2 && v >= STENCIL_MARGIN / 2 && v < STENCIL_SIDE - STENCIL_MARGIN / 2;
}

void signsLettering(ref Script world) {
    world.structure("ship");
    Stencil first;
    Stencil second;
    uint signs = 0;
    uint legible = 0;
    uint alike = 0;
    foreach (index; 1 .. materialCount()) {
        if (lettered.has(Material(cast(ubyte) index))) {
            signs += 1;
            const(ubyte)[] drawn = first.paint(letterings.ptr[index]);
            if (inkedTexels(drawn) >= LEAST_INKED_TEXELS && isInkInside(drawn)) {
                legible += 1;
            }
            foreach (other; 1 .. index) {
                if (lettered.has(Material(cast(ubyte) other)) && letterings.ptr[other] != letterings.ptr[index] && second.paint(letterings.ptr[other]) == first.paint(letterings.ptr[index])) {
                    alike += 1;
                }
            }
        }
    }
    first.release();
    second.release();
    world.claim(Topic.blocks, "A lettered block's face carries its letters: each one's ink fits inside the face, and different letters draw differently.", signs > 0 && legible == signs && alike == 0, Measure.of("lettered blocks", signs), Measure.of("with ink inside the face", legible), Measure.of("pairs drawn alike", alike));
}
