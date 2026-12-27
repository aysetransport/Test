import AyseKern
import SwiftUI
import UniformTypeIdentifiers

// Bankabgleich, Dauerrechnungen, Kalkulator, Verzugszinsen, Gutschriftprüfung, Versandprüfung und Briefe

/// Menü „Werkzeuge“ über den Beleglisten.
struct FinanzMenue: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let dauer = stand.dauerFaellig().count, ungesendet = stand.ohneVersandnachweis().count
    Menu {
      Button("Kontoauszug abgleichen (CSV) …") {
        guard let u = waehleDateien([.commaSeparatedText, .plainText], mehrere: false).first else { return }
        do { let l = bankUmsaetze(textDatei(try Data(contentsOf: u))); if l.isEmpty { ansicht.meldung = "In der Datei wurden keine Umsätze erkannt (Spalten Datum und Betrag nötig)." } else { ansicht.oeffneBogen { BankBogen(anzahl: l.count, l: stand.bankZuordnen(l)) } } } catch { ansicht.meldung = error.localizedDescription }
      }
      Button("Fällige Dauerrechnungen anlegen (\(dauer))") { let n = stand.dauerErzeugen(); ansicht.bereich = .belege(.entwuerfe); ansicht.meldung = "\(n) Entwürfe angelegt. Bitte prüfen und senden." }.disabled(dauer == 0)
      Button("Nur gedruckte Belege prüfen (\(ungesendet)) …") { ansicht.oeffneBogen { VersandPruefen(l: stand.ohneVersandnachweis()) } }.disabled(ungesendet == 0)
      Button("Preiskalkulator …") { ansicht.oeffneBogen { KalkulatorBogen(k: stand.neueKalkulation()) } }
      Button("Brief schreiben …") { ansicht.oeffneBogen { BriefBogen() } }
      Divider(); Button("Alle Belege als CSV …") { ansicht.sichereCsv("Belege_\(heute())", stand.belegeCsv()) }
    } label: { Label("Werkzeuge", systemImage: "wrench.and.screwdriver") }
  }
}
struct BankBogen: View {
  let anzahl: Int, l: [Bankzeile]
  @State private var wahl: Set<UUID>
  @Environment(Stand.self) private var stand
  @Environment(\.dismiss) private var zu
  init(anzahl: Int, l: [Bankzeile]) { self.anzahl = anzahl; self.l = l; _wahl = State(initialValue: Set(l.filter(\.sicher).map(\.id))) }
  var body: some View {
    Bogen(titel: "Kontoauszug abgleichen", knopf: "Zahlungen übernehmen", gesperrt: wahl.isEmpty, breite: 640, ok: { stand.uebernimm(bank: l.filter { wahl.contains($0.id) }); zu() }) {
      Text("\(anzahl) Umsätze gelesen, \(l.count) passen zu offenen Rechnungen. Bitte Haken prüfen.").foregroundStyle(.secondary)
      ForEach(l) { x in
        Toggle(isOn: Binding(get: { wahl.contains(x.id) }, set: { if $0 { wahl.insert(x.id) } else { wahl.remove(x.id) } })) {
          Zeile(titel: "\(datumText(x.umsatz.datum)) → \(x.eigene ? stand.firmaName(x.ziel.text("firmaId")) : x.ziel.text("lieferant")) \(x.ziel.nummer)", rechts: geld(x.umsatz.cent), unten: x.umsatz.text, marke: x.sicher ? nil : ("nur Betrag gleich", .gelb))
        }.toggleStyle(.checkbox)
      }
    }.frame(maxHeight: 700)
  }
}
struct VersandPruefen: View {
  let l: [Datensatz]
  @State private var zurueck: Set<String>
  @Environment(Stand.self) private var stand
  @Environment(\.dismiss) private var zu
  init(l: [Datensatz]) { self.l = l; _zurueck = State(initialValue: Set(l.map(\.id))) }
  var body: some View {
    Bogen(titel: "Nur gedruckt, nicht versendet", knopf: "Übernehmen", breite: 560, ok: {
      for b in l.compactMap({ stand.beleg($0.id) }) { if zurueck.contains(b.id) { stand.setzeStatus(b, "ENTWURF") } else { stand.versendet(b, wie: "ohne E-Mail, z. B. per Post") } }; zu()
    }) {
      Text("Angehakte Belege werden wieder Entwurf. Haken weg bei allem, was wirklich herausging, zum Beispiel per Post.").foregroundStyle(.secondary)
      ForEach(l) { b in Toggle(isOn: Binding(get: { zurueck.contains(b.id) }, set: { if $0 { zurueck.insert(b.id) } else { zurueck.remove(b.id) } })) { Zeile(titel: b.nummer, rechts: geld(b.summen.brutto), unten: stand.firmaName(b.text("firmaId"))) }.toggleStyle(.checkbox) }
    }.frame(maxHeight: 700)
  }
}
struct KalkulatorBogen: View {
  @State var k: Kalkulation
  @State private var firma = ""
  @State private var leistung = "Montage-Tour"
  @State private var anzahl = 1.0
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  var body: some View {
    Bogen(titel: "Preiskalkulator", knopf: "Als Angebot anlegen", gesperrt: firma.isEmpty, breite: 520, ok: { let id = stand.angebot(k, firma: firma, leistung: leistung, anzahl: Int(anzahl)); zu(); if let b = stand.beleg(id) { ansicht.zeigeBeleg(b) } }) {
      Section {
        LabeledContent("Preis je Einsatz (netto)") { Text(geld(k.preis)).bold().monospacedDigit() }
        LabeledContent("Selbstkosten", value: "\(geld(k.kosten + k.gemeinkosten)) · Personal \(geld(k.personal)) · Fahrt \(geld(k.fahrt))")
      }
      Section {
        menge("Stunden je Einsatz", $k.stunden); menge("Personen", $k.personen); menge("km je Einsatz", $k.km); euro("€ je km", $k.kmSatz); euro("Lohnkosten je Stunde (€)", $k.lohn); euro("Fahrzeug je Einsatz (€)", $k.fahrzeug); euro("Maut / Sonstiges (€)", $k.maut); menge("Gewinnaufschlag (%)", $k.marge)
      }
      Section("Angebot") { Picker("Firma", selection: $firma) { Text("nur rechnen").tag(""); ForEach(stand.firmen) { Text(stand.firmaName($0.id)).tag($0.id) } }; TextField("Leistung", text: $leistung); menge("Anzahl Einsätze", $anzahl) }
    }.frame(maxHeight: 720)
  }
  private func menge(_ t: String, _ w: Binding<Double>) -> some View { ZahlFeld(titel: t, wert: w, lesen: mengeLesen, schreiben: { zahlText($0).replacingOccurrences(of: ".", with: ",") }) }
  private func euro(_ t: String, _ w: Binding<Int>) -> some View { ZahlFeld(titel: t, wert: Binding(get: { Double(w.wrappedValue) }, set: { w.wrappedValue = Int($0) }), lesen: { geldLesen($0).map(Double.init) }, schreiben: { geldOhneSymbol(Int($0)) }) }
}
struct ZinsenBogen: View {
  let b: Datensatz
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  var body: some View {
    let z = stand.verzugszinsen(b)
    Bogen(titel: "Verzugszinsen \(b.nummer)", knopf: "Als Rechnung (Entwurf)", breite: 520, ok: { let id = stand.zinsrechnung(b); zu(); if let r = stand.beleg(id) { ansicht.zeigeBeleg(r) } }) {
      LabeledContent("Offen", value: geld(stand.offen(b))); LabeledContent("Verzug seit", value: "\(datumText(b.text("faelligAm"))) (\(z.tage) Tage)"); LabeledContent("Zinssatz", value: "\(dezimal(z.satz, 2)) % im Jahr")
      LabeledContent("Zinsen bis heute", value: geld(z.zinsen)); LabeledContent("Pauschale (§ 288 Abs. 5 BGB)", value: geld(z.pauschale))
      Text("Gilt für Geschäftskunden. Bitte den Basiszins prüfen. Keine Rechtsberatung.").font(.caption).foregroundStyle(.secondary)
    }
  }
}
struct GutschriftPruefen: View {
  let b: Datensatz
  @State private var text = ""
  @Environment(Stand.self) private var stand
  @Environment(\.dismiss) private var zu
  var body: some View {
    let r = stand.pruefeGutschrift(b, text), netto = b.summen.netto
    Bogen(titel: "Gutschrift \(b.nummer) prüfen", knopf: "Fertig", breite: 680, ok: { zu() }) {
      TextField("Positionen", text: $text, prompt: Text("Zeilen aus der PDF einfügen, z. B. 03.11.2026 Tour 12 145,00"), axis: .vertical).lineLimit(3...8)
      LabeledContent("\(r.zeilen.count) Touren vom \(datumText(r.von)) bis \(datumText(r.bis))", value: "Preisliste \(geld(r.soll)) · Gutschrift \(geld(netto))"); if r.soll > 0 { LabeledContent("Differenz", value: geld(netto - r.soll)) }
      ForEach(r.zeilen) { z in
        Zeile(titel: zeile([datumText(z.tour.text("datum")), stand.tourText(z.tour)]), rechts: z.ist.map(geld) ?? "–", unten: "Preisliste " + (z.soll.map(geld) ?? "–"), marke: text.isEmpty ? nil : z.ist == nil ? ("fehlt", .rot) : (z.soll ?? 0) > z.ist! + 100 ? ("zu niedrig", .gelb) : ("ok", .gruen))
      }
      if !r.uebrig.isEmpty { Section("Ohne passende Tour") { ForEach(r.uebrig, id: \.self) { Text($0).font(.callout) } } }
    }.frame(maxHeight: 700)
  }
}
/// Vorlage und Empfänger wählen; danach öffnet sich der fertige Text zum Prüfen, Drucken oder Senden.
struct BriefBogen: View {
  @State var vorlage = "FREI"
  @State var an = BriefAn.frei
  var abwesenheit: Datensatz?
  var eintrag: Datensatz?
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    Bogen(titel: "Brief", knopf: "Weiter …", breite: 520, ok: { let an = an, s = stand.brief(vorlage, an: an, abwesenheit: abwesenheit, eintrag: eintrag), nur = vorlage == "KUENDIGUNG", empfang = ["KUENDIGUNG", "ABMAHNUNG"].contains(vorlage) ? stand.anschrift(an).first ?? "" : ""; ansicht.oeffneBogen { SchreibenBogen(s: s, anschrift: stand.anschrift(an), empfang: empfang, nurBrief: nur, vermerke: { s, _ in stand.vermerkeBrief(s, an: an) }) } }) {
      Picker("Vorlage", selection: $vorlage) { ForEach(stand.briefVorlagen) { Text($0.titel).tag($0.id) } }
      Picker("An", selection: $an) { Text("frei eintragen").tag(BriefAn.frei); Section("Firmen") { ForEach(stand.firmen) { Text(stand.firmaName($0.id)).tag(BriefAn.firma($0.id)) } }; Section("Personal") { ForEach(stand.personal) { Text($0.text("name")).tag(BriefAn.person($0.id)) } } }
      if let h = briefHinweise[vorlage] { Label(h, systemImage: "exclamationmark.triangle").foregroundStyle(Farbe.gelb.farbe).font(.callout) }
    }
  }
}
