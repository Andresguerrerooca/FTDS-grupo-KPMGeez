# Registro de insights SQL · AlbaMarket

**Equipo:** Grupo KPMGeez — Pablo Sepúlveda, Mohammed Ghaith, Meysem Bentahar, Andrés Guerrero, Martín Larrea  
**Repositorio:** `https://github.com/Andresguerrerooca/FTDS-grupo-KPMGeez`  
**Alcance:** Pedidos activos (`order_status <> 'cancelled'`) sobre esquemas `core` y `analytics` tras `sql/05_transform_load.sql` y `sql/07_quality_checks.sql`.

---

## Insight 01 · Monodependencia en España (88,1 %) con polos regionales fuertes y palanca ibérica/insular

- **Pregunta de negocio:** ¿Cómo se distribuye la facturación neta entre mercados internacionales y regiones nacionales, y qué riesgos o palancas de crecimiento implica esa estructura?
- **Por qué importa para AlbaMarket:** Confundir volumen agregado con homogeneidad lleva a dispersar presupuesto en mercados sin masa crítica o a subestimar costes y plazos en rutas insulares.
- **Query reproducible:** archivo `sql/08_eda_insights.sql` (bloque `INSIGHT 01: VENTAS Y MARGEN POR CATEGORÍA Y GEOGRAFÍA`)
- **Resultado / evidencia:** Total analizado en pedidos activos: **27,99 M €**.

| Ámbito | Segmento / Región | Facturación neta | Peso / Nota |
| :--- | :--- | ---: | :--- |
| **País** | España | **24,67 M €** | **88,1 %** del total |
| **País** | Portugal / Alemania / Francia / Italia | **3,32 M €** | **11,9 %** (`1,02 M €`, `0,92 M €`, `0,89 M €`, `0,49 M €`) |
| **Región (Top 3)** | Andalucía / Cataluña / C. Valenciana | **8,68 M €** | `3,53 M €`, `2,85 M €`, `2,30 M €` |
| **Región (Bloque)** | País Vasco / Galicia / Madrid / CyL | **8,26 M €** | `2,11 M €`, `2,11 M €`, `2,06 M €`, `1,98 M €` |
| **Región (Islas)** | Islas Baleares + Canarias | **2,13 M €** | `1,08 M €` + `1,05 M €` (supera a cualquier país extranjero) |

- **Interpretación:** AlbaMarket opera de facto como un *e-commerce* doméstico descentralizado con presencia internacional incipiente. El peso de **Andalucía** y **Cataluña** ofrece una base natural para escalar de forma selectiva hacia **Portugal** y **Francia**, mientras que los **2,13 M €** insulares exigen vigilar sobrecostes logísticos, plazos de entrega (*Insight 04*) y devoluciones por demora (*Insight 06*).
- **Decisión o siguiente pregunta que sugiere:**
  1. **Priorizar corredores cercanos desde polos líderes:** Evaluar cómo apalancar la tracción de Andalucía (hacia **Portugal**) y Cataluña (hacia **Francia**) con criterios de rentabilidad.
  2. **Auditar margen neto extrapeninsular:** Cruzar los **2,13 M €** de Baleares y Canarias con costes de envío, plazos de entrega (`lentolog` tarda **17,8 días** en islas) y devoluciones `delayed`.
- **Cautelas de calidad:** Refleja facturación neta de línea (`net_line_revenue`) en pedidos activos sin descontar reembolsos posteriores; los pedidos sin `geo_id` válido heredaron `c.geo_id` en `sql/05_transform_load.sql`.
- **Autores del insight en el equipo:** Grupo KPMGeez (`[completar responsable(s)]`)

### Control de calidad asociado
- Revisar en `sql/07_quality_checks.sql` la integridad de `orders.geo_id` frente a `core.geography`, la normalización de país/región y los pagos a `0.00`, junto con las reglas aplicadas en `sql/05_transform_load.sql`.

---

## Insight 02 · Estacionalidad recurrente en Q4 (noviembre–diciembre) y cautela ante el salto atípico de `2026-06`

- **Pregunta de negocio:** ¿Cuáles son los verdaderos picos estacionales recurrentes de AlbaMarket y qué anomalías temporales deben aislarse antes de planificar campañas y stock?
- **Por qué importa para AlbaMarket:** Dimensionar inventario, compras o refuerzo logístico sobre un pico atípico provoca sobrestock o previsiones sesgadas; identificar la recurrencia real de fin de año permite planificar con precisión.
- **Query reproducible:** archivo `sql/08_eda_insights.sql` (bloque `INSIGHT 02: ESTACIONALIDAD MENSUAL DE PRODUCTOS Y CATEGORÍAS`) y control cronológico (`anio_mes`)
- **Resultado / evidencia:** Serie mensual sobre pedidos activos (`order_status <> 'cancelled'`):

| Periodo (`anio_mes`) | Tipo de comportamiento | Facturación neta | Pedidos | Líneas |
| :--- | :--- | ---: | ---: | ---: |
| `2024-11` | Pico recurrente Q4 | **924.173,57 €** | **10.822** | — |
| `2024-12` | Pico recurrente Q4 | **922.314,55 €** | **10.725** | — |
| `2025-11` | Pico recurrente Q4 | **911.252,78 €** | **10.746** | — |
| `2023-11` | Pico recurrente Q4 | **910.508,48 €** | **10.628** | — |
| `2025-12` | Pico recurrente Q4 | **905.480,88 €** | **10.593** | — |
| `2026-06` | Salto atípico (cautela) | **4.703.266,45 €** | **55.008** | **135.574** |

- **Interpretación:** La estacionalidad recurrente del negocio se concentra en **noviembre y diciembre** (**~0,91–0,92 M €** y ~10,6k–10,8k pedidos). El salto de **2026-06** (y la cautela sobre los picos estivales en la serie) apunta a un posible lote/carga atípico o evento extraordinario que conviene aislar antes de proyectar demanda futura.
- **Decisión o siguiente pregunta que sugiere:**
  1. **Basar la planificación de Q4 en la banda recurrente de noviembre–diciembre:** Dimensionar compras a proveedores y capacidad logística para fin de año tomando como referencia los ~0,91–0,92 M € habituales.
  2. **Auditar el origen de `2026-06` y los datos de verano:** Verificar fechas de carga, distribución de líneas y comportamiento de pedidos en `2026-06` antes de usarlo como referencia de crecimiento.
- **Cautelas de calidad:** Los datos de verano (en especial `2026-06`) deben interpretarse con cautela por su magnitud atípica; se excluyen pedidos `cancelled` sin descontar reembolsos posteriores.
- **Autores del insight en el equipo:** Grupo KPMGeez (`[completar responsable(s)]`)

### Control de calidad asociado
- Revisar en `sql/07_quality_checks.sql` la distribución de `order_date` por `anio_mes`, posibles lotes atípicos y coherencia de fechas/estados auditada en `sql/05_transform_load.sql`.

---

## Insight 03 · Mapa completo de margen bruto y eficiencia: dónde se concentra la rentabilidad y qué categorías exigen intervención

- **Pregunta de negocio:** ¿Cómo se reparten el margen bruto (`k €`) y el porcentaje de margen bruto sobre facturación neta (`%`) en todas las categorías, y qué categorías de menor rendimiento requieren mayor trabajo de mejora?
- **Por qué importa para AlbaMarket:** Optimizar solo las categorías líderes consolida lo que ya funciona, pero el mayor margen de mejora económica está en corregir costes, precios, descuentos o surtido en las categorías de menor margen o eficiencia.
- **Query reproducible:** archivo `sql/08_eda_insights.sql` (bloque `INSIGHT 03: EROSIÓN DE MARGEN POR DEVOLUCIONES`) sobre `analytics.v_detalle_lineas_pedido`
- **Resultado / evidencia:** Pedidos activos (`order_status <> 'cancelled'`), ordenadas de menor a mayor margen bruto:

| Categoría | Margen bruto | Margen % | Categoría | Margen bruto | Margen % |
| :--- | ---: | ---: | :--- | ---: | ---: |
| `computers` | **44,4 k €** | **3,8 %** | `outdoor` | **418,4 k €** | **24,7 %** |
| `electronics` | **52,4 k €** | **2,7 %** | `health` | **482,1 k €** | **30,0 %** |
| `grocery` | **139,6 k €** | **10,4 %** | `books` | **492,5 k €** | **34,5 %** |
| `garden` | **267,5 k €** | **20,3 %** | `toys` | **564,0 k €** | **27,9 %** |
| `kitchen` | **270,8 k €** | **19,2 %** | `pet` | **572,3 k €** | **25,7 %** |
| `office` | **270,9 k €** | **22,5 %** | `fashion` | **1.048,9 k €** | **36,6 %** |
| `home` | **346,3 k €** | **28,8 %** | `beauty` | **1.479,0 k €** | **43,2 %** |
| `baby` | **375,8 k €** | **26,8 %** | `sports` | **411,2 k €** | **23,5 %** |

- **Interpretación:** Categorías como `computers` y `electronics` operan con márgenes porcentuales mínimos (**3,8 %** y **2,7 %**), y `kitchen`, `garden`, `office` y `sports` quedan por debajo del **25 %**, dejando un colchón muy estrecho ante descuentos adicionales, subidas de coste o devoluciones.
- **Decisión o siguiente pregunta que sugiere:**
  1. **Auditar costes, precios y descuentos en las categorías más débiles:** Revisar `unit_cost`, `list_price`, `unit_price` y descuentos en `computers`, `electronics`, `grocery`, `kitchen`, `garden`, `office` y `sports` para renegociar condiciones, ajustar precios o depurar referencias.
  2. **Proteger la eficiencia de las categorías líderes:** Mantener la tracción de `beauty`, `fashion`, `books` y `health` sin erosionar su margen con descuentos excesivos.
- **Cautelas de calidad:** Calculado sobre pedidos activos con facturación neta positiva; depende de la limpieza de costes unitarios, precios y descuentos aplicada en `sql/05_transform_load.sql`.
- **Autores del insight en el equipo:** Grupo KPMGeez (`[completar responsable(s)]`)

### Control de calidad asociado
- Revisar en `sql/07_quality_checks.sql` los valores de `unit_cost`, `list_price`, `unit_price` y descuentos en `core.products` y `core.order_items`, así como las reglas de saneamiento aplicadas en `sql/05_transform_load.sql`.

---

## Insight 04 · Asimetría entre volumen continental ágil y penalización de plazos en rutas insulares y `lentolog`

- **Pregunta de negocio:** ¿Cómo se distribuyen los tiempos promedio de entrega y el volumen de envíos por transportista y tipo de ruta, y dónde se concentran las mayores fricciones logísticas?
- **Por qué importa para AlbaMarket:** Los plazos largos deterioran la satisfacción y alimentan las devoluciones por demora (`delayed`); distinguir entre insularidad y desempeño del operador permite reasignar envíos y fijar plazos realistas.
- **Query reproducible:** archivo `sql/08_eda_insights.sql` (bloque `INSIGHT 04: RENDIMIENTO DE REPARTIDORES Y LOGÍSTICA`) sobre envíos `delivered` con fecha válida y rutas con `>= 50` envíos
- **Resultado / evidencia:** Entregas completadas (`delivered`) con fecha válida y rutas con al menos 50 envíos:

| Tipo de ruta | Transportista | Días promedio entrega | Volumen gestionado |
| :--- | :--- | ---: | ---: |
| Ruta continental | `rapidex` | **6,5 días** | **123,8 k** envíos |
| Ruta continental | `correosnube` | **7,2 días** | **111,6 k** envíos |
| Ruta continental | `lentolog` | **12,8 días** | **58,8 k** envíos |
| Ruta insular | `rapidex` | **11,5 días** | **10,3 k** envíos |
| Ruta insular | `correosnube` | **12,3 días** | **9,2 k** envíos |
| Ruta insular | `lentolog` | **17,8 días** | **4,9 k** envíos |

- **Interpretación:** El volumen principal se apoya en rutas continentales rápidas (`rapidex` y `correosnube`), pero existen dos fricciones claras: el salto de plazos en rutas insulares (**24,4 k** envíos sumando los tres operadores) y el rezago de `lentolog`, tanto en península (**12,8 días**) como en islas (**17,8 días**), en conexión con las devoluciones `delayed` (*Insight 06*) y el negocio insular (*Insight 01*).
- **Decisión o siguiente pregunta que sugiere:**
  1. **Revisar asignación de carga y SLAs con `lentolog`:** Evaluar reducir su peso en rutas insulares y auditar su desempeño continental, redirigiendo envíos hacia operadores más rápidos donde sea viable.
  2. **Ajustar promesas de entrega en islas y vigilar devoluciones `delayed`:** Comunicar plazos realistas en rutas insulares y cruzar tiempos de entrega con incidencias y devoluciones por demora.
- **Cautelas de calidad:** Considera envíos `delivered` con fecha válida y rutas con `>= 50` envíos tras el saneamiento/imputación de fechas y transportistas en `sql/05_transform_load.sql`.
- **Autores del insight en el equipo:** Grupo KPMGeez (`[completar responsable(s)]`)

### Control de calidad asociado
- Revisar en `sql/07_quality_checks.sql` la consistencia de `core.shipments` (`shipped_date`, `delivered_date`, `carrier`, `shipment_status` y coherencia frente a `core.orders.order_date`) y las reglas de limpieza en `sql/05_transform_load.sql`.

---

## Insight 05 · `transfer` lidera la tasa de fallo (17,3 %) mientras `card` iguala casi su volumen de fallos (7,9 k) por escala

- **Pregunta de negocio:** ¿Qué métodos de pago concentran mayor tasa de fallo (`failed`) y mayor volumen absoluto de pagos fallidos, y dónde está el mayor impacto sobre la conversión y el cobro?
- **Por qué importa para AlbaMarket:** Cada pago fallido es un pedido en riesgo; separar un problema de tasa (`transfer`) de un problema de escala (`card`) permite priorizar mejoras técnicas y de *checkout* donde más ingresos se protegen.
- **Query reproducible:** archivo `sql/08_eda_insights.sql` (bloque `INSIGHT 05: ANÁLISIS DE PAGOS Y MÉTODOS`) sobre `core.payments`
- **Resultado / evidencia:** Estado `failed` en `core.payments`:

| Método de pago | Tasa de fallo (`failed`) | Volumen de pagos fallidos |
| :--- | ---: | ---: |
| `transfer` | **17,3 %** | **8,4 k** |
| `paypal` | **4,0 %** | **2,2 k** |
| `card` | **3,9 %** | **7,9 k** |
| `bizum` | **3,8 %** | **1,6 k** |

- **Interpretación:** `transfer` presenta una tasa de fallo elevada (**17,3 %**) que la lleva a **8,4 k** fallos, mientras `card` —con **3,9 %** de fallo— acumula **7,9 k** fallos por su gran volumen operativo; `bizum` (**3,8 %**; **1,6 k**) y `paypal` (**4,0 %**; **2,2 k**) registran menor fricción agregada.
- **Decisión o siguiente pregunta que sugiere:**
  1. **Diagnosticar la fricción en `transfer` y optimizar reintentos en `card`:** Revisar por qué falla el **17,3 %** en `transfer` (instrucciones, plazos, validación o abandono) y mejorar reintentos y mensajes en `card` (**7,9 k** fallos).
  2. **Impulsar métodos ágiles de baja tasa de fallo:** Facilitar opciones como `bizum` (**3,8 %**) o `card`/`paypal` con flujo claro cuando proceda.
- **Cautelas de calidad:** Basado en `failed` de `core.payments` tras `sql/05_transform_load.sql`; conviene auditar en paralelo registros con importe `0.00` y su vínculo con pedidos cancelados o no completados.
- **Autores del insight en el equipo:** Grupo KPMGeez (`[completar responsable(s)]`)

### Control de calidad asociado
- Revisar en `sql/07_quality_checks.sql` la distribución de `payment_status` y `payment_method` en `core.payments`, la coherencia de `amount` frente a `core.orders.order_total` y los importes `0.00` o fechas previas al pedido auditados en `sql/05_transform_load.sql`.

---

## Insight 06 · Postventa: `fashion` lidera el reembolso por categoría y `size`, `delayed` y calidad/ficha concentran las devoluciones

- **Pregunta de negocio:** ¿Qué categorías concentran mayor volumen de devoluciones e importe reembolsado y cuáles son los principales motivos de devolución?
- **Por qué importa para AlbaMarket:** Cada devolución implica reembolso, logística inversa y pérdida comercial; aislar talla (`size`), demoras (`delayed`) y calidad/ficha (`not_as_described`, `damaged`) permite actuar sobre cada causa raíz.
- **Query reproducible:** archivo `sql/08_eda_insights.sql` (bloque `INSIGHT 06: POSTVENTA — DEVOLUCIONES POR CATEGORÍA Y MOTIVO`, subconsulta `06C`)
- **Resultado / evidencia:** Cruce de importe reembolsado (`k €`) y devoluciones (`dev.`) por categoría y motivo sobre pedidos activos (`order_status <> 'cancelled'`, 16 categorías):

| Categoría | `size` | `delayed` | `not_as_described` | `damaged` | `other` | Total |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: |
| `fashion` | **135,9 k €** (4.185) | **34,1 k €** (1.053) | **18,0 k €** (580) | **14,5 k €** (473) | **9,8 k €** (297) | **212,2 k €** (6.588) |
| `beauty` | **35,1 k €** (840) | **29,8 k €** (704) | **24,0 k €** (565) | **17,8 k €** (459) | **10,8 k €** (263) | **117,5 k €** (2.831) |
| `pet` | **21,7 k €** (689) | **18,8 k €** (590) | **13,9 k €** (452) | **11,3 k €** (331) | **7,8 k €** (233) | **73,5 k €** (2.295) |
| `toys` | **20,0 k €** (525) | **17,0 k €** (459) | **12,9 k €** (370) | **12,0 k €** (323) | **6,6 k €** (180) | **68,6 k €** (1.857) |
| `electronics` | **20,7 k €** (944) | **16,7 k €** (785) | **11,6 k €** (585) | **10,2 k €** (456) | **6,2 k €** (297) | **65,4 k €** (3.067) |
| `sports` | **21,8 k €** (638) | **12,6 k €** (433) | **11,6 k €** (390) | **10,0 k €** (342) | **6,4 k €** (170) | **62,4 k €** (1.973) |
| `outdoor` | **15,5 k €** (577) | **13,0 k €** (484) | **10,8 k €** (349) | **8,4 k €** (289) | **7,4 k €** (194) | **55,1 k €** (1.893) |
| `health` | **16,3 k €** (480) | **13,0 k €** (391) | **11,6 k €** (344) | **8,2 k €** (267) | **4,4 k €** (145) | **53,4 k €** (1.627) |
| `books` | **15,6 k €** (417) | **14,3 k €** (364) | **9,1 k €** (237) | **8,9 k €** (221) | **4,4 k €** (130) | **52,3 k €** (1.369) |
| `kitchen` | **14,6 k €** (554) | **11,3 k €** (475) | **10,3 k €** (393) | **6,8 k €** (284) | **4,4 k €** (171) | **47,4 k €** (1.877) |
| `baby` | **14,1 k €** (485) | **12,0 k €** (427) | **8,5 k €** (306) | **8,0 k €** (259) | **4,4 k €** (154) | **46,9 k €** (1.631) |
| `grocery` | **14,0 k €** (540) | **11,9 k €** (432) | **8,4 k €** (339) | **6,3 k €** (261) | **4,1 k €** (173) | **44,7 k €** (1.745) |
| `garden` | **13,3 k €** (483) | **11,1 k €** (399) | **8,2 k €** (302) | **6,4 k €** (245) | **5,2 k €** (177) | **44,2 k €** (1.606) |
| `office` | **13,5 k €** (488) | **10,6 k €** (396) | **8,4 k €** (300) | **6,0 k €** (235) | **4,5 k €** (139) | **43,0 k €** (1.558) |
| `computers` | **12,7 k €** (584) | **9,6 k €** (433) | **8,3 k €** (379) | **6,0 k €** (292) | **3,5 k €** (154) | **40,0 k €** (1.842) |
| `home` | **11,6 k €** (442) | **8,7 k €** (414) | **6,1 k €** (274) | **5,5 k €** (249) | **3,2 k €** (138) | **35,0 k €** (1.517) |

- **Interpretación:** `fashion` concentra con diferencia el mayor reembolso (**212,2 k €** y **6.588** devoluciones), impulsado sobre todo por `size` (**135,9 k €** y **4.185** dev.) y `delayed` (**34,1 k €** y **1.053** dev.). Tras ella destacan `beauty` (**117,5 k €**; **2.831** dev., con peso notable de `size`, `delayed` y `not_as_described`) y `electronics` (**65,4 k €**, pero **3.067** devoluciones, la segunda mayor frecuencia tras `fashion`). En el conjunto de las 16 categorías, `size` es el principal motor económico y de volumen, seguido de `delayed` y de los fallos de ficha/embalaje (`not_as_described` y `damaged`).
- **Decisión o siguiente pregunta que sugiere:**
  1. **Atacar tallaje en `fashion` y demoras (`delayed`):** Revisar guías de tallas y ajustes en `fashion` y contrastar `delayed` con los plazos por transportista y ruta insular (*Insight 04*).
  2. **Auditar fichas, calidad y embalaje en categorías con más devoluciones:** Revisar `beauty`, `electronics` (**3.067** dev.) y categorías con mayor incidencia de `not_as_described` y `damaged` para reducir discrepancias de producto y daños en tránsito.
- **Cautelas de calidad:** En esta consulta (`06C`) se incluyen todas las devoluciones (`return_id IS NOT NULL`) asociadas a pedidos activos (`order_status <> 'cancelled'`), sin filtrar solo `approved`/`refunded`; conviene tener en cuenta las reglas de validación, fechas y acotación de `refund_amount` aplicadas en `sql/05_transform_load.sql` y los controles en `sql/07_quality_checks.sql`.
- **Autores del insight en el equipo:** Grupo KPMGeez (`[completar responsable(s)]`)

### Control de calidad asociado
- Revisar en `sql/07_quality_checks.sql` la consistencia de `core.returns` (`return_reason`, `return_status`, `refund_amount`, fechas frente a entrega/pedido y vínculo con `core.order_items`) y las reglas aplicadas en `sql/05_transform_load.sql`.


## Insight 07 · Concentración moderada en el top 10 de proveedores y distinta densidad por producto

- **Pregunta de negocio:** ¿Cómo se reparten la facturación neta, el margen bruto y el número de productos activos entre los 10 principales proveedores, y qué diferencias existen en su aporte por referencia?
- **Por qué importa para AlbaMarket:** Conocer si la facturación y el margen dependen de unos pocos proveedores o de catálogos amplios orienta la negociación comercial, la diversificación y el análisis de riesgo.
- **Query reproducible:** archivo `sql/08_eda_insights.sql` (bloque `INSIGHT 07: EVALUACIÓN DE PROVEEDORES`) sobre pedidos activos y `core.suppliers` / `core.products`
- **Resultado / evidencia:** Top 10 de proveedores en pedidos activos (`order_status <> 'cancelled'`):

| Proveedor | Facturación neta | Prod. activos | Margen bruto |
| :--- | ---: | ---: | ---: |
| `SUP-0063 · Moore-Edwards...` | **480 k €** | **12** | **137 k €** |
| `SUP-0006 · Minería Palaci...` | **436 k €** | **6** | **125 k €** |
| `SUP-0050 · Coll y Sancho...` | **352 k €** | **12** | **103 k €** |
| `SUP-0088 · Soluciones Alc...` | **334 k €** | **15** | **82 k €** |
| `SUP-0082 · Fábrica Mariño...` | **328 k €** | **9** | **70 k €** |
| `SUP-0164 · Kelly Group Gr...` | **326 k €** | **10** | **100 k €** |
| `SUP-0153 · Finanzas Sierr...` | **323 k €** | **12** | **85 k €** |
| `SUP-0075 · Infraestructur...` | **323 k €** | **11** | **75 k €** |
| `SUP-0152 · Espinoza, John...` | **321 k €** | **9** | **89 k €** |
| `SUP-0064 · Hammond, Dodso...` | **315 k €** | **7** | **86 k €** |

- **Interpretación:** Tras dos proveedores por encima de **430 k €** y **120 k €** de margen bruto, se forma un grupo muy parejo entre **315 k €** y **352 k €**. Destaca `SUP-0006` por generar **436 k €** y **125 k €** de margen bruto con **6 productos** activos (frente a **12** de `SUP-0063` o **15** de `SUP-0088`), reflejando mayor peso o ticket medio por referencia.
- **Decisión o siguiente pregunta que sugiere:**
  1. **Negociar condiciones y plazos con proveedores clave:** Revisar márgenes unitarios, rappels y SLAs con los proveedores líderes y con los de mayor amplitud de catálogo.
  2. **Cruzar el top de proveedores con devoluciones y plazos reales:** Contrastar estas cifras con tasas de devolución/reembolso y tiempos de entrega (*Insights 04 y 06*).
- **Cautelas de calidad:** Calculado sobre pedidos activos; depende de la limpieza de costes, precios, descuentos y normalización de identificadores/proveedores aplicada en `sql/05_transform_load.sql`.
- **Autores del insight en el equipo:** Grupo KPMGeez (`[completar responsable(s)]`)

### Control de calidad asociado
- Revisar en `sql/07_quality_checks.sql` la integridad referencial entre `core.products` y `core.suppliers`, los costes/precios saneados y la coherencia de márgenes agregados en `sql/05_transform_load.sql`.

---

## Insight 08 · Clientes en segmentos inferiores con gasto de tramo superior: 290 candidatos sobre umbral y foco de recategorización

- **Pregunta de negocio:** ¿Cuántos clientes en segmentos inferiores (`occasional` y `standard`) ya superan o se acercan a los umbrales de gasto acumulado de segmentos superiores, y qué volumen de facturación representan?
- **Por qué importa para AlbaMarket:** Mantener a compradores de alto gasto en segmentos inferiores o sin revisar limita la fidelización, los acuerdos comerciales y las acciones de retención dirigidas a quienes más aportan.
- **Query reproducible:** archivo `sql/08_eda_insights.sql` (bloque `INSIGHT 08: ACUERDOS Y RECATEGORIZACIÓN DE CLIENTES`) sobre `core.customers` y `core.orders` (pedidos activos; umbrales por mediana del segmento: **3.128 €** para `standard` y **11.400 €** para `premium`)
- **Resultado / evidencia:** Candidatos en pedidos activos (`order_status <> 'cancelled'`):

| Grupo candidato | Referencia / Tramo | Clientes | Facturación acumulada | Gasto medio / cte |
| :--- | :--- | ---: | ---: | ---: |
| `Occasional >= standard` | Umbral **3.128 €** | **214** | **1.336,3 k €** | ~**6.244 €/cte** |
| `Standard cerca de premium` | **80 %–100 %** de **11.400 €** | **8** | **80,4 k €** | ~**10.054 €/cte** |
| `Standard >= premium` | Umbral **11.400 €** | **76** | **1.177,9 k €** | ~**15.499 €/cte** |

- **Interpretación:** Hay **290 clientes** en tramos inferiores que superan el umbral del segmento superior (**214** `occasional` y **76** `standard`), sumando **2.514,2 k €**, más **8** `standard` cercanos a `premium` (**80,4 k €**). El tramo `standard >= premium` destaca por un gasto medio cercano a **15,5 k €/cte**.
- **Decisión o siguiente pregunta que sugiere:**
  1. **Evaluar recategorización o ventajas para los 76 clientes `standard >= premium` y los 8 cercanos:** Diseñar beneficios o acuerdos específicos para retener a estos clientes de alto gasto y activar a los **8** próximos al umbral.
  2. **Activar campañas de recurrencia en los 214 clientes `occasional >= standard`:** Consolidar su frecuencia de compra en el tramo `standard` (~**6,2 k €/cte**).
- **Cautelas de calidad:** Depende de la consolidación de clientes, integridad de `order_total` y auditoría de `order_date` frente a `registration_date` aplicadas en `sql/05_transform_load.sql`.
- **Autores del insight en el equipo:** Grupo KPMGeez (`[completar responsable(s)]`)

### Control de calidad asociado
- Revisar en `sql/07_quality_checks.sql` la deduplicación/consolidación de `core.customers`, la integridad de `order_total` y los pedidos con `order_date < registration_date` auditados en `sql/05_transform_load.sql`.

---

## Insight 09 · Solo `home` supera su margen objetivo: brecha generalizada entre margen teórico y margen bruto real

- **Pregunta de negocio:** ¿Cómo se compara el margen bruto real sobre facturación neta (`%`) frente al margen objetivo (`target_margin_pct`) en cada categoría, y dónde se producen las mayores desviaciones?
- **Por qué importa para AlbaMarket:** Si el margen real queda sistemáticamente por debajo del objetivo fijado en catálogo, la rentabilidad esperada no se materializa por descuentos, costes superiores a lo previsto o precios ajustados.
- **Query reproducible:** archivo `sql/08_eda_insights.sql` (bloque `INSIGHT 09: MARGEN OBJETIVO VS. MARGEN REAL POR CATEGORÍA`) sobre `analytics.v_detalle_lineas_pedido` en pedidos activos
- **Resultado / evidencia:** Margen bruto real sobre facturación neta frente a `target_margin_pct` en pedidos activos:

| Categoría | Margen real | Margen objetivo | Categoría | Margen real | Margen objetivo |
| :--- | ---: | ---: | :--- | ---: | ---: |
| `home` | **28,8 %** | **28,0 %** | `sports` | **23,5 %** | **30,0 %** |
| `beauty` | **43,2 %** | **48,0 %** | `outdoor` | **24,7 %** | **31,0 %** |
| `fashion` | **36,6 %** | **42,0 %** | `baby` | **26,8 %** | **33,0 %** |
| `books` | **34,5 %** | **40,0 %** | `pet` | **25,7 %** | **32,0 %** |
| `health` | **30,0 %** | **36,0 %** | `toys` | **27,9 %** | **34,0 %** |
| `garden` | **20,3 %** | **27,0 %** | `office` | **22,5 %** | **29,0 %** |

- **Interpretación:** Que solo `home` supere su `target_margin_pct` indica que los descuentos y costes reales (`unit_cost` frente a `unit_price`) comprimen el margen efectivo en casi todo el catálogo, o que parte de los objetivos de margen están fijados de forma muy exigente.
- **Decisión o siguiente pregunta que sugiere:**
  1. **Revisar estructura de precios, descuentos y costes en categorías con mayor brecha:** Analizar qué tira hacia abajo el margen en `garden`, `office`, `sports`, `outdoor`, `baby`, `pet` y `toys` y recalibrar metas poco realistas si procede.
  2. **Tomar `home` como referencia de ejecución de margen:** Revisar costes, precios y descuentos de `home` para extraer buenas prácticas aplicables a otras categorías.
- **Cautelas de calidad:** Calculado sobre pedidos activos; depende de la limpieza de `unit_cost`, `unit_price`, descuentos y `target_margin_pct` aplicada en `sql/05_transform_load.sql`.
- **Autores del insight en el equipo:** Grupo KPMGeez (`[completar responsable(s)]`)

### Control de calidad asociado
- Revisar en `sql/07_quality_checks.sql` los valores de `target_margin_pct` en `core.categories`, los costes/precios saneados en `core.products` y `core.order_items`, y las reglas aplicadas en `sql/05_transform_load.sql`.