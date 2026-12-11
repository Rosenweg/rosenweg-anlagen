// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'daten.dart';

/// Woher die App ihre Daten holt: nur die Kern-API der Website
/// (`/api/anlagen`, `/:id`, `/:id/live`, `POST /:id/schalten`) und die
/// Schema-Bilder der Website. Rechte und Datenschutz entscheidet die API;
/// die App filtert nie selbst. Austauschbar fuer Tests ([Attrappe]).
abstract class AnlagenQuelle {
  Future<AnlagenListe> liste();

  /// Register-Eintrag und Stand. Wirft [NichtAngemeldet] (401, ohne
  /// Anmeldung nicht sichtbar), [KeineBerechtigung] (403) oder [ApiFehler] 404.
  Future<(AnlagenInfo, Stand)> anlage(String id);

  /// `POST /api/anlagen/:id/schalten`; die API prueft, ob die Person schalten darf.
  Future<void> schalten(String id, String key, bool wert);

  /// Live-Staende (Server-Sent Events, alle 3 s; Rueckfall: Abfrage). Endet nie
  /// von selbst, nur durch Abbestellen. Bei Verbindungsverlust kommt der
  /// letzte Stand mit [Stand.getrennt].
  Stream<Stand> live(String id);

  /// Text eines Schema-Bilds (`/img/anlagen/…svg`).
  Future<String> schema(String datei);
}

/// Anfragen ohne Anmeldung: wie die Website ohne Kopf `Authorization`
/// (die API zeigt dann die offene Solaranlage). [HttpTransport] der Basis
/// verlangt immer ein Token, deshalb hier eigener Transport.
class OffenerTransport implements Transport {
  OffenerTransport({required this.basis, http.Client? client}) : client = client ?? http.Client();
  final String basis;
  final http.Client client;

  @override
  Future<ApiAntwort> senden(String methode, String pfad, {Object? koerper}) => jsonAnfrage(
        client,
        'API $methode $pfad (offen)',
        () => http.Request(methode, Uri.parse('$basis$pfad'))..headers['Accept'] = 'application/json',
        versuche: methode == 'GET' ? 3 : 1,
      );
}

/// Die echte Quelle: Haupt-API und Website.
///
/// [token] liefert das Token der Anmeldung (null = keins, dann offen oder
/// geteiltes Telefon). Live per Server-Sent Events mit dem Token; ohne Token
/// (geteiltes Telefon: die Anfragen gehen ueber Rosenweg Geraet) und bei jedem
/// Abbruch per Abfrage alle 3 s.
class HttpAnlagenQuelle implements AnlagenQuelle {
  HttpAnlagenQuelle({
    required this.api,
    required this.basis,
    this.token,
    this.sse = true,
    http.Client? client,
    this.takt = const Duration(seconds: 3),
  }) : _client = client ?? http.Client();

  final RosenwegApi api;

  /// Adresse der Website (Konfig `api`, z. B. https://rosenweg4303.ch).
  final String basis;
  final Future<String?> Function()? token;

  /// false auf geteilten Telefonen: nur Abfrage.
  final bool sse;
  final Duration takt;
  final http.Client _client;
  final _schemas = <String, String>{};

  /// Zaehler fuer `?v=` der Schema-Bilder: die Website zaehlt ihn bei jeder
  /// Aenderung an `img/anlagen/*.svg` hoch (anlagen.html, `SCHEMA_V`), weil
  /// sie 7 Tage zwischengespeichert werden. Hier nur zur Bestaetigung der
  /// Fassung: in der App liegt das Bild ohnehin nur im Speicher.
  static const schemaVersion = 2;

  @override
  Future<AnlagenListe> liste() async => AnlagenListe.aus(await api.get('/api/anlagen'));

  @override
  Future<(AnlagenInfo, Stand)> anlage(String id) async {
    final j = await api.objekt('/api/anlagen/${Uri.encodeComponent(id)}');
    return (AnlagenInfo.aus(j['anlage']), Stand.aus(j['stand']));
  }

  @override
  Future<void> schalten(String id, String key, bool wert) async {
    await api.post('/api/anlagen/${Uri.encodeComponent(id)}/schalten', {'key': key, 'wert': wert});
  }

  @override
  Future<String> schema(String datei) async {
    final g = _schemas[datei];
    if (g != null) return g;
    final uri = Uri.parse('$basis$datei${datei.contains('?') ? '&' : '?'}v=$schemaVersion');
    final a = await _client.get(uri).timeout(const Duration(seconds: 20));
    if (a.statusCode != 200) throw ApiFehler(a.statusCode, 'Das Schema konnte nicht geladen werden.');
    return _schemas[datei] = utf8.decode(a.bodyBytes);
  }

  @override
  Stream<Stand> live(String id) async* {
    Stand? letzter;
    var warte = 2;
    while (true) {
      if (sse) {
        try {
          await for (final s in _strom(id)) {
            warte = 2;
            yield letzter = s;
          }
        } on NichtAngemeldet {
          rethrow;
        } catch (e) {
          Protokoll.schreiben('Anlagen: Live $id', e);
        }
      }
      // Kein Strom (oder abgebrochen): per Abfrage weiter, bei Strom 30 s lang, dann wieder Strom.
      final ende = sse ? DateTime.now().add(const Duration(seconds: 30)) : null;
      while (ende == null || DateTime.now().isBefore(ende)) {
        try {
          final (_, s) = await anlage(id);
          warte = 2;
          yield letzter = s;
          await Future<void>.delayed(takt);
        } on NichtAngemeldet {
          rethrow;
        } catch (e) {
          Protokoll.schreiben('Anlagen: Abfrage $id', e);
          if (letzter != null && letzter.verbunden) yield letzter = letzter.getrennt();
          await Future<void>.delayed(Duration(seconds: warte));
          warte = (warte * 2).clamp(2, 15);
        }
      }
    }
  }

  /// Server-Sent Events von `/api/anlagen/:id/live`. Endet beim Abbruch der
  /// Verbindung oder wenn 12 s nichts kommt (die API sendet alle 3 s).
  Stream<Stand> _strom(String id) async* {
    final t = await token?.call();
    final r = http.Request('GET', Uri.parse('$basis/api/anlagen/${Uri.encodeComponent(id)}/live'))
      ..headers['Accept'] = 'text/event-stream'
      ..headers['Cache-Control'] = 'no-cache';
    if (t != null) r.headers['Authorization'] = 'Bearer $t';
    final a = await _client.send(r).timeout(const Duration(seconds: 15));
    if (a.statusCode == 401) throw NichtAngemeldet();
    if (a.statusCode != 200) throw ApiFehler(a.statusCode, 'Live nicht verfügbar (${a.statusCode}).');
    var puffer = '';
    await for (final stueck in a.stream.transform(utf8.decoder).timeout(const Duration(seconds: 12))) {
      puffer += stueck.replaceAll('\r\n', '\n');
      final teile = puffer.split('\n\n');
      puffer = teile.removeLast();
      for (final block in teile) {
        final s = standAusBlock(block);
        if (s != null) yield s;
      }
    }
  }

  /// Ein Block der Ereignisse (`event: stand`, `data: {…}`); defekte werden uebergangen.
  static Stand? standAusBlock(String block) {
    final daten = [for (final z in block.split('\n')) if (z.startsWith('data:')) z.substring(5).trimLeft()];
    if (daten.isEmpty) return null;
    try {
      return Stand.aus(jsonDecode(daten.join('\n')));
    } on FormatException {
      return null;
    }
  }
}
