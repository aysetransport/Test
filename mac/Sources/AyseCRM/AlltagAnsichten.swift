import AyseKern
import SwiftUI

// Übersicht, Kalender, Aufgaben und Lager

private extension Ansicht {
  func oeffne(_ t: Termin) { zeige([.fall: .faelle, .firma: .firmen, .fahrzeug: .fuhrpark, .mitarbeiter: .personal, .aufgabe: .aufgaben][t.ziel] ?? .uebersicht, t.satz) }
}
struct TerminZeile: View {
  let t: Termin
  @Environment(Ansicht.self) private var ansicht
  var body: some View { Button { ansicht.oeffne(t) } label: { Zeile(titel: t.titel, rechts: datumMitTag(t.datum), unten: t.zusatz) }.buttonStyle(.plain) }
}
struct UebersichtAnsicht: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let h = heute(), t = stand.termine(), touren = stand.touren(am: h), offen = stand.alle("belege").filter(stand.istOffen), bis = plusTage(h, 14)
    Form {
      Section {
        LazyVGrid(columns: Array(repeating: GridItem(spacing: 10), count: 3), spacing: 10) {
          knopf(.touren) { Kachel(titel: "Touren heute", wert: "\(touren.count)") }
          knopf(.faelle) { Kachel(titel: "Offene Schadensfälle", wert: "\(stand.faelle(.offen).count)") }
          knopf(.belege(.offen)) { Kachel(titel: "Offene Rechnungen", wert: geld(offen.reduce(0) { $0 + stand.offen($1) })) }
          knopf(.belege(.ueberfaellig)) { let u = offen.filter(stand.istUeberfaellig); Kachel(titel: "Überfällig (\(u.count))", wert: geld(u.reduce(0) { $0 + stand.offen($1) }), farbe: u.isEmpty ? .primary : Farbe.rot.farbe) }
          Kachel(titel: "Umsatz Monat (netto)", wert: geld(stand.alle("belege").filter { $0.text("datum").hasPrefix(h.prefix(7)) }.reduce(0) { $0 + stand.umsatz($1) }))
          knopf(.personal) { Kachel(titel: "Heute abwesend", wert: "\(stand.aktivesPersonal.filter { stand.abwesend($0.id, h) != nil }.count)") }
        }
      }
      let spaet = t.filter { $0.datum < h }, jetzt = t.filter { $0.datum == h }, bald = t.filter { $0.datum > h && $0.datum <= bis }
      if !spaet.isEmpty { Section("Überfällig (\(spaet.count))") { ForEach(spaet) { TerminZeile(t: $0) } } }
      Section("Heute, \(datumMitTag(h))") { if jetzt.isEmpty { Text("Nichts fällig.").foregroundStyle(.secondary) }; ForEach(jetzt) { TerminZeile(t: $0) } }
      if !bald.isEmpty { Section("Nächste 14 Tage") { ForEach(bald) { TerminZeile(t: $0) } } }
    }.formStyle(.grouped).navigationTitle("Übersicht")
  }
  private func knopf(_ b: Bereich, @ViewBuilder _ v: () -> some View) -> some View { Button { ansicht.bereich = b } label: { v() }.buttonStyle(.plain) }
}

struct KalenderAnsicht: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @State private var monat = String(heute().prefix(7))
  var body: some View {
    let start = montag(monat + "-01"), termine = Dictionary(grouping: stand.termine(), by: \.datum), wochen = (tageZwischen(start, monatsEnde(monat)) / 7) + 1
    VStack(spacing: 10) {
      HStack { MonatWahl(monat: $monat); Button("Heute") { monat = String(heute().prefix(7)); ansicht.tag = heute() }; Spacer() }
      HStack(spacing: 1) { ForEach(0..<7, id: \.self) { Text(wochentag(plusTage(start, $0))).font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity) } }
      Grid(horizontalSpacing: 4, verticalSpacing: 4) { ForEach(0..<wochen, id: \.self) { w in GridRow { ForEach(0..<7, id: \.self) { i in feld(plusTage(start, w * 7 + i), termine) } } } }
      Divider()
      List {
        Section(datumMitTag(ansicht.tag) + (stand.feiertag(ansicht.tag).isEmpty ? "" : " · " + stand.feiertag(ansicht.tag))) {
          let l = termine[ansicht.tag] ?? [], touren = stand.touren(am: ansicht.tag), weg = stand.aktivesPersonal.compactMap { m in stand.abwesend(m.id, ansicht.tag).map { (m, $0) } }
          ForEach(l) { TerminZeile(t: $0) }
          ForEach(touren) { t in Button { ansicht.zeigeTour(t) } label: { Label(stand.tourText(t), systemImage: "map") }.buttonStyle(.plain) }
          ForEach(weg, id: \.0.id) { m, a in Label("\(m.text("name")): \(a.text("grund"))", systemImage: "person.slash").foregroundStyle(.secondary) }
          if l.isEmpty && touren.isEmpty && weg.isEmpty { Text("Keine Einträge").foregroundStyle(.secondary) }
        }
      }.listStyle(.inset).frame(minHeight: 160)
    }.padding(16).navigationTitle("Kalender").onAppear { monat = String(ansicht.tag.prefix(7)) }
  }
  private func feld(_ tag: String, _ termine: [String: [Termin]]) -> some View {
    let drin = tag.hasPrefix(monat), n = stand.touren(am: tag).count, t = termine[tag] ?? [], frei = stand.feiertag(tag)
    return Button { ansicht.tag = tag } label: {
      VStack(alignment: .leading, spacing: 2) {
        Text("\(Int(tag.suffix(2)) ?? 0)").fontWeight(tag == heute() ? .bold : .regular).padding(.horizontal, tag == heute() ? 6 : 0).background(tag == heute() ? Color.accentColor : .clear, in: Capsule()).foregroundStyle(tag == heute() ? .white : frei.isEmpty && wochentagNr(tag) != 0 ? .primary : Farbe.rot.farbe)
        if n > 0 { Text("\(n) Tour\(n == 1 ? "" : "en")").font(.caption).foregroundStyle(.secondary) }
        if !t.isEmpty { Text("\(t.count) Termin\(t.count == 1 ? "" : "e")").font(.caption).foregroundStyle((tag < heute() ? Farbe.rot : .gelb).farbe) }
        Spacer(minLength: 0)
      }.lineLimit(1).padding(6).frame(maxWidth: .infinity, minHeight: 58, alignment: .topLeading).background(tag == ansicht.tag ? AnyShapeStyle(Color.accentColor.opacity(0.18)) : AnyShapeStyle(.quaternary.opacity(0.4)), in: RoundedRectangle(cornerRadius: 6)).opacity(drin ? 1 : 0.45)
    }.buttonStyle(.plain).help(frei).accessibilityLabel("\(datumMitTag(tag)), \(n) Touren, \(t.count) Termine")
  }
}

struct AufgabenAnsicht: View {
  enum Filter: String, CaseIterable { case offen = "Offen", ueberfaellig = "Überfällig", heute = "Heute", woche = "Woche", ohne = "Ohne Zuständige", erledigt = "Erledigt" }
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @State private var filter = Filter.offen
  @State private var schnell = ""
  var body: some View {
    @Bindable var ansicht = ansicht
    let h = heute(), l = stand.aufgaben(erledigt: filter == .erledigt).filter { a in
      let d = a.text("faelligAm"); if !ansicht.suche.isEmpty, !(a.text("titel") + a.text("text") + stand.maName(a.text("zustaendigId"))).localizedCaseInsensitiveContains(ansicht.suche) { return false }
      switch filter { case .offen, .erledigt: return true; case .ueberfaellig: return !d.isEmpty && d < h; case .heute: return d == h; case .woche: return !d.isEmpty && d <= plusTage(montag(h), 6); case .ohne: return a.text("zustaendigId").isEmpty }
    }
    VStack(spacing: 0) {
      HStack {
        TextField("Neue Aufgabe, z. B. „TÜV RS-AT 100 morgen @Ali“", text: $schnell).textFieldStyle(.roundedBorder).onSubmit { let t = schnell.trimmingCharacters(in: .whitespaces); if !t.isEmpty { stand.schnelleAufgabe(t); schnell = "" } }
        Picker("Anzeigen", selection: $filter) { ForEach(Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.labelsHidden().fixedSize()
      }.padding(12)
      List(selection: $ansicht.satz) {
        ForEach(l) { a in
          HStack(alignment: .top) {
            Toggle("Erledigt", isOn: Binding(get: { a.wahr("erledigt") }, set: { stand.erledige(a, $0) })).labelsHidden().toggleStyle(.checkbox).accessibilityLabel("\(a.text("titel")) erledigt")
            Zeile(titel: a.text("titel"), rechts: a.text("faelligAm").isEmpty ? "" : datumMitTag(a.text("faelligAm")), unten: zeile([stand.maName(a.text("zustaendigId")), stand.bezugText(a), a.text("text")]), marke: a.text("prioritaet") == "HOCH" ? ("Hoch", .rot) : !a.wahr("erledigt") && !a.text("faelligAm").isEmpty && a.text("faelligAm") < h ? ("Überfällig", .rot) : nil)
          }.tag(a.id)
          .contextMenu { Button("Bearbeiten …") { bearbeite(a) }; Button("Löschen …", role: .destructive) { loesche(a) } }
        }
      }.overlay { if l.isEmpty { Leer(titel: "Keine Aufgaben", bild: "checklist").allowsHitTesting(false) } }
    }
    .searchable(text: $ansicht.suche, prompt: "Aufgabe, Person").navigationTitle("Aufgaben")
    .toolbar {
      let a = ansicht.satz.flatMap { stand.satz("aufgabenIntern", $0) }
      Button("CSV", systemImage: "tablecells") { ansicht.sichereCsv("Aufgaben_\(h)", stand.aufgabenCsv()) }
      Button("Löschen", systemImage: "trash") { if let a { loesche(a) } }.disabled(a == nil)
      Button("Bearbeiten", systemImage: "pencil") { if let a { bearbeite(a) } }.disabled(a == nil)
      Button("Neu", systemImage: "plus") { bearbeite(stand.neueAufgabe()) }
    }
  }
  private func loesche(_ a: Datensatz) { ansicht.frage("Aufgabe löschen?", "„\(a.text("titel"))“ verschwindet auf allen Geräten.", "Löschen") { stand.entferne("aufgabenIntern", a); ansicht.satz = nil } }
  private func bearbeite(_ a: Datensatz) { ansicht.oeffneBogen { AufgabeBogen(a: a) } }
}
struct AufgabeBogen: View {
  let a: Datensatz
  @Environment(Stand.self) private var stand
  var body: some View {
    SatzBogen(a.text("titel").isEmpty ? "Neue Aufgabe" : "Aufgabe", [Abschnitt("Aufgabe", [Feld("titel", "Was ist zu tun?", pflicht: true), Feld("text", "Details", .lang, hilfe: "„Wiederholung: wöchentlich“ legt die nächste an"), Feld("faelligAm", "Fällig am", .datum), Feld("prioritaet", "Priorität", .wahl(prioritaeten))])], a) { stand.merke("aufgabenIntern", stand.speichereGeaendertes("aufgabenIntern", vorher: a, $0)) } zusatz: { $d in
      Picker("Zuständig", selection: Binding(get: { d.text("zustaendigId") }, set: { d.setze("zustaendigId", $0) })) { Text("niemand").tag(""); ForEach(stand.aktivesPersonal) { Text($0.text("name")).tag($0.id) } }
      if !stand.bezugText(d).isEmpty { LabeledContent("Bezug", value: stand.bezugText(d)) }
    }
  }
}

struct LagerAnsicht: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @State private var bestand = true
  @State private var am = heute()
  var body: some View {
    @Bindable var ansicht = ansicht
    let l = stand.lager(im: bestand).filter { x in ansicht.suche.isEmpty || [x.text("artikel"), x.text("kunde"), x.text("platz"), stand.firma(x.text("firmaId"))?.text("name") ?? ""].contains { $0.localizedCaseInsensitiveContains(ansicht.suche) } }
    Geteilt {
      List(selection: $ansicht.satz) {
        Picker("Anzeigen", selection: $bestand) { Text("Im Lager").tag(true); Text("Ausgelagert").tag(false) }.pickerStyle(.segmented).labelsHidden().selectionDisabled()
        ForEach(l) { x in Zeile(titel: x.text("artikel"), rechts: x.text("platz").isEmpty ? "ohne Platz" : x.text("platz"), unten: zeile([stand.firma(x.text("firmaId"))?.text("name") ?? "", x.text("kunde"), "\(stand.lagerTage(x)) Tage"])).tag(x.id) }
      }.overlay { if l.isEmpty { Leer(titel: "Nichts im Lager", bild: "shippingbox").allowsHitTesting(false) } }
    } rechts: {
      if let x = ansicht.satz.flatMap({ stand.satz("lager", $0) }) {
        Form {
          Kopf(titel: x.text("artikel")); LabeledContent("Auftraggeber", value: stand.firma(x.text("firmaId"))?.text("name") ?? "–")
          FelderAnzeige(abschnitte: [Abschnitt("Ware", lagerFelder + [Feld("ausgang", "Ausgang", .datum), Feld("abgerechnetBis", "Lagergeld abgerechnet bis", .datum)])], d: x, ohne: ["artikel"])
          LabeledContent("Im Lager", value: "\(stand.lagerTage(x)) Tage")
          if x.status != "AUSGELAGERT" {
            Section("Auslagern") {
              TagWahl(titel: "Am", tag: $am)
              HStack { Button("Auslagern") { stand.lagereAus(x, am: am, mitTour: false) }; Button("Auslagern und Tour anlegen") { stand.lagereAus(x, am: am, mitTour: true); if let t = stand.satz("lager", x.id).flatMap({ stand.satz("touren", $0.text("tourId")) }) { ansicht.zeigeTour(t) } } }.disabled(am < x.text("eingang"))
            }
          }
          AnlagenTeil(id: x.id)
          HStack { DruckMenue(titel: "Etikett", name: "Etikett_\(x.text("artikel"))") { stand.lagerEtiketten([x]) }.fixedSize(); Button("Bearbeiten …") { ansicht.oeffneBogen { LagerBogen(x: x) } }; Spacer(); Button("Löschen …", role: .destructive) { ansicht.frage("Lagereintrag löschen?", "Das gilt auf allen Geräten.", "Löschen") { stand.loescheLager(x); ansicht.satz = nil } } }
        }.formStyle(.grouped)
      } else {
        let da = stand.lager(im: true), v = da.reduce(0) { $0 + $1.cent("volumenL") }, kap = mengeLesen(stand.einstellung("lagerKapazitaet"))
        VStack { Kacheln { Kachel(titel: "Einträge", wert: "\(da.count)"); Kachel(titel: "Volumen" + (kap.map { " von \(zahlText($0)) m³" } ?? ""), wert: dezimal(Double(v) / 1000) + " m³"); Kachel(titel: "Lagergeld je Monat", wert: geld(da.reduce(0) { $0 + $1.cent("satzCent") })) }; Stellplaetze(da: da) }.padding(20)
      }
    }
    .searchable(text: $ansicht.suche, prompt: "Artikel, Kunde, Platz").navigationTitle("Lager")
    .toolbar { DruckMenue(titel: "Etiketten", name: "Lageretiketten") { stand.lagerEtiketten(l) }.disabled(l.isEmpty); DruckMenue(titel: "Inventurliste", name: "Inventur_\(heute())", blatt: .quer) { stand.inventurliste() }; Button("CSV", systemImage: "tablecells") { ansicht.sichereCsv("Lager_\(heute())", stand.lagerCsv()) }; Button("Einlagern", systemImage: "plus") { ansicht.oeffneBogen { LagerBogen(x: stand.neuesLager()) } } }
  }
}
/// Lagerplan: belegte und freie Plätze aus den Einstellungen; Klick öffnet die Ware oder lagert auf dem Platz ein.
struct Stellplaetze: View {
  let da: [Datensatz]
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let p = stand.lagerPlaetze, auf = Dictionary(grouping: da) { $0.text("platz").lowercased() }, belegt = p.filter { auf[$0.lowercased()] != nil }.count, bekannt = Set(p.map { $0.lowercased() })
    let andere = Set(da.map { $0.text("platz") }.filter { !$0.isEmpty && !bekannt.contains($0.lowercased()) }).sorted(by: deutsch)
    if p.isEmpty { Text("Für einen Lagerplan die Stellplätze unter Einstellungen → Betrieb eintragen, z. B. „A1-A20, B1-B10“.").foregroundStyle(.secondary); Spacer() } else {
      Text("\(belegt) von \(p.count) Plätzen belegt" + (andere.isEmpty ? "" : " · außerdem belegt: " + andere.joined(separator: ", "))).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
      ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
          ForEach(p, id: \.self) { n in
            let ware = auf[n.lowercased()] ?? []
            Button { if let x = ware.first { ansicht.satz = x.id } else { var x = stand.neuesLager(); x.setze("platz", n); ansicht.oeffneBogen { LagerBogen(x: x) } } } label: {
              VStack(alignment: .leading, spacing: 2) { Text(n).bold(); Text(ware.isEmpty ? "frei" : ware[0].text("artikel") + (ware.count > 1 ? " +\(ware.count - 1)" : "")).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                .frame(maxWidth: .infinity, alignment: .leading).padding(8).background(ware.isEmpty ? Color.green.opacity(0.12) : Color.orange.opacity(0.2), in: RoundedRectangle(cornerRadius: 6)).contentShape(Rectangle())
            }.buttonStyle(.plain).help(ware.isEmpty ? "Hier einlagern" : ware.map { $0.text("artikel") }.joined(separator: ", "))
          }
        }
      }
    }
  }
}
struct LagerBogen: View {
  let x: Datensatz
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    SatzBogen(x.text("artikel").isEmpty ? "Einlagern" : x.text("artikel"), [Abschnitt("Ware", lagerFelder)], x) { stand.merke("lager", stand.speichereGeaendertes("lager", vorher: x, $0)); ansicht.satz = x.id } zusatz: { $d in
      Picker("Auftraggeber", selection: Binding(get: { d.text("firmaId") }, set: { d.setze("firmaId", $0) })) { Text("–").tag(""); ForEach(stand.firmen) { Text(stand.firmaName($0.id)).tag($0.id) } }
    }
  }
}
