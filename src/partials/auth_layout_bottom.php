    </section>
</main>

<!-- Live price strip from the database (same row as the prototype home page) -->
<?php if (!empty($market)): ?>
<section class="border-y border-ink-line">
    <div class="mx-auto grid max-w-6xl gap-x-10 gap-y-5 px-5 py-6 sm:grid-cols-2 lg:grid-cols-4">
        <?php foreach ($market as $asset): ?>
            <div class="flex items-start justify-between gap-4">
                <div>
                    <div class="whitespace-nowrap font-semibold"><?= e($asset['gold_name']) ?></div>
                    <div class="whitespace-nowrap text-sm text-muted"><?= e($asset['gold_code']) ?> · <?= e(rtrim(rtrim($asset['purity'], '0'), '.')) ?>%</div>
                </div>
                <div class="whitespace-nowrap text-right font-mono">
                    <div class="font-semibold"><?= money($asset['buy_price']) ?> <span class="text-muted">/<?= e(unit_short($asset['weight_unit'])) ?></span></div>
                    <div class="text-sm <?= $asset['change_24h'] < 0 ? 'text-down' : 'text-up' ?>">
                        <?= $asset['change_24h'] < 0 ? '▼' : '▲' ?> <?= e(signed_percent($asset['change_24h'])) ?>
                    </div>
                </div>
            </div>
        <?php endforeach; ?>
    </div>
</section>
<?php endif; ?>

<footer class="mx-auto max-w-6xl px-5 py-8 text-sm text-muted">
    &copy; <?= date('Y') ?> CrossX Digital Gold Exchange · College project · Prices are demo values set by the administrator.
</footer>
</body>
</html>
