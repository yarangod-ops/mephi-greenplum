-- 1. Лучшие кампании по ROI за весь период.
SELECT campaign_id, max(campaign_name) AS campaign, sum(spend) AS spend,
       sum(revenue) AS revenue, round((sum(revenue)-sum(spend))/nullif(sum(spend),0),3) AS roi
FROM cdm.dm_sales_performance
GROUP BY campaign_id HAVING sum(spend) > 0 ORDER BY roi DESC,campaign_id LIMIT 5;

-- 2. Расходы и бюджет кампании.
SELECT campaign_id, max(campaign_name) AS campaign, max(campaign_budget) AS budget,
       sum(spend) AS actual, max(campaign_budget)-sum(spend) AS balance,
       round(100*sum(spend)/nullif(max(campaign_budget),0),1) AS used_pct
FROM cdm.dm_sales_performance GROUP BY campaign_id ORDER BY used_pct DESC,campaign_id;

-- 3. Новые покупатели и стоимость привлечения.
SELECT campaign_id, max(campaign_name) AS campaign, sum(new_customers) AS new_customers,
       sum(orders_count) AS completed_orders,
       round(100*sum(new_customers)::numeric/nullif(sum(orders_count),0),1) AS new_orders_pct,
       round(sum(spend)/nullif(sum(new_customers),0),2) AS acquisition_cost
FROM cdm.dm_sales_performance GROUP BY campaign_id ORDER BY new_customers DESC,campaign_id;

-- 4. Результаты по рекламным каналам.
SELECT channel_id,max(channel_name) AS channel,sum(orders_count) AS orders,
       sum(new_customers) AS new_customers,sum(spend) AS spend,sum(revenue) AS revenue,
       round((sum(revenue)-sum(spend))/nullif(sum(spend),0),3) AS roi
FROM cdm.dm_sales_performance GROUP BY channel_id ORDER BY revenue DESC,channel_id;
