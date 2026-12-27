import AyseKern
import SwiftUI

// Tourenplanung: Wochenplan, Aktionen, Versand an alle, Lieferavis, Nachnahme und Berichte

extension Ansicht {
  /// Adresse in Google Maps als Ziel öffnen.
  func karte(_ adresse: String) { var u = URLComponents(string: "https://www.google.com/maps/dir/")!; u.queryItems = [URLQueryItem(name: "api", value: "1"), URLQueryItem(name: "destination", value: adresse)]; if let u = u.url { NSWorkspace.shared.open(u) } }
}
/// Fahrzeuge oder Personal × Tage; ein Klick auf den Tag öffnet ihn.
struct WochenplanTabelle: View {
  let personal: Bool, gehe: (String) -> Void
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    @Bindable var ansicht = ansicht
    let p = stand.wochenplan(ansicht.tag, personal: personal)
    VStack(spacing: 0) {
      HStack {
        Button { ansicht.tag = plusTage(ansicht.tag, -7) } label: { Label("Vorige Woche", systemImage: "chevron.left").labelStyle(.iconOnly) }
        TagWahl(titel: "Woche", tag: $ansicht.tag).labelsHidden()
        Button { ansicht.tag = plusTage(ansicht.tag, 7) } label: { Label("Nächste Woche", systemImage: "chevron.right").labelStyle(.iconOnly) }
        Button("Diese Woche") { ansicht.tag = heute() }; Text(kw(ansicht.tag)).font(.headline).padding(.leading, 8); Spacer()
      }.padding(10)
      ScrollView([.horizontal, .vertical]) {
        Grid(alignment: .topLeading, horizontalSpacing: 4, verticalSpacing: 4) {
          GridRow { Text(personal ? "Personal" : "Fahrzeug").font(.caption.weight(.semibold)).foregroundStyle(.secondary); ForEach(p.tage, id: \.self) { d in Button(datumMitTag(d).dropLast(5)) { gehe(d) }.buttonStyle(.link).fontWeight(d == heute() ? .bold : .regular).help(stand.feiertag(d).isEmpty ? "Tag öffnen" : stand.feiertag(d)) } }
          ForEach(p.zeilen.indices, id: \.self) { i in
            GridRow {
              Text(p.zeilen[i].name).fontWeight(.medium).frame(width: 130, alignment: .leading)
              ForEach(p.tage.indices, id: \.self) { j in feld(p.zeilen[i].felder[j], p.tage[j], p.zeilen[i].name) }
            }
          }
          GridRow { Text(personal ? "Eingeteilt" : "Touren").font(.callout.weight(.semibold)); ForEach(p.summe.indices, id: \.self) { Text(p.summe[$0] == 0 ? "" : "\(p.summe[$0])").monospacedDigit().padding(.horizontal, 6) } }
        }.padding(12)
      }
    }
  }
  private func feld(_ f: Planfeld, _ d: String, _ name: String) -> some View {
    let frei = [0, 6].contains(wochentagNr(d)) || !stand.feiertag(d).isEmpty
    return Button { gehe(d) } label: {
      VStack(alignment: .leading, spacing: 2) {
        if !f.abwesend.isEmpty { Text(f.abwesend + (f.texte.isEmpty ? "" : " – trotzdem eingeteilt")).foregroundStyle(f.texte.isEmpty ? .secondary : Farbe.rot.farbe) }
        ForEach(f.texte.indices, id: \.self) { Text(f.texte[$0]).foregroundStyle(f.doppelt && f.abwesend.isEmpty ? Farbe.rot.farbe : .primary) }
      }.font(.caption).lineLimit(2).padding(6).frame(width: 136, alignment: .topLeading).frame(minHeight: 34, maxHeight: .infinity, alignment: .topLeading)
        .background(.quaternary.opacity(frei ? 0.7 : 0.35), in: RoundedRectangle(cornerRadius: 5)).contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityLabel("\(name), \(datumMitTag(d)): \(zeile([f.abwesend] + f.texte).isEmpty ? "frei" : zeile([f.abwesend] + f.texte))")
  }
}
/// Alles, was man mit einer Tour tun kann – im Kontextmenü der Liste und unter „Mehr“.
struct TourAktionen: View {
  let t: Datensatz
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let tag = t.text("datum"), adr = [t.text("kundeAdresse"), stand.rechnungsAdresse(t.text("auftraggeberId")).map(adresseText) ?? ""].first { !$0.isEmpty }
    Button("Tour-Nr. ändern …") { ansicht.oeffneBogen { FreitextBogen(titel: "Tour-Nr.", hilfe: "leer = ohne Nummer", text: t.text("tourNr"), leerErlaubt: true) { n in if var x = stand.satz("touren", t.id) { x.setze("tourNr", n); stand.speichereTour(x) } } } }
    Button("Duplizieren") { ansicht.satz = stand.kopiereTour(t, auf: tag) }
    Button("Auf anderen Tag kopieren …") { ansicht.oeffneBogen { TagBogen(titel: "Tour kopieren", knopf: "Kopieren", tag: plusTage(tag, 1)) { d in let id = stand.kopiereTour(t, auf: d); ansicht.tag = d; ansicht.satz = id } } }
    Divider()
    Button("An Team senden …") { ansicht.oeffneBogen { TourSenden(id: t.id) } }
    if let adr { Button("Navigation") { ansicht.karte(adr) } }
    if let f = stand.firma(t.text("auftraggeberId")) { Button("\(f.text("name")) öffnen") { ansicht.zeige(.firmen, f.id) } }
    if let z = stand.fahrzeug(kz: t.text("kennzeichen")) { Button("Fahrzeug \(z.text("kennzeichen")) öffnen") { ansicht.zeige(.fuhrpark, z.id) } }
    Button("Aufgabe zu dieser Tour …") { ansicht.oeffneBogen { AufgabeBogen(a: { var a = stand.neueAufgabe(bezug: ("tour", t.id)); a.setzeDatum("faelligAm", tag); return a }()) } }
    Button("Ware einlagern …") { ansicht.oeffneBogen { LagerBogen(x: { var x = stand.neuesLager(); x.setze("firmaId", t.text("auftraggeberId")); x.setze("kunde", t.text("kundeName").isEmpty ? stand.auftraggeberName(t) : t.text("kundeName")); x.setze("tourId", t.id); return x }()) } }
    Divider()
    Button(t.status == "STORNIERT" ? "Stornierung aufheben" : "Stornieren") { stand.setzeTourStatus(t, t.status == "STORNIERT" ? "GEPLANT" : "STORNIERT") }
    Button("Tour löschen …", role: .destructive) { ansicht.frage("Tour löschen?", "Lässt sich mit ⌥⌘Z zurücknehmen; gelöschte Stopps kommen dabei nicht zurück.", "Löschen") { if ansicht.satz == t.id { ansicht.satz = nil }; stand.loescheTour(t) } }
  }
}
struct TagBogen: View {
  let titel: String, knopf: String; @State var tag: String; let los: (String) -> Void
  @Environment(\.dismiss) private var zu
  var body: some View { Bogen(titel: titel, knopf: knopf, breite: 380, ok: { zu(); los(tag) }) { TagWahl(titel: "Tag", tag: $tag) } }
}
/// Ein freier Text; bei Personen mit „Meintest du …?“.
struct FreitextBogen: View {
  let titel: String, hilfe: String; @State var text = ""; var personen = false, leerErlaubt = false; let los: (String) -> Void
  @Environment(Stand.self) private var stand
  @Environment(\.dismiss) private var zu
  var body: some View {
    let t = text.trimmingCharacters(in: .whitespaces), l = personen && stand.mitarbeiterNamens(t) == nil ? stand.aehnlichePersonen(t) : []
    Bogen(titel: titel, knopf: "Übernehmen", gesperrt: t.isEmpty && !leerErlaubt, ok: { zu(); los(t) }) {
      TextField(ui(titel), text: $text); Text(ui(hilfe)).font(.caption).foregroundStyle(.secondary)
      if !l.isEmpty { Section("Meintest du …?") { ForEach(l) { m in Button(m.text("name")) { zu(); los(m.text("name")) }.buttonStyle(.link) } } }
    }
  }
}
private struct AuffuellenZeile: View { let t: Datensatz; @Environment(Stand.self) private var stand; var body: some View { Text(zeile([t.text("kennzeichen").isEmpty ? "ohne Fahrzeug" : t.text("kennzeichen"), stand.tourText(t), stand.maName(t.text("fahrerId"))])) } }
struct Auffuellen: View {
  let tag: String; @State var wahl: Set<String>
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  var body: some View {
    Bogen(titel: "Teams auffüllen", knopf: "Auffüllen", gesperrt: wahl.isEmpty, breite: 560, ok: { let n = stand.fuelleTeams(tag, wahl); zu(); ansicht.meldung = n == 0 ? "Niemand Passendes ist frei, oder die Touren haben noch kein Fahrzeug." : "\(n) Platz\(n == 1 ? "" : "e") besetzt. Bitte prüfen; zurücknehmen mit ⌥⌘Z." }) {
      Text("Ausgewählte Touren bekommen fehlende Fahrer und Beifahrer. Vorhandene Einteilungen bleiben.").font(.callout).foregroundStyle(.secondary)
      ForEach(stand.touren(am: tag)) { t in Toggle(isOn: Binding(get: { wahl.contains(t.id) }, set: { if $0 { wahl.insert(t.id) } else { wahl.remove(t.id) } })) { AuffuellenZeile(t: t) }.disabled(t.text("kennzeichen").isEmpty) }
    }.frame(maxHeight: 700)
  }
}
/// Viele Nachrichten der Reihe nach: Jede öffnet WhatsApp oder Nachrichten mit fertigem Text, abgeschickt wird dort von Hand.
struct ReiheSenden: View {
  let titel: String, l: [Sendung]; var csv = ""
  @State private var fertig: Set<String> = []
  @State private var vonSelbst = false
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  var body: some View {
    let da = l.filter { !$0.telefon.isEmpty }, naechste = da.first { !fertig.contains($0.id) }
    Bogen(titel: titel, knopf: "Fertig", breite: 640, ok: { zu() }) {
      Section {
        if da.isEmpty { Text("Niemand mit Telefonnummer.").foregroundStyle(.secondary) }
        else if let naechste { Button("WhatsApp an \(naechste.name) (\(da.count - da.filter { !fertig.contains($0.id) }.count + 1) von \(da.count))") { sende(naechste) }.buttonStyle(.borderedProminent) }
        else { Label("Alle \(da.count) geöffnet", systemImage: "checkmark.circle") }
        Toggle("Nach der Rückkehr in die App von selbst die nächste Person öffnen", isOn: $vonSelbst)
        if !csv.isEmpty { Button("CSV für Sammel-SMS …") { ansicht.sichereCsv(csv, stand.sammelSmsCsv(l)) }.disabled(da.isEmpty) }
      }
      Section("Einzeln") {
        ForEach(l) { s in HStack { Zeile(titel: s.name, unten: s.zusatz, marke: fertig.contains(s.id) ? ("geöffnet", .gruen) : nil); SendeKnoepfe(telefon: s.telefon, text: s.text) { merke(s) } } }
      }
    }.frame(maxHeight: 700)
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in if vonSelbst, !fertig.isEmpty, let naechste { sende(naechste) } }
  }
  private func sende(_ s: Sendung) { if whatsapp(s.telefon, s.text) { merke(s) } }
  private func merke(_ s: Sendung) { fertig.insert(s.id); if let t = stand.satz("touren", s.tour) { stand.merkeVersand(t, an: [s.name]) } }
}
/// Rundnachricht an ausgewählte Mitarbeiter.
struct RundnachrichtBogen: View {
  @State private var text = ""
  @State private var anrede = true
  @State private var ohne: Set<String> = []
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let l = stand.aktivesPersonal.filter { !$0.text("telefon").isEmpty }, rest = stand.aktivesPersonal.count - l.count, wahl = l.filter { !ohne.contains($0.id) }
    Bogen(titel: "Rundnachricht an Mitarbeiter", knopf: "Weiter …", gesperrt: wahl.isEmpty || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, breite: 560, ok: {
      let s = wahl.map { m in Sendung(id: m.id, name: m.text("name"), zusatz: maRollen.text(m.text("rolle")), telefon: m.text("telefon"), text: (anrede ? "Hallo \(stand.vorname(m)),\n" : "") + text.trimmingCharacters(in: .whitespacesAndNewlines), tour: "") }
      ansicht.oeffneBogen { ReiheSenden(titel: "Rundnachricht", l: s) }
    }) {
      TextField("Nachricht", text: $text, prompt: Text("z. B. Morgen Treffpunkt 6:30 Uhr am Lager"), axis: .vertical).lineLimit(3...8)
      Toggle("Mit persönlicher Anrede („Hallo Vorname,“)", isOn: $anrede)
      Section("Empfänger (\(wahl.count) von \(l.count))") {
        HStack { Button("Alle") { ohne = [] }; Button("Keine") { ohne = Set(l.map(\.id)) } }
        ForEach(l) { m in Toggle(m.text("name"), isOn: Binding(get: { !ohne.contains(m.id) }, set: { if $0 { ohne.remove(m.id) } else { ohne.insert(m.id) } })).toggleStyle(.checkbox) }
        if rest > 0 { Text("\(rest) aktive ohne Telefonnummer.").font(.caption).foregroundStyle(.secondary) }
      }
    }.frame(maxHeight: 700)
  }
}
/// Lieferavis oder Bewertungsbitte an den Endkunden: WhatsApp, Nachrichten, E-Mail oder nur der Link.
struct AvisKnoepfe: View {
  let t: Datensatz; var stopp: Datensatz?
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let q = stopp ?? t, s = stand.avis(t, stopp: stopp), fertig = (stopp ?? t).status == "ERLEDIGT"
    HStack {
      Text(fertig ? "Um Bewertung bitten:" : "Lieferavis:").foregroundStyle(.secondary)
      if q.text("kundeTelefon").isEmpty && q.text("kundeEmail").isEmpty { Text("Telefon oder E-Mail eintragen").foregroundStyle(.secondary) }
      if !q.text("kundeTelefon").isEmpty { SendeKnoepfe(telefon: q.text("kundeTelefon"), text: s.text, gesendet: {}) }
      if !q.text("kundeEmail").isEmpty { Button("E-Mail …") { ansicht.oeffneBogen { SchreibenBogen(s: s) } } }
      if !q.text("statusCode").isEmpty { Button("Statuslink kopieren") { ansicht.kopiere(stand.statusLink(q.text("statusCode"))) }.help("Über den Link sieht der Kunde den Stand ohne Anmeldung und kann danach bewerten") }
      else if !stand.token.isEmpty { Button("Statuslink anlegen") { _ = stand.mitStatusCode(stopp == nil ? "touren" : "stopps", q) }.help("Der Kunde sieht über den Link den Stand der Lieferung und kann danach bewerten. Er steht dann auch im Lieferavis.") }
    }
  }
}
struct AvisBogen: View {
  let t: Datensatz, stopp: Datensatz
  @Environment(Stand.self) private var stand
  @Environment(\.dismiss) private var zu
  var body: some View {
    let s = stand.satz("stopps", stopp.id) ?? stopp
    Bogen(titel: "Kunden benachrichtigen", knopf: "Fertig", breite: 640, ok: { zu() }) { Text(stand.avis(t, stopp: s).text).textSelection(.enabled).font(.callout); AvisKnoepfe(t: t, stopp: s) }.onAppear { _ = stand.mitStatusCode("stopps", stopp) }
  }
}
struct NachnahmeBogen: View {
  let t: Datensatz
  @State private var name = ""
  @State private var striche: [[CGPoint]] = []
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  var body: some View {
    let n = name.trimmingCharacters(in: .whitespaces)
    Bogen(titel: "Nachnahme abgeben", knopf: "Abgegeben", gesperrt: n.isEmpty || striche.isEmpty, breite: 560, ok: {
      do { if let u = UnterschriftFeld.bild(striche) { try stand.quittiereNachnahme(t, name: n, unterschrift: u); zu() } } catch { ansicht.meldung = error.localizedDescription }
    }) {
      LabeledContent("Nachnahme" + (stand.auftraggeberName(t).isEmpty ? "" : " für " + stand.auftraggeberName(t)), value: geld(stand.stoppSumme(t.id))); TextField("Name (Auftraggeber)", text: $name)
      Section("Unterschrift: Betrag erhalten") { UnterschriftFeld(striche: $striche); if !striche.isEmpty { Button("Unterschrift löschen") { striche = [] } } }
    }
  }
}
struct Berichte: View {
  @State private var von: String
  @State private var bis: String
  @State private var firma = ""
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  init(tag: String) { _von = State(initialValue: tag.prefix(7) + "-01"); _bis = State(initialValue: monatsEnde(tag)) }
  var body: some View {
    let monat = String(von.prefix(7))
    Bogen(titel: "Berichte", knopf: "Fertig", breite: 560, ok: { zu() }) {
      TagWahl(titel: "Von", tag: $von); TagWahl(titel: "Bis", tag: $bis)
      Picker("Auftraggeber", selection: $firma) { Text("Alle").tag(""); ForEach(stand.firmen) { Text(stand.firmaName($0.id)).tag($0.id) } }
      Section {
        LabeledContent("Touren je Tag und Einsatzart") { DruckMenue(titel: "Auftraggeber-Bericht", name: "Auftraggeber-Bericht_\(von)_\(bis)", blatt: .quer) { stand.auftraggeberBericht(von, bis, firma: firma) }.fixedSize() }
        LabeledContent("Anwesenheit im \(monatText(von))") { DruckMenue(titel: "Anwesenheitsliste", name: "Anwesenheit_\(monat)", blatt: .quer) { stand.anwesenheitsliste(monat) }.fixedSize() }
        LabeledContent("Alle Touren im Zeitraum") { Button("CSV für Excel …") { ansicht.sichereCsv("Touren_\(von)_\(bis)", stand.tourenCsv(von, bis)) } }
        LabeledContent("Noch nicht abgerechnete Touren") { Button("Rechnung aus Touren …") { ansicht.oeffneBogen { AusTouren(firma: firma, von: von, bis: bis) } } }
        LabeledContent("Personal, Auftraggeber, Fahrzeuge") { Button("Statistik öffnen") { zu(); ansicht.bereich = .statistik } }
      }.disabled(von > bis)
    }
  }
}
