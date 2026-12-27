import Foundation

// Schadensfälle – Regeln und Wortlaut wie in web/index.html, Abschnitte „Fachlogik“ und „Aktionen“.

public let fallStatus = [Option("NEU", "Neu", .blau), Option("IN_PRUEFUNG", "In Prüfung", .blau), Option("WARTET_AUF_RUECKMELDUNG", "Wartet auf Rückmeldung", .gelb), Option("BEI_VERSICHERUNG", "Bei Versicherung", .blau),
  Option("VERGLEICH_ANGEBOTEN", "Vergleich angeboten", .blau), Option("ZAHLUNG_OFFEN", "Zahlung offen", .gelb), Option("ERLEDIGT", "Erledigt", .gruen), Option("ABGELEHNT", "Abgelehnt")]
public let schadensarten = [Option("WARE", "Beschädigung der Ware"), Option("GEBAEUDE", "Schaden an Gebäude / Einrichtung"), Option("VERLUST", "Verlust / Fehlmenge"), Option("VERZUG", "Lieferverzug"), Option("FAHRZEUG", "Fahrzeug- / Verkehrsschaden"), Option("SONSTIGES", "Sonstiges")]
public let fallPartner = [Option("", "–"), Option("ANSPRUCHSTELLER", "Geschädigter"), Option("AUFTRAGGEBER", "Auftraggeber"), Option("VERSICHERUNG", "Versicherung"), Option("FAHRER", "Fahrer"), Option("GUTACHTER", "Gutachter / Werkstatt"), Option("INTERN", "Intern")]
public let verlaufArten = [Option("ANGELEGT", "Fall angelegt"), Option("NOTIZ", "Notiz"), Option("ANRUF", "Telefonat"), Option("EMAIL", "E-Mail"), Option("EMAIL_EINGANG", "E-Mail erhalten"), Option("EMAIL_AUSGANG", "E-Mail gesendet"), Option("NACHRICHT", "Nachricht"),
  Option("BRIEF", "Schreiben"), Option("STATUS", "Statusänderung"), Option("WIEDERVORLAGE", "Wiedervorlage"), Option("ANLAGE", "Anlage")]
public let fallFelder = [
  Abschnitt("Geschädigter", [Feld("kundeName", "Name"), Feld("kundeFirma", "Firma"), Feld("kundeTelefon", "Telefon"), Feld("kundeEmail", "E-Mail"), Feld("kundeAnschrift", "Anschrift", .lang), Feld("kundenAktenzeichen", "Zeichen / Aktenzeichen")]),
  Abschnitt("Schaden", [Feld("schadensdatum", "Schadensdatum", .datum), Feld("meldedatum", "Gemeldet am", .datum), Feld("schadensart", "Schadensart", .wahl(schadensarten)), Feld("beschreibung", "Was ist passiert?", .lang), Feld("schadensort", "Schadensort / Lieferadresse"), Feld("forderungCent", "Geforderter Betrag", .geld)]),
  Abschnitt("Auftraggeber", [Feld("auftraggeber", "Firma"), Feld("auftraggeberKontakt", "Ansprechpartner"), Feld("auftraggeberTelefon", "Telefon"), Feld("auftraggeberEmail", "E-Mail"), Feld("auftraggeberZeichen", "Zeichen des Auftraggebers", hilfe: "steht im Mailbetreff"), Feld("auftragsReferenz", "Auftrags- / Lieferschein-Nr.")]),
  Abschnitt("Transport", [Feld("tour", "Tour"), Feld("fahrzeug", "Fahrzeug / Kennzeichen"), Feld("fahrer", "Fahrer"), Feld("beifahrer1", "Beifahrer 1"), Feld("beifahrer2", "Beifahrer 2")]),
  Abschnitt("Bearbeitung", [Feld("status", "Status", .wahl(fallStatus)), Feld("wiedervorlageAm", "Wiedervorlage am", .datum), Feld("wartetAuf", "Wartet auf", .wahl(fallPartner)), Feld("wiedervorlageNotiz", "Nächster Schritt")]),
  Abschnitt("Regulierung", [Feld("vergleichCent", "Vergleichs- / Regulierungsbetrag", .geld), Feld("zahlungsfrist", "Zahlungsfrist", .datum), Feld("versicherungsNummer", "Schadennummer der Versicherung"), Feld("gewicht", "Gewicht der Sendung in kg", hilfe: "für die Haftungsgrenze")]),
]
public enum FallFilter: String, CaseIterable, Identifiable, Sendable { case faellig = "Fällig", offen = "Offen", abgeschlossen = "Abgeschlossen", alle = "Alle"; public var id: String { rawValue } }

public enum FallEmpfaenger: Sendable { case geschaedigter, auftraggeber, dritte }
public enum FallVorlage: String, CaseIterable, Identifiable, Sendable {
  case eingangsbestaetigung = "Eingangsbestätigung", unterlagen = "Unterlagen anfordern", erinnerung = "Erinnerung", zwischenbescheid = "Zwischenbescheid", ablehnung = "Ablehnung", vergleich = "Vergleichsangebot",
    schadensmitteilung = "Schadensmitteilung", auftragsunterlagen = "Auftragsunterlagen anfordern", sachstandAuftraggeber = "Sachstand mitteilen", abschluss = "Abschluss mitteilen", sachstandsanfrage = "Sachstandsanfrage", versicherung = "Schadenmeldung an die Versicherung"
  public var id: String { rawValue }
  public var empfaenger: FallEmpfaenger {
    switch self {
    case .schadensmitteilung, .auftragsunterlagen, .sachstandAuftraggeber, .abschluss: .auftraggeber
    case .sachstandsanfrage, .versicherung: .dritte
    default: .geschaedigter
    }
  }
}
public struct Schreiben: Sendable {
  public var an: String, betreff: String, text: String
  public init(an: String, betreff: String, text: String) { self.an = an; self.betreff = betreff; self.text = text }
}

@MainActor public extension Stand {
  func fallOffen(_ f: Datensatz) -> Bool { !["ERLEDIGT", "ABGELEHNT"].contains(f.status) }
  func anzeigeName(_ f: Datensatz) -> String { let n = zeile([f.text("kundeName"), f.text("kundeFirma")]); return n.isEmpty ? "Fall " + f.text("fallnummer") : n }
  func faelligkeit(_ f: Datensatz) -> (text: String, farbe: Farbe, faellig: Bool) {
    guard fallOffen(f), !f.text("wiedervorlageAm").isEmpty else { return ("Keine Wiedervorlage", .grau, false) }
    let t = tageBis(f.text("wiedervorlageAm"))
    return t < 0 ? (t == -1 ? "seit gestern überfällig" : "seit \(-t) Tagen überfällig", .rot, true) : t == 0 ? ("heute fällig", .gelb, true) : (t == 1 ? "morgen fällig" : "in \(t) Tagen fällig", .grau, false)
  }
  func faelle(_ filter: FallFilter, suche: String = "") -> [Datensatz] {
    let worte = suche.lowercased().split(whereSeparator: \.isWhitespace)
    let felder = ["fallnummer", "kundeName", "kundeFirma", "kundeTelefon", "kundeEmail", "kundenAktenzeichen", "auftraggeber", "auftraggeberKontakt", "auftraggeberTelefon", "auftraggeberEmail", "auftraggeberZeichen", "auftragsReferenz", "tour", "fahrzeug", "fahrer", "beifahrer1", "beifahrer2", "schadensort", "beschreibung", "versicherungsNummer"]
    let rang = { (f: Datensatz) -> (Int, Int, String) in self.fallOffen(f) ? (0, f.text("wiedervorlageAm").isEmpty ? 1 : 0, f.text("wiedervorlageAm")) : (1, 1, "") }
    return alle("faelle").filter { f in
      switch filter { case .faellig: faelligkeit(f).faellig; case .offen: fallOffen(f); case .abgeschlossen: !fallOffen(f); case .alle: true }
    }.filter { f in
      guard !worte.isEmpty else { return true }
      let heu = (felder.map(f.text) + [fallStatus.wort(f.status).l]).joined(separator: "\n").lowercased(); return worte.allSatisfy { heu.contains($0) }
    }.sorted { a, b in rang(a) != rang(b) ? rang(a) < rang(b) : (a.text("geaendertAm"), a.id) > (b.text("geaendertAm"), b.id) }
  }
  func verlauf(_ f: Datensatz) -> [Datensatz] { mitFeld("verlauf", "fallId", f.id).sorted { ($0.text("zeitpunkt"), $0.id) > ($1.text("zeitpunkt"), $1.id) } }
  func schaeden(tour t: Datensatz) -> [Datensatz] { mitFeld("faelle", "tourId", t.id) }
  func schaeden(fahrzeug z: Datensatz) -> [Datensatz] { let k = kzNormal(z.text("kennzeichen")); return k.isEmpty ? [] : alle("faelle").filter { kzNormal($0.text("fahrzeug")).contains(k) } }
  func schaeden(mitarbeiter m: Datensatz) -> [Datensatz] {
    let je = gepuffert("fallTeam") { () -> [String: [Datensatz]] in
      var r: [String: [Datensatz]] = [:]
      for f in alle("faelle") {
        var ids = Set([f.text("fahrerId")] + (satz("touren", f.text("tourId")).map(team) ?? []))
        for k in ["fahrer", "beifahrer1", "beifahrer2"] { if let m = mitarbeiterNamens(f.text(k)) { ids.insert(m.id) } }
        for id in ids where !id.isEmpty { r[id, default: []].append(f) }
      }
      return r
    }
    return je[m.id] ?? []
  }
  func gehoert(_ f: Datensatz, zu firma: Datensatz) -> Bool { f.text("auftraggeberUuid").isEmpty ? !f.text("auftraggeber").isEmpty && normal(f.text("auftraggeber")) == normal(firma.text("name")) : f.text("auftraggeberUuid") == firma.id }
  /// Auch gelöschte Fälle zählen – späte Antworten „[Fall …]“ sollen nicht im falschen Fall landen.
  func naechsteFallnummer(_ jahr: String = String(heute().prefix(4))) -> String {
    let n = (tabellen["faelle"] ?? [:]).values.map { $0.text("fallnummer") }.filter { $0.hasPrefix(jahr + "-") }.compactMap { Int($0.dropFirst(5)) }.max() ?? 0
    return jahr + "-" + String(format: "%03d", n + 1)
  }

  // MARK: Ändern

  func vermerkeFall(_ id: String, _ typ: String, _ text: String, am: String = "") { merke("verlauf", Datensatz(["id": .text(kennung()), "fallId": .text(id), "zeitpunkt": .text(am.isEmpty ? jetztIso() : am), "typ": .text(typ), "text": .text(text)])) }
  internal func merkeFall(_ f: Datensatz) {
    var f = f
    if !fallOffen(f) { f.felder["wiedervorlageAm"] = .null; f.felder["wartetAuf"] = .null; f.setze("wiedervorlageNotiz", "") } // abgeschlossen: keine Wiedervorlage mehr
    if f.text("wartetAuf").isEmpty { f.felder["wartetAuf"] = .null }
    merke("faelle", f)
  }
  private func wvText(_ f: Datensatz) -> String {
    guard !f.text("wiedervorlageAm").isEmpty else { return "Keine Wiedervorlage geplant" }
    let s = f.text("wiedervorlageNotiz").trimmingCharacters(in: .whitespaces)
    return "Wiedervorlage am " + datumText(f.text("wiedervorlageAm")) + (f.text("wartetAuf").isEmpty ? "" : " · wartet auf " + fallPartner.text(f.text("wartetAuf"))) + (s.isEmpty ? "" : " · " + s)
  }
  func neuerFall(_ vorgabe: [String: Wert] = [:]) -> Datensatz {
    Datensatz(["id": .text(kennung()), "status": .text("NEU"), "schadensart": .text("WARE"), "meldedatum": .text(heute()), "wiedervorlageAm": .text(plusTage(heute(), max(1, Int(einstellung("wiedervorlageTage", "7")) ?? 7)))].merging(vorgabe) { $1 })
  }
  /// Fall aus einer Tour: Auftraggeber, Fahrzeug und Team sind schon ausgefüllt.
  func neuerFall(tour t: Datensatz) -> Datensatz {
    let b = beifahrer(t).map(maName)
    return neuerFall(["tourId": .text(t.id), "schadensdatum": .text(t.text("datum")), "auftraggeber": .text(auftraggeberName(t)), "tour": .text(zeile([t.text("tourNr"), t.text("name")], " – ")), "fahrzeug": .text(t.text("kennzeichen")), "fahrer": .text(maName(t.text("fahrerId"))),
      "beifahrer1": .text(b.first ?? ""), "beifahrer2": .text(b.dropFirst().first ?? ""), "kundeName": .text(t.text("kundeName")), "kundeTelefon": .text(t.text("kundeTelefon")), "kundeEmail": .text(t.text("kundeEmail")), "schadensort": .text(t.text("kundeAdresse"))])
  }
  /// Neuen Fall anlegen oder Änderungen speichern; Status und Wiedervorlage landen im Verlauf.
  func speichereFall(_ f: Datensatz) {
    var f = verknuepfeFirma(f)
    guard let alt = satz("faelle", f.id) else {
      f.setze("fallnummer", naechsteFallnummer()); f.setze("erstelltAm", jetztIso()); merkeFall(f); vermerkeFall(f.id, "ANGELEGT", "Fall \(f.text("fallnummer")) angelegt"); return
    }
    merkeFall(f)
    if alt.status != f.status { vermerkeFall(f.id, "STATUS", "Status: \(fallStatus.wort(alt.status).l) → \(fallStatus.wort(f.status).l)") }
    if fallOffen(f), alt.text("wiedervorlageAm") != f.text("wiedervorlageAm") { vermerkeFall(f.id, "WIEDERVORLAGE", wvText(f)) }
  }
  func setzeFallStatus(_ f: Datensatz, _ status: String, notiz: String = "") {
    let n = notiz.trimmingCharacters(in: .whitespacesAndNewlines); guard f.status != status || !n.isEmpty else { return }
    var neu = f; neu.setze("status", status); merkeFall(neu)
    vermerkeFall(f.id, "STATUS", "Status: \(fallStatus.wort(f.status).l) → \(fallStatus.wort(status).l)" + (n.isEmpty ? "" : "\n" + n))
  }
  /// Kontakt festhalten und nächste Wiedervorlage setzen.
  func hakeNach(_ f: Datensatz, _ kanal: String, _ ergebnis: String, am: String, wartetAuf: String, schritt: String) {
    var f = f; f.setzeDatum("wiedervorlageAm", am); f.setze("wartetAuf", wartetAuf); f.setze("wiedervorlageNotiz", schritt.trimmingCharacters(in: .whitespaces)); merkeFall(f)
    let e = ergebnis.trimmingCharacters(in: .whitespacesAndNewlines); vermerkeFall(f.id, kanal, (e.isEmpty ? "Nachgehakt" : e) + "\n" + wvText(f))
  }
  func setzeWiedervorlage(_ f: Datensatz, am: String, wartetAuf: String? = nil, schritt: String? = nil) {
    var f = f; f.setzeDatum("wiedervorlageAm", am); if let wartetAuf { f.setze("wartetAuf", wartetAuf) }; if let schritt { f.setze("wiedervorlageNotiz", schritt) }; merkeFall(f); vermerkeFall(f.id, "WIEDERVORLAGE", wvText(f))
  }
  /// Verlauf und Anlagen entfernt die Cloud zusammen mit dem Fall; hier verschwinden sie sofort.
  func loescheFall(_ f: Datensatz) {
    for v in verlauf(f) { vergiss("verlauf", v.id) }
    for a in anlagen(f.id) { try? FileManager.default.removeItem(at: anlageDatei(a)); vergiss("anlagen", a.id) }
    entferne("faelle", f)
  }
  private func verknuepfeFirma(_ f: Datensatz) -> Datensatz {
    var f = f; let name = f.text("auftraggeber").trimmingCharacters(in: .whitespaces)
    guard !name.isEmpty else { f.setze("auftraggeberUuid", ""); return f }
    let bisher = firma(f.text("auftraggeberUuid")).flatMap { normal($0.text("name")) == normal(name) ? $0 : nil }, id = (bisher ?? firmaNamens(name))?.id ?? speichereFirma(Datensatz(["name": .text(name), "status": .text("AKTIV")]))
    uebernimmKontakt(id, name: f.text("auftraggeberKontakt"), telefon: f.text("auftraggeberTelefon"), email: f.text("auftraggeberEmail"))
    f.setze("auftraggeberUuid", id); return f
  }

  // MARK: Schreiben

  private func spaet(_ f: Datensatz) -> (tag: String, tage: Int) {
    let tag = satz("touren", f.text("tourId"))?.text("datum") ?? f.text("schadensdatum")
    return (tag, tag.isEmpty || f.text("meldedatum").isEmpty ? 0 : tageZwischen(tag, f.text("meldedatum")))
  }
  /// Kurze, haftungsneutrale Nachrichten. Der Auftraggeber erfährt Name und Schaden, aber keine Kontaktdaten und keine Forderung.
  func schreiben(_ v: FallVorlage, _ f: Datensatz) -> Schreiben {
    func t(_ k: String) -> String { f.text(k).trimmingCharacters(in: .whitespacesAndNewlines) }
    func wenn(_ vor: String, _ w: String) -> String { w.isEmpty ? "" : vor + w }
    let vorfall = f.text("schadensdatum").isEmpty ? "zu dem gemeldeten Vorfall" : "zum Vorfall vom " + datumText(f.text("schadensdatum")), frist = datumText(plusTage(heute(), 14)), kunde = zeile([t("kundeName"), t("kundeFirma")], ", ")
    let art = schadensarten.text(f.text("schadensart")).isEmpty ? "Sonstiges" : schadensarten.text(f.text("schadensart")), stand = fallStatus.wort(f.status).l, datum = datumText(f.text("schadensdatum"))
    let auftrag = zeile([wenn("Auftrag: ", t("auftragsReferenz")), wenn("Lieferung vom: ", datum), wenn("Empfänger der Lieferung: ", kunde), "Schadensart: " + art, wenn("Gemeldeter Schaden: ", t("beschreibung"))], "\n")
    let absaetze: [String]
    switch v {
    case .eingangsbestaetigung: absaetze = ["wir bestätigen den Eingang Ihrer Schadensmeldung \(vorfall).", "Wir prüfen den Sachverhalt und melden uns unaufgefordert bei Ihnen, sobald die Prüfung abgeschlossen ist.", "Diese Nachricht bestätigt ausschließlich den Eingang Ihrer Meldung. Eine Aussage zur Haftung ist damit nicht verbunden."]
    case .unterlagen: absaetze = ["für die weitere Prüfung Ihrer Schadensmeldung \(vorfall) benötigen wir noch folgende Unterlagen:", "– Fotos des Schadens (Gesamtansicht und Detailaufnahmen)\n– Kaufbeleg oder Rechnung\n– Lieferschein, gegebenenfalls mit Schadensvermerk", "Bitte senden Sie uns die Unterlagen bis zum \(frist) zu. Sobald sie vorliegen, setzen wir die Prüfung fort."]
    case .erinnerung: absaetze = ["wir kommen zurück auf unsere Nachricht \(vorfall). Bislang liegt uns dazu keine Rückmeldung vor.", "Bitte melden Sie sich bis zum \(frist) bei uns, damit wir den Vorgang weiter bearbeiten können."]
    case .zwischenbescheid: absaetze = ["die Prüfung Ihrer Schadensmeldung \(vorfall) dauert noch an.", "Wir melden uns voraussichtlich bis zum \(frist) wieder bei Ihnen. Sollten sich in der Zwischenzeit neue Informationen ergeben, teilen Sie uns diese gern mit."]
    case .schadensmitteilung: absaetze = ["wir möchten Sie darüber informieren, dass uns zu einer Lieferung aus Ihrem Auftrag eine Schadensmeldung vorliegt:", auftrag, "Wir prüfen den Sachverhalt und halten Sie über den weiteren Verlauf auf dem Laufenden. Eine Aussage zur Haftung ist mit dieser Mitteilung nicht verbunden."]
    case .auftragsunterlagen: absaetze = ["für die Prüfung des folgenden Schadensfalls aus Ihrem Auftrag bitten wir um Unterstützung:", auftrag, "Bitte senden Sie uns, soweit vorhanden:\n– Lieferschein bzw. Auftragsbestätigung\n– Angaben zur gelieferten Ware (Artikel, Zustand bei Übergabe an uns)\n– Hinweise, die Ihnen der Kunde zu dem Schaden gegeben hat", "Für eine Rückmeldung bis zum \(frist) wären wir dankbar."]
    case .sachstandAuftraggeber: absaetze = ["zum folgenden Schadensfall aus Ihrem Auftrag möchten wir Sie über den aktuellen Stand informieren:", auftrag, "Stand der Bearbeitung: \(stand).", "Wir melden uns, sobald es Neuigkeiten gibt."]
    case .abschluss: absaetze = ["der folgende Schadensfall aus Ihrem Auftrag ist abgeschlossen:", auftrag, "Stand: \(stand). Von unserer Seite sind keine weiteren Schritte erforderlich.", "Vielen Dank für Ihre Unterstützung."]
    case .sachstandsanfrage:
      let l = zeile([wenn("Geschädigter: ", kunde), wenn("Schadensdatum: ", datum), wenn("Schadennummer: ", t("versicherungsNummer")), wenn("Auftrag: ", t("auftragsReferenz")), wenn("Tour: ", t("tour"))], "\n")
      absaetze = ["wir bitten um Mitteilung des aktuellen Bearbeitungsstands zu folgendem Schadensfall:", l.isEmpty ? "Vorgang " + t("fallnummer") : l, "Für eine Rückmeldung bis zum \(frist) wären wir dankbar."]
    case .ablehnung:
      let s = spaet(f)
      absaetze = ["wir haben Ihre Schadensmeldung \(vorfall) geprüft.", "Nach Prüfung des Sachverhalts sehen wir keine Grundlage für eine Regulierung durch uns. " + (s.tage > 7 ? "Die Ware wurde am \(datumText(s.tag)) ohne Vermerk abgeliefert; der Schaden wurde uns erst am \(datumText(f.text("meldedatum"))) und damit \(s.tage) Tage später angezeigt." : "[Begründung, z. B. Ablieferung ohne Vermerk, Schaden nicht beim Transport entstanden]"),
        "Sollten Ihnen Unterlagen vorliegen, die den Sachverhalt anders darstellen, senden Sie uns diese gern zu. Wir prüfen sie dann erneut."]
    case .vergleich: absaetze = ["zur gütlichen Erledigung Ihrer Schadensmeldung \(vorfall) bieten wir Ihnen – ohne Anerkennung einer Rechtspflicht – einen Betrag von \(f.zahl("vergleichCent") == nil ? "[Betrag]" : geld(f.cent("vergleichCent"))) an.", "Mit der Zahlung wären sämtliche Ansprüche aus diesem Vorfall abgegolten.", "Bitte teilen Sie uns bis zum \(frist) mit, ob Sie das Angebot annehmen, und nennen Sie uns Kontoinhaber und IBAN für die Überweisung."]
    case .versicherung:
      absaetze = ["hiermit melden wir Ihnen folgenden Schadensfall:", zeile([wenn("Schadensdatum: ", datum), wenn("Gemeldet am: ", datumText(f.text("meldedatum"))), wenn("Schadensort: ", t("schadensort")), kunde.isEmpty ? "" : "Anspruchsteller: " + zeile([kunde, t("kundeAnschrift").replacingOccurrences(of: "\n+", with: ", ", options: .regularExpression)], ", "),
        wenn("Auftraggeber: ", t("auftraggeber")), wenn("Auftrag: ", t("auftragsReferenz")), wenn("Fahrzeug: ", t("fahrzeug")), wenn("Fahrer: ", t("fahrer")), "Schadensart: " + art, wenn("Hergang: ", t("beschreibung")), f.zahl("forderungCent") == nil ? "" : "Geforderter Betrag: " + geld(f.cent("forderungCent")), t("gewicht").isEmpty ? "" : "Gewicht der Sendung: \(t("gewicht")) kg"], "\n"),
        "Fotos und Unterlagen fügen wir bei bzw. reichen sie nach. Bitte bestätigen Sie den Eingang und teilen Sie uns Ihre Schadennummer mit."]
    }
    let vom = { (d: String) in d.isEmpty ? "" : " vom " + datumText(d) }, melde = f.text("meldedatum").isEmpty ? f.text("schadensdatum") : f.text("meldedatum")
    let an, name, was, zeichen: String
    switch v.empfaenger {
    case .geschaedigter: an = t("kundeEmail"); name = t("kundeName"); was = "Ihre Schadensmeldung" + vom(melde); zeichen = wenn("Ihr Zeichen ", t("kundenAktenzeichen"))
    case .auftraggeber: an = t("auftraggeberEmail"); name = t("auftraggeberKontakt"); was = "Schadensfall" + vom(f.text("schadensdatum")); zeichen = wenn("Ihr Auftrag ", t("auftragsReferenz"))
    case .dritte: an = ""; name = ""; was = (v == .versicherung ? "Schadenmeldung" : "Sachstandsanfrage Schadensfall") + vom(f.text("schadensdatum")); zeichen = wenn("Ihr Zeichen ", t("versicherungsNummer").isEmpty ? t("kundenAktenzeichen") : t("versicherungsNummer"))
    }
    let titel = v == .ablehnung ? "Ergebnis unserer Prüfung" : v.empfaenger == .dritte ? "" : v.rawValue
    let agZeichen = wenn(v.empfaenger == .auftraggeber ? "Ihr Zeichen " : "Bezug ", t("auftraggeberZeichen"))
    let ab = mengeLesen(einstellung("gfAbBetrag")) ?? 0, betrag = f.zahl("vergleichCent") ?? f.zahl("forderungCent") ?? 0, chef = ab > 0 && betrag >= ab * 100 && !einstellung("geschaeftsfuehrer").isEmpty
    let gruss = chef ? "Mit freundlichen Grüßen\n\n" + unterschrift(chef: true) : zeile(["Mit freundlichen Grüßen" + wenn("\n\ni.A. ", einstellung("bearbeiter")), einstellung("funktion"), einstellung("name")], "\n")
    return Schreiben(an: an, betreff: zeile([was, titel, agZeichen, zeichen, wenn("unser Vorgang ", t("fallnummer"))], " – "), text: (name.isEmpty ? "Sehr geehrte Damen und Herren," : "Guten Tag \(name),") + "\n\n" + absaetze.joined(separator: "\n\n") + "\n\n" + gruss)
  }
  /// Brief nach DIN 5008 (Anschriftfeld für Fensterumschlag).
  func briefHtml(an: [String], betreff: String, text: String, empfang: String = "") -> String {
    let firma = einstellung("name"), ort = einstellung("plzOrt").replacingOccurrences(of: "^\\d+\\s*", with: "", options: .regularExpression)
    return """
    <!doctype html><html lang="de"><head><meta charset="utf-8"><title>\(esc(betreff))</title><style>body{font:11pt/1.5 Arial,Helvetica,sans-serif;color:#111;margin:0}.blatt{padding:0 20mm 0 25mm}.firma{text-align:right;font-weight:bold;font-size:13pt;height:25mm}
    .absender{font-size:7.5pt;border-bottom:1px solid #999;display:inline-block}.empf{margin-top:3mm;height:30mm;white-space:pre-line}.datum{text-align:right;margin-top:8mm}h1{font-size:11pt;margin:8mm 0 6mm}.text{white-space:pre-wrap}.fuss{margin-top:14mm;font-size:7.5pt;color:#444;border-top:1px solid #999;padding-top:2mm}</style></head><body><div class="blatt">
    <div class="firma">\(esc(firma))</div><div class="absender">\(esc(zeile([firma, einstellung("strasse"), einstellung("plzOrt")])))</div><div class="empf">\(esc(an.filter { !$0.isEmpty }.joined(separator: "\n")))</div>
    <div class="datum">\(esc(zeile([ort, datumText(heute())], ", ")))</div><h1>\(esc(betreff))</h1><div class="text">\(esc(text))</div>\(empfang.isEmpty ? "" : "<div style=\"margin-top:10mm;border-top:1px dashed #999;padding-top:3mm\"><b>Empfangsbestätigung</b><p>Ich habe dieses Schreiben am ____________________ erhalten.</p><p style=\"margin-top:14mm;border-top:1px solid #111;font-size:8.5pt\">Ort, Datum, Unterschrift \(esc(empfang))</p></div>")<div class="fuss">\(esc(zeile([firma, einstellung("strasse"), einstellung("plzOrt"), einstellung("telefon"), einstellung("email")])))</div></div></body></html>
    """
  }
  func briefAnschrift(_ v: FallVorlage, _ f: Datensatz) -> [String] {
    switch v.empfaenger {
    case .geschaedigter: return [f.text("kundeFirma"), f.text("kundeName")] + f.text("kundeAnschrift").components(separatedBy: "\n")
    case .auftraggeber: let a = rechnungsAdresse(f.text("auftraggeberUuid")); return [f.text("auftraggeber"), f.text("auftraggeberKontakt"), a?.text("strasse") ?? "", a.map { zeile([$0.text("plz"), $0.text("ort")], " ") } ?? ""]
    case .dritte: return []
    }
  }
  func zusammenfassung(_ f: Datensatz) -> String {
    let oder = { (s: String) in s.trimmingCharacters(in: .whitespaces).isEmpty ? "unbekannt" : s.trimmingCharacters(in: .whitespaces) }, bf = zeile([f.text("beifahrer1"), f.text("beifahrer2")], ", ")
    let wer = zeile([f.text("fahrer").isEmpty ? "" : "Fahrer: " + f.text("fahrer"), bf.isEmpty ? "" : "Beifahrer: " + bf], ", "), tour = zeile([zeile([f.text("tour"), f.text("fahrzeug")], " / "), wer.isEmpty ? "" : "(\(wer))"], " ")
    func wenn(_ vor: String, _ w: String) -> String { w.isEmpty ? "" : vor + w }
    let betrag = { (k: String) in f.zahl(k) == nil ? "" : geld(f.cent(k)) }
    return zeile(["Schadensfall " + f.text("fallnummer"), "Status: " + fallStatus.wort(f.status).l, "Geschädigter: " + oder(zeile([f.text("kundeName"), f.text("kundeFirma")], ", ")), "Kontakt Geschädigter: " + oder(zeile([f.text("kundeTelefon"), f.text("kundeEmail")])),
      wenn("Zeichen des Geschädigten: ", f.text("kundenAktenzeichen")), "Schadensdatum: " + oder(datumText(f.text("schadensdatum"))), "Tour/Fahrzeug: " + oder(tour), wenn("Auftraggeber/Auftrag: ", zeile([f.text("auftraggeber"), f.text("auftragsReferenz")])),
      wenn("Kontakt Auftraggeber: ", zeile([f.text("auftraggeberKontakt"), f.text("auftraggeberTelefon"), f.text("auftraggeberEmail")])), wenn("Zeichen des Auftraggebers: ", f.text("auftraggeberZeichen")), wenn("Schadensort: ", f.text("schadensort")),
      "Schaden: \(schadensarten.text(f.text("schadensart")).isEmpty ? "Sonstiges" : schadensarten.text(f.text("schadensart"))) – \(oder(f.text("beschreibung")))", "Schadenshöhe: " + oder(betrag("forderungCent")), wenn("Vergleich/Regulierung: ", betrag("vergleichCent")),
      wenn("Zahlungsfrist: ", datumText(f.text("zahlungsfrist"))), wenn("Schadennummer Versicherung: ", f.text("versicherungsNummer")), "Anlagen: \(anlagen(f.id).count)", fallOffen(f) && !f.text("wiedervorlageAm").isEmpty ? wvText(f) : ""], "\n")
  }
  func faelleCsv() -> String {
    let euro = { (f: Datensatz, k: String) in f.zahl(k) == nil ? "" : geldOhneSymbol(f.cent(k)) }, tag = { (iso: String) in alsZeitpunkt(iso).map { datumText(isoTag($0)) } ?? "" }
    return csv([["Fall-Nr.", "Status", "Tour", "Fahrzeug", "Fahrer", "Beifahrer 1", "Beifahrer 2", "Schadensdatum", "Gemeldet am", "Geschädigter", "Firma Geschädigter", "Telefon Geschädigter", "E-Mail Geschädigter", "Anschrift Geschädigter", "Zeichen des Geschädigten", "Auftraggeber", "Ansprechpartner Auftraggeber",
      "Telefon Auftraggeber", "E-Mail Auftraggeber", "Zeichen Auftraggeber", "Auftrags-Nr.", "Schadensart", "Schadensbeschreibung", "Schadensort", "Forderung (EUR)", "Vergleich (EUR)", "Zahlungsfrist", "Schadennr. Versicherung", "Wartet auf", "Wiedervorlage", "Nächster Schritt", "Anlagen", "Angelegt am", "Geändert am"]]
      + alle("faelle").sorted { $0.text("fallnummer") < $1.text("fallnummer") }.map { f in
        [f.text("fallnummer"), fallStatus.wort(f.status).l] + ["tour", "fahrzeug", "fahrer", "beifahrer1", "beifahrer2"].map(f.text) + [datumText(f.text("schadensdatum")), datumText(f.text("meldedatum"))]
          + ["kundeName", "kundeFirma", "kundeTelefon", "kundeEmail", "kundeAnschrift", "kundenAktenzeichen", "auftraggeber", "auftraggeberKontakt", "auftraggeberTelefon", "auftraggeberEmail", "auftraggeberZeichen", "auftragsReferenz"].map(f.text)
          + [schadensarten.text(f.text("schadensart")), f.text("beschreibung"), f.text("schadensort"), euro(f, "forderungCent"), euro(f, "vergleichCent"), datumText(f.text("zahlungsfrist")), f.text("versicherungsNummer"), f.text("wartetAuf").isEmpty ? "" : fallPartner.text(f.text("wartetAuf")),
            datumText(f.text("wiedervorlageAm")), f.text("wiedervorlageNotiz"), String(anlagen(f.id).count), tag(f.text("erstelltAm")), tag(f.text("geaendertAm"))]
      })
  }
}
