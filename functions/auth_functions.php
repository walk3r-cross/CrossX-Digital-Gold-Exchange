<?php
// Registration and login for CrossX.
// Follows sequence diagrams SD-01 Register and SD-02 Login.
// Both functions return an array:
//   ['success' => true, ...]  or  ['success' => false, 'error' => 'message']

define('MAX_LOGIN_ATTEMPTS', 5);   // "lock after 5 fails" (System security panel in the UI)
define('MIN_AGE', 18);             // minimum age to open an account (assumption - see notes)

// ---------------------------------------------------------------------
// Register (SD-01)
// 1. validate details  2. check the email is new
// 3. save the user with a hashed password  4. create the digital gold wallet
// Steps 3 and 4 run inside one database transaction: either both are
// saved or neither is, so a user can never exist without a wallet.
// ---------------------------------------------------------------------
function register_user($conn, $first_name, $last_name, $email, $phone, $password,
                       $confirm_password, $date_of_birth) {
    $first_name = trim($first_name);
    $last_name = trim($last_name);
    $email = strtolower(trim($email));
    $phone = trim($phone);
    $date_of_birth = trim($date_of_birth);

    // ----- Validate Registration Details (<<include>> in the use case) -----
    // Letters (any language), spaces, apostrophes, dots and hyphens only
    $name_pattern = "/^[\p{L}\p{M} '.\-]{2,50}$/u";
    if (!preg_match($name_pattern, $first_name)) {
        return ['success' => false, 'error' => 'First name must be 2-50 letters.'];
    }
    if (!preg_match($name_pattern, $last_name)) {
        return ['success' => false, 'error' => 'Last name must be 2-50 letters.'];
    }
    if (!filter_var($email, FILTER_VALIDATE_EMAIL) || strlen($email) > 150) {
        return ['success' => false, 'error' => 'Invalid email format.'];
    }
    if (!preg_match('/^\+?[0-9 \-]{7,20}$/', $phone)) {
        return ['success' => false, 'error' => 'Enter a valid phone number (digits only, 7-20 characters).'];
    }
    if (strlen($password) < 8) {
        return ['success' => false, 'error' => 'Password must be at least 8 characters.'];
    }
    if (!preg_match('/[A-Za-z]/', $password) || !preg_match('/[0-9]/', $password)) {
        return ['success' => false, 'error' => 'Password must contain at least one letter and one number.'];
    }
    if ($password !== $confirm_password) {
        return ['success' => false, 'error' => 'Passwords do not match.'];
    }

    $dob = DateTime::createFromFormat('!Y-m-d', $date_of_birth);
    if (!$dob || $dob->format('Y-m-d') !== $date_of_birth || $dob > new DateTime('today')) {
        return ['success' => false, 'error' => 'Enter a valid date of birth.'];
    }
    if ($dob->diff(new DateTime('today'))->y < MIN_AGE) {
        return ['success' => false, 'error' => 'You must be at least ' . MIN_AGE . ' years old to open an account.'];
    }

    // ----- SD-01 step 3: check if email already exists -----
    $stmt = mysqli_prepare($conn, "SELECT user_id FROM users WHERE email = ?");
    mysqli_stmt_bind_param($stmt, "s", $email);
    mysqli_stmt_execute($stmt);
    mysqli_stmt_store_result($stmt);
    if (mysqli_stmt_num_rows($stmt) > 0) {
        mysqli_stmt_close($stmt);
        return ['success' => false, 'error' => 'Email is already registered.'];
    }
    mysqli_stmt_close($stmt);

    // ----- SD-01 steps 5 and 6: save user + create wallet together -----
    $hashed_password = password_hash($password, PASSWORD_DEFAULT);
    mysqli_begin_transaction($conn);
    try {
        $stmt = mysqli_prepare($conn,
            "INSERT INTO users (first_name, last_name, email, phone, password, date_of_birth, role)
             VALUES (?, ?, ?, ?, ?, ?, 'customer')");
        mysqli_stmt_bind_param($stmt, "ssssss",
            $first_name, $last_name, $email, $phone, $hashed_password, $date_of_birth);
        mysqli_stmt_execute($stmt);
        $user_id = mysqli_insert_id($conn);
        mysqli_stmt_close($stmt);

        $wallet_number = generate_wallet_number();
        $stmt = mysqli_prepare($conn, "INSERT INTO user_wallets (user_id, wallet_number) VALUES (?, ?)");
        mysqli_stmt_bind_param($stmt, "is", $user_id, $wallet_number);
        mysqli_stmt_execute($stmt);
        mysqli_stmt_close($stmt);

        mysqli_commit($conn);
        return ['success' => true, 'user_id' => $user_id];
    } catch (mysqli_sql_exception $e) {
        mysqli_rollback($conn);
        // 1062 = duplicate key: someone registered the same email a moment ago
        if ($e->getCode() === 1062) {
            return ['success' => false, 'error' => 'Email is already registered.'];
        }
        error_log('Registration failed: ' . $e->getMessage());
        return ['success' => false, 'error' => 'Registration failed. Please try again.'];
    }
}

// Wallet number shown to the user, e.g. CXW3F9A21C07B4E ("CXW" + 12 random
// hexadecimal characters). CrossX does not use blockchain, so this is just a
// unique reference for the wallet stored in MySQL, like a bank account number.
// The column is UNIQUE, so in the very rare case of a repeat the insert fails
// and registration can simply be tried again.
function generate_wallet_number() {
    return 'CXW' . strtoupper(bin2hex(random_bytes(6)));
}

// ---------------------------------------------------------------------
// Login (SD-02)
// 3. find user by email  4. user details
// [password correct and account active] -> login successful
// [wrong details or account locked]     -> login failed
// ---------------------------------------------------------------------
function login_user($conn, $email, $password) {
    $email = strtolower(trim($email));

    if ($email === '' || $password === '') {
        return ['success' => false, 'error' => 'Please enter your email and password.'];
    }

    // SD-02 step 3: find user by email
    $stmt = mysqli_prepare($conn,
        "SELECT user_id, first_name, last_name, password, role, account_status, failed_login_attempts
         FROM users WHERE email = ?");
    mysqli_stmt_bind_param($stmt, "s", $email);
    mysqli_stmt_execute($stmt);
    $user = mysqli_fetch_assoc(mysqli_stmt_get_result($stmt));
    mysqli_stmt_close($stmt);

    // Same message for an unknown email and a wrong password, so nobody
    // can use the login form to find out which emails are registered
    $wrong_details = ['success' => false, 'error' => 'Wrong email or password.'];

    if (!$user) {
        return $wrong_details;
    }

    // [account locked] - checked before the password so a locked account
    // cannot keep being guessed
    if ($user['account_status'] === 'locked') {
        return ['success' => false, 'error' => 'This account is locked after too many failed logins. Please contact CrossX support.'];
    }
    if ($user['account_status'] === 'suspended') {
        return ['success' => false, 'error' => 'This account has been suspended. Please contact CrossX support.'];
    }

    // Verify Credentials (<<include>> in the use case)
    if (!password_verify($password, $user['password'])) {
        record_failed_login($conn, $user['user_id']);
        if ($user['failed_login_attempts'] + 1 >= MAX_LOGIN_ATTEMPTS) {
            return ['success' => false, 'error' => 'Too many failed logins. This account is now locked. Please contact CrossX support.'];
        }
        return $wrong_details;
    }

    // [password correct and account active]: reset the counter, save the login time
    $stmt = mysqli_prepare($conn,
        "UPDATE users SET failed_login_attempts = 0, last_login = NOW() WHERE user_id = ?");
    mysqli_stmt_bind_param($stmt, "i", $user['user_id']);
    mysqli_stmt_execute($stmt);
    mysqli_stmt_close($stmt);

    // If PHP's default hashing gets stronger in future, upgrade this user's hash
    if (password_needs_rehash($user['password'], PASSWORD_DEFAULT)) {
        $new_hash = password_hash($password, PASSWORD_DEFAULT);
        $stmt = mysqli_prepare($conn, "UPDATE users SET password = ? WHERE user_id = ?");
        mysqli_stmt_bind_param($stmt, "si", $new_hash, $user['user_id']);
        mysqli_stmt_execute($stmt);
        mysqli_stmt_close($stmt);
    }

    unset($user['password'], $user['failed_login_attempts']);
    return ['success' => true, 'user' => $user];
}

// Adds 1 to the failed counter and locks the account at the limit.
// account_status is set first because MySQL updates columns left to right.
function record_failed_login($conn, $user_id) {
    $limit = MAX_LOGIN_ATTEMPTS;
    $stmt = mysqli_prepare($conn,
        "UPDATE users
         SET account_status = IF(failed_login_attempts + 1 >= ?, 'locked', account_status),
             failed_login_attempts = failed_login_attempts + 1
         WHERE user_id = ?");
    mysqli_stmt_bind_param($stmt, "ii", $limit, $user_id);
    mysqli_stmt_execute($stmt);
    mysqli_stmt_close($stmt);
}

// Saves the logged-in user in the session
function start_user_session($user) {
    session_regenerate_id(true);   // new session id after login stops session fixation
    $_SESSION['user_id'] = $user['user_id'];
    $_SESSION['name']    = $user['first_name'] . ' ' . $user['last_name'];
    $_SESSION['role']    = $user['role'];
}

// ---------------------------------------------------------------------
// Page protection for logged-in pages (used by src/user/dashboard.php)
// The account status is read from the database on every page, so a user
// who is suspended or locked by an admin is logged out at their next click.
// ---------------------------------------------------------------------
function require_customer($conn) {
    if (!is_logged_in()) {
        set_flash('danger', 'Please log in first.');
        redirect(LOGIN_PAGE);
    }
    if (is_admin()) {
        redirect(ADMIN_HOME);
    }

    $stmt = mysqli_prepare($conn, "SELECT account_status FROM users WHERE user_id = ?");
    mysqli_stmt_bind_param($stmt, "i", $_SESSION['user_id']);
    mysqli_stmt_execute($stmt);
    $row = mysqli_fetch_assoc(mysqli_stmt_get_result($stmt));
    mysqli_stmt_close($stmt);

    if (!$row || $row['account_status'] !== 'active') {
        end_user_session();
        set_flash('danger', 'Your account is not active. Please contact CrossX support.');
        redirect(LOGIN_PAGE);
    }
}

// Logs the user out: empties the session and gives it a new id
function end_user_session() {
    $_SESSION = [];
    session_regenerate_id(true);
}
