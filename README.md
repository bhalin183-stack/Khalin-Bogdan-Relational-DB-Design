## 1. ER-диаграмма и описание сущностей

Для предметной области «Онлайн-магазин электроники» спроектирована модель из **7 сущностей**:

1. **`customers`** (Покупатели) — хранит учётные данные клиентов (`customer_id`, `full_name`, `email`, `phone`, `created_at`).
2. **`categories`** (Категории товаров) — справочник товарных категорий (`category_id`, `category_name`).
3. **`brands`** (Бренды/производители) — справочник производителей и стран происхождения (`brand_id`, `brand_name`, `country`).
4. **`products`** (Товары) — каталог товаров с ценой, остатком на складе и связями с категорией и брендом (`product_id`, `category_id`, `brand_id`, `product_name`, `price`, `stock_qty`).
5. **`orders`** (Заказы) — информация о заказах покупателей (`order_id`, `customer_id`, `order_date`, `status`, `delivery_address`).
6. **`order_items`** (Позиции заказа) — таблица-связка «многие-ко-многим» между заказами и товарами, фиксирующая количество и цену на момент покупки (`order_item_id`, `order_id`, `product_id`, `quantity`, `unit_price`).
7. **`payments`** (Платежи) — информация об оплате каждого заказа, связь 1:1 с таблицей заказов (`payment_id`, `order_id`, `payment_method`, `amount`, `paid_at`, `payment_status`).

![ER-диаграмма](er_diagram.png)

---

## 2. Нормализация базы данных (1НФ -> 2НФ -> 3НФ)

**Исходная ненормализованная структура (`Raw_Orders`):**  
`order_id, order_date, customer_name, customer_email, products_list ("Ноутбук Asus - 1 шт - 80000; Мышь Logitech - 2 шт - 2000"), brand_country, payment_status`

### Шаг 1. Приведение к первой нормальной форме (1НФ)
* **Проблема:** Поле `products_list` содержит составной список товаров, их количество и стоимость в одной ячейке (нарушение атомарности атрибутов).
* **Решение:** Разбиваем список товаров на отдельные строки и выносим позиции заказа в отдельную сущность `order_items`. Теперь каждый столбец хранит только одно неделимое значение, а дублирующиеся группы устранены.

### Шаг 2. Приведение ко второй нормальной форме (2НФ)
* **Проблема:** В таблице позиций заказа с составным первичным ключом `(order_id, product_id)` атрибуты товара (`product_name`) зависят только от `product_id`, а дата заказа и данные покупателя — только от `order_id` (частичная функциональная зависимость от составного ключа).
* **Решение:** Выносим атрибуты товара в таблицу `products`, а общие данные заказа — в `orders`. В таблице `order_items` оставляем только атрибуты конкретной позиции (`quantity`, `unit_price`), полностью зависящие от обоих ключей.

### Шаг 3. Приведение к третьей нормальной форме (3НФ)
* **Проблема:** В таблице товаров атрибут `brand_country` зависит от названия бренда, а не напрямую от первичного ключа `product_id` (транзитивная зависимость: `product_id -> brand_id -> country`). Аналогично контактные данные клиента (`email`, `phone`) зависят от `customer_id`, а не от `order_id`.
* **Решение:** Выносим производителей в справочник `brands`, категории — в `categories`, клиентов — в `customers`, а данные об оплате — в `payments`. Все неключевые атрибуты в каждой таблице теперь зависят исключительно от своего первичного ключа.

---

## 3. Реализация DDL-скрипта для PostgreSQL

Полный код создания таблиц с первичными/внешними ключами и ограничениями (`CHECK`, `UNIQUE`, `NOT NULL`) находится в файле [`schema.sql`](schema.sql).

Ключевые ограничения целостности:
* `CHECK (price > 0)` и `CHECK (stock_qty >= 0)` в таблице `products` исключают отрицательные цены и остатки;
* `CHECK (status IN (...))` в таблицах `orders` и `payments` ограничивает допустимые статусы;
* `UNIQUE (order_id, product_id)` в `order_items` предотвращает дублирование одного товара в рамках одного заказа;
* `ON DELETE CASCADE` обеспечивает каскадное удаление позиций и платежей при удалении заказа.

---

## 4. Аналитические и бизнес-запросы

Все SQL-запросы собраны в файле [`queries.sql`](queries.sql).

### 4.1. Запрос с CTE (`WITH`) — Топ-5 товаров по выручке
```sql
WITH product_sales AS (
    SELECT 
        product_id,
        SUM(quantity) AS total_sold,
        SUM(quantity * unit_price) AS total_revenue
    FROM order_items
    GROUP BY product_id
)
SELECT 
    p.product_name,
    ps.total_sold,
    ps.total_revenue
FROM product_sales ps
JOIN products p ON p.product_id = ps.product_id
ORDER BY ps.total_revenue DESC
LIMIT 5;
```

### 4.2. Запрос с `INNER JOIN` и `LEFT JOIN` (4 таблицы) — Сводка по заказам и оплатам
```sql
SELECT 
    c.full_name,
    o.order_id,
    o.order_date,
    o.status AS order_status,
    COALESCE(p.payment_status, 'not_created') AS payment_status,
    p.amount
FROM customers c
INNER JOIN orders o ON c.customer_id = o.customer_id
LEFT JOIN payments p ON o.order_id = p.order_id
LEFT JOIN order_items oi ON o.order_id = oi.order_id
GROUP BY c.full_name, o.order_id, o.order_date, o.status, p.payment_status, p.amount
ORDER BY o.order_date DESC;
```

### 4.3. Запрос с оконными функциями (`ROW_NUMBER` и `SUM() OVER`)
```sql
SELECT 
    c.category_name,
    p.product_name,
    p.price,
    ROW_NUMBER() OVER (PARTITION BY c.category_name ORDER BY p.price DESC) AS price_rank_in_category,
    SUM(p.price) OVER (PARTITION BY c.category_name) AS category_total_catalog_value
FROM products p
JOIN categories c ON p.category_id = c.category_id;
```

---

## 5. Анализ производительности (`EXPLAIN ANALYZE`) и оптимизация

Для анализа выбран запрос фильтрации доставленных заказов с объединением таблиц покупателей и платежей:

```sql
EXPLAIN ANALYZE
SELECT c.full_name, o.order_id, p.payment_status
FROM customers c
INNER JOIN orders o ON c.customer_id = o.customer_id
LEFT JOIN payments p ON o.order_id = p.order_id
WHERE o.status = 'delivered';
```

### Анализ плана выполнения
1. **`Seq Scan on orders` (Filter: `status = 'delivered'`)** — при отсутствии индекса PostgreSQL вынужден последовательно читать всю таблицу `orders` с диска, отбрасывая неподходящие строки.
2. **`Hash Join` / `Hash Left Join`** — для соединения таблиц `orders`, `customers` и `payments` планировщик строит хэш-таблицы в оперативной памяти. При росте объёма данных это увеличивает нагрузку на `work_mem` и замедляет выполнение.

### Предложенные меры оптимизации
1. **Составной индекс по статусу и внешнему ключу заказа:**
   ```sql
   CREATE INDEX idx_orders_status_customer ON orders(status, customer_id);
   ```
   Позволяет заменить дорогостоящее последовательное сканирование (`Seq Scan`) на быстрый поиск по индексу (`Index Scan`).
2. **Индекс по внешнему ключу в таблице позиций заказа:**
   ```sql
   CREATE INDEX idx_order_items_product_id ON order_items(product_id);
   ```
   Ускоряет группировку и подсчёт выручки по товарам в аналитическом CTE-запросе.

---

## 6. Аналитическое моделирование: Схема «Звезда» (Star Schema)

Для построения аналитической отчётности OLTP-модель переведена в OLAP-схему «Звезда»:

* **Таблица фактов — `fact_sales` (Факты продаж):**
  * `sale_id` (PK)
  * `customer_key` (FK -> `dim_customers`)
  * `product_key` (FK -> `dim_products`)
  * `date_key` (FK -> `dim_date`)
  * `quantity` (количество проданных единиц)
  * `total_amount` (сумма продажи)

* **Таблицы измерений (Dimensions):**
  1. **`dim_customers`** — измерение покупателей (`customer_key`, `customer_id`, `full_name`, `email`, `registration_year`).
  2. **`dim_products`** — денормализованное измерение товаров, объединяющее атрибуты товара, категории и бренда (`product_key`, `product_id`, `product_name`, `category_name`, `brand_name`, `brand_country`).
  3. **`dim_date`** — измерение времени (`date_key`, `full_date`, `day_of_week`, `month`, `quarter`, `year`).

![Схема Звезда](star_schema.png)
