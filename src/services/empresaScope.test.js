import { test } from "node:test";
import assert from "node:assert/strict";
import { aplicarEmpresaActiva, setEmpresaActivaId } from "./empresaScope.js";

test("fuerza el filtro de empresa activa en consultas de datos", () => {
  const { url } = aplicarEmpresaActiva(
    "https://example.supabase.co/rest/v1/cotizaciones?select=*",
    {},
    "empresa-a"
  );
  assert.equal(new URL(url).searchParams.get("empresa_id"), "eq.empresa-a");
});

test("asigna la empresa activa a nuevas filas y rechaza otra empresa", () => {
  const result = aplicarEmpresaActiva(
    "https://example.supabase.co/rest/v1/cotizaciones",
    { method: "POST", body: JSON.stringify({ numero: "COT-1" }) },
    "empresa-a"
  );
  assert.equal(JSON.parse(result.options.body).empresa_id, "empresa-a");

  assert.throws(
    () => aplicarEmpresaActiva(
      "https://example.supabase.co/rest/v1/cotizaciones",
      { method: "POST", body: JSON.stringify({ empresa_id: "empresa-b" }) },
      "empresa-a"
    ),
    /empresa activa/
  );
});

test("limita actualizaciones y borrados a la empresa activa", () => {
  const updated = aplicarEmpresaActiva(
    "https://example.supabase.co/rest/v1/reservas?id=eq.reserva-1",
    { method: "PATCH", body: JSON.stringify({ estado: "confirmada" }) },
    "empresa-a"
  );
  assert.equal(new URL(updated.url).searchParams.get("empresa_id"), "eq.empresa-a");
  assert.equal(JSON.parse(updated.options.body).empresa_id, "empresa-a");

  const deleted = aplicarEmpresaActiva(
    "https://example.supabase.co/rest/v1/reservas?id=eq.reserva-1",
    { method: "DELETE" },
    "empresa-a"
  );
  assert.equal(new URL(deleted.url).searchParams.get("empresa_id"), "eq.empresa-a");
});

test("impide consultas o escrituras de empresa sin contexto activo", () => {
  setEmpresaActivaId(null);
  assert.throws(
    () => aplicarEmpresaActiva("https://example.supabase.co/rest/v1/clientes"),
    /Selecciona una empresa/
  );
  assert.throws(
    () => aplicarEmpresaActiva(
      "https://example.supabase.co/rest/v1/clientes",
      { method: "POST", body: JSON.stringify({ nombre: "Cliente" }) }
    ),
    /Selecciona una empresa/
  );
});

test("no altera recursos globales ni RPC", () => {
  const url = "https://example.supabase.co/rest/v1/empresas?select=id";
  assert.deepEqual(aplicarEmpresaActiva(url, {}, "empresa-a"), { url, options: {} });
});

test("mantiene solo las cuentas contables globales o de la empresa activa cuando se solicita ese catálogo", () => {
  const { url } = aplicarEmpresaActiva(
    "https://example.supabase.co/rest/v1/cuentas_contables?or=(empresa_id.is.null,empresa_id.eq.empresa-a)",
    {},
    "empresa-a"
  );
  assert.equal(new URL(url).searchParams.has("empresa_id"), false);

  const mismatched = aplicarEmpresaActiva(
    "https://example.supabase.co/rest/v1/cuentas_contables?or=(empresa_id.is.null,empresa_id.eq.empresa-b)",
    {},
    "empresa-a"
  );
  assert.equal(new URL(mismatched.url).searchParams.get("empresa_id"), "eq.empresa-a");
});
