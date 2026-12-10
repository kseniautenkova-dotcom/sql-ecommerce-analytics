-- Вопрос: Как часто заказы доставляются позже обещанной даты и в каких штатах хуже всего?
-- Подход: разница между фактической и ожидаемой датой доставки, доля опозданий по штатам.
-- Вывод: Хуже всего с доставкой на северо-востоке (MA, CE, BA): до 20% опозданий и 20+ дней доставки. Из крупных штатов выделяется RJ — 13,5% опозданий.
SELECT
    c.customer_state,
    COUNT(*)                                                                    AS delivered_orders,
    ROUND(AVG(EXTRACT(EPOCH FROM (o.order_delivered_customer_date - o.order_purchase_timestamp)) / 86400), 1)
                                                                                AS avg_delivery_days,
    ROUND(100.0 * AVG((o.order_delivered_customer_date > o.order_estimated_delivery_date)::int), 1)
                                                                                AS late_pct,
    ROUND(AVG(o.order_delivered_customer_date::date - o.order_estimated_delivery_date::date)
          FILTER (WHERE o.order_delivered_customer_date > o.order_estimated_delivery_date), 1)
                                                                                AS avg_days_late_when_late
FROM orders o
JOIN customers c USING (customer_id)
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY c.customer_state
HAVING COUNT(*) >= 500
ORDER BY late_pct DESC
LIMIT 10;
