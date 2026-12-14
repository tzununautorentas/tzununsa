-- FASE 3.7b: correccion para crear empresas desde el panel de administracion.
-- Reemplaza la funcion existente sin cambiar su firma ni sus privilegios.
-- Requiere que authz.gestion_crear_empresa(jsonb, text) y las tablas/columnas
-- de la migracion FASE 3.7 ya existan. No modifica empresas ni datos previos.

CREATE OR REPLACE FUNCTION authz.gestion_crear_empresa(
  p_datos jsonb,
  p_admin_email text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = public, authz, pg_temp
AS $$
DECLARE
  v_nombre       text;
  v_id           uuid := gen_random_uuid();
  v_admin_us     bigint;
  v_rol_admin    bigint;
  v_email_actor  text;
  v_col          text;
  v_col_list     text := '';
  v_val_list     text := '';
  v_insert_sql   text;
BEGIN
  IF NOT authz.es_super_admin() THEN
    RAISE EXCEPTION 'Solo el super administrador puede crear empresas'
      USING ERRCODE = '42501', HINT = 'F3D7_NO_AUTORIZADO';
  END IF;

  IF p_datos IS NULL THEN
    RAISE EXCEPTION 'Datos de empresa requeridos'
      USING ERRCODE = '22023', HINT = 'F3D7_DATOS_INVALIDOS';
  END IF;

  v_nombre := NULLIF(trim(COALESCE(p_datos ->> 'nombre', '')), '');
  IF v_nombre IS NULL THEN
    RAISE EXCEPTION 'El nombre de la empresa es obligatorio'
      USING ERRCODE = '22023', HINT = 'F3D7_EMPRESA_SIN_NOMBRE';
  END IF;

  IF EXISTS (
    SELECT 1
      FROM public.empresas
     WHERE lower(nombre) = lower(v_nombre)
  ) THEN
    RAISE EXCEPTION 'Ya existe una empresa con ese nombre'
      USING ERRCODE = '23505', HINT = 'F3D7_EMPRESA_NOMBRE_DUPLICADO';
  END IF;

  FOR v_col IN
    SELECT column_name
      FROM information_schema.columns
     WHERE table_schema = 'public'
       AND table_name = 'empresas'
       AND column_name = ANY (ARRAY[
            'nombre','nit','direccion','telefono','email','eslogan',
            'contacto','tel_contacto','email_contacto','web',
            'banco1','banco2','banco_usd',
            'firmante','tel_firmante','cargo_firmante','cargo_catalogo',
            'tarifa_limpieza','firma_digital','titulo_footer','cierre_corporativo','nota_pie',
            'termino_pago_def','moneda_def','pago_def','tasa_iva','tasa_cambio',
            'logo_url'
       ])
     ORDER BY ordinal_position
  LOOP
    IF v_col_list <> '' THEN
      v_col_list := v_col_list || ', ';
    END IF;
    v_col_list := v_col_list || quote_ident(v_col);

    IF v_val_list <> '' THEN
      v_val_list := v_val_list || ', ';
    END IF;

    IF v_col IN ('tarifa_limpieza','tasa_iva','tasa_cambio') THEN
      v_val_list := v_val_list || format(
        'COALESCE(NULLIF($1 ->> %L, %L)::numeric, %L)',
        v_col,
        '',
        CASE v_col
          WHEN 'tarifa_limpieza' THEN '75.00'
          WHEN 'tasa_iva' THEN '5'
          ELSE '7.70'
        END
      );
    ELSIF v_col = 'cargo_catalogo' THEN
      v_val_list := v_val_list || format(
        'COALESCE($1 -> %L, ''[]''::jsonb)',
        v_col
      );
    ELSIF v_col = 'moneda_def' THEN
      v_val_list := v_val_list || format(
        'COALESCE(NULLIF($1 ->> %L, %L), %L)',
        v_col,
        '',
        'GTQ'
      );
    ELSIF v_col = 'pago_def' THEN
      v_val_list := v_val_list || format(
        'COALESCE(NULLIF($1 ->> %L, %L), %L)',
        v_col,
        '',
        'efectivo'
      );
    ELSE
      v_val_list := v_val_list || format('$1 ->> %L', v_col);
    END IF;
  END LOOP;

  IF position('nombre' IN v_col_list) = 0 THEN
    RAISE EXCEPTION 'Incompatibilidad estructural: falta la columna empresas.nombre (ver PC0)'
      USING ERRCODE = '0A000', HINT = 'F3D7_EMPRESA_SIN_NOMBRE';
  END IF;

  v_insert_sql := format(
    'INSERT INTO public.empresas (id, %s) VALUES (%L, %s)',
    v_col_list,
    v_id::text,
    v_val_list
  );

  BEGIN
    EXECUTE v_insert_sql USING p_datos;
  EXCEPTION
    WHEN invalid_text_representation OR numeric_value_out_of_range OR wrong_object_type THEN
      RAISE EXCEPTION 'Datos de la empresa invalidos'
        USING ERRCODE = '22000', HINT = 'F3D7_DATOS_INVALIDOS';
  END;

  IF p_admin_email IS NOT NULL AND trim(p_admin_email) <> '' THEN
    SELECT id
      INTO v_admin_us
      FROM public.usuarios_sistema
     WHERE lower(email) = lower(trim(p_admin_email))
       AND activo
     ORDER BY created_at
     LIMIT 1;

    IF v_admin_us IS NULL THEN
      RAISE EXCEPTION 'No existe un perfil con ese correo: crea primero el usuario administrador'
        USING ERRCODE = 'P0001', HINT = 'F3D7_USUARIO_NO_ENCONTRADO';
    END IF;

    SELECT id
      INTO v_rol_admin
      FROM public.roles
     WHERE nombre = 'admin';

    IF v_rol_admin IS NULL THEN
      RAISE EXCEPTION 'Rol admin inexistente'
        USING ERRCODE = '22023', HINT = 'F3D7_ROL_INEXISTENTE';
    END IF;

    PERFORM authz.gestion_vincular_usuario(v_admin_us, v_id, v_rol_admin, true);
  END IF;

  v_email_actor := auth.jwt() ->> 'email';
  INSERT INTO authz.bitacora_gestion (
    actor_auth_id, actor_email, accion, entidad, entidad_id, empresa_id, detalle
  )
  VALUES (
    auth.uid(), v_email_actor, 'crear_empresa', 'empresas', v_id::text, v_id,
    jsonb_build_object('nombre', v_nombre, 'admin_email', p_admin_email)
  );

  RETURN v_id;
END;
$$;
