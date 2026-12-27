import Foundation

// Personal – Regeln wie in web/index.html, Abschnitt „Personal“. Lohndaten sieht und ändert nur der Admin.

public let maRollen = [Option("FAHRER", "Fahrer"), Option("BEIFAHRER", "Beifahrer"), Option("BEIDES", "Fahrer und Beifahrer")]
public let anstellungen = [Option("VOLLZEIT", "Vollzeit"), Option("TEILZEIT", "Teilzeit"), Option("MINIJOB", "Minijob"), Option("AUSHILFE", "Aushilfe"), Option("AZUBI", "Auszubildende/r"), Option("EXTERN", "Subunternehmer / extern")]
public let abwesenheitGruende = ["Urlaub", "Krank", "Kind krank", "Berufsschule", "Schulung", "Frei", "Überstundenabbau", "Unbezahlt", "Sonstiges"]
public let personalEintraege = [Option("GESPRAECH", "Gespräch"), Option("SCHULUNG", "Schulung / Weiterbildung"), Option("UNTERWEISUNG", "Unterweisung"), Option("FUEHRERSCHEIN", "Führerscheinkontrolle"), Option("LOHN", "Lohnabrechnung"),
  Option("VERTRAG", "Vertrag / Gehaltsänderung"), Option("LOB", "Lob / Anerkennung", .gruen), Option("ABMAHNUNG", "Abmahnung", .rot), Option("FAHRERKARTE", "Fahrerkarte ausgelesen"), Option("VORFALL", "Vorfall / Schaden", .gelb),
  Option("AUSRUESTUNG", "Ausrüstung (Schlüssel, Kleidung, Tankkarte …)"), Option("SONSTIGES", "Sonstiges")]
public let personalDokumente = ["Arbeitsvertrag", "Führerschein", "Fahrerkarte", "Modul-95-Nachweis", "Unterweisung", "Lohnabrechnung", "Krankmeldung", "Bescheinigung", "Sonstiges"]
public let personalFristen = [("fuehrerscheinBis", "Führerschein gültig bis"), ("fahrerkarteBis", "Fahrerkarte gültig bis"), ("modul95Bis", "Berufskraftfahrer-Weiterbildung (Modul 95)"), ("fuehrerscheinKontrolle", "Nächste Führerscheinkontrolle"),
  ("unterweisungBis", "Nächste Unterweisung"), ("arbeitsmedizinBis", "Arbeitsmedizinische Vorsorge")]
public let mitarbeiterFelder = [
  Abschnitt("Person", [Feld("name", "Name (Vor- und Nachname)", pflicht: true), Feld("telefon", "Telefon"), Feld("email", "E-Mail"), Feld("adresse", "Anschrift", .lang), Feld("geburtstag", "Geburtstag", .datum), Feld("notfallkontakt", "Notfallkontakt")]),
  Abschnitt("Einsatz in der Tourenplanung", [Feld("aktiv", "Wird eingeplant", .ja(true)), Feld("rolle", "Rolle", .wahl(maRollen)), Feld("monteur", "Monteur", .ja(false)), Feld("fuehrerschein", "Führerscheinklassen", hilfe: "z. B. B, C1, CE"),
    Feld("fahrerkarteNr", "Fahrerkarten-Nummer"), Feld("nichtBei", "Nicht einplanen bei", hilfe: "Auftraggeber, durch Komma getrennt"), Feld("aliase", "Andere Schreibweisen", hilfe: "durch ; getrennt")]),
  Abschnitt("Anstellung", [Feld("personalnummer", "Personalnummer"), Feld("anstellung", "Anstellung", .wahl(anstellungen)), Feld("eintritt", "Eintritt", .datum), Feld("austritt", "Austritt", .datum), Feld("wochenstunden", "Wochenstunden", .zahl),
    Feld("urlaubstage", "Urlaubstage pro Jahr", .zahl), Feld("resturlaub", "Resturlaub aus dem Vorjahr", .zahl)]),
  Abschnitt("Lohn", [Feld("stundenlohnCent", "Stundenlohn", .geld), Feld("tagessatzCent", "Tagessatz (Aushilfen)", .geld), Feld("einsatzKostenCent", "Kosten pro Einsatz", .geld, hilfe: "leer = aus Lohn, Stundenlohn oder Tagessatz")]),
  Abschnitt("Fristen", personalFristen.map { Feld($0.0, $0.1, .datum) }), Abschnitt("Notizen", [Feld("notiz", "Notizen", .lang)]),
]
public let abwesenheitFelder = [Feld("von", "Von", .datum, pflicht: true), Feld("bis", "Bis", .datum), Feld("notiz", "Notiz")]
public let personalEintragFelder = [Feld("datum", "Datum", .datum, pflicht: true), Feld("bis", "Gültig bis", .datum), Feld("text", "Text", .lang)]
public let lohnFelder = [Feld("datum", "Monat (Erster des Monats)", .datum, pflicht: true), Feld("bruttoCent", "Brutto", .geld), Feld("nettoCent", "Netto", .geld), Feld("kostenCent", "Gesamtkosten Arbeitgeber", .geld), Feld("text", "Text", .lang)]

/// „Urlaub“, „Krank“ oder der Grund selbst.
public func grundArt(_ g: String) -> String {
  g.localizedCaseInsensitiveContains("urlaub") ? "Urlaub" : g.localizedCaseInsensitiveContains("krank") ? "Krank" : g.trimmingCharacters(in: .whitespaces).isEmpty ? "Sonstiges" : g.trimmingCharacters(in: .whitespaces)
}
/// 0171… → +49171…
public func intNummer(_ n: String) -> String {
  let s = n.filter { $0.isNumber || $0 == "+" }
  return s.hasPrefix("+") ? s : s.hasPrefix("00") ? "+" + s.dropFirst(2) : s.hasPrefix("0") ? "+49" + s.dropFirst() : s
}
public struct Tagesstatus: Sendable { public enum Art: Sendable { case abwesend, einsatz, frei, inaktiv }; public let art: Art, text: String, farbe: Farbe }
public struct Urlaubskonto: Equatable, Sendable { public let anspruch, genommen, geplant: Int; public var rest: Int { anspruch - genommen - geplant } }
public struct MaAuswertung: Sendable {
  public let touren, tage, fahrtage: Int, abwesend: [String: Int], bruttoCent, kostenCent: Int, arten, auftraggeber, fahrzeuge: [(String, Int)], schaeden: [Datensatz]
  public var beifahrertage: Int { tage - fahrtage }
  public var urlaub: Int { abwesend["Urlaub"] ?? 0 }
  public var krank: Int { abwesend["Krank"] ?? 0 }
  public var kostenProTag: Int? { tage > 0 && kostenCent > 0 ? rundeCent(Double(kostenCent) / Double(tage)) : nil }
}
/// Name ohne Personal-Eintrag (Kennung „name:…“ in Touren).
public func freierName(_ id: String) -> String { id.hasPrefix("name:") ? String(id.dropFirst(5)) : "" }
public func haeufigste(_ l: [String]) -> [(String, Int)] { Dictionary(grouping: l.filter { !$0.isEmpty }) { $0 }.map { ($0, $1.count) }.sorted { ($1.1, $0.0) < ($0.1, $1.0) } }

@MainActor public extension Stand {
  var istAdmin: Bool { rolle == "ADMIN" }
  func mitarbeiter(_ id: String) -> Datensatz? { satz("mitarbeiter", id) }
  func maName(_ id: String) -> String { mitarbeiter(id)?.text("name") ?? freierName(id) }
  func aktiv(_ m: Datensatz) -> Bool { m.felder["aktiv"] != .bool(false) && !(!m.text("austritt").isEmpty && m.text("austritt") < heute()) }
  var personal: [Datensatz] { gepuffert("personal") { alle("mitarbeiter").sorted { deutsch($0.text("name"), $1.text("name")) } } }
  var aktivesPersonal: [Datensatz] { gepuffert("aktiv") { personal.filter(aktiv) } }
  func mitarbeiterNamens(_ name: String) -> Datensatz? {
    let n = nameSchluessel(name); guard !n.isEmpty else { return nil }
    return personal.first { nameSchluessel($0.text("name")) == n } ?? personal.first { $0.text("aliase").split(separator: ";").contains { nameSchluessel(String($0)) == n } }
  }
  func kannFahren(_ m: Datensatz) -> Bool { m.text("rolle") != "BEIFAHRER" }
  func abwesenheiten(_ id: String) -> [Datensatz] { mitFeld("abwesenheiten", "mitarbeiterId", id).sorted { $0.text("von") > $1.text("von") } }
  func abwesend(_ id: String, _ tag: String) -> Datensatz? { mitFeld("abwesenheiten", "mitarbeiterId", id).first { $0.text("von") <= tag && tag <= ($0.text("bis").isEmpty ? $0.text("von") : $0.text("bis")) } }
  func personalakte(_ id: String) -> [Datensatz] { mitFeld("personaleintraege", "mitarbeiterId", id).filter { istAdmin || $0.art != "LOHN" }.sorted { ($0.text("datum"), $0.id) > ($1.text("datum"), $1.id) } }

  func fristen(mitarbeiter m: Datensatz) -> [Frist] {
    guard aktiv(m) else { return [] }
    var l = personalFristen.compactMap { m.text($0.0).isEmpty ? nil : Frist(feld: $0.0, titel: $0.1, datum: m.text($0.0)) }
    if !m.text("fahrerkarteNr").isEmpty {
      let letzte = personalakte(m.id).filter { $0.art == "FAHRERKARTE" }.map { $0.text("datum") }.max()
      l.append(Frist(feld: "auslesen", titel: "Fahrerkarte auslesen (alle 28 Tage)", datum: letzte.map { plusTage($0, 28) } ?? heute()))
    }
    return l.sorted { $0.datum < $1.datum }
  }
  func tagesstatus(_ m: Datensatz, _ tag: String = heute()) -> Tagesstatus {
    if let a = abwesend(m.id, tag) { return Tagesstatus(art: .abwesend, text: a.text("grund").isEmpty ? "abwesend" : a.text("grund"), farbe: .gelb) }
    if let t = touren(am: tag).first(where: { team($0).contains(m.id) }) { return Tagesstatus(art: .einsatz, text: zeile([t.text("kennzeichen"), tourText(t)]), farbe: .blau) }
    return aktiv(m) ? Tagesstatus(art: .frei, text: "frei", farbe: .gruen) : Tagesstatus(art: .inaktiv, text: "inaktiv", farbe: .grau)
  }
  func einsaetze(_ id: String, _ von: String = "", _ bis: String = "9999") -> [Datensatz] {
    let je = gepuffert("einsaetze") { () -> [String: [Datensatz]] in
      var m: [String: [Datensatz]] = [:]
      for t in alle("touren") { for id in Set(team(t)) { m[id, default: []].append(t) } }
      return m
    }
    return (je[id] ?? []).filter { $0.text("datum") >= von && $0.text("datum") <= bis }.sorted { ($0.text("datum"), $0.id) > ($1.text("datum"), $1.id) }
  }
  /// Arbeitstage einer Abwesenheit innerhalb eines Zeitraums.
  private func tage(_ a: Datensatz, _ von: String, _ bis: String) -> Int { let e = a.text("bis").isEmpty ? a.text("von") : a.text("bis"); return arbeitstage(max(a.text("von"), von), min(e, bis)) }
  func auswertung(_ m: Datensatz, _ von: String, _ bis: String) -> MaAuswertung {
    let t = einsaetze(m.id, von, bis), lohn = personalakte(m.id).filter { $0.art == "LOHN" && $0.text("datum") >= von.prefix(7) + "-01" && $0.text("datum") <= bis }
    var abw: [String: Int] = [:]
    for a in abwesenheiten(m.id) { let n = tage(a, von, bis); if n > 0 { abw[grundArt(a.text("grund")), default: 0] += n } }
    return MaAuswertung(touren: t.count, tage: Set(t.map { $0.text("datum") }).count, fahrtage: Set(t.filter { $0.text("fahrerId") == m.id }.map { $0.text("datum") }).count, abwesend: abw,
      bruttoCent: lohn.reduce(0) { $0 + $1.cent("bruttoCent") }, kostenCent: lohn.reduce(0) { $0 + ($1.zahl("kostenCent") == nil ? $1.cent("bruttoCent") : $1.cent("kostenCent")) },
      arten: haeufigste(t.map { $0.text("einsatzart") }), auftraggeber: haeufigste(t.map(auftraggeberName)), fahrzeuge: haeufigste(t.map { $0.text("kennzeichen") }),
      schaeden: schaeden(mitarbeiter: m).filter { let d = $0.text("schadensdatum").isEmpty ? $0.text("meldedatum") : $0.text("schadensdatum"); return d >= von && d <= bis })
  }
  func urlaubskonto(_ m: Datensatz, jahr: String = String(heute().prefix(4))) -> Urlaubskonto {
    let von = jahr + "-01-01", bis = jahr + "-12-31", h = heute()
    var genommen = 0, geplant = 0
    for a in abwesenheiten(m.id) where grundArt(a.text("grund")) == "Urlaub" { genommen += tage(a, von, min(bis, h)); geplant += tage(a, max(von, plusTage(h, 1)), bis) }
    return Urlaubskonto(anspruch: m.cent("urlaubstage") + (jahr == h.prefix(4) ? m.cent("resturlaub") : 0), genommen: genommen, geplant: geplant)
  }
  /// Wer an den Tagen einer Abwesenheit fehlt bzw. schon eingeplant ist – damit Urlaub nicht die Touren leerräumt.
  func abwesenheitHinweise(_ id: String, _ von: String, _ bis: String) -> [Hinweis] {
    let bis = max(von, bis.isEmpty ? von : bis); guard !von.isEmpty, tageZwischen(von, bis) < 400 else { return [] }
    var h: [Hinweis] = []
    let geplant = einsaetze(id, von, bis).filter { $0.status != "STORNIERT" }
    if !geplant.isEmpty { h.append(Hinweis(.rot, "Schon eingeplant: " + geplant.reversed().prefix(5).map { datumText($0.text("datum")) + " " + $0.text("kennzeichen") }.joined(separator: ", "))) }
    let andere = aktivesPersonal.filter { m in m.id != id && abwesenheiten(m.id).contains { $0.text("von") <= bis && ($0.text("bis").isEmpty ? $0.text("von") : $0.text("bis")) >= von } }
    if !andere.isEmpty { h.append(Hinweis(.gelb, "Gleichzeitig weg: " + andere.map { $0.text("name") }.joined(separator: ", "))) }
    return h
  }

  func speichereMitarbeiter(_ m: Datensatz) {
    var m = m; m.setze("firmaId", ""); m.setze("name", m.text("name").trimmingCharacters(in: .whitespaces)); merke("mitarbeiter", m)
    // Touren, in denen die Person bisher nur mit Namen stand, gehören jetzt zu ihr
    let n = nameSchluessel(m.text("name"))
    for var t in alle("touren") where team(t).contains(where: { !freierName($0).isEmpty && nameSchluessel(freierName($0)) == n }) {
      let neu = { (id: String) in !freierName(id).isEmpty && nameSchluessel(freierName(id)) == n ? m.id : id }
      t.setze("fahrerId", neu(t.text("fahrerId"))); t.setze("beifahrerIds", beifahrer(t).map(neu).joined(separator: ",")); merke("touren", t)
    }
  }
  func loescheMitarbeiter(_ m: Datensatz) {
    for a in mitFeld("abwesenheiten", "mitarbeiterId", m.id) { entferne("abwesenheiten", a) }
    for x in mitFeld("personaleintraege", "mitarbeiterId", m.id) { entferne("personaleintraege", x) }
    for a in anlagen(m.id) { loescheAnlage(a) }
    entferne("mitarbeiter", m)
  }
  func speichereAbwesenheit(_ a: Datensatz) { var a = a; a.setze("firmaId", ""); if a.text("bis") < a.text("von") { a.setze("bis", a.text("von")) }; merke("abwesenheiten", a) }
  /// Unterweisung und Führerscheinkontrolle mit „gültig bis“ setzen die Frist beim Mitarbeiter.
  func speicherePersonalEintrag(_ x: Datensatz) {
    var x = x; x.setze("firmaId", ""); merke("personaleintraege", x)
    guard let feld = ["UNTERWEISUNG": "unterweisungBis", "FUEHRERSCHEIN": "fuehrerscheinKontrolle"][x.art], var m = mitarbeiter(x.text("mitarbeiterId")), x.text("bis") > m.text(feld) else { return }
    m.setze(feld, x.text("bis")); merke("mitarbeiter", m)
  }
  func personalCsv() -> String {
    csv([["Personalnummer", "Name", "Rolle", "Anstellung", "Telefon", "E-Mail", "Eintritt", "Austritt", "Wochenstunden", "Urlaubsanspruch", "Urlaub genommen", "Resturlaub", "Aktiv"] + personalFristen.map(\.1)]
      + personal.map { m in let u = urlaubskonto(m); return [m.text("personalnummer"), m.text("name"), maRollen.wort(m.text("rolle")).l, anstellungen.wort(m.text("anstellung")).l, m.text("telefon"), m.text("email"), datumText(m.text("eintritt")), datumText(m.text("austritt")),
        m.zahl("wochenstunden").map(zahlText) ?? "", String(u.anspruch), String(u.genommen), String(u.rest), aktiv(m) ? "ja" : "nein"] + personalFristen.map { datumText(m.text($0.0)) } })
  }
}
