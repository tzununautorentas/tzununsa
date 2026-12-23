-- FASE 4.3A — Escritura contable atómica y reversa controlada
-- Proyecto: Tz'unun ERP
-- Destino de validación: Supabase PRUEBAS únicamente.
-- No genera asientos ni modifica datos contables existentes.
-- Requiere tablas base de FASE 3.2A/3.7 y rol postgres para aplicar DDL.

BEGIN;

-- 1. Preflight: no endurecer columnas si ya existen registros incompletos.
DO $$
DECLARE
  v_header_nulls bigint;
  v_line_nulls bigint;
BEGIN
  SELECT count(*) INTO v_header_nulls
  FROM public.asientos_contables WHERE empresa_id IS NULL;

  SELECT count(*) INTO v_line_nulls
  FROM public.asiento_lineas
  WHERE asiento_id IS NULL OR cuenta_id IS NULL OR empresa_id IS NULL;

  IF v_header_nulls > 0 THEN
    RAISE EXCEPTION 'FASE 4.3A bloqueada: % asientos sin empresa_id', v_header_nulls;
  END IF;
  IF v_line_nulls > 0 THEN
    RAISE EXCEPTION 'FASE 4.3A bloqueada: % líneas incompletas', v_line_nulls;
  END IF;
END $$;

-- 2. Integridad estructural y claves de idempotencia.
ALTER TABLE public.asientos_contables
  ALTER COLUMN empresa_id SET NOT NULL;

ALTER TABLE public.asiento_lineas
  ALTER COLUMN asiento_id SET NOT NULL,
  ALTER COLUMN cuenta_id SET NOT NULL;

ALTER TABLE public.asientos_contables
  ADD COLUMN IF NOT EXISTS idempotency_key uuid,
  ADD COLUMN IF NOT EXISTS idempotency_hash text,
  ADD COLUMN IF NOT EXISTS reversa_de_id uuid;

CREATE UNIQUE INDEX IF NOT EXISTS uq_asientos_id_empresa
  ON public.asientos_contables (id, empresa_id);

CREATE UNIQUE INDEX IF NOT EXISTS uq_asientos_idempotency
  ON public.asientos_contables (empresa_id, idempotency_key)
  WHERE idempotency_key IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS uq_asientos_reversa_de
  ON public.asientos_contables (reversa_de_id)
  WHERE reversa_de_id IS NOT NULL;

-- El evento origen queda reservado aunque su asiento sea reversado.
DROP INDEX IF EXISTS public.uq_asientos_identidad;
CREATE UNIQUE INDEX uq_asientos_identidad
  ON public.asientos_contables (empresa_id, origen_tipo, origen_id, evento_tipo)
  WHERE origen_id IS NOT NULL;

ALTER TABLE public.asientos_contables
  ADD CONSTRAINT fk_asiento_reversa_origen
  FOREIGN KEY (reversa_de_id)
  REFERENCES public.asientos_contables(id)
  ON DELETE RESTRICT;

-- Reemplazar FK simple con FK compuesta para impedir líneas de otra empresa.
ALTER TABLE public.asiento_lineas
  DROP CONSTRAINT IF EXISTS asiento_lineas_asiento_id_fkey;

ALTER TABLE public.asiento_lineas
  ADD CONSTRAINT fk_linea_asiento_empresa
  FOREIGN KEY (asiento_id, empresa_id)
  REFERENCES public.asientos_contables(id, empresa_id)
  ON DELETE RESTRICT;

ALTER TABLE public.asiento_lineas
  ADD CONSTRAINT ck_linea_importes_validos
  CHECK (
    debe >= 0 AND haber >= 0
    AND debe <= 9999999999.99
    AND haber <= 9999999999.99
    AND ((debe > 0 AND haber = 0) OR (haber > 0 AND debe = 0))
  );

-- 3. Rol dedicado. No hereda privilegios, no inicia sesión y no omite RLS.
-- Reutilizamos financial_executor: rol ya existente, NOLOGIN/NOINHERIT/NOBYPASSRLS,
-- ya usado por las RPC financieras seguras. Se amplía solo con permisos contables mínimos.

GRANT USAGE ON SCHEMA public, auth, authz TO financial_executor;
GRANT CREATE ON SCHEMA public TO financial_executor;
GRANT EXECUTE ON FUNCTION auth.uid() TO financial_executor;
GRANT EXECUTE ON FUNCTION authz.empresas_autorizadas() TO financial_executor;

GRANT SELECT ON public.cuentas_contables TO financial_executor;
GRANT SELECT, INSERT, UPDATE ON public.asientos_contables TO financial_executor;
GRANT SELECT, INSERT ON public.asiento_lineas TO financial_executor;

-- 4. RLS para el ejecutor dedicado. Solo empresas autorizadas por el JWT actual.
DROP POLICY IF EXISTS f43_accounting_accounts_select ON public.cuentas_contables;
CREATE POLICY f43_accounting_accounts_select
  ON public.cuentas_contables FOR SELECT TO financial_executor
  USING (
    empresa_id IS NULL
    OR empresa_id IN (SELECT authz.empresas_autorizadas())
  );

DROP POLICY IF EXISTS f43_accounting_headers_select ON public.asientos_contables;
CREATE POLICY f43_accounting_headers_select
  ON public.asientos_contables FOR SELECT TO financial_executor
  USING (empresa_id IN (SELECT authz.empresas_autorizadas()));

DROP POLICY IF EXISTS f43_accounting_headers_insert ON public.asientos_contables;
CREATE POLICY f43_accounting_headers_insert
  ON public.asientos_contables FOR INSERT TO financial_executor
  WITH CHECK (empresa_id IN (SELECT authz.empresas_autorizadas()));

DROP POLICY IF EXISTS f43_accounting_headers_update ON public.asientos_contables;
CREATE POLICY f43_accounting_headers_update
  ON public.asientos_contables FOR UPDATE TO financial_executor
  USING (empresa_id IN (SELECT authz.empresas_autorizadas()))
  WITH CHECK (empresa_id IN (SELECT authz.empresas_autorizadas()));

DROP POLICY IF EXISTS f43_accounting_lines_select ON public.asiento_lineas;
CREATE POLICY f43_accounting_lines_select
  ON public.asiento_lineas FOR SELECT TO financial_executor
  USING (empresa_id IN (SELECT authz.empresas_autorizadas()));

DROP POLICY IF EXISTS f43_accounting_lines_insert ON public.asiento_lineas;
CREATE POLICY f43_accounting_lines_insert
  ON public.asiento_lineas FOR INSERT TO financial_executor
  WITH CHECK (empresa_id IN (SELECT authz.empresas_autorizadas()));

-- 5. Cerrar DML directo de authenticated. Las escrituras pasarán por RPC.
DROP POLICY IF EXISTS tz36_asientos_contables_insert ON public.asientos_contables;
DROP POLICY IF EXISTS tz36_asientos_contables_update ON public.asientos_contables;
DROP POLICY IF EXISTS tz36_asientos_contables_delete ON public.asientos_contables;
DROP POLICY IF EXISTS tz36_asiento_lineas_insert ON public.asiento_lineas;
DROP POLICY IF EXISTS tz36_asiento_lineas_update ON public.asiento_lineas;
DROP POLICY IF EXISTS tz36_asiento_lineas_delete ON public.asiento_lineas;

REVOKE INSERT, UPDATE, DELETE ON TABLE public.asientos_contables, public.asiento_lineas
  FROM PUBLIC, anon, authenticated;

-- 6. RPC manual: cabecera y líneas en una sola transacción, con idempotencia.
CREATE OR REPLACE FUNCTION public.api_guardar_asiento_manual(
  p_empresa_id uuid,
  p_fecha date,
  p_descripcion text,
  p_referencia text,
  p_lineas jsonb,
  p_idempotency_key uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO pg_catalog, public, auth, authz, pg_temp
AS $function$
DECLARE
  v_id uuid;
  v_existing_hash text;
  v_hash text;
  v_line_count integer;
  v_invalid_count integer;
  v_valid_accounts integer;
  v_debe numeric(14,2);
  v_haber numeric(14,2);
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sesión requerida' USING ERRCODE = '42501';
  END IF;

  IF p_empresa_id IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM authz.empresas_autorizadas() AS ea(empresa_id) WHERE ea.empresa_id = p_empresa_id
     ) THEN
    RAISE EXCEPTION 'Empresa no autorizada' USING ERRCODE = '42501';
  END IF;

  IF p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'Clave de idempotencia requerida' USING ERRCODE = '22023';
  END IF;

  IF p_fecha IS NULL OR NULLIF(btrim(p_descripcion), '') IS NULL THEN
    RAISE EXCEPTION 'Fecha y descripción son obligatorias' USING ERRCODE = '22023';
  END IF;

  IF p_lineas IS NULL OR jsonb_typeof(p_lineas) <> 'array'
     OR jsonb_array_length(p_lineas) < 2
     OR jsonb_array_length(p_lineas) > 200 THEN
    RAISE EXCEPTION 'El asiento requiere entre 2 y 200 líneas' USING ERRCODE = '22023';
  END IF;

  v_hash := md5(jsonb_build_object(
    'fecha', p_fecha,
    'descripcion', btrim(p_descripcion),
    'referencia', NULLIF(btrim(p_referencia), ''),
    'lineas', p_lineas
  )::text);

  SELECT id, idempotency_hash
    INTO v_id, v_existing_hash
  FROM public.asientos_contables
  WHERE empresa_id = p_empresa_id
    AND idempotency_key = p_idempotency_key;

  IF FOUND THEN
    IF v_existing_hash IS DISTINCT FROM v_hash THEN
      RAISE EXCEPTION 'La clave de idempotencia ya fue usada con otros datos'
        USING ERRCODE = '22023';
    END IF;
    RETURN v_id;
  END IF;

  SELECT
    count(*)::integer,
    count(*) FILTER (
      WHERE l.cuenta_id IS NULL
         OR l.debe IS NULL OR l.haber IS NULL
         OR l.debe < 0 OR l.haber < 0
         OR l.debe > 9999999999.99 OR l.haber > 9999999999.99
         OR l.debe <> round(l.debe, 2) OR l.haber <> round(l.haber, 2)
         OR NOT ((l.debe > 0 AND l.haber = 0) OR (l.haber > 0 AND l.debe = 0))
    )::integer,
    COALESCE(sum(l.debe), 0),
    COALESCE(sum(l.haber), 0)
  INTO v_line_count, v_invalid_count, v_debe, v_haber
  FROM jsonb_to_recordset(p_lineas)
    AS l(cuenta_id uuid, descripcion text, debe numeric, haber numeric);

  IF v_line_count <> jsonb_array_length(p_lineas) OR v_invalid_count > 0 THEN
    RAISE EXCEPTION 'Una o más líneas tienen cuenta o importes inválidos'
      USING ERRCODE = '22023';
  END IF;

  IF v_debe <> v_haber THEN
    RAISE EXCEPTION 'Asiento descuadrado: debe % / haber %', v_debe, v_haber
      USING ERRCODE = '22023';
  END IF;

  SELECT count(*)::integer
    INTO v_valid_accounts
  FROM jsonb_to_recordset(p_lineas)
    AS l(cuenta_id uuid, descripcion text, debe numeric, haber numeric)
  JOIN public.cuentas_contables c
    ON c.id = l.cuenta_id
   AND c.activa
   AND (c.empresa_id IS NULL OR c.empresa_id = p_empresa_id);

  IF v_valid_accounts <> v_line_count THEN
    RAISE EXCEPTION 'Hay cuentas inactivas o pertenecientes a otra empresa'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.asientos_contables (
    empresa_id, fecha, descripcion, referencia,
    origen_tipo, origen_id, evento_tipo, estado,
    idempotency_key, idempotency_hash
  ) VALUES (
    p_empresa_id, p_fecha, btrim(p_descripcion), NULLIF(btrim(p_referencia), ''),
    'manual', NULL, 'manual', 'activo',
    p_idempotency_key, v_hash
  )
  RETURNING id INTO v_id;

  INSERT INTO public.asiento_lineas (
    asiento_id, cuenta_id, descripcion, debe, haber, empresa_id
  )
  SELECT
    v_id, l.cuenta_id, NULLIF(btrim(l.descripcion), ''),
    l.debe, l.haber, p_empresa_id
  FROM jsonb_to_recordset(p_lineas)
    AS l(cuenta_id uuid, descripcion text, debe numeric, haber numeric);

  RETURN v_id;

EXCEPTION
  WHEN unique_violation THEN
    SELECT id, idempotency_hash
      INTO v_id, v_existing_hash
    FROM public.asientos_contables
    WHERE empresa_id = p_empresa_id
      AND idempotency_key = p_idempotency_key;

    IF FOUND AND v_existing_hash = v_hash THEN
      RETURN v_id;
    END IF;
    RAISE;
END;
$function$;

ALTER FUNCTION public.api_guardar_asiento_manual(uuid, date, text, text, jsonb, uuid)
  OWNER TO financial_executor;

-- 7. RPC de reversa: crea el asiento inverso y marca el original como reversado.
CREATE OR REPLACE FUNCTION public.api_reversar_asiento(
  p_asiento_id uuid,
  p_fecha date DEFAULT CURRENT_DATE
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO pg_catalog, public, auth, authz, pg_temp
AS $function$
DECLARE
  v_original public.asientos_contables%ROWTYPE;
  v_reversa_id uuid;
  v_line_count integer;
  v_debe numeric(14,2);
  v_haber numeric(14,2);
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sesión requerida' USING ERRCODE = '42501';
  END IF;

  SELECT *
    INTO v_original
  FROM public.asientos_contables
  WHERE id = p_asiento_id
    AND empresa_id IN (SELECT authz.empresas_autorizadas())
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Asiento inexistente o no autorizado' USING ERRCODE = '42501';
  END IF;

  IF v_original.evento_tipo = 'reversa' THEN
    RAISE EXCEPTION 'No se puede reversar un asiento de reversa'
      USING ERRCODE = '22023';
  END IF;

  SELECT id INTO v_reversa_id
  FROM public.asientos_contables
  WHERE reversa_de_id = v_original.id;

  IF FOUND THEN
    RETURN v_reversa_id;
  END IF;

  IF v_original.estado <> 'activo' THEN
    RAISE EXCEPTION 'Solo se pueden reversar asientos activos'
      USING ERRCODE = '22023';
  END IF;

  SELECT count(*)::integer, COALESCE(sum(debe),0), COALESCE(sum(haber),0)
    INTO v_line_count, v_debe, v_haber
  FROM public.asiento_lineas
  WHERE asiento_id = v_original.id
    AND empresa_id = v_original.empresa_id;

  IF v_line_count < 2 OR v_debe <> v_haber THEN
    RAISE EXCEPTION 'El asiento original no tiene líneas completas y balanceadas'
      USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.asientos_contables (
    empresa_id, fecha, descripcion, referencia,
    origen_tipo, origen_id, evento_tipo, estado, reversa_de_id
  ) VALUES (
    v_original.empresa_id, COALESCE(p_fecha, CURRENT_DATE),
    'Reversa: ' || v_original.descripcion,
    v_original.referencia,
    COALESCE(v_original.origen_tipo, 'contabilidad'),
    v_original.id, 'reversa', 'activo', v_original.id
  )
  RETURNING id INTO v_reversa_id;

  INSERT INTO public.asiento_lineas (
    asiento_id, cuenta_id, descripcion, debe, haber, empresa_id
  )
  SELECT
    v_reversa_id, cuenta_id,
    'Reversa: ' || COALESCE(descripcion, ''),
    haber, debe, empresa_id
  FROM public.asiento_lineas
  WHERE asiento_id = v_original.id
    AND empresa_id = v_original.empresa_id;

  UPDATE public.asientos_contables
  SET estado = 'reversado'
  WHERE id = v_original.id
    AND empresa_id = v_original.empresa_id;

  RETURN v_reversa_id;
END;
$function$;

ALTER FUNCTION public.api_reversar_asiento(uuid, date)
  OWNER TO financial_executor;

REVOKE CREATE ON SCHEMA public FROM financial_executor;

-- El propietario efectivo de las RPC ajusta sus ACL: revocar PUBLIC/anon
-- explícitamente bajo SET ROLE, conservar authenticated y service_role.
SET ROLE financial_executor;
REVOKE ALL ON FUNCTION public.api_guardar_asiento_manual(uuid, date, text, text, jsonb, uuid)
  FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.api_reversar_asiento(uuid, date)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.api_guardar_asiento_manual(uuid, date, text, text, jsonb, uuid)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.api_reversar_asiento(uuid, date)
  TO authenticated;
RESET ROLE;

NOTIFY pgrst, 'reload schema';

COMMIT;
