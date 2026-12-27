import AyseKern
import SwiftUI
import UniformTypeIdentifiers

// Bausteine aller Bereiche: Formulare aus Feldbeschreibungen, Anlagen, Listenzeilen, Dateien, Druck und Schreiben.

// MARK: Dateien

@MainActor func frageZiel(_ name: String, _ typ: UTType) -> URL? {
  let p = NSSavePanel(); p.nameFieldStringValue = name.replacingOccurrences(of: "/", with: "-"); p.allowedContentTypes = [typ]
  return p.runModal() == .OK ? p.url : nil
}
@MainActor func waehleDateien(_ typen: [UTType] = [], mehrere: Bool = true) -> [URL] {
  let p = NSOpenPanel(); p.allowsMultipleSelection = mehrere; p.canChooseDirectories = false; p.allowedContentTypes = typen
  return p.runModal() == .OK ? p.urls : []
}
/// Datei in einem eigenen, zufälligen Ordner ablegen – für die Vorschau in anderen Programmen und für Mailanhänge.
func zwischenablage(_ name: String, _ daten: Data) throws -> URL {
  let o = FileManager.default.temporaryDirectory.appendingPathComponent("AyseCRM-" + UUID().uuidString); try FileManager.default.createDirectory(at: o, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
  let u = o.appendingPathComponent(name.replacingOccurrences(of: "/", with: "-")); try daten.write(to: u); return u
}
extension UTType { static let xlsx = UTType(filenameExtension: "xlsx") ?? .data }
private let sichereTypen: [UTType] = [.pdf, .image, .plainText, .commaSeparatedText, .xml, .emailMessage, .audiovisualContent] + ["docx", "xlsx", "pptx", "doc", "xls"].compactMap { UTType(filenameExtension: $0) }

extension Ansicht {
  func sichere(_ name: String, _ typ: UTType, _ inhalt: () throws -> Data) {
    guard let ziel = frageZiel(name, typ) else { return }
    do { try inhalt().write(to: ziel, options: .atomic) } catch { meldung = error.localizedDescription }
  }
  func sichereCsv(_ name: String, _ inhalt: String) { sichere(name + ".csv", .commaSeparatedText) { Data(inhalt.utf8) } }
  func sicherePdf(_ name: String, _ html: String, _ blatt: Druckblatt = .hoch) {
    guard let ziel = frageZiel(name + ".pdf", .pdf) else { return }
    Task { do { try await Drucker.pdf(html, nach: ziel, blatt) } catch { meldung = error.localizedDescription } }
  }
  /// Dokumente und Bilder öffnen; Programme und Skripte aus Mails oder Anlagen nur sichern, nie starten.
  func oeffne(_ name: String, _ daten: Data) {
    let typ = UTType(filenameExtension: (name as NSString).pathExtension)
    guard let typ, sichereTypen.contains(where: { typ.conforms(to: $0) }) else { sichere(name, typ ?? .data) { daten }; return }
    do { NSWorkspace.shared.open(try zwischenablage(name, daten)) } catch { meldung = error.localizedDescription }
  }
  func kopiere(_ t: String) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(t, forType: .string) }
}
/// Druck und PDF als Menü.
struct DruckMenue: View {
  let titel: String, name: String; var blatt = Druckblatt.hoch; let html: () -> String
  @Environment(Ansicht.self) private var ansicht
  var body: some View { Menu(ui(titel)) { Button("Drucken …") { Drucker.drucken(html(), blatt) }; Button("Als PDF sichern …") { ansicht.sicherePdf(name, html(), blatt) } } }
}

// MARK: Formulare

/// Ein Eingabefeld nach seiner Beschreibung.
struct FeldEingabe: View {
  let feld: Feld
  @Binding var d: Datensatz
  var body: some View {
    let titel = ui(feld.titel) + (feld.pflicht ? " *" : "")
    Group {
      switch feld.art {
      case .text: TextField(titel, text: text, prompt: feld.hilfe.isEmpty ? nil : Text(feld.hilfe))
      case .lang: TextField(titel, text: text, prompt: feld.hilfe.isEmpty ? nil : Text(feld.hilfe), axis: .vertical).lineLimit(2...10)
      case .uhr: TextField(titel, text: text, prompt: Text("HH:MM"))
      case .datum: DatumFeld(titel: titel, wert: Binding(get: { d.text(feld.k) }, set: { d.setzeDatum(feld.k, $0) }))
      case .geld: ZahlText(titel: titel + " (€)", wert: zahl, hilfe: feld.hilfe, lesen: { geldLesen($0).map(Double.init) }, schreiben: { geldOhneSymbol(Int($0)) })
      case .zahl: ZahlText(titel: titel, wert: zahl, hilfe: feld.hilfe, lesen: { mengeLesen($0)?.rounded() }, schreiben: zahlText)
      case .ja(let vorgabe): Toggle(titel, isOn: Binding(get: { d.felder[feld.k].map { $0 == .null ? vorgabe : $0 == .bool(true) } ?? vorgabe }, set: { d.felder[feld.k] = .bool($0) }))
      case .wahl(let l): Picker(titel, selection: Binding(get: { l.contains { $0.k == d.text(feld.k) } ? d.text(feld.k) : l[0].k }, set: { d.setze(feld.k, $0) })) { ForEach(l) { Text(ui($0.l)).tag($0.k) } }
      }
    }
  }
  private var text: Binding<String> { Binding(get: { d.text(feld.k) }, set: { d.setze(feld.k, $0) }) }
  private var zahl: Binding<Double?> { Binding(get: { d.zahl(feld.k) }, set: { d.felder[feld.k] = $0.map(Wert.zahl) ?? .null }) }
}
/// Feld, das direkt in der Detailansicht geändert wird: gesichert beim Verlassen, mit Enter oder sofort bei Auswahl und Datum.
struct DirektFeld: View {
  let feld: Feld, d: Datensatz, sichern: (Datensatz) -> Void
  @State private var neu: Datensatz
  @FocusState private var aktiv: Bool
  init(_ feld: Feld, _ d: Datensatz, sichern: @escaping (Datensatz) -> Void) { self.feld = feld; self.d = d; self.sichern = sichern; _neu = State(initialValue: d) }
  var body: some View {
    FeldEingabe(feld: feld, d: $neu).focused($aktiv).onSubmit(sichere).onDisappear(perform: sichere)
      .onChange(of: aktiv) { if !aktiv { sichere() } }
      .onChange(of: neu.felder[feld.k]) { if !aktiv { sichere() } }
      .onChange(of: d.felder[feld.k]) { if !aktiv { neu = d } }
  }
  private func sichere() {
    if case .uhr = feld.art, !neu.text(feld.k).isEmpty, zeitMin(neu.text(feld.k)) == nil { neu.felder[feld.k] = d.felder[feld.k]; return }
    let alt = d.felder[feld.k] ?? .null, w = neu.felder[feld.k] ?? .null; if w == alt || (w == .text("") && alt == .null) { return }
    var x = d; x.felder[feld.k] = w; sichern(x)
  }
}
/// Datum, das auch leer sein darf.
struct DatumFeld: View {
  let titel: String; @Binding var wert: String
  var body: some View {
    LabeledContent(ui(titel)) {
      if wert.isEmpty { Button("Eintragen") { wert = heute() }.accessibilityLabel(titel + " eintragen") }
      else {
        HStack(spacing: 4) {
          DatePicker(ui(titel), selection: Binding(get: { alsDatum(wert) ?? Date() }, set: { wert = isoTag($0) }), displayedComponents: .date).labelsHidden()
          Button { wert = "" } label: { Label(titel + " entfernen", systemImage: "xmark.circle.fill").labelStyle(.iconOnly) }.buttonStyle(.borderless).foregroundStyle(.secondary)
        }
      }
    }
  }
}
/// Zahl oder Betrag, auch leer. Unlesbares wird rot und nicht übernommen.
struct ZahlText: View {
  let titel: String; @Binding var wert: Double?; var hilfe = ""; let lesen: (String) -> Double?, schreiben: (Double) -> String
  @State private var text = ""
  @FocusState private var aktiv: Bool
  var body: some View {
    let leer = text.trimmingCharacters(in: .whitespaces).isEmpty
    TextField(ui(titel), text: $text, prompt: hilfe.isEmpty ? nil : Text(hilfe)).focused($aktiv).foregroundStyle(!leer && (lesen(text) ?? -1) < 0 ? Farbe.rot.farbe : .primary)
      .onAppear { text = wert.map(schreiben) ?? "" }
      .onChange(of: text) { if leer { wert = nil } else if let w = lesen(text), w >= 0 { wert = w } }
      .onChange(of: wert) { if !aktiv { text = wert.map(schreiben) ?? "" } }
      .onChange(of: aktiv) { if !aktiv { text = wert.map(schreiben) ?? "" } }
  }
}
/// Tagesauswahl als „JJJJ-MM-TT“.
struct TagWahl: View {
  let titel: String; @Binding var tag: String; var leer = false
  var body: some View {
    if leer, tag.isEmpty { LabeledContent(ui(titel)) { Button("Datum wählen") { tag = heute() } } } else { HStack { wahl; if leer { Button("Leeren") { tag = "" } } } }
  }
  private var wahl: some View { DatePicker(titel, selection: Binding(get: { alsDatum(tag) ?? Date() }, set: { tag = isoTag($0) }), displayedComponents: .date) }
}
struct MonatWahl: View {
  @Binding var monat: String // „JJJJ-MM“
  var body: some View {
    HStack(spacing: 4) {
      Button { weiter(-1) } label: { Label("Voriger Monat", systemImage: "chevron.left").labelStyle(.iconOnly) }
      Text(monatText(monat + "-01")).frame(minWidth: 120).font(.headline)
      Button { weiter(1) } label: { Label("Nächster Monat", systemImage: "chevron.right").labelStyle(.iconOnly) }
    }
  }
  private func weiter(_ n: Int) { monat = String(plusMonat(monat + "-01", n).prefix(7)) }
}
/// Blatt zum Anlegen und Bearbeiten eines Eintrags.
struct SatzBogen<Zusatz: View>: View {
  let titel: String, abschnitte: [Abschnitt], sichern: (Datensatz) -> Void
  let zusatz: (Binding<Datensatz>) -> Zusatz
  private let vorher: Datensatz
  @State private var d: Datensatz
  @Environment(\.dismiss) private var zu
  init(_ titel: String, _ abschnitte: [Abschnitt], _ d: Datensatz, sichern: @escaping (Datensatz) -> Void, @ViewBuilder zusatz: @escaping (Binding<Datensatz>) -> Zusatz) {
    self.titel = titel; self.abschnitte = abschnitte; self.sichern = sichern; self.zusatz = zusatz; vorher = d; _d = State(initialValue: d)
  }
  var body: some View {
    let felder = abschnitte.flatMap(\.felder)
    let fehlt = felder.filter { $0.pflicht && d.text($0.k).trimmingCharacters(in: .whitespaces).isEmpty }.map(\.titel)
    let uhr = felder.filter { if case .uhr = $0.art { !d.text($0.k).isEmpty && zeitMin(d.text($0.k)) == nil } else { false } }.map(\.titel)
    Bogen(titel: titel, knopf: "Sichern", gesperrt: !fehlt.isEmpty || !uhr.isEmpty, breite: 560, ok: { sichern(d); zu() }) {
      zusatz($d)
      ForEach(abschnitte) { a in Section(a.titel) { ForEach(a.felder) { FeldEingabe(feld: $0, d: $d) } } }
      if !uhr.isEmpty { Text("Uhrzeit bitte als HH:MM: " + uhr.joined(separator: ", ")).foregroundStyle(Farbe.rot.farbe) }
    }.frame(maxHeight: 720)
  }
}
extension SatzBogen where Zusatz == EmptyView {
  init(_ titel: String, _ abschnitte: [Abschnitt], _ d: Datensatz, sichern: @escaping (Datensatz) -> Void) { self.init(titel, abschnitte, d, sichern: sichern) { _ in EmptyView() } }
}

// MARK: Anzeige

/// Ausgefüllte Felder eines Eintrags, leere bleiben weg.
struct FelderAnzeige: View {
  let abschnitte: [Abschnitt], d: Datensatz; var ohne: Set<String> = []
  var body: some View {
    ForEach(abschnitte) { a in
      let l = a.felder.compactMap { f in ohne.contains(f.k) ? nil : feldText(f, d).map { (f, $0) } }
      if !l.isEmpty { Section(a.titel) { ForEach(l, id: \.0.k) { f, t in LabeledContent(f.titel) { Text(t).textSelection(.enabled).multilineTextAlignment(.trailing) } } } }
    }
  }
}
func feldText(_ f: Feld, _ d: Datensatz) -> String? {
  let t = d.text(f.k)
  switch f.art {
  case .datum: return t.isEmpty ? nil : datumText(t)
  case .geld: return d.zahl(f.k) == nil ? nil : geld(d.cent(f.k))
  case .zahl: return d.zahl(f.k).map { mitEinheit(Int($0)) }
  case .ja(let v): return d.felder[f.k] == nil || d.felder[f.k] == .null || d.wahr(f.k) == v ? nil : d.wahr(f.k) ? "ja" : "nein"
  case .wahl(let l): return t.isEmpty ? nil : l.text(t)
  default: return t.isEmpty ? nil : t
  }
}
struct Zeile: View {
  let titel: String; var rechts = ""; var unten = ""; var marke: (text: String, farbe: Farbe)?
  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      HStack { Text(titel).fontWeight(.medium).lineLimit(1); Spacer(); if !rechts.isEmpty { Text(rechts).monospacedDigit().foregroundStyle(.secondary) } }
      if !unten.isEmpty || marke != nil { HStack(alignment: .top) { Text(unten).font(.callout).foregroundStyle(.secondary).lineLimit(2); Spacer(); if let marke { Marke(marke: marke) } } }
    }.padding(.vertical, 2).contentShape(Rectangle()).accessibilityElement(children: .combine)
  }
}
struct Hinweise: View {
  let l: [Hinweis]
  var body: some View { ForEach(l) { h in Label(h.text, systemImage: h.farbe == .rot ? "exclamationmark.triangle.fill" : "info.circle").foregroundStyle(h.farbe.farbe).font(.callout) } }
}
/// Kopf einer Detailansicht: worum es geht, groß und zuerst.
struct Kopf: View {
  let titel: String; var marke: (text: String, farbe: Farbe)?
  var body: some View { HStack { Text(titel).font(.title2.weight(.semibold)).textSelection(.enabled).accessibilityAddTraits(.isHeader); Spacer(); if let marke { Marke(marke: marke) } } }
}
/// Kacheln nebeneinander; in schmalen Fenstern brechen sie um, statt Text abzuschneiden.
struct Kacheln<Inhalt: View>: View {
  @ViewBuilder let inhalt: Inhalt
  var body: some View { ViewThatFits(in: .horizontal) { HStack { inhalt }; LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 8)], spacing: 8) { inhalt } } }
}
struct Kachel: View {
  let titel: String, wert: String; var farbe = Color.primary
  var body: some View {
    VStack(alignment: .leading, spacing: 2) { Text(wert).font(.title3.weight(.semibold)).monospacedDigit().foregroundStyle(farbe).lineLimit(1).minimumScaleFactor(0.6); Text(ui(titel)).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
      .frame(minWidth: 90, maxWidth: .infinity, alignment: .leading).padding(10).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8)).accessibilityElement(children: .combine)
  }
}
/// Liste links, ausgewählter Eintrag rechts.
struct Geteilt<Links: View, Rechts: View>: View {
  @ViewBuilder let links: Links; @ViewBuilder let rechts: Rechts
  var body: some View {
    HSplitView { links.frame(minWidth: 320, idealWidth: 360, maxWidth: 480, maxHeight: .infinity); rechts.frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity) }
  }
}
struct Leer: View { let titel: String; var bild = "tray"; var body: some View { ContentUnavailableView(ui(titel), systemImage: bild).frame(maxWidth: .infinity, maxHeight: .infinity) } }

/// Tabelle mit fester Kopfzeile aus fertigen Texten.
struct TextTabelle: View {
  let kopf: [String], zeilen: [[String]]
  var body: some View {
    ScrollView(.horizontal) {
      Grid(alignment: .leading, horizontalSpacing: 11, verticalSpacing: 6) {
        GridRow { ForEach(kopf.indices, id: \.self) { Text(ui(kopf[$0])).font(.caption.weight(.semibold)).foregroundStyle(.secondary).gridColumnAlignment($0 == 0 ? .leading : .trailing) } }
        Divider()
        ForEach(zeilen.indices, id: \.self) { i in GridRow { ForEach(zeilen[i].indices, id: \.self) { Text(zeilen[i][$0]).font(.callout).monospacedDigit().lineLimit(2).textSelection(.enabled) } } }
      }.padding(.vertical, 6)
    }
  }
}

// MARK: Anlagen

struct AnlagenTeil: View {
  let id: String; var arten: [String] = []
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @State private var laedt = ""
  @State private var scannt = false
  var body: some View {
    Section("Anlagen") {
      ForEach(stand.anlagen(id)) { a in
        HStack {
          Image(systemName: a.text("mimeType").hasPrefix("image/") ? "photo" : "doc").foregroundStyle(.secondary).accessibilityHidden(true)
          Button(a.text("anzeigename")) { hole(a) { ansicht.oeffne(a.text("anzeigename"), $0) } }.buttonStyle(.link).lineLimit(1)
          Spacer()
          if laedt == a.id { ProgressView().controlSize(.small) } else if !a.wahr("vorhanden") { Text("wird hochgeladen").font(.caption).foregroundStyle(.secondary) }
          Text(ByteCountFormatter.string(fromByteCount: Int64(a.cent("groesseBytes")), countStyle: .file)).font(.caption).foregroundStyle(.secondary)
          Menu {
            Button("Sichern unter …") { hole(a) { d in ansicht.sichere(a.text("anzeigename"), UTType(filenameExtension: (a.text("anzeigename") as NSString).pathExtension) ?? .data) { d } } }
            Button("Löschen …", role: .destructive) { ansicht.frage("„\(a.text("anzeigename"))“ löschen?", "Die Datei wird auf allen Geräten gelöscht.", "Löschen") { stand.loescheAnlage(a) } }
          } label: { Label("Mehr zu \(a.text("anzeigename"))", systemImage: "ellipsis").labelStyle(.iconOnly) }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        }
      }
      HStack {
      if arten.isEmpty { Button("Datei hinzufügen …", systemImage: "paperclip") { dazu("") } }
      else { Menu { ForEach(arten, id: \.self) { a in Button(a) { dazu(a + " – ") } } } label: { Label("Dokument hinzufügen", systemImage: "paperclip") }.fixedSize() }
      Button("Scannen …", systemImage: "scanner") { scannt = true }
      }.sheet(isPresented: $scannt) { ScannerBogen { lege($0, "") } }
    }
    .dropDestination(for: URL.self) { l, _ in lege(l, ""); return !l.isEmpty }
  }
  private func dazu(_ vorspann: String) { lege(waehleDateien(), vorspann) }
  private func lege(_ l: [URL], _ vorspann: String) {
    for u in l where u.isFileURL { do { try stand.legeAnlage(id, name: u.lastPathComponent, daten: Data(contentsOf: u), vorspann: vorspann) } catch { ansicht.meldung = error.localizedDescription } }
  }
  private func hole(_ a: Datensatz, _ dann: @escaping (Data) -> Void) {
    laedt = a.id
    Task { do { dann(try await stand.ladeAnlage(a)) } catch { ansicht.meldung = error.localizedDescription }; laedt = "" }
  }
}

// MARK: Schreiben

/// Nachricht prüfen und über das eigene Postfach, das Mailprogramm oder als Brief verschicken.
struct SchreibenBogen: View {
  @State var s: Schreiben
  var zu = Zuordnung()
  /// Anschrift für den Brief; nil = kein Brief
  var anschrift: [String]?
  var anhaenge: [MailAnhang] = []
  /// Name für die Empfangsbestätigung unter dem Brief
  var empfang = ""
  /// Zweite Seite des Briefs, fertiges HTML
  var beilage = ""
  /// Kündigungen brauchen die Schriftform: nur drucken
  var nurBrief = false
  /// Wird aufgerufen, wenn die Nachricht verschickt ist und das nicht schon das Postfach vermerkt hat.
  /// Einmal nach dem Senden oder Drucken
  var nachher: (() -> Void)?
  var vermerke: ((Schreiben, String) -> Void)?
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(Postfach.self) private var postfach
  @Environment(\.dismiss) private var schliesse
  @State private var laeuft = false
  @State private var fehler = ""
  @State private var offen = false
  @State private var gedruckt = false
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Nachricht").font(.headline)
      TextField("An", text: $s.an); TextField("Betreff", text: $s.betreff)
      TextEditor(text: $s.text).font(.body).frame(minHeight: 260).overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary)).accessibilityLabel("Text der Nachricht")
      if !anhaenge.isEmpty { Label(anhaenge.map(\.name).joined(separator: ", "), systemImage: "paperclip").font(.callout).foregroundStyle(.secondary) }
      if !fehler.isEmpty { Text(fehler).foregroundStyle(Farbe.rot.farbe) }
      if offen { HStack { Text("Wurde die E-Mail abgeschickt?"); Button("Ja, vermerken") { vermerke?(s, "E-Mail"); nachher?(); schliesse() } } }
      HStack {
        Button("Text kopieren") { ansicht.kopiere(s.text) }
        if let anschrift {
          Button("Brief drucken …") { Drucker.drucken(brief(anschrift), .brief); alsBrief() }
          Button("Brief als PDF …") { ansicht.sicherePdf(s.betreff, brief(anschrift), .brief); alsBrief() }
          Button("Als Vorlage merken") { _ = stand.merkeVorlage(betreff: s.betreff, text: s.text); ansicht.meldung = "Vorlage „\(s.betreff)“ gemerkt" }.help("Steht danach unter „Brief schreiben“ zur Wahl")
        }
        Spacer()
        Button("Schließen", role: .cancel) { schliesse() }.keyboardShortcut(.cancelAction)
        if !nurBrief { Button("Im Mailprogramm") { mailprogramm() } }
        if !nurBrief, !postfach.konten.isEmpty { Button(laeuft ? "Sendet …" : "Senden") { sende() }.buttonStyle(.borderedProminent).disabled(laeuft || mailAdressen(s.an).isEmpty) }
      }
    }.textFieldStyle(.roundedBorder).padding(20).frame(width: 720)
  }
  private func brief(_ an: [String]) -> String { stand.briefHtml(an: an, betreff: s.betreff, text: s.text, empfang: empfang).replacingOccurrences(of: "</body>", with: beilage + "</body>") }
  private func alsBrief() { if !gedruckt { gedruckt = true; vermerke?(s, "Brief"); nachher?() } }
  private func sende() {
    laeuft = true; fehler = ""; var e = MailEntwurf(); e.an = s.an; e.betreff = s.betreff; e.text = s.text; e.anhaenge = anhaenge
    Task {
      do { try await postfach.sende(e, konto: zu.fallId.isEmpty ? "ALLGEMEIN" : "SCHADEN", zu: zu); if zu == Zuordnung() { vermerke?(s, "E-Mail") }; if !gedruckt { nachher?() }; schliesse(); if !postfach.fehler.isEmpty { ansicht.meldung = postfach.fehler } }
      catch { fehler = error.localizedDescription }
      laeuft = false
    }
  }
  private func mailprogramm() {
    guard let d = NSSharingService(named: .composeEmail) else { fehler = "Auf diesem Mac ist kein Mailprogramm eingerichtet"; return }
    do {
      d.recipients = mailAdressen(s.an); d.subject = s.betreff; let l: [Any] = [s.text] + (try anhaenge.map { try zwischenablage($0.name, $0.daten) })
      guard d.canPerform(withItems: l) else { fehler = "Das Mailprogramm nimmt die Nachricht nicht an"; return }
      d.perform(withItems: l); offen = vermerke != nil
    } catch { fehler = error.localizedDescription }
  }
}
