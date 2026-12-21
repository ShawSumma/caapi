module plugins.tilt.plugin;

import common.content.content : graphOf;
import contract.content : Content, Dependency, FIRST_VERSION, Manifest, dependencyOn, stateOf;
import contract.registry : Registry;
import game = plugins.game.plugin;
import plugins.tilt.tilt : TiltTables, buildTilt, defineTilt;

enum string NAME = "tilt";

void resolve(const(Content)* content, void* state) {
    buildTilt(graphOf(content), stateOf!TiltTables(state));
}

immutable Dependency[1] NEEDS = [dependencyOn(game.NAME)];
immutable Manifest MANIFEST = Manifest(NAME, FIRST_VERSION, NEEDS[], &defineTilt, &resolve, null, null, import("plugins/tilt/tilt.decl"), import("plugins/tilt/tilt.content"), TiltTables.sizeof);

void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
}
