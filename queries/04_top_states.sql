-- Вопрос: Из каких штатов Бразилии больше всего выручки и какой средний чек?
-- Подход: JOIN orders -> customers -> order_items, только доставленные заказы, HAVING для отсечения малых штатов.
-- Вывод: Сан-Паулу (SP) даёт более трети выручки, но средний чек там самый низкий; в отдалённых штатах (BA, GO) чек выше — вероятно, из-за реже заказываемых мелких покупок.
SELECT
    c.customer_state,
    COUNT(DISTINCT o.order_id)                               AS orders_cnt,
    ROUND(SUM(oi.price), 0)                                  AS revenue,
    ROUND(SUM(oi.price) / COUNT(DISTINCT o.order_id), 2)     AS avg_order_value
FROM orders o
JOIN customers   c  ON c.customer_id = o.customer_id
JOIN order_items oi ON oi.order_id   = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY c.customer_state
HAVING COUNT(DISTINCT o.order_id) >= 1000
ORDER BY revenue DESC
LIMIT 10;
