import Foundation

// Firmen (Auftraggeber) mit Kontakten, Adressen, Preisen und Historie – Regeln wie in web/index.html, Abschnitt „CRM“.

public let firmenStatus = [Option("AKTIV", "Aktiv", .gruen), Option("INTERESSENT", "Interessent", .blau), Option("PAUSIERT", "Pausiert", .gelb), Option("EHEMALIG", "Ehemalig")]
public let adressArten = [Option("HAUPTSITZ", "Hauptsitz"), Option("LAGER", "Lager"), Option("FILIALE", "Filiale"), Option("RECHNUNG", "Rechnungsadresse"), Option("SONSTIGE", "Sonstige")]
public let kontaktArten = [Option("ANRUF", "Anruf"), Option("EMAIL", "E-Mail"), Option("TREFFEN", "Treffen"), Option("ANGEBOT", "Angebot"), Option("SONSTIGES", "Sonstiges")]
public let chancenPhasen = [Option("ANFRAGE", "Anfrage", .blau), Option("ANGEBOT", "Angebot", .blau), Option("VERHANDLUNG", "Verhandlung", .gelb), Option("GEWONNEN", "Gewonnen", .gruen), Option("VERLOREN", "Verloren")]
public let kontaktPauseTage = 60
public let firmaFelder = [
  Abschnitt("Firma", [Feld("name", "Firma", pflicht: true), Feld("rechtsform", "Rechtsform", hilfe: "z. B. GmbH"), Feld("status", "Status", .wahl(firmenStatus)), Feld("telefon", "Telefon"), Feld("email", "E-Mail"), Feld("website", "Website"),
    Feld("schlagworte", "Schlagworte", hilfe: "durch Komma getrennt"), Feld("aliase", "Frühere / andere Namen", hilfe: "durch Komma – Touren mit diesen Namen gehören zu dieser Firma")]),
  Abschnitt("Rechnung", [Feld("kundennummer", "Kundennummer"), Feld("ustId", "USt-IdNr."), Feld("zahlungszielTage", "Zahlungsziel in Tagen", hilfe: "leer = Standard"), Feld("leitwegId", "Leitweg-ID / Käuferreferenz"), Feld("eRechnungEmail", "E-Mail für E-Rechnungen"),
    Feld("rechnungBank", "Abweichende Bank"), Feld("rechnungIban", "Abweichende IBAN"), Feld("rechnungBic", "Abweichende BIC")]),
  Abschnitt("Hinweise", [Feld("fahrerHinweis", "Fester Hinweis für die Fahrer", .lang), Feld("notizen", "Notizen", .lang)]),
]
/// Was an einer Firma hängt.
public struct Firmenteil: Identifiable, Sendable {
  public let tabelle: String, titel: String, einzahl: String, felder: [Feld]
  public var id: String { tabelle }
}
public let firmenteile = [
  Firmenteil(tabelle: "ansprechpartner", titel: "Ansprechpartner", einzahl: "Ansprechpartner", felder: [Feld("name", "Name", pflicht: true), Feld("thema", "Zuständig für", hilfe: "Disposition, Abrechnung, Schäden …"), Feld("telefon", "Telefon"), Feld("email", "E-Mail"), Feld("notiz", "Notiz", .lang)]),
  Firmenteil(tabelle: "adressen", titel: "Adressen", einzahl: "Adresse", felder: [Feld("art", "Art", .wahl(adressArten)), Feld("strasse", "Straße und Hausnummer"), Feld("plz", "PLZ"), Feld("ort", "Ort", pflicht: true), Feld("notiz", "Notiz", .lang)]),
  Firmenteil(tabelle: "preise", titel: "Preise", einzahl: "Preis", felder: [Feld("bezeichnung", "Bezeichnung", pflicht: true, hilfe: "Einsatzart oder Ziel, z. B. Tour 12 – Hamburg"), Feld("betragCent", "Betrag", .geld), Feld("einheit", "Einheit", hilfe: "pro Tour, pro km …"), Feld("gueltigAb", "Gültig ab", .datum), Feld("notiz", "Notiz", .lang)]),
  Firmenteil(tabelle: "aufgaben", titel: "Wiedervorlagen", einzahl: "Wiedervorlage", felder: [Feld("text", "Was ist zu tun?", pflicht: true), Feld("faelligAm", "Fällig am", .datum), Feld("kontakt", "Ansprechpartner"), Feld("erledigt", "Erledigt", .ja(false))]),
  Firmenteil(tabelle: "chancen", titel: "Verkaufschancen", einzahl: "Verkaufschance", felder: [Feld("titel", "Worum geht es?", pflicht: true), Feld("phase", "Phase", .wahl(chancenPhasen)), Feld("wertCent", "Geschätzter Wert", .geld), Feld("erwartetAm", "Entscheidung erwartet bis", .datum), Feld("notiz", "Notiz", .lang)]),
  Firmenteil(tabelle: "dokumente", titel: "Dokumente und Links", einzahl: "Dokument", felder: [Feld("titel", "Titel", pflicht: true), Feld("link", "Link oder Pfad"), Feld("notiz", "Notiz", .lang)]),
  Firmenteil(tabelle: "aktivitaeten", titel: "Kontakthistorie", einzahl: "Kontakt", felder: [Feld("datum", "Datum", .datum, pflicht: true), Feld("art", "Art", .wahl(kontaktArten)), Feld("kontakt", "Ansprechpartner"), Feld("text", "Was wurde besprochen?", .lang, pflicht: true)]),
]
public struct Kundenwert: Sendable { public let umsatz: Int, klasse: String }
private func liste(_ s: String) -> [String] { var schon: Set<String> = []; return s.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && schon.insert(normal($0)).inserted } }

@MainActor public extension Stand {
  func voll(_ f: Datensatz) -> String { zeile([f.text("name"), f.text("rechtsform")], " ") }
  func schlagworte(_ f: Datensatz) -> [String] { liste(f.text("schlagworte")) }
  /// Zuerst über den Namen, sonst über einen früheren Namen.
  func firmaNamens(_ name: String) -> Datensatz? {
    let n = normal(name); guard !n.isEmpty else { return nil }
    let l = alle("auftraggeber").sorted { $0.id < $1.id }
    return l.first { normal($0.text("name")) == n } ?? l.first { liste($0.text("aliase")).contains { normal($0) == n } }
  }
  func letzterKontakt(_ f: Datensatz) -> String { vonFirma("aktivitaeten", f.id).map { $0.text("datum") }.max() ?? "" }
  func langeKeinKontakt(_ f: Datensatz) -> Bool { ["AKTIV", ""].contains(f.status) && letzterKontakt(f) < plusTage(heute(), -kontaktPauseTage) }
  /// Umsatz der letzten 12 Monate und ABC-Klasse (A = 80 %, B = bis 95 % des Umsatzes).
  var kundenwerte: [String: Kundenwert] {
    gepuffert("abc") {
      let ab = plusTage(heute(), -365)
      let l = Dictionary(grouping: alle("belege").filter { $0.text("datum") >= ab }) { $0.text("firmaId") }.mapValues { $0.reduce(0) { $0 + umsatz($1) } }.filter { $0.value > 0 }.sorted { ($1.value, $0.key) < ($0.value, $1.key) }
      let gesamt = Double(l.reduce(0) { $0 + $1.value }); var bisher = 0.0, r: [String: Kundenwert] = [:]
      for (id, u) in l { r[id] = Kundenwert(umsatz: u, klasse: bisher / gesamt < 0.8 ? "A" : bisher / gesamt < 0.95 ? "B" : "C"); bisher += Double(u) }
      return r
    }
  }
  /// Volltextsuche: Fundstelle („“ = im Namen) oder nil.
  func fundstelle(_ f: Datensatz, _ suche: String) -> String? {
    let s = suche.trimmingCharacters(in: .whitespaces); if s.isEmpty { return "" }
    func in_(_ d: Datensatz, _ k: String...) -> Bool { k.contains { d.text($0).localizedCaseInsensitiveContains(s) } }
    if in_(f, "name", "rechtsform", "aliase") { return "" }
    if in_(f, "notizen") { return "Notizen" }
    if in_(f, "schlagworte") { return "Schlagwort" }
    if in_(f, "email", "telefon", "website", "kundennummer") { return "Kontaktdaten" }
    if let x = vonFirma("ansprechpartner", f.id).first(where: { in_($0, "name", "thema", "telefon", "email", "notiz") }) { return "Ansprechpartner: " + x.text("name") }
    if let x = vonFirma("adressen", f.id).first(where: { in_($0, "strasse", "plz", "ort", "notiz") }) { return "Adresse: " + adresseText(x) }
    if let x = vonFirma("aktivitaeten", f.id).first(where: { in_($0, "text", "kontakt") }) { return "Kontakthistorie: " + datumText(x.text("datum")) }
    if let x = vonFirma("aufgaben", f.id).first(where: { !$0.wahr("erledigt") && in_($0, "text") }) { return "Wiedervorlage: " + x.text("text") }
    return vonFirma("dokumente", f.id).first { in_($0, "titel", "notiz") }.map { "Dokument: " + $0.text("titel") }
  }

  /// Eine neue Firma mit vorhandenem Namen oder gleicher USt-IdNr. wird nicht doppelt angelegt. @return Kennung
  @discardableResult func speichereFirma(_ e: Datensatz) -> String {
    let ust = { (s: String) in s.uppercased().filter { !$0.isWhitespace } }, alt = satz("auftraggeber", e.id)
    if alt == nil, let da = firmaNamens(e.text("name")) ?? (e.text("ustId").isEmpty ? nil : alle("auftraggeber").first { ust($0.text("ustId")) == ust(e.text("ustId")) }) { return da.id }
    var f = e; if f.id.isEmpty { f.setze("id", kennung()) }
    f.setze("name", e.text("name").trimmingCharacters(in: .whitespaces)); if f.status.isEmpty { f.setze("status", "AKTIV") }
    merke("auftraggeber", f)
    // Fälle tragen den Namen als Text – bei einer Umbenennung mitziehen
    if let alt, alt.text("name") != f.text("name") { for var x in alle("faelle") where x.text("auftraggeberUuid") == f.id { x.setze("auftraggeber", f.text("name")); merke("faelle", x) } }
    let namen = Set(liste(f.text("aliase")).map(normal))
    if !namen.isEmpty { for var t in alle("touren") where (t.text("auftraggeberId").isEmpty || firmaWeg(t)) && namen.contains(normal(t.text("auftraggeber"))) { t.setze("auftraggeberId", f.id); t.setze("auftraggeber", f.text("name")); merke("touren", t) } }
    return f.id
  }
  /// Fälle, Touren und Belege bleiben erhalten; den Rest löscht die Cloud mit.
  func loescheFirma(_ f: Datensatz) {
    for t in firmenteile { for x in vonFirma(t.tabelle, f.id) { vergiss(t.tabelle, x.id) } }
    for var x in alle("faelle") where x.text("auftraggeberUuid") == f.id { x.setze("auftraggeberUuid", ""); uebernimmStill("faelle", x) }
    entferne("auftraggeber", f)
  }
  /// Doppelt angelegte Firma in eine andere überführen; ihr Name bleibt als früherer Name.
  func fuehreZusammen(firma weg: Datensatz, in ziel: Datensatz) {
    for t in tabellenNamen where !["faelle", "auftraggeber"].contains(t) { for var x in vonFirma(t, weg.id) { x.setze("firmaId", ziel.id); merke(t, x) } }
    for var f in alle("faelle") where gehoert(f, zu: weg) { f.setze("auftraggeberUuid", ziel.id); f.setze("auftraggeber", ziel.text("name")); merke("faelle", f) }
    for var t in tourenVonFirma(weg) { t.setze("auftraggeberId", ziel.id); t.setze("auftraggeber", ziel.text("name")); merke("touren", t) }
    var n = ziel
    for k in ["rechtsform", "telefon", "email", "website"] where n.text(k).isEmpty { n.setze(k, weg.text(k)) }
    n.setze("notizen", zeile([ziel.text("notizen"), weg.text("notizen")], "\n\n")); n.setze("schlagworte", liste(ziel.text("schlagworte") + "," + weg.text("schlagworte")).joined(separator: ", "))
    n.setze("aliase", liste([ziel.text("aliase"), weg.text("name"), weg.text("aliase")].joined(separator: ",")).filter { normal($0) != normal(ziel.text("name")) }.joined(separator: ", "))
    merke("auftraggeber", n); entferne("auftraggeber", weg)
  }
  /// Ansprechpartner anlegen oder fehlende Telefonnummer/E-Mail ergänzen.
  func uebernimmKontakt(_ firmaId: String, name: String, telefon: String, email: String, thema: String = "Schäden") {
    let name = name.trimmingCharacters(in: .whitespaces), telefon = telefon.trimmingCharacters(in: .whitespaces), email = email.trimmingCharacters(in: .whitespaces); guard !(name + telefon + email).isEmpty else { return }
    let l = vonFirma("ansprechpartner", firmaId)
    let da = !name.isEmpty ? l.first { normal($0.text("name")) == normal(name) } : !email.isEmpty ? l.first { $0.text("email").lowercased() == email.lowercased() } : l.first { $0.text("telefon").filter(\.isNumber) == telefon.filter(\.isNumber) }
    guard var k = da else {
      merke("ansprechpartner", Datensatz(["id": .text(kennung()), "firmaId": .text(firmaId), "name": .text([name, email, telefon].first { !$0.isEmpty }!), "thema": .text(thema), "telefon": .text(telefon), "email": .text(email), "notiz": .text("")])); return
    }
    let vorher = k
    if k.text("telefon").isEmpty { k.setze("telefon", telefon) }; if k.text("email").isEmpty { k.setze("email", email) }
    if k.text("telefon") != vorher.text("telefon") || k.text("email") != vorher.text("email") { merke("ansprechpartner", k) }
  }
  func preisliste(_ f: Datensatz) -> String {
    let l = vonFirma("preise", f.id).sorted { deutsch($0.text("bezeichnung"), $1.text("bezeichnung")) }.map { p -> String in
      var z = "• " + p.text("bezeichnung")
      if p.zahl("betragCent") != nil { z += ": " + geld(p.cent("betragCent")) }
      if !p.text("einheit").isEmpty { z += " " + p.text("einheit") }
      if !p.text("gueltigAb").isEmpty { z += " (gültig ab \(datumText(p.text("gueltigAb"))))" }
      return p.text("notiz").isEmpty ? z : z + " – " + p.text("notiz")
    }
    return "Preise und Konditionen – \(voll(f))\n" + l.joined(separator: "\n")
  }
  /// Kontoauszug: offene Rechnungen einer Firma als Text für Brief und Mail.
  func kontoauszug(_ f: Datensatz) -> Schreiben {
    let l = vonFirma("belege", f.id).filter { istOffen($0) }.sorted { $0.text("datum") < $1.text("datum") }
    var posten: [String] = [], summe = 0
    for b in l {
      summe += offen(b)
      posten.append("Rechnung \(b.nummer) vom \(datumText(b.text("datum"))), fällig \(datumText(b.text("faelligAm"))): \(geld(offen(b)))" + (istUeberfaellig(b) ? " – überfällig" : ""))
    }
    let inhalt = l.isEmpty ? "auf Ihrem Konto sind keine Rechnungen offen." : "folgende Rechnungen sind auf Ihrem Konto noch offen:\n\n" + posten.joined(separator: "\n") + "\n\nSumme: \(geld(summe))\n\nBitte gleichen Sie die offenen Beträge aus. Haben Sie bereits gezahlt, betrachten Sie dieses Schreiben als gegenstandslos."
    let kontakt = rechnungsKontakt(f.id, mitMail: true)?.text("email") ?? f.text("email")
    return Schreiben(an: kontakt, betreff: "Kontoauszug zum " + datumText(heute()), text: "Sehr geehrte Damen und Herren,\n\n" + inhalt + "\n\nMit freundlichen Grüßen\n" + einstellung("name"))
  }
}
