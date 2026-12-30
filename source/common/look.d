module common.look;

import core.stdc.math : log1pf, powf;
import common.color : srgbToLinear;
import common.material : ByteColor;
import common.worldgen.tags : KindTag;

enum float SKY_HEIGHT = 2.5f;
enum float GREEN_REACH = -0.2f;
enum float GLOWS_FROM = -2;
enum float GLOWS_TO = 8;
enum float VAPOR_SHARE = 0.15f;

struct Air {
    float[3] glow = 0;
    float low = 0;
    float high = 0;
    float[3] depths = 0;
    float pressure = 1;
    float vaporShare = 1;
    float redOverBlue = 1;

    float[3] reachesOver(float scale) const {
        return [scale * powf(redOverBlue, 0.5f), scale * powf(redOverBlue, GREEN_REACH), scale * powf(redOverBlue, -0.5f)];
    }

    bool isGlowing() const {
        return high > low && (glow[0] > 0 || glow[1] > 0 || glow[2] > 0);
    }

    float scaleUnder(float gravity) const {
        return SKY_HEIGHT * pressure / gravity;
    }
}

enum Lighting : ubyte {
    unnamed,
    given,
}

struct Look {
    Air air;
    Lighting lighting;
    KindTag layer;

    bool isGiven() const {
        return lighting == Lighting.given;
    }

    static Look dark() {
        return Look(Air.init, Lighting.given);
    }

    Look over(KindTag named) const {
        return Look(air, lighting, named);
    }
}

struct Sky {
    ByteColor glow;
    float strength = 1;
    float glowsFrom = GLOWS_FROM;
    float glowsTo = GLOWS_TO;
    float pressure = 1;
    ByteColor takes;
    float vaporShare = VAPOR_SHARE;
    float redOverBlue = 1;

    Look look() const {
        Look made = Look.dark();
        float[3] lit = glow.shares();
        float[3] taken = takes.shares();
        foreach (part; 0 .. lit.length) {
            made.air.glow[part] = strength * srgbToLinear(lit[part]);
            made.air.depths[part] = -log1pf(-taken[part]);
        }
        made.air.low = glowsFrom;
        made.air.high = glowsTo;
        made.air.pressure = pressure;
        made.air.vaporShare = vaporShare;
        made.air.redOverBlue = redOverBlue;
        return made;
    }
}
