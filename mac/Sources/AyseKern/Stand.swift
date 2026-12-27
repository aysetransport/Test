import Foundation
import Observation

public let tabellenNamen = ["faelle", "verlauf", "anlagen", "auftraggeber", "adressen", "ansprechpartner", "preise", "aktivitaeten", "aufgaben", "dokumente", "chancen",
  "belege", "fahrzeuge", "fahrzeugeintraege", "mitarbeiter", "personaleintraege", "abwesenheiten", "einsatzarten", "touren", "zeiten", "aufgabenIntern", "tachotage",
  "stopps", "eingangsrechnungen", "lager"]
/// Bleiben erhalten, wenn ihre Firma gelöscht wird (Aufbewahrungspflicht).
private let bleibtOhneFirma: Set = ["belege", "lager"]
/// Ältere Cloud-Skripte würden Felder verwerfen (wie CLOUD_API in web/index.html).
private let mindestApi = 17.0
public let standardCloud = "https://script.google.com/macros/s/AKfycbw_wOlZk2pXCaHAVOOCjwhDnWP7p9XeoIz8NisZR7NApIj-Xfgd_lP5j8KjPE11OFbQuA/exec"

/// Alles, was die App weiß: die Tabellen der Cloud, Einstellungen dieses Macs und der Abgleich.
@MainActor @Observable public final class Stand {
  public private(set) var tabellen: [String: [String: Datensatz]] = [:]
  public var einstellungen: [String: String] = [:] { didSet { puffer = [:]; planeSpeichern() } }
  public internal(set) var rolle = ""
  public private(set) var name = ""
  public private(set) var laeuft = false
  public private(set) var fehler = ""
  public private(set) var zuletzt: Date?
  /// Sitzungs-Token der Cloud; leer = nicht angemeldet.
  public private(set) var token: String

  /// Meldung aus dem Hintergrund, die Oberfläche zeigt sie einmal
  public var hinweis = ""
  /// Neuere Fassung dieser App, falls eine bereitliegt
  public var neueApp: (version: String, adresse: URL)?
  /// Die letzten 300 Änderungen auf diesem Mac
  @ObservationIgnored public private(set) var protokoll: [Protokollzeile] = []
  @ObservationIgnored private var seit = 0.0
  @ObservationIgnored private var kennung = ""
  @ObservationIgnored private var sichtRolle = ""
  @ObservationIgnored private var neuAngelegt = 0
  @ObservationIgnored private var nochmal = false
  @ObservationIgnored private var apiGeprueft = false
  /// Fassung des Cloud-Skripts, 0 vor dem ersten Abgleich.
  public internal(set) var cloudApi = 0.0
  @ObservationIgnored private var speicherAufgabe: Task<Void, Never>?
  @ObservationIgnored private var abgleichAufgabe: Task<Void, Never>?
  @ObservationIgnored private let datei: URL
  @ObservationIgnored private let tokenMerken: (String) -> Void
  @ObservationIgnored var gutschriftenJeRechnung: [String: [Datensatz]]?
  /// Zwischenergebnisse teurer Auswertungen; jede Datenänderung verwirft sie.
  @ObservationIgnored private var puffer: [String: Any] = [:]
  /// Tagesstände für „Rückgängig“ in der Tourenplanung.
  @ObservationIgnored var tourSchritte: [(tag: String, touren: [Datensatz])] = []
  /// Ordner der App auf diesem Mac (Anlagen, Postfach).
  @ObservationIgnored public let ordner: URL

  public init(ordner: URL, token: String, tokenMerken: @escaping (String) -> Void) {
    self.ordner = ordner; datei = ordner.appendingPathComponent("stand.json"); self.token = token; self.tokenMerken = tokenMerken
    try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    lade()
  }

  // MARK: Datensätze

  public func alle(_ tabelle: String) -> [Datensatz] { (tabellen[tabelle] ?? [:]).values.filter { !$0.geloescht } }
  public func satz(_ tabelle: String, _ id: String) -> Datensatz? { tabellen[tabelle]?[id].flatMap { $0.geloescht ? nil : $0 } }

  /// Datensatz ändern oder anlegen; geht nach kurzer Pause auf die Platte und in die Cloud.
  public func merke(_ tabelle: String, _ d: Datensatz) {
    var d = d; let alt = tabellen[tabelle]?[d.id]
    let n = ["name", "titel", "nummer", "fallnummer", "kennzeichen", "artikel", "anzeigename", "lieferant", "text", "datum"].lazy.map { d.geloescht ? alt?.text($0) ?? "" : d.text($0) }.first { !$0.isEmpty } ?? ""
    if let v = protokoll.first, v.satz == d.id, v.was == "geändert", !d.geloescht, let z = alsZeitpunkt(v.zeit), Date().timeIntervalSince(z) < 60 { protokoll.removeFirst() } // Tippen im Formular nicht zwanzigmal zählen
    protokoll.insert(Protokollzeile(zeit: jetztIso(), tabelle: tabelle, was: d.geloescht ? "gelöscht" : alt == nil ? "angelegt" : "geändert", name: String(n.prefix(80)), satz: d.id), at: 0); if protokoll.count > 300 { protokoll.removeLast() }
    d.setze("geaendertAm", jetztIso())
    d.geaendert = true; d.zaehler = (tabellen[tabelle]?[d.id]?.zaehler ?? 0) + 1
    lege(tabelle, d.id, d); planeSpeichern(); planeAbgleich()
  }
  /// Löschvermerk – das Löschen muss auch bei den anderen Geräten ankommen.
  public func entferne(_ tabelle: String, _ d: Datensatz) {
    var weg = Datensatz(["id": .text(d.id), "firmaId": .text(d.text("firmaId")), "geloescht": .bool(true)])
    for k in ["fallId", "tourId", "fahrzeugId"] where !d.text(k).isEmpty { weg.setze(k, d.text(k)) } // daran prüft die Cloud, wozu der Eintrag gehört
    if tabelle != "anlagen" { halte(tabelle, d) }
    merke(tabelle, weg)
  }
  /// Zuletzt Gelöschtes; alles aus einem Klick gehört zusammen.
  public private(set) var geloescht: [(tabelle: String, d: Datensatz)] = []
  @ObservationIgnored private var geloeschtUm = Date.distantPast
  /// Solange „Rückgängig“ angeboten wird, geht der Löschvermerk noch nicht in die Cloud – dort bliebe Gelöschtes gelöscht.
  var haelt: Bool { !geloescht.isEmpty && Date().timeIntervalSince(geloeschtUm) < 8 }
  private func halte(_ tabelle: String, _ d: Datensatz) {
    if Date().timeIntervalSince(geloeschtUm) > 0.5 { geloescht = [] }
    geloescht.append((tabelle, d)); geloeschtUm = Date(); let um = geloeschtUm
    Task { [weak self] in try? await Task.sleep(for: .seconds(8)); if self?.geloeschtUm == um { self?.geloescht = []; self?.planeAbgleich(.zero) } }
  }
  public func holeZurueck() { let l = geloescht; geloescht = []; for (t, d) in l { merke(t, d) } }
  /// Vermerk der Cloud übernehmen, ohne ihn als eigene Änderung hochzuladen.
  func uebernimmStill(_ tabelle: String, _ d: Datensatz) { lege(tabelle, d.id, d); planeSpeichern() }
  /// Nur hier entfernen – die Cloud löscht den Eintrag selbst mit (Verlauf eines Falls, Einträge einer Firma).
  func vergiss(_ tabelle: String, _ id: String) { if tabelle != "anlagen", let d = satz(tabelle, id) { halte(tabelle, d) }; lege(tabelle, id, nil); planeSpeichern() }

  /// Ergebnis merken, bis sich Daten, Einstellungen oder der Tag ändern.
  func gepuffert<T>(_ k: String, _ rechne: () -> T) -> T {
    _ = tabellen.count; _ = einstellungen.count // auch bei gefülltem Puffer lesen, sonst bemerkt SwiftUI Änderungen nicht
    let k = heute() + k
    if let w = puffer[k] as? T { return w }
    let w = rechne(); puffer[k] = w; return w
  }
  /// Einträge einer Tabelle, deren Feld k den Wert w hat.
  func mitFeld(_ tabelle: String, _ k: String, _ w: String) -> [Datensatz] {
    gepuffert("feld:\(tabelle):\(k)") { Dictionary(grouping: alle(tabelle)) { $0.text(k) } }[w] ?? []
  }

  private func lege(_ tabelle: String, _ id: String, _ d: Datensatz?) {
    tabellen[tabelle, default: [:]][id] = d
    puffer = [:]
    if tabelle == "belege" { gutschriftenJeRechnung = nil }
  }

  // MARK: Platte

  private func lade() {
    guard let daten = try? Data(contentsOf: datei) else { return }
    guard let j = try? JSONSerialization.jsonObject(with: daten) as? [String: Any], let t = j["tabellen"] as? [String: [[String: Any]]] else {
      // Beschädigte Datei aufheben statt überschreiben: darin können Änderungen stecken, die noch nicht in der Cloud sind.
      try? FileManager.default.moveItem(at: datei, to: datei.deletingLastPathComponent().appendingPathComponent("stand-defekt-\(Int(Date().timeIntervalSince1970)).json"))
      fehler = "Die lokalen Daten waren beschädigt und werden neu aus der Cloud geladen"; return
    }
    for (name, liste) in t {
      tabellen[name] = Dictionary(liste.map { roh in
        var f = roh; let geaendert = f.removeValue(forKey: "_geaendert") != nil
        var d = Datensatz(f.mapValues(Wert.init)); d.geaendert = geaendert; return (d.id, d)
      }, uniquingKeysWith: { a, _ in a })
    }
    einstellungen = j["einstellungen"] as? [String: String] ?? [:]
    seit = j["seit"] as? Double ?? 0; kennung = j["kennung"] as? String ?? ""; sichtRolle = j["sichtRolle"] as? String ?? ""
    protokoll = (j["protokoll"] as? String).flatMap { try? JSONDecoder().decode([Protokollzeile].self, from: Data($0.utf8)) } ?? []
    rolle = j["rolle"] as? String ?? ""; name = j["name"] as? String ?? ""
  }
  // shortcut: schreibt immer den ganzen Stand auf dem Haupt-Thread, ab einigen zehntausend Datensätzen auf SQLite umstellen
  public func speichere() {
    speicherAufgabe?.cancel(); speicherAufgabe = nil
    let t = tabellen.mapValues { $0.values.map { d -> [String: Any] in
      var f = d.felder.mapValues(\.any); if d.geaendert { f["_geaendert"] = true }; return f
    } }
    do {
      let daten = try JSONSerialization.data(withJSONObject: ["tabellen": t, "einstellungen": einstellungen, "seit": seit, "kennung": kennung, "sichtRolle": sichtRolle, "rolle": rolle, "name": name,
        "protokoll": String(decoding: try JSONEncoder().encode(protokoll), as: UTF8.self)])
      try daten.write(to: datei, options: .atomic)
      try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: datei.path)
    } catch { fehler = "Speichern auf diesem Mac fehlgeschlagen: \(error.localizedDescription)" }
  }
  private func planeSpeichern() {
    guard speicherAufgabe == nil else { return }
    speicherAufgabe = Task { [weak self] in try? await Task.sleep(for: .milliseconds(500)); if !Task.isCancelled { self?.speichere() } }
  }

  // MARK: Cloud

  public var adresse: String { let a = einstellungen["apiUrl"] ?? ""; return a.isEmpty ? standardCloud : a }
  public var wartend: Int { tabellen.values.reduce(0) { n, t in n + t.values.reduce(0) { $0 + ($1.geaendert ? 1 : 0) } } }

  /// Anmelden mit Benutzername und Passwort oder (login leer) mit der Cloud-PIN.
  public func anmelden(login: String, passwort: String) async throws {
    let roh = login.isEmpty ? try await cloudAufruf(adresse, "anmelden", [passwort]) : try await cloudAufruf(adresse, "einloggen", [login, passwort])
    guard let r = roh as? [String: Any], let t = r["token"] as? String, !t.isEmpty else { throw CloudFehler("Die Anmeldung hat nicht geklappt") }
    guard r["rolle"] as? String != "FAHRER" else { throw CloudFehler("Fahrer-Logins sehen keine Finanzen – bitte die Fahrer-App nutzen") }
    token = t; tokenMerken(t); rolle = r["rolle"] as? String ?? ""; name = login.isEmpty ? "Admin" : r["name"] as? String ?? login
    fehler = ""; apiGeprueft = false; speichere()
    await abgleichen()
  }
  /// Abmelden entfernt auch die Firmendaten von diesem Mac. @return false, wenn noch Änderungen auf den Abgleich warten
  public func abmelden(trotzdem: Bool = false) async -> Bool {
    if !trotzdem { await abgleichen(sofort: true); if wartend > 0 || !anlagenOhneCloud.isEmpty { return false } }
    abgleichAufgabe?.cancel()
    _ = try? await cloudAufruf(adresse, "abmelden", [token])
    token = ""; tokenMerken(""); tabellen = [:]; gutschriftenJeRechnung = nil; puffer = [:]; seit = 0; kennung = ""; sichtRolle = ""; rolle = ""; name = ""; zuletzt = nil; fehler = ""; tourSchritte = []; protokoll = []
    for k in ["Anlagen", "Postfach", "Sicherungen"] { try? FileManager.default.removeItem(at: ordner.appendingPathComponent(k)) }
    speichere(); return true
  }

  public func planeAbgleich(_ nach: Duration = .milliseconds(1200)) {
    guard !token.isEmpty else { return }
    abgleichAufgabe?.cancel()
    abgleichAufgabe = Task { [weak self] in try? await Task.sleep(for: nach); if !Task.isCancelled { self?.starteAbgleich() } }
  }
  /// Als eigene Aufgabe: ein neuer Tastendruck bricht nur das Warten ab, nie einen laufenden Abgleich.
  private func starteAbgleich() { Task { await abgleichen() } }

  /// Hat ein anderes Gerät etwas geändert? (schnelle Nachfrage ohne die ganzen Daten)
  public func pruefeStand() async {
    guard !token.isEmpty, !laeuft else { return }
    if wartend > 0 || !anlagenOhneCloud.isEmpty || zuletzt == nil || !fehler.isEmpty { await abgleichen(); return }
    guard let r = try? await cloudAufruf(adresse, "stand", [token]) as? [String: Any] else { return }
    if r["rev"] as? Double != seit || r["kennung"] as? String != kennung { await abgleichen() }
  }

  /// Änderungen hochladen und Neues übernehmen – gleiche Regeln wie abgleich() in web/index.html.
  public func abgleichen(sofort: Bool = false) async {
    guard !token.isEmpty else { return }
    if laeuft { nochmal = true; return }
    if haelt, !sofort { return } // der Abgleich kommt nach Ablauf von „Rückgängig“ von selbst
    laeuft = true; nochmal = false
    defer { laeuft = false; if nochmal { planeAbgleich(.milliseconds(300)) } }
    do {
      if !apiGeprueft {
        let st = try await cloudAufruf(adresse, "status", []) as? [String: Any]
        cloudApi = st?["api"] as? Double ?? 0
        guard cloudApi >= mindestApi else { throw CloudFehler("Das Cloud-Skript ist veraltet – bitte aktualisieren") }
        apiGeprueft = true
      }
      let mit = token, gesendet = tabellen.mapValues { $0.values.filter(\.geaendert) }
      var anfrage: [String: Any] = ["seit": seit, "kennung": kennung]
      for t in tabellenNamen { anfrage[t] = (gesendet[t] ?? []).map { $0.felder.mapValues(\.any) } }
      guard let r = try await cloudAufruf(adresse, "sync", [mit, anfrage]) as? [String: Any], let neueKennung = r["kennung"] as? String else { throw CloudFehler("Die Cloud antwortet nicht wie erwartet") }
      guard token == mit else { return } // inzwischen abgemeldet
      uebernimm(r, gesendet)
      let neueRolle = r["rolle"] as? String ?? ""
      if !kennung.isEmpty, neueKennung != kennung {
        // Der Bestand in der Cloud wurde neu angelegt: alles von hier erneut hochladen, aber nicht endlos.
        neuAngelegt += 1
        kennung = neueKennung
        guard neuAngelegt <= 2 else { throw CloudFehler("Die Cloud legt ihren Bestand ständig neu an – bitte den Ordner „Schadensfaelle“ in Google Drive prüfen") }
        for (t, saetze) in tabellen { tabellen[t] = saetze.mapValues { var d = $0; d.geaendert = true; return d } }
        seit = 0; nochmal = true
      } else if seit > 0, sichtRolle != neueRolle {
        seit = 0; nochmal = true // andere Rolle sieht einen anderen Ausschnitt – einmal alles holen
      } else { seit = r["rev"] as? Double ?? seit; neuAngelegt = 0 }
      sichtRolle = neueRolle; rolle = neueRolle; kennung = neueKennung
      fehler = ""; zuletzt = Date(); speichere()
      try await ladeAnlagenHoch()
    } catch let e as URLError { fehler = e.code == .timedOut ? "Die Cloud braucht zu lange" : "Offline" }
    catch {
      let m = error.localizedDescription
      if m.contains("GESPERRT") { fehler = m }
      else if m.contains("PIN") { token = ""; tokenMerken(""); fehler = "Bitte neu anmelden" }
      else { fehler = m }
    }
  }

  private func uebernimm(_ r: [String: Any], _ gesendet: [String: [Datensatz]]) {
    for t in tabellenNamen {
      // Gesendetes gilt als angekommen, sofern es seit dem Absenden nicht erneut geändert wurde.
      for d in gesendet[t] ?? [] {
        guard var lokal = tabellen[t]?[d.id], lokal.zaehler == d.zaehler else { continue }
        lokal.geaendert = false; lege(t, d.id, lokal.geloescht ? nil : lokal)
      }
      let fern = (r[t] as? [[String: Any]] ?? []).map { Datensatz($0.mapValues(Wert.init)) }
      for var d in fern {
        let lokal = tabellen[t]?[d.id]
        if lokal?.geaendert == true { continue } // geht beim nächsten Abgleich hoch
        if d.geloescht {
          if lokal != nil { lege(t, d.id, nil) }
          if t == "auftraggeber" {
            for k in tabellenNamen.dropFirst(4) where !bleibtOhneFirma.contains(k) {
              for x in (tabellen[k] ?? [:]).values where x.text("firmaId") == d.id && !x.geaendert { lege(k, x.id, nil) }
            }
          }
          continue
        }
        d.zaehler = lokal?.zaehler ?? 0
        if lokal != d { lege(t, d.id, d) }
      }
      // Diese Ansichten kommen immer vollständig: was fehlt, darf dieses Gerät nicht mehr sehen.
      let ansicht = r["ansicht"] as? String
      if ansicht == "FAHRER" || (ansicht == "DISPO" && t == "personaleintraege") {
        let da = Set(fern.map(\.id))
        for x in (tabellen[t] ?? [:]).values where !x.geaendert && !da.contains(x.id) { lege(t, x.id, nil) }
      }
    }
  }
}
