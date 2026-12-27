import Foundation

// Werkzeuge rund um Personal, Firmen, Schadensfälle, Übersicht und Suche – Regeln wie in web/index.html.

/// Ein Vorschlag aus vorhandenen Daten; es wird nichts gespeichert.
public struct Vorschlag: Identifiable, Sendable { public let id = UUID(); public let art: String, bezug: String, titel: String, datum: String, text: String }
public struct Treffer: Identifiable, Sendable {
  public enum Ziel: Sendable { case firma(String), fall(String), person(String), fahrzeug(String), tour(String), aufgabe(String), beleg(String), eingang(String), lager(String) }
  public let id = UUID(); public let gruppe: String, text: String, unten: String, ziel: Ziel
  public init(gruppe: String, text: String, unten: String, ziel: Ziel) { self.gruppe = gruppe; self.text = text; self.unten = unten; self.ziel = ziel }
}
public struct Aushilfe: Identifiable, Sendable { public let m: Datensatz, tage: [String], summe: Int; public var id: String { m.id } }
public struct Anrufergebnis: Sendable { public let k: String, titel: String, aufgabe: String, tage: Int?, mitTermin: Bool }
public let anrufErgebnisse = [
  Anrufergebnis(k: "NICHT_ERREICHT", titel: "Nicht erreicht", aufgabe: "Morgen erneut anrufen", tage: 1, mitTermin: false), Anrufergebnis(k: "RUECKRUF", titel: "Rückruf vereinbart", aufgabe: "Zurückrufen", tage: nil, mitTermin: true),
  Anrufergebnis(k: "INFO", titel: "Infos per Mail gewünscht", aufgabe: "Nachfassen nach Info-Mail", tage: 7, mitTermin: false), Anrufergebnis(k: "TERMIN", titel: "Termin vereinbart", aufgabe: "Termin", tage: nil, mitTermin: true),
  Anrufergebnis(k: "ANGEBOT", titel: "Angebot gewünscht", aufgabe: "Angebot nachfassen", tage: 7, mitTermin: false), Anrufergebnis(k: "AUFTRAG", titel: "Auftrag / Zusage", aufgabe: "", tage: nil, mitTermin: false),
  Anrufergebnis(k: "KEIN_BEDARF", titel: "Derzeit kein Bedarf", aufgabe: "Erneut nachfragen", tage: 120, mitTermin: false), Anrufergebnis(k: "KEIN_INTERESSE", titel: "Kein Interesse", aufgabe: "", tage: nil, mitTermin: false)]
public let gespraechsleitfaden = """
1. Begrüßung: „Guten Tag, hier ist [Name] von {FIRMA}. Spreche ich mit der Person, die für Auslieferung und Logistik zuständig ist?“
2. Grund: „Wir übernehmen Auslieferung, Montage und Stückgut-Touren mit eigenem Fuhrpark – und haben gerade freie Kapazitäten.“
3. Frage: „Wie lösen Sie das heute? Gibt es Spitzen oder Touren, bei denen Sie Unterstützung brauchen?“
4. Nutzen: zuverlässige Teams, kurzfristig verfügbar, ein fester Ansprechpartner, saubere Abrechnung.
5. Nächster Schritt: Termin, Infos per Mail oder Testtour vereinbaren – Ansprechpartner, Telefon und E-Mail notieren.
"""
public struct Firmenvorlage: Identifiable, Sendable { public let id: String, titel: String, betreff: String, text: String }
public let firmenvorlagen: [Firmenvorlage] = [
  .init(id: "ERSTKONTAKT", titel: "Erstkontakt (Akquise)", betreff: "Zuverlässige Auslieferung und Montage für {KUNDE}", text: "wir sind {FIRMA} – ein Transportunternehmen mit eigenem Fuhrpark und geschultem Personal für Auslieferung, Montage und Stückgut.\n\n{LEISTUNGEN}\n\nGern würden wir Sie kennenlernen und zeigen, wie wir Ihre Touren zuverlässig übernehmen können. Wann passt Ihnen ein kurzes Telefonat?"),
  .init(id: "NACH_TELEFONAT", titel: "Nach dem Telefonat", betreff: "Unser Telefonat – Informationen zu {FIRMA}", text: "vielen Dank für das freundliche Telefonat. Wie besprochen sende ich Ihnen gern einige Informationen zu uns:\n\n{LEISTUNGEN}\n\nIch melde mich in den nächsten Tagen noch einmal bei Ihnen. Bei Fragen erreichen Sie mich jederzeit."),
  .init(id: "KAPAZITAET", titel: "Freie Kapazitäten", betreff: "Freie Kapazitäten für Ihre Touren", text: "wir haben ab sofort freie Kapazitäten und können kurzfristig zusätzliche Touren übernehmen – auch einzelne Tage oder Spitzen.\n\n{LEISTUNGEN}\n\nRufen Sie mich gern an, wenn Sie Bedarf haben."),
  .init(id: "ANGEBOT", titel: "Angebot", betreff: "Angebot Auslieferung und Montage", text: "vielen Dank für Ihre Anfrage. Gern bieten wir Ihnen Auslieferung und Montage zu folgenden Konditionen an:\n\n{PREISE}\n\nAlle Preise zzgl. MwSt. Das Angebot gilt 30 Tage. Für Rückfragen stehen wir Ihnen gern zur Verfügung."),
  .init(id: "NACHFASSEN", titel: "Nachfassen", betreff: "Nachfrage zu unserem Angebot", text: "vor einiger Zeit haben wir Ihnen ein Angebot geschickt. Konnten Sie es schon prüfen?\n\nGern besprechen wir offene Punkte auch telefonisch."),
  .init(id: "TERMIN", titel: "Terminbestätigung", betreff: "Terminbestätigung", text: "hiermit bestätigen wir den Termin am [Datum] um [Uhrzeit] Uhr.\n\nBitte geben Sie uns kurz Bescheid, falls sich etwas ändert."),
  .init(id: "DANKE", titel: "Danke für den Auftrag", betreff: "Vielen Dank für Ihren Auftrag", text: "vielen Dank für Ihr Vertrauen und den Auftrag. Wir freuen uns auf die Zusammenarbeit.\n\nIhr fester Ansprechpartner bin ich – bei Fragen zu Touren, Terminen oder Abrechnung erreichen Sie mich jederzeit."),
  .init(id: "REAKTIVIERUNG", titel: "Wieder in Kontakt", betreff: "Lange nichts voneinander gehört", text: "wir haben schon länger nicht mehr zusammengearbeitet – das möchten wir gern ändern.\n\nHat sich bei Ihnen etwas verändert? Wir haben aktuell freie Kapazitäten und würden uns freuen, wieder für Sie zu fahren."),
  .init(id: "PREISANPASSUNG", titel: "Preisanpassung", betreff: "Anpassung unserer Preise zum [Datum]", text: "aufgrund gestiegener Kosten für Kraftstoff, Maut und Personal passen wir unsere Preise zum [Datum] an:\n\n{PREISE}\n\nWir danken für Ihr Verständnis und freuen uns auf die weitere Zusammenarbeit."),
  .init(id: "EMPFEHLUNG", titel: "Bitte um Empfehlung", betreff: "Eine kleine Bitte", text: "wir freuen uns sehr über die gute Zusammenarbeit. Wenn Sie zufrieden sind: Kennen Sie Unternehmen, für die unser Angebot ebenfalls interessant sein könnte? Über eine Empfehlung würden wir uns sehr freuen."),
  .init(id: "GRUESSE", titel: "Grüße zu den Feiertagen", betreff: "Frohe Feiertage", text: "zum Jahresende bedanken wir uns herzlich für die gute Zusammenarbeit und das entgegengebrachte Vertrauen.\n\nWir wünschen Ihnen und Ihrem Team erholsame Feiertage und einen guten Start ins neue Jahr."),
  .init(id: "ABRECHNUNG", titel: "Rückfrage Abrechnung", betreff: "Rückfrage zur Abrechnung", text: "zu unserer Abrechnung [Rechnungsnummer / Zeitraum] haben wir eine Rückfrage:\n\n[Rückfrage]\n\nVielen Dank für eine kurze Rückmeldung."),
]
private let einarbeitung = [("Arbeitsvertrag unterschreiben lassen", 0), ("Führerschein, Fahrerkarte und Ausweis kopieren (Personalakte)", 0), ("Anmeldung beim Lohnbüro / Sozialversicherung", 0), ("Arbeitskleidung, Schlüssel und Tankkarte ausgeben", 0), ("App-Zugang einrichten und Fahrer-Modus zeigen", 1),
  ("Unterweisung: Arbeitsschutz, Ladungssicherung, Abfahrtskontrolle", 2), ("Erste Touren mit erfahrenem Kollegen einplanen", 3), ("Feedbackgespräch nach 4 Wochen", 28), ("Ende der Probezeit prüfen", 170)]
public let kontrollpunkte = ["Reifen und Luftdruck", "Licht und Blinker", "Bremsen", "Öl, Kühlwasser, Scheibenwasser", "Spiegel und Scheiben", "Ladung gesichert (Gurte, Netze)", "Papiere, Fahrerkarte, Warnweste dabei"]
public let unfallSchritte = ["Warnblinker an, Warnweste anziehen, Unfallstelle mit Warndreieck sichern", "Verletzte? Sofort 112 – Erste Hilfe leisten", "Bei Verletzten, Streit oder Fahrerflucht Polizei rufen (110)", "Fotos: Übersicht, Schäden, Kennzeichen, Straße", "Daten des Unfallgegners aufnehmen", "Kein Schuldanerkenntnis unterschreiben", "Disposition informieren"]

/// Druckseite mit Tabelle: gemeinsamer Rahmen der einfachen Ausdrucke.
func druckseite(_ titel: String, quer: Bool = false, _ inhalt: String) -> String {
  "<!doctype html><html lang=\"de\"><head><meta charset=\"utf-8\"><title>\(esc(titel))</title><style>@page{size:A4\(quer ? " landscape" : "");margin:\(quer ? 8 : 16)mm}body{font:\(quer ? 8.5 : 10)pt Arial,sans-serif;color:#111}h1{font-size:14pt}h2{font-size:12pt;margin:6mm 0 2mm;border-bottom:1px solid #999}table{border-collapse:collapse;width:100%}th,td{border:1px solid #999;padding:3px 5px;text-align:left;vertical-align:top}.r{text-align:right}.m{text-align:center}.rot{background:#f6c6c6}.gelb{background:#fbe9a6}.we{background:#e6e6e6}.sig{display:flex;gap:20mm;margin-top:25mm}.sig div{flex:1;border-top:1px solid #000;font-size:9pt}figure{break-inside:avoid;margin:0 0 5mm}img{max-width:100%;max-height:115mm}figcaption{font-size:8.5pt;color:#444}</style></head><body><h1>\(esc(titel))</h1>\(inhalt)</body></html>"
}
func htmlTabelle(_ kopf: [String], _ zeilen: [[String]]) -> String { "<table><tr>\(kopf.map { "<th>\(esc($0))</th>" }.joined())</tr>\(zeilen.map { "<tr>\($0.map { "<td>\(esc($0))</td>" }.joined())</tr>" }.joined())</table>" }
/// Rechnen in der Suche: „=12*3,5+19%“; nil bei ungültiger Eingabe.
public func rechne(_ q: String) -> Double? {
  var z = Array(q.filter { !$0.isWhitespace }.replacingOccurrences(of: "(\\d)\\.(?=\\d{3}(?!\\d))", with: "$1", options: .regularExpression).replacingOccurrences(of: ",", with: ".")); guard !z.isEmpty else { return nil }
  z.append("\n"); var i = 0
  func faktor() -> Double? {
    var w: Double
    if z[i] == "-" { i += 1; return faktor().map { -$0 } }
    if z[i] == "+" { i += 1; return faktor() }
    if z[i] == "(" { i += 1; guard let x = summe(), z[i] == ")" else { return nil }; i += 1; w = x }
    else { let a = i; while z[i].isASCII && z[i].isNumber || z[i] == "." { i += 1 }; guard let x = Double(String(z[a..<i])) else { return nil }; w = x }
    while z[i] == "%" { i += 1; w /= 100 }
    return w
  }
  func produkt() -> Double? { guard var w = faktor() else { return nil }; while z[i] == "*" || z[i] == "/" { let mal = z[i] == "*"; i += 1; guard let x = faktor() else { return nil }; w = mal ? w * x : w / x }; return w }
  func summe() -> Double? { guard var w = produkt() else { return nil }; while z[i] == "+" || z[i] == "-" { let plus = z[i] == "+"; i += 1; guard let x = produkt() else { return nil }; w += plus ? x : -x }; return w }
  guard let w = summe(), i == z.count - 1, w.isFinite else { return nil }; return w
}

@MainActor public extension Stand {
  // MARK: Personal

  /// Aushilfen mit Tagessatz: je Einsatztag (Tour oder erfasste Arbeitszeit) einmal.
  func aushilfen(_ monat: String) -> [Aushilfe] {
    let von = monat + "-01", bis = monatsEnde(monat)
    return alle("mitarbeiter").filter { $0.cent("tagessatzCent") > 0 }.compactMap { m in
      let t = Set(einsaetze(m.id, von, bis).filter { $0.status != "STORNIERT" }.map { $0.text("datum") } + mitFeld("zeiten", "mitarbeiterId", m.id).filter { $0.text("datum") >= von && $0.text("datum") <= bis && zeitZaehlt($0) && ["", "ARBEIT"].contains($0.art) }.map { $0.text("datum") }).sorted()
      return t.isEmpty ? nil : Aushilfe(m: m, tage: t, summe: t.count * m.cent("tagessatzCent"))
    }.sorted { deutsch($0.m.text("name"), $1.m.text("name")) }
  }
  func aushilfenCsv(_ monat: String) -> String { csv([["Name", "Personalnummer", "Einsatztage", "Tagessatz", "Betrag", "Tage"]] + aushilfen(monat).map { [$0.m.text("name"), $0.m.text("personalnummer"), "\($0.tage.count)", geldOhneSymbol($0.m.cent("tagessatzCent")), geldOhneSymbol($0.summe), $0.tage.map(datumText).joined(separator: ", ")] }) }
  func aushilfenHtml(_ monat: String) -> String {
    let l = aushilfen(monat); return druckseite("Aushilfen " + monatText(monat + "-01"), "<p>\(esc(einstellung("name")))</p>" + htmlTabelle(["Name", "Tage", "Tagessatz", "Betrag", "Einsatztage"], l.map { [$0.m.text("name"), "\($0.tage.count)", geld($0.m.cent("tagessatzCent")), geld($0.summe), $0.tage.map { $0.suffix(2) + "." }.joined(separator: " ")] } + [["Summe", "\(l.reduce(0) { $0 + $1.tage.count })", "", geld(l.reduce(0) { $0 + $1.summe }), ""]]))
  }
  /// Aufgabenliste für neue Leute. @return Anzahl, 0 = gibt es schon
  func legeEinarbeitungAn(_ m: Datensatz) -> Int {
    guard !alle("aufgabenIntern").contains(where: { $0.text("bezugId") == m.id && $0.text("titel").hasPrefix("Einarbeitung:") }) else { return 0 }
    for (t, tage) in einarbeitung { var a = neueAufgabe("Einarbeitung: \(t) (\(m.text("name")))", bezug: ("mitarbeiter", m.id)); a.setze("faelligAm", plusTage(max(m.text("eintritt"), heute()), tage)); a.setze("prioritaet", tage == 0 ? "HOCH" : "NORMAL"); merke("aufgabenIntern", a) }
    return einarbeitung.count
  }
  /// Alle Fristen aller Aktiven: Spalten je Frist, Zeilen nach Dringlichkeit.
  func fristenmatrix(nurFaellig: Bool) -> (kopf: [(k: String, titel: String)], zeilen: [(m: Datensatz, f: [String: Frist])]) {
    let l = aktivesPersonal.map { m in (m: m, f: Dictionary(fristen(mitarbeiter: m).map { ($0.feld, $0) }) { a, _ in a }) }, dring = { (f: [String: Frist]) in f.values.map(\.tage).min() ?? 99999 }
    let feste = personalFristen.map { (k: $0.0, titel: $0.1) }, extra = Dictionary(l.flatMap { $0.f.values }.filter { f in !feste.contains { $0.k == f.feld } }.map { ($0.feld, $0.titel) }) { a, _ in a }.sorted { $0.key < $1.key }.map { (k: $0.key, titel: $0.value) }
    return (feste + extra, l.filter { !nurFaellig || dring($0.f) <= fristVorlauf }.sorted { (dring($0.f), $0.m.text("name")) < (dring($1.f), $1.m.text("name")) })
  }
  func fristenmatrixHtml(nurFaellig: Bool) -> String {
    let x = fristenmatrix(nurFaellig: nurFaellig)
    return druckseite("Fristen- und Schulungsmatrix – \(einstellung("name")) – Stand \(datumText(heute()))", quer: true, "<table><tr><th>Mitarbeiter</th>\(x.kopf.map { "<th>\(esc($0.titel))</th>" }.joined())</tr>\(x.zeilen.map { z in "<tr><th>\(esc(z.m.text("name")))</th>\(x.kopf.map { k in z.f[k.k].map { "<td class=\"m \($0.farbe == .rot ? "rot" : $0.farbe == .gelb ? "gelb" : "")\">\(datumText($0.datum))</td>" } ?? "<td class=\"m\">–</td>" }.joined())</tr>" }.joined())</table><p>rot = überfällig · gelb = in den nächsten \(fristVorlauf) Tagen fällig · – = nicht eingetragen</p>")
  }
  /// Ausgegebene Ausrüstung ohne Rückgabedatum; Ausgeschiedene zuerst.
  func ausruestungOffen() -> [(m: Datensatz, teile: [Datensatz])] {
    Dictionary(grouping: alle("personaleintraege").filter { $0.art == "AUSRUESTUNG" && $0.text("bis").isEmpty }) { $0.text("mitarbeiterId") }.compactMap { id, l in mitarbeiter(id).map { (m: $0, teile: l.sorted { $0.text("datum") < $1.text("datum") }) } }
      .sorted { aktiv($0.m) == aktiv($1.m) ? deutsch($0.m.text("name"), $1.m.text("name")) : !aktiv($0.m) }
  }
  func ausruestungZurueck(_ x: Datensatz) { var x = x; x.setze("bis", heute()); speicherePersonalEintrag(x) }
  func ausruestungHtml(_ m: Datensatz) -> String {
    let l = alle("personaleintraege").filter { $0.art == "AUSRUESTUNG" && $0.text("mitarbeiterId") == m.id }.sorted { $0.text("datum") < $1.text("datum") }
    return druckseite("Übergabe- und Rückgabeprotokoll Ausrüstung", "<p>\(esc(einstellung("name"))) · Mitarbeiter: <b>\(esc(m.text("name")))</b>\(m.text("personalnummer").isEmpty ? "" : " · Personal-Nr. " + esc(m.text("personalnummer"))) · Stand \(datumText(heute()))</p>" + htmlTabelle(["Gegenstand", "Ausgegeben am", "Zurück am", "Zustand / Bemerkung"], l.map { [$0.text("text"), datumText($0.text("datum")), datumText($0.text("bis")), ""] } + Array(repeating: ["\u{a0}", "", "", ""], count: 3))
      + "<p>Der Mitarbeiter bestätigt den Erhalt bzw. die Rückgabe der oben aufgeführten Gegenstände.</p><div class=\"sig\"><div>Ort, Datum, Unterschrift Mitarbeiter</div><div>Ort, Datum, Unterschrift Arbeitgeber</div></div>")
  }
  /// Anwesenheitsliste eines Monats: x = Einsatz, U = Urlaub, K = krank.
  func anwesenheitHtml(_ monat: String) -> String {
    let von = monat + "-01", bis = monatsEnde(monat), tage = (0...tageZwischen(von, bis)).map { plusTage(von, $0) }, we = { (t: String) in [0, 6].contains(wochentagNr(t)) ? " we" : "" }
    let zeilen = personal.filter { aktiv($0) || !einsaetze($0.id, von, bis).isEmpty }.map { m -> String in
      let a = auswertung(m, von, bis), l = einsaetze(m.id, von, bis), ein = Set(l.map { $0.text("datum") }), fahrt = Set(l.filter { $0.text("fahrerId") == m.id }.map { $0.text("datum") }).count, urlaub = abwesenheiten(m.id).filter { grundArt($0.text("grund")) == "Urlaub" }.reduce(0) { $0 + arbeitstage(max($1.text("von"), von), min($1.text("bis").isEmpty ? $1.text("von") : $1.text("bis"), bis)) }
      return "<tr><td>\(esc(m.text("name")))</td>" + tage.map { t in "<td class=\"m\(we(t))\">\(ein.contains(t) ? "x" : abwesend(m.id, t).map { esc(String(grundArt($0.text("grund")).prefix(1))) } ?? "")</td>" }.joined() + "<td class=\"m\">\(a.tage)</td><td class=\"m\">\(fahrt)</td><td class=\"m\">\(urlaub)</td><td class=\"m\">\(a.krank)</td></tr>"
    }.joined()
    return druckseite("Anwesenheit \(monatText(von)) – \(einstellung("name"))", quer: true, "<table><tr><th>Mitarbeiter</th>\(tage.map { "<th class=\"m\(we($0))\">\(Int($0.suffix(2)) ?? 0)<br>\(wochentag($0).prefix(2))</th>" }.joined())<th>Tage</th><th>Fahr.</th><th>U</th><th>K</th></tr>\(zeilen)</table><p>x = im Einsatz laut Tourenplanung · U = Urlaub · K = krank · andere Buchstaben = sonstige Abwesenheit · Fahr. = Tage als Fahrer</p>")
  }

  // MARK: Firmen

  func firmenMail(_ f: Datensatz) -> String { vonFirma("ansprechpartner", f.id).map { $0.text("email") }.first { !$0.isEmpty } ?? f.text("email") }
  func fuelle(_ t: String, _ f: Datensatz?) -> String {
    let preise = f.flatMap { vonFirma("preise", $0.id).isEmpty ? nil : preisliste($0).components(separatedBy: "\n").dropFirst().joined(separator: "\n") } ?? "[Leistungen und Preise]"
    return [("{FIRMA}", einstellung("name", "wir")), ("{KUNDE}", f?.text("name") ?? "Ihr Unternehmen"), ("{PREISE}", preise), ("{LEISTUNGEN}", einstellung("leistungen", "– Auslieferung und Montage mit 2-Mann-Teams\n– Stückgut- und Liefertouren mit 3,5-t-Fahrzeugen\n– kurzfristige Einsätze und feste Tourenpläne"))].reduce(t) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
  }
  func firmenbrief(_ v: Firmenvorlage, _ f: Datensatz) -> Schreiben { firmenbrief(betreff: v.betreff, text: v.text, f) }
  func firmenbrief(betreff: String, text: String, _ f: Datensatz) -> Schreiben {
    let an = firmenMail(f), n = vonFirma("ansprechpartner", f.id).first { !an.isEmpty && $0.text("email") == an }?.text("name") ?? ""
    return Schreiben(an: an, betreff: fuelle(betreff, f), text: "\(n.isEmpty ? "Sehr geehrte Damen und Herren," : "Guten Tag \(n),")\n\n\(fuelle(text, f))\n\nMit freundlichen Grüßen\n\n\(einstellung("signatur", unterschrift(chef: false)))")
  }
  /// Ergebnis eines Anrufs: Kontakt, Wiedervorlage, Verkaufschance und Status in einem Schritt.
  func halteAnrufFest(_ f: Datensatz, _ e: Anrufergebnis, mit: String, text: String, am: String, uhr: String) {
    let id = f.id
    merke("aktivitaeten", Datensatz(["id": .text(kennung()), "firmaId": .text(id), "datum": .text(heute()), "art": .text("ANRUF"), "kontakt": .text(mit), "text": .text(zeile([e.titel, text], "\n"))]))
    let wann = e.mitTermin ? am : e.tage.map { plusTage(heute(), $0) } ?? ""
    if !e.aufgabe.isEmpty, !wann.isEmpty { merke("aufgaben", Datensatz(["id": .text(kennung()), "firmaId": .text(id), "faelligAm": .text(wann), "text": .text(e.aufgabe + (e.mitTermin && !uhr.isEmpty ? " um \(uhr) Uhr" : "")), "kontakt": .text(mit), "erledigt": .bool(false)])) }
    let chancen = vonFirma("chancen", id)
    if e.k == "ANGEBOT", !chancen.contains(where: { $0.text("phase") == "ANGEBOT" }) { merke("chancen", Datensatz(["id": .text(kennung()), "firmaId": .text(id), "titel": .text("Angebot nach Telefonat"), "phase": .text("ANGEBOT"), "wertCent": .null, "erwartetAm": .text(plusTage(heute(), 14)), "notiz": .text(text)])) }
    if let s = ["AUFTRAG": "AKTIV", "KEIN_INTERESSE": "EHEMALIG"][e.k], var x = firma(id), x.status != s { x.setze("status", s); merke("auftraggeber", x) }
    if e.k == "AUFTRAG" { for var c in chancen where !["GEWONNEN", "VERLOREN"].contains(c.text("phase")) { c.setze("phase", "GEWONNEN"); merke("chancen", c) } }
  }
  /// Interessenten ohne Kontakt in den letzten 3 Tagen und ohne spätere Wiedervorlage.
  func anrufliste() -> [Datensatz] {
    firmen.filter { f in f.status == "INTERESSENT" && letzterKontakt(f) < plusTage(heute(), -3) && !vonFirma("aufgaben", f.id).contains { !$0.wahr("erledigt") && $0.text("faelligAm") > heute() } }
  }
  func starteAkquise(_ f: Datensatz) {
    for (t, was) in [(0, "Erstkontakt-Mail senden (Vorlage „Erstkontakt“)"), (3, "Anrufen: Mail angekommen? Bedarf klären"), (10, "Nachfassen: Infos oder Angebot schicken"), (30, "Erneut melden (Vorlage „Freie Kapazitäten“)")] { merke("aufgaben", Datensatz(["id": .text(kennung()), "firmaId": .text(f.id), "faelligAm": .text(plusTage(heute(), t)), "text": .text(was), "kontakt": .text(""), "erledigt": .bool(false)])) }
    if ["", "EHEMALIG"].contains(f.status), var x = firma(f.id) { x.setze("status", "INTERESSENT"); merke("auftraggeber", x) }
  }
  @discardableResult func neuerInteressent(_ d: Datensatz, akquise: Bool) -> String {
    let id = speichereFirma(Datensatz(["id": .text(kennung()), "name": .text(d.text("name")), "status": .text("INTERESSENT"), "telefon": .text(d.text("telefon")), "email": .text(d.text("email")), "notizen": .text(zeile([d.text("quelle").isEmpty ? "" : "Quelle: " + d.text("quelle"), d.text("notiz")], "\n"))]))
    haenge(an: id, kontakt: d.text("kontakt"), telefon: d.text("telefon"), email: d.text("email"), strasse: "", plz: "", ort: d.text("ort"))
    if akquise, let f = firma(id) { starteAkquise(f) }; return id
  }
  private func haenge(an id: String, kontakt: String, telefon: String, email: String, strasse: String, plz: String, ort: String) {
    if !kontakt.isEmpty { merke("ansprechpartner", Datensatz(["id": .text(kennung()), "firmaId": .text(id), "name": .text(kontakt), "thema": .text(""), "telefon": .text(telefon), "email": .text(email), "notiz": .text("")])) }
    if !ort.isEmpty || !strasse.isEmpty { merke("adressen", Datensatz(["id": .text(kennung()), "firmaId": .text(id), "art": .text("HAUPTSITZ"), "strasse": .text(strasse), "plz": .text(plz), "ort": .text(ort), "notiz": .text("")])) }
  }
  /// Je Bezeichnung der neueste Preis.
  func aktuellePreise(_ firmaId: String) -> [Datensatz] { Dictionary(grouping: vonFirma("preise", firmaId)) { $0.text("bezeichnung") }.values.compactMap { $0.max { $0.text("gueltigAb") < $1.text("gueltigAb") } }.filter { $0.zahl("betragCent") != nil } }
  /// Neue Preise mit „gültig ab“, die alten bleiben als Verlauf.
  @discardableResult func erhoehePreise(_ firmaId: String, prozent p: Double, ab: String, runden r: Int) -> Int {
    let l = aktuellePreise(firmaId)
    for var x in l { x.setze("id", kennung()); x.setze("betragCent", rundeCent(Double(x.cent("betragCent")) * (1 + p / 100) / Double(r)) * r); x.setze("gueltigAb", ab); x.setze("notiz", zeile([x.text("notiz"), "+\(zahlText(p).replacingOccurrences(of: ".", with: ",")) % ab \(datumText(ab))"])); merke("preise", x) }
    return l.count
  }
  /// Firmenliste aus CSV; Spalten werden am Namen erkannt, vorhandene Firmen bleiben unverändert.
  func importiereFirmen(_ text: String) throws -> (neu: Int, vorhanden: Int) {
    let z = csvLesen(text); guard z.count > 1 else { throw MailFehler("Die Datei enthält keine Zeilen.") }
    let kopf = z[0].map(normal), sp = { (n: [String]) in kopf.firstIndex { k in n.contains { k.contains(normal($0)) } } }
    guard let name = sp(["firma", "name", "unternehmen"]) else { throw MailFehler("Keine Spalte „Firma“ oder „Name“ gefunden.") }
    let tel = sp(["telefon", "tel"]), mail = sp(["mail"]), str = sp(["straße", "strasse", "adresse"]), plz = sp(["plz", "postleitzahl"]), ort = kopf.firstIndex { ["ort", "stadt", "wohnort"].contains($0) }, kon = sp(["ansprech", "kontakt"]), web = sp(["web", "internet", "homepage"]), notiz = sp(["notiz", "bemerkung", "info"]), st = sp(["status"]); var neu = 0, da = 0
    for r in z.dropFirst() {
      let g = { (i: Int?) in i.flatMap { r.indices.contains($0) ? r[$0].trimmingCharacters(in: .whitespaces) : nil } ?? "" }; guard !g(name).isEmpty else { continue }
      if firmaNamens(g(name)) != nil { da += 1; continue }
      let s = normal(g(st)), status = s.contains("ehemal") ? "EHEMALIG" : s.contains("paus") ? "PAUSIERT" : s.contains("aktiv") && !s.contains("inaktiv") || s.contains("kunde") ? "AKTIV" : "INTERESSENT"
      let id = speichereFirma(Datensatz(["id": .text(kennung()), "name": .text(g(name)), "status": .text(status), "telefon": .text(g(tel)), "email": .text(g(mail)), "website": .text(g(web)), "notizen": .text(zeile([g(notiz), "Aus Liste importiert"], "\n"))]))
      haenge(an: id, kontakt: g(kon), telefon: g(tel), email: g(mail), strasse: g(str), plz: g(plz), ort: g(ort)); neu += 1
    }
    return (neu, da)
  }
  /// Sechs CSV-Dateien mit allem zu den Firmen.
  func crmCsv() -> [(name: String, inhalt: String)] {
    let n = { (d: Datensatz) in self.firma(d.text("firmaId"))?.text("name") ?? "" }, l = { (t: String) in self.alle(t).sorted { deutsch(n($0), n($1)) } }, eur = { (d: Datensatz, k: String) in d.zahl(k) == nil ? "" : geldOhneSymbol(d.cent(k)) }
    return [
      ("Firmen", csv([["Firma", "Rechtsform", "Status", "Telefon", "E-Mail", "Website", "Hauptsitz", "Notizen", "Schlagworte"]] + firmen.map { f in let a = vonFirma("adressen", f.id), s = a.first { $0.art == "HAUPTSITZ" } ?? a.first; return [f.text("name"), f.text("rechtsform"), firmenStatus.wort(f.status).l, f.text("telefon"), f.text("email"), f.text("website"), s.map { zeile([$0.text("strasse"), zeile([$0.text("plz"), $0.text("ort")], " ")], ", ") } ?? "", f.text("notizen"), f.text("schlagworte")] })),
      ("Ansprechpartner", csv([["Firma", "Name", "Zuständigkeit", "Telefon", "E-Mail", "Notiz"]] + l("ansprechpartner").map { [n($0), $0.text("name"), $0.text("thema"), $0.text("telefon"), $0.text("email"), $0.text("notiz")] })),
      ("Preise", csv([["Firma", "Bezeichnung", "Betrag (EUR)", "Einheit", "Gültig ab", "Notiz"]] + l("preise").map { [n($0), $0.text("bezeichnung"), eur($0, "betragCent"), $0.text("einheit"), datumText($0.text("gueltigAb")), $0.text("notiz")] })),
      ("Aktivitaeten", csv([["Datum", "Firma", "Art", "Ansprechpartner", "Text"]] + alle("aktivitaeten").sorted { $0.text("datum") > $1.text("datum") }.map { [datumText($0.text("datum")), n($0), kontaktArten.text($0.art), $0.text("kontakt"), $0.text("text")] })),
      ("Verkaufschancen", csv([["Firma", "Verkaufschance", "Phase", "Wert (EUR)", "Entscheidung bis", "Notiz"]] + l("chancen").map { [n($0), $0.text("titel"), chancenPhasen.wort($0.text("phase")).l, eur($0, "wertCent"), datumText($0.text("erwartetAm")), $0.text("notiz")] })),
      ("Wiedervorlagen", csv([["Fällig am", "Firma", "Aufgabe", "Ansprechpartner", "Erledigt"]] + alle("aufgaben").sorted { ($0.wahr("erledigt") ? "1" : "0") + $0.text("faelligAm") < ($1.wahr("erledigt") ? "1" : "0") + $1.text("faelligAm") }.map { [datumText($0.text("faelligAm")), n($0), $0.text("text"), $0.text("kontakt"), $0.wahr("erledigt") ? "ja" : "nein"] })),
    ]
  }
  func crmZip() -> Data { zip(crmCsv().map { ($0.name + ".csv", Data($0.inhalt.utf8)) }) }
  /// Wie zahlt die Firma im Schnitt? nil bei weniger als zwei bezahlten Rechnungen.
  func zahlungsverhalten(_ id: String) -> Hinweis? {
    let l = vonFirma("belege", id).filter { $0.art == "RECHNUNG" && $0.status == "BEZAHLT" && !$0.text("bezahltAm").isEmpty }.map { tageZwischen($0.text("datum"), $0.text("bezahltAm")) }; guard l.count > 1 else { return nil }
    let s = Int((Double(l.reduce(0, +)) / Double(l.count)).rounded()), ziel = zahlungsziel(id); return Hinweis(s > ziel + 14 ? .rot : s > ziel ? .gelb : .gruen, "Zahlt im Schnitt nach \(s) Tagen (Ziel \(ziel)); \(l.filter { $0 > ziel }.count) von \(l.count) Rechnungen zu spät." + (s > ziel + 14 ? " Bei neuen Angeboten kürzeres Ziel oder Vorkasse erwägen." : ""))
  }

  // MARK: Schadensfälle

  func meldetage(_ f: Datensatz) -> Int? { let a = satz("touren", f.text("tourId"))?.text("datum") ?? f.text("schadensdatum"), m = f.text("meldedatum"); return a.isEmpty || m.isEmpty ? nil : tageZwischen(a, m) }
  /// § 431 HGB: 8,33 SZR je kg; in Euro nur mit eingetragenem Kurs.
  func haftungsgrenze(_ f: Datensatz) -> (kg: Double, szr: Double, cent: Int?)? {
    let z = { (s: String) in mengeLesen(s.replacingOccurrences(of: "kg", with: "", options: .caseInsensitive)) ?? 0 }, kg = z(f.text("gewicht")), kurs = z(einstellung("szrKurs")); return kg > 0 ? (kg, kg * 8.33, kurs > 0 ? rundeCent(kg * 8.33 * kurs * 100) : nil) : nil
  }
  func haftungText(_ f: Datensatz) -> String? { haftungsgrenze(f).map { h in "\(dezimal(h.kg, 0)) kg × 8,33 SZR = \(dezimal(h.szr, 2)) SZR" + (h.cent.map { " ≈ \(geld($0))" + (f.cent("forderungCent") > $0 ? " – die Forderung liegt darüber" : "") } ?? " (SZR-Kurs in den Einstellungen eintragen)") } }
  /// Regelverjährung drei Jahre zum Jahresende, Frachtschäden meist nach einem Jahr.
  func verjaehrung(_ f: Datensatz) -> (regel: String, fracht: String)? { let d = f.text("schadensdatum").isEmpty ? f.text("meldedatum") : f.text("schadensdatum"); return Int(d.prefix(4)).map { ("\($0 + 3)-12-31", plusMonat(d, 12)) } }
  func tourKontrollen(_ f: Datensatz) -> [Datensatz] { guard let t = satz("touren", f.text("tourId")), let z = fahrzeug(kz: t.text("kennzeichen")) else { return [] }; return eintraege(z).filter { $0.art == "KONTROLLE" && $0.text("datum") == t.text("datum") } }
  /// Fotos und Unterschrift der Tour, dazu Mängelfotos vom selben Tag.
  func tourNachweise(_ f: Datensatz) -> [Datensatz] {
    guard let t = satz("touren", f.text("tourId")) else { return [] }
    return anlagen(t.id) + (fahrzeug(kz: t.text("kennzeichen")).map { anlagen($0.id).filter { $0.text("anzeigename").hasPrefix("Foto Mangel") && $0.text("hinzugefuegtAm").prefix(10) == t.text("datum") } } ?? [])
  }
  /// Falldaten, Tour, Kontrolle, Verlauf und alle Fotos in einem Dokument. @return HTML und Zahl der nicht geladenen Bilder
  func beweispaket(_ f: Datensatz) async -> (html: String, fehlt: Int) {
    let l = anlagen(f.id) + tourNachweise(f); var bilder = "", ohne: [String] = [], fehlt = 0
    for a in l {
      let typ = a.text("mimeType"), name = zeile([a.text("anzeigename"), a.text("hinzugefuegtAm").isEmpty ? "" : zeitText(a.text("hinzugefuegtAm"))])
      if typ.hasPrefix("image/") { if let d = try? await ladeAnlage(a) { bilder += "<figure><img src=\"data:\(esc(typ));base64,\(d.base64EncodedString())\"><figcaption>\(esc(name))</figcaption></figure>"; continue }; fehlt += 1 }
      ohne.append(a.text("anzeigename"))
    }
    let t = satz("touren", f.text("tourId")), tab = { (z: [(String, String)]) in "<table>" + z.filter { !$0.1.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.map { "<tr><th style=\"width:48mm\">\(esc($0.0))</th><td style=\"white-space:pre-wrap\">\(esc($0.1))</td></tr>" }.joined() + "</table>" }
    let html = druckseite("Beweis-Paket · Fall \(f.text("fallnummer"))", "<p>\(esc(einstellung("name"))) · erstellt am \(datumText(heute()))</p><h2>Schaden</h2>"
      + tab([("Schadensdatum", datumText(f.text("schadensdatum"))), ("Gemeldet am", datumText(f.text("meldedatum"))), ("Schadensart", schadensarten.text(f.text("schadensart"))), ("Schadensort", f.text("schadensort")), ("Beschreibung", f.text("beschreibung")), ("Forderung", f.zahl("forderungCent") == nil ? "" : geld(f.cent("forderungCent"))), ("Haftungsgrenze § 431 HGB", haftungText(f) ?? ""), ("Meldung nach Ablieferung", meldetage(f).map { $0 > 7 ? "\($0) Tage (Anzeigefrist § 438 Abs. 2 HGB: 7 Tage)" : "" } ?? "")])
      + "<h2>Beteiligte</h2>" + tab([("Geschädigter", zeile([f.text("kundeName"), f.text("kundeFirma"), f.text("kundeAnschrift")], "\n")), ("Zeichen", f.text("kundenAktenzeichen")), ("Auftraggeber", zeile([f.text("auftraggeber"), f.text("auftraggeberKontakt")], ", ")), ("Auftrag", f.text("auftragsReferenz"))])
      + "<h2>Transport</h2>" + tab([("Tour", t.map { datumText($0.text("datum")) + " · " + tourText($0) } ?? f.text("tour")), ("Fahrzeug", f.text("fahrzeug")), ("Fahrer", zeile([f.text("fahrer"), f.text("beifahrer1"), f.text("beifahrer2")], ", "))] + tourKontrollen(f).map { ("Abfahrtskontrolle", $0.text("text")) })
      + "<h2>Verlauf</h2>" + tab(verlauf(f).reversed().map { (zeitText($0.text("zeitpunkt")) + " · " + verlaufArten.wort($0.text("typ")).l, $0.text("text")) }) + "<h2>Fotos und Anlagen (\(l.count))</h2>\(bilder)" + (ohne.isEmpty ? "" : "<p>Weitere Anlagen: \(esc(ohne.joined(separator: ", ")))</p>"))
    return (html, fehlt)
  }
  /// Anschreiben zum Vergleich; die Vereinbarung hängt als zweite Seite am Brief.
  func vergleichsschreiben(_ f: Datensatz) -> Schreiben {
    var s = schreiben(.vergleich, f); let anfang = s.text.components(separatedBy: "\n\n").first ?? "", ende = s.text.range(of: "Mit freundlichen Grüßen").map { String(s.text[$0.lowerBound...]) } ?? "Mit freundlichen Grüßen\n\n" + unterschrift(chef: false)
    s.text = "\(anfang)\n\nzur gütlichen Erledigung Ihrer Schadensmeldung \(f.text("schadensdatum").isEmpty ? "zu dem gemeldeten Vorfall" : "zum Vorfall vom " + datumText(f.text("schadensdatum"))) bieten wir Ihnen – ohne Anerkennung einer Rechtspflicht – einen Betrag von \(geld(f.cent("vergleichCent"))) an.\n\nAnbei erhalten Sie dazu die Vergleichsvereinbarung. Bitte tragen Sie Ihre Bankverbindung ein und senden Sie uns die Vereinbarung unterschrieben bis zum \(datumText(plusTage(heute(), 14))) zurück. Die Zahlung erfolgt innerhalb von 14 Tagen nach Eingang.\n\n\(ende)"
    return s
  }
  func vereinbarungHtml(_ f: Datensatz) -> String {
    let firma = einstellung("name"), gegen = zeile([f.text("kundeName"), f.text("kundeFirma")], ", "), strich = { (t: String) in "<div style=\"flex:1\"><div style=\"border-bottom:1px solid #111;height:14mm\"></div><div style=\"font-size:8.5pt\">\(esc(t))</div></div>" }
    return "<div style=\"break-before:page;page-break-before:always\"><p style=\"font-size:8pt;color:#666;border-bottom:1px dashed #999\">✂ Bitte unterschrieben zurücksenden</p><h1 style=\"text-align:center;font-size:14pt\">Vergleichsvereinbarung</h1><p>zwischen</p><p><b>\(gegen.isEmpty ? "____________________" : esc(gegen))</b><br>\(esc(f.text("kundeAnschrift")).replacingOccurrences(of: "\n", with: "<br>"))<br>– nachfolgend „Anspruchsteller“ –</p><p>und</p><p><b>\(esc(firma))</b><br>\(esc(zeile([einstellung("strasse"), einstellung("plzOrt")], ", ")))</p>"
      + "<p><b>1. Gegenstand:</b> Schadensfall vom \(f.text("schadensdatum").isEmpty ? "__________" : datumText(f.text("schadensdatum")))\(f.text("kundenAktenzeichen").isEmpty ? "" : ", Ihr Zeichen " + esc(f.text("kundenAktenzeichen"))), unser Vorgang \(esc(f.text("fallnummer"))).</p><p><b>2. Zahlung:</b> \(esc(firma)) zahlt zur Erledigung des Schadensfalls einen Betrag von <b>\(geld(f.cent("vergleichCent")))</b> – ohne Anerkennung einer Rechtspflicht.</p><p><b>3. Abgeltung:</b> Mit Eingang der Zahlung sind alle Ansprüche des Anspruchstellers aus diesem Schadensfall – gleich aus welchem Rechtsgrund – abgegolten und erledigt.</p><p><b>4. Überweisung</b> innerhalb von 14 Tagen nach Eingang dieser unterschriebenen Vereinbarung auf das Konto:</p>"
      + ["Kontoinhaber", "IBAN", "Bank / BIC"].map { "<p style=\"border-bottom:1px solid #111;padding-top:4mm\">\($0)</p>" }.joined() + "<div style=\"display:flex;gap:10mm\">\(strich("Ort, Datum"))\(strich("Unterschrift Anspruchsteller"))</div><div style=\"display:flex;gap:10mm;margin-top:8mm\">\(strich("Ort, Datum"))\(strich(firma))</div></div>"
  }
  /// Datum, Kennzeichen, Betrag und Aktenzeichen aus einer Schadensmeldung – nur Vorschläge fürs Formular.
  func fallfelder(_ t: String) -> [String: Wert] {
    var w: [String: Wert] = [:]
    if let m = treffer(t, "\\b(\\d{1,2})\\.(\\d{1,2})\\.(\\d{4}|\\d{2})\\b"), let d = Int(m[1]), let mo = Int(m[2]), let j = Int(m[3]), (1...31).contains(d), (1...12).contains(mo) { w["schadensdatum"] = .text(String(format: "%04d-%02d-%02d", j < 100 ? 2000 + j : j, mo, d)) }
    let kz = alleTreffer(t, "(?-i)\\b([A-ZÄÖÜ]{1,3})[- ]([A-Z]{1,2})[- ]?(\\d{1,4}[EH]?)\\b").map { "\($0[1])-\($0[2]) \($0[3])" }; if let k = kz.lazy.compactMap({ self.fahrzeug(kz: $0)?.text("kennzeichen") }).first ?? kz.first { w["fahrzeug"] = .text(k) }
    if let m = treffer(t, "(\\d{1,3}(?:\\.\\d{3})+(?:,\\d{1,2})?|\\d+(?:,\\d{1,2})?)\\s*(?:€|EUR\\b|Euro\\b)"), let c = geldLesen(m[1]) { w["forderungCent"] = .zahl(Double(c)) }
    if let m = treffer(t, "\\b(?:Aktenzeichen|Az\\.?|Unser Zeichen|Schaden-?(?:nummer|nr\\.?)|Vorgangs?-?(?:nummer|nr\\.?))(?:\\s*[:.]\\s*|\\s+)([A-Z0-9][\\w/.-]{2,30})") { w["kundenAktenzeichen"] = .text(m[1].trimmingCharacters(in: CharacterSet(charactersIn: "./-"))) }
    return w
  }

  // MARK: Fahrzeuge

  func speichereKontrolle(_ z: Datensatz, maengel: [String], wer: String) {
    let von = wer.isEmpty ? "" : " · " + wer, eintrag = { (art: String, text: String) in self.speichereFahrzeugEintrag(Datensatz(["id": .text(kennung()), "fahrzeugId": .text(z.id), "art": .text(art), "datum": .text(heute()), "text": .text(text + von)])) }
    eintrag("KONTROLLE", maengel.isEmpty ? "Alles in Ordnung" : "Mängel: " + maengel.joined(separator: "; ")); guard let erster = maengel.first else { return }
    eintrag("SCHADEN", "Abfahrtskontrolle: " + maengel.joined(separator: "; ")); var a = neueAufgabe("Mangel an \(z.text("kennzeichen")): \(erster)", bezug: ("fahrzeug", z.id)); a.setze("text", maengel.joined(separator: "\n")); a.setze("faelligAm", heute()); a.setze("prioritaet", "HOCH"); merke("aufgabenIntern", a)
  }
  /// Fuhrpark-Datei (JSON) einlesen: neue Fahrzeuge anlegen, bei vorhandenen nur leere Felder füllen.
  func importiereFuhrpark(_ d: Data) throws -> (neu: Int, ergaenzt: Int, dokumente: Int) {
    guard let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let l = j["fahrzeuge"] as? [[String: Any]] else { throw MailFehler("Das ist keine Fuhrpark-Datei.") }
    let erlaubt = Set(fahrzeugFelder.flatMap(\.felder).map(\.k)); var neu = 0, erg = 0, dok = 0
    for r in l {
      let x = Datensatz(r.mapValues(Wert.init)).felder.filter { erlaubt.contains($0.key) && $0.value != .null && $0.value != .text("") }; guard case .text(let kz)? = x["kennzeichen"], !kzNormal(kz).isEmpty else { continue }
      if var a = fahrzeug(kz: kz) { let dazu = x.filter { [nil, .null, .text("")].contains(a.felder[$0.key]) }; if !dazu.isEmpty { a.felder.merge(dazu) { $1 }; speichereFahrzeug(a); erg += 1 } }
      else { speichereFahrzeug(Datensatz(["id": .text(kennung()), "art": .text("TRANSPORTER"), "status": .text("AKTIV")].merging(x) { $1 })); neu += 1 }
    }
    for x in j["dokumente"] as? [[String: Any]] ?? [] {
      guard let z = fahrzeug(kz: x["kennzeichen"] as? String ?? ""), let b = (x["base64"] as? String).flatMap({ Data(base64Encoded: $0) }) else { continue }
      let art = (x["art"] as? String ?? "Sonstiges") + " – ", name = x["name"] as? String ?? "Dokument.pdf"; if anlagen(z.id).contains(where: { $0.text("anzeigename") == art + name }) { continue }
      try legeAnlage(z.id, name: name, daten: b, vorspann: art); dok += 1
    }
    return (neu, erg, dok)
  }

  // MARK: Übersicht

  func umsatzMonat() -> Int { let m = heute().prefix(7); return alle("belege").filter { $0.text("datum").hasPrefix(m) }.reduce(0) { $0 + umsatz($1) } }
  /// Was sich aus den Daten als Nächstes ergibt – wird bei jeder Änderung neu berechnet.
  func vorschlaege() -> [Vorschlag] {
    gepuffert("vorschlaege") {
      let t = heute(), vor = plusTage(t, 30), morgen = plusTage(t, 1); var l: [Vorschlag] = []
      func dazu(_ art: String, _ id: String, _ titel: String, _ datum: String, _ text: String) { l.append(Vorschlag(art: art, bezug: id, titel: titel, datum: datum, text: text)) }
      for z in fahrzeuge where z.status != "STILLGELEGT" {
        let kz = z.text("kennzeichen"), akte = eintraege(z); for f in fristen(z) where f.datum <= vor { dazu("fahrzeug", z.id, "\(f.titel): \(kz)", f.datum, f.text) }
        let auf = auffaelligeTankungen(z); for x in akte where x.text("datum") >= plusTage(t, -30) { if let v = auf[x.id] { dazu("fahrzeug", z.id, "Hoher Verbrauch: \(kz)", x.text("datum"), "\(dezimal(v)) l/100 km – Tankbeleg prüfen") } }
        let mon = t.dropFirst(5).prefix(2); if mon == "10" || mon == "04", ["", "AKTIV"].contains(z.status), !z.wahr("leihfahrzeug"), !akte.contains(where: { $0.art == "REIFEN" && $0.text("datum") >= plusTage(t, -75) }) { dazu("fahrzeug", z.id, "\(mon == "10" ? "Winterreifen" : "Sommerreifen"): \(kz)", t, "Reifenwechsel einplanen und als Eintrag „Reifen“ erfassen") }
      }
      for m in aktivesPersonal {
        for f in fristen(mitarbeiter: m) where f.datum <= vor { dazu("mitarbeiter", m.id, "\(f.titel): \(m.text("name"))", f.datum, f.text) }
        if let k = ueberstundenkonto(m), k > 2400 { dazu("mitarbeiter", m.id, "Überstundenkonto hoch: \(m.text("name"))", t, "\(stdText(k)) – Freizeitausgleich oder Auszahlung planen") }
      }
      for (id, bs) in Dictionary(grouping: alle("belege").filter { $0.art == "RECHNUNG" && istUeberfaellig($0) }, by: { $0.text("firmaId") }) where firma(id) != nil {
        let ab = bs.map { $0.text("faelligAm") }.min() ?? t; dazu("firma", id, "Mahnen: \(firmaName(id)) – \(bs.count) Rechnung\(bs.count == 1 ? "" : "en"), \(geld(bs.reduce(0) { $0 + offen($1) }))", ab, "seit \(datumText(ab)) überfällig · nächster Schritt: \(mahnstufen[min(bs.map { $0.cent("mahnstufe") }.max() ?? 0, 3)])")
      }
      for b in alle("belege") where b.art == "ANGEBOT" && b.status == "OFFEN" && !b.text("datum").isEmpty && firma(b.text("firmaId")) != nil {
        let d = b.text("datum"); if d <= plusTage(t, -30) { dazu("firma", b.text("firmaId"), "Angebot \(b.nummer) abgelaufen: \(firmaName(b.text("firmaId")))", plusTage(d, 30), "Neu anbieten oder als abgelehnt markieren") } else if d <= plusTage(t, -14) { dazu("firma", b.text("firmaId"), "Angebot \(b.nummer) nachfassen: \(firmaName(b.text("firmaId")))", plusTage(d, 14), "seit \(datumText(d)) ohne Antwort · \(geld(b.summen.netto)) netto") }
      }
      for e in alle("eingangsrechnungen") where e.status != "BEZAHLT" { if let k = skonto(e), k.bis >= t, k.bis <= plusTage(t, 3) { dazu("", "", "Skonto nutzen: \(e.text("lieferant")) \(e.nummer)", k.bis, "bis \(datumText(k.bis)) zahlen und \(geld(k.cent)) sparen") } }
      for (v, am) in dauerFaellig() { dazu("firma", v.text("firmaId"), "Dauerrechnung fällig: \(firmaName(v.text("firmaId"))) (\(v.nummer))", am, "Unter Finanzen → Werkzeuge als Entwurf anlegen") }
      for x in lager(im: true) where lagerTage(x) > 90 { dazu(x.text("firmaId").isEmpty ? "" : "firma", x.text("firmaId"), "Lange im Lager: \(x.text("artikel"))", plusTage(x.text("eingang"), 90), "seit \(lagerTage(x)) Tagen auf Platz \(x.text("platz").isEmpty ? "–" : x.text("platz")) – Auslieferung oder Lagergeld klären") }
      let teil = Calendar.current.dateComponents([.hour, .minute], from: Date()), jetzt = (teil.hour ?? 0) * 60 + (teil.minute ?? 0)
      for x in touren(am: t) where !["ERLEDIGT", "STORNIERT"].contains(x.status) {
        if !["UNTERWEGS", "PROBLEM"].contains(x.status), let s = zeitMin(x.text("uhrzeit")), jetzt > s + 20 { dazu("tour", x.id, "Noch nicht losgefahren: \(tourText(x))", t, "Start war für \(x.text("uhrzeit")) Uhr geplant – Fahrer anrufen?") }
        for s in stopps(x.id) where s.status != "ERLEDIGT" { if let m = alleTreffer(s.text("zeitfenster"), "(\\d{1,2})(?:[:.](\\d{2}))?").last, let h = Int(m[1]), h <= 24, jetzt > h * 60 + (Int(m[2]) ?? 0) { dazu("tour", x.id, "Zeitfenster verpasst: \(s.text("kundeName").isEmpty ? "Stopp" : s.text("kundeName"))", t, "Zeitfenster \(s.text("zeitfenster")) ist vorbei – Kunde informieren") } }
        if x.status == "UNTERWEGS", let z = fahrzeug(kz: x.text("kennzeichen")), !eintraege(z).contains(where: { $0.art == "KONTROLLE" && $0.text("datum") == t }) { dazu("tour", x.id, "Ohne Abfahrtskontrolle unterwegs: \(z.text("kennzeichen"))", t, "Heute ist keine Abfahrtskontrolle eingetragen") }
      }
      let mt = touren(am: morgen).filter { $0.status != "STORNIERT" }, leer = mt.filter { $0.text("fahrerId").isEmpty || $0.text("kennzeichen").isEmpty }, ohne = mt.filter { !$0.text("kennzeichen").isEmpty && !team($0).isEmpty && $0.text("gesendetAm").isEmpty }
      if !leer.isEmpty { dazu("tour", leer[0].id, "Morgen \(leer.count) Tour(en) ohne \(leer.contains { $0.text("fahrerId").isEmpty } ? "Fahrer" : "Fahrzeug")", t, leer.prefix(3).map(tourText).joined(separator: " · ")) }
      if jetzt >= 840, !ohne.isEmpty { dazu("tour", ohne[0].id, "Morgen \(ohne.count) Tour(en) noch nicht gesendet", t, ohne.prefix(3).map(tourText).joined(separator: " · ")) }
      for (id, w) in kundenwerte where w.klasse != "C" { guard let f = firma(id) else { continue }; let d = (mitFeld("touren", "auftraggeberId", id) + vonFirma("belege", id).filter { $0.art == "RECHNUNG" }).map { $0.text("datum") }.max() ?? ""; if !d.isEmpty, d < plusTage(t, -60) { dazu("firma", id, "Kunde reaktivieren: \(f.text("name")) (\(w.klasse)-Kunde)", plusTage(d, 60), "seit \(datumText(d)) keine Tour und keine Rechnung – anrufen?") } }
      for f in alle("faelle") where fallOffen(f) { if let v = verjaehrung(f), v.regel <= plusTage(t, 90) { dazu("fall", f.id, "Verjährung droht: Fall \(f.text("fallnummer"))", v.regel, "\(anzeigeName(f)) – Regelverjährung \(datumText(v.regel))") } }
      for x in alle("touren") where (1...2).contains(x.cent("bewertung")) && x.text("datum") >= plusTage(t, -30) { dazu("tour", x.id, "Schlechte Bewertung (\(x.cent("bewertung"))★): \(x.text("kundeName").isEmpty ? tourText(x) : x.text("kundeName"))", x.text("datum"), "Kunden anrufen und nachfragen, was schiefging") }
      let jahr = alle("faelle").filter { max($0.text("schadensdatum"), $0.text("meldedatum")) >= plusTage(t, -365) }
      for (k, art) in [("fahrerId", "mitarbeiter"), ("fahrzeugId", "fahrzeug")] { for (id, n) in Dictionary(grouping: jahr, by: { $0.text(k) }).mapValues(\.count) where n >= 3 && !id.isEmpty { let name = art == "mitarbeiter" ? maName(id) : satz("fahrzeuge", id)?.text("kennzeichen") ?? ""; if !name.isEmpty { dazu(art, id, "\(name): \(n) Schäden in 12 Monaten", t, art == "mitarbeiter" ? "Gespräch oder Schulung prüfen" : "Zustand, Technik und Einsatz prüfen") } } }
      return l.sorted { ($0.datum, $0.titel) < ($1.datum, $1.titel) }
    }
  }
  func aufgabe(aus v: Vorschlag) -> Datensatz { var a = neueAufgabe(v.titel, bezug: (v.art, v.bezug)); a.setze("faelligAm", max(v.datum, heute())); return a }
  func tagesbriefing() -> String {
    let t = heute(), l = touren(am: t).filter { $0.status != "STORNIERT" }, weg = aktivesPersonal.filter { abwesend($0.id, t) != nil }, auf = aufgaben(erledigt: false).filter { !$0.text("faelligAm").isEmpty && $0.text("faelligAm") <= t }
    var z = ["Tagesbriefing " + datumMitTag(t), "\(l.count) Tour(en)"] + l.prefix(12).map { "• " + zeile([$0.text("kennzeichen"), tourText($0)]) + " – " + ($0.text("fahrerId").isEmpty ? "ohne Fahrer" : maName($0.text("fahrerId"))) }
    if !weg.isEmpty { z.append("Abwesend: " + weg.map { $0.text("name") }.joined(separator: ", ")) }; if !auf.isEmpty { z.append("\(auf.count) Aufgabe(n) fällig") }
    return (z + vorschlaege().filter { $0.datum <= t }.prefix(3).map { "→ " + $0.titel }).joined(separator: "\n")
  }
  /// Fehlende Angaben und Altlasten; nur Gruppen mit Einträgen.
  func datenqualitaet() -> [(titel: String, l: [String])] {
    let t = heute(), f = firmen.filter { $0.status != "INTERESSENT" }, n = { (l: [Datensatz], k: String) in l.map { $0.text(k) } }, rechnung = { (id: String) in Datensatz(["art": .text("RECHNUNG"), "firmaId": .text(id)]) }
    return [("Firmen ohne E-Mail", n(f.filter { $0.text("email").isEmpty }, "name")), ("Firmen ohne Adresse", n(f.filter { vonFirma("adressen", $0.id).isEmpty }, "name")),
      ("Gleich klingende Firmen", Dictionary(grouping: firmen) { $0.text("name").lowercased().filter { $0.isLetter || $0.isNumber } }.values.filter { $0.count > 1 }.map { "\($0[0].text("name")) (\($0.count)×)" }.sorted()),
      ("Personal ohne Telefon", n(aktivesPersonal.filter { $0.text("telefon").isEmpty }, "name")), ("Fahrzeuge ohne HU-Datum", n(fahrzeuge.filter { ["", "AKTIV"].contains($0.status) && $0.text("huBis").isEmpty }, "kennzeichen")),
      ("Vergangene Touren noch „geplant“", alle("touren").filter { $0.text("datum") < plusTage(t, -2) && ["", "GEPLANT"].contains($0.status) && !($0.text("kennzeichen") + $0.text("fahrerId")).isEmpty }.sorted { $0.text("datum") > $1.text("datum") }.map { datumText($0.text("datum")) + " " + tourText($0) }),
      ("Firmen ohne vollständige E-Rechnungsdaten", f.filter { x in vonFirma("belege", x.id).contains { $0.art == "RECHNUNG" && !$0.wahr("extern") } }.compactMap { x in let l = eRechnungLuecken(rechnung(x.id)).filter { $0.contains("Kunden") }; return l.isEmpty ? nil : "\(x.text("name")): \(l.joined(separator: ", "))" }),
      ("Eigene Firmendaten für E-Rechnungen", eRechnungLuecken(rechnung("")).filter { $0.hasPrefix("Eigene") || $0.contains("IBAN") }), ("Rechnungsentwürfe älter als 14 Tage", alle("belege").filter { $0.status == "ENTWURF" && $0.text("datum") < plusTage(t, -14) }.map { "\($0.nummer) · \(firmaName($0.text("firmaId")))" })].filter { !$0.1.isEmpty }
  }
  /// Treffer aus allen Bereichen, je Gruppe höchstens fünf.
  func sucheUeberall(_ s: String) -> [Treffer] {
    let s = s.trimmingCharacters(in: .whitespaces); guard s.count > 1 else { return [] }
    let p = { (t: [String]) in t.contains { $0.localizedCaseInsensitiveContains(s) } }, fn = { (d: Datensatz, k: String) in self.firma(d.text(k))?.text("name") ?? "" }; var l: [Treffer] = []
    func g(_ titel: String, _ x: [Datensatz], _ m: (Datensatz) -> (String, String, Treffer.Ziel)) { l += x.prefix(5).map { let r = m($0); return Treffer(gruppe: titel, text: r.0, unten: r.1, ziel: r.2) } }
    g("Firmen", firmen.filter { fundstelle($0, s) != nil }) { ($0.text("name"), firmenStatus.wort($0.status).l, .firma($0.id)) }
    g("Ansprechpartner", alle("ansprechpartner").filter { p([$0.text("name"), $0.text("email"), $0.text("telefon")]) }) { ($0.text("name"), fn($0, "firmaId"), .firma($0.text("firmaId"))) }
    g("Schadensfälle", faelle(.alle, suche: s)) { ("\($0.text("fallnummer")) · \(anzeigeName($0))", fallStatus.wort($0.status).l, .fall($0.id)) }
    g("Personal", personal.filter { p([$0.text("name"), $0.text("telefon"), $0.text("personalnummer")]) }) { ($0.text("name"), tagesstatus($0).text, .person($0.id)) }
    g("Fahrzeuge", fahrzeuge.filter { p([$0.text("kennzeichen"), $0.text("bezeichnung"), $0.text("marke"), $0.text("modell"), $0.text("fin")]) }) { ($0.text("kennzeichen"), $0.text("bezeichnung"), .fahrzeug($0.id)) }
    g("Touren", alle("touren").filter { p([$0.text("tourNr"), $0.text("name"), $0.text("kennzeichen"), $0.text("auftraggeber"), $0.text("kundeName")]) }.sorted { $0.text("datum") > $1.text("datum") }) { (zeile([datumText($0.text("datum")), $0.text("kennzeichen")]), tourText($0), .tour($0.id)) }
    g("Aufgaben", (aufgaben(erledigt: false) + aufgaben(erledigt: true)).filter { p([$0.text("titel"), $0.text("text")]) }) { ($0.text("titel"), $0.wahr("erledigt") ? "erledigt" : maName($0.text("zustaendigId")), .aufgabe($0.id)) }
    g("Rechnungen und Angebote", alle("belege").filter { p([$0.nummer, fn($0, "firmaId")]) }.sorted { $0.text("datum") > $1.text("datum") }) { ("\($0.nummer) · \(fn($0, "firmaId"))", geld($0.summen.brutto), .beleg($0.id)) }
    let texte = gepuffert("anlagentexte") { anlagenTexte() }
    g("Dokumente", alle("anlagen").filter { p([$0.text("anzeigename"), texte[$0.id] ?? ""]) }) { a in (a.text("anzeigename"), "Datei", self.anlagenZiel(a.text("fallId"))) }
    g("Lager", alle("lager").filter { p([$0.text("artikel"), $0.text("kunde"), $0.text("platz")]) }) { ($0.text("artikel"), zeile([$0.text("kunde"), $0.text("platz")]), .lager($0.id)) }
    return l
  }
  internal func anlagenZiel(_ id: String) -> Treffer.Ziel {
    if satz("auftraggeber", id) != nil { return .firma(id) }; if satz("mitarbeiter", id) != nil { return .person(id) }; if satz("fahrzeuge", id) != nil { return .fahrzeug(id) }; if satz("touren", id) != nil { return .tour(id) }
    if satz("belege", id) != nil { return .beleg(id) }; if satz("lager", id) != nil { return .lager(id) }; return satz("eingangsrechnungen", id) != nil ? .eingang(id) : .fall(id)
  }
  /// Termine als Kalenderdatei für Apple Kalender, Outlook oder Google.
  func termineIcs() -> String {
    let stempel = Date().formatted(.iso8601.year().month().day().dateSeparator(.omitted).time(includingFractionalSeconds: false).timeSeparator(.omitted).timeZone(separator: .omitted)).replacingOccurrences(of: "+0000", with: "Z"), t = { (s: String) in s.replacingOccurrences(of: "[\\\\,;]", with: "\\\\$0", options: .regularExpression).replacingOccurrences(of: "\n", with: "\\n") }, tag = { (s: String) in s.replacingOccurrences(of: "-", with: "") }
    return (["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Ayse Transport//CRM//DE", "CALSCALE:GREGORIAN"] + termine().flatMap { x in ["BEGIN:VEVENT", "UID:\(x.satz)-\(x.datum)@ayse-crm", "DTSTAMP:\(stempel)", "DTSTART;VALUE=DATE:\(tag(x.datum))", "DTEND;VALUE=DATE:\(tag(plusTage(x.datum, 1)))", "SUMMARY:\(t(x.titel))", "DESCRIPTION:\(t(x.zusatz))", "END:VEVENT"] } + ["END:VCALENDAR"]).joined(separator: "\r\n") + "\r\n"
  }
  func kalenderHtml(_ monat: String) -> String {
    let start = montag(monat + "-01"), n = tageZwischen(start, monatsEnde(monat)) / 7 + 1, termine = Dictionary(grouping: termine(), by: \.datum)
    return druckseite(monatText(monat + "-01"), quer: true, "<table style=\"table-layout:fixed\"><tr>\((0..<7).map { "<th>\(wochentag(plusTage(start, $0)))</th>" }.joined())</tr>" + (0..<n).map { w in "<tr>" + (0..<7).map { i in
      let d = plusTage(start, w * 7 + i), z = touren(am: d).count, weg = aktivesPersonal.compactMap { m in abwesend(m.id, d).map { "\(vorname(m)): \($0.text("grund"))" } }, l = [feiertag(d), z > 0 ? "\(z) Tour\(z == 1 ? "" : "en")" : ""] + weg + (termine[d] ?? []).map(\.titel)
      return "<td class=\"\([0, 6].contains(wochentagNr(d)) ? "we" : "")\" style=\"height:24mm;\(d.hasPrefix(monat) ? "" : "color:#999")\"><b>\(Int(d.suffix(2)) ?? 0)</b><br>\(l.filter { !$0.isEmpty }.prefix(7).map(esc).joined(separator: "<br>"))</td>" }.joined() + "</tr>" }.joined() + "</table>")
  }

  // MARK: Statistik

  func schadenquote(_ von: String, _ bis: String) -> [(titel: String, l: [(name: String, schaden: Int, umsatz: Int)])] {
    var g: [String: [String: (Int, Int)]] = [:]; func dazu(_ o: String, _ k: String, _ s: Int, _ u: Int) { if !k.isEmpty { let a = g[o]?[k] ?? (0, 0); g[o, default: [:]][k] = (a.0 + s, a.1 + u) } }
    for z in ergebniszeilen(von, bis) { if let t = z.tour { dazu("Auftraggeber", t.text("auftraggeberId"), 0, z.e.erloes); dazu("Fahrer", t.text("fahrerId"), 0, z.e.erloes); dazu("Fahrzeug", kzNormal(t.text("kennzeichen")), 0, z.e.erloes) } }
    for f in alle("faelle") { let d = f.text("schadensdatum").isEmpty ? f.text("meldedatum") : f.text("schadensdatum"), k = schadenKosten(f), t = satz("touren", f.text("tourId")); guard d >= von, d <= bis, k > 0 else { continue }; let oder = { (a: String, b: String) in a.isEmpty ? t?.text(b) ?? "" : a }
      dazu("Auftraggeber", oder(f.text("auftraggeberUuid"), "auftraggeberId"), k, 0); dazu("Fahrer", oder(f.text("fahrerId"), "fahrerId"), k, 0); dazu("Fahrzeug", kzNormal(oder(f.text("fahrzeug"), "kennzeichen")), k, 0) }
    var r: [(titel: String, l: [(name: String, schaden: Int, umsatz: Int)])] = []
    for o in ["Auftraggeber", "Fahrer", "Fahrzeug"] {
      var l: [(name: String, schaden: Int, umsatz: Int)] = []
      for (k, w) in g[o] ?? [:] where w.0 > 0 { let name = o == "Auftraggeber" ? firma(k)?.text("name") : o == "Fahrer" ? maName(k) : fahrzeug(kz: k)?.text("kennzeichen"); l.append((name ?? k, w.0, w.1)) }
      l.sort { Double($0.schaden) / Double(max(1, $0.umsatz)) > Double($1.schaden) / Double(max(1, $1.umsatz)) }
      if !l.isEmpty { r.append((o, Array(l.prefix(6)))) }
    }
    return r
  }
  func bewertungen(_ von: String, _ bis: String) -> [(name: String, schnitt: Double, anzahl: Int)] {
    Dictionary(grouping: alle("touren").filter { $0.cent("bewertung") > 0 && $0.text("datum") >= von && $0.text("datum") <= bis }) { $0.text("fahrerId") }.compactMap { id, l in mitarbeiter(id).map { (name: $0.text("name"), schnitt: Double(l.reduce(0) { $0 + $1.cent("bewertung") }) / Double(l.count), anzahl: l.count) } }.sorted { ($0.schnitt, $0.anzahl) > ($1.schnitt, $1.anzahl) }
  }
  /// CO₂ aus Tankbelegen in kg (Diesel, 2,65 kg je Liter).
  func co2(_ von: String, _ bis: String) -> [(name: String, kg: Int)] {
    Dictionary(grouping: alle("fahrzeugeintraege").filter { $0.art == "TANKEN" && $0.cent("menge") > 0 && $0.text("datum") >= von && $0.text("datum") <= bis }) { $0.text("fahrzeugId") }.map { id, l in (name: satz("fahrzeuge", id)?.text("kennzeichen") ?? "–", kg: Int((Double(l.reduce(0) { $0 + $1.cent("menge") }) / 100 * 2.65).rounded())) }.sorted { $0.kg > $1.kg }
  }
  func lieferanten() -> [(name: String, cent: Int)] { Dictionary(grouping: alle("eingangsrechnungen").filter { $0.text("datum") >= plusTage(heute(), -365) && !$0.text("lieferant").isEmpty }) { $0.text("lieferant") }.map { n, l in (name: n, cent: l.reduce(0) { $0 + $1.cent("nettoCent") * ($1.art == "GUTSCHRIFT" ? -1 : 1) }) }.sorted { $0.cent > $1.cent } }
}
