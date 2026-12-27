import AppKit
import WebKit

/// Setzt die Druckfassung eines Belegs auf A4-Seiten: als PDF-Datei oder über den Druckdialog.
@MainActor final class Drucker: NSObject, WKNavigationDelegate {
  private static var laufend: Set<Drucker> = [] // hält den Auftrag am Leben, bis er fertig ist
  private let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 595, height: 842))
  private let fenster = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 595, height: 842), styleMask: .borderless, backing: .buffered, defer: false)
  private var geladen: CheckedContinuation<Void, Error>?, fertig: CheckedContinuation<Bool, Never>?

  static func pdf(_ html: String, nach ziel: URL) async throws {
    guard try await Drucker().drucke(html, nach: ziel), FileManager.default.fileExists(atPath: ziel.path) else { throw CocoaError(.fileWriteUnknown) }
  }
  static func drucken(_ html: String) { Task { _ = try? await Drucker().drucke(html, nach: nil) } }

  private func drucke(_ html: String, nach ziel: URL?) async throws -> Bool {
    Self.laufend.insert(self); defer { Self.laufend.remove(self) }
    fenster.isReleasedWhenClosed = false; fenster.contentView = web; web.navigationDelegate = self
    // 10 mm oben und unten auf jeder Seite, die Abstände der Vorlage rücken entsprechend. Neueres WebKit nimmt die Ränder aus @page
    // (und übergeht die des Druckauftrags), älteres nur die des Druckauftrags – deshalb stehen sie an beiden Stellen.
    // zoom: WebKit druckt CSS-Pixel mit 0,8 statt 0,75 pt; so stimmen die mm der Vorlage (scalingFactor zerschneidet Zeilen am Seitenwechsel).
    let css = "<style>body{zoom:.9375}@page{margin:10mm 0}@page:first{margin-top:10mm}.seite{padding-top:10mm;min-height:232mm}.kopf{top:2mm}.info{top:40mm}</style></head>"
    try await withCheckedThrowingContinuation { geladen = $0; web.loadHTMLString(html.replacingOccurrences(of: "</head>", with: css), baseURL: nil) }
    let info = NSPrintInfo(dictionary: [:])
    info.paperSize = NSSize(width: 595.28, height: 841.89)
    info.topMargin = 28.35; info.bottomMargin = 28.35; info.leftMargin = 0; info.rightMargin = 0
    info.isHorizontallyCentered = false; info.isVerticallyCentered = false
    if let ziel { info.jobDisposition = .save; info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = ziel }
    let auftrag = web.printOperation(with: info)
    auftrag.showsPrintPanel = ziel == nil; auftrag.showsProgressPanel = ziel == nil
    auftrag.view?.frame = web.bounds // ohne Größe druckt WebKit leere Seiten
    return await withCheckedContinuation {
      fertig = $0
      auftrag.runModal(for: ziel == nil ? NSApp.mainWindow ?? fenster : fenster, delegate: self, didRun: #selector(gedruckt(_:erfolg:kontext:)), contextInfo: nil)
    }
  }
  @objc private func gedruckt(_ o: NSPrintOperation, erfolg: Bool, kontext: UnsafeMutableRawPointer?) { fertig?.resume(returning: erfolg); fertig = nil }

  func webView(_ w: WKWebView, didFinish n: WKNavigation!) { geladen?.resume(); geladen = nil }
  func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { geladen?.resume(throwing: e); geladen = nil }
  func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { geladen?.resume(throwing: e); geladen = nil }
}
