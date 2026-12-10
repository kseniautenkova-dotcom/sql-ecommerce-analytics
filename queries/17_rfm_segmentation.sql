-- Вопрос: Как разделить покупателей на сегменты по RFM (Recency, Frequency, Monetary)?
-- Подход: 1) считаем R/F/M на customer_unique_id; дата отсчёта — день после последнего заказа в данных;
--         2) R и M — квинтили через NTILE(5); F — по порогам (почти все клиенты купили один раз,
--            поэтому NTILE по частоте был бы бессмысленным);
--         3) сегменты по правилам CASE.
-- Вывод: Сегменты «Перспективные новички» и «Ценные, но уходят» дают >55% выручки — их стоит удерживать реактивационными кампаниями. Чемпионов и лояльных менее 3%.
WITH base AS (
    SELECT
        c.customer_unique_id,
        MAX(o.order_purchase_timestamp)  AS last_order,
        COUNT(DISTINCT o.order_id)       AS frequency,
        SUM(p.payment_value)             AS monetary
    FROM orders o
    JOIN customers c      USING (customer_id)
    JOIN order_payments p USING (order_id)
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
),
rfm AS (
    SELECT *,
        (SELECT MAX(order_purchase_timestamp) FROM orders)::date + 1 - last_order::date AS recency_days,
        NTILE(5) OVER (ORDER BY last_order)   AS r_score,          -- 5 = самые свежие
        CASE WHEN frequency >= 3 THEN 3 WHEN frequency = 2 THEN 2 ELSE 1 END AS f_score,
        NTILE(5) OVER (ORDER BY monetary)     AS m_score           -- 5 = самые щедрые
    FROM base
),
segments AS (
    SELECT *,
        CASE
            WHEN f_score >= 2 AND r_score >= 4                 THEN 'Чемпионы'
            WHEN f_score >= 2                                  THEN 'Лояльные'
            WHEN r_score >= 4 AND m_score >= 4                 THEN 'Перспективные новички'
            WHEN r_score >= 4                                  THEN 'Новички'
            WHEN r_score <= 2 AND m_score >= 4                 THEN 'Ценные, но уходят'
            WHEN r_score <= 2                                  THEN 'Потерянные'
            ELSE                                                    'Нуждаются во внимании'
        END AS segment
    FROM rfm
)
SELECT
    segment,
    COUNT(*)                                            AS customers_cnt,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)  AS customers_pct,
    ROUND(AVG(recency_days), 0)                         AS avg_recency_days,
    ROUND(AVG(frequency), 2)                            AS avg_frequency,
    ROUND(AVG(monetary), 0)                             AS avg_monetary,
    ROUND(100.0 * SUM(monetary) / SUM(SUM(monetary)) OVER (), 1) AS revenue_share_pct
FROM segments
GROUP BY segment
ORDER BY revenue_share_pct DESC;
