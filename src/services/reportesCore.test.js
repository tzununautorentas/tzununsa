import { test } from "node:test";
import assert from "node:assert/strict";
import { resumirReportes } from "./reportesCore.js";

test("resume operaciones sin sumar reservas canceladas ni facturas anuladas", () => {
  const resumen = resumirReportes({
    cotizaciones: [{ total_gtq: "100.50" }, { total_gtq: null }],
    reservas: [
      { estado: "confirmada", total_gtq: "80" },
      { estado: "cancelada", total_gtq: "20" },
    ],
    facturas: [
      { estado: "emitida", total: "50", moneda: "GTQ" },
      { estado: "pagada", total: 12, moneda: "USD" },
      { estado: "anulada", total: 1000, moneda: "GTQ" },
      { estado: "borrador", total: 500, moneda: "GTQ" },
    ],
  });

  assert.deepEqual(resumen, {
    cantidadCotizaciones: 2,
    totalCotizado: 100.5,
    cantidadReservas: 1,
    totalReservas: 80,
    cantidadFacturas: 2,
    totalesFacturas: { GTQ: 50, USD: 12 },
  });
});
