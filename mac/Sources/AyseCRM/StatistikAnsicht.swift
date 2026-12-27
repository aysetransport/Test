import AyseKern
import Charts
import SwiftUI

struct StatistikAnsicht: View {
  enum Seite: String, CaseIterable { case guv = "Ergebnis", vergleich = "Vergleich", besten = "Bestenlisten", baukasten = "Baukasten" }
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @State private var seite = Seite.guv
  @State private var zeitraum = Zeitraum.jahr
  @State private var art = Auswertungsart.auftraggeber
  var body: some View {
    let g = zeitraum.grenzen()
    Form {
      Section {
        HStack { Picker("Ansicht", selection: $seite) { ForEach(Seite.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).labelsHidden().fixedSize(); Spacer(); Picker("Zeitraum", selection: $zeitraum) { ForEach(Zeitraum.allCases) { Text($0.rawValue).tag($0) } }.fixedSize() }
        Text("\(datumText(g.von)) – \(datumText(g.bis))" + (stand.einstellung("finanzAb") > g.von ? " · Finanzzahlen ab \(datumText(stand.einstellung("finanzAb")))" : "")).font(.caption).foregroundStyle(.secondary)
      }
      switch seite { case .guv: ergebnis(g.von, g.bis); case .vergleich: vergleich(g.von, g.bis); case .besten: besten(g.von, g.bis); case .baukasten: BaukastenAnsicht(von: g.von, bis: g.bis) }
    }.formStyle(.grouped).navigationTitle("Statistik")
  }
  @ViewBuilder private func ergebnis(_ von: String, _ bis: String) -> some View {
    let m = stand.guv(von, bis), erloes = m.reduce(0) { $0 + $1.erloes }, erg = m.reduce(0) { $0 + $1.ergebnis }, touren = m.reduce(0) { $0 + $1.touren }, geschaetzt = m.reduce(0) { $0 + $1.geschaetzt }
    Section {
      HStack { Kachel(titel: "Erlös (netto)", wert: geld(erloes)); Kachel(titel: "Kosten (kalkuliert)", wert: geld(erloes - erg)); Kachel(titel: "Ergebnis", wert: geld(erg), farbe: erg < 0 ? .red : .primary); Kachel(titel: "Gefahrene Touren", wert: "\(touren)") }
      if geschaetzt > 0 { Text("Darin \(geld(geschaetzt)) geschätzt nach Preisliste, weil die Touren noch nicht abgerechnet sind.").font(.callout).foregroundStyle(.secondary) }
      if !m.isEmpty {
        Chart {
          ForEach(m) { x in
            BarMark(x: .value("Monat", kurz(x.monat)), y: .value("Euro", Double(x.erloes) / 100)).position(by: .value("Art", "Erlös")).foregroundStyle(by: .value("Art", "Erlös")).accessibilityLabel("Erlös " + monatText(x.monat + "-01")).accessibilityValue(geld(x.erloes))
            BarMark(x: .value("Monat", kurz(x.monat)), y: .value("Euro", Double(x.erloes - x.ergebnis) / 100)).position(by: .value("Art", "Kosten")).foregroundStyle(by: .value("Art", "Kosten")).accessibilityLabel("Kosten " + monatText(x.monat + "-01")).accessibilityValue(geld(x.erloes - x.ergebnis))
          }
        }.chartForegroundStyleScale(["Erlös": Color.blue, "Kosten": Color.orange]).chartYAxisLabel("Euro").frame(height: 220).padding(.vertical, 8)
      }
    }
    let t = guvTabelle(m)
    Section("Gewinn und Verlust je Monat") { if m.isEmpty { Text("Keine Daten im Zeitraum.").foregroundStyle(.secondary) } else { TextTabelle(kopf: t.kopf, zeilen: t.zeilen.map(\.werte)); ausgabe("Ergebnis \(von) bis \(bis)", t) } }
    let ist = stand.istZahlen(von, bis)
    Section("Abgleich mit gebuchten Zahlen") {
      LabeledContent("Umsatz aus Rechnungen", value: geld(ist.umsatz)); if stand.istAdmin { LabeledContent("Lohnabrechnungen", value: geld(ist.lohn)) }; LabeledContent("Fahrzeugakten", value: geld(ist.fahrzeugakte)); LabeledContent("Eingangsrechnungen (netto)", value: geld(ist.eingang)); LabeledContent("Schäden", value: geld(ist.schaeden))
      if stand.istAdmin { LabeledContent("Ergebnis gebucht") { Text(geld(ist.ergebnis)).bold() } }
      if !ist.entwuerfe.isEmpty { Text("\(ist.entwuerfe.count) Beleg\(ist.entwuerfe.count == 1 ? "" : "e") noch im Entwurf – nicht mitgezählt.").foregroundStyle(.orange) }
      Text("Werkstatt- oder Tankrechnungen nur einmal erfassen: in der Fahrzeugakte oder als Eingangsrechnung.").font(.caption).foregroundStyle(.secondary)
    }.monospacedDigit()
    if !ist.ausgaben.isEmpty { Section("Ausgaben nach Kategorie") { ForEach(ist.ausgaben, id: \.0) { LabeledContent($0.0, value: geld($0.1)) } }.monospacedDigit() }
  }
  @ViewBuilder private func vergleich(_ von: String, _ bis: String) -> some View {
    let t = stand.auswertung(art, von, bis)
    Section { Picker("Vergleichen", selection: $art) { ForEach(Auswertungsart.allCases) { Text($0.rawValue).tag($0) } }; if t.zeilen.isEmpty { Text("Keine Daten im Zeitraum.").foregroundStyle(.secondary) } else { TextTabelle(kopf: t.kopf, zeilen: t.zeilen.map(\.werte)); ausgabe("\(art.rawValue) \(von) bis \(bis)", t) } }
  }
  @ViewBuilder private func besten(_ von: String, _ bis: String) -> some View {
    ForEach(stand.bestenlisten(von, bis)) { b in
      Section(b.titel) { if b.eintraege.isEmpty { Text(b.leer).foregroundStyle(.secondary) }; ForEach(Array(b.eintraege.enumerated()), id: \.element.id) { i, r in LabeledContent("\(i + 1). \(r.name)") { Text(r.wert).monospacedDigit() } } }
    }
  }
  private func ausgabe(_ titel: String, _ t: Tabelle) -> some View { HStack { Button("CSV sichern …") { ansicht.sichereCsv(titel, csv([t.kopf] + t.zeilen.map(\.werte))) }; DruckMenue(titel: "Drucken", name: titel, blatt: .quer) { stand.auswertungHtml(titel, t) }.fixedSize() } }
  private func kurz(_ m: String) -> String { "\(m.suffix(2))/\(m.dropFirst(2).prefix(2))" }
}
