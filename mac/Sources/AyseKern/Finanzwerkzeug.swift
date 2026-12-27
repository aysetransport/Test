import Foundation

// Bankabgleich, Dauerrechnungen, Verzugszinsen, Kalkulator, Gutschriftprüfung, Versandprüfung und Pakete für das Steuerbüro.

/// CSV mit ; oder , und Anführungszeichen in Zeilen zerlegen.
public func csvLesen(_ text: String) -> [[String]] {
  let t = Array(text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").replacingOccurrences(of: "\u{feff}", with: "")), kopf = t.split(separator: "\n").first { $0.contains { !$0.isWhitespace } } ?? []
  let trenner: Character = kopf.filter { $0 == ";" }.count >= kopf.filter { $0 == "," }.count ? ";" : ","
  var zeilen: [[String]] = [], z: [String] = [], f = "", zitat = false, i = 0
  func ende() { z.append(f); f = ""; if z.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) { zeilen.append(z) }; z = [] }
  while i < t.count {
    let c = t[i]
    if zitat { if c == "\"" { if i + 1 < t.count, t[i + 1] == "\"" { f.append(c); i += 1 } else { zitat = false } } else { f.append(c) } }
    else if c == "\"" { zitat = true } else if c == trenner { z.append(f); f = "" } else if c == "\n" { ende() } else { f.append(c) }
    i += 1
  }
  ende(); return zeilen
}
/// Textdatei lesen: UTF-8, sonst Windows-Zeichensatz (viele Banken liefern ANSI).
public func textDatei(_ d: Data) -> String { String(data: d, encoding: .utf8) ?? String(data: d, encoding: .windowsCP1252) ?? String(decoding: d, as: UTF8.self) }

public struct Umsatz: Sendable { public let datum: String, cent: Int, text: String }
/// Bankumsätze aus CSV; die Spalten werden am Kopf erkannt. „Umsatzart“ ist Text, deshalb geht „Betrag“ vor.
public func bankUmsaetze(_ text: String) -> [Umsatz] {
  let z = csvLesen(text), hat = { (l: [String], m: String) in l.contains { treffer($0, m) != nil } }
  guard let k = z.firstIndex(where: { hat($0, "betrag|^\\s*umsatz\\s*$|\\bamount\\b") && hat($0, "datum|buchung|valuta|\\bdate\\b") }) else { return [] }
  let kopf = z[k].map { $0.trimmingCharacters(in: .whitespaces) }, erste = { (m: [String]) in m.lazy.compactMap { x in kopf.firstIndex { treffer($0, x) != nil } }.first }
  guard let b = erste(["betrag", "^umsatz$|amount"]) else { return [] }
  let d = erste(["buchungstag|buchungsdatum|^buchung$|^datum|\\bdate\\b", "datum|valuta|wertstellung"]), txt = kopf.indices.filter { treffer(kopf[$0], "verwendung|zweck|buchungstext|beschreibung|empf|auftraggeber|name|zahlungspflicht|beguenst|begünst") != nil }
  return z.dropFirst(k + 1).compactMap { r in
    let feld = { (i: Int?) in i.flatMap { r.indices.contains($0) ? r[$0] : nil } ?? "" }
    var roh = feld(b).filter { $0.isNumber || ",.-".contains($0) }; roh = treffer(roh, ",\\d{1,2}$") != nil ? roh.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") : roh.replacingOccurrences(of: ",", with: "")
    let cent = rundeCent((Double(roh) ?? 0) * 100); guard cent != 0 else { return nil }
    let tag = treffer(feld(d), "\\d{4}-\\d{2}-\\d{2}")?[0] ?? treffer(feld(d), "(\\d{1,2})\\.(\\d{1,2})\\.(\\d{2,4})").map { String(format: "%04d-%02d-%02d", ($0[3].count == 2 ? 2000 : 0) + (Int($0[3]) ?? 0), Int($0[2]) ?? 1, Int($0[1]) ?? 1) } ?? heute()
    return Umsatz(datum: tag, cent: cent, text: txt.map(feld).joined(separator: " ").split(whereSeparator: \.isWhitespace).joined(separator: " "))
  }
}
public struct Bankzeile: Identifiable, Sendable { public let id = UUID(); public let umsatz: Umsatz, ziel: Datensatz, eigene: Bool, sicher: Bool }

public struct Kalkulation: Sendable {
  public var stunden = 8.0, personen = 2.0, km = 120.0, marge = 20.0, gemein = 0.0
  public var kmSatz = 45, lohn = 2500, fahrzeug = 9000, maut = 0
  public init() {}
  public var personal: Int { rundeCent(stunden * personen * Double(lohn)) }
  public var fahrt: Int { rundeCent(km * Double(kmSatz)) + fahrzeug }
  public var kosten: Int { personal + fahrt + maut }
  public var gemeinkosten: Int { rundeCent(Double(kosten) * gemein / 100) }
  public var preis: Int { rundeCent(Double(kosten + gemeinkosten) * (1 + marge / 100)) }
}
public struct Gutschriftpruefung: Sendable {
  public struct Zeile: Identifiable, Sendable { public let tour: Datensatz, soll: Int?, ist: Int?; public var id: String { tour.id } }
  public let von: String, bis: String, zeilen: [Zeile], uebrig: [String]
  public var soll: Int { zeilen.reduce(0) { $0 + ($1.soll ?? 0) } }
}
public struct Eingangslesung: Sendable { public var lieferant = "", nummer = "", datum = "", faellig = "", brutto: Int?, prozent = 19.0, iban = "", kategorie = "SONSTIGES", unsicher: Set<String> = []; public init() {} }
public struct Geldwoche: Identifiable, Sendable { public let von: String; public var ein = 0, aus = 0, stand = 0; public var id: String { von } }

private let intervalle = ["monatlich": 1, "vierteljährlich": 3, "halbjährlich": 6, "jährlich": 12]
public let wiederholungen = ["monatlich", "vierteljährlich", "halbjährlich", "jährlich"]
private let kategorieWoerter = [("KRAFTSTOFF", "diesel|benzin|kraftstoff|tankstelle|adblue"), ("WERKSTATT", "werkstatt|reparatur|inspektion|reifen|ersatzteil|kfz-?service|autohaus"), ("VERSICHERUNG", "versicherung"), ("MAUT", "\\bmaut\\b|toll collect"), ("FAHRZEUGE", "leasing|mietwagen|fahrzeugmiete"),
  ("MIETE", "\\bmiete\\b|nebenkosten|strom|stadtwerke"), ("BUERO", "software|telefon|mobilfunk|büro|telekom|vodafone|internet"), ("SUBUNTERNEHMER", "subunternehm|transportleistung")]

@MainActor public extension Stand {
  // MARK: Bank

  /// Zu jedem Umsatz der passende offene Beleg: Rechnungsnummer im Verwendungszweck (sicher), sonst eindeutiger Betrag.
  func bankZuordnen(_ l: [Umsatz]) -> [Bankzeile] {
    let kurz = { (s: String) in s.lowercased().filter { !" -_/".contains($0) } }; var weg: Set<String> = []
    let offen = alle("belege").filter(istOffen).map { ($0, self.offen($0)) }, ein = alle("eingangsrechnungen").filter { $0.status != "BEZAHLT" && $0.art != "GUTSCHRIFT" }.map { ($0, eingangBrutto($0)) }
    return l.compactMap { u in
      let t = kurz(u.text), frei = (u.cent > 0 ? offen : ein).filter { !weg.contains($0.0.id) }, nr = frei.filter { kurz($0.0.nummer).count >= 3 && t.contains(kurz($0.0.nummer)) }, betrag = frei.filter { $0.1 == abs(u.cent) }
      guard let z = nr.count == 1 ? nr[0] : betrag.count == 1 ? betrag[0] : nil else { return nil }
      weg.insert(z.0.id); return Bankzeile(umsatz: u, ziel: z.0, eigene: u.cent > 0, sicher: nr.count == 1)
    }
  }
  func uebernimm(bank l: [Bankzeile]) {
    for x in l {
      if x.eigene, let b = beleg(x.ziel.id) { zahlung(b, cent: min(x.umsatz.cent, offen(b)), am: x.umsatz.datum) }
      else if !x.eigene, var e = satz("eingangsrechnungen", x.ziel.id) { e.setze("status", "BEZAHLT"); e.setzeDatum("bezahltAm", x.umsatz.datum); merke("eingangsrechnungen", e) }
    }
  }

  // MARK: Dauerrechnungen („Wiederholung: monatlich“ in der Notiz)

  func wiederholung(_ b: Datensatz) -> String { treffer(b.text("notiz"), "Wiederholung:\\s*(monatlich|vierteljährlich|halbjährlich|jährlich)")?[1].lowercased() ?? "" }
  func setzeWiederholung(_ b: Datensatz, _ w: String) {
    let rest = b.text("notiz").components(separatedBy: "\n").filter { treffer($0, "^\\s*Wiederholung:") == nil }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    var b = b; b.setze("notiz", zeile([w.isEmpty ? "" : "Wiederholung: " + w, rest], "\n")); speichereBeleg(b)
  }
  func dauerFaellig() -> [(vorlage: Datensatz, am: String)] {
    let l = alle("belege").filter { $0.status != "STORNIERT" }
    return l.filter { $0.art == "RECHNUNG" && intervalle[wiederholung($0)] != nil }.compactMap { v in
      let letzte = ([v] + l.filter { treffer($0.text("notiz"), "Aus Dauerrechnung \(NSRegularExpression.escapedPattern(for: v.nummer))(?!\\d)") != nil }).map { $0.text("datum") }.max() ?? v.text("datum"), am = plusMonat(letzte, intervalle[wiederholung(v)]!)
      return am <= heute() ? (v, am) : nil
    }
  }
  /// Fällige Dauerrechnungen als Entwürfe anlegen, auch verpasste Zeiträume (höchstens 60).
  @discardableResult func dauerErzeugen() -> Int {
    var n = 0
    while n < 60 {
      let l = dauerFaellig(); if l.isEmpty { break }
      for (v, am) in l {
        var x = Dictionary(uniqueKeysWithValues: ["positionen", "mwstProzent", "unterzeichner", "einleitung", "schluss", "bestellnummer"].compactMap { k in v.felder[k].map { (k, $0) } })
        x["datum"] = .text(am); x["faelligAm"] = .text(plusTage(am, zahlungsziel(v.text("firmaId")))); x["notiz"] = .text("Aus Dauerrechnung " + v.nummer); neuerBeleg("RECHNUNG", firma: v.text("firmaId"), x); n += 1
      }
    }
    return n
  }
  /// Gleicher Inhalt, neue Nummer, heutiges Datum.
  func kopiere(beleg b: Datensatz) -> String {
    neuerBeleg(b.art, firma: b.text("firmaId"), Dictionary(uniqueKeysWithValues: ["positionen", "mwstProzent", "unterzeichner", "einleitung", "schluss", "bestellnummer"].compactMap { k in b.felder[k].map { (k, $0) } }))
  }

  // MARK: Zinsen und Kalkulator

  /// Verzugszinsen für Geschäftskunden (§ 288 BGB): Basiszins + 9 Prozentpunkte, dazu 40 € Pauschale.
  func verzugszinsen(_ b: Datensatz, bis: String = heute()) -> (satz: Double, tage: Int, zinsen: Int, pauschale: Int) {
    let satz = (mengeLesen(einstellung("basiszins")) ?? 1.27) + 9, tage = max(0, tageZwischen(b.text("faelligAm"), bis))
    return (satz, tage, rundeCent(Double(offen(b)) * satz / 100 * Double(tage) / 365), 4000)
  }
  func zinsrechnung(_ b: Datensatz) -> String {
    let z = verzugszinsen(b); var x = Datensatz([:])
    x.setzePositionen([Position(bez: "Verzugszinsen \(dezimal(z.satz, 2)) % p. a. für \(z.tage) Tage auf \(geld(offen(b)))", einheit: "pauschal", einzelCent: z.zinsen), Position(bez: "Verzugspauschale § 288 Abs. 5 BGB", einheit: "pauschal", einzelCent: z.pauschale)])
    return neuerBeleg("RECHNUNG", firma: b.text("firmaId"), ["mwstProzent": .zahl(0), "positionen": x.felder["positionen"]!, "einleitung": .text("zu unserer Rechnung \(b.nummer) vom \(datumText(b.text("datum"))), fällig am \(datumText(b.text("faelligAm"))), berechnen wir:")])
  }
  func neueKalkulation() -> Kalkulation {
    var k = Kalkulation(); k.lohn = (geldLesen(einstellung("kostenPersonalTag")) ?? 20000) / 8; k.fahrzeug = geldLesen(einstellung("kostenFahrzeugTag")) ?? 9000; k.gemein = mengeLesen(einstellung("kostenGemein")) ?? 0; return k
  }
  func angebot(_ k: Kalkulation, firma: String, leistung: String, anzahl: Int) -> String {
    var x = Datensatz([:]); x.setzePositionen([Position(bez: leistung, einheit: "je Einsatz (\(dezimal(k.stunden).replacingOccurrences(of: ",0", with: "")) Std., \(Int(k.personen)) Personen, \(Int(k.km)) km)", menge: Double(max(1, anzahl)), einzelCent: k.preis)])
    return neuerBeleg("ANGEBOT", firma: firma, ["positionen": x.felder["positionen"]!])
  }

  // MARK: Prüfen

  /// Gutschrift eines Auftraggebers gegen die gefahrenen Touren im Leistungszeitraum; je Textzeile mit Datum und Betrag höchstens eine Tour.
  func pruefeGutschrift(_ b: Datensatz, _ text: String) -> Gutschriftpruefung {
    let m = b.text("datum").prefix(7) + "-01", zr = leistungszeitraum(b) ?? (String(m), monatsEnde(String(m)))
    let zeilen: [(tag: String, cent: Int, text: String)] = text.components(separatedBy: "\n").compactMap { z in
      guard let d = treffer(z, "\\b(\\d{1,2})\\.(\\d{1,2})\\.(?:\\d{2,4})?"), let c = alleTreffer(z, "\\d{1,3}(?:\\.\\d{3})*,\\d{2}(?!\\d)").last.flatMap({ geldLesen($0[0]) }) else { return nil }
      return (String(format: "%02d.%02d", Int(d[1]) ?? 0, Int(d[2]) ?? 0), c, z.trimmingCharacters(in: .whitespaces))
    }
    var frei = Array(zeilen.indices)
    let l = alle("touren").filter { $0.text("auftraggeberId") == b.text("firmaId") && $0.text("datum") >= zr.von && $0.text("datum") <= zr.bis && gefahren($0) }.sorted { ($0.text("datum"), $0.id) < ($1.text("datum"), $1.id) }.map { t in
      let d = t.text("datum"), tag = "\(d.suffix(2)).\(d.dropFirst(5).prefix(2))", moeglich = frei.filter { zeilen[$0].tag == tag }, merkmale = ([t.text("tourNr"), t.text("kennzeichen")] + stopps(t.id).map { $0.text("auftragNr") }).filter { !$0.isEmpty }
      let i = moeglich.first { i in merkmale.contains { zeilen[i].text.contains($0) } } ?? moeglich.first; frei.removeAll { $0 == i }
      return Gutschriftpruefung.Zeile(tour: t, soll: tourPreis(t).flatMap { $0.zahl("betragCent") == nil ? nil : $0.cent("betragCent") }, ist: i.map { zeilen[$0].cent })
    }
    return Gutschriftpruefung(von: zr.von, bis: zr.bis, zeilen: l, uebrig: frei.map { zeilen[$0].text })
  }
  /// Als versendet geführt, aber ohne Nachweis in der Kontakthistorie und noch unberührt (früher nur gedruckt).
  func ohneVersandnachweis() -> [Datensatz] {
    alle("belege").filter { b in
      ["RECHNUNG", "GUTSCHRIFT"].contains(b.art) && b.status == "OFFEN" && !b.wahr("extern") && b.text("korrekturVon").isEmpty && b.text("ersetztDurch").isEmpty && b.cent("bezahltCent") <= 0 && b.cent("mahnstufe") == 0 && !(b.art == "RECHNUNG" && !gutschriftenZu(b).isEmpty)
        && !vonFirma("aktivitaeten", b.text("firmaId")).contains { $0.text("text").contains(b.nummer) && treffer($0.text("text"), "^E-Mail gesendet|als versendet markiert") != nil }
    }.sorted { $0.text("datum") < $1.text("datum") }
  }
  /// Von Fahrern fotografiert („Beleg eingereicht · TANK|SONST · Name …“) und noch in keiner Buchung genannt.
  func eingereichteBelege() -> [Datensatz] {
    let genutzt = (alle("fahrzeugeintraege").map { $0.text("text") } + alle("eingangsrechnungen").map { $0.text("notiz") }).joined(separator: "\n")
    return alle("anlagen").filter { $0.text("anzeigename").hasPrefix("Beleg eingereicht · ") && satz("touren", $0.text("fallId")) != nil && !genutzt.contains("Beleg " + $0.id) }.sorted { $0.text("hinzugefuegtAm") < $1.text("hinzugefuegtAm") }
  }
  /// Lieferantenrechnung aus erkanntem Text; unsicher = bitte prüfen.
  func eingangLesen(_ text: String) -> Eingangslesung {
    let z = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }, t = z.joined(separator: "\n"), wir = normal(einstellung("name")); var r = Eingangslesung()
    let datumIn = { (s: String) -> String in treffer(s, "\\b(\\d{1,2})[./-](\\d{1,2})[./-](\\d{4}|\\d{2})\\b").flatMap { m in guard let d = Int(m[1]), let mo = Int(m[2]), let j = Int(m[3]), (1...31).contains(d), (1...12).contains(mo) else { return nil }; return String(format: "%04d-%02d-%02d", j < 100 ? 2000 + j : j, mo, d) } ?? "" }
    let betraege = { (s: String) in alleTreffer(s, "(\\d{1,3}(?:\\.\\d{3})+,\\d{2}|\\d{1,6},\\d{2})(?!\\d)").compactMap { geldLesen($0[1]) } }
    r.datum = datumIn(z.first { treffer($0, "rechnungsdatum|datum|date") != nil && treffer($0, "liefer|leistung|fällig|zahlbar") == nil } ?? ""); if r.datum.isEmpty { r.datum = datumIn(t) }; if r.datum.isEmpty { r.unsicher.insert("datum") }
    let f = z.first { treffer($0, "fällig|zahlbar|zahlungsziel|due") != nil } ?? ""; r.faellig = datumIn(f); if r.faellig.isEmpty, !r.datum.isEmpty, let n = treffer(f, "(\\d{1,3})\\s*tage").flatMap({ Int($0[1]) }) { r.faellig = plusTage(r.datum, n) }
    r.nummer = treffer(t, "(?:rechnungs?[- ]?(?:[nh]r|nummer)|re[- ]?nr|beleg[- ]?[nh]r|bon[- ]?nr|invoice\\s*(?:no|nr|number))\\.?\\s*[:#]?\\s*([A-Z0-9][\\w/-]{2,30})")?[1] ?? ""; if r.nummer.isEmpty { r.unsicher.insert("nummer") }
    let summen = z.indices.flatMap { i in treffer(z[i], "gesamtbetrag|rechnungsbetrag|zu zahlen|endbetrag|endsumme|brutto|gesamtsumme|summe|total") != nil && treffer(z[i], "netto|zwischensumme|mwst\\b.*%|ust\\.?\\s*\\d") == nil ? (betraege(z[i]).isEmpty && i + 1 < z.count ? betraege(z[i + 1]) : betraege(z[i])) : [] }
    r.brutto = summen.max(); if r.brutto == nil { r.unsicher.insert("brutto"); r.brutto = z.flatMap(betraege).max() }
    if let p = treffer(t, "\\b(19|7|0)(?:[.,]0{1,2})?\\s?%").flatMap({ Double($0[1]) }) { r.prozent = p } else { r.unsicher.insert("prozent") }
    r.iban = alleTreffer(t, "\\bDE\\d{2}(?:\\s?\\d{4}){4}\\s?\\d{2}\\b").map { $0[0].filter { !$0.isWhitespace } }.first { $0 != einstellung("iban").filter { !$0.isWhitespace } } ?? ""
    let fremd = { (s: String) in wir.isEmpty || !normal(s).contains(wir) }, frueher = alle("eingangsrechnungen").sorted { $0.text("datum") > $1.text("datum") }, bekannt = frueher.first { !$0.text("lieferant").isEmpty && normal(t).contains(normal($0.text("lieferant"))) }
    r.lieferant = bekannt?.text("lieferant") ?? z.prefix(12).first { treffer($0, "\\b(gmbh|kg|ag|ug|ohg|gbr|e\\.\\s?k\\.?|se|ltd)\\b") != nil && fremd($0) && $0.count <= 60 } ?? z.prefix(8).first { treffer($0, "[a-zäöü]{3}") != nil && fremd($0) && treffer($0, "rechnung|seite|datum|kunden|^an\\b|^\\d") == nil && $0.count <= 60 } ?? ""
    if bekannt == nil { r.unsicher.insert("lieferant") }
    r.kategorie = bekannt.map { $0.text("kategorie") }.flatMap { $0.isEmpty ? nil : $0 } ?? kategorieWoerter.first { treffer(t, $0.1) != nil }?.0 ?? "SONSTIGES"
    return r
  }
  func eingangDoppelt(_ nummer: String, _ lieferant: String, _ brutto: Int) -> Bool { !nummer.isEmpty && alle("eingangsrechnungen").contains { normal($0.nummer) == normal(nummer) && (normal($0.text("lieferant")) == normal(lieferant) || eingangBrutto($0) == brutto) } }

  // MARK: Listen und Pakete

  func belegeCsv() -> String {
    csv([["Nummer", "Art", "Firma", "Datum", "Fällig/gültig bis", "Status", "Netto", "MwSt", "Brutto", "Bezahlt", "Bezahlt am", "Mahnstufe"]] + alle("belege").sorted { $0.nummer < $1.nummer }.map { b in
      let s = b.summen; return [b.nummer, b.artName, firma(b.text("firmaId"))?.text("name") ?? "", datumText(b.text("datum")), datumText(b.text("faelligAm")), marke(b).text, geldOhneSymbol(s.netto), geldOhneSymbol(s.mwst), geldOhneSymbol(s.brutto), geldOhneSymbol(b.cent("bezahltCent")), datumText(b.text("bezahltAm")), "\(b.cent("mahnstufe"))"]
    })
  }
  /// ZIP für das Steuerbüro: Ausgangsbuch, Eingangsrechnungen und Tankbelege als CSV samt Belegdateien. @return Paket und Zahl der nicht geladenen Dateien
  func steuerberaterPaket(von: String, bis: String) async -> (daten: Data, fehlt: Int) {
    let sauber = { (s: String) in String(s.decomposedStringWithCompatibilityMapping.replacingOccurrences(of: "[^A-Za-z0-9_.-]+", with: "_", options: .regularExpression).prefix(60)) }, endung = { (a: Datensatz) in treffer(a.text("anzeigename"), "\\.[a-z0-9]{2,5}$")?[0] ?? "" }
    let im = { (d: Datensatz) in d.text("datum") >= von && d.text("datum") <= bis }, zahl = { (d: Datensatz, k: String) in d.zahl(k) == nil ? "" : geldOhneSymbol(d.cent(k)) }
    let er = alle("eingangsrechnungen").filter(im).sorted { $0.text("datum") < $1.text("datum") }, tank = alle("fahrzeugeintraege").filter { $0.art == "TANKEN" && im($0) }.sorted { $0.text("datum") < $1.text("datum") }
    let kz = { (x: Datensatz) in self.satz("fahrzeuge", x.text("fahrzeugId"))?.text("kennzeichen") ?? "" }
    var l = er.flatMap { e in anlagen(e.id).enumerated().map { ("Eingangsrechnungen/\(e.text("datum"))_\(sauber(e.text("lieferant")))_\(sauber(e.nummer))_\($0 + 1)\(endung($1))", $1) } }, schon: Set<String> = []
    for x in tank {
      let a = anlagen(x.text("fahrzeugId")).filter { $0.text("anzeigename").hasPrefix("Tankbeleg \(datumText(x.text("datum"))) – ") } + alleTreffer(x.text("text"), "Beleg ([\\w-]{8,})").compactMap { satz("anlagen", $0[1]) }
      for a in a where schon.insert(a.id).inserted { l.append(("Tankbelege/\(x.text("datum"))_\(sauber(kz(x)))_\(schon.count)\(endung(a))", a)) }
    }
    var d = [("Rechnungsausgangsbuch.csv", Data(buchhaltungCsv(von: von, bis: bis).utf8)),
      ("Eingangsrechnungen.csv", Data(csv([["Datum", "Lieferant", "Nummer", "Art", "Kategorie", "Netto", "USt", "Brutto", "Fällig", "Status", "Bezahlt am", "E-Rechnung", "Dateien"]] + er.map { e in [datumText(e.text("datum")), e.text("lieferant"), e.nummer, e.art, e.text("kategorie"), zahl(e, "nettoCent"), zahl(e, "mwstCent"), geldOhneSymbol(eingangBrutto(e)), datumText(e.text("faelligAm")), e.status, datumText(e.text("bezahltAm")), e.wahr("eRechnung") ? "ja" : "", "\(anlagen(e.id).count)"] }).utf8)),
      ("Tankbelege.csv", Data(csv([["Datum", "Kennzeichen", "Liter", "Betrag brutto", "km-Stand", "Tankstelle", "Text"]] + tank.map { x in [datumText(x.text("datum")), kz(x), zahl(x, "menge"), zahl(x, "betragCent"), x.zahl("kmStand").map { "\(Int($0))" } ?? "", x.text("werkstatt"), x.text("text")] }).utf8))]
    var fehlt = 0; for (pfad, a) in l { if let x = try? await ladeAnlage(a) { d.append((pfad, x)) } else { fehlt += 1 } }
    return (zip(d), fehlt)
  }
  /// Vorschau auf 8 Wochen: offene Rechnungen gegen Eingangsrechnungen, Löhne und Fuhrpark. Schätzung.
  func liquiditaet() -> [Geldwoche] {
    let t = heute(), erster = t.prefix(7) + "-01"; var w = (0..<8).map { Geldwoche(von: plusTage(t, $0 * 7)) }
    func buche(_ d: String, _ c: Int, _ ein: Bool) { let i = d < t ? 0 : tageZwischen(t, d) / 7; guard i < 8 else { return }; if ein { w[i].ein += c } else { w[i].aus += c } }
    let tag = { (d: Datensatz) in d.text("faelligAm").isEmpty ? d.text("datum") : d.text("faelligAm") }
    for b in alle("belege") where istOffen(b) { buche(tag(b), offen(b), true) }
    for e in alle("eingangsrechnungen") where e.status != "BEZAHLT" && e.art != "GUTSCHRIFT" { buche(tag(e), eingangBrutto(e), false) }
    let monate = Set((1...3).map { plusMonat(String(erster), -$0).prefix(7) }), lohn = alle("personaleintraege").filter { $0.art == "LOHN" && monate.contains($0.text("datum").prefix(7)) }.reduce(0) { $0 + ($1.zahl("kostenCent") == nil ? $1.cent("bruttoCent") : $1.cent("kostenCent")) } / 3
    if lohn > 0 { for i in 0..<3 { buche(monatsEnde(plusMonat(String(erster), i)), lohn, false) } }
    for z in fahrzeuge where z.status != "STILLGELEGT" {
      var x = z; if x.text("steuerBis").isEmpty { x.setze("steuerBis", "1900-01-01") }
      for (d, c) in [(steuerNaechste(x), z.cent("kfzSteuerCent")), (z.text("versicherungBis"), z.cent("versicherungCent"))] + (1...2).map({ (plusMonat(String(erster), $0), z.cent("leasingRateCent")) }) where c > 0 && d >= t { buche(d, c, false) }
    }
    var s = 0; for i in w.indices { s += w[i].ein - w[i].aus; w[i].stand = s }
    return w.contains { $0.ein != 0 || $0.aus != 0 } ? w : []
  }
  /// Netto-Umsatz je Firma im Jahr, größte zuerst.
  func umsatzJeFirma(_ jahr: String) -> [(firma: String, cent: Int)] {
    Dictionary(grouping: alle("belege").filter { $0.text("datum").hasPrefix(jahr) }) { $0.text("firmaId") }.map { ($0.key, $0.value.reduce(0) { $0 + umsatz($1) }) }.filter { $0.1 != 0 }.sorted { $0.1 > $1.1 }
  }
}
