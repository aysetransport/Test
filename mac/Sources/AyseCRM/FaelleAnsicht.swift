import AyseKern
import SwiftUI

struct FaelleAnsicht: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @State private var filter = FallFilter.offen
  @State private var mehr: Set<String> = []
  @State private var am = plusTage(heute(), 7)
  var body: some View {
    @Bindable var ansicht = ansicht
    let l = stand.faelle(filter, suche: ansicht.suche)
    Geteilt {
      List(selection: mehrfach($ansicht.satz, $mehr)) {
        Picker("Anzeigen", selection: $filter) { ForEach(FallFilter.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).labelsHidden().selectionDisabled()
        ForEach(l) { f in
          let d = stand.faelligkeit(f)
          VStack(alignment: .leading, spacing: 3) {
            Zeile(titel: stand.anzeigeName(f), rechts: zeile([f.text("kundeName"), f.text("kundeFirma")]).isEmpty ? "" : f.text("fallnummer"), unten: zeile([f.text("auftraggeber"), schadensarten.text(f.text("schadensart"))]), marke: (fallStatus.wort(f.status).l, fallStatus.wort(f.status).farbe))
            if stand.fallOffen(f) { Text(d.text).font(.caption).modifier(Ampel(farbe: d.farbe)) }
          }.tag(f.id)
        }
      }.overlay { if l.isEmpty { Leer(titel: "Keine Fälle", bild: "exclamationmark.shield").allowsHitTesting(false) } }
    } rechts: { if mehr.count > 1 { mehrere } else if let f = ansicht.satz.flatMap({ stand.satz("faelle", $0) }) { FallDetail(f: f).id(f.id) } else { Leer(titel: "Kein Fall ausgewählt", bild: "exclamationmark.shield") } }
    .searchable(text: $ansicht.suche, prompt: "Fallnummer, Name, Auftraggeber").navigationTitle("Schäden").onChange(of: ansicht.satz) { if mehr.count > 1 { mehr = [] } }
    .toolbar { AnsichtenMenue(art: "faelle", werte: [filter.rawValue, ansicht.suche]) { w in filter = FallFilter(rawValue: w[0]) ?? .offen; ansicht.suche = w[1] }; Button("Excel", systemImage: "tablecells.badge.ellipsis") { ansicht.sichere("Schadens-Tracker_\(heute()).xlsx", .xlsx) { stand.schadenTrackerXlsx() } }.help("Schadens-Tracker als Excel-Mappe"); Button("CSV", systemImage: "tablecells") { ansicht.sichereCsv("Schadensfaelle_\(heute())", stand.faelleCsv()) }; Button("Neuer Fall", systemImage: "plus") { ansicht.oeffneBogen { FallBogen(f: stand.neuerFall()) } } }
  }
  private var mehrere: some View {
    let l = mehr.compactMap { stand.satz("faelle", $0) }
    return MehrereBogen(anzahl: mehr.count, nenner: "Fälle") {
      Menu("Status ändern") { ForEach(fallStatus) { s in Button(s.l) { for f in l { stand.setzeFallStatus(f, s.k) } } } }
      TagWahl(titel: "Wiedervorlage", tag: $am); Button("Wiedervorlage setzen") { for f in l where stand.fallOffen(f) { stand.setzeWiedervorlage(f, am: am) } }
    }
  }
}
struct FallBogen: View {
  let f: Datensatz
  @State private var meldung = ""
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    SatzBogen(f.text("fallnummer").isEmpty ? "Neuer Schadensfall" : "Fall \(f.text("fallnummer"))", fallFelder, f) { stand.speichereFall(stand.speichereGeaendertes("faelle", vorher: f, $0)); ansicht.zeige(.faelle, f.id) } zusatz: { $d in
      if !stand.firmen.isEmpty { Menu("Auftraggeber aus den Firmen übernehmen") { ForEach(stand.firmen) { x in Button(stand.voll(x)) { d.setze("auftraggeber", x.text("name")); d.setze("auftraggeberUuid", x.id); if let k = stand.rechnungsKontakt(x.id, mitMail: true) { d.setze("auftraggeberKontakt", k.text("name")); d.setze("auftraggeberTelefon", k.text("telefon")); d.setze("auftraggeberEmail", k.text("email")) } } } } }
      if !d.text("schadensdatum").isEmpty { let t = stand.touren(am: d.text("schadensdatum")); if !t.isEmpty { Menu("Fahrer und Fahrzeug aus der Tourenplanung") { ForEach(t) { x in Button(zeile([stand.tourText(x), x.text("kennzeichen"), stand.maName(x.text("fahrerId"))])) { let v = stand.neuerFall(tour: x); for k in ["tourId", "tour", "fahrzeug", "fahrer", "beifahrer1", "beifahrer2"] { d.felder[k] = v.felder[k] } } } } } }
      DisclosureGroup("Felder aus einer Schadensmeldung füllen") {
        TextField("Text der Meldung einfügen", text: $meldung, axis: .vertical).lineLimit(3...8)
        Button("Leere Felder füllen") { let w = stand.fallfelder(meldung); for (k, v) in w where d.text(k).isEmpty && d.zahl(k) == nil { d.felder[k] = v }; if d.text("beschreibung").isEmpty { d.setze("beschreibung", String(meldung.prefix(2000))) }; if w.isEmpty { ansicht.meldung = "Im Text steht kein Datum, Kennzeichen, Betrag oder Aktenzeichen." } }.disabled(meldung.isEmpty)
      }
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
        Kopf(titel: "Fall \(f.text("fallnummer"))", marke: (fallStatus.wort(f.status).l, fallStatus.wort(f.status).farbe))
        if stand.fallOffen(f) { LabeledContent("Wiedervorlage") { VStack(alignment: .trailing) { Text(d.text).foregroundStyle(d.farbe.farbe); if !f.text("wiedervorlageNotiz").isEmpty { Text(f.text("wiedervorlageNotiz")).font(.caption).foregroundStyle(.secondary) } } } }
        if let t = stand.satz("touren", f.text("tourId")) { LabeledContent("Tour") { Button(datumText(t.text("datum")) + " · " + stand.tourText(t)) { ansicht.zeigeTour(t) }.buttonStyle(.link) } }
        if let x = stand.firma(f.text("auftraggeberUuid")) { LabeledContent("Auftraggeber") { Button(stand.voll(x)) { ansicht.zeige(.firmen, x.id) }.buttonStyle(.link) } }
        if !(f.text("kundeTelefon") + f.text("auftraggeberTelefon")).isEmpty { HStack { ForEach([("Geschädigten anrufen", "kundeTelefon"), ("Auftraggeber anrufen", "auftraggeberTelefon")], id: \.1) { t, k in if !f.text(k).isEmpty { Button(t, systemImage: "phone") { rufeAn(f.text(k)) }.help(f.text(k)) } } } }
      }
      Section("Haftung und Fristen") {
        if let t = stand.meldetage(f) { Label(t > 7 ? "Erst \(t) Tage nach der Ablieferung gemeldet: Bei nicht erkennbaren Schäden gilt die Anzeigefrist von 7 Tagen (§ 438 Abs. 2 HGB)." : "Meldung nach \(t) Tagen, innerhalb der Anzeigefrist von 7 Tagen.", systemImage: t > 7 ? "exclamationmark.triangle" : "checkmark.circle").foregroundStyle(t > 7 ? Farbe.gelb.farbe : .primary) }
        if let h = stand.haftungText(f) { LabeledContent("Grenze § 431 HGB", value: h); Text("Bei Vorsatz oder Leichtfertigkeit gilt keine Grenze (§ 435 HGB).").font(.caption).foregroundStyle(.secondary) } else { Text("Für die Haftungsgrenze (§ 431 HGB) das Gewicht der beschädigten Ware eintragen.").foregroundStyle(.secondary) }
        if let v = stand.verjaehrung(f) { LabeledContent("Verjährung", value: "Frachtvertrag meist \(datumText(v.fracht)), sonst \(datumText(v.regel))") }
      }
      let fotos = stand.tourNachweise(f), kontrollen = stand.tourKontrollen(f)
      if !fotos.isEmpty || !kontrollen.isEmpty { Section("Nachweise aus der Tour") {
        ForEach(kontrollen) { x in Zeile(titel: "Abfahrtskontrolle", unten: x.text("text")) }
        ForEach(fotos) { a in Button { Task { do { ansicht.oeffne(a.text("anzeigename"), try await stand.ladeAnlage(a)) } catch { ansicht.meldung = error.localizedDescription } } } label: { Label(a.text("anzeigename"), systemImage: "photo") }.buttonStyle(.plain) }
      } }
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
          Button("Beweis-Paket als PDF …") { Task { let p = await stand.beweispaket(f); ansicht.sicherePdf("Beweispaket_\(f.text("fallnummer"))", p.html, .hoch); if p.fehlt > 0 { ansicht.meldung = "\(p.fehlt) Bild\(p.fehlt == 1 ? "" : "er") nicht geladen; die Namen stehen am Ende des Dokuments." } } }
          Button("Vergleichspaket …") { vergleichspaket() }.disabled(f.cent("vergleichCent") <= 0).help(f.cent("vergleichCent") > 0 ? "Anschreiben mit Vergleichsvereinbarung" : "Zuerst den Vergleichsbetrag eintragen")
          Button("Aufgabe anlegen …") { ansicht.oeffneBogen { AufgabeBogen(a: stand.neueAufgabe(bezug: ("fall", f.id))) } }
          Divider(); Button("Fall löschen …", role: .destructive) { ansicht.frage("Fall \(f.text("fallnummer")) löschen?", "Verlauf und Anlagen werden auf allen Geräten gelöscht.", "Löschen") { ansicht.satz = nil; stand.loescheFall(f) } }
        }.fixedSize()
        Menu("Status") { ForEach(fallStatus) { s in Button(s.l) { stand.setzeFallStatus(f, s.k) }.disabled(s.k == f.status) }; Divider(); Button("Mit Notiz ändern …") { ansicht.oeffneBogen { StatusBogen(f: f) } } }.fixedSize()
        Menu("Schreiben …") { ForEach(FallVorlage.allCases) { v in Button(v.rawValue) { schreibe(v) } }; Divider(); Button("Freies Schreiben") { oeffne(Schreiben(an: f.text("kundeEmail"), betreff: Postfach.mitFallnummer("", f.text("fallnummer")), text: "Sehr geehrte Damen und Herren,\n\n\n\nMit freundlichen Grüßen\n\n" + stand.unterschrift(chef: false)), .zwischenbescheid, "Schreiben") } }.fixedSize()
        Spacer()
        Button("Nachhaken …") { ansicht.oeffneBogen { Nachhaken(f: f) } }; Button("Bearbeiten …") { ansicht.oeffneBogen { FallBogen(f: f) } }.buttonStyle(.borderedProminent)
      }.padding(12).background(.bar)
    }
  }
  private func schreibe(_ v: FallVorlage) {
    var s = stand.schreiben(v, f); s.betreff = Postfach.mitFallnummer(s.betreff, f.text("fallnummer"))
    oeffne(s, v, v.rawValue)
  }
  private func oeffne(_ s: Schreiben, _ v: FallVorlage, _ name: String, beilage: String = "", anhaenge: [MailAnhang] = []) {
    ansicht.oeffneBogen { SchreibenBogen(s: s, zu: Zuordnung(fallId: f.id), anschrift: stand.briefAnschrift(v, f), anhaenge: anhaenge, beilage: beilage, nachher: v == .vergleich ? { if let x = stand.satz("faelle", f.id) { stand.setzeWiedervorlage(x, am: plusTage(heute(), 14), wartetAuf: "ANSPRUCHSTELLER", schritt: beilage.isEmpty ? "Antwort auf Vergleichsangebot" : "Unterschriebene Vergleichsvereinbarung zurück?") } } : nil) { s, wie in
      stand.vermerkeFall(f.id, wie == "Brief" ? "BRIEF" : "EMAIL", "\(name) (\(wie))\nAn: \(s.an)\nBetreff: \(s.betreff)\n\n\(s.text)") } }
  }
  /// Anschreiben und Vereinbarung: als Brief zwei Seiten, als Mail hängt die Vereinbarung als PDF an.
  private func vergleichspaket() {
    Task {
      do {
        let v = stand.vereinbarungHtml(f), ziel = FileManager.default.temporaryDirectory.appendingPathComponent(kennung() + ".pdf"); defer { try? FileManager.default.removeItem(at: ziel) }
        try await Drucker.pdf("<!doctype html><html lang=\"de\"><head><meta charset=\"utf-8\"><style>body{font:10.5pt/1.5 Arial,sans-serif}</style></head><body>\(v.replacingOccurrences(of: "break-before:page;page-break-before:always", with: ""))</body></html>", nach: ziel, .hoch)
        var s = stand.vergleichsschreiben(f); s.betreff = Postfach.mitFallnummer(s.betreff, f.text("fallnummer"))
        oeffne(s, .vergleich, "Vergleichspaket", beilage: v, anhaenge: [MailAnhang(name: "Vergleichsvereinbarung_\(f.text("fallnummer")).pdf", typ: "application/pdf", daten: try Data(contentsOf: ziel))])
      } catch { ansicht.meldung = error.localizedDescription }
    }
  }
}
struct StatusBogen: View {
  let f: Datensatz
  @State private var status = ""
  @State private var notiz = ""
  @Environment(Stand.self) private var stand
  @Environment(\.dismiss) private var zu
  var body: some View {
    Bogen(titel: "Status ändern", knopf: "Sichern", ok: { if let x = stand.satz("faelle", f.id) { stand.setzeFallStatus(x, status, notiz: notiz) }; zu() }) {
      Picker("Status", selection: $status) { ForEach(fallStatus) { Text($0.l).tag($0.k) } }; TextField("Notiz für den Verlauf", text: $notiz, axis: .vertical).lineLimit(3...8)
    }.onAppear { status = fallStatus.wort(f.status).k }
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
      Picker("Wie", selection: $kanal) { Text("Telefonat").tag("ANRUF"); Text("E-Mail").tag("EMAIL"); Text("Nachricht").tag("NACHRICHT"); Text("Schreiben").tag("BRIEF"); Text("Sonstiges").tag("NOTIZ") }
      TextField("Ergebnis", text: $ergebnis, axis: .vertical).lineLimit(3...8); TagWahl(titel: "Nächste Wiedervorlage", tag: $am)
      Picker("Wartet auf", selection: $wartet) { ForEach(fallPartner) { Text($0.l).tag($0.k) } }; TextField("Nächster Schritt", text: $schritt)
    }.onAppear { wartet = f.text("wartetAuf"); schritt = f.text("wiedervorlageNotiz") }
  }
}
