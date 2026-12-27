import Foundation

// Fahrerkarten (EU-Format, 1. und 2. Generation; .ddd, .c1b, .tgd, .esm) lesen und nach VO (EG) 561/2006 prüfen – wie web/index.html, Abschnitt „Fahrerkarte“.

public enum Taetigkeit: String, Sendable { case ruhe = "RUHE", bereit = "BEREIT", arbeit = "ARBEIT", lenken = "LENKEN" }
public struct Fahrerkarte: Sendable {
  public struct Wechsel: Equatable, Sendable { public var min: Int, art: Taetigkeit, beifahrer: Bool }
  public struct Tag: Sendable { public var datum: String, km: Int, wechsel: [Wechsel] }
  public struct Nutzung: Sendable { public let kennzeichen: String, kmBis: Int, ab: String, bis: String }
  public var kartenNr = "", gueltigBis = "", nachname = "", vorname = "", geburtstag = "", generation = 1
  public var tage: [Tag] = [], fahrzeuge: [Nutzung] = []
  public var name: String { zeile([vorname, nachname], " ") }
}
private let utcTag: DateFormatter = { let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd"; return f }()
/// Minuten seit 1970 (UTC) zu Beginn des Tages.
private func minuten(_ tag: String) -> Int { tageZwischen("1970-01-01", tag) * 1440 }

public func fahrerkarteLesen(_ daten: Data) throws -> Fahrerkarte {
  let b = [UInt8](daten); var bl: [String: [UInt8]] = [:], i = 0
  while i + 5 <= b.count {
    let len = Int(b[i + 3]) << 8 | Int(b[i + 4]); guard i + 5 + len <= b.count else { break }
    bl[String(format: "%04x|%d", Int(b[i]) << 8 | Int(b[i + 1]), b[i + 2])] = Array(b[(i + 5)..<(i + 5 + len)]); i += 5 + len
  }
  guard let id = bl["0520|2"] ?? bl["0520|0"], id.count >= 143 else { throw CloudFehler("Das ist keine lesbare Fahrerkarten-Datei (Identifikation fehlt).") }
  // Das erste Byte eines Textes nennt den Zeichensatz
  func text(_ b: [UInt8], _ von: Int, _ len: Int) -> String { String(String.UnicodeScalarView(b[(von + 1)..<(von + len)].filter { $0 >= 32 && $0 != 255 }.map { UnicodeScalar($0) })).trimmingCharacters(in: .whitespacesAndNewlines) }
  func zeit(_ b: [UInt8], _ i: Int) -> Int { b[i..<(i + 4)].reduce(0) { $0 << 8 | Int($1) } }
  func tag(_ s: Int) -> String { s == 0 ? "" : utcTag.string(from: Date(timeIntervalSince1970: Double(s))) }
  func bcd(_ i: Int) -> String { String(format: "%02d", Int(id[i] >> 4) * 10 + Int(id[i] & 15)) }
  var k = Fahrerkarte(); k.kartenNr = text(id, 0, 17); k.gueltigBis = tag(zeit(id, 61)); k.nachname = text(id, 65, 36); k.vorname = text(id, 101, 36); k.generation = bl["0505|2"] == nil ? 1 : 2
  if id[137] != 0 { k.geburtstag = "\(bcd(137))\(bcd(138))-\(bcd(139))-\(bcd(140))" }
  // Tätigkeiten: Ringpuffer mit Tagesdatensätzen. Fahrten mit altem Fahrtenschreiber stehen nur im ersten Teil, mit neuem nur im zweiten.
  var tage: [String: Fahrerkarte.Tag] = [:]
  for akt in [bl["0504|0"], bl["0504|2"]].compactMap({ $0 }) where akt.count > 4 {
    let ring = Array(akt[4...]), n = ring.count, neueste = Int(akt[2]) << 8 | Int(akt[3]); var pos = Int(akt[0]) << 8 | Int(akt[1])
    let r = { (i: Int) in Int(ring[i % n]) }
    for _ in 0..<3000 {
      let laenge = r(pos + 2) << 8 | r(pos + 3); if laenge < 12 || laenge > n { break }
      let s = (4..<8).reduce(0) { $0 << 8 | r(pos + $1) }
      let w = stride(from: 12, to: laenge - 1, by: 2).map { q -> Fahrerkarte.Wechsel in
        let v = r(pos + q) << 8 | r(pos + q + 1), ohneKarte = v >> 13 & 1 == 1 // Karte nicht gesteckt: keine Arbeitszeit
        return .init(min: v & 0x7ff, art: ohneKarte ? .ruhe : [.ruhe, .bereit, .arbeit, .lenken][v >> 11 & 3], beifahrer: v >> 15 & 1 == 1)
      }.filter { $0.min < 1440 }.sorted { $0.min < $1.min }
      // shortcut: kennen beide Teile denselben Tag, gilt der mit mehr Wechseln; kein Zusammenführen innerhalb des Tages
      if s != 0 { let d = tag(s); if w.count > tage[d]?.wechsel.count ?? -1 { tage[d] = .init(datum: d, km: r(pos + 10) << 8 | r(pos + 11), wechsel: w) } }
      if pos == neueste { break }; pos = (pos + laenge) % n
    }
  }
  k.tage = tage.values.sorted { $0.datum < $1.datum }
  // Beginnt ein Tag nicht mit einem Wechsel um 00:00, gilt die letzte Tätigkeit des Vortags weiter
  for i in k.tage.indices.dropFirst() {
    let v = k.tage[i - 1]; guard v.datum == plusTage(k.tage[i].datum, -1), var w = v.wechsel.last, k.tage[i].wechsel.first?.min ?? 1 > 0 else { continue }
    w.min = 0; k.tage[i].wechsel.insert(w, at: 0)
  }
  var schon: Set<String> = [], nutzung: [Fahrerkarte.Nutzung] = []
  for (vu, groesse) in [(bl["0505|0"], 31), (bl["0505|2"], 48)] {
    guard let vu else { continue }
    for i in stride(from: 2, through: vu.count - groesse, by: groesse) {
      let ab = zeit(vu, i + 6), bis = zeit(vu, i + 10), kz = text(vu, i + 15, 14); guard ab != 0, !kz.isEmpty, schon.insert("\(kz)|\(ab)").inserted else { continue }
      nutzung.append(.init(kennzeichen: kz, kmBis: Int(vu[i + 3]) << 16 | Int(vu[i + 4]) << 8 | Int(vu[i + 5]), ab: tag(ab), bis: tag(bis)))
    }
  }
  k.fahrzeuge = nutzung.sorted { $0.ab < $1.ab }; return k
}

public struct Tachotag: Sendable { public var minuten: [Taetigkeit: Int] = [:], beginn = "", ende = "", pausen = 0; public subscript(_ t: Taetigkeit) -> Int { minuten[t] ?? 0 } }
/// Minuten je Tätigkeit, Beginn und Ende in Ortszeit (die Karte zählt in UTC).
public func tachoTag(_ datum: String, _ w: [Fahrerkarte.Wechsel]) -> Tachotag {
  var t = Tachotag(), a: [(von: Int, bis: Int, art: Taetigkeit)] = []
  for (i, x) in w.enumerated() { let ende = i + 1 < w.count ? w[i + 1].min : 1440; if ende > x.min { t.minuten[x.art, default: 0] += ende - x.min; a.append((x.min, ende, x.art)) } }
  let aktiv = a.filter { $0.art != .ruhe }; guard let erster = aktiv.first, let letzter = aktiv.last else { return t }
  let ort = { uhrzeit(Date(timeIntervalSince1970: Double((minuten(datum) + $0) * 60))) }
  t.beginn = ort(erster.von); t.ende = ort(letzter.bis)
  t.pausen = a.filter { $0.art == .ruhe && $0.von >= erster.von && $0.bis <= letzter.bis }.reduce(0) { $0 + $1.bis - $1.von }; return t
}
private func taetigkeiten(_ t: Datensatz) -> [Fahrerkarte.Wechsel] {
  let l = (try? JSONSerialization.jsonObject(with: Data(t.text("aktivitaeten").utf8))) as? [[Any]] ?? []
  return l.compactMap { x in guard x.count > 1, let m = x[0] as? Int, let a = (x[1] as? String).flatMap(Taetigkeit.init) else { return nil }; return .init(min: m, art: a, beifahrer: false) }
}
/// Lenk- und Ruhezeiten für eine Folge von Tagen (Datensätze aus „tachotage“, nach Datum sortiert).
public func lenkzeitPruefung(_ tage: [Datensatz]) -> [String: [Hinweis]] {
  var h: [String: [Hinweis]] = [:], strahl: [(von: Int, bis: Int, art: Taetigkeit, tag: String)] = []
  func dazu(_ d: String, _ f: Farbe, _ x: String) { h[d, default: []].append(Hinweis(f, x)) }
  for t in tage {
    let d = t.text("datum"), basis = minuten(d), a = taetigkeiten(t), fahr = t.cent("fahrMin")
    for (i, w) in a.enumerated() { strahl.append((basis + w.min, basis + (i + 1 < a.count ? a[i + 1].min : 1440), w.art, d)) }
    if fahr > 600 { dazu(d, .rot, "Tageslenkzeit \(stdText(fahr)) (max. 10 h)") } else if fahr > 540 { dazu(d, .gelb, "Tageslenkzeit \(stdText(fahr)) (über 9 h, max. 2× pro Woche)") }
  }
  var vorige: Int?
  for (w, l) in Dictionary(grouping: tage, by: { kw($0.text("datum")) }).sorted(by: { $0.key < $1.key }) {
    let lenken = l.reduce(0) { $0 + $1.cent("fahrMin") }, lang = l.filter { $0.cent("fahrMin") > 540 }.count, letzter = l.last!.text("datum"), kurz = w.dropFirst(5)
    if lang > 2 { dazu(letzter, .rot, "\(lang) Tage über 9 h Lenkzeit in \(kurz) (max. 2)") }
    if lenken > 56 * 60 { dazu(letzter, .rot, "Wochenlenkzeit \(stdText(lenken)) in \(kurz) (max. 56 h)") }
    if let vorige, lenken + vorige > 90 * 60 { dazu(letzter, .rot, "Lenkzeit in zwei Wochen \(stdText(lenken + vorige)) (max. 90 h)") }
    vorige = lenken
  }
  // Fahrtunterbrechung: nach 4,5 h Lenken 45 min Pause (oder 15 + 30)
  strahl.sort { $0.von < $1.von }
  var lenken = 0, teil15 = false
  for s in strahl {
    let dauer = s.bis - s.von
    if s.art == .lenken { lenken += dauer; if lenken > 270 { dazu(s.tag, .rot, "über 4,5 h gelenkt ohne 45 min Pause (\(stdText(lenken)))"); lenken = 0; teil15 = false } }
    else if s.art == .ruhe { if dauer >= 45 || (teil15 && dauer >= 30) { lenken = 0; teil15 = false } else if dauer >= 15 { teil15 = true } }
  }
  // Tägliche Ruhezeit: in den 24 h ab Arbeitsbeginn mindestens 11 h am Stück (9 h verkürzt)
  for t in tage {
    let d = t.text("datum"), basis = minuten(d); guard let start = strahl.first(where: { $0.von >= basis && $0.von < basis + 1440 && $0.art != .ruhe })?.von else { continue }
    let ende = start + 1440; var laengste = 0, lauf = 0, letztes = start
    for s in strahl where s.bis > start && s.von < ende {
      let a = max(s.von, start), e = min(s.bis, ende)
      if a > letztes { lauf += a - letztes } // Lücke ohne Aufzeichnung zählt als Ruhe
      if s.art == .ruhe { lauf += e - a } else { laengste = max(laengste, lauf); lauf = 0 }
      letztes = e
    }
    laengste = max(laengste, lauf + max(0, ende - letztes))
    if laengste < 540 { dazu(d, .rot, "tägliche Ruhezeit nur \(stdText(laengste)) (mind. 9 h, regulär 11 h)") } else if laengste < 660 { dazu(d, .gelb, "verkürzte Ruhezeit \(stdText(laengste)) (max. 3× zwischen zwei Wochenruhezeiten)") }
  }
  return h
}
/// Gleicher Text = gleiche Kennung, auf allen Geräten – erneutes Einlesen legt nichts doppelt an.
public func kennungAus(_ text: String) -> String {
  var h: [UInt32] = [0x811c9dc5, 0x01000193, 0x12345678, 0x9e3779b9]
  for c in text.utf16 { for (i, f) in [16777619, 2246822519, 3266489917, 668265263].enumerated() { h[i] = (h[i] ^ UInt32(c)) &* UInt32(f) } }
  let x = Array(h.map { String(format: "%08x", $0) }.joined())
  return [0..<8, 8..<12, 12..<16, 16..<20, 20..<32].map { String(x[$0]) }.joined(separator: "-")
}

public struct TachoErgebnis: Sendable { public var tage = 0, zeiten = 0, uebersprungen = 0, monat = "" }
public struct TachoZeile: Identifiable, Sendable { public let t: Datensatz, gebucht: Int, abgleich: String, hinweise: [Hinweis]; public var id: String { t.id } }

@MainActor public extension Stand {
  func tachotage(_ id: String, _ von: String = "", _ bis: String = "9999") -> [Datensatz] { mitFeld("tachotage", "mitarbeiterId", id).filter { $0.text("datum") >= von && $0.text("datum") <= bis }.sorted { $0.text("datum") < $1.text("datum") } }
  func letzteAuslesung(_ id: String) -> String { mitFeld("personaleintraege", "mitarbeiterId", id).filter { $0.art == "FAHRERKARTE" }.map { $0.text("datum") }.max() ?? "" }
  func mitarbeiter(karte k: Fahrerkarte) -> Datensatz? {
    let nr = { (s: String) in s.filter { !$0.isWhitespace } }
    return personal.first { !$0.text("fahrerkarteNr").isEmpty && nr($0.text("fahrerkarteNr")) == nr(k.kartenNr) } ?? mitarbeiterNamens(k.name)
  }
  func unbekannteKennzeichen(_ k: Fahrerkarte) -> [String] { Set(k.fahrzeuge.map(\.kennzeichen)).filter { fahrzeug(kz: $0) == nil }.sorted() }
  /// Kennzeichen von der Karte einem Fahrzeug als weitere Schreibweise merken.
  func merkeAlias(_ kz: String, fahrzeug id: String) {
    guard var z = satz("fahrzeuge", id) else { return }; var l = z.text("aliase").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    if !l.contains(kz) { l.append(kz) }; z.setze("aliase", l.joined(separator: ", ")); merke("fahrzeuge", z)
  }
  @discardableResult func uebernimm(karte k: Fahrerkarte, daten: Data, datei: String, fuer id: String, zeiten mitZeiten: Bool) throws -> TachoErgebnis {
    guard var m = mitarbeiter(id) else { throw CloudFehler("Diese Person gibt es nicht mehr") }
    var r = TachoErgebnis()
    if !anlagen(id).contains(where: { $0.text("anzeigename") == "Fahrerkarte – " + datei }) { try legeAnlage(id, name: datei, daten: daten, vorspann: "Fahrerkarte – ") }
    m.setze("fahrerkarteNr", k.kartenNr); if m.text("fahrerkarteBis") < k.gueltigBis { m.setze("fahrerkarteBis", k.gueltigBis) }
    if m.text("geburtstag").isEmpty { m.setzeDatum("geburtstag", k.geburtstag) }
    var aliase = m.text("aliase").split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }; let anders = "\(k.nachname), \(k.vorname)"; if !aliase.contains(anders) { aliase.append(anders) }
    m.setze("aliase", aliase.joined(separator: "; ")); merke("mitarbeiter", m)
    for t in k.tage {
      let s = tachoTag(t.datum, t.wechsel); guard s[.lenken] + s[.arbeit] + s[.bereit] > 0 else { continue }
      var kz: [String] = []; for f in k.fahrzeuge where f.ab <= t.datum && (f.bis.isEmpty ? f.ab : f.bis) >= t.datum { let n = fahrzeug(kz: f.kennzeichen)?.text("kennzeichen") ?? f.kennzeichen; if !kz.contains(n) { kz.append(n) } }
      let akt = "[" + t.wechsel.map { "[\($0.min),\"\($0.art.rawValue)\",\($0.beifahrer ? 1 : 0)]" }.joined(separator: ",") + "]"
      merke("tachotage", Datensatz(["id": .text(kennungAus("tacho|\(k.kartenNr)|\(t.datum)")), "firmaId": .text(""), "mitarbeiterId": .text(id), "kartenNr": .text(k.kartenNr), "fahrerName": .text(k.name), "datum": .text(t.datum),
        "fahrMin": .zahl(Double(s[.lenken])), "arbeitMin": .zahl(Double(s[.arbeit])), "bereitMin": .zahl(Double(s[.bereit])), "ruheMin": .zahl(Double(s[.ruhe])), "beginn": .text(s.beginn), "ende": .text(s.ende), "km": .zahl(Double(t.km)), "fahrzeuge": .text(kz.joined(separator: ", ")), "aktivitaeten": .text(akt)]))
      r.tage += 1
      guard mitZeiten, !s.beginn.isEmpty else { continue }
      let da = zeiten(id, t.datum, t.datum)
      if da.contains(where: { !["TACHO", "PLAN"].contains($0.text("quelle")) }) { r.uebersprungen += 1; continue }
      for z in da where z.text("quelle") == "PLAN" { entferne("zeiten", z) }
      merke("zeiten", Datensatz(["id": .text(kennungAus("tachozeit|\(id)|\(t.datum)")), "firmaId": .text(""), "mitarbeiterId": .text(id), "datum": .text(t.datum), "beginn": .text(s.beginn), "ende": .text(s.ende), "pauseMin": .zahl(Double(s.pausen)), "art": .text("ARBEIT"), "quelle": .text("TACHO"), "bestaetigt": .bool(true),
        "notiz": .text("Fahrerkarte: Lenken \(stdText(s[.lenken])), Arbeit \(stdText(s[.arbeit])), Bereitschaft \(stdText(s[.bereit]))")]))
      r.zeiten += 1; r.monat = String(t.datum.prefix(7))
    }
    for f in k.fahrzeuge { if var z = fahrzeug(kz: f.kennzeichen), f.kmBis > z.cent("kmStand") { z.setze("kmStand", f.kmBis); merke("fahrzeuge", z) } }
    merke("personaleintraege", Datensatz(["id": .text(kennung()), "firmaId": .text(""), "mitarbeiterId": .text(id), "art": .text("FAHRERKARTE"), "datum": .text(heute()), "bis": .text(plusTage(heute(), 28)), "text": .text("Fahrerkarte ausgelesen: \(k.tage.count) Tage, Datei \(datei)")]))
    return r
  }
  /// Hinweise im Zeitraum; zwei Wochen Vorlauf für die Doppelwoche.
  func lenkHinweise(_ id: String, _ von: String, _ bis: String) -> [String: [Hinweis]] { lenkzeitPruefung(tachotage(id, plusTage(von, -14), bis)).filter { $0.key >= von } }
  func lenkVerstoesse(_ id: String, _ von: String, _ bis: String) -> [String] { lenkHinweise(id, von, bis).sorted { $0.key < $1.key }.flatMap { d, l in l.filter { $0.farbe == .rot }.map { "\(datumText(d)): \($0.text)" } } }
  /// Fahrerkarte gegen die erfassten Arbeitszeiten desselben Tages.
  func tachoZeilen(_ id: String, _ von: String, _ bis: String) -> [TachoZeile] {
    let h = lenkHinweise(id, von, bis)
    return tachotage(id, von, bis).map { t in
      let d = t.text("datum"), gebucht = zeiten(id, d, d).filter(zeitZaehlt).reduce(0) { $0 + (zeitDauer($1) ?? 0) }, diff = t.cent("fahrMin") + t.cent("arbeitMin") - gebucht
      return TachoZeile(t: t, gebucht: gebucht, abgleich: abs(diff) < 30 ? "stimmt" : diff > 0 ? "Tacho \(stdText(diff)) mehr" : "gebucht \(stdText(-diff)) mehr", hinweise: h[d] ?? [])
    }
  }
  /// nil, wenn für den Monat keine Fahrerkarten-Daten da sind.
  func tachoXlsx(_ leute: [Datensatz], _ monat: String) -> Data? {
    let von = monat + "-01", bis = monatsEnde(monat), l = leute.map { ($0, tachotage($0.id, von, bis)) }.filter { !$0.1.isEmpty }; guard !l.isEmpty else { return nil }
    let s = { (t: [Datensatz], k: String) in t.reduce(0) { $0 + $1.cent(k) } }
    let kopf = ["Fahrer", "Karte", "Tage", "Lenken (Std.)", "Arbeit (Std.)", "Bereitschaft (Std.)", "km", "Verstöße"].map(Zelle.text)
    let uebersicht = Excelblatt(name: "Übersicht", zeilen: [kopf] + l.map { m, t -> [Zelle] in
      [.text(m.text("name")), .text(m.text("fahrerkarteNr")), .ganz(t.count), .std(s(t, "fahrMin")), .std(s(t, "arbeitMin")), .std(s(t, "bereitMin")), .ganz(s(t, "km")), .ganz(lenkVerstoesse(m.id, von, bis).count)]
    }, breiten: [24, 20, 8, 12, 12, 16, 10, 10], fett: [0])
    return xlsx([uebersicht] + l.map { m, tage in
      let h = lenkHinweise(m.id, von, bis), nr = m.text("fahrerkarteNr")
      var z: [[Zelle]] = [[.text("Fahrerkarte \(kurzMonat(monat)) – \(m.text("name"))" + (nr.isEmpty ? "" : " (Karte \(nr))"))], [],
        ["Datum", "Wochentag", "Beginn", "Ende", "Lenken (Std.)", "Arbeit (Std.)", "Bereitschaft (Std.)", "Pausen im Tag (Std.)", "Arbeitszeit gesamt (Std.)", "km", "Fahrzeuge", "Hinweise VO 561/2006"].map(Zelle.text)]
      for t in tage {
        let d = t.text("datum"), f = t.cent("fahrMin"), a = t.cent("arbeitMin"), vorn: [Zelle] = [.datum(d), .text(wochentag(d)), .uhr(t.text("beginn")), .uhr(t.text("ende"))]
        z.append(vorn + [.std(f), .std(a), .std(t.cent("bereitMin")), .std(tachoTag(d, taetigkeiten(t)).pausen), .std(f + a), .ganz(t.cent("km")), .text(t.text("fahrzeuge")), .text((h[d] ?? []).map(\.text).joined(separator: "; "))])
      }
      let f = s(tage, "fahrMin"), a = s(tage, "arbeitMin")
      z += [[], ["Summe", "", "", "", .std(f), .std(a), .std(s(tage, "bereitMin")), "", .std(f + a), .ganz(s(tage, "km"))]]
      return Excelblatt(name: m.text("name"), zeilen: z, breiten: [12, 12, 8, 8, 12, 12, 16, 16, 18, 8, 24, 60], fett: [0, 2, z.count - 1])
    })
  }
}
