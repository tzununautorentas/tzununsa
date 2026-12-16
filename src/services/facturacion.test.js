import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const fuente = await readFile(new URL("../pages/Facturacion.jsx", import.meta.url), "utf8");

test("Facturación no ofrece ni ejecuta eliminación física de facturas", () => {
  assert.doesNotMatch(fuente, /\bdbDel\s*\(/);
  assert.doesNotMatch(fuente, /method\s*:\s*["']DELETE["']/i);
  assert.doesNotMatch(fuente, /Eliminar/);
});

test("Facturación conserva la anulación de facturas", () => {
  assert.match(fuente, /cambiarEstado\(r\.id,\s*'anulada'\)/);
});
