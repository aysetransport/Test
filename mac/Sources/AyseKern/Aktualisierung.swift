import Foundation

// Update-Hinweis: Der Workflow legt das neueste DMG als Release „mac-app“ ab, die App vergleicht nur die Nummer.
// shortcut: laden und in „Programme“ ziehen macht der Mensch; von selbst austauschen erst mit Apple-Entwicklerkonto (Signatur prüfbar)

/// Neueres DMG aus der Antwort von GitHub; nil, wenn die App aktuell ist oder nichts Passendes da liegt.
public func neuereApp(_ antwort: Data, installiert: String) -> (version: String, adresse: URL)? {
  let teile = (try? JSONSerialization.jsonObject(with: antwort) as? [String: Any])?["assets"] as? [[String: Any]] ?? []
  return teile.compactMap { a -> (version: String, adresse: URL)? in
    guard let v = treffer(a["name"] as? String ?? "", "^Ayse-CRM-(\\d+(?:\\.\\d+)*)\\.dmg$")?[1], let t = a["browser_download_url"] as? String, t.hasPrefix("https://github.com/aysetransport/schaden/releases/download/"), let u = URL(string: t) else { return nil }
    return (v, u)
  }.filter { $0.version.compare(installiert, options: .numeric) == .orderedDescending }.max { $0.version.compare($1.version, options: .numeric) == .orderedAscending }
}
/// @return nil auch, wenn noch nie eine Mac-Fassung veröffentlicht wurde
public func sucheNeuereApp(installiert: String) async throws -> (version: String, adresse: URL)? {
  var f = URLRequest(url: URL(string: "https://api.github.com/repos/aysetransport/schaden/releases/tags/mac-app")!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20); f.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
  let (d, r) = try await URLSession.shared.data(for: f), code = (r as? HTTPURLResponse)?.statusCode ?? 0
  if code == 404 { return nil }; guard code == 200 else { throw CloudFehler("GitHub antwortet gerade nicht (\(code))") }
  return neuereApp(d, installiert: installiert)
}
