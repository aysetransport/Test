import AyseKern
import SwiftUI

// Aufbau wie in der Windows-App: Bereichsgruppen, großer Titel mit beschrifteten Knöpfen darunter, Filterknöpfe, Zurück/Vor

extension Color {
  /// Rot der Marke, wie `--marke` in web/index.html
  static let marke = Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(srgbRed: 1, green: 0.31, blue: 0.38, alpha: 1) : NSColor(srgbRed: 0.843, green: 0.098, blue: 0.18, alpha: 1) })
  /// Für weiße Schrift auf Rot, hell und dunkel gleich
  static let markeFlaeche = Color(red: 0.843, green: 0.098, blue: 0.18)
}
extension Bereich {
  /// Gruppen und Reihenfolge wie `BEREICHE` in web/index.html
  static let gruppen: [(titel: String, bereiche: [Bereich])] = [("Heute", [.uebersicht, .fahrer, .kalender, .termine, .aufgaben]), ("Disposition", [.touren, .personal, .zeiten, .fuhrpark, .lager]), ("Kunden", [.firmen, .faelle, .postfach, .belege(.offen)]), ("Auswertung", [.statistik])]
  /// Eintrag der Seitenleiste, zu dem der Bereich gehört: Belege, Eingang, Abrechnung und Tanken stehen unter „Finanzen“.
  var navi: Bereich { switch self { case .belege, .eingang, .abrechnung, .tanken: .belege(.offen); default: self } }
  var naviTitel: String { navi == .belege(.offen) ? "Finanzen" : titel }
}

/// Eine Stelle in der App, für Zurück und Vor.
struct Ort: Equatable {
  let bereich: Bereich?, satz: String?, auswahl: String?, tag: String
  static func == (a: Ort, b: Ort) -> Bool { a.bereich == b.bereich && a.satz == b.satz && a.auswahl == b.auswahl } // Blättern im Tourenplan ist kein eigener Schritt
}
extension Ansicht {
  var ort: Ort { Ort(bereich: bereich, satz: satz, auswahl: auswahl, tag: tag) }
  func merke(_ alt: Ort, neu: Ort) {
    if neu == springt { springt = nil; return }
    springt = nil; vorwaerts = []; rueckwaerts = rueckwaerts.suffix(49) + [alt]
  }
  func geheZurueck() { if let o = rueckwaerts.popLast() { vorwaerts.append(ort); springe(o) } }
  func geheVor() { if let o = vorwaerts.popLast() { rueckwaerts.append(ort); springe(o) } }
  private func springe(_ o: Ort) { if o != ort { springt = o }; tag = o.tag; bereich = o.bereich; satz = o.satz; auswahl = o.auswahl }
}

/// Reiht Knöpfe auf und bricht um, damit keiner hinter „…“ verschwindet.
struct Umbruch: Layout {
  private func lege(_ breite: Double, _ v: Subviews) -> (orte: [CGPoint], groesse: CGSize) {
    var x = 0.0, y = 0.0, hoch = 0.0, weit = 0.0, orte: [CGPoint] = []
    for s in v {
      let g = s.sizeThatFits(.unspecified); if x > 0, x + g.width > breite { x = 0; y += hoch + 6; hoch = 0 }
      orte.append(CGPoint(x: x, y: y)); x += g.width + 6; hoch = max(hoch, g.height); weit = max(weit, x - 6)
    }
    return (orte, CGSize(width: weit, height: y + hoch))
  }
  func sizeThatFits(proposal p: ProposedViewSize, subviews v: Subviews, cache: inout ()) -> CGSize { lege(p.width ?? .infinity, v).groesse }
  func placeSubviews(in r: CGRect, proposal: ProposedViewSize, subviews v: Subviews, cache: inout ()) { for (s, o) in zip(v, lege(r.width, v).orte) { s.place(at: CGPoint(x: r.minX + o.x, y: r.minY + o.y), proposal: .unspecified) } }
}
struct Suchfeld: View {
  let hilfe: String; @Binding var text: String
  var body: some View {
    HStack(spacing: 6) {
      Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
      TextField(ui(hilfe), text: $text).textFieldStyle(.plain)
      if !text.isEmpty { Button("Suche leeren", systemImage: "xmark.circle.fill") { text = "" }.labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary) }
    }.padding(.horizontal, 10).padding(.vertical, 6).background(.quaternary.opacity(0.6), in: Capsule()).frame(maxWidth: 280)
  }
}
/// Auswahl als Reihe runder Knöpfe.
struct Filterknopf: View {
  let titel: String, an: Bool; let los: () -> Void
  var body: some View {
    Button(action: los) { Text(ui(titel)).font(.callout.weight(.medium)).padding(.horizontal, 12).padding(.vertical, 5).foregroundStyle(an ? .white : .primary).background(an ? AnyShapeStyle(Color.markeFlaeche) : AnyShapeStyle(.quaternary.opacity(0.7)), in: Capsule()).contentShape(Capsule()) }
      .buttonStyle(.plain).accessibilityAddTraits(an ? .isSelected : [])
  }
}
extension View {
  /// Knöpfe mit Beschriftung über dem Inhalt
  func knopfleiste(_ knoepfe: some View) -> some View {
    VStack(spacing: 0) {
      Umbruch { knoepfe }.labelStyle(.titleAndIcon).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 8)
      frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }
  /// Großer Titel, rechts Suche und Hauptaktion, darunter die übrigen Knöpfe
  func seitenkopf(_ titel: String, suche: Binding<String>? = nil, hilfe: String = "", haupt: (titel: String, los: () -> Void)? = nil, @ViewBuilder knoepfe: () -> some View) -> some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Text(ui(titel)).font(.largeTitle.bold()).lineLimit(1).accessibilityAddTraits(.isHeader); Spacer(minLength: 12)
        if let suche { Suchfeld(hilfe: hilfe, text: suche) }
        if let haupt { Button(ui(haupt.titel), systemImage: "plus", action: haupt.los).buttonStyle(.borderedProminent).tint(.markeFlaeche).controlSize(.large).fixedSize() }
      }.padding(.horizontal, 16).padding(.top, 12)
      knopfleiste(knoepfe())
    }.background(Color(nsColor: .windowBackgroundColor)).navigationTitle(ui(titel))
  }
}

/// Finanzen: ein Bereich mit Filterknöpfen, wie in der Windows-App.
struct FinanzKopf<Inhalt: View>: View {
  @ViewBuilder let inhalt: Inhalt
  @AppStorage("bereicheAus") private var aus = ""
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    @Bindable var ansicht = ansicht
    let weg = aus.split(separator: ",").map(String.init), listen = ansicht.filter != nil || ansicht.bereich == .eingang, faellig = stand.eingangsrechnungen().filter(stand.eingangFaellig).count
    VStack(spacing: 0) {
      Umbruch {
        ForEach(BelegFilter.allCases) { f in let n = [.offen, .ueberfaellig, .entwuerfe].contains(f) ? stand.belege(f).count : 0; Filterknopf(titel: ui(f.rawValue) + (n > 0 ? " (\(n))" : ""), an: ansicht.filter == f) { ansicht.bereich = .belege(f) } }
        if !weg.contains(Bereich.eingang.titel) { Filterknopf(titel: ui(Bereich.eingang.titel) + (faellig > 0 ? " (\(faellig))" : ""), an: ansicht.bereich == .eingang) { ansicht.bereich = .eingang } }
      }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.bottom, 10)
      inhalt.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .seitenkopf("Finanzen", suche: listen ? $ansicht.suche : nil, hilfe: "Nummer, Firma, Leistung", haupt: ("Rechnung", { ansicht.blatt = .neu("RECHNUNG") })) {
      Button("Angebot", systemImage: "plus") { ansicht.blatt = .neu("ANGEBOT") }
      if !weg.contains(Bereich.abrechnung.titel) { Button("Monatsabrechnung", systemImage: Bereich.abrechnung.bild) { ansicht.bereich = .abrechnung } }
      Button("Rechnung aus Touren …") { ansicht.oeffneBogen { AusTouren() } }
      Button("Externe Rechnung …", systemImage: "plus") { ansicht.oeffneBogen { ExterneRechnung() } }
      Button("Eingangsrechnung …", systemImage: "plus") { ansicht.oeffneBogen { EingangBogen(neueEingangsrechnung()) } }
      if !weg.contains(Bereich.tanken.titel) { Button("Tankbelege", systemImage: Bereich.tanken.bild) { ansicht.bereich = .tanken } }
      FinanzMenue()
    }
  }
}

/// Alles, was ansteht, nach Fälligkeit.
struct TermineAnsicht: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let h = heute(), l = stand.termine()
    Form {
      ForEach([("Überfällig", l.filter { $0.datum < h }), ("Heute", l.filter { $0.datum == h }), ("Demnächst", l.filter { $0.datum > h })], id: \.0) { titel, t in if !t.isEmpty { Section(ui(titel) + " (\(t.count))") { ForEach(t) { TerminZeile(t: $0) } } } }
    }.formStyle(.grouped)
    .overlay { if l.isEmpty { ContentUnavailableView("Nichts zu tun", systemImage: "calendar.badge.checkmark", description: Text("Hier erscheinen Wiedervorlagen, Aufgaben, Fristen von Fahrzeugen und Personal und Geburtstage.")) } }
    .seitenkopf("Termine") { Button("Als Kalenderdatei (.ics)", systemImage: "square.and.arrow.up") { ansicht.sichere("Termine_\(h).ics", .calendarEvent) { Data(stand.termineIcs().utf8) } } }
  }
}
