<?php
// General helper functions used by the register and login pages.

// Start the session once, with safer cookie settings
if (session_status() === PHP_SESSION_NONE) {
    session_set_cookie_params([
        'httponly' => true,     // JavaScript cannot read the session cookie
        'samesite' => 'Lax',    // the cookie is not sent with most cross-site requests
        'secure'   => !empty($_SERVER['HTTPS']),
    ]);
    session_start();
}

// Where each role goes after logging in (SD-02 step 6: customer or admin dashboard).
// Paths are relative to a page inside src/ (src/auth, src/user and src/admin are
// side by side, so "../user/..." works from all of them).
define('CUSTOMER_HOME', '../user/dashboard.php');
define('ADMIN_HOME', '../admin/dashboard.php');   // not built yet
define('LOGIN_PAGE', '../auth/login.php');

// Times on the dashboard (greeting, "updated" times) use Myanmar time
date_default_timezone_set('Asia/Yangon');

// Escape text before printing it in HTML (stops XSS)
function e($value) {
    return htmlspecialchars((string) $value, ENT_QUOTES, 'UTF-8');
}

function redirect($path) {
    header('Location: ' . $path);
    exit;
}

// ---------- Flash messages (shown once, on the next page) ----------

function set_flash($type, $message) {
    $_SESSION['flash'] = ['type' => $type, 'message' => $message];
}

function get_flash() {
    $flash = $_SESSION['flash'] ?? null;
    unset($_SESSION['flash']);
    return $flash;
}

// ---------- Keep typed values after an error (never passwords) ----------

function set_old_input($data) {
    $_SESSION['old'] = $data;
}

function old($field) {
    return $_SESSION['old'][$field] ?? '';
}

function clear_old_input() {
    unset($_SESSION['old']);
}

// ---------- Logged-in user ----------

function is_logged_in() {
    return isset($_SESSION['user_id']);
}

function is_admin() {
    return is_logged_in() && ($_SESSION['role'] ?? '') === 'admin';
}

// Sends a logged-in user to the right dashboard for their role
function redirect_to_dashboard() {
    redirect(is_admin() ? ADMIN_HOME : CUSTOMER_HOME);
}

// ---------- CSRF protection for POST forms ----------

function csrf_token() {
    if (empty($_SESSION['csrf_token'])) {
        $_SESSION['csrf_token'] = bin2hex(random_bytes(32));
    }
    return $_SESSION['csrf_token'];
}

function csrf_field() {
    return '<input type="hidden" name="csrf_token" value="' . e(csrf_token()) . '">';
}

function verify_csrf() {
    if (!hash_equals(csrf_token(), $_POST['csrf_token'] ?? '')) {
        http_response_code(419);
        exit('Your session has expired. Please go back, refresh the page and try again.');
    }
}

// ---------- Formatting numbers and names for the pages ----------

// "$4,637.30"
function money($amount) {
    return '$' . number_format((float) $amount, 2);
}

// "+$212.56" / "-$8.40"
function signed_money($amount) {
    return ($amount < 0 ? '-' : '+') . money(abs($amount));
}

// "+4.80%"
function signed_percent($pct) {
    return ($pct < 0 ? '-' : '+') . number_format(abs($pct), 2) . '%';
}

// "25.4210 g", "1.0000 oz"
function grams($quantity, $weight_unit = 'gram') {
    $short = ['gram' => 'g', 'troy ounce' => 'oz', 'kilogram' => 'kg'][$weight_unit] ?? $weight_unit;
    return number_format((float) $quantity, 4) . ' ' . $short;
}

// "Good morning" / "Good afternoon" / "Good evening" (Myanmar time, set in helpers.php)
function greeting() {
    $hour = (int) date('G');
    if ($hour < 12) {
        return 'Good morning';
    }
    return $hour < 17 ? 'Good afternoon' : 'Good evening';
}

// "AM" for Aung Min
function initials($first_name, $last_name) {
    return strtoupper(mb_substr($first_name, 0, 1) . mb_substr($last_name, 0, 1));
}

// "CXW3F9A21C07B4E" -> "CXW 3F9A 21C0 7B4E" (easier to read)
function format_wallet_number($number) {
    return substr($number, 0, 3) . ' ' . trim(chunk_split(substr($number, 3), 4, ' '));
}
