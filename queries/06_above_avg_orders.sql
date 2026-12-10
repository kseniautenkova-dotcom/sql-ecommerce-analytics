-- Вопрос: Какая доля заказов имеет чек выше среднего и сколько они дают выручки?
-- Подход: подзапрос в FROM считает сумму каждого заказа, скалярный подзапрос — средний чек.
-- Вывод: Около 29% заказов с чеком выше среднего дают ~67% выручки — распределение чеков сильно скошено вправо.
SELECT
    CASE WHEN order_total > (SELECT AVG(s) FROM (SELECT SUM(price) s FROM order_items GROUP BY order_id) x)
         THEN 'выше среднего' ELSE 'не выше среднего' END        AS segment,
    COUNT(*)                                                   AS orders_cnt,
    ROUND(SUM(order_total), 0)                                 AS revenue,
    ROUND(100.0 * SUM(order_total) / SUM(SUM(order_total)) OVER (), 1) AS revenue_share_pct
FROM (
    SELECT order_id, SUM(price) AS order_total
    FROM order_items
    GROUP BY order_id
) t
GROUP BY 1;
