import AyseKern
import SwiftUI

// Doppelte Personen, Personal-Datei und Benutzerverwaltung.

struct DoppelteBogen: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  var body: some View {
    let p = stand.doppeltePersonen()
    Bogen(titel: "Mögliche Doppelte", knopf: "Fertig", breite: 560, ok: { zu() }) {
      if p.isEmpty { Text("Keine gefunden.") } else { Text("Gleiche oder enthaltene Namen. Nur zusammenführen, wenn es wirklich dieselbe Person ist.").foregroundStyle(.secondary) }
      ForEach(p.indices, id: \.self) { i in HStack { Text("\(p[i].0.text("name")) ↔ \(p[i].1.text("name"))"); Spacer(); Button("Zusammenführen …") { ansicht.oeffneBogen { ZusammenBogen(a: p[i].0, b: p[i].1) } } } }
    }.frame(maxHeight: 700)
  }
}
struct ZusammenBogen: View {
  let a: Datensatz
  @State private var b: String
  @State private var bleibt: String
  @State private var name: String
  @State private var laeuft = false
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  init(a: Datensatz, b: Datensatz? = nil) { self.a = a; _b = State(initialValue: b?.id ?? ""); _bleibt = State(initialValue: a.id); _name = State(initialValue: [a.text("name"), b?.text("name") ?? ""].max { $0.count < $1.count }!) }
  var body: some View {
    let andere = stand.mitarbeiter(b)
    Bogen(titel: "Personen zusammenführen", knopf: laeuft ? "Lädt …" : "Zusammenführen …", gesperrt: andere == nil || laeuft || name.trimmingCharacters(in: .whitespaces).isEmpty, breite: 560, ok: frage) {
      Picker("Zusammenführen mit", selection: $b) { Text("bitte wählen").tag(""); ForEach(stand.personal.filter { $0.id != a.id }) { Text($0.text("name")).tag($0.id) } }
      if let andere {
        Picker("Dieser Eintrag bleibt", selection: $bleibt) { ForEach([a, andere]) { m in Text("\(m.text("name")) – \(stand.einsaetze(m.id).count) Touren, \(stand.personalakte(m.id).count) Akteneinträge, \(stand.anlagen(m.id).count) Dokumente").tag(m.id) } }.pickerStyle(.radioGroup)
        TextField("Name danach", text: $name)
      }
      Text("Touren, Zeiten, Abwesenheiten, Akte, Dokumente, Aufgaben und Schäden landen beim bleibenden Eintrag; der andere Name bleibt als Schreibweise erhalten.").font(.caption).foregroundStyle(.secondary)
    }.onChange(of: b) { bleibt = a.id; name = [a.text("name"), stand.maName(b)].max { $0.count < $1.count }! }
  }
  private func frage() {
    guard let andere = stand.mitarbeiter(b) else { return }; let ziel = bleibt == a.id ? a : andere, weg = bleibt == a.id ? andere : a, name = name
    zu()
    ansicht.frage("„\(weg.text("name"))“ in „\(ziel.text("name"))“ überführen?", "Der Eintrag „\(weg.text("name"))“ wird auf allen Geräten gelöscht. Das lässt sich nicht zurücknehmen. Hat die Person einen eigenen Login, diesen danach unter Einstellungen → Benutzer dem bleibenden Eintrag zuordnen.", "Zusammenführen") {
      Task {
        do { for x in stand.anlagen(weg.id) { _ = try await stand.ladeAnlage(x) }; if let w = stand.mitarbeiter(weg.id), let z = stand.mitarbeiter(ziel.id) { try stand.fuehreZusammen(person: w, in: z, name: name); ansicht.zeige(.personal, z.id) } }
        catch { ansicht.meldung = "Nicht zusammengeführt: " + error.localizedDescription }
      }
    }
  }
}
struct PersonalImportBogen: View {
  let d: PersonalDatei
  @State private var wahl: [Zuordnungsart]
  private let aehnlich: [Bool]
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  init(d: PersonalDatei, stand: Stand) { self.d = d; let v = d.leute.map(stand.vorschlag); _wahl = State(initialValue: v.map(\.art)); aehnlich = v.map(\.aehnlich) }
  var body: some View {
    Bogen(titel: "Personal-Datei einlesen" + (d.quelle.isEmpty ? "" : " – " + d.quelle), knopf: "Einlesen", breite: 620, ok: lies) {
      Text("Vorhandene Angaben bleiben, leere Felder werden ergänzt. Bitte prüfen, wem die Abrechnungen zugeordnet werden.").foregroundStyle(.secondary)
      ForEach(d.leute.indices, id: \.self) { i in
        Picker(selection: $wahl[i]) { Text("neu anlegen").tag(Zuordnungsart.neu); Text("– nicht einlesen –").tag(Zuordnungsart.weg); ForEach(stand.personal) { Text($0.text("name")).tag(Zuordnungsart.person($0.id)) } } label: {
          Text(d.leute[i].text("name")); if aehnlich[i] { Text("ähnlicher Name – bitte prüfen").foregroundStyle(Farbe.gelb.farbe) }
        }
      }
      Text("\(d.anzahlLohn) Abrechnungen, \(d.anzahlDokumente) Dokumente" + (stand.istAdmin || d.anzahlLohn == 0 ? "" : " – Lohn wird nur mit Admin-Login übernommen"))
    }.frame(maxHeight: 700)
  }
  private func lies() {
    let r = stand.uebernimm(personal: d, wahl)
    ansicht.meldung = (["\(r.neu) neu, \(r.ergaenzt) ergänzt, \(r.lohn) Lohnabrechnungen, \(r.abwesenheiten) Abwesenheiten, \(r.dokumente) Dokumente."] + r.fehler).joined(separator: "\n"); zu()
  }
  static func waehle(_ stand: Stand, _ ansicht: Ansicht) {
    guard let u = waehleDateien([.json], mehrere: false).first else { return }
    do { let d = try PersonalDatei(Data(contentsOf: u)); ansicht.oeffneBogen { PersonalImportBogen(d: d, stand: stand) } } catch { ansicht.meldung = error.localizedDescription }
  }
}

// MARK: Benutzer

/// Reiter in den Einstellungen; Logins und Passwörter liegen nur in der Cloud.
struct BenutzerVerwaltung: View {
  struct Zugang: Identifiable { let id = UUID(); let name: String, login: String, passwort: String, telefon: String }
  @State var l: [Benutzer]?
  @State private var fehler = ""
  @State private var laeuft = false
  @State private var bearbeitet: Benutzer?
  @State private var zugaenge: [Zugang] = []
  @State private var fuerAlle = false
  @Environment(Stand.self) private var stand
  var body: some View {
    let ohne = stand.aktivesPersonal.filter { m in l?.contains { $0.mitarbeiterId == m.id } == false }
    Form {
      Text("Wer sich mit der Cloud-PIN anmeldet, ist Admin. Alle anderen bekommen hier eigene Zugangsdaten.").foregroundStyle(.secondary)
      if !fehler.isEmpty { Text(fehler).foregroundStyle(Farbe.rot.farbe) }
      if !zugaenge.isEmpty {
        Section("Zugangsdaten – nur jetzt sichtbar, bitte gleich weitergeben") {
          ForEach(zugaenge) { z in
            VStack(alignment: .leading) {
              Text(z.name).bold(); Text("\(z.login) · \(z.passwort)").monospaced().textSelection(.enabled); let text = stand.zugangText(z.name, z.login, z.passwort)
              HStack { SendeKnoepfe(telefon: z.telefon, text: text) {}; Button("Kopieren") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string) } }
            }
          }
          HStack { Button("Drucken …") { Drucker.drucken(stand.zugangsKarten(zugaenge.map { ($0.name, $0.login, $0.passwort) }), .hoch) }; Button("Fertig") { zugaenge = [] } }
        }
      }
      Section {
        if let l { ForEach(l) { b in Button { bearbeitet = b } label: { Zeile(titel: b.name + (b.hauptadmin ? " (Hauptadmin)" : ""), rechts: b.login, unten: b.letzteAnmeldung.isEmpty ? "noch nie angemeldet" : "zuletzt " + zeitText(b.letzteAnmeldung), marke: b.aktiv ? (benutzerRollen.text(b.rolle), .gruen) : ("gesperrt", .grau)) }.buttonStyle(.plain) }; if l.isEmpty { Text("Noch keine Benutzer.") } }
        else if fehler.isEmpty { ProgressView() }
        HStack { Button("Neuer Benutzer …") { bearbeitet = Benutzer() }; if !ohne.isEmpty { Button("Logins für \(ohne.count) ohne Zugang …") { fuerAlle = true } }; if laeuft { ProgressView().controlSize(.small) } }.disabled(l == nil || laeuft)
      }
    }.formStyle(.grouped)
    .task { if l == nil { await lade { try await stand.ladeBenutzer() } } }
    .sheet(item: $bearbeitet) { b in BenutzerBogen(b: b, vergeben: (l ?? []).filter { $0.id != b.id }.map(\.login), istHauptadmin: istHauptadmin) { neu, pw in sichere(neu, pw) } loesche: { x in Task { await lade { try await stand.loesche(benutzer: x) } } } }
    .confirmationDialog("Für \(ohne.count) Personen einen Fahrer-Login anlegen?", isPresented: $fuerAlle) { Button("Anlegen") { Task { await alleAnlegen(ohne) } } } message: { Text(ohne.map { $0.text("name") }.joined(separator: ", ")) }
  }
  /// Mit PIN angemeldet oder selbst als Hauptadmin eingetragen; die Cloud prüft es ohnehin.
  private var istHauptadmin: Bool { stand.name == "Admin" || l?.contains { $0.hauptadmin && $0.name == stand.name } == true }
  private func lade(_ los: () async throws -> [Benutzer]) async { laeuft = true; fehler = ""; do { l = try await los() } catch { fehler = error.localizedDescription }; laeuft = false }
  private func sichere(_ b: Benutzer, _ pw: String) {
    Task { await lade { try await stand.speichere(benutzer: b, passwort: pw) }; if fehler.isEmpty, !pw.isEmpty { zugaenge = [Zugang(name: b.name, login: b.login.lowercased(), passwort: pw, telefon: stand.mitarbeiter(b.mitarbeiterId)?.text("telefon") ?? "")] } }
  }
  private func alleAnlegen(_ leute: [Datensatz]) async {
    var neu: [Zugang] = []
    for m in leute {
      var b = Benutzer(); b.name = m.text("name"); b.mitarbeiterId = m.id; b.login = loginVorschlag(b.name, vergeben: (l ?? []).map(\.login)); let pw = passwortVorschlag(), x = b
      await lade { try await stand.speichere(benutzer: x, passwort: pw) }; if !fehler.isEmpty { break }; neu.append(Zugang(name: b.name, login: b.login, passwort: pw, telefon: m.text("telefon")))
    }
    zugaenge = neu
  }
}
struct BenutzerBogen: View {
  @State var b: Benutzer
  let vergeben: [String], istHauptadmin: Bool, sichern: (Benutzer, String) -> Void, loesche: (Benutzer) -> Void
  private let warHauptadmin: Bool
  @State private var pw: String
  @State private var weg = false
  @Environment(Stand.self) private var stand
  @Environment(\.dismiss) private var zu
  init(b: Benutzer, vergeben: [String], istHauptadmin: Bool, sichern: @escaping (Benutzer, String) -> Void, loesche: @escaping (Benutzer) -> Void) {
    _b = State(initialValue: b); self.vergeben = vergeben; self.istHauptadmin = istHauptadmin; self.sichern = sichern; self.loesche = loesche; warHauptadmin = b.hauptadmin; _pw = State(initialValue: b.id.isEmpty ? passwortVorschlag() : "")
  }
  var body: some View {
    let fehler = vergeben.contains(b.login.lowercased()) ? "Diesen Benutzernamen gibt es schon" : b.fehler
    Bogen(titel: b.id.isEmpty ? "Neuer Benutzer" : b.name, knopf: "Sichern", gesperrt: !fehler.isEmpty || (b.id.isEmpty && pw.isEmpty), ok: { sichern(b, pw); zu() }) {
      Picker("Person", selection: Binding(get: { b.mitarbeiterId }, set: { id in b.mitarbeiterId = id; if let m = stand.mitarbeiter(id) { if b.name.isEmpty { b.name = m.text("name") }; if b.login.isEmpty { b.login = loginVorschlag(m.text("name"), vergeben: vergeben) } } })) { Text("– keine –").tag(""); ForEach(stand.personal) { Text($0.text("name")).tag($0.id) } }
      TextField("Name", text: $b.name); TextField("Benutzername", text: $b.login)
      Picker("Rolle", selection: $b.rolle) { ForEach(benutzerRollen) { Text($0.l).tag($0.k) } }
      Text(["ADMIN": "Alles, auch Benutzer und Lohndaten.", "DISPO": "Alles außer Benutzerverwaltung und Lohndaten.", "FAHRER": "Nur eigene Touren, Zeiten, Abwesenheiten, Aufgaben und Schadensmeldungen."][b.rolle] ?? "").font(.caption).foregroundStyle(.secondary)
      HStack { TextField(b.id.isEmpty ? "Passwort" : "Neues Passwort", text: $pw, prompt: Text(b.id.isEmpty ? "" : "unverändert")); Button("Vorschlag") { pw = passwortVorschlag() } }
      Toggle("Login aktiv", isOn: $b.aktiv).help("Aus = sofort gesperrt, alle Geräte abgemeldet")
      if istHauptadmin, b.rolle == "ADMIN" { Toggle("Hauptadmin", isOn: $b.hauptadmin).disabled(warHauptadmin).help("Verwaltet alle Admins; es gibt nur einen") }
      if !fehler.isEmpty { Text(fehler).foregroundStyle(Farbe.gelb.farbe) }
      if !b.id.isEmpty, !warHauptadmin { Button("Benutzer löschen …", role: .destructive) { weg = true } }
    }
    .confirmationDialog("Login „\(b.login)“ löschen?", isPresented: $weg) { Button("Löschen", role: .destructive) { loesche(b); zu() } } message: { Text("Die Person bleibt im Personal, kann sich aber nicht mehr anmelden.") }
  }
}
