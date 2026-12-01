module client.drawing;

import base.vector3 : Vec3;
import geometry.lorentz : Mat4;

enum uint MOST_VERTICES = 1 << 18;

struct ScreenPoint {
    float x;
    float y;
}

struct HudVertex {
    ScreenPoint at;
    uint color;
    uint texel;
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
