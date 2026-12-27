import AyseKern
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

// Einstellungen „Daten“ und „Darstellung“: Sicherung, Protokoll, Fahrerkarten-Ordner, Cloud-Skript, Bereiche

extension Ansicht {
  func sichereAlles(_ stand: Stand) {
    do { let d = try stand.sicherung(); sichere("Ayse-CRM-Sicherung_\(heute()).json", .json) { d } } catch { meldung = error.localizedDescription }
  }
}
struct DatenEinstellungen: View {
  @Environment(Stand.self) private var stand
  @State private var meldung = ""
  @State private var einspielen: (daten: Data, auto: Bool, name: String)?
  @State private var info: (stand: String, api: String, neu: String?, automatisch: Bool, fehler: String)?
  @State private var laeuft = false
  @State private var protokoll = false
  @AppStorage("tagesmitteilung") private var mitteilung = false
  var body: some View {
    Form {
      if !meldung.isEmpty { Text(meldung).textSelection(.enabled) }
      Section("Sicherung") {
        HStack {
          Button("Sicherung speichern …") { sichere() }
          Button("Sicherung einspielen …") { if let u = waehleDateien([.json], mehrere: false).first { do { einspielen = (try Data(contentsOf: u), false, u.lastPathComponent) } catch { meldung = error.localizedDescription } } }
        }
        ForEach(stand.autoSicherungen(), id: \.tag) { s in LabeledContent("Stand vom \(datumText(s.tag))") { Button("Wiederherstellen …") { do { einspielen = (try Data(contentsOf: s.datei), true, "Stand vom \(datumText(s.tag))") } catch { meldung = error.localizedDescription } } } }
        Text("Die App sichert jeden Tag selbst und hebt die letzten drei Stände auf. Beim Einspielen kommen fehlende und neuere Einträge dazu; was hier neuer ist, bleibt.").font(.caption).foregroundStyle(.secondary)
      }
      Section("Fahrerkarten-Ordner") {
        LabeledContent("Ordner", value: stand.einstellung("tachoOrdner", "keiner"))
        HStack {
          Button("Ordner wählen …") { let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; if p.runModal() == .OK, let u = p.url { stand.einstellungen["tachoOrdner"] = u.path; stand.einstellungen["tachoSeit"] = ""; lies() } }
          if !stand.einstellung("tachoOrdner").isEmpty { Button("Jetzt einlesen") { lies() }; Button("Nicht mehr beobachten") { stand.einstellungen["tachoOrdner"] = "" } }
        }
        Text("Neue Dateien vom Kartenleser werden alle 15 Minuten eingelesen, solange die App läuft.").font(.caption).foregroundStyle(.secondary)
      }
      Section("Mitteilungen") {
        Toggle("Einmal am Tag über fällige Aufgaben und Fristen informieren", isOn: $mitteilung).onChange(of: mitteilung) { if mitteilung { Task { if (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) != true { mitteilung = false; meldung = "Mitteilungen sind in den Systemeinstellungen für diese App ausgeschaltet." } } } }
      }
      if stand.istAdmin, !stand.token.isEmpty {
        Section("Cloud-Skript") {
          if let info {
            LabeledContent("Version", value: "API \(info.api)"); LabeledContent("Verfügbar", value: info.neu ?? "keine neuere"); if !info.fehler.isEmpty { Text(info.fehler).foregroundStyle(Farbe.rot.farbe) }
            Toggle("Nachts automatisch aktualisieren", isOn: Binding(get: { info.automatisch }, set: { an in cloud { _ = try await cloudAufruf(stand.adresse, "cloudAutoUpdate", [stand.token, an]) } }))
            if info.neu != nil { Button("Jetzt aktualisieren") { cloud { meldung = try await stand.cloudAktualisieren() ? "Das Cloud-Skript wurde aktualisiert." : "Das Cloud-Skript ist schon aktuell." } } }
          } else { Button("Stand prüfen") { cloud {} } }
        }.disabled(laeuft)
      }
      Section { Button("Änderungsprotokoll …") { protokoll = true }; LabeledContent("App-Version", value: appVersion ?? "Entwicklung")
        if let n = stand.neueApp { Button("Update \(n.version) laden") { NSWorkspace.shared.open(n.adresse) }; Text("Das DMG öffnet sich im Browser. App beenden, dann nach „Programme“ ziehen.").font(.caption).foregroundStyle(.secondary) }
        else if let v = appVersion { Button("Nach Update suchen") { laeuft = true; Task { do { stand.neueApp = try await sucheNeuereApp(installiert: v); if stand.neueApp == nil { meldung = "Diese App ist auf dem neuesten Stand." } } catch { meldung = error.localizedDescription }; laeuft = false } }.disabled(laeuft) }
      }
    }.formStyle(.grouped)
    .sheet(isPresented: $protokoll) { ProtokollBogen() }
    .alert("Sicherung einspielen?", isPresented: Binding(get: { einspielen != nil }, set: { if !$0 { einspielen = nil } }), presenting: einspielen) { e in
      Button("Einspielen") { do { let n = try stand.spieleEin(e.daten, auchGeloeschtes: e.auto); meldung = n == 0 ? "Alles aus der Sicherung ist schon da." : "\(n) Einträge übernommen." } catch { meldung = error.localizedDescription } }
      Button("Abbrechen", role: .cancel) {}
    } message: { e in Text("\(e.name): Die Einträge gehen danach auch in die Cloud und auf die anderen Geräte." + (e.auto ? " Seitdem Gelöschtes kommt zurück." : "")) }
  }
  private func lies() { meldung = stand.leseTachoOrdner(URL(fileURLWithPath: stand.einstellung("tachoOrdner"))) ?? "Keine neuen Fahrerkarten im Ordner." }
  private func sichere() {
    let p = NSSavePanel(); p.nameFieldStringValue = "Ayse-CRM-Sicherung_\(heute()).json"; p.allowedContentTypes = [.json]
    if p.runModal() == .OK, let u = p.url { do { try stand.sicherung().write(to: u, options: .atomic); meldung = "Gesichert: \(u.lastPathComponent)" } catch { meldung = error.localizedDescription } }
  }
  private func cloud(_ los: @escaping () async throws -> Void) {
    laeuft = true
    Task { do { try await los(); info = try await stand.cloudUpdateInfo() } catch { meldung = error.localizedDescription.contains("Unbekannte Funktion") ? "Dieses Cloud-Skript kann sich noch nicht selbst aktualisieren. Einmalig muss die neue Code.gs von Hand eingesetzt werden." : error.localizedDescription }; laeuft = false }
  }
}
struct ProtokollBogen: View {
  @Environment(Stand.self) private var stand
  var body: some View {
    Einblick(titel: "Änderungsprotokoll", breite: 620) {
      if stand.protokoll.isEmpty { Text("Noch keine Änderungen auf diesem Mac.").foregroundStyle(.secondary) }
      ForEach(stand.protokoll) { p in LabeledContent("\(tabellenTitel[p.tabelle] ?? p.tabelle) \(p.was)\(p.name.isEmpty ? "" : ": " + p.name)", value: zeitText(p.zeit)) }
      Text("Die letzten 300 Änderungen, die auf diesem Mac gemacht wurden.").font(.caption).foregroundStyle(.secondary)
    }
  }
}
struct DarstellungEinstellungen: View {
  @AppStorage("thema") private var thema = ""
  @AppStorage("bereicheAus") private var aus = ""
  @Environment(Stand.self) private var stand
  private static let tabellen: [String: [String]] = ["Touren": ["touren", "stopps"], "Personal": ["mitarbeiter", "personaleintraege", "abwesenheiten"], "Zeiten": ["zeiten", "tachotage"], "Fuhrpark": ["fahrzeuge", "fahrzeugeintraege"], "Lager": ["lager"], "Firmen": ["auftraggeber", "ansprechpartner", "adressen", "preise", "aktivitaeten", "chancen", "dokumente"], "Schadensfälle": ["faelle", "verlauf"], "Eingangsrechnungen": ["eingangsrechnungen"], "Aufgaben": ["aufgaben", "aufgabenIntern"]]
  var body: some View {
    let weg = aus.split(separator: ",").map(String.init)
    Form {
      SprachWahl(); Text("Übersetzt sind vor allem die Texte für Fahrer. Was fehlt, erscheint deutsch. Mails, Belege und Briefe bleiben immer deutsch.").font(.caption).foregroundStyle(.secondary)
      Picker("Darstellung", selection: $thema) { Text("Wie das System").tag(""); Text("Hell").tag("hell"); Text("Dunkel").tag("dunkel") }
      Section("Bereiche in der Seitenleiste") {
        ForEach(Bereich.alleEinfachen.filter { $0 != .uebersicht && $0 != .belege(.offen) }, id: \.self) { b in
          Toggle(isOn: Binding(get: { !weg.contains(b.titel) }, set: { an in aus = (an ? weg.filter { $0 != b.titel } : weg + [b.titel]).joined(separator: ",") })) {
            Label(ui(b.titel), systemImage: b.bild); if let t = Self.tabellen[b.titel] { let n = stand.nutzung(t); Text("\(n.anzahl) Einträge, \(n.neu) in 30 Tagen geändert" + (n.zuletzt.isEmpty ? "" : ", zuletzt \(datumText(n.zuletzt))")).font(.caption) }
          }
        }
        Text("Ausgeblendete Bereiche behalten ihre Daten. Die Auswahl gilt nur für diesen Mac.").font(.caption).foregroundStyle(.secondary)
      }
    }.formStyle(.grouped)
  }
}
/// Einmal am Tag, was fällig ist.
@MainActor func tagesmitteilung(_ stand: Stand) {
  let d = UserDefaults.standard; guard d.bool(forKey: "tagesmitteilung"), !stand.token.isEmpty, d.string(forKey: "mitgeteiltAm") != heute(), Bundle.main.bundleIdentifier != nil else { return }
  d.set(heute(), forKey: "mitgeteiltAm"); let l = stand.termine().filter { $0.datum <= heute() }; guard !l.isEmpty else { return }
  let c = UNMutableNotificationContent(); c.title = "\(l.count) Termin\(l.count == 1 ? "" : "e") fällig"; c.body = l.prefix(4).map(\.titel).joined(separator: "\n"); c.sound = .default
  UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "tag", content: c, trigger: nil))
}
