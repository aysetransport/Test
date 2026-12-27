# Mac-App

`mac/` ist eine eigene, native Mac-App in SwiftUI (ab macOS 14, Apple Silicon und Intel) – ohne die Web-Oberfläche.
Sie gleicht über dasselbe Cloud-Skript ab wie alle anderen Apps und arbeitet auch ohne Netz.

| Bereich | Inhalt |
|---|---|
| Heute | Übersicht (Karten wählbar, Vorschläge, Monatsziel, Tagesbriefing, Datenqualität, Notfall), Suche und Befehle (⌘K, `>` Befehle, `=` Rechner, Favoriten), Kalender (Monat/Woche, Ebenen, Export, Druck), Termine, Aufgaben (Schnelleingabe, Wiederholung, Mehrfachauswahl) |
| Postfach | IMAP/SMTP, Unterhaltungen, Relevant/Sonstige, formatierter Text, mehrere Signaturen, Mails kommen automatisch an Fall oder Firma; Ordner, Regeln, QuickSteps, Kategorien, Vorlagen, Abwesenheitsantwort, später senden und zurückholen, Entwürfe, Zurückstellen, Einladungen, Lesebestätigung, Aufräumen, Suche auf dem Server |
| Meine Touren | Arbeitstag einer Person: Stempeluhr, eigene Touren, Abfahrtskontrolle, Losfahren, Abliefern, Nachnahme, Problem, Belege, Urlaub, Krankmeldung, Nachweise |
| Touren | Tagesplan mit Hinweisen (Fahrzeug, Team, Führerschein), Stopps, Rollkarten-PDF einlesen, Nachricht ans Team mit Bestätigungslink, Abliefern mit Unterschrift und Fotos, Ablieferungsnachweis, Begleitschein, Tour-Nr. ändern, kopieren, Tag übernehmen, zurücknehmen (⌥⌘Z) |
| Schäden | Fälle mit Wiedervorlage, Verlauf, Anlagen, Schreiben, Haftung und Fristen, Beweis- und Vergleichspaket, Excel-Tracker |
| Firmen | Ansprechpartner, Adressen, Preise, Historie, Anrufliste, Serienmail, Preise anpassen, Kontoauszug, Auftraggeberbericht |
| Personal, Zeiten | Akte, Vorschüsse mit Quittung (nur Hauptadmin, Menü im Bereich Personal; liegt nur in der Cloud), Abwesenheiten, Urlaub, Arbeitszeit mit Prüfung nach ArbZG, Stundenzettel, Excel, Export fürs Lohnbüro; Fahrerkarten (.ddd) mit Prüfung der Lenk- und Ruhezeiten, Unterweisungen und Führerscheinkontrolle per Fahrer-App, Wochenplan, Personal-Datei (Lohnabrechnungen) einlesen, Aushilfen, Anwesenheitsliste, Fristenmatrix, Ausrüstung, Fahrerkarten-Ordner, Doppelte zusammenführen |
| Fuhrpark, Lager | Fahrzeugakte, Fristen, Verbrauch, QR-Aufkleber, Abfahrtskontrolle, Fuhrpark-Datei einlesen, Antwort auf Bußgeld-Anhörungen; Ein- und Auslagern, Lagergeld, Lagerplan, Etiketten mit QR-Code, Inventurliste |
| Finanzen | Angebote, Rechnungen, Gutschriften, Zahlungen, Korrekturrechnung, Storno, Mahnung, PDF, XRechnung, ZUGFeRD; Eingangsrechnungen (liest E-Rechnungen), externe Rechnungen, Rechnung aus Touren, Monatsabrechnung, Buchhaltungs-CSV, Tankbelege mit Texterkennung |
| Statistik | Ergebnis je Monat, Vergleiche, Bestenlisten, Baukasten |
| Einstellungen | Firmendaten, Rechnungen, Betrieb, Sicherung (täglich automatisch, drei Stände), Änderungsprotokoll, Mitteilungen, Cloud-Skript aktualisieren, Bereiche ausblenden, Sprache (13), Update-Hinweis, Benutzer und Logins (nur Admins) |

Bedienung wie in der Windows-App: gleiche Gruppen und Reihenfolge in der Seitenleiste, „Finanzen“ als ein Bereich mit
Filterknöpfen, Titel und beschriftete Knöpfe über dem Inhalt, „Neu“-Menü und Rechtsklick-Menüs (Firma, Fall, Beleg, Mail,
Mail-Ordner) in derselben Folge, Zurück/Vor, zuletzt geöffneter Bereich beim Start, Zahl ungelesener Mails am Dock-Symbol.
Tasten: F5, Alt+Pfeil, Alt+1 … 9, N, T, K, G, im Postfach R, V, E, Entf …; statt ⌘ geht bei den üblichen Kürzeln auch
Strg. Alle stehen in der App unter „Tastenkürzel“ (`?`). Nicht dabei: mehrere Fenster und Zoom mit Strg +/−.

Sprachen: Übersetzt sind Seitenleiste, „Meine Touren“ und die Texte, die auch in `web/sprachen.json` stehen; der Rest erscheint
deutsch. Was nach außen geht (Mails, Belege, Briefe), bleibt immer deutsch. Die Menüleiste wechselt beim nächsten Start.

Scannen: eigene Scanner und Netzwerkscanner über das Bedienfeld von macOS (Eingangsrechnungen, Tankbelege, Anlagen).
Nachricht ans ganze Team: über die App „Nachrichten“; SMS gehen nur, wenn dort die SMS-Weiterleitung vom iPhone an ist.

Update: Die App sieht einmal am Tag nach und zeigt „Update … laden“. Das DMG öffnet sich im Browser, danach von Hand nach
„Programme“ ziehen. Der Workflow *Mac-App* veröffentlicht es auf dem Standard-Branch als Release `mac-app` in
`aysetransport/schaden` und braucht dafür das Secret `SCHADEN_TOKEN` (wie Windows). Bis dahin meldet die App kein Update.

Nicht übernommen: Bilder im Mailtext und in Signaturen, automatischer Austausch der App. Regeln, Abwesenheitsantwort,
geplante Mails und der Fahrerkarten-Ordner arbeiten nur, solange die App läuft.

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
| `Sources/AyseKern/Postfachwerkzeug.swift` | Regeln, QuickSteps, Ordner, geplante Mails, Einladungen |
| `Sources/AyseKern/Betriebswerkzeug.swift`, `Geraet.swift` | Werkzeuge der Bereiche; Sicherung, Protokoll, Stempeluhr, Fahrerkarten-Ordner |
| `Sources/AyseKern/Aktualisierung.swift` | Update-Hinweis |
| `Sources/AyseCRM/` | Oberfläche; `Kopfleiste.swift` (Gruppen, Seitenkopf, Finanzen), `Tasten.swift`, `Kontextmenues.swift` folgen `web/index.html` |
| `sprachen/` | `erzeuge.py` baut die Sprachdateien aus `web/sprachen.json` und `fahrer.json` (Ergänzungen für den Mac); `--fehlt <Datei>` zeigt Lücken |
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
| Tägliche Sicherungen (letzte drei) | `~/Library/Application Support/AyseCRM/Sicherungen/` (nur auf diesem Mac, beim Abmelden gelöscht) |
| Mails der letzten 90 Tage | `~/Library/Application Support/AyseCRM/Postfach/` (nur auf diesem Mac) |

Eigene Firmendaten liegen wie in den anderen Apps nur auf dem Gerät und müssen auf dem Mac einmal eingetragen werden
(⌘, → Firmendaten).

## Installieren

DMG öffnen, „Ayse CRM“ auf „Programme“ ziehen. Die App ist nicht über ein Apple-Entwicklerkonto beglaubigt, deshalb
blockiert macOS den ersten Start: **Systemeinstellungen → Datenschutz & Sicherheit → „Dennoch öffnen“**. Nach einem
Update fragt macOS einmal nach dem Zugriff auf den Schlüsselbund („Immer erlauben“).
