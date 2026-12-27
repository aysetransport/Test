import Foundation

/// Ein JSON-Wert. Datensätze bleiben ungetypt, damit Felder, die diese App nicht kennt, beim Abgleich nie verloren gehen.
public enum Wert: Equatable, Sendable {
  case null, bool(Bool), zahl(Double), text(String), liste([Wert]), objekt([String: Wert])

  public init(_ any: Any) {
    switch any {
    case let n as NSNumber: self = CFGetTypeID(n) == CFBooleanGetTypeID() ? .bool(n.boolValue) : .zahl(n.doubleValue)
    case let s as String: self = .text(s)
    case let l as [Any]: self = .liste(l.map(Wert.init))
    case let o as [String: Any]: self = .objekt(o.mapValues(Wert.init))
    default: self = .null
    }
  }

  public var any: Any {
    switch self {
    case .null: return NSNull()
    case .bool(let b): return b
    case .zahl(let z): return Int(exactly: z).map { $0 as Any } ?? z
    case .text(let s): return s
    case .liste(let l): return l.map(\.any)
    case .objekt(let o): return o.mapValues(\.any)
    }
  }
}

/// Ein Datensatz einer Tabelle (siehe docs/datenmodell.md) samt lokaler Merker für den Abgleich.
public struct Datensatz: Equatable, Identifiable, Sendable {
  public var felder: [String: Wert]
  /// Lokal geändert, noch nicht in der Cloud.
  public var geaendert = false
  /// Zählt lokale Änderungen – so fällt auf, wenn während eines Abgleichs weitergetippt wurde.
  public var zaehler = 0

  public init(_ felder: [String: Wert]) { self.felder = felder }

  public var id: String { text("id") }
  public var geloescht: Bool { wahr("geloescht") }
  public func text(_ k: String) -> String { if case .text(let s)? = felder[k] { return s }; return "" }
  public func zahl(_ k: String) -> Double? { if case .zahl(let z)? = felder[k] { return z }; return nil }
  public func cent(_ k: String) -> Int { Int(zahl(k) ?? 0) }
  public func wahr(_ k: String) -> Bool { felder[k] == .bool(true) }

  public mutating func setze(_ k: String, _ v: String) { felder[k] = .text(v) }
  public mutating func setze(_ k: String, _ v: Int) { felder[k] = .zahl(Double(v)) }
  /// Datumsfeld: leer = null (so erwartet es die Cloud).
  public mutating func setzeDatum(_ k: String, _ v: String) { felder[k] = v.isEmpty ? .null : .text(v) }
}
