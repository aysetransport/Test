import AyseKern
import SwiftUI

// Suche über alle Bereiche (⌘K), Befehle mit „>“, Rechner mit „=“, Favoriten und zuletzt Geöffnetes

/// Merkliste auf diesem Mac: „Bereich:Kennung“, neueste zuerst.
enum Merkliste {
  static func lies(_ k: String) -> [String] { UserDefaults.standard.stringArray(forKey: k) ?? [] }
  static func vorn(_ k: String, _ w: String, hoechstens n: Int) { UserDefaults.standard.set(Array(([w] + lies(k).filter { $0 != w }).prefix(n)), forKey: k) }
  static func wechsle(_ k: String, _ w: String) { let l = lies(k); UserDefaults.standard.set(l.contains(w) ? l.filter { $0 != w } : l + [w], forKey: k) }
}
extension Bereich {
  static let alleEinfachen: [Bereich] = gruppen.flatMap(\.bereiche) + [.eingang, .abrechnung, .tanken]
  /// Bereiche, deren Einträge sich als Favorit merken lassen, mit ihrer Tabelle.
  var tabelle: String? { switch self { case .faelle: "faelle"; case .firmen: "auftraggeber"; case .personal: "mitarbeiter"; case .fuhrpark: "fahrzeuge"; case .touren: "touren"; case .lager: "lager"; default: nil } }
}
extension Ansicht {
  func oeffne(_ z: Treffer.Ziel, _ stand: Stand) {
    switch z {
    case .firma(let i): zeige(.firmen, i); case .fall(let i): zeige(.faelle, i); case .person(let i): zeige(.personal, i); case .fahrzeug(let i): zeige(.fuhrpark, i); case .aufgabe(let i): zeige(.aufgaben, i)
    case .lager(let i): zeige(.lager, i); case .eingang(let i): zeige(.eingang, i); case .tour(let i): if let t = stand.satz("touren", i) { zeigeTour(t) }; case .beleg(let i): if let b = stand.beleg(i) { zeigeBeleg(b) }
    }
  }
  /// Gemerkten Eintrag „Bereich:Kennung“ als Treffer.
  func gemerkt(_ s: String, _ stand: Stand) -> Treffer? {
    let t = s.split(separator: ":", maxSplits: 1).map(String.init); guard t.count == 2, let d = stand.satz(t[0], t[1]) else { return nil }
    switch t[0] {
    case "faelle": return Treffer(gruppe: "", text: "Fall \(d.text("fallnummer"))", unten: stand.anzeigeName(d), ziel: .fall(d.id))
    case "auftraggeber": return Treffer(gruppe: "", text: d.text("name"), unten: "Firma", ziel: .firma(d.id))
    case "mitarbeiter": return Treffer(gruppe: "", text: d.text("name"), unten: "Personal", ziel: .person(d.id))
    case "fahrzeuge": return Treffer(gruppe: "", text: d.text("kennzeichen"), unten: "Fahrzeug", ziel: .fahrzeug(d.id))
    case "touren": return Treffer(gruppe: "", text: stand.tourText(d), unten: datumText(d.text("datum")), ziel: .tour(d.id))
    case "lager": return Treffer(gruppe: "", text: d.text("artikel"), unten: "Lager", ziel: .lager(d.id))
    default: return nil
    }
  }
  /// Was sich überall neu anlegen lässt; im Neu-Menü und als Befehl in der Suche.
  /// Reihenfolge und Gruppen wie „＋ Neu“ in der Windows-App; was zum offenen Bereich passt, steht oben.
  func neues(_ stand: Stand, _ postfach: Postfach) -> [(titel: String, bild: String, gruppe: Int, los: () -> Void)] {
    let liste: [(Bereich, String, String, Int, () -> Void)] = [
      (.faelle, "Neuer Schadensfall", "exclamationmark.triangle", 0, { self.oeffneBogen { FallBogen(f: stand.neuerFall()) } }),
      (.touren, "Neue Tour", "truck.box", 0, { self.bereich = .touren; self.satz = stand.neueTour(self.tag) }),
      (.firmen, "Neue Firma", "building.2", 0, { self.neueFirma(stand) }),
      (.uebersicht, "Neuer Interessent", "person.crop.circle.badge.plus", 1, { self.oeffneBogen { InteressentBogen() } })]
      + (postfach.konten.isEmpty ? [] : [(.postfach, "Neue E-Mail", "square.and.pencil", 1, { self.schreibe(postfach) })]) + [
      (.uebersicht, "Brief schreiben", "envelope", 1, { self.oeffneBogen { BriefBogen() } }),
      (.aufgaben, "Neue Aufgabe", "checkmark.circle", 1, { self.oeffneBogen { AufgabeBogen(a: stand.neueAufgabe()) } }),
      (.personal, "Neues Personal", "person.2", 2, { self.oeffneBogen { MaBogen(m: Datensatz(["id": .text(kennung()), "aktiv": .bool(true), "rolle": .text("BEIDES")])) } }),
      (.kalender, "Neue Abwesenheit", "calendar.badge.minus", 2, { self.oeffneBogen { AbwesenheitBogen(x: neueAbwesenheit("")) } }),
      (.zeiten, "Fahrerkarte einlesen", "person.text.rectangle", 2, { FahrerkartenBogen.waehle(stand, self) }),
      (.fuhrpark, "Neues Fahrzeug", "steeringwheel", 2, { self.oeffneBogen { FahrzeugBogen(z: Datensatz(["id": .text(kennung()), "status": .text("AKTIV"), "art": .text("TRANSPORTER")])) } }),
      (.belege(.offen), "Neue Rechnung", "doc.text", 3, { self.blatt = .neu("RECHNUNG") }),
      (.uebersicht, "Neues Angebot", "doc.plaintext", 3, { self.blatt = .neu("ANGEBOT") }),
      (.uebersicht, "Rechnung aus Touren", "doc.badge.gearshape", 3, { self.oeffneBogen { AusTouren() } }),
      (.uebersicht, "Preis kalkulieren", "plus.forwardslash.minus", 3, { self.oeffneBogen { KalkulatorBogen(k: stand.neueKalkulation()) } }),
      (.uebersicht, "Monatsabrechnung", "calendar.badge.checkmark", 3, { self.bereich = .abrechnung }),
      (.uebersicht, "Tour aus Rollkarte (PDF)", "doc.viewfinder", 3, { RollkarteBogen.waehle(self) })]
    let passt = { (b: Bereich) in b != .uebersicht && b == self.bereich?.navi }
    return (liste.filter { passt($0.0) } + liste.filter { !passt($0.0) }).map { ($0.1, $0.2, passt($0.0) ? 0 : $0.3, $0.4) }
  }
  func neueFirma(_ stand: Stand) { oeffneBogen { SatzBogen("Neue Firma", firmaFelder, Datensatz(["id": .text(kennung()), "status": .text("AKTIV")])) { let id = stand.speichereFirma($0); self.zeige(.firmen, id) } } }
}
struct NeuListe: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(Postfach.self) private var postfach
  var body: some View { let l = ansicht.neues(stand, postfach); ForEach(l.indices, id: \.self) { i in if i > 0, l[i].gruppe != l[i - 1].gruppe { Divider() }; Button(ui(l[i].titel), systemImage: l[i].bild, action: l[i].los) } }
}
struct NeuMenue: View {
  var body: some View { Menu { NeuListe() } label: { Label("Neu", systemImage: "plus").labelStyle(.titleAndIcon) }.menuStyle(.button).buttonStyle(.borderedProminent).tint(.markeFlaeche).help("In jedem Bereich etwas neu anlegen") }
}
struct SucheBogen: View {
  private struct Punkt: Identifiable { let id: Int; let gruppe: String, text: String, unten: String, bild: String; let los: () -> Void }
  @State var s = ""
  @State private var wahl: Int?
  @FocusState private var feld: Bool
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(Postfach.self) private var postfach
  @Environment(\.openSettings) private var einstellungen
  @Environment(\.dismiss) private var zu
  var body: some View {
    let l = punkte
    VStack(spacing: 0) {
      TextField("Suchen, > für Befehle, = zum Rechnen", text: $s).textFieldStyle(.plain).font(.title3).padding(14).focused($feld).onSubmit { los(l.first { $0.id == wahl } ?? l.first) }
        .onKeyPress(.downArrow) { wahl = min((wahl ?? -1) + 1, l.count - 1); return .handled }.onKeyPress(.upArrow) { wahl = max((wahl ?? 1) - 1, 0); return .handled }
      Divider()
      ScrollViewReader { rolle in
        List(selection: $wahl) {
          ForEach(l) { p in
            VStack(alignment: .leading, spacing: 4) {
              if p.id == 0 || l[p.id - 1].gruppe != p.gruppe { Text(p.gruppe).font(.caption.weight(.semibold)).foregroundStyle(.secondary) }
              Button { los(p) } label: { Label { Zeile(titel: p.text, unten: p.unten) } icon: { Image(systemName: p.bild) } }.buttonStyle(.plain)
            }.tag(p.id).id(p.id)
          }
        }.overlay { if l.isEmpty { Leer(titel: s.count > 1 ? "Nichts gefunden" : "Mindestens zwei Zeichen eingeben", bild: "magnifyingglass").allowsHitTesting(false) } }.onChange(of: wahl) { if let wahl { rolle.scrollTo(wahl) } }
      }
    }.frame(width: 620, height: 460).onAppear { feld = true }.onChange(of: s) { wahl = nil }.background { Button("Schließen") { zu() }.keyboardShortcut(.cancelAction).hidden() }
  }
  private func los(_ p: Punkt?) { if let p { zu(); DispatchQueue.main.async { p.los() } } }
  private var punkte: [Punkt] {
    var l: [Punkt] = []; func dazu(_ g: String, _ t: String, _ u: String, _ b: String, _ los: @escaping () -> Void) { l.append(Punkt(id: l.count, gruppe: g, text: t, unten: u, bild: b, los: los)) }
    func treffer(_ g: String, _ t: Treffer) { dazu(g, t.text, t.unten, "arrow.right.circle") { ansicht.oeffne(t.ziel, stand) } }
    let q = s.trimmingCharacters(in: .whitespaces)
    if q.hasPrefix("=") { if let w = rechne(String(q.dropFirst())) { let t = w.formatted(.number.precision(.fractionLength(0...6)).locale(Locale(identifier: "de_DE"))); dazu("Rechner", "= " + t, "Kopiert das Ergebnis", "equal.circle") { ansicht.kopiere(t) } }; return l }
    let suche = q.hasPrefix(">") ? q.dropFirst().trimmingCharacters(in: .whitespaces) : q
    if q.isEmpty {
      for t in Merkliste.lies("favoriten").compactMap({ ansicht.gemerkt($0, stand) }) { treffer("Favoriten", t) }
      for t in Merkliste.lies("zuletzt").compactMap({ ansicht.gemerkt($0, stand) }) { treffer("Zuletzt geöffnet", t) }
      return l
    }
    if !q.hasPrefix(">") { for t in stand.sucheUeberall(q) { treffer(t.gruppe, t) } }
    let passt = { (t: String) in suche.isEmpty || t.localizedCaseInsensitiveContains(suche) }
    guard q.hasPrefix(">") || q.count > 1 else { return l }
    for n in ansicht.neues(stand, postfach) where passt(n.titel) { dazu("Befehle", n.titel, "", n.bild, n.los) }
    if passt("Sicherung speichern") { dazu("Befehle", "Sicherung speichern", "", "externaldrive") { ansicht.sichereAlles(stand) } }
    if passt("Notfall") { dazu("Befehle", "Notfall", "", "sos") { ansicht.oeffneBogen { NotfallBogen() } } }
    if passt("Datenqualität prüfen") { dazu("Befehle", "Datenqualität prüfen", "", "stethoscope") { ansicht.oeffneBogen { DatenqualitaetBogen() } } }
    if passt("Einstellungen") { dazu("Befehle", "Einstellungen", "", "gearshape") { einstellungen() } }
    for b in Bereich.alleEinfachen { let t = b == .belege(.offen) ? b.naviTitel : b.titel; if passt("Gehe zu " + t) { dazu("Befehle", "Gehe zu " + t, "", b.bild) { ansicht.bereich = b } } }
    return l
  }
}
/// Stern für den gewählten Eintrag; Favoriten stehen in der leeren Suche (⌘K).
struct FavoritKnopf: View {
  @Environment(Ansicht.self) private var ansicht
  @State private var stand = Merkliste.lies("favoriten")
  var body: some View {
    let k = ansicht.bereich?.tabelle.flatMap { t in ansicht.satz.map { t + ":" + $0 } }
    Button(k.map(stand.contains) == true ? "Favorit entfernen" : "Als Favorit merken", systemImage: k.map(stand.contains) == true ? "star.fill" : "star") { if let k { Merkliste.wechsle("favoriten", k); stand = Merkliste.lies("favoriten") } }.disabled(k == nil).help("Favoriten stehen in der Suche (⌘K)")
      .onChange(of: k) { if let k { Merkliste.vorn("zuletzt", k, hoechstens: 8) } }
  }
}
