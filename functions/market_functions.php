<?php
// Gold prices: current prices, 24-hour change and price history for the chart.
// The current price of an asset is its gold_prices row with effective_to IS NULL.

// How many grams are in one unit of each weight_unit (used to add up "Gold held")
// 1 troy ounce = 31.1034768 g (the standard unit for precious metals)
function grams_per_unit($weight_unit) {
    $units = ['gram' => 1, 'troy ounce' => 31.1034768, 'kilogram' => 1000];
    return $units[$weight_unit] ?? 1;
}

// Short unit for labels: "/g", "/oz", "/kg"
function unit_short($weight_unit) {
    $units = ['gram' => 'g', 'troy ounce' => 'oz', 'kilogram' => 'kg'];
    return $units[$weight_unit] ?? $weight_unit;
}

// Active assets with their current buy/sell price and the buy price 24 hours ago
function get_market_prices($conn) {
    $sql = "SELECT g.gold_id, g.gold_code, g.gold_name, g.purity, g.weight_unit,
                   p.buy_price, p.sell_price, p.effective_from AS price_updated,
                   (SELECT old.buy_price FROM gold_prices old
                    WHERE old.gold_id = g.gold_id AND old.effective_from <= NOW() - INTERVAL 1 DAY
                    ORDER BY old.effective_from DESC LIMIT 1) AS buy_price_24h_ago
            FROM gold_assets g
            JOIN gold_prices p ON p.gold_id = g.gold_id AND p.effective_to IS NULL
            WHERE g.status = 'active'
            ORDER BY g.gold_id";
    $rows = mysqli_fetch_all(mysqli_query($conn, $sql), MYSQLI_ASSOC);

    foreach ($rows as &$row) {
        $row['change_24h'] = percent_change($row['buy_price_24h_ago'], $row['buy_price']);
    }
    unset($row);
    return $rows;
}

// Percentage change from $old to $new (0 when there is no older price)
function percent_change($old, $new) {
    if ($old === null || (float) $old <= 0) {
        return 0.0;
    }
    return round(((float) $new - (float) $old) / (float) $old * 100, 2);
}

// The chart's time ranges (1D, 1W, 1M, 1Y on the dashboard)
function chart_ranges() {
    return [
        '1D' => ['days' => 1,   'label' => 'Past 24 hours', 'change' => 'today'],
        '1W' => ['days' => 7,   'label' => 'Past 7 days',   'change' => 'this week'],
        '1M' => ['days' => 30,  'label' => 'Past 30 days',  'change' => 'this month'],
        '1Y' => ['days' => 365, 'label' => 'Past 12 months', 'change' => 'this year'],
    ];
}

// Buy-price history of one asset for the chart.
// Returns a list of ['time' => timestamp, 'price' => float], oldest first.
function get_price_series($conn, $gold_id, $days) {
    $start = time() - $days * 86400;
    $start_sql = date('Y-m-d H:i:s', $start);

    // 1. The price that was in effect when the range starts (first point of the line)
    $stmt = mysqli_prepare($conn, "SELECT buy_price FROM gold_prices
                                   WHERE gold_id = ? AND effective_from <= ?
                                   ORDER BY effective_from DESC LIMIT 1");
    mysqli_stmt_bind_param($stmt, "is", $gold_id, $start_sql);
    mysqli_stmt_execute($stmt);
    $first = mysqli_fetch_assoc(mysqli_stmt_get_result($stmt));
    mysqli_stmt_close($stmt);

    $points = [];
    if ($first) {
        $points[] = ['time' => $start, 'price' => (float) $first['buy_price']];
    }

    // 2. Every price change inside the range
    $stmt = mysqli_prepare($conn, "SELECT buy_price, effective_from FROM gold_prices
                                   WHERE gold_id = ? AND effective_from > ?
                                   ORDER BY effective_from");
    mysqli_stmt_bind_param($stmt, "is", $gold_id, $start_sql);
    mysqli_stmt_execute($stmt);
    $result = mysqli_stmt_get_result($stmt);
    while ($row = mysqli_fetch_assoc($result)) {
        $points[] = ['time' => strtotime($row['effective_from']), 'price' => (float) $row['buy_price']];
    }
    mysqli_stmt_close($stmt);

    // 3. The line ends at "Now" with the current price
    if (!empty($points)) {
        $points[] = ['time' => time(), 'price' => end($points)['price']];
    }
    return $points;
}

// Turns price points into SVG path data for the line and the shaded area under it.
// The chart area is $width x $height; prices are scaled between the lowest and highest price.
function chart_paths($points, $width, $height) {
    if (count($points) < 2) {
        return null;
    }

    $times  = array_column($points, 'time');
    $prices = array_column($points, 'price');
    $t_min = min($times);
    $t_max = max($times);
    $p_min = min($prices);
    $p_max = max($prices);
    $p_range = ($p_max - $p_min) ?: 1;   // avoid dividing by 0 when the price never changed

    $coords = [];
    foreach ($points as $pt) {
        $x = ($pt['time'] - $t_min) / max(1, $t_max - $t_min) * $width;
        $y = $height - ($pt['price'] - $p_min) / $p_range * $height;
        $coords[] = round($x, 1) . ',' . round($y, 1);
    }

    $line = 'M' . implode(' L', $coords);
    $area = $line . " L{$width},{$height} L0,{$height} Z";

    return ['line' => $line, 'area' => $area, 'min' => $p_min, 'max' => $p_max,
            'start_time' => $t_min, 'end_time' => $t_max];
}

// Five evenly spaced labels under the chart ("Sep 9 ... Now")
function chart_x_labels($start_time, $end_time, $days) {
    $labels = [];
    $format = ($days <= 1) ? 'H:i' : 'M j';
    for ($i = 0; $i < 5; $i++) {
        $t = $start_time + ($end_time - $start_time) * $i / 4;
        $labels[] = ($i === 4) ? 'Now' : date($format, (int) $t);
    }
    return $labels;
}
