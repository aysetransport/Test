import Foundation

// Zeiterfassung – Prüfung nach Arbeitszeitgesetz und Summen wie in web/index.html, Abschnitt „Zeiterfassung“.

public let zeitQuellen = [Option("ERFASST", "erfasst"), Option("STEMPEL", "gestempelt", .blau), Option("TACHO", "Fahrerkarte", .blau), Option("PLAN", "Entwurf – nicht bestätigt", .gelb)]
public let zeitArten = [Option("ARBEIT", "Arbeit"), Option("SCHULUNG", "Schulung"), Option("BEREITSCHAFT", "Bereitschaft")]
/// Verpflegungspauschale je Tag über 8 h (§ 9 Abs. 4a EStG); An- und Abreisetage mehrtägiger Touren von Hand nachtragen.
public let vmaCent = 1400

public struct Zeittag: Identifiable, Sendable {
  public let datum: String, eintraege: [Datensatz], min: Int, nacht: Int, weg: Int, entwurf: Bool, hinweise: [Hinweis], tour: Bool, abwesend: String, feiertag: String
  public var id: String { datum }
}
public struct Zeitmonat: Sendable {
  public let tage: [Zeittag], soll: Int?, lohn: Int?, unterMindestlohn: Bool, wochenUeber48: [String]
  public var summe: Int { tage.reduce(0) { $0 + $1.min } }
  public var ueber: Int? { soll.map { summe - $0 } }
  public var sonntag: Int { tage.filter { wochentagNr($0.datum) == 0 }.reduce(0) { $0 + $1.min } }
  public var feiertag: Int { tage.filter { !$0.feiertag.isEmpty }.reduce(0) { $0 + $1.min } }
  public var nacht: Int { tage.reduce(0) { $0 + $1.nacht } }
  public var arbeitstage: Int { tage.filter { $0.min > 0 }.count }
  public var entwuerfe: Int { tage.filter(\.entwurf).count }
  public var ohneZeit: Int { tage.filter { $0.tour && $0.eintraege.isEmpty }.count }
  public var verstoesse: Int { tage.reduce(0) { $0 + $1.hinweise.filter { $0.farbe == .rot }.count } }
  public var vmaTage: Int { tage.filter { $0.tour && $0.weg > 480 }.count }
}
private func spanne(_ z: Datensatz) -> (von: Int, dauer: Int)? {
  guard let b = zeitMin(z.text("beginn")), let e = zeitMin(z.text("ende")) else { return nil }
  return (b, e > b ? e - b : e + 1440 - b)
}
/// Arbeitszeit in Minuten ohne Pause, auch über Mitternacht.
public func zeitDauer(_ z: Datensatz) -> Int? { spanne(z).map { max(0, $0.dauer - z.cent("pauseMin")) } }
/// Ein unbestätigter Entwurf aus dem Plan ist kein Nachweis.
public func zeitZaehlt(_ z: Datensatz) -> Bool { z.text("quelle") != "PLAN" || z.wahr("bestaetigt") }

@MainActor public extension Stand {
  func mindestlohn(_ tag: String) -> Int { geldLesen(einstellung("mindestlohn")) ?? (tag < "2027-01-01" ? 1390 : 1460) }
  private var tageJeWoche: Double { sechsTageWoche ? 6 : 5 }
  func zeiten(_ id: String, _ von: String = "", _ bis: String = "9999") -> [Datensatz] {
    mitFeld("zeiten", "mitarbeiterId", id).filter { $0.text("datum") >= von && $0.text("datum") <= bis }.sorted { ($0.text("datum"), $0.text("beginn")) < ($1.text("datum"), $1.text("beginn")) }
  }
  /// Prüfung eines Tages (§§ 3, 4, 9 ArbZG) und der Ruhezeit zum Vortag (§ 5).
  func arbzg(_ id: String, _ datum: String) -> [Hinweis] {
    let l = zeiten(id, datum, datum).filter(zeitZaehlt); guard let erste = l.first else { return [] }
    var h: [Hinweis] = []
    let arbeit = l.reduce(0) { $0 + (zeitDauer($1) ?? 0) }, brutto = l.reduce(0) { $0 + (spanne($1)?.dauer ?? 0) }
    let luecken = zip(l, l.dropFirst()).reduce(0) { n, p in guard let e = zeitMin(p.0.text("ende")), let b = zeitMin(p.1.text("beginn")), b > e else { return n }; return n + b - e }
    let pausen = l.reduce(0) { $0 + $1.cent("pauseMin") } + luecken
    if arbeit > 600 { h.append(Hinweis(.rot, "mehr als 10 h Arbeit (\(stdText(arbeit))) – § 3 ArbZG")) } else if arbeit > 480 { h.append(Hinweis(.gelb, "über 8 h (\(stdText(arbeit))) – Ausgleich im Schnitt nötig")) }
    if arbeit > 540, pausen < 45 { h.append(Hinweis(.rot, "zu wenig Pause (\(pausen) min, nötig 45 min bei über 9 h) – § 4 ArbZG")) } else if arbeit > 360, pausen < 30 { h.append(Hinweis(.rot, "zu wenig Pause (\(pausen) min, nötig 30 min bei über 6 h) – § 4 ArbZG")) }
    if brutto - pausen > 360, luecken < 15, !l.contains(where: { $0.cent("pauseMin") >= 15 }) { h.append(Hinweis(.gelb, "länger als 6 h ohne Pause am Stück – § 4 ArbZG")) }
    let gestern = plusTage(datum, -1)
    if let v = zeiten(id, gestern, gestern).filter(zeitZaehlt).last, let vb = zeitMin(v.text("beginn")), let ve = zeitMin(v.text("ende")), let b = zeitMin(erste.text("beginn")) {
      let ruhe = 1440 - ve + b - (ve < vb ? 1440 : 0)
      if ruhe < 660 { h.append(Hinweis(.rot, "Ruhezeit nur \(stdText(ruhe)) (nötig 11 h) – § 5 ArbZG")) }
    }
    if wochentagNr(datum) == 0 { h.append(Hinweis(.gelb, "Sonntagsarbeit – § 9 ArbZG, Ersatzruhetag nötig")) }
    if !feiertag(datum).isEmpty { h.append(Hinweis(.gelb, "Feiertagsarbeit (\(feiertag(datum))) – Ersatzruhetag nötig")) }
    if let a = abwesend(id, datum) { h.append(Hinweis(.gelb, "als abwesend eingetragen (\(a.text("grund").isEmpty ? "abwesend" : a.text("grund")))")) }
    return h
  }
  /// monat als „JJJJ-MM“
  func zeitMonat(_ m: Datensatz, _ monat: String) -> Zeitmonat {
    gepuffert("zeit:\(m.id):\(monat)") {
      let von = monat + "-01", bis = monatsEnde(monat), jeTag = Dictionary(grouping: zeiten(m.id, von, bis)) { $0.text("datum") }, touren = Set(einsaetze(m.id, von, bis).map { $0.text("datum") })
      var tage: [Zeittag] = [], d = von, wochen: [String: Int] = [:]
      while d <= bis {
        let l = jeTag[d] ?? [], z = l.filter(zeitZaehlt), min = z.reduce(0) { $0 + (zeitDauer($1) ?? 0) }
        let nacht = z.compactMap(spanne).reduce(0) { n, s in n + (0..<s.dauer).filter { let t = (s.von + $0) % 1440; return t >= 1380 || t < 360 }.count }
        let ab = abwesend(m.id, d)
        tage.append(Zeittag(datum: d, eintraege: l, min: min, nacht: nacht, weg: min + z.reduce(0) { $0 + $1.cent("pauseMin") }, entwurf: l.contains { !zeitZaehlt($0) }, hinweise: arbzg(m.id, d), tour: touren.contains(d),
          abwesend: ab.map { $0.text("grund").isEmpty ? "abwesend" : $0.text("grund") } ?? "", feiertag: feiertag(d)))
        wochen[kw(d), default: 0] += min; d = plusTage(d, 1)
      }
      let summe = tage.reduce(0) { $0 + $1.min }, lohn = m.cent("stundenlohnCent"), std = m.zahl("wochenstunden") ?? 0
      return Zeitmonat(tage: tage, soll: std > 0 ? rundeCent(std * 60 / tageJeWoche * Double(arbeitstage(von, bis))) : nil, lohn: lohn > 0 && summe > 0 ? rundeCent(Double(lohn) * Double(summe) / 60) : nil,
        unterMindestlohn: m.zahl("stundenlohnCent") != nil && lohn < mindestlohn(bis), wochenUeber48: wochen.filter { $0.value > 2880 }.keys.sorted())
    }
  }
  /// Saldo aller abgeschlossenen Monate seit der ersten erfassten Zeit; Urlaubs- und Kranktage senken das Soll.
  func ueberstundenkonto(_ m: Datensatz) -> Int? {
    gepuffert("konto:\(m.id)") { () -> Int?? in
      guard let std = m.zahl("wochenstunden"), std > 0, let erste = zeiten(m.id).first(where: zeitZaehlt)?.text("datum").prefix(7), erste < heute().prefix(7) else { return .some(nil) }
      var n = 0, mo = String(erste)
      while mo < heute().prefix(7) {
        let z = zeitMonat(m, mo)
        n += (z.ueber ?? 0) + rundeCent(std * 60 / tageJeWoche * Double(z.tage.filter { !$0.abwesend.isEmpty && $0.min == 0 && arbeitstage($0.datum, $0.datum) > 0 }.count))
        mo = String(plusMonat(mo + "-01", 1).prefix(7))
      }
      return .some(n)
    } ?? nil
  }
  func speichereZeit(_ z: Datensatz) {
    var z = z; z.setze("firmaId", "")
    if z.text("quelle") == "PLAN" { z.setze("quelle", "ERFASST"); z.felder["bestaetigt"] = .bool(true); z.setze("bestaetigtAm", jetztIso()) } // geprüfter Entwurf wird zum Nachweis
    merke("zeiten", z)
  }
  /// Entwürfe für Einsatztage ohne erfasste Zeit: Beginn aus der Tour, Dauer und Pause nach Vorgabe. @return Anzahl
  @discardableResult func zeitEntwuerfe(_ m: Datensatz, _ monat: String) -> Int {
    let dauer = rundeCent((mengeLesen(einstellung("tagesdauer")) ?? 8.5) * 60), pause = dauer > 540 ? 45 : dauer > 360 ? 30 : 0
    let jeTag = Dictionary(grouping: einsaetze(m.id, monat + "-01", min(heute(), monatsEnde(monat)))) { $0.text("datum") }
    var n = 0
    for (tag, l) in jeTag where zeiten(m.id, tag, tag).isEmpty {
      let beginn = l.compactMap { zeitMin($0.text("beginn")) ?? zeitMin($0.text("uhrzeit")) }.min() ?? zeitMin(einstellung("tagesbeginn", "07:00")) ?? 420
      merke("zeiten", Datensatz(["id": .text(kennung()), "firmaId": .text(""), "mitarbeiterId": .text(m.id), "datum": .text(tag), "beginn": .text(minZeit(beginn)), "ende": .text(minZeit(beginn + dauer + pause)), "pauseMin": .zahl(Double(pause)),
        "art": .text("ARBEIT"), "quelle": .text("PLAN"), "bestaetigt": .bool(false), "notiz": .text("Entwurf aus Tourenplan")])); n += 1
    }
    return n
  }
  func zeitPersonal(_ monat: String) -> [Datensatz] { personal.filter { aktiv($0) || !zeiten($0.id, monat + "-01", monat + "-31").isEmpty } }

  func lohnbueroCsv(_ monat: String, vorschuesse v: [Datensatz]? = nil) -> String {
    let std = { (n: Int?) in n.map { dezimal(Double($0) / 60, 2) } ?? "" }
    return csv([["Personalnummer", "Name", "Monat", "Arbeitstage", "Stunden", "Sollstunden", "Saldo", "Sonntagsstunden", "Feiertagsstunden", "Nachtstunden", "Urlaubstage", "Krankheitstage", "offene Entwürfe", "Überstundenkonto bis Vormonat", "Tage Verpflegungspauschale", "Verpflegungspauschale EUR"] + (v == nil ? [] : ["Vorschuss im Monat EUR", "Rückzahlung im Monat EUR", "Vorschuss offen am Monatsende EUR"])]
      + zeitPersonal(monat).map { m in
        let z = zeitMonat(m, monat), a = auswertung(m, monat + "-01", monatsEnde(monat))
        return [m.text("personalnummer"), m.text("name"), monat, String(z.arbeitstage), std(z.summe), std(z.soll), std(z.ueber), std(z.sonntag), std(z.feiertag), std(z.nacht), String(a.urlaub), String(a.krank), String(z.entwuerfe), std(ueberstundenkonto(m)), String(z.vmaTage), geldOhneSymbol(z.vmaTage * vmaCent)] + (v.map { vorschussSpalten($0, m.id, monat) } ?? [])
      })
  }
  func stundenzettelHtml(_ liste: [Datensatz], _ monat: String) -> String {
    let blaetter = liste.map { m -> String in
      let z = zeitMonat(m, monat)
      let zeilen = z.tage.map { t -> String in
        let l = t.eintraege.filter(zeitZaehlt), we = [0, 6].contains(wochentagNr(t.datum)) || !t.feiertag.isEmpty
        return "<tr class=\"\(we ? "we" : "")\"><td>\(datumMitTag(t.datum))</td><td>\(esc(l.map { $0.text("beginn") }.joined(separator: " / ")))</td><td>\(esc(l.map { $0.text("ende") }.joined(separator: " / ")))</td><td class=\"r\">\(l.isEmpty ? "" : "\(l.reduce(0) { $0 + $1.cent("pauseMin") }) min")</td><td class=\"r\">\(t.min > 0 ? stdText(t.min) : "")</td>"
          + "<td>\(esc([t.feiertag, t.abwesend, t.entwurf ? "Entwurf – nicht bestätigt" : "", l.contains { $0.text("quelle") == "TACHO" } ? "Fahrerkarte" : ""].filter { !$0.isEmpty }.joined(separator: ", ")))\(t.hinweise.filter { $0.farbe == .rot }.map { "<div class=\"h\">\(esc($0.text))</div>" }.joined())</td></tr>"
      }.joined()
      return """
      <div class="blatt"><h1>Arbeitszeitnachweis \(monatText(monat))</h1><p>\(esc(einstellung("name"))) · Mitarbeiter: <b>\(esc(m.text("name")))</b>\(m.text("personalnummer").isEmpty ? "" : " · Pers.-Nr. \(esc(m.text("personalnummer")))")</p>
      <table><tr><th>Tag</th><th>Beginn</th><th>Ende</th><th class="r">Pause</th><th class="r">Arbeitszeit</th><th>Bemerkung</th></tr>\(zeilen)
      <tr><th colspan="4">Summe</th><th class="r">\(stdText(z.summe))</th><th>\(z.soll == nil ? "" : "Soll \(stdText(z.soll)) · Saldo \(stdText(z.ueber))")</th></tr></table>
      <p>Sonntag \(stdText(z.sonntag)) · Feiertag \(stdText(z.feiertag)) · Nacht \(stdText(z.nacht))</p>
      <div class="unterschrift"><div>Datum, Unterschrift Mitarbeiter</div><div>Datum, Unterschrift Arbeitgeber</div></div></div>
      """
    }.joined()
    return """
    <!doctype html><html lang="de"><head><meta charset="utf-8"><title>Stundenzettel \(monat)</title><style>body{font:9pt Arial,sans-serif;margin:0 12mm}table{border-collapse:collapse;width:calc(100% - 1px);margin-top:6px}td,th{border:1px solid #999;padding:1.5px 4px;text-align:left}
    .r{text-align:right}h1{font-size:13pt;margin:0}.blatt+.blatt{break-before:page}.we{background:#eee}.unterschrift{display:flex;gap:30mm;margin-top:14mm}.unterschrift div{border-top:1px solid #000;width:60mm;padding-top:2px;font-size:8pt}.h{color:#a00;font-size:8pt}</style></head><body>\(blaetter)</body></html>
    """
  }
}
