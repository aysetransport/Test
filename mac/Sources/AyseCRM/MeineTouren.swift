import AyseKern
import SwiftUI

/// „Meine Touren“: der Arbeitstag einer Person mit Stempeluhr, eigenen Touren und Meldungen ans Büro.
struct MeineTourenAnsicht: View {
  @AppStorage("ichId") private var ich = ""
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let h = heute()
    Form {
      Section {
        Picker("Person", selection: $ich) { Text("Bitte wählen").tag(""); ForEach(stand.aktivesPersonal) { Text($0.text("name")).tag($0.id) } }
        if let m = stand.mitarbeiter(ich) { Text("Hallo \(stand.vorname(m)), hier stehen deine Touren der nächsten 7 Tage.").foregroundStyle(.secondary) }
      }
      if let m = stand.mitarbeiter(ich) {
        Section("Arbeitszeit heute") { uhr(m) }
        let n = stand.offeneNachweise(ich); if !n.isEmpty { Section("Zu erledigen") { ForEach(n) { a in Button(stand.nachweisThema(a) + " …") { ansicht.oeffneBogen { NachweisBogen(a: a) } } } } }
        let l = stand.meineTouren(ich, von: h, bis: plusTage(h, 6))
        if l.isEmpty { Section("Meine Touren") { Text("Keine Touren eingeplant.").foregroundStyle(.secondary) } }
        ForEach(l) { t in Section { tour(t, m) } header: { Text(t.text("datum") == h ? ui("Heute") : datumMitTag(t.text("datum"))) } }
        let weg = stand.abwesenheiten(ich).filter { max($0.text("bis"), $0.text("von")) >= h }; if !weg.isEmpty { Section("Abwesend") { ForEach(weg) { a in LabeledContent(a.text("grund"), value: datumText(a.text("von")) + " – " + datumText(max(a.text("bis"), a.text("von")))) } } }
        Section("Ans Büro") {
          HStack {
            Button("Beleg einreichen …") { ansicht.oeffneBogen { EinreichenBogen(m: m) } }
            Button("Urlaub beantragen …") { var x = neueAbwesenheit(ich, plusTage(h, 14)); x.setze("grund", "Urlaub (beantragt)"); let neu = x; ansicht.oeffneBogen { AbwesenheitBogen(x: neu) } }
            Button("Krank melden …") { ansicht.frage("Heute krank melden?", "Das Büro bekommt eine dringende Aufgabe.", "Krank melden") { ansicht.meldung = stand.meldeKrank(ich) ? "Krankmeldung eingetragen. Gute Besserung!" : "Für heute ist schon eine Krankmeldung eingetragen." } }
            if !stand.einstellung("dispoTelefon").isEmpty { Button("Disposition anrufen") { rufeAn(stand.einstellung("dispoTelefon")) } }
          }
        }
      }
    }.formStyle(.grouped).navigationTitle("Meine Touren")
    .toolbar { Button("Notfall", systemImage: "sos") { let t = stand.meineTouren(ich, von: h, bis: h).first; ansicht.oeffneBogen { NotfallBogen(t: t) } } }
  }
  @ViewBuilder private func uhr(_ m: Datensatz) -> some View {
    let h = heute(), z = stand.zeiten(m.id, h, h).filter(zeitZaehlt), s = stand.stempel.flatMap { $0.id == m.id ? $0 : nil }
    TimelineView(.everyMinute) { _ in
      let jetzt = uhrzeit(), lauf = s.map { $0.datum == h ? max(0, (zeitMin(jetzt) ?? 0) - (zeitMin($0.beginn) ?? 0) - $0.pausen(bis: jetzt)) : 0 } ?? 0
      LabeledContent(s.map { $0.pauseAb.isEmpty ? ui("läuft seit") + " " + $0.beginn : ui("Pause seit") + " " + $0.pauseAb } ?? (z.isEmpty ? ui("noch nichts erfasst") : z.map { "\($0.text("beginn"))–\($0.text("ende"))" }.joined(separator: ", "))) { Text(stdText(z.reduce(0) { $0 + (zeitDauer($1) ?? 0) } + lauf)).font(.title2.monospacedDigit().weight(.semibold)) }
    }
    if let s, s.datum != h { Text("Die Stempelung vom \(datumText(s.datum)) läuft noch. Bitte die Arbeitszeit unter „Zeiten“ eintragen.").foregroundStyle(Farbe.gelb.farbe); Button("Stempelung verwerfen") { stand.stempel = nil } }
    else if var s {
      HStack {
        if s.pauseAb.isEmpty { Button("Pause") { s.pauseAb = uhrzeit(); stand.stempel = s } } else { Button("Pause beenden") { s.pause = s.pausen(bis: uhrzeit()); s.pauseAb = ""; stand.stempel = s } }
        Button("Feierabend") { let v = stand.stempleAus(); ansicht.meldung = v.isEmpty ? "Feierabend gespeichert." : "Gespeichert. " + v }.buttonStyle(.borderedProminent)
      }
    } else if stand.stempel == nil { Button("Arbeitsbeginn") { stand.stempel = Stempel(id: m.id, datum: h, beginn: uhrzeit()) }.buttonStyle(.borderedProminent) }
    else { Text("Auf diesem Mac stempelt gerade \(stand.maName(stand.stempel?.id ?? "")).").foregroundStyle(.secondary) }
  }
  @ViewBuilder private func tour(_ t: Datensatz, _ m: Datensatz) -> some View {
    let z = stand.fahrzeug(kz: t.text("kennzeichen")), fertig = t.status == "ERLEDIGT", ziel = stand.stopps(t.id).first { $0.status != "ERLEDIGT" && !$0.text("adresse").isEmpty }?.text("adresse") ?? [t.text("kundeAdresse"), stand.rechnungsAdresse(t.text("auftraggeberId")).map(adresseText) ?? ""].first { !$0.isEmpty } ?? "", warn = stand.warnNotiz(t.text("auftraggeberId"))
    Button { ansicht.zeigeTour(t) } label: { Zeile(titel: zeile([t.text("uhrzeit").isEmpty ? "" : ui("ab ") + t.text("uhrzeit"), t.text("kennzeichen"), stand.tourText(t)]), unten: zeile([t.text("einsatzart"), ziel, team(t).map(stand.maName).joined(separator: ", ")]), marke: (tourStatus.wort(t.status).l, tourStatus.wort(t.status).farbe)) }.buttonStyle(.plain)
    if !t.text("notiz").isEmpty { Label(t.text("notiz"), systemImage: "info.circle") }; if !warn.isEmpty { Label(warn, systemImage: "exclamationmark.triangle").foregroundStyle(Farbe.rot.farbe) }
    ForEach(stand.stopps(t.id)) { s in HStack { Zeile(titel: "\(s.cent("reihenfolge")). " + zeile([s.text("kundeName"), s.text("adresse")]), rechts: s.cent("betragCent") > 0 ? geld(s.cent("betragCent")) : s.text("zeitfenster")); if s.status == "ERLEDIGT" { Image(systemName: "checkmark.circle.fill").foregroundStyle(Farbe.gruen.farbe).accessibilityLabel("erledigt") } else if t.text("datum") == heute() { Button("Abliefern …") { ansicht.oeffneBogen { AbliefernBogen(t: t, stopp: s) } } } } }
    if t.text("datum") == heute() {
      HStack {
        if !fertig, let z { if stand.eintraege(z).contains(where: { $0.art == "KONTROLLE" && $0.text("datum") == heute() }) { Label("Kontrolle erledigt", systemImage: "checkmark") } else { Button("Abfahrtskontrolle …") { ansicht.oeffneBogen { KontrolleBogen(z: z, t: t, wer: m.text("name")) } } } }
        if !fertig, t.status != "UNTERWEGS" { Button("Losfahren …") { ansicht.oeffneBogen { FreitextBogen(titel: "Losfahren", hilfe: "km-Stand bei Abfahrt (kann leer bleiben)", text: z?.zahl("kmStand").map(zahlText) ?? "", leerErlaubt: true) { s in var x = stand.satz("touren", t.id) ?? t; if let km = mengeLesen(s) { x.setze("kmStart", Int(km)) }; stand.setzeTourStatus(x, "UNTERWEGS") } } } }
        if !fertig { Button("Abliefern …") { ansicht.oeffneBogen { AbliefernBogen(t: t) } }.buttonStyle(.borderedProminent) }
        if stand.stoppSumme(t.id) > 0 { Button("Nachnahme abgeben …") { ansicht.oeffneBogen { NachnahmeBogen(t: t) } } }
        Menu("Mehr") {
          if !ziel.isEmpty { Button("Navigation") { ansicht.karte(ziel) } }
          Button("Fotos hinzufügen …") { do { for u in waehleDateien([.image]) { try stand.legeAnlage(t.id, name: u.lastPathComponent, daten: try Data(contentsOf: u), vorspann: "Foto – ") } } catch { ansicht.meldung = error.localizedDescription } }
          Button("Schaden melden …") { ansicht.oeffneBogen { FallBogen(f: stand.neuerFall(tour: t)) } }
          Button("Problem melden …") { ansicht.oeffneBogen { FreitextBogen(titel: "Problem melden", hilfe: "Was ist los?") { stand.meldeProblem(t, $0) } } }
        }.fixedSize()
      }
    }
  }
}
struct EinreichenBogen: View {
  let m: Datensatz
  @State private var art = "TANK"
  @State private var tour = ""
  @State private var notiz = ""
  @State private var fotos: [URL] = []
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  var body: some View {
    let l = Array(stand.meineTouren(m.id, von: plusTage(heute(), -6), bis: heute()).reversed())
    Bogen(titel: "Beleg einreichen", knopf: "Einreichen", gesperrt: fotos.isEmpty || tour.isEmpty, ok: {
      let n = notiz.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "[–·]", with: "-", options: .regularExpression)
      do { for u in fotos { try stand.legeAnlage(tour, name: u.lastPathComponent, daten: try Data(contentsOf: u), vorspann: "Beleg eingereicht · \(art) · \(m.text("name"))\(n.isEmpty ? "" : " · " + n) – ") }; zu() } catch { ansicht.meldung = error.localizedDescription }
    }) {
      if l.isEmpty { Text("Keine Tour in den letzten 7 Tagen. Den Beleg bitte im Büro abgeben.").foregroundStyle(.secondary) } else {
        Picker("Art", selection: $art) { Text("Tankbeleg").tag("TANK"); Text("Andere Quittung (Parken, Waschen, Maut …)").tag("SONST") }
        Picker("Tour", selection: $tour) { ForEach(l) { Text(zeile([datumText($0.text("datum")), $0.text("kennzeichen"), stand.tourText($0)])).tag($0.id) } }
        HStack { Button("Foto des Belegs …", systemImage: "photo") { fotos = waehleDateien([.image]) }; Text(fotos.isEmpty ? "" : "\(fotos.count) gewählt").foregroundStyle(.secondary) }; TextField("Notiz", text: $notiz)
      }
    }.onAppear { tour = l.first?.id ?? "" }
  }
}
/// Unterweisung lesen und unterschreiben oder Führerschein vorne und hinten hinterlegen.
struct NachweisBogen: View {
  let a: Datensatz
  @State private var striche: [[CGPoint]] = []
  @State private var fotos: [URL] = []
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  var body: some View {
    let foto = a.text("titel").hasPrefix("🪪")
    Bogen(titel: stand.nachweisThema(a), knopf: "Absenden", gesperrt: foto ? fotos.count != 2 : striche.isEmpty, breite: 560, ok: {
      let id = a.text("zustaendigId"), name = "\(stand.nachweisThema(a)) \(heute())"
      do {
        if foto { for (i, u) in fotos.enumerated() { try stand.legeAnlage(id, name: "\(name) \(i == 0 ? "Vorderseite" : "Rückseite").\(u.pathExtension)", daten: try Data(contentsOf: u), vorspann: "Führerschein – ") } }
        else if let b = UnterschriftFeld.bild(striche) { try stand.legeAnlage(id, name: name + ".png", daten: b, vorspann: "Unterschrift – ") }
        stand.erledige(stand.satz("aufgabenIntern", a.id) ?? a, true); zu()
      } catch { ansicht.meldung = error.localizedDescription }
    }) {
      ForEach(a.text("text").components(separatedBy: "\n").filter { !$0.isEmpty }, id: \.self) { Text($0) }
      if foto { Button("Vorder- und Rückseite wählen …", systemImage: "photo") { fotos = Array(waehleDateien([.image]).prefix(2)) }; Text("\(fotos.count) von 2 Fotos").foregroundStyle(.secondary) } else { UnterschriftFeld(striche: $striche); if !striche.isEmpty { Button("Unterschrift löschen") { striche = [] } } }
    }.frame(maxHeight: 700)
  }
}
