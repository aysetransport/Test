import AyseKern
import SwiftUI
import UniformTypeIdentifiers

// Belege der Fahrer übernehmen, mehrere Eingangsrechnungen auf einmal einlesen, Geldvorschau

/// Von Fahrern an der Tour eingereichte Belege prüfen und verbuchen. Das Foto bleibt an der Tour.
struct EingereichteBogen: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @State private var laedt = ""
  var body: some View {
    let l = stand.eingereichteBelege()
    Einblick(titel: "Belege der Fahrer") {
      if l.isEmpty { Text("Alle Belege sind bearbeitet.").foregroundStyle(.secondary) }
      ForEach(l) { a in
        VStack(alignment: .leading, spacing: 6) {
          Zeile(titel: a.text("anzeigename").replacingOccurrences(of: "Beleg eingereicht · ", with: ""), rechts: zeitText(a.text("hinzugefuegtAm")), unten: stand.satz("touren", a.text("fallId")).map(stand.tourText) ?? "")
          HStack {
            Button("Ansehen") { hole(a) { ansicht.oeffne(a.text("anzeigename"), $0) } }
            Button("Als Tankbeleg …") { hole(a) { d in Task { let t = (try? await erkenneText(d)) ?? ""; tanken(a, t) } } }
            Button("Als Eingangsrechnung …") { hole(a) { d in Task { let t = (try? await erkenneText(d)) ?? ""; rechnung(a, t) } } }
            if laedt == a.id { ProgressView().controlSize(.small) }
            Spacer(); Button("Verwerfen …", role: .destructive) { ansicht.frage("Beleg verwerfen?", "Das Foto wird an der Tour auf allen Geräten gelöscht.", "Verwerfen") { stand.loescheAnlage(a) } }
          }
        }.padding(.vertical, 3)
      }
    }
  }
  private func hole(_ a: Datensatz, _ dann: @escaping (Data) -> Void) { laedt = a.id; Task { do { dann(try await stand.ladeAnlage(a)) } catch { ansicht.meldung = error.localizedDescription }; laedt = "" } }
  private func tanken(_ a: Datensatz, _ text: String) {
    var b = stand.tankbelegLesen(text); let t = stand.satz("touren", a.text("fallId")); if b.datum.isEmpty { b.datum = t?.text("datum") ?? heute() }; if b.kennzeichen.isEmpty { b.kennzeichen = t?.text("kennzeichen") ?? "" }
    ansicht.oeffneBogen { TankbelegBogen(b: b, vermerk: "Beleg " + a.id) }
  }
  private func rechnung(_ a: Datensatz, _ text: String) {
    let r = stand.eingangLesen(text); var e = eingangsentwurf(r); e.setze("notiz", "Vom Fahrer eingereicht (Foto an der Tour) · Beleg \(a.id)")
    let brutto = r.brutto ?? 0, netto = rundeCent(Double(brutto) / (1 + r.prozent / 100)); ansicht.oeffneBogen { EingangBogen(e, betraege: (netto, brutto - netto)) }
  }
}
func eingangsentwurf(_ r: Eingangslesung) -> Datensatz {
  var e = Datensatz(["id": .text(kennung()), "art": .text("RECHNUNG"), "status": .text("OFFEN"), "lieferant": .text(r.lieferant), "nummer": .text(r.nummer), "iban": .text(r.iban), "kategorie": .text(r.kategorie)]); e.setzeDatum("datum", r.datum.isEmpty ? heute() : r.datum); e.setzeDatum("faelligAm", r.faellig); return e
}
struct TankbelegBogen: View {
  @State var b: Tankbeleg; let vermerk: String
  @Environment(Stand.self) private var stand
  @Environment(\.dismiss) private var zu
  var body: some View {
    let f = stand.tankFehler(b)
    Bogen(titel: "Tankbeleg", knopf: "Sichern", gesperrt: !f.isEmpty, ok: { stand.speichereTankbeleg(b, vermerk: vermerk); zu() }) {
      TagWahl(titel: "Datum", tag: $b.datum); TextField("Kennzeichen", text: $b.kennzeichen); TextField("Liter", text: $b.liter); TextField("Betrag (€)", text: $b.betrag); TextField("km-Stand", text: $b.km); TextField("Tankstelle", text: $b.ort); TextField("Beleg-Nr.", text: $b.nummer)
      Text(f.isEmpty ? "Vom Foto gelesen – bitte mit dem Beleg vergleichen." : "Bitte prüfen: " + f.sorted().map { $0 == "km" ? "km-Stand" : $0.capitalized }.joined(separator: ", ")).font(.callout).foregroundStyle(f.isEmpty ? .secondary : Farbe.rot.farbe)
    }
  }
}

/// Mehrere gescannte Rechnungen auf einmal: gelesen wird auf diesem Mac, gebucht erst nach dem Prüfen.
struct EingangStapel: View {
  struct Eintrag: Identifiable { let id = UUID(); var e: Datensatz; var brutto: Double?; var prozent: Double; var dateien: [(name: String, daten: Data)]; var nehmen = true }
  let urls: [URL]
  @State var l: [Eintrag] = []
  @State private var liest = true
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  var body: some View {
    let wahl = l.filter(\.nehmen), fehlt = wahl.contains { $0.e.text("lieferant").trimmingCharacters(in: .whitespaces).isEmpty || ($0.brutto ?? 0) <= 0 }
    Bogen(titel: "Eingangsrechnungen einlesen", knopf: "\(wahl.count) sichern", gesperrt: liest || wahl.isEmpty || fehlt, breite: 700, ok: sichere) {
      Text("Seiten ohne Nummer und Betrag hängen an der Rechnung davor. Schon erfasste sind abgewählt.").foregroundStyle(.secondary)
      if liest { HStack { ProgressView().controlSize(.small); Text("Lese \(urls.count) Datei\(urls.count == 1 ? "" : "en") …") } }
      ForEach($l) { $x in
        Section(x.dateien.map(\.name).joined(separator: ", ")) {
          Toggle(stand.eingangDoppelt(x.e.nummer, x.e.text("lieferant"), Int(x.brutto ?? 0)) ? "Übernehmen (ist schon erfasst)" : "Übernehmen", isOn: $x.nehmen)
          if x.nehmen {
            ForEach([Feld("lieferant", "Lieferant", pflicht: true), Feld("nummer", "Nummer"), Feld("datum", "Datum", .datum), Feld("faelligAm", "Fällig am", .datum), Feld("kategorie", "Kategorie", .wahl(eingangKategorien))]) { FeldEingabe(feld: $0, d: $x.e) }
            ZahlText(titel: "Brutto (€) *", wert: $x.brutto, lesen: { geldLesen($0).map(Double.init) }, schreiben: { geldOhneSymbol(Int($0)) }); ZahlText(titel: "MwSt. %", wert: Binding(get: { x.prozent }, set: { x.prozent = $0 ?? 0 }), lesen: mengeLesen, schreiben: zahlText)
          }
        }
      }
    }.frame(maxHeight: 720).task { await lies() }
  }
  private func lies() async {
    for u in urls {
      guard let d = try? Data(contentsOf: u) else { ansicht.meldung = "„\(u.lastPathComponent)“ lässt sich nicht lesen"; continue }
      let r = stand.eingangLesen((try? await erkenneText(d)) ?? "")
      if r.nummer.isEmpty, r.brutto == nil, !l.isEmpty { l[l.count - 1].dateien.append((u.lastPathComponent, d)); continue }
      var x = Eintrag(e: eingangsentwurf(r), brutto: r.brutto.map(Double.init), prozent: r.prozent, dateien: [(u.lastPathComponent, d)]); x.e.setze("notiz", "Gescannt")
      x.nehmen = !stand.eingangDoppelt(r.nummer, r.lieferant, r.brutto ?? 0) && !l.contains { !r.nummer.isEmpty && normal($0.e.nummer) == normal(r.nummer) && normal($0.e.text("lieferant")) == normal(r.lieferant) }; l.append(x)
    }
    liest = false
  }
  private func sichere() {
    for x in l where x.nehmen {
      stand.speichereEingang(x.e, brutto: Int(x.brutto ?? 0), prozent: x.prozent)
      for d in x.dateien { do { try stand.legeAnlage(x.e.id, name: d.name, daten: d.daten) } catch { ansicht.meldung = error.localizedDescription } }
    }
    zu()
  }
}

/// Geld in den nächsten 8 Wochen, Umsatz je Firma und Ausgaben je Lieferant.
struct GeldUebersicht: View {
  let jahr: String
  @Environment(Stand.self) private var stand
  var body: some View {
    let w = stand.liquiditaet(), firmen = stand.umsatzJeFirma(jahr), liefer = stand.lieferanten(), summe = firmen.reduce(0) { $0 + $1.cent }
    Section("Geld in den nächsten 8 Wochen (Schätzung)") {
      TextTabelle(kopf: ["Woche ab", "Eingang", "Ausgang", "Verlauf"], zeilen: w.map { [datumText($0.von), geld($0.ein), geld($0.aus), geld($0.stand)] })
      if let x = w.first(where: { $0.stand < 0 }) { Label("Ab der Woche vom \(datumText(x.von)) gehen mehr Zahlungen raus als rein.", systemImage: "exclamationmark.triangle").foregroundStyle(Farbe.gelb.farbe) }
      Text("Annahmen: Offene Rechnungen werden am Fälligkeitstag bezahlt, überfällige in der ersten Woche. Löhne sind der Schnitt der letzten Monate. Der heutige Kontostand ist nicht enthalten.").font(.caption).foregroundStyle(.secondary)
    }
    Section("Umsatz je Firma \(jahr) (netto)") {
      if firmen.isEmpty { Text("Kein Umsatz im Jahr.").foregroundStyle(.secondary) }
      ForEach(firmen.prefix(15), id: \.firma) { f in LabeledContent(stand.firmaName(f.firma)) { Text(geld(f.cent) + (summe > 0 ? " · \(dezimal(Double(f.cent) / Double(summe) * 100, 0)) %" : "")).monospacedDigit() } }
    }
    if !liefer.isEmpty { Section("Ausgaben je Lieferant, 12 Monate (netto)") { ForEach(liefer.prefix(10), id: \.name) { l in LabeledContent(l.name) { Text(geld(l.cent)).monospacedDigit() } } } }
  }
}
