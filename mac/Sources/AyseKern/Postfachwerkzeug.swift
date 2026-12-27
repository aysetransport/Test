import Foundation

// Postfach-Werkzeuge: Ordner, Regeln, QuickSteps, Kategorien, Zurückstellen, später Senden, Entwürfe, Abwesenheit, Einladungen

public struct MailKategorie: Codable, Identifiable, Equatable, Sendable { public var id = UUID().uuidString, name: String, farbe: String; public init(name: String, farbe: String) { self.name = name; self.farbe = farbe } }
/// Was eine Regel oder ein QuickStep mit einer Mail macht. `ordner` ist ein Pfad oder „@ARCHIVE“, „@JUNK“.
public struct MailAktion: Codable, Equatable, Sendable { public var ordner = "", kategorie = "", firmaId = "", weiterleiten = "", markieren = false, gelesen = false, anheften = false, loeschen = false, fokus: String?; public init() {} }
public struct MailRegel: Codable, Identifiable, Equatable, Sendable {
  public var id = UUID().uuidString, name = "", an = true, von = "", empfaenger = "", betreff = "", text = "", anhang = false, wichtig = false, dann = MailAktion(), stopp = true
  public init() {}
  /// Mehrere Wörter mit Komma: eins davon genügt. Ohne Bedingung passt die Regel nie.
  func passt(_ m: Mail, wichtig w: Bool) -> Bool {
    let eins = { (wo: String, was: String) in was.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.contains { !$0.isEmpty && wo.localizedCaseInsensitiveContains($0) } }
    guard ![von, empfaenger, betreff, text].allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) || anhang || wichtig else { return false }
    return (von.isEmpty || eins(m.von + " " + m.vonName, von)) && (empfaenger.isEmpty || eins(m.an + " " + m.cc, empfaenger)) && (betreff.isEmpty || eins(m.betreff, betreff)) && (text.isEmpty || eins(m.betreff + "\n" + m.text, text)) && (!anhang || !m.anhaenge.isEmpty) && (!wichtig || w)
  }
}
public struct QuickStep: Codable, Identifiable, Equatable, Sendable { public var id = UUID().uuidString, name = "", tut = MailAktion(); public init() {} }
public struct Baustein: Codable, Identifiable, Equatable, Sendable { public var id = UUID().uuidString, titel: String, text: String; public init(titel: String = "", text: String = "") { self.titel = titel; self.text = text } }
/// Weitere Signatur; `html` nur, wenn sie formatiert ist.
public struct MailSignatur: Codable, Identifiable, Equatable, Sendable { public var id = UUID().uuidString, name = "", text = "", html = ""; public init() {} }
public struct Abwesenheitsantwort: Codable, Equatable, Sendable { public var an = false, von = "", bis = "", text = "", nurKontakte = false; var gesendet: [String: String] = [:]; public init() {} }
struct Merkmal: Codable, Equatable { var kategorien: [String] = [], angeheftet = false, zurueckBis = "", bestaetigt = false, einladung = "", fokus: String? }
/// Geplante Mail; `daten` sind Anhänge als Base64 über Codable.
public struct Geplant: Codable, Identifiable, Sendable {
  struct Datei: Codable { let name: String, typ: String, daten: Data }
  public let id: String, konto: String, an: String, betreff: String; public internal(set) var am: Date, fehler = ""
  let cc: String, bcc: String, text: String, antwortAuf: String, bezug: [String], dateien: [Datei], zu: Zuordnung, lesebestaetigung: Bool, wichtig: Bool; var html: String?
}
struct Extra: Codable { var regeln: [MailRegel] = [], schritte: [QuickStep] = [], kategorien: [MailKategorie] = [], bausteine: [Baustein] = [], abwesend = Abwesenheitsantwort(), merkmale: [String: Merkmal] = [:], geplant: [Geplant] = []; var signaturen: [MailSignatur]?, fokusAbsender: [String: String]? }

public struct Einladung: Equatable, Sendable {
  public let methode: String, titel: String, ort: String, beschreibung: String, organisator: String, uid: String, wann: String, tag: String; let start: String
  public init?(_ ics: String) {
    var f: [String: String] = [:], drin = false, m = "", roh = ""
    for z in ics.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n[ \t]", with: "", options: .regularExpression).components(separatedBy: "\n") {
      if z.uppercased().hasPrefix("METHOD:") { m = z.dropFirst(7).trimmingCharacters(in: .whitespaces).uppercased() }
      if z == "BEGIN:VEVENT" { drin = true } else if z == "END:VEVENT" { break } else if drin, let i = z.firstIndex(of: ":") { let k = z[..<i].split(separator: ";")[0].uppercased(); if f[k] == nil { f[k] = String(z[z.index(after: i)...]); if k == "DTSTART" { roh = z } } }
    }
    let klar = { (k: String) in (f[k] ?? "").replacingOccurrences(of: "\\n", with: "\n", options: .caseInsensitive).replacingOccurrences(of: "\\\\([,;\\\\])", with: "$1", options: .regularExpression) }
    let zeit = { (s: String) -> (tag: String, uhr: String)? in
      guard let t = treffer(s, "^(\\d{4})(\\d{2})(\\d{2})(?:T(\\d{2})(\\d{2})\\d{2}(Z)?)?") else { return nil }; let tag = "\(t[1])-\(t[2])-\(t[3])"; guard !t[4].isEmpty else { return (tag, "") }
      if !t[6].isEmpty, let d = alsZeitpunkt("\(tag)T\(t[4]):\(t[5]):00Z") { return (isoTag(d), uhrzeit(d)) }; return (tag, "\(t[4]):\(t[5])")
    }
    guard let a = zeit(f["DTSTART"] ?? "") else { return nil }; let b = zeit(f["DTEND"] ?? "")
    (methode, titel, ort, beschreibung, uid, start, tag) = (m, klar("SUMMARY"), klar("LOCATION"), klar("DESCRIPTION"), f["UID"] ?? "", roh, a.tag)
    organisator = mailAdressen(f["ORGANIZER"] ?? "").first ?? ""; wann = datumMitTag(a.tag) + (a.uhr.isEmpty ? "" : ", \(a.uhr)" + (b.map { $0.tag == a.tag && !$0.uhr.isEmpty ? "–\($0.uhr)" : "" } ?? ""))
  }
}

@MainActor public extension Postfach {
  internal var extra: Extra { get { a.extra ?? Extra() } set { a.extra = newValue; sichere() } }
  var regeln: [MailRegel] { get { extra.regeln } set { extra.regeln = newValue } }
  var schritte: [QuickStep] { get { extra.schritte } set { extra.schritte = newValue } }
  var kategorien: [MailKategorie] { get { let k = extra.kategorien; return k.isEmpty ? [("Wichtig", "rot"), ("Rechnung", "gruen"), ("Schaden", "gelb"), ("Kunde", "blau")].map { n, f in var k = MailKategorie(name: n, farbe: f); k.id = n; return k } : k } set { extra.kategorien = newValue } }
  var bausteine: [Baustein] {
    get { let b = extra.bausteine; return b.isEmpty ? [("Danke, erhalten", "vielen Dank, ist bei uns angekommen. Wir kümmern uns darum."), ("Rückmeldung folgt", "vielen Dank für Ihre Nachricht. Wir prüfen das und melden uns in Kürze."), ("Termin passt", "der Termin passt, vielen Dank."), ("Unterlagen fehlen", "bitte senden Sie uns noch die fehlenden Unterlagen zu."), ("Erledigt", "das ist erledigt.")].map { t, x in var b = Baustein(titel: t, text: x); b.id = t; return b } : b }
    set { extra.bausteine = newValue }
  }
  var signaturen: [MailSignatur] { get { extra.signaturen ?? [] } set { extra.signaturen = newValue } }
  var abwesend: Abwesenheitsantwort { get { extra.abwesend } set { extra.abwesend = newValue } }
  var geplant: [Geplant] { extra.geplant.sorted { $0.am < $1.am } }

  // MARK: Merkmale je Mail (bleiben beim Verschieben, nur auf diesem Mac)

  private func merkmal(_ m: Mail, _ wie: (inout Merkmal) -> Void) { var x = extra.merkmale[m.messageId] ?? Merkmal(); wie(&x); extra.merkmale[m.messageId] = x == Merkmal() ? nil : x }
  func kategorien(_ m: Mail) -> [MailKategorie] { let l = extra.merkmale[m.messageId]?.kategorien ?? []; return l.isEmpty ? [] : kategorien.filter { l.contains($0.id) } }
  func setzeKategorie(_ m: Mail, _ id: String, _ an: Bool) { if extra.kategorien.isEmpty { kategorien = kategorien }; merkmal(m) { $0.kategorien.removeAll { $0 == id }; if an { $0.kategorien.append(id) } } }
  func istAngeheftet(_ m: Mail) -> Bool { extra.merkmale[m.messageId]?.angeheftet ?? false }
  func hefte(_ m: Mail, _ an: Bool) { merkmal(m) { $0.angeheftet = an } }
  /// Zurückgestellt bis zu diesem Tag, sonst "".
  func zurueckBis(_ m: Mail) -> String { let t = extra.merkmale[m.messageId]?.zurueckBis ?? ""; return t > heute() ? t : "" }
  func stelleZurueck(_ m: Mail, bis: String) { merkmal(m) { $0.zurueckBis = bis } }
  func bestaetigt(_ m: Mail) -> Bool { extra.merkmale[m.messageId]?.bestaetigt ?? false }
  func einladungsantwort(_ m: Mail) -> String { extra.merkmale[m.messageId]?.einladung ?? "" }
  /// Angeheftete zuerst, Zurückgestellte weg.
  func liste(_ konto: String, _ pfad: String, suche: String = "", kategorie: String = "", nur: String = "", fokus: String = "") -> [Mail] {
    let x = extra.merkmale, z = heute(), b = fokus.isEmpty ? [] : bekannteAdressen()
    let l = mails(konto, pfad, suche: suche).filter { m in
      let k = x[m.messageId]; if nur == "zurueck" { return (k?.zurueckBis ?? "") > z }; if suche.isEmpty, (k?.zurueckBis ?? "") > z { return false }
      if !fokus.isEmpty, self.fokus(m, b) != fokus { return false }
      return (kategorie.isEmpty || k?.kategorien.contains(kategorie) == true) && (nur != "ungelesen" || !m.gelesen) && (nur != "markiert" || m.markiert) && (nur != "anhang" || !m.anhaenge.isEmpty)
    }
    return l.filter { x[$0.messageId]?.angeheftet == true } + l.filter { x[$0.messageId]?.angeheftet != true }
  }

  // MARK: Unterhaltungen, Relevant und Sonstige

  /// Thema einer Unterhaltung: Betreff ohne Re:/AW:/WG: und ohne Fallnummer.
  func thema(_ m: Mail) -> String {
    if let f = faeden[m.betreff] { return f }
    let f = normal(m.betreff.replacingOccurrences(of: "\\[Fall \\d{4}-\\d+\\]", with: "", options: .regularExpression).replacingOccurrences(of: "^\\s*((re|aw|wg|fw|fwd|antw|wtr)\\s*(\\[\\d+\\])?\\s*:\\s*)+", with: "", options: [.regularExpression, .caseInsensitive])); faeden[m.betreff] = f; return f
  }
  private var ohnePapierkorb: [Mail] { let weg = Set(a.konten.compactMap { k in spezial(k.art, "TRASH").map { k.art + "|" + $0 } }); return a.mails.values.filter { !weg.contains($0.konto + "|" + $0.ordner) } }
  /// Je Unterhaltung nur die oberste Mail der Liste; ohne Betreff bleibt jede Mail für sich.
  func unterhaltungen(_ l: [Mail]) -> [(m: Mail, anzahl: Int, ungelesen: Bool)] {
    var alle: [String: Int] = [:], wo: [String: Int] = [:], r: [(m: Mail, anzahl: Int, ungelesen: Bool)] = []; for m in ohnePapierkorb { alle[thema(m), default: 0] += 1 }
    for m in l { let f = thema(m); if !f.isEmpty, let i = wo[f] { if !m.gelesen { r[i].ungelesen = true }; continue }; if !f.isEmpty { wo[f] = r.count }; r.append((m, f.isEmpty ? 1 : max(1, alle[f] ?? 1), !m.gelesen)) }
    return r
  }
  /// Die übrigen Mails der Unterhaltung aus allen Ordnern, neueste zuerst.
  func unterhaltung(_ m: Mail) -> [Mail] { let f = thema(m); return f.isEmpty ? [] : ohnePapierkorb.filter { $0.id != m.id && $0.messageId != m.messageId && thema($0) == f }.sorted { $0.zeitpunkt > $1.zeitpunkt } }
  /// Kontakte, Firmen, Personal und alle, denen schon geschrieben wurde.
  internal func bekannteAdressen() -> Set<String> {
    // shortcut: neu gerechnet nur, wenn sich eine Anzahl ändert; eine geänderte Adresse zählt erst danach
    let s = [a.mails.count] + ["ansprechpartner", "auftraggeber", "mitarbeiter"].map { stand.alle($0).count }; if s == bekannte.stand { return bekannte.adressen }
    bekannte = (s, Set(["ansprechpartner", "auftraggeber", "mitarbeiter"].flatMap { stand.alle($0) }.map { $0.text("email").trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty } + a.mails.values.filter { !$0.eingehend }.flatMap { mailAdressen($0.an) })); return bekannte.adressen
  }
  /// „RELEVANT“ oder „SONSTIGE“: eigene Wahl zuerst, dann bekannte Absender, dann Newsletter und Automaten.
  func fokus(_ m: Mail) -> String { fokus(m, bekannteAdressen()) }
  internal func fokus(_ m: Mail, _ bekannt: Set<String>) -> String {
    if let f = a.extra?.merkmale[m.messageId]?.fokus ?? a.extra?.fokusAbsender?[m.von] { return f }
    let z = zuordnung(m); if !z.fallId.isEmpty || !z.firmaId.isEmpty || bekannt.contains(m.von) { return "RELEVANT" }
    return m.newsletter == true || treffer(m.von, "^(no-?reply|donotreply|newsletter|news|info|marketing|mailer-daemon|notification|benachrichtigung|service)@") != nil ? "SONSTIGE" : "RELEVANT"
  }
  /// Alle Mails dieses Absenders künftig hier zeigen.
  func setzeFokus(_ m: Mail, _ f: String) { var x = extra; x.fokusAbsender = (x.fokusAbsender ?? [:]).merging([m.von: f]) { $1 }; for y in a.mails.values where y.von == m.von { x.merkmale[y.messageId]?.fokus = nil }; extra = x }
  func spezial(_ konto: String, _ art: String) -> String? { ordner(konto).first { $0.spezial == art }?.pfad }

  // MARK: Ordner auf dem Server

  private func ordnerArbeit(_ konto: String, _ arbeit: @escaping (Imap) async throws -> Void) async -> Bool {
    guard let k = a.konten.first(where: { $0.art == konto }) else { return false }
    do { let l = try await Imap.mit(k, passwort(k)) { i in try await arbeit(i); return try await i.ordner() }; merkeOrdner(konto, l); sichere(); return true } catch { fehler = error.localizedDescription; return false }
  }
  func legeOrdnerAn(_ konto: String, _ name: String, in oben: String = "") async -> Bool {
    await ordnerArbeit(konto) { i in let t = try await i.trenner(); guard !name.contains(t) else { throw MailFehler("Der Name darf kein „\(t)“ enthalten") }; try await i.legeOrdnerAn((oben.isEmpty ? "" : oben + t) + nachUtf7(name)) }
  }
  func benenneOrdner(_ konto: String, _ o: MailOrdner, _ name: String) async -> Bool {
    let ok = await ordnerArbeit(konto) { i in
      let t = try await i.trenner(); guard !name.contains(t) else { throw MailFehler("Der Name darf kein „\(t)“ enthalten") }
      let teile = o.pfad.components(separatedBy: t).dropLast(); try await i.benenneOrdner(o.pfad, (teile + [nachUtf7(name)]).joined(separator: t))
    }
    if ok { for m in a.mails.values where m.konto == konto && m.ordner == o.pfad { entferneLokal(m) }; sichere() }; return ok
  }
  func loescheOrdner(_ konto: String, _ o: MailOrdner) async -> Bool {
    let ok = await ordnerArbeit(konto) { try await $0.loescheOrdner(o.pfad) }; if ok { for m in a.mails.values where m.konto == konto && m.ordner == o.pfad { entferneLokal(m) }; sichere() }; return ok
  }
  /// Papierkorb oder Spam endgültig leeren.
  func leereOrdner(_ konto: String, _ o: MailOrdner) async -> Bool {
    guard ["TRASH", "JUNK"].contains(o.spezial) else { return false }
    let ok = await ordnerArbeit(konto) { i in _ = try await i.oeffne(o.pfad); try await i.leere() }; if ok { for m in a.mails.values where m.konto == konto && m.ordner == o.pfad { entferneLokal(m) }; sichere() }; return ok
  }
  /// Im Ordner auf dem Server suchen und Treffer laden, die hier fehlen. @return Anzahl
  func sucheServer(_ konto: String, _ pfad: String, _ s: String) async -> Int {
    guard let k = a.konten.first(where: { $0.art == konto }) else { return 0 }; let typ = ordner(konto).first { $0.pfad == pfad }?.spezial ?? ""
    do {
      return try await Imap.mit(k, passwort(k)) { i in
        let v = try await i.oeffne(pfad); var n = 0
        for uid in try await i.suche(s).sorted(by: >).prefix(100) where self.a.mails["\(konto)|\(pfad)|\(uid)"] == nil { let (m, _) = try await self.hole(i, k, pfad, uid, i.flaggen(uid), gueltig: v, typ: typ); self.gesucht.insert(m.id); n += 1 }
        self.sichere(); return n
      }
    } catch { fehler = error.localizedDescription; return 0 }
  }

  // MARK: Regeln, QuickSteps, Abwesenheit

  func fuehreAus(_ t: MailAktion, _ m: Mail) async {
    if !t.kategorie.isEmpty { setzeKategorie(m, t.kategorie, true) }; if t.anheften { hefte(m, true) }; if let f = t.fokus { merkmal(m) { $0.fokus = f } }
    if stand.firma(t.firmaId) != nil, zuordnung(m).fallId.isEmpty { ordneZu(m, firma: t.firmaId) }
    if t.markieren || t.gelesen { await setze(m, gelesen: t.gelesen ? true : nil, markiert: t.markieren ? true : nil) }
    if !mailAdressen(t.weiterleiten).isEmpty { do { try await sende(weiterleitung(m, an: t.weiterleiten), konto: m.konto) } catch { fehler = error.localizedDescription } }
    if t.loeschen { await loesche(m) } else if !t.ordner.isEmpty, let p = t.ordner.hasPrefix("@") ? spezial(m.konto, String(t.ordner.dropFirst())) : t.ordner, p != m.ordner { await verschiebe(m, nach: p) }
  }
  func weiterleitung(_ m: Mail, an: String = "") -> MailEntwurf {
    var e = MailEntwurf(); e.an = an; e.betreff = "Fwd: " + m.betreff; e.text = "\n\n\(signatur(m.konto))\n\n---------- Weitergeleitet ----------\nVon: \(m.von)\nAm: \(zeitText(m.zeitpunkt))\nBetreff: \(m.betreff)\n\n\(m.text)"; e.anhaenge = inhalt(m)?.anhaenge.filter { !$0.inline } ?? []; return e
  }
  /// Was mit einer neuen Mail im Posteingang geschieht: Nachfassen erledigen, Abwesenheitsantwort, Regeln.
  internal func verarbeite(_ m: Mail, _ x: MailInhalt) async {
    for var t in stand.aufgaben(erledigt: false) where t.text("bezugArt") == "mail" && t.text("bezugId") == m.von { t.setze("text", zeile([t.text("text"), "Antwort eingegangen am \(zeitText(m.zeitpunkt))."], "\n")); stand.erledige(t, true) }
    if let an = abwesendAn(m, x) { var e = MailEntwurf(); e.an = an; e.betreff = "Automatische Antwort: " + m.betreff; e.text = abwesend.text; e.antwortAuf = m.messageId; e.automatisch = true; do { try await sende(e, konto: m.konto); extra.abwesend.gesendet[an] = jetztIso() } catch { fehler = error.localizedDescription } }
    for r in regeln where r.an && r.passt(m, wichtig: x.wichtig) { await fuehreAus(r.dann, m); if r.stopp || a.mails[m.id] == nil { break } }
  }
  /// An wen die Abwesenheitsantwort geht: jede Adresse einmal je Abwesenheit, nie an Newsletter und Automaten.
  internal func abwesendAn(_ m: Mail, _ x: MailInhalt) -> String? {
    let b = abwesend, an = mailAdressen(m.antwortAn).first ?? m.von, h = heute()
    guard b.an, !b.text.isEmpty, b.von.isEmpty || h >= b.von, b.bis.isEmpty || h <= b.bis, !an.isEmpty, !x.automatisch, x.abmelden.isEmpty, !a.konten.contains(where: { $0.adresse.lowercased() == an }) else { return nil }
    guard treffer(an, "^(no-?reply|donotreply|mailer-daemon|postmaster|bounce)") == nil, !b.nurKontakte || stand.firmaZurMail(an) != nil || !zuordnung(m).fallId.isEmpty else { return nil }
    if let z = b.gesendet[an], z.prefix(10) >= (b.von.isEmpty ? plusTage(h, -7) : b.von) { return nil }; return an
  }
  /// Regel auf den ganzen Posteingang anwenden. @return Anzahl
  func wendeAn(_ r: MailRegel) async -> Int {
    var n = 0; for k in a.konten { guard let p = spezial(k.art, "INBOX") else { continue }; for m in mails(k.art, p) where m.eingehend && r.passt(m, wichtig: r.wichtig && inhalt(m)?.wichtig == true) { await fuehreAus(r.dann, m); n += 1 } }; return n
  }

  // MARK: Später senden, Entwürfe

  func plane(_ e: MailEntwurf, konto: String, zu z: Zuordnung, am: Date) -> String {
    let g = Geplant(id: UUID().uuidString, konto: konto, an: e.an, betreff: e.betreff, am: am, cc: e.cc, bcc: e.bcc, text: e.text, antwortAuf: e.antwortAuf, bezug: e.bezug, dateien: e.anhaenge.map { .init(name: $0.name, typ: $0.typ, daten: $0.daten) }, zu: z, lesebestaetigung: e.lesebestaetigung, wichtig: e.wichtig, html: e.html)
    extra.geplant.append(g); return g.id
  }
  /// Aus dem Ausgang nehmen und als Entwurf zurückgeben; nil, wenn sie gerade gesendet wird oder schon weg ist.
  func holeZurueck(_ id: String) -> (e: MailEntwurf, konto: String, zu: Zuordnung)? {
    guard !sendetGerade.contains(id), let g = extra.geplant.first(where: { $0.id == id }) else { return nil }; extra.geplant.removeAll { $0.id == id }; return (entwurf(g), g.konto, g.zu)
  }
  private func entwurf(_ g: Geplant) -> MailEntwurf {
    var e = MailEntwurf(); (e.an, e.cc, e.bcc, e.betreff, e.text, e.antwortAuf, e.bezug) = (g.an, g.cc, g.bcc, g.betreff, g.text, g.antwortAuf, g.bezug); e.anhaenge = g.dateien.map { MailAnhang(name: $0.name, typ: $0.typ, daten: $0.daten) }; e.lesebestaetigung = g.lesebestaetigung; e.wichtig = g.wichtig; e.html = g.html ?? ""; return e
  }
  /// Fällige Mails verschicken; bei einem Fehler bleibt die Mail im Ausgang und kommt in 15 Minuten wieder dran.
  func sendeFaellige() async {
    for g in geplant where g.am <= Date() && !sendetGerade.contains(g.id) {
      sendetGerade.insert(g.id)
      do { try await sende(entwurf(g), konto: g.konto, zu: g.zu); extra.geplant.removeAll { $0.id == g.id } }
      catch { fehler = "„\(g.betreff)“ noch nicht gesendet: \(error.localizedDescription)"; if let i = extra.geplant.firstIndex(where: { $0.id == g.id }) { extra.geplant[i].fehler = error.localizedDescription; extra.geplant[i].am = Date().addingTimeInterval(900) } }
      sendetGerade.remove(g.id)
    }
  }
  /// Entwurf im Ordner „Entwürfe“ des Postfachs ablegen; ein alter Stand wandert in den Papierkorb.
  func legeEntwurf(_ e: MailEntwurf, konto: String, statt alt: Mail? = nil) async throws {
    guard let k = a.konten.first(where: { $0.art == konto }) else { throw MailFehler("Bitte zuerst ein Postfach einrichten") }
    let d = mailBauen(e, von: k.adresse, name: k.name, messageId: UUID().uuidString.lowercased() + "@" + (k.adresse.components(separatedBy: "@").last ?? "localhost"), mitBcc: true)
    try await Imap.mit(k, passwort(k)) { i in guard let o = try await i.ordner().first(where: { $0.spezial == "DRAFTS" }) else { throw MailFehler("Das Postfach hat keinen Ordner für Entwürfe") }; try await i.lege(d, in: o.pfad, entwurf: true) }
    if let alt { await loesche(alt) }
  }
  func entwurf(aus m: Mail) -> MailEntwurf {
    let x = inhalt(m); var e = MailEntwurf(); e.an = m.an; e.cc = m.cc; e.betreff = m.betreff; e.text = x?.text ?? m.text; if let h = x?.html, h.contains("Cocoa HTML Writer") { e.html = h }; e.bezug = m.bezug; e.anhaenge = x?.anhaenge.filter { !$0.inline } ?? []; return e
  }

  // MARK: Rund um eine Mail

  func quelle(_ m: Mail) -> Data? { try? Data(contentsOf: ordner.appendingPathComponent(datei(m))) }
  func druckHtml(_ m: Mail) -> String { druckseite(m.betreff.isEmpty ? "E-Mail" : m.betreff, "<p>Von: \(esc(zeile([m.vonName, m.von], " · ")))<br>An: \(esc(m.an))\(m.cc.isEmpty ? "" : "<br>Cc: " + esc(m.cc))<br>\(zeitText(m.zeitpunkt))\(m.anhaenge.isEmpty ? "" : "<br>Anhänge: " + esc(m.anhaenge.joined(separator: ", ")))</p><hr><div style=\"white-space:pre-wrap\">\(esc(m.text))</div>") }
  func bestaetige(_ m: Mail, _ an: String) async {
    var e = MailEntwurf(); e.an = an; e.betreff = "Gelesen: " + m.betreff; e.automatisch = true; e.antwortAuf = m.messageId; e.text = "Ihre Nachricht\n\n  An: \(m.an)\n  Betreff: \(m.betreff)\n  Gesendet: \(zeitText(m.zeitpunkt))\n\nwurde am \(zeitText(jetztIso())) gelesen."
    do { try await sende(e, konto: m.konto); merkmal(m) { $0.bestaetigt = true } } catch { fehler = error.localizedDescription }
  }
  /// Zusagen, mit Vorbehalt oder absagen; außer bei einer Absage kommt der Termin auf die Aufgabenliste.
  func beantworte(_ e: Einladung, _ m: Mail, _ wie: String) async throws {
    let wort = ["ACCEPTED": "Zugesagt", "TENTATIVE": "Mit Vorbehalt", "DECLINED": "Abgesagt"][wie] ?? "", ich = a.konten.first { $0.art == m.konto }?.adresse ?? "", stempel = Date().ISO8601Format().replacingOccurrences(of: "[-:]", with: "", options: .regularExpression)
    let ics = ["BEGIN:VCALENDAR", "PRODID:-//Ayse CRM//DE", "VERSION:2.0", "METHOD:REPLY", "BEGIN:VEVENT", "UID:\(e.uid)", "DTSTAMP:\(stempel)", "ORGANIZER:mailto:\(e.organisator)", "ATTENDEE;PARTSTAT=\(wie):mailto:\(ich)", "SUMMARY:\(e.titel)", e.start, "END:VEVENT", "END:VCALENDAR"].joined(separator: "\r\n")
    var x = MailEntwurf(); x.an = e.organisator; x.betreff = "\(wort): \(e.titel)"; x.text = "\(wort): \(e.titel) (\(e.wann))"; x.antwortAuf = m.messageId; x.anhaenge = [MailAnhang(name: "antwort.ics", typ: "text/calendar; method=REPLY; charset=utf-8", daten: Data(ics.utf8))]
    try await sende(x, konto: m.konto); if wie != "DECLINED" { trageEin(e) }; merkmal(m) { $0.einladung = wort }
  }
  func trageEin(_ e: Einladung) { var t = stand.neueAufgabe("📅 " + (e.titel.isEmpty ? "Termin" : e.titel)); t.setze("text", zeile([e.wann, e.ort.isEmpty ? "" : "Ort: " + e.ort, e.organisator.isEmpty ? "" : "Von: " + e.organisator, e.beschreibung], "\n")); t.setze("faelligAm", e.tag); stand.merke("aufgabenIntern", t) }
  func fasseNach(_ e: MailEntwurf, am tag: String) {
    var t = stand.neueAufgabe("⏰ Nachfassen: " + (e.betreff.isEmpty ? "(ohne Betreff)" : e.betreff), bezug: ("mail", mailAdressen(e.an).first ?? "")); t.setze("text", "Keine Antwort auf die E-Mail vom \(datumText(heute())) an \(e.an)? Dann nachfassen."); t.setze("faelligAm", tag); stand.merke("aufgabenIntern", t)
  }
  /// Mails eines Absenders im Posteingang, neueste zuerst.
  func vonAbsender(_ m: Mail) -> [Mail] { guard let p = spezial(m.konto, "INBOX") else { return [] }; return mails(m.konto, p).filter { $0.von == m.von } }
  /// Letzte Mails mit dieser Adresse über alle Ordner.
  func verkehr(_ adresse: String) -> [Mail] { let s = adresse.lowercased(); return Array(a.mails.values.filter { $0.von == s || $0.an.lowercased().contains(s) }.sorted { $0.zeitpunkt > $1.zeitpunkt }.prefix(12)) }
}
