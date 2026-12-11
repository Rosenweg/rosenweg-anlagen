// SPDX-License-Identifier: GPL-3.0-or-later
// Daten der Kern-API /api/geraete (api/lib/geraete.js der Website): schaltbare
// Geraete (Shelly, spaeter Tuya-Entfeuchter). Die API entscheidet, wer was
// sieht und schalten darf (`darf_schalten`); die App filtert nie selbst.

Map<String, dynamic> _map(Object? j) => j is Map<String, dynamic> ? j : <String, dynamic>{};
List<dynamic> _liste(Object? j) => j is List ? j : const [];
String _text(Object? j, [String sonst = '']) => j == null ? sonst : '$j';

/// Art eines Geraets (`typ`). Unbekannte Arten zeigt die App wie Schalter.
enum GeraeteTyp {
  /// Hauptschalter (`an`) mit Zeitplaenen.
  schalter,

  /// Nur Werte (Klima, Gasmelder, BLU-Sensoren): kein Schalten, keine Zeitplaene.
  sensor,

  /// Tuya-Entfeuchter: vorgesehen, die API liefert sie noch nicht.
  entfeuchter;

  static GeraeteTyp lesen(Object? t) => switch (t) { 'sensor' => sensor, 'entfeuchter' => entfeuchter, _ => schalter };
}

/// Ein Geraet aus `GET /api/geraete` (ohne [zeitplaene]) oder
/// `GET /api/geraete/:id` (mit).
class Geraet {
  const Geraet({
    required this.id,
    required this.name,
    this.haus = '',
    this.ort = '',
    this.typ = GeraeteTyp.schalter,
    this.an,
    this.leistungW,
    this.erreichbar = false,
    this.darfSchalten = false,
    this.zeitplaene,
    this.ueber = '',
    this.komponenten = const [],
    this.hauptschalterKey,
  });

  factory Geraet.aus(Object? j) {
    final m = _map(j);
    final l = m['leistung_w'];
    return Geraet(
      id: _text(m['id']),
      name: _text(m['name']),
      haus: _text(m['haus']),
      ort: _text(m['ort']),
      typ: GeraeteTyp.lesen(m['typ']),
      an: m['an'] is bool ? m['an'] as bool : null,
      leistungW: l is num ? l.toDouble() : null,
      erreichbar: m['erreichbar'] == true,
      darfSchalten: m['darf_schalten'] == true,
      zeitplaene: m.containsKey('zeitplaene') ? [for (final z in _liste(m['zeitplaene'])) Zeitplan.aus(z)] : null,
      ueber: _text(m['ueber']),
      komponenten: [for (final k in _liste(m['komponenten'])) Komponente.aus(k)],
      hauptschalterKey: m['hauptschalter'] is String ? m['hauptschalter'] as String : null,
    );
  }

  final String id, name, haus, ort;
  final GeraeteTyp typ;

  /// null = Zustand unbekannt (z. B. nicht erreichbar).
  final bool? an;
  final double? leistungW;
  final bool erreichbar;
  final bool darfSchalten;

  /// Nur in der Einzelansicht (und nur, wer schalten darf).
  final List<Zeitplan>? zeitplaene;

  /// Herkunft: `shelly`, `iobroker`, `bthome:<geraet-id>` (fuer einen Hinweis).
  final String ueber;

  /// Teile des Geraets (Schalter, Licht, Rollladen, Messwerte, BLE-Geraete,
  /// Skripte), von der API sinnvoll vorsortiert.
  final List<Komponente> komponenten;

  /// `hauptschalter` der API (`switch:<kanal>` bei Schaltern, sonst null).
  final String? hauptschalterKey;

  /// Die Komponente, die dem Hauptschalter (`an`) entspricht: nach
  /// `hauptschalter`; fehlt das Feld (aeltere API), `switch:0`.
  Komponente? get hauptschalter {
    if (!mitHauptschalter) return null;
    final key = hauptschalterKey ?? 'switch:0';
    return komponenten.where((k) => k.art == KomponentenArt.schalter && k.key == key).firstOrNull;
  }

  /// Hat einen Hauptschalter (`an`) und Zeitplaene.
  bool get mitHauptschalter => typ != GeraeteTyp.sensor;

  /// „Shelly“, „ioBroker“, „Bluetooth-Sensor“; leer ohne Angabe.
  String get ueberText => switch (ueber) {
        'shelly' => 'Shelly',
        'iobroker' => 'ioBroker',
        '' => '',
        final u when u.startsWith('bthome') => 'Bluetooth-Sensor (über Shelly)',
        final u => u,
      };

  /// Ein Messwert meldet Alarm (Gas, Rauch, Wasser).
  bool get alarm => komponenten.any((k) => k.alarm);

  /// Messwerte fuer die Liste: „24.5 °C · 58 % · Batterie 87 %“ (hoechstens
  /// drei); was ohne Namen unklar waere, mit Namen.
  String get messwerteKurz => komponenten
      .where((k) => k.art == KomponentenArt.messwert)
      .take(3)
      .map((k) => const {'temperatur', 'feuchte', 'bewegung'}.contains(k.groesse) ? k.wertText : '${k.titel} ${k.wertText}')
      .join(' · ');

  /// „Rosenweg 9“ aus `r9`; sonst wie geliefert.
  String get hausName {
    final m = RegExp(r'^r(\d+)$', caseSensitive: false).firstMatch(haus.trim());
    return m != null ? 'Rosenweg ${m.group(1)}' : haus;
  }

  /// „An“, „Aus“, „Nicht erreichbar“ oder „Unbekannt“; Sensoren: „Messwerte“.
  String get zustandText => !erreichbar
      ? 'Nicht erreichbar'
      : !mitHauptschalter
          ? 'Messwerte'
          : switch (an) { true => 'An', false => 'Aus', null => 'Unbekannt' };

  /// „45 W“, „1.2 kW“; null ohne Messung.
  String? get leistungText {
    final w = leistungW;
    if (w == null) return null;
    if (w.abs() >= 1000) return '${(w / 1000).toStringAsFixed(1)} kW';
    return '${w.toStringAsFixed(w.abs() < 10 && w != w.roundToDouble() ? 1 : 0)} W';
  }

  Geraet mit({bool? an, double? leistungW, List<Zeitplan>? zeitplaene}) => Geraet(
        id: id,
        name: name,
        haus: haus,
        ort: ort,
        typ: typ,
        an: an ?? this.an,
        leistungW: leistungW ?? this.leistungW,
        erreichbar: erreichbar,
        darfSchalten: darfSchalten,
        zeitplaene: zeitplaene ?? this.zeitplaene,
        ueber: ueber,
        komponenten: komponenten,
        hauptschalterKey: hauptschalterKey,
      );

  // Gleich = dasselbe Geraet (Auswahl in der Liste bleibt beim Nachladen).
  @override
  bool operator ==(Object other) => other is Geraet && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// Was ein Zeitplan tut.
enum ZeitplanAktion {
  an('an', 'Einschalten'),
  aus('aus', 'Ausschalten');

  const ZeitplanAktion(this.wert, this.text);
  final String wert, text;

  static ZeitplanAktion lesen(Object? a) => a == 'an' ? an : aus;
}

/// Ein Zeitplan: an [tage] (1 = Montag … 7 = Sonntag) um [zeit] (HH:MM,
/// Europe/Zurich) [aktion]. Der Server fuehrt ihn aus; die App pflegt ihn nur.
class Zeitplan {
  const Zeitplan({this.id = '', required this.tage, required this.zeit, required this.aktion, this.aktiv = true});

  factory Zeitplan.aus(Object? j) {
    final m = _map(j);
    final tage = <int>{
      for (final t in _liste(m['tage']))
        if (t is num && t >= 1 && t <= 7) t.toInt(),
    }.toList()
      ..sort();
    return Zeitplan(
      id: _text(m['id']),
      tage: tage,
      zeit: _text(m['zeit'], '00:00'),
      aktion: ZeitplanAktion.lesen(m['aktion']),
      aktiv: m['aktiv'] != false,
    );
  }

  /// Leer = noch nicht gespeichert.
  final String id;
  final List<int> tage;
  final String zeit;
  final ZeitplanAktion aktion;
  final bool aktiv;

  /// Hoechstens so viele je Geraet (die API lehnt mehr ab).
  static const hoechstens = 20;

  static const tagKurz = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];

  /// Koerper fuer POST/PUT.
  Map<String, Object?> get json => {'tage': tage, 'zeit': zeit, 'aktion': aktion.wert, 'aktiv': aktiv};

  /// „Täglich“, „Mo–Fr“, „Sa, So“, „Mo, Mi, Fr“.
  String get tageText {
    final t = [...tage]..sort();
    if (t.length == 7) return 'Täglich';
    if (t.isEmpty) return 'Kein Tag';
    final laeufe = <List<int>>[];
    for (final d in t) {
      if (laeufe.isNotEmpty && laeufe.last.last == d - 1) {
        laeufe.last.add(d);
      } else {
        laeufe.add([d]);
      }
    }
    return [
      for (final l in laeufe)
        if (l.length >= 3) '${tagKurz[l.first - 1]}–${tagKurz[l.last - 1]}' else ...l.map((d) => tagKurz[d - 1]),
    ].join(', ');
  }

  /// „Mo–Fr 06:30 · Einschalten“.
  String get text => '$tageText $zeit · ${aktion.text}';

  /// Zum Sortieren: Uhrzeit, dann erster Tag.
  int get rang => (int.tryParse(zeit.replaceAll(':', '')) ?? 0) * 10 + (tage.isEmpty ? 0 : tage.first);

  Zeitplan mit({String? id, List<int>? tage, String? zeit, ZeitplanAktion? aktion, bool? aktiv}) => Zeitplan(
        id: id ?? this.id,
        tage: tage ?? this.tage,
        zeit: zeit ?? this.zeit,
        aktion: aktion ?? this.aktion,
        aktiv: aktiv ?? this.aktiv,
      );
}

/// Art einer [Komponente] (`art`). Unbekannte zeigt die App als Werteliste.
enum KomponentenArt {
  schalter,
  licht,
  rollladen,
  leistung,
  eingang,
  messwert,
  bleGeraet,
  skript,
  unbekannt;

  static KomponentenArt lesen(Object? a) => switch (a) {
        'schalter' => schalter,
        'licht' => licht,
        'rollladen' => rollladen,
        'leistung' => leistung,
        'eingang' => eingang,
        'messwert' => messwert,
        'ble-geraet' => bleGeraet,
        'skript' => skript,
        _ => unbekannt,
      };
}

/// Ein Teil eines Geraets (`komponenten[]`): `{key, art, name, bedienbar, …}`.
/// Die Felder je Art liest die App ueber die Getter; was fehlt, ist null.
class Komponente {
  const Komponente({required this.key, required this.art, this.name = '', this.bedienbar = false, this.felder = const {}});

  factory Komponente.aus(Object? j) {
    final m = _map(j);
    return Komponente(
      key: _text(m['key']),
      art: KomponentenArt.lesen(m['art']),
      name: _text(m['name']),
      bedienbar: m['bedienbar'] == true,
      felder: m,
    );
  }

  /// z. B. `switch:0`, `light:0`; Teil des Pfads beim Bedienen.
  final String key;
  final KomponentenArt art;
  final String name;

  /// Nur dann zeigt die App Bedienelemente (die API entscheidet).
  final bool bedienbar;
  final Map<String, dynamic> felder;

  double? _zahl(String n) => felder[n] is num ? (felder[n] as num).toDouble() : null;
  bool? _bool(String n) => felder[n] is bool ? felder[n] as bool : null;

  bool? get an => _bool('an');
  double? get leistungW => _zahl('leistung_w');
  double? get energieKwh => _zahl('energie_kwh');
  double? get temperaturC => _zahl('temperatur_c');
  double? get spannungV => _zahl('spannung_v');
  double? get helligkeit => _zahl('helligkeit');
  double? get position => _zahl('position');
  double? get prozent => _zahl('prozent');
  double? get zaehler => _zahl('zaehler');
  double? get batterie => _zahl('batterie');
  double? get rssi => _zahl('rssi');
  bool? get laeuft => _bool('laeuft');
  String? get fehler => felder['fehler'] is String && (felder['fehler'] as String).isNotEmpty ? felder['fehler'] as String : null;
  String? get adresse => felder['adresse'] is String ? felder['adresse'] as String : null;

  /// Rollladen: Text (`open`, `closing`, …); Eingang: bool.
  Object? get zustand => felder['zustand'];

  /// Messwert: Groesse (`temperatur`, `fenster`, …), Wert, Einheit.
  String get groesse => _text(felder['groesse']);
  Object? get wert => felder['wert'];
  String get einheit => _text(felder['einheit']);

  /// key des BLE-Geraets, zu dem dieser Messwert gehoert.
  String? get bleGeraet => felder['ble_geraet'] is String ? felder['ble_geraet'] as String : null;

  DateTime? get zuletzt => felder['zuletzt'] is String ? DateTime.tryParse(felder['zuletzt'] as String)?.toLocal() : null;

  /// Aelter als 24 h (nur mit `zuletzt`).
  bool veraltet([DateTime? jetzt]) {
    final z = zuletzt;
    return z != null && (jetzt ?? DateTime.now()).difference(z) > const Duration(hours: 24);
  }

  /// Name fuer die Anzeige; Messwerte ohne Namen nach ihrer Groesse.
  String get titel => name.isNotEmpty ? name : (art == KomponentenArt.messwert ? groesseText(groesse) : key);

  /// Wert eines Messwerts fuer Personen: „24.5 °C“, „offen“, „Alarm“.
  String get wertText {
    final w = wert;
    if (w == null) return '–';
    if (w is bool) return boolText(groesse, w);
    if (w is num) return zahlText(w.toDouble(), einheit);
    return '$w${einheit.isEmpty ? '' : ' $einheit'}';
  }

  /// Ein Wert, der Aufmerksamkeit braucht (Alarm, Fenster offen).
  bool get alarm {
    final w = wert;
    return w == true && const {'rauch', 'wasser', 'gas', 'gas_alarm'}.contains(groesse);
  }

  static String groesseText(String g) => switch (g) {
        'temperatur' => 'Temperatur',
        'feuchte' => 'Feuchte',
        'spannung' => 'Spannung',
        'helligkeit' => 'Helligkeit',
        'batterie' => 'Batterie',
        'fenster' => 'Fenster',
        'neigung' => 'Neigung',
        'taste' => 'Taste',
        'bewegung' => 'Bewegung',
        'netzbetrieb' => 'Netzbetrieb',
        'rauch' => 'Rauch',
        'wasser' => 'Wasser',
        'gas' || 'gas_alarm' => 'Gasalarm',
        'gas_sensor' => 'Gassensor',
        'gas_selbsttest' => 'Selbsttest',
        'co2' => 'CO₂',
        '' => 'Wert',
        _ => g[0].toUpperCase() + g.substring(1).replaceAll('_', ' '),
      };

  static String boolText(String groesse, bool w) => switch (groesse) {
        'fenster' => w ? 'offen' : 'zu',
        'bewegung' => w ? 'Bewegung' : 'keine Bewegung',
        'rauch' || 'wasser' || 'gas' || 'gas_alarm' => w ? 'Alarm' : 'normal',
        'taste' => w ? 'gedrückt' : '–',
        _ => w ? 'ja' : 'nein',
      };

  /// „24.5 °C“, „58 %“, „1.2 kWh“: ganze Zahlen ohne Nachkomma, sonst eine Stelle.
  static String zahlText(double w, String einheit) {
    final t = w == w.roundToDouble() ? w.toStringAsFixed(0) : w.toStringAsFixed(w.abs() >= 100 ? 0 : 1);
    return einheit.isEmpty ? t : '$t $einheit';
  }
}
