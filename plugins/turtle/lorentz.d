module plugins.turtle.lorentz;

import core.stdc.math : asinh, cosh, sinh, sqrt;

immutable double[4] SPACELIKE = [1, 1, 1, -1];

double[16] product(ref const double[16] first, ref const double[16] second) {
    double[16] made = 0;
    foreach (column; 0 .. 4) {
        foreach (row; 0 .. 4) {
            double sum = 0;
            foreach (inner; 0 .. 4) {
                sum += first[inner * 4 + row] * second[column * 4 + inner];
            }
            made[column * 4 + row] = sum;
        }
    }
    return made;
}

double[16] inverted(ref const double[16] motion) {
    double[16] made = 0;
    foreach (column; 0 .. 4) {
        foreach (row; 0 .. 4) {
            made[column * 4 + row] = SPACELIKE[row] * SPACELIKE[column] * motion[row * 4 + column];
        }
    }
    return made;
}

double[4] applied(ref const double[16] motion, double[4] point) {
    double[4] made = 0;
    foreach (row; 0 .. 4) {
        foreach (inner; 0 .. 4) {
            made[row] += motion[inner * 4 + row] * point[inner];
        }
    }
    return made;
}

double minkowski(double[4] first, double[4] second) {
    return first[0] * second[0] + first[1] * second[1] + first[2] * second[2] - first[3] * second[3];
}

double[16] boostTo(double[4] point) {
    double[16] made = 0;
    foreach (column; 0 .. 3) {
        foreach (row; 0 .. 3) {
            made[column * 4 + row] = point[row] * point[column] / (1 + point[3]);
        }
        made[column * 4 + column] += 1;
        made[column * 4 + 3] = point[column];
        made[3 * 4 + column] = point[column];
    }
    made[15] = point[3];
    return made;
}

double[16] boostAlong(double[3] drift) {
    double length = sqrt(drift[0] * drift[0] + drift[1] * drift[1] + drift[2] * drift[2]);
    double[4] point = [0, 0, 0, 1];
    if (length > 0) {
        double stretch = sinh(length) / length;
        point = [drift[0] * stretch, drift[1] * stretch, drift[2] * stretch, cosh(length)];
    }
    return boostTo(point);
}

double[4] pointAt(double x, double y, double z) {
    double scale = 1 / sqrt(1 - x * x - y * y - z * z);
    return [x * scale, y * scale, z * scale, scale];
}

double[3] tangentOf(double[4] point) {
    double spread = sqrt(point[0] * point[0] + point[1] * point[1] + point[2] * point[2]);
    double factor = 1;
    if (spread > 0) {
        factor = asinh(spread) / spread;
    }
    return [point[0] * factor, point[1] * factor, point[2] * factor];
}
