import Foundation

// Statistik-Baukasten: Quelle × Kennzahl × Gruppierung, wahlweise als Kreuztabelle oder im Verhältnis zu einer zweiten Quelle – wie QUELLEN in web/index.html.

public enum Wertart: Sendable { case zahl, geld, prozent }
public enum Rechenart: Sendable { case summe, schnitt, eindeutig }
/// Eine Zeile der Quelle: Datensatz, dazu Person oder Tag bzw. Rechnung ohne Tourbezug.
public struct Quellzeile { let d: Datensatz; var id = "", virtuell: Ergebniszeile? }
public struct Gruppierung: Identifiable { public let k: String, titel: String; let wert: (Quellzeile) -> [String]; public var id: String { k } }
public struct Kennzahl: Identifiable { public let k: String, titel: String, art: Wertart, rechne: Rechenart; let wert: (Quellzeile) -> Double?, schluessel: (Quellzeile) -> String?; public var id: String { k } }
public struct Quelle: Identifiable {
  public let k: String, titel: String; let ohneZeit: Bool, datum: (Quellzeile) -> String, zeilen: (String, String) -> [Quellzeile]
  public let dims: [Gruppierung], masse: [Kennzahl]; public var id: String { k }
  public func dim(_ k: String) -> Gruppierung? { dims.first { $0.k == k } }
  public func mass(_ k: String) -> Kennzahl? { masse.first { $0.k == k } }
}
public enum Verhaeltnis: String, CaseIterable, Identifiable, Sendable {
  case je100, je1, prozent
  public var id: String { rawValue }
  public var titel: String { switch self { case .je100: "je 100"; case .je1: "je"; case .prozent: "in % von" } }
  func rechne(_ b: Double, _ a: Double?) -> Double? { guard let a, a != 0 else { return nil }; return self == .je1 ? b / a : b / a * 100 }
}
public struct Statistik: Equatable, Sendable {
  public struct Filter: Equatable, Sendable { public var dim: String, wert: String; public init(_ dim: String, _ wert: String) { self.dim = dim; self.wert = wert } }
  public struct Bezug: Equatable, Sendable { public var q: String, m: String, art: Verhaeltnis; public init(_ q: String, _ m: String, _ art: Verhaeltnis) { self.q = q; self.m = m; self.art = art } }
  public enum Folge: String, Sendable { case wert, verhaeltnis, aufsteigend }
  public var q: String, m: String, d: String, d2: String, f: Filter?, v: Bezug?, folge: Folge, hoechstens = 0, titel: String
  public init(_ titel: String, _ q: String, _ m: String, _ d: String, d2: String = "", f: Filter? = nil, v: Bezug? = nil) {
    self.titel = titel; self.q = q; self.m = m; self.d = d; self.d2 = d2; self.f = f; self.v = v; folge = v == nil ? .wert : .verhaeltnis
  }
}
public struct StatistikErgebnis {
  public struct Zeile: Identifiable { public let k: String, wert: Double?, b: Double?, v: Double?, werte: [Double?]; public var id: String { k } }
  public var spalten: [String] = [], zeilen: [Zeile] = [], anzahl = 0, art = Wertart.zahl, bArt = Wertart.zahl, vArt = Wertart.zahl
}

private let zeitDims: [(k: String, titel: String, f: (String) -> String)] = [
  ("monat", "Monat", { String($0.prefix(7)) }), ("quartal", "Quartal", { "\($0.prefix(4))-Q\(((Int($0.dropFirst(5).prefix(2)) ?? 1) + 2) / 3)" }), ("jahr", "Jahr", { String($0.prefix(4)) }),
  ("woche", "Kalenderwoche", kw), ("wochentag", "Wochentag", { String((wochentagNr($0) + 6) % 7) }), ("tag", "Tag", { $0 }),
]
public func istZeit(_ dim: String) -> Bool { zeitDims.contains { $0.k == dim } }
/// Anzeige eines Gruppenschlüssels: „2025-03“ → „Mär 2025“.
public func gruppenText(_ dim: String, _ w: String) -> String {
  switch dim {
  case "monat": kurzMonat(w)
  case "quartal", "woche": w.dropFirst(5) + " " + w.prefix(4)
  case "wochentag": ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"][max(0, min(6, Int(w) ?? 0))]
  case "tag": datumMitTag(w)
  default: w
  }
}
public func wertText(_ art: Wertart, _ w: Double?) -> String {
  guard let w else { return "–" }; if art == .geld { return geld(rundeCent(w)) }
  let f = NumberFormatter(); f.locale = Locale(identifier: "de_DE"); f.numberStyle = .decimal; f.maximumFractionDigits = 1; f.roundingMode = .halfUp
  return (f.string(from: w as NSNumber) ?? "") + (art == .prozent ? " %" : "")
}
private func dim(_ k: String, _ titel: String, _ f: @escaping (Quellzeile) -> String) -> Gruppierung { Gruppierung(k: k, titel: titel) { [f($0)] } }
private func dims(_ k: String, _ titel: String, _ f: @escaping (Quellzeile) -> [String]) -> Gruppierung { Gruppierung(k: k, titel: titel, wert: f) }
private func mass(_ k: String, _ titel: String, _ art: Wertart = .zahl, _ r: Rechenart = .summe, _ f: @escaping (Quellzeile) -> Double?) -> Kennzahl { Kennzahl(k: k, titel: titel, art: art, rechne: r, wert: f, schluessel: { _ in nil }) }
private func verschieden(_ k: String, _ titel: String, _ f: @escaping (Quellzeile) -> String?) -> Kennzahl { Kennzahl(k: k, titel: titel, art: .zahl, rechne: .eindeutig, wert: { _ in nil }, schluessel: f) }
private func anzahl(_ titel: String = "Anzahl") -> Kennzahl { mass("anzahl", titel) { _ in 1 } }
private func cent(_ k: String, _ titel: String, _ feld: String) -> Kennzahl { mass(k, titel, .geld) { Double($0.d.cent(feld)) } }
private func jaNein(_ b: Bool) -> String { b ? "ja" : "nein" }
private func sonst(_ s: String, _ ersatz: String) -> String { s.isEmpty ? ersatz : s }
private func teile(_ s: String) -> [String] { s.uppercased().split { ", ;/\t\n".contains($0) }.map(String.init) }

@MainActor public extension Stand {
  /// mails: Zeilen aus dem Postfach dieses Macs (richtung, konto, firma, domain, datum).
  func quellen(mails: [Datensatz] = []) -> [Quelle] {
    let alleZeilen = { (t: String) in self.alle(t).map { Quellzeile(d: $0) } }, name = { (id: String) in sonst(self.maName(id), "(gelöscht)") }, firmaName = { (id: String) in self.firma(id)?.text("name") ?? "(gelöscht)" }
    let ag = { (t: Datensatz) in sonst(self.auftraggeberName(t), "(ohne)") }, anstellung = { (id: String) in sonst(anstellungen.text(self.mitarbeiter(id)?.text("anstellung") ?? ""), "–") }
    func quelle(_ k: String, _ titel: String, datum: ((Quellzeile) -> String)? = { $0.d.text("datum") }, zeilen: ((String, String) -> [Quellzeile])? = nil, _ d: [Gruppierung], _ m: [Kennzahl]) -> Quelle {
      let zeit = datum.map { f in zeitDims.map { z in dim(z.k, z.titel) { z.f(f($0)) } } } ?? []
      return Quelle(k: k, titel: titel, ohneZeit: datum == nil, datum: datum ?? { _ in "" }, zeilen: zeilen ?? { _, _ in alleZeilen(k) }, dims: d + zeit, masse: m)
    }
    var l = [tourQuelle(quelle, ag), fallQuelle(quelle), einsatzQuelle(quelle, name, ag, anstellung)]
    l.append(quelle("abwesenheiten", "Abwesenheiten (Arbeitstage)", datum: { $0.id }, zeilen: { von, bis in
      self.alle("abwesenheiten").flatMap { a -> [Quellzeile] in
        var l: [Quellzeile] = [], d = max(a.text("von"), von); let e = min(sonst(a.text("bis"), a.text("von")), bis)
        while !d.isEmpty, d <= e { if self.arbeitstage(d, d) > 0 { l.append(Quellzeile(d: a, id: d)) }; d = plusTage(d, 1) }; return l
      }
    }, [dim("mitarbeiter", "Mitarbeiter") { name($0.d.text("mitarbeiterId")) }, dim("grund", "Grund") { grundArt($0.d.text("grund")) }],
      [mass("tage", "Tage") { _ in 1 }, mass("urlaub", "Urlaubstage") { grundArt($0.d.text("grund")) == "Urlaub" ? 1 : 0 }, mass("krank", "Krankheitstage") { grundArt($0.d.text("grund")) == "Krank" ? 1 : 0 }, verschieden("faelle", "Abwesenheiten (Anzahl)") { $0.d.id }]))
    l += belegQuellen(quelle, firmaName)
    l.append(quelle("fahrzeugkosten", "Fahrzeugakte", zeilen: { _, _ in alleZeilen("fahrzeugeintraege").filter { self.satz("fahrzeuge", $0.d.text("fahrzeugId")) != nil } },
      [dim("fahrzeug", "Fahrzeug") { self.satz("fahrzeuge", $0.d.text("fahrzeugId"))?.text("kennzeichen") ?? "" }, dim("art", "Art") { sonst(fahrzeugEintraege.text($0.d.art), fahrzeugEintraege.text("KOSTEN")) }, dim("werkstatt", "Werkstatt / Tankstelle") { sonst($0.d.text("werkstatt"), "(ohne)") },
        dim("fahrzeugart", "Fahrzeugart") { sonst(fahrzeugArten.text(self.satz("fahrzeuge", $0.d.text("fahrzeugId"))?.art ?? ""), "–") }],
      [anzahl("Einträge"), cent("kosten", "Kosten", "betragCent"), mass("liter", "Liter") { ($0.d.zahl("menge") ?? 0) / 100 }]))
    let ergebnisse = ["Nicht erreicht", "Rückruf vereinbart", "Infos per Mail gewünscht", "Termin vereinbart", "Angebot gewünscht", "Auftrag / Zusage", "Derzeit kein Bedarf", "Kein Interesse"]
    l.append(quelle("kontakte", "Kontakte (Firmen)", zeilen: { _, _ in alleZeilen("aktivitaeten") },
      [dim("auftraggeber", "Firma") { firmaName($0.d.text("firmaId")) }, dim("art", "Art") { sonst(kontaktArten.text($0.d.art), $0.d.art) }, dim("kontakt", "Ansprechpartner") { sonst($0.d.text("kontakt"), "(ohne)") },
        dim("firmenstatus", "Firmenstatus") { sonst(firmenStatus.text(self.firma($0.d.text("firmaId"))?.status ?? ""), "–") }, dim("ergebnis", "Anruf-Ergebnis") { z in z.d.art == "ANRUF" ? ergebnisse.first { z.d.text("text").hasPrefix($0) } ?? "sonstiges" : "–" }],
      [anzahl(), verschieden("firmen", "Firmen (verschieden)") { $0.d.text("firmaId") }]))
    l.append(quelle("chancen", "Verkaufschancen", datum: { sonst($0.d.text("erwartetAm"), String($0.d.text("geaendertAm").prefix(10))) }, [dim("phase", "Phase") { chancenPhasen.wort($0.d.text("phase")).l }, dim("auftraggeber", "Firma") { firmaName($0.d.text("firmaId")) }],
      [anzahl(), cent("wert", "Wert", "wertCent"), mass("gewonnen", "Gewonnen") { $0.d.text("phase") == "GEWONNEN" ? 1 : 0 }, mass("quote", "Gewinnquote %", .prozent, .schnitt) { $0.d.text("phase") == "GEWONNEN" ? 100 : $0.d.text("phase") == "VERLOREN" ? 0 : nil }]))
    if istAdmin {
      l.append(quelle("lohn", "Lohnabrechnungen", zeilen: { _, _ in alleZeilen("personaleintraege").filter { $0.d.art == "LOHN" } }, [dim("mitarbeiter", "Mitarbeiter") { name($0.d.text("mitarbeiterId")) }, dim("anstellung", "Anstellung") { anstellung($0.d.text("mitarbeiterId")) }],
        [cent("brutto", "Brutto", "bruttoCent"), cent("netto", "Netto", "nettoCent"), mass("kosten", "Kosten Arbeitgeber", .geld) { $0.d.zahl("kostenCent") ?? Double($0.d.cent("bruttoCent")) }, mass("stunden", "Stunden") { ($0.d.zahl("stunden") ?? 0) / 100 }]))
    }
    l.append(quelle("personalakte", "Personalakte", zeilen: { _, _ in alleZeilen("personaleintraege").filter { $0.d.art != "LOHN" } }, [dim("mitarbeiter", "Mitarbeiter") { name($0.d.text("mitarbeiterId")) }, dim("art", "Art") { sonst(personalEintraege.text($0.d.art), personalEintraege.text("SONSTIGES")) }], [anzahl("Einträge")]))
    if !mails.isEmpty {
      l.append(quelle("mails", "E-Mails (Postfach dieses Macs)", zeilen: { _, _ in mails.map { Quellzeile(d: $0) } }, [dim("richtung", "Richtung") { $0.d.text("richtung") }, dim("konto", "Postfach") { $0.d.text("konto") }, dim("auftraggeber", "Firma") { $0.d.text("firma") }, dim("domain", "Absender-Domain") { $0.d.text("domain") }], [anzahl()]))
    }
    l += zeitQuellenStatistik(quelle, name); l += bestand(quelle, name); return l
  }

  typealias QuellenBau = (String, String, ((Quellzeile) -> String)?, ((String, String) -> [Quellzeile])?, [Gruppierung], [Kennzahl]) -> Quelle
  private func tourQuelle(_ quelle: QuellenBau, _ ag: @escaping (Datensatz) -> String) -> Quelle {
    let e = { (z: Quellzeile) in z.virtuell?.e ?? self.ergebnis(z.d) }, km = { (t: Datensatz) -> Double in guard let a = t.zahl("kmStart"), let b = t.zahl("kmEnde"), b >= a else { return 0 }; return b - a }
    let dauer = { (z: Quellzeile) -> Double? in guard let a = zeitMin(z.d.text("beginn")), let b = zeitMin(z.d.text("ende")), b > a else { return nil }; return Double(b - a) / 60 }
    let gruppen = [dim("auftraggeber", "Auftraggeber") { ag($0.d) }, dim("fahrzeug", "Fahrzeug") { sonst($0.d.text("kennzeichen"), "(ohne)") }, dim("fahrer", "Fahrer") { sonst(self.maName($0.d.text("fahrerId")), "(ohne)") },
      dims("mitarbeiter", "Mitarbeiter (Team)") { team($0.d).map(self.maName).filter { !$0.isEmpty } }, dim("einsatzart", "Einsatzart") { sonst($0.d.text("einsatzart"), "(ohne)") }, dim("tour", "Tour (Nr./Name)") { self.tourGruppe($0.d) },
      dim("abgerechnet", "Abgerechnet") { jaNein($0.virtuell != nil || self.beleg($0.d.text("belegId")) != nil) }, dim("team", "Teamgröße") { "\(team($0.d).count) Personen" }, dim("gewicht", "Gewichtsklasse") { self.gewichtsklasse(self.fahrzeug(kz: $0.d.text("kennzeichen"))) },
      dim("status", "Status") { $0.virtuell != nil ? "Rechnung ohne Tourbezug" : tourStatus.wort($0.d.status).l }, dim("schaden", "Mit Schaden") { jaNein($0.virtuell == nil && !self.schaeden(tour: $0.d).isEmpty) }, dim("ergebnis", "Ergebnis") { e($0).db >= 0 ? "Gewinn" : "Verlust" }]
    let zaehler = [mass("anzahl", "Anzahl Touren") { $0.virtuell == nil ? 1 : 0 }, mass("gefahren", "Gefahrene Touren") { gefahren($0.d) ? 1 : 0 }, verschieden("einsatztage", "Einsatztage") { $0.virtuell == nil ? $0.d.text("datum") : nil },
      mass("personal", "Personaleinsätze") { Double(team($0.d).count) }, mass("schaeden", "Schäden") { $0.virtuell == nil ? Double(self.schaeden(tour: $0.d).count) : 0 }]
    let betraege = [mass("erloes", "Erlös", .geld) { Double(e($0).erloes) }, mass("kosten", "Kosten gesamt", .geld) { Double(e($0).kosten) }, mass("kostenPersonal", "Personalkosten", .geld) { Double(e($0).personal) }, mass("kostenFahrzeug", "Fahrzeugkosten", .geld) { Double(e($0).fahrzeug) },
      mass("kostenSchaden", "Schadenkosten", .geld) { Double(e($0).schaeden) }, mass("db", "Deckungsbeitrag (Gewinn/Verlust)", .geld) { Double(e($0).db) }, mass("dbSchnitt", "Ø Deckungsbeitrag je Tour", .geld, .schnitt) { $0.virtuell == nil ? Double(e($0).db) : nil },
      mass("erloesSchnitt", "Ø Erlös je Tour", .geld, .schnitt) { $0.virtuell == nil ? Double(e($0).erloes) : nil }]
    let rest = [mass("bewertung", "Ø Kundenbewertung (Sterne)", .zahl, .schnitt) { $0.d.zahl("bewertung").flatMap { $0 == 0 ? nil : $0 } }, mass("bewertet", "Bewertete Lieferungen") { $0.d.zahl("bewertung") ?? 0 != 0 ? 1 : 0 }, mass("km", "Kilometer (Fahrtenbuch)") { km($0.d) },
      mass("dauer", "Ø Dauer (Std.)", .zahl, .schnitt, dauer), mass("problem", "Touren mit Problem") { $0.d.status == "PROBLEM" ? 1 : 0 }, mass("unterschrift", "Mit Unterschrift") { self.anlagen($0.d.id).contains { $0.text("anzeigename").hasPrefix("Unterschrift") } ? 1 : 0 }]
    return quelle("touren", "Touren (inkl. Rechnungen ohne Tourbezug)", { $0.d.text("datum") }, { _, _ in
      self.alle("touren").filter { !$0.text("kennzeichen").isEmpty || !team($0).isEmpty || self.ergebnis($0).erloes != 0 }.map { Quellzeile(d: $0) }
        + self.ergebniszeilen("", "9999").filter { $0.tour == nil }.map { Quellzeile(d: Datensatz(["id": .text($0.id), "datum": .text($0.datum), "auftraggeber": .text($0.firma), "name": .text($0.name)]), virtuell: $0) }
    }, gruppen, zaehler + betraege + rest)
  }
  private func gewichtsklasse(_ z: Datensatz?) -> String { let g = z?.cent("zgg") ?? 0; return g == 0 ? "unbekannt" : g <= 3500 ? "bis 3,5 t" : g <= 7500 ? "bis 7,5 t" : "über 7,5 t" }
  private func fallQuelle(_ quelle: QuellenBau) -> Quelle {
    let tour = { (f: Datensatz) in self.satz("touren", f.text("tourId")) }
    let kz = { (f: Datensatz) in self.satz("fahrzeuge", f.text("fahrzeugId"))?.text("kennzeichen") ?? self.fahrzeug(kz: f.text("fahrzeug"))?.text("kennzeichen") ?? f.text("fahrzeug") }
    let leute = { (z: Quellzeile) -> [String] in
      var ids = [z.d.text("fahrerId")] + (tour(z.d).map(team) ?? []); for k in ["fahrer", "beifahrer1", "beifahrer2"] { if let m = self.mitarbeiterNamens(z.d.text(k)) { ids.append(m.id) } }
      return Set(ids).map(self.maName).filter { !$0.isEmpty }
    }
    let gruppen = [dim("status", "Status") { fallStatus.wort($0.d.status).l }, dim("schadensart", "Schadensart") { sonst(schadensarten.text($0.d.text("schadensart")), "Sonstiges") }, dim("auftraggeber", "Auftraggeber") { sonst($0.d.text("auftraggeber"), "(ohne)") }, dim("fahrzeug", "Fahrzeug") { sonst(kz($0.d), "(ohne)") },
      dim("fahrer", "Fahrer") { sonst(sonst(self.maName($0.d.text("fahrerId")), $0.d.text("fahrer")), "(ohne)") }, dims("mitarbeiter", "Mitarbeiter (beteiligt)", leute), dim("tour", "Tour (Nr./Name)") { z in tour(z.d).map(self.tourGruppe) ?? sonst(z.d.text("tour"), "(ohne)") },
      dim("einsatzart", "Einsatzart") { sonst(tour($0.d)?.text("einsatzart") ?? "", "(unbekannt)") }, dim("offen", "Offen/abgeschlossen") { self.fallOffen($0.d) ? "offen" : "abgeschlossen" }, dim("wartetAuf", "Wartet auf") { sonst(fallPartner.text($0.d.text("wartetAuf")), "–") }, dim("ort", "Schadensort") { sonst($0.d.text("schadensort"), "(ohne)") }]
    let tage = { (z: Quellzeile) -> Double? in let a = z.d.text("schadensdatum"), b = z.d.text("meldedatum"); return a.isEmpty || b.isEmpty ? nil : Double(max(0, tageZwischen(a, b))) }
    return quelle("schaeden", "Schadensfälle", { z in [z.d.text("schadensdatum"), z.d.text("meldedatum")].first { !$0.isEmpty } ?? String(z.d.text("erstelltAm").prefix(10)) }, { _, _ in self.alle("faelle").map { Quellzeile(d: $0) } }, gruppen,
      [anzahl("Anzahl Schäden"), mass("offen", "Offene Fälle") { self.fallOffen($0.d) ? 1 : 0 }, cent("forderung", "Forderungen", "forderungCent"), cent("vergleich", "Vergleich/Regulierung", "vergleichCent"), mass("kosten", "Schadenkosten (für uns)", .geld) { Double(self.schadenKosten($0.d)) },
        mass("forderungSchnitt", "Ø Forderung", .geld, .schnitt) { Double($0.d.cent("forderungCent")) }, mass("meldeTage", "Ø Tage bis zur Meldung", .zahl, .schnitt, tage),
        mass("alter", "Ø Alter offener Fälle (Tage)", .zahl, .schnitt) { self.fallOffen($0.d) && !$0.d.text("meldedatum").isEmpty ? Double(tageZwischen($0.d.text("meldedatum"), heute())) : nil }])
  }
  private func einsatzQuelle(_ quelle: QuellenBau, _ name: @escaping (String) -> String, _ ag: @escaping (Datensatz) -> String, _ anstellung: @escaping (String) -> String) -> Quelle {
    let rolle = { (z: Quellzeile) in z.id == z.d.text("fahrerId") ? "Fahrer" : "Beifahrer" }
    let kosten = { (z: Quellzeile) -> Double in
      if let k = self.mitarbeiter(z.id)?.zahl("einsatzKostenCent") { return k }
      let tag = z.d.text("datum"), n = self.einsaetze(z.id, tag, tag).filter(gefahren).count
      return Double(rundeCent(Double(self.tagesKosten(person: z.id, String(tag.prefix(7)))) / Double(max(1, n))))
    }
    return quelle("einsaetze", "Einsätze je Mitarbeiter", { $0.d.text("datum") }, { _, _ in self.alle("touren").filter(gefahren).flatMap { t in team(t).map { Quellzeile(d: t, id: $0) } } },
      [dim("mitarbeiter", "Mitarbeiter") { name($0.id) }, dim("rolle", "Rolle in der Tour", rolle), dim("auftraggeber", "Auftraggeber") { ag($0.d) }, dim("fahrzeug", "Fahrzeug") { $0.d.text("kennzeichen") }, dim("einsatzart", "Einsatzart") { sonst($0.d.text("einsatzart"), "(ohne)") }, dim("anstellung", "Anstellung") { anstellung($0.id) }],
      [anzahl("Einsätze"), verschieden("tage", "Arbeitstage") { $0.id + $0.d.text("datum") }, mass("fahrer", "davon als Fahrer") { rolle($0) == "Fahrer" ? 1 : 0 }, mass("kosten", "Personalkosten", .geld, .summe, kosten),
        mass("db", "Deckungsbeitrag-Anteil", .geld) { (Double(self.ergebnis($0.d).db) / Double(max(1, team($0.d).count)) + 0.5).rounded(.down) }, mass("schaeden", "Schäden auf Touren") { Double(self.schaeden(tour: $0.d).count) }])
  }
  private func belegQuellen(_ quelle: QuellenBau, _ firmaName: @escaping (String) -> String) -> [Quelle] {
    let vorz = { (b: Datensatz) in b.art == "GUTSCHRIFT" ? -1.0 : 1.0 }, datum = { (z: Quellzeile) in z.d.text("datum") }
    let ag = dim("auftraggeber", "Auftraggeber") { firmaName($0.d.text("firmaId")) }, status = dim("status", "Status") { self.marke($0.d).text }
    return [quelle("rechnungen", "Rechnungen", datum, { _, _ in self.alle("belege").filter { ($0.art == "RECHNUNG" && $0.status != "STORNIERT") || ($0.art == "GUTSCHRIFT" && self.umsatz($0) != 0) }.map { Quellzeile(d: $0) } },
      [ag, dim("art", "Art") { artNamen[$0.d.art] ?? "" }, status, dim("mahnstufe", "Mahnstufe") { String($0.d.cent("mahnstufe")) }],
      [anzahl(), mass("netto", "Umsatz netto", .geld) { vorz($0.d) * Double($0.d.summen.netto) }, mass("brutto", "Umsatz brutto", .geld) { vorz($0.d) * Double($0.d.summen.brutto) }, mass("offen", "Offen", .geld) { Double(self.offen($0.d)) }, cent("bezahlt", "Bezahlt", "bezahltCent"),
        mass("ueberfaellig", "Überfällig", .geld) { self.istUeberfaellig($0.d) ? Double(self.offen($0.d)) : 0 },
        mass("zahlTage", "Ø Tage bis zur Zahlung", .zahl, .schnitt) { $0.d.text("bezahltAm").isEmpty || $0.d.text("datum").isEmpty ? nil : Double(tageZwischen($0.d.text("datum"), $0.d.text("bezahltAm"))) }, mass("schnitt", "Ø Rechnungsbetrag (netto)", .geld, .schnitt) { Double($0.d.summen.netto) }]),
      quelle("angebote", "Angebote", datum, { _, _ in self.alle("belege").filter { $0.art == "ANGEBOT" }.map { Quellzeile(d: $0) } }, [ag, status],
        [anzahl(), mass("netto", "Wert netto", .geld) { Double($0.d.summen.netto) }, mass("angenommen", "Angenommen") { $0.d.status == "ANGENOMMEN" ? 1 : 0 }, mass("quote", "Annahmequote %", .prozent, .schnitt) { $0.d.status == "ANGENOMMEN" ? 100 : 0 }])]
  }
  private func zeitQuellenStatistik(_ quelle: QuellenBau, _ name: @escaping (String) -> String) -> [Quelle] {
    let std = { (z: Datensatz) in zeitZaehlt(z) ? Double(zeitDauer(z) ?? 0) / 60 : 0 }, stunden = { (k: String) in { (z: Quellzeile) -> Double? in (z.d.zahl(k) ?? 0) / 60 } }, h = heute(), datum = { (z: Quellzeile) in z.d.text("datum") }
    let bezug = ["fall": "Schadensfall", "firma": "Firma", "fahrzeug": "Fahrzeug", "mitarbeiter": "Mitarbeiter", "tour": "Tour"]
    let status = { (z: Quellzeile) in z.d.wahr("erledigt") ? "erledigt" : !z.d.text("faelligAm").isEmpty && z.d.text("faelligAm") < h ? "überfällig" : "offen" }
    return [quelle("arbeitszeit", "Arbeitszeit (Zeiterfassung)", datum, { _, _ in self.alle("zeiten").filter { self.mitarbeiter($0.text("mitarbeiterId")) != nil }.map { Quellzeile(d: $0) } },
      [dim("mitarbeiter", "Mitarbeiter") { name($0.d.text("mitarbeiterId")) }, dim("quelle", "Herkunft") { zeitQuellen.wort($0.d.text("quelle")).l }, dim("art", "Art") { sonst(zeitArten.text($0.d.art), "Arbeit") }, dim("bestaetigt", "Nachweis") { zeitZaehlt($0.d) ? "bestätigt" : "Entwurf" },
        dim("verstoss", "ArbZG-Verstoß") { jaNein(self.arbzg($0.d.text("mitarbeiterId"), $0.d.text("datum")).contains { $0.farbe == .rot }) }],
      [mass("stunden", "Stunden") { std($0.d) }, verschieden("tage", "Arbeitstage") { $0.d.text("mitarbeiterId") + $0.d.text("datum") }, mass("schnitt", "Ø Stunden je Eintrag", .zahl, .schnitt) { zeitZaehlt($0.d) ? std($0.d) : nil }, mass("pause", "Ø Pause (min)", .zahl, .schnitt) { Double($0.d.cent("pauseMin")) }]),
      quelle("fahrerkarte", "Fahrerkarten (Tachograph)", datum, { _, _ in self.alle("tachotage").map { Quellzeile(d: $0) } },
        [dim("mitarbeiter", "Fahrer") { sonst(self.maName($0.d.text("mitarbeiterId")), $0.d.text("fahrerName")) }, dims("fahrzeug", "Fahrzeug") { sonst($0.d.text("fahrzeuge"), "(ohne)").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }],
        [mass("lenken", "Lenkzeit (Std.)", .zahl, .summe, stunden("fahrMin")), mass("arbeit", "Arbeit (Std.)", .zahl, .summe, stunden("arbeitMin")), mass("bereit", "Bereitschaft (Std.)", .zahl, .summe, stunden("bereitMin")), mass("km", "Kilometer") { $0.d.zahl("km") ?? 0 }, mass("tage", "Tage") { _ in 1 },
          mass("lenkSchnitt", "Ø Lenkzeit je Tag (Std.)", .zahl, .schnitt, stunden("fahrMin"))]),
      quelle("aufgaben", "Aufgaben", { sonst($0.d.text("faelligAm"), String($0.d.text("geaendertAm").prefix(10))) }, { _, _ in self.alle("aufgabenIntern").map { Quellzeile(d: $0) } },
        [dim("zustaendig", "Zuständig") { sonst(self.maName($0.d.text("zustaendigId")), "(niemand)") }, dim("status", "Status", status), dim("prioritaet", "Priorität") { prioritaeten.wort(sonst($0.d.text("prioritaet"), "NORMAL")).l }, dim("bezug", "Bezug") { bezug[$0.d.text("bezugArt")] ?? "ohne" }],
        [anzahl(), mass("erledigt", "Erledigt") { $0.d.wahr("erledigt") ? 1 : 0 }, mass("quote", "Erledigt %", .prozent, .schnitt) { $0.d.wahr("erledigt") ? 100 : 0 }])]
  }
  private func bestand(_ quelle: QuellenBau, _ name: @escaping (String) -> String) -> [Quelle] {
    let alter = { (z: Quellzeile) -> String in let e = z.d.text("erstzulassung"); return e.isEmpty ? "unbekannt" : "\(Int(Double(tageZwischen(e, heute())) / 365.25)) Jahre" }
    return [quelle("firmen", "Firmen (Bestand)", nil, { _, _ in self.alle("auftraggeber").map { Quellzeile(d: $0) } },
      [dim("status", "Status") { sonst(firmenStatus.text($0.d.status), "–") }, dims("schlagwort", "Schlagwort") { let s = self.schlagworte($0.d); return s.isEmpty ? ["(ohne)"] : s }, dim("ort", "Ort") { sonst(self.vonFirma("adressen", $0.d.id).first?.text("ort") ?? "", "(ohne)") }],
      [anzahl("Anzahl Firmen"), mass("kontakte", "Ansprechpartner") { Double(self.vonFirma("ansprechpartner", $0.d.id).count) }, mass("preise", "Preise hinterlegt") { self.vonFirma("preise", $0.d.id).isEmpty ? 0 : 1 }]),
      quelle("personal", "Personal (Bestand)", nil, { _, _ in self.alle("mitarbeiter").map { Quellzeile(d: $0) } },
        [dim("rolle", "Rolle") { sonst(maRollen.text($0.d.text("rolle")), "–") }, dim("anstellung", "Anstellung") { sonst(anstellungen.text($0.d.text("anstellung")), "–") }, dim("aktiv", "Status") { self.aktiv($0.d) ? "aktiv" : "inaktiv" }, dim("monteur", "Monteur") { jaNein($0.d.wahr("monteur")) },
          dims("klasse", "Führerscheinklasse") { let k = teile($0.d.text("fuehrerschein")); return k.isEmpty ? ["(unbekannt)"] : k }],
        [anzahl(), mass("stunden", "Wochenstunden") { $0.d.zahl("wochenstunden") ?? 0 }, mass("urlaub", "Urlaubsanspruch") { $0.d.zahl("urlaubstage") ?? 0 }]),
      quelle("fahrzeuge", "Fahrzeuge (Bestand)", nil, { _, _ in self.alle("fahrzeuge").map { Quellzeile(d: $0) } },
        [dim("art", "Art") { sonst(fahrzeugArten.text($0.d.art), "–") }, dim("status", "Status") { fahrzeugStatus.wort($0.d.status).l }, dim("gewicht", "Gewichtsklasse") { self.gewichtsklasse($0.d) }, dim("kraftstoff", "Kraftstoff") { sonst($0.d.text("kraftstoff"), "(ohne)") }, dim("marke", "Marke") { sonst($0.d.text("marke"), "(ohne)") }, dim("alter", "Alter", alter)],
        [anzahl(), mass("km", "Kilometerstand") { $0.d.zahl("kmStand") ?? 0 }, cent("rate", "Leasingraten / Monat", "leasingRateCent")])]
  }

  // MARK: Rechnen

  private func rechne(_ q: Quelle, _ m: Kennzahl, _ d: Gruppierung, _ d2: Gruppierung?, _ von: String, _ bis: String, _ f: Statistik.Filter?) -> (werte: [String: [String: Double?]], anzahl: Int) {
    var von = von; if m.art == .geld || ["rechnungen", "angebote", "fahrzeugkosten", "lohn"].contains(q.k) { von = max(von, einstellung("finanzAb")) }
    let filter = f.flatMap { f in q.dim(f.dim).map { ($0, f.wert) } }
    let zeilen = q.zeilen(von, bis).filter { z in (q.ohneZeit || { !$0.isEmpty && $0 >= von && $0 <= bis }(q.datum(z))) && filter.map { $0.0.wert(z).contains($0.1) } ?? true }
    struct Topf { var summe = 0.0, n = 0, menge: Set<String> = [] }
    var t: [String: [String: Topf]] = [:]
    for z in zeilen {
      let w = m.wert(z), s = m.schluessel(z); guard w != nil || s != nil else { continue }
      for a in d.wert(z) { for b in d2?.wert(z) ?? [""] { var x = t[a]?[b] ?? Topf(); if let s { x.menge.insert(s) } else { x.summe += w ?? 0; x.n += 1 }; t[a, default: [:]][b] = x } }
    }
    return (t.mapValues { $0.mapValues { m.rechne == .eindeutig ? Double($0.menge.count) : m.rechne == .schnitt ? ($0.n > 0 ? $0.summe / Double($0.n) : nil) : $0.summe } }, zeilen.count)
  }
  /// nil, wenn Quelle, Kennzahl oder Gruppierung nicht zusammenpassen.
  func statistik(_ st: Statistik, _ von: String, _ bis: String, mails: [Datensatz] = []) -> StatistikErgebnis? {
    let alle = quellen(mails: mails); guard let q = alle.first(where: { $0.k == st.q }), let m = q.mass(st.m), let d = q.dim(st.d) else { return nil }
    let a = rechne(q, m, d, q.dim(st.d2), von, bis, st.f), zeit = istZeit(st.d); var r = StatistikErgebnis(); r.art = m.art; r.anzahl = a.anzahl
    if q.dim(st.d2) != nil {
      r.spalten = Set(a.werte.values.flatMap(\.keys)).sorted()
      r.zeilen = a.werte.map { k, w in .init(k: k, wert: r.spalten.reduce(0) { $0 + ((w[$1] ?? nil) ?? 0) }, b: nil, v: nil, werte: r.spalten.map { w[$0] ?? nil }) }.sorted { zeit ? $0.k < $1.k : $0.wert == $1.wert ? deutsch($0.k, $1.k) : $0.wert! > $1.wert! }
    } else {
      var b: [String: [String: Double?]]?
      if let v = st.v, let q2 = alle.first(where: { $0.k == v.q }), let m2 = q2.mass(v.m), let d2 = q2.dim(st.d) { b = rechne(q2, m2, d2, nil, von, bis, st.f).werte; r.bArt = m2.art; r.vArt = v.art == .prozent ? .prozent : m2.art }
      let wb = { (k: String) -> Double? in b.map { ($0[k]?[""] ?? nil) ?? 0 } }
      r.zeilen = a.werte.map { k, w in let x = w[""] ?? nil; return .init(k: k, wert: x, b: wb(k), v: wb(k).flatMap { st.v!.art.rechne($0, x) }, werte: []) }
      r.zeilen += (b ?? [:]).filter { a.werte[$0.key] == nil }.map { .init(k: $0.key, wert: 0, b: $0.value[""] ?? nil, v: nil, werte: []) }
      let nachV = st.folge == .verhaeltnis && b != nil, w = { (z: StatistikErgebnis.Zeile) in (nachV ? z.v : z.wert) ?? -.infinity }
      r.zeilen.sort { zeit && !nachV ? $0.k < $1.k : w($0) == w($1) ? deutsch($0.k, $1.k) : w($0) > w($1) }
      if st.folge == .aufsteigend { r.zeilen.reverse() }
    }
    if st.hoechstens > 0 { r.zeilen = Array(r.zeilen.prefix(st.hoechstens)) }
    return r
  }
  /// Dasselbe als Texttabelle für Ansicht, Druck und CSV; die Summenzeile fehlt bei Durchschnitten.
  func statistikTabelle(_ st: Statistik, _ r: StatistikErgebnis, mails: [Datensatz] = []) -> Tabelle {
    let alle = quellen(mails: mails); guard let q = alle.first(where: { $0.k == st.q }), let m = q.mass(st.m), let d = q.dim(st.d) else { return Tabelle(kopf: [], zeilen: []) }
    if !r.spalten.isEmpty { return Tabelle(kopf: [d.titel] + r.spalten.map { gruppenText(st.d2, $0) } + ["Summe"], zeilen: r.zeilen.map { z in .init(id: z.k, werte: [gruppenText(st.d, z.k)] + z.werte.map { $0 == nil ? "" : wertText(r.art, $0) } + [wertText(r.art, z.wert)], sort: 0) }) }
    var kopf = [d.titel, m.titel], bezug = false
    if let v = st.v, r.zeilen.contains(where: { $0.b != nil }), let m2 = alle.first(where: { $0.k == v.q })?.mass(v.m) { bezug = true; kopf += [m2.titel, "\(m2.titel) \(v.art.titel) \(m.titel)"] }
    var t = Tabelle(kopf: kopf, zeilen: r.zeilen.map { z in .init(id: z.k, werte: [gruppenText(st.d, z.k), wertText(r.art, z.wert)] + (bezug ? [wertText(r.bArt, z.b), wertText(r.vArt, z.v)] : []), sort: 0) })
    if m.rechne != .schnitt, r.zeilen.count > 1 {
      let a = r.zeilen.reduce(0) { $0 + ($1.wert ?? 0) }, b = r.zeilen.reduce(0) { $0 + ($1.b ?? 0) }
      t.zeilen.append(.init(id: "\u{0}summe", werte: ["Summe", wertText(r.art, a)] + (bezug ? [wertText(r.bArt, b), wertText(r.vArt, st.v!.art.rechne(b, a))] : []), sort: 0))
    }
    return t
  }
}

/// Fertige Statistiken nach Thema; jede lässt sich im Baukasten weiter ändern.
public let fertigeStatistiken: [(String, [Statistik])] = {
  func je100(_ titel: String, _ q: String, _ m: String, _ d: String) -> Statistik { Statistik(titel, q, m, d, v: .init("schaeden", "anzahl", .je100)) }
  let touren = [("Touren je Auftraggeber", "auftraggeber"), ("Touren je Monat", "monat"), ("Touren je Wochentag", "wochentag"), ("Touren je Einsatzart", "einsatzart"), ("Touren je Fahrzeug", "fahrzeug")].map { Statistik($0.0, "touren", "gefahren", $0.1) }
  let guv = [("Gewinn/Verlust je Auftraggeber", "auftraggeber"), ("Gewinn/Verlust je Tour (Nr./Name)", "tour"), ("Gewinn/Verlust je Monat", "monat"), ("Gewinn/Verlust je Fahrzeug", "fahrzeug"), ("Gewinn/Verlust je Einsatzart", "einsatzart")].map { Statistik($0.0, "touren", "db", $0.1) }
  return [
    ("Touren", touren + [Statistik("Touren je Auftraggeber und Monat", "touren", "gefahren", "auftraggeber", d2: "monat"), Statistik("Nicht abgerechnete Touren je Auftraggeber", "touren", "gefahren", "auftraggeber", f: .init("abgerechnet", "nein")), Statistik("Touren nach Status", "touren", "anzahl", "status"),
      Statistik("Ø Tourdauer je Auftraggeber", "touren", "dauer", "auftraggeber"), Statistik("Touren mit Problem je Fahrer", "touren", "problem", "fahrer")]),
    ("Schäden", [Statistik("Schäden je Mitarbeiter", "schaeden", "anzahl", "mitarbeiter"), je100("Schäden je 100 Touren je Mitarbeiter", "einsaetze", "anzahl", "mitarbeiter"), Statistik("Schäden je Tour (Nr./Name)", "schaeden", "anzahl", "tour"), je100("Schäden je 100 Touren je Tour (Nr./Name)", "touren", "gefahren", "tour"),
      je100("Schäden je 100 Touren je Fahrzeug", "touren", "gefahren", "fahrzeug"), je100("Schäden je 100 Touren je Auftraggeber", "touren", "gefahren", "auftraggeber"), je100("Schäden je 100 Touren je Einsatzart", "touren", "gefahren", "einsatzart"), Statistik("Schadenkosten je Monat", "schaeden", "kosten", "monat"),
      Statistik("Schäden nach Schadensart", "schaeden", "anzahl", "schadensart"), Statistik("Offene Forderungen nach Status", "schaeden", "forderung", "status", f: .init("offen", "offen")), Statistik("Ø Tage bis zur Schadensmeldung je Auftraggeber", "schaeden", "meldeTage", "auftraggeber")]),
    ("Personal", [Statistik("Arbeitstage je Mitarbeiter", "einsaetze", "tage", "mitarbeiter"), Statistik("Einsätze je Mitarbeiter und Auftraggeber", "einsaetze", "anzahl", "mitarbeiter", d2: "auftraggeber"), Statistik("Krankheitstage je Mitarbeiter", "abwesenheiten", "krank", "mitarbeiter"),
      Statistik("Krankheitstage je Monat", "abwesenheiten", "krank", "monat"), Statistik("Abwesenheiten nach Grund", "abwesenheiten", "tage", "grund"), Statistik("Lohnkosten je Mitarbeiter", "lohn", "kosten", "mitarbeiter"), Statistik("Lohnkosten je Arbeitstag", "einsaetze", "tage", "mitarbeiter", v: .init("lohn", "kosten", .je1)),
      Statistik("Deckungsbeitrag je Arbeitstag je Mitarbeiter", "einsaetze", "tage", "mitarbeiter", v: .init("einsaetze", "db", .je1)), Statistik("Personal nach Führerscheinklasse", "personal", "anzahl", "klasse"), Statistik("Arbeitsstunden je Mitarbeiter", "arbeitszeit", "stunden", "mitarbeiter"),
      Statistik("Arbeitsstunden je Mitarbeiter und Monat", "arbeitszeit", "stunden", "mitarbeiter", d2: "monat"), Statistik("Tage mit ArbZG-Verstoß je Mitarbeiter", "arbeitszeit", "tage", "mitarbeiter", f: .init("verstoss", "ja")), Statistik("Lenkzeit je Fahrer (Fahrerkarte)", "fahrerkarte", "lenken", "mitarbeiter"),
      Statistik("Kilometer je Fahrer (Fahrerkarte)", "fahrerkarte", "km", "mitarbeiter")]),
    ("Gewinn & Verlust", guv + [Statistik("Ø Gewinn je Tour je Auftraggeber", "touren", "dbSchnitt", "auftraggeber"), Statistik("Erlös je Auftraggeber und Monat", "touren", "erloes", "auftraggeber", d2: "monat"), Statistik("Personalkosten je Monat", "touren", "kostenPersonal", "monat")]),
    ("Umsatz & Zahlung", [Statistik("Umsatz je Auftraggeber", "rechnungen", "netto", "auftraggeber"), Statistik("Umsatz je Monat", "rechnungen", "netto", "monat"), Statistik("Umsatz je Tour je Auftraggeber", "touren", "gefahren", "auftraggeber", v: .init("rechnungen", "netto", .je1)),
      Statistik("Ø Tage bis zur Zahlung je Auftraggeber", "rechnungen", "zahlTage", "auftraggeber"), Statistik("Überfällige Beträge je Auftraggeber", "rechnungen", "ueberfaellig", "auftraggeber"), Statistik("Annahmequote der Angebote je Firma", "angebote", "quote", "auftraggeber")]),
    ("Fuhrpark", [Statistik("Fahrzeugkosten je Fahrzeug", "fahrzeugkosten", "kosten", "fahrzeug"), Statistik("Fahrzeugkosten je Fahrzeug und Art", "fahrzeugkosten", "kosten", "fahrzeug", d2: "art"), Statistik("Kosten je Einsatztag je Fahrzeug", "touren", "einsatztage", "fahrzeug", v: .init("fahrzeugkosten", "kosten", .je1)),
      Statistik("Einsatztage je Fahrzeug", "touren", "einsatztage", "fahrzeug"), Statistik("Werkstattkosten je Werkstatt", "fahrzeugkosten", "kosten", "werkstatt"), Statistik("Getankte Liter je Monat", "fahrzeugkosten", "liter", "monat"), Statistik("Kilometer je Fahrzeug (Fahrtenbuch)", "touren", "km", "fahrzeug"),
      Statistik("Lenkzeit je Fahrzeug (Fahrerkarte)", "fahrerkarte", "lenken", "fahrzeug")]),
    ("Organisation", [Statistik("Offene Aufgaben je Zuständigem", "aufgaben", "anzahl", "zustaendig", f: .init("status", "offen")), Statistik("Erledigungsquote je Zuständigem", "aufgaben", "quote", "zustaendig")]),
    ("Vertrieb", [Statistik("Kontakte je Firma", "kontakte", "anzahl", "auftraggeber"), Statistik("Anruf-Ergebnisse", "kontakte", "anzahl", "ergebnis", f: .init("art", "Anruf")), Statistik("Kontakte je Monat und Art", "kontakte", "anzahl", "monat", d2: "art"),
      Statistik("Verkaufschancen nach Phase (Wert)", "chancen", "wert", "phase"), Statistik("Firmen nach Status", "firmen", "anzahl", "status"), Statistik("E-Mails je Firma", "mails", "anzahl", "auftraggeber")]),
  ]
}()
