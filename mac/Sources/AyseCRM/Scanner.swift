import AyseKern
import Quartz
import SwiftUI

/// Mit einem Scanner am Mac oder im Netz scannen (Bedienfeld von macOS). Die Dateien liegen danach in einem eigenen Ordner für Zwischendateien.
struct ScannerBogen: View {
  let fertig: ([URL]) -> Void
  @State private var l: [URL] = []
  @State private var fehler = ""
  @Environment(\.dismiss) private var zu
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Scannen").font(.headline)
      ScannerFeld(neu: { l.append($0) }, fehler: { fehler = $0 }).frame(height: 470)
      if !fehler.isEmpty { Text(fehler).foregroundStyle(Farbe.rot.farbe) }
      HStack { Text(l.isEmpty ? "Links den Scanner wählen, dann scannen." : "\(l.count) gescannt").foregroundStyle(.secondary); Spacer(); Button("Abbrechen", role: .cancel) { zu() }.keyboardShortcut(.cancelAction); Button("Übernehmen") { zu(); fertig(l) }.keyboardShortcut(.defaultAction).disabled(l.isEmpty) }
    }.padding(20).frame(width: 820)
  }
}
/// Es gibt nur ein Feld, und es bleibt bis zum Beenden: ImageKit meldet gefundene Geräte auch nach dem Schließen noch und stürzt ab, wenn Feld oder Empfänger dann weg sind.
private struct ScannerFeld: NSViewRepresentable {
  private static let helfer = Helfer()
  private static let feld = baue(helfer)
  let neu: (URL) -> Void, fehler: (String) -> Void
  final class Helfer: NSObject, IKDeviceBrowserViewDelegate, IKScannerDeviceViewDelegate {
    var neu: (URL) -> Void = { _ in }, fehler: (String) -> Void = { _ in }; weak var feld: IKScannerDeviceView?
    func deviceBrowserView(_ b: IKDeviceBrowserView!, selectionDidChange g: ICDevice!) { feld?.scannerDevice = g as? ICScannerDevice }
    func deviceBrowserView(_ b: IKDeviceBrowserView!, didEncounterError e: Error!) { melde(e) }
    func scannerDeviceView(_ v: IKScannerDeviceView!, didScanTo u: URL!, error e: Error!) { if let u { DispatchQueue.main.async { self.neu(u) } } else { melde(e) } }
    func scannerDeviceView(_ v: IKScannerDeviceView!, didEncounterError e: Error!) { melde(e) }
    private func melde(_ e: Error?) { if let e { DispatchQueue.main.async { self.fehler(e.localizedDescription) } } }
  }
  private static func baue(_ helfer: Helfer) -> NSSplitView {
    let s = NSSplitView(frame: NSRect(x: 0, y: 0, width: 780, height: 470)); s.isVertical = true; s.dividerStyle = .thin
    let b = IKDeviceBrowserView(frame: NSRect(x: 0, y: 0, width: 180, height: 470)); b.displaysLocalScanners = true; b.displaysNetworkScanners = true; b.displaysLocalCameras = false; b.displaysNetworkCameras = false; b.delegate = helfer
    let v = IKScannerDeviceView(frame: NSRect(x: 0, y: 0, width: 600, height: 470)); v.delegate = helfer; v.mode = .simple; v.hasDisplayModeSimple = true; v.hasDisplayModeAdvanced = true; v.transferMode = .fileBased; v.displaysDownloadsDirectoryControl = false; v.displaysPostProcessApplicationControl = false; v.documentName = "Scan"
    let o = FileManager.default.temporaryDirectory.appendingPathComponent("AyseCRM-" + UUID().uuidString); try? FileManager.default.createDirectory(at: o, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]); v.downloadsDirectory = o
    helfer.feld = v; s.addArrangedSubview(b); s.addArrangedSubview(v); let w = b.widthAnchor.constraint(equalToConstant: 190); w.priority = .defaultHigh; w.isActive = true; return s
  }
  func makeNSView(context c: Context) -> NSSplitView { Self.feld }
  func updateNSView(_ s: NSSplitView, context c: Context) { (Self.helfer.neu, Self.helfer.fehler) = (neu, fehler) }
}
