import AyseKern
import SwiftUI

/// Was gerade angezeigt wird – gemeinsam für Fenster und Menüleiste.
@MainActor @Observable final class Ansicht {
  var bereich: Bereich? = .uebersicht { didSet { if bereich != oldValue { satz = nil; suche = "" } } }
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
  case uebersicht, kalender, aufgaben, postfach, touren, faelle, lager, firmen, personal, zeiten, fuhrpark, statistik, belege(BelegFilter), eingang, abrechnung, tanken
  var titel: String {
    switch self {
    case .uebersicht: "Übersicht"; case .kalender: "Kalender"; case .aufgaben: "Aufgaben"; case .postfach: "Postfach"; case .touren: "Touren"; case .faelle: "Schäden"; case .lager: "Lager"; case .firmen: "Firmen"
    case .personal: "Personal"; case .zeiten: "Zeiten"; case .fuhrpark: "Fuhrpark"; case .statistik: "Statistik"; case .belege(let f): f.rawValue; case .eingang: "Eingangsrechnungen"; case .abrechnung: "Abrechnung"; case .tanken: "Tankbelege"
    }
  }
  var bild: String {
    switch self {
    case .uebersicht: "house"; case .kalender: "calendar"; case .aufgaben: "checklist"; case .postfach: "envelope"; case .touren: "map"; case .faelle: "exclamationmark.shield"; case .lager: "shippingbox"; case .firmen: "building.2"
    case .personal: "person.2"; case .zeiten: "clock"; case .fuhrpark: "truck.box"; case .statistik: "chart.bar"; case .eingang: "tray.and.arrow.down"; case .abrechnung: "calendar.badge.checkmark"; case .tanken: "fuelpump"
    case .belege(let f):
      switch f {
      case .offen: "tray"; case .ueberfaellig: "exclamationmark.circle"; case .bezahlt: "checkmark.circle"; case .entwuerfe: "pencil"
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

  var body: some Scene {
    Window("Ayse CRM", id: "haupt") {
      Hauptfenster().environment(delegat.stand).environment(delegat.postfach).environment(ansicht).frame(minWidth: 1000, minHeight: 600)
    }
    .defaultSize(width: 1280, height: 820)
    .commands {
      CommandGroup(replacing: .newItem) {
        Button("Neue Rechnung …") { ansicht.blatt = .neu("RECHNUNG") }.keyboardShortcut("n").disabled(delegat.stand.token.isEmpty)
        Button("Neues Angebot …") { ansicht.blatt = .neu("ANGEBOT") }.keyboardShortcut("n", modifiers: [.command, .shift]).disabled(delegat.stand.token.isEmpty)
      }
      CommandGroup(replacing: .printItem) {
        Button("Drucken …") { mitBeleg { Drucker.drucken(delegat.stand.belegHtml($0)) } }.keyboardShortcut("p").disabled(ansicht.filter == nil || ansicht.auswahl == nil)
      }
      CommandGroup(replacing: .undoRedo) {
        Button("Widerrufen") { NSApp.sendAction(Selector(("undo:")), to: nil, from: nil) }.keyboardShortcut("z")
        Button("Wiederholen") { NSApp.sendAction(Selector(("redo:")), to: nil, from: nil) }.keyboardShortcut("z", modifiers: [.command, .shift])
        Button("Tourenplan zurücknehmen") { if let tag = delegat.stand.tourRueckgaengig() { ansicht.bereich = .touren; ansicht.tag = tag } }.keyboardShortcut("z", modifiers: [.command, .option]).disabled(!delegat.stand.kannRueckgaengig)
      }
      CommandGroup(after: .toolbar) {
        Button("Jetzt abgleichen") { Task { await delegat.stand.abgleichen() } }.keyboardShortcut("r").disabled(delegat.stand.token.isEmpty)
      }
    }
    Settings { EinstellungenAnsicht().environment(delegat.stand).environment(delegat.postfach) }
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
  private var uhr: Timer?, mailUhr: Timer?

  func applicationDidFinishLaunching(_ n: Notification) {
    uhr = Timer.scheduledTimer(withTimeInterval: 45, repeats: true) { [stand] _ in Task { @MainActor in await stand.pruefeStand() } }
    mailUhr = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [postfach] _ in Task { @MainActor in await postfach.rufeAb() } }
    Task { await stand.abgleichen(); await postfach.rufeAb() }
  }
  func applicationDidBecomeActive(_ n: Notification) { Task { await stand.pruefeStand() } }
  func applicationWillTerminate(_ n: Notification) { stand.speichere() }
  func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }
}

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
