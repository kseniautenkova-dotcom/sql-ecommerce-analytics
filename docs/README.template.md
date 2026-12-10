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

{{QUERIES}}

## Ключевые выводы

1. **Доставка — главный драйвер оценок.** При опоздании на 8+ дней средняя оценка падает с 4,3 до 1,7.
2. **Удержание очень низкое.** Лишь ~3% покупателей делают повторный заказ; вернуть клиента — главная точка роста.
3. **Концентрация продавцов.** 25% продавцов дают ~87% выручки.
4. **Рост с выходом на плато.** GMV быстро рос в 2017 году (пик — Black Friday в ноябре), в 2018 году стабилизировался.

## Стек

PostgreSQL 16 · Docker Compose · SQL (CTE, оконные функции, `FILTER`, `PERCENTILE_CONT`) · Python (pandas, psycopg2) · Mermaid
