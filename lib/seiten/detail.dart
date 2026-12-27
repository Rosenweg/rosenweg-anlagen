// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:url_launcher/url_launcher.dart';

import '../daten.dart';
import '../quelle.dart';
import '../schema_ansicht.dart';
import 'werte.dart';

/// Eine Anlage mit Live-Werten.
///
/// Handy (Fenster schmaler als 840 px): Reiter „Werte“ (Karten) und „Schema“
/// (Hochformat). Desktop: das breite Schema und darunter die Schalter, wie
/// die Website (anlagen.html). Die Werte kommen per Server-Sent Events alle 3 s;
/// ob jemand schalten darf, sagt allein die API (`schaltbar`).
class AnlageDetail extends StatefulWidget {
  const AnlageDetail({
    super.key,
    required this.quelle,
    required this.id,
    this.angemeldet = true,
    this.beiStand,
    this.anmelden,
  });
  final AnlagenQuelle quelle;
  final String id;
  final bool angemeldet;

  /// Neuer Stand (die Liste zieht Status und Punkt nach).
  final ValueChanged<Stand>? beiStand;

  /// „Anmelden“ bei 401 (ohne Anmeldung).
  final VoidCallback? anmelden;

  @override
  State<AnlageDetail> createState() => _AnlageDetailState();
}

class _AnlageDetailState extends State<AnlageDetail> {
  AnlagenInfo? _info;
  Stand? _stand;
  Object? _fehler;
  StreamSubscription<Stand>? _abo;
  String _reiter = 'werte';
  final _beschaeftigt = <String>{};

  @override
  void initState() {
    super.initState();
    _laden();
  }

  @override
  void dispose() {
    _abo?.cancel();
    super.dispose();
  }

  Future<void> _laden() async {
    await _abo?.cancel();
    _abo = null;
    setState(() {
      _fehler = null;
      _info = null;
    });
    try {
      final (info, stand) = await widget.quelle.anlage(widget.id);
      if (!mounted) return;
      setState(() {
        _info = info;
        _stand = stand;
      });
      widget.beiStand?.call(stand);
      _abo = widget.quelle.live(widget.id).listen(
        (s) {
          if (!mounted) return;
          setState(() => _stand = s);
          widget.beiStand?.call(s);
        },
        onError: (Object e) {
          if (mounted) setState(() => _fehler = e);
        },
      );
    } catch (e) {
      Protokoll.schreiben('Anlagen: ${widget.id} laden', e);
      if (mounted) setState(() => _fehler = e);
    }
  }

  Future<void> _schalten(WertDef w, bool an) async {
    final ok = await frage(context, an ? 'Einschalten?' : 'Ausschalten?', w.label, ja: an ? 'Einschalten' : 'Ausschalten');
    if (!ok || !mounted) return;
    setState(() => _beschaeftigt.add(w.key));
    try {
      await widget.quelle.schalten(widget.id, w.key, an);
    } catch (e) {
      Protokoll.schreiben('Anlagen: Schalten ${widget.id}/${w.key}', e);
      if (mounted) zeigeMeldung(context, 'Schalten nicht möglich: ${fehlerFuerPerson(e).text}', fehler: true);
    } finally {
      if (mounted) setState(() => _beschaeftigt.remove(w.key));
    }
  }

  Widget _kopf(AnlagenInfo i) {
    final s = _stand;
    final f = Theme.of(context).colorScheme;
    final breit = Fensterklasse.von(context).istBreit;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: 4,
      children: [
        if (breit) Text(i.name, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)) else const SizedBox.shrink(),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
          if (i.technikLink != null)
            TextButton.icon(
              onPressed: () => launchUrl(Uri.parse(i.technikLink!), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('Technik-HMI'),
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: f.surfaceContainerHighest, borderRadius: BorderRadius.circular(999)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              StufenPunkt(s?.status ?? Stufe.keineVerbindung),
              const SizedBox(width: 6),
              Text(s != null && s.verbunden ? 'live · ${uhrText(s.ts)}' : 'keine Verbindung', style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
        ]),
      ],
    );
  }

  /// Hh:mm:ss wie `toLocaleTimeString('de-CH')`.
  static String uhrText(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';

  Widget _schalter(AnlagenInfo i) {
    final sw = i.schaltbare;
    if (sw.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Schalten (Technik)', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 4),
            for (final w in sw)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Expanded(child: Text(w.label)),
                  Text(_stand?.werte[w.key]?.t ?? '–', style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    onPressed: _beschaeftigt.contains(w.key) ? null : () => _schalten(w, !(_stand?.werte[w.key]?.an ?? false)),
                    child: Text((_stand?.werte[w.key]?.an ?? false) ? 'Ausschalten' : 'Einschalten'),
                  ),
                ]),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _fehlerAnzeige(Object e) {
    if (e is NichtAngemeldet && !widget.angemeldet) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Diese Anlage sehen nur angemeldete Personen.'),
          const SizedBox(height: 12),
          if (widget.anmelden != null) FilledButton.icon(onPressed: widget.anmelden, icon: const Icon(Icons.login), label: const Text('Anmelden')),
        ]),
      );
    }
    if (e is KeineBerechtigung || (e is ApiFehler && e.status == 403)) {
      return const Padding(padding: EdgeInsets.all(16), child: Text('Für diese Anlage sind Sie nicht freigeschaltet.'));
    }
    if (e is ApiFehler && e.status == 404) {
      return const Padding(padding: EdgeInsets.all(16), child: Text('Diese Anlage gibt es nicht (mehr).'));
    }
    return FehlerAnzeige.aus(e, nochmals: _laden);
  }

  @override
  Widget build(BuildContext context) {
    final e = _fehler;
    if (e != null && _info == null) return _fehlerAnzeige(e);
    final i = _info;
    if (i == null) return const LadeAnzeige(text: 'Lade Anlage …');
    final s = _stand;
    final breit = Fensterklasse.von(context).istBreit;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        _kopf(i),
        if (e != null) Padding(padding: const EdgeInsets.only(top: 8), child: _fehlerAnzeige(e)),
        if (s != null && !s.verbunden)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Hinweis('Keine Verbindung zur Anlage. Die Werte erscheinen wieder, sobald sie erreichbar ist.', art: HinweisArt.warnung),
          ),
        const SizedBox(height: 8),
        if (breit) ...[
          SchemaAnsicht(quelle: widget.quelle, schema: i.schema, stand: s, mehrNachAnmeldung: i.mehrNachAnmeldung),
          _schalter(i),
        ] else ...[
          ReiterLeiste(
            reiter: const [ReiterEintrag(id: 'werte', titel: 'Werte'), ReiterEintrag(id: 'schema', titel: 'Schema')],
            gewaehlt: _reiter,
            onWechsel: (r) => setState(() => _reiter = r),
          ),
          const SizedBox(height: 12),
          if (_reiter == 'werte')
            WerteKarten(info: i, stand: s, schalten: _schalten, beschaeftigt: _beschaeftigt)
          else
            SchemaAnsicht(quelle: widget.quelle, schema: i.schemaHoch, stand: s, mehrNachAnmeldung: i.mehrNachAnmeldung, hoch: true),
        ],
        if (i.mehrNachAnmeldung && !breit && _reiter == 'werte')
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Werte pro Wohnung nach Anmeldung.', style: Theme.of(context).textTheme.bodySmall),
          ),
      ],
    );
  }
}
