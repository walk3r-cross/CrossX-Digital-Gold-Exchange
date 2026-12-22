<?php
// Shared <head> for every page. Set $page_title before including this file.
// Paths are relative to a page inside src/<folder>/ (two levels below the project root).
?>
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title><?= e($page_title ?? 'CrossX') ?> | CrossX</title>
    <link rel="icon" type="image/png" href="../../assets/images/favicon.png">

    <!-- Fonts (Inter and JetBrains Mono) are loaded from assets/fonts by app.css -->
    <link rel="stylesheet" href="../../assets/css/app.css">
</head>
