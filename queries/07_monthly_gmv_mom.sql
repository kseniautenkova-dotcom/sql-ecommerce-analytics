-- Вопрос: Как менялся GMV по месяцам и каков рост месяц к месяцу (MoM)?
-- Подход: CTE с помесячной агрегацией, LAG() для значения прошлого месяца.
--         Исключаем отменённые/недоступные заказы и неполные месяцы на краях (до 2017-01 и после 2018-08).
-- Вывод: Быстрый рост в 2017 году, пик в ноябре 2017 (Black Friday, +~50% MoM), затем выход на плато ~1 млн в месяц в 2018.
-- rows: 20
WITH monthly AS (
    SELECT
        DATE_TRUNC('month', o.order_purchase_timestamp)::date AS month,
        COUNT(DISTINCT o.order_id)                            AS orders_cnt,
        SUM(oi.price + oi.freight_value)                      AS gmv
    FROM orders o
    JOIN order_items oi USING (order_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
      AND o.order_purchase_timestamp >= '2017-01-01'
      AND o.order_purchase_timestamp <  '2018-09-01'
    GROUP BY 1
)
SELECT
    month,
    orders_cnt,
    ROUND(gmv, 0)                                                       AS gmv,
    ROUND(100.0 * (gmv - LAG(gmv) OVER (ORDER BY month)) / LAG(gmv) OVER (ORDER BY month), 1) AS mom_growth_pct
FROM monthly
ORDER BY month;
