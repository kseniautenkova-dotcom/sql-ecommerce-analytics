#!/usr/bin/env bash
# Скачивает датасет Olist (Brazilian E-commerce) из открытого зеркала на GitHub в data/
set -euo pipefail
BASE="https://raw.githubusercontent.com/olist/work-at-olist-data/master/datasets"
DIR="$(cd "$(dirname "$0")/.." && pwd)/data"
mkdir -p "$DIR"
for f in olist_customers_dataset olist_sellers_dataset olist_products_dataset \
         product_category_name_translation olist_orders_dataset olist_order_items_dataset \
         olist_order_payments_dataset olist_order_reviews_dataset; do
  if [ ! -s "$DIR/$f.csv" ]; then
    echo "Скачиваю $f.csv ..."
    curl -fsSL "$BASE/$f.csv" -o "$DIR/$f.csv"
  fi
done
echo "Готово:"; du -ch "$DIR"/*.csv | tail -1
