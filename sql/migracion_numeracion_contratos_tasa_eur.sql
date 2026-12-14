-- Migración preparada — NO ejecutar hasta aplicar en Supabase PRUEBAS.
-- Requisitos:
--   1. Agrega tasa_eur por empresa sin modificar registros existentes.
--   2. Extiende api_siguiente_numero('contratos', empresa_id) con numeración
--      independiente y atómica.
--   3. Conserva contratos históricos y solo crea una barrera de unicidad
--      si no existen números duplicados por empresa.

ALTER TABLE public.empresas
  ADD COLUMN IF NOT EXISTS tasa_eur numeric;

ALTER TABLE public.empresas
  ADD COLUMN IF NOT EXISTS ultima_contrato text;

-- Precondiciones necesarias de compatibilidad. La migración no debe operar
-- si falta el patrón anterior de numeración o las funciones de autorización FASE 3.6.
DO $$
DECLARE
  v_wrapper boolean;
BEGIN
  IF to_regclass('public.empresas') IS NULL THEN
    RAISE EXCEPTION 'PRE-CONDICION: falta public.empresas';
  END IF;
  IF to_regprocedure('authz.empresas_autorizadas()') IS NULL THEN
    RAISE EXCEPTION 'PRE-CONDICION: falta authz.empresas_autorizadas() de FASE 3.6';
  END IF;
  IF to_regprocedure('authz.es_super_admin()') IS NULL THEN
    RAISE EXCEPTION 'PRE-CONDICION: falta authz.es_super_admin() de FASE 3.6';
  END IF;
  IF to_regprocedure('public.api_siguiente_numero(text,uuid)') IS NULL THEN
    RAISE EXCEPTION 'PRE-CONDICION: falta public.api_siguiente_numero(text,uuid) de la numeracion atomica';
  END IF;

  SELECT prosecdef INTO v_wrapper
  FROM pg_proc
  WHERE oid = 'public.api_siguiente_numero(text,uuid)'::regprocedure;
  IF v_wrapper IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'PRE-CONDICION: public.api_siguiente_numero debe ser SECURITY INVOKER';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.api_siguiente_numero(text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'PRE-CONDICION: authenticated no tiene EXECUTE sobre public.api_siguiente_numero';
  END IF;
  IF NOT has_function_privilege('authenticated', 'authz.siguiente_numero(text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'PRE-CONDICION: authenticated no tiene EXECUTE sobre authz.siguiente_numero';
  END IF;
  IF NOT has_schema_privilege('authenticated', 'authz', 'USAGE') THEN
    RAISE EXCEPTION 'PRE-CONDICION: authenticated no tiene USAGE sobre el esquema authz';
  END IF;
END $$;

-- Retira defaults fijos existentes sin modificar valores históricos.
DO $$
BEGIN
  IF to_regclass('public.cotizaciones') IS NOT NULL
     AND EXISTS (
       SELECT 1 FROM information_schema.columns
       WHERE table_schema='public' AND table_name='cotizaciones' AND column_name='exch_eur'
     ) THEN
    ALTER TABLE public.cotizaciones ALTER COLUMN exch_eur DROP DEFAULT;
  END IF;
  IF to_regclass('public.reservas') IS NOT NULL
     AND EXISTS (
       SELECT 1 FROM information_schema.columns
       WHERE table_schema='public' AND table_name='reservas' AND column_name='exch_eur'
     ) THEN
    ALTER TABLE public.reservas ALTER COLUMN exch_eur DROP DEFAULT;
  END IF;
END $$;

-- Inicializa el contador desde históricos únicamente si corresponde.
-- No renumera ni modifica ningún contrato existente.
DO $$
BEGIN
  IF to_regclass('public.contratos') IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM information_schema.columns
      WHERE table_schema='public' AND table_name='contratos' AND column_name='empresa_id'
    ) THEN
      RAISE EXCEPTION 'PRE-CONDICION: public.contratos no tiene empresa_id';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM information_schema.columns
      WHERE table_schema='public' AND table_name='contratos' AND column_name='numero'
    ) THEN
      RAISE EXCEPTION 'PRE-CONDICION: public.contratos no tiene numero';
    END IF;

    WITH historicos AS (
      SELECT c.empresa_id,
             max((regexp_match(c.numero, '([0-9]+)$'))[1]::bigint) AS max_n
      FROM public.contratos c
      WHERE c.empresa_id IS NOT NULL
        AND c.numero ~ '([0-9]+)$'
      GROUP BY c.empresa_id
    )
    UPDATE public.empresas e
    SET ultima_contrato = 'CONT-' || lpad(h.max_n::text, 6, '0')
    FROM historicos h
    WHERE e.id = h.empresa_id
      AND h.max_n > COALESCE(
        NULLIF(regexp_replace(COALESCE(e.ultima_contrato, ''), '[^0-9]', '', 'g'), '')::bigint,
        0
      );

    UPDATE public.empresas
    SET ultima_contrato = 'CONT-000000'
    WHERE ultima_contrato IS NULL;
  ELSE
    UPDATE public.empresas
    SET ultima_contrato = 'CONT-000000'
    WHERE ultima_contrato IS NULL;
  END IF;
END $$;

-- Reemplaza el núcleo, preservando cotizaciones, reservas y facturas.
CREATE OR REPLACE FUNCTION authz.siguiente_numero(
  p_modulo text,
  p_empresa uuid
)
RETURNS text
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = public, authz, pg_temp
AS $$
DECLARE
  v_columna text;
  v_prefijo text;
  v_numero text;
BEGIN
  IF NOT (authz.es_super_admin() OR p_empresa IN (SELECT * FROM authz.empresas_autorizadas())) THEN
    RAISE EXCEPTION 'Sin autorizacion para asignar correlativos de esta empresa'
      USING ERRCODE = '42501', HINT = 'F3NUM_NO_AUTORIZADO';
  END IF;
  IF p_empresa IS NULL THEN
    RAISE EXCEPTION 'Empresa requerida para asignar el correlativo'
      USING ERRCODE = '22023', HINT = 'F3NUM_EMPRESA_REQUERIDA';
  END IF;

  CASE p_modulo
    WHEN 'cotizaciones' THEN v_columna := 'ultima_cotizacion'; v_prefijo := 'COT-';
    WHEN 'reservas'     THEN v_columna := 'ultima_reserva';    v_prefijo := 'RES-';
    WHEN 'facturas'     THEN v_columna := 'ultima_factura';    v_prefijo := 'FEL-';
    WHEN 'contratos'    THEN v_columna := 'ultima_contrato';   v_prefijo := 'CONT-';
    ELSE
      RAISE EXCEPTION 'Modulo no soportado para correlativos: %', p_modulo
        USING ERRCODE = '22023', HINT = 'F3NUM_MODULO_INVALIDO';
  END CASE;

  EXECUTE format(
    'UPDATE public.empresas
        SET %1$I = $1 || lpad(
              (COALESCE(NULLIF(regexp_replace(%1$I, ''[^0-9]'', '''', ''g''), ''''), ''0'')::bigint + 1)::text,
              6, ''0'')
      WHERE id = $2
      RETURNING %1$I',
    v_columna
  )
  INTO v_numero
  USING v_prefijo, p_empresa;

  IF v_numero IS NULL THEN
    RAISE EXCEPTION 'Empresa inexistente'
      USING ERRCODE = '22023', HINT = 'F3NUM_EMPRESA_INEXISTENTE';
  END IF;
  RETURN v_numero;
END;
$$;

REVOKE ALL ON FUNCTION authz.siguiente_numero(text, uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION authz.siguiente_numero(text, uuid) FROM anon;
GRANT EXECUTE ON FUNCTION authz.siguiente_numero(text, uuid) TO authenticated;

-- Conserva históricos y evita duplicados solo si el conjunto actual está limpio.
DO $$
DECLARE
  v_dup integer;
BEGIN
  IF to_regclass('public.contratos') IS NULL THEN
    RAISE NOTICE 'Tabla contratos no disponible: omitiendo indice de unicidad.';
  ELSE
    SELECT count(*) INTO v_dup FROM (
      SELECT empresa_id, numero
      FROM public.contratos
      WHERE numero IS NOT NULL AND btrim(numero) <> ''
      GROUP BY empresa_id, numero
      HAVING count(*) > 1
    ) d;
    IF v_dup = 0 THEN
      CREATE UNIQUE INDEX IF NOT EXISTS ux_contratos_empresa_numero
        ON public.contratos (empresa_id, numero)
        WHERE numero IS NOT NULL AND btrim(numero) <> '';
      RAISE NOTICE 'Indice unico contratos(empresa_id, numero) creado.';
    ELSE
      RAISE NOTICE 'No se creó indice único: existen % pares duplicados empresa_id/numero.', v_dup;
    END IF;
  END IF;
END $$;
