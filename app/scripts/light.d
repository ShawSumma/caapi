module app.scripts.light;

import app.script : Script, degrees, materialNamed;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.tests : landed;
import app.scripts.caves : CAVES_DEEP_STOP, cavesRim;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import common.color : ColorMatrix, Seen;
import common.material : ByteColor, materialCount;
import common.perception : Channel;
import core.stdc.math : fabsf;
import contract.material : Material;
import plugins.game.senses : dial, undial;
import plugins.game.ui : DialTurn;
import walk = app.scripts.walk;

enum uint EYE_CURVE_STEPS = 4000;
enum float EYE_CURVE_BRIGHTEST = 4;
enum float EYE_CURVE_ROUNDING = 1e-6f;

void lightEyeCurve(ref Script world) {
    import client.world : eyeGain;
    import common.perception : DAYLIGHT_LEVEL, LIGHT_FLOOR;
    import core.stdc.math : expf, logf;
    world.defaultWorld();
    float most = world.game.world.view.mostGain;
    float low = logf(LIGHT_FLOOR);
    float span = (logf(EYE_CURVE_BRIGHTEST) - low) / EYE_CURVE_STEPS;
    uint daylitOff = 0;
    uint shadeOff = 0;
    uint dimmer = 0;
    float shownBefore = eyeGain(LIGHT_FLOOR, most) * LIGHT_FLOOR;
    foreach (step; 1 .. EYE_CURVE_STEPS + 1) {
        float light = expf(low + step * span);
        float gain = eyeGain(light, most);
        float shown = gain * light;
        if (light >= DAYLIGHT_LEVEL && gain != 1) {
            daylitOff += 1;
        }
        if (light < DAYLIGHT_LEVEL && gain != DAYLIGHT_LEVEL / light) {
            shadeOff += 1;
        }
        if (shown < shownBefore * (1 - EYE_CURVE_ROUNDING)) {
            dimmer += 1;
        }
        shownBefore = shown;
    }
    float atFloor = eyeGain(LIGHT_FLOOR, most);
    float atDaylight = eyeGain(DAYLIGHT_LEVEL, most);
    world.claim(Topic.world, "The eye's gain is exactly one at and above the daylight level and the daylight level over the light below it, down to the light floor, the darkest the world gets, where it is the eye's most gain: below the daylight level a surface shows as it would in the deepest daylight shade, and a surface never shows brighter in less light.", daylitOff == 0 && shadeOff == 0 && dimmer == 0 && fabsf(atFloor - most) <= EYE_CURVE_ROUNDING * most && atDaylight == 1, Measure.of("lights sampled from the floor up", EYE_CURVE_STEPS), Measure.of("light floor", LIGHT_FLOOR), Measure.of("daylight level", DAYLIGHT_LEVEL), Measure.of("most gain", most), Measure.of("gain at the light floor", atFloor), Measure.of("gain at the daylight level", atDaylight), Measure.of("a floor-lit surface's light times the gain", atFloor * LIGHT_FLOOR), Measure.of("lights at or over the daylight level with a gain other than one", daylitOff), Measure.of("lights under the daylight level with a gain other than the daylight level over the light", shadeOff), Measure.of("steps where more light showed a surface dimmer", dimmer));
}

enum uint EYE_COLOR_STEPS = 400;
enum float EYE_COLOR_BRIGHTEST = 1;
enum float EYE_COLOR_DARKEST = 0.1f;
enum float FLOOR_CHROMA_LEAST = 0.7f;
enum float FLOOR_CHROMA_MOST = 0.85f;
enum float EYE_COLOR_AGREES = 1e-5f;
enum uint DARK_COLOR_TURNS = 5;
immutable Seen[3] PRIMARIES = [[1, 0, 0], [0, 1, 0], [0, 0, 1]];
immutable float[3] EYE_COLOR_GREYS = [0.05f, 0.4f, 1];

Seen seenInLight(ref Script world, float light, Seen linear) {
    import client.world : seenEye;
    import common.color : Eye;
    world.game.world.adaptedLight = Maybe!float.of(light);
    Eye eye = seenEye(world.game.world);
    return ColorMatrix.of(eye, world.game.world.view.spectrum).seen(linear);
}

float chromaOf(Seen seen) {
    return higherOf(seen[0], higherOf(seen[1], seen[2])) - lowerOf(seen[0], lowerOf(seen[1], seen[2]));
}

float chromaKeptAt(ref Script world, float light, Seen linear) {
    import common.perception : DAYLIGHT_LEVEL;
    return chromaOf(seenInLight(world, light, linear)) / chromaOf(seenInLight(world, DAYLIGHT_LEVEL, linear));
}

bool isSameSeen(Seen a, Seen b) {
    return a[0] == b[0] && a[1] == b[1] && a[2] == b[2];
}

bool isGreyKept(Seen seen, float grey) {
    return fabsf(seen[0] - grey) <= EYE_COLOR_AGREES && fabsf(seen[1] - grey) <= EYE_COLOR_AGREES && fabsf(seen[2] - grey) <= EYE_COLOR_AGREES;
}

void lightEyeColor(ref Script world) {
    import common.color : srgbToLinear;
    import common.perception : DAYLIGHT_LEVEL, LIGHT_FLOOR, contractionAt, dialOf;
    import core.stdc.math : expf, logf;
    world.defaultWorld();
    Maybe!float adapted = world.game.world.adaptedLight;
    float colorless = world.game.world.view.colorlessLight;
    ColorMatrix plain = ColorMatrix.of(world.game.world.view.eye, world.game.world.view.spectrum);
    uint daylightOff = 0;
    uint unequal = 0;
    const(ByteColor)[] colors = world.game.loaded.materials.colors.slice();
    uint materials = world.game.loaded.materials.materialCount();
    foreach (index; 1 .. materials) {
        Seen linear = [srgbToLinear(colors[index].red / 255.0f), srgbToLinear(colors[index].green / 255.0f), srgbToLinear(colors[index].blue / 255.0f)];
        Seen daylit = plain.seen(linear);
        if (!isSameSeen(seenInLight(world, DAYLIGHT_LEVEL, linear), daylit) || !isSameSeen(seenInLight(world, EYE_COLOR_BRIGHTEST, linear), daylit)) {
            daylightOff += 1;
        }
        Seen dark = seenInLight(world, colorless, linear);
        Seen darker = seenInLight(world, colorless * EYE_COLOR_DARKEST, linear);
        if (chromaOf(dark) > EYE_COLOR_AGREES || chromaOf(darker) > EYE_COLOR_AGREES) {
            unequal += 1;
        }
    }
    float[3] floorKept;
    foreach (index, primary; PRIMARIES) {
        floorKept[index] = chromaKeptAt(world, LIGHT_FLOOR, primary);
    }
    float low = logf(colorless * EYE_COLOR_DARKEST);
    float span = (logf(EYE_COLOR_BRIGHTEST) - low) / EYE_COLOR_STEPS;
    uint greyOff = 0;
    uint richer = 0;
    float[3] keptBefore = 1;
    foreach (step; 0 .. EYE_COLOR_STEPS + 1) {
        float light = expf(logf(EYE_COLOR_BRIGHTEST) - step * span);
        foreach (grey; EYE_COLOR_GREYS) {
            if (!isGreyKept(seenInLight(world, light, [grey, grey, grey]), grey)) {
                greyOff += 1;
            }
        }
        foreach (index, primary; PRIMARIES) {
            float kept = chromaKeptAt(world, light, primary);
            if (kept > keptBefore[index]) {
                richer += 1;
            }
            keptBefore[index] = kept;
        }
    }
    Seen redDark = seenInLight(world, colorless, PRIMARIES[0]);
    Seen greenDark = seenInLight(world, colorless, PRIMARIES[1]);
    Seen blueDark = seenInLight(world, colorless, PRIMARIES[2]);
    foreach (_; 0 .. DARK_COLOR_TURNS) {
        world.game.dial(Channel.darkColor, DialTurn.up);
    }
    float dosedKept = chromaKeptAt(world, LIGHT_FLOOR, PRIMARIES[0]);
    float dosedLevel = world.game.perception.dialOf(Channel.darkColor);
    world.game.undial(Channel.darkColor);
    world.game.world.adaptedLight = adapted;
    bool inBand = true;
    foreach (kept; floorKept) {
        inBand = inBand && kept >= FLOOR_CHROMA_LEAST && kept <= FLOOR_CHROMA_MOST;
    }
    world.claim(Topic.perception, "In the dark the eye's three directions in five-dimensional color space draw toward one direction weighted to green and blue, so color comes out of the projection muted: in daylight every material is seen as before, at the light floor a saturated red, green or blue keeps most of its color, as on a deep overcast day, and only far below anything the world reaches are the three channels equal; a grey is seen as the same grey in any light, no color gains in less light, and red falls darker than blue.", daylightOff == 0 && inBand && unequal == 0 && greyOff == 0 && richer == 0 && blueDark[0] > redDark[0] && dosedKept > floorKept[0], Measure.of("materials compared", materials - 1), Measure.of("seen otherwise in daylight", daylightOff), Measure.of("light floor", LIGHT_FLOOR), Measure.of("directions drawn together there", contractionAt(LIGHT_FLOOR, colorless)), Measure.of("color kept there by red", floorKept[0]), Measure.of("by green", floorKept[1]), Measure.of("by blue", floorKept[2]), Measure.of("light where they meet", colorless), Measure.of("materials unequal there", unequal), Measure.of("red seen there", redDark[0]), Measure.of("green", greenDark[0]), Measure.of("blue", blueDark[0]), Measure.of("greys seen otherwise", greyOff), Measure.of("lights where a primary gained color", richer), Measure.of("color in the dark dialed to", dosedLevel), Measure.of("red kept at the floor then", dosedKept));
}

void lightCavesRim(ref Script world) {
    world.defaultWorld();
    walk.spawn(world);
    float open = world.game.world.loadRadius();
    landed!(cavesRim)(world);
    if (!world.isFailed) {
        float rim = world.game.world.loadRadius();
        world.enterRoute(CAVES_DEEP_STOP);
        float cave = world.game.world.loadRadius();
        world.claim(Topic.world, "Under the open sky at the rim of the caves world's sinkhole the world is loaded as far around the body as on the open ground at Worlds' start; down the route in the caves under it, it is loaded within the caves' own, smaller load radius.", rim == open && cave < open, Measure.of("load radius on the ground at Worlds' start", open), Measure.of("at the sinkhole's rim", rim), Measure.of("in the caves, at the route's stop", cast(uint) CAVES_DEEP_STOP), Measure.of("load radius there", cave));
    }
}

enum float WATER_BODY_MOST = 0.8f;
enum float WATER_BODY_LEAST = 1.0f / 3;

void lightWaterClear(ref Script world) {
    import core.stdc.math : logf, powf;
    import client.hosting : cellLengthOf;
    world.plane(degrees(0));
    Material water = world.game.materialNamed("base:water");
    const(float[3])[] blockTransmits = world.game.loaded.materials.blockTransmits.slice();
    const(float)[] refractions = world.game.loaded.materials.refractions.slice();
    float cell = cast(float) cellLengthOf(world.game.world.graph.layout);
    float body = world.game.character.height.value / cell;
    float[3] halves;
    float[3] keptOverBody;
    foreach (part; 0 .. 3) {
        float kept = blockTransmits[water.id][part];
        halves[part] = logf(0.5f) / logf(kept);
        keptOverBody[part] = powf(kept, body);
    }
    float refraction = refractions[water.id];
    float reflected = (refraction - 1) * (refraction - 1) / ((refraction + 1) * (refraction + 1));
    world.claim(Topic.world, "Water is murky and blue-green: across as much water as a body is tall every colour loses more than a fifth of its light and keeps more than a third, and half the red light is gone over a shorter path than half the green, and the green before the blue.", keptOverBody[0] > WATER_BODY_LEAST && keptOverBody[2] < WATER_BODY_MOST && keptOverBody[0] < WATER_BODY_MOST && keptOverBody[1] < WATER_BODY_MOST && keptOverBody[1] > WATER_BODY_LEAST && keptOverBody[2] > WATER_BODY_LEAST && halves[0] < halves[1] && halves[1] < halves[2], Measure.of("block length, units", cell), Measure.of("body height, blocks", body), Measure.of("blocks to half the red light", halves[0]), Measure.of("green", halves[1]), Measure.of("blue", halves[2]), Measure.of("red kept across a body's height", keptOverBody[0]), Measure.of("green", keptOverBody[1]), Measure.of("blue", keptOverBody[2]), Measure.of("share reflected looking straight at its surface", reflected));
}
