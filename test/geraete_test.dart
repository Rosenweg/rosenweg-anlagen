// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rosenweg_anlagen/app.dart';
import 'package:rosenweg_anlagen/attrappe.dart';
import 'package:rosenweg_anlagen/geraete/attrappe.dart';
import 'package:rosenweg_anlagen/geraete/daten.dart';
import 'package:rosenweg_anlagen/geraete/quelle.dart';
import 'package:rosenweg_anlagen/seiten/haupt.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

class _Wege implements Transport {
  _Wege(this.antworten);
  final Map<String, ApiAntwort> antworten;
  final anfragen = <String>[];
  @override
  Future<ApiAntwort> senden(String methode, String pfad, {Object? koerper}) async {
    anfragen.add('$methode $pfad ${koerper == null ? '' : jsonEncode(koerper)}'.trim());
    return antworten['$methode $pfad'] ?? (status: 404, json: {'error': 'nicht da'});
  }
}

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  group('Daten', () {
    test('Geraet aus der API, Zustand und Leistung', () {
      final g = Geraet.aus({
        'id': 'heizkessel-r9', 'name': 'Heizkessel', 'haus': 'r9', 'ort': 'Heizungsraum', 'typ': 'schalter',
        'an': true, 'leistung_w': 1850, 'erreichbar': true, 'darf_schalten': true,
      });
      expect(g.hausName, 'Rosenweg 9');
      expect(g.zustandText, 'An');
      expect(g.leistungText, '1.9 kW');
      expect(g.darfSchalten, isTrue);
      expect(g.zeitplaene, isNull);
      expect(Geraet.aus({'id': 'x', 'an': null, 'leistung_w': 4.5, 'erreichbar': true}).leistungText, '4.5 W');
      expect(Geraet.aus({'id': 'x', 'an': null, 'erreichbar': true}).zustandText, 'Unbekannt');
      expect(Geraet.aus({'id': 'x', 'an': true, 'erreichbar': false}).zustandText, 'Nicht erreichbar');
      // fehlendes darf_schalten = kein Recht
      expect(Geraet.aus({'id': 'x'}).darfSchalten, isFalse);
      expect(Geraet.aus({'id': 'x', 'typ': 'entfeuchter'}).typ, GeraeteTyp.entfeuchter);
      expect(Geraet.aus({'id': 'x', 'typ': 'neu'}).typ, GeraeteTyp.schalter);
    });

    test('Sensor und Komponenten: Werte, Texte, veraltet', () {
      final jetzt = DateTime.utc(2026, 12, 11, 12);
      final g = Geraet.aus({
        'id': 'blu', 'name': 'BLU', 'typ': 'sensor', 'ueber': 'bthome:gw', 'erreichbar': true, 'darf_schalten': false,
        'komponenten': [
          {'key': 'b:1', 'art': 'messwert', 'groesse': 'fenster', 'wert': true, 'einheit': null, 'zuletzt': '2026-12-08T12:00:00Z'},
          {'key': 'b:2', 'art': 'messwert', 'groesse': 'temperatur', 'wert': 21.25, 'einheit': '°C', 'zuletzt': '2026-12-11T11:00:00Z'},
          {'key': 'b:3', 'art': 'messwert', 'groesse': 'gas_alarm', 'wert': false},
          {'key': 'light:0', 'art': 'licht', 'name': 'Decke', 'bedienbar': true, 'an': true, 'helligkeit': 40},
          {'key': 'x', 'art': 'neu'},
        ],
      });
      expect(g.typ, GeraeteTyp.sensor);
      expect(g.mitHauptschalter, isFalse);
      expect(g.ueberText, 'Bluetooth-Sensor (über Shelly)');
      expect(g.zustandText, 'Messwerte');
      expect(g.messwerteKurz, 'Fenster offen · 21.3 °C · Gasalarm normal');
      expect(g.alarm, isFalse);
      final k = g.komponenten;
      expect(k[0].titel, 'Fenster');
      expect(k[0].veraltet(jetzt), isTrue);
      expect(k[1].veraltet(jetzt), isFalse);
      expect(k[3].art, KomponentenArt.licht);
      expect((k[3].an, k[3].helligkeit, k[3].bedienbar), (true, 40.0, true));
      expect(k[4].art, KomponentenArt.unbekannt);
      expect(Komponente.aus({'art': 'messwert', 'groesse': 'gas_alarm', 'wert': true}).alarm, isTrue);
      expect(Komponente.aus({'art': 'messwert', 'groesse': 'gas_sensor', 'wert': 'normal'}).wertText, 'normal');
      expect(g.hauptschalter, isNull);
      // hauptschalter der API; ohne das Feld switch:0
      final kanal1 = Geraet.aus({
        'id': 'x', 'typ': 'schalter', 'hauptschalter': 'switch:1',
        'komponenten': [
          {'key': 'switch:0', 'art': 'schalter'},
          {'key': 'switch:1', 'art': 'schalter'},
        ],
      });
      expect(kanal1.hauptschalter!.key, 'switch:1');
      expect(Geraet.aus({...{'id': 'x', 'typ': 'schalter'}, 'komponenten': [{'key': 'switch:0', 'art': 'schalter'}]}).hauptschalter!.key, 'switch:0');
      // ohne komponenten (alte API) bleibt alles wie vorher
      expect(Geraet.aus({'id': 'x', 'an': true, 'erreichbar': true}).komponenten, isEmpty);
    });

    test('Zeitplan: Tage lesen, Text, Koerper', () {
      final z = Zeitplan.aus({'id': 'z1', 'tage': [5, 1, 2, 3, 4, 9, 2], 'zeit': '06:30', 'aktion': 'an', 'aktiv': true});
      expect(z.tage, [1, 2, 3, 4, 5]);
      expect(z.tageText, 'Mo–Fr');
      expect(z.text, 'Mo–Fr 06:30 · Einschalten');
      expect(z.json, {'tage': [1, 2, 3, 4, 5], 'zeit': '06:30', 'aktion': 'an', 'aktiv': true});
      expect(Zeitplan.aus({'tage': [1, 2, 3, 4, 5, 6, 7]}).tageText, 'Täglich');
      expect(Zeitplan.aus({'tage': [6, 7]}).tageText, 'Sa, So');
      expect(Zeitplan.aus({'tage': [1, 3, 5]}).tageText, 'Mo, Mi, Fr');
      expect(Zeitplan.aus({'tage': [1, 2, 3, 5]}).tageText, 'Mo–Mi, Fr');
      expect(Zeitplan.aus({'aktion': 'aus'}).aktion, ZeitplanAktion.aus);
    });
  });

  test('HttpGeraeteQuelle: Wege und Koerper der Kern-API', () async {
    final w = _Wege({
      'GET /api/geraete': (status: 200, json: {
        'geraete': [{'id': 'luefter-heizraum-r9', 'name': 'Lüfter Heizungsraum', 'an': true, 'erreichbar': true, 'darf_schalten': true}],
      }),
      'GET /api/geraete/luefter-heizraum-r9': (status: 200, json: {
        'geraet': {'id': 'luefter-heizraum-r9', 'name': 'Lüfter Heizungsraum', 'zeitplaene': [{'id': 'z1', 'tage': [1], 'zeit': '07:00', 'aktion': 'an', 'aktiv': true}]},
      }),
      'POST /api/geraete/luefter-heizraum-r9/schalten': (status: 200, json: {'ok': true, 'an': false}),
      'POST /api/geraete/luefter-heizraum-r9/zeitplaene': (status: 200, json: {
        'zeitplan': {'id': 'z2', 'tage': [6, 7], 'zeit': '08:00', 'aktion': 'aus', 'aktiv': true},
      }),
      'PUT /api/geraete/luefter-heizraum-r9/zeitplaene/z2': (status: 200, json: {
        'zeitplan': {'id': 'z2', 'tage': [6, 7], 'zeit': '08:00', 'aktion': 'aus', 'aktiv': false},
      }),
      'DELETE /api/geraete/luefter-heizraum-r9/zeitplaene/z2': (status: 200, json: {'ok': true}),
      'POST /api/geraete/heizkessel-r9/schalten': (status: 502, json: {'error': 'Der Heizkessel antwortet nicht.'}),
      'POST /api/geraete/licht-uv-r2/schalten': (status: 403, json: {'error': 'Dieses Gerät darfst du nicht schalten.'}),
      'POST /api/geraete/werkstatt-r9/komponenten/cover%3A0': (status: 200, json: {'ok': true}),
    });
    final q = HttpGeraeteQuelle(RosenwegApi(w));
    expect((await q.liste()).single.name, 'Lüfter Heizungsraum');
    expect((await q.geraet('luefter-heizraum-r9')).zeitplaene!.single.zeit, '07:00');
    expect(await q.schalten('luefter-heizraum-r9', false), isFalse);
    final z = await q.zeitplanNeu('luefter-heizraum-r9', const Zeitplan(tage: [6, 7], zeit: '08:00', aktion: ZeitplanAktion.aus));
    expect(z.id, 'z2');
    expect((await q.zeitplanAendern('luefter-heizraum-r9', z.mit(aktiv: false))).aktiv, isFalse);
    await q.zeitplanLoeschen('luefter-heizraum-r9', 'z2');
    await expectLater(q.schalten('heizkessel-r9', true), throwsA(isA<ApiFehler>().having((e) => '$e', 'Text', 'Der Heizkessel antwortet nicht.')));
    await expectLater(q.schalten('licht-uv-r2', true), throwsA(isA<KeineBerechtigung>()));
    await q.bedienen('werkstatt-r9', 'cover:0', {'aktion': 'position', 'position': 30});
    expect(w.anfragen, [
      'GET /api/geraete',
      'GET /api/geraete/luefter-heizraum-r9',
      'POST /api/geraete/luefter-heizraum-r9/schalten {"an":false}',
      'POST /api/geraete/luefter-heizraum-r9/zeitplaene {"tage":[6,7],"zeit":"08:00","aktion":"aus","aktiv":true}',
      'PUT /api/geraete/luefter-heizraum-r9/zeitplaene/z2 {"tage":[6,7],"zeit":"08:00","aktion":"aus","aktiv":false}',
      'DELETE /api/geraete/luefter-heizraum-r9/zeitplaene/z2',
      'POST /api/geraete/heizkessel-r9/schalten {"an":true}',
      'POST /api/geraete/licht-uv-r2/schalten {"an":true}',
      'POST /api/geraete/werkstatt-r9/komponenten/cover%3A0 {"aktion":"position","position":30}',
    ]);
  });

  Future<Attrappe> zeigen(WidgetTester t, Size groesse, {bool angemeldet = true, bool technik = false, GeraeteAttrappe? geraete}) async {
    t.view.physicalSize = groesse;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Attrappe(angemeldet: angemeldet, technik: technik);
    final s = RosenwegSitzung(appAngaben, transport: a.transport);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, quelle: a, geraete: geraete ?? a.geraete, angemeldet: angemeldet)));
    addTearDown(() => t.pumpWidget(const SizedBox()));
    await t.pumpAndSettle();
    return a;
  }

  Future<void> zuGeraeten(WidgetTester t) async {
    await t.tap(find.text('Geräte'));
    await t.pumpAndSettle();
  }

  Future<void> bestaetigen(WidgetTester t, String knopf) async {
    await t.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text(knopf)));
    await t.pumpAndSettle();
  }

  testWidgets('Handy: Geräte unten in der Navigation, Liste mit Zustand und Schaltern nur mit Recht', (t) async {
    await zeigen(t, const Size(412, 860));
    expect(find.byType(NavigationBar), findsOneWidget);
    await zuGeraeten(t);
    expect(find.text('Lüfter Heizungsraum'), findsOneWidget);
    expect(find.text('Heizkessel'), findsOneWidget);
    expect(find.text('Warmwasserpumpe'), findsOneWidget);
    expect(find.text('Licht R2 Elektro UV'), findsOneWidget);
    expect(find.text('ROSENWEG 2'), findsOneWidget);
    expect(find.textContaining('An · 38 W'), findsOneWidget);
    // R9: drei Schalter; R2: nicht erreichbar und ohne Recht -> nur Marke
    expect(find.byType(Switch), findsNWidgets(3));
    expect(find.text('NICHT ERREICHBAR'), findsOneWidget);
  });

  testWidgets('Handy: Schalter in der Liste fragt nach und schaltet ueber die API', (t) async {
    final a = await zeigen(t, const Size(412, 860));
    await zuGeraeten(t);
    final kessel = find.descendant(of: find.ancestor(of: find.text('Heizkessel'), matching: find.byType(Card)), matching: find.byType(Switch));
    await t.tap(kessel);
    await t.pumpAndSettle();
    expect(find.text('Einschalten?'), findsOneWidget);
    await t.tap(find.widgetWithText(TextButton, 'Abbrechen'));
    await t.pumpAndSettle();
    expect(a.geraete.schaltungen, isEmpty);
    await t.tap(kessel);
    await t.pumpAndSettle();
    await bestaetigen(t, 'Einschalten');
    expect(a.geraete.schaltungen, [('heizkessel-r9', true)]);
    expect(t.widget<Switch>(kessel).value, isTrue);
    expect(find.textContaining('An · 1.9 kW'), findsOneWidget);
  });

  testWidgets('Handy: Geraet antwortet nicht (502) - Satz der API erscheint', (t) async {
    final a = await zeigen(t, const Size(412, 860));
    await zuGeraeten(t);
    a.geraete.schaltFehler = ApiFehler(502, 'Das Gerät antwortet nicht.');
    await t.tap(find.text('Lüfter Heizungsraum'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ausschalten').first); // Knopf (die Zeitplaene stehen darunter)
    await t.pumpAndSettle();
    await bestaetigen(t, 'Ausschalten');
    expect(find.text('Schalten nicht möglich: Das Gerät antwortet nicht.'), findsOneWidget);
    expect(a.geraete.schaltungen, isEmpty);
  });

  testWidgets('Handy: Geraet mit Zeitplaenen; neuer Zeitplan, pausieren, loeschen', (t) async {
    // 560 px: die Knopfleiste des Basis-Dialogs (Löschen, Abbrechen, Speichern)
    // ist mit der Test-Schrift Ahem breiter als mit Roboto
    final a = await zeigen(t, const Size(560, 900));
    await zuGeraeten(t);
    await t.tap(find.text('Lüfter Heizungsraum'));
    await t.pumpAndSettle();
    expect(find.text('Zeitpläne'), findsOneWidget);
    expect(find.text('07:00  Täglich'), findsOneWidget);
    expect(find.text('21:30  Täglich'), findsOneWidget);

    // neu: Sa, So um 07:00 ausschalten
    await t.tap(find.widgetWithText(TextButton, 'Zeitplan'));
    await t.pumpAndSettle();
    expect(find.text('Neuer Zeitplan'), findsOneWidget);
    await t.tap(find.text('Sa, So'));
    await t.pump();
    await t.tap(find.text('Ausschalten').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Speichern'));
    await t.pumpAndSettle();
    expect(find.text('Neuer Zeitplan'), findsNothing);
    expect(find.text('07:00  Sa, So'), findsOneWidget);
    final neu = (await a.geraete.zeitplaene('luefter-heizraum-r9')).last;
    expect(neu.tage, [6, 7]);
    expect((neu.zeit, neu.aktion, neu.aktiv), ('07:00', ZeitplanAktion.aus, true));

    // pausieren ueber den Schalter der Zeile
    final zeile = find.ancestor(of: find.text('21:30  Täglich'), matching: find.byType(ListTile));
    await t.tap(find.descendant(of: zeile, matching: find.byType(Switch)));
    await t.pumpAndSettle();
    expect(find.text('Ausschalten · pausiert'), findsOneWidget);
    expect((await a.geraete.zeitplaene('luefter-heizraum-r9')).firstWhere((z) => z.id == 'z2').aktiv, isFalse);

    // loeschen mit Rueckfrage
    await t.tap(find.text('07:00  Sa, So'));
    await t.pumpAndSettle();
    expect(find.text('Zeitplan bearbeiten'), findsOneWidget);
    await t.tap(find.text('Löschen'));
    // waehrend der Rueckfrage dreht im Dialog der Ladekreis: nicht auf Ruhe warten
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Zeitplan löschen?'), findsOneWidget);
    await bestaetigen(t, 'Löschen');
    expect(find.text('07:00  Sa, So'), findsNothing);
    expect(await a.geraete.zeitplaene('luefter-heizraum-r9'), hasLength(2));
  });

  testWidgets('Zeitplan ohne Tag wird nicht gespeichert', (t) async {
    final a = await zeigen(t, const Size(412, 860));
    await zuGeraeten(t);
    await t.tap(find.text('Heizkessel'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(TextButton, 'Zeitplan'));
    await t.pumpAndSettle();
    for (final tag in ['Mo', 'Di', 'Mi', 'Do', 'Fr']) {
      await t.tap(find.widgetWithText(FilterChip, tag));
      await t.pump();
    }
    await t.pumpAndSettle();
    await t.tap(find.text('Speichern'));
    await t.pumpAndSettle();
    expect(find.text('Bitte mindestens einen Tag wählen.'), findsOneWidget);
    expect(await a.geraete.zeitplaene('heizkessel-r9'), hasLength(1));
  });

  testWidgets('Ohne Recht: nur Zustand, keine Schalter und keine Zeitplaene', (t) async {
    await zeigen(t, const Size(412, 860));
    await zuGeraeten(t);
    await t.tap(find.text('Licht R2 Elektro UV'));
    await t.pumpAndSettle();
    expect(find.text('Nur Anzeige: Schalten ist für deine Gruppe nicht freigegeben.'), findsOneWidget);
    expect(find.textContaining('Das Gerät antwortet nicht.'), findsOneWidget);
    expect(find.text('Einschalten'), findsNothing);
    expect(find.text('Zeitpläne'), findsNothing);
  });

  testWidgets('Technik darf auch R2 (die API meldet darf_schalten)', (t) async {
    await zeigen(t, const Size(412, 1100), technik: true);
    await zuGeraeten(t);
    await t.tap(find.text('Licht R2 Elektro UV'));
    await t.pumpAndSettle();
    expect(find.text('Zeitpläne'), findsOneWidget);
    // nicht erreichbar: Knoepfe da, aber gesperrt
    expect(t.widget<ButtonStyleButton>(find.ancestor(of: find.text('Einschalten'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton))).onPressed, isNull);
  });

  testWidgets('Desktop: Geraete in der Seitenleiste, Liste links, Geraet rechts', (t) async {
    final a = await zeigen(t, const Size(1280, 900));
    expect(find.byType(NavigationRail), findsOneWidget);
    await zuGeraeten(t);
    expect(find.text('ROSENWEG 9'), findsOneWidget);
    // erstes Geraet gewaehlt
    expect(find.text('Lüfter Heizungsraum'), findsNWidgets(2));
    expect(find.text('Zeitpläne'), findsOneWidget);
    await t.tap(find.text('Heizkessel'));
    await t.pumpAndSettle();
    await t.tap(find.text('Einschalten'));
    await t.pumpAndSettle();
    await bestaetigen(t, 'Einschalten');
    expect(a.geraete.schaltungen, [('heizkessel-r9', true)]);
    expect(find.text('An · 1.9 kW'), findsOneWidget); // Liste links nachgefuehrt
  });

  testWidgets('Sensor: Messwerte in Liste und Geraet, ohne Schalter und Zeitplaene', (t) async {
    await zeigen(t, const Size(412, 900));
    await zuGeraeten(t);
    expect(find.text('BLU-Sensoren Heizungsraum'), findsNothing); // nur Technik
    expect(find.textContaining('24.5 °C · 58 %'), findsOneWidget);
    await t.tap(find.text('Klima Heizungsraum'));
    await t.pumpAndSettle();
    expect(find.text('Messwerte'), findsWidgets);
    expect(find.text('Temperatur'), findsOneWidget);
    expect(find.text('Feuchte'), findsOneWidget);
    expect(find.textContaining('Shelly'), findsOneWidget);
    expect(find.text('Einschalten'), findsNothing);
    expect(find.text('Zeitpläne'), findsNothing);
  });

  testWidgets('Technik: BLU-Sensoren unter ihrem Geraet, veraltet markiert', (t) async {
    await zeigen(t, const Size(412, 900), technik: true);
    await zuGeraeten(t);
    await t.scrollUntilVisible(find.text('BLU-Sensoren Heizungsraum'), 100);
    await t.tap(find.text('BLU-Sensoren Heizungsraum'));
    await t.pumpAndSettle();
    expect(find.text('Fenster Heizungsraum'), findsOneWidget);
    expect(find.text('offen'), findsOneWidget);
    expect(find.text('keine Bewegung'), findsOneWidget);
    expect(find.textContaining('veraltet · vor 3 Tagen'), findsOneWidget);
  });

  testWidgets('Technik: Skript des Luefters stoppen, Messungen des Hauptschalters', (t) async {
    final a = await zeigen(t, const Size(412, 900), technik: true);
    await zuGeraeten(t);
    await t.tap(find.text('Lüfter Heizungsraum'));
    await t.pumpAndSettle();
    expect(find.text('Einzelheiten'), findsOneWidget);
    expect(find.text('Skript Nachlauf'), findsOneWidget);
    expect(find.text('Energie 112 kWh · Gerät 41.2 °C'), findsOneWidget);
    final zeile = find.ancestor(of: find.text('Skript Nachlauf'), matching: find.byType(Row));
    await t.tap(find.descendant(of: zeile, matching: find.byType(Switch)));
    await t.pumpAndSettle();
    expect(find.text('Stoppen?'), findsOneWidget);
    await bestaetigen(t, 'Stoppen');
    expect(a.geraete.bedienungen.map((b) => '${b.$1} ${b.$2} ${b.$3}'), ['luefter-heizraum-r9 script:1 {laufen: false}']);
  });

  testWidgets('Licht und Rollladen bedienen (nur bedienbar)', (t) async {
    final g = GeraeteAttrappe(alleArten: true);
    await zeigen(t, const Size(412, 1000), geraete: g);
    await zuGeraeten(t);
    await t.scrollUntilVisible(find.text('Werkstatt'), 100);
    await t.tap(find.text('Werkstatt'));
    await t.pumpAndSettle();
    expect(find.text('Deckenlicht'), findsOneWidget);
    expect(find.text('40 % offen'), findsOneWidget);
    expect(find.text('Zähler 17'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Auf'), 100);
    await t.tap(find.text('Auf'));
    await t.pumpAndSettle();
    expect(find.text('100 % offen'), findsOneWidget);
    final licht = find.ancestor(of: find.text('Deckenlicht'), matching: find.byType(Row));
    await t.scrollUntilVisible(find.text('Deckenlicht'), -100);
    await t.tap(find.descendant(of: licht, matching: find.byType(Switch)));
    await t.pumpAndSettle();
    await bestaetigen(t, 'Ausschalten');
    expect(g.bedienungen.map((b) => '${b.$1} ${b.$2} ${b.$3}'), [
      'werkstatt-r9 cover:0 {aktion: auf}',
      'werkstatt-r9 light:0 {an: false}',
    ]);
  });

  testWidgets('Ohne Anmeldung: kein Bereich Geräte', (t) async {
    await zeigen(t, const Size(412, 860), angemeldet: false);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Geräte'), findsNothing);
  });
}
