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

    $res = register_user(
        $conn,
        $_POST['first_name'] ?? '',
        $_POST['last_name'] ?? '',
        $_POST['email'] ?? '',
        $_POST['phone'] ?? '',
        $_POST['password'] ?? '',
        $_POST['confirm_password'] ?? '',
        $_POST['date_of_birth'] ?? ''
    );

    if ($res['success']) {
        clear_old_input();
        set_flash('success', 'Account created and your digital gold wallet is ready. Please log in.');
        redirect('login.php');   // SD-01 step 8: go to login page
    } else {
        // Keep what the user typed (never the passwords) so they only fix the mistake
        set_old_input([
            'first_name'    => $_POST['first_name'] ?? '',
            'last_name'     => $_POST['last_name'] ?? '',
            'email'         => $_POST['email'] ?? '',
            'phone'         => $_POST['phone'] ?? '',
            'date_of_birth' => $_POST['date_of_birth'] ?? '',
        ]);
        set_flash('danger', $res['error']);   // SD-01 step 10: show error message
        redirect('register.php');             // refreshing the page will not resubmit the form
    }
}

$flash = get_flash();
$market = get_market_prices($conn);   // live price strip at the bottom of the page

$page_title = 'Create account';
$top_button = 'login';
require __DIR__ . '/../partials/auth_layout_top.php';
?>
        <h2 class="text-3xl font-bold tracking-tight">Create account</h2>
        <p class="mt-1.5 text-muted">Your digital gold wallet is created as soon as you register.</p>

        <?php if ($flash): ?>
            <div class="alert alert-<?= e($flash['type']) ?>" role="alert"><?= e($flash['message']) ?></div>
        <?php endif; ?>

        <form method="post" action="register.php" class="mt-6 space-y-4">
            <?= csrf_field() ?>

            <div class="grid gap-4 sm:grid-cols-2">
                <div>
                    <label for="first_name" class="label">First name</label>
                    <input type="text" id="first_name" name="first_name" class="input" value="<?= e(old('first_name')) ?>"
                           autocomplete="given-name" minlength="2" maxlength="50" required>
                </div>
                <div>
                    <label for="last_name" class="label">Last name</label>
                    <input type="text" id="last_name" name="last_name" class="input" value="<?= e(old('last_name')) ?>"
                           autocomplete="family-name" minlength="2" maxlength="50" required>
                </div>
            </div>

            <div>
                <label for="email" class="label">Email</label>
                <input type="email" id="email" name="email" class="input" value="<?= e(old('email')) ?>"
                       autocomplete="email" maxlength="150" placeholder="you@example.com" required>
            </div>

            <div class="grid gap-4 sm:grid-cols-2">
                <div>
                    <label for="phone" class="label">Phone</label>
                    <input type="tel" id="phone" name="phone" class="input" value="<?= e(old('phone')) ?>"
                           autocomplete="tel" placeholder="09 123 456 789" required>
                </div>
                <div>
                    <label for="date_of_birth" class="label">Date of birth</label>
                    <input type="date" id="date_of_birth" name="date_of_birth" class="input" value="<?= e(old('date_of_birth')) ?>"
                           max="<?= date('Y-m-d', strtotime('-' . MIN_AGE . ' years')) ?>" required>
                </div>
            </div>

            <div class="grid gap-4 sm:grid-cols-2">
                <div>
                    <label for="password" class="label">Password</label>
                    <input type="password" id="password" name="password" class="input"
                           autocomplete="new-password" minlength="8" required>
                </div>
                <div>
                    <label for="confirm_password" class="label">Confirm password</label>
                    <input type="password" id="confirm_password" name="confirm_password" class="input"
                           autocomplete="new-password" minlength="8" required>
                </div>
            </div>
            <p class="hint">At least 8 characters, with at least one letter and one number.</p>

            <button type="submit" class="btn-primary">Create free account</button>
        </form>

        <div class="mt-6 border-t border-ink-line pt-5 text-sm text-muted">
            Already registered? <a href="login.php" class="link">Log in</a>
        </div>
<?php require __DIR__ . '/../partials/auth_layout_bottom.php'; ?>
<?php clear_old_input(); ?>
