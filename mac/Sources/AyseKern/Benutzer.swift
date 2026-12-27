import Foundation

// Benutzer und Logins liegen nur in der Cloud (Passwörter dort gehasht), hier wird nichts davon gespeichert – wie benutzerVerwaltung() in web/index.html.

public let benutzerRollen = [Option("ADMIN", "Admin"), Option("DISPO", "Büro / Disposition"), Option("FAHRER", "Fahrer")]
public struct Benutzer: Identifiable, Equatable, Sendable {
  public var id = "", login = "", name = "", rolle = "FAHRER", mitarbeiterId = "", aktiv = true, hauptadmin = false, letzteAnmeldung = ""
  public init() {}
  init?(_ roh: Any) {
    guard let d = roh as? [String: Any], let i = d["id"] as? String else { return nil }
    id = i; login = d["login"] as? String ?? ""; name = d["name"] as? String ?? ""; rolle = d["rolle"] as? String ?? ""; mitarbeiterId = d["mitarbeiterId"] as? String ?? ""; aktiv = d["aktiv"] as? Bool ?? true; hauptadmin = d["hauptadmin"] as? Bool ?? false; letzteAnmeldung = d["letzteAnmeldung"] as? String ?? ""
  }
  /// Leer, wenn alles passt.
  public var fehler: String {
    name.trimmingCharacters(in: .whitespaces).isEmpty ? "Name fehlt" : login.range(of: "^[a-zA-Z0-9._-]{3,40}$", options: .regularExpression) == nil ? "Benutzername: 3–40 Zeichen, nur Buchstaben, Ziffern, Punkt, _ und -" : rolle == "FAHRER" && mitarbeiterId.isEmpty ? "Ein Fahrer-Login braucht die verknüpfte Person" : ""
  }
}
/// „Jörg Müller“ → „joerg.mueller“, bei Bedarf mit Nummer.
public func loginVorschlag(_ name: String, vergeben: [String]) -> String {
  let t = [("ä", "ae"), ("ö", "oe"), ("ü", "ue"), ("ß", "ss")].reduce(normal(name)) { $0.replacingOccurrences(of: $1.0, with: $1.1) }.folding(options: .diacriticInsensitive, locale: nil).replacingOccurrences(of: "ı", with: "i").filter { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == " " }.split(separator: " ").map(String.init)
  let l = String((t.count > 1 ? t[0] + "." + t[t.count - 1] : t.first ?? "fahrer").prefix(30)); var n = l, i = 2
  while vergeben.contains(n) { n = l + String(i); i += 1 }; return n
}
public func passwortVorschlag() -> String { let z = zufall(10, "abcdefghjkmnpqrstuvwxyz23456789"); return z.prefix(5) + "-" + z.suffix(5) }

@MainActor public extension Stand {
  private func benutzer(_ roh: Any) throws -> [Benutzer] { guard let l = roh as? [Any] else { throw CloudFehler("Die Cloud antwortet nicht wie erwartet") }; return l.compactMap(Benutzer.init).sorted { deutsch($0.name, $1.name) } }
  func ladeBenutzer() async throws -> [Benutzer] { try benutzer(try await cloudAufruf(adresse, "benutzerListe", [token])) }
  /// passwort leer = unverändert
  func speichere(benutzer b: Benutzer, passwort: String) async throws -> [Benutzer] {
    let d: [String: Any] = ["login": b.login, "name": b.name.trimmingCharacters(in: .whitespaces), "rolle": b.rolle, "mitarbeiterId": b.mitarbeiterId, "aktiv": b.aktiv, "hauptadmin": b.hauptadmin, "passwort": passwort.isEmpty ? NSNull() : passwort]
    return try benutzer(try await cloudAufruf(adresse, "benutzerSpeichern", [token, b.id.isEmpty ? d : d.merging(["id": b.id]) { $1 }]))
  }
  func loesche(benutzer b: Benutzer) async throws -> [Benutzer] { try benutzer(try await cloudAufruf(adresse, "benutzerLoeschen", [token, b.id])) }
  func zugangText(_ name: String, _ login: String, _ passwort: String) -> String {
    var d = ["u": login, "p": passwort]; if adresse != standardCloud { d["c"] = adresse }
    let k = ((try? JSONSerialization.data(withJSONObject: d, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data()).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    return "Hallo \(name.split(separator: " ").first ?? ""), dein Zugang zur Ayse-CRM-App:\n\nDein persönlicher Anmeldelink (einmal antippen, dann bist du angemeldet):\n\(oeffentlicheAdresse)#anmelden=\(k)\n\nOder von Hand: \(oeffentlicheAdresse)\nBenutzername: \(login)\nPasswort: \(passwort)\n\n(iPhone: Link in Safari öffnen → Teilen → „Zum Home-Bildschirm“. Android: in Chrome öffnen → ⋮ → „Zum Startbildschirm“.)"
  }
  func zugangsKarten(_ l: [(name: String, login: String, passwort: String)]) -> String {
    let k = l.map { "<div class=\"k\"><b>\(esc($0.name))</b><br>Adresse: \(oeffentlicheAdresse)<br>Benutzername: <b>\(esc($0.login))</b><br>Passwort: <b>\(esc($0.passwort))</b></div>" }.joined()
    return "<!doctype html><html lang=\"de\"><head><meta charset=\"utf-8\"><title>Zugänge</title><style>body{font:11pt Arial,sans-serif;margin:0}.k{border:1px dashed #999;padding:8mm;margin:0 0 4mm;break-inside:avoid}</style></head><body>\(k)</body></html>"
  }
}
