import test from "node:test";
import assert from "node:assert/strict";
import { puedeAccederModulo } from "./permisos.js";

test("permite solo módulos explícitos o el permiso total", () => {
  assert.equal(puedeAccederModulo({ cotizaciones: true }, "cotizaciones"), true);
  assert.equal(puedeAccederModulo({ cotizaciones: false }, "cotizaciones"), false);
  assert.equal(puedeAccederModulo({}, "cotizaciones"), false);
  assert.equal(puedeAccederModulo({ cotizaciones: "true" }, "cotizaciones"), false);
  assert.equal(puedeAccederModulo({ todo: true }, "contratos"), true);
  assert.equal(puedeAccederModulo(null, "cotizaciones"), false);
});
