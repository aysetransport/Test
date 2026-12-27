import SwiftUI

// Sprache der Oberfläche. Feste Texte übersetzt SwiftUI selbst aus <Sprache>.lproj (bauen.sh erzeugt sie aus web/sprachen.json);
// Texte aus Variablen gehen durch ui(). Alles, was nach außen geht (Mails, Belege, Briefe), bleibt deutsch, ebenso Texte ohne Übersetzung.

let sprachen: [(k: String, name: String)] = [("de", "Deutsch"), ("tr", "Türkçe"), ("ar", "العربية"), ("fa", "فارسی / دری"), ("ru", "Русский"), ("uk", "Українська"), ("pl", "Polski"), ("ro", "Română"), ("bg", "Български"), ("sq", "Shqip"), ("bs", "Bosanski / Hrvatski / Srpski"), ("en", "English"), ("ku", "Kurdî (Kurmancî)")]
func aktuelleSprache() -> String { let s = UserDefaults.standard.string(forKey: "sprache") ?? "de"; return sprachen.contains { $0.k == s } ? s : "de" }
@MainActor private var buch: (k: String, b: Bundle?) = ("de", nil)
@MainActor func ui(_ t: String) -> String {
  let s = aktuelleSprache(); if s == "de" || t.isEmpty { return t }
  if buch.k != s { buch = (s, Bundle.main.path(forResource: s, ofType: "lproj").flatMap(Bundle.init(path:))) }
  return buch.b?.localizedString(forKey: t, value: t, table: nil) ?? t
}
struct InSprache: ViewModifier {
  @AppStorage("sprache") private var sprache = "de"
  func body(content: Content) -> some View {
    let s = aktuelleSprache(), rechts = ["ar", "fa"].contains(s)
    content.environment(\.locale, Locale(identifier: s == "de" ? "de_DE" : rechts ? s + "@numbers=latn" : s)).environment(\.layoutDirection, rechts ? .rightToLeft : .leftToRight)
      .onChange(of: sprache) { UserDefaults.standard.set([aktuelleSprache()], forKey: "AppleLanguages") }
  }
}
struct SprachWahl: View {
  @AppStorage("sprache") private var sprache = "de"
  var body: some View { Picker("Sprache", selection: $sprache) { ForEach(sprachen, id: \.k) { Text(verbatim: $0.name).tag($0.k) } } }
}
