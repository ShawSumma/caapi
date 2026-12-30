module check.images;

import core.stdc.math : sqrt;
import core.stdc.stdio : FILE, fprintf;
import core.stdc.stdlib : abs;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import client.arguments : ExitStatus, numberIn;
import client.png : PngImage, RGB_BYTES, readPng;
import common.color : LUMA, srgbToLinear;

enum size_t COMPARED_IMAGES = 2;
enum size_t REGION_SIDES = 4;
enum float BYTE_MOST = 255;
enum ubyte CLIPPED_BYTE = 250;
enum ubyte CRUSHED_BYTE = 5;

ExitStatus compareImages(const(char*)[] paths, FILE* output) {
    ExitStatus status = ExitStatus.failed;
    PngImage first = readPng(paths[0]);
    PngImage second = readPng(paths[1]);
    if (!first.isRead() || !second.isRead()) {
        fprintf(output, "compare: cannot read both files\n");
    } else if (first.width != second.width || first.height != second.height) {
        fprintf(output, "compare: the sizes differ, %ux%u against %ux%u\n", first.width, first.height, second.width, second.height);
    } else {
        const(ubyte)[] near = first.pixels();
        const(ubyte)[] far = second.pixels();
        ulong total = 0;
        int largest = 0;
        size_t differing = 0;
        size_t pixels = cast(size_t) first.width * first.height;
        foreach (pixel; 0 .. pixels) {
            int pixelApart = 0;
            foreach (channel; pixel * RGB_BYTES .. (pixel + 1) * RGB_BYTES) {
                int apart = abs(near[channel] - far[channel]);
                pixelApart += apart;
                largest = higherOf(largest, apart);
            }
            total += pixelApart;
            if (pixelApart > 0) {
                differing += 1;
            }
        }
        fprintf(output, "compare: %ux%u, mean absolute difference %.5f of 255 per channel, %.5f per pixel over its three channels, largest %d, %zu of %zu pixels differ\n", first.width, first.height, cast(double) total / (pixels * RGB_BYTES), cast(double) total / pixels, largest, differing, pixels);
        status = ExitStatus.ok;
    }
    first.release();
    second.release();
    return status;
}

struct Region {
    uint left;
    uint top;
    uint right;
    uint bottom;

    static Maybe!Region from(const(char*)[] sides, ref const PngImage image) {
        float[REGION_SIDES] read = -1;
        foreach (index, text; sides) {
            Maybe!float given = numberIn(text);
            if (given.exists) {
                read[index] = given.value;
            }
        }
        if (read[0] >= 0 && read[1] >= 0 && read[2] >= read[0] && read[3] >= read[1] && read[2] < image.width && read[3] < image.height) {
            return Maybe!Region.of(Region(cast(uint) read[0], cast(uint) read[1], cast(uint) read[2], cast(uint) read[3]));
        } else {
            return Maybe!Region.init;
        }
    }
}

double levelAt(const(ubyte)[] pixels, uint width, uint x, uint y) {
    size_t at = (cast(size_t) y * width + x) * RGB_BYTES;
    return (pixels[at] + pixels[at + 1] + pixels[at + 2]) / cast(double) RGB_BYTES;
}

struct RegionTally {
    double[RGB_BYTES] sums = 0;
    size_t count;
    size_t clipped;
    size_t white;
    size_t crushed;
    double lightSquares = 0;
    double byteSum = 0;
    double byteSquares = 0;
    double roughSquares = 0;
    size_t roughCount;

    void add(ref const PngImage image, uint x, uint y) {
        const(ubyte)[] pixels = image.pixels();
        size_t at = (cast(size_t) y * image.width + x) * RGB_BYTES;
        ubyte brightest = 0;
        ubyte darkest = ubyte.max;
        double light = 0;
        double level = 0;
        foreach (channel; 0 .. RGB_BYTES) {
            double linear = srgbToLinear(pixels[at + channel] / BYTE_MOST);
            sums[channel] += linear;
            light += LUMA[channel] * linear;
            level += pixels[at + channel] / cast(double) RGB_BYTES;
            brightest = higherOf(brightest, pixels[at + channel]);
            darkest = lowerOf(darkest, pixels[at + channel]);
        }
        lightSquares += light * light;
        byteSum += level;
        byteSquares += level * level;
        if (x > 0 && y > 0 && x + 1 < image.width && y + 1 < image.height) {
            double around = (levelAt(pixels, image.width, x - 1, y) + levelAt(pixels, image.width, x + 1, y) + levelAt(pixels, image.width, x, y - 1) + levelAt(pixels, image.width, x, y + 1)) / 4;
            roughSquares += (level - around) * (level - around);
            roughCount += 1;
        }
        if (brightest >= CLIPPED_BYTE) {
            clipped += 1;
        }
        if (darkest >= CLIPPED_BYTE) {
            white += 1;
        }
        if (brightest <= CRUSHED_BYTE) {
            crushed += 1;
        }
        count += 1;
    }

    void print(FILE* output) const {
        double mean = (sums[0] + sums[1] + sums[2]) / (count * RGB_BYTES);
        double luminance = (LUMA[0] * sums[0] + LUMA[1] * sums[1] + LUMA[2] * sums[2]) / count;
        double byteMean = byteSum / count;
        double lightSpread = sqrt(higherOf(lightSquares / count - luminance * luminance, 0.0));
        double byteSpread = sqrt(higherOf(byteSquares / count - byteMean * byteMean, 0.0));
        double roughness = sqrt(roughSquares / higherOf(roughCount, cast(size_t) 1));
        fprintf(output, "region: %zu pixels, linear red %.5f green %.5f blue %.5f mean %.5f luminance %.5f; a channel at %u or more %.2f%%, every channel at %u or more %.2f%%, every channel at %u or less %.2f%%; standard deviation of the pixels' linear luminance %.5f, of their mean byte %.3f around %.2f; root mean square of each mean byte less the mean of its four neighbors %.3f\n", count, sums[0] / count, sums[1] / count, sums[2] / count, mean, luminance, CLIPPED_BYTE, 100.0 * clipped / count, CLIPPED_BYTE, 100.0 * white / count, CRUSHED_BYTE, 100.0 * crushed / count, lightSpread, byteSpread, byteMean, roughness);
    }
}

ExitStatus measureRegion(const(char*)[] given, FILE* output) {
    ExitStatus status = ExitStatus.failed;
    PngImage image = readPng(given[0]);
    if (!image.isRead()) {
        fprintf(output, "region: cannot read the file\n");
    } else {
        Maybe!Region region = Region.from(given[1 .. $], image);
        if (!region.exists) {
            fprintf(output, "region: x0 y0 x1 y1 do not name a rectangle in the %ux%u picture\n", image.width, image.height);
        } else {
            RegionTally tally;
            foreach (y; region.value.top .. region.value.bottom + 1) {
                foreach (x; region.value.left .. region.value.right + 1) {
                    tally.add(image, x, y);
                }
            }
            tally.print(output);
            status = ExitStatus.ok;
        }
    }
    image.release();
    return status;
}
