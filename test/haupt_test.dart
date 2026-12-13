// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rosenweg_anlagen/app.dart';
import 'package:rosenweg_anlagen/attrappe.dart';
import 'package:rosenweg_anlagen/seiten/haupt.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

Future<String> fixture(String datei) async => File('test/fixtures/${datei.split('/').last.split('?').first}').readAsStringSync();

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  Future<Attrappe> zeigen(WidgetTester t, Size groesse, {bool angemeldet = true, bool technik = false}) async {
    t.view.physicalSize = groesse;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe(angemeldet: angemeldet, technik: technik, schemaLader: fixture);
    final s = RosenwegSitzung(appAngaben, transport: a.transport);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, quelle: a, angemeldet: angemeldet)));
    addTearDown(() => t.pumpWidget(const SizedBox()));
    await t.pumpAndSettle();
    return a;
  }

  testWidgets('Handy: Uebersicht mit Status, was Aufmerksamkeit braucht steht oben', (t) async {
    await zeigen(t, const Size(412, 860));
    expect(find.text('Heizung Rosenweg 9'), findsOneWidget);
    expect(find.text('Solaranlage Rosenweg 9'), findsOneWidget);
    expect(find.text('Enthärtung Rosenweg 9'), findsOneWidget);
    expect(find.text('ACHTUNG'), findsOneWidget);
    expect(find.textContaining('Speicher oben 58.3 °C'), findsOneWidget);
    // Achtung vor OK
    expect(t.getTopLeft(find.text('Heizung Rosenweg 9')).dy, lessThan(t.getTopLeft(find.text('Solaranlage Rosenweg 9')).dy));
    expect(find.byType(NavigationRail), findsNothing);
  });

  testWidgets('Handy: Anlage oeffnen, Reiter Werte und Schema (Hochformat)', (t) async {
    await zeigen(t, const Size(412, 860));
    await t.tap(find.text('Solaranlage Rosenweg 9'));
    await t.pumpAndSettle();
    expect(find.text('Werte'), findsOneWidget);
    expect(find.text('Schema'), findsOneWidget);
    expect(find.text('Erzeugung'), findsWidgets);
    expect(find.text('Netz'), findsOneWidget);
    expect(find.text('Werte pro Wohnung nach Anmeldung.'), findsNothing);
    await t.tap(find.text('Schema'));
    await t.pumpAndSettle();
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await t.pumpAndSettle();
    expect(find.byType(SvgPicture), findsOneWidget);
  });

  testWidgets('Handy: ohne Schalt-Recht keine Schalter (API meldet schaltbar nicht)', (t) async {
    await zeigen(t, const Size(412, 860));
    await t.tap(find.text('Heizung Rosenweg 9'));
    await t.pumpAndSettle();
    expect(find.text('Einschalten'), findsNothing);
    expect(find.text('Ausschalten'), findsNothing);
    expect(find.text('Nur Anzeige: SmartFox regelt per PV-Überschuss'), findsOneWidget);
    expect(find.text('Achtung'), findsOneWidget);
  });

  testWidgets('Handy, Technik: Schalten mit Rueckfrage, geht an die API', (t) async {
    final a = await zeigen(t, const Size(412, 860), technik: true);
    await t.tap(find.text('Heizung Rosenweg 9'));
    await t.pumpAndSettle();
    expect(find.text('Einschalten'), findsNWidgets(1)); // Warmwasserpumpe aus; Lüfter ist EIN
    expect(find.text('Ausschalten'), findsNWidgets(1));
    await t.tap(find.text('Einschalten'));
    await t.pumpAndSettle();
    expect(find.text('Einschalten?'), findsOneWidget);
    await t.tap(find.widgetWithText(TextButton, 'Abbrechen'));
    await t.pumpAndSettle();
    expect(a.schaltungen, isEmpty);
    await t.tap(find.text('Einschalten'));
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Einschalten')));
    await t.pumpAndSettle();
    expect(a.schaltungen, [('heizung-r9', 'ww', true)]);
  });

  testWidgets('Desktop: Liste links nach Haus, breites Schema rechts mit Live-Werten', (t) async {
    final a = await zeigen(t, const Size(1280, 900));
    expect(find.text('ROSENWEG 9'), findsOneWidget);
    expect(find.text('Heizung'), findsOneWidget);
    expect(find.text('Solaranlage'), findsOneWidget);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await t.pumpAndSettle();
    // erste Anlage der Liste ist gewaehlt (wie die Website): Solar, Schema da
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.text('Werte'), findsNothing);
    expect(find.textContaining('live ·'), findsOneWidget);
    await t.tap(find.text('Heizung'));
    await t.pumpAndSettle();
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(a.schaltungen, isEmpty);
  });

  testWidgets('Desktop, Technik: Schalter unter dem Schema', (t) async {
    await zeigen(t, const Size(1280, 900), technik: true);
    await t.tap(find.text('Heizung'));
    await t.pumpAndSettle();
    expect(find.text('Schalten (Technik)'), findsOneWidget);
    expect(find.text('Technik-HMI'), findsOneWidget);
  });

  testWidgets('Ohne Anmeldung: nur die Solaranlage, Anmelden schaltet frei', (t) async {
    await zeigen(t, const Size(412, 860), angemeldet: false);
    expect(find.text('Solaranlage Rosenweg 9'), findsOneWidget);
    expect(find.text('Heizung Rosenweg 9'), findsNothing);
    expect(find.text('Anmelden'), findsOneWidget);
    expect(find.textContaining('Mit Anmeldung siehst du auch Heizung'), findsOneWidget);
    await t.tap(find.text('Solaranlage Rosenweg 9'));
    await t.pumpAndSettle();
    expect(find.text('Werte pro Wohnung nach Anmeldung.'), findsOneWidget);
    expect(find.text('EG links'), findsNothing);
  });

  testWidgets('Fehler der Liste: Nochmals laedt neu', (t) async {
    t.view.physicalSize = const Size(412, 860);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe(schemaLader: fixture)..listenFehler = ServerNichtErreichbar();
    final s = RosenwegSitzung(appAngaben, transport: a.transport);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, quelle: a)));
    addTearDown(() => t.pumpWidget(const SizedBox()));
    await t.pumpAndSettle();
    expect(find.text('Nochmals'), findsOneWidget);
    await t.tap(find.text('Nochmals'));
    await t.pumpAndSettle();
    expect(find.text('Heizung Rosenweg 9'), findsOneWidget);
  });

  test('Kennung, Ordner und Logo passen zusammen', () {
    expect(appAngaben.kennung, matches(RegExp(r'^ch\.rosenweg4303\.[a-z][a-z0-9]*$')));
    expect(appAngaben.ordner, startsWith('rosenweg-'));
    expect(File('assets/logo/${appAngaben.ordner}-512.png').existsSync(), isTrue);
    expect(File('assets/logo/${appAngaben.ordner}-klein.png').existsSync(), isTrue);
  });
}
