import AyseKern
import SwiftUI

struct FirmenAnsicht: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @State private var status = ""
  @State private var wort = ""
  @State private var nachUmsatz = false
  @State private var mehr: Set<String> = []
  @State private var neuesWort = ""
  var body: some View {
    @Bindable var ansicht = ansicht
    let wert = stand.kundenwerte, worte = Array(Set(stand.firmen.flatMap(stand.schlagworte))).sorted(by: deutsch), alle = stand.firmen.filter { f in passt(f) && (wort.isEmpty || stand.schlagworte(f).contains(wort)) && (ansicht.suche.isEmpty || stand.fundstelle(f, ansicht.suche) != nil) }
    let l = nachUmsatz ? alle.sorted { (wert[$0.id]?.umsatz ?? 0) > (wert[$1.id]?.umsatz ?? 0) } : alle
    Geteilt {
      List(selection: mehrfach($ansicht.satz, $mehr)) {
        Picker("Status", selection: $status) { Text("Alle").tag(""); ForEach(firmenStatus) { Text($0.l).tag($0.k) }; Divider(); Text("Lange kein Kontakt").tag("PAUSE") }.selectionDisabled()
        if !worte.isEmpty { Picker("Schlagwort", selection: $wort) { Text("Alle").tag(""); ForEach(worte, id: \.self) { Text($0).tag($0) } }.selectionDisabled() }
        Picker("Sortieren", selection: $nachUmsatz) { Text("Name").tag(false); Text("Umsatz").tag(true) }.selectionDisabled()
        ForEach(l) { f in
          Zeile(titel: stand.voll(f), rechts: wert[f.id].map { $0.umsatz > 0 ? geld($0.umsatz) : "" } ?? "", unten: ansicht.suche.isEmpty ? zeile(stand.schlagworte(f) + [stand.langeKeinKontakt(f) ? "lange kein Kontakt" : ""]) : stand.fundstelle(f, ansicht.suche) ?? "", marke: f.status.isEmpty || f.status == "AKTIV" ? nil : (firmenStatus.wort(f.status).l, firmenStatus.wort(f.status).farbe)).tag(f.id)
        }
      }.overlay { if l.isEmpty { Leer(titel: "Keine Firmen", bild: "building.2").allowsHitTesting(false) } }
    } rechts: { if mehr.count > 1 { mehrere } else if let f = ansicht.satz.flatMap(stand.firma) { FirmaDetail(f: f).id(f.id) } else { Leer(titel: "Keine Firma ausgewählt", bild: "building.2") } }
    .searchable(text: $ansicht.suche, prompt: "Name, Kontakt, Ort, Schlagwort").navigationTitle("Firmen").onChange(of: ansicht.satz) { if mehr.count > 1 { mehr = [] } }
    .toolbar {
      AnsichtenMenue(art: "firmen", werte: [status, ansicht.suche, wort]) { w in status = w[0]; ansicht.suche = w[1]; wort = w[2] }
      Menu {
        let liste = stand.anrufliste()
        Button("Neuer Interessent …") { ansicht.oeffneBogen { InteressentBogen() } }
        Button("Anrufliste (\(liste.count)) …") { if let f = liste.first { ansicht.oeffneBogen { AnrufBogen(f: f, rest: Array(liste.dropFirst())) } } }.disabled(liste.isEmpty).help("Interessenten ohne Kontakt in den letzten 3 Tagen")
        Button("Serienmail …") { let w = mehr; ansicht.oeffneBogen { SerienmailBogen(wahl: w) } }
        Divider(); Button("Firmen aus CSV einlesen …") { importiere() }; Button("Alle Firmendaten sichern (ZIP) …") { ansicht.sichere("CRM_\(heute()).zip", .zip) { stand.crmZip() } }
      } label: { Label("Vertrieb", systemImage: "phone") }
      Button("Neue Firma", systemImage: "plus") { ansicht.oeffneBogen { SatzBogen("Neue Firma", firmaFelder, Datensatz(["id": .text(kennung()), "status": .text("AKTIV")])) { ansicht.satz = stand.speichereFirma($0) } } }
    }
  }
  private func passt(_ f: Datensatz) -> Bool { status.isEmpty || (status == "PAUSE" ? stand.langeKeinKontakt(f) : firmenStatus.wort(f.status).k == status) }
  private func importiere() {
    guard let u = waehleDateien([.commaSeparatedText, .plainText], mehrere: false).first else { return }
    do { let r = try stand.importiereFirmen(textDatei(try Data(contentsOf: u))); ansicht.meldung = "\(r.neu) Firmen eingelesen, \(r.vorhanden) gab es schon." } catch { ansicht.meldung = error.localizedDescription }
  }
  private var mehrere: some View {
    MehrereBogen(anzahl: mehr.count, nenner: "Firmen") {
      Menu("Status ändern") { ForEach(firmenStatus) { s in Button(s.l) { aendere { $0.setze("status", s.k) } } } }
      HStack { TextField("Schlagwort", text: $neuesWort); Button("Hinzufügen") { let w = neuesWort.trimmingCharacters(in: .whitespaces); aendere { f in let da = stand.schlagworte(f); if !da.contains(w) { f.setze("schlagworte", (da + [w]).joined(separator: ", ")) } }; neuesWort = "" }.disabled(neuesWort.trimmingCharacters(in: .whitespaces).isEmpty) }
      Button("Serienmail …") { let w = mehr; ansicht.oeffneBogen { SerienmailBogen(wahl: w) } }
    }
  }
  private func aendere(_ wie: (inout Datensatz) -> Void) { for id in mehr { if var f = stand.firma(id) { wie(&f); stand.speichereFirma(f) } } }
}
private struct FirmaDetail: View {
  let f: Datensatz
  @State private var kontaktArt = ""
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let belege = stand.vonFirma("belege", f.id).sorted { $0.text("datum") > $1.text("datum") }, offen = belege.filter(stand.istOffen), faelle = stand.alle("faelle").filter { stand.gehoert($0, zu: f) }, touren = stand.tourenVonFirma(f), w = stand.kundenwerte[f.id]
    Form {
      Section {
        Kopf(titel: stand.voll(f))
        Kacheln { Kachel(titel: "Umsatz" + (w.map { " · Klasse " + $0.klasse } ?? ""), wert: geld(w?.umsatz ?? 0)); Kachel(titel: "Offen (\(offen.count))", wert: geld(offen.reduce(0) { $0 + stand.offen($1) }), farbe: offen.contains(where: stand.istUeberfaellig) ? Farbe.rot.farbe : .primary); Kachel(titel: "Touren", wert: "\(touren.count)"); Kachel(titel: "Schadensfälle", wert: "\(faelle.count)") }
        if stand.langeKeinKontakt(f) { Label("Seit über \(kontaktPauseTage) Tagen kein Kontakt eingetragen", systemImage: "phone.badge.waveform").foregroundStyle(Farbe.gelb.farbe) }
        if let z = stand.zahlungsverhalten(f.id) { Hinweise(l: [z]) }
        HStack {
          Button("Anruf …", systemImage: "phone") { ansicht.oeffneBogen { AnrufBogen(f: f) } }.help("Anrufen und Ergebnis festhalten")
          if let u = webseite { Link(destination: u) { Label("Website", systemImage: "safari") } }
          Menu("Wiedervorlage") { ForEach([("Morgen", 1), ("In einer Woche", 7), ("In zwei Wochen", 14), ("In einem Monat", 30)], id: \.1) { t, n in Button(t) { stand.merke("aufgaben", Datensatz(["id": .text(kennung()), "firmaId": .text(f.id), "faelligAm": .text(plusTage(heute(), n)), "text": .text("Nachfassen"), "kontakt": .text(""), "erledigt": .bool(false)])) } } }.fixedSize()
        }
      }
      FelderAnzeige(abschnitte: firmaFelder, d: f, ohne: ["name", "rechtsform"])
      ForEach(firmenteile) { teil in
        Section(teil.titel) {
          if teil.tabelle == "aktivitaeten" { Picker("Anzeigen", selection: $kontaktArt) { Text("Alle").tag(""); ForEach(kontaktArten) { Text($0.l).tag($0.k) } } }
          ForEach(stand.vonFirma(teil.tabelle, f.id).filter { teil.tabelle != "aktivitaeten" || kontaktArt.isEmpty || $0.art == kontaktArt }.sorted(by: ordnung(teil))) { x in zeile(teil, x) }
          Button("\(teil.einzahl) hinzufügen …", systemImage: "plus") { bearbeite(teil, neu(teil)) }
        }
      }
      Section("Rechnungen und Angebote") {
        ForEach(belege.prefix(15)) { b in Button { ansicht.zeigeBeleg(b) } label: { Zeile(titel: "\(b.artName) \(b.nummer)", rechts: geld(b.summen.brutto), unten: datumText(b.text("datum")), marke: stand.marke(b)) }.buttonStyle(.plain) }
        if belege.count > 15 { Text("und \(belege.count - 15) ältere").foregroundStyle(.secondary) }
        HStack { Button("Neue Rechnung") { ansicht.zeigeBeleg(stand.beleg(stand.neuerBeleg("RECHNUNG", firma: f.id))!) }; Button("Neues Angebot") { ansicht.zeigeBeleg(stand.beleg(stand.neuerBeleg("ANGEBOT", firma: f.id))!) }; Button("Rechnung aus Touren …") { ansicht.oeffneBogen { AusTouren(firma: f.id) } } }
      }
      if !faelle.isEmpty { Section("Schadensfälle") { ForEach(faelle.prefix(15)) { x in Button { ansicht.zeige(.faelle, x.id) } label: { Zeile(titel: "Fall \(x.text("fallnummer"))", unten: stand.anzeigeName(x), marke: (fallStatus.wort(x.status).l, fallStatus.wort(x.status).farbe)) }.buttonStyle(.plain) } } }
      if !touren.isEmpty { Section("Letzte Touren") { ForEach(touren.sorted { $0.text("datum") > $1.text("datum") }.prefix(10)) { t in Button { ansicht.zeigeTour(t) } label: { Zeile(titel: stand.tourText(t), rechts: datumText(t.text("datum"))) }.buttonStyle(.plain) } } }
      AnlagenTeil(id: f.id)
    }.formStyle(.grouped)
    .safeAreaInset(edge: .bottom) {
      HStack {
        Menu("Mehr") {
          Button("Kontoauszug senden …") { ansicht.oeffneBogen { SchreibenBogen(s: stand.kontoauszug(f), zu: Zuordnung(firmaId: f.id), anschrift: anschrift, vermerke: { s, _ in vermerke(s) }) } }
          Button("Brief schreiben …") { ansicht.oeffneBogen { BriefBogen(vorlage: "FREI", an: .firma(f.id)) } }
          Button("Akquise starten") { stand.starteAkquise(f); ansicht.meldung = "Vier Wiedervorlagen für die Akquise angelegt." }
          Button("Preise anpassen …") { ansicht.oeffneBogen { PreiseBogen(f: f) } }.disabled(stand.aktuellePreise(f.id).isEmpty)
          Button("Preisliste kopieren") { ansicht.kopiere(stand.preisliste(f)) }; Button("Aufgabe anlegen …") { ansicht.oeffneBogen { AufgabeBogen(a: stand.neueAufgabe(bezug: ("firma", f.id))) } }
          Menu("Zusammenführen mit") { ForEach(stand.firmen.filter { $0.id != f.id }) { z in Button(stand.voll(z)) { ansicht.frage("„\(f.text("name"))“ in „\(z.text("name"))“ überführen?", "Belege, Kontakte, Touren und Fälle ziehen um, „\(f.text("name"))“ wird gelöscht. Das lässt sich nicht zurücknehmen.", "Zusammenführen") { stand.fuehreZusammen(firma: f, in: z); ansicht.satz = z.id } } } }
          Divider(); Button("Firma löschen …", role: .destructive) { ansicht.frage("„\(f.text("name"))“ löschen?", "Kontakte, Adressen, Preise und Historie werden auf allen Geräten gelöscht.", "Löschen") { ansicht.satz = nil; stand.loescheFirma(f) } }.disabled(!belege.isEmpty)
        }.fixedSize().help(belege.isEmpty ? "" : "Firmen mit Belegen lassen sich nicht löschen, nur zusammenführen oder auf „Ehemalig“ setzen")
        Spacer()
        Menu("E-Mail mit Vorlage") { ForEach(firmenvorlagen) { v in Button(v.titel) { ansicht.oeffneBogen { SchreibenBogen(s: stand.firmenbrief(v, f), zu: Zuordnung(firmaId: f.id), anschrift: anschrift, vermerke: { s, wie in if wie == "Brief" { stand.vermerkeBrief(s, an: .firma(f.id)) } else { vermerke(s) } }) } } } }.fixedSize()
        Button("E-Mail …") { ansicht.oeffneBogen { SchreibenBogen(s: Schreiben(an: stand.rechnungsKontakt(f.id, mitMail: true)?.text("email") ?? f.text("email"), betreff: "", text: "Guten Tag,\n\n\n\nMit freundlichen Grüßen\n" + stand.einstellung("name")), zu: Zuordnung(firmaId: f.id), anschrift: anschrift, vermerke: { s, _ in vermerke(s) }) } }
        Button("Bearbeiten …") { ansicht.oeffneBogen { SatzBogen(stand.voll(f), firmaFelder, f) { stand.speichereFirma(stand.speichereGeaendertes("auftraggeber", vorher: f, $0)) } } }.buttonStyle(.borderedProminent)
      }.padding(12).background(.bar)
    }
  }
  private var webseite: URL? { let w = f.text("website").trimmingCharacters(in: .whitespaces); return w.isEmpty ? nil : URL(string: w.hasPrefix("http://") || w.hasPrefix("https://") ? w : "https://" + w) }
  private var anschrift: [String] { let a = stand.rechnungsAdresse(f.id); return [stand.voll(f), a?.text("strasse") ?? "", a.map { AyseKern.zeile([$0.text("plz"), $0.text("ort")], " ") } ?? ""] }
  private func vermerke(_ s: Schreiben) { stand.merke("aktivitaeten", Datensatz(["id": .text(kennung()), "firmaId": .text(f.id), "datum": .text(heute()), "art": .text("EMAIL"), "text": .text(String("E-Mail gesendet\nAn: \(s.an)\nBetreff: \(s.betreff)\n\n\(s.text)".prefix(2000)))])) }
  private func neu(_ t: Firmenteil) -> Datensatz {
    var d = Datensatz(["id": .text(kennung()), "firmaId": .text(f.id)]); if t.tabelle == "aktivitaeten" { d.setze("datum", heute()); d.setze("art", "ANRUF") }; if t.tabelle == "chancen" { d.setze("phase", "ANFRAGE") }; if t.tabelle == "adressen" { d.setze("art", "HAUPTSITZ") }; if t.tabelle == "aufgaben" { d.felder["erledigt"] = .bool(false) }; return d
  }
  private func ordnung(_ t: Firmenteil) -> (Datensatz, Datensatz) -> Bool {
    switch t.tabelle { case "aktivitaeten": { $0.text("datum") > $1.text("datum") }; case "aufgaben": { (($0.wahr("erledigt") ? "9" : "0") + $0.text("faelligAm")) < (($1.wahr("erledigt") ? "9" : "0") + $1.text("faelligAm")) }; default: { deutsch($0.text(t.felder[0].k), $1.text(t.felder[0].k)) } }
  }
  private func zeile(_ t: Firmenteil, _ x: Datensatz) -> some View {
    let texte = t.felder.compactMap { feldText($0, x) }.filter { !$0.isEmpty }
    return HStack {
      if t.tabelle == "aufgaben" { Toggle("Erledigt", isOn: Binding(get: { x.wahr("erledigt") }, set: { var n = x; n.felder["erledigt"] = .bool($0); stand.merke(t.tabelle, n) })).labelsHidden().toggleStyle(.checkbox) }
      Button { bearbeite(t, x) } label: { Zeile(titel: texte.first ?? "–", unten: AyseKern.zeile(Array(texte.dropFirst()))) }.buttonStyle(.plain)
      if t.tabelle == "dokumente", let u = URL(string: x.text("link")), ["https", "http"].contains(u.scheme?.lowercased() ?? "") { Link("Öffnen", destination: u) }
      Button { ansicht.frage("\(t.einzahl) löschen?", texte.first ?? "", "Löschen") { stand.entferne(t.tabelle, x) } } label: { Label("Löschen", systemImage: "trash").labelStyle(.iconOnly) }.buttonStyle(.borderless)
    }
  }
  private func bearbeite(_ t: Firmenteil, _ x: Datensatz) { ansicht.oeffneBogen { SatzBogen(t.einzahl, [Abschnitt("", t.felder)], x) { stand.merke(t.tabelle, stand.speichereGeaendertes(t.tabelle, vorher: x, $0)) } } }
}
