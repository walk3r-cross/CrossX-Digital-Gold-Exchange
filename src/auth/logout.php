<?php
// Log out. Only accepts a POST with a valid CSRF token (the "Log out" button
// in the sidebar), so another website cannot log a user out with a link.
require_once __DIR__ . '/../../functions/helpers.php';
require_once __DIR__ . '/../../functions/auth_functions.php';

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    redirect('login.php');
}
verify_csrf();

end_user_session();
set_flash('success', 'You have been logged out.');
redirect('login.php');
