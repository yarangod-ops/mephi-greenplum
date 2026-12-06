TRUNCATE stg.customers, stg.channels, stg.campaigns, stg.orders,
         stg.order_items, stg.campaign_spend;

INSERT INTO stg.customers
SELECT n, 'Покупатель ' || n, DATE '2025-08-01' + n % 120,
       (ARRAY['Центр','Северо-Запад','Урал','Сибирь'])[1 + n % 4],
       CASE n % 5 WHEN 0 THEN 'премиум' WHEN 1 THEN 'новый' ELSE 'основной' END
FROM generate_series(1, 180) n;

INSERT INTO stg.channels VALUES
(1,'Поиск','cpc'), (2,'Видео','cpm'), (3,'Рассылки','owned'),
(4,'Партнёры','affiliate'), (5,'Сообщества','social');

INSERT INTO stg.campaigns
SELECT n, (ARRAY['Термосы','Городской дождь','Хайкинг','Велонеделя','Фонари',
                 'Лыжные выходные','Обувь','Пикник','Лёгкий багаж','Треккинг',
                 'Первая ночёвка','Компас','Перчатки','Гермомешки','Утренний бег'])[n],
       1 + (n - 1) % 5, DATE '2026-01-01' + (n - 1) * 4,
       DATE '2026-01-01' + (n - 1) * 4 + 30 + n % 3,
       16000 + 5200 * n
FROM generate_series(1, 15) n;

-- Хеш позволяет повторить выбор для каждой строки независимо от порядка загрузки.
CREATE OR REPLACE FUNCTION pg_temp.draw(label text, n int)
RETURNS bigint LANGUAGE sql IMMUTABLE STRICT AS
'SELECT ((''x'' || substr(md5(label || '':outdoor-2026:'' || n::text),1,8))::bit(32))::bigint';

-- У каждого товара одна цена для всех заказов.
SELECT setseed(0.31817);
SELECT ARRAY(
    SELECT 3500 + floor(random() * 125000)::int
    FROM generate_series(1, 160) AS product(product_id)
    ORDER BY product_id
) AS product_price_cents
\gset

WITH basket AS (
    SELECT n AS order_id, 3 + pg_temp.draw('size', n) % 4 AS lines
    FROM generate_series(1, 1200) n
), catalog_pick AS (
    SELECT b.order_id, (b.order_id - 1) * 6 + k AS item_id,
           (1 + pg_temp.draw('sku', (b.order_id - 1) * 6 + k) % 160)::int AS product_id
    FROM basket b CROSS JOIN generate_series(1, 6) k
    WHERE k <= b.lines
)
INSERT INTO stg.order_items
SELECT item_id, order_id, product_id, 'Товар ' || product_id,
       1 + (pg_temp.draw('qty', item_id) % 3)::int,
       (:'product_price_cents'::int[])[product_id]::numeric / 100
FROM catalog_pick;

WITH header AS (
    SELECT n AS order_id,
           (1 + pg_temp.draw('client', n) % 180)::int AS customer_id,
           (1 + pg_temp.draw('campaign', n) % 15)::int AS campaign_id,
           CASE WHEN n % 13 = 0 THEN 'returned'
                WHEN n % 9 = 0 THEN 'cancelled' ELSE 'completed' END AS status
    FROM generate_series(1, 1200) n
), totals AS (
    SELECT order_id, sum(price * quantity) AS total FROM stg.order_items GROUP BY order_id
)
INSERT INTO stg.orders
SELECT h.order_id,
       c.start_dt + (pg_temp.draw('day', h.order_id) % (1+c.end_dt-c.start_dt))::int,
       h.customer_id, h.campaign_id, t.total, h.status
FROM header h JOIN totals t USING (order_id) JOIN stg.campaigns c USING (campaign_id);

-- Расходы на рекламу считаем отдельно от продаж.
INSERT INTO stg.campaign_spend
SELECT c.campaign_id, c.start_dt + k,
       CASE WHEN c.channel_id = 3 OR (k + c.campaign_id) % 17 = 0 THEN 0
            ELSE round(c.budget / (c.end_dt - c.start_dt + 1)
                       * (60 + (pg_temp.draw('delivery', c.campaign_id * 100 + k) % 81)
                          + CASE WHEN c.campaign_id = 14 THEN 35 ELSE 0 END) / 100, 2)
       END
FROM stg.campaigns c CROSS JOIN generate_series(0, 32) k
WHERE c.start_dt + k <= c.end_dt;
