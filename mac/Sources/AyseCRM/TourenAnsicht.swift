import AyseKern
import SwiftUI

struct TourenAnsicht: View {
  enum Art: String, CaseIterable { case tag = "Tag", woche = "Woche", personal = "Personal-Woche" }
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @State private var art = Art.tag
  var body: some View {
    let tag = ansicht.tag, l = stand.touren(am: tag)
    Group { if art == .tag { plan } else { WochenplanTabelle(personal: art == .personal) { ansicht.tag = $0; art = .tag } } }
    .navigationTitle("Touren").onChange(of: tag) { if ansicht.satz.flatMap({ stand.satz("touren", $0) })?.text("datum") != tag { ansicht.satz = nil } }
    .onChange(of: ansicht.satz) { if ansicht.satz != nil { art = .tag } }
    .toolbar {
      Picker("Ansicht", selection: $art) { ForEach(Art.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
      Button("An alle senden", systemImage: "paperplane") { ansicht.oeffneBogen { ReiheSenden(titel: "Touren \(datumText(tag)) an alle", l: stand.tagesSendungen(tag), csv: "Touren_\(tag)") } }.disabled(l.isEmpty).help("Jeder Person ihre eigene Tour schicken")
      Menu {
        Button("Rollkarte (PDF) einlesen …") { RollkarteBogen.waehle(ansicht) }
        Button("Aus anderem Tag übernehmen …") { ansicht.oeffneBogen { Uebernehmen(nach: tag, von: stand.letzterTourtag(vor: tag)) } }
        Button("Teams auffüllen …") { ansicht.oeffneBogen { Auffuellen(tag: tag, wahl: Set(l.filter { t in stand.hinweise(t).contains { $0.text.contains("fehl") } }.map(\.id))) } }.disabled(l.isEmpty)
        Button("Einsatzarten …") { ansicht.oeffneBogen { Einsatzarten() } }
        Divider()
        Button("Tagesplan drucken …") { Drucker.drucken(stand.tagesplanHtml(tag), .quer) }.disabled(l.isEmpty)
        Button("Tagesplan als PDF …") { ansicht.sicherePdf("Tourenplan_\(tag)", stand.tagesplanHtml(tag), .quer) }.disabled(l.isEmpty)
        Button("Tagestouren für die Fahrer als PDF …") { ansicht.sicherePdf("Tagestouren_\(tag)", stand.tagesplanHtml(tag, schmal: true), .schmal) }.disabled(l.isEmpty)
        Button("Begleitscheine drucken …") { let l = l.filter { $0.status != "STORNIERT" }; ansicht.mitBildern(stand, l.flatMap { stand.ablieferBelege($0) }.filter { $0.text("anzeigename").hasPrefix("Unterschrift") }, pdf: nil) { stand.begleitschein(l, bilder: $0) } }.disabled(l.isEmpty)
        Divider()
        Button("Berichte …") { ansicht.oeffneBogen { Berichte(tag: tag) } }
      } label: { Label("Plan", systemImage: "ellipsis.circle") }
      Button("Zurücknehmen", systemImage: "arrow.uturn.backward") { if let d = stand.tourRueckgaengig() { ansicht.tag = d } }.disabled(!stand.kannRueckgaengig).help("Letzte Änderung am Tourenplan zurücknehmen (⌥⌘Z)")
      Button("Neue Tour", systemImage: "plus") { art = .tag; ansicht.satz = stand.neueTour(tag) }
    }
  }
  private var plan: some View {
    @Bindable var ansicht = ansicht
    let tag = ansicht.tag, l = stand.touren(am: tag), frei = stand.frei(am: tag), vorschlaege = stand.tourVorschlaege(tag)
    return Geteilt {
      VStack(spacing: 0) {
        HStack {
          Button { ansicht.tag = plusTage(tag, -1) } label: { Label("Voriger Tag", systemImage: "chevron.left").labelStyle(.iconOnly) }
          TagWahl(titel: "Tag", tag: $ansicht.tag).labelsHidden()
          Button { ansicht.tag = plusTage(tag, 1) } label: { Label("Nächster Tag", systemImage: "chevron.right").labelStyle(.iconOnly) }
          Button("Heute") { ansicht.tag = heute() }; Spacer()
        }.padding(10)
        Text(datumMitTag(tag) + (stand.feiertag(tag).isEmpty ? "" : " · " + stand.feiertag(tag))).font(.headline)
        Text("\(l.count) Tour\(l.count == 1 ? "" : "en") · \(Set(l.flatMap(team)).count) Personal").font(.caption).foregroundStyle(.secondary).padding(.bottom, 8)
        List(selection: $ansicht.satz) {
          ForEach(l) { t in
            let h = stand.hinweise(t), wer = team(t).map(stand.maName).joined(separator: ", ")
            VStack(alignment: .leading, spacing: 3) {
              Zeile(titel: stand.tourText(t).isEmpty ? "Neue Tour" : stand.tourText(t), unten: zeile([t.text("kennzeichen"), wer.isEmpty ? "ohne Team" : wer]), marke: t.status == "GEPLANT" || t.status.isEmpty ? nil : (tourStatus.wort(t.status).l, tourStatus.wort(t.status).farbe))
              if let schlimm = h.first(where: { $0.farbe == .rot }) ?? h.first { Text(schlimm.text + (h.count > 1 ? " (+\(h.count - 1))" : "")).font(.caption).modifier(Ampel(farbe: schlimm.farbe)) }
            }.tag(t.id).contextMenu { TourAktionen(t: t) }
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
          if l.isEmpty, let letzter = stand.letzterTourtag(vor: tag) { Section { Button("Plan vom \(datumMitTag(letzter)) übernehmen (mit Team)") { stand.uebernimmTouren(von: letzter, nach: tag, mitTeam: true) } } }
          if !vorschlaege.isEmpty {
            Section("Wiederkehrend am \(wochentag(tag))") {
              ForEach(vorschlaege) { v in HStack { Zeile(titel: zeile([v.t.text("kennzeichen"), stand.auftraggeberName(v.t).isEmpty ? v.t.text("name") : stand.auftraggeberName(v.t)]), unten: zeile([v.t.text("einsatzart"), v.t.text("uhrzeit"), "\(v.wochen)× in 8 Wochen"])); Button("Übernehmen") { stand.kopiereTour(v.t, auf: tag) } } }
            }
          }
          Section { Text("Links eine Tour wählen oder mit + eine anlegen. Reihenfolge durch Ziehen ändern, Rechtsklick zeigt weitere Aktionen.").foregroundStyle(.secondary) }
        }.formStyle(.grouped)
      }
    }
  }
}
private struct Uebernehmen: View {
  let nach: String
  @State private var von = ""
  @State private var mitTeam = true
  @Environment(Stand.self) private var stand
  @Environment(\.dismiss) private var zu
  init(nach: String, von: String?) { self.nach = nach; _von = State(initialValue: von ?? plusTage(nach, -7)) }
  var body: some View {
    let n = stand.touren(am: von).count, da = stand.touren(am: nach).count, belegt = stand.belegteTouren(am: nach)
    Bogen(titel: "Touren übernehmen", knopf: "Übernehmen", gesperrt: n == 0 || von == nach, ok: { stand.uebernimmTouren(von: von, nach: nach, mitTeam: mitTeam); zu() }) {
      TagWahl(titel: "Von", tag: $von); LabeledContent("Auf", value: datumMitTag(nach)); LabeledContent("Touren", value: "\(n)"); Toggle("Auch das Team (ohne Abwesende)", isOn: $mitTeam)
      if da > 0 { Label("Ersetzt \(da) geplante Tour\(da == 1 ? "" : "en")" + (belegt > 0 ? ", davon \(belegt) mit Rechnung, Stopps oder Schadensfall" : "") + ". Zurücknehmen mit ⌥⌘Z.", systemImage: "exclamationmark.triangle").foregroundStyle((belegt > 0 ? Farbe.rot : .gelb).farbe).font(.callout) }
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
        HStack { Text(a.text("name")); Text("\(a.cent("beifahrer")) Beifahrer" + (a.wahr("monteurNoetig") ? " · Monteur nötig" : "")).foregroundStyle(.secondary); Spacer(); Button("Bearbeiten …") { bearbeite(a) }; Button("Löschen", systemImage: "trash") { stand.entferne("einsatzarten", a) }.labelStyle(.iconOnly) }
      }
    }
  }
  private func bearbeite(_ a: Datensatz) { ansicht.oeffneBogen { SatzBogen("Einsatzart", [Abschnitt("", einsatzartFelder)], a) { stand.merke("einsatzarten", stand.speichereGeaendertes("einsatzarten", vorher: a, $0)) } } }
}

private struct TourDetail: View {
  let t: Datensatz
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  private let kunde = [Feld("kundeName", "Name"), Feld("kundeTelefon", "Telefon"), Feld("kundeEmail", "E-Mail"), Feld("kundeAdresse", "Adresse"), Feld("zeitfenster", "Zeitfenster", hilfe: "z. B. 8–12 Uhr")]
  private let rueck = [Feld("beginn", "Beginn", .uhr), Feld("ende", "Ende", .uhr), Feld("kmStart", "km Beginn", .zahl), Feld("kmEnde", "km Ende", .zahl), Feld("empfaenger", "Empfänger")]
  var body: some View {
    let e = stand.ergebnis(t), stopps = stand.stopps(t.id), schaeden = stand.schaeden(tour: t)
    Form {
      Section { Kopf(titel: stand.tourText(t).isEmpty ? "Neue Tour" : stand.tourText(t)); Hinweise(l: stand.hinweise(t)) }
      Section("Tour") {
        direkt(Feld("tourNr", "Tour-Nr.")); direkt(Feld("name", "Ziel / Bezeichnung")); direkt(Feld("uhrzeit", "Ladezeit", .uhr)); direkt(Feld("notiz", "Hinweis für die Fahrer", .lang))
      }
      Section("Einsatz") {
        Picker("Auftraggeber", selection: Binding(get: { stand.firma(t.text("auftraggeberId"))?.id ?? "" }, set: { id in if id == frei { freitext("Auftraggeber", "Unbekannte Firmen werden im CRM angelegt.") { let m = stand.setzeAuftraggeber(t, $0); if !m.isEmpty { ansicht.meldung = m } }; return }; if stand.firmaWeg(t), let f = stand.firma(id) { let m = stand.setzeAuftraggeber(t, f.text("name")); if !m.isEmpty { ansicht.meldung = m }; return }; aendere { $0.setze("auftraggeberId", id); $0.setze("auftraggeber", stand.firma(id)?.text("name") ?? "") } })) { Text(t.text("auftraggeber").isEmpty || stand.firma(t.text("auftraggeberId")) != nil ? "–" : t.text("auftraggeber") + " (nicht in den Firmen)").tag(""); ForEach(stand.firmen) { Text(stand.firmaName($0.id)).tag($0.id) }; Text("Anderer Name …").tag(frei) }
        Picker("Einsatzart", selection: feld("einsatzart")) { Text("–").tag(""); ForEach(namen(stand.einsatzarten.map { $0.text("name") }, t.text("einsatzart")), id: \.self) { Text($0).tag($0) } }
        let ziele = stand.ziele(t.text("auftraggeberId"), t.text("datum")).map { $0.text("bezeichnung") }
        if !ziele.isEmpty { Picker("Ziel aus der Preisliste", selection: feld("name")) { Text("–").tag(""); ForEach(namen(ziele, t.text("name")), id: \.self) { Text($0).tag($0) } } }
        Picker("Fahrzeug", selection: Binding(get: { t.text("kennzeichen") }, set: { w in if w == frei { freitext("Fahrzeug", "Kennzeichen, das nicht im Fuhrpark steht") { w in aendere { $0.setze("kennzeichen", stand.fahrzeug(kz: w)?.text("kennzeichen") ?? w.uppercased()) } } } else { aendere { $0.setze("kennzeichen", w) } } })) { Text("–").tag(""); ForEach(namen(stand.fahrzeuge.filter { $0.status != "STILLGELEGT" }.map { $0.text("kennzeichen") }, t.text("kennzeichen")), id: \.self) { Text($0).tag($0) }; Text("Anderes Kennzeichen …").tag(frei) }
        Picker("Fahrer", selection: Binding(get: { t.text("fahrerId") }, set: { w in setzePerson(w, "Fahrer") { id in aendere { $0.setze("fahrerId", id) } } })) { person(t.text("fahrerId"), fahrer: true) }
        ForEach(0..<min(beifahrerMax, beifahrer(t).count + 1), id: \.self) { i in
          Picker("Beifahrer \(i + 1)", selection: Binding(get: { let b = beifahrer(t); return i < b.count ? b[i] : "" }, set: { w in setzePerson(w, "Beifahrer") { id in aendere { x in var b = beifahrer(x); if i < b.count { b[i] = id } else { b.append(id) }; x.setze("beifahrerIds", b.filter { !$0.isEmpty }.joined(separator: ",")) } } })) { person(i < beifahrer(t).count ? beifahrer(t)[i] : "", fahrer: false) }
        }
        Picker("Status", selection: Binding(get: { tourStatus.wort(t.status).k }, set: { stand.setzeTourStatus(t, $0) })) { ForEach(tourStatus) { Text($0.l).tag($0.k) } }
      }
      Section("Endkunde") {
        ForEach(kunde) { direkt($0) }
        if t.cent("bewertung") > 0 { LabeledContent("Bewertung") { VStack(alignment: .trailing) { Text(String(repeating: "★", count: min(5, t.cent("bewertung"))) + String(repeating: "☆", count: max(0, 5 - t.cent("bewertung")))).accessibilityLabel("\(t.cent("bewertung")) von 5 Sternen"); if !t.text("bewertungText").isEmpty { Text("„\(t.text("bewertungText"))“").font(.callout) } } } }
        AvisKnoepfe(t: t)
      }
      Section("Rückmeldung") { ForEach(rueck) { direkt($0) } }
      Section("Stopps (\(stopps.count))") {
        ForEach(stopps) { s in
          HStack {
            Zeile(titel: "\(s.cent("reihenfolge")). " + (s.text("kundeName").isEmpty ? stoppArten.text(s.text("art")) : s.text("kundeName")), rechts: s.text("zeitfenster"), unten: zeile([s.text("adresse"), s.cent("betragCent") > 0 ? "Nachnahme " + geld(s.cent("betragCent")) : "", s.text("empfaenger").isEmpty ? "" : "angenommen von " + s.text("empfaenger")]), marke: s.status == "ERLEDIGT" ? ("erledigt", .gruen) : nil)
            Menu {
              Button("Bearbeiten …") { bearbeite(s) }; Button("Kunden benachrichtigen …") { ansicht.oeffneBogen { AvisBogen(t: t, stopp: s) } }; if !s.text("adresse").isEmpty { Button("Navigation") { ansicht.karte(s.text("adresse")) } }; if s.status != "ERLEDIGT" { Button("Abliefern …") { ansicht.oeffneBogen { AbliefernBogen(t: t, stopp: s) } }; Button("Als erledigt markieren") { stand.erledigeStopp(s, empfaenger: s.text("empfaenger")) } }
              Button("Nach oben") { stand.verschiebeStopp(s, um: -1) }; Button("Nach unten") { stand.verschiebeStopp(s, um: 1) }; Button("Löschen", role: .destructive) { ansicht.frage("Stopp löschen?", s.text("kundeName"), "Löschen") { stand.loescheStopp(s) } }
            } label: { Label("Stopp \(s.cent("reihenfolge"))", systemImage: "ellipsis").labelStyle(.iconOnly) }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
          }
        }
        if stand.stoppSumme(t.id) > 0 { LabeledContent("Nachnahme gesamt", value: geld(stand.stoppSumme(t.id))); if let q = stand.nachnahmeQuittung(t) { LabeledContent("An den Auftraggeber", value: q.text("anzeigename").replacingOccurrences(of: "Nachnahme abgegeben – ", with: "abgegeben: ")) } else { Button("Nachnahme an den Auftraggeber abgegeben …") { ansicht.oeffneBogen { NachnahmeBogen(t: t) } } } }
        HStack {
          if stopps.filter({ treffer($0.text("adresse"), "\\b\\d{5}\\b") != nil }).count > 2 { Button("Nach PLZ ordnen") { stand.ordneStoppsNachPlz(t.id) }.help("Grobe Reihenfolge nach Postleitzahl, ersetzt keine Routenplanung") }
          let l = stopps.filter { $0.status != "ERLEDIGT" && !$0.text("kundeTelefon").isEmpty }
          if !l.isEmpty { Button("Lieferavis an alle …") { ansicht.oeffneBogen { ReiheSenden(titel: "Lieferavis an alle Stopps", l: l.map { s in let s = stand.mitStatusCode("stopps", s); return Sendung(id: s.id, name: s.text("kundeName").isEmpty ? s.text("adresse") : s.text("kundeName"), zusatz: s.text("zeitfenster"), telefon: s.text("kundeTelefon"), text: stand.avis(t, stopp: s).text, tour: "") }) } } }
        }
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
          TourAktionen(t: t); Divider()
          Button("Nach oben") { stand.verschiebe(t, um: -1) }; Button("Nach unten") { stand.verschiebe(t, um: 1) }; Button("Freie Plätze besetzen") { stand.fuelleTeams(t.text("datum"), [t.id]) }; Button("Begleitschein drucken …") { ansicht.mitBildern(stand, unterschriften([t]), pdf: nil) { stand.begleitschein([t], bilder: $0) } }
          Divider(); Button("Tour abliefern …") { ansicht.oeffneBogen { AbliefernBogen(t: t) } }
          Button("Ablieferungsnachweis drucken …") { ansicht.mitBildern(stand, stand.ablieferBelege(t), pdf: nil) { stand.nachweisHtml(t, bilder: $0) } }
          Button("Ablieferungsnachweis als PDF …") { ansicht.mitBildern(stand, stand.ablieferBelege(t), pdf: "Ablieferungsnachweis_\(t.text("datum"))_\(stand.tourText(t))") { stand.nachweisHtml(t, bilder: $0) } }
        }.fixedSize()
        Spacer()
        if !t.text("gesendetAn").isEmpty { let ok = stand.bestaetigungen(t); Text("Gesendet an \(t.text("gesendetAn"))" + (ok.isEmpty ? "" : " · \(ok.filter(\.da).count) von \(ok.count) bestätigt")).help(ok.map { "\($0.name): \($0.text)" }.joined(separator: "\n")).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
        Button("An Team senden …") { ansicht.oeffneBogen { TourSenden(id: t.id) } }.buttonStyle(.borderedProminent)
      }.padding(12).background(.bar)
    }
  }
  private func unterschriften(_ l: [Datensatz]) -> [Datensatz] { l.flatMap { stand.ablieferBelege($0) }.filter { $0.text("anzeigename").hasPrefix("Unterschrift") } }
  private func bearbeite(_ s: Datensatz) { ansicht.oeffneBogen { SatzBogen("Stopp \(s.cent("reihenfolge"))", [Abschnitt("", stoppFelder)], s) { stand.merke("stopps", stand.speichereGeaendertes("stopps", vorher: s, $0)) } } }
  private func aendere(_ los: (inout Datensatz) -> Void) { guard let alt = stand.satz("touren", t.id) else { return }; var n = alt; los(&n); if n != alt { stand.speichereTour(n) } }
  private let frei = "\u{1}frei"
  private func direkt(_ f: Feld) -> some View { DirektFeld(f, t) { neu in aendere { $0.felder[f.k] = neu.felder[f.k] } } }
  private func freitext(_ titel: String, _ hilfe: String, _ los: @escaping (String) -> Void) { ansicht.oeffneBogen { FreitextBogen(titel: titel, hilfe: hilfe, los: los) } }
  private func setzePerson(_ w: String, _ titel: String, _ los: @escaping (String) -> Void) {
    if w == frei { ansicht.oeffneBogen { FreitextBogen(titel: titel, hilfe: "Wer nicht im Personal steht, wird nur mit Namen eingetragen.", personen: true, los: { los(stand.personId($0)) }) } } else { los(w) }
  }
  private func feld(_ k: String) -> Binding<String> { Binding(get: { t.text(k) }, set: { w in aendere { $0.setze(k, w) } }) }
  private func namen(_ l: [String], _ jetzt: String) -> [String] { l.contains(jetzt) || jetzt.isEmpty ? l : [jetzt] + l }
  @ViewBuilder private func person(_ jetzt: String, fahrer: Bool) -> some View {
    let belegt = Set(stand.touren(am: t.text("datum")).filter { $0.id != t.id }.flatMap(team)), l = stand.aktivesPersonal.filter { !fahrer || stand.kannFahren($0) || $0.id == jetzt }
    Text("–").tag("")
    if !jetzt.isEmpty, !l.contains(where: { $0.id == jetzt }) { Text(stand.maName(jetzt).isEmpty ? "(gelöscht)" : stand.maName(jetzt)).tag(jetzt) }
    ForEach(l) { m in Text(m.text("name") + (stand.abwesend(m.id, t.text("datum")).map { " – " + $0.text("grund") } ?? (belegt.contains(m.id) ? " – eingeplant" : ""))).tag(m.id) }
    Text("Anderer Name …").tag(frei)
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
        HStack { if leute.count > 1 { Button("WhatsApp an alle \(leute.count)") { if whatsapp("", text) { an = Set(leute.map(\.id)) } }.help("WhatsApp fragt nach den Empfängern: dort alle auswählen"); Button("Nachricht an alle") { if nachricht(leute.map { $0.text("telefon") }, text) { an = Set(leute.map(\.id)) } else { ansicht.kopiere(text); ansicht.meldung = "Die App „Nachrichten“ nimmt den Text nicht an. Er liegt jetzt in der Zwischenablage." } }.help("Eine gemeinsame Nachricht in der App „Nachrichten“") }; Button("Text kopieren") { ansicht.kopiere(text) } }
      }
      if stand.kannBestaetigen { Text("Der Link in der Nachricht zeigt dir hier, wer die Tour gelesen hat. WhatsApp und Nachrichten enthalten je Person ihren eigenen Link.").font(.caption).foregroundStyle(.secondary) }
      Text("Häkchen = verschickt. Ändert sich die Tour danach, weist die App darauf hin.").font(.caption).foregroundStyle(.secondary)
    }.frame(maxHeight: 700).onAppear { _ = stand.mitFahrerCode(t) }
  }
}
