import AyseKern
import SwiftUI

extension Farbe {
  /// Hell und dunkel getrennt: Die Systemfarben sind als kleine Schrift auf Weiß zu blass (Kontrast unter 4,5).
  var toene: (hell: Int, dunkel: Int)? { switch self { case .grau: nil; case .blau: (0x0A4AA5, 0xB0D6FF); case .gelb: (0x854200, 0xFFC56B); case .gruen: (0x14602A, 0x7BEA94); case .rot: (0x9C1A14, 0xFFC2BD) } }
  var farbe: Color {
    guard let t = toene else { return .secondary }
    return Color(nsColor: NSColor(name: nil) { let n = $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? t.dunkel : t.hell; return NSColor(srgbRed: Double(n >> 16) / 255, green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255, alpha: 1) })
  }
}
/// Farbige Schrift in Listen; auf der blauen Auswahl wird sie weiß.
struct Ampel: ViewModifier {
  let farbe: Farbe
  @Environment(\.backgroundProminence) private var grund
  func body(content: Content) -> some View { content.foregroundStyle(grund == .increased ? .white : farbe.farbe) }
}
struct Marke: View {
  let marke: (text: String, farbe: Farbe)
  @Environment(\.backgroundProminence) private var grund
  var body: some View {
    Text(ui(marke.text)).font(.caption.weight(.medium)).lineLimit(1).padding(.horizontal, 7).padding(.vertical, 2)
      .modifier(Ampel(farbe: marke.farbe)).background((grund == .increased ? .white : marke.farbe.farbe).opacity(0.14), in: Capsule())
  }
}

/// Eintrag der Seitenleiste mit rotem Symbol; auf der roten Auswahl wird es weiß.
struct NaviLabel: View {
  let titel: String, bild: String
  @Environment(\.backgroundProminence) private var grund
  var body: some View { Label { Text(titel) } icon: { Image(systemName: bild).foregroundStyle(grund == .increased ? .white : Color.marke) } }
}
struct Hauptfenster: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(Postfach.self) private var postfach
  @AppStorage("thema") private var thema = ""
  @AppStorage("bereicheAus") private var aus = ""
  private func leiste(_ t: String, _ zurueck: @escaping () -> Void) -> some View { HStack { Text(t); Button("Rückgängig", action: zurueck) }.padding(10).frame(maxWidth: .infinity).background(.bar) }
  @AppStorage("navZu") private var navZu = ""
  private func offen(_ g: String) -> Binding<Bool> { Binding(get: { !navZu.split(separator: ",").contains(Substring(g)) }, set: { an in let l = navZu.split(separator: ",").map(String.init).filter { $0 != g }; navZu = (an ? l : l + [g]).joined(separator: ",") }) }

  var body: some View {
    @Bindable var ansicht = ansicht
    NavigationSplitView {
      let weg = aus.split(separator: ",").map(String.init)
      List(selection: Binding(get: { ansicht.bereich?.navi }, set: { if let b = $0, b != ansicht.bereich?.navi { ansicht.bereich = b } })) {
        ForEach(Bereich.gruppen, id: \.titel) { g in Section(ui(g.titel), isExpanded: offen(g.titel)) { ForEach(g.bereiche.filter { !weg.contains($0.titel) }, id: \.self, content: punkt) } }
        Section {
          SettingsLink { NaviLabel(titel: ui("Einstellungen"), bild: "gearshape") }
          Button { thema = thema == "" ? "hell" : thema == "hell" ? "dunkel" : "" } label: { NaviLabel(titel: "Darstellung: " + (thema.isEmpty ? "automatisch" : thema), bild: thema == "hell" ? "sun.max" : thema == "dunkel" ? "moon" : "circle.lefthalf.filled") }
          Button { ansicht.oeffneBogen { TastenBogen() } } label: { NaviLabel(titel: ui("Tastenkürzel"), bild: "keyboard") }
        }.buttonStyle(.plain)
      }.listStyle(.sidebar)
      .navigationSplitViewColumnWidth(min: 190, ideal: 215)
      .safeAreaInset(edge: .bottom) { VStack(alignment: .leading, spacing: 8) { if let n = stand.neueApp { Button("Update \(n.version) laden", systemImage: "arrow.down.circle") { NSWorkspace.shared.open(n.adresse) }.help("Lädt das neue DMG im Browser. App beenden, dann nach „Programme“ ziehen.") }; AbgleichZeile() }.padding(10).frame(maxWidth: .infinity, alignment: .leading).background(.bar) }
    } detail: { inhalt.id(gruppe) }
    .toolbar {
      ToolbarItemGroup(placement: .navigation) {
        Button("Zurück", systemImage: "chevron.left") { ansicht.geheZurueck() }.help("Zurück (Alt+←)").disabled(ansicht.rueckwaerts.isEmpty)
        Button("Vor", systemImage: "chevron.right") { ansicht.geheVor() }.help("Vor (Alt+→)").disabled(ansicht.vorwaerts.isEmpty)
      }
      ToolbarItemGroup(placement: .primaryAction) {
        Button { ansicht.oeffneBogen { SucheBogen() } } label: { Label("Suchen: Firma, Fall, Tour, Fahrzeug … (⌘K)", systemImage: "magnifyingglass").labelStyle(.titleAndIcon) }.help("Überall suchen, „>“ für Befehle").disabled(stand.token.isEmpty)
        FavoritKnopf(); NeuMenue().disabled(stand.token.isEmpty)
        Button("Abgleichen", systemImage: "arrow.triangle.2.circlepath") { gleicheAb(stand, postfach) }.help("Abgleichen und Mails abrufen (F5)").disabled(stand.token.isEmpty || stand.laeuft)
        SettingsLink { Label("Einstellungen", systemImage: "gearshape") }.help("Einstellungen (⌘,)")
      }
    }
    .tint(.marke)
    .onAppear { Tasten.hoere(ansicht, stand, postfach) }
    .onChange(of: ansicht.ort) { alt, neu in ansicht.merke(alt, neu: neu) }
    .onChange(of: postfach.ungelesen, initial: true) { let n = postfach.ungelesen; NSApp.dockTile.badgeLabel = n == 0 ? nil : n > 99 ? "99+" : "\(n)" }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if let id = ansicht.ausgang { leiste("Die E-Mail wird gesendet …") { ansicht.holeZurueck(id, postfach) } }
      else if let g = stand.geloescht.last { leiste(stand.geloescht.count == 1 ? "\(tabellenTitel[g.tabelle] ?? "Eintrag") gelöscht" : "\(stand.geloescht.count) Einträge gelöscht") { stand.holeZurueck() } }
    }
    .onChange(of: stand.hinweis) { if !stand.hinweis.isEmpty { ansicht.meldung = stand.hinweis; stand.hinweis = "" } }
    .preferredColorScheme(thema == "hell" ? .light : thema == "dunkel" ? .dark : nil)
    .onChange(of: stand.token.isEmpty, initial: true) { if stand.token.isEmpty { ansicht.auswahl = nil; ansicht.satz = nil; ansicht.blatt = .anmeldung } }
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
    .sheet(item: $ansicht.bogen) { $0.inhalt.modifier(InSprache()) } // Bögen erben die Schreibrichtung nicht
    .alert(ui(ansicht.rueckfrage?.titel ?? ""), isPresented: Binding(get: { ansicht.rueckfrage != nil }, set: { if !$0 { ansicht.rueckfrage = nil } }), presenting: ansicht.rueckfrage) { f in
      Button(ui(f.knopf), role: .destructive, action: f.los); Button("Abbrechen", role: .cancel) {}
    } message: { Text(ui($0.text)) }
    .alert(ui(ansicht.meldung ?? ""), isPresented: Binding(get: { ansicht.meldung != nil }, set: { if !$0 { ansicht.meldung = nil } })) {}
  }
  /// Alle Beleglisten sind eine Ansicht; sonst verlöre der Wechsel des Filters die Auswahl.
  private var gruppe: String { if case .belege = ansicht.bereich { "belege" } else { ansicht.bereich?.titel ?? "" } }
  private func punkt(_ b: Bereich) -> some View { NaviLabel(titel: ui(b.naviTitel), bild: b.bild).badge(anzahl(b)).tag(b) }
  private func anzahl(_ b: Bereich) -> Int {
    switch b {
    case .termine: stand.termine().filter { $0.datum <= heute() }.count
    case .faelle: stand.faelle(.faellig).count
    case .fuhrpark: stand.fahrzeuge.filter(stand.brauchtAufmerksamkeit).count
    case .postfach: postfach.ungelesen
    default: 0
    }
  }
  @ViewBuilder private var inhalt: some View {
    switch ansicht.bereich ?? .uebersicht {
    case .uebersicht: UebersichtAnsicht()
    case .kalender: KalenderAnsicht()
    case .termine: TermineAnsicht()
    case .aufgaben: AufgabenAnsicht()
    case .postfach: PostfachAnsicht()
    case .fahrer: MeineTourenAnsicht()
    case .touren: TourenAnsicht()
    case .faelle: FaelleAnsicht()
    case .lager: LagerAnsicht()
    case .firmen: FirmenAnsicht()
    case .personal: PersonalAnsicht()
    case .zeiten: ZeitenAnsicht()
    case .fuhrpark: FuhrparkAnsicht()
    case .statistik: StatistikAnsicht()
    case .eingang: FinanzKopf { EingangAnsicht() }
    case .abrechnung: FinanzKopf { AbrechnungAnsicht() }
    case .tanken: FinanzKopf { TankAnsicht() }
    case .belege:
      FinanzKopf { Geteilt { BelegListe() } rechts: {
        if let b = ansicht.auswahl.flatMap(stand.beleg) { BelegAnsicht(id: b.id).id(b.id) }
        else { ContentUnavailableView("Kein Beleg ausgewählt", systemImage: "doc.text", description: Text("Wähle links einen Beleg oder lege mit ⌘N eine Rechnung an.")).frame(maxWidth: .infinity, maxHeight: .infinity) }
      } }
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
        else { Image(systemName: !stand.fehler.isEmpty ? "exclamationmark.icloud" : stand.zuletzt == nil ? "icloud" : "checkmark.icloud").foregroundStyle((!stand.fehler.isEmpty ? Farbe.gelb : stand.zuletzt == nil ? .grau : .gruen).farbe).accessibilityHidden(true) }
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
      ForEach(liste) { b in zeile(b).tag(b.id).contextMenu { BelegKontext(b: b) } }
    }
    .overlay(alignment: .center) {
      if liste.isEmpty { ContentUnavailableView(ansicht.suche.isEmpty ? "Keine Belege" : "Keine Treffer", systemImage: "doc.text.magnifyingglass").allowsHitTesting(false) }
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
        kachel("Überfällig (\(spaet.count))", spaet.reduce(0) { $0 + stand.offen($1) }, spaet.isEmpty ? .primary : Farbe.rot.farbe)
      }
      GridRow { kachel("Umsatz Monat (netto)", umsatz(tag.prefix(7))); kachel("Umsatz \(tag.prefix(4)) (netto)", umsatz(tag.prefix(4))) }
    }.padding(.vertical, 6)
  }
  private func kachel(_ titel: String, _ cent: Int, _ farbe: Color = .primary) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(geld(cent)).font(.headline).monospacedDigit().foregroundStyle(farbe).lineLimit(1).minimumScaleFactor(0.7)
      Text(ui(titel)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
    }
    .frame(maxWidth: .infinity, alignment: .leading).padding(9).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8)).accessibilityElement(children: .combine)
  }
}
