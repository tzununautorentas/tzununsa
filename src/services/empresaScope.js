const TABLAS_POR_EMPRESA = new Set([
  "asiento_lineas",
  "asientos_contables",
  "clientes",
  "contratos",
  "cotizaciones",
  "cuentas_bancarias",
  "cuentas_contables",
  "empleados",
  "emisores",
  "facturas",
  "gastos",
  "mantenimiento",
  "mantenimientos",
  "movimientos_bancarios",
  "pagos",
  "pagos_recibidos",
  "proveedores",
  "reservas",
  "servicios",
  "ubicaciones_personalizadas",
  "vehiculos",
]);

let empresaActivaId = null;

export function setEmpresaActivaId(id) {
  empresaActivaId = id ? String(id) : null;
}

function asignarEmpresa(payload, empresaId) {
  const asignar = (fila) => {
    if (!fila || typeof fila !== "object" || Array.isArray(fila)) return fila;
    if (fila.empresa_id && String(fila.empresa_id) !== empresaId) {
      throw new Error("La operación no corresponde a la empresa activa.");
    }
    return { ...fila, empresa_id: empresaId };
  };
  return Array.isArray(payload) ? payload.map(asignar) : asignar(payload);
}

export function aplicarEmpresaActiva(url, options = {}, empresaId = empresaActivaId) {
  const parsedUrl = new URL(url);
  const tabla = parsedUrl.pathname.split("/").pop();
  if (!TABLAS_POR_EMPRESA.has(tabla)) return { url, options };

  const id = empresaId ? String(empresaId) : "";
  if (!id) throw new Error("Selecciona una empresa antes de consultar o modificar sus datos.");

  const filtro = `eq.${id}`;
  const filtrosExistentes = parsedUrl.searchParams.getAll("empresa_id");
  if (filtrosExistentes.some(valor => valor !== filtro)) {
    throw new Error("La consulta no corresponde a la empresa activa.");
  }
  const method = String(options.method || "GET").toUpperCase();
  const catalogoCompartidoAutorizado =
    tabla === "cuentas_contables" &&
    method === "GET" &&
    parsedUrl.searchParams.get("or") === `(empresa_id.is.null,empresa_id.eq.${id})`;
  if (!filtrosExistentes.length && !catalogoCompartidoAutorizado) {
    parsedUrl.searchParams.set("empresa_id", filtro);
  }

  let scopedOptions = options;
  if (["POST", "PATCH", "PUT"].includes(method)) {
    if (typeof options.body !== "string") {
      throw new Error("La operación no incluye datos de empresa válidos.");
    }
    const payload = JSON.parse(options.body);
    scopedOptions = { ...options, body: JSON.stringify(asignarEmpresa(payload, id)) };
  }

  return { url: parsedUrl.toString(), options: scopedOptions };
}
