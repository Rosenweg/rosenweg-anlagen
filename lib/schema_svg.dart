// SPDX-License-Identifier: GPL-3.0-or-later
// Schema-Bilder der Website (`/img/anlagen/*.svg`) fuer flutter_svg aufbereiten.
//
// Die Bilder sind fuer die Seite anlagen.html gezeichnet: Farben und Schriften
// stehen als CSS-Klassen in der Seite (`svg .val { … }`), die Live-Werte
// werden ueber `data-*`-Anker eingesetzt. flutter_svg kennt weder die CSS der
// Seite noch Skripte. Diese Datei macht dasselbe wie `schemaFuellen()` und die
// CSS-Regeln der Seite (Stand: anlagen.html, SCHEMA_V 2), aber einmal je
// Stand und ausgegeben als reines SVG mit `style`-Angaben:
//
//   data-wert           Text = Anzeigetext des Werts (`t`) oder „–“
//   data-an-wert        Klasse `an`, wenn bool true oder Zahl > data-an-ab
//   data-temp-wert      stop-color nach Temperatur (Farbverlauf des Speichers)
//   data-stufe-wert     data-stufe ok|warn|alarm
//   data-vorz-wert      Klasse neg (< 0) oder pos (> 0)
//   data-richtung-wert  Text = Richtung (`r`), Klasse neg/pos
//   data-nur-angemeldet Element nur mit Anmeldung (sonst entfernt)
//   data-nur-anonym     Element nur ohne Anmeldung (Hinweis „nach Anmeldung“)
//
// Die Bilder selbst werden nie kopiert, die App laedt sie von der Website; wer
// ein Bild aendert, aendert es nur dort (und zaehlt `SCHEMA_V` hoch).
import 'package:xml/xml.dart';

import 'daten.dart';

/// Farben der Seite (anlagen.html, `:root`).
const _lbl = '#8aa0bd';
const _fg = '#eaf2ff';
const _ok = '#22c55e';
const _warn = '#f59e0b';
const _bad = '#ef4444';
const _heiss = '#fb923c';

/// Grundstile je Klasse (CSS `svg .klasse { … }` der Seite).
const _basis = <String, Map<String, String>>{
  'lbl': {'fill': _lbl, 'font-size': '13px'},
  'unit': {'fill': '#6b809e', 'font-size': '12px'},
  'val': {'fill': _fg, 'font-weight': '700'},
  'card': {'fill': '#101c33', 'stroke': '#21385c', 'stroke-width': '1.5'},
  'cardttl': {'fill': '#9fb4d2', 'font-size': '13px', 'font-weight': '600'},
  'pipe': {'stroke': '#3b5a86', 'stroke-width': '6', 'fill': 'none', 'stroke-linecap': 'round', 'stroke-linejoin': 'round'},
  'lead': {'stroke': '#3b5a86', 'stroke-width': '1.5', 'stroke-dasharray': '3 3'},
  'link': {'fill': '#7dd3fc', 'font-size': '12px'},
  'ind': {'fill': '#475569'},
  'glow': {'opacity': '0'},
  'coil': {'stroke': '#7a8aa3'},
};

const _stufenFarbe = {'ok': _ok, 'warn': _warn, 'alarm': _bad};

/// Temperatur -> Farbe (blau, tuerkis, gelb, rot), wie `tcol()` der Seite.
String temperaturFarbe(num? t) {
  if (t == null) return '#475569';
  const s = [(20, '#2563eb'), (40, '#06b6d4'), (55, '#f59e0b'), (75, '#dc2626')];
  if (t <= s[0].$1) return s[0].$2;
  if (t >= s[3].$1) return s[3].$2;
  for (var i = 0; i < 3; i++) {
    if (t >= s[i].$1 && t <= s[i + 1].$1) return _mischen(s[i].$2, s[i + 1].$2, (t - s[i].$1) / (s[i + 1].$1 - s[i].$1));
  }
  return '#475569';
}

String _mischen(String a, String b, double f) {
  final x = int.parse(a.substring(1), radix: 16), y = int.parse(b.substring(1), radix: 16);
  int k(int sh) => (((x >> sh) & 255) + ((((y >> sh) & 255) - ((x >> sh) & 255)) * f)).round();
  return '#${((1 << 24) | (k(16) << 16) | (k(8) << 8) | k(0)).toRadixString(16).substring(1)}';
}

Map<String, String> _deklarationen(String? s) {
  final m = <String, String>{};
  if (s == null) return m;
  for (final d in s.split(';')) {
    final i = d.indexOf(':');
    if (i > 0) m[d.substring(0, i).trim()] = d.substring(i + 1).trim();
  }
  return m;
}

Set<String> _klassen(XmlElement e) => (e.getAttribute('class') ?? '').split(RegExp(r'\s+')).where((k) => k.isNotEmpty).toSet();

void _klassenSetzen(XmlElement e, Set<String> k) {
  if (k.isEmpty) {
    e.removeAttribute('class');
  } else {
    e.setAttribute('class', k.join(' '));
  }
}

void _umschalten(XmlElement e, String klasse, bool an) {
  final k = _klassen(e);
  an ? k.add(klasse) : k.remove(klasse);
  _klassenSetzen(e, k);
}

void _textSetzen(XmlElement e, String text) {
  e.children.clear();
  e.children.add(XmlText(text));
}

/// Das Schema mit den aktuellen Werten als SVG-Text fuer flutter_svg.
///
/// [werte]: Stand der Anlage (API). [mehrNachAnmeldung]: ohne Anmeldung
/// fehlen Werte (`AnlagenInfo.mehrNachAnmeldung`): Teile mit `data-nur-angemeldet`
/// entfallen, der Hinweis mit `data-nur-anonym` erscheint.
String schemaAufbereiten(String svg, {Map<String, WertStand> werte = const {}, bool mehrNachAnmeldung = false}) {
  final doc = XmlDocument.parse(svg);
  final alle = doc.rootElement.descendantElements.toList();
  final weg = <XmlElement>[];

  WertStand? wert(XmlElement e, String attr) => werte[e.getAttribute(attr) ?? ''];

  for (final e in alle) {
    // 1. Werte einsetzen (Reihenfolge wie schemaFuellen() der Seite)
    if (e.getAttribute('data-wert') != null) _textSetzen(e, wert(e, 'data-wert')?.t ?? '–');
    if (e.getAttribute('data-nur-angemeldet') != null && mehrNachAnmeldung) weg.add(e);
    if (e.getAttribute('data-nur-anonym') != null) {
      if (mehrNachAnmeldung) {
        final st = _deklarationen(e.getAttribute('style'))..remove('display');
        st.isEmpty ? e.removeAttribute('style') : e.setAttribute('style', st.entries.map((x) => '${x.key}:${x.value}').join(';'));
      } else {
        weg.add(e);
      }
    }
    if (e.getAttribute('data-an-wert') != null) {
      final v = wert(e, 'data-an-wert');
      final ab = double.tryParse(e.getAttribute('data-an-ab') ?? '') ?? 0;
      final an = v != null && (v.w is bool ? v.w as bool : (v.zahl != null && v.zahl! > ab));
      _umschalten(e, 'an', an);
    }
    if (e.getAttribute('data-temp-wert') != null) {
      final v = wert(e, 'data-temp-wert');
      e.setAttribute('stop-color', temperaturFarbe(v?.zahl));
    }
    if (e.getAttribute('data-stufe-wert') != null) {
      final s = wert(e, 'data-stufe-wert')?.s;
      e.setAttribute('data-stufe', s == null ? 'none' : s.name == 'keineVerbindung' ? 'none' : s.name);
    }
    if (e.getAttribute('data-vorz-wert') != null) {
      final w = wert(e, 'data-vorz-wert')?.zahl ?? 0;
      _umschalten(e, 'neg', w < 0);
      _umschalten(e, 'pos', w > 0);
    }
    if (e.getAttribute('data-richtung-wert') != null) {
      final v = wert(e, 'data-richtung-wert');
      _textSetzen(e, v?.r ?? '');
      final w = v?.zahl;
      _umschalten(e, 'neg', w != null && w < 0);
      _umschalten(e, 'pos', w != null && w > 0);
    }
    // Querverweise zu anderen Anlagen kann ein Bild in der App nicht antippen
    // (die Liste daneben tut es): Verweis samt Text entfernen.
    if (e.name.local == 'a') weg.add(e);
  }

  // 2. Klassen der Seite in `style` umsetzen (inline schlaegt Klasse, wie in CSS).
  // Klassen vorher merken: die Vorfahren verlieren ihr `class` schon vor den Kindern.
  final kl = Map<XmlElement, Set<String>>.identity()..addEntries([for (final e in alle) MapEntry(e, _klassen(e))]);
  for (final e in alle) {
    if (weg.contains(e) || weg.any((w) => _istUnter(e, w))) continue;
    final k = kl[e]!;
    final stil = <String, String>{};
    for (final c in k) {
      stil.addAll(_basis[c] ?? const {});
    }
    final stufe = e.getAttribute('data-stufe');
    if (k.contains('ind') && _stufenFarbe[stufe] != null) stil['fill'] = _stufenFarbe[stufe]!;
    if (k.contains('val') && k.contains('okgruen') && stufe == 'ok') stil['fill'] = _ok;
    if ((stufe == 'warn' || stufe == 'alarm') && (k.contains('val') || _vorfahr(e, 'val', kl) != null)) stil['fill'] = _stufenFarbe[stufe]!;
    final an = k.contains('an');
    if (an && k.contains('ind')) stil['fill'] = k.contains('hot') ? _heiss : _ok;
    if (an && k.contains('val')) stil['fill'] = _ok;
    if (an && k.contains('glow')) stil['opacity'] = '.9';
    if (an && k.contains('coil')) stil['stroke'] = _heiss;
    if (k.contains('richt') && k.contains('neg')) stil['fill'] = _ok;
    if (k.contains('richt') && k.contains('pos')) stil['fill'] = _bad;
    // Bezug/Einspeisung: .fluss.neg/.pos steuert Pfeile und Linie
    final fluss = _vorfahr(e, 'fluss', kl) ?? (k.contains('fluss') ? e : null);
    if (fluss != null) {
      final fk = kl[fluss]!;
      final neg = fk.contains('neg'), pos = fk.contains('pos');
      if (k.contains('pf-ein')) {
        if (neg) {
          stil['fill'] = _ok;
        } else {
          weg.add(e);
        }
      }
      if (k.contains('pf-bezug')) {
        if (pos) {
          stil['fill'] = _bad;
        } else {
          weg.add(e);
        }
      }
      if (e.name.local == 'line') {
        if (neg) stil['stroke'] = _ok;
        if (pos) stil['stroke'] = _bad;
      }
    }
    stil.addAll(_deklarationen(e.getAttribute('style')));
    if (stil['display'] == 'none') weg.add(e);
    stil.remove('display');
    e.removeAttribute('class');
    stil.isEmpty ? e.removeAttribute('style') : e.setAttribute('style', stil.entries.map((x) => '${x.key}:${x.value}').join(';'));
  }
  for (final e in weg) {
    e.parent?.children.remove(e);
  }
  return doc.toXmlString();
}

bool _istUnter(XmlElement e, XmlElement ahne) {
  for (XmlNode? p = e.parent; p != null; p = p.parent) {
    if (identical(p, ahne)) return true;
  }
  return false;
}

XmlElement? _vorfahr(XmlElement e, String klasse, Map<XmlElement, Set<String>> kl) {
  for (XmlNode? p = e.parent; p is XmlElement; p = p.parent) {
    if (kl[p]?.contains(klasse) ?? false) return p;
  }
  return null;
}
