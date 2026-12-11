// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../geraete/quelle.dart';
import '../quelle.dart';
import 'detail.dart';
import 'geraete.dart';
import 'werte.dart';

/// Die App: Uebersicht der Anlagen und je Anlage Werte und Schema.
///
/// Die Solaranlage ist ohne Anmeldung sichtbar: [angemeldet] false zeigt die
/// App ohne Anmeldung (`rosenwegStarten(…, ohneAnmeldung:)`), mit dem Knopf
/// „Anmelden“, der Heizung, Enthaertung und Werte je Wohnung freischaltet.
/// Welche Anlagen und Werte eine Person sieht, entscheidet allein die API.
///
/// Handy: Uebersicht, ein Tipp oeffnet die Anlage (Reiter Werte/Schema).
/// Desktop (ab 840 px): Liste links, breites Schema rechts (wie anlagen.html).
///
/// Angemeldet gibt es zwei Bereiche: „Anlagen“ und „Geräte“ (schaltbare
/// Geraete mit Zeitplaenen, [GeraeteSeite]); Handy mit Navigation unten,
/// Desktop links. Ohne Anmeldung nur die Anlagen.
class Haupt extends StatefulWidget {
  const Haupt({
    super.key,
    required this.sitzung,
    this.angemeldet = true,
    this.quelle,
    this.geraete,
    this.aktualisierung = const Duration(seconds: 20),
  });
  final RosenwegSitzung sitzung;
  final bool angemeldet;

  /// Fuer Tests und Vorfuehrdaten; sonst die Kern-API ([HttpAnlagenQuelle]).
  final AnlagenQuelle? quelle;

  /// Fuer Tests und Vorfuehrdaten; sonst die Kern-API ([HttpGeraeteQuelle]).
  final GeraeteQuelle? geraete;

  /// Wie oft die Liste neu geladen wird (die Seite: 20 s).
  final Duration aktualisierung;

  @override
  State<Haupt> createState() => _HauptState();
}

class _HauptState extends State<Haupt> with WidgetsBindingObserver {
  late final AnlagenQuelle _quelle = widget.quelle ?? _echteQuelle();
  late final GeraeteQuelle _geraete = widget.geraete ?? HttpGeraeteQuelle(widget.sitzung.api);
  final _geraeteNeu = ValueNotifier(0);
  AnlagenListe? _liste;
  Object? _fehler;
  Timer? _uhr;
  AppLifecycleState _zustand = AppLifecycleState.resumed;

  AnlagenQuelle _echteQuelle() {
    final s = widget.sitzung;
    final basis = s.app.konfig.api;
    if (!widget.angemeldet) {
      return HttpAnlagenQuelle(api: RosenwegApi(OffenerTransport(basis: basis)), basis: basis);
    }
    return HttpAnlagenQuelle(api: s.api, basis: basis, token: s.zugang.zugangsToken, sse: !s.geteiltesTelefon);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _laden();
    _uhr = Timer.periodic(widget.aktualisierung, (_) {
      if (_zustand == AppLifecycleState.resumed) _laden(still: true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _uhr?.cancel();
    _geraeteNeu.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) => _zustand = s;

  Future<void> _laden({bool still = false}) async {
    if (!still) setState(() => _fehler = null);
    try {
      final l = await _quelle.liste();
      if (mounted) setState(() => _liste = l);
    } catch (e) {
      Protokoll.schreiben('Anlagen: Liste laden', e);
      // Beim stillen Nachladen bleibt die alte Liste stehen
      if (mounted && (!still || _liste == null)) setState(() => _fehler = e);
    }
  }

  void _standNeu(Stand s) {
    final l = _liste;
    if (l == null) return;
    final alt = l.anlagen.where((z) => z.id == s.id).firstOrNull;
    if (alt == null || (alt.status == s.status && alt.verbunden == s.verbunden)) return;
    setState(() => _liste = AnlagenListe(
          anlagen: [for (final z in l.anlagen) z.id == s.id ? z.mitStand(s) : z],
          angemeldet: l.angemeldet,
        ));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.sitzung;
    return RosenwegGeruest(
      titel: Text(s.app.name),
      logo: Padding(padding: const EdgeInsets.all(10), child: FarbLogo(sitzung: s, klein: true)),
      aktionen: [
        if (!widget.angemeldet)
          TextButton.icon(onPressed: s.anmeldungZeigen, icon: const Icon(Icons.login), label: const Text('Anmelden'))
        else
          IconButton(
            tooltip: 'Neu laden',
            onPressed: () {
              _laden();
              _geraeteNeu.value++;
            },
            icon: const Icon(Icons.refresh),
          ),
        _Menue(sitzung: s, angemeldet: widget.angemeldet),
      ],
      sitzung: widget.angemeldet ? s : null,
      untertitel: 'Steuerung & Anlagen',
      maxBreite: null,
      inhalt: widget.angemeldet ? null : _inhalt(context),
      ziele: widget.angemeldet
          ? [
              GeruestZiel(titel: 'Anlagen', symbol: Icons.solar_power_outlined, gewaehltSymbol: Icons.solar_power, seite: _inhalt),
              GeruestZiel(
                titel: 'Geräte',
                symbol: Icons.toggle_off_outlined,
                gewaehltSymbol: Icons.toggle_on,
                seite: (_) => GeraeteSeite(quelle: _geraete, aktualisierung: widget.aktualisierung, neuLaden: _geraeteNeu),
              ),
            ]
          : const [],
    );
  }

  Widget _inhalt(BuildContext context) {
    final l = _liste;
    if (l == null) {
      final e = _fehler;
      if (e != null) return FehlerAnzeige.aus(e, nochmals: _laden);
      return const LadeAnzeige(text: 'Lade Anlagen …');
    }
    // Wer nicht angemeldet ist, sieht auch hier nur das, was die API ohne Anmeldung hergibt.
    final anmeldeHinweis = !l.angemeldet
        ? Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Hinweis('Mit Anmeldung siehst du auch Heizung und Enthärtung.', art: HinweisArt.info),
          )
        : null;
    if (l.anlagen.isEmpty) {
      return ListView(padding: const EdgeInsets.all(16), children: [
        Text(l.angemeldet ? 'Für deine Gruppe ist keine Anlage freigegeben.' : 'Bitte anmelden, um alle Anlagen zu sehen.'),
        if (!l.angemeldet)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Align(alignment: Alignment.centerLeft, child: FilledButton.icon(onPressed: widget.sitzung.anmeldungZeigen, icon: const Icon(Icons.login), label: const Text('Anmelden'))),
          ),
      ]);
    }
    return Column(children: [
      if (_fehler case final f?) Padding(padding: const EdgeInsets.all(8), child: Hinweis(fehlerFuerPerson(f).text, art: HinweisArt.warnung)),
      Expanded(
        child: RosenwegMasterDetail<AnlagenZeile>(
          gewaehlt: l.anlagen.first,
          listeBreite: 260,
          leerText: 'Bitte links eine Anlage wählen.',
          detailTitel: (z) => z.name,
          liste: (context, gewaehlt, waehlen) => _ListeAnsicht(zeilen: l.anlagen, gewaehlt: gewaehlt, waehlen: waehlen, unten: anmeldeHinweis, neuLaden: _laden),
          detail: (context, z) => AnlageDetail(
            quelle: _quelle,
            id: z.id,
            angemeldet: widget.angemeldet,
            beiStand: _standNeu,
            anmelden: widget.sitzung.anmeldungZeigen,
          ),
        ),
      ),
    ]);
  }
}

/// Uebersicht: Handy als Karten (was Aufmerksamkeit braucht, steht oben),
/// Desktop als Seitenleiste nach Haus gruppiert.
class _ListeAnsicht extends StatelessWidget {
  const _ListeAnsicht({required this.zeilen, required this.gewaehlt, required this.waehlen, this.unten, required this.neuLaden});
  final List<AnlagenZeile> zeilen;
  final AnlagenZeile? gewaehlt;
  final void Function(AnlagenZeile) waehlen;
  final Widget? unten;
  final Future<void> Function() neuLaden;

  @override
  Widget build(BuildContext context) {
    final breit = Fensterklasse.von(context).istBreit;
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    if (!breit) {
      final sortiert = [...zeilen]..sort((a, b) => a.status.rang.compareTo(b.status.rang));
      return RefreshIndicator(
        onRefresh: neuLaden,
        child: ListView(padding: const EdgeInsets.all(12), children: [
          if (unten != null) unten!,
          for (final z in sortiert)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => waehlen(z),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(z.name, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                        if (z.kurz.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(z.kurz.map((k) => k.text).join(' · '), style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
                          ),
                      ]),
                    ),
                    const SizedBox(width: 8),
                    StatusSchild(z.status.text.toUpperCase(), art: statusArt(z.status)),
                  ]),
                ),
              ),
            ),
        ]),
      );
    }
    final gruppen = <String, List<AnlagenZeile>>{};
    for (final z in zeilen) {
      gruppen.putIfAbsent(z.hausName, () => []).add(z);
    }
    return ListView(padding: const EdgeInsets.all(8), children: [
      for (final g in gruppen.entries) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
          child: Text(g.key.toUpperCase(), style: t.labelSmall?.copyWith(color: f.onSurfaceVariant, letterSpacing: 0.8)),
        ),
        for (final z in g.value)
          ListTile(
            dense: true,
            selected: z == gewaehlt,
            title: Text(z.kurzName),
            trailing: StufenPunkt(z.status),
            onTap: () => waehlen(z),
          ),
      ],
      if (unten != null) Padding(padding: const EdgeInsets.only(top: 12), child: unten!),
    ]);
  }
}

/// Menue oben rechts: Anmeldung (echter Stand aus der Basis), Ueber, Abmelden.
/// Auf geteilten Telefonen meldet Rosenweg Geraet ab, dann gibt es den Punkt nicht.
class _Menue extends StatelessWidget {
  const _Menue({required this.sitzung, required this.angemeldet});
  final RosenwegSitzung sitzung;
  final bool angemeldet;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        tooltip: 'Mehr',
        onSelected: (w) async {
          switch (w) {
            case 'anmeldung':
              await zeigeAnmeldung(context, sitzung);
            case 'ueber':
              await zeigeUeber(context, sitzung.app);
            case 'abmelden':
              if (await frage(context, 'Abmelden?', 'Danach siehst du nur noch die Solaranlage.', ja: 'Abmelden')) {
                await sitzung.abmelden();
              }
          }
        },
        itemBuilder: (_) => [
          if (angemeldet) PopupMenuItem(value: 'anmeldung', child: Text('Anmeldung: ${sitzung.name ?? 'angemeldet'}')),
          PopupMenuItem(value: 'ueber', child: Text('Über ${sitzung.app.name}')),
          if (angemeldet && !sitzung.geteiltesTelefon) const PopupMenuItem(value: 'abmelden', child: Text('Abmelden')),
        ],
      );
}
