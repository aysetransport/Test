import Foundation

// Gemeinsame Rechenregeln aller Bereiche – wie in web/index.html.

private let kalender: Calendar = { var k = Calendar(identifier: .gregorian); k.locale = Locale(identifier: "de_DE"); return k }()

/// Auswahlwert mit Beschriftung und Farbe.
public struct Option: Identifiable, Sendable {
  public let k: String, l: String, farbe: Farbe
  public init(_ k: String, _ l: String, _ farbe: Farbe = .grau) { self.k = k; self.l = l; self.farbe = farbe }
  public var id: String { k }
}
public extension [Option] {
  /// Eintrag zum Schlüssel, sonst der erste (Vorgabe).
  func wort(_ k: String) -> Option { first { $0.k == k } ?? self[0] }
  func text(_ k: String) -> String { first { $0.k == k }?.l ?? "" }
}

// MARK: Text

/// Vergleichsform: klein, ohne doppelte Leerzeichen.
public func normal(_ t: String) -> String { t.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ") }
/// Namen ohne Reihenfolge vergleichen („Demir, Ali“ = „Ali Demir“).
public func nameSchluessel(_ t: String) -> String {
  t.lowercased().replacingOccurrences(of: ",", with: " ").replacingOccurrences(of: ".", with: " ").split(whereSeparator: \.isWhitespace).sorted().joined(separator: " ")
}
/// Kennzeichen in Vergleichsform (nur Buchstaben und Ziffern, groß).
public func kzNormal(_ t: String) -> String { t.uppercased().replacingOccurrences(of: "[^A-Z0-9ÄÖÜ]", with: "", options: .regularExpression) }
public func zeile(_ teile: [String], _ trenner: String = " · ") -> String { teile.filter { !$0.isEmpty }.joined(separator: trenner) }
public func treffer(_ s: String, _ muster: String) -> [String]? {
  guard let r = try? NSRegularExpression(pattern: muster, options: [.caseInsensitive]), let m = r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
  return (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } ?? "" }
}
public func alleTreffer(_ s: String, _ muster: String) -> [[String]] {
  guard let r = try? NSRegularExpression(pattern: muster, options: [.caseInsensitive, .anchorsMatchLines]) else { return [] }
  return r.matches(in: s, range: NSRange(s.startIndex..., in: s)).map { m in (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } ?? "" } }
}
public func deutsch(_ a: String, _ b: String) -> Bool { a.compare(b, options: [.caseInsensitive, .numeric], locale: Locale(identifier: "de_DE")) == .orderedAscending }
public func kennung() -> String { UUID().uuidString.lowercased() }

/// CSV für Excel: Semikolon, UTF-8 mit BOM, Schutz vor eingeschleusten Formeln.
public func csv(_ zeilen: [[String]]) -> String { "\u{feff}" + zeilen.map { $0.map(csvZelle).joined(separator: ";") }.joined(separator: "\r\n") + "\r\n" }
func csvZelle(_ w: String) -> String {
  func passt(_ m: String, _ s: String) -> Bool { s.range(of: m, options: .regularExpression) != nil }
  let x = passt("^[=@\\t\\r]", w) || (passt("^[+-]", w) && passt("[^\\d /().,-]", String(w.dropFirst()))) ? "'" + w : w
  return passt("[;\"\\n\\r]", x) ? "\"" + x.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : x
}

// MARK: Zahlen

public func dezimal(_ z: Double, _ stellen: Int = 1) -> String { String(format: "%.\(stellen)f", z).replacingOccurrences(of: ".", with: ",") }
/// 12345 → „12.345 km“
public func mitEinheit(_ n: Int, _ einheit: String = "") -> String {
  var s = String(abs(n)), g: [String] = []
  while s.count > 3 { g.insert(String(s.suffix(3)), at: 0); s.removeLast(3) }
  return (n < 0 ? "-" : "") + ([s] + g).joined(separator: ".") + (einheit.isEmpty ? "" : " " + einheit)
}

// MARK: Datum

/// 0 = Sonntag … 6 = Samstag
public func wochentagNr(_ iso: String) -> Int { alsDatum(iso).map { kalender.component(.weekday, from: $0) - 1 } ?? 0 }
private let tage = ["Sonntag", "Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag"]
private let monate = ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"]
public func wochentag(_ iso: String) -> String { tage[wochentagNr(iso)] }
public func datumMitTag(_ iso: String) -> String { iso.isEmpty ? "" : wochentag(iso).prefix(2) + "., " + datumText(iso) }
public func tageZwischen(_ a: String, _ b: String) -> Int {
  guard let x = alsDatum(a), let y = alsDatum(b) else { return 0 }
  return Int((y.timeIntervalSince(x) / 86400).rounded())
}
public func tageBis(_ iso: String) -> Int { tageZwischen(heute(), iso) }
public func monatsEnde(_ monat: String) -> String { plusTage(plusMonat(monat.prefix(7) + "-01", 1), -1) }
public func plusMonat(_ iso: String, _ n: Int) -> String { alsDatum(iso).flatMap { kalender.date(byAdding: .month, value: n, to: $0) }.map(isoTag) ?? iso }
public func montag(_ iso: String) -> String { plusTage(iso, -((wochentagNr(iso) + 6) % 7)) }
/// „November 2026“
public func monatText(_ iso: String) -> String { "\(monate[max(0, min(11, (Int(iso.dropFirst(5).prefix(2)) ?? 1) - 1))]) \(iso.prefix(4))" }
/// „2026-KW48“ (ISO-Woche)
public func kw(_ iso: String) -> String {
  guard let d = alsDatum(iso) else { return "" }
  let c = Calendar(identifier: .iso8601).dateComponents([.weekOfYear, .yearForWeekOfYear], from: d)
  return "\(c.yearForWeekOfYear ?? 0)-KW" + String(format: "%02d", c.weekOfYear ?? 0)
}
/// Zeitstempel (UTC) als Ortszeit.
public func alsZeitpunkt(_ iso: String) -> Date? { try? Date(iso, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: iso.contains("."))) }
public func zeitText(_ iso: String) -> String { alsZeitpunkt(iso).map { datumText(isoTag($0)) + ", " + uhrzeit($0) } ?? "" }
public func uhrzeit(_ d: Date = Date()) -> String { let c = kalender.dateComponents([.hour, .minute], from: d); return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0) }

public enum Zeitraum: String, CaseIterable, Identifiable, Sendable {
  case monat = "Dieser Monat", letzterMonat = "Letzter Monat", jahr = "Dieses Jahr", letztesJahr = "Letztes Jahr"
  public var id: String { rawValue }
  public func grenzen(_ bezug: String = heute()) -> (von: String, bis: String) {
    let j = Int(bezug.prefix(4)) ?? 0
    switch self {
    case .monat: return (bezug.prefix(7) + "-01", monatsEnde(bezug))
    case .letzterMonat: let m = plusMonat(bezug.prefix(7) + "-01", -1); return (m, monatsEnde(m))
    case .jahr: return ("\(j)-01-01", "\(j)-12-31")
    case .letztesJahr: return ("\(j - 1)-01-01", "\(j - 1)-12-31")
    }
  }
}

// MARK: Uhrzeit

/// HH:MM → Minuten
public func zeitMin(_ t: String) -> Int? {
  guard let m = treffer(t, "^(\\d{1,2}):(\\d{2})$"), let h = Int(m[1]), let x = Int(m[2]), h < 24, x < 60 else { return nil }
  return h * 60 + x
}
public func minZeit(_ min: Int) -> String { let m = ((min % 1440) + 1440) % 1440; return String(format: "%02d:%02d", m / 60, m % 60) }
/// Minuten als „7:30 h“
public func stdText(_ min: Int?) -> String { min.map { ($0 < 0 ? "−" : "") + String(format: "%d:%02d h", abs($0) / 60, abs($0) % 60) } ?? "–" }

// MARK: Feiertage

public let bundeslaender = [Option("BW", "Baden-Württemberg"), Option("BY", "Bayern"), Option("BE", "Berlin"), Option("BB", "Brandenburg"), Option("HB", "Bremen"), Option("HH", "Hamburg"), Option("HE", "Hessen"),
  Option("MV", "Mecklenburg-Vorpommern"), Option("NI", "Niedersachsen"), Option("NW", "Nordrhein-Westfalen"), Option("RP", "Rheinland-Pfalz"), Option("SL", "Saarland"), Option("SN", "Sachsen"),
  Option("ST", "Sachsen-Anhalt"), Option("SH", "Schleswig-Holstein"), Option("TH", "Thüringen")]
/// Gesetzliche Feiertage eines Jahres im Bundesland: Datum → Name.
public func feiertage(_ jahr: Int, _ land: String = "NW") -> [String: String] {
  let a = jahr % 19, b = jahr / 100, c = jahr % 100, d = b / 4, e = b % 4, f = (b + 8) / 25, g = (b - f + 1) / 3 // Ostern nach Gauß/Meeus
  let h = (19 * a + b - d - g + 15) % 30, i = c / 4, k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7, m = (a + 11 * h + 22 * l) / 451
  let x = h + l - 7 * m + 114, tag = { (mo: Int, t: Int) in String(format: "%04d-%02d-%02d", jahr, mo, t) }, ostern = tag(x / 31, x % 31 + 1), o = { plusTage(ostern, $0) }
  var r = [tag(1, 1): "Neujahr", o(-2): "Karfreitag", o(1): "Ostermontag", tag(5, 1): "Tag der Arbeit", o(39): "Christi Himmelfahrt", o(50): "Pfingstmontag", tag(10, 3): "Tag der Deutschen Einheit",
    tag(12, 25): "1. Weihnachtstag", tag(12, 26): "2. Weihnachtstag"]
  let dazu = { (laender: String, t: String, n: String) in if laender.split(separator: " ").contains(Substring(land)) { r[t] = n } }
  dazu("BW BY ST", tag(1, 6), "Heilige Drei Könige"); dazu("BE MV", tag(3, 8), "Internationaler Frauentag"); dazu("BW BY HE NW RP SL", o(60), "Fronleichnam"); dazu("SL", tag(8, 15), "Mariä Himmelfahrt")
  dazu("TH", tag(9, 20), "Weltkindertag"); dazu("BB HB HH MV NI SN ST SH TH", tag(10, 31), "Reformationstag"); dazu("BW BY NW RP SL", tag(11, 1), "Allerheiligen")
  if land == "SN" { var t = tag(11, 22); while wochentagNr(t) != 3 { t = plusTage(t, -1) }; r[t] = "Buß- und Bettag" }
  return r
}

@MainActor public extension Stand {
  func feiertag(_ iso: String) -> String {
    let land = einstellung("bundesland", "NW"), jahr = String(iso.prefix(4))
    return gepuffert("feiertage\(jahr)\(land)") { feiertage(Int(jahr) ?? 0, land) }[iso] ?? ""
  }
  var sechsTageWoche: Bool { einstellung("arbeitstageWoche") == "6" }
  /// Arbeitstage zwischen zwei Daten (einschließlich), ohne Feiertage.
  func arbeitstage(_ von: String, _ bis: String) -> Int {
    guard !von.isEmpty, !bis.isEmpty, bis >= von else { return 0 }
    var n = 0, d = von
    while d <= bis { let w = wochentagNr(d); if w != 0, sechsTageWoche || w != 6, feiertag(d).isEmpty { n += 1 }; d = plusTage(d, 1) }
    return n
  }
}
