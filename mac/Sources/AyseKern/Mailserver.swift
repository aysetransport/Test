import Foundation

// Direkt zum Postfach: IMAP zum Lesen, SMTP zum Senden, immer verschlüsselt. Nur die Befehle, die das Postfach braucht.

public enum Sicherheit: String, Codable, CaseIterable, Sendable { case ssl = "SSL", starttls = "STARTTLS", keine = "KEINE" }
public struct MailKonto: Codable, Equatable, Identifiable, Sendable {
  /// SCHADEN oder ALLGEMEIN
  public var art: String, adresse = "", benutzer = "", name = "", imapHost = "", imapPort = 993, imapSicherheit = Sicherheit.ssl, smtpHost = "", smtpPort = 465, smtpSicherheit = Sicherheit.ssl, signatur = ""
  public init(art: String) { self.art = art }
  public var id: String { art }
  var anmeldename: String { benutzer.isEmpty ? adresse : benutzer }
}
public struct MailAnbieter: Identifiable, Sendable { public let id: String, imap: String, smtp: String, smtpPort: Int, sicherheit: Sicherheit }
public let mailAnbieter = [MailAnbieter(id: "IONOS (1&1)", imap: "imap.ionos.de", smtp: "smtp.ionos.de", smtpPort: 465, sicherheit: .ssl), MailAnbieter(id: "STRATO", imap: "imap.strato.de", smtp: "smtp.strato.de", smtpPort: 465, sicherheit: .ssl),
  MailAnbieter(id: "GMX", imap: "imap.gmx.net", smtp: "mail.gmx.net", smtpPort: 465, sicherheit: .ssl), MailAnbieter(id: "WEB.DE", imap: "imap.web.de", smtp: "smtp.web.de", smtpPort: 587, sicherheit: .starttls),
  MailAnbieter(id: "Telekom (T-Online)", imap: "secureimap.t-online.de", smtp: "securesmtp.t-online.de", smtpPort: 465, sicherheit: .ssl)]
public struct MailFehler: LocalizedError { public let errorDescription: String?, anmeldung: Bool; init(_ t: String, anmeldung: Bool = false) { errorDescription = t; self.anmeldung = anmeldung } }
private let abgelehnt = MailFehler("Das Postfach hat die Anmeldung abgelehnt. Bitte Adresse und Passwort prüfen.", anmeldung: true)

/// Eine Textverbindung; wird nur nacheinander benutzt.
final class Leitung: @unchecked Sendable {
  private let sitzung = URLSession(configuration: .ephemeral), t: URLSessionStreamTask; private var puffer = Data()
  /// Ohne Verschlüsselung nur auf diesem Mac (Probeserver): das Passwort geht nie im Klartext ins Netz.
  static func zu(_ host: String, _ port: Int, _ s: Sicherheit) throws -> Leitung {
    guard s != .keine || host == "127.0.0.1" else { throw MailFehler("Ohne Verschlüsselung verbindet sich die App nicht. Bitte SSL oder STARTTLS wählen.") }
    return Leitung(host, port, tls: s == .ssl)
  }
  private init(_ host: String, _ port: Int, tls: Bool) { t = sitzung.streamTask(withHostName: host, port: port); t.resume(); if tls { t.startSecureConnection() } }
  /// Ab hier verschlüsselt; was vorher unverschlüsselt ankam, zählt nicht mehr.
  func verschluessele() { puffer = Data(); t.startSecureConnection() }
  func schliesse() { t.closeWrite(); t.closeRead(); sitzung.finishTasksAndInvalidate() }
  private func mehr() async throws {
    let (d, ende) = try await t.readData(ofMinLength: 1, maxLength: 1 << 18, timeout: 45)
    if let d, !d.isEmpty { puffer.append(d) } else if ende { throw MailFehler("Der Mailserver hat die Verbindung beendet") }
  }
  func zeile() async throws -> String {
    var ab = puffer.startIndex
    while true {
      if let i = puffer[ab...].firstIndex(of: 10) { let z = puffer[..<i]; puffer = Data(puffer[(i + 1)...]); return String(decoding: z.last == 13 ? z.dropLast() : z, as: UTF8.self) }
      guard puffer.count < 1 << 20 else { throw MailFehler("Der Mailserver antwortet nicht wie erwartet") }
      ab = puffer.endIndex; try await mehr()
    }
  }
  func lies(_ n: Int) async throws -> Data {
    guard n <= 80 << 20 else { throw MailFehler("Die Mail ist zu groß") }
    while puffer.count < n { try await mehr() }
    let d = Data(puffer.prefix(n)); puffer = Data(puffer.dropFirst(n)); return d
  }
  func sende(_ d: Data) async throws { try await t.write(d, timeout: 120) }
  func sende(_ s: String) async throws { try await sende(Data((s + "\r\n").utf8)) }
}

public struct MailOrdner: Codable, Equatable, Identifiable, Sendable { public let pfad: String, name: String, spezial: String; public var id: String { pfad } }
struct ImapStand: Sendable { let uidValidity: Int; var flaggen: [Int: Set<String>] }

private let spezialNamen = [("SENT", "^(inbox[./])?(sent|gesendet|gesendete (objekte|elemente|nachrichten)|sent (items|messages|mail))$"), ("DRAFTS", "^(inbox[./])?(drafts|entw(ü|ue)rfe|entwurf)$"),
  ("TRASH", "^(inbox[./])?(trash|papierkorb|gel(ö|oe)schte (objekte|elemente)|deleted (items|messages)|bin)$"), ("JUNK", "^(inbox[./])?(junk|spam|junk-e-mail|unerw(ü|ue)nscht|spamverdacht|bulk)$"), ("ARCHIVE", "^(inbox[./])?(archiv|archive)$")]
/// Ordnernamen kommen in „modified UTF-7“: „Entw&APw-rfe“ → „Entwürfe“.
func ausUtf7(_ s: String) -> String {
  var r = "", rest = Substring(s)
  while let i = rest.firstIndex(of: "&") {
    r += rest[..<i]; rest = rest[rest.index(after: i)...]; guard let e = rest.firstIndex(of: "-") else { return r + "&" + rest }
    let b = String(rest[..<e]).replacingOccurrences(of: ",", with: "/"); rest = rest[rest.index(after: e)...]
    r += b.isEmpty ? "&" : Data(base64Encoded: b + String(repeating: "=", count: (4 - b.count % 4) % 4)).flatMap { String(data: $0, encoding: .utf16BigEndian) } ?? "?"
  }
  return r + rest
}

/// Gegenstück zu `ausUtf7`: „Entwürfe“ → „Entw&APw-rfe“.
func nachUtf7(_ s: String) -> String {
  var r = "", offen = ""; func leere() { if !offen.isEmpty { r += "&" + offen.data(using: .utf16BigEndian)!.base64EncodedString().replacingOccurrences(of: "=", with: "").replacingOccurrences(of: "/", with: ",") + "-"; offen = "" } }
  for c in s.unicodeScalars { if c.value >= 32, c.value < 127 { leere(); r += c == "&" ? "&-" : String(c) } else { offen.unicodeScalars.append(c) } }
  leere(); return r
}

final class Imap: @unchecked Sendable {
  struct Antwort { var text: String, literale: [Data] }
  private let l: Leitung; private var nr = 0, kann = ""
  private init(_ l: Leitung) { self.l = l }

  /// Verbinden, anmelden, arbeiten, abmelden.
  static func mit<T>(_ k: MailKonto, _ passwort: String, _ arbeit: (Imap) async throws -> T) async throws -> T {
    let i = Imap(try Leitung.zu(k.imapHost, k.imapPort, k.imapSicherheit)); defer { i.l.schliesse() }
    do {
      guard try await i.l.zeile().hasPrefix("* ") else { throw MailFehler("Der Mailserver antwortet nicht wie erwartet") }
      if k.imapSicherheit == .starttls { _ = try await i.befehl("STARTTLS"); i.l.verschluessele() }
      do { _ = try await i.befehl("LOGIN ", [k.anmeldename, passwort]) } catch let e as MailFehler where e.anmeldung == false && e.localizedDescription.hasPrefix("NO") { throw abgelehnt }
      i.kann = try await i.befehl("CAPABILITY").map(\.text).joined(separator: " ").uppercased()
      let r = try await arbeit(i); _ = try? await i.befehl("LOGOUT"); return r
    } catch let e as MailFehler { throw e } catch { throw MailFehler("Keine Verbindung zum Postfach: " + error.localizedDescription) }
  }
  private func gequotet(_ s: String) -> String? { s.utf8.allSatisfy { $0 >= 32 && $0 < 127 } ? "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"" : nil }
  /// Befehl senden; Werte gehen als Zeichenkette oder, mit Umlauten, als Literal hinaus.
  @discardableResult private func befehl(_ s: String, _ werte: [String] = [], literal: Data? = nil) async throws -> [Antwort] {
    nr += 1; let marke = "A\(nr)"; var z = marke + " " + s, antworten: [Antwort] = []
    for (i, w) in werte.enumerated() {
      if i > 0 { z += " " }
      if let q = gequotet(w) { z += q } else { let d = Data(w.utf8); try await l.sende(z + "{\(d.count)}"); try await warteAufPlus(marke); try await l.sende(d); z = "" }
    }
    if let literal { try await l.sende(z + " {\(literal.count)}"); try await warteAufPlus(marke); try await l.sende(literal); z = "" }
    try await l.sende(z)
    while true {
      var a = Antwort(text: "", literale: [])
      while true { // „{123}“ am Zeilenende: es folgen 123 Bytes, dann geht die Zeile weiter
        let zeile = try await l.zeile(); a.text += zeile
        guard zeile.hasSuffix("}"), let auf = zeile.lastIndex(of: "{"), let n = Int(zeile[zeile.index(after: auf)...].dropLast().filter { $0 != "+" }) else { break }
        a.text = String(a.text.dropLast(zeile.distance(from: auf, to: zeile.endIndex))) + "{#\(a.literale.count)}"; a.literale.append(try await l.lies(n))
      }
      if a.text.hasPrefix(marke + " ") {
        let r = String(a.text.dropFirst(marke.count + 1)); guard r.uppercased().hasPrefix("OK") else { throw MailFehler(r) }
        antworten.append(a); return antworten
      }
      antworten.append(a)
    }
  }
  private func warteAufPlus(_ marke: String) async throws { while true { let z = try await l.zeile(); if z.hasPrefix("+") { return }; if z.hasPrefix(marke + " ") { throw MailFehler(String(z.dropFirst(marke.count + 1))) } } }

  func ordner() async throws -> [MailOrdner] {
    try await befehl("LIST \"\" \"*\"").compactMap { a in
      guard let m = treffer(a.text, "^\\* LIST \\(([^)]*)\\) (NIL|\"(?:[^\"\\\\]|\\\\.)*\") (.+)$"), treffer(m[1], "\\\\(Noselect|NonExistent)") == nil else { return nil }
      var pfad = m[3]; if pfad.hasPrefix("{#"), let d = a.literale.first { pfad = String(decoding: d, as: UTF8.self) } else if pfad.hasPrefix("\"") { pfad = String(pfad.dropFirst().dropLast()).replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\\\", with: "\\") }
      let klar = ausUtf7(pfad), trenner = m[2] == "NIL" ? "" : String(m[2].dropFirst().dropLast().suffix(1)), name = trenner.isEmpty ? klar : klar.components(separatedBy: trenner).last ?? klar
      let art = pfad.uppercased() == "INBOX" ? "INBOX" : treffer(m[1], "\\\\(Sent|Drafts|Trash|Junk|Archive|All)\\b").map { $0[1].uppercased() } ?? spezialNamen.first { treffer(klar, $0.1) != nil }?.0 ?? ""
      return MailOrdner(pfad: pfad, name: name, spezial: art)
    }
  }
  /// Ordner öffnen und Flaggen aller Mails seit einem Tag holen.
  func stand(_ pfad: String, seit: String) async throws -> ImapStand {
    let a = try await befehl("SELECT ", [pfad]), v = a.compactMap { treffer($0.text, "UIDVALIDITY (\\d+)").flatMap { Int($0[1]) } }.first ?? 0, n = a.compactMap { treffer($0.text, "^\\* (\\d+) EXISTS").flatMap { Int($0[1]) } }.last ?? 0
    var s = ImapStand(uidValidity: v, flaggen: [:]); guard n > 0, let d = alsDatum(seit) else { return s }
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "d-MMM-yyyy"
    let uids = try await befehl("UID SEARCH SINCE " + f.string(from: d)).filter { $0.text.uppercased().hasPrefix("* SEARCH") }.flatMap { $0.text.split(separator: " ").compactMap { Int($0) } }
    for b in stride(from: 0, to: uids.count, by: 500) {
      for a in try await befehl("UID FETCH \(uids[b..<min(b + 500, uids.count)].map(String.init).joined(separator: ",")) (UID FLAGS)") { if let u = treffer(a.text, "\\bUID (\\d+)").flatMap({ Int($0[1]) }), let f = treffer(a.text, "FLAGS \\(([^)]*)\\)") { s.flaggen[u] = Set(f[1].lowercased().split(separator: " ").map(String.init)) } }
    }
    return s
  }
  /// Vollständige Mail, ohne sie als gelesen zu markieren (Ordner muss offen sein).
  func lade(_ uid: Int) async throws -> Data {
    guard let d = try await befehl("UID FETCH \(uid) (UID BODY.PEEK[])").first(where: { !$0.literale.isEmpty })?.literale.last else { throw MailFehler("Die E-Mail gibt es auf dem Server nicht mehr.") }
    return d
  }
  func oeffne(_ pfad: String) async throws -> Int { try await befehl("SELECT ", [pfad]).compactMap { treffer($0.text, "UIDVALIDITY (\\d+)").flatMap { Int($0[1]) } }.first ?? 0 }
  func flagge(_ uid: Int, _ f: String, _ an: Bool) async throws { try await befehl("UID STORE \(uid) \(an ? "+" : "-")FLAGS.SILENT (\(f))") }
  func verschiebe(_ uid: Int, nach: String) async throws {
    if kann.contains(" MOVE") { try await befehl("UID MOVE \(uid) ", [nach]); return }
    try await befehl("UID COPY \(uid) ", [nach]); try await flagge(uid, "\\Deleted", true)
    if kann.contains("UIDPLUS") { try await befehl("UID EXPUNGE \(uid)") } // ohne UIDPLUS bliebe nur EXPUNGE – das löschte auch fremd Markiertes
  }
  func legeOrdnerAn(_ pfad: String) async throws { try await befehl("CREATE ", [pfad]); _ = try? await befehl("SUBSCRIBE ", [pfad]) }
  func benenneOrdner(_ alt: String, _ neu: String) async throws { try await befehl("RENAME ", [alt, neu]); _ = try? await befehl("SUBSCRIBE ", [neu]) }
  func loescheOrdner(_ pfad: String) async throws { try await befehl("DELETE ", [pfad]) }
  /// Trennzeichen zwischen Ordner und Unterordner.
  func trenner() async throws -> String { try await befehl("LIST \"\" \"\"").compactMap { treffer($0.text, "^\\* LIST \\([^)]*\\) \"(.)\"")?[1] }.first ?? "/" }
  /// Alles im geöffneten Ordner endgültig löschen (nur Papierkorb und Spam, nach Rückfrage).
  func leere() async throws { if try await befehl("UID SEARCH ALL").contains(where: { treffer($0.text, "^\\* SEARCH \\d") != nil }) { try await befehl("UID STORE 1:* +FLAGS.SILENT (\\Deleted)"); try await befehl("EXPUNGE") } }
  func suche(_ s: String) async throws -> [Int] { try await befehl("UID SEARCH CHARSET UTF-8 TEXT ", [s]).filter { $0.text.uppercased().hasPrefix("* SEARCH") }.flatMap { $0.text.split(separator: " ").compactMap { Int($0) } } }
  func flaggen(_ uid: Int) async throws -> Set<String> { try await befehl("UID FETCH \(uid) (UID FLAGS)").compactMap { treffer($0.text, "FLAGS \\(([^)]*)\\)").map { Set($0[1].lowercased().split(separator: " ").map(String.init)) } }.first ?? [] }
  func lege(_ d: Data, in pfad: String, entwurf: Bool = false) async throws {
    guard let q = gequotet(pfad) else { throw MailFehler("Ordnername nicht möglich") }
    try await befehl("APPEND \(q) (\\Seen\(entwurf ? " \\Draft" : ""))", literal: d)
  }
}

/// Mail verschicken. Angenommen heißt: Der Server hat sie übernommen.
func smtpSende(_ k: MailKonto, _ passwort: String, an: [String], _ mail: Data?) async throws {
  let l = try Leitung.zu(k.smtpHost, k.smtpPort, k.smtpSicherheit); defer { l.schliesse() }
  func antwort(_ erlaubt: Int...) async throws -> [String] {
    var r: [String] = []
    while true {
      let z = try await l.zeile(); r.append(z); if z.count > 3, z[z.index(z.startIndex, offsetBy: 3)] == "-" { continue }
      guard let c = Int(z.prefix(3)), erlaubt.contains(c) else { throw z.hasPrefix("535") || z.hasPrefix("534") || z.hasPrefix("530") ? abgelehnt : MailFehler("Der Mailserver lehnt ab: " + z) }
      return r
    }
  }
  do {
    _ = try await antwort(220); try await l.sende("EHLO mac.local"); var kann = try await antwort(250)
    if k.smtpSicherheit == .starttls {
      try await l.sende("STARTTLS"); _ = try await antwort(220); l.verschluessele(); try await l.sende("EHLO mac.local"); kann = try await antwort(250)
    }
    if kann.contains(where: { treffer($0, "^250[ -]AUTH\\b.*\\bPLAIN\\b") != nil }) { try await l.sende("AUTH PLAIN " + Data("\0\(k.anmeldename)\0\(passwort)".utf8).base64EncodedString()); _ = try await antwort(235) }
    else { try await l.sende("AUTH LOGIN"); _ = try await antwort(334); try await l.sende(Data(k.anmeldename.utf8).base64EncodedString()); _ = try await antwort(334); try await l.sende(Data(passwort.utf8).base64EncodedString()); _ = try await antwort(235) }
    guard let mail else { try await l.sende("QUIT"); return } // nur Anmeldung prüfen
    try await l.sende("MAIL FROM:<\(k.adresse)>"); _ = try await antwort(250)
    for a in an { try await l.sende("RCPT TO:<\(a)>"); _ = try await antwort(250, 251) }
    try await l.sende("DATA"); _ = try await antwort(354)
    // unsere Mails bestehen aus kurzen Zeilen; ein Punkt am Zeilenanfang wird verdoppelt
    let text = String(decoding: mail, as: UTF8.self).components(separatedBy: "\r\n").map { $0.hasPrefix(".") ? "." + $0 : $0 }.joined(separator: "\r\n")
    try await l.sende(Data((text.hasSuffix("\r\n") ? text : text + "\r\n").utf8)); try await l.sende("."); _ = try await antwort(250); try? await l.sende("QUIT")
  } catch let e as MailFehler { throw e } catch { throw MailFehler("Keine Verbindung zum Mailserver: " + error.localizedDescription) }
}
