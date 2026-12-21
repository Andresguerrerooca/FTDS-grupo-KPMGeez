import os
import warnings
from dotenv import load_dotenv
import matplotlib.pyplot as plt
from matplotlib.patches import Patch
import numpy as np
import pandas as pd
import psycopg

warnings.filterwarnings("ignore", category=UserWarning, message="pandas only supports SQLAlchemy")

load_dotenv()

os.makedirs("docs/img", exist_ok=True)

# Paleta ejecutiva sobria y coherente
AZUL_PRINCIPAL = "#1E3A8A"
AZUL_SECUNDARIO = "#2563EB"
TEAL_ACENTO = "#0F766E"
TEAL_CLARO = "#14B8A6"
GRIS_NEUTRO = "#64748B"
GRIS_OSCURO = "#334155"
AMBAR_ALERTA = "#D97706"
ROJO_RIESGO = "#DC2626"
VERDE_POSITIVO = "#15803D"
TEXTO_PRINCIPAL = "#0F172A"

plt.rcParams["figure.facecolor"] = "white"
plt.rcParams["axes.facecolor"] = "#FAFBFD"
plt.rcParams["axes.edgecolor"] = "#CBD5E1"
plt.rcParams["axes.linewidth"] = 0.8
plt.rcParams["axes.spines.top"] = False
plt.rcParams["axes.spines.right"] = False
plt.rcParams["font.size"] = 10

conn = psycopg.connect(
    host=os.getenv("DB_HOST", "localhost"),
    port=int(os.getenv("DB_PORT", "5432")),
    dbname=os.getenv("DB_NAME", "ecommerce_course"),
    user=os.getenv("DB_USER", "postgres"),
    password=os.getenv("DB_PASSWORD", ""),
)

# Insight 01: Concentración geográfica de facturación neta (M €)
sql_01_pais = """
SELECT
    order_country_name,
    ROUND(SUM(net_line_revenue)::NUMERIC, 2) AS fact_neta
FROM analytics.v_detalle_lineas_pedido
WHERE order_status <> 'cancelled'
  AND order_country_name IS NOT NULL
GROUP BY order_country_name
ORDER BY fact_neta DESC;
"""
sql_01_espana_reg = """
SELECT
    order_region_name,
    ROUND(SUM(net_line_revenue)::NUMERIC, 2) AS fact_neta
FROM analytics.v_detalle_lineas_pedido
WHERE order_status <> 'cancelled'
  AND LOWER(TRIM(order_country_name)) IN ('spain', 'españa')
  AND order_region_name IS NOT NULL
GROUP BY order_region_name
ORDER BY fact_neta DESC
LIMIT 10;
"""
df_01_pais = pd.read_sql_query(sql_01_pais, conn).iloc[::-1]
df_01_es_reg = pd.read_sql_query(sql_01_espana_reg, conn).iloc[::-1]

fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(15.8, 6.0))

p_m = df_01_pais["fact_neta"] / 1e6
max_p = max(p_m.max(), 0.1)
ax1.barh(df_01_pais["order_country_name"], p_m, color=AZUL_PRINCIPAL, height=0.6)
ax1.set_xlim(0, max_p * 1.24)
for i, val in enumerate(p_m):
    ax1.text(val + max_p * 0.015, i, f"{val:.2f} M €", va="center", fontsize=8.4, fontweight="bold", color=TEXTO_PRINCIPAL)
ax1.set_xlabel("Facturación neta (M €)")
ax1.set_title("Facturación neta por país (M €)", fontsize=11.5, fontweight="bold", pad=10)
ax1.grid(axis="x", linestyle="--", alpha=0.45)

es_m = df_01_es_reg["fact_neta"] / 1e6
max_es = max(es_m.max(), 0.01)
ax2.barh(df_01_es_reg["order_region_name"], es_m, color=TEAL_ACENTO, height=0.6)
ax2.set_xlim(0, max_es * 1.24)
for i, val in enumerate(es_m):
    ax2.text(val + max_es * 0.015, i, f"{val:.2f} M €", va="center", fontsize=8.4, fontweight="bold", color=TEXTO_PRINCIPAL)
ax2.set_xlabel("Facturación neta en España (M €)")
ax2.set_title("Top 10 regiones en España (M €)", fontsize=11.5, fontweight="bold", pad=10)
ax2.grid(axis="x", linestyle="--", alpha=0.45)

fig.suptitle(
    "Insight 01 · España concentra la facturación y Andalucía, Cataluña y C. Valenciana lideran",
    fontsize=13.2,
    fontweight="bold",
    y=0.98,
)
fig.text(
    0.5,
    0.925,
    "Pedidos no cancelados · Unidades en millones de euros (M €)",
    ha="center",
    fontsize=9.5,
    color=GRIS_OSCURO,
)
plt.tight_layout(rect=[0, 0, 1, 0.89])
plt.savefig("docs/img/insight_01.png", dpi=180, bbox_inches="tight")
plt.close()

# Insight 02: Evolución cronológica mensual (M €) y top categorías en meses clave (M €)
sql_02_serie = """
SELECT
    TO_CHAR(DATE_TRUNC('month', order_date), 'YYYY-MM') AS anio_mes,
    DATE_TRUNC('month', order_date)::DATE AS fecha_mes,
    ROUND(SUM(net_line_revenue)::NUMERIC, 2) AS facturacion_neta
FROM analytics.v_detalle_lineas_pedido
WHERE order_status <> 'cancelled'
  AND order_date IS NOT NULL
GROUP BY
    TO_CHAR(DATE_TRUNC('month', order_date), 'YYYY-MM'),
    DATE_TRUNC('month', order_date)::DATE
ORDER BY fecha_mes;
"""

sql_02_cat_mes = """
SELECT
    TO_CHAR(DATE_TRUNC('month', order_date), 'YYYY-MM') AS anio_mes,
    DATE_TRUNC('month', order_date)::DATE AS fecha_mes,
    category_name,
    ROUND(SUM(net_line_revenue)::NUMERIC, 2) AS facturacion_neta
FROM analytics.v_detalle_lineas_pedido
WHERE order_status <> 'cancelled'
  AND order_date IS NOT NULL
  AND category_name IS NOT NULL
GROUP BY
    TO_CHAR(DATE_TRUNC('month', order_date), 'YYYY-MM'),
    DATE_TRUNC('month', order_date)::DATE,
    category_name
ORDER BY fecha_mes;
"""

df_02_serie = pd.read_sql_query(sql_02_serie, conn)
df_02_cat = pd.read_sql_query(sql_02_cat_mes, conn)

serie_m = df_02_serie["facturacion_neta"] / 1e6

# Tomar los 8 meses con mayor facturación neta para que el heatmap sea legible
top_meses_02 = (
    df_02_serie.sort_values("facturacion_neta", ascending=False)
    .head(8)
    .sort_values("fecha_mes")["anio_mes"]
    .tolist()
)
top_cats_02 = (
    df_02_cat.groupby("category_name")["facturacion_neta"]
    .sum()
    .sort_values(ascending=False)
    .head(8)
    .index
)

piv_02 = (
    df_02_cat[
        df_02_cat["category_name"].isin(top_cats_02)
        & df_02_cat["anio_mes"].isin(top_meses_02)
    ]
    .pivot(index="category_name", columns="anio_mes", values="facturacion_neta")
    .reindex(index=top_cats_02, columns=top_meses_02, fill_value=0)
) / 1e6

fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(16.0, 6.0), gridspec_kw={"width_ratios": [1.25, 1.0]})

x_idx = np.arange(len(df_02_serie))
ax1.plot(x_idx, serie_m, color=AZUL_PRINCIPAL, linewidth=2.1, marker="o", markersize=3.8)
ax1.fill_between(x_idx, serie_m, color=AZUL_SECUNDARIO, alpha=0.14)

paso_xticks = max(1, len(df_02_serie) // 10)
ax1.set_xticks(x_idx[::paso_xticks])
ax1.set_xticklabels(df_02_serie["anio_mes"].iloc[::paso_xticks], rotation=35, ha="right", fontsize=8.2)
ax1.set_ylim(0, max(serie_m.max() * 1.18, 0.1))
ax1.set_ylabel("Facturación neta (M €)")
ax1.set_xlabel("Periodo (Año-Mes)")
ax1.set_title("Serie mensual completa (M €)", fontsize=11.5, fontweight="bold", pad=10)
ax1.grid(axis="y", linestyle="--", alpha=0.45)

im = ax2.imshow(piv_02.values, cmap="Blues", aspect="auto")
ax2.set_xticks(np.arange(len(piv_02.columns)))
ax2.set_xticklabels(piv_02.columns, rotation=35, ha="right", fontsize=8.2)
ax2.set_yticks(np.arange(len(piv_02.index)))
ax2.set_yticklabels(piv_02.index, fontsize=8.8)
ax2.set_xlabel("Meses de mayor facturación")
ax2.set_title("Top 8 categorías en meses pico (M €)", fontsize=11.5, fontweight="bold", pad=10)

umbral_02 = piv_02.values.max() * 0.68
for i in range(piv_02.shape[0]):
    for j in range(piv_02.shape[1]):
        val = piv_02.values[i, j]
        txt_col = "white" if val >= umbral_02 else TEXTO_PRINCIPAL
        ax2.text(j, i, f"{val:.2f}", ha="center", va="center", fontsize=7.5, fontweight="bold", color=txt_col)

cbar = fig.colorbar(im, ax=ax2, shrink=0.92)
cbar.set_label("Facturación neta (M €)")

fig.suptitle(
    "Insight 02 · El volumen despega en 2023 con picos en verano y fin de año",
    fontsize=12.8,
    fontweight="bold",
    y=0.98,
)
fig.text(
    0.5,
    0.922,
    "Pedidos no cancelados · Todas las cifras expresadas en millones de euros (M €)",
    ha="center",
    fontsize=9.3,
    color=GRIS_OSCURO,
)
plt.tight_layout(rect=[0, 0, 1, 0.89])
plt.savefig("docs/img/insight_02.png", dpi=180, bbox_inches="tight")
plt.close()

# Insight 03: Todas las categorías — Margen bruto (k €) y eficiencia porcentual (%)
sql_03 = """
SELECT
    COALESCE(NULLIF(TRIM(category_name), ''), 'sin_categoria') AS categoria,
    ROUND(SUM(net_line_revenue)::NUMERIC, 2) AS fact_neta,
    ROUND(SUM(line_gross_margin)::NUMERIC, 2) AS margen_bruto,
    ROUND(
        CASE
            WHEN SUM(net_line_revenue) > 0
                THEN (SUM(line_gross_margin) / SUM(net_line_revenue)) * 100
            ELSE 0
        END::NUMERIC,
        1
    ) AS pct_margen_bruto
FROM analytics.v_detalle_lineas_pedido
WHERE order_status <> 'cancelled'
  AND category_name IS NOT NULL
GROUP BY 1
HAVING SUM(net_line_revenue) > 0
ORDER BY margen_bruto ASC;
"""
df_03 = pd.read_sql_query(sql_03, conn)

n_cats_03 = len(df_03)
alto_fig_03 = max(6.2, n_cats_03 * 0.46)
fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(15.0, alto_fig_03))

mb_03_k = df_03["margen_bruto"] / 1e3
max_mb03 = max(mb_03_k.max(), 0.5)
min_mb03 = min(0.0, mb_03_k.min())
colores_mb03 = [ROJO_RIESGO if v < 0 else AZUL_PRINCIPAL for v in mb_03_k]

ax1.barh(df_03["categoria"], mb_03_k, color=colores_mb03, height=0.62)
ax1.axvline(0, color=TEXTO_PRINCIPAL, linewidth=0.9)
ax1.set_xlim(min_mb03 - max_mb03 * 0.14, max_mb03 * 1.24)
for i, val in enumerate(mb_03_k):
    if val >= 0:
        ax1.text(
            val + max_mb03 * 0.015,
            i,
            f"{val:,.1f} k €",
            va="center",
            fontsize=8.0,
            fontweight="bold",
            color=TEXTO_PRINCIPAL,
        )
    else:
        ax1.text(
            val - max_mb03 * 0.015,
            i,
            f"{val:,.1f} k €",
            va="center",
            ha="right",
            fontsize=8.0,
            fontweight="bold",
            color=ROJO_RIESGO,
        )
ax1.set_xlabel("Margen bruto (miles de euros / k €)")
ax1.set_title("Margen bruto por categoría — Todas (k €)", fontsize=11.5, fontweight="bold", pad=10)
ax1.grid(axis="x", linestyle="--", alpha=0.45)

pct_03 = df_03["pct_margen_bruto"]
max_pct03 = max(pct_03.max(), 5.0)
min_pct03 = min(0.0, pct_03.min())
colores_pct = [
    ROJO_RIESGO if p < 0 else (AMBAR_ALERTA if p < 25 else TEAL_ACENTO)
    for p in pct_03
]

ax2.barh(df_03["categoria"], pct_03, color=colores_pct, height=0.62)
ax2.axvline(0, color=TEXTO_PRINCIPAL, linewidth=0.9)
ax2.set_xlim(min_pct03 - max_pct03 * 0.12, max_pct03 * 1.22)
for i, val in enumerate(pct_03):
    if val >= 0:
        ax2.text(
            val + max_pct03 * 0.015,
            i,
            f"{val:.1f}%",
            va="center",
            fontsize=8.0,
            fontweight="bold",
            color=TEXTO_PRINCIPAL,
        )
    else:
        ax2.text(
            val - max_pct03 * 0.015,
            i,
            f"{val:.1f}%",
            va="center",
            ha="right",
            fontsize=8.0,
            fontweight="bold",
            color=ROJO_RIESGO,
        )
ax2.set_xlabel("Margen bruto sobre facturación neta (%)")
ax2.set_title("Eficiencia de margen bruto — Todas (%)", fontsize=11.5, fontweight="bold", pad=10)
ax2.grid(axis="x", linestyle="--", alpha=0.45)

leyenda_03 = [
    Patch(facecolor=TEAL_ACENTO, label="Eficiencia ≥ 25%"),
    Patch(facecolor=AMBAR_ALERTA, label="Eficiencia < 25% (revisar)"),
    Patch(facecolor=ROJO_RIESGO, label="Margen bruto negativo"),
]
ax2.legend(handles=leyenda_03, frameon=True, facecolor="white", fontsize=8.0, loc="lower right")

fig.suptitle(
    "Insight 03 · Mapa completo de margen bruto (k €) y eficiencia (%) en todas las categorías",
    fontsize=12.8,
    fontweight="bold",
    y=0.98,
)
fig.text(
    0.5,
    0.935,
    "Pedidos activos · Ordenadas de menor a mayor margen bruto para priorizar mejoras en las más débiles",
    ha="center",
    fontsize=9.3,
    color=GRIS_OSCURO,
)
plt.tight_layout(rect=[0, 0, 1, 0.91])
plt.savefig("docs/img/insight_03.png", dpi=180, bbox_inches="tight")
plt.close()

# Insight 04: Operativa logística — Rapidez de entrega y volumen por ruta (en k envíos)
sql_04 = """
SELECT
    TRIM(carrier) AS carrier,
    CASE WHEN is_island THEN 'Ruta insular' ELSE 'Ruta continental' END AS tipo_ruta,
    COUNT(DISTINCT shipment_id) AS n_envios,
    ROUND(
        AVG(total_delivery_days) FILTER (
            WHERE shipment_status = 'delivered' AND total_delivery_days IS NOT NULL
        )::NUMERIC,
        1
    ) AS dias_entrega_delivered
FROM analytics.v_detalle_lineas_pedido
WHERE shipment_id IS NOT NULL
  AND carrier IS NOT NULL
  AND LOWER(TRIM(carrier)) NOT IN ('unknown', '')
GROUP BY TRIM(carrier), is_island
HAVING COUNT(DISTINCT shipment_id) >= 50
ORDER BY dias_entrega_delivered ASC NULLS LAST;
"""
df_04 = pd.read_sql_query(sql_04, conn)
df_04["etiqueta"] = df_04["carrier"] + " · " + df_04["tipo_ruta"]

fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(14.4, 5.6))

max_d = max(df_04["dias_entrega_delivered"].dropna().max(), 1.0)
ax1.barh(df_04["etiqueta"], df_04["dias_entrega_delivered"], color=AZUL_PRINCIPAL, height=0.6)
ax1.set_xlim(0, max_d * 1.24)
for i, (_, r) in enumerate(df_04.iterrows()):
    val_txt = f"{r['dias_entrega_delivered']} días" if pd.notna(r["dias_entrega_delivered"]) else "N/D"
    x_pos = r["dias_entrega_delivered"] if pd.notna(r["dias_entrega_delivered"]) else 0
    ax1.text(x_pos + max_d * 0.02, i, val_txt, va="center", fontsize=8.4, fontweight="bold", color=TEXTO_PRINCIPAL)
ax1.set_xlabel("Días promedio hasta entrega (envíos delivered)")
ax1.set_title("Días de entrega por ruta", fontsize=11.5, fontweight="bold", pad=10)
ax1.grid(axis="x", linestyle="--", alpha=0.45)

df_04_vol = df_04.sort_values("n_envios", ascending=True)
env_k = df_04_vol["n_envios"] / 1e3
max_env_k = max(env_k.max(), 0.1)
ax2.barh(df_04_vol["etiqueta"], env_k, color=TEAL_ACENTO, height=0.6)
ax2.set_xlim(0, max_env_k * 1.24)
for i, val in enumerate(env_k):
    ax2.text(val + max_env_k * 0.02, i, f"{val:.1f} k", va="center", fontsize=8.4, fontweight="bold", color=TEXTO_PRINCIPAL)
ax2.set_xlabel("Envíos gestionados (miles / k)")
ax2.set_title("Volumen de envíos por ruta (k)", fontsize=11.5, fontweight="bold", pad=10)
ax2.grid(axis="x", linestyle="--", alpha=0.45)

fig.suptitle(
    "Insight 04 · Las rutas insulares elevan los plazos y lentolog alcanza 17,8 días",
    fontsize=12.8,
    fontweight="bold",
    y=0.98,
)
fig.text(
    0.5,
    0.922,
    "Rutas con >= 50 envíos · Plazo sobre entregas completadas con fecha válida",
    ha="center",
    fontsize=9.3,
    color=GRIS_OSCURO,
)
plt.tight_layout(rect=[0, 0, 1, 0.89])
plt.savefig("docs/img/insight_04.png", dpi=180, bbox_inches="tight")
plt.close()

# Insight 05: Fricción de cobro por método de pago (en k pagos fallidos y %)
sql_05 = """
SELECT
    COALESCE(NULLIF(TRIM(payment_method), ''), 'sin_metodo') AS metodo,
    COUNT(*) AS total_pagos,
    COUNT(*) FILTER (WHERE payment_status = 'failed') AS pagos_fallidos,
    ROUND(
        (COUNT(*) FILTER (WHERE payment_status = 'failed')::NUMERIC / NULLIF(COUNT(*), 0)) * 100,
        1
    ) AS pct_fallidos
FROM core.payments
GROUP BY 1
ORDER BY pct_fallidos DESC;
"""
df_05 = pd.read_sql_query(sql_05, conn)

fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(13.8, 5.5))
colores_05 = [ROJO_RIESGO if m.lower() == "transfer" else GRIS_OSCURO for m in df_05["metodo"]]

max_p = max(df_05["pct_fallidos"].max(), 1.0)
ax1.bar(df_05["metodo"], df_05["pct_fallidos"], color=colores_05, width=0.46)
ax1.set_ylim(0, max_p * 1.22)
for i, (_, r) in enumerate(df_05.iterrows()):
    ax1.text(
        i,
        r["pct_fallidos"] + max_p * 0.02,
        f"{r['pct_fallidos']}%",
        ha="center",
        fontsize=8.5,
        fontweight="bold",
        color=TEXTO_PRINCIPAL,
    )
ax1.set_ylabel("% de pagos en estado 'failed'")
ax1.set_title("Tasa de fallo (%) por método de pago", fontsize=11.5, fontweight="bold", pad=10)
ax1.grid(axis="y", linestyle="--", alpha=0.45)

fall_k = df_05["pagos_fallidos"] / 1e3
max_fk = max(fall_k.max(), 0.1)
ax2.bar(df_05["metodo"], fall_k, color=colores_05, width=0.46)
ax2.set_ylim(0, max_fk * 1.25)
for i, val in enumerate(fall_k):
    ax2.text(i, val + max_fk * 0.02, f"{val:.1f} k", ha="center", fontsize=8.5, fontweight="bold", color=TEXTO_PRINCIPAL)
ax2.set_ylabel("Pagos fallidos (miles / k)")
ax2.set_title("Volumen de pagos fallidos por método (k)", fontsize=11.5, fontweight="bold", pad=10)
ax2.grid(axis="y", linestyle="--", alpha=0.45)

fig.suptitle(
    "Insight 05 · Transfer concentra el mayor fallo relativo (17,3%) y volumen (8,4 k)",
    fontsize=12.8,
    fontweight="bold",
    y=0.98,
)
fig.text(
    0.5,
    0.922,
    "Fuente: core.payments · Tasa en % y volumen en miles de pagos fallidos (k)",
    ha="center",
    fontsize=9.3,
    color=GRIS_OSCURO,
)
plt.tight_layout(rect=[0, 0, 1, 0.89])
plt.savefig("docs/img/insight_05.png", dpi=180, bbox_inches="tight")
plt.close()

# Insight 06: Postventa — Devoluciones por categoría y por motivo (en k €)
sql_06_cat = """
SELECT
    COALESCE(NULLIF(TRIM(category_name), ''), 'sin_categoria') AS categoria,
    COUNT(DISTINCT return_id) FILTER (WHERE return_id IS NOT NULL) AS n_devoluciones,
    ROUND(COALESCE(SUM(confirmed_refund_amount), 0)::NUMERIC, 2) AS reembolso_confirmado
FROM analytics.v_detalle_lineas_pedido
WHERE order_status <> 'cancelled'
GROUP BY 1
HAVING COUNT(DISTINCT return_id) FILTER (WHERE return_id IS NOT NULL) > 0
ORDER BY reembolso_confirmado DESC
LIMIT 8;
"""
sql_06_motivos = """
SELECT
    COALESCE(NULLIF(TRIM(r.return_reason), ''), 'sin_motivo') AS motivo,
    COUNT(DISTINCT r.return_id) AS n_devoluciones,
    ROUND(COALESCE(SUM(r.refund_amount), 0)::NUMERIC, 2) AS importe_reembolsado
FROM core.returns r
GROUP BY 1
ORDER BY importe_reembolsado DESC;
"""
df_06_cat = pd.read_sql_query(sql_06_cat, conn).iloc[::-1]
df_06_mot = pd.read_sql_query(sql_06_motivos, conn).iloc[::-1]

fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(14.6, 5.6))

cat_k = df_06_cat["reembolso_confirmado"] / 1e3
max_cat_k = max(cat_k.max(), 0.5)
ax1.barh(df_06_cat["categoria"], cat_k, color=ROJO_RIESGO, height=0.6)
ax1.set_xlim(0, max_cat_k * 1.38)
for i, (_, r) in enumerate(df_06_cat.iterrows()):
    val_k = r["reembolso_confirmado"] / 1e3
    ax1.text(
        val_k + max_cat_k * 0.015,
        i,
        f"{val_k:,.1f} k € ({int(r['n_devoluciones']):,} dev.)",
        va="center",
        fontsize=8.0,
        fontweight="bold",
        color=TEXTO_PRINCIPAL,
    )
ax1.set_xlabel("Reembolso confirmado (k €)")
ax1.set_title("Reembolso por categoría (k € | n.º dev.)", fontsize=11.5, fontweight="bold", pad=10)
ax1.grid(axis="x", linestyle="--", alpha=0.45)

mot_k = df_06_mot["importe_reembolsado"] / 1e3
max_mot_k = max(mot_k.max(), 0.5)
ax2.barh(df_06_mot["motivo"], mot_k, color=AZUL_PRINCIPAL, height=0.6)
ax2.set_xlim(0, max_mot_k * 1.38)
for i, (_, r) in enumerate(df_06_mot.iterrows()):
    val_k = r["importe_reembolsado"] / 1e3
    ax2.text(
        val_k + max_mot_k * 0.015,
        i,
        f"{val_k:,.1f} k € ({int(r['n_devoluciones']):,} dev.)",
        va="center",
        fontsize=8.0,
        fontweight="bold",
        color=TEXTO_PRINCIPAL,
    )
ax2.set_xlabel("Importe reembolsado (k €)")
ax2.set_title("Reembolso por motivo (k € | n.º dev.)", fontsize=11.5, fontweight="bold", pad=10)
ax2.grid(axis="x", linestyle="--", alpha=0.45)

fig.suptitle(
    "Insight 06 · Fashion lidera el reembolso por categoría y size / delayed dominan los motivos",
    fontsize=12.8,
    fontweight="bold",
    y=0.98,
)
fig.text(
    0.5,
    0.922,
    "Importe en miles de euros (k €) · Entre paréntesis, conteo exacto de devoluciones (dev.)",
    ha="center",
    fontsize=9.3,
    color=GRIS_OSCURO,
)
plt.tight_layout(rect=[0, 0, 1, 0.89])
plt.savefig("docs/img/insight_06.png", dpi=180, bbox_inches="tight")
plt.close()

# Insight 07: Proveedores — Facturación neta y margen bruto (en k €)
sql_07 = """
SELECT
    supplier_id || ' · ' || LEFT(supplier_name, 14) || CASE WHEN LENGTH(supplier_name) > 14 THEN '…' ELSE '' END AS proveedor,
    COUNT(DISTINCT product_id) AS n_productos,
    ROUND(SUM(net_line_revenue) FILTER (WHERE order_status <> 'cancelled')::NUMERIC, 2) AS facturacion_neta,
    ROUND(SUM(line_gross_margin) FILTER (WHERE order_status <> 'cancelled')::NUMERIC, 2) AS margen_bruto
FROM analytics.v_detalle_lineas_pedido
GROUP BY supplier_id, supplier_name
HAVING SUM(net_line_revenue) FILTER (WHERE order_status <> 'cancelled') > 0
ORDER BY facturacion_neta DESC
LIMIT 10;
"""
df_07 = pd.read_sql_query(sql_07, conn).iloc[::-1]

fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(15.0, 5.6))

fact_k_07 = df_07["facturacion_neta"] / 1e3
max_fact_07 = max(fact_k_07.max(), 1.0)
ax1.barh(df_07["proveedor"], fact_k_07, color=AZUL_PRINCIPAL, height=0.6)
ax1.set_xlim(0, max_fact_07 * 1.38)
for i, (_, r) in enumerate(df_07.iterrows()):
    val_k = r["facturacion_neta"] / 1e3
    ax1.text(
        val_k + max_fact_07 * 0.015,
        i,
        f"{val_k:,.0f} k € ({int(r['n_productos'])} prod.)",
        va="center",
        fontsize=8.0,
        fontweight="bold",
        color=TEXTO_PRINCIPAL,
    )
ax1.set_xlabel("Facturación neta (k €)")
ax1.set_title("Facturación neta y catálogo (k €)", fontsize=11.5, fontweight="bold", pad=10)
ax1.grid(axis="x", linestyle="--", alpha=0.45)

df_07_mb = df_07.sort_values("margen_bruto", ascending=True)
mb_k_07 = df_07_mb["margen_bruto"] / 1e3
max_mb_k = max(mb_k_07.max(), 1.0)
ax2.barh(df_07_mb["proveedor"], mb_k_07, color=TEAL_ACENTO, height=0.6)
ax2.set_xlim(0, max_mb_k * 1.30)
for i, val in enumerate(mb_k_07):
    ax2.text(val + max_mb_k * 0.015, i, f"{val:,.0f} k €", va="center", fontsize=8.2, fontweight="bold", color=TEXTO_PRINCIPAL)
ax2.set_xlabel("Margen bruto (k €)")
ax2.set_title("Margen bruto por proveedor (k €)", fontsize=11.5, fontweight="bold", pad=10)
ax2.grid(axis="x", linestyle="--", alpha=0.45)

fig.suptitle(
    "Insight 07 · Top 10 proveedores: facturación concentrada y margen alineado al volumen",
    fontsize=12.8,
    fontweight="bold",
    y=0.98,
)
fig.text(
    0.5,
    0.922,
    "Pedidos activos · Unidades en miles de euros (k €) y número de productos activos (prod.)",
    ha="center",
    fontsize=9.3,
    color=GRIS_OSCURO,
)
plt.tight_layout(rect=[0, 0, 1, 0.89])
plt.savefig("docs/img/insight_07.png", dpi=180, bbox_inches="tight")
plt.close()

# Insight 08: Acuerdos y recategorización de clientes (facturación en k €)
sql_08 = """
SELECT
    c.customer_id,
    c.customer_segment,
    COALESCE(SUM(o.order_total) FILTER (WHERE o.order_status <> 'cancelled'), 0) AS gasto_activo
FROM core.customers c
LEFT JOIN core.orders o ON o.customer_id = c.customer_id
GROUP BY c.customer_id, c.customer_segment;
"""
df_08 = pd.read_sql_query(sql_08, conn)

med_std = df_08[df_08["customer_segment"] == "standard"]["gasto_activo"].median()
med_prem = df_08[df_08["customer_segment"] == "premium"]["gasto_activo"].median()

std_sobre_prem = df_08[(df_08["customer_segment"] == "standard") & (df_08["gasto_activo"] >= med_prem)]
std_cerca_prem = df_08[
    (df_08["customer_segment"] == "standard")
    & (df_08["gasto_activo"] >= med_prem * 0.8)
    & (df_08["gasto_activo"] < med_prem)
]
occ_sobre_std = df_08[(df_08["customer_segment"] == "occasional") & (df_08["gasto_activo"] >= med_std)]

resumen_08 = pd.DataFrame(
    {
        "grupo": [
            f"Occasional ≥ standard\n(umbral {med_std:,.0f} €)",
            f"Standard cerca de premium\n(80%–100% de {med_prem:,.0f} €)",
            f"Standard ≥ premium\n(umbral {med_prem:,.0f} €)",
        ],
        "n_clientes": [len(occ_sobre_std), len(std_cerca_prem), len(std_sobre_prem)],
        "fact_k_eur": [
            occ_sobre_std["gasto_activo"].sum() / 1e3,
            std_cerca_prem["gasto_activo"].sum() / 1e3,
            std_sobre_prem["gasto_activo"].sum() / 1e3,
        ],
    }
)

fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(14.0, 5.5))
max_n = max(resumen_08["n_clientes"].max(), 1)
ax1.bar(resumen_08["grupo"], resumen_08["n_clientes"], color=[TEAL_ACENTO, AMBAR_ALERTA, AZUL_PRINCIPAL], width=0.45)
ax1.set_ylim(0, max_n * 1.24)
for i, r in resumen_08.iterrows():
    ax1.text(
        i,
        r["n_clientes"] + max_n * 0.025,
        f"{int(r['n_clientes'])} clientes\n({r['fact_k_eur']:,.1f} k €)",
        ha="center",
        fontsize=8.5,
        fontweight="bold",
        color=TEXTO_PRINCIPAL,
    )
ax1.set_ylabel("Número de clientes")
ax1.set_title("Clientes candidatos por umbral", fontsize=11.5, fontweight="bold", pad=10)
ax1.grid(axis="y", linestyle="--", alpha=0.45)

max_k = max(resumen_08["fact_k_eur"].max(), 1.0)
ax2.bar(resumen_08["grupo"], resumen_08["fact_k_eur"], color=[TEAL_CLARO, "#F59E0B", AZUL_SECUNDARIO], width=0.45)
ax2.set_ylim(0, max_k * 1.24)
for i, r in resumen_08.iterrows():
    ticket_med = (r["fact_k_eur"] * 1e3 / r["n_clientes"]) if r["n_clientes"] > 0 else 0
    ax2.text(
        i,
        r["fact_k_eur"] + max_k * 0.025,
        f"{r['fact_k_eur']:,.1f} k €\n(~{ticket_med:,.0f} €/cte)",
        ha="center",
        fontsize=8.5,
        fontweight="bold",
        color=TEXTO_PRINCIPAL,
    )
ax2.set_ylabel("Facturación acumulada (k €)")
ax2.set_title("Facturación y gasto medio por cliente (k €)", fontsize=11.5, fontweight="bold", pad=10)
ax2.grid(axis="y", linestyle="--", alpha=0.45)

fig.suptitle(
    "Insight 08 · 290 clientes en tramos inferiores superan umbrales de segmento superior",
    fontsize=12.8,
    fontweight="bold",
    y=0.98,
)
fig.text(
    0.5,
    0.922,
    "Gasto acumulado en pedidos activos · Umbrales calculados sobre la mediana de gasto por segmento",
    ha="center",
    fontsize=9.3,
    color=GRIS_OSCURO,
)
plt.tight_layout(rect=[0, 0, 1, 0.89])
plt.savefig("docs/img/insight_08.png", dpi=180, bbox_inches="tight")
plt.close()

# Insight 09: Margen objetivo vs. margen real por categoría (%)
sql_09 = """
SELECT
    COALESCE(NULLIF(TRIM(category_name), ''), 'sin_categoria') AS categoria,
    ROUND((AVG(target_margin_pct) * 100)::NUMERIC, 2) AS margen_objetivo_pct,
    ROUND(
        CASE
            WHEN SUM(net_line_revenue) > 0
                THEN (SUM(line_gross_margin) / SUM(net_line_revenue)) * 100
            ELSE 0
        END::NUMERIC,
        2
    ) AS margen_real_pct
FROM analytics.v_detalle_lineas_pedido
WHERE order_status <> 'cancelled'
  AND category_name IS NOT NULL
GROUP BY 1
HAVING SUM(net_line_revenue) > 0
ORDER BY margen_objetivo_pct DESC
LIMIT 12;
"""
df_09 = pd.read_sql_query(sql_09, conn).iloc[::-1]

fig, ax = plt.subplots(figsize=(13.0, 6.0))
y9 = np.arange(len(df_09))
h9 = 0.36

ax.barh(y9 + h9 / 2, df_09["margen_objetivo_pct"], height=h9, color=GRIS_NEUTRO, label="Margen objetivo (%)")
ax.barh(y9 - h9 / 2, df_09["margen_real_pct"], height=h9, color=TEAL_ACENTO, label="Margen real (%)")

max_m9 = max(df_09["margen_objetivo_pct"].max(), df_09["margen_real_pct"].max(), 1.0)
min_m9 = min(0.0, df_09["margen_real_pct"].min())
ax.set_xlim(min_m9 - 10, max_m9 * 1.22)
ax.axvline(0, color=TEXTO_PRINCIPAL, linewidth=0.9)

for i, (_, r) in enumerate(df_09.iterrows()):
    obj_v = r["margen_objetivo_pct"]
    real_v = r["margen_real_pct"]
    ax.text(obj_v + max_m9 * 0.012, i + h9 / 2, f"{obj_v:.1f}%", va="center", fontsize=8.0, color=GRIS_OSCURO)
    if real_v >= 0:
        ax.text(
            real_v + max_m9 * 0.012,
            i - h9 / 2,
            f"{real_v:.1f}%",
            va="center",
            fontsize=8.0,
            fontweight="bold",
            color=VERDE_POSITIVO,
        )
    else:
        ax.text(
            real_v - 1.0,
            i - h9 / 2,
            f"{real_v:.1f}%",
            va="center",
            ha="right",
            fontsize=8.0,
            fontweight="bold",
            color=ROJO_RIESGO,
        )

ax.set_yticks(y9)
ax.set_yticklabels(df_09["categoria"])
ax.set_xlabel("Margen (%)")
ax.set_title(
    "Insight 09 · Solo home supera su margen objetivo y el resto queda por debajo",
    fontsize=12.8,
    fontweight="bold",
    pad=24,
)
fig.text(
    0.5,
    0.905,
    "Margen objetivo (target_margin_pct) vs. margen bruto real sobre facturación neta en pedidos activos (%)",
    ha="center",
    fontsize=9.3,
    color=GRIS_OSCURO,
)
ax.grid(axis="x", linestyle="--", alpha=0.45)
ax.legend(frameon=True, facecolor="white", fontsize=8.5, loc="lower right")
plt.tight_layout(rect=[0, 0, 1, 0.88])
plt.savefig("docs/img/insight_09.png", dpi=180, bbox_inches="tight")
plt.close()

conn.close()
print("Listo: gráficas 01 a 09 generadas en docs/img/")