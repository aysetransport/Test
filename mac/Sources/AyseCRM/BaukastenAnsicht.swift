import AyseKern
import Charts
import SwiftUI

/// Statistik-Baukasten: fertige Statistik wählen oder Quelle, Kennzahl und Gruppierung selbst zusammenstellen.
struct BaukastenAnsicht: View {
  let von: String, bis: String
  @State private var st = fertigeStatistiken[0].1[0]
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(Postfach.self) private var postfach
  var body: some View {
    let mails = postfach.statistik, quellen = stand.quellen(mails: mails), q = quellen.first { $0.k == st.q } ?? quellen[0]
    Section("Auswertung") {
      Menu(st.titel) { ForEach(fertigeStatistiken, id: \.0) { thema, l in Menu(thema) { ForEach(l.filter { s in passt(s, quellen) }, id: \.titel) { s in Button(s.titel) { st = s } } } } }.fixedSize().accessibilityLabel("Fertige Statistik")
      Picker("Quelle", selection: Binding(get: { q.k }, set: { k in if let n = quellen.first(where: { $0.k == k }) { st = Statistik("Eigene Auswertung", k, n.masse[0].k, n.dims[0].k) } })) { ForEach(quellen) { Text($0.titel).tag($0.k) } }
      Picker("Kennzahl", selection: feld(\.m)) { ForEach(q.masse) { Text($0.titel).tag($0.k) } }
      Picker("Je", selection: Binding(get: { st.d }, set: { d in aendere { $0.d = d; if $0.d2 == d { $0.d2 = "" }; if let v = $0.v, quellen.first(where: { $0.k == v.q })?.dim(d) == nil { $0.v = nil; $0.folge = .wert } } })) { ForEach(q.dims) { Text($0.titel).tag($0.k) } }
      Picker("Zusätzlich aufgeteilt nach", selection: Binding(get: { st.d2 }, set: { d in aendere { $0.d2 = d; if !d.isEmpty { $0.v = nil; $0.folge = .wert } } })) { Text("–").tag(""); ForEach(q.dims.filter { $0.k != st.d }) { Text($0.titel).tag($0.k) } }
      if st.d2.isEmpty { verhaeltnis(quellen) }
      filter(q, mails)
      Picker("Reihenfolge", selection: feld(\.folge)) { Text(istZeit(st.d) ? "zeitlich" : "größte zuerst").tag(Statistik.Folge.wert); if st.v != nil { Text("nach Verhältnis").tag(Statistik.Folge.verhaeltnis) }; if st.d2.isEmpty { Text("umgekehrt").tag(Statistik.Folge.aufsteigend) } }
      Picker("Zeilen", selection: feld(\.hoechstens)) { Text("alle").tag(0); ForEach([5, 10, 20, 50], id: \.self) { Text("höchstens \($0)").tag($0) } }
    }
    if let r = stand.statistik(st, von, bis, mails: mails), !r.zeilen.isEmpty {
      let t = stand.statistikTabelle(st, r, mails: mails)
      Section(st.titel) {
        if r.spalten.isEmpty { diagramm(r) }
        TextTabelle(kopf: t.kopf, zeilen: t.zeilen.map(\.werte))
        HStack { Button("CSV sichern …") { ansicht.sichereCsv(st.titel, csv([t.kopf] + t.zeilen.map(\.werte))) }; DruckMenue(titel: "Drucken", name: st.titel, blatt: .quer) { stand.auswertungHtml("\(st.titel) · \(datumText(von)) – \(datumText(bis))", t) }.fixedSize() }
        Text("\(r.anzahl) Einträge ausgewertet" + (st.q == "touren" && ["db", "erloes", "kosten"].contains { st.m.hasPrefix($0) } ? "; Erlös aus Rechnung oder Preisliste, Kosten nach den Annahmen in den Einstellungen." : ".")).font(.caption).foregroundStyle(.secondary)
      }
    } else { Section { Text("Keine Daten im Zeitraum.").foregroundStyle(.secondary) } }
  }
  private func passt(_ s: Statistik, _ l: [Quelle]) -> Bool { l.contains { $0.k == s.q } && (s.v == nil || l.contains { $0.k == s.v!.q }) }
  private func aendere(_ los: (inout Statistik) -> Void) { var s = st; los(&s); s.titel = "Eigene Auswertung"; st = s }
  private func feld<W: Equatable>(_ k: WritableKeyPath<Statistik, W>) -> Binding<W> { Binding(get: { st[keyPath: k] }, set: { w in aendere { $0[keyPath: k] = w } }) }
  @ViewBuilder private func verhaeltnis(_ quellen: [Quelle]) -> some View {
    let moeglich = quellen.filter { $0.dim(st.d) != nil }
    Picker("Im Verhältnis zu", selection: Binding(get: { st.v?.q ?? "" }, set: { k in aendere { s in s.v = moeglich.first { $0.k == k }.map { .init(k, $0.masse[0].k, s.v?.art ?? .je1) }; s.folge = s.v == nil ? .wert : .verhaeltnis } })) { Text("–").tag(""); ForEach(moeglich) { Text($0.titel).tag($0.k) } }
    if let v = st.v, let q = moeglich.first(where: { $0.k == v.q }) {
      Picker("Kennzahl daraus", selection: Binding(get: { v.m }, set: { w in aendere { $0.v?.m = w } })) { ForEach(q.masse) { Text($0.titel).tag($0.k) } }
      Picker("Rechnen", selection: Binding(get: { v.art }, set: { w in aendere { $0.v?.art = w } })) { ForEach(Verhaeltnis.allCases) { Text($0.titel).tag($0) } }
    }
  }
  @ViewBuilder private func filter(_ q: Quelle, _ mails: [Datensatz]) -> some View {
    Picker("Nur", selection: Binding(get: { st.f?.dim ?? "" }, set: { d in aendere { $0.f = d.isEmpty ? nil : .init(d, "") } })) { Text("alles").tag(""); ForEach(q.dims) { Text($0.titel).tag($0.k) } }
    if let f = st.f {
      let s = Statistik("", q.k, q.masse[0].k, f.dim), w = (stand.statistik(s, von, bis, mails: mails)?.zeilen.map(\.k) ?? []).sorted(by: deutsch)
      Picker("mit", selection: Binding(get: { f.wert }, set: { w in aendere { $0.f?.wert = w } })) { if !w.contains(f.wert) { Text(f.wert.isEmpty ? "bitte wählen" : f.wert).tag(f.wert) }; ForEach(w, id: \.self) { Text(gruppenText(f.dim, $0)).tag($0) } }
    }
  }
  @ViewBuilder private func diagramm(_ r: StatistikErgebnis) -> some View {
    let nachV = st.folge == .verhaeltnis && st.v != nil, art = nachV ? r.vArt : r.art, teiler = art == .geld ? 100.0 : 1, wert = { (z: StatistikErgebnis.Zeile) in (nachV ? z.v : z.wert) ?? 0 }
    if istZeit(st.d) {
      Chart(Array(r.zeilen.prefix(60))) { z in
        let w = wert(z), n = gruppenText(st.d, z.k)
        BarMark(x: .value("Zeit", n), y: .value("Wert", w / teiler)).foregroundStyle(w < 0 ? .red : .blue).accessibilityLabel(n).accessibilityValue(wertText(art, w))
      }.frame(height: 200).padding(.vertical, 6)
    } else {
      let l = Array(r.zeilen.prefix(15)), max = l.map { abs(wert($0)) }.max() ?? 0
      Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
        ForEach(l) { z in
          let w = wert(z)
          GridRow {
            Text(gruppenText(st.d, z.k)).lineLimit(1).frame(maxWidth: 200, alignment: .leading)
            GeometryReader { g in RoundedRectangle(cornerRadius: 3).fill(w < 0 ? Color.red : .blue).frame(width: max == 0 ? 0 : g.size.width * abs(w) / max) }.frame(height: 14)
            Text(wertText(art, w)).monospacedDigit().gridColumnAlignment(.trailing)
          }.accessibilityElement(children: .combine)
        }
      }.padding(.vertical, 6)
    }
  }
}
