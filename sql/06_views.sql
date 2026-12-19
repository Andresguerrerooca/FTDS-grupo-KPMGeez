-- Objetivo:
--   Crear vistas en analytics para análisis SQL y para el dashboard de la
--   segunda entrega. Las vistas no sustituyen a core: lo consumen.
-- Dependencias:
--   core.* poblado y, si aplica, restricciones de 04.
-- Entradas:
--   Tablas core.
-- Salidas:
--   Vistas (y, si se justifican, vistas materializadas) en analytics.
-- Autoría / equipo:
--   TODO: indicar nombres, apellidos y repositorio del equipo.

-- TODO: definid vistas de grano fino (p. ej. líneas enriquecidas) y vistas
-- agregadas (p. ej. ventas por mes, por región, por categoría, por canal).
-- Cada vista debe tener un propósito de negocio que podáis explicar.

-- Ejemplo neutro:
CREATE OR REPLACE VIEW analytics._plantilla_ejemplo AS
SELECT
    CURRENT_DATE AS generated_on,
    'TODO: sustituir por una vista real del equipo' AS nota;

-- TODO: no incrustéis aquí los insights finales como consultas opacas.
-- Las vistas deben ser reutilizables. Los insights viven en 08_eda_insights.sql
-- y en el informe, citando las vistas o las consultas completas.

-- Este codigo por si necesito volver a formar una vista ya creada 
-- DROP VIEW analytics.vw_ventas_detalle;

-- =====================================================
-- Detalle de las ventas (Ventas enriquecidas y calculo de margen por producto)
-- =====================================================

CREATE VIEW analytics.vw_ventas_detalle AS 

WITH devoluciones_por_linea AS (
    SELECT
        order_item_id,
        SUM(refund_amount) AS total_reembolsado,
        STRING_AGG(DISTINCT return_status, ', ') AS estado_devolucion
    FROM core.returns
    GROUP BY order_item_id
)

SELECT
    oi.order_item_id,
    o.order_id,
    o.order_date,
    o.order_status,
    o.channel,

    c.customer_id,
    c.customer_segment,

    geo_cliente.region_name AS region_cliente,
    geo_cliente.city_name AS ciudad_cliente,
    geo_pedido.region_name AS region_pedido,
    geo_pedido.city_name AS ciudad_pedido,

    p.product_id,
    p.product_name,
    cat.category_name,

    s.supplier_id,
    s.supplier_name,

    oi.quantity,
    oi.unit_price,
    oi.line_discount_pct,
    oi.line_total,

    p.unit_cost,
    oi.quantity * p.unit_cost AS coste_total,

    oi.line_total - (oi.quantity * p.unit_cost)
        AS margen_bruto,

	CASE
    WHEN oi.line_total > 0 THEN
        ROUND(
            (
                (oi.line_total - (oi.quantity * p.unit_cost))
                / oi.line_total
            ) * 100,
            2
        )
    ELSE NULL
END AS porcentaje_margen,

    COALESCE(d.total_reembolsado, 0)
        AS total_reembolsado,

    d.estado_devolucion

FROM core.order_items oi

INNER JOIN core.orders o
    ON oi.order_id = o.order_id

INNER JOIN core.customers c
    ON o.customer_id = c.customer_id

INNER JOIN core.products p
    ON oi.product_id = p.product_id

LEFT JOIN core.categories cat
    ON p.category_id = cat.category_id

LEFT JOIN core.suppliers s
    ON p.supplier_id = s.supplier_id

LEFT JOIN core.geography geo_cliente
    ON c.geo_id = geo_cliente.geo_id

LEFT JOIN core.geography geo_pedido
    ON o.geo_id = geo_pedido.geo_id

LEFT JOIN devoluciones_por_linea d
    ON oi.order_item_id = d.order_item_id;

SELECT *
FROM analytics.vw_ventas_detalle
LIMIT 10; -- Ver vista

-- =====================================================
-- RENDIMIENTO COMERCIAL MENSUAL
-- Una fila por mes con los principales indicadores comerciales
-- =====================================================

CREATE OR REPLACE VIEW analytics.vw_rendimiento_comercial_mensual AS

SELECT
    DATE_TRUNC('month', order_date)::DATE AS mes,

    COUNT(DISTINCT order_id) AS numero_pedidos,

    SUM(quantity) AS unidades_vendidas,

    ROUND(SUM(line_total), 2) AS ingresos,

    ROUND(SUM(coste_total), 2) AS coste_total,

    ROUND(SUM(margen_bruto), 2) AS margen_bruto,

    CASE
        WHEN SUM(line_total) > 0 THEN
            ROUND(
                (SUM(margen_bruto) / SUM(line_total)) * 100,
                2
            )
        ELSE NULL
    END AS porcentaje_margen,

    CASE
        WHEN COUNT(DISTINCT order_id) > 0 THEN
            ROUND(
                SUM(line_total) / COUNT(DISTINCT order_id),
                2
            )
        ELSE NULL
    END AS ticket_medio

FROM analytics.vw_ventas_detalle

WHERE order_status IN ('paid', 'shipped', 'delivered')

GROUP BY DATE_TRUNC('month', order_date)::DATE;

SELECT *
FROM analytics.vw_rendimiento_comercial_mensual
ORDER BY mes; -- Posible anomalia. Salto de ventas muy grande ( podemos  quitar los meses rarros)

-- =====================================================
-- RENDIMIENTO DE PRODUCTOS Y CATEGORÍAS
-- Una fila por producto
-- =====================================================

CREATE OR REPLACE VIEW analytics.vw_rendimiento_productos_categorias AS

SELECT
    product_id,
    product_name,
    category_name,

    COUNT(DISTINCT order_id) AS numero_pedidos,

    SUM(quantity) AS unidades_vendidas,

    ROUND(SUM(line_total), 2) AS ingresos,

    ROUND(SUM(coste_total), 2) AS coste_total,

    ROUND(SUM(margen_bruto), 2) AS margen_bruto,

    CASE
        WHEN SUM(line_total) > 0 THEN
            ROUND(
                (SUM(margen_bruto) / SUM(line_total)) * 100,
                2
            )
        ELSE NULL
    END AS porcentaje_margen

FROM analytics.vw_ventas_detalle

WHERE order_status IN ('paid', 'shipped', 'delivered')

GROUP BY
    product_id,
    product_name,
    category_name
	
ORDER BY
    CASE
        WHEN SUM(line_total) > 0 THEN
            (SUM(margen_bruto) / SUM(line_total)) * 100
        ELSE NULL
    END DESC NULLS LAST;

SELECT *
FROM analytics.vw_rendimiento_productos_categorias
ORDER BY porcentaje_margen DESC NULLS LAST; -- Valor anomalo, producto cumbre shelf cuesta 9 y se vende a 150.

-- =====================================================
-- RENDIMIENTO DE LOS CANALES DE VENTA
-- Una fila por canal
-- =====================================================

CREATE OR REPLACE VIEW analytics.vw_rendimiento_canales AS
SELECT
    channel,
    COUNT(DISTINCT order_id) AS numero_pedidos,
    COUNT(DISTINCT customer_id) AS clientes_distintos,
    SUM(quantity) AS unidades_vendidas,
    ROUND(SUM(line_total), 2) AS ingresos,
    ROUND(SUM(coste_total), 2) AS coste_total,
    ROUND(SUM(margen_bruto), 2) AS margen_bruto,

    CASE
        WHEN SUM(line_total) > 0 THEN
            ROUND(
                SUM(margen_bruto) / SUM(line_total) * 100,
                2
            )
        ELSE NULL
    END AS porcentaje_margen,

    CASE
        WHEN COUNT(DISTINCT order_id) > 0 THEN
            ROUND(
                SUM(line_total) / COUNT(DISTINCT order_id),
                2
            )
        ELSE NULL
    END AS ticket_medio

FROM analytics.vw_ventas_detalle
WHERE order_status IN ('paid', 'shipped', 'delivered')
GROUP BY channel;

SELECT *
FROM analytics.vw_rendimiento_canales
ORDER BY ingresos DESC;

-- =====================================================
-- COMPORTAMIENTO DE CLIENTES
-- Una fila por cliente con compras
-- =====================================================

CREATE OR REPLACE VIEW analytics.vw_comportamiento_clientes AS
SELECT
    customer_id,
    customer_segment,
    ciudad_cliente,
    region_cliente,

    COUNT(DISTINCT order_id) AS numero_pedidos,
    SUM(quantity) AS unidades_compradas,

    ROUND(SUM(line_total), 2) AS ingresos,
    ROUND(SUM(coste_total), 2) AS coste_total,
    ROUND(SUM(margen_bruto), 2) AS margen_bruto,

    CASE
        WHEN SUM(line_total) > 0 THEN
            ROUND(
                SUM(margen_bruto) / SUM(line_total) * 100,
                2
            )
        ELSE NULL
    END AS porcentaje_margen,

    ROUND(
        SUM(line_total) / COUNT(DISTINCT order_id),
        2
    ) AS ticket_medio,

    MIN(order_date)::DATE AS primera_compra,
    MAX(order_date)::DATE AS ultima_compra,

    CURRENT_DATE - MAX(order_date)::DATE AS dias_desde_ultima_compra

FROM analytics.vw_ventas_detalle
WHERE order_status IN ('paid', 'shipped', 'delivered')
GROUP BY
    customer_id,
    customer_segment,
    ciudad_cliente,
    region_cliente;
	
SELECT *
FROM analytics.vw_comportamiento_clientes
ORDER BY ingresos DESC;--Anomalía. Muchos clientes con la ultima fecha de compra iguales


-- =====================================================
-- PATRONES DE COMPRA DE CLIENTES
-- Una fila por cliente con compras
-- =====================================================

CREATE OR REPLACE VIEW analytics.vw_patrones_compra_clientes AS

WITH pedidos_cliente AS (
    SELECT DISTINCT
        customer_id,
        order_id,
        order_date
    FROM analytics.vw_ventas_detalle
    WHERE order_status IN ('paid', 'shipped', 'delivered')
),

intervalos_compra AS (
    SELECT
        customer_id,
        order_id,
        order_date,
        LAG(order_date) OVER (
            PARTITION BY customer_id
            ORDER BY order_date, order_id
        ) AS compra_anterior
    FROM pedidos_cliente
),

metricas_cliente AS (
    SELECT
        customer_id,
        COUNT(*) AS numero_pedidos,
        COUNT(DISTINCT DATE_TRUNC('month', order_date)) AS meses_con_compras,
        MIN(order_date)::DATE AS primera_compra,
        MAX(order_date)::DATE AS ultima_compra,

        ROUND(
            AVG(order_date::DATE - compra_anterior::DATE),
            2
        ) AS dias_medios_entre_compras,

        MAX(order_date::DATE - compra_anterior::DATE)
            AS intervalo_maximo_dias

    FROM intervalos_compra
    GROUP BY customer_id
)

SELECT
    customer_id,
    numero_pedidos,
    meses_con_compras,

    ROUND(
        numero_pedidos::NUMERIC /
        NULLIF(meses_con_compras, 0),
        0
    ) AS compras_por_mes_activo,

    dias_medios_entre_compras,
    intervalo_maximo_dias,
    primera_compra,
    ultima_compra

FROM metricas_cliente;

SELECT *
FROM analytics.vw_patrones_compra_clientes
ORDER BY dias_medios_entre_compras ASC NULLS LAST;

-- =====================================================
-- Fidelización y abandono (Identificación de clientes según su comportamiento de compra)
-- =====================================================

CREATE OR REPLACE VIEW analytics.vw_fidelizacion_abandono AS

WITH fecha_referencia AS (
    SELECT MAX(order_date)::DATE AS fecha_maxima
    FROM core.orders
    WHERE order_status IN ('paid', 'shipped', 'delivered')
),

clientes AS (
    SELECT
        c.customer_id,
        c.customer_segment,
        c.is_active AS cliente_activo,
        p.numero_pedidos,
        p.meses_con_compras,
        p.primera_compra,
        p.ultima_compra,
        p.dias_medios_entre_compras,
        p.intervalo_maximo_dias,
        fr.fecha_maxima
    FROM core.customers c
    CROSS JOIN fecha_referencia fr
    LEFT JOIN analytics.vw_patrones_compra_clientes p
        ON c.customer_id = p.customer_id
),

metricas AS (
    SELECT
        *,
        CASE
            WHEN ultima_compra IS NOT NULL
            THEN fecha_maxima - ultima_compra
            ELSE NULL
        END AS dias_sin_comprar,

        CASE
            WHEN dias_medios_entre_compras > 0
                 AND ultima_compra IS NOT NULL
            THEN ROUND(
                (fecha_maxima - ultima_compra)::NUMERIC
                / dias_medios_entre_compras,
                2
            )
            ELSE NULL
        END AS veces_intervalo_habitual

    FROM clientes
)

SELECT
    customer_id,
    customer_segment,
    cliente_activo,
    COALESCE(numero_pedidos, 0) AS numero_pedidos,
    COALESCE(meses_con_compras, 0) AS meses_con_compras,
    primera_compra,
    ultima_compra,
    fecha_maxima AS fecha_referencia,
    dias_sin_comprar,
    dias_medios_entre_compras,
    intervalo_maximo_dias,
    veces_intervalo_habitual,

    CASE
        WHEN numero_pedidos IS NULL
            THEN 'sin_compras'

        WHEN numero_pedidos < 2
            THEN 'historial_insuficiente'

        WHEN dias_medios_entre_compras IS NULL
             OR dias_medios_entre_compras <= 0
            THEN 'historial_insuficiente'

        WHEN veces_intervalo_habitual <= 1
            THEN 'activo'

        WHEN veces_intervalo_habitual <= 2
            THEN 'en_riesgo'

        ELSE 'posible_inactivo'
    END AS clasificacion_fidelizacion

FROM metricas;

SELECT *
FROM analytics.vw_fidelizacion_abandono
ORDER BY dias_sin_comprar DESC NULLS FIRST;



-- =====================================================
-- Patrones de compra de productos (Frecuencia de compra y recurrencia por producto)
-- =====================================================

CREATE OR REPLACE VIEW analytics.vw_patrones_compra_productos AS

WITH compras_cliente_producto AS (
    SELECT
        product_id,
        product_name,
        customer_id,
        COUNT(DISTINCT order_id) AS numero_pedidos_cliente,
        MIN(order_date)::DATE AS primera_compra_cliente,
        MAX(order_date)::DATE AS ultima_compra_cliente
    FROM analytics.vw_ventas_detalle
    WHERE order_status IN ('paid', 'shipped', 'delivered')
    GROUP BY
        product_id,
        product_name,
        customer_id
),

intervalos_cliente_producto AS (
    SELECT
        product_id,
        customer_id,
        numero_pedidos_cliente,
        primera_compra_cliente,
        ultima_compra_cliente,
        ultima_compra_cliente - primera_compra_cliente AS dias_entre_primera_y_ultima
    FROM compras_cliente_producto
),

metricas_recurrencia AS (
    SELECT
        product_id,
        COUNT(*) AS clientes_compradores,
        COUNT(*) FILTER (
            WHERE numero_pedidos_cliente > 1
        ) AS clientes_recurrentes,
        ROUND(
            AVG(
                dias_entre_primera_y_ultima::NUMERIC
                / NULLIF(numero_pedidos_cliente - 1, 0)
            ) FILTER (WHERE numero_pedidos_cliente > 1),
            2
        ) AS dias_medios_entre_compras,
        MIN(primera_compra_cliente) AS primera_compra,
        MAX(ultima_compra_cliente) AS ultima_compra
    FROM intervalos_cliente_producto
    GROUP BY product_id
)

SELECT
    v.product_id,
    v.product_name,
    v.category_name,
    COUNT(DISTINCT v.order_id) AS numero_pedidos,
    COUNT(DISTINCT v.customer_id) AS clientes_compradores,
    SUM(v.quantity) AS unidades_vendidas,
    ROUND(SUM(v.line_total), 2) AS ingresos,
    mr.clientes_recurrentes,
    ROUND(
        mr.clientes_recurrentes::NUMERIC
        / NULLIF(mr.clientes_compradores, 0) * 100,
        2
    ) AS porcentaje_clientes_recurrentes,
    mr.dias_medios_entre_compras,
    mr.primera_compra,
    mr.ultima_compra

FROM analytics.vw_ventas_detalle v
LEFT JOIN metricas_recurrencia mr
    ON v.product_id = mr.product_id
WHERE v.order_status IN ('paid', 'shipped', 'delivered')
GROUP BY
    v.product_id,
    v.product_name,
    v.category_name,
    mr.clientes_compradores,
    mr.clientes_recurrentes,
    mr.dias_medios_entre_compras,
    mr.primera_compra,
    mr.ultima_compra;

SELECT *
FROM analytics.vw_patrones_compra_productos
ORDER BY porcentaje_clientes_recurrentes DESC NULLS LAST;



-- =====================================================
-- Estacionalidad de ventas (Evolución mensual y variación de la actividad comercial)
-- =====================================================

CREATE OR REPLACE VIEW analytics.vw_estacionalidad_ventas AS

WITH ventas_mensuales AS (
    SELECT
        DATE_TRUNC('month', order_date)::DATE AS mes,
        EXTRACT(YEAR FROM order_date)::INTEGER AS anio,
        EXTRACT(MONTH FROM order_date)::INTEGER AS numero_mes,
        COUNT(DISTINCT order_id) AS numero_pedidos,
        COUNT(DISTINCT customer_id) AS clientes_compradores,
        SUM(quantity) AS unidades_vendidas,
        ROUND(SUM(line_total), 2) AS ingresos,
        ROUND(SUM(quantity * unit_cost), 2) AS coste,
        ROUND(SUM(margen_bruto), 2) AS margen_bruto
    FROM analytics.vw_ventas_detalle
    WHERE order_status IN ('paid', 'shipped', 'delivered')
    GROUP BY
        DATE_TRUNC('month', order_date),
        EXTRACT(YEAR FROM order_date),
        EXTRACT(MONTH FROM order_date)
),

variacion_mensual AS (
    SELECT
        *,
        LAG(ingresos) OVER (ORDER BY mes) AS ingresos_mes_anterior
    FROM ventas_mensuales
)

SELECT
    mes,
    anio,
    numero_mes,
    numero_pedidos,
    clientes_compradores,
    unidades_vendidas,
    ingresos,
    coste,
    margen_bruto,
    ROUND(
        margen_bruto / NULLIF(ingresos, 0) * 100,
        2
    ) AS porcentaje_margen,
    ROUND(
        ingresos / NULLIF(numero_pedidos, 0),
        2
    ) AS ticket_medio,
    ingresos_mes_anterior,
    ROUND(
        (ingresos - ingresos_mes_anterior)
        / NULLIF(ingresos_mes_anterior, 0) * 100,
        2
    ) AS variacion_ingresos_pct

FROM variacion_mensual;

SELECT *
FROM analytics.vw_estacionalidad_ventas
ORDER BY mes;



-- =====================================================
-- Variables de demanda (Evolución mensual de la demanda por producto)
-- =====================================================

CREATE OR REPLACE VIEW analytics.vw_variables_demanda AS

WITH ventas_mensuales AS (
    SELECT
        product_id,
        DATE_TRUNC('month', order_date)::DATE AS mes,
        COUNT(DISTINCT order_id) AS numero_pedidos,
        COUNT(DISTINCT customer_id) AS clientes_compradores,
        SUM(quantity) AS unidades_vendidas,
        ROUND(SUM(line_total), 2) AS ingresos
    FROM analytics.vw_ventas_detalle
    WHERE order_status IN ('paid', 'shipped', 'delivered')
    GROUP BY
        product_id,
        DATE_TRUNC('month', order_date)
),

catalogo_productos AS (
    SELECT
        product_id,
        product_name,
        category_name,
        DATE_TRUNC('month', MIN(order_date))::DATE AS primer_mes_venta
    FROM analytics.vw_ventas_detalle
    WHERE order_status IN ('paid', 'shipped', 'delivered')
    GROUP BY
        product_id,
        product_name,
        category_name
),

calendario_productos AS (
    SELECT
        p.product_id,
        p.product_name,
        p.category_name,
        meses.mes::DATE AS mes
    FROM catalogo_productos p
    CROSS JOIN LATERAL GENERATE_SERIES(
        p.primer_mes_venta,
        (
            SELECT MAX(mes)
            FROM ventas_mensuales
        ),
        INTERVAL '1 month'
    ) AS meses(mes)
),

demanda_mensual AS (
    SELECT
        cp.product_id,
        cp.product_name,
        cp.category_name,
        cp.mes,
        COALESCE(vm.numero_pedidos, 0) AS numero_pedidos,
        COALESCE(vm.clientes_compradores, 0) AS clientes_compradores,
        COALESCE(vm.unidades_vendidas, 0) AS unidades_vendidas,
        COALESCE(vm.ingresos, 0) AS ingresos
    FROM calendario_productos cp
    LEFT JOIN ventas_mensuales vm
        ON cp.product_id = vm.product_id
        AND cp.mes = vm.mes
),

variacion_demanda AS (
    SELECT
        *,
        LAG(unidades_vendidas) OVER (
            PARTITION BY product_id
            ORDER BY mes
        ) AS unidades_mes_anterior
    FROM demanda_mensual
)

SELECT
    product_id,
    product_name,
    category_name,
    mes,
    EXTRACT(YEAR FROM mes)::INTEGER AS anio,
    EXTRACT(MONTH FROM mes)::INTEGER AS numero_mes,
    numero_pedidos,
    clientes_compradores,
    unidades_vendidas,
    ingresos,
    unidades_mes_anterior,

    unidades_vendidas - unidades_mes_anterior
        AS variacion_unidades,

    ROUND(
        (unidades_vendidas - unidades_mes_anterior)::NUMERIC
        / NULLIF(unidades_mes_anterior, 0) * 100,
        2
    ) AS variacion_demanda_pct

FROM variacion_demanda;

-- Evolución mensual de la demanda de cada producto
SELECT *
FROM analytics.vw_variables_demanda
ORDER BY product_name, mes;

-- Productos con mayor demanda
SELECT
    product_id,
    product_name,
    SUM(unidades_vendidas) AS total_unidades,
    SUM(numero_pedidos) AS total_pedidos
FROM analytics.vw_variables_demanda
GROUP BY product_id, product_name
ORDER BY total_unidades DESC
LIMIT 20;


-- =====================================================
-- Descuentos y rentabilidad (Impacto de los descuentos sobre los ingresos y el margen)
-- =====================================================

CREATE OR REPLACE VIEW analytics.vw_descuentos_rentabilidad AS

SELECT
    CASE
        WHEN line_discount_pct = 0 THEN 'Sin descuento'
        WHEN line_discount_pct <= 0.05 THEN 'Bajo (0-5%)'
        WHEN line_discount_pct <= 0.15 THEN 'Medio (5-15%)'
        WHEN line_discount_pct <= 0.30 THEN 'Alto (15-30%)'
        ELSE 'Muy alto (>30%)'
    END AS grupo_descuento,

    COUNT(DISTINCT order_id) AS numero_pedidos,
    COUNT(DISTINCT product_id) AS productos_distintos,
    COUNT(DISTINCT customer_id) AS clientes_compradores,
    SUM(quantity) AS unidades_vendidas,

    ROUND(AVG(line_discount_pct) * 100, 2)
        AS descuento_medio_linea_pct,

    ROUND(SUM(line_total), 2) AS ingresos,
    ROUND(SUM(quantity * unit_cost), 2) AS coste,
    ROUND(SUM(margen_bruto), 2) AS margen_bruto,

    ROUND(
        SUM(margen_bruto) / NULLIF(SUM(line_total), 0) * 100,
        2
    ) AS porcentaje_margen

FROM analytics.vw_ventas_detalle

WHERE order_status IN ('paid', 'shipped', 'delivered')
  AND line_discount_pct IS NOT NULL

GROUP BY
    CASE
        WHEN line_discount_pct = 0 THEN 'Sin descuento'
        WHEN line_discount_pct <= 0.05 THEN 'Bajo (0-5%)'
        WHEN line_discount_pct <= 0.15 THEN 'Medio (5-15%)'
        WHEN line_discount_pct <= 0.30 THEN 'Alto (15-30%)'
        ELSE 'Muy alto (>30%)'
    END;


SELECT *
FROM analytics.vw_descuentos_rentabilidad
ORDER BY porcentaje_margen DESC;



-- =====================================================
-- Ventas geográficas (Distribución de ventas por país, región y ciudad)
-- =====================================================

CREATE OR REPLACE VIEW analytics.vw_ventas_geograficas AS

SELECT
    region_pedido,
    ciudad_pedido,

    COUNT(DISTINCT order_id) AS numero_pedidos,
    COUNT(DISTINCT customer_id) AS clientes_compradores,
    COUNT(DISTINCT product_id) AS productos_distintos,

    SUM(quantity) AS unidades_vendidas,

    ROUND(SUM(line_total), 2) AS ingresos,

    ROUND(SUM(coste_total), 2) AS coste,

    ROUND(SUM(margen_bruto), 2) AS margen_bruto,

    ROUND(
        SUM(margen_bruto) / NULLIF(SUM(line_total), 0) * 100,
        2
    ) AS porcentaje_margen,

    ROUND(
        SUM(line_total) / NULLIF(COUNT(DISTINCT order_id), 0),
        2
    ) AS ticket_medio

FROM analytics.vw_ventas_detalle

WHERE order_status IN ('paid', 'shipped', 'delivered')

GROUP BY
    region_pedido,
    ciudad_pedido;

SELECT *
FROM analytics.vw_ventas_geograficas
ORDER BY ingresos DESC;

-- =====================================================
-- Rendimiento de categorías (Análisis de ventas, ingresos y rentabilidad por categoría)
-- =====================================================

CREATE OR REPLACE VIEW analytics.vw_rendimiento_categorias AS

WITH ventas_categoria AS (
    SELECT
        category_name,
        COUNT(DISTINCT product_id) AS productos_distintos,
        COUNT(DISTINCT order_id) AS numero_pedidos,
        COUNT(DISTINCT customer_id) AS clientes_compradores,
        SUM(quantity) AS unidades_vendidas,
        SUM(line_total) AS ingresos,
        SUM(coste_total) AS coste_total,
        SUM(margen_bruto) AS margen_bruto
    FROM analytics.vw_ventas_detalle
    WHERE order_status IN ('paid', 'shipped', 'delivered')
    GROUP BY category_name
)

SELECT
    category_name,
    productos_distintos,
    numero_pedidos,
    clientes_compradores,
    unidades_vendidas,

    ROUND(ingresos, 2) AS ingresos,
    ROUND(coste_total, 2) AS coste_total,
    ROUND(margen_bruto, 2) AS margen_bruto,

    ROUND(
        margen_bruto / NULLIF(ingresos, 0) * 100,
        2
    ) AS porcentaje_margen,

    ROUND(
        ingresos / NULLIF(numero_pedidos, 0),
        2
    ) AS ticket_medio_categoria,

    ROUND(
        ingresos / NULLIF(SUM(ingresos) OVER (), 0) * 100,
        2
    ) AS porcentaje_ingresos_totales

-- Qué categoría genera más ingresos
FROM ventas_categoria;

SELECT *
FROM analytics.vw_rendimiento_categorias
ORDER BY ingresos DESC; 

-- Qué categoría tiene mayor margen porcentual
SELECT
    category_name,
    margen_bruto,
    porcentaje_margen
FROM analytics.vw_rendimiento_categorias
ORDER BY porcentaje_margen DESC NULLS LAST;

-- Qué categoría vende más unidades
SELECT
    category_name,
    unidades_vendidas
FROM analytics.vw_rendimiento_categorias
ORDER BY unidades_vendidas DESC;

-- Qué categorías concentran más clientes
SELECT
    category_name,
    clientes_compradores
FROM analytics.vw_rendimiento_categorias
ORDER BY clientes_compradores DESC;
