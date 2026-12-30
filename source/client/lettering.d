module client.lettering;

import core.stdc.math : floorf;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import client.font : FULL_COVERAGE, Font, GlyphBounds, Outline, PLEX_MONO, PixelBox, PixelFrame, Raster, Segment, Transform, addGlyph, advanceOf, boundsOf, flatten, glyphOf, pixelBoxOf;
import client.texels : PLATE_TALL, PLATE_TOP, RGB_CHANNELS, TEXEL_BYTES, TEXTURE_SIZE;
import common.material : ByteColor, Material, Materials, has;

enum uint LETTERING_MARGIN = 16;
enum uint LETTERING_ROOM = TEXTURE_SIZE - 2 * LETTERING_MARGIN;
enum uint LEAST_LETTER_PIXELS = 12;

struct LetterRoom {
    uint top = LETTERING_MARGIN;
    uint tall = LETTERING_ROOM;

    static LetterRoom on(ref const Materials materials, Material material) {
        if (materials.hung.has(material)) {
            return LetterRoom(PLATE_TOP, PLATE_TALL);
        } else {
            return LetterRoom.init;
        }
    }
}

size_t wordEnd(const(char)[] words, size_t start) {
    size_t end = start;
    while (end < words.length && words[end] != ' ') {
        end += 1;
    }
    return end;
}

size_t lettersEnd(const(char)[] words, size_t start, size_t room) {
    size_t end = wordEnd(words, start);
    while (end < words.length && wordEnd(words, end + 1) - start <= room) {
        end = wordEnd(words, end + 1);
    }
    return end;
}

struct LetterSize {
    float scale;
    float advance;
    float lineHeight;
    size_t perLine;

    static LetterSize of(ref const Font font, uint emPixels) {
        LetterSize made;
        made.scale = cast(float) emPixels / font.unitsPerEm;
        made.advance = font.advanceOf(font.glyphOf('M')) * made.scale;
        made.lineHeight = (font.ascender - font.descender + font.lineGap) * made.scale;
        made.perLine = cast(size_t) floorf(LETTERING_ROOM / made.advance);
        return made;
    }

    uint linesOf(const(char)[] words) const {
        uint lines = 0;
        size_t start = 0;
        while (start < words.length) {
            start = lettersEnd(words, start, perLine) + 1;
            lines += 1;
        }
        return lines;
    }

    bool holds(const(char)[] words, uint tall) const {
        size_t start = 0;
        while (start < words.length && wordEnd(words, start) - start <= perLine) {
            start = wordEnd(words, start) + 1;
        }
        return start >= words.length && linesOf(words) * lineHeight <= tall;
    }
}

ubyte inked(ubyte ground, ubyte ink, float covered) {
    return cast(ubyte) floorf(ground + (ink - cast(float) ground) * covered + 0.5f);
}

struct Lettering {
    Font font;
    Outline outline;
    Raster raster;
    Array!Segment segments;
    Array!ubyte coverage;

    void write(const(char)[] words, ByteColor ink, LetterRoom room, ubyte[] pixels) {
        font = Font.make(PLEX_MONO);
        uint emPixels = room.tall;
        while (emPixels > LEAST_LETTER_PIXELS && !LetterSize.of(font, emPixels).holds(words, room.tall)) {
            emPixels -= 1;
        }
        LetterSize size = LetterSize.of(font, emPixels);
        float top = room.top + (room.tall - size.linesOf(words) * size.lineHeight) / 2;
        size_t start = 0;
        while (start < words.length) {
            size_t end = lettersEnd(words, start, size.perLine);
            float pen = (TEXTURE_SIZE - (end - start) * size.advance) / 2;
            foreach (letter; words[start .. end]) {
                stamp(letter, size.scale, pen, top + font.ascender * size.scale, ink, pixels);
                pen += size.advance;
            }
            top += size.lineHeight;
            start = end + 1;
        }
    }

    void stamp(char letter, float scale, float pen, float baseline, ByteColor ink, ubyte[] pixels) {
        ushort glyph = font.glyphOf(letter);
        Maybe!GlyphBounds bounds = font.boundsOf(glyph);
        if (bounds.exists) {
            PixelBox box = pixelBoxOf(bounds.value, scale);
            outline.clear();
            font.addGlyph(glyph, Transform.init, outline);
            segments.clear();
            flatten(outline, PixelFrame(scale, box.left, box.top), segments);
            raster.begin(box.width, box.height);
            raster.fill(segments.slice());
            coverage.resize(cast(size_t) box.width * box.height);
            raster.writeCoverage(box.width, coverage.slice(), box.width, 0);
            int left = cast(int) floorf(pen) + box.left;
            int upper = cast(int) floorf(baseline) + box.top;
            foreach (y; higherOf(upper, 0) .. lowerOf(upper + cast(int) box.height, cast(int) TEXTURE_SIZE)) {
                foreach (x; higherOf(left, 0) .. lowerOf(left + cast(int) box.width, cast(int) TEXTURE_SIZE)) {
                    float covered = coverage.ptr[cast(size_t)(y - upper) * box.width + (x - left)] / FULL_COVERAGE;
                    size_t at = (cast(size_t) y * TEXTURE_SIZE + x) * TEXEL_BYTES;
                    ubyte[RGB_CHANNELS] channels = [ink.red, ink.green, ink.blue];
                    foreach (channel; 0 .. RGB_CHANNELS) {
                        pixels[at + channel] = inked(pixels[at + channel], channels[channel], covered);
                    }
                }
            }
        }
    }

    void release() {
        outline.release();
        raster.release();
        segments.release();
        coverage.release();
    }
}
