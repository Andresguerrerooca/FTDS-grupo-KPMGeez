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

/*CREATE VIEW analytics.vw_ventas_detalle AS -- Detalle de las ventas (Ventas enriquecidas y calculo de margen por producto)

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
LIMIT 10;


