# Diagnóstico y plan multiempresa: alcance de tres empresas

Fecha de actualización: 2026-12-10

## Alcance confirmado

La plataforma debe operar con una sola aplicación e infraestructura para:

1. Transportes Tz'unun.
2. Servicios Múltiples Tz'unun.
3. Transportes R&G.

El acceso a cada empresa depende de sus vínculos autorizados. No se debe copiar la identidad, configuración, numeración, cuentas ni relaciones de una empresa a otra.

## Diagnóstico del frontend

- El selector recibe la lista de empresas autorizadas mediante `getEmpresasAutorizadas()`, que resuelve `usuarios_sistema` y `usuario_empresas`. No tiene un límite de dos empresas; con tres o más opciones muestra el selector.
- El contexto activo es el `empresa_id` usado por los módulos. El aislamiento del cliente se centraliza en `empresaScope.js`: filtra lecturas y escrituras y rechaza payloads cuyo `empresa_id` no coincide con la empresa activa.
- Cotizaciones, reservas y facturas usan el correlativo por empresa soportado por `api_siguiente_numero`.
- Flota, tasas, moneda, condiciones comerciales e identidad documental se consultan desde la empresa activa; no se utiliza una lista fija de vehículos o tarifas de Transportes Tz'unun como sustituto de la flota de otra empresa.
- Facturación ya no genera un número temporal cuando falta el correlativo; los formularios nuevos requieren configuración fiscal válida de la empresa activa. Cotizaciones también bloquea el guardado de registros nuevos si no pudo cargar las tasas de IVA y cambio empresariales.
- `Reportes.jsx` dejó de ser un placeholder: consulta cotizaciones, reservas y facturas por empresa activa y período, pagina los resultados completos y genera totales separados por moneda. El PDF identifica a la empresa con nombre, NIT, dirección y logotipo. Los reportes de banca, gastos y contabilidad aún no están incluidos.
- Las exportaciones PDF compartidas muestran el nombre de la empresa activa en vez de una marca fija. La configuración ya no presenta datos de contacto de Transportes Tz'unun como valores de ejemplo para otra empresa.
- El contrato ya no afirma que todos los vehículos tengan cobertura integral ni precarga deducibles de Transportes Tz'unun; los valores no configurados se refieren a la póliza o anexo.
- La numeración de contratos sigue dependiendo de un identificador local basado en tiempo. No se modificó porque el RPC documentado solo soporta cotizaciones, reservas y facturas; hace falta inspeccionar PRUEBAS antes de preparar soporte de numeración contractual.
- Los errores de carga paginada se notifican en los módulos que usan `usePaginacion`.
- Estos controles del frontend no sustituyen RLS. El usuario y las políticas de base de datos deben seguir limitando consultas y escrituras por empresa y rol.

## Evidencia existente y límites

- El archivo histórico [`migracion_fase_3_2e_r3_3.sql`](../sql/migracion_fase_3_2e_r3_3.sql) documenta, para el contexto de aquella migración, siete cuentas bancarias distribuidas entre las tres empresas: cinco de Transportes Tz'unun, una de Transportes R&G y una de Servicios Múltiples Tz'unun. La migración indica que esas cuentas no debían eliminarse ni reasignarse. Es evidencia histórica del repositorio, **no una verificación del estado actual de la base**. No se incluyen números de cuenta.
- [`migracion_fase_3_6.sql`](../sql/migracion_fase_3_6.sql) contiene el endurecimiento RLS por pertenencia empresarial, y [`migracion_numeracion_atomica.sql`](../sql/migracion_numeracion_atomica.sql) define correlativos para cotizaciones, reservas y facturas. No se ha comprobado si están aplicadas en PRUEBAS.
- El repositorio documenta `roles.permisos` para permisos de módulos y `usuario_empresas` para alcance por empresa. Falta validar en PRUEBAS los vínculos reales, permisos por rol y su correspondencia con RLS.
- No se pudieron consultar filas actuales. El entorno local apunta al proyecto documentado como PRUEBAS, pero solo dispone de la URL y una clave publicable del frontend: una petición anónima devolvió HTTP 401 y una petición con esa clave devolvió HTTP 526. No hay CLI de Supabase ni sesión/JWT de un usuario autorizado de PRUEBAS disponible. No se consultó Producción ni se ejecutó SQL de escritura.

## Inventario pendiente de R&G

No se presume que Transportes R&G comparta los valores ni las relaciones de las otras empresas. Con acceso de lectura a PRUEBAS falta verificar:

- Registro de `empresas`: nombre legal, NIT, dirección, logotipo y demás identidad disponible.
- Configuración fiscal y comercial: tasa de IVA, moneda, tasa de cambio, método de pago y condiciones.
- Vínculos activos en `usuario_empresas`, rol asociado y permisos de módulo en `roles.permisos`.
- Cuentas bancarias, cuentas contables y relaciones con movimientos; solo se necesita identificar existencia, empresa propietaria y vínculos, no leer ni mostrar números completos.
- Clientes, proveedores, vehículos, empleados, cotizaciones, reservas, contratos, facturas, pagos y documentos existentes, incluyendo filas sin empresa o relaciones huérfanas.
- Numeraciones y estado de las funciones/RLS que las protegen.

## Plan de implementación y validación

1. Obtener una sesión/JWT de solo lectura para un usuario autorizado de PRUEBAS, o una exportación redactada de las filas y relaciones anteriores. No solicitar ni usar claves de Producción o `service_role`.
2. Inventariar las tres empresas por ID y documentar sus identidades, configuraciones, vínculos y relaciones existentes. No crear empresas duplicadas ni modificar o reasignar sus datos.
3. Verificar, en PRUEBAS, la pertenencia y permisos de usuarios, cobertura RLS de las tablas existentes, claves foráneas, datos compartidos y funciones de numeración. No debilitar políticas RLS.
4. Comparar cada módulo con el inventario real. Corregir el frontend para que use la configuración de la empresa activa y preparar migraciones de datos/esquema solo si la evidencia del esquema lo requiere. Toda migración debe ser aditiva, revisada y destinada exclusivamente a PRUEBAS.
5. Validar con usuarios autorizados a una o varias empresas: selector, cambio de contexto, consultas y escrituras aisladas, cotizaciones y numeración independiente, clientes, reservas, flota, emisores, cuentas y documentos PDF de cada empresa.
6. Validar también un usuario sin acceso a R&G y confirmar que no pueda consultar ni modificar sus registros. No repetir pruebas funcionales de ingresos, egresos o transferencias bancarias.

## Requisito para continuar la inspección de datos

Se necesita una sesión/JWT autenticada de solo lectura del proyecto PRUEBAS con permiso `SELECT` sobre `empresas`, `usuarios_sistema`, `usuario_empresas`, `roles` y las tablas empresariales necesarias; alternativamente, una exportación redactada de esas relaciones. No compartir secretos en el chat. Hasta contar con esa fuente, el estado de los registros actuales de Transportes R&G debe permanecer como **no verificado**.
