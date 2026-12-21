-- Zippto Night Owl: Business Questions Part B (SQLite)
-- Requires orders_clean, raw_orders, experiment, stores, rider_cost, and store_night_costs.
-- store_night_costs contains 1 row per night-enabled store per date, including zero-order dates.
-- Contribution = 22% * (GMV + negative refund_gmv - discount) + delivery_fee - rider_cost - 7 - night store cost.

-- Q6: Contribution margin per order, night versus day since launch
WITH variable AS (
 SELECT o.hour_band, COUNT(*) AS orders,
 SUM(0.22 * (o.gmv + o.refund_gmv - o.discount) + o.delivery_fee - r.rider_cost_per_order - 7.0) AS variable_margin
 FROM orders_clean o JOIN rider_cost r ON o.hour = r.hour
 WHERE o.created_at_ist >= '2026-09-28'
 GROUP BY o.hour_band
), total_store_cost AS (SELECT SUM(store_cost) AS cost FROM store_night_costs)
SELECT v.hour_band, v.orders,
 ROUND(v.variable_margin / v.orders,2) AS before_store_cost_per_order,
 ROUND((v.variable_margin - CASE WHEN v.hour_band = 'Night' THEN s.cost ELSE 0 END)/v.orders,2) AS contribution_per_order_inr
FROM variable v CROSS JOIN total_store_cost s ORDER BY v.hour_band;

-- Q7: City with most negative night contribution margin per order
WITH variable AS (
 SELECT o.city_clean AS city, COUNT(*) AS orders,
 SUM(0.22 * (o.gmv + o.refund_gmv - o.discount) + o.delivery_fee - r.rider_cost_per_order - 7.0) AS margin_pre_store
 FROM orders_clean o JOIN rider_cost r ON r.hour = o.hour
 WHERE o.created_at_ist >= '2026-09-28' AND o.hour_band = 'Night'
 GROUP BY o.city_clean
), fixed AS (
 SELECT city, SUM(store_cost) AS night_store_cost FROM store_night_costs GROUP BY city
)
SELECT v.city, v.orders,
 ROUND((v.margin_pre_store - f.night_store_cost) / v.orders, 2) AS night_contribution_per_order_inr
FROM variable v JOIN fixed f ON v.city=f.city
ORDER BY night_contribution_per_order_inr ASC;

-- Q8: Night repeat rate (% of night customers with 2+ night orders since launch)
WITH customer_counts AS (
 SELECT customer_id, COUNT(*) AS num_night_orders
 FROM orders_clean
 WHERE created_at_ist >= '2026-09-28' AND hour_band = 'Night'
 GROUP BY customer_id
)
SELECT COUNT(*) AS night_customers,
 SUM(CASE WHEN num_night_orders>=2 THEN 1 ELSE 0 END) AS repeat_night_customers,
 ROUND(100.0 * SUM(CASE WHEN num_night_orders>=2 THEN 1 ELSE 0 END) / COUNT(*), 2) AS repeat_rate_pct
FROM customer_counts;

-- Q9: Refunded GMV / GMV for night and day since launch
SELECT hour_band,
 ROUND(SUM(gmv),2) AS gross_gmv_inr,
 ROUND(-SUM(refund_gmv),2) AS refunded_gmv_inr,
 ROUND(100.0 * (-SUM(refund_gmv))/SUM(gmv),2) AS refund_rate_pct
FROM orders_clean
WHERE created_at_ist >= '2026-09-28'
GROUP BY hour_band ORDER BY hour_band;

-- Q10: Duplicate rows removed by order_id from raw data
SELECT COUNT(*) - COUNT(DISTINCT order_id) AS duplicate_rows_removed FROM raw_orders;

-- Q11: Raw rows timestamped in UTC (ISO string with trailing Z)
SELECT SUM(CASE WHEN TRIM(created_at) LIKE '%Z' THEN 1 ELSE 0 END) AS raw_utc_rows FROM raw_orders;

-- Q12: Night orders per assigned user by experimental group and lift (all assigned users, including zero-order)
WITH users AS (
 SELECT experiment_group, COUNT(*) AS assigned_users FROM experiment GROUP BY experiment_group
), orders_by_group AS (
 SELECT e.experiment_group, COUNT(*) AS night_orders
 FROM orders_clean o JOIN experiment e ON o.customer_id=e.customer_id
 WHERE o.created_at_ist >= '2026-09-28' AND o.hour_band='Night'
 GROUP BY e.experiment_group
), rates AS (
 SELECT u.experiment_group,u.assigned_users,COALESCE(o.night_orders,0) AS night_orders,
 1.0*COALESCE(o.night_orders,0)/u.assigned_users AS night_orders_per_assigned_user
 FROM users u LEFT JOIN orders_by_group o ON u.experiment_group=o.experiment_group
)
SELECT experiment_group,assigned_users,night_orders,
 ROUND(night_orders_per_assigned_user,6) AS night_orders_per_assigned_user,
 ROUND(100.0 * (MAX(CASE WHEN experiment_group='free_delivery' THEN night_orders_per_assigned_user END) OVER () /
 MAX(CASE WHEN experiment_group='control' THEN night_orders_per_assigned_user END) OVER () - 1),2) AS free_vs_control_lift_pct
FROM rates ORDER BY experiment_group;
