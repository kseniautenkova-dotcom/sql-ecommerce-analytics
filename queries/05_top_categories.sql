-- Вопрос: Какие категории товаров приносят больше всего выручки?
-- Подход: JOIN позиций с товарами и таблицей перевода (LEFT JOIN — не у всех категорий есть перевод),
--         COALESCE для пустых категорий.
-- Вывод: Лидеры по выручке — health_beauty, watches_gifts и bed_bath_table. У watches_gifts высокая цена (≈200), у bed_bath_table — объём при низкой цене.
SELECT
    COALESCE(t.product_category_name_english, p.product_category_name, 'unknown') AS category,
    COUNT(*)                         AS items_sold,
    ROUND(SUM(oi.price), 0)          AS revenue,
    ROUND(AVG(oi.price), 2)          AS avg_price
FROM order_items oi
JOIN products p                   ON p.product_id = oi.product_id
LEFT JOIN category_translation t  ON t.product_category_name = p.product_category_name
GROUP BY 1
ORDER BY revenue DESC
LIMIT 10;
