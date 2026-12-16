import React, { useState, useEffect } from 'react';
import { T, S, fmt, api, dbGet, dbIns, dbUpd, dbDel, invokeFuncion, rpc, getMiRolEnEmpresa, mensajeF3D7 } from '../config.js';
import { Spinner, Fld } from '../components/shared.jsx';
import { obtenerSeccionesConfiguracion, puedeEditarConfiguracionEmpresa, subPanelPermitido } from '../services/configuracionPermisos.js';
import { configuracionTributariaValida, obtenerTasaImpuesto, REGIMENES_TRIBUTARIOS } from '../services/tributacionCore.js';

const SECCIONES = [
  { id: "org",      label: "Organización",     icon: "🏢", sub: [
    { id: "empresa",    label: "Empresa" },
    { id: "perfil",     label: "Perfil" },
    { id: "marca",      label: "Personalización" },
    { id: "suscripcion",label: "Suscripción" },
  ]},
  { id: "emisores", label: "Emisores",         icon: "🏦", sub: [
    { id: "emisores",   label: "Entidades que facturan" },
  ]},
  { id: "usuarios", label: "Usuarios y Roles",  icon: "👥", sub: [
    { id: "usuarios",   label: "Usuarios" },
    { id: "roles",      label: "Roles" },
  ]},
  { id: "fiscal",   label: "Impuestos",         icon: "💰", sub: [
    { id: "impuestos",  label: "Impuestos" },
  ]},
  { id: "config",   label: "Configuración",     icon: "⚙️", sub: [
    { id: "general",    label: "General" },
    { id: "monedas",    label: "Monedas" },
    { id: "terminos",   label: "Términos de pago" },
    { id: "recordatorios", label: "Recordatorios" },
  ]},
  { id: "portal",   label: "Portal del Cliente",icon: "🌐", sub: [
    { id: "portal",     label: "Personalización" },
  ]},
  { id: "series",   label: "Series",            icon: "🔢", sub: [
    { id: "series",     label: "Series de números" },
  ]},
  { id: "pdf",      label: "Documentos PDF",    icon: "📄", sub: [
    { id: "pdf",        label: "Configuración" },
    { id: "firma",      label: "Firma de Documentos" },
    { id: "cargos",     label: "Catálogo de Cargos" },
  ]},
  { id: "notif",    label: "Notificaciones",    icon: "🔔", sub: [
    { id: "notif",      label: "Correo electrónico" },
  ]},
];

const ORDEN_PROP = { propio: 0, socio: 1, alquilado: 2 };

function PanelEmpresa({ emp, setEmp, guardarEmp, saving, puedeEditar }) {
  const se = (k, v) => setEmp(p => ({ ...p, [k]: v }));
  const [cuentas, setCuentas] = useState([]);
  useEffect(() => {
    if (!emp?.id) return;
    dbGet("cuentas_bancarias", `&empresa_id=eq.${emp.id}&select=id,banco,numero_cuenta,moneda,titular&order=banco.asc`).then(d => {
      setCuentas(Array.isArray(d) ? d : []);
    });
  }, [emp?.id]);

  const bancoOpc = cuentas.map(c => ({
    v: `${c.banco} - No. ${c.numero_cuenta}${c.moneda ? ` (${c.moneda})` : ""}${c.titular ? ` - Titular: ${c.titular}` : ""}`,
    t: `${c.banco} — ${c.numero_cuenta} (${c.moneda})${c.titular ? " · " + c.titular : ""}`,
  }));

  const FldBanco = ({ label, k }) => {
    const val = emp[k] || "";
    const known = val && bancoOpc.some(o => o.v === val);
    return (
      <Fld label={label}>
        <select style={S.sel} value={val} onChange={e => se(k, e.target.value)} disabled={!puedeEditar}>
          <option value="">— Seleccionar cuenta —</option>
          {val && !known && <option value={val}>{val}</option>}
          {bancoOpc.map(o => <option key={o.v} value={o.v}>{o.t}</option>)}
        </select>
        <div style={{ fontSize: 10, color: T.mut, marginTop: 4 }}>Si tu cuenta no aparece, créala en el módulo Banca.</div>
      </Fld>
    );
  };

  const subirLogo = e => {
    const file = e.target.files?.[0];
    if (!file) return;
    const reader = new FileReader();
    reader.onload = ev => se("logo_url", ev.target.result);
    reader.readAsDataURL(file);
  };
  return (
    <div style={{ display: "grid", gridTemplateColumns: "1.2fr 1fr", gap: 20 }}>
      <div style={S.card}>
        <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 14 }}>Datos de la Empresa</div>
        <div style={{ display: "flex", flexDirection: "column", gap: 11 }}>
          <Fld label="NOMBRE"><input style={S.inp} value={emp.nombre || ""} onChange={e => se("nombre", e.target.value)} placeholder="Nombre legal de la empresa" disabled={!puedeEditar} /></Fld>
          <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 11 }}>
            <Fld label="NIT"><input style={S.inp} value={emp.nit || ""} onChange={e => se("nit", e.target.value)} placeholder="NIT" disabled={!puedeEditar} /></Fld>
            <Fld label="TELÉFONO"><input style={S.inp} value={emp.telefono || ""} onChange={e => se("telefono", e.target.value)} placeholder="+502 0000-0000" disabled={!puedeEditar} /></Fld>
          </div>
          <Fld label="EMAIL"><input style={S.inp} value={emp.email || ""} onChange={e => se("email", e.target.value)} placeholder="contacto@empresa.com" disabled={!puedeEditar} /></Fld>
          <Fld label="DIRECCIÓN"><input style={S.inp} value={emp.direccion || ""} onChange={e => se("direccion", e.target.value)} placeholder="Dirección fiscal o comercial" disabled={!puedeEditar} /></Fld>
          <Fld label="ESLOGAN"><input style={S.inp} value={emp.eslogan || ""} onChange={e => se("eslogan", e.target.value)} placeholder="Servicios de Movilidad Corporativa" disabled={!puedeEditar} /></Fld>
          {puedeEditar ? <button onClick={guardarEmp} disabled={saving} style={{ ...S.btn("primary"), width: "100%" }}>
            {saving ? "Guardando..." : "Guardar cambios"}
          </button> : <div style={{ fontSize: 11, color: T.mut }}>Solo consulta; solo super_admin puede modificar estos datos.</div>}
        </div>
      </div>
      <div style={{ display: "flex", flexDirection: "column", gap: 16 }}>
        <div style={S.card}>
          <div style={{ fontSize: 12, fontWeight: 700, color: T.acc, marginBottom: 12 }}>Logo corporativo</div>
          <div style={{ display: "flex", alignItems: "center", gap: 14 }}>
            {emp.logo_url ? (
              <img src={emp.logo_url} alt="Logo" style={{ width: 80, height: 80, borderRadius: 10, objectFit: "contain", background: T.surf }} />
            ) : (
              <div style={{ width: 80, height: 80, borderRadius: 10, background: T.accDim, display: "flex", alignItems: "center", justifyContent: "center", fontSize: 28, fontWeight: 900, color: T.acc }}>{(emp.nombre || "E").trim().charAt(0).toUpperCase()}</div>
            )}
            {puedeEditar && <label style={{ ...S.btn("primary"), fontSize: 11, cursor: "pointer" }}>
              {emp.logo_url ? "Cambiar logo" : "Subir logo"}
              <input type="file" accept="image/png,image/jpeg" style={{ display: "none" }} onChange={subirLogo} />
            </label>}
            {puedeEditar && emp.logo_url && (
              <button onClick={() => se("logo_url", "")} style={{ ...S.btn("ghost"), fontSize: 11 }}>Eliminar</button>
            )}
          </div>
          <div style={{ fontSize: 10, color: T.mut, marginTop: 6 }}>PNG o JPG. Se mostrará en cotizaciones PDF.</div>
        </div>
        <div style={S.card}>
          <div style={{ fontSize: 12, fontWeight: 700, color: T.acc, marginBottom: 12 }}>Vista previa</div>
          <div style={{ background: T.surf, borderRadius: 10, padding: 16, border: `1px solid ${T.bord}` }}>
            <div style={{ display: "flex", alignItems: "center", gap: 12, marginBottom: 10 }}>
              {emp.logo_url ? (
                <img src={emp.logo_url} alt="Logo" style={{ width: 44, height: 44, borderRadius: 10, objectFit: "contain" }} />
              ) : (
                <div style={{ width: 44, height: 44, borderRadius: 10, background: T.accDim, display: "flex", alignItems: "center", justifyContent: "center", fontSize: 18, fontWeight: 900, color: T.acc }}>{(emp.nombre || "E").trim().charAt(0).toUpperCase()}</div>
              )}
              <div>
                <div style={{ fontSize: 14, fontWeight: 800, color: T.acc }}>{emp.nombre || "Empresa activa"}</div>
                <div style={{ fontSize: 10, color: T.sub }}>{emp.eslogan || "Eslogan no configurado"}</div>
              </div>
            </div>
            <div style={{ fontSize: 11, color: T.sub, lineHeight: 1.8 }}>
              <div>{emp.direccion || "Dirección no configurada"}</div>
              <div>{emp.telefono || "Teléfono no configurado"}</div>
              <div>{emp.email || "Correo no configurado"}</div>
              <div>NIT: {emp.nit || "No configurado"}</div>
            </div>
          </div>
        </div>
        <div style={S.card}>
          <div style={{ fontSize: 12, fontWeight: 700, color: T.acc, marginBottom: 12 }}>Cuentas bancarias a vincular</div>
          <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
            <FldBanco label="CUENTA 1 (cotizaciones Q)" k="banco1" />
            <FldBanco label="CUENTA 2 (cotizaciones Q)" k="banco2" />
            <FldBanco label="CUENTA USD (transferencias SWIFT)" k="banco_usd" />
          </div>
        </div>
        <div style={S.card}>
          <div style={{ fontSize: 12, fontWeight: 700, color: T.acc, marginBottom: 8 }}>Tarifa de limpieza</div>
          <Fld label="MONTO (Q)">
            <input style={S.inp} type="number" step="0.01" value={emp.tarifa_limpieza ?? 75} onChange={e => se("tarifa_limpieza", parseFloat(e.target.value) || 0)} placeholder="75.00" disabled={!puedeEditar} />
          </Fld>
        </div>
      </div>
    </div>
  );
}

function PanelPerfil({ emp, setEmp, guardarEmp, saving, puedeEditar }) {
  const se = (k, v) => setEmp(p => ({ ...p, [k]: v }));
  return (
    <div style={{ maxWidth: 500 }}>
      <div style={S.card}>
        <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 14 }}>Información de contacto</div>
        <div style={{ display: "flex", flexDirection: "column", gap: 11 }}>
          <Fld label="PERSONA DE CONTACTO"><input style={S.inp} value={emp.contacto || ""} onChange={e => se("contacto", e.target.value)} placeholder="Oscar Gálvez" disabled={!puedeEditar} /></Fld>
          <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 11 }}>
            <Fld label="TEL. CONTACTO"><input style={S.inp} value={emp.tel_contacto || ""} onChange={e => se("tel_contacto", e.target.value)} placeholder="+502 0000-0000" disabled={!puedeEditar} /></Fld>
            <Fld label="EMAIL CONTACTO"><input style={S.inp} value={emp.email_contacto || ""} onChange={e => se("email_contacto", e.target.value)} placeholder="oscar@tzununsa.com" disabled={!puedeEditar} /></Fld>
          </div>
          <Fld label="SITIO WEB"><input style={S.inp} value={emp.web || ""} onChange={e => se("web", e.target.value)} placeholder="https://tzununsa.com" disabled={!puedeEditar} /></Fld>
          {puedeEditar && <button onClick={guardarEmp} disabled={saving} style={{ ...S.btn("primary"), width: "100%" }}>
            {saving ? "Guardando..." : "Guardar"}
          </button>}
        </div>
      </div>
    </div>
  );
}

function PanelMarca({ theme, setTheme, showToast }) {
  const colores = [
    { key: "acc", label: "Color principal", desc: "Botones, enlaces, acentos" },
    { key: "sec", label: "Color secundario", desc: "Etiquetas, destacados" },
    { key: "red", label: "Rojo", desc: "Peligro, cancelación" },
    { key: "blue", label: "Azul", desc: "Información, acción" },
    { key: "green", label: "Verde", desc: "Éxito, completado" },
    { key: "purple", label: "Púrpura", desc: "Especial" },
  ];
  const paletas = [
    { l: "Pastel (actual)", c: { acc: "#5EEAD4", sec: "#FCD34D", red: "#FCA5A5", blue: "#93C5FD", green: "#86EFAC", purple: "#C4B5FD" } },
    { l: "Oceano", c: { acc: "#00D4AA", sec: "#F59E0B", red: "#EF4444", blue: "#3B82F6", green: "#22C55E", purple: "#8B5CF6" } },
    { l: "Bosque", c: { acc: "#34D399", sec: "#FBBF24", red: "#F87171", blue: "#60A5FA", green: "#4ADE80", purple: "#A78BFA" } },
    { l: "Atardecer", c: { acc: "#F472B6", sec: "#FB923C", red: "#FB7185", blue: "#67E8F9", green: "#86EFAC", purple: "#C084FC" } },
  ];
  const [activePal, setActivePal] = useState(null);
  return (
    <div style={{ maxWidth: 640 }}>
      <div style={S.card}>
        <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 10 }}>Paletas predefinidas</div>
        <div style={{ display: "flex", gap: 8, flexWrap: "wrap", marginBottom: 16 }}>
          {paletas.map((p, i) => (
            <button key={i} onClick={() => { setActivePal(i); Object.entries(p.c).forEach(([k, v]) => setTheme(k, v)); }}
              style={{
                padding: "8px 14px", borderRadius: 10, cursor: "pointer", fontSize: 11, fontWeight: 600,
                background: activePal === i ? T.accDim : T.surf,
                border: `1px solid ${activePal === i ? T.acc : T.bord}`, color: activePal === i ? T.acc : T.sub,
              }}>
              {p.l}
            </button>
          ))}
        </div>
      </div>
      <div style={S.card}>
        <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 14 }}>Colores personalizados</div>
        <div style={{ display: "flex", flexDirection: "column", gap: 12 }}>
          {colores.map(c => (
            <div key={c.key} style={{ display: "flex", alignItems: "center", gap: 12 }}>
              <input type="color" value={theme[c.key] || "#5EEAD4"}
                onChange={e => setTheme(c.key, e.target.value)}
                style={{ width: 40, height: 40, borderRadius: 8, border: "none", cursor: "pointer", background: "transparent" }} />
              <div style={{ flex: 1 }}>
                <div style={{ fontSize: 12, fontWeight: 600, color: T.txt }}>{c.label}</div>
                <div style={{ fontSize: 10, color: T.mut }}>{c.desc}</div>
              </div>
              <input style={{ ...S.inp, width: 90, fontSize: 11, fontFamily: "monospace" }}
                value={theme[c.key] || ""}
                onChange={e => setTheme(c.key, e.target.value)}
                placeholder="#HEX" />
            </div>
          ))}
        </div>
        <button onClick={() => showToast("Colores guardados en el tema")} style={{ ...S.btn("primary"), marginTop: 16, width: "100%" }}>
          Aplicar colores
        </button>
      </div>
    </div>
  );
}

function PanelSuscripcion({ empId }) {
  return (
    <div style={{ maxWidth: 500 }}>
      <div style={S.card}>
        <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 8 }}>Suscripción</div>
        <div style={{ fontSize: 12, color: T.sub, marginBottom: 16 }}>
          Plan actual: <strong style={{ color: T.green }}>Gratuito</strong>
        </div>
        <div style={{ background: T.surf, borderRadius: 10, padding: 16, border: `1px solid ${T.bord}` }}>
          <div style={{ display: "flex", justifyContent: "space-between", marginBottom: 8, fontSize: 12 }}>
            <span style={{ color: T.sub }}>Empresas</span>
            <span style={{ fontWeight: 600 }}>1 / 1</span>
          </div>
          <div style={{ display: "flex", justifyContent: "space-between", marginBottom: 8, fontSize: 12 }}>
            <span style={{ color: T.sub }}>Usuarios</span>
            <span style={{ fontWeight: 600 }}>Ilimitado</span>
          </div>
          <div style={{ display: "flex", justifyContent: "space-between", fontSize: 12 }}>
            <span style={{ color: T.sub }}>Almacenamiento</span>
            <span style={{ fontWeight: 600 }}>Ilimitado</span>
          </div>
        </div>
      </div>
    </div>
  );
}

const humanRol = (nombre) => {
  if (nombre === "super_admin") return "Super admin";
  if (nombre === "admin") return "Administrador";
  if (nombre === "usuario") return "Usuario";
  return nombre || "—";
};

const badgeStyle = (ok) => ({
  display: "inline-block", padding: "3px 10px", borderRadius: 12, fontSize: 10, fontWeight: 600,
  background: ok ? T.greenDim : T.redDim, color: ok ? T.green : T.red,
});

async function cambiarRolVinculo(usuarioId, empresaId, rolId) {
  return rpc("api_actualizar_vinculo", { p_usuario_id: usuarioId, p_empresa: empresaId, p_rol: rolId });
}
async function cambiarActivoVinculo(usuarioId, empresaId, activo) {
  return rpc("api_actualizar_vinculo", { p_usuario_id: usuarioId, p_empresa: empresaId, p_activo: activo });
}
async function desactivarPerfil(usuarioId) {
  return rpc("api_desactivar_perfil", { p_usuario_id: usuarioId });
}

function SinEmpresa() {
  return (
    <div style={S.card}>
      <div style={{ textAlign: "center", padding: 20, color: T.mut, fontSize: 13 }}>
        No hay empresa activa. Selecciona una empresa para administrar sus usuarios.
      </div>
    </div>
  );
}

function useRoster(empId, showToast) {
  const [filas, setFilas] = useState([]);
  const [cargando, setCargando] = useState(false);
  const cargar = async () => {
    if (!empId) { setFilas([]); return; }
    setCargando(true);
    const { data, error } = await rpc("api_roster_empresa", { p_empresa: empId });
    setCargando(false);
    if (error) { showToast(mensajeF3D7(error), "err"); setFilas([]); return; }
    setFilas(Array.isArray(data) ? data : []);
  };
  useEffect(() => { cargar(); }, [empId]);
  return { filas, cargando, recargar: cargar };
}

function RosterTabla({ filas, roles, esSuperAdmin, empId, showToast, onChanged, userEmail }) {
  const [ocupado, setOcupado] = useState(null);
  const miEmail = (userEmail || "").toLowerCase();

  const opcionesRol = (rolActualId) => {
    const base = esSuperAdmin ? roles : roles.filter(r => r.nombre === "usuario");
    const incluyeActual = base.some(r => Number(r.id) === Number(rolActualId));
    const extra = !incluyeActual ? roles.filter(r => Number(r.id) === Number(rolActualId)) : [];
    return [...base, ...extra];
  };

  const accion = async (u, fn, confirmar) => {
    if (confirmar && !window.confirm(confirmar)) return;
    setOcupado(u.usuario_id);
    const { error } = await fn();
    setOcupado(null);
    if (error) { showToast(mensajeF3D7(error), "err"); return; }
    showToast("Actualizado");
    onChanged && onChanged();
  };

  if (filas.length === 0) {
    return (
      <div style={{ textAlign: "center", padding: 24, color: T.mut, fontSize: 13 }}>
        No hay usuarios vinculados a esta empresa.
      </div>
    );
  }

  return (
    <div style={{ overflowX: "auto" }}>
      <table style={{ width: "100%", borderCollapse: "collapse", minWidth: 640 }}>
        <thead>
          <tr>
            <th style={S.th}>Usuario</th>
            <th style={S.th}>Rol en la empresa</th>
            <th style={S.th}>Perfil</th>
            <th style={S.th}>Vínculo</th>
            <th style={S.th}>Acciones</th>
          </tr>
        </thead>
        <tbody>
          {filas.map(u => {
            const esMiPerfil = miEmail && (u.email || "").toLowerCase() === miEmail;
            const ocupada = ocupado === u.usuario_id;
            return (
              <tr key={u.usuario_id}>
                <td style={S.td}>
                  <div style={{ fontWeight: 600, color: T.txt }}>{u.nombre || "—"}{esMiPerfil ? " (tú)" : ""}</div>
                  <div style={{ fontSize: 11, color: T.sub }}>{u.email || "—"}</div>
                </td>
                <td style={S.td}>
                  <select style={{ ...S.sel, minWidth: 160 }} disabled={ocupada} value={u.rol_id}
                    onChange={e => {
                      const nuevo = Number(e.target.value);
                      if (nuevo === Number(u.rol_id)) return;
                      const nom = (roles.find(r => Number(r.id) === nuevo) || {}).nombre;
                      accion(u, () => cambiarRolVinculo(u.usuario_id, empId, nuevo),
                        `¿Cambiar el rol de ${u.nombre || u.email} a "${humanRol(nom)}"?`);
                    }}>
                    {opcionesRol(u.rol_id).map(r => <option key={r.id} value={r.id}>{humanRol(r.nombre)}</option>)}
                  </select>
                </td>
                <td style={S.td}><span style={badgeStyle(u.activo_usuario)}>{u.activo_usuario ? "Activo" : "Inactivo"}</span></td>
                <td style={S.td}><span style={badgeStyle(u.activo_vinculo)}>{u.activo_vinculo ? "Activo" : "Inactivo"}</span></td>
                <td style={S.td}>
                  <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
                    <button disabled={ocupada}
                      onClick={() => accion(u, () => cambiarActivoVinculo(u.usuario_id, empId, !u.activo_vinculo))}
                      style={{ ...S.btn("ghost"), fontSize: 11, padding: "4px 9px" }}>
                      {u.activo_vinculo ? "Desactivar vínculo" : "Activar vínculo"}
                    </button>
                    {esSuperAdmin && !esMiPerfil && u.activo_usuario && (
                      <button disabled={ocupada}
                        onClick={() => accion(u, () => desactivarPerfil(u.usuario_id),
                          `¿Desactivar el perfil de ${u.nombre || u.email}? Se desactivarán también todos sus vínculos.`)}
                        style={{ ...S.btn("ghost"), fontSize: 11, padding: "4px 9px", color: T.red }}>
                        Desactivar perfil
                      </button>
                    )}
                  </div>
                </td>
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}

function PanelUsuarios({ showToast, empId, esSuperAdmin, userEmail }) {
  const { filas, cargando, recargar } = useRoster(empId, showToast);
  const [roles, setRoles] = useState([]);
  const [form, setForm] = useState(null);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");
  const [credencial, setCredencial] = useState(null);

  useEffect(() => { dbGet("roles", "&order=id.asc").then(d => setRoles(Array.isArray(d) ? d : [])); }, []);

  if (!empId) return <SinEmpresa />;

  const rolDef = roles.find(r => r.nombre === "usuario") || roles[0];
  const abrirForm = (accion) => { setError(""); setCredencial(null); setForm({ accion, email: "", nombre: "", rol_id: rolDef?.id ?? "" }); };
  const sf = (k, v) => setForm(p => ({ ...p, [k]: v }));

  const enviar = async () => {
    setError(""); setCredencial(null);
    const email = (form.email || "").trim();
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) { setError("Correo no válido."); return; }
    const rol_id = parseInt(form.rol_id, 10);
    if (!Number.isInteger(rol_id) || rol_id <= 0) { setError("Selecciona un rol válido."); return; }

    setSaving(true);
    const { data, error: err } = await invokeFuncion("gestion-usuarios", {
      accion: form.accion,
      email,
      nombre: (form.nombre || "").trim() || undefined,
      empresa_id: empId,
      rol_id,
    });
    setSaving(false);

    if (err) { setError(err.mensaje || "No se pudo completar la operación."); return; }
    if (form.accion === "crear_usuario" && data?.password_temporal) {
      setCredencial({ email: data.email || email, password: data.password_temporal });
    } else {
      showToast("Usuario vinculado correctamente");
    }
    setForm(null);
    recargar();
  };

  const copiar = async () => {
    try { await navigator.clipboard.writeText(credencial.password); showToast("Contraseña copiada"); }
    catch { showToast("No se pudo copiar", "err"); }
  };

  return (
    <div style={{ maxWidth: 760, display: "flex", flexDirection: "column", gap: 14 }}>
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
        <div style={{ fontSize: 13, fontWeight: 700 }}>Usuarios de la empresa ({filas.length})</div>
        {esSuperAdmin && !form && (
          <div style={{ display: "flex", gap: 8 }}>
            <button onClick={() => abrirForm("crear_usuario")} style={{ ...S.btn("primary"), fontSize: 11 }}>+ Crear usuario</button>
            <button onClick={() => abrirForm("vincular_existente")} style={{ ...S.btn("ghost"), fontSize: 11 }}>Vincular existente</button>
          </div>
        )}
      </div>

      {credencial && (
        <div style={{ ...S.card, borderColor: T.acc }}>
          <div style={{ fontSize: 12, fontWeight: 700, color: T.acc, marginBottom: 6 }}>Contraseña temporal (se muestra una sola vez)</div>
          <div style={{ fontSize: 11, color: T.sub, marginBottom: 10 }}>Entrega esta contraseña a <strong>{credencial.email}</strong>. No volverá a mostrarse.</div>
          <div style={{ display: "flex", gap: 8, alignItems: "center" }}>
            <code style={{ flex: 1, background: T.surf, borderRadius: 8, padding: "9px 12px", color: T.txt, fontSize: 13, fontFamily: "monospace", border: `1px solid ${T.bord}` }}>{credencial.password}</code>
            <button onClick={copiar} style={{ ...S.btn("primary"), fontSize: 11 }}>Copiar</button>
          </div>
        </div>
      )}

      {form && (
        <div style={S.card}>
          <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 12 }}>
            {form.accion === "crear_usuario" ? "Crear usuario nuevo" : "Vincular usuario existente"}
          </div>
          <div style={{ display: "flex", flexDirection: "column", gap: 11 }}>
            <Fld label="CORREO">
              <input style={S.inp} type="email" value={form.email} onChange={e => sf("email", e.target.value)} placeholder="usuario@dominio.com" />
            </Fld>
            <Fld label="NOMBRE (OPCIONAL)">
              <input style={S.inp} value={form.nombre} onChange={e => sf("nombre", e.target.value)} placeholder={form.accion === "crear_usuario" ? "Nombre (si se omite, se usa el correo)" : "Solo aplica si el perfil aún no existe"} />
            </Fld>
            <Fld label="ROL">
              <select style={S.sel} value={form.rol_id} onChange={e => sf("rol_id", e.target.value)}>
                {roles.map(r => <option key={r.id} value={r.id}>{humanRol(r.nombre)}</option>)}
              </select>
            </Fld>
            {error && <div style={{ fontSize: 12, color: T.red, background: T.redDim, borderRadius: 8, padding: "8px 12px" }}>{error}</div>}
            <div style={{ display: "flex", gap: 8 }}>
              <button onClick={enviar} disabled={saving} style={{ ...S.btn("primary") }}>{saving ? "Procesando..." : "Guardar"}</button>
              <button onClick={() => { setForm(null); setError(""); }} style={{ ...S.btn("ghost") }}>Cancelar</button>
            </div>
            <div style={{ fontSize: 10, color: T.mut }}>Operación ejecutada por la función segura del servidor; disponible solo para el super administrador.</div>
          </div>
        </div>
      )}

      <div style={S.card}>
        {cargando ? <Spinner /> : (
          <RosterTabla filas={filas} roles={roles} esSuperAdmin={esSuperAdmin} empId={empId}
            showToast={showToast} onChanged={recargar} userEmail={userEmail} />
        )}
      </div>
    </div>
  );
}

function PanelEmpresasAdmin({ showToast, onChangeEmpresa, notifyEmpresasCambiaron }) {
  const [empresas, setEmpresas] = useState([]);
  const [form, setForm] = useState(null);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");
  const maxLogoBytes = 1.5 * 1024 * 1024;

  const cargar = async () => {
    const { data, error } = await rpc("api_lista_empresas");
    if (error) { showToast(mensajeF3D7(error), "err"); setEmpresas([]); return; }
    setEmpresas(Array.isArray(data) ? data : []);
  };
  useEffect(() => { cargar(); }, []);

  const sf = (k, v) => setForm(p => ({ ...p, [k]: v }));

  const subirLogo = e => {
    const input = e.currentTarget;
    const file = input.files?.[0];
    if (!file) return;
    if (!["image/png", "image/jpeg"].includes(file.type)) {
      setError("El logo debe ser un archivo PNG o JPG.");
      input.value = "";
      return;
    }
    if (file.size > maxLogoBytes) {
      setError("El logo no puede superar 1.5 MB.");
      input.value = "";
      return;
    }
    const reader = new FileReader();
    reader.onload = ev => {
      if (typeof ev.target?.result !== "string") {
        setError("No se pudo leer el archivo del logo.");
        return;
      }
      sf("logo_url", ev.target.result);
      setError("");
    };
    reader.onerror = () => setError("No se pudo leer el archivo del logo.");
    reader.readAsDataURL(file);
    input.value = "";
  };

  const crear = async () => {
    setError("");
    if (!form.nombre.trim()) { setError("El nombre de la empresa es obligatorio."); return; }
    setSaving(true);
    const { error: err } = await rpc("api_crear_empresa", {
      p_datos: {
        nombre: form.nombre.trim(),
        nit: form.nit.trim() || null,
        direccion: form.direccion.trim() || null,
        telefono: form.telefono.trim() || null,
        email: form.email.trim() || null,
        eslogan: form.eslogan.trim() || null,
        logo_url: form.logo_url || null,
      },
      p_admin_email: form.admin_email.trim() || null,
    });
    setSaving(false);
    if (err) { setError(err.mensaje || "No se pudo crear la empresa."); return; }
    showToast("Empresa creada");
    setForm(null);
    cargar();
    notifyEmpresasCambiaron && notifyEmpresasCambiaron();
  };

  return (
    <div style={{ maxWidth: 720, display: "flex", flexDirection: "column", gap: 14 }}>
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
        <div style={{ fontSize: 13, fontWeight: 700 }}>Empresas ({empresas.length})</div>
        {!form && <button onClick={() => { setError(""); setForm({ nombre: "", nit: "", direccion: "", telefono: "", email: "", eslogan: "", logo_url: "", admin_email: "" }); }} style={{ ...S.btn("primary"), fontSize: 11 }}>+ Nueva empresa</button>}
      </div>

      {form && (
        <div style={S.card}>
          <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 12 }}>Nueva empresa</div>
          <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 11 }}>
            <Fld label="NOMBRE *"><input style={S.inp} value={form.nombre} onChange={e => sf("nombre", e.target.value)} placeholder="Nombre legal de la empresa" /></Fld>
            <Fld label="NIT"><input style={S.inp} value={form.nit} onChange={e => sf("nit", e.target.value)} placeholder="NIT" /></Fld>
            <Fld label="TELÉFONO"><input style={S.inp} value={form.telefono} onChange={e => sf("telefono", e.target.value)} placeholder="+502 0000-0000" /></Fld>
            <Fld label="EMAIL"><input style={S.inp} value={form.email} onChange={e => sf("email", e.target.value)} placeholder="empresa@dominio.com" /></Fld>
            <Fld label="DIRECCIÓN"><input style={S.inp} value={form.direccion} onChange={e => sf("direccion", e.target.value)} placeholder="Dirección fiscal o comercial" /></Fld>
            <Fld label="ESLOGAN"><input style={S.inp} value={form.eslogan} onChange={e => sf("eslogan", e.target.value)} placeholder="Movilidad corporativa" /></Fld>
            <Fld label="ADMIN (CORREO, OPCIONAL)"><input style={S.inp} value={form.admin_email} onChange={e => sf("admin_email", e.target.value)} placeholder="admin@dominio.com" /></Fld>
          </div>
          <div style={{ marginTop: 12, padding: 12, border: `1px solid ${T.bord}`, borderRadius: 10 }}>
            <div style={{ fontSize: 11, fontWeight: 700, color: T.acc, marginBottom: 8 }}>LOGO (PNG O JPG, MÁX. 1.5 MB)</div>
            <div style={{ display: "flex", alignItems: "center", gap: 12 }}>
              {form.logo_url ? (
                <img src={form.logo_url} alt="Vista previa del logo" style={{ width: 72, height: 72, objectFit: "contain", borderRadius: 8, background: T.surf }} />
              ) : (
                <div style={{ width: 72, height: 72, display: "flex", alignItems: "center", justifyContent: "center", borderRadius: 8, background: T.accDim, color: T.acc, fontSize: 24, fontWeight: 800 }}>
                  {(form.nombre || "E").trim().charAt(0).toUpperCase()}
                </div>
              )}
              <label style={{ ...S.btn("primary"), fontSize: 11, cursor: "pointer" }}>
                {form.logo_url ? "Cambiar logo" : "Subir logo"}
                <input type="file" accept="image/png,image/jpeg" style={{ display: "none" }} onChange={subirLogo} />
              </label>
              {form.logo_url && (
                <button type="button" onClick={() => { sf("logo_url", ""); setError(""); }}
                  style={{ ...S.btn("ghost"), fontSize: 11 }}>Quitar logo</button>
              )}
            </div>
          </div>
          {error && <div style={{ fontSize: 11, color: T.red, marginTop: 10 }}>{error}</div>}
          <div style={{ display: "flex", gap: 8, marginTop: 14 }}>
            <button onClick={crear} disabled={saving} style={{ ...S.btn("primary") }}>{saving ? "Creando..." : "Crear empresa"}</button>
            <button onClick={() => { setForm(null); setError(""); }} style={{ ...S.btn("ghost") }}>Cancelar</button>
          </div>
          <div style={{ fontSize: 10, color: T.mut, marginTop: 8 }}>
            Si indicas un correo de admin, debe pertenecer a un perfil ya existente; de lo contrario créalo primero desde Usuarios.
          </div>
        </div>
      )}

      <div style={S.card}>
        {empresas.length === 0 ? (
          <div style={{ textAlign: "center", padding: 24, color: T.mut, fontSize: 13 }}>No hay empresas registradas.</div>
        ) : (
          <div style={{ overflowX: "auto" }}>
            <table style={{ width: "100%", borderCollapse: "collapse", minWidth: 560 }}>
              <thead>
                <tr>
                  <th style={S.th}>Empresa</th>
                  <th style={S.th}>NIT</th>
                  <th style={S.th}>Contacto</th>
                  <th style={S.th}>Usuarios</th>
                  <th style={S.th}>Acción</th>
                </tr>
              </thead>
              <tbody>
                {empresas.map(e => (
                  <tr key={e.id}>
                    <td style={{ ...S.td, fontWeight: 600, color: T.acc }}>{e.nombre}</td>
                    <td style={S.td}>{e.nit || "—"}</td>
                    <td style={S.td}>{e.email || e.telefono || "—"}</td>
                    <td style={S.td}>{e.usuarios ?? "—"}</td>
                    <td style={S.td}>
                      <button onClick={() => onChangeEmpresa && onChangeEmpresa({ id: e.id, nombre: e.nombre })}
                        style={{ ...S.btn("ghost"), fontSize: 11, padding: "4px 9px" }}>
                        Usar esta empresa
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
}

function PanelVinculos({ showToast, esSuperAdmin, userEmail }) {
  const [empresas, setEmpresas] = useState([]);
  const [empSel, setEmpSel] = useState("");
  const [roles, setRoles] = useState([]);
  const { filas, cargando, recargar } = useRoster(empSel, showToast);

  useEffect(() => {
    rpc("api_lista_empresas").then(({ data, error }) => {
      if (error) { showToast(mensajeF3D7(error), "err"); return; }
      setEmpresas(Array.isArray(data) ? data : []);
    });
    dbGet("roles", "&order=id.asc").then(d => setRoles(Array.isArray(d) ? d : []));
  }, []);

  return (
    <div style={{ maxWidth: 760, display: "flex", flexDirection: "column", gap: 14 }}>
      <div style={S.card}>
        <Fld label="EMPRESA">
          <select style={S.sel} value={empSel} onChange={e => setEmpSel(e.target.value)}>
            <option value="">— Seleccionar empresa —</option>
            {empresas.map(e => <option key={e.id} value={e.id}>{e.nombre}</option>)}
          </select>
        </Fld>
      </div>
      <div style={S.card}>
        {!empSel ? (
          <div style={{ textAlign: "center", padding: 24, color: T.mut, fontSize: 13 }}>Selecciona una empresa para ver y gestionar sus vínculos.</div>
        ) : cargando ? <Spinner /> : (
          <RosterTabla filas={filas} roles={roles} esSuperAdmin={esSuperAdmin} empId={empSel}
            showToast={showToast} onChanged={recargar} userEmail={userEmail} />
        )}
      </div>
    </div>
  );
}

function PanelBitacora({ showToast }) {
  const [filas, setFilas] = useState([]);
  const [cargando, setCargando] = useState(true);

  useEffect(() => {
    rpc("api_bitacora").then(({ data, error }) => {
      setCargando(false);
      if (error) { showToast(mensajeF3D7(error), "err"); return; }
      setFilas(Array.isArray(data) ? data : []);
    });
  }, []);

  if (cargando) return <Spinner />;
  return (
    <div style={S.card}>
      <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 12 }}>Bitácora de gestión</div>
      {filas.length === 0 ? (
        <div style={{ textAlign: "center", padding: 24, color: T.mut, fontSize: 13 }}>Sin registros.</div>
      ) : (
        <div style={{ overflowX: "auto" }}>
          <table style={{ width: "100%", borderCollapse: "collapse", minWidth: 640 }}>
            <thead>
              <tr>
                <th style={S.th}>Fecha</th>
                <th style={S.th}>Actor</th>
                <th style={S.th}>Acción</th>
                <th style={S.th}>Entidad</th>
                <th style={S.th}>Detalle</th>
              </tr>
            </thead>
            <tbody>
              {filas.map(r => (
                <tr key={r.id}>
                  <td style={S.td}>{r.creada ? new Date(r.creada).toLocaleString("es-GT") : "—"}</td>
                  <td style={S.td}>{r.actor_email || "—"}</td>
                  <td style={S.td}>{r.accion || "—"}</td>
                  <td style={S.td}>{r.entidad || "—"}{r.entidad_id ? ` #${r.entidad_id}` : ""}</td>
                  <td style={{ ...S.td, fontFamily: "monospace", fontSize: 11, color: T.sub }}>{r.detalle ? JSON.stringify(r.detalle) : "—"}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
}

function PanelRoles({ showToast }) {
  const [roles, setRoles] = useState([]);
  useEffect(() => { dbGet("roles", "&order=id.asc").then(d => setRoles(Array.isArray(d) ? d : [])); }, []);
  return (
    <div style={{ maxWidth: 700 }}>
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", marginBottom: 14 }}>
        <div style={{ fontSize: 13, fontWeight: 700 }}>Roles y permisos</div>
      </div>
      <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
        {roles.length === 0 ? (
          <div style={S.card}>
            <div style={{ textAlign: "center", padding: 24, color: T.mut, fontSize: 13 }}>No hay roles configurados.</div>
          </div>
        ) : roles.map(r => (
          <div key={r.id} style={S.card}>
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", marginBottom: 10 }}>
              <div>
                <div style={{ fontSize: 14, fontWeight: 700, color: T.acc }}>{r.nombre === "super_admin" ? "🔒 Super Admin" : r.nombre === "admin" ? "👤 Admin" : "👤 Usuario"}</div>
                <div style={{ fontSize: 11, color: T.sub }}>{r.descripcion}</div>
              </div>
              {r.nombre === "super_admin" && <span style={{ padding: "3px 10px", borderRadius: 12, fontSize: 10, fontWeight: 600, background: T.accDim, color: T.acc }}>Acceso total</span>}
            </div>
            {r.permisos && typeof r.permisos === 'object' && (
              <div style={{ display: "flex", flexWrap: "wrap", gap: 6 }}>
                {Object.entries(r.permisos).map(([k, v]) => (
                  <span key={k} style={{ padding: "3px 10px", borderRadius: 12, fontSize: 10, fontWeight: 600, background: v ? T.greenDim : T.redDim, color: v ? T.green : T.red }}>
                    {k} · {v ? "✓" : "✗"}
                  </span>
                ))}
              </div>
            )}
          </div>
        ))}
      </div>
    </div>
  );
}

function PanelImpuestos({ empId, showToast, puedeEditarImpuestos }) {
  const [fiscal, setFiscal] = useState(null);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");
  const [reload, setReload] = useState(0);

  useEffect(() => {
    let vigente = true;
    setFiscal(null);
    setError("");
    if (!empId) {
      setLoading(false);
      return () => { vigente = false; };
    }

    setLoading(true);
    api(`/empresas?select=id,regimen_tributario,tasa_impuesto,tasa_iva,tasa_cambio,tasa_eur&id=eq.${encodeURIComponent(empId)}&limit=1`)
      .then(filas => {
        const empresa = Array.isArray(filas) ? filas[0] : null;
        if (!empresa || String(empresa.id) !== String(empId)) {
          throw new Error("No se encontró la empresa activa autorizada.");
        }
        if (!vigente) return;
        const regimenTributario = empresa.regimen_tributario ?? "";
        const tasaImpuestoGuardada = empresa.tasa_impuesto == null ? "" : String(empresa.tasa_impuesto);
        const tasaImpuestoInicial = tasaImpuestoGuardada !== ""
          ? tasaImpuestoGuardada
          : obtenerTasaImpuesto(regimenTributario);
        setFiscal({
          empresaId: String(empresa.id),
          regimenTributario,
          tasaImpuesto: tasaImpuestoInicial == null ? "" : String(tasaImpuestoInicial),
          tasaIva: empresa.tasa_iva == null ? "" : String(empresa.tasa_iva),
          tasaCambio: empresa.tasa_cambio == null ? "" : String(empresa.tasa_cambio),
          tasaEur: empresa.tasa_eur == null ? "" : String(empresa.tasa_eur),
        });
      })
      .catch(err => {
        if (vigente) setError(`No se pudo cargar la configuración tributaria: ${err.message}`);
      })
      .finally(() => {
        if (vigente) setLoading(false);
      });

    return () => { vigente = false; };
  }, [empId, reload]);

  const cambiarCampo = (campo, valor) => {
    setFiscal(actual => actual?.empresaId === String(empId)
      ? { ...actual, [campo]: valor }
      : actual);
    setError("");
  };

  const cambiarRegimen = e => {
    const regimenTributario = e.target.value;
    const tasaImpuesto = obtenerTasaImpuesto(regimenTributario);
    setFiscal(actual => actual?.empresaId === String(empId)
      ? { ...actual, regimenTributario, tasaImpuesto: tasaImpuesto == null ? "" : String(tasaImpuesto) }
      : actual);
    setError("");
  };

  const guardar = async () => {
    if (!puedeEditarImpuestos || !empId || fiscal?.empresaId !== String(empId)) return;
    const tasaImpuesto = obtenerTasaImpuesto(fiscal.regimenTributario);
    if (!configuracionTributariaValida(fiscal.regimenTributario, fiscal.tasaImpuesto)) {
      setError("Selecciona un régimen tributario válido y su tasa correspondiente.");
      return;
    }
    const tasaIva = Number(fiscal.tasaIva);
    if (![0, 5, 12].includes(tasaIva)) {
      setError("Selecciona una tasa comercial compatible con la configuración histórica.");
      return;
    }
    const tasaCambio = Number(fiscal.tasaCambio);
    if (!Number.isFinite(tasaCambio) || tasaCambio <= 0) {
      setError("La tasa de cambio debe ser mayor que cero.");
      return;
    }
    const tasaEur = Number(fiscal.tasaEur);
    if (!Number.isFinite(tasaEur) || tasaEur <= 0) {
      setError("La tasa EUR debe ser mayor que cero.");
      return;
    }

    setSaving(true);
    setError("");
    try {
      const filas = await api(`/empresas?id=eq.${encodeURIComponent(empId)}`, {
        method: "PATCH",
        extraHeaders: { Prefer: "return=representation" },
        body: JSON.stringify({
          regimen_tributario: fiscal.regimenTributario,
          tasa_impuesto: tasaImpuesto,
          tasa_iva: tasaIva,
          tasa_cambio: tasaCambio,
          tasa_eur: tasaEur,
        }),
      });
      const actualizada = Array.isArray(filas) ? filas[0] : null;
      if (!actualizada || String(actualizada.id) !== String(empId)) {
        throw new Error("La empresa activa no fue actualizada; verifica el acceso y los permisos.");
      }
      showToast("Configuración fiscal guardada");
    } catch (err) {
      setError(`No se pudo guardar la configuración fiscal: ${err.message}`);
    } finally {
      setSaving(false);
    }
  };

  if (!empId) {
    return <div style={S.card}>Selecciona una empresa activa para consultar su configuración tributaria.</div>;
  }
  if (loading || (!error && fiscal?.empresaId !== String(empId))) return <Spinner />;
  if (error && !fiscal) {
    return (
      <div style={{ ...S.card, maxWidth: 640 }}>
        <div style={{ color: T.red, fontSize: 12, marginBottom: 10 }}>{error}</div>
        <button onClick={() => setReload(value => value + 1)} style={S.btn("ghost")}>Reintentar</button>
      </div>
    );
  }
  if (!fiscal || fiscal.empresaId !== String(empId)) return <Spinner />;

  const regimenSeleccionado = Object.prototype.hasOwnProperty.call(REGIMENES_TRIBUTARIOS, fiscal.regimenTributario)
    ? REGIMENES_TRIBUTARIOS[fiscal.regimenTributario]
    : null;
  const tasaConsistente = configuracionTributariaValida(fiscal.regimenTributario, fiscal.tasaImpuesto);

  return (
    <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 16, maxWidth: 760 }}>
      <div style={S.card}>
        <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 14 }}>Tasa de Cambio</div>
        <label style={S.lbl}>GTQ por 1 USD</label>
        <input style={{ ...S.inp, fontSize: 20, fontWeight: 700, color: T.acc }}
          type="number" step="0.01" min="0.01" value={fiscal.tasaCambio}
          onChange={e => cambiarCampo("tasaCambio", e.target.value)} disabled={!puedeEditarImpuestos || saving} />
        <div style={{ display: "flex", justifyContent: "space-between", marginTop: 10, padding: "10px 14px", background: T.surf, borderRadius: 9, fontSize: 14 }}>
          <span style={{ color: T.sub }}>1 USD =</span>
          <span style={{ fontWeight: 800, color: T.acc }}>Q {fmt(Number(fiscal.tasaCambio) || 0)}</span>
        </div>
        <label style={{ ...S.lbl, marginTop: 12 }}>GTQ por 1 EUR</label>
        <input style={{ ...S.inp, fontSize: 20, fontWeight: 700, color: T.acc }}
          type="number" step="0.01" min="0.01" value={fiscal.tasaEur}
          onChange={e => cambiarCampo("tasaEur", e.target.value)} disabled={!puedeEditarImpuestos || saving} />
      </div>
      <div style={S.card}>
        <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 14 }}>Régimen Tributario Real</div>
        <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          <label style={S.lbl}>RÉGIMEN</label>
          <select style={S.sel} value={fiscal.regimenTributario} onChange={cambiarRegimen} disabled={!puedeEditarImpuestos || saving}>
            <option value="">— Seleccionar régimen —</option>
            {Object.entries(REGIMENES_TRIBUTARIOS).map(([valor, regimen]) => (
              <option key={valor} value={valor}>{regimen.label}</option>
            ))}
            {fiscal.regimenTributario && !regimenSeleccionado && (
              <option value={fiscal.regimenTributario} disabled>Valor no reconocido: {fiscal.regimenTributario}</option>
            )}
          </select>
          <label style={{ ...S.lbl, marginTop: 6 }}>TASA DEL RÉGIMEN</label>
          <div style={{ fontSize: 20, fontWeight: 800, color: T.acc }}>
            {tasaConsistente
              ? fiscal.regimenTributario === "SIN_IVA" ? "Sin IVA (0%)" : `${fiscal.tasaImpuesto}%`
              : "Sin configurar"}
          </div>
          {!tasaConsistente && (fiscal.regimenTributario || fiscal.tasaImpuesto !== "") && (
            <div style={{ fontSize: 11, color: T.red }}>
              La configuración guardada está incompleta o la tasa no corresponde al régimen.
              Selecciona el régimen correcto para establecer su tasa.
            </div>
          )}
        </div>
      </div>
      <div style={S.card}>
        <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 8 }}>Porcentaje comercial compatible</div>
        <div style={{ fontSize: 11, color: T.mut, marginBottom: 12 }}>
          Se conserva `tasa_iva` para compatibilidad. Este porcentaje es independiente del régimen tributario y no modifica cotizaciones existentes.
        </div>
        <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          {[
            { valor: 12, etiqueta: "12% - General" },
            { valor: 5, etiqueta: "5% - Pequeño Contribuyente" },
            { valor: 0, etiqueta: "Sin IVA" },
          ].map(opcion => (
            <button key={opcion.valor} onClick={() => cambiarCampo("tasaIva", String(opcion.valor))}
              disabled={!puedeEditarImpuestos || saving}
              style={{ ...S.btn(Number(fiscal.tasaIva) === opcion.valor ? "primary" : "ghost"), textAlign: "left", justifyContent: "flex-start" }}>
              {opcion.etiqueta}
            </button>
          ))}
        </div>
      </div>
      {error && <div style={{ gridColumn: "span 2", fontSize: 11, color: T.red }}>{error}</div>}
      {!puedeEditarImpuestos && <div style={{ gridColumn: "span 2", fontSize: 11, color: T.mut }}>Configuración fiscal en modo consulta.</div>}
      {puedeEditarImpuestos && <div style={{ gridColumn: "span 2" }}>
        <button onClick={guardar} disabled={saving} style={{ ...S.btn("primary"), width: "100%" }}>
          {saving ? "Guardando..." : "Guardar configuración fiscal"}
        </button>
      </div>}
    </div>
  );
}

function PanelGeneral({ empId, showToast, puedeEditar }) {
  const [moneda, setMoneda] = useState("GTQ");
  const [pagoDef, setPagoDef] = useState("efectivo");
  useEffect(() => {
    dbGet("empresas", `&select=id&id=eq.${empId}`).then(d => {
      if (d?.[0]) {
        if (d[0].moneda_def) setMoneda(d[0].moneda_def);
        if (d[0].pago_def) setPagoDef(d[0].pago_def);
      }
    });
  }, [empId]);
  const guardar = async () => {
    if (!puedeEditar) return;
    await dbUpd("empresas", empId, { moneda_def: moneda, pago_def: pagoDef });
    showToast("Configuración general guardada");
  };
  return (
    <div style={{ maxWidth: 500 }}>
      <div style={S.card}>
        <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 14 }}>Configuración general</div>
        <div style={{ display: "flex", flexDirection: "column", gap: 11 }}>
          <Fld label="MONEDA PREDETERMINADA">
            <select style={S.sel} value={moneda} onChange={e => setMoneda(e.target.value)} disabled={!puedeEditar}>
              <option value="GTQ">GTQ — Quetzal Guatemalteco</option>
              <option value="USD">USD — Dólar Americano</option>
            </select>
          </Fld>
          <Fld label="MÉTODO DE PAGO PREDETERMINADO">
            <select style={S.sel} value={pagoDef} onChange={e => setPagoDef(e.target.value)} disabled={!puedeEditar}>
              <option value="efectivo">Efectivo / Transferencia</option>
              <option value="tarjeta">Tarjeta Crédito/Débito</option>
              <option value="mixto">Mixto</option>
            </select>
          </Fld>
          {puedeEditar ? <button onClick={guardar} style={{ ...S.btn("primary"), width: "100%" }}>Guardar</button> : <div style={{ fontSize: 11, color: T.mut }}>Configuración general en modo consulta.</div>}
        </div>
      </div>
    </div>
  );
}

function PanelMonedas() {
  return (
    <div style={S.card}>
      <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 14 }}>Monedas soportadas</div>
      <table style={{ width: "100%", borderCollapse: "collapse" }}>
        <thead>
          <tr>
            {["Código", "Nombre", "Símbolo", "Tasa (a GTQ)"].map(h => <th key={h} style={S.th}>{h}</th>)}
          </tr>
        </thead>
        <tbody>
          {[
            { c: "GTQ", n: "Quetzal Guatemalteco", s: "Q", t: "1.00" },
            { c: "USD", n: "Dólar Americano", s: "$", t: "7.70" },
          ].map(m => (
            <tr key={m.c}>
              <td style={{ ...S.td, fontWeight: 700, color: T.acc }}>{m.c}</td>
              <td style={S.td}>{m.n}</td>
              <td style={S.td}>{m.s}</td>
              <td style={S.td}>{m.t}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

function PanelTerminos({ empId, showToast, puedeEditar }) {
  const [seleccion, setSeleccion] = useState("50% anticipo");
  useEffect(() => {
    dbGet("empresas", `&select=termino_pago_def&id=eq.${empId}`).then(d => {
      if (d?.[0]?.termino_pago_def) setSeleccion(d[0].termino_pago_def);
    });
  }, [empId]);
  const guardar = async (v) => {
    if (!puedeEditar) return;
    setSeleccion(v);
    await dbUpd("empresas", empId, { termino_pago_def: v });
    showToast("Término de pago actualizado: " + v);
  };
  const OPCIONES = ["Contado", "7 días", "15 días", "30 días", "50% anticipo", "75% anticipo"];
  return (
    <div style={S.card}>
      <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 10 }}>Términos de pago</div>
      <div style={{ fontSize: 12, color: T.sub, marginBottom: 14 }}>Seleccioná el plazo por defecto para cotizaciones y facturas.</div>
      <div style={{ display: "flex", flexWrap: "wrap", gap: 8 }}>
        {OPCIONES.map(t => (
          <button key={t} onClick={() => guardar(t)} disabled={!puedeEditar}
            style={{
              padding: "6px 14px", borderRadius: 20, fontSize: 11, fontWeight: 600, cursor: "pointer",
              background: seleccion === t ? T.accDim : T.surf,
              border: `1px solid ${seleccion === t ? T.acc : T.bord}`,
              color: seleccion === t ? T.acc : T.sub,
            }}>
            {t} {seleccion === t ? "✓" : ""}
          </button>
        ))}
      </div>
      <div style={{ marginTop: 12, fontSize: 11, color: T.mut }}>Predeterminado: <strong>{seleccion}</strong></div>
    </div>
  );
}

function PanelRecordatorios() {
  return (
    <div style={S.card}>
      <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 10 }}>Recordatorios automáticos</div>
      <div style={{ fontSize: 12, color: T.sub, marginBottom: 14 }}>Configura los recordatorios para eventos importantes.</div>
      <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
        {[
          { l: "Recordar vencimiento de seguro", v: "30 días antes" },
          { l: "Recordar mantenimiento por km", v: "Al alcanzar límite" },
          { l: "Recordar saldos pendientes", v: "Al vencerse" },
          { l: "Recordar cotizaciones sin respuesta", v: "3 días después" },
        ].map(r => (
          <div key={r.l} style={{ display: "flex", justifyContent: "space-between", alignItems: "center", padding: "8px 12px", background: T.surf, borderRadius: 8 }}>
            <span style={{ fontSize: 12, color: T.txt }}>{r.l}</span>
            <span style={{ fontSize: 11, color: T.acc }}>{r.v}</span>
          </div>
        ))}
      </div>
    </div>
  );
}

function PanelPortal() {
  return (
    <div style={S.card}>
      <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 8 }}>Portal del Cliente</div>
      <div style={{ fontSize: 12, color: T.sub }}>
        Portal del cliente disponible próximamente. Los clientes podrán ver sus cotizaciones, reservas y facturas en línea.
      </div>
    </div>
  );
}

function PanelSeries({ empId, showToast }) {
  const [series, setSeries] = useState({ cotizaciones: "", reservas: "", facturas: "" });
  const [loading, setLoading] = useState(true);
  useEffect(() => {
    if (!empId) return;
    dbGet("empresas", `&select=ultima_cotizacion,ultima_reserva,ultima_factura&id=eq.${empId}`).then(d => {
      if (d?.[0]) setSeries({
        cotizaciones: d[0].ultima_cotizacion || "COT-000000",
        reservas: d[0].ultima_reserva || "RES-000000",
        facturas: d[0].ultima_factura || "FEL-000000",
      });
      setLoading(false);
    });
  }, [empId]);
  const guardar = async (k, v) => {
    const campo = k === 'cotizaciones' ? 'ultima_cotizacion' : k === 'reservas' ? 'ultima_reserva' : 'ultima_factura';
    setSeries(p => ({ ...p, [k]: v }));
    await dbUpd("empresas", empId, { [campo]: v });
    showToast(`Serie ${k} actualizada`);
  };
  if (loading) return <Spinner />;
  return (
    <div style={{ maxWidth: 600 }}>
      <div style={S.card}>
        <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 10 }}>Series de números de transacción</div>
        <div style={{ fontSize: 11, color: T.mut, marginBottom: 14 }}>
          Editá el último número usado. El sistema generará el siguiente automáticamente.
          <br/>Ej: si ponés <strong>COT-000050</strong>, la próxima cotización será <strong>COT-000051</strong>.
        </div>
        <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
          {Object.entries(series).map(([k, v]) => (
            <div key={k} style={{ display: "flex", alignItems: "center", gap: 12 }}>
              <span style={{ fontSize: 13, fontWeight: 600, color: T.txt, minWidth: 110, textTransform: "capitalize" }}>{k}</span>
              <input style={{ ...S.inp, fontFamily: "monospace", fontWeight: 700, flex: 1 }}
                value={v} onChange={e => setSeries(p => ({ ...p, [k]: e.target.value }))}
                placeholder={k === 'cotizaciones' ? "COT-000000" : k === 'reservas' ? "RES-000000" : "FEL-000000"} />
              <button onClick={() => guardar(k, v)} style={{ ...S.btn("primary"), padding: "6px 12px", fontSize: 11 }}>Guardar</button>
            </div>
          ))}
        </div>
        <div style={{ marginTop: 14, fontSize: 11, color: T.mut, background: T.surf, borderRadius: 8, padding: "10px 14px" }}>
          El número se incrementa automáticamente con cada cotización, reserva o factura nueva.
        </div>
      </div>
    </div>
  );
}

function PanelPDF({ emp, setEmp }) {
  const se = (k, v) => setEmp(p => ({ ...p, [k]: v }));
  return (
    <div style={{ maxWidth: 600 }}>
      <div style={S.card}>
        <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 14 }}>Configuración de documentos PDF</div>
        <div style={{ display: "flex", flexDirection: "column", gap: 11 }}>
          <Fld label="NOTA DE CIERRE"><input style={S.inp} value={emp.nota_pie || ""} onChange={e => se("nota_pie", e.target.value)} placeholder="Muchas gracias por su preferencia." /></Fld>
          <Fld label="FRASE INSTITUCIONAL (FOOTER)"><input style={S.inp} value={emp.titulo_footer || ""} onChange={e => se("titulo_footer", e.target.value)} placeholder="Conduciendo confianza, llegando más lejos." /></Fld>
          <Fld label="MENSAJE DE CIERRE CORPORATIVO">
            <textarea style={{ ...S.inp, minHeight: 60, resize: "vertical" }} value={emp.cierre_corporativo || ""}
              onChange={e => se("cierre_corporativo", e.target.value)}
              placeholder="Escribe el mensaje comercial que se mostrará en los documentos de esta empresa." />
          </Fld>
          <div style={{ background: T.surf, borderRadius: 10, padding: 12, fontSize: 11, color: T.sub, border: `1px solid ${T.bord}` }}>
            <div style={{ fontWeight: 700, color: T.acc, marginBottom: 4 }}>Vista previa del cierre en PDF:</div>
            <div style={{ fontStyle: "italic" }}>"{emp.nota_pie || "Muchas gracias por su preferencia."}"</div>
            <div style={{ marginTop: 6, color: T.mut, fontSize: 10 }}>— {emp.titulo_footer || "Conduciendo confianza, llegando más lejos."}</div>
          </div>
        </div>
      </div>
    </div>
  );
}

function PanelFirmaDigital({ emp, setEmp }) {
  const se = (k, v) => setEmp(p => ({ ...p, [k]: v }));
  const catalogo = Array.isArray(emp.cargo_catalogo) ? emp.cargo_catalogo : [];
  const subirFirma = e => {
    const file = e.target.files?.[0];
    if (!file) return;
    const reader = new FileReader();
    reader.onload = ev => se("firma_digital", ev.target.result);
    reader.readAsDataURL(file);
  };
  return (
    <div style={{ maxWidth: 600 }}>
      <div style={S.card}>
        <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 14 }}>Firma de Documentos</div>
        <div style={{ fontSize: 11, color: T.mut, marginBottom: 14 }}>
          Esta información aparecerá al pie de las cotizaciones y documentos PDF.
        </div>
        <div style={{ display: "flex", flexDirection: "column", gap: 11 }}>
          <Fld label="NOMBRE DEL FIRMANTE"><input style={S.inp} value={emp.firmante || ""} onChange={e => se("firmante", e.target.value)} placeholder="Oscar Gálvez" /></Fld>
          <Fld label="CARGO">
            <div style={{ display: "flex", gap: 8 }}>
              <select style={{ ...S.sel, flex: 1 }} value={emp.cargo_firmante || ""}
                onChange={e => se("cargo_firmante", e.target.value)}>
                <option value="">Seleccionar cargo...</option>
                {catalogo.map((c, i) => <option key={i} value={c}>{c}</option>)}
                <option value="__otro__">Otro (escribir abajo)</option>
              </select>
              {emp.cargo_firmante === "__otro__" && (
                <input style={{ ...S.inp, flex: 1 }} value={emp.cargo_firmante_custom || ""}
                  onChange={e => se("cargo_firmante_custom", e.target.value)} placeholder="Escribir cargo personalizado" />
              )}
            </div>
          </Fld>
          <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 11 }}>
            <Fld label="TELÉFONO"><input style={S.inp} value={emp.tel_firmante || ""} onChange={e => se("tel_firmante", e.target.value)} placeholder="+502 0000-0000" /></Fld>
            <Fld label="CORREO"><input style={S.inp} value={emp.email_contacto || emp.email || ""} onChange={e => se("email_contacto", e.target.value)} placeholder="contacto@empresa.com" /></Fld>
          </div>
          <Fld label="FIRMA DIGITAL (OPCIONAL)">
            <div style={{ display: "flex", alignItems: "center", gap: 12 }}>
              {emp.firma_digital ? (
                <img src={emp.firma_digital} alt="Firma" style={{ height: 50, borderRadius: 6, background: T.surf }} />
              ) : (
                <div style={{ height: 50, width: 200, borderRadius: 6, border: `1px dashed ${T.bord}`, display: "flex", alignItems: "center", justifyContent: "center", fontSize: 10, color: T.mut }}>Sin firma digital</div>
              )}
              <label style={{ ...S.btn("primary"), fontSize: 11, cursor: "pointer" }}>
                {emp.firma_digital ? "Cambiar" : "Subir imagen"}
                <input type="file" accept="image/png,image/jpeg" style={{ display: "none" }} onChange={subirFirma} />
              </label>
              {emp.firma_digital && (
                <button onClick={() => se("firma_digital", "")} style={{ ...S.btn("ghost"), fontSize: 11 }}>Eliminar</button>
              )}
            </div>
          </Fld>
          <div style={{ background: T.surf, borderRadius: 10, padding: 14, fontSize: 11, color: T.sub, border: `1px solid ${T.bord}`, marginTop: 6 }}>
            <div style={{ fontWeight: 700, color: T.acc, marginBottom: 6 }}>Vista previa de la firma en PDF:</div>
            {emp.firma_digital && <img src={emp.firma_digital} alt="Firma" style={{ height: 40, marginBottom: 4 }} />}
            <div style={{ fontWeight: 600, color: T.txt }}>{emp.firmante || "Oscar Gálvez"}</div>
            <div style={{ color: T.mut }}>{emp.cargo_firmante && emp.cargo_firmante !== "__otro__" ? emp.cargo_firmante : emp.cargo_firmante_custom || "Coordinador de Servicios Corporativos"}</div>
            <div style={{ color: T.mut }}>Cel. {emp.tel_firmante || "Teléfono no configurado"} · {emp.email_contacto || emp.email || "Correo no configurado"}</div>
          </div>
        </div>
      </div>
    </div>
  );
}

function PanelCargos({ emp, setEmp, showToast }) {
  const [nuevo, setNuevo] = useState("");
  const catalogo = Array.isArray(emp.cargo_catalogo) ? emp.cargo_catalogo : [];
  const agregar = () => {
    if (!nuevo.trim()) return;
    const upd = [...catalogo, nuevo.trim()];
    setEmp(p => ({ ...p, cargo_catalogo: upd }));
    setNuevo("");
    showToast("Cargo agregado");
  };
  const eliminar = i => {
    const upd = catalogo.filter((_, idx) => idx !== i);
    setEmp(p => ({ ...p, cargo_catalogo: upd }));
  };
  return (
    <div style={{ maxWidth: 500 }}>
      <div style={S.card}>
        <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 14 }}>Catálogo de Cargos</div>
        <div style={{ fontSize: 11, color: T.mut, marginBottom: 14 }}>
          Estos cargos estarán disponibles al configurar la firma de documentos.
        </div>
        <div style={{ display: "flex", gap: 8, marginBottom: 14 }}>
          <input style={{ ...S.inp, flex: 1 }} value={nuevo} onChange={e => setNuevo(e.target.value)}
            placeholder="Ej: Director de Operaciones" onKeyDown={e => e.key === "Enter" && agregar()} />
          <button onClick={agregar} style={{ ...S.btn("primary"), fontSize: 11, padding: "6px 14px" }}>Agregar</button>
        </div>
        {catalogo.length === 0 ? (
          <div style={{ textAlign: "center", padding: 16, color: T.mut, fontSize: 12 }}>No hay cargos registrados.</div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
            {catalogo.map((c, i) => (
              <div key={i} style={{ display: "flex", justifyContent: "space-between", alignItems: "center", padding: "8px 12px", background: T.surf, borderRadius: 8 }}>
                <span style={{ fontSize: 13, color: T.txt }}>{c}</span>
                <button onClick={() => eliminar(i)} style={{ ...S.btn("ghost"), fontSize: 10, padding: "4px 8px", color: T.red }}>Eliminar</button>
              </div>
            ))}
          </div>
        )}
        <div style={{ marginTop: 14, fontSize: 10, color: T.mut }}>
          Los cambios en el catálogo se guardan al guardar la configuración de la empresa.
        </div>
      </div>
    </div>
  );
}

function PanelEmisores({ empId, showToast }) {
  const [emisores, setEmisores] = useState([]);
  const [form, setForm] = useState(null);
  const [saving, setSaving] = useState(false);

  const load = () => {
    dbGet("emisores", `&empresa_id=eq.${empId}&order=nombre_entidad.asc`).then(d => {
      setEmisores(Array.isArray(d) ? d : []);
    });
  };
  const sf = (k, v) => setForm(p => ({ ...p, [k]: v }));

  useEffect(() => { if (empId) load(); }, [empId]);

  const E = {
    responsable: "", nombre_entidad: "", nit: "", direccion: "", telefono: "",
    email_contacto: "", firmante: "", cargo_firmante: "", tel_firmante: "",
    serie_default: "", banco_preferido: "", user_email: "", notas: "", logo_url: "",
  };

  const guardar = async () => {
    if (!form.nombre_entidad.trim()) { showToast("Nombre de la entidad requerido", "err"); return; }
    setSaving(true);
    const { id, ...datos } = form;
    const payload = { ...datos, empresa_id: empId, user_email: form.user_email?.trim() || "" };
    const res = form.id ? await dbUpd("emisores", form.id, payload) : await dbIns("emisores", payload);
    setSaving(false);
    if (res && res.error) { showToast("Error al guardar: " + res.error, "err"); return; }
    setForm(null); showToast("Emisor guardado"); load();
  };

  const eliminar = async (e) => {
    if (!confirm(`Eliminar emisor "${e.nombre_entidad}"?`)) return;
    const res = await dbDel("emisores", e.id);
    if (res && res.error) { showToast("Error al eliminar: " + res.error, "err"); return; }
    showToast("Emisor eliminado"); load();
  };

  return (
    <div style={{ maxWidth: 780, display: "flex", flexDirection: "column", gap: 14 }}>
      <div style={{ fontSize: 12, color: T.mut }}>
        Registra cada entidad legal que emite facturas (ej: Transportes Tz'unun, Servicios Múltiples Tz'unun, Transportes R&amp;G).
        Cada emisor puede tener sus propios datos fiscales y su URL de serie en FEL.
      </div>

      {form ? (
        <div style={S.card}>
          <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 14 }}>
            {form.id ? "Editar emisor" : "Nuevo emisor"}
          </div>
          <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 11 }}>
            <Fld label="RESPONSABLE / USUARIO">
              <input style={S.inp} value={form.responsable || ""} onChange={e => sf("responsable", e.target.value)} placeholder="Vanessa Gálvez" />
            </Fld>
            <Fld label="EMAIL DEL USUARIO">
              <input style={S.inp} value={form.user_email || ""} onChange={e => sf("user_email", e.target.value)} placeholder="vanessa@..." />
            </Fld>
            <Fld label="NOMBRE DE LA ENTIDAD">
              <input style={S.inp} value={form.nombre_entidad || ""} onChange={e => sf("nombre_entidad", e.target.value)} placeholder="Transportes Tz'unun" />
            </Fld>
            <Fld label="NIT">
              <input style={S.inp} value={form.nit || ""} onChange={e => sf("nit", e.target.value)} placeholder="NIT" />
            </Fld>
            <Fld label="DIRECCIÓN">
              <input style={S.inp} value={form.direccion || ""} onChange={e => sf("direccion", e.target.value)} placeholder="Dirección fiscal" />
            </Fld>
            <Fld label="TELÉFONO">
              <input style={S.inp} value={form.telefono || ""} onChange={e => sf("telefono", e.target.value)} placeholder="+502 0000-0000" />
            </Fld>
            <Fld label="EMAIL CONTACTO">
              <input style={S.inp} value={form.email_contacto || ""} onChange={e => sf("email_contacto", e.target.value)} placeholder="propuestas@..." />
            </Fld>
            <Fld label="SERIE FEL (URL)">
              <input style={S.inp} value={form.serie_default || ""} onChange={e => sf("serie_default", e.target.value)} placeholder="A o URL de la serie SAT" />
            </Fld>
            <Fld label="FIRMANTE">
              <input style={S.inp} value={form.firmante || ""} onChange={e => sf("firmante", e.target.value)} placeholder="Nombre de quien firma" />
            </Fld>
            <Fld label="CARGO DEL FIRMANTE">
              <input style={S.inp} value={form.cargo_firmante || ""} onChange={e => sf("cargo_firmante", e.target.value)} placeholder="Gerente General" />
            </Fld>
            <Fld label="BANCO PREFERIDO">
              <input style={S.inp} value={form.banco_preferido || ""} onChange={e => sf("banco_preferido", e.target.value)} placeholder="Guía para saber a qué cuenta entra el pago" />
            </Fld>
            <Fld label="NOTAS">
              <input style={S.inp} value={form.notas || ""} onChange={e => sf("notas", e.target.value)} placeholder="Notas internas" />
            </Fld>
          </div>
          <div style={{ display: "flex", gap: 8, marginTop: 14 }}>
            <button onClick={guardar} disabled={saving} style={{ ...S.btn("primary") }}>{saving ? "Guardando..." : "Guardar"}</button>
            <button onClick={() => setForm(null)} style={{ ...S.btn("ghost") }}>Cancelar</button>
          </div>
        </div>
      ) : (
        <>
          <button onClick={() => setForm({ id: "", ...E })} style={{ ...S.btn("primary"), alignSelf: "flex-start", fontSize: 12 }}>
            + Nuevo emisor
          </button>
          {emisores.length === 0 ? (
            <div style={{ textAlign: "center", padding: 28, color: T.mut, fontSize: 13 }}>No hay emisores registrados.</div>
          ) : (
            <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
              {emisores.map(e => (
                <div key={e.id} style={S.card}>
                  <div style={{ display: "flex", justifyContent: "space-between", alignItems: "flex-start", marginBottom: 8 }}>
                    <div>
                      <div style={{ fontSize: 14, fontWeight: 700, color: T.acc }}>{e.nombre_entidad}</div>
                      <div style={{ fontSize: 11, color: T.sub }}>
                        {e.responsable || "—"} {e.user_email ? `· ${e.user_email}` : ""}
                      </div>
                    </div>
                    <div style={{ display: "flex", gap: 6 }}>
                      <button onClick={() => { setForm({ ...e }); }} style={{ ...S.btn("ghost"), fontSize: 11, padding: "4px 9px" }}>Editar</button>
                      <button onClick={() => eliminar(e)} style={{ ...S.btn("ghost"), fontSize: 11, padding: "4px 9px", color: T.red }}>Eliminar</button>
                    </div>
                  </div>
                  <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit,minmax(160px,1fr))", gap: 6, fontSize: 11, color: T.sub }}>
                    <div>NIT: <strong>{e.nit || "—"}</strong></div>
                    <div>Dirección: <strong>{e.direccion || "—"}</strong></div>
                    <div>Serie: <strong>{e.serie_default || "—"}</strong></div>
                    <div>Banco pref.: <strong>{e.banco_preferido || "—"}</strong></div>
                  </div>
                </div>
              ))}
            </div>
          )}
        </>
      )}
    </div>
  );
}

function PanelNotif() {
  return (
    <div style={S.card}>
      <div style={{ fontSize: 13, fontWeight: 700, color: T.acc, marginBottom: 8 }}>Notificaciones por correo electrónico</div>
      <div style={{ fontSize: 12, color: T.sub }}>
        Configuración de correo electrónico disponible próximamente.
      </div>
    </div>
  );
}

const PANELS = {
  empresa: PanelEmpresa, perfil: PanelPerfil, marca: PanelMarca, suscripcion: PanelSuscripcion,
  usuarios: PanelUsuarios, roles: PanelRoles,
  empresasAdmin: PanelEmpresasAdmin, vinculos: PanelVinculos, bitacora: PanelBitacora,
  impuestos: PanelImpuestos,
  general: PanelGeneral, monedas: PanelMonedas, terminos: PanelTerminos, recordatorios: PanelRecordatorios,
  portal: PanelPortal,
  series: PanelSeries,
  emisores: PanelEmisores,
  pdf: PanelPDF, firma: PanelFirmaDigital, cargos: PanelCargos,
  notif: PanelNotif,
};

const SUB_ADMIN = [
  { id: "empresasAdmin", label: "Empresas" },
  { id: "usuarios",      label: "Usuarios" },
  { id: "vinculos",      label: "Vínculos" },
  { id: "bitacora",      label: "Bitácora" },
];
const PANELES_GLOBALES = ["empresasAdmin", "vinculos", "bitacora"];

export default function PageConfiguracion({ showToast, empId: empIdProp, userEmail, esSuperAdmin, notifyEmpresasCambiaron, onChangeEmpresa }) {
  const [sub, setSub] = useState("empresa");
  const [emp, setEmp] = useState({});
  const [empId, setEmpId] = useState(null);
  const [errorEmpresaActiva, setErrorEmpresaActiva] = useState("");
  const [saving, setSaving] = useState(false);
  const [rolEmpresa, setRolEmpresa] = useState(null);
  const [rolEmpresaId, setRolEmpresaId] = useState(null);
  const [theme, setThemeState] = useState({
    acc: "#5EEAD4", sec: "#FCD34D", red: "#FCA5A5", blue: "#93C5FD", green: "#86EFAC", purple: "#C4B5FD",
  });
  const empresaActivaConfirmada = empIdProp != null
    && empId != null
    && String(empId) === String(empIdProp);

  useEffect(() => {
    let vigente = true;
    const eId = empIdProp == null ? null : String(empIdProp);
    setEmp({});
    setEmpId(null);
    setErrorEmpresaActiva("");

    if (!eId) return () => { vigente = false; };

    dbGet("empresas", `&select=*&id=eq.${encodeURIComponent(eId)}`)
      .then(filas => {
        if (!vigente) return;
        const empresa = Array.isArray(filas) ? filas[0] : null;
        if (!empresa || String(empresa.id) !== eId) {
          setErrorEmpresaActiva("No se pudo confirmar la empresa activa. Verifica el acceso e inténtalo nuevamente.");
          return;
        }
        setEmp(empresa);
        setEmpId(eId);
      })
      .catch(err => {
        if (vigente) setErrorEmpresaActiva(`No se pudo cargar la empresa activa: ${err.message}`);
      });

    return () => { vigente = false; };
  }, [empIdProp]);

  useEffect(() => {
    let cancel = false;
    setRolEmpresa(null);
    setRolEmpresaId(null);
    if (esSuperAdmin || !empId || !empresaActivaConfirmada) {
      return () => { cancel = true; };
    }
    const empresaIdConsultada = String(empId);
    getMiRolEnEmpresa(empresaIdConsultada).then(r => {
      if (!cancel) {
        setRolEmpresa(r);
        setRolEmpresaId(empresaIdConsultada);
      }
    });
    return () => { cancel = true; };
  }, [empId, esSuperAdmin, empresaActivaConfirmada]);

  const rolEmpresaIdActivo = empresaActivaConfirmada
    && rolEmpresaId != null
    && String(rolEmpresaId) === String(empId);
  const rolEmpresaActivo = rolEmpresaIdActivo
    ? rolEmpresa
    : null;
  const puedeEditarImpuestos = empresaActivaConfirmada
    && (esSuperAdmin === true || (rolEmpresaIdActivo && rolEmpresa === "admin"));
  const secciones = obtenerSeccionesConfiguracion(SECCIONES, SUB_ADMIN, { esSuperAdmin, rolEmpresa: rolEmpresaActivo });
  const subActual = subPanelPermitido(sub, secciones) ? sub : (secciones[0]?.sub[0]?.id || "empresa");
  const secActual = secciones.find(s => s.sub.some(sb => sb.id === subActual))?.id || secciones[0]?.id;

  const guardarEmp = async () => {
    if (!puedeEditarConfiguracionEmpresa(esSuperAdmin)) {
      showToast("Solo super_admin puede modificar la configuración de la empresa.", "err");
      return;
    }
    if (!emp.nombre?.trim()) { showToast("Nombre requerido", "err"); return; }
    setSaving(true);
    const resultado = empId && await dbUpd("empresas", empId, {
      nombre: emp.nombre, nit: emp.nit, direccion: emp.direccion,
      telefono: emp.telefono, email: emp.email,
      eslogan: emp.eslogan, banco1: emp.banco1, banco2: emp.banco2, banco_usd: emp.banco_usd || "",
      contacto: emp.contacto, tel_contacto: emp.tel_contacto,
      email_contacto: emp.email_contacto, web: emp.web,
      firmante: emp.firmante, tel_firmante: emp.tel_firmante, nota_pie: emp.nota_pie,
      logo_url: emp.logo_url, cargo_firmante: emp.cargo_firmante === "__otro__" ? (emp.cargo_firmante_custom || emp.cargo_firmante) : emp.cargo_firmante,
      cargo_catalogo: emp.cargo_catalogo, tarifa_limpieza: emp.tarifa_limpieza,
      firma_digital: emp.firma_digital, titulo_footer: emp.titulo_footer,
      cierre_corporativo: emp.cierre_corporativo,
    });
    setSaving(false);
    if (resultado?.error || !resultado) {
      showToast("No se pudo guardar la configuración. Verifica los permisos y vuelve a intentar.", "err");
      return;
    }
    showToast("Guardado");
  };

  const setTheme = (key, val) => {
    setThemeState(p => ({ ...p, [key]: val }));
    document.documentElement.style.setProperty(`--theme-${key}`, val);
  };

  const puedeEditar = puedeEditarConfiguracionEmpresa(esSuperAdmin);
  const Panel = PANELS[subActual] || PanelEmpresa;
  const panelProps = {
    emp, setEmp, guardarEmp, saving, showToast,
    empId: empresaActivaConfirmada ? empId : null, theme, setTheme,
    esSuperAdmin, userEmail, notifyEmpresasCambiaron, onChangeEmpresa, puedeEditar, puedeEditarImpuestos,
  };
  const esPanelGlobal = PANELES_GLOBALES.includes(subActual);
  const contenido = esPanelGlobal
    ? <Panel {...panelProps} />
    : !empIdProp
      ? <SinEmpresa />
      : !empresaActivaConfirmada
        ? errorEmpresaActiva
          ? <div style={{ ...S.card, color: T.red }}>{errorEmpresaActiva}</div>
          : <Spinner />
        : <Panel {...panelProps} />;

  return (
    <div style={{ display: "flex", gap: 0, minHeight: "calc(100vh - 100px)" }}>
      {/* Sidebar */}
      <div style={{
        width: 240, flexShrink: 0, background: T.surf, borderRadius: 12,
        border: `1px solid ${T.bord}`, overflow: "hidden", alignSelf: "flex-start",
      }}>
        {secciones.map(s => (
          <div key={s.id}>
            {secActual === s.id && (
              <div style={{ background: T.accDim, borderLeft: `3px solid ${T.acc}` }}>
                <div style={{ padding: "10px 14px", fontSize: 11, fontWeight: 700, color: T.acc, letterSpacing: 0.5 }}>
                  {s.icon} {s.label}
                </div>
                {s.sub.map(sb => (
                  <button key={sb.id} onClick={() => setSub(sb.id)}
                    style={{
                      display: "block", width: "100%", textAlign: "left", padding: "7px 14px 7px 24px",
                      background: subActual === sb.id ? T.accDim : "transparent",
                      color: subActual === sb.id ? T.acc : T.sub, fontSize: 12, fontWeight: subActual === sb.id ? 600 : 400,
                      border: "none", cursor: "pointer",
                      borderBottom: `1px solid ${T.bord}22`,
                    }}>
                    {sb.label}
                  </button>
                ))}
              </div>
            )}
            {secActual !== s.id && (
              <button onClick={() => setSub(s.sub[0]?.id || s.id)}
                style={{
                  display: "flex", alignItems: "center", gap: 8, width: "100%", textAlign: "left",
                  padding: "10px 14px", background: "transparent", border: "none", cursor: "pointer",
                  color: T.sub, fontSize: 12, fontWeight: 500,
                  borderBottom: `1px solid ${T.bord}22`,
                }}>
                <span>{s.icon}</span>
                <span>{s.label}</span>
              </button>
            )}
          </div>
        ))}
      </div>

      {/* Content */}
      <div style={{ flex: 1, marginLeft: 20, overflow: "auto" }}>
        {contenido}
      </div>
    </div>
  );
}
