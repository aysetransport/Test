import Foundation

// Interne Aufgaben, Termine und Lager – Regeln wie in web/index.html.

public let prioritaeten = [Option("HOCH", "Hoch", .rot), Option("NORMAL", "Normal", .blau), Option("NIEDRIG", "Niedrig")]
public let lagerStatus = [Option("EINGELAGERT", "eingelagert", .blau), Option("AUSGELAGERT", "ausgelagert")]
public let lagerFelder = [Feld("artikel", "Artikel / Beschreibung", pflicht: true), Feld("kunde", "Endkunde"), Feld("platz", "Stellplatz"), Feld("packstuecke", "Packstücke", .zahl), Feld("volumenL", "Volumen in Litern", .zahl, hilfe: "1 m³ = 1000 l"),
  Feld("eingang", "Eingang", .datum, pflicht: true), Feld("satzCent", "Lagergeld je Monat", .geld), Feld("notiz", "Notiz", .lang)]
public struct Termin: Identifiable, Sendable {
  public enum Ziel: Sendable { case fall, firma, fahrzeug, mitarbeiter, aufgabe }
  public let id: String, ziel: Ziel, satz: String, datum: String, titel: String, zusatz: String
  public var farbe: Farbe { datum < heute() ? .rot : datum == heute() ? .gelb : .grau }
}
/// „Wiederholung: wöchentlich“ im Titel oder Text → nächstes Fälligkeitsdatum.
@MainActor func naechsteWiederholung(_ a: Datensatz) -> String? {
  guard let m = treffer(a.text("titel") + " " + a.text("text"), "wiederholung:\\s*(täglich|wöchentlich|monatlich|jährlich)") else { return nil }
  let ab = a.text("faelligAm").isEmpty ? heute() : a.text("faelligAm")
  switch m[1].lowercased() { case "täglich": return plusTage(ab, 1); case "wöchentlich": return plusTage(ab, 7); case "monatlich": return plusMonat(ab, 1); default: return plusMonat(ab, 12) }
}

@MainActor public extension Stand {
  func aufgaben(erledigt: Bool) -> [Datensatz] {
    let rang = { (a: Datensatz) in (a.text("faelligAm").isEmpty ? "9" : a.text("faelligAm"), prioritaeten.firstIndex { $0.k == a.text("prioritaet") } ?? 1, a.text("titel")) }
    return alle("aufgabenIntern").filter { $0.wahr("erledigt") == erledigt }.sorted { erledigt ? $0.text("erledigtAm") > $1.text("erledigtAm") : rang($0) < rang($1) }
  }
  func neueAufgabe(_ titel: String = "", bezug: (art: String, id: String) = ("", "")) -> Datensatz {
    Datensatz(["id": .text(kennung()), "firmaId": .text(""), "titel": .text(titel), "prioritaet": .text("NORMAL"), "erledigt": .bool(false), "faelligAm": .null, "bezugArt": .text(bezug.art), "bezugId": .text(bezug.id)])
  }
  /// „TÜV RS-AT 100 morgen @Ali“ – Tag und zuständige Person stehen im Text.
  func schnelleAufgabe(_ t: String) {
    var a = neueAufgabe(t); let h = heute()
    if treffer(t, "\\bübermorgen\\b") != nil { a.setze("faelligAm", plusTage(h, 2)) } else if treffer(t, "\\bmorgen\\b") != nil { a.setze("faelligAm", plusTage(h, 1)) } else if treffer(t, "\\bheute\\b") != nil { a.setze("faelligAm", h) }
    if let m = treffer(t, "@(\\S+)"), let p = aktivesPersonal.first(where: { normal($0.text("name")).contains(normal(m[1])) }) { a.setze("zustaendigId", p.id); a.setze("titel", t.replacingOccurrences(of: m[0], with: "").trimmingCharacters(in: .whitespaces)) }
    merke("aufgabenIntern", a)
  }
  func erledige(_ a: Datensatz, _ ja: Bool) {
    var x = a; x.felder["erledigt"] = .bool(ja); x.setzeDatum("erledigtAm", ja ? heute() : ""); merke("aufgabenIntern", x)
    if ja, !a.wahr("erledigt"), let n = naechsteWiederholung(a) { var w = a; w.setze("id", kennung()); w.setze("faelligAm", n); w.setzeDatum("erledigtAm", ""); merke("aufgabenIntern", w) }
  }
  func bezugText(_ a: Datensatz) -> String {
    let id = a.text("bezugId")
    switch a.text("bezugArt") {
    case "fall": return satz("faelle", id).map { "Fall \($0.text("fallnummer")) · \(anzeigeName($0))" } ?? ""
    case "firma": return firma(id)?.text("name") ?? ""
    case "fahrzeug": return satz("fahrzeuge", id)?.text("kennzeichen") ?? ""
    case "mitarbeiter": return maName(id)
    case "tour": return satz("touren", id).map { datumText($0.text("datum")) + " · " + tourText($0) } ?? ""
    default: return ""
    }
  }
  func aufgabenCsv() -> String {
    csv([["Aufgabe", "Details", "Fällig", "Priorität", "Zuständig", "Bezug", "Erledigt", "Erledigt am"]] + (aufgaben(erledigt: false) + aufgaben(erledigt: true)).map { a in
      [a.text("titel"), a.text("text"), datumText(a.text("faelligAm")), prioritaeten.text(a.text("prioritaet")), maName(a.text("zustaendigId")), bezugText(a), a.wahr("erledigt") ? "ja" : "nein", datumText(a.text("erledigtAm"))] })
  }
  /// Alles mit Termin: Wiedervorlagen, Aufgaben, Fristen von Fahrzeugen und Personal, Geburtstage der nächsten 7 Tage.
  func termine() -> [Termin] {
    gepuffert("termine") {
      let h = heute(), bis = plusTage(h, fristVorlauf); var l: [Termin] = []
      func dazu(_ ziel: Termin.Ziel, _ d: Datensatz, _ datum: String, _ titel: String, _ zusatz: String) { l.append(Termin(id: d.id + titel, ziel: ziel, satz: d.id, datum: datum, titel: titel, zusatz: zusatz)) }
      for a in alle("aufgaben") where !a.wahr("erledigt") && !a.text("faelligAm").isEmpty { if let f = firma(a.text("firmaId")) { l.append(Termin(id: a.id, ziel: .firma, satz: f.id, datum: a.text("faelligAm"), titel: a.text("text"), zusatz: zeile([f.text("name"), a.text("kontakt")]))) } }
      for f in alle("faelle") where fallOffen(f) && !f.text("wiedervorlageAm").isEmpty { dazu(.fall, f, f.text("wiedervorlageAm"), "Fall \(f.text("fallnummer")) · \(anzeigeName(f))", zeile([f.text("auftraggeber"), f.text("wartetAuf").isEmpty ? "" : "wartet auf " + fallPartner.text(f.text("wartetAuf")), f.text("wiedervorlageNotiz")])) }
      for a in aufgaben(erledigt: false) where !a.text("faelligAm").isEmpty { dazu(.aufgabe, a, a.text("faelligAm"), a.text("titel"), zeile([maName(a.text("zustaendigId")), a.text("prioritaet") == "HOCH" ? "wichtig" : ""])) }
      for z in fahrzeuge { for f in fristen(z) where f.datum <= bis { dazu(.fahrzeug, z, f.datum, "\(f.titel) · \(z.text("kennzeichen"))", zeile([z.text("bezeichnung"), z.text("fahrer")])) } }
      for m in aktivesPersonal {
        for f in fristen(mitarbeiter: m) where f.datum <= bis { dazu(.mitarbeiter, m, f.datum, "\(f.titel) · \(m.text("name"))", "") }
        for (k, wort) in [("geburtstag", "Geburtstag"), ("eintritt", "Jubiläum")] {
          let d = m.text(k); guard d.count == 10, let ab = Int(d.prefix(4)), d < h, let j = Int(h.prefix(4)) else { continue }
          let am = { (jahr: Int) in alsDatum("\(jahr)\(d.dropFirst(4))").map(isoTag) ?? "\(jahr)-03-01" } // 29.02. gibt es nicht in jedem Jahr
          let naechster = am(j) < h ? am(j + 1) : am(j), jahre = (Int(naechster.prefix(4)) ?? j) - ab
          if naechster <= plusTage(h, 7), k == "geburtstag" || jahre % 5 == 0 { dazu(.mitarbeiter, m, naechster, "\(wort) · \(m.text("name"))", "\(jahre) Jahre") }
        }
      }
      return l.sorted { ($0.datum, $0.titel) < ($1.datum, $1.titel) }
    }
  }

  // MARK: Lager

  func lager(im bestand: Bool) -> [Datensatz] { alle("lager").filter { ($0.status != "AUSGELAGERT") == bestand }.sorted { a, b in a.text("platz") == b.text("platz") ? a.text("eingang") < b.text("eingang") : a.text("platz").isEmpty ? false : b.text("platz").isEmpty || deutsch(a.text("platz"), b.text("platz")) } }
  func lagerTage(_ x: Datensatz) -> Int { max(1, tageZwischen(x.text("eingang"), x.text("ausgang").isEmpty ? heute() : min(x.text("ausgang"), heute())) + 1) }
  func neuesLager() -> Datensatz { Datensatz(["id": .text(kennung()), "firmaId": .text(""), "status": .text("EINGELAGERT"), "eingang": .text(heute()), "packstuecke": .zahl(1)]) }
  func lagereAus(_ x: Datensatz, am: String, mitTour: Bool) {
    var x = x; x.setze("status", "AUSGELAGERT"); x.setze("ausgang", am)
    if mitTour { x.setze("tourId", neueTour(am, ["auftraggeberId": .text(x.text("firmaId")), "auftraggeber": .text(firma(x.text("firmaId"))?.text("name") ?? ""), "name": .text("Auslieferung aus Lager: " + x.text("artikel")), "kundeName": .text(x.text("kunde")), "notiz": .text("Lagerplatz \(x.text("platz").isEmpty ? "–" : x.text("platz")) · \(max(1, x.cent("packstuecke"))) Packstück(e)")])) }
    merke("lager", x)
  }
  func loescheLager(_ x: Datensatz) { for a in anlagen(x.id) { loescheAnlage(a) }; entferne("lager", x) }
  /// Monatssatz taggenau (30 Tage = 1 Monat), ab dem Tag nach „abgerechnet bis“.
  func lagergeld(_ x: Datensatz, _ von: String, _ bis: String) -> (tage: Int, cent: Int, von: String, bis: String) {
    let a = max(x.text("eingang"), x.text("abgerechnetBis").isEmpty ? "" : plusTage(x.text("abgerechnetBis"), 1), von), e = min(x.text("ausgang").isEmpty ? "9999-12-31" : x.text("ausgang"), bis)
    guard x.cent("satzCent") > 0, a <= e else { return (0, 0, a, e) }
    let t = tageZwischen(a, e) + 1; return (t, rundeCent(Double(x.cent("satzCent") * t) / 30), a, e)
  }
  /// Lagergeld eines Monats je Auftraggeber als Rechnungsentwurf. @return Kennungen der Belege
  @discardableResult func rechneLagergeldAb(_ monat: String) -> [String] {
    let von = monat + "-01", bis = monatsEnde(monat)
    return Dictionary(grouping: alle("lager").filter { firma($0.text("firmaId")) != nil && lagergeld($0, von, bis).cent > 0 }) { $0.text("firmaId") }.sorted { $0.key < $1.key }.map { id, l in
      var b = Datensatz([:])
      b.setzePositionen(l.map { x in
        let g = lagergeld(x, von, bis), was = "Lagerung " + x.text("artikel") + (x.text("kunde").isEmpty ? "" : " (\(x.text("kunde")))")
        return Position(bez: "\(was), Platz \(x.text("platz").isEmpty ? "–" : x.text("platz")), \(datumText(g.von))–\(datumText(g.bis))", einheit: "Tage", menge: Double(g.tage), einzelCent: rundeCent(Double(x.cent("satzCent")) / 30))
      })
      let beleg = neuerBeleg("RECHNUNG", firma: id, ["leistungVon": .text(von), "leistungBis": .text(bis), "notiz": .text("Lagergeld " + monat), "positionen": .text(b.text("positionen"))])
      for var x in l { x.setze("abgerechnetBis", lagergeld(x, von, bis).bis); merke("lager", x) }
      return beleg
    }
  }
  func lagerCsv() -> String {
    csv([["Platz", "Artikel", "Endkunde", "Auftraggeber", "Packstücke", "Volumen m³", "Eingang", "Ausgang", "Tage", "Lagergeld je Monat (EUR)", "Status", "Notiz"]] + (lager(im: true) + lager(im: false)).map { x in
      [x.text("platz"), x.text("artikel"), x.text("kunde"), firma(x.text("firmaId"))?.text("name") ?? "", x.zahl("packstuecke").map(zahlText) ?? "", x.cent("volumenL") > 0 ? dezimal(Double(x.cent("volumenL")) / 1000) : "", datumText(x.text("eingang")), datumText(x.text("ausgang")), String(lagerTage(x)),
        x.zahl("satzCent") == nil ? "" : geldOhneSymbol(x.cent("satzCent")), lagerStatus.wort(x.status).l, x.text("notiz")] })
  }
}
