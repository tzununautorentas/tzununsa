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
3. Ya existe `uq_asientos_identidad`, pero era parcial para `estado='activo'`; la migración 4.3A amplía la unicidad para que un evento de origen no se contabilice de nuevo después de una reversa. Para asientos manuales se añade `idempotency_key` y huella del contenido.
4. `asientos_contables.empresa_id` admitía NULL; 4.3A lo hace obligatorio y sustituye la FK simple de líneas por una FK compuesta `(asiento_id, empresa_id)`, evitando mezclar empresas.
5. Las políticas RLS anteriores permitían DML directo de `authenticated`. En 4.3A se retira INSERT/UPDATE/DELETE directo sobre cabeceras y líneas; las escrituras pasan por RPC transaccionales.
6. Se reutiliza el rol existente `financial_executor` (NOLOGIN, NOINHERIT, NOBYPASSRLS), con permisos mínimos y políticas RLS explícitas para el módulo contable.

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

## 8. Avance ejecutado — FASE 4.3A

**Implementado en la rama y aplicado únicamente en Supabase PRUEBAS:**

- `sql/migracion_fase_4_3a_asientos_atomicos.sql`.
- RPC `api_guardar_asiento_manual`: cabecera y líneas en una sola transacción, validación de empresa/cuentas/importes y clave idempotente con huella de contenido.
- RPC `api_reversar_asiento`: crea asiento inverso balanceado, marca el original como `reversado` y devuelve la misma reversa ante reintentos.
- Integridad de empresa en las líneas y prohibición de borrado directo por `authenticated`.
- `src/pages/Contabilidad.jsx` usa las RPC para registrar y reversar; ya no inserta cabecera/líneas por separado ni actualiza el estado directamente.

**Validación PRUEBAS:** la prueba transaccional ejecutó alta, reintento idempotente, reversa, reintento de reversa y comprobación de balance. Todos los datos temporales se revirtieron. Los conteos finales siguen en cero asientos y cero líneas. El catálogo de cuentas de PRUEBAS está vacío, por lo que falta una prueba de interfaz con cuentas configuradas.

**Seguridad verificada en PRUEBAS:** funciones propiedad de `financial_executor`, `SECURITY DEFINER`, `search_path` fijo; ejecución permitida a `authenticated`, denegada a `anon`; DML directo de `authenticated` denegado en ambas tablas contables.

**Producción:** sin cambios de FASE 4.3.

## 9. Avance ejecutado — FASE 4.3B

**Estructura aplicada únicamente en PRUEBAS:**

- Se añadió `cuentas_bancarias.cuenta_contable_id` como vínculo opcional con el catálogo contable.
- Un trigger valida que la cuenta contable exista, esté activa y pertenezca a la misma empresa que la cuenta bancaria.
- Se creó `reglas_contables`, configurable por empresa, evento, categoría y orden; cada línea define cuenta, debe/haber, fuente de importe y factor.
- RLS habilitado: `authenticated` puede consultar; solo `super_admin` puede insertar/actualizar; `financial_executor` puede leer; `anon` no tiene acceso. No se concede DELETE ni TRUNCATE.
- Trigger de reglas valida que la cuenta esté activa y sea de la misma empresa.
- Prueba transaccional de vínculo banco-cuenta y regla ejecutada y revertida; no quedaron cuentas bancarias mapeadas ni reglas de prueba.

## 10. Avance ejecutado — FASE 4.3C

**RPC aplicada únicamente en PRUEBAS:** `api_contabilizar_evento(empresa_id, origen_tipo, origen_id, evento_tipo)`.

- Valida empresa, origen y estado del evento antes de contabilizar.
- Resuelve reglas específicas por categoría o reglas generales.
- Resuelve cuentas fijas y cuentas bancarias dinámicas mediante `cuentas_bancarias.cuenta_contable_id`.
- Admite factura certificada, pago recibido, ingreso bancario, egreso bancario y transferencia interna por par ligado.
- Rechaza movimientos bancarios que ya pertenecen a un pago para evitar doble contabilización.
- Verifica debe/haber y crea cabecera y líneas en una sola transacción.
- Idempotencia por empresa + origen + evento; una reversa no libera la identidad del evento.
- No ejecuta backfill ni procesa registros históricos.

**Prueba transaccional PRUEBAS:** se creó un pago sintético dentro de una subtransacción, se contabilizó con cuenta bancaria dinámica, se repitió la solicitud para comprobar idempotencia, se verificó el asiento balanceado y se generó su reversa. El bloque se revirtió; no quedó ningún pago, movimiento, cuenta, regla ni asiento de prueba.

**Hallazgo separado de FASE 4.2:** `financial_executor` no tiene `USAGE` sobre el esquema `auth`, pero la RPC existente `api_registrar_pago_recibido` invoca `auth.uid()` directamente. En PRUEBAS se reprodujo `permission denied for schema auth`; producción muestra la misma combinación de propietario/permisos. No modifiqué esa RPC ni producción. Debe corregirse de forma separada antes de depender de esa RPC en producción.

## 11. Hallazgos para la siguiente integración

1. En producción existen 7 cuentas bancarias activas y ninguna tiene hoy vínculo a una cuenta del catálogo contable. El nuevo campo permite crear ese vínculo, pero todavía no se asignó ninguno.
2. El catálogo de Transportes Tz’unun tiene 47 cuentas: activos, pasivos, patrimonio, ingresos, costos y gastos. No se copiaron datos a PRUEBAS.
3. La configuración de empresa muestra `tasa_iva = 0`; las facturas con régimen `PEQUENIO` registran `impuestos = 0`, mientras el catálogo sí contiene una cuenta de impuesto de pequeño contribuyente por pagar. No se debe inventar una regla tributaria ni calcular ese 5% a partir de `facturas.impuestos`.
4. Antes de activar la contabilización de facturas/pagos, debe quedar aprobada la base y el momento de reconocimiento de ese impuesto. Las reglas quedan sin datos iniciales hasta validar el tratamiento.

## 12. Próximo trabajo técnico

1. Confirmar CI sobre la última revisión de la rama.
2. Construir RPC `api_contabilizar_evento` para facturas certificadas, pagos, movimientos bancarios y transferencias; debe validar origen, empresa, estado, reglas activas y balance antes de crear el asiento.
3. Añadir la interfaz de configuración de reglas y asignación de cuentas contables a las cuentas bancarias.
4. Definir y validar las reglas tributarias del régimen pequeño contribuyente antes de activar ese evento.
5. Mantener PRUEBAS como único destino de validación; producción solo después de revisión y autorización.
