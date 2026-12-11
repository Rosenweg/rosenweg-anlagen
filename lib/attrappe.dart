// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'daten.dart';
import 'geraete/attrappe.dart';
import 'quelle.dart';

/// Antwortet wie die Kern-API (`/api/anlagen`), mit erfundenen Werten.
/// Fuer Tests, Bildschirmfotos und Entwicklung ohne Server
/// (--dart-define=RW_ATTRAPPE=1). Die Rechte folgen der echten API: ohne
/// Anmeldung nur die Solaranlage ohne Werte je Wohnung, Schalten nur [technik].
class Attrappe implements AnlagenQuelle {
  Attrappe({this.angemeldet = true, this.technik = false, this.schemaLader});

  final bool angemeldet;
  final bool technik;

  /// Schema-Bilder: Tests geben hier die Dateien aus test/fixtures, sonst ein
  /// kleines Bild.
  final Future<String> Function(String datei)? schemaLader;

  /// Geschaltet: (Anlage, Wert, Zustand) - fuer Tests.
  final schaltungen = <(String, String, bool)>[];

  /// Erzwungener Fehler fuer die naechste Abfrage der Liste (Tests).
  Object? listenFehler;

  /// Vorfuehr-Geraete (`/api/geraete`) mit denselben Rechten.
  late final geraete = GeraeteAttrappe(technik: technik);

  final _stroeme = <String, StreamController<Stand>>{};
  var _ww = false;
  var _luf = true;

  /// Dieselbe Attrappe ohne Anmeldung (Teil der App vor der Anmeldung).
  Attrappe offen() => Attrappe(angemeldet: false, schemaLader: schemaLader);

  /// Antworten der Haupt-API fuer die Sitzung: nur `auth/me`.
  Transport get transport => _AuthTransport(technik);

  /// Neuer Stand fuer die Zuschauer einer Anlage (Tests).
  void senden(Stand s) => _stroeme[s.id]?.add(s);

  Map<String, Object?> _kurz(String key, String label, String t, String einheit, [String? r]) =>
      {'key': key, 'label': label, 't': t, 'einheit': einheit, 'r': r};

  Map<String, Object?> _wert(String key, String label, String einheit, String gruppe,
          {String typ = 'zahl', String? hinweis, bool schaltbar = false}) =>
      {'key': key, 'label': label, 'einheit': einheit, 'typ': typ, 'gruppe': gruppe, 'hinweis': hinweis, 'schaltbar': schaltbar};

  Map<String, Object?> _w(Object? w, String t, {String? s, String? r}) => {'w': w, 't': t, 's': s, 'r': r};

  @override
  Future<AnlagenListe> liste() async {
    final f = listenFehler;
    if (f != null) {
      listenFehler = null;
      throw f;
    }
    return AnlagenListe.aus({
      'angemeldet': angemeldet,
      'anlagen': [
        {
          'id': 'solar-r9', 'name': 'Solaranlage Rosenweg 9', 'haus': 'r9', 'haus_name': 'Rosenweg 9',
          'status': 'ok', 'verbunden': true,
          'kurz': [_kurz('prod', 'Erzeugung', '4.2', 'kW'), _kurz('netz', 'Netz', '1.1', 'kW', 'Einspeisung'), _kurz('haus', 'Haus', '3.1', 'kW')],
        },
        if (angemeldet) ...[
          {
            'id': 'heizung-r9', 'name': 'Heizung Rosenweg 9', 'haus': 'r9', 'haus_name': 'Rosenweg 9',
            'status': 'warn', 'verbunden': true,
            'kurz': [_kurz('toben', 'Speicher oben', '58.3', '°C'), _kurz('tunten', 'Speicher unten', '31.0', '°C'), _kurz('heiz', 'Heizstab (PV-Überschuss)', '0.00', 'kW')],
          },
          {
            'id': 'enthaertung-r9', 'name': 'Enthärtung Rosenweg 9', 'haus': 'r9', 'haus_name': 'Rosenweg 9',
            'status': 'ok', 'verbunden': true,
            'kurz': [_kurz('bestand', 'Bestand', '14', 'Säcke'), _kurz('reichweite', 'Reichweite', '22', 'Wochen')],
          },
        ],
      ],
    });
  }

  @override
  Future<(AnlagenInfo, Stand)> anlage(String id) async {
    switch (id) {
      case 'solar-r9':
        final werte = <Map<String, Object?>>[
          _wert('prod', 'Erzeugung', 'kW', 'Erzeugung'),
          _wert('wr1', 'Wechselrichter 1', 'kW', 'Erzeugung'),
          _wert('wr2', 'Wechselrichter 2', 'kW', 'Erzeugung'),
          _wert('prod_heute', 'Erzeugung heute', 'kWh', 'Erzeugung'),
          _wert('haus', 'Hausverbrauch', 'kW', 'Haus'),
          _wert('netz', 'Netz', 'kW', 'Haus'),
          _wert('eigen', 'Eigenverbrauch', '%', 'Haus'),
          _wert('u_summe', 'Summe', 'kW', 'Überschuss-Verbraucher'),
          if (angemeldet) _wert('u_eg1', 'EG links', 'kW', 'Überschuss-Verbraucher'),
        ];
        return (
          AnlagenInfo.aus({
            'id': id, 'name': 'Solaranlage Rosenweg 9', 'haus': 'r9', 'haus_name': 'Rosenweg 9', 'beschreibung': 'Photovoltaik',
            'schema': _schema('solar-r9'), 'technik_link': null, 'mehr_nach_anmeldung': !angemeldet,
            'werte': werte, 'kurz': ['prod', 'netz', 'haus'],
          }),
          Stand.aus({
            'id': id, 'ts': DateTime.now().toUtc().toIso8601String(), 'verbunden': true, 'status': 'ok',
            'werte': {
              'prod': _w(4.2, '4.2'), 'wr1': _w(2.1, '2.1'), 'wr2': _w(2.1, '2.1'), 'prod_heute': _w(18.4, '18.4'),
              'haus': _w(3.1, '3.1'), 'netz': _w(-1.1, '1.1', r: 'Einspeisung'), 'eigen': _w(74, '74'), 'u_summe': _w(0.6, '0.6'),
              if (angemeldet) 'u_eg1': _w(0.3, '0.3'),
            },
          }),
        );
      case 'heizung-r9' when angemeldet:
        return (
          AnlagenInfo.aus({
            'id': id, 'name': 'Heizung Rosenweg 9', 'haus': 'r9', 'haus_name': 'Rosenweg 9', 'beschreibung': 'Heizungsraum',
            'schema': _schema('heizung-r9'), 'technik_link': technik ? 'https://heizung.example.org/' : null, 'mehr_nach_anmeldung': false,
            'werte': [
              _wert('toben', 'Speicher oben', '°C', 'Speicher'),
              _wert('tunten', 'Speicher unten', '°C', 'Speicher'),
              _wert('heiz', 'Heizstab (PV-Überschuss)', 'kW', 'Heizstab', hinweis: 'Nur Anzeige: SmartFox regelt per PV-Überschuss'),
              _wert('ww', 'Warmwasserpumpe', '', 'Warmwasserpumpe', typ: 'bool', schaltbar: technik),
              _wert('ww_w', 'Leistung', 'W', 'Warmwasserpumpe'),
              _wert('luf', 'Lüfter Heizraum', '', 'Lüfter Heizraum', typ: 'bool', schaltbar: technik),
              _wert('gas', 'Gaswarner', '', 'Gaswarner', typ: 'gas'),
              _wert('kl_t', 'Raumtemperatur', '°C', 'Raumklima'),
            ],
            'kurz': ['toben', 'tunten', 'heiz'],
          }),
          _heizungStand(),
        );
      case 'enthaertung-r9' when angemeldet:
        return (
          AnlagenInfo.aus({
            'id': id, 'name': 'Enthärtung Rosenweg 9', 'haus': 'r9', 'haus_name': 'Rosenweg 9', 'beschreibung': 'Salzvorrat',
            'schema': _schema('enthaertung-r9'), 'technik_link': null, 'mehr_nach_anmeldung': false,
            'werte': [
              _wert('bestand', 'Bestand', 'Säcke', 'Salzlager'),
              _wert('reichweite', 'Reichweite', 'Wochen', 'Verbrauch'),
              _wert('naechster', 'Nächster Sack etwa am', '', 'Verbrauch', typ: 'datum'),
            ],
            'kurz': ['bestand', 'reichweite'],
          }),
          Stand.aus({
            'id': id, 'ts': DateTime.now().toUtc().toIso8601String(), 'verbunden': true, 'status': 'ok',
            'werte': {'bestand': _w(14, '14'), 'reichweite': _w(22, '22'), 'naechster': _w('2027-02-14', '14.02.2027')},
          }),
        );
    }
    // wie die API: 401 ohne Anmeldung, 403 ohne Freigabe, sonst 404
    if (id == 'heizung-r9' || id == 'enthaertung-r9') throw NichtAngemeldet('Bitte anmelden.');
    throw ApiFehler(404, 'Anlage nicht gefunden');
  }

  Stand _heizungStand() => Stand.aus({
        'id': 'heizung-r9', 'ts': DateTime.now().toUtc().toIso8601String(), 'verbunden': true, 'status': 'warn',
        'werte': {
          'toben': _w(58.3, '58.3'), 'tunten': _w(31.0, '31.0'), 'heiz': _w(0.0, '0.00'),
          'ww': _w(_ww, _ww ? 'EIN' : 'AUS'), 'ww_w': _w(_ww ? 45 : 0, _ww ? '45.0' : '0.0'),
          'luf': _w(_luf, _luf ? 'EIN' : 'AUS'), 'gas': _w(false, 'NORMAL', s: 'ok'), 'kl_t': _w(24.5, '24.5', s: 'warn'),
        },
      });

  Map<String, Object?> _schema(String name) => {
        'datei': '/img/anlagen/$name.svg', 'breit': 1000, 'hoch': 600,
        'hochformat': {'datei': '/img/anlagen/$name-hoch.svg', 'breit': 400, 'hoch': 640},
      };

  @override
  Future<void> schalten(String id, String key, bool wert) async {
    if (!technik) throw KeineBerechtigung('Schalten ist der Technik vorbehalten.');
    schaltungen.add((id, key, wert));
    if (key == 'ww') _ww = wert;
    if (key == 'luf') _luf = wert;
    senden(_heizungStand());
  }

  @override
  Stream<Stand> live(String id) {
    late final StreamController<Stand> c;
    c = _stroeme[id] = StreamController<Stand>.broadcast();
    return c.stream;
  }

  @override
  Future<String> schema(String datei) async {
    final l = schemaLader;
    if (l != null) return l(datei);
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 600"><rect class="card" x="20" y="20" width="300" height="100" rx="8"/>'
        '<text x="40" y="80" class="val" font-size="22"><tspan data-wert="prod">–</tspan><tspan class="unit" dx="3">kW</tspan></text></svg>';
  }
}

class _AuthTransport implements Transport {
  _AuthTransport(this.technik);
  final bool technik;

  @override
  Future<ApiAntwort> senden(String methode, String pfad, {Object? koerper}) async {
    if (pfad == '/api/auth/me') {
      return (
        status: 200,
        json: {
          'user': {
            'id': 7, 'username': 'erika.muster', 'name': 'Erika Muster', 'email': 'erika.muster@example.org', 'role': 'user',
            'groups': ['r9-bewohner', if (technik) 'technik'], 'permissions': <String, String>{},
          }
        },
      );
    }
    return (status: 404, json: {'error': 'Nicht gefunden: $methode $pfad'});
  }
}
