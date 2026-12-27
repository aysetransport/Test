import AyseKern
import SwiftUI

// Tastenkürzel der Windows-App. Menüpunkte tragen die Mac-Kürzel; hier steht, was die Menüleiste nicht kann:
// F5, einzelne Buchstaben, Alt+Pfeil und Strg statt ⌘.

enum Tat: Equatable { case abgleichen, suchen, zurueck, vor, bereich(Int), neu, touren, kalender, uebersicht, hilfe, ruecknahme, mail(MailTat), alsBefehl(String, NSEvent.ModifierFlags) }
enum MailTat { case neu, antworten, allen, weiterleiten, verschieben, archivieren, loeschen, gelesen, ungelesen, naechste, vorige }

struct MailTaste: Equatable { let id = UUID(); let tat: MailTat }

/// Was eine Taste tut; nil = normal weitergeben. `text`: Schreibmarke in einem Eingabefeld, `frei`: Hauptfenster ohne offenen Dialog.
func tat(_ zeichen: String, code: UInt16, _ alle: NSEvent.ModifierFlags, text: Bool, frei: Bool, bereich: Bereich?) -> Tat? {
  let f = alle.intersection([.command, .control, .option, .shift]), z = zeichen.lowercased(), post = bereich == .postfach
  if frei {
    if code == 96, f.isEmpty { return .abgleichen } // F5
    if !text {
      if post, f == .control || f == [.control, .shift] {
        switch (z, f.contains(.shift)) { case ("r", let s): return .mail(s ? .allen : .antworten); case ("f", false): return .mail(.weiterleiten); case ("q", false): return .mail(.gelesen); case ("u", false): return .mail(.ungelesen); case ("v", true): return .mail(.verschieben); case ("n", false): return .mail(.neu); default: break }
      }
      if f == .control || f == .command { if z == "f" || z == "e" { return .suchen }; if z == "z" { return .ruecknahme } }
      if f == .option { if code == 123 { return .zurueck }; if code == 124 { return .vor }; if let n = Int(z), 1...9 ~= n { return .bereich(n - 1) } }
      if f.isEmpty || f == .shift {
        if post {
          if code == 51 || code == 117 { return .mail(.loeschen) }
          switch z { case "n": return .mail(.neu); case "r": return .mail(f == .shift ? .allen : .antworten); case "f" where f == .shift: return .mail(.weiterleiten); case "v": return .mail(.verschieben); case "e": return .mail(.archivieren); case "q": return .mail(.gelesen); case "u": return .mail(.ungelesen); case "j": return .mail(.naechste); case "k": return .mail(.vorige); default: break }
        }
        switch z { case "/": return .suchen; case "?": return .hilfe; case "n": return .neu; case "t": return .touren; case "k": return .kalender; case "g": return .uebersicht; default: break }
      }
    }
  }
  // Strg+C, Strg+V … wie ⌘C, ⌘V; Strg+Q und Strg+W bleiben frei, damit niemand aus Versehen die App schließt
  if f == .control || f == [.control, .shift] { if z == "y" { return .alsBefehl("z", [.command, .shift]) }; if code == 36 || "acvxzsnpkfbiu,".contains(z), !z.isEmpty { return .alsBefehl(z, f == .control ? .command : [.command, .shift]) } }
  return nil
}

@MainActor enum Tasten {
  private static var lauscher: Any?
  static func hoere(_ ansicht: Ansicht, _ stand: Stand, _ postfach: Postfach) {
    if let lauscher { NSEvent.removeMonitor(lauscher) }
    lauscher = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
      let w = e.window, frei = w?.identifier?.rawValue.contains("haupt") == true && w?.attachedSheet == nil && !stand.token.isEmpty
      guard let t = tat(e.charactersIgnoringModifiers ?? "", code: e.keyCode, e.modifierFlags, text: (w?.firstResponder as? NSTextView)?.isEditable == true, frei: frei, bereich: ansicht.bereich) else { return e }
      switch t {
      case .abgleichen: gleicheAb(stand, postfach)
      case .suchen: ansicht.oeffneBogen { SucheBogen() }
      case .neu: ansicht.oeffneBogen { SucheBogen(s: ">") }
      case .zurueck: ansicht.geheZurueck()
      case .vor: ansicht.geheVor()
      case .bereich(let n): let l = sichtbareBereiche(); if n < l.count { ansicht.bereich = l[n] }
      case .touren: ansicht.tag = heute(); ansicht.bereich = .touren
      case .kalender: ansicht.bereich = .kalender
      case .uebersicht: ansicht.bereich = .uebersicht
      case .hilfe: ansicht.oeffneBogen { TastenBogen() }
      case .ruecknahme:
        if ansicht.bereich == .touren, stand.kannRueckgaengig { if let tag = stand.tourRueckgaengig() { ansicht.tag = tag } } else if !stand.geloescht.isEmpty { stand.holeZurueck() } else { return e }
      case .mail(let m): ansicht.mailTaste = MailTaste(tat: m)
      case .alsBefehl(let z, let f): return NSEvent.keyEvent(with: .keyDown, location: e.locationInWindow, modifierFlags: f, timestamp: e.timestamp, windowNumber: e.windowNumber, context: nil, characters: z, charactersIgnoringModifiers: z, isARepeat: e.isARepeat, keyCode: z == "z" ? 6 : e.keyCode)
      }
      return nil
    }
  }
}
/// Wie „Abgleichen bzw. Senden/Empfangen“ auf F5
@MainActor func gleicheAb(_ stand: Stand, _ postfach: Postfach) { Task { await stand.abgleichen(sofort: true) }; Task { await postfach.rufeAb() } }
/// Bereiche der Seitenleiste ohne die ausgeblendeten
func sichtbareBereiche(_ l: [Bereich] = Bereich.gruppen.flatMap(\.bereiche)) -> [Bereich] { let weg = (UserDefaults.standard.string(forKey: "bereicheAus") ?? "").split(separator: ",").map(String.init); return l.filter { !weg.contains($0.titel) } }

struct TastenBogen: View {
  private static let l: [(String, [(String, String)])] = [
    ("Überall", [("⌘K, ⌘F oder /", "Suchen"), ("N", "Neu anlegen"), ("⌘1 … ⌘9 oder Alt+1 … Alt+9", "Bereiche der Reihe nach"), ("T", "Tourenplanung heute"), ("K", "Kalender"), ("G", "Übersicht"), ("Alt+← und Alt+→", "Zurück und Vor"), ("F5 oder ⌘R", "Abgleichen und Mails abrufen"), ("⌘Z", "Rückgängig"), ("⌘,", "Einstellungen"), ("⌘⏎", "Dialog bestätigen"), ("Esc", "Dialog schließen"), ("?", "diese Hilfe")]),
    ("Postfach", [("N", "neue E-Mail"), ("R und ⇧R", "antworten und allen antworten"), ("⇧F", "weiterleiten"), ("V", "in Ordner verschieben"), ("E", "archivieren"), ("Entf", "in den Papierkorb"), ("Q und U", "gelesen und ungelesen"), ("J und K", "nächste und vorige Mail"), ("⌘⏎", "Schreiben: senden"), ("⌘S", "Schreiben: Entwurf sichern")])]
  var body: some View {
    Einblick(titel: "Tastenkürzel", breite: 520) {
      ForEach(Self.l, id: \.0) { titel, t in Section(ui(titel)) { ForEach(t, id: \.0) { k, was in LabeledContent(ui(was)) { Text(k).monospaced() } } } }
      Text("Statt ⌘ geht bei Kopieren, Einfügen, Suchen und den anderen üblichen Kürzeln auch Strg.").font(.caption).foregroundStyle(.secondary)
    }
  }
}
