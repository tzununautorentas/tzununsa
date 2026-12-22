import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import {
  crearParametrosPagoRecibido,
  obtenerPagoIdIntento,
  registrarPagoRecibido,
} from "./pagosCore.js";

const formulario = {
  fecha: "2026-10-31",
  cliente_nombre: "Cliente de prueba",
  monto: "125.50",
  metodo: "transferencia",
  referencia: "REF-001",
  concepto: "Pago de factura",
  reserva_id: "",
  factura_id: "22222222-2222-4222-8222-222222222222",
  cotizacion_id: "",
  cuenta_bancaria_id: "33333333-3333-4333-8333-333333333333",
  emisor_id: "44444444-4444-4444-8444-444444444444",
  notas: "Nota",
};

const pagoId = "11111111-1111-4111-8111-111111111111";

test("mapea el formulario al contrato RPC completo y con nombres exactos", () => {
  assert.deepEqual(crearParametrosPagoRecibido({
    pagoId,
    empresaId: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
    formulario,
  }), {
    p_pago_id: pagoId,
    p_empresa_id: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
    p_fecha: "2026-10-31",
    p_cliente_nombre: "Cliente de prueba",
    p_monto: 125.5,
    p_metodo: "transferencia",
    p_referencia: "REF-001",
    p_concepto: "Pago de factura",
    p_reserva_id: null,
    p_factura_id: "22222222-2222-4222-8222-222222222222",
    p_cotizacion_id: null,
    p_cuenta_bancaria_id: "33333333-3333-4333-8333-333333333333",
    p_emisor_id: "44444444-4444-4444-8444-444444444444",
    p_notas: "Nota",
  });
});

test("reutiliza el UUID para reintentos idénticos y genera otro si cambian los datos", () => {
  const intento = { current: null };
  let secuencia = 0;
  const crearId = () => `pago-${++secuencia}`;

  assert.equal(obtenerPagoIdIntento(intento, { p_monto: 10 }, crearId), "pago-1");
  assert.equal(obtenerPagoIdIntento(intento, { p_monto: 10 }, crearId), "pago-1");
  assert.equal(obtenerPagoIdIntento(intento, { p_monto: 20 }, crearId), "pago-2");
  assert.equal(secuencia, 2);
});

test("acepta creado=true y devuelve el resultado transaccional", async () => {
  const respuesta = {
    creado: true,
    pago_id: pagoId,
    movimiento_id: "55555555-5555-4555-8555-555555555555",
    saldo_factura: 0,
  };
  let llamada;
  const resultado = await registrarPagoRecibido(async (...args) => {
    llamada = args;
    return { data: respuesta };
  }, { p_pago_id: pagoId });

  assert.deepEqual(llamada, ["api_registrar_pago_recibido", { p_pago_id: pagoId }]);
  assert.equal(resultado, respuesta);
});

test("la protección de factura usa el owner confiable y no GUC manipulables", async () => {
  const migration = await readFile(
    new URL("../../sql/migracion_facturas_rpc_segura.sql", import.meta.url),
    "utf8"
  );
  assert.match(migration, /api_registrar_pago_recibido/);
  assert.match(migration, /financial_private\.api_registrar_pago_recibido/);
  assert.match(migration, /public\.api_registrar_pago_recibido/);
  assert.match(migration, /OWNER TO financial_executor/);
  assert.match(migration, /trg_proteger_campos_pago_factura/);
  assert.match(migration, /current_user\s*<>?\s*'financial_executor'/i);
  assert.doesNotMatch(migration, /app\.factura_pago_real|set_config\s*\(|current_setting\s*\(/i);
  assert.match(migration, /FOR UPDATE/);
  assert.match(migration, /v_pago_existente/);
  assert.match(migration, /INSERT INTO public\.pagos_recibidos/);
  assert.match(migration, /INSERT INTO public\.movimientos_bancarios/);
  assert.match(migration, /saldo_pendiente = v_saldo_nuevo/);
  assert.match(migration, /pg_advisory_xact_lock\s*\(\s*hashtext\s*\(\s*p_pago_id::text\s*\)\s*\)/i);
  assert.match(migration, /v_movimiento_count\s*<> 1/i);
  assert.match(migration, /m\.origen_tipo = 'pago_cliente'/i);
  assert.match(migration, /m\.origen_id = p_pago_id/i);
  assert.match(migration, /v_movimiento_empresa IS DISTINCT FROM p_empresa_id/i);
  assert.match(migration, /v_movimiento_monto IS DISTINCT FROM p_monto/i);
  assert.match(migration, /p_monto::text IN \('NaN', 'Infinity', '-Infinity'\)/i);
  assert.doesNotMatch(migration, /'movimiento_id',\s*NULL/i);
  assert.match(migration, /p_metodo IS NULL/i);
  assert.match(migration, /p_fecha IS NULL OR NULLIF\(btrim\(p_cliente_nombre\), ''\) IS NULL/i);
  assert.match(migration, /p_estado IS NULL OR p_estado NOT IN/i);
  assert.match(migration, /v_pago_fecha IS DISTINCT FROM p_fecha/i);
  assert.match(migration, /v_pago_cliente_nombre IS DISTINCT FROM p_cliente_nombre/i);
  assert.match(migration, /v_pago_metodo IS DISTINCT FROM p_metodo/i);
  assert.match(migration, /v_pago_factura IS DISTINCT FROM p_factura_id/i);
  assert.match(migration, /v_movimiento_tipo IS DISTINCT FROM 'ingreso'/i);
  assert.match(migration, /IF NOT FOUND OR v_movimiento_existente IS NULL THEN/i);

  assert.match(migration, /p\.movimiento_bancario_id/i);
  assert.match(migration, /SET movimiento_bancario_id = v_movimiento_existente/i);
  assert.match(migration, /'id', gen_random_uuid\(\)/i);
  assert.match(migration, /'created_at', now\(\)/i);
  assert.match(migration, /pagos_recibidos','movimiento_bancario_id'/i);
  assert.match(migration, /NOLOGIN NOINHERIT NOBYPASSRLS/i);
  assert.match(migration, /c\.activa = true/i);
});

test("acepta creado=false como respuesta idempotente sin duplicar", async () => {
  const respuesta = {
    creado: false,
    pago_id: pagoId,
    movimiento_id: "55555555-5555-4555-8555-555555555555",
    saldo_factura: 0,
  };
  assert.equal(
    await registrarPagoRecibido(async () => ({ data: respuesta }), { p_pago_id: pagoId }),
    respuesta
  );
});

test("propaga errores RPC como errores claros", async () => {
  await assert.rejects(
    registrarPagoRecibido(async () => ({ error: { mensaje: "Saldo insuficiente" } }), { p_pago_id: pagoId }),
    /Saldo insuficiente/
  );
  await assert.rejects(
    registrarPagoRecibido(async () => ({ error: "Fallo HTTP de RPC" }), { p_pago_id: pagoId }),
    /Fallo HTTP de RPC/
  );
  await assert.rejects(
    registrarPagoRecibido(async () => ({ data: { error: { message: "Factura anulada" } } }), { p_pago_id: pagoId }),
    /Factura anulada/
  );
  await assert.rejects(
    registrarPagoRecibido(async () => ({ data: { error: "Cuenta inactiva" } }), { p_pago_id: pagoId }),
    /Cuenta inactiva/
  );
  await assert.rejects(
    registrarPagoRecibido(async () => ({ data: { success: false, message: "Operación rechazada" } }), { p_pago_id: pagoId }),
    /Operación rechazada/
  );
});

test("el flujo de Pagos no hace escrituras REST secundarias", async () => {
  const fuente = await readFile(new URL("../pages/Pagos.jsx", import.meta.url), "utf8");
  assert.doesNotMatch(fuente, /\bdb(?:Ins|Upd|Del)\s*\(/);
});

test("el flujo de Pagos bloquea un segundo envío mientras el primero está activo", async () => {
  const fuente = await readFile(new URL("../pages/Pagos.jsx", import.meta.url), "utf8");
  assert.match(fuente, /if \(savingRef\.current\) return;/);
  assert.match(fuente, /savingRef\.current = true;/);
  assert.match(fuente, /savingRef\.current = false;/);
});

test("rechaza respuestas incompletas o vinculadas a otro identificador", async () => {
  await assert.rejects(
    registrarPagoRecibido(async () => ({ data: { creado: true } }), { p_pago_id: pagoId }),
    /no confirma el pago/
  );
  await assert.rejects(
    registrarPagoRecibido(async () => ({
      data: {
        creado: true,
        pago_id: "99999999-9999-4999-8999-999999999999",
        movimiento_id: "55555555-5555-4555-8555-555555555555",
      },
    }), { p_pago_id: pagoId }),
    /no coincide/
  );
  await assert.rejects(
    registrarPagoRecibido(async () => ({
      data: { creado: true, pago_id: pagoId, movimiento_id: null },
    }), { p_pago_id: pagoId }),
    /no confirma el pago/
  );
  await assert.rejects(
    registrarPagoRecibido(async () => ({
      data: { creado: false, pago_id: pagoId, movimiento_id: "inválido" },
    }), { p_pago_id: pagoId }),
    /identificador válido para el movimiento/
  );
  await assert.rejects(
    registrarPagoRecibido(async () => ({
      data: { creado: true, pago_id: pagoId, movimiento_id: "55555555-5555-4555-8555-555555555555" },
    }), { p_pago_id: "no-es-uuid" }),
    /no coincide/
  );
});
