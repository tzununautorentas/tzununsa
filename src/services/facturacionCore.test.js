import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";
import { cambiarEstadoFactura, guardarFactura } from "./facturacionCore.js";

const fuentes = await Promise.all([
  "../pages/Facturacion.jsx",
  "../components/ImportadorSAT.jsx",
  "../components/ImportadorXML.jsx",
  "../components/ImportadorPDF.jsx",
].map(path => readFile(new URL(path, import.meta.url), "utf8")));

const facturacion = fuentes[0];
const importadores = fuentes.slice(1);

test("guarda facturas mediante api_guardar_factura con id opcional", async () => {
  const factura = { empresa_id: "empresa-1", total: 25 };
  const calls = [];
  const resultado = await guardarFactura(async (...args) => {
    calls.push(args);
    return { data: { factura_id: "factura-1", creado: true } };
  }, factura);

  assert.deepEqual(calls, [[
    "api_guardar_factura",
    { p_factura: factura, p_factura_id: null },
  ]]);
  assert.equal(resultado.factura_id, "factura-1");
});

test("cambia estados únicamente mediante api_cambiar_estado_factura", async () => {
  const calls = [];
  await cambiarEstadoFactura(async (...args) => {
    calls.push(args);
    return { data: { factura_id: "factura-1", estado: "anulada" } };
  }, "factura-1", "anulada");

  assert.deepEqual(calls, [[
    "api_cambiar_estado_factura",
    { p_factura_id: "factura-1", p_estado: "anulada" },
  ]]);
});

test("propaga errores RPC y rechaza respuestas incompletas", async () => {
  await assert.rejects(
    guardarFactura(async () => ({ error: { mensaje: "No autorizado" } }), {}),
    /No autorizado/
  );
  await assert.rejects(
    cambiarEstadoFactura(async () => ({ data: { factura_id: "factura-1", estado: "pagada" } }), "factura-1", "anulada"),
    /no confirma el estado solicitado/
  );
});

test("Facturación y los importadores no escriben facturas por REST", () => {
  const rutaFactura = /api\s*\(\s*(?:\x60\/facturas[^\x60]*\x60|'\/facturas'|"\/facturas")\s*,\s*\{\s*method\s*:\s*['"](?:POST|PATCH|DELETE)['"]/i;
  for (const fuente of fuentes) {
    assert.doesNotMatch(fuente, rutaFactura);
  }
  assert.match(facturacion, /guardarFactura\(rpc,\s*payload/);
  for (const fuente of importadores) {
    assert.match(fuente, /guardarFactura\(rpc,\s*payload/);
  }
});

test("SAT y XML no crean ni modifican clientes por REST", () => {
  for (const fuente of importadores.slice(0, 2)) {
    assert.doesNotMatch(fuente, /api\s*\(\s*['"]\/clientes['"]\s*,\s*\{\s*method:\s*['"](?:POST|PATCH|DELETE)['"]/i);
  }
});

test("no hay acción manual de cobro y solo se ofrecen ediciones en borrador", () => {
  assert.doesNotMatch(facturacion, />\s*Cobrada\s*</);
  assert.match(facturacion, /if\s*\(r\.estado !== 'borrador'\)\s*\{/);
  assert.match(facturacion, /\{r\.estado === 'borrador' && \(\s*<button onClick=\{\(\) => abrirEditar\(r\)\}/);
});

test("la migración define las RPC protegidas y excluye columnas de pago", async () => {
  const migration = await readFile(
    new URL("../../sql/migracion_facturas_rpc_segura.sql", import.meta.url),
    "utf8"
  );
  assert.match(migration, /CREATE OR REPLACE FUNCTION public\.api_guardar_factura/);
  assert.match(migration, /CREATE OR REPLACE FUNCTION public\.api_cambiar_estado_factura/);
  assert.match(migration, /SECURITY DEFINER/);
  assert.match(migration, /OWNER TO financial_executor/);
  assert.match(migration, /auth\.uid\(\)/);
  assert.match(migration, /authz\.empresas_autorizadas\(\)/);
  assert.match(migration, /REVOKE INSERT, UPDATE, DELETE ON TABLE public\.facturas FROM PUBLIC, anon, authenticated/);
  assert.doesNotMatch(migration, /SET\s+(?:saldo_pendiente|anticipo_aplicado|fecha_pago)\s*=/i);
  assert.doesNotMatch(migration, /saldo_pendiente\s*=\s*CASE/i);
  assert.match(migration, /pagada.*parcial|parcial.*pagada/i);
  assert.match(migration, /trg_proteger_campos_pago_factura/);
  assert.match(migration, /solo pueden actualizarse por el procedimiento real/i);
  assert.match(migration, /existen pagos recibidos asociados/);
  assert.match(migration, /existen movimientos bancarios asociados/);
  assert.doesNotMatch(migration, /IF\s+current_user\s*=\s*'financial_executor'/i);
  assert.doesNotMatch(migration, /app\.factura_pago_real|set_config\s*\(|current_setting\s*\(/i);
  assert.match(migration, /current_user\s*<>?\s*'financial_executor'/i);
  assert.match(migration, /api_registrar_pago_recibido/);
  assert.match(migration, /SECURITY DEFINER/i);
});
