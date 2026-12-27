import AppKit
import Network
import PDFKit
import XCTest
@testable import AyseCRM
@testable import AyseKern

/// Touren, Personal, Zeiten, Statistik, E-Rechnung und Postfach.
@MainActor final class BetriebTests: XCTestCase {
  private func ordner() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }
  private func leer() -> Stand { let s = Stand(ordner: ordner(), token: "") { _ in }; s.rolle = "ADMIN"; return s }
  private func vorlage(_ datei: String) throws -> (Stand, [String: Any]) {
    let j = try JSONSerialization.jsonObject(with: Data(contentsOf: XCTUnwrap(Bundle.module.url(forResource: datei, withExtension: "json")))) as! [String: Any], s = leer()
    for (t, l) in j["tabellen"] as! [String: [[String: Any]]] { for d in l { s.merke(t, Datensatz(d.mapValues(Wert.init))) } }
    if let e = j["einstellungen"] as? [String: String] { s.einstellungen = e }
    return (s, j)
  }

  /// Vorlage: Tests/betrieb.js, ausgerechnet von der Web-App.
  func testBetriebRechnetWieDieWebApp() throws {
    let (s, j) = try vorlage("betrieb"), web = j["web"] as! [String: Any], von = "2025-01-01", bis = "2025-12-31"
    s.einstellungen = ["bundesland": "NW", "kostenGemein": "5", "kostenSelbstbeteiligung": "500", "arbeitstageWoche": "5"]
    for (id, w) in web["ergebnis"] as! [String: [Int]] { let e = s.ergebnis(s.satz("touren", id)!); XCTAssertEqual([e.erloes, e.personal, e.fahrzeug, e.schaeden, e.gemein, e.db], w, "Ergebnis \(id)") }
    XCTAssertEqual(s.ergebniszeilen(von, bis).filter { $0.tour == nil }.map { "\($0.datum) \($0.e.erloes)" }.sorted(), (web["zeilen"] as! [[Any]]).map { "\($0[0]) \($0[1])" }.sorted())
    for (id, w) in web["preis"] as! [String: String] { let t = s.satz("touren", id)!; XCTAssertEqual(s.firma(t.text("auftraggeberId")) == nil ? "" : s.tourPreis(t)?.id ?? "", w, "Preis \(id)") }
    for (id, w) in web["hash"] as! [String: String] { XCTAssertEqual(s.tourHash(s.satz("touren", id)!), w, s.tourNachricht(s.satz("touren", id)!)) }
    for (id, w) in web["hinweise"] as! [String: [String]] { XCTAssertEqual(s.hinweise(s.satz("touren", id)!).map(\.text).sorted(), w.sorted(), "Hinweise \(id)") }
    for (id, w) in web["ma"] as! [String: [Int]] {
      let m = s.mitarbeiter(id)!, a = s.auswertung(m, von, bis); XCTAssertEqual([a.touren, a.tage, a.fahrtage, a.urlaub, a.krank, a.kostenCent, a.schaeden.count, s.urlaubskonto(m, jahr: "2025").genommen], w, "Personal \(id)")
    }
    for (k, w) in web["zeit"] as! [String: [String: Any]] {
      let t = k.components(separatedBy: "|"), z = s.zeitMonat(s.mitarbeiter(t[0])!, t[1])
      XCTAssertEqual([z.summe, z.soll, z.ueber, z.sonntag, z.feiertag, z.nacht, z.arbeitstage, z.entwuerfe, z.ohneZeit, z.verstoesse, z.vmaTage, z.lohn, z.wochenUeber48.count], (w["zahlen"] as! [Any]).map { $0 as? Int }, "Zeiten \(k)")
      XCTAssertEqual(z.tage.flatMap { t in t.hinweise.map { t.datum + " " + $0.text } }, w["hinweise"] as! [String], "Hinweise \(k)")
    }
    for (l, w) in web["feiertage"] as! [String: [String: String]] { XCTAssertEqual(feiertage(2025, l), w, l) }
    for w in web["lager"] as! [[Any]] { let g = s.lagergeld(s.satz("lager", w[0] as! String)!, "2025-03-01", "2025-03-31"); XCTAssertEqual([g.tage, g.cent], [w[1] as! Int, w[2] as! Int]) }
    for (bon, w) in zip(j["tankbons"] as! [String], web["tanken"] as! [[Any]]) {
      let b = s.tankbelegLesen(bon); XCTAssertEqual(geldLesen(b.betrag), w[0] as? Int); XCTAssertEqual(mengeLesen(b.liter), (w[1] as? NSNumber)?.doubleValue); XCTAssertEqual([b.kennzeichen, b.km, b.ort, b.nummer], w[2...5].map { $0 as! String }, bon)
    }
  }

  func testRechnungAusTourenRechnetJedeTourEinmalAb() throws {
    let (s, _) = try vorlage("betrieb"), f = s.firma("f0000001")!, von = "2025-04-01", bis = "2025-04-30"
    let g = s.tourGruppen(f, von: von, bis: bis, .art); XCTAssertEqual(g.reduce(0) { $0 + $1.touren.count }, 4)
    let b = s.beleg(s.rechnungAusTouren(f, von: von, bis: bis, g, .art))!
    XCTAssertEqual(b.status, "ENTWURF"); XCTAssertEqual(b.summen.netto, 2 * 48000 + 52050 + 99900); XCTAssertTrue(s.offeneTouren(f, von, bis).isEmpty)
    s.loesche(b); XCTAssertEqual(s.offeneTouren(f, von, bis).count, 4, "nach dem Löschen wieder offen")
    XCTAssertEqual(s.rechneLagergeldAb("2025-03").count, 1); XCTAssertEqual(s.rechneLagergeldAb("2025-03").count, 0, "nie doppelt")
  }
  func testTourenplanLaesstSichZuruecknehmen() throws {
    let s = leer(), a = s.neueTour("2025-05-05"); var t = s.satz("touren", a)!; t.setze("name", "Neu"); s.speichereTour(t)
    s.loescheTour(s.satz("touren", a)!); XCTAssertNil(s.satz("touren", a))
    XCTAssertEqual(s.tourRueckgaengig(), "2025-05-05"); XCTAssertEqual(s.satz("touren", a)?.text("name"), "Neu"); s.tourRueckgaengig(); s.tourRueckgaengig(); XCTAssertNil(s.satz("touren", a)); XCTAssertFalse(s.kannRueckgaengig)
  }
  func testFormularUeberschreibtNichtsFremdes() {
    let s = leer(), alt = Datensatz(["id": .text("z1"), "fahrer": .text("Ali"), "kmStand": .zahl(1)]); s.merke("fahrzeuge", alt)
    var fremd = alt; fremd.setze("kmStand", 500); s.merke("fahrzeuge", fremd); var neu = alt; neu.setze("fahrer", "Ben")
    let d = s.speichereGeaendertes("fahrzeuge", vorher: alt, neu); XCTAssertEqual(d.text("fahrer"), "Ben"); XCTAssertEqual(d.cent("kmStand"), 500)
  }
  func testAufgabeWiederholtSich() {
    let s = leer(); s.schnelleAufgabe("Hof fegen morgen Wiederholung: wöchentlich"); let a = s.aufgaben(erledigt: false)[0]; XCTAssertEqual(a.text("faelligAm"), plusTage(heute(), 1))
    s.erledige(a, true); XCTAssertEqual(s.aufgaben(erledigt: false).map { $0.text("faelligAm") }, [plusTage(heute(), 8)]); XCTAssertEqual(s.aufgaben(erledigt: true).count, 1)
  }

  // MARK: E-Rechnung

  func testERechnungWirdGelesenWieGeschrieben() async throws {
    _ = NSApplication.shared
    let (s, _) = try vorlage("paritaet"), b = s.beleg("b0000001")!, r = try eRechnungLesen(Data(s.eRechnungXml(b).utf8))
    XCTAssertEqual([r.netto, r.steuer, r.brutto], [b.summen.netto, b.summen.mwst, b.summen.brutto]); XCTAssertEqual(r.nummer, b.nummer); XCTAssertEqual(r.datum, "2026-11-20"); XCTAssertEqual(r.verkaeufer.name, "Muster & Söhne Transport"); XCTAssertEqual(r.posten.count, 2)
    let ziel = ordner().appendingPathExtension("pdf"); try await Drucker.pdf(s.belegHtml(b), nach: ziel)
    let z = try s.zugferdPdf(Data(contentsOf: ziel), b); if let o = ProcessInfo.processInfo.environment["PDF_ZIEL"] { try z.write(to: URL(fileURLWithPath: o + ".zugferd.pdf")) }
    let pdf = try XCTUnwrap(PDFDocument(data: z)); XCTAssertEqual(pdf.pageCount, 1); XCTAssertTrue(pdf.string?.contains(b.nummer) == true)
    XCTAssertEqual(pdfAnhaenge(z).map(\.name), ["xrechnung.xml"]); let q = try eRechnungLesen(z); XCTAssertEqual(q.brutto, b.summen.brutto); XCTAssertEqual(q.nummer, b.nummer)
    XCTAssertThrowsError(try eRechnungLesen(Data(contentsOf: ziel)), "PDF ohne E-Rechnung")
  }
  func testAndereDruckblaetter() async throws {
    _ = NSApplication.shared
    let (s, _) = try vorlage("betrieb"); s.einstellungen["name"] = "Probe GmbH"; let o = ProcessInfo.processInfo.environment["PDF_ZIEL"] ?? ordner().path
    for (name, html, blatt, breit) in [("bericht", s.auftraggeberBericht("2025-03-01", "2025-03-31"), Druckblatt.quer, true), ("anwesenheit", s.anwesenheitsliste("2025-03"), .quer, true), ("zettel", s.stundenzettelHtml([s.mitarbeiter("m0000001")!], "2025-03"), .hoch, false), ("begleit", s.begleitschein(s.touren(am: "2025-03-05")), .hoch, false),
      ("brief", s.briefHtml(an: ["Frau Öz", "Weg 1"], betreff: "Betreff", text: "Hallo\n\nText"), .brief, false)] {
      let u = URL(fileURLWithPath: o + "." + name + ".pdf"); try await Drucker.pdf(html, nach: u, blatt); let p = try XCTUnwrap(PDFDocument(url: u)), r = p.page(at: 0)!.bounds(for: .mediaBox)
      XCTAssertEqual(r.width > r.height, breit, name); XCTAssertGreaterThan(p.string?.count ?? 0, 20, name)
      for i in 0..<p.pageCount { XCTAssertFalse((p.page(at: i)!.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(name): Seite \(i + 1) leer") }
    }
  }

  // MARK: Postfach

  func testMailLesenUndSchreiben() {
    let roh = "From: =?utf-8?Q?J=C3=B6rg_M=C3=BC?= =?utf-8?B?bGxlcg==?= <j@kunde.de>\r\nTo: info@example.de\r\nSubject: =?iso-8859-1?Q?R=FCckfrage?= [Fall 2025-0001]\r\nMessage-ID: <a@b>\r\nReferences: <x@y>\r\n <z@y>\r\nDate: Mon, 3 Mar 2025 08:15:00 +0100\r\nContent-Type: multipart/mixed; boundary=\"g\"\r\n\r\n--g\r\nContent-Type: multipart/alternative; boundary=h\r\n\r\n--h\r\nContent-Type: text/plain; charset=iso-8859-1\r\nContent-Transfer-Encoding: quoted-printable\r\n\r\nGr=FC=DFe=\r\n!\r\n--h\r\nContent-Type: text/html; charset=utf-8\r\n\r\n<p>Grüße!</p>\r\n--h--\r\n--g\r\nContent-Type: application/pdf\r\nContent-Transfer-Encoding: base64\r\nContent-Disposition: attachment; filename*=utf-8''../Sch%C3%A4den.pdf\r\n\r\nJVBERg==\r\n--g--\r\n"
    let m = mailLesen(Data(roh.utf8)); XCTAssertEqual(m.vonName, "Jörg Müller"); XCTAssertEqual(m.betreff, "Rückfrage [Fall 2025-0001]"); XCTAssertEqual(m.text, "Grüße!"); XCTAssertEqual(m.html, "<p>Grüße!</p>"); XCTAssertEqual(m.bezug, ["x@y", "z@y"])
    XCTAssertEqual(m.anhaenge.map(\.name), ["Schäden.pdf"], "kein Pfad aus der Mail"); XCTAssertEqual(m.anhaenge[0].daten, Data("%PDF".utf8)); XCTAssertEqual(m.datum, ISO8601DateFormatter().date(from: "2025-03-03T07:15:00Z"))
    var e = MailEntwurf(); e.an = "Öz <oez@kunde.de>, b@c.de"; e.betreff = "Schadensfall mit sehr langem Betreff über Möbel, Rückfragen und Übergabe 📦\r\nBcc: boese@x.de"; e.text = ".Punkt\nGrüße"; e.bcc = "geheim@x.de"; e.antwortAuf = "a@b"; e.anhaenge = [MailAnhang(name: "Foto \"1\" ü.jpg", typ: "image/jpeg", daten: Data([1, 2, 3]))]
    let d = mailBauen(e, von: "info@example.de", name: "Möbel & Co", messageId: "neu@example.de"), q = mailLesen(d), t = String(decoding: d, as: UTF8.self)
    XCTAssertFalse(t.contains("\r\nBcc:"), "Betreff schmuggelt keine Kopfzeile, Bcc bleibt geheim"); XCTAssertEqual(q.text, e.text); XCTAssertEqual(q.vonName, "Möbel & Co"); XCTAssertTrue(q.betreff.hasPrefix("Schadensfall mit sehr langem Betreff über Möbel, Rückfragen und Übergabe 📦")); XCTAssertEqual(q.anhaenge.map(\.name), ["Foto \"1\" ü.jpg"]); XCTAssertEqual(q.anhaenge[0].daten, Data([1, 2, 3])); XCTAssertEqual(q.bezug.first, "a@b")
    XCTAssertEqual(ausUtf7("Entw&APw-rfe &- mehr"), "Entwürfe & mehr")
    XCTAssertFalse(d.split(separator: 10).contains { $0.count > 900 }, "Zeilen zu lang")
  }

  func testPostfachWerkzeuge() async throws {
    let server = try MailProbe(); defer { server.ende() }
    let brief = { (von: String, betreff: String, id: String, mehr: String) in Data("From: \(von)\r\nTo: schaden@example.de\r\nSubject: \(betreff)\r\nMessage-ID: <\(id)>\r\nDate: \(server.datum)\r\n\(mehr)\r\nText\r\n".utf8) }
    let s = leer(), p = Postfach(s) { _ in "geh\"eim ü" }; var k = MailKonto(art: "SCHADEN"); k.adresse = "schaden@example.de"; k.imapHost = "127.0.0.1"; k.smtpHost = "127.0.0.1"; k.imapPort = server.imap; k.smtpPort = server.smtp; k.imapSicherheit = .keine; k.smtpSicherheit = .keine
    server.lege("INBOX", brief("alt@x.de", "Alt", "a0", "")); try await p.speichere(k, passwort: "geh\"eim ü"); _ = await p.rufeAb()
    // Ordner mit Umlaut, umbenennen, löschen
    let da = await p.legeOrdnerAn("SCHADEN", "Prüfen"); XCTAssertTrue(da, p.fehler); let o = try XCTUnwrap(p.ordner("SCHADEN").first { $0.name == "Prüfen" }); XCTAssertEqual(o.pfad, "Pr&APw-fen")
    let um = await p.benenneOrdner("SCHADEN", o, "Ablage"); XCTAssertTrue(um, p.fehler); let ablage = try XCTUnwrap(p.ordner("SCHADEN").first { $0.name == "Ablage" })
    // Regel, Abwesenheit und Nachfassen greifen nur bei neuen Mails; Newsletter bekommen keine Antwort
    var r = MailRegel(); XCTAssertFalse(r.passt(p.mails("SCHADEN", "INBOX")[0], wichtig: true), "ohne Bedingung passt keine Regel"); r.name = "R"; r.von = "foo, werbung@"; r.dann.ordner = ablage.pfad; r.dann.kategorie = "Kunde"; p.regeln = [r]
    var ab = Abwesenheitsantwort(); ab.an = true; ab.text = "Bin weg"; p.abwesend = ab; var warte = MailEntwurf(); warte.an = "kunde@y.de"; warte.betreff = "Frage"; p.fasseNach(warte, am: plusTage(heute(), 3))
    server.lege("INBOX", brief("werbung@x.de", "Angebot", "a1", "List-Unsubscribe: <https://x.de/ab>\r\n")); server.lege("INBOX", brief("kunde@y.de", "Re: Frage", "a2", "")); server.lege("INBOX", brief("kunde@y.de", "Noch was", "a3", ""))
    let neu = await p.rufeAb(); XCTAssertEqual(p.fehler, ""); XCTAssertEqual(neu, 3); XCTAssertEqual(server.anzahl(ablage.pfad), 1); XCTAssertEqual(server.anzahl("INBOX"), 3)
    XCTAssertEqual(server.gesendet.map { mailLesen($0).an }, ["kunde@y.de"], "jede Adresse nur einmal, nie an Newsletter"); XCTAssertTrue(mailLesen(server.gesendet[0]).automatisch); XCTAssertTrue(s.aufgaben(erledigt: false).isEmpty)
    // Zurückstellen, Anheften, später senden und zurückholen
    let m = try XCTUnwrap(p.mails("SCHADEN", "INBOX").first { $0.messageId == "a2" }), alt = try XCTUnwrap(p.mails("SCHADEN", "INBOX").first { $0.messageId == "a0" }); p.stelleZurueck(m, bis: plusTage(heute(), 2)); XCTAssertFalse(p.liste("SCHADEN", "INBOX").contains(m)); p.hefte(alt, true); XCTAssertEqual(p.liste("SCHADEN", "INBOX").first?.messageId, "a0")
    var e = MailEntwurf(); e.an = "z@y.de"; e.betreff = "Später"; let g = p.plane(e, konto: "SCHADEN", zu: Zuordnung(), am: Date().addingTimeInterval(60)); await p.sendeFaellige(); XCTAssertEqual(server.gesendet.count, 1); XCTAssertEqual(p.holeZurueck(g)?.e.betreff, "Später"); XCTAssertNil(p.holeZurueck(g))
    _ = p.plane(e, konto: "SCHADEN", zu: Zuordnung(), am: Date()); await p.sendeFaellige(); XCTAssertEqual(server.gesendet.count, 2); XCTAssertTrue(p.geplant.isEmpty)
    try await p.legeEntwurf(e, konto: "SCHADEN"); XCTAssertEqual(server.anzahl("Entw&APw-rfe"), 1)
    await p.loesche(alt); let korb = try XCTUnwrap(p.ordner("SCHADEN").first { $0.spezial == "TRASH" }); let geleert = await p.leereOrdner("SCHADEN", korb); XCTAssertTrue(geleert, p.fehler); XCTAssertEqual(server.anzahl("Papierkorb"), 0)
    let eingang = p.ordner("SCHADEN")[0], nein = await p.leereOrdner("SCHADEN", eingang); XCTAssertFalse(nein, "nur Papierkorb und Spam lassen sich leeren"); XCTAssertEqual(server.anzahl("INBOX"), 2)
    let weg = await p.loescheOrdner("SCHADEN", ablage); XCTAssertTrue(weg, p.fehler); XCTAssertEqual(Postfach(s) { _ in "" }.regeln.count, 1)
  }

  func testPostfachHoltOrdnetZuUndSendet() async throws {
    let server = try MailProbe(); defer { server.ende() }
    let heutige = { (von: String, betreff: String, id: String, mehr: String) in Data("From: \(von)\r\nTo: schaden@example.de\r\nSubject: \(betreff)\r\nMessage-ID: <\(id)>\r\nDate: \(server.datum)\r\n\(mehr)\r\nHallo {5}\r\nText \(id)\r\n".utf8) }
    server.lege("INBOX", heutige("alt@fremd.de", "Alt", "m1", ""))
    let s = leer(); s.merke("auftraggeber", Datensatz(["id": .text("f1"), "name": .text("Krause"), "website": .text("https://www.krause.de/x")])); s.merke("auftraggeber", Datensatz(["id": .text("f2"), "name": .text("Zwei"), "email": .text("a@gmail.com")]))
    s.merke("faelle", Datensatz(["id": .text("c1"), "fallnummer": .text("2025-0001"), "status": .text("NEU"), "kundeEmail": .text("Kunde@web.de"), "wiedervorlageAm": .text(plusTage(heute(), 9))])); s.merke("faelle", Datensatz(["id": .text("c2"), "fallnummer": .text("2025-0002"), "status": .text("NEU")]))
    let p = Postfach(s) { _ in "geh\"eim ü" }; var k = MailKonto(art: "SCHADEN"); k.adresse = "schaden@example.de"; k.imapHost = "127.0.0.1"; k.smtpHost = "127.0.0.1"; k.imapPort = server.imap; k.smtpPort = server.smtp; k.imapSicherheit = .keine; k.smtpSicherheit = .keine
    do { try await p.speichere(k, passwort: "falsch"); XCTFail("falsches Passwort angenommen") } catch { XCTAssertTrue(error.localizedDescription.contains("abgelehnt"), error.localizedDescription) }
    try await p.speichere(k, passwort: "geh\"eim ü")
    let zuerst = await p.rufeAb(); XCTAssertEqual(p.fehler, ""); XCTAssertEqual(zuerst, 0, "beim ersten Abruf ist nichts „neu“"); XCTAssertEqual(p.mails("SCHADEN", "INBOX").count, 1); XCTAssertEqual(p.ordner("SCHADEN").map(\.spezial), ["INBOX", "SENT", "DRAFTS", "TRASH"])
    server.lege("INBOX", heutige("wer@fremd.de", "AW: x [Fall 2025-0002]", "m2", "")); server.lege("INBOX", heutige("kunde@web.de", "Mein Sofa", "m3", "")); server.lege("INBOX", heutige("neu@krause.de", "Frage", "m4", "")); server.lege("INBOX", heutige("neu@fremd.de", "Re: Mein Sofa", "m5", "In-Reply-To: <m3>\r\n")); server.lege("INBOX", heutige("b@gmail.com", "Frei", "m6", ""))
    let neu = await p.rufeAb(); XCTAssertEqual(p.fehler, ""); XCTAssertEqual(neu, 5)
    let z = Dictionary(uniqueKeysWithValues: p.mails("SCHADEN", "INBOX").map { ($0.messageId, p.zuordnung($0)) })
    XCTAssertEqual(["m2", "m3", "m5"].map { z[$0]!.fallId }, ["c2", "c1", "c1"]); XCTAssertEqual(z["m4"]!.firmaId, "f1"); XCTAssertEqual(z["m6"], Zuordnung()); XCTAssertEqual(s.verlauf(s.satz("faelle", "c1")!).filter { $0.text("typ") == "EMAIL_EINGANG" }.count, 2)
    XCTAssertEqual(s.satz("faelle", "c1")?.text("wiedervorlageAm"), heute()); XCTAssertEqual(s.vonFirma("aktivitaeten", "f1").count, 1); XCTAssertTrue(p.mails("SCHADEN", "INBOX").first { $0.messageId == "m3" }!.text.contains("Hallo {5}"))
    _ = await p.rufeAb(); XCTAssertEqual(s.alle("verlauf").count, 3, "erneuter Abruf legt nichts doppelt ab")
    let m = p.mails("SCHADEN", "INBOX").first { $0.messageId == "m3" }!; await p.setze(m, gelesen: true); XCTAssertEqual(server.flaggen("INBOX", "<m3>"), ["\\Seen"])
    try await p.sende(p.antwort(auf: m), konto: "SCHADEN", zu: p.zuordnung(m)); XCTAssertEqual(p.fehler, ""); XCTAssertEqual(server.gesendet.count, 1); let raus = mailLesen(server.gesendet[0]); XCTAssertEqual(raus.betreff, "Re: Mein Sofa [Fall 2025-0001]"); XCTAssertEqual(raus.bezug.last, "m3"); XCTAssertEqual(server.anzahl("Gesendet"), 1)
    XCTAssertEqual(s.verlauf(s.satz("faelle", "c1")!).filter { $0.text("typ") == "EMAIL_AUSGANG" }.count, 1); _ = await p.rufeAb(); XCTAssertEqual(s.alle("verlauf").count, 4, "die gesendete Mail kommt aus „Gesendet“ nicht noch einmal")
    p.ordneZu(m, firma: "f1"); XCTAssertEqual(s.verlauf(s.satz("faelle", "c1")!).filter { $0.text("typ") == "EMAIL_EINGANG" }.count, 1); XCTAssertEqual(s.vonFirma("aktivitaeten", "f1").count, 2)
    await p.loesche(m); XCTAssertEqual(p.fehler, ""); XCTAssertNil(p.mail(m.id)); XCTAssertEqual(server.anzahl("Papierkorb"), 1); XCTAssertEqual(server.anzahl("INBOX"), 5)
    let neuStart = Postfach(s) { _ in "" }; XCTAssertEqual(neuStart.mails("SCHADEN", "INBOX").count, 5)
    var offen = k; offen.imapHost = "mail.example.de"; do { try await p.speichere(offen, passwort: "x"); XCTFail("unverschlüsselt ins Netz") } catch { XCTAssertTrue(error.localizedDescription.contains("Verschlüsselung")) }
    p.vergiss(); let leer = await p.rufeAb(); XCTAssertEqual(leer, 0); XCTAssertTrue(p.konten.isEmpty && p.mails("SCHADEN", "INBOX").isEmpty); XCTAssertFalse(FileManager.default.fileExists(atPath: s.ordner.appendingPathComponent("Postfach").path), "nach dem Abmelden bleibt nichts liegen")
  }
}

/// Kleiner IMAP- und SMTP-Server auf diesem Mac, ein Konto, Passwort: geh"eim ü
final class MailProbe: @unchecked Sendable {
  private struct M { let uid: Int; var f: Set<String>; let d: Data }
  private let q = DispatchQueue(label: "mailprobe"); private var ordner: [String: [M]] = ["INBOX": [], "Gesendet": [], "Papierkorb": [], "Entw&APw-rfe": []], uid = 0, post: [Data] = [], l: [NWListener] = []
  let datum: String
  init() throws {
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "EEE, d MMM yyyy HH:mm:ss Z"; datum = f.string(from: Date())
    for art in [true, false] {
      let p = NWParameters.tcp; p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any); let x = try NWListener(using: p), da = DispatchSemaphore(value: 0)
      x.stateUpdateHandler = { if case .ready = $0 { da.signal() } }; x.newConnectionHandler = { [weak self] c in guard let self else { return }; c.start(queue: self.q); art ? self.imapStart(c) : self.smtpStart(c) }
      x.start(queue: q); guard da.wait(timeout: .now() + 5) == .success else { throw CocoaError(.featureUnsupported) }; l.append(x)
    }
  }
  var imap: Int { Int(l[0].port!.rawValue) }
  var smtp: Int { Int(l[1].port!.rawValue) }
  var gesendet: [Data] { q.sync { post } }
  func ende() { l.forEach { $0.cancel() } }
  func lege(_ o: String, _ d: Data) { q.sync { uid += 1; ordner[o]!.append(M(uid: uid, f: [], d: d)) } }
  func anzahl(_ o: String) -> Int { q.sync { ordner[o]!.count } }
  func flaggen(_ o: String, _ id: String) -> Set<String> { q.sync { ordner[o]!.first { String(decoding: $0.d, as: UTF8.self).contains("Message-ID: " + id) }?.f ?? [] } }

  /// Liest Zeilen; „{n}“ am Ende heißt: erst „+“, dann n Bytes. Danach geht dieselbe Zeile weiter.
  private func lies(_ c: NWConnection, _ puffer: Data, _ zeile: @escaping (String, Data) -> (String, Bool)) {
    var p = puffer, offen = "", literal = Data(), fehlt: Int?
    func weiter() {
      while true {
        if let n = fehlt { guard p.count >= n else { break }; literal = Data(p.prefix(n)); p = Data(p.dropFirst(n)); fehlt = nil }
        guard let i = p.firstIndex(of: 10) else { break }
        offen += String(decoding: p[..<i], as: UTF8.self).trimmingCharacters(in: .newlines); p = Data(p[(i + 1)...])
        if let m = treffer(offen, "\\{(\\d+)\\}$") { fehlt = Int(m[1]); offen = String(offen.dropLast(m[0].count)) + "\u{1}"; c.send(content: Data("+ ja\r\n".utf8), completion: .idempotent); continue }
        let (a, ende) = zeile(offen, literal); offen = ""; literal = Data(); c.send(content: Data(a.utf8), completion: .idempotent); if ende { return c.send(content: nil, isComplete: true, completion: .idempotent) }
      }
      c.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { d, _, zu, e in if let d { p.append(d); weiter() } else if zu || e != nil { c.cancel() } }
    }
    weiter()
  }
  private func imapStart(_ c: NWConnection) {
    var o = ""; c.send(content: Data("* OK da\r\n".utf8), completion: .idempotent)
    lies(c, Data()) { [self] z, lit in
      let marke = String(z.split(separator: " ")[0]), b = String(z.dropFirst(marke.count + 1)), ok = marke + " OK fertig\r\n", name = treffer(b, "\"([^\"]*)\"")?[1] ?? "", u = treffer(b, "^UID \\w+ (\\d+)").flatMap { Int($0[1]) } ?? 0
      if b.hasPrefix("LOGIN") { return (lit == Data("geh\"eim ü".utf8) ? ok : marke + " NO [AUTHENTICATIONFAILED] nein\r\n", false) }
      if b == "CAPABILITY" { return ("* CAPABILITY IMAP4rev1 UIDPLUS\r\n" + ok, false) }
      if b == "LIST \"\" \"\"" { return ("* LIST (\\Noselect) \"/\" \"\"\r\n" + ok, false) }
      if b.hasPrefix("CREATE") { ordner[name] = []; return (ok, false) }
      if b.hasPrefix("RENAME"), let n = treffer(b, "\" \"([^\"]*)\"")?[1] { ordner[n] = ordner.removeValue(forKey: name); return (ok, false) }
      if b.hasPrefix("DELETE") { ordner[name] = nil; return (ok, false) }
      if b.hasPrefix("LIST") { return ("* LIST (\\HasNoChildren) \"/\" \"INBOX\"\r\n* LIST (\\Sent) \"/\" Gesendet\r\n* LIST () \"/\" \"Entw&APw-rfe\"\r\n* LIST () \"/\" \"Papierkorb\"\r\n* LIST (\\Noselect) \"/\" \"Leer\"\r\n" + ordner.keys.filter { !["INBOX", "Gesendet", "Papierkorb", "Entw&APw-rfe"].contains($0) }.map { "* LIST () \"/\" \"\($0)\"\r\n" }.joined() + ok, false) }
      if b.hasPrefix("SELECT") { o = name; return ("* \(ordner[o]!.count) EXISTS\r\n* OK [UIDVALIDITY 7] x\r\n" + ok, false) }
      if b.hasPrefix("UID SEARCH") { return ("* SEARCH" + ordner[o]!.map { " \($0.uid)" }.joined() + "\r\n" + ok, false) }
      if b.contains("BODY.PEEK") { guard let m = ordner[o]!.first(where: { $0.uid == u }) else { return (ok, false) }; return ("* 1 FETCH (UID \(u) BODY[] {\(m.d.count)}\r\n" + String(decoding: m.d, as: UTF8.self) + ")\r\n" + ok, false) }
      if b.hasPrefix("UID FETCH") { return (ordner[o]!.map { "* 1 FETCH (UID \($0.uid) FLAGS (\($0.f.joined(separator: " "))))\r\n" }.joined() + ok, false) }
      if b.hasPrefix("UID STORE"), let i = ordner[o]!.firstIndex(where: { $0.uid == u }), let f = treffer(b, "([+-])FLAGS.SILENT \\(([^)]*)\\)") { if f[1] == "+" { ordner[o]![i].f.insert(f[2]) } else { ordner[o]![i].f.remove(f[2]) }; return (ok, false) }
      if b.hasPrefix("UID COPY"), let m = ordner[o]!.first(where: { $0.uid == u }) { uid += 1; ordner[name]!.append(M(uid: uid, f: m.f, d: m.d)); return (ok, false) }
      if b.hasPrefix("UID STORE 1:*") { for i in ordner[o]!.indices { ordner[o]![i].f.insert("\\Deleted") }; return (ok, false) }
      if b == "EXPUNGE" { ordner[o]!.removeAll { $0.f.contains("\\Deleted") }; return (ok, false) }
      if b.hasPrefix("UID EXPUNGE") { ordner[o]!.removeAll { $0.uid == u && $0.f.contains("\\Deleted") }; return (ok, false) }
      if b.hasPrefix("APPEND") { uid += 1; ordner[name]!.append(M(uid: uid, f: ["\\Seen"], d: lit)); return (ok, false) }
      return b == "LOGOUT" ? ("* BYE\r\n" + ok, true) : (marke + " BAD unbekannt: \(b)\r\n", false)
    }
  }
  private func smtpStart(_ c: NWConnection) {
    var daten: [String]?; c.send(content: Data("220 da\r\n".utf8), completion: .idempotent)
    lies(c, Data()) { [self] z, _ in
      if daten != nil { if z == "." { post.append(Data(daten!.map { $0.hasPrefix("..") ? String($0.dropFirst()) : $0 }.joined(separator: "\r\n").utf8)); daten = nil; return ("250 ok\r\n", false) }; daten!.append(z); return ("", false) }
      if z.hasPrefix("EHLO") { return ("250-probe\r\n250 AUTH PLAIN LOGIN\r\n", false) }
      if z.hasPrefix("AUTH PLAIN ") { return (Data(base64Encoded: String(z.dropFirst(11))) == Data("\0schaden@example.de\0geh\"eim ü".utf8) ? "235 ok\r\n" : "535 nein\r\n", false) }
      if z == "DATA" { daten = []; return ("354 los\r\n", false) }
      return z == "QUIT" ? ("221 bis dann\r\n", true) : ("250 ok\r\n", false)
    }
  }
}
