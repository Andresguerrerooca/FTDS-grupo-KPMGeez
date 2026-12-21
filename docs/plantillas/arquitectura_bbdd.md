## 1. Identificación

- Equipo: Grupo KPMGeez
- Integrantes: Pablo Sepúlveda, Mohammed Ghaith, Meysem Bentahar, Andrés Guerrero, Martín Larrea
- Repositorio: https://github.com/Andresguerrerooca/FTDS-grupo-KPMGeez
- Motor: PostgreSQL (`ecommerce_course`, ejecutado en pgAdmin y `python scripts/run_sql_pipeline.py`)

## 2. Capas o esquemas

| Esquema | Propósito | Qué entra | Qué sale |
| --- | --- | --- | --- |
| staging | Recibir los datos en bruto sin que fallen por formatos o errores, y registrar incidencias/rechazos | Ficheros de origen (CSV y Excel) en columnas `TEXT` sin restricciones estrictas en la carga inicial | Tablas crudas `staging.*` intactas para auditar y `staging.rejected_rows` con el registro de rechazos/incidencias |
| core | Construir el modelo relacional limpio, tipado y validado con reglas de integridad | Filas desde `staging.*` sometidas a normalización, deduplicación, resolución de claves e integridad referencial | 10 tablas tipadas y validadas en `core.*` (`PK`, `FK`, `CHECK` e índices), listas para consultar y agregar |
| analytics | Exponer vistas listas para análisis SQL y cuadro de mandos sin repetir lógica de negocio | Tablas limpias y relacionadas de `core.*` cruzadas y agregadas en vistas SQL (`sql/06_views.sql`) | 8 vistas en `analytics.*` (2 de detalle y 6 agregadas) consumidas por `08_eda_insights.sql` y base para Streamlit (Entrega 2) |

## 3. Tablas

| Tabla | Esquema | Grano (una fila es…) | Propósito |
| --- | --- | --- | --- |
| `geography` | core | Una ubicación geográfica normalizada (país, región, ciudad, código postal y condición insular) | Catálogo de ubicaciones para clientes y pedidos |
| `suppliers` | core | Un proveedor de catálogo con su plazo de entrega y fiabilidad de referencia | Identificar proveedores, plazos estimados y fiabilidad |
| `categories` | core | Una categoría de producto con su jerarquía y margen objetivo (`target_margin_pct`) | Clasificar productos y contrastar margen real frente a objetivo |
| `products` | core | Un producto único del catálogo tras la limpieza y deduplicación por `sku` | Catálogo limpio de productos, costes, precios y vínculos a categoría/proveedor |
| `customers` | core | Un cliente deduplicado con segmento, fecha de alta, ubicación y canal preferido | Registrar clientes y analizar recurrencia, gasto y segmentos |
| `orders` | core | Una cabecera de pedido con fecha, estado, canal, descuentos, envío y total reconciliado | Representar cada pedido y su importe/estado consolidado |
| `order_items` | core | Una línea de detalle de pedido (producto, cantidad, precio, descuento y total de línea) | Detallar artículos, cantidades e importes vendidos en cada pedido |
| `payments` | core | Un registro de pago asociado a un pedido (`payment_method`, `payment_status`, `amount`, `currency`) | Controlar métodos, estados e importes de cobro por pedido |
| `shipments` | core | Un envío logístico asociado a un pedido (`shipped_date`, `delivered_date`, `carrier`, `shipment_status`) | Medir tiempos de preparación, tránsito y entrega por transportista y ruta |
| `returns` | core | Una devolución asociada a una línea de pedido (`order_item_id`) y su pedido (`order_id`) | Registrar motivos, estados e importes reembolsados en postventa |
| `rejected_rows` | staging | Una fila o incidencia rechazada/auditada durante la transformación hacia `core` | Conservar trazabilidad de filas descartadas o anómalas sin perder evidencia |

## 4. Claves y cardinalidades

Cada tabla en `core` tiene su clave primaria (`PK`) única y las relaciones se construyen con claves foráneas (`FK`), principalmente de cardinalidad `1:N` (una fila en la tabla padre puede asociarse a varias en la hija):

- **`core.geography`:** `PK (geo_id)`. Relación `1:N` con `core.customers (geo_id)` y `core.orders (geo_id)`.
- **`core.suppliers`:** `PK (supplier_id)`. Relación `1:N` con `core.products (supplier_id)`.
- **`core.categories`:** `PK (category_id)`. Autorreferencia `1:N` con `core.categories (parent_category_id)` (jerarquía padre/hija) y relación `1:N` con `core.products (category_id)`.
- **`core.products`:** `PK (product_id)`. Relaciones `N:1` hacia `core.categories (category_id)` y `core.suppliers (supplier_id)`; relación `1:N` con `core.order_items (product_id)`.
- **`core.customers`:** `PK (customer_id)`. Relación `N:1` hacia `core.geography (geo_id)`; relación `1:N` con `core.orders (customer_id)`.
- **`core.orders`:** `PK (order_id)`. Relaciones `N:1` hacia `core.customers (customer_id)` y `core.geography (geo_id)`; relaciones `1:N` con `core.order_items (order_id)`, `core.payments (order_id)`, `core.shipments (order_id)` y `core.returns (order_id)`.
- **`core.order_items`:** `PK (order_item_id)`. Relaciones `N:1` hacia `core.orders (order_id)` y `core.products (product_id)`; relación `1:N` con `core.returns (order_item_id)`.
- **`core.payments`:** `PK (payment_id)`. Relación `N:1` hacia `core.orders (order_id)`.
- **`core.shipments`:** `PK (shipment_id)`. Relación `N:1` hacia `core.orders (order_id)`.
- **`core.returns`:** `PK (return_id)`. Relaciones `N:1` hacia `core.orders (order_id)` y `core.order_items (order_item_id)`.

## 5. Diagrama entidad-relación

Diagrama ER del esquema `core` obtenido en pgAdmin (`image_19c50e.jpg`). En el documento final conviene insertar la imagen directamente y acompañarla de esta lectura:

- **Bloque maestro / dimensiones:** `geography`, `suppliers`, `categories` y `products` aportan los catálogos de referencia (ubicaciones, proveedores, categorías y productos únicos). `categories` incluye una autorreferencia (`parent_category_id`) para su jerarquía.
- **Bloque transaccional y postventa:** `customers` se vincula con `geography` y genera `orders`; a partir de `orders` cuelgan `order_items`, `payments`, `shipments` y `returns` (estas últimas enlazadas también a `order_items` cuando aplica), siguiendo relaciones `1:N` coherentes con `03_create_core_tables.sql` y `04_constraints_indexes.sql`.

## 6. Limpieza y tipado

| Problema observado | Evidencia (query) | Decisión | Dónde se aplica |
| --- | --- | --- | --- |
| Columnas en `TEXT` con nulos, fechas inválidas o textos numéricos que fallarían al convertir directamente | Controles de formato, nulos y casteo en `sql/07_quality_checks.sql` sobre `staging.*` | Usar funciones seguras (`staging.try_to_date` para `YYYY-MM-DD` y `staging.try_to_numeric` limpiando caracteres no numéricos) y tipar columnas en `core` (`DATE`, `NUMERIC`, `INTEGER`, `BOOLEAN`, `VARCHAR`, `CHAR`) | `03_create_core_tables.sql` y `05_transform_load.sql` |
| Ubicaciones (`geography`): ciudades faltantes en códigos postales conocidos (`08902`, `01002`, `47002`, `18003`), CP faltante en `Santa Cruz de Tenerife 2` (`38002`), `'GALICIA'` en mayúsculas, espacios, booleanos en texto y duplicados por `geo_id` | Controles de auditoría en `sql/07_quality_checks.sql` sobre `staging.geography` | Deduplicar por `geo_id` (`DISTINCT ON`), aplicar `TRIM`/`UPPER`, normalizar `'GALICIA'` -> `'Galicia'`, deducir ciudad/CP faltantes (o `'UNKNOWN'`) y convertir `is_island` a `BOOLEAN` | `sql/05_transform_load.sql` (bloque `1 GEOGRAPHY`) |
| Proveedores (`suppliers`): nombres vacíos, países en minúsculas, `supplier_id` duplicados, `lead_time_days` fuera de `0..100` o nulo y fiabilidad fuera de `[0, 1]` | Controles de auditoría en `sql/07_quality_checks.sql` sobre `staging.suppliers` | Desempatar duplicados priorizando mejor calidad de datos y enviar descartados a `staging.rejected_rows`; usar `'UNKNOWN_SUPPLIER'` si falta nombre; imputar `lead_time_days` con la media del país (o `0`) y acotar `reliability_score` a `[0, 1]` | `sql/05_transform_load.sql` (bloque `2 SUPPLIERS` y `staging.rejected_rows`) |
| Categorías (`categories`): espacios, `parent_category_id` vacío, `target_margin_pct` nulo o no numérico y `category_id` duplicados | Controles de auditoría en `sql/07_quality_checks.sql` sobre `staging.categories` | Aplicar `TRIM`, convertir `parent_category_id` vacío a `NULL`, desempatar duplicados enviando descartados a `staging.rejected_rows` y convertir `target_margin_pct` (`0` por defecto si falta) | `sql/05_transform_load.sql` (bloque `3 CATEGORIES` y `staging.rejected_rows`) |
| Productos (`products`): nombres vacíos, `category_id` vacío, prefijos `SUP-88`, precios de lista desfasados de escala (`> 2000` / 100, `> 200` con ratio vs coste `> 5` / 10, `< 1` * 100), costes nulos/negativos/centinela `2500`, SKUs duplicados y FKs rotas | Controles de auditoría en `sql/07_quality_checks.sql` sobre `staging.products` | Generar `'Producto ' || sku` si falta nombre, deducir `category_id` desde las dos letras del `sku`, reemplazar `^SUP-88` por `SUP-00`, ajustar escala de `list_price`, enviar SKUs duplicados y FKs inválidas a `staging.rejected_rows` e imputar `unit_cost` (`<= 0`, nulo o `2500`) con `list_price * (1 - target_margin_pct)` (o `0.30`) | `sql/05_transform_load.sql` (bloque `4 PRODUCTS` y `staging.rejected_rows`) |
| Clientes (`customers`): prefijos no canónicos (`CUST-77`, `CUST-881`, `GEO-(88|91)`), emails vacíos o repetidos, `geo_id` o `preferred_channel` faltantes, duplicados por `customer_id` o por mismo email + nombre completo y `geo_id` sin cruce | Controles de auditoría en `sql/07_quality_checks.sql` sobre `staging.customers` | Normalizar prefijos y `INITCAP`/minúsculas, reconstruir emails faltantes (`nombre.apellido.ultimos8@customer.example`), inferir `geo_id` y `preferred_channel` desde `staging.orders` (con `'unknown'` si no hay canal), desempatar y consolidar duplicados enviando descartes/consolidaciones a `staging.rejected_rows` | `sql/05_transform_load.sql` (bloque `5 CUSTOMERS` y `staging.rejected_rows`) |
| Pedidos (`orders`): prefijos `ORD-88`, `CUST-77`/`881`, `GEO-(88|91)`, `customer_id` o `geo_id` inexistentes, fechas inválidas, estados nulos/fuera de catálogo, descuentos/envíos fuera de rango y `order_total` inicial | Controles de auditoría en `sql/07_quality_checks.sql` sobre `staging.orders` | Reasignar a cliente canónico si hubo fusión, deduplicar por `order_id`, enviar pedidos sin cliente/fecha/ubicación válida a `staging.rejected_rows`, inferir `order_status` por evidencia operativa (`returns`, `shipments`, `payments`) o `'pending'` (registrando aviso en `rejected_rows`), imputar canal/geografía desde el cliente, acotar `discount_pct` a `[0, 1]` y `shipping_fee >= 0` e inicializar `order_total` en `0.00` | `sql/05_transform_load.sql` (bloque `6 ORDERS` y `staging.rejected_rows`) |
| Líneas de pedido (`order_items`): prefijos `ORD-88`/`PRD-88`, `product_id` nulo/inválido, FKs rotas a `orders`/`products`, cantidades nulas/`0`/negativas/`2500`/desescaladas (`> 50` / 10), precios unitarios nulos/`<= 0`/fuera de `[0.50 * list_price, 1.50 * list_price]` y `line_total` descuadrado | Controles de auditoría en `sql/07_quality_checks.sql` sobre `staging.order_items` | Enviar líneas inválidas o huérfanas a `staging.rejected_rows`, deduplicar por `order_item_id`, imputar/corregir `quantity` y `unit_price` (apoyándose en `list_price` y margen cuando aplica) y recalcular `line_total = ROUND(quantity * unit_price * (1 - line_discount_pct), 2)` | `sql/05_transform_load.sql` (bloque `7 ORDER_ITEMS` y `staging.rejected_rows`) |
| Reconciliación de pedidos (`orders.order_total`): totales de cabecera pendientes o no cuadrados con líneas, descuentos y envío | Controles de cuadre financiero en `sql/07_quality_checks.sql` | Recalcular `order_total` en `core.orders` como `GREATEST(0, SUM(line_total) * (1 - discount_pct) + shipping_fee)` cuando hay líneas, o ajustar escala/no negatividad si no hay líneas | `sql/05_transform_load.sql` (bloque `8 RECONCILIACIÓN DE CABECERAS DE PEDIDOS`) |
| Pagos (`payments`), envíos (`shipments`) y devoluciones (`returns`): `ORD-88`, FKs rotas, fechas nulas/anteriores al pedido o inconsistentes (`delivered_date < shipped_date`), métodos/transportistas/estados/motivos/monedas inválidos, importes negativos/centinela `2500`/excesivos, `tracking_code` vacío y devoluciones duplicadas por línea | Controles de auditoría en `sql/07_quality_checks.sql` sobre pagos, envíos y devoluciones | Enviar registros inválidos/huérfanos o devoluciones duplicadas de línea a `staging.rejected_rows`; imputar `payment_method` (moda cliente/canal/`'card'`), `amount` (`o.order_total` según regla), `currency` (`'EUR'`), `carrier` (predominio por `geo_id` o `'unknown'`), `tracking_code` (`TRK-...`), fechas coherentes (`GREATEST` / saneo) y `refund_amount` topado a la línea (`0.00` si `rejected`), conservando casos sensibles (como pagos a `0.00` o desfases auditados) como cautelas | `sql/05_transform_load.sql` (bloques `9 PAYMENTS`, `10 SHIPMENTS`, `11 RETURNS` y `staging.rejected_rows`) |

## 7. Vistas

| Vista | Grano | Pregunta que responde | Usuarios previstos |
| --- | --- | --- | --- |
| `analytics.v_detalle_lineas_pedido` | Una línea de pedido (`order_item_id`) enriquecida con pedido, cliente, geografía, producto, categoría, proveedor, ruta, envío y devolución | ¿Qué se vende, quién compra, por qué rutas/zonas viajan los artículos y dónde se generan devoluciones y márgenes por línea? | Equipo de análisis (`08_eda_insights.sql`) y consultas base de Streamlit |
| `analytics.v_detalle_financiero_pedidos` | Un pedido (`order_id`) con sus líneas agregadas, descuentos, envío, `order_total`, COGS, devoluciones, pagos y tiempos logísticos/de cobro | ¿Cómo se comportan ingresos, descuentos, costes, márgenes antes/después de devoluciones, pagos y plazos por pedido? | Equipo de análisis (`08_eda_insights.sql`) y consultas base de Streamlit |
| `analytics.v_estacionalidad_pedidos_categorias` | Año, mes, país, región, insularidad (`is_island`), categoría padre y categoría | ¿Cómo varían por mes, zona/islas y categoría los pedidos activos, unidades, ingresos netos y devoluciones? | Equipo de análisis y dashboard de Streamlit (Entrega 2) |
| `analytics.v_rendimiento_margen_productos` | Un producto (`product_id`) con su categoría, proveedor y estado activo | ¿Qué productos aportan más margen neto y cuáles tienen bajo margen, poca rotación o mayor tasa de devolución? | Dirección, compras/catálogo y dashboard de Streamlit |
| `analytics.v_eficiencia_repartidores_envios` | Transportista (`carrier`), país de origen, destino/región e insularidad (`is_island`) | ¿Qué repartidores y rutas cumplen mejor en entregas, retrasos, tiempos y tarifas, y qué impacto tiene la insularidad? | Operaciones/logística y dashboard de Streamlit |
| `analytics.v_liquidez_metodos_pago` | Método y estado de pago, segmento de cliente y canal | ¿Cómo se comportan los métodos de pago en importes cobrados/pendientes/fallidos, días de cobro y margen por pedido? | Finanzas/dirección y dashboard de Streamlit |
| `analytics.v_clientes_volumen_acuerdos` | Cliente (`customer_id`) con segmento, canal, ubicación e insularidad | ¿Qué clientes concentran mayor volumen de compra, gasto y margen neto para valorar acuerdos o fidelización? | Dirección comercial/cuentas y dashboard de Streamlit |
| `analytics.v_eficiencia_categoria_producto` | Categoría padre, categoría y producto (`product_id`) | ¿Cómo rinde cada producto frente al margen objetivo (`target_margin_pct`) de su categoría en margen, entrega y devoluciones? | Categoría/producto, compras y dashboard de Streamlit |

## 8. Índices, restricciones y otras decisiones

- **Claves primarias (`PK`) y foráneas (`FK`):** Se definen las 10 claves primarias en `core` y las 12 claves foráneas hacia las tablas padre (incluyendo la autorreferencia en `categories` y el enlace de `returns` a `orders` y `order_items`) para asegurar la integridad referencial y las cardinalidades del modelo (`1:N`).
- **Restricciones `CHECK`:** Se aplican validaciones de dominio en campos clave (prefijos de IDs, importes, cantidades, precios, costes y envíos no negativos, porcentajes en `[0, 1]`, dominios de estados/canales/métodos/transportistas/motivos y coherencia de fechas en envíos), evitando que entren datos fuera de rango en `core`.
- **Índices justificados:** PostgreSQL crea índice automático sobre las `PK`, por lo que se añaden índices B-Tree únicamente sobre claves foráneas y columnas de filtro/agrupación frecuentes en tablas transaccionales (`orders`, `order_items`, `payments`, `shipments`, `returns`) y dimensiones relevantes (`customers`, `products`), sin crear índices «por si acaso» que encarezcan la carga y el espacio.
- **Qué se dejó fuera y por qué:**
  - No se impuso `UNIQUE` estricto sobre columnas de negocio como `email` o `sku` en la definición de tabla sin antes tratar duplicados/casos reales, para no bloquear registros legítimos o perder trazabilidad al cargar.
  - No se crearon índices en columnas de baja selectividad o sin uso analítico claro para no penalizar `INSERT` y mantenimiento.
  - No se borró ni sobrescribió la evidencia cruda de `staging.*`, y los rechazos/incidencias de transformación se registraron en `staging.rejected_rows`.
- **Otras decisiones técnicas:** Toda la transformación y lógica de negocio reside en SQL (no en Python), y los scripts se diseñaron para ejecutarse tanto uno a uno en pgAdmin (sin `\i` ni `\copy`) como mediante `python scripts/run_sql_pipeline.py`.

## 9. Orden de ejecución y reproducibilidad

Para recrear la base de datos desde cero de forma reproducible, el orden de trabajo es el siguiente:

1. Crear la base de datos vacía en PostgreSQL (`ecommerce_course`).
2. Colocar los ficheros fuente en `data/raw/` (obtenidos por el canal de datos del curso, nunca subidos a Git).
3. Ejecutar los scripts numerados en orden:
   - `01_create_schemas.sql` (creación de esquemas `staging`, `core`, `analytics`).
   - `02_create_staging_tables.sql` (tablas en `staging`) y carga de los ficheros en `staging.*`.
   - `03_create_core_tables.sql` (tablas tipadas de `core`).
   - `04_constraints_indexes.sql` (`PK`, `FK`, `CHECK` e índices).
   - `05_transform_load.sql` (transformación, limpieza, cuarentena en `staging.rejected_rows` y carga en `core.*`).
   - `06_views.sql` (vistas analíticas en `analytics.*`).
   - `07_quality_checks.sql` (consultas de auditoría de calidad sobre `staging` y `core`, sin modificar tablas).
   - `08_eda_insights.sql` (8 consultas reproducibles de *insights* de negocio).
4. **Por qué `04` va antes de `05`:** Aplicar `PK`, `FK`, `CHECK` e índices en `04_constraints_indexes.sql` sobre las tablas vacías de `core` antes de cargar los datos en `05_transform_load.sql` hace que PostgreSQL actúe como barrera de seguridad (*fail-fast*), detectando al momento cualquier registro duplicado, huérfano o fuera de dominio durante la carga.
5. **Orden de vaciado y carga dentro de `05_transform_load.sql`:**
   - **Vaciado (`TRUNCATE ... RESTART IDENTITY CASCADE`, hija → padre):**
     `returns` → `shipments` → `payments` → `order_items` → `orders` → `customers` → `products` → `categories` → `suppliers` → `geography`.
   - **Carga (`INSERT INTO core.*`, padre → hijo):**
     `geography` → `suppliers` → `categories` → `products` → `customers` → `orders` → `order_items` → *(reconciliación de `core.orders.order_total`)* → `payments` → `shipments` → `returns`.
   - Así se garantiza que, al insertar cada tabla hija, todas las claves primarias de las tablas padre de las que depende ya existen en `core`.
## 10. Limitaciones

- **Origen sintético y reglas de saneamiento:** Los datos provienen de un escenario sintético con incidencias de origen (nulos, duplicados, escalas alteradas, desfases de fechas o estados). Varias imputaciones y reconciliaciones son reglas de negocio deterministas sobre datos incompletos, por lo que no equivalen a datos contables/operativos auditados en producción.
- **Casos sensibles conservados como cautelas:** Existen anomalías que no se han sobrescrito ni borrado (como casos de pagos a importe `0.00`, desfases temporales o picos atípicos) y que condicionan ciertas métricas.
- **Impacto en la Entrega 2 (Streamlit):** El cuadro de mandos debe conectarse directamente a PostgreSQL (consumiendo las vistas de `analytics` o tablas de `core`, nunca leyendo CSVs locales), gestionar credenciales de forma segura (`.env`) y mostrar las cautelas o filtros adecuados (por ejemplo, revisar qué estados de pedido/pago se incluyen o qué anomalías afectan al cálculo) para no presentar métricas condicionadas como verdades absolutas.
