import AyseKern
import Charts
import SwiftUI

struct StatistikAnsicht: View {
  enum Seite: String, CaseIterable { case guv = "Ergebnis", vergleich = "Vergleich", besten = "Bestenlisten", geld = "Geld", baukasten = "Baukasten" }
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @State private var seite = Seite.guv
  @State private var zeitraum = Zeitraum.jahr
  @State private var art = Auswertungsart.auftraggeber
  var body: some View {
    let g = zeitraum.grenzen()
    Form {
      Section {
        Picker("Ansicht", selection: $seite) { ForEach(Seite.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).labelsHidden()
        Picker("Zeitraum", selection: $zeitraum) { ForEach(Zeitraum.allCases) { Text($0.rawValue).tag($0) } }
        Text("\(datumText(g.von)) – \(datumText(g.bis))" + (stand.einstellung("finanzAb") > g.von ? " · Finanzzahlen ab \(datumText(stand.einstellung("finanzAb")))" : "")).font(.caption).foregroundStyle(.secondary)
      }
      switch seite { case .guv: ergebnis(g.von, g.bis); case .vergleich: vergleich(g.von, g.bis); case .besten: besten(g.von, g.bis); quoten(g.von, g.bis); case .geld: GeldUebersicht(jahr: String(g.bis.prefix(4))); case .baukasten: BaukastenAnsicht(von: g.von, bis: g.bis) }
    }.formStyle(.grouped).navigationTitle("Statistik")
  }
  @ViewBuilder private func ergebnis(_ von: String, _ bis: String) -> some View {
    let m = stand.guv(von, bis), erloes = m.reduce(0) { $0 + $1.erloes }, erg = m.reduce(0) { $0 + $1.ergebnis }, touren = m.reduce(0) { $0 + $1.touren }, geschaetzt = m.reduce(0) { $0 + $1.geschaetzt }
    Section {
      Kacheln { Kachel(titel: "Erlös (netto)", wert: geld(erloes)); Kachel(titel: "Kosten (kalkuliert)", wert: geld(erloes - erg)); Kachel(titel: "Ergebnis", wert: geld(erg), farbe: erg < 0 ? Farbe.rot.farbe : .primary); Kachel(titel: "Gefahrene Touren", wert: "\(touren)") }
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
      if !ist.entwuerfe.isEmpty { Text("\(ist.entwuerfe.count) Beleg\(ist.entwuerfe.count == 1 ? "" : "e") noch im Entwurf – nicht mitgezählt.").foregroundStyle(Farbe.gelb.farbe) }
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
  @ViewBuilder private func quoten(_ von: String, _ bis: String) -> some View {
    ForEach(stand.schadenquote(von, bis), id: \.titel) { g in
      Section("Schadenquote je \(g.titel)") { ForEach(g.l, id: \.name) { x in LabeledContent(x.name) { Text((x.umsatz > 0 ? dezimal(Double(x.schaden) / Double(x.umsatz) * 100) + " % · " : "") + "\(geld(x.schaden)) Schaden, \(geld(x.umsatz)) Erlös").monospacedDigit() } } }
    }
    let b = stand.bewertungen(von, bis), c = stand.co2(von, bis)
    Section("Fahrer nach Kundenbewertung") { if b.isEmpty { Text("Keine Bewertungen im Zeitraum.").foregroundStyle(.secondary) }; ForEach(b, id: \.name) { LabeledContent($0.name, value: "Ø \(dezimal($0.schnitt)) ★ aus \($0.anzahl)") } }
    Section("CO₂ aus Tankbelegen (Diesel, 2,65 kg je Liter)") { if c.isEmpty { Text("Keine Tankbelege mit Litern im Zeitraum.").foregroundStyle(.secondary) } else { LabeledContent("Gesamt") { Text(mitEinheit(c.reduce(0) { $0 + $1.kg }, "kg")).bold() }; ForEach(c, id: \.name) { LabeledContent($0.name, value: mitEinheit($0.kg, "kg")) } } }
  }
  private func ausgabe(_ titel: String, _ t: Tabelle) -> some View { HStack { Button("CSV sichern …") { ansicht.sichereCsv(titel, csv([t.kopf] + t.zeilen.map(\.werte))) }; DruckMenue(titel: "Drucken", name: titel, blatt: .quer) { stand.auswertungHtml(titel, t) }.fixedSize() } }
  private func kurz(_ m: String) -> String { "\(m.suffix(2))/\(m.dropFirst(2).prefix(2))" }
}
