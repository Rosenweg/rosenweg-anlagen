// SPDX-License-Identifier: GPL-3.0-or-later
//
// Bildschirmfotos mit den Vorfuehrdaten (Attrappe), nur auf Wunsch:
//   RW_FOTO=$HOME/Downloads flutter test test/bildschirmfoto_test.dart
// Laedt Roboto und die Material-Symbole aus dem Flutter-SDK, sonst zeigen
// Widget-Tests nur Kaesten. Muster: rosenweg-profil.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_anlagen/app.dart';
import 'package:rosenweg_anlagen/attrappe.dart';
import 'package:rosenweg_anlagen/seiten/haupt.dart';

final ziel = Platform.environment['RW_FOTO'];

Future<void> schriften() async {
  final sdk = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
  final ordner = ['$sdk/artifacts/material_fonts', '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts']
      .map(Directory.new)
      .firstWhere((d) => d.existsSync(), orElse: () => Directory('/opt/homebrew/share/flutter/bin/cache/artifacts/material_fonts'));
  Future<void> laden(String familie, List<String> dateien) async {
    final l = FontLoader(familie);
    for (final d in dateien) {
      l.addFont(Future.value(ByteData.sublistView(File('${ordner.path}/$d').readAsBytesSync())));
    }
    await l.load();
  }

  await laden('Roboto', ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']);
  await laden('MaterialIcons', ['MaterialIcons-Regular.otf']);
}

Future<void> foto(WidgetTester t, String datei) async {
  final rb = t.renderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary).first);
  final bild = await t.runAsync(() => rb.toImage(pixelRatio: 2));
  final png = await t.runAsync(() => bild!.toByteData(format: ui.ImageByteFormat.png));
  File('$ziel/$datei').writeAsBytesSync(png!.buffer.asUint8List());
}

void main() {
  setUpAll(() async {
    Protokoll.nurKonsole = true;
    if (ziel != null) await schriften();
  });

  Future<void> zeigen(WidgetTester t, Size groesse, {Phase? phase, bool angemeldet = true, bool technik = false, String? anlage, bool schema = false, List<String> geraete = const []}) async {
    t.view.physicalSize = groesse * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final a = Attrappe(angemeldet: angemeldet, technik: technik, schemaLader: (d) async => File('test/fixtures/${d.split('/').last.split('?').first}').readAsStringSync());
    final s = RosenwegSitzung(appAngaben, transport: a.transport);
    await s.starten();
    await t.pumpWidget(const SizedBox()); // sonst bleibt die Seite der vorigen Aufnahme (Navigator) stehen
    if (phase != null) s.phase = phase;
    await t.pumpWidget(RepaintBoundary(child: RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, quelle: a, geraete: a.geraete, angemeldet: angemeldet))));
    await t.runAsync(() => precacheImage(appAngaben.logo!, t.element(find.byType(MaterialApp))));
    await t.runAsync(() => precacheImage(const AssetImage('assets/logo/rosenweg-anlagen-klein.png'), t.element(find.byType(MaterialApp))));
    await t.pumpAndSettle();
    if (anlage != null) {
      await t.tap(find.text(anlage));
      await t.pumpAndSettle();
    }
    // Bereich Geraete, dann der Reihe nach antippen (leer = nur die Liste)
    for (final g in geraete) {
      await t.tap(find.text(g).last);
      await t.pumpAndSettle();
    }
    if (schema) {
      await t.tap(find.text('Schema'));
      await t.pumpAndSettle();
    }
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pumpAndSettle();
  }

  testWidgets('Fotos', (t) async {
    await zeigen(t, const Size(412, 860), technik: true);
    await foto(t, 'rosenweg-anlagen-handy.png');
    await zeigen(t, const Size(412, 860), technik: true, anlage: 'Heizung Rosenweg 9');
    await foto(t, 'rosenweg-anlagen-handy-werte.png');
    await zeigen(t, const Size(412, 860), technik: true, anlage: 'Heizung Rosenweg 9', schema: true);
    await foto(t, 'rosenweg-anlagen-handy-schema.png');
    await zeigen(t, const Size(1200, 800), technik: true);
    await foto(t, 'rosenweg-anlagen-station.png');
    await zeigen(t, const Size(1200, 800), technik: true, anlage: 'Heizung');
    await foto(t, 'rosenweg-anlagen-station-heizung.png');
    await zeigen(t, const Size(412, 860), geraete: ['Geräte']);
    await foto(t, 'rosenweg-anlagen-handy-geraete.png');
    await zeigen(t, const Size(412, 860), geraete: ['Geräte', 'Lüfter Heizungsraum']);
    await foto(t, 'rosenweg-anlagen-handy-geraet.png');
    await zeigen(t, const Size(412, 860), technik: true, geraete: ['Geräte', 'BLU-Sensoren Heizungsraum']);
    await foto(t, 'rosenweg-anlagen-handy-sensoren.png');
    await zeigen(t, const Size(1200, 800), technik: true, geraete: ['Geräte']);
    await foto(t, 'rosenweg-anlagen-station-geraete.png');
    await zeigen(t, const Size(412, 860), angemeldet: false);
    await foto(t, 'rosenweg-anlagen-ohne-anmeldung.png');
    await zeigen(t, const Size(412, 860), phase: Phase.abgemeldet);
    await foto(t, 'rosenweg-anlagen-anmelden.png');
  }, skip: ziel == null);
}
