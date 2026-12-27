import Foundation

// Angebote, Rechnungen, Gutschriften – gleiche Regeln wie web/index.html, Abschnitt „Angebote, Rechnungen, Zahlstatus“.
// tests: paritaet.json hält die Ergebnisse der Web-App fest, damit beide Apps gleich rechnen.

public struct Position: Equatable, Sendable {
  public var bez = "", einheit = "", menge = 1.0, einzelCent = 0
  public init(bez: String = "", einheit: String = "", menge: Double = 1, einzelCent: Int = 0) { self.bez = bez; self.einheit = einheit; self.menge = menge; self.einzelCent = einzelCent }
  public var summe: Int { rundeCent(menge * Double(einzelCent)) }
}
public struct Summen: Equatable, Sendable { public let netto, mwst, brutto: Int }

/// Halbe Cent immer weg von der Null; der kleine Zuschlag gleicht Rechenungenauigkeit aus (1,15 × 50 ergibt 57,49999…).
/// shortcut: genau bis etwa 1 Mio. € je Position, darüber mit ganzen Zahlen rechnen. Gleich in web/index.html.
public func rundeCent(_ x: Double) -> Int { x.isFinite && abs(x) < 1e15 ? Int((x + (x < 0 ? -1e-7 : 1e-7)).rounded(.toNearestOrAwayFromZero)) : 0 }

public let mahnstufen = ["Zahlungserinnerung", "1. Mahnung", "2. Mahnung", "Letzte Mahnung"]
public let artNamen = ["ANGEBOT": "Angebot", "RECHNUNG": "Rechnung", "GUTSCHRIFT": "Gutschrift"]
public enum Farbe: Sendable { case grau, blau, gelb, gruen, rot }

public extension Datensatz {
  var art: String { text("art") }
  var status: String { text("status") }
  var nummer: String { text("nummer") }
  var artName: String { artNamen[art] ?? "Rechnung" }
  var mwstProzent: Double { zahl("mwstProzent") ?? 19 }
  var positionen: [Position] {
    guard let l = try? JSONSerialization.jsonObject(with: Data(text("positionen").utf8)) as? [[String: Any]] else { return [] }
    func z(_ w: Any?) -> Double { (w as? NSNumber)?.doubleValue ?? (w as? String).flatMap(Double.init) ?? 0 }
    return l.map { Position(bez: $0["bez"] as? String ?? "", einheit: $0["einheit"] as? String ?? "", menge: z($0["menge"]), einzelCent: rundeCent(z($0["einzelCent"]))) }
  }
  mutating func setzePositionen(_ l: [Position]) {
    let j = l.map { ["bez": $0.bez, "einheit": $0.einheit, "menge": Wert.zahl($0.menge).any, "einzelCent": $0.einzelCent] as [String: Any] }
    if let d = try? JSONSerialization.data(withJSONObject: j, options: .withoutEscapingSlashes) { setze("positionen", String(decoding: d, as: UTF8.self)) }
  }
  var summen: Summen {
    let netto = positionen.reduce(0) { $0 + $1.summe }, mwst = rundeCent(Double(netto) * mwstProzent / 100)
    return Summen(netto: netto, mwst: mwst, brutto: netto + mwst)
  }
}

public enum BelegFilter: String, CaseIterable, Identifiable, Sendable {
  case offen = "Offen", ueberfaellig = "Überfällig", bezahlt = "Bezahlt", entwuerfe = "Entwürfe", angebote = "Angebote", gutschriften = "Gutschriften", alle = "Alle Belege", storniert = "Storniert"
  public var id: String { rawValue }
}

@MainActor public extension Stand {
  // MARK: Lesen

  func beleg(_ id: String) -> Datensatz? { satz("belege", id) }
  func firma(_ id: String) -> Datensatz? { satz("auftraggeber", id) }
  func firmaName(_ id: String) -> String {
    guard let f = firma(id) else { return "(Firma gelöscht)" }
    return [f.text("name"), f.text("rechtsform")].filter { !$0.isEmpty }.joined(separator: " ")
  }
  var firmen: [Datensatz] { alle("auftraggeber").sorted { $0.text("name").localizedStandardCompare($1.text("name")) == .orderedAscending } }
  func vonFirma(_ tabelle: String, _ id: String) -> [Datensatz] { mitFeld(tabelle, "firmaId", id) }
  func einstellung(_ k: String, _ vorgabe: String = "") -> String { let w = einstellungen[k] ?? ""; return w.isEmpty ? vorgabe : w }

  func gutschriftenZu(_ r: Datensatz) -> [Datensatz] {
    let belege = tabellen["belege"] ?? [:] // auch bei gefülltem Zwischenspeicher lesen, sonst bemerkt SwiftUI Änderungen nicht
    if gutschriftenJeRechnung == nil {
      gutschriftenJeRechnung = Dictionary(grouping: belege.values.filter { $0.art == "GUTSCHRIFT" && !$0.geloescht && !["ENTWURF", "STORNIERT"].contains($0.status) }) { $0.text("bezug") }
    }
    return (gutschriftenJeRechnung?[r.id] ?? []).sorted { $0.nummer < $1.nummer }
  }
  func gutgeschrieben(_ r: Datensatz) -> Int { gutschriftenZu(r).reduce(0) { $0 + abs($1.summen.brutto) } }
  /// Was der Kunde insgesamt zahlen muss: Rechnungsbetrag abzüglich Gutschriften.
  func zuZahlen(_ b: Datensatz) -> Int { max(0, b.summen.brutto - (b.art == "RECHNUNG" ? gutgeschrieben(b) : 0)) }
  func offen(_ b: Datensatz) -> Int { b.art == "GUTSCHRIFT" ? 0 : max(0, b.summen.brutto - b.cent("bezahltCent") - (b.art == "RECHNUNG" ? gutgeschrieben(b) : 0)) }
  func zahlStatus(_ b: Datensatz) -> String { b.cent("bezahltCent") <= 0 ? "OFFEN" : b.cent("bezahltCent") >= zuZahlen(b) ? "BEZAHLT" : "TEILBEZAHLT" }
  func istOffen(_ b: Datensatz) -> Bool { b.art == "RECHNUNG" && ["OFFEN", "TEILBEZAHLT"].contains(b.status) && offen(b) > 0 }
  func istUeberfaellig(_ b: Datensatz) -> Bool { !b.text("faelligAm").isEmpty && b.text("faelligAm") < heute() && istOffen(b) }

  /// Umsatz netto: Rechnungen minus Gutschriften, ohne Entwürfe und Stornos.
  func umsatz(_ b: Datensatz) -> Int {
    guard ["RECHNUNG", "GUTSCHRIFT"].contains(b.art), !["ENTWURF", "STORNIERT"].contains(b.status), b.text("datum") >= einstellung("finanzAb") else { return 0 }
    if b.art == "RECHNUNG" { return b.summen.netto }
    return beleg(b.text("bezug"))?.status == "STORNIERT" ? 0 : -abs(b.summen.netto)
  }

  func marke(_ b: Datensatz) -> (text: String, farbe: Farbe) {
    if b.art == "RECHNUNG", ["OFFEN", "TEILBEZAHLT"].contains(b.status), offen(b) == 0, gutgeschrieben(b) != 0 { return ("Gutgeschrieben", .grau) }
    if b.art == "GUTSCHRIFT", b.status == "OFFEN" { return ("Erstellt", .blau) }
    if b.art == "GUTSCHRIFT", b.status == "BEZAHLT" { return ("Ausgezahlt / verrechnet", .gruen) }
    if istUeberfaellig(b) { let m = b.cent("mahnstufe"); return ("Überfällig" + (m > 0 ? " · " + mahnstufen[min(m, 4) - 1] : ""), .rot) }
    switch b.status {
    case "ENTWURF": return ("Entwurf", .grau)
    case "TEILBEZAHLT": return ("Teilbezahlt", .gelb)
    case "BEZAHLT": return ("Bezahlt", .gruen)
    case "STORNIERT": return ("Storniert", .grau)
    case "ANGENOMMEN": return ("Angenommen", .gruen)
    case "ABGELEHNT": return ("Abgelehnt", .rot)
    default: return ("Offen", .blau)
    }
  }

  func belege(_ f: BelegFilter, suche: String = "") -> [Datensatz] {
    let s = suche.trimmingCharacters(in: .whitespaces)
    return alle("belege").filter { b in
      if !s.isEmpty { return ([b.nummer, firmaName(b.text("firmaId")), b.text("notiz")] + b.positionen.map(\.bez)).joined(separator: " ").localizedCaseInsensitiveContains(s) }
      switch f {
      case .offen: return istOffen(b)
      case .ueberfaellig: return istUeberfaellig(b)
      case .bezahlt: return b.status == "BEZAHLT"
      case .entwuerfe: return b.status == "ENTWURF"
      case .angebote: return b.art == "ANGEBOT"
      case .gutschriften: return b.art == "GUTSCHRIFT"
      case .alle: return b.status != "STORNIERT"
      case .storniert: return b.status == "STORNIERT"
      }
    }.sorted { ($0.text("datum"), $0.nummer) > ($1.text("datum"), $1.nummer) }
  }

  func naechsteNummer(_ art: String, jahr: String = String(heute().prefix(4))) -> String {
    let praefix = "\(art == "RECHNUNG" ? "R" : art == "ANGEBOT" ? "A" : "G")\(jahr)-"
    let vergeben = Set(alle("belege").compactMap { $0.nummer.hasPrefix(praefix) ? Int($0.nummer.dropFirst(praefix.count)) : nil })
    var n = max(1, Int(einstellung(art == "RECHNUNG" ? "startRechnung" : art == "ANGEBOT" ? "startAngebot" : "startGutschrift")) ?? 1)
    while vergeben.contains(n) { n += 1 }
    return praefix + String(format: "%04d", n)
  }
  func zahlungsziel(_ firmaId: String) -> Int {
    [firma(firmaId)?.text("zahlungszielTage") ?? "", einstellung("zahlungsziel")].compactMap(Int.init).first { $0 > 0 } ?? 14
  }
  func rechnungsAdresse(_ firmaId: String) -> Datensatz? {
    let l = vonFirma("adressen", firmaId).sorted { $0.id < $1.id }
    return l.first { $0.art == "RECHNUNG" } ?? l.first { $0.art == "HAUPTSITZ" } ?? l.first
  }
  func bankverbindung(_ firmaId: String) -> (bank: String, iban: String, bic: String, abweichend: Bool) {
    if let f = firma(firmaId) {
      let iban = f.text("rechnungIban").trimmingCharacters(in: .whitespaces)
      if !iban.isEmpty { return (f.text("rechnungBank"), iban, f.text("rechnungBic"), true) }
    }
    return (einstellung("bank"), einstellung("iban"), einstellung("bic"), false)
  }
  func rechnungsKontakt(_ firmaId: String, mitMail: Bool = false) -> Datensatz? {
    vonFirma("ansprechpartner", firmaId).sorted { $0.text("name").localizedStandardCompare($1.text("name")) == .orderedAscending }
      .first { $0.text("thema").range(of: "abrechn|buchhalt|rechnung", options: [.regularExpression, .caseInsensitive]) != nil && (!mitMail || !$0.text("email").isEmpty) }
  }
  func leistungszeitraum(_ b: Datensatz) -> (von: String, bis: String)? {
    let q = !b.text("leistungVon").isEmpty ? b : b.art == "GUTSCHRIFT" ? beleg(b.text("bezug")) : nil
    guard let q, !q.text("leistungVon").isEmpty else { return nil }
    return (q.text("leistungVon"), max(q.text("leistungBis"), q.text("leistungVon")))
  }

  // MARK: Ändern

  /// Inhalt nur im Entwurf änderbar: Was beim Kunden ist, wird korrigiert statt still geändert. (Erfasste externe Rechnungen sind nur ein Merkposten.)
  func bearbeitbar(_ b: Datensatz) -> Bool { b.status == "ENTWURF" || (b.wahr("extern") && b.status != "STORNIERT") }

  @discardableResult func neuerBeleg(_ art: String, firma id: String, _ extra: [String: Wert] = [:]) -> String {
    let rechnung = art == "RECHNUNG"
    var b = Datensatz(["id": .text(UUID().uuidString.lowercased()), "firmaId": .text(id), "art": .text(art), "nummer": .text(naechsteNummer(art)), "datum": .text(heute()),
      "faelligAm": .text(plusTage(heute(), rechnung ? zahlungsziel(id) : 30)), "status": .text("ENTWURF"), "positionen": .text("[]"), "mwstProzent": .zahl(Double(einstellung("mwst")) ?? 19),
      "bezahltCent": .zahl(0), "bezahltAm": .null, "mahnstufe": .zahl(0), "bezug": .text(""), "notiz": .text(""), "fallId": .text(""),
      "einleitung": .text(rechnung ? "für unsere Leistungen erlauben wir uns, wie folgt zu berechnen:" : "vielen Dank für Ihre Anfrage. Gern bieten wir Ihnen an:"),
      "schluss": .text(rechnung ? "Bitte überweisen Sie den Betrag bis zum {FAELLIG} ohne Abzug." : "Das Angebot gilt 30 Tage. Wir freuen uns auf Ihren Auftrag.")])
    b.felder.merge(extra) { $1 }
    merke("belege", b); return b.id
  }

  func speichereBeleg(_ b: Datensatz) {
    var b = b
    // Korrekturrechnung wird wirksam, sobald sie herausgeht: die alte Rechnung gilt dann als storniert.
    if b.art == "RECHNUNG", !b.text("korrekturVon").isEmpty, beleg(b.id)?.status ?? "ENTWURF" == "ENTWURF", !["ENTWURF", "STORNIERT"].contains(b.status) { b = korrekturWirksam(b) }
    merke("belege", b)
  }
  private func korrekturWirksam(_ k: Datensatz) -> Datensatz {
    guard var alt = beleg(k.text("korrekturVon")), alt.status != "STORNIERT" else { return k }
    let gutschriften = gutschriftenZu(alt)
    alt.setze("status", "STORNIERT"); alt.setze("ersetztDurch", k.id); merke("belege", alt)
    for var g in gutschriften { g.setze("bezug", k.id); merke("belege", g) }
    haengeTourenUm(von: alt.id, nach: k.id)
    vermerke(k, "Rechnung \(alt.nummer) durch Korrekturrechnung \(k.nummer) ersetzt (storniert)")
    var neu = k; neu.setze("bezahltCent", alt.cent("bezahltCent")); neu.setzeDatum("bezahltAm", alt.text("bezahltAm")); neu.setze("status", zahlStatus(neu))
    return neu
  }
  private func haengeTourenUm(von: String, nach: String) {
    for var t in alle("touren") where t.text("belegId") == von { t.setze("belegId", nach); merke("touren", t) }
  }
  /// Eintrag in der Kontakthistorie der Firma.
  func vermerke(_ b: Datensatz, _ text: String, am: String = heute()) {
    merke("aktivitaeten", Datensatz(["id": .text(UUID().uuidString.lowercased()), "firmaId": .text(b.text("firmaId")), "datum": .text(am), "art": .text("SONSTIGES"), "kontakt": .text(""), "text": .text(text)]))
  }

  func zahlung(_ b: Datensatz, cent: Int, am: String) {
    var neu = b; neu.setze("bezahltCent", b.cent("bezahltCent") + cent); neu.setzeDatum("bezahltAm", am)
    neu.setze("status", neu.cent("bezahltCent") >= zuZahlen(b) ? "BEZAHLT" : "TEILBEZAHLT")
    speichereBeleg(neu)
    vermerke(b, "Zahlung \(geld(cent)) zu \(b.nummer) erhalten\(neu.status == "BEZAHLT" ? " – vollständig bezahlt" : "")", am: am)
  }
  func versendet(_ b: Datensatz, wie: String) {
    var neu = b; neu.setze("status", "OFFEN"); speichereBeleg(neu)
    vermerke(b, "\(b.artName) \(b.nummer) als versendet markiert (\(wie))")
  }
  /// voll = alle Positionen (Storno per Gutschrift), sonst leer zum Ausfüllen
  func gutschrift(_ r: Datensatz, voll: Bool) -> String {
    neuerBeleg("GUTSCHRIFT", firma: r.text("firmaId"), ["positionen": .text(voll ? r.text("positionen") : "[]"), "mwstProzent": .zahl(r.mwstProzent), "unterzeichner": .text(r.text("unterzeichner")),
      "bezug": .text(r.id), "fallId": .text(r.text("fallId")), "faelligAm": .text(plusTage(heute(), 14)),
      "einleitung": .text("zu unserer Rechnung \(r.nummer) vom \(datumText(r.text("datum"))) schreiben wir Ihnen \(voll ? "den vollen Betrag" : "folgende Beträge") gut:"),
      "schluss": .text("Den Betrag verrechnen wir mit offenen Forderungen bzw. überweisen ihn auf Ihr Konto.")])
  }
  func korrektur(_ r: Datensatz) -> String {
    var extra: [String: Wert] = [:]
    for k in ["positionen", "unterzeichner", "fallId", "bestellnummer", "leistungVon", "leistungBis", "bezug", "notiz", "schluss", "mwstProzent"] { if let w = r.felder[k] { extra[k] = w } }
    extra["korrekturVon"] = .text(r.id)
    extra["einleitung"] = .text("diese Rechnung ersetzt unsere Rechnung \(r.nummer) vom \(datumText(r.text("datum"))), die hiermit storniert wird. Für unsere Leistungen berechnen wir:")
    return neuerBeleg("RECHNUNG", firma: r.text("firmaId"), extra)
  }
  func zuRechnung(_ a: Datensatz) -> String {
    let id = neuerBeleg("RECHNUNG", firma: a.text("firmaId"), ["positionen": .text(a.text("positionen")), "mwstProzent": .zahl(a.mwstProzent), "unterzeichner": .text(a.text("unterzeichner")), "bezug": .text(a.id), "fallId": .text(a.text("fallId"))])
    setzeStatus(a, "ANGENOMMEN"); return id
  }
  func setzeStatus(_ b: Datensatz, _ status: String) { var neu = b; neu.setze("status", status); speichereBeleg(neu) }
  func ausgezahlt(_ g: Datensatz) { var neu = g; neu.setze("status", "BEZAHLT"); neu.setzeDatum("bezahltAm", heute()); neu.setze("bezahltCent", max(0, g.summen.brutto)); speichereBeleg(neu) }

  /// Die Korrekturrechnung, die diese Rechnung ersetzt hat und noch gilt.
  func ersetztDurch(_ b: Datensatz) -> Datensatz? { beleg(b.text("ersetztDurch")).flatMap { $0.status == "STORNIERT" ? nil : $0 } }
  func darfZurueckAufEntwurf(_ b: Datensatz) -> Bool { b.cent("bezahltCent") <= 0 && gutschriftenZu(b).isEmpty && ersetztDurch(b) == nil && !b.wahr("extern") }

  /// Status, Zahlung und Mahnstufe von Hand berichtigen; wird im Verlauf der Firma vermerkt. status „GUELTIG“ = aus dem Zahlstand.
  @discardableResult func berichtigen(_ b: Datensatz, status: String, bezahlt: Int, am: String, mahnstufe: Int, grund: String) -> Bool {
    var neu = b
    let betrag = status == "ENTWURF" || b.art == "ANGEBOT" ? 0 : b.art == "GUTSCHRIFT" ? (status == "BEZAHLT" ? max(0, b.summen.brutto) : 0) : bezahlt
    neu.setze("bezahltCent", betrag); neu.setzeDatum("bezahltAm", betrag > 0 ? (am.isEmpty ? heute() : am) : "")
    neu.setze("mahnstufe", status == "ENTWURF" ? 0 : mahnstufe)
    neu.setze("status", status == "GUELTIG" ? zahlStatus(neu) : status)
    if neu.status != "STORNIERT", ersetztDurch(b) == nil, !b.text("ersetztDurch").isEmpty { neu.setze("ersetztDurch", "") }
    let vorher = marke(b).text
    speichereBeleg(neu)
    let nachher = beleg(b.id).map { marke($0).text } ?? "", grund = grund.trimmingCharacters(in: .whitespaces)
    var teile: [String] = []
    if vorher != nachher { teile.append("Status \(vorher) → \(nachher)") }
    if b.cent("bezahltCent") != betrag { teile.append("bezahlt \(geld(b.cent("bezahltCent"))) → \(geld(betrag))") }
    if b.cent("mahnstufe") != neu.cent("mahnstufe") { teile.append("Mahnstufe \(b.cent("mahnstufe")) → \(neu.cent("mahnstufe"))") }
    if !teile.isEmpty { vermerke(b, "\(b.artName) \(b.nummer) berichtigt: \(teile.joined(separator: ", "))\(grund.isEmpty ? "" : " – " + grund)") }
    return !teile.isEmpty
  }

  /// Entwürfe und stornierte Belege, die nie herausgingen und an denen nichts hängt.
  func loeschbar(_ b: Datensatz) -> Bool {
    if b.status == "ENTWURF" { return true }
    guard b.status == "STORNIERT", b.art != "ANGEBOT", !b.wahr("extern"), b.text("ersetztDurch").isEmpty, b.cent("bezahltCent") <= 0 else { return false }
    let versandt = vonFirma("aktivitaeten", b.text("firmaId")).contains { $0.text("text").contains(b.nummer) && $0.text("text").range(of: "^E-Mail gesendet|als versendet markiert", options: .regularExpression) != nil }
    return !versandt && !alle("belege").contains { $0.text("korrekturVon") == b.id || $0.text("bezug") == b.id }
  }
  func loesche(_ b: Datensatz) { haengeTourenUm(von: b.id, nach: ""); entferne("belege", b) }
}
