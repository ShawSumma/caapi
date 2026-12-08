module plugins.tilt.plugin;

import common.content.content : graphOf;
import plugins.api.api : Registry;
import plugins.api.content : Content, Dependency, FIRST_VERSION, Manifest, dependencyOn;
import plugins.game.game : extend;
import game = plugins.game.plugin;
import plugins.game.save : sections;
import plugins.tilt.tilt : EXTENSION, SECTION, buildTilt, defineTilt, guest;

enum string NAME = "tilt";

void resolve(const(Content)* content) {
    buildTilt(graphOf(content));
}

immutable Dependency[1] NEEDS = [dependencyOn(game.NAME)];
immutable Manifest MANIFEST = Manifest(NAME, FIRST_VERSION, NEEDS[], &defineTilt, &resolve, null, null, import("plugins/tilt/tilt.decl"), import("plugins/tilt/tilt.content"));

void plugin(const(Registry)* registry) {
    registry.declare(registry, &MANIFEST);
    guest = extend(EXTENSION);
    sections.append(SECTION);
}
