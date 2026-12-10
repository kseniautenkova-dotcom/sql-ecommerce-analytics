-- Вопрос: Кто лучшие продавцы по выручке, и в какой квартиль (NTILE) они попадают?
-- Подход: агрегаты по продавцам, RANK() по выручке, NTILE(4) для квартилей,
--         плюс средняя оценка отзывов и доля выручки топ-продавца от всего рынка.
-- Вывод: Топ-10 продавцов — в основном из SP, каждый даёт лишь 1–1,7% выручки: рынок не монополизирован. У части лидеров рейтинг ниже 4.
WITH seller_stats AS (
    SELECT
        oi.seller_id,
        s.seller_state,
        COUNT(DISTINCT oi.order_id)   AS orders_cnt,
        SUM(oi.price)                 AS revenue
    FROM order_items oi
    JOIN sellers s USING (seller_id)
    JOIN orders  o USING (order_id)
    WHERE o.order_status = 'delivered'
    GROUP BY oi.seller_id, s.seller_state
),
seller_reviews AS (
    SELECT oi.seller_id, AVG(r.review_score) AS avg_score
    FROM (SELECT DISTINCT order_id, seller_id FROM order_items) oi
    JOIN order_reviews r USING (order_id)
    GROUP BY oi.seller_id
)
SELECT
    RANK()  OVER (ORDER BY ss.revenue DESC)                     AS revenue_rank,
    LEFT(ss.seller_id, 8) || '…'                                AS seller_id,
    ss.seller_state,
    ss.orders_cnt,
    ROUND(ss.revenue, 0)                                        AS revenue,
    ROUND(100.0 * ss.revenue / SUM(ss.revenue) OVER (), 2)      AS market_share_pct,
    ROUND(sr.avg_score, 2)                                      AS avg_review,
    NTILE(4) OVER (ORDER BY ss.revenue DESC)                    AS revenue_quartile
FROM seller_stats ss
LEFT JOIN seller_reviews sr USING (seller_id)
ORDER BY revenue_rank
LIMIT 10;
