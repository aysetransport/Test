import AyseKern
import SwiftUI
import UniformTypeIdentifiers

// Postfach: Einstellungen (Regeln, QuickSteps, Kategorien, Vorlagen, Abwesenheit), Aufräumen, Person, Einladung, Ausgang

let mailOrdnerNamen = ["INBOX": "Posteingang", "SENT": "Gesendet", "DRAFTS": "Entwürfe", "TRASH": "Papierkorb", "JUNK": "Spam", "ARCHIVE": "Archiv"]
extension MailOrdner { var titel: String { mailOrdnerNamen[spezial] ?? name } }
extension MailKategorie { var ton: Farbe { ["rot": .rot, "gelb": .gelb, "gruen": .gruen, "blau": .blau][farbe] ?? .grau } }

/// Was mit einer Mail geschieht; für Regeln und QuickSteps.
private struct AktionFelder: View {
  @Binding var t: MailAktion
  @Environment(Stand.self) private var stand
  @Environment(Postfach.self) private var postfach
  var body: some View {
    let eigene = Set(postfach.konten.flatMap { postfach.ordner($0.art) }.filter { $0.spezial.isEmpty }.map(\.pfad)).sorted()
    Picker("Verschieben nach", selection: $t.ordner) { Text("–").tag(""); Text("Archiv").tag("@ARCHIVE"); Text("Spam").tag("@JUNK"); ForEach(eigene, id: \.self) { p in Text(postfach.konten.lazy.flatMap { postfach.ordner($0.art) }.first { $0.pfad == p }?.name ?? p).tag(p) } }.disabled(t.loeschen)
    Picker("Kategorie", selection: $t.kategorie) { Text("–").tag(""); ForEach(postfach.kategorien) { Text($0.name).tag($0.id) } }
    Picker("Der Firma zuordnen", selection: $t.firmaId) { Text("–").tag(""); ForEach(stand.firmen) { Text(stand.firmaName($0.id)).tag($0.id) } }
    TextField("Weiterleiten an", text: $t.weiterleiten); Toggle("Markieren", isOn: $t.markieren); Toggle("Als gelesen markieren", isOn: $t.gelesen); Toggle("Anheften", isOn: $t.anheften); Toggle("In den Papierkorb", isOn: $t.loeschen)
    Picker("Relevant/Sonstige", selection: $t.fokus) { Text("–").tag(String?.none); Text("Relevant").tag(String?("RELEVANT")); Text("Sonstige").tag(String?("SONSTIGE")) }
  }
}
struct RegelBogen: View {
  @State var r: MailRegel
  @Environment(Postfach.self) private var postfach
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let leer = [r.von, r.empfaenger, r.betreff, r.text].allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty } && !r.anhang && !r.wichtig
    Bogen(titel: "Regel", knopf: "Sichern", gesperrt: leer || r.dann == MailAktion(), breite: 560, ok: { if r.name.isEmpty { r.name = [r.von, r.empfaenger, r.betreff, r.text].first { !$0.isEmpty } ?? "Regel" }; var l = postfach.regeln; if let i = l.firstIndex(where: { $0.id == r.id }) { l[i] = r } else { l.append(r) }; postfach.regeln = l; ansicht.oeffneBogen { MailEinstellungen(seite: "Regeln") } }) {
      TextField("Name", text: $r.name)
      Section("Wenn alles zutrifft (mehrere Wörter mit Komma, eins genügt)") { TextField("Absender enthält", text: $r.von); TextField("Empfänger enthält", text: $r.empfaenger); TextField("Betreff enthält", text: $r.betreff); TextField("Betreff oder Text enthält", text: $r.text); Toggle("Mit Anhang", isOn: $r.anhang); Toggle("Als wichtig gekennzeichnet", isOn: $r.wichtig) }
      Section("Dann") { AktionFelder(t: $r.dann); Toggle("Danach keine weiteren Regeln", isOn: $r.stopp) }
    }.frame(maxHeight: 700)
  }
}
struct QuickStepBogen: View {
  @State var q: QuickStep
  @Environment(Postfach.self) private var postfach
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    Bogen(titel: "QuickStep", knopf: "Sichern", gesperrt: q.name.trimmingCharacters(in: .whitespaces).isEmpty || q.tut == MailAktion(), breite: 520, ok: { var l = postfach.schritte; if let i = l.firstIndex(where: { $0.id == q.id }) { l[i] = q } else { l.append(q) }; postfach.schritte = l; ansicht.oeffneBogen { MailEinstellungen(seite: "QuickSteps") } }) { TextField("Name", text: $q.name); AktionFelder(t: $q.tut) }.frame(maxHeight: 700)
  }
}
struct SignaturBogen: View {
  @State var s: MailSignatur
  @State private var feld: Schreibfeld
  @Environment(Postfach.self) private var postfach
  @Environment(Ansicht.self) private var ansicht
  init(s: MailSignatur) { _s = State(initialValue: s); _feld = State(initialValue: Schreibfeld(html: s.html)) }
  var body: some View {
    Bogen(titel: "Signatur", knopf: "Sichern", gesperrt: s.name.trimmingCharacters(in: .whitespaces).isEmpty || s.text.isEmpty, breite: 560, ok: { s.html = feld.html; var l = postfach.signaturen; if let i = l.firstIndex(where: { $0.id == s.id }) { l[i] = s } else { l.append(s) }; postfach.signaturen = l; ansicht.oeffneBogen { MailEinstellungen(seite: "Signaturen") } }) {
      TextField("Name", text: $s.name); Formatleiste(feld: feld); Schreibflaeche(text: $s.text, feld: feld).frame(height: 160)
    }
  }
}
struct MailEinstellungen: View {
  @State var seite = "Allgemein"
  @Environment(Stand.self) private var stand
  @Environment(Postfach.self) private var postfach
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    @Bindable var p = postfach
    Einblick(titel: "Postfach-Einstellungen", breite: 720) {
      Picker("Seite", selection: $seite) { ForEach(["Allgemein", "Regeln", "QuickSteps", "Kategorien", "Vorlagen", "Signaturen", "Abwesenheit"], id: \.self) { Text($0) } }.pickerStyle(.segmented).labelsHidden()
      switch seite {
      case "Regeln":
        ForEach($p.regeln) { $r in HStack { Toggle(r.name, isOn: $r.an).toggleStyle(.checkbox); Spacer(); Button("Jetzt anwenden") { let r = r; Task { ansicht.meldung = "Regel auf \(await postfach.wendeAn(r)) Mails im Posteingang angewendet." } }; Button("Bearbeiten …") { let r = r; ansicht.oeffneBogen { RegelBogen(r: r) } }; weg("Regel löschen") { p.regeln.removeAll { $0.id == r.id } } } }
        Button("Neue Regel …") { ansicht.oeffneBogen { RegelBogen(r: MailRegel()) } }; klein("Regeln gelten für neue Mails im Posteingang, solange diese App läuft.")
      case "QuickSteps":
        ForEach(postfach.schritte) { q in HStack { Text(q.name); Spacer(); Button("Bearbeiten …") { ansicht.oeffneBogen { QuickStepBogen(q: q) } }; weg("QuickStep löschen") { p.schritte.removeAll { $0.id == q.id } } } }
        Button("Neuer QuickStep …") { ansicht.oeffneBogen { QuickStepBogen(q: QuickStep()) } }; klein("Ein QuickStep erledigt mehrere Schritte mit einem Klick, z. B. Kategorie setzen und ins Archiv.")
      case "Kategorien":
        ForEach($p.kategorien) { $k in HStack { TextField("Name", text: $k.name).labelsHidden(); Picker("Farbe", selection: $k.farbe) { ForEach([("rot", "Rot"), ("gelb", "Gelb"), ("gruen", "Grün"), ("blau", "Blau"), ("grau", "Grau")], id: \.0) { Text($0.1).tag($0.0) } }.labelsHidden().fixedSize(); weg("Kategorie löschen") { let id = k.id; p.kategorien.removeAll { $0.id == id } } } }
        Button("Neue Kategorie") { p.kategorien.append(MailKategorie(name: "Neu", farbe: "blau")) }
      case "Vorlagen":
        ForEach($p.bausteine) { $b in HStack(alignment: .top) { TextField("Titel", text: $b.titel).labelsHidden().frame(width: 150); TextField("Text", text: $b.text, axis: .vertical).labelsHidden(); weg("Vorlage löschen") { let id = b.id; p.bausteine.removeAll { $0.id == id } } } }
        Button("Neue Vorlage") { p.bausteine.append(Baustein(titel: "Neu")) }
      case "Signaturen":
        ForEach(postfach.signaturen) { s in HStack { Text(s.name); Spacer(); Button("Bearbeiten …") { ansicht.oeffneBogen { SignaturBogen(s: s) } }; weg("Signatur löschen") { p.signaturen.removeAll { $0.id == s.id } } } }
        Button("Neue Signatur …") { ansicht.oeffneBogen { SignaturBogen(s: MailSignatur()) } }; klein("Beim Schreiben über „Signatur“ wählbar. Automatisch eingesetzt wird die Signatur, die beim jeweiligen Postfach steht.")
      case "Abwesenheit":
        Toggle("Automatisch antworten", isOn: $p.abwesend.an); TagWahl(titel: "Von", tag: $p.abwesend.von, leer: true); TagWahl(titel: "Bis", tag: $p.abwesend.bis, leer: true)
        TextField("Text", text: $p.abwesend.text, axis: .vertical).lineLimit(4...10); Toggle("Nur an bekannte Firmen und Fälle", isOn: $p.abwesend.nurKontakte); klein("Jede Adresse bekommt die Antwort einmal, Newsletter und Automaten nie. Antworten gehen nur hinaus, solange diese App läuft.")
      default:
        let e = { (k: String, v: String) in Binding(get: { stand.einstellung(k, v) }, set: { stand.einstellungen[k] = $0 }) }
        Picker("Neue Mails abrufen", selection: e("mailIntervall", "5")) { ForEach(["1", "5", "15", "30"], id: \.self) { Text($0 == "1" ? "jede Minute" : "alle \($0) Minuten").tag($0) } }
        Picker("Senden rückgängig machen", selection: e("mailRueckgaengig", "5")) { Text("aus").tag("0"); ForEach(["5", "10", "30"], id: \.self) { Text("\($0) Sekunden lang").tag($0) } }
        Toggle("Unterhaltungen zusammenfassen", isOn: Binding(get: { stand.einstellung("mailUnterhaltung", "1") == "1" }, set: { stand.einstellungen["mailUnterhaltung"] = $0 ? "1" : "0" }))
        Toggle("Posteingang in Relevant und Sonstige teilen", isOn: Binding(get: { stand.einstellung("mailFokus", "1") == "1" }, set: { stand.einstellungen["mailFokus"] = $0 ? "1" : "0" }))
        klein("Signatur, Server und Absendername stehen beim jeweiligen Postfach (Zahnrad → Bearbeiten).")
      }
    }.frame(maxHeight: 700)
  }
  private func klein(_ t: String) -> some View { Text(t).font(.caption).foregroundStyle(.secondary) }
  private func weg(_ t: String, _ los: @escaping () -> Void) -> some View { Button(t, systemImage: "trash", action: los).labelStyle(.iconOnly).help(t) }
}
struct AufraeumenBogen: View {
  let m: Mail
  @State private var wie = "ALLE"
  @State private var ziel = ""
  @Environment(Postfach.self) private var postfach
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var zu
  var body: some View {
    let l = postfach.vonAbsender(m)
    Bogen(titel: "Aufräumen", knopf: "Aufräumen", ok: {
      let weg = wie == "NEUESTE" ? Array(l.dropFirst()) : wie == "AELTER" ? l.filter { $0.zeitpunkt.prefix(10) < plusTage(heute(), -10) } : l
      var t = MailAktion(); if ziel.isEmpty { t.loeschen = true } else { t.ordner = ziel }; let aktion = t
      if wie == "KUENFTIG" { var r = MailRegel(); r.name = "Aufräumen: \(m.von)"; r.von = m.von; r.dann = aktion; postfach.regeln.append(r) }
      zu(); Task { for x in weg { await postfach.fuehreAus(aktion, x) }; ansicht.meldung = postfach.fehler.isEmpty ? "\(weg.count) Mails aufgeräumt." : postfach.fehler }
    }) {
      Text("\(l.count) Mails von \(m.von) im Posteingang")
      Picker("Was", selection: $wie) { Text("Alle").tag("ALLE"); Text("Alle, auch künftige").tag("KUENFTIG"); Text("Alle außer der neuesten").tag("NEUESTE"); Text("Älter als 10 Tage").tag("AELTER") }.pickerStyle(.radioGroup)
      Picker("Wohin", selection: $ziel) { Text("Papierkorb").tag(""); Text("Archiv").tag("@ARCHIVE") }
    }
  }
}
/// Wer schreibt da: Kontakt, Firma und die letzten Mails.
struct PersonBogen: View {
  let m: Mail
  @Environment(Stand.self) private var stand
  @Environment(Postfach.self) private var postfach
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let adr = m.eingehend ? m.von : mailAdressen(m.an).first ?? "", f = stand.firmaZurMail(adr), k = stand.alle("ansprechpartner").first { $0.text("email").lowercased() == adr }, name = k?.text("name") ?? (m.eingehend ? m.vonName : "")
    Einblick(titel: name.isEmpty ? adr : name) {
      LabeledContent("E-Mail", value: adr); if let t = k?.text("telefon"), !t.isEmpty { LabeledContent("Telefon", value: t) }
      if let f { LabeledContent("Firma") { Button(f.text("name")) { ansicht.bogen = nil; ansicht.zeige(.firmen, f.id) }.buttonStyle(.link) } }
      if k == nil {
        let person = Datensatz(["id": .text(kennung()), "name": .text(name), "email": .text(adr)])
        if let f { Button("Als Ansprechpartner bei \(f.text("name")) anlegen …") { ansicht.oeffneBogen { SatzBogen("Ansprechpartner", [Abschnitt("Ansprechpartner", firmenteile.first { $0.tabelle == "ansprechpartner" }?.felder ?? [])], person) { var x = $0; x.setze("firmaId", f.id); stand.merke("ansprechpartner", x) } } } }
        else { Button("Firma anlegen …") { let neu = Datensatz(["id": .text(kennung()), "status": .text("AKTIV"), "name": .text(name), "email": .text(adr)]); ansicht.oeffneBogen { SatzBogen("Neue Firma", firmaFelder, neu) { let id = stand.speichereFirma($0); postfach.ordneZu(m, firma: id); ansicht.zeige(.firmen, id) } } } }
      }
      Section("Letzte Mails") { ForEach(postfach.verkehr(adr)) { x in LabeledContent((x.eingehend ? "" : "An: ") + (x.betreff.isEmpty ? "(ohne Betreff)" : x.betreff), value: zeitText(x.zeitpunkt)) } }
    }.frame(maxHeight: 700)
  }
}
struct EinladungZeile: View {
  let e: Einladung, m: Mail
  @State private var laeuft = false
  @Environment(Postfach.self) private var postfach
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    let schon = postfach.einladungsantwort(m)
    HStack {
      Label { VStack(alignment: .leading) { Text(e.titel.isEmpty ? "Termin" : e.titel).bold(); Text(zeile([e.wann, e.ort, schon])).font(.callout).foregroundStyle(.secondary) } } icon: { Image(systemName: "calendar") }
      Spacer()
      if e.methode == "REQUEST", !e.organisator.isEmpty, schon.isEmpty { Button("Zusagen") { antworte("ACCEPTED") }; Button("Mit Vorbehalt") { antworte("TENTATIVE") }; Button("Absagen") { antworte("DECLINED") } }
      Button("In den Kalender") { postfach.trageEin(e); ansicht.meldung = "Als Aufgabe am \(datumText(e.tag)) eingetragen." }
    }.disabled(laeuft).padding(8).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
  }
  private func antworte(_ w: String) { laeuft = true; Task { do { try await postfach.beantworte(e, m, w) } catch { ansicht.meldung = error.localizedDescription }; laeuft = false } }
}
struct AusgangBogen: View {
  @Environment(Postfach.self) private var postfach
  @Environment(Ansicht.self) private var ansicht
  var body: some View {
    Einblick(titel: "Ausgang") {
      if postfach.geplant.isEmpty { Text("Keine geplanten Mails.").foregroundStyle(.secondary) }
      ForEach(postfach.geplant) { g in HStack { Zeile(titel: g.betreff.isEmpty ? "(ohne Betreff)" : g.betreff, rechts: g.am.formatted(date: .numeric, time: .shortened), unten: "An: \(g.an)" + (g.fehler.isEmpty ? "" : "\n\(g.fehler)")); Button("Bearbeiten …") { ansicht.holeZurueck(g.id, postfach) } } }
      Text("Geplante Mails gehen hinaus, sobald die Zeit erreicht ist und diese App läuft.").font(.caption).foregroundStyle(.secondary)
    }
  }
}
extension Ansicht {
  /// Geplante Mail zurück in den Entwurf holen.
  func holeZurueck(_ id: String, _ postfach: Postfach) {
    ausgang = nil
    if let g = postfach.holeZurueck(id) { oeffneBogen { MailBogen(e: g.e, konto: g.konto, zu: g.zu) } } else { meldung = "Die Mail ist schon unterwegs." }
  }
}
