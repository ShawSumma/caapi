module client.drawing;

import core.stdc.math : sqrt;
import base.numbers : higherOf, lowerOf;
import base.vector3 : Vec3;
import geometry.lorentz : Mat4;

enum uint MOST_VERTICES = 1 << 18;
enum double MOST_SCENE_PIXELS = 3840.0 * 2160.0;

float sceneScaleFor(float setting, uint width, uint height) {
    float most = cast(float) sqrt(MOST_SCENE_PIXELS / (cast(double) width * height));
    return higherOf(1.0f, lowerOf(setting, most));
}

struct ScreenPoint {
    float x;
    float y;
}

struct HudVertex {
    ScreenPoint at;
    uint color;
    uint texel;
}

enum Crosshair : uint {
    hidden,
    shown,
}

enum MarkerLook : uint {
    flat,
    block,
    edges,
    sought,
    lensed,
}

enum uint CUBE_VERTICES = 36;
enum uint[2] OPEN_CORNERS = [uint.max, uint.max];
enum uint OCCLUSION_BITS = 2;
enum uint OCCLUSION_LEVELS = (1 << OCCLUSION_BITS) - 1;

struct Marker {
    Mat4!float frame;
    Vec3!float low;
    MarkerLook look;
    Vec3!float high;
    uint color;
    uint[2] occlusion;
    uint material;

    static Marker cube(Mat4!float frame, float half, uint color, MarkerLook look) {
        return Marker(frame, Vec3!float(-half, -half, -half), look, Vec3!float(half, half, half), color, OPEN_CORNERS);
    }
}

static assert(Marker.sizeof == 108);
