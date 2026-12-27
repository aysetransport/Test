import AyseKern
import SwiftUI

/// Karten der Übersicht; Reihenfolge und Auswahl merkt sich dieser Mac.
enum Karte: String, CaseIterable, Identifiable {
  case zahlen = "Kennzahlen", geburtstag = "Geburtstage", vorschlaege = "Vorschläge", touren = "Touren heute und morgen", fristen = "Termine und Fristen", aufgaben = "Aufgaben", vertrieb = "Vertrieb", ziel = "Monatsziel", notizen = "Notizblock"
  var id: String { rawValue }
  /// Alle Karten in der gemerkten Reihenfolge; „-“ davor heißt ausgeblendet.
  static func lies(_ s: String) -> [(karte: Karte, an: Bool)] {
    let l = s.split(separator: ",").compactMap { t in Karte(rawValue: String(t.hasPrefix("-") ? t.dropFirst() : t)).map { (karte: $0, an: !t.hasPrefix("-")) } }
    return l + allCases.filter { k in !l.contains { $0.karte == k } }.map { ($0, true) }
  }
  static func schreibe(_ l: [(karte: Karte, an: Bool)]) -> String { l.map { ($0.an ? "" : "-") + $0.karte.rawValue }.joined(separator: ",") }
}
struct UebersichtAnsicht: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @AppStorage("uebersicht") private var karten = ""
  @AppStorage("notizblock") private var notizen = ""
  @State private var schnell = ""
  var body: some View {
    Form { ForEach(Karte.lies(karten).filter(\.an).map(\.karte)) { karte($0) } }
      .formStyle(.grouped).navigationTitle("Übersicht")
      .toolbar {
        Button("Notfall", systemImage: "sos") { ansicht.oeffneBogen { NotfallBogen() } }.help("Notrufnummern und Unfall-Checkliste")
        Menu { Button("Tagesbriefing kopieren") { ansicht.kopiere(stand.tagesbriefing()) }; Button("Tagesbriefing per WhatsApp …") { whatsapp("", stand.tagesbriefing()) }; Divider(); Button("Datenqualität prüfen …") { ansicht.oeffneBogen { DatenqualitaetBogen() } }; Button("Übersicht anpassen …") { ansicht.oeffneBogen { KartenBogen() } } } label: { Label("Weitere Aktionen", systemImage: "ellipsis.circle") }
      }
  }
  @ViewBuilder private func karte(_ k: Karte) -> some View {
    let h = heute()
    switch k {
    case .zahlen:
      let touren = stand.touren(am: h), offen = stand.alle("belege").filter(stand.istOffen)
      Section {
        LazyVGrid(columns: Array(repeating: GridItem(spacing: 10), count: 3), spacing: 10) {
          knopf(.touren) { Kachel(titel: "Touren heute", wert: "\(touren.count)") }
          knopf(.faelle) { Kachel(titel: "Offene Schadensfälle", wert: "\(stand.faelle(.offen).count)") }
          knopf(.belege(.offen)) { Kachel(titel: "Offene Rechnungen", wert: geld(offen.reduce(0) { $0 + stand.offen($1) })) }
          knopf(.belege(.ueberfaellig)) { let u = offen.filter(stand.istUeberfaellig); Kachel(titel: "Überfällig (\(u.count))", wert: geld(u.reduce(0) { $0 + stand.offen($1) }), farbe: u.isEmpty ? .primary : Farbe.rot.farbe) }
          Kachel(titel: "Umsatz Monat (netto)", wert: geld(stand.umsatzMonat()))
          knopf(.personal) { Kachel(titel: "Heute abwesend", wert: "\(stand.aktivesPersonal.filter { stand.abwesend($0.id, h) != nil }.count)") }
        }
      }
    case .geburtstag:
      let l = stand.aktivesPersonal.filter { !$0.text("geburtstag").isEmpty && $0.text("geburtstag").suffix(5) == h.suffix(5) }
      if !l.isEmpty { Section("Heute Geburtstag") { ForEach(l) { m in HStack { Label(m.text("name"), systemImage: "gift"); Spacer(); if !m.text("telefon").isEmpty { Button("WhatsApp-Gruß") { whatsapp(m.text("telefon"), "Alles Gute zum Geburtstag, \(stand.vorname(m))! 🎂 Danke für deinen Einsatz – das ganze Team wünscht dir einen schönen Tag.") } } } } } }
    case .vorschlaege: Vorschlaege(hoechstens: 5)
    case .touren:
      let l = stand.touren(am: h).filter { $0.status != "STORNIERT" }, morgen = stand.touren(am: plusTage(h, 1)).filter { $0.status != "STORNIERT" }, dabei = Set(l.flatMap(team)), frei = stand.aktivesPersonal.filter { !dabei.contains($0.id) && stand.abwesend($0.id, h) == nil }, weg = stand.aktivesPersonal.filter { stand.abwesend($0.id, h) != nil }
      Section("Touren") {
        ForEach(l.prefix(12)) { t in Button { ansicht.zeigeTour(t) } label: { Zeile(titel: stand.tourText(t), rechts: t.text("kennzeichen"), unten: team(t).map(stand.maName).joined(separator: ", "), marke: (tourStatus.wort(t.status).l, tourStatus.wort(t.status).farbe)) }.buttonStyle(.plain) }
        if l.isEmpty { Text("Heute keine Touren.").foregroundStyle(.secondary) }
        LabeledContent("Frei (\(frei.count))", value: frei.map(stand.vorname).joined(separator: ", ")); if !weg.isEmpty { LabeledContent("Abwesend (\(weg.count))", value: weg.map(stand.vorname).joined(separator: ", ")) }
        LabeledContent("Morgen") { Button("\(morgen.count) Tour\(morgen.count == 1 ? "" : "en")" + (morgen.contains { $0.text("fahrerId").isEmpty } ? ", \(morgen.filter { $0.text("fahrerId").isEmpty }.count) ohne Fahrer" : "")) { ansicht.tag = plusTage(h, 1); ansicht.bereich = .touren }.buttonStyle(.link) }
      }
    case .fristen:
      let t = stand.termine().filter { $0.ziel != .aufgabe }, spaet = t.filter { $0.datum < h }, jetzt = t.filter { $0.datum == h }, bald = t.filter { $0.datum > h && $0.datum <= plusTage(h, 14) }
      if !spaet.isEmpty { Section("Überfällig (\(spaet.count))") { ForEach(spaet) { TerminZeile(t: $0) } } }
      Section("Heute, \(datumMitTag(h))") { if jetzt.isEmpty { Text("Nichts fällig.").foregroundStyle(.secondary) }; ForEach(jetzt) { TerminZeile(t: $0) } }
      if !bald.isEmpty { Section("Nächste 14 Tage") { ForEach(bald) { TerminZeile(t: $0) } } }
    case .aufgaben:
      let l = stand.aufgaben(erledigt: false)
      Section("Aufgaben (\(l.count))") {
        TextField("Neue Aufgabe", text: $schnell, prompt: Text("z. B. „TÜV RS-AT 100 morgen @Ali“")).onSubmit { let t = schnell.trimmingCharacters(in: .whitespaces); if !t.isEmpty { stand.schnelleAufgabe(t); schnell = "" } }
        ForEach(l.prefix(6)) { a in HStack { Toggle("Erledigt", isOn: Binding(get: { a.wahr("erledigt") }, set: { stand.erledige(a, $0) })).labelsHidden().toggleStyle(.checkbox).accessibilityLabel("\(a.text("titel")) erledigt"); Button { ansicht.zeige(.aufgaben, a.id) } label: { Zeile(titel: a.text("titel"), rechts: a.text("faelligAm").isEmpty ? "" : datumMitTag(a.text("faelligAm")), unten: stand.maName(a.text("zustaendigId"))) }.buttonStyle(.plain) } }
      }
    case .vertrieb:
      let liste = stand.anrufliste(), chancen = stand.alle("chancen").filter { !["GEWONNEN", "VERLOREN"].contains($0.text("phase")) }, still = stand.firmen.filter(stand.langeKeinKontakt).count
      Section("Vertrieb") {
        Kacheln { knopf(.firmen) { Kachel(titel: "Interessenten", wert: "\(stand.firmen.filter { $0.status == "INTERESSENT" }.count)") }; Kachel(titel: "Offene Chancen (\(chancen.count))", wert: geld(chancen.reduce(0) { $0 + $1.cent("wertCent") })); Kachel(titel: "Angebote offen", wert: "\(stand.belege(.angebote).filter { $0.status == "OFFEN" }.count)"); knopf(.firmen) { Kachel(titel: "Lange kein Kontakt", wert: "\(still)") } }
        if let f = liste.first { Button("Anrufliste starten (\(liste.count)) …") { ansicht.oeffneBogen { AnrufBogen(f: f, rest: Array(liste.dropFirst())) } } }
      }
    case .ziel:
      let ziel = rundeCent((mengeLesen(stand.einstellung("umsatzZiel")) ?? 0) * 100)
      if ziel > 0 {
        let ist = stand.umsatzMonat(), tage = Int(monatsEnde(String(h.prefix(7))).suffix(2)) ?? 30, soll = rundeCent(Double(Int(h.suffix(2)) ?? 1) / Double(tage) * 100), p = max(0, rundeCent(Double(ist) / Double(ziel) * 100))
        Section("Monatsziel \(geld(ziel))") { ProgressView(value: Double(min(100, p)), total: 100).tint(p >= soll ? .green : .orange); Text("\(p) % erreicht (\(geld(ist))) · nach Kalender wären \(soll) % im Plan · " + (ist < ziel ? "fehlen \(geld(ziel - ist))" : "geschafft")).font(.callout).foregroundStyle(.secondary) }
      }
    case .notizen: Section("Notizblock") { TextField("Notizen", text: $notizen, prompt: Text("Schnelle Notizen, bleiben auf diesem Mac"), axis: .vertical).labelsHidden().lineLimit(3...10) }
    }
  }
  private func knopf(_ b: Bereich, @ViewBuilder _ v: () -> some View) -> some View { Button { ansicht.bereich = b } label: { v() }.buttonStyle(.plain) }
}
/// Was sich aus den Daten als Nächstes ergibt; ein Klick macht eine Aufgabe daraus.
struct Vorschlaege: View {
  let hoechstens: Int
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let l = stand.vorschlaege()
    if !l.isEmpty {
      Section("Vorschläge (\(l.count))") {
        ForEach(l.prefix(hoechstens)) { v in
          HStack {
            Zeile(titel: v.titel, rechts: datumText(v.datum), unten: v.text)
            if let z = ziel(v) { Button("Öffnen") { ansicht.oeffne(z, stand) } }
            if stand.aufgaben(erledigt: false).contains(where: { $0.text("titel") == v.titel }) { Image(systemName: "checkmark").foregroundStyle(.secondary).help("Steht schon in den Aufgaben").accessibilityLabel("Steht schon in den Aufgaben") }
            else { Button("Als Aufgabe", systemImage: "plus") { stand.merke("aufgabenIntern", stand.aufgabe(aus: v)) }.labelStyle(.iconOnly).help("Als Aufgabe anlegen") }
          }
        }
        if l.count > hoechstens, hoechstens < 30 { Button("Alle ansehen …") { ansicht.oeffneBogen { Einblick(titel: "Vorschläge", breite: 720) { Vorschlaege(hoechstens: 60) } } } }
      }
    }
  }
  private func ziel(_ v: Vorschlag) -> Treffer.Ziel? { guard !v.bezug.isEmpty else { return nil }; switch v.art { case "firma": return .firma(v.bezug); case "fall": return .fall(v.bezug); case "mitarbeiter": return .person(v.bezug); case "fahrzeug": return .fahrzeug(v.bezug); case "tour": return .tour(v.bezug); default: return nil } }
}
struct KartenBogen: View {
  @AppStorage("uebersicht") private var karten = ""
  var body: some View {
    let l = Karte.lies(karten)
    Einblick(titel: "Übersicht anpassen", breite: 460) {
      ForEach(l.indices, id: \.self) { i in
        HStack {
          Toggle(l[i].karte.rawValue, isOn: Binding(get: { l[i].an }, set: { var n = l; n[i].an = $0; karten = Karte.schreibe(n) })).toggleStyle(.checkbox); Spacer()
          Button("Nach oben", systemImage: "chevron.up") { var n = l; n.swapAt(i, i - 1); karten = Karte.schreibe(n) }.disabled(i == 0); Button("Nach unten", systemImage: "chevron.down") { var n = l; n.swapAt(i, i + 1); karten = Karte.schreibe(n) }.disabled(i == l.count - 1)
        }.labelStyle(.iconOnly)
      }
    }
  }
}
struct DatenqualitaetBogen: View {
  @Environment(Stand.self) private var stand
  var body: some View {
    let l = stand.datenqualitaet()
    Einblick(titel: "Datenqualität") {
      if l.isEmpty { Label("Alles sauber.", systemImage: "checkmark.circle") }
      ForEach(l, id: \.titel) { g in DisclosureGroup("\(g.titel) (\(g.l.count))") { Text(g.l.prefix(40).joined(separator: "\n") + (g.l.count > 40 ? "\n…" : "")).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) } }
    }
  }
}
struct NotfallBogen: View {
  var t: Datensatz?
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let z = t.flatMap { stand.fahrzeug(kz: $0.text("kennzeichen")) }, dispo = stand.einstellung("dispoTelefon"), panne = stand.einstellung("pannenhilfe")
    Einblick(titel: "Notfall", breite: 480) {
      nummer("Rettung und Feuerwehr", "112"); nummer("Polizei", "110"); if !dispo.isEmpty { nummer("Disposition", dispo) }; if !panne.isEmpty { nummer("Pannenhilfe", panne) }
      if dispo.isEmpty || panne.isEmpty { Text("Disposition und Pannenhilfe lassen sich unter Einstellungen → Betrieb eintragen.").font(.caption).foregroundStyle(.secondary) }
      if let z, !z.text("versicherung").isEmpty { LabeledContent("Versicherung \(z.text("kennzeichen"))", value: zeile([z.text("versicherung"), z.text("versicherungsNr")])) }
      Button("Unfall-Checkliste …", systemImage: "list.clipboard") { let t = t; ansicht.oeffneBogen { UnfallBogen(t: t) } }
    }
  }
  private func nummer(_ n: String, _ t: String) -> some View { LabeledContent(ui(n)) { Button(t) { rufeAn(t) }.buttonStyle(.link).font(.title3.monospacedDigit()) } }
}
struct UnfallBogen: View {
  var t: Datensatz?
  @State private var tour = ""
  @State private var fertig: Set<Int> = []
  @State private var ort = ""
  @State private var gegner = ""
  @State private var zeugen = ""
  @State private var was = ""
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    Bogen(titel: "Unfall-Checkliste", knopf: "Schaden melden …", breite: 600, ok: melde) {
      Section { ForEach(unfallSchritte.indices, id: \.self) { i in Toggle(ui(unfallSchritte[i]), isOn: Binding(get: { fertig.contains(i) }, set: { if $0 { fertig.insert(i) } else { fertig.remove(i) } })).toggleStyle(.checkbox) } }
      Picker("Tour", selection: $tour) { Text("keine").tag(""); ForEach(stand.touren(am: heute())) { Text(zeile([$0.text("kennzeichen"), stand.tourText($0)])).tag($0.id) } }
      TextField("Wo ist es passiert?", text: $ort); TextField("Unfallgegner: Name, Kennzeichen, Versicherung", text: $gegner, axis: .vertical); TextField("Zeugen (Name, Telefon)", text: $zeugen); TextField("Was ist passiert?", text: $was, axis: .vertical).lineLimit(2...6)
    }.frame(maxHeight: 700).onAppear { tour = t?.id ?? "" }
  }
  private func melde() {
    let t = stand.satz("touren", tour), text = zeile(["Verkehrsunfall", was, gegner.isEmpty ? "" : "Unfallgegner: " + gegner, zeugen.isEmpty ? "" : "Zeugen: " + zeugen, "Checkliste: \(fertig.count)/\(unfallSchritte.count) erledigt"], "\n")
    stand.dringend("Unfall\(t.map { " " + $0.text("kennzeichen") } ?? ""): Versicherung melden, Fotos prüfen", t.map { ("tour", $0.id) } ?? ("", ""))
    var f = t.map { stand.neuerFall(tour: $0) } ?? stand.neuerFall(); f.setze("schadensdatum", heute()); f.setze("schadensort", ort); f.setze("beschreibung", text); let neu = f; ansicht.oeffneBogen { FallBogen(f: neu) }
  }
}
struct KontrolleBogen: View {
  let z: Datensatz; var t: Datensatz?; var wer = ""
  @State private var maengel: [String: String] = [:]
  @State private var fotos: [URL] = []
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  var body: some View {
    let p = stand.kontrollpunkte(tour: t)
    Bogen(titel: "Abfahrtskontrolle \(z.text("kennzeichen"))", knopf: "Sichern", breite: 560, ok: {
      do { for u in fotos { try stand.legeAnlage(z.id, name: u.lastPathComponent, daten: try Data(contentsOf: u), vorspann: "Foto Mangel – ") } } catch { ansicht.meldung = error.localizedDescription; return }
      stand.speichereKontrolle(z, maengel: p.compactMap { k in maengel[k].map { zeile([k, $0.trimmingCharacters(in: .whitespaces)], ": ") } }, wer: wer); zu()
    }) {
      ForEach(p, id: \.self) { k in
        Picker(ui(k), selection: Binding(get: { maengel[k] != nil }, set: { maengel[k] = $0 ? "" : nil })) { Text("in Ordnung").tag(false); Text("Mangel").tag(true) }.pickerStyle(.segmented)
        if maengel[k] != nil { TextField("Was ist nicht in Ordnung?", text: Binding(get: { maengel[k] ?? "" }, set: { maengel[k] = $0 })) }
      }
      HStack { Button("Fotos vom Mangel …", systemImage: "photo") { fotos += waehleDateien([.image]) }; if !fotos.isEmpty { Text("\(fotos.count) Foto\(fotos.count == 1 ? "" : "s")").foregroundStyle(.secondary); Button("Entfernen") { fotos = [] } } }
      if !maengel.isEmpty { Text("Mängel kommen in die Fahrzeugakte und als dringende Aufgabe auf die Liste.").font(.caption).foregroundStyle(.secondary) }
    }.frame(maxHeight: 700)
  }
}
