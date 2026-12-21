// Sur le web, pas de dossier de l'app : la dernière écoute est gardée dans le
// navigateur, pour que la carte « Reprendre ta musique » survive à un
// rechargement de la page (3.108.0).
import 'package:web/web.dart' as web;

const _kCle = 'gullify.reprise';

String? lireRepriseWeb() {
  try {
    return web.window.localStorage.getItem(_kCle);
  } catch (_) {
    // Stockage refusé (navigation privée stricte) : rien à reprendre.
    return null;
  }
}

void ecrireRepriseWeb(String json) {
  try {
    web.window.localStorage.setItem(_kCle, json);
  } catch (_) {
    // Quota dépassé ou stockage refusé : la reprise vit en mémoire.
  }
}

void effacerRepriseWeb() {
  try {
    web.window.localStorage.removeItem(_kCle);
  } catch (_) {}
}
