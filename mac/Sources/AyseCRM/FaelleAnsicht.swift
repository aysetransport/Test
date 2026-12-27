import AyseKern
import SwiftUI

struct FaelleAnsicht: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @State private var filter = FallFilter.offen
  var body: some View {
    @Bindable var ansicht = ansicht
    let l = stand.faelle(filter, suche: ansicht.suche)
    Geteilt {
      List(selection: $ansicht.satz) {
        Picker("Anzeigen", selection: $filter) { ForEach(FallFilter.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).labelsHidden().selectionDisabled()
        ForEach(l) { f in
          let d = stand.faelligkeit(f)
          VStack(alignment: .leading, spacing: 3) {
            Zeile(titel: stand.anzeigeName(f), rechts: zeile([f.text("kundeName"), f.text("kundeFirma")]).isEmpty ? "" : f.text("fallnummer"), unten: zeile([f.text("auftraggeber"), schadensarten.text(f.text("schadensart"))]), marke: (fallStatus.wort(f.status).l, fallStatus.wort(f.status).farbe))
            if stand.fallOffen(f) { Text(d.text).font(.caption).foregroundStyle(d.farbe.farbe) }
          }.tag(f.id)
        }
      }.overlay { if l.isEmpty { Leer(titel: "Keine Fälle", bild: "exclamationmark.shield").allowsHitTesting(false) } }
    } rechts: { if let f = ansicht.satz.flatMap({ stand.satz("faelle", $0) }) { FallDetail(f: f).id(f.id) } else { Leer(titel: "Kein Fall ausgewählt", bild: "exclamationmark.shield") } }
    .searchable(text: $ansicht.suche, prompt: "Fallnummer, Name, Auftraggeber").navigationTitle("Schäden")
    .toolbar { Button("Excel", systemImage: "tablecells.badge.ellipsis") { ansicht.sichere("Schadens-Tracker_\(heute()).xlsx", .xlsx) { stand.schadenTrackerXlsx() } }.help("Schadens-Tracker als Excel-Mappe"); Button("CSV", systemImage: "tablecells") { ansicht.sichereCsv("Schadensfaelle_\(heute())", stand.faelleCsv()) }; Button("Neuer Fall", systemImage: "plus") { ansicht.oeffneBogen { FallBogen(f: stand.neuerFall()) } } }
  }
}
struct FallBogen: View {
  let f: Datensatz
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    SatzBogen(f.text("fallnummer").isEmpty ? "Neuer Schadensfall" : "Fall \(f.text("fallnummer"))", fallFelder, f) { stand.speichereFall(stand.speichereGeaendertes("faelle", vorher: f, $0)); ansicht.zeige(.faelle, f.id) } zusatz: { $d in
      if !stand.firmen.isEmpty { Menu("Auftraggeber aus den Firmen übernehmen") { ForEach(stand.firmen) { x in Button(stand.voll(x)) { d.setze("auftraggeber", x.text("name")); d.setze("auftraggeberUuid", x.id); if let k = stand.rechnungsKontakt(x.id, mitMail: true) { d.setze("auftraggeberKontakt", k.text("name")); d.setze("auftraggeberTelefon", k.text("telefon")); d.setze("auftraggeberEmail", k.text("email")) } } } } }
    }
  }
}
private struct FallDetail: View {
  let f: Datensatz
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @State private var notiz = ""
  var body: some View {
    let d = stand.faelligkeit(f)
    Form {
      Section {
        LabeledContent("Fall \(f.text("fallnummer"))") { Marke(marke: (fallStatus.wort(f.status).l, fallStatus.wort(f.status).farbe)) }
        if stand.fallOffen(f) { LabeledContent("Wiedervorlage") { VStack(alignment: .trailing) { Text(d.text).foregroundStyle(d.farbe.farbe); if !f.text("wiedervorlageNotiz").isEmpty { Text(f.text("wiedervorlageNotiz")).font(.caption).foregroundStyle(.secondary) } } } }
        if let t = stand.satz("touren", f.text("tourId")) { LabeledContent("Tour") { Button(datumText(t.text("datum")) + " · " + stand.tourText(t)) { ansicht.zeigeTour(t) }.buttonStyle(.link) } }
        if let x = stand.firma(f.text("auftraggeberUuid")) { LabeledContent("Auftraggeber") { Button(stand.voll(x)) { ansicht.zeige(.firmen, x.id) }.buttonStyle(.link) } }
      }
      FelderAnzeige(abschnitte: fallFelder, d: f, ohne: ["status", "wiedervorlageAm", "wiedervorlageNotiz"])
      AnlagenTeil(id: f.id)
      Section("Verlauf") {
        HStack { TextField("Notiz", text: $notiz, axis: .vertical); Button("Vermerken") { stand.vermerkeFall(f.id, "NOTIZ", notiz.trimmingCharacters(in: .whitespacesAndNewlines)); notiz = "" }.disabled(notiz.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
        ForEach(stand.verlauf(f)) { v in
          VStack(alignment: .leading, spacing: 3) { HStack { Text(verlaufArten.wort(v.text("typ")).l).font(.caption.weight(.semibold)); Spacer(); Text(zeitText(v.text("zeitpunkt"))).font(.caption).foregroundStyle(.secondary) }; Text(v.text("text")).textSelection(.enabled).lineLimit(12) }.padding(.vertical, 2)
        }
      }
    }.formStyle(.grouped)
    .safeAreaInset(edge: .bottom) {
      HStack {
        Menu("Mehr") {
          Button("Zusammenfassung kopieren") { ansicht.kopiere(stand.zusammenfassung(f)) }
          Button("Aufgabe anlegen …") { ansicht.oeffneBogen { AufgabeBogen(a: stand.neueAufgabe(bezug: ("fall", f.id))) } }
          Divider(); Button("Fall löschen …", role: .destructive) { ansicht.frage("Fall \(f.text("fallnummer")) löschen?", "Verlauf und Anlagen werden auf allen Geräten gelöscht.", "Löschen") { ansicht.satz = nil; stand.loescheFall(f) } }
        }.fixedSize()
        Menu("Status") { ForEach(fallStatus) { s in Button(s.l) { stand.setzeFallStatus(f, s.k) }.disabled(s.k == f.status) } }.fixedSize()
        Menu("Schreiben …") { ForEach(FallVorlage.allCases) { v in Button(v.rawValue) { schreibe(v) } } }.fixedSize()
        Spacer()
        Button("Nachhaken …") { ansicht.oeffneBogen { Nachhaken(f: f) } }; Button("Bearbeiten …") { ansicht.oeffneBogen { FallBogen(f: f) } }.buttonStyle(.borderedProminent)
      }.padding(12).background(.bar)
    }
  }
  private func schreibe(_ v: FallVorlage) {
    var s = stand.schreiben(v, f); s.betreff = Postfach.mitFallnummer(s.betreff, f.text("fallnummer"))
    ansicht.oeffneBogen { SchreibenBogen(s: s, zu: Zuordnung(fallId: f.id), anschrift: stand.briefAnschrift(v, f)) { s, wie in stand.vermerkeFall(f.id, "EMAIL", "\(v.rawValue) (\(wie))\nAn: \(s.an)\nBetreff: \(s.betreff)\n\n\(s.text)") } }
  }
}
private struct Nachhaken: View {
  let f: Datensatz
  @State private var kanal = "ANRUF"
  @State private var ergebnis = ""
  @State private var am = plusTage(heute(), 7)
  @State private var wartet = ""
  @State private var schritt = ""
  @Environment(Stand.self) private var stand
  @Environment(\.dismiss) private var zu
  var body: some View {
    Bogen(titel: "Kontakt festhalten", knopf: "Sichern", ok: { if let x = stand.satz("faelle", f.id) { stand.hakeNach(x, kanal, ergebnis, am: am, wartetAuf: wartet, schritt: schritt) }; zu() }) {
      Picker("Wie", selection: $kanal) { Text("Telefonat").tag("ANRUF"); Text("E-Mail").tag("EMAIL"); Text("Notiz").tag("NOTIZ") }
      TextField("Ergebnis", text: $ergebnis, axis: .vertical).lineLimit(3...8); TagWahl(titel: "Nächste Wiedervorlage", tag: $am)
      Picker("Wartet auf", selection: $wartet) { ForEach(fallPartner) { Text($0.l).tag($0.k) } }; TextField("Nächster Schritt", text: $schritt)
    }.onAppear { wartet = f.text("wartetAuf"); schritt = f.text("wiedervorlageNotiz") }
  }
}
