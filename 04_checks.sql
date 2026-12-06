DO $$
BEGIN
    IF (SELECT count(*) FROM stg.customers) < 100
       OR (SELECT count(*) FROM stg.channels) < 4
       OR (SELECT count(*) FROM stg.campaigns) < 10
       OR (SELECT count(*) FROM stg.orders) < 600
       OR (SELECT count(*) FROM stg.order_items) < 2000
       OR (SELECT count(DISTINCT order_status) FROM stg.orders) <> 3 THEN
        RAISE EXCEPTION 'Missing mandatory source volume or coverage';
    END IF;
    IF (SELECT count(DISTINCT price) FROM stg.order_items) < 2 OR EXISTS (
        SELECT 1 FROM stg.order_items GROUP BY product_id HAVING min(price) <> max(price)
    ) THEN
        RAISE EXCEPTION 'Expected varied prices and one catalogue price per product';
    END IF;
    IF EXISTS (
        SELECT 1 FROM dds.fact_orders o
        LEFT JOIN dds.dim_customers c USING (customer_id)
        LEFT JOIN dds.dim_campaigns d USING (campaign_id)
        WHERE c.customer_id IS NULL OR d.campaign_id IS NULL
           OR o.order_dt NOT BETWEEN d.start_dt AND d.end_dt
    ) OR EXISTS (
        SELECT 1 FROM dds.dim_campaigns p LEFT JOIN dds.dim_channels c USING (channel_id)
        WHERE c.channel_id IS NULL
    ) OR EXISTS (
        SELECT 1 FROM
            (SELECT order_id,sum(quantity*price) AS basket FROM dds.fact_order_items GROUP BY order_id) i
        FULL JOIN dds.fact_orders o USING(order_id)
        WHERE i.basket IS DISTINCT FROM o.order_amount
    ) OR EXISTS (
        SELECT 1 FROM dds.fact_orders GROUP BY order_id HAVING count(*) <> 1
    ) OR EXISTS (
        SELECT 1 FROM dds.dim_customers GROUP BY customer_id HAVING count(*) <> 1
    ) OR EXISTS (
        SELECT 1 FROM dds.dim_campaigns GROUP BY campaign_id HAVING count(*) <> 1
    ) OR EXISTS (
        SELECT 1 FROM dds.dim_channels GROUP BY channel_id HAVING count(*) <> 1
    ) THEN
        RAISE EXCEPTION 'Broken relations, duplicate keys or incorrect basket amounts';
    END IF;
    IF (SELECT count(*) FROM stg.customers) <> (SELECT count(*) FROM dds.dim_customers)
       OR (SELECT count(*) FROM stg.channels) <> (SELECT count(*) FROM dds.dim_channels)
       OR (SELECT count(*) FROM stg.campaigns) <> (SELECT count(*) FROM dds.dim_campaigns)
       OR (SELECT count(*) FROM stg.orders) <> (SELECT count(*) FROM dds.fact_orders)
       OR (SELECT count(*) FROM stg.order_items) <> (SELECT count(*) FROM dds.fact_order_items)
       OR (SELECT count(*) FROM stg.campaign_spend) <> (SELECT count(*) FROM dds.fact_campaign_spend)
       OR (SELECT count(*) FROM stg.campaign_spend) <> (SELECT count(*) FROM cdm.dm_sales_performance)
       OR (SELECT count(DISTINCT customer_id) FROM stg.orders WHERE order_status='completed')
          <> (SELECT sum(new_customers) FROM cdm.dm_sales_performance) THEN
        RAISE EXCEPTION 'Layer counts or first-purchase coverage disagree';
    END IF;
END $$;

CREATE TEMP TABLE audit_first ON COMMIT DROP AS
SELECT DISTINCT ON (customer_id) customer_id, order_id
FROM stg.orders WHERE order_status = 'completed'
ORDER BY customer_id, order_dt, order_id
DISTRIBUTED BY (customer_id);

CREATE TEMP TABLE audit_expected ON COMMIT DROP AS
SELECT s.campaign_id, s.report_dt, p.channel_id, count(o.order_id) AS orders,
       count(DISTINCT o.customer_id) AS clients,
       coalesce(sum(o.order_amount),0)::numeric(16,2) AS gross,
       round(avg(o.order_amount),2) AS avg_amount,
       count(f.order_id) AS new_clients, s.spend
FROM stg.campaign_spend s
JOIN stg.campaigns p USING(campaign_id)
LEFT JOIN stg.orders o
  ON o.campaign_id=s.campaign_id AND o.order_dt=s.report_dt AND o.order_status='completed'
LEFT JOIN audit_first f ON f.customer_id=o.customer_id AND f.order_id=o.order_id
GROUP BY s.campaign_id,s.report_dt,p.channel_id,s.spend
DISTRIBUTED BY (campaign_id);

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM audit_expected a FULL JOIN cdm.dm_sales_performance m
          USING (campaign_id, report_dt, channel_id)
        WHERE (a.orders,a.clients,a.gross,a.avg_amount,a.new_clients,a.spend,a.gross,
               round((a.gross-a.spend)/nullif(a.spend,0),8))
            IS DISTINCT FROM (m.orders_count,m.customers_count,m.order_amount,m.avg_order_amount,
                              m.new_customers,m.spend,m.revenue,m.roi)
    ) THEN
        RAISE EXCEPTION 'Independent daily STG-to-CDM reconciliation failed';
    END IF;
    IF EXISTS (
        SELECT 1 FROM cdm.dm_sales_performance m JOIN stg.campaigns p USING(campaign_id)
        JOIN stg.channels c ON c.channel_id=p.channel_id
        WHERE (m.campaign_name,m.channel_name,m.campaign_budget)
              IS DISTINCT FROM (p.campaign_name,c.channel_name,p.budget)
    ) THEN
        RAISE EXCEPTION 'Wrong campaign or channel projection';
    END IF;
END $$;

SELECT 'PASS: minima, relationships, baskets and every CDM row' AS checks,
       count(*) AS mart_rows, sum(orders_count) AS completed_orders,
       sum(new_customers) AS newly_acquired, sum(spend) AS spend, sum(revenue) AS revenue
FROM cdm.dm_sales_performance;
