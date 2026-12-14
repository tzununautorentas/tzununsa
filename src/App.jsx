import React, { useState, useEffect, Component } from "react";
import { T, S, getEmpresasAutorizadas, getEsSuperAdminUI, getPermisosEnEmpresa } from "./config.js";
import { getSession, onAuth, signIn, logout, getUserEmail, resetPasswordForEmail, updatePassword, hasRecoverySession, procesarEnlaceRecuperacion } from "./services/session.js";
import { esEmailValido, mensajeSolicitudNeutral, RECOVERY_PATH } from "./services/recuperacion.js";
import { setEmpresaActivaId } from "./services/empresaScope.js";
import { puedeAccederModulo } from "./services/permisos.js";
import ResetPassword from "./pages/ResetPassword.jsx";
import { ThemeProvider, useTheme } from "./config/theme.jsx";
import { NotificacionesBell } from "./components/Notificaciones.jsx";
import {
  IconDashboard, IconCalculadora, IconCotizaciones, IconReservas, IconFlota,
  IconMantenimiento, IconClientes, IconCatalogo, IconFacturacion, IconBanca,
  IconGastos, IconPagos, IconProveedores, IconEmpleados, IconContratos,
  IconContabilidad, IconReportes, IconSettings,
  IconMenu, IconLogout,
} from "./components/icons.jsx";

import PageDashboard     from "./pages/Dashboard.jsx";
import PageCalculadora   from "./pages/Calculadora.jsx";
import PageCotizaciones  from "./pages/Cotizaciones.jsx";
import PageReservas      from "./pages/Reservas.jsx";
import PageFlota         from "./pages/Flota.jsx";
import PageMantenimiento from "./pages/Mantenimiento.jsx";
import PageClientes      from "./pages/Clientes.jsx";
import PageCatalogo      from "./pages/Catalogo.jsx";
import PageFacturacion   from "./pages/Facturacion.jsx";
import PageBanca         from "./pages/Banca.jsx";
import PageGastos        from "./pages/Gastos.jsx";
import PagePagos         from "./pages/Pagos.jsx";
import PageContabilidad  from "./pages/Contabilidad.jsx";
import PageReportes      from "./pages/Reportes.jsx";
import PageProveedores   from "./pages/Proveedores.jsx";
import PageEmpleados     from "./pages/Empleados.jsx";
import PageContratos     from "./pages/Contratos.jsx";
import PageConfiguracion from "./pages/Configuracion.jsx";

// ─── Error Boundary ───────────────────────────────────────────────
class ErrBoundary extends Component {
  constructor(p) { super(p); this.state = { err: null }; }
  static getDerivedStateFromError(e) { return { err: e }; }
  render() {
    if (this.state.err) return (
      <div style={{ ...S.card, margin: 16 }}>
        <div style={{ color: T.red, fontWeight: 700, marginBottom: 8 }}>Error en este modulo</div>
        <div style={{ fontSize: 12, color: T.sub, fontFamily: "monospace", marginBottom: 12 }}>
          {String(this.state.err)}
        </div>
        <button onClick={() => this.setState({ err: null })} style={S.btn("primary")}>
          Reintentar
        </button>
      </div>
    );
    return this.props.children;
  }
}

// ─── Modulos ──────────────────────────────────────────────────────
const MODS = [
  { id: "dashboard",     label: "Dashboard",      icon: IconDashboard,     c1: "#00D4AA", c2: "#009a7a" },
  { id: "calculadora",   label: "Calculadora",    icon: IconCalculadora,   c1: "#3B82F6", c2: "#1d4ed8" },
  { id: "cotizaciones",  label: "Cotizaciones",   icon: IconCotizaciones,  c1: "#6366f1", c2: "#4338ca" },
  { id: "reservas",      label: "Reservas",       icon: IconReservas,      c1: "#A855F7", c2: "#7e22ce" },
  { id: "flota",         label: "Flota",          icon: IconFlota,         c1: "#10B981", c2: "#047857" },
  { id: "mantenimiento", label: "Mantenim.",      icon: IconMantenimiento, c1: "#F59E0B", c2: "#b45309" },
  { id: "clientes",      label: "Clientes",       icon: IconClientes,      c1: "#22C55E", c2: "#15803d" },
  { id: "catalogo",      label: "Catalogo",       icon: IconCatalogo,      c1: "#06B6D4", c2: "#0e7490" },
  { id: "facturacion",   label: "Facturas FEL",   icon: IconFacturacion,   c1: "#00D4AA", c2: "#00796b" },
  { id: "banca",         label: "La Banca",       icon: IconBanca,         c1: "#2563EB", c2: "#1e40af" },
  { id: "gastos",        label: "Gastos",         icon: IconGastos,        c1: "#EF4444", c2: "#b91c1c" },
  { id: "pagos",         label: "Pagos",          icon: IconPagos,         c1: "#22C55E", c2: "#166534" },
  { id: "proveedores",   label: "Proveedores",    icon: IconProveedores,   c1: "#F97316", c2: "#c2410c" },
  { id: "empleados",     label: "Empleados",      icon: IconEmpleados,     c1: "#14B8A6", c2: "#0f766e" },
  { id: "contratos",     label: "Contratos",      icon: IconContratos,     c1: "#6366F1", c2: "#4338ca" },
  { id: "contabilidad",  label: "Contabilidad",   icon: IconContabilidad,  c1: "#8B5CF6", c2: "#6d28d9" },
  { id: "reportes",      label: "Reportes",       icon: IconReportes,      c1: "#EC4899", c2: "#be185d" },
  { id: "configuracion", label: "Configuración",  icon: IconSettings,      c1: "#94A3B8", c2: "#64748b" },
];

const TITULOS = {
  dashboard:     "Dashboard",
  calculadora:   "Calculadora de Costos",
  cotizaciones:  "Cotizaciones",
  reservas:      "Reservas",
  flota:         "Flota de Vehiculos",
  mantenimiento: "Mantenimiento",
  clientes:      "Directorio de Clientes",
  catalogo:      "Catalogo de Servicios",
  facturacion:   "Facturacion FEL",
  banca:         "La Banca",
  gastos:        "Gastos y Compras",
  pagos:         "Pagos Recibidos",
  proveedores:   "Proveedores",
  empleados:     "Empleados y Colaboradores",
  contratos:     "Contratos",
  contabilidad:  "Contabilidad",
  reportes:      "Reportes",
  configuracion: "Configuración",
};

const NAV_ICONS = {
  dashboard: IconDashboard, calculadora: IconCalculadora, cotizaciones: IconCotizaciones,
  reservas: IconReservas, flota: IconFlota, mantenimiento: IconMantenimiento,
  clientes: IconClientes, catalogo: IconCatalogo, facturacion: IconFacturacion,
  banca: IconBanca, gastos: IconGastos, pagos: IconPagos,
  proveedores: IconProveedores, empleados: IconEmpleados, contratos: IconContratos,
  contabilidad: IconContabilidad, reportes: IconReportes,
  configuracion: IconSettings,
};

const DESKTOP_NAV = [
  { sep: true,  label: "PRINCIPAL"    },
  { id: "dashboard",     label: "Dashboard",        c: "#00D4AA", icon: NAV_ICONS.dashboard },
  { sep: true,  label: "PRESUPUESTOS" },
  { id: "calculadora",   label: "Calculadora",      c: "#3B82F6", icon: NAV_ICONS.calculadora },
  { id: "cotizaciones",  label: "Cotizaciones",     c: "#6366f1", icon: NAV_ICONS.cotizaciones },
  { id: "reservas",      label: "Reservas",         c: "#A855F7", icon: NAV_ICONS.reservas },
  { sep: true,  label: "OPERACION"    },
  { id: "flota",         label: "Flota",            c: "#10B981", icon: NAV_ICONS.flota },
  { id: "mantenimiento", label: "Mantenimiento",    c: "#F59E0B", icon: NAV_ICONS.mantenimiento },
  { id: "clientes",      label: "Clientes",         c: "#22C55E", icon: NAV_ICONS.clientes },
  { id: "catalogo",      label: "Catalogo",         c: "#06B6D4", icon: NAV_ICONS.catalogo },
  { sep: true,  label: "FINANZAS"     },
  { id: "facturacion",   label: "Facturacion FEL",  c: "#00D4AA", icon: NAV_ICONS.facturacion },
  { id: "banca",         label: "La Banca",         c: "#2563EB", icon: NAV_ICONS.banca },
  { id: "gastos",        label: "Gastos / Compras", c: "#EF4444", icon: NAV_ICONS.gastos },
  { id: "pagos",         label: "Pagos Recibidos",  c: "#22C55E", icon: NAV_ICONS.pagos },
  { sep: true,  label: "EQUIPO"       },
  { id: "proveedores",   label: "Proveedores",      c: "#F97316", icon: NAV_ICONS.proveedores },
  { id: "empleados",     label: "Empleados",        c: "#14B8A6", icon: NAV_ICONS.empleados },
  { id: "contratos",     label: "Contratos",        c: "#6366F1", icon: NAV_ICONS.contratos },
  { sep: true,  label: "ANALISIS"     },
  { id: "contabilidad",  label: "Contabilidad",     c: "#8B5CF6", icon: NAV_ICONS.contabilidad },
  { id: "reportes",      label: "Reportes",         c: "#EC4899", icon: NAV_ICONS.reportes },
  { sep: true,  label: "SISTEMA"      },
  { id: "configuracion", label: "Configuración",    c: "#94A3B8", icon: NAV_ICONS.configuracion },
];

const MENU_SECTIONS = [
  { label: "PRESUPUESTOS", ids: ["calculadora","cotizaciones","reservas"] },
  { label: "OPERACION",    ids: ["flota","mantenimiento","clientes","catalogo"] },
  { label: "FINANZAS",     ids: ["facturacion","banca","gastos","pagos"] },
  { label: "EQUIPO",       ids: ["proveedores","empleados","contratos"] },
  { label: "ANALISIS",     ids: ["contabilidad","reportes"] },
  { label: "SISTEMA",      ids: ["configuracion"] },
];

function getNavegacionPermitida(permisos) {
  const visible = [];
  let separadorPendiente = null;
  for (const item of DESKTOP_NAV) {
    if (item.sep) {
      separadorPendiente = item;
    } else if (puedeAccederModulo(permisos, item.id)) {
      if (separadorPendiente && visible.length > 0) visible.push(separadorPendiente);
      visible.push(item);
      separadorPendiente = null;
    }
  }
  return visible;
}

// ─── Theme Toggle Icon ─────────────────────────────────────────────
function ThemeToggle() {
  const { isDark, toggleTheme } = useTheme();
  return (
    <button onClick={toggleTheme}
      title={isDark ? "Cambiar a modo claro" : "Cambiar a modo oscuro"}
      style={{
        background: "transparent", border: "none",
        cursor: "pointer", padding: "4px 6px",
        display: "flex", alignItems: "center", justifyContent: "center",
        color: T.sub,
      }}>
      <svg width="18" height="18" viewBox="0 0 24 24" fill="none"
        stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
        {isDark ? (
          <path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/>
        ) : (
          <>
            <circle cx="12" cy="12" r="5"/>
            <line x1="12" y1="1" x2="12" y2="3"/>
            <line x1="12" y1="21" x2="12" y2="23"/>
            <line x1="4.22" y1="4.22" x2="5.64" y2="5.64"/>
            <line x1="18.36" y1="18.36" x2="19.78" y2="19.78"/>
            <line x1="1" y1="12" x2="3" y2="12"/>
            <line x1="21" y1="12" x2="23" y2="12"/>
            <line x1="4.22" y1="19.78" x2="5.64" y2="18.36"/>
            <line x1="18.36" y1="5.64" x2="19.78" y2="4.22"/>
          </>
        )}
      </svg>
    </button>
  );
}

// ─── Selector de empresa activa (FASE 3.5) ─────────────────────────
function EmpresaSelector({ empresas, activa, onChange }) {
  if (!empresas || empresas.length === 0) return null;
  if (empresas.length === 1) {
    return (
      <div title="Empresa activa"
        style={{
          display: "flex", alignItems: "center", gap: 6,
          padding: "5px 10px", borderRadius: 8,
          background: T.accDim, border: `1px solid ${T.acc}44`,
          fontSize: 11, fontWeight: 700, color: T.acc,
          whiteSpace: "nowrap", maxWidth: 180,
          overflow: "hidden", textOverflow: "ellipsis",
        }}>
        <span style={{ fontSize: 12, flexShrink: 0 }}>🏢</span>
        <span style={{ overflow: "hidden", textOverflow: "ellipsis" }}>{empresas[0].nombre}</span>
      </div>
    );
  }
  return (
    <select value={activa?.id || ""}
      onChange={e => onChange(e.target.value)}
      title="Cambiar empresa activa"
      style={{
        ...S.sel, width: "auto", maxWidth: 190,
        padding: "5px 8px", fontSize: 11, fontWeight: 700,
        color: T.acc, cursor: "pointer",
      }}>
      {empresas.map(e => <option key={e.id} value={e.id}>{e.nombre}</option>)}
    </select>
  );
}

// ─── Icono de modulo ──────────────────────────────────────────────
function ModIcon({ mod, size = 52 }) {
  const Icon = mod.icon;
  const s = Math.round(size * 0.52);
  return (
    <div style={{
      width: size, height: size,
      borderRadius: Math.round(size * 0.27),
      background: `linear-gradient(135deg, ${mod.c1}, ${mod.c2})`,
      display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0,
    }}>
      <Icon size={s} color="white" />
    </div>
  );
}

// ─── Render de pagina ─────────────────────────────────────────────
function SinEmpresaActiva() {
  return (
    <div style={{ ...S.card, margin: 16, textAlign: "center" }}>
      <div style={{ fontSize: 15, fontWeight: 700, marginBottom: 6 }}>Selecciona una empresa</div>
      <div style={{ color: T.sub, fontSize: 12 }}>No hay una empresa activa autorizada para consultar sus datos.</div>
    </div>
  );
}

function RenderPage({ pag, empId, empresaActiva, showToast, userEmail, esSuperAdmin, permisosEmpresa, errorPermisos, notifyEmpresasCambiaron, onChangeEmpresa }) {
  if (!empId && pag !== "configuracion") return <SinEmpresaActiva />;
  if (errorPermisos) return <div style={{ ...S.card, color: T.red }}>No se pudieron verificar los permisos: {errorPermisos}</div>;
  if (!permisosEmpresa) return <div style={{ ...S.card, color: T.sub }}>Verificando permisos de la empresa activa…</div>;
  if (!puedeAccederModulo(permisosEmpresa, pag)) {
    return <div style={{ ...S.card, color: T.red }}>No tienes permiso para acceder a este módulo en la empresa activa.</div>;
  }
  const p = { showToast, empId, empresaNombre: empresaActiva?.nombre || "", userEmail, esSuperAdmin, notifyEmpresasCambiaron, onChangeEmpresa };
  const pages = {
    dashboard:     <PageDashboard     {...p} />,
    calculadora:   <PageCalculadora   {...p} />,
    cotizaciones:  <PageCotizaciones  {...p} />,
    reservas:      <PageReservas      {...p} />,
    flota:         <PageFlota         {...p} />,
    mantenimiento: <PageMantenimiento {...p} />,
    clientes:      <PageClientes      {...p} />,
    catalogo:      <PageCatalogo      {...p} />,
    facturacion:   <PageFacturacion   {...p} />,
    banca:         <PageBanca         {...p} />,
    gastos:        <PageGastos        {...p} />,
    pagos:         <PagePagos         {...p} />,
    proveedores:   <PageProveedores   {...p} />,
    empleados:     <PageEmpleados     {...p} />,
    contratos:     <PageContratos     {...p} />,
    contabilidad:  <PageContabilidad  {...p} />,
    reportes:      <PageReportes      {...p} />,
    configuracion: <PageConfiguracion {...p} />,
  };
  return pages[pag] || pages.dashboard;
}

// ─── Toast ────────────────────────────────────────────────────────
function Toast({ toast }) {
  if (!toast) return null;
  const c = toast.type === "err" ? T.red : T.acc;
  return (
    <div style={{
      position: "fixed", bottom: 80, right: 16, zIndex: 9999,
      background: T.card, border: `1px solid ${c}`,
      borderRadius: 14, padding: "12px 18px",
      fontSize: 13, color: c, fontWeight: 600,
      boxShadow: "0 8px 32px rgba(0,0,0,.5)", maxWidth: 320,
    }}>
      {toast.type === "err" ? "Error" : "Listo"} — {toast.msg}
    </div>
  );
}

// ─── Drawer lateral izquierdo (mobile) ────────────────────────────
function LeftDrawer({ open, pag, onSelect, onClose, userName, onLogout, permisosEmpresa }) {
  return (
    <>
      {open && <div style={{
        position: "fixed", inset: 0, background: "rgba(0,0,0,0.5)",
        zIndex: 500, transition: "opacity .2s",
      }} onClick={onClose} />}
      <div style={{
        position: "fixed", top: 0, left: 0, bottom: 0, width: 280,
        background: T.surf, zIndex: 501,
        transform: open ? "translateX(0)" : "translateX(-100%)",
        transition: "transform .25s ease",
        display: "flex", flexDirection: "column",
        boxShadow: open ? "4px 0 24px rgba(0,0,0,0.3)" : "none",
      }}>
        <div style={{
          padding: "18px 16px 12px", borderBottom: `1px solid ${T.bord}`,
          display: "flex", alignItems: "center", gap: 10,
        }}>
          <img src="/icons/Logo_Tzunun_Transp.png" alt="Tz'unun"
            style={{ width: 32, height: 32, objectFit: "contain" }} />
          <div>
            <div style={{ fontSize: 14, fontWeight: 800, color: T.acc }}>Tz'unun</div>
            <div style={{ fontSize: 10, color: T.sub }}>{userName}</div>
          </div>
        </div>
        <div style={{ flex: 1, overflowY: "auto", padding: "8px 0" }}>
          {MENU_SECTIONS.map(sec => {
            const idsPermitidos = sec.ids.filter(id => puedeAccederModulo(permisosEmpresa, id));
            if (idsPermitidos.length === 0) return null;
            return <div key={sec.label}>
              <div style={{
                fontSize: 9, fontWeight: 700, color: T.mut,
                letterSpacing: 1.2, padding: "14px 16px 6px",
              }}>
                {sec.label}
              </div>
              {idsPermitidos.map(id => {
                const m = MODS.find(x => x.id === id);
                if (!m) return null;
                const active = pag === id;
                return (
                  <div key={id} onClick={() => onSelect(id)}
                    style={{
                      display: "flex", alignItems: "center", gap: 12,
                      padding: "10px 16px", cursor: "pointer",
                      background: active ? m.c1 + "15" : "transparent",
                      borderLeft: `3px solid ${active ? m.c1 : "transparent"}`,
                    }}>
                    {React.createElement(m.icon, { size: 18, color: active ? m.c1 : T.sub })}
                    <span style={{
                      fontSize: 13, fontWeight: active ? 600 : 400,
                      color: active ? m.c1 : T.txt, flex: 1,
                    }}>
                      {m.label}
                    </span>
                  </div>
                );
              })}
            </div>;
          })}
        </div>
        <div style={{
          padding: "12px 16px", borderTop: `1px solid ${T.bord}`,
          display: "flex", alignItems: "center", justifyContent: "space-between",
        }}>
          <ThemeToggle />
          <button onClick={onLogout} style={{
            background: "transparent", border: "none", cursor: "pointer",
            display: "flex", alignItems: "center", gap: 6, padding: "4px 8px",
          }}>
            <IconLogout size={16} color={T.sub} />
            <span style={{ fontSize: 12, color: T.sub }}>Salir</span>
          </button>
        </div>
      </div>
    </>
  );
}

// ─── Layout Movil ─────────────────────────────────────────────────
function LayoutMovil({ pag, setPag, empId, showToast, toast, handleLogout, userEmail, empresasAutorizadas, empresaActiva, onChangeEmpresa, esSuperAdmin, permisosEmpresa, errorPermisos, notifyEmpresasCambiaron }) {
  const [drawerOpen, setDrawerOpen] = useState(false);
  const [onHome,     setOnHome]     = useState(true);
  const userName  = userEmail.split("@")[0];
  const navegar   = (id) => { setPag(id); setOnHome(false); setDrawerOpen(false); };

  return (
    <div style={{
      display: "flex", flexDirection: "column", height: "100vh",
      background: T.bg, color: T.txt,
      fontFamily: "'Inter','Segoe UI',sans-serif",
    }}>
      {/* Header */}
      <div style={{
        background: T.surf, padding: "12px 14px",
        display: "flex", alignItems: "center", gap: 10,
        flexShrink: 0, borderBottom: `1px solid ${T.bord}`,
      }}>
        <button onClick={() => setDrawerOpen(true)}
          style={{
            width: 36, height: 36, borderRadius: 10,
            background: "transparent", border: "none",
            display: "flex", alignItems: "center", justifyContent: "center",
            cursor: "pointer",
          }}>
          <IconMenu size={20} color={T.txt} />
        </button>
        <button onClick={() => setOnHome(true)}
          style={{
            width: 36, height: 36, borderRadius: 10,
            background: T.accDim, border: `1.5px solid ${T.acc}`,
            display: "flex", alignItems: "center", justifyContent: "center",
            cursor: "pointer", overflow: "hidden",
          }}>
          <img src="/icons/Logo_Tzunun_Transp.png" alt="Tz'unun"
            style={{ width: 22, height: 22, objectFit: "contain" }} />
        </button>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontSize: 14, fontWeight: 700, color: T.txt, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
            {onHome ? "Centro de Control" : TITULOS[pag] || ""}
          </div>
          <EmpresaSelector empresas={empresasAutorizadas} activa={empresaActiva} onChange={onChangeEmpresa} />
        </div>
        <NotificacionesBell isMobile={true} empId={empId} />
      </div>

      {/* Contenido */}
      <div style={{ flex: 1, overflowY: "auto", padding: "14px" }}>
        {onHome && puedeAccederModulo(permisosEmpresa, "dashboard")
        ? empId
            ? <PageDashboard key={empId} empId={empId} empresaNombre={empresaActiva?.nombre || ""} />
            : <SinEmpresaActiva />
        : <ErrBoundary><RenderPage key={empId || "sin-empresa"} pag={pag} empId={empId} empresaActiva={empresaActiva} showToast={showToast} userEmail={userEmail} esSuperAdmin={esSuperAdmin} permisosEmpresa={permisosEmpresa} errorPermisos={errorPermisos} notifyEmpresasCambiaron={notifyEmpresasCambiaron} onChangeEmpresa={onChangeEmpresa} /></ErrBoundary>
        }
      </div>

      <LeftDrawer open={drawerOpen} pag={pag} onSelect={navegar}
        onClose={() => setDrawerOpen(false)} userName={userName}
        onLogout={handleLogout} permisosEmpresa={permisosEmpresa} />
      <Toast toast={toast} />
    </div>
  );
}

// ─── Login ────────────────────────────────────────────────────────
function LoginScreen({ onLogin }) {
  const [email,   setEmail]   = useState("");
  const [pwd,     setPwd]     = useState("");
  const [loading, setLoading] = useState(false);
  const [error,   setError]   = useState("");

  // Flujo "¿Olvidaste tu contraseña?"
  const [vista,    setVista]    = useState("login"); // login|recuperar
  const [rEmail,   setREmail]   = useState("");
  const [rError,   setRError]   = useState("");
  const [rMsg,     setRMsg]     = useState("");
  const [rSending, setRSending] = useState(false);

  const login = async (e) => {
    e.preventDefault();
    if (!email || !pwd) { setError("Ingresa correo y contrasena"); return; }
    if (loading) return;
    setLoading(true); setError("");
    const res = await onLogin(email, pwd);
    if (res?.error) setError("Credenciales incorrectas");
    setLoading(false);
  };

  const abrirRecuperar = () => {
    setVista("recuperar"); setRError(""); setRMsg("");
    setREmail((email || "").trim());
  };

  const enviarRecuperacion = async (e) => {
    e.preventDefault();
    if (rSending) return;
    setRError(""); setRMsg("");
    const correo = (rEmail || "").trim();
    if (!esEmailValido(correo)) { setRError("Ingresa un correo válido."); return; }
    setRSending(true);
    const redirectTo = `${window.location.origin}${RECOVERY_PATH}`;
    const res = await resetPasswordForEmail(correo, redirectTo);
    setRSending(false);
    // Mensaje NEUTRAL siempre: no revela si el correo está registrado.
    // Si hay un error de RED (conexión), se informa aparte para poder reintentar.
    const red = res?.error && /conex|network|fetch|failed to fetch|timeout/i.test(String(res.error));
    if (red) { setRError("No se pudo conectar. Revisa tu conexión e intenta de nuevo."); return; }
    setRMsg(mensajeSolicitudNeutral());
  };

  return (
    <div style={{
      minHeight: "100vh", background: T.bg,
      display: "flex", alignItems: "center", justifyContent: "center", padding: 20,
    }}>
      <div style={{ width: "100%", maxWidth: 380 }}>
        <div style={{ textAlign: "center", marginBottom: 32 }}>
          <img src="/icons/Logo-Tzunun-Autorentas_.png" alt="Tz'unun AutoRentas"
            style={{ width: "100%", maxWidth: 280, height: "auto", margin: "0 auto 20px", display: "block" }} />
          <div style={{ fontSize: 13, color: T.sub, marginTop: -8, marginBottom: 20, textAlign: "center" }}>Sistema de Gestion</div>
        </div>

        {vista === "login" && (
          <form onSubmit={login} style={{ ...S.card, display: "flex", flexDirection: "column", gap: 14 }}>
            <div>
              <label style={S.lbl}>CORREO</label>
              <input style={S.inp} type="email" value={email}
                onChange={e => setEmail(e.target.value)}
                placeholder="correo@empresa.com" autoFocus />
            </div>
            <div>
              <label style={S.lbl}>CONTRASENA</label>
              <input style={S.inp} type="password" value={pwd}
                onChange={e => setPwd(e.target.value)} placeholder="........" />
            </div>
            {error && (
              <div style={{ background: T.redDim, border: `1px solid ${T.red}44`, borderRadius: 8, padding: "10px 14px", fontSize: 13, color: T.red }}>
                {error}
              </div>
            )}
            <button type="submit" disabled={loading}
              style={{ ...S.btn("primary"), padding: 14, fontSize: 14 }}>
              {loading ? "Ingresando..." : "Entrar"}
            </button>
            <button type="button" onClick={abrirRecuperar}
              style={{ background: "transparent", border: "none", cursor: "pointer",
                color: T.acc, fontSize: 12, fontWeight: 600, padding: 4 }}>
              ¿Olvidaste tu contraseña?
            </button>
          </form>
        )}

        {vista === "recuperar" && (
          <form onSubmit={enviarRecuperacion} style={{ ...S.card, display: "flex", flexDirection: "column", gap: 14 }}>
            <div style={{ fontSize: 14, fontWeight: 700, color: T.txt }}>Recuperar contraseña</div>
            <div style={{ fontSize: 12, color: T.sub }}>
              Ingresa tu correo y te enviaremos un enlace para restablecer tu contraseña.
            </div>
            <div>
              <label style={S.lbl}>CORREO</label>
              <input style={S.inp} type="email" value={rEmail}
                onChange={e => setREmail(e.target.value)}
                placeholder="correo@empresa.com" autoFocus />
            </div>
            {rError && (
              <div style={{ background: T.redDim, border: `1px solid ${T.red}44`, borderRadius: 8, padding: "10px 14px", fontSize: 13, color: T.red }}>
                {rError}
              </div>
            )}
            {rMsg && (
              <div style={{ background: T.accDim, border: `1px solid ${T.acc}44`, borderRadius: 8, padding: "10px 14px", fontSize: 13, color: T.acc }}>
                {rMsg}
              </div>
            )}
            <button type="submit" disabled={rSending}
              style={{ ...S.btn("primary"), padding: 14, fontSize: 14, opacity: rSending ? 0.6 : 1 }}>
              {rSending ? "Enviando..." : "Enviar enlace"}
            </button>
            <button type="button" onClick={() => { setVista("login"); setRMsg(""); setRError(""); }}
              style={{ background: "transparent", border: "none", cursor: "pointer",
                color: T.sub, fontSize: 12, fontWeight: 600, padding: 4 }}>
              Volver al inicio de sesión
            </button>
          </form>
        )}

        <div style={{ textAlign: "center", marginTop: 16, fontSize: 11, color: T.mut }}>
          tzununsa.vercel.app
        </div>
      </div>
    </div>
  );
}

// ─── Layout Desktop ───────────────────────────────────────────────
function LayoutDesktop({ pag, setPag, empId, showToast, toast, handleLogout, userEmail, empresasAutorizadas, empresaActiva, onChangeEmpresa, esSuperAdmin, permisosEmpresa, errorPermisos, notifyEmpresasCambiaron }) {
  const [collapsed, setCollapsed] = useState(false);
  const userName = userEmail.split("@")[0];

  return (
    <div style={{
      display: "flex", minHeight: "100vh",
      background: T.bg, color: T.txt,
      fontFamily: "'Inter','Segoe UI',sans-serif",
    }}>
      {/* Sidebar */}
      <div style={{
        width: collapsed ? 56 : 220, background: T.surf,
        borderRight: `1px solid ${T.bord}`, flexShrink: 0,
        display: "flex", flexDirection: "column",
        transition: "width .2s", overflow: "hidden",
      }}>
        {/* Logo */}
        <div style={{
          padding: collapsed ? "16px 0" : "14px 14px",
          display: "flex", alignItems: "center", gap: 10,
          borderBottom: `1px solid ${T.bord}`,
          justifyContent: collapsed ? "center" : "flex-start",
          minHeight: 56,
        }}>
          <img src="/icons/Logo_Tzunun_Transp.png"
            alt="Tz'unun"
            style={{
              width: collapsed ? 28 : 32, height: collapsed ? 28 : 32,
              objectFit: "contain", flexShrink: 0, borderRadius: 6,
            }} />
          {!collapsed && (
            <div>
              <div style={{ fontSize: 14, fontWeight: 800, color: T.acc }}>Tz'unun</div>
              <div style={{ fontSize: 9, color: T.sub }}>AutoRentas</div>
            </div>
          )}
        </div>

        {/* Nav */}
        <div style={{ flex: 1, overflowY: "auto", padding: "6px 0" }}>
          {getNavegacionPermitida(permisosEmpresa).map((item, i) => {
            if (item.sep) {
              return collapsed ? null : (
                <div key={i} style={{
                  fontSize: 9, fontWeight: 700, color: T.mut,
                  letterSpacing: 1.5, padding: "12px 14px 3px",
                }}>
                  {item.label}
                </div>
              );
            }
            const active = pag === item.id;
            return (
              <div key={item.id} onClick={() => setPag(item.id)}
                style={{
                  display: "flex", alignItems: "center",
                  gap: 10, padding: collapsed ? "10px 0" : "9px 14px",
                  cursor: "pointer",
                  background: active ? item.c + "15" : "transparent",
                  borderLeft: `3px solid ${active ? item.c : "transparent"}`,
                  margin: "1px 0",
                  justifyContent: collapsed ? "center" : "flex-start",
                  transition: "all .15s",
                  position: "relative",
                }}
                onMouseEnter={e => { if (!active) e.currentTarget.style.background = T.card + "80"; }}
                onMouseLeave={e => { if (!active) e.currentTarget.style.background = "transparent"; }}>
                {React.createElement(item.icon, {
                  size: collapsed ? 20 : 18,
                  color: active ? item.c : T.sub,
                })}
                {!collapsed && (
                  <span style={{
                    fontSize: 13, fontWeight: active ? 600 : 400,
                    color: active ? item.c : T.txt, whiteSpace: "nowrap",
                  }}>
                    {item.label}
                  </span>
                )}
                {active && !collapsed && (
                  <div style={{
                    marginLeft: "auto", width: 6, height: 6, borderRadius: "50%",
                    background: item.c, flexShrink: 0,
                  }} />
                )}
              </div>
            );
          })}
        </div>

        {/* Footer sidebar */}
        <div style={{ borderTop: `1px solid ${T.bord}`, padding: collapsed ? "10px 4px" : "10px 12px" }}>
          {!collapsed && (
            <>
              <div style={{ fontSize: 10, color: T.sub, marginBottom: 6, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                {userName}
              </div>
              <div style={{ marginBottom: 6, display: "flex", alignItems: "center", gap: 8 }}>
                <ThemeToggle />
                <span style={{ fontSize: 10, color: T.mut }}>Tema</span>
              </div>
            </>
          )}
          <button onClick={handleLogout}
            style={{ ...S.btn("ghost"), width: "100%", fontSize: 11, padding: "6px 8px", display: "flex", alignItems: "center", justifyContent: "center", gap: 6 }}>
            <IconLogout size={14} color={T.sub} />
            {collapsed ? "" : "Cerrar sesion"}
          </button>
        </div>
      </div>

      {/* Contenido */}
      <div style={{ flex: 1, display: "flex", flexDirection: "column", overflow: "hidden" }}>
        {/* Topbar */}
        <div style={{
          background: T.surf, borderBottom: `1px solid ${T.bord}`,
          padding: "0 20px", height: 50,
          display: "flex", alignItems: "center", gap: 12, flexShrink: 0,
        }}>
          <button onClick={() => setCollapsed(!collapsed)}
            style={{
              background: "transparent", border: "none",
              color: T.sub, cursor: "pointer", padding: "4px 6px",
              display: "flex", alignItems: "center",
            }}>
            <IconMenu size={16} color={T.sub} />
          </button>
          <div style={{ fontSize: 15, fontWeight: 700, color: T.txt }}>
            {TITULOS[pag] || ""}
          </div>
          <div style={{ marginLeft: "auto", display: "flex", alignItems: "center", gap: 8 }}>
            <EmpresaSelector empresas={empresasAutorizadas} activa={empresaActiva} onChange={onChangeEmpresa} />
            <NotificacionesBell isMobile={false} empId={empId} />
            <ThemeToggle />
            <div style={{ fontSize: 11, color: T.sub }}>
              {new Date().toLocaleDateString("es-GT", {
                weekday: "short", day: "2-digit", month: "short", year: "numeric",
              })}
            </div>
          </div>
        </div>

        {/* Pagina activa */}
        <div style={{ flex: 1, overflowY: "auto", padding: 20 }}>
          <ErrBoundary>
            <RenderPage key={empId || "sin-empresa"} pag={pag} empId={empId} empresaActiva={empresaActiva} showToast={showToast} userEmail={userEmail} esSuperAdmin={esSuperAdmin} permisosEmpresa={permisosEmpresa} errorPermisos={errorPermisos} notifyEmpresasCambiaron={notifyEmpresasCambiaron} onChangeEmpresa={onChangeEmpresa} />
          </ErrBoundary>
        </div>
      </div>

      <Toast toast={toast} />
    </div>
  );
}

// ─── App principal ────────────────────────────────────────────────
const EMPRESA_CLAVE = "tzunun_empresa_activa";

function AppContent() {
  const [authed, setAuthed] = useState(false);
  const [checking, setChecking] = useState(true);
  const [userEmail, setUserEmail] = useState("");
  const [pag,      setPag]      = useState("dashboard");
  const [empId,    setEmpId]    = useState(null);
  const [empresaActiva, setEmpresaActiva] = useState(null);   // { id, nombre } de la empresa activa
  const [empresasAutorizadas, setEmpresasAutorizadas] = useState([]); // empresa activa + opciones del selector
  const [esSuperAdmin, setEsSuperAdmin] = useState(false);
  const [permisosEmpresa, setPermisosEmpresa] = useState(null);
  const [errorPermisos, setErrorPermisos] = useState("");
  const [empresasVersion, setEmpresasVersion] = useState(0);
  const [toast,    setToast]    = useState(null);
  const [recovery, setRecovery] = useState(false); // true si estamos en /reset-password
  const [isMobile, setIsMobile] = useState(
    typeof window !== "undefined" && window.innerWidth < 768
  );

  useEffect(() => {
    const fn = () => setIsMobile(window.innerWidth < 768);
    window.addEventListener("resize", fn);
    return () => window.removeEventListener("resize", fn);
  }, []);

  // Inyectar CSS responsive global
  useEffect(() => {
    const id = "tzunun-responsive-css";
    if (document.getElementById(id)) return;
    const style = document.createElement("style");
    style.id = id;
    style.textContent = `
      *, *::before, *::after { box-sizing: border-box; }
      @media (max-width: 767px) {
        .page-grid { grid-template-columns: 1fr 1fr !important; }
        .page-grid-4 { grid-template-columns: 1fr 1fr !important; }
        .page-grid-3 { grid-template-columns: 1fr !important; }
        .table-wrap { overflow-x: auto; -webkit-overflow-scrolling: touch; }
        .table-wrap table { min-width: 580px; }
        input, select, textarea { font-size: 16px !important; }
        button, .btn-like, .fld-wrap button { min-height: 44px; }
        .hide-mobile { display: none !important; }
        .full-mobile { width: 100% !important; }
        .flex-col-mobile { flex-direction: column !important; }
        .stack-mobile > * + * { margin-top: 12px; }
        .fld-wrap { grid-column: 1 / -1 !important; }
        form { gap: 14px; }
        .buscador-input { max-width: 100% !important; }
      }
      ::-webkit-scrollbar { width: 4px; height: 4px; }
      ::-webkit-scrollbar-thumb { background: rgba(128,128,128,0.3); border-radius: 4px; }
      input:focus, select:focus, textarea:focus, button:focus-visible { outline: 2px solid #00D4AA; outline-offset: 2px; }
    `;
    document.head.appendChild(style);
    return () => { const s = document.getElementById(id); if (s) s.remove(); };
  }, []);

  useEffect(() => {
    if (!authed) return;
    let cancel = false;
    (async () => {
      // Empresas autorizadas del usuario autenticado (RPC authz replicada vía REST).
      // Sin fallback global: si no hay vínculos, no hay empresa activa.
      const lista = (await getEmpresasAutorizadas()) || [];
      if (cancel) return;
      setEmpresasAutorizadas(lista);
      // Restaurar la empresa activa persistida si aún está autorizada; si no, primera
      let persistida = null;
      try { persistida = localStorage.getItem(EMPRESA_CLAVE); } catch {}
      const activa = lista.find(e => String(e.id) === String(persistida)) || lista[0] || null;
      setEmpresaActivaId(activa?.id);
      setEmpresaActiva(activa);
      setEmpId(activa ? activa.id : null);
      if (activa) { try { localStorage.setItem(EMPRESA_CLAVE, activa.id); } catch {} }
    })();
    return () => { cancel = true; };
  }, [authed, empresasVersion]);

  useEffect(() => {
    if (!authed) { setEsSuperAdmin(false); return; }
    let cancel = false;
    getEsSuperAdminUI().then(v => { if (!cancel) setEsSuperAdmin(!!v); }).catch(() => {});
    return () => { cancel = true; };
  }, [authed, empresasVersion]);

  useEffect(() => {
    let cancel = false;
    setPermisosEmpresa(null);
    setErrorPermisos("");
    if (!authed || !empId) return () => { cancel = true; };
    getPermisosEnEmpresa(empId)
      .then(permisos => { if (!cancel) setPermisosEmpresa(permisos); })
      .catch(error => {
        if (!cancel) {
          setPermisosEmpresa({});
          setErrorPermisos(error.message || "Error desconocido");
        }
      });
    return () => { cancel = true; };
  }, [authed, empId, empresasVersion]);

  useEffect(() => {
    if (!permisosEmpresa) return;
    if (puedeAccederModulo(permisosEmpresa, pag)) return;
    const primeraPermitida = MODS.find(mod => puedeAccederModulo(permisosEmpresa, mod.id));
    if (primeraPermitida) setPag(primeraPermitida.id);
  }, [permisosEmpresa, pag]);

  useEffect(() => {
    let unsub;
    // Detección de la ruta pública de recuperación. Si el path (o el propio
    // fragmento de Auth) indica recuperación, NO entramos al ERP: mostramos la
    // pantalla de restablecimiento, que valida la sesión de recuperación.
    const enRutaRecuperacion = () => {
      try {
        const p = window.location.pathname.replace(/\/+$/, "");
        if (p === RECOVERY_PATH) return true;
        const frag = String(window.location.hash || "");
        return /type=recovery/.test(frag);
      } catch { return false; }
    };
    (async () => {
      try {
        const s = await getSession();
        // Con una sesión de recuperación vigente no debe abrirse el ERP.
        setRecovery(enRutaRecuperacion());
        setUserEmail(s?.user?.email || "");
        setAuthed(!!s);
      } catch { setRecovery(enRutaRecuperacion()); }
      const sub = onAuth((event, session) => {
        // Si Supabase emite PASSWORD_RECOVERY, mostramos la pantalla dedicada.
        if (event === "PASSWORD_RECOVERY") { setRecovery(true); }
        setUserEmail(session?.user?.email || "");
        if (event === "SIGNED_OUT") {
          setEmpresaActivaId(null);
          setAuthed(false);
        }
        else if (session) setAuthed(true);
      });
      unsub = sub?.data?.subscription?.unsubscribe || sub?.data?.unsubscribe || sub?.unsubscribe;
      setChecking(false);
    })();
    return () => { if (typeof unsub === "function") unsub(); };
  }, []);

  const showToast = (msg, type = "ok") => {
    setToast({ msg, type });
    setTimeout(() => setToast(null), 3500);
  };

  const handleLogin = async (email, pwd) => {
    const res = await signIn(email, pwd);
    if (!res.error) {
      setAuthed(true);
      setUserEmail(getUserEmail() || "");
    }
    return res;
  };

  const handleLogout = async () => {
    try { localStorage.removeItem(EMPRESA_CLAVE); } catch {}
    setEmpresaActivaId(null);
    setEmpresaActiva(null);
    setEmpId(null);
    setEmpresasAutorizadas([]);
    await logout();
    setAuthed(false);
  };

  const onChangeEmpresa = (sel) => {
    const id = sel && typeof sel === "object" ? sel.id : sel;
    const nex = (sel && typeof sel === "object" ? sel : empresasAutorizadas.find(e => String(e.id) === String(sel)));
    if (!nex || !id) return;
    setEmpresaActivaId(id);
    setEmpresaActiva(nex);
    setEmpId(id);
    try { localStorage.setItem(EMPRESA_CLAVE, id); } catch {}
  };

  const notifyEmpresasCambiaron = () => setEmpresasVersion(v => v + 1);

  // Al terminar (o cancelar) la recuperación se cierra la sesión de recuperación
  // y se vuelve al login, para no dejar una pantalla que permita otro cambio.
  const salirDeRecuperacion = async () => {
    try { await logout(); } catch {}
    setRecovery(false);
    setAuthed(false);
    try { window.history.replaceState(null, "", "/"); } catch {}
  };

  if (checking) return null;
  if (recovery) {
    return (
      <ResetPassword
        onDone={salirDeRecuperacion}
        procesarEnlace={procesarEnlaceRecuperacion}
        hasSession={hasRecoverySession}
        updatePassword={updatePassword}
      />
    );
  }
  if (!authed) return <LoginScreen onLogin={handleLogin} />;

  const props = {
    pag, setPag, empId, showToast, toast, handleLogout, userEmail,
    empresasAutorizadas, empresaActiva, onChangeEmpresa, esSuperAdmin, permisosEmpresa, errorPermisos, notifyEmpresasCambiaron,
  };

  return isMobile
    ? <LayoutMovil   {...props} />
    : <LayoutDesktop {...props} />;
}

// ─── Wrapper con ThemeProvider ────────────────────────────────────
export default function App() {
  return (
    <ThemeProvider>
      <AppContent />
    </ThemeProvider>
  );
}
