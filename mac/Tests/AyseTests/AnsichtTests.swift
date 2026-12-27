import AppKit
import SwiftUI
import XCTest
@testable import AyseCRM
@testable import AyseKern

/// Öffnet jeden Bereich mit Daten in einem unsichtbaren Fenster. Mit BILDER=<Ordner> entstehen Bildschirmfotos, mit AYSE_PROBE=<Ordner> aus einem eigenen Stand, mit DUNKEL=1 dunkel, mit BREITE=<Punkte> in anderer Fensterbreite.
@MainActor final class AnsichtTests: XCTestCase {
  /// Marken stehen auf ihrem eigenen Farbton über Fenster, Karte oder ausgewählter Zeile.
  func testFarbigeSchriftIstLesbar() {
    func rgb(_ n: Int) -> [Double] { [16, 8, 0].map { Double(n >> $0 & 255) / 255 } }
    func hell(_ c: [Double]) -> Double { zip(c, [0.2126, 0.7152, 0.0722]).reduce(0) { $0 + ($1.0 <= 0.04045 ? $1.0 / 12.92 : pow(($1.0 + 0.055) / 1.055, 2.4)) * $1.1 } }
    for f in [Farbe.blau, .gelb, .gruen, .rot] { for (ton, gruende) in [(f.toene!.hell, [0xFFFFFF, 0xF7F7F7, 0xDCDCDC]), (f.toene!.dunkel, [0x1E1E1E, 0x2A2A2A, 0x464646])] { for g in gruende {
      let s = rgb(ton), h = zip(s, rgb(g)).map { $0 * 0.14 + $1 * 0.86 }, l = [hell(s), hell(h)].sorted()
      XCTAssertGreaterThanOrEqual((l[1] + 0.05) / (l[0] + 0.05), 4.5, "\(f) auf \(String(g, radix: 16))")
    } } }
  }
  func testTastenWieInDerWindowsApp() {
    func t(_ z: String, _ c: UInt16 = 0, _ f: NSEvent.ModifierFlags = [], text: Bool = false, frei: Bool = true, _ b: Bereich = .firmen) -> Tat? { tat(z, code: c, f, text: text, frei: frei, bereich: b) }
    XCTAssertEqual(t("", 96, .function), .abgleichen); XCTAssertEqual(t("k"), .kalender); XCTAssertEqual(t("k", 0, [], .postfach), .mail(.vorige)); XCTAssertEqual(t("R", 0, .shift, .postfach), .mail(.allen)); XCTAssertEqual(t("", 117, .function, .postfach), .mail(.loeschen))
    XCTAssertEqual(t("", 123, [.option, .function, .numericPad]), .zurueck); XCTAssertEqual(t("2", 0, .option), .bereich(1)); XCTAssertEqual(t("f", 0, .control), .suchen); XCTAssertEqual(t("f", 0, .control, .postfach), .mail(.weiterleiten))
    // In Eingabefeldern und Dialogen bleiben Buchstaben, Alt (Sonderzeichen) und Entf normale Eingabe
    for (z, c, f) in [("n", 0, []), ("5", 0, .option), ("", 117, .function), ("", 123, .option)] as [(String, UInt16, NSEvent.ModifierFlags)] { XCTAssertNil(t(z, c, f, text: true, .postfach)); XCTAssertNil(t(z, c, f, frei: false, .postfach)) }
    XCTAssertEqual(t("c", 0, .control, text: true), .alsBefehl("c", .command)); XCTAssertEqual(t("y", 0, .control, text: true, frei: false), .alsBefehl("z", [.command, .shift])); XCTAssertNil(t("w", 0, .control)); XCTAssertNil(t("q", 0, .control)); XCTAssertNil(t("c", 0, .command))
  }
  func testZurueckUndVor() {
    let a = Ansicht(); a.bereich = .uebersicht
    func geh(_ los: () -> Void) { let alt = a.ort; los(); if a.ort != alt { a.merke(alt, neu: a.ort) } }
    geh { a.zeige(.firmen, "f1") }; geh { a.zeige(.faelle, "x") }; geh { a.geheZurueck() }
    XCTAssertEqual(a.bereich, .firmen); XCTAssertEqual(a.satz, "f1"); geh { a.geheVor() }; XCTAssertEqual(a.satz, "x"); geh { a.geheZurueck() }; geh { a.geheZurueck() }; XCTAssertEqual(a.bereich, .uebersicht)
    geh { a.bereich = .lager }; XCTAssertTrue(a.vorwaerts.isEmpty); XCTAssertEqual(a.rueckwaerts.count, 1)
  }
  /// ImageKit meldet Geräte noch nach dem Schließen; das Feld darf dann nicht weg sein.
  func testScannerSchliessenWaehrendDerSuche() async throws {
    _ = NSApplication.shared
    for i in 0..<12 {
      let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 580), styleMask: [.titled], backing: .buffered, defer: false); w.isReleasedWhenClosed = false
      w.contentView = NSHostingView(rootView: ScannerBogen { _ in }); w.contentView!.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(i * 25)); w.contentView = nil; w.close()
    }
    try await Task.sleep(for: .seconds(1))
  }
  func testAlleBereicheLassenSichZeigen() async throws {
    UserDefaults.standard.set(0, forKey: "AppleAccentColor"); _ = NSApplication.shared; let u = ProcessInfo.processInfo.environment
    NSApp.appearance = NSAppearance(named: u["DUNKEL"] == nil ? .aqua : .darkAqua)
    var o = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    if let p = u["AYSE_PROBE"] { o = URL(fileURLWithPath: p) } else {
      var j = try JSONSerialization.jsonObject(with: Data(contentsOf: XCTUnwrap(Bundle.module.url(forResource: "betrieb", withExtension: "json")))) as! [String: Any]
      j["rolle"] = "ADMIN"; j["einstellungen"] = ["apiUrl": "http://127.0.0.1:9/exec"]; try FileManager.default.createDirectory(at: o, withIntermediateDirectories: true); try JSONSerialization.data(withJSONObject: j).write(to: o.appendingPathComponent("stand.json"))
    }
    let s = Stand(ordner: o, token: "T:probe") { _ in }, a = Ansicht(); UserDefaults.standard.register(defaults: ["ichId": s.aktivesPersonal.first?.id ?? ""]); let p = Postfach(s) { _ in "" }; a.tag = u["AYSE_PROBE"] == nil ? "2025-03-05" : heute()
    var post = MailKonto(art: "SCHADEN"); post.adresse = "schaden@example.de"; p.a.konten = [post]
    for i in 1...3 { let m = Mail(konto: "SCHADEN", ordner: "INBOX", uid: i, messageId: "p\(i)", von: "kunde\(i)@example.de", vonName: "Kunde \(i)", an: post.adresse, cc: "", antwortAn: "", betreff: "Kratzer am Sofa \(i)", text: "Guten Tag,\n\nam Sofa ist ein Kratzer.", zeitpunkt: "2025-03-05T09:0\(i):00.000Z", eingehend: true, gelesen: i > 1, markiert: i == 2, beantwortet: false, anhaenge: i == 3 ? ["foto.jpg"] : [], bezug: []); p.a.mails[m.id] = m }
    p.setzeKategorie(p.mail("SCHADEN|INBOX|2")!, "Kunde", true)
    let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 820), styleMask: [.titled, .resizable], backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.appearance = NSApp.appearance
    w.contentView = NSHostingView(rootView: Hauptfenster().environment(s).environment(p).environment(a).environment(\.locale, Locale(identifier: "de_DE"))); w.setContentSize(NSSize(width: u["BREITE"].flatMap(Double.init) ?? 1280, height: 820))
    let nur = u["NUR"]?.split(separator: ",").map(String.init)
    for (b, t) in [(Bereich.uebersicht, ""), (.kalender, ""), (.termine, ""), (.aufgaben, "aufgabenIntern"), (.postfach, ""), (.fahrer, ""), (.touren, "touren"), (.faelle, "faelle"), (.firmen, "auftraggeber"), (.personal, "mitarbeiter"), (.zeiten, "mitarbeiter"), (.fuhrpark, "fahrzeuge"), (.lager, "lager"), (.belege(.offen), "belege"), (.eingang, "eingang"), (.abrechnung, ""), (.tanken, ""), (.statistik, "")] where nur?.contains(b.titel) ?? true {
      a.bereich = b; try await Task.sleep(for: .milliseconds(150)); let erster = s.alle(t).filter { t != "touren" || $0.text("datum") == a.tag }.map(\.id).sorted().first
      if case .belege = b { a.auswahl = erster } else { a.satz = b == .postfach ? "SCHADEN|INBOX|2" : erster }
      try await Task.sleep(for: .milliseconds(u["BILDER"] == nil ? 100 : 300)); let v = w.contentView!; v.layoutSubtreeIfNeeded(); XCTAssertEqual(a.bereich, b)
      let r = try XCTUnwrap(v.bitmapImageRepForCachingDisplay(in: v.bounds)); v.cacheDisplay(in: v.bounds, to: r)
      if let z = u["BILDER"] { try r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: z).appendingPathComponent(b.titel + ".png")) }
    }
    w.close()
    guard nur == nil || nur!.contains("Dialoge") else { return }
    let f = s.alle("auftraggeber")[0], fall = s.alle("faelle")[0]; var mail = MailEntwurf(); mail.an = "a@example.de"; mail.text = "Guten Tag"
    let boegen: [(String, AnyView)] = [("Fall", AnyView(FallBogen(f: fall))), ("Aufgabe", AnyView(AufgabeBogen(a: s.neueAufgabe(bezug: ("firma", f.id))))), ("Lager", AnyView(LagerBogen(x: s.neuesLager()))), ("Eingang", AnyView(EingangBogen(Datensatz(["id": .text("e1"), "datum": .text(heute())]), betraege: (10000, 1900)))),
      ("Extern", AnyView(ExterneRechnung())), ("AusTouren", AnyView(AusTouren(firma: "f0000001", von: plusTage(a.tag, -20), bis: plusTage(a.tag, 20)))), ("Mail", AnyView(MailBogen(e: mail, konto: "SCHADEN"))), ("Schreiben", AnyView(SchreibenBogen(s: Schreiben(an: "a@example.de", betreff: "Betreff", text: "Text"), anschrift: ["Firma", "Weg 1"]))),
      ("Firma", AnyView(SatzBogen("Firma", firmaFelder, f) { _ in })), ("Einstellungen", AnyView(EinstellungenAnsicht()))]
    var rk = Rollkarte(); rk.datum = heute(); rk.stopps = [Rollstopp()]; rk.stopps[0].kundeName = "Meier"; rk.stopps[0].adresse = "Weg 3, 4799 Krefeld"; let m = s.alle("mitarbeiter")[0]; var b = Benutzer(); b.id = "b1"; b.name = "Ali Demir"; b.login = "ali"; b.mitarbeiterId = m.id
    let datei = try PersonalDatei(Data("{\"mitarbeiter\":[{\"name\":\"Neu Person\"}],\"lohn\":[]}".utf8)), tour = s.alle("touren")[0]
    let neue: [(String, AnyView)] = [("Rollkarte", AnyView(RollkarteBogen(r: rk, tour: nil))), ("Abliefern", AnyView(AbliefernBogen(t: tour))), ("Kalkulator", AnyView(KalkulatorBogen(k: s.neueKalkulation()))), ("Brief", AnyView(BriefBogen())), ("Berichte", AnyView(Berichte(tag: heute()))), ("Rundnachricht", AnyView(RundnachrichtBogen())), ("An alle", AnyView(ReiheSenden(titel: "An alle", l: s.tagesSendungen(heute())))), ("Tour-Nr", AnyView(FreitextBogen(titel: "Tour-Nr.", hilfe: "leer = ohne Nummer", leerErlaubt: true) { _ in })), ("Senden", AnyView(TourSenden(id: tour.id))), ("Bussgeld", AnyView(BussgeldBogen(kz: "RS-AT 100"))), ("Wochenplan", AnyView(TextBogen(titel: "Wochenplan", text: s.wochenplanText(m), telefon: "0151 2"))),
      ("Doppelte", AnyView(DoppelteBogen())), ("Zusammen", AnyView(ZusammenBogen(a: m, b: s.alle("mitarbeiter")[1]))), ("Personaldatei", AnyView(PersonalImportBogen(d: datei, stand: s))), ("Benutzer", AnyView(BenutzerBogen(b: b, vergeben: [], istHauptadmin: true, sichern: { _, _ in }, loesche: { _ in }))), ("Benutzerliste", AnyView(BenutzerVerwaltung(l: [b]).frame(width: 520, height: 520))),
      ("Fahrerkarten", AnyView(FahrerkartenBogen(l: [.init(name: "x.ddd", daten: Data(), karte: nil, fehler: "Keine Fahrerkarte")]))), ("Baukasten", AnyView(Form { BaukastenAnsicht(von: "2025-01-01", bis: heute()) }.formStyle(.grouped).frame(width: 760, height: 790))), ("Fahrerkarte", AnyView(Form { FahrerkartenTeil(m: s.mitarbeiter("m0000001") ?? m); NachweisTeil(m: m) }.formStyle(.grouped).frame(width: 900, height: 600)))]
    s.einstellungen["lagerPlaetze"] = "A1-A12, Halle"; var ware = s.neuesLager(); ware.setze("platz", "A2"); ware.setze("artikel", "Sofa Oslo")
    let plan = [("Lagerplan", AnyView(VStack { Stellplaetze(da: [ware]) }.padding(20).frame(width: 700, height: 300)))]
    let einer = AnyView(NotfallBogen(t: tour)); var ablage = MailRegel(); ablage.von = "x"; let kontrolle = s.fahrzeuge[0]
    let betrieb: [(String, AnyView)] = [("Notfall", einer), ("Unfall", AnyView(UnfallBogen(t: tour))), ("Kontrolle", AnyView(KontrolleBogen(z: kontrolle, t: tour))), ("Suche", AnyView(SucheBogen())), ("Neu", AnyView(SucheBogen(s: ">"))), ("Tasten", AnyView(TastenBogen())), ("Karten", AnyView(KartenBogen())), ("Datenqualität", AnyView(DatenqualitaetBogen())), ("Einreichen", AnyView(EinreichenBogen(m: m))), ("Nachweis", AnyView(NachweisBogen(a: s.neueAufgabe("✍ Unterweisung Ladungssicherung")))),
      ("Protokoll", AnyView(ProtokollBogen())), ("Daten", AnyView(DatenEinstellungen().frame(width: 640, height: 580))), ("Darstellung", AnyView(DarstellungEinstellungen().frame(width: 640, height: 580))), ("Regel", AnyView(RegelBogen(r: ablage))), ("QuickStep", AnyView(QuickStepBogen(q: QuickStep()))), ("Regeln", AnyView(MailEinstellungen(seite: "Regeln"))), ("Postvorlagen", AnyView(MailEinstellungen(seite: "Vorlagen"))), ("Abwesend", AnyView(MailEinstellungen(seite: "Abwesenheit"))), ("Ausgang", AnyView(AusgangBogen())),
      ("Eingereicht", AnyView(EingereichteBogen())), ("Stapel", AnyView(EingangStapel(urls: []))), ("Aushilfen", AnyView(AushilfenBogen())), ("Anwesenheit", AnyView(AnwesenheitBogen())), ("Fristenmatrix", AnyView(FristenmatrixBogen())), ("Ausrüstung", AnyView(AusruestungBogen())), ("Abwesenheiten", AnyView(AbwesenheitenBogen())), ("Abwesenheit", AnyView(AbwesenheitBogen(x: neueAbwesenheit("")))),
      ("Interessent", AnyView(InteressentBogen())), ("Anruf", AnyView(AnrufBogen(f: f))), ("Serienmail", AnyView(SerienmailBogen())), ("Vorschüsse", AnyView(VorschuesseBogen(l: [Datensatz(["id": .text("v1"), "mitarbeiterId": .text(m.id), "art": .text("VORSCHUSS"), "weg": .text("BAR"), "datum": .text("2025-03-04"), "betragCent": .zahl(50000)])]))), ("Vorschuss", AnyView(VorschussBogen(d: Datensatz(["id": .text("v2"), "art": .text("VORSCHUSS"), "weg": .text("BAR"), "datum": .text("2025-03-04")]), neu: true, l: []))), ("Scanner", AnyView(ScannerBogen { _ in })), ("Signatur", AnyView(SignaturBogen(s: MailSignatur()))), ("Preise", AnyView(PreiseBogen(f: f))), ("Name", AnyView(NameBogen(titel: "Name", name: "x") { _ in })), ("Status", AnyView(StatusBogen(f: fall)))]
    for (n, b) in boegen + neue + plan + betrieb {
      let h = NSHostingView(rootView: b.environment(s).environment(p).environment(a).environment(\.locale, Locale(identifier: "de_DE"))), g = h.fittingSize, x = NSWindow(contentRect: NSRect(origin: .zero, size: g), styleMask: [.titled], backing: .buffered, defer: false)
      x.isReleasedWhenClosed = false; x.appearance = w.appearance; x.contentView = h; try await Task.sleep(for: .milliseconds(100)); XCTAssertGreaterThan(g.width, 300, n); XCTAssertLessThan(g.height, 800, "\(n) passt nicht auf kleine Bildschirme")
      let r = try XCTUnwrap(h.bitmapImageRepForCachingDisplay(in: h.bounds)); h.cacheDisplay(in: h.bounds, to: r); if let z = u["BILDER"] { try r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: z).appendingPathComponent("Dialog-\(n).png")) }; x.close()
    }
  }
}
