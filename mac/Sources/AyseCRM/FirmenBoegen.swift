import AyseKern
import SwiftUI

// Listen: gespeicherte Ansichten und Mehrfachauswahl; Firmen: Interessent, Anruf, Anrufliste, Serienmail, Preise

/// Auswahl mehrerer Zeilen mit ⌘ oder ⇧; eine einzelne Zeile bleibt die Auswahl des Bereichs.
@MainActor func mehrfach(_ satz: Binding<String?>, _ mehr: Binding<Set<String>>) -> Binding<Set<String>> {
  Binding(get: { mehr.wrappedValue.count > 1 ? mehr.wrappedValue : satz.wrappedValue.map { [$0] } ?? [] }, set: { mehr.wrappedValue = $0; if $0.count < 2 { satz.wrappedValue = $0.first } })
}
struct GespeicherteAnsicht: Codable, Identifiable { var id = kennung(); var art: String, name: String, werte: [String] }
/// Filter und Suche einer Liste unter einem Namen merken, nur auf diesem Mac.
struct AnsichtenMenue: View {
  let art: String, werte: [String]; let hole: ([String]) -> Void
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let l = Self.lies(stand).filter { $0.art == art }
    Menu {
      ForEach(l) { a in Button { hole(a.werte) } label: { if a.werte == werte { Label(a.name, systemImage: "checkmark") } else { Text(a.name) } } }
      if !l.isEmpty { Divider() }
      Button("Diese Ansicht speichern …") { let art = art, werte = werte; ansicht.oeffneBogen { NameBogen(titel: "Ansicht speichern", name: "") { n in Self.sichere(stand, Self.lies(stand) + [GespeicherteAnsicht(art: art, name: n, werte: werte)]) } } }
      if !l.isEmpty { Menu("Ansicht löschen") { ForEach(l) { a in Button(a.name) { Self.sichere(stand, Self.lies(stand).filter { $0.id != a.id }) } } } }
    } label: { Label("Ansichten", systemImage: "star") }.help("Filter und Suche merken und zurückholen")
  }
  private static func lies(_ s: Stand) -> [GespeicherteAnsicht] { (try? JSONDecoder().decode([GespeicherteAnsicht].self, from: Data(s.einstellung("ansichten").utf8))) ?? [] }
  private static func sichere(_ s: Stand, _ l: [GespeicherteAnsicht]) { s.einstellungen["ansichten"] = (try? JSONEncoder().encode(l)).map { String(decoding: $0, as: UTF8.self) } ?? "" }
}
struct NameBogen: View {
  let titel: String; @State var name: String; let ok: (String) -> Void
  @Environment(\.dismiss) private var zu
  var body: some View { let n = name.trimmingCharacters(in: .whitespacesAndNewlines); Bogen(titel: titel, knopf: "Sichern", gesperrt: n.isEmpty, ok: { ok(n); zu() }) { TextField("Name", text: $name) } }
}

struct InteressentBogen: View {
  @State private var akquise = true
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    SatzBogen("Neuer Interessent", [Abschnitt("", [Feld("name", "Firma", pflicht: true), Feld("ort", "Ort"), Feld("kontakt", "Ansprechpartner"), Feld("telefon", "Telefon"), Feld("email", "E-Mail"), Feld("quelle", "Woher?", hilfe: "z. B. Empfehlung, Messe, Internet"), Feld("notiz", "Notiz", .lang)])], Datensatz(["id": .text(kennung())])) { d in
      if let da = stand.firmaNamens(d.text("name")) { ansicht.meldung = "„\(da.text("name"))“ gibt es schon."; ansicht.zeige(.firmen, da.id) } else { ansicht.zeige(.firmen, stand.neuerInteressent(d, akquise: akquise)) }
    } zusatz: { _ in Toggle("Wiedervorlagen für die Akquise anlegen (heute, nach 3, 10 und 30 Tagen)", isOn: $akquise) }
  }
}
/// Anruf führen und festhalten; `rest` sind die nächsten Firmen der Anrufliste.
struct AnrufBogen: View {
  let f: Datensatz; var rest: [Datensatz] = []
  @State private var ergebnis = "NICHT_ERREICHT"
  @State private var mit = ""
  @State private var text = ""
  @State private var am = plusTage(heute(), 1)
  @State private var uhr = ""
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  var body: some View {
    let e = anrufErgebnisse.first { $0.k == ergebnis } ?? anrufErgebnisse[0], leute = stand.vonFirma("ansprechpartner", f.id)
    Bogen(titel: "Anruf: \(f.text("name"))", knopf: rest.isEmpty ? "Sichern" : "Sichern und nächste (\(rest.count))", breite: 620, ok: { stand.halteAnrufFest(f, e, mit: mit, text: text.trimmingCharacters(in: .whitespacesAndNewlines), am: am, uhr: uhr); weiter() }) {
      Section {
        if !f.text("telefon").isEmpty { nummer("Zentrale", f.text("telefon")) }
        ForEach(leute.filter { !$0.text("telefon").isEmpty }) { k in nummer(k.text("name"), k.text("telefon")) }
        if f.text("telefon").isEmpty, !leute.contains(where: { !$0.text("telefon").isEmpty }) { Text("Keine Telefonnummer hinterlegt.").foregroundStyle(.secondary) }
        DisclosureGroup("Gesprächsleitfaden") { Text(stand.fuelle(stand.einstellung("leitfaden", gespraechsleitfaden), f)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
      }
      Section("Ergebnis") {
        Picker("Ergebnis", selection: $ergebnis) { ForEach(anrufErgebnisse, id: \.k) { Text($0.titel).tag($0.k) } }
        TextField("Gesprochen mit", text: $mit); TextField("Notiz", text: $text, axis: .vertical).lineLimit(3...8)
        if e.mitTermin { TagWahl(titel: "Am", tag: $am); TextField("Uhrzeit", text: $uhr, prompt: Text("14:00")) } else if let t = e.tage, !e.aufgabe.isEmpty { Text("Wiedervorlage „\(e.aufgabe)“ am \(datumText(plusTage(heute(), t)))").foregroundStyle(.secondary) }
      }
      if !rest.isEmpty { Button("Überspringen") { weiter() } }
    }.frame(maxHeight: 700)
  }
  private func nummer(_ n: String, _ t: String) -> some View { LabeledContent(n) { Button(t) { mit = n == "Zentrale" ? mit : n; rufeAn(t) }.buttonStyle(.link).help("Anrufen") } }
  private func weiter() { zu(); if let n = rest.first { let r = Array(rest.dropFirst()); DispatchQueue.main.async { ansicht.oeffneBogen { AnrufBogen(f: n, rest: r) } } } }
}
/// Eine Mail je Firma mit eigener Anrede; jede steht danach in der Kontakthistorie.
struct SerienmailBogen: View {
  @State var wahl: Set<String> = []
  @State private var vorlage = firmenvorlagen[0].id
  @State private var betreff = firmenvorlagen[0].betreff
  @State private var text = firmenvorlagen[0].text
  @State private var laeuft = false
  @State private var fertig: Set<String> = []
  @State private var fehler: [String] = []
  @Environment(Stand.self) private var stand
  @Environment(Postfach.self) private var postfach
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  var body: some View {
    let l = stand.firmen.filter { wahl.contains($0.id) && !stand.firmenMail($0).isEmpty && !fertig.contains($0.id) }
    Bogen(titel: "Serienmail", knopf: laeuft ? "Sendet … (\(fertig.count))" : "An \(l.count) Firma\(l.count == 1 ? "" : "en") senden …", gesperrt: laeuft || l.isEmpty || postfach.konten.isEmpty || betreff.isEmpty, breite: 660, ok: { ansicht.frage("Serienmail an \(l.count) Firma\(l.count == 1 ? "" : "en") senden?", "Jede Firma bekommt eine eigene Mail. Gesendete Mails lassen sich nicht zurückholen.", "Senden") { sende(l) } }) {
      if postfach.konten.isEmpty { Text("Dafür zuerst ein Postfach einrichten.").foregroundStyle(Farbe.rot.farbe) }
      Section {
        Picker("Vorlage", selection: $vorlage) { ForEach(firmenvorlagen) { Text($0.titel).tag($0.id) } }.onChange(of: vorlage) { if let v = firmenvorlagen.first(where: { $0.id == vorlage }) { betreff = v.betreff; text = v.text } }
        TextField("Betreff", text: $betreff); TextField("Text", text: $text, axis: .vertical).lineLimit(6...12)
        Text("Anrede und Gruß kommen je Firma dazu. {KUNDE}, {PREISE}, {LEISTUNGEN} und {FIRMA} werden ersetzt.").font(.caption).foregroundStyle(.secondary)
      }
      ForEach(firmenStatus) { s in
        let g = stand.firmen.filter { firmenStatus.wort($0.status).k == s.k }, mitMail = Set(g.filter { !stand.firmenMail($0).isEmpty }.map(\.id))
        if !g.isEmpty { Section {
          ForEach(g) { f in Toggle(isOn: Binding(get: { wahl.contains(f.id) }, set: { if $0 { wahl.insert(f.id) } else { wahl.remove(f.id) } })) { Zeile(titel: stand.voll(f), rechts: fertig.contains(f.id) ? "gesendet" : "", unten: mitMail.contains(f.id) ? stand.firmenMail(f) : "keine E-Mail-Adresse") }.disabled(!mitMail.contains(f.id) || laeuft) }
        } header: { HStack { Text(s.l); Spacer(); Button(mitMail.isSubset(of: wahl) ? "Keine" : "Alle") { if mitMail.isSubset(of: wahl) { wahl.subtract(mitMail) } else { wahl.formUnion(mitMail) } }.disabled(mitMail.isEmpty) } } }
      }
      if !fehler.isEmpty { Section("Nicht gesendet") { ForEach(fehler, id: \.self) { Text($0).foregroundStyle(Farbe.rot.farbe) } } }
    }.frame(maxHeight: 720)
  }
  private func sende(_ l: [Datensatz]) {
    laeuft = true; fehler = []; let konto = postfach.konten.first { $0.art == "ALLGEMEIN" }?.art ?? postfach.konten[0].art
    Task {
      for f in l {
        let s = stand.firmenbrief(betreff: betreff, text: text, f); var e = MailEntwurf(); e.an = s.an; e.betreff = s.betreff; e.text = s.text
        do { try await postfach.sende(e, konto: konto, zu: Zuordnung(firmaId: f.id)); fertig.insert(f.id) } catch { fehler.append("\(f.text("name")): \(error.localizedDescription)") }
      }
      laeuft = false; if fehler.isEmpty { zu(); ansicht.meldung = "\(fertig.count) Mail\(fertig.count == 1 ? "" : "s") gesendet" }
    }
  }
}
struct PreiseBogen: View {
  let f: Datensatz
  @State private var prozent: Double? = 5
  @State private var ab = plusMonat(heute().prefix(7) + "-01", 1)
  @State private var runden = 50
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  var body: some View {
    let l = stand.aktuellePreise(f.id), p = prozent ?? 0
    Bogen(titel: "Preise anpassen", knopf: "Übernehmen", gesperrt: l.isEmpty || p == 0, ok: { let n = stand.erhoehePreise(f.id, prozent: p, ab: ab, runden: runden); zu(); ansicht.meldung = "\(n) Preise gelten ab \(datumText(ab)). Die alten bleiben als Verlauf." }) {
      ZahlText(titel: "Änderung in %", wert: $prozent, lesen: mengeLesen, schreiben: zahlText); TagWahl(titel: "Gültig ab", tag: $ab)
      Picker("Runden auf", selection: $runden) { Text("1 Cent").tag(1); Text("10 Cent").tag(10); Text("50 Cent").tag(50); Text("1 Euro").tag(100); Text("5 Euro").tag(500) }
      Section("Vorschau") { ForEach(l) { x in LabeledContent(x.text("bezeichnung")) { Text(geld(x.cent("betragCent")) + " → " + geld(rundeCent(Double(x.cent("betragCent")) * (1 + p / 100) / Double(runden)) * runden)).monospacedDigit() } } }
    }.frame(maxHeight: 640)
  }
}
/// Mehrere Zeilen gemeinsam ändern.
struct MehrereBogen<Inhalt: View>: View {
  let anzahl: Int, nenner: String
  @ViewBuilder let inhalt: Inhalt
  var body: some View { Form { Section("\(anzahl) \(nenner) ausgewählt") { inhalt } }.formStyle(.grouped).frame(maxWidth: 520) }
}
