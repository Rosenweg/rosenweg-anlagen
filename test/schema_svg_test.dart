// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rosenweg_anlagen/daten.dart';
import 'package:rosenweg_anlagen/schema_svg.dart';
import 'package:xml/xml.dart';

String bild(String n) => File('test/fixtures/$n.svg').readAsStringSync();

WertStand w(Object? wert, String t, {String? s, String? r}) => WertStand(w: wert, t: t, s: Stufe.wertStufe(s), r: r);

/// Text eines Elements mit diesem Anker.
String? text(XmlDocument d, String anker, String wert) =>
    d.rootElement.descendantElements.where((e) => e.getAttribute(anker) == wert).firstOrNull?.innerText;

void main() {
  test('alle Bilder der Website werden zu gueltigem SVG ohne Klassen und Skript-Anker-Reste', () {
    for (final n in ['solar-r9', 'solar-r9-hoch', 'heizung-r9', 'heizung-r9-hoch', 'enthaertung-r9', 'enthaertung-r9-hoch']) {
      final aus = schemaAufbereiten(bild(n));
      final d = XmlDocument.parse(aus);
      expect(d.rootElement.getAttribute('viewBox'), isNotNull, reason: n);
      expect(d.rootElement.descendantElements.where((e) => e.getAttribute('class') != null), isEmpty, reason: n);
      expect(d.rootElement.descendantElements.where((e) => e.name.local == 'a'), isEmpty, reason: n);
    }
  });

  test('data-wert: Anzeigetext des Werts oder Strich', () {
    final d = XmlDocument.parse(schemaAufbereiten(bild('solar-r9'), werte: {'prod': w(4.2, '4.2')}));
    expect(text(d, 'data-wert', 'prod'), '4.2');
    expect(text(d, 'data-wert', 'wr1'), '–');
  });

  test('Klassen der Seite werden zu style (Farbe, Schrift), inline gewinnt', () {
    final d = XmlDocument.parse(schemaAufbereiten(bild('solar-r9')));
    final val = d.rootElement.descendantElements.firstWhere((e) => e.getAttribute('data-wert') == 'prod').parentElement!;
    expect(val.getAttribute('style'), contains('fill:#eaf2ff'));
    expect(val.getAttribute('style'), contains('font-weight:700'));
    final e = XmlDocument.parse(schemaAufbereiten(bild('enthaertung-r9')));
    final bestand = e.rootElement.descendantElements.firstWhere((x) => x.getAttribute('data-wert') == 'bestand').parentElement!;
    expect(bestand.getAttribute('style'), contains('fill:#0b1220'), reason: 'inline style der Seite');
  });

  test('ohne Anmeldung: Werte je Wohnung entfallen, Hinweis erscheint', () {
    final angemeldet = schemaAufbereiten(bild('solar-r9'), werte: {'u_eg1': w(0.3, '0.3')});
    final offen = schemaAufbereiten(bild('solar-r9'), mehrNachAnmeldung: true);
    expect(angemeldet, contains('data-wert="u_eg1"'));
    expect(offen, isNot(contains('data-wert="u_eg1"')));
    expect(offen, isNot(contains('data-wert="u_hobby"')));
    // Hochformat: Hinweistext nur ohne Anmeldung
    expect(schemaAufbereiten(bild('solar-r9-hoch'), mehrNachAnmeldung: true), contains('nach Anmeldung'));
    expect(schemaAufbereiten(bild('solar-r9-hoch')), isNot(contains('nach Anmeldung')));
  });

  test('Einspeisung und Bezug: Pfeil und Richtung nach dem Vorzeichen', () {
    final ein = XmlDocument.parse(schemaAufbereiten(bild('solar-r9'), werte: {'netz': w(-1.1, '1.1', r: 'Einspeisung')}));
    expect(text(ein, 'data-richtung-wert', 'netz'), 'Einspeisung');
    final richt = ein.rootElement.descendantElements.firstWhere((e) => e.getAttribute('data-richtung-wert') == 'netz');
    expect(richt.getAttribute('style'), contains('fill:#22c55e'));
    final bezug = XmlDocument.parse(schemaAufbereiten(bild('solar-r9'), werte: {'netz': w(2.0, '2.0', r: 'Bezug')}));
    final r2 = bezug.rootElement.descendantElements.firstWhere((e) => e.getAttribute('data-richtung-wert') == 'netz');
    expect(r2.getAttribute('style'), contains('fill:#ef4444'));
  });

  test('Heizung: an/aus, Gas-Stufe, Speicherfarben nach Temperatur', () {
    final aus = schemaAufbereiten(bild('heizung-r9'), werte: {
      'ww': w(true, 'EIN'),
      'luf': w(false, 'AUS'),
      'heiz': w(0.0, '0.00'),
      'gas': w(true, 'ALARM', s: 'alarm'),
      'toben': w(70, '70.0'),
      'tunten': w(20, '20.0'),
    });
    final d = XmlDocument.parse(aus);
    final stops = d.rootElement.descendantElements.where((e) => e.getAttribute('data-temp-wert') != null).toList();
    expect(stops.firstWhere((e) => e.getAttribute('data-temp-wert') == 'toben').getAttribute('stop-color'), isNot(temperaturFarbe(null)));
    expect(stops.firstWhere((e) => e.getAttribute('data-temp-wert') == 'tunten').getAttribute('stop-color'), '#2563eb');
    final ww = d.rootElement.descendantElements.where((e) => e.getAttribute('data-an-wert') == 'ww').first;
    expect(ww.getAttribute('style'), anyOf(contains('#22c55e'), contains('#fb923c')));
    final gas = d.rootElement.descendantElements.where((e) => e.getAttribute('data-stufe-wert') == 'gas').first;
    expect(gas.getAttribute('data-stufe'), 'alarm');
    expect(gas.getAttribute('style'), contains('fill:#ef4444'));
  });

  test('temperaturFarbe wie tcol() der Seite', () {
    expect(temperaturFarbe(null), '#475569');
    expect(temperaturFarbe(10), '#2563eb');
    expect(temperaturFarbe(90), '#dc2626');
    expect(temperaturFarbe(40), '#06b6d4');
    expect(temperaturFarbe(30), matches(RegExp(r'^#[0-9a-f]{6}$')));
  });
}
