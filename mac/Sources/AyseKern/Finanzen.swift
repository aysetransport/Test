import Foundation

// Eingangsrechnungen, externe Rechnungen, Abrechnung der Touren, Buchhaltung und Tankbelege – Regeln wie in web/index.html.

public let eingangKategorien = [Option("KRAFTSTOFF", "Kraftstoff"), Option("WERKSTATT", "Werkstatt / Reparatur"), Option("SUBUNTERNEHMER", "Subunternehmer"), Option("FAHRZEUGE", "Leasing / Miete Fahrzeuge"),
  Option("VERSICHERUNG", "Versicherung"), Option("MAUT", "Maut"), Option("MIETE", "Miete / Nebenkosten"), Option("BUERO", "Büro / Software / Telefon"), Option("SONSTIGES", "Sonstiges")]

public struct Skonto: Equatable, Sendable { public let prozent: Double, bis: String, cent: Int }
public enum Aufteilung: String, CaseIterable, Identifiable, Sendable {
  case art = "je Einsatzart (Anzahl × Preis)", tour = "je Tour (mit Tagen)", einzeln = "jede Tour einzeln (mit Datum)"
  public var id: String { rawValue }
}
/// Touren, die auf der Rechnung eine Position werden.
public struct TourGruppe: Identifiable, Sendable {
  public let id: String, art: String, text: String, tage: String, touren: [Datensatz], ziel: Bool
  /// Kennung des gewählten Preises; leer = Preis später eintragen.
  public var preisId: String
}
public struct Tankbeleg: Identifiable, Equatable, Sendable {
  public let id = UUID()
  public var datum = "", kennzeichen = "", liter = "", betrag = "", km = "", ort = "", nummer = ""
  public var unsicher: Set<String> = []
  public init(datum: String = "") { self.datum = datum }
  public var leer: Bool { [kennzeichen, liter, betrag, km, ort, nummer].allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty } }
}
private let tankstellen = ["Aral", "Shell", "Esso", "TotalEnergies", "Total", "Jet", "Avia", "Agip", "Eni", "OMV", "Star", "HEM", "Westfalen", "BFT", "Raiffeisen", "Q1", "Hoyer", "Tamoil", "Orlen", "Classic", "Team", "Score", "Gulf", "Sprint", "Elan"]

public func literText(_ l: Double) -> String { zahlText((l * 100).rounded() / 100).replacingOccurrences(of: ".", with: ",") }

@MainActor public extension Stand {
  // MARK: Eingangsrechnungen

  func eingangBrutto(_ e: Datensatz) -> Int { e.cent("nettoCent") + e.cent("mwstCent") }
  /// Netto, Gutschriften negativ.
  func eingangNetto(_ e: Datensatz) -> Int { (e.art == "GUTSCHRIFT" ? -1 : 1) * e.cent("nettoCent") }
  func eingangFaellig(_ e: Datensatz) -> Bool { e.status != "BEZAHLT" && e.art != "GUTSCHRIFT" && !e.text("faelligAm").isEmpty && e.text("faelligAm") <= heute() }
  func eingangMarke(_ e: Datensatz) -> (text: String, farbe: Farbe) { e.status == "BEZAHLT" ? ("Bezahlt", .gruen) : eingangFaellig(e) ? ("Fällig", .rot) : ("Offen", .blau) }
  func eingangsrechnungen(suche: String = "", nurOffen: Bool = false) -> [Datensatz] {
    alle("eingangsrechnungen").filter { e in
      (!nurOffen || e.status != "BEZAHLT") && (suche.isEmpty || [e.text("lieferant"), e.nummer, e.text("notiz"), eingangKategorien.text(e.text("kategorie"))].joined(separator: " ").localizedCaseInsensitiveContains(suche))
    }.sorted { ($0.text("datum"), $0.id) > ($1.text("datum"), $1.id) }
  }
  /// Skonto steht in der Notiz: „Skonto 2 % bis 10.12.2026“.
  func skonto(_ e: Datensatz) -> Skonto? {
    guard e.status != "BEZAHLT", e.art != "GUTSCHRIFT", let m = treffer(e.text("notiz"), "skonto\\s*:?\\s*(\\d+(?:[.,]\\d+)?)\\s*%\\s*bis\\s*(\\d{1,2})\\.(\\d{1,2})\\.(\\d{4})"),
      let p = Double(m[1].replacingOccurrences(of: ",", with: ".")), let t = Int(m[2]), let mo = Int(m[3]) else { return nil }
    return Skonto(prozent: p, bis: String(format: "%@-%02d-%02d", m[4], mo, t), cent: rundeCent(Double(eingangBrutto(e)) * p / 100))
  }
  /// Diese Woche zahlen: in 7 Tagen fällig oder das Skonto läuft ab.
  func zahlungsvorschlag() -> [(rechnung: Datensatz, skonto: Skonto?, betrag: Int)] {
    let bis = plusTage(heute(), 7)
    return alle("eingangsrechnungen").filter { $0.status != "BEZAHLT" && $0.art != "GUTSCHRIFT" }.compactMap { e in
      let k = skonto(e).flatMap { $0.bis >= heute() && $0.bis <= bis ? $0 : nil }, f = e.text("faelligAm")
      return k != nil || (!f.isEmpty && f <= bis) ? (e, k, eingangBrutto(e) - (k?.cent ?? 0)) : nil
    }.sorted { ($0.1?.bis ?? $0.0.text("faelligAm")) < ($1.1?.bis ?? $1.0.text("faelligAm")) }
  }
  /// Brutto aufteilen; unveränderte Beträge (gespeichert oder aus der E-Rechnung) bleiben auf den Cent genau.
  func speichereEingang(_ e: Datensatz, brutto: Int, prozent: Double, exakt: (netto: Int, mwst: Int)? = nil) {
    var e = e
    let netto = exakt.flatMap { $0.netto + $0.mwst == brutto ? $0.netto : nil } ?? rundeCent(Double(brutto) / (1 + prozent / 100))
    e.setze("firmaId", ""); e.setze("nettoCent", netto); e.setze("mwstCent", brutto - netto)
    e.setzeDatum("bezahltAm", e.status == "BEZAHLT" ? (e.text("bezahltAm").isEmpty ? heute() : e.text("bezahltAm")) : "")
    merke("eingangsrechnungen", e)
  }
  func eingangBezahlt(_ e: Datensatz) { var e = e; e.setze("status", "BEZAHLT"); e.setzeDatum("bezahltAm", heute()); merke("eingangsrechnungen", e) }

  // MARK: Externe Rechnungen

  /// Nicht hier geschriebene Rechnung bzw. Gutschrift des Auftraggebers (Gutschriftverfahren); zählt zum Umsatz.
  @discardableResult func externeRechnung(firma id: String, gutschriftverfahren gv: Bool, nummer: String, datum: String, faellig: String = "", netto: Int, mwst: Double, bezeichnung: String, von: String, bis: String, bezahlt: Bool) -> String {
    let bez = bezeichnung.trimmingCharacters(in: .whitespaces)
    var b = Datensatz([:])
    b.setzePositionen([Position(bez: bez.isEmpty ? (gv ? "Gutschrift des Auftraggebers" : "Externe Rechnung") : bez, einzelCent: netto)])
    b.setzeDatum("leistungVon", von); b.setzeDatum("leistungBis", bis.isEmpty ? von : bis); b.setzeDatum("bezahltAm", bezahlt ? datum : "")
    b.felder.merge(["extern": .bool(true), "gutschriftverfahren": .bool(gv), "nummer": .text(nummer.trimmingCharacters(in: .whitespaces)), "datum": .text(datum), "faelligAm": .text(faellig.isEmpty ? datum : faellig), "mwstProzent": .zahl(mwst),
      "status": .text(bezahlt ? "BEZAHLT" : "OFFEN"), "einleitung": .text(""), "schluss": .text(""), "bezahltCent": .zahl(bezahlt ? (Double(netto) * (1 + mwst / 100)).rounded(.toNearestOrAwayFromZero) : 0)]) { $1 }
    return neuerBeleg("RECHNUNG", firma: id, b.felder)
  }

  // MARK: Preise

  /// Gültiger Preis je Bezeichnung zum Stichtag (der jüngste mit „gültig ab“ ≤ Stichtag).
  func preiseZum(_ firmaId: String, _ stichtag: String) -> [Datensatz] {
    var beste: [String: Datensatz] = [:]
    for p in vonFirma("preise", firmaId) where p.text("gueltigAb") <= stichtag {
      let k = normal(p.text("bezeichnung"))
      if let alt = beste[k], (alt.text("gueltigAb"), alt.id) >= (p.text("gueltigAb"), p.id) { continue }
      beste[k] = p
    }
    return beste.values.sorted { deutsch($0.text("bezeichnung"), $1.text("bezeichnung")) }
  }
  func einsatzart(_ name: String) -> Datensatz? { alle("einsatzarten").first { normal($0.text("name")) == normal(name) } }
  /// Preis für den Namen der Tour, sofern er keine Einsatzart ist.
  func zielPreis(_ preise: [Datensatz], _ t: Datensatz) -> Datensatz? {
    t.text("name").isEmpty ? nil : preise.first { normal($0.text("bezeichnung")) == normal(t.text("name")) && einsatzart($0.text("bezeichnung")) == nil }
  }
  /// Preis für eine Einsatzart: gleicher Name, dann enthalten, sonst die einzige Tourpauschale.
  func artPreis(_ preise: [Datensatz], _ art: String) -> Datensatz? {
    let a = normal(art), bez = { (p: Datensatz) in normal(p.text("bezeichnung")) }
    if !a.isEmpty, let p = preise.first(where: { bez($0) == a }) ?? preise.first(where: { bez($0).contains(a) || (!bez($0).isEmpty && a.contains(bez($0))) }) { return p }
    let touren = preise.filter { ($0.text("bezeichnung") + " " + $0.text("einheit")).localizedCaseInsensitiveContains("tour") }
    return touren.count == 1 ? touren[0] : nil
  }
  func tourPreis(_ t: Datensatz) -> Datensatz? {
    let l = preiseZum(t.text("auftraggeberId"), t.text("datum")); return zielPreis(l, t) ?? artPreis(l, t.text("einsatzart"))
  }

  // MARK: Rechnung aus Touren

  /// Schon auf einer Rechnung? Nach einem Storno ohne Korrektur wieder abrechenbar.
  func abgerechnet(_ t: Datensatz) -> Bool {
    guard let b = beleg(t.text("belegId")) else { return false }
    return !(b.status == "STORNIERT" && b.text("ersetztDurch").isEmpty)
  }
  func offeneTouren(_ f: Datensatz, _ von: String = "", _ bis: String = "9999") -> [Datensatz] { tourenVonFirma(f, von, bis).filter { gefahren($0) && !abgerechnet($0) } }
  func tourGruppen(_ f: Datensatz, von: String, bis: String, _ wie: Aufteilung) -> [TourGruppe] {
    let preise = preiseZum(f.id, bis)
    var gruppen: [String: [Datensatz]] = [:]
    for t in offeneTouren(f, von, bis) {
      let k: String
      switch wie {
      case .einzeln: k = t.id
      case .tour: k = [t.text("tourNr"), t.text("name"), t.text("einsatzart")].joined(separator: "|")
      case .art: k = zielPreis(preise, t).map { "Z|" + $0.id } ?? t.text("einsatzart")
      }
      gruppen[k, default: []].append(t)
    }
    return gruppen.map { k, l in
      let touren = l.sorted { ($0.text("datum"), $0.cent("reihenfolge")) < ($1.text("datum"), $1.cent("reihenfolge")) }, t = touren[0], art = t.text("einsatzart"), zp = zielPreis(preise, t)
      let bez = zeile([t.text("tourNr").isEmpty ? "" : "Tour " + t.text("tourNr"), t.text("name")], " – ") + (art.isEmpty ? "" : " (\(art))")
      let text = wie == .einzeln ? zeile([datumText(t.text("datum")), bez.isEmpty ? "Tour" : bez]) : wie == .tour ? (bez.isEmpty ? "Touren" : bez) : art.isEmpty ? "Touren" : art
      let tage = wie == .tour ? Set(touren.map { $0.text("datum") }).sorted().map { "\($0.suffix(2)).\($0.dropFirst(5).prefix(2))." }.joined(separator: ", ") : ""
      return TourGruppe(id: k, art: art, text: text, tage: tage, touren: touren, ziel: zp != nil, preisId: (zp ?? artPreis(preise, art))?.id ?? "")
    }.sorted { a, b in
      let r = { (g: TourGruppe) in (g.touren[0].text("datum"), g.touren[0].cent("reihenfolge")) }
      return wie == .einzeln && r(a) != r(b) ? r(a) < r(b) : deutsch(a.text, b.text)
    }
  }
  func position(_ g: TourGruppe, _ wie: Aufteilung) -> Position {
    let p = satz("preise", g.preisId), name = p?.text("bezeichnung") ?? ""
    let bez = wie != .art || p == nil ? g.text : name + (normal(name) == normal(g.art) || g.art.isEmpty || g.ziel ? "" : " – \(g.art)")
    return Position(bez: bez, einheit: zeile([p?.text("einheit") ?? "", g.tage]), menge: Double(g.touren.count), einzelCent: p?.cent("betragCent") ?? 0)
  }
  /// Legt den Entwurf an und markiert die Touren als abgerechnet.
  @discardableResult func rechnungAusTouren(_ f: Datensatz, von: String, bis: String, _ gruppen: [TourGruppe], _ wie: Aufteilung, monatlich: Bool = false) -> String {
    let zt = "\(datumText(von)) – \(datumText(bis))", touren = gruppen.flatMap(\.touren)
    var b = Datensatz([:]); b.setzePositionen(gruppen.map { var p = position($0, wie); if monatlich, p.einheit.isEmpty { p.einheit = "je Tour" }; return p })
    b.setze("notiz", "\(monatlich ? "Monatsabrechnung aus der" : "Aus der") Tourenplanung: \(zt) (\(touren.count) Touren)")
    b.setze("einleitung", "für unsere Leistungen im Zeitraum \(zt) erlauben wir uns, wie folgt zu berechnen:")
    let id = neuerBeleg("RECHNUNG", firma: f.id, b.felder)
    for var t in touren { t.setze("belegId", id); merke("touren", t) }
    return id
  }
  /// Firmen mit offenen Touren im Zeitraum – Vorschau der Monatsabrechnung.
  func monatsabrechnung(von: String, bis: String) -> [(firma: Datensatz, gruppen: [TourGruppe], netto: Int, ohnePreis: Int)] {
    firmen.compactMap { f in
      let g = tourGruppen(f, von: von, bis: bis, .art)
      return g.isEmpty ? nil : (f, g, g.reduce(0) { $0 + position($1, .art).summe }, g.filter { $0.preisId.isEmpty }.count)
    }
  }

  // MARK: Buchhaltung

  /// Rechnungsausgangsbuch für den Steuerberater; stornierte Belege mit Gegenbuchung (Summe 0).
  func buchhaltungCsv(von: String, bis: String) -> String {
    let zahl = { (c: Int) in geldOhneSymbol(c) }
    var l = [["Belegdatum", "Belegnummer", "Kunde", "Kundennummer", "Buchungstext", "Netto", "USt-Satz", "USt", "Brutto", "Soll/Haben", "Erlöskonto", "Debitor", "Status", "Bezahlt am", "Bezahlt"]]
    for b in alle("belege").filter({ ["RECHNUNG", "GUTSCHRIFT"].contains($0.art) && $0.status != "ENTWURF" && $0.text("datum") >= von && $0.text("datum") <= bis }).sorted(by: { ($0.text("datum"), $0.nummer) < ($1.text("datum"), $1.nummer) }) {
      let s = b.summen, f = firma(b.text("firmaId")), kunde = f?.text("name") ?? "", nr = f?.text("kundennummer") ?? "", vz = b.art == "GUTSCHRIFT" ? -1 : 1
      let text = "\(b.artName) \(b.nummer) \(kunde)".trimmingCharacters(in: .whitespaces)
      let buchung = { (v: Int, t: String) in [datumText(b.text("datum")), b.nummer, kunde, nr, t, zahl(v * s.netto), zahlText(b.mwstProzent), zahl(v * s.mwst), zahl(v * s.brutto), "S", self.einstellung("erloeskonto", "8400"),
        nr.isEmpty ? self.einstellung("debitor", "10000") : nr, self.marke(b).text, datumText(b.text("bezahltAm")), zahl(b.cent("bezahltCent"))] }
      l.append(buchung(vz, text)); if b.status == "STORNIERT" { l.append(buchung(-vz, "Storno " + text)) }
    }
    return csv(l)
  }

  // MARK: Tankbelege

  /// Tankbeleg aus erkanntem Text. unsicher = bitte prüfen; die Texterkennung liest „l“ oft als 1 oder I.
  func tankbelegLesen(_ text: String) -> Tankbeleg {
    let zeilen = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }, t = zeilen.joined(separator: "\n")
    let zahl = { (x: String) in Double(x.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")) ?? 0 }
    var r = Tankbeleg()
    for m in alleTreffer(t, "\\b(\\d{1,2})[./-](\\d{1,2})[./-](\\d{4}|\\d{2})\\b") {
      guard let tag = Int(m[1]), let mo = Int(m[2]), let j = Int(m[3]), (1...31).contains(tag), (1...12).contains(mo) else { continue }
      let d = String(format: "%04d-%02d-%02d", j < 100 ? 2000 + j : j, mo, tag)
      if d <= heute(), d >= plusTage(heute(), -730) { r.datum = d; break }
    }
    if r.datum.isEmpty { r.unsicher.insert("datum") }
    let steuer = "mwst|ust\\b|netto|steuer", betraege = { (z: String) in alleTreffer(z, "(\\d{1,4}(?:\\.\\d{3})*,\\d{2})(?!\\d)").map { rundeCent(zahl($0[1]) * 100) } }
    var betrag = zeilen.filter { treffer($0, "summe|gesamt|betrag|zu zahlen|total|kartenzahlung|ec-?karte") != nil && treffer($0, steuer) == nil }.flatMap(betraege).max()
    if betrag == nil { r.unsicher.insert("betrag"); betrag = zeilen.filter { treffer($0, steuer + "|eur/l|/l\\b") == nil }.flatMap(betraege).max() }
    if let betrag { r.betrag = geldOhneSymbol(betrag) }
    // „*Zp 04  80,91 l“ – mehrere Zapfsäulen auf einem Bon addieren
    let zp = alleTreffer(t, "\\bZp\\s*\\d{1,2}\\s+(\\d{1,4},\\d{2,3})\\s*[l1|I]").map { zahl($0[1]) }
    let liter = !zp.isEmpty ? zp.reduce(0, +) : (treffer(t, "(\\d{1,4},\\d{2,3})\\s*(?:l|ltr|liter|1|i|\\|)\\b(?!\\s*\\d)") ?? zeilen.first { treffer($0, "liter|menge") != nil }.flatMap { treffer($0, "(\\d{1,4},\\d{2,3})") }).map { zahl($0[1]) }
    if let liter {
      r.liter = literText(liter)
      if let betrag, liter > 0, !(0.8...3.5).contains(Double(betrag) / 100 / liter) { r.unsicher.insert("liter") }
    } else { r.unsicher.insert("liter") }
    if let gross = try? NSRegularExpression(pattern: "\\b([A-ZÄÖÜ]{1,3})[\\s-]+([A-Z]{1,2})[\\s-]?(\\d{1,4}[EH]?)\\b") {
      r.kennzeichen = gross.matches(in: t, range: NSRange(t.startIndex..., in: t)).lazy.compactMap { Range($0.range, in: t).flatMap { self.fahrzeug(kz: String(t[$0])) } }.first?.text("kennzeichen") ?? ""
    }
    r.km = treffer(t, "(?:km[- ]?stand|kilometer(?:stand)?)\\D{0,10}(\\d{3,7})")?[1] ?? ""
    r.nummer = (treffer(t, "(?:beleg|bon|rechnungs?|quittungs?)[- ]?(?:[nh]r|nummer)\\.?,?\\s*[:#]?\\s*(\\d[\\d/-]{1,30}\\d)") ?? alleTreffer(t, "^#(\\d{3,})\\s+\\d{1,2}\\.\\d{1,2}\\.").first)?[1] ?? ""
    if r.nummer.isEmpty { r.unsicher.insert("nummer") }
    r.ort = [zeilen.prefix(6).joined(separator: " "), t].lazy.compactMap { b in tankstellen.first { treffer(b, "\\b\($0)\\b") != nil } }.first ?? String((zeilen.first ?? "").prefix(40))
    return r
  }
  /// Eingabefehler eines Belegs (Feldnamen); leer = kann gespeichert werden.
  func tankFehler(_ b: Tankbeleg) -> Set<String> {
    var f: Set<String> = []
    if geldLesen(b.betrag) ?? 0 <= 0 { f.insert("betrag") }
    if !b.liter.isEmpty, mengeLesen(b.liter) ?? 0 <= 0 { f.insert("liter") }
    if !b.km.isEmpty, Int(b.km.filter { !". ".contains($0) }) ?? -1 < 0 { f.insert("km") }
    if !b.kennzeichen.isEmpty, fahrzeug(kz: b.kennzeichen) == nil { f.insert("kennzeichen") }
    if alsDatum(b.datum) == nil { f.insert("datum") }
    return f
  }
  /// Mit Kennzeichen in die Fahrzeugakte, sonst als bezahlte Ausgabe „Kraftstoff“. @return Kennung, an die der Beleg gehängt wird
  @discardableResult func speichereTankbeleg(_ b: Tankbeleg, mitScan: Bool = false, vermerk: String = "") -> String {
    let betrag = geldLesen(b.betrag) ?? 0, liter = mengeLesen(b.liter), ort = b.ort.trimmingCharacters(in: .whitespaces)
    if let z = fahrzeug(kz: b.kennzeichen) {
      var e = Datensatz(["id": .text(kennung()), "fahrzeugId": .text(z.id), "art": .text("TANKEN"), "datum": .text(b.datum), "betragCent": .zahl(Double(betrag)), "werkstatt": .text(ort),
        "text": .text(zeile([b.nummer.isEmpty ? "" : "Beleg-Nr. \(b.nummer)", mitScan ? "Gescannter Beleg bei den Dokumenten" : "", vermerk]))])
      e.felder["kmStand"] = Int(b.km.filter { !". ".contains($0) }).map { .zahl(Double($0)) } ?? .null
      e.felder["menge"] = liter.map { .zahl(($0 * 100).rounded()) } ?? .null
      speichereFahrzeugEintrag(e); return z.id
    }
    var e = Datensatz(["id": .text(kennung()), "art": .text("RECHNUNG"), "lieferant": .text(ort.isEmpty ? "Tankstelle" : ort), "nummer": .text(b.nummer), "datum": .text(b.datum), "faelligAm": .null, "kategorie": .text("KRAFTSTOFF"),
      "status": .text("BEZAHLT"), "bezahltAm": .text(b.datum), "iban": .text(""), "eRechnung": .bool(false)])
    e.setze("notiz", zeile([liter.map { literText($0) + " l" } ?? "", vermerk]))
    speichereEingang(e, brutto: betrag, prozent: 19); return e.id
  }
}
