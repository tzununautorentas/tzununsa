const SUBSECCIONES_LECTURA_ADMIN = new Set([
  "empresa",
  "perfil",
  "impuestos",
  "general",
  "monedas",
  "terminos",
]);

export function puedeEditarConfiguracionEmpresa(esSuperAdmin) {
  return esSuperAdmin === true;
}

export function obtenerSeccionesConfiguracion(secciones, subAdmin, { esSuperAdmin, rolEmpresa }) {
  if (esSuperAdmin === true) {
    return [...secciones, { id: "admin", label: "Administración", icon: "🛡️", sub: subAdmin }];
  }

  const resultado = secciones
    .map((seccion) => ({
      ...seccion,
      sub: seccion.sub.filter((item) => SUBSECCIONES_LECTURA_ADMIN.has(item.id)),
    }))
    .filter((seccion) => seccion.sub.length > 0);

  if (rolEmpresa === "admin") {
    const usuarios = subAdmin.find((item) => item.id === "usuarios");
    if (usuarios) resultado.push({ id: "admin", label: "Administración", icon: "🛡️", sub: [usuarios] });
  }
  return resultado;
}

export function subPanelPermitido(subId, secciones) {
  return secciones.some((seccion) => seccion.sub.some((item) => item.id === subId));
}
