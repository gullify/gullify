import 'api_client.dart';

/// Où l'on en est dans un livre audio (serveur 1.26.0) : la piste, la
/// position dans cette piste, la vitesse choisie pour CE livre.
class LivreProgression {
  const LivreProgression({
    this.piste = 0,
    this.position = 0,
    this.vitesse = 1,
    this.termine = false,
    this.lu = 0,
    this.pourcent = 0,
  });

  factory LivreProgression.fromJson(Map<String, dynamic> json) =>
      LivreProgression(
        piste: (json['piste'] as num?)?.toInt() ?? 0,
        position: (json['position'] as num?)?.toDouble() ?? 0,
        vitesse: (json['vitesse'] as num?)?.toDouble() ?? 1,
        termine: json['termine'] == true,
        lu: (json['lu'] as num?)?.toInt() ?? 0,
        pourcent: (json['pourcent'] as num?)?.toInt() ?? 0,
      );

  final int piste;

  /// En secondes, dans la piste.
  final double position;
  final double vitesse;
  final bool termine;

  /// Secondes lues depuis le début du livre.
  final int lu;
  final int pourcent;

  bool get commence => !termine && (piste > 0 || position > 0);
}

/// Un livre de la bibliothèque (dossier « Livres audio » de la personne).
class Livre {
  const Livre({
    required this.id,
    required this.titre,
    this.auteur,
    this.lecteur,
    this.langue,
    this.duree = 0,
    this.nbChapitres = 0,
    this.nbPistes = 0,
    this.source = 'fichiers',
    this.sourceId,
    this.couverture,
    this.progression,
  });

  factory Livre.fromJson(Map<String, dynamic> json) => Livre(
        id: (json['id'] as num?)?.toInt() ?? 0,
        titre: json['titre'] as String? ?? '',
        auteur: json['auteur'] as String?,
        lecteur: json['lecteur'] as String?,
        langue: json['langue'] as String?,
        duree: (json['duree'] as num?)?.toInt() ?? 0,
        nbChapitres: (json['nb_chapitres'] as num?)?.toInt() ?? 0,
        nbPistes: (json['nb_pistes'] as num?)?.toInt() ?? 0,
        source: json['source'] as String? ?? 'fichiers',
        sourceId: json['source_id'] as String?,
        couverture: json['couverture'] as String?,
        progression: json['progression'] is Map<String, dynamic>
            ? LivreProgression.fromJson(
                json['progression'] as Map<String, dynamic>)
            : null,
      );

  final int id;
  final String titre;
  final String? auteur;
  final String? lecteur;
  final String? langue;

  /// Durée totale, en secondes.
  final int duree;
  final int nbChapitres;
  final int nbPistes;

  /// `fichiers` (posé par la personne) ou `librivox` (téléchargé d'ici).
  final String source;
  final String? sourceId;

  /// Relative à la racine du serveur.
  final String? couverture;
  final LivreProgression? progression;

  bool get deLibrivox => source == 'librivox';

  /// Radio-Canada OHdio : écoute en ligne seulement (rien sur le serveur ni
  /// sur le téléphone).
  bool get deOhdio => source == 'ohdio';
  bool get enCours => progression?.commence ?? false;
  bool get termine => progression?.termine ?? false;

  /// Ce qu'il reste à écouter, en secondes, à vitesse normale.
  int get reste => (duree - (progression?.lu ?? 0)).clamp(0, duree);
}

class LivrePiste {
  const LivrePiste({
    required this.rang,
    required this.chemin,
    required this.titre,
    this.duree = 0,
    this.url,
    this.urlWeb,
  });

  factory LivrePiste.fromJson(Map<String, dynamic> json) => LivrePiste(
        rang: (json['rang'] as num?)?.toInt() ?? 0,
        chemin: json['chemin'] as String? ?? '',
        titre: json['titre'] as String? ?? '',
        duree: (json['duree'] as num?)?.toDouble() ?? 0,
        url: json['url'] as String?,
        urlWeb: json['url_web'] as String?,
      );

  final int rang;
  final String chemin;
  final String titre;
  final double duree;

  /// Une piste OHdio s'écoute chez Radio-Canada : la liste HLS (Android) et,
  /// quand il existe, le fichier AAC entier (le web n'a pas de HLS partout).
  final String? url;
  final String? urlWeb;
}

/// Un chapitre : un fichier entier, ou un repère dans un M4B.
class LivreChapitre {
  const LivreChapitre({
    required this.rang,
    required this.piste,
    required this.debut,
    required this.titre,
    this.fin,
  });

  factory LivreChapitre.fromJson(Map<String, dynamic> json) => LivreChapitre(
        rang: (json['rang'] as num?)?.toInt() ?? 0,
        piste: (json['piste'] as num?)?.toInt() ?? 0,
        debut: (json['debut'] as num?)?.toDouble() ?? 0,
        fin: (json['fin'] as num?)?.toDouble(),
        titre: json['titre'] as String? ?? '',
      );

  final int rang;
  final int piste;

  /// Secondes dans la piste.
  final double debut;
  final double? fin;
  final String titre;
}

class LivreDetail {
  const LivreDetail({
    required this.livre,
    this.description,
    this.pistes = const [],
    this.chapitres = const [],
  });

  factory LivreDetail.fromJson(Map<String, dynamic> json) => LivreDetail(
        livre: Livre.fromJson(json),
        description: json['description'] as String?,
        pistes: [
          for (final p in (json['pistes'] as List? ?? const []))
            LivrePiste.fromJson(p as Map<String, dynamic>),
        ],
        chapitres: [
          for (final c in (json['chapitres'] as List? ?? const []))
            LivreChapitre.fromJson(c as Map<String, dynamic>),
        ],
      );

  final Livre livre;
  final String? description;
  final List<LivrePiste> pistes;
  final List<LivreChapitre> chapitres;

  /// Le chapitre qui contient cette position (piste + secondes).
  int chapitreA(int piste, double position) {
    var trouve = 0;
    for (var i = 0; i < chapitres.length; i++) {
      final c = chapitres[i];
      if (c.piste < piste || (c.piste == piste && c.debut <= position + 0.5)) {
        trouve = i;
      } else {
        break;
      }
    }
    return trouve;
  }
}

/// Un livre du catalogue LibriVox.
class LibrivoxLivre {
  const LibrivoxLivre({
    required this.id,
    required this.titre,
    this.auteur = '',
    this.langue = '',
    this.duree = 0,
    this.sections = 0,
    this.annee,
    this.couverture,
    this.livreId,
    this.telechargement,
    this.description = '',
    this.lecteurs = '',
    this.liste = const [],
  });

  factory LibrivoxLivre.fromJson(Map<String, dynamic> json) => LibrivoxLivre(
        id: (json['id'] as num?)?.toInt() ?? 0,
        titre: json['titre'] as String? ?? '',
        auteur: json['auteur'] as String? ?? '',
        langue: json['langue'] as String? ?? '',
        duree: (json['duree'] as num?)?.toInt() ?? 0,
        sections: (json['sections'] as num?)?.toInt() ?? 0,
        annee: json['annee'] as String?,
        couverture: json['couverture'] as String?,
        livreId: (json['livre_id'] as num?)?.toInt(),
        telechargement: json['telechargement'] as String?,
        description: json['description'] as String? ?? '',
        lecteurs: json['lecteurs'] as String? ?? '',
        liste: [
          for (final s in (json['liste'] as List? ?? const []))
            (
              titre: (s as Map)['titre'] as String? ?? '',
              duree: (s['duree'] as num?)?.toInt() ?? 0,
            ),
        ],
      );

  final int id;
  final String titre;
  final String auteur;
  final String langue;
  final int duree;
  final int sections;
  final String? annee;

  /// Adresse publique (archive.org).
  final String? couverture;

  /// Déjà dans la bibliothèque : son id de livre.
  final int? livreId;

  /// `en_cours`, `fini`, `erreur`, `annule` ou null.
  final String? telechargement;

  // La fiche seulement :
  final String description;
  final String lecteurs;
  final List<({String titre, int duree})> liste;
}

class LibrivoxRecherche {
  const LibrivoxRecherche({
    this.livres = const [],
    this.total = 0,
    this.catalogue = true,
  });

  final List<LibrivoxLivre> livres;
  final int total;

  /// Faux tant que le serveur prépare le catalogue (premier usage) : les
  /// résultats viennent alors d'une recherche directe, plus pauvre.
  final bool catalogue;
}

/// Un livre de Radio-Canada OHdio (catalogue ou fiche).
class OhdioLivre {
  const OhdioLivre({
    required this.id,
    required this.titre,
    this.auteur = '',
    this.genre,
    this.couverture,
    this.vedette = false,
    this.livreId,
    this.lecteur = '',
    this.description = '',
    this.duree = 0,
    this.parties = const [],
  });

  factory OhdioLivre.fromJson(Map<String, dynamic> json) => OhdioLivre(
        id: (json['id'] as num?)?.toInt() ?? 0,
        titre: json['titre'] as String? ?? '',
        auteur: json['auteur'] as String? ?? '',
        genre: json['genre'] as String?,
        couverture: json['couverture'] as String?,
        vedette: json['vedette'] == true,
        livreId: (json['livre_id'] as num?)?.toInt(),
        lecteur: json['lecteur'] as String? ?? '',
        description: json['description'] as String? ?? '',
        duree: (json['duree'] as num?)?.toInt() ?? 0,
        parties: [
          for (final p in (json['parties'] as List? ?? const []))
            (
              titre: (p as Map)['titre'] as String? ?? '',
              duree: (p['duree'] as num?)?.toInt() ?? 0,
            ),
        ],
      );

  final int id;
  final String titre;
  final String auteur;
  final String? genre;

  /// Adresse publique (images.radio-canada.ca).
  final String? couverture;
  final bool vedette;

  /// Déjà dans mes livres : son id de livre.
  final int? livreId;

  // La fiche seulement :
  final String lecteur;
  final String description;
  final int duree;
  final List<({String titre, int duree})> parties;
}

class OhdioRecherche {
  const OhdioRecherche({
    this.livres = const [],
    this.total = 0,
    this.disponible = true,
  });

  final List<OhdioLivre> livres;
  final int total;

  /// Faux quand Radio-Canada ne répond pas (et que le serveur n'a rien gardé).
  final bool disponible;
}

/// Un téléchargement LibriVox, vu du serveur.
class LibrivoxTravail {
  const LibrivoxTravail({
    required this.id,
    this.titre = '',
    this.auteur = '',
    this.couverture,
    this.etat = 'en_cours',
    this.fait = 0,
    this.total = 0,
    this.livreId,
    this.erreur,
  });

  factory LibrivoxTravail.fromJson(Map<String, dynamic> json) =>
      LibrivoxTravail(
        id: (json['id'] as num?)?.toInt() ?? 0,
        titre: json['titre'] as String? ?? '',
        auteur: json['auteur'] as String? ?? '',
        couverture: json['couverture'] as String?,
        etat: json['etat'] as String? ?? 'en_cours',
        fait: (json['fait'] as num?)?.toInt() ?? 0,
        total: (json['total'] as num?)?.toInt() ?? 0,
        livreId: (json['livre_id'] as num?)?.toInt(),
        erreur: json['erreur'] as String?,
      );

  final int id;
  final String titre;
  final String auteur;
  final String? couverture;
  final String etat;
  final int fait;
  final int total;
  final int? livreId;
  final String? erreur;

  bool get enCours => etat == 'en_cours';
  double get avance => total <= 0 ? 0 : (fait / total).clamp(0.0, 1.0);
}

class LivresRepository {
  LivresRepository(this._client);

  final ApiClient _client;

  static const _endpoint = 'livres.php';

  Future<List<Livre>> lister() async =>
      _list(await _client.get(_endpoint, query: {'action': 'lister'}),
          Livre.fromJson);

  Future<List<Livre>> enCours({int max = 5}) async => _list(
      await _client.get(_endpoint, query: {'action': 'en_cours', 'max': max}),
      Livre.fromJson);

  Future<LivreDetail> detail(int id) async =>
      LivreDetail.fromJson(await detailBrut(id));

  /// La fiche telle que le serveur la rend : gardée telle quelle avec un
  /// livre téléchargé sur le téléphone.
  Future<Map<String, dynamic>> detailBrut(int id) async =>
      await _client.get(_endpoint, query: {'action': 'detail', 'id': id})
          as Map<String, dynamic>;

  Future<void> sauverProgression(
    int id, {
    required int piste,
    required double position,
    required double vitesse,
    bool termine = false,
  }) =>
      _client.post(
        _endpoint,
        query: {'action': 'progression'},
        body: {
          'id': id,
          'piste': piste,
          'position': double.parse(position.toStringAsFixed(1)),
          'vitesse': vitesse,
          'termine': termine,
        },
      );

  /// « Recommencer » : la progression est oubliée.
  Future<void> oublier(int id) =>
      _client.post(_endpoint, query: {'action': 'oublier'}, body: {'id': id});

  Future<void> scanner() =>
      _client.post(_endpoint, query: {'action': 'scanner'});

  /// Retire un livre téléchargé de LibriVox (ses fichiers compris), ou un
  /// livre OHdio de la liste.
  Future<void> supprimer(int id) =>
      _client.post(_endpoint, query: {'action': 'supprimer'}, body: {'id': id});

  Future<LibrivoxRecherche> librivoxChercher(
    String q, {
    bool toutesLangues = false,
    int offset = 0,
  }) async {
    final data = await _client.get(_endpoint, query: {
      'action': 'librivox_chercher',
      'q': q,
      'langue': toutesLangues ? 'toutes' : 'fr',
      'offset': offset,
    }) as Map<String, dynamic>;
    return LibrivoxRecherche(
      livres: _list(data['livres'], LibrivoxLivre.fromJson),
      total: (data['total'] as num?)?.toInt() ?? 0,
      catalogue: data['catalogue'] != false,
    );
  }

  Future<LibrivoxLivre> librivoxLivre(int id) async => LibrivoxLivre.fromJson(
        await _client.get(_endpoint, query: {'action': 'librivox_livre', 'id': id})
            as Map<String, dynamic>,
      );

  Future<LibrivoxTravail> librivoxTelecharger(int id) async =>
      LibrivoxTravail.fromJson(await _client.post(
        _endpoint,
        query: {'action': 'librivox_telecharger'},
        body: {'id': id},
      ) as Map<String, dynamic>);

  Future<List<LibrivoxTravail>> librivoxTravaux() async => _list(
      await _client.get(_endpoint, query: {'action': 'librivox_travaux'}),
      LibrivoxTravail.fromJson);

  Future<void> librivoxAnnuler(int id) => _client.post(
        _endpoint,
        query: {'action': 'librivox_annuler'},
        body: {'id': id},
      );

  Future<OhdioRecherche> ohdioChercher(String q,
      {int offset = 0, int max = 40}) async {
    final data = await _client.get(_endpoint, query: {
      'action': 'ohdio_chercher',
      'q': q,
      'offset': offset,
      'max': max,
    }) as Map<String, dynamic>;
    return OhdioRecherche(
      livres: _list(data['livres'], OhdioLivre.fromJson),
      total: (data['total'] as num?)?.toInt() ?? 0,
      disponible: data['disponible'] != false,
    );
  }

  Future<OhdioLivre> ohdioLivre(int id) async => OhdioLivre.fromJson(
        await _client.get(_endpoint, query: {'action': 'ohdio_livre', 'id': id})
            as Map<String, dynamic>,
      );

  /// Ajoute un livre OHdio à mes livres (ou le retrouve) : rend son id.
  Future<int> ohdioAjouter(int id) async {
    final data = await _client.post(
      _endpoint,
      query: {'action': 'ohdio_ajouter'},
      body: {'id': id},
    ) as Map<String, dynamic>;
    return (data['livre_id'] as num).toInt();
  }

  /// L'adresse d'écoute d'une piste (stream.php, comme un titre).
  String pisteUrl(String chemin) => _client
      .mediaUrl('stream.php?path=${Uri.encodeQueryComponent(chemin)}');

  /// L'adresse d'une pochette : relative au serveur (bibliothèque, jeton dans
  /// l'adresse pour Android Auto et la notification) ou publique (LibriVox).
  String? couvertureUrl(String? couverture) {
    if (couverture == null || couverture.isEmpty) return null;
    if (couverture.startsWith('http')) return couverture;
    return _client.mediaUrl(couverture);
  }

  static List<T> _list<T>(
    dynamic data,
    T Function(Map<String, dynamic>) fromJson,
  ) =>
      [
        for (final e in (data as List? ?? const []))
          if (e is Map<String, dynamic>) fromJson(e),
      ];
}
