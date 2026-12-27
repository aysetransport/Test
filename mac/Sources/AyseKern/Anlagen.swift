import Foundation
import ImageIO
import UniformTypeIdentifiers

// Anlagen (Fotos, PDFs) – die Datei liegt zuerst hier und wird nach dem Abgleich hochgeladen (docs/datenmodell.md).

private let maxAnlage = 25 * 1024 * 1024

/// Große Fotos auf höchstens 2560 Pixel verkleinern, wie die Web-App.
func verkleinertesBild(_ daten: Data) -> Data? {
  guard daten.count > 1_500_000, let q = CGImageSourceCreateWithData(daten as CFData, nil),
    let bild = CGImageSourceCreateThumbnailAtIndex(q, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 2560] as CFDictionary) else { return nil }
  let aus = NSMutableData()
  guard let z = CGImageDestinationCreateWithData(aus, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
  CGImageDestinationAddImage(z, bild, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
  return CGImageDestinationFinalize(z) && aus.length < daten.count ? aus as Data : nil
}

@MainActor public extension Stand {
  /// Anlagen eines Eintrags – das Feld heißt fallId, gilt aber für jede Art (Fall, Tour, Fahrzeug, Person …).
  func anlagen(_ id: String) -> [Datensatz] { mitFeld("anlagen", "fallId", id).sorted { ($0.text("hinzugefuegtAm"), $0.id) < ($1.text("hinzugefuegtAm"), $1.id) } }
  func anlageDatei(_ a: Datensatz) -> URL {
    ordner.appendingPathComponent("Anlagen").appendingPathComponent(a.id.filter { $0.isLetter || $0.isNumber || $0 == "-" }) // Kennung kommt aus der Cloud: kein Pfad
  }
  /// Dateien, die noch nicht in der Cloud sind.
  internal var anlagenOhneCloud: [Datensatz] { gepuffert("ohneCloud") { alle("anlagen").filter { !$0.wahr("vorhanden") && FileManager.default.fileExists(atPath: anlageDatei($0).path) } } }

  @discardableResult func legeAnlage(_ zu: String, name: String, daten: Data, vorspann: String = "") throws -> Datensatz {
    var daten = daten, name = name, typ = UTType(filenameExtension: (name as NSString).pathExtension)?.preferredMIMEType ?? "application/octet-stream"
    if ["image/jpeg", "image/png", "image/webp", "image/heic"].contains(typ), let klein = verkleinertesBild(daten) { daten = klein; name = (name as NSString).deletingPathExtension + ".jpg"; typ = "image/jpeg" }
    guard !daten.isEmpty else { throw CloudFehler("„\(name)“ ist leer") }
    guard daten.count <= maxAnlage else { throw CloudFehler("„\(name)“ ist größer als 25 MB") }
    let a = Datensatz(["id": .text(kennung()), "fallId": .text(zu), "anzeigename": .text(vorspann + name), "mimeType": .text(typ), "groesseBytes": .zahl(Double(daten.count)), "hinzugefuegtAm": .text(jetztIso()), "vorhanden": .bool(false)])
    try schreibe(daten, a) // erst die Datei, dann der Eintrag: scheitert das Speichern, bleibt kein Eintrag ohne Datei
    merke("anlagen", a); return a
  }
  private func schreibe(_ daten: Data, _ a: Datensatz) throws {
    let ziel = anlageDatei(a)
    try FileManager.default.createDirectory(at: ziel.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    try daten.write(to: ziel, options: .atomic)
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: ziel.path)
  }
  func loescheAnlage(_ a: Datensatz) { try? FileManager.default.removeItem(at: anlageDatei(a)); entferne("anlagen", a) }
  /// Inhalt der Anlage, bei Bedarf aus der Cloud.
  func ladeAnlage(_ a: Datensatz) async throws -> Data {
    if let d = try? Data(contentsOf: anlageDatei(a)) { return d }
    guard a.wahr("vorhanden") else { throw CloudFehler("Die Datei wurde auf einem anderen Gerät hinzugefügt und ist noch nicht in der Cloud") }
    guard let r = try await cloudAufruf(adresse, "anlageLaden", [token, a.id]) as? [String: Any], let b = r["base64"] as? String, let d = Data(base64Encoded: b) else { throw CloudFehler("Die Cloud antwortet nicht wie erwartet") }
    try schreibe(d, a); return d
  }
  /// Nach dem Abgleich: neue Dateien hochladen. Eine fehlerhafte Datei hält die anderen nicht auf.
  internal func ladeAnlagenHoch() async throws {
    var problem = ""
    for a in anlagenOhneCloud where !a.geaendert {
      guard !token.isEmpty, let d = try? Data(contentsOf: anlageDatei(a)) else { continue }
      do { _ = try await cloudAufruf(adresse, "anlageHochladen", [token, a.id, d.base64EncodedString()]) }
      catch let e as CloudFehler where !e.localizedDescription.contains("PIN") && !e.localizedDescription.contains("GESPERRT") { problem = "„\(a.text("anzeigename"))“ nicht hochgeladen: \(e.localizedDescription)"; continue }
      if var neu = satz("anlagen", a.id) { neu.felder["vorhanden"] = .bool(true); uebernimmStill("anlagen", neu) }
    }
    if !problem.isEmpty { throw CloudFehler(problem) }
  }
  internal func haengeAnlagenUm(von: String, nach: String) {
    // Die Cloud lässt den Besitzer einer Anlage nicht ändern: neu anlegen, alte löschen. Ohne lokale Datei bleibt sie beim alten Eintrag.
    for a in anlagen(von) { if let d = try? Data(contentsOf: anlageDatei(a)), (try? legeAnlage(nach, name: a.text("anzeigename"), daten: d)) != nil { loescheAnlage(a) } }
  }
}
