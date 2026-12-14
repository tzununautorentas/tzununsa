import React, { useEffect, useRef, useState } from "react";
import { T, S } from "../config.js";
import { generarPDF } from "../components/shared.jsx";
import { cargarDatosReporte } from "../services/reportes.js";
import { resumirReportes } from "../services/reportesCore.js";

const hoy = () => {
  const fecha = new Date();
  fecha.setMinutes(fecha.getMinutes() - fecha.getTimezoneOffset());
  return fecha.toISOString().slice(0, 10);
};
const inicioMes = () => `${hoy().slice(0, 7)}-01`;
const escaparHtml = (valor) => String(valor ?? "").replace(/[&<>"']/g, caracter => ({
  "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
}[caracter]));
const formatoMoneda = (valor, moneda = "GTQ") => new Intl.NumberFormat("es-GT", {
  style: "currency",
  currency: moneda,
  maximumFractionDigits: 2,
}).format(valor || 0);

function Tarjeta({ titulo, valor, detalle }) {
  return (
    <div style={{ ...S.card, flex: "1 1 220px", minWidth: 200 }}>
      <div style={{ color: T.sub, fontSize: 12, marginBottom: 8 }}>{titulo}</div>
      <div style={{ color: T.txt, fontSize: 23, fontWeight: 800 }}>{valor}</div>
      {detalle && <div style={{ color: T.mut, fontSize: 11, marginTop: 6 }}>{detalle}</div>}
    </div>
  );
}

export default function PageReportes({ showToast, empId, empresaNombre }) {
  const [desde, setDesde] = useState(inicioMes);
  const [hasta, setHasta] = useState(hoy);
  const [datos, setDatos] = useState(null);
  const [resumen, setResumen] = useState(null);
  const [cargando, setCargando] = useState(false);
  const solicitud = useRef(null);

  useEffect(() => {
    solicitud.current?.abort();
    setDatos(null);
    setResumen(null);
    setCargando(false);
    return () => solicitud.current?.abort();
  }, [empId]);

  const generar = async () => {
    if (!empId) {
      showToast("Selecciona una empresa antes de generar el reporte.", "err");
      return;
    }
    if (!desde || !hasta || desde > hasta) {
      showToast("Indica un rango de fechas válido.", "err");
      return;
    }

    solicitud.current?.abort();
    const controller = new AbortController();
    solicitud.current = controller;
    setCargando(true);
    setDatos(null);
    setResumen(null);
    try {
      const resultado = await cargarDatosReporte(empId, desde, hasta, controller.signal);
      if (controller.signal.aborted) return;
      setDatos(resultado);
      setResumen(resumirReportes(resultado));
    } catch (error) {
      if (!controller.signal.aborted) {
        showToast(`No se pudo generar el reporte: ${error.message}`, "err");
      }
    } finally {
      if (!controller.signal.aborted) setCargando(false);
    }
  };

  const exportarPdf = () => {
    if (!datos || !resumen) return;
    const empresa = datos.empresa;
    const nombre = empresa.nombre || empresaNombre || "Empresa activa";
    const logo = empresa.logo_url
      ? `<img src="${escaparHtml(empresa.logo_url)}" alt="Logo de ${escaparHtml(nombre)}" style="max-width:130px;max-height:70px;object-fit:contain">`
      : "";
    const facturas = Object.entries(resumen.totalesFacturas)
      .map(([moneda, total]) => `<tr><td>Facturación vigente (${escaparHtml(moneda)})</td><td>${escaparHtml(formatoMoneda(total, moneda))}</td></tr>`)
      .join("");
    const html = `<div style="padding:24px;color:#1E293B;font-family:Arial,sans-serif">
      <header style="display:flex;align-items:center;gap:18px;border-bottom:2px solid #1B2D5C;padding-bottom:14px">
        ${logo}<div><h1 style="margin:0;color:#1B2D5C;font-size:20px">${escaparHtml(nombre)}</h1>
        <div style="font-size:11px;color:#475569;margin-top:5px">NIT: ${escaparHtml(empresa.nit || "No registrado")}</div>
        <div style="font-size:11px;color:#475569">${escaparHtml(empresa.direccion || "Dirección no registrada")}</div></div>
      </header>
      <h2 style="font-size:16px;margin:20px 0 6px">Reporte operativo por empresa</h2>
      <p style="font-size:11px;color:#475569;margin:0 0 14px">Período: ${escaparHtml(desde)} al ${escaparHtml(hasta)}</p>
      <table style="width:100%;border-collapse:collapse;font-size:12px">
        <tbody>
          <tr><td>Cotizaciones</td><td>${resumen.cantidadCotizaciones}</td></tr>
          <tr><td>Monto cotizado (GTQ)</td><td>${escaparHtml(formatoMoneda(resumen.totalCotizado))}</td></tr>
          <tr><td>Reservas activas</td><td>${resumen.cantidadReservas}</td></tr>
          <tr><td>Monto de reservas activas (GTQ)</td><td>${escaparHtml(formatoMoneda(resumen.totalReservas))}</td></tr>
          <tr><td>Facturas vigentes</td><td>${resumen.cantidadFacturas}</td></tr>
          ${facturas}
        </tbody>
      </table>
      <p style="font-size:9px;color:#64748B;margin-top:18px">Cotizaciones filtradas por creación; reservas por fecha de inicio; facturas por fecha de emisión. Datos limitados a la empresa activa.</p>
    </div>`;
    const nombreArchivo = nombre.normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[^a-zA-Z0-9_-]+/g, "_");
    void generarPDF({
      html,
      css: "td{padding:9px;border-bottom:1px solid #E2E8F0}td:last-child{text-align:right;font-weight:700}",
      filename: `Reporte_${nombreArchivo}_${desde}_${hasta}.pdf`,
    });
  };

  return (
    <div style={{ padding: 20, display: "flex", flexDirection: "column", gap: 16 }}>
      <div>
        <h2 style={{ color: T.txt, margin: "0 0 6px" }}>Reportes</h2>
        <div style={{ color: T.sub, fontSize: 13 }}>
          {empresaNombre || "Empresa activa"} · Cotizaciones por creación, reservas por fecha de inicio y facturas por emisión.
        </div>
      </div>

      <div style={{ ...S.card, display: "flex", flexWrap: "wrap", alignItems: "end", gap: 12 }}>
        <label style={{ flex: "1 1 170px", color: T.sub, fontSize: 11 }}>
          DESDE
          <input style={{ ...S.inp, display: "block", marginTop: 5 }} type="date" value={desde} onChange={e => setDesde(e.target.value)} />
        </label>
        <label style={{ flex: "1 1 170px", color: T.sub, fontSize: 11 }}>
          HASTA
          <input style={{ ...S.inp, display: "block", marginTop: 5 }} type="date" value={hasta} onChange={e => setHasta(e.target.value)} />
        </label>
        <button onClick={generar} disabled={cargando} style={{ ...S.btn("primary"), minHeight: 40 }}>
          {cargando ? "Generando..." : "Generar reporte"}
        </button>
        {resumen && <button onClick={exportarPdf} style={{ ...S.btn("ghost"), minHeight: 40 }}>Exportar PDF</button>}
      </div>

      {cargando && <div style={{ color: T.sub, padding: 20 }}>Cargando todos los registros del período…</div>}
      {resumen && (
        <div style={{ display: "flex", flexWrap: "wrap", gap: 12 }}>
          <Tarjeta titulo="Cotizaciones" valor={resumen.cantidadCotizaciones} detalle={`Total cotizado: ${formatoMoneda(resumen.totalCotizado)}`} />
          <Tarjeta titulo="Reservas activas" valor={resumen.cantidadReservas} detalle={`Total reservado: ${formatoMoneda(resumen.totalReservas)}`} />
          <Tarjeta titulo="Facturas vigentes" valor={resumen.cantidadFacturas} detalle="Excluye borradores, anuladas y canceladas" />
          {Object.entries(resumen.totalesFacturas).map(([moneda, total]) => (
            <Tarjeta key={moneda} titulo={`Facturación vigente (${moneda})`} valor={formatoMoneda(total, moneda)} />
          ))}
          {!resumen.cantidadCotizaciones && !resumen.cantidadReservas && !resumen.cantidadFacturas && (
            <div style={{ width: "100%", color: T.sub, padding: 12 }}>No hay registros para este período y empresa.</div>
          )}
        </div>
      )}
      {datos && resumen && (
        <div style={{ color: T.mut, fontSize: 11 }}>
          Empresa: {datos.empresa.nombre || empresaNombre} · Período: {desde} a {hasta}. Consultas paginadas sin truncar resultados.
        </div>
      )}
    </div>
  );
}
