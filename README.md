# SQL-аналитика e-commerce: датасет Olist

<!-- Этот файл генерируется скриптом scripts/run_queries.py из docs/README.template.md и queries/*.sql -->

Учебный портфолио-проект по SQL: анализ реальных данных бразильского маркетплейса **Olist**
(~100 тыс. заказов за 2016–2018 гг.) в PostgreSQL. 18 запросов возрастающей сложности —
от простых агрегатов до RFM-сегментации и когортного анализа удержания.

## Цель

Показать навыки, необходимые аналитику данных:

- проектирование схемы (первичные и внешние ключи, индексы) и загрузка данных через `COPY`;
- `JOIN`, подзапросы, `CTE`, оконные функции (`ROW_NUMBER`, `RANK`, `LAG`, `NTILE`, `FIRST_VALUE`, нарастающие итоги, скользящие средние);
- продуктовые и бизнес-метрики: GMV и рост MoM, воронка заказов, повторные покупки, когорты, RFM;
- умение сформулировать вывод из цифр.

## Данные

[Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) (лицензия CC BY-NC-SA 4.0).
CSV скачиваются скриптом из открытого зеркала на GitHub — репозитория
[`olist/work-at-olist-data`](https://github.com/olist/work-at-olist-data/tree/master/datasets).
Файлы весят ~61 МБ, поэтому в репозиторий не коммитятся (`data/*.csv` в `.gitignore`).

| Таблица | Строк | Описание |
|---|---|---|
| `orders` | 99 441 | заказы: статус и временные метки этапов |
| `order_items` | 112 650 | позиции заказа: товар, продавец, цена, доставка |
| `order_payments` | 103 886 | платежи (заказ может оплачиваться несколькими способами) |
| `order_reviews` | 99 224 | отзывы с оценкой 1–5 |
| `customers` | 99 441 | покупатели (`customer_unique_id` — реальный человек) |
| `sellers` | 3 095 | продавцы |
| `products` | 32 951 | товары и их категории |
| `category_translation` | 71 | перевод категорий на английский |

## Схема

```mermaid
erDiagram
    customers ||--o{ orders : "оформляет"
    orders ||--|{ order_items : "содержит"
    orders ||--o{ order_payments : "оплачивается"
    orders ||--o{ order_reviews : "получает отзыв"
    products ||--o{ order_items : "продаётся в"
    sellers ||--o{ order_items : "продаёт"
    category_translation |o--o{ products : "переводит категорию"

    customers {
        text customer_id PK
        text customer_unique_id
        text customer_city
        char customer_state
    }
    orders {
        text order_id PK
        text customer_id FK
        text order_status
        timestamp order_purchase_timestamp
        timestamp order_approved_at
        timestamp order_delivered_carrier_date
        timestamp order_delivered_customer_date
        timestamp order_estimated_delivery_date
    }
    order_items {
        text order_id PK,FK
        int order_item_id PK
        text product_id FK
        text seller_id FK
        numeric price
        numeric freight_value
    }
    order_payments {
        text order_id PK,FK
        int payment_sequential PK
        text payment_type
        int payment_installments
        numeric payment_value
    }
    order_reviews {
        text review_id PK
        text order_id PK,FK
        smallint review_score
    }
    products {
        text product_id PK
        text product_category_name
        int product_weight_g
    }
    sellers {
        text seller_id PK
        text seller_city
        char seller_state
    }
    category_translation {
        text product_category_name PK
        text product_category_name_english
    }
```

DDL — в [`sql/00_schema.sql`](sql/00_schema.sql), загрузка — в [`sql/01_load.sql`](sql/01_load.sql).

Особенности данных, которые учтены в запросах:

- `customer_id` уникален для **каждого заказа**, поэтому повторные покупки и когорты считаются по `customer_unique_id`;
- `review_id` в исходнике не уникален, поэтому первичный ключ отзывов составной `(review_id, order_id)`;
- не для всех категорий есть перевод — используется `LEFT JOIN` + `COALESCE`;
- данные за 2016 г. и после августа 2018 г. неполные — в помесячных метриках они отсечены.

## Как запустить

Нужны Docker и Python 3.10+ (`pandas`, `psycopg2-binary`).

```bash
# 1. Скачать CSV в data/
./scripts/download_data.sh

# 2. Поднять PostgreSQL 16 (порт 5433). При первом старте
#    скрипты из sql/ автоматически создадут схему и загрузят данные через COPY
docker compose up -d

# 3. Выполнить все запросы: результаты -> results/*.md, README.md пересобирается
pip install pandas psycopg2-binary
python scripts/run_queries.py

# Подключиться вручную
psql -h localhost -p 5433 -U analyst -d olist   # пароль: analyst

# 4. Остановить (данные пропадут вместе с контейнером: docker compose down -v)
docker compose down
```

## Структура

```
├── docker-compose.yml        # PostgreSQL 16
├── sql/
│   ├── 00_schema.sql         # таблицы, PK/FK, индексы
│   └── 01_load.sql           # COPY из CSV
├── queries/                  # 18 аналитических запросов
├── results/                  # результаты запросов (генерируются)
├── scripts/
│   ├── download_data.sh      # загрузка датасета
│   └── run_queries.py        # прогон запросов + генерация README
└── docs/README.template.md   # шаблон этого README
```

## Запросы и результаты

Каждый `.sql` файл начинается с комментариев: бизнес-вопрос, подход и вывод.
Ниже — результаты реального выполнения на PostgreSQL 16. Денежные суммы — в бразильских реалах (BRL).

### 1. Каков общий масштаб данных — сколько заказов, покупателей, продавцов, за какой период?

Файл: [`queries/01_overview.sql`](queries/01_overview.sql) · Подход: простые агрегаты COUNT / MIN / MAX по таблице заказов и скалярные подзапросы.

<details><summary>SQL</summary>

```sql
SELECT
    COUNT(*)                                        AS orders_cnt,
    COUNT(DISTINCT c.customer_unique_id)            AS unique_customers,
    (SELECT COUNT(*) FROM sellers)                  AS sellers_cnt,
    (SELECT COUNT(*) FROM products)                 AS products_cnt,
    MIN(o.order_purchase_timestamp)::date           AS first_order,
    MAX(o.order_purchase_timestamp)::date           AS last_order
FROM orders o
JOIN customers c USING (customer_id);
```

</details>

Результат (1 строк):

| orders_cnt | unique_customers | sellers_cnt | products_cnt | first_order | last_order |
|---|---|---|---|---|---|
| 99441 | 96096 | 3095 | 32951 | 2016-09-04 | 2018-10-17 |

**Вывод:** Около 99 тыс. заказов от 96 тыс. уникальных покупателей за сентябрь 2016 — октябрь 2018; ~3 тыс. продавцов и ~33 тыс. товаров.

### 2. Как распределены заказы по статусам?

Файл: [`queries/02_order_status.sql`](queries/02_order_status.sql) · Подход: GROUP BY по статусу + доля от общего числа через оконную SUM() OVER ().

<details><summary>SQL</summary>

```sql
SELECT
    order_status,
    COUNT(*)                                                   AS orders_cnt,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)         AS share_pct
FROM orders
GROUP BY order_status
ORDER BY orders_cnt DESC;
```

</details>

Результат (8 строк):

| order_status | orders_cnt | share_pct |
|---|---|---|
| delivered | 96478 | 97.02 |
| shipped | 1107 | 1.11 |
| canceled | 625 | 0.63 |
| unavailable | 609 | 0.61 |
| invoiced | 314 | 0.32 |
| processing | 301 | 0.3 |
| created | 5 | 0.01 |
| approved | 2 | 0.0 |

**Вывод:** 97% заказов доставлены; отмены и «недоступно» вместе — около 1,2%. Для выручки корректно брать delivered или исключать canceled/unavailable.

### 3. Какими способами платят покупатели, каков средний чек и число платежей в рассрочку?

Файл: [`queries/03_payment_types.sql`](queries/03_payment_types.sql) · Подход: агрегаты по таблице платежей с группировкой по типу оплаты.

<details><summary>SQL</summary>

```sql
SELECT
    payment_type,
    COUNT(*)                              AS payments_cnt,
    ROUND(SUM(payment_value), 0)          AS total_value,
    ROUND(AVG(payment_value), 2)          AS avg_value,
    ROUND(AVG(payment_installments), 2)   AS avg_installments
FROM order_payments
GROUP BY payment_type
ORDER BY total_value DESC;
```

</details>

Результат (5 строк):

| payment_type | payments_cnt | total_value | avg_value | avg_installments |
|---|---|---|---|---|
| credit_card | 76795 | 12 542 084 | 163.32 | 3.51 |
| boleto | 19784 | 2 869 361 | 145.03 | 1.0 |
| voucher | 5775 | 379 437 | 65.7 | 1.0 |
| debit_card | 1529 | 217 990 | 142.57 | 1.0 |
| not_defined | 3 | 0.0 | 0.0 | 1.0 |

**Вывод:** Кредитная карта — основной способ (~74% платежей, ~79% суммы), в среднем в 3,5 платежа. Второе место — boleto (банковский счёт).

### 4. Из каких штатов Бразилии больше всего выручки и какой средний чек?

Файл: [`queries/04_top_states.sql`](queries/04_top_states.sql) · Подход: JOIN orders -> customers -> order_items, только доставленные заказы, HAVING для отсечения малых штатов.

<details><summary>SQL</summary>

```sql
SELECT
    c.customer_state,
    COUNT(DISTINCT o.order_id)                               AS orders_cnt,
    ROUND(SUM(oi.price), 0)                                  AS revenue,
    ROUND(SUM(oi.price) / COUNT(DISTINCT o.order_id), 2)     AS avg_order_value
FROM orders o
JOIN customers   c  ON c.customer_id = o.customer_id
JOIN order_items oi ON oi.order_id   = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY c.customer_state
HAVING COUNT(DISTINCT o.order_id) >= 1000
ORDER BY revenue DESC
LIMIT 10;
```

</details>

Результат (10 строк):

| customer_state | orders_cnt | revenue | avg_order_value |
|---|---|---|---|
| SP | 40501 | 5 067 633 | 125.12 |
| RJ | 12350 | 1 759 651 | 142.48 |
| MG | 11354 | 1 552 482 | 136.73 |
| RS | 5345 | 728 897 | 136.37 |
| PR | 4923 | 666 064 | 135.3 |
| SC | 3546 | 507 012 | 142.98 |
| BA | 3256 | 493 584 | 151.59 |
| DF | 2080 | 296 498 | 142.55 |
| GO | 1957 | 282 837 | 144.53 |
| ES | 1995 | 268 643 | 134.66 |

**Вывод:** Сан-Паулу (SP) даёт более трети выручки, но средний чек там самый низкий; в отдалённых штатах (BA, GO) чек выше — вероятно, из-за реже заказываемых мелких покупок.

### 5. Какие категории товаров приносят больше всего выручки?

Файл: [`queries/05_top_categories.sql`](queries/05_top_categories.sql) · Подход: JOIN позиций с товарами и таблицей перевода (LEFT JOIN — не у всех категорий есть перевод), COALESCE для пустых категорий.

<details><summary>SQL</summary>

```sql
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
```

</details>

Результат (10 строк):

| category | items_sold | revenue | avg_price |
|---|---|---|---|
| health_beauty | 9670 | 1 258 681 | 130.16 |
| watches_gifts | 5991 | 1 205 006 | 201.14 |
| bed_bath_table | 11115 | 1 036 989 | 93.3 |
| sports_leisure | 8641 | 988 049 | 114.34 |
| computers_accessories | 7827 | 911 954 | 116.51 |
| furniture_decor | 8334 | 729 762 | 87.56 |
| cool_stuff | 3796 | 635 291 | 167.36 |
| housewares | 6964 | 632 249 | 90.79 |
| auto | 4235 | 592 720 | 139.96 |
| garden_tools | 4347 | 485 256 | 111.63 |

**Вывод:** Лидеры по выручке — health_beauty, watches_gifts и bed_bath_table. У watches_gifts высокая цена (≈200), у bed_bath_table — объём при низкой цене.

### 6. Какая доля заказов имеет чек выше среднего и сколько они дают выручки?

Файл: [`queries/06_above_avg_orders.sql`](queries/06_above_avg_orders.sql) · Подход: подзапрос в FROM считает сумму каждого заказа, скалярный подзапрос — средний чек.

<details><summary>SQL</summary>

```sql
SELECT
    CASE WHEN order_total > (SELECT AVG(s) FROM (SELECT SUM(price) s FROM order_items GROUP BY order_id) x)
         THEN 'выше среднего' ELSE 'не выше среднего' END        AS segment,
    COUNT(*)                                                   AS orders_cnt,
    ROUND(SUM(order_total), 0)                                 AS revenue,
    ROUND(100.0 * SUM(order_total) / SUM(SUM(order_total)) OVER (), 1) AS revenue_share_pct
FROM (
    SELECT order_id, SUM(price) AS order_total
    FROM order_items
    GROUP BY order_id
) t
GROUP BY 1;
```

</details>

Результат (2 строк):

| segment | orders_cnt | revenue | revenue_share_pct |
|---|---|---|---|
| не выше среднего | 69779 | 4 503 236 | 33.1 |
| выше среднего | 28887 | 9 088 408 | 66.9 |

**Вывод:** Около 29% заказов с чеком выше среднего дают ~67% выручки — распределение чеков сильно скошено вправо.

### 7. Как менялся GMV по месяцам и каков рост месяц к месяцу (MoM)?

Файл: [`queries/07_monthly_gmv_mom.sql`](queries/07_monthly_gmv_mom.sql) · Подход: CTE с помесячной агрегацией, LAG() для значения прошлого месяца. Исключаем отменённые/недоступные заказы и неполные месяцы на краях (до 2017-01 и после 2018-08).

<details><summary>SQL</summary>

```sql
WITH monthly AS (
    SELECT
        DATE_TRUNC('month', o.order_purchase_timestamp)::date AS month,
        COUNT(DISTINCT o.order_id)                            AS orders_cnt,
        SUM(oi.price + oi.freight_value)                      AS gmv
    FROM orders o
    JOIN order_items oi USING (order_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
      AND o.order_purchase_timestamp >= '2017-01-01'
      AND o.order_purchase_timestamp <  '2018-09-01'
    GROUP BY 1
)
SELECT
    month,
    orders_cnt,
    ROUND(gmv, 0)                                                       AS gmv,
    ROUND(100.0 * (gmv - LAG(gmv) OVER (ORDER BY month)) / LAG(gmv) OVER (ORDER BY month), 1) AS mom_growth_pct
FROM monthly
ORDER BY month;
```

</details>

Результат (20 строк):

| month | orders_cnt | gmv | mom_growth_pct |
|---|---|---|---|
| 2017-01-01 | 787 | 136 943 |  |
| 2017-02-01 | 1718 | 283 562 | 107.1 |
| 2017-03-01 | 2617 | 425 618 | 50.1 |
| 2017-04-01 | 2377 | 405 849 | -4.6 |
| 2017-05-01 | 3640 | 582 711 | 43.6 |
| 2017-06-01 | 3205 | 499 652 | -14.3 |
| 2017-07-01 | 3946 | 578 754 | 15.8 |
| 2017-08-01 | 4272 | 661 986 | 14.4 |
| 2017-09-01 | 4227 | 717 103 | 8.3 |
| 2017-10-01 | 4547 | 764 861 | 6.7 |
| 2017-11-01 | 7421 | 1 173 387 | 53.4 |
| 2017-12-01 | 5618 | 862 300 | -26.5 |
| 2018-01-01 | 7187 | 1 102 475 | 27.9 |
| 2018-02-01 | 6624 | 980 155 | -11.1 |
| 2018-03-01 | 7168 | 1 152 785 | 17.6 |
| 2018-04-01 | 6919 | 1 156 635 | 0.3 |
| 2018-05-01 | 6833 | 1 146 158 | -0.9 |
| 2018-06-01 | 6145 | 1 020 606 | -11.0 |
| 2018-07-01 | 6233 | 1 039 817 | 1.9 |
| 2018-08-01 | 6421 | 997 040 | -4.1 |

**Вывод:** Быстрый рост в 2017 году, пик в ноябре 2017 (Black Friday, +~50% MoM), затем выход на плато ~1 млн в месяц в 2018.

### 8. Как накапливалась выручка в 2018 году и какое скользящее среднее за 3 месяца?

Файл: [`queries/08_running_total.sql`](queries/08_running_total.sql) · Подход: оконные функции SUM() OVER (ORDER BY ...) для нарастающего итога и AVG() OVER (ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) для скользящего среднего.

<details><summary>SQL</summary>

```sql
WITH monthly AS (
    SELECT DATE_TRUNC('month', o.order_purchase_timestamp)::date AS month,
           SUM(oi.price) AS revenue
    FROM orders o
    JOIN order_items oi USING (order_id)
    WHERE o.order_status = 'delivered'
      AND o.order_purchase_timestamp >= '2018-01-01'
      AND o.order_purchase_timestamp <  '2018-09-01'
    GROUP BY 1
)
SELECT
    month,
    ROUND(revenue, 0)                                                            AS revenue,
    ROUND(SUM(revenue) OVER (ORDER BY month), 0)                                 AS running_total,
    ROUND(AVG(revenue) OVER (ORDER BY month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 0) AS moving_avg_3m
FROM monthly
ORDER BY month;
```

</details>

Результат (8 строк):

| month | revenue | running_total | moving_avg_3m |
|---|---|---|---|
| 2018-01-01 | 924 645 | 924 645 | 924 645 |
| 2018-02-01 | 826 437 | 1 751 082 | 875 541 |
| 2018-03-01 | 953 356 | 2 704 438 | 901 479 |
| 2018-04-01 | 973 534 | 3 677 972 | 917 776 |
| 2018-05-01 | 977 545 | 4 655 517 | 968 145 |
| 2018-06-01 | 856 078 | 5 511 595 | 935 719 |
| 2018-07-01 | 867 953 | 6 379 548 | 900 525 |
| 2018-08-01 | 838 577 | 7 218 125 | 854 203 |

**Вывод:** В 2018 году выручка стабильна: скользящее среднее держится в диапазоне 0,85–0,97 млн, к концу периода тренд слегка снижается.

### 9. Какой самый продаваемый товар в каждой из топ-категорий?

Файл: [`queries/09_top_product_per_category.sql`](queries/09_top_product_per_category.sql) · Подход: CTE с продажами по товару, ROW_NUMBER() OVER (PARTITION BY категория) и фильтр rn = 1.

<details><summary>SQL</summary>

```sql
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
```

</details>

Результат (10 строк):

| category | product_id | items_sold | product_revenue | share_of_category_pct |
|---|---|---|---|---|
| health_beauty | 154e7e31… | 281 | 6 325 | 0.5 |
| watches_gifts | 53b36df6… | 323 | 37 683 | 3.1 |
| bed_bath_table | 99a4788c… | 488 | 43 026 | 4.1 |
| sports_leisure | c6336fa9… | 94 | 4 111 | 0.4 |
| computers_accessories | d1c42706… | 343 | 47 215 | 5.2 |
| furniture_decor | aca2eb7d… | 527 | 37 609 | 5.2 |
| cool_stuff | c6dd917a… | 120 | 11 868 | 1.9 |
| housewares | 42a2c92a… | 183 | 10 870 | 1.7 |
| auto | 4fcb3d9a… | 89 | 12 819 | 2.2 |
| garden_tools | 422879e1… | 484 | 26 577 | 5.5 |

**Вывод:** Внутри категорий нет явного товара-лидера: топ-товар даёт обычно 0,5–5% выручки категории — ассортимент «длинный хвост».

### 10. Как часто заказы доставляются позже обещанной даты и в каких штатах хуже всего?

Файл: [`queries/10_delivery_delay.sql`](queries/10_delivery_delay.sql) · Подход: разница между фактической и ожидаемой датой доставки, доля опозданий по штатам.

<details><summary>SQL</summary>

```sql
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
```

</details>

Результат (10 строк):

| customer_state | delivered_orders | avg_delivery_days | late_pct | avg_days_late_when_late |
|---|---|---|---|---|
| MA | 717 | 21.6 | 19.7 | 9.3 |
| CE | 1279 | 21.3 | 15.3 | 13.6 |
| BA | 3256 | 19.3 | 14.0 | 10.4 |
| RJ | 12350 | 15.3 | 13.5 | 12.1 |
| PA | 946 | 23.8 | 12.4 | 11.6 |
| ES | 1995 | 15.8 | 12.2 | 9.9 |
| MS | 701 | 15.6 | 11.6 | 7.0 |
| PB | 517 | 20.4 | 11.0 | 9.8 |
| PE | 1593 | 18.4 | 10.8 | 10.6 |
| SC | 3546 | 15.0 | 9.8 | 7.0 |

**Вывод:** Хуже всего с доставкой на северо-востоке (MA, CE, BA): до 20% опозданий и 20+ дней доставки. Из крупных штатов выделяется RJ — 13,5% опозданий.

### 11. Как опоздание доставки влияет на оценку в отзыве?

Файл: [`queries/11_review_vs_delay.sql`](queries/11_review_vs_delay.sql) · Подход: бакеты по числу дней относительно обещанной даты (CASE), средняя оценка и доля плохих (1–2) отзывов.

<details><summary>SQL</summary>

```sql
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
```

</details>

Результат (5 строк):

| delay_bucket | reviews_cnt | avg_score | bad_reviews_pct |
|---|---|---|---|
| 1. раньше на 7+ дней | 76175 | 4.31 | 9.0 |
| 2. вовремя (0–6 дней раньше) | 13769 | 4.16 | 10.8 |
| 3. опоздание 1–3 дня | 1856 | 3.29 | 32.2 |
| 4. опоздание 4–7 дней | 1756 | 2.1 | 67.7 |
| 5. опоздание 8+ дней | 2797 | 1.7 | 79.2 |

**Вывод:** Ключевой вывод: при опоздании оценка резко падает — с 4,3 до 1,7, доля плохих отзывов растёт с 9% до 79%. Своевременность доставки — главный драйвер удовлетворённости.

### 12. Сколько заказов проходят каждый этап воронки created → approved → shipped → delivered?

Файл: [`queries/12_order_funnel.sql`](queries/12_order_funnel.sql) · Подход: этап считаем по заполненности временных меток; конверсия от предыдущего шага через LAG().

<details><summary>SQL</summary>

```sql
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
```

</details>

Результат (4 строк):

| step | stage | orders_cnt | from_start_pct | from_prev_step_pct |
|---|---|---|---|---|
| 1 | created | 99441 | 100.0 |  |
| 2 | approved | 99281 | 99.84 | 99.84 |
| 3 | shipped | 97658 | 98.21 | 98.37 |
| 4 | delivered | 96476 | 97.02 | 98.79 |

**Вывод:** Воронка почти без потерь: 97% заказов доходят до доставки. Самый большой отвал — между подтверждением и передачей в доставку (~1,6%).

### 13. Какая доля покупателей возвращается за повторной покупкой?

Файл: [`queries/13_repeat_purchase_rate.sql`](queries/13_repeat_purchase_rate.sql) · Подход: считаем заказы на customer_unique_id (customer_id уникален для каждого заказа!), затем распределение по числу заказов.

<details><summary>SQL</summary>

```sql
WITH per_customer AS (
    SELECT c.customer_unique_id, COUNT(*) AS orders_cnt
    FROM orders o
    JOIN customers c USING (customer_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY c.customer_unique_id
)
SELECT
    CASE WHEN orders_cnt >= 4 THEN '4+' ELSE orders_cnt::text END   AS orders_per_customer,
    COUNT(*)                                                       AS customers_cnt,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)             AS customers_pct
FROM per_customer
GROUP BY 1
ORDER BY 1;
```

</details>

Результат (4 строк):

| orders_per_customer | customers_cnt | customers_pct |
|---|---|---|
| 1 | 92102 | 96.96 |
| 2 | 2652 | 2.79 |
| 3 | 188 | 0.2 |
| 4+ | 48 | 0.05 |

**Вывод:** Только ~3% покупателей совершили больше одного заказа — у маркетплейса очень низкое удержание.

### 14. Кто лучшие продавцы по выручке, и в какой квартиль (NTILE) они попадают?

Файл: [`queries/14_seller_ranking.sql`](queries/14_seller_ranking.sql) · Подход: агрегаты по продавцам, RANK() по выручке, NTILE(4) для квартилей, плюс средняя оценка отзывов и доля выручки топ-продавца от всего рынка.

<details><summary>SQL</summary>

```sql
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
```

</details>

Результат (10 строк):

| revenue_rank | seller_id | seller_state | orders_cnt | revenue | market_share_pct | avg_review | revenue_quartile |
|---|---|---|---|---|---|---|---|
| 1 | 4869f7a5… | SP | 1124 | 226 988 | 1.72 | 4.13 | 1 |
| 2 | 53243585… | BA | 348 | 217 940 | 1.65 | 4.13 | 1 |
| 3 | 4a3ca931… | SP | 1772 | 196 882 | 1.49 | 3.83 | 1 |
| 4 | fa1c13f2… | SP | 578 | 190 917 | 1.44 | 4.34 | 1 |
| 5 | 7c67e144… | SP | 973 | 186 570 | 1.41 | 3.49 | 1 |
| 6 | 7e93a43e… | SP | 319 | 165 981 | 1.26 | 4.21 | 1 |
| 7 | da8622b1… | SP | 1311 | 159 817 | 1.21 | 4.18 | 1 |
| 8 | 7a67c85e… | SP | 1145 | 139 659 | 1.06 | 4.24 | 1 |
| 9 | 1025f0e2… | SP | 910 | 138 209 | 1.05 | 3.99 | 1 |
| 10 | 955fee92… | SP | 1261 | 131 837 | 1.0 | 4.16 | 1 |

**Вывод:** Топ-10 продавцов — в основном из SP, каждый даёт лишь 1–1,7% выручки: рынок не монополизирован. У части лидеров рейтинг ниже 4.

### 15. Насколько выручка сконцентрирована у крупных продавцов (принцип Парето)?

Файл: [`queries/15_seller_quartiles.sql`](queries/15_seller_quartiles.sql) · Подход: NTILE(4) делит продавцов на квартили по выручке, затем агрегируем по квартилям.

<details><summary>SQL</summary>

```sql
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
```

</details>

Результат (4 строк):

| quartile | sellers_cnt | min_revenue | max_revenue | revenue_share_pct |
|---|---|---|---|---|
| 1 | 774 | 3 282 | 229 473 | 87.1 |
| 2 | 774 | 821.0 | 3 280 | 9.7 |
| 3 | 774 | 209.0 | 820.0 | 2.6 |
| 4 | 773 | 4.0 | 208.0 | 0.6 |

**Вывод:** Ярко выраженный Парето: верхние 25% продавцов дают 87% выручки, нижние 25% — менее 1%.

### 16. Через сколько дней покупатели делают повторный заказ?

Файл: [`queries/16_time_between_orders.sql`](queries/16_time_between_orders.sql) · Подход: LAG() по истории заказов каждого покупателя даёт дату предыдущего заказа, затем перцентили интервала через PERCENTILE_CONT.

<details><summary>SQL</summary>

```sql
WITH ordered AS (
    SELECT
        c.customer_unique_id,
        o.order_purchase_timestamp,
        LAG(o.order_purchase_timestamp) OVER (
            PARTITION BY c.customer_unique_id ORDER BY o.order_purchase_timestamp
        ) AS prev_ts
    FROM orders o
    JOIN customers c USING (customer_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
),
gaps AS (
    SELECT EXTRACT(EPOCH FROM (order_purchase_timestamp - prev_ts)) / 86400 AS gap_days
    FROM ordered
    WHERE prev_ts IS NOT NULL
      AND order_purchase_timestamp - prev_ts > INTERVAL '1 hour'  -- отсекаем дубли/разбитые заказы
)
SELECT
    COUNT(*)                                                               AS repeat_orders,
    ROUND(AVG(gap_days)::numeric, 1)                                       AS avg_gap_days,
    ROUND(PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY gap_days)::numeric, 1) AS p25_days,
    ROUND(PERCENTILE_CONT(0.5)  WITHIN GROUP (ORDER BY gap_days)::numeric, 1) AS median_days,
    ROUND(PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY gap_days)::numeric, 1) AS p75_days
FROM gaps;
```

</details>

Результат (1 строк):

| repeat_orders | avg_gap_days | p25_days | median_days | p75_days |
|---|---|---|---|---|
| 2327 | 109.1 | 20.9 | 67.6 | 167.1 |

**Вывод:** Среди повторных покупок медианный интервал — около 68 дней, четверть возвращается в течение 3 недель.

### 17. Как разделить покупателей на сегменты по RFM (Recency, Frequency, Monetary)?

Файл: [`queries/17_rfm_segmentation.sql`](queries/17_rfm_segmentation.sql) · Подход: 1) считаем R/F/M на customer_unique_id; дата отсчёта — день после последнего заказа в данных; 2) R и M — квинтили через NTILE(5); F — по порогам (почти все клиенты купили один раз, поэтому NTILE по частоте был бы бессмысленным); 3) сегменты по правилам CASE.

<details><summary>SQL</summary>

```sql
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
```

</details>

Результат (7 строк):

| segment | customers_cnt | customers_pct | avg_recency_days | avg_frequency | avg_monetary | revenue_share_pct |
|---|---|---|---|---|---|---|
| Перспективные новички | 14404 | 15.4 | 141.0 | 1.0 | 302.0 | 28.2 |
| Ценные, но уходят | 13784 | 14.8 | 443.0 | 1.0 | 308.0 | 27.5 |
| Нуждаются во внимании | 18069 | 19.4 | 269.0 | 1.0 | 151.0 | 17.7 |
| Потерянные | 22564 | 24.2 | 445.0 | 1.0 | 73.0 | 10.6 |
| Новички | 21735 | 23.3 | 139.0 | 1.0 | 73.0 | 10.3 |
| Лояльные | 1598 | 1.7 | 369.0 | 2.08 | 298.0 | 3.1 |
| Чемпионы | 1203 | 1.3 | 138.0 | 2.15 | 323.0 | 2.5 |

**Вывод:** Сегменты «Перспективные новички» и «Ценные, но уходят» дают >55% выручки — их стоит удерживать реактивационными кампаниями. Чемпионов и лояльных менее 3%.

### 18. Какая доля покупателей из каждой месячной когорты возвращается в последующие месяцы?

Файл: [`queries/18_cohort_retention.sql`](queries/18_cohort_retention.sql) · Подход: когорта = месяц первой покупки (MIN() OVER по покупателю), номер месяца жизни через AGE(), затем доля активных от размера когорты в формате "широкой" таблицы (FILTER).

<details><summary>SQL</summary>

```sql
WITH orders_u AS (
    SELECT
        c.customer_unique_id,
        DATE_TRUNC('month', o.order_purchase_timestamp)::date AS order_month
    FROM orders o
    JOIN customers c USING (customer_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
),
with_cohort AS (
    SELECT DISTINCT
        customer_unique_id,
        order_month,
        MIN(order_month) OVER (PARTITION BY customer_unique_id) AS cohort_month
    FROM orders_u
),
indexed AS (
    SELECT *,
        (EXTRACT(YEAR FROM AGE(order_month, cohort_month)) * 12
         + EXTRACT(MONTH FROM AGE(order_month, cohort_month)))::int AS month_n
    FROM with_cohort
),
cohort_size AS (
    SELECT cohort_month, COUNT(DISTINCT customer_unique_id) AS size
    FROM indexed WHERE month_n = 0 GROUP BY cohort_month
)
SELECT
    i.cohort_month,
    cs.size                                                                                      AS cohort_size,
    ROUND(100.0 * COUNT(DISTINCT i.customer_unique_id) FILTER (WHERE month_n = 1) / cs.size, 2)  AS m1_pct,
    ROUND(100.0 * COUNT(DISTINCT i.customer_unique_id) FILTER (WHERE month_n = 2) / cs.size, 2)  AS m2_pct,
    ROUND(100.0 * COUNT(DISTINCT i.customer_unique_id) FILTER (WHERE month_n = 3) / cs.size, 2)  AS m3_pct,
    ROUND(100.0 * COUNT(DISTINCT i.customer_unique_id) FILTER (WHERE month_n = 6) / cs.size, 2)  AS m6_pct,
    ROUND(100.0 * COUNT(DISTINCT i.customer_unique_id) FILTER (WHERE month_n BETWEEN 1 AND 12) / cs.size, 2) AS any_within_12m_pct
FROM indexed i
JOIN cohort_size cs USING (cohort_month)
WHERE i.cohort_month BETWEEN '2017-01-01' AND '2017-12-01'
GROUP BY i.cohort_month, cs.size
ORDER BY i.cohort_month;
```

</details>

Результат (12 строк):

| cohort_month | cohort_size | m1_pct | m2_pct | m3_pct | m6_pct | any_within_12m_pct |
|---|---|---|---|---|---|---|
| 2017-01-01 | 752 | 0.4 | 0.27 | 0.13 | 0.4 | 2.79 |
| 2017-02-01 | 1690 | 0.24 | 0.3 | 0.12 | 0.24 | 2.31 |
| 2017-03-01 | 2571 | 0.51 | 0.35 | 0.39 | 0.16 | 2.99 |
| 2017-04-01 | 2325 | 0.6 | 0.22 | 0.17 | 0.34 | 3.05 |
| 2017-05-01 | 3541 | 0.48 | 0.48 | 0.4 | 0.42 | 3.25 |
| 2017-06-01 | 3102 | 0.45 | 0.35 | 0.39 | 0.35 | 3.32 |
| 2017-07-01 | 3822 | 0.52 | 0.34 | 0.24 | 0.31 | 2.85 |
| 2017-08-01 | 4130 | 0.68 | 0.34 | 0.27 | 0.29 | 3.15 |
| 2017-09-01 | 4075 | 0.69 | 0.54 | 0.29 | 0.22 | 3.02 |
| 2017-10-01 | 4392 | 0.71 | 0.25 | 0.09 | 0.2 | 2.48 |
| 2017-11-01 | 7190 | 0.56 | 0.39 | 0.17 | 0.11 | 1.89 |
| 2017-12-01 | 5439 | 0.22 | 0.28 | 0.35 | 0.17 | 1.69 |

**Вывод:** Удержание когорт крайне низкое: в следующем месяце возвращается <1%, за год — около 3%. Подтверждает вывод запроса 13.


## Ключевые выводы

1. **Доставка — главный драйвер оценок.** При опоздании на 8+ дней средняя оценка падает с 4,3 до 1,7.
2. **Удержание очень низкое.** Лишь ~3% покупателей делают повторный заказ; вернуть клиента — главная точка роста.
3. **Концентрация продавцов.** 25% продавцов дают ~87% выручки.
4. **Рост с выходом на плато.** GMV быстро рос в 2017 году (пик — Black Friday в ноябре), в 2018 году стабилизировался.

## Стек

PostgreSQL 16 · Docker Compose · SQL (CTE, оконные функции, `FILTER`, `PERCENTILE_CONT`) · Python (pandas, psycopg2) · Mermaid
