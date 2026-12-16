function extraerError(error) {
  if (typeof error === "string") return error;
  return error?.mensaje || error?.message || "No se pudo completar la operación de factura.";
}

function validarRespuesta(resultado, operacion) {
  if (resultado?.error) {
    throw new Error(extraerError(resultado.error));
  }

  const data = resultado?.data;
  if (!data || typeof data !== "object" || Array.isArray(data)) {
    throw new Error(`La respuesta del servidor no tiene el formato esperado para ${operacion}.`);
  }
  if (data.error || data.ok === false || data.success === false) {
    throw new Error(extraerError(data.error || data));
  }
  return data;
}

export async function guardarFactura(rpc, factura, facturaId = null) {
  const data = validarRespuesta(
    await rpc("api_guardar_factura", {
      p_factura: factura,
      p_factura_id: facturaId,
    }),
    "guardar la factura"
  );
  if (!data.factura_id || typeof data.creado !== "boolean") {
    throw new Error("La respuesta del servidor no confirma la factura guardada.");
  }
  return data;
}

export async function cambiarEstadoFactura(rpc, facturaId, estado) {
  const data = validarRespuesta(
    await rpc("api_cambiar_estado_factura", {
      p_factura_id: facturaId,
      p_estado: estado,
    }),
    "cambiar el estado de la factura"
  );
  if (!data.factura_id || data.estado !== estado) {
    throw new Error("La respuesta del servidor no confirma el estado solicitado.");
  }
  return data;
}
