import Foundation

// Wirtschaftlichkeit und Statistik – ein Rechenkern wie ergebnisKern() in web/index.html.
//
// Erlös (netto), jede Rechnung zählt genau einmal: auf ihre Touren verteilt (nach Listenpreis, sonst gleichmäßig), ohne Touren als eigene
// Zeile; Gutschriften mindern die Touren ihrer Rechnung. Gefahrene Touren ohne Rechnung zählen geschätzt nach Preisliste.
// Kosten nur für gefahrene Touren: „Kosten pro Einsatz“, sonst Lohn/Stundenlohn/Fahrzeugakte/Tagessatz geteilt durch die Touren am Tag.

public struct Ergebnis: Sendable {
  public var erloes = 0, quelle = "ohne Preis", geschaetzt = false, personal = 0, fahrzeug = 0, schaeden = 0, gemein = 0, gefahren = false
  public var kosten: Int { personal + fahrzeug + schaeden + gemein }
  public var db: Int { erloes - kosten }
}
/// Eine Tour oder eine Rechnung ohne Tourbezug (tour == nil).
public struct Ergebniszeile: Identifiable, Sendable { public let id: String, datum: String, firma: String, name: String, tour: Datensatz?, e: Ergebnis }
public struct Tabelle: Sendable {
  public let kopf: [String]; public var zeilen: [Zeile]
  public struct Zeile: Identifiable, Sendable {
    public let id: String, werte: [String], sort: Double
    public init(id: String, werte: [String], sort: Double) { self.id = id; self.werte = werte; self.sort = sort }
  }
  public init(kopf: [String], zeilen: [Zeile]) { self.kopf = kopf; self.zeilen = zeilen }
}
/// Gewinn und Verlust je Monat als Tabelle.
public func guvTabelle(_ m: [GuvMonat]) -> Tabelle {
  Tabelle(kopf: ["Monat", "Touren", "Erlös", "Personal", "Fahrzeuge", "Schäden", "Gemeinkosten", "Ergebnis", "je Tour"], zeilen: m.map { x in
    .init(id: x.monat, werte: [monatText(x.monat + "-01"), "\(x.touren)" + (x.ohnePreis > 0 ? " (\(x.ohnePreis) ohne Preis)" : ""), geld(x.erloes), geld(x.personal), geld(x.fahrzeug), geld(x.schaeden), geld(x.gemein), geld(x.ergebnis), x.touren > 0 ? geld(x.ergebnis / x.touren) : ""], sort: 0) })
}
public struct GuvMonat: Identifiable, Sendable {
  public let monat: String
  public var touren = 0, ohnePreis = 0, erloes = 0, personal = 0, fahrzeug = 0, schaeden = 0, gemein = 0, sonstig = 0, geschaetzt = 0
  public var id: String { monat }
  public var ergebnis: Int { erloes - personal - fahrzeug - schaeden - gemein }
}
public struct IstZahlen: Sendable {
  public let umsatz, lohn, fahrzeugakte, eingang, schaeden: Int, entwuerfe: [Datensatz], ausgaben: [(String, Int)]
  public var ergebnis: Int { umsatz - lohn - fahrzeugakte - eingang - schaeden }
}
public struct Rang: Identifiable, Sendable { public let id: String, name: String, wert: String }
public struct Bestenliste: Identifiable, Sendable { public let titel: String, eintraege: [Rang], leer: String; public var id: String { titel } }
public enum Auswertungsart: String, CaseIterable, Identifiable, Sendable { case personal = "Personal", auftraggeber = "Auftraggeber", fahrzeuge = "Fahrzeuge", einsatzarten = "Einsatzarten", schaeden = "Schäden"; public var id: String { rawValue } }

private struct Kern { var werte: [String: Ergebnis] = [:]; var zeilen: [Ergebniszeile] = [] }

@MainActor public extension Stand {
  private func annahme(_ k: String, _ vorgabe: Int) -> Int { geldLesen(einstellung(k)) ?? vorgabe }
  private var zuschlag: Double { 1 + (mengeLesen(einstellung("kostenZuschlag")) ?? 30) / 100 }

  func schadenKosten(_ f: Datensatz) -> Int {
    if f.status == "ABGELEHNT" { return 0 }
    let b = f.zahl("vergleichCent") == nil ? f.cent("forderungCent") : f.cent("vergleichCent")
    guard let sb = geldLesen(einstellung("kostenSelbstbeteiligung")), f.status == "BEI_VERSICHERUNG" || !f.text("versicherungsNummer").isEmpty else { return b }
    return min(b, sb)
  }
  internal func tagesKosten(person id: String, _ monat: String) -> Int {
    gepuffert("pt:\(id):\(monat)") {
      let vorgabe = annahme("kostenPersonalTag", 20000); guard let m = mitarbeiter(id) else { return vorgabe }
      if let l = personalakte(id).first(where: { $0.art == "LOHN" && $0.text("datum").hasPrefix(monat) && ($0.cent("kostenCent") != 0 || $0.cent("bruttoCent") != 0) }) {
        let tage = Set(einsaetze(id, monat + "-01", monat + "-31").map { $0.text("datum") }).count
        return rundeCent((l.zahl("kostenCent") ?? (Double(l.cent("bruttoCent")) * zuschlag)) / Double(max(1, tage)))
      }
      if m.cent("tagessatzCent") > 0 { return m.cent("tagessatzCent") }
      guard m.cent("stundenlohnCent") > 0 else { return vorgabe }
      let std = m.zahl("wochenstunden").flatMap { $0 > 0 ? $0 / (sechsTageWoche ? 6 : 5) : nil } ?? 8
      return rundeCent(Double(m.cent("stundenlohnCent")) * std * zuschlag)
    }
  }
  private func tagesKosten(fahrzeug kz: String, _ monat: String) -> Int {
    gepuffert("ft:\(kzNormal(kz)):\(monat)") {
      let vorgabe = annahme("kostenFahrzeugTag", 9000); guard let z = fahrzeug(kz: kz) else { return vorgabe }
      let akte = eintraege(z).filter { $0.text("datum").hasPrefix(monat) }.reduce(0) { $0 + $1.cent("betragCent") } + z.cent("leasingRateCent")
      let tage = Set(alle("touren").filter { $0.text("datum").hasPrefix(monat) && gefahren($0) && kzNormal($0.text("kennzeichen")) == kzNormal(kz) }.map { $0.text("datum") }).count
      return akte > 0 && tage > 0 ? rundeCent(Double(akte) / Double(tage)) : vorgabe
    }
  }
  private var kern: Kern { gepuffert("kern") { berechneKern() } }
  private func berechneKern() -> Kern {
      let touren = alle("touren").sorted { ($0.text("datum"), $0.id) < ($1.text("datum"), $1.id) }, jeBeleg = Dictionary(grouping: touren.filter { !$0.text("belegId").isEmpty }) { $0.text("belegId") }
      let gemein = mengeLesen(einstellung("kostenGemein")) ?? 0
      var preise: [String: Datensatz?] = [:], erloes: [String: Int] = [:], quelle: [String: String] = [:], k = Kern(), jeTag: [String: Int] = [:]
      func preis(_ t: Datensatz) -> Datensatz? {
        if let p = preise[t.id] { return p }
        let p = firma(t.text("auftraggeberId")) == nil ? nil : tourPreis(t).flatMap { $0.zahl("betragCent") == nil ? nil : $0 }; preise[t.id] = .some(p); return p
      }
      func verteile(_ l: [Datensatz], _ betrag: Int, _ text: String) {
        let g = l.map { preis($0)?.cent("betragCent") ?? 0 }, s = g.reduce(0, +); var rest = betrag
        for (i, t) in l.enumerated() { let teil = i == l.count - 1 ? rest : rundeCent(Double(betrag) * (s > 0 ? Double(g[i]) / Double(s) : 1 / Double(l.count))); rest -= teil; erloes[t.id, default: 0] += teil; quelle[t.id] = text }
      }
      // ohne Touren: am Rechnungsdatum oder, mit Leistungszeitraum, anteilig nach Tagen auf die Monate verteilt
      func eigeneZeile(_ b: Datensatz, _ betrag: Int) {
        let zr = leistungszeitraum(b); var teile: [(String, Double)] = []
        if let zr, tageZwischen(zr.von, zr.bis) >= 0 {
          let tage = Double(tageZwischen(zr.von, zr.bis) + 1); var d = zr.von
          while d <= zr.bis { let ende = min(monatsEnde(d), zr.bis); teile.append((d, Double(tageZwischen(d, ende) + 1) / tage)); d = plusTage(ende, 1) }
        } else { teile = [(b.text("datum"), 1)] }
        var rest = betrag
        for (i, t) in teile.enumerated() {
          let teil = i == teile.count - 1 ? rest : rundeCent(Double(betrag) * t.1); rest -= teil
          let name = (b.wahr("extern") ? "Externe Rechnung " : b.artName + " ") + b.nummer + (zr.map { " (Leistung \(datumText($0.von))–\(datumText($0.bis)))" } ?? "")
          k.zeilen.append(Ergebniszeile(id: "beleg:\(b.id):\(i)", datum: t.0, firma: firma(b.text("firmaId"))?.text("name") ?? "", name: name, tour: nil, e: Ergebnis(erloes: teil, quelle: name, gemein: rundeCent(Double(teil) * gemein / 100))))
        }
      }
      for b in alle("belege") {
        let netto = umsatz(b); guard netto != 0 else { continue }
        let r = b.art == "RECHNUNG" ? b : beleg(b.text("bezug")).flatMap { umsatz($0) == 0 ? nil : $0 }, l = r.flatMap { jeBeleg[$0.id] } ?? []
        if l.isEmpty { eigeneZeile(b, netto) } else { verteile(l, netto, "Rechnung " + (r?.nummer ?? "") + (b.art == "GUTSCHRIFT" ? " − Gutschrift " + b.nummer : "")) }
      }
      for t in touren where gefahren(t) { for id in team(t) { jeTag[id + t.text("datum"), default: 0] += 1 }; jeTag[kzNormal(t.text("kennzeichen")) + t.text("datum"), default: 0] += 1 }
      for t in touren {
        var e = Ergebnis(erloes: erloes[t.id] ?? 0, quelle: quelle[t.id] ?? "ohne Preis", gefahren: gefahren(t))
        let tag = t.text("datum"), monat = String(tag.prefix(7)), kz = t.text("kennzeichen")
        if e.gefahren {
          if quelle[t.id] == nil, let p = preis(t) { e.erloes = p.cent("betragCent"); e.quelle = "Preisliste (noch nicht abgerechnet): " + p.text("bezeichnung"); e.geschaetzt = true }
          for id in team(t) { e.personal += mitarbeiter(id)?.zahl("einsatzKostenCent").map { Int($0) } ?? rundeCent(Double(tagesKosten(person: id, monat)) / Double(jeTag[id + tag] ?? 1)) }
          e.fahrzeug = fahrzeug(kz: kz)?.zahl("einsatzKostenCent").map { Int($0) } ?? rundeCent(Double(tagesKosten(fahrzeug: kz, monat)) / Double(jeTag[kzNormal(kz) + tag] ?? 1))
          e.schaeden = schaeden(tour: t).reduce(0) { $0 + schadenKosten($1) }
        }
        e.gemein = rundeCent(Double(e.erloes) * gemein / 100); k.werte[t.id] = e
        if e.gefahren || e.erloes != 0 { k.zeilen.append(Ergebniszeile(id: t.id, datum: tag, firma: auftraggeberName(t), name: tourGruppe(t), tour: t, e: e)) }
      }
      return k
  }
  internal func tourGruppe(_ t: Datensatz) -> String { let n = zeile([t.text("tourNr").isEmpty ? "" : "Tour " + t.text("tourNr"), auftraggeberName(t), t.text("name")]); return n.isEmpty ? "(ohne Bezeichnung)" : n }
  func ergebnis(_ t: Datensatz) -> Ergebnis { kern.werte[t.id] ?? Ergebnis() }
  /// Finanzzahlen beginnen frühestens am eingestellten Stichtag.
  func ergebniszeilen(_ von: String, _ bis: String) -> [Ergebniszeile] { let v = max(von, einstellung("finanzAb")); return kern.zeilen.filter { $0.datum >= v && $0.datum <= bis } }

  // MARK: Gewinn und Verlust

  func guv(_ von: String, _ bis: String) -> [GuvMonat] {
    var m: [String: GuvMonat] = [:]
    for z in ergebniszeilen(von, bis) {
      let k = String(z.datum.prefix(7)); var x = m[k] ?? GuvMonat(monat: k)
      x.erloes += z.e.erloes; x.personal += z.e.personal; x.fahrzeug += z.e.fahrzeug; x.schaeden += z.e.schaeden; x.gemein += z.e.gemein
      if z.tour == nil { x.sonstig += z.e.erloes } else { if z.e.gefahren { x.touren += 1; if z.e.erloes == 0 { x.ohnePreis += 1 } }; if z.e.geschaetzt { x.geschaetzt += z.e.erloes } }
      m[k] = x
    }
    return m.values.sorted { $0.monat < $1.monat }
  }
  func istZahlen(_ von: String, _ bis: String) -> IstZahlen {
    let v = max(von, einstellung("finanzAb")), drin = { (d: Datensatz, k: String) in d.text(k) >= v && d.text(k) <= bis }, eingang = alle("eingangsrechnungen").filter { drin($0, "datum") }
    let lohn = alle("personaleintraege").filter { $0.art == "LOHN" && $0.text("datum") >= v.prefix(7) + "-01" && $0.text("datum") <= bis }.reduce(0) { $0 + ($1.zahl("kostenCent") == nil ? $1.cent("bruttoCent") : $1.cent("kostenCent")) }
    let faelle = alle("faelle").filter { let d = $0.text("schadensdatum").isEmpty ? $0.text("meldedatum") : $0.text("schadensdatum"); return d >= v && d <= bis }
    let jeKat = Dictionary(grouping: eingang) { $0.text("kategorie").isEmpty ? "SONSTIGES" : $0.text("kategorie") }.map { (eingangKategorien.text($0.key).isEmpty ? $0.key : eingangKategorien.text($0.key), $0.value.reduce(0) { $0 + eingangNetto($1) }) }.sorted { $0.1 > $1.1 }
    return IstZahlen(umsatz: alle("belege").filter { drin($0, "datum") }.reduce(0) { $0 + umsatz($1) }, lohn: lohn, fahrzeugakte: alle("fahrzeugeintraege").filter { drin($0, "datum") }.reduce(0) { $0 + $1.cent("betragCent") },
      eingang: eingang.reduce(0) { $0 + eingangNetto($1) }, schaeden: faelle.reduce(0) { $0 + schadenKosten($1) }, entwuerfe: alle("belege").filter { $0.status == "ENTWURF" && ["RECHNUNG", "GUTSCHRIFT"].contains($0.art) && drin($0, "datum") }, ausgaben: jeKat)
  }

  // MARK: Vergleich

  func auswertung(_ art: Auswertungsart, _ von: String, _ bis: String) -> Tabelle {
    let touren = alle("touren").filter { $0.text("datum") >= von && $0.text("datum") <= bis && gefahren($0) }, tage = { (l: [Datensatz]) in Set(l.map { $0.text("datum") }).count }, euro = { (c: Int) in c == 0 ? "" : geld(c) }, zahl = { (n: Int) in n == 0 ? "" : String(n) }
    let arten = { (l: [Datensatz]) in haeufigste(l.map { $0.text("einsatzart").isEmpty ? "–" : $0.text("einsatzart") }).map { "\($0.1)× \($0.0)" }.joined(separator: ", ") }
    let db = { (l: [Datensatz]) in l.reduce(0) { $0 + self.ergebnis($1).db } }
    var t: Tabelle
    switch art {
    case .personal:
      t = Tabelle(kopf: ["Mitarbeiter", "Arbeitstage", "als Fahrer", "als Beifahrer", "Touren", "Urlaub", "Krank", "Schäden"] + (istAdmin ? ["Lohnkosten", "je Arbeitstag"] : []), zeilen: personal.filter { aktiv($0) || !einsaetze($0.id, von, bis).isEmpty }.map { m in
        let a = auswertung(m, von, bis)
        return .init(id: m.id, werte: [m.text("name"), String(a.tage), String(a.fahrtage), String(a.beifahrertage), String(a.touren), zahl(a.urlaub), zahl(a.krank), zahl(a.schaeden.count)] + (istAdmin ? [euro(a.kostenCent), a.kostenProTag.map(geld) ?? ""] : []), sort: Double(a.tage)) })
    case .auftraggeber:
      t = Tabelle(kopf: ["Auftraggeber", "Touren", "Tage", "Nicht abgerechnet", "Umsatz (Rechnungen)", "Umsatz je Tour", "Deckungsbeitrag", "Einsatzarten"], zeilen: Dictionary(grouping: touren) { firma($0.text("auftraggeberId"))?.id ?? "name:" + normal($0.text("auftraggeber")) }.map { k, l in
        let u = firma(k) == nil ? 0 : vonFirma("belege", k).filter { $0.text("datum") >= von && $0.text("datum") <= bis }.reduce(0) { $0 + umsatz($1) }, n = auftraggeberName(l[0])
        return .init(id: k, werte: [n.isEmpty ? "(ohne)" : n, String(l.count), String(tage(l)), zahl(l.filter { !abgerechnet($0) }.count), euro(u), euro(u / l.count), geld(db(l)), arten(l)], sort: Double(l.count)) })
    case .fahrzeuge:
      t = Tabelle(kopf: ["Fahrzeug", "Status", "Einsatztage", "Touren", "Kosten (Akte)", "je Einsatztag", "Deckungsbeitrag", "Schäden", "Fahrer"], zeilen: fahrzeuge.map { z in
        let l = self.touren(fahrzeug: z, von, bis).filter(gefahren), n = tage(l), k = eintraege(z).filter { $0.text("datum") >= von && $0.text("datum") <= bis }.reduce(0) { $0 + $1.cent("betragCent") }
        let s = schaeden(fahrzeug: z).filter { $0.text("schadensdatum") >= von && $0.text("schadensdatum") <= bis }.count
        return .init(id: z.id, werte: [z.text("kennzeichen"), fahrzeugStatus.wort(z.status).l, String(n), String(l.count), euro(k), n > 0 ? euro(k / n) : "", geld(db(l)), zahl(s), haeufigste(l.map { maName($0.text("fahrerId")) }).prefix(3).map { "\($0.0) (\($0.1))" }.joined(separator: ", ")], sort: Double(n)) })
    case .einsatzarten:
      t = Tabelle(kopf: ["Einsatzart", "Touren", "Tage", "Erlös", "Kosten", "Deckungsbeitrag", "je Tour"], zeilen: Dictionary(grouping: touren) { $0.text("einsatzart").isEmpty ? "(ohne)" : $0.text("einsatzart") }.map { k, l in
        let e = l.map(ergebnis), erloes = e.reduce(0) { $0 + $1.erloes }, kosten = e.reduce(0) { $0 + $1.kosten }
        return .init(id: k, werte: [k, String(l.count), String(tage(l)), geld(erloes), geld(kosten), geld(erloes - kosten), geld((erloes - kosten) / l.count)], sort: Double(l.count)) })
    case .schaeden:
      let l = alle("faelle").filter { let d = $0.text("schadensdatum").isEmpty ? $0.text("meldedatum") : $0.text("schadensdatum"); return d >= von && d <= bis }
      t = Tabelle(kopf: ["Auftraggeber", "Fälle", "offen", "Forderung", "Vergleich", "Kosten", "Schadensarten"], zeilen: Dictionary(grouping: l) { $0.text("auftraggeber").isEmpty ? "(ohne)" : $0.text("auftraggeber") }.map { k, l in
        .init(id: k, werte: [k, String(l.count), zahl(l.filter { fallOffen($0) }.count), euro(l.reduce(0) { $0 + $1.cent("forderungCent") }), euro(l.reduce(0) { $0 + $1.cent("vergleichCent") }), euro(l.reduce(0) { $0 + schadenKosten($1) }), haeufigste(l.map { schadensarten.text($0.text("schadensart")) }).map { "\($0.1)× \($0.0)" }.joined(separator: ", ")], sort: Double(l.count)) })
    }
    t.zeilen.sort { ($1.sort, $0.werte[0]) < ($0.sort, $1.werte[0]) }; return t
  }
  func bestenlisten(_ von: String, _ bis: String) -> [Bestenliste] {
    struct Ma { let m: Datensatz, tage: Int, touren: Int, schaeden: Int, krank: Int, db: Double; var quote: Double { Double(schaeden) / Double(touren) * 100 }; var dbTag: Double { tage > 0 ? db / Double(tage) : 0 } }
    let ma = personal.compactMap { m -> Ma? in
      let a = auswertung(m, von, bis), l = einsaetze(m.id, von, bis).filter(gefahren); guard !l.isEmpty else { return nil }
      let s = l.reduce(0) { $0 + schaeden(tour: $1).count }
      return Ma(m: m, tage: a.tage, touren: l.count, schaeden: s > 0 ? s : a.schaeden.count, krank: a.krank, db: l.reduce(0) { $0 + Double(ergebnis($1).db) / Double(max(1, team($1).count)) })
    }
    // Gesamtwertung = Rangsumme aus Schadenquote, Krankheitstagen (wenig = gut), Deckungsbeitrag je Tag und Einsatztagen (viel = gut)
    var punkte: [String: Int] = [:]
    for ordnung in [{ $0.quote < $1.quote }, { $0.krank < $1.krank }, { $0.dbTag > $1.dbTag }, { $0.tage > $1.tage }] as [(Ma, Ma) -> Bool] { for (i, x) in ma.sorted(by: ordnung).enumerated() { punkte[x.m.id, default: 0] += i + 1 } }
    let gesamt = ma.sorted { (punkte[$0.m.id] ?? 0, $0.m.text("name")) < (punkte[$1.m.id] ?? 0, $1.m.text("name")) }, genug = ma.filter { $0.touren >= 5 }
    func leute(_ l: [Ma], _ w: (Ma) -> String) -> [Rang] { l.prefix(5).map { Rang(id: $0.m.id, name: $0.m.text("name"), wert: w($0)) } }
    let kurz = { (x: Ma) in "\(x.tage) Tage · \(x.schaeden) Schäden · \(x.krank) krank · \(geld(rundeCent(x.dbTag)))/Tag" }, quote = { (x: Ma) in "\(dezimal(x.quote)) (\(x.schaeden) bei \(x.touren) Touren)" }
    let zeilen = ergebniszeilen(von, bis), touren = zeilen.filter { $0.e.gefahren }
    func tour(_ l: [Ergebniszeile]) -> [Rang] { l.prefix(8).map { Rang(id: $0.id, name: "\(datumText($0.datum)) \($0.name)", wert: "\(geld($0.e.db)) (Erlös \(geld($0.e.erloes)), Kosten \(geld($0.e.kosten)))") } }
    let gruppen = Dictionary(grouping: touren) { $0.name }.filter { $0.value.count >= 3 }.map { (n: $0.key, anzahl: $0.value.count, db: $0.value.reduce(0) { $0 + $1.e.db } / $0.value.count) }
    func gruppe(_ auf: Bool) -> [Rang] { gruppen.sorted { auf ? $0.db < $1.db : $0.db > $1.db }.prefix(6).map { Rang(id: $0.n, name: $0.n, wert: "Ø \(geld($0.db)) (\($0.anzahl) Touren)") } }
    let firmen = Dictionary(grouping: zeilen) { $0.firma.isEmpty ? "(ohne)" : $0.firma }.map { (n: $0.key, erloes: $0.value.reduce(0) { $0 + $1.e.erloes }, db: $0.value.reduce(0) { $0 + $1.e.db }) }
    func firma(_ auf: Bool) -> [Rang] { firmen.sorted { auf ? $0.db < $1.db : $0.db > $1.db }.prefix(8).map { Rang(id: $0.n, name: $0.n, wert: "\(geld($0.db)) · Erlös \(geld($0.erloes))" + ($0.erloes > 0 ? " · Marge \(dezimal(Double($0.db) / Double($0.erloes) * 100)) %" : "")) } }
    return [
      Bestenliste(titel: "Top-Mitarbeiter (Gesamtwertung)", eintraege: leute(gesamt, kurz), leer: "Keine Daten."), Bestenliste(titel: "Schwächste Mitarbeiter (Gesamtwertung)", eintraege: gesamt.count > 5 ? leute(gesamt.reversed(), kurz) : [], leer: "Ab 6 Mitarbeitern mit Touren."),
      Bestenliste(titel: "Wenigste Schäden je 100 Touren", eintraege: leute(genug.sorted { $0.quote < $1.quote }, quote), leer: "Erst ab 5 Touren je Mitarbeiter."), Bestenliste(titel: "Meiste Schäden je 100 Touren", eintraege: leute(genug.filter { $0.quote > 0 }.sorted { $0.quote > $1.quote }, quote), leer: "Keine Schäden."),
      Bestenliste(titel: "Meiste Einsatztage", eintraege: leute(ma.sorted { $0.tage > $1.tage }) { "\($0.tage) Tage" }, leer: "Keine Daten."), Bestenliste(titel: "Beste Touren", eintraege: tour(touren.sorted { $0.e.db > $1.e.db }), leer: "Keine Daten."),
      Bestenliste(titel: "Schlechteste Touren", eintraege: tour(touren.sorted { $0.e.db < $1.e.db }), leer: "Keine Daten."), Bestenliste(titel: "Beste wiederkehrende Touren", eintraege: gruppe(false), leer: "Ab 3 gleichen Touren."),
      Bestenliste(titel: "Schwächste wiederkehrende Touren", eintraege: gruppe(true), leer: "Ab 3 gleichen Touren."), Bestenliste(titel: "Gewinn je Firma", eintraege: firma(false), leer: "Keine Daten."), Bestenliste(titel: "Geringster Gewinn je Firma", eintraege: firma(true), leer: "Keine Daten."),
    ]
  }
  func auswertungHtml(_ titel: String, _ t: Tabelle) -> String {
    let r = { (z: [String], tag: String) in "<tr>" + z.enumerated().map { "<\(tag) class=\"\($0.offset > 0 ? "r" : "")\">\(esc($0.element))</\(tag)>" }.joined() + "</tr>" }
    return "<!doctype html><html lang=\"de\"><head><meta charset=\"utf-8\"><title>\(esc(titel))</title><style>body{font:9pt Arial,sans-serif;margin:0}table{border-collapse:collapse;width:calc(100% - 1px)}td,th{border:1px solid #999;padding:3px 5px;text-align:left}.r{text-align:right}th{background:#eee}h1{font-size:13pt}</style></head><body><h1>\(esc(titel))</h1><table>\(r(t.kopf, "th"))\(t.zeilen.map { r($0.werte, "td") }.joined())</table></body></html>"
  }
}
