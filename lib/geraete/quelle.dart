// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'daten.dart';

/// Woher die App die Geraete holt: nur die Kern-API (`/api/geraete`), mit
/// der Anmeldung wie die uebrigen Anlagen-Aufrufe. Die API schaltet die
/// Geraete und fuehrt die Zeitplaene aus; sie prueft die Rechte (403) und
/// meldet ein stummes Geraet mit 502. Austauschbar fuer Tests
/// ([GeraeteAttrappe]).
abstract class GeraeteQuelle {
  Future<List<Geraet>> liste();

  /// Mit Zeitplaenen (wer schalten darf).
  Future<Geraet> geraet(String id);

  /// Liefert den neuen Zustand.
  Future<bool> schalten(String id, bool an);

  /// `POST /api/geraete/:id/komponenten/:key`; [koerper] je Art, z. B.
  /// `{an: true}`, `{helligkeit: 40}`, `{aktion: 'auf'}`, `{laufen: false}`.
  Future<void> bedienen(String id, String key, Map<String, Object?> koerper);

  Future<List<Zeitplan>> zeitplaene(String id);
  Future<Zeitplan> zeitplanNeu(String id, Zeitplan z);
  Future<Zeitplan> zeitplanAendern(String id, Zeitplan z);
  Future<void> zeitplanLoeschen(String id, String zeitplanId);
}

/// Die echte Quelle: Kern-API.
class HttpGeraeteQuelle implements GeraeteQuelle {
  HttpGeraeteQuelle(this.api);
  final RosenwegApi api;

  static String _p(String id) => '/api/geraete/${Uri.encodeComponent(id)}';

  static Object? _wert(Object? j, String name) => j is Map ? j[name] : null;

  static List<dynamic> _feld(Object? j, String name) {
    final w = j is Map ? j[name] : null;
    return w is List ? w : const [];
  }

  @override
  Future<List<Geraet>> liste() async => [for (final g in _feld(await api.get('/api/geraete'), 'geraete')) Geraet.aus(g)];

  @override
  Future<Geraet> geraet(String id) async => Geraet.aus((await api.objekt(_p(id)))['geraet']);

  @override
  Future<bool> schalten(String id, bool an) async {
    final j = await api.post('${_p(id)}/schalten', {'an': an});
    return j is Map && j['an'] is bool ? j['an'] as bool : an;
  }

  @override
  Future<void> bedienen(String id, String key, Map<String, Object?> koerper) async {
    await api.post('${_p(id)}/komponenten/${Uri.encodeComponent(key)}', koerper);
  }

  @override
  Future<List<Zeitplan>> zeitplaene(String id) async => [for (final z in _feld(await api.get('${_p(id)}/zeitplaene'), 'zeitplaene')) Zeitplan.aus(z)];

  @override
  Future<Zeitplan> zeitplanNeu(String id, Zeitplan z) async => Zeitplan.aus(_wert(await api.post('${_p(id)}/zeitplaene', z.json), 'zeitplan'));

  @override
  Future<Zeitplan> zeitplanAendern(String id, Zeitplan z) async =>
      Zeitplan.aus(_wert(await api.put('${_p(id)}/zeitplaene/${Uri.encodeComponent(z.id)}', z.json), 'zeitplan'));

  @override
  Future<void> zeitplanLoeschen(String id, String zeitplanId) async {
    await api.delete('${_p(id)}/zeitplaene/${Uri.encodeComponent(zeitplanId)}');
  }
}
