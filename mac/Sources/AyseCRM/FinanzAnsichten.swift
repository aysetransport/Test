import AyseKern
import SwiftUI
import UniformTypeIdentifiers
import Vision

// MARK: Eingangsrechnungen

struct EingangAnsicht: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @State private var nurOffen = true
  var body: some View {
    @Bindable var ansicht = ansicht
    let l = stand.eingangsrechnungen(suche: ansicht.suche, nurOffen: nurOffen)
    Geteilt {
      List(selection: $ansicht.satz) {
        Picker("Anzeigen", selection: $nurOffen) { Text("Offen").tag(true); Text("Alle").tag(false) }.pickerStyle(.segmented).labelsHidden().selectionDisabled()
        ForEach(l) { e in
          Zeile(titel: e.text("lieferant"), rechts: (e.art == "GUTSCHRIFT" ? "− " : "") + geld(stand.eingangBrutto(e)), unten: zeile([e.nummer, datumText(e.text("datum")), e.text("faelligAm").isEmpty ? "" : "fällig " + datumText(e.text("faelligAm"))]), marke: stand.eingangMarke(e)).tag(e.id)
        }
      }.overlay { if l.isEmpty { Leer(titel: "Keine Eingangsrechnungen", bild: "tray.and.arrow.down").allowsHitTesting(false) } }
    } rechts: {
      if let e = ansicht.satz.flatMap({ stand.satz("eingangsrechnungen", $0) }) { detail(e) } else { vorschlag }
    }
    .searchable(text: $ansicht.suche, prompt: "Lieferant, Nummer").navigationTitle("Eingangsrechnungen")
    .toolbar {
      Button("E-Rechnung einlesen …", systemImage: "square.and.arrow.down") { liesEin() }.help("XRechnung (XML) oder ZUGFeRD-PDF")
      let n = stand.eingereichteBelege().count
      if n > 0 { Button("Belege der Fahrer (\(n))", systemImage: "camera") { ansicht.oeffneBogen { EingereichteBogen() } }.help("Von Fahrern eingereichte Belege prüfen") }
      Button("Scans einlesen …", systemImage: "doc.viewfinder") { let u = waehleDateien([.pdf, .image]); if !u.isEmpty { ansicht.oeffneBogen { EingangStapel(urls: u) } } }.help("Mehrere gescannte Rechnungen auf einmal erfassen")
      Button("Scannen …", systemImage: "scanner") { ansicht.oeffneBogen { ScannerBogen { u in ansicht.oeffneBogen { EingangStapel(urls: u) } } } }.help("Rechnungen mit dem Scanner erfassen")
      Button("Neu", systemImage: "plus") { ansicht.oeffneBogen { EingangBogen(neu()) } }
    }
    .dropDestination(for: URL.self) { l, _ in l.forEach(lies); return !l.isEmpty }
  }
  private func neu() -> Datensatz { Datensatz(["id": .text(kennung()), "art": .text("RECHNUNG"), "datum": .text(heute()), "status": .text("OFFEN"), "kategorie": .text("SONSTIGES")]) }
  private func liesEin() { waehleDateien([.pdf, .xml]).forEach(lies) }
  private func lies(_ u: URL) {
    do {
      let d = try Data(contentsOf: u), r = try eRechnungLesen(d); var e = neu()
      if stand.alle("eingangsrechnungen").contains(where: { normal($0.nummer) == normal(r.nummer) && normal($0.text("lieferant")) == normal(r.verkaeufer.name) }) { ansicht.meldung = "Die Rechnung \(r.nummer) von \(r.verkaeufer.name) ist schon erfasst."; return }
      e.setze("art", r.gutschrift ? "GUTSCHRIFT" : "RECHNUNG"); e.setze("lieferant", r.verkaeufer.name); e.setze("nummer", r.nummer); e.setzeDatum("datum", r.datum); e.setzeDatum("faelligAm", r.faellig); e.setze("iban", r.iban); e.felder["eRechnung"] = .bool(true)
      e.setze("notiz", r.posten.prefix(20).map(\.bez).filter { !$0.isEmpty }.joined(separator: "\n"))
      ansicht.oeffneBogen { EingangBogen(e, betraege: (r.netto, r.steuer), datei: (u.lastPathComponent, d)) }
    } catch { ansicht.meldung = "„\(u.lastPathComponent)“: \(error.localizedDescription)" }
  }
  private func detail(_ e: Datensatz) -> some View {
    Form {
      Section {
        LabeledContent("Lieferant", value: e.text("lieferant")); LabeledContent(e.art == "GUTSCHRIFT" ? "Gutschrift" : "Rechnung", value: e.nummer)
        LabeledContent("Status") { Marke(marke: stand.eingangMarke(e)) }
        LabeledContent("Datum", value: datumText(e.text("datum"))); if !e.text("faelligAm").isEmpty { LabeledContent("Fällig am", value: datumText(e.text("faelligAm"))) }
        LabeledContent("Kategorie", value: eingangKategorien.text(e.text("kategorie")))
        LabeledContent("Netto", value: geld(e.cent("nettoCent"))); LabeledContent("Umsatzsteuer", value: geld(e.cent("mwstCent"))); LabeledContent("Brutto") { Text(geld(stand.eingangBrutto(e))).bold() }
        if let s = stand.skonto(e), e.status != "BEZAHLT" { LabeledContent("Skonto \(zahlText(s.prozent)) % bis \(datumText(s.bis))", value: geld(s.cent)) }
        if !e.text("iban").isEmpty { LabeledContent("IBAN") { Text(e.text("iban")).textSelection(.enabled) } }
        if !e.text("notiz").isEmpty { LabeledContent("Notiz") { Text(e.text("notiz")).textSelection(.enabled) } }
      }.monospacedDigit()
      AnlagenTeil(id: e.id)
    }.formStyle(.grouped)
    .safeAreaInset(edge: .bottom) {
      HStack {
        Button("Löschen …", role: .destructive) { ansicht.frage("Rechnung löschen?", "Das gilt auf allen Geräten.", "Löschen") { for a in stand.anlagen(e.id) { stand.loescheAnlage(a) }; stand.entferne("eingangsrechnungen", e); ansicht.satz = nil } }
        Spacer(); Button("Bearbeiten …") { ansicht.oeffneBogen { EingangBogen(e) } }
        if e.status != "BEZAHLT" { Button("Als bezahlt markieren") { stand.eingangBezahlt(e) }.buttonStyle(.borderedProminent) }
      }.padding(12).background(.bar)
    }
  }
  /// Was als Nächstes zu überweisen ist – überwiesen wird in der Bank.
  private var vorschlag: some View {
    let l = stand.zahlungsvorschlag()
    return Form {
      Section("Zahlungsvorschlag") {
        if l.isEmpty { Text("Nichts zu bezahlen.").foregroundStyle(.secondary) }
        ForEach(l, id: \.rechnung.id) { r in
          LabeledContent { Text(geld(r.betrag)).monospacedDigit() } label: { Text(r.rechnung.text("lieferant") + " · " + r.rechnung.nummer); Text(r.skonto.map { "mit Skonto bis " + datumText($0.bis) } ?? "fällig " + datumText(r.rechnung.text("faelligAm"))) }
        }
        if !l.isEmpty { LabeledContent("Summe") { Text(geld(l.reduce(0) { $0 + $1.betrag })).bold().monospacedDigit() } }
      }
    }.formStyle(.grouped)
  }
}
struct EingangBogen: View {
  private let start: Datensatz, exakt: (netto: Int, mwst: Int)?, datei: (String, Data)?
  @State private var brutto: Double?
  @State private var prozent: Double
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  init(_ e: Datensatz, betraege: (Int, Int)? = nil, datei: (String, Data)? = nil) {
    start = e; self.datei = datei; let x = betraege ?? (e.zahl("nettoCent") == nil ? nil : (e.cent("nettoCent"), e.cent("mwstCent"))); exakt = x.map { ($0.0, $0.1) }
    _brutto = State(initialValue: x.map { Double($0.0 + $0.1) }); _prozent = State(initialValue: x.map { $0.0 == 0 ? 19 : (Double($0.1) / Double($0.0) * 100).rounded() } ?? 19)
  }
  var body: some View {
    SatzBogen(start.nummer.isEmpty ? "Eingangsrechnung" : "Eingangsrechnung \(start.nummer)", [Abschnitt("Rechnung", [Feld("art", "Art", .wahl([Option("RECHNUNG", "Rechnung"), Option("GUTSCHRIFT", "Gutschrift")])), Feld("lieferant", "Lieferant", pflicht: true), Feld("nummer", "Rechnungsnummer"), Feld("datum", "Datum", .datum, pflicht: true), Feld("faelligAm", "Fällig am", .datum),
      Feld("kategorie", "Kategorie", .wahl(eingangKategorien)), Feld("status", "Status", .wahl([Option("OFFEN", "Offen"), Option("BEZAHLT", "Bezahlt")])), Feld("bezahltAm", "Bezahlt am", .datum), Feld("iban", "IBAN"), Feld("notiz", "Notiz", .lang, hilfe: "„Skonto 2 % bis 10.01.2027“")])], start) { neu in
      let unveraendert = exakt.map { $0.netto + $0.mwst == Int(brutto ?? 0) && (Double($0.mwst) / Double(max(1, $0.netto)) * 100).rounded() == prozent } ?? false
      stand.speichereEingang(stand.speichereGeaendertes("eingangsrechnungen", vorher: start, neu), brutto: Int(brutto ?? 0), prozent: prozent, exakt: unveraendert ? exakt : nil)
      if let datei { do { try stand.legeAnlage(neu.id, name: datei.0, daten: datei.1) } catch { ansicht.meldung = error.localizedDescription } }
      ansicht.satz = neu.id
    } zusatz: { _ in
      Section("Betrag") {
        ZahlText(titel: "Brutto (€)", wert: $brutto, lesen: { geldLesen($0).map(Double.init) }, schreiben: { geldOhneSymbol(Int($0)) })
        Picker("Umsatzsteuer", selection: $prozent) { ForEach(Array(Set([19, 7, 0, prozent])).sorted(by: >), id: \.self) { Text(zahlText($0) + " %").tag($0) } }
      }
    }
  }
}

// MARK: Externe Rechnung und Rechnung aus Touren

struct ExterneRechnung: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  @State private var firma = ""
  @State private var gv = true
  @State private var nummer = ""
  @State private var datum = heute()
  @State private var faellig = ""
  @State private var netto: Double?
  @State private var mwst: Double? = 19
  @State private var bez = ""
  @State private var von = ""
  @State private var bis = ""
  @State private var bezahlt = false
  var body: some View {
    let doppelt = !nummer.isEmpty && stand.alle("belege").contains { normal($0.nummer) == normal(nummer) && $0.text("firmaId") == firma }
    Bogen(titel: "Externe Rechnung erfassen", knopf: "Erfassen", gesperrt: firma.isEmpty || nummer.trimmingCharacters(in: .whitespaces).isEmpty || (netto ?? 0) <= 0 || doppelt, breite: 540, ok: {
      let id = stand.externeRechnung(firma: firma, gutschriftverfahren: gv, nummer: nummer.trimmingCharacters(in: .whitespaces), datum: datum, faellig: faellig, netto: Int(netto ?? 0), mwst: mwst ?? 19, bezeichnung: bez, von: von, bis: bis, bezahlt: bezahlt)
      zu(); if let b = stand.beleg(id) { ansicht.zeigeBeleg(b) }
    }) {
      Text("Für Rechnungen, die nicht hier geschrieben wurden – sie zählen zum Umsatz.").foregroundStyle(.secondary)
      Picker("Firma", selection: $firma) { Text("Bitte wählen").tag(""); ForEach(stand.firmen) { Text(stand.firmaName($0.id)).tag($0.id) } }
      Picker("Art", selection: $gv) { Text("Gutschrift des Auftraggebers (Gutschriftverfahren)").tag(true); Text("Eigene Rechnung aus einem anderen Programm").tag(false) }
      TextField("Nummer", text: $nummer); if doppelt { Text("Diese Nummer gibt es bei der Firma schon.").foregroundStyle(Farbe.rot.farbe) }
      DatumFeld(titel: "Datum", wert: $datum); DatumFeld(titel: "Fällig am", wert: $faellig)
      ZahlText(titel: "Netto (€)", wert: $netto, lesen: { geldLesen($0).map(Double.init) }, schreiben: { geldOhneSymbol(Int($0)) })
      ZahlText(titel: "MwSt. %", wert: $mwst, lesen: mengeLesen, schreiben: zahlText)
      TextField("Bezeichnung", text: $bez, prompt: Text("z. B. Touren September")); DatumFeld(titel: "Leistung von", wert: $von); DatumFeld(titel: "Leistung bis", wert: $bis); Toggle("Schon bezahlt", isOn: $bezahlt)
    }.frame(maxHeight: 700)
  }
}
struct AusTouren: View {
  @State var firma = ""
  @State var von = plusMonat(heute().prefix(7) + "-01", -1)
  @State var bis = monatsEnde(plusMonat(heute().prefix(7) + "-01", -1))
  @State private var wie = Aufteilung.art
  @State private var preis: [String: String] = [:]
  @State private var ohne: Set<String> = []
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  var body: some View {
    let f = stand.firma(firma), alle = gruppen(f), l = alle.filter { !ohne.contains($0.id) }
    Bogen(titel: "Rechnung aus Touren", knopf: "Entwurf anlegen", gesperrt: l.isEmpty, breite: 680, ok: { if let f { let id = stand.rechnungAusTouren(f, von: von, bis: bis, l, wie); zu(); if let b = stand.beleg(id) { ansicht.zeigeBeleg(b) } } }) {
      Picker("Firma", selection: $firma) { Text("Bitte wählen").tag(""); ForEach(stand.firmen) { Text(stand.firmaName($0.id)).tag($0.id) } }
      TagWahl(titel: "Touren von", tag: $von); TagWahl(titel: "bis", tag: $bis)
      Picker("Positionen", selection: $wie) { ForEach(Aufteilung.allCases) { Text($0.rawValue).tag($0) } }
      Section("Gefahrene, noch nicht abgerechnete Touren") {
        if alle.isEmpty { Text(firma.isEmpty ? "Bitte eine Firma wählen." : "Keine offenen Touren im Zeitraum.").foregroundStyle(.secondary) }
        ForEach(alle) { g in
          let p = stand.position(g, wie)
          HStack {
            Toggle(isOn: Binding(get: { !ohne.contains(g.id) }, set: { if $0 { ohne.remove(g.id) } else { ohne.insert(g.id) } })) { Text(p.bez).lineLimit(2); Text("\(g.touren.count) Tour\(g.touren.count == 1 ? "" : "en")").font(.caption).foregroundStyle(.secondary) }.toggleStyle(.checkbox)
            Spacer()
            Picker("Preis", selection: Binding(get: { g.preisId }, set: { preis[g.id] = $0 })) { Text("später eintragen").tag(""); ForEach(stand.preiseZum(firma, bis)) { Text("\($0.text("bezeichnung")) · \(geld($0.cent("betragCent")))").tag($0.id) } }.labelsHidden().frame(width: 220)
            Text(geld(p.summe)).monospacedDigit().frame(width: 90, alignment: .trailing)
          }
        }
        if !l.isEmpty { LabeledContent("Summe netto") { Text(geld(l.reduce(0) { $0 + stand.position($1, wie).summe })).bold().monospacedDigit() } }
      }
    }.frame(maxHeight: 720).onChange(of: wie) { preis = [:]; ohne = [] }.onChange(of: firma) { preis = [:]; ohne = [] }
  }
  private func gruppen(_ f: Datensatz?) -> [TourGruppe] {
    guard let f else { return [] }
    return stand.tourGruppen(f, von: von, bis: bis, wie).map { g in var g = g; if let p = preis[g.id] { g.preisId = p }; return g }
  }
}

// MARK: Monatsabrechnung und Buchhaltung

struct AbrechnungAnsicht: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @State private var monat = String(plusMonat(heute().prefix(7) + "-01", -1).prefix(7))
  @State private var ohne: Set<String> = []
  var body: some View {
    let von = monat + "-01", bis = monatsEnde(monat), alle = stand.monatsabrechnung(von: von, bis: bis), l = alle.filter { !ohne.contains($0.firma.id) }
    Form {
      Section { HStack { MonatWahl(monat: $monat); Spacer() } }
      Section("Touren abrechnen") {
        Text("Je Auftraggeber ein Rechnungsentwurf aus den gefahrenen, noch nicht abgerechneten Touren.").foregroundStyle(.secondary)
        if alle.isEmpty { Text("Keine offenen Touren in diesem Monat.") }
        ForEach(alle, id: \.firma.id) { r in
          HStack {
            Toggle(isOn: Binding(get: { !ohne.contains(r.firma.id) }, set: { if $0 { ohne.remove(r.firma.id) } else { ohne.insert(r.firma.id) } })) {
              Text(stand.voll(r.firma)); Text("\(r.gruppen.reduce(0) { $0 + $1.touren.count }) Touren" + (r.ohnePreis > 0 ? " · \(r.ohnePreis) ohne Preis" : "")).foregroundStyle(r.ohnePreis > 0 ? Farbe.gelb.farbe : .secondary)
            }.toggleStyle(.checkbox)
            Spacer(); Text(geld(r.netto)).monospacedDigit(); Button("Einzeln …") { ansicht.oeffneBogen { AusTouren(firma: r.firma.id, von: von, bis: bis) } }
          }
        }
        if !l.isEmpty {
          LabeledContent("Summe netto") { Text(geld(l.reduce(0) { $0 + $1.netto })).bold().monospacedDigit() }
          Button("\(l.count) Entwürf\(l.count == 1 ? "" : "e") anlegen") { for r in l { stand.rechnungAusTouren(r.firma, von: von, bis: bis, r.gruppen, .art, monatlich: true) }; ansicht.bereich = .belege(.entwuerfe) }.buttonStyle(.borderedProminent)
        }
      }
      Section("Lagergeld") {
        let lager = stand.alle("lager").filter { stand.firma($0.text("firmaId")) != nil && stand.lagergeld($0, von, bis).cent > 0 }
        LabeledContent("Eingelagerte Ware mit Lagergeld", value: lager.isEmpty ? "nichts abzurechnen" : "\(lager.count) · \(geld(lager.reduce(0) { $0 + stand.lagergeld($1, von, bis).cent }))")
        if !lager.isEmpty { Button("Lagergeld abrechnen") { stand.rechneLagergeldAb(monat); ansicht.bereich = .belege(.entwuerfe) } }
      }
      Section("Buchhaltung") {
        Text("Alle Rechnungen und Gutschriften des Monats als Tabelle für Steuerbüro oder Buchhaltungsprogramm.").foregroundStyle(.secondary)
        Button("Buchhaltungs-CSV sichern …") { ansicht.sichereCsv("Buchhaltung_\(monat)", stand.buchhaltungCsv(von: von, bis: bis)) }
        Button("Paket für das Steuerbüro (ZIP) …") { Task { let p = await stand.steuerberaterPaket(von: von, bis: bis); ansicht.sichere("Steuerberater_\(monat).zip", .zip) { p.daten }; if p.fehlt > 0 { ansicht.meldung = "\(p.fehlt) Belegdateien konnten nicht geladen werden und fehlen im Paket." } } }.help("Ausgangsbuch, Eingangsrechnungen und Tankbelege mit allen Belegdateien")
      }
    }.formStyle(.grouped).navigationTitle("Abrechnung").onChange(of: monat) { ohne = [] }
  }
}

// MARK: Tankbelege

/// Text eines Fotos oder PDFs erkennen – auf diesem Mac, nichts geht ins Netz.
func erkenneText(_ daten: Data) async throws -> String {
  try await Task.detached {
    let bilder: [CGImage]
    if let pdf = CGDataProvider(data: daten as CFData).flatMap(CGPDFDocument.init) {
      bilder = (1...max(1, min(5, pdf.numberOfPages))).compactMap { n in
        guard let s = pdf.page(at: n) else { return nil }; let r = s.getBoxRect(.mediaBox), z = min(3, 4000 / max(r.width, r.height, 1))
        guard let c = CGContext(data: nil, width: Int(r.width * z), height: Int(r.height * z), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.setFillColor(.white); c.fill(CGRect(x: 0, y: 0, width: r.width * z, height: r.height * z)); c.scaleBy(x: z, y: z); c.translateBy(x: -r.minX, y: -r.minY); c.drawPDFPage(s); return c.makeImage()
      }
    } else { bilder = CGImageSourceCreateWithData(daten as CFData, nil).flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 4000] as CFDictionary) }.map { [$0] } ?? [] }
    guard !bilder.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
    return try bilder.map { b in
      let a = VNRecognizeTextRequest(); a.recognitionLevel = .accurate; a.recognitionLanguages = ["de-DE"]; a.usesLanguageCorrection = false
      try VNImageRequestHandler(cgImage: b).perform([a])
      // Texte auf gleicher Höhe gehören zu einer Zeile („SUMME        71,23“)
      let l = (a.results ?? []).compactMap { r in r.topCandidates(1).first.map { (r.boundingBox, $0.string) } }.sorted { $0.0.midY > $1.0.midY }
      var zeilen: [[(CGRect, String)]] = []
      for x in l { if let y = zeilen.last?.first, abs(y.0.midY - x.0.midY) < max(y.0.height, x.0.height) * 0.5 { zeilen[zeilen.count - 1].append(x) } else { zeilen.append([x]) } }
      return zeilen.map { $0.sorted { $0.0.minX < $1.0.minX }.map(\.1).joined(separator: " ") }.joined(separator: "\n")
    }.joined(separator: "\n")
  }.value
}
struct TankAnsicht: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  struct Eintrag: Identifiable { let id = UUID(); var b: Tankbeleg; var datei: (name: String, daten: Data)? }
  @State private var l: [Eintrag] = [Eintrag(b: Tankbeleg(datum: heute()))]
  @State private var liest = 0
  @State private var geprueft = false
  var body: some View {
    let voll = l.filter { !$0.b.leer || $0.datei != nil }, summe = voll.reduce(0) { $0 + (geldLesen($1.b.betrag) ?? 0) }
    VStack(alignment: .leading, spacing: 12) {
      Text("Fotos oder PDFs hierher ziehen oder von Hand eintragen. Mit Kennzeichen kommt der Beleg in die Fahrzeugakte, ohne Kennzeichen zu den Ausgaben.").foregroundStyle(.secondary)
      ScrollView([.vertical, .horizontal]) {
        Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 8) {
          GridRow { ForEach(["Datum", "Kennzeichen", "Liter", "Betrag €", "km-Stand", "Tankstelle", "Beleg-Nr.", "Datei", ""], id: \.self) { Text($0).font(.caption).foregroundStyle(.secondary) } }
          ForEach($l) { $e in
            let f = geprueft && (!e.b.leer || e.datei != nil) ? stand.tankFehler(e.b) : []
            GridRow {
              TagWahl(titel: "Datum", tag: $e.b.datum).labelsHidden()
              feld("Kennzeichen", $e.b.kennzeichen, 110, f.contains("kennzeichen"), e.b.unsicher.contains("kennzeichen")); feld("Liter", $e.b.liter, 70, f.contains("liter"), e.b.unsicher.contains("liter")); feld("Betrag", $e.b.betrag, 80, f.contains("betrag"), e.b.unsicher.contains("betrag"))
              feld("km-Stand", $e.b.km, 90, f.contains("km"), e.b.unsicher.contains("km")); feld("Tankstelle", $e.b.ort, 150, false, false); feld("Beleg-Nr.", $e.b.nummer, 100, false, false)
              Text(e.datei?.name ?? "").font(.caption).lineLimit(1).frame(maxWidth: 140, alignment: .leading)
              Button { l.removeAll { $0.id == e.id } } label: { Label("Zeile entfernen", systemImage: "minus.circle").labelStyle(.iconOnly) }.buttonStyle(.borderless)
            }
          }
        }.padding(2)
      }
      HStack {
        Button("Zeile hinzufügen", systemImage: "plus") { l.append(Eintrag(b: Tankbeleg(datum: l.last?.b.datum ?? heute()))) }
        Button("Belege einlesen …", systemImage: "doc.viewfinder") { lies(waehleDateien([.image, .pdf])) }
        Button("Scannen …", systemImage: "scanner") { ansicht.oeffneBogen { ScannerBogen(fertig: lies) } }
        if liest > 0 { ProgressView().controlSize(.small); Text("Lese \(liest) Beleg\(liest == 1 ? "" : "e") …").foregroundStyle(.secondary) }
        Spacer(); Text("\(voll.count) Belege · \(geld(summe))").monospacedDigit(); Button("Alle sichern") { sichere() }.buttonStyle(.borderedProminent).disabled(voll.isEmpty || liest > 0)
      }
      Text("Orange = vom Foto gelesen, bitte prüfen. Rot = fehlt oder passt nicht.").font(.caption).foregroundStyle(.secondary)
    }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).navigationTitle("Tankbelege")
    .dropDestination(for: URL.self) { u, _ in lies(u); return !u.isEmpty }
  }
  private func feld(_ t: String, _ w: Binding<String>, _ b: Double, _ falsch: Bool, _ unsicher: Bool) -> some View {
    TextField(t, text: w).labelsHidden().textFieldStyle(.roundedBorder).frame(width: b).overlay(RoundedRectangle(cornerRadius: 5).stroke(falsch ? .red : unsicher ? .orange : .clear, lineWidth: 1.5)).help(falsch ? "Bitte prüfen: fehlt oder passt nicht" : unsicher ? "Vom Beleg gelesen – bitte prüfen" : "")
  }
  private func lies(_ urls: [URL]) {
    for u in urls {
      guard let d = try? Data(contentsOf: u) else { ansicht.meldung = "„\(u.lastPathComponent)“ lässt sich nicht lesen"; continue }
      liest += 1
      Task {
        var b = Tankbeleg(datum: heute())
        do { b = stand.tankbelegLesen(try await erkenneText(d)); if b.datum.isEmpty { b.datum = heute(); b.unsicher.insert("datum") } } catch { ansicht.meldung = "„\(u.lastPathComponent)“ wurde nicht erkannt. Bitte von Hand eintragen." }
        l.removeAll { $0.b.leer && $0.datei == nil }; l.append(Eintrag(b: b, datei: (u.lastPathComponent, d))); liest -= 1
      }
    }
  }
  private func sichere() {
    geprueft = true; let voll = l.filter { !$0.b.leer || $0.datei != nil }
    let falsch = voll.filter { !stand.tankFehler($0.b).isEmpty }.count; guard falsch == 0 else { ansicht.meldung = "\(falsch) Beleg\(falsch == 1 ? " ist" : "e sind") noch nicht vollständig (rot markiert)."; return }
    for e in voll {
      let zu = stand.speichereTankbeleg(e.b, mitScan: e.datei != nil)
      if let d = e.datei { do { try stand.legeAnlage(zu, name: d.name, daten: d.daten, vorspann: "Tankbeleg \(datumText(e.b.datum)) – ") } catch { ansicht.meldung = error.localizedDescription } }
    }
    l = [Eintrag(b: Tankbeleg(datum: heute()))]; geprueft = false; if ansicht.meldung == nil { ansicht.meldung = "\(voll.count) Tankbeleg\(voll.count == 1 ? "" : "e") gesichert" }
  }
}
