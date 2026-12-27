import AppKit
import AyseKern
import SwiftUI

// Textfeld mit Formatierung für Mails und Signaturen. Nur wenn wirklich formatiert wurde, geht die Mail zusätzlich als HTML hinaus.

@MainActor @Observable final class Schreibfeld {
  @ObservationIgnored fileprivate(set) weak var feld: NSTextView?
  /// Formatierter Anfangstext aus einem eigenen Entwurf oder einer eigenen Signatur
  @ObservationIgnored fileprivate let anfang: String
  static let schrift = NSFont.systemFont(ofSize: 13)
  init(html: String = "") { anfang = html }

  var html: String { feld.map { Self.html($0.attributedString()) } ?? anfang }
  /// "" ohne Formatierung. Die Grundfarbe bleibt weg, sonst käme Text aus dem dunklen Modus weiß an.
  static func html(_ s: NSAttributedString) -> String {
    let a = NSMutableAttributedString(attributedString: s), alles = NSRange(location: 0, length: a.length); var anders = false
    a.enumerateAttributes(in: alles) { w, r, _ in
      if let f = w[.font] as? NSFont, f.pointSize != schrift.pointSize || !f.fontDescriptor.symbolicTraits.isDisjoint(with: [.bold, .italic]) { anders = true }
      if w[.link] != nil || (w[.underlineStyle] as? Int ?? 0) != 0 || (w[.strikethroughStyle] as? Int ?? 0) != 0 { anders = true }
      if let c = w[.foregroundColor] as? NSColor { if c == .textColor || c == .labelColor { a.removeAttribute(.foregroundColor, range: r) } else if w[.link] == nil { anders = true } }
      a.removeAttribute(.backgroundColor, range: r)
    }
    guard anders, let d = try? a.data(from: alles, documentAttributes: [.documentType: NSAttributedString.DocumentType.html, .characterEncoding: String.Encoding.utf8.rawValue]) else { return "" }
    return String(decoding: d, as: UTF8.self).replacingOccurrences(of: "\\.AppleSystemUIFont|\\.SFNS[\\w-]*", with: "Helvetica Neue", options: .regularExpression)
  }
  /// Nur für HTML, das diese App selbst geschrieben hat.
  static func text(_ html: String) -> NSAttributedString? {
    guard !html.isEmpty, let a = try? NSMutableAttributedString(data: Data(html.utf8), options: [.documentType: NSAttributedString.DocumentType.html, .characterEncoding: String.Encoding.utf8.rawValue], documentAttributes: nil) else { return nil }
    let alles = NSRange(location: 0, length: a.length)
    a.enumerateAttributes(in: alles) { w, r, _ in
      if let f = w[.font] as? NSFont { let t = f.fontDescriptor.symbolicTraits.intersection([.bold, .italic]); a.addAttribute(.font, value: NSFont(descriptor: schrift.fontDescriptor.withSymbolicTraits(t), size: f.pointSize) ?? schrift, range: r) }
      if w[.link] == nil, (w[.foregroundColor] as? NSColor)?.usingColorSpace(.sRGB).map({ $0.redComponent + $0.greenComponent + $0.blueComponent < 0.05 }) ?? true { a.addAttribute(.foregroundColor, value: NSColor.textColor, range: r) }
    }
    if a.string.hasSuffix("\n") { a.deleteCharacters(in: NSRange(location: a.length - 1, length: 1)) }
    return a
  }
  static var grund: [NSAttributedString.Key: Any] { [.font: schrift, .foregroundColor: NSColor.textColor] }

  private func aendere(_ r: NSRange, _ was: (NSTextStorage) -> Void) {
    guard let feld, let s = feld.textStorage, feld.shouldChangeText(in: r, replacementString: nil) else { return }
    s.beginEditing(); was(s); s.endEditing(); feld.didChangeText()
  }
  /// Auswahl ändern oder, ohne Auswahl, was als Nächstes getippt wird.
  private func setze(_ wie: ([NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any]) {
    guard let feld else { return }; let r = feld.selectedRange(); feld.window?.makeFirstResponder(feld)
    if r.length == 0 { feld.typingAttributes = wie(feld.typingAttributes); return }
    aendere(r) { s in s.enumerateAttributes(in: r) { w, teil, _ in s.setAttributes(wie(w), range: teil) } }
  }
  private var hier: [NSAttributedString.Key: Any] { guard let feld else { return [:] }; let r = feld.selectedRange(); return r.length == 0 ? feld.typingAttributes : feld.attributedString().attributes(at: r.location, effectiveRange: nil) }
  func schalte(_ t: NSFontTraitMask) {
    let m = NSFontManager.shared, an = (hier[.font] as? NSFont).map { !m.traits(of: $0).contains(t) } ?? true
    setze { var w = $0; let f = w[.font] as? NSFont ?? Self.schrift; w[.font] = an ? m.convert(f, toHaveTrait: t) : m.convert(f, toNotHaveTrait: t); return w }
  }
  func unterstreiche() { let an = (hier[.underlineStyle] as? Int ?? 0) == 0; setze { var w = $0; w[.underlineStyle] = an ? 1 : nil; return w } }
  func groesse(_ g: Double) { setze { var w = $0; w[.font] = NSFontManager.shared.convert(w[.font] as? NSFont ?? Self.schrift, toSize: g); return w } }
  func farbe(_ c: NSColor) { setze { var w = $0; w[.foregroundColor] = c; return w } }
  /// Aufzählung mit Punkten als Text – so sieht sie auch in Mails ohne Formatierung richtig aus.
  func liste() {
    guard let feld else { return }; let r = (feld.string as NSString).paragraphRange(for: feld.selectedRange())
    let neu = (feld.string as NSString).substring(with: r), z = neu.components(separatedBy: "\n").enumerated().map { i, t in t.isEmpty && i > 0 ? t : t.hasPrefix("• ") ? String(t.dropFirst(2)) : "• " + t }.joined(separator: "\n")
    feld.window?.makeFirstResponder(feld); feld.insertText(z, replacementRange: r)
  }
  func verlinke(_ adresse: String) {
    let t = adresse.trimmingCharacters(in: .whitespaces), voll = t.contains("@") && !t.contains(":") ? "mailto:" + t : t.contains(":") ? t : "https://" + t
    guard let feld, let u = URL(string: voll), ["http", "https", "mailto"].contains(u.scheme?.lowercased() ?? "") else { return }
    if feld.selectedRange().length == 0 { let r = NSRange(location: feld.selectedRange().location, length: 0); feld.insertText(t, replacementRange: r); feld.setSelectedRange(NSRange(location: r.location, length: (t as NSString).length)) }
    setze { var w = $0; w[.link] = u; return w }; feld.setSelectedRange(NSRange(location: NSMaxRange(feld.selectedRange()), length: 0)); feld.typingAttributes = Self.grund
  }
  /// Eine Stelle austauschen, z. B. die Signatur; ohne Fundstelle kommt der neue Text an den Cursor.
  func ersetze(_ alt: String, durch neu: NSAttributedString) {
    guard let feld else { return }; let r = alt.isEmpty ? NSRange(location: NSNotFound, length: 0) : (feld.string as NSString).range(of: alt), wo = r.location == NSNotFound ? feld.selectedRange() : r
    feld.insertText(neu, replacementRange: wo)
  }
}

struct Schreibflaeche: NSViewRepresentable {
  @Binding var text: String
  let feld: Schreibfeld
  final class Helfer: NSObject, NSTextViewDelegate {
    var text: Binding<String>; init(_ t: Binding<String>) { text = t }
    func textDidChange(_ n: Notification) { if let v = n.object as? NSTextView { text.wrappedValue = v.string } }
  }
  func makeCoordinator() -> Helfer { Helfer($text) }
  func makeNSView(context c: Context) -> NSScrollView {
    let s = NSTextView.scrollableTextView(), v = s.documentView as! NSTextView
    v.isRichText = true; v.importsGraphics = false; v.allowsUndo = true; v.usesAdaptiveColorMappingForDarkAppearance = true; v.isContinuousSpellCheckingEnabled = true; v.isAutomaticLinkDetectionEnabled = false; v.textContainerInset = NSSize(width: 4, height: 6)
    v.typingAttributes = Schreibfeld.grund; v.setAccessibilityLabel("Text der Nachricht")
    if let a = Schreibfeld.text(feld.anfang), a.string == text { v.textStorage?.setAttributedString(a) } else { v.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: Schreibfeld.grund)) }
    v.delegate = c.coordinator; feld.feld = v; return s
  }
  /// Änderungen von außen (Vorlage eingefügt) ersetzen nur den geänderten Teil; die übrige Formatierung bleibt.
  func updateNSView(_ s: NSScrollView, context c: Context) {
    c.coordinator.text = $text; guard let v = s.documentView as? NSTextView, v.string != text else { return }
    let alt = Array(v.string.utf16), neu = Array(text.utf16); var a = 0, e = 0
    while a < min(alt.count, neu.count), alt[a] == neu[a] { a += 1 }
    while e < min(alt.count, neu.count) - a, alt[alt.count - 1 - e] == neu[neu.count - 1 - e] { e += 1 }
    v.textStorage?.replaceCharacters(in: NSRange(location: a, length: alt.count - a - e), with: NSAttributedString(string: String(decoding: neu[a..<(neu.count - e)], as: UTF16.self), attributes: Schreibfeld.grund))
  }
}
struct Formatleiste: View {
  let feld: Schreibfeld
  @State private var link = false
  @State private var adresse = ""
  var body: some View {
    HStack(spacing: 6) {
      Button("Fett", systemImage: "bold") { feld.schalte(.boldFontMask) }.keyboardShortcut("b").help("Fett (⌘B)")
      Button("Kursiv", systemImage: "italic") { feld.schalte(.italicFontMask) }.keyboardShortcut("i").help("Kursiv (⌘I)")
      Button("Unterstrichen", systemImage: "underline") { feld.unterstreiche() }.keyboardShortcut("u").help("Unterstrichen (⌘U)")
      Button("Aufzählung", systemImage: "list.bullet") { feld.liste() }.help("Aufzählung")
      Button("Link", systemImage: "link") { adresse = ""; link = true }.help("Link einfügen").popover(isPresented: $link) { HStack { TextField("https://", text: $adresse).frame(width: 260).onSubmit(setzeLink); Button("Einfügen", action: setzeLink) }.textFieldStyle(.roundedBorder).padding(12) }
      Menu { Button("Klein") { feld.groesse(11) }; Button("Normal") { feld.groesse(13) }; Button("Groß") { feld.groesse(18) } } label: { Label("Schriftgröße", systemImage: "textformat.size") }.fixedSize().help("Schriftgröße")
      Menu { Button("Schwarz") { feld.farbe(.textColor) }; Button("Blau") { feld.farbe(NSColor(srgbRed: 0.06, green: 0.42, blue: 0.74, alpha: 1)) }; Button("Grau") { feld.farbe(NSColor(srgbRed: 0.38, green: 0.38, blue: 0.38, alpha: 1)) }; Button("Rot") { feld.farbe(NSColor(srgbRed: 0.77, green: 0.17, blue: 0.11, alpha: 1)) } } label: { Label("Schriftfarbe", systemImage: "paintpalette") }.fixedSize().help("Schriftfarbe")
    }.labelStyle(.iconOnly).controlSize(.small)
  }
  private func setzeLink() { link = false; feld.verlinke(adresse) }
}
