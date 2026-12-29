<?php
/**
 * DrumiFY : la file des analyses, vue du service de la maison (src/Batterie.php). Ligne de commande seulement.
 *
 *   attendre [secondes]     remet dans la file ce qui a été coupé, puis attend une demande ; écrit « clé<TAB>fichier » et la marque en cours, ou rien
 *   battre                  le service est vivant (à dire pendant un calcul)
 *   finir <clé> <dossier>   range partie.json, sans.mp3 et batteur.mp3 ; écrit l'état
 *   echec <clé> <mot>
 *   ajouter <id> <user>     met un titre dans la file à la main
 */
if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }
require_once __DIR__ . '/../src/Batterie.php';
$db = AppConfig::getDB();
Batterie::assurerTable($db);
[$quoi, $a, $b] = [$argv[1] ?? '', $argv[2] ?? '', $argv[3] ?? ''];
if (function_exists('posix_getuid') && posix_getuid() === 0 && ($w = posix_getpwnam('www-data'))) {        // comme apache : les fichiers restent les siens
    if (!is_dir(Batterie::dir())) mkdir(Batterie::dir(), 0775, true);
    chown(Batterie::dir(), $w['uid']); chgrp(Batterie::dir(), $w['gid']); posix_setgid($w['gid']); posix_setuid($w['uid']);
}
Batterie::battre();
switch ($quoi) {
    case 'attendre':
        Batterie::reprendre($db);
        for ($fin = time() + max(0, min(600, (int)$a)); ; sleep(3)) {
            Batterie::battre();
            if ($l = Batterie::prochaine($db)) { echo $l['cle'], "\t", $l['fichier'], "\n"; exit(0); }
            if (time() >= $fin) exit(0);
        }
    case 'battre': exit(0);
    case 'finir': echo Batterie::finir($db, $a, $b), "\n"; exit(0);
    case 'echec': Batterie::echouer($db, $a, $b); exit(0);
    case 'ajouter': $r = Batterie::demander($db, $b, (int)$a); echo $r ? $r[1] : 'dans la file', "\n"; exit($r ? 1 : 0);
}
fwrite(STDERR, "Voir l'en-tête du script.\n");
exit(2);
