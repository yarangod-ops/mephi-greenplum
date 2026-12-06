CREATE SCHEMA IF NOT EXISTS stg;
CREATE SCHEMA IF NOT EXISTS dds;
CREATE SCHEMA IF NOT EXISTS cdm;

CREATE TABLE IF NOT EXISTS stg.customers (
    customer_id int NOT NULL,
    customer_name text NOT NULL,
    signup_dt date NOT NULL,
    region text NOT NULL,
    customer_segment text NOT NULL
) DISTRIBUTED BY (customer_id);
CREATE TABLE IF NOT EXISTS stg.channels (
    channel_id int NOT NULL, channel_name text NOT NULL, channel_type text NOT NULL
) DISTRIBUTED REPLICATED;
CREATE TABLE IF NOT EXISTS stg.campaigns (
    campaign_id int NOT NULL, campaign_name text NOT NULL, channel_id int NOT NULL,
    start_dt date NOT NULL, end_dt date NOT NULL, budget numeric(14,2) NOT NULL
) DISTRIBUTED REPLICATED;
CREATE TABLE IF NOT EXISTS stg.orders (
    order_id int NOT NULL, order_dt date NOT NULL, customer_id int NOT NULL,
    campaign_id int NOT NULL, order_amount numeric(14,2) NOT NULL,
    order_status text NOT NULL CHECK (order_status IN ('completed','cancelled','returned'))
) DISTRIBUTED BY (order_id);
CREATE TABLE IF NOT EXISTS stg.order_items (
    order_item_id int NOT NULL, order_id int NOT NULL, product_id int NOT NULL,
    product_name text NOT NULL, quantity int NOT NULL CHECK (quantity > 0),
    price numeric(12,2) NOT NULL CHECK (price > 0)
) DISTRIBUTED BY (order_id);
CREATE TABLE IF NOT EXISTS stg.campaign_spend (
    campaign_id int NOT NULL, report_dt date NOT NULL,
    spend numeric(14,2) NOT NULL CHECK (spend >= 0)
) DISTRIBUTED BY (campaign_id);

CREATE TABLE IF NOT EXISTS dds.dim_customers (
    LIKE stg.customers INCLUDING ALL,
    load_dt timestamptz NOT NULL, load_src text NOT NULL
) DISTRIBUTED REPLICATED;
CREATE TABLE IF NOT EXISTS dds.dim_channels (
    LIKE stg.channels INCLUDING ALL,
    load_dt timestamptz NOT NULL, load_src text NOT NULL
) DISTRIBUTED REPLICATED;
CREATE TABLE IF NOT EXISTS dds.dim_campaigns (
    LIKE stg.campaigns INCLUDING ALL,
    load_dt timestamptz NOT NULL, load_src text NOT NULL
) DISTRIBUTED REPLICATED;
CREATE TABLE IF NOT EXISTS dds.fact_orders (
    LIKE stg.orders INCLUDING ALL,
    load_dt timestamptz NOT NULL, load_src text NOT NULL,
    PRIMARY KEY (order_id, order_dt)
) DISTRIBUTED BY (order_id)
PARTITION BY RANGE (order_dt);
CREATE TABLE IF NOT EXISTS dds.fact_orders_202601 PARTITION OF dds.fact_orders
    FOR VALUES FROM ('2026-01-01') TO ('2026-02-01');
CREATE TABLE IF NOT EXISTS dds.fact_orders_202602 PARTITION OF dds.fact_orders
    FOR VALUES FROM ('2026-02-01') TO ('2026-03-01');
CREATE TABLE IF NOT EXISTS dds.fact_orders_202603 PARTITION OF dds.fact_orders
    FOR VALUES FROM ('2026-03-01') TO ('2026-04-01');

CREATE TABLE IF NOT EXISTS dds.fact_order_items (
    LIKE stg.order_items INCLUDING ALL,
    load_dt timestamptz NOT NULL, load_src text NOT NULL,
    PRIMARY KEY (order_id, order_item_id)
) DISTRIBUTED BY (order_id);
CREATE TABLE IF NOT EXISTS dds.fact_campaign_spend (
    LIKE stg.campaign_spend INCLUDING ALL,
    load_dt timestamptz NOT NULL, load_src text NOT NULL,
    PRIMARY KEY (campaign_id, report_dt)
) DISTRIBUTED BY (campaign_id);

CREATE TABLE IF NOT EXISTS cdm.dm_sales_performance (
    report_dt date NOT NULL,
    campaign_id int NOT NULL,
    campaign_name text NOT NULL,
    channel_id int NOT NULL,
    channel_name text NOT NULL,
    orders_count bigint NOT NULL,
    customers_count bigint NOT NULL,
    order_amount numeric(16,2) NOT NULL,
    avg_order_amount numeric(16,2),
    new_customers bigint NOT NULL,
    campaign_budget numeric(16,2) NOT NULL,
    spend numeric(16,2) NOT NULL,
    revenue numeric(16,2) NOT NULL,
    roi numeric(18,8),
    PRIMARY KEY (campaign_id, report_dt, channel_id)
) DISTRIBUTED BY (campaign_id)
PARTITION BY RANGE (report_dt);
CREATE TABLE IF NOT EXISTS cdm.dm_sales_202601 PARTITION OF cdm.dm_sales_performance
    FOR VALUES FROM ('2026-01-01') TO ('2026-02-01');
CREATE TABLE IF NOT EXISTS cdm.dm_sales_202602 PARTITION OF cdm.dm_sales_performance
    FOR VALUES FROM ('2026-02-01') TO ('2026-03-01');
CREATE TABLE IF NOT EXISTS cdm.dm_sales_202603 PARTITION OF cdm.dm_sales_performance
    FOR VALUES FROM ('2026-03-01') TO ('2026-04-01');
