module client.drawing;

import geometry.lorentz : Motion;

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

enum MarkerShape : ubyte {
    cube,
    figure,
}

enum uint CUBE_VERTICES = 36;
enum uint FIGURE_PARTS = 7;
enum uint FIGURE_SIDES = 10;
enum uint FIGURE_BANDS = 7;
enum uint FIGURE_VERTICES = FIGURE_PARTS * FIGURE_SIDES * FIGURE_BANDS * 6;

uint firstVertexOf(MarkerShape shape) {
    final switch (shape) {
        case MarkerShape.cube:
            return 0;
        case MarkerShape.figure:
            return CUBE_VERTICES;
    }
}

uint vertexCountOf(MarkerShape shape) {
    final switch (shape) {
        case MarkerShape.cube:
            return CUBE_VERTICES;
        case MarkerShape.figure:
            return FIGURE_VERTICES;
    }
}

struct Marker {
    Motion!float frame;
    float half;
    uint color;
    MarkerShape shape;
}
