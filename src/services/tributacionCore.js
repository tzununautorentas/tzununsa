export const REGIMENES_TRIBUTARIOS = Object.freeze({
  GENERAL: Object.freeze({
    label: "12% - Régimen General",
    tasa: 12,
  }),
  PEQUENIO_CONTRIBUYENTE: Object.freeze({
    label: "5% - Pequeño Contribuyente",
    tasa: 5,
  }),
  SIN_IVA: Object.freeze({
    label: "Sin IVA",
    tasa: 0,
  }),
});

export function obtenerTasaImpuesto(regimen) {
  if (!Object.prototype.hasOwnProperty.call(REGIMENES_TRIBUTARIOS, regimen)) return null;
  return REGIMENES_TRIBUTARIOS[regimen].tasa;
}

export function configuracionTributariaValida(regimen, tasaImpuesto) {
  const tasaEsperada = obtenerTasaImpuesto(regimen);
  return tasaEsperada !== null
    && tasaImpuesto !== null
    && tasaImpuesto !== ""
    && Number.isFinite(Number(tasaImpuesto))
    && Number(tasaImpuesto) === tasaEsperada;
}
