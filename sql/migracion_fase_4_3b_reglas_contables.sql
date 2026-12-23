-- FASE 4.3B — Configuración de reglas contables y vínculo banco/contabilidad
-- Solo estructura. No inserta reglas ni asigna cuentas contables.
-- Validar primero en Supabase PRUEBAS; no ejecutar en producción sin autorización.

BEGIN;

-- 1. Vincular cada cuenta bancaria con su cuenta de mayor correspondiente.
ALTER TABLE public.cuentas_bancarias
  ADD COLUMN IF NOT EXISTS cuenta_contable_id uuid;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname='fk_cuenta_bancaria_cuenta_contable'
      AND conrelid='public.cuentas_bancarias'::regclass
  ) THEN
    ALTER TABLE public.cuentas_bancarias
      ADD CONSTRAINT fk_cuenta_bancaria_cuenta_contable
      FOREIGN KEY (cuenta_contable_id)
      REFERENCES public.cuentas_contables(id)
      ON DELETE RESTRICT;
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.trg_validar_cuenta_bancaria_contable()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_empresa_id uuid;
  v_activa boolean;
BEGIN
  IF NEW.cuenta_contable_id IS NULL THEN
    RETURN NEW;
  END IF;

  SELECT c.empresa_id, c.activa
    INTO v_empresa_id, v_activa
  FROM public.cuentas_contables c
  WHERE c.id = NEW.cuenta_contable_id;

  IF NOT FOUND OR NOT COALESCE(v_activa,false) THEN
    RAISE EXCEPTION 'La cuenta contable bancaria no existe o está inactiva'
      USING ERRCODE='23503';
  END IF;

  IF v_empresa_id IS DISTINCT FROM NEW.empresa_id THEN
    RAISE EXCEPTION 'La cuenta contable debe pertenecer a la misma empresa que la cuenta bancaria'
      USING ERRCODE='23514';
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_validar_cuenta_bancaria_contable
  ON public.cuentas_bancarias;

CREATE TRIGGER trg_validar_cuenta_bancaria_contable
BEFORE INSERT OR UPDATE OF cuenta_contable_id, empresa_id
ON public.cuentas_bancarias
FOR EACH ROW
EXECUTE FUNCTION public.trg_validar_cuenta_bancaria_contable();

-- 2. Catálogo configurable de reglas por empresa/evento/categoría.
CREATE TABLE IF NOT EXISTS public.reglas_contables (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  empresa_id uuid NOT NULL REFERENCES public.empresas(id) ON DELETE RESTRICT,
  evento_tipo text NOT NULL CHECK (
    evento_tipo IN (
      'factura_certificada',
      'pago_recibido',
      'ingreso_bancario',
      'egreso_bancario',
      'transferencia_interna'
    )
  ),
  categoria text,
  orden smallint NOT NULL CHECK (orden > 0),
  cuenta_origen text NOT NULL DEFAULT 'fija' CHECK (
    cuenta_origen IN ('fija','banco_movimiento','banco_pago','banco_contraparte')
  ),
  cuenta_id uuid REFERENCES public.cuentas_contables(id) ON DELETE RESTRICT,
  lado text NOT NULL CHECK (lado IN ('debe','haber')),
  importe_fuente text NOT NULL CHECK (
    importe_fuente IN (
      'factura_subtotal',
      'factura_total',
      'factura_impuestos',
      'pago_monto',
      'movimiento_monto',
      'porcentaje_factura_total',
      'porcentaje_pago_monto',
      'porcentaje_movimiento_monto'
    )
  ),
  factor numeric(12,6) NOT NULL DEFAULT 1 CHECK (factor > 0),
  descripcion text,
  activa boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT ck_regla_cuenta_resolucion CHECK (
    (cuenta_origen = 'fija' AND cuenta_id IS NOT NULL)
    OR
    (cuenta_origen <> 'fija' AND cuenta_id IS NULL)
  ),
  CONSTRAINT uq_regla_contable_orden
    UNIQUE NULLS NOT DISTINCT (empresa_id, evento_tipo, categoria, orden)
);

CREATE INDEX IF NOT EXISTS idx_reglas_contables_busqueda
  ON public.reglas_contables (empresa_id, evento_tipo, activa, categoria);

CREATE OR REPLACE FUNCTION public.trg_validar_regla_contable()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_empresa_id uuid;
  v_activa boolean;
BEGIN
  IF NEW.cuenta_origen = 'fija' THEN
    SELECT c.empresa_id, c.activa
      INTO v_empresa_id, v_activa
    FROM public.cuentas_contables c
    WHERE c.id = NEW.cuenta_id;

    IF NOT FOUND OR NOT COALESCE(v_activa,false) THEN
      RAISE EXCEPTION 'La regla requiere una cuenta contable existente y activa'
        USING ERRCODE='23503';
    END IF;

    IF v_empresa_id IS DISTINCT FROM NEW.empresa_id THEN
      RAISE EXCEPTION 'La cuenta de la regla debe pertenecer a la misma empresa'
        USING ERRCODE='23514';
    END IF;
  ELSIF NEW.cuenta_id IS NOT NULL THEN
    RAISE EXCEPTION 'Las reglas con cuenta bancaria dinámica no deben fijar cuenta_id'
      USING ERRCODE='23514';
  END IF;

  NEW.updated_at := now();
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_validar_regla_contable
  ON public.reglas_contables;

CREATE TRIGGER trg_validar_regla_contable
BEFORE INSERT OR UPDATE OF empresa_id, cuenta_id, evento_tipo, categoria, orden, lado, importe_fuente, factor, activa
ON public.reglas_contables
FOR EACH ROW
EXECUTE FUNCTION public.trg_validar_regla_contable();

REVOKE ALL ON FUNCTION public.trg_validar_cuenta_bancaria_contable() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.trg_validar_regla_contable() FROM PUBLIC, anon, authenticated;

-- 3. Seguridad: reglas solo visibles por empresa; configuración solo super_admin.
ALTER TABLE public.reglas_contables ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.reglas_contables FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.reglas_contables TO authenticated;
GRANT SELECT ON TABLE public.reglas_contables TO financial_executor;

DROP POLICY IF EXISTS f43_reglas_executor_select ON public.reglas_contables;
CREATE POLICY f43_reglas_executor_select
  ON public.reglas_contables FOR SELECT TO financial_executor
  USING (
    empresa_id IN (SELECT authz.empresas_autorizadas())
    OR (SELECT authz.es_super_admin())
  );

DROP POLICY IF EXISTS f43_reglas_auth_select ON public.reglas_contables;
CREATE POLICY f43_reglas_auth_select
  ON public.reglas_contables FOR SELECT TO authenticated
  USING (
    empresa_id IN (SELECT authz.empresas_autorizadas())
  );

DROP POLICY IF EXISTS f43_reglas_auth_insert ON public.reglas_contables;
CREATE POLICY f43_reglas_auth_insert
  ON public.reglas_contables FOR INSERT TO authenticated
  WITH CHECK (
    empresa_id IN (SELECT authz.empresas_autorizadas())
    AND (SELECT authz.es_super_admin())
  );

DROP POLICY IF EXISTS f43_reglas_auth_update ON public.reglas_contables;
CREATE POLICY f43_reglas_auth_update
  ON public.reglas_contables FOR UPDATE TO authenticated
  USING (
    empresa_id IN (SELECT authz.empresas_autorizadas())
    AND (SELECT authz.es_super_admin())
  )
  WITH CHECK (
    empresa_id IN (SELECT authz.empresas_autorizadas())
    AND (SELECT authz.es_super_admin())
  );

NOTIFY pgrst, 'reload schema';

COMMIT;
