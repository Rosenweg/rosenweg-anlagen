// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../geraete/daten.dart';

/// Bedient eine Komponente: `POST /api/geraete/:id/komponenten/:key`.
/// [frageText] != null: vorher nachfragen (Ein/Aus, Skripte).
typedef KomponenteBedienen = Future<void> Function(Komponente k, Map<String, Object?> koerper, {String? frageText});

/// Die Teile eines Geraets (`komponenten[]`): Schalter, Licht, Rollladen,
/// Leistung, Eingaenge, Messwerte, BLE-Geraete mit ihren Messwerten und
/// Skripte. Bedienelemente nur bei `bedienbar` (die API entscheidet).
///
/// Messwerte mit `ble_geraet` stehen unter ihrem BLE-Geraet; Werte mit
/// `zuletzt` aelter als 24 h sind als veraltet gekennzeichnet.
class KomponentenListe extends StatelessWidget {
  const KomponentenListe({super.key, required this.komponenten, required this.bedienen, this.beschaeftigt = const {}, this.jetzt});
  final List<Komponente> komponenten;
  final KomponenteBedienen bedienen;

  /// Keys, die gerade bedient werden (Bedienelemente gesperrt).
  final Set<String> beschaeftigt;

  /// Fuer Tests; sonst jetzt.
  final DateTime? jetzt;

  @override
  Widget build(BuildContext context) {
    final bleKeys = {for (final k in komponenten) if (k.art == KomponentenArt.bleGeraet) k.key};
    final zeilen = <Widget>[];
    for (final k in komponenten) {
      // Messwerte eines BLE-Geraets kommen unter das Geraet
      if (k.art == KomponentenArt.messwert && bleKeys.contains(k.bleGeraet)) continue;
      if (k.art == KomponentenArt.bleGeraet) {
        zeilen.add(_BleGeraet(
          geraet: k,
          werte: [for (final w in komponenten) if (w.art == KomponentenArt.messwert && w.bleGeraet == k.key) w],
          jetzt: jetzt,
        ));
      } else {
        zeilen.add(_Zeile(k: k, bedienen: bedienen, gesperrt: beschaeftigt.contains(k.key), jetzt: jetzt));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < zeilen.length; i++) ...[if (i > 0) const Divider(height: 16), zeilen[i]],
    ]);
  }
}

/// „vor 3 Min.“, „vor 2 Std.“, „vor 3 Tagen“.
String vorText(DateTime z, [DateTime? jetzt]) {
  final d = (jetzt ?? DateTime.now()).difference(z);
  if (d.inMinutes < 1) return 'gerade eben';
  if (d.inHours < 1) return 'vor ${d.inMinutes} Min.';
  if (d.inDays < 1) return 'vor ${d.inHours} Std.';
  return d.inDays == 1 ? 'vor 1 Tag' : 'vor ${d.inDays} Tagen';
}

/// Klein und grau: „Leistung 38 W · Energie 112.4 kWh“.
Widget _details(BuildContext context, List<String> teile) {
  if (teile.isEmpty) return const SizedBox.shrink();
  final t = Theme.of(context).textTheme;
  return Text(teile.join(' · '), style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant));
}

List<String> _messung(Komponente k) => [
      if (k.leistungW != null) 'Leistung ${Komponente.zahlText(k.leistungW!, 'W')}',
      if (k.spannungV != null) 'Spannung ${Komponente.zahlText(k.spannungV!, 'V')}',
      if (k.energieKwh != null) 'Energie ${Komponente.zahlText(k.energieKwh!, 'kWh')}',
      if (k.temperaturC != null) 'Temperatur ${Komponente.zahlText(k.temperaturC!, '°C')}',
    ];

Widget _veraltet(BuildContext context, Komponente k, DateTime? jetzt) {
  final z = k.zuletzt;
  if (z == null) return const SizedBox.shrink();
  final alt = k.veraltet(jetzt);
  final f = Theme.of(context).colorScheme;
  return Text(
    alt ? 'veraltet · ${vorText(z, jetzt)}' : vorText(z, jetzt),
    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: alt ? RosenwegFarben.warnung : f.onSurfaceVariant),
  );
}

class _Zeile extends StatelessWidget {
  const _Zeile({required this.k, required this.bedienen, required this.gesperrt, this.jetzt});
  final Komponente k;
  final KomponenteBedienen bedienen;
  final bool gesperrt;
  final DateTime? jetzt;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    final bedienbar = k.bedienbar && !gesperrt;
    Widget kopf(String rechts, {Widget? schalter, Color? farbe}) => Row(children: [
          Expanded(child: Text(k.titel, style: t.bodyLarge)),
          if (schalter == null) Text(rechts, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600, color: farbe)),
          ?schalter,
        ]);
    Switch? schalter(bool? an, String frageName) => !k.bedienbar || an == null
        ? null
        : Switch(
            value: an,
            onChanged: bedienbar ? (neu) => bedienen(k, {'an': neu}, frageText: frageName) : null,
          );
    String anText(bool? an) => switch (an) { true => 'An', false => 'Aus', null => '–' };

    switch (k.art) {
      case KomponentenArt.schalter:
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          kopf(anText(k.an), schalter: schalter(k.an, k.titel)),
          _details(context, _messung(k)),
        ]);
      case KomponentenArt.licht:
        final h = k.helligkeit;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          kopf(anText(k.an), schalter: schalter(k.an, k.titel)),
          if (h != null)
            k.bedienbar
                ? Row(children: [
                    const Icon(Icons.brightness_6_outlined, size: 18),
                    Expanded(
                      child: Slider(
                        value: h.clamp(0, 100).toDouble(),
                        max: 100,
                        divisions: 20,
                        label: '${h.round()} %',
                        onChanged: bedienbar ? (_) {} : null,
                        onChangeEnd: bedienbar ? (w) => bedienen(k, {'helligkeit': w.round()}) : null,
                      ),
                    ),
                    SizedBox(width: 44, child: Text('${h.round()} %', textAlign: TextAlign.end)),
                  ])
                : _details(context, ['Helligkeit ${h.round()} %']),
          _details(context, _messung(k)),
        ]);
      case KomponentenArt.rollladen:
        final p = k.position;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          kopf([if (p != null) '${p.round()} % offen', if (p == null) rollladenText(k.zustand)].join()),
          if (p != null) _details(context, [rollladenText(k.zustand)]),
          if (k.bedienbar)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(spacing: 8, runSpacing: 4, children: [
                OutlinedButton.icon(
                  onPressed: bedienbar ? () => bedienen(k, {'aktion': 'auf'}) : null,
                  icon: const Icon(Icons.arrow_upward),
                  label: const Text('Auf'),
                ),
                OutlinedButton.icon(
                  onPressed: bedienbar ? () => bedienen(k, {'aktion': 'stopp'}) : null,
                  icon: const Icon(Icons.stop),
                  label: const Text('Stopp'),
                ),
                OutlinedButton.icon(
                  onPressed: bedienbar ? () => bedienen(k, {'aktion': 'zu'}) : null,
                  icon: const Icon(Icons.arrow_downward),
                  label: const Text('Zu'),
                ),
              ]),
            ),
          if (k.bedienbar && p != null)
            Slider(
              value: p.clamp(0, 100).toDouble(),
              max: 100,
              divisions: 20,
              label: '${p.round()} %',
              onChanged: bedienbar ? (_) {} : null,
              onChangeEnd: bedienbar ? (w) => bedienen(k, {'aktion': 'position', 'position': w.round()}) : null,
            ),
          _details(context, _messung(k)),
        ]);
      case KomponentenArt.leistung:
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          kopf(k.leistungW == null ? '–' : Komponente.zahlText(k.leistungW!, 'W')),
          _details(context, _messung(k).where((x) => !x.startsWith('Leistung')).toList()),
        ]);
      case KomponentenArt.eingang:
        final z = k.zustand;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          kopf(z is bool ? (z ? 'Ein' : 'Aus') : (k.prozent != null ? Komponente.zahlText(k.prozent!, '%') : '–')),
          _details(context, [
            if (z is bool && k.prozent != null) Komponente.zahlText(k.prozent!, '%'),
            if (k.zaehler != null) 'Zähler ${Komponente.zahlText(k.zaehler!, '')}',
          ]),
        ]);
      case KomponentenArt.messwert:
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          kopf(k.wertText, farbe: k.alarm ? f.error : (k.veraltet(jetzt) ? f.onSurfaceVariant : null)),
          _veraltet(context, k, jetzt),
        ]);
      case KomponentenArt.skript:
        final l = k.laeuft;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Icon(Icons.code, size: 18),
            const SizedBox(width: 6),
            Expanded(child: Text('Skript ${k.titel}', style: t.bodyLarge)),
            if (k.bedienbar && l != null)
              Switch(value: l, onChanged: bedienbar ? (neu) => bedienen(k, {'laufen': neu}, frageText: 'Skript ${k.titel}') : null)
            else
              Text(l == true ? 'läuft' : 'gestoppt', style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
          ]),
          if (k.fehler != null) Text(k.fehler!, style: t.bodySmall?.copyWith(color: f.error)),
        ]);
      case KomponentenArt.bleGeraet || KomponentenArt.unbekannt:
        return kopf('');
    }
  }
}

/// Rollladen-Zustand der Shelly (`open`, `closed`, `opening`, `closing`, `stopped`, `calibrating`).
String rollladenText(Object? z) => switch (z) {
      'open' => 'offen',
      'closed' => 'geschlossen',
      'opening' => 'fährt auf',
      'closing' => 'fährt zu',
      'stopped' => 'angehalten',
      'calibrating' => 'kalibriert',
      null => '–',
      _ => '$z',
    };

/// Ein Bluetooth-Sensor mit Batterie, Empfang, letzter Meldung und seinen Messwerten.
class _BleGeraet extends StatelessWidget {
  const _BleGeraet({required this.geraet, required this.werte, this.jetzt});
  final Komponente geraet;
  final List<Komponente> werte;
  final DateTime? jetzt;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    final b = geraet.batterie;
    final alt = geraet.veraltet(jetzt);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Icon(Icons.bluetooth, size: 18, color: alt ? RosenwegFarben.warnung : f.primary),
        const SizedBox(width: 6),
        Expanded(child: Text(geraet.titel, style: t.titleSmall)),
        if (b != null)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(b < 20 ? Icons.battery_alert : Icons.battery_std, size: 16, color: b < 20 ? f.error : f.onSurfaceVariant),
            Text(Komponente.zahlText(b, '%'), style: t.bodySmall),
          ]),
      ]),
      _details(context, [
        if (geraet.zuletzt != null) (alt ? 'veraltet · ' : '') + vorText(geraet.zuletzt!, jetzt),
        if (geraet.rssi != null) 'Empfang ${Komponente.zahlText(geraet.rssi!, 'dBm')}',
      ]),
      for (final w in werte)
        Padding(
          padding: const EdgeInsets.only(left: 24, top: 4),
          child: Row(children: [
            Expanded(child: Text(w.titel)),
            Text(
              w.wertText,
              style: t.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600,
                color: w.alarm ? f.error : (w.veraltet(jetzt) ? f.onSurfaceVariant : null),
              ),
            ),
          ]),
        ),
    ]);
  }
}
