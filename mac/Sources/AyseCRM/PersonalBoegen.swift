import AyseKern
import SwiftUI

// Listen über das ganze Personal: Aushilfen, Fristen, Ausrüstung, Abwesenheiten, Anwesenheit; Monatskalender einer Person

struct AushilfenBogen: View {
  @State private var monat = String(heute().prefix(7))
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let l = stand.aushilfen(monat)
    Einblick(titel: "Aushilfen abrechnen") {
      HStack { MonatWahl(monat: $monat); Spacer() }
      if l.isEmpty { Text("Keine Einsatztage von Aushilfen mit Tagessatz in diesem Monat.").foregroundStyle(.secondary) }
      ForEach(l) { a in Zeile(titel: a.m.text("name"), rechts: geld(a.summe), unten: "\(a.tage.count) Tage × \(geld(a.m.cent("tagessatzCent"))) · " + a.tage.map { $0.suffix(2) + "." }.joined(separator: " ")) }
      if !l.isEmpty { LabeledContent("Summe") { Text(geld(l.reduce(0) { $0 + $1.summe })).bold().monospacedDigit() }; HStack { Button("CSV sichern …") { ansicht.sichereCsv("Aushilfen_\(monat)", stand.aushilfenCsv(monat)) }; DruckMenue(titel: "Drucken", name: "Aushilfen_\(monat)") { stand.aushilfenHtml(monat) }.fixedSize() } }
      Text("Ein Tag zählt einmal, egal wie viele Touren. Der Tagessatz steht in der Personalakte unter „Lohn“.").font(.caption).foregroundStyle(.secondary)
    }
  }
}
struct AnwesenheitBogen: View {
  @State private var monat = String(heute().prefix(7))
  @Environment(Stand.self) private var stand
  var body: some View {
    Einblick(titel: "Anwesenheitsliste", breite: 460) {
      HStack { MonatWahl(monat: $monat); Spacer(); DruckMenue(titel: "Drucken", name: "Anwesenheit_\(monat)", blatt: .quer) { stand.anwesenheitHtml(monat) }.fixedSize() }
      Text("Einsätze aus der Tourenplanung, dazu Urlaub, Krankheit und andere Abwesenheiten je Tag.").foregroundStyle(.secondary)
    }
  }
}
struct FristenmatrixBogen: View {
  @State private var nurFaellig = false
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let x = stand.fristenmatrix(nurFaellig: nurFaellig)
    Einblick(titel: "Fristen- und Schulungsmatrix", breite: 960) {
      HStack { Toggle("Nur wer etwas Fälliges hat", isOn: $nurFaellig).fixedSize(); Spacer(); DruckMenue(titel: "Drucken", name: "Fristenmatrix_\(heute())", blatt: .quer) { stand.fristenmatrixHtml(nurFaellig: nurFaellig) }.fixedSize() }
      if x.zeilen.isEmpty { Text("Niemand mit fälligen Fristen.").foregroundStyle(.secondary) } else {
        ScrollView(.horizontal) {
          Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 7) {
            GridRow { Text("Name"); ForEach(x.kopf, id: \.k) { Text($0.titel).frame(width: 92, alignment: .leading).lineLimit(3) } }.font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(x.zeilen, id: \.m.id) { z in
              GridRow {
                Button(z.m.text("name")) { ansicht.bogen = nil; ansicht.zeige(.personal, z.m.id) }.buttonStyle(.link)
                ForEach(x.kopf, id: \.k) { k in if let f = z.f[k.k] { Text(datumText(f.datum)).monospacedDigit().foregroundStyle(f.farbe == .grau ? .primary : f.farbe.farbe).help(f.text) } else { Text("–").foregroundStyle(.secondary) } }
              }
            }
          }.padding(4)
        }
      }
    }
  }
}
struct AusruestungBogen: View {
  @Environment(Stand.self) private var stand
  var body: some View {
    let l = stand.ausruestungOffen()
    Einblick(titel: "Ausgegebene Ausrüstung") {
      if l.isEmpty { Text("Nichts offen. Ausgaben stehen in der Personalakte als Eintrag „Ausrüstung“.").foregroundStyle(.secondary) }
      ForEach(l, id: \.m.id) { p in
        Section {
          ForEach(p.teile) { x in HStack { Zeile(titel: x.text("text"), rechts: "seit " + datumText(x.text("datum"))); Button("Zurück") { stand.ausruestungZurueck(x) }.help("Heute zurückgegeben") } }
          DruckMenue(titel: "Protokoll", name: "Ausruestung_\(p.m.text("name"))") { stand.ausruestungHtml(p.m) }.fixedSize()
        } header: { HStack { Text(p.m.text("name")); if !stand.aktiv(p.m) { Marke(marke: ("ausgeschieden – Rückgabe offen", .rot)) } } }
      }
    }
  }
}
struct AbwesenheitenBogen: View {
  @State private var vergangene = false
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let ende = { (x: Datensatz) in max(x.text("bis"), x.text("von")) }, l = stand.alle("abwesenheiten").filter { stand.mitarbeiter($0.text("mitarbeiterId")) != nil && (vergangene || ende($0) >= heute()) }.sorted { vergangene ? $0.text("von") > $1.text("von") : $0.text("von") < $1.text("von") }
    Einblick(titel: "Abwesenheiten aller Mitarbeiter") {
      HStack { Toggle("Auch vergangene", isOn: $vergangene).fixedSize(); Spacer(); Button("Eintragen …", systemImage: "plus") { ansicht.oeffneBogen { AbwesenheitBogen(x: neueAbwesenheit("")) } } }
      if l.isEmpty { Text("Niemand abwesend oder eingetragen.").foregroundStyle(.secondary) }
      ForEach(l.prefix(200)) { x in Button { ansicht.oeffneBogen { AbwesenheitBogen(x: x) } } label: { Zeile(titel: stand.maName(x.text("mitarbeiterId")), rechts: datumText(x.text("von")) + (ende(x) == x.text("von") ? "" : " – " + datumText(ende(x))), unten: zeile([x.text("grund"), "\(stand.arbeitstage(x.text("von"), ende(x))) Arbeitstage", x.text("notiz")])) }.buttonStyle(.plain) }
    }
  }
}
func neueAbwesenheit(_ person: String, _ tag: String = heute()) -> Datensatz { Datensatz(["id": .text(kennung()), "mitarbeiterId": .text(person), "grund": .text("Urlaub"), "von": .text(tag), "bis": .text(tag)]) }
struct AbwesenheitBogen: View {
  let x: Datensatz
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let name = stand.maName(x.text("mitarbeiterId"))
    SatzBogen("Abwesenheit" + (name.isEmpty ? "" : ": " + name), [Abschnitt("", abwesenheitFelder)], x) { n in
      if n.text("mitarbeiterId").isEmpty { ansicht.meldung = "Nicht gesichert: Bitte eine Person wählen." } else { stand.speichereAbwesenheit(stand.speichereGeaendertes("abwesenheiten", vorher: x, n)) }
    } zusatz: { $d in
      if name.isEmpty { Picker("Person *", selection: Binding(get: { d.text("mitarbeiterId") }, set: { d.setze("mitarbeiterId", $0) })) { Text("Bitte wählen").tag(""); ForEach(stand.aktivesPersonal) { Text($0.text("name")).tag($0.id) } } }
      Picker("Grund", selection: Binding(get: { d.text("grund") }, set: { d.setze("grund", $0) })) { ForEach(abwesenheitGruende + (abwesenheitGruende.contains(d.text("grund")) ? [] : [d.text("grund")]), id: \.self) { Text($0).tag($0) } }
      if !d.text("mitarbeiterId").isEmpty { Hinweise(l: stand.abwesenheitHinweise(d.text("mitarbeiterId"), d.text("von"), d.text("bis").isEmpty ? d.text("von") : d.text("bis"))) }
      if stand.satz("abwesenheiten", x.id) != nil, grundArt(x.text("grund")) == "Urlaub" { Button("Urlaubsbestätigung schreiben …") { let id = x.text("mitarbeiterId"); ansicht.oeffneBogen { BriefBogen(vorlage: "URLAUB", an: .person(id), abwesenheit: x) } } }
    }
  }
}
/// Ein Monat einer Person: blau Einsatz, gelb Urlaub, rot krank. Klick trägt eine Abwesenheit ein.
struct PersonMonat: View {
  let m: Datensatz
  @State private var monat = String(heute().prefix(7))
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let von = monat + "-01", bis = monatsEnde(monat), start = montag(von), ein = Set(stand.einsaetze(m.id, von, bis).map { $0.text("datum") }), wochen = tageZwischen(start, bis) / 7 + 1
    VStack(alignment: .leading, spacing: 8) {
      MonatWahl(monat: $monat)
      Grid(horizontalSpacing: 4, verticalSpacing: 4) {
        GridRow { ForEach(0..<7, id: \.self) { Text(wochentag(plusTage(start, $0)).prefix(2)).font(.caption).foregroundStyle(.secondary) } }
        ForEach(0..<wochen, id: \.self) { w in GridRow { ForEach(0..<7, id: \.self) { i in
          let t = plusTage(start, w * 7 + i), a = stand.abwesend(m.id, t), art = a.map { grundArt($0.text("grund")) }, f: Color = a != nil ? (art == "Krank" ? .red : art == "Urlaub" ? .yellow : .purple) : ein.contains(t) ? .blue : .clear, was = a?.text("grund") ?? (ein.contains(t) ? "Einsatz" : "")
          Button { ansicht.oeffneBogen { AbwesenheitBogen(x: a ?? neueAbwesenheit(m.id, t)) } } label: { Text("\(Int(t.suffix(2)) ?? 0)").monospacedDigit().frame(maxWidth: .infinity, minHeight: 26).background(f.opacity(0.28), in: RoundedRectangle(cornerRadius: 5)).contentShape(Rectangle()) }
            .buttonStyle(.plain).opacity(t.hasPrefix(monat) ? 1 : 0.3).disabled(!t.hasPrefix(monat)).help(was).accessibilityLabel(zeile([datumMitTag(t), was]))
        } } }
      }
      HStack(spacing: 12) { ForEach([("Einsatz", Color.blue), ("Urlaub", .yellow), ("Krank", .red), ("Sonstiges", .purple)], id: \.0) { t, f in HStack(spacing: 4) { RoundedRectangle(cornerRadius: 3).fill(f.opacity(0.4)).frame(width: 12, height: 12); Text(t) } } }.font(.caption).foregroundStyle(.secondary)
    }
  }
}
/// Anrufen, WhatsApp und E-Mail zu einer Nummer oder Adresse; leere bleiben weg.
struct KontaktKnoepfe: View {
  let telefon: String; var email = ""; var text = ""
  var body: some View {
    HStack {
      if !telefon.isEmpty { Button("Anrufen", systemImage: "phone") { rufeAn(telefon) }; Button("WhatsApp", systemImage: "message") { whatsapp(telefon, text) } }
      if !email.isEmpty { Button("E-Mail", systemImage: "envelope") { URL(string: "mailto:" + email).map { _ = NSWorkspace.shared.open($0) } } }
    }
  }
}
@MainActor func rufeAn(_ nummer: String) { URL(string: "tel:" + nummer.filter { $0.isNumber || $0 == "+" }).map { _ = NSWorkspace.shared.open($0) } }
