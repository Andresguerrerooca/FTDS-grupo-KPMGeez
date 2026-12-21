-- Archivo: sql/08_eda_insights.sql
-- Objetivo:
--   Consultas SQL reproducibles que sustentan los 9 insights de negocio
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


-- INSIGHT 01: DISTRIBUCIÓN GEOGRÁFICA DE LA FACTURACIÓN NETA (PAÍS, REGIÓN E ISLAS)
-- Pregunta de negocio: ¿Cómo se distribuye la facturación neta entre mercados internacionales y regiones nacionales, y qué riesgos o palancas de crecimiento implica esa estructura?
-- Fuentes: analytics.v_detalle_lineas_pedido
-- Relevancia: Identificar qué zonas sostienen los ingresos, el peso del mercado nacional frente al internacional y la relevancia de las rutas insulares.
-- Cautelas de calidad: Refleja facturación neta de línea (net_line_revenue) en pedidos activos sin descontar reembolsos posteriores; pedidos sin geo_id válido heredaron c.geo_id en 05_transform_load.sql.

-- 01A. Resumen por país
SELECT
    order_country_name,
    COUNT(DISTINCT order_id) AS pedidos_activos,
    SUM(quantity) AS unidades_vendidas,
    ROUND(SUM(net_line_revenue)::NUMERIC, 2) AS facturacion_neta,
    ROUND(
        (SUM(net_line_revenue) / NULLIF(SUM(SUM(net_line_revenue)) OVER (), 0)) * 100::NUMERIC,
        2
    ) AS pct_facturacion_total
FROM analytics.v_detalle_lineas_pedido
WHERE order_status <> 'cancelled'
GROUP BY order_country_name
ORDER BY facturacion_neta DESC;

-- 01B. Resumen por país, región e insularidad
SELECT
    order_country_name,
    order_region_name,
    is_island,
    COUNT(DISTINCT order_id) AS pedidos_activos,
    SUM(quantity) AS unidades_vendidas,
    ROUND(SUM(net_line_revenue)::NUMERIC, 2) AS facturacion_neta
FROM analytics.v_detalle_lineas_pedido
WHERE order_status <> 'cancelled'
GROUP BY
    order_country_name,
    order_region_name,
    is_island
ORDER BY facturacion_neta DESC;


-- INSIGHT 02: ESTACIONALIDAD MENSUAL Y CONTROL DE PICOS ATÍPICOS (SERIE ANIO_MES)
-- Pregunta de negocio: ¿Cuáles son los verdaderos picos estacionales recurrentes de AlbaMarket y qué anomalías temporales deben aislarse antes de planificar campañas y stock?
-- Fuentes: analytics.v_detalle_lineas_pedido
-- Relevancia: Distinguir la estacionalidad recurrente de fin de año frente a picos atípicos o lotes extraordinarios antes de dimensionar stock y compras.
-- Cautelas de calidad: Los datos de verano (en especial 2026-06) deben interpretarse con cautela por su magnitud atípica; se excluyen pedidos cancelled sin descontar reembolsos posteriores.
SELECT
    TO_CHAR(order_month, 'YYYY-MM') AS anio_mes,
    COUNT(DISTINCT order_id) AS pedidos,
    COUNT(*) AS lineas,
    SUM(quantity) AS unidades_vendidas,
    ROUND(SUM(net_line_revenue)::NUMERIC, 2) AS facturacion_neta
FROM analytics.v_detalle_lineas_pedido
WHERE order_status <> 'cancelled'
GROUP BY order_month
ORDER BY anio_mes;


-- INSIGHT 03: MARGEN BRUTO Y EFICIENCIA POR CATEGORÍA
-- Pregunta de negocio: ¿Cómo se reparten el margen bruto (k €) y el porcentaje de margen bruto sobre facturación neta (%) en todas las categorías, y qué categorías de menor rendimiento requieren mayor trabajo de mejora?
-- Fuentes: analytics.v_detalle_lineas_pedido
-- Relevancia: Detectar qué categorías sostienen el margen y cuáles operan con márgenes estrechos o vulnerables ante descuentos, costes o devoluciones.
-- Cautelas de calidad: Calculado sobre pedidos activos con facturación neta positiva; depende de la limpieza de costes unitarios, precios y descuentos aplicada en 05_transform_load.sql.
SELECT
    COALESCE(NULLIF(TRIM(category_name), ''), 'sin_categoria') AS categoria,
    COUNT(DISTINCT order_id) AS pedidos_activos,
    SUM(quantity) AS unidades_vendidas,
    ROUND(SUM(net_line_revenue)::NUMERIC, 2) AS facturacion_neta,
    ROUND((SUM(line_gross_margin) / 1000.0)::NUMERIC, 1) AS margen_bruto_k_eur,
    ROUND(
        CASE
            WHEN SUM(net_line_revenue) > 0
                THEN (SUM(line_gross_margin) / SUM(net_line_revenue)) * 100
            ELSE 0
        END::NUMERIC,
        1
    ) AS margen_bruto_pct
FROM analytics.v_detalle_lineas_pedido
WHERE order_status <> 'cancelled'
GROUP BY 1
HAVING SUM(net_line_revenue) > 0
ORDER BY margen_bruto_k_eur ASC, categoria;


-- INSIGHT 04: TIEMPOS DE ENTREGA Y VOLUMEN POR TRANSPORTISTA Y TIPO DE RUTA
-- Pregunta de negocio: ¿Cómo se distribuyen los tiempos promedio de entrega y el volumen de envíos por transportista y tipo de ruta, y dónde se concentran las mayores fricciones logísticas?
-- Fuentes: analytics.v_detalle_lineas_pedido
-- Relevancia: Evaluar el desempeño de cada transportista en rutas continentales frente a rutas insulares y detectar cuellos de botella operativos.
-- Cautelas de calidad: Considera envíos delivered con fecha válida y rutas con >= 50 envíos tras el saneamiento/imputación de fechas y transportistas en 05_transform_load.sql.
WITH envios_ruta AS (
    SELECT DISTINCT
        order_id,
        shipment_id,
        carrier,
        CASE
            WHEN is_island THEN 'Ruta insular'
            ELSE 'Ruta continental'
        END AS tipo_ruta,
        total_delivery_days
    FROM analytics.v_detalle_lineas_pedido
    WHERE order_status <> 'cancelled'
      AND shipment_id IS NOT NULL
      AND shipment_status = 'delivered'
      AND shipped_date IS NOT NULL
      AND delivered_date IS NOT NULL
      AND total_delivery_days IS NOT NULL
)
SELECT
    tipo_ruta,
    carrier,
    ROUND(AVG(total_delivery_days)::NUMERIC, 1) AS dias_promedio_entrega,
    COUNT(DISTINCT shipment_id) AS volumen_envios
FROM envios_ruta
GROUP BY tipo_ruta, carrier
HAVING COUNT(DISTINCT shipment_id) >= 50
ORDER BY tipo_ruta, dias_promedio_entrega ASC;


-- INSIGHT 05: TASA Y VOLUMEN DE PAGOS FALLIDOS POR MÉTODO DE PAGO
-- Pregunta de negocio: ¿Qué métodos de pago concentran mayor tasa de fallo (failed) y mayor volumen absoluto de pagos fallidos, y dónde está el mayor impacto sobre la conversión y el cobro?
-- Fuentes: core.payments
-- Relevancia: Distinguir métodos con alta tasa de fallo porcentual frente a métodos con gran volumen absoluto de incidencias para priorizar mejoras de checkout.
-- Cautelas de calidad: Basado en core.payments tras 05_transform_load.sql; conviene auditar en paralelo registros con importe 0.00 y su vínculo con pedidos cancelados o no completados.
SELECT
    payment_method,
    COUNT(*) AS total_pagos,
    COUNT(*) FILTER (WHERE payment_status = 'failed') AS volumen_pagos_fallidos,
    ROUND(
        (COUNT(*) FILTER (WHERE payment_status = 'failed')::NUMERIC / NULLIF(COUNT(*), 0)) * 100,
        1
    ) AS tasa_fallo_pct
FROM core.payments
WHERE payment_method IN ('transfer', 'paypal', 'card', 'bizum')
GROUP BY payment_method
ORDER BY tasa_fallo_pct DESC, volumen_pagos_fallidos DESC;


-- INSIGHT 06: POSTVENTA — DEVOLUCIONES POR CATEGORÍA Y MOTIVO
-- Pregunta de negocio: ¿Qué categorías concentran mayor volumen de devoluciones e importe reembolsado y cuáles son los principales motivos de devolución?
-- Fuentes: analytics.v_detalle_lineas_pedido, core.returns
-- Relevancia: Detectar categorías con alta fricción postventa y atacar la causa raíz según motivo (tallaje, daños en envío, retrasos o descripción).
-- Cautelas de calidad: Tener en cuenta pedidos marcados como returned sin fila en returns, devoluciones anteriores a la entrega y diferencia entre
-- importe reembolsado total y reembolsos confirmados (approved/refunded).

-- 06A. Devoluciones y reembolsos por categoría (pedidos no cancelados)
SELECT
    COALESCE(NULLIF(TRIM(parent_category_name), ''), 'sin_categoria_padre') AS categoria_padre,
    COALESCE(NULLIF(TRIM(category_name), ''), 'sin_categoria') AS categoria,
    COUNT(DISTINCT order_id) AS pedidos_activos,
    COUNT(DISTINCT return_id) FILTER (WHERE return_id IS NOT NULL) AS n_devoluciones,
    ROUND(COALESCE(SUM(refund_amount), 0)::NUMERIC, 2) AS reembolso_registrado,
    ROUND(COALESCE(SUM(confirmed_refund_amount), 0)::NUMERIC, 2) AS reembolso_confirmado,
    ROUND(SUM(line_gross_margin)::NUMERIC, 2) AS margen_bruto,
    ROUND(SUM(net_line_margin_after_returns)::NUMERIC, 2) AS margen_neto_post_devoluciones
FROM analytics.v_detalle_lineas_pedido
WHERE order_status <> 'cancelled'
GROUP BY 1, 2
HAVING COUNT(DISTINCT return_id) FILTER (WHERE return_id IS NOT NULL) > 0
ORDER BY reembolso_confirmado DESC;

-- 06B. Devoluciones e importe reembolsado por motivo (core.returns)
SELECT
    COALESCE(NULLIF(TRIM(return_reason), ''), 'sin_motivo') AS motivo_devolucion,
    COUNT(DISTINCT return_id) AS n_devoluciones,
    COUNT(DISTINCT return_id) FILTER (WHERE return_status IN ('approved', 'refunded')) AS n_devoluciones_confirmadas,
    ROUND(COALESCE(SUM(refund_amount), 0)::NUMERIC, 2) AS importe_reembolsado_total,
    ROUND(
        COALESCE(SUM(refund_amount) FILTER (WHERE return_status IN ('approved', 'refunded')), 0)::NUMERIC,
        2
    ) AS importe_reembolsado_confirmado
FROM core.returns
GROUP BY 1
ORDER BY importe_reembolsado_total DESC;

-- 06C. Cruce categoría x motivo de devolución (importe reembolsado en k € y nº de devoluciones)
SELECT
    COALESCE(NULLIF(TRIM(category_name), ''), 'sin_categoria') AS categoria,
    ROUND(SUM(CASE WHEN return_reason = 'size' THEN refund_amount ELSE 0 END) / 1000.0, 1) AS size_k_eur,
    COUNT(*) FILTER (WHERE return_reason = 'size') AS size_dev,
    ROUND(SUM(CASE WHEN return_reason = 'delayed' THEN refund_amount ELSE 0 END) / 1000.0, 1) AS delayed_k_eur,
    COUNT(*) FILTER (WHERE return_reason = 'delayed') AS delayed_dev,
    ROUND(SUM(CASE WHEN return_reason = 'not_as_described' THEN refund_amount ELSE 0 END) / 1000.0, 1) AS not_as_described_k_eur,
    COUNT(*) FILTER (WHERE return_reason = 'not_as_described') AS not_as_described_dev,
    ROUND(SUM(CASE WHEN return_reason = 'damaged' THEN refund_amount ELSE 0 END) / 1000.0, 1) AS damaged_k_eur,
    COUNT(*) FILTER (WHERE return_reason = 'damaged') AS damaged_dev,
    ROUND(SUM(CASE WHEN return_reason = 'other' OR return_reason IS NULL THEN refund_amount ELSE 0 END) / 1000.0, 1) AS other_k_eur,
    COUNT(*) FILTER (WHERE return_reason = 'other' OR return_reason IS NULL) AS other_dev,
    ROUND(SUM(refund_amount) / 1000.0, 1) AS total_k_eur,
    COUNT(*) AS total_dev
FROM analytics.v_detalle_lineas_pedido
WHERE order_status <> 'cancelled'
  AND return_id IS NOT NULL
GROUP BY 1
ORDER BY total_k_eur DESC, categoria;


-- INSIGHT 07: EVALUACIÓN DE PROVEEDORES (TOP 10 POR FACTURACIÓN NETA)
-- Pregunta de negocio: ¿Cómo se reparten la facturación neta, el margen bruto y el número de productos activos entre los 10 principales proveedores, y qué diferencias existen en su aporte por referencia?
-- Fuentes: analytics.v_detalle_lineas_pedido, core.products
-- Relevancia: Evaluar la concentración de ingresos y margen en proveedores clave y su amplitud de catálogo activo.
-- Cautelas de calidad: Calculado sobre pedidos activos; depende de la limpieza de costes, precios, descuentos y normalización de identificadores/proveedores aplicada en 05_transform_load.sql.
WITH prod_activos AS (
    SELECT
        supplier_id,
        COUNT(DISTINCT product_id) FILTER (WHERE is_active) AS prod_activos
    FROM core.products
    GROUP BY supplier_id
)
SELECT
    v.supplier_id,
    v.supplier_name,
    COALESCE(pa.prod_activos, 0) AS prod_activos,
    ROUND((SUM(v.net_line_revenue) FILTER (WHERE v.order_status <> 'cancelled') / 1000.0)::NUMERIC, 0) AS facturacion_neta_k_eur,
    ROUND((SUM(v.line_gross_margin) FILTER (WHERE v.order_status <> 'cancelled') / 1000.0)::NUMERIC, 0) AS margen_bruto_k_eur
FROM analytics.v_detalle_lineas_pedido v
LEFT JOIN prod_activos pa
    ON pa.supplier_id = v.supplier_id
GROUP BY
    v.supplier_id,
    v.supplier_name,
    pa.prod_activos
ORDER BY SUM(v.net_line_revenue) FILTER (WHERE v.order_status <> 'cancelled') DESC
LIMIT 10;


-- INSIGHT 08: CANDIDATOS A RECATEGORIZACIÓN O ACUERDOS POR GASTO ACUMULADO
-- Pregunta de negocio: ¿Cuántos clientes en segmentos inferiores (occasional y standard) ya superan o se acercan a los umbrales de gasto acumulado de segmentos superiores, y qué volumen de facturación representan?
-- Fuentes: core.customers, core.orders
-- Relevancia: Detectar compradores de alto gasto en segmentos inferiores para fidelización, recategorización o acuerdos comerciales.
-- Cautelas de calidad: Depende de la consolidación de clientes, integridad de order_total y auditoría de order_date frente a registration_date aplicadas en 05_transform_load.sql.
WITH gasto_cliente AS (
    SELECT
        c.customer_id,
        c.customer_segment,
        COALESCE(SUM(o.order_total), 0)::NUMERIC AS facturacion_acumulada
    FROM core.customers c
    INNER JOIN core.orders o
        ON o.customer_id = c.customer_id
       AND o.order_status <> 'cancelled'
    GROUP BY c.customer_id, c.customer_segment
),
clasificacion AS (
    SELECT
        customer_id,
        facturacion_acumulada,
        CASE
            WHEN customer_segment = 'occasional' AND facturacion_acumulada >= 3128.00
                THEN 'Occasional >= standard'
            WHEN customer_segment = 'standard' AND facturacion_acumulada >= 11400.00
                THEN 'Standard >= premium'
            WHEN customer_segment = 'standard'
             AND facturacion_acumulada >= (11400.00 * 0.80)
             AND facturacion_acumulada < 11400.00
                THEN 'Standard cerca de premium'
        END AS grupo_candidato
    FROM gasto_cliente
)
SELECT
    grupo_candidato,
    COUNT(*) AS clientes,
    ROUND((SUM(facturacion_acumulada) / 1000.0)::NUMERIC, 1) AS facturacion_acumulada_k_eur,
    ROUND(AVG(facturacion_acumulada)::NUMERIC, 0) AS gasto_medio_cte_eur
FROM clasificacion
WHERE grupo_candidato IS NOT NULL
GROUP BY grupo_candidato
ORDER BY clientes DESC;


-- INSIGHT 09: MARGEN BRUTO REAL VS. MARGEN OBJETIVO POR CATEGORÍA
-- Pregunta de negocio: ¿Cómo se compara el margen bruto real sobre facturación neta (%) frente al margen objetivo (target_margin_pct) en cada categoría, y dónde se producen las mayores desviaciones?
-- Fuentes: analytics.v_detalle_lineas_pedido
-- Relevancia: Evaluar si los descuentos y costes reales comprimen la rentabilidad por debajo del target_margin_pct definido en catálogo.
-- Cautelas de calidad: Calculado sobre pedidos activos; depende de la limpieza de unit_cost, unit_price, descuentos y target_margin_pct aplicada en 05_transform_load.sql.
SELECT
    COALESCE(NULLIF(TRIM(category_name), ''), 'sin_categoria') AS categoria,
    ROUND(
        CASE
            WHEN SUM(net_line_revenue) > 0
                THEN (SUM(line_gross_margin) / SUM(net_line_revenue)) * 100
            ELSE 0
        END::NUMERIC,
        1
    ) AS margen_real_pct,
    ROUND((AVG(target_margin_pct) * 100)::NUMERIC, 1) AS margen_objetivo_pct,
    ROUND(
        (
            CASE
                WHEN SUM(net_line_revenue) > 0
                    THEN (SUM(line_gross_margin) / SUM(net_line_revenue)) * 100
                ELSE 0
            END
            - (AVG(target_margin_pct) * 100)
        )::NUMERIC,
        1
    ) AS desviacion_pp
FROM analytics.v_detalle_lineas_pedido
WHERE order_status <> 'cancelled'
  AND category_name IS NOT NULL
GROUP BY 1
HAVING SUM(net_line_revenue) > 0
ORDER BY margen_real_pct DESC, categoria;