import CoreImage
import Foundation

// Fahrer-Bestätigung per Link, Ablieferung, Nachweise aus der Fahrer-App, Bußgeld – Regeln wie in web/index.html.

public let oeffentlicheAdresse = "https://aysetransport.github.io/schaden/"
public func urlTeil(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()")) ?? "" }
func zufall(_ n: Int, _ zeichen: String) -> String { let z = Array(zeichen); return String((0..<n).map { _ in z.randomElement()! }) } // SystemRandomNumberGenerator ist kryptografisch sicher
/// QR-Code als Bild für Druckfassungen.
func qrPng(_ text: String) -> Data? {
  guard let f = CIFilter(name: "CIQRCodeGenerator", parameters: ["inputMessage": Data(text.utf8), "inputCorrectionLevel": "M"]), let b = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)) else { return nil }
  return CIContext().pngRepresentation(of: b, format: .L8, colorSpace: CGColorSpaceCreateDeviceGray())
}
func bildQuelle(_ d: Data, _ typ: String) -> String { "data:\(typ.hasPrefix("image/") ? esc(typ) : "image/png");base64,\(d.base64EncodedString())" }

/// Unterweisungen zum Unterschreiben in der Fahrer-App – wortgleich mit der Web-App, sonst übersetzt die Fahrer-App sie nicht (sprachen.json).
public let unterweisungen: [(String, [String])] = [
  ("Ladungssicherung", ["Ladung immer formschlüssig laden und mit Gurten, Netzen oder Sperrbalken sichern.", "Zulässiges Gesamtgewicht und Achslasten nicht überschreiten, schwere Teile nach unten.", "Vor der Abfahrt und nach jedem Stopp die Sicherung prüfen."]),
  ("Abfahrtskontrolle", ["Vor jeder Fahrt Reifen, Licht, Bremsen, Spiegel und Flüssigkeiten prüfen.", "Mängel sofort im Büro melden und in der App eintragen.", "Mit einem nicht verkehrssicheren Fahrzeug nicht losfahren."]),
  ("Verhalten bei Unfall und Schaden", ["Unfallstelle absichern, Warnweste anziehen, Verletzten helfen und 112 rufen.", "Fotos machen, Daten der Beteiligten notieren und sofort das Büro anrufen.", "Keine Schuld anerkennen und nichts unterschreiben außer dem Unfallbericht."]),
  ("Lenk- und Ruhezeiten", ["Höchstens 9 Stunden Lenkzeit am Tag, zweimal pro Woche 10 Stunden.", "Nach 4,5 Stunden Lenkzeit mindestens 45 Minuten Pause.", "Mindestens 11 Stunden tägliche Ruhezeit, die Fahrerkarte immer stecken."]),
]
public struct Ablieferung: Sendable { public var empfaenger = "", unterschrift: Data?, fotos: [(String, Data)] = [], kmEnde: Int?, bemerkung = ""; public init() {} }

@MainActor public extension Stand {
  // MARK: Bestätigungslink

  /// Den Bestätigungslink nimmt die Cloud ab API 20 an.
  var kannBestaetigen: Bool { !token.isEmpty && cloudApi >= 20 }
  func mitFahrerCode(_ t: Datensatz) -> Datensatz {
    guard kannBestaetigen, var x = satz("touren", t.id), x.text("fahrerCode").isEmpty else { return satz("touren", t.id) ?? t }
    x.setze("fahrerCode", zufall(20, "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789")); merke("touren", x); return x
  }
  private func bestaetigLink(_ t: Datensatz, _ id: String) -> String { "\(oeffentlicheAdresse)bestaetigen.html?b=\(t.text("fahrerCode"))&m=\(urlTeil(id))&c=\(urlTeil(adresse))" }
  /// Ohne Person (Gruppennachricht) ein Link je Teammitglied.
  func bestaetigText(_ t: Datensatz, _ id: String = "") -> String {
    if t.text("fahrerCode").isEmpty || !kannBestaetigen { return "" }
    if !id.isEmpty { return "Bitte kurz bestätigen, dass du die Tour gelesen hast (Link antippen genügt): " + bestaetigLink(t, id) }
    return "Bitte kurz bestätigen, dass ihr die Tour gelesen habt – jeder seinen Link antippen:\n" + team(t).map { "\(maName($0).split(separator: " ").first ?? ""): \(bestaetigLink(t, $0))" }.joined(separator: "\n")
  }
  func bestaetigtVon(_ t: Datensatz) -> [String: String] { (try? JSONSerialization.jsonObject(with: Data(t.text("bestaetigtVon").utf8))) as? [String: String] ?? [:] }
  /// „Ali: bestätigt 14.03. 08:15“ je Teammitglied; leer ohne Bestätigungslink.
  func bestaetigungen(_ t: Datensatz) -> [(name: String, text: String, da: Bool)] {
    if t.text("fahrerCode").isEmpty { return [] }
    let von = bestaetigtVon(t), ganz = !t.text("bestaetigtAm").isEmpty
    return team(t).map { id in (maName(id), von[id].map { "bestätigt " + zeitText($0) } ?? (ganz ? "bestätigt" : "noch nicht bestätigt"), von[id] != nil || ganz) }
  }
  /// Bitte, die Fahrerkarte auslesen zu lassen, sobald die 28 Tage fast um sind.
  func kartenBitte(_ m: Datensatz) -> String {
    guard aktiv(m), let f = fristen(mitarbeiter: m).first(where: { $0.feld == "auslesen" }), tageBis(f.datum) <= 3 else { return "" }
    let l = letzteAuslesung(m.id); return "Bitte auch deine Fahrerkarte auslesen lassen (\(l.isEmpty ? "noch nie ausgelesen" : "zuletzt am " + datumText(l))) – gib sie kurz im Büro ab bzw. melde dich dafür."
  }
  /// Nachricht an eine Person, ohne Person an das ganze Team – mit Kartenbitte und Bestätigungslink.
  func tourNachricht(_ t: Datensatz, an id: String) -> String {
    let leute = team(t).compactMap(mitarbeiter).filter { !kartenBitte($0).isEmpty }.map(vorname)
    let karte = id.isEmpty ? (leute.isEmpty ? "" : "Fahrerkarte auslesen lassen: \(leute.joined(separator: ", ")).") : mitarbeiter(id).map(kartenBitte) ?? ""
    return zeile([versandText(t), karte, bestaetigText(t, id)], "\n\n")
  }
  /// Die nächsten 7 Tage einer Person ab morgen.
  func wochenplanText(_ m: Datensatz, ab: String = plusTage(heute(), 1)) -> String {
    return (["Hallo \(vorname(m)), dein Plan ab \(datumText(ab)):"] + (0..<7).map { i in
      let d = plusTage(ab, i), l = touren(am: d).filter { $0.status != "STORNIERT" && team($0).contains(m.id) }
      let plan = l.map { t in zeile([t.text("uhrzeit").isEmpty ? "" : "ab " + t.text("uhrzeit"), t.text("kennzeichen"), auftraggeberName(t), t.text("name"), t.text("fahrerId") == m.id ? "Fahrer" : "Beifahrer"]) }.joined(separator: " | ")
      let weg = abwesend(m.id, d).map { $0.text("grund").isEmpty ? "abwesend" : $0.text("grund") }
      return datumMitTag(d) + ": " + (l.isEmpty ? weg ?? "noch offen" : plan)
    } + ["Änderungen bekommst du wie immer per Nachricht."]).joined(separator: "\n")
  }

  // MARK: Ablieferung

  /// Tour oder einzelnen Stopp abliefern: Unterschrift und Fotos hängen an der Tour, eine Bemerkung wird zur Aufgabe.
  func liefereAb(_ t: Datensatz, stopp: Datensatz? = nil, _ a: Ablieferung) throws {
    let zu = stopp.map { "Stopp \($0.cent("reihenfolge")) " } ?? "", zeit = datumText(heute()) + " " + uhrzeit(), bemerkung = a.bemerkung.trimmingCharacters(in: .whitespacesAndNewlines), vermerk = "Bei Ablieferung (\(zeit)): " + bemerkung
    if let u = a.unterschrift { try legeAnlage(t.id, name: "\(a.empfaenger.isEmpty ? "Empfänger" : a.empfaenger) \(heute()).png", daten: u, vorspann: "Unterschrift \(zu)– ") }
    for (n, d) in a.fotos { try legeAnlage(t.id, name: n, daten: d, vorspann: "Foto Ablieferung \(zu)– ") }
    func aufgabe(_ was: String) { var x = neueAufgabe("Bemerkung bei Ablieferung prüfen: " + was, bezug: ("tour", t.id)); x.setze("text", bemerkung); x.setze("faelligAm", heute()); x.setze("prioritaet", "HOCH"); merke("aufgabenIntern", x) }
    if let stopp {
      var s = satz("stopps", stopp.id) ?? stopp
      if !bemerkung.isEmpty { s.setze("notiz", zeile([s.text("notiz"), vermerk], "\n")); aufgabe("Stopp \(s.cent("reihenfolge")) \(s.text("kundeName")) – \(tourText(t))") }
      erledigeStopp(s, empfaenger: a.empfaenger); return
    }
    var x = satz("touren", t.id) ?? t; x.setze("empfaenger", a.empfaenger); x.setze("abgeliefertAm", zeit); if let km = a.kmEnde { x.setze("kmEnde", km) }
    if !bemerkung.isEmpty { x.setze("notiz", zeile([x.text("notiz"), vermerk], "\n")); aufgabe(tourText(t)) }
    setzeTourStatus(x, bemerkung.isEmpty ? "ERLEDIGT" : "PROBLEM")
  }
  /// Unterschriften, Ablieferfotos und Nachnahme-Quittung einer Tour.
  func ablieferBelege(_ t: Datensatz) -> [Datensatz] { anlagen(t.id).filter { a in ["Unterschrift", "Foto Ablieferung", "Nachnahme abgegeben"].contains { a.text("anzeigename").hasPrefix($0) } } }
  /// Lädt die Bilder; was gerade nicht erreichbar ist, fehlt.
  func ladeBilder(_ l: [Datensatz]) async -> [String: Data] { var b: [String: Data] = [:]; for a in l { b[a.id] = try? await ladeAnlage(a) }; return b }
  /// Ablieferungsnachweis (A4); bilder: Anlage-Kennung → Datei.
  func nachweisHtml(_ t: Datensatz, bilder: [String: Data]) -> String {
    let st = stopps(t.id), belege = ablieferBelege(t), summe = stoppSumme(t.id), quittung = belege.first { $0.text("anzeigename").hasPrefix("Nachnahme abgegeben") }
    let kopf = [("Datum", datumMitTag(t.text("datum"))), ("Auftraggeber", auftraggeberName(t)), ("Tour", zeile([t.text("tourNr").isEmpty ? "" : "Tour " + t.text("tourNr"), t.text("name"), t.text("kennzeichen")])), ("Team", team(t).map(maName).joined(separator: ", ")),
      ("Status", zeile([tourStatus.wort(t.status).l, t.text("empfaenger").isEmpty ? "" : "Empfänger " + t.text("empfaenger"), t.text("abgeliefertAm")]))].map { "<tr><th>\($0)</th><td>\(esc($1))</td></tr>" }.joined()
    let zeilen = st.enumerated().map { i, s -> String in
      let am = s.status == "ERLEDIGT" ? zeitText(s.text("erledigtAm")) : "offen"
      return "<tr><td>\(i + 1)</td><td>\(esc(s.text("kundeName")))<br>\(esc(s.text("adresse")))</td><td>\(esc(am))</td><td>\(esc(s.text("empfaenger")))</td><td>\(s.cent("betragCent") == 0 ? "" : esc(geld(s.cent("betragCent"))))</td></tr>"
    }.joined()
    let bilderHtml = belege.map { a in "<figure>" + (bilder[a.id].map { "<img src=\"\(bildQuelle($0, a.text("mimeType")))\" alt=\"\">" } ?? "<p>nicht geladen</p>") + "<figcaption>\(esc(a.text("anzeigename")))</figcaption></figure>" }.joined()
    let nachnahme = "<h2>Nachnahme</h2><p>Kassiert: <b>\(esc(geld(summe)))</b> · \(quittung.map { "an den Auftraggeber abgegeben: " + esc($0.text("anzeigename").replacingOccurrences(of: "Nachnahme abgegeben – ", with: "")) } ?? "noch nicht an den Auftraggeber abgegeben")</p>"
    return """
    <!doctype html><html lang="de"><head><meta charset="utf-8"><title>Ablieferungsnachweis</title><style>body{font:10pt Arial,sans-serif;margin:0}h1{font-size:16pt;margin:0 0 2px}h2{font-size:12pt;margin:14px 0 4px}table{border-collapse:collapse;width:calc(100% - 1px);margin:6px 0}td,th{border:1px solid #999;padding:4px 6px;text-align:left;vertical-align:top}th{background:#f2f2f2}
    .kopf th{width:36mm}.belege{display:flex;flex-wrap:wrap;gap:6mm}figure{margin:0;width:56mm;break-inside:avoid}figure img{width:100%;max-height:70mm;object-fit:contain;border:1px solid #ccc}figcaption{font-size:8pt;color:#444}</style></head><body>
    <h1>Ablieferungsnachweis</h1><p>\(esc(einstellung("name")))\(einstellung("telefon").isEmpty ? "" : " · Tel. " + esc(einstellung("telefon")))</p><table class="kopf">\(kopf)</table>
    \(st.isEmpty ? "" : "<h2>Stopps</h2><table><tr><th>Nr.</th><th>Kunde / Adresse</th><th>Abgeliefert</th><th>Empfänger</th><th>Nachnahme</th></tr>\(zeilen)</table>")\(summe == 0 ? "" : nachnahme)
    <h2>Belege</h2>\(belege.isEmpty ? "<p>Keine Unterschriften oder Fotos vorhanden.</p>" : "<div class=\"belege\">\(bilderHtml)</div>")</body></html>
    """
  }

  // MARK: Nachweise aus der Fahrer-App

  /// Aufgabe für die Fahrer-App: ✍ = unterschreiben, 🪪 = Führerschein fotografieren.
  private func fordereAn(_ m: Datensatz, _ titel: String, _ text: String) { var a = neueAufgabe(titel, bezug: ("mitarbeiter", m.id)); a.setze("text", text); a.setze("zustaendigId", m.id); a.setze("faelligAm", plusTage(heute(), 7)); a.setze("prioritaet", "HOCH"); merke("aufgabenIntern", a) }
  func fordereUnterweisung(_ m: Datensatz, _ thema: String) { fordereAn(m, "✍ Unterweisung " + thema, ((unterweisungen.first { $0.0 == thema }?.1 ?? []) + ["Ich habe die Unterweisung verstanden und halte mich daran."]).joined(separator: "\n")) }
  func fordereFuehrerschein(_ m: Datensatz) { fordereAn(m, "🪪 Führerscheinkontrolle", "Bitte fotografiere die Vorder- und Rückseite deines Führerscheins.") }
  func fordereBelehrung(_ m: Datensatz, _ von: String, _ bis: String) {
    let l = ["Bei der Auswertung deiner Fahrerkarte wurden Verstöße gegen die Lenk- und Ruhezeiten festgestellt:"] + lenkVerstoesse(m.id, von, bis) + unterweisungen[3].1 + ["Verstöße können Bußgelder für dich und die Firma nach sich ziehen.", "Ich wurde belehrt und halte mich künftig an die Vorschriften."]
    fordereAn(m, "✍ Belehrung Lenk- und Ruhezeiten", l.joined(separator: "\n"))
  }
  func nachweise(_ id: String) -> [Datensatz] { mitFeld("aufgabenIntern", "zustaendigId", id).filter { $0.text("titel").hasPrefix("✍ ") || $0.text("titel").hasPrefix("🪪 ") } }
  func nachweisThema(_ a: Datensatz) -> String { a.text("titel").split(separator: " ", maxSplits: 1).last.map(String.init) ?? "" }
  func nachweisDokumente(_ a: Datensatz) -> [Datensatz] { let n = nachweisThema(a); return anlagen(a.text("zustaendigId")).filter { $0.text("anzeigename").contains(n) } }
  /// Geprüft: kommt in die Personalakte, die Frist läuft neu.
  func uebernimm(nachweis a: Datensatz) {
    let foto = a.text("titel").hasPrefix("🪪"), thema = nachweisThema(a), art = foto ? "FUEHRERSCHEIN" : thema.hasPrefix("Unterweisung") ? "UNTERWEISUNG" : "GESPRAECH"
    var x = a; x.setze("titel", "✓ " + thema); merke("aufgabenIntern", x)
    var e = Datensatz(["id": .text(kennung()), "firmaId": .text(""), "mitarbeiterId": .text(a.text("zustaendigId")), "art": .text(art), "datum": .text(heute()), "text": .text("\(thema) – in der Fahrer-App \(foto ? "fotografiert" : "unterschrieben") am \(datumText(a.text("erledigtAm"))), im Büro geprüft")])
    e.setzeDatum("bis", foto ? plusMonat(heute(), 6) : art == "UNTERWEISUNG" ? plusMonat(heute(), 12) : ""); speicherePersonalEintrag(e)
  }

  // MARK: Bußgeld

  /// Wer am Tag gefahren ist: Touren, Fahrerkarten, zuletzt der fest zugeordnete Fahrer.
  func fahrerZurTatzeit(_ kz: String, _ tag: String) -> [(m: Datensatz, quelle: String)] {
    let n = kzNormal(kz); guard !n.isEmpty, !tag.isEmpty else { return [] }
    var l: [(id: String, quelle: String)] = []
    func dazu(_ id: String, _ q: String) { if let i = l.firstIndex(where: { $0.id == id }) { l[i].quelle += " · " + q } else if !id.isEmpty { l.append((id, q)) } }
    for t in touren(am: tag) where kzNormal(t.text("kennzeichen")) == n && t.status != "STORNIERT" { dazu(t.text("fahrerId"), "Tour: " + tourText(t)) }
    for x in mitFeld("tachotage", "datum", tag) where x.text("fahrzeuge").split(separator: ",").contains(where: { kzNormal(String($0)) == n }) { dazu(x.text("mitarbeiterId"), "Fahrerkarte \(x.text("beginn"))–\(x.text("ende"))") }
    if let fest = fahrzeug(kz: kz).flatMap({ mitarbeiterNamens($0.text("fahrer")) }), !l.contains(where: { $0.id == fest.id }) { l.append((fest.id, "fest zugeordnet (nicht belegt)")) }
    return l.compactMap { x in mitarbeiter(x.id).map { ($0, x.quelle) } }
  }
  func fahrerbenennung(kennzeichen: String, tag: String, uhr: String, aktenzeichen: String, fahrer: Datensatz?) -> Schreiben {
    let tat = tag.isEmpty ? "[Tatzeit]" : datumText(tag) + (uhr.isEmpty ? "" : ", \(uhr) Uhr"), leer = { (s: String, e: String) in s.trimmingCharacters(in: .whitespaces).isEmpty ? e : s.trimmingCharacters(in: .whitespaces) }
    let wer = fahrer.map { zeile([$0.text("name"), $0.text("geburtstag").isEmpty ? "" : "geboren am " + datumText($0.text("geburtstag")), $0.text("adresse")], "\n") } ?? "[Name, Geburtsdatum und Anschrift des Fahrers]"
    return Schreiben(an: "", betreff: "Ihr Aktenzeichen \(leer(aktenzeichen, "[Aktenzeichen]")) – Fahrerbenennung",
      text: "Sehr geehrte Damen und Herren,\n\nin dem oben genannten Verfahren wegen einer Verkehrsordnungswidrigkeit am \(tat) mit dem Fahrzeug \(leer(kennzeichen, "[Kennzeichen]")) teilen wir Ihnen mit, dass das Fahrzeug zur Tatzeit von folgender Person geführt wurde:\n\n\(wer)\n\nWir bitten Sie, das Verfahren an den Fahrer zu richten.\n\n" + zeile(["Mit freundlichen Grüßen", einstellung("bearbeiter"), einstellung("name")], "\n"))
  }

  // MARK: Lagerplan und Etiketten

  /// Stellplätze aus der Einstellung „A1-A20, B1-B5, Halle“.
  var lagerPlaetze: [String] {
    var schon: Set<String> = []
    return einstellung("lagerPlaetze").split { ",;\n".contains($0) }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.flatMap { t -> [String] in
      guard let m = treffer(t, "^([A-Za-zÄÖÜ]*)(\\d+)\\s*-\\s*(?:\\1)?(\\d+)$"), let a = Int(m[2]), let b = Int(m[3]), a <= b else { return [t] }
      return (a...min(b, a + 499)).map { m[1] + String($0) }
    }.filter { schon.insert($0).inserted }
  }
  func lagerEtiketten(_ l: [Datensatz]) -> String {
    let e = l.map { x -> String in
      let qr = qrPng("\(oeffentlicheAdresse)#/lager/\(x.id)").map { "<img src=\"\(bildQuelle($0, "image/png"))\" alt=\"\">" } ?? ""
      let text = [x.text("artikel"), x.text("kunde"), firma(x.text("firmaId"))?.text("name") ?? "", "Eingang \(datumText(x.text("eingang"))) · \(max(1, x.cent("packstuecke"))) Stück"].map(esc).joined(separator: "<br>")
      return "<div class=\"e\">\(qr)<div><b>\(esc(x.text("platz").isEmpty ? "–" : x.text("platz")))</b>\(text)</div></div>"
    }.joined()
    return "<!doctype html><html lang=\"de\"><head><meta charset=\"utf-8\"><title>Lageretiketten</title><style>body{font:12pt Arial,sans-serif;margin:0;display:grid;grid-template-columns:1fr 1fr;gap:6mm}.e{border:1px dashed #999;padding:5mm;display:flex;gap:4mm;align-items:center;break-inside:avoid;overflow-wrap:anywhere}.e b{font-size:22pt;display:block}.e img{width:29mm;height:29mm;image-rendering:pixelated}</style></head><body>\(e)</body></html>"
  }
  func inventurliste() -> String {
    let l = lager(im: true), zeilen = l.map { x in "<tr>" + [x.text("platz"), x.text("artikel"), x.text("kunde"), firma(x.text("firmaId"))?.text("name") ?? "", x.cent("packstuecke") == 0 ? "" : String(x.cent("packstuecke")), datumText(x.text("eingang")), "", ""].map { "<td>\(esc($0))</td>" }.joined() + "</tr>" }.joined()
    return """
    <!doctype html><html lang="de"><head><meta charset="utf-8"><title>Inventur</title><style>body{font:10pt Arial,sans-serif;margin:0}table{border-collapse:collapse;width:calc(100% - 1px)}td,th{border:1px solid #999;padding:4px;text-align:left}tr{break-inside:avoid}</style></head><body><h2>Inventurliste Lager · \(datumText(heute()))</h2>
    <table><tr><th>Platz</th><th>Artikel</th><th>Endkunde</th><th>Auftraggeber</th><th>Stück</th><th>Eingang</th><th>✓ vorhanden</th><th>Bemerkung</th></tr>\(zeilen)</table><p>\(l.count) Positionen · gezählt von: ______________________ am __________</p></body></html>
    """
  }
}
