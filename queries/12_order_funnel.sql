-- Вопрос: Сколько заказов проходят каждый этап воронки created → approved → shipped → delivered?
-- Подход: этап считаем по заполненности временных меток; конверсия от предыдущего шага через LAG().
-- Вывод: Воронка почти без потерь: 97% заказов доходят до доставки. Самый большой отвал — между подтверждением и передачей в доставку (~1,6%).
WITH stages AS (
    SELECT 1 AS step, 'created'   AS stage, COUNT(*) AS orders_cnt FROM orders
    UNION ALL
    SELECT 2, 'approved',  COUNT(*) FROM orders WHERE order_approved_at IS NOT NULL
    UNION ALL
    SELECT 3, 'shipped',   COUNT(*) FROM orders WHERE order_delivered_carrier_date IS NOT NULL
    UNION ALL
    SELECT 4, 'delivered', COUNT(*) FROM orders WHERE order_delivered_customer_date IS NOT NULL
)
SELECT
    step,
    stage,
    orders_cnt,
    ROUND(100.0 * orders_cnt / FIRST_VALUE(orders_cnt) OVER (ORDER BY step), 2)  AS from_start_pct,
    ROUND(100.0 * orders_cnt / LAG(orders_cnt) OVER (ORDER BY step), 2)          AS from_prev_step_pct
FROM stages
ORDER BY step;
