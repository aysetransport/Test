# Mac-App

`mac/` ist eine eigene, native Mac-App in SwiftUI (ab macOS 14, Apple Silicon und Intel) – ohne die Web-Oberfläche.
Sie gleicht über dasselbe Cloud-Skript ab wie alle anderen Apps und arbeitet auch ohne Netz.

| Bereich | Inhalt |
|---|---|
| Alltag | Übersicht, Kalender, Aufgaben (mit Schnelleingabe und Wiederholung), Postfach (IMAP/SMTP; Mails kommen automatisch an Fall oder Firma) |
| Touren | Tagesplan mit Hinweisen (Fahrzeug, Team, Führerschein), Stopps, Rollkarten-PDF einlesen, Nachricht ans Team mit Bestätigungslink, Abliefern mit Unterschrift und Fotos, Ablieferungsnachweis, Begleitschein, Tag übernehmen, zurücknehmen (⌥⌘Z) |
| Schäden | Fälle mit Wiedervorlage, Verlauf, Anlagen, Schreiben, Excel-Tracker |
| Firmen | Ansprechpartner, Adressen, Preise, Historie, Kontoauszug, Auftraggeberbericht |
| Personal, Zeiten | Akte, Abwesenheiten, Urlaub, Arbeitszeit mit Prüfung nach ArbZG, Stundenzettel, Excel, Export fürs Lohnbüro; Fahrerkarten (.ddd) mit Prüfung der Lenk- und Ruhezeiten, Unterweisungen und Führerscheinkontrolle per Fahrer-App, Wochenplan, Personal-Datei (Lohnabrechnungen) einlesen, Doppelte zusammenführen |
| Fuhrpark, Lager | Fahrzeugakte, Fristen, Verbrauch, Antwort auf Bußgeld-Anhörungen; Ein- und Auslagern, Lagergeld, Lagerplan, Etiketten mit QR-Code, Inventurliste |
| Finanzen | Angebote, Rechnungen, Gutschriften, Zahlungen, Korrekturrechnung, Storno, Mahnung, PDF, XRechnung, ZUGFeRD; Eingangsrechnungen (liest E-Rechnungen), externe Rechnungen, Rechnung aus Touren, Monatsabrechnung, Buchhaltungs-CSV, Tankbelege mit Texterkennung |
| Statistik | Ergebnis je Monat, Vergleiche, Bestenlisten, Baukasten |
| Einstellungen | Firmendaten, Rechnungen, Betrieb, Benutzer und Logins (nur Admins) |

Nicht übernommen: Fahrerkarten automatisch aus einem Ordner einlesen (macht die Desktop-App) und die Ansicht „Meine Touren“ der Fahrer.

## Aufbau

| Pfad | Inhalt |
|---|---|
| `Sources/AyseKern/Datensatz.swift` | Datensatz mit ungetypten Feldern: unbekannte Felder bleiben beim Abgleich erhalten |
| `Sources/AyseKern/Stand.swift` | Alle Tabellen, Speichern auf dem Mac, Abgleich (gleiche Regeln wie `abgleich()` in `web/index.html`) |
| `Sources/AyseKern/Belege.swift` | Rechnungslogik (wie `BelegAktionen` und Umgebung in `web/index.html`) |
| `Sources/AyseKern/BelegDokument.swift`, `ERechnung.swift` | Druckfassung, XRechnung, ZUGFeRD schreiben und lesen |
| `Sources/AyseKern/Felder.swift` | Eingabefelder der Bereiche |
| `Sources/AyseKern/Touren.swift`, `Zeiten.swift`, `Faelle.swift` … | Regeln je Bereich, `Auswertung.swift` für die Statistik |
| `Sources/AyseKern/Rollkarte.swift`, `Fahrerkarte.swift`, `Excel.swift`, `Baukasten.swift` | PDF-Rollkarte und Tacho-Dateien lesen, Excel schreiben, Statistik-Baukasten |
| `Sources/AyseKern/Nachweis.swift`, `Personalabgleich.swift`, `Benutzer.swift` | Bestätigung, Ablieferung, Bußgeld, Lagerdruck; Zusammenführen und Einlesen; Logins |
| `Sources/AyseKern/Postfach.swift`, `Mailserver.swift`, `Mime.swift` | Postfach, IMAP/SMTP, Mailformat |
| `Sources/AyseCRM/` | Oberfläche |
| `bauen.sh`, `VERSION` | Baut `dist/Ayse-CRM-<Version>.dmg` (braucht einen Mac mit Xcode; sonst Workflow *Mac-App*) |

**Zwei Fassungen der Rechnungslogik:** Wer sie in `web/index.html` ändert (Beträge, Status, Druckvorlage, E-Rechnung),
ändert sie auch hier. `node mac/Tests/paritaet.js` schreibt die Ergebnisse der Web-App neu nach
`mac/Tests/AyseTests/paritaet.json` und `betrieb.json` (Touren, Personal, Zeiten, Statistik); `swift test` meldet dann jede
Abweichung. Bilder aller Bereiche: `BILDER=<Ordner> swift test --filter AnsichtTests`.

Bewusst anders als in der Web-App: Versendete Belege sind gesperrt (Änderung nur über „Korrigieren“); Notiz und
Leistungszeitraum bleiben änderbar.

## Speicherorte

| Was | Wo |
|---|---|
| Daten, eigene Firmendaten, Einstellungen | `~/Library/Application Support/AyseCRM/stand.json` (nur für den Benutzer lesbar; beim Abmelden geleert, Firmendaten bleiben) |
| Anmeldung (Sitzungs-Token), Mail-Passwörter | Schlüsselbund, Einträge `de.aysetransport.crm.mac` |
| Mails der letzten 90 Tage | `~/Library/Application Support/AyseCRM/Postfach/` (nur auf diesem Mac) |

Eigene Firmendaten liegen wie in den anderen Apps nur auf dem Gerät und müssen auf dem Mac einmal eingetragen werden
(⌘, → Firmendaten).

## Installieren

DMG öffnen, „Ayse CRM“ auf „Programme“ ziehen. Die App ist nicht über ein Apple-Entwicklerkonto beglaubigt, deshalb
blockiert macOS den ersten Start: **Systemeinstellungen → Datenschutz & Sicherheit → „Dennoch öffnen“**. Nach einem
Update fragt macOS einmal nach dem Zugriff auf den Schlüsselbund („Immer erlauben“).
