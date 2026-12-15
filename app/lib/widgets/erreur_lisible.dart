import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../api/api_client.dart';
import 'mascot_empty.dart';

/// Une erreur dite en mots simples : ce qui s'est passé, puis quoi faire.
///
/// Principe 5 du référentiel Gulli : jamais d'erreur technique brute à
/// l'écran. Avant, 69 endroits affichaient `'Erreur: $e'`, soit en anglais
/// « ApiException(network): The connection errored… » quand la maison ne
/// répondait pas. Le détail technique ne part plus que dans le journal.
class ErreurLisible {
  const ErreurLisible(this.titre, {this.indice, this.reseau = false});

  /// La phrase principale : « La maison ne répond pas ».
  final String titre;

  /// Quoi faire, quand on le sait : « Vérifie qu'elle est allumée… ».
  final String? indice;

  /// Vrai quand rien n'a pu passer (réseau du téléphone ou maison éteinte) :
  /// « Réessayer » a alors toutes les chances de marcher plus tard.
  final bool reseau;

  static const maison = ErreurLisible(
    'La maison ne répond pas',
    indice: 'Vérifie qu’elle est allumée, puis réessaie.',
    reseau: true,
  );
  static const telephone = ErreurLisible(
    'Ton téléphone n’a pas de réseau',
    indice: 'Active le wifi ou les données, puis réessaie.',
    reseau: true,
  );
  static const session = ErreurLisible(
    'Ta session a expiré',
    indice: 'Reconnecte-toi pour continuer.',
  );
  static const deTravers = ErreurLisible(
    'La maison a eu un souci',
    indice: 'Réessaie dans un moment.',
  );
  static const inconnue = ErreurLisible(
    'Ça n’a pas marché',
    indice: 'Réessaie dans un moment.',
  );
}

/// L'état du réseau du téléphone, lu une fois puis suivi : de quoi dire
/// « ton téléphone n'a pas de réseau » plutôt que « la maison ne répond pas ».
/// Inconnu (essais, plateforme sans plugin) = on accuse la maison.
class ReseauTelephone {
  ReseauTelephone._();

  static bool? _sansReseau;
  static StreamSubscription<List<ConnectivityResult>>? _abonnement;

  /// Lancé au démarrage ; sans effet la deuxième fois.
  static void suivre() {
    if (_abonnement != null) return;
    try {
      final c = Connectivity();
      c.checkConnectivity().then(_noter, onError: (_) {});
      _abonnement = c.onConnectivityChanged.listen(_noter, onError: (_) {});
    } catch (_) {
      // Pas de plugin (bureau, essais) : on ne saura pas, la maison sera accusée.
    }
  }

  static void _noter(List<ConnectivityResult> r) {
    _sansReseau = r.isEmpty || r.every((x) => x == ConnectivityResult.none);
  }

  @visibleForTesting
  static set sansReseau(bool? v) => _sansReseau = v;

  static bool get sansReseau => _sansReseau == true;
}

/// Traduit n'importe quelle erreur en [ErreurLisible].
ErreurLisible lireErreur(Object e) {
  if (kDebugMode) debugPrint('Erreur montrée en clair : $e');
  final pasJoignable =
      ReseauTelephone.sansReseau ? ErreurLisible.telephone : ErreurLisible.maison;

  if (e is ApiException) {
    if (e.isUnauthenticated) return ErreurLisible.session;
    switch (e.code) {
      case 'network':
        return pasJoignable;
      case 'not_gullify':
        return const ErreurLisible(
          'Ce n’est pas un serveur GulliFY',
          indice: 'Vérifie l’adresse de la maison.',
        );
      case 'bad_response':
      case 'bad_legacy_response':
      case 'unknown':
        return ErreurLisible.deTravers;
    }
    // Les messages « métier » du serveur sont déjà en français
    // (« Album introuvable. ») ; les vieux points d'entrée répondent parfois
    // en anglais (« query required ») : ceux-là ne passent pas.
    if (ressembleAuFrancais(e.message)) return ErreurLisible(_sansPoint(e.message));
    if ((e.statusCode ?? 0) >= 500) return ErreurLisible.deTravers;
    return ErreurLisible.inconnue;
  }
  if (e is DioException) {
    return e.type == DioExceptionType.badResponse
        ? ErreurLisible.deTravers
        : pasJoignable;
  }
  if (e is TimeoutException) return pasJoignable;
  // SocketException (dart:io) et ClientException (web) : sans les importer,
  // pour ne pas casser la compilation web.
  final type = e.runtimeType.toString();
  if (type.contains('SocketException') ||
      type.contains('ClientException') ||
      type.contains('HttpException') ||
      type.contains('HandshakeException')) {
    return pasJoignable;
  }
  // Nos propres StateError / Exception portent souvent une phrase pour
  // l'utilisateur (« Rien à envoyer : la file est vide. ») ; une phrase
  // technique en anglais, jamais.
  final texte = switch (e) {
    StateError(:final message) => message,
    _ => '$e'.replaceFirst(RegExp(r'^(Exception|Bad state): '), ''),
  };
  if (ressembleAuFrancais(texte) && texte.length <= 160) {
    return ErreurLisible(_sansPoint(texte));
  }
  return ErreurLisible.inconnue;
}

/// Une phrase pour une ligne ou un message en bas de l'écran :
/// « La maison ne répond pas. » ou, avec [contexte],
/// « Téléchargement non lancé : la maison ne répond pas. »
String messageLisible(Object e, {String? contexte}) {
  final l = lireErreur(e);
  if (contexte == null) return '${l.titre}.';
  return '$contexte : ${_minuscule(l.titre)}.';
}

/// Une phrase qui se lit en français : un accent, des guillemets français ou
/// un mot courant. Sert à écarter « query required » ou
/// « type 'Null' is not a subtype… » sans écarter « Album introuvable. ».
@visibleForTesting
bool ressembleAuFrancais(String s) {
  final t = s.trim();
  if (t.isEmpty) return false;
  if (RegExp(r'[àâçéèêëîïôûùüÿœÀÂÇÉÈÊÎÔÛ«»’]').hasMatch(t)) return true;
  return RegExp(
    r'\b(le|la|les|un|une|des|du|ce|cet|cette|pas|plus|aucun|aucune|introuvable|inconnu|inconnue|invalide|requis|requise|manquant|manquante|impossible|trop)\b',
    caseSensitive: false,
  ).hasMatch(t);
}

String _sansPoint(String s) {
  var t = s.trim();
  while (t.endsWith('.')) {
    t = t.substring(0, t.length - 1);
  }
  return t;
}

String _minuscule(String s) {
  if (s.isEmpty) return s;
  // « GulliFY », « OHdio » : un sigle ou un nom propre garde sa majuscule.
  if (s.length > 1 && s[1].toUpperCase() == s[1] && s[1].toLowerCase() != s[1]) {
    return s;
  }
  return s[0].toLowerCase() + s.substring(1);
}

/// L'état d'erreur d'un écran ou d'une section : la mouette, la phrase,
/// l'indice et « Réessayer ».
///
/// [compacte] : pour une section de l'accueil (une rangée de 200 px) — petite
/// mouette à gauche, texte et bouton à droite.
class ErreurMouette extends StatelessWidget {
  const ErreurMouette({
    super.key,
    required this.erreur,
    this.onReessayer,
    this.compacte = false,
  });

  final Object erreur;
  final VoidCallback? onReessayer;
  final bool compacte;

  @override
  Widget build(BuildContext context) {
    final l = lireErreur(erreur);
    final bouton = onReessayer == null
        ? null
        : FilledButton.tonalIcon(
            onPressed: onReessayer,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Réessayer'),
          );
    if (!compacte) {
      return MascotEmpty(message: l.titre, hint: l.indice, action: bouton);
    }
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MascotMedallion(size: 48),
            const SizedBox(width: 16),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.titre,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                  if (l.indice != null)
                    Text(
                      l.indice!,
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  if (bouton != null) ...[const SizedBox(height: 8), bouton],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
