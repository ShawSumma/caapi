module common.content.content;

import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.stdio : fprintf, printed, stderr;
import common.content.data : loadData;
import common.content.declarations : ValueType, declare;
import common.content.graph : ContentGraph, ENGINE_OWNER, PROBLEM_CAPACITY, Phase, Standing;
import common.content.load : Loaded;
import common.content.mods : ModOrder, Reason, Refusal, refusedDependencyOf;
import common.content.settings : MOD_KIND, parseOverrides, parseSettings;
import common.perception : CHANNEL_NAMES;
import contract.content : Content, ContentRef, Define, EdgeView, FieldShape, Happening, Holder, Hook, Manifest, Misfit, Need, Play;
import contract.tags : ContractIndex = MaybeIndex;

enum string AIR = "engine:air";
enum string ENGINE_SOURCE = "common/content/content.d";
enum string ENGINE_DECLARATIONS = `
kind mod open {
}

kind channel {
}

kind look {
    glow: color light "the light the air sends down, as a look straight up through its band gathers it; air with none is dark"
    strength: number 0.. = 1 "how many times that light it sends"
    glows-from: number = -2 "the height over the ground the light it sends down on things starts at"
    glows-to: number = 8 "the height that light ends at"
    pressure: number 0.. = 1 "the air's pressure at the ground; its sky thins with height over a scale of this over the ground's gravity"
    takes: color light "the share of each color its vapor takes out of a look straight up from the ground; along the ground a look passes more of it"
    vapor-share: number 0.01..1 = 0.15 "how high the vapor reaches, as a share of the air that glows"
    red-over-blue: number 1.. = 1 "how many times as high the red light of its glow reaches as the blue; above 1 the sky goes from its own color through a sunset to black on the way up"
}
`;
enum string USER_OWNER = "user settings";
enum string USER_SETTINGS = "settings.conf";

ref Loaded loadedOf(const(Content)* content) {
    return *cast(Loaded*) content.host;
}

ref ContentGraph graphOf(const(Content)* content) {
    return loadedOf(content).graph;
}

ref ContentGraph graphIn(const(Define)* define) {
    return *cast(ContentGraph*) define.host;
}

ContentRef defineNode(const(Define)* define, const(char)[] kind, const(char)[] name) {
    return graphIn(define).defineNode(kind, name);
}

ContentRef defineEdge(const(Define)* define, const(char)[] kind, const(char)[] from, const(char)[] to) {
    return graphIn(define).defineEdge(kind, from, to, Need.required);
}

ContentRef defineOptionalEdge(const(Define)* define, const(char)[] kind, const(char)[] from, const(char)[] to) {
    return graphIn(define).defineEdge(kind, from, to, Need.optional);
}

void defineNumber(const(Define)* define, ContentRef target, const(char)[] key, double value) {
    graphIn(define).setNumber(target, key, value);
}

void defineText(const(Define)* define, ContentRef target, const(char)[] key, const(char)[] value) {
    graphIn(define).setText(target, key, value);
}

void removeNode(const(Define)* define, const(char)[] name) {
    graphIn(define).removeNode(name);
}

void removeEdges(const(Define)* define, const(char)[] kind, const(char)[] from, const(char)[] to) {
    graphIn(define).removeEdges(kind, from, to);
}

Define defineApi(ContentGraph* graph) {
    Define define = {host: graph, node: &defineNode, edge: &defineEdge, optionalEdge: &defineOptionalEdge, number: &defineNumber, text: &defineText, removeNode: &removeNode, removeEdges: &removeEdges};
    return define;
}

ContractIndex!Content contentFind(const(Content)* content, const(char)[] name) {
    MaybeIndex!uint node = graphOf(content).nodeNamed(name);
    if (node.exists && graphOf(content).nodes.ptr[node.value].standing == Standing.kept) {
        return ContractIndex!Content.of(node.value);
    } else {
        return ContractIndex!Content.init;
    }
}

const(char)[] contentNameOf(const(Content)* content, uint node) {
    return graphOf(content).nameOf(node);
}

const(char)[] contentKindOf(const(Content)* content, uint node) {
    return graphOf(content).textOf(graphOf(content).nodes.ptr[node].kind);
}

uint contentEdgeCount(const(Content)* content, uint node) {
    return cast(uint) graphOf(content).edgesFrom(node).length;
}

EdgeView contentEdgeAt(const(Content)* content, uint node, uint index) {
    ContentGraph* graph = &graphOf(content);
    uint edge = graph.edgesFrom(node)[index];
    return EdgeView(ContentRef(edge, Holder.edge), graph.edges.ptr[edge].to, graph.textOf(graph.edges.ptr[edge].kind));
}

double contentNumberOr(const(Content)* content, ContentRef target, const(char)[] key, double fallback) {
    return graphOf(content).numberOr(target, key, fallback);
}

const(char)[] contentTextAt(const(Content)* content, ContentRef target, const(char)[] key) {
    return graphOf(content).textAt(target, key);
}

MaybeIndex!uint modNode(ref ContentGraph graph, const(char)[] mod) {
    MaybeIndex!uint node = graph.nodeNamed(mod);
    if (node.exists && graph.isKind(node.value, MOD_KIND)) {
        return node;
    } else {
        return MaybeIndex!uint.init;
    }
}

void reportMissingSetting(ref ContentGraph graph, const(char)[] mod, const(char)[] key) {
    char[PROBLEM_CAPACITY] buffer;
    graph.report(graph.owner, printed(buffer[], "reads the setting '%.*s' of '%.*s', which its settings do not have", cast(int) key.length, key.ptr, cast(int) mod.length, mod.ptr));
}

double contentSetting(const(Content)* content, const(char)[] mod, const(char)[] key) {
    ContentGraph* graph = &graphOf(content);
    MaybeIndex!uint node = modNode(*graph, mod);
    Maybe!double found;
    if (node.exists) {
        found = graph.numberOf(ContentRef(node.value, Holder.node), key);
    }
    if (found.exists) {
        return found.value;
    } else {
        reportMissingSetting(*graph, mod, key);
        return 0;
    }
}

const(char)[] contentSettingText(const(Content)* content, const(char)[] mod, const(char)[] key) {
    ContentGraph* graph = &graphOf(content);
    MaybeIndex!uint node = modNode(*graph, mod);
    const(char)[] found;
    if (node.exists) {
        found = graph.textAt(ContentRef(node.value, Holder.node), key);
    }
    if (found is null) {
        reportMissingSetting(*graph, mod, key);
    }
    return found;
}

uint contentOrdinalOf(const(Content)* content, uint node) {
    return graphOf(content).ordinalOf(node);
}

ContractIndex!Content contentRequire(const(Content)* content, const(char)[] name) {
    ContractIndex!Content found = contentFind(content, name);
    ContentGraph* graph = &graphOf(content);
    char[PROBLEM_CAPACITY] buffer;
    if (!found.exists && graph.nodeNamed(name).exists) {
        graph.report(graph.owner, printed(buffer[], "asks for '%.*s', which was dropped", cast(int) name.length, name.ptr));
    } else if (!found.exists) {
        graph.report(graph.owner, printed(buffer[], "asks for '%.*s', which no mod defines", cast(int) name.length, name.ptr));
    }
    return found;
}

FieldShape contentShapeOf(const(Content)* content, const(char)[] kind, const(char)[] field) {
    ContentGraph* graph = &graphOf(content);
    Maybe!uint kindName = graph.interned(kind);
    Maybe!uint key = graph.interned(field);
    if (!kindName.exists || !key.exists) {
        return FieldShape.undeclared;
    } else {
        MaybeIndex!uint edge = graph.declarations.edgeOf(kindName.value, key.value);
        MaybeIndex!uint attribute = graph.declarations.fieldOf(Holder.node, kindName.value, key.value);
        if (edge.exists && graph.declarations.edges.ptr[edge.value].most == 1) {
            return FieldShape.single;
        } else if (edge.exists) {
            return FieldShape.multiple;
        } else if (attribute.exists) {
            return shapeOfValue(graph.declarations.fields.ptr[attribute.value].type);
        } else {
            return FieldShape.undeclared;
        }
    }
}

FieldShape shapeOfValue(ValueType type) {
    final switch (type) {
        case ValueType.number:
        case ValueType.integer:
            return FieldShape.number;
        case ValueType.text:
        case ValueType.choice:
        case ValueType.words:
        case ValueType.name:
            return FieldShape.text;
    }
}

immutable string[Misfit.max + 1] MISFITS = [
    Misfit.undeclared: "reads '%.*s' of '%.*s', which a %.*s does not declare",
    Misfit.shape: "reads '%.*s' of '%.*s' in another shape than a %.*s declares",
    Misfit.overflow: "holds fewer '%.*s' edges of '%.*s' than it has, a %.*s",
];

void contentMisfit(const(Content)* content, uint node, const(char)[] field, Misfit misfit) {
    char[PROBLEM_CAPACITY] buffer;
    ContentGraph* graph = &graphOf(content);
    const(char)[] name = graph.nameOf(node);
    const(char)[] kind = graph.textOf(graph.nodes.ptr[node].kind);
    graph.report(graph.owner, printed(buffer[], MISFITS[misfit].ptr, cast(int) field.length, field.ptr, cast(int) name.length, name.ptr, cast(int) kind.length, kind.ptr));
}

Content contentApi(Loaded* loaded) {
    Content content = {
        host: loaded,
        find: &contentFind,
        nameOf: &contentNameOf,
        kindOf: &contentKindOf,
        edgeCount: &contentEdgeCount,
        edgeAt: &contentEdgeAt,
        numberOr: &contentNumberOr,
        textAt: &contentTextAt,
        setting: &contentSetting,
        settingText: &contentSettingText,
        ordinalOf: &contentOrdinalOf,
        require: &contentRequire,
        shapeOf: &contentShapeOf,
        misfit: &contentMisfit,
    };
    return content;
}

const(char)[] keptText(ref ContentGraph graph, const(char)[] text) {
    return graph.textOf(graph.intern(text));
}

void fire(const(Hook)[] hooks, const(Play)* play, Happening happening) {
    foreach (hook; hooks) {
        hook(play, happening);
    }
}

void defineEngine(ref ContentGraph graph) {
    graph.ownedBy(ENGINE_OWNER);
    declare(graph, ENGINE_DECLARATIONS, ENGINE_SOURCE);
    graph.defineNode("material", AIR);
    foreach (name; CHANNEL_NAMES) {
        graph.defineNode("channel", name);
    }
}

void defineMods(ref Loaded loaded, const(Manifest)[] manifests, const(uint)[] order, const(char)[] overrides) {
    ContentGraph* graph = &loaded.graph;
    Define define = defineApi(graph);
    foreach (mod; order) {
        graph.ownedBy(manifests[mod].name);
        declare(*graph, manifests[mod].declarations, manifests[mod].name);
        ContentRef made = graph.defineNode(MOD_KIND, manifests[mod].name);
        parseSettings(*graph, made, manifests[mod].settings, manifests[mod].name);
        loadData(*graph, manifests[mod].data, manifests[mod].name);
        if (manifests[mod].define !is null) {
            manifests[mod].define(&define);
        }
    }
    graph.ownedBy(USER_OWNER);
    parseOverrides(*graph, overrides, USER_SETTINGS);
}

void resolveMods(ref Loaded loaded, const(Manifest)[] manifests, ref ModOrder order) {
    ContentGraph* graph = &loaded.graph;
    Content api = contentApi(&loaded);
    foreach (mod; order.order.slice()) {
        MaybeIndex!uint dependency = refusedDependencyOf(manifests, order, mod);
        if (dependency.exists) {
            order.refused.append(Refusal(mod, dependency.value, Reason.refusedDependency));
        } else {
            size_t before = graph.problems.length;
            graph.ownedBy(manifests[mod].name);
            if (manifests[mod].resolve !is null) {
                manifests[mod].resolve(&api, loaded.states[mod]);
            }
            if (graph.problems.length > before) {
                order.refused.append(Refusal(mod, 0, Reason.unbound));
            } else if (manifests[mod].hook !is null) {
                loaded.hooks.append(manifests[mod].hook);
            }
        }
    }
}

uint reportProblems(ref const ContentGraph graph, uint reported) {
    foreach (ref problem; graph.problems.slice()[reported .. $]) {
        const(char)[] owner = graph.textOf(problem.owner);
        fprintf(stderr, "content from '%.*s': %.*s\n", cast(int) owner.length, owner.ptr, cast(int) problem.message.length, problem.message.ptr);
    }
    return cast(uint) graph.problems.length;
}
