-- Вопрос: Какой самый продаваемый товар в каждой из топ-категорий?
-- Подход: CTE с продажами по товару, ROW_NUMBER() OVER (PARTITION BY категория) и фильтр rn = 1.
-- Вывод: Внутри категорий нет явного товара-лидера: топ-товар даёт обычно 0,5–5% выручки категории — ассортимент «длинный хвост».
WITH product_sales AS (
    SELECT
        COALESCE(t.product_category_name_english, 'unknown') AS category,
        oi.product_id,
        COUNT(*)            AS items_sold,
        SUM(oi.price)       AS revenue
    FROM order_items oi
    JOIN products p                  ON p.product_id = oi.product_id
    LEFT JOIN category_translation t ON t.product_category_name = p.product_category_name
    GROUP BY 1, 2
),
ranked AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY category ORDER BY items_sold DESC, revenue DESC) AS rn,
           SUM(revenue) OVER (PARTITION BY category) AS category_revenue
    FROM product_sales
)
SELECT category,
       LEFT(product_id, 8) || '…'                           AS product_id,
       items_sold,
       ROUND(revenue, 0)                                     AS product_revenue,
       ROUND(100.0 * revenue / category_revenue, 1)          AS share_of_category_pct
FROM ranked
WHERE rn = 1
ORDER BY category_revenue DESC
LIMIT 10;
