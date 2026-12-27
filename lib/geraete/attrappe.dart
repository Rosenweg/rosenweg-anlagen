// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'daten.dart';
import 'quelle.dart';

/// Antwortet wie die Kern-API (`/api/geraete`), mit erfundenen Werten
/// (Tests, Bildschirmfotos, --dart-define=RW_ATTRAPPE=1). Rechte wie
/// vereinbart: die Geraete in R9 schalten R9-Bewohner und Technik, das Licht
/// in R2 nur R2-Bewohner und Technik (die Vorfuehr-Person wohnt in R9).
class GeraeteAttrappe implements GeraeteQuelle {
  GeraeteAttrappe({this.technik = false, this.alleArten = false});

  final bool technik;

  /// Zusaetzlich ein Geraet mit Licht und Rollladen (nur Tests; im Register
  /// gibt es noch keins).
  final bool alleArten;

  /// Bedient: (Geraet, Komponente, Koerper) - fuer Tests.
  final bedienungen = <(String, String, Map<String, Object?>)>[];

  /// Geschaltet: (Geraet, an) - fuer Tests.
  final schaltungen = <(String, bool)>[];

  /// Erzwungener Fehler fuer das naechste Schalten (Tests), z. B.
  /// `ApiFehler(502, 'Das Gerät antwortet nicht.')`.
  Object? schaltFehler;

  final _geraete = <String, Map<String, Object?>>{
    'luefter-heizraum-r9': {
      'id': 'luefter-heizraum-r9', 'name': 'Lüfter Heizungsraum', 'haus': 'r9', 'ort': 'Heizungsraum',
      'typ': 'schalter', 'an': true, 'leistung_w': 38.0, 'erreichbar': true, 'gruppe': 'r9', 'ueber': 'shelly', 'hauptschalter': 'switch:0',
      'komponenten': [
        {'key': 'switch:0', 'art': 'schalter', 'name': 'Lüfter', 'bedienbar': true, 'an': true, 'leistung_w': 38.0, 'energie_kwh': 112.4, 'temperatur_c': 41.2},
        {'key': 'script:1', 'art': 'skript', 'name': 'Nachlauf', 'bedienbar': true, 'laeuft': true, 'fehler': null, 'technik': true},
      ],
    },
    'heizkessel-r9': {
      'id': 'heizkessel-r9', 'name': 'Heizkessel', 'haus': 'r9', 'ort': 'Heizungsraum',
      'typ': 'schalter', 'an': false, 'leistung_w': 0.0, 'erreichbar': true, 'gruppe': 'r9',
    },
    'warmwasserpumpe-r9': {
      'id': 'warmwasserpumpe-r9', 'name': 'Warmwasserpumpe', 'haus': 'r9', 'ort': '',
      'typ': 'schalter', 'an': false, 'leistung_w': null, 'erreichbar': true, 'gruppe': 'r9',
    },
    'licht-uv-r2': {
      'id': 'licht-uv-r2', 'name': 'Licht R2 Elektro UV', 'haus': 'r2', 'ort': 'Elektro-UV',
      'typ': 'schalter', 'an': null, 'leistung_w': null, 'erreichbar': false, 'gruppe': 'r2',
    },
    'klima-heizraum-r9': {
      'id': 'klima-heizraum-r9', 'name': 'Klima Heizungsraum', 'haus': 'r9', 'ort': 'Heizungsraum',
      'typ': 'sensor', 'erreichbar': true, 'gruppe': 'r9', 'ueber': 'shelly',
      'komponenten': [
        {'key': 'temperature:0', 'art': 'messwert', 'name': '', 'groesse': 'temperatur', 'wert': 24.5, 'einheit': '°C'},
        {'key': 'humidity:0', 'art': 'messwert', 'name': '', 'groesse': 'feuchte', 'wert': 58, 'einheit': '%'},
        {'key': 'devicepower:0', 'art': 'messwert', 'name': '', 'groesse': 'batterie', 'wert': 87, 'einheit': '%'},
      ],
    },
    'gasmelder-heizraum-r9': {
      'id': 'gasmelder-heizraum-r9', 'name': 'Gasmelder Heizungsraum', 'haus': 'r9', 'ort': 'Heizungsraum',
      'typ': 'sensor', 'erreichbar': true, 'gruppe': 'r9', 'ueber': 'shelly',
      'komponenten': [
        {'key': 'gas:0:alarm', 'art': 'messwert', 'name': '', 'groesse': 'gas_alarm', 'wert': false, 'einheit': null},
        {'key': 'gas:0:sensor', 'art': 'messwert', 'name': '', 'groesse': 'gas_sensor', 'wert': 'normal', 'einheit': null},
        {'key': 'gas:0:selbsttest', 'art': 'messwert', 'name': '', 'groesse': 'gas_selbsttest', 'wert': 'bestanden', 'einheit': null},
      ],
    },
    'blu-heizraum-r9': {
      'id': 'blu-heizraum-r9', 'name': 'BLU-Sensoren Heizungsraum', 'haus': 'r9', 'ort': 'Heizungsraum',
      'typ': 'sensor', 'erreichbar': true, 'gruppe': 'technik', 'ueber': 'bthome:blu-gateway-r9',
      'komponenten': [
        {'key': 'bthomedevice:200', 'art': 'ble-geraet', 'name': 'Fenster Heizungsraum', 'adresse': '7c:c6:b6:00:00:01', 'batterie': 92, 'rssi': -71, 'zuletzt': _vor(const Duration(minutes: 3))},
        {'key': 'bthomesensor:200', 'art': 'messwert', 'name': '', 'groesse': 'fenster', 'wert': true, 'einheit': null, 'ble_geraet': 'bthomedevice:200', 'zuletzt': _vor(const Duration(minutes: 3))},
        {'key': 'bthomesensor:201', 'art': 'messwert', 'name': '', 'groesse': 'helligkeit', 'wert': 120, 'einheit': 'lx', 'ble_geraet': 'bthomedevice:200', 'zuletzt': _vor(const Duration(minutes: 3))},
        {'key': 'bthomedevice:201', 'art': 'ble-geraet', 'name': 'Bewegung Keller', 'adresse': '7c:c6:b6:00:00:02', 'batterie': 12, 'rssi': -88, 'zuletzt': _vor(const Duration(days: 3))},
        {'key': 'bthomesensor:202', 'art': 'messwert', 'name': '', 'groesse': 'bewegung', 'wert': false, 'einheit': null, 'ble_geraet': 'bthomedevice:201', 'zuletzt': _vor(const Duration(days: 3))},
      ],
    },
  };

  static String _vor(Duration d) => DateTime.now().subtract(d).toUtc().toIso8601String();

  late final _werkstatt = <String, Object?>{
    'id': 'werkstatt-r9', 'name': 'Werkstatt', 'haus': 'r9', 'ort': 'Keller',
    'typ': 'schalter', 'an': false, 'leistung_w': 0.0, 'erreichbar': true, 'gruppe': 'r9', 'ueber': 'shelly',
    'komponenten': [
      {'key': 'light:0', 'art': 'licht', 'name': 'Deckenlicht', 'bedienbar': true, 'an': true, 'helligkeit': 60, 'leistung_w': 9.5},
      {'key': 'cover:0', 'art': 'rollladen', 'name': 'Storen', 'bedienbar': true, 'zustand': 'stopped', 'position': 40, 'leistung_w': 0},
      {'key': 'pm1:0', 'art': 'leistung', 'name': 'Messung', 'leistung_w': 9.5, 'spannung_v': 231.2, 'energie_kwh': 3.4},
      {'key': 'input:0', 'art': 'eingang', 'name': 'Taster', 'zustand': false, 'zaehler': 17},
    ],
  };

  final _zeitplaene = <String, List<Zeitplan>>{
    'luefter-heizraum-r9': [
      const Zeitplan(id: 'z1', tage: [1, 2, 3, 4, 5, 6, 7], zeit: '07:00', aktion: ZeitplanAktion.an),
      const Zeitplan(id: 'z2', tage: [1, 2, 3, 4, 5, 6, 7], zeit: '21:30', aktion: ZeitplanAktion.aus),
    ],
    'heizkessel-r9': [
      const Zeitplan(id: 'z3', tage: [1, 2, 3, 4, 5], zeit: '05:30', aktion: ZeitplanAktion.an, aktiv: false),
    ],
  };
  var _naechste = 10;

  bool _sichtbar(Map<String, Object?> g) => technik || g['gruppe'] != 'technik';

  bool _darf(Map<String, Object?> g) => g['typ'] != 'sensor' && (technik || g['gruppe'] == 'r9');

  Iterable<Map<String, Object?>> get _alle => [..._geraete.values, if (alleArten) _werkstatt].where(_sichtbar);

  Map<String, Object?> _zeile(Map<String, Object?> g) => {
        ...g,
        'darf_schalten': _darf(g),
        'komponenten': [
          for (final k in (g['komponenten'] as List<Object?>? ?? const []).cast<Map<String, Object?>>())
            if (technik || k['technik'] != true) {...k, 'bedienbar': k['bedienbar'] == true && _darf(g)}..remove('technik'),
        ],
      }..remove('gruppe');

  Map<String, Object?> _gefunden(String id) =>
      _alle.where((g) => g['id'] == id).firstOrNull ?? (throw ApiFehler(404, 'Dieses Gerät gibt es nicht.'));

  Map<String, Object?> _mitRecht(String id) {
    final g = _gefunden(id);
    if (!_darf(g)) throw KeineBerechtigung('Dieses Gerät dürfen Sie nicht schalten.');
    return g;
  }

  @override
  Future<List<Geraet>> liste() async => [for (final g in _alle) Geraet.aus(_zeile(g))];

  @override
  Future<Geraet> geraet(String id) async {
    final g = _gefunden(id);
    return Geraet.aus({
      ..._zeile(g),
      'zeitplaene': _darf(g) ? [for (final z in _zeitplaene[id] ?? const <Zeitplan>[]) _zeitplanJson(z)] : <Object>[],
    });
  }

  Map<String, Object?> _zeitplanJson(Zeitplan z) => {'id': z.id, ...z.json};

  @override
  Future<bool> schalten(String id, bool an) async {
    final g = _mitRecht(id);
    final f = schaltFehler;
    if (f != null) {
      schaltFehler = null;
      throw f;
    }
    if (g['erreichbar'] != true) throw ApiFehler(502, 'Das Gerät antwortet nicht.');
    schaltungen.add((id, an));
    g['an'] = an;
    for (final k in (g['komponenten'] as List<Object?>? ?? const []).cast<Map<String, Object?>>()) {
      if (k['key'] == 'switch:0') k['an'] = an;
    }
    if (g['leistung_w'] != null) g['leistung_w'] = an ? (id.startsWith('heizkessel') ? 1850.0 : 38.0) : 0.0;
    return an;
  }

  @override
  Future<void> bedienen(String id, String key, Map<String, Object?> koerper) async {
    final g = _gefunden(id);
    if (g['typ'] == 'sensor') throw ApiFehler(400, 'Dieses Gerät lässt sich nicht bedienen.');
    final k = (g['komponenten'] as List<Object?>? ?? const []).cast<Map<String, Object?>>().where((k) => k['key'] == key).firstOrNull;
    if (k == null || (k['technik'] == true && !technik)) throw ApiFehler(404, 'Diesen Teil des Geräts gibt es nicht.');
    if (k['bedienbar'] != true || !_darf(g)) throw KeineBerechtigung('Das dürfen Sie nicht bedienen.');
    final f = schaltFehler;
    if (f != null) {
      schaltFehler = null;
      throw f;
    }
    bedienungen.add((id, key, koerper));
    switch (k['art']) {
      case 'schalter' || 'licht':
        if (koerper['an'] is bool) k['an'] = koerper['an'];
        if (koerper['helligkeit'] is num) k['helligkeit'] = koerper['helligkeit'];
        if (key == 'switch:0' && koerper['an'] is bool) g['an'] = koerper['an'];
      case 'rollladen':
        k['position'] = switch (koerper['aktion']) { 'auf' => 100, 'zu' => 0, 'position' => koerper['position'], _ => k['position'] };
      case 'skript':
        k['laeuft'] = koerper['laufen'] == true;
    }
  }

  @override
  Future<List<Zeitplan>> zeitplaene(String id) async {
    _mitRecht(id);
    return [...?_zeitplaene[id]];
  }

  @override
  Future<Zeitplan> zeitplanNeu(String id, Zeitplan z) async {
    _mitRecht(id);
    final l = _zeitplaene.putIfAbsent(id, () => []);
    if (l.length >= Zeitplan.hoechstens) throw ApiFehler(400, 'Höchstens ${Zeitplan.hoechstens} Zeitpläne je Gerät.');
    if (z.tage.isEmpty) throw ApiFehler(400, 'Bitte mindestens einen Tag wählen.');
    final neu = z.mit(id: 'z${_naechste++}');
    l.add(neu);
    return neu;
  }

  @override
  Future<Zeitplan> zeitplanAendern(String id, Zeitplan z) async {
    _mitRecht(id);
    final l = _zeitplaene[id] ?? [];
    final i = l.indexWhere((x) => x.id == z.id);
    if (i < 0) throw ApiFehler(404, 'Diesen Zeitplan gibt es nicht mehr.');
    if (z.tage.isEmpty) throw ApiFehler(400, 'Bitte mindestens einen Tag wählen.');
    return l[i] = z;
  }

  @override
  Future<void> zeitplanLoeschen(String id, String zeitplanId) async {
    _mitRecht(id);
    _zeitplaene[id]?.removeWhere((x) => x.id == zeitplanId);
  }
}
