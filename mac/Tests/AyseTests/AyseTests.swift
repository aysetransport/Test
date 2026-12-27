import AppKit
import PDFKit
import XCTest
@testable import AyseCRM
@testable import AyseKern

@MainActor final class AyseTests: XCTestCase {
  private func ordner() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }
  private func leer() -> Stand { Stand(ordner: ordner(), token: "") { _ in } }
  private func vorlage() throws -> (stand: Stand, web: [String: Any]) {
    let j = try JSONSerialization.jsonObject(with: Data(contentsOf: XCTUnwrap(Bundle.module.url(forResource: "paritaet", withExtension: "json")))) as! [String: Any]
    let stand = leer(); stand.einstellungen = j["einstellungen"] as! [String: String]
    for (t, l) in j["tabellen"] as! [String: [[String: Any]]] { for d in l { stand.merke(t, Datensatz(d.mapValues(Wert.init))) } }
    return (stand, j["web"] as! [String: Any])
  }
  private func glatt(_ s: String) -> String { s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).replacingOccurrences(of: "> <", with: "><") }

  /// Beträge, Status, Druckfassung und E-Rechnung stimmen mit der Web-App überein (Vorlage: Tests/paritaet.js).
  func testRechnetWieDieWebApp() throws {
    let (s, web) = try vorlage()
    for (id, roh) in web["belege"] as! [String: [String: Any]] {
      let b = try XCTUnwrap(s.beleg(id)), z = { (k: String) in roh[k] as? Int }
      XCTAssertEqual([b.summen.netto, b.summen.mwst, b.summen.brutto, s.offen(b), s.umsatz(b)], [z("netto"), z("mwst"), z("brutto"), z("offen"), z("umsatz")], id)
      XCTAssertEqual(s.marke(b).text, roh["marke"] as? String, id)
      XCTAssertEqual(s.loeschbar(b), roh["loeschbar"] as? Bool, id)
      XCTAssertEqual(glatt(s.belegHtml(b)), glatt(roh["html"] as! String), id)
      if b.art != "ANGEBOT" {
        XCTAssertEqual(glatt(s.eRechnungXml(b)), glatt(roh["xml"] as! String), id)
        XCTAssertEqual(s.eRechnungLuecken(b), roh["luecken"] as? [String], id)
      }
    }
    XCTAssertEqual(["RECHNUNG", "ANGEBOT", "GUTSCHRIFT"].map { s.naechsteNummer($0, jahr: "2026") }, web["nummern"] as? [String])
    for p in web["geld"] as! [[Any]] { XCTAssertEqual(geldLesen(p[0] as! String), p[1] as? Int, "\(p[0])") }
    for p in web["mengen"] as! [[Any]] { XCTAssertEqual(mengeLesen(p[0] as! String), p[1] as? Double, "\(p[0])") }
    XCTAssertEqual(geldLesen("-12,50"), -1250)
  }

  func testRundetAufDenCentGenau() {
    for h in 1...2000 { for c in stride(from: 50, through: 60_000, by: 149) {
      let soll = (h * c + 50) / 100
      if Position(menge: Double(h) / 100, einzelCent: c).summe != soll || Position(menge: Double(h) / 100, einzelCent: -c).summe != -soll { return XCTFail("\(h)/100 × \(c)") }
    } }
  }

  func testKorrekturrechnungErsetztErstBeimVersenden() {
    let s = leer()
    s.merke("auftraggeber", Datensatz(["id": .text("f0000001"), "name": .text("Test")]))
    let r = s.neuerBeleg("RECHNUNG", firma: "f0000001"); var b = s.beleg(r)!
    b.setzePositionen([Position(bez: "Montage", menge: 2, einzelCent: 25000)]); s.speichereBeleg(b)
    XCTAssertTrue(s.bearbeitbar(b)); s.versendet(s.beleg(r)!, wie: "Post"); XCTAssertFalse(s.bearbeitbar(s.beleg(r)!))
    s.zahlung(s.beleg(r)!, cent: 10000, am: "2026-11-01"); XCTAssertEqual(s.beleg(r)?.status, "TEILBEZAHLT")
    s.merke("touren", Datensatz(["id": .text("a0000001"), "belegId": .text(r), "unbekanntesFeld": .text("bleibt")]))
    let k = s.korrektur(s.beleg(r)!)
    XCTAssertEqual(s.beleg(r)?.status, "TEILBEZAHLT", "alte Rechnung gilt weiter, solange die Korrektur Entwurf ist")
    s.versendet(s.beleg(k)!, wie: "Post")
    XCTAssertEqual(s.beleg(r)?.status, "STORNIERT"); XCTAssertEqual(s.beleg(r)?.text("ersetztDurch"), k)
    XCTAssertEqual(s.beleg(k)?.status, "TEILBEZAHLT"); XCTAssertEqual(s.offen(s.beleg(k)!), 59500 - 10000)
    XCTAssertEqual(s.satz("touren", "a0000001")?.text("belegId"), k); XCTAssertEqual(s.satz("touren", "a0000001")?.text("unbekanntesFeld"), "bleibt")
    XCTAssertFalse(s.darfZurueckAufEntwurf(s.beleg(r)!))
    // versehentlich bezahlt → wieder unbezahlt, mit Vermerk
    s.zahlung(s.beleg(k)!, cent: 49500, am: heute()); XCTAssertEqual(s.beleg(k)?.status, "BEZAHLT")
    s.berichtigen(s.beleg(k)!, status: "GUELTIG", bezahlt: 0, am: "", mahnstufe: 0, grund: "Test")
    XCTAssertEqual(s.beleg(k)?.status, "OFFEN"); XCTAssertEqual(s.beleg(k)?.felder["bezahltAm"], .null)
    XCTAssertTrue(s.alle("aktivitaeten").contains { $0.text("text").contains("berichtigt: Status Bezahlt → Offen") })
  }

  func testStandUeberstehtNeustartUndBeschaedigteDatei() throws {
    let o = ordner(), s = Stand(ordner: o, token: "") { _ in }
    s.merke("belege", Datensatz(["id": .text("b0000001"), "menge": .zahl(0.1), "da": .bool(true), "weg": .null])); s.einstellungen["name"] = "X"; s.speichere()
    let neu = Stand(ordner: o, token: "") { _ in }
    XCTAssertEqual(neu.beleg("b0000001")?.felder, s.beleg("b0000001")?.felder); XCTAssertEqual(neu.wartend, 1); XCTAssertEqual(neu.einstellung("name"), "X")
    try Data("kaputt".utf8).write(to: o.appendingPathComponent("stand.json"))
    let danach = Stand(ordner: o, token: "") { _ in }
    XCTAssertFalse(danach.fehler.isEmpty); XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: o.path).contains { $0.hasPrefix("stand-defekt") })
  }

  /// Zwei Macs am echten Cloud-Skript (cloud/test/mock-server.js, Adresse in CLOUD_TEST).
  func testAbgleichMitDemCloudSkript() async throws {
    guard let url = ProcessInfo.processInfo.environment["CLOUD_TEST"] else { throw XCTSkip("CLOUD_TEST fehlt") }
    _ = try? await cloudAufruf(url, "pinFestlegen", ["geheim-2026"])
    let a = leer(), b = leer(); a.einstellungen["apiUrl"] = url; b.einstellungen["apiUrl"] = url
    do { try await a.anmelden(login: "", passwort: "falsch-falsch"); XCTFail("falsche PIN angenommen") } catch {}
    try await a.anmelden(login: "", passwort: "geheim-2026"); try await b.anmelden(login: "", passwort: "geheim-2026")
    let f = UUID().uuidString.lowercased()
    a.merke("auftraggeber", Datensatz(["id": .text(f), "name": .text("Möbel Krause")]))
    let r = a.neuerBeleg("RECHNUNG", firma: f); var x = a.beleg(r)!; x.setzePositionen([Position(bez: "Montage", einheit: "Std", menge: 1.5, einzelCent: 4500)]); a.speichereBeleg(x)
    await a.abgleichen(); XCTAssertEqual(a.fehler, ""); XCTAssertEqual(a.wartend, 0)
    await b.pruefeStand(); XCTAssertEqual(b.fehler, "")
    XCTAssertEqual(b.beleg(r)?.positionen, x.positionen); XCTAssertEqual(b.firmaName(f), "Möbel Krause")
    b.versendet(b.beleg(r)!, wie: "Post"); await b.abgleichen(); await a.pruefeStand(); XCTAssertEqual(a.beleg(r)?.status, "OFFEN")
    let e = a.neuerBeleg("RECHNUNG", firma: f); await a.abgleichen(); await b.abgleichen(); XCTAssertNotNil(b.beleg(e))
    a.loesche(a.beleg(e)!); await a.abgleichen(sofort: true); await b.abgleichen(); XCTAssertNil(b.beleg(e))
    let ab = await a.abmelden(); XCTAssertTrue(ab); XCTAssertTrue(a.alle("belege").isEmpty)
  }
  func testFremdeAdresseBekommtNichts() async {
    for u in ["https://boese.example/exec", "http://script.google.com/macros/s/x/exec", "https://script.google.com.boese.example/macros/s/x/exec"] {
      do { _ = try await cloudAufruf(u, "status", []); XCTFail(u) } catch { XCTAssertTrue(error is CloudFehler, u) }
    }
  }

  func testPdfIstEineA4SeiteMitText() async throws {
    _ = NSApplication.shared
    let (s, _) = try vorlage(); let ziel = URL(fileURLWithPath: ProcessInfo.processInfo.environment["PDF_ZIEL"] ?? ordner().path + ".pdf")
    try await Drucker.pdf(s.belegHtml(s.beleg("b0000001")!), nach: ziel)
    let pdf = try XCTUnwrap(PDFDocument(url: ziel)), text = pdf.string ?? ""
    XCTAssertEqual(pdf.pageCount, 1); XCTAssertEqual(pdf.page(at: 0)!.bounds(for: .mediaBox).height, 842, accuracy: 1)
    XCTAssertTrue(text.contains("8.045,00") && text.contains("Jana Krüger"), text)
    let titel = try XCTUnwrap(pdf.findString("Rechnung R2026-0001", withOptions: []).first)
    XCTAssertEqual(titel.bounds(for: pdf.page(at: 0)!).minX, 70.87, accuracy: 1, "linker Rand 25 mm")
    var lang = s.beleg("b0000001")!; lang.setzePositionen((1...60).map { Position(bez: "Position \($0)", einzelCent: 100) })
    try await Drucker.pdf(s.belegHtml(lang), nach: ziel.appendingPathExtension("lang.pdf"))
    let viele = try XCTUnwrap(PDFDocument(url: ziel.appendingPathExtension("lang.pdf")))
    XCTAssertGreaterThan(viele.pageCount, 1); XCTAssertTrue(viele.string?.contains("Position 60") == true)
    XCTAssertEqual(viele.findString("Position ", withOptions: []).count, 60, "Zeile am Seitenwechsel zerschnitten")
    for i in 0..<viele.pageCount {
      let seite = viele.page(at: i)!, inhalt = try XCTUnwrap(seite.selection(for: seite.bounds(for: .mediaBox))).bounds(for: seite)
      XCTAssertLessThan(inhalt.maxY, 842 - 20, "Seite \(i + 1): oben angeschnitten"); XCTAssertGreaterThan(inhalt.minY, 15, "Seite \(i + 1): unten angeschnitten")
    }
  }
}
