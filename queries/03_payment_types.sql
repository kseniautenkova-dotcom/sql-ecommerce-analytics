-- Вопрос: Какими способами платят покупатели, каков средний чек и число платежей в рассрочку?
-- Подход: агрегаты по таблице платежей с группировкой по типу оплаты.
-- Вывод: Кредитная карта — основной способ (~74% платежей, ~79% суммы), в среднем в 3,5 платежа. Второе место — boleto (банковский счёт).
SELECT
    payment_type,
    COUNT(*)                              AS payments_cnt,
    ROUND(SUM(payment_value), 0)          AS total_value,
    ROUND(AVG(payment_value), 2)          AS avg_value,
    ROUND(AVG(payment_installments), 2)   AS avg_installments
FROM order_payments
GROUP BY payment_type
ORDER BY total_value DESC;
