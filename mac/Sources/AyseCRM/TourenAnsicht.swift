import AyseKern
import SwiftUI

struct TourenAnsicht: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    @Bindable var ansicht = ansicht
    let tag = ansicht.tag, l = stand.touren(am: tag), frei = stand.frei(am: tag)
    Geteilt {
      VStack(spacing: 0) {
        HStack {
          Button { ansicht.tag = plusTage(tag, -1) } label: { Label("Voriger Tag", systemImage: "chevron.left").labelStyle(.iconOnly) }
          TagWahl(titel: "Tag", tag: $ansicht.tag).labelsHidden()
          Button { ansicht.tag = plusTage(tag, 1) } label: { Label("Nächster Tag", systemImage: "chevron.right").labelStyle(.iconOnly) }
          Button("Heute") { ansicht.tag = heute() }; Spacer()
        }.padding(10)
        Text(datumMitTag(tag) + (stand.feiertag(tag).isEmpty ? "" : " · " + stand.feiertag(tag))).font(.headline).padding(.bottom, 8)
        List(selection: $ansicht.satz) {
          ForEach(l) { t in
            let h = stand.hinweise(t), wer = team(t).map(stand.maName).joined(separator: ", ")
            VStack(alignment: .leading, spacing: 3) {
              Zeile(titel: stand.tourText(t).isEmpty ? "Neue Tour" : stand.tourText(t), unten: zeile([t.text("kennzeichen"), wer.isEmpty ? "ohne Team" : wer]), marke: t.status == "GEPLANT" || t.status.isEmpty ? nil : (tourStatus.wort(t.status).l, tourStatus.wort(t.status).farbe))
              if let schlimm = h.first(where: { $0.farbe == .rot }) ?? h.first { Text(schlimm.text + (h.count > 1 ? " (+\(h.count - 1))" : "")).font(.caption).modifier(Ampel(farbe: schlimm.farbe)) }
            }.tag(t.id)
          }.onMove { von, nach in if let i = von.first { stand.verschiebe(l[i], um: (nach > i ? nach - 1 : nach) - i) } }
        }.overlay { if l.isEmpty { Leer(titel: "Keine Touren an diesem Tag", bild: "map").allowsHitTesting(false) } }
      }
    } rechts: {
      if let t = ansicht.satz.flatMap({ stand.satz("touren", $0) }) { TourDetail(t: t).id(t.id) }
      else {
        Form {
          Section("Noch frei am \(datumMitTag(tag))") {
            LabeledContent("Personal (\(frei.personal.count))") { Text(frei.personal.map { $0.text("name") }.joined(separator: ", ")).multilineTextAlignment(.trailing) }
            LabeledContent("Fahrzeuge (\(frei.fahrzeuge.count))") { Text(frei.fahrzeuge.map { $0.text("kennzeichen") }.joined(separator: ", ")).multilineTextAlignment(.trailing) }
            if !frei.abwesend.isEmpty { LabeledContent("Abwesend") { Text(frei.abwesend.map { m in "\(m.text("name")) (\(stand.abwesend(m.id, tag)?.text("grund") ?? ""))" }.joined(separator: ", ")).multilineTextAlignment(.trailing) } }
            if !frei.werkstatt.isEmpty { LabeledContent("In der Werkstatt", value: frei.werkstatt.map { $0.text("kennzeichen") }.joined(separator: ", ")) }
          }
          Section { Text("Links eine Tour wählen oder mit + eine anlegen. Reihenfolge durch Ziehen ändern.").foregroundStyle(.secondary) }
        }.formStyle(.grouped)
      }
    }
    .navigationTitle("Touren").onChange(of: tag) { if ansicht.satz.flatMap({ stand.satz("touren", $0) })?.text("datum") != tag { ansicht.satz = nil } }
    .toolbar {
      Menu {
        Button("Rollkarte (PDF) einlesen …") { RollkarteBogen.waehle(ansicht) }
        Button("Aus anderem Tag übernehmen …") { ansicht.oeffneBogen { Uebernehmen(nach: tag) } }
        Button("Freie Plätze automatisch besetzen") { let n = stand.fuelleTeams(tag); ansicht.meldung = n == 0 ? "Es gab nichts zu besetzen – oder niemand Passendes ist frei." : "\(n) Platz\(n == 1 ? "" : "e") besetzt. Bitte prüfen; zurücknehmen mit ⌥⌘Z." }
        Button("Einsatzarten …") { ansicht.oeffneBogen { Einsatzarten() } }
        Divider()
        Button("Begleitscheine drucken …") { ansicht.mitBildern(stand, l.flatMap { stand.ablieferBelege($0) }.filter { $0.text("anzeigename").hasPrefix("Unterschrift") }, pdf: nil) { stand.begleitschein(l, bilder: $0) } }.disabled(l.isEmpty)
        Button("Touren des Monats als CSV …") { ansicht.sichereCsv("Touren_\(tag.prefix(7))", stand.tourenCsv(tag.prefix(7) + "-01", monatsEnde(tag))) }
        Button("Auftraggeber-Bericht des Monats als PDF …") { ansicht.sicherePdf("Auftraggeber-Bericht_\(tag.prefix(7))", stand.auftraggeberBericht(tag.prefix(7) + "-01", monatsEnde(tag)), .quer) }
        Button("Anwesenheitsliste des Monats als PDF …") { ansicht.sicherePdf("Anwesenheit_\(tag.prefix(7))", stand.anwesenheitsliste(String(tag.prefix(7))), .quer) }
      } label: { Label("Plan", systemImage: "ellipsis.circle") }
      Button("Zurücknehmen", systemImage: "arrow.uturn.backward") { if let d = stand.tourRueckgaengig() { ansicht.tag = d } }.disabled(!stand.kannRueckgaengig).help("Letzte Änderung am Tourenplan zurücknehmen (⌥⌘Z)")
      Button("Neue Tour", systemImage: "plus") { ansicht.satz = stand.neueTour(tag) }
    }
  }
}
private struct Uebernehmen: View {
  let nach: String
  @State private var von = ""
  @State private var mitTeam = false
  @Environment(Stand.self) private var stand
  @Environment(\.dismiss) private var zu
  init(nach: String) { self.nach = nach; _von = State(initialValue: plusTage(nach, -7)) }
  var body: some View {
    let n = stand.touren(am: von).count
    Bogen(titel: "Touren übernehmen", knopf: "Übernehmen", gesperrt: n == 0 || von == nach, ok: { stand.uebernimmTouren(von: von, nach: nach, mitTeam: mitTeam); zu() }) {
      TagWahl(titel: "Von", tag: $von); LabeledContent("Auf", value: datumMitTag(nach)); LabeledContent("Touren", value: "\(n)"); Toggle("Auch Team und Fahrzeug", isOn: $mitTeam)
    }
  }
}
private struct Einsatzarten: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  var body: some View {
    Bogen(titel: "Einsatzarten", knopf: "Neue Einsatzart …", ok: { bearbeite(Datensatz(["id": .text(kennung()), "firmaId": .text("")])) }) {
      ForEach(stand.einsatzarten) { a in
        HStack { Text(a.text("name")); Text("\(a.cent("beifahrer")) Beifahrer" + (a.wahr("monteurNoetig") ? " · Monteur nötig" : "")).foregroundStyle(.secondary); Spacer(); Button("Bearbeiten …") { bearbeite(a) } }
      }
    }
  }
  private func bearbeite(_ a: Datensatz) { ansicht.oeffneBogen { SatzBogen("Einsatzart", [Abschnitt("", einsatzartFelder)], a) { stand.merke("einsatzarten", stand.speichereGeaendertes("einsatzarten", vorher: a, $0)) } } }
}

private struct TourDetail: View {
  let t: Datensatz
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  private let felder = [Abschnitt("Tour", [Feld("tourNr", "Tour-Nr."), Feld("name", "Ziel / Bezeichnung"), Feld("uhrzeit", "Ladezeit", .uhr), Feld("notiz", "Hinweis für die Fahrer", .lang)]),
    Abschnitt("Kunde", [Feld("kundeName", "Name"), Feld("kundeTelefon", "Telefon"), Feld("kundeEmail", "E-Mail"), Feld("kundeAdresse", "Adresse")]),
    Abschnitt("Rückmeldung", [Feld("beginn", "Beginn", .uhr), Feld("ende", "Ende", .uhr), Feld("kmStart", "km Beginn", .zahl), Feld("kmEnde", "km Ende", .zahl), Feld("empfaenger", "Empfänger")])]
  var body: some View {
    let e = stand.ergebnis(t), stopps = stand.stopps(t.id), schaeden = stand.schaeden(tour: t)
    Form {
      Section { Kopf(titel: stand.tourText(t).isEmpty ? "Neue Tour" : stand.tourText(t)); Hinweise(l: stand.hinweise(t)) }
      Section("Einsatz") {
        Picker("Auftraggeber", selection: Binding(get: { stand.firma(t.text("auftraggeberId"))?.id ?? "" }, set: { id in aendere { $0.setze("auftraggeberId", id); $0.setze("auftraggeber", stand.firma(id)?.text("name") ?? "") } })) { Text(t.text("auftraggeber").isEmpty || stand.firma(t.text("auftraggeberId")) != nil ? "–" : t.text("auftraggeber") + " (nicht in den Firmen)").tag(""); ForEach(stand.firmen) { Text(stand.firmaName($0.id)).tag($0.id) } }
        Picker("Einsatzart", selection: feld("einsatzart")) { Text("–").tag(""); ForEach(namen(stand.einsatzarten.map { $0.text("name") }, t.text("einsatzart")), id: \.self) { Text($0).tag($0) } }
        let ziele = stand.ziele(t.text("auftraggeberId"), t.text("datum")).map { $0.text("bezeichnung") }
        if !ziele.isEmpty { Picker("Ziel", selection: feld("name")) { Text("–").tag(""); ForEach(namen(ziele, t.text("name")), id: \.self) { Text($0).tag($0) } } }
        Picker("Fahrzeug", selection: feld("kennzeichen")) { Text("–").tag(""); ForEach(namen(stand.fahrzeuge.filter { $0.status != "STILLGELEGT" }.map { $0.text("kennzeichen") }, t.text("kennzeichen")), id: \.self) { Text($0).tag($0) } }
        Picker("Fahrer", selection: feld("fahrerId")) { person(t.text("fahrerId"), fahrer: true) }
        ForEach(0..<min(beifahrerMax, beifahrer(t).count + 1), id: \.self) { i in
          Picker("Beifahrer \(i + 1)", selection: Binding(get: { let b = beifahrer(t); return i < b.count ? b[i] : "" }, set: { w in aendere { x in var b = beifahrer(x); if i < b.count { b[i] = w } else { b.append(w) }; x.setze("beifahrerIds", b.filter { !$0.isEmpty }.joined(separator: ",")) } })) { person(i < beifahrer(t).count ? beifahrer(t)[i] : "", fahrer: false) }
        }
        Picker("Status", selection: Binding(get: { tourStatus.wort(t.status).k }, set: { stand.setzeTourStatus(t, $0) })) { ForEach(tourStatus) { Text($0.l).tag($0.k) } }
      }
      FelderAnzeige(abschnitte: felder, d: t)
      Section("Stopps (\(stopps.count))") {
        ForEach(stopps) { s in
          HStack {
            Zeile(titel: "\(s.cent("reihenfolge")). " + (s.text("kundeName").isEmpty ? stoppArten.text(s.text("art")) : s.text("kundeName")), rechts: s.text("zeitfenster"), unten: zeile([s.text("adresse"), s.cent("betragCent") > 0 ? "Nachnahme " + geld(s.cent("betragCent")) : "", s.text("empfaenger").isEmpty ? "" : "angenommen von " + s.text("empfaenger")]), marke: s.status == "ERLEDIGT" ? ("erledigt", .gruen) : nil)
            Menu {
              Button("Bearbeiten …") { bearbeite(s) }; if s.status != "ERLEDIGT" { Button("Abliefern …") { ansicht.oeffneBogen { AbliefernBogen(t: t, stopp: s) } }; Button("Als erledigt markieren") { stand.erledigeStopp(s, empfaenger: s.text("empfaenger")) } }
              Button("Nach oben") { stand.verschiebeStopp(s, um: -1) }; Button("Nach unten") { stand.verschiebeStopp(s, um: 1) }; Button("Löschen", role: .destructive) { ansicht.frage("Stopp löschen?", s.text("kundeName"), "Löschen") { stand.loescheStopp(s) } }
            } label: { Label("Stopp \(s.cent("reihenfolge"))", systemImage: "ellipsis").labelStyle(.iconOnly) }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
          }
        }
        if stand.stoppSumme(t.id) > 0 { LabeledContent("Nachnahme gesamt", value: geld(stand.stoppSumme(t.id))) }
        HStack { Button("Stopp hinzufügen …", systemImage: "plus") { bearbeite(stand.neuerStopp(t)) }; Button("Rollkarte …") { RollkarteBogen.waehle(ansicht, tour: t.id) }.help("Stopps aus einem Rollkarten-PDF übernehmen"); if let u = stand.stoppRoute(t.id) { Button("Route in Google Maps") { NSWorkspace.shared.open(u) }.help("Übergibt die Adressen der offenen Stopps an Google Maps") } }
      }
      Section("Ergebnis") {
        LabeledContent("Erlös (netto)") { VStack(alignment: .trailing) { Text(geld(e.erloes)); Text(e.quelle).font(.caption).foregroundStyle(.secondary) } }
        LabeledContent("Kosten", value: geld(e.kosten)).help("Personal \(geld(e.personal)), Fahrzeug \(geld(e.fahrzeug)), Schäden \(geld(e.schaeden)), Gemeinkosten \(geld(e.gemein))"); LabeledContent("Deckungsbeitrag") { Text(geld(e.db)).bold().foregroundStyle(e.db < 0 ? Farbe.rot.farbe : .primary) }
        if let b = stand.beleg(t.text("belegId")) { LabeledContent("Abgerechnet mit") { Button(b.nummer) { ansicht.zeigeBeleg(b) }.buttonStyle(.link) } }
      }.monospacedDigit()
      Section("Schäden") {
        ForEach(schaeden) { f in Button { ansicht.zeige(.faelle, f.id) } label: { Zeile(titel: "Fall \(f.text("fallnummer"))", unten: stand.anzeigeName(f), marke: (fallStatus.wort(f.status).l, fallStatus.wort(f.status).farbe)) }.buttonStyle(.plain) }
        Button("Schaden melden …") { ansicht.oeffneBogen { FallBogen(f: stand.neuerFall(tour: t)) } }
      }
      AnlagenTeil(id: t.id)
    }.formStyle(.grouped)
    .safeAreaInset(edge: .bottom) {
      HStack {
        Menu("Mehr") {
          Button("Nach oben") { stand.verschiebe(t, um: -1) }; Button("Nach unten") { stand.verschiebe(t, um: 1) }; Button("Freie Plätze besetzen") { stand.fuelleTeams(t.text("datum"), [t.id]) }; Button("Begleitschein drucken …") { ansicht.mitBildern(stand, unterschriften([t]), pdf: nil) { stand.begleitschein([t], bilder: $0) } }
          Divider(); Button("Tour abliefern …") { ansicht.oeffneBogen { AbliefernBogen(t: t) } }
          Button("Ablieferungsnachweis drucken …") { ansicht.mitBildern(stand, stand.ablieferBelege(t), pdf: nil) { stand.nachweisHtml(t, bilder: $0) } }
          Button("Ablieferungsnachweis als PDF …") { ansicht.mitBildern(stand, stand.ablieferBelege(t), pdf: "Ablieferungsnachweis_\(t.text("datum"))_\(stand.tourText(t))") { stand.nachweisHtml(t, bilder: $0) } }
          Divider(); Button("Tour löschen …", role: .destructive) { ansicht.frage("Tour löschen?", "Lässt sich mit ⌥⌘Z zurücknehmen; gelöschte Stopps kommen dabei nicht zurück.", "Löschen") { ansicht.satz = nil; stand.loescheTour(t) } }
        }.fixedSize()
        Spacer()
        if !t.text("gesendetAn").isEmpty { let ok = stand.bestaetigungen(t); Text("Gesendet an \(t.text("gesendetAn"))" + (ok.isEmpty ? "" : " · \(ok.filter(\.da).count) von \(ok.count) bestätigt")).help(ok.map { "\($0.name): \($0.text)" }.joined(separator: "\n")).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
        Button("An Team senden …") { ansicht.oeffneBogen { TourSenden(id: t.id) } }
        Button("Angaben bearbeiten …") { ansicht.oeffneBogen { SatzBogen("Tour", felder, t) { stand.speichereTour(stand.speichereGeaendertes("touren", vorher: t, $0)) } } }.buttonStyle(.borderedProminent)
      }.padding(12).background(.bar)
    }
  }
  private func unterschriften(_ l: [Datensatz]) -> [Datensatz] { l.flatMap { stand.ablieferBelege($0) }.filter { $0.text("anzeigename").hasPrefix("Unterschrift") } }
  private func bearbeite(_ s: Datensatz) { ansicht.oeffneBogen { SatzBogen("Stopp \(s.cent("reihenfolge"))", [Abschnitt("", stoppFelder)], s) { stand.merke("stopps", stand.speichereGeaendertes("stopps", vorher: s, $0)) } } }
  private func aendere(_ los: (inout Datensatz) -> Void) { guard let alt = stand.satz("touren", t.id) else { return }; var n = alt; los(&n); if n != alt { stand.speichereTour(n) } }
  private func feld(_ k: String) -> Binding<String> { Binding(get: { t.text(k) }, set: { w in aendere { $0.setze(k, w) } }) }
  private func namen(_ l: [String], _ jetzt: String) -> [String] { l.contains(jetzt) || jetzt.isEmpty ? l : [jetzt] + l }
  @ViewBuilder private func person(_ jetzt: String, fahrer: Bool) -> some View {
    let belegt = Set(stand.touren(am: t.text("datum")).filter { $0.id != t.id }.flatMap(team)), l = stand.aktivesPersonal.filter { !fahrer || stand.kannFahren($0) || $0.id == jetzt }
    Text("–").tag("")
    if !jetzt.isEmpty, !l.contains(where: { $0.id == jetzt }) { Text(stand.maName(jetzt).isEmpty ? "(gelöscht)" : stand.maName(jetzt)).tag(jetzt) }
    ForEach(l) { m in Text(m.text("name") + (stand.abwesend(m.id, t.text("datum")).map { " – " + $0.text("grund") } ?? (belegt.contains(m.id) ? " – eingeplant" : ""))).tag(m.id) }
  }
}
struct TourSenden: View {
  let id: String
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  @State private var an: Set<String> = []
  var body: some View {
    let t = stand.satz("touren", id) ?? Datensatz([:]), text = stand.tourNachricht(t, an: ""), leute = team(t).compactMap(stand.mitarbeiter)
    Bogen(titel: "Tour an das Team senden", knopf: "Als gesendet merken", gesperrt: an.isEmpty, breite: 600, ok: { stand.merkeVersand(t, an: leute.filter { an.contains($0.id) }.map(stand.vorname)); zu() }) {
      Text(text).textSelection(.enabled).font(.callout)
      Section("Empfänger") {
        if leute.isEmpty { Text("Noch niemand eingeteilt.") }
        ForEach(leute) { m in
          let bestaetigt = stand.bestaetigungen(t).first { $0.name == m.text("name") }
          HStack {
            Toggle(m.text("name"), isOn: Binding(get: { an.contains(m.id) }, set: { if $0 { an.insert(m.id) } else { an.remove(m.id) } })).toggleStyle(.checkbox)
            if let bestaetigt { Text(bestaetigt.text).font(.caption).foregroundStyle(bestaetigt.da ? Farbe.gruen.farbe : .secondary) }; Spacer()
            SendeKnoepfe(telefon: m.text("telefon"), text: stand.tourNachricht(t, an: m.id)) { an.insert(m.id) }
          }
        }
        Button("Text kopieren") { ansicht.kopiere(text) }
      }
      if stand.kannBestaetigen { Text("Der Link in der Nachricht zeigt dir hier, wer die Tour gelesen hat. WhatsApp und Nachrichten enthalten je Person ihren eigenen Link.").font(.caption).foregroundStyle(.secondary) }
      Text("Häkchen = verschickt. Ändert sich die Tour danach, weist die App darauf hin.").font(.caption).foregroundStyle(.secondary)
    }.frame(maxHeight: 700).onAppear { _ = stand.mitFahrerCode(t) }
  }
}
