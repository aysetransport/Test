import AyseKern
import SwiftUI

struct PersonalAnsicht: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @State private var alle = false
  var body: some View {
    @Bindable var ansicht = ansicht
    let l = (alle ? stand.personal : stand.aktivesPersonal).filter { m in ansicht.suche.isEmpty || [m.text("name"), m.text("telefon"), m.text("personalnummer")].contains { $0.localizedCaseInsensitiveContains(ansicht.suche) } }
    Geteilt {
      List(selection: $ansicht.satz) {
        Picker("Anzeigen", selection: $alle) { Text("Aktiv").tag(false); Text("Alle").tag(true) }.pickerStyle(.segmented).labelsHidden().selectionDisabled()
        ForEach(l) { m in let s = stand.tagesstatus(m), f = stand.fristen(mitarbeiter: m).first { $0.tage <= fristVorlauf }; Zeile(titel: m.text("name"), unten: zeile([maRollen.wort(m.text("rolle")).l, f.map { $0.titel + " " + $0.text } ?? ""]), marke: (s.text, s.farbe)).tag(m.id) }
      }.overlay { if l.isEmpty { Leer(titel: "Kein Personal", bild: "person.2").allowsHitTesting(false) } }
    } rechts: { if let m = ansicht.satz.flatMap(stand.mitarbeiter) { MaDetail(m: m).id(m.id) } else { Leer(titel: "Niemand ausgewählt", bild: "person.2") } }
    .searchable(text: $ansicht.suche, prompt: "Name, Telefon, Personalnummer").navigationTitle("Personal")
    .toolbar {
      Menu {
        Button("Fahrerkarten einlesen …") { FahrerkartenBogen.waehle(stand, ansicht) }
        Button("Personal-Datei einlesen …") { PersonalImportBogen.waehle(stand, ansicht) }
        Button("Doppelte suchen …") { ansicht.oeffneBogen { DoppelteBogen() } }
        Divider(); Button("Personal als CSV …") { ansicht.sichereCsv("Personal_\(heute())", stand.personalCsv()) }
      } label: { Label("Weitere Aktionen", systemImage: "ellipsis.circle") }
      Button("Neu", systemImage: "plus") { ansicht.oeffneBogen { MaBogen(m: Datensatz(["id": .text(kennung()), "aktiv": .bool(true), "rolle": .text("BEIDES")])) } }
    }
  }
}
private struct MaBogen: View {
  let m: Datensatz
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    SatzBogen(m.text("name").isEmpty ? "Neue Person" : m.text("name"), mitarbeiterFelder.filter { stand.istAdmin || $0.titel != "Lohn" }, m) { n in
      if let d = stand.mitarbeiterNamens(n.text("name")), d.id != m.id { ansicht.meldung = "Den Namen „\(d.text("name"))“ gibt es schon. Bitte einen Zusatz ergänzen, sonst verwechselt die Tourenplanung die beiden."; return }
      stand.speichereMitarbeiter(stand.speichereGeaendertes("mitarbeiter", vorher: m, n)); ansicht.satz = m.id
    }
  }
}
private struct MaDetail: View {
  let m: Datensatz
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @State private var zeitraum = Zeitraum.monat
  var body: some View {
    let g = zeitraum.grenzen(), a = stand.auswertung(m, g.von, g.bis), u = stand.urlaubskonto(m), s = stand.tagesstatus(m)
    Form {
      Section { Kopf(titel: m.text("name"), marke: (s.text, s.farbe)); ForEach(stand.fristen(mitarbeiter: m).filter { $0.tage <= fristVorlauf }) { f in Label("\(f.titel): \(f.text)", systemImage: "calendar.badge.exclamationmark").foregroundStyle(f.farbe.farbe) } }
      Section("Auswertung") {
        Picker("Zeitraum", selection: $zeitraum) { ForEach(Zeitraum.allCases) { Text($0.rawValue).tag($0) } }
        Kacheln { Kachel(titel: "Einsatztage", wert: "\(a.tage)"); Kachel(titel: "Touren", wert: "\(a.touren)"); Kachel(titel: "Krank", wert: "\(a.krank)"); Kachel(titel: "Schäden", wert: "\(a.schaeden.count)") }
        LabeledContent("Urlaub \(heute().prefix(4))", value: "\(u.genommen) genommen, \(u.geplant) geplant, \(u.rest) von \(u.anspruch) übrig")
        if let k = stand.ueberstundenkonto(m) { LabeledContent("Überstundenkonto", value: stdText(k)) }
        if stand.istAdmin, a.kostenCent > 0 { LabeledContent("Lohnkosten", value: geld(a.kostenCent) + (a.kostenProTag.map { " · \(geld($0)) je Tag" } ?? "")) }
      }
      Section("Abwesenheiten") {
        ForEach(stand.abwesenheiten(m.id).prefix(20)) { x in
          eintrag(Zeile(titel: x.text("grund"), rechts: datumText(x.text("von")) + (x.text("bis").isEmpty || x.text("bis") == x.text("von") ? "" : " – " + datumText(x.text("bis"))), unten: x.text("notiz")), { abwesenheit(x) }) { stand.entferne("abwesenheiten", x) }
        }
        Button("Abwesenheit eintragen …", systemImage: "plus") { abwesenheit(Datensatz(["id": .text(kennung()), "mitarbeiterId": .text(m.id), "grund": .text("Urlaub"), "von": .text(heute()), "bis": .text(heute())])) }
      }
      FelderAnzeige(abschnitte: mitarbeiterFelder.filter { stand.istAdmin || $0.titel != "Lohn" }, d: m, ohne: ["name"])
      Section("Personalakte") {
        ForEach(stand.personalakte(m.id)) { x in
          let geldText = zeile([x.cent("bruttoCent") > 0 ? "brutto " + geld(x.cent("bruttoCent")) : "", x.cent("nettoCent") > 0 ? "netto " + geld(x.cent("nettoCent")) : ""])
          eintrag(Zeile(titel: personalEintraege.text(x.art), rechts: datumText(x.text("datum")), unten: zeile([geldText, x.text("text")])), { akte(x) }) { stand.entferne("personaleintraege", x) }
        }
        Menu { ForEach(personalEintraege.filter { stand.istAdmin || $0.k != "LOHN" }) { a in Button(a.l) { akte(Datensatz(["id": .text(kennung()), "mitarbeiterId": .text(m.id), "art": .text(a.k), "datum": .text(a.k == "LOHN" ? heute().prefix(7) + "-01" : heute())])) } } } label: { Label("Eintrag hinzufügen", systemImage: "plus") }.fixedSize()
      }
      NachweisTeil(m: m)
      if !m.text("fahrerkarteNr").isEmpty || !stand.letzteAuslesung(m.id).isEmpty || stand.kannFahren(m) { FahrerkartenTeil(m: m) }
      if !a.schaeden.isEmpty { Section("Schäden im Zeitraum") { ForEach(a.schaeden) { f in Button("Fall \(f.text("fallnummer")) · \(stand.anzeigeName(f))") { ansicht.zeige(.faelle, f.id) }.buttonStyle(.link) } } }
      AnlagenTeil(id: m.id, arten: personalDokumente.filter { stand.istAdmin || $0 != "Lohnabrechnung" })
    }.formStyle(.grouped)
    .safeAreaInset(edge: .bottom) {
      HStack {
        Menu("Mehr") {
          Button("Zusammenführen …") { ansicht.oeffneBogen { ZusammenBogen(a: m) } }
          Divider()
          Button("Löschen …", role: .destructive) { ansicht.frage("„\(m.text("name"))“ löschen?", "Personalakte, Zeiten und Abwesenheiten werden auf allen Geräten gelöscht. Wer nur ausscheidet, bekommt besser ein Austrittsdatum.", "Löschen") { ansicht.satz = nil; stand.loescheMitarbeiter(m) } }
        }.fixedSize()
        Spacer(); Button("Wochenplan …") { ansicht.oeffneBogen { TextBogen(titel: "Wochenplan", text: stand.wochenplanText(m), telefon: m.text("telefon")) } }; Button("Zeiten") { ansicht.zeige(.zeiten, m.id) }; Button("Bearbeiten …") { ansicht.oeffneBogen { MaBogen(m: m) } }.buttonStyle(.borderedProminent)
      }.padding(12).background(.bar)
    }
  }
  private func eintrag(_ z: Zeile, _ auf: @escaping () -> Void, _ weg: @escaping () -> Void) -> some View {
    HStack { Button(action: auf) { z }.buttonStyle(.plain); Button { ansicht.frage("Eintrag löschen?", z.titel + " " + z.rechts, "Löschen", weg) } label: { Label("Löschen", systemImage: "trash").labelStyle(.iconOnly) }.buttonStyle(.borderless) }
  }
  private func akte(_ x: Datensatz) { ansicht.oeffneBogen { SatzBogen(personalEintraege.text(x.art), [Abschnitt(m.text("name"), x.art == "LOHN" ? lohnFelder : personalEintragFelder)], x) { stand.speicherePersonalEintrag(stand.speichereGeaendertes("personaleintraege", vorher: x, $0)) } } }
  private func abwesenheit(_ x: Datensatz) {
    ansicht.oeffneBogen {
      SatzBogen("Abwesenheit: " + m.text("name"), [Abschnitt("", abwesenheitFelder)], x) { stand.speichereAbwesenheit(stand.speichereGeaendertes("abwesenheiten", vorher: x, $0)) } zusatz: { $d in
        Picker("Grund", selection: Binding(get: { d.text("grund") }, set: { d.setze("grund", $0) })) { ForEach(abwesenheitGruende + (abwesenheitGruende.contains(d.text("grund")) ? [] : [d.text("grund")]), id: \.self) { Text($0).tag($0) } }
        Hinweise(l: stand.abwesenheitHinweise(m.id, d.text("von"), d.text("bis").isEmpty ? d.text("von") : d.text("bis")))
      }
    }
  }
}

struct ZeitenAnsicht: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @State private var monat = String(heute().prefix(7))
  var body: some View {
    @Bindable var ansicht = ansicht
    let l = stand.zeitPersonal(monat)
    Geteilt {
      VStack(spacing: 0) {
        MonatWahl(monat: $monat).padding(10)
        List(selection: $ansicht.satz) {
          ForEach(l) { p in
            let z = stand.zeitMonat(p, monat)
            Zeile(titel: p.text("name"), rechts: stdText(z.summe), unten: zeile([z.ueber.map { "Saldo " + stdText($0) } ?? "", z.entwuerfe > 0 ? "\(z.entwuerfe) Entwürfe" : "", z.ohneZeit > 0 ? "\(z.ohneZeit) Tage ohne Zeit" : ""]), marke: z.verstoesse > 0 ? ("\(z.verstoesse) Verst\(z.verstoesse == 1 ? "oß" : "öße")", .rot) : nil).tag(p.id)
          }
        }
      }
    } rechts: { if let m = ansicht.satz.flatMap(stand.mitarbeiter) { detail(m) } else { Leer(titel: "Niemand ausgewählt", bild: "clock") } }
    .navigationTitle("Zeiten")
    .toolbar {
      DruckMenue(titel: "Stundenzettel", name: "Stundenzettel_\(monat)") { stand.stundenzettelHtml(ansicht.satz.flatMap(stand.mitarbeiter).map { [$0] } ?? l, monat) }
      Button("Excel", systemImage: "tablecells.badge.ellipsis") { let p = ansicht.satz.flatMap(stand.mitarbeiter).map { [$0] } ?? l; ansicht.sichere("Zeiten_\(monat).xlsx", .xlsx) { stand.zeitenXlsx(p, monat) } }.help("Arbeitszeiten als Excel-Mappe")
      Button("Lohnbüro-CSV", systemImage: "tablecells") { ansicht.sichereCsv("Lohnbuero_\(monat)", stand.lohnbueroCsv(monat)) }
    }
  }
  private func detail(_ m: Datensatz) -> some View {
    let z = stand.zeitMonat(m, monat)
    return Form {
      Section {
        Kacheln { Kachel(titel: "Arbeitszeit", wert: stdText(z.summe)); Kachel(titel: "Soll", wert: stdText(z.soll)); Kachel(titel: "Saldo", wert: stdText(z.ueber), farbe: (z.ueber ?? 0) < 0 ? Farbe.rot.farbe : .primary); Kachel(titel: "Arbeitstage", wert: "\(z.arbeitstage)") }
        LabeledContent("Sonntag / Feiertag / Nacht", value: [z.sonntag, z.feiertag, z.nacht].map { stdText($0) }.joined(separator: " / ")); LabeledContent("Tage mit Verpflegungspauschale", value: "\(z.vmaTage) (\(geld(z.vmaTage * vmaCent)))")
        if stand.istAdmin, let c = z.lohn { LabeledContent("Lohn (Stunden × Stundenlohn)", value: geld(c)) }
        if z.unterMindestlohn { Label("Stundenlohn liegt unter dem Mindestlohn", systemImage: "exclamationmark.triangle.fill").foregroundStyle(Farbe.rot.farbe) }
        ForEach(z.wochenUeber48, id: \.self) { Label("Mehr als 48 Stunden: \($0)", systemImage: "exclamationmark.triangle.fill").foregroundStyle(Farbe.rot.farbe) }
        HStack {
          Button("Entwürfe aus dem Tourenplan") { let n = stand.zeitEntwuerfe(m, monat); if n == 0 { ansicht.meldung = "Für alle Einsatztage gibt es schon Zeiten." } }.help("Legt für Einsatztage ohne Zeit einen Entwurf an. Er zählt erst, wenn du ihn geprüft und gesichert hast.")
          Button("Zeit eintragen …", systemImage: "plus") { bearbeite(m, neu(m, monat == String(heute().prefix(7)) ? heute() : monat + "-01")) }
        }
      }
      Section("Tage") {
        ForEach(z.tage.filter { !$0.eintraege.isEmpty || $0.tour || !$0.abwesend.isEmpty || !$0.feiertag.isEmpty }) { t in
          VStack(alignment: .leading, spacing: 4) {
            HStack { Text(datumMitTag(t.datum)).fontWeight(.medium); Text(zeile([t.feiertag, t.abwesend, t.tour ? "Tour" : ""])).foregroundStyle(.secondary); Spacer(); if t.min > 0 { Text(stdText(t.min)).monospacedDigit() } else if t.tour, t.eintraege.isEmpty { Button("Eintragen …") { bearbeite(m, neu(m, t.datum)) } } }
            ForEach(t.eintraege) { x in
              HStack {
                Text("\(x.text("beginn")) – \(x.text("ende"))").monospacedDigit(); Text(zeile(["Pause \(x.cent("pauseMin")) min", zeitArten.wort(x.art).l, x.text("notiz")])).foregroundStyle(.secondary).lineLimit(1); Spacer()
                if !zeitZaehlt(x) { Marke(marke: ("Entwurf", .gelb)); Button("Bestätigen") { stand.speichereZeit(x) } }
                Button("Ändern …") { bearbeite(m, x) }
                Button { ansicht.frage("Zeit löschen?", datumMitTag(t.datum), "Löschen") { stand.entferne("zeiten", x) } } label: { Label("Löschen", systemImage: "trash").labelStyle(.iconOnly) }.buttonStyle(.borderless)
              }.font(.callout)
            }
            Hinweise(l: t.hinweise)
          }.padding(.vertical, 2)
        }
      }
    }.formStyle(.grouped)
  }
  private func neu(_ m: Datensatz, _ tag: String) -> Datensatz { Datensatz(["id": .text(kennung()), "mitarbeiterId": .text(m.id), "datum": .text(tag), "beginn": .text(stand.einstellung("tagesbeginn", "07:00")), "ende": .text(""), "pauseMin": .zahl(30), "art": .text("ARBEIT"), "quelle": .text("ERFASST")]) }
  private func bearbeite(_ m: Datensatz, _ x: Datensatz) {
    ansicht.oeffneBogen {
      SatzBogen("Arbeitszeit: " + m.text("name"), [Abschnitt("", [Feld("datum", "Datum", .datum, pflicht: true), Feld("beginn", "Beginn", .uhr, pflicht: true), Feld("ende", "Ende", .uhr, pflicht: true), Feld("pauseMin", "Pause in Minuten", .zahl), Feld("art", "Art", .wahl(zeitArten)), Feld("notiz", "Notiz")])], x) { stand.speichereZeit(stand.speichereGeaendertes("zeiten", vorher: x, $0)) }
    }
  }
}
