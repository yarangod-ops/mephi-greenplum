SELECT version();

SELECT gp_segment_id, count(*) AS orders
FROM dds.fact_orders GROUP BY gp_segment_id ORDER BY gp_segment_id;

SELECT gp_segment_id, count(*) AS mart_rows
FROM cdm.dm_sales_performance GROUP BY gp_segment_id ORDER BY gp_segment_id;

SELECT relnamespace::regnamespace AS layer, relname, amname
FROM pg_class JOIN pg_am ON pg_am.oid=pg_class.relam
WHERE relnamespace IN ('dds'::regnamespace,'cdm'::regnamespace) AND relkind = 'r'
ORDER BY layer, relname;

SET optimizer = off;
EXPLAIN
SELECT sum(orders_count),sum(revenue) FROM cdm.dm_sales_performance
WHERE report_dt >= DATE '2026-02-01' AND report_dt < DATE '2026-03-01';

EXPLAIN (ANALYZE, BUFFERS)
SELECT sum(orders_count),sum(revenue) FROM cdm.dm_sales_performance
WHERE report_dt >= DATE '2026-02-01' AND report_dt < DATE '2026-03-01';

-- План поиска одного заказа по первичному ключу.
SELECT order_id AS sample_order_id, order_dt AS sample_order_dt
FROM dds.fact_orders
WHERE order_dt >= DATE '2026-02-01' AND order_dt < DATE '2026-03-01'
ORDER BY order_id LIMIT 1
\gset

EXPLAIN (ANALYZE, BUFFERS)
SELECT order_amount FROM dds.fact_orders
WHERE order_id = :'sample_order_id'::int AND order_dt = :'sample_order_dt'::date;

-- Та же проверка на большой копии февральских заказов.
CREATE TEMP TABLE february_index_demo AS
SELECT o.order_id + 1200 * c.copy_number AS order_id, o.order_amount
FROM dds.fact_orders o CROSS JOIN generate_series(0, 249) AS c(copy_number)
WHERE o.order_dt >= DATE '2026-02-01' AND o.order_dt < DATE '2026-03-01'
DISTRIBUTED BY (order_id);
ANALYZE february_index_demo;
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_amount FROM february_index_demo WHERE order_id = :'sample_order_id'::int;
CREATE INDEX ON february_index_demo (order_id);
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_amount FROM february_index_demo WHERE order_id = :'sample_order_id'::int;
DROP TABLE february_index_demo;

CREATE TEMP TABLE items_random AS SELECT * FROM dds.fact_order_items DISTRIBUTED RANDOMLY;
ANALYZE items_random;

EXPLAIN ANALYZE
SELECT sum(i.quantity*i.price) FROM dds.fact_orders o JOIN dds.fact_order_items i USING(order_id)
WHERE o.order_dt >= DATE '2026-02-01' AND o.order_dt < DATE '2026-03-01';

EXPLAIN ANALYZE
SELECT sum(i.quantity*i.price) FROM dds.fact_orders o JOIN items_random i USING(order_id)
WHERE o.order_dt >= DATE '2026-02-01' AND o.order_dt < DATE '2026-03-01';
DROP TABLE items_random;
RESET optimizer;
