-- ============================================================================
-- VALIDACION PREVIA — MIGRACION CONTRATOS + tasa_eur
-- ============================================================================
-- Ejecutar solamente contra Supabase PRUEBAS.
-- Exclusivamente lectura. No modifica datos ni estructura.
-- No contiene INSERT, UPDATE, DELETE, CREATE, ALTER, DROP, TRUNCATE ni RPC.
-- ============================================================================

-- 1. IDENTIDAD DE LAS TRES EMPRESAS
-- RESULTADO ESPERADO:
--   Tres filas distintas con los nombres y datos institucionales aprobados.
-- BLOQUEO:
--   Menos de tres filas, duplicados de nombre o IDs que no correspondan.
-- ADVERTENCIA:
--   NIT/direccion/logo/telefono/email incompletos deben investigarse antes
--   de aplicar cambios documentales.
SELECT id, nombre, nit, direccion, telefono, email
FROM public.empresas
WHERE nombre IN (
  'Transportes Tz''unun',
  'Servicios Múltiples Tz''unun',
  'Transportes R&G'
)
ORDER BY nombre;

-- Conteo exacto por nombre objetivo.
-- RESULTADO ESPERADO: tres nombres, cantidad 1.
-- BLOQUEO: cantidad distinta de 1 o nombre faltante.
-- RESULTADO INFORMATIVO: lista la identidad persistida; no valida resultados reales.
SELECT nombre, count(*) AS cantidad
FROM public.empresas
WHERE nombre IN (
  'Transportes Tz''unun',
  'Servicios Múltiples Tz''unun',
  'Transportes R&G'
)
GROUP BY nombre
ORDER BY nombre;

-- Validación de nombre duplicado de las tres empresas.
-- RESULTADO ESPERADO: cero filas.
-- BLOQUEO: cualquier duplicado impide elegir identidad inequívoca.
SELECT lower(btrim(nombre)) AS nombre_normalizado, count(*) AS cantidad
FROM public.empresas
WHERE lower(btrim(nombre)) IN (
  lower(btrim('Transportes Tz''unun')),
  lower(btrim('Servicios Múltiples Tz''unun')),
  lower(btrim('Transportes R&G'))
)
GROUP BY lower(btrim(nombre))
HAVING count(*) <> 1;

-- 2. VINCULOS EN usuario_empresas
-- Se usa LEFT JOIN para conservar vínculos huérfanos o roles inexistentes.
-- RESULTADO ESPERADO: cero filas huérfanas y roles válidos.
-- BLOQUEO:
--   usuario_id inexistente, empresa_id inexistente o rol_id inexistente.
-- ADVERTENCIA:
--   vínculo inactivo no autoriza empresa; perfil inactivo no autoriza.
SELECT ue.usuario_id,
       ue.empresa_id,
       ue.rol_id,
       ue.activo AS vinculo_activo,
       us.id AS usuario_sistema_id,
       us.auth_id,
       us.nombre AS usuario_nombre,
       us.email AS usuario_email,
       us.activo AS usuario_activo,
       e.nombre AS empresa_nombre,
       r.nombre AS rol_nombre,
       r.permisos AS rol_permisos,
       CASE
         WHEN us.id IS NULL THEN 'USUARIO HUERFANO'
         WHEN e.id IS NULL THEN 'EMPRESA HUERFANA'
         WHEN r.id IS NULL THEN 'ROL INEXISTENTE'
         ELSE 'VINCULO RESUELTO'
       END AS estado_vinculo
FROM public.usuario_empresas ue
LEFT JOIN public.usuarios_sistema us ON us.id = ue.usuario_id
LEFT JOIN public.empresas e ON e.id = ue.empresa_id
LEFT JOIN public.roles r ON r.id = ue.rol_id
ORDER BY e.nombre NULLS FIRST, us.email NULLS FIRST;

-- Usuarios o perfiles activos sin vínculo resuelto.
-- RESULTADO ESPERADO: cero filas bloqueantes.
-- ADVERTENCIA:
--   puede ser usuario legacy sin vínculo; la migración solo se autoriza si
--   authz.es_super_admin() define explícitamente su acceso administrativo.
SELECT us.id AS usuario_sistema_id,
       us.auth_id,
       us.nombre,
       us.email,
       us.activo,
       count(ue.usuario_id) FILTER (WHERE ue.activo) AS vinculos_activos
FROM public.usuarios_sistema us
LEFT JOIN public.usuario_empresas ue ON ue.usuario_id = us.id
WHERE us.activo
GROUP BY us.id, us.auth_id, us.nombre, us.email, us.activo
HAVING count(ue.usuario_id) FILTER (WHERE ue.activo) = 0
ORDER BY us.email;

-- Superadministradores mediante vínculo activo o fallback legacy.
-- ADVERTENCIA INFORMATIVA:
--   esta consulta identifica fuentes posibles; no concede ni modifica permisos.
-- BLOQUEO:
--   fila con rol.todo=true pero rol_id inexistente, vínculo activo sin perfil activo.
SELECT us.id AS usuario_sistema_id,
       us.auth_id,
       us.nombre,
       us.email,
       us.activo AS usuario_activo,
       ue.empresa_id,
       e.nombre AS empresa_nombre,
       ue.activo AS vinculo_activo,
       r.nombre AS rol_nombre,
       r.permisos AS rol_permisos,
       CASE
         WHEN us.activo
          AND ue.activo
          AND r.nombre = 'super_admin' THEN 'SUPER POR VINCULO'
         WHEN us.activo
          AND ue.activo
          AND coalesce(r.permisos ->> 'todo','false') = 'true'
          THEN 'SUPER POR PERMISO TODO'
         ELSE 'NO IDENTIFICADO COMO SUPER'
       END AS origen
FROM public.usuario_empresas ue
LEFT JOIN public.usuarios_sistema us ON us.id = ue.usuario_id
LEFT JOIN public.empresas e ON e.id = ue.empresa_id
LEFT JOIN public.roles r ON r.id = ue.rol_id
WHERE ue.activo
  AND us.activo
  AND (
    r.nombre = 'super_admin'
    OR coalesce(r.permisos ->> 'todo','false') = 'true'
  )
ORDER BY us.email, e.nombre;

-- Tipos estructurales de tablas de autorización.
-- RESULTADO ESPERADO:
--   usuario_id bigint, empresa_id uuid, rol_id bigint, activo boolean,
--   auth_id uuid.
-- BLOQUEO: cualquier tipo distinto o columna ausente.
SELECT table_name, column_name, data_type, is_nullable
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name IN ('usuario_empresas','usuarios_sistema','roles')
  AND column_name IN (
    'usuario_id','empresa_id','rol_id','activo','auth_id',
    'nombre','permisos','id','email'
  )
ORDER BY table_name, ordinal_position;

-- 3. FASE 3.6 — DEFINICIONES Y RLS
-- Definiciones de funciones FASE 3.6.
-- RESULTADO ESPERADO:
--   ambas existen y son SECURITY DEFINER.
-- BLOQUEO: función ausente o no DEFINER.
SELECT n.nspname AS esquema,
       p.proname AS funcion,
       pg_get_function_identity_arguments(p.oid) AS argumentos,
       p.prosecdef AS security_definer,
       pg_get_functiondef(p.oid) AS definicion
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'authz'
  AND p.proname IN ('empresas_autorizadas','es_super_admin')
ORDER BY p.proname;

-- RLS activa en tablas críticas.
-- RESULTADO ESPERADO: relrowsecurity=true.
-- BLOQUEO: tabla crítica con false o relforcerowsecurity=true.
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

-- Políticas actuales documentadas.
-- RESULTADO INFORMATIVO: inventario completo; no se asume que toda política
-- adicional es incorrecta.
-- ADVERTENCIA:
--   una política adicional debe compararse con FASE 3.6 y documentarse.
SELECT tablename, policyname, permissive, roles, cmd, qual, with_check
FROM pg_policies
WHERE schemaname = 'public'
  AND tablename IN (
    'empresas','usuarios_sistema','usuario_empresas','roles','contratos'
  )
ORDER BY tablename, policyname;

-- Políticas adicionales fuera de tz36_*.
-- RESULTADO INFORMATIVO: no se considera automáticamente un bloqueo.
-- BLOQUEO solo si entra en conflicto con FASE 3.6 o amplía acceso empresarial.
-- ADVERTENCIA: registrar definición, creador y aprobación antes de continuar.
SELECT tablename, policyname, permissive, roles, cmd, qual, with_check
FROM pg_policies
WHERE schemaname = 'public'
  AND tablename IN (
    'empresas','usuarios_sistema','usuario_empresas','roles','contratos'
  )
  AND policyname NOT LIKE 'tz36_%'
ORDER BY tablename, policyname;

-- Matriz exacta de las cuatro políticas esperadas por FASE 3.6.
-- RESULTADO ESPERADO:
--   existe una fila para SELECT/INSERT/UPDATE/DELETE en cada tabla crítica.
-- BLOQUEO: policy esperada ausente o adicional con el mismo rol/comando que
-- amplíe acceso.
WITH tablas(tabla) AS (
  VALUES
    ('empresas'),
    ('usuarios_sistema'),
    ('usuario_empresas'),
    ('roles'),
    ('contratos')
),
comandos(comando) AS (
  VALUES ('select'), ('insert'), ('update'), ('delete')
),
esperadas AS (
  SELECT tabla,
         comando,
         'tz36_' || tabla || '_' || comando AS policyname
  FROM tablas
  CROSS JOIN comandos
)
SELECT e.tabla,
       e.comando,
       e.policyname,
       p.policyname IS NOT NULL AS existe
FROM esperadas e
LEFT JOIN pg_policies p
  ON p.schemaname = 'public'
 AND p.tablename = e.tabla
 AND lower(p.policyname) = lower(e.policyname)
ORDER BY e.tabla, e.comando;

-- Políticas esperadas ausentes.
-- RESULTADO ESPERADO: cero filas.
-- BLOQUEO: cualquier fila.
WITH tablas(tabla) AS (
  VALUES ('empresas'),('usuarios_sistema'),('usuario_empresas'),('roles'),('contratos')
),
comandos(comando) AS (
  VALUES ('select'),('insert'),('update'),('delete')
),
esperadas AS (
  SELECT 'tz36_' || tabla || '_' || comando AS policyname, tabla
  FROM tablas CROSS JOIN comandos
)
SELECT e.tabla, e.policyname
FROM esperadas e
WHERE NOT EXISTS (
  SELECT 1
  FROM pg_policies p
  WHERE p.schemaname='public'
    AND p.tablename=e.tabla
    AND lower(p.policyname)=lower(e.policyname)
)
ORDER BY e.tabla,e.policyname;

-- 4. NUMERACION ATOMICA ANTERIOR
-- Definición y características de las funciones.
-- RESULTADO ESPERADO:
--   wrapper público INVOKER y núcleo authz DEFINER.
-- BLOQUEO: wrapper faltante, wrapper DEFINER o núcleo no DEFINER.
SELECT n.nspname AS esquema,
       p.proname AS funcion,
       pg_get_function_identity_arguments(p.oid) AS argumentos,
       p.prosecdef AS security_definer,
       pg_get_function_result(p.oid) AS resultado,
       pg_get_functiondef(p.oid) AS definicion
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE (
  (n.nspname='public' AND p.proname='api_siguiente_numero')
  OR (n.nspname='authz' AND p.proname='siguiente_numero')
)
ORDER BY n.nspname,p.proname;

-- Detección individual de precondiciones.
-- RESULTADO ESPERADO:
--   todas las booleans críticas son true.
-- BLOQUEO: cualquier false en función, wrapper o núcleo.
SELECT
  to_regprocedure('public.api_siguiente_numero(text,uuid)') IS NOT NULL AS wrapper_existe,
  to_regprocedure('authz.siguiente_numero(text,uuid)') IS NOT NULL AS nucleo_existe,
  CASE
    WHEN to_regprocedure('public.api_siguiente_numero(text,uuid)') IS NULL THEN NULL
    ELSE (
      SELECT p.prosecdef=false
      FROM pg_proc p
      WHERE p.oid=to_regprocedure('public.api_siguiente_numero(text,uuid)')
    )
  END AS wrapper_es_invoker,
  CASE
    WHEN to_regprocedure('authz.siguiente_numero(text,uuid)') IS NULL THEN NULL
    ELSE (
      SELECT p.prosecdef=true
      FROM pg_proc p
      WHERE p.oid=to_regprocedure('authz.siguiente_numero(text,uuid)')
    )
  END AS nucleo_es_definer;

-- 5. RPC ANTERIOR Y DEFINICIONES
-- IDENTIFICACION INFORMATIVA:
--   verifica módulos admitidos por el texto de la definición.
-- BLOQUEO:
--   wrapper/núcleo distinto de los argumentos esperados o sin autorizacion.
SELECT n.nspname AS esquema,
       p.proname AS funcion,
       pg_get_function_identity_arguments(p.oid) AS argumentos,
       pg_get_function_result(p.oid) AS resultado,
       pg_get_functiondef(p.oid) AS definicion
FROM pg_proc p
JOIN pg_namespace n ON n.oid=p.pronamespace
WHERE n.nspname IN ('public','authz')
  AND p.proname IN ('api_siguiente_numero','siguiente_numero')
ORDER BY n.nspname,p.proname;

-- 6. PRIVILEGIOS MEDIANTE ACLES DE POSTGRESQL
-- Privilegios EXECUTE sobre funciones.
-- PUBLIC se identifica con grantee=0.
-- RESULTADO ESPERADO:
--   authenticated tiene EXECUTE sobre wrapper y núcleo;
--   anon y PUBLIC no tienen EXECUTE.
-- BLOQUEO: authenticated sin EXECUTE o anon/PUBLIC con EXECUTE.
WITH funciones AS (
  SELECT n.nspname AS esquema,
         p.proname AS funcion,
         p.oid,
         p.proowner,
         p.proacl
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE (n.nspname='public' AND p.proname='api_siguiente_numero')
     OR (n.nspname='authz' AND p.proname='siguiente_numero')
),
privilegios AS (
  SELECT f.esquema,
         f.funcion,
         coalesce(r.rolname,
           CASE WHEN a.grantee=0 THEN 'PUBLIC' ELSE 'OID-'||a.grantee::text END
         ) AS grantee,
         a.privilege_type
  FROM funciones f
  CROSS JOIN LATERAL aclexplode(
    coalesce(f.proacl, acldefault('f',f.proowner))
  ) a
  LEFT JOIN pg_roles r ON r.oid=a.grantee
)
SELECT *
FROM privilegios
WHERE privilege_type='EXECUTE'
ORDER BY esquema,funcion,grantee;

-- Declaración efectiva de EXECUTE por rol.
-- RESULTADO INFORMATIVO/RESPALDO de la consulta ACL anterior.
SELECT
  has_function_privilege(
    'authenticated','public.api_siguiente_numero(text,uuid)','EXECUTE'
  ) AS authenticated_wrapper_execute,
  has_function_privilege(
    'authenticated','authz.siguiente_numero(text,uuid)','EXECUTE'
  ) AS authenticated_nucleo_execute,
  has_function_privilege(
    'anon','public.api_siguiente_numero(text,uuid)','EXECUTE'
  ) AS anon_wrapper_execute,
  has_function_privilege(
    'anon','authz.siguiente_numero(text,uuid)','EXECUTE'
  ) AS anon_nucleo_execute;

-- Privilegios USAGE sobre authz.
-- RESULTADO ESPERADO:
--   authenticated tiene USAGE; anon y PUBLIC no.
-- BLOQUEO: authenticated sin USAGE o anon/PUBLIC con USAGE.
WITH ns AS (
  SELECT n.nspname,n.nspowner,n.nspacl
  FROM pg_namespace n
  WHERE n.nspname='authz'
),
privilegios AS (
  SELECT coalesce(r.rolname,
           CASE WHEN a.grantee=0 THEN 'PUBLIC' ELSE 'OID-'||a.grantee::text END
         ) AS grantee,
         a.privilege_type
  FROM ns n
  CROSS JOIN LATERAL aclexplode(
    coalesce(n.nspacl,acldefault('n',n.nspowner))
  ) a
  LEFT JOIN pg_roles r ON r.oid=a.grantee
)
SELECT *
FROM privilegios
WHERE privilege_type='USAGE'
ORDER BY grantee;

-- Declaración efectiva de USAGE.
SELECT
  has_schema_privilege('authenticated','authz','USAGE') AS authenticated_authz_usage,
  has_schema_privilege('anon','authz','USAGE') AS anon_authz_usage;

-- 7. CONTRATOS — COMPATIBILIDAD PRE-MIGRACION
-- IMPORTANTE:
--   no consulta ultima_contrato ni tasa_eur porque pueden no existir todavía.
-- RESULTADO ESPERADO:
--   tabla existe, empresa_id uuid y numero text.
-- BLOQUEO: tabla o cualquiera de las dos columnas ausente/tipo incorrecto.
SELECT table_name,column_name,data_type,is_nullable,column_default
FROM information_schema.columns
WHERE table_schema='public'
  AND table_name='contratos'
  AND column_name IN (
    'id','empresa_id','numero','tipo','estado','fecha',
    'cliente_id','vehiculo_id','reserva_id','cotizacion_id'
  )
ORDER BY ordinal_position;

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

-- 8. CONTADORES ANTES DE LA MIGRACION
-- Solo consulta las columnas existentes de cotizaciones, reservas y facturas.
-- RESULTADO ESPERADO:
--   columnas text en las tres tablas de empresa.
-- ADVERTENCIA:
--   una fila ausente indica que la migración anterior no está completa.
-- El contrato de ultima_contrato se verifica por existencia, no por selección.
SELECT table_name,column_name,data_type,is_nullable,column_default
FROM information_schema.columns
WHERE table_schema='public'
  AND table_name='empresas'
  AND column_name IN (
    'ultima_cotizacion','ultima_reserva','ultima_factura'
  )
ORDER BY column_name;

SELECT
  EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public'
      AND table_name='empresas'
      AND column_name='ultima_contrato'
  ) AS ultima_contrato_ya_existe,
  EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public'
      AND table_name='empresas'
      AND column_name='tasa_eur'
  ) AS tasa_eur_ya_existe;

-- Valores individuales de contadores:
-- ejecutar solo las consultas siguientes si su columna fue reportada como text.
-- Se separan para evitar que una columna ausente haga fallar toda la sesión.
-- BLOQUEO: si una columna anterior falta o no es text.
SELECT id,nombre
FROM public.empresas
ORDER BY nombre;

-- 9. MAXIMOS HISTORICOS SIN CONVERSIONES BIGINT
-- CRITERIO:
--   el sufijo es la secuencia terminal coincidente con ([0-9]+)$.
--   Se eliminan ceros iniciales con ltrim(...,'0') solo después de extraerlo.
--   "00000000000000000001" se normaliza a "1" y sí cabe en BIGINT.
--   No se eliminan letras ni caracteres internos. El sufijo conserva el texto.
-- Cotizaciones:
-- RESULTADO ESPERADO: todos los sufijos extraídos terminan en dígitos.
-- ADVERTENCIA: formatos incompatibles no participan en el máximo.
-- BLOQUEO: sufijo numérico con valor mayor que bigint al aplicarse la migración.
WITH extraidos AS (
  SELECT empresa_id,numero,
         (regexp_match(numero,'([0-9]+)$'))[1] AS sufijo_original,
         coalesce(
           nullif(ltrim((regexp_match(numero,'([0-9]+)$'))[1],'0'),''),
           '0'
         ) AS sufijo_normalizado
  FROM public.cotizaciones
  WHERE numero IS NOT NULL
)
SELECT empresa_id,
       sufijo_original,
       sufijo_normalizado,
       length(sufijo_normalizado) AS longitud_sufijo,
       CASE
         WHEN sufijo_original IS NULL THEN 'ADVERTENCIA-SIN-SUFijo'
         WHEN length(sufijo_normalizado)>19 THEN 'BLOQUEO-POSIBLE-OVERFLOW'
         WHEN length(sufijo_normalizado)=19
          AND sufijo_normalizado::numeric>9223372036854775807::numeric
          THEN 'BLOQUEO-POSIBLE-OVERFLOW'
         ELSE 'SUFIJO-COMPATIBLE'
       END AS estado
FROM extraidos
ORDER BY empresa_id,length(sufijo_normalizado) DESC,sufijo_normalizado DESC;

-- Máximo compatible de cotizaciones usando numeric, sin bigint.
WITH extraidos AS (
  SELECT empresa_id,
         coalesce(
           nullif(ltrim((regexp_match(numero,'([0-9]+)$'))[1],'0'),''),
           '0'
         ) AS sufijo_normalizado
  FROM public.cotizaciones
  WHERE numero IS NOT NULL
),
seguros AS (
  SELECT *
  FROM extraidos
  WHERE length(sufijo_normalizado)<=19
    AND (length(sufijo_normalizado)<19
      OR sufijo_normalizado::numeric<=9223372036854775807::numeric)
)
SELECT empresa_id,
       max(sufijo_normalizado::numeric) AS max_numerico_cotizaciones
FROM seguros
GROUP BY empresa_id
ORDER BY empresa_id;

-- Reservas:
-- RESULTADO ESPERADO: sufijos compatibles.
-- ADVERTENCIA: números sin sufijo numérico no participan.
WITH extraidos AS (
  SELECT empresa_id,numero,
         (regexp_match(numero,'([0-9]+)$'))[1] AS sufijo_original,
         coalesce(
           nullif(ltrim((regexp_match(numero,'([0-9]+)$'))[1],'0'),''),
           '0'
         ) AS sufijo_normalizado
  FROM public.reservas
  WHERE numero IS NOT NULL
)
SELECT empresa_id,
       sufijo_original,
       sufijo_normalizado,
       length(sufijo_normalizado) AS longitud_sufijo,
       CASE
         WHEN sufijo_original IS NULL THEN 'ADVERTENCIA-SIN-SUFijo'
         WHEN length(sufijo_normalizado)>19 THEN 'BLOQUEO-POSIBLE-OVERFLOW'
         WHEN length(sufijo_normalizado)=19
          AND sufijo_normalizado::numeric>9223372036854775807::numeric
          THEN 'BLOQUEO-POSIBLE-OVERFLOW'
         ELSE 'SUFIJO-COMPATIBLE'
       END AS estado
FROM extraidos
ORDER BY empresa_id,length(sufijo_normalizado) DESC,sufijo_normalizado DESC;

-- Máximo seguro de reservas.
WITH extraidos AS (
  SELECT empresa_id,
         coalesce(
           nullif(ltrim((regexp_match(numero,'([0-9]+)$'))[1],'0'),''),
           '0'
         ) AS sufijo_normalizado
  FROM public.reservas
  WHERE numero IS NOT NULL
),
seguros AS (
  SELECT *
  FROM extraidos
  WHERE length(sufijo_normalizado)<=19
    AND (length(sufijo_normalizado)<19
      OR sufijo_normalizado::numeric<=9223372036854775807::numeric)
)
SELECT empresa_id,max(sufijo_normalizado::numeric) AS max_numerico_reservas
FROM seguros
GROUP BY empresa_id
ORDER BY empresa_id;

-- Facturas:
-- RESULTADO ESPERADO: sufijos compatibles.
-- ADVERTENCIA: no se refiere a numero_factura si no existe; se inspecciona numero.
WITH extraidos AS (
  SELECT empresa_id,numero,
         (regexp_match(numero,'([0-9]+)$'))[1] AS sufijo_original,
         coalesce(
           nullif(ltrim((regexp_match(numero,'([0-9]+)$'))[1],'0'),''),
           '0'
         ) AS sufijo_normalizado
  FROM public.facturas
  WHERE numero IS NOT NULL
)
SELECT empresa_id,
       sufijo_original,
       sufijo_normalizado,
       length(sufijo_normalizado) AS longitud_sufijo,
       CASE
         WHEN sufijo_original IS NULL THEN 'ADVERTENCIA-SIN-SUFijo'
         WHEN length(sufijo_normalizado)>19 THEN 'BLOQUEO-POSIBLE-OVERFLOW'
         WHEN length(sufijo_normalizado)=19
          AND sufijo_normalizado::numeric>9223372036854775807::numeric
          THEN 'BLOQUEO-POSIBLE-OVERFLOW'
         ELSE 'SUFIJO-COMPATIBLE'
       END AS estado
FROM extraidos
ORDER BY empresa_id,length(sufijo_normalizado) DESC,sufijo_normalizado DESC;

-- Máximo seguro de facturas.
WITH extraidos AS (
  SELECT empresa_id,
         coalesce(
           nullif(ltrim((regexp_match(numero,'([0-9]+)$'))[1],'0'),''),
           '0'
         ) AS sufijo_normalizado
  FROM public.facturas
  WHERE numero IS NOT NULL
),
seguros AS (
  SELECT *
  FROM extraidos
  WHERE length(sufijo_normalizado)<=19
    AND (length(sufijo_normalizado)<19
      OR sufijo_normalizado::numeric<=9223372036854775807::numeric)
)
SELECT empresa_id,max(sufijo_normalizado::numeric) AS max_numerico_facturas
FROM seguros
GROUP BY empresa_id
ORDER BY empresa_id;

-- Contratos:
-- BLOQUEO:
--   formato sin sufijo numérico compatible o sufijo que exceda bigint.
-- RESULTADO INFORMATIVO:
--   la migración solo usa registros cuyo número termina en dígitos.
WITH extraidos AS (
  SELECT empresa_id,numero,
         (regexp_match(numero,'([0-9]+)$'))[1] AS sufijo_original,
         coalesce(
           nullif(ltrim((regexp_match(numero,'([0-9]+)$'))[1],'0'),''),
           '0'
         ) AS sufijo_normalizado
  FROM public.contratos
  WHERE numero IS NOT NULL
)
SELECT empresa_id,
       numero,
       sufijo_original,
       sufijo_normalizado,
       CASE
         WHEN sufijo_original IS NULL THEN 'ADVERTENCIA-SIN-SUFijo'
         WHEN length(sufijo_normalizado)>19 THEN 'BLOQUEO-POSIBLE-OVERFLOW'
         WHEN length(sufijo_normalizado)=19
          AND sufijo_normalizado::numeric>9223372036854775807::numeric
          THEN 'BLOQUEO-POSIBLE-OVERFLOW'
         ELSE 'SUFIJO-COMPATIBLE'
       END AS estado
FROM extraidos
ORDER BY empresa_id,numero;

-- Máximo seguro contractual usando numeric.
WITH extraidos AS (
  SELECT empresa_id,
         coalesce(
           nullif(ltrim((regexp_match(numero,'([0-9]+)$'))[1],'0'),''),
           '0'
         ) AS sufijo_normalizado
  FROM public.contratos
  WHERE numero IS NOT NULL
),
seguros AS (
  SELECT *
  FROM extraidos
  WHERE length(sufijo_normalizado)<=19
    AND (length(sufijo_normalizado)<19
      OR sufijo_normalizado::numeric<=9223372036854775807::numeric)
)
SELECT empresa_id,max(sufijo_normalizado::numeric) AS max_numerico_contratos
FROM seguros
GROUP BY empresa_id
ORDER BY empresa_id;

-- Contratos sin sufijo numérico compatible.
-- ADVERTENCIA: no se incluye en el máximo.
-- BLOQUEO si se considera que puede ser utilizado por el usuario o si el
-- contador debe conservarlo como histórico.
SELECT id,empresa_id,numero
FROM public.contratos
WHERE numero IS NOT NULL
  AND numero !~ '([0-9]+)$'
ORDER BY empresa_id,numero;

-- Cobertura de contadores contra máximos históricos seguros.
-- Esta comparación solo debe ejecutarse después de comprobar en la sección 8
-- que las tres columnas existen y son text. Evita referencias premigración
-- a ultima_contrato/tasa_eur.
-- BLOQUEO si el contador es menor que el máximo histórico terminal.
WITH cot AS (
  SELECT empresa_id,
         max(coalesce(
           nullif(ltrim((regexp_match(numero,'([0-9]+)$'))[1],'0'),''),
           '0'
         )::numeric) AS max_n
  FROM public.cotizaciones
  WHERE numero ~ '([0-9]+)$'
  GROUP BY empresa_id
),
res AS (
  SELECT empresa_id,
         max(coalesce(
           nullif(ltrim((regexp_match(numero,'([0-9]+)$'))[1],'0'),''),
           '0'
         )::numeric) AS max_n
  FROM public.reservas
  WHERE numero ~ '([0-9]+)$'
  GROUP BY empresa_id
),
fac AS (
  SELECT empresa_id,
         max(coalesce(
           nullif(ltrim((regexp_match(numero,'([0-9]+)$'))[1],'0'),''),
           '0'
         )::numeric) AS max_n
  FROM public.facturas
  WHERE numero ~ '([0-9]+)$'
  GROUP BY empresa_id
)
SELECT e.nombre,
       coalesce(
         coalesce(
           nullif(ltrim((regexp_match(
             to_jsonb(e)->>'ultima_cotizacion','([0-9]+)$'
           ))[1],'0'),''),
           '0'
         )::numeric,
         0
       ) >= coalesce(cot.max_n,0) AS cotizaciones_cubiertas,
       coalesce(
         coalesce(
           nullif(ltrim((regexp_match(
             to_jsonb(e)->>'ultima_reserva','([0-9]+)$'
           ))[1],'0'),''),
           '0'
         )::numeric,
         0
       ) >= coalesce(res.max_n,0) AS reservas_cubiertas,
       coalesce(
         coalesce(
           nullif(ltrim((regexp_match(
             to_jsonb(e)->>'ultima_factura','([0-9]+)$'
           ))[1],'0'),''),
           '0'
         )::numeric,
         0
       ) >= coalesce(fac.max_n,0) AS facturas_cubiertas
FROM public.empresas e
LEFT JOIN cot ON cot.empresa_id=e.id
LEFT JOIN res ON res.empresa_id=e.id
LEFT JOIN fac ON fac.empresa_id=e.id
ORDER BY e.nombre;

-- 10. DUPLICADOS POR EMPRESA Y MODULO
-- Clasificación separada para NULL, cadena vacía y espacios.
-- RESULTADO ESPERADO: cero filas en NULO/VACIO/ESPACIOS para contratos.
-- ADVERTENCIA:
--   cotizaciones/reservas/facturas pueden permitir valores vacíos,
--   pero contratos afectan directamente el índice único parcial.
SELECT 'cotizaciones' AS modulo,
       count(*) FILTER (WHERE numero IS NULL) AS nulos,
       count(*) FILTER (WHERE numero='' ) AS vacios,
       count(*) FILTER (WHERE numero IS NOT NULL AND btrim(numero)='' AND numero<>'') AS solo_espacios
FROM public.cotizaciones;

SELECT 'reservas' AS modulo,
       count(*) FILTER (WHERE numero IS NULL) AS nulos,
       count(*) FILTER (WHERE numero='' ) AS vacios,
       count(*) FILTER (WHERE numero IS NOT NULL AND btrim(numero)='' AND numero<>'') AS solo_espacios
FROM public.reservas;

SELECT 'facturas' AS modulo,
       count(*) FILTER (WHERE numero IS NULL) AS nulos,
       count(*) FILTER (WHERE numero='' ) AS vacios,
       count(*) FILTER (WHERE numero IS NOT NULL AND btrim(numero)='' AND numero<>'') AS solo_espacios
FROM public.facturas;

SELECT 'contratos' AS modulo,
       count(*) FILTER (WHERE numero IS NULL) AS nulos,
       count(*) FILTER (WHERE numero='' ) AS vacios,
       count(*) FILTER (WHERE numero IS NOT NULL AND btrim(numero)='' AND numero<>'') AS solo_espacios
FROM public.contratos;

-- Cotizaciones.
-- RESULTADO ESPERADO: cero filas.
-- BLOQUEO solo si el índice correspondiente requiere limpieza.
SELECT empresa_id,numero,count(*) AS repeticiones
FROM public.cotizaciones
WHERE numero IS NOT NULL AND btrim(numero)<>''
GROUP BY empresa_id,numero
HAVING count(*)>1
ORDER BY repeticiones DESC,empresa_id,numero;

-- Reservas.
-- RESULTADO ESPERADO: cero filas.
SELECT empresa_id,numero,count(*) AS repeticiones
FROM public.reservas
WHERE numero IS NOT NULL AND btrim(numero)<>''
GROUP BY empresa_id,numero
HAVING count(*)>1
ORDER BY repeticiones DESC,empresa_id,numero;

-- Facturas por numero.
-- RESULTADO ESPERADO: cero filas.
SELECT empresa_id,numero,count(*) AS repeticiones
FROM public.facturas
WHERE numero IS NOT NULL AND btrim(numero)<>''
GROUP BY empresa_id,numero
HAVING count(*)>1
ORDER BY repeticiones DESC,empresa_id,numero;

-- Contratos.
-- RESULTADO ESPERADO: cero filas.
-- BLOQUEO: la migración omite índice único si existen duplicados.
SELECT empresa_id,numero,count(*) AS repeticiones
FROM public.contratos
WHERE numero IS NOT NULL AND btrim(numero)<>''
GROUP BY empresa_id,numero
HAVING count(*)>1
ORDER BY repeticiones DESC,empresa_id,numero;

-- Contratos: duplicados después de normalizar espacios externos.
-- RESULTADO ESPERADO: cero filas.
-- ADVERTENCIA/BLOQUEO:
--   el índice único parcial usa el texto exacto; esta consulta identifica
--   además valores que podrían parecer duplicados al usuario.
SELECT empresa_id,btrim(numero) AS numero_normalizado,count(*) AS repeticiones
FROM public.contratos
WHERE numero IS NOT NULL AND btrim(numero)<>''
GROUP BY empresa_id,btrim(numero)
HAVING count(*)>1
ORDER BY repeticiones DESC,empresa_id,numero_normalizado;

-- 11. RLS Y POLITICAS
-- Estado completo de RLS.
-- BLOQUEO: relrowsecurity=false o relforcerowsecurity=true en tablas críticas.
SELECT c.relname AS tabla,
       c.relrowsecurity AS rls_activa,
       c.relforcerowsecurity AS rls_forzada,
       count(p.policyname) AS cantidad_politicas
FROM pg_class c
JOIN pg_namespace n ON n.oid=c.relnamespace
LEFT JOIN pg_policies p
  ON p.schemaname='public' AND p.tablename=c.relname
WHERE n.nspname='public'
  AND c.relname IN (
    'empresas','usuarios_sistema','usuario_empresas','roles','contratos',
    'cotizaciones','reservas','facturas'
  )
GROUP BY c.relname,c.relrowsecurity,c.relforcerowsecurity
ORDER BY c.relname;

-- Contraste estructural de policies FASE 3.6:
-- RESTRICTIVE no se declara incompatible por sí solo.
-- Debe contrastarse:
--   nombre exacto, tabla, comando, roles, permissive, qual y with_check.
-- BLOQUEO:
--   falta una policy esperada, cmd/roles difieren, SELECT/UPDATE/DELETE no
--   tiene qual, INSERT/UPDATE no tiene with_check, o una policy adicional
--   permite acceso fuera de su tenant sin aprobación.
-- RESULTADO INFORMATIVO: policy RESTRICTIVE existente debe describirse y
-- combinarse con las PERMISSIVE reales; no basta el nombre/cmd.
SELECT tablename,policyname,permissive,roles,cmd,qual,with_check
FROM pg_policies
WHERE schemaname='public'
  AND tablename IN (
    'empresas','usuarios_sistema','usuario_empresas','roles','contratos'
  )
  AND (
    (cmd IN ('SELECT','UPDATE','DELETE') AND qual IS NULL)
    OR (cmd IN ('INSERT','UPDATE') AND with_check IS NULL)
  )
ORDER BY tablename,policyname;

-- Inventario completo de nombre/comando/roles/permissive/expressions.
-- Contrastar contra migracion_fase_3_6.sql:
--   empresas: SELECT id autorizado o superadmin; escritura solo superadmin.
--   usuarios_sistema: SELECT propio o superadmin; escritura solo superadmin.
--   usuario_empresas: SELECT propio o superadmin; escritura solo superadmin.
--   roles: SELECT authenticated; escritura solo superadmin.
--   contratos: scope por empresa mediante authz, según inventario FASE 3.6.
SELECT tablename,policyname,permissive,roles,cmd,qual,with_check
FROM pg_policies
WHERE schemaname='public'
  AND tablename IN (
    'empresas','usuarios_sistema','usuario_empresas','roles','contratos'
  )
ORDER BY tablename,policyname,cmd;

-- 12. INDICES EXISTENTES Y DEFINICIONES REALES
-- Índices actuales de contratos.
-- RESULTADO INFORMATIVO: la definición real se inspecciona.
-- BLOQUEO:
--   índice ux_contratos_empresa_numero existente con definición incompatible,
--   o duplicados que impidan el índice único.
SELECT schemaname,tablename,indexname,indexdef
FROM pg_indexes
WHERE schemaname='public'
  AND tablename='contratos'
ORDER BY indexname;

-- Índices reales relacionados con empresa_id/numero en módulos.
-- ADVERTENCIA INFORMATIVA: no se supone que un nombre implica una definición válida.
SELECT schemaname,tablename,indexname,indexdef
FROM pg_indexes
WHERE schemaname='public'
  AND tablename IN ('contratos','cotizaciones','reservas','facturas')
  AND (
    indexdef ILIKE '%empresa_id%'
    OR indexdef ILIKE '%numero%'
  )
ORDER BY tablename,indexname;

-- Definición específica que intenta crear la migración.
-- RESULTADO ANTES ESPERADO:
--   cero filas o índice exactamente compatible.
-- BLOQUEO si el índice existe con definición distinta.
SELECT indexname,indexdef
FROM pg_indexes
WHERE schemaname='public'
  AND tablename='contratos'
  AND indexname='ux_contratos_empresa_numero';

-- Índices que puedan interferir con un índice único contractual.
-- RESULTADO INFORMATIVO: revisar indexdef y whether partial.
SELECT indexname,indexdef
FROM pg_indexes
WHERE schemaname='public'
  AND tablename='contratos'
  AND indexdef ILIKE '%unique%'
ORDER BY indexname;

-- ============================================================================
-- CLASIFICACION DE RESULTADOS
-- ============================================================================
-- BLOQUEO:
--   impide ejecutar la migración hasta resolver o documentar por escrito.
-- ADVERTENCIA:
--   requiere decisión, pero no prueba por sí sola que la migración sea insegura.
-- RESULTADO INFORMATIVO:
--   documenta el estado actual y no autoriza ni bloquea por sí mismo.
--
-- Casos de BLOQUEO mínimos:
-- [ ] faltan las tres empresas o hay identidad duplicada;
-- [ ] existen vínculos huérfanos, empresas inexistentes o roles inexistentes;
-- [ ] FASE 3.6 no tiene RLS o policies críticas esperadas;
-- [ ] authz no tiene las funciones SECURITY DEFINER requeridas;
-- [ ] la numeración atomica anterior no tiene wrapper/ núcleo compatibles;
-- [ ] authenticated no tiene EXECUTE/USAGE mínimos;
-- [ ] anon o PUBLIC tienen EXECUTE/USAGE cuando no deberían;
-- [ ] contratos no tiene empresa_id uuid o numero text;
-- [ ] contadores cotizaciones/reservas/facturas faltan o no son text;
-- [ ] máximos históricos quedan debajo de los contadores anteriores;
-- [ ] sufijos numéricos exceden bigint o tienen formatos inesperados;
-- [ ] duplicados de contratos impiden el índice único y no se aceptó omitirlo;
-- [ ] ux_contratos_empresa_numero existe con definición incompatible;
-- [ ] policies adicionales amplían acceso empresarial sin aprobación.
--
-- ADVERTENCIAS que requieren decisión:
-- [ ] formatos históricos sin sufijo numérico compatible;
-- [ ] políticas adicionales fuera de tz36_* que no afecten el tenant;
-- [ ] usuarios activos sin vínculo y sin semántica superadmin explícita;
-- [ ] datos de identidad incompletos;
-- [ ] índices existentes relacionados pero no idénticos.
--
-- RESULTADOS INFORMATIVOS:
-- [ ] conteos por empresa;
-- [ ] máximos compatibles;
-- [ ] existencia futura de ultima_contrato/tasa_eur;
-- [ ] definiciones reales de índices;
-- [ ] políticas adicionales documentadas;
-- [ ] huellas y estructura actual.
-- ============================================================================
