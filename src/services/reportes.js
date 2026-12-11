import { api } from "../config.js";

const PAGE_SIZE = 500;

async function consultarPorEmpresa(tabla, columnas, campoFecha, desde, hasta, empresaId, signal) {
  const params = new URLSearchParams({
    select: columnas,
    order: `${campoFecha}.asc`,
    empresa_id: `eq.${empresaId}`,
  });
  const esTimestamp = campoFecha === "created_at";
  const inicio = esTimestamp ? new Date(`${desde}T00:00:00`).toISOString() : desde;
  const fin = esTimestamp ? new Date(`${hasta}T23:59:59.999`).toISOString() : hasta;
  params.append(campoFecha, `gte.${inicio}`);
  params.append(campoFecha, `lte.${fin}`);

  const filas = [];
  for (let offset = 0; ; offset += PAGE_SIZE) {
    const pagina = await api(`/${tabla}?${params.toString()}`, {
      headers: { Range: `${offset}-${offset + PAGE_SIZE - 1}` },
      signal,
    });
    if (!Array.isArray(pagina)) {
      throw new Error(`La consulta de ${tabla} no devolvió una lista de registros.`);
    }
    filas.push(...pagina);
    if (pagina.length < PAGE_SIZE) return filas;
  }
}

export async function cargarDatosReporte(empresaId, desde, hasta, signal) {
  if (!empresaId) throw new Error("Selecciona una empresa para generar el reporte.");

  const params = new URLSearchParams({
    select: "id,nombre,nit,direccion,logo_url",
    id: `eq.${empresaId}`,
  });
  const [empresas, cotizaciones, reservas, facturas] = await Promise.all([
    api(`/empresas?${params.toString()}`, { signal }),
    consultarPorEmpresa("cotizaciones", "id,created_at,estado,total_gtq", "created_at", desde, hasta, empresaId, signal),
    consultarPorEmpresa("reservas", "id,fecha_inicio,estado,total_gtq", "fecha_inicio", desde, hasta, empresaId, signal),
    consultarPorEmpresa("facturas", "id,fecha,estado,total,moneda", "fecha", desde, hasta, empresaId, signal),
  ]);

  if (!Array.isArray(empresas) || !empresas[0]) {
    throw new Error("No se pudo cargar la identidad de la empresa activa.");
  }

  return {
    empresa: empresas[0],
    cotizaciones,
    reservas,
    facturas,
  };
}
