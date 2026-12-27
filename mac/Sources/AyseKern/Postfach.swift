import CryptoKit
import Foundation
import Observation

// Postfach: Mails liegen nur auf diesem Mac. Neue Mails werden wie in der Web-App einem Fall oder einer Firma zugeordnet:
// 1. Fallnummer im Betreff, 2. Antwort auf eine bekannte Mail, 3. nur Schadens-Postfach: Absender bei genau einem offenen Fall,
// 4. Adresse oder Domain der Firma, 5. sonst von Hand.

public struct Mail: Codable, Identifiable, Equatable, Sendable {
  public let konto: String, ordner: String, uid: Int
  public var messageId: String, von: String, vonName: String, an: String, cc: String, antwortAn: String, betreff: String, text: String, zeitpunkt: String, eingehend: Bool, gelesen: Bool, markiert: Bool, beantwortet: Bool, anhaenge: [String], bezug: [String]
  /// Newsletter mit Abmeldelink; nil bei Mails aus älteren Fassungen
  public var newsletter: Bool?
  public var id: String { "\(konto)|\(ordner)|\(uid)" }
}
public struct Zuordnung: Codable, Equatable, Sendable {
  public var fallId = "", firmaId = "", verlaufId = "", aktivitaetId = ""
  public init(fallId: String = "", firmaId: String = "") { self.fallId = fallId; self.firmaId = firmaId }
}
struct Ablage: Codable { var extra: Extra?; var konten: [MailKonto] = [], ordner: [String: [MailOrdner]] = [:], mails: [String: Mail] = [:], zuordnung: [String: Zuordnung] = [:], stand: [String: Int] = [:], hoechste: [String: Int] = [:] }
private let freemail: Set = ["gmail.com", "googlemail.com", "gmx.de", "gmx.net", "gmx.at", "gmx.ch", "web.de", "t-online.de", "outlook.com", "outlook.de", "hotmail.com", "hotmail.de", "live.com", "live.de", "msn.com", "yahoo.com", "yahoo.de", "icloud.com", "me.com", "mac.com",
  "aol.com", "aol.de", "freenet.de", "posteo.de", "mail.de", "online.de", "arcor.de", "vodafone.de", "email.de", "mailbox.org", "ionos.de", "proton.me", "protonmail.com"]

@MainActor public extension Stand {
  /// Firma zur Absenderadresse: zuerst genau, dann über die Domain. Bei mehreren Treffern wird nicht geraten.
  func firmaZurMail(_ adresse: String) -> Datensatz? {
    let a = adresse.lowercased(), dom = { (s: String) in s.lowercased().components(separatedBy: "@").dropFirst().last?.trimmingCharacters(in: .whitespaces) ?? "" }, kontakte = alle("ansprechpartner"); guard a.contains("@") else { return nil }
    let genau = Set(alle("auftraggeber").filter { $0.text("email").lowercased() == a }.map(\.id) + kontakte.filter { $0.text("email").lowercased() == a }.map { $0.text("firmaId") })
    if !genau.isEmpty { return genau.count == 1 ? firma(genau.first!) : nil }
    let d = dom(a); guard d.contains("."), !freemail.contains(d) else { return nil }
    let web = { (s: String) in s.lowercased().replacingOccurrences(of: "^(https?://)?(www\\.)?", with: "", options: .regularExpression).components(separatedBy: CharacterSet(charactersIn: "/?")).first ?? "" }
    let l = alle("auftraggeber").filter { f in dom(f.text("email")) == d || web(f.text("website")) == d || kontakte.contains { $0.text("firmaId") == f.id && dom($0.text("email")) == d } }
    return l.count == 1 ? l[0] : nil
  }
}

@MainActor @Observable public final class Postfach {
  public private(set) var laeuft = false
  public internal(set) var fehler = ""
  public private(set) var zuletzt: Date?
  var a = Ablage()
  /// Neu im Posteingang, noch ohne Regeln und Abwesenheitsantwort
  @ObservationIgnored private var eingetroffen: [(Mail, MailInhalt)] = []
  /// Vom Server gesuchte ältere Mails bleiben bis zum Beenden der App stehen.
  @ObservationIgnored var gesucht: Set<String> = []
  @ObservationIgnored var sendetGerade: Set<String> = []
  @ObservationIgnored var faeden: [String: String] = [:]
  @ObservationIgnored var bekannte: (stand: [Int], adressen: Set<String>) = ([], [])
  @ObservationIgnored let stand: Stand
  @ObservationIgnored let passwort: (MailKonto) -> String
  @ObservationIgnored var ordner: URL { stand.ordner.appendingPathComponent("Postfach") }
  /// So weit zurück werden Mails geladen.
  public static let tage = 90

  public init(_ stand: Stand, passwort: @escaping (MailKonto) -> String) {
    self.stand = stand; self.passwort = passwort
    if let d = try? Data(contentsOf: ordner.appendingPathComponent("postfach.json")), let x = try? JSONDecoder().decode(Ablage.self, from: d) { a = x }
  }
  private func schreibe(_ d: Data, _ name: String) throws {
    try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let u = ordner.appendingPathComponent(name); try d.write(to: u, options: .atomic); try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: u.path)
  }
  func sichere() { do { try schreibe(JSONEncoder().encode(a), "postfach.json") } catch { fehler = "Postfach nicht gespeichert: \(error.localizedDescription)" } }
  func datei(_ m: Mail) -> String { SHA256.hash(data: Data(m.id.utf8)).map { String(format: "%02x", $0) }.joined() + ".eml" }

  // MARK: Lesen

  public var konten: [MailKonto] { a.konten }
  public func ordner(_ konto: String) -> [MailOrdner] {
    let reihe = ["INBOX", "SENT", "DRAFTS", "ARCHIVE", "JUNK", "TRASH"], rang = { (o: MailOrdner) in reihe.firstIndex(of: o.spezial) ?? 9 }
    return (a.ordner[konto] ?? [MailOrdner(pfad: "INBOX", name: "INBOX", spezial: "INBOX")]).sorted { (rang($0), $0.name.lowercased()) < (rang($1), $1.name.lowercased()) }
  }
  public func mails(_ konto: String, _ pfad: String, suche: String = "") -> [Mail] {
    a.mails.values.filter { $0.konto == konto && $0.ordner == pfad && (suche.isEmpty || [$0.betreff, $0.von, $0.vonName, $0.an, $0.text].contains { $0.localizedCaseInsensitiveContains(suche) }) }.sorted { ($0.zeitpunkt, $0.uid) > ($1.zeitpunkt, $1.uid) }
  }
  public func mail(_ id: String) -> Mail? { a.mails[id] }
  /// Mails als Zeilen für den Statistik-Baukasten, ohne Papierkorb.
  public var statistik: [Datensatz] {
    let papierkorb = Set(a.konten.flatMap { k in ordner(k.art).filter { $0.spezial == "TRASH" }.map { k.art + "|" + $0.pfad } })
    return a.mails.values.filter { !papierkorb.contains($0.konto + "|" + $0.ordner) }.map { m in
      let z = zuordnung(m), f = stand.firma(z.firmaId)?.text("name") ?? (z.fallId.isEmpty ? "(nicht zugeordnet)" : "Schadensfall"), d = (m.eingehend ? m.von : m.an).split(separator: "@").last.map { $0.prefix { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" }.lowercased() } ?? ""
      return Datensatz(["id": .text(m.id), "datum": .text(String(m.zeitpunkt.prefix(10))), "richtung": .text(m.eingehend ? "erhalten" : "gesendet"), "konto": .text(m.konto), "firma": .text(f), "domain": .text(d.isEmpty ? "–" : d)])
    }
  }
  public func ungelesen(_ konto: String, _ pfad: String) -> Int { a.mails.values.reduce(0) { $0 + ($1.konto == konto && $1.ordner == pfad && !$1.gelesen ? 1 : 0) } }
  public var ungelesen: Int { a.konten.reduce(0) { $0 + ungelesen($1.art, "INBOX") } }
  public func zuordnung(_ m: Mail) -> Zuordnung { a.zuordnung[m.messageId] ?? Zuordnung() }
  /// Vollständiger Inhalt mit HTML und Anhängen aus der gespeicherten Mail.
  public func inhalt(_ m: Mail) -> MailInhalt? { (try? Data(contentsOf: ordner.appendingPathComponent(datei(m)))).map(mailLesen) }

  // MARK: Konten

  /// Anmeldung an beiden Servern prüfen und das Konto merken.
  public func speichere(_ k: MailKonto, passwort p: String) async throws {
    try await Imap.mit(k, p) { _ in }; try await smtpSende(k, p, an: [], nil)
    if let i = a.konten.firstIndex(where: { $0.art == k.art }) { if a.konten[i].adresse != k.adresse { leere(k.art) }; a.konten[i] = k } else { a.konten.append(k) }
    sichere()
  }
  private func leere(_ art: String) {
    for m in a.mails.values where m.konto == art { try? FileManager.default.removeItem(at: ordner.appendingPathComponent(datei(m))); a.mails[m.id] = nil }
    a.ordner[art] = nil; for k in a.stand.keys where k.hasPrefix(art + "|") { a.stand[k] = nil; a.hoechste[k] = nil }
  }
  public func entferne(_ k: MailKonto) { leere(k.art); a.konten.removeAll { $0.art == k.art }; sichere() }

  /// Nach dem Abmelden: Konten und Mails auch aus dem Speicher und von der Platte nehmen.
  public func vergiss() { a = Ablage(); fehler = ""; zuletzt = nil; faeden = [:]; bekannte = ([], []); try? FileManager.default.removeItem(at: ordner) }

  // MARK: Abrufen

  /// Posteingang und Gesendet jedes Kontos abgleichen, dazu den gerade geöffneten Ordner. @return Anzahl neuer Mails
  @discardableResult public func rufeAb(auch: (konto: String, pfad: String)? = nil) async -> Int {
    guard !laeuft, !a.konten.isEmpty else { return 0 }
    laeuft = true; fehler = ""; defer { laeuft = false; if !a.konten.isEmpty { sichere() } }
    var neu = 0
    for k in a.konten {
      do {
        neu += try await Imap.mit(k, passwort(k)) { i in
          let l = try await i.ordner(); self.merkeOrdner(k.art, l)
          var pfade = l.filter { ["INBOX", "SENT"].contains($0.spezial) }.map(\.pfad); if let auch, auch.konto == k.art, !pfade.contains(auch.pfad), l.contains(where: { $0.pfad == auch.pfad }) { pfade.append(auch.pfad) }
          var n = 0; for p in pfade { n += try await self.gleicheAb(i, k, p) }; return n
        }
      } catch is CancellationError { continue }
      catch { fehler = "\(k.adresse): \(error.localizedDescription)" }
    }
    let l = eingetroffen; eingetroffen = []; for (m, x) in l { await verarbeite(m, x) }
    zuletzt = Date(); return neu
  }
  func merkeOrdner(_ art: String, _ l: [MailOrdner]) { a.ordner[art] = l }
  private func gleicheAb(_ i: Imap, _ k: MailKonto, _ pfad: String) async throws -> Int {
    let s = try await i.stand(pfad, seit: plusTage(heute(), -Self.tage)), schluessel = k.art + "|" + pfad
    if a.stand[schluessel] != s.uidValidity { for m in a.mails.values where m.konto == k.art && m.ordner == pfad { entferneLokal(m) }; a.stand[schluessel] = s.uidValidity; a.hoechste[schluessel] = nil } // Nummern gelten nicht mehr
    for var m in a.mails.values where m.konto == k.art && m.ordner == pfad {
      guard let f = s.flaggen[m.uid] else { if !gesucht.contains(m.id) { entferneLokal(m) }; continue }
      (m.gelesen, m.markiert, m.beantwortet) = (f.contains("\\seen"), f.contains("\\flagged"), f.contains("\\answered")); if a.mails[m.id] != m { a.mails[m.id] = m }
    }
    let typ = a.ordner[k.art]?.first { $0.pfad == pfad }?.spezial ?? "", bisher = a.hoechste[schluessel]; var neu = 0
    for uid in s.flaggen.keys.sorted() where a.mails["\(k.art)|\(pfad)|\(uid)"] == nil {
      let (m, x) = try await hole(i, k, pfad, uid, s.flaggen[uid] ?? [], gueltig: s.uidValidity, typ: typ)
      if m.eingehend, typ == "INBOX", a.zuordnung[m.messageId] == nil { nimmAuf(m, x, ablegen: bisher != nil && uid > bisher!) }
      if bisher != nil, uid > bisher!, m.eingehend, typ == "INBOX" { neu += 1; eingetroffen.append((m, x)) }
    }
    a.hoechste[schluessel] = max(bisher ?? 0, s.flaggen.keys.max() ?? 0); sichere(); return neu
  }
  /// Eine Mail laden und auf diesem Mac ablegen.
  func hole(_ i: Imap, _ k: MailKonto, _ pfad: String, _ uid: Int, _ f: Set<String>, gueltig: Int, typ: String) async throws -> (Mail, MailInhalt) {
    let roh = try await i.lade(uid), x = mailLesen(roh), eigene = a.konten.map { $0.adresse.lowercased() }
    let m = Mail(konto: k.art, ordner: pfad, uid: uid, messageId: x.messageId.isEmpty ? "uid-\(pfad)-\(gueltig)-\(uid)@lokal" : x.messageId, von: x.von, vonName: x.vonName, an: x.an, cc: x.cc, antwortAn: x.antwortAn, betreff: x.betreff, text: String(x.text.prefix(20000)),
      zeitpunkt: (x.datum ?? Date()).ISO8601Format(.iso8601WithTimeZone(includingFractionalSeconds: true)), eingehend: !eigene.contains(x.von) && !["SENT", "DRAFTS"].contains(typ), gelesen: f.contains("\\seen"), markiert: f.contains("\\flagged"), beantwortet: f.contains("\\answered"), anhaenge: x.anhaenge.filter { !$0.inline }.map(\.name), bezug: x.bezug, newsletter: !x.abmelden.isEmpty)
    guard a.konten.contains(where: { $0.art == k.art }) else { throw CancellationError() } // inzwischen abgemeldet oder entfernt
    try schreibe(roh, datei(m)); a.mails[m.id] = m; return (m, x)
  }
  func entferneLokal(_ m: Mail) { try? FileManager.default.removeItem(at: ordner.appendingPathComponent(datei(m))); a.mails[m.id] = nil }

  // MARK: Zuordnen

  func ziel(_ m: Mail) -> Zuordnung {
    if let nr = treffer(m.betreff, "\\[Fall (\\d{4}-\\d+)\\]")?[1], let f = stand.alle("faelle").first(where: { $0.text("fallnummer") == nr }) { return Zuordnung(fallId: f.id) }
    for b in m.bezug { if let z = a.zuordnung[b] { if stand.satz("faelle", z.fallId) != nil { return Zuordnung(fallId: z.fallId) }; if stand.firma(z.firmaId) != nil { return Zuordnung(firmaId: z.firmaId) } } }
    if m.konto == "SCHADEN" {
      let l = stand.alle("faelle").filter { f in stand.fallOffen(f) && ["kundeEmail", "auftraggeberEmail"].contains { f.text($0).trimmingCharacters(in: .whitespaces).lowercased() == m.von } }
      if l.count == 1 { return Zuordnung(fallId: l[0].id) }
    }
    return Zuordnung(firmaId: stand.firmaZurMail(m.von)?.id ?? "")
  }
  /// Beim ersten Abruf merkt sich die App die Zuordnung nur hier; in Verlauf und Historie kommt, was danach eintrifft.
  func nimmAuf(_ m: Mail, _ x: MailInhalt, ablegen: Bool) {
    let z = ziel(m); guard z != Zuordnung() else { return }
    if ablegen { lege(m, z, x) } else { a.zuordnung[m.messageId] = z }
  }
  func lege(_ m: Mail, _ z: Zuordnung, _ x: MailInhalt?) {
    var z = z; let wer = m.vonName.isEmpty ? m.von : "\(m.vonName) <\(m.von)>", anh = m.anhaenge.isEmpty ? "" : "\nAnhänge\(z.fallId.isEmpty ? "" : " (zum Fall genommen)"): " + m.anhaenge.joined(separator: ", ")
    let text = (m.eingehend ? "Von: \(wer)" : "An: \(m.an)") + "\nBetreff: \(m.betreff)" + anh + "\n\n" + m.text
    if let f = stand.satz("faelle", z.fallId) {
      let typ = m.eingehend ? "EMAIL_EINGANG" : "EMAIL_AUSGANG", zeit = alsZeitpunkt(m.zeitpunkt)
      // Ruft ein anderes Gerät dasselbe Postfach ab, steht die Mail schon im Verlauf
      if let da = stand.verlauf(f).first(where: { $0.text("typ") == typ && $0.text("text").contains("Betreff: " + m.betreff) && alsZeitpunkt($0.text("zeitpunkt")).map { abs($0.timeIntervalSince(zeit ?? .distantPast)) < 2 } == true }) { z.verlaufId = da.id }
      else {
        let v = Datensatz(["id": .text(kennung()), "fallId": .text(f.id), "zeitpunkt": .text(m.zeitpunkt), "typ": .text(typ), "text": .text(String(text.prefix(8000)))]); stand.merke("verlauf", v); z.verlaufId = v.id
        for b in x?.anhaenge ?? [] where !b.inline { do { try stand.legeAnlage(f.id, name: b.name, daten: b.daten) } catch { fehler = error.localizedDescription } }
        if m.eingehend, stand.fallOffen(f), f.text("wiedervorlageAm").isEmpty || f.text("wiedervorlageAm") > heute() { var n = f; n.setze("wiedervorlageAm", heute()); n.setze("wiedervorlageNotiz", "Neue E-Mail beantworten"); stand.merkeFall(n) } // eine Antwort soll nicht untergehen
      }
      z.firmaId = ""
    } else if stand.firma(z.firmaId) != nil {
      let t = String(((m.eingehend ? "E-Mail erhalten" : "E-Mail gesendet") + "\n" + text).prefix(2000)), tag = alsZeitpunkt(m.zeitpunkt).map(isoTag) ?? heute(), anfang = t.prefix(120)
      if let da = stand.vonFirma("aktivitaeten", z.firmaId).first(where: { $0.text("datum") == tag && $0.text("text").hasPrefix(anfang) }) { z.aktivitaetId = da.id }
      else {
        let adressen = m.eingehend ? [m.von] : mailAdressen(m.an), wer = stand.vonFirma("ansprechpartner", z.firmaId).first { adressen.contains($0.text("email").lowercased()) }?.text("name") ?? ""
        let d = Datensatz(["id": .text(kennung()), "firmaId": .text(z.firmaId), "datum": .text(tag), "art": .text("EMAIL"), "text": .text(t), "kontakt": .text(wer)]); stand.merke("aktivitaeten", d); z.aktivitaetId = d.id
      }
    }
    a.zuordnung[m.messageId] = z
  }
  /// Von Hand zuordnen oder umhängen; leer = Zuordnung aufheben.
  public func ordneZu(_ m: Mail, fall: String = "", firma: String = "") {
    let alt = zuordnung(m)
    if let v = stand.satz("verlauf", alt.verlaufId), alt.fallId != fall { stand.entferne("verlauf", v) }
    if let d = stand.satz("aktivitaeten", alt.aktivitaetId), alt.firmaId != firma || !fall.isEmpty { stand.entferne("aktivitaeten", d) }
    a.zuordnung[m.messageId] = nil; if !fall.isEmpty || !firma.isEmpty { lege(m, Zuordnung(fallId: fall, firmaId: fall.isEmpty ? firma : ""), inhalt(m)) }
    sichere()
  }

  // MARK: Ändern auf dem Server

  func amServer(_ m: Mail, _ arbeit: @escaping (Imap) async throws -> Void) async throws {
    guard let k = a.konten.first(where: { $0.art == m.konto }) else { return }
    let v = a.stand[m.konto + "|" + m.ordner]
    try await Imap.mit(k, passwort(k)) { i in guard try await i.oeffne(m.ordner) == v else { throw MailFehler("Der Ordner wurde auf dem Server neu angelegt – bitte erneut abrufen") }; try await arbeit(i) }
  }
  public func setze(_ m: Mail, gelesen: Bool? = nil, markiert: Bool? = nil) async {
    guard var x = a.mails[m.id] else { return }; let vorher = x
    if let gelesen { x.gelesen = gelesen }; if let markiert { x.markiert = markiert }; guard x != vorher else { return }
    a.mails[m.id] = x
    do { try await amServer(m) { i in if let gelesen { try await i.flagge(m.uid, "\\Seen", gelesen) }; if let markiert { try await i.flagge(m.uid, "\\Flagged", markiert) } }; sichere() }
    catch { a.mails[m.id] = vorher; fehler = error.localizedDescription }
  }
  public func verschiebe(_ m: Mail, nach pfad: String) async {
    do { try await amServer(m) { try await $0.verschiebe(m.uid, nach: pfad) }; entferneLokal(m); sichere() } catch { fehler = error.localizedDescription }
  }
  /// In den Papierkorb des Postfachs – endgültig löscht die App nichts.
  public func loesche(_ m: Mail) async {
    guard let p = ordner(m.konto).first(where: { $0.spezial == "TRASH" }), p.pfad != m.ordner else { fehler = "Kein Papierkorb gefunden oder die Mail liegt schon darin"; return }
    await verschiebe(m, nach: p.pfad)
  }

  // MARK: Senden

  public func antwort(auf m: Mail, alle: Bool = false) -> MailEntwurf {
    var e = MailEntwurf(); let eigene = a.konten.map { $0.adresse.lowercased() }
    e.an = m.eingehend ? (mailAdressen(m.antwortAn).first ?? m.von) : m.an
    if alle { e.cc = mailAdressen(m.an + "," + m.cc).filter { !eigene.contains($0) && !e.an.lowercased().contains($0) }.joined(separator: ", ") }
    e.betreff = treffer(m.betreff, "^(re|aw):") == nil ? "Re: " + m.betreff : m.betreff
    if let f = stand.satz("faelle", zuordnung(m).fallId) { e.betreff = Self.mitFallnummer(e.betreff, f.text("fallnummer")) }
    e.antwortAuf = m.messageId; e.bezug = m.bezug
    e.text = "\n\n" + signatur(m.konto) + "\n\nAm \(zeitText(m.zeitpunkt)) schrieb \(m.vonName.isEmpty ? m.von : m.vonName):\n" + m.text.components(separatedBy: "\n").map { "> " + $0 }.joined(separator: "\n")
    return e
  }
  public func signatur(_ konto: String) -> String { a.konten.first { $0.art == konto }?.signatur ?? "" }
  public static func mitFallnummer(_ betreff: String, _ nr: String) -> String { nr.isEmpty || treffer(betreff, "\\[Fall \\d{4}-\\d+\\]") != nil ? betreff : betreff.trimmingCharacters(in: .whitespaces) + " [Fall \(nr)]" }
  /// Senden, Kopie in „Gesendet“ ablegen und beim Fall bzw. der Firma vermerken.
  public func sende(_ e: MailEntwurf, konto art: String, zu z: Zuordnung = Zuordnung()) async throws {
    guard let k = a.konten.first(where: { $0.art == art }) ?? a.konten.first else { throw MailFehler("Bitte zuerst ein Postfach einrichten") }
    let an = Array(Set(mailAdressen(e.an) + mailAdressen(e.cc) + mailAdressen(e.bcc))); guard !mailAdressen(e.an).isEmpty else { throw MailFehler("Bitte eine gültige Adresse eintragen") }
    let id = UUID().uuidString.lowercased() + "@" + (k.adresse.components(separatedBy: "@").last ?? "localhost"), p = passwort(k), jetzt = Date()
    try await smtpSende(k, p, an: an, mailBauen(e, von: k.adresse, name: k.name, messageId: id, datum: jetzt))
    let m = Mail(konto: k.art, ordner: "", uid: 0, messageId: id, von: k.adresse, vonName: k.name, an: e.an, cc: e.cc, antwortAn: "", betreff: e.betreff, text: e.text, zeitpunkt: jetztIso(), eingehend: false, gelesen: true, markiert: false, beantwortet: false, anhaenge: e.anhaenge.map(\.name), bezug: e.bezug)
    if z.fallId.isEmpty && z.firmaId.isEmpty { a.zuordnung[id] = Zuordnung(firmaId: "") } else { lege(m, z, nil) }
    sichere()
    // Die Mail ist verschickt; die Ablage in „Gesendet“ ist ein Zusatz.
    let kopie = mailBauen(e, von: k.adresse, name: k.name, messageId: id, datum: jetzt, mitBcc: true)
    do { try await Imap.mit(k, p) { i in if let o = try await i.ordner().first(where: { $0.spezial == "SENT" }) { try await i.lege(kopie, in: o.pfad) } } } catch { fehler = "Gesendet, aber ohne Kopie im Ordner „Gesendet“: \(error.localizedDescription)" }
  }
}
