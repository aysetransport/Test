import AyseKern
import SwiftUI

// Vorschüsse des Personals (wie web/vorschuss): liegen getrennt in der Cloud, nur der Hauptadmin sieht sie. Auf diesem Mac wird nichts davon gespeichert.

struct VorschuesseBogen: View {
  @State var l: [Datensatz]?
  @State private var fehler = ""
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let salden = Dictionary(grouping: l ?? [], by: { $0.text("mitarbeiterId") }).mapValues(vorschussSaldo), offen = salden.filter { $0.value != 0 }.sorted { $0.value > $1.value }
    Einblick(titel: "Vorschüsse", breite: 600) {
      if !fehler.isEmpty { Text(fehler).foregroundStyle(Farbe.rot.farbe); Button("Erneut versuchen") { Task { await lade() } } }
      else if l == nil { ProgressView("Lädt …") }
      else {
        Section {
          LabeledContent("Offen insgesamt") { Text(geld(salden.values.filter { $0 > 0 }.reduce(0, +))).font(.title2.weight(.semibold)).monospacedDigit() }
          HStack { Button("Vorschuss …") { buche("", "VORSCHUSS") }; Button("Rückzahlung …") { buche("", "RUECKZAHLUNG") } }
        }
        Section("Offen") {
          if offen.isEmpty { Text("Keine offenen Vorschüsse").foregroundStyle(.secondary) }
          ForEach(offen, id: \.key) { id, s in LabeledContent(stand.maName(id)) { Text(geld(s)).monospacedDigit().foregroundStyle(s < 0 ? Farbe.rot.farbe : .primary) } }
        }
        Section("Buchungen") {
          if l?.isEmpty == true { Text("Noch keine Buchungen").foregroundStyle(.secondary) }
          ForEach((l ?? []).sorted { ($0.text("datum"), $0.text("geaendertAm")) > ($1.text("datum"), $1.text("geaendertAm")) }) { d in
            Button { bearbeite(d) } label: { Zeile(titel: stand.maName(d.text("mitarbeiterId")), rechts: (d.art == "RUECKZAHLUNG" ? "− " : "") + geld(d.cent("betragCent")), unten: zeile([vorschussArten.text(d.art), datumText(d.text("datum")), vorschussWege.text(d.text("weg")), d.text("notiz")])) }.buttonStyle(.plain)
          }
        }
      }
    }.task { if l == nil { await lade() } }
  }
  private func lade() async { fehler = ""; do { l = try await stand.vorschuesse() } catch { fehler = error.localizedDescription } }
  private func buche(_ ma: String, _ art: String) { bearbeite(Datensatz(["id": .text(kennung()), "mitarbeiterId": .text(ma), "art": .text(art), "weg": .text("BAR"), "datum": .text(heute())])) }
  private func bearbeite(_ d: Datensatz) { let neu = !(l ?? []).contains { $0.id == d.id }, alle = l; ansicht.oeffneBogen { VorschussBogen(d: d, neu: neu, l: alle) } }
}
struct VorschussBogen: View {
  @State var d: Datensatz
  let neu: Bool, l: [Datensatz]?
  @State private var striche: [[CGPoint]] = []
  @State private var laeuft = false
  @State private var fehler = ""
  @State private var loeschen = false
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    VStack(spacing: 0) {
      Bogen(titel: neu ? "Neue Buchung" : "Buchung", knopf: laeuft ? "Sichert …" : "Sichern", gesperrt: laeuft || d.text("mitarbeiterId").isEmpty || d.text("datum").isEmpty || d.cent("betragCent") <= 0, breite: 560, ok: { sichere(unterschrieben) }) {
        if !fehler.isEmpty { Text(fehler).foregroundStyle(Farbe.rot.farbe) }
        FeldEingabe(feld: Feld("art", "Art", .wahl(vorschussArten)), d: $d); FeldEingabe(feld: Feld("betragCent", "Betrag", .geld), d: $d)
        Picker("Mitarbeiter", selection: Binding(get: { d.text("mitarbeiterId") }, set: { d.setze("mitarbeiterId", $0) })) { Text("Bitte wählen").tag(""); ForEach(stand.alle("mitarbeiter").filter { m in stand.aktivesPersonal.contains { $0.id == m.id } || m.id == d.text("mitarbeiterId") }.sorted { deutsch($0.text("name"), $1.text("name")) }) { Text($0.text("name")).tag($0.id) } }
        FeldEingabe(feld: Feld("datum", "Datum", .datum), d: $d); FeldEingabe(feld: Feld("weg", "Weg", .wahl(vorschussWege)), d: $d); FeldEingabe(feld: Feld("notiz", "Notiz", .lang), d: $d)
        Section("Unterschrift (Quittung)") {
          if d.text("unterschrift").isEmpty { UnterschriftFeld(striche: $striche) } else { Label("Unterschrift liegt vor", systemImage: "checkmark") }
          if !striche.isEmpty || !d.text("unterschrift").isEmpty { Button("Unterschrift löschen") { striche = []; d.setze("unterschrift", "") } }
        }
        HStack { DruckMenue(titel: "Quittung", name: "Quittung_\(d.text("datum"))") { stand.vorschussQuittung(unterschrieben) }.fixedSize().disabled(d.cent("betragCent") <= 0); if !neu { Button("Buchung löschen …", role: .destructive) { loeschen = true } } }
      }
    }.frame(maxHeight: 720)
    .confirmationDialog("Diese Buchung löschen?", isPresented: $loeschen) { Button("Löschen", role: .destructive) { var x = d; x.felder["geloescht"] = .bool(true); sichere(x) } }
  }
  private var unterschrieben: Datensatz { var x = d; if let b = UnterschriftFeld.bild(striche) { x.setze("unterschrift", "data:image/png;base64," + b.base64EncodedString()) }; return x }
  /// Erst nach der Antwort der Cloud schließen: Geht etwas schief, bleibt die Eingabe stehen.
  private func sichere(_ x: Datensatz) { laeuft = true; fehler = ""; Task { do { let l = try await stand.speichereVorschuss(x); ansicht.oeffneBogen { VorschuesseBogen(l: l) } } catch { fehler = error.localizedDescription }; laeuft = false } }
}
