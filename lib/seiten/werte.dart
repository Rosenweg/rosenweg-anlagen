// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';

StatusArt statusArt(Stufe s) => switch (s) {
      Stufe.ok => StatusArt.gut,
      Stufe.warn => StatusArt.warn,
      Stufe.alarm => StatusArt.schlecht,
      Stufe.keineVerbindung => StatusArt.grau,
    };

/// Farbpunkt der Stufe (Liste, Live-Anzeige).
class StufenPunkt extends StatelessWidget {
  const StufenPunkt(this.stufe, {super.key, this.groesse = 10});
  final Stufe stufe;
  final double groesse;

  @override
  Widget build(BuildContext context) => Semantics(
        label: stufe.text,
        child: Container(
          width: groesse,
          height: groesse,
          decoration: BoxDecoration(color: statusArt(stufe).farbe(Theme.of(context).colorScheme), shape: BoxShape.circle),
        ),
      );
}

/// Werte-Karten der Handy-Ansicht (wie die Karten der Website): Werte nach
/// `gruppe` zusammengefasst; ein einzelner Wert gross, mehrere als Zeilen;
/// Schalter nur, wo die API `schaltbar` meldet.
class WerteKarten extends StatelessWidget {
  const WerteKarten({super.key, required this.info, required this.stand, required this.schalten, this.beschaeftigt = const {}});
  final AnlagenInfo info;
  final Stand? stand;

  /// Schalter angetippt: (Wert, gewuenschter Zustand).
  final void Function(WertDef wert, bool an) schalten;
  final Set<String> beschaeftigt;

  @override
  Widget build(BuildContext context) {
    final gruppen = <String, List<WertDef>>{};
    for (final w in info.werte) {
      gruppen.putIfAbsent(w.gruppe ?? w.label, () => []).add(w);
    }
    return LayoutBuilder(builder: (context, c) {
      final spalten = c.maxWidth >= 900 ? 3 : (c.maxWidth >= 560 ? 2 : 1);
      final breite = (c.maxWidth - (spalten - 1) * 8) / spalten;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final g in gruppen.entries)
            SizedBox(width: breite, child: _Karte(titel: g.key, werte: g.value, stand: stand, schalten: schalten, beschaeftigt: beschaeftigt)),
        ],
      );
    });
  }
}

class _Karte extends StatelessWidget {
  const _Karte({required this.titel, required this.werte, required this.stand, required this.schalten, required this.beschaeftigt});
  final String titel;
  final List<WertDef> werte;
  final Stand? stand;
  final void Function(WertDef, bool) schalten;
  final Set<String> beschaeftigt;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    Stufe? stufe;
    for (final w in werte) {
      final s = stand?.werte[w.key]?.s;
      if (s != null && s != Stufe.ok && stufe != Stufe.alarm) stufe = s;
    }
    final hinweis = werte.map((w) => w.hinweis).whereType<String>().firstOrNull;
    final einzel = werte.length == 1 && !werte.first.schaltbar;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text(titel, style: t.labelLarge?.copyWith(color: f.onSurfaceVariant))),
              if (stufe != null) StatusSchild(stufe.text, art: statusArt(stufe)),
            ]),
            const SizedBox(height: 4),
            if (einzel)
              _Gross(def: werte.first, wert: stand?.werte[werte.first.key])
            else
              for (final w in werte) _Zeile(def: w, wert: stand?.werte[w.key], schalten: schalten, beschaeftigt: beschaeftigt.contains(w.key)),
            if (hinweis != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(hinweis, style: t.bodySmall?.copyWith(color: f.onSurfaceVariant))),
          ],
        ),
      ),
    );
  }
}

class _Gross extends StatelessWidget {
  const _Gross({required this.def, required this.wert});
  final WertDef def;
  final WertStand? wert;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    final w = wert;
    final klein = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: w?.t ?? '–', style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()])),
        if (def.einheit.isNotEmpty) TextSpan(text: ' ${def.einheit}', style: klein),
        if (w?.r != null) TextSpan(text: '  ${w!.r}', style: klein),
      ]),
    );
  }
}

class _Zeile extends StatelessWidget {
  const _Zeile({required this.def, required this.wert, required this.schalten, required this.beschaeftigt});
  final WertDef def;
  final WertStand? wert;
  final void Function(WertDef, bool) schalten;
  final bool beschaeftigt;

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final w = wert;
    final an = w?.an ?? false;
    final text = '${w?.t ?? '–'}${def.einheit.isNotEmpty && w != null && w.t != '–' && def.typ != 'bool' ? ' ${def.einheit}' : ''}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(child: Text(def.label, style: TextStyle(color: f.onSurfaceVariant))),
        Text(text, style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
        if (def.schaltbar) ...[
          const SizedBox(width: 8),
          FilledButton.tonal(
            onPressed: beschaeftigt ? null : () => schalten(def, !an),
            child: Text(an ? 'Ausschalten' : 'Einschalten'),
          ),
        ],
      ]),
    );
  }
}
