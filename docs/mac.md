# Mac-App

`mac/` ist eine eigene, native Mac-App in SwiftUI (ab macOS 14, Apple Silicon und Intel) – ohne die Web-Oberfläche.
Sie entsteht in Etappen und gleicht über dasselbe Cloud-Skript ab wie alle anderen Apps.

| Etappe | Stand |
|---|---|
| 1. Finanzen | Angebote, Rechnungen, Gutschriften, Zahlungen, Korrekturrechnung, Berichtigen, Storno, PDF, Drucken, XRechnung, Mahnung und Versand über das Mailprogramm |
| offen in Finanzen | Eingangsrechnungen, externe Rechnungen erfassen, Rechnung aus Touren, Monatsabrechnung, Buchhaltungs-CSV, ZUGFeRD-PDF, Tankbelege |
| offen | Firmen, Postfach, Touren, Personal, Zeiten, Fuhrpark, Schäden, Statistik |

## Aufbau

| Pfad | Inhalt |
|---|---|
| `Sources/AyseKern/Datensatz.swift` | Datensatz mit ungetypten Feldern: unbekannte Felder bleiben beim Abgleich erhalten |
| `Sources/AyseKern/Stand.swift` | Alle Tabellen, Speichern auf dem Mac, Abgleich (gleiche Regeln wie `abgleich()` in `web/index.html`) |
| `Sources/AyseKern/Belege.swift` | Rechnungslogik (wie `BelegAktionen` und Umgebung in `web/index.html`) |
| `Sources/AyseKern/BelegDokument.swift` | Druckfassung und XRechnung |
| `Sources/AyseCRM/` | Oberfläche |
| `bauen.sh`, `VERSION` | Baut `dist/Ayse-CRM-<Version>.dmg` (braucht einen Mac mit Xcode; sonst Workflow *Mac-App*) |

**Zwei Fassungen der Rechnungslogik:** Wer sie in `web/index.html` ändert (Beträge, Status, Druckvorlage, E-Rechnung),
ändert sie auch hier. `node mac/Tests/paritaet.js` schreibt die Ergebnisse der Web-App neu nach
`mac/Tests/AyseTests/paritaet.json`; `swift test` meldet dann jede Abweichung.

Bewusst anders als in der Web-App: Versendete Belege sind gesperrt (Änderung nur über „Korrigieren“); Notiz und
Leistungszeitraum bleiben änderbar.

## Speicherorte

| Was | Wo |
|---|---|
| Daten, eigene Firmendaten, Einstellungen | `~/Library/Application Support/AyseCRM/stand.json` (nur für den Benutzer lesbar; beim Abmelden geleert, Firmendaten bleiben) |
| Anmeldung (Sitzungs-Token) | Schlüsselbund, Eintrag `de.aysetransport.crm.mac` |

Eigene Firmendaten liegen wie in den anderen Apps nur auf dem Gerät und müssen auf dem Mac einmal eingetragen werden
(⌘, → Firmendaten).

## Installieren

DMG öffnen, „Ayse CRM“ auf „Programme“ ziehen. Die App ist nicht über ein Apple-Entwicklerkonto beglaubigt, deshalb
blockiert macOS den ersten Start: **Systemeinstellungen → Datenschutz & Sicherheit → „Dennoch öffnen“**. Nach einem
Update fragt macOS einmal nach dem Zugriff auf den Schlüsselbund („Immer erlauben“).
