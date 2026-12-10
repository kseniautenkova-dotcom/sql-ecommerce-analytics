-- Вопрос: Через сколько дней покупатели делают повторный заказ?
-- Подход: LAG() по истории заказов каждого покупателя даёт дату предыдущего заказа,
--         затем перцентили интервала через PERCENTILE_CONT.
-- Вывод: Среди повторных покупок медианный интервал — около 68 дней, четверть возвращается в течение 3 недель.
WITH ordered AS (
    SELECT
        c.customer_unique_id,
        o.order_purchase_timestamp,
        LAG(o.order_purchase_timestamp) OVER (
            PARTITION BY c.customer_unique_id ORDER BY o.order_purchase_timestamp
        ) AS prev_ts
    FROM orders o
    JOIN customers c USING (customer_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
),
gaps AS (
    SELECT EXTRACT(EPOCH FROM (order_purchase_timestamp - prev_ts)) / 86400 AS gap_days
    FROM ordered
    WHERE prev_ts IS NOT NULL
      AND order_purchase_timestamp - prev_ts > INTERVAL '1 hour'  -- отсекаем дубли/разбитые заказы
)
SELECT
    COUNT(*)                                                               AS repeat_orders,
    ROUND(AVG(gap_days)::numeric, 1)                                       AS avg_gap_days,
    ROUND(PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY gap_days)::numeric, 1) AS p25_days,
    ROUND(PERCENTILE_CONT(0.5)  WITHIN GROUP (ORDER BY gap_days)::numeric, 1) AS median_days,
    ROUND(PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY gap_days)::numeric, 1) AS p75_days
FROM gaps;
