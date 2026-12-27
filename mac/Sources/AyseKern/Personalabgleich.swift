import Foundation

// Doppelte Personen zusammenführen und Personal-Dateien (z. B. aus Lohnabrechnungen) einlesen – wie maZusammenfuehren() und personalImportieren() in web/index.html.

public struct PersonalDatei: Sendable {
  public let leute: [Datensatz], quelle: String
  let lohn, abwesenheiten, dokumente: [Datensatz]
  public var anzahlLohn: Int { lohn.count }
  public var anzahlDokumente: Int { dokumente.count }
  public init(_ d: Data) throws {
    guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], j["mitarbeiter"] is [Any] || j["lohn"] is [Any] else { throw CloudFehler("Das ist keine Personal-Datei") }
    let l = { (k: String) in (j[k] as? [[String: Any]] ?? []).map { Datensatz($0.mapValues(Wert.init)) } }
    leute = l("mitarbeiter"); lohn = l("lohn"); abwesenheiten = l("abwesenheiten"); dokumente = l("dokumente"); quelle = j["quelle"] as? String ?? ""
  }
}
public enum Zuordnungsart: Hashable, Sendable { case neu, weg, person(String) }
public struct ImportErgebnis: Sendable { public var neu = 0, ergaenzt = 0, lohn = 0, abwesenheiten = 0, dokumente = 0, fehler: [String] = [] }
private func wort(_ d: Datensatz, _ k: String) -> String { if case .zahl(let z) = d.felder[k] { return zahlText(z) }; return d.text(k) } // Personalnummern stehen auch als Zahl in der Datei
private func leer(_ w: Wert?) -> Bool { [nil, .null, .text("")].contains(w) }

@MainActor public extension Stand {
  // MARK: Zusammenführen

  /// Alle Namensteile der einen Person stecken im Namen der anderen; verschiedene Personalnummern schließen das aus.
  func doppeltePersonen() -> [(Datensatz, Datensatz)] {
    let l = personal.map { ($0, Set(nameSchluessel($0.text("name")).split(separator: " ").filter { $0.count > 1 })) }.filter { !$0.1.isEmpty }
    return l.indices.flatMap { i in l.indices.filter { $0 > i }.compactMap { j -> (Datensatz, Datensatz)? in
      let a = l[i], b = l[j], na = wort(a.0, "personalnummer"), nb = wort(b.0, "personalnummer")
      return (na.isEmpty || nb.isEmpty || na == nb) && (a.1.isSubset(of: b.1) || b.1.isSubset(of: a.1)) ? (a.0, b.0) : nil
    } }
  }
  /// Alles von weg nach ziel umhängen, weg danach löschen. Vorher alle Dokumente laden (ladeAnlage) – was hier nicht liegt, lässt sich nicht umhängen.
  func fuehreZusammen(person weg: Datensatz, in ziel: Datensatz, name: String) throws {
    guard weg.id != ziel.id else { return }
    guard anlagen(weg.id).allSatisfy({ FileManager.default.fileExists(atPath: anlageDatei($0).path) }) else { throw CloudFehler("Nicht alle Dokumente von \(weg.text("name")) sind geladen – bitte mit Internet erneut versuchen") }
    let neu = { (id: String) in id == weg.id ? ziel.id : id }
    for var t in alle("touren") where team(t).contains(weg.id) {
      let f = neu(t.text("fahrerId")); var schon: Set = [f]
      t.setze("fahrerId", f); t.setze("beifahrerIds", beifahrer(t).map(neu).filter { schon.insert($0).inserted }.joined(separator: ",")); merke("touren", t)
    }
    let lohn = Set(mitFeld("personaleintraege", "mitarbeiterId", ziel.id).filter { $0.art == "LOHN" }.map { $0.text("datum") })
    for tab in ["zeiten", "abwesenheiten", "personaleintraege", "tachotage"] {
      for var x in alle(tab) where x.text("mitarbeiterId") == weg.id { if tab == "personaleintraege", x.art == "LOHN", lohn.contains(x.text("datum")) { entferne(tab, x) } else { x.setze("mitarbeiterId", ziel.id); merke(tab, x) } }
    }
    for var a in alle("aufgabenIntern") where a.text("zustaendigId") == weg.id || (a.text("bezugArt") == "mitarbeiter" && a.text("bezugId") == weg.id) {
      a.setze("zustaendigId", neu(a.text("zustaendigId"))); if a.text("bezugArt") == "mitarbeiter" { a.setze("bezugId", neu(a.text("bezugId"))) }; merke("aufgabenIntern", a)
    }
    for var f in alle("faelle") where f.text("fahrerId") == weg.id { f.setze("fahrerId", ziel.id); merke("faelle", f) }
    haengeAnlagenUm(von: weg.id, nach: ziel.id)
    var m = ziel; let name = name.trimmingCharacters(in: .whitespaces).isEmpty ? ziel.text("name") : name.trimmingCharacters(in: .whitespaces); var schon: Set = [nameSchluessel(name), ""]
    for (k, w) in weg.felder where !["id", "name", "aliase", "notiz", "geaendertAm", "rev"].contains(k) && !leer(w) && leer(m.felder[k]) { m.felder[k] = w }
    m.setze("aliase", [ziel.text("aliase"), weg.text("aliase"), weg.text("name"), ziel.text("name")].flatMap { $0.split(separator: ";") }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { schon.insert(nameSchluessel($0)).inserted }.joined(separator: "; "))
    m.setze("notiz", zeile([ziel.text("notiz"), weg.text("notiz") == ziel.text("notiz") ? "" : weg.text("notiz")], "\n")); m.setze("name", name)
    speichereMitarbeiter(m); entferne("mitarbeiter", weg)
  }

  // MARK: Einlesen

  private func finde(_ x: Datensatz) -> Datensatz? { let nr = wort(x, "personalnummer"); return (nr.isEmpty ? nil : alle("mitarbeiter").first { wort($0, "personalnummer") == nr }) ?? mitarbeiterNamens(x.text("name")) }
  /// Vorhandene Person; aehnlich = der Name ist nur ähnlich und sollte geprüft werden.
  func vorschlag(_ x: Datensatz) -> (art: Zuordnungsart, aehnlich: Bool) {
    if let m = finde(x) { return (.person(m.id), false) }
    let nr = wort(x, "personalnummer"), t = Set(nameSchluessel(x.text("name")).split(separator: " ").filter { $0.count > 1 }); if t.isEmpty { return (.neu, false) }
    let l = alle("mitarbeiter").filter { m in
      let n = wort(m, "personalnummer"), u = nameSchluessel(m.text("name")).split(separator: " ").filter { $0.count > 1 }, g = u.filter(t.contains).count
      return (nr.isEmpty || n.isEmpty || n == nr) && (g >= 2 || (u.count >= 2 && g == u.count))
    }
    return l.count == 1 ? (.person(l[0].id), true) : (.neu, false)
  }
  /// Vorhandene Angaben bleiben, leere Felder werden ergänzt; je Person und Monat eine Lohnabrechnung.
  @discardableResult func uebernimm(personal d: PersonalDatei, _ zuordnung: [Zuordnungsart]) -> ImportErgebnis {
    var r = ImportErgebnis(), zuNr: [String: String] = [:], zuName: [String: String] = [:], aus: Set<String> = []; let felder = Set(mitarbeiterFelder.flatMap { $0.felder.map(\.k) })
    let schluessel = { (x: Datensatz) in wort(x, "personalnummer").isEmpty ? "n:" + nameSchluessel(x.text("name")) : wort(x, "personalnummer") }
    func person(_ x: Datensatz) -> Datensatz? { if aus.contains(schluessel(x)) { return nil }; return (zuNr[wort(x, "personalnummer")] ?? zuName[nameSchluessel(x.text("name"))]).flatMap(mitarbeiter) ?? finde(x) }
    for (roh, z) in zip(d.leute, zuordnung) {
      let nr = wort(roh, "personalnummer"), name = roh.text("name").trimmingCharacters(in: .whitespaces); if name.isEmpty && nr.isEmpty { continue }
      if z == .weg { aus.insert(schluessel(roh)); continue }
      var sauber = roh.felder.filter { felder.contains($0.key) && !leer($0.value) }; if !nr.isEmpty { sauber["personalnummer"] = .text(nr) }
      if case .text(let t) = sauber["aktiv"] { sauber["aktiv"] = .bool(!["nein", "false", "0"].contains(t.lowercased())) }
      if case .text(let t) = sauber["monteur"] { sauber["monteur"] = .bool(["ja", "true", "1"].contains(t.lowercased())) }
      var m: Datensatz
      if case .person(let id) = z, let alt = mitarbeiter(id) {
        m = alt; for (k, w) in sauber where leer(m.felder[k]) { m.felder[k] = w }
        if !name.isEmpty, nameSchluessel(name) != nameSchluessel(alt.text("name")), !alt.text("aliase").split(separator: ";").contains(where: { nameSchluessel(String($0)) == nameSchluessel(name) }) { m.setze("aliase", zeile([alt.text("aliase"), name], "; ")) }
        if m.felder != alt.felder { merke("mitarbeiter", m); r.ergaenzt += 1 }
      } else {
        m = Datensatz(["aktiv": .bool(true), "rolle": .text("BEIDES"), "anstellung": .text("VOLLZEIT")].merging(sauber) { $1 }.merging(["id": .text(kennung()), "name": .text(name.isEmpty ? nr : name)]) { $1 }); speichereMitarbeiter(m); r.neu += 1
      }
      if !nr.isEmpty { zuNr[nr] = m.id }; if !name.isEmpty { zuName[nameSchluessel(name)] = m.id }
    }
    if istAdmin {
      for x in d.lohn {
        guard let m = person(x), x.text("monat").range(of: "^\\d{4}-\\d{2}", options: .regularExpression) != nil else { continue }
        let datum = String(x.text("monat").prefix(7)) + "-01"; var e = personalakte(m.id).first { $0.art == "LOHN" && $0.text("datum") == datum } ?? Datensatz(["id": .text(kennung()), "firmaId": .text(""), "mitarbeiterId": .text(m.id), "art": .text("LOHN"), "datum": .text(datum), "bis": .null])
        for k in ["bruttoCent", "nettoCent", "kostenCent"] { e.felder[k] = x.zahl(k).map { Wert.zahl($0.rounded()) } ?? Wert.null }
        e.felder["stunden"] = x.zahl("stunden").map { Wert.zahl(($0 * 100).rounded()) } ?? Wert.null; e.setze("text", x.text("text")); merke("personaleintraege", e); r.lohn += 1
      }
    }
    for x in d.abwesenheiten {
      let von = x.text("von"), bis = x.text("bis").isEmpty ? von : x.text("bis"); guard let m = person(x), !von.isEmpty, !abwesenheiten(m.id).contains(where: { $0.text("von") == von && ($0.text("bis").isEmpty ? von : $0.text("bis")) == bis }) else { continue }
      speichereAbwesenheit(Datensatz(["id": .text(kennung()), "mitarbeiterId": .text(m.id), "von": .text(von), "bis": .text(bis), "grund": .text(x.text("grund")), "notiz": .text(x.text("notiz"))])); r.abwesenheiten += 1
    }
    for x in d.dokumente {
      guard let m = person(x), let b = Data(base64Encoded: x.text("base64")) else { continue }
      let art = (x.text("art").isEmpty ? "Sonstiges" : x.text("art")) + " – ", name = x.text("name"); if anlagen(m.id).contains(where: { $0.text("anzeigename") == art + name }) { continue }
      do { try legeAnlage(m.id, name: name, daten: b, vorspann: art); r.dokumente += 1 } catch { r.fehler.append(error.localizedDescription) }
    }
    return r
  }
}
