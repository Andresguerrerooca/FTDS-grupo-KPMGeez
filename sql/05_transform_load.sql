-- Objetivo:
--   Transformar datos de staging a core: limpieza, tipado, deduplicación
--   justificada y resolución de reglas de negocio. La lógica de negocio vive
--   aquí, no en Python.
-- Dependencias:
--   02 (staging con datos), 03 (tablas core), 04 (restricciones e índices,
--   incluyendo 'unknown' en preferred_channel y carrier).
-- Entradas:
--   staging.* ya cargado con pgAdmin o scripts/load_raw_data.py.
-- Salidas:
--   core.* poblado y staging.rejected_rows con trazabilidad de anomalías/descartes.
--   Este script puede reejecutarse de forma controlada mediante TRUNCATE
--   previo con RESTART IDENTITY CASCADE dentro de una transacción (BEGIN/COMMIT).
-- Autoría / equipo:
--   Grupo KPMGeez — [Pablo Sepúlveda, Mohammed Ghaith, Meysem Bentahar, Andres Guerrero, Martín Larrea]
--   Repositorio: https://github.com/Andresguerrerooca/FTDS-grupo-KPMGeez
-- TODO: para cada entidad:
--   1) decidir qué filas se descartan, se corrigen o se conservan con marca de calidad;
--   2) convertir tipos (fechas ISO, numéricos, booleanos);
--   3) normalizar categorías (mayúsculas/minúsculas, espacios);
--   4) insertar en core.
-- Documentad en el informe cada regla. No silenciéis anomalías sin dejar rastro.

BEGIN; -- Hace que el código no se guarde hasta que todo esté ejecutado con éxito.

-- 0. LIMPIEZA CONTROLADA, CUARENTENA Y FUNCIONES SEGURAS

TRUNCATE TABLE -- Vacía las tablas de core en orden seguro antes de volver a cargar.
    core.returns,
    core.shipments,
    core.payments,
    core.order_items,
    core.orders,
    core.customers,
    core.products,
    core.categories,
    core.suppliers,
    core.geography
RESTART IDENTITY CASCADE;

CREATE TABLE IF NOT EXISTS staging.rejected_rows ( -- Bandeja de cuarentena para dejar rastro de descartes y anomalías.
    rejection_id     BIGSERIAL PRIMARY KEY,
    source_table     TEXT NOT NULL,
    record_id        TEXT,
    rejection_reason TEXT NOT NULL,
    raw_payload      JSONB,
    rejected_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

TRUNCATE TABLE staging.rejected_rows RESTART IDENTITY;

CREATE OR REPLACE FUNCTION staging.try_to_date(p_text TEXT) -- Convierte textos con formato YYYY-MM-DD a DATE de forma segura.
RETURNS DATE
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
    IF p_text IS NULL OR BTRIM(p_text) !~ '^\d{4}-\d{2}-\d{2}$' THEN
        RETURN NULL;
    END IF;
    RETURN BTRIM(p_text)::DATE;
EXCEPTION WHEN OTHERS THEN
    RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION staging.try_to_numeric(p_text TEXT) -- Limpia y convierte textos numéricos de forma segura.
RETURNS NUMERIC
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    v_clean TEXT;
BEGIN
    IF p_text IS NULL OR BTRIM(p_text) = '' THEN
        RETURN NULL;
    END IF;

    v_clean := REGEXP_REPLACE(BTRIM(p_text), '[^0-9.-]', '', 'g');

    IF v_clean !~ '^-?\d+(\.\d+)?$' THEN
        RETURN NULL;
    END IF;

    RETURN v_clean::NUMERIC;
EXCEPTION WHEN OTHERS THEN
    RETURN NULL;
END;
$$;

-- 1 GEOGRAPHY

INSERT INTO core.geography ( -- Tabla de destino en core.
    geo_id, country_code, country_name, region_code,
    region_name, city_name, postal_code, is_island
)
SELECT DISTINCT ON (TRIM(geo_id)) -- Deja una fila por geo_id y limpia espacios y mayúsculas/minúsculas.
    TRIM(geo_id),
    UPPER(TRIM(country_code)),
    TRIM(country_name),
    UPPER(TRIM(region_code)),
    CASE -- Normaliza la región de Galicia.
        WHEN UPPER(TRIM(region_name)) = 'GALICIA' THEN 'Galicia'
        ELSE TRIM(region_name)
    END AS region_name,
    COALESCE( -- Si falta city_name, intenta deducirlo por postal_code; si no, 'UNKNOWN'.
        NULLIF(TRIM(city_name), ''),
        CASE TRIM(postal_code)
            WHEN '08902' THEN 'L''Hospitalet de Llobregat'
            WHEN '01002' THEN 'Vitoria-Gasteiz'
            WHEN '47002' THEN 'Valladolid'
            WHEN '18003' THEN 'Granada'
            ELSE 'UNKNOWN'
        END
    ) AS city_name,
    COALESCE( -- Si falta postal_code, resuelve el caso conocido de Tenerife o pone 'UNKNOWN'.
        NULLIF(TRIM(postal_code), ''),
        CASE WHEN TRIM(city_name) = 'Santa Cruz de Tenerife 2' THEN '38002' ELSE 'UNKNOWN' END
    ) AS postal_code,
    LOWER(TRIM(is_island)) IN ('true', 't', '1', 'yes', 'si') -- Convierte texto booleano a BOOLEAN.
FROM staging.geography
WHERE NULLIF(TRIM(geo_id), '') IS NOT NULL
  AND TRIM(geo_id) LIKE 'GEO-%'
ORDER BY TRIM(geo_id);

-- 2 SUPPLIERS

WITH suppliers_cast AS ( -- Limpia textos, convierte numéricos y deja payload para auditoría.
    SELECT
        TRIM(s.supplier_id) AS supplier_id,
        COALESCE(NULLIF(TRIM(s.supplier_name), ''), 'UNKNOWN_SUPPLIER') AS supplier_name,
        UPPER(TRIM(s.country_code)) AS country_code,
        TRIM(s.contact_email) AS contact_email,
        staging.try_to_numeric(s.lead_time_days)::INT AS lead_raw,
        COALESCE(staging.try_to_numeric(s.reliability_score), 0) AS score_raw,
        LOWER(TRIM(s.is_active)) IN ('true', 't', '1') AS is_active,
        TO_JSONB(s) AS raw_payload
    FROM staging.suppliers s
    WHERE NULLIF(TRIM(s.supplier_id), '') IS NOT NULL
),
suppliers_ranked AS ( -- Ordena por calidad de datos para elegir el mejor registro cuando hay duplicados.
    SELECT
        sc.*,
        ROW_NUMBER() OVER (
            PARTITION BY sc.supplier_id
            ORDER BY
                (sc.supplier_name <> 'UNKNOWN_SUPPLIER') DESC,
                sc.lead_raw ASC NULLS LAST,
                sc.score_raw DESC
        ) AS rn
    FROM suppliers_cast sc
),
cuarentena_suppliers AS ( -- Registra en cuarentena los supplier_id duplicados descartados.
    INSERT INTO staging.rejected_rows (source_table, record_id, rejection_reason, raw_payload)
    SELECT
        'staging.suppliers',
        sr.supplier_id,
        'supplier_id duplicado descartado tras desempate determinista',
        sr.raw_payload
    FROM suppliers_ranked sr
    WHERE sr.rn > 1
),
promedios_pais AS ( -- Calcula el lead time medio por país usando valores razonables (0..100).
    SELECT
        country_code AS pais,
        ROUND(AVG(lead_raw))::INT AS avg_lead_pais
    FROM suppliers_ranked
    WHERE rn = 1
      AND lead_raw IS NOT NULL
      AND lead_raw BETWEEN 0 AND 100
    GROUP BY country_code
)
INSERT INTO core.suppliers ( -- Inserta proveedores únicos en core.suppliers.
    supplier_id, supplier_name, country_code, contact_email,
    lead_time_days, reliability_score, is_active
)
SELECT
    sr.supplier_id,
    sr.supplier_name,
    sr.country_code,
    sr.contact_email,
    CASE -- Si lead_time_days está fuera de rango o nulo, usa la media del país (o 0).
        WHEN sr.lead_raw IS NOT NULL AND sr.lead_raw BETWEEN 0 AND 100 THEN sr.lead_raw
        ELSE COALESCE(p.avg_lead_pais, 0)
    END AS lead_time_days,
    LEAST(GREATEST(ROUND(sr.score_raw, 2), 0), 1) AS reliability_score, -- Acota fiabilidad entre 0 y 1.
    sr.is_active
FROM suppliers_ranked sr
LEFT JOIN promedios_pais p
    ON p.pais = sr.country_code
WHERE sr.rn = 1
ORDER BY sr.supplier_id;

-- 3 CATEGORIES: staging.categories -> core.categories

WITH categories_cast AS ( -- Limpia campos de categoría y convierte target_margin_pct a numérico.
    SELECT
        TRIM(c.category_id) AS category_id,
        TRIM(c.category_name) AS category_name,
        NULLIF(TRIM(c.parent_category_id), '') AS parent_category_id,
        COALESCE(staging.try_to_numeric(c.target_margin_pct)::NUMERIC(6, 4), 0) AS margin_val,
        TO_JSONB(c) AS raw_payload
    FROM staging.categories c
    WHERE NULLIF(TRIM(c.category_id), '') IS NOT NULL
),
categories_ranked AS ( -- Prioriza filas con nombre y categoría padre informada en duplicados.
    SELECT
        cc.*,
        ROW_NUMBER() OVER (
            PARTITION BY cc.category_id
            ORDER BY
                (cc.category_name IS NOT NULL AND cc.category_name <> '') DESC,
                cc.parent_category_id ASC NULLS FIRST
        ) AS rn
    FROM categories_cast cc
),
cuarentena_categories AS ( -- Deja rastro de category_id duplicados descartados.
    INSERT INTO staging.rejected_rows (source_table, record_id, rejection_reason, raw_payload)
    SELECT
        'staging.categories',
        cr.category_id,
        'category_id duplicado descartado tras desempate determinista',
        cr.raw_payload
    FROM categories_ranked cr
    WHERE cr.rn > 1
)
INSERT INTO core.categories ( -- Inserta categorías limpias en core.categories.
    category_id, category_name, parent_category_id, target_margin_pct
)
SELECT
    cr.category_id,
    cr.category_name,
    cr.parent_category_id,
    cr.margin_val
FROM categories_ranked cr
WHERE cr.rn = 1
ORDER BY cr.category_id;

-- 4 PRODUCTS: staging.products -> core.products

WITH productos_cast AS ( -- Limpia textos, infiere categoría por SKU si falta y normaliza prefijo SUP-88.
    SELECT
        TRIM(p.product_id) AS product_id,
        COALESCE(NULLIF(TRIM(p.product_name), ''), 'Producto ' || UPPER(TRIM(p.sku))) AS product_name,
        UPPER(TRIM(p.sku)) AS sku,
        COALESCE(
            NULLIF(TRIM(p.category_id), ''),
            CASE SPLIT_PART(UPPER(TRIM(p.sku)), '-', 2)
                WHEN 'EL' THEN 'CAT-01'
                WHEN 'CO' THEN 'CAT-02'
                WHEN 'HO' THEN 'CAT-03'
                WHEN 'KI' THEN 'CAT-04'
                WHEN 'FA' THEN 'CAT-05'
                WHEN 'SP' THEN 'CAT-06'
                WHEN 'BE' THEN 'CAT-07'
                WHEN 'TO' THEN 'CAT-08'
                WHEN 'BO' THEN 'CAT-09'
                WHEN 'GR' THEN 'CAT-10'
                WHEN 'PE' THEN 'CAT-11'
                WHEN 'GA' THEN 'CAT-12'
                WHEN 'BA' THEN 'CAT-13'
                WHEN 'OF' THEN 'CAT-14'
                WHEN 'OU' THEN 'CAT-15'
                WHEN 'HE' THEN 'CAT-16'
            END
        ) AS category_id_limpio,
        REGEXP_REPLACE(TRIM(p.supplier_id), '^SUP-88', 'SUP-00') AS supplier_id_limpio,
        staging.try_to_numeric(p.list_price) AS raw_list_price,
        staging.try_to_numeric(p.unit_cost) AS raw_unit_cost,
        LOWER(TRIM(p.is_active)) IN ('true', 't', '1') AS is_active,
        staging.try_to_date(p.created_date) AS created_date,
        TO_JSONB(p) AS raw_payload
    FROM staging.products p
    WHERE NULLIF(TRIM(p.product_id), '') IS NOT NULL
      AND NULLIF(TRIM(p.sku), '') IS NOT NULL
),
productos_normalizados AS ( -- Corrige errores evidentes de escala en list_price.
    SELECT
        pc.*,
        CASE
            WHEN pc.raw_list_price > 2000
                THEN ROUND(pc.raw_list_price / 100.0, 2)
            WHEN pc.raw_list_price > 200
                 AND pc.raw_unit_cost > 0
                 AND pc.raw_unit_cost <> 2500
                 AND (pc.raw_list_price / pc.raw_unit_cost) > 5
                THEN ROUND(pc.raw_list_price / 10.0, 2)
            WHEN pc.raw_list_price > 0 AND pc.raw_list_price < 1
                THEN ROUND(pc.raw_list_price * 100.0, 2)
            ELSE ROUND(COALESCE(pc.raw_list_price, 0), 2)
        END AS list_price_limpio
    FROM productos_cast pc
),
productos_ranked AS ( -- Enumera SKUs duplicados para conservar el más consistente.
    SELECT
        pn.*,
        ROW_NUMBER() OVER (
            PARTITION BY pn.sku
            ORDER BY pn.product_id ASC, pn.list_price_limpio DESC
        ) AS sku_rn
    FROM productos_normalizados pn
),
cuarentena_productos AS ( -- Envía a cuarentena SKUs duplicados y productos sin FK válida en category/supplier.
    INSERT INTO staging.rejected_rows (source_table, record_id, rejection_reason, raw_payload)
    SELECT
        'staging.products',
        pr.product_id,
        'SKU duplicado descartado (' || pr.sku || ')',
        pr.raw_payload
    FROM productos_ranked pr
    WHERE pr.sku_rn > 1
    UNION ALL
    SELECT
        'staging.products',
        pr.product_id,
        CASE
            WHEN c.category_id IS NULL THEN 'FK inválida: category_id inexistente (' || COALESCE(pr.category_id_limpio, 'NULL') || ')'
            ELSE 'FK inválida: supplier_id inexistente (' || COALESCE(pr.supplier_id_limpio, 'NULL') || ')'
        END,
        pr.raw_payload
    FROM productos_ranked pr
    LEFT JOIN core.categories c ON c.category_id = pr.category_id_limpio
    LEFT JOIN core.suppliers s  ON s.supplier_id = pr.supplier_id_limpio
    WHERE pr.sku_rn = 1
      AND (c.category_id IS NULL OR s.supplier_id IS NULL)
)
INSERT INTO core.products ( -- Inserta productos válidos y estima unit_cost si falta o viene como centinela 2500.
    product_id, product_name, sku, category_id, supplier_id,
    unit_cost, list_price, is_active, created_date
)
SELECT
    pr.product_id,
    pr.product_name,
    pr.sku,
    pr.category_id_limpio,
    pr.supplier_id_limpio,
    CASE
        WHEN pr.raw_unit_cost IS NULL
             OR pr.raw_unit_cost <= 0
             OR pr.raw_unit_cost = 2500
            THEN ROUND(pr.list_price_limpio * (1 - COALESCE(c.target_margin_pct, 0.30)), 2)
        ELSE ROUND(pr.raw_unit_cost, 2)
    END AS unit_cost,
    pr.list_price_limpio,
    pr.is_active,
    pr.created_date
FROM productos_ranked pr
INNER JOIN core.categories c ON c.category_id = pr.category_id_limpio
INNER JOIN core.suppliers s  ON s.supplier_id = pr.supplier_id_limpio
WHERE pr.sku_rn = 1
ORDER BY pr.product_id;

-- 5 CUSTOMERS

WITH orders_norm AS ( -- Normaliza prefijos de cliente, zona y canal desde pedidos para inferir pistas del cliente.
    SELECT
        REGEXP_REPLACE(
            REGEXP_REPLACE(TRIM(o.customer_id), '^CUST-77', 'CUST-00'),
            '^CUST-881', 'CUST-000'
        ) AS customer_id,
        REGEXP_REPLACE(TRIM(o.geo_id), '^GEO-(88|91)', 'GEO-00') AS geo_id,
        LOWER(TRIM(o.channel)) AS channel
    FROM staging.orders o
    WHERE NULLIF(TRIM(o.customer_id), '') IS NOT NULL
),
geo_por_cliente AS ( -- Obtiene la zona válida más frecuente por cliente en sus pedidos.
    SELECT DISTINCT ON (onr.customer_id)
        onr.customer_id,
        onr.geo_id AS geo_inferido
    FROM orders_norm onr
    INNER JOIN core.geography g ON g.geo_id = onr.geo_id
    WHERE NULLIF(onr.geo_id, '') IS NOT NULL
    GROUP BY onr.customer_id, onr.geo_id
    ORDER BY onr.customer_id, COUNT(*) DESC, onr.geo_id ASC
),
canal_por_cliente AS ( -- Obtiene el canal más habitual por cliente si no viene indicado en su ficha.
    SELECT DISTINCT ON (onr.customer_id)
        onr.customer_id,
        onr.channel AS canal_inferido
    FROM orders_norm onr
    WHERE NULLIF(onr.channel, '') IS NOT NULL
    GROUP BY onr.customer_id, onr.channel
    ORDER BY onr.customer_id, COUNT(*) DESC, onr.channel ASC
),
clientes_base AS ( -- Limpia datos de clientes; si no hay dato ni pista de canal, usa 'unknown'.
    SELECT
        TRIM(c.customer_id) AS customer_id_raw,
        REGEXP_REPLACE(
            REGEXP_REPLACE(TRIM(c.customer_id), '^CUST-77', 'CUST-00'),
            '^CUST-881', 'CUST-000'
        ) AS customer_id_limpio,
        INITCAP(TRIM(c.first_name)) AS first_name,
        INITCAP(TRIM(c.last_name)) AS last_name,
        COALESCE(
            NULLIF(LOWER(TRIM(c.email)), ''),
            LOWER(REPLACE(TRIM(c.first_name), ' ', '')) || '.' ||
            LOWER(REPLACE(TRIM(c.last_name), ' ', '')) || '.' ||
            RIGHT(
                REGEXP_REPLACE(
                    REGEXP_REPLACE(TRIM(c.customer_id), '^CUST-77', 'CUST-00'),
                    '^CUST-881', 'CUST-000'
                ),
                8
            ) || '@customer.example'
        ) AS email,
        NULLIF(TRIM(c.phone), '') AS phone,
        LOWER(TRIM(c.customer_segment)) AS customer_segment,
        staging.try_to_date(c.registration_date) AS registration_date,
        COALESCE(g_directo.geo_id, g_pedido.geo_id) AS geo_id_limpio,
        LOWER(TRIM(c.is_active)) IN ('true', 't', '1') AS is_active,
        COALESCE(NULLIF(LOWER(TRIM(c.preferred_channel)), ''), cpc.canal_inferido, 'unknown') AS preferred_channel,
        TO_JSONB(c) AS raw_payload
    FROM staging.customers c
    LEFT JOIN geo_por_cliente gpc
        ON gpc.customer_id = REGEXP_REPLACE(
            REGEXP_REPLACE(TRIM(c.customer_id), '^CUST-77', 'CUST-00'),
            '^CUST-881', 'CUST-000'
        )
    LEFT JOIN core.geography g_directo
        ON g_directo.geo_id = REGEXP_REPLACE(TRIM(c.geo_id), '^GEO-(88|91)', 'GEO-00')
    LEFT JOIN core.geography g_pedido
        ON g_pedido.geo_id = gpc.geo_inferido
    LEFT JOIN canal_por_cliente cpc
        ON cpc.customer_id = REGEXP_REPLACE(
            REGEXP_REPLACE(TRIM(c.customer_id), '^CUST-77', 'CUST-00'),
            '^CUST-881', 'CUST-000'
        )
    WHERE NULLIF(TRIM(c.customer_id), '') IS NOT NULL
),
clientes_ranked_id AS ( -- Ordena duplicados de customer_id limpio para conservar el mejor registro.
    SELECT
        cb.*,
        ROW_NUMBER() OVER (
            PARTITION BY cb.customer_id_limpio
            ORDER BY
                CASE WHEN cb.customer_id_raw LIKE 'CUST-00%' THEN 0 ELSE 1 END,
                (cb.email IS NOT NULL) DESC,
                (cb.registration_date IS NOT NULL) DESC,
                cb.customer_id_raw ASC
        ) AS id_rn
    FROM clientes_base cb
    WHERE cb.customer_id_limpio ~ '^CUST-00[0-9]+$'
      AND cb.geo_id_limpio IS NOT NULL
),
clientes_rank_identidad AS ( -- Junta únicamente cuando coinciden email y nombre completo (nombre + apellido).
    SELECT
        cri.*,
        FIRST_VALUE(cri.customer_id_limpio) OVER (
            PARTITION BY
                cri.email,
                LOWER(TRIM(cri.first_name)),
                LOWER(TRIM(cri.last_name))
            ORDER BY
                (cri.phone IS NOT NULL) DESC,
                cri.registration_date ASC NULLS LAST,
                cri.customer_id_limpio ASC
        ) AS cliente_canonico,
        ROW_NUMBER() OVER (
            PARTITION BY
                cri.email,
                LOWER(TRIM(cri.first_name)),
                LOWER(TRIM(cri.last_name))
            ORDER BY
                (cri.phone IS NOT NULL) DESC,
                cri.registration_date ASC NULLS LAST,
                cri.customer_id_limpio ASC
        ) AS ident_rn
    FROM clientes_ranked_id cri
    WHERE cri.id_rn = 1
),
cuarentena_clientes AS ( -- Registra en cuarentena clientes sin geo_id/prefijo válido y duplicados consolidados.
    INSERT INTO staging.rejected_rows (source_table, record_id, rejection_reason, raw_payload)
    SELECT
        'staging.customers',
        cb.customer_id_raw,
        CASE
            WHEN cb.customer_id_limpio !~ '^CUST-00[0-9]+$'
                THEN 'Prefijo de cliente no canónico (' || cb.customer_id_raw || ')'
            ELSE 'FK inválida: geo_id sin coincidencia en core.geography'
        END,
        cb.raw_payload
    FROM clientes_base cb
    WHERE cb.customer_id_limpio !~ '^CUST-00[0-9]+$'
       OR cb.geo_id_limpio IS NULL
    UNION ALL
    SELECT
        'staging.customers',
        cb.customer_id_raw,
        'customer_id duplicado descartado tras desempate (' || cb.customer_id_limpio || ')',
        cb.raw_payload
    FROM clientes_base cb
    JOIN clientes_ranked_id cri
      ON cri.customer_id_raw = cb.customer_id_raw
     AND cri.id_rn > 1
    UNION ALL
    SELECT
        'staging.customers',
        cri.customer_id_raw,
        'Cliente consolidado por mismo email y nombre hacia ' || cri.cliente_canonico || ' (' || cri.email || ')',
        cri.raw_payload
    FROM clientes_rank_identidad cri
    WHERE cri.ident_rn > 1
)
INSERT INTO core.customers ( -- Inserta clientes únicos consolidados sin fallar por duplicados de PK.
    customer_id, first_name, last_name, email, phone,
    customer_segment, registration_date, geo_id, is_active, preferred_channel
)
SELECT DISTINCT ON (cri.customer_id_limpio)
    cri.customer_id_limpio,
    cri.first_name,
    cri.last_name,
    cri.email,
    cri.phone,
    cri.customer_segment,
    cri.registration_date,
    cri.geo_id_limpio,
    cri.is_active,
    cri.preferred_channel
FROM clientes_rank_identidad cri
WHERE cri.ident_rn = 1
ORDER BY cri.customer_id_limpio ASC
ON CONFLICT (customer_id) DO NOTHING;

-- 6 ORDERS

WITH mapa_clientes_identidad AS ( -- Mapea IDs con mismo email y nombre completo hacia el customer_id ganador.
    WITH base_m AS (
        SELECT
            REGEXP_REPLACE(
                REGEXP_REPLACE(TRIM(c.customer_id), '^CUST-77', 'CUST-00'),
                '^CUST-881', 'CUST-000'
            ) AS customer_id_limpio,
            COALESCE(
                NULLIF(LOWER(TRIM(c.email)), ''),
                LOWER(REPLACE(TRIM(c.first_name), ' ', '')) || '.' ||
                LOWER(REPLACE(TRIM(c.last_name), ' ', '')) || '.' ||
                RIGHT(
                    REGEXP_REPLACE(
                        REGEXP_REPLACE(TRIM(c.customer_id), '^CUST-77', 'CUST-00'),
                        '^CUST-881', 'CUST-000'
                    ),
                    8
                ) || '@customer.example'
            ) AS email,
            LOWER(TRIM(c.first_name)) AS first_name_norm,
            LOWER(TRIM(c.last_name)) AS last_name_norm,
            NULLIF(TRIM(c.phone), '') AS phone,
            staging.try_to_date(c.registration_date) AS registration_date
        FROM staging.customers c
        WHERE NULLIF(TRIM(c.customer_id), '') IS NOT NULL
    )
    SELECT DISTINCT ON (bm.customer_id_limpio)
        bm.customer_id_limpio AS customer_id_origen,
        FIRST_VALUE(bm.customer_id_limpio) OVER (
            PARTITION BY bm.email, bm.first_name_norm, bm.last_name_norm
            ORDER BY
                (bm.phone IS NOT NULL) DESC,
                bm.registration_date ASC NULLS LAST,
                bm.customer_id_limpio ASC
        ) AS cliente_canonico
    FROM base_m bm
    ORDER BY bm.customer_id_limpio ASC
),
pedidos_unicos AS ( -- Deduplica por order_id y reasigna pedidos al customer_id canónico si hubo fusión.
    SELECT DISTINCT ON (TRIM(o.order_id))
        TRIM(o.order_id) AS order_id,
        COALESCE(
            mci.cliente_canonico,
            REGEXP_REPLACE(
                REGEXP_REPLACE(NULLIF(TRIM(o.customer_id), ''), '^CUST-77', 'CUST-00'),
                '^CUST-881', 'CUST-000'
            )
        ) AS customer_id_limpio,
        staging.try_to_date(o.order_date) AS order_date,
        NULLIF(LOWER(TRIM(o.order_status)), '') AS order_status_raw,
        NULLIF(LOWER(TRIM(o.channel)), '') AS channel_raw,
        REGEXP_REPLACE(TRIM(o.geo_id), '^GEO-(88|91)', 'GEO-00') AS geo_id_raw,
        COALESCE(staging.try_to_numeric(o.discount_pct), 0) AS discount_pct_raw,
        COALESCE(staging.try_to_numeric(o.shipping_fee), 0) AS shipping_fee_raw,
        TO_JSONB(o) AS raw_payload
    FROM staging.orders o
    LEFT JOIN mapa_clientes_identidad mci
        ON mci.customer_id_origen = REGEXP_REPLACE(
            REGEXP_REPLACE(NULLIF(TRIM(o.customer_id), ''), '^CUST-77', 'CUST-00'),
            '^CUST-881', 'CUST-000'
        )
    WHERE NULLIF(TRIM(o.order_id), '') IS NOT NULL
    ORDER BY
        TRIM(o.order_id),
        (staging.try_to_date(o.order_date) IS NOT NULL) DESC,
        (LOWER(TRIM(o.order_status)) IN ('delivered','shipped','paid','cancelled','returned','pending')) DESC,
        TRIM(o.customer_id) ASC NULLS LAST
),
estado_operativo AS ( -- Infiere el estado si viene nulo o inválido mirando devoluciones, envíos y pagos.
    SELECT
        pu.order_id,
        CASE
            WHEN EXISTS (
                SELECT 1 FROM staging.returns r
                WHERE REGEXP_REPLACE(TRIM(r.order_id), '^ORD-88', 'ORD-00') = pu.order_id
            ) THEN 'returned'
            WHEN EXISTS (
                SELECT 1 FROM staging.shipments s
                WHERE REGEXP_REPLACE(TRIM(s.order_id), '^ORD-88', 'ORD-00') = pu.order_id
                  AND (NULLIF(TRIM(s.delivered_date), '') IS NOT NULL
                       OR LOWER(TRIM(s.shipment_status)) = 'delivered')
            ) THEN 'delivered'
            WHEN EXISTS (
                SELECT 1 FROM staging.shipments s
                WHERE REGEXP_REPLACE(TRIM(s.order_id), '^ORD-88', 'ORD-00') = pu.order_id
            ) THEN 'shipped'
            WHEN EXISTS (
                SELECT 1 FROM staging.payments p
                WHERE REGEXP_REPLACE(TRIM(p.order_id), '^ORD-88', 'ORD-00') = pu.order_id
                  AND LOWER(TRIM(p.payment_status)) IN ('paid', 'completed', 'captured', 'succeeded')
            ) THEN 'paid'
            WHEN EXISTS (
                SELECT 1 FROM staging.payments p
                WHERE REGEXP_REPLACE(TRIM(p.order_id), '^ORD-88', 'ORD-00') = pu.order_id
                  AND LOWER(TRIM(p.payment_status)) IN ('failed', 'refunded', 'cancelled')
            ) THEN 'cancelled'
            ELSE 'pending'
        END AS status_inferido
    FROM pedidos_unicos pu
    WHERE pu.order_status_raw IS NULL
       OR pu.order_status_raw NOT IN ('delivered','shipped','paid','cancelled','returned','pending')
),
cuarentena_pedidos AS ( -- Registra pedidos sin cliente válido, sin fecha válida, sin geo_id o con estado inferido.
    INSERT INTO staging.rejected_rows (source_table, record_id, rejection_reason, raw_payload)
    SELECT
        'staging.orders',
        pu.order_id,
        CASE
            WHEN c.customer_id IS NULL
                THEN 'FK inválida: customer_id nulo o inexistente (' || COALESCE(pu.customer_id_limpio, 'NULL') || ')'
            WHEN pu.order_date IS NULL
                THEN 'order_date nula o con formato/calendario inválido'
            ELSE 'geo_id nulo o inexistente en pedido y cliente (' || COALESCE(pu.geo_id_raw, 'NULL') || ')'
        END,
        pu.raw_payload
    FROM pedidos_unicos pu
    LEFT JOIN core.customers c ON c.customer_id = pu.customer_id_limpio
    LEFT JOIN core.geography g_pedido ON g_pedido.geo_id = pu.geo_id_raw
    WHERE c.customer_id IS NULL
       OR pu.order_date IS NULL
       OR COALESCE(g_pedido.geo_id, c.geo_id) IS NULL
    UNION ALL
    SELECT
        'staging.orders',
        pu.order_id,
        'Aviso calidad: order_status nulo/inválido (' || COALESCE(pu.order_status_raw, 'NULL') || ') resuelto por evidencia operativa/pending',
        pu.raw_payload
    FROM pedidos_unicos pu
    INNER JOIN core.customers c ON c.customer_id = pu.customer_id_limpio
    LEFT JOIN core.geography g_pedido ON g_pedido.geo_id = pu.geo_id_raw
    WHERE pu.order_date IS NOT NULL
      AND COALESCE(g_pedido.geo_id, c.geo_id) IS NOT NULL
      AND (pu.order_status_raw IS NULL
           OR pu.order_status_raw NOT IN ('delivered','shipped','paid','cancelled','returned','pending'))
)
INSERT INTO core.orders ( -- Inserta pedidos válidos usando geo_id del pedido y, si falta, el del cliente.
    order_id, customer_id, order_date, order_status,
    channel, geo_id, discount_pct, shipping_fee, order_total
)
SELECT
    pu.order_id,
    c.customer_id,
    pu.order_date,
    CASE
        WHEN pu.order_status_raw IN ('delivered','shipped','paid','cancelled','returned','pending')
            THEN pu.order_status_raw
        ELSE COALESCE(eo.status_inferido, 'pending')
    END AS order_status,
    COALESCE(
        pu.channel_raw,
        NULLIF(c.preferred_channel, 'unknown'),
        'web'
    ) AS channel,
    COALESCE(g_pedido.geo_id, c.geo_id) AS geo_id,
    LEAST(GREATEST(pu.discount_pct_raw, 0), 1) AS discount_pct,
    GREATEST(pu.shipping_fee_raw, 0) AS shipping_fee,
    0.00 AS order_total
FROM pedidos_unicos pu
INNER JOIN core.customers c
    ON c.customer_id = pu.customer_id_limpio
LEFT JOIN core.geography g_pedido
    ON g_pedido.geo_id = pu.geo_id_raw
LEFT JOIN estado_operativo eo
    ON eo.order_id = pu.order_id
WHERE pu.order_date IS NOT NULL
  AND COALESCE(g_pedido.geo_id, c.geo_id) IS NOT NULL;
  
-- 7 ORDER_ITEMS: staging.order_items -> core.order_items

WITH items_limpios AS ( -- Limpia IDs, normaliza prefijos ORD-88/PRD-88 y convierte campos numéricos.
    SELECT
        TRIM(oi.order_item_id) AS order_item_id,
        REGEXP_REPLACE(TRIM(oi.order_id), '^ORD-88', 'ORD-00') AS order_id_limpio,
        REGEXP_REPLACE(TRIM(oi.product_id), '^PRD-88', 'PRD-00') AS product_id_limpio,
        staging.try_to_numeric(oi.quantity) AS q_raw,
        staging.try_to_numeric(oi.unit_price) AS up_raw,
        LEAST(
            GREATEST(
                COALESCE(staging.try_to_numeric(oi.line_discount_pct), 0),
                0
            ),
            1
        ) AS disc_limpio,
        COALESCE(staging.try_to_numeric(oi.line_total), 0) AS lt_raw,
        TO_JSONB(oi) AS raw_payload
    FROM staging.order_items oi
    WHERE NULLIF(TRIM(oi.order_item_id), '') IS NOT NULL
      AND NULLIF(TRIM(oi.order_id), '') IS NOT NULL
),
items_dedup AS ( -- Garantiza una fila única por order_item_id.
    SELECT DISTINCT ON (il.order_item_id)
        il.*
    FROM items_limpios il
    ORDER BY il.order_item_id
),
cuarentena_items AS ( -- Envía a cuarentena líneas sin producto válido o con FK rota a pedido/producto.
    INSERT INTO staging.rejected_rows (source_table, record_id, rejection_reason, raw_payload)
    SELECT
        'staging.order_items',
        id.order_item_id,
        CASE
            WHEN NULLIF(id.product_id_limpio, '') IS NULL
                 OR LOWER(id.product_id_limpio) IN ('null', 'none', 'nan')
                THEN 'product_id nulo o inválido'
            WHEN o.order_id IS NULL
                THEN 'FK inválida: order_id inexistente (' || id.order_id_limpio || ')'
            ELSE 'FK inválida: product_id inexistente (' || id.product_id_limpio || ')'
        END,
        id.raw_payload
    FROM items_dedup id
    LEFT JOIN core.orders o   ON o.order_id = id.order_id_limpio
    LEFT JOIN core.products p ON p.product_id = id.product_id_limpio
    WHERE NULLIF(id.product_id_limpio, '') IS NULL
       OR LOWER(id.product_id_limpio) IN ('null', 'none', 'nan')
       OR o.order_id IS NULL
       OR p.product_id IS NULL
),
items_calculados AS ( -- Corrige cantidades anómalas (negativos, 2500, escala > 50) y precios fuera de rango.
    SELECT
        id.order_item_id,
        id.order_id_limpio,
        id.product_id_limpio,
        CASE
            WHEN id.q_raw IS NULL OR id.q_raw = 0 THEN
                CASE
                    WHEN COALESCE(id.up_raw, 0) > 0
                     AND (1 - id.disc_limpio) > 0
                     AND ROUND(ABS(id.lt_raw) / (ABS(id.up_raw) * (1 - id.disc_limpio))) BETWEEN 1 AND 20
                        THEN ROUND(ABS(id.lt_raw) / (ABS(id.up_raw) * (1 - id.disc_limpio)))::INT
                    ELSE 1
                END
            WHEN id.q_raw < 0 THEN GREATEST(1, ROUND(ABS(id.q_raw))::INT)
            WHEN id.q_raw = 2500 THEN 25
            WHEN id.q_raw > 50 THEN GREATEST(1, ROUND(id.q_raw / 10.0)::INT)
            ELSE GREATEST(1, ROUND(id.q_raw)::INT)
        END AS quantity_limpia,
        CASE
            WHEN id.up_raw IS NULL
              OR id.up_raw <= 0
              OR (p.list_price > 0 AND (ABS(id.up_raw) < p.list_price * 0.50 OR ABS(id.up_raw) > p.list_price * 1.50))
                THEN COALESCE(NULLIF(p.list_price, 0), 0.01)
            ELSE ROUND(ABS(id.up_raw), 2)
        END AS unit_price_limpio,
        id.disc_limpio
    FROM items_dedup id
    INNER JOIN core.orders o   ON o.order_id = id.order_id_limpio
    INNER JOIN core.products p ON p.product_id = id.product_id_limpio
    WHERE NULLIF(id.product_id_limpio, '') IS NOT NULL
      AND LOWER(id.product_id_limpio) NOT IN ('null', 'none', 'nan')
)
INSERT INTO core.order_items ( -- Inserta líneas con line_total recalculado de forma consistente.
    order_item_id, order_id, product_id, quantity,
    unit_price, line_discount_pct, line_total
)
SELECT
    ic.order_item_id,
    ic.order_id_limpio,
    ic.product_id_limpio,
    ic.quantity_limpia,
    ic.unit_price_limpio,
    ic.disc_limpio,
    ROUND(ic.quantity_limpia * ic.unit_price_limpio * (1 - ic.disc_limpio), 2) AS line_total
FROM items_calculados ic
ORDER BY ic.order_item_id;

-- 8 RECONCILIACIÓN DE CABECERAS DE PEDIDOS (core.orders.order_total)

UPDATE core.orders o -- Recalcula order_total desde las líneas + descuento + envío (o corrige escala si no hay líneas).
SET order_total = CASE
    WHEN EXISTS (SELECT 1 FROM core.order_items oi WHERE oi.order_id = o.order_id) THEN
        ROUND(
            GREATEST(
                0,
                COALESCE((
                    SELECT SUM(oi.line_total)
                    FROM core.order_items oi
                    WHERE oi.order_id = o.order_id
                ), 0) * (1 - o.discount_pct) + o.shipping_fee
            ),
            2
        )
    WHEN o.order_total > 1000 THEN
        ROUND(o.order_total / 100.0, 2)
    ELSE
        ROUND(GREATEST(0, o.order_total), 2)
END;

-- 9 PAYMENTS: staging.payments -> core.payments

WITH pagos_cast AS ( -- Limpia IDs, normaliza ORD-88 y convierte fechas, importes y moneda.
    SELECT
        TRIM(py.payment_id) AS payment_id,
        REGEXP_REPLACE(TRIM(py.order_id), '^ORD-88', 'ORD-00') AS order_id_limpio,
        staging.try_to_date(py.payment_date) AS payment_date_raw,
        NULLIF(LOWER(TRIM(py.payment_method)), '') AS payment_method_raw,
        NULLIF(LOWER(TRIM(py.payment_status)), '') AS payment_status_raw,
        staging.try_to_numeric(py.amount) AS amount_raw,
        COALESCE(NULLIF(UPPER(TRIM(py.currency)), ''), 'EUR') AS currency_limpio,
        TO_JSONB(py) AS raw_payload
    FROM staging.payments py
    WHERE NULLIF(TRIM(py.payment_id), '') IS NOT NULL
),
pagos_dedup AS ( -- Conserva una fila por payment_id.
    SELECT DISTINCT ON (pc.payment_id)
        pc.*
    FROM pagos_cast pc
    ORDER BY pc.payment_id
),
metodo_cliente AS ( -- Calcula el método de pago más frecuente del cliente.
    SELECT DISTINCT ON (o.customer_id)
        o.customer_id,
        pd.payment_method_raw AS top_method
    FROM pagos_dedup pd
    INNER JOIN core.orders o
        ON o.order_id = pd.order_id_limpio
    WHERE pd.payment_method_raw IN ('card', 'paypal', 'transfer', 'bizum')
    GROUP BY o.customer_id, pd.payment_method_raw
    ORDER BY o.customer_id, COUNT(*) DESC, pd.payment_method_raw ASC
),
metodo_canal AS ( -- Calcula el método de pago más frecuente por canal como respaldo.
    SELECT DISTINCT ON (o.channel)
        o.channel,
        pd.payment_method_raw AS top_method
    FROM pagos_dedup pd
    INNER JOIN core.orders o
        ON o.order_id = pd.order_id_limpio
    WHERE pd.payment_method_raw IN ('card', 'paypal', 'transfer', 'bizum')
    GROUP BY o.channel, pd.payment_method_raw
    ORDER BY o.channel, COUNT(*) DESC, pd.payment_method_raw ASC
),
cuarentena_pagos AS ( -- Registra pagos con pedido inexistente, fecha/estado inválido o moneda no soportada.
    INSERT INTO staging.rejected_rows (source_table, record_id, rejection_reason, raw_payload)
    SELECT
        'staging.payments',
        pd.payment_id,
        CASE
            WHEN o.order_id IS NULL
                THEN 'FK inválida: order_id inexistente (' || COALESCE(pd.order_id_limpio, 'NULL') || ')'
            WHEN pd.payment_date_raw IS NULL
                THEN 'payment_date nula o con formato/calendario inválido'
            WHEN pd.payment_status_raw IS NULL
                 OR pd.payment_status_raw NOT IN ('pending', 'completed', 'failed', 'refunded')
                THEN 'payment_status inválido (' || COALESCE(pd.payment_status_raw, 'NULL') || ')'
            ELSE 'currency no soportada (' || pd.currency_limpio || ')'
        END,
        pd.raw_payload
    FROM pagos_dedup pd
    LEFT JOIN core.orders o
        ON o.order_id = pd.order_id_limpio
    WHERE o.order_id IS NULL
       OR pd.payment_date_raw IS NULL
       OR pd.payment_status_raw IS NULL
       OR pd.payment_status_raw NOT IN ('pending', 'completed', 'failed', 'refunded')
       OR pd.currency_limpio <> 'EUR'
)
INSERT INTO core.payments ( -- Inserta pagos reconciliando fecha >= pedido e importe con order_total.
    payment_id,
    order_id,
    payment_date,
    payment_method,
    payment_status,
    amount,
    currency
)
SELECT
    pd.payment_id,
    o.order_id,
    GREATEST(pd.payment_date_raw, o.order_date) AS payment_date,
    COALESCE(
        CASE
            WHEN pd.payment_method_raw IN ('card', 'paypal', 'transfer', 'bizum')
                THEN pd.payment_method_raw
            ELSE NULL
        END,
        mc.top_method,
        mcan.top_method,
        'card'
    ) AS payment_method,
    pd.payment_status_raw AS payment_status,
    ROUND(
        CASE
            WHEN pd.payment_status_raw IN ('completed', 'pending', 'refunded')
                THEN o.order_total
            WHEN pd.amount_raw IS NULL
              OR pd.amount_raw < 0
              OR pd.amount_raw = 2500
              OR (o.order_total > 0 AND pd.amount_raw > o.order_total * 2)
                THEN o.order_total
            ELSE pd.amount_raw
        END,
        2
    ) AS amount,
    pd.currency_limpio AS currency
FROM pagos_dedup pd
INNER JOIN core.orders o
    ON o.order_id = pd.order_id_limpio
LEFT JOIN metodo_cliente mc
    ON mc.customer_id = o.customer_id
LEFT JOIN metodo_canal mcan
    ON mcan.channel = o.channel
WHERE pd.payment_date_raw IS NOT NULL
  AND pd.payment_status_raw IN ('pending', 'completed', 'failed', 'refunded')
  AND pd.currency_limpio = 'EUR';

-- 10 SHIPMENTS: staging.shipments -> core.shipments

WITH envios_cast AS ( -- Limpia IDs, normaliza ORD-88 y convierte fechas, transportista y estado.
    SELECT
        TRIM(sh.shipment_id) AS shipment_id,
        REGEXP_REPLACE(TRIM(sh.order_id), '^ORD-88', 'ORD-00') AS order_id_limpio,
        staging.try_to_date(sh.shipped_date) AS shipped_date_raw,
        staging.try_to_date(sh.delivered_date) AS delivered_date_raw,
        NULLIF(LOWER(TRIM(sh.carrier)), '') AS carrier_raw,
        NULLIF(LOWER(TRIM(sh.shipment_status)), '') AS shipment_status_raw,
        NULLIF(UPPER(TRIM(sh.tracking_code)), '') AS tracking_code_raw,
        TO_JSONB(sh) AS raw_payload
    FROM staging.shipments sh
    WHERE NULLIF(TRIM(sh.shipment_id), '') IS NOT NULL
),
envios_dedup AS ( -- Conserva una fila por shipment_id.
    SELECT DISTINCT ON (ec.shipment_id)
        ec.*
    FROM envios_cast ec
    ORDER BY ec.shipment_id
),
carrier_geo_predominio AS ( -- Calcula si hay predominio claro (>= 60% con al menos 5 envíos) por geo_id; si no, 'unknown'.
    WITH stats_geo AS (
        SELECT
            o.geo_id,
            ed.carrier_raw AS carrier,
            COUNT(*) AS cnt_carrier,
            SUM(COUNT(*)) OVER (PARTITION BY o.geo_id) AS total_geo
        FROM envios_dedup ed
        INNER JOIN core.orders o
            ON o.order_id = ed.order_id_limpio
        WHERE o.geo_id IS NOT NULL
          AND ed.carrier_raw IN ('rapidex', 'correosnube', 'lentolog')
        GROUP BY o.geo_id, ed.carrier_raw
    )
    SELECT DISTINCT ON (geo_id)
        geo_id,
        CASE
            WHEN total_geo >= 5 AND (cnt_carrier::NUMERIC / NULLIF(total_geo, 0)) >= 0.60
                THEN carrier
            ELSE 'unknown'
        END AS carrier_predominante
    FROM stats_geo
    ORDER BY geo_id, cnt_carrier DESC, carrier ASC
),
cuarentena_envios AS ( -- Registra envíos sin pedido válido o con shipment_status nulo/inválido.
    INSERT INTO staging.rejected_rows (source_table, record_id, rejection_reason, raw_payload)
    SELECT
        'staging.shipments',
        ed.shipment_id,
        CASE
            WHEN o.order_id IS NULL
                THEN 'FK inválida: order_id inexistente (' || COALESCE(ed.order_id_limpio, 'NULL') || ')'
            ELSE 'shipment_status inválido o nulo (' || COALESCE(ed.shipment_status_raw, 'NULL') || ')'
        END,
        ed.raw_payload
    FROM envios_dedup ed
    LEFT JOIN core.orders o
        ON o.order_id = ed.order_id_limpio
    WHERE o.order_id IS NULL
       OR ed.shipment_status_raw IS NULL
       OR ed.shipment_status_raw NOT IN (
           'pending', 'in_transit', 'shipped', 'delivered', 'delayed', 'returned_to_sender'
       )
),
envios_fechas AS ( -- Sanea fechas de envío/entrega y aplica carrier predominante o 'unknown'.
    SELECT
        ed.shipment_id,
        o.order_id,
        o.order_date,
        ed.shipment_status_raw AS shipment_status,
        COALESCE(
            CASE
                WHEN ed.carrier_raw IN ('rapidex', 'correosnube', 'lentolog')
                    THEN ed.carrier_raw
                ELSE NULL
            END,
            cgp.carrier_predominante,
            'unknown'
        ) AS carrier,
        COALESCE(
            ed.tracking_code_raw,
            'TRK-' || REGEXP_REPLACE(UPPER(ed.shipment_id), '[^A-Z0-9]', '', 'g')
        ) AS tracking_code,
        CASE
            WHEN ed.shipment_status_raw = 'pending' AND ed.shipped_date_raw IS NULL
                THEN NULL
            WHEN ed.delivered_date_raw IS NOT NULL AND ed.shipped_date_raw IS NOT NULL
             AND ed.delivered_date_raw < ed.shipped_date_raw AND ed.delivered_date_raw >= o.order_date
                THEN GREATEST(ed.delivered_date_raw, o.order_date)
            WHEN ed.shipped_date_raw IS NOT NULL
                THEN GREATEST(ed.shipped_date_raw, o.order_date)
            WHEN ed.delivered_date_raw IS NOT NULL AND ed.delivered_date_raw >= o.order_date
                THEN o.order_date
            WHEN ed.shipment_status_raw IN ('in_transit', 'shipped', 'delivered', 'delayed', 'returned_to_sender')
                THEN o.order_date
            ELSE NULL
        END AS shipped_date_limpia,
        CASE
            WHEN ed.delivered_date_raw IS NOT NULL AND ed.shipped_date_raw IS NOT NULL
             AND ed.delivered_date_raw < ed.shipped_date_raw AND ed.delivered_date_raw >= o.order_date
                THEN ed.shipped_date_raw
            WHEN ed.delivered_date_raw IS NOT NULL
             AND (ed.delivered_date_raw < o.order_date
                  OR (ed.shipped_date_raw IS NOT NULL AND ed.delivered_date_raw < ed.shipped_date_raw))
                THEN NULL
            ELSE ed.delivered_date_raw
        END AS delivered_date_saneada
    FROM envios_dedup ed
    INNER JOIN core.orders o
        ON o.order_id = ed.order_id_limpio
    LEFT JOIN carrier_geo_predominio cgp
        ON cgp.geo_id = o.geo_id
    WHERE ed.shipment_status_raw IN (
        'pending', 'in_transit', 'shipped', 'delivered', 'delayed', 'returned_to_sender'
    )
)
INSERT INTO core.shipments ( -- Inserta envíos garantizando delivered_date >= shipped_date cuando ambas existen.
    shipment_id,
    order_id,
    shipped_date,
    delivered_date,
    carrier,
    shipment_status,
    tracking_code
)
SELECT
    ef.shipment_id,
    ef.order_id,
    ef.shipped_date_limpia AS shipped_date,
    CASE
        WHEN ef.delivered_date_saneada IS NOT NULL AND ef.shipped_date_limpia IS NOT NULL
            THEN GREATEST(ef.delivered_date_saneada, ef.shipped_date_limpia)
        ELSE ef.delivered_date_saneada
    END AS delivered_date,
    ef.carrier,
    ef.shipment_status,
    ef.tracking_code
FROM envios_fechas ef;

-- 11 RETURNS: staging.returns -> core.returns

WITH devoluciones_cast AS ( -- Limpia IDs, normaliza ORD-88 y convierte fecha e importe de reembolso.
    SELECT
        TRIM(r.return_id) AS return_id,
        REGEXP_REPLACE(TRIM(r.order_id), '^ORD-88', 'ORD-00') AS order_id_limpio,
        NULLIF(TRIM(r.order_item_id), '') AS order_item_id_limpio,
        staging.try_to_date(r.return_date) AS return_date_raw,
        NULLIF(LOWER(TRIM(r.return_reason)), '') AS return_reason_raw,
        NULLIF(LOWER(TRIM(r.return_status)), '') AS return_status_raw,
        staging.try_to_numeric(r.refund_amount) AS refund_amount_raw,
        TO_JSONB(r) AS raw_payload
    FROM staging.returns r
    WHERE NULLIF(TRIM(r.return_id), '') IS NOT NULL
),
devoluciones_dedup_id AS ( -- Conserva una fila por return_id.
    SELECT DISTINCT ON (dc.return_id)
        dc.*
    FROM devoluciones_cast dc
    ORDER BY dc.return_id
),
devoluciones_rank_item AS ( -- Evita duplicados para la misma línea de pedido priorizando el estado más avanzado.
    SELECT
        dd.*,
        ROW_NUMBER() OVER (
            PARTITION BY dd.order_id_limpio, dd.order_item_id_limpio
            ORDER BY
                CASE dd.return_status_raw
                    WHEN 'refunded'  THEN 1
                    WHEN 'approved'  THEN 2
                    WHEN 'requested' THEN 3
                    WHEN 'rejected'  THEN 4
                    ELSE 5
                END,
                dd.return_date_raw DESC NULLS LAST,
                dd.return_id ASC
        ) AS item_rn
    FROM devoluciones_dedup_id dd
    WHERE dd.order_item_id_limpio IS NOT NULL
      AND dd.return_date_raw IS NOT NULL
      AND dd.return_status_raw IN ('requested', 'approved', 'refunded', 'rejected')
),
cuarentena_devoluciones AS ( -- Registra en cuarentena devoluciones con FKs inválidas, fecha/estado malo o duplicados de línea.
    INSERT INTO staging.rejected_rows (source_table, record_id, rejection_reason, raw_payload)
    SELECT
        'staging.returns',
        dd.return_id,
        CASE
            WHEN dd.order_item_id_limpio IS NULL
                THEN 'order_item_id nulo o vacío en origen'
            WHEN oi.order_item_id IS NULL
                THEN 'FK inválida: order_item_id inexistente (' || dd.order_item_id_limpio || ')'
            WHEN o.order_id IS NULL OR oi.order_id <> o.order_id
                THEN 'FK inválida: order_id inexistente o no coincide con order_item_id (' || COALESCE(dd.order_id_limpio, 'NULL') || ')'
            WHEN dd.return_date_raw IS NULL
                THEN 'return_date nula o con formato/calendario inválido'
            ELSE 'return_status inválido o nulo (' || COALESCE(dd.return_status_raw, 'NULL') || ')'
        END,
        dd.raw_payload
    FROM devoluciones_dedup_id dd
    LEFT JOIN core.order_items oi
        ON oi.order_item_id = dd.order_item_id_limpio
    LEFT JOIN core.orders o
        ON o.order_id = dd.order_id_limpio
    WHERE dd.order_item_id_limpio IS NULL
       OR oi.order_item_id IS NULL
       OR o.order_id IS NULL
       OR oi.order_id <> o.order_id
       OR dd.return_date_raw IS NULL
       OR dd.return_status_raw IS NULL
       OR dd.return_status_raw NOT IN ('requested', 'approved', 'refunded', 'rejected')
    UNION ALL
    SELECT
        'staging.returns',
        dri.return_id,
        'Devolución duplicada para el mismo order_item_id (' || dri.order_item_id_limpio || ')',
        dri.raw_payload
    FROM devoluciones_rank_item dri
    INNER JOIN core.order_items oi
        ON oi.order_item_id = dri.order_item_id_limpio
    INNER JOIN core.orders o
        ON o.order_id = dri.order_id_limpio
       AND oi.order_id = o.order_id
    WHERE dri.item_rn > 1
)
INSERT INTO core.returns ( -- Inserta devoluciones saneando fecha >= pedido y topando reembolso al importe de la línea.
    return_id,
    order_id,
    order_item_id,
    return_date,
    return_reason,
    return_status,
    refund_amount
)
SELECT
    dri.return_id,
    o.order_id,
    oi.order_item_id,
    GREATEST(dri.return_date_raw, o.order_date) AS return_date,
    CASE
        WHEN dri.return_reason_raw IN ('size', 'delayed', 'not_as_described', 'damaged', 'other')
            THEN dri.return_reason_raw
        ELSE 'other'
    END AS return_reason,
    dri.return_status_raw AS return_status,
    ROUND(
        CASE
            WHEN dri.return_status_raw = 'rejected'
                THEN 0.00
            WHEN dri.refund_amount_raw IS NULL
                THEN ROUND(oi.line_total * (1 - o.discount_pct), 2)
            WHEN oi.line_total > 0
             AND ABS(dri.refund_amount_raw) > ROUND(oi.line_total * (1 - o.discount_pct), 2)
                THEN ROUND(oi.line_total * (1 - o.discount_pct), 2)
            ELSE ABS(dri.refund_amount_raw)
        END,
        2
    ) AS refund_amount
FROM devoluciones_rank_item dri
INNER JOIN core.order_items oi
    ON oi.order_item_id = dri.order_item_id_limpio
INNER JOIN core.orders o
    ON o.order_id = dri.order_id_limpio
   AND oi.order_id = o.order_id
WHERE dri.item_rn = 1;

-- 12 AUDITORÍA FINAL DE CONTEOS

SELECT 'core.geography' AS tabla, COUNT(*) AS filas FROM core.geography
UNION ALL SELECT 'core.suppliers', COUNT(*) FROM core.suppliers
UNION ALL SELECT 'core.categories', COUNT(*) FROM core.categories
UNION ALL SELECT 'core.products', COUNT(*) FROM core.products
UNION ALL SELECT 'core.customers', COUNT(*) FROM core.customers
UNION ALL SELECT 'core.orders', COUNT(*) FROM core.orders
UNION ALL SELECT 'core.order_items', COUNT(*) FROM core.order_items
UNION ALL SELECT 'core.payments', COUNT(*) FROM core.payments
UNION ALL SELECT 'core.shipments', COUNT(*) FROM core.shipments
UNION ALL SELECT 'core.returns', COUNT(*) FROM core.returns
UNION ALL SELECT 'staging.rejected_rows', COUNT(*) FROM staging.rejected_rows;

COMMIT; -- Confirma y guarda todos los cambios de la transacción.

