import Foundation

// Datum als „JJJJ-MM-TT“, Geld in Cent – wie in der Web-App (web/index.html, Abschnitt „Grundlagen“).

private let isoFormat: DateFormatter = {
  let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f
}()
public func alsDatum(_ iso: String) -> Date? { isoFormat.date(from: iso) }
public func isoTag(_ d: Date) -> String { isoFormat.string(from: d) }
public func heute() -> String { isoTag(Date()) }
public func plusTage(_ iso: String, _ n: Int) -> String {
  alsDatum(iso).flatMap { Calendar(identifier: .gregorian).date(byAdding: .day, value: n, to: $0) }.map(isoTag) ?? iso
}
public func datumText(_ iso: String) -> String { iso.split(separator: "-").reversed().joined(separator: ".") }
public func jetztIso() -> String { Date().formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)) }

/// „1.234,50 €“ (mit geschütztem Leerzeichen)
public func geld(_ cent: Int) -> String { zahlMitPunkten(cent) + "\u{a0}€" }
private func zahlMitPunkten(_ cent: Int) -> String {
  var ganz = String(abs(cent) / 100), gruppen: [String] = []
  while ganz.count > 3 { gruppen.insert(String(ganz.suffix(3)), at: 0); ganz.removeLast(3) }
  return (cent < 0 ? "-" : "") + ([ganz] + gruppen).joined(separator: ".") + "," + String(format: "%02d", abs(cent) % 100)
}
public func geldOhneSymbol(_ cent: Int) -> String { (cent < 0 ? "-" : "") + "\(abs(cent) / 100)," + String(format: "%02d", abs(cent) % 100) }

/// Zahl wie in JavaScript als Text: 3 statt 3.0
public func zahlText(_ z: Double) -> String { Int(exactly: z).map(String.init) ?? String(z) }

private func passt(_ s: String, _ muster: String) -> Bool { s.range(of: muster, options: .regularExpression) != nil }

/// Liest „1.234,56“, „1,234.56“, „-12,50“ oder „450 €“ als Cent; nil bei ungültiger Eingabe.
public func geldLesen(_ eingabe: String) -> Int? {
  var roh = eingabe.replacingOccurrences(of: "€|EUR|\\s", with: "", options: [.regularExpression, .caseInsensitive])
  let minus = passt(roh, "^[-−–]"); if minus { roh.removeFirst() }
  guard passt(roh, "^[\\d.,]+$") else { return nil }
  let punkt = roh.lastIndex(of: "."), komma = roh.lastIndex(of: ",")
  var zahl = roh
  if let punkt, let komma {
    zahl = komma > punkt ? roh.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") : roh.replacingOccurrences(of: ",", with: "")
  } else if komma != nil {
    zahl = roh.replacingOccurrences(of: ",", with: ".")
  } else if passt(roh, "^\\d{1,3}(\\.\\d{3})+$") {
    zahl = roh.replacingOccurrences(of: ".", with: "")
  }
  guard passt(zahl, "^\\d*(\\.\\d{0,2})?$"), passt(zahl, "\\d") else { return nil }
  let teile = zahl.split(separator: ".", omittingEmptySubsequences: false)
  guard let ganz = Int(teile[0].isEmpty ? "0" : String(teile[0])), ganz < 1_000_000_000_000 else { return nil }
  let bruch = teile.count > 1 ? Int((teile[1] + "00").prefix(2)) ?? 0 : 0
  return (minus ? -1 : 1) * (ganz * 100 + bruch)
}

/// Menge lesen: „1.234“ = 1234, „1,5“ und „1.27“ sind Dezimalzahlen; nil, wenn keine Zahl.
public func mengeLesen(_ eingabe: String) -> Double? {
  let s = eingabe.trimmingCharacters(in: .whitespaces)
  if s.contains(",") { return Double(s.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")) }
  return Double(passt(s, "^-?\\d{1,3}(\\.\\d{3})+$") ? s.replacingOccurrences(of: ".", with: "") : s)
}
