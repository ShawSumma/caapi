module client.graphics.matrices;

import geometry.lorentz : MATRIX_FLOATS, Mat4, Vec4;

Vec4!float transformed(ref const float[MATRIX_FLOATS] matrix, Vec4!float point) {
    Vec4!float result;
    foreach (row; 0 .. 4) {
        foreach (column; 0 .. 4) {
            result.c[row] += matrix[column * 4 + row] * point.c[column];
        }
    }
    return result;
}

float[MATRIX_FLOATS] matrixMultiply(float[MATRIX_FLOATS] a, float[MATRIX_FLOATS] b) {
    float[MATRIX_FLOATS] result = 0;
    foreach (column; 0 .. 4) {
        foreach (row; 0 .. 4) {
            float sum = 0;
            foreach (k; 0 .. 4) {
                sum += a[k * 4 + row] * b[column * 4 + k];
            }
            result[column * 4 + row] = sum;
        }
    }
    return result;
}

float determinant(float[MATRIX_FLOATS] m) {
    Mat4!float matrix;
    foreach (column; 0 .. 4) {
        matrix.c[column][] = m[column * 4 .. column * 4 + 4];
    }
    return matrix.determinant();
}
