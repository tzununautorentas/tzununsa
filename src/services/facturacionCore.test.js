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
  assert.match(migration, /CREATE OR REPLACE FUNCTION financial_private\.api_registrar_pago_recibido/);
  assert.match(migration, /CREATE OR REPLACE FUNCTION public\.api_registrar_pago_recibido/);
  assert.match(migration, /CREATE SCHEMA IF NOT EXISTS financial_private/);
  assert.match(migration, /REVOKE ALL ON SCHEMA financial_private FROM PUBLIC, anon, authenticated/);
  assert.match(migration, /SECURITY DEFINER/);
  assert.match(migration, /OWNER TO financial_executor/);
  assert.match(migration, /auth\.uid\(\)/);
  assert.match(migration, /authz\.empresas_autorizadas\(\)/);
  assert.match(migration, /REVOKE ALL ON TABLE public\.facturas FROM PUBLIC, anon, authenticated/);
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
  assert.match(migration, /FOR UPDATE/);
  assert.match(migration, /jsonb_populate_record/);
  assert.match(migration, /INSERT INTO public\.pagos_recibidos/);
  assert.match(migration, /INSERT INTO public\.movimientos_bancarios/);
  assert.match(migration, /UPDATE public\.facturas/);
  assert.match(migration, /GRANT SELECT, UPDATE ON TABLE public\.cuentas_bancarias TO financial_executor/);
  assert.match(migration, /GRANT SELECT, INSERT, UPDATE ON TABLE public\.pagos_recibidos TO financial_executor/);
  assert.match(migration, /GRANT SELECT, INSERT ON TABLE public\.movimientos_bancarios TO financial_executor/);
  assert.match(migration, /GRANT SELECT, INSERT, UPDATE ON TABLE public\.facturas TO financial_executor/);
  assert.match(migration, /pg_advisory_xact_lock\s*\(\s*hashtext\s*\(\s*p_pago_id::text\s*\)\s*\)/i);
  assert.match(migration, /v_movimiento_count\s*<> 1/i);
  assert.match(migration, /movimiento bancario del pago no coincide con el registro original/i);
  assert.match(migration, /p_monto::text IN \('NaN', 'Infinity', '-Infinity'\)/i);
  assert.match(migration, /monto del pago debe ser un numero finito mayor que cero/i);
  assert.doesNotMatch(migration, /'movimiento_id',\s*NULL/i);
  assert.doesNotMatch(migration, /falta api_registrar_pago_recibido|protegccion de pagos/i);
  assert.match(migration, /p_metodo IS NULL/i);
  assert.match(migration, /p_fecha IS NULL OR NULLIF\(btrim\(p_cliente_nombre\), ''\) IS NULL/i);
  assert.match(migration, /p_estado IS NULL OR p_estado NOT IN/i);
  assert.match(migration, /v_pago_fecha IS DISTINCT FROM p_fecha/i);
  assert.match(migration, /v_pago_cliente_nombre IS DISTINCT FROM p_cliente_nombre/i);
  assert.match(migration, /v_pago_metodo IS DISTINCT FROM p_metodo/i);
  assert.match(migration, /v_pago_factura IS DISTINCT FROM p_factura_id/i);
  assert.match(migration, /v_movimiento_tipo IS DISTINCT FROM 'ingreso'/i);
  assert.match(migration, /IF NOT FOUND OR v_movimiento_existente IS NULL THEN/i);

  assert.match(migration, /CREATE ROLE financial_executor NOLOGIN NOINHERIT NOBYPASSRLS/i);
  assert.doesNotMatch(migration, /CREATE ROLE financial_executor NOLOGIN NOINHERIT BYPASSRLS/i);
  assert.match(migration, /column_name = 'activa'/i);
  assert.match(migration, /c\.activa = true/i);
  assert.doesNotMatch(migration, /c\.activo = true/i);
  assert.match(migration, /ADD COLUMN IF NOT EXISTS codigo_establecimiento text/i);
  assert.match(migration, /CREATE POLICY fase42_executor_clientes_select/i);
  assert.match(migration, /CREATE POLICY fase42_executor_empresas_select/i);
  assert.match(migration, /OR \(SELECT authz\.es_super_admin\(\)\)/i);
  assert.match(migration, /REVOKE ALL ON TABLE public\.facturas FROM PUBLIC, anon, authenticated/i);
  assert.match(migration, /REVOKE ALL ON TABLE public\.pagos_recibidos FROM PUBLIC, anon, authenticated/i);
  assert.match(migration, /REVOKE ALL ON TABLE public\.movimientos_bancarios FROM PUBLIC, anon, authenticated/i);
  assert.match(migration, /has_table_privilege\('authenticated', 'public\.facturas', 'TRUNCATE'\)/i);
});

test("el ejecutor usa RLS y permisos de bloqueo mínimos en referencias", async () => {
  const migration = await readFile(
    new URL("../../sql/migracion_facturas_rpc_segura.sql", import.meta.url),
    "utf8"
  );
  assert.match(migration, /GRANT UPDATE \(notas\) ON TABLE public\.emisores, public\.reservas, public\.cotizaciones TO financial_executor/i);
  assert.match(migration, /CREATE POLICY fase42_executor_emisores_update/i);
  assert.match(migration, /CREATE POLICY fase42_executor_reservas_update/i);
  assert.match(migration, /CREATE POLICY fase42_executor_cotizaciones_update/i);
  assert.match(migration, /financial_executor no puede ser propietario de las tablas protegidas/i);
  assert.match(migration, /member_role\.rolname <> 'postgres'/i);
  assert.match(migration, /m\.inherit_option|m\.set_option/i);
  assert.match(migration, /Hay políticas RLS dirigidas a PUBLIC en tablas financieras/i);
  assert.match(migration, /permisos UPDATE más amplios que notas en tablas de referencia/i);
  assert.match(migration, /has_column_privilege\(/i);
});
