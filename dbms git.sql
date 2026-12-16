/*
ONLINE FURNITURE SALES MANAGEMENT SYSTEM
COMPLETE MYSQL WORKBENCH SCRIPT — PHASES 1, 2, 3 AND 4

Based on the uploaded merged project report.
Phase 1: project scope/entities/business rules (documented below; no SQL is required for a case-study phase).
Phase 2: relational schema, relationships, keys and constraints.
Phase 3: normalized structure (3NF/BCNF core tables), plus address decomposition.
Phase 4: cursors, functions, triggers and stored procedures.

IMPORTANT:
1. Run this in a NEW/EMPTY schema in MySQL Workbench.
2. This script creates the schema and tables from scratch.
3. MySQL syntax is used throughout. The original Phase 4 report uses PostgreSQL/PLpgSQL;
   this is its MySQL-compatible adaptation.
4. Every order has one customer and one store. SQL foreign keys cannot by themselves
   guarantee that an order always has at least one order_item; enforce that at checkout/application level.
*/

-- =========================================================
-- PHASE 1 — PROJECT OVERVIEW (DOCUMENTATION)
-- =========================================================
-- System: Online Furniture Sales Management System
-- Scope: furniture browsing, categories, customer orders, payments,
--        suppliers, stores and customization requests.
-- Users: customers and store staff.
-- Excluded: furniture manufacturing and home installation.
-- Main entities: Customer, Furniture, Category, Supplier, Orders,
--                Order_Item, Customization_Request, Payment, Store.
-- Main relationships:
-- Customer 1:M Orders
-- Orders 1:M Order_Item
-- Furniture 1:M Order_Item
-- Category 1:M Furniture
-- Supplier M:N Furniture (Supplier_Furniture bridge)
-- Customer 1:M Customization_Request
-- Orders 1:M Payment
-- Store 1:M Orders

-- =========================================================
-- DATABASE
-- =========================================================
CREATE DATABASE IF NOT EXISTS online_furniture_sales;
USE online_furniture_sales;

SET FOREIGN_KEY_CHECKS = 0;

DROP PROCEDURE IF EXISTS sp_pending_order_report;
DROP PROCEDURE IF EXISTS sp_customer_order_report;
DROP PROCEDURE IF EXISTS sp_add_order_item;
DROP PROCEDURE IF EXISTS sp_update_order_status;
DROP FUNCTION IF EXISTS fn_calculate_order_total;
DROP FUNCTION IF EXISTS fn_customer_order_count;

DROP TABLE IF EXISTS furniture_review;
DROP TABLE IF EXISTS order_status_history;
DROP TABLE IF EXISTS payment;
DROP TABLE IF EXISTS customization_request;
DROP TABLE IF EXISTS order_item;
DROP TABLE IF EXISTS supplier_furniture;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS furniture;
DROP TABLE IF EXISTS supplier;
DROP TABLE IF EXISTS category;
DROP TABLE IF EXISTS customer;
DROP TABLE IF EXISTS store;
DROP TABLE IF EXISTS pincode;

SET FOREIGN_KEY_CHECKS = 1;

-- =========================================================
-- PHASE 2 — RELATIONAL TABLES / ER-TO-RELATIONAL MAPPING
-- =========================================================

-- Address normalization support:
-- Combined address fields are decomposed into Address_Line + Pincode_ID.
CREATE TABLE pincode (
    pincode_id INT AUTO_INCREMENT PRIMARY KEY,
    pincode VARCHAR(10) NOT NULL UNIQUE,
    city VARCHAR(100) NOT NULL,
    state VARCHAR(100) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE customer (
    customer_id INT AUTO_INCREMENT PRIMARY KEY,
    customer_name VARCHAR(120) NOT NULL,
    email VARCHAR(150) NOT NULL UNIQUE,
    phone VARCHAR(20),
    address_line VARCHAR(255),
    pincode_id INT,
    CONSTRAINT fk_customer_pincode
        FOREIGN KEY (pincode_id) REFERENCES pincode(pincode_id)
        ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE store (
    store_id INT AUTO_INCREMENT PRIMARY KEY,
    store_name VARCHAR(120) NOT NULL,
    phone VARCHAR(20),
    email VARCHAR(150) UNIQUE,
    address_line VARCHAR(255),
    pincode_id INT,
    operating_hours VARCHAR(100),
    CONSTRAINT fk_store_pincode
        FOREIGN KEY (pincode_id) REFERENCES pincode(pincode_id)
        ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE category (
    category_id INT AUTO_INCREMENT PRIMARY KEY,
    category_name VARCHAR(100) NOT NULL UNIQUE,
    description TEXT
) ENGINE=InnoDB;

CREATE TABLE supplier (
    supplier_id INT AUTO_INCREMENT PRIMARY KEY,
    supplier_name VARCHAR(120) NOT NULL,
    contact_number VARCHAR(20),
    email VARCHAR(150) UNIQUE,
    address_line VARCHAR(255),
    pincode_id INT,
    CONSTRAINT fk_supplier_pincode
        FOREIGN KEY (pincode_id) REFERENCES pincode(pincode_id)
        ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE furniture (
    furniture_id INT AUTO_INCREMENT PRIMARY KEY,
    furniture_name VARCHAR(150) NOT NULL,
    brand VARCHAR(100),
    description TEXT,
    material VARCHAR(100),
    price DECIMAL(12,2) NOT NULL,
    customization_available BOOLEAN NOT NULL DEFAULT FALSE,
    category_id INT NOT NULL,
    CONSTRAINT chk_furniture_price CHECK (price > 0),
    CONSTRAINT fk_furniture_category
        FOREIGN KEY (category_id) REFERENCES category(category_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

-- M:N relationship between Supplier and Furniture.
CREATE TABLE supplier_furniture (
    supplier_id INT NOT NULL,
    furniture_id INT NOT NULL,
    supply_price DECIMAL(12,2),
    supply_date DATE,
    quantity_supplied INT NOT NULL DEFAULT 0,
    PRIMARY KEY (supplier_id, furniture_id),
    CONSTRAINT chk_supply_price CHECK (supply_price IS NULL OR supply_price >= 0),
    CONSTRAINT chk_quantity_supplied CHECK (quantity_supplied >= 0),
    CONSTRAINT fk_sf_supplier FOREIGN KEY (supplier_id)
        REFERENCES supplier(supplier_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_sf_furniture FOREIGN KEY (furniture_id)
        REFERENCES furniture(furniture_id)
        ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE orders (
    order_id INT AUTO_INCREMENT PRIMARY KEY,
    order_date DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    order_status ENUM('Pending','Confirmed','Shipped','Delivered','Cancelled')
        NOT NULL DEFAULT 'Pending',
    customer_id INT NOT NULL,
    store_id INT NOT NULL,
    delivery_address_line VARCHAR(255),
    delivery_pincode_id INT,
    CONSTRAINT fk_orders_customer FOREIGN KEY (customer_id)
        REFERENCES customer(customer_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_orders_store FOREIGN KEY (store_id)
        REFERENCES store(store_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_orders_pincode FOREIGN KEY (delivery_pincode_id)
        REFERENCES pincode(pincode_id)
        ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

-- Phase 3 normalization: order/furniture details are separated.
-- Composite uniqueness prevents the same furniture being duplicated
-- as multiple rows in the same order (matching the report's BCNF key).
CREATE TABLE order_item (
    order_item_id INT AUTO_INCREMENT PRIMARY KEY,
    order_id INT NOT NULL,
    furniture_id INT NOT NULL,
    quantity INT NOT NULL,
    unit_price DECIMAL(12,2) NOT NULL,
    discount DECIMAL(12,2) NOT NULL DEFAULT 0,
    CONSTRAINT uq_order_furniture UNIQUE (order_id, furniture_id),
    CONSTRAINT chk_order_item_quantity CHECK (quantity > 0),
    CONSTRAINT chk_order_item_price CHECK (unit_price > 0),
    CONSTRAINT chk_order_item_discount CHECK (discount >= 0),
    CONSTRAINT fk_order_item_order FOREIGN KEY (order_id)
        REFERENCES orders(order_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_order_item_furniture FOREIGN KEY (furniture_id)
        REFERENCES furniture(furniture_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE customization_request (
    customization_request_id INT AUTO_INCREMENT PRIMARY KEY,
    customer_id INT NOT NULL,
    furniture_id INT NOT NULL,
    request_date DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    customization_status ENUM('Requested','Approved','Rejected','Completed')
        NOT NULL DEFAULT 'Requested',
    customization_details TEXT,
    CONSTRAINT fk_customization_customer FOREIGN KEY (customer_id)
        REFERENCES customer(customer_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_customization_furniture FOREIGN KEY (furniture_id)
        REFERENCES furniture(furniture_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE payment (
    payment_id INT AUTO_INCREMENT PRIMARY KEY,
    order_id INT NOT NULL,
    payment_date DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    amount DECIMAL(12,2) NOT NULL,
    payment_method VARCHAR(50),
    payment_status ENUM('Pending','Successful','Failed','Refunded')
        NOT NULL DEFAULT 'Pending',
    transaction_reference VARCHAR(150) UNIQUE,
    CONSTRAINT chk_payment_amount CHECK (amount > 0),
    CONSTRAINT fk_payment_order FOREIGN KEY (order_id)
        REFERENCES orders(order_id)
        ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB;
INSERT INTO pincode(pincode, city, state)
VALUES ('141001', 'Ludhiana', 'Punjab');

INSERT INTO customer(customer_name, email, phone, address_line, pincode_id)
VALUES ('Aarav Sharma', 'aarav@example.com', '9876500001', 'Model Town', 1);

INSERT INTO store(store_name, phone, email, address_line, pincode_id, operating_hours)
VALUES ('Furniture Central', '9876500002', 'store@example.com', 'Feroze Gandhi Market', 1, '10 AM - 8 PM');

INSERT INTO category(category_name, description)
VALUES ('Living Room', 'Sofas, tables and living room furniture');

INSERT INTO supplier(supplier_name, contact_number, email, address_line, pincode_id)
VALUES ('Premium Furniture Suppliers', '9876500003', 'supplier@example.com', 'Industrial Area', 1);

INSERT INTO furniture(furniture_name, brand, description, material, price, customization_available, category_id)
VALUES ('Wooden Sofa', 'HomeCraft', 'Three seater sofa', 'Sheesham Wood', 25000, TRUE, 1);

INSERT INTO supplier_furniture(supplier_id, furniture_id, supply_price, supply_date, quantity_supplied)
VALUES (1, 1, 18000, CURRENT_DATE, 10);

INSERT INTO orders(customer_id, store_id, delivery_address_line, delivery_pincode_id)
VALUES (1, 1, 'Model Town', 1);

INSERT INTO order_item(order_id, furniture_id, quantity, unit_price, discount)
VALUES (1, 1, 1, 25000, 1000);

INSERT INTO payment(order_id, amount, payment_method, payment_status, transaction_reference)
VALUES (1, 24000, 'UPI', 'Successful', 'TXN-0001');

INSERT INTO customization_request(customer_id, furniture_id, customization_details)
VALUES (1, 1, 'Change sofa fabric colour');
SELECT * FROM customer;
SELECT * FROM furniture;
SELECT * FROM orders;
-- SELECT * FROM order_item;

-- =========================================================
-- PHASE 3 — NORMALIZATION NOTES
-- =========================================================
-- 1NF: attributes store single/atomic values; repeating supplier/furniture
--      combinations are represented as separate rows in Supplier_Furniture.
-- 2NF: order-specific and furniture-specific attributes are not stored
--      together in one flat composite-key relation.
-- 3NF: Customer, Store and Category descriptive attributes are stored in
--      their own tables; Orders stores only their foreign keys.
--      Furniture stores Category_ID, not Category_Name.
-- BCNF: the determinants described in the report are candidate keys/superkeys.
-- Address decomposition: Pincode_ID references Pincode(Pincode, City, State).
--
-- Report's six 3NF core relations:
-- CUSTOMER_3NF, STORE_3NF, CATEGORY_3NF, ORDERS_3NF,
-- FURNITURE_3NF and ORDER_ITEM_3NF.
-- In this executable schema, the same normalized relations are named
-- customer, store, category, orders, furniture and order_item so that
-- Phase 4 routines can use them directly. Additional Phase 2 entities
-- (supplier, supplier_furniture, customization_request, payment) are retained.

-- =========================================================
-- PHASE 4 — SUPPORTING TABLE
-- =========================================================
CREATE TABLE order_status_history (
    history_id BIGINT AUTO_INCREMENT PRIMARY KEY,
    order_id INT NOT NULL,
    old_status VARCHAR(30),
    new_status VARCHAR(30) NOT NULL,
    changed_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_history_order FOREIGN KEY (order_id)
        REFERENCES orders(order_id)
        ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB;

-- =========================================================
-- PHASE 4 — TWO USER-DEFINED FUNCTIONS
-- =========================================================
DELIMITER $$

CREATE FUNCTION fn_calculate_order_total(p_order_id INT)
RETURNS DECIMAL(14,2)
READS SQL DATA
BEGIN
    DECLARE v_total DECIMAL(14,2) DEFAULT 0;

    SELECT COALESCE(SUM((quantity * unit_price) - discount), 0)
      INTO v_total
      FROM order_item
     WHERE order_id = p_order_id;

    RETURN v_total;
END$$

CREATE FUNCTION fn_customer_order_count(p_customer_id INT)
RETURNS INT
READS SQL DATA
BEGIN
    DECLARE v_count INT DEFAULT 0;

    SELECT COUNT(*)
      INTO v_count
      FROM orders
     WHERE customer_id = p_customer_id;

    RETURN v_count;
END$$

DELIMITER ;

-- =========================================================
-- PHASE 4 — TWO LOGICAL TRIGGERS
-- MySQL requires separate triggers for INSERT and UPDATE events.
-- Thus payment validation is implemented with two trigger definitions.
-- =========================================================
DELIMITER $$

CREATE TRIGGER trg_order_status_history
AFTER UPDATE ON orders
FOR EACH ROW
BEGIN
    IF NOT (OLD.order_status <=> NEW.order_status) THEN
        INSERT INTO order_status_history
            (order_id, old_status, new_status, changed_at)
        VALUES
            (NEW.order_id, OLD.order_status, NEW.order_status, CURRENT_TIMESTAMP);
    END IF;
END$$

CREATE TRIGGER trg_validate_payment_insert
BEFORE INSERT ON payment
FOR EACH ROW
BEGIN
    IF NEW.amount IS NULL OR NEW.amount <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Payment amount must be greater than zero';
    END IF;
END$$

CREATE TRIGGER trg_validate_payment_update
BEFORE UPDATE ON payment
FOR EACH ROW
BEGIN
    IF NEW.amount IS NULL OR NEW.amount <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Payment amount must be greater than zero';
    END IF;
END$$

DELIMITER ;

-- =========================================================
-- PHASE 4 — TWO EXPLICIT CURSOR REPORT PROCEDURES
-- =========================================================
DELIMITER $$

CREATE PROCEDURE sp_pending_order_report()
BEGIN
    DECLARE v_done INT DEFAULT 0;
    DECLARE v_order_id INT;
    DECLARE v_customer_id INT;
    DECLARE v_order_date DATETIME;
    DECLARE v_total DECIMAL(14,2);

    DECLARE cur_pending CURSOR FOR
        SELECT o.order_id, o.customer_id, o.order_date,
               COALESCE(SUM((oi.quantity * oi.unit_price) - oi.discount), 0)
          FROM orders o
          LEFT JOIN order_item oi ON oi.order_id = o.order_id
         WHERE o.order_status = 'Pending'
         GROUP BY o.order_id, o.customer_id, o.order_date
         ORDER BY o.order_date;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

    DROP TEMPORARY TABLE IF EXISTS tmp_pending_order_report;
    CREATE TEMPORARY TABLE tmp_pending_order_report (
        order_id INT,
        customer_id INT,
        order_date DATETIME,
        order_total DECIMAL(14,2)
    );

    OPEN cur_pending;

    read_loop: LOOP
        FETCH cur_pending INTO v_order_id, v_customer_id, v_order_date, v_total;

        IF v_done = 1 THEN
            LEAVE read_loop;
        END IF;

        INSERT INTO tmp_pending_order_report
            VALUES (v_order_id, v_customer_id, v_order_date, v_total);
    END LOOP;

    CLOSE cur_pending;

    SELECT * FROM tmp_pending_order_report ORDER BY order_date;
END$$

CREATE PROCEDURE sp_customer_order_report()
BEGIN
    DECLARE v_done INT DEFAULT 0;
    DECLARE v_customer_id INT;
    DECLARE v_customer_name VARCHAR(120);
    DECLARE v_order_count INT;

    DECLARE cur_customer CURSOR FOR
        SELECT c.customer_id, c.customer_name, COUNT(o.order_id)
          FROM customer c
          LEFT JOIN orders o ON o.customer_id = c.customer_id
         GROUP BY c.customer_id, c.customer_name
         ORDER BY c.customer_id;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

    DROP TEMPORARY TABLE IF EXISTS tmp_customer_order_report;
    CREATE TEMPORARY TABLE tmp_customer_order_report (
        customer_id INT,
        customer_name VARCHAR(120),
        order_count INT
    );

    OPEN cur_customer;

    customer_loop: LOOP
        FETCH cur_customer INTO v_customer_id, v_customer_name, v_order_count;

        IF v_done = 1 THEN
            LEAVE customer_loop;
        END IF;

        INSERT INTO tmp_customer_order_report
            VALUES (v_customer_id, v_customer_name, v_order_count);
    END LOOP;

    CLOSE cur_customer;

    SELECT * FROM tmp_customer_order_report ORDER BY customer_id;
END$$

DELIMITER ;

-- =========================================================
-- PHASE 4 — TWO STORED PROCEDURES WITH ERROR HANDLING
-- =========================================================
DELIMITER $$

CREATE PROCEDURE sp_add_order_item(
    IN p_order_id INT,
    IN p_furniture_id INT,
    IN p_quantity INT,
    IN p_unit_price DECIMAL(12,2),
    IN p_discount DECIMAL(12,2)
)
BEGIN
    DECLARE v_order_exists INT DEFAULT 0;
    DECLARE v_furniture_exists INT DEFAULT 0;
    DECLARE v_duplicate INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        RESIGNAL;
    END;

    IF p_quantity IS NULL OR p_quantity <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Quantity must be greater than zero';
    END IF;

    IF p_unit_price IS NULL OR p_unit_price <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Unit price must be greater than zero';
    END IF;

    IF p_discount IS NULL OR p_discount < 0 OR p_discount > (p_quantity * p_unit_price) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Discount is invalid';
    END IF;

    SELECT COUNT(*) INTO v_order_exists
      FROM orders WHERE order_id = p_order_id;

    IF v_order_exists = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Order does not exist';
    END IF;

    SELECT COUNT(*) INTO v_furniture_exists
      FROM furniture WHERE furniture_id = p_furniture_id;

    IF v_furniture_exists = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Furniture item does not exist';
    END IF;

    SELECT COUNT(*) INTO v_duplicate
      FROM order_item
     WHERE order_id = p_order_id AND furniture_id = p_furniture_id;

    IF v_duplicate > 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'This furniture item is already present in the order';
    END IF;

    INSERT INTO order_item(order_id, furniture_id, quantity, unit_price, discount)
    VALUES (p_order_id, p_furniture_id, p_quantity, p_unit_price, p_discount);
END$$

CREATE PROCEDURE sp_update_order_status(
    IN p_order_id INT,
    IN p_new_status VARCHAR(30)
)
BEGIN
    DECLARE v_old_status VARCHAR(30);
    DECLARE v_order_exists INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        RESIGNAL;
    END;

    SELECT COUNT(*) INTO v_order_exists
      FROM orders WHERE order_id = p_order_id;

    IF v_order_exists = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Order does not exist';
    END IF;

    IF p_new_status NOT IN ('Pending','Confirmed','Shipped','Delivered','Cancelled') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Invalid order status';
    END IF;

    SELECT order_status INTO v_old_status
      FROM orders
     WHERE order_id = p_order_id;

    IF v_old_status IN ('Delivered','Cancelled') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Delivered or Cancelled orders cannot be changed';
    END IF;

    UPDATE orders
       SET order_status = p_new_status
     WHERE order_id = p_order_id;
    -- trg_order_status_history automatically records a changed status.
END$$

DELIMITER ;
-- TESTING QUERIES — run after inserting data
-- =========================================================
-- 
SELECT fn_calculate_order_total(1) AS order_total;
SELECT fn_customer_order_count(1) AS customer_order_count;
CALL sp_pending_order_report();
CALL sp_customer_order_report();
CALL sp_add_order_item(1, 2, 1, 15000, 500);
CALL sp_update_order_status(1, 'Confirmed');
SELECT * FROM order_status_history;
SELECT * FROM payment;

-- =========================================================
-- ADDITIONAL SQL COMMANDS — ALTER, JOIN, SUBQUERY, INDEXING & TRANSACTIONS
-- =========================================================

-- 1. ALTER TABLE (PRIMARY KEY, FOREIGN KEY, UNIQUE)
-- Create table without constraints first, then apply them via ALTER TABLE.
CREATE TABLE furniture_review (
    review_id INT NOT NULL,
    customer_id INT NOT NULL,
    furniture_id INT NOT NULL,
    rating TINYINT NOT NULL,
    review_code VARCHAR(30),
    review_comment VARCHAR(255)
) ENGINE=InnoDB;

ALTER TABLE furniture_review
    ADD PRIMARY KEY (review_id);

ALTER TABLE furniture_review
    ADD CONSTRAINT fk_review_customer
        FOREIGN KEY (customer_id) REFERENCES customer(customer_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    ADD CONSTRAINT fk_review_furniture
        FOREIGN KEY (furniture_id) REFERENCES furniture(furniture_id)
        ON UPDATE CASCADE ON DELETE CASCADE;

ALTER TABLE furniture_review
    ADD CONSTRAINT uq_review_code UNIQUE (review_code);

INSERT INTO furniture_review(review_id, customer_id, furniture_id, rating, review_code, review_comment)
VALUES (1, 1, 1, 5, 'REV-0001', 'Sturdy build and great finish');

-- 2. JOIN (Joining two tables: orders and customer)
SELECT o.order_id,
       c.customer_name,
       c.email,
       o.order_date,
       o.order_status
  FROM orders o
 INNER JOIN customer c
    ON o.customer_id = c.customer_id;

-- 3. SUBQUERY (Customers who have placed at least one order)
SELECT customer_id,
       customer_name,
       email
  FROM customer
 WHERE customer_id IN (
     SELECT DISTINCT customer_id
       FROM orders
 );

-- 4. INDEXING (Single-column and composite indexes)
CREATE INDEX idx_customer_name ON customer(customer_name);
CREATE INDEX idx_orders_status_date ON orders(order_status, order_date);
CREATE INDEX idx_furniture_price ON furniture(price);

SHOW INDEX FROM orders;

-- 5. TRANSACTION COMMANDS (START TRANSACTION, SAVEPOINT, ROLLBACK, COMMIT)
-- Example A: Full ROLLBACK (the temporary insert is undone)
START TRANSACTION;

INSERT INTO category(category_name, description)
VALUES ('Temporary Category', 'Sample category to demonstrate ROLLBACK');

ROLLBACK;

-- Example B: Partial ROLLBACK TO SAVEPOINT followed by COMMIT
START TRANSACTION;

INSERT INTO category(category_name, description)
VALUES ('Bedroom', 'Beds, wardrobes and nightstands');

SAVEPOINT sp_after_bedroom;

INSERT INTO category(category_name, description)
VALUES ('Outdoor Test', 'Temporary entry rolled back to savepoint');

ROLLBACK TO SAVEPOINT sp_after_bedroom;

COMMIT;

SELECT * FROM category;
SELECT * FROM furniture_review;


-- =========================================================
-- OPTIONAL SAMPLE DATA — uncomment to populate test records
-- Insert in parent-to-child order.
-- =========================================================
/*

*/

-- 