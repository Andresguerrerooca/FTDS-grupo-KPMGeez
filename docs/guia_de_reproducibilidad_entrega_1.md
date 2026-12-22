# Guía de Reproducibilidad — Entrega 1 (Base de datos y SQL)

Este documento describe los pasos, requisitos y comprobaciones necesarios para recrear desde cero la base de datos PostgreSQL, cargar los datos crudos y ejecutar las transformaciones, vistas, controles de calidad y consultas de análisis del proyecto **FTDS-grupo-KPMGeez**.

* **Motor de base de datos:** PostgreSQL (no se utiliza SQLite).
* **Política de archivos:** Por higiene y seguridad del repositorio, no se incluyen `.env`, `.venv`, los ficheros fuente (`data/raw/*`), volcados ni bases de datos locales.

---

## 1. Requisitos previos

Antes de iniciar la ejecución, asegúrate de contar con lo siguiente:

1. **PostgreSQL** instalado y en ejecución, con una base de datos vacía creada (por defecto, `ecommerce_course`).
2. **Espacio en disco suficiente** en la unidad donde almacena sus datos PostgreSQL. Durante la fase de transformación (`05_transform_load.sql`) se requieren recursos temporales para índices y ordenaciones, ya que tablas como `order_items` superan las 850.000 filas.
3. **Ficheros fuente** ubicados manualmente en `data/raw/` (obtenidos por el canal del curso):
   * **CSV:** `geography.csv`, `categories.csv`, `customers.csv`, `products.csv`, `orders.csv`, `order_items.csv`, `payments.csv`, `returns.csv`.
   * **Excel:** `shipments.xlsx`, `suppliers.xlsx`.
4. **Entorno virtual Python** (`.venv`) activo, con las dependencias del proyecto instaladas (especialmente `psycopg[binary]`, `pandas`, `sqlalchemy` y `openpyxl`).
5. **Credenciales de conexión** configuradas en un archivo `.env` local (ignorado por Git) o definidas como variables de entorno en la terminal.

---

## 2. Orden de ejecución del pipeline

> **Importante:** No se debe volver a ejecutar `00_reset.sql` después de cargar `staging`, ya que eliminaría las tablas y los datos recién importados. El proceso se divide en tres fases porque los scripts `.sql` no incluyen metacomandos de `psql` (`\i`, `\copy`) ni ejecutan código Python.

### Fase 1: Reinicio y creación de la estructura

Desde la raíz del proyecto y con el entorno virtual `.venv` activo, ejecuta:

```powershell
python scripts/run_sql_pipeline.py
```

*Alternativa manual en pgAdmin (Query Tool):* ejecutar en orden los scripts `00_reset.sql` → `01_create_schemas.sql` → `02_create_staging_tables.sql` → `03_create_core_tables.sql` → `04_constraints_indexes.sql`.

### Fase 2: Carga de datos crudos a `staging`

Con las tablas de `staging` creadas, importa los ficheros CSV y Excel respetando el orden de dependencias definido en `scripts/load_raw_data.py`:

```powershell
python scripts/load_raw_data.py --input data/raw --schema staging --if-exists replace
```

### Fase 3: Transformación, vistas, calidad y análisis (EDA)

Ejecuta los scripts `05` a `08` en orden estricto, deteniendo el proceso ante cualquier error (`ON_ERROR_STOP=1`):

```powershell
foreach ($f in @("05_transform_load.sql","06_views.sql","07_quality_checks.sql","08_eda_insights.sql")) {
    psql -h 127.0.0.1 -p 5432 -U postgres -d ecommerce_course -P pager=off -v ON_ERROR_STOP=1 -f "sql/$f"
    if ($LASTEXITCODE -ne 0) { throw "Falló $f" }
}
```

*Nota:* El parámetro `-P pager=off` evita que `psql` pause la salida en consultas extensas (`-- Más --`). Estos cuatro scripts también pueden ejecutarse de forma individual y secuencial desde el Query Tool de pgAdmin.

---

## 3. Verificación de conteos

Una vez completada la Fase 3, puedes comprobar la integridad de la carga y la cuarentena con la siguiente consulta:

```sql
SELECT 'staging.orders' AS tabla, COUNT(*) AS filas FROM staging.orders
UNION ALL SELECT 'core.orders', COUNT(*) FROM core.orders
UNION ALL SELECT 'core.order_items', COUNT(*) FROM core.order_items
UNION ALL SELECT 'core.payments', COUNT(*) FROM core.payments
UNION ALL SELECT 'core.shipments', COUNT(*) FROM core.shipments
UNION ALL SELECT 'core.returns', COUNT(*) FROM core.returns
UNION ALL SELECT 'staging.rejected_rows', COUNT(*) FROM staging.rejected_rows;
```

**Conteos de referencia verificados en PostgreSQL:**

| Tabla | Filas verificadas |
| :--- | ---: |
| `staging.orders` | 351.942 |
| `core.orders` | 349.064 |
| `core.payments` | 349.064 |
| `core.order_items` | 858.372 |
| `core.shipments` | 321.157 |
| `core.returns` | 35.548 |
| `staging.rejected_rows` | 21.259 |

---

## 4. Validación estática del repositorio

El repositorio incluye un validador para comprobar enlaces, rúbricas, higiene y ausencia de secretos:

```powershell
python scripts/validate_project.py --root .
```

**Aclaraciones sobre la salida del validador:**

* Si existe un archivo `.env` local para ejecutar el pipeline, el validador lo marcará como error de higiene (el archivo está excluido mediante `.gitignore` y no se sube al repositorio).
* Los avisos por marcadores pedagógicos (`objetivo`, `dependencias`, `todo`) en `00_reset.sql`–`03_create_core_tables.sql` corresponden a la plantilla original del curso y no afectan a la ejecución de las consultas ni del modelo.

---

## 5. Posibles incidencias de entorno

* **`ModuleNotFoundError: No module named 'psycopg'`:** se produce si se ejecuta `python` fuera del entorno virtual `.venv` (por ejemplo, desde el entorno `base` de Anaconda) o sin tener instalado `psycopg[binary]`.
* **Cierre inesperado del servidor en `05_transform_load.sql`:** ocurre cuando la unidad de disco donde reside PostgreSQL se queda sin espacio libre para archivos temporales o WAL. Se soluciona liberando espacio, reiniciando el servicio de PostgreSQL y volviendo a lanzar únicamente la Fase 3.
* **Error de autenticación en `psql`:** comprueba el usuario y la contraseña configurados localmente, o exporta la variable `PGPASSWORD` solo durante la sesión activa en la terminal (nunca la escribas en el código ni en el repositorio).