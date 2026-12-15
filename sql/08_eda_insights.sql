-- Archivo: sql/08_eda_insights.sql
-- Objetivo:
--   Consultas SQL reproducibles que sustentan los 8 insights de negocio
--   para AlbaMarket. Cada bloque puede ejecutarse de forma aislada.
-- Dependencias:
--   03_create_core_tables.sql, 04_constraints_indexes.sql,
--   05_transform_load.sql y 06_views.sql.
-- Entradas:
--   Vistas de analytics y tablas limpias de core.
-- Salidas:
--   Resultados tabulados que se copian al informe / registro de insights
--   (el análisis detallado, gráficas y conclusiones van en el informe).
-- Autoría / equipo:
--   Grupo KPMGeez — [Pablo Sepúlveda, Mohammed Ghaith, Meysem Bentahar, Andres Guerrero, Martín Larrea]
--   Repositorio: https://github.com/Andresguerrerooca/FTDS-grupo-KPMGeez


-- INSIGHT 01: VENTAS Y MARGEN POR CATEGORÍA Y GEOGRAFÍA
-- Pregunta de negocio: ¿Dónde se concentra la facturación neta y el margen bruto (y tras devoluciones) por categoría y ubicación geográfica?
-- Fuentes: analytics.v_detalle_lineas_pedido
-- Relevancia: Identificar qué zonas y categorías sostienen los ingresos y cuáles tienen márgenes ajustados o negativos pese a mover volumen.
-- Cautelas de calidad: Margen contable/teórico de línea; revisar pagos completed a 0.00, pedidos cancelados/devueltos y coherencia de fechas/estados en core.
SELECT
    order_country_name,
    order_region_name,
    is_island,
    parent_category_name,
    category_name,
    COUNT(DISTINCT order_id) AS pedidos_activos,
    SUM(quantity) AS unidades_vendidas,
    ROUND(SUM(net_line_revenue)::NUMERIC, 2) AS facturacion_neta,
    ROUND(SUM(line_cost)::NUMERIC, 2) AS coste_lineas,
    ROUND(SUM(line_gross_margin)::NUMERIC, 2) AS margen_bruto,
    ROUND(SUM(net_line_margin_after_returns)::NUMERIC, 2) AS margen_neto_post_devoluciones,
    ROUND(
        CASE
            WHEN SUM(net_line_revenue) > 0
                THEN (SUM(line_gross_margin) / SUM(net_line_revenue)) * 100
            ELSE 0
        END::NUMERIC,
        2
    ) AS margen_bruto_pct
FROM analytics.v_detalle_lineas_pedido
WHERE order_status <> 'cancelled'
GROUP BY
    order_country_name,
    order_region_name,
    is_island,
    parent_category_name,
    category_name
ORDER BY facturacion_neta DESC;


-- INSIGHT 02: ESTACIONALIDAD MENSUAL DE PRODUCTOS Y CATEGORÍAS
-- Pregunta de negocio: ¿Qué productos y categorías muestran estacionalidad o picos mensuales de demanda y facturación a lo largo del año?
-- Fuentes: analytics.v_detalle_lineas_pedido
-- Relevancia: Planificar stock, campañas y compras anticipadas evitando roturas o sobrestock fuera de temporada.
-- Cautelas de calidad: Comprobar picos por campañas o cargas y posibles desfases de fechas o estados heredados en core.
SELECT
    order_year,
    order_month_num,
    order_month,
    parent_category_name,
    category_name,
    sku,
    product_name,
    COUNT(DISTINCT order_id) AS pedidos_activos,
    SUM(quantity) AS unidades_vendidas,
    ROUND(SUM(net_line_revenue)::NUMERIC, 2) AS facturacion_neta
FROM analytics.v_detalle_lineas_pedido
WHERE order_status <> 'cancelled'
GROUP BY
    order_year,
    order_month_num,
    order_month,
    parent_category_name,
    category_name,
    sku,
    product_name
ORDER BY
    order_year,
    order_month_num,
    facturacion_neta DESC,
    unidades_vendidas DESC;


-- INSIGHT 03: RENDIMIENTO DE REPARTIDORES / LOGÍSTICA
-- Pregunta de negocio: ¿Cómo se comportan los transportistas en tiempos de preparación, tránsito y entrega, y qué incidencias de estados/fechas aparecen?
-- Fuentes: analytics.v_detalle_lineas_pedido
-- Relevancia: Evaluar SLAs logísticos, detectar cuellos de botella o valores extremos y auditar inconsistencias operativas de envío.
-- Cautelas de calidad: Existen entregas marcadas como delivered sin fecha de entrega o sin fecha de envío, pedidos cancelled con envío delivered y
-- campos de días en NULL cuando aún no hay fecha de entrega.
SELECT
    carrier,
    shipment_status,
    COUNT(DISTINCT shipment_id) AS n_envios,
    COUNT(DISTINCT order_id) FILTER (
        WHERE shipment_status = 'delivered' AND delivered_date IS NULL
    ) AS pedidos_delivered_sin_fecha,
    COUNT(DISTINCT order_id) FILTER (
        WHERE delivered_date IS NOT NULL AND shipped_date IS NULL
    ) AS pedidos_entrega_sin_envio,
    ROUND(AVG(handling_days)::NUMERIC, 2) AS dias_preparacion_prom,
    ROUND(AVG(transit_days)::NUMERIC, 2) AS dias_transito_prom,
    ROUND(AVG(total_delivery_days)::NUMERIC, 2) AS dias_totales_entrega_prom
FROM analytics.v_detalle_lineas_pedido
WHERE shipment_id IS NOT NULL
GROUP BY
    carrier,
    shipment_status
ORDER BY
    carrier,
    n_envios DESC;


-- INSIGHT 04: COMPRADORES DE ALTO VOLUMEN PARA ACUERDOS
-- Pregunta de negocio: ¿Qué clientes concentran mayor volumen de pedidos, unidades y margen neto para valorar acuerdos comerciales o fidelización?
-- Fuentes: analytics.v_detalle_lineas_pedido, core.customers
-- Relevancia: Detectar cuentas estratégicas (incluyendo segmentos no 'premium' con alta recurrencia) para políticas comerciales o descuentos por volumen.
-- Cautelas de calidad: Existen pedidos con order_date < registration_date (posible compra previa sin cuenta/guest o consolidación posterior); revisar
-- estados de pago y devoluciones antes de cerrar acuerdos.
SELECT
    v.customer_id,
    v.customer_segment,
    STRING_AGG(DISTINCT v.channel, ', ' ORDER BY v.channel) AS canales_pedido,
    c.registration_date,
    COUNT(DISTINCT v.order_id) FILTER (WHERE v.order_status <> 'cancelled') AS pedidos_activos,
    COUNT(DISTINCT v.order_id) FILTER (
        WHERE v.order_status <> 'cancelled' AND v.order_date < c.registration_date
    ) AS pedidos_activos_previos_registro,
    SUM(v.quantity) FILTER (WHERE v.order_status <> 'cancelled') AS unidades_activas,
    ROUND(SUM(v.net_line_revenue) FILTER (WHERE v.order_status <> 'cancelled')::NUMERIC, 2) AS facturacion_neta_activos,
    ROUND(SUM(v.net_line_margin_after_returns) FILTER (WHERE v.order_status <> 'cancelled')::NUMERIC, 2) AS margen_neto_post_dev
FROM analytics.v_detalle_lineas_pedido v
JOIN core.customers c ON c.customer_id = v.customer_id
GROUP BY
    v.customer_id,
    v.customer_segment,
    c.registration_date
HAVING COUNT(DISTINCT v.order_id) FILTER (WHERE v.order_status <> 'cancelled') > 0
ORDER BY facturacion_neta_activos DESC
LIMIT 30;


-- INSIGHT 05: MÁRGENES POR PRODUCTO, SUSTITUTOS Y DEVOLUCIONES
-- Pregunta de negocio: ¿Cómo comparan productos similares o sustitutos dentro de cada categoría en precio, descuento, margen bruto, devoluciones y reembolsos?
-- Fuentes: analytics.v_detalle_lineas_pedido
-- Relevancia: Priorizar referencias más rentables, revisar artículos con alta devolución o reembolso y detectar sustitutos con mejor margen neto.
-- Cautelas de calidad: Tener en cuenta pedidos marcados como returned sin fila en returns, devoluciones anteriores a la entrega y pagos a 0.00 en core.
SELECT
    category_name,
    sku,
    product_name,
    ROUND(AVG(unit_cost)::NUMERIC, 2) AS coste_unitario,
    ROUND(AVG(list_price)::NUMERIC, 2) AS precio_lista,
    ROUND(AVG(unit_price)::NUMERIC, 2) AS precio_venta_prom,
    ROUND((AVG(line_discount_pct) * 100)::NUMERIC, 2) AS desc_linea_prom_pct,
    SUM(quantity) FILTER (WHERE order_status <> 'cancelled') AS unidades_activas,
    ROUND(SUM(net_line_revenue) FILTER (WHERE order_status <> 'cancelled')::NUMERIC, 2) AS facturacion_neta,
    ROUND(SUM(line_gross_margin) FILTER (WHERE order_status <> 'cancelled')::NUMERIC, 2) AS margen_bruto,
    COUNT(DISTINCT return_id) FILTER (WHERE return_id IS NOT NULL) AS n_devoluciones,
    ROUND(COALESCE(SUM(confirmed_refund_amount), 0)::NUMERIC, 2) AS reembolso_confirmado,
    ROUND(SUM(net_line_margin_after_returns) FILTER (WHERE order_status <> 'cancelled')::NUMERIC, 2) AS margen_neto_post_devoluciones
FROM analytics.v_detalle_lineas_pedido
GROUP BY
    category_name,
    sku,
    product_name
HAVING SUM(quantity) FILTER (WHERE order_status <> 'cancelled') > 0
ORDER BY
    category_name,
    margen_neto_post_devoluciones DESC;


-- INSIGHT 06: CANALES DE ADQUISICIÓN Y FRICCIÓN EN MÉTODOS DE PAGO
-- Pregunta de negocio: ¿Cómo rinden los canales de venta en cancelaciones y qué métodos de pago concentran fallos, pendientes, reembolsos o pagos a 0.00?
-- Fuentes: analytics.v_detalle_lineas_pedido, core.orders, core.payments
-- Relevancia: Detectar fricciones de checkout y métodos de pago con mayor tasa de fallo o cancelación para mejorar conversión y control de cobros.
-- Cautelas de calidad: Distinguir importes a 0.00 por estado de pago (failed, pending, completed, refunded) y revisar incoherencias entre estado de pago
-- y estado del pedido en core.
WITH pedidos_canal AS (
    SELECT
        order_id,
        channel,
        order_status,
        MAX(order_total) AS order_total
    FROM (
        SELECT
            v.order_id,
            v.channel,
            v.order_status,
            o.order_total
        FROM analytics.v_detalle_lineas_pedido v
        JOIN core.orders o ON o.order_id = v.order_id
    ) sub
    GROUP BY order_id, channel, order_status
)
SELECT
    pc.channel,
    p.payment_method,
    p.payment_status,
    COUNT(DISTINCT pc.order_id) AS n_pedidos,
    COUNT(p.payment_id) AS n_pagos,
    COUNT(p.payment_id) FILTER (WHERE p.amount = 0) AS pagos_importe_cero,
    ROUND(SUM(p.amount)::NUMERIC, 2) AS importe_pagos_total,
    ROUND(
        (COUNT(DISTINCT pc.order_id) FILTER (WHERE pc.order_status = 'cancelled')::NUMERIC
        / NULLIF(COUNT(DISTINCT pc.order_id), 0)) * 100,
        2
    ) AS tasa_cancelacion_pedidos_pct
FROM pedidos_canal pc
LEFT JOIN core.payments p ON p.order_id = pc.order_id
GROUP BY
    pc.channel,
    p.payment_method,
    p.payment_status
ORDER BY
    pc.channel,
    n_pagos DESC;


-- INSIGHT 07: EVALUACIÓN DE PROVEEDORES
-- Pregunta de negocio: ¿Qué proveedores concentran más catálogo, facturación y margen, y cómo rinden en plazos de entrega reales y devoluciones?
-- Fuentes: analytics.v_detalle_lineas_pedido
-- Relevancia: Evaluar dependencia de proveedores, contrastar lead time/fiabilidad de referencia frente al desempeño real y detectar focos de devolución.
-- Cautelas de calidad: Considerar registros imputados o normalizados en carga (05_transform_load.sql), fechas de envío/entrega faltantes o anómalas y
-- posibles devoluciones o pagos atípicos en core.
SELECT
    supplier_id,
    supplier_name,
    supplier_country_code,
    MAX(supplier_lead_time_days) AS lead_time_dias_ref,
    MAX(supplier_reliability_score) AS fiabilidad_ref,
    COUNT(DISTINCT product_id) AS n_productos,
    SUM(quantity) FILTER (WHERE order_status <> 'cancelled') AS unidades_activas,
    ROUND(SUM(net_line_revenue) FILTER (WHERE order_status <> 'cancelled')::NUMERIC, 2) AS facturacion_neta,
    ROUND(SUM(line_gross_margin) FILTER (WHERE order_status <> 'cancelled')::NUMERIC, 2) AS margen_bruto,
    ROUND(AVG(total_delivery_days)::NUMERIC, 2) AS dias_entrega_real_prom,
    COUNT(DISTINCT return_id) FILTER (WHERE return_id IS NOT NULL) AS n_devoluciones,
    ROUND(COALESCE(SUM(confirmed_refund_amount), 0)::NUMERIC, 2) AS reembolso_confirmado
FROM analytics.v_detalle_lineas_pedido
GROUP BY
    supplier_id,
    supplier_name,
    supplier_country_code
ORDER BY facturacion_neta DESC;


-- INSIGHT 08: CICLO DE VIDA DEL CLIENTE
-- Pregunta de negocio: ¿Cómo varía la recurrencia, la frecuencia entre compras y el gasto por segmento de cliente, y qué peso tienen los pedidos previos al alta?
-- Fuentes: core.customers, core.orders
-- Relevancia: Entender la retención y cadencia de recompra por segmento sin sesgar métricas de antigüedad por compras previas a registration_date.
-- Cautelas de calidad: Volumen relevante de pedidos con order_date < registration_date (no deben borrarse, pero exigen cautela en cohortes o
-- antigüedad desde el registro) y relaciones huérfanas filtradas al pasar a core.
WITH pedidos_cliente AS (
    SELECT
        c.customer_id,
        c.customer_segment,
        c.preferred_channel,
        c.registration_date,
        o.order_id,
        o.order_date,
        o.order_status,
        o.order_total,
        ROW_NUMBER() OVER (
            PARTITION BY c.customer_id
            ORDER BY o.order_date, o.order_id
        ) AS num_pedido_cliente,
        LAG(o.order_date) OVER (
            PARTITION BY c.customer_id
            ORDER BY o.order_date, o.order_id
        ) AS fecha_pedido_anterior
    FROM core.customers c
    JOIN core.orders o ON o.customer_id = c.customer_id
    WHERE o.order_status <> 'cancelled'
)
SELECT
    customer_segment,
    COUNT(DISTINCT customer_id) AS clientes_activos,
    COUNT(order_id) AS pedidos_activos,
    ROUND(
        COUNT(order_id)::NUMERIC / NULLIF(COUNT(DISTINCT customer_id), 0),
        2
    ) AS pedidos_por_cliente,
    COUNT(order_id) FILTER (WHERE order_date < registration_date) AS pedidos_previos_registro,
    ROUND(
        AVG(order_date - fecha_pedido_anterior) FILTER (WHERE fecha_pedido_anterior IS NOT NULL)::NUMERIC,
        2
    ) AS dias_entre_compras_prom,
    ROUND(SUM(order_total)::NUMERIC, 2) AS gasto_total_activos
FROM pedidos_cliente
GROUP BY customer_segment
ORDER BY gasto_total_activos DESC;