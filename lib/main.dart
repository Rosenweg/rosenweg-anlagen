// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'app.dart';
import 'attrappe.dart';
import 'seiten/haupt.dart';

/// rosenwegStarten (rosenweg_basis): Logdatei, Fehlerfang, Anmeldung
/// (Anmeldeschirm mit Karte, QR, Konto; Desktop mit Weiterleitung zu
/// Authentik und still per Kerberos; auf geteilten Telefonen ueber Rosenweg
/// Geraet) und der Updater (aus auf Rosenweg-Stationen, Android, iOS).
///
/// Die Solaranlage ist ohne Anmeldung sichtbar: die App startet auch ohne
/// Anmeldung ([Haupt] mit `angemeldet: false`); „Anmelden“ schaltet Heizung,
/// Enthaertung und die Werte je Wohnung frei (die API entscheidet).
///
/// push: Grundlage fuer Meldungen ueber FCM, sonst eigene Verbindung
/// (rosenweg_basis docs/push.md; Entscheid Stefan 22.12.2026: nur vorbereiten).
/// Die App meldet ihr Geraet an; der Server schickt fuer die Anlagen noch
/// nichts, und es gibt noch keine Abfrage im Hintergrund – Stoermeldungen
/// (Heizung, Solar, Enthaertung) folgen. In der Attrappe nie.
void main() {
  final a = attrappe ? Attrappe() : null;
  rosenwegStarten(
    appAngaben,
    (sitzung) => Haupt(sitzung: sitzung, quelle: a, geraete: a?.geraete),
    ohneAnmeldung: (sitzung) => Haupt(sitzung: sitzung, angemeldet: false, quelle: a?.offen()),
    sitzung: a != null ? RosenwegSitzung(appAngaben, transport: a.transport) : null,
    push: a != null ? null : RosenwegPush(),
  );
}
