import AyseKern
import SwiftUI

// Rechtsklick-Menüs, Reihenfolge wie in der Windows-App

let ordnerBilder = ["INBOX": "tray", "SENT": "paperplane", "DRAFTS": "pencil", "TRASH": "trash", "JUNK": "xmark.bin", "ARCHIVE": "archivebox"]

extension Ansicht {
  /// Leere Mail mit Signatur; ohne eingerichtetes Postfach öffnet sich das Mailprogramm.
  func schreibe(_ postfach: Postfach, an: String = "", konto: String? = nil, zu: Zuordnung = Zuordnung()) {
    guard let k = konto ?? postfach.konten.first?.art else { var u = URLComponents(); u.scheme = "mailto"; u.path = an; if let u = u.url { NSWorkspace.shared.open(u) }; return }
    var e = MailEntwurf(); e.an = an; e.text = "\n\n" + postfach.signatur(k); let neu = e; oeffneBogen { MailBogen(e: neu, konto: k, zu: zu) }
  }
  func antworte(_ m: Mail, _ postfach: Postfach, alle: Bool = false) { oeffneBogen { MailBogen(e: postfach.antwort(auf: m, alle: alle), konto: m.konto, zu: postfach.zuordnung(m)) } }
  func leiteWeiter(_ m: Mail, _ postfach: Postfach) { let e = postfach.weiterleitung(m); oeffneBogen { MailBogen(e: e, konto: m.konto) } }
}
struct WiedervorlageMenue: View {
  let f: Datensatz
  @Environment(Stand.self) private var stand
  var body: some View { Menu("Wiedervorlage") { ForEach([("Morgen", 1), ("In einer Woche", 7), ("In zwei Wochen", 14), ("In einem Monat", 30)], id: \.1) { t, n in Button(t) { stand.merke("aufgaben", Datensatz(["id": .text(kennung()), "firmaId": .text(f.id), "faelligAm": .text(plusTage(heute(), n)), "text": .text("Nachfassen"), "kontakt": .text(""), "erledigt": .bool(false)])) } } } }
}
struct FirmaKontext: View {
  let f: Datensatz
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(Postfach.self) private var postfach
  var body: some View {
    let k = stand.rechnungsKontakt(f.id), tel = [f.text("telefon"), k?.text("telefon") ?? ""].first { !$0.isEmpty } ?? "", mail = [f.text("email"), k?.text("email") ?? ""].first { !$0.isEmpty } ?? ""
    Button("Öffnen") { ansicht.zeige(.firmen, f.id) }
    Divider()
    Button("E-Mail schreiben …") { ansicht.schreibe(postfach, an: mail, zu: Zuordnung(firmaId: f.id)) }.disabled(mail.isEmpty)
    Button("Anrufen") { rufeAn(tel) }.disabled(tel.isEmpty)
    Button("Anruf festhalten …") { ansicht.oeffneBogen { AnrufBogen(f: f) } }
    WiedervorlageMenue(f: f)
    Button("Rechnung aus Touren …") { ansicht.oeffneBogen { AusTouren(firma: f.id) } }
    Divider()
    Button("Namen kopieren") { ansicht.kopiere(f.text("name")) }
  }
}
struct FallKontext: View {
  let f: Datensatz
  @Environment(Ansicht.self) private var ansicht
  @Environment(Postfach.self) private var postfach
  var body: some View {
    let mail = [f.text("kundeEmail"), f.text("auftraggeberEmail")].first { !$0.isEmpty } ?? ""
    Button("Öffnen") { ansicht.zeige(.faelle, f.id) }
    Divider()
    Button("E-Mail schreiben …") { ansicht.schreibe(postfach, an: mail, zu: Zuordnung(fallId: f.id)) }.disabled(mail.isEmpty)
    Divider()
    Button("Fallnummer kopieren") { ansicht.kopiere(f.text("fallnummer")) }
  }
}
struct BelegKontext: View {
  let b: Datensatz
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    Button("Öffnen") { ansicht.auswahl = b.id }
    if stand.istOffen(b) { Button("Zahlung erfassen …") { ansicht.blatt = .zahlung(b.id) } }
    if !b.wahr("extern") { Button("Drucken …") { Drucker.drucken(stand.belegHtml(b)) } }
    Button("Zur Firma") { ansicht.zeige(.firmen, b.text("firmaId")) }.disabled(stand.firma(b.text("firmaId")) == nil)
    Divider()
    Button("Nummer kopieren") { ansicht.kopiere(b.nummer) }
  }
}
struct MailKontext: View {
  let m: Mail
  @Environment(Ansicht.self) private var ansicht
  @Environment(Postfach.self) private var postfach
  var body: some View {
    Button("Öffnen") { ansicht.satz = m.id }
    Button("Antworten …") { ansicht.antworte(m, postfach) }
    Button("Allen antworten …") { ansicht.antworte(m, postfach, alle: true) }
    Button("Weiterleiten …") { ansicht.leiteWeiter(m, postfach) }
    Divider()
    MailEinordnen(m: m)
    Divider()
    Menu("Verschieben") { ForEach(postfach.ordner(m.konto).filter { $0.pfad != m.ordner }) { o in Button(o.titel) { nach(o.pfad) } } }
    if let p = postfach.spezial(m.konto, "ARCHIVE"), p != m.ordner { Button("Archivieren") { nach(p) } }
    if let p = postfach.spezial(m.konto, "JUNK"), p != m.ordner { Button("Spam") { nach(p) } }
    Button("In den Papierkorb", role: .destructive) { weg { await postfach.loesche(m) } }
    Divider()
    Button("Zuordnen …") { ansicht.oeffneBogen { Zuordnen(m: m) } }
    Button("Regel erstellen …") { var r = MailRegel(); r.von = m.von; let neu = r; ansicht.oeffneBogen { RegelBogen(r: neu) } }
  }
  private func nach(_ p: String) { weg { await postfach.verschiebe(m, nach: p) } }
  private func weg(_ los: @escaping () async -> Void) { Task { await los(); if ansicht.satz == m.id, postfach.mail(m.id) == nil { ansicht.satz = nil } } }
}
/// Lesestand, Markierung, Kategorie, Anheften, Zurückstellen: im Rechtsklick-Menü und unter „Mehr“
struct MailEinordnen: View {
  let m: Mail
  @Environment(Ansicht.self) private var ansicht
  @Environment(Postfach.self) private var postfach
  var body: some View {
      Button(m.markiert ? "Markierung entfernen" : "Markieren") { Task { await postfach.setze(m, markiert: !m.markiert) } }; Button(m.gelesen ? "Als ungelesen markieren" : "Als gelesen markieren") { let neu = !m.gelesen; Task { await postfach.setze(m, gelesen: neu); if !neu, ansicht.satz == m.id { ansicht.satz = nil } } }
      Button(postfach.istAngeheftet(m) ? "Nicht mehr anheften" : "Anheften") { postfach.hefte(m, !postfach.istAngeheftet(m)) }
      Menu("Kategorie") { let da = postfach.kategorien(m).map(\.id); ForEach(postfach.kategorien) { c in Toggle(c.name, isOn: Binding(get: { da.contains(c.id) }, set: { postfach.setzeKategorie(m, c.id, $0) })) } }
      Menu("Zurückstellen") { let h = heute(); Button("Bis morgen") { stelle(plusTage(h, 1)) }; Button("Bis nächsten Montag") { stelle(plusTage(montag(h), 7)) }; Button("Bis zu einem Tag …") { ansicht.oeffneBogen { TagBogen(titel: "Zurückstellen", knopf: "Zurückstellen", tag: plusTage(h, 2)) { stelle($0) } } }; if !postfach.zurueckBis(m).isEmpty { Button("Wieder anzeigen") { stelle("") } } }
  }
  private func stelle(_ t: String) { postfach.stelleZurueck(m, bis: t); if ansicht.satz == m.id { ansicht.satz = nil } }
}
struct VerschiebenBogen: View {
  let l: [MailOrdner]; let los: (String) -> Void
  @State private var ziel = ""
  @Environment(\.dismiss) private var zu
  var body: some View { Bogen(titel: "In Ordner verschieben", knopf: "Verschieben", gesperrt: ziel.isEmpty, ok: { zu(); los(ziel) }) { Picker("Ordner", selection: $ziel) { ForEach(l) { Text($0.titel).tag($0.pfad) } } }.onAppear { ziel = l.first?.pfad ?? "" } }
}
