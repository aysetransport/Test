import Foundation

// Excel-Dateien ohne fremde Bibliothek, Byte für Byte wie xlsxErstellen() in web/index.html.

public enum Zelle: Sendable, ExpressibleByStringLiteral {
  case text(String), zahl(Double), datum(String), uhr(String), geld(Int), std(Int), formel(String, String)
  public init(stringLiteral s: String) { self = .text(s) }
  static func ganz(_ n: Int) -> Zelle { .zahl(Double(n)) }
}
public struct Excelblatt: Sendable {
  public var name: String, zeilen: [[Zelle]], breiten: [Int] = [], fett: Set<Int> = []
}
private func spalte(_ i: Int) -> String { var s = "", n = i + 1; while n > 0 { s = String(UnicodeScalar(UInt8(65 + (n - 1) % 26))) + s; n = (n - 1) / 26 }; return s }
private func xmlText(_ t: String) -> String {
  t.unicodeScalars.reduce(into: "") { a, c in
    switch c { case "<": a += "&lt;"; case ">": a += "&gt;"; case "&": a += "&amp;"; case "\"": a += "&quot;"; default: if c.value >= 32 || [9, 10, 13].contains(c.value) { a.unicodeScalars.append(c) } }
  }
}
private func zelleXml(_ c: Zelle, _ ref: String, fett: Bool) -> String {
  let wert = { (f: Int, z: Double) in "<c r=\"\(ref)\" s=\"\(f)\"><v>\(zahlText(z))</v></c>" }
  switch c {
  case .text(let t): return t.isEmpty ? "" : "<c r=\"\(ref)\" t=\"inlineStr\"\(fett ? " s=\"5\"" : "")><is><t xml:space=\"preserve\">\(xmlText(t))</t></is></c>"
  case .zahl(let z): return "<c r=\"\(ref)\"\(fett ? " s=\"5\"" : "")><v>\(zahlText(z))</v></c>"
  case .datum(let d): return d.isEmpty ? "" : wert(1, Double(tageZwischen("1899-12-30", d)))
  case .uhr(let t): return zeitMin(t).map { wert(2, Double($0) / 1440) } ?? ""
  case .geld(let c): return wert(3, Double(c) / 100)
  case .std(let m): return wert(4, (Double(m) / 60 * 100).rounded() / 100)
  case .formel(let f, let t): return "<c r=\"\(ref)\" t=\"str\"><f>\(xmlText(f))</f><v>\(xmlText(t))</v></c>"
  }
}
func blattXml(_ b: Excelblatt) -> String {
  let kopf = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>", cols = b.breiten.enumerated().map { "<col min=\"\($0.offset + 1)\" max=\"\($0.offset + 1)\" width=\"\($0.element)\" customWidth=\"1\"/>" }.joined()
  let zeilen = b.zeilen.enumerated().map { r, z in "<row r=\"\(r + 1)\">" + z.enumerated().map { zelleXml($0.element, spalte($0.offset) + String(r + 1), fett: b.fett.contains(r)) }.joined() + "</row>" }.joined()
  return kopf + "<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\">\n    " + (cols.isEmpty ? "" : "<cols>\(cols)</cols>") + "<sheetData>\(zeilen)</sheetData></worksheet>"
}
public func xlsx(_ blaetter: [Excelblatt]) -> Data {
  let kopf = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>", paket = "http://schemas.openxmlformats.org/package/2006/", amt = "http://schemas.openxmlformats.org/officeDocument/2006/relationships", haupt = "http://schemas.openxmlformats.org/spreadsheetml/2006/main", typ = "application/vnd.openxmlformats-officedocument.spreadsheetml."
  let n = blaetter.indices.map { $0 + 1 }
  let namen = blaetter.enumerated().map { i, b in xmlText(String((b.name.isEmpty ? "Blatt \(i + 1)" : b.name).replacingOccurrences(of: "[\\\\/?*\\[\\]:]", with: " ", options: .regularExpression).prefix(31))) }
  let teile = [
    ("[Content_Types].xml", kopf + "<Types xmlns=\"\(paket)content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/xl/workbook.xml\" ContentType=\"\(typ)sheet.main+xml\"/><Override PartName=\"/xl/styles.xml\" ContentType=\"\(typ)styles+xml\"/>"
      + n.map { "<Override PartName=\"/xl/worksheets/sheet\($0).xml\" ContentType=\"\(typ)worksheet+xml\"/>" }.joined() + "</Types>"),
    ("_rels/.rels", kopf + "<Relationships xmlns=\"\(paket)relationships\"><Relationship Id=\"rId1\" Type=\"\(amt)/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>"),
    ("xl/workbook.xml", kopf + "<workbook xmlns=\"\(haupt)\" xmlns:r=\"\(amt)\"><sheets>" + zip(n, namen).map { "<sheet name=\"\($1)\" sheetId=\"\($0)\" r:id=\"rId\($0)\"/>" }.joined() + "</sheets></workbook>"),
    ("xl/_rels/workbook.xml.rels", kopf + "<Relationships xmlns=\"\(paket)relationships\">" + n.map { "<Relationship Id=\"rId\($0)\" Type=\"\(amt)/worksheet\" Target=\"worksheets/sheet\($0).xml\"/>" }.joined() + "<Relationship Id=\"rId\(n.count + 1)\" Type=\"\(amt)/styles\" Target=\"styles.xml\"/></Relationships>"),
    ("xl/styles.xml", kopf + "<styleSheet xmlns=\"\(haupt)\"><numFmts count=\"3\"><numFmt numFmtId=\"164\" formatCode=\"dd.mm.yyyy\"/><numFmt numFmtId=\"165\" formatCode=\"hh:mm\"/><numFmt numFmtId=\"166\" formatCode=\"#,##0.00 &quot;€&quot;\"/></numFmts><fonts count=\"2\"><font><sz val=\"11\"/><name val=\"Calibri\"/></font><font><b/><sz val=\"11\"/><name val=\"Calibri\"/></font></fonts><fills count=\"2\"><fill><patternFill patternType=\"none\"/></fill><fill><patternFill patternType=\"gray125\"/></fill></fills><borders count=\"1\"><border/></borders><cellStyleXfs count=\"1\"><xf/></cellStyleXfs><cellXfs count=\"6\"><xf/><xf numFmtId=\"164\" applyNumberFormat=\"1\"/><xf numFmtId=\"165\" applyNumberFormat=\"1\"/><xf numFmtId=\"166\" applyNumberFormat=\"1\"/><xf numFmtId=\"2\" applyNumberFormat=\"1\"/><xf fontId=\"1\" applyFont=\"1\"/></cellXfs></styleSheet>"),
  ] + zip(n, blaetter).map { ("xl/worksheets/sheet\($0).xml", blattXml($1)) }
  return zip(teile.map { ($0.0, Data($0.1.utf8)) })
}

private let crcTabelle: [UInt32] = (0..<256).map { n in (0..<8).reduce(UInt32(n)) { c, _ in c & 1 == 1 ? 0xEDB88320 ^ (c >> 1) : c >> 1 } }
/// Zip ohne Kompression.
private func zip(_ dateien: [(String, Data)]) -> Data {
  func u16(_ n: Int) -> [UInt8] { [UInt8(n & 255), UInt8(n >> 8 & 255)] }
  func u32(_ n: Int) -> [UInt8] { u16(n & 0xffff) + u16(n >> 16 & 0xffff) }
  var aus = Data(), zentral = Data()
  for (name, d) in dateien {
    let n = Array(name.utf8), crc = Int(~d.reduce(0xffffffff as UInt32) { crcTabelle[Int(($0 ^ UInt32($1)) & 255)] ^ ($0 >> 8) }), pos = aus.count
    let mitte = u16(0x0800) + u16(0) + u16(0) + u16(0x21) + u32(crc) + u32(d.count) + u32(d.count) + u16(n.count)
    aus.append(contentsOf: u32(0x04034b50) + u16(20) + mitte + u16(0) + n); aus.append(d)
    zentral.append(contentsOf: u32(0x02014b50) + u16(20) + u16(20) + mitte + u16(0) + u16(0) + u16(0) + u16(0) + u32(0) + u32(pos) + n)
  }
  let start = aus.count; aus.append(zentral)
  aus.append(contentsOf: u32(0x06054b50) + u16(0) + u16(0) + u16(dateien.count) + u16(dateien.count) + u32(zentral.count) + u32(start) + u16(0)); return aus
}

@MainActor public extension Stand {
  /// Arbeitszeitnachweis eines Monats: Übersicht und ein Blatt je Person.
  func zeitenXlsx(_ liste: [Datensatz], _ monat: String) -> Data {
    let z = liste.map { ($0, zeitMonat($0, monat)) }, std = { (m: Int?) -> Zelle in m.map(Zelle.std) ?? "" }
    let titel = ["Mitarbeiter", "Pers.-Nr.", "Arbeitstage", "Ist (Std.)", "Soll (Std.)", "Saldo (Std.)", "Sonntag", "Feiertag", "Nacht", "Verstöße ArbZG", "Entwürfe offen"].map(Zelle.text)
    let uebersicht = Excelblatt(name: "Übersicht", zeilen: [titel] + z.map { m, z -> [Zelle] in
      [.text(m.text("name")), .text(m.text("personalnummer")), .ganz(z.arbeitstage), .std(z.summe), std(z.soll), std(z.ueber), .std(z.sonntag), .std(z.feiertag), .std(z.nacht), .ganz(z.verstoesse), .ganz(z.entwuerfe)]
    }, breiten: [24, 10, 12, 10, 10, 10, 10, 10, 10, 14, 14], fett: [0])
    return xlsx([uebersicht] + z.map { zeitenBlatt($0, $1, monat) })
  }
  private func zeitenBlatt(_ m: Datensatz, _ z: Zeitmonat, _ monat: String) -> Excelblatt {
    let kopf = ["Datum", "Wochentag", "Beginn", "Ende", "Pause (min)", "Arbeit (Std.)", "Art", "Herkunft", "Bestätigt", "Feiertag", "Abwesend", "Hinweise", "Notiz"].map(Zelle.text)
    var l: [[Zelle]] = [[.text("Arbeitszeitnachweis \(kurzMonat(monat)) – \(m.text("name"))" + (m.text("personalnummer").isEmpty ? "" : " (Pers.-Nr. \(m.text("personalnummer")))"))], [], kopf]
    for t in z.tage {
      let vorn: [Zelle] = [.datum(t.datum), .text(wochentag(t.datum))]
      if t.eintraege.isEmpty { if !t.abwesend.isEmpty || !t.feiertag.isEmpty { l.append(vorn + ["", "", "", "", "", "", "", .text(t.feiertag), .text(t.abwesend), "", ""]) }; continue }
      for (i, x) in t.eintraege.enumerated() {
        let mitte: [Zelle] = [.uhr(x.text("beginn")), .uhr(x.text("ende")), .ganz(x.cent("pauseMin")), .std(zeitDauer(x) ?? 0), .text(zeitArten.wort(x.art).l), .text(x.text("quelle") == "PLAN" ? "Entwurf aus Plan – nicht bestätigt" : zeitQuellen.wort(x.text("quelle")).l)]
        l.append(vorn + mitte + [.text(zeitZaehlt(x) ? "ja" : "nein (Entwurf)"), .text(t.feiertag), .text(t.abwesend), .text(i == t.eintraege.count - 1 ? t.hinweise.map(\.text).joined(separator: "; ") : ""), .text(x.text("notiz"))])
      }
    }
    let ende = { (n: String, w: Int?) -> [Zelle] in [.text(n), "", "", "", "", w.map(Zelle.std) ?? ""] }
    l += [[], ende("Summe Arbeit (Std.)", z.summe), ende("Soll (Std.)", z.soll), ende("Saldo (Std.)", z.ueber), ende("Sonntag (Std.)", z.sonntag), ende("Feiertag (Std.)", z.feiertag), ende("Nacht 23–6 (Std.)", z.nacht)]
    return Excelblatt(name: m.text("name"), zeilen: l, breiten: [12, 12, 8, 8, 10, 12, 12, 22, 14, 18, 14, 50, 30], fett: [0, 2])
  }
  /// Schadenstracker: Übersicht mit Sprungmarken und ein Blatt je Tour.
  func schadenTrackerXlsx() -> Data {
    var gruppen: [(k: String, l: [Datensatz])] = []
    for f in alle("faelle").sorted(by: { ($0.text("schadensdatum"), $0.text("fallnummer")) < ($1.text("schadensdatum"), $1.text("fallnummer")) }) {
      let k = [f.text("tour"), f.text("fahrzeug"), "Ohne Tour"].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty }!
      if let i = gruppen.firstIndex(where: { $0.k == k }) { gruppen[i].l.append(f) } else { gruppen.append((k, [f])) }
    }
    var namen: Set = ["Übersicht"]
    let blaetter = gruppen.map { g -> (name: String, k: String, l: [Datensatz]) in
      let r = String(g.k.replacingOccurrences(of: "[\\\\/?*\\[\\]:']", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces).prefix(28)), roh = r.isEmpty ? "Tour" : r
      var n = roh, i = 2; while !namen.insert(n).inserted { n = "\(roh.prefix(24)) (\(i))"; i += 1 }; return (n, g.k, g.l)
    }
    let summe = { (l: [Datensatz], k: String) -> Zelle in .geld(l.reduce(0) { $0 + $1.cent(k) }) }, cent = { (f: Datensatz, k: String) -> Zelle in f.zahl(k) == nil ? "" : .geld(f.cent(k)) }
    let kopf = ["Tour", "Fälle", "offen", "Forderung", "Vergleich", "Blatt"].map(Zelle.text), fallKopf = ["Fall-Nr.", "Datum", "Kunde", "Schaden", "Betrag", "Status", "Fahrzeug", "Fahrer", "Anlagen"].map(Zelle.text)
    let uebersicht = Excelblatt(name: "Übersicht", zeilen: [kopf] + blaetter.map { b -> [Zelle] in
      [.text(b.k), .ganz(b.l.count), .ganz(b.l.filter(fallOffen).count), summe(b.l, "forderungCent"), summe(b.l, "vergleichCent"), .formel("HYPERLINK(\"#'\(b.name)'!A1\",\"öffnen\")", "öffnen")]
    }, breiten: [28, 8, 8, 14, 14, 10], fett: [0])
    return xlsx([uebersicht] + blaetter.map { b in
      Excelblatt(name: b.name, zeilen: [fallKopf] + b.l.map { f -> [Zelle] in
        let kunde = zeile([f.text("kundeName"), f.text("kundeFirma")], ", "), status = fallStatus.wort(f.status).l, anl = anlagen(f.id).map { $0.text("anzeigename") }.joined(separator: ", ")
        return [.text(f.text("fallnummer")), .datum(f.text("schadensdatum")), .text(kunde), .text(String(f.text("beschreibung").prefix(300))), cent(f, "forderungCent"), .text(status), .text(f.text("fahrzeug")), .text(f.text("fahrer")), .text(anl)]
      }, breiten: [12, 12, 24, 40, 12, 14, 12, 18, 30], fett: [0])
    })
  }
}
/// „Mär 2025“
public func kurzMonat(_ m: String) -> String { ["Jan", "Feb", "Mär", "Apr", "Mai", "Jun", "Jul", "Aug", "Sep", "Okt", "Nov", "Dez"][max(0, min(11, (Int(m.dropFirst(5).prefix(2)) ?? 1) - 1))] + " " + m.prefix(4) }
