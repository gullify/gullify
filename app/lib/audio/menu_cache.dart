import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Le dernier menu Android Auto qui a marché, catégorie par catégorie.
///
/// Une coupure de réseau d'un instant (un tunnel, un coin de rang) ne doit
/// plus vider l'écran de la voiture : tant qu'on a une réponse d'avant, c'est
/// elle qu'on resert, et la catégorie se rafraîchit d'elle-même au retour du
/// signal. L'accueil (et donc « Pour toi ») est aussi gardé sur le disque :
/// une app relancée dans un stationnement sans réseau le retrouve entier.
class MenuCache {
  MenuCache({this.persistes = const {}});

  /// Les catégories écrites sur le disque. Les autres vivent en mémoire.
  final Set<String> persistes;

  final _memoire = <String, List<MediaItem>>{};
  bool _lu = false;
  File? _fichier;
  Future<void> _ecritures = Future<void>.value();

  /// Le dossier, posé par les essais (sans plugin de dossiers).
  @visibleForTesting
  Directory? dossier;

  Future<File?> _file() async {
    if (_fichier != null) return _fichier;
    if (kIsWeb) return null;
    try {
      final d = dossier ?? await getApplicationDocumentsDirectory();
      return _fichier = File('${d.path}/aa_menu.json');
    } catch (_) {
      return null; // pas de dossier hors téléphone : la mémoire suffit
    }
  }

  Future<void> _lire() async {
    if (_lu) return;
    _lu = true;
    try {
      final f = await _file();
      if (f == null || !f.existsSync()) return;
      final json = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      json.forEach((cle, liste) {
        _memoire.putIfAbsent(cle, () => [
              for (final m in liste as List)
                _depuisJson(m as Map<String, dynamic>),
            ]);
      });
    } catch (_) {
      // Fichier abîmé : on repart de rien, il sera réécrit au prochain succès.
    }
  }

  /// La dernière réponse réussie pour cette catégorie, ou `null`.
  Future<List<MediaItem>?> lire(String id) async {
    if (!_memoire.containsKey(id) && persistes.contains(id)) await _lire();
    return _memoire[id];
  }

  /// Retient une réponse réussie. Une liste vide ne remplace rien : c'est
  /// souvent le signe d'un serveur qui répond à moitié.
  void retenir(String id, List<MediaItem> items) {
    if (items.isEmpty) return;
    _memoire[id] = List.unmodifiable(items);
    if (persistes.contains(id)) _ecrire();
  }

  /// Oublie tout (déconnexion, changement de serveur ou de mode).
  Future<void> oublier() async {
    _memoire.clear();
    _lu = true;
    try {
      final f = await _file();
      if (f != null && f.existsSync()) await f.delete();
    } catch (_) {}
  }

  void _ecrire() {
    final contenu = {
      for (final id in persistes)
        if (_memoire[id] != null)
          id: [for (final m in _memoire[id]!) _versJson(m)],
    };
    _ecritures = _ecritures.then((_) async {
      try {
        final f = await _file();
        await f?.writeAsString(jsonEncode(contenu));
      } catch (_) {}
    });
  }

  static Map<String, dynamic> _versJson(MediaItem m) => {
        'id': m.id,
        'title': m.title,
        if (m.artist != null) 'artist': m.artist,
        if (m.album != null) 'album': m.album,
        if (m.artUri != null) 'artUri': m.artUri.toString(),
        if (m.duration != null) 'ms': m.duration!.inMilliseconds,
        'playable': m.playable,
        if (m.extras != null) 'extras': _extrasJson(m.extras!),
      };

  /// Seules les valeurs simples passent (les « extras » d'Android Auto le
  /// sont toutes : sections, styles de grille, progression).
  static Map<String, dynamic> _extrasJson(Map<String, dynamic> e) => {
        for (final MapEntry(:key, :value) in e.entries)
          if (value is String || value is num || value is bool) key: value,
      };

  static MediaItem _depuisJson(Map<String, dynamic> j) => MediaItem(
        id: j['id'] as String,
        title: j['title'] as String,
        artist: j['artist'] as String?,
        album: j['album'] as String?,
        artUri: j['artUri'] == null ? null : Uri.tryParse(j['artUri'] as String),
        duration: j['ms'] == null ? null : Duration(milliseconds: j['ms'] as int),
        playable: j['playable'] as bool? ?? false,
        extras: (j['extras'] as Map?)?.cast<String, dynamic>(),
      );

  /// Pour les essais : attend la fin des écritures.
  @visibleForTesting
  Future<void> ecrituresFinies() => _ecritures;
}
