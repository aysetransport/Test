import Foundation

// Was nur dieses Gerät betrifft: Sicherung, Protokoll, Text in Anlagen, Fahrerkarten-Ordner; dazu Fahreransicht und Cloud-Skript

public struct Protokollzeile: Codable, Identifiable, Sendable { public var id = UUID(); public let zeit: String, tabelle: String, was: String, name: String, satz: String }
public struct Stempel: Codable, Equatable, Sendable {
  public var id: String, datum: String, beginn: String, pause = 0, pauseAb = ""
  public init(id: String, datum: String, beginn: String) { self.id = id; self.datum = datum; self.beginn = beginn }
  public func pausen(bis t: String) -> Int { pause + (pauseAb.isEmpty ? 0 : max(0, (zeitMin(t) ?? 0) - (zeitMin(pauseAb) ?? 0))) }
}
public let tabellenTitel = ["faelle": "Schadensfall", "verlauf": "Verlauf", "anlagen": "Anlage", "auftraggeber": "Firma", "adressen": "Adresse", "ansprechpartner": "Ansprechpartner", "preise": "Preis", "aktivitaeten": "Kontakt", "aufgaben": "Wiedervorlage", "dokumente": "Dokument", "chancen": "Verkaufschance", "belege": "Rechnung/Angebot",
  "fahrzeuge": "Fahrzeug", "fahrzeugeintraege": "Fahrzeugakte", "mitarbeiter": "Personal", "personaleintraege": "Personalakte", "abwesenheiten": "Abwesenheit", "einsatzarten": "Einsatzart", "touren": "Tour", "zeiten": "Arbeitszeit", "aufgabenIntern": "Aufgabe", "tachotage": "Fahrerkarte", "stopps": "Stopp", "eingangsrechnungen": "Eingangsrechnung", "lager": "Lager"]

public let vorschussArten: [Option] = [Option("VORSCHUSS", "Vorschuss"), Option("RUECKZAHLUNG", "Rückzahlung")]
public let vorschussWege: [Option] = [Option("BAR", "Bar"), Option("UEBERWEISUNG", "Überweisung"), Option("LOHN", "Mit Lohn verrechnet")]
/// Vorschüsse abzüglich Rückzahlungen in Cent.
public func vorschussSaldo(_ l: [Datensatz]) -> Int { l.reduce(0) { $0 + ($1.art == "RUECKZAHLUNG" ? -1 : 1) * $1.cent("betragCent") } }

@MainActor public extension Stand {
  // MARK: Sicherung

  func sicherung() throws -> Data {
    var j: [String: Any] = ["art": "ayse-crm-sicherung", "version": 1, "erstellt": jetztIso(), "einstellungen": einstellungen, "mails": [String: String]()]
    for t in tabellenNamen { j[t] = alle(t).map { $0.felder.mapValues(\.any) } }
    return try JSONSerialization.data(withJSONObject: j)
  }
  /// Sicherung einer der Apps einspielen: fehlende und dort neuere Datensätze kommen dazu, Neueres hier bleibt. @return Anzahl
  @discardableResult func spieleEin(_ d: Data, auchGeloeschtes: Bool = false) throws -> Int {
    guard let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], j["art"] as? String == "ayse-crm-sicherung" else { throw CloudFehler("Das ist keine Sicherung dieser App.") }
    var n = 0
    for t in tabellenNamen {
      for r in j[t] as? [[String: Any]] ?? [] {
        var x = Datensatz(r.mapValues(Wert.init)); guard x.id.range(of: "^[0-9a-f-]{8,64}$", options: .regularExpression) != nil else { continue }
        let alt = tabellen[t]?[x.id]
        guard alt == nil || auchGeloeschtes && alt!.geloescht || x.text("geaendertAm") > alt!.text("geaendertAm") else { continue }
        if let nr = alt?.felder["_n"] { x.felder["_n"] = nr }; merke(t, x); n += 1
      }
    }
    if let e = j["einstellungen"] as? [String: Any] { for (k, w) in e where (einstellungen[k] ?? "").isEmpty { if let w = w as? String { einstellungen[k] = w } } }
    return n
  }
  private var sicherungen: URL { ordner.appendingPathComponent("Sicherungen") }
  /// Die letzten drei täglichen Stände, neueste zuerst.
  func autoSicherungen() -> [(tag: String, datei: URL)] {
    ((try? FileManager.default.contentsOfDirectory(at: sicherungen, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "json" }.map { ($0.deletingPathExtension().lastPathComponent, $0) }.sorted { $0.0 > $1.0 }
  }
  func sichereTaeglich() {
    guard !token.isEmpty, tabellenNamen.contains(where: { !alle($0).isEmpty }), autoSicherungen().first?.tag != heute(), let d = try? sicherung() else { return }
    try? FileManager.default.createDirectory(at: sicherungen, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let u = sicherungen.appendingPathComponent(heute() + ".json"); guard (try? d.write(to: u, options: .atomic)) != nil else { return }
    try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: u.path)
    for alt in autoSicherungen().dropFirst(3) { try? FileManager.default.removeItem(at: alt.datei) }
  }

  // MARK: Nutzung und Text in Anlagen

  func nutzung(_ tabellen: [String]) -> (anzahl: Int, neu: Int, zuletzt: String) {
    let ab = plusTage(heute(), -30), z = tabellen.flatMap(alle).map { d in ["geaendertAm", "erstelltAm", "hinzugefuegtAm", "zeitpunkt"].lazy.map(d.text).first { !$0.isEmpty } ?? "" }
    return (z.count, z.filter { $0.prefix(10) >= ab }.count, String((z.max() ?? "").prefix(10)))
  }
  private var anlagenTextDatei: URL { ordner.appendingPathComponent("Anlagen").appendingPathComponent("text.json") }
  func anlagenTexte() -> [String: String] { (try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: anlagenTextDatei))) ?? [:] }
  func merkeAnlagenTexte(_ t: [String: String]) {
    try? FileManager.default.createDirectory(at: anlagenTextDatei.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    try? JSONEncoder().encode(t).write(to: anlagenTextDatei, options: .atomic); try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: anlagenTextDatei.path)
    einstellungen["anlagenTextAm"] = jetztIso() // verwirft das gemerkte Ergebnis
  }

  // MARK: Fahrzeuge

  /// Feste Punkte und je Einsatzart die Zeilen „Check: …“ aus deren Notiz.
  func kontrollpunkte(tour t: Datensatz?) -> [String] {
    let notiz = t.flatMap { einsatzart($0.text("einsatzart")) }?.text("notiz") ?? ""
    return AyseKern.kontrollpunkte + notiz.components(separatedBy: CharacterSet(charactersIn: "\n;")).compactMap { treffer($0, "^\\s*(?:check|prüfen|☐)\\s*:?\\s*(.+)$")?[1].trimmingCharacters(in: .whitespaces) }
  }
  func fahrzeugQrHtml(_ z: Datensatz) -> String {
    let link = oeffentlicheAdresse + "#/fahrzeug/\(z.id)/qr", bild = qrPng(link).map { bildQuelle($0, "image/png") } ?? "", kz = esc(z.text("kennzeichen"))
    return "<!doctype html><html lang=\"de\"><head><meta charset=\"utf-8\"><title>QR \(kz)</title><style>body{font:12pt Arial,sans-serif}.e{display:inline-block;width:76mm;margin:0 5mm 6mm 0;padding:5mm;border:1px dashed #999;text-align:center;break-inside:avoid;box-sizing:border-box}.e b{display:block;font-size:20pt;margin-top:2mm}img{width:55mm;height:55mm}</style></head><body>"
      + String(repeating: "<div class=\"e\"><img src=\"\(bild)\"><b>\(kz)</b><span>Scannen: Tanken · Schaden · km-Stand</span></div>", count: 6) + "</body></html>"
  }

  // MARK: Fahrerkarten-Ordner

  /// Neue Dateien im Ordner seit dem letzten Lauf; bekannte Karten werden übernommen, der Rest gemeldet. @return Meldung oder nil
  func leseTachoOrdner(_ pfad: URL) -> String? {
    let schluessel: Set<URLResourceKey> = [.contentModificationDateKey, .isRegularFileKey, .fileSizeKey], seit = Double(einstellung("tachoSeit")) ?? Date().timeIntervalSince1970 - 28 * 86400
    guard let l = try? FileManager.default.contentsOfDirectory(at: pfad, includingPropertiesForKeys: Array(schluessel)) else { return "Der Fahrerkarten-Ordner ist nicht erreichbar." }
    var neu: [(URL, Double)] = []
    for u in l where ["ddd", "tgd", "c1b", "esm"].contains(u.pathExtension.lowercased()) {
      guard let w = try? u.resourceValues(forKeys: schluessel), w.isRegularFile == true, (w.fileSize ?? 0) < 5_000_000, let d = w.contentModificationDate?.timeIntervalSince1970, d > seit else { continue }; neu.append((u, d))
    }
    var n = 0, offen: [String] = [], bis = seit
    for (u, zeit) in neu.sorted(by: { $0.1 < $1.1 }) {
      do { let d = try Data(contentsOf: u), k = try fahrerkarteLesen(d); if let m = mitarbeiter(karte: k) { try uebernimm(karte: k, daten: d, datei: u.lastPathComponent, fuer: m.id, zeiten: true); n += 1 } else { offen.append(u.lastPathComponent) } }
      catch { offen.append(u.lastPathComponent) }
      bis = max(bis, zeit)
    }
    if bis > seit { einstellungen["tachoSeit"] = String(bis) }
    let t = [n > 0 ? "\(n) Fahrerkarte\(n == 1 ? "" : "n") aus dem Ordner eingelesen." : "", offen.isEmpty ? "" : "Nicht übernommen (keine Fahrerkarte oder Person unbekannt): " + offen.prefix(5).joined(separator: ", ")].filter { !$0.isEmpty }.joined(separator: "\n")
    return t.isEmpty ? nil : t
  }

  // MARK: Meine Touren

  /// Zeilen mit „!“ am Anfang der Firmennotiz sind Warnungen für die Fahrer.
  func warnNotiz(_ firmaId: String) -> String { (firma(firmaId)?.text("notizen") ?? "").components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.hasPrefix("!") }.map { $0.dropFirst().trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " · ") }

  var stempel: Stempel? {
    get { try? JSONDecoder().decode(Stempel.self, from: Data(einstellung("stempel").utf8)) }
    set { einstellungen["stempel"] = newValue.flatMap { try? JSONEncoder().encode($0) }.map { String(decoding: $0, as: UTF8.self) } ?? "" }
  }
  /// Feierabend: aus der Stempelung wird eine erfasste Arbeitszeit. @return Verstoß gegen das ArbZG oder ""
  func stempleAus(um t: String = uhrzeit()) -> String {
    guard let s = stempel else { return "" }
    speichereZeit(Datensatz(["id": .text(kennung()), "mitarbeiterId": .text(s.id), "datum": .text(s.datum), "beginn": .text(s.beginn), "ende": .text(t), "pauseMin": .zahl(Double(s.pausen(bis: t))), "art": .text("ARBEIT"), "quelle": .text("STEMPEL"), "bestaetigt": .bool(true)]))
    stempel = nil; return arbzg(s.id, s.datum).first { $0.farbe == .rot }?.text ?? ""
  }
  func meineTouren(_ id: String, von: String, bis: String) -> [Datensatz] {
    alle("touren").filter { $0.text("datum") >= von && $0.text("datum") <= bis && $0.status != "STORNIERT" && team($0).contains(id) }.sorted { ($0.text("datum"), $0.cent("reihenfolge")) < ($1.text("datum"), $1.cent("reihenfolge")) }
  }
  func meldeProblem(_ t: Datensatz, _ text: String) {
    var x = satz("touren", t.id) ?? t; x.setze("notiz", zeile([x.text("notiz"), "Problem (\(uhrzeit())): \(text)"], "\n")); setzeTourStatus(x, "PROBLEM")
    dringend("Problem bei Tour: \(text)", ("tour", t.id))
  }
  /// @return false, wenn die Person heute schon krank gemeldet ist
  func meldeKrank(_ id: String) -> Bool {
    if let a = abwesend(id, heute()), grundArt(a.text("grund")) == "Krank" { return false }
    speichereAbwesenheit(Datensatz(["id": .text(kennung()), "mitarbeiterId": .text(id), "von": .text(heute()), "bis": .text(heute()), "grund": .text("Krank"), "notiz": .text("Unter „Meine Touren“ gemeldet")]))
    dringend("\(maName(id)) hat sich krank gemeldet – Touren prüfen", ("mitarbeiter", id)); return true
  }
  func dringend(_ titel: String, _ bezug: (art: String, id: String)) { var a = neueAufgabe(titel, bezug: bezug); a.setze("faelligAm", heute()); a.setze("prioritaet", "HOCH"); merke("aufgabenIntern", a) }
  func offeneNachweise(_ id: String) -> [Datensatz] { aufgaben(erledigt: false).filter { $0.text("zustaendigId") == id && ["✍ ", "🪪 "].contains(String($0.text("titel").prefix(2))) } }

  // MARK: Cloud-Skript und Vorschüsse (nur Hauptadmin)

  func cloudUpdateInfo() async throws -> (stand: String, api: String, neu: String?, automatisch: Bool, fehler: String) {
    let i = try await cloudAufruf(adresse, "cloudUpdateInfo", [token]) as? [String: Any] ?? [:], v = i["verfuegbar"] as? [String: Any], z = { (x: Any?) in Double("\(x ?? 0)") ?? 0 }
    return ("\(i["version"] ?? "")", "\(i["api"] ?? "")", z(v?["stand"]) > z(i["stand"]) ? "API \(v?["api"] ?? "") · \(v?["version"] ?? "")" : nil, i["automatisch"] as? Bool ?? false, "\(i["letzterFehler"] ?? i["fehler"] ?? "")")
  }
  func cloudAktualisieren() async throws -> Bool { (try await cloudAufruf(adresse, "cloudAktualisieren", [token, false]) as? [String: Any])?["neu"] as? Bool ?? false }
  private func vorschussCloud(_ fn: String, _ args: [Any]) async throws -> [Datensatz] {
    guard let l = (try await cloudAufruf(adresse, fn, [token] + args) as? [String: Any])?["eintraege"] as? [[String: Any]] else { throw CloudFehler("Die Vorschüsse kamen nicht vollständig an – bitte erneut versuchen") }
    return l.map { Datensatz($0.mapValues(Wert.init)) }.filter { !$0.geloescht }
  }
  func vorschuesse() async throws -> [Datensatz] { try await vorschussCloud("vorschussLaden", []) }
  /// Anlegen, ändern oder (mit `geloescht`) löschen. @return neuer Stand aus der Cloud
  func speichereVorschuss(_ d: Datensatz) async throws -> [Datensatz] {
    let e: [String: Any] = ["id": d.id, "mitarbeiterId": d.text("mitarbeiterId"), "art": d.art, "weg": d.text("weg"), "datum": d.text("datum"), "betragCent": d.cent("betragCent"), "notiz": d.text("notiz"), "unterschrift": d.text("unterschrift"), "geloescht": d.geloescht, "geaendertAm": jetztIso()]
    return try await vorschussCloud("vorschussSpeichern", [[e]])
  }
  func vorschussQuittung(_ e: Datensatz) -> String {
    let m = satz("mitarbeiter", e.text("mitarbeiterId")), name = m?.text("name") ?? "", nr = m?.text("personalnummer") ?? "", vor = e.art != "RUECKZAHLUNG", bild = e.text("unterschrift")
    let zeilen = [("Mitarbeiter", "<b>\(esc(name))</b>" + (nr.isEmpty ? "" : " (Personal-Nr. \(esc(nr)))")), ("Betrag", "<b>\(geld(e.cent("betragCent")))</b>"), ("Datum", datumText(e.text("datum"))), ("Weg", vorschussWege.text(e.text("weg"))), ("Notiz", esc(e.text("notiz")))].filter { !$0.1.isEmpty }
    return druckseite("Quittung", "<h1>Quittung – \(vor ? "Vorschuss" : "Rückzahlung")</h1><table>\(zeilen.map { "<tr><td>\($0.0)</td><td>\($0.1)</td></tr>" }.joined())</table><p>\(vor ? "Ich habe den Betrag als Vorschuss auf meinen Lohn erhalten. Er wird mit dem Lohn verrechnet, soweit nichts anderes vereinbart ist." : "Die Rückzahlung des Betrags wurde entgegengenommen.")</p><div style=\"margin-top:18mm;width:85mm\"><div style=\"height:28mm\">\(treffer(bild, "^data:image/png;base64,[A-Za-z0-9+/=]+$") == nil ? "" : "<img style=\"height:28mm\" src=\"\(bild)\">")</div><div style=\"border-top:1px solid #000;padding-top:4px;font-size:9pt\">Unterschrift\(vor ? " " + esc(name) : "")</div></div>")
  }
  /// Im Monat gezahlt, im Monat zurück, offen am Monatsende.
  internal func vorschussSpalten(_ v: [Datensatz], _ id: String, _ monat: String) -> [String] {
    let l = v.filter { $0.text("mitarbeiterId") == id && $0.text("datum") <= monat + "-31" }, im = l.filter { $0.text("datum").hasPrefix(monat) }, s = { (x: [Datensatz], art: String) in x.filter { $0.art == art }.reduce(0) { $0 + $1.cent("betragCent") } }
    return [s(im, "VORSCHUSS"), s(im, "RUECKZAHLUNG"), s(l, "VORSCHUSS") - s(l, "RUECKZAHLUNG")].map(geldOhneSymbol)
  }
}
