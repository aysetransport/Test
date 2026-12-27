import CoreGraphics
import Foundation

// Rollkarte oder Tourliste aus einem PDF – gleiche Erkennung wie rollkarteLesen() in web/index.html.

/// Textstück einer PDF-Seite; y wächst nach oben.
public struct Textteil: Sendable { public let s: String, x: Double, y: Double, seite: Int; public init(s: String, x: Double, y: Double, seite: Int) { self.s = s; self.x = x; self.y = y; self.seite = seite } }
public struct Rollstopp: Identifiable, Equatable, Sendable {
  public let id = UUID()
  public var kundeName = "", auftragNr = "", adresse = "", kundeTelefon = "", zeitfenster = "", eta = "", betragCent: Int?, dabei = true
  public static func == (a: Self, b: Self) -> Bool { a.werte == b.werte && a.betragCent == b.betragCent }
  var werte: [String] { [kundeName, auftragNr, adresse, kundeTelefon, zeitfenster, eta] }
}
public struct Rollkarte: Sendable { public var datum = "", titel = "", abfahrt = "", km: Int?, stopps: [Rollstopp] = [], hinweis = ""; public init() {} }

private func ersetze(_ s: String, _ muster: String, _ durch: String) -> String { s.replacingOccurrences(of: muster, with: durch, options: [.regularExpression, .caseInsensitive]) }
private func glatt(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

public func rollkarteLesen(_ teile: [Textteil]) -> Rollkarte {
  let koepfe = [("name", "^name$"), ("auftrag", "^auftrag(s)?(nummer|nr\\.?)?$"), ("adresse", "^(liefer)?adresse$"), ("telefon", "^tel(efon)?(nummer|nr\\.?)?$"), ("zeit", "^zeitfenster$"), ("betrag", "^(summe\\s*/\\s*)?betrag$|^summe$"), ("erledigt", "^erledigt$")]
  var r = Rollkarte(); let alles = teile.map(\.s).joined(separator: " ")
  if let d = treffer(alles, "(\\d{1,2})\\.(\\d{1,2})\\.(\\d{4})") { r.datum = "\(d[3])-\(d[2].count < 2 ? "0" : "")\(d[2])-\(d[1].count < 2 ? "0" : "")\(d[1])" }
  if let t = teile.first(where: { treffer($0.s, "rollkarte|tourenliste|ladeliste|tour\\s") != nil }) {
    let datum = t.s.range(of: "\\s*\\d{1,2}\\.\\d{1,2}\\.\\d{4}\\s*", options: .regularExpression); r.titel = glatt(datum.map { t.s.replacingCharacters(in: $0, with: " ") } ?? t.s)
  }
  if let z = teile.first(where: { treffer(glatt($0.s), "^route|^abfahrt") != nil }) {
    let route = teile.filter { $0.seite == z.seite && abs($0.y - z.y) < 3 }.sorted { $0.x < $1.x }.map { glatt($0.s) }.joined(separator: " ")
    if let a = treffer(route, "abfahrt\\s*(\\d{1,2}[:.]\\d{2})") { r.abfahrt = (a[1].count < 5 ? "0" : "") + a[1].replacingOccurrences(of: ".", with: ":") }
    if let k = treffer(route, "(\\d+[.,]?\\d*)\\s*km") { r.km = Double(k[1].replacingOccurrences(of: ",", with: ".")).map { Int($0.rounded()) } }
    r.hinweis = ersetze(route, "^route:\\s*", "")
  }
  for seite in Set(teile.map(\.seite)).sorted() {
    let ts = teile.filter { $0.seite == seite && !glatt($0.s).isEmpty }.enumerated().map { (i: $0.offset, t: $0.element) }
    var kopf: [String: (i: Int, t: Textteil)] = [:]
    for t in ts { for (k, m) in koepfe where treffer(glatt(t.t.s), m) != nil && t.t.y > kopf[k]?.t.y ?? -.infinity { kopf[k] = t } }
    guard kopf["auftrag"] != nil, kopf["name"] != nil else { continue }
    let spalten = kopf.map { ($0.key, $0.value.t.x) }.sorted { $0.1 < $1.1 }, kopfzeilen = Set(kopf.values.map(\.i)), oben = kopf.values.map(\.t.y).min()!
    let spalte = { (t: Textteil) in spalten.last { t.x + 4 >= $0.1 }?.0 ?? spalten[0].0 }
    // Unteres Ende: wiederholte Kopfzeile oder Routenzeile
    let unten = ts.filter { t in !kopfzeilen.contains(t.i) && t.t.y < oben - 2 && (koepfe.contains { treffer(glatt(t.t.s), $0.1) != nil } || treffer(glatt(t.t.s), "^route") != nil) }.map(\.t.y).max() ?? -1e9
    let daten = ts.filter { !kopfzeilen.contains($0.i) && $0.t.y < oben - 2 && $0.t.y > unten + 2 && treffer($0.t.s, "^route") == nil }.map(\.t)
    let anker = daten.filter { spalte($0) == "auftrag" && treffer(glatt($0.s), "^\\d{5,}$") != nil }.sorted { $0.y > $1.y }; guard !anker.isEmpty else { continue }
    var gruppen = anker.map { _ in [Textteil]() }
    for t in daten { let i = anker.indices.min { abs(anker[$0].y - t.y) < abs(anker[$1].y - t.y) }!; if abs(anker[i].y - t.y) < 30 { gruppen[i].append(t) } }
    for g in gruppen {
      let zelle = { (k: String) in g.filter { spalte($0) == k }.sorted { ($1.y, $0.x) < ($0.y, $1.x) }.map { glatt($0.s) } }, zeit = zelle("zeit"), ankunft = { (z: String) in treffer(z, "→|->|ca\\.") != nil }
      var s = Rollstopp(), adr = ersetze(ersetze(ersetze(zelle("adresse").joined(separator: " "), "\\s+", " "), "\\s+,", ","), "(\\p{L})-\\s+(\\p{L})", "$1-$2"), tel = zelle("telefon").joined(separator: " ")
      // Telefonnummer, die im Text in die Adressspalte gerutscht ist
      if tel.isEmpty, let t = treffer(adr, "\\s((?:\\+|0)[\\d /-]{6,})$") { tel = t[1]; adr = glatt(String(adr.dropLast(t[0].count))) }
      s.kundeName = zelle("name").joined(separator: " "); s.auftragNr = zelle("auftrag").joined(separator: " "); s.adresse = adr; s.kundeTelefon = glatt(ersetze(tel, "[^\\d+ /-]", ""))
      s.zeitfenster = glatt(ersetze(zeit.first { !ankunft($0) } ?? "", "\\s*uhr$", " Uhr")); s.eta = treffer(zeit.first(where: ankunft) ?? "", "\\d{1,2}:\\d{2}")?[0] ?? ""
      s.betragCent = treffer(ersetze(zelle("betrag").joined(separator: " "), "\\s", ""), "-?\\d{1,3}(?:\\.\\d{3})*,\\d{2}|-?\\d+,\\d{2}").flatMap { geldLesen($0[0]) }
      r.stopps.append(s)
    }
  }
  return r
}

@MainActor public extension Stand {
  func pruefe(_ s: Rollstopp, tour id: String?) -> [String] {
    [treffer(s.adresse, "\\b\\d{5}\\b") == nil ? "PLZ prüfen" : "", s.kundeTelefon.isEmpty ? "kein Telefon" : "", !s.auftragNr.isEmpty && id.map { stopps($0).contains { $0.text("auftragNr") == s.auftragNr } } == true ? "schon in der Tour" : ""].filter { !$0.isEmpty }
  }
  /// Stopps in eine Tour übernehmen, ohne tour in eine neue. @return Kennung der Tour
  @discardableResult func uebernimm(rollkarte r: Rollkarte, tour: String?) -> String {
    let id = tour ?? neueTour(r.datum.isEmpty ? heute() : r.datum, ["name": .text(r.titel), "uhrzeit": .text(r.abfahrt), "notiz": .text(r.hinweis.isEmpty ? "" : "Route laut Rollkarte: " + r.hinweis)]), start = stopps(id).count
    for (i, s) in r.stopps.filter(\.dabei).enumerated() {
      merke("stopps", Datensatz(["id": .text(kennung()), "firmaId": .text(""), "tourId": .text(id), "reihenfolge": .zahl(Double(start + i + 1)), "art": .text("LIEFERUNG"), "status": .text("OFFEN"), "kundeName": .text(s.kundeName), "adresse": .text(s.adresse), "kundeTelefon": .text(s.kundeTelefon),
        "zeitfenster": .text(s.zeitfenster), "auftragNr": .text(s.auftragNr), "eta": .text(s.eta), "betragCent": s.betragCent.map { .zahl(Double($0)) } ?? .null]))
    }
    if var t = satz("touren", id), t.text("uhrzeit").isEmpty, !r.abfahrt.isEmpty { t.setze("uhrzeit", r.abfahrt); merke("touren", t) }
    return id
  }
}
