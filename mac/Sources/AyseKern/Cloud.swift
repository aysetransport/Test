import Foundation

public struct CloudFehler: LocalizedError {
  public let errorDescription: String?
  public init(_ text: String) { errorDescription = text }
}

/// Aufruf des Cloud-Skripts: POST {fn, args} → {ok} oder {error} (siehe docs/cloud.md).
public func cloudAufruf(_ adresse: String, _ fn: String, _ args: [Any]) async throws -> Any {
  // Nur das Google-Skript bzw. der Testserver auf diesem Rechner – sonst gingen Anmeldung und Daten an fremde Adressen.
  guard adresse.range(of: #"^(https://script\.google\.com/macros/s/[\w-]+/exec|http://127\.0\.0\.1:\d+/exec)$"#, options: .regularExpression) != nil, let url = URL(string: adresse)
  else { throw CloudFehler("Die Cloud-Adresse ist ungültig (Einstellungen → Cloud)") }
  var anfrage = URLRequest(url: url, timeoutInterval: 120) // ein erster Abgleich dauert bei Google auch mal länger
  anfrage.httpMethod = "POST"
  anfrage.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
  anfrage.httpBody = try JSONSerialization.data(withJSONObject: ["fn": fn, "args": args])
  let (daten, _) = try await URLSession.shared.data(for: anfrage)
  guard let antwort = try? JSONSerialization.jsonObject(with: daten) as? [String: Any] else { throw CloudFehler("Die Cloud antwortet nicht wie erwartet – bitte später erneut versuchen") }
  if let fehler = antwort["error"] as? String { throw CloudFehler(fehler) }
  return antwort["ok"] ?? NSNull()
}
