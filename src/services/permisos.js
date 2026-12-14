export function puedeAccederModulo(permisos, modulo) {
  if (!permisos || typeof permisos !== "object" || Array.isArray(permisos)) return false;
  return permisos.todo === true || permisos[modulo] === true;
}

