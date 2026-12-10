-- Вопрос: Какая доля покупателей возвращается за повторной покупкой?
-- Подход: считаем заказы на customer_unique_id (customer_id уникален для каждого заказа!),
--         затем распределение по числу заказов.
-- Вывод: Только ~3% покупателей совершили больше одного заказа — у маркетплейса очень низкое удержание.
WITH per_customer AS (
    SELECT c.customer_unique_id, COUNT(*) AS orders_cnt
    FROM orders o
    JOIN customers c USING (customer_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY c.customer_unique_id
)
SELECT
    CASE WHEN orders_cnt >= 4 THEN '4+' ELSE orders_cnt::text END   AS orders_per_customer,
    COUNT(*)                                                       AS customers_cnt,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)             AS customers_pct
FROM per_customer
GROUP BY 1
ORDER BY 1;
