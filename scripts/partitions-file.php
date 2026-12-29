<?php
/**
 * PianiFY : la file des partitions PDF, vue du service de la maison (src/Partitions.php). Ligne de commande seulement.
 *
 *   attendre [secondes]     remet dans la file ce qui a été coupé, puis attend une demande ; écrit « clé<TAB>fichier » et la marque en cours, ou rien
 *   battre                  le service est vivant (à dire pendant une conversion)
 *   finir <clé> <dossier>   range les .mxl du dossier ; écrit l'état
 *   echec <clé> <mot>
 */
if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }
require_once __DIR__ . '/../src/Partitions.php';
$db = AppConfig::getDB();
Partitions::assurerTable($db);
[$quoi, $a, $b] = [$argv[1] ?? '', $argv[2] ?? '', $argv[3] ?? ''];
if (function_exists('posix_getuid') && posix_getuid() === 0 && ($w = posix_getpwnam('www-data'))) {        // comme apache : les fichiers restent les siens
    if (!is_dir(Partitions::dir())) mkdir(Partitions::dir(), 0775, true);
    chown(Partitions::dir(), $w['uid']); chgrp(Partitions::dir(), $w['gid']); posix_setgid($w['gid']); posix_setuid($w['uid']);
}
Partitions::battre();
switch ($quoi) {
    case 'attendre':
        Partitions::reprendre($db);
        for ($fin = time() + max(0, min(600, (int)$a)); ; sleep(3)) {
            Partitions::battre();
            if ($l = Partitions::prochaine($db)) { echo $l['cle'], "\t", $l['fichier'], "\n"; exit(0); }
            if (time() >= $fin) exit(0);
        }
    case 'battre': exit(0);
    case 'finir': echo Partitions::finir($db, $a, $b), "\n"; exit(0);
    case 'echec': Partitions::echouer($db, $a, $b); exit(0);
}
fwrite(STDERR, "Voir l'en-tête du script.\n");
exit(2);
