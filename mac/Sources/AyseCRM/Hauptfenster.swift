import AyseKern
import SwiftUI

extension Farbe {
  var farbe: Color { switch self { case .grau: .secondary; case .blau: .blue; case .gelb: .orange; case .gruen: .green; case .rot: .red } }
}
struct Marke: View {
  let marke: (text: String, farbe: Farbe)
  var body: some View {
    Text(marke.text).font(.caption.weight(.medium)).lineLimit(1).padding(.horizontal, 7).padding(.vertical, 2)
      .foregroundStyle(marke.farbe.farbe).background(marke.farbe.farbe.opacity(0.14), in: Capsule())
  }
}

struct Hauptfenster: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht

  var body: some View {
    @Bindable var ansicht = ansicht
    NavigationSplitView {
      List(selection: $ansicht.filter) {
        Section("Finanzen") {
          ForEach(BelegFilter.allCases) { f in
            Label(f.rawValue, systemImage: symbol(f)).badge([.offen, .ueberfaellig, .entwuerfe].contains(f) ? stand.belege(f).count : 0).tag(f)
          }
        }
      }
      .navigationSplitViewColumnWidth(min: 170, ideal: 200)
      .safeAreaInset(edge: .bottom) { AbgleichZeile().padding(10) }
    } content: {
      BelegListe().navigationSplitViewColumnWidth(min: 290, ideal: 350)
    } detail: {
      if let b = ansicht.auswahl.flatMap(stand.beleg) { BelegAnsicht(id: b.id).id(b.id) }
      else { ContentUnavailableView("Kein Beleg ausgewählt", systemImage: "doc.text", description: Text("Wähle links einen Beleg oder lege mit ⌘N eine Rechnung an.")) }
    }
    .onChange(of: ansicht.filter) { ansicht.suche = "" }
    .onChange(of: stand.token.isEmpty, initial: true) { if stand.token.isEmpty { ansicht.auswahl = nil; ansicht.blatt = .anmeldung } }
    .sheet(item: $ansicht.blatt) { blatt in
      switch blatt {
      case .anmeldung: Anmeldung()
      case .neu(let art): NeuerBeleg(art: art)
      case .zahlung(let id): if let b = stand.beleg(id) { ZahlungErfassen(b: b, betrag: geldOhneSymbol(stand.offen(b))) }
      case .gutschrift(let id): if let b = stand.beleg(id) { GutschriftWahl(b: b) }
      case .korrigieren(let id): if let b = stand.beleg(id) { KorrigierenWahl(b: b) }
      case .berichtigen(let id): if let b = stand.beleg(id) { Berichtigen(b: b, stand: stand) }
      }
    }
    .alert(ansicht.meldung ?? "", isPresented: Binding(get: { ansicht.meldung != nil }, set: { if !$0 { ansicht.meldung = nil } })) {}
  }
  private func symbol(_ f: BelegFilter) -> String {
    switch f {
    case .offen: "tray"; case .ueberfaellig: "exclamationmark.circle"; case .bezahlt: "checkmark.circle"; case .entwuerfe: "pencil"
    case .angebote: "doc.plaintext"; case .gutschriften: "arrow.uturn.backward.circle"; case .alle: "doc.on.doc"; case .storniert: "xmark.bin"
    }
  }
}

struct AbgleichZeile: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    HStack(spacing: 6) {
      if stand.token.isEmpty { Button("Anmelden …") { ansicht.blatt = .anmeldung } }
      else {
        if stand.laeuft { ProgressView().controlSize(.small) }
        else { Image(systemName: stand.fehler.isEmpty ? "checkmark.icloud" : "exclamationmark.icloud").foregroundStyle(stand.fehler.isEmpty ? .green : .orange).accessibilityHidden(true) }
        Text(text).font(.caption).foregroundStyle(.secondary).lineLimit(3).help(stand.fehler)
      }
      Spacer(minLength: 0)
    }
  }
  private var text: String {
    let n = stand.wartend
    if !stand.fehler.isEmpty { return stand.fehler + (n > 0 ? " · \(n) Änderung\(n == 1 ? "" : "en") wartet" : "") }
    return stand.laeuft || n > 0 ? "Gleiche ab …" : stand.zuletzt == nil ? "Noch nicht abgeglichen" : "Cloud aktuell"
  }
}

struct BelegListe: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht

  var body: some View {
    @Bindable var ansicht = ansicht
    let liste = stand.belege(ansicht.filter ?? .offen, suche: ansicht.suche)
    List(selection: $ansicht.auswahl) {
      Kennzahlen().listRowSeparator(.hidden).selectionDisabled()
      ForEach(liste) { b in zeile(b).tag(b.id) }
    }
    .overlay(alignment: .center) {
      if liste.isEmpty { ContentUnavailableView(ansicht.suche.isEmpty ? "Keine Belege" : "Keine Treffer", systemImage: "doc.text.magnifyingglass").allowsHitTesting(false) }
    }
    .searchable(text: $ansicht.suche, prompt: "Nummer, Firma, Leistung")
    .navigationTitle(ansicht.suche.isEmpty ? (ansicht.filter ?? .offen).rawValue : "Suche")
    .toolbar {
      Menu { Button("Rechnung …") { ansicht.blatt = .neu("RECHNUNG") }; Button("Angebot …") { ansicht.blatt = .neu("ANGEBOT") } } label: { Label("Neu", systemImage: "plus") }
        .disabled(stand.token.isEmpty)
    }
  }
  private func zeile(_ b: Datensatz) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      HStack { Text(stand.firmaName(b.text("firmaId"))).fontWeight(.medium).lineLimit(1); Spacer(); Text((b.art == "GUTSCHRIFT" ? "− " : "") + geld(b.summen.brutto)).monospacedDigit() }
      HStack {
        Text("\(b.nummer) · \(datumText(b.text("datum")))").font(.callout).foregroundStyle(.secondary).lineLimit(1); Spacer()
        Marke(marke: stand.marke(b))
      }
      if stand.istOffen(b) {
        Text("fällig \(datumText(b.text("faelligAm")))" + (b.cent("bezahltCent") > 0 ? " · offen \(geld(stand.offen(b)))" : "")).font(.caption).foregroundStyle(.secondary)
      }
    }
    .padding(.vertical, 3).accessibilityElement(children: .combine)
  }
}

struct Kennzahlen: View {
  @Environment(Stand.self) private var stand
  var body: some View {
    let belege = stand.alle("belege"), offen = belege.filter(stand.istOffen), spaet = offen.filter(stand.istUeberfaellig), tag = heute()
    let umsatz = { (zeit: Substring) in belege.filter { $0.text("datum").hasPrefix(zeit) }.reduce(0) { $0 + stand.umsatz($1) } }
    Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 8) {
      GridRow {
        kachel("Offen (\(offen.count))", offen.reduce(0) { $0 + stand.offen($1) })
        kachel("Überfällig (\(spaet.count))", spaet.reduce(0) { $0 + stand.offen($1) }, spaet.isEmpty ? .primary : .red)
      }
      GridRow { kachel("Umsatz Monat (netto)", umsatz(tag.prefix(7))); kachel("Umsatz \(tag.prefix(4)) (netto)", umsatz(tag.prefix(4))) }
    }.padding(.vertical, 6)
  }
  private func kachel(_ titel: String, _ cent: Int, _ farbe: Color = .primary) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(geld(cent)).font(.headline).monospacedDigit().foregroundStyle(farbe).lineLimit(1).minimumScaleFactor(0.7)
      Text(titel).font(.caption).foregroundStyle(.secondary).lineLimit(1)
    }
    .frame(maxWidth: .infinity, alignment: .leading).padding(9).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8)).accessibilityElement(children: .combine)
  }
}
