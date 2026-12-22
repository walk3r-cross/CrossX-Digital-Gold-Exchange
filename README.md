# CrossX Digital Gold Exchange: database, register, login and customer dashboard

This part of the project contains the full database, the Register and Login
features (sequence diagrams SD-01 and SD-02) and the customer dashboard that
opens after a customer logs in. The design follows the UI prototype in the
project presentation (slides 17 and 18) and uses the CrossX logo from the slides.

CrossX does **not** use blockchain. Trades are stored and verified in MySQL only.

## Folder structure

```
crossx/
├── config/
│   └── database.php               MySQLi connection ($conn)
├── database/
│   └── schema.sql                 9 tables + demo data
├── functions/
│   ├── helpers.php                session, flash messages, CSRF, e(), redirects, number formatting
│   ├── auth_functions.php         register_user(), login_user(), wallet number, account lock,
│   │                              require_customer(), end_user_session()
│   ├── market_functions.php       current gold prices, 24-hour change, price history for the chart
│   └── portfolio_functions.php    holdings, portfolio totals, allocation, recent orders
├── src/
│   ├── partials/
│   │   ├── head.php               shared <head> (title, favicon, CSS)
│   │   ├── auth_layout_top.php    top bar + hero text for login and register
│   │   └── auth_layout_bottom.php live price strip + footer for login and register
│   ├── auth/
│   │   ├── register.php           Register page (SD-01)
│   │   ├── login.php              Login page (SD-02)
│   │   └── logout.php             Log out (POST only, with CSRF token)
│   └── user/
│       ├── partials/
│       │   └── sidebar.php        left menu used by every customer page
│       └── dashboard.php          "Your gold portfolio" page shown after login
├── assets/
│   ├── css/
│   │   ├── input.css              Tailwind source (edit this)
│   │   └── app.css                Built CSS used by the pages (do not edit by hand)
│   ├── fonts/                     Inter and JetBrains Mono (work offline)
│   └── images/
│       ├── logo.png               CrossX logo from the presentation
│       └── favicon.png            browser tab icon
└── tailwind.config.js             Tailwind colours and settings
```

## How to run it (XAMPP)

1. Copy the `crossx` folder into `htdocs`.
2. Start Apache and MySQL.
3. phpMyAdmin → Import → `database/schema.sql` → Go.
   (Importing again deletes and recreates the whole `crossx` database.)
4. Check the settings at the top of `config/database.php`
   (XAMPP: root / empty password / port 3306; MAMP: root / root / port 8889).
5. Open `http://localhost/crossx/src/auth/login.php`

### Demo accounts

| Role     | Email              | Password    | What you see after login |
|----------|--------------------|-------------|--------------------------|
| Customer | aung@crossx.test   | Aung@1234   | Dashboard with 3 holdings, $1,250 cash and one pending order |
| Admin    | admin@crossx.test  | Admin@1234  | `src/admin/dashboard.php` (not built yet, so "Not Found") |

A customer you register yourself sees the same dashboard with empty holdings.

All prices and the price history are **demo values**, not real market prices.
The price history dates are worked out from the moment you import `schema.sql`,
so the chart always has data for the last day, week, month and year.

## What the dashboard shows

| Part of the page   | Where the data comes from |
|--------------------|---------------------------|
| Portfolio value    | each holding's quantity x current **sell** price (what the customer would get if they sold now) |
| "today" change     | current sell price compared with the sell price 24 hours ago |
| Gold held          | all holdings added up in grams (1 troy ounce = 31.1034768 g, 1 kg = 1000 g) |
| Unrealised P/L     | portfolio value minus the amount paid (quantity x average buy price) |
| Cash balance       | `user_wallets.cash_balance` |
| Price chart        | `gold_prices` history for XAU-24 (buy price), tabs 1D / 1W / 1M / 1Y |
| Allocation         | each holding's share of the portfolio value |
| Holdings           | `gold_holdings` joined with `gold_assets` and the current price |
| Recent orders      | the customer's last 5 rows in `orders` |
| Red dot on the bell| shown when the customer has orders waiting for admin verification |

The page checks the account status in the database every time it loads, so if an
admin suspends or locks a customer, they are logged out at their next click.

## Pages still to build

The sidebar and buttons already link to these files in `src/user/`. Until they
exist, clicking them shows "Not Found":

- `trade.php` (Buy / Sell)
- `market.php` (Market & watchlist)
- `wallet.php`
- `transactions.php`

Each new customer page can reuse the layout:

```php
require_customer($conn);
$page_title  = 'Wallet';
$active_page = 'wallet';          // highlights the menu item
require __DIR__ . '/../partials/head.php';
// <body> ... require __DIR__ . '/partials/sidebar.php'; ... <main class="... lg:ml-60">
```

## Rebuilding the CSS

`app.css` only contains the Tailwind classes used in the PHP files. After adding new
classes, rebuild it (needs Node.js):

```
npx tailwindcss@3 -i assets/css/input.css -o assets/css/app.css --minify
```
