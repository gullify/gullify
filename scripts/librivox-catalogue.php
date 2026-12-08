#!/usr/bin/env php
<?php
/**
 * Refait le catalogue LibriVox (DATA/cache/librivox/catalogue.json). L'API est
 * lente (~25 s par page de 500) : ~20 minutes, d'où la nuit (cron hebdomadaire)
 * ou l'arrière-plan au premier besoin (Librivox::lancerRafraichissement).
 */

declare(strict_types=1);

if (PHP_SAPI !== 'cli') exit("CLI seulement\n");

require_once __DIR__ . '/../src/AppConfig.php';
require_once __DIR__ . '/../src/Librivox.php';

$debut = time();
try {
    $n = Librivox::rafraichir(fn($m) => null);
    echo date('c') . " Catalogue LibriVox : $n livres en " . (time() - $debut) . " s\n";
} catch (Throwable $e) {
    echo date('c') . ' Catalogue LibriVox : ' . $e->getMessage() . "\n";
    exit(1);
}
