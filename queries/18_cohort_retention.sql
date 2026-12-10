-- Вопрос: Какая доля покупателей из каждой месячной когорты возвращается в последующие месяцы?
-- Подход: когорта = месяц первой покупки (MIN() OVER по покупателю), номер месяца жизни через AGE(),
--         затем доля активных от размера когорты в формате "широкой" таблицы (FILTER).
-- Вывод: Удержание когорт крайне низкое: в следующем месяце возвращается <1%, за год — около 3%. Подтверждает вывод запроса 13.
-- rows: 20
WITH orders_u AS (
    SELECT
        c.customer_unique_id,
        DATE_TRUNC('month', o.order_purchase_timestamp)::date AS order_month
    FROM orders o
    JOIN customers c USING (customer_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
),
with_cohort AS (
    SELECT DISTINCT
        customer_unique_id,
        order_month,
        MIN(order_month) OVER (PARTITION BY customer_unique_id) AS cohort_month
    FROM orders_u
),
indexed AS (
    SELECT *,
        (EXTRACT(YEAR FROM AGE(order_month, cohort_month)) * 12
         + EXTRACT(MONTH FROM AGE(order_month, cohort_month)))::int AS month_n
    FROM with_cohort
),
cohort_size AS (
    SELECT cohort_month, COUNT(DISTINCT customer_unique_id) AS size
    FROM indexed WHERE month_n = 0 GROUP BY cohort_month
)
SELECT
    i.cohort_month,
    cs.size                                                                                      AS cohort_size,
    ROUND(100.0 * COUNT(DISTINCT i.customer_unique_id) FILTER (WHERE month_n = 1) / cs.size, 2)  AS m1_pct,
    ROUND(100.0 * COUNT(DISTINCT i.customer_unique_id) FILTER (WHERE month_n = 2) / cs.size, 2)  AS m2_pct,
    ROUND(100.0 * COUNT(DISTINCT i.customer_unique_id) FILTER (WHERE month_n = 3) / cs.size, 2)  AS m3_pct,
    ROUND(100.0 * COUNT(DISTINCT i.customer_unique_id) FILTER (WHERE month_n = 6) / cs.size, 2)  AS m6_pct,
    ROUND(100.0 * COUNT(DISTINCT i.customer_unique_id) FILTER (WHERE month_n BETWEEN 1 AND 12) / cs.size, 2) AS any_within_12m_pct
FROM indexed i
JOIN cohort_size cs USING (cohort_month)
WHERE i.cohort_month BETWEEN '2017-01-01' AND '2017-12-01'
GROUP BY i.cohort_month, cs.size
ORDER BY i.cohort_month;
