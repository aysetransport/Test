import Foundation

// E-Mails lesen und schreiben (RFC 5322, MIME). Was sich nicht entziffern lässt, erscheint als Text statt zu fehlen.

public struct MailAnhang: Sendable { public let name: String, typ: String, cid: String, inline: Bool, daten: Data
  public init(name: String, typ: String, cid: String = "", inline: Bool = false, daten: Data) { self.name = name; self.typ = typ; self.cid = cid; self.inline = inline; self.daten = daten } }
public struct MailInhalt: Sendable {
  public var messageId = "", betreff = "", von = "", vonName = "", an = "", cc = "", antwortAn = "", datum: Date?, bezug: [String] = [], text = "", html = "", anhaenge: [MailAnhang] = []
  /// Adresse für die Lesebestätigung, Abmeldelink oder -adresse eines Newsletters, automatisch erzeugt (darauf nie automatisch antworten)
  public var lesebestaetigung = "", abmelden = "", automatisch = false, wichtig = false, einladung = ""
}
public struct MailEntwurf: Sendable {
  public var an = "", cc = "", bcc = "", betreff = "", text = "", html = "", antwortAuf = "", bezug: [String] = [], anhaenge: [MailAnhang] = []
  /// Lesebestätigung anfordern; automatische Antwort kennzeichnen, damit keine Antwortschleife entsteht
  public var lesebestaetigung = false, automatisch = false, wichtig = false
  public init() {}
}
func ohneKlammern(_ s: String) -> String { s.trimmingCharacters(in: CharacterSet(charactersIn: "<> \t\r\n")) }
/// Adressen aus „Name <a@b.de>, c@d.de“.
public func mailAdressen(_ s: String) -> [String] { alleTreffer(s, "[A-Z0-9._%+'\\-]+@[A-Z0-9\\-]+(\\.[A-Z0-9\\-]+)+").map { $0[0].lowercased() } }

private func alsText(_ d: Data, _ zeichensatz: String) -> String {
  let e = CFStringConvertIANACharSetNameToEncoding((zeichensatz.isEmpty ? "utf-8" : zeichensatz) as CFString)
  if e != kCFStringEncodingInvalidId, let s = String(data: d, encoding: String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(e))) { return s }
  return String(data: d, encoding: .utf8) ?? String(data: d, encoding: .windowsCP1252) ?? String(decoding: d, as: UTF8.self)
}
private func quotedPrintable(_ d: Data, kopf: Bool = false) -> Data {
  var r = Data(capacity: d.count); let b = [UInt8](d); var i = 0
  func hex(_ c: UInt8) -> UInt8? { switch c { case 48...57: c - 48; case 65...70: c - 55; case 97...102: c - 87; default: nil } }
  while i < b.count {
    if b[i] == 61 { // =
      if i + 2 < b.count, let h = hex(b[i + 1]), let l = hex(b[i + 2]) { r.append(h << 4 | l); i += 3; continue }
      if i + 1 < b.count, b[i + 1] == 10 { i += 2; continue }
      if i + 2 < b.count, b[i + 1] == 13, b[i + 2] == 10 { i += 3; continue }
      if i + 1 == b.count { break }
    }
    r.append(kopf && b[i] == 95 ? 32 : b[i]); i += 1
  }
  return r
}
/// „=?utf-8?B?…?=“ in Kopfzeilen auflösen.
func kopfText(_ s: String) -> String {
  guard s.contains("=?"), let r = try? NSRegularExpression(pattern: "=\\?([^?*]+)(?:\\*[^?]*)?\\?([bBqQ])\\?([^?]*)\\?=") else { return s }
  let n = s as NSString; var aus = "", ende = 0, offen = Data(), satz = "" // benachbarte Teile desselben Zeichensatzes erst verbinden: ein Umlaut kann geteilt sein
  func leere() { if !offen.isEmpty { aus += alsText(offen, satz); offen = Data() } }
  for m in r.matches(in: s, range: NSRange(location: 0, length: n.length)) {
    let zwischen = n.substring(with: NSRange(location: ende, length: m.range.location - ende)), z = n.substring(with: m.range(at: 1)).lowercased()
    if !(ende > 0 && zwischen.allSatisfy(\.isWhitespace)) { leere(); aus += zwischen }
    if z != satz { leere(); satz = z }
    let t = Data(n.substring(with: m.range(at: 3)).utf8)
    offen.append(n.substring(with: m.range(at: 2)).lowercased() == "b" ? Data(base64Encoded: t, options: .ignoreUnknownCharacters) ?? t : quotedPrintable(t, kopf: true)); ende = m.range.location + m.range.length
  }
  leere(); return aus + n.substring(from: ende)
}
private struct Kopf {
  var felder: [String: String] = [:]
  init(_ d: Data) {
    var letztes = ""
    for z in (String(data: d, encoding: .utf8) ?? String(data: d, encoding: .windowsCP1252) ?? "").replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
      if let c = z.first, c == " " || c == "\t" { if !letztes.isEmpty { felder[letztes]! += " " + z.trimmingCharacters(in: .whitespaces) }; continue }
      guard let i = z.firstIndex(of: ":") else { continue }
      let k = z[..<i].lowercased(), w = z[z.index(after: i)...].trimmingCharacters(in: .whitespaces)
      letztes = k; felder[k] = felder[k].map { k == "references" ? $0 + " " + w : $0 } ?? w
    }
  }
  subscript(_ k: String) -> String { felder[k] ?? "" }
  /// Parameter wie boundary=… oder filename*=utf-8''…
  func wert(_ k: String, _ p: String) -> String {
    let s = self[k]
    if let m = treffer(s, ";\\s*\(p)\\*(?:0\\*)?\\s*=\\s*\"?([^'\";]*)'[^']*'([^\";]*)") {
      let rest = alleTreffer(s, ";\\s*\(p)\\*[1-9]\\d*\\*?\\s*=\\s*\"?([^\";]*)").map { $0[1] }.joined()
      return (m[2] + rest).removingPercentEncoding ?? alsText(quotedPrintable(Data((m[2] + rest).replacingOccurrences(of: "%", with: "=").utf8)), m[1])
    }
    if let m = treffer(s, ";\\s*\(p)\\s*=\\s*\"((?:[^\"\\\\]|\\\\.)*)\"") ?? treffer(s, ";\\s*\(p)\\s*=\\s*([^;\\s]+)") { return kopfText(m[1].replacingOccurrences(of: "\\\"", with: "\"")) }
    return alleTreffer(s, ";\\s*\(p)\\*\\d+\\s*=\\s*\"?([^\";]*)").map { $0[1] }.joined()
  }
}
private func teile(_ d: Data) -> (kopf: Kopf, rumpf: Data) {
  let a = d.range(of: Data("\r\n\r\n".utf8)), b = d.range(of: Data("\n\n".utf8))
  guard let r = [a, b].compactMap({ $0 }).min(by: { $0.lowerBound < $1.lowerBound }) else { return (Kopf(d), Data()) }
  return (Kopf(d[..<r.lowerBound]), Data(d[r.upperBound...]))
}
public func htmlAlsText(_ h: String) -> String {
  var t = h
  for (m, e) in [("<(script|style|head)[^>]*>[\\s\\S]*?</\\1>", ""), ("\\s*\\n\\s*", " "), ("<br\\s*/?>|</p>|</div>|</tr>|</li>|</h\\d>", "\n"), ("<[^>]+>", "")] { t = t.replacingOccurrences(of: m, with: e, options: [.regularExpression, .caseInsensitive]) }
  for (a, b) in ["&nbsp;": " ", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&auml;": "ä", "&ouml;": "ö", "&uuml;": "ü", "&Auml;": "Ä", "&Ouml;": "Ö", "&Uuml;": "Ü", "&szlig;": "ß", "&euro;": "€"] { t = t.replacingOccurrences(of: a, with: b) }
  t = t.replacingOccurrences(of: "&amp;", with: "&")
  return t.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n").replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
}

public func mailLesen(_ roh: Data) -> MailInhalt {
  var m = MailInhalt(), texte: [String] = [], htmls: [String] = []
  func lies(_ d: Data, _ tiefe: Int) {
    let (k, rumpf) = teile(d), typ = (k["content-type"].components(separatedBy: ";")[0]).trimmingCharacters(in: .whitespaces).lowercased()
    if typ.hasPrefix("multipart/"), tiefe < 20 {
      let grenze = Data(("--" + k.wert("content-type", "boundary")).utf8); guard grenze.count > 2 else { return }
      var ab = rumpf.range(of: grenze)?.upperBound
      while let a = ab, a < rumpf.endIndex {
        if rumpf[a...].starts(with: Data("--".utf8)) { break }
        let naechste = rumpf.range(of: grenze, in: a..<rumpf.endIndex), stueck = rumpf[a..<(naechste?.lowerBound ?? rumpf.endIndex)]
        let start = stueck.firstIndex(of: 10).map { $0 + 1 } ?? stueck.startIndex; var ende = stueck.endIndex // Zeilenumbruch vor der Grenze gehört zur Grenze
        if ende > start, stueck[ende - 1] == 10 { ende -= 1; if ende > start, stueck[ende - 1] == 13 { ende -= 1 } }
        lies(Data(stueck[start..<max(start, ende)]), tiefe + 1); ab = naechste?.upperBound
      }
      return
    }
    let daten: Data
    switch k["content-transfer-encoding"].lowercased() { case "base64": daten = Data(base64Encoded: rumpf, options: .ignoreUnknownCharacters) ?? rumpf; case "quoted-printable": daten = quotedPrintable(rumpf); default: daten = rumpf }
    let art = k["content-disposition"].lowercased(), cid = ohneKlammern(k["content-id"]); var name = k.wert("content-disposition", "filename"); if name.isEmpty { name = k.wert("content-type", "name") }
    if !art.hasPrefix("attachment"), name.isEmpty, typ.isEmpty || typ.hasPrefix("text/") {
      let t = alsText(daten, k.wert("content-type", "charset")); if typ == "text/html" { htmls.append(t) } else if typ == "text/calendar" { m.einladung = t } else { texte.append(t) }; return
    }
    if m.einladung.isEmpty, typ == "text/calendar" || name.lowercased().hasSuffix(".ics") { m.einladung = alsText(daten, k.wert("content-type", "charset")) }
    if name.isEmpty { name = typ == "message/rfc822" ? "Weitergeleitete Mail.eml" : cid.isEmpty ? "Anhang" : "Bild" }
    m.anhaenge.append(MailAnhang(name: name.components(separatedBy: CharacterSet(charactersIn: "/\\:")).last ?? "Anhang", typ: typ.isEmpty ? "application/octet-stream" : typ, cid: cid, inline: art.hasPrefix("inline") && !cid.isEmpty, daten: daten))
  }
  lies(roh, 0)
  let k = teile(roh).kopf, von = kopfText(k["from"])
  m.messageId = ohneKlammern(k["message-id"]); m.betreff = kopfText(k["subject"]); m.von = mailAdressen(k["from"]).last ?? ""
  m.vonName = (von.components(separatedBy: "<").first ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "\" \t")); if m.vonName.contains("@") { m.vonName = "" }
  m.an = kopfText(k["to"]); m.cc = kopfText(k["cc"]); m.antwortAn = kopfText(k["reply-to"])
  m.lesebestaetigung = mailAdressen(k["disposition-notification-to"]).first ?? ""; m.wichtig = k["importance"].lowercased() == "high" || k["x-priority"].hasPrefix("1")
  let ab = alleTreffer(k["list-unsubscribe"], "<([^>\\s]+)>").map { $0[1] }; m.abmelden = ab.first { $0.hasPrefix("https://") } ?? ab.first { $0.hasPrefix("mailto:") } ?? ""
  m.automatisch = !["", "no"].contains(k["auto-submitted"].lowercased()) || ["bulk", "junk", "list", "auto_reply"].contains(k["precedence"].lowercased()) || !k["list-id"].isEmpty
  m.bezug = alleTreffer(k["in-reply-to"] + " " + k["references"], "<([^>\\s]+)>").map { $0[1] }
  let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); let datum = k["date"].replacingOccurrences(of: "\\s*\\(.*\\)", with: "", options: .regularExpression)
  for muster in ["EEE, d MMM yyyy HH:mm:ss Z", "d MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm:ss zzz", "EEE, d MMM yyyy HH:mm Z"] where m.datum == nil { f.dateFormat = muster; m.datum = f.date(from: datum) }
  m.html = htmls.joined(separator: "<hr>"); m.text = (texte.isEmpty ? htmlAlsText(m.html) : texte.joined(separator: "\n\n")).replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\u{a0}", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
  return m
}

private func einzeilig(_ s: String) -> String { s.components(separatedBy: .newlines).joined(separator: " ") }
private func kopfKodiert(_ s: String) -> String {
  let s = einzeilig(s); if s.utf8.allSatisfy({ $0 >= 32 && $0 < 127 }), !s.contains("=?") { return s }
  var stuecke: [String] = [""]; for c in s { if stuecke.last!.utf8.count + String(c).utf8.count > 42 { stuecke.append("") }; stuecke[stuecke.count - 1].append(c) }
  return stuecke.map { "=?utf-8?B?\(Data($0.utf8).base64EncodedString())?=" }.joined(separator: "\r\n ")
}
/// Fertige Mail zum Versenden. Bcc steht nur in der eigenen Ablage.
func mailBauen(_ e: MailEntwurf, von: String, name: String, messageId: String, datum: Date = Date(), mitBcc: Bool = false) -> Data {
  let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "EEE, d MMM yyyy HH:mm:ss Z"
  let b64 = { (d: Data) in d.base64EncodedString(options: [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed]) }, grenze = "=_" + UUID().uuidString
  var k = ["From: " + (name.isEmpty ? "" : (name.utf8.allSatisfy { $0 >= 32 && $0 < 127 } ? "\"" + name.replacingOccurrences(of: "\"", with: "") + "\"" : kopfKodiert(name)) + " ") + "<\(von)>", "To: " + mailAdressen(e.an).joined(separator: ", ")]
  if !mailAdressen(e.cc).isEmpty { k.append("Cc: " + mailAdressen(e.cc).joined(separator: ", ")) }
  if mitBcc, !mailAdressen(e.bcc).isEmpty { k.append("Bcc: " + mailAdressen(e.bcc).joined(separator: ", ")) }
  k += ["Subject: " + kopfKodiert(e.betreff), "Date: " + f.string(from: datum), "Message-ID: <\(messageId)>", "MIME-Version: 1.0"]
  let bezug = (e.bezug + [e.antwortAuf]).map { ohneKlammern(einzeilig($0)) }.filter { !$0.isEmpty }
  if !e.antwortAuf.isEmpty { k.append("In-Reply-To: <\(ohneKlammern(einzeilig(e.antwortAuf)))>") }
  if !bezug.isEmpty { var schon: Set<String> = []; k.append("References: " + bezug.filter { schon.insert($0).inserted }.map { "<\($0)>" }.joined(separator: "\r\n ")) }
  if e.lesebestaetigung { k.append("Disposition-Notification-To: <\(von)>") }; if e.wichtig { k += ["Importance: high", "X-Priority: 1"] }; if e.automatisch { k += ["Auto-Submitted: auto-replied", "X-Auto-Response-Suppress: All", "Precedence: auto_reply"] }
  let text = "Content-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: base64\r\n\r\n" + b64(Data(e.text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n", with: "\r\n").utf8)) + "\r\n"
  let teil = grenze + "a", koerper = e.html.isEmpty ? text : "Content-Type: multipart/alternative; boundary=\"\(teil)\"\r\n\r\n--\(teil)\r\n" + text + "--\(teil)\r\nContent-Type: text/html; charset=utf-8\r\nContent-Transfer-Encoding: base64\r\n\r\n" + b64(Data(e.html.utf8)) + "\r\n--\(teil)--\r\n"
  if e.anhaenge.isEmpty { return Data((k.joined(separator: "\r\n") + "\r\n" + koerper).utf8) }
  var r = k.joined(separator: "\r\n") + "\r\nContent-Type: multipart/mixed; boundary=\"\(grenze)\"\r\n\r\n--\(grenze)\r\n" + koerper
  for a in e.anhaenge {
    let n = einzeilig(a.name).addingPercentEncoding(withAllowedCharacters: .alphanumerics.intersection(CharacterSet(charactersIn: Unicode.Scalar(0)..<Unicode.Scalar(128))).union(CharacterSet(charactersIn: ".-_"))) ?? "Anhang"
    r += "--\(grenze)\r\nContent-Type: \(einzeilig(a.typ))\r\nContent-Transfer-Encoding: base64\r\nContent-Disposition: attachment; filename*=utf-8''\(n)\r\n\r\n" + b64(a.daten) + "\r\n"
  }
  return Data((r + "--\(grenze)--\r\n").utf8)
}
