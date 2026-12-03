// SPDX-License-Identifier: GPL-3.0-or-later
// Daten der Kern-API /api/anlagen (api/lib/anlagen.js der Website). Die API
// filtert schon nach Person (Gruppen, Anmeldung); die App zeigt nur, was sie
// bekommt, und rechnet nichts um.

/// Stufe einer Anlage oder eines Werts (`ok`, `warn`, `alarm`,
/// `keine-verbindung`).
enum Stufe {
  ok('OK'),
  warn('Achtung'),
  alarm('Alarm'),
  keineVerbindung('Keine Verbindung');

  const Stufe(this.text);
  final String text;

  /// Reihenfolge der Uebersicht: was Aufmerksamkeit braucht, steht oben.
  int get rang => switch (this) { alarm => 0, warn => 1, keineVerbindung => 2, ok => 3 };

  static Stufe lesen(Object? s) => switch (s) {
        'alarm' => alarm,
        'warn' => warn,
        'ok' => ok,
        _ => keineVerbindung,
      };

  /// Wert eines einzelnen Werts (`s`): null = keine Stufe.
  static Stufe? wertStufe(Object? s) => switch (s) { 'alarm' => alarm, 'warn' => warn, 'ok' => ok, _ => null };
}

Map<String, dynamic> _map(Object? j) => j is Map<String, dynamic> ? j : <String, dynamic>{};
List<dynamic> _liste(Object? j) => j is List ? j : const [];
String _text(Object? j, [String sonst = '']) => j == null ? sonst : '$j';

/// Kurzwert einer Zeile der Uebersicht.
class Kurzwert {
  const Kurzwert({required this.key, required this.label, required this.t, this.einheit = '', this.richtung});
  factory Kurzwert.aus(Object? j) {
    final m = _map(j);
    return Kurzwert(
      key: _text(m['key']),
      label: _text(m['label']),
      t: _text(m['t'], '–'),
      einheit: _text(m['einheit']),
      richtung: m['r'] is String ? m['r'] as String : null,
    );
  }
  final String key, label, t, einheit;
  final String? richtung;

  /// Wie die Web-Seite: „Leistung 3.2 kW (Einspeisung)“.
  String get text => '$label $t${einheit.isEmpty ? '' : ' $einheit'}${richtung == null ? '' : ' ($richtung)'}';
}

/// Eine Zeile von `GET /api/anlagen`.
class AnlagenZeile {
  const AnlagenZeile({
    required this.id,
    required this.name,
    required this.haus,
    required this.hausName,
    required this.status,
    required this.verbunden,
    required this.kurz,
  });
  factory AnlagenZeile.aus(Object? j) {
    final m = _map(j);
    return AnlagenZeile(
      id: _text(m['id']),
      name: _text(m['name']),
      haus: _text(m['haus']),
      hausName: _text(m['haus_name'], _text(m['haus'])),
      status: Stufe.lesen(m['status']),
      verbunden: m['verbunden'] == true,
      kurz: [for (final k in _liste(m['kurz'])) Kurzwert.aus(k)],
    );
  }
  final String id, name, haus, hausName;
  final Stufe status;
  final bool verbunden;
  final List<Kurzwert> kurz;

  /// Name ohne die Hausnummer („Solaranlage Rosenweg 9“ -> „Solaranlage“), wie die Seitenleiste der Website.
  String get kurzName => name.replaceFirst(RegExp(r' Rosenweg \d+$'), '');

  /// Gleichheit nach Anlage: die Auswahl und das offene Detail bleiben, wenn die Liste neu geladen wird.
  @override
  bool operator ==(Object other) => other is AnlagenZeile && other.id == id;

  @override
  int get hashCode => id.hashCode;

  AnlagenZeile mitStand(Stand s) => AnlagenZeile(
        id: id,
        name: name,
        haus: haus,
        hausName: hausName,
        status: s.status,
        verbunden: s.verbunden,
        kurz: kurz,
      );
}

/// Antwort von `GET /api/anlagen`.
class AnlagenListe {
  const AnlagenListe({required this.anlagen, required this.angemeldet});
  factory AnlagenListe.aus(Object? j) {
    final m = _map(j);
    return AnlagenListe(
      anlagen: [for (final z in _liste(m['anlagen'])) AnlagenZeile.aus(z)],
      angemeldet: m['angemeldet'] == true,
    );
  }
  final List<AnlagenZeile> anlagen;
  final bool angemeldet;
}

/// Schema-Bild (SVG der Website, `/img/anlagen/…`).
class SchemaDatei {
  const SchemaDatei({required this.datei, required this.breit, required this.hoch});
  factory SchemaDatei.aus(Object? j) {
    final m = _map(j);
    return SchemaDatei(datei: _text(m['datei']), breit: (m['breit'] as num?)?.toDouble() ?? 1000, hoch: (m['hoch'] as num?)?.toDouble() ?? 600);
  }
  final String datei;
  final double breit, hoch;
}

/// Beschreibung eines Werts (ohne die Quelle: State, Topic gibt die API nie her).
class WertDef {
  const WertDef({
    required this.key,
    required this.label,
    this.einheit = '',
    this.typ = 'zahl',
    this.gruppe,
    this.hinweis,
    this.schaltbar = false,
  });
  factory WertDef.aus(Object? j) {
    final m = _map(j);
    return WertDef(
      key: _text(m['key']),
      label: _text(m['label']),
      einheit: _text(m['einheit']),
      typ: _text(m['typ'], 'zahl'),
      gruppe: m['gruppe'] is String ? m['gruppe'] as String : null,
      hinweis: m['hinweis'] is String ? m['hinweis'] as String : null,
      schaltbar: m['schaltbar'] == true,
    );
  }
  final String key, label, einheit, typ;
  final String? gruppe, hinweis;

  /// Nur true, wenn die API es dieser Person erlaubt (Gruppe technik, nur
  /// Schalter am ioBroker). Die App entscheidet das nie selbst.
  final bool schaltbar;
}

/// Eine Anlage mit ihren Werten (`GET /api/anlagen/:id`, Teil `anlage`).
class AnlagenInfo {
  const AnlagenInfo({
    required this.id,
    required this.name,
    required this.haus,
    required this.hausName,
    required this.beschreibung,
    required this.schema,
    required this.schemaHoch,
    required this.technikLink,
    required this.mehrNachAnmeldung,
    required this.werte,
    required this.kurz,
  });
  factory AnlagenInfo.aus(Object? j) {
    final m = _map(j);
    final s = _map(m['schema']);
    return AnlagenInfo(
      id: _text(m['id']),
      name: _text(m['name']),
      haus: _text(m['haus']),
      hausName: _text(m['haus_name'], _text(m['haus'])),
      beschreibung: _text(m['beschreibung']),
      schema: SchemaDatei.aus(s),
      schemaHoch: SchemaDatei.aus(s['hochformat']),
      technikLink: m['technik_link'] is String ? m['technik_link'] as String : null,
      mehrNachAnmeldung: m['mehr_nach_anmeldung'] == true,
      werte: [for (final w in _liste(m['werte'])) WertDef.aus(w)],
      kurz: [for (final k in _liste(m['kurz'])) '$k'],
    );
  }
  final String id, name, haus, hausName, beschreibung;
  final SchemaDatei schema, schemaHoch;

  /// Nur fuer die Gruppe technik gefuellt (die API entscheidet).
  final String? technikLink;

  /// Ohne Anmeldung fehlen Werte (je Wohnung): Hinweis „nach Anmeldung“.
  final bool mehrNachAnmeldung;
  final List<WertDef> werte;
  final List<String> kurz;

  WertDef? wert(String key) {
    for (final w in werte) {
      if (w.key == key) return w;
    }
    return null;
  }

  List<WertDef> get schaltbare => [for (final w in werte) if (w.schaltbar) w];
}

/// Ein aktueller Wert: `w` Rohwert (Zahl, bool, Text), `t` Anzeigetext, `s` Stufe, `r` Richtung.
class WertStand {
  const WertStand({this.w, this.t = '–', this.s, this.r});
  factory WertStand.aus(Object? j) {
    final m = _map(j);
    return WertStand(w: m['w'], t: _text(m['t'], '–'), s: Stufe.wertStufe(m['s']), r: m['r'] is String ? m['r'] as String : null);
  }
  final Object? w;
  final String t;
  final Stufe? s;
  final String? r;

  num? get zahl => w is num ? w as num : null;
  bool get an => w == true;
}

/// Stand einer Anlage (Antwort und Server-Sent Events der API).
class Stand {
  const Stand({required this.id, required this.ts, required this.verbunden, required this.status, required this.werte});
  factory Stand.aus(Object? j) {
    final m = _map(j);
    final w = _map(m['werte']);
    return Stand(
      id: _text(m['id']),
      ts: DateTime.tryParse(_text(m['ts']))?.toLocal() ?? DateTime.now(),
      verbunden: m['verbunden'] == true,
      status: Stufe.lesen(m['status']),
      werte: {for (final e in w.entries) e.key: WertStand.aus(e.value)},
    );
  }
  final String id;
  final DateTime ts;
  final bool verbunden;
  final Stufe status;
  final Map<String, WertStand> werte;

  /// Verbindung zur API verloren: letzte Werte bleiben, Status wie die Web-Seite.
  Stand getrennt() => Stand(id: id, ts: ts, verbunden: false, status: Stufe.keineVerbindung, werte: werte);
}
