-- 1. Запрос с использованием CTE (WITH): Топ-5 самых продаваемых товаров по выручке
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

-- 2. Запрос с JOIN (INNER JOIN + LEFT JOIN, 4 таблицы): Заказы клиентов и статус оплаты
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

-- 3. Запрос с оконными функциями (ROW_NUMBER и SUM OVER): Рейтинг цен внутри категорий
SELECT 
    c.category_name,
    p.product_name,
    p.price,
    ROW_NUMBER() OVER (PARTITION BY c.category_name ORDER BY p.price DESC) AS price_rank_in_category,
    SUM(p.price) OVER (PARTITION BY c.category_name) AS category_total_catalog_value
FROM products p
JOIN categories c ON p.category_id = c.category_id;

-- 4. Анализ производительности (EXPLAIN ANALYZE)
EXPLAIN ANALYZE
SELECT c.full_name, o.order_id, p.payment_status
FROM customers c
INNER JOIN orders o ON c.customer_id = o.customer_id
LEFT JOIN payments p ON o.order_id = p.order_id
WHERE o.status = 'delivered';
