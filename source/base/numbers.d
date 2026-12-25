module base.numbers;

enum double PRECISE_PI = 3.14159265358979323846;
enum float PI = PRECISE_PI;
enum double RADIANS_PER_DEGREE = 0.017453292519943295;
enum double LN_TWO = 0.69314718055994530942;
enum ulong GOLDEN_RATIO_BITS = 0x9E3779B97F4A7C15;
enum uint LOG_SERIES_TERMS = 40;
enum uint SQRT_STEPS = 60;
enum uint COSH_TERMS = 24;

bool isNan(float value) {
    return value != value;
}

T lowerOf(T)(T a, T b) {
    if (a < b) {
        return a;
    } else {
        return b;
    }
}

T higherOf(T)(T a, T b) {
    if (a > b) {
        return a;
    } else {
        return b;
    }
}

double logAtCompileTime(double x) {
    assert(x > 0);
    double scaled = x;
    double exponent = 0;
    while (scaled > 2) {
        scaled /= 2;
        exponent += 1;
    }
    while (scaled < 1) {
        scaled *= 2;
        exponent -= 1;
    }
    double z = (scaled - 1) / (scaled + 1);
    double square = z * z;
    double term = z;
    double sum = 0;
    foreach (k; 0 .. LOG_SERIES_TERMS) {
        sum += term / (2 * k + 1);
        term *= square;
    }
    return 2 * sum + exponent * LN_TWO;
}

double acoshAtCompileTime(double x) {
    return logAtCompileTime(x + sqrtAtCompileTime(x * x - 1));
}

double asinhAtCompileTime(double x) {
    return logAtCompileTime(x + sqrtAtCompileTime(x * x + 1));
}

double coshAtCompileTime(double x) {
    double square = x * x;
    double term = 1;
    double sum = 0;
    foreach (k; 0 .. COSH_TERMS) {
        sum += term;
        term = term * square / ((2 * k + 1) * (2 * k + 2));
    }
    return sum;
}

double sqrtAtCompileTime(double x) {
    double estimate = higherOf(x, 1.0);
    foreach (_; 0 .. SQRT_STEPS) {
        estimate = (estimate + x / estimate) / 2;
    }
    return estimate;
}

T smoothStep(T)(T share) {
    return share * share * (3 - 2 * share);
}

int floorDivision(int value, int divisor) {
    int quotient = value / divisor;
    if (value % divisor != 0 && value < 0) {
        quotient -= 1;
    }
    return quotient;
}

T clamped(T)(T value, T low, T high) {
    if (value < low) {
        return low;
    } else if (value > high) {
        return high;
    } else {
        return value;
    }
}
