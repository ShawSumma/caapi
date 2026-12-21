module base.vector3;

import core.math : sqrt;

struct Vec3(T) {
    T x;
    T y;
    T z;

    ref inout(T) opIndex(size_t axis) inout return {
        if (axis == 0) {
            return x;
        } else if (axis == 1) {
            return y;
        } else {
            assert(axis == 2);
            return z;
        }
    }

    Vec3!U as(U)() const {
        return Vec3!U(cast(U) x, cast(U) y, cast(U) z);
    }
}

immutable Vec3!float ZERO_VECTOR = Vec3!float(0.0f, 0.0f, 0.0f);

T dot(T)(Vec3!T a, Vec3!T b) {
    return a.x * b.x + a.y * b.y + a.z * b.z;
}

T magnitude(T)(Vec3!T v) {
    return sqrt(v.dot(v));
}

Vec3!T unit(T)(Vec3!T v) {
    T length = v.magnitude();
    return Vec3!T(v.x / length, v.y / length, v.z / length);
}

Vec3!T scaled(T)(Vec3!T v, T s) {
    return Vec3!T(v.x * s, v.y * s, v.z * s);
}

Vec3!T plus(T)(Vec3!T a, Vec3!T b) {
    return Vec3!T(a.x + b.x, a.y + b.y, a.z + b.z);
}

Vec3!T minus(T)(Vec3!T a, Vec3!T b) {
    return Vec3!T(a.x - b.x, a.y - b.y, a.z - b.z);
}

Vec3!T negated(T)(Vec3!T v) {
    return Vec3!T(-v.x, -v.y, -v.z);
}

Vec3!T cross(T)(Vec3!T a, Vec3!T b) {
    return Vec3!T(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x);
}

Vec3!T rejectAlong(T)(Vec3!T v, Vec3!T unitAxis) {
    return v.minus(unitAxis.scaled(v.dot(unitAxis)));
}

Vec3!float cappedTo(Vec3!float v, float mostMagnitude) {
    float magnitudeSquared = v.dot(v);
    if (magnitudeSquared > mostMagnitude * mostMagnitude) {
        return v.scaled(mostMagnitude / sqrt(magnitudeSquared));
    } else {
        return v;
    }
}

Vec3!float movedToward(Vec3!float current, Vec3!float target, float mostStep) {
    return current.plus(target.minus(current).cappedTo(mostStep));
}

Vec3!float projectedOntoPlane(Vec3!float subject, Vec3!float normal, Vec3!float direction, float distance) {
    return subject.plus(direction.scaled((distance - subject.dot(normal)) / direction.dot(normal)));
}
