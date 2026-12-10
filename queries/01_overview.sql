-- Вопрос: Каков общий масштаб данных — сколько заказов, покупателей, продавцов, за какой период?
-- Подход: простые агрегаты COUNT / MIN / MAX по таблице заказов и скалярные подзапросы.
-- Вывод: Около 99 тыс. заказов от 96 тыс. уникальных покупателей за сентябрь 2016 — октябрь 2018; ~3 тыс. продавцов и ~33 тыс. товаров.
SELECT
    COUNT(*)                                        AS orders_cnt,
    COUNT(DISTINCT c.customer_unique_id)            AS unique_customers,
    (SELECT COUNT(*) FROM sellers)                  AS sellers_cnt,
    (SELECT COUNT(*) FROM products)                 AS products_cnt,
    MIN(o.order_purchase_timestamp)::date           AS first_order,
    MAX(o.order_purchase_timestamp)::date           AS last_order
FROM orders o
JOIN customers c USING (customer_id);
