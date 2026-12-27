import Foundation

// Tourenplanung – Regeln wie in web/index.html, Abschnitt „Tourenplanung“.

public let tourStatus = [Option("GEPLANT", "geplant"), Option("UNTERWEGS", "unterwegs", .blau), Option("ERLEDIGT", "erledigt", .gruen), Option("PROBLEM", "Problem", .rot), Option("STORNIERT", "storniert")]
public let stoppArten = [Option("LIEFERUNG", "Lieferung"), Option("ABHOLUNG", "Abholung"), Option("MONTAGE", "Montage"), Option("SONSTIGES", "Sonstiges")]
public let beifahrerMax = 5
public let stoppFelder = [Feld("art", "Art", .wahl(stoppArten)), Feld("kundeName", "Kunde"), Feld("kundeTelefon", "Telefon"), Feld("kundeEmail", "E-Mail"), Feld("adresse", "Adresse"), Feld("zeitfenster", "Zeitfenster"),
  Feld("auftragNr", "Auftrags-Nr."), Feld("betragCent", "Nachnahme", .geld, hilfe: "wird für den Auftraggeber kassiert"), Feld("notiz", "Notiz", .lang)]
public let einsatzartFelder = [Feld("name", "Name", pflicht: true, hilfe: "z. B. Montage, Lieferung"), Feld("beifahrer", "Beifahrer", .zahl), Feld("monteurNoetig", "Monteur nötig", .ja(false)), Feld("notiz", "Notiz", .lang)]

public func beifahrer(_ t: Datensatz) -> [String] { t.text("beifahrerIds").split(separator: ",").map(String.init) }
/// Fahrer und Beifahrer einer Tour (Kennungen).
public func team(_ t: Datensatz) -> [String] { (t.text("fahrerId").isEmpty ? [] : [t.text("fahrerId")]) + beifahrer(t) }
/// Mit Fahrzeug und Fahrer, nicht storniert.
public func gefahren(_ t: Datensatz) -> Bool { !t.text("kennzeichen").isEmpty && !t.text("fahrerId").isEmpty && t.status != "STORNIERT" }
public func adresseText(_ a: Datensatz) -> String { zeile([a.text("strasse"), zeile([a.text("plz"), a.text("ort")], " ")], ", ") }
public struct Freie: Sendable { public let personal, abwesend, fahrzeuge, werkstatt: [Datensatz] }

@MainActor public extension Stand {
  func touren(am tag: String) -> [Datensatz] { mitFeld("touren", "datum", tag).sorted { ($0.cent("reihenfolge"), $0.id) < ($1.cent("reihenfolge"), $1.id) } }
  func firmaWeg(_ t: Datensatz) -> Bool { !t.text("auftraggeberId").isEmpty && firma(t.text("auftraggeberId")) == nil }
  func auftraggeberName(_ t: Datensatz) -> String { firma(t.text("auftraggeberId"))?.text("name") ?? t.text("auftraggeber") }
  func tourText(_ t: Datensatz) -> String {
    zeile([t.text("tourNr").isEmpty ? "" : "Tour " + t.text("tourNr"), auftraggeberName(t), t.text("name"), t.text("uhrzeit").isEmpty ? "" : "ab " + t.text("uhrzeit"), t.text("einsatzart")])
  }
  func tourenVonFirma(_ f: Datensatz, _ von: String = "", _ bis: String = "9999") -> [Datensatz] {
    (mitFeld("touren", "auftraggeberId", f.id) + mitFeld("touren", "auftraggeberId", "").filter { normal($0.text("auftraggeber")) == normal(f.text("name")) }).filter { $0.text("datum") >= von && $0.text("datum") <= bis }
  }
  func touren(fahrzeug z: Datensatz, _ von: String = "", _ bis: String = "9999") -> [Datensatz] {
    let k = kzNormal(z.text("kennzeichen"))
    return (gepuffert("tourenKz") { Dictionary(grouping: alle("touren")) { kzNormal($0.text("kennzeichen")) } }[k] ?? []).filter { !k.isEmpty && $0.text("datum") >= von && $0.text("datum") <= bis }
  }
  var einsatzarten: [Datensatz] { alle("einsatzarten").sorted { deutsch($0.text("name"), $1.text("name")) } }
  /// Preise der Firma, die ein Ziel und keine Einsatzart sind.
  func ziele(_ firmaId: String, _ tag: String) -> [Datensatz] { firma(firmaId) == nil ? [] : preiseZum(firmaId, tag).filter { einsatzart($0.text("bezeichnung")) == nil } }

  // MARK: Ändern

  private func merkeTag(_ tag: String) { tourSchritte.append((tag, touren(am: tag))); if tourSchritte.count > 50 { tourSchritte.removeFirst() } }
  var kannRueckgaengig: Bool { _ = tabellen.count; return !tourSchritte.isEmpty }
  @discardableResult func neueTour(_ tag: String, _ vorgabe: [String: Wert] = [:]) -> String {
    let n = (touren(am: tag).map { $0.cent("reihenfolge") }.max() ?? 0) + 1, id = kennung()
    merkeTag(tag)
    merke("touren", Datensatz(["id": .text(id), "firmaId": .text(""), "datum": .text(tag), "reihenfolge": .zahl(Double(n)), "status": .text("GEPLANT")].merging(vorgabe) { $1 })); return id
  }
  func speichereTour(_ t: Datensatz) { merkeTag(t.text("datum")); var t = t; t.setze("firmaId", ""); merke("touren", t) }
  func loescheTour(_ t: Datensatz) { merkeTag(t.text("datum")); for s in stopps(t.id) { entferne("stopps", s) }; entferne("touren", t) }
  func verschiebe(_ t: Datensatz, um n: Int) {
    var l = touren(am: t.text("datum")); guard let i = l.firstIndex(where: { $0.id == t.id }), l.indices.contains(i + n) else { return }
    merkeTag(t.text("datum")); l.insert(l.remove(at: i), at: i + n)
    for (k, var x) in l.enumerated() where x.cent("reihenfolge") != k + 1 { x.setze("reihenfolge", k + 1); merke("touren", x) }
  }
  /// @return der Tag, der wiederhergestellt wurde
  @discardableResult func tourRueckgaengig() -> String? {
    guard let s = tourSchritte.popLast() else { return nil }
    let da = Set(s.touren.map(\.id))
    for t in touren(am: s.tag) where !da.contains(t.id) { entferne("touren", t) }
    for t in s.touren where satz("touren", t.id)?.felder != t.felder { merke("touren", t) }
    return s.tag
  }
  /// Touren eines anderen Tages übernehmen (ersetzt den Tag); auf Wunsch mit Team, Abwesende bleiben draußen.
  func uebernimmTouren(von: String, nach: String, mitTeam: Bool) {
    merkeTag(nach); for t in touren(am: nach) { entferne("touren", t) }
    let frei = { (id: String) in !freierName(id).isEmpty || (self.abwesend(id, nach) == nil && self.mitarbeiter(id).map(self.aktiv) == true) }
    for (i, t) in touren(am: von).enumerated() {
      var n = Datensatz(["id": .text(kennung()), "firmaId": .text(""), "datum": .text(nach), "reihenfolge": .zahl(Double(i + 1)), "status": .text("GEPLANT")])
      for k in ["kennzeichen", "tourNr", "auftraggeberId", "auftraggeber", "name", "uhrzeit", "einsatzart", "notiz"] { n.setze(k, t.text(k)) }
      n.setze("fahrerId", mitTeam && frei(t.text("fahrerId")) ? t.text("fahrerId") : ""); n.setze("beifahrerIds", mitTeam ? beifahrer(t).filter(frei).joined(separator: ",") : "")
      merke("touren", n)
    }
  }
  /// Status setzen: Beginn und Ende kommen von der Uhr, der Kilometerstand geht ins Fahrzeug.
  func setzeTourStatus(_ t: Datensatz, _ status: String) {
    var t = t; t.setze("status", status)
    if status == "UNTERWEGS", t.text("beginn").isEmpty { t.setze("beginn", uhrzeit()) }
    if status == "ERLEDIGT", t.text("ende").isEmpty { t.setze("ende", uhrzeit()) }
    speichereTour(t)
    if var z = fahrzeug(kz: t.text("kennzeichen")), let km = t.zahl("kmEnde") ?? t.zahl("kmStart"), km > z.zahl("kmStand") ?? 0 { z.setze("kmStand", Int(km)); merke("fahrzeuge", z) }
  }

  // MARK: Prüfung

  func fuehrerscheinReicht(_ m: Datensatz, _ z: Datensatz?) -> Bool {
    guard let z, !m.text("fuehrerschein").isEmpty else { return true }
    let k = m.text("fuehrerschein").uppercased().split { ", ;/\t\n".contains($0) }.map(String.init), g = z.cent("zgg")
    return g > 7500 ? k.contains { ["C", "CE"].contains($0) } : g > 3500 ? k.contains { ["C", "CE", "C1", "C1E"].contains($0) } : true
  }
  private func nichtBei(_ m: Datensatz, _ ag: String) -> Bool { !ag.isEmpty && m.text("nichtBei").split(separator: ",").contains { normal(String($0)) == ag } }
  func hinweise(_ t: Datensatz) -> [Hinweis] {
    var h: [Hinweis] = []
    let tag = t.text("datum"), kz = t.text("kennzeichen"), l = touren(am: tag), z = fahrzeug(kz: kz), ag = normal(auftraggeberName(t)), wer = team(t)
    let oft = Dictionary(l.flatMap(team).map { ($0, 1) }, uniquingKeysWith: +)
    if !kz.isEmpty {
      if l.filter({ kzNormal($0.text("kennzeichen")) == kzNormal(kz) }).count > 1 { h.append(Hinweis(.rot, "Fahrzeug mehrfach eingeplant")) }
      if z?.status == "WERKSTATT" { h.append(Hinweis(.rot, "Fahrzeug in der Werkstatt")) }
      if z?.status == "STILLGELEGT" { h.append(Hinweis(.rot, "Fahrzeug abgemeldet")) }
      if let z { for f in fristen(z) where f.datum < tag && ["huBis", "spBis", "uvvBis", "tachoBis", "versicherungBis"].contains(f.feld) { h.append(Hinweis(.rot, f.titel + " abgelaufen")) } } else { h.append(Hinweis(.grau, "nicht im Fuhrpark")) }
      if t.text("fahrerId").isEmpty { h.append(Hinweis(.gelb, "Fahrer fehlt")) }
    }
    if firmaWeg(t) { h.append(Hinweis(.rot, "Firma gelöscht – Auftraggeber neu wählen")) }
    let ziele = ziele(t.text("auftraggeberId"), tag)
    if !ziele.isEmpty { if !t.text("name").isEmpty { if zielPreis(ziele, t) == nil { h.append(Hinweis(.gelb, "Ziel nicht in den Stammdaten")) } } else if !kz.isEmpty { h.append(Hinweis(.gelb, "Ziel fehlt")) } }
    for id in wer {
      let frei = freierName(id)
      if !frei.isEmpty { h.append(Hinweis(.gelb, "„\(frei)“ nicht im Personal")); if oft[id] ?? 0 > 1 { h.append(Hinweis(.rot, "\(frei) doppelt eingeplant")) }; continue }
      guard let m = mitarbeiter(id) else { h.append(Hinweis(.rot, "Mitarbeiter gelöscht")); continue }
      let vorn = vorname(m)
      if oft[id] ?? 0 > 1 { h.append(Hinweis(.rot, "\(vorn) doppelt eingeplant")) }
      if let a = abwesend(id, tag) { h.append(Hinweis(.rot, "\(vorn): \(a.text("grund").isEmpty ? "abwesend" : a.text("grund"))")) }
      if !aktiv(m) { h.append(Hinweis(.rot, "\(vorn) ist inaktiv")) }
      if nichtBei(m, ag) { h.append(Hinweis(.rot, "\(vorn) nicht bei \(auftraggeberName(t))")) }
    }
    if let f = mitarbeiter(t.text("fahrerId")) {
      if !kannFahren(f) { h.append(Hinweis(.gelb, "\(vorname(f)) ist nur Beifahrer")) }
      if !fuehrerscheinReicht(f, z) { h.append(Hinweis(.rot, "Führerschein von \(vorname(f)) reicht nicht (\(mitEinheit(z?.cent("zgg") ?? 0, "kg")))")) }
      for (k, n) in [("fuehrerscheinBis", "Führerschein"), ("fahrerkarteBis", "Fahrerkarte"), ("modul95Bis", "Modul 95")] where !f.text(k).isEmpty && f.text(k) < tag { h.append(Hinweis(.rot, "\(n) von \(vorname(f)) abgelaufen")) }
    }
    if !kz.isEmpty, let art = einsatzart(t.text("einsatzart")) {
      let fehlt = art.cent("beifahrer") - beifahrer(t).count
      if fehlt > 0 { h.append(Hinweis(.gelb, "\(fehlt) Beifahrer fehl\(fehlt > 1 ? "en" : "t")")) }
      if art.wahr("monteurNoetig"), !wer.contains(where: { mitarbeiter($0)?.wahr("monteur") == true }) { h.append(Hinweis(.gelb, "Monteur fehlt")) }
    }
    if geaendertNachVersand(t) { h.append(Hinweis(.gelb, "Nach dem Versand geändert – Änderung senden")) }
    return h
  }
  func vorname(_ m: Datensatz) -> String { m.text("name").split(separator: " ").first.map(String.init) ?? "" }
  func frei(am tag: String) -> Freie {
    let l = touren(am: tag), belegt = Set(l.flatMap(team)), kz = Set(l.map { kzNormal($0.text("kennzeichen")) }), fz = fahrzeuge.filter { $0.status != "STILLGELEGT" && !$0.wahr("leihfahrzeug") }
    return Freie(personal: aktivesPersonal.filter { !belegt.contains($0.id) && abwesend($0.id, tag) == nil }, abwesend: aktivesPersonal.filter { abwesend($0.id, tag) != nil },
      fahrzeuge: fz.filter { $0.status != "WERKSTATT" && !kz.contains(kzNormal($0.text("kennzeichen"))) }, werkstatt: fz.filter { $0.status == "WERKSTATT" })
  }

  /// Füllt Fahrer und Beifahrer auf: nur Freie, die dürfen; bevorzugt feste Fahrer, wer Fahrzeug oder Auftraggeber kennt und wer zuletzt weniger gearbeitet hat. @return gesetzte Plätze
  @discardableResult func fuelleTeams(_ tag: String, _ ids: Set<String>? = nil) -> Int {
    let l = touren(am: tag); var belegt = Set(l.flatMap(team)), kennt: [String: Int] = [:], arbeit: [String: Int] = [:]
    for t in alle("touren") where t.text("datum") < tag && t.text("datum") >= plusTage(tag, -60) {
      for id in team(t) {
        kennt[id + "|" + kzNormal(t.text("kennzeichen")), default: 0] += 1; kennt[id + "|" + normal(auftraggeberName(t)), default: 0] += 1
        if t.text("datum") >= plusTage(tag, -14) { arbeit[id, default: 0] += 1 }
      }
    }
    let da = aktivesPersonal.filter { abwesend($0.id, tag) == nil }
    var gesetzt = 0, neu: [Datensatz] = []
    for t in l where ids?.contains(t.id) != false && !t.text("kennzeichen").isEmpty {
      let z = fahrzeug(kz: t.text("kennzeichen")), kz = kzNormal(t.text("kennzeichen")), ag = normal(auftraggeberName(t)), art = einsatzart(t.text("einsatzart"))
      func punkte(_ m: Datensatz, _ fahrer: Bool) -> Int {
        (fahrer && z.map { !$0.text("fahrer").isEmpty && nameSchluessel($0.text("fahrer")) == nameSchluessel(m.text("name")) } == true ? 50 : 0) + 3 * min(10, kennt[m.id + "|" + kz] ?? 0) + 2 * min(10, kennt[m.id + "|" + ag] ?? 0)
          - 2 * (arbeit[m.id] ?? 0) + (!fahrer && m.text("rolle") != "FAHRER" ? 8 : 0) + (fahrer && m.text("rolle") == "FAHRER" ? 4 : 0)
      }
      // aktivesPersonal ist nach Namen sortiert: bei Gleichstand gewinnt der erste
      func bester(_ k: [Datensatz], _ fahrer: Bool) -> Datensatz? { k.reduce(nil) { b, m in b.map { punkte($0, fahrer) >= punkte(m, fahrer) } == true ? b : m } }
      let darf = { (m: Datensatz) in !belegt.contains(m.id) && !self.nichtBei(m, ag) }
      var fahrer = t.text("fahrerId"), bf = beifahrer(t)
      if fahrer.isEmpty, let m = bester(da.filter { darf($0) && kannFahren($0) && fuehrerscheinReicht($0, z) }, true) { fahrer = m.id; belegt.insert(m.id); gesetzt += 1 }
      let soll = min(beifahrerMax, art?.cent("beifahrer") ?? bf.count)
      while bf.count < soll {
        let monteur = art?.wahr("monteurNoetig") == true && !([fahrer] + bf).contains { mitarbeiter($0)?.wahr("monteur") == true }
        let k = da.filter { darf($0) && (!monteur || $0.wahr("monteur")) }
        guard let m = bester(k.isEmpty ? da.filter(darf) : k, false) else { break }
        bf.append(m.id); belegt.insert(m.id); gesetzt += 1
      }
      if fahrer != t.text("fahrerId") || bf != beifahrer(t) { var x = t; x.setze("fahrerId", fahrer); x.setze("beifahrerIds", bf.joined(separator: ",")); neu.append(x) }
    }
    if !neu.isEmpty { merkeTag(tag); for t in neu { merke("touren", t) } }
    return gesetzt
  }

  // MARK: Stopps

  func stopps(_ tourId: String) -> [Datensatz] { mitFeld("stopps", "tourId", tourId).sorted { ($0.cent("reihenfolge"), $0.id) < ($1.cent("reihenfolge"), $1.id) } }
  func stoppSumme(_ tourId: String) -> Int { stopps(tourId).reduce(0) { $0 + $1.cent("betragCent") } }
  func neuerStopp(_ t: Datensatz) -> Datensatz { Datensatz(["id": .text(kennung()), "firmaId": .text(""), "tourId": .text(t.id), "reihenfolge": .zahl(Double(stopps(t.id).count + 1)), "art": .text("LIEFERUNG"), "status": .text("OFFEN")]) }
  private func ordneStopps(_ l: [Datensatz]) { for (k, var s) in l.enumerated() where s.cent("reihenfolge") != k + 1 { s.setze("reihenfolge", k + 1); merke("stopps", s) } }
  func loescheStopp(_ s: Datensatz) { entferne("stopps", s); ordneStopps(stopps(s.text("tourId"))) }
  func verschiebeStopp(_ s: Datensatz, um n: Int) {
    var l = stopps(s.text("tourId")); guard let i = l.firstIndex(where: { $0.id == s.id }), l.indices.contains(i + n) else { return }
    l.insert(l.remove(at: i), at: i + n); ordneStopps(l)
  }
  func erledigeStopp(_ s: Datensatz, empfaenger: String) { var s = s; s.setze("status", "ERLEDIGT"); s.setze("erledigtAm", jetztIso()); s.setze("empfaenger", empfaenger); merke("stopps", s) }
  /// Route über alle offenen Stopps in Google Maps.
  func stoppRoute(_ tourId: String) -> URL? {
    var a = stopps(tourId).filter { $0.status != "ERLEDIGT" }.map { $0.text("adresse") }.filter { !$0.isEmpty }; guard let ziel = a.popLast() else { return nil }
    var u = URLComponents(string: "https://www.google.com/maps/dir/")!
    u.queryItems = [URLQueryItem(name: "api", value: "1"), URLQueryItem(name: "travelmode", value: "driving"), URLQueryItem(name: "destination", value: ziel)] + (a.isEmpty ? [] : [URLQueryItem(name: "waypoints", value: a.joined(separator: "|"))])
    return u.url
  }

  // MARK: Nachricht an das Team

  /// Wortgleich mit der Web-App – daraus entsteht die Prüfsumme „nach dem Versand geändert“.
  func tourNachricht(_ t: Datensatz) -> String {
    let ag = firma(t.text("auftraggeberId")), mitNr = { (id: String) -> String in let m = self.mitarbeiter(id), n = self.maName(id); return m.map { $0.text("telefon").isEmpty ? n : n + " – " + $0.text("telefon") } ?? n }
    func wenn(_ vor: String, _ k: String) -> String { t.text(k).isEmpty ? "" : vor + t.text(k) }
    let nachnahme = "Nachnahme" + (auftraggeberName(t).isEmpty ? "" : " für " + auftraggeberName(t)) + ": "
    let l = stopps(t.id).map { s -> String in
      let was = zeile([s.text("kundeName"), s.text("adresse")], " – "), art = stoppArten.text(s.art)
      var z = "\(s.cent("reihenfolge")). " + (art.isEmpty ? "" : art + ": ") + (was.isEmpty ? "Stopp" : was)
      if !s.text("zeitfenster").isEmpty { z += " (\(s.text("zeitfenster")))" }
      if !s.text("kundeTelefon").isEmpty { z += " ☎ " + s.text("kundeTelefon") }
      if s.cent("betragCent") != 0 { z += " 💶 " + nachnahme + geld(s.cent("betragCent")) }
      return z + (s.text("notiz").isEmpty ? "" : " – " + s.text("notiz"))
    }
    var z = ["Tour am " + datumMitTag(t.text("datum")) + wenn(" – ", "tourNr"), auftraggeberName(t).isEmpty ? "" : "Auftraggeber: " + auftraggeberName(t)]
    if let ag, let a = rechnungsAdresse(ag.id) { z.append("Adresse: " + adresseText(a)) }
    z += [wenn("Tour: ", "name"), wenn("Fahrzeug: ", "kennzeichen"), wenn("Ladezeit: ", "uhrzeit"), wenn("Einsatz: ", "einsatzart"), t.text("fahrerId").isEmpty ? "" : "Fahrer: " + mitNr(t.text("fahrerId"))]
    z += beifahrer(t).map { "Beifahrer: " + mitNr($0) }
    z += [wenn("Hinweis: ", "notiz"), ag.map { $0.text("fahrerHinweis").isEmpty ? "" : "Beim Auftraggeber beachten: " + $0.text("fahrerHinweis") } ?? "", l.isEmpty ? "" : "Stopps:\n" + l.joined(separator: "\n")]
    return zeile(z, "\n")
  }
  func tourHash(_ t: Datensatz) -> String {
    var h: UInt32 = 5381
    for c in tourNachricht(t).unicodeScalars { h = h &* 33 &+ UInt32(String(c).utf16.first!) }
    return String(h, radix: 36)
  }
  func geaendertNachVersand(_ t: Datensatz) -> Bool { !t.text("gesendetHash").isEmpty && t.text("gesendetHash") != tourHash(t) }
  func versandText(_ t: Datensatz) -> String { (geaendertNachVersand(t) ? "⚠ ÄNDERUNG – bitte nur noch diese Fassung beachten:\n" : "") + tourNachricht(t) }
  /// Wann, an wen, welche Fassung. Eine neue Fassung braucht eine neue Bestätigung.
  func merkeVersand(_ t: Datensatz, an namen: [String]) {
    guard var x = satz("touren", t.id) else { return }
    let hash = tourHash(x), gleich = x.text("gesendetHash") == hash
    var an: [String] = []; for n in (gleich ? x.text("gesendetAn").components(separatedBy: ", ") : []) + namen where !n.isEmpty && !an.contains(n) { an.append(n) }
    x.setze("gesendetAm", jetztIso()); x.setze("gesendetAn", an.joined(separator: ", ")); x.setze("gesendetHash", hash)
    if !gleich { x.setze("bestaetigtAm", ""); x.setze("bestaetigtVon", "") }
    merke("touren", x)
  }

  // MARK: Berichte

  func tourenCsv(_ von: String, _ bis: String) -> String {
    csv([["Datum", "Wochentag", "Fahrzeug", "Tour-Nr.", "Auftraggeber", "Name", "Ladezeit", "Einsatzart", "Fahrer", "Beifahrer", "Abgerechnet", "Notiz"]]
      + alle("touren").filter { $0.text("datum") >= von && $0.text("datum") <= bis }.sorted { ($0.text("datum"), $0.cent("reihenfolge")) < ($1.text("datum"), $1.cent("reihenfolge")) }.map { t in
        [datumText(t.text("datum")), wochentag(t.text("datum")), t.text("kennzeichen"), t.text("tourNr"), auftraggeberName(t), t.text("name"), t.text("uhrzeit"), t.text("einsatzart"), maName(t.text("fahrerId")), beifahrer(t).map(maName).joined(separator: ", "),
          beleg(t.text("belegId"))?.nummer ?? "", t.text("notiz")] })
  }
  private func tage(_ von: String, _ bis: String) -> [String] { var l: [String] = [], d = von; while d <= bis, l.count < 62 { l.append(d); d = plusTage(d, 1) }; return l }
  private func istWe(_ d: String) -> String { [0, 6].contains(wochentagNr(d)) ? "we" : "" }
  private var querStil: String { """
    body{font:8pt Arial,sans-serif;margin:0}table{border-collapse:collapse;width:calc(100% - 1px);table-layout:fixed}td,th{border:1px solid #999;text-align:center;padding:1px}.nm{width:52mm;text-align:left;padding-left:3px;white-space:nowrap;overflow:hidden}
    .s{width:9mm;font-weight:700}.we{background:#e6e6e6}h2{font-size:11pt}.blk+.blk{break-before:page}
    """ }
  /// Gefahrene Touren je Tag und Einsatzart, je Auftraggeber eine Seite (A4 quer).
  func auftraggeberBericht(_ von: String, _ bis: String, firma id: String = "") -> String {
    let tage = tage(von, bis), l = alle("touren").filter { t in t.text("datum") >= von && t.text("datum") <= bis && gefahren(t) }.filter { t in id.isEmpty || t.text("auftraggeberId") == id || firma(id).map { normal($0.text("name")) == normal(t.text("auftraggeber")) } == true }
    let kopf = { (n: String) in "<tr><th class=\"nm\">\(n)</th>\(tage.map { "<th class=\"\(self.istWe($0))\">\(Int($0.suffix(2)) ?? 0)</th>" }.joined())<th class=\"s\">Σ</th></tr>" }
    let reihe = { (n: String, l: [Datensatz], fett: Bool) in "<tr\(fett ? " style=\"font-weight:700\"" : "")><td class=\"nm\">\(esc(n))</td>\(tage.map { d in let k = l.filter { $0.text("datum") == d }.count; return "<td class=\"\(self.istWe(d))\">\(k > 0 ? String(k) : "")</td>" }.joined())<td class=\"s\">\(l.count)</td></tr>" }
    let bloecke = Dictionary(grouping: l) { auftraggeberName($0).isEmpty ? "(ohne Auftraggeber)" : auftraggeberName($0) }.sorted { deutsch($0.key, $1.key) }.map { ag, l -> String in
      let arten = Dictionary(grouping: l) { $0.text("einsatzart").isEmpty ? "–" : $0.text("einsatzart") }.sorted { deutsch($0.key, $1.key) }.map { reihe($0.key, $0.value, true) }.joined()
      let gruppen = Dictionary(grouping: l) { zeile([$0.text("tourNr"), $0.text("name"), $0.text("einsatzart").isEmpty ? "" : "(\($0.text("einsatzart")))"], " – ") }.sorted { deutsch($0.key, $1.key) }.map { reihe($0.key.isEmpty ? "Tour" : $0.key, $0.value, false) }.joined()
      return "<div class=\"blk\"><h2>\(esc(ag)) · \(l.count) Touren · \(datumText(von)) – \(datumText(bis))</h2><table>\(kopf("Einsatzart"))\(arten)\(reihe("Summe", l, true))</table><table style=\"margin-top:6px\">\(kopf("Tour"))\(gruppen)</table></div>"
    }.joined()
    return "<!doctype html><html lang=\"de\"><head><meta charset=\"utf-8\"><title>Auftraggeber-Bericht</title><style>\(querStil)</style></head><body>\(bloecke.isEmpty ? "<h2>Keine gefahrenen Touren im Zeitraum.</h2>" : bloecke)<p>Gezählt: Touren mit Fahrzeug und Fahrer.</p></body></html>"
  }
  /// monat als „JJJJ-MM“ (A4 quer)
  func anwesenheitsliste(_ monat: String) -> String {
    let von = monat + "-01", bis = monatsEnde(monat), tage = tage(von, bis)
    let zeilen = personal.filter { aktiv($0) || !einsaetze($0.id, von, bis).isEmpty }.map { m -> String in
      let a = auswertung(m, von, bis), ein = Set(einsaetze(m.id, von, bis).map { $0.text("datum") })
      return "<tr><td class=\"nm\">\(esc(m.text("name")))</td>\(tage.map { d in "<td class=\"\(istWe(d))\">\(ein.contains(d) ? "x" : abwesend(m.id, d).map { esc(String(grundArt($0.text("grund")).prefix(1))) } ?? "")</td>" }.joined())<td class=\"s\">\(a.tage)</td><td class=\"s\">\(a.fahrtage)</td><td class=\"s\">\(a.urlaub)</td><td class=\"s\">\(a.krank)</td></tr>"
    }.joined()
    return "<!doctype html><html lang=\"de\"><head><meta charset=\"utf-8\"><title>Anwesenheit \(monat)</title><style>\(querStil)</style></head><body><h2>Anwesenheit \(monatText(von))</h2><table><tr><th class=\"nm\">Mitarbeiter</th>\(tage.map { "<th class=\"\(istWe($0))\">\(Int($0.suffix(2)) ?? 0)</th>" }.joined())<th class=\"s\">Tage</th><th class=\"s\">Fahrt</th><th class=\"s\">Urlaub</th><th class=\"s\">Krank</th></tr>\(zeilen)</table><p>x = Einsatz, U = Urlaub, K = Krank, sonst erster Buchstabe des Grundes</p></body></html>"
  }
  /// Begleitschein (Liefernachweis), je Tour ein Blatt.
  func begleitschein(_ touren: [Datensatz], bilder: [String: Data] = [:]) -> String {
    let blaetter = touren.map { t -> String in
      let adr = vonFirma("adressen", t.text("auftraggeberId")).first { $0.art == "LIEFER" } ?? rechnungsAdresse(t.text("auftraggeberId")), km = { (k: String) in t.zahl(k).map { String(Int($0)) } ?? "" }
      var z = [("Datum", datumMitTag(t.text("datum")) + (t.text("uhrzeit").isEmpty ? "" : " · Ladezeit " + t.text("uhrzeit"))), ("Tour", zeile([t.text("tourNr").isEmpty ? "" : "Tour " + t.text("tourNr"), t.text("name")], " – ")),
        ("Auftraggeber", zeile([auftraggeberName(t), adr.map(adresseText) ?? ""], ", ")), ("Einsatzart", t.text("einsatzart")), ("Fahrzeug", t.text("kennzeichen")), ("Team", team(t).map { maName($0) + ($0 == t.text("fahrerId") ? " (Fahrer)" : "") }.joined(separator: ", "))]
      if !t.text("notiz").isEmpty { z.append(("Hinweis", t.text("notiz"))) }
      let st = stopps(t.id).map { s in "<tr><td>\(s.cent("reihenfolge"))</td><td>\(esc(zeile([s.art == "LIEFERUNG" ? "" : stoppArten.text(s.art), s.text("kundeName"), s.text("adresse"), s.text("zeitfenster"), s.text("notiz")])))</td><td class=\"feld\">\(esc(s.text("empfaenger")))</td></tr>" }.joined()
      let unterschrift = anlagen(t.id).first { $0.text("anzeigename").hasPrefix("Unterschrift") && bilder[$0.id] != nil }.map { "<br><img style=\"max-height:20mm;max-width:60mm\" src=\"\(bildQuelle(bilder[$0.id]!, $0.text("mimeType")))\" alt=\"\">" } ?? ""
      return """
      <div class="blatt"><h1>Tourenbegleitschein / Liefernachweis</h1><p>\(esc(einstellung("name")))\(einstellung("telefon").isEmpty ? "" : " · Tel. " + esc(einstellung("telefon")))</p>
      <table>\(z.map { "<tr><th>\($0.0)</th><td>\(esc($0.1))</td></tr>" }.joined())<tr><th>km Beginn / Ende</th><td class="feld">\(km("kmStart")) / \(km("kmEnde"))</td></tr><tr><th>Beginn / Ende</th><td class="feld">\(esc(t.text("beginn"))) / \(esc(t.text("ende")))</td></tr>
      <tr><th>Bemerkungen / Schäden</th><td style="height:30mm"></td></tr></table>\(st.isEmpty ? "" : "<table><tr><th style=\"width:8mm\">Nr.</th><th>Stopp</th><th>Empfänger, Unterschrift</th></tr>\(st)</table>")
      <p>Die Ware wurde vollständig und unbeschädigt übernommen, sofern oben nicht anders vermerkt.</p><div class="unterschrift"><div>\(t.text("empfaenger").isEmpty ? "Name, Datum, Uhrzeit" : esc(zeile([t.text("empfaenger"), t.text("abgeliefertAm")], ", ")))\(unterschrift)<br>Unterschrift Empfänger</div><div>Unterschrift Fahrer</div></div></div>
      """
    }.joined()
    return "<!doctype html><html lang=\"de\"><head><meta charset=\"utf-8\"><title>Begleitschein</title><style>body{font:10.5pt Arial,sans-serif;margin:0 14mm}.blatt+.blatt{break-before:page}h1{font-size:16pt;margin:0 0 4px}table{border-collapse:collapse;width:calc(100% - 1px);margin:8px 0}td,th{border:1px solid #999;padding:5px 6px;text-align:left;vertical-align:top}th{width:38mm;background:#f2f2f2}.feld{height:12mm}.unterschrift{display:flex;gap:16mm;margin-top:16mm}.unterschrift div{flex:1;border-top:1px solid #000;padding-top:3px;font-size:8.5pt}</style></head><body>\(blaetter)</body></html>"
  }
}
