module plugins.buildings.types;

import contract.binding : bound;
import contract.content : Content;
import plugins.buildings.building : Form, Materials, Spec, Traits;
import plugins.turtle.turtle : Turtle;
import brownstone = plugins.buildings.brownstone;
import civic = plugins.buildings.civic;
import deco = plugins.buildings.deco;
import glass = plugins.buildings.glass;
import modern = plugins.buildings.modern;
import rowhouse = plugins.buildings.rowhouse;
import tenement = plugins.buildings.tenement;
import warehouse = plugins.buildings.warehouse;

Materials buildingsOf(const(Content)* content) {
    return content.bound!Materials("buildings:materials");
}

void build(ref const Traits traits, Turtle site, ref const Spec spec) {
    final switch (traits.form) {
        case Form.brownstone:
            brownstone.build(site, spec, traits);
            break;
        case Form.civic:
            civic.build(site, spec, traits);
            break;
        case Form.deco:
            deco.build(site, spec, traits);
            break;
        case Form.glass:
            glass.build(site, spec, traits);
            break;
        case Form.modern:
            modern.build(site, spec, traits);
            break;
        case Form.rowhouse:
            rowhouse.build(site, spec, traits);
            break;
        case Form.tenement:
            tenement.build(site, spec, traits);
            break;
        case Form.warehouse:
            warehouse.build(site, spec, traits);
            break;
    }
}
