// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../geraete/daten.dart';
import '../geraete/quelle.dart';
import 'komponenten.dart';

/// Bereich „Geräte“: schaltbare Geraete (Shelly, spaeter Entfeuchter) mit
/// Zustand, Leistung und Zeitplaenen. Gedacht vor allem fuer die geteilten
/// Telefone, auf denen die Shelly-App nicht geht.
///
/// Handy: Karten mit Schalter, ein Tipp oeffnet das Geraet (Zustand,
/// Zeitplaene). Desktop (ab 840 px): Liste links, Geraet rechts.
///
/// Wer schalten darf, sagt die API (`darf_schalten`); ohne Recht zeigt die
/// App nur den Zustand, ohne Schalter und ohne Zeitplaene.
class GeraeteSeite extends StatefulWidget {
  const GeraeteSeite({super.key, required this.quelle, this.aktualisierung = const Duration(seconds: 20), this.neuLaden});
  final GeraeteQuelle quelle;

  /// Wie oft Liste und Geraet neu geladen werden (Zeitplaene schalten auch).
  final Duration aktualisierung;

  /// Zaehlt hoch, wenn oben „Neu laden“ gedrueckt wird.
  final Listenable? neuLaden;

  @override
  State<GeraeteSeite> createState() => _GeraeteSeiteState();
}

class _GeraeteSeiteState extends State<GeraeteSeite> with WidgetsBindingObserver {
  List<Geraet>? _liste;
  Object? _fehler;
  Timer? _uhr;
  AppLifecycleState _zustand = AppLifecycleState.resumed;
  final _beschaeftigt = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.neuLaden?.addListener(_laden);
    _laden();
    _uhr = Timer.periodic(widget.aktualisierung, (_) {
      if (_zustand == AppLifecycleState.resumed) _laden(still: true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.neuLaden?.removeListener(_laden);
    _uhr?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) => _zustand = s;

  Future<void> _laden({bool still = false}) async {
    if (!still) setState(() => _fehler = null);
    try {
      final l = await widget.quelle.liste();
      if (mounted) setState(() => _liste = l);
    } catch (e) {
      Protokoll.schreiben('Geräte: Liste laden', e);
      if (mounted && (!still || _liste == null)) setState(() => _fehler = e);
    }
  }

  /// Das Geraet hat sich geaendert (Schalten in der Einzelansicht).
  void _ersetzen(Geraet g) {
    final l = _liste;
    if (l == null || !mounted) return;
    setState(() => _liste = [for (final x in l) x.id == g.id ? x.mit(an: g.an, leistungW: g.leistungW) : x]);
  }

  Future<void> _schalten(Geraet g, bool an) async {
    setState(() => _beschaeftigt.add(g.id));
    final neu = await geraetSchalten(context, widget.quelle, g, an);
    if (!mounted) return;
    setState(() => _beschaeftigt.remove(g.id));
    if (neu != null) {
      _ersetzen(g.mit(an: neu));
      unawaited(_laden(still: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = _liste;
    if (l == null) {
      final e = _fehler;
      if (e != null) return FehlerAnzeige.aus(e, nochmals: _laden);
      return const LadeAnzeige(text: 'Lade Geräte …');
    }
    if (l.isEmpty) {
      return ListView(padding: const EdgeInsets.all(16), children: const [Text('Für dich ist kein Gerät freigegeben.')]);
    }
    return Column(children: [
      if (_fehler case final f?) Padding(padding: const EdgeInsets.all(8), child: Hinweis(fehlerFuerPerson(f).text, art: HinweisArt.warnung)),
      Expanded(
        child: RosenwegMasterDetail<Geraet>(
          gewaehlt: l.first,
          listeBreite: 300,
          leerText: 'Bitte links ein Gerät wählen.',
          detailTitel: (g) => g.name,
          liste: (context, gewaehlt, waehlen) => _GeraeteListe(
            geraete: l,
            gewaehlt: gewaehlt,
            waehlen: waehlen,
            schalten: _schalten,
            beschaeftigt: _beschaeftigt,
            neuLaden: _laden,
          ),
          detail: (context, g) => GeraetDetail(
            key: ValueKey(g.id),
            quelle: widget.quelle,
            id: g.id,
            vorab: l.firstWhere((x) => x.id == g.id, orElse: () => g),
            aktualisierung: widget.aktualisierung,
            beiAenderung: _ersetzen,
          ),
        ),
      ),
    ]);
  }
}

/// Fragt nach, schaltet und meldet Fehler (403, 502 mit dem Satz der API).
/// Liefert den neuen Zustand, null bei Abbruch oder Fehler.
Future<bool?> geraetSchalten(BuildContext context, GeraeteQuelle quelle, Geraet g, bool an) async {
  final ok = await frage(context, an ? 'Einschalten?' : 'Ausschalten?', g.name, ja: an ? 'Einschalten' : 'Ausschalten');
  if (!ok || !context.mounted) return null;
  try {
    return await quelle.schalten(g.id, an);
  } catch (e) {
    Protokoll.schreiben('Geräte: Schalten ${g.id}', e);
    if (context.mounted) zeigeMeldung(context, 'Schalten nicht möglich: ${fehlerFuerPerson(e).text}', fehler: true);
    return null;
  }
}

/// Farbe und Text des Zustands.
StatusArt _art(Geraet g) => !g.erreichbar || g.alarm
    ? StatusArt.schlecht
    : !g.mitHauptschalter
        ? StatusArt.info
        : (g.an == true ? StatusArt.gut : StatusArt.grau);

IconData _symbol(Geraet g) {
  final n = g.name.toLowerCase();
  return switch (g.typ) {
    GeraeteTyp.entfeuchter => Icons.water_drop_outlined,
    GeraeteTyp.sensor => n.contains('gas')
        ? Icons.gas_meter_outlined
        : n.contains('klima')
            ? Icons.thermostat
            : Icons.sensors,
    GeraeteTyp.schalter => n.contains('licht')
        ? Icons.lightbulb_outline
        : n.contains('lüfter')
            ? Icons.air
            : n.contains('pumpe')
                ? Icons.water
                : Icons.power_settings_new,
  };
}

/// „An · 38 W“, „Aus“, „Nicht erreichbar“; Sensoren: „24.5 °C · 58 %“.
String zustandZeile(Geraet g) {
  if (!g.mitHauptschalter && g.erreichbar) return g.messwerteKurz.isEmpty ? g.zustandText : g.messwerteKurz;
  return [g.zustandText, if (g.erreichbar && g.leistungText != null) g.leistungText!].join(' · ');
}

/// Marke rechts in der Liste: Alarm, nicht erreichbar, sonst Zustand (Sensoren ohne).
Widget _marke(Geraet g) {
  if (g.alarm) return const StatusSchild('ALARM', art: StatusArt.schlecht);
  if (!g.mitHauptschalter && g.erreichbar) return const SizedBox.shrink();
  return StatusSchild(g.zustandText.toUpperCase(), art: _art(g));
}

class _GeraeteListe extends StatelessWidget {
  const _GeraeteListe({
    required this.geraete,
    required this.gewaehlt,
    required this.waehlen,
    required this.schalten,
    required this.beschaeftigt,
    required this.neuLaden,
  });
  final List<Geraet> geraete;
  final Geraet? gewaehlt;
  final void Function(Geraet) waehlen;
  final Future<void> Function(Geraet, bool) schalten;
  final Set<String> beschaeftigt;
  final Future<void> Function() neuLaden;

  Map<String, List<Geraet>> get _gruppen {
    final g = <String, List<Geraet>>{};
    for (final x in geraete) {
      g.putIfAbsent(x.hausName, () => []).add(x);
    }
    return g;
  }

  /// Schalter direkt in der Liste: nur mit Recht und wenn das Geraet antwortet.
  Widget? _schalter(Geraet g) {
    if (!g.darfSchalten || !g.erreichbar || g.an == null) return null;
    return Switch(
      value: g.an!,
      onChanged: beschaeftigt.contains(g.id) ? null : (an) => schalten(g, an),
    );
  }

  @override
  Widget build(BuildContext context) {
    final breit = Fensterklasse.von(context).istBreit;
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    final gruppen = _gruppen;
    final mitKopf = gruppen.length > 1 || breit;
    Widget kopf(String haus) => Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
          child: Text(haus.toUpperCase(), style: t.labelSmall?.copyWith(color: f.onSurfaceVariant, letterSpacing: 0.8)),
        );

    if (!breit) {
      return RefreshIndicator(
        onRefresh: neuLaden,
        child: ListView(padding: const EdgeInsets.all(12), children: [
          for (final e in gruppen.entries) ...[
            if (mitKopf) kopf(e.key),
            for (final g in e.value)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => waehlen(g),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                    child: Row(children: [
                      Icon(_symbol(g), color: _art(g).farbe(f)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(g.name, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                          Text(
                            [if (g.ort.isNotEmpty) g.ort, zustandZeile(g)].join(' · '),
                            style: t.bodySmall?.copyWith(color: f.onSurfaceVariant),
                          ),
                        ]),
                      ),
                      const SizedBox(width: 8),
                      _schalter(g) ?? _marke(g),
                    ]),
                  ),
                ),
              ),
          ],
        ]),
      );
    }
    return ListView(padding: const EdgeInsets.all(8), children: [
      for (final e in gruppen.entries) ...[
        kopf(e.key),
        for (final g in e.value)
          ListTile(
            dense: true,
            selected: g == gewaehlt,
            leading: Icon(_symbol(g), color: _art(g).farbe(f), size: 20),
            title: Text(g.name),
            subtitle: Text(zustandZeile(g)),
            onTap: () => waehlen(g),
          ),
      ],
    ]);
  }
}

/// Ein Geraet: Zustand, Leistung, Schalter und Zeitplaene.
class GeraetDetail extends StatefulWidget {
  const GeraetDetail({
    super.key,
    required this.quelle,
    required this.id,
    this.vorab,
    this.aktualisierung = const Duration(seconds: 20),
    this.beiAenderung,
  });
  final GeraeteQuelle quelle;
  final String id;

  /// Zeile aus der Liste: sofort sichtbar, bis das Geraet geladen ist.
  final Geraet? vorab;
  final Duration aktualisierung;
  final ValueChanged<Geraet>? beiAenderung;

  @override
  State<GeraetDetail> createState() => _GeraetDetailState();
}

class _GeraetDetailState extends State<GeraetDetail> {
  Geraet? _g;
  Object? _fehler;
  bool _schaltet = false;
  final _bedient = <String>{};
  Timer? _uhr;

  @override
  void initState() {
    super.initState();
    _laden();
    _uhr = Timer.periodic(widget.aktualisierung, (_) => _laden(still: true));
  }

  @override
  void dispose() {
    _uhr?.cancel();
    super.dispose();
  }

  Future<void> _laden({bool still = false}) async {
    if (!still) setState(() => _fehler = null);
    try {
      final g = await widget.quelle.geraet(widget.id);
      if (!mounted) return;
      setState(() {
        _g = g;
        _fehler = null;
      });
      widget.beiAenderung?.call(g);
    } catch (e) {
      Protokoll.schreiben('Geräte: ${widget.id} laden', e);
      if (mounted && (!still || _g == null)) setState(() => _fehler = e);
    }
  }

  Future<void> _schalten(Geraet g, bool an) async {
    setState(() => _schaltet = true);
    final neu = await geraetSchalten(context, widget.quelle, g, an);
    if (!mounted) return;
    setState(() {
      _schaltet = false;
      if (neu != null) _g = g.mit(an: neu);
    });
    if (neu != null) {
      widget.beiAenderung?.call(g.mit(an: neu));
      unawaited(_laden(still: true));
    }
  }

  /// Komponente bedienen (Licht, Rollladen, Skript …), danach neu laden.
  Future<void> _bedienen(Geraet g, Komponente k, Map<String, Object?> koerper, {String? frageText}) async {
    if (frageText != null) {
      final an = koerper['an'] ?? koerper['laufen'];
      final skript = koerper.containsKey('laufen');
      final titel = skript ? (an == true ? 'Starten?' : 'Stoppen?') : (an == true ? 'Einschalten?' : 'Ausschalten?');
      final ja = skript ? (an == true ? 'Starten' : 'Stoppen') : (an == true ? 'Einschalten' : 'Ausschalten');
      if (!await frage(context, titel, frageText, ja: ja) || !mounted) return;
    }
    setState(() => _bedient.add(k.key));
    try {
      await widget.quelle.bedienen(g.id, k.key, koerper);
    } catch (e) {
      Protokoll.schreiben('Geräte: Bedienen ${g.id}/${k.key}', e);
      if (mounted) zeigeMeldung(context, 'Nicht möglich: ${fehlerFuerPerson(e).text}', fehler: true);
    }
    await _laden(still: true);
    if (mounted) setState(() => _bedient.remove(k.key));
  }

  Future<void> _zeitplanBearbeiten(Geraet g, [Zeitplan? alt]) async {
    final gespeichert = await zeigeZeitplanDialog(
      context,
      alt: alt,
      speichern: (z) => alt == null ? widget.quelle.zeitplanNeu(g.id, z) : widget.quelle.zeitplanAendern(g.id, z),
      loeschen: alt == null ? null : () => widget.quelle.zeitplanLoeschen(g.id, alt.id),
    );
    if (gespeichert == true) await _laden(still: true);
  }

  Future<void> _aktivUmschalten(Geraet g, Zeitplan z, bool aktiv) async {
    final neu = z.mit(aktiv: aktiv);
    setState(() => _g = g.mit(zeitplaene: [for (final x in g.zeitplaene ?? const <Zeitplan>[]) x.id == z.id ? neu : x]));
    try {
      await widget.quelle.zeitplanAendern(g.id, neu);
    } catch (e) {
      Protokoll.schreiben('Geräte: Zeitplan ${g.id}/${z.id}', e);
      if (mounted) zeigeMeldung(context, 'Nicht gespeichert: ${fehlerFuerPerson(e).text}', fehler: true);
    }
    await _laden(still: true);
  }

  Widget _fehlerAnzeige(Object e) {
    if (e is KeineBerechtigung || (e is ApiFehler && e.status == 403)) {
      return const Padding(padding: EdgeInsets.all(16), child: Text('Für dieses Gerät bist du nicht freigeschaltet.'));
    }
    if (e is ApiFehler && e.status == 404) {
      return const Padding(padding: EdgeInsets.all(16), child: Text('Dieses Gerät gibt es nicht (mehr).'));
    }
    return FehlerAnzeige.aus(e, nochmals: _laden);
  }

  @override
  Widget build(BuildContext context) {
    final g = _g ?? widget.vorab;
    final e = _fehler;
    if (g == null) return e != null ? _fehlerAnzeige(e) : const LadeAnzeige(text: 'Lade Gerät …');
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    final breit = Fensterklasse.von(context).istBreit;
    final ort = [if (g.ort.isNotEmpty) g.ort, if (g.hausName.isNotEmpty) g.hausName, if (g.ueberText.isNotEmpty) g.ueberText].join(' · ');
    // Der Hauptschalter steht schon in der Zustandskarte (mit seinen Messungen)
    final teile = [
      for (final k in g.komponenten)
        if (!(g.mitHauptschalter && _hauptschalter(g) == k)) k,
    ];
    return ListView(padding: const EdgeInsets.all(12), children: [
      if (breit) Text(g.name, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
      if (ort.isNotEmpty) Text(ort, style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
      if (e != null && _g == null) Padding(padding: const EdgeInsets.only(top: 8), child: _fehlerAnzeige(e)),
      if (!g.erreichbar)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Hinweis('Das Gerät antwortet nicht. Der Zustand erscheint wieder, sobald es erreichbar ist.', art: HinweisArt.warnung),
        ),
      const SizedBox(height: 8),
      if (g.mitHauptschalter) _zustandKarte(g),
      if (teile.isNotEmpty) ...[
        if (g.mitHauptschalter) const SizedBox(height: 8),
        Abschnitt(
          titel: g.mitHauptschalter ? 'Einzelheiten' : 'Messwerte',
          symbol: g.mitHauptschalter ? Icons.tune : Icons.sensors,
          kind: KomponentenListe(
            komponenten: teile,
            beschaeftigt: _bedient,
            bedienen: (k, koerper, {frageText}) => _bedienen(g, k, koerper, frageText: frageText),
          ),
        ),
      ],
      if (g.darfSchalten && g.mitHauptschalter) ...[const SizedBox(height: 8), _zeitplaene(g)],
    ]);
  }

  /// Die Schalter-Komponente, die dem Hauptschalter entspricht (`switch:0`).
  static Komponente? _hauptschalter(Geraet g) =>
      g.komponenten.where((k) => k.art == KomponentenArt.schalter && k.key == 'switch:0').firstOrNull;

  Widget _zustandKarte(Geraet g) {
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    final farbe = _art(g).farbe(f);
    final kannSchalten = g.darfSchalten && g.erreichbar && !_schaltet && _g != null;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(_symbol(g), size: 40, color: farbe),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(g.zustandText, style: t.headlineSmall?.copyWith(color: farbe, fontWeight: FontWeight.w600)),
                if (g.erreichbar && g.leistungText != null) Text('Leistung ${g.leistungText}', style: t.bodyMedium),
                if (_hauptschalter(g) case final h? when g.erreichbar && (h.energieKwh != null || h.temperaturC != null))
                  Text(
                    [
                      if (h.energieKwh != null) 'Energie ${Komponente.zahlText(h.energieKwh!, 'kWh')}',
                      if (h.temperaturC != null) 'Gerät ${Komponente.zahlText(h.temperaturC!, '°C')}',
                    ].join(' · '),
                    style: t.bodySmall?.copyWith(color: f.onSurfaceVariant),
                  ),
              ]),
            ),
          ]),
          if (g.darfSchalten) ...[
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: kannSchalten && g.an != true ? () => _schalten(g, true) : null,
                  icon: const Icon(Icons.power_settings_new),
                  label: const Text('Einschalten'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: kannSchalten && g.an != false ? () => _schalten(g, false) : null,
                  icon: const Icon(Icons.power_off_outlined),
                  label: const Text('Ausschalten'),
                ),
              ),
            ]),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text('Nur Anzeige: Schalten ist für deine Gruppe nicht freigegeben.', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
            ),
        ]),
      ),
    );
  }

  Widget _zeitplaene(Geraet g) {
    final liste = [...?g.zeitplaene]..sort((a, b) => a.rang.compareTo(b.rang));
    final voll = liste.length >= Zeitplan.hoechstens;
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    return Abschnitt(
      titel: 'Zeitpläne',
      symbol: Icons.schedule,
      erklaerung: 'Der Server schaltet zu diesen Zeiten (Schweizer Zeit), auch wenn die App zu ist.',
      aktion: TextButton.icon(
        onPressed: voll || g.zeitplaene == null ? null : () => _zeitplanBearbeiten(g),
        icon: const Icon(Icons.add),
        label: const Text('Zeitplan'),
      ),
      kind: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (g.zeitplaene == null)
          const Padding(padding: EdgeInsets.all(8), child: Center(child: CircularProgressIndicator()))
        else if (liste.isEmpty)
          Text('Noch kein Zeitplan.', style: t.bodyMedium?.copyWith(color: f.onSurfaceVariant)),
        for (final z in liste)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              z.aktion == ZeitplanAktion.an ? Icons.power_settings_new : Icons.power_off_outlined,
              color: z.aktiv ? (z.aktion == ZeitplanAktion.an ? RosenwegFarben.gut : f.onSurfaceVariant) : f.outline,
            ),
            title: Text('${z.zeit}  ${z.tageText}', style: z.aktiv ? null : TextStyle(color: f.outline)),
            subtitle: Text(z.aktiv ? z.aktion.text : '${z.aktion.text} · pausiert'),
            trailing: Switch(value: z.aktiv, onChanged: (a) => _aktivUmschalten(g, z, a)),
            onTap: () => _zeitplanBearbeiten(g, z),
          ),
        if (voll)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Höchstens ${Zeitplan.hoechstens} Zeitpläne je Gerät.', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
          ),
      ]),
    );
  }
}

/// Dialog fuer einen Zeitplan (neu oder bearbeiten). true = gespeichert
/// oder geloescht. Fehler der API (z. B. zu viele) bleiben im Dialog stehen.
Future<bool?> zeigeZeitplanDialog(
  BuildContext context, {
  Zeitplan? alt,
  required Future<Zeitplan> Function(Zeitplan) speichern,
  Future<void> Function()? loeschen,
}) {
  var z = alt ?? const Zeitplan(tage: [1, 2, 3, 4, 5], zeit: '07:00', aktion: ZeitplanAktion.an);
  final form = GlobalKey<FormState>();
  return zeigeFormularDialog(
    context,
    titel: alt == null ? 'Neuer Zeitplan' : 'Zeitplan bearbeiten',
    formKey: form,
    onSpeichern: () => speichern(z),
    onLoeschen: loeschen == null
        ? null
        : () async {
            if (!await frage(context, 'Zeitplan löschen?', z.text, ja: 'Löschen', gefaehrlich: true)) {
              throw _Abgebrochen();
            }
            await loeschen();
          },
    // das Form legt der Dialog selbst an (formKey)
    child: StatefulBuilder(
      builder: (context, neu) => _ZeitplanFelder(zeitplan: z, geaendert: (x) => neu(() => z = x)),
    ),
  );
}

/// Loeschen abgebrochen: der Dialog bleibt offen.
class _Abgebrochen extends ApiFehler {
  _Abgebrochen() : super(0, 'Nicht gelöscht.');
}

class _ZeitplanFelder extends StatelessWidget {
  const _ZeitplanFelder({required this.zeitplan, required this.geaendert});
  final Zeitplan zeitplan;
  final ValueChanged<Zeitplan> geaendert;

  Future<void> _zeitWaehlen(BuildContext context) async {
    final teile = zeitplan.zeit.split(':');
    final w = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.tryParse(teile.first) ?? 7, minute: int.tryParse(teile.last) ?? 0),
      helpText: 'Uhrzeit (Schweizer Zeit)',
      builder: (c, kind) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: kind!),
    );
    if (w != null) {
      geaendert(zeitplan.mit(zeit: '${w.hour.toString().padLeft(2, '0')}:${w.minute.toString().padLeft(2, '0')}'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final tage = zeitplan.tage.toSet();
    void setzen(Set<int> s) => geaendert(zeitplan.mit(tage: s.toList()..sort()));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text('Tage', style: t.labelLarge),
      const SizedBox(height: 6),
      FormField<Set<int>>(
        initialValue: tage,
        validator: (_) => zeitplan.tage.isEmpty ? 'Bitte mindestens einen Tag wählen.' : null,
        builder: (feld) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (var d = 1; d <= 7; d++)
              FilterChip(
                label: Text(Zeitplan.tagKurz[d - 1]),
                selected: tage.contains(d),
                showCheckmark: false,
                onSelected: (an) => setzen(an ? ({...tage, d}) : (tage.toSet()..remove(d))),
              ),
          ]),
          Wrap(spacing: 4, children: [
            TextButton(onPressed: () => setzen({1, 2, 3, 4, 5}), child: const Text('Mo–Fr')),
            TextButton(onPressed: () => setzen({6, 7}), child: const Text('Sa, So')),
            TextButton(onPressed: () => setzen({1, 2, 3, 4, 5, 6, 7}), child: const Text('Täglich')),
          ]),
          if (feld.hasError && zeitplan.tage.isEmpty)
            Text(feld.errorText!, style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error)),
        ]),
      ),
      const SizedBox(height: 12),
      Text('Uhrzeit', style: t.labelLarge),
      const SizedBox(height: 6),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: () => _zeitWaehlen(context),
          icon: const Icon(Icons.schedule),
          label: Text(zeitplan.zeit, style: t.titleMedium),
        ),
      ),
      const SizedBox(height: 16),
      Text('Aktion', style: t.labelLarge),
      const SizedBox(height: 6),
      SegmentedButton<ZeitplanAktion>(
        segments: const [
          ButtonSegment(value: ZeitplanAktion.an, icon: Icon(Icons.power_settings_new), label: Text('Einschalten')),
          ButtonSegment(value: ZeitplanAktion.aus, icon: Icon(Icons.power_off_outlined), label: Text('Ausschalten')),
        ],
        selected: {zeitplan.aktion},
        onSelectionChanged: (s) => geaendert(zeitplan.mit(aktion: s.first)),
      ),
      const SizedBox(height: 8),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Aktiv'),
        subtitle: const Text('Pausierte Zeitpläne bleiben gespeichert, schalten aber nicht.'),
        value: zeitplan.aktiv,
        onChanged: (a) => geaendert(zeitplan.mit(aktiv: a)),
      ),
    ]);
  }
}
