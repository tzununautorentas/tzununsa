-- Facturas: escrituras transaccionales y autorizadas por RPC.
-- Esta migracion es DDL; no actualiza ni elimina registros existentes.

DO $$
BEGIN
  IF to_regclass('public.facturas') IS NULL
     OR to_regclass('public.empresas') IS NULL
     OR to_regclass('public.emisores') IS NULL
     OR to_regclass('public.clientes') IS NULL
     OR to_regclass('public.reservas') IS NULL
     OR to_regclass('public.cotizaciones') IS NULL
     OR to_regclass('public.cuentas_bancarias') IS NULL
     OR to_regclass('public.pagos_recibidos') IS NULL
     OR to_regclass('public.movimientos_bancarios') IS NULL THEN
    RAISE EXCEPTION 'No se puede instalar la API de facturas: falta una tabla requerida.';
  END IF;

  IF NOT EXISTS (
    SELECT 1
      FROM information_schema.columns
     WHERE table_schema = 'public'
       AND table_name = 'pagos_recibidos'
       AND column_name = 'factura_id'
  ) OR NOT EXISTS (
    SELECT 1
      FROM information_schema.columns
     WHERE table_schema = 'public'
       AND table_name = 'movimientos_bancarios'
       AND column_name = 'factura_id'
  ) THEN
    RAISE EXCEPTION 'No se puede instalar la API de facturas: faltan las referencias factura_id requeridas.';
  END IF;

  IF NOT EXISTS (
    SELECT 1
      FROM information_schema.columns
     WHERE table_schema = 'public'
       AND table_name = 'cuentas_bancarias'
       AND column_name = 'activa'
  ) THEN
    RAISE EXCEPTION 'No se puede instalar la API de pagos: falta cuentas_bancarias.activa.';
  END IF;

  IF EXISTS (
    SELECT 1
      FROM (VALUES
        ('pagos_recibidos','id'),
        ('pagos_recibidos','empresa_id'),
        ('pagos_recibidos','fecha'),
        ('pagos_recibidos','cliente_nombre'),
        ('pagos_recibidos','monto'),
        ('pagos_recibidos','metodo'),
        ('pagos_recibidos','cuenta_bancaria_id'),
        ('pagos_recibidos','referencia'),
        ('pagos_recibidos','concepto'),
        ('pagos_recibidos','reserva_id'),
        ('pagos_recibidos','factura_id'),
        ('pagos_recibidos','cotizacion_id'),
        ('pagos_recibidos','emisor_id'),
        ('pagos_recibidos','notas'),
        ('pagos_recibidos','created_at'),
        ('movimientos_bancarios','id'),
        ('movimientos_bancarios','empresa_id'),
        ('movimientos_bancarios','cuenta_id'),
        ('movimientos_bancarios','fecha'),
        ('movimientos_bancarios','tipo'),
        ('movimientos_bancarios','descripcion'),
        ('movimientos_bancarios','monto'),
        ('movimientos_bancarios','referencia'),
        ('movimientos_bancarios','categoria'),
        ('movimientos_bancarios','conciliado'),
        ('movimientos_bancarios','estado'),
        ('movimientos_bancarios','tipo_flujo'),
        ('movimientos_bancarios','notas'),
        ('movimientos_bancarios','origen_tipo'),
        ('movimientos_bancarios','origen_id'),
        ('movimientos_bancarios','factura_id'),
        ('movimientos_bancarios','cotizacion_id'),
        ('movimientos_bancarios','created_at'),
        ('emisores','notas'),
        ('reservas','notas'),
        ('cotizaciones','notas'),
        ('cuentas_bancarias','id'),
        ('cuentas_bancarias','empresa_id'),
        ('cuentas_bancarias','activa'),
        ('facturas','id'),
        ('facturas','empresa_id'),
        ('facturas','emisor_id'),
        ('facturas','numero'),
        ('facturas','numero_factura'),
        ('facturas','serie'),
        ('facturas','fecha'),
        ('facturas','fecha_hora_emision'),
        ('facturas','fecha_vencimiento'),
        ('facturas','tipo_dte'),
        ('facturas','moneda'),
        ('facturas','tasa_cambio'),
        ('facturas','condicion_pago'),
        ('facturas','numero_autorizacion'),
        ('facturas','fecha_certificacion'),
        ('facturas','cliente_nombre'),
        ('facturas','cliente_nit'),
        ('facturas','cliente_id'),
        ('facturas','direccion_receptor'),
        ('facturas','municipio_receptor'),
        ('facturas','departamento_receptor'),
        ('facturas','pais_receptor'),
        ('facturas','codigo_postal_receptor'),
        ('facturas','correo_receptor'),
        ('facturas','telefono_receptor'),
        ('facturas','numero_cuenta'),
        ('facturas','total_descuentos'),
        ('facturas','descripcion'),
        ('facturas','detalles'),
        ('facturas','subtotal'),
        ('facturas','tasa_iva'),
        ('facturas','impuestos'),
        ('facturas','total'),
        ('facturas','metodo_pago'),
        ('facturas','estado'),
        ('facturas','notas'),
        ('facturas','reserva_id'),
        ('facturas','nit_emisor'),
        ('facturas','nombre_emisor'),
        ('facturas','regimen'),
        ('facturas','total_gravado'),
        ('facturas','total_exento'),
        ('facturas','total_exonerado'),
        ('facturas','total_no_sujeto'),
        ('facturas','textos_frases'),
        ('facturas','qr_imagen'),
        ('facturas','saldo_pendiente'),
        ('facturas','anticipo_aplicado'),
        ('facturas','fecha_pago')
      ) AS requerido(table_name,column_name)
    WHERE NOT EXISTS (
      SELECT 1
        FROM information_schema.columns c
       WHERE c.table_schema = 'public'
         AND c.table_name = requerido.table_name
         AND c.column_name = requerido.column_name
    )
  ) THEN
    RAISE EXCEPTION 'No se puede instalar la API de pagos: faltan columnas financieras requeridas.';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'financial_executor') THEN
    EXECUTE 'CREATE ROLE financial_executor NOLOGIN NOINHERIT NOBYPASSRLS';
  END IF;

  IF EXISTS (
    SELECT 1
      FROM pg_roles
     WHERE rolname = 'financial_executor'
       AND (rolcanlogin OR rolinherit OR rolbypassrls OR rolsuper OR rolcreatedb OR rolcreaterole)
  ) THEN
    RAISE EXCEPTION 'financial_executor debe ser NOLOGIN, NOINHERIT, NOBYPASSRLS y no administrativo.';
  END IF;

  IF EXISTS (
    SELECT 1
      FROM pg_class c
      JOIN pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = 'public'
       AND c.relname = ANY (ARRAY[
         'empresas','emisores','clientes','reservas','cotizaciones',
         'cuentas_bancarias','facturas','pagos_recibidos','movimientos_bancarios'
       ]::text[])
       AND c.relkind IN ('r','p')
       AND NOT c.relrowsecurity
  ) THEN
    RAISE EXCEPTION 'RLS debe estar habilitado en todas las tablas financieras requeridas.';
  END IF;

  IF EXISTS (
    SELECT 1
      FROM pg_class c
      JOIN pg_namespace n ON n.oid = c.relnamespace
      JOIN pg_roles r ON r.oid = c.relowner
     WHERE n.nspname = 'public'
       AND c.relname = ANY (ARRAY[
         'empresas','emisores','clientes','reservas','cotizaciones',
         'cuentas_bancarias','facturas','pagos_recibidos','movimientos_bancarios'
       ]::text[])
       AND r.rolname = 'financial_executor'
  ) THEN
    RAISE EXCEPTION 'financial_executor no puede ser propietario de las tablas protegidas; debe aplicar RLS.';
  END IF;

  IF EXISTS (
    SELECT 1
      FROM pg_policies
     WHERE schemaname = 'public'
       AND tablename = ANY (ARRAY[
         'empresas','emisores','clientes','reservas','cotizaciones',
         'cuentas_bancarias','facturas','pagos_recibidos','movimientos_bancarios'
       ]::text[])
       AND 'public' = ANY (roles)
  ) THEN
    RAISE EXCEPTION 'Hay políticas RLS dirigidas a PUBLIC en tablas financieras; revisar antes de instalar.';
  END IF;

  IF EXISTS (
    SELECT 1
      FROM (VALUES ('emisores'), ('reservas'), ('cotizaciones')) AS t(table_name)
     WHERE has_table_privilege('financial_executor', format('public.%I', t.table_name), 'UPDATE')
  ) OR EXISTS (
    SELECT 1
      FROM information_schema.columns c
     WHERE c.table_schema = 'public'
       AND c.table_name IN ('emisores','reservas','cotizaciones')
       AND c.column_name <> 'notas'
       AND has_column_privilege(
         'financial_executor',
         format('public.%I', c.table_name),
         c.column_name,
         'UPDATE'
       )
  ) THEN
    RAISE EXCEPTION 'financial_executor tiene permisos UPDATE más amplios que notas en tablas de referencia.';
  END IF;

  IF EXISTS (
    SELECT 1
      FROM pg_auth_members m
      JOIN pg_roles granted_role ON granted_role.oid = m.roleid
      JOIN pg_roles member_role ON member_role.oid = m.member
     WHERE member_role.rolname = 'financial_executor'
        OR (
          granted_role.rolname = 'financial_executor'
          AND (
            member_role.rolname <> 'postgres'
            OR m.inherit_option
          )
        )
  ) THEN
    RAISE EXCEPTION 'financial_executor no debe pertenecer a otros roles ni permitir herencia o SET ROLE a miembros no administrativos.';
  END IF;
END;
$$;

-- La columna ('pagos_recibidos','movimiento_bancario_id') puede faltar en producción;
-- se crea aquí, después del preflight de las tablas y antes de instalar la RPC.
-- Alinear pagos_recibidos con el vínculo de movimiento usado por la RPC.
ALTER TABLE public.pagos_recibidos
  ADD COLUMN IF NOT EXISTS movimiento_bancario_id uuid;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
     WHERE conrelid = 'public.pagos_recibidos'::regclass
       AND conname = 'fk_pagos_recibidos_movimiento_bancario'
  ) THEN
    ALTER TABLE public.pagos_recibidos
      ADD CONSTRAINT fk_pagos_recibidos_movimiento_bancario
      FOREIGN KEY (movimiento_bancario_id)
      REFERENCES public.movimientos_bancarios(id)
      ON DELETE RESTRICT;
  END IF;
END;
$$;

-- Supabase administra la membresía inicial sin SET ROLE; habilitamos únicamente
-- la capacidad de postgres para transferir la propiedad de las RPC al ejecutor.
GRANT financial_executor TO postgres WITH SET TRUE, INHERIT FALSE;

ALTER TABLE public.facturas
  ADD COLUMN IF NOT EXISTS cotizacion_id uuid,
  ADD COLUMN IF NOT EXISTS codigo_establecimiento text;

ALTER TABLE public.facturas
  ADD COLUMN IF NOT EXISTS saldo_pendiente numeric,
  ADD COLUMN IF NOT EXISTS anticipo_aplicado numeric,
  ADD COLUMN IF NOT EXISTS fecha_pago timestamptz;

GRANT USAGE ON SCHEMA public, authz, auth TO financial_executor;
GRANT CREATE ON SCHEMA public TO financial_executor;
GRANT EXECUTE ON FUNCTION auth.uid() TO financial_executor;
GRANT EXECUTE ON FUNCTION authz.empresas_autorizadas() TO financial_executor;
GRANT EXECUTE ON FUNCTION authz.es_super_admin() TO financial_executor;
GRANT SELECT ON TABLE public.empresas, public.emisores, public.clientes,
  public.reservas, public.cotizaciones TO financial_executor;
-- Los SELECT ... FOR SHARE requieren UPDATE en al menos una columna.
-- Se concede solo sobre notas; las políticas RLS siguen limitando filas.
GRANT UPDATE (notas) ON TABLE public.emisores, public.reservas, public.cotizaciones TO financial_executor;
GRANT SELECT, UPDATE ON TABLE public.cuentas_bancarias TO financial_executor;
GRANT SELECT, INSERT, UPDATE ON TABLE public.pagos_recibidos TO financial_executor;
GRANT SELECT, INSERT ON TABLE public.movimientos_bancarios TO financial_executor;
GRANT SELECT, INSERT, UPDATE ON TABLE public.facturas TO financial_executor;

-- El ejecutor conserva RLS: nunca recibe BYPASSRLS. Cada tabla limita sus filas
-- a las empresas del JWT validado por authz, con excepción del superadministrador.
DROP POLICY IF EXISTS fase42_executor_empresas_select ON public.empresas;
CREATE POLICY fase42_executor_empresas_select ON public.empresas
  FOR SELECT TO financial_executor
  USING (
    id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  );

DROP POLICY IF EXISTS fase42_executor_clientes_select ON public.clientes;
CREATE POLICY fase42_executor_clientes_select ON public.clientes
  FOR SELECT TO financial_executor
  USING (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  );

DROP POLICY IF EXISTS fase42_executor_emisores_select ON public.emisores;
CREATE POLICY fase42_executor_emisores_select ON public.emisores
  FOR SELECT TO financial_executor
  USING (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  );
DROP POLICY IF EXISTS fase42_executor_emisores_update ON public.emisores;
CREATE POLICY fase42_executor_emisores_update ON public.emisores
  FOR UPDATE TO financial_executor
  USING (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  )
  WITH CHECK (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  );

DROP POLICY IF EXISTS fase42_executor_reservas_select ON public.reservas;
CREATE POLICY fase42_executor_reservas_select ON public.reservas
  FOR SELECT TO financial_executor
  USING (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  );
DROP POLICY IF EXISTS fase42_executor_reservas_update ON public.reservas;
CREATE POLICY fase42_executor_reservas_update ON public.reservas
  FOR UPDATE TO financial_executor
  USING (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  )
  WITH CHECK (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  );

DROP POLICY IF EXISTS fase42_executor_cotizaciones_select ON public.cotizaciones;
CREATE POLICY fase42_executor_cotizaciones_select ON public.cotizaciones
  FOR SELECT TO financial_executor
  USING (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  );
DROP POLICY IF EXISTS fase42_executor_cotizaciones_update ON public.cotizaciones;
CREATE POLICY fase42_executor_cotizaciones_update ON public.cotizaciones
  FOR UPDATE TO financial_executor
  USING (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  )
  WITH CHECK (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  );

DROP POLICY IF EXISTS fase42_executor_cuentas_select ON public.cuentas_bancarias;
CREATE POLICY fase42_executor_cuentas_select ON public.cuentas_bancarias
  FOR SELECT TO financial_executor
  USING (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  );
DROP POLICY IF EXISTS fase42_executor_cuentas_update ON public.cuentas_bancarias;
CREATE POLICY fase42_executor_cuentas_update ON public.cuentas_bancarias
  FOR UPDATE TO financial_executor
  USING (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  )
  WITH CHECK (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  );

DROP POLICY IF EXISTS fase42_executor_facturas_select ON public.facturas;
CREATE POLICY fase42_executor_facturas_select ON public.facturas
  FOR SELECT TO financial_executor
  USING (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  );
DROP POLICY IF EXISTS fase42_executor_facturas_insert ON public.facturas;
CREATE POLICY fase42_executor_facturas_insert ON public.facturas
  FOR INSERT TO financial_executor
  WITH CHECK (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  );
DROP POLICY IF EXISTS fase42_executor_facturas_update ON public.facturas;
CREATE POLICY fase42_executor_facturas_update ON public.facturas
  FOR UPDATE TO financial_executor
  USING (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  )
  WITH CHECK (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  );

DROP POLICY IF EXISTS fase42_executor_pagos_select ON public.pagos_recibidos;
CREATE POLICY fase42_executor_pagos_select ON public.pagos_recibidos
  FOR SELECT TO financial_executor
  USING (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  );
DROP POLICY IF EXISTS fase42_executor_pagos_insert ON public.pagos_recibidos;
CREATE POLICY fase42_executor_pagos_insert ON public.pagos_recibidos
  FOR INSERT TO financial_executor
  WITH CHECK (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  );
DROP POLICY IF EXISTS fase42_executor_pagos_update ON public.pagos_recibidos;
CREATE POLICY fase42_executor_pagos_update ON public.pagos_recibidos
  FOR UPDATE TO financial_executor
  USING (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  )
  WITH CHECK (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  );

DROP POLICY IF EXISTS fase42_executor_movimientos_select ON public.movimientos_bancarios;
CREATE POLICY fase42_executor_movimientos_select ON public.movimientos_bancarios
  FOR SELECT TO financial_executor
  USING (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  );
DROP POLICY IF EXISTS fase42_executor_movimientos_insert ON public.movimientos_bancarios;
CREATE POLICY fase42_executor_movimientos_insert ON public.movimientos_bancarios
  FOR INSERT TO financial_executor
  WITH CHECK (
    empresa_id IN (SELECT e.empresa_id FROM authz.empresas_autorizadas() e(empresa_id))
    OR (SELECT authz.es_super_admin())
  );

-- Las tablas financieras se leen solo con sesión; las escrituras directas
-- quedan revocadas por completo (incluye TRUNCATE) y pasan por RPC autorizadas.
REVOKE ALL ON TABLE public.facturas FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.pagos_recibidos FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.movimientos_bancarios FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.facturas, public.pagos_recibidos, public.movimientos_bancarios TO authenticated;

-- El esquema privado se prepara como postgres: financial_executor no tiene CREATE
-- a nivel de base de datos y no debe poder crear esquemas.
CREATE SCHEMA IF NOT EXISTS financial_private;
REVOKE ALL ON SCHEMA financial_private FROM PUBLIC, anon, authenticated;
GRANT USAGE, CREATE ON SCHEMA financial_private TO financial_executor;

-- Las funciones se crean y configuran bajo su rol propietario.
SET ROLE financial_executor;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA financial_private FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.api_guardar_factura(
  p_factura jsonb,
  p_factura_id uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog, public, authz, pg_temp
AS $$
DECLARE
  v_auth_id uuid;
  v_empresa_id uuid;
  v_emisor_id uuid;
  v_cliente_id uuid;
  v_reserva_id uuid;
  v_cotizacion_id uuid;
  v_numero text;
  v_cliente_nombre text;
  v_estado text;
  v_datos jsonb;
  v_factura public.facturas%ROWTYPE;
  v_factura_id uuid;
  v_empresa_existente uuid;
  v_estado_existente text;
  v_creado boolean;
BEGIN
  v_auth_id := auth.uid();
  IF v_auth_id IS NULL THEN
    RAISE EXCEPTION 'Se requiere una sesion autenticada.'
      USING ERRCODE = '42501';
  END IF;

  IF p_factura IS NULL OR jsonb_typeof(p_factura) <> 'object' THEN
    RAISE EXCEPTION 'Los datos de la factura no tienen un formato valido.'
      USING ERRCODE = '22023';
  END IF;

  IF p_factura ?| ARRAY['saldo_pendiente', 'anticipo_aplicado', 'fecha_pago'] THEN
    RAISE EXCEPTION 'Los saldos y fechas de pago solo se actualizan al registrar un pago.'
      USING ERRCODE = '42501';
  END IF;

  v_empresa_id := NULLIF(p_factura ->> 'empresa_id', '')::uuid;
  IF v_empresa_id IS NULL THEN
    RAISE EXCEPTION 'La empresa es obligatoria.'
      USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.empresas e WHERE e.id = v_empresa_id) THEN
    RAISE EXCEPTION 'La empresa indicada no existe.'
      USING ERRCODE = '22023';
  END IF;

  IF NOT authz.es_super_admin()
     AND NOT EXISTS (
       SELECT 1
         FROM authz.empresas_autorizadas() AS autorizada(empresa_id)
        WHERE autorizada.empresa_id = v_empresa_id
     ) THEN
    RAISE EXCEPTION 'No tienes autorizacion para guardar facturas de esta empresa.'
      USING ERRCODE = '42501';
  END IF;

  v_emisor_id := NULLIF(p_factura ->> 'emisor_id', '')::uuid;
  v_cliente_id := NULLIF(p_factura ->> 'cliente_id', '')::uuid;
  v_reserva_id := NULLIF(p_factura ->> 'reserva_id', '')::uuid;
  v_cotizacion_id := NULLIF(p_factura ->> 'cotizacion_id', '')::uuid;

  IF v_emisor_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.emisores e
     WHERE e.id = v_emisor_id AND e.empresa_id = v_empresa_id
  ) THEN
    RAISE EXCEPTION 'El emisor no pertenece a la empresa autorizada.'
      USING ERRCODE = '42501';
  END IF;

  IF v_cliente_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.clientes c
     WHERE c.id = v_cliente_id AND c.empresa_id = v_empresa_id
  ) THEN
    RAISE EXCEPTION 'El cliente no pertenece a la empresa autorizada.'
      USING ERRCODE = '42501';
  END IF;

  IF v_reserva_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.reservas r
     WHERE r.id = v_reserva_id AND r.empresa_id = v_empresa_id
  ) THEN
    RAISE EXCEPTION 'La reserva no pertenece a la empresa autorizada.'
      USING ERRCODE = '42501';
  END IF;

  IF v_cotizacion_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.cotizaciones c
     WHERE c.id = v_cotizacion_id AND c.empresa_id = v_empresa_id
  ) THEN
    RAISE EXCEPTION 'La cotizacion no pertenece a la empresa autorizada.'
      USING ERRCODE = '42501';
  END IF;

  v_numero := COALESCE(
    NULLIF(btrim(p_factura ->> 'numero_factura'), ''),
    NULLIF(btrim(p_factura ->> 'numero'), '')
  );
  v_cliente_nombre := NULLIF(btrim(COALESCE(
    p_factura ->> 'cliente_nombre',
    p_factura ->> 'nombre_receptor',
    ''
  )), '');
  v_estado := COALESCE(NULLIF(lower(btrim(p_factura ->> 'estado')), ''), 'borrador');

  IF v_numero IS NULL OR v_cliente_nombre IS NULL
     OR NULLIF(p_factura ->> 'fecha', '') IS NULL
     OR NULLIF(p_factura ->> 'total', '') IS NULL THEN
    RAISE EXCEPTION 'Numero, cliente, fecha y total son obligatorios.'
      USING ERRCODE = '22023';
  END IF;

  IF p_factura ? 'detalles'
     AND p_factura -> 'detalles' <> 'null'::jsonb
     AND jsonb_typeof(p_factura -> 'detalles') <> 'array' THEN
    RAISE EXCEPTION 'Los detalles de la factura deben ser una lista.'
      USING ERRCODE = '22023';
  END IF;

  v_datos := jsonb_build_object(
    'empresa_id', to_jsonb(v_empresa_id),
    'emisor_id', p_factura -> 'emisor_id',
    'numero', to_jsonb(v_numero),
    'numero_factura', to_jsonb(v_numero),
    'serie', p_factura -> 'serie',
    'fecha', p_factura -> 'fecha',
    'fecha_hora_emision', p_factura -> 'fecha_hora_emision',
    'fecha_vencimiento', p_factura -> 'fecha_vencimiento',
    'tipo_dte', COALESCE(p_factura -> 'tipo_dte', '"FACT"'::jsonb),
    'moneda', COALESCE(p_factura -> 'moneda', '"GTQ"'::jsonb),
    'tasa_cambio', COALESCE(p_factura -> 'tasa_cambio', '1'::jsonb),
    'condicion_pago', COALESCE(p_factura -> 'condicion_pago', '"contado"'::jsonb),
    'numero_autorizacion', p_factura -> 'numero_autorizacion',
    'fecha_certificacion', p_factura -> 'fecha_certificacion',
    'cliente_nombre', to_jsonb(v_cliente_nombre),
    'cliente_nit', COALESCE(p_factura -> 'cliente_nit', '"CF"'::jsonb),
    'cliente_id', CASE WHEN v_cliente_id IS NULL THEN 'null'::jsonb ELSE to_jsonb(v_cliente_id) END,
    'direccion_receptor', p_factura -> 'direccion_receptor',
    'municipio_receptor', p_factura -> 'municipio_receptor',
    'departamento_receptor', p_factura -> 'departamento_receptor',
    'pais_receptor', COALESCE(p_factura -> 'pais_receptor', '"GT"'::jsonb),
    'codigo_postal_receptor', p_factura -> 'codigo_postal_receptor',
    'correo_receptor', p_factura -> 'correo_receptor',
    'telefono_receptor', p_factura -> 'telefono_receptor',
    'numero_cuenta', p_factura -> 'numero_cuenta',
    'total_descuentos', COALESCE(p_factura -> 'total_descuentos', '0'::jsonb),
    'descripcion', p_factura -> 'descripcion',
    'detalles', CASE
      WHEN jsonb_typeof(p_factura -> 'detalles') = 'array' THEN p_factura -> 'detalles'
      ELSE '[]'::jsonb
    END,
    'subtotal', COALESCE(p_factura -> 'subtotal', '0'::jsonb),
    'tasa_iva', COALESCE(p_factura -> 'tasa_iva', '12'::jsonb),
    'impuestos', COALESCE(p_factura -> 'impuestos', '0'::jsonb),
    'total', p_factura -> 'total',
    'metodo_pago', COALESCE(p_factura -> 'metodo_pago', '"efectivo"'::jsonb),
    'estado', to_jsonb(v_estado),
    'notas', p_factura -> 'notas',
    'reserva_id', CASE WHEN v_reserva_id IS NULL THEN 'null'::jsonb ELSE to_jsonb(v_reserva_id) END,
    'cotizacion_id', CASE WHEN v_cotizacion_id IS NULL THEN 'null'::jsonb ELSE to_jsonb(v_cotizacion_id) END,
    'nit_emisor', p_factura -> 'nit_emisor',
    'nombre_emisor', p_factura -> 'nombre_emisor',
    'codigo_establecimiento', p_factura -> 'codigo_establecimiento',
    'regimen', p_factura -> 'regimen',
    'total_gravado', p_factura -> 'total_gravado',
    'total_exento', p_factura -> 'total_exento',
    'total_exonerado', p_factura -> 'total_exonerado',
    'total_no_sujeto', p_factura -> 'total_no_sujeto',
    'textos_frases', p_factura -> 'textos_frases',
    'qr_imagen', p_factura -> 'qr_imagen'
  );
  v_factura := jsonb_populate_record(NULL::public.facturas, v_datos);

  IF v_factura.fecha IS NULL OR v_factura.total IS NULL
     OR v_factura.total < 0
     OR v_factura.total::text IN ('NaN', 'Infinity', '-Infinity') THEN
    RAISE EXCEPTION 'La fecha o el total de la factura no son validos.'
      USING ERRCODE = '22023';
  END IF;

  IF p_factura_id IS NULL THEN
    IF v_estado NOT IN ('borrador', 'certificada') THEN
      RAISE EXCEPTION 'El estado inicial solicitado no esta permitido. Las anulaciones deben usar api_cambiar_estado_factura.'
        USING ERRCODE = '42501';
    END IF;

    INSERT INTO public.facturas (
      empresa_id, emisor_id, numero, numero_factura, serie, fecha,
      fecha_hora_emision, fecha_vencimiento, tipo_dte, moneda, tasa_cambio,
      condicion_pago, numero_autorizacion, fecha_certificacion, cliente_nombre,
      cliente_nit, cliente_id, direccion_receptor, municipio_receptor,
      departamento_receptor, pais_receptor, codigo_postal_receptor,
      correo_receptor, telefono_receptor, numero_cuenta, total_descuentos,
      descripcion, detalles, subtotal, tasa_iva, impuestos, total, metodo_pago,
      estado, notas, reserva_id, cotizacion_id, nit_emisor, nombre_emisor,
      codigo_establecimiento, regimen, total_gravado, total_exento,
      total_exonerado, total_no_sujeto, textos_frases, qr_imagen
    ) VALUES (
      v_factura.empresa_id, v_factura.emisor_id, v_factura.numero,
      v_factura.numero_factura, v_factura.serie, v_factura.fecha,
      v_factura.fecha_hora_emision, v_factura.fecha_vencimiento,
      v_factura.tipo_dte, v_factura.moneda, v_factura.tasa_cambio,
      v_factura.condicion_pago, v_factura.numero_autorizacion,
      v_factura.fecha_certificacion, v_factura.cliente_nombre,
      v_factura.cliente_nit, v_factura.cliente_id, v_factura.direccion_receptor,
      v_factura.municipio_receptor, v_factura.departamento_receptor,
      v_factura.pais_receptor, v_factura.codigo_postal_receptor,
      v_factura.correo_receptor, v_factura.telefono_receptor,
      v_factura.numero_cuenta, v_factura.total_descuentos, v_factura.descripcion,
      v_factura.detalles, v_factura.subtotal, v_factura.tasa_iva,
      v_factura.impuestos, v_factura.total, v_factura.metodo_pago,
      v_factura.estado, v_factura.notas, v_factura.reserva_id,
      v_factura.cotizacion_id, v_factura.nit_emisor, v_factura.nombre_emisor,
      v_factura.codigo_establecimiento, v_factura.regimen, v_factura.total_gravado,
      v_factura.total_exento, v_factura.total_exonerado, v_factura.total_no_sujeto,
      v_factura.textos_frases, v_factura.qr_imagen
    )
    RETURNING id INTO v_factura_id;
    v_creado := true;
  ELSE
    IF v_estado <> 'borrador' THEN
      RAISE EXCEPTION 'La edicion solo puede guardar una factura en borrador.'
        USING ERRCODE = '42501';
    END IF;

    SELECT f.empresa_id, f.estado
      INTO v_empresa_existente, v_estado_existente
      FROM public.facturas f
     WHERE f.id = p_factura_id
       AND f.empresa_id = v_empresa_id
     FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'La factura no existe en la empresa autorizada.'
        USING ERRCODE = '42501';
    END IF;
    IF v_estado_existente <> 'borrador' THEN
      RAISE EXCEPTION 'Solo se pueden editar facturas en borrador.'
        USING ERRCODE = '42501';
    END IF;

    UPDATE public.facturas
       SET emisor_id = v_factura.emisor_id,
           numero = v_factura.numero,
           numero_factura = v_factura.numero_factura,
           serie = v_factura.serie,
           fecha = v_factura.fecha,
           fecha_hora_emision = v_factura.fecha_hora_emision,
           fecha_vencimiento = v_factura.fecha_vencimiento,
           tipo_dte = v_factura.tipo_dte,
           moneda = v_factura.moneda,
           tasa_cambio = v_factura.tasa_cambio,
           condicion_pago = v_factura.condicion_pago,
           numero_autorizacion = v_factura.numero_autorizacion,
           fecha_certificacion = v_factura.fecha_certificacion,
           cliente_nombre = v_factura.cliente_nombre,
           cliente_nit = v_factura.cliente_nit,
           cliente_id = v_factura.cliente_id,
           direccion_receptor = v_factura.direccion_receptor,
           municipio_receptor = v_factura.municipio_receptor,
           departamento_receptor = v_factura.departamento_receptor,
           pais_receptor = v_factura.pais_receptor,
           codigo_postal_receptor = v_factura.codigo_postal_receptor,
           correo_receptor = v_factura.correo_receptor,
           telefono_receptor = v_factura.telefono_receptor,
           numero_cuenta = v_factura.numero_cuenta,
           total_descuentos = v_factura.total_descuentos,
           descripcion = v_factura.descripcion,
           detalles = v_factura.detalles,
           subtotal = v_factura.subtotal,
           tasa_iva = v_factura.tasa_iva,
           impuestos = v_factura.impuestos,
           total = v_factura.total,
           metodo_pago = v_factura.metodo_pago,
           notas = v_factura.notas,
           reserva_id = v_factura.reserva_id,
           cotizacion_id = v_factura.cotizacion_id,
           nit_emisor = v_factura.nit_emisor,
           nombre_emisor = v_factura.nombre_emisor,
           codigo_establecimiento = v_factura.codigo_establecimiento,
           regimen = v_factura.regimen,
           total_gravado = v_factura.total_gravado,
           total_exento = v_factura.total_exento,
           total_exonerado = v_factura.total_exonerado,
           total_no_sujeto = v_factura.total_no_sujeto,
           textos_frases = v_factura.textos_frases,
           qr_imagen = v_factura.qr_imagen
     WHERE id = p_factura_id
       AND empresa_id = v_empresa_id
       AND estado = 'borrador'
    RETURNING id INTO v_factura_id;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'La factura cambio de estado y ya no puede editarse.'
        USING ERRCODE = '42501';
    END IF;
    v_creado := false;
  END IF;

  RETURN jsonb_build_object(
    'ok', true,
    'factura_id', v_factura_id,
    'creado', v_creado
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.api_cambiar_estado_factura(
  p_factura_id uuid,
  p_estado text
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog, public, authz, pg_temp
AS $$
DECLARE
  v_auth_id uuid;
  v_empresa_id uuid;
  v_estado_actual text;
BEGIN
  v_auth_id := auth.uid();
  IF v_auth_id IS NULL THEN
    RAISE EXCEPTION 'Se requiere una sesion autenticada.'
      USING ERRCODE = '42501';
  END IF;
  IF p_factura_id IS NULL OR p_estado IS NULL OR p_estado NOT IN ('emitida', 'anulada') THEN
    RAISE EXCEPTION 'Solo se permite emitir o anular una factura.'
      USING ERRCODE = '22023';
  END IF;

  SELECT f.empresa_id, f.estado
    INTO v_empresa_id, v_estado_actual
    FROM public.facturas f
   WHERE f.id = p_factura_id
   FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'La factura solicitada no existe.'
      USING ERRCODE = 'P0002';
  END IF;

  IF NOT authz.es_super_admin()
     AND NOT EXISTS (
       SELECT 1
         FROM authz.empresas_autorizadas() AS autorizada(empresa_id)
        WHERE autorizada.empresa_id = v_empresa_id
     ) THEN
    RAISE EXCEPTION 'No tienes autorizacion para cambiar esta factura.'
      USING ERRCODE = '42501';
  END IF;

  IF v_estado_actual IN ('pagada', 'parcial') THEN
    RAISE EXCEPTION 'Los estados de pago solo cambian al registrar un pago.'
      USING ERRCODE = '42501';
  END IF;
  IF p_estado = 'emitida' AND v_estado_actual <> 'borrador' THEN
    RAISE EXCEPTION 'Solo se pueden emitir facturas en borrador.'
      USING ERRCODE = '42501';
  END IF;
  IF p_estado = 'anulada' AND v_estado_actual NOT IN ('borrador', 'emitida', 'certificada') THEN
    RAISE EXCEPTION 'El estado actual de la factura no permite anularla.'
      USING ERRCODE = '42501';
  END IF;
  IF p_estado = 'anulada'
     AND EXISTS (
       SELECT 1
         FROM public.pagos_recibidos p
        WHERE p.factura_id = p_factura_id
     ) THEN
    RAISE EXCEPTION 'No se puede anular la factura: existen pagos recibidos asociados.'
      USING ERRCODE = '42501';
  END IF;
  IF p_estado = 'anulada'
     AND EXISTS (
       SELECT 1
         FROM public.movimientos_bancarios m
        WHERE m.factura_id = p_factura_id
     ) THEN
    RAISE EXCEPTION 'No se puede anular la factura: existen movimientos bancarios asociados.'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.facturas
     SET estado = p_estado
   WHERE id = p_factura_id
     AND empresa_id = v_empresa_id;

  RETURN jsonb_build_object(
    'ok', true,
    'factura_id', p_factura_id,
    'estado', p_estado
  );
END;
$$;

ALTER FUNCTION public.api_guardar_factura(jsonb, uuid) OWNER TO financial_executor;
ALTER FUNCTION public.api_cambiar_estado_factura(uuid, text) OWNER TO financial_executor;

REVOKE ALL ON FUNCTION public.api_guardar_factura(jsonb, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.api_cambiar_estado_factura(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.api_guardar_factura(jsonb, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.api_cambiar_estado_factura(uuid, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.trg_proteger_campos_pago_factura()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
  IF TG_OP = 'UPDATE'
     AND (
       OLD.saldo_pendiente IS DISTINCT FROM NEW.saldo_pendiente
       OR OLD.anticipo_aplicado IS DISTINCT FROM NEW.anticipo_aplicado
       OR OLD.fecha_pago IS DISTINCT FROM NEW.fecha_pago
       OR NEW.estado IN ('pagada', 'parcial')
       OR OLD.estado IN ('pagada', 'parcial')
     )
     AND current_user <> 'financial_executor' THEN
    RAISE EXCEPTION 'Los saldos, fechas y estados de pago solo pueden actualizarse por el procedimiento real de registro de pagos.'
      USING ERRCODE = '42501';
  END IF;

  IF TG_OP = 'INSERT'
     AND NEW.estado IN ('pagada', 'parcial')
     AND current_user <> 'financial_executor' THEN
    RAISE EXCEPTION 'Los estados pagada y parcial solo pueden establecerse por el procedimiento real de registro de pagos.'
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$$;

ALTER FUNCTION public.trg_proteger_campos_pago_factura() OWNER TO financial_executor;
REVOKE ALL ON FUNCTION public.trg_proteger_campos_pago_factura() FROM PUBLIC, anon, authenticated;
-- CREATE TRIGGER verifica EXECUTE para el rol que lo instala; permiso temporal
-- solo para postgres, que es propietario de public.facturas.
GRANT EXECUTE ON FUNCTION public.trg_proteger_campos_pago_factura() TO postgres;

-- El trigger se instala como postgres, propietario de public.facturas.
-- financial_executor conserva únicamente la propiedad de la función invocada.
RESET ROLE;

DROP TRIGGER IF EXISTS trg_proteger_campos_pago_factura ON public.facturas;
CREATE TRIGGER trg_proteger_campos_pago_factura
  BEFORE INSERT OR UPDATE ON public.facturas
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_proteger_campos_pago_factura();

-- La RPC de pagos ya puede pertenecer a financial_executor; se vuelve a asumir
-- ese rol solo para reemplazar/configurar sus funciones.
SET ROLE financial_executor;
REVOKE EXECUTE ON FUNCTION public.trg_proteger_campos_pago_factura() FROM postgres;

CREATE OR REPLACE FUNCTION financial_private.api_registrar_pago_recibido(
  p_pago_id uuid,
  p_empresa_id uuid,
  p_fecha date,
  p_cliente_nombre text,
  p_monto numeric,
  p_metodo text,
  p_referencia text DEFAULT '',
  p_concepto text DEFAULT '',
  p_reserva_id uuid DEFAULT NULL,
  p_factura_id uuid DEFAULT NULL,
  p_cotizacion_id uuid DEFAULT NULL,
  p_cuenta_bancaria_id uuid DEFAULT NULL,
  p_emisor_id uuid DEFAULT NULL,
  p_notas text DEFAULT ''
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog, public, authz, financial_private, pg_temp
AS $$
DECLARE
  v_auth_id uuid;
  v_pago_existente uuid;
  v_pago_empresa uuid;
  v_pago_cuenta uuid;
  v_pago_monto numeric;
  v_pago_referencia text;
  v_pago_fecha date;
  v_pago_cliente_nombre text;
  v_pago_metodo text;
  v_pago_concepto text;
  v_pago_reserva uuid;
  v_pago_factura uuid;
  v_pago_cotizacion uuid;
  v_pago_emisor uuid;
  v_pago_notas text;
  v_pago_movimiento uuid;
  v_movimiento_count bigint;
  v_movimiento_empresa uuid;
  v_movimiento_cuenta uuid;
  v_movimiento_monto numeric;
  v_movimiento_referencia text;
  v_movimiento_tipo text;
  v_movimiento_factura uuid;
  v_movimiento_cotizacion uuid;
  v_saldo_factura numeric;
  v_movimiento_existente uuid;
  v_cuenta_empresa uuid;
  v_factura_empresa uuid;
  v_reserva_empresa uuid;
  v_cotizacion_empresa uuid;
  v_emisor_empresa uuid;
  v_saldo numeric;
  v_saldo_nuevo numeric;
  v_estado text;
  v_pago_payload jsonb;
  v_movimiento_payload jsonb;
BEGIN
  v_auth_id := auth.uid();
  IF v_auth_id IS NULL THEN
    RAISE EXCEPTION 'Se requiere una sesion autenticada.'
      USING ERRCODE = '42501';
  END IF;
  IF p_pago_id IS NULL OR p_empresa_id IS NULL OR p_cuenta_bancaria_id IS NULL THEN
    RAISE EXCEPTION 'Pago, empresa y cuenta bancaria son obligatorios.'
      USING ERRCODE = '22023';
  END IF;
  IF p_fecha IS NULL OR NULLIF(btrim(p_cliente_nombre), '') IS NULL THEN
    RAISE EXCEPTION 'La fecha y el nombre del cliente son obligatorios.'
      USING ERRCODE = '22023';
  END IF;
  IF p_monto IS NULL
     OR p_monto <= 0
     OR p_monto::text IN ('NaN', 'Infinity', '-Infinity') THEN
    RAISE EXCEPTION 'El monto del pago debe ser un numero finito mayor que cero.'
      USING ERRCODE = '22023';
  END IF;
  IF p_metodo IS NULL OR p_metodo NOT IN ('efectivo', 'transferencia', 'deposito', 'tarjeta', 'cheque') THEN
    RAISE EXCEPTION 'El metodo de pago no es valido.'
      USING ERRCODE = '22023';
  END IF;
  IF NOT authz.es_super_admin()
     AND NOT EXISTS (
       SELECT 1
         FROM authz.empresas_autorizadas() AS autorizada(empresa_id)
        WHERE autorizada.empresa_id = p_empresa_id
     ) THEN
    RAISE EXCEPTION 'No tienes autorizacion para registrar pagos en esta empresa.'
      USING ERRCODE = '42501';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtext(p_pago_id::text));

  SELECT p.id,
         p.empresa_id,
         p.cuenta_bancaria_id,
         p.monto,
         p.referencia,
         p.fecha,
         p.cliente_nombre,
         p.metodo,
         p.concepto,
         p.reserva_id,
         p.factura_id,
         p.cotizacion_id,
         p.emisor_id,
         p.notas,
         p.movimiento_bancario_id
    INTO v_pago_existente,
         v_pago_empresa,
         v_pago_cuenta,
         v_pago_monto,
         v_pago_referencia,
         v_pago_fecha,
         v_pago_cliente_nombre,
         v_pago_metodo,
         v_pago_concepto,
         v_pago_reserva,
         v_pago_factura,
         v_pago_cotizacion,
         v_pago_emisor,
         v_pago_notas,
         v_pago_movimiento
    FROM public.pagos_recibidos p
   WHERE p.id = p_pago_id
   FOR UPDATE;
  IF FOUND THEN
    IF v_pago_empresa IS DISTINCT FROM p_empresa_id
       OR v_pago_cuenta IS DISTINCT FROM p_cuenta_bancaria_id
       OR v_pago_monto IS DISTINCT FROM p_monto
       OR v_pago_referencia IS DISTINCT FROM p_referencia
       OR v_pago_fecha IS DISTINCT FROM p_fecha
       OR v_pago_cliente_nombre IS DISTINCT FROM p_cliente_nombre
       OR v_pago_metodo IS DISTINCT FROM p_metodo
       OR v_pago_concepto IS DISTINCT FROM p_concepto
       OR v_pago_reserva IS DISTINCT FROM p_reserva_id
       OR v_pago_factura IS DISTINCT FROM p_factura_id
       OR v_pago_cotizacion IS DISTINCT FROM p_cotizacion_id
       OR v_pago_emisor IS DISTINCT FROM p_emisor_id
       OR v_pago_notas IS DISTINCT FROM p_notas THEN
      RAISE EXCEPTION 'El identificador del pago no coincide con el registro original.'
        USING ERRCODE = '42501';
    END IF;

    SELECT count(*)
      INTO v_movimiento_count
      FROM public.movimientos_bancarios m
     WHERE m.origen_tipo = 'pago_cliente'
       AND m.origen_id = p_pago_id;

    IF v_movimiento_count <> 1 THEN
      RAISE EXCEPTION 'El pago no tiene exactamente un movimiento bancario asociado.'
        USING ERRCODE = 'P0001';
    END IF;
    SELECT m.id,
           m.empresa_id,
           m.cuenta_id,
           m.monto,
           m.referencia,
           m.tipo,
           m.factura_id,
           m.cotizacion_id
      INTO v_movimiento_existente,
           v_movimiento_empresa,
           v_movimiento_cuenta,
           v_movimiento_monto,
           v_movimiento_referencia,
           v_movimiento_tipo,
           v_movimiento_factura,
           v_movimiento_cotizacion
      FROM public.movimientos_bancarios m
     WHERE m.origen_tipo = 'pago_cliente'
       AND m.origen_id = p_pago_id;

    IF NOT FOUND OR v_movimiento_existente IS NULL THEN
      RAISE EXCEPTION 'El movimiento bancario asociado al pago no existe.'
        USING ERRCODE = 'P0001';
    END IF;

    IF v_movimiento_empresa IS DISTINCT FROM p_empresa_id
       OR v_movimiento_cuenta IS DISTINCT FROM p_cuenta_bancaria_id
       OR v_movimiento_monto IS DISTINCT FROM p_monto
       OR v_movimiento_referencia IS DISTINCT FROM p_referencia
       OR v_movimiento_tipo IS DISTINCT FROM 'ingreso'
       OR v_movimiento_factura IS DISTINCT FROM p_factura_id
       OR v_movimiento_cotizacion IS DISTINCT FROM p_cotizacion_id THEN
      RAISE EXCEPTION 'El movimiento bancario del pago no coincide con el registro original.'
        USING ERRCODE = 'P0001';
    END IF;

    IF v_pago_movimiento IS NOT NULL
       AND v_pago_movimiento IS DISTINCT FROM v_movimiento_existente THEN
      RAISE EXCEPTION 'La referencia al movimiento bancario del pago no coincide.'
        USING ERRCODE = 'P0001';
    END IF;
    IF v_pago_movimiento IS NULL THEN
      UPDATE public.pagos_recibidos
         SET movimiento_bancario_id = v_movimiento_existente
       WHERE id = p_pago_id
         AND empresa_id = p_empresa_id
         AND movimiento_bancario_id IS NULL;
    END IF;

    IF p_factura_id IS NOT NULL THEN
      SELECT COALESCE(f.saldo_pendiente, f.total)
        INTO v_saldo_factura
        FROM public.facturas f
       WHERE f.id = p_factura_id
         AND f.empresa_id = p_empresa_id;
    END IF;

    RETURN jsonb_build_object(
      'ok', true,
      'creado', false,
      'pago_id', p_pago_id,
      'movimiento_id', v_movimiento_existente,
      'saldo_factura', v_saldo_factura
    );
  END IF;

  SELECT c.empresa_id
    INTO v_cuenta_empresa
    FROM public.cuentas_bancarias c
   WHERE c.id = p_cuenta_bancaria_id
     AND c.activa = true
   FOR UPDATE;
  IF NOT FOUND OR v_cuenta_empresa <> p_empresa_id THEN
    RAISE EXCEPTION 'La cuenta bancaria no existe, esta inactiva o no pertenece a la empresa.'
      USING ERRCODE = '42501';
  END IF;

  IF p_reserva_id IS NOT NULL THEN
    SELECT r.empresa_id INTO v_reserva_empresa
      FROM public.reservas r
     WHERE r.id = p_reserva_id
     FOR SHARE;
    IF NOT FOUND OR v_reserva_empresa <> p_empresa_id THEN
      RAISE EXCEPTION 'La reserva no pertenece a la empresa autorizada.'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  IF p_cotizacion_id IS NOT NULL THEN
    SELECT c.empresa_id INTO v_cotizacion_empresa
      FROM public.cotizaciones c
     WHERE c.id = p_cotizacion_id
     FOR SHARE;
    IF NOT FOUND OR v_cotizacion_empresa <> p_empresa_id THEN
      RAISE EXCEPTION 'La cotizacion no pertenece a la empresa autorizada.'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  IF p_emisor_id IS NOT NULL THEN
    SELECT e.empresa_id INTO v_emisor_empresa
      FROM public.emisores e
     WHERE e.id = p_emisor_id
     FOR SHARE;
    IF NOT FOUND OR v_emisor_empresa <> p_empresa_id THEN
      RAISE EXCEPTION 'El emisor no pertenece a la empresa autorizada.'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  IF p_factura_id IS NOT NULL THEN
    SELECT f.empresa_id,
           COALESCE(f.saldo_pendiente, f.total)
      INTO v_factura_empresa, v_saldo
      FROM public.facturas f
     WHERE f.id = p_factura_id
     FOR UPDATE;
    IF NOT FOUND OR v_factura_empresa <> p_empresa_id THEN
      RAISE EXCEPTION 'La factura no existe o no pertenece a la empresa autorizada.'
        USING ERRCODE = '42501';
    END IF;
    IF EXISTS (
      SELECT 1 FROM public.facturas f
       WHERE f.id = p_factura_id
         AND f.estado = 'anulada'
    ) THEN
      RAISE EXCEPTION 'No se pueden registrar pagos sobre una factura anulada.'
        USING ERRCODE = '42501';
    END IF;
    IF v_saldo IS NULL OR v_saldo < 0 THEN
      RAISE EXCEPTION 'La factura no tiene un saldo pendiente valido.'
        USING ERRCODE = '22023';
    END IF;
    IF p_monto > v_saldo THEN
      RAISE EXCEPTION 'El pago excede el saldo pendiente de la factura.'
        USING ERRCODE = '22023';
    END IF;
    v_saldo_nuevo := GREATEST(v_saldo - p_monto, 0);
    v_estado := CASE WHEN v_saldo_nuevo = 0 THEN 'pagada' ELSE 'parcial' END;
  END IF;

  v_pago_payload := jsonb_build_object(
    'id', p_pago_id,
    'created_at', now(),
    'empresa_id', p_empresa_id,
    'fecha', p_fecha,
    'cliente_nombre', p_cliente_nombre,
    'monto', p_monto,
    'metodo', p_metodo,
    'referencia', p_referencia,
    'concepto', p_concepto,
    'reserva_id', p_reserva_id,
    'factura_id', p_factura_id,
    'cotizacion_id', p_cotizacion_id,
    'cuenta_bancaria_id', p_cuenta_bancaria_id,
    'emisor_id', p_emisor_id,
    'notas', p_notas
  );
  INSERT INTO public.pagos_recibidos
  SELECT r.*
    FROM jsonb_populate_record(NULL::public.pagos_recibidos, v_pago_payload) r;

  v_movimiento_payload := jsonb_build_object(
    'id', gen_random_uuid(),
    'created_at', now(),
    'empresa_id', p_empresa_id,
    'cuenta_id', p_cuenta_bancaria_id,
    'fecha', p_fecha,
    'tipo', 'ingreso',
    'descripcion', COALESCE(NULLIF(btrim(p_concepto), ''), 'Pago recibido'),
    'monto', p_monto,
    'referencia', p_referencia,
    'categoria', 'clientes',
    'conciliado', false,
    'estado', 'activo',
    'origen_tipo', 'pago_cliente',
    'origen_id', p_pago_id,
    'tipo_flujo', 'OPERATIVA',
    'factura_id', p_factura_id,
    'cotizacion_id', p_cotizacion_id,
    'notas', p_notas
  );
  INSERT INTO public.movimientos_bancarios
  SELECT r.*
    FROM jsonb_populate_record(NULL::public.movimientos_bancarios, v_movimiento_payload) r
  RETURNING id INTO v_movimiento_existente;

  UPDATE public.pagos_recibidos
     SET movimiento_bancario_id = v_movimiento_existente
   WHERE id = p_pago_id
     AND empresa_id = p_empresa_id;

  IF p_factura_id IS NOT NULL THEN
    UPDATE public.facturas
       SET saldo_pendiente = v_saldo_nuevo,
           anticipo_aplicado = COALESCE(anticipo_aplicado, 0) + p_monto,
           fecha_pago = p_fecha::timestamp,
           estado = v_estado
     WHERE id = p_factura_id
       AND empresa_id = p_empresa_id
       AND estado <> 'anulada';
  END IF;

  RETURN jsonb_build_object(
    'ok', true,
    'creado', true,
    'pago_id', p_pago_id,
    'movimiento_id', v_movimiento_existente,
    'saldo_factura', v_saldo_nuevo
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.api_registrar_pago_recibido(
  p_pago_id uuid,
  p_empresa_id uuid,
  p_fecha date,
  p_cliente_nombre text,
  p_monto numeric,
  p_metodo text,
  p_referencia text,
  p_concepto text,
  p_reserva_id uuid,
  p_factura_id uuid,
  p_cotizacion_id uuid,
  p_cuenta_bancaria_id uuid,
  p_emisor_id uuid,
  p_notas text
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog, public, authz, financial_private, pg_temp
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Se requiere una sesion autenticada.'
      USING ERRCODE = '42501';
  END IF;
  IF p_empresa_id IS NULL THEN
    RAISE EXCEPTION 'La empresa es obligatoria.'
      USING ERRCODE = '22023';
  END IF;
  IF NOT authz.es_super_admin()
     AND NOT EXISTS (
       SELECT 1
         FROM authz.empresas_autorizadas() AS autorizada(empresa_id)
        WHERE autorizada.empresa_id = p_empresa_id
     ) THEN
    RAISE EXCEPTION 'No tienes autorizacion para registrar pagos en esta empresa.'
      USING ERRCODE = '42501';
  END IF;

  RETURN financial_private.api_registrar_pago_recibido(
    p_pago_id, p_empresa_id, p_fecha, p_cliente_nombre, p_monto,
    p_metodo, p_referencia, p_concepto, p_reserva_id, p_factura_id,
    p_cotizacion_id, p_cuenta_bancaria_id, p_emisor_id, p_notas
  );
END;
$$;

REVOKE ALL ON FUNCTION financial_private.api_registrar_pago_recibido(
  uuid,uuid,date,text,numeric,text,text,text,uuid,uuid,uuid,uuid,uuid,text
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION financial_private.api_registrar_pago_recibido(
  uuid,uuid,date,text,numeric,text,text,text,uuid,uuid,uuid,uuid,uuid,text
) TO financial_executor;

REVOKE ALL ON FUNCTION public.api_registrar_pago_recibido(
  uuid,uuid,date,text,numeric,text,text,text,uuid,uuid,uuid,uuid,uuid,text
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.api_registrar_pago_recibido(
  uuid,uuid,date,text,numeric,text,text,text,uuid,uuid,uuid,uuid,uuid,text
) TO authenticated;
GRANT EXECUTE ON FUNCTION public.api_registrar_pago_recibido(
  uuid,uuid,date,text,numeric,text,text,text,uuid,uuid,uuid,uuid,uuid,text
) TO financial_executor;

ALTER FUNCTION financial_private.api_registrar_pago_recibido(uuid,uuid,date,text,numeric,text,text,text,uuid,uuid,uuid,uuid,uuid,text)
  OWNER TO financial_executor;
ALTER FUNCTION public.api_registrar_pago_recibido(uuid,uuid,date,text,numeric,text,text,text,uuid,uuid,uuid,uuid,uuid,text)
  OWNER TO financial_executor;

RESET ROLE;

REVOKE CREATE ON SCHEMA public, financial_private FROM financial_executor;

DO $$
BEGIN
  IF has_table_privilege('authenticated', 'public.facturas', 'INSERT')
     OR has_table_privilege('authenticated', 'public.facturas', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.facturas', 'DELETE')
     OR has_table_privilege('authenticated', 'public.facturas', 'TRUNCATE') THEN
    RAISE EXCEPTION 'La escritura directa de facturas sigue habilitada para authenticated.';
  END IF;
  IF has_table_privilege('authenticated', 'public.pagos_recibidos', 'INSERT')
     OR has_table_privilege('authenticated', 'public.pagos_recibidos', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.pagos_recibidos', 'DELETE')
     OR has_table_privilege('authenticated', 'public.pagos_recibidos', 'TRUNCATE')
     OR has_table_privilege('authenticated', 'public.movimientos_bancarios', 'INSERT')
     OR has_table_privilege('authenticated', 'public.movimientos_bancarios', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.movimientos_bancarios', 'DELETE')
     OR has_table_privilege('authenticated', 'public.movimientos_bancarios', 'TRUNCATE') THEN
    RAISE EXCEPTION 'La escritura directa de pagos o movimientos sigue habilitada para authenticated.';
  END IF;

  IF has_function_privilege('anon', 'public.api_guardar_factura(jsonb,uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.api_cambiar_estado_factura(uuid,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.api_registrar_pago_recibido(uuid,uuid,date,text,numeric,text,text,text,uuid,uuid,uuid,uuid,uuid,text)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'financial_private.api_registrar_pago_recibido(uuid,uuid,date,text,numeric,text,text,text,uuid,uuid,uuid,uuid,uuid,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon no debe poder ejecutar las RPC de facturas.';
  END IF;
END;
$$;
