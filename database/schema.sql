-- =====================================================================
-- CrossX Digital Gold Exchange Platform - database schema (MySQL 8.0)
-- Built from the class diagram: User, UserWallet, GoldAsset, GoldPrice,
-- GoldHolding, Watchlist, Order, Transaction and Payment.
-- No blockchain: SmartContract and BlockchainTransaction were removed.
--
-- Import: phpMyAdmin > Import > choose this file > Go
--     or: mysql -u root -p < database/schema.sql
--
-- Naming: tables are plural snake_case, keys are <name>_id
-- (userId in the class diagram = user_id here).
-- Quantities are grams of gold, stored with 4 decimal places (min 0.0001 g).
-- =====================================================================

DROP DATABASE IF EXISTS crossx;
CREATE DATABASE crossx CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE crossx;

-- ---------------------------------------------------------------------
-- User (Customer and Admin share this table; "role" tells them apart)
-- Added to the class diagram: role, failed_login_attempts, last_login
-- ---------------------------------------------------------------------
CREATE TABLE users (
    user_id                INT AUTO_INCREMENT PRIMARY KEY,
    first_name             VARCHAR(50)  NOT NULL,
    last_name              VARCHAR(50)  NOT NULL,
    email                  VARCHAR(150) NOT NULL UNIQUE,
    phone                  VARCHAR(30)  NOT NULL,
    password               VARCHAR(255) NOT NULL,          -- password_hash() result, never plain text
    date_of_birth          DATE         NOT NULL,
    address                VARCHAR(255) NULL,              -- optional: not asked for on the register page
    role                   ENUM('customer', 'admin') NOT NULL DEFAULT 'customer',
    account_status         ENUM('active', 'locked', 'suspended') NOT NULL DEFAULT 'active',
    failed_login_attempts  TINYINT UNSIGNED NOT NULL DEFAULT 0, -- account locks after 5 wrong passwords
    last_login             DATETIME NULL,
    created_at             DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at             DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);

-- ---------------------------------------------------------------------
-- UserWallet: User 1 --- 1 UserWallet (created during registration)
-- Added: cash_balance, because the Buy screen pays from "Cash balance"
-- ---------------------------------------------------------------------
CREATE TABLE user_wallets (
    wallet_id       INT AUTO_INCREMENT PRIMARY KEY,
    user_id         INT NOT NULL UNIQUE,                    -- UNIQUE makes it one wallet per user
    wallet_number   CHAR(15) NOT NULL UNIQUE,               -- CXW + 12 characters, e.g. CXW3F9A21C07B4E
    wallet_status   ENUM('active', 'frozen', 'closed') NOT NULL DEFAULT 'active',
    cash_balance    DECIMAL(18,2) NOT NULL DEFAULT 0.00,
    created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_wallet_user FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE,
    CONSTRAINT chk_cash_balance CHECK (cash_balance >= 0)
);

-- ---------------------------------------------------------------------
-- GoldAsset and GoldPrice: GoldAsset 1 ---< GoldPrice (price history)
-- The current price is the row where effective_to IS NULL.
-- ---------------------------------------------------------------------
-- Added: gold_code, because the UI shows a code (XAU-24) under each name
CREATE TABLE gold_assets (
    gold_id      INT AUTO_INCREMENT PRIMARY KEY,
    gold_code    VARCHAR(10)  NOT NULL UNIQUE,              -- e.g. XAU-24
    gold_name    VARCHAR(50)  NOT NULL,                     -- e.g. 24K Fine Gold
    gold_type    VARCHAR(30)  NOT NULL,                     -- e.g. Gram token
    purity       DECIMAL(5,2) NOT NULL,                     -- percent, e.g. 99.99
    weight_unit  VARCHAR(20)  NOT NULL DEFAULT 'gram',      -- gram, troy ounce, kilogram
    description  VARCHAR(255) NULL,
    status       ENUM('active', 'suspended') NOT NULL DEFAULT 'active',
    created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT chk_purity CHECK (purity > 0 AND purity <= 100)
);

CREATE TABLE gold_prices (
    price_id        INT AUTO_INCREMENT PRIMARY KEY,
    gold_id         INT NOT NULL,
    buy_price       DECIMAL(18,2) NOT NULL,                 -- price the user pays per unit
    sell_price      DECIMAL(18,2) NOT NULL,                 -- price the user receives per unit
    currency        CHAR(3) NOT NULL DEFAULT 'USD',
    effective_from  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    effective_to    DATETIME NULL,                          -- NULL = current price
    created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_price_gold FOREIGN KEY (gold_id) REFERENCES gold_assets(gold_id) ON DELETE CASCADE,
    CONSTRAINT chk_prices CHECK (buy_price > 0 AND sell_price > 0 AND sell_price <= buy_price),
    INDEX idx_price_current (gold_id, effective_to)
);

-- ---------------------------------------------------------------------
-- GoldHolding: User 1 ---< GoldHolding >--- 1 GoldAsset
-- One row per user per asset. current_value is kept because it is in the
-- class diagram, but it should be recalculated from the latest sell price.
-- ---------------------------------------------------------------------
CREATE TABLE gold_holdings (
    holding_id          INT AUTO_INCREMENT PRIMARY KEY,
    user_id             INT NOT NULL,
    gold_id             INT NOT NULL,
    quantity            DECIMAL(18,4) NOT NULL DEFAULT 0,
    average_buy_price   DECIMAL(18,2) NOT NULL DEFAULT 0,
    current_value       DECIMAL(18,2) NOT NULL DEFAULT 0,
    updated_at          DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT fk_holding_user FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE,
    CONSTRAINT fk_holding_gold FOREIGN KEY (gold_id) REFERENCES gold_assets(gold_id),
    CONSTRAINT uq_holding UNIQUE (user_id, gold_id),
    CONSTRAINT chk_holding_qty CHECK (quantity >= 0)
);

-- ---------------------------------------------------------------------
-- Watchlist: User 1 ---< Watchlist >--- 1 GoldAsset
-- ---------------------------------------------------------------------
CREATE TABLE watchlists (
    watchlist_id  INT AUTO_INCREMENT PRIMARY KEY,
    user_id       INT NOT NULL,
    gold_id       INT NOT NULL,
    created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_watch_user FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE,
    CONSTRAINT fk_watch_gold FOREIGN KEY (gold_id) REFERENCES gold_assets(gold_id) ON DELETE CASCADE,
    CONSTRAINT uq_watch UNIQUE (user_id, gold_id)            -- an asset can only be watched once
);

-- ---------------------------------------------------------------------
-- Order: User 1 ---< Order >--- 1 GoldAsset
-- "order" is a reserved word in SQL, so the table is called orders.
-- Added: fee_amount, because the Buy screen shows a platform fee.
-- ---------------------------------------------------------------------
CREATE TABLE orders (
    order_id        INT AUTO_INCREMENT PRIMARY KEY,
    user_id         INT NOT NULL,
    gold_id         INT NOT NULL,
    order_type      ENUM('buy', 'sell') NOT NULL,
    quantity        DECIMAL(18,4) NOT NULL,
    price_per_unit  DECIMAL(18,2) NOT NULL,                  -- price locked when the order was placed
    fee_amount      DECIMAL(18,2) NOT NULL DEFAULT 0,
    total_amount    DECIMAL(18,2) NOT NULL,
    order_status    ENUM('pending', 'completed', 'cancelled', 'failed') NOT NULL DEFAULT 'pending',
    created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    completed_at    DATETIME NULL,
    CONSTRAINT fk_order_user FOREIGN KEY (user_id) REFERENCES users(user_id),
    CONSTRAINT fk_order_gold FOREIGN KEY (gold_id) REFERENCES gold_assets(gold_id),
    CONSTRAINT chk_order_qty CHECK (quantity >= 0.0001),
    INDEX idx_order_user (user_id, created_at)
);

-- ---------------------------------------------------------------------
-- Transaction: Order 1 --- 1 Transaction
-- "transaction" is also a reserved word, so the table is transactions.
-- ---------------------------------------------------------------------
CREATE TABLE transactions (
    transaction_id      INT AUTO_INCREMENT PRIMARY KEY,
    order_id            INT NOT NULL UNIQUE,                 -- UNIQUE makes it one transaction per order
    transaction_type    ENUM('buy', 'sell') NOT NULL,
    quantity            DECIMAL(18,4) NOT NULL,
    price_per_unit      DECIMAL(18,2) NOT NULL,
    total_amount        DECIMAL(18,2) NOT NULL,
    transaction_status  ENUM('pending', 'verified', 'flagged', 'rejected') NOT NULL DEFAULT 'pending',
    transaction_date    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_txn_order FOREIGN KEY (order_id) REFERENCES orders(order_id),
    INDEX idx_txn_status (transaction_status)
);

-- ---------------------------------------------------------------------
-- Payment: Transaction 1 ---< Payment
-- ---------------------------------------------------------------------
CREATE TABLE payments (
    payment_id         INT AUTO_INCREMENT PRIMARY KEY,
    transaction_id     INT NOT NULL,
    payment_method     ENUM('cash_balance', 'bank_transfer', 'card') NOT NULL,
    amount             DECIMAL(18,2) NOT NULL,
    currency           CHAR(3) NOT NULL DEFAULT 'USD',
    payment_status     ENUM('pending', 'completed', 'failed', 'refunded') NOT NULL DEFAULT 'pending',
    payment_reference  VARCHAR(100) NULL UNIQUE,
    payment_date       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_payment_txn FOREIGN KEY (transaction_id) REFERENCES transactions(transaction_id),
    CONSTRAINT chk_payment_amount CHECK (amount > 0)
);

-- =====================================================================
-- Sample data (prototype only)
-- =====================================================================

-- Admin account: admin@crossx.test / Admin@1234  (change it after the first login)
INSERT INTO users (first_name, last_name, email, phone, password, date_of_birth, address, role) VALUES
('CrossX', 'Admin', 'admin@crossx.test', '0000000000',
 '$2y$10$lW5.i5AX0ndK9RpLu1RiOOnPYDmBPLzdR.e4biCwCwbAWNAg6ozPu',
 '1990-01-01', 'CrossX office', 'admin');

-- Gold assets and prices copied from the "Gold assets & prices" admin screen
-- in the UI design (prototype demo values, not real market prices)
INSERT INTO gold_assets (gold_code, gold_name, gold_type, purity, weight_unit, status) VALUES
('XAU-24', '24K Fine Gold',     'Gram token',  99.99, 'gram',        'active'),
('XAU-22', '22K Gold',          'Gram token',  91.60, 'gram',        'active'),
('XAU-18', '18K Gold',          'Gram token',  75.00, 'gram',        'active'),
('XAU-OZ', '1 oz Bar-backed',   'Ounce token', 99.99, 'troy ounce',  'active'),
('XAU-KG', '1 kg Bar-backed',   'Kilo token',  99.99, 'kilogram',    'suspended');

-- Demo price history (prototype only, NOT real market prices).
-- Dates are relative to the moment you import this file (NOW() - INTERVAL ...),
-- so the dashboard chart always has data for the last day, week, month and year.
-- Each row's effective_to is the next row's effective_from; the current price
-- has effective_to = NULL. Current prices match the prototype screens.
INSERT INTO gold_prices (gold_id, buy_price, sell_price, effective_from, effective_to) VALUES
(1, 109.93, 108.46, NOW() - INTERVAL 8736 HOUR, NOW() - INTERVAL 8568 HOUR),
(1, 110.06, 108.59, NOW() - INTERVAL 8568 HOUR, NOW() - INTERVAL 8400 HOUR),
(1, 110.19, 108.72, NOW() - INTERVAL 8400 HOUR, NOW() - INTERVAL 8232 HOUR),
(1, 110.91, 109.43, NOW() - INTERVAL 8232 HOUR, NOW() - INTERVAL 8064 HOUR),
(1, 110.68, 109.20, NOW() - INTERVAL 8064 HOUR, NOW() - INTERVAL 7896 HOUR),
(1, 111.38, 109.89, NOW() - INTERVAL 7896 HOUR, NOW() - INTERVAL 7728 HOUR),
(1, 111.51, 110.02, NOW() - INTERVAL 7728 HOUR, NOW() - INTERVAL 7560 HOUR),
(1, 111.52, 110.03, NOW() - INTERVAL 7560 HOUR, NOW() - INTERVAL 7392 HOUR),
(1, 112.21, 110.71, NOW() - INTERVAL 7392 HOUR, NOW() - INTERVAL 7224 HOUR),
(1, 112.07, 110.57, NOW() - INTERVAL 7224 HOUR, NOW() - INTERVAL 7056 HOUR),
(1, 112.72, 111.21, NOW() - INTERVAL 7056 HOUR, NOW() - INTERVAL 6888 HOUR),
(1, 112.68, 111.17, NOW() - INTERVAL 6888 HOUR, NOW() - INTERVAL 6720 HOUR),
(1, 112.99, 111.48, NOW() - INTERVAL 6720 HOUR, NOW() - INTERVAL 6552 HOUR),
(1, 113.58, 112.06, NOW() - INTERVAL 6552 HOUR, NOW() - INTERVAL 6384 HOUR),
(1, 114.24, 112.71, NOW() - INTERVAL 6384 HOUR, NOW() - INTERVAL 6216 HOUR),
(1, 113.89, 112.37, NOW() - INTERVAL 6216 HOUR, NOW() - INTERVAL 6048 HOUR),
(1, 114.27, 112.74, NOW() - INTERVAL 6048 HOUR, NOW() - INTERVAL 5880 HOUR),
(1, 114.93, 113.39, NOW() - INTERVAL 5880 HOUR, NOW() - INTERVAL 5712 HOUR),
(1, 115.52, 113.98, NOW() - INTERVAL 5712 HOUR, NOW() - INTERVAL 5544 HOUR),
(1, 115.48, 113.94, NOW() - INTERVAL 5544 HOUR, NOW() - INTERVAL 5376 HOUR),
(1, 115.60, 114.05, NOW() - INTERVAL 5376 HOUR, NOW() - INTERVAL 5208 HOUR),
(1, 116.44, 114.88, NOW() - INTERVAL 5208 HOUR, NOW() - INTERVAL 5040 HOUR),
(1, 115.87, 114.32, NOW() - INTERVAL 5040 HOUR, NOW() - INTERVAL 4872 HOUR),
(1, 116.93, 115.37, NOW() - INTERVAL 4872 HOUR, NOW() - INTERVAL 4704 HOUR),
(1, 116.69, 115.13, NOW() - INTERVAL 4704 HOUR, NOW() - INTERVAL 4536 HOUR),
(1, 116.86, 115.30, NOW() - INTERVAL 4536 HOUR, NOW() - INTERVAL 4368 HOUR),
(1, 117.13, 115.56, NOW() - INTERVAL 4368 HOUR, NOW() - INTERVAL 4200 HOUR),
(1, 117.61, 116.04, NOW() - INTERVAL 4200 HOUR, NOW() - INTERVAL 4032 HOUR),
(1, 118.39, 116.81, NOW() - INTERVAL 4032 HOUR, NOW() - INTERVAL 3864 HOUR),
(1, 118.09, 116.51, NOW() - INTERVAL 3864 HOUR, NOW() - INTERVAL 3696 HOUR),
(1, 118.78, 117.19, NOW() - INTERVAL 3696 HOUR, NOW() - INTERVAL 3528 HOUR),
(1, 119.13, 117.54, NOW() - INTERVAL 3528 HOUR, NOW() - INTERVAL 3360 HOUR),
(1, 119.18, 117.59, NOW() - INTERVAL 3360 HOUR, NOW() - INTERVAL 3192 HOUR),
(1, 119.66, 118.06, NOW() - INTERVAL 3192 HOUR, NOW() - INTERVAL 3024 HOUR),
(1, 119.50, 117.90, NOW() - INTERVAL 3024 HOUR, NOW() - INTERVAL 2856 HOUR),
(1, 119.80, 118.20, NOW() - INTERVAL 2856 HOUR, NOW() - INTERVAL 2688 HOUR),
(1, 120.25, 118.64, NOW() - INTERVAL 2688 HOUR, NOW() - INTERVAL 2520 HOUR),
(1, 121.02, 119.40, NOW() - INTERVAL 2520 HOUR, NOW() - INTERVAL 2352 HOUR),
(1, 121.08, 119.46, NOW() - INTERVAL 2352 HOUR, NOW() - INTERVAL 2184 HOUR),
(1, 121.28, 119.66, NOW() - INTERVAL 2184 HOUR, NOW() - INTERVAL 2016 HOUR),
(1, 121.86, 120.23, NOW() - INTERVAL 2016 HOUR, NOW() - INTERVAL 1848 HOUR),
(1, 122.04, 120.41, NOW() - INTERVAL 1848 HOUR, NOW() - INTERVAL 1680 HOUR),
(1, 122.20, 120.57, NOW() - INTERVAL 1680 HOUR, NOW() - INTERVAL 1512 HOUR),
(1, 123.00, 121.36, NOW() - INTERVAL 1512 HOUR, NOW() - INTERVAL 1344 HOUR),
(1, 123.22, 121.57, NOW() - INTERVAL 1344 HOUR, NOW() - INTERVAL 1176 HOUR),
(1, 123.09, 121.44, NOW() - INTERVAL 1176 HOUR, NOW() - INTERVAL 1008 HOUR),
(1, 123.73, 122.08, NOW() - INTERVAL 1008 HOUR, NOW() - INTERVAL 840 HOUR),
(1, 124.00, 122.34, NOW() - INTERVAL 840 HOUR, NOW() - INTERVAL 720 HOUR),
(1, 124.20, 122.54, NOW() - INTERVAL 720 HOUR, NOW() - INTERVAL 696 HOUR),
(1, 124.69, 123.02, NOW() - INTERVAL 696 HOUR, NOW() - INTERVAL 672 HOUR),
(1, 124.66, 122.99, NOW() - INTERVAL 672 HOUR, NOW() - INTERVAL 648 HOUR),
(1, 124.33, 122.67, NOW() - INTERVAL 648 HOUR, NOW() - INTERVAL 624 HOUR),
(1, 125.13, 123.46, NOW() - INTERVAL 624 HOUR, NOW() - INTERVAL 600 HOUR),
(1, 124.39, 122.73, NOW() - INTERVAL 600 HOUR, NOW() - INTERVAL 576 HOUR),
(1, 124.80, 123.13, NOW() - INTERVAL 576 HOUR, NOW() - INTERVAL 552 HOUR),
(1, 125.26, 123.58, NOW() - INTERVAL 552 HOUR, NOW() - INTERVAL 528 HOUR),
(1, 124.77, 123.10, NOW() - INTERVAL 528 HOUR, NOW() - INTERVAL 504 HOUR),
(1, 125.22, 123.55, NOW() - INTERVAL 504 HOUR, NOW() - INTERVAL 480 HOUR),
(1, 124.88, 123.21, NOW() - INTERVAL 480 HOUR, NOW() - INTERVAL 456 HOUR),
(1, 125.63, 123.95, NOW() - INTERVAL 456 HOUR, NOW() - INTERVAL 432 HOUR),
(1, 125.84, 124.16, NOW() - INTERVAL 432 HOUR, NOW() - INTERVAL 408 HOUR),
(1, 125.76, 124.08, NOW() - INTERVAL 408 HOUR, NOW() - INTERVAL 384 HOUR),
(1, 126.18, 124.49, NOW() - INTERVAL 384 HOUR, NOW() - INTERVAL 360 HOUR),
(1, 125.73, 124.05, NOW() - INTERVAL 360 HOUR, NOW() - INTERVAL 336 HOUR),
(1, 126.23, 124.54, NOW() - INTERVAL 336 HOUR, NOW() - INTERVAL 312 HOUR),
(1, 126.25, 124.56, NOW() - INTERVAL 312 HOUR, NOW() - INTERVAL 288 HOUR),
(1, 126.35, 124.66, NOW() - INTERVAL 288 HOUR, NOW() - INTERVAL 264 HOUR),
(1, 126.34, 124.65, NOW() - INTERVAL 264 HOUR, NOW() - INTERVAL 240 HOUR),
(1, 126.84, 125.14, NOW() - INTERVAL 240 HOUR, NOW() - INTERVAL 216 HOUR),
(1, 127.07, 125.37, NOW() - INTERVAL 216 HOUR, NOW() - INTERVAL 192 HOUR),
(1, 126.71, 125.02, NOW() - INTERVAL 192 HOUR, NOW() - INTERVAL 168 HOUR),
(1, 127.01, 125.31, NOW() - INTERVAL 168 HOUR, NOW() - INTERVAL 144 HOUR),
(1, 126.52, 124.83, NOW() - INTERVAL 144 HOUR, NOW() - INTERVAL 120 HOUR),
(1, 127.29, 125.59, NOW() - INTERVAL 120 HOUR, NOW() - INTERVAL 96 HOUR),
(1, 127.35, 125.65, NOW() - INTERVAL 96 HOUR, NOW() - INTERVAL 72 HOUR),
(1, 127.82, 126.11, NOW() - INTERVAL 72 HOUR, NOW() - INTERVAL 48 HOUR),
(1, 127.76, 126.05, NOW() - INTERVAL 48 HOUR, NOW() - INTERVAL 24 HOUR),
(1, 127.55, 125.84, NOW() - INTERVAL 24 HOUR, NOW() - INTERVAL 21 HOUR),
(1, 127.60, 125.89, NOW() - INTERVAL 21 HOUR, NOW() - INTERVAL 18 HOUR),
(1, 127.78, 126.07, NOW() - INTERVAL 18 HOUR, NOW() - INTERVAL 15 HOUR),
(1, 128.04, 126.33, NOW() - INTERVAL 15 HOUR, NOW() - INTERVAL 12 HOUR),
(1, 127.91, 126.20, NOW() - INTERVAL 12 HOUR, NOW() - INTERVAL 9 HOUR),
(1, 128.23, 126.52, NOW() - INTERVAL 9 HOUR, NOW() - INTERVAL 6 HOUR),
(1, 128.25, 126.53, NOW() - INTERVAL 6 HOUR, NOW() - INTERVAL 3 HOUR),
(1, 128.37, 126.65, NOW() - INTERVAL 3 HOUR, NOW() - INTERVAL 1 HOUR),
(1, 128.62, 126.90, NOW() - INTERVAL 1 HOUR, NULL),
(2, 101.64, 100.22, NOW() - INTERVAL 8736 HOUR, NOW() - INTERVAL 8568 HOUR),
(2, 101.53, 100.11, NOW() - INTERVAL 8568 HOUR, NOW() - INTERVAL 8400 HOUR),
(2, 102.36, 100.93, NOW() - INTERVAL 8400 HOUR, NOW() - INTERVAL 8232 HOUR),
(2, 102.09, 100.66, NOW() - INTERVAL 8232 HOUR, NOW() - INTERVAL 8064 HOUR),
(2, 102.44, 101.01, NOW() - INTERVAL 8064 HOUR, NOW() - INTERVAL 7896 HOUR),
(2, 102.81, 101.37, NOW() - INTERVAL 7896 HOUR, NOW() - INTERVAL 7728 HOUR),
(2, 103.46, 102.01, NOW() - INTERVAL 7728 HOUR, NOW() - INTERVAL 7560 HOUR),
(2, 103.06, 101.62, NOW() - INTERVAL 7560 HOUR, NOW() - INTERVAL 7392 HOUR),
(2, 103.62, 102.17, NOW() - INTERVAL 7392 HOUR, NOW() - INTERVAL 7224 HOUR),
(2, 103.96, 102.51, NOW() - INTERVAL 7224 HOUR, NOW() - INTERVAL 7056 HOUR),
(2, 104.50, 103.04, NOW() - INTERVAL 7056 HOUR, NOW() - INTERVAL 6888 HOUR),
(2, 104.70, 103.23, NOW() - INTERVAL 6888 HOUR, NOW() - INTERVAL 6720 HOUR),
(2, 105.00, 103.53, NOW() - INTERVAL 6720 HOUR, NOW() - INTERVAL 6552 HOUR),
(2, 104.77, 103.30, NOW() - INTERVAL 6552 HOUR, NOW() - INTERVAL 6384 HOUR),
(2, 105.14, 103.67, NOW() - INTERVAL 6384 HOUR, NOW() - INTERVAL 6216 HOUR),
(2, 105.36, 103.89, NOW() - INTERVAL 6216 HOUR, NOW() - INTERVAL 6048 HOUR),
(2, 106.06, 104.58, NOW() - INTERVAL 6048 HOUR, NOW() - INTERVAL 5880 HOUR),
(2, 106.39, 104.90, NOW() - INTERVAL 5880 HOUR, NOW() - INTERVAL 5712 HOUR),
(2, 105.96, 104.48, NOW() - INTERVAL 5712 HOUR, NOW() - INTERVAL 5544 HOUR),
(2, 106.25, 104.76, NOW() - INTERVAL 5544 HOUR, NOW() - INTERVAL 5376 HOUR),
(2, 106.56, 105.07, NOW() - INTERVAL 5376 HOUR, NOW() - INTERVAL 5208 HOUR),
(2, 106.82, 105.33, NOW() - INTERVAL 5208 HOUR, NOW() - INTERVAL 5040 HOUR),
(2, 107.30, 105.80, NOW() - INTERVAL 5040 HOUR, NOW() - INTERVAL 4872 HOUR),
(2, 107.66, 106.15, NOW() - INTERVAL 4872 HOUR, NOW() - INTERVAL 4704 HOUR),
(2, 107.64, 106.13, NOW() - INTERVAL 4704 HOUR, NOW() - INTERVAL 4536 HOUR),
(2, 107.69, 106.18, NOW() - INTERVAL 4536 HOUR, NOW() - INTERVAL 4368 HOUR),
(2, 108.31, 106.79, NOW() - INTERVAL 4368 HOUR, NOW() - INTERVAL 4200 HOUR),
(2, 108.54, 107.02, NOW() - INTERVAL 4200 HOUR, NOW() - INTERVAL 4032 HOUR),
(2, 108.98, 107.45, NOW() - INTERVAL 4032 HOUR, NOW() - INTERVAL 3864 HOUR),
(2, 109.58, 108.05, NOW() - INTERVAL 3864 HOUR, NOW() - INTERVAL 3696 HOUR),
(2, 109.62, 108.09, NOW() - INTERVAL 3696 HOUR, NOW() - INTERVAL 3528 HOUR),
(2, 109.74, 108.20, NOW() - INTERVAL 3528 HOUR, NOW() - INTERVAL 3360 HOUR),
(2, 110.10, 108.56, NOW() - INTERVAL 3360 HOUR, NOW() - INTERVAL 3192 HOUR),
(2, 110.43, 108.88, NOW() - INTERVAL 3192 HOUR, NOW() - INTERVAL 3024 HOUR),
(2, 110.15, 108.61, NOW() - INTERVAL 3024 HOUR, NOW() - INTERVAL 2856 HOUR),
(2, 111.17, 109.61, NOW() - INTERVAL 2856 HOUR, NOW() - INTERVAL 2688 HOUR),
(2, 111.34, 109.78, NOW() - INTERVAL 2688 HOUR, NOW() - INTERVAL 2520 HOUR),
(2, 111.70, 110.14, NOW() - INTERVAL 2520 HOUR, NOW() - INTERVAL 2352 HOUR),
(2, 111.91, 110.34, NOW() - INTERVAL 2352 HOUR, NOW() - INTERVAL 2184 HOUR),
(2, 111.82, 110.26, NOW() - INTERVAL 2184 HOUR, NOW() - INTERVAL 2016 HOUR),
(2, 112.11, 110.54, NOW() - INTERVAL 2016 HOUR, NOW() - INTERVAL 1848 HOUR),
(2, 112.12, 110.55, NOW() - INTERVAL 1848 HOUR, NOW() - INTERVAL 1680 HOUR),
(2, 112.87, 111.29, NOW() - INTERVAL 1680 HOUR, NOW() - INTERVAL 1512 HOUR),
(2, 112.63, 111.05, NOW() - INTERVAL 1512 HOUR, NOW() - INTERVAL 1344 HOUR),
(2, 112.92, 111.34, NOW() - INTERVAL 1344 HOUR, NOW() - INTERVAL 1176 HOUR),
(2, 113.33, 111.74, NOW() - INTERVAL 1176 HOUR, NOW() - INTERVAL 1008 HOUR),
(2, 113.56, 111.97, NOW() - INTERVAL 1008 HOUR, NOW() - INTERVAL 840 HOUR),
(2, 114.01, 112.41, NOW() - INTERVAL 840 HOUR, NOW() - INTERVAL 720 HOUR),
(2, 114.35, 112.75, NOW() - INTERVAL 720 HOUR, NOW() - INTERVAL 696 HOUR),
(2, 114.03, 112.43, NOW() - INTERVAL 696 HOUR, NOW() - INTERVAL 672 HOUR),
(2, 114.08, 112.48, NOW() - INTERVAL 672 HOUR, NOW() - INTERVAL 648 HOUR),
(2, 114.30, 112.70, NOW() - INTERVAL 648 HOUR, NOW() - INTERVAL 624 HOUR),
(2, 114.35, 112.75, NOW() - INTERVAL 624 HOUR, NOW() - INTERVAL 600 HOUR),
(2, 114.68, 113.08, NOW() - INTERVAL 600 HOUR, NOW() - INTERVAL 576 HOUR),
(2, 114.46, 112.86, NOW() - INTERVAL 576 HOUR, NOW() - INTERVAL 552 HOUR),
(2, 115.33, 113.72, NOW() - INTERVAL 552 HOUR, NOW() - INTERVAL 528 HOUR),
(2, 115.18, 113.57, NOW() - INTERVAL 528 HOUR, NOW() - INTERVAL 504 HOUR),
(2, 114.84, 113.23, NOW() - INTERVAL 504 HOUR, NOW() - INTERVAL 480 HOUR),
(2, 115.02, 113.41, NOW() - INTERVAL 480 HOUR, NOW() - INTERVAL 456 HOUR),
(2, 115.20, 113.59, NOW() - INTERVAL 456 HOUR, NOW() - INTERVAL 432 HOUR),
(2, 115.31, 113.70, NOW() - INTERVAL 432 HOUR, NOW() - INTERVAL 408 HOUR),
(2, 115.17, 113.56, NOW() - INTERVAL 408 HOUR, NOW() - INTERVAL 384 HOUR),
(2, 115.94, 114.32, NOW() - INTERVAL 384 HOUR, NOW() - INTERVAL 360 HOUR),
(2, 116.16, 114.53, NOW() - INTERVAL 360 HOUR, NOW() - INTERVAL 336 HOUR),
(2, 115.76, 114.14, NOW() - INTERVAL 336 HOUR, NOW() - INTERVAL 312 HOUR),
(2, 115.87, 114.25, NOW() - INTERVAL 312 HOUR, NOW() - INTERVAL 288 HOUR),
(2, 115.59, 113.97, NOW() - INTERVAL 288 HOUR, NOW() - INTERVAL 264 HOUR),
(2, 115.70, 114.08, NOW() - INTERVAL 264 HOUR, NOW() - INTERVAL 240 HOUR),
(2, 116.01, 114.39, NOW() - INTERVAL 240 HOUR, NOW() - INTERVAL 216 HOUR),
(2, 116.03, 114.41, NOW() - INTERVAL 216 HOUR, NOW() - INTERVAL 192 HOUR),
(2, 116.64, 115.01, NOW() - INTERVAL 192 HOUR, NOW() - INTERVAL 168 HOUR),
(2, 116.11, 114.49, NOW() - INTERVAL 168 HOUR, NOW() - INTERVAL 144 HOUR),
(2, 116.08, 114.46, NOW() - INTERVAL 144 HOUR, NOW() - INTERVAL 120 HOUR),
(2, 117.03, 115.39, NOW() - INTERVAL 120 HOUR, NOW() - INTERVAL 96 HOUR),
(2, 116.73, 115.10, NOW() - INTERVAL 96 HOUR, NOW() - INTERVAL 72 HOUR),
(2, 116.46, 114.83, NOW() - INTERVAL 72 HOUR, NOW() - INTERVAL 48 HOUR),
(2, 116.92, 115.28, NOW() - INTERVAL 48 HOUR, NOW() - INTERVAL 24 HOUR),
(2, 116.98, 115.34, NOW() - INTERVAL 24 HOUR, NOW() - INTERVAL 21 HOUR),
(2, 116.92, 115.28, NOW() - INTERVAL 21 HOUR, NOW() - INTERVAL 18 HOUR),
(2, 117.23, 115.59, NOW() - INTERVAL 18 HOUR, NOW() - INTERVAL 15 HOUR),
(2, 117.52, 115.88, NOW() - INTERVAL 15 HOUR, NOW() - INTERVAL 12 HOUR),
(2, 117.59, 115.94, NOW() - INTERVAL 12 HOUR, NOW() - INTERVAL 9 HOUR),
(2, 117.65, 116.00, NOW() - INTERVAL 9 HOUR, NOW() - INTERVAL 6 HOUR),
(2, 117.61, 115.96, NOW() - INTERVAL 6 HOUR, NOW() - INTERVAL 3 HOUR),
(2, 117.77, 116.12, NOW() - INTERVAL 3 HOUR, NOW() - INTERVAL 1 HOUR),
(2, 117.90, 116.25, NOW() - INTERVAL 1 HOUR, NULL),
(3, 83.89, 82.70, NOW() - INTERVAL 8736 HOUR, NOW() - INTERVAL 8568 HOUR),
(3, 83.87, 82.68, NOW() - INTERVAL 8568 HOUR, NOW() - INTERVAL 8400 HOUR),
(3, 84.48, 83.28, NOW() - INTERVAL 8400 HOUR, NOW() - INTERVAL 8232 HOUR),
(3, 84.52, 83.32, NOW() - INTERVAL 8232 HOUR, NOW() - INTERVAL 8064 HOUR),
(3, 84.90, 83.69, NOW() - INTERVAL 8064 HOUR, NOW() - INTERVAL 7896 HOUR),
(3, 84.80, 83.60, NOW() - INTERVAL 7896 HOUR, NOW() - INTERVAL 7728 HOUR),
(3, 84.93, 83.72, NOW() - INTERVAL 7728 HOUR, NOW() - INTERVAL 7560 HOUR),
(3, 85.54, 84.33, NOW() - INTERVAL 7560 HOUR, NOW() - INTERVAL 7392 HOUR),
(3, 85.87, 84.65, NOW() - INTERVAL 7392 HOUR, NOW() - INTERVAL 7224 HOUR),
(3, 85.99, 84.77, NOW() - INTERVAL 7224 HOUR, NOW() - INTERVAL 7056 HOUR),
(3, 86.16, 84.94, NOW() - INTERVAL 7056 HOUR, NOW() - INTERVAL 6888 HOUR),
(3, 86.38, 85.15, NOW() - INTERVAL 6888 HOUR, NOW() - INTERVAL 6720 HOUR),
(3, 86.54, 85.31, NOW() - INTERVAL 6720 HOUR, NOW() - INTERVAL 6552 HOUR),
(3, 86.39, 85.16, NOW() - INTERVAL 6552 HOUR, NOW() - INTERVAL 6384 HOUR),
(3, 86.80, 85.57, NOW() - INTERVAL 6384 HOUR, NOW() - INTERVAL 6216 HOUR),
(3, 86.90, 85.67, NOW() - INTERVAL 6216 HOUR, NOW() - INTERVAL 6048 HOUR),
(3, 86.89, 85.66, NOW() - INTERVAL 6048 HOUR, NOW() - INTERVAL 5880 HOUR),
(3, 87.10, 85.86, NOW() - INTERVAL 5880 HOUR, NOW() - INTERVAL 5712 HOUR),
(3, 87.49, 86.25, NOW() - INTERVAL 5712 HOUR, NOW() - INTERVAL 5544 HOUR),
(3, 87.69, 86.44, NOW() - INTERVAL 5544 HOUR, NOW() - INTERVAL 5376 HOUR),
(3, 88.20, 86.95, NOW() - INTERVAL 5376 HOUR, NOW() - INTERVAL 5208 HOUR),
(3, 88.61, 87.35, NOW() - INTERVAL 5208 HOUR, NOW() - INTERVAL 5040 HOUR),
(3, 88.46, 87.20, NOW() - INTERVAL 5040 HOUR, NOW() - INTERVAL 4872 HOUR),
(3, 89.02, 87.76, NOW() - INTERVAL 4872 HOUR, NOW() - INTERVAL 4704 HOUR),
(3, 89.28, 88.01, NOW() - INTERVAL 4704 HOUR, NOW() - INTERVAL 4536 HOUR),
(3, 89.47, 88.20, NOW() - INTERVAL 4536 HOUR, NOW() - INTERVAL 4368 HOUR),
(3, 89.27, 88.00, NOW() - INTERVAL 4368 HOUR, NOW() - INTERVAL 4200 HOUR),
(3, 89.38, 88.11, NOW() - INTERVAL 4200 HOUR, NOW() - INTERVAL 4032 HOUR),
(3, 89.60, 88.33, NOW() - INTERVAL 4032 HOUR, NOW() - INTERVAL 3864 HOUR),
(3, 89.80, 88.52, NOW() - INTERVAL 3864 HOUR, NOW() - INTERVAL 3696 HOUR),
(3, 90.02, 88.74, NOW() - INTERVAL 3696 HOUR, NOW() - INTERVAL 3528 HOUR),
(3, 90.55, 89.26, NOW() - INTERVAL 3528 HOUR, NOW() - INTERVAL 3360 HOUR),
(3, 90.97, 89.68, NOW() - INTERVAL 3360 HOUR, NOW() - INTERVAL 3192 HOUR),
(3, 91.14, 89.85, NOW() - INTERVAL 3192 HOUR, NOW() - INTERVAL 3024 HOUR),
(3, 91.10, 89.81, NOW() - INTERVAL 3024 HOUR, NOW() - INTERVAL 2856 HOUR),
(3, 91.45, 90.15, NOW() - INTERVAL 2856 HOUR, NOW() - INTERVAL 2688 HOUR),
(3, 91.78, 90.48, NOW() - INTERVAL 2688 HOUR, NOW() - INTERVAL 2520 HOUR),
(3, 91.48, 90.18, NOW() - INTERVAL 2520 HOUR, NOW() - INTERVAL 2352 HOUR),
(3, 92.13, 90.82, NOW() - INTERVAL 2352 HOUR, NOW() - INTERVAL 2184 HOUR),
(3, 92.54, 91.23, NOW() - INTERVAL 2184 HOUR, NOW() - INTERVAL 2016 HOUR),
(3, 92.67, 91.35, NOW() - INTERVAL 2016 HOUR, NOW() - INTERVAL 1848 HOUR),
(3, 92.87, 91.55, NOW() - INTERVAL 1848 HOUR, NOW() - INTERVAL 1680 HOUR),
(3, 92.89, 91.57, NOW() - INTERVAL 1680 HOUR, NOW() - INTERVAL 1512 HOUR),
(3, 92.90, 91.58, NOW() - INTERVAL 1512 HOUR, NOW() - INTERVAL 1344 HOUR),
(3, 93.58, 92.25, NOW() - INTERVAL 1344 HOUR, NOW() - INTERVAL 1176 HOUR),
(3, 93.46, 92.13, NOW() - INTERVAL 1176 HOUR, NOW() - INTERVAL 1008 HOUR),
(3, 94.04, 92.70, NOW() - INTERVAL 1008 HOUR, NOW() - INTERVAL 840 HOUR),
(3, 94.40, 93.06, NOW() - INTERVAL 840 HOUR, NOW() - INTERVAL 720 HOUR),
(3, 94.21, 92.87, NOW() - INTERVAL 720 HOUR, NOW() - INTERVAL 696 HOUR),
(3, 94.21, 92.87, NOW() - INTERVAL 696 HOUR, NOW() - INTERVAL 672 HOUR),
(3, 94.30, 92.96, NOW() - INTERVAL 672 HOUR, NOW() - INTERVAL 648 HOUR),
(3, 94.79, 93.44, NOW() - INTERVAL 648 HOUR, NOW() - INTERVAL 624 HOUR),
(3, 94.70, 93.36, NOW() - INTERVAL 624 HOUR, NOW() - INTERVAL 600 HOUR),
(3, 94.36, 93.02, NOW() - INTERVAL 600 HOUR, NOW() - INTERVAL 576 HOUR),
(3, 94.41, 93.07, NOW() - INTERVAL 576 HOUR, NOW() - INTERVAL 552 HOUR),
(3, 94.51, 93.17, NOW() - INTERVAL 552 HOUR, NOW() - INTERVAL 528 HOUR),
(3, 95.17, 93.82, NOW() - INTERVAL 528 HOUR, NOW() - INTERVAL 504 HOUR),
(3, 95.17, 93.82, NOW() - INTERVAL 504 HOUR, NOW() - INTERVAL 480 HOUR),
(3, 94.75, 93.40, NOW() - INTERVAL 480 HOUR, NOW() - INTERVAL 456 HOUR),
(3, 95.35, 94.00, NOW() - INTERVAL 456 HOUR, NOW() - INTERVAL 432 HOUR),
(3, 95.55, 94.19, NOW() - INTERVAL 432 HOUR, NOW() - INTERVAL 408 HOUR),
(3, 95.39, 94.04, NOW() - INTERVAL 408 HOUR, NOW() - INTERVAL 384 HOUR),
(3, 95.23, 93.88, NOW() - INTERVAL 384 HOUR, NOW() - INTERVAL 360 HOUR),
(3, 95.47, 94.11, NOW() - INTERVAL 360 HOUR, NOW() - INTERVAL 336 HOUR),
(3, 95.23, 93.88, NOW() - INTERVAL 336 HOUR, NOW() - INTERVAL 312 HOUR),
(3, 95.22, 93.87, NOW() - INTERVAL 312 HOUR, NOW() - INTERVAL 288 HOUR),
(3, 96.04, 94.68, NOW() - INTERVAL 288 HOUR, NOW() - INTERVAL 264 HOUR),
(3, 95.87, 94.51, NOW() - INTERVAL 264 HOUR, NOW() - INTERVAL 240 HOUR),
(3, 95.86, 94.50, NOW() - INTERVAL 240 HOUR, NOW() - INTERVAL 216 HOUR),
(3, 96.26, 94.89, NOW() - INTERVAL 216 HOUR, NOW() - INTERVAL 192 HOUR),
(3, 95.96, 94.60, NOW() - INTERVAL 192 HOUR, NOW() - INTERVAL 168 HOUR),
(3, 96.38, 95.01, NOW() - INTERVAL 168 HOUR, NOW() - INTERVAL 144 HOUR),
(3, 96.42, 95.05, NOW() - INTERVAL 144 HOUR, NOW() - INTERVAL 120 HOUR),
(3, 96.03, 94.67, NOW() - INTERVAL 120 HOUR, NOW() - INTERVAL 96 HOUR),
(3, 96.15, 94.78, NOW() - INTERVAL 96 HOUR, NOW() - INTERVAL 72 HOUR),
(3, 96.26, 94.89, NOW() - INTERVAL 72 HOUR, NOW() - INTERVAL 48 HOUR),
(3, 96.30, 94.93, NOW() - INTERVAL 48 HOUR, NOW() - INTERVAL 24 HOUR),
(3, 96.59, 95.22, NOW() - INTERVAL 24 HOUR, NOW() - INTERVAL 21 HOUR),
(3, 96.60, 95.23, NOW() - INTERVAL 21 HOUR, NOW() - INTERVAL 18 HOUR),
(3, 96.48, 95.11, NOW() - INTERVAL 18 HOUR, NOW() - INTERVAL 15 HOUR),
(3, 96.52, 95.15, NOW() - INTERVAL 15 HOUR, NOW() - INTERVAL 12 HOUR),
(3, 96.41, 95.04, NOW() - INTERVAL 12 HOUR, NOW() - INTERVAL 9 HOUR),
(3, 96.64, 95.27, NOW() - INTERVAL 9 HOUR, NOW() - INTERVAL 6 HOUR),
(3, 96.45, 95.08, NOW() - INTERVAL 6 HOUR, NOW() - INTERVAL 3 HOUR),
(3, 96.47, 95.10, NOW() - INTERVAL 3 HOUR, NOW() - INTERVAL 1 HOUR),
(3, 96.47, 95.10, NOW() - INTERVAL 1 HOUR, NULL),
(4, 3419.36, 3373.68, NOW() - INTERVAL 8736 HOUR, NOW() - INTERVAL 8568 HOUR),
(4, 3430.40, 3384.57, NOW() - INTERVAL 8568 HOUR, NOW() - INTERVAL 8400 HOUR),
(4, 3448.01, 3401.94, NOW() - INTERVAL 8400 HOUR, NOW() - INTERVAL 8232 HOUR),
(4, 3443.51, 3397.50, NOW() - INTERVAL 8232 HOUR, NOW() - INTERVAL 8064 HOUR),
(4, 3466.06, 3419.75, NOW() - INTERVAL 8064 HOUR, NOW() - INTERVAL 7896 HOUR),
(4, 3463.41, 3417.14, NOW() - INTERVAL 7896 HOUR, NOW() - INTERVAL 7728 HOUR),
(4, 3473.11, 3426.71, NOW() - INTERVAL 7728 HOUR, NOW() - INTERVAL 7560 HOUR),
(4, 3481.78, 3435.26, NOW() - INTERVAL 7560 HOUR, NOW() - INTERVAL 7392 HOUR),
(4, 3476.60, 3430.15, NOW() - INTERVAL 7392 HOUR, NOW() - INTERVAL 7224 HOUR),
(4, 3497.30, 3450.57, NOW() - INTERVAL 7224 HOUR, NOW() - INTERVAL 7056 HOUR),
(4, 3499.04, 3452.29, NOW() - INTERVAL 7056 HOUR, NOW() - INTERVAL 6888 HOUR),
(4, 3502.96, 3456.16, NOW() - INTERVAL 6888 HOUR, NOW() - INTERVAL 6720 HOUR),
(4, 3534.36, 3487.14, NOW() - INTERVAL 6720 HOUR, NOW() - INTERVAL 6552 HOUR),
(4, 3525.68, 3478.58, NOW() - INTERVAL 6552 HOUR, NOW() - INTERVAL 6384 HOUR),
(4, 3543.25, 3495.91, NOW() - INTERVAL 6384 HOUR, NOW() - INTERVAL 6216 HOUR),
(4, 3559.48, 3511.92, NOW() - INTERVAL 6216 HOUR, NOW() - INTERVAL 6048 HOUR),
(4, 3563.78, 3516.17, NOW() - INTERVAL 6048 HOUR, NOW() - INTERVAL 5880 HOUR),
(4, 3566.32, 3518.67, NOW() - INTERVAL 5880 HOUR, NOW() - INTERVAL 5712 HOUR),
(4, 3580.97, 3533.13, NOW() - INTERVAL 5712 HOUR, NOW() - INTERVAL 5544 HOUR),
(4, 3591.20, 3543.22, NOW() - INTERVAL 5544 HOUR, NOW() - INTERVAL 5376 HOUR),
(4, 3606.98, 3558.79, NOW() - INTERVAL 5376 HOUR, NOW() - INTERVAL 5208 HOUR),
(4, 3596.65, 3548.60, NOW() - INTERVAL 5208 HOUR, NOW() - INTERVAL 5040 HOUR),
(4, 3619.00, 3570.65, NOW() - INTERVAL 5040 HOUR, NOW() - INTERVAL 4872 HOUR),
(4, 3619.22, 3570.87, NOW() - INTERVAL 4872 HOUR, NOW() - INTERVAL 4704 HOUR),
(4, 3629.31, 3580.82, NOW() - INTERVAL 4704 HOUR, NOW() - INTERVAL 4536 HOUR),
(4, 3653.05, 3604.24, NOW() - INTERVAL 4536 HOUR, NOW() - INTERVAL 4368 HOUR),
(4, 3654.67, 3605.84, NOW() - INTERVAL 4368 HOUR, NOW() - INTERVAL 4200 HOUR),
(4, 3665.61, 3616.64, NOW() - INTERVAL 4200 HOUR, NOW() - INTERVAL 4032 HOUR),
(4, 3680.83, 3631.65, NOW() - INTERVAL 4032 HOUR, NOW() - INTERVAL 3864 HOUR),
(4, 3694.74, 3645.38, NOW() - INTERVAL 3864 HOUR, NOW() - INTERVAL 3696 HOUR),
(4, 3690.34, 3641.04, NOW() - INTERVAL 3696 HOUR, NOW() - INTERVAL 3528 HOUR),
(4, 3704.81, 3655.31, NOW() - INTERVAL 3528 HOUR, NOW() - INTERVAL 3360 HOUR),
(4, 3711.12, 3661.54, NOW() - INTERVAL 3360 HOUR, NOW() - INTERVAL 3192 HOUR),
(4, 3720.82, 3671.11, NOW() - INTERVAL 3192 HOUR, NOW() - INTERVAL 3024 HOUR),
(4, 3735.73, 3685.82, NOW() - INTERVAL 3024 HOUR, NOW() - INTERVAL 2856 HOUR),
(4, 3738.11, 3688.17, NOW() - INTERVAL 2856 HOUR, NOW() - INTERVAL 2688 HOUR),
(4, 3750.11, 3700.01, NOW() - INTERVAL 2688 HOUR, NOW() - INTERVAL 2520 HOUR),
(4, 3758.05, 3707.84, NOW() - INTERVAL 2520 HOUR, NOW() - INTERVAL 2352 HOUR),
(4, 3781.64, 3731.12, NOW() - INTERVAL 2352 HOUR, NOW() - INTERVAL 2184 HOUR),
(4, 3784.00, 3733.44, NOW() - INTERVAL 2184 HOUR, NOW() - INTERVAL 2016 HOUR),
(4, 3799.07, 3748.31, NOW() - INTERVAL 2016 HOUR, NOW() - INTERVAL 1848 HOUR),
(4, 3810.79, 3759.88, NOW() - INTERVAL 1848 HOUR, NOW() - INTERVAL 1680 HOUR),
(4, 3799.76, 3748.99, NOW() - INTERVAL 1680 HOUR, NOW() - INTERVAL 1512 HOUR),
(4, 3818.65, 3767.63, NOW() - INTERVAL 1512 HOUR, NOW() - INTERVAL 1344 HOUR),
(4, 3840.17, 3788.86, NOW() - INTERVAL 1344 HOUR, NOW() - INTERVAL 1176 HOUR),
(4, 3846.84, 3795.44, NOW() - INTERVAL 1176 HOUR, NOW() - INTERVAL 1008 HOUR),
(4, 3835.06, 3783.82, NOW() - INTERVAL 1008 HOUR, NOW() - INTERVAL 840 HOUR),
(4, 3844.40, 3793.04, NOW() - INTERVAL 840 HOUR, NOW() - INTERVAL 720 HOUR),
(4, 3863.12, 3811.51, NOW() - INTERVAL 720 HOUR, NOW() - INTERVAL 696 HOUR),
(4, 3864.88, 3813.24, NOW() - INTERVAL 696 HOUR, NOW() - INTERVAL 672 HOUR),
(4, 3856.99, 3805.46, NOW() - INTERVAL 672 HOUR, NOW() - INTERVAL 648 HOUR),
(4, 3865.74, 3814.09, NOW() - INTERVAL 648 HOUR, NOW() - INTERVAL 624 HOUR),
(4, 3864.09, 3812.46, NOW() - INTERVAL 624 HOUR, NOW() - INTERVAL 600 HOUR),
(4, 3886.15, 3834.23, NOW() - INTERVAL 600 HOUR, NOW() - INTERVAL 576 HOUR),
(4, 3893.28, 3841.26, NOW() - INTERVAL 576 HOUR, NOW() - INTERVAL 552 HOUR),
(4, 3900.37, 3848.26, NOW() - INTERVAL 552 HOUR, NOW() - INTERVAL 528 HOUR),
(4, 3880.83, 3828.98, NOW() - INTERVAL 528 HOUR, NOW() - INTERVAL 504 HOUR),
(4, 3901.90, 3849.77, NOW() - INTERVAL 504 HOUR, NOW() - INTERVAL 480 HOUR),
(4, 3903.74, 3851.58, NOW() - INTERVAL 480 HOUR, NOW() - INTERVAL 456 HOUR),
(4, 3891.18, 3839.19, NOW() - INTERVAL 456 HOUR, NOW() - INTERVAL 432 HOUR),
(4, 3917.87, 3865.53, NOW() - INTERVAL 432 HOUR, NOW() - INTERVAL 408 HOUR),
(4, 3924.11, 3871.68, NOW() - INTERVAL 408 HOUR, NOW() - INTERVAL 384 HOUR),
(4, 3904.30, 3852.14, NOW() - INTERVAL 384 HOUR, NOW() - INTERVAL 360 HOUR),
(4, 3930.85, 3878.33, NOW() - INTERVAL 360 HOUR, NOW() - INTERVAL 336 HOUR),
(4, 3917.08, 3864.75, NOW() - INTERVAL 336 HOUR, NOW() - INTERVAL 312 HOUR),
(4, 3923.47, 3871.05, NOW() - INTERVAL 312 HOUR, NOW() - INTERVAL 288 HOUR),
(4, 3942.86, 3890.18, NOW() - INTERVAL 288 HOUR, NOW() - INTERVAL 264 HOUR),
(4, 3941.53, 3888.87, NOW() - INTERVAL 264 HOUR, NOW() - INTERVAL 240 HOUR),
(4, 3924.03, 3871.60, NOW() - INTERVAL 240 HOUR, NOW() - INTERVAL 216 HOUR),
(4, 3936.14, 3883.55, NOW() - INTERVAL 216 HOUR, NOW() - INTERVAL 192 HOUR),
(4, 3942.41, 3889.74, NOW() - INTERVAL 192 HOUR, NOW() - INTERVAL 168 HOUR),
(4, 3940.46, 3887.81, NOW() - INTERVAL 168 HOUR, NOW() - INTERVAL 144 HOUR),
(4, 3939.55, 3886.92, NOW() - INTERVAL 144 HOUR, NOW() - INTERVAL 120 HOUR),
(4, 3947.05, 3894.32, NOW() - INTERVAL 120 HOUR, NOW() - INTERVAL 96 HOUR),
(4, 3963.45, 3910.50, NOW() - INTERVAL 96 HOUR, NOW() - INTERVAL 72 HOUR),
(4, 3944.83, 3892.13, NOW() - INTERVAL 72 HOUR, NOW() - INTERVAL 48 HOUR),
(4, 3965.40, 3912.42, NOW() - INTERVAL 48 HOUR, NOW() - INTERVAL 24 HOUR),
(4, 3967.32, 3914.32, NOW() - INTERVAL 24 HOUR, NOW() - INTERVAL 21 HOUR),
(4, 3970.90, 3917.85, NOW() - INTERVAL 21 HOUR, NOW() - INTERVAL 18 HOUR),
(4, 3969.86, 3916.82, NOW() - INTERVAL 18 HOUR, NOW() - INTERVAL 15 HOUR),
(4, 3978.19, 3925.04, NOW() - INTERVAL 15 HOUR, NOW() - INTERVAL 12 HOUR),
(4, 3986.26, 3933.00, NOW() - INTERVAL 12 HOUR, NOW() - INTERVAL 9 HOUR),
(4, 3989.18, 3935.88, NOW() - INTERVAL 9 HOUR, NOW() - INTERVAL 6 HOUR),
(4, 3987.81, 3934.53, NOW() - INTERVAL 6 HOUR, NOW() - INTERVAL 3 HOUR),
(4, 4003.95, 3950.46, NOW() - INTERVAL 3 HOUR, NOW() - INTERVAL 1 HOUR),
(4, 4000.65, 3947.20, NOW() - INTERVAL 1 HOUR, NULL),
(5, 128410.00, 126880.00, NOW() - INTERVAL 1 HOUR, NULL);

-- Demo customer (prototype only): aung@crossx.test / Aung@1234
-- Matches the "Your gold portfolio" screen: 37.4210 g across 3 assets, $1,250.00 cash.
INSERT INTO users (first_name, last_name, email, phone, password, date_of_birth, address, role, last_login) VALUES
('Aung', 'Min', 'aung@crossx.test', '09 123 456 789',
 '$2y$10$LsQrDBX3Va/mCBbFNjhyn.fBNp0R8fRt40VKp9hvGE3ddAStwEvwm',
 '1999-05-14', 'No. 12, 78th Street, Mandalay', 'customer', NOW() - INTERVAL 2 DAY);

SET @aung = LAST_INSERT_ID();

INSERT INTO user_wallets (user_id, wallet_number, cash_balance) VALUES
(@aung, 'CXW3F9A21C07B4E', 1250.00);

-- Each holding comes from a completed, admin-verified buy order paid from cash balance
INSERT INTO orders (user_id, gold_id, order_type, quantity, price_per_unit, fee_amount, total_amount, order_status, created_at, completed_at)
VALUES (@aung, 1, 'buy', 25.4210, 121.80, 15.48, 3111.76, 'completed', NOW() - INTERVAL 120 DAY, NOW() - INTERVAL 120 DAY + INTERVAL 2 HOUR);
INSERT INTO transactions (order_id, transaction_type, quantity, price_per_unit, total_amount, transaction_status, transaction_date)
VALUES (LAST_INSERT_ID(), 'buy', 25.4210, 121.80, 3111.76, 'verified', NOW() - INTERVAL 120 DAY + INTERVAL 2 HOUR);
INSERT INTO payments (transaction_id, payment_method, amount, payment_status, payment_reference, payment_date)
VALUES (LAST_INSERT_ID(), 'cash_balance', 3111.76, 'completed', 'PAY-DEMO-0001', NOW() - INTERVAL 120 DAY + INTERVAL 2 HOUR);

INSERT INTO orders (user_id, gold_id, order_type, quantity, price_per_unit, fee_amount, total_amount, order_status, created_at, completed_at)
VALUES (@aung, 2, 'buy', 9.8000, 113.40, 5.56, 1116.88, 'completed', NOW() - INTERVAL 75 DAY, NOW() - INTERVAL 75 DAY + INTERVAL 2 HOUR);
INSERT INTO transactions (order_id, transaction_type, quantity, price_per_unit, total_amount, transaction_status, transaction_date)
VALUES (LAST_INSERT_ID(), 'buy', 9.8000, 113.40, 1116.88, 'verified', NOW() - INTERVAL 75 DAY + INTERVAL 2 HOUR);
INSERT INTO payments (transaction_id, payment_method, amount, payment_status, payment_reference, payment_date)
VALUES (LAST_INSERT_ID(), 'cash_balance', 1116.88, 'completed', 'PAY-DEMO-0002', NOW() - INTERVAL 75 DAY + INTERVAL 2 HOUR);

INSERT INTO orders (user_id, gold_id, order_type, quantity, price_per_unit, fee_amount, total_amount, order_status, created_at, completed_at)
VALUES (@aung, 3, 'buy', 2.2000, 93.10, 1.02, 205.84, 'completed', NOW() - INTERVAL 40 DAY, NOW() - INTERVAL 40 DAY + INTERVAL 2 HOUR);
INSERT INTO transactions (order_id, transaction_type, quantity, price_per_unit, total_amount, transaction_status, transaction_date)
VALUES (LAST_INSERT_ID(), 'buy', 2.2000, 93.10, 205.84, 'verified', NOW() - INTERVAL 40 DAY + INTERVAL 2 HOUR);
INSERT INTO payments (transaction_id, payment_method, amount, payment_status, payment_reference, payment_date)
VALUES (LAST_INSERT_ID(), 'cash_balance', 205.84, 'completed', 'PAY-DEMO-0003', NOW() - INTERVAL 40 DAY + INTERVAL 2 HOUR);

INSERT INTO gold_holdings (user_id, gold_id, quantity, average_buy_price, current_value) VALUES
(@aung, 1, 25.4210, 121.80, 0.00),
(@aung, 2, 9.8000, 113.40, 0.00),
(@aung, 3, 2.2000, 93.10, 0.00);

-- current_value = quantity x current sell price (the dashboard recalculates it live)
UPDATE gold_holdings h
JOIN gold_prices p ON p.gold_id = h.gold_id AND p.effective_to IS NULL
SET h.current_value = ROUND(h.quantity * p.sell_price, 2)
WHERE h.user_id = @aung;

-- One order still waiting for admin verification (shows the red dot on the bell)
INSERT INTO orders (user_id, gold_id, order_type, quantity, price_per_unit, fee_amount, total_amount, order_status, created_at)
VALUES (@aung, 1, 'buy', 2.5000, 128.62, 1.61, 323.16, 'pending', NOW() - INTERVAL 20 MINUTE);

INSERT INTO watchlists (user_id, gold_id) VALUES (@aung, 1), (@aung, 4);
