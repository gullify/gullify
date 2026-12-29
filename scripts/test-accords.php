<?php
/** Accords : la bonne chanson ou rien. Sans réseau ni base : php scripts/test-accords.php */
$s = file_get_contents(__DIR__ . '/../public/get_chords.php');
eval(substr($s, strpos($s, '// ─── Cache')));
$rates = 0;
foreach ([
    ['The Beatles', 'Let It Be', 'The Beatles', 'Help! (Remastered 2009)', false],
    ['The Beatles', 'Girl', 'The Beatles', 'Another Girl (Remastered 2009)', false],
    ['The Beatles', 'Im So Tired', 'The Beatles', 'I\'m So Tired (Remastered 2009)', true],
    ['The Beatles', 'Back In The Ussr', 'Beatles', 'Back In The U.S.S.R.', true],
    ['Blink-182', 'Heaven', 'blink-182', '03 - Heaven', true],
    ['Jean Leloup', 'Balade À Toronto', 'Jean Leloup', '19 Jean Leloup - Balade à Toronto', true],
    ['Les Trois Accords', 'Sur Le Bord Du Lac', 'Les Trois Accords', 'Sur le bord du lac (feat. Renée Martel)', true],
    ['The Animals', 'House Of The Rising Sun', 'Richard Desjardins', 'The ballad of the millwheel', false],
    ['Sublime', 'Badfish', 'Sublime', '', false],
    ['Green Day', '21 Guns', 'Green Day', '21 Guns', true],
] as [$fa, $ft, $a, $t, $attendu]) {
    if (chords_same_song($fa, $ft, $a, chords_clean_title($t, $a)) !== $attendu) { $rates++; echo "NON : $t / $ft\n"; }
}
echo $rates ? "$rates raté(s)\n" : "accords : bon\n";
exit($rates ? 1 : 0);
