<?php
// Left sidebar for every customer page (matches the prototype).
// Set $active_page before including, e.g. $active_page = 'portfolio';
// Pages other than dashboard.php are the next ones to build (see README).
$nav = [
    'portfolio'    => ['Portfolio', 'dashboard.php',
        '<rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/>'],
    'trade'        => ['Buy / Sell', 'trade.php',
        '<path d="M7 20V4M3 8l4-4 4 4M17 4v16M13 16l4 4 4-4"/>'],
    'market'       => ['Market &amp; watchlist', 'market.php',
        '<path d="M12 3l2.8 5.7 6.2.9-4.5 4.4 1.1 6.2L12 17.3 6.4 20.2l1.1-6.2L3 9.6l6.2-.9z"/>'],
    'wallet'       => ['Wallet', 'wallet.php',
        '<rect x="3" y="5" width="18" height="14" rx="2"/><path d="M3 10h18"/>'],
    'transactions' => ['Transactions', 'transactions.php',
        '<path d="M3 12a9 9 0 1 0 3-6.7L3 8"/><path d="M3 3v5h5M12 7v5l3 2"/>'],
];
?>
<aside class="border-b border-ink-line bg-ink-side lg:fixed lg:inset-y-0 lg:left-0 lg:flex lg:w-60 lg:flex-col lg:border-b-0 lg:border-r">
    <div class="flex items-center justify-between px-6 py-5 lg:py-7">
        <a href="dashboard.php" class="brand">
            <img src="../../assets/images/logo.png" alt="CrossX logo" class="brand-logo">
            <span>CrossX</span>
        </a>
    </div>

    <!-- Scrolls sideways on phones, becomes a column on large screens -->
    <nav class="flex gap-1 overflow-x-auto px-4 pb-4 lg:flex-1 lg:flex-col lg:overflow-visible lg:pb-0" aria-label="Main">
        <?php foreach ($nav as $key => [$label, $href, $icon]): ?>
            <a href="<?= $href ?>" class="side-link <?= $active_page === $key ? 'active' : '' ?>"
               <?= $active_page === $key ? 'aria-current="page"' : '' ?>>
                <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><?= $icon ?></svg>
                <span><?= $label ?></span>
            </a>
        <?php endforeach; ?>
    </nav>

    <form method="post" action="../auth/logout.php" class="hidden px-4 pb-6 lg:block">
        <?= csrf_field() ?>
        <button type="submit" class="side-link w-full">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4M16 17l5-5-5-5M21 12H9"/></svg>
            <span>Log out</span>
        </button>
    </form>
</aside>
