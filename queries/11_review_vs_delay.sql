-- Вопрос: Как опоздание доставки влияет на оценку в отзыве?
-- Подход: бакеты по числу дней относительно обещанной даты (CASE), средняя оценка и доля плохих (1–2) отзывов.
-- Вывод: Ключевой вывод: при опоздании оценка резко падает — с 4,3 до 1,7, доля плохих отзывов растёт с 9% до 79%. Своевременность доставки — главный драйвер удовлетворённости.
WITH d AS (
    SELECT
        o.order_id,
        o.order_delivered_customer_date::date - o.order_estimated_delivery_date::date AS delay_days,
        r.review_score
    FROM orders o
    JOIN order_reviews r USING (order_id)
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
)
SELECT
    CASE
        WHEN delay_days <= -7 THEN '1. раньше на 7+ дней'
        WHEN delay_days <=  0 THEN '2. вовремя (0–6 дней раньше)'
        WHEN delay_days <=  3 THEN '3. опоздание 1–3 дня'
        WHEN delay_days <=  7 THEN '4. опоздание 4–7 дней'
        ELSE                       '5. опоздание 8+ дней'
    END                                                        AS delay_bucket,
    COUNT(*)                                                   AS reviews_cnt,
    ROUND(AVG(review_score), 2)                                AS avg_score,
    ROUND(100.0 * AVG((review_score <= 2)::int), 1)            AS bad_reviews_pct
FROM d
GROUP BY 1
ORDER BY 1;
