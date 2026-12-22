<?php
// Top half of the login and register pages: top bar, hero text on the left,
// and the opening of the form card on the right. Matches the prototype home page.
// Needs: $page_title, $market (from get_market_prices), $top_button ('login' or 'register')
require __DIR__ . '/head.php';
?>
<body class="min-h-screen">

<header class="topbar">
    <div class="topbar-inner">
        <a href="login.php" class="brand">
            <img src="../../assets/images/logo.png" alt="CrossX logo" class="brand-logo">
            <span>CrossX</span>
        </a>
        <div class="flex items-center gap-3">
            <?php if ($top_button === 'register'): ?>
                <span class="hidden text-sm text-muted sm:inline">New to CrossX?</span>
                <a href="register.php" class="btn-red btn-sm">Get started</a>
            <?php else: ?>
                <span class="hidden text-sm text-muted sm:inline">Already have an account?</span>
                <a href="login.php" class="btn-ghost btn-sm">Log in</a>
            <?php endif; ?>
        </div>
    </div>
</header>

<main class="mx-auto grid max-w-6xl items-start gap-12 px-5 py-12 lg:grid-cols-[1fr_480px] lg:py-20">

    <!-- Left: hero text (hidden on small screens so the form comes first) -->
    <section class="hidden lg:block lg:pt-6">
        <span class="pill"><span class="dot-live"></span> Digital gold · every trade checked by our team</span>

        <h1 class="mt-6 text-[56px] font-extrabold leading-[1.08] tracking-tight">
            Own real gold,<br><span class="text-gold">one gram at a time.</span>
        </h1>
        <p class="mt-6 max-w-lg text-lg leading-8 text-gray-400">
            Buy, sell and hold vault-backed digital gold. Every order is verified by a CrossX
            administrator and settles to your wallet, so you can see exactly what you own at any moment.
        </p>

        <dl class="mt-10 flex gap-10">
            <!-- flex-col-reverse shows the number above its label, as in the prototype -->
            <div class="flex flex-col-reverse"><dt class="mt-1 text-sm text-muted">Minimum order</dt><dd class="font-mono text-xl font-semibold">0.0001 g</dd></div>
            <div class="flex flex-col-reverse"><dt class="mt-1 text-sm text-muted">Trading</dt><dd class="font-mono text-xl font-semibold">24/7</dd></div>
            <div class="flex flex-col-reverse"><dt class="mt-1 text-sm text-muted">Allocated in vault</dt><dd class="font-mono text-xl font-semibold">100%</dd></div>
        </dl>
    </section>

    <!-- Right: the form card (closed in auth_layout_bottom.php) -->
    <section class="card p-7 sm:p-8">
