import PDFKit
import SwiftUI
import XCTest
@testable import AyseCRM
@testable import AyseKern

/// Rollkarte, Fahrerkarte, Ablieferung, Zusammenführen, Einlesen, Baukasten und Excel.
@MainActor final class ZusatzTests: XCTestCase {
  private func leer() -> Stand { let s = Stand(ordner: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), token: "") { _ in }; s.rolle = "ADMIN"; return s }
  private func betrieb() throws -> (Stand, [String: Any]) {
    let j = try JSONSerialization.jsonObject(with: Data(contentsOf: XCTUnwrap(Bundle.module.url(forResource: "betrieb", withExtension: "json")))) as! [String: Any], s = leer()
    for (t, l) in j["tabellen"] as! [String: [[String: Any]]] { for d in l { s.merke(t, Datensatz(d.mapValues(Wert.init))) } }
    s.einstellungen = ["bundesland": "NW", "kostenGemein": "5", "kostenSelbstbeteiligung": "500", "arbeitstageWoche": "5"]; return (s, j["web"] as! [String: Any])
  }

  /// Vorlage: Tests/betrieb.js, ausgerechnet von der Web-App.
  func testBaukastenUndFahrerkarteRechnenWieDieWebApp() throws {
    let (s, web) = try betrieb(), fertig = Dictionary(uniqueKeysWithValues: fertigeStatistiken.flatMap(\.1).map { ($0.titel, $0) })
    let gleich = { (a: Double?, b: Any) -> Bool in let w = (b as? NSNumber)?.doubleValue; return a == nil ? w == nil : w != nil && abs(a! - w!) < 0.001 }
    let anders = ["Kosten nach Art je Monat (Personal)": "Personalkosten je Monat", "Offene und überfällige Beträge je Auftraggeber": "Überfällige Beträge je Auftraggeber"] // hier treffender benannt
    for x in web["baukasten"] as! [[Any]] {
      let titel = anders[x[0] as! String] ?? x[0] as! String, st = try XCTUnwrap(fertig[titel], titel); let r = try XCTUnwrap(s.statistik(st, "2025-01-01", "2025-12-31", mails: []), titel), w = Dictionary((x[3] as! [[Any]]).map { ("\($0[0])", $0) }) { a, _ in a }
      XCTAssertEqual(r.anzahl, x[1] as? Int, titel); XCTAssertEqual(r.spalten, x[2] as! [String], titel); XCTAssertEqual(r.zeilen.map(\.k).sorted(), w.keys.sorted(), titel)
      for z in r.zeilen { if let v = w[z.k] { XCTAssert(gleich(z.wert, v[1]) && gleich(z.b, v[2]) && gleich(z.v, v[3]) && zip(z.werte, v[4] as! [Any]).allSatisfy { gleich($0, $1) }, "\(titel): \(z) statt \(v)") } }
    }
    XCTAssertEqual(lenkzeitPruefung(s.tachotage("m0000001")).mapValues { $0.map(\.text) }, web["lenkzeit"] as! [String: [String]])
    XCTAssertEqual(["tacho|DF1|2025-03-03", "Größe"].map(kennungAus), web["kennungAus"] as! [String])
    XCTAssertEqual(["Jörg Müller-Lüdenscheidt", "Ali", "Ben Öztürk"].map { loginVorschlag($0, vergeben: ["ali"]) }, Array((web["login"] as! [String]).prefix(3)))
    XCTAssertEqual(s.wochenplanText(s.mitarbeiter("m0000001")!, ab: "2025-03-03"), web["wochenplan"] as! String); XCTAssert(s.doppeltePersonen().isEmpty)
    s.rolle = "DISPO"; XCTAssertFalse(s.quellen(mails: []).contains { $0.k == "lohn" }, "Die Disposition sieht keine Löhne")
  }

  func testRollkarteAusPdf() async throws {
    let z = { (n: String, a: String, adr: String, tel: String, zf: String, eta: String, b: String) in "<tr><td>\(n)</td><td>\(a)</td><td>\(adr)</td><td>\(tel)</td><td>\(zf)<br>→ \(eta) Uhr</td><td>\(b) €</td><td></td></tr>" }
    let html = "<!doctype html><meta charset=utf-8><style>body{font:12px Arial}td,th{padding:6px 10px;text-align:left;vertical-align:middle}td:nth-child(3){width:170px}</style><h3>Rollkarte Testfiliale &nbsp; 20.11.2026</h3><table><tr><th>Name</th><th>Auftragsnummer</th><th>Adresse</th><th>Telefonnummer</th><th>Zeitfenster</th><th>Summe/Betrag</th><th>Erledigt</th></tr>"
      + z("Meier", "10700001", "Hauptstr. 1, 42853 Remscheid", "0171111111", "10-13 Uhr", "10:06", "130,00") + z("Kaya", "10700002", "Lange Industriestraße 120, 42719 Solingen-Wald", "0172222222", "12-16 Uhr", "11:40", "275,00") + z("Ott", "10700003", "Weg 3, 4799 Krefeld", "", "10-16:30 Uhr", "13:33", "154,00")
      + "</table><p>559,00 €</p><p>Route: Abfahrt 09:30 Uhr Filiale → 3 Kunden → Ankunft ca. 15:02 Uhr · 120 km · Fahrzeit 02:32 h</p>"
    let u = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf"); try await Drucker.pdf(html, nach: u, .quer)
    var r = rollkarteLesen(pdfTeile(try XCTUnwrap(PDFDocument(url: u)))); XCTAssertEqual([r.datum, r.abfahrt], ["2026-11-20", "09:30"]); XCTAssertEqual(r.stopps.count, 3); guard r.stopps.count == 3 else { return }
    let m = r.stopps[0]; XCTAssertEqual([m.kundeName, m.adresse, m.kundeTelefon, m.zeitfenster, m.auftragNr, m.eta], ["Meier", "Hauptstr. 1, 42853 Remscheid", "0171111111", "10-13 Uhr", "10700001", "10:06"]); XCTAssertEqual(m.betragCent, 13000)
    XCTAssertEqual(r.stopps[1].adresse, "Lange Industriestraße 120, 42719 Solingen-Wald")
    let s = leer(); XCTAssert(s.pruefe(r.stopps[2], tour: nil).contains { $0.contains("PLZ") }); r.stopps[2].adresse = "Weg 3, 47799 Krefeld"
    let id = s.uebernimm(rollkarte: r, tour: nil), t = try XCTUnwrap(s.satz("touren", id)); XCTAssertEqual([t.text("datum"), t.text("uhrzeit")], ["2026-11-20", "09:30"]); XCTAssertEqual(s.stopps(id).map { $0.text("eta") }, ["10:06", "11:40", "13:33"]); XCTAssertEqual(s.stoppSumme(id), 55900)
    XCTAssertFalse(s.pruefe(r.stopps[0], tour: id).isEmpty, "Schon vorhandener Auftrag")
  }

  func testFahrerkarteEinlesen() throws {
    let tage = [("2025-03-03", 310, [(0, 0), (360, 2), (390, 3), (600, 0), (645, 3), (840, 2), (900, 0)]), ("2025-03-04", 200, [(0, 0), (420, 3), (600, 0)])], d = kartendatei(tage)
    let k = try fahrerkarteLesen(d); XCTAssertEqual([k.kartenNr, k.nachname, k.vorname, k.gueltigBis, k.geburtstag], ["DF000012345670", "Demir", "Ali", "2030-05-31", "1985-03-14"]); XCTAssertEqual(k.tage.map(\.datum), ["2025-03-03", "2025-03-04"]); XCTAssertEqual(k.fahrzeuge.map(\.kennzeichen), ["RS AT 100"])
    let s = leer(); for (id, n) in [("m1", "Ali Demir"), ("m2", "Ben Kurt")] { s.merke("mitarbeiter", Datensatz(["id": .text(id), "name": .text(n), "aktiv": .bool(true)])) }
    XCTAssertEqual(s.mitarbeiter(karte: k)?.id, "m1"); let r = try s.uebernimm(karte: k, daten: d, datei: "karte.ddd", fuer: "m1", zeiten: true); XCTAssertEqual([r.tage, r.zeiten, r.uebersprungen], [2, 2, 0])
    XCTAssertEqual(s.tachotage("m1").map { $0.cent("fahrMin") }, [405, 180]); let z = s.alle("zeiten").sorted { $0.text("datum") < $1.text("datum") }; XCTAssertEqual(z.map { "\($0.text("beginn")) \($0.text("ende")) \($0.cent("pauseMin"))" }, ["07:00 16:00 45", "08:00 11:00 0"], "Die Karte schreibt UTC, im März ist es hier eine Stunde später")
    _ = try s.uebernimm(karte: k, daten: d, datei: "karte.ddd", fuer: "m1", zeiten: true); XCTAssertEqual([s.alle("zeiten").count, s.alle("tachotage").count, s.anlagen("m1").count], [2, 2, 1], "Zweimal einlesen legt nichts doppelt an")
    XCTAssertNotNil(s.tachoXlsx([s.mitarbeiter("m1")!], "2025-03")); XCTAssertEqual(s.fahrerZurTatzeit("RS-AT 100", "2025-03-03").map(\.m.id), ["m1"])
    for i in [0, 5, 60, 200, d.count - 40] { _ = try? fahrerkarteLesen(d.prefix(i)) } // abgeschnittene Dateien dürfen nicht abstürzen
    XCTAssertThrowsError(try fahrerkarteLesen(Data("kein Tacho".utf8)))
  }
  /// Künstliche Karte wie web/test/ddd.js (Generation 1).
  private func kartendatei(_ tage: [(String, Int, [(Int, Int)])]) -> Data {
    let u16 = { (n: Int) in Data([UInt8(n >> 8 & 255), UInt8(n & 255)]) }, text = { (s: String, l: Int) -> Data in var d = Data([1]) + Data(s.utf8); d.append(Data(repeating: 32, count: l - d.count)); return d }
    let f = ISO8601DateFormatter(), zeit = { (s: String) -> Data in let n = Int(f.date(from: s)!.timeIntervalSince1970); return Data([UInt8(n >> 24 & 255), UInt8(n >> 16 & 255), UInt8(n >> 8 & 255), UInt8(n & 255)]) }
    let block = { (fid: Int, d: Data) -> Data in u16(fid) + Data([0]) + u16(d.count) + d }
    var id = Data([0x0d]) + Data("DF000012345670  ".utf8) + text("Kraftfahrt-Bundesamt", 36); id += zeit("2025-05-01T00:00:00Z"); id += zeit("2025-05-01T00:00:00Z"); id += zeit("2030-05-31T00:00:00Z"); id += text("Demir", 36); id += text("Ali", 36); id += Data([0x19, 0x85, 0x03, 0x14]); id += Data("de".utf8)
    var ring = Data(), vorher = 0, neueste = 0
    for t in tage { neueste = ring.count; let l = 12 + t.2.count * 2; ring += u16(vorher); ring += u16(l); ring += zeit(t.0 + "T00:00:00Z"); ring += u16(1); ring += u16(t.1); for w in t.2 { ring += u16(w.1 << 11 | w.0) }; vorher = l }
    var fz = Data([0, 0, 0, 39, 16, 0, 40, 16]); fz += zeit("2025-03-03T06:00:00Z"); fz += zeit("2025-03-04T15:00:00Z"); fz += Data([0x0d]); fz += text("RS AT 100", 14); fz += Data([0, 0])
let null = { (n: Int) -> Data in Data(repeating: 0, count: n) }; var akt: Data = u16(0); akt += u16(neueste); akt += ring; akt += null(64)
    var d: Data = block(2, null(25)); d += block(0x0501, null(10)); d += block(0x0520, id); d += block(0x0504, akt); d += block(0x0505, fz); return d
  }

  func testAblieferungUndNachweise() async throws {
    let (s, _) = try betrieb(); let bild = try XCTUnwrap(UnterschriftFeld.bild([[CGPoint(x: 10, y: 10), CGPoint(x: 200, y: 90)]])); XCTAssertNil(UnterschriftFeld.bild([]))
    let t = s.satz("touren", "t0000005")!; var a = Ablieferung(); a.empfaenger = "Frau <Öz>"; a.unterschrift = bild; a.fotos = [("flur.png", bild)]; a.kmEnde = 1234
    try s.liefereAb(t, stopp: s.stopps(t.id)[0], a); XCTAssertEqual(s.stopps(t.id)[0].status, "ERLEDIGT"); XCTAssertEqual(s.stopps(t.id)[0].text("empfaenger"), "Frau <Öz>")
    a.bemerkung = "Kratzer"; try s.liefereAb(s.satz("touren", t.id)!, a); let n = s.satz("touren", t.id)!; XCTAssertEqual(n.status, "PROBLEM"); XCTAssertEqual(n.cent("kmEnde"), 1234); XCTAssert(n.text("notiz").contains("Kratzer")); XCTAssertEqual(s.alle("aufgabenIntern").filter { $0.text("titel").hasPrefix("Bemerkung bei") }.count, 1)
    XCTAssertEqual(s.ablieferBelege(n).count, 4); let b = await s.ladeBilder(s.ablieferBelege(n)); XCTAssertEqual(b.count, 4); let h = s.nachweisHtml(n, bilder: b); XCTAssertEqual(h.components(separatedBy: "data:image/png").count, 5); XCTAssert(h.contains("Frau &lt;Öz&gt;")); XCTAssert(s.begleitschein([n], bilder: b).contains("data:image/png"))
    let m = s.mitarbeiter("m0000001")!; s.fordereUnterweisung(m, "Ladungssicherung"); var x = try XCTUnwrap(s.nachweise(m.id).first); XCTAssertEqual(x.text("titel"), "✍ Unterweisung Ladungssicherung"); x.felder["erledigt"] = .bool(true); x.setze("erledigtAm", heute()); s.merke("aufgabenIntern", x)
    s.uebernimm(nachweis: x); XCTAssert(s.nachweise(m.id).isEmpty); XCTAssertEqual(s.personalakte(m.id).filter { $0.art == "UNTERWEISUNG" }.map { $0.text("bis") }, [plusMonat(heute(), 12)])
    XCTAssertEqual(s.bestaetigText(n), ""); s.einstellungen["lagerPlaetze"] = "A1-A3, B8-10; Halle, a1-a99999"; XCTAssertEqual(Array(s.lagerPlaetze.prefix(7)), ["A1", "A2", "A3", "B8", "B9", "B10", "Halle"]); XCTAssertEqual(s.lagerPlaetze.count, 507)
    XCTAssert(s.lagerEtiketten(s.lager(im: true)).contains("data:image/png")); XCTAssert(s.inventurliste().contains("Sofa"))
    let brief = s.fahrerbenennung(kennzeichen: "RS-AT 100", tag: "2025-03-03", uhr: "10:15", aktenzeichen: "", fahrer: m); XCTAssert(brief.text.contains("am 03.03.2025, 10:15 Uhr") && brief.text.contains("Ali Demir")); XCTAssert(brief.betreff.contains("[Aktenzeichen]"))
  }
  func testBestaetigungslink() throws {
    let s = Stand(ordner: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), token: "T:probe") { _ in }; s.einstellungen["apiUrl"] = "http://127.0.0.1:9/exec?x=1&y"
    for (id, n) in [("m1", "Ali Demir"), ("m2", "Ben Kurt")] { s.merke("mitarbeiter", Datensatz(["id": .text(id), "name": .text(n), "aktiv": .bool(true)])) }
    s.merke("touren", Datensatz(["id": .text("t1"), "datum": .text(heute()), "fahrerId": .text("m1"), "beifahrerIds": .text("m2")])); XCTAssertEqual(s.mitFahrerCode(s.satz("touren", "t1")!).text("fahrerCode"), "", "Vor dem Abgleich ist die Fassung der Cloud unbekannt")
    s.cloudApi = 20; var t = s.mitFahrerCode(s.satz("touren", "t1")!); XCTAssertEqual(t.text("fahrerCode").count, 20); XCTAssertEqual(s.mitFahrerCode(t).text("fahrerCode"), t.text("fahrerCode"))
    XCTAssert(s.tourNachricht(t, an: "m1").contains("&m=m1&c=http%3A%2F%2F127.0.0.1%3A9%2Fexec%3Fx%3D1%26y")); XCTAssertEqual(s.tourNachricht(t, an: "").components(separatedBy: "bestaetigen.html").count, 3)
    t.setze("bestaetigtVon", "{\"m1\":\"2025-03-03T08:15:00.000Z\"}"); XCTAssertEqual(s.bestaetigungen(t).map(\.da), [true, false])
    let z = s.zugangText("Ali Demir", "ali.demir", "ab\"c?"), k = z.components(separatedBy: "#anmelden=")[1].prefix { $0 != "\n" }; XCTAssertFalse(k.contains { "+/=".contains($0) })
    var b = k.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/"); while b.count % 4 != 0 { b += "=" }
    XCTAssertEqual(try JSONSerialization.jsonObject(with: XCTUnwrap(Data(base64Encoded: b))) as? [String: String], ["u": "ali.demir", "p": "ab\"c?", "c": "http://127.0.0.1:9/exec?x=1&y"])
    var u = Benutzer(); u.name = "Ali"; u.login = "ali.demir"; XCTAssertFalse(u.fehler.isEmpty); u.mitarbeiterId = "m1"; XCTAssertEqual(u.fehler, ""); u.login = "a b"; XCTAssertFalse(u.fehler.isEmpty)
  }

  func testPersonenZusammenfuehren() throws {
    let (s, _) = try betrieb(); s.merke("mitarbeiter", Datensatz(["id": .text("m9"), "name": .text("Ali Demir Kaya"), "telefon": .text("0999"), "email": .text("ali@example.de"), "aliase": .text("Aliko"), "aktiv": .bool(true)]))
    XCTAssertEqual(s.doppeltePersonen().map { Set([$0.0.id, $0.1.id]) }, [["m0000001", "m9"]])
    s.merke("touren", Datensatz(["id": .text("tx"), "datum": .text("2025-05-05"), "fahrerId": .text("m0000001"), "beifahrerIds": .text("m9,m0000002")])); s.merke("personaleintraege", Datensatz(["id": .text("px"), "mitarbeiterId": .text("m9"), "art": .text("LOHN"), "datum": .text("2025-03-01")])); s.merke("personaleintraege", Datensatz(["id": .text("py"), "mitarbeiterId": .text("m9"), "art": .text("GESPRAECH"), "datum": .text("2025-03-01")]))
    try s.legeAnlage("m9", name: "a.txt", daten: Data("x".utf8), vorspann: ""); let a = s.neueAufgabe("X", bezug: ("mitarbeiter", "m9")); s.merke("aufgabenIntern", a)
    try s.fuehreZusammen(person: s.mitarbeiter("m9")!, in: s.mitarbeiter("m0000001")!, name: "Ali Demir Kaya"); let m = s.mitarbeiter("m0000001")!
    XCTAssertNil(s.mitarbeiter("m9")); XCTAssertEqual([m.text("name"), m.text("telefon"), m.text("email"), m.text("aliase")], ["Ali Demir Kaya", "0151 2", "ali@example.de", "Aliko; Ali Demir"])
    XCTAssertEqual(beifahrer(s.satz("touren", "tx")!), ["m0000002"], "Niemand ist zugleich Fahrer und Beifahrer"); XCTAssertNil(s.satz("personaleintraege", "px"), "Je Monat eine Lohnabrechnung"); XCTAssertEqual(s.satz("personaleintraege", "py")?.text("mitarbeiterId"), m.id); XCTAssertEqual(s.anlagen(m.id).count, 1); XCTAssertEqual(s.satz("aufgabenIntern", a.id)?.text("bezugId"), m.id)
  }
  func testPersonalDatei() throws {
    let (s, _) = try betrieb(); XCTAssertThrowsError(try PersonalDatei(Data("[]".utf8)))
    let j: [String: Any] = ["quelle": "Lohnbüro", "mitarbeiter": [["name": "Demir, Ali", "personalnummer": 7, "telefon": "0000", "email": "a@example.de"], ["name": "Neu Person", "personalnummer": "8", "aktiv": "nein", "unbekannt": "x"], ["name": "Weg Damit"]],
      "lohn": [["personalnummer": "7", "monat": "2025-03", "bruttoCent": 270000, "nettoCent": 190000, "stunden": 160.5], ["name": "Neu Person", "monat": "2025-04", "bruttoCent": 100000], ["name": "Weg Damit", "monat": "2025-04", "bruttoCent": 1], ["personalnummer": 7, "monat": "falsch", "bruttoCent": 1]],
      "abwesenheiten": [["personalnummer": "7", "von": "2025-04-16", "bis": "2025-04-25", "grund": "Urlaub"], ["personalnummer": "7", "von": "2025-06-02", "grund": "Krank"]], "dokumente": [["personalnummer": "7", "art": "Lohnabrechnung", "name": "03.txt", "base64": Data("x".utf8).base64EncodedString()]]]
    let d = try PersonalDatei(JSONSerialization.data(withJSONObject: j)); XCTAssertEqual(s.vorschlag(d.leute[0]).art, .person("m0000001")); XCTAssertEqual(s.vorschlag(d.leute[1]).art, .neu)
    let r = s.uebernimm(personal: d, [.person("m0000001"), .neu, .weg]); XCTAssertEqual([r.neu, r.ergaenzt, r.lohn, r.abwesenheiten, r.dokumente], [1, 1, 2, 1, 1]); let m = s.mitarbeiter("m0000001")!; XCTAssertEqual([m.text("telefon"), m.text("email"), m.text("personalnummer")], ["0151 2", "a@example.de", "7"])
    let l = s.personalakte(m.id).filter { $0.art == "LOHN" }; XCTAssertEqual(l.map { [$0.cent("bruttoCent"), $0.cent("stunden")] }, [[270000, 16050]]); let n = try XCTUnwrap(s.personal.first { $0.text("name") == "Neu Person" }); XCTAssertFalse(s.aktiv(n)); XCTAssertNil(n.felder["unbekannt"])
    let z = s.uebernimm(personal: d, d.leute.map { s.vorschlag($0).art }.enumerated().map { $0 == 2 ? .weg : $1 }); XCTAssertEqual([z.neu, z.ergaenzt, z.abwesenheiten, z.dokumente], [0, 0, 0, 0], "Zweimal einlesen legt nichts doppelt an")
    s.rolle = "DISPO"; XCTAssertEqual(s.uebernimm(personal: d, [.person("m0000001"), .neu, .weg]).lohn, 0)
  }

  func testExcelMappenSindGueltig() throws {
    let (s, _) = try betrieb(), o = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString); try FileManager.default.createDirectory(at: o, withIntermediateDirectories: true)
    for (n, d) in [("zeiten", s.zeitenXlsx(s.aktivesPersonal, "2025-03")), ("schaden", s.schadenTrackerXlsx()), ("tacho", try XCTUnwrap(s.tachoXlsx([s.mitarbeiter("m0000001")!], "2025-03")))] {
      let u = o.appendingPathComponent(n + ".xlsx"), ziel = o.appendingPathComponent(n); try d.write(to: u); if let z = ProcessInfo.processInfo.environment["BILDER"] { try d.write(to: URL(fileURLWithPath: z).appendingPathComponent(n + ".xlsx")) }
      let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/unzip"); p.arguments = ["-q", u.path, "-d", ziel.path]; try p.run(); p.waitUntilExit(); XCTAssertEqual(p.terminationStatus, 0, n)
      let l = FileManager.default.enumerator(at: ziel, includingPropertiesForKeys: nil)!.compactMap { $0 as? URL }.filter { ["xml", "rels"].contains($0.pathExtension) }; XCTAssertGreaterThan(l.count, 4); for x in l { XCTAssert(try XCTUnwrap(XMLParser(contentsOf: x)).parse(), "\(n): \(x.lastPathComponent)") }
    }
  }
  @MainActor func testBankabgleichUndDauerrechnung() throws {
    let s = leer(); s.merke("auftraggeber", Datensatz(["id": .text("f"), "name": .text("Muster")]))
    var p = Datensatz([:]); p.setzePositionen([Position(bez: "Miete", einheit: "", menge: 1, einzelCent: 10000)])
    let id = s.neuerBeleg("RECHNUNG", firma: "f", ["positionen": p.felder["positionen"]!, "datum": .text(plusMonat(heute(), -2)), "nummer": .text("R2026-0007"), "status": .text("OFFEN")])
    let l = s.bankZuordnen(bankUmsaetze("Buchungstag;Umsatzart;Betrag;Verwendungszweck\n01.12.2026;GUTSCHRIFT;119,00;\"Rechnung R2026 0007\"\n02.12.2026;X;-5,00;Gebühr"))
    XCTAssertEqual(l.count, 1); XCTAssertTrue(l[0].sicher); s.uebernimm(bank: l)
    XCTAssertEqual(s.beleg(id)?.status, "BEZAHLT"); XCTAssertEqual(s.beleg(id)?.text("bezahltAm"), "2026-12-01")
    s.setzeWiederholung(s.beleg(id)!, "monatlich"); XCTAssertEqual(s.dauerErzeugen(), 2); XCTAssertEqual(s.dauerErzeugen(), 0)
  }
  @MainActor func testTourKopierenUndUmbenennen() {
    let s = leer(); let id = s.neueTour(heute()); var t = s.satz("touren", id)!; t.setze("tourNr", "12"); s.speichereTour(t)
    XCTAssertEqual(s.satz("touren", id)?.text("tourNr"), "12")
    let k = s.kopiereTour(s.satz("touren", id)!, auf: plusTage(heute(), 1)); XCTAssertNotEqual(k, id); XCTAssertEqual(s.satz("touren", k)?.text("datum"), plusTage(heute(), 1))
  }

  func testSicherungHoltNurFehlendesUndNeueres() throws {
    let s = leer(), f = { (id: String, n: String) in Datensatz(["id": .text(id), "name": .text(n)]) }; s.merke("auftraggeber", f("aaaaaaa1", "Alt")); s.merke("auftraggeber", f("aaaaaaa2", "Weg")); let d = try s.sicherung()
    s.merke("auftraggeber", f("aaaaaaa1", "Neuer hier")); s.entferne("auftraggeber", s.satz("auftraggeber", "aaaaaaa2")!)
    XCTAssertEqual(try s.spieleEin(d), 0); XCTAssertEqual(s.firma("aaaaaaa1")?.text("name"), "Neuer hier"); XCTAssertNil(s.firma("aaaaaaa2"))
    XCTAssertEqual(try s.spieleEin(d, auchGeloeschtes: true), 1); XCTAssertEqual(s.firma("aaaaaaa2")?.text("name"), "Weg"); let andere = leer(); XCTAssertEqual(try andere.spieleEin(d), 2); XCTAssertThrowsError(try s.spieleEin(Data("{}".utf8)))
    XCTAssertEqual(s.protokoll.first?.was, "geändert")
  }
  func testRueckgaengigHoltGeloeschtesZurueck() {
    let s = leer(); s.merke("lager", Datensatz(["id": .text("l1"), "artikel": .text("Sofa")])); s.entferne("lager", s.satz("lager", "l1")!); XCTAssertNil(s.satz("lager", "l1")); XCTAssertTrue(s.haelt); s.holeZurueck(); XCTAssertEqual(s.satz("lager", "l1")?.text("artikel"), "Sofa"); XCTAssertFalse(s.haelt)
  }
  func testFahrerStempeltUndMeldet() throws {
    let s = leer(); s.merke("mitarbeiter", Datensatz(["id": .text("m1"), "name": .text("Ali Demir"), "aktiv": .bool(true)])); let id = s.neueTour(heute()); var t = s.satz("touren", id)!; t.setze("fahrerId", "m1"); s.speichereTour(t)
    XCTAssertEqual(s.meineTouren("m1", von: heute(), bis: heute()).count, 1); XCTAssertTrue(s.meineTouren("m2", von: heute(), bis: heute()).isEmpty)
    var u = Stempel(id: "m1", datum: heute(), beginn: "07:00"); u.pause = 30; u.pauseAb = "12:00"; XCTAssertEqual(u.pausen(bis: "12:15"), 45); u.pauseAb = ""; s.stempel = u
    XCTAssertFalse(s.stempleAus(um: "19:30").isEmpty, "mehr als 10 Stunden"); let z = try XCTUnwrap(s.zeiten("m1", heute(), heute()).first); XCTAssertEqual(zeitDauer(z), 720); XCTAssertNil(s.stempel)
    s.meldeProblem(s.satz("touren", id)!, "Panne"); XCTAssertEqual(s.satz("touren", id)?.status, "PROBLEM"); XCTAssertTrue(s.meldeKrank("m1")); XCTAssertFalse(s.meldeKrank("m1")); XCTAssertEqual(s.aufgaben(erledigt: false).filter { $0.text("prioritaet") == "HOCH" }.count, 2)
  }
  func testRechnerImporteUndEinladung() throws {
    XCTAssertEqual(rechne("(2+3)*4,5"), 22.5); XCTAssertNil(rechne("2+")); XCTAssertNil(rechne("1/0"))
    let s = leer(); let r = try s.importiereFuhrpark(Data(#"{"fahrzeuge":[{"kennzeichen":"RS-AT 1","marke":"MAN"},{"marke":"ohne"}]}"#.utf8)); XCTAssertEqual(r.neu, 1); XCTAssertEqual(try s.importiereFuhrpark(Data(#"{"fahrzeuge":[{"kennzeichen":"RS AT 1","marke":"VW","modell":"TGL"}]}"#.utf8)).ergaenzt, 1)
    XCTAssertEqual(s.fahrzeuge[0].text("marke"), "MAN"); XCTAssertEqual(s.fahrzeuge[0].text("modell"), "TGL"); XCTAssertTrue(s.fahrzeugQrHtml(s.fahrzeuge[0]).contains("data:image/png"))
    let e = try XCTUnwrap(Einladung("BEGIN:VCALENDAR\r\nMETHOD:REQUEST\r\nBEGIN:VEVENT\r\nUID:u1\r\nSUMMARY:Besprechung\\, Teil\r\n  2\r\nDTSTART;TZID=Europe/Berlin:20250305T090000\r\nDTEND:20250305T100000\r\nORGANIZER;CN=X:mailto:chef@x.de\r\nEND:VEVENT\r\nEND:VCALENDAR"))
    XCTAssertEqual(e.titel, "Besprechung, Teil 2"); XCTAssertEqual(e.tag, "2025-03-05"); XCTAssertTrue(e.wann.hasSuffix("09:00–10:00")); XCTAssertEqual(e.organisator, "chef@x.de"); XCTAssertNil(Einladung("")); XCTAssertEqual(ausUtf7(nachUtf7("Fälle & Mehr")), "Fälle & Mehr")
    XCTAssertTrue(s.termineIcs().hasPrefix("BEGIN:VCALENDAR")); XCTAssertEqual(Karte.lies("-Aufgaben,Monatsziel").prefix(2).map(\.an), [false, true]); XCTAssertEqual(Karte.lies("").count, Karte.allCases.count)
  }
  func testVorschlaegeUndSuche() throws {
    let (s, _) = try betrieb(); for v in s.vorschlaege() { XCTAssertFalse(v.titel.isEmpty); XCTAssertFalse(s.aufgabe(aus: v).text("titel").isEmpty) }
    let f = s.firmen[0]; XCTAssertTrue(s.sucheUeberall(f.text("name")).contains { if case .firma(f.id) = $0.ziel { true } else { false } }); XCTAssertFalse(s.tagesbriefing().isEmpty)
    XCTAssertEqual(s.lohnbueroCsv("2025-03", vorschuesse: [Datensatz(["id": .text("v"), "mitarbeiterId": .text(s.personal[0].id), "art": .text("VORSCHUSS"), "datum": .text("2025-03-10"), "betragCent": .zahl(20000)])]).components(separatedBy: "200,00").count, 3)
  }

  // MARK: Unterhaltungen, Relevant/Sonstige, Signaturen

  func testUnterhaltungenUndFokus() throws {
    let s = leer(), p = Postfach(s) { _ in "" }; s.merke("mitarbeiter", Datensatz(["id": .text("m0000001"), "name": .text("Ali"), "email": .text("Service@firma.de")]))
    var k = MailKonto(art: "SCHADEN"); k.adresse = "schaden@example.de"; p.a.konten = [k]
    func mail(_ i: Int, _ von: String, _ betreff: String, gelesen: Bool = true, newsletter: Bool? = nil) { let m = Mail(konto: "SCHADEN", ordner: "INBOX", uid: i, messageId: "m\(i)", von: von, vonName: "", an: k.adresse, cc: "", antwortAn: "", betreff: betreff, text: "", zeitpunkt: "2025-03-0\(i)T08:00:00.000Z", eingehend: true, gelesen: gelesen, markiert: false, beantwortet: false, anhaenge: [], bezug: [], newsletter: newsletter); p.a.mails[m.id] = m }
    mail(1, "a@x.de", "Sofa defekt", gelesen: false); mail(2, "b@x.de", "AW: Re[2]: Sofa  defekt [Fall 2025-0001]"); mail(3, "c@x.de", ""); mail(4, "d@x.de", ""); mail(5, "no-reply@shop.de", "Rabatt"); mail(6, "post@laden.de", "Neu", newsletter: true); mail(7, "service@firma.de", "Plan")
    let l = p.liste("SCHADEN", "INBOX"), u = p.unterhaltungen(l); XCTAssertEqual(u.map(\.m.messageId), ["m7", "m6", "m5", "m4", "m3", "m2"], "ohne Betreff bleibt jede Mail für sich"); XCTAssertEqual(u.last?.anzahl, 2); XCTAssertEqual(u.last?.ungelesen, true)
    XCTAssertEqual(p.unterhaltung(u.last!.m).map(\.messageId), ["m1"]); XCTAssertEqual(p.liste("SCHADEN", "INBOX", fokus: "SONSTIGE").map(\.messageId), ["m6", "m5"], "Personal zählt trotz „service@“ als bekannt")
    p.setzeFokus(p.mail("SCHADEN|INBOX|5")!, "RELEVANT"); XCTAssertEqual(p.liste("SCHADEN", "INBOX", fokus: "SONSTIGE").map(\.messageId), ["m6"])
    var sig = MailSignatur(); sig.name = "Kurz"; sig.text = "Gruß"; p.signaturen = [sig]; XCTAssertEqual(Postfach(s) { _ in "" }.signaturen, [sig])
  }
  @MainActor func testFormatierteMail() throws {
    let a = NSMutableAttributedString(string: "Hallo Jörg\nfett", attributes: Schreibfeld.grund); XCTAssertEqual(Schreibfeld.html(a), "", "ohne Formatierung kein HTML")
    a.addAttribute(.font, value: NSFont.boldSystemFont(ofSize: 13), range: NSRange(location: 11, length: 4)); let h = Schreibfeld.html(a); XCTAssertTrue(h.contains("Cocoa HTML Writer")); XCTAssertFalse(h.contains("AppleSystemUIFont"))
    let z = try XCTUnwrap(Schreibfeld.text(h)); XCTAssertEqual(z.string, a.string); XCTAssertTrue((z.attribute(.font, at: 12, effectiveRange: nil) as! NSFont).fontDescriptor.symbolicTraits.contains(.bold)); XCTAssertFalse((z.attribute(.font, at: 0, effectiveRange: nil) as! NSFont).fontDescriptor.symbolicTraits.contains(.bold))
    for anhang in [[], [MailAnhang(name: "a.pdf", typ: "application/pdf", daten: Data([1]))]] {
      var e = MailEntwurf(); e.an = "a@b.de"; e.text = a.string; e.html = h; e.anhaenge = anhang; let q = mailLesen(mailBauen(e, von: "x@y.de", name: "", messageId: "1@y.de"))
      XCTAssertEqual(q.text, a.string); XCTAssertEqual(q.html.contains("Hallo Jörg"), true); XCTAssertEqual(q.anhaenge.count, anhang.count)
    }
  }

  // MARK: Vorschüsse und Update

  func testVorschuss() async throws {
    let e = Datensatz(["id": .text(kennung()), "mitarbeiterId": .text(kennung()), "art": .text("VORSCHUSS"), "weg": .text("BAR"), "datum": .text("2025-03-04"), "betragCent": .zahl(50000), "notiz": .text("<b>Kaution</b>")]); var r = e; r.setze("art", "RUECKZAHLUNG"); r.setze("betragCent", 12000)
    XCTAssertEqual(vorschussSaldo([e, r]), 38000); let s = leer(), q = s.vorschussQuittung(e); XCTAssertTrue(q.contains("auf meinen Lohn erhalten")); XCTAssertTrue(q.contains("&lt;b&gt;Kaution")); XCTAssertTrue(s.vorschussQuittung(r).contains("entgegengenommen"))
    guard let url = ProcessInfo.processInfo.environment["CLOUD_TEST"] else { return }
    _ = try? await cloudAufruf(url, "pinFestlegen", ["geheim-2026"]); s.einstellungen["apiUrl"] = url; try await s.anmelden(login: "", passwort: "geheim-2026")
    let da = try await s.speichereVorschuss(e); XCTAssertEqual(da.first { $0.id == e.id }?.cent("betragCent"), 50000); let gelesen = try await s.vorschuesse(); XCTAssertEqual(gelesen.first { $0.id == e.id }?.text("notiz"), e.text("notiz"))
    var weg = e; weg.felder["geloescht"] = .bool(true); let danach = try await s.speichereVorschuss(weg); XCTAssertFalse(danach.contains { $0.id == e.id })
  }
  func testUpdateHinweis() {
    let a = { (n: String, u: String) in "{\"name\":\"\(n)\",\"browser_download_url\":\"\(u)\"}" }, gut = "https://github.com/aysetransport/schaden/releases/download/mac-app/Ayse-CRM-0.1.10.dmg", d = Data("{\"assets\":[\(a("Ayse-CRM-0.1.9.dmg", gut)),\(a("Ayse-CRM-0.1.10.dmg", gut)),\(a("Ayse-CRM-9.0.dmg", "https://example.com/x.dmg"))]}".utf8)
    XCTAssertEqual(neuereApp(d, installiert: "0.1.9")?.version, "0.1.10", "als Zahl verglichen, fremde Adressen zählen nicht"); XCTAssertNil(neuereApp(d, installiert: "0.1.10")); XCTAssertNil(neuereApp(Data("{}".utf8), installiert: "0"))
  }
}
