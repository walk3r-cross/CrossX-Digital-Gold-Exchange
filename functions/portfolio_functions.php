<?php
// Data for the customer dashboard ("Your gold portfolio" screen)

// Name, wallet number, cash balance and last login of the logged-in customer
function get_customer_overview($conn, $user_id) {
    $stmt = mysqli_prepare($conn, "SELECT u.first_name, u.last_name, u.email, u.last_login, u.created_at,
                                          w.wallet_number, w.cash_balance, w.wallet_status
                                   FROM users u
                                   LEFT JOIN user_wallets w ON w.user_id = u.user_id
                                   WHERE u.user_id = ?");
    mysqli_stmt_bind_param($stmt, "i", $user_id);
    mysqli_stmt_execute($stmt);
    $row = mysqli_fetch_assoc(mysqli_stmt_get_result($stmt));
    mysqli_stmt_close($stmt);
    return $row;
}

// Holdings valued at the current SELL price (what the customer would receive
// if they sold now). Values are calculated here instead of trusting the
// stored current_value column, which can be out of date.
function get_holdings($conn, $user_id) {
    $sql = "SELECT h.gold_id, h.quantity, h.average_buy_price,
                   g.gold_code, g.gold_name, g.purity, g.weight_unit,
                   p.sell_price,
                   (SELECT old.sell_price FROM gold_prices old
                    WHERE old.gold_id = h.gold_id AND old.effective_from <= NOW() - INTERVAL 1 DAY
                    ORDER BY old.effective_from DESC LIMIT 1) AS sell_price_24h_ago
            FROM gold_holdings h
            JOIN gold_assets g ON g.gold_id = h.gold_id
            JOIN gold_prices p ON p.gold_id = h.gold_id AND p.effective_to IS NULL
            WHERE h.user_id = ? AND h.quantity > 0
            ORDER BY h.quantity * p.sell_price DESC";
    $stmt = mysqli_prepare($conn, $sql);
    mysqli_stmt_bind_param($stmt, "i", $user_id);
    mysqli_stmt_execute($stmt);
    $rows = mysqli_fetch_all(mysqli_stmt_get_result($stmt), MYSQLI_ASSOC);
    mysqli_stmt_close($stmt);

    foreach ($rows as &$row) {
        $qty = (float) $row['quantity'];
        $old_price = $row['sell_price_24h_ago'] ?? $row['sell_price'];

        $row['current_value'] = round($qty * $row['sell_price'], 2);
        $row['cost']          = round($qty * $row['average_buy_price'], 2);
        $row['profit']        = round($row['current_value'] - $row['cost'], 2);
        $row['change_today']  = round($qty * ($row['sell_price'] - $old_price), 2);
        $row['grams']         = $qty * grams_per_unit($row['weight_unit']);
    }
    unset($row);
    return $rows;
}

// Totals for the four cards at the top of the dashboard
function portfolio_totals($holdings) {
    $value  = array_sum(array_column($holdings, 'current_value'));
    $cost   = array_sum(array_column($holdings, 'cost'));
    $profit = $value - $cost;

    return [
        'value'        => $value,
        'cost'         => $cost,
        'profit'       => $profit,
        'profit_pct'   => $cost > 0 ? round($profit / $cost * 100, 2) : 0,
        'change_today' => array_sum(array_column($holdings, 'change_today')),
        'grams'        => array_sum(array_column($holdings, 'grams')),
        'assets'       => count($holdings),
    ];
}

// Share of the portfolio value per asset, for the Allocation bar
function get_allocation($holdings, $total_value) {
    $colours = ['#e6c15a', '#a3883d', '#6e5d30', '#4b4230', '#38332a'];
    $items = [];
    foreach (array_values($holdings) as $i => $h) {
        $items[] = [
            'label'   => $h['gold_code'] . ' · ' . karat_label($h['gold_code']),
            'percent' => $total_value > 0 ? round($h['current_value'] / $total_value * 100) : 0,
            'colour'  => $colours[$i] ?? end($colours),
        ];
    }
    return $items;
}

// "XAU-24" -> "24K", "XAU-OZ" -> "1 oz"
function karat_label($gold_code) {
    $suffix = substr($gold_code, strpos($gold_code, '-') + 1);
    if (ctype_digit($suffix)) {
        return $suffix . 'K';
    }
    return ['OZ' => '1 oz', 'KG' => '1 kg'][$suffix] ?? $suffix;
}

// Text inside the small square next to each holding ("24", "22", "OZ")
function asset_badge($gold_code) {
    return substr($gold_code, strpos($gold_code, '-') + 1);
}

function count_pending_orders($conn, $user_id) {
    $stmt = mysqli_prepare($conn, "SELECT COUNT(*) FROM orders WHERE user_id = ? AND order_status = 'pending'");
    mysqli_stmt_bind_param($stmt, "i", $user_id);
    mysqli_stmt_execute($stmt);
    $count = (int) mysqli_fetch_row(mysqli_stmt_get_result($stmt))[0];
    mysqli_stmt_close($stmt);
    return $count;
}

function get_recent_orders($conn, $user_id, $limit = 5) {
    $stmt = mysqli_prepare($conn, "SELECT o.order_id, o.order_type, o.quantity, o.price_per_unit, o.total_amount,
                                          o.order_status, o.created_at, g.gold_code, g.weight_unit
                                   FROM orders o
                                   JOIN gold_assets g ON g.gold_id = o.gold_id
                                   WHERE o.user_id = ?
                                   ORDER BY o.created_at DESC LIMIT ?");
    mysqli_stmt_bind_param($stmt, "ii", $user_id, $limit);
    mysqli_stmt_execute($stmt);
    $rows = mysqli_fetch_all(mysqli_stmt_get_result($stmt), MYSQLI_ASSOC);
    mysqli_stmt_close($stmt);
    return $rows;
}
