import AyseKern
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

// Rund um den Fahrer: Rollkarte, Ablieferung, Fahrerkarte, Bußgeld, Wochenplan, Nachweise.

// MARK: Rollkarte

/// Textstücke mit Position; ein größerer Abstand in der Zeile trennt Tabellenspalten.
func pdfTeile(_ d: PDFDocument) -> [Textteil] {
  (0..<d.pageCount).flatMap { nr -> [Textteil] in
    guard let seite = d.page(at: nr), let text = seite.string else { return [] }
    // Wort für Wort über die Auswahl: characterBounds verrutscht bei eingefügten Leerzeichen und Umbrüchen
    let worte = try! NSRegularExpression(pattern: "\\S+").matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { m -> (s: String, r: CGRect)? in
      guard let w = seite.selection(for: m.range), let s = w.string?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }; return (s, w.bounds(for: seite))
    }
    var l: [Textteil] = [], ende = 0.0
    for w in worte {
      if let v = l.last, abs(v.y - w.r.midY) < w.r.height * 0.4, w.r.minX >= ende - 1, w.r.minX - ende < max(6, w.r.height * 0.6) { l[l.count - 1] = Textteil(s: v.s + " " + w.s, x: v.x, y: v.y, seite: nr) }
      else { l.append(Textteil(s: w.s, x: w.r.minX, y: w.r.midY, seite: nr)) }
      ende = w.r.maxX
    }
    return l
  }
}
struct RollkarteBogen: View {
  @State var r: Rollkarte
  /// nil = neue Tour am Datum der Rollkarte
  let tour: String?
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  var body: some View {
    let n = r.stopps.filter(\.dabei).count
    Bogen(titel: "Rollkarte einlesen", knopf: tour == nil ? "Tour anlegen" : "Stopps übernehmen", gesperrt: n == 0, breite: 760, ok: { let id = stand.uebernimm(rollkarte: r, tour: tour); if let t = stand.satz("touren", id) { ansicht.zeigeTour(t) }; zu() }) {
      if tour == nil {
        Section("Tour") { TagWahl(titel: "Tag", tag: $r.datum); TextField("Bezeichnung", text: $r.titel); TextField("Abfahrt", text: $r.abfahrt, prompt: Text("HH:MM")); if !r.hinweis.isEmpty { LabeledContent("Route", value: r.hinweis) } }
      }
      Section("\(n) von \(r.stopps.count) Stopps – bitte prüfen") {
        ForEach($r.stopps) { $s in
          let p = stand.pruefe(s, tour: tour)
          HStack(alignment: .top) {
            Toggle("Übernehmen", isOn: $s.dabei).labelsHidden().toggleStyle(.checkbox)
            VStack(alignment: .leading, spacing: 4) {
              HStack { TextField("Name", text: $s.kundeName, prompt: Text("Name")); TextField("Auftrag", text: $s.auftragNr, prompt: Text("Auftrag")).frame(width: 110); TextField("Zeitfenster", text: $s.zeitfenster, prompt: Text("Zeitfenster")).frame(width: 130) }
              HStack { TextField("Adresse", text: $s.adresse, prompt: Text("Adresse")); TextField("Telefon", text: $s.kundeTelefon, prompt: Text("Telefon")).frame(width: 150) }
              let mehr = zeile([s.betragCent.map { "Nachnahme " + geld($0) } ?? "", s.eta.isEmpty ? "" : "Ankunft ca. " + s.eta]); if !mehr.isEmpty { Text(mehr).font(.caption).foregroundStyle(.secondary) }
              if !p.isEmpty { Text(p.joined(separator: " · ")).font(.caption).foregroundStyle(Farbe.gelb.farbe) }
            }.labelsHidden().textFieldStyle(.roundedBorder)
          }
        }
      }
    }.frame(maxHeight: 700)
  }
  /// PDF wählen und lesen; tour = Stopps in diese Tour.
  static func waehle(_ ansicht: Ansicht, tour: String? = nil) {
    guard let u = waehleDateien([.pdf], mehrere: false).first else { return }
    guard let d = PDFDocument(url: u) else { ansicht.meldung = "Das PDF lässt sich nicht öffnen."; return }
    var r = rollkarteLesen(pdfTeile(d)); if r.datum.isEmpty { r.datum = ansicht.tag }
    if r.stopps.isEmpty { ansicht.meldung = "In diesem PDF wurde keine Rollkarte erkannt. Gebraucht wird eine Tabelle mit Name und Auftragsnummer; eingescannte Bilder ohne Text gehen nicht."; return }
    ansicht.oeffneBogen { RollkarteBogen(r: r, tour: tour) }
  }
}

// MARK: Ablieferung

/// Unterschrift mit Maus oder Trackpad.
struct UnterschriftFeld: View {
  @Binding var striche: [[CGPoint]]
  @State private var zeichnet = false
  static let groesse = CGSize(width: 480, height: 150)
  static func pfad(_ s: [[CGPoint]]) -> Path { Path { p in for l in s { guard let a = l.first else { continue }; p.move(to: a); if l.count == 1 { p.addLine(to: CGPoint(x: a.x + 0.5, y: a.y)) }; for x in l.dropFirst() { p.addLine(to: x) } } } }
  var body: some View {
    Canvas { g, _ in g.stroke(Self.pfad(striche), with: .color(.black), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)) }
      .frame(width: Self.groesse.width, height: Self.groesse.height).background(.white, in: RoundedRectangle(cornerRadius: 6)).overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
      .gesture(DragGesture(minimumDistance: 0).onChanged { w in if zeichnet { striche[striche.count - 1].append(w.location) } else { striche.append([w.location]); zeichnet = true } }.onEnded { _ in zeichnet = false })
      .accessibilityLabel("Unterschriftenfeld")
  }
  @MainActor static func bild(_ s: [[CGPoint]]) -> Data? {
    if s.isEmpty { return nil }
    let r = ImageRenderer(content: pfad(s).stroke(.black, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)).frame(width: groesse.width, height: groesse.height).background(.white)); r.scale = 2
    return r.cgImage.flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }
  }
}
struct AbliefernBogen: View {
  let t: Datensatz; var stopp: Datensatz?
  @State private var empfaenger = ""
  @State private var striche: [[CGPoint]] = []
  @State private var fotos: [URL] = []
  @State private var km: Double?
  @State private var bemerkung = ""
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  init(t: Datensatz, stopp: Datensatz? = nil) {
    self.t = t; self.stopp = stopp; _empfaenger = State(initialValue: stopp.map { $0.text("empfaenger").isEmpty ? $0.text("kundeName") : $0.text("empfaenger") } ?? t.text("empfaenger")); _km = State(initialValue: t.zahl("kmEnde"))
  }
  var body: some View {
    Bogen(titel: stopp.map { "Stopp \($0.cent("reihenfolge")) abliefern" } ?? "Tour abliefern", knopf: "Abgeliefert", breite: 560, ok: sichere) {
      Text(stopp.map { zeile([$0.text("kundeName"), $0.text("adresse")]) } ?? stand.tourText(t)).foregroundStyle(.secondary)
      if let c = stopp?.cent("betragCent"), c > 0 { Label("Nachnahme kassieren: \(geld(c))", systemImage: "eurosign.circle").foregroundStyle(Farbe.gelb.farbe) }
      TextField("Empfänger", text: $empfaenger)
      Section("Unterschrift des Empfängers") { UnterschriftFeld(striche: $striche); if !striche.isEmpty { Button("Unterschrift löschen") { striche = [] } } }
      if stopp == nil { ZahlText(titel: "km-Stand am Ende", wert: $km, lesen: { mengeLesen($0)?.rounded() }, schreiben: zahlText) }
      TextField("Bemerkung (z. B. Schaden, Fehlmenge)", text: $bemerkung, axis: .vertical).lineLimit(2...5)
      HStack { Button("Fotos hinzufügen …", systemImage: "photo") { fotos += waehleDateien([.image]) }; if !fotos.isEmpty { Text("\(fotos.count) Foto\(fotos.count == 1 ? "" : "s")").foregroundStyle(.secondary); Button("Entfernen") { fotos = [] } } }
      if !bemerkung.isEmpty { Text("Die Bemerkung wird als Aufgabe für heute angelegt" + (stopp == nil ? ", die Tour bekommt den Status „Problem“." : ".")).font(.caption).foregroundStyle(.secondary) }
    }.frame(maxHeight: 700)
  }
  private func sichere() {
    do {
      var a = Ablieferung(); a.empfaenger = empfaenger.trimmingCharacters(in: .whitespaces); a.unterschrift = UnterschriftFeld.bild(striche); a.fotos = try fotos.map { ($0.lastPathComponent, try Data(contentsOf: $0)) }; a.kmEnde = km.map { Int($0) }; a.bemerkung = bemerkung
      try stand.liefereAb(t, stopp: stopp, a); zu()
    } catch { ansicht.meldung = error.localizedDescription }
  }
}
extension Ansicht {
  /// Druckfassung mit Bildern: erst laden, dann drucken oder als PDF sichern.
  func mitBildern(_ stand: Stand, _ belege: [Datensatz], pdf name: String?, _ html: @escaping ([String: Data]) -> String) {
    Task {
      let b = await stand.ladeBilder(belege); if b.count < belege.count { meldung = "\(belege.count - b.count) Bild\(belege.count - b.count == 1 ? " ist" : "er sind") gerade nicht erreichbar und fehl\(belege.count - b.count == 1 ? "t" : "en") auf dem Blatt." }
      if let name { sicherePdf(name, html(b)) } else { Drucker.drucken(html(b), .hoch) }
    }
  }
}

// MARK: Fahrerkarte

struct FahrerkartenBogen: View {
  struct Datei: Identifiable { let id = UUID(); let name: String, daten: Data, karte: Fahrerkarte?, fehler: String; var person = "" }
  @State var l: [Datei]
  @State private var zeiten = true
  @State private var fahrzeug: [String: String] = [:]
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  var body: some View {
    let fremd = Set(l.compactMap(\.karte).flatMap(stand.unbekannteKennzeichen)).sorted()
    Bogen(titel: "Fahrerkarten einlesen", knopf: "Einlesen", gesperrt: !l.contains { !$0.person.isEmpty }, breite: 620, ok: uebernimm) {
      ForEach($l) { $d in
        Section(d.name) {
          if let k = d.karte {
            LabeledContent(k.name, value: "Karte \(k.kartenNr), gültig bis \(datumText(k.gueltigBis))")
            LabeledContent("Zeitraum", value: k.tage.isEmpty ? "keine Tage" : "\(datumText(k.tage[0].datum)) – \(datumText(k.tage[k.tage.count - 1].datum)) (\(k.tage.count) Tage)")
            Picker("Gehört zu", selection: $d.person) { Text("– nicht einlesen –").tag(""); ForEach(stand.personal) { Text($0.text("name")).tag($0.id) } }
          } else { Label(d.fehler, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Farbe.rot.farbe) }
        }
      }
      if !fremd.isEmpty {
        Section("Unbekannte Kennzeichen auf den Karten") { ForEach(fremd, id: \.self) { kz in Picker(kz, selection: Binding(get: { fahrzeug[kz] ?? "" }, set: { fahrzeug[kz] = $0 })) { Text("nicht im Fuhrpark").tag(""); ForEach(stand.fahrzeuge) { Text($0.text("kennzeichen")).tag($0.id) } } } }
      }
      Section { Toggle("Arbeitszeiten übernehmen", isOn: $zeiten); Text("Tage mit bereits erfassten oder gestempelten Zeiten bleiben, wie sie sind. Noch einmal einlesen legt nichts doppelt an.").font(.caption).foregroundStyle(.secondary) }
    }.frame(maxHeight: 700)
  }
  private func uebernimm() {
    for (kz, id) in fahrzeug where !id.isEmpty { stand.merkeAlias(kz, fahrzeug: id) }
    var tage = 0, z = 0, weg = 0, fehler: [String] = []
    for d in l { if let k = d.karte, !d.person.isEmpty { do { let r = try stand.uebernimm(karte: k, daten: d.daten, datei: d.name, fuer: d.person, zeiten: zeiten); tage += r.tage; z += r.zeiten; weg += r.uebersprungen } catch { fehler.append("\(d.name): \(error.localizedDescription)") } } }
    ansicht.meldung = (["\(tage) Tage eingelesen" + (zeiten ? ", \(z) Arbeitszeiten übernommen" + (weg > 0 ? ", \(weg) Tage hatten schon Zeiten" : "") : "") + "."] + fehler).joined(separator: "\n"); zu()
  }
  static func waehle(_ stand: Stand, _ ansicht: Ansicht, person: String = "") {
    let l = waehleDateien().map { u -> Datei in
      do { let d = try Data(contentsOf: u), k = try fahrerkarteLesen(d); return Datei(name: u.lastPathComponent, daten: d, karte: k, fehler: "", person: stand.mitarbeiter(karte: k)?.id ?? person) }
      catch { return Datei(name: u.lastPathComponent, daten: Data(), karte: nil, fehler: error.localizedDescription) }
    }
    if !l.isEmpty { ansicht.oeffneBogen { FahrerkartenBogen(l: l) } }
  }
}
struct FahrerkartenTeil: View {
  let m: Datensatz
  @State private var monat = ""
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let alle = stand.tachotage(m.id), monat = monat.isEmpty ? String((alle.last?.text("datum") ?? heute()).prefix(7)) : monat, von = monat + "-01", bis = monatsEnde(monat), l = stand.tachoZeilen(m.id, von, bis), v = stand.lenkVerstoesse(m.id, von, bis), letzte = stand.letzteAuslesung(m.id)
    Section("Fahrerkarte") {
      LabeledContent("Zuletzt ausgelesen", value: letzte.isEmpty ? "noch nie" : datumText(letzte))
      if !alle.isEmpty {
        MonatWahl(monat: Binding(get: { monat }, set: { self.monat = $0 }))
        if l.isEmpty { Text("Keine Kartendaten in diesem Monat.").foregroundStyle(.secondary) } else {
          let t = tabelle(l); TextTabelle(kopf: t.kopf, zeilen: t.zeilen.map(\.werte))
          ForEach(v, id: \.self) { Label($0, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Farbe.rot.farbe).font(.callout) }
          HStack {
            Button("Excel …") { if let d = stand.tachoXlsx([m], monat) { ansicht.sichere("Fahrerkarte_\(m.text("name"))_\(monat).xlsx", .xlsx) { d } } }
            DruckMenue(titel: "Bericht", name: "Fahrerkarte_\(m.text("name"))_\(monat)", blatt: .quer) { stand.auswertungHtml("Fahrerkarte \(m.text("name")) – \(monatText(von))", tabelle(l)) }.fixedSize()
            if !v.isEmpty { Button("Belehrung anfordern") { stand.fordereBelehrung(m, von, bis); ansicht.meldung = "\(stand.vorname(m)) findet die Belehrung in der Fahrer-App unter „Meine Touren“ und unterschreibt dort." } }
          }
        }
      }
      Button("Karte einlesen …", systemImage: "simcard") { FahrerkartenBogen.waehle(stand, ansicht, person: m.id) }
    }
  }
  private func tabelle(_ l: [TachoZeile]) -> Tabelle {
    Tabelle(kopf: ["Tag", "von – bis", "Lenken", "Arbeit", "Bereitschaft", "km", "Fahrzeuge", "Abgleich mit Zeiten", "Hinweise"], zeilen: l.map { z in
      let s = { stdText(z.t.cent($0)) }
      return .init(id: z.id, werte: [datumMitTag(z.t.text("datum")), "\(z.t.text("beginn")) – \(z.t.text("ende"))", s("fahrMin"), s("arbeitMin"), s("bereitMin"), String(z.t.cent("km")), z.t.text("fahrzeuge"), z.abgleich, z.hinweise.map(\.text).joined(separator: "; ")], sort: 0) })
  }
}

// MARK: Nachweise, Wochenplan, Bußgeld

struct NachweisTeil: View {
  let m: Datensatz
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    Section("Nachweise aus der Fahrer-App") {
      ForEach(stand.nachweise(m.id)) { a in
        HStack {
          Zeile(titel: stand.nachweisThema(a), rechts: "", unten: a.wahr("erledigt") ? "erledigt am \(datumText(a.text("erledigtAm"))) – bitte prüfen" : "wartet auf \(stand.vorname(m))", marke: a.wahr("erledigt") ? ("prüfen", .gelb) : ("offen", .grau))
          ForEach(stand.nachweisDokumente(a)) { d in Button { Task { do { ansicht.oeffne(d.text("anzeigename"), try await stand.ladeAnlage(d)) } catch { ansicht.meldung = error.localizedDescription } } } label: { Label(d.text("anzeigename"), systemImage: "paperclip").labelStyle(.iconOnly) }.help(d.text("anzeigename")) }
          if a.wahr("erledigt") { Button("In die Akte") { stand.uebernimm(nachweis: a) }.help("Geprüft: als Eintrag in die Personalakte") }
        }
      }
      Menu { ForEach(unterweisungen, id: \.0) { u in Button("Unterweisung " + u.0) { stand.fordereUnterweisung(m, u.0) } }; Divider(); Button("Führerscheinkontrolle (Fotos)") { stand.fordereFuehrerschein(m) } } label: { Label("Per Handy anfordern", systemImage: "signature") }.fixedSize()
    }
  }
}
/// Fertiger Text an eine Person.
struct TextBogen: View {
  let titel: String, text: String, telefon: String
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  var body: some View {
    Bogen(titel: titel, knopf: "Fertig", breite: 560, ok: { zu() }) {
      Text(text).textSelection(.enabled).font(.callout)
      HStack { SendeKnoepfe(telefon: telefon, text: text) {}; Button("Text kopieren") { ansicht.kopiere(text) } }
    }.frame(maxHeight: 700)
  }
}
/// WhatsApp-Chat mit fertigem Text öffnen; ohne Nummer wählt man dort die Empfänger. @return false, wenn das nicht ging
@MainActor @discardableResult func whatsapp(_ telefon: String, _ text: String) -> Bool {
  URL(string: "https://wa.me/\(telefon.isEmpty ? "" : intNummer(telefon).filter(\.isNumber))?text=\(urlTeil(text))").map { NSWorkspace.shared.open($0) } ?? false
}
/// Nachrichten-App mit fertigem Text an eine oder mehrere Nummern. @return false, wenn das nicht ging
@MainActor func nachricht(_ telefone: [String], _ text: String) -> Bool {
  guard let d = NSSharingService(named: .composeMessage) else { return false }
  d.recipients = telefone.map { intNummer($0).filter(\.isNumber) }.filter { !$0.isEmpty }.map { "+" + $0 }; guard d.canPerform(withItems: [text]) else { return false }; d.perform(withItems: [text]); return true
}
/// WhatsApp und Nachrichten-App mit fertigem Text; abgeschickt wird dort von Hand.
struct SendeKnoepfe: View {
  let telefon: String, text: String, gesendet: () -> Void
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let nr = intNummer(telefon).filter(\.isNumber)
    if nr.isEmpty { Text("keine Telefonnummer").foregroundStyle(.secondary) }
    else {
      Button("WhatsApp") { if whatsapp(telefon, text) { gesendet() } }
      Button("Nachrichten") { if nachricht([telefon], text) { gesendet() } else { ansicht.kopiere(text) } }
    }
  }
}
struct BussgeldBogen: View {
  @State var kz: String
  @State private var tag = heute()
  @State private var uhr = ""
  @State private var az = ""
  @State private var anschrift = ""
  /// nil = Vorschlag aus Touren und Fahrerkarten, leer = im Brief offen lassen
  @State private var wer: String?
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let l = stand.fahrerZurTatzeit(kz, tag)
    Bogen(titel: "Bußgeld-Anhörung", knopf: "Brief erstellen", gesperrt: kz.isEmpty || (!uhr.isEmpty && zeitMin(uhr) == nil), breite: 540, ok: brief) {
      Picker("Fahrzeug", selection: $kz) { Text("–").tag(""); ForEach(stand.fahrzeuge) { Text($0.text("kennzeichen")).tag($0.text("kennzeichen")) } }
      TagWahl(titel: "Tattag", tag: $tag); TextField("Uhrzeit", text: $uhr, prompt: Text("HH:MM")); TextField("Aktenzeichen", text: $az); TextField("Anschrift der Bußgeldstelle", text: $anschrift, axis: .vertical).lineLimit(3...5)
      Section("Gefahren hat") {
        if l.isEmpty { Text("Keine Tour und keine Fahrerkarte zu diesem Fahrzeug an dem Tag.").foregroundStyle(.secondary) }
        ForEach(l, id: \.m.id) { x in LabeledContent(x.m.text("name"), value: x.quelle) }
        Picker("Im Brief nennen", selection: Binding(get: { wer ?? l.first?.m.id ?? "" }, set: { wer = $0 })) { Text("später eintragen").tag(""); ForEach(stand.personal) { Text($0.text("name")).tag($0.id) } }
        Text("Bitte prüfen – die Angabe geht an eine Behörde.").font(.caption).foregroundStyle(.secondary)
      }
    }
  }
  private func brief() {
    let m = stand.mitarbeiter(wer ?? stand.fahrerZurTatzeit(kz, tag).first?.m.id ?? ""), s = stand.fahrerbenennung(kennzeichen: kz, tag: tag, uhr: uhr, aktenzeichen: az, fahrer: m)
    let an = anschrift.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    ansicht.oeffneBogen { SchreibenBogen(s: s, anschrift: an) }
  }
}
