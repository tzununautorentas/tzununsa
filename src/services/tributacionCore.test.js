import test from "node:test";
import assert from "node:assert/strict";
import {
  configuracionTributariaValida,
  obtenerTasaImpuesto,
} from "./tributacionCore.js";

test("resuelve las tasas tributarias establecidas por cada régimen", () => {
  assert.equal(obtenerTasaImpuesto("GENERAL"), 12);
  assert.equal(obtenerTasaImpuesto("PEQUENIO_CONTRIBUYENTE"), 5);
  assert.equal(obtenerTasaImpuesto("SIN_IVA"), 0);
});

test("rechaza regímenes desconocidos y tasas que no corresponden", () => {
  assert.equal(configuracionTributariaValida("PEQUENIO_CONTRIBUYENTE", "5"), true);
  assert.equal(configuracionTributariaValida("GENERAL", 12), true);
  assert.equal(configuracionTributariaValida("SIN_IVA", 0), true);
  assert.equal(configuracionTributariaValida("GENERAL", 5), false);
  assert.equal(configuracionTributariaValida("SIN_IVA", 5), false);
  assert.equal(configuracionTributariaValida("GENERAL", 0), false);
  assert.equal(configuracionTributariaValida("", ""), false);
  assert.equal(configuracionTributariaValida("toString", 5), false);
});
