-- Вопрос: Как накапливалась выручка в 2018 году и какое скользящее среднее за 3 месяца?
-- Подход: оконные функции SUM() OVER (ORDER BY ...) для нарастающего итога
--         и AVG() OVER (ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) для скользящего среднего.
-- Вывод: В 2018 году выручка стабильна: скользящее среднее держится в диапазоне 0,85–0,97 млн, к концу периода тренд слегка снижается.
WITH monthly AS (
    SELECT DATE_TRUNC('month', o.order_purchase_timestamp)::date AS month,
           SUM(oi.price) AS revenue
    FROM orders o
    JOIN order_items oi USING (order_id)
    WHERE o.order_status = 'delivered'
      AND o.order_purchase_timestamp >= '2018-01-01'
      AND o.order_purchase_timestamp <  '2018-09-01'
    GROUP BY 1
)
SELECT
    month,
    ROUND(revenue, 0)                                                            AS revenue,
    ROUND(SUM(revenue) OVER (ORDER BY month), 0)                                 AS running_total,
    ROUND(AVG(revenue) OVER (ORDER BY month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 0) AS moving_avg_3m
FROM monthly
ORDER BY month;
