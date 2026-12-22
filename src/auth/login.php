<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../functions/helpers.php';
require_once __DIR__ . '/../../functions/auth_functions.php';
require_once __DIR__ . '/../../functions/market_functions.php';

if (is_logged_in()) {
    redirect_to_dashboard();
}

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    verify_csrf();

    $res = login_user($conn, $_POST['email'] ?? '', $_POST['password'] ?? '');

    if ($res['success']) {
        clear_old_input();
        start_user_session($res['user']);
        // SD-02 step 6: show customer or admin dashboard (decided by the role)
        redirect_to_dashboard();
    } else {
        set_old_input(['email' => $_POST['email'] ?? '']);
        set_flash('danger', $res['error']);   // SD-02 step 8: show error message
        redirect('login.php');
    }
}

$flash = get_flash();
$market = get_market_prices($conn);   // live price strip at the bottom of the page

$page_title = 'Log in';
$top_button = 'register';
require __DIR__ . '/../partials/auth_layout_top.php';
?>
        <h2 class="text-3xl font-bold tracking-tight">Log in</h2>
        <p class="mt-1.5 text-muted">Welcome back. Customers and administrators use the same login.</p>

        <?php if ($flash): ?>
            <div class="alert alert-<?= e($flash['type']) ?>" role="alert"><?= e($flash['message']) ?></div>
        <?php endif; ?>

        <form method="post" action="login.php" class="mt-6 space-y-5">
            <?= csrf_field() ?>

            <div>
                <label for="email" class="label">Email</label>
                <input type="email" id="email" name="email" class="input" value="<?= e(old('email')) ?>"
                       autocomplete="username" placeholder="you@example.com" required autofocus>
            </div>

            <div>
                <label for="password" class="label">Password</label>
                <input type="password" id="password" name="password" class="input"
                       autocomplete="current-password" required>
            </div>

            <button type="submit" class="btn-primary">Log in</button>
        </form>

        <div class="mt-6 border-t border-ink-line pt-5 text-sm text-muted">
            New to CrossX? <a href="register.php" class="link">Create a free account</a>
        </div>
<?php require __DIR__ . '/../partials/auth_layout_bottom.php'; ?>
<?php clear_old_input(); ?>
