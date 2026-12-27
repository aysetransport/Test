import AyseKern
import SwiftUI

struct FuhrparkAnsicht: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @State private var alle = false
  var body: some View {
    @Bindable var ansicht = ansicht
    let l = stand.fahrzeuge.filter { z in (alle || z.status != "STILLGELEGT") && (ansicht.suche.isEmpty || ["kennzeichen", "bezeichnung", "fahrer", "marke", "fin", "aliase"].contains { z.text($0).localizedCaseInsensitiveContains(ansicht.suche) }) }
    Geteilt {
      List(selection: $ansicht.satz) {
        Picker("Anzeigen", selection: $alle) { Text("Aktuell").tag(false); Text("Alle").tag(true) }.pickerStyle(.segmented).labelsHidden().selectionDisabled()
        ForEach(l) { z in
          let f = stand.fristen(z).filter { $0.tage <= fristVorlauf }.min { $0.datum < $1.datum }
          VStack(alignment: .leading, spacing: 3) {
            Zeile(titel: z.text("kennzeichen"), rechts: z.zahl("kmStand") == nil ? "" : mitEinheit(z.cent("kmStand"), "km"), unten: zeile([z.text("bezeichnung"), z.text("marke"), z.text("fahrer")]), marke: (fahrzeugStatus.wort(z.status).l, fahrzeugStatus.wort(z.status).farbe))
            if let f { Text("\(f.titel) \(f.text)").font(.caption).modifier(Ampel(farbe: f.farbe)) } else if stand.wartungFaellig(z) { Text("Wartung nach km fällig").font(.caption).modifier(Ampel(farbe: .gelb)) }
          }.tag(z.id)
        }
      }.overlay { if l.isEmpty { Leer(titel: "Keine Fahrzeuge", bild: "truck.box").allowsHitTesting(false) } }
    } rechts: { if let z = ansicht.satz.flatMap({ stand.satz("fahrzeuge", $0) }) { FahrzeugDetail(z: z).id(z.id) } else { Leer(titel: "Kein Fahrzeug ausgewählt", bild: "truck.box") } }
    .seitenkopf("Fuhrpark", suche: $ansicht.suche, hilfe: "Kennzeichen, Marke, Fahrer", haupt: ("Fahrzeug", { ansicht.oeffneBogen { FahrzeugBogen(z: Datensatz(["id": .text(kennung()), "status": .text("AKTIV"), "art": .text("TRANSPORTER")])) } })) {
      Button("Tankbelege", systemImage: "fuelpump") { ansicht.bereich = .tanken }
      Menu {
        Button("Bußgeld-Anhörung beantworten …") { ansicht.oeffneBogen { BussgeldBogen(kz: ansicht.satz.flatMap { stand.satz("fahrzeuge", $0) }?.text("kennzeichen") ?? "") } }
        Button("Fahrzeuge als CSV …") { ansicht.sichereCsv("Fahrzeuge_\(heute())", stand.fahrzeugeCsv()) }; Button("Fahrzeugakten als CSV …") { ansicht.sichereCsv("Fahrzeugakten_\(heute())", stand.fahrzeugakteCsv()) }
        Button("Fuhrpark-Datei (JSON) einlesen …") { importiere() }
        let d = stand.doppelteFahrzeuge()
        if !d.isEmpty { Menu("Mögliche Doppelte (\(d.count))") { ForEach(d.indices, id: \.self) { i in Button("\(d[i].1.text("kennzeichen")) in \(d[i].0.text("kennzeichen")) überführen …") { fuehreZusammen(d[i].1, d[i].0) } } } }
      } label: { Label("Weitere Aktionen", systemImage: "ellipsis.circle") }
    }
  }
  private func importiere() {
    guard let u = waehleDateien([.json], mehrere: false).first else { return }
    do { let r = try stand.importiereFuhrpark(try Data(contentsOf: u)); ansicht.meldung = "\(r.neu) Fahrzeuge neu, \(r.ergaenzt) ergänzt, \(r.dokumente) Dokumente übernommen." } catch { ansicht.meldung = error.localizedDescription }
  }
  private func fuehreZusammen(_ weg: Datensatz, _ ziel: Datensatz) {
    ansicht.frage("„\(weg.text("kennzeichen"))“ in „\(ziel.text("kennzeichen"))“ überführen?", "Touren, Fahrzeugakte und Dokumente ziehen um, der doppelte Eintrag wird gelöscht. Das lässt sich nicht zurücknehmen.", "Zusammenführen") {
      Task { // Dokumente erst laden: nur vorhandene Dateien lassen sich umhängen
        do { for a in stand.anlagen(weg.id) { _ = try await stand.ladeAnlage(a) }; if let w = stand.satz("fahrzeuge", weg.id), let z = stand.satz("fahrzeuge", ziel.id) { stand.fuehreZusammen(fahrzeug: w, in: z); ansicht.satz = z.id } }
        catch { ansicht.meldung = "Nicht zusammengeführt, weil ein Dokument fehlt: " + error.localizedDescription }
      }
    }
  }
}
struct FahrzeugBogen: View {
  let z: Datensatz
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    SatzBogen(z.text("kennzeichen").isEmpty ? "Neues Fahrzeug" : z.text("kennzeichen"), fahrzeugFelder, z) { n in
      if let d = stand.fahrzeug(kz: n.text("kennzeichen")), d.id != z.id { ansicht.meldung = "Das Kennzeichen \(d.text("kennzeichen")) gibt es schon."; return }
      stand.speichereFahrzeug(stand.speichereGeaendertes("fahrzeuge", vorher: z, n)); ansicht.zeige(.fuhrpark, z.id)
    }
  }
}
private struct FahrzeugDetail: View {
  let z: Datensatz
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @State private var art = ""
  var body: some View {
    let k = stand.kosten(z), akte = stand.eintraege(z), auffaellig = stand.auffaelligeTankungen(z), touren = stand.touren(fahrzeug: z).sorted { $0.text("datum") > $1.text("datum") }, schaeden = stand.schaeden(fahrzeug: z), l = akte.filter { art.isEmpty || $0.art == art }
    Form {
      Section {
        Kopf(titel: zeile([z.text("kennzeichen"), z.text("bezeichnung")]), marke: (fahrzeugStatus.wort(z.status).l, fahrzeugStatus.wort(z.status).farbe))
        Kacheln { Kachel(titel: "Kosten \(heute().prefix(4))", wert: geld(k.jahr)); Kachel(titel: "Tanken", wert: geld(k.tankenJahr)); Kachel(titel: "Werkstatt", wert: geld(k.werkstattJahr)); Kachel(titel: "Verbrauch / 100 km", wert: k.verbrauch.map { dezimal($0) + " l" } ?? "–"); Kachel(titel: "je km", wert: k.proKm.map { geld(rundeCent($0)) } ?? "–") }
      }
      if !stand.fristen(z).isEmpty || stand.wartungFaellig(z) { Section("Fristen") {
        ForEach(stand.fristen(z)) { f in LabeledContent(f.titel) { Text(f.text).foregroundStyle(f.farbe == .grau ? .primary : f.farbe.farbe) } }
        if !z.text("massenspeicherBis").isEmpty { Button("Massenspeicher heute ausgelesen") { stand.massenspeicherAusgelesen(z) }.help("Eintrag in der Fahrzeugakte, nächste Frist in 90 Tagen") }
        if stand.wartungFaellig(z) { Label("Wartung fällig: \(mitEinheit(z.cent("kmStand"), "km")) gefahren, Wartung bei \(mitEinheit(z.cent("wartungKm"), "km"))", systemImage: "wrench").foregroundStyle(Farbe.gelb.farbe) }
      } }
      Section("Fahrzeugakte") {
        Picker("Anzeigen", selection: $art) { Text("Alles").tag(""); ForEach(fahrzeugEintraege) { Text($0.l).tag($0.k) } }
        ForEach(l.prefix(40)) { x in
          HStack(spacing: 8) {
            Button { bearbeite(x) } label: { Zeile(titel: fahrzeugEintraege.text(x.art), rechts: zeile([x.cent("betragCent") > 0 ? geld(x.cent("betragCent")) : "", datumText(x.text("datum"))]), unten: zeile([x.zahl("kmStand") == nil ? "" : mitEinheit(x.cent("kmStand"), "km"), x.cent("menge") > 0 ? literText(Double(x.cent("menge")) / 100) + " l" : "", x.text("werkstatt"), x.text("text")]), marke: auffaellig[x.id].map { ("Verbrauch \(dezimal($0)) l", .gelb) }) }.buttonStyle(.plain)
            Button { ansicht.frage("Eintrag löschen?", fahrzeugEintraege.text(x.art) + " vom " + datumText(x.text("datum")), "Löschen") { stand.entferne("fahrzeugeintraege", x) } } label: { Label("Löschen", systemImage: "trash").labelStyle(.iconOnly) }.buttonStyle(.borderless)
          }
        }
        if l.count > 40 { Text("und \(l.count - 40) ältere").foregroundStyle(.secondary) }
        Menu { ForEach(fahrzeugEintraege) { a in Button(a.l) { bearbeite(Datensatz(["id": .text(kennung()), "fahrzeugId": .text(z.id), "art": .text(a.k), "datum": .text(heute())])) } } } label: { Label("Eintrag hinzufügen", systemImage: "plus") }.fixedSize()
      }
      FelderAnzeige(abschnitte: fahrzeugFelder.filter { $0.titel != "Fristen" }, d: z, ohne: ["kennzeichen", "bezeichnung", "status"])
      if !schaeden.isEmpty { Section("Schäden") { ForEach(schaeden) { f in Button("Fall \(f.text("fallnummer")) · \(stand.anzeigeName(f))") { ansicht.zeige(.faelle, f.id) }.buttonStyle(.link) } } }
      if !touren.isEmpty { Section("Letzte Touren (\(touren.count))") { ForEach(touren.prefix(10)) { t in Button { ansicht.zeigeTour(t) } label: { Zeile(titel: stand.tourText(t), rechts: datumText(t.text("datum")), unten: stand.maName(t.text("fahrerId"))) }.buttonStyle(.plain) } } }
      AnlagenTeil(id: z.id, arten: fahrzeugDokumente)
    }.formStyle(.grouped)
    .safeAreaInset(edge: .bottom) {
      Umbruch {
        Button("Löschen …", role: .destructive) { ansicht.frage("„\(z.text("kennzeichen"))“ löschen?", "Die Fahrzeugakte und alle Dokumente werden auf allen Geräten gelöscht. Verkaufte Fahrzeuge besser auf „Abgemeldet / verkauft“ setzen.", "Löschen") { ansicht.satz = nil; stand.loescheFahrzeug(z) } }
        DruckMenue(titel: "QR-Aufkleber", name: "QR_\(z.text("kennzeichen"))") { stand.fahrzeugQrHtml(z) }.fixedSize().help("Ins Fahrzeug kleben: Fahrer scannen ihn mit dem Handy zum Tanken, für Schäden und den km-Stand")
        Menu("Eintragen") { Button("Abfahrtskontrolle …") { ansicht.oeffneBogen { KontrolleBogen(z: z) } }; Divider(); ForEach(["TANKEN", "KM", "SCHADEN"], id: \.self) { a in Button(fahrzeugEintraege.text(a) + " …") { bearbeite(Datensatz(["id": .text(kennung()), "fahrzeugId": .text(z.id), "art": .text(a), "datum": .text(heute())])) } } }.fixedSize()
        Button("Bußgeld …") { ansicht.oeffneBogen { BussgeldBogen(kz: z.text("kennzeichen")) } }; Button("Aufgabe …") { ansicht.oeffneBogen { AufgabeBogen(a: stand.neueAufgabe(bezug: ("fahrzeug", z.id))) } }; Button("Bearbeiten …") { ansicht.oeffneBogen { FahrzeugBogen(z: z) } }.buttonStyle(.borderedProminent)
      }.frame(maxWidth: .infinity, alignment: .leading).padding(12).background(.bar)
    }
  }
  private func bearbeite(_ x: Datensatz) {
    ansicht.oeffneBogen {
      SatzBogen(z.text("kennzeichen"), [Abschnitt("Eintrag", fahrzeugEintragFelder)], x) { stand.speichereFahrzeugEintrag(stand.speichereGeaendertes("fahrzeugeintraege", vorher: x, $0)) } zusatz: { $d in
        if d.art == "TANKEN" { ZahlText(titel: "Liter", wert: Binding(get: { d.zahl("menge").map { $0 / 100 } }, set: { d.felder["menge"] = $0.map { .zahl(($0 * 100).rounded()) } ?? .null }), lesen: mengeLesen, schreiben: literText) }
      }
    }
  }
}
