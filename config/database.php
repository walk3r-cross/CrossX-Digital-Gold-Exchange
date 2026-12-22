<?php
// MySQLi connection for CrossX. Every page that needs the database
// includes this file and then uses $conn.
//
// Change these values to match YOUR computer:
//   XAMPP (Windows / Mac):  user root, password '' (empty), port 3306
//   MAMP (Mac):             user root, password 'root',     port 8889

define('DB_HOST', '127.0.0.1');
define('DB_PORT', 3306);
define('DB_USER', 'root');
define('DB_PASS', '');
define('DB_NAME', 'crossx');

// true while developing: shows the real reason when the connection fails.
// Set to false before real users use the site.
define('APP_DEBUG', true);

// Make MySQLi throw exceptions on errors (PHP 8.1+ default, set here so it is clear)
mysqli_report(MYSQLI_REPORT_ERROR | MYSQLI_REPORT_STRICT);

try {
    $conn = mysqli_connect(DB_HOST, DB_USER, DB_PASS, DB_NAME, DB_PORT);
    mysqli_set_charset($conn, 'utf8mb4');
} catch (mysqli_sql_exception $e) {
    error_log('Database connection failed: ' . $e->getMessage());
    http_response_code(500);

    if (!APP_DEBUG) {
        exit('Sorry, CrossX is unavailable right now. Please try again later.');
    }

    // Explain the most common causes in plain words
    $reason = $e->getMessage();
    $hint = 'Check the settings at the top of config/database.php.';
    if (stripos($reason, 'Unknown database') !== false) {
        $hint = 'The database "' . DB_NAME . '" does not exist yet. Import database/schema.sql in phpMyAdmin.';
    } elseif (stripos($reason, 'Access denied') !== false) {
        $hint = 'Wrong DB_USER or DB_PASS. XAMPP usually uses root with an empty password; MAMP uses root / root.';
    } elseif (stripos($reason, 'refused') !== false || stripos($reason, 'No such file') !== false
           || stripos($reason, 'timed out') !== false) {
        $hint = 'MySQL is not running, or DB_PORT is wrong. Start MySQL in XAMPP/MAMP (MAMP uses port 8889).';
    }
    exit('<h2>Database connection failed</h2><p><strong>Reason:</strong> ' . htmlspecialchars($reason)
       . '</p><p><strong>Fix:</strong> ' . htmlspecialchars($hint) . '</p>');
}
