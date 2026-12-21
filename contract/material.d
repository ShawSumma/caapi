module contract.material;

struct Material {
    ubyte id;

    enum Material none = Material(0);
}

enum uint MOST_MATERIALS = ubyte.max + 1;

struct Surface {
    Material cover;
    Material soil;
}
