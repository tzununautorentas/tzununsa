-- ============================================================================
-- VALIDACION PREVIA — MIGRACION CONTRATOS + tasa_eur
-- ============================================================================
-- Ejecutar solamente contra Supabase PRUEBAS.
-- Exclusivamente SELECT/lectura. No modifica datos ni estructura.
-- No llama RPC ni reserva correlativos.
-- ============================================================================

-- 1. IDENTIDAD DE LAS TRES EMPRESAS
-- ESPERADO:
--   Exactamente una fila por cada nombre objetivo, con id, nombre, NIT,
--   direccion y datos identidad visibles.
-- BLOQUEA:
--   Faltante, duplicado o nombre distinto que impida identificar las tres
--   empresas. No inferir ni reasignar registros.
SELECT id, nombre, nit, direccion, telefono, email
FROM public.empresas
WHERE nombre IN (
  'Transportes Tz''unun',
  'Servicios Múltiples Tz''unun',
  'Transportes R&G'
)
ORDER BY nombre;

-- Resultado complementario: empresas existentes relacionadas con el ERP.
-- BLOQUEA: más de una fila con el mismo nombre objetivo o menos de tres filas.
SELECT nombre, count(*) AS cantidad
FROM public.empresas
WHERE nombre IN (
  'Transportes Tz''unun',
  'Servicios Múltiples Tz''unun',
  'Transportes R&G'
)
GROUP BY nombre
ORDER BY nombre;

-- 2. VINCULOS usuario_empresas
-- ESPERADO:
--   Se muestran perfiles activos, empresas autorizadas y roles asignados.
-- BLOQUEA:
--   usuario_empresas inexistente, tipos incorrectos, vínculos inactivos
--   esperados activos, usuario sin auth_id o rol sin nombre.
SELECT us.id AS usuario_sistema_id,
       us.auth_id,
       us.nombre,
       us.email,
       us.activo AS usuario_activo,
       ue.empresa_id,
       e.nombre AS empresa,
       ue.rol_id,
       r.nombre AS rol,
       r.permisos,
       ue.activo AS vinculo_activo
FROM public.usuario_empresas ue
JOIN public.usuarios_sistema us ON us.id = ue.usuario_id
JOIN public.empresas e ON e.id = ue.empresa_id
JOIN public.roles r ON r.id = ue.rol_id
ORDER BY e.nombre, us.email;

-- Superadministradores por vínculo activo.
-- ESPERADO: la semántica aprobada coincide con rol super_admin o permisos.todo=true.
-- BLOQUEA: un vínculo activo sin rol resoluble o superadmin sin acceso esperado.
SELECT us.id AS usuario_sistema_id,
       us.auth_id,
       us.nombre,
       us.email,
       us.activo AS usuario_activo,
       ue.empresa_id,
       e.nombre AS empresa,
       r.nombre AS rol,
       r.permisos,
       ue.activo AS vinculo_activo
FROM public.usuario_empresas ue
JOIN public.usuarios_sistema us ON us.id = ue.usuario_id
JOIN public.empresas e ON e.id = ue.empresa_id
JOIN public.roles r ON r.id = ue.rol_id
WHERE ue.activo
  AND us.activo
  AND (
    r.nombre = 'super_admin'
    OR coalesce(r.permisos ->> 'todo', 'false') = 'true'
  )
ORDER BY us.email, e.nombre;

-- Compatibilidad estructural de usuario_empresas.
-- ESPERADO:
--   usuario_id bigint, empresa_id uuid, rol_id bigint, activo boolean.
-- BLOQUEA si algún tipo coincide distinto o falta alguna columna.
SELECT table_name, column_name, data_type, is_nullable
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name IN ('usuario_empresas','usuarios_sistema','roles')
  AND column_name IN (
    'usuario_id','empresa_id','rol_id','activo','auth_id',
    'nombre','permisos','id','email'
  )
ORDER BY table_name, ordinal_position;

-- 3. APLICACION DE FASE 3.6
-- ESPERADO:
--   las dos funciones SECURITY DEFINER existen.
-- BLOQUEA:
--   cualquiera no existe o no es SECURITY DEFINER.
SELECT p.proname AS funcion,
       pg_get_function_identity_arguments(p.oid) AS argumentos,
       p.prosecdef AS security_definer,
       p.provolatile AS volatilidad,
       pg_get_functiondef(p.oid) AS definicion
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'authz'
  AND p.proname IN ('empresas_autorizadas','es_super_admin')
ORDER BY p.proname;

-- FASE 3.6: RLS activa en tablas críticas.
-- ESPERADO:
--   relrowsecurity=true en empresas, usuarios_sistema, usuario_empresas,
--   roles y contratos.
-- BLOQUEA:
--   alguna tabla crítica con RLS false o función principal ausente.
SELECT c.relname AS tabla,
       c.relrowsecurity AS rls_activa,
       c.relforcerowsecurity AS rls_forzada
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relname IN (
    'empresas','usuarios_sistema','usuario_empresas','roles','contratos'
  )
ORDER BY c.relname;

-- FASE 3.6: políticas exactas críticas.
-- ESPERADO:
--   cuatro políticas tz36_* por tabla crítica: select, insert, update, delete.
-- BLOQUEA:
--   políticas faltantes, políticas adicionales no tz36_* o nombres distintos.
SELECT tablename,
       policyname,
       cmd,
       permissive,
       qual,
       with_check
FROM pg_policies
WHERE schemaname = 'public'
  AND tablename IN (
    'empresas','usuarios_sistema','usuario_empresas','roles','contratos'
  )
ORDER BY tablename, policyname;

-- Conteo de políticas por tabla crítica.
-- ESPERADO: empresas/usuarios_sistema/usuario_empresas/roles/contratos con 4.
-- BLOQUEA si no se cuentan cuatro políticas tz36_* exactas.
SELECT tablename, count(*) AS cantidad
FROM pg_policies
WHERE schemaname = 'public'
  AND tablename IN (
    'empresas','usuarios_sistema','usuario_empresas','roles','contratos'
  )
  AND policyname LIKE 'tz36_%'
GROUP BY tablename
ORDER BY tablename;

-- Políticas fuera del prefijo FASE 3.6.
-- ESPERADO: cero filas.
-- BLOQUEA: cualquier fila distinta de una política conocida/previamente aprobada.
SELECT tablename, policyname, cmd, permissive
FROM pg_policies
WHERE schemaname = 'public'
  AND tablename IN (
    'empresas','usuarios_sistema','usuario_empresas','roles','contratos'
  )
  AND policyname NOT LIKE 'tz36_%'
ORDER BY tablename, policyname;

-- 4. APLICACION DE NUMERACION ATOMICA ANTERIOR
-- ESPERADO:
--   existe public.api_siguiente_numero(text,uuid).
--   existe authz.siguiente_numero(text,uuid).
--   wrapper INVOKER y núcleo DEFINER.
-- BLOQUEA:
--   falta cualquiera, wrapper SECURITY DEFINER o núcleo SECURITY INVOKER.
SELECT n.nspname AS esquema,
       p.proname AS funcion,
       pg_get_function_identity_arguments(p.oid) AS argumentos,
       p.prosecdef AS security_definer,
       pg_get_functiondef(p.oid) AS definicion
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE (
    (n.nspname = 'public' AND p.proname = 'api_siguiente_numero')
    OR (n.nspname = 'authz' AND p.proname = 'siguiente_numero')
  )
ORDER BY n.nspname, p.proname;

-- Columnas contador existentes.
-- ESPERADO:
--   ultima_cotizacion, ultima_reserva y ultima_factura ya existen.
--   ultima_contrato puede existir o será creada por la migración.
-- BLOQUEA:
--   faltan las tres columnas precedentes o tienen tipo distinto de text.
SELECT column_name, data_type, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'empresas'
  AND column_name IN (
    'ultima_cotizacion',
    'ultima_reserva',
    'ultima_factura',
    'ultima_contrato',
    'tasa_eur'
  )
ORDER BY column_name;

-- 5. EXISTENCIA Y DEFINICION DE LOS RPC
-- ESPERADO:
--   wrapper público delega al núcleo authz y núcleo contiene módulos
--   cotizaciones, reservas y facturas; después debe añadirse contratos.
-- BLOQUEA:
--   funciones duplicadas, argumentos distintos, wrapper no cualificado
--   o núcleo sin la autorización por empresa.
SELECT n.nspname AS esquema,
       p.proname AS funcion,
       pg_get_function_identity_arguments(p.oid) AS argumentos,
       p.prosecdef AS security_definer,
       pg_get_function_result(p.oid) AS resultado,
       pg_get_functiondef(p.oid) AS definicion
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname IN ('public','authz')
  AND p.proname IN ('api_siguiente_numero','siguiente_numero')
ORDER BY n.nspname, p.proname;

-- 6. PRIVILEGIOS EXECUTE Y USAGE
-- ESPERADO:
--   authenticated ejecuta wrapper y núcleo; tiene USAGE en authz.
--   anon no tiene acceso; PUBLIC no tiene EXECUTE/USAGE.
-- BLOQUEA:
--   anon o PUBLIC con acceso, authenticated sin alguno de los tres privilegios.
SELECT
  has_function_privilege(
    'authenticated','public.api_siguiente_numero(text,uuid)','EXECUTE'
  ) AS authenticated_wrapper_execute,
  has_function_privilege(
    'authenticated','authz.siguiente_numero(text,uuid)','EXECUTE'
  ) AS authenticated_nucleo_execute,
  has_schema_privilege('authenticated','authz','USAGE') AS authenticated_authz_usage,
  has_function_privilege(
    'anon','public.api_siguiente_numero(text,uuid)','EXECUTE'
  ) AS anon_wrapper_execute,
  has_function_privilege(
    'anon','authz.siguiente_numero(text,uuid)','EXECUTE'
  ) AS anon_nucleo_execute,
  has_schema_privilege('anon','authz','USAGE') AS anon_authz_usage,
  has_function_privilege(
    'PUBLIC','public.api_siguiente_numero(text,uuid)','EXECUTE'
  ) AS public_wrapper_execute,
  has_function_privilege(
    'PUBLIC','authz.siguiente_numero(text,uuid)','EXECUTE'
  ) AS public_nucleo_execute,
  has_schema_privilege('PUBLIC','authz','USAGE') AS public_authz_usage;

-- 7. ESTRUCTURA Y TIPOS DE CONTRATOS
-- ESPERADO:
--   contratos existe con empresa_id uuid y numero text.
-- BLOQUEA:
--   tabla ausente, columnas ausentes o tipos distintos.
SELECT table_name, column_name, data_type, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'contratos'
  AND column_name IN (
    'id','empresa_id','numero','tipo','estado','fecha',
    'cliente_id','vehiculo_id','reserva_id','cotizacion_id'
  )
ORDER BY ordinal_position;

-- Presencia exacta de tabla y claves.
-- ESPERADO:
--   contratos=true, empresa_id=true y numero=true.
-- BLOQUEA si cualquiera es false.
SELECT
  to_regclass('public.contratos') IS NOT NULL AS tabla_contratos,
  EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public'
      AND table_name='contratos'
      AND column_name='empresa_id'
      AND data_type='uuid'
  ) AS empresa_id_uuid,
  EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public'
      AND table_name='contratos'
      AND column_name='numero'
      AND data_type='text'
  ) AS numero_text;

-- 8. CONTADORES DE CUATRO MODULOS POR EMPRESA
-- ESPERADO:
--   una fila por empresa con valores independientes de cotizaciones, reservas,
--   facturas y contratos. NULL puede ser normal solo antes de inicialización.
-- BLOQUEA:
--   contador faltante, tipo no text o un valor compartido automáticamente
--   sin explicar una política histórica.
SELECT e.id,
       e.nombre,
       e.ultima_cotizacion,
       e.ultima_reserva,
       e.ultima_factura,
       e.ultima_contrato,
       e.tasa_eur
FROM public.empresas e
ORDER BY e.nombre;

-- Tabla de columnas disponibles de contadores.
-- ESPERADO:
--   cuatro nombres, todos de tipo text.
-- BLOQUEA: ausencia o tipo distinto.
SELECT column_name, data_type, is_nullable
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'empresas'
  AND column_name IN (
    'ultima_cotizacion',
    'ultima_reserva',
    'ultima_factura',
    'ultima_contrato'
  )
ORDER BY column_name;

-- 9. MAXIMOS HISTORICOS DE NUMERACION
-- Cotizaciones por empresa.
-- ESPERADO: máximo terminal numérico por empresa.
-- BLOQUEA: correlativos que no sean finales o contadores inferiores al máximo.
SELECT empresa_id,
       max((regexp_match(numero, '([0-9]+)$'))[1]::bigint) AS max_cotizacion
FROM public.cotizaciones
WHERE numero IS NOT NULL
  AND numero ~ '([0-9]+)$'
GROUP BY empresa_id
ORDER BY empresa_id;

-- Reservas por empresa.
-- ESPERADO: máximo terminal numérico por empresa.
SELECT empresa_id,
       max((regexp_match(numero, '([0-9]+)$'))[1]::bigint) AS max_reserva
FROM public.reservas
WHERE numero IS NOT NULL
  AND numero ~ '([0-9]+)$'
GROUP BY empresa_id
ORDER BY empresa_id;

-- Facturas por empresa.
-- Usa numero como correlativo principal verificable sin depender de otras
-- columnas opcionales.
-- ESPERADO: máximo terminal numérico por empresa.
-- BLOQUEA: contador inferior al máximo usado por facturación.
SELECT empresa_id,
       max((regexp_match(numero, '([0-9]+)$'))[1]::bigint) AS max_factura_numero
FROM public.facturas
WHERE numero IS NOT NULL
  AND numero ~ '([0-9]+)$'
GROUP BY empresa_id
ORDER BY empresa_id;

-- Presencia opcional de numero_factura.
-- ESPERADO: si existe, documentar su uso y validar los máximos por separado.
-- BLOQUEA: si existe y no coincide con el flujo fiscal aprobado.
SELECT column_name, data_type, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema='public'
  AND table_name='facturas'
  AND column_name='numero_factura';

-- Contratos por empresa.
-- ESPERADO: máximo terminal numérico por empresa.
-- BLOQUEA:
--   contador inferior al máximo histórico, sin contratos no aplica.
SELECT empresa_id,
       max((regexp_match(numero, '([0-9]+)$'))[1]::bigint) AS max_contrato
FROM public.contratos
WHERE numero IS NOT NULL
  AND numero ~ '([0-9]+)$'
GROUP BY empresa_id
ORDER BY empresa_id;

-- Cobertura contractual: contador contra máximo histórico.
-- ESPERADO: contador_cubierto=true en todas las empresas.
-- BLOQUEA: false en cualquier empresa con contratos históricos.
WITH maximos AS (
  SELECT empresa_id,
         max((regexp_match(numero, '([0-9]+)$'))[1]::bigint) AS max_n
  FROM public.contratos
  WHERE numero IS NOT NULL
    AND numero ~ '([0-9]+)$'
  GROUP BY empresa_id
)
SELECT e.id,
       e.nombre,
       e.ultima_contrato,
       coalesce(m.max_n,0) AS max_historico,
       coalesce(
         nullif(regexp_replace(coalesce(e.ultima_contrato,''), '[^0-9]','','g'),'')::bigint,
         0
       ) >= coalesce(m.max_n,0) AS contador_cubierto
FROM public.empresas e
LEFT JOIN maximos m ON m.empresa_id = e.id
ORDER BY e.nombre;

-- Cobertura de otros contadores contra históricos.
-- ESPERADO: true cuando existe un máximo histórico comparable.
-- BLOQUEA: false si el contador es inferior al máximo utilizado.
WITH cot AS (
  SELECT empresa_id, max((regexp_match(numero,'([0-9]+)$'))[1]::bigint) AS max_n
  FROM public.cotizaciones
  WHERE numero IS NOT NULL AND numero ~ '([0-9]+)$'
  GROUP BY empresa_id
),
res AS (
  SELECT empresa_id, max((regexp_match(numero,'([0-9]+)$'))[1]::bigint) AS max_n
  FROM public.reservas
  WHERE numero IS NOT NULL AND numero ~ '([0-9]+)$'
  GROUP BY empresa_id
),
fac AS (
  SELECT empresa_id, max((regexp_match(numero,'([0-9]+)$'))[1]::bigint) AS max_n
  FROM public.facturas
  WHERE numero IS NOT NULL
    AND numero ~ '([0-9]+)$'
  GROUP BY empresa_id
)
SELECT e.nombre,
       coalesce(
         nullif(regexp_replace(coalesce(e.ultima_cotizacion,''),'[^0-9]','','g'),'')::bigint,
         0
       ) >= coalesce(cot.max_n,0) AS cotizaciones_cubiertas,
       coalesce(
         nullif(regexp_replace(coalesce(e.ultima_reserva,''),'[^0-9]','','g'),'')::bigint,
         0
       ) >= coalesce(res.max_n,0) AS reservas_cubiertas,
       coalesce(
         nullif(regexp_replace(coalesce(e.ultima_factura,''),'[^0-9]','','g'),'')::bigint,
         0
       ) >= coalesce(fac.max_n,0) AS facturas_cubiertas
FROM public.empresas e
LEFT JOIN cot ON cot.empresa_id=e.id
LEFT JOIN res ON res.empresa_id=e.id
LEFT JOIN fac ON fac.empresa_id=e.id
ORDER BY e.nombre;

-- 10. DUPLICADOS POR EMPRESA Y MODULO
-- Cotizaciones.
-- ESPERADO: cero filas.
-- BLOQUEA: cualquier fila si se exige el índice único correspondiente.
SELECT empresa_id, numero, count(*) AS repeticiones
FROM public.cotizaciones
WHERE numero IS NOT NULL AND btrim(numero) <> ''
GROUP BY empresa_id, numero
HAVING count(*) > 1
ORDER BY repeticiones DESC, empresa_id, numero;

-- Reservas.
-- ESPERADO: cero filas.
SELECT empresa_id, numero, count(*) AS repeticiones
FROM public.reservas
WHERE numero IS NOT NULL AND btrim(numero) <> ''
GROUP BY empresa_id, numero
HAVING count(*) > 1
ORDER BY repeticiones DESC, empresa_id, numero;

-- Facturas por numero principal.
-- ESPERADO: cero filas.
SELECT empresa_id, numero, count(*) AS repeticiones
FROM public.facturas
WHERE numero IS NOT NULL AND btrim(numero) <> ''
GROUP BY empresa_id, numero
HAVING count(*) > 1
ORDER BY repeticiones DESC, empresa_id, numero;

-- Contratos.
-- ESPERADO: cero filas.
-- BLOQUEA la creación del índice único de contratos; la migración omite el índice.
SELECT empresa_id, numero, count(*) AS repeticiones
FROM public.contratos
WHERE numero IS NOT NULL AND btrim(numero) <> ''
GROUP BY empresa_id, numero
HAVING count(*) > 1
ORDER BY repeticiones DESC, empresa_id, numero;

-- 11. RLS Y POLITICAS
-- Estado completo de RLS y policies.
-- ESPERADO:
--   estructura FASE 3.6 aplicada; cero policies desconocidas críticas.
-- BLOQUEA:
--   RLS apagada, ausencia de policy exacta o policy ajena sin aprobación.
SELECT c.relname AS tabla,
       c.relrowsecurity AS rls_activa,
       c.relforcerowsecurity AS rls_forzada,
       coalesce(p.politicas,0) AS politicas
FROM pg_class c
JOIN pg_namespace n ON n.oid=c.relnamespace
LEFT JOIN (
  SELECT tablename,count(*) AS politicas
  FROM pg_policies
  WHERE schemaname='public'
  GROUP BY tablename
) p ON p.tablename=c.relname
WHERE n.nspname='public'
  AND c.relname IN (
    'empresas','usuarios_sistema','usuario_empresas','roles','contratos',
    'cotizaciones','reservas','facturas'
  )
ORDER BY c.relname;

-- Nombres exactos esperados de políticas FASE 3.6.
-- ESPERADO: 4 por tabla crítica.
SELECT tablename, policyname
FROM pg_policies
WHERE schemaname='public'
  AND tablename IN (
    'empresas','usuarios_sistema','usuario_empresas','roles','contratos'
  )
  AND policyname LIKE 'tz36_%'
ORDER BY tablename, policyname;

-- 12. INDICES EXISTENTES Y DEFINICIONES
-- Índices de contratos.
-- ESPERADO: se identifica cualquier índice sobre empresa_id/numero.
-- BLOQUEA:
--   índice igual a ux_contratos_empresa_numero con definición incompatible,
--   o duplicados existentes que impidan crear el índice único.
SELECT schemaname, tablename, indexname, indexdef
FROM pg_indexes
WHERE schemaname='public'
  AND tablename='contratos'
ORDER BY indexname;

-- Índices únicos ya existentes por empresa y número en módulos.
-- ESPERADO:
--   se revisan nombres y definiciones sin asumir que existen.
-- BLOQUEA:
--   índice aparentemente distinto que impida crear uno nuevo o duplicados reales.
SELECT schemaname, tablename, indexname, indexdef
FROM pg_indexes
WHERE schemaname='public'
  AND tablename IN ('contratos','cotizaciones','reservas','facturas')
  AND (
    indexdef ILIKE '%empresa_id%'
    OR indexdef ILIKE '%numero%'
  )
ORDER BY tablename, indexname;

-- Índice contractual esperado tras la migración.
-- ESPERADO antes: 0 filas.
-- ESPERADO después: 1 fila, única, con WHERE numero IS NOT NULL AND btrim(numero) <> ''.
-- BLOQUEA antes si el nombre existe con definición distinta.
-- En presencia de duplicados históricos, puede legítimamente mantenerse en cero.
SELECT indexname, indexdef
FROM pg_indexes
WHERE schemaname='public'
  AND tablename='contratos'
  AND indexname='ux_contratos_empresa_numero';

-- Configuración EUR por empresa.
-- ESPERADO:
--   columna tasa_eur existe o se autoriza su creación.
--   Los valores NULL bloquean conversiones EUR hasta configurarse.
-- BLOQUEA:
--   ejecutar EUR sin valor válido si la operación requiere conversión.
SELECT column_name, data_type, column_default
FROM information_schema.columns
WHERE table_schema='public'
  AND table_name='empresas'
  AND column_name='tasa_eur';

SELECT id, nombre, tasa_eur
FROM public.empresas
ORDER BY nombre;

-- ============================================================================
-- LISTA FINAL DE COMPROBACION ANTES DE AUTORIZAR
-- ============================================================================
-- [ ] Las tres empresas existen una vez y conservan su identidad histórica.
-- [ ] usuario_empresas contiene solo vínculos autorizados y roles resolubles.
-- [ ] FASE 3.6 tiene RLS activa y las cuatro políticas tz36_* esperadas.
-- [ ] No existen políticas desconocidas críticas sin aprobación.
-- [ ] authz.empresas_autorizadas y authz.es_super_admin existen como DEFINER.
-- [ ] public.api_siguiente_numero existe como SECURITY INVOKER.
-- [ ] authz.siguiente_numero existe como SECURITY DEFINER.
-- [ ] authenticated tiene EXECUTE sobre ambos RPC y USAGE sobre authz.
-- [ ] anon y PUBLIC no tienen EXECUTE ni USAGE sobre numeración.
-- [ ] contratos tiene empresa_id uuid y numero text.
-- [ ] cotizaciones, reservas y facturas conservan sus columnas contadoras.
-- [ ] Los tres contadores existentes no están por debajo de máximos históricos.
-- [ ] No existen contratos cuyo máximo histórico haga insuficiente ultima_contrato.
-- [ ] No existen duplicados por empresa y numero en contratos.
-- [ ] Si existen duplicados en contratos, la migración debe omitirse hasta resolución.
-- [ ] No existe ux_contratos_empresa_numero con definición incompatible.
-- [ ] tasa_eur queda sin default fijo y sin modificar valores históricos existentes.
-- [ ] La huella de contratos y sus conteos se registraron antes de ejecutar.
-- ============================================================================
-- BLOQUEAR la migración si falla cualquier columna crítica, función crítica,
-- privilegio crítico, RLS crítica, tipo UUID/TEXT, duplicado de contrato
-- insuperable o contador histórico inferior al máximo registrado.
-- ============================================================================
