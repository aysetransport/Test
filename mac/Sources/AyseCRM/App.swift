import AyseKern
import SwiftUI

/// Was gerade angezeigt wird – gemeinsam für Fenster und Menüleiste.
@MainActor @Observable final class Ansicht {
  /// Beim Start wieder der zuletzt geöffnete Bereich
  var bereich: Bereich? = Bereich.alleEinfachen.first { $0.naviTitel == UserDefaults.standard.string(forKey: "bereich") } ?? .uebersicht { didSet { if bereich != oldValue { satz = nil; suche = ""; UserDefaults.standard.set(bereich?.naviTitel, forKey: "bereich") } } }
  var filter: BelegFilter? {
    get { if case .belege(let f) = bereich { f } else { nil } }
    set { if let newValue { bereich = .belege(newValue) } }
  }
  /// Ausgewählter Beleg
  var auswahl: String?
  /// Ausgewählter Eintrag des Bereichs (Fall, Firma, Fahrzeug …)
  var satz: String?
  var tag = heute()
  var suche = ""
  var blatt: Blatt?
  var bogen: Bogenblatt?
  var rueckfrage: Rueckfrage?
  var meldung: String?
  /// Gerade abgeschickte Mail, die sich noch zurückholen lässt
  var ausgang: String?
  /// Zuletzt im Postfach gedrückte Taste
  var mailTaste: MailTaste?
  /// Verlauf für Zurück und Vor; `springt` ist das Ziel eines laufenden Sprungs
  var rueckwaerts: [Ort] = []
  var vorwaerts: [Ort] = []
  @ObservationIgnored var springt: Ort?
  /// Ein offener Dialog darf nicht durch einen anderen ersetzt werden, sonst ist die Eingabe weg.
  var belegt: Bool { bogen != nil || blatt != nil }

  func zeige(_ b: Bereich, _ id: String) { bereich = b; satz = id }
  func zeigeBeleg(_ b: Datensatz) { bereich = .belege(b.status == "ENTWURF" ? .entwuerfe : .alle); auswahl = b.id }
  func zeigeTour(_ t: Datensatz) { tag = t.text("datum"); zeige(.touren, t.id) }
  func oeffneBogen(@ViewBuilder _ v: () -> some View) { bogen = Bogenblatt(inhalt: AnyView(v())) }
  /// Rückfrage vor allem, was sich nicht zurücknehmen lässt.
  func frage(_ titel: String, _ text: String, _ knopf: String, _ los: @escaping () -> Void) { rueckfrage = Rueckfrage(titel: titel, text: text, knopf: knopf, los: los) }
}
struct Bogenblatt: Identifiable { let id = UUID(); let inhalt: AnyView }
struct Rueckfrage { let titel: String, text: String, knopf: String; let los: () -> Void }
enum Bereich: Hashable {
  case uebersicht, kalender, termine, aufgaben, postfach, fahrer, touren, faelle, lager, firmen, personal, zeiten, fuhrpark, statistik, belege(BelegFilter), eingang, abrechnung, tanken
  var titel: String {
    switch self {
    case .uebersicht: "Übersicht"; case .kalender: "Kalender"; case .termine: "Termine"; case .aufgaben: "Aufgaben"; case .postfach: "Postfach"; case .fahrer: "Meine Touren"; case .touren: "Touren"; case .faelle: "Schäden"; case .lager: "Lager"; case .firmen: "Firmen"
    case .personal: "Personal"; case .zeiten: "Zeiten"; case .fuhrpark: "Fuhrpark"; case .statistik: "Statistik"; case .belege(let f): f.rawValue; case .eingang: "Eingangsrechnungen"; case .abrechnung: "Abrechnung"; case .tanken: "Tankbelege"
    }
  }
  var bild: String {
    switch self {
    case .uebersicht: "house"; case .kalender: "calendar"; case .termine: "calendar.badge.clock"; case .aufgaben: "checkmark.circle"; case .postfach: "envelope"; case .fahrer: "location"; case .touren: "truck.box"; case .faelle: "exclamationmark.triangle"; case .lager: "shippingbox"; case .firmen: "building.2"
    case .personal: "person.2"; case .zeiten: "stopwatch"; case .fuhrpark: "steeringwheel"; case .statistik: "chart.bar"; case .eingang: "tray.and.arrow.down"; case .abrechnung: "calendar.badge.checkmark"; case .tanken: "fuelpump"
    case .belege(let f):
      switch f {
      case .offen: "eurosign.circle"; case .ueberfaellig: "exclamationmark.circle"; case .bezahlt: "checkmark.circle"; case .entwuerfe: "pencil"
      case .angebote: "doc.plaintext"; case .gutschriften: "arrow.uturn.backward.circle"; case .alle: "doc.on.doc"; case .storniert: "xmark.bin"
      }
    }
  }
}
enum Blatt: Identifiable, Equatable {
  case anmeldung, neu(String), zahlung(String), gutschrift(String), korrigieren(String), berichtigen(String)
  var id: String { "\(self)" }
}

@main struct AyseApp: App {
  @NSApplicationDelegateAdaptor private var delegat: Delegat
  @State private var ansicht = Ansicht()
  @AppStorage("sprache") private var sprache = "de"
  /// Menüleiste und Systemdialoge richten sich danach, wirksam ab dem nächsten Start.
  init() {
    UserDefaults.standard.set([aktuelleSprache()], forKey: "AppleLanguages")
    UserDefaults.standard.set(0, forKey: "AppleAccentColor") // Rot für Auswahl und Schalter, nur in dieser App
  }

  var body: some Scene {
    Window("Ayse CRM", id: "haupt") {
      Hauptfenster().environment(delegat.stand).environment(delegat.postfach).environment(ansicht).frame(minWidth: 1000, minHeight: 600).id(sprache).modifier(InSprache())
    }
    .defaultSize(width: 1280, height: 820)
    .commands {
      let stand = delegat.stand, zu = stand.token.isEmpty || ansicht.belegt
      CommandGroup(replacing: .newItem) {
        Button("Neue Rechnung …") { ansicht.blatt = .neu("RECHNUNG") }.keyboardShortcut("n").disabled(zu)
        Button("Neues Angebot …") { ansicht.blatt = .neu("ANGEBOT") }.keyboardShortcut("n", modifiers: [.command, .shift]).disabled(zu)
      }
      CommandGroup(after: .newItem) {
        Menu("Neu anlegen") { NeuListe().environment(stand).environment(ansicht).environment(delegat.postfach) }.disabled(zu)
        Divider(); Button("Sicherung speichern …") { ansicht.sichereAlles(stand) }
      }
      CommandGroup(replacing: .textEditing) { Button("Suchen und Befehle …") { ansicht.oeffneBogen { SucheBogen() } }.keyboardShortcut("k").disabled(zu) }
      CommandGroup(replacing: .printItem) {
        Button("Drucken …") { mitBeleg { Drucker.drucken(stand.belegHtml($0)) } }.keyboardShortcut("p").disabled(ansicht.filter == nil || ansicht.auswahl == nil)
      }
      CommandGroup(replacing: .undoRedo) {
        Button("Widerrufen") { NSApp.sendAction(Selector(("undo:")), to: nil, from: nil) }.keyboardShortcut("z")
        Button("Wiederholen") { NSApp.sendAction(Selector(("redo:")), to: nil, from: nil) }.keyboardShortcut("z", modifiers: [.command, .shift])
        Button("Tourenplan zurücknehmen") { if let tag = stand.tourRueckgaengig() { ansicht.bereich = .touren; ansicht.tag = tag } }.keyboardShortcut("z", modifiers: [.command, .option]).disabled(!stand.kannRueckgaengig)
      }
      CommandMenu("Gehe zu") {
        Button("Zurück") { ansicht.geheZurueck() }.keyboardShortcut("[").disabled(zu || ansicht.rueckwaerts.isEmpty)
        Button("Vor") { ansicht.geheVor() }.keyboardShortcut("]").disabled(zu || ansicht.vorwaerts.isEmpty)
        let l = sichtbareBereiche()
        ForEach(Bereich.gruppen, id: \.titel) { g in
          Section(ui(g.titel)) { ForEach(l.filter(g.bereiche.contains), id: \.self) { b in
            Button(ui(b.naviTitel)) { ansicht.bereich = b }.keyboardShortcut(l.firstIndex(of: b).flatMap { $0 < 9 ? KeyboardShortcut(KeyEquivalent(Character("\($0 + 1)"))) : nil }).disabled(zu)
          } }
        }
      }
      CommandGroup(after: .toolbar) { Button("Jetzt abgleichen") { gleicheAb(stand, delegat.postfach) }.keyboardShortcut("r").disabled(stand.token.isEmpty) }
      CommandGroup(replacing: .help) { Button("Tastenkürzel") { ansicht.oeffneBogen { TastenBogen() } }.disabled(zu) }
    }
    Settings { EinstellungenAnsicht().environment(delegat.stand).environment(delegat.postfach).modifier(InSprache()) }
  }
  private func mitBeleg(_ arbeit: (Datensatz) -> Void) {
    if let b = ansicht.auswahl.flatMap(delegat.stand.beleg), !b.wahr("extern") { arbeit(b) }
  }
}

@MainActor final class Delegat: NSObject, NSApplicationDelegate {
  let stand: Stand = {
    // Tests: eigener Datenordner, Token aus einer Datei darin – nie die echten Daten oder der Schlüsselbund.
    if let test = ProcessInfo.processInfo.environment["AYSE_DATEN"] {
      let ordner = URL(fileURLWithPath: test)
      return Stand(ordner: ordner, token: (try? String(contentsOf: ordner.appendingPathComponent("token"), encoding: .utf8)) ?? "") { _ in }
    }
    let ordner = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("AyseCRM")
    return Stand(ordner: ordner, token: Schluesselbund.lies(), tokenMerken: Schluesselbund.merke)
  }()
  /// Mail-Passwörter liegen nur im Schlüsselbund, im Test in einer Datei des Testordners.
  private(set) lazy var postfach = Postfach(stand) { k in
    if let test = ProcessInfo.processInfo.environment["AYSE_DATEN"] { return (try? String(contentsOf: URL(fileURLWithPath: test).appendingPathComponent("postfach-" + k.art), encoding: .utf8)) ?? "" }
    return Schluesselbund.lies("postfach-" + k.art)
  }
  private var uhr: Timer?, mailUhr: Timer?, dienst: Timer?
  /// Text aus PDFs und Fotos für die Suche; nur Dateien, die auf diesem Mac liegen, je Lauf höchstens 20.
  private func leseAnlagenTexte() {
    var t = stand.anlagenTexte(); let neu = stand.alle("anlagen").filter { a in t[a.id] == nil && (a.text("mimeType") == "application/pdf" || a.text("mimeType").hasPrefix("image/")) && FileManager.default.fileExists(atPath: stand.anlageDatei(a).path) }.prefix(20); guard !neu.isEmpty else { return }
    Task { for a in neu { guard let d = try? Data(contentsOf: stand.anlageDatei(a)) else { continue }; t[a.id] = String(((try? await erkenneText(d)) ?? "").prefix(20000)) }; if !stand.token.isEmpty { stand.merkeAnlagenTexte(t) } }
  }
  /// Tägliche Sicherung, Mitteilung und Fahrerkarten-Ordner.
  private func hintergrund() {
    guard !stand.token.isEmpty else { return }
    stand.sichereTaeglich(); tagesmitteilung(stand); let o = stand.einstellung("tachoOrdner")
    leseAnlagenTexte()
    if let v = appVersion, UserDefaults.standard.string(forKey: "updateGeprueft") != heute() { Task { do { stand.neueApp = try await sucheNeuereApp(installiert: v); if stand.neueApp == nil { UserDefaults.standard.set(heute(), forKey: "updateGeprueft") } } catch {} } } // Ohne Netz: beim nächsten Durchlauf wieder
    if !o.isEmpty, let t = stand.leseTachoOrdner(URL(fileURLWithPath: o)) { stand.hinweis = t }
  }

  func applicationDidFinishLaunching(_ n: Notification) {
    uhr = Timer.scheduledTimer(withTimeInterval: 45, repeats: true) { [stand] _ in Task { @MainActor in await stand.pruefeStand() } }
    mailUhr = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [postfach, stand] _ in Task { @MainActor in
      await postfach.sendeFaellige(); let pause = (Double(stand.einstellung("mailIntervall", "5")) ?? 5) * 60 - 15
      if postfach.zuletzt.map({ Date().timeIntervalSince($0) >= pause }) ?? true { await postfach.rufeAb() }
    } }
    dienst = Timer.scheduledTimer(withTimeInterval: 900, repeats: true) { [weak self] _ in Task { @MainActor in self?.hintergrund() } }
    Task { await stand.abgleichen(); hintergrund(); await postfach.rufeAb() }
  }
  func applicationDidBecomeActive(_ n: Notification) { Task { await stand.pruefeStand() } }
  func applicationWillTerminate(_ n: Notification) { stand.speichere() }
  func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }
}

/// nil beim Entwickeln ohne App-Paket
var appVersion: String? { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String }

/// Sitzungs-Token und Mail-Passwörter im Schlüsselbund von macOS.
enum Schluesselbund {
  private static func suche(_ konto: String) -> [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "de.aysetransport.crm.mac", kSecAttrAccount as String: konto] }
  static func lies() -> String { lies("sitzung") }
  static func merke(_ token: String) { merke(token, "sitzung") }
  static func lies(_ konto: String) -> String {
    var fund: CFTypeRef?
    let ok = SecItemCopyMatching(suche(konto).merging([kSecReturnData as String: true]) { $1 } as CFDictionary, &fund)
    return ok == errSecSuccess ? (fund as? Data).map { String(decoding: $0, as: UTF8.self) } ?? "" : ""
  }
  static func merke(_ wert: String, _ konto: String) {
    SecItemDelete(suche(konto) as CFDictionary)
    if !wert.isEmpty { SecItemAdd(suche(konto).merging([kSecValueData as String: Data(wert.utf8)]) { $1 } as CFDictionary, nil) }
  }
}
