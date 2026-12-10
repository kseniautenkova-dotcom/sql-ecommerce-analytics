-- Вопрос: Насколько выручка сконцентрирована у крупных продавцов (принцип Парето)?
-- Подход: NTILE(4) делит продавцов на квартили по выручке, затем агрегируем по квартилям.
-- Вывод: Ярко выраженный Парето: верхние 25% продавцов дают 87% выручки, нижние 25% — менее 1%.
WITH seller_revenue AS (
    SELECT seller_id, SUM(price) AS revenue
    FROM order_items
    GROUP BY seller_id
),
q AS (
    SELECT *, NTILE(4) OVER (ORDER BY revenue DESC) AS quartile
    FROM seller_revenue
)
SELECT
    quartile,
    COUNT(*)                                                    AS sellers_cnt,
    ROUND(MIN(revenue), 0)                                      AS min_revenue,
    ROUND(MAX(revenue), 0)                                      AS max_revenue,
    ROUND(100.0 * SUM(revenue) / SUM(SUM(revenue)) OVER (), 1)  AS revenue_share_pct
FROM q
GROUP BY quartile
ORDER BY quartile;
