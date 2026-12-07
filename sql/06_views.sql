-- Archivo: sql/06_views.sql
-- Objetivo:
--   Crear vistas reutilizables en el esquema analytics a partir de las tablas
--   limpias de core para el análisis (08_eda_insights.sql) y el dashboard.
--   Las vistas no duplican ni reemplazan a core, solo consultan y ordenan
--   la información para responder preguntas de negocio claras.
-- Dependencias:
--   03_create_core_tables.sql, 04_constraints_indexes.sql y 05_transform_load.sql.
-- Entradas:
--   Tablas limpias y tipadas de core.* (pedidos, líneas, clientes, productos,
--   categorías, proveedores, geografía, pagos, envíos y devoluciones).
-- Salidas:
--   2 vistas de detalle (grano fino) y 6 vistas agregadas en analytics.
-- Autoría / equipo:
--   Grupo KPMGeez — [Pablo Sepúlveda, Mohammed Ghaith, Meysem Bentahar, Andres Guerrero, Martín Larrea]
--   Repositorio: https://github.com/Andresguerrerooca/FTDS-grupo-KPMGeez

-- Borramos primero las vistas agregadas y los nombres anteriores (tanto en
-- español como los que probamos antes en inglés) con CASCADE para dejar el
-- esquema analytics limpio antes de recrear todo.
-- 1. VISTAS DE GRANO FINO (DETALLE POR LÍNEA Y POR PEDIDO)

-- Qué crea esta vista: una fila por cada línea de pedido (order_item_id) uniendo el pedido, cliente, zona de destino, producto, categoría (y categoría padre),
-- proveedor, ruta origen -> destino, envío y devolución si la hubo.
-- Propósito: ver qué se vende, quién compra, desde qué zonas piden, qué rutas se mueven y dónde se concentran las devoluciones o márgenes por artículo.
CREATE OR REPLACE VIEW analytics.v_detalle_lineas_pedido AS
SELECT
    oi.order_item_id,
    oi.order_id,
    o.order_date,
    DATE_TRUNC('month', o.order_date)::DATE AS order_month,
    EXTRACT(MONTH FROM o.order_date)::INT AS order_month_num,
    EXTRACT(YEAR FROM o.order_date)::INT AS order_year,
    o.order_status,
    o.channel,
    -- Datos del cliente
    o.customer_id,
    c.customer_segment,
    c.is_active AS customer_is_active,
    -- Ubicación de destino del pedido
    o.geo_id,
    g.country_code AS order_country_code,
    g.country_name AS order_country_name,
    g.region_code AS order_region_code,
    g.region_name AS order_region_name,
    g.city_name AS order_city_name,
    g.is_island,
    -- Producto y categoría
    oi.product_id,
    p.sku,
    p.product_name,
    p.is_active AS product_is_active,
    p.category_id,
    cat.category_name,
    COALESCE(pcat.category_name, cat.category_name) AS parent_category_name,
    cat.target_margin_pct,
    -- Proveedor y recorrido entre país de origen y destino
    p.supplier_id,
    sup.supplier_name,
    sup.country_code AS supplier_country_code,
    sup.lead_time_days AS supplier_lead_time_days,
    sup.reliability_score AS supplier_reliability_score,
    (sup.country_code || ' -> ' || g.country_code) AS country_route,
    (sup.country_code || ' -> ' || g.region_name) AS route_to_region,
    -- Cantidades, precios, envío y márgenes de la línea
    oi.quantity,
    p.unit_cost,
    p.list_price,
    oi.unit_price,
    oi.line_discount_pct,
    o.discount_pct AS order_discount_pct,
    o.shipping_fee,
    oi.line_total AS gross_line_revenue,
    ROUND(oi.line_total * (1 - o.discount_pct), 2) AS net_line_revenue,
    ROUND(oi.quantity * p.unit_cost, 2) AS line_cost,
    ROUND((oi.line_total * (1 - o.discount_pct)) - (oi.quantity * p.unit_cost), 2) AS line_gross_margin,
    -- Seguimiento del envío
    sh.shipment_id,
    sh.carrier,
    sh.shipment_status,
    sh.shipped_date,
    sh.delivered_date,
    CASE
        WHEN sh.shipped_date IS NOT NULL THEN (sh.shipped_date - o.order_date)
        ELSE NULL
    END AS handling_days,
    CASE
        WHEN sh.delivered_date IS NOT NULL AND sh.shipped_date IS NOT NULL
            THEN (sh.delivered_date - sh.shipped_date)
        ELSE NULL
    END AS transit_days,
    CASE
        WHEN sh.delivered_date IS NOT NULL THEN (sh.delivered_date - o.order_date)
        ELSE NULL
    END AS total_delivery_days,
    -- Devoluciones y margen neto tras reembolsos confirmados
    r.return_id,
    r.return_date,
    r.return_reason,
    r.return_status,
    COALESCE(r.refund_amount, 0.00) AS refund_amount,
    CASE
        WHEN r.return_id IS NOT NULL AND r.return_status IN ('approved', 'refunded')
            THEN COALESCE(r.refund_amount, 0.00)
        ELSE 0.00
    END AS confirmed_refund_amount,
    (r.return_id IS NOT NULL AND r.return_status IN ('approved', 'refunded')) AS is_confirmed_return,
    ROUND(
        ((oi.line_total * (1 - o.discount_pct)) - (oi.quantity * p.unit_cost)) -
        CASE
            WHEN r.return_id IS NOT NULL AND r.return_status IN ('approved', 'refunded')
                THEN COALESCE(r.refund_amount, 0.00)
            ELSE 0.00
        END,
        2
    ) AS net_line_margin_after_returns
FROM core.order_items oi
INNER JOIN core.orders o
    ON o.order_id = oi.order_id
INNER JOIN core.customers c
    ON c.customer_id = o.customer_id
INNER JOIN core.geography g
    ON g.geo_id = o.geo_id
INNER JOIN core.products p
    ON p.product_id = oi.product_id
INNER JOIN core.categories cat
    ON cat.category_id = p.category_id
LEFT JOIN core.categories pcat
    ON pcat.category_id = cat.parent_category_id
INNER JOIN core.suppliers sup
    ON sup.supplier_id = p.supplier_id
LEFT JOIN core.shipments sh
    ON sh.order_id = o.order_id
LEFT JOIN core.returns r
    ON r.order_item_id = oi.order_item_id;

COMMENT ON VIEW analytics.v_detalle_lineas_pedido IS
'Detalle por línea de pedido con cliente, ubicación, producto, categoría, proveedor, ruta, envío, devoluciones y margen.';


-- Qué crea esta vista: una fila por cada pedido (order_id) resumiendo sus líneas, descuentos (de línea y del pedido), coste de envío (shipping_fee),
-- total del pedido, coste de productos, reembolsos confirmados, tiempos de entrega y comportamiento de pago (método, estado y días hasta el cobro).
-- Propósito: analizar el lado financiero de cada orden, ver cómo descuentos, envíos y devoluciones afectan al margen y revisar cómo se cobran los pedidos.
CREATE OR REPLACE VIEW analytics.v_detalle_financiero_pedidos AS
WITH line_agg AS (
    SELECT
        oi.order_id,
        COUNT(*) AS line_items_count,
        SUM(oi.quantity) AS total_units,
        ROUND(SUM(oi.quantity * oi.unit_price), 2) AS catalog_lines_amount,
        ROUND(SUM(oi.line_total), 2) AS net_line_items_amount,
        ROUND(SUM(oi.quantity * p.unit_cost), 2) AS total_cogs
    FROM core.order_items oi
    INNER JOIN core.products p
        ON p.product_id = oi.product_id
    GROUP BY oi.order_id
),
payment_agg AS (
    SELECT
        p.order_id,
        COUNT(*) AS payment_records_count,
        MAX(p.payment_method) FILTER (WHERE p.payment_status = 'completed') AS completed_payment_method,
        COALESCE(MAX(p.payment_method), 'none') AS primary_payment_method,
        COALESCE(MAX(p.payment_status), 'none') AS primary_payment_status,
        MIN(p.payment_date) AS first_payment_date,
        MAX(p.payment_date) AS last_payment_date,
        COALESCE(SUM(p.amount) FILTER (WHERE p.payment_status = 'completed'), 0.00) AS completed_paid_amount,
        COALESCE(SUM(p.amount) FILTER (WHERE p.payment_status = 'pending'), 0.00) AS pending_payment_amount,
        COALESCE(SUM(p.amount) FILTER (WHERE p.payment_status = 'failed'), 0.00) AS failed_payment_amount,
        COALESCE(SUM(p.amount) FILTER (WHERE p.payment_status = 'refunded'), 0.00) AS refunded_payment_amount,
        BOOL_OR(p.payment_status = 'failed') AS has_failed_payment
    FROM core.payments p
    GROUP BY p.order_id
),
return_agg AS (
    SELECT
        r.order_id,
        COUNT(*) AS return_records_count,
        COUNT(*) FILTER (WHERE r.return_status IN ('approved', 'refunded')) AS confirmed_return_lines,
        COALESCE(SUM(r.refund_amount), 0.00) AS gross_refund_amount,
        COALESCE(SUM(r.refund_amount) FILTER (WHERE r.return_status IN ('approved', 'refunded')), 0.00) AS confirmed_refund_amount
    FROM core.returns r
    GROUP BY r.order_id
)
SELECT
    o.order_id,
    o.order_date,
    DATE_TRUNC('month', o.order_date)::DATE AS order_month,
    o.order_status,
    o.channel,
    o.customer_id,
    c.customer_segment,
    o.geo_id,
    g.country_code AS order_country_code,
    g.country_name AS order_country_name,
    g.region_name AS order_region_name,
    g.city_name AS order_city_name,
    g.is_island,
    -- Importes y descuentos
    COALESCE(la.line_items_count, 0) AS line_items_count,
    COALESCE(la.total_units, 0) AS total_units,
    COALESCE(la.catalog_lines_amount, 0.00) AS catalog_lines_amount,
    COALESCE(la.net_line_items_amount, 0.00) AS net_line_items_amount,
    ROUND(GREATEST(0, COALESCE(la.catalog_lines_amount, 0.00) - COALESCE(la.net_line_items_amount, 0.00)), 2) AS line_discounts_amount,
    o.discount_pct AS order_discount_pct,
    ROUND(COALESCE(la.net_line_items_amount, 0.00) * o.discount_pct, 2) AS order_level_discount_amount,
    ROUND(COALESCE(la.net_line_items_amount, 0.00) * (1 - o.discount_pct), 2) AS net_product_revenue_after_discounts,
    o.shipping_fee,
    o.order_total,
    COALESCE(la.total_cogs, 0.00) AS total_cogs,
    COALESCE(ra.confirmed_refund_amount, 0.00) AS confirmed_refund_amount,
    -- Márgenes antes y después de devoluciones confirmadas
    ROUND(
        ROUND(COALESCE(la.net_line_items_amount, 0.00) * (1 - o.discount_pct), 2)
        - COALESCE(la.total_cogs, 0.00),
        2
    ) AS product_gross_margin,
    ROUND(
        ROUND(COALESCE(la.net_line_items_amount, 0.00) * (1 - o.discount_pct), 2)
        - COALESCE(la.total_cogs, 0.00)
        - COALESCE(ra.confirmed_refund_amount, 0.00),
        2
    ) AS net_margin_after_returns,
    -- Pagos y tiempos de cobro
    COALESCE(pa.payment_records_count, 0) AS payment_records_count,
    pa.completed_payment_method,
    pa.primary_payment_method,
    pa.primary_payment_status,
    pa.first_payment_date,
    pa.last_payment_date,
    CASE
        WHEN pa.first_payment_date IS NOT NULL
            THEN (pa.first_payment_date - o.order_date)
        ELSE NULL
    END AS days_order_to_first_payment,
    COALESCE(pa.completed_paid_amount, 0.00) AS completed_paid_amount,
    COALESCE(pa.pending_payment_amount, 0.00) AS pending_payment_amount,
    COALESCE(pa.failed_payment_amount, 0.00) AS failed_payment_amount,
    COALESCE(pa.refunded_payment_amount, 0.00) AS refunded_payment_amount,
    COALESCE(pa.has_failed_payment, FALSE) AS has_failed_payment,
    -- Logística del envío
    sh.shipment_id,
    sh.carrier,
    sh.shipment_status,
    sh.shipped_date,
    sh.delivered_date,
    CASE
        WHEN sh.shipped_date IS NOT NULL THEN (sh.shipped_date - o.order_date)
        ELSE NULL
    END AS handling_days,
    CASE
        WHEN sh.delivered_date IS NOT NULL AND sh.shipped_date IS NOT NULL
            THEN (sh.delivered_date - sh.shipped_date)
        ELSE NULL
    END AS transit_days,
    CASE
        WHEN sh.delivered_date IS NOT NULL THEN (sh.delivered_date - o.order_date)
        ELSE NULL
    END AS total_delivery_days,
    COALESCE(ra.return_records_count, 0) AS return_records_count,
    COALESCE(ra.confirmed_return_lines, 0) AS confirmed_return_lines
FROM core.orders o
INNER JOIN core.customers c
    ON c.customer_id = o.customer_id
INNER JOIN core.geography g
    ON g.geo_id = o.geo_id
LEFT JOIN line_agg la
    ON la.order_id = o.order_id
LEFT JOIN payment_agg pa
    ON pa.order_id = o.order_id
LEFT JOIN return_agg ra
    ON ra.order_id = o.order_id
LEFT JOIN core.shipments sh
    ON sh.order_id = o.order_id;

COMMENT ON VIEW analytics.v_detalle_financiero_pedidos IS
'Detalle financiero y operativo por pedido con descuentos, envío, COGS, márgenes, devoluciones, pagos y tiempos de entrega.';


-- 2. VISTAS AGREGADAS (RESÚMENES PARA ANÁLISIS Y DASHBOARD)


-- Qué crea esta vista: un resumen por año, mes, país, región, insularidad y categoría con pedidos activos, unidades vendidas, ingresos netos y devoluciones.
-- Propósito: detectar estacionalidad (qué se pide más según época del año, zona/islas y categoría, por ejemplo productos de verano o invierno).
CREATE OR REPLACE VIEW analytics.v_estacionalidad_pedidos_categorias AS
SELECT
    order_year,
    order_month_num,
    order_month,
    order_country_name,
    order_region_name,
    is_island,
    parent_category_name,
    category_name,
    COUNT(DISTINCT order_id) FILTER (WHERE order_status <> 'cancelled') AS active_orders_count,
    COUNT(*) FILTER (WHERE order_status <> 'cancelled') AS active_lines_count,
    COALESCE(SUM(quantity) FILTER (WHERE order_status <> 'cancelled'), 0) AS units_sold,
    COALESCE(SUM(net_line_revenue) FILTER (WHERE order_status <> 'cancelled'), 0.00) AS net_revenue,
    COUNT(*) FILTER (WHERE is_confirmed_return) AS returned_lines_count,
    COALESCE(SUM(confirmed_refund_amount), 0.00) AS confirmed_refund_amount
FROM analytics.v_detalle_lineas_pedido
GROUP BY
    order_year,
    order_month_num,
    order_month,
    order_country_name,
    order_region_name,
    is_island,
    parent_category_name,
    category_name
ORDER BY
    order_month,
    net_revenue DESC;

COMMENT ON VIEW analytics.v_estacionalidad_pedidos_categorias IS
'Estacionalidad mensual por zona, insularidad y categoría para ver picos de demanda y devoluciones.';


-- Qué crea esta vista: un resumen por producto (con su categoría, proveedor y si está activo) mostrando unidades vendidas, facturación neta, margen neto
-- tras devoluciones, porcentaje de margen real y tasa de devolución.
-- Propósito: identificar qué productos dejan buen margen y cuáles "estorban" (bajo margen, poca rotación o muchas devoluciones).
CREATE OR REPLACE VIEW analytics.v_rendimiento_margen_productos AS
SELECT
    product_id,
    sku,
    product_name,
    category_name,
    parent_category_name,
    supplier_id,
    supplier_name,
    product_is_active,
    MAX(unit_cost) AS unit_cost,
    MAX(list_price) AS list_price,
    MAX(target_margin_pct) AS target_margin_pct,
    COUNT(DISTINCT order_id) FILTER (WHERE order_status <> 'cancelled') AS orders_count,
    COALESCE(SUM(quantity) FILTER (WHERE order_status <> 'cancelled'), 0) AS units_sold,
    COALESCE(SUM(net_line_revenue) FILTER (WHERE order_status <> 'cancelled'), 0.00) AS net_revenue,
    COALESCE(SUM(line_cost) FILTER (WHERE order_status <> 'cancelled'), 0.00) AS total_cost,
    COALESCE(SUM(net_line_margin_after_returns) FILTER (WHERE order_status <> 'cancelled'), 0.00) AS net_margin_after_returns,
    ROUND(
        COALESCE(SUM(net_line_margin_after_returns) FILTER (WHERE order_status <> 'cancelled'), 0.00)
        / NULLIF(SUM(net_line_revenue) FILTER (WHERE order_status <> 'cancelled'), 0),
        4
    ) AS realized_net_margin_pct,
    COUNT(*) FILTER (WHERE is_confirmed_return) AS confirmed_return_lines,
    COALESCE(SUM(confirmed_refund_amount), 0.00) AS confirmed_refund_amount,
    ROUND(
        COUNT(*) FILTER (WHERE is_confirmed_return)::NUMERIC
        / NULLIF(COUNT(*) FILTER (WHERE order_status <> 'cancelled'), 0),
        4
    ) AS line_return_rate
FROM analytics.v_detalle_lineas_pedido
GROUP BY
    product_id,
    sku,
    product_name,
    category_name,
    parent_category_name,
    supplier_id,
    supplier_name,
    product_is_active
ORDER BY
    net_margin_after_returns DESC;

COMMENT ON VIEW analytics.v_rendimiento_margen_productos IS
'Rendimiento por producto para distinguir los que aportan margen de los que dejan poco margen o se devuelven mucho.';


-- Qué crea esta vista: un resumen por repartidor (carrier), ruta (país del proveedor y zona/insularidad del pedido) con pedidos entregados, retrasados
-- o devueltos al remitente, días medios de preparación/tránsito/entrega y tarifa media de envío.
-- Propósito: ver qué repartidores cumplen y cuáles tienen que mejorar, y si los tiempos o fallos vienen por distancia, insularidad o precio del envío.
CREATE OR REPLACE VIEW analytics.v_eficiencia_repartidores_envios AS
WITH order_carrier_base AS (
    SELECT DISTINCT
        order_id,
        order_status,
        COALESCE(carrier, 'sin_envio') AS carrier,
        supplier_country_code,
        order_country_name,
        order_region_name,
        is_island,
        shipment_id,
        shipment_status,
        handling_days,
        transit_days,
        total_delivery_days,
        shipping_fee,
        supplier_lead_time_days,
        supplier_reliability_score
    FROM analytics.v_detalle_lineas_pedido
)
SELECT
    carrier,
    supplier_country_code,
    order_country_name,
    order_region_name,
    is_island,
    COUNT(DISTINCT order_id) FILTER (WHERE order_status <> 'cancelled') AS active_orders_count,
    COUNT(DISTINCT order_id) FILTER (WHERE shipment_status = 'delivered') AS delivered_orders_count,
    COUNT(DISTINCT order_id) FILTER (WHERE shipment_status = 'delayed') AS delayed_orders_count,
    COUNT(DISTINCT order_id) FILTER (WHERE shipment_status = 'returned_to_sender') AS returned_to_sender_count,
    ROUND(
        COUNT(DISTINCT order_id) FILTER (WHERE shipment_status = 'delivered')::NUMERIC
        / NULLIF(COUNT(DISTINCT order_id) FILTER (WHERE shipment_id IS NOT NULL), 0),
        4
    ) AS delivered_rate,
    ROUND(AVG(handling_days) FILTER (WHERE order_status <> 'cancelled'), 2) AS avg_handling_days,
    ROUND(AVG(transit_days) FILTER (WHERE order_status <> 'cancelled'), 2) AS avg_transit_days,
    ROUND(AVG(total_delivery_days) FILTER (WHERE order_status <> 'cancelled'), 2) AS avg_total_delivery_days,
    ROUND(AVG(shipping_fee) FILTER (WHERE order_status <> 'cancelled'), 2) AS avg_shipping_fee,
    MAX(supplier_lead_time_days) AS supplier_lead_time_days,
    ROUND(AVG(supplier_reliability_score), 4) AS avg_supplier_reliability_score
FROM order_carrier_base
GROUP BY
    carrier,
    supplier_country_code,
    order_country_name,
    order_region_name,
    is_island
ORDER BY
    active_orders_count DESC;

COMMENT ON VIEW analytics.v_eficiencia_repartidores_envios IS
'Comparativa de repartidores y rutas según entregas, retrasos, tiempos, insularidad y tarifa de envío.';


-- Qué crea esta vista: un resumen por método y estado de pago, segmento de cliente y canal con importes cobrados, pendientes, fallidos o reembolsados,
-- días medios entre pedido y pago y margen neto medio por pedido.
-- Propósito: evaluar liquidez, qué métodos tardan menos en pagarse o fallan menos, y si el margen permite dar facilidades o incentivar pagos rápidos.
CREATE OR REPLACE VIEW analytics.v_liquidez_metodos_pago AS
SELECT
    primary_payment_method AS payment_method,
    primary_payment_status AS payment_status,
    customer_segment,
    channel,
    COUNT(*) FILTER (WHERE order_status <> 'cancelled') AS active_orders_count,
    COALESCE(SUM(order_total) FILTER (WHERE order_status <> 'cancelled'), 0.00) AS total_order_value,
    COALESCE(SUM(completed_paid_amount) FILTER (WHERE order_status <> 'cancelled'), 0.00) AS completed_paid_amount,
    COALESCE(SUM(pending_payment_amount) FILTER (WHERE order_status <> 'cancelled'), 0.00) AS pending_payment_amount,
    COALESCE(SUM(failed_payment_amount), 0.00) AS failed_payment_amount,
    COALESCE(SUM(refunded_payment_amount), 0.00) AS refunded_payment_amount,
    ROUND(AVG(order_total) FILTER (WHERE order_status <> 'cancelled'), 2) AS avg_order_value,
    ROUND(AVG(days_order_to_first_payment) FILTER (WHERE order_status <> 'cancelled'), 2) AS avg_days_order_to_payment,
    ROUND(AVG(net_margin_after_returns) FILTER (WHERE order_status <> 'cancelled'), 2) AS avg_net_margin_per_order
FROM analytics.v_detalle_financiero_pedidos
GROUP BY
    primary_payment_method,
    primary_payment_status,
    customer_segment,
    channel
ORDER BY
    completed_paid_amount DESC;

COMMENT ON VIEW analytics.v_liquidez_metodos_pago IS
'Comportamiento de métodos y estados de pago, tiempos de cobro y margen para analizar liquidez y facilidades.';


-- Qué crea esta vista: un resumen por cliente (con su segmento, canal y zona) mostrando número de pedidos activos, unidades compradas, gasto neto,
-- ticket medio, margen neto aportado y devoluciones confirmadas.
-- Propósito: detectar clientes que compran mucho o por volumen (por ejemplo, posibles tiendas o cuentas recurrentes) a los que convenga hacer acuerdos.
CREATE OR REPLACE VIEW analytics.v_clientes_volumen_acuerdos AS
SELECT
    customer_id,
    customer_segment,
    channel AS last_or_main_channel,
    order_country_name,
    order_region_name,
    is_island,
    COUNT(*) FILTER (WHERE order_status <> 'cancelled') AS active_orders_count,
    COALESCE(SUM(total_units) FILTER (WHERE order_status <> 'cancelled'), 0) AS total_units_bought,
    COALESCE(SUM(net_product_revenue_after_discounts) FILTER (WHERE order_status <> 'cancelled'), 0.00) AS net_product_spend,
    COALESCE(SUM(order_total) FILTER (WHERE order_status <> 'cancelled'), 0.00) AS gross_order_spend,
    ROUND(AVG(order_total) FILTER (WHERE order_status <> 'cancelled'), 2) AS avg_order_value,
    COALESCE(SUM(net_margin_after_returns) FILTER (WHERE order_status <> 'cancelled'), 0.00) AS total_net_margin_contributed,
    COALESCE(SUM(confirmed_refund_amount), 0.00) AS total_confirmed_refunds
FROM analytics.v_detalle_financiero_pedidos
GROUP BY
    customer_id,
    customer_segment,
    channel,
    order_country_name,
    order_region_name,
    is_island
HAVING COUNT(*) FILTER (WHERE order_status <> 'cancelled') > 0
ORDER BY
    net_product_spend DESC,
    total_units_bought DESC;

COMMENT ON VIEW analytics.v_clientes_volumen_acuerdos IS
'Volumen de compra, gasto y margen aportado por cliente para detectar compradores candidatos a acuerdos.';


-- Qué crea esta vista: un resumen por categoría y producto comparando margen real frente al margen objetivo (target_margin_pct), días medios de entrega y
-- tasa de devolución de cada producto dentro de su categoría.
-- Propósito: ver cómo rinde cada categoría y localizar productos concretos que no cumplen (bajo margen, tardan mucho o se devuelven más).
CREATE OR REPLACE VIEW analytics.v_eficiencia_categoria_producto AS
SELECT
    parent_category_name,
    category_name,
    product_id,
    sku,
    product_name,
    supplier_name,
    MAX(target_margin_pct) AS target_margin_pct,
    COUNT(DISTINCT order_id) FILTER (WHERE order_status <> 'cancelled') AS active_orders_count,
    COALESCE(SUM(quantity) FILTER (WHERE order_status <> 'cancelled'), 0) AS units_sold,
    COALESCE(SUM(net_line_revenue) FILTER (WHERE order_status <> 'cancelled'), 0.00) AS net_revenue,
    COALESCE(SUM(line_gross_margin) FILTER (WHERE order_status <> 'cancelled'), 0.00) AS gross_margin,
    ROUND(
        COALESCE(SUM(line_gross_margin) FILTER (WHERE order_status <> 'cancelled'), 0.00)
        / NULLIF(SUM(net_line_revenue) FILTER (WHERE order_status <> 'cancelled'), 0),
        4
    ) AS realized_margin_pct,
    ROUND(
        (
            COALESCE(SUM(line_gross_margin) FILTER (WHERE order_status <> 'cancelled'), 0.00)
            / NULLIF(SUM(net_line_revenue) FILTER (WHERE order_status <> 'cancelled'), 0)
        ) - MAX(target_margin_pct),
        4
    ) AS margin_vs_target_diff,
    ROUND(AVG(total_delivery_days) FILTER (WHERE order_status <> 'cancelled'), 2) AS avg_delivery_days,
    COUNT(*) FILTER (WHERE is_confirmed_return) AS confirmed_return_lines,
    ROUND(
        COUNT(*) FILTER (WHERE is_confirmed_return)::NUMERIC
        / NULLIF(COUNT(*) FILTER (WHERE order_status <> 'cancelled'), 0),
        4
    ) AS line_return_rate
FROM analytics.v_detalle_lineas_pedido
GROUP BY
    parent_category_name,
    category_name,
    product_id,
    sku,
    product_name,
    supplier_name
ORDER BY
    category_name,
    net_revenue DESC;

COMMENT ON VIEW analytics.v_eficiencia_categoria_producto IS
'Margen real vs. objetivo, tiempo de entrega y tasa de devolución por categoría y producto.';