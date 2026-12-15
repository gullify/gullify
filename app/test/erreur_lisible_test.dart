// Les erreurs dites en mots simples (widgets/erreur_lisible.dart) : jamais
// « ApiException(network): The connection errored… » à l'écran.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gullify/api/api_client.dart';
import 'package:gullify/widgets/erreur_lisible.dart';

void main() {
  tearDown(() => ReseauTelephone.sansReseau = null);

  group('lireErreur', () {
    test('réseau coupé = la maison ne répond pas', () {
      final l = lireErreur(ApiException('network', 'The connection errored'));
      expect(l.titre, 'La maison ne répond pas');
      expect(l.reseau, isTrue);
      expect(l.indice, isNot(contains('connection')));
    });

    test('téléphone sans réseau = on le dit', () {
      ReseauTelephone.sansReseau = true;
      expect(lireErreur(ApiException('network', 'x')).titre,
          'Ton téléphone n’a pas de réseau');
      expect(lireErreur(TimeoutException('x')).titre,
          'Ton téléphone n’a pas de réseau');
    });

    test('Dio et délai dépassé = la maison', () {
      final dio = DioException(
        requestOptions: RequestOptions(path: '/'),
        type: DioExceptionType.connectionTimeout,
      );
      expect(lireErreur(dio), ErreurLisible.maison);
      expect(lireErreur(TimeoutException('x')), ErreurLisible.maison);
    });

    test('session expirée', () {
      expect(lireErreur(ApiException('unauthenticated', 'Session expired')),
          ErreurLisible.session);
      expect(lireErreur(ApiException('x', 'y', statusCode: 401)),
          ErreurLisible.session);
    });

    test('réponse illisible = la maison a eu un souci', () {
      expect(
        lireErreur(ApiException('bad_response',
            'Unexpected response from server (HTTP 500)', statusCode: 500)),
        ErreurLisible.deTravers,
      );
      expect(lireErreur(ApiException('bad_legacy_response', '<b>Fatal</b>')),
          ErreurLisible.deTravers);
    });

    test('le message français du serveur est gardé', () {
      expect(lireErreur(ApiException('album', 'Album introuvable.')).titre,
          'Album introuvable');
      expect(
        lireErreur(ApiException('legacy_error', 'Rien à télécharger.')).titre,
        'Rien à télécharger',
      );
    });

    test('un vieux message anglais ne passe pas', () {
      expect(lireErreur(ApiException('legacy_error', 'query required')),
          ErreurLisible.inconnue);
      expect(lireErreur(ApiException('legacy_error', 'Server error',
          statusCode: 500)), ErreurLisible.deTravers);
    });

    test('nos propres phrases passent, le jargon Dart non', () {
      expect(lireErreur(StateError('Rien à envoyer : la file est vide.')).titre,
          'Rien à envoyer : la file est vide');
      expect(lireErreur(Exception('Pas assez de titres')).titre,
          'Pas assez de titres');
      expect(
          lireErreur(TypeError()), ErreurLisible.inconnue);
      expect(lireErreur(StateError('apiClientProvider read before server')),
          ErreurLisible.inconnue);
    });
  });

  group('messageLisible', () {
    test('une phrase', () {
      expect(messageLisible(ApiException('network', 'x')),
          'La maison ne répond pas.');
    });

    test('avec un contexte', () {
      expect(
        messageLisible(ApiException('network', 'x'),
            contexte: 'Téléchargement non lancé'),
        'Téléchargement non lancé : la maison ne répond pas.',
      );
    });

    test('un nom propre garde sa majuscule', () {
      expect(
        messageLisible(ApiException('not_gullify', 'This server does not…'),
            contexte: 'Connexion impossible'),
        'Connexion impossible : ce n’est pas un serveur GulliFY.',
      );
      expect(
        messageLisible(StateError('OHdio est fermé'), contexte: 'Lecture'),
        'Lecture : OHdio est fermé.',
      );
    });
  });

  testWidgets('ErreurMouette : la mouette, la phrase et Réessayer',
      (tester) async {
    var essais = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ErreurMouette(
          erreur: ApiException('network', 'The connection errored'),
          onReessayer: () => essais++,
        ),
      ),
    ));
    expect(find.text('La maison ne répond pas'), findsOneWidget);
    expect(find.textContaining('connection'), findsNothing);
    expect(find.textContaining('ApiException'), findsNothing);
    await tester.tap(find.text('Réessayer'));
    expect(essais, 1);
  });

  testWidgets('ErreurMouette compacte tient dans une rangée de l’accueil',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: 208,
          child: ErreurMouette(
            erreur: ApiException('network', 'x'),
            onReessayer: () {},
            compacte: true,
          ),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(find.text('Réessayer'), findsOneWidget);
  });
}
