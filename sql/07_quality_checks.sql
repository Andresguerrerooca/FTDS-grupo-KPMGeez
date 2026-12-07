-- Archivo: sql/07_quality_checks.sql
-- Objetivo:
--   Ejecutar controles de calidad reproducibles sobre staging y core (nulos o vacíos inesperados, duplicados de claves de negocio, referencias huérfanas,
--   rangos e importes anómalos, coherencia de fechas y coherencia de estados).
--   No modifica tablas: deja consultas SELECT que evidencian anomalías para documentar umbrales y hallazgos antes de dar por buena la carga.
-- Dependencias:
--   01_create_schemas.sql, 02_create_staging_tables.sql,
--   03_create_core_tables.sql, 04_constraints_indexes.sql y 05_transform_load.sql.
-- Entradas:
--   staging.* (incluyendo staging.rejected_rows) y core.*.
-- Salidas:
--   Conjuntos de resultados de control por cada bloque de auditoría.
-- Autoría / equipo:
--   Grupo KPMGeez — Pablo Sepúlveda, Mohammed Ghaith, Meysem Bentahar,Andres Guerrero, Martín Larrea.
--   Repositorio: https://github.com/Andresguerrerooca/FTDS-grupo-KPMGeez


-- 1. CONTEO DE FILAS (STAGING VS. CORE Y RECHAZADOS)

-- Qué revisa: compara el volumen de filas entre staging y core en cada tabla y muestra cuántas filas quedaron registradas en staging.rejected_rows.
-- Umbral esperado: core debe tener <= filas que staging (la diferencia se explica por filas rechazadas, duplicadas o filtradas en la carga).

SELECT
    'categories' AS entidad,
    (SELECT COUNT(*) FROM staging.categories) AS filas_staging,
    (SELECT COUNT(*) FROM core.categories) AS filas_core,
    (SELECT COUNT(*) FROM staging.rejected_rows WHERE source_table = 'categories') AS filas_rechazadas
UNION ALL
SELECT
    'customers',
    (SELECT COUNT(*) FROM staging.customers),
    (SELECT COUNT(*) FROM core.customers),
    (SELECT COUNT(*) FROM staging.rejected_rows WHERE source_table = 'customers')
UNION ALL
SELECT
    'geography',
    (SELECT COUNT(*) FROM staging.geography),
    (SELECT COUNT(*) FROM core.geography),
    (SELECT COUNT(*) FROM staging.rejected_rows WHERE source_table = 'geography')
UNION ALL
SELECT
    'products',
    (SELECT COUNT(*) FROM staging.products),
    (SELECT COUNT(*) FROM core.products),
    (SELECT COUNT(*) FROM staging.rejected_rows WHERE source_table = 'products')
UNION ALL
SELECT
    'suppliers',
    (SELECT COUNT(*) FROM staging.suppliers),
    (SELECT COUNT(*) FROM core.suppliers),
    (SELECT COUNT(*) FROM staging.rejected_rows WHERE source_table = 'suppliers')
UNION ALL
SELECT
    'orders',
    (SELECT COUNT(*) FROM staging.orders),
    (SELECT COUNT(*) FROM core.orders),
    (SELECT COUNT(*) FROM staging.rejected_rows WHERE source_table = 'orders')
UNION ALL
SELECT
    'order_items',
    (SELECT COUNT(*) FROM staging.order_items),
    (SELECT COUNT(*) FROM core.order_items),
    (SELECT COUNT(*) FROM staging.rejected_rows WHERE source_table = 'order_items')
UNION ALL
SELECT
    'payments',
    (SELECT COUNT(*) FROM staging.payments),
    (SELECT COUNT(*) FROM core.payments),
    (SELECT COUNT(*) FROM staging.rejected_rows WHERE source_table = 'payments')
UNION ALL
SELECT
    'shipments',
    (SELECT COUNT(*) FROM staging.shipments),
    (SELECT COUNT(*) FROM core.shipments),
    (SELECT COUNT(*) FROM staging.rejected_rows WHERE source_table = 'shipments')
UNION ALL
SELECT
    'returns',
    (SELECT COUNT(*) FROM staging.returns),
    (SELECT COUNT(*) FROM core.returns),
    (SELECT COUNT(*) FROM staging.rejected_rows WHERE source_table = 'returns')
ORDER BY entidad;

-- Hallazgos en staging.rejected_rows:
--   * Mayor volumen de rechazos en staging.order_items (product_id inexistente, product_id nulo/inválido y order_id inexistente).
--   * También destacan customer_id duplicados descartados, pedidos rechazados por customer_id nulo/inexistente, pagos/envíos con order_id inexistente,
--     devoluciones sin order_item_id/order_id válido y SKU duplicados.
--   * Aparecen avisos de calidad (ej. order_status resuelto por evidencia operativa/pendiente y consolidación de cliente hacia CUST-00000000).

SELECT
    source_table,
    REGEXP_REPLACE(rejection_reason, '\([^)]*\)', '(...)', 'g') AS motivo_agrupado,
    COUNT(*) AS n_registros_rechazo,
    COUNT(DISTINCT rejection_reason) AS variantes_detalle
FROM staging.rejected_rows
GROUP BY
    source_table,
    REGEXP_REPLACE(rejection_reason, '\([^)]*\)', '(...)', 'g')
ORDER BY n_registros_rechazo DESC, source_table;


-- ============================================================================
-- 2. NULOS O VACÍOS INESPERADOS EN CAMPOS CLAVE / OBLIGATORIOS
-- ============================================================================

-- Qué revisa: detecta nulos o cadenas vacías en campos obligatorios de staging (donde todo es texto) y nulos inesperados en core.
-- Umbral esperado: 0 filas problemáticas en core y en claves de staging.
-- Hallazgo: staging presenta nulos/vacíos en varias tablas de origen especialmente order_items, payments y orders, mientras que en los campos
-- obligatorios revisados de core.orders y core.payments el resultado es 0.
SELECT
    'staging.customers' AS origen,
    'customer_id / email' AS campo,
    COUNT(*) AS filas_problema
FROM staging.customers
WHERE customer_id IS NULL OR TRIM(customer_id) = ''
   OR email IS NULL OR TRIM(email) = ''
UNION ALL
SELECT
    'staging.products',
    'product_id / sku / product_name',
    COUNT(*)
FROM staging.products
WHERE product_id IS NULL OR TRIM(product_id) = ''
   OR sku IS NULL OR TRIM(sku) = ''
   OR product_name IS NULL OR TRIM(product_name) = ''
UNION ALL
SELECT
    'staging.orders',
    'order_id / customer_id / order_date',
    COUNT(*)
FROM staging.orders
WHERE order_id IS NULL OR TRIM(order_id) = ''
   OR customer_id IS NULL OR TRIM(customer_id) = ''
   OR order_date IS NULL OR TRIM(order_date) = ''
UNION ALL
SELECT
    'staging.order_items',
    'order_item_id / order_id / product_id',
    COUNT(*)
FROM staging.order_items
WHERE order_item_id IS NULL OR TRIM(order_item_id) = ''
   OR order_id IS NULL OR TRIM(order_id) = ''
   OR product_id IS NULL OR TRIM(product_id) = ''
UNION ALL
SELECT
    'staging.payments',
    'payment_id / order_id / amount',
    COUNT(*)
FROM staging.payments
WHERE payment_id IS NULL OR TRIM(payment_id) = ''
   OR order_id IS NULL OR TRIM(order_id) = ''
   OR amount IS NULL OR TRIM(amount) = ''
UNION ALL
SELECT
    'staging.shipments',
    'shipment_id / order_id',
    COUNT(*)
FROM staging.shipments
WHERE shipment_id IS NULL OR TRIM(shipment_id) = ''
   OR order_id IS NULL OR TRIM(order_id) = ''
UNION ALL
SELECT
    'staging.returns',
    'return_id / order_id / order_item_id',
    COUNT(*)
FROM staging.returns
WHERE return_id IS NULL OR TRIM(return_id) = ''
   OR order_id IS NULL OR TRIM(order_id) = ''
   OR order_item_id IS NULL OR TRIM(order_item_id) = ''
UNION ALL
SELECT
    'core.orders',
    'order_date / order_status / customer_id / geo_id',
    COUNT(*)
FROM core.orders
WHERE order_date IS NULL
   OR order_status IS NULL
   OR customer_id IS NULL
   OR geo_id IS NULL
UNION ALL
SELECT
    'core.payments',
    'payment_date / payment_method / payment_status / amount',
    COUNT(*)
FROM core.payments
WHERE payment_date IS NULL
   OR payment_method IS NULL
   OR payment_status IS NULL
   OR amount IS NULL;


-- 3. DUPLICADOS DE CLAVES DE NEGOCIO (EMAIL, SKU, ORDER_ID, ETC.)

-- Qué revisa: busca repeticiones en identificadores o claves de negocio tanto en staging como en core.
-- Umbral esperado: 0 duplicados en core; en staging se documentan los que vienen repetidos en origen.
-- Hallazgo: en staging.products aparecen SKU duplicados (coincidiendo con los descartados en la transformación), sin duplicados en core.
SELECT
    'staging.customers.email' AS clave,
    LOWER(TRIM(email)) AS valor,
    COUNT(*) AS repeticiones
FROM staging.customers
WHERE email IS NOT NULL AND TRIM(email) <> ''
GROUP BY LOWER(TRIM(email))
HAVING COUNT(*) > 1
UNION ALL
SELECT
    'core.customers.email',
    LOWER(TRIM(email)),
    COUNT(*)
FROM core.customers
WHERE email IS NOT NULL AND TRIM(email) <> ''
GROUP BY LOWER(TRIM(email))
HAVING COUNT(*) > 1
UNION ALL
SELECT
    'staging.products.sku',
    UPPER(TRIM(sku)),
    COUNT(*)
FROM staging.products
WHERE sku IS NOT NULL AND TRIM(sku) <> ''
GROUP BY UPPER(TRIM(sku))
HAVING COUNT(*) > 1
UNION ALL
SELECT
    'core.products.sku',
    UPPER(TRIM(sku)),
    COUNT(*)
FROM core.products
WHERE sku IS NOT NULL AND TRIM(sku) <> ''
GROUP BY UPPER(TRIM(sku))
HAVING COUNT(*) > 1
UNION ALL
SELECT
    'staging.orders.order_id',
    TRIM(order_id),
    COUNT(*)
FROM staging.orders
WHERE order_id IS NOT NULL AND TRIM(order_id) <> ''
GROUP BY TRIM(order_id)
HAVING COUNT(*) > 1
UNION ALL
SELECT
    'staging.order_items.order_item_id',
    TRIM(order_item_id),
    COUNT(*)
FROM staging.order_items
WHERE order_item_id IS NOT NULL AND TRIM(order_item_id) <> ''
GROUP BY TRIM(order_item_id)
HAVING COUNT(*) > 1
UNION ALL
SELECT
    'staging.payments.payment_id',
    TRIM(payment_id),
    COUNT(*)
FROM staging.payments
WHERE payment_id IS NOT NULL AND TRIM(payment_id) <> ''
GROUP BY TRIM(payment_id)
HAVING COUNT(*) > 1
UNION ALL
SELECT
    'staging.shipments.shipment_id',
    TRIM(shipment_id),
    COUNT(*)
FROM staging.shipments
WHERE shipment_id IS NOT NULL AND TRIM(shipment_id) <> ''
GROUP BY TRIM(shipment_id)
HAVING COUNT(*) > 1
UNION ALL
SELECT
    'staging.returns.return_id',
    TRIM(return_id),
    COUNT(*)
FROM staging.returns
WHERE return_id IS NOT NULL AND TRIM(return_id) <> ''
GROUP BY TRIM(return_id)
HAVING COUNT(*) > 1;


-- 4. REFERENCIAS HUÉRFANAS EN STAGING (RELACIONES SIN PADRE)

-- Qué revisa: identifica registros en staging sin registro padre en su tabla correspondiente (en core ya aplican las FK).
-- Hallazgo: se detectan huérfanos relevantes en origen, especialmente en order_items -> products, orders -> customers y orders -> geography, además
-- de returns, customers -> geography y products.
SELECT
    'orders -> customers' AS relacion,
    COUNT(*) AS huerfanos
FROM staging.orders o
LEFT JOIN staging.customers c ON TRIM(o.customer_id) = TRIM(c.customer_id)
WHERE c.customer_id IS NULL
UNION ALL
SELECT
    'orders -> geography',
    COUNT(*)
FROM staging.orders o
LEFT JOIN staging.geography g ON TRIM(o.geo_id) = TRIM(g.geo_id)
WHERE g.geo_id IS NULL
UNION ALL
SELECT
    'customers -> geography',
    COUNT(*)
FROM staging.customers cu
LEFT JOIN staging.geography g ON TRIM(cu.geo_id) = TRIM(g.geo_id)
WHERE cu.geo_id IS NOT NULL AND TRIM(cu.geo_id) <> '' AND g.geo_id IS NULL
UNION ALL
SELECT
    'products -> categories',
    COUNT(*)
FROM staging.products p
LEFT JOIN staging.categories cat ON TRIM(p.category_id) = TRIM(cat.category_id)
WHERE cat.category_id IS NULL
UNION ALL
SELECT
    'products -> suppliers',
    COUNT(*)
FROM staging.products p
LEFT JOIN staging.suppliers s ON TRIM(p.supplier_id) = TRIM(s.supplier_id)
WHERE s.supplier_id IS NULL
UNION ALL
SELECT
    'order_items -> orders',
    COUNT(*)
FROM staging.order_items oi
LEFT JOIN staging.orders o ON TRIM(oi.order_id) = TRIM(o.order_id)
WHERE o.order_id IS NULL
UNION ALL
SELECT
    'order_items -> products',
    COUNT(*)
FROM staging.order_items oi
LEFT JOIN staging.products p ON TRIM(oi.product_id) = TRIM(p.product_id)
WHERE p.product_id IS NULL
UNION ALL
SELECT
    'payments -> orders',
    COUNT(*)
FROM staging.payments pay
LEFT JOIN staging.orders o ON TRIM(pay.order_id) = TRIM(o.order_id)
WHERE o.order_id IS NULL
UNION ALL
SELECT
    'shipments -> orders',
    COUNT(*)
FROM staging.shipments sh
LEFT JOIN staging.orders o ON TRIM(sh.order_id) = TRIM(o.order_id)
WHERE o.order_id IS NULL
UNION ALL
SELECT
    'returns -> orders',
    COUNT(*)
FROM staging.returns r
LEFT JOIN staging.orders o ON TRIM(r.order_id) = TRIM(o.order_id)
WHERE o.order_id IS NULL
UNION ALL
SELECT
    'returns -> order_items',
    COUNT(*)
FROM staging.returns r
LEFT JOIN staging.order_items oi ON TRIM(r.order_item_id) = TRIM(oi.order_item_id)
WHERE oi.order_item_id IS NULL;


-- 5. CANTIDADES O IMPORTES NEGATIVOS O DESPROPORCIONADOS

-- Qué revisa: en core, detecta cantidades no positivas, precios/costes o totales negativos, descuentos fuera de [0, 1] o importes de pago <= 0.
-- Hallazgo: no aparecen importes negativos (< 0), pero sí pagos con importe 0.00 en distintos estados (mayormente failed, además de casos en completed,
-- pending y refunded).
SELECT
    'core.order_items' AS tabla,
    order_item_id AS id_registro,
    order_id AS referencia,
    quantity::TEXT AS valor_1,
    unit_price::TEXT AS valor_2,
    line_total::TEXT AS valor_3,
    'Cantidad <= 0, precio/total < 0 o descuento fuera de rango' AS motivo
FROM core.order_items
WHERE quantity <= 0
   OR unit_price < 0
   OR line_total < 0
   OR line_discount_pct < 0
   OR line_discount_pct > 1
UNION ALL
SELECT
    'core.orders',
    order_id,
    customer_id,
    discount_pct::TEXT,
    shipping_fee::TEXT,
    order_total::TEXT,
    'Descuento fuera de [0,1], envío < 0 o total de pedido < 0'
FROM core.orders
WHERE discount_pct < 0
   OR discount_pct > 1
   OR shipping_fee < 0
   OR order_total < 0
UNION ALL
SELECT
    'core.products',
    product_id,
    sku,
    unit_cost::TEXT,
    list_price::TEXT,
    NULL,
    'Coste o precio de lista negativo o coste mayor que precio de lista'
FROM core.products
WHERE unit_cost < 0
   OR list_price < 0
   OR unit_cost > list_price
UNION ALL
SELECT
    'core.payments',
    payment_id,
    order_id,
    amount::TEXT,
    payment_status,
    currency,
    'Importe de pago <= 0'
FROM core.payments
WHERE amount <= 0
UNION ALL
SELECT
    'core.returns',
    return_id,
    order_id,
    refund_amount::TEXT,
    return_status,
    NULL,
    'Reembolso negativo'
FROM core.returns
WHERE refund_amount < 0;

-- Resumen de pagos con importe <= 0 en core.payments según estado.
SELECT
    payment_status,
    CASE
        WHEN amount < 0 THEN 'negativo (< 0)'
        WHEN amount = 0 THEN 'cero (= 0.00)'
    END AS tipo_importe,
    COUNT(*) AS n_pagos,
    MIN(amount) AS min_amount,
    MAX(amount) AS max_amount
FROM core.payments
WHERE amount <= 0
GROUP BY
    payment_status,
    CASE
        WHEN amount < 0 THEN 'negativo (< 0)'
        WHEN amount = 0 THEN 'cero (= 0.00)'
    END
ORDER BY n_pagos DESC;


-- 6. COHERENCIA DE FECHAS (PEDIDO, PAGO, ENVÍO, ENTREGA Y DEVOLUCIÓN)

-- Qué revisa: en core, busca fechas incompatibles en el ciclo de vida del pedido (futuras, pago/envío antes del pedido, entrega antes del envío o
-- sin envío, devolución antes del pedido o entrega) y pedidos previos al registro del cliente.
-- Hallazgos:
--   * Entre pedido, pago, envío, entrega y devolución aparecen casos de devolución con fecha anterior a la entrega y entregas sin fecha de envío.
--   * En order_date < registration_date aparecen numerosos pedidos anteriores a la fecha de registro (posible compra previa en modo invitado/guest o
--     fecha de alta/consolidación posterior en el maestro de clientes).
SELECT
    o.order_id,
    o.order_date,
    p.payment_id,
    p.payment_date,
    sh.shipment_id,
    sh.shipped_date,
    sh.delivered_date,
    r.return_id,
    r.return_date,
    CASE
        WHEN o.order_date > CURRENT_DATE THEN 'Pedido en fecha futura'
        WHEN p.payment_date IS NOT NULL AND p.payment_date < o.order_date THEN 'Pago anterior al pedido'
        WHEN sh.shipped_date IS NOT NULL AND sh.shipped_date < o.order_date THEN 'Envío anterior al pedido'
        WHEN sh.delivered_date IS NOT NULL AND sh.shipped_date IS NOT NULL AND sh.delivered_date < sh.shipped_date THEN 'Entrega anterior al envío'
        WHEN sh.delivered_date IS NOT NULL AND sh.shipped_date IS NULL THEN 'Entrega sin fecha de envío'
        WHEN r.return_date IS NOT NULL AND r.return_date < o.order_date THEN 'Devolución anterior al pedido'
        WHEN r.return_date IS NOT NULL AND sh.delivered_date IS NOT NULL AND r.return_date < sh.delivered_date THEN 'Devolución anterior a la entrega'
        ELSE 'Otra inconsistencia de fechas'
    END AS inconsistencia_fecha
FROM core.orders o
LEFT JOIN core.payments p ON p.order_id = o.order_id
LEFT JOIN core.shipments sh ON sh.order_id = o.order_id
LEFT JOIN core.returns r ON r.order_id = o.order_id
WHERE o.order_date > CURRENT_DATE
   OR (p.payment_date IS NOT NULL AND p.payment_date < o.order_date)
   OR (sh.shipped_date IS NOT NULL AND sh.shipped_date < o.order_date)
   OR (sh.delivered_date IS NOT NULL AND sh.shipped_date IS NOT NULL AND sh.delivered_date < sh.shipped_date)
   OR (sh.delivered_date IS NOT NULL AND sh.shipped_date IS NULL)
   OR (r.return_date IS NOT NULL AND r.return_date < o.order_date)
   OR (r.return_date IS NOT NULL AND sh.delivered_date IS NOT NULL AND r.return_date < sh.delivered_date);

-- Resumen de inconsistencias de fechas del ciclo de vida del pedido.
WITH chequeo_fechas AS (
    SELECT
        o.order_id,
        CASE
            WHEN o.order_date > CURRENT_DATE THEN 'Pedido en fecha futura'
            WHEN p.payment_date IS NOT NULL AND p.payment_date < o.order_date THEN 'Pago anterior al pedido'
            WHEN sh.shipped_date IS NOT NULL AND sh.shipped_date < o.order_date THEN 'Envío anterior al pedido'
            WHEN sh.delivered_date IS NOT NULL AND sh.shipped_date IS NOT NULL AND sh.delivered_date < sh.shipped_date THEN 'Entrega anterior al envío'
            WHEN sh.delivered_date IS NOT NULL AND sh.shipped_date IS NULL THEN 'Entrega sin fecha de envío'
            WHEN r.return_date IS NOT NULL AND r.return_date < o.order_date THEN 'Devolución anterior al pedido'
            WHEN r.return_date IS NOT NULL AND sh.delivered_date IS NOT NULL AND r.return_date < sh.delivered_date THEN 'Devolución anterior a la entrega'
            ELSE 'Otra inconsistencia de fechas'
        END AS inconsistencia_fecha
    FROM core.orders o
    LEFT JOIN core.payments p ON p.order_id = o.order_id
    LEFT JOIN core.shipments sh ON sh.order_id = o.order_id
    LEFT JOIN core.returns r ON r.order_id = o.order_id
    WHERE o.order_date > CURRENT_DATE
       OR (p.payment_date IS NOT NULL AND p.payment_date < o.order_date)
       OR (sh.shipped_date IS NOT NULL AND sh.shipped_date < o.order_date)
       OR (sh.delivered_date IS NOT NULL AND sh.shipped_date IS NOT NULL AND sh.delivered_date < sh.shipped_date)
       OR (sh.delivered_date IS NOT NULL AND sh.shipped_date IS NULL)
       OR (r.return_date IS NOT NULL AND r.return_date < o.order_date)
       OR (r.return_date IS NOT NULL AND sh.delivered_date IS NOT NULL AND r.return_date < sh.delivered_date)
)
SELECT
    inconsistencia_fecha,
    COUNT(*) AS n_filas,
    COUNT(DISTINCT order_id) AS pedidos_unicos
FROM chequeo_fechas
GROUP BY inconsistencia_fecha
ORDER BY n_filas DESC;

-- Pedidos anteriores a la fecha de registro del cliente.
SELECT
    o.order_id,
    o.customer_id,
    c.registration_date,
    o.order_date,
    'Pedido anterior al registro del cliente' AS inconsistencia_fecha
FROM core.orders o
INNER JOIN core.customers c ON c.customer_id = o.customer_id
WHERE o.order_date < c.registration_date;

-- Resumen del impacto de pedidos anteriores al registro del cliente.
SELECT
    COUNT(*) AS n_pedidos_afectados,
    COUNT(DISTINCT o.customer_id) AS clientes_unicos_afectados,
    MIN(o.order_date - c.registration_date) AS diff_dias_minima,
    MAX(o.order_date - c.registration_date) AS diff_dias_maxima
FROM core.orders o
INNER JOIN core.customers c ON c.customer_id = o.customer_id
WHERE o.order_date < c.registration_date;


-- 7. COHERENCIA DE ESTADOS (PEDIDO, PAGO, ENVÍO Y DEVOLUCIÓN)

-- Qué revisa: en core, detecta combinaciones contradictorias entre el estado del pedido y los estados/fechas/importes de pago, envío o devolución.
-- Hallazgo: se evidencian discrepancias de estados (como pedidos marcados como returned sin fila en returns, pedidos cancelled con pago completado o envío
-- entregado, y envíos delivered sin delivered_date).
SELECT
    o.order_id,
    o.order_status,
    p.payment_status,
    sh.shipment_status,
    r.return_status,
    CASE
        WHEN o.order_status = 'cancelled' AND sh.shipment_status = 'delivered'
            THEN 'Pedido cancelado pero envío marcado como delivered'
        WHEN o.order_status = 'cancelled' AND p.payment_status = 'completed'
            THEN 'Pedido cancelado pero pago marcado como completed'
        WHEN o.order_status = 'returned' AND r.return_id IS NULL
            THEN 'Pedido marcado como returned sin registro en returns'
        WHEN sh.shipment_status = 'delivered' AND sh.delivered_date IS NULL
            THEN 'Envío delivered sin delivered_date'
        WHEN r.return_status = 'rejected' AND r.refund_amount > 0
            THEN 'Devolución rechazada con refund_amount > 0'
        ELSE 'Combinación de estados anómala'
    END AS inconsistencia_estado
FROM core.orders o
LEFT JOIN core.payments p ON p.order_id = o.order_id
LEFT JOIN core.shipments sh ON sh.order_id = o.order_id
LEFT JOIN core.returns r ON r.order_id = o.order_id
WHERE (o.order_status = 'cancelled' AND sh.shipment_status = 'delivered')
   OR (o.order_status = 'cancelled' AND p.payment_status = 'completed')
   OR (o.order_status = 'returned' AND r.return_id IS NULL)
   OR (sh.shipment_status = 'delivered' AND sh.delivered_date IS NULL)
   OR (r.return_status = 'rejected' AND r.refund_amount > 0);