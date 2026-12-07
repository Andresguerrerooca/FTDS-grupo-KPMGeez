-- Objetivo:
--   Transformar datos de staging a core: limpieza, tipado, deduplicación
--   justificada y resolución de reglas de negocio. La lógica de negocio vive
--   aquí, no en Python.
-- Dependencias:
--   02 (staging con datos), 03 (tablas core). 04 según el orden elegido.
-- Entradas:
--   staging.* ya cargado con pgAdmin o scripts/load_raw_data.py.
-- Salidas:
--   core.* poblado. Este script debe poder reejecutarse de forma controlada
--   (documentad si hacéis TRUNCATE previo o DELETE).
-- Autoría / equipo:
--   TODO: indicar nombres, apellidos y repositorio del equipo.

-- TODO: para cada entidad:
--   1) decidir qué filas se descartan, se corrigen o se conservan con marca de calidad;
--   2) convertir tipos (fechas ISO, numéricos, booleanos);
--   3) normalizar categorías (mayúsculas/minúsculas, espacios);
--   4) insertar en core.
-- Documentad en el informe cada regla. No silenciéis anomalías sin dejar rastro.

-- Patrón neutro:
-- TRUNCATE TABLE core._plantilla_ejemplo;
-- INSERT INTO core._plantilla_ejemplo (example_id, example_name, created_on)
-- SELECT DISTINCT
--     NULLIF(TRIM(row_num), ''),
--     NULLIF(TRIM(source_file), ''),
--     NULL
-- FROM staging._plantilla_ejemplo
-- WHERE NULLIF(TRIM(row_num), '') IS NOT NULL;

-- TODO: el orden de inserción debe respetar las dependencias (por ejemplo,
-- geografía y categorías antes que clientes y productos; pedidos antes que
-- líneas, pagos y envíos).


-- Comprobar que en core no hay datos 


-- =====================================================
-- AUDITORIA DE CHECKS DEL EJERCICIO 4
-- Todos los resultados en una unica tabla
-- =====================================================

/*CREATE SCHEMA IF NOT EXISTS quality;*/
CREATE OR REPLACE VIEW quality.auditoria_staging_vw AS

WITH auditoria AS (

    SELECT 'geography' AS tabla, 'geo_id: identificador sin prefijo GEO-' AS regla,
           COUNT(*) AS total_datos,
           COUNT(*) FILTER (WHERE geo_id NOT LIKE 'GEO-%') AS errores_detectados
    FROM staging.geography

    UNION ALL

    SELECT 'suppliers', 'supplier_id: identificador sin prefijo SUP-', COUNT(*),
           COUNT(*) FILTER (WHERE supplier_id NOT LIKE 'SUP-%')
    FROM staging.suppliers

    UNION ALL

    SELECT 'suppliers', 'lead_time_days: plazo de entrega negativo', COUNT(*),
           COUNT(*) FILTER (WHERE CASE
               WHEN TRIM(lead_time_days) ~ '^[+-]?[0-9]+([.,][0-9]+)?$'
               THEN REPLACE(TRIM(lead_time_days), ',', '.')::NUMERIC < 0
               ELSE FALSE
           END)
    FROM staging.suppliers

    UNION ALL

    SELECT 'suppliers', 'reliability_score: valor fuera del intervalo 0-1', COUNT(*),
           COUNT(*) FILTER (WHERE CASE
               WHEN TRIM(reliability_score) ~ '^[+-]?[0-9]+([.,][0-9]+)?$'
               THEN REPLACE(TRIM(reliability_score), ',', '.')::NUMERIC NOT BETWEEN 0 AND 1
               ELSE FALSE
           END)
    FROM staging.suppliers

    UNION ALL

    SELECT 'categories', 'category_id: identificador sin prefijo CAT-', COUNT(*),
           COUNT(*) FILTER (WHERE category_id NOT LIKE 'CAT-%')
    FROM staging.categories

    UNION ALL

    SELECT 'categories', 'target_margin_pct: margen fuera del intervalo 0-1', COUNT(*),
           COUNT(*) FILTER (WHERE CASE
               WHEN TRIM(target_margin_pct) ~ '^[+-]?[0-9]+([.,][0-9]+)?$'
               THEN REPLACE(TRIM(target_margin_pct), ',', '.')::NUMERIC NOT BETWEEN 0 AND 1
               ELSE FALSE
           END)
    FROM staging.categories

    UNION ALL

    SELECT 'products', 'product_id: identificador sin prefijo PRD-', COUNT(*),
           COUNT(*) FILTER (WHERE product_id NOT LIKE 'PRD-%')
    FROM staging.products

    UNION ALL

    SELECT 'products', 'unit_cost: coste negativo', COUNT(*),
           COUNT(*) FILTER (WHERE CASE
               WHEN TRIM(unit_cost) ~ '^[+-]?[0-9]+([.,][0-9]+)?$'
               THEN REPLACE(TRIM(unit_cost), ',', '.')::NUMERIC < 0
               ELSE FALSE
           END)
    FROM staging.products

    UNION ALL

    SELECT 'products', 'list_price: precio negativo', COUNT(*),
           COUNT(*) FILTER (WHERE CASE
               WHEN TRIM(list_price) ~ '^[+-]?[0-9]+([.,][0-9]+)?$'
               THEN REPLACE(TRIM(list_price), ',', '.')::NUMERIC < 0
               ELSE FALSE
           END)
    FROM staging.products

    UNION ALL

    SELECT 'customers', 'customer_id: identificador sin prefijo CUST-', COUNT(*),
           COUNT(*) FILTER (WHERE customer_id NOT LIKE 'CUST-%')
    FROM staging.customers

    UNION ALL

    SELECT 'customers', 'customer_segment: valor distinto de premium, standard u occasional', COUNT(*),
           COUNT(*) FILTER (WHERE customer_segment NOT IN ('premium', 'standard', 'occasional'))
    FROM staging.customers

    UNION ALL

    SELECT
    'customers',
    'preferred_channel: valor distinto de web, mobile_app o marketplace',
    COUNT(*),
    COUNT(*) FILTER (
        WHERE preferred_channel IS NULL
           OR preferred_channel NOT IN ('web', 'mobile_app', 'marketplace')
    )
FROM staging.customers

    UNION ALL

    SELECT 'customers', 'phone: formato incorrecto, se requiere +prefijo espacio y hasta 9 dígitos', COUNT(*),
           COUNT(*) FILTER (WHERE phone IS NOT NULL
               AND phone !~ '^\+[0-9]{1,3} [0-9 ]{1,17}$')
    FROM staging.customers

    UNION ALL

    SELECT 'customers', 'email: formato incorrecto, debe contener @ y un punto posterior', COUNT(*),
           COUNT(*) FILTER (WHERE email IS NOT NULL
               AND email NOT LIKE '%@%.%')
    FROM staging.customers

    UNION ALL

    SELECT 'orders', 'order_id: identificador sin prefijo ORD-', COUNT(*),
           COUNT(*) FILTER (WHERE order_id NOT LIKE 'ORD-%')
    FROM staging.orders

    UNION ALL

    SELECT 'orders', 'order_status: estado no permitido', COUNT(*),
           COUNT(*) FILTER (WHERE order_status NOT IN (
               'pending', 'paid', 'shipped', 'delivered', 'cancelled', 'returned'
           ))
    FROM staging.orders

    UNION ALL

    SELECT 'orders', 'channel: canal distinto de web, mobile_app o marketplace', COUNT(*),
           COUNT(*) FILTER (WHERE channel NOT IN ('web', 'mobile_app', 'marketplace'))
    FROM staging.orders

    UNION ALL

    SELECT 'orders', 'discount_pct: descuento fuera del intervalo 0-1', COUNT(*),
           COUNT(*) FILTER (WHERE CASE
               WHEN TRIM(discount_pct) ~ '^[+-]?[0-9]+([.,][0-9]+)?$'
               THEN REPLACE(TRIM(discount_pct), ',', '.')::NUMERIC NOT BETWEEN 0 AND 1
               ELSE FALSE
           END)
    FROM staging.orders

    UNION ALL

    SELECT 'orders', 'shipping_fee: coste de envío negativo', COUNT(*),
           COUNT(*) FILTER (WHERE CASE
               WHEN TRIM(shipping_fee) ~ '^[+-]?[0-9]+([.,][0-9]+)?$'
               THEN REPLACE(TRIM(shipping_fee), ',', '.')::NUMERIC < 0
               ELSE FALSE
           END)
    FROM staging.orders

    UNION ALL

    SELECT 'orders', 'order_total: importe total negativo', COUNT(*),
           COUNT(*) FILTER (WHERE CASE
               WHEN TRIM(order_total) ~ '^[+-]?[0-9]+([.,][0-9]+)?$'
               THEN REPLACE(TRIM(order_total), ',', '.')::NUMERIC < 0
               ELSE FALSE
           END)
    FROM staging.orders

    UNION ALL

    SELECT 'order_items', 'order_item_id: identificador sin prefijo ITM-', COUNT(*),
           COUNT(*) FILTER (WHERE order_item_id NOT LIKE 'ITM-%')
    FROM staging.order_items

    UNION ALL

    SELECT 'order_items', 'quantity: cantidad menor o igual que cero', COUNT(*),
           COUNT(*) FILTER (WHERE CASE
               WHEN TRIM(quantity) ~ '^[+-]?[0-9]+([.,][0-9]+)?$'
               THEN REPLACE(TRIM(quantity), ',', '.')::NUMERIC <= 0
               ELSE FALSE
           END)
    FROM staging.order_items

    UNION ALL

    SELECT 'order_items', 'unit_price: precio unitario negativo', COUNT(*),
           COUNT(*) FILTER (WHERE CASE
               WHEN TRIM(unit_price) ~ '^[+-]?[0-9]+([.,][0-9]+)?$'
               THEN REPLACE(TRIM(unit_price), ',', '.')::NUMERIC < 0
               ELSE FALSE
           END)
    FROM staging.order_items

    UNION ALL

    SELECT 'order_items', 'line_discount_pct: descuento fuera del intervalo 0-1', COUNT(*),
           COUNT(*) FILTER (WHERE CASE
               WHEN TRIM(line_discount_pct) ~ '^[+-]?[0-9]+([.,][0-9]+)?$'
               THEN REPLACE(TRIM(line_discount_pct), ',', '.')::NUMERIC NOT BETWEEN 0 AND 1
               ELSE FALSE
           END)
    FROM staging.order_items

    UNION ALL

    SELECT 'order_items', 'line_total: importe de línea negativo', COUNT(*),
           COUNT(*) FILTER (WHERE CASE
               WHEN TRIM(line_total) ~ '^[+-]?[0-9]+([.,][0-9]+)?$'
               THEN REPLACE(TRIM(line_total), ',', '.')::NUMERIC < 0
               ELSE FALSE
           END)
    FROM staging.order_items

    UNION ALL

    SELECT 'payments', 'payment_id: identificador sin prefijo PAY-', COUNT(*),
           COUNT(*) FILTER (WHERE payment_id NOT LIKE 'PAY-%')
    FROM staging.payments

    UNION ALL

    SELECT 'payments', 'payment_method: método de pago no permitido', COUNT(*),
           COUNT(*) FILTER (WHERE payment_method NOT IN ('card', 'paypal', 'transfer', 'bizum'))
    FROM staging.payments

    UNION ALL

    SELECT 'payments', 'payment_status: estado de pago no permitido', COUNT(*),
           COUNT(*) FILTER (WHERE payment_status NOT IN ('pending', 'completed', 'failed', 'refunded'))
    FROM staging.payments

    UNION ALL

    SELECT 'payments', 'amount: importe de pago negativo', COUNT(*),
           COUNT(*) FILTER (WHERE CASE
               WHEN TRIM(amount) ~ '^[+-]?[0-9]+([.,][0-9]+)?$'
               THEN REPLACE(TRIM(amount), ',', '.')::NUMERIC < 0
               ELSE FALSE
           END)
    FROM staging.payments

    UNION ALL

    SELECT 'shipments', 'shipment_id: identificador sin prefijo SHP-', COUNT(*),
           COUNT(*) FILTER (WHERE shipment_id NOT LIKE 'SHP-%')
    FROM staging.shipments

    UNION ALL

    SELECT 'shipments', 'carrier: transportista no permitido', COUNT(*),
           COUNT(*) FILTER (WHERE carrier NOT IN ('rapidex', 'correosnube', 'lentolog'))
    FROM staging.shipments

    UNION ALL

    SELECT 'shipments', 'shipment_status: estado de envío no permitido', COUNT(*),
           COUNT(*) FILTER (WHERE shipment_status NOT IN (
               'pending', 'in_transit', 'delivered', 'delayed', 'returned_to_sender'
           ))
    FROM staging.shipments

    UNION ALL

    SELECT 'shipments', 'delivered_date: fecha de entrega anterior a la expedición', COUNT(*),
           COUNT(*) FILTER (WHERE delivered_date::DATE < shipped_date::DATE)
    FROM staging.shipments

    UNION ALL

    SELECT 'returns', 'return_id: identificador sin prefijo RET-', COUNT(*),
           COUNT(*) FILTER (WHERE return_id NOT LIKE 'RET-%')
    FROM staging.returns

    UNION ALL

    SELECT 'returns', 'return_reason: motivo de devolución no permitido', COUNT(*),
           COUNT(*) FILTER (WHERE return_reason NOT IN ('size', 'damaged', 'delayed', 'not_as_described', 'other'))
    FROM staging.returns

    UNION ALL

    SELECT 'returns', 'return_status: estado de devolución no permitido', COUNT(*),
           COUNT(*) FILTER (WHERE return_status NOT IN ('requested', 'approved', 'rejected', 'refunded'))
    FROM staging.returns

    UNION ALL

    SELECT 'returns', 'refund_amount: importe reembolsado negativo', COUNT(*),
           COUNT(*) FILTER (WHERE CASE
               WHEN TRIM(refund_amount) ~ '^[+-]?[0-9]+([.,][0-9]+)?$'
               THEN REPLACE(TRIM(refund_amount), ',', '.')::NUMERIC < 0
               ELSE FALSE
           END)
    FROM staging.returns
)

SELECT
    tabla,
    regla,
    total_datos,
    errores_detectados,
    CASE
        WHEN errores_detectados = 0 THEN 'Correcto'
        ELSE 'Revisar'
    END AS estado
FROM auditoria;

-- Para ver la comprobacion

SELECT *
FROM quality.auditoria_staging_vw
ORDER BY tabla, regla;

-- Ahora si solo quiero ver los errores

SELECT *
FROM quality.auditoria_staging_vw
where errores_detectados > 0
ORDER BY tabla, regla;

--================ customer_segment ================

SELECT
    customer_segment,
    COUNT(*) AS cantidad
FROM staging.customers
WHERE customer_segment NOT IN (
    'premium',
    'standard',
    'occasional'
)
GROUP BY customer_segment
ORDER BY cantidad DESC;

-- Detectamos que el error está en que se escriben las categorias de diferentes formas ( espacios, mayusculas)

SELECT
    customer_segment AS valor_original,
    TRIM(LOWER(customer_segment)) AS valor_normalizado,
    COUNT(*) AS cantidad
FROM staging.customers
WHERE customer_segment NOT IN (
    'premium',
    'standard',
    'occasional'
)
GROUP BY customer_segment
ORDER BY customer_segment;

-- preferred_channel

SELECT
    COALESCE(QUOTE_NULLABLE(preferred_channel), 'NULL') AS valor_original,
    COUNT(*) AS cantidad
FROM staging.customers
WHERE preferred_channel IS NULL
   OR TRIM(preferred_channel) = ''
   OR preferred_channel <> LOWER(TRIM(preferred_channel))
   OR LOWER(TRIM(preferred_channel)) NOT IN ('web', 'mobile_app', 'marketplace')
GROUP BY preferred_channel
ORDER BY cantidad DESC;

-- ============ order_items ================

select * from staging.order_items;

SELECT
    order_item_id,
    order_id,
    product_id,
    quantity,
    unit_price,
    line_discount_pct,
    line_total
FROM staging.order_items
WHERE TRIM(line_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND TRIM(line_total)::NUMERIC < 0;

-- compruebo duplicados para ver si tiene relacion

SELECT
    'order_item_id' AS columna,
    COUNT(*) AS registros_duplicados
FROM (
    SELECT order_item_id
    FROM staging.order_items
    GROUP BY order_item_id
    HAVING COUNT(*) > 1
) t

UNION ALL

SELECT
    'order_id',
    COUNT(*)
FROM (
    SELECT order_id
    FROM staging.order_items
    GROUP BY order_id
    HAVING COUNT(*) > 1
) t

UNION ALL

SELECT
    'product_id',
    COUNT(*)
FROM (
    SELECT product_id
    FROM staging.order_items
    GROUP BY product_id
    HAVING COUNT(*) > 1
) t;

-- No parece tener relacion con eso 

-- Vemos si se repiten productos dentro del mismo pedido 

SELECT
    order_id,
    product_id,
    COUNT(*) AS repeticiones
FROM staging.order_items
GROUP BY order_id, product_id
HAVING COUNT(*) > 1
ORDER BY repeticiones DESC;

-- Cruzo con los errores para ver si tiene relevancia 

WITH productos_repetidos AS (
    SELECT
        order_id,
        product_id
    FROM staging.order_items
    GROUP BY order_id, product_id
    HAVING COUNT(*) > 1
),

importes_negativos AS (
    SELECT
        order_item_id,
        order_id,
        product_id,
        quantity,
        unit_price,
        line_discount_pct,
        line_total
    FROM staging.order_items
    WHERE TRIM(line_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
      AND TRIM(line_total)::NUMERIC < 0
)

SELECT
    n.order_item_id,
    n.order_id,
    n.product_id,
    n.quantity,
    n.unit_price,
    n.line_discount_pct,
    n.line_total
FROM importes_negativos n
INNER JOIN productos_repetidos r
    ON n.order_id = r.order_id
   AND n.product_id = r.product_id
ORDER BY n.order_id;
-- No parece tener relevancia 

-- Ahora busco si esos valores erroneos se concentran en algun producto en particular

SELECT
    product_id,
    COUNT(*) AS lineas_negativas,
    MIN(line_total::NUMERIC) AS importe_minimo,
    MAX(line_total::NUMERIC) AS importe_maximo
FROM staging.order_items
WHERE TRIM(line_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND TRIM(line_total)::NUMERIC < 0
GROUP BY product_id
ORDER BY lineas_negativas DESC;

SELECT
    order_id,
    COUNT(*) AS lineas_negativas,
    SUM(line_total::NUMERIC) AS importe_negativo_total
FROM staging.order_items
WHERE TRIM(line_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND TRIM(line_total)::NUMERIC < 0
GROUP BY order_id
ORDER BY lineas_negativas DESC;

-- Vemos que se repite mucho el valor negativo -25

SELECT
    quantity,
    unit_price,
    line_discount_pct,
    line_total,
    COUNT(*) AS repeticiones
FROM staging.order_items
WHERE TRIM(line_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND line_total::NUMERIC = -25
GROUP BY
    quantity,
    unit_price,
    line_discount_pct,
    line_total
ORDER BY repeticiones DESC
LIMIT 20;

SELECT
    line_total,
    COUNT(*) AS cantidad_registros,
    COUNT(DISTINCT quantity) AS cantidades_distintas,
    COUNT(DISTINCT unit_price) AS precios_distintos,
    COUNT(DISTINCT line_discount_pct) AS descuentos_distintos
FROM staging.order_items
WHERE TRIM(line_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND line_total::NUMERIC < 0
GROUP BY line_total
ORDER BY cantidad_registros DESC;

-- No esta terminado 

--================ quantity ================

SELECT
    CASE
        WHEN quantity IS NULL THEN 'NULL'
        WHEN TRIM(quantity) = '' THEN 'Vacío'
        WHEN TRIM(quantity) ~ '^[+-]?[0-9]+(\.[0-9]+)?$'
             AND TRIM(quantity)::NUMERIC < 0 THEN 'Negativa'
        WHEN TRIM(quantity) ~ '^[+-]?[0-9]+(\.[0-9]+)?$'
             AND TRIM(quantity)::NUMERIC = 0 THEN 'Cero'
    END AS incidencia,
    COUNT(*) AS cantidad
FROM staging.order_items
WHERE quantity IS NULL
   OR TRIM(quantity) = ''
   OR (
       TRIM(quantity) ~ '^[+-]?[0-9]+(\.[0-9]+)?$'
       AND TRIM(quantity)::NUMERIC <= 0
   )
GROUP BY incidencia
ORDER BY cantidad DESC;

-- Investigamos los negativos

SELECT
    quantity,
    COUNT(*) AS cantidad_registros
FROM staging.order_items
WHERE TRIM(quantity) ~ '^-[0-9]+(\.[0-9]+)?$'
GROUP BY quantity
ORDER BY quantity::NUMERIC;

-- Comprobamos que hay un patron de negativos, son siempre -1 o -3. Vemos si puede ser por devolucion 

SELECT
    COUNT(*) AS cantidades_negativas,
    COUNT(r.order_item_id) AS relacionadas_con_devoluciones,
    COUNT(*) - COUNT(r.order_item_id) AS sin_devolucion
FROM staging.order_items oi
LEFT JOIN staging.returns r
    ON oi.order_item_id = r.order_item_id
WHERE TRIM(oi.quantity) IN ('-1', '-3');

-- Vemos solo devoluciones 

SELECT
    oi.order_item_id,
    oi.order_id AS pedido_order_items,
    r.order_id AS pedido_returns,
    oi.product_id,
    oi.quantity,
    oi.line_total,
    r.return_reason,
    r.return_status,
    r.refund_amount
FROM staging.order_items oi
INNER JOIN staging.returns r
    ON oi.order_item_id = r.order_item_id
WHERE TRIM(oi.quantity) IN ('-1', '-3')
ORDER BY oi.order_item_id
LIMIT 30;

SELECT
    r.return_status,
    COUNT(DISTINCT oi.order_item_id) AS lineas,
    COUNT(*) FILTER (
        WHERE oi.order_id <> r.order_id
    ) AS pedidos_no_coincidentes,
    SUM(r.refund_amount::NUMERIC) AS importe_reembolsado
FROM staging.order_items oi
INNER JOIN staging.returns r
    ON oi.order_item_id = r.order_item_id
WHERE TRIM(oi.quantity) IN ('-1', '-3')
GROUP BY r.return_status
ORDER BY lineas DESC;

-- Sin devoluciones

SELECT
    quantity,
    COUNT(*) AS registros,
    COUNT(DISTINCT product_id) AS productos_distintos,
    COUNT(DISTINCT order_id) AS pedidos_distintos,
    MIN(unit_price::NUMERIC) AS precio_minimo,
    MAX(unit_price::NUMERIC) AS precio_maximo
FROM staging.order_items oi
WHERE TRIM(quantity) IN ('-1', '-3')
  AND NOT EXISTS (
      SELECT 1
      FROM staging.returns r
      WHERE r.order_item_id = oi.order_item_id
  )
GROUP BY quantity
ORDER BY quantity;

-- Vemos que pueden existir pedidos duplicados


	SELECT
    COUNT(*) AS total_registros,
    COUNT(DISTINCT order_id) AS pedidos_distintos,
    COUNT(*) - COUNT(DISTINCT order_id) AS registros_sobrantes
FROM staging.orders;

WITH pedidos AS (
    SELECT
        order_id,
        COUNT(*) AS total_lineas
    FROM staging.order_items
    GROUP BY order_id
)
SELECT
    oi.order_id,
    p.total_lineas,
    oi.order_item_id,
    oi.quantity
FROM staging.order_items oi
INNER JOIN pedidos p
    ON oi.order_id = p.order_id
WHERE TRIM(oi.quantity) IN ('-1', '-3')
  AND p.total_lineas > 1
ORDER BY oi.order_id, oi.order_item_id;

SELECT
    oi.order_id,
    COUNT(*) AS total_lineas,
    COUNT(*) FILTER (
        WHERE TRIM(oi.quantity) ~ '^-?[0-9]+$'
          AND TRIM(oi.quantity)::INTEGER < 0
    ) AS lineas_negativas,
    COUNT(*) FILTER (
        WHERE TRIM(oi.quantity) ~ '^[0-9]+$'
          AND TRIM(oi.quantity)::INTEGER > 0
    ) AS lineas_positivas,
    SUM(
        CASE
            WHEN TRIM(oi.quantity) ~ '^-?[0-9]+$'
            THEN TRIM(oi.quantity)::INTEGER
            ELSE 0
        END
    ) AS suma_cantidades
FROM staging.order_items oi
GROUP BY oi.order_id
HAVING COUNT(*) FILTER (
    WHERE TRIM(oi.quantity) ~ '^-?[0-9]+$'
      AND TRIM(oi.quantity)::INTEGER < 0
) > 0
ORDER BY lineas_negativas DESC;

SELECT
    order_item_id,
    order_id,
    product_id,
    quantity,
    unit_price,
    line_discount_pct,
    line_total
FROM staging.order_items
WHERE TRIM(quantity) ~ '^[0-9]+$'
  AND TRIM(quantity)::INTEGER >= 100
ORDER BY TRIM(quantity)::INTEGER DESC
LIMIT 50;

-- Falta terminar

--================order_total================

select * from staging.orders
where TRIM(order_total)::NUMERIC <= 0;

SELECT
    order_id,
    order_total
FROM staging.orders
WHERE order_total IS NULL
   OR TRIM(order_total) = ''
   OR TRIM(order_total) !~ '^[0-9]+(\.[0-9]+)?$';

-- Los negativos estan relacionados con el estado ??
SELECT
    order_status,
    COUNT(*) AS pedidos,
    MIN(order_total::NUMERIC) AS importe_minimo,
    MAX(order_total::NUMERIC) AS importe_maximo
FROM staging.orders
WHERE TRIM(order_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND TRIM(order_total)::NUMERIC < 0
GROUP BY order_status
ORDER BY pedidos DESC;
-- Hay negativos en todos los estados

SELECT
    COUNT(*) AS registros,
    COUNT(DISTINCT order_id) AS pedidos_unicos,
    COUNT(*) - COUNT(DISTINCT order_id) AS registros_adicionales
FROM staging.orders
WHERE TRIM(order_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND TRIM(order_total)::NUMERIC < 0; -- NO HAY DUPLIADOS

-- Ya que para calc. el order_total depende de las line_total, comprobamos su relacion 

 SELECT
    COUNT(DISTINCT o.order_id) AS pedidos,
    COUNT(DISTINCT oi.order_id) AS pedidos_con_lineas,
    COUNT(DISTINCT oi.order_item_id) AS total_lineas,
    COUNT(DISTINCT oi.order_id) FILTER (
        WHERE oi.line_total::NUMERIC < 0
    ) AS pedidos_con_lineas_negativas,
    COUNT(DISTINCT oi.order_id) FILTER (
        WHERE oi.line_total::NUMERIC >= 0
    ) AS pedidos_con_lineas_no_negativas
FROM staging.orders o
LEFT JOIN staging.order_items oi
    ON o.order_id = oi.order_id
WHERE TRIM(o.order_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND TRIM(o.order_total)::NUMERIC < 0
  AND TRIM(oi.line_total) ~ '^-?[0-9]+(\.[0-9]+)?$';

  SELECT
    o.order_id,
    o.order_status,
    o.order_total,
    o.discount_pct,
    o.shipping_fee,
    SUM(oi.line_total::NUMERIC) AS suma_lineas
FROM staging.orders o
JOIN staging.order_items oi
    ON o.order_id = oi.order_id
WHERE TRIM(o.order_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND TRIM(o.order_total)::NUMERIC < 0
  AND TRIM(oi.line_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
GROUP BY
    o.order_id,
    o.order_status,
    o.order_total,
    o.discount_pct,
    o.shipping_fee
ORDER BY o.order_total::NUMERIC
LIMIT 20;

-- Vemos sus pagos asociados

SELECT
    p.payment_status,
    COUNT(*) AS numero_pagos,
    COUNT(*) FILTER (
        WHERE TRIM(p.amount) ~ '^-?[0-9]+(\.[0-9]+)?$'
          AND TRIM(p.amount)::NUMERIC < 0
    ) AS pagos_negativos,
    COUNT(*) FILTER (
        WHERE TRIM(p.amount) ~ '^[0-9]+(\.[0-9]+)?$'
          AND TRIM(p.amount)::NUMERIC > 0
    ) AS pagos_positivos,
    MIN(
        CASE
            WHEN TRIM(p.amount) ~ '^-?[0-9]+(\.[0-9]+)?$'
            THEN TRIM(p.amount)::NUMERIC
        END
    ) AS importe_minimo,
    MAX(
        CASE
            WHEN TRIM(p.amount) ~ '^-?[0-9]+(\.[0-9]+)?$'
            THEN TRIM(p.amount)::NUMERIC
        END
    ) AS importe_maximo
FROM staging.orders o
JOIN staging.payments p
    ON o.order_id = p.order_id
WHERE TRIM(o.order_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND TRIM(o.order_total)::NUMERIC < 0
GROUP BY p.payment_status
ORDER BY numero_pagos DESC;

-- Se puede ver que hay varios estados de pago, por lo que puede pensarse que un total negativo podria darse al estado del pago. 

SELECT
    p.payment_status,
    COUNT(*) AS numero_pagos,
    COUNT(DISTINCT o.order_id) AS pedidos_afectados
FROM staging.orders o
JOIN staging.payments p
    ON o.order_id = p.order_id
WHERE TRIM(o.order_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND TRIM(o.order_total)::NUMERIC < 0
GROUP BY p.payment_status
ORDER BY numero_pagos DESC;

-- Investigo cada metodo de pago

SELECT
    COUNT(*) AS pagos_completados,
    COUNT(*) FILTER (
        WHERE TRIM(p.amount)::NUMERIC > 0
    ) AS importes_positivos,
    COUNT(*) FILTER (
        WHERE TRIM(p.amount)::NUMERIC < 0
    ) AS importes_negativos,
    COUNT(*) FILTER (
        WHERE TRIM(p.amount)::NUMERIC = 0
    ) AS importes_cero
FROM staging.orders o
JOIN staging.payments p
    ON o.order_id = p.order_id
WHERE TRIM(o.order_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND TRIM(o.order_total)::NUMERIC < 0
  AND p.payment_status = 'completed'
  AND TRIM(p.amount) ~ '^-?[0-9]+(\.[0-9]+)?$';

  SELECT
    o.order_id,
    o.order_status,
    o.order_total,
    p.payment_id,
    p.payment_status,
    p.amount
FROM staging.orders o
JOIN staging.payments p
    ON o.order_id = p.order_id
WHERE TRIM(o.order_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND TRIM(o.order_total)::NUMERIC < 0
  AND p.payment_status = 'completed'
  AND TRIM(p.amount) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND TRIM(p.amount)::NUMERIC < 0;

  select p.order_id, p.payment_status, p.amount, r.return_reason, r.return_status
  from staging.payments as p
  join staging.returns as r
  on p.order_id = r.order_id
  where (p.amount)::NUMERIC < 0;

-- Cuanto de los negativos tiene devolucion 
SELECT
    CASE
        WHEN r.order_id IS NOT NULL THEN 'Con devolucion'
        ELSE 'Sin devolucion'
    END AS tipo_pedido,
    COUNT(DISTINCT o.order_id) AS numero_pedidos
FROM staging.orders o
LEFT JOIN (
    SELECT DISTINCT order_id
    FROM staging.returns
) r
    ON o.order_id = r.order_id
WHERE TRIM(o.order_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND TRIM(o.order_total)::NUMERIC < 0
GROUP BY
    CASE
        WHEN r.order_id IS NOT NULL THEN 'Con devolucion'
        ELSE 'Sin devolucion'
    END;


 SELECT
    r.return_status,
    COUNT(DISTINCT o.order_id) AS pedidos,
    COUNT(*) AS devoluciones,
    ROUND(SUM(r.refund_amount::NUMERIC), 2) AS importe_reembolsado
FROM staging.orders o
JOIN staging.returns r
    ON o.order_id = r.order_id
WHERE TRIM(o.order_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND TRIM(o.order_total)::NUMERIC < 0
GROUP BY r.return_status
ORDER BY pedidos DESC;

SELECT
    o.order_id,
    o.order_total,
    SUM(r.refund_amount::NUMERIC) AS total_reembolsado,
    COUNT(r.return_id) AS numero_devoluciones
FROM staging.orders o
JOIN staging.returns r
    ON o.order_id = r.order_id
WHERE TRIM(o.order_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND TRIM(o.order_total)::NUMERIC < 0
  AND r.return_status = 'refunded'
GROUP BY o.order_id, o.order_total
ORDER BY o.order_total::NUMERIC;

-- Pedidos sin devoluciones 

SELECT
    order_total,
    COUNT(*) AS numero_pedidos
FROM staging.orders o
WHERE TRIM(order_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND TRIM(order_total)::NUMERIC < 0
  AND NOT EXISTS (
      SELECT 1
      FROM staging.returns r
      WHERE r.order_id = o.order_id
  )
GROUP BY order_total
ORDER BY numero_pedidos DESC;

-- Se detecta mucho el valor -25, vamos a investigarlo 

SELECT
    COUNT(*) AS total_pedidos,
    COUNT(*) FILTER (
        WHERE TRIM(order_total) = '-25.0'
    ) AS pedidos_menos_25,
    COUNT(*) FILTER (
        WHERE TRIM(order_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
          AND TRIM(order_total)::NUMERIC < 0
    ) AS pedidos_negativos
FROM staging.orders;

SELECT
    order_status,
    COUNT(*) AS numero_pedidos
FROM staging.orders
WHERE TRIM(order_total) = '-25.0'
GROUP BY order_status
ORDER BY numero_pedidos DESC;

SELECT
    o.order_id,
    o.order_status,
    o.order_total,
    COUNT(p.payment_id) AS numero_pagos,
    SUM(
        CASE
            WHEN TRIM(p.amount) ~ '^-?[0-9]+(\.[0-9]+)?$'
            THEN TRIM(p.amount)::NUMERIC
            ELSE 0
        END
    ) AS suma_pagos,
    STRING_AGG(DISTINCT p.payment_status, ', ') AS estados_pago
FROM staging.orders o
LEFT JOIN staging.payments p
    ON o.order_id = p.order_id
WHERE TRIM(o.order_total) = '-25.0'
GROUP BY o.order_id, o.order_status, o.order_total
ORDER BY suma_pagos DESC
LIMIT 30;

SELECT
    p.payment_status,
    COUNT(DISTINCT o.order_id) AS pedidos,
    COUNT(p.payment_id) AS numero_pagos,
    ROUND(SUM(p.amount::NUMERIC), 2) AS importe_total_pagos,
    ROUND(AVG(p.amount::NUMERIC), 2) AS importe_medio_pago
FROM staging.orders o
JOIN staging.payments p
    ON o.order_id = p.order_id
WHERE TRIM(o.order_total) = '-25.0'
  AND TRIM(p.amount) ~ '^-?[0-9]+(\.[0-9]+)?$'
GROUP BY p.payment_status
ORDER BY pedidos DESC;

SELECT
    CASE
        WHEN quantity IS NULL OR TRIM(quantity) = '' THEN 'Cantidad NULL/vacia'
        WHEN TRIM(quantity) ~ '^-?[0-9]+$'
             AND quantity::INTEGER < 0 THEN 'Cantidad negativa'
        WHEN TRIM(quantity) ~ '^-?[0-9]+$'
             AND quantity::INTEGER = 0 THEN 'Cantidad cero'
        WHEN TRIM(quantity) ~ '^[0-9]+$'
             AND quantity::INTEGER > 0 THEN 'Cantidad positiva'
        ELSE 'Formato no valido'
    END AS tipo_cantidad,

    COUNT(*) AS total_lineas,

    COUNT(*) FILTER (
        WHERE TRIM(line_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
          AND line_total::NUMERIC < 0
    ) AS lineas_con_importe_negativo,

    COUNT(*) FILTER (
        WHERE TRIM(line_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
          AND line_total::NUMERIC >= 0
    ) AS lineas_con_importe_no_negativo

FROM staging.order_items
GROUP BY 1
ORDER BY total_lineas DESC;

SELECT
    COUNT(*) AS total_lineas,

    COUNT(*) FILTER (
        WHERE TRIM(unit_price) ~ '^-?[0-9]+(\.[0-9]+)?$'
          AND unit_price::NUMERIC < 0
    ) AS precios_negativos,

    COUNT(*) FILTER (
        WHERE TRIM(unit_price) ~ '^-?[0-9]+(\.[0-9]+)?$'
          AND unit_price::NUMERIC = 0
    ) AS precios_cero,

    COUNT(*) FILTER (
        WHERE TRIM(unit_price) ~ '^-?[0-9]+(\.[0-9]+)?$'
          AND unit_price::NUMERIC > 0
    ) AS precios_positivos,

    COUNT(*) FILTER (
        WHERE TRIM(line_discount_pct) ~ '^-?[0-9]+(\.[0-9]+)?$'
          AND (
              line_discount_pct::NUMERIC < 0
              OR line_discount_pct::NUMERIC > 1
          )
    ) AS descuentos_fuera_de_rango,

    MIN(unit_price::NUMERIC) AS precio_minimo,
    MAX(unit_price::NUMERIC) AS precio_maximo

FROM staging.order_items
WHERE TRIM(quantity) ~ '^[0-9]+$'
  AND quantity::INTEGER > 0
  AND TRIM(line_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND line_total::NUMERIC < 0;

  SELECT
    order_item_id,
    quantity,
    unit_price,
    line_discount_pct,
    line_total,

    (
        quantity::NUMERIC
        * unit_price::NUMERIC
        * (1 - line_discount_pct::NUMERIC)
    ) AS importe_calculado

FROM staging.order_items

WHERE TRIM(quantity) ~ '^[0-9]+$'
  AND quantity::INTEGER > 0
  AND TRIM(unit_price) ~ '^[0-9]+(\.[0-9]+)?$'
  AND TRIM(line_discount_pct) ~ '^[0-9]+(\.[0-9]+)?$'
  AND TRIM(line_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND line_total::NUMERIC < 0

LIMIT 20;

SELECT
    COUNT(*) AS lineas_negativas,
    COUNT(DISTINCT oi.order_item_id) AS lineas_distintas,
    COUNT(DISTINCT r.order_item_id) AS lineas_con_devolucion,
    COUNT(DISTINCT oi.order_item_id)
        - COUNT(DISTINCT r.order_item_id) AS lineas_sin_devolucion
FROM staging.order_items oi
LEFT JOIN staging.returns r
    ON oi.order_item_id = r.order_item_id
WHERE TRIM(oi.quantity) ~ '^[0-9]+$'
  AND oi.quantity::INTEGER > 0
  AND TRIM(oi.line_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND oi.line_total::NUMERIC < 0;

  SELECT
    oi.order_item_id,
    oi.order_id,
    oi.line_total,
    r.return_status,
    r.refund_amount
FROM staging.order_items oi
INNER JOIN staging.returns r
    ON oi.order_item_id = r.order_item_id
WHERE TRIM(oi.quantity) ~ '^[0-9]+$'
  AND oi.quantity::INTEGER > 0
  AND TRIM(oi.line_total) ~ '^-?[0-9]+(\.[0-9]+)?$'
  AND oi.line_total::NUMERIC < 0
ORDER BY oi.order_item_id;

SELECT
    COUNT(*) AS lineas,
    COUNT(DISTINCT order_id) AS pedidos,
    COUNT(DISTINCT product_id) AS productos,
    MIN(unit_price::NUMERIC) AS precio_minimo,
    MAX(unit_price::NUMERIC) AS precio_maximo
FROM staging.order_items
WHERE TRIM(quantity) ~ '^[0-9]+$'
  AND quantity::INTEGER > 0
  AND TRIM(line_total) = '-25.0';