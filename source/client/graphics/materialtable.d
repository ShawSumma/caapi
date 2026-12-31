module client.graphics.materialtable;

import core.stdc.math : logf;
import base.array : Array;
import base.flags : Flags;
import client.hosting : cellLengthOf;
import client.world : LocalWorld;
import common.color : Beyond, COLOR_CHANNELS, Seen, Spectrum, beyondPart, lightAround, seenPart;
import common.material : Material, MaterialSet, Materials, has, linearOf, materialAt, materialCount, without;
import common.perception : Lens;

enum uint TEXEL_WORDS = 4;

alias Texel = uint[TEXEL_WORDS];

enum Shown : ubyte {
    glowing,
    framed,
    hazy,
    clear,
    faceted,
    unseen,
    lensOnly,
}

static assert(Flags!Shown.sizeof == uint.sizeof);

struct MaterialRow {
    Flags!Shown shown;
    uint noise;
    Beyond beyond = 0;
    float[TEXEL_WORDS] absorption = 0;
    float[TEXEL_WORDS] color = 0;
}

struct TintRow {
    Seen seen = 1;
    Beyond beyond = 1;
    float[2 * TEXEL_WORDS - COLOR_CHANNELS] unused = 0;
}

enum uint TEXELS_PER_TINT = TintRow.sizeof / Texel.sizeof;
static assert(TintRow.sizeof % Texel.sizeof == 0);

enum uint TEXELS_PER_MATERIAL = MaterialRow.sizeof / Texel.sizeof;
static assert(MaterialRow.sizeof % Texel.sizeof == 0);

enum TableState : ubyte {
    kept,
    changed,
}

struct MaterialTable {
    Array!Texel texels;
    Array!(Flags!Shown) plain;
    float laidFor = 0;
    uint makesFrom;
    uint dyesFrom;

    void lay(ref const Materials materials, float cell) {
        laidFor = cell;
        texels.clear();
        plain.clear();
        texels.resize(materials.materialCount() * TEXELS_PER_MATERIAL);
        MaterialSet windowed = materials.seeThrough.without(materials.leafy);
        foreach (index; 0 .. materials.materialCount()) {
            Material material = materialAt(index);
            Flags!Shown shown;
            shown.put(Shown.glowing, materials.glowing.has(material));
            shown.put(Shown.framed, windowed.has(material));
            shown.put(Shown.hazy, materials.hazy.has(material));
            shown.put(Shown.clear, materials.clear.has(material));
            shown.put(Shown.faceted, materials.faceted.has(material));
            plain.append(shown);
            MaterialRow* row = rowOf(material);
            row.shown = shown;
            row.noise = materials.noises.ptr[index];
            row.beyond = materials.beyonds.ptr[index];
            if (materials.clear.has(material)) {
                layLiquid(*row, materials, material, cell);
            }
        }
        makesFrom = layPlain();
        foreach (ref make; materials.makes.slice()) {
            layTint(make.light);
        }
        dyesFrom = layPlain();
        foreach (place; materials.dyePlaces.slice()) {
            layTint(lightAround(place));
        }
    }

    MaterialRow* rowOf(Material material) {
        return cast(MaterialRow*) &texels.ptr[material.id * TEXELS_PER_MATERIAL];
    }

    void layLiquid(ref MaterialRow row, ref const Materials materials, Material material, float cell) {
        float refraction = materials.refractions.ptr[material.id];
        foreach (part; 0 .. 3) {
            row.absorption[part] = -logf(materials.blockTransmits.ptr[material.id][part]) / cell;
        }
        row.absorption[3] = (refraction - 1) * (refraction - 1) / ((refraction + 1) * (refraction + 1));
        row.color[0 .. 3] = linearOf(materials.colors.ptr[material.id])[];
        row.color[3] = refraction;
    }

    uint layPlain() {
        uint from = cast(uint) texels.length;
        Spectrum whole = 1;
        layTint(whole);
        return from;
    }

    void layTint(Spectrum light) {
        TintRow row = TintRow(seenPart(light), beyondPart(light));
        texels.appendAll((cast(Texel*) &row)[0 .. TEXELS_PER_TINT]);
    }

    TableState refresh(ref const LocalWorld world, const(Material)[] lenses) {
        const(Materials)* materials = &world.graph.materials();
        TableState state = TableState.kept;
        float cell = cast(float) cellLengthOf(world.graph.layout);
        if (cell != laidFor) {
            lay(*materials, cell);
            state = TableState.changed;
        }
        foreach (index, usual; plain.slice()) {
            Material material = materialAt(index);
            Flags!Shown shown = usual;
            if (materials.hidden.has(material) && !world.view.visible.has(material)) {
                if (isRevealedByAny(world, lenses, material)) {
                    shown.set(Shown.lensOnly);
                } else {
                    shown.set(Shown.unseen);
                }
            }
            MaterialRow* row = rowOf(material);
            if (row.shown != shown) {
                row.shown = shown;
                state = TableState.changed;
            }
        }
        return state;
    }

    void release() {
        texels.release();
        plain.release();
    }
}

bool isRevealedByAny(ref const LocalWorld world, const(Material)[] lenses, Material material) {
    const(Lens)* cuts = world.graph.loaded.lenses.lenses.ptr;
    size_t index = 0;
    while (index < lenses.length && !cuts[lenses[index].id].reveals.has(material)) {
        index += 1;
    }
    return index < lenses.length;
}
