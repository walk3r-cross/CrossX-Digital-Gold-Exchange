<?php
// Customer dashboard: the first page a customer sees after logging in
// (SD-02 step 6). Matches the "Your gold portfolio" screen in the prototype.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../functions/helpers.php';
require_once __DIR__ . '/../../functions/auth_functions.php';
require_once __DIR__ . '/../../functions/market_functions.php';
require_once __DIR__ . '/../../functions/portfolio_functions.php';

require_customer($conn);   // logged in, role = customer, account still active
$user_id = $_SESSION['user_id'];

// ---------- Data for the page ----------
$me       = get_customer_overview($conn, $user_id);
$holdings = get_holdings($conn, $user_id);
$totals   = portfolio_totals($holdings);
$alloc    = get_allocation($holdings, $totals['value']);
$pending  = count_pending_orders($conn, $user_id);
$orders   = get_recent_orders($conn, $user_id);
$market   = get_market_prices($conn);

// Price chart: XAU-24 by default, range from the 1D / 1W / 1M / 1Y tabs
$ranges = chart_ranges();
$range  = isset($ranges[$_GET['range'] ?? '']) ? $_GET['range'] : '1M';
$chart_asset = $market[0] ?? null;            // first active asset (XAU-24 in the demo data)
foreach ($market as $m) {
    if ($m['gold_code'] === 'XAU-24') {
        $chart_asset = $m;
    }
}

$chart = null;
if ($chart_asset) {
    $series = get_price_series($conn, $chart_asset['gold_id'], $ranges[$range]['days']);
    $chart  = chart_paths($series, 670, 200);
    if ($chart) {
        $chart['change']   = percent_change($series[0]['price'], end($series)['price']);
        $chart['x_labels'] = chart_x_labels($chart['start_time'], $chart['end_time'], $ranges[$range]['days']);
    }
}

$flash = get_flash();
$page_title = 'Your gold portfolio';
$active_page = 'portfolio';
require __DIR__ . '/../partials/head.php';
?>
<body class="min-h-screen">
<?php require __DIR__ . '/partials/sidebar.php'; ?>

<main class="px-5 py-6 sm:px-8 lg:ml-60 lg:py-7">

    <!-- ===== Header ===== -->
    <header class="flex flex-wrap items-center justify-between gap-4">
        <div>
            <p class="text-[15px] text-muted"><?= e(greeting()) ?>, <?= e($me['first_name']) ?></p>
            <h1 class="text-3xl font-bold tracking-tight">Your gold portfolio</h1>
        </div>
        <div class="flex flex-wrap items-center gap-3">
            <a href="transactions.php" class="icon-btn" title="<?= $pending ?> order(s) waiting for admin verification">
                <svg class="h-5 w-5" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9M10.3 21a1.94 1.94 0 0 0 3.4 0"/></svg>
                <?php if ($pending > 0): ?>
                    <span class="absolute right-2.5 top-2.5 h-2 w-2 rounded-full bg-brand"></span>
                    <span class="sr-only"><?= $pending ?> pending orders</span>
                <?php endif; ?>
            </a>
            <a href="trade.php?side=sell" class="btn-ghost btn-sm">Sell gold</a>
            <a href="trade.php?side=buy" class="btn-red btn-sm">Buy gold</a>
            <span class="grid h-11 w-11 place-items-center rounded-full bg-brand-soft text-sm font-semibold text-brand"
                  title="<?= e($me['first_name'] . ' ' . $me['last_name']) ?>"><?= e(initials($me['first_name'], $me['last_name'])) ?></span>
            <!-- On phones the sidebar's Log out button is hidden, so show one here -->
            <form method="post" action="../auth/logout.php" class="lg:hidden">
                <?= csrf_field() ?>
                <button type="submit" class="btn-ghost btn-sm">Log out</button>
            </form>
        </div>
    </header>

    <?php if ($flash): ?>
        <div class="alert alert-<?= e($flash['type']) ?>" role="alert"><?= e($flash['message']) ?></div>
    <?php endif; ?>

    <!-- ===== Four summary cards ===== -->
    <section class="mt-7 grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <div class="card px-5 py-5">
            <div class="stat-label">Portfolio value</div>
            <div class="stat-value text-gold"><?= money($totals['value']) ?></div>
            <div class="mt-2.5 font-mono text-sm <?= $totals['change_today'] < 0 ? 'text-down' : 'text-up' ?>">
                <?= $totals['change_today'] < 0 ? '▼' : '▲' ?> <?= e(signed_money($totals['change_today'])) ?> today
            </div>
        </div>
        <div class="card px-5 py-5">
            <div class="stat-label">Gold held</div>
            <div class="stat-value"><?= number_format($totals['grams'], 4) ?> g</div>
            <div class="mt-2.5 text-sm text-muted">Across <?= $totals['assets'] ?> asset<?= $totals['assets'] === 1 ? '' : 's' ?></div>
        </div>
        <div class="card px-5 py-5">
            <div class="stat-label">Unrealised P/L</div>
            <div class="stat-value <?= $totals['profit'] < 0 ? 'text-down' : 'text-up' ?>"><?= e(signed_money($totals['profit'])) ?></div>
            <div class="mt-2.5 font-mono text-sm <?= $totals['profit'] < 0 ? 'text-down' : 'text-up' ?>">
                <?= $totals['profit'] < 0 ? '▼' : '▲' ?> <?= e(signed_percent($totals['profit_pct'])) ?> all time
            </div>
        </div>
        <div class="card px-5 py-5">
            <div class="stat-label">Cash balance</div>
            <div class="stat-value"><?= money($me['cash_balance'] ?? 0) ?></div>
            <a href="wallet.php" class="link-red mt-2.5 inline-block">Manage wallet</a>
        </div>
    </section>

    <!-- ===== Price chart + allocation ===== -->
    <section class="mt-6 grid gap-6 xl:grid-cols-[1fr_400px]">

        <div class="card">
            <?php if ($chart_asset): ?>
                <div class="flex flex-wrap items-start justify-between gap-4">
                    <div>
                        <h2 class="card-title"><?= e($chart_asset['gold_code']) ?> price</h2>
                        <p class="font-mono text-sm text-muted">USD per <?= e($chart_asset['weight_unit']) ?> · <?= e($ranges[$range]['label']) ?></p>
                    </div>
                    <nav class="tabs" aria-label="Chart range">
                        <?php foreach ($ranges as $key => $r): ?>
                            <a href="?range=<?= $key ?>" class="tab <?= $key === $range ? 'active' : '' ?>"><?= $key ?></a>
                        <?php endforeach; ?>
                    </nav>
                </div>

                <div class="mt-5 flex items-baseline gap-4">
                    <span class="font-mono text-4xl font-semibold tracking-tight text-gold"><?= money($chart_asset['buy_price']) ?></span>
                    <?php if ($chart): ?>
                        <span class="font-mono text-[15px] font-semibold <?= $chart['change'] < 0 ? 'text-down' : 'text-up' ?>">
                            <?= $chart['change'] < 0 ? '▼' : '▲' ?> <?= e(signed_percent($chart['change'])) ?> <?= e($ranges[$range]['change']) ?>
                        </span>
                    <?php endif; ?>
                </div>

                <?php if ($chart): ?>
                    <!-- Line chart drawn as SVG by PHP (no chart library needed) -->
                    <svg viewBox="-2 -24 674 274" class="mt-4 w-full" role="img"
                         aria-label="<?= e($chart_asset['gold_code']) ?> price chart, <?= e($ranges[$range]['label']) ?>">
                        <defs>
                            <linearGradient id="goldFill" x1="0" y1="0" x2="0" y2="1">
                                <stop offset="0%" stop-color="#e6c15a" stop-opacity="0.28"/>
                                <stop offset="100%" stop-color="#e6c15a" stop-opacity="0"/>
                            </linearGradient>
                        </defs>
                        <!-- grid lines -->
                        <?php foreach ([0, 100, 200] as $y): ?>
                            <line x1="0" y1="<?= $y ?>" x2="670" y2="<?= $y ?>" stroke="#232327" stroke-width="1"/>
                        <?php endforeach; ?>
                        <path d="<?= $chart['area'] ?>" fill="url(#goldFill)"/>
                        <path d="<?= $chart['line'] ?>" fill="none" stroke="#e6c15a" stroke-width="2.2" stroke-linejoin="round" stroke-linecap="round"/>
                        <!-- highest and lowest price -->
                        <text x="670" y="-8" text-anchor="end" class="font-mono" font-size="12" fill="#9a9aa3"><?= money($chart['max']) ?></text>
                        <text x="670" y="218" text-anchor="end" class="font-mono" font-size="12" fill="#9a9aa3"><?= money($chart['min']) ?></text>
                        <!-- dates along the bottom -->
                        <?php foreach ($chart['x_labels'] as $i => $label): ?>
                            <text x="<?= $i * 670 / 4 ?>" y="240" text-anchor="<?= $i === 0 ? 'start' : ($i === 4 ? 'end' : 'middle') ?>"
                                  class="font-mono" font-size="12" fill="#9a9aa3"><?= e($label) ?></text>
                        <?php endforeach; ?>
                    </svg>
                <?php else: ?>
                    <p class="mt-10 text-muted">Not enough price history to draw a chart yet.</p>
                <?php endif; ?>
            <?php else: ?>
                <p class="text-muted">No gold assets are available right now.</p>
            <?php endif; ?>
        </div>

        <div class="card flex flex-col">
            <h2 class="card-title">Allocation</h2>

            <?php if (empty($holdings)): ?>
                <p class="mt-4 text-muted">You don't own any gold yet. Your first purchase will show here.</p>
                <a href="trade.php?side=buy" class="btn-red btn-sm mt-5 self-start">Buy your first gold</a>
            <?php else: ?>
                <div class="mt-5 flex h-3 gap-1 overflow-hidden rounded-full" aria-hidden="true">
                    <?php foreach ($alloc as $a): ?>
                        <div style="width: <?= max(1, $a['percent']) ?>%; background: <?= $a['colour'] ?>;"></div>
                    <?php endforeach; ?>
                </div>
                <ul class="mt-5 space-y-3">
                    <?php foreach ($alloc as $a): ?>
                        <li class="flex items-center justify-between text-[15px]">
                            <span class="flex items-center gap-3">
                                <span class="h-3 w-3 rounded-sm" style="background: <?= $a['colour'] ?>;"></span><?= e($a['label']) ?>
                            </span>
                            <span class="font-mono"><?= $a['percent'] ?>%</span>
                        </li>
                    <?php endforeach; ?>
                </ul>
            <?php endif; ?>

            <dl class="mt-auto space-y-2.5 border-t border-ink-line pt-5 text-[15px]">
                <div class="flex justify-between gap-4"><dt class="text-muted">Wallet</dt><dd class="font-mono"><?= e(format_wallet_number($me['wallet_number'] ?? '')) ?></dd></div>
                <div class="flex justify-between gap-4"><dt class="text-muted">Last login</dt><dd><?= $me['last_login'] ? e(date('M j, Y · H:i', strtotime($me['last_login']))) : 'First visit' ?></dd></div>
            </dl>
        </div>
    </section>

    <!-- ===== Holdings ===== -->
    <section class="card mt-6 px-0 pb-2">
        <div class="flex items-center justify-between px-6">
            <h2 class="card-title">Holdings</h2>
            <a href="transactions.php" class="link-red">View transactions</a>
        </div>

        <?php if (empty($holdings)): ?>
            <p class="px-6 pb-4 pt-5 text-muted">No holdings yet. Gold you buy appears here after an administrator verifies the order.</p>
        <?php else: ?>
            <div class="relative mt-4 overflow-x-auto px-3">
                <table class="table">
                    <thead>
                        <tr>
                            <th>Asset</th>
                            <th class="text-right">Quantity</th>
                            <th class="text-right">Avg. buy</th>
                            <th class="text-right">Current value</th>
                            <th class="text-right">P/L</th>
                            <th><span class="sr-only">Action</span></th>
                        </tr>
                    </thead>
                    <tbody>
                    <?php foreach ($holdings as $h): ?>
                        <tr>
                            <td>
                                <div class="flex items-center gap-3">
                                    <span class="grid h-9 w-9 place-items-center rounded-lg bg-ink-soft font-mono text-xs font-semibold text-gold"><?= e(asset_badge($h['gold_code'])) ?></span>
                                    <div>
                                        <div class="font-semibold"><?= e($h['gold_name']) ?></div>
                                        <div class="text-sm text-muted"><?= e($h['gold_code']) ?> · <?= e(rtrim(rtrim($h['purity'], '0'), '.')) ?>%</div>
                                    </div>
                                </div>
                            </td>
                            <td class="text-right font-mono"><?= e(grams($h['quantity'], $h['weight_unit'])) ?></td>
                            <td class="text-right font-mono"><?= money($h['average_buy_price']) ?></td>
                            <td class="text-right font-mono text-gold"><?= money($h['current_value']) ?></td>
                            <td class="text-right font-mono <?= $h['profit'] < 0 ? 'text-down' : 'text-up' ?>"><?= e(signed_money($h['profit'])) ?></td>
                            <td class="text-right"><a href="trade.php?asset=<?= e($h['gold_code']) ?>" class="link-red">Trade</a></td>
                        </tr>
                    <?php endforeach; ?>
                    </tbody>
                </table>
            </div>
        <?php endif; ?>
    </section>

    <!-- ===== Recent orders ===== -->
    <section class="card mt-6 px-0 pb-2">
        <div class="flex items-center justify-between px-6">
            <h2 class="card-title">Recent orders</h2>
            <?php if ($pending > 0): ?>
                <span class="text-sm text-muted"><?= $pending ?> waiting for admin verification</span>
            <?php endif; ?>
        </div>

        <?php if (empty($orders)): ?>
            <p class="px-6 pb-4 pt-5 text-muted">You haven't placed any orders yet.</p>
        <?php else: ?>
            <div class="relative mt-4 overflow-x-auto px-3">
                <table class="table">
                    <thead>
                        <tr><th>Order</th><th>Type</th><th>Asset</th><th class="text-right">Quantity</th><th class="text-right">Total</th><th>Status</th><th>Date</th></tr>
                    </thead>
                    <tbody>
                    <?php foreach ($orders as $o): ?>
                        <tr>
                            <td class="font-mono text-muted">#<?= (int) $o['order_id'] ?></td>
                            <td class="font-semibold uppercase <?= $o['order_type'] === 'buy' ? 'text-up' : 'text-down' ?>"><?= e($o['order_type']) ?></td>
                            <td><?= e($o['gold_code']) ?></td>
                            <td class="text-right font-mono"><?= e(grams($o['quantity'], $o['weight_unit'])) ?></td>
                            <td class="text-right font-mono"><?= money($o['total_amount']) ?></td>
                            <td><span class="badge badge-<?= e($o['order_status']) ?>"><?= e($o['order_status']) ?></span></td>
                            <td class="text-sm text-muted"><?= e(date('M j, Y', strtotime($o['created_at']))) ?></td>
                        </tr>
                    <?php endforeach; ?>
                    </tbody>
                </table>
            </div>
        <?php endif; ?>
    </section>
</main>
</body>
</html>
