import AyseKern
import SwiftUI

/// Was gerade angezeigt wird – gemeinsam für Fenster und Menüleiste.
@MainActor @Observable final class Ansicht {
  var filter: BelegFilter? = .offen
  var auswahl: String?
  var suche = ""
  var blatt: Blatt?
  var meldung: String?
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
      Hauptfenster().environment(delegat.stand).environment(ansicht).frame(minWidth: 900, minHeight: 560)
    }
    .defaultSize(width: 1280, height: 820)
    .commands {
      CommandGroup(replacing: .newItem) {
        Button("Neue Rechnung …") { ansicht.blatt = .neu("RECHNUNG") }.keyboardShortcut("n").disabled(delegat.stand.token.isEmpty)
        Button("Neues Angebot …") { ansicht.blatt = .neu("ANGEBOT") }.keyboardShortcut("n", modifiers: [.command, .shift]).disabled(delegat.stand.token.isEmpty)
      }
      CommandGroup(replacing: .printItem) {
        Button("Drucken …") { mitBeleg { Drucker.drucken(delegat.stand.belegHtml($0)) } }.keyboardShortcut("p").disabled(ansicht.auswahl == nil)
      }
      CommandGroup(after: .toolbar) {
        Button("Jetzt abgleichen") { Task { await delegat.stand.abgleichen() } }.keyboardShortcut("r").disabled(delegat.stand.token.isEmpty)
      }
    }
    Settings { EinstellungenAnsicht().environment(delegat.stand) }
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
  private var uhr: Timer?

  func applicationDidFinishLaunching(_ n: Notification) {
    uhr = Timer.scheduledTimer(withTimeInterval: 45, repeats: true) { [stand] _ in Task { @MainActor in await stand.pruefeStand() } }
    Task { await stand.abgleichen() }
  }
  func applicationDidBecomeActive(_ n: Notification) { Task { await stand.pruefeStand() } }
  func applicationWillTerminate(_ n: Notification) { stand.speichere() }
  func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }
}

/// Sitzungs-Token im Schlüsselbund von macOS.
enum Schluesselbund {
  private static let suche: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "de.aysetransport.crm.mac", kSecAttrAccount as String: "sitzung"]
  static func lies() -> String {
    var fund: CFTypeRef?
    let ok = SecItemCopyMatching(suche.merging([kSecReturnData as String: true]) { $1 } as CFDictionary, &fund)
    return ok == errSecSuccess ? (fund as? Data).map { String(decoding: $0, as: UTF8.self) } ?? "" : ""
  }
  static func merke(_ token: String) {
    SecItemDelete(suche as CFDictionary)
    if !token.isEmpty { SecItemAdd(suche.merging([kSecValueData as String: Data(token.utf8)]) { $1 } as CFDictionary, nil) }
  }
}
