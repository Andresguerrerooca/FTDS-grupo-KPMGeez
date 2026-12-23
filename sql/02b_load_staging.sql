-- Archivo: 02b_load_staging.sql
-- Proyecto: AlbaMarket (Entrega 1)
-- Objetivo: Cargar los 10 ficheros CSV de staging desde SQL puro

BEGIN;

TRUNCATE TABLE
    staging.returns,
    staging.shipments,
    staging.payments,
    staging.order_items,
    staging.orders,
    staging.products,
    staging.categories,
    staging.suppliers,
    staging.customers,
    staging.geography;

COPY staging.geography   FROM 'C:/Users/marti/Desktop/pgImport/FTDS-grupo-KPMGeez/data/raw/geography.csv'   WITH (FORMAT csv, HEADER true, DELIMITER ',', ENCODING 'UTF8');
COPY staging.customers   FROM 'C:/Users/marti/Desktop/pgImport/FTDS-grupo-KPMGeez/data/raw/customers.csv'   WITH (FORMAT csv, HEADER true, DELIMITER ',', ENCODING 'UTF8');
COPY staging.suppliers   FROM 'C:/Users/marti/Desktop/pgImport/FTDS-grupo-KPMGeez/data/raw/suppliers.csv'   WITH (FORMAT csv, HEADER true, DELIMITER ',', ENCODING 'UTF8');
COPY staging.categories  FROM 'C:/Users/marti/Desktop/pgImport/FTDS-grupo-KPMGeez/data/raw/categories.csv'  WITH (FORMAT csv, HEADER true, DELIMITER ',', ENCODING 'UTF8');
COPY staging.products    FROM 'C:/Users/marti/Desktop/pgImport/FTDS-grupo-KPMGeez/data/raw/products.csv'    WITH (FORMAT csv, HEADER true, DELIMITER ',', ENCODING 'UTF8');
COPY staging.orders      FROM 'C:/Users/marti/Desktop/pgImport/FTDS-grupo-KPMGeez/data/raw/orders.csv'      WITH (FORMAT csv, HEADER true, DELIMITER ',', ENCODING 'UTF8');
COPY staging.order_items FROM 'C:/Users/marti/Desktop/pgImport/FTDS-grupo-KPMGeez/data/raw/order_items.csv' WITH (FORMAT csv, HEADER true, DELIMITER ',', ENCODING 'UTF8');
COPY staging.payments    FROM 'C:/Users/marti/Desktop/pgImport/FTDS-grupo-KPMGeez/data/raw/payments.csv'    WITH (FORMAT csv, HEADER true, DELIMITER ',', ENCODING 'UTF8');
COPY staging.shipments   FROM 'C:/Users/marti/Desktop/pgImport/FTDS-grupo-KPMGeez/data/raw/shipments.csv'   WITH (FORMAT csv, HEADER true, DELIMITER ',', ENCODING 'UTF8');
COPY staging.returns     FROM 'C:/Users/marti/Desktop/pgImport/FTDS-grupo-KPMGeez/data/raw/returns.csv'     WITH (FORMAT csv, HEADER true, DELIMITER ',', ENCODING 'UTF8');

COMMIT;
