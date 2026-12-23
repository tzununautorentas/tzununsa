# FASE 4.3 — Motor de contabilización automática

**Estado:** iniciada en rama de trabajo; diagnóstico de producción completado.  
**Base:** `main` en `451cd1535dc327d53b7af8f05987495ce50676ef`.  
**Rama:** `fase4-3-motor-contabilizacion`.  
**Empresa piloto:** Transportes Tz’unun.

## 1. Objetivo

Convertir los eventos operativos y financieros confirmados en asientos contables completos, balanceados, atómicos e idempotentes, respetando empresa, origen y tipo de evento. La conciliación bancaria y los estados financieros avanzados continúan después de esta fase.

## 2. Línea base verificada en producción (solo lectura)

| Elemento | Estado observado |
|---|---:|
| Cuentas contables | 47 |
| Asientos contables | 0 |
| Líneas contables | 0 |
| Facturas | 85 |
| Pagos recibidos | 7 |
| Movimientos bancarios | 36 |

El catálogo actual contiene cuentas de activo, pasivo, patrimonio, ingresos, costos y gastos. No se generarán asientos retroactivos para los registros existentes como parte de la activación inicial.

## 3. Hallazgos técnicos que condicionan la implementación

1. El módulo `Contabilidad.jsx` registra primero la cabecera del asiento y después sus líneas mediante solicitudes REST separadas. Si falla una línea, puede quedar un asiento incompleto. Debe migrarse a una operación transaccional.
2. La base ya dispone de `origen_tipo`, `origen_id` y `evento_tipo` en `asientos_contables`; no agregar de nuevo `evento_tipo`.
3. No existe actualmente una restricción única que garantice idempotencia por evento.
4. `asientos_contables.empresa_id` admite NULL; las líneas sí exigen `empresa_id`. Debe reforzarse la integridad entre cabecera, línea y cuenta.
5. Las políticas RLS actuales permiten DELETE en asientos y líneas. Esto contradice la regla del ERP de conservar registros anulados/reversados y requiere sustituir borrado por reversa controlada.
6. Las tablas contables tienen RLS y políticas por empresas autorizadas. La nueva API debe conservar y reforzar ese aislamiento.

## 4. Diseño objetivo

### 4.1 Clave idempotente

Para asientos automáticos, garantizar una sola contabilización por:

`(empresa_id, origen_tipo, origen_id, evento_tipo)`

La protección debe estar en PostgreSQL mediante índice/restricción única, no solamente en React.

### 4.2 Operación transaccional

Crear una RPC segura que, en una sola transacción:

- valide sesión y autorización de la empresa;
- compruebe que el evento de origen existe, está en estado contabilizable y pertenece a la empresa;
- obtenga reglas de cuentas configuradas para esa empresa y evento;
- calcule y valide debe/haber, importes positivos y moneda;
- cree cabecera y líneas juntas;
- impida duplicados por reintento;
- devuelva el asiento ya creado si el mismo evento se procesa nuevamente;
- registre errores sin dejar asientos parciales.

La función privilegiada debe usar un rol dedicado sin login ni bypass RLS, con `search_path` fijo y permisos mínimos. No modificar las RPC financieras ya protegidas de FASE 4.2.

### 4.3 Reglas contables configurables

No codificar UUID ni códigos de cuenta en React. Las reglas deben configurarse por empresa y validarse contra cuentas activas del catálogo.

Eventos iniciales a cubrir, sujetos a validación contable antes de activarlos:

- emisión/certificación de factura;
- registro de pago recibido;
- egreso bancario;
- ingreso bancario no originado por pago de factura;
- transferencia bancaria interna;
- anulación o reversión de una operación previamente contabilizada.

Las cuentas y el tratamiento de impuestos deben salir de la configuración aprobada para Transportes Tz’unun. No asumir que todo ingreso o factura usa el mismo tratamiento tributario.

### 4.4 Integridad y conservación

- No borrar asientos contabilizados ni sus líneas.
- Anulaciones mediante asiento inverso y referencia al original.
- No permitir editar líneas de asientos contabilizados.
- Validar que todas las líneas pertenezcan a la misma empresa que la cabecera y que las cuentas pertenezcan a esa empresa o a un catálogo global expresamente autorizado.
- Validar igualdad de debe y haber dentro de la transacción.

## 5. Alcance de implementación

1. Migración de integridad contable e idempotencia.
2. Tabla de configuración/reglas contables por empresa y evento.
3. RPC transaccional para contabilización automática.
4. RPC transaccional para asientos manuales del módulo Contabilidad.
5. Integración de eventos nuevos de Facturas, Pagos y Banca con el motor.
6. Pantalla de configuración y trazabilidad del asiento generado.
7. Pruebas automatizadas y revisión de aislamiento multiempresa.

## 6. Exclusiones y controles

- No ejecutar backfill de las 85 facturas, 7 pagos ni 36 movimientos existentes sin autorización específica.
- No generar transacciones ficticias ni repetir pruebas de ingreso, egreso o transferencia de FASE 4.2 ya aprobadas.
- No modificar producción durante desarrollo y validación en PRUEBAS.
- No alterar las RPC de FASE 4.2 que ya están protegidas.
- No modificar `AUDITORIA_CONTABILIDAD_FLUJO.md`.
- Conciliación bancaria y estados financieros avanzados quedan para la etapa posterior.

## 7. Criterios de aceptación

- Un evento válido produce un asiento completo y balanceado.
- Repetir la misma solicitud no duplica el asiento.
- Un error en cualquier línea revierte toda la operación.
- Una empresa no puede contabilizar eventos ni usar cuentas de otra empresa.
- Un evento no contabilizable o ya anulado es rechazado.
- Las reversiones conservan trazabilidad y no borran el original.
- El flujo manual también guarda cabecera y líneas de forma atómica.
- Los casos de prueba se ejecutan en PRUEBAS; producción solo recibe el despliegue después de revisión y autorización.

## 8. Próximo trabajo técnico

Completar el diseño de las reglas contables para los eventos iniciales y construir la primera migración/RPC en esta rama, sin desplegar a producción. Las decisiones sobre cuentas de ingreso, cuentas por cobrar, bancos, costos/gastos e impuestos deben quedar en configuración por empresa y no en código fijo.
