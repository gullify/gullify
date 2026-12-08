# 💡 Idées de développement — Gullify

> Carnet d'idées de Maxime. Claude (Claude Code) lit ce fichier sur demande
> (« va voir mes idées »). Ajoute librement des idées ci-dessous : une ligne
> par idée, ou des sections. Coche `[x]` quand c'est fait, ou déplace vers
> « Réalisées ».

## À faire

- [ ] (écris ta première idée ici)

## En réflexion / à discuter

- [ ] **Transcodage à la volée** (proposé le 2026-12-07, mis de côté par Maxime : pas d'avantage pour
  l'instant). Bibliothèque de la maison = 99 % MP3 320 kb/s → Opus 128 ne gagne que ~60 % (9,6 → 3,8 Mo
  par titre de 4 min) ; le vrai gain serait pour ceux qui ont du FLAC (85–90 %). Plan : `stream.php`
  `?qualite=` → ffmpeg (Opus 96/128/192) converti au 1er passage et gardé en cache disque plafonné (garde le
  Range / la recherche dans le titre) ; jamais « plus gros » que l'original ; réglage app : données mobiles
  « Normale (128) », Wi-Fi « Origine », Android Auto = mobile, téléchargements réduits en option ;
  Subsonic `maxBitRate`/`format` respectés. Normalisation et forme d'onde mesurées sur l'original.
- [ ] **Chromecast dans « Écouter sur… »** (proposé le 2026-12-07, Maxime trouve l'idée bonne — il a des
  Chromecast/Nest, ses parents aussi — mais le met EN ATTENTE). Plan : app seule (3.105.0), serveur inchangé.
  Découverte mDNS `_googlecast._tcp` en plus de `_gullify-ecoute._tcp` (`lib/ecoute/ecoute.dart`, paquet `nsd`) ;
  protocole Cast v2 (TLS port 8009, CastMessage protobuf) vers le Default Media Receiver (CC1AD845), URL =
  `stream.php` + billet d'écoute par titre (12 h, `api/v2/ecoute.php`) sur l'adresse publique de la maison
  (marche chez les parents) ; file chargée par morceaux et prolongée ; volume par titre = normalisation ; les
  groupes Google Home apparaissent comme un appareil. Limites : pas d'égaliseur / fondu / karaoké ; titres
  « d'ailleurs » (YouTube/Bandcamp) sautés ; groupe Cast + GulliOS sans recalage fin ; web = bouton Cast de
  Chrome (Cast Web Sender), dans un 2e temps. Essai final sur un vrai appareil de Maxime.
- [-] **Scrobbling Last.fm / ListenBrainz** (proposé le 2026-12-07, ÉCARTÉ par Maxime : « ça donne rien
  pour moi »). Ne pas le reproposer. (Le point d'accroche aurait été `Database::recordPlay`, unique.)


## Réalisées

<!-- Claude déplacera ici les idées livrées, avec la version. -->

- [x] **Livres audio** (proposé le 2026-12-07, demandé par Maxime : « j'aimerais commencer à écouter des livres
  audio ») — serveur 1.26.0, app 3.105.0 : dossier `Livres audio` dans la musique, LibriVox intégré.
- [x] **Livres de Radio-Canada OHdio** (2026-12-08, demandé par Maxime : « une référence en livre audio gratuit »,
  écoute en ligne seulement, pour toutes les installations) — serveur 1.27.0, app 3.106.0.
