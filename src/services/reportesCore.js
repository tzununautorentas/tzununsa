const estadosExcluidos = new Set(["anulada", "anulado", "cancelada", "cancelado", "borrador"]);

function sumar(filas, campo) {
  return filas.reduce((total, fila) => {
    const valor = Number(fila?.[campo]);
    return total + (Number.isFinite(valor) ? valor : 0);
  }, 0);
}

export function resumirReportes({ cotizaciones = [], reservas = [], facturas = [] }) {
  const reservasActivas = reservas.filter(fila =>
    !["cancelada", "cancelado", "anulada", "anulado"].includes(String(fila.estado || "").toLowerCase())
  );
  const facturasVigentes = facturas.filter(fila =>
    !estadosExcluidos.has(String(fila.estado || "").toLowerCase())
  );
  const totalesFacturas = facturasVigentes.reduce((totales, fila) => {
    const moneda = String(fila.moneda || "GTQ").toUpperCase();
    totales[moneda] = (totales[moneda] || 0) + (Number.isFinite(Number(fila.total)) ? Number(fila.total) : 0);
    return totales;
  }, {});

  return {
    cantidadCotizaciones: cotizaciones.length,
    totalCotizado: sumar(cotizaciones, "total_gtq"),
    cantidadReservas: reservasActivas.length,
    totalReservas: sumar(reservasActivas, "total_gtq"),
    cantidadFacturas: facturasVigentes.length,
    totalesFacturas,
  };
}
