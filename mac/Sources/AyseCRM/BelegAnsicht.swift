import AyseKern
import SwiftUI
import UniformTypeIdentifiers

/// Ein Beleg: Inhalt (im Entwurf bearbeitbar, wird laufend gesichert) und alles, was man damit tun kann.
struct BelegAnsicht: View {
  let id: String
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @State private var frage: Frage?
  enum Frage { case storno, loeschen, gesendet, gemahnt }

  private var b: Datensatz { stand.beleg(id) ?? Datensatz([:]) }
  private var firmaId: String { b.text("firmaId") }

  var body: some View {
    let b = b, frei = stand.bearbeitbar(b), s = b.summen, extern = b.wahr("extern")
    Form {
      Section {
        Kopf(titel: "\(b.artName) \(b.nummer)", marke: stand.marke(b))
        LabeledContent("Firma", value: stand.firmaName(firmaId))
        verweise
        if extern { Text(b.wahr("gutschriftverfahren") ? "Gutschrift des Auftraggebers (Gutschriftverfahren) – nicht im System erstellt" : "Externe Rechnung – nicht im System erstellt").foregroundStyle(.secondary) }
        else if !frei { Text("Versendete Belege sind geschützt. Änderungen laufen über „Korrigieren“.").font(.callout).foregroundStyle(.secondary) }
        if stand.einstellung("name").isEmpty, !extern {
          HStack { Label("Eigene Firmendaten fehlen – sie stehen auf jeder Rechnung.", systemImage: "exclamationmark.triangle").foregroundStyle(Farbe.gelb.farbe); Spacer(); SettingsLink { Text("Eintragen …") } }
        }
      }
      Section("Angaben") {
        Group {
          DatePicker("Datum", selection: tag("datum"), displayedComponents: .date)
          DatePicker(b.art == "RECHNUNG" ? "Fällig am" : b.art == "GUTSCHRIFT" ? "Auszahlung bis" : "Gültig bis", selection: tag("faelligAm"), displayedComponents: .date)
          ZahlFeld(titel: "MwSt. %", wert: Binding(get: { Double(b.mwstProzent) }, set: { w in aendere { $0.felder["mwstProzent"] = .zahl(max(0, w.rounded(.down))) } }), lesen: mengeLesen, schreiben: zahlText)
          if b.art != "ANGEBOT" { TextField("Bestellnummer / Referenz des Kunden", text: feld("bestellnummer")) }
          Picker("Unterschrift", selection: feld("unterzeichner")) { Text("Bearbeiter/in").tag(""); Text("Geschäftsführer/in").tag("GF") }
          TextField("Einleitung", text: feld("einleitung"), axis: .vertical)
        }.disabled(!frei)
      }
      Section("Positionen") {
        Positionen(positionen: Binding(get: { b.positionen }, set: { l in aendere { $0.setzePositionen(l) } }), frei: frei, preise: stand.vonFirma("preise", firmaId).sorted { $0.text("bezeichnung") < $1.text("bezeichnung") })
        LabeledContent("Summe netto", value: geld(s.netto))
        LabeledContent("MwSt. \(zahlText(b.mwstProzent)) %", value: geld(s.mwst))
        LabeledContent("Gesamt") { Text(geld(s.brutto)).bold() }
        if b.art == "RECHNUNG", stand.gutgeschrieben(b) != 0 { LabeledContent("Gutgeschrieben", value: "− " + geld(stand.gutgeschrieben(b))) }
        if b.cent("bezahltCent") > 0 { LabeledContent("Bezahlt" + (b.text("bezahltAm").isEmpty ? "" : " am " + datumText(b.text("bezahltAm"))), value: geld(b.cent("bezahltCent"))) }
        if b.art == "RECHNUNG", stand.offen(b) != s.brutto { LabeledContent("Offen", value: geld(stand.offen(b))) }
      }.monospacedDigit()
      Section("Abschluss") {
        TextField("Schlusstext ({FAELLIG} = Fälligkeitsdatum)", text: feld("schluss"), axis: .vertical).disabled(!frei)
        if b.art != "ANGEBOT" {
          Toggle("Leistungszeitraum", isOn: Binding(get: { !b.text("leistungVon").isEmpty }, set: { an in aendere { $0.setzeDatum("leistungVon", an ? heute() : ""); $0.setzeDatum("leistungBis", an ? heute() : "") } }))
          if !b.text("leistungVon").isEmpty {
            DatePicker("von", selection: tag("leistungVon"), displayedComponents: .date)
            DatePicker("bis", selection: tag("leistungBis"), in: (alsDatum(b.text("leistungVon")) ?? .distantPast)..., displayedComponents: .date)
          }
        }
        TextField("Interne Notiz", text: feld("notiz"), axis: .vertical)
      }
    }
    .formStyle(.grouped)
    .navigationTitle("\(b.artName) \(b.nummer)")
    .toolbar { werkzeuge(b) }
    .confirmationDialog(frageTitel, isPresented: Binding(get: { frage != nil }, set: { if !$0 { frage = nil } }), presenting: frage) { f in
      switch f {
      case .storno: Button("Stornieren", role: .destructive) { stand.setzeStatus(b, "STORNIERT") }
      case .loeschen: Button("Löschen", role: .destructive) { ansicht.auswahl = nil; stand.loesche(b) }
      case .gesendet: Button("Ja, als versendet markieren") { stand.versendet(b, wie: "per E-Mail über den Mac") }
      case .gemahnt: Button("Ja, Mahnstufe erhöhen") { stand.berichtigen(b, status: "GUELTIG", bezahlt: b.cent("bezahltCent"), am: b.text("bezahltAm"), mahnstufe: min(4, b.cent("mahnstufe") + 1), grund: "per E-Mail über den Mac") }
      }
      Button(f == .gesendet || f == .gemahnt ? "Noch nicht" : "Abbrechen", role: .cancel) {}
    } message: { f in
      Text(f == .storno ? "Die Rechnung bleibt erhalten, zählt aber nicht mehr zum Umsatz und zu den offenen Posten." : f == .loeschen ? "Das gilt auf allen Geräten. Die Nummer wird wieder frei." : "Die App kann nicht sehen, ob die E-Mail im Mailprogramm abgeschickt wurde.")
    }
  }
  private var frageTitel: String {
    switch frage { case .storno: "\(b.nummer) stornieren?"; case .loeschen: "\(b.nummer) löschen?"; case .gesendet, .gemahnt: "Wurde die E-Mail abgeschickt?"; case nil: "" }
  }

  @ViewBuilder private var verweise: some View {
    let l = [("Zu", stand.beleg(b.text("bezug"))), ("Korrektur zu", stand.beleg(b.text("korrekturVon"))), ("Ersetzt durch", stand.beleg(b.text("ersetztDurch")))].compactMap { t, x in x.map { (t, $0) } }
      + (b.art == "RECHNUNG" ? stand.gutschriftenZu(b).map { ("Gutschrift", $0) } : [])
    ForEach(l, id: \.1.id) { titel, x in LabeledContent(titel) { Button(x.nummer) { ansicht.auswahl = x.id }.buttonStyle(.link) } }
  }

  // MARK: Aktionen

  @ToolbarContentBuilder private func werkzeuge(_ b: Datensatz) -> some ToolbarContent {
    ToolbarItemGroup {
      if !b.wahr("extern") {
        Button { sicherePdf(b) } label: { Label("PDF sichern", systemImage: "arrow.down.doc") }.help("Als PDF sichern")
        Button { Drucker.drucken(stand.belegHtml(b)) } label: { Label("Drucken", systemImage: "printer") }.help("Drucken")
        Button { Task { await sendeMail(b, mahnung: false) } } label: { Label("Per E-Mail senden", systemImage: "envelope") }.help("Im Mailprogramm öffnen")
      }
      if stand.istOffen(b) { Button("Zahlung erfassen") { ansicht.blatt = .zahlung(id) } }
      if b.status == "ENTWURF" { Button("Als versendet markieren") { stand.versendet(b, wie: "ohne E-Mail, z. B. per Post") }.help("Wenn der Beleg per Post oder auf anderem Weg herausging") }
      Menu { mehr(b) } label: { Label("Weitere Aktionen", systemImage: "ellipsis.circle") }
    }
  }
  @ViewBuilder private func mehr(_ b: Datensatz) -> some View {
    let rechnung = b.art == "RECHNUNG", verbucht = !["ENTWURF", "STORNIERT"].contains(b.status)
    if b.art != "ANGEBOT", !b.wahr("extern") { Button("E-Rechnung (ZUGFeRD-PDF) sichern …") { sichereZugferd(b) }; Button("E-Rechnung (XRechnung) sichern …") { sichereXml(b) } }
    if stand.istUeberfaellig(b), !b.wahr("extern") { Button("\(mahnstufen[min(b.cent("mahnstufe"), 3)]) per E-Mail …") { Task { await sendeMail(b, mahnung: true) } } }
    if stand.istUeberfaellig(b) {
      if !b.wahr("extern") { Button("Mahnung als Brief …") { let an = BriefAn.firma(firmaId), s = stand.brief("MAHNUNG", an: an, werte: stand.mahnWerte(b)); ansicht.oeffneBogen { SchreibenBogen(s: s, anschrift: stand.anschrift(an), vermerke: { s, _ in stand.vermerkeBrief(s, an: an); if var x = stand.beleg(b.id), x.cent("mahnstufe") == b.cent("mahnstufe"), b.cent("mahnstufe") < 4 { x.setze("mahnstufe", b.cent("mahnstufe") + 1); stand.speichereBeleg(x) } }) } } }
      Button("Verzugszinsen …") { ansicht.oeffneBogen { ZinsenBogen(b: b) } }
    }
    if b.wahr("gutschriftverfahren") { Button("Gegen Touren prüfen …") { ansicht.oeffneBogen { GutschriftPruefen(b: b) } } }
    if !b.wahr("extern") { Button("Kopieren") { let id = stand.kopiere(beleg: b); if let k = stand.beleg(id) { ansicht.zeigeBeleg(k) } } }
    if rechnung, !b.wahr("extern") { Picker("Wiederholen", selection: Binding(get: { stand.wiederholung(b) }, set: { stand.setzeWiederholung(b, $0) })) { Text("nie").tag(""); ForEach(wiederholungen, id: \.self) { Text($0).tag($0) } } }
    if rechnung, verbucht { Button("Gutschrift schreiben …") { ansicht.blatt = .gutschrift(id) } }
    if b.art == "GUTSCHRIFT", b.status == "OFFEN" { Button("Als ausgezahlt / verrechnet markieren") { stand.ausgezahlt(b) } }
    if b.art == "ANGEBOT", !["ANGENOMMEN", "ABGELEHNT"].contains(b.status) {
      Button("In Rechnung umwandeln") { ansicht.auswahl = stand.zuRechnung(b) }
      Button("Abgelehnt") { stand.setzeStatus(b, "ABGELEHNT") }
    }
    if rechnung, b.status != "ENTWURF" { Button("Korrigieren …") { ansicht.blatt = .korrigieren(id) } }
    if !rechnung, b.status != "ENTWURF" { Button("Status berichtigen …") { ansicht.blatt = .berichtigen(id) } }
    Divider()
    if rechnung, b.status != "STORNIERT" { Button("Stornieren …", role: .destructive) { frage = .storno } }
    if stand.loeschbar(b) { Button("Löschen …", role: .destructive) { frage = .loeschen } }
  }

  private func sicherePdf(_ b: Datensatz) {
    guard let ziel = frageZiel(stand.dateiname(b) + ".pdf", .pdf) else { return }
    Task { do { try await Drucker.pdf(stand.belegHtml(b), nach: ziel) } catch { ansicht.meldung = error.localizedDescription } }
  }
  /// PDF mit eingebetteter E-Rechnung: lesbar für Menschen und Buchhaltungsprogramme.
  private func sichereZugferd(_ b: Datensatz) {
    let fehlt = stand.eRechnungLuecken(b)
    guard fehlt.isEmpty else { ansicht.meldung = "Für eine gültige E-Rechnung fehlt noch:\n" + fehlt.map { "• " + $0 }.joined(separator: "\n"); return }
    guard let ziel = frageZiel(stand.dateiname(b) + "_ZUGFeRD.pdf", .pdf) else { return }
    Task {
      do {
        let roh = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf"); defer { try? FileManager.default.removeItem(at: roh) }
        try await Drucker.pdf(stand.belegHtml(b), nach: roh); try stand.zugferdPdf(Data(contentsOf: roh), b).write(to: ziel, options: .atomic)
      } catch { ansicht.meldung = error.localizedDescription }
    }
  }
  private func sichereXml(_ b: Datensatz) {
    let fehlt = stand.eRechnungLuecken(b)
    guard fehlt.isEmpty else { ansicht.meldung = "Für eine gültige E-Rechnung fehlt noch:\n" + fehlt.map { "• " + $0 }.joined(separator: "\n"); return }
    guard let ziel = frageZiel(stand.dateiname(b) + "_XRechnung.xml", .xml) else { return }
    do { try Data(stand.eRechnungXml(b).utf8).write(to: ziel) } catch { ansicht.meldung = error.localizedDescription }
  }
  /// Öffnet die fertige E-Mail mit PDF (und E-Rechnung) im Mailprogramm des Macs.
  private func sendeMail(_ b: Datensatz, mahnung: Bool) async {
    guard let dienst = NSSharingService(named: .composeEmail) else { ansicht.meldung = "Auf diesem Mac ist kein Mailprogramm eingerichtet"; return }
    do {
      let ordner = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
      let pdf = ordner.appendingPathComponent(stand.dateiname(b) + ".pdf")
      try await Drucker.pdf(stand.belegHtml(b), nach: pdf)
      var anhaenge = [pdf]
      if b.art != "ANGEBOT", stand.eRechnungLuecken(b).isEmpty {
        let xml = ordner.appendingPathComponent(stand.dateiname(b) + "_XRechnung.xml"); try Data(stand.eRechnungXml(b).utf8).write(to: xml); anhaenge.append(xml)
      }
      let k = stand.rechnungsKontakt(firmaId, mitMail: true), summe = geld(b.summen.brutto), faellig = datumText(b.text("faelligAm")), stufe = mahnstufen[min(b.cent("mahnstufe"), 3)]
      let text = mahnung
        ? "unsere Rechnung \(b.nummer) vom \(datumText(b.text("datum"))) über \(summe) war am \(faellig) fällig. Offen sind noch \(geld(stand.offen(b))).\n\nSicher ist die Zahlung nur übersehen worden. Bitte überweisen Sie den offenen Betrag innerhalb von 7 Tagen. Sollte sich die Zahlung mit diesem Schreiben überschnitten haben, betrachten Sie es bitte als gegenstandslos.\n\nDie Rechnung finden Sie noch einmal im Anhang."
        : "anbei erhalten Sie unser\(b.art == "ANGEBOT" ? "" : "e") \(b.artName) \(b.nummer) über \(summe)\(b.art == "RECHNUNG" ? ", zahlbar bis \(faellig)" : "")."
      let gruss = [stand.einstellung("bearbeiter"), stand.einstellung("name")].filter { !$0.isEmpty }.joined(separator: "\n")
      dienst.recipients = [k?.text("email") ?? stand.firma(firmaId)?.text("email") ?? ""].filter { !$0.isEmpty }
      dienst.subject = (mahnung ? stufe + ": " : "") + "\(b.artName) \(b.nummer)"
      let inhalt: [Any] = ["\(k.map { "Guten Tag \($0.text("name"))" } ?? "Sehr geehrte Damen und Herren"),\n\n\(text)\n\nMit freundlichen Grüßen\n\(gruss)"] + anhaenge
      guard dienst.canPerform(withItems: inhalt) else { ansicht.meldung = "Das Mailprogramm nimmt keine Anhänge an. Bitte Apple Mail einrichten oder das PDF sichern."; return }
      dienst.perform(withItems: inhalt)
      if mahnung { frage = .gemahnt } else if b.status == "ENTWURF" { frage = .gesendet }
    } catch { ansicht.meldung = error.localizedDescription }
  }

  // MARK: Felder

  /// Ändert den aktuellen Stand des Belegs – nie eine alte Kopie, sonst ginge verloren, was inzwischen aus der Cloud kam.
  private func aendere(_ arbeit: (inout Datensatz) -> Void) {
    guard let alt = stand.beleg(id) else { return }
    var neu = alt; arbeit(&neu); if neu != alt { stand.speichereBeleg(neu) }
  }
  private func feld(_ k: String) -> Binding<String> { Binding(get: { b.text(k) }, set: { w in aendere { $0.setze(k, w) } }) }
  private func tag(_ k: String) -> Binding<Date> {
    Binding(get: { alsDatum(b.text(k)) ?? Date() }, set: { w in aendere {
      $0.setzeDatum(k, isoTag(w)); if k == "leistungVon", $0.text("leistungBis") < isoTag(w) { $0.setzeDatum("leistungBis", isoTag(w)) }
    } })
  }
}

struct Positionen: View {
  @Binding var positionen: [Position]
  let frei: Bool
  let preise: [Datensatz]
  var body: some View {
    Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
      GridRow { Text("Leistung"); Text("Einheit"); Text("Menge"); Text("Einzelpreis €"); Text("Gesamt").gridColumnAlignment(.trailing); Text("") }.font(.caption).foregroundStyle(.secondary)
      ForEach(positionen.indices, id: \.self) { i in
        GridRow {
          TextField("Leistung", text: an(i, \.bez, ""), axis: .vertical).frame(minWidth: 160)
          TextField("Einheit", text: an(i, \.einheit, "")).frame(width: 90)
          ZahlFeld(titel: "Menge", wert: an(i, \.menge, 0), lesen: mengeLesen, schreiben: { zahlText($0).replacingOccurrences(of: ".", with: ",") }).frame(width: 70)
          ZahlFeld(titel: "Einzelpreis", wert: Binding(get: { Double(an(i, \.einzelCent, 0).wrappedValue) }, set: { an(i, \.einzelCent, 0).wrappedValue = Int($0) }), lesen: { geldLesen($0).map(Double.init) }, schreiben: { geldOhneSymbol(Int($0)) }).frame(width: 90)
          Text(geld(positionen.indices.contains(i) ? positionen[i].summe : 0)).frame(minWidth: 80, alignment: .trailing)
          Button { if positionen.indices.contains(i) { positionen.remove(at: i) } } label: { Label("Position \(i + 1) entfernen", systemImage: "minus.circle").labelStyle(.iconOnly) }.buttonStyle(.borderless).opacity(frei ? 1 : 0)
        }
      }
    }
    .labelsHidden().textFieldStyle(.roundedBorder).disabled(!frei)
    if frei {
      HStack {
        Button("Position hinzufügen", systemImage: "plus") { positionen.append(Position()) }
        if !preise.isEmpty {
          Menu("Aus Preisliste") {
            ForEach(preise) { p in
              Button("\(p.text("bezeichnung")) (\(geld(p.cent("betragCent"))))") { positionen.append(Position(bez: p.text("bezeichnung"), einheit: p.text("einheit"), einzelCent: p.cent("betragCent"))) }
            }
          }.fixedSize()
        }
      }
    }
  }
  /// Zeile i sicher ansprechen – beim Entfernen fragt SwiftUI die verschwundene Zeile noch einmal ab.
  private func an<T>(_ i: Int, _ pfad: WritableKeyPath<Position, T>, _ leer: T) -> Binding<T> {
    Binding(get: { positionen.indices.contains(i) ? positionen[i][keyPath: pfad] : leer }, set: { if positionen.indices.contains(i) { positionen[i][keyPath: pfad] = $0 } })
  }
}

/// Zahl oder Betrag als Text: übernimmt nur Lesbares, räumt beim Verlassen auf.
struct ZahlFeld: View {
  let titel: String
  @Binding var wert: Double
  let lesen: (String) -> Double?
  let schreiben: (Double) -> String
  @State private var text = ""
  @FocusState private var aktiv: Bool
  var body: some View {
    TextField(titel, text: $text).focused($aktiv).multilineTextAlignment(.trailing).foregroundStyle(aktiv && lesen(text) == nil ? Farbe.rot.farbe : .primary)
      .onAppear { text = schreiben(wert) }
      .onChange(of: text) { if aktiv, let w = lesen(text) { wert = w } }
      .onChange(of: wert) { if !aktiv { text = schreiben(wert) } }
      .onChange(of: aktiv) { if !aktiv { text = schreiben(wert) } }
  }
}
