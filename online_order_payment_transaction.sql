CREATE DATABASE online_payment_db;

\c online_payment_db;

CREATE SCHEMA ecommerce;

SET search_path TO ecommerce;

DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS products;
DROP TABLE IF EXISTS customers;

-- 1. TẠO BẢNG

CREATE TABLE customers (
                           customer_id SERIAL PRIMARY KEY,
                           name VARCHAR(100) NOT NULL,
                           balance NUMERIC(12,2) NOT NULL CHECK (balance >= 0)
);

CREATE TABLE products (
                          product_id SERIAL PRIMARY KEY,
                          name VARCHAR(100) NOT NULL,
                          stock INT NOT NULL CHECK (stock >= 0),
                          price NUMERIC(10,2) NOT NULL CHECK (price >= 0)
);

CREATE TABLE orders (
                        order_id SERIAL PRIMARY KEY,
                        customer_id INT NOT NULL REFERENCES customers(customer_id),
                        total_amount NUMERIC(12,2) DEFAULT 0 CHECK (total_amount >= 0),
                        created_at TIMESTAMP DEFAULT NOW(),
                        status VARCHAR(20) DEFAULT 'PENDING'
                            CHECK (status IN ('PENDING', 'COMPLETED', 'FAILED'))
);

CREATE TABLE order_items (
                             item_id SERIAL PRIMARY KEY,
                             order_id INT NOT NULL REFERENCES orders(order_id),
                             product_id INT NOT NULL REFERENCES products(product_id),
                             quantity INT NOT NULL CHECK (quantity > 0),
                             subtotal NUMERIC(10,2) NOT NULL CHECK (subtotal >= 0)
);

-- 2. THÊM DỮ LIỆU MẪU

INSERT INTO customers(name, balance)
VALUES
    ('Nguyen Van A', 50000000.00),
    ('Tran Thi B', 40000000.00);

INSERT INTO products(name, stock, price)
VALUES
    ('Laptop', 5, 15000000.00),
    ('Mouse', 20, 150000.00),
    ('Keyboard', 10, 500000.00);

SELECT customer_id, name, balance
FROM customers
ORDER BY customer_id;

SELECT product_id, name, stock, price
FROM products
ORDER BY product_id;

-- 3. TRANSACTION THANH TOÁN THÀNH CÔNG
-- Tran Thi B mua:
-- product_id = 1, quantity = 1
-- product_id = 3, quantity = 2

BEGIN;

-- Chống dirty read và hạn chế lỗi overselling
SET TRANSACTION ISOLATION LEVEL REPEATABLE READ;

-- Khóa khách hàng cần thanh toán
SELECT customer_id, name, balance
FROM customers
WHERE customer_id = 2
    FOR UPDATE;

-- Khóa các sản phẩm cần mua
SELECT product_id, name, stock, price
FROM products
WHERE product_id IN (1, 3)
    FOR UPDATE;

-- Tạo đơn hàng trạng thái PENDING
INSERT INTO orders(customer_id, total_amount, status)
VALUES (2, 0, 'PENDING');

-- Thêm sản phẩm 1
INSERT INTO order_items(order_id, product_id, quantity, subtotal)
SELECT currval('orders_order_id_seq'),
       product_id,
       1,
       price * 1
FROM products
WHERE product_id = 1
  AND stock >= 1;

-- Giảm tồn kho sản phẩm 1
UPDATE products
SET stock = stock - 1
WHERE product_id = 1
  AND stock >= 1;

-- Thêm sản phẩm 3
INSERT INTO order_items(order_id, product_id, quantity, subtotal)
SELECT currval('orders_order_id_seq'),
       product_id,
       2,
       price * 2
FROM products
WHERE product_id = 3
  AND stock >= 2;

-- Giảm tồn kho sản phẩm 3
UPDATE products
SET stock = stock - 2
WHERE product_id = 3
  AND stock >= 2;

-- Tính tổng tiền đơn hàng
UPDATE orders
SET total_amount = (
    SELECT SUM(subtotal)
    FROM order_items
    WHERE order_id = currval('orders_order_id_seq')
)
WHERE order_id = currval('orders_order_id_seq');

-- Trừ tiền khách hàng nếu đủ số dư
UPDATE customers
SET balance = balance - (
    SELECT total_amount
    FROM orders
    WHERE order_id = currval('orders_order_id_seq')
)
WHERE customer_id = 2
  AND balance >= (
    SELECT total_amount
    FROM orders
    WHERE order_id = currval('orders_order_id_seq')
);

-- Hoàn tất đơn hàng
UPDATE orders
SET status = 'COMPLETED'
WHERE order_id = currval('orders_order_id_seq');

COMMIT;

-- Kiểm tra sau khi thanh toán thành công
SELECT customer_id, name, balance
FROM customers
ORDER BY customer_id;

SELECT product_id, name, stock, price
FROM products
ORDER BY product_id;

SELECT order_id, customer_id, total_amount, status, created_at
FROM orders
ORDER BY order_id;

SELECT item_id, order_id, product_id, quantity, subtotal
FROM order_items
ORDER BY item_id;


-- 4 LÀM CẠN TỒN KHO PRODUCT_ID = 3


UPDATE products
SET stock = 0
WHERE product_id = 3;

SELECT product_id, name, stock, price
FROM products
ORDER BY product_id;

-- 5. TRANSACTION LỖI VÀ ROLLBACK
-- Do product_id = 3 không đủ hàng
-- Toàn bộ giao dịch bị hủy
-- Không tạo thêm order mới
-- Không trừ tiền khách hàng
-- Không trừ tồn kho sản phẩm 1
BEGIN;

SET TRANSACTION ISOLATION LEVEL REPEATABLE READ;

SELECT customer_id, name, balance
FROM customers
WHERE customer_id = 2
    FOR UPDATE;

SELECT product_id, name, stock, price
FROM products
WHERE product_id IN (1, 3)
    FOR UPDATE;

INSERT INTO orders(customer_id, total_amount, status)
VALUES (2, 0, 'PENDING');

INSERT INTO order_items(order_id, product_id, quantity, subtotal)
SELECT currval('orders_order_id_seq'),
       product_id,
       1,
       price * 1
FROM products
WHERE product_id = 1
  AND stock >= 1;

UPDATE products
SET stock = stock - 1
WHERE product_id = 1
  AND stock >= 1;

-- Sản phẩm 3 đã hết hàng nên không thêm được item
INSERT INTO order_items(order_id, product_id, quantity, subtotal)
SELECT currval('orders_order_id_seq'),
       product_id,
       2,
       price * 2
FROM products
WHERE product_id = 3
  AND stock >= 2;

UPDATE products
SET stock = stock - 2
WHERE product_id = 3
  AND stock >= 2;

-- Vì có lỗi thiếu hàng nên rollback toàn bộ
ROLLBACK;

-- Kiểm tra sau ROLLBACK
SELECT customer_id, name, balance
FROM customers
ORDER BY customer_id;

SELECT product_id, name, stock, price
FROM products
ORDER BY product_id;

SELECT order_id, customer_id, total_amount, status, created_at
FROM orders
ORDER BY order_id;

SELECT item_id, order_id, product_id, quantity, subtotal
FROM order_items
ORDER BY item_id;