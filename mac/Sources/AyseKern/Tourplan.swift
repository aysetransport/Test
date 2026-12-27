import Foundation

// Tourenplanung, zweiter Teil: freie Eingabe, Endkunden, Vorschläge, Wochenplan und Tagesplan – Regeln wie in web/index.html.

public struct Tourvorschlag: Identifiable, Sendable { public let t: Datensatz, wochen: Int; public var id: String { t.id } }
/// Ein Tag einer Person oder eines Fahrzeugs im Wochenplan.
public struct Planfeld: Sendable { public var texte: [String] = [], abwesend = "", doppelt = false }
public struct Wochenplan: Sendable { public let tage: [String], zeilen: [(name: String, felder: [Planfeld])], summe: [Int] }
/// Eine fertige Nachricht an eine Person.
public struct Sendung: Identifiable, Sendable { public let id: String, name: String, zusatz: String, telefon: String, text: String, tour: String
  public init(id: String, name: String, zusatz: String, telefon: String, text: String, tour: String) { self.id = id; self.name = name; self.zusatz = zusatz; self.telefon = telefon; self.text = text; self.tour = tour }
}

/// Anzahl der Tippfehler zwischen zwei Wörtern (Levenshtein).
func wortAbstand(_ a: String, _ b: String) -> Int {
  let a = Array(a), b = Array(b); if abs(a.count - b.count) > 2 { return 9 }; if a.isEmpty || b.isEmpty { return max(a.count, b.count) }
  var d = Array(0...b.count)
  for i in 1...a.count { var vor = d[0]; d[0] = i; for j in 1...b.count { let alt = d[j]; d[j] = min(d[j] + 1, d[j - 1] + 1, vor + (a[i - 1] == b[j - 1] ? 0 : 1)); vor = alt } }
  return d[b.count]
}

@MainActor public extension Stand {
  // MARK: Freie Eingabe

  /// Wen könnte ein unbekannter Name meinen? (Teilnamen, Anfänge, Tippfehler)
  func aehnlichePersonen(_ name: String) -> [Datensatz] {
    let w = nameSchluessel(name).split(separator: " ").map(String.init)
    return aktivesPersonal.map { m -> (m: Datensatz, p: Double) in
      let t = ([m.text("name")] + m.text("aliase").components(separatedBy: ";")).flatMap { nameSchluessel($0).split(separator: " ").map(String.init) }
      return (m, w.reduce(0) { n, x in n + (t.map { y in y == x ? 3 : y.hasPrefix(x) && x.count >= 2 ? 2 : x.count >= 4 && wortAbstand(x, y) <= (x.count >= 7 ? 2 : 1) ? 1.5 : 0 }.max() ?? 0) })
    }.filter { $0.p > 0 }.sorted { $0.p > $1.p }.prefix(4).map(\.m)
  }
  /// Name → Kennung; wer nicht im Personal ist, steht als freier Name an der Tour. Komma trennt die Beifahrer.
  func personId(_ name: String) -> String {
    let n = name.replacingOccurrences(of: ",", with: " ").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    return n.isEmpty ? "" : mitarbeiterNamens(n)?.id ?? "name:" + n
  }
  /// Auftraggeber als Text: Unbekannte Firmen werden angelegt. Zeigte die Tour auf eine gelöschte Firma, gehen deren andere Touren mit. @return Meldung
  @discardableResult func setzeAuftraggeber(_ t: Datensatz, _ name: String) -> String {
    let name = name.trimmingCharacters(in: .whitespaces); guard var n = satz("touren", t.id) else { return "" }
    var f = firmaNamens(name), meldung = ""
    if f == nil, !name.isEmpty { f = firma(speichereFirma(Datensatz(["name": .text(name), "status": .text("AKTIV"), "notizen": .text("Aus der Tourenplanung angelegt")]))); meldung = "Firma „\(name)“ wurde im CRM angelegt." }
    if let f, firmaWeg(t) {
      let andere = mitFeld("touren", "auftraggeberId", t.text("auftraggeberId")).filter { $0.id != t.id }
      for var x in andere { x.setze("auftraggeberId", f.id); x.setze("auftraggeber", f.text("name")); merke("touren", x) }
      if !andere.isEmpty { meldung = "\(andere.count) weitere Touren von „\(t.text("auftraggeber"))“ gehören jetzt ebenfalls zu \(f.text("name"))." }
    }
    n.setze("auftraggeberId", f?.id ?? ""); n.setze("auftraggeber", f?.text("name") ?? ""); speichereTour(n); return meldung
  }
  /// Gleiche Tour ohne Team noch einmal anlegen; am selben Tag auch ohne Fahrzeug, sonst wäre es doppelt eingeplant.
  @discardableResult func kopiereTour(_ t: Datensatz, auf tag: String) -> String {
    var v: [String: Wert] = [:]
    for k in ["kennzeichen", "tourNr", "auftraggeberId", "auftraggeber", "name", "uhrzeit", "einsatzart"] where k != "kennzeichen" || tag != t.text("datum") { v[k] = .text(t.text(k)) }
    return neueTour(tag, v)
  }
  /// Letzter Tag vor diesem, an dem Touren geplant waren.
  func letzterTourtag(vor tag: String) -> String? { alle("touren").map { $0.text("datum") }.filter { $0 < tag && !$0.isEmpty }.max() }
  /// Touren, deren Rechnung, Stopps oder Schadensfall beim Ersetzen eines Tages betroffen wären.
  func belegteTouren(am tag: String) -> Int { touren(am: tag).filter { t in !t.text("belegId").isEmpty || !stopps(t.id).isEmpty || !mitFeld("faelle", "tourId", t.id).isEmpty }.count }
  /// Touren, die an diesem Wochentag in den letzten 8 Wochen mindestens zweimal gleich gefahren wurden und noch fehlen.
  func tourVorschlaege(_ tag: String) -> [Tourvorschlag] {
    if tag < heute() { return [] }
    var m: [String: (t: Datensatz, tage: Set<String>)] = [:]
    let ag = { (t: Datensatz) in t.text("auftraggeberId").isEmpty ? t.text("auftraggeber") : t.text("auftraggeberId") }
    for i in 1...8 { let d = plusTage(tag, -7 * i); for t in touren(am: d) where t.status != "STORNIERT" { m[[t.text("kennzeichen"), ag(t), t.text("einsatzart"), t.text("tourNr"), t.text("uhrzeit")].joined(separator: "|"), default: (t, [])].tage.insert(d) } }
    let da = touren(am: tag)
    return m.values.filter { x in x.tage.count >= 2 && !da.contains { $0.text("kennzeichen") == x.t.text("kennzeichen") && ag($0) == ag(x.t) && $0.text("einsatzart") == x.t.text("einsatzart") } }
      .sorted { ($1.tage.count, $0.t.id) < ($0.tage.count, $1.t.id) }.prefix(8).map { Tourvorschlag(t: $0.t, wochen: $0.tage.count) }
  }

  // MARK: Endkunden

  /// Sorgt für einen Statuslink-Code an Tour oder Stopp.
  func mitStatusCode(_ tabelle: String, _ d: Datensatz) -> Datensatz {
    guard !token.isEmpty, var x = satz(tabelle, d.id), x.text("statusCode").isEmpty else { return satz(tabelle, d.id) ?? d }
    x.setze("statusCode", zufall(20, "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789")); merke(tabelle, x); return x
  }
  /// Öffentlicher Link für den Endkunden: Status ohne Anmeldung, nach der Lieferung mit Bewertung.
  func statusLink(_ code: String) -> String { code.isEmpty ? "" : "\(oeffentlicheAdresse)status.html?s=\(code)&c=\(urlTeil(adresse))" }
  /// Lieferavis oder nach der Zustellung die Bitte um Bewertung, für die Tour oder einen Stopp.
  func avis(_ t: Datensatz, stopp s: Datensatz? = nil) -> Schreiben {
    let fertig = s.map { $0.status == "ERLEDIGT" } ?? (t.status == "ERLEDIGT" || !t.text("abgeliefertAm").isEmpty), q = s ?? t
    let firma = einstellung("name", "Ihr Lieferteam"), ag = auftraggeberName(t), link = statusLink(q.text("statusCode")), gruss = "Guten Tag" + (q.text("kundeName").isEmpty ? "" : " " + q.text("kundeName"))
    var text: String
    if fertig { text = "\(gruss),\nvielen Dank! Ihre Lieferung wurde zugestellt. Wie zufrieden waren Sie? Hier können Sie uns mit 1 bis 5 Sternen bewerten (dauert 10 Sekunden):\n\(link)\nViele Grüße\n\(firma)" }
    else {
      let f = q.text("zeitfenster").replacingOccurrences(of: "\\s*[–-]\\s*", with: " und ", options: .regularExpression), adr = q.text(s == nil ? "kundeAdresse" : "adresse")
      let wann = !f.isEmpty ? " zwischen " + f : t.text("uhrzeit").isEmpty ? "" : " ab ca. \(t.text("uhrzeit")) Uhr"
      text = "\(gruss),\nIhre Lieferung\(ag.isEmpty ? "" : " von " + ag) kommt am \(datumMitTag(t.text("datum")))\(wann).\(adr.isEmpty ? "" : "\nAdresse: " + adr)\nBitte sorgen Sie dafür, dass jemand vor Ort ist.\(link.isEmpty ? "" : "\nAktueller Status: " + link)\nViele Grüße\n\(firma)"
    }
    if let wort = ["ABHOLUNG": "Die Abholung", "MONTAGE": "Unser Montageteam"][s?.art ?? ""], let r = text.range(of: "Ihre Lieferung") { text.replaceSubrange(r, with: wort) }
    return Schreiben(an: q.text("kundeEmail"), betreff: fertig ? "Wie war Ihre Lieferung?" : (s == nil ? "Ihr Liefertermin am " : "Ihr Termin am ") + datumText(t.text("datum")), text: text)
  }
  /// Offene Stopps grob nach Nähe ordnen: vom ersten aus immer die nächstliegende Postleitzahl.
  func ordneStoppsNachPlz(_ tourId: String) {
    let plz = { (s: Datensatz) in treffer(s.text("adresse"), "\\b(\\d{5})\\b").flatMap { Int($0[1]) } }, l = stopps(tourId), offen = l.filter { $0.status != "ERLEDIGT" }
    var mit = offen.filter { plz($0) != nil }, reihe: [Datensatz] = []
    while let jetzt = reihe.isEmpty ? mit.first : mit.min(by: { abs(plz($0)! - plz(reihe.last!)!) < abs(plz($1)! - plz(reihe.last!)!) }) { reihe.append(jetzt); mit.removeAll { $0.id == jetzt.id } }
    for (k, var s) in (l.filter { $0.status == "ERLEDIGT" } + reihe + offen.filter { plz($0) == nil }).enumerated() where s.cent("reihenfolge") != k + 1 { s.setze("reihenfolge", k + 1); merke("stopps", s) }
  }
  func nachnahmeQuittung(_ t: Datensatz) -> Datensatz? { anlagen(t.id).first { $0.text("anzeigename").hasPrefix("Nachnahme abgegeben") } }
  /// Der Auftraggeber hat die kassierte Nachnahme erhalten: Unterschrift als Anlage der Tour.
  func quittiereNachnahme(_ t: Datensatz, name: String, unterschrift: Data) throws {
    try legeAnlage(t.id, name: "\(name) \(heute()) \(geldOhneSymbol(stoppSumme(t.id))) EUR.png", daten: unterschrift, vorspann: "Nachnahme abgegeben – ")
  }

  // MARK: Versand an alle

  /// Je eingeteilter Person die eigene Tour.
  func tagesSendungen(_ tag: String) -> [Sendung] {
    touren(am: tag).filter { !$0.text("kennzeichen").isEmpty && $0.status != "STORNIERT" }.flatMap { t in team(t).compactMap(mitarbeiter).map { m in
      Sendung(id: t.id + m.id, name: m.text("name"), zusatz: zeile([t.text("kennzeichen"), tourText(t)]), telefon: m.text("telefon"), text: "Hallo \(vorname(m)),\n" + tourNachricht(t, an: m.id), tour: t.id)
    } }
  }
  func sammelSmsCsv(_ l: [Sendung]) -> String {
    (["nummer,name,nachricht"] + l.filter { !$0.telefon.isEmpty }.map { s in
      "\(intNummer(s.telefon)),\(s.name.replacingOccurrences(of: ",", with: " ")),Hallo {name}, " + s.text.split(separator: "\n").dropFirst().joined(separator: " | ")
    }).joined(separator: "\r\n")
  }

  // MARK: Pläne

  /// Woche als Tabelle: Fahrzeuge oder Personal × Tage.
  func wochenplan(_ tag: String, personal: Bool) -> Wochenplan {
    let tage = (0..<7).map { plusTage(montag(tag), $0) }, l = tage.map { touren(am: $0).filter { $0.status != "STORNIERT" } }, ohne = "(ohne Fahrzeug)"
    if personal {
      let leute = aktivesPersonal
      return Wochenplan(tage: tage, zeilen: leute.map { m in (m.text("name"), tage.indices.map { i in
        let t = l[i].filter { team($0).contains(m.id) }, weg = abwesend(m.id, tage[i]).map { $0.text("grund").isEmpty ? "abwesend" : $0.text("grund") } ?? ""
        return Planfeld(texte: t.map { zeile([$0.text("kennzeichen").isEmpty ? "–" : $0.text("kennzeichen"), auftraggeberName($0), $0.text("uhrzeit")]) }, abwesend: weg, doppelt: t.count > 1 || !weg.isEmpty && !t.isEmpty)
      }) }, summe: tage.indices.map { i in leute.filter { m in l[i].contains { team($0).contains(m.id) } }.count })
    }
    let bekannt = fahrzeuge.filter { $0.status != "STILLGELEGT" }.map { $0.text("kennzeichen") }, andere = Set(l.joined().map { $0.text("kennzeichen").isEmpty ? ohne : $0.text("kennzeichen") }).subtracting(bekannt).sorted()
    return Wochenplan(tage: tage, zeilen: (bekannt + andere).map { kz in (kz, tage.indices.map { i in
      let t = l[i].filter { ($0.text("kennzeichen").isEmpty ? ohne : $0.text("kennzeichen")) == kz }
      return Planfeld(texte: t.map { x in let b = beifahrer(x).count; return zeile([auftraggeberName(x).isEmpty ? (x.text("name").isEmpty ? "Tour" : x.text("name")) : auftraggeberName(x), (maName(x.text("fahrerId")).isEmpty ? "–" : maName(x.text("fahrerId"))) + (b > 0 ? " +\(b)" : "")]) }, doppelt: t.count > 1 && kz != ohne)
    }) }, summe: l.map(\.count))
  }
  /// Tagesplan zum Aushängen (A4 quer) oder schmal für das Handy der Fahrer.
  func tagesplanHtml(_ tag: String, schmal: Bool = false) -> String {
    let l = touren(am: tag).filter { !$0.text("kennzeichen").isEmpty || !team($0).isEmpty }, titel = "\(wochentag(tag)), \(datumText(tag))"
    let rahmen = { (stil: String, rumpf: String) in "<!doctype html><html lang=\"de\"><head><meta charset=\"utf-8\"><title>Tourenplan \(tag)</title><style>\(stil)</style></head><body>\(rumpf)</body></html>" }
    if schmal {
      return rahmen("body{font:10pt Arial,sans-serif}.t{border:1px solid #999;border-radius:6px;padding:5px;margin-bottom:6px;break-inside:avoid}b{font-size:11pt}h1{font-size:13pt;margin:0 0 6px}", "<h1>Touren \(esc(titel))</h1>" + l.map { t in
        "<div class=\"t\"><b>\(esc(t.text("kennzeichen")))</b> \(t.text("uhrzeit").isEmpty ? "" : "ab " + esc(t.text("uhrzeit")))<br>\(esc(zeile([t.text("tourNr").isEmpty ? "" : "Tour " + t.text("tourNr"), auftraggeberName(t), t.text("name"), t.text("einsatzart")])))<br>\(esc(team(t).map(maName).joined(separator: ", ")))\(t.text("notiz").isEmpty ? "" : "<br>" + esc(t.text("notiz")))</div>" }.joined())
    }
    var spalten: [(String, (Datensatz) -> String)] = [("Fahrzeug", { $0.text("kennzeichen") }), ("Tour", { $0.text("tourNr") }), ("Auftraggeber", auftraggeberName), ("Name", { $0.text("name") }), ("Ladezeit", { $0.text("uhrzeit") }), ("Einsatzart", { $0.text("einsatzart") }), ("Fahrer", { self.maName($0.text("fahrerId")) })]
    for i in 0..<max(1, l.map { beifahrer($0).count }.max() ?? 0) { spalten.append(("Beifahrer \(i + 1)", { let b = beifahrer($0); return i < b.count ? self.maName(b[i]) : "" })) }
    spalten = spalten.filter { s in l.contains { !s.1($0).isEmpty } }
    let f = frei(am: tag), gruppe = { (t: String, n: [String]) in n.isEmpty ? "" : "<p><b>\(esc(t)) (\(n.count)):</b> \(esc(n.joined(separator: ", ")))</p>" }
    let rollen = [("Fahrer", "FAHRER"), ("Fahrer/Beifahrer", "BEIDES"), ("Beifahrer", "BEIFAHRER")].map { n, r in gruppe(n, f.personal.filter { maRollen.wort($0.text("rolle")).k == r }.map { $0.text("name") }) }.joined()
    return rahmen("body{font:10pt Arial,sans-serif;margin:0}table{border-collapse:collapse;width:calc(100% - 1px)}td,th{border:1px solid #999;padding:3px 5px;text-align:left}th{background:#eee}h1{font-size:14pt;margin:0 0 6px}p{margin:2px 0;font-size:9pt}h3{font-size:10pt;margin:8px 0 2px}", """
      <h1>Tourenplan \(esc(titel))\(einstellung("name").isEmpty ? "" : " – " + esc(einstellung("name")))</h1><table><tr>\(spalten.map { "<th>\($0.0)</th>" }.joined())</tr>\(l.map { t in "<tr>\(spalten.map { "<td>\(esc($0.1(t)))</td>" }.joined())</tr>" }.joined())</table>
      <h3>Freies Personal</h3>\(rollen)\(gruppe("Abwesend", f.abwesend.map { "\($0.text("name")) (\(abwesend($0.id, tag)?.text("grund") ?? ""))" }))<h3>Freie Fahrzeuge</h3>\(f.fahrzeuge.isEmpty ? "<p>keine</p>" : gruppe("Fahrzeuge", f.fahrzeuge.map { $0.text("kennzeichen") }))
      """)
  }
}
