-- Q1
SELECT
    COUNT(*) AS delivered_orders
FROM orders_clean;

-- Q2
SELECT
    city_clean AS city,
    ROUND(SUM(net_gmv), 2) AS net_gmv_inr
FROM orders_clean
WHERE created_at_ist >= '2026-09-28'
GROUP BY city_clean
ORDER BY net_gmv_inr DESC;

-- Q3
SELECT
    COUNT(*) AS total_orders,

    SUM(
        CASE
            WHEN hour_band = 'Night'
            THEN 1
            ELSE 0
        END
    ) AS night_orders,

    ROUND(
        100.0 * SUM(
            CASE
                WHEN hour_band = 'Night'
                THEN 1
                ELSE 0
            END
        ) / COUNT(*),
        2
    ) AS night_order_share_pct

FROM orders_clean

WHERE created_at_ist >= '2026-09-28';

-- Q4
SELECT
    hour_band,

    COUNT(*) AS total_orders,

    ROUND(
        AVG(gmv),
        2
    ) AS average_order_value

FROM orders_clean

WHERE created_at_ist >= '2026-09-28'

GROUP BY hour_band

ORDER BY hour_band;

-- Q5
SELECT
    hour_band,

    COUNT(*) AS total_orders,

    SUM(
        CASE
            WHEN delivered_minutes <= promised_minutes
            THEN 1
            ELSE 0
        END
    ) AS on_time_orders,

    ROUND(
        100.0 * SUM(
            CASE
                WHEN delivered_minutes <= promised_minutes
                THEN 1
                ELSE 0
            END
        ) / COUNT(*),
        2
    ) AS on_time_Deliverypercentage

FROM orders_clean

WHERE created_at_ist >= '2026-09-28'

GROUP BY hour_band

ORDER BY hour_band;

