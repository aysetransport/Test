import Foundation

// Beschreibt Formulare: Die Oberfläche baut daraus Eingabefelder, die Feldnamen sind die der Cloud (docs/datenmodell.md).

public enum Feldart: Sendable { case text, lang, datum, uhr, geld, zahl, ja(Bool), wahl([Option]) }
public struct Feld: Identifiable, Sendable {
  public let k: String, titel: String, art: Feldart, pflicht: Bool, hilfe: String
  public init(_ k: String, _ titel: String, _ art: Feldart = .text, pflicht: Bool = false, hilfe: String = "") { self.k = k; self.titel = titel; self.art = art; self.pflicht = pflicht; self.hilfe = hilfe }
  public var id: String { k }
}
public struct Abschnitt: Identifiable, Sendable {
  public let titel: String, felder: [Feld]
  public init(_ titel: String, _ felder: [Feld]) { self.titel = titel; self.felder = felder }
  public var id: String { titel }
}
/// Fertig beschrifteter Hinweis (rot = Problem, gelb = beachten).
public struct Hinweis: Identifiable, Equatable, Sendable {
  public let farbe: Farbe, text: String
  public init(_ farbe: Farbe, _ text: String) { self.farbe = farbe; self.text = text }
  public var id: String { text }
}
public struct Frist: Identifiable, Sendable {
  public let feld: String, titel: String, datum: String
  public var id: String { feld }
  public var tage: Int { tageBis(datum) }
  public var farbe: Farbe { tage < 0 ? .rot : tage <= fristVorlauf ? .gelb : .grau }
  public var text: String { tage < 0 ? "seit \(datumText(datum)) überfällig" : tage == 0 ? "heute fällig" : tage <= fristVorlauf ? "in \(tage) Tag\(tage == 1 ? "" : "en") (\(datumText(datum)))" : datumText(datum) }
}
/// So viele Tage vorher erscheint eine Frist.
public let fristVorlauf = 30

@MainActor public extension Stand {
  /// Nur im Formular geänderte Felder auf den aktuellen Stand legen – ein anderes Gerät kann inzwischen andere geändert haben.
  func speichereGeaendertes(_ tabelle: String, vorher: Datensatz, _ neu: Datensatz) -> Datensatz {
    guard var d = satz(tabelle, neu.id) else { return neu }
    for (k, w) in neu.felder where w != vorher.felder[k] { d.felder[k] = w }
    return d
  }
}
