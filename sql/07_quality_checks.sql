-- Objetivo:
--   Controles de calidad reproducibles sobre staging y/o core: nulos
--   inesperados, duplicados, huérfanos, rangos, coherencia de estados y fechas.
-- Dependencias:
--   Datos en staging (siempre) y en core (cuando exista la transformación).
-- Entradas:
--   staging.* y core.*.
-- Salidas:
--   Resultados de consultas de control. No es obligatorio persistir tablas de
--   calidad, pero sí documentar umbrales y hallazgos.
-- Autoría / equipo:
--   TODO: Andrés Guerrero Oca, Martín Larrea, Pablo Sepúlveda, Mohammed Ghatih y Meysem Bentahar..

-- Ejecutad estos controles ANTES de dar por buena la transformación. El caso
-- está diseñado para que los ficheros fuente NO se asuman correctos.

-- Ejemplo neutro de conteo:
SELECT
    'staging._plantilla_ejemplo' AS tabla,
    COUNT(*) AS n_filas
FROM staging._plantilla_ejemplo;

-- TODO: nulos en campos que el diccionario marca como no nulos.
-- TODO: duplicados de claves de negocio (email, sku, order_id, etc.).
-- TODO: referencias huérfanas (cliente inexistente, producto inexistente, geo inexistente).
-- TODO: cantidades o importes negativos o desproporcionados.
-- TODO: fechas de pago/envío/devolución incompatibles con el pedido.
-- TODO: estados de pedido, pago y envío que no encajan entre sí.

-- Dejad las consultas que evidencian problemas. No las borréis al «limpiar».


-- =========================================================
-- EJERCICIO 7: CONTROL DE CALIDAD DEL DATO
-- BLOQUE 1: COMPLETITUD (STAGING VS CORE)
-- =========================================================

SELECT
    tabla,
    columna,
    SUM(valores_staging) AS valores_vacios_staging,
    SUM(valores_core) AS valores_vacios_core
FROM (

    -- =====================================================
    -- GEOGRAPHY
    -- =====================================================

    SELECT 'geography' AS tabla, 'geo_id' AS columna,
           COUNT(*) FILTER (WHERE geo_id IS NULL OR TRIM(geo_id) = '') AS valores_staging,
           (SELECT COUNT(*) FROM core.geography WHERE geo_id IS NULL OR TRIM(geo_id) = '') AS valores_core
    FROM staging.geography

    UNION ALL
    SELECT 'geography', 'country_code',
           COUNT(*) FILTER (WHERE country_code IS NULL OR TRIM(country_code) = ''),
           (SELECT COUNT(*) FROM core.geography WHERE country_code IS NULL OR TRIM(country_code) = '')
    FROM staging.geography

    UNION ALL
    SELECT 'geography', 'country_name',
           COUNT(*) FILTER (WHERE country_name IS NULL OR TRIM(country_name) = ''),
           (SELECT COUNT(*) FROM core.geography WHERE country_name IS NULL OR TRIM(country_name) = '')
    FROM staging.geography

    UNION ALL
    SELECT 'geography', 'region_code',
           COUNT(*) FILTER (WHERE region_code IS NULL OR TRIM(region_code) = ''),
           (SELECT COUNT(*) FROM core.geography WHERE region_code IS NULL OR TRIM(region_code) = '')
    FROM staging.geography

    UNION ALL
    SELECT 'geography', 'region_name',
           COUNT(*) FILTER (WHERE region_name IS NULL OR TRIM(region_name) = ''),
           (SELECT COUNT(*) FROM core.geography WHERE region_name IS NULL OR TRIM(region_name) = '')
    FROM staging.geography

    UNION ALL
    SELECT 'geography', 'city_name',
           COUNT(*) FILTER (WHERE city_name IS NULL OR TRIM(city_name) = ''),
           (SELECT COUNT(*) FROM core.geography WHERE city_name IS NULL OR TRIM(city_name) = '')
    FROM staging.geography

    UNION ALL
    SELECT 'geography', 'postal_code',
           COUNT(*) FILTER (WHERE postal_code IS NULL OR TRIM(postal_code) = ''),
           (SELECT COUNT(*) FROM core.geography WHERE postal_code IS NULL OR TRIM(postal_code) = '')
    FROM staging.geography

    UNION ALL
    SELECT 'geography', 'is_island',
           COUNT(*) FILTER (WHERE is_island IS NULL OR TRIM(is_island) = ''),
           (SELECT COUNT(*) FROM core.geography WHERE is_island IS NULL)
    FROM staging.geography

    -- =====================================================
    -- CUSTOMERS
    -- =====================================================

    UNION ALL
    SELECT 'customers', 'customer_id',
           COUNT(*) FILTER (WHERE customer_id IS NULL OR TRIM(customer_id) = ''),
           (SELECT COUNT(*) FROM core.customers WHERE customer_id IS NULL OR TRIM(customer_id) = '')
    FROM staging.customers

    UNION ALL
    SELECT 'customers', 'first_name',
           COUNT(*) FILTER (WHERE first_name IS NULL OR TRIM(first_name) = ''),
           (SELECT COUNT(*) FROM core.customers WHERE first_name IS NULL OR TRIM(first_name) = '')
    FROM staging.customers

    UNION ALL
    SELECT 'customers', 'last_name',
           COUNT(*) FILTER (WHERE last_name IS NULL OR TRIM(last_name) = ''),
           (SELECT COUNT(*) FROM core.customers WHERE last_name IS NULL OR TRIM(last_name) = '')
    FROM staging.customers

    UNION ALL
    SELECT 'customers', 'email',
           COUNT(*) FILTER (WHERE email IS NULL OR TRIM(email) = ''),
           (SELECT COUNT(*) FROM core.customers WHERE email IS NULL OR TRIM(email) = '')
    FROM staging.customers

    UNION ALL
    SELECT 'customers', 'customer_segment',
           COUNT(*) FILTER (WHERE customer_segment IS NULL OR TRIM(customer_segment) = ''),
           (SELECT COUNT(*) FROM core.customers WHERE customer_segment IS NULL OR TRIM(customer_segment) = '')
    FROM staging.customers

    UNION ALL
    SELECT 'customers', 'registration_date',
           COUNT(*) FILTER (WHERE registration_date IS NULL OR TRIM(registration_date) = ''),
           (SELECT COUNT(*) FROM core.customers WHERE registration_date IS NULL)
    FROM staging.customers

    UNION ALL
    SELECT 'customers', 'geo_id',
           COUNT(*) FILTER (WHERE geo_id IS NULL OR TRIM(geo_id) = ''),
           (SELECT COUNT(*) FROM core.customers WHERE geo_id IS NULL OR TRIM(geo_id) = '')
    FROM staging.customers

    UNION ALL
    SELECT 'customers', 'is_active',
           COUNT(*) FILTER (WHERE is_active IS NULL OR TRIM(is_active) = ''),
           (SELECT COUNT(*) FROM core.customers WHERE is_active IS NULL)
    FROM staging.customers

    UNION ALL
    SELECT 'customers', 'preferred_channel',
           COUNT(*) FILTER (WHERE preferred_channel IS NULL OR TRIM(preferred_channel) = ''),
           (SELECT COUNT(*) FROM core.customers WHERE preferred_channel IS NULL OR TRIM(preferred_channel) = '')
    FROM staging.customers

    -- =====================================================
    -- SUPPLIERS
    -- =====================================================

    UNION ALL
    SELECT 'suppliers', 'supplier_id',
           COUNT(*) FILTER (WHERE supplier_id IS NULL OR TRIM(supplier_id) = ''),
           (SELECT COUNT(*) FROM core.suppliers WHERE supplier_id IS NULL OR TRIM(supplier_id) = '')
    FROM staging.suppliers

    UNION ALL
    SELECT 'suppliers', 'supplier_name',
           COUNT(*) FILTER (WHERE supplier_name IS NULL OR TRIM(supplier_name) = ''),
           (SELECT COUNT(*) FROM core.suppliers WHERE supplier_name IS NULL OR TRIM(supplier_name) = '')
    FROM staging.suppliers

    UNION ALL
    SELECT 'suppliers', 'country_code',
           COUNT(*) FILTER (WHERE country_code IS NULL OR TRIM(country_code) = ''),
           (SELECT COUNT(*) FROM core.suppliers WHERE country_code IS NULL OR TRIM(country_code) = '')
    FROM staging.suppliers

    UNION ALL
    SELECT 'suppliers', 'contact_email',
           COUNT(*) FILTER (WHERE contact_email IS NULL OR TRIM(contact_email) = ''),
           (SELECT COUNT(*) FROM core.suppliers WHERE contact_email IS NULL OR TRIM(contact_email) = '')
    FROM staging.suppliers

    UNION ALL
    SELECT 'suppliers', 'lead_time_days',
           COUNT(*) FILTER (WHERE lead_time_days IS NULL OR TRIM(lead_time_days) = ''),
           (SELECT COUNT(*) FROM core.suppliers WHERE lead_time_days IS NULL)
    FROM staging.suppliers

    UNION ALL
    SELECT 'suppliers', 'reliability_score',
           COUNT(*) FILTER (WHERE reliability_score IS NULL OR TRIM(reliability_score) = ''),
           (SELECT COUNT(*) FROM core.suppliers WHERE reliability_score IS NULL)
    FROM staging.suppliers

    UNION ALL
    SELECT 'suppliers', 'is_active',
           COUNT(*) FILTER (WHERE is_active IS NULL OR TRIM(is_active) = ''),
           (SELECT COUNT(*) FROM core.suppliers WHERE is_active IS NULL)
    FROM staging.suppliers

    -- =====================================================
    -- CATEGORIES
    -- =====================================================

    UNION ALL
    SELECT 'categories', 'category_id',
           COUNT(*) FILTER (WHERE category_id IS NULL OR TRIM(category_id) = ''),
           (SELECT COUNT(*) FROM core.categories WHERE category_id IS NULL OR TRIM(category_id) = '')
    FROM staging.categories

    UNION ALL
    SELECT 'categories', 'category_name',
           COUNT(*) FILTER (WHERE category_name IS NULL OR TRIM(category_name) = ''),
           (SELECT COUNT(*) FROM core.categories WHERE category_name IS NULL OR TRIM(category_name) = '')
    FROM staging.categories

    UNION ALL
    SELECT 'categories', 'target_margin_pct',
           COUNT(*) FILTER (WHERE target_margin_pct IS NULL OR TRIM(target_margin_pct) = ''),
           (SELECT COUNT(*) FROM core.categories WHERE target_margin_pct IS NULL)
    FROM staging.categories

    -- =====================================================
    -- PRODUCTS
    -- =====================================================

    UNION ALL
    SELECT 'products', 'product_id',
           COUNT(*) FILTER (WHERE product_id IS NULL OR TRIM(product_id) = ''),
           (SELECT COUNT(*) FROM core.products WHERE product_id IS NULL OR TRIM(product_id) = '')
    FROM staging.products

    UNION ALL
    SELECT 'products', 'product_name',
           COUNT(*) FILTER (WHERE product_name IS NULL OR TRIM(product_name) = ''),
           (SELECT COUNT(*) FROM core.products WHERE product_name IS NULL OR TRIM(product_name) = '')
    FROM staging.products

    UNION ALL
    SELECT 'products', 'sku',
           COUNT(*) FILTER (WHERE sku IS NULL OR TRIM(sku) = ''),
           (SELECT COUNT(*) FROM core.products WHERE sku IS NULL OR TRIM(sku) = '')
    FROM staging.products

    UNION ALL
    SELECT 'products', 'category_id',
           COUNT(*) FILTER (WHERE category_id IS NULL OR TRIM(category_id) = ''),
           (SELECT COUNT(*) FROM core.products WHERE category_id IS NULL OR TRIM(category_id) = '')
    FROM staging.products

    UNION ALL
    SELECT 'products', 'supplier_id',
           COUNT(*) FILTER (WHERE supplier_id IS NULL OR TRIM(supplier_id) = ''),
           (SELECT COUNT(*) FROM core.products WHERE supplier_id IS NULL OR TRIM(supplier_id) = '')
    FROM staging.products

    UNION ALL
    SELECT 'products', 'unit_cost',
           COUNT(*) FILTER (WHERE unit_cost IS NULL OR TRIM(unit_cost) = ''),
           (SELECT COUNT(*) FROM core.products WHERE unit_cost IS NULL)
    FROM staging.products

    UNION ALL
    SELECT 'products', 'list_price',
           COUNT(*) FILTER (WHERE list_price IS NULL OR TRIM(list_price) = ''),
           (SELECT COUNT(*) FROM core.products WHERE list_price IS NULL)
    FROM staging.products

    UNION ALL
    SELECT 'products', 'is_active',
           COUNT(*) FILTER (WHERE is_active IS NULL OR TRIM(is_active) = ''),
           (SELECT COUNT(*) FROM core.products WHERE is_active IS NULL)
    FROM staging.products

    UNION ALL
    SELECT 'products', 'created_date',
           COUNT(*) FILTER (WHERE created_date IS NULL OR TRIM(created_date) = ''),
           (SELECT COUNT(*) FROM core.products WHERE created_date IS NULL)
    FROM staging.products

    -- =====================================================
    -- ORDERS
    -- =====================================================

    UNION ALL
    SELECT 'orders', 'order_id',
           COUNT(*) FILTER (WHERE order_id IS NULL OR TRIM(order_id) = ''),
           (SELECT COUNT(*) FROM core.orders WHERE order_id IS NULL OR TRIM(order_id) = '')
    FROM staging.orders

    UNION ALL
    SELECT 'orders', 'customer_id',
           COUNT(*) FILTER (WHERE customer_id IS NULL OR TRIM(customer_id) = ''),
           (SELECT COUNT(*) FROM core.orders WHERE customer_id IS NULL OR TRIM(customer_id) = '')
    FROM staging.orders

    UNION ALL
    SELECT 'orders', 'order_date',
           COUNT(*) FILTER (WHERE order_date IS NULL OR TRIM(order_date) = ''),
           (SELECT COUNT(*) FROM core.orders WHERE order_date IS NULL)
    FROM staging.orders

    UNION ALL
    SELECT 'orders', 'order_status',
           COUNT(*) FILTER (WHERE order_status IS NULL OR TRIM(order_status) = ''),
           (SELECT COUNT(*) FROM core.orders WHERE order_status IS NULL OR TRIM(order_status) = '')
    FROM staging.orders

    UNION ALL
    SELECT 'orders', 'channel',
           COUNT(*) FILTER (WHERE channel IS NULL OR TRIM(channel) = ''),
           (SELECT COUNT(*) FROM core.orders WHERE channel IS NULL OR TRIM(channel) = '')
    FROM staging.orders

    UNION ALL
    SELECT 'orders', 'geo_id',
           COUNT(*) FILTER (WHERE geo_id IS NULL OR TRIM(geo_id) = ''),
           (SELECT COUNT(*) FROM core.orders WHERE geo_id IS NULL OR TRIM(geo_id) = '')
    FROM staging.orders

    UNION ALL
    SELECT 'orders', 'discount_pct',
           COUNT(*) FILTER (WHERE discount_pct IS NULL OR TRIM(discount_pct) = ''),
           (SELECT COUNT(*) FROM core.orders WHERE discount_pct IS NULL)
    FROM staging.orders

    UNION ALL
    SELECT 'orders', 'shipping_fee',
           COUNT(*) FILTER (WHERE shipping_fee IS NULL OR TRIM(shipping_fee) = ''),
           (SELECT COUNT(*) FROM core.orders WHERE shipping_fee IS NULL)
    FROM staging.orders

    UNION ALL
    SELECT 'orders', 'order_total',
           COUNT(*) FILTER (WHERE order_total IS NULL OR TRIM(order_total) = ''),
           (SELECT COUNT(*) FROM core.orders WHERE order_total IS NULL)
    FROM staging.orders

    -- =====================================================
    -- ORDER_ITEMS
    -- =====================================================

    UNION ALL
    SELECT 'order_items', 'order_item_id',
           COUNT(*) FILTER (WHERE order_item_id IS NULL OR TRIM(order_item_id) = ''),
           (SELECT COUNT(*) FROM core.order_items WHERE order_item_id IS NULL OR TRIM(order_item_id) = '')
    FROM staging.order_items

    UNION ALL
    SELECT 'order_items', 'order_id',
           COUNT(*) FILTER (WHERE order_id IS NULL OR TRIM(order_id) = ''),
           (SELECT COUNT(*) FROM core.order_items WHERE order_id IS NULL OR TRIM(order_id) = '')
    FROM staging.order_items

    UNION ALL
    SELECT 'order_items', 'product_id',
           COUNT(*) FILTER (WHERE product_id IS NULL OR TRIM(product_id) = ''),
           (SELECT COUNT(*) FROM core.order_items WHERE product_id IS NULL OR TRIM(product_id) = '')
    FROM staging.order_items

    UNION ALL
    SELECT 'order_items', 'quantity',
           COUNT(*) FILTER (WHERE quantity IS NULL OR TRIM(quantity) = ''),
           (SELECT COUNT(*) FROM core.order_items WHERE quantity IS NULL)
    FROM staging.order_items

    UNION ALL
    SELECT 'order_items', 'unit_price',
           COUNT(*) FILTER (WHERE unit_price IS NULL OR TRIM(unit_price) = ''),
           (SELECT COUNT(*) FROM core.order_items WHERE unit_price IS NULL)
    FROM staging.order_items

    UNION ALL
    SELECT 'order_items', 'line_discount_pct',
           COUNT(*) FILTER (WHERE line_discount_pct IS NULL OR TRIM(line_discount_pct) = ''),
           (SELECT COUNT(*) FROM core.order_items WHERE line_discount_pct IS NULL)
    FROM staging.order_items

    UNION ALL
    SELECT 'order_items', 'line_total',
           COUNT(*) FILTER (WHERE line_total IS NULL OR TRIM(line_total) = ''),
           (SELECT COUNT(*) FROM core.order_items WHERE line_total IS NULL)
    FROM staging.order_items

    -- =====================================================
    -- PAYMENTS
    -- =====================================================

    UNION ALL
    SELECT 'payments', 'payment_id',
           COUNT(*) FILTER (WHERE payment_id IS NULL OR TRIM(payment_id) = ''),
           (SELECT COUNT(*) FROM core.payments WHERE payment_id IS NULL OR TRIM(payment_id) = '')
    FROM staging.payments

    UNION ALL
    SELECT 'payments', 'order_id',
           COUNT(*) FILTER (WHERE order_id IS NULL OR TRIM(order_id) = ''),
           (SELECT COUNT(*) FROM core.payments WHERE order_id IS NULL OR TRIM(order_id) = '')
    FROM staging.payments

    UNION ALL
    SELECT 'payments', 'payment_date',
           COUNT(*) FILTER (WHERE payment_date IS NULL OR TRIM(payment_date) = ''),
           (SELECT COUNT(*) FROM core.payments WHERE payment_date IS NULL)
    FROM staging.payments

    UNION ALL
    SELECT 'payments', 'payment_method',
           COUNT(*) FILTER (WHERE payment_method IS NULL OR TRIM(payment_method) = ''),
           (SELECT COUNT(*) FROM core.payments WHERE payment_method IS NULL OR TRIM(payment_method) = '')
    FROM staging.payments

    UNION ALL
    SELECT 'payments', 'payment_status',
           COUNT(*) FILTER (WHERE payment_status IS NULL OR TRIM(payment_status) = ''),
           (SELECT COUNT(*) FROM core.payments WHERE payment_status IS NULL OR TRIM(payment_status) = '')
    FROM staging.payments

    UNION ALL
    SELECT 'payments', 'amount',
           COUNT(*) FILTER (WHERE amount IS NULL OR TRIM(amount) = ''),
           (SELECT COUNT(*) FROM core.payments WHERE amount IS NULL)
    FROM staging.payments

    UNION ALL
    SELECT 'payments', 'currency',
           COUNT(*) FILTER (WHERE currency IS NULL OR TRIM(currency) = ''),
           (SELECT COUNT(*) FROM core.payments WHERE currency IS NULL OR TRIM(currency) = '')
    FROM staging.payments

    -- =====================================================
    -- SHIPMENTS
    -- =====================================================

    UNION ALL
    SELECT 'shipments', 'shipment_id',
           COUNT(*) FILTER (WHERE shipment_id IS NULL OR TRIM(shipment_id) = ''),
           (SELECT COUNT(*) FROM core.shipments WHERE shipment_id IS NULL OR TRIM(shipment_id) = '')
    FROM staging.shipments

    UNION ALL
    SELECT 'shipments', 'order_id',
           COUNT(*) FILTER (WHERE order_id IS NULL OR TRIM(order_id) = ''),
           (SELECT COUNT(*) FROM core.shipments WHERE order_id IS NULL OR TRIM(order_id) = '')
    FROM staging.shipments

    UNION ALL
    SELECT 'shipments', 'carrier',
           COUNT(*) FILTER (WHERE carrier IS NULL OR TRIM(carrier) = ''),
           (SELECT COUNT(*) FROM core.shipments WHERE carrier IS NULL OR TRIM(carrier) = '')
    FROM staging.shipments

    UNION ALL
    SELECT 'shipments', 'shipment_status',
           COUNT(*) FILTER (WHERE shipment_status IS NULL OR TRIM(shipment_status) = ''),
           (SELECT COUNT(*) FROM core.shipments WHERE shipment_status IS NULL OR TRIM(shipment_status) = '')
    FROM staging.shipments

    -- =====================================================
    -- RETURNS
    -- =====================================================

    UNION ALL
    SELECT 'returns', 'return_id',
           COUNT(*) FILTER (WHERE return_id IS NULL OR TRIM(return_id) = ''),
           (SELECT COUNT(*) FROM core.returns WHERE return_id IS NULL OR TRIM(return_id) = '')
    FROM staging.returns

    UNION ALL
    SELECT 'returns', 'order_id',
           COUNT(*) FILTER (WHERE order_id IS NULL OR TRIM(order_id) = ''),
           (SELECT COUNT(*) FROM core.returns WHERE order_id IS NULL OR TRIM(order_id) = '')
    FROM staging.returns

    UNION ALL
    SELECT 'returns', 'order_item_id',
           COUNT(*) FILTER (WHERE order_item_id IS NULL OR TRIM(order_item_id) = ''),
           (SELECT COUNT(*) FROM core.returns WHERE order_item_id IS NULL OR TRIM(order_item_id) = '')
    FROM staging.returns

    UNION ALL
    SELECT 'returns', 'return_date',
           COUNT(*) FILTER (WHERE return_date IS NULL OR TRIM(return_date) = ''),
           (SELECT COUNT(*) FROM core.returns WHERE return_date IS NULL)
    FROM staging.returns

    UNION ALL
    SELECT 'returns', 'return_reason',
           COUNT(*) FILTER (WHERE return_reason IS NULL OR TRIM(return_reason) = ''),
           (SELECT COUNT(*) FROM core.returns WHERE return_reason IS NULL OR TRIM(return_reason) = '')
    FROM staging.returns

    UNION ALL
    SELECT 'returns', 'return_status',
           COUNT(*) FILTER (WHERE return_status IS NULL OR TRIM(return_status) = ''),
           (SELECT COUNT(*) FROM core.returns WHERE return_status IS NULL OR TRIM(return_status) = '')
    FROM staging.returns

    UNION ALL
    SELECT 'returns', 'refund_amount',
           COUNT(*) FILTER (WHERE refund_amount IS NULL OR TRIM(refund_amount) = ''),
           (SELECT COUNT(*) FROM core.returns WHERE refund_amount IS NULL)
    FROM staging.returns

) AS completitud
GROUP BY tabla, columna
ORDER BY tabla, columna;

-- =====================================================
-- Conclusión: Los lugares vacios se han corregido correctamente al pasarlo a core
-- =====================================================

-- =====================================================
-- EJERCICIO 7: CONTROL DE UNICIDAD EN CORE
-- =====================================================

-- 1. GEOGRAPHY
SELECT
    'geography' AS tabla,
    'geo_id' AS campo,
    COUNT(*) AS valores_duplicados
FROM (
    SELECT geo_id
    FROM core.geography
    GROUP BY geo_id
    HAVING COUNT(*) > 1
) duplicados

UNION ALL

-- 2. CUSTOMERS: ID
SELECT
    'customers',
    'customer_id',
    COUNT(*)
FROM (
    SELECT customer_id
    FROM core.customers
    GROUP BY customer_id
    HAVING COUNT(*) > 1
) duplicados

UNION ALL

-- 3. CUSTOMERS: EMAIL
SELECT
    'customers',
    'email',
    COUNT(*)
FROM (
    SELECT LOWER(TRIM(email))
    FROM core.customers
    WHERE email IS NOT NULL
    GROUP BY LOWER(TRIM(email))
    HAVING COUNT(*) > 1
) duplicados

UNION ALL

-- 4. SUPPLIERS
SELECT
    'suppliers',
    'supplier_id',
    COUNT(*)
FROM (
    SELECT supplier_id
    FROM core.suppliers
    GROUP BY supplier_id
    HAVING COUNT(*) > 1
) duplicados

UNION ALL

-- 5. CATEGORIES
SELECT
    'categories',
    'category_id',
    COUNT(*)
FROM (
    SELECT category_id
    FROM core.categories
    GROUP BY category_id
    HAVING COUNT(*) > 1
) duplicados

UNION ALL

-- 6. PRODUCTS: ID
SELECT
    'products',
    'product_id',
    COUNT(*)
FROM (
    SELECT product_id
    FROM core.products
    GROUP BY product_id
    HAVING COUNT(*) > 1
) duplicados

UNION ALL

-- 7. PRODUCTS: SKU
SELECT
    'products',
    'sku',
    COUNT(*)
FROM (
    SELECT UPPER(TRIM(sku))
    FROM core.products
    WHERE sku IS NOT NULL
    GROUP BY UPPER(TRIM(sku))
    HAVING COUNT(*) > 1
) duplicados

UNION ALL

-- 8. ORDERS
SELECT
    'orders',
    'order_id',
    COUNT(*)
FROM (
    SELECT order_id
    FROM core.orders
    GROUP BY order_id
    HAVING COUNT(*) > 1
) duplicados

UNION ALL

-- 9. ORDER_ITEMS
SELECT
    'order_items',
    'order_item_id',
    COUNT(*)
FROM (
    SELECT order_item_id
    FROM core.order_items
    GROUP BY order_item_id
    HAVING COUNT(*) > 1
) duplicados

UNION ALL

-- 10. PAYMENTS
SELECT
    'payments',
    'payment_id',
    COUNT(*)
FROM (
    SELECT payment_id
    FROM core.payments
    GROUP BY payment_id
    HAVING COUNT(*) > 1
) duplicados

UNION ALL

-- 11. SHIPMENTS
SELECT
    'shipments',
    'shipment_id',
    COUNT(*)
FROM (
    SELECT shipment_id
    FROM core.shipments
    GROUP BY shipment_id
    HAVING COUNT(*) > 1
) duplicados

UNION ALL

-- 12. RETURNS
SELECT
    'returns',
    'return_id',
    COUNT(*)
FROM (
    SELECT return_id
    FROM core.returns
    GROUP BY return_id
    HAVING COUNT(*) > 1
) duplicados;

--=====================
-- Se ha comprobado la unicidad de los identificadores principales de las diez tablas de CORE
--=====================

--=====================
-- Integracion
--=====================

WITH controles AS (

    -- CUSTOMERS -> GEOGRAPHY
    SELECT 'STAGING' AS esquema, 'customers.geo_id -> geography.geo_id' AS relacion,
           COUNT(*) AS referencias_huerfanas
    FROM staging.customers c
    WHERE NULLIF(TRIM(c.geo_id), '') IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM staging.geography g
          WHERE TRIM(g.geo_id) = TRIM(c.geo_id)
      )

    UNION ALL

    SELECT 'CORE', 'customers.geo_id -> geography.geo_id', COUNT(*)
    FROM core.customers c
    WHERE c.geo_id IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM core.geography g
          WHERE g.geo_id = c.geo_id
      )

    UNION ALL

    -- ORDERS -> CUSTOMERS
    SELECT 'STAGING', 'orders.customer_id -> customers.customer_id', COUNT(*)
    FROM staging.orders o
    WHERE NULLIF(TRIM(o.customer_id), '') IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM staging.customers c
          WHERE TRIM(c.customer_id) = TRIM(o.customer_id)
      )

    UNION ALL

    SELECT 'CORE', 'orders.customer_id -> customers.customer_id', COUNT(*)
    FROM core.orders o
    WHERE o.customer_id IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM core.customers c
          WHERE c.customer_id = o.customer_id
      )

    UNION ALL

    -- ORDERS -> GEOGRAPHY
    SELECT 'STAGING', 'orders.geo_id -> geography.geo_id', COUNT(*)
    FROM staging.orders o
    WHERE NULLIF(TRIM(o.geo_id), '') IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM staging.geography g
          WHERE TRIM(g.geo_id) = TRIM(o.geo_id)
      )

    UNION ALL

    SELECT 'CORE', 'orders.geo_id -> geography.geo_id', COUNT(*)
    FROM core.orders o
    WHERE o.geo_id IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM core.geography g
          WHERE g.geo_id = o.geo_id
      )

    UNION ALL

    -- PRODUCTS -> CATEGORIES
    SELECT 'STAGING', 'products.category_id -> categories.category_id', COUNT(*)
    FROM staging.products p
    WHERE NULLIF(TRIM(p.category_id), '') IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM staging.categories c
          WHERE TRIM(c.category_id) = TRIM(p.category_id)
      )

    UNION ALL

    SELECT 'CORE', 'products.category_id -> categories.category_id', COUNT(*)
    FROM core.products p
    WHERE p.category_id IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM core.categories c
          WHERE c.category_id = p.category_id
      )

    UNION ALL

    -- PRODUCTS -> SUPPLIERS
    SELECT 'STAGING', 'products.supplier_id -> suppliers.supplier_id', COUNT(*)
    FROM staging.products p
    WHERE NULLIF(TRIM(p.supplier_id), '') IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM staging.suppliers s
          WHERE TRIM(s.supplier_id) = TRIM(p.supplier_id)
      )

    UNION ALL

    SELECT 'CORE', 'products.supplier_id -> suppliers.supplier_id', COUNT(*)
    FROM core.products p
    WHERE p.supplier_id IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM core.suppliers s
          WHERE s.supplier_id = p.supplier_id
      )

    UNION ALL

    -- ORDER_ITEMS -> ORDERS
    SELECT 'STAGING', 'order_items.order_id -> orders.order_id', COUNT(*)
    FROM staging.order_items oi
    WHERE NULLIF(TRIM(oi.order_id), '') IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM staging.orders o
          WHERE TRIM(o.order_id) = TRIM(oi.order_id)
      )

    UNION ALL

    SELECT 'CORE', 'order_items.order_id -> orders.order_id', COUNT(*)
    FROM core.order_items oi
    WHERE oi.order_id IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM core.orders o
          WHERE o.order_id = oi.order_id
      )

    UNION ALL

    -- ORDER_ITEMS -> PRODUCTS
    SELECT 'STAGING', 'order_items.product_id -> products.product_id', COUNT(*)
    FROM staging.order_items oi
    WHERE NULLIF(TRIM(oi.product_id), '') IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM staging.products p
          WHERE TRIM(p.product_id) = TRIM(oi.product_id)
      )

    UNION ALL

    SELECT 'CORE', 'order_items.product_id -> products.product_id', COUNT(*)
    FROM core.order_items oi
    WHERE oi.product_id IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM core.products p
          WHERE p.product_id = oi.product_id
      )

    UNION ALL

    -- PAYMENTS -> ORDERS
    SELECT 'STAGING', 'payments.order_id -> orders.order_id', COUNT(*)
    FROM staging.payments p
    WHERE NULLIF(TRIM(p.order_id), '') IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM staging.orders o
          WHERE TRIM(o.order_id) = TRIM(p.order_id)
      )

    UNION ALL

    SELECT 'CORE', 'payments.order_id -> orders.order_id', COUNT(*)
    FROM core.payments p
    WHERE p.order_id IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM core.orders o
          WHERE o.order_id = p.order_id
      )

    UNION ALL

    -- SHIPMENTS -> ORDERS
    SELECT 'STAGING', 'shipments.order_id -> orders.order_id', COUNT(*)
    FROM staging.shipments s
    WHERE NULLIF(TRIM(s.order_id), '') IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM staging.orders o
          WHERE TRIM(o.order_id) = TRIM(s.order_id)
      )

    UNION ALL

    SELECT 'CORE', 'shipments.order_id -> orders.order_id', COUNT(*)
    FROM core.shipments s
    WHERE s.order_id IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM core.orders o
          WHERE o.order_id = s.order_id
      )

    UNION ALL

    -- RETURNS -> ORDERS
    SELECT 'STAGING', 'returns.order_id -> orders.order_id', COUNT(*)
    FROM staging.returns r
    WHERE NULLIF(TRIM(r.order_id), '') IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM staging.orders o
          WHERE TRIM(o.order_id) = TRIM(r.order_id)
      )

    UNION ALL

    SELECT 'CORE', 'returns.order_id -> orders.order_id', COUNT(*)
    FROM core.returns r
    WHERE r.order_id IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM core.orders o
          WHERE o.order_id = r.order_id
      )

    UNION ALL

    -- RETURNS -> ORDER_ITEMS
    SELECT 'STAGING', 'returns.order_item_id -> order_items.order_item_id', COUNT(*)
    FROM staging.returns r
    WHERE NULLIF(TRIM(r.order_item_id), '') IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM staging.order_items oi
          WHERE TRIM(oi.order_item_id) = TRIM(r.order_item_id)
      )

    UNION ALL

    SELECT 'CORE', 'returns.order_item_id -> order_items.order_item_id', COUNT(*)
    FROM core.returns r
    WHERE r.order_item_id IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 FROM core.order_items oi
          WHERE oi.order_item_id = r.order_item_id
      )
)

SELECT *
FROM controles
ORDER BY relacion, esquema;

-- =====================================================
-- Conclusión: En CORE no se han detectado referencias huérfanas en ninguna de las relaciones analizadas, garantizando la integridad referencial de las tablas transformadas.
-- =====================================================
-- =====================================================
-- EJERCICIO 7: VALIDEZ DE RANGOS
-- =====================================================

WITH controles AS (

    SELECT 'STAGING' AS esquema, 'products.unit_cost' AS campo,
           COUNT(*) AS registros_invalidos
    FROM staging.products
    WHERE staging.try_to_numeric(unit_cost) < 0

    UNION ALL

    SELECT 'CORE', 'products.unit_cost', COUNT(*)
    FROM core.products
    WHERE unit_cost < 0

    UNION ALL

    SELECT 'STAGING', 'products.list_price', COUNT(*)
    FROM staging.products
    WHERE staging.try_to_numeric(list_price) < 0

    UNION ALL

    SELECT 'CORE', 'products.list_price', COUNT(*)
    FROM core.products
    WHERE list_price < 0

    UNION ALL

    SELECT 'STAGING', 'orders.discount_pct', COUNT(*)
    FROM staging.orders
    WHERE staging.try_to_numeric(discount_pct) < 0
       OR staging.try_to_numeric(discount_pct) > 1

    UNION ALL

    SELECT 'CORE', 'orders.discount_pct', COUNT(*)
    FROM core.orders
    WHERE discount_pct < 0 OR discount_pct > 1

    UNION ALL

    SELECT 'STAGING', 'order_items.quantity', COUNT(*)
    FROM staging.order_items
    WHERE staging.try_to_numeric(quantity) <= 0

    UNION ALL

    SELECT 'CORE', 'order_items.quantity', COUNT(*)
    FROM core.order_items
    WHERE quantity <= 0

    UNION ALL

    SELECT 'STAGING', 'order_items.line_discount_pct', COUNT(*)
    FROM staging.order_items
    WHERE staging.try_to_numeric(line_discount_pct) < 0
       OR staging.try_to_numeric(line_discount_pct) > 1

    UNION ALL

    SELECT 'CORE', 'order_items.line_discount_pct', COUNT(*)
    FROM core.order_items
    WHERE line_discount_pct < 0 OR line_discount_pct > 1

    UNION ALL

    SELECT 'STAGING', 'order_items.unit_price', COUNT(*)
    FROM staging.order_items
    WHERE staging.try_to_numeric(unit_price) < 0

    UNION ALL

    SELECT 'CORE', 'order_items.unit_price', COUNT(*)
    FROM core.order_items
    WHERE unit_price < 0

    UNION ALL

    SELECT 'STAGING', 'order_items.line_total', COUNT(*)
    FROM staging.order_items
    WHERE staging.try_to_numeric(line_total) < 0

    UNION ALL

    SELECT 'CORE', 'order_items.line_total', COUNT(*)
    FROM core.order_items
    WHERE line_total < 0

    UNION ALL

    SELECT 'STAGING', 'orders.shipping_fee', COUNT(*)
    FROM staging.orders
    WHERE staging.try_to_numeric(shipping_fee) < 0

    UNION ALL

    SELECT 'CORE', 'orders.shipping_fee', COUNT(*)
    FROM core.orders
    WHERE shipping_fee < 0

    UNION ALL

    SELECT 'STAGING', 'orders.order_total', COUNT(*)
    FROM staging.orders
    WHERE staging.try_to_numeric(order_total) < 0

    UNION ALL

    SELECT 'CORE', 'orders.order_total', COUNT(*)
    FROM core.orders
    WHERE order_total < 0

    UNION ALL

    SELECT 'STAGING', 'payments.amount', COUNT(*)
    FROM staging.payments
    WHERE staging.try_to_numeric(amount) < 0

    UNION ALL

    SELECT 'CORE', 'payments.amount', COUNT(*)
    FROM core.payments
    WHERE amount < 0

    UNION ALL

    SELECT 'STAGING', 'returns.refund_amount', COUNT(*)
    FROM staging.returns
    WHERE staging.try_to_numeric(refund_amount) < 0

    UNION ALL

    SELECT 'CORE', 'returns.refund_amount', COUNT(*)
    FROM core.returns
    WHERE refund_amount < 0
)

SELECT *
FROM controles
ORDER BY campo, esquema;

-- ==========================================================
-- EJERCICIO 7: VALIDEZ Y RANGOS
-- Comparación STAGING vs CORE
-- ==========================================================

WITH controles AS (

    -- 1. SUPPLIERS: LEAD TIME
    -- Regla del proceso ETL: entre 0 y 100 días.

    SELECT 'STAGING' AS capa, 'suppliers' AS tabla,
           'lead_time_days' AS campo,
           COUNT(*) AS valores_invalidos
    FROM staging.suppliers
    WHERE staging.try_to_numeric(lead_time_days) IS NOT NULL
      AND (
          staging.try_to_numeric(lead_time_days) < 0
          OR staging.try_to_numeric(lead_time_days) > 100
      )

    UNION ALL

    SELECT 'CORE', 'suppliers', 'lead_time_days', COUNT(*)
    FROM core.suppliers
    WHERE lead_time_days < 0 OR lead_time_days > 100

    UNION ALL

    -- 2. SUPPLIERS: RELIABILITY SCORE
    -- Regla ETL: entre 0 y 1.

    SELECT 'STAGING', 'suppliers', 'reliability_score', COUNT(*)
    FROM staging.suppliers
    WHERE staging.try_to_numeric(reliability_score) IS NOT NULL
      AND (
          staging.try_to_numeric(reliability_score) < 0
          OR staging.try_to_numeric(reliability_score) > 1
      )

    UNION ALL

    SELECT 'CORE', 'suppliers', 'reliability_score', COUNT(*)
    FROM core.suppliers
    WHERE reliability_score < 0 OR reliability_score > 1

    UNION ALL

    -- 3. CATEGORIES: TARGET MARGIN
    -- Criterio provisional: porcentaje expresado entre 0 y 1.

    SELECT 'STAGING', 'categories', 'target_margin_pct', COUNT(*)
    FROM staging.categories
    WHERE staging.try_to_numeric(target_margin_pct) IS NOT NULL
      AND (
          staging.try_to_numeric(target_margin_pct) < 0
          OR staging.try_to_numeric(target_margin_pct) > 1
      )

    UNION ALL

    SELECT 'CORE', 'categories', 'target_margin_pct', COUNT(*)
    FROM core.categories
    WHERE target_margin_pct < 0 OR target_margin_pct > 1

    UNION ALL

    -- 4. PRODUCTS: UNIT COST

    SELECT 'STAGING', 'products', 'unit_cost', COUNT(*)
    FROM staging.products
    WHERE staging.try_to_numeric(unit_cost) < 0

    UNION ALL

    SELECT 'CORE', 'products', 'unit_cost', COUNT(*)
    FROM core.products
    WHERE unit_cost < 0

    UNION ALL

    -- 5. PRODUCTS: LIST PRICE

    SELECT 'STAGING', 'products', 'list_price', COUNT(*)
    FROM staging.products
    WHERE staging.try_to_numeric(list_price) < 0

    UNION ALL

    SELECT 'CORE', 'products', 'list_price', COUNT(*)
    FROM core.products
    WHERE list_price < 0

    UNION ALL

    -- 6. PRODUCTS: COSTE SUPERIOR AL PRECIO DE VENTA
    -- Criterio de alerta comercial, no necesariamente error.

    SELECT 'STAGING', 'products', 'unit_cost > list_price', COUNT(*)
    FROM staging.products
    WHERE staging.try_to_numeric(unit_cost) IS NOT NULL
      AND staging.try_to_numeric(list_price) IS NOT NULL
      AND staging.try_to_numeric(unit_cost) >
          staging.try_to_numeric(list_price)

    UNION ALL

    SELECT 'CORE', 'products', 'unit_cost > list_price', COUNT(*)
    FROM core.products
    WHERE unit_cost > list_price

    UNION ALL

    -- 7. ORDERS: DISCOUNT PCT
    -- Regla ETL: entre 0 y 1.

    SELECT 'STAGING', 'orders', 'discount_pct', COUNT(*)
    FROM staging.orders
    WHERE staging.try_to_numeric(discount_pct) IS NOT NULL
      AND (
          staging.try_to_numeric(discount_pct) < 0
          OR staging.try_to_numeric(discount_pct) > 1
      )

    UNION ALL

    SELECT 'CORE', 'orders', 'discount_pct', COUNT(*)
    FROM core.orders
    WHERE discount_pct < 0 OR discount_pct > 1

    UNION ALL

    -- 8. ORDERS: SHIPPING FEE

    SELECT 'STAGING', 'orders', 'shipping_fee', COUNT(*)
    FROM staging.orders
    WHERE staging.try_to_numeric(shipping_fee) < 0

    UNION ALL

    SELECT 'CORE', 'orders', 'shipping_fee', COUNT(*)
    FROM core.orders
    WHERE shipping_fee < 0

    UNION ALL

    -- 9. ORDERS: ORDER TOTAL

    SELECT 'STAGING', 'orders', 'order_total', COUNT(*)
    FROM staging.orders
    WHERE staging.try_to_numeric(order_total) < 0

    UNION ALL

    SELECT 'CORE', 'orders', 'order_total', COUNT(*)
    FROM core.orders
    WHERE order_total < 0

    UNION ALL

    -- 10. ORDER ITEMS: QUANTITY
    -- Cantidades no positivas.

    SELECT 'STAGING', 'order_items', 'quantity', COUNT(*)
    FROM staging.order_items
    WHERE staging.try_to_numeric(quantity) <= 0

    UNION ALL

    SELECT 'CORE', 'order_items', 'quantity', COUNT(*)
    FROM core.order_items
    WHERE quantity <= 0

    UNION ALL

    -- 11. ORDER ITEMS: UNIT PRICE

    SELECT 'STAGING', 'order_items', 'unit_price', COUNT(*)
    FROM staging.order_items
    WHERE staging.try_to_numeric(unit_price) <= 0

    UNION ALL

    SELECT 'CORE', 'order_items', 'unit_price', COUNT(*)
    FROM core.order_items
    WHERE unit_price <= 0

    UNION ALL

    -- 12. ORDER ITEMS: LINE DISCOUNT

    SELECT 'STAGING', 'order_items', 'line_discount_pct', COUNT(*)
    FROM staging.order_items
    WHERE staging.try_to_numeric(line_discount_pct) IS NOT NULL
      AND (
          staging.try_to_numeric(line_discount_pct) < 0
          OR staging.try_to_numeric(line_discount_pct) > 1
      )

    UNION ALL

    SELECT 'CORE', 'order_items', 'line_discount_pct', COUNT(*)
    FROM core.order_items
    WHERE line_discount_pct < 0 OR line_discount_pct > 1

    UNION ALL

    -- 13. ORDER ITEMS: LINE TOTAL

    SELECT 'STAGING', 'order_items', 'line_total', COUNT(*)
    FROM staging.order_items
    WHERE staging.try_to_numeric(line_total) < 0

    UNION ALL

    SELECT 'CORE', 'order_items', 'line_total', COUNT(*)
    FROM core.order_items
    WHERE line_total < 0

    UNION ALL

    -- 14. PAYMENTS: AMOUNT
    -- Separamos negativos y ceros para poder interpretarlos.

    SELECT 'STAGING', 'payments', 'amount <= 0', COUNT(*)
    FROM staging.payments
    WHERE staging.try_to_numeric(amount) <= 0

    UNION ALL

    SELECT 'CORE', 'payments', 'amount <= 0', COUNT(*)
    FROM core.payments
    WHERE amount <= 0

    UNION ALL

    -- 15. RETURNS: REFUND AMOUNT

    SELECT 'STAGING', 'returns', 'refund_amount', COUNT(*)
    FROM staging.returns
    WHERE staging.try_to_numeric(refund_amount) < 0

    UNION ALL

    SELECT 'CORE', 'returns', 'refund_amount', COUNT(*)
    FROM core.returns
    WHERE refund_amount < 0
)

SELECT *
FROM controles
ORDER BY tabla, campo, capa;

-- ===================
-- Con esto comporbamos que los valores que han salido menor o igual a 0 de payments en core son por que son igual a 0 y no pagos negativos.
-- ===================
-- EJERCICIO 7: CALIDAD DEL DATO
-- Control: separar pagos con importe cero y negativo en CORE

SELECT
    CASE
        WHEN amount = 0 THEN 'Importe igual a 0'
        WHEN amount < 0 THEN 'Importe negativo'
    END AS tipo_incidencia,
    COUNT(*) AS numero_pagos
FROM core.payments
WHERE amount <= 0
GROUP BY
    CASE
        WHEN amount = 0 THEN 'Importe igual a 0'
        WHEN amount < 0 THEN 'Importe negativo'
    END
ORDER BY tipo_incidencia;

-- =====================================================
-- Conclusión: En staging se detectan incidencias que son corregidas al pasar a core
-- =====================================================

-- =========================================================
-- EJERCICIO 7: CALIDAD DEL DATO
-- CONTROL: VALORES EXTREMOS (OUTLIERS)
-- Comparación entre STAGING y CORE
-- =========================================================

WITH datos AS (

    -- ========================
    -- STAGING
    -- ========================

    SELECT 'STAGING' AS capa, 'orders' AS tabla,
           'order_total' AS campo,
           staging.try_to_numeric(order_total) AS valor
    FROM staging.orders

    UNION ALL

    SELECT 'STAGING', 'orders', 'shipping_fee',
           staging.try_to_numeric(shipping_fee)
    FROM staging.orders

    UNION ALL

    SELECT 'STAGING', 'order_items', 'quantity',
           staging.try_to_numeric(quantity)
    FROM staging.order_items

    UNION ALL

    SELECT 'STAGING', 'order_items', 'unit_price',
           staging.try_to_numeric(unit_price)
    FROM staging.order_items

    UNION ALL

    SELECT 'STAGING', 'payments', 'amount',
           staging.try_to_numeric(amount)
    FROM staging.payments

    UNION ALL

    SELECT 'STAGING', 'returns', 'refund_amount',
           staging.try_to_numeric(refund_amount)
    FROM staging.returns

    UNION ALL

    SELECT 'STAGING', 'products', 'unit_cost',
           staging.try_to_numeric(unit_cost)
    FROM staging.products

    UNION ALL

    SELECT 'STAGING', 'products', 'list_price',
           staging.try_to_numeric(list_price)
    FROM staging.products

    UNION ALL

    SELECT 'STAGING', 'suppliers', 'lead_time_days',
           staging.try_to_numeric(lead_time_days)
    FROM staging.suppliers

    -- ========================
    -- CORE
    -- ========================

    UNION ALL

    SELECT 'CORE', 'orders', 'order_total',
           order_total::numeric
    FROM core.orders

    UNION ALL

    SELECT 'CORE', 'orders', 'shipping_fee',
           shipping_fee::numeric
    FROM core.orders

    UNION ALL

    SELECT 'CORE', 'order_items', 'quantity',
           quantity::numeric
    FROM core.order_items

    UNION ALL

    SELECT 'CORE', 'order_items', 'unit_price',
           unit_price::numeric
    FROM core.order_items

    UNION ALL

    SELECT 'CORE', 'payments', 'amount',
           amount::numeric
    FROM core.payments

    UNION ALL

    SELECT 'CORE', 'returns', 'refund_amount',
           refund_amount::numeric
    FROM core.returns

    UNION ALL

    SELECT 'CORE', 'products', 'unit_cost',
           unit_cost::numeric
    FROM core.products

    UNION ALL

    SELECT 'CORE', 'products', 'list_price',
           list_price::numeric
    FROM core.products

    UNION ALL

    SELECT 'CORE', 'suppliers', 'lead_time_days',
           lead_time_days::numeric
    FROM core.suppliers
)

-- ========================
-- ESTADÍSTICAS
-- ========================

SELECT
    capa,
    tabla,
    campo,

    COUNT(valor) AS registros_analizados,

    ROUND(MIN(valor), 2) AS valor_minimo,

    ROUND(MAX(valor), 2) AS valor_maximo,

    ROUND(AVG(valor), 2) AS media,

    ROUND(
        (PERCENTILE_CONT(0.50)
         WITHIN GROUP (ORDER BY valor::double precision))::numeric,
        2
    ) AS mediana,

    ROUND(
        (PERCENTILE_CONT(0.95)
         WITHIN GROUP (ORDER BY valor::double precision))::numeric,
        2
    ) AS percentil_95,

    ROUND(
        (PERCENTILE_CONT(0.99)
         WITHIN GROUP (ORDER BY valor::double precision))::numeric,
        2
    ) AS percentil_99

FROM datos
WHERE valor IS NOT NULL

GROUP BY capa, tabla, campo

ORDER BY tabla, campo, capa;

-- ==============================
-- Conclusión: En CORE se observan distribuciones generalmente razonables, aunque existen algunos valores extremos en importes de pedidos, pagos y devoluciones que conviene investigar. La diferencia entre los máximos y los percentiles 99 indica que hay registros poco habituales que podrían influir en determinados análisis, especialmente en los promedios de ventas, pagos y devoluciones. Por ello, se conservarán mientras no exista evidencia de que sean incorrectos, teniendo en cuenta su posible impacto en los indicadores.
-- ==============================


-- =========================================================
-- EJERCICIO 7: AUDITORÍA DE CALIDAD
-- Análisis de coherencia temporal de las operaciones
-- Capa analizada: CORE
-- =========================================================

WITH incidencias_temporales AS (

    -- Pedidos registrados con fecha posterior a hoy
    SELECT
        'Pedido' AS entidad,
        o.order_id AS identificador,
        'Fecha de pedido posterior a la actual' AS motivo
    FROM core.orders o
    WHERE o.order_date > CURRENT_DATE

    UNION ALL

    -- Pagos cuya fecha no respeta la secuencia del pedido
    SELECT
        'Pago',
        p.payment_id,
        'Pago registrado antes de realizar el pedido'
    FROM core.payments p
    JOIN core.orders o
        ON o.order_id = p.order_id
    WHERE p.payment_date < o.order_date

    UNION ALL

    -- Envíos anteriores a la fecha de compra
    SELECT
        'Envío',
        sh.shipment_id,
        'Envío fechado antes del pedido'
    FROM core.shipments sh
    JOIN core.orders o
        ON o.order_id = sh.order_id
    WHERE sh.shipped_date < o.order_date

    UNION ALL

    -- Secuencia incorrecta entre envío y entrega
    SELECT
        'Envío',
        sh.shipment_id,
        'La entrega figura antes de la salida del envío'
    FROM core.shipments sh
    WHERE sh.delivered_date < sh.shipped_date
      AND sh.delivered_date IS NOT NULL
      AND sh.shipped_date IS NOT NULL

    UNION ALL

    -- Entregas sin constancia de salida
    SELECT
        'Envío',
        sh.shipment_id,
        'Existe fecha de entrega pero falta la de envío'
    FROM core.shipments sh
    WHERE sh.delivered_date IS NOT NULL
      AND sh.shipped_date IS NULL

    UNION ALL

    -- Devoluciones anteriores a la compra
    SELECT
        'Devolución',
        r.return_id,
        'Devolución registrada antes del pedido'
    FROM core.returns r
    JOIN core.orders o
        ON o.order_id = r.order_id
    WHERE r.return_date < o.order_date

    UNION ALL

    -- Devoluciones fechadas antes de la entrega
    SELECT
        'Devolución',
        r.return_id,
        'Devolución anterior a la fecha de entrega'
    FROM core.returns r
    JOIN core.shipments sh
        ON sh.order_id = r.order_id
    WHERE r.return_date < sh.delivered_date
      AND sh.delivered_date IS NOT NULL

    UNION ALL

    -- Compras anteriores al alta del cliente
    SELECT
        'Cliente',
        o.order_id,
        'Compra anterior a la fecha de registro del cliente'
    FROM core.orders o
    JOIN core.customers c
        ON c.customer_id = o.customer_id
    WHERE o.order_date < c.registration_date
)

-- Resumen de incidencias por tipo
SELECT
    entidad,
    motivo,
    COUNT(*) AS total_incidencias,
    COUNT(DISTINCT identificador) AS registros_unicos
FROM incidencias_temporales
GROUP BY entidad, motivo
ORDER BY total_incidencias DESC, entidad;

--=====================
-- encontramos algunas anomalias:
--Se han detectado pedidos anteriores al registro de sus clientes, posiblemente debido a compras como invitado o a actualizaciones posteriores de sus datos.
--También aparecen devoluciones anteriores a la entrega, que podrían deberse a errores de registro o asociaciones incorrectas con los envíos.
--Además, existen entregas sin fecha de envío, lo que refleja posibles deficiencias en el seguimiento logístico.
--Se propone conservar estos registros, documentar las incidencias y tenerlas en cuenta en futuros análisis.
--=====================


-- =========================================================
-- EJERCICIO 7: CALIDAD DEL DATO
-- CONTROL: FORMATOS Y NORMALIZACIÓN DE TEXTOS
-- CAPA ANALIZADA: CORE
-- =========================================================

WITH valores_texto AS (

    SELECT 'geography' AS tabla, 'country_name' AS campo,
           country_name AS valor
    FROM core.geography

    UNION ALL
    SELECT 'geography', 'region_name', region_name
    FROM core.geography

    UNION ALL
    SELECT 'geography', 'city_name', city_name
    FROM core.geography

    UNION ALL
    SELECT 'customers', 'first_name', first_name
    FROM core.customers

    UNION ALL
    SELECT 'customers', 'last_name', last_name
    FROM core.customers

    UNION ALL
    SELECT 'customers', 'email', email
    FROM core.customers

    UNION ALL
    SELECT 'customers', 'customer_segment', customer_segment
    FROM core.customers

    UNION ALL
    SELECT 'customers', 'preferred_channel', preferred_channel
    FROM core.customers

    UNION ALL
    SELECT 'suppliers', 'supplier_name', supplier_name
    FROM core.suppliers

    UNION ALL
    SELECT 'suppliers', 'country_code', country_code
    FROM core.suppliers

    UNION ALL
    SELECT 'suppliers', 'contact_email', contact_email
    FROM core.suppliers

    UNION ALL
    SELECT 'categories', 'category_name', category_name
    FROM core.categories

    UNION ALL
    SELECT 'products', 'product_name', product_name
    FROM core.products

    UNION ALL
    SELECT 'products', 'sku', sku
    FROM core.products

    UNION ALL
    SELECT 'orders', 'order_status', order_status
    FROM core.orders

    UNION ALL
    SELECT 'orders', 'channel', channel
    FROM core.orders

    UNION ALL
    SELECT 'payments', 'payment_method', payment_method
    FROM core.payments

    UNION ALL
    SELECT 'payments', 'payment_status', payment_status
    FROM core.payments

    UNION ALL
    SELECT 'payments', 'currency', currency
    FROM core.payments

    UNION ALL
    SELECT 'shipments', 'carrier', carrier
    FROM core.shipments

    UNION ALL
    SELECT 'shipments', 'shipment_status', shipment_status
    FROM core.shipments

    UNION ALL
    SELECT 'shipments', 'tracking_code', tracking_code
    FROM core.shipments

    UNION ALL
    SELECT 'returns', 'return_reason', return_reason
    FROM core.returns

    UNION ALL
    SELECT 'returns', 'return_status', return_status
    FROM core.returns
),

-- Identificación de espacios al principio o al final
espacios AS (
    SELECT
        tabla,
        campo,
        COUNT(*) FILTER (
            WHERE valor <> TRIM(valor)
        ) AS valores_con_espacios
    FROM valores_texto
    WHERE valor IS NOT NULL
    GROUP BY tabla, campo
),

-- Identificación de variantes de escritura
variantes AS (
    SELECT
        tabla,
        campo,
        COUNT(*) AS grupos_con_variantes
    FROM (
        SELECT
            tabla,
            campo,
            LOWER(TRIM(valor)) AS valor_normalizado
        FROM valores_texto
        WHERE valor IS NOT NULL
        GROUP BY tabla, campo, LOWER(TRIM(valor))
        HAVING COUNT(DISTINCT valor) > 1
    ) grupos
    GROUP BY tabla, campo
)

-- Resultado conjunto
SELECT
    e.tabla,
    e.campo,
    e.valores_con_espacios,
    COALESCE(v.grupos_con_variantes, 0)
        AS grupos_con_variantes
FROM espacios e
LEFT JOIN variantes v
    ON e.tabla = v.tabla
   AND e.campo = v.campo
ORDER BY e.tabla, e.campo;

--=====================================
-- No se han detectado incidencias
-- ====================================
