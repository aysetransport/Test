import Foundation

// Fuhrpark – Regeln wie in web/index.html, Abschnitt „Fuhrpark“.

public let fahrzeugArten = [Option("TRANSPORTER", "Transporter"), Option("LKW", "LKW"), Option("PKW", "PKW"), Option("ANHAENGER", "Anhänger"), Option("SONSTIGES", "Sonstiges")]
public let fahrzeugStatus = [Option("AKTIV", "Im Einsatz", .gruen), Option("WERKSTATT", "In der Werkstatt", .gelb), Option("RESERVE", "Reserve"), Option("STILLGELEGT", "Abgemeldet / verkauft")]
public let fahrzeugFristen = [("huBis", "HU (TÜV)"), ("spBis", "SP (Sicherheitsprüfung)"), ("uvvBis", "UVV-Prüfung"), ("tachoBis", "Tachograph-Prüfung"), ("ladeBis", "Ladebordwand-Prüfung"), ("wartungBis", "Wartung / Inspektion"),
  ("versicherungBis", "Versicherung läuft ab"), ("leasingBis", "Leasing / Finanzierung endet"), ("steuerBis", "Kfz-Steuer (nächste Abbuchung)"), ("massenspeicherBis", "Tacho-Massenspeicher auslesen (alle 90 Tage)")]
public let fahrzeugEintraege = [Option("WARTUNG", "Wartung / Inspektion"), Option("REPARATUR", "Reparatur"), Option("REIFEN", "Reifen"), Option("TANKEN", "Tanken"), Option("PRUEFUNG", "Prüfung (HU, SP, UVV …)"), Option("SCHADEN", "Schaden", .rot),
  Option("KONTROLLE", "Abfahrtskontrolle"), Option("KM", "Kilometerstand"), Option("FAHRER", "Fahrerwechsel / Übergabe"), Option("KOSTEN", "Sonstige Kosten (Steuer, Maut …)")]
public let fahrzeugDokumente = ["Fahrzeugschein (Teil I)", "Fahrzeugbrief (Teil II)", "Versicherung", "Kfz-Steuerbescheid", "HU-/SP-Bericht", "UVV-Prüfung", "Leasing-/Kaufvertrag", "Rechnung", "Foto", "Sonstiges"]
public let fahrzeugFelder = [
  Abschnitt("Fahrzeug", [Feld("kennzeichen", "Kennzeichen", pflicht: true), Feld("bezeichnung", "Interne Bezeichnung", hilfe: "z. B. Sprinter 3"), Feld("art", "Art", .wahl(fahrzeugArten)), Feld("status", "Status", .wahl(fahrzeugStatus)),
    Feld("leihfahrzeug", "Leihfahrzeug (zählt nicht als frei)", .ja(false)), Feld("aliase", "Weitere Kennzeichen", hilfe: "durch Komma getrennt"), Feld("fahrer", "Fester Fahrer"), Feld("kmStand", "Kilometerstand", .zahl), Feld("wartungKm", "Nächste Wartung bei km", .zahl)]),
  Abschnitt("Fristen", fahrzeugFristen.map { Feld($0.0, $0.1, .datum) }),
  Abschnitt("Fahrzeugschein (Teil I)", [Feld("halter", "Halter (C.1)"), Feld("marke", "Marke (D.1)"), Feld("modell", "Typ / Handelsbezeichnung (D.2/D.3)"), Feld("fin", "FIN (E)"), Feld("erstzulassung", "Erstzulassung (B)", .datum),
    Feld("zgg", "Zul. Gesamtmasse in kg (F.2)", .zahl), Feld("leergewicht", "Leergewicht in kg (G)", .zahl), Feld("hsn", "HSN (2.1)"), Feld("tsn", "TSN (2.2)"), Feld("leistungKw", "Leistung in kW (P.2)", .zahl), Feld("kraftstoff", "Kraftstoff (P.3)"),
    Feld("schadstoffklasse", "Schadstoffklasse (14 / V.9)"), Feld("achsen", "Achsen (L)", .zahl), Feld("farbe", "Farbe (R)"), Feld("teil2Nr", "Nummer Teil II")]),
  Abschnitt("Versicherung, Steuer, Finanzierung", [Feld("versicherung", "Versicherung"), Feld("versicherungsNr", "Versicherungsschein-Nr."), Feld("versicherungCent", "Beitrag pro Jahr", .geld), Feld("kfzSteuerCent", "Kfz-Steuer pro Jahr", .geld),
    Feld("kfzSteuerNr", "Kfz-Steuernummer"), Feld("kfzSteuerAb", "Kfz-Steuer jährlich fällig ab", .datum), Feld("leasinggeber", "Leasinggeber / Bank"), Feld("leasingRateCent", "Monatliche Rate", .geld),
    Feld("einsatzKostenCent", "Kosten pro Einsatz", .geld, hilfe: "leer = aus Fahrzeugakte oder Tagessatz"), Feld("notiz", "Notizen", .lang)]),
]
public let fahrzeugEintragFelder = [Feld("art", "Art", .wahl(fahrzeugEintraege)), Feld("datum", "Datum", .datum, pflicht: true), Feld("kmStand", "Kilometerstand", .zahl), Feld("betragCent", "Betrag brutto", .geld),
  Feld("werkstatt", "Werkstatt / Tankstelle / Fahrer"), Feld("text", "Text", .lang)]

public struct Fahrzeugkosten: Sendable { public let jahr, gesamt, tankenJahr, werkstattJahr: Int, verbrauch: Double?, proKm: Double? }

@MainActor public extension Stand {
  /// Aktive zuerst, nach Kennzeichen.
  var fahrzeuge: [Datensatz] {
    gepuffert("fahrzeuge") { alle("fahrzeuge").sorted { a, b in (a.status == "STILLGELEGT") != (b.status == "STILLGELEGT") ? b.status == "STILLGELEGT" : deutsch(a.text("kennzeichen"), b.text("kennzeichen")) } }
  }
  /// Fahrzeug zum Kennzeichen, auch in anderer Schreibweise oder über ein früheres Kennzeichen.
  func fahrzeug(kz: String) -> Datensatz? {
    let k = kzNormal(kz); guard !k.isEmpty else { return nil }
    return gepuffert("kz") { () -> [String: Datensatz] in
      var m: [String: Datensatz] = [:]
      for z in fahrzeuge { for a in z.text("aliase").split(separator: ",") { m[kzNormal(String(a))] = z } }
      for z in fahrzeuge { m[kzNormal(z.text("kennzeichen"))] = z } // das eigene Kennzeichen geht vor
      return m
    }[k]
  }
  func eintraege(_ z: Datensatz) -> [Datensatz] { mitFeld("fahrzeugeintraege", "fahrzeugId", z.id).sorted { ($0.text("datum"), $0.cent("kmStand")) > ($1.text("datum"), $1.cent("kmStand")) } }

  /// Kfz-Steuer wird jährlich abgebucht: Ist die eingetragene Abbuchung vorbei, gilt die nächste.
  func steuerNaechste(_ z: Datensatz) -> String {
    let bis = z.text("steuerBis"), ab = z.text("kfzSteuerAb"), h = heute()
    guard !bis.isEmpty, bis < h, alsDatum(ab) != nil, var j = Int(h.prefix(4)) else { return bis }
    while true { let d = "\(j)\(ab.dropFirst(4))"; if d >= h, d > bis { return d }; j += 1 }
  }
  func fristen(_ z: Datensatz) -> [Frist] {
    guard z.status != "STILLGELEGT" else { return [] }
    return fahrzeugFristen.compactMap { k, l in let d = k == "steuerBis" ? steuerNaechste(z) : z.text(k); return d.isEmpty ? nil : Frist(feld: k, titel: l, datum: d) }.sorted { $0.datum < $1.datum }
  }
  func wartungFaellig(_ z: Datensatz) -> Bool {
    guard z.status != "STILLGELEGT", let w = z.zahl("wartungKm"), let km = z.zahl("kmStand") else { return false }
    return km >= w - 1000
  }
  func brauchtAufmerksamkeit(_ z: Datensatz) -> Bool { wartungFaellig(z) || fristen(z).contains { $0.tage <= fristVorlauf } }

  private func tankungen(_ z: Datensatz) -> [Datensatz] { eintraege(z).filter { $0.art == "TANKEN" && $0.cent("menge") > 0 && $0.cent("kmStand") > 0 }.sorted { $0.cent("kmStand") < $1.cent("kmStand") } }
  /// Getankte Liter nach der ersten Tankung je 100 km dazwischen.
  func verbrauch(_ z: Datensatz) -> Double? {
    let t = tankungen(z); guard let a = t.first, let b = t.last, b.cent("kmStand") > a.cent("kmStand") else { return nil }
    return Double(t.dropFirst().reduce(0) { $0 + $1.cent("menge") }) / Double(b.cent("kmStand") - a.cent("kmStand"))
  }
  /// Tankungen mit über 30 % mehr Verbrauch als im Schnitt (ab 50 km Strecke).
  func auffaelligeTankungen(_ z: Datensatz) -> [String: Double] {
    let t = tankungen(z); guard t.count >= 3, let schnitt = verbrauch(z), schnitt > 0 else { return [:] }
    var r: [String: Double] = [:]
    for (a, b) in zip(t, t.dropFirst()) { let km = b.cent("kmStand") - a.cent("kmStand"); if km >= 50 { let w = Double(b.cent("menge")) / Double(km); if w > schnitt * 1.3 { r[b.id] = w } } }
    return r
  }
  func kosten(_ z: Datensatz) -> Fahrzeugkosten {
    let e = eintraege(z), jahr = e.filter { $0.text("datum").hasPrefix(heute().prefix(4)) }, summe = { (l: [Datensatz]) in l.reduce(0) { $0 + $1.cent("betragCent") } }
    let km = e.map { $0.cent("kmStand") }.filter { $0 > 0 }, strecke = (km.max() ?? 0) - (km.min() ?? 0)
    return Fahrzeugkosten(jahr: summe(jahr), gesamt: summe(e), tankenJahr: summe(jahr.filter { $0.art == "TANKEN" }), werkstattJahr: summe(jahr.filter { ["WARTUNG", "REPARATUR", "REIFEN", "PRUEFUNG"].contains($0.art) }),
      verbrauch: verbrauch(z), proKm: strecke > 0 ? Double(summe(e)) / Double(strecke) : nil)
  }

  func speichereFahrzeug(_ z: Datensatz) { var z = z; z.setze("firmaId", ""); z.setze("kennzeichen", z.text("kennzeichen").trimmingCharacters(in: .whitespaces).uppercased()); merke("fahrzeuge", z) }
  /// Ein höherer Kilometerstand und ein Fahrerwechsel gelten auch für das Fahrzeug.
  func speichereFahrzeugEintrag(_ e: Datensatz) {
    var e = e; e.setze("firmaId", ""); merke("fahrzeugeintraege", e)
    guard var z = satz("fahrzeuge", e.text("fahrzeugId")) else { return }
    let vorher = z
    if let km = e.zahl("kmStand"), km > z.zahl("kmStand") ?? -1 { z.setze("kmStand", Int(km)) }
    if e.art == "FAHRER", !e.text("werkstatt").isEmpty { z.setze("fahrer", e.text("werkstatt")) }
    if z != vorher { merke("fahrzeuge", z) }
  }
  func loescheFahrzeug(_ z: Datensatz) {
    for e in eintraege(z) { entferne("fahrzeugeintraege", e) }
    for a in anlagen(z.id) { loescheAnlage(a) }
    entferne("fahrzeuge", z)
  }
  /// Gleiches Kennzeichen, Kennzeichen als Alias des anderen oder gleiche FIN.
  func doppelteFahrzeuge() -> [(Datensatz, Datensatz)] {
    let l = fahrzeuge, k = l.map { z in Set(([z.text("kennzeichen")] + z.text("aliase").split(separator: ",").map(String.init)).map(kzNormal).filter { !$0.isEmpty }) }
    return l.indices.flatMap { i in l.indices.filter { $0 > i }.compactMap { j in
      !k[i].isDisjoint(with: k[j]) || (!l[i].text("fin").isEmpty && kzNormal(l[i].text("fin")) == kzNormal(l[j].text("fin"))) ? (l[i], l[j]) : nil
    } }
  }
  /// Alles vom doppelten Fahrzeug übernehmen; dessen Kennzeichen bleibt als Alias. Dokumente zuerst laden (ladeAnlage).
  func fuehreZusammen(fahrzeug weg: Datensatz, in ziel: Datensatz) {
    let kz = ziel.text("kennzeichen"), alt = kzNormal(weg.text("kennzeichen"))
    for var t in alle("touren") where kzNormal(t.text("kennzeichen")) == alt { t.setze("kennzeichen", kz); merke("touren", t) }
    for var e in eintraege(weg) { e.setze("fahrzeugId", ziel.id); merke("fahrzeugeintraege", e) }
    for var f in alle("faelle") where f.text("fahrzeugId") == weg.id || (f.text("fahrzeugId").isEmpty && kzNormal(f.text("fahrzeug")) == alt) { f.setze("fahrzeugId", ziel.id); f.setze("fahrzeug", kz); merke("faelle", f) }
    for var a in alle("aufgabenIntern") where a.text("bezugArt") == "fahrzeug" && a.text("bezugId") == weg.id { a.setze("bezugId", ziel.id); merke("aufgabenIntern", a) }
    haengeAnlagenUm(von: weg.id, nach: ziel.id)
    var neu = ziel
    for (k, w) in weg.felder where !["id", "kennzeichen", "aliase", "notiz", "geaendertAm", "rev"].contains(k) && [nil, .null, .text("")].contains(neu.felder[k]) { neu.felder[k] = w }
    var schon: Set = [kzNormal(kz)]
    neu.setze("aliase", ([weg.text("kennzeichen")] + (ziel.text("aliase") + "," + weg.text("aliase")).split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }).filter { !$0.isEmpty && schon.insert(kzNormal($0)).inserted }.joined(separator: ", "))
    let km = max(ziel.cent("kmStand"), weg.cent("kmStand")); if km > 0 { neu.setze("kmStand", km) }
    neu.setze("notiz", [ziel.text("notiz"), weg.text("notiz") == ziel.text("notiz") ? "" : weg.text("notiz")].filter { !$0.isEmpty }.joined(separator: "\n"))
    merke("fahrzeuge", neu); entferne("fahrzeuge", weg)
  }

  func fahrzeugeCsv() -> String {
    let euro = { (z: Datensatz, k: String) in z.zahl(k) == nil ? "" : geldOhneSymbol(z.cent(k)) }
    return csv([["Kennzeichen", "Bezeichnung", "Art", "Status", "Fahrer", "km-Stand", "Marke", "Typ", "FIN", "Erstzulassung", "Halter"] + fahrzeugFristen.map(\.1)
      + ["Versicherung", "Vers.-Nr.", "Versicherungsbeitrag (EUR/Jahr)", "Rate (EUR)", "Kfz-Steuer (EUR/Jahr)", "Kfz-Steuernummer", "Kosten dieses Jahr (EUR)"]]
      + fahrzeuge.map { z in [z.text("kennzeichen"), z.text("bezeichnung"), fahrzeugArten.text(z.art), fahrzeugStatus.wort(z.status).l, z.text("fahrer"), z.zahl("kmStand").map(zahlText) ?? "", z.text("marke"), z.text("modell"), z.text("fin"), datumText(z.text("erstzulassung")), z.text("halter")]
        + fahrzeugFristen.map { datumText($0.0 == "steuerBis" ? steuerNaechste(z) : z.text($0.0)) }
        + [z.text("versicherung"), z.text("versicherungsNr"), euro(z, "versicherungCent"), euro(z, "leasingRateCent"), euro(z, "kfzSteuerCent"), z.text("kfzSteuerNr"), geldOhneSymbol(kosten(z).jahr)] })
  }
  func fahrzeugakteCsv() -> String {
    csv([["Datum", "Kennzeichen", "Art", "km-Stand", "Betrag (EUR)", "Liter", "Werkstatt / Tankstelle", "Text"]] + alle("fahrzeugeintraege").sorted { ($0.text("datum"), $0.id) > ($1.text("datum"), $1.id) }.map { e in
      [datumText(e.text("datum")), satz("fahrzeuge", e.text("fahrzeugId"))?.text("kennzeichen") ?? "", fahrzeugEintraege.text(e.art), e.zahl("kmStand").map(zahlText) ?? "", e.zahl("betragCent") == nil ? "" : geldOhneSymbol(e.cent("betragCent")),
        e.cent("menge") > 0 ? literText(Double(e.cent("menge")) / 100) : "", e.text("werkstatt"), e.text("text")] })
  }
}

@MainActor public extension Stand {
  /// Massenspeicher des Fahrtenschreibers ausgelesen: Eintrag in der Akte, nächste Frist in 90 Tagen.
  func massenspeicherAusgelesen(_ z: Datensatz) {
    guard var x = satz("fahrzeuge", z.id) else { return }; x.setze("massenspeicherBis", plusTage(heute(), 90)); merke("fahrzeuge", x)
    merke("fahrzeugeintraege", Datensatz(["id": .text(kennung()), "firmaId": .text(""), "fahrzeugId": .text(z.id), "art": .text("PRUEFUNG"), "datum": .text(heute()), "text": .text("Tacho-Massenspeicher ausgelesen")]))
  }
}
