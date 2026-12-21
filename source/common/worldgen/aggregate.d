module common.worldgen.aggregate;

import core.stdc.math : cosh, sqrt;
import base.maybe : Maybe;
import common.worldgen.shell : RegionOdds, WorldShell;
import contract.material : Material;
import geometry.lorentz : Vec4;

enum uint MOST_MIXED = 32;

struct MaterialMix {
    Material[MOST_MIXED] materials;
    double[MOST_MIXED] shares;
    uint count;
    double coverage = 0;

    void add(Material material, double share) {
        if (share > 0) {
            uint index = 0;
            while (index < count && materials[index] != material) {
                index += 1;
            }
            if (index == count) {
                assert(count < MOST_MIXED);
                materials[index] = material;
                shares[index] = 0;
                count += 1;
            }
            shares[index] += share;
        }
    }

    double shareOf(Material material) const {
        uint index = 0;
        while (index < count && materials[index] != material) {
            index += 1;
        }
        if (index < count) {
            return shares[index];
        } else {
            return 0;
        }
    }
}

Maybe!(Vec4!double) shellHit(ref const WorldShell shell, Vec4!double eye, Vec4!double toward) {
    double cosine = eye.c[3];
    double sine = toward.c[3];
    double wanted = cosh(shell.radius);
    double rising = cosine + sine;
    double discriminant = wanted * wanted - (cosine + sine) * (cosine - sine);
    if (!(rising > 0) || discriminant < 0) {
        return Maybe!(Vec4!double).init;
    } else {
        double grown = (wanted + sqrt(discriminant)) / rising;
        if (!(grown > 1)) {
            return Maybe!(Vec4!double).init;
        } else {
            double coshAlong = (grown + 1 / grown) / 2;
            double sinhAlong = (grown - 1 / grown) / 2;
            Vec4!double hit;
            foreach (axis; 0 .. 4) {
                hit.c[axis] = coshAlong * eye.c[axis] + sinhAlong * toward.c[axis];
            }
            return Maybe!(Vec4!double).of(hit);
        }
    }
}

void addRegion(ref MaterialMix mix, ref const WorldShell shell, uint region, double weight) {
    double share = shell.regions.ptr[region].share;
    mix.add(shell.regions.ptr[region].first, weight * share);
    mix.add(shell.regions.ptr[region].second, weight * (1 - share));
}

MaterialMix shellMix(ref const WorldShell shell, Vec4!double eye, const(Vec4!double)[] towards, double footprint) {
    MaterialMix mix;
    double each = 1.0 / towards.length;
    foreach (toward; towards) {
        Maybe!(Vec4!double) hit = shellHit(shell, eye, toward);
        if (hit.exists) {
            const(Vec4!double) at = hit.value;
            double length = sqrt(at.c[0] * at.c[0] + at.c[1] * at.c[1] + at.c[2] * at.c[2]);
            RegionOdds odds = shell.oddsAt(at.c[0] / length, at.c[1] / length, at.c[2] / length, footprint);
            mix.addRegion(shell, odds.first, each * odds.share);
            mix.addRegion(shell, odds.second, each * (1 - odds.share));
            mix.coverage += each;
        }
    }
    return mix;
}
