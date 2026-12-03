// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rosenweg_anlagen/daten.dart';
import 'package:rosenweg_anlagen/quelle.dart';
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

String stand(String id, {bool verbunden = true, String t = '4.2'}) => jsonEncode({
      'id': id, 'ts': '2026-12-03T10:00:00.000Z', 'verbunden': verbunden, 'status': verbunden ? 'ok' : 'keine-verbindung',
      'status_text': 'OK', 'werte': {'prod': {'w': 4.2, 't': t, 's': 'ok'}},
    });

String ereignis(String id, {String t = '4.2'}) => 'event: stand\ndata: ${stand(id, t: t)}\n\n';

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  test('Block der Server-Sent Events: Stand, Kommentare und defekte Bloecke werden uebergangen', () {
    expect(HttpAnlagenQuelle.standAusBlock('event: stand\ndata: ${stand('solar-r9')}')!.werte['prod']!.t, '4.2');
    expect(HttpAnlagenQuelle.standAusBlock('retry: 5000'), isNull);
    expect(HttpAnlagenQuelle.standAusBlock('data: {kaputt'), isNull);
    expect(HttpAnlagenQuelle.standAusBlock(': ping'), isNull);
  });

  test('liste, anlage und schalten gehen nur an die Kern-API', () async {
    final w = _Wege({
      'GET /api/anlagen': (status: 200, json: {'angemeldet': false, 'anlagen': [{'id': 'solar-r9', 'name': 'Solaranlage Rosenweg 9', 'haus': 'r9', 'status': 'ok', 'verbunden': true, 'kurz': []}]}),
      'GET /api/anlagen/solar-r9': (status: 200, json: {'anlage': {'id': 'solar-r9', 'name': 'S', 'schema': {'datei': '/img/anlagen/solar-r9.svg', 'breit': 1000, 'hoch': 640, 'hochformat': {'datei': '/img/anlagen/solar-r9-hoch.svg', 'breit': 400, 'hoch': 800}}, 'werte': []}, 'stand': jsonDecode(stand('solar-r9'))}),
      'POST /api/anlagen/heizung-r9/schalten': (status: 200, json: {'ok': true}),
      'GET /api/anlagen/heizung-r9': (status: 401, json: {'error': 'Bitte anmelden.'}),
    });
    final q = HttpAnlagenQuelle(api: RosenwegApi(w), basis: 'https://example.org');
    final l = await q.liste();
    expect(l.angemeldet, isFalse);
    expect(l.anlagen.single.hausName, 'r9');
    final (info, s) = await q.anlage('solar-r9');
    expect(info.schemaHoch.hoch, 800);
    expect(s.werte['prod']!.t, '4.2');
    await q.schalten('heizung-r9', 'ww', true);
    expect(w.anfragen, ['GET /api/anlagen', 'GET /api/anlagen/solar-r9', 'POST /api/anlagen/heizung-r9/schalten {"key":"ww","wert":true}']);
    await expectLater(q.anlage('heizung-r9'), throwsA(isA<NichtAngemeldet>()));
  });

  test('Schema: von der Website, mit ?v=, nur einmal geladen', () async {
    final urls = <Uri>[];
    final c = MockClient((r) async {
      urls.add(r.url);
      return http.Response('<svg/>', 200);
    });
    final q = HttpAnlagenQuelle(api: RosenwegApi(_Wege({})), basis: 'https://example.org', client: c);
    expect(await q.schema('/img/anlagen/solar-r9.svg'), '<svg/>');
    await q.schema('/img/anlagen/solar-r9.svg');
    expect(urls.map((u) => '$u'), ['https://example.org/img/anlagen/solar-r9.svg?v=${HttpAnlagenQuelle.schemaVersion}']);
  });

  test('Live: Server-Sent Events mit Token, ohne Token (offen) ohne Kopf Authorization', () async {
    final koepfe = <String?>[];
    final c = MockClient.streaming((r, body) async {
      koepfe.add(r.headers['Authorization']);
      final c = StreamController<List<int>>();
      c.add(utf8.encode(ereignis('solar-r9', t: '1.0')));
      c.add(utf8.encode(ereignis('solar-r9', t: '2.0').substring(0, 20))); // Block in zwei Stuecken
      c.add(utf8.encode(ereignis('solar-r9', t: '2.0').substring(20)));
      Timer(const Duration(milliseconds: 50), c.close);
      return http.StreamedResponse(c.stream, 200);
    });
    final mit = HttpAnlagenQuelle(api: RosenwegApi(_Wege({})), basis: 'https://example.org', client: c, token: () async => 'tok');
    final erste = await mit.live('solar-r9').take(2).toList();
    expect(erste.map((s) => s.werte['prod']!.t), ['1.0', '2.0']);
    final offen = HttpAnlagenQuelle(api: RosenwegApi(_Wege({})), basis: 'https://example.org', client: c);
    await offen.live('solar-r9').first;
    expect(koepfe, ['Bearer tok', null]);
  });

  test('Live: faellt der Strom aus, kommt der Stand per Abfrage, danach „keine Verbindung“', () async {
    var abfragen = 0;
    final c = MockClient.streaming((r, body) async => http.StreamedResponse(const Stream.empty(), 503));
    final w = _Wege({});
    final q = HttpAnlagenQuelle(api: RosenwegApi(_AbfrageTransport(() {
      abfragen++;
      if (abfragen > 1) return (status: 503, json: {'error': 'weg'});
      return (status: 200, json: {'anlage': {'id': 'solar-r9', 'name': 'S', 'schema': {}, 'werte': []}, 'stand': jsonDecode(stand('solar-r9'))});
    })), basis: 'https://example.org', client: c, takt: const Duration(milliseconds: 10));
    expect(w.anfragen, isEmpty);
    final s = await q.live('solar-r9').take(2).toList();
    expect(s[0].verbunden, isTrue);
    expect(s[1].verbunden, isFalse);
    expect(s[1].status, Stufe.keineVerbindung);
    expect(s[1].werte['prod']!.t, '4.2', reason: 'letzte Werte bleiben stehen');
  });

  test('Live ohne Strom (geteiltes Telefon): nur Abfrage', () async {
    var n = 0;
    final q = HttpAnlagenQuelle(
      api: RosenwegApi(_AbfrageTransport(() {
        n++;
        return (status: 200, json: {'anlage': {'id': 'solar-r9', 'name': 'S', 'schema': {}, 'werte': []}, 'stand': jsonDecode(stand('solar-r9', t: '$n'))});
      })),
      basis: 'https://example.org',
      sse: false,
      takt: const Duration(milliseconds: 10),
    );
    final s = await q.live('solar-r9').take(3).toList();
    expect(s.map((x) => x.werte['prod']!.t), ['1', '2', '3']);
  });
}

class _AbfrageTransport implements Transport {
  _AbfrageTransport(this.antwort);
  final ApiAntwort Function() antwort;
  @override
  Future<ApiAntwort> senden(String methode, String pfad, {Object? koerper}) async => antwort();
}
