-- Вопрос: Как распределены заказы по статусам?
-- Подход: GROUP BY по статусу + доля от общего числа через оконную SUM() OVER ().
-- Вывод: 97% заказов доставлены; отмены и «недоступно» вместе — около 1,2%. Для выручки корректно брать delivered или исключать canceled/unavailable.
SELECT
    order_status,
    COUNT(*)                                                   AS orders_cnt,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)         AS share_pct
FROM orders
GROUP BY order_status
ORDER BY orders_cnt DESC;
