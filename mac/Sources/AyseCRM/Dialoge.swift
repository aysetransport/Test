import AyseKern
import SwiftUI

/// Rahmen aller Blätter: Titel, Formular, Abbrechen und Bestätigen.
struct Bogen<Inhalt: View>: View {
  let titel: String, knopf: String
  var gesperrt = false
  var breite = 460.0
  /// Nur zum Ansehen: ohne „Abbrechen“
  var nurFertig = false
  let ok: () -> Void
  @ViewBuilder let inhalt: Inhalt
  @Environment(\.dismiss) private var zu
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(ui(titel)).font(.headline).padding([.horizontal, .top], 20)
      Form { inhalt }.formStyle(.grouped)
      HStack { Spacer(); if !nurFertig { Button("Abbrechen", role: .cancel) { zu() }.keyboardShortcut(.cancelAction) }; Button(ui(knopf), action: ok).keyboardShortcut(.defaultAction).disabled(gesperrt).background { Button("", action: ok).keyboardShortcut(.return, modifiers: .command).disabled(gesperrt).opacity(0).accessibilityHidden(true) } }.padding([.horizontal, .bottom], 20)
    }.frame(width: breite)
  }
}

/// Blatt zum Ansehen mit „Fertig“.
struct Einblick<Inhalt: View>: View {
  let titel: String; var breite = 640.0
  @ViewBuilder let inhalt: Inhalt
  @Environment(\.dismiss) private var zu
  var body: some View { Bogen(titel: titel, knopf: "Fertig", breite: breite, nurFertig: true, ok: { zu() }) { inhalt }.frame(maxHeight: 700) }
}

struct Anmeldung: View {
  @Environment(Stand.self) private var stand
  @Environment(\.dismiss) private var zu
  @State private var mitPin = false
  @State private var login = ""
  @State private var passwort = ""
  @State private var fehler = ""
  @State private var laeuft = false
  var body: some View {
    Bogen(titel: "Bei Ayse CRM anmelden", knopf: laeuft ? "Melde an …" : "Anmelden", gesperrt: laeuft || passwort.isEmpty || (!mitPin && login.isEmpty), ok: los) {
      Picker("Anmelden mit", selection: $mitPin) { Text("Benutzername").tag(false); Text("Cloud-PIN").tag(true) }.pickerStyle(.segmented)
      if !mitPin { TextField("Benutzername", text: $login).textContentType(.username) }
      SecureField(mitPin ? "PIN" : "Passwort", text: $passwort).textContentType(.password)
      if !fehler.isEmpty { Text(fehler).foregroundStyle(Farbe.rot.farbe) }
      if laeuft { Text("Der erste Abgleich lädt alle Daten und kann eine Minute dauern.").font(.callout).foregroundStyle(.secondary) }
    }
  }
  private func los() {
    laeuft = true; fehler = ""
    Task {
      do { try await stand.anmelden(login: mitPin ? "" : login, passwort: passwort); zu() }
      catch { fehler = error is URLError ? "Keine Verbindung zur Cloud" : error.localizedDescription }
      laeuft = false
    }
  }
}

struct NeuerBeleg: View {
  let art: String
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  @State private var firma = ""
  var body: some View {
    Bogen(titel: art == "RECHNUNG" ? "Neue Rechnung" : "Neues Angebot", knopf: "Anlegen", gesperrt: firma.isEmpty, ok: {
      let id = stand.neuerBeleg(art, firma: firma); zu(); ansicht.filter = .entwuerfe; ansicht.auswahl = id
    }) {
      Picker("Firma", selection: $firma) { Text("Bitte wählen").tag(""); ForEach(stand.firmen) { Text(stand.firmaName($0.id)).tag($0.id) } }
    }
  }
}

struct ZahlungErfassen: View {
  let b: Datensatz
  @State var betrag: String
  @State private var am = Date()
  @Environment(Stand.self) private var stand
  @Environment(\.dismiss) private var zu
  var body: some View {
    let cent = geldLesen(betrag) ?? 0
    Bogen(titel: "Zahlung zu \(b.nummer)", knopf: "Erfassen", gesperrt: cent <= 0, ok: { if let x = stand.beleg(b.id) { stand.zahlung(x, cent: cent, am: isoTag(am)) }; zu() }) {
      LabeledContent("Offen", value: geld(stand.offen(b)))
      TextField("Betrag (€)", text: $betrag)
      DatePicker("Eingegangen am", selection: $am, displayedComponents: .date)
    }
  }
}

/// Auswahlknopf mit Erklärung.
struct Wahl: View {
  let titel: String, text: String, tun: () -> Void
  var body: some View {
    Button(action: tun) { VStack(alignment: .leading, spacing: 3) { Text(titel).fontWeight(.medium); Text(text).font(.callout).foregroundStyle(.secondary) }.frame(maxWidth: .infinity, alignment: .leading).padding(8) }
  }
}

struct GutschriftWahl: View {
  let b: Datensatz
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Gutschrift zu \(b.nummer)").font(.headline)
      Text("Die Rechnung bleibt bestehen. Die Gutschrift mindert Umsatz und offenen Betrag, sobald sie versendet ist.").foregroundStyle(.secondary)
      Wahl(titel: "Ganze Rechnung gutschreiben", text: "Alle Positionen, \(geld(b.summen.brutto)) brutto") { los(voll: true) }
      Wahl(titel: "Teilbetrag gutschreiben", text: "Preisnachlass, Reklamation, doppelt berechnet") { los(voll: false) }
      HStack { Spacer(); Button("Abbrechen") { ansicht.blatt = nil }.keyboardShortcut(.cancelAction) }
    }.padding(20).frame(width: 460)
  }
  private func los(voll: Bool) { ansicht.auswahl = stand.gutschrift(b, voll: voll); ansicht.blatt = nil }
}

struct KorrigierenWahl: View {
  let b: Datensatz
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let entwurf = stand.alle("belege").first { $0.text("korrekturVon") == b.id && $0.status == "ENTWURF" }
    VStack(alignment: .leading, spacing: 12) {
      Text("\(b.nummer) korrigieren").font(.headline)
      if let entwurf { Wahl(titel: "Entwurf \(entwurf.nummer) öffnen", text: "Diese Korrekturrechnung ist schon angefangen.") { ansicht.auswahl = entwurf.id; ansicht.blatt = nil } }
      else if !b.wahr("extern"), stand.ersetztDurch(b) == nil {
        Wahl(titel: "Korrekturrechnung schreiben", text: "Falsche Positionen, Beträge, Anschrift, Datum oder Steuersatz: neue Rechnung mit allen Angaben zum Anpassen. Sobald sie versendet ist, wird \(b.nummer) storniert; Zahlungen, Gutschriften und Touren gehen über.") { ansicht.auswahl = stand.korrektur(b); ansicht.blatt = nil }
      }
      if b.status != "STORNIERT" { Wahl(titel: "Gutschrift über einen Teilbetrag", text: "Die Rechnung bleibt bestehen.") { ansicht.auswahl = stand.gutschrift(b, voll: false); ansicht.blatt = nil } }
      Wahl(titel: "Nur Status oder Zahlung berichtigen", text: "Versehentlich als bezahlt markiert, falscher Zahlbetrag, Storno oder Mahnung aus Versehen.") { ansicht.blatt = .berichtigen(b.id) }
      HStack { Spacer(); Button("Abbrechen") { ansicht.blatt = nil }.keyboardShortcut(.cancelAction) }
    }.padding(20).frame(width: 460)
  }
}

struct Berichtigen: View {
  let b: Datensatz
  @Environment(Stand.self) private var stand
  @Environment(\.dismiss) private var zu
  @State private var status: String
  @State private var bezahlt: String
  @State private var am: Date
  @State private var mahnstufe: Int
  @State private var grund = ""

  init(b: Datensatz, stand: Stand) {
    self.b = b
    _status = State(initialValue: b.art == "RECHNUNG" && !["STORNIERT", "ENTWURF"].contains(b.status) ? "GUELTIG" : b.status)
    _bezahlt = State(initialValue: geldOhneSymbol(b.cent("bezahltCent")))
    _am = State(initialValue: alsDatum(b.text("bezahltAm")) ?? Date())
    _mahnstufe = State(initialValue: min(4, b.cent("mahnstufe")))
  }
  private var wahl: [(String, String)] {
    let l = b.art == "ANGEBOT" ? [("OFFEN", "Offen"), ("ANGENOMMEN", "Angenommen"), ("ABGELEHNT", "Abgelehnt")]
      : b.art == "GUTSCHRIFT" ? [("OFFEN", "Erstellt (noch nicht ausgezahlt)"), ("BEZAHLT", "Ausgezahlt / verrechnet"), ("STORNIERT", "Storniert")]
      : [("GUELTIG", "Gültig (offen oder bezahlt)"), ("STORNIERT", "Storniert")]
    return l + (stand.darfZurueckAufEntwurf(b) ? [("ENTWURF", "Entwurf (noch nicht versendet)")] : [])
  }
  var body: some View {
    let soll = stand.zuZahlen(b), cent = geldLesen(bezahlt), ersetzt = stand.ersetztDurch(b)
    Bogen(titel: "\(b.artName) \(b.nummer) berichtigen", knopf: "Übernehmen", gesperrt: (cent ?? -1) < 0, ok: {
      if let x = stand.beleg(b.id) { stand.berichtigen(x, status: status, bezahlt: cent ?? 0, am: isoTag(am), mahnstufe: mahnstufe, grund: grund) }; zu()
    }) {
      if let ersetzt { Text("Ersetzt durch \(ersetzt.nummer). Um diese Rechnung wieder gültig zu machen, zuerst die Korrekturrechnung stornieren.").foregroundStyle(Farbe.gelb.farbe) }
      Picker("Status", selection: $status) { ForEach(wahl, id: \.0) { Text($0.1).tag($0.0) } }.disabled(ersetzt != nil)
      if b.art == "RECHNUNG", status != "ENTWURF" {
        TextField("Bereits bezahlt (€)", text: $bezahlt)
        HStack { Button("Unbezahlt") { bezahlt = geldOhneSymbol(0) }; Button("Voll bezahlt (\(geld(soll)))") { bezahlt = geldOhneSymbol(soll) } }
        if (cent ?? 0) > 0 { DatePicker("Bezahlt am", selection: $am, displayedComponents: .date) }
        Picker("Mahnstufe", selection: $mahnstufe) { Text("Keine Mahnung").tag(0); ForEach(mahnstufen.indices, id: \.self) { Text(mahnstufen[$0]).tag($0 + 1) } }
      } else if b.art == "GUTSCHRIFT", status == "BEZAHLT" { DatePicker("Ausgezahlt / verrechnet am", selection: $am, displayedComponents: .date) }
      TextField("Grund (für den Verlauf, optional)", text: $grund)
    }
  }
}

struct EinstellungenAnsicht: View {
  @Environment(Stand.self) private var stand
  @Environment(Postfach.self) private var postfach
  @State private var warnen = false
  /// Mail-Passwörter und Mails gehören zur Anmeldung und gehen mit ihr.
  private func vergissMails() { for k in postfach.konten { Schluesselbund.merke("", "postfach-" + k.art) }; postfach.vergiss() }
  var body: some View {
    TabView {
      Form {
        Section { Text("Diese Angaben stehen auf Rechnungen und Angeboten. Sie gelten für diesen Mac – bitte genauso eintragen wie in den anderen Apps.").foregroundStyle(.secondary) }
        Section("Firma") { felder([("name", "Firmenname"), ("strasse", "Straße und Hausnummer"), ("plzOrt", "PLZ und Ort"), ("telefon", "Telefon"), ("email", "E-Mail"), ("geschaeftsfuehrer", "Geschäftsführer/in"), ("bearbeiter", "Bearbeiter/in (unterschreibt)")]) }
        Section("Steuer und Bank") { felder([("steuer", "Steuernummer"), ("ustId", "USt-IdNr."), ("bank", "Bank"), ("iban", "IBAN"), ("bic", "BIC")]) }
      }.formStyle(.grouped).tabItem { Label("Firmendaten", systemImage: "building.2") }
      Form {
        felder([("zahlungsziel", "Zahlungsziel (Tage)", "14"), ("mwst", "MwSt.-Satz (%)", "19"), ("startRechnung", "Startnummer Rechnungen", "1"), ("startAngebot", "Startnummer Angebote", "1"), ("startGutschrift", "Startnummer Gutschriften", "1"),
          ("finanzAb", "Umsatz zählt ab (JJJJ-MM-TT)", "alles"), ("fuss", "Zusatz in der Fußzeile", ""), ("basiszins", "Basiszinssatz (%)", "1,27"), ("szrKurs", "Kurs Sonderziehungsrecht (€)", "Standard"), ("funktion", "Funktion unter Briefen", "z. B. Disposition"), ("gfAbBetrag", "Geschäftsführung unterschreibt ab (€)", "nie"), ("wiedervorlageTage", "Wiedervorlage neuer Fälle nach (Tagen)", "7")])
      }.formStyle(.grouped).tabItem { Label("Rechnungen", systemImage: "doc.text") }
      Form {
        Section("Planung und Zeiten") {
          Picker("Bundesland (Feiertage)", selection: Binding(get: { stand.einstellung("bundesland", "NW") }, set: { stand.einstellungen["bundesland"] = $0 })) { ForEach(bundeslaender) { Text($0.l).tag($0.k) } }
          Picker("Arbeitswoche", selection: Binding(get: { stand.sechsTageWoche ? "6" : "5" }, set: { stand.einstellungen["arbeitstageWoche"] = $0 })) { Text("5 Tage").tag("5"); Text("6 Tage").tag("6") }
          felder([("tagesbeginn", "Üblicher Beginn", "07:00"), ("tagesdauer", "Übliche Arbeitszeit in Stunden", "8,5"), ("mindestlohn", "Mindestlohn (€)", "gesetzlich")])
        }
        Section("Kostenannahmen für die Statistik") { felder([("kostenPersonalTag", "Person je Tag (€)", "200"), ("kostenFahrzeugTag", "Fahrzeug je Tag (€)", "90"), ("kostenZuschlag", "Arbeitgeberanteil (%)", "30"), ("kostenGemein", "Gemeinkosten vom Umsatz (%)", "0"), ("kostenSelbstbeteiligung", "Selbstbeteiligung je Schaden (€)", "keine")]) }
        Section("Übersicht, Notfall und Vertrieb") { felder([("umsatzZiel", "Umsatzziel je Monat (€)", "keins"), ("dispoTelefon", "Telefon Disposition", ""), ("pannenhilfe", "Telefon Pannenhilfe", ""), ("leistungen", "Leistungen für Anschreiben", "z. B. Möbeltransport und Montage"), ("leitfaden", "Gesprächsleitfaden", "Standard")]) }
        Section("Lager") { felder([("lagerPlaetze", "Stellplätze", "z. B. A1-A20, B1-B10"), ("lagerKapazitaet", "Kapazität in m³", "")]) }
      }.formStyle(.grouped).tabItem { Label("Betrieb", systemImage: "truck.box") }
      DatenEinstellungen().tabItem { Label("Daten", systemImage: "externaldrive") }
      DarstellungEinstellungen().tabItem { Label("Darstellung", systemImage: "sidebar.left") }
      Form {
        if stand.token.isEmpty { Text("Nicht angemeldet"); felder([("apiUrl", "Cloud-Adresse", "Standard")]) }
        else {
          LabeledContent("Angemeldet als", value: "\(stand.name) (\(stand.rolle == "DISPO" ? "Disposition" : "Admin"))")
          Button("Abmelden") { Task { if await stand.abmelden() { vergissMails() } else { warnen = true } } }
          Text("Beim Abmelden werden die Firmendaten von diesem Mac entfernt. In der Cloud bleibt alles erhalten.").font(.callout).foregroundStyle(.secondary)
        }
      }.formStyle(.grouped).tabItem { Label("Cloud", systemImage: "icloud") }
      if stand.istAdmin, !stand.token.isEmpty { BenutzerVerwaltung().tabItem { Label("Benutzer", systemImage: "person.badge.key") } }
    }
    .frame(width: 640, height: 580)
    .alert("Es gibt Änderungen, die noch nicht in der Cloud sind", isPresented: $warnen) {
      Button("Trotzdem abmelden", role: .destructive) { Task { if await stand.abmelden(trotzdem: true) { vergissMails() } } }
      Button("Abbrechen", role: .cancel) {}
    } message: { Text("Beim Abmelden gehen sie verloren.") }
  }
  private func felder(_ l: [(String, String)]) -> some View { felder(l.map { ($0.0, $0.1, "") }) }
  private func felder(_ l: [(String, String, String)]) -> some View {
    ForEach(l, id: \.0) { k, titel, vorgabe in TextField(titel, text: Binding(get: { stand.einstellungen[k] ?? "" }, set: { stand.einstellungen[k] = $0.trimmingCharacters(in: .newlines) }), prompt: Text(vorgabe)) }
  }
}
