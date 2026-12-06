TRUNCATE dds.dim_customers, dds.dim_channels, dds.dim_campaigns, dds.fact_orders,
         dds.fact_order_items, dds.fact_campaign_spend, cdm.dm_sales_performance;

INSERT INTO dds.dim_customers SELECT DISTINCT *, current_timestamp, 'stg.customers' FROM stg.customers;
INSERT INTO dds.dim_channels SELECT DISTINCT *, current_timestamp, 'stg.channels' FROM stg.channels;
INSERT INTO dds.dim_campaigns SELECT DISTINCT *, current_timestamp, 'stg.campaigns' FROM stg.campaigns;
INSERT INTO dds.fact_orders SELECT *, current_timestamp, 'stg.orders' FROM stg.orders;
INSERT INTO dds.fact_order_items SELECT *, current_timestamp, 'stg.order_items' FROM stg.order_items;
INSERT INTO dds.fact_campaign_spend SELECT *, current_timestamp, 'stg.campaign_spend' FROM stg.campaign_spend;
ANALYZE dds.fact_orders;
ANALYZE dds.fact_order_items;
ANALYZE dds.fact_campaign_spend;

WITH completed AS (
    SELECT *, row_number() OVER (PARTITION BY customer_id ORDER BY order_dt, order_id) AS purchase
    FROM dds.fact_orders WHERE order_status = 'completed'
), daily AS (
    SELECT order_dt, campaign_id, count(*) AS orders_count,
           count(DISTINCT customer_id) AS customers_count, sum(order_amount) AS gross,
           avg(order_amount) AS avg_order_amount, count(*) FILTER (WHERE purchase = 1) AS acquired
    FROM completed GROUP BY order_dt, campaign_id
), spending AS (
    SELECT s.*, p.campaign_name, p.channel_id, c.channel_name,
           p.budget AS campaign_budget
    FROM dds.fact_campaign_spend s
    JOIN dds.dim_campaigns p USING (campaign_id)
    JOIN dds.dim_channels c ON c.channel_id = p.channel_id
)
INSERT INTO cdm.dm_sales_performance
SELECT s.report_dt, s.campaign_id, s.campaign_name, s.channel_id, s.channel_name,
       coalesce(o.orders_count,0), coalesce(o.customers_count,0), coalesce(o.gross,0),
       round(o.avg_order_amount,2), coalesce(o.acquired,0), s.campaign_budget,
       s.spend, coalesce(o.gross,0),
       round((coalesce(o.gross,0) - s.spend) / nullif(s.spend,0), 8)
FROM spending s
LEFT JOIN daily o ON (o.order_dt,o.campaign_id)=(s.report_dt,s.campaign_id);

ANALYZE cdm.dm_sales_performance;
