// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'daten.dart';
import 'quelle.dart';
import 'schema_svg.dart';

/// Das Schema einer Anlage: das SVG der Website mit den Live-Werten an den
/// `data-wert`-Ankern ([schemaAufbereiten]). Immer auf dunklem Grund, wie die
/// Bilder gezeichnet sind (Farbwelt der Operator-Ansicht der Heizung).
class SchemaAnsicht extends StatefulWidget {
  const SchemaAnsicht({
    super.key,
    required this.quelle,
    required this.schema,
    required this.stand,
    this.mehrNachAnmeldung = false,
    this.hoch = false,
  });
  final AnlagenQuelle quelle;
  final SchemaDatei schema;
  final Stand? stand;
  final bool mehrNachAnmeldung;

  /// Hochformat (Handy): schmal und in der Mitte, sonst so breit wie moeglich.
  final bool hoch;

  @override
  State<SchemaAnsicht> createState() => _SchemaAnsichtState();
}

class _SchemaAnsichtState extends State<SchemaAnsicht> {
  static const grund = Color(0xFF0B1220);
  static const linie = Color(0xFF21385C);
  late Future<String> _svg = widget.quelle.schema(widget.schema.datei);
  String? _zuletzt;
  Stand? _fuerStand;
  bool? _fuerMehr;

  @override
  void didUpdateWidget(SchemaAnsicht alt) {
    super.didUpdateWidget(alt);
    if (alt.schema.datei != widget.schema.datei || alt.quelle != widget.quelle) {
      _svg = widget.quelle.schema(widget.schema.datei);
      _zuletzt = null;
    }
  }

  String _bild(String roh) {
    if (_zuletzt == null || !identical(_fuerStand, widget.stand) || _fuerMehr != widget.mehrNachAnmeldung) {
      _zuletzt = schemaAufbereiten(roh, werte: widget.stand?.werte ?? const {}, mehrNachAnmeldung: widget.mehrNachAnmeldung);
      _fuerStand = widget.stand;
      _fuerMehr = widget.mehrNachAnmeldung;
    }
    return _zuletzt!;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
        future: _svg,
        builder: (context, s) {
          if (s.hasError) {
            return FehlerAnzeige(
              text: 'Das Schema konnte nicht geladen werden.',
              details: '${s.error}',
              nochmals: () => setState(() => _svg = widget.quelle.schema(widget.schema.datei)),
            );
          }
          final roh = s.data;
          if (roh == null) return const SizedBox(height: 240, child: LadeAnzeige(text: 'Lade Schema …'));
          final verhaeltnis = widget.schema.breit / widget.schema.hoch;
          // Wie die Seite: hoechstens bis zum unteren Fensterrand (Kopf und Schalter eingerechnet)
          final hoeheMax = (MediaQuery.sizeOf(context).height - 260).clamp(320.0, 4000.0);
          final breiteMax = widget.hoch ? 460.0 : hoeheMax * verhaeltnis;
          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: breiteMax + 18),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: grund, border: Border.all(color: linie), borderRadius: BorderRadius.circular(12)),
                child: AspectRatio(
                  aspectRatio: verhaeltnis,
                  child: Semantics(
                    label: 'Schema der Anlage',
                    child: SvgPicture.string(
                      _bild(roh),
                      fit: BoxFit.contain,
                      errorBuilder: (c, e, st) => const Center(child: Text('Das Schema kann nicht angezeigt werden.', style: TextStyle(color: Colors.white70))),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
}
