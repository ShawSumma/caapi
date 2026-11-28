module client.stencil;

import base.array : Array;
import base.maybe : Maybe;
import base.numbers : lowerOf;
import client.font : Font, GlyphBounds, Outline, PLEX_MONO, PixelFrame, Raster, Segment, Transform, addGlyph, advanceOf, boundsOf, flatten, glyphOf;

enum uint STENCIL_SIDE = 256;
enum uint STENCIL_MARGIN = 24;
enum uint STENCIL_ROOM = STENCIL_SIDE - 2 * STENCIL_MARGIN;
enum char CAPITAL = 'H';
enum char WIDEST = 'M';

struct Stencil {
    Array!ubyte coverage;
    Array!Segment segments;
    Outline outline;
    Raster raster;

    const(ubyte)[] paint(const(char)[] lettering) {
        coverage.resize(cast(size_t) STENCIL_SIDE * STENCIL_SIDE);
        coverage.slice()[] = 0;
        Font font = Font.make(PLEX_MONO);
        Maybe!GlyphBounds capital = font.boundsOf(font.glyphOf(CAPITAL));
        float advance = font.advanceOf(font.glyphOf(WIDEST));
        float scale = lowerOf(STENCIL_ROOM / (advance * lettering.length), cast(float) STENCIL_ROOM / capital.value.yMax);
        float left = (STENCIL_SIDE - advance * lettering.length * scale) / 2;
        float baseline = (STENCIL_SIDE + capital.value.yMax * scale) / 2;
        outline.clear();
        foreach (index, letter; lettering) {
            Transform along;
            along.dx = advance * index;
            font.addGlyph(font.glyphOf(letter), along, outline);
        }
        segments.clear();
        flatten(outline, PixelFrame(scale, -left, -baseline), segments);
        raster.begin(STENCIL_SIDE, STENCIL_SIDE);
        raster.fill(segments.slice());
        raster.writeCoverage(STENCIL_SIDE, coverage.slice(), STENCIL_SIDE, 0);
        return coverage.slice();
    }

    void release() {
        coverage.release();
        segments.release();
        outline.release();
        raster.release();
    }
}
