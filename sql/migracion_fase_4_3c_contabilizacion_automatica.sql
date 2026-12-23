-- FASE 4.3C — RPC de contabilización automática por evento
-- Solo estructura/función; no ejecuta contabilizaciones ni backfill.
-- Aplicar y validar únicamente en Supabase PRUEBAS.

BEGIN;

GRANT CREATE ON SCHEMA public TO financial_executor;

CREATE OR REPLACE FUNCTION public.api_contabilizar_evento(
  p_empresa_id uuid,
  p_origen_tipo text,
  p_origen_id uuid,
  p_evento_tipo text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO pg_catalog, public, authz, pg_temp
AS $function$
DECLARE
  v_existing_id uuid;
  v_asiento_id uuid;
  v_event_id uuid := p_origen_id;
  v_fecha date;
  v_descripcion text;
  v_referencia text;
  v_categoria text;
  v_has_specific boolean := false;
  v_rule record;
  v_base numeric;
  v_importe numeric(14,2);
  v_cuenta_id uuid;
  v_bank_id uuid;
  v_lineas jsonb := '[]'::jsonb;
  v_line_count integer := 0;
  v_debe numeric(14,2) := 0;
  v_haber numeric(14,2) := 0;
  v_pair_count integer := 0;
  v_factura public.facturas%ROWTYPE;
  v_pago public.pagos_recibidos%ROWTYPE;
  v_mov public.movimientos_bancarios%ROWTYPE;
  v_mov_contraparte public.movimientos_bancarios%ROWTYPE;
BEGIN
  IF p_empresa_id IS NULL OR p_origen_id IS NULL
     OR p_origen_tipo IS NULL OR p_evento_tipo IS NULL THEN
    RAISE EXCEPTION 'Empresa, origen y evento son obligatorios'
      USING ERRCODE='22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM authz.empresas_autorizadas() AS ea(empresa_id)
    WHERE ea.empresa_id = p_empresa_id
  ) THEN
    RAISE EXCEPTION 'Empresa no autorizada'
      USING ERRCODE='42501';
  END IF;

  IF p_evento_tipo NOT IN (
    'factura_certificada','pago_recibido',
    'ingreso_bancario','egreso_bancario','transferencia_interna'
  ) THEN
    RAISE EXCEPTION 'Tipo de evento contable no permitido'
      USING ERRCODE='22023';
  END IF;

  -- Idempotencia: un origen/evento solo se contabiliza una vez, incluso si luego se reversa.
  SELECT id INTO v_existing_id
  FROM public.asientos_contables
  WHERE empresa_id=p_empresa_id
    AND origen_tipo=p_origen_tipo
    AND origen_id=p_origen_id
    AND evento_tipo=p_evento_tipo;

  IF FOUND THEN
    RETURN v_existing_id;
  END IF;

  -- 1. Validar el origen y extraer sus importes, fecha y categoría.
  IF p_evento_tipo='factura_certificada' THEN
    IF p_origen_tipo <> 'facturas' THEN
      RAISE EXCEPTION 'factura_certificada requiere origen_tipo facturas'
        USING ERRCODE='22023';
    END IF;

    SELECT * INTO v_factura
    FROM public.facturas
    WHERE id=p_origen_id AND empresa_id=p_empresa_id;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Factura inexistente o de otra empresa'
        USING ERRCODE='42501';
    END IF;
    IF v_factura.estado NOT IN ('certificada','parcial','pagada') THEN
      RAISE EXCEPTION 'Solo se contabilizan facturas certificadas'
        USING ERRCODE='22023';
    END IF;

    v_fecha := COALESCE(v_factura.fecha_emision,CURRENT_DATE);
    v_descripcion := 'Factura certificada ' || COALESCE(v_factura.numero,'');
    v_referencia := v_factura.numero;
    v_categoria := upper(NULLIF(btrim(v_factura.regimen),''));

  ELSIF p_evento_tipo='pago_recibido' THEN
    IF p_origen_tipo <> 'pagos_recibidos' THEN
      RAISE EXCEPTION 'pago_recibido requiere origen_tipo pagos_recibidos'
        USING ERRCODE='22023';
    END IF;

    SELECT * INTO v_pago
    FROM public.pagos_recibidos
    WHERE id=p_origen_id AND empresa_id=p_empresa_id;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Pago inexistente o de otra empresa'
        USING ERRCODE='42501';
    END IF;
    IF COALESCE(v_pago.monto,0) <= 0 THEN
      RAISE EXCEPTION 'El pago debe tener un monto mayor que cero'
        USING ERRCODE='22023';
    END IF;

    IF v_pago.factura_id IS NOT NULL AND EXISTS (
      SELECT 1 FROM public.facturas f
      WHERE f.id=v_pago.factura_id
        AND f.empresa_id=p_empresa_id
        AND f.estado='anulada'
    ) THEN
      RAISE EXCEPTION 'No se contabiliza un pago asociado a una factura anulada'
        USING ERRCODE='22023';
    END IF;

    v_fecha := COALESCE(v_pago.fecha,CURRENT_DATE);
    v_descripcion := 'Pago recibido ' || COALESCE(NULLIF(v_pago.concepto,''),NULLIF(v_pago.cliente_nombre,''),'');
    v_referencia := v_pago.referencia;
    v_categoria := lower(NULLIF(btrim(v_pago.metodo),''));

    -- Si el pago está enlazado a un movimiento, comprobarlo y usar su cuenta bancaria.
    IF v_pago.movimiento_bancario_id IS NOT NULL THEN
      SELECT * INTO v_mov
      FROM public.movimientos_bancarios
      WHERE id=v_pago.movimiento_bancario_id
        AND empresa_id=p_empresa_id
        AND estado='activo';

      IF NOT FOUND OR v_mov.tipo <> 'ingreso' THEN
        RAISE EXCEPTION 'El movimiento bancario vinculado al pago no existe, no está activo o no es un ingreso'
          USING ERRCODE='23514';
      END IF;
      IF v_pago.cuenta_bancaria_id IS NOT NULL
         AND v_mov.cuenta_id IS NOT NULL
         AND v_pago.cuenta_bancaria_id IS DISTINCT FROM v_mov.cuenta_id THEN
        RAISE EXCEPTION 'La cuenta bancaria del pago no coincide con la del movimiento vinculado'
          USING ERRCODE='23514';
      END IF;
    END IF;

  ELSIF p_evento_tipo IN ('ingreso_bancario','egreso_bancario') THEN
    IF p_origen_tipo <> 'movimientos_bancarios' THEN
      RAISE EXCEPTION 'Los eventos bancarios requieren origen_tipo movimientos_bancarios'
        USING ERRCODE='22023';
    END IF;

    SELECT * INTO v_mov
    FROM public.movimientos_bancarios
    WHERE id=p_origen_id AND empresa_id=p_empresa_id;

    IF NOT FOUND OR v_mov.estado <> 'activo' THEN
      RAISE EXCEPTION 'Movimiento inexistente, inactivo o de otra empresa'
        USING ERRCODE='42501';
    END IF;

    IF (p_evento_tipo='ingreso_bancario' AND v_mov.tipo <> 'ingreso')
       OR (p_evento_tipo='egreso_bancario' AND v_mov.tipo <> 'egreso') THEN
      RAISE EXCEPTION 'El tipo del movimiento no coincide con el evento contable solicitado'
        USING ERRCODE='22023';
    END IF;

    IF v_mov.origen_tipo='transferencia'
       OR v_mov.movimiento_contraparte_id IS NOT NULL
       OR v_mov.tipo_flujo='TRANSFERENCIA_INTERNA' THEN
      RAISE EXCEPTION 'Las transferencias internas se contabilizan como un solo evento de transferencia'
        USING ERRCODE='22023';
    END IF;

    IF v_mov.origen_tipo IN ('pago_cliente','pago_recibido','factura')
       OR v_mov.factura_id IS NOT NULL
       OR EXISTS (
         SELECT 1 FROM public.pagos_recibidos p
         WHERE p.empresa_id=p_empresa_id
           AND p.movimiento_bancario_id=v_mov.id
       ) THEN
      RAISE EXCEPTION 'Movimiento vinculado a un pago: contabilizar desde pagos_recibidos para evitar duplicidad'
        USING ERRCODE='23514';
    END IF;

    IF COALESCE(v_mov.monto,0) <= 0 THEN
      RAISE EXCEPTION 'El movimiento bancario debe tener un monto mayor que cero'
        USING ERRCODE='22023';
    END IF;

    v_fecha := v_mov.fecha;
    v_descripcion := COALESCE(NULLIF(v_mov.descripcion,''),'Movimiento bancario');
    v_referencia := v_mov.referencia;
    v_categoria := lower(NULLIF(btrim(v_mov.categoria),''));

  ELSIF p_evento_tipo='transferencia_interna' THEN
    IF p_origen_tipo <> 'transferencia' THEN
      RAISE EXCEPTION 'transferencia_interna requiere origen_tipo transferencia'
        USING ERRCODE='22023';
    END IF;

    SELECT count(*) INTO v_pair_count
    FROM public.movimientos_bancarios
    WHERE empresa_id=p_empresa_id
      AND origen_tipo='transferencia'
      AND origen_id=p_origen_id;

    IF v_pair_count <> 2 THEN
      RAISE EXCEPTION 'La transferencia debe tener exactamente dos movimientos vinculados'
        USING ERRCODE='23514';
    END IF;

    SELECT * INTO v_mov
    FROM public.movimientos_bancarios
    WHERE empresa_id=p_empresa_id
      AND origen_tipo='transferencia'
      AND origen_id=p_origen_id
      AND tipo='egreso'
      AND estado='activo';

    SELECT * INTO v_mov_contraparte
    FROM public.movimientos_bancarios
    WHERE empresa_id=p_empresa_id
      AND origen_tipo='transferencia'
      AND origen_id=p_origen_id
      AND tipo='ingreso'
      AND estado='activo';

    IF v_mov.id IS NULL OR v_mov_contraparte.id IS NULL
       OR v_mov.movimiento_contraparte_id IS DISTINCT FROM v_mov_contraparte.id
       OR v_mov_contraparte.movimiento_contraparte_id IS DISTINCT FROM v_mov.id
       OR v_mov.cuenta_contraparte_id IS DISTINCT FROM v_mov_contraparte.cuenta_id
       OR v_mov_contraparte.cuenta_contraparte_id IS DISTINCT FROM v_mov.cuenta_id
       OR v_mov.monto IS DISTINCT FROM v_mov_contraparte.monto
       OR v_mov.fecha IS DISTINCT FROM v_mov_contraparte.fecha
       OR v_mov.tipo_flujo IS DISTINCT FROM 'TRANSFERENCIA_INTERNA'
       OR v_mov_contraparte.tipo_flujo IS DISTINCT FROM 'TRANSFERENCIA_INTERNA' THEN
      RAISE EXCEPTION 'El par de transferencia no cumple las validaciones de reciprocidad'
        USING ERRCODE='23514';
    END IF;

    IF COALESCE(v_mov.monto,0) <= 0 THEN
      RAISE EXCEPTION 'La transferencia debe tener un monto mayor que cero'
        USING ERRCODE='22023';
    END IF;

    v_fecha := v_mov.fecha;
    v_descripcion := 'Transferencia interna ' || COALESCE(NULLIF(v_mov.descripcion,''),'');
    v_referencia := v_mov.referencia;
    v_categoria := 'transferencia_interna';
  END IF;

  -- 2. Preferir reglas específicas de categoría; si no existen, usar reglas generales.
  SELECT EXISTS (
    SELECT 1 FROM public.reglas_contables r
    WHERE r.empresa_id=p_empresa_id
      AND r.evento_tipo=p_evento_tipo
      AND r.activa
      AND r.categoria IS NOT NULL
      AND lower(r.categoria)=lower(COALESCE(v_categoria,''))
  ) INTO v_has_specific;

  -- 3. Resolver importes y cuentas. Las cuentas bancarias requieren mapeo previo.
  FOR v_rule IN
    SELECT r.*
    FROM public.reglas_contables r
    WHERE r.empresa_id=p_empresa_id
      AND r.evento_tipo=p_evento_tipo
      AND r.activa
      AND (
        (v_has_specific AND r.categoria IS NOT NULL
          AND lower(r.categoria)=lower(COALESCE(v_categoria,'')))
        OR
        (NOT v_has_specific AND r.categoria IS NULL)
      )
    ORDER BY r.orden
  LOOP
    v_base := NULL;

    CASE v_rule.importe_fuente
      WHEN 'factura_subtotal' THEN
        IF p_evento_tipo <> 'factura_certificada' THEN
          RAISE EXCEPTION 'Fuente factura_subtotal no válida para este evento';
        END IF;
        v_base := v_factura.subtotal;
      WHEN 'factura_total' THEN
        IF p_evento_tipo <> 'factura_certificada' THEN
          RAISE EXCEPTION 'Fuente factura_total no válida para este evento';
        END IF;
        v_base := v_factura.total;
      WHEN 'factura_impuestos' THEN
        IF p_evento_tipo <> 'factura_certificada' THEN
          RAISE EXCEPTION 'Fuente factura_impuestos no válida para este evento';
        END IF;
        v_base := v_factura.impuestos;
      WHEN 'porcentaje_factura_total' THEN
        IF p_evento_tipo <> 'factura_certificada' THEN
          RAISE EXCEPTION 'Fuente porcentaje_factura_total no válida para este evento';
        END IF;
        v_base := v_factura.total;
      WHEN 'pago_monto','porcentaje_pago_monto' THEN
        IF p_evento_tipo <> 'pago_recibido' THEN
          RAISE EXCEPTION 'Fuente pago_monto no válida para este evento';
        END IF;
        v_base := v_pago.monto;
      WHEN 'movimiento_monto','porcentaje_movimiento_monto' THEN
        IF p_evento_tipo NOT IN ('ingreso_bancario','egreso_bancario','transferencia_interna') THEN
          RAISE EXCEPTION 'Fuente movimiento_monto no válida para este evento';
        END IF;
        v_base := v_mov.monto;
      ELSE
        RAISE EXCEPTION 'Fuente de importe no reconocida';
    END CASE;

    IF v_base IS NULL OR v_base < 0 THEN
      RAISE EXCEPTION 'La fuente de importe de una regla no tiene un valor válido';
    END IF;

    v_importe := round(v_base * v_rule.factor,2);
    IF v_importe = 0 THEN
      CONTINUE;
    END IF;
    IF v_importe < 0 OR v_importe > 9999999999.99 THEN
      RAISE EXCEPTION 'Importe de línea fuera de rango';
    END IF;

    v_cuenta_id := NULL;
    v_bank_id := NULL;

    IF v_rule.cuenta_origen='fija' THEN
      v_cuenta_id := v_rule.cuenta_id;

    ELSIF v_rule.cuenta_origen='banco_movimiento' THEN
      IF p_evento_tipo NOT IN ('ingreso_bancario','egreso_bancario','transferencia_interna') THEN
        RAISE EXCEPTION 'Cuenta bancaria de movimiento no válida para este evento';
      END IF;
      v_bank_id := v_mov.cuenta_id;

    ELSIF v_rule.cuenta_origen='banco_pago' THEN
      IF p_evento_tipo <> 'pago_recibido' THEN
        RAISE EXCEPTION 'Cuenta bancaria de pago no válida para este evento';
      END IF;
      v_bank_id := COALESCE(v_pago.cuenta_bancaria_id,v_mov.cuenta_id);

    ELSIF v_rule.cuenta_origen='banco_contraparte' THEN
      IF p_evento_tipo='transferencia_interna' THEN
        v_bank_id := v_mov_contraparte.cuenta_id;
      ELSIF p_evento_tipo IN ('ingreso_bancario','egreso_bancario') THEN
        v_bank_id := v_mov.cuenta_contraparte_id;
      ELSE
        RAISE EXCEPTION 'Cuenta bancaria contraparte no válida para este evento';
      END IF;
    ELSE
      RAISE EXCEPTION 'Resolución de cuenta contable no reconocida';
    END IF;

    IF v_bank_id IS NOT NULL THEN
      SELECT cb.cuenta_contable_id
        INTO v_cuenta_id
      FROM public.cuentas_bancarias cb
      JOIN public.cuentas_contables cc
        ON cc.id=cb.cuenta_contable_id
       AND cc.empresa_id=p_empresa_id
       AND cc.activa
      WHERE cb.id=v_bank_id
        AND cb.empresa_id=p_empresa_id
        AND cb.activa;

      IF NOT FOUND OR v_cuenta_id IS NULL THEN
        RAISE EXCEPTION 'La cuenta bancaria no tiene un vínculo contable activo para esta empresa'
          USING ERRCODE='23514';
      END IF;
    END IF;

    IF v_cuenta_id IS NULL OR NOT EXISTS (
      SELECT 1 FROM public.cuentas_contables c
      WHERE c.id=v_cuenta_id
        AND c.empresa_id=p_empresa_id
        AND c.activa
    ) THEN
      RAISE EXCEPTION 'La regla resuelve una cuenta contable inexistente, inactiva o de otra empresa'
        USING ERRCODE='23514';
    END IF;

    v_lineas := v_lineas || jsonb_build_array(jsonb_build_object(
      'cuenta_id',v_cuenta_id,
      'descripcion',COALESCE(NULLIF(btrim(v_rule.descripcion),''),v_descripcion),
      'debe',CASE WHEN v_rule.lado='debe' THEN v_importe ELSE 0 END,
      'haber',CASE WHEN v_rule.lado='haber' THEN v_importe ELSE 0 END
    ));

    v_line_count := v_line_count + 1;
    IF v_rule.lado='debe' THEN
      v_debe := v_debe + v_importe;
    ELSE
      v_haber := v_haber + v_importe;
    END IF;
  END LOOP;

  IF v_line_count < 2 THEN
    RAISE EXCEPTION 'No hay suficientes reglas activas para formar un asiento';
  END IF;
  IF v_debe <> v_haber THEN
    RAISE EXCEPTION 'Las reglas contables no cuadran: debe % / haber %',v_debe,v_haber
      USING ERRCODE='23514';
  END IF;

  -- 4. Guardar cabecera y líneas dentro de esta misma transacción.
  INSERT INTO public.asientos_contables(
    empresa_id,fecha,descripcion,referencia,
    origen_tipo,origen_id,evento_tipo,estado
  ) VALUES (
    p_empresa_id,v_fecha,v_descripcion,NULLIF(v_referencia,''),
    p_origen_tipo,v_event_id,p_evento_tipo,'activo'
  )
  RETURNING id INTO v_asiento_id;

  INSERT INTO public.asiento_lineas(
    asiento_id,cuenta_id,descripcion,debe,haber,empresa_id
  )
  SELECT
    v_asiento_id,l.cuenta_id,l.descripcion,l.debe,l.haber,p_empresa_id
  FROM jsonb_to_recordset(v_lineas)
    AS l(cuenta_id uuid,descripcion text,debe numeric,haber numeric);

  RETURN v_asiento_id;

EXCEPTION
  WHEN unique_violation THEN
    SELECT id INTO v_existing_id
    FROM public.asientos_contables
    WHERE empresa_id=p_empresa_id
      AND origen_tipo=p_origen_tipo
      AND origen_id=v_event_id
      AND evento_tipo=p_evento_tipo;

    IF FOUND THEN
      RETURN v_existing_id;
    END IF;
    RAISE;
END;
$function$;

ALTER FUNCTION public.api_contabilizar_evento(uuid,text,uuid,text)
  OWNER TO financial_executor;

REVOKE CREATE ON SCHEMA public FROM financial_executor;

SET ROLE financial_executor;
REVOKE ALL ON FUNCTION public.api_contabilizar_evento(uuid,text,uuid,text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.api_contabilizar_evento(uuid,text,uuid,text)
  TO authenticated;
RESET ROLE;

NOTIFY pgrst, 'reload schema';

COMMIT;
