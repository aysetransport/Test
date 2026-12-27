import AyseKern
import SwiftUI
import UniformTypeIdentifiers
import WebKit

struct PostfachAnsicht: View {
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(Postfach.self) private var postfach
  @State private var konto = ""
  @State private var ordner = "INBOX"
  @State private var mehr: Set<String> = []
  @State private var nur = ""
  @State private var kategorie = ""
  @State private var sucht = false
  @State private var fokus = "RELEVANT"
  var body: some View {
    @Bindable var ansicht = ansicht
    let k = postfach.konten.contains { $0.art == konto } ? konto : postfach.konten.first?.art ?? "", offen = postfach.ordner(k).first { $0.pfad == ordner }, eingang = ansicht.suche.isEmpty && offen?.spezial == "INBOX" && stand.einstellung("mailFokus", "1") == "1"
    let l = postfach.liste(k, ordner, suche: ansicht.suche, kategorie: kategorie, nur: nur, fokus: eingang ? fokus : ""), zeilen = ansicht.suche.isEmpty && stand.einstellung("mailUnterhaltung", "1") == "1" ? postfach.unterhaltungen(l) : l.map { ($0, 1, !$0.gelesen) }
    Group {
      if postfach.konten.isEmpty {
        ContentUnavailableView { Label("Noch kein Postfach eingerichtet", systemImage: "envelope") } description: { Text("Mails bleiben auf diesem Mac. Das Passwort liegt nur im Schlüsselbund.") } actions: { Button("Postfach einrichten …") { ansicht.oeffneBogen { KontoBogen(k: MailKonto(art: "SCHADEN")) } } }.frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        HSplitView {
          List(selection: Binding(get: { ordner }, set: { if let o = $0 { ordner = o } })) {
            ForEach(postfach.ordner(k)) { o in Label(o.titel, systemImage: ordnerBilder[o.spezial] ?? "folder").badge(postfach.ungelesen(k, o.pfad)).tag(o.pfad).contextMenu { ordnerMenue(k, o) } }
          }.listStyle(.sidebar).frame(minWidth: 130, idealWidth: 160, maxWidth: 180)
          VStack(spacing: 0) {
            HStack {
              if postfach.konten.count > 1 { Picker("Postfach", selection: Binding(get: { k }, set: { konto = $0; ordner = "INBOX"; ansicht.satz = nil })) { ForEach(postfach.konten) { Text($0.adresse).tag($0.art) } }.labelsHidden() }
              Text(offen?.titel ?? "").font(.headline).lineLimit(1); Spacer()
              Menu {
                Picker("Zeigen", selection: $nur) { Text("Alle").tag(""); Text("Ungelesen").tag("ungelesen"); Text("Markiert").tag("markiert"); Text("Mit Anhang").tag("anhang"); Text("Zurückgestellt").tag("zurueck") }.pickerStyle(.inline)
                Picker("Kategorie", selection: $kategorie) { Text("Jede Kategorie").tag(""); ForEach(postfach.kategorien) { Text($0.name).tag($0.id) } }.pickerStyle(.inline)
              } label: { Label("Filter", systemImage: nur.isEmpty && kategorie.isEmpty ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill") }.labelStyle(.iconOnly).fixedSize()
            }.padding(10)
            if eingang {
              let andere = fokus == "RELEVANT" ? "SONSTIGE" : "RELEVANT", n = postfach.liste(k, ordner, kategorie: kategorie, nur: nur, fokus: andere).filter { !$0.gelesen }.count
              Picker("Posteingang", selection: $fokus) { Text(ui("Relevant") + (andere == "RELEVANT" && n > 0 ? " (\(n))" : "")).tag("RELEVANT"); Text(ui("Sonstige") + (andere == "SONSTIGE" && n > 0 ? " (\(n))" : "")).tag("SONSTIGE") }.pickerStyle(.segmented).labelsHidden().padding(.horizontal, 10).padding(.bottom, 8)
            }
            if mehr.count > 1 { auswahl(k) }
            if !ansicht.suche.isEmpty { Button(sucht ? "Sucht …" : "Auch auf dem Server suchen") { sucht = true; let s = ansicht.suche; Task { let n = await postfach.sucheServer(k, ordner, s); sucht = false; ansicht.meldung = !postfach.fehler.isEmpty && n == 0 ? postfach.fehler : n == 0 ? "Auf dem Server nichts Weiteres gefunden." : "\(n) weitere Mails geladen." } }.disabled(sucht).padding(.bottom, 8) }
            if !postfach.fehler.isEmpty { Text(postfach.fehler).font(.caption).foregroundStyle(Farbe.rot.farbe).padding(.horizontal, 10) }
            List(selection: mehrfach($ansicht.satz, $mehr)) {
              ForEach(zeilen, id: \.m.id) { m, anzahl, neu in
                let z = postfach.zuordnung(m), wo = stand.satz("faelle", z.fallId).map { "Fall " + $0.text("fallnummer") } ?? stand.firma(z.firmaId)?.text("name") ?? ""
                HStack(alignment: .top, spacing: 6) {
                  Circle().fill(neu ? Color.accentColor : .clear).frame(width: 8, height: 8).padding(.top, 6).accessibilityLabel(neu ? "ungelesen" : "gelesen")
                  VStack(alignment: .leading, spacing: 2) {
                    HStack { Text(m.eingehend ? (m.vonName.isEmpty ? m.von : m.vonName) : "An: " + m.an).fontWeight(neu ? .semibold : .regular).lineLimit(1); if anzahl > 1 { Text("\(anzahl)").font(.caption).foregroundStyle(.secondary).padding(.horizontal, 5).background(.quaternary, in: Capsule()).accessibilityLabel("\(anzahl) Mails in dieser Unterhaltung") }; Spacer(); if postfach.istAngeheftet(m) { Image(systemName: "pin.fill").foregroundStyle(.secondary).accessibilityLabel("angeheftet") }; if !m.anhaenge.isEmpty { Image(systemName: "paperclip").foregroundStyle(.secondary).accessibilityLabel("mit Anhang") }; if m.markiert { Image(systemName: "star.fill").foregroundStyle(Farbe.gelb.farbe).accessibilityLabel("markiert") }; Text(zeitText(m.zeitpunkt)).font(.caption).foregroundStyle(.secondary) }
                    Text(m.betreff.isEmpty ? "(ohne Betreff)" : m.betreff).lineLimit(1); HStack { if !wo.isEmpty { Text(wo).font(.caption).modifier(Ampel(farbe: .blau)) }; ForEach(postfach.kategorien(m)) { Marke(marke: ($0.name, $0.ton)) } }
                  }
                }.padding(.vertical, 2).tag(m.id).contextMenu { MailKontext(m: m) }
              }
            }.overlay { if l.isEmpty { Leer(titel: postfach.laeuft ? "Lädt …" : "Keine E-Mails", bild: "envelope").allowsHitTesting(false) } }
          }.frame(minWidth: 270, idealWidth: 320, maxWidth: 340, maxHeight: .infinity)
          Group { if let m = ansicht.satz.flatMap(postfach.mail) { MailDetail(m: m).id(m.id) } else { Leer(titel: "Keine E-Mail ausgewählt", bild: "envelope") } }.frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
        }
      }
    }
    .onChange(of: ordner) { ansicht.satz = nil; mehr = []; Task { await postfach.rufeAb(auch: (k, ordner)) } }
    .onChange(of: ansicht.mailTaste) { if let t = ansicht.mailTaste?.tat { tu(t, k, zeilen.map(\.0.id)) } }
    .seitenkopf("Postfach", suche: $ansicht.suche, hilfe: "Betreff, Absender, Text", haupt: postfach.konten.isEmpty ? nil : ("Neue E-Mail", { ansicht.schreibe(postfach, konto: k) })) {
      Button("Senden/Empfangen", systemImage: "arrow.clockwise") { Task { await postfach.rufeAb(auch: (k, ordner)) } }.disabled(postfach.laeuft || postfach.konten.isEmpty)
      Button("Serienmail …") { ansicht.oeffneBogen { SerienmailBogen() } }
      Menu {
        ForEach(postfach.konten) { k in Button("\(k.adresse) bearbeiten …") { ansicht.oeffneBogen { KontoBogen(k: k) } }; Button("\(k.adresse) entfernen …", role: .destructive) { ansicht.frage("Postfach von diesem Mac entfernen?", "Die Mails bleiben beim Anbieter, nur die Kopie auf diesem Mac wird gelöscht.", "Entfernen") { postfach.entferne(k); Schluesselbund.merke("", "postfach-" + k.art); ansicht.satz = nil } } }
        ForEach(["SCHADEN", "ALLGEMEIN"].filter { a in !postfach.konten.contains { $0.art == a } }, id: \.self) { a in Button(a == "SCHADEN" ? "Schadens-Postfach einrichten …" : "Allgemeines Postfach einrichten …") { ansicht.oeffneBogen { KontoBogen(k: MailKonto(art: a)) } } }
        Button("Weiteres Postfach einrichten …") { let art = "WEITERES" + kennung().prefix(8); ansicht.oeffneBogen { KontoBogen(k: MailKonto(art: art)) } }
        Divider(); Button("Regeln, Vorlagen und Abwesenheit …") { ansicht.oeffneBogen { MailEinstellungen() } }
      } label: { Label("E-Mail-Einstellungen", systemImage: "gearshape") }
      if !postfach.konten.isEmpty {
        Button("Neuer Ordner …", systemImage: "folder.badge.plus") { ansicht.oeffneBogen { FreitextBogen(titel: "Neuer Ordner", hilfe: "Name") { n in Task { if await !postfach.legeOrdnerAn(k, n) { ansicht.meldung = postfach.fehler } } } } }
        if !postfach.geplant.isEmpty { Button("Ausgang (\(postfach.geplant.count))", systemImage: "clock.arrow.circlepath") { ansicht.oeffneBogen { AusgangBogen() } } }
      }
    }
  }
  /// Rechtsklick auf einen Ordner, Reihenfolge wie in der Windows-App
  @ViewBuilder private func ordnerMenue(_ k: String, _ o: MailOrdner) -> some View {
    Button("Öffnen") { ordner = o.pfad }
    Button("Alle als gelesen markieren") { Task { for m in postfach.liste(k, o.pfad) where !m.gelesen { await postfach.setze(m, gelesen: true) } } }
    Button("Jetzt abgleichen") { Task { await postfach.rufeAb(auch: (k, o.pfad)) } }
    Divider()
    if ["TRASH", "JUNK"].contains(o.spezial) { Button("Ordner leeren …", role: .destructive) { ansicht.frage("\(o.titel) leeren?", "Alle Mails darin werden auf dem Mailserver endgültig gelöscht.", "Leeren") { Task { if await !postfach.leereOrdner(k, o) { ansicht.meldung = postfach.fehler } } } } }
    if o.spezial.isEmpty {
      Button("Neuer Unterordner …") { ansicht.oeffneBogen { FreitextBogen(titel: "Neuer Unterordner", hilfe: "Name") { n in Task { if await !postfach.legeOrdnerAn(k, n, in: o.pfad) { ansicht.meldung = postfach.fehler } } } } }
      Button("Umbenennen …") { ansicht.oeffneBogen { FreitextBogen(titel: "Ordner umbenennen", hilfe: "Name", text: o.name) { n in Task { if await postfach.benenneOrdner(k, o, n) { if ordner == o.pfad { ordner = "INBOX" } } else { ansicht.meldung = postfach.fehler } } } } }
      Button("Ordner löschen …", role: .destructive) { ansicht.frage("Ordner „\(o.name)“ löschen?", "Der Ordner und alle Mails darin werden auf dem Mailserver endgültig gelöscht.", "Löschen") { Task { if await postfach.loescheOrdner(k, o) { if ordner == o.pfad { ordner = "INBOX" } } else { ansicht.meldung = postfach.fehler } } } }
    }
  }
  /// Tasten wie in Outlook; ohne Mehrfachauswahl gilt die offene Mail, danach öffnet sich die nächste.
  private func tu(_ t: MailTat, _ k: String, _ l: [String]) {
    let ziel = (mehr.count > 1 ? Array(mehr) : [ansicht.satz].compactMap { $0 }).compactMap(postfach.mail), m = ansicht.satz.flatMap(postfach.mail), i = ansicht.satz.flatMap(l.firstIndex)
    func weg(_ los: @escaping (Mail) async -> Void) {
      let naechste = i.flatMap { i in (l[i...] + l[..<i].reversed()).first { id in !ziel.contains { $0.id == id } } }
      mehr = []; ansicht.satz = naechste; Task { for m in ziel { await los(m) } }
    }
    switch t {
    case .neu: ansicht.schreibe(postfach, konto: k)
    case .antworten: if let m { ansicht.antworte(m, postfach) }
    case .allen: if let m { ansicht.antworte(m, postfach, alle: true) }
    case .weiterleiten: if let m { ansicht.leiteWeiter(m, postfach) }
    case .gelesen: Task { for m in ziel { await postfach.setze(m, gelesen: true) } }
    case .ungelesen: Task { for m in ziel { await postfach.setze(m, gelesen: false) } }
    case .loeschen: weg { await postfach.loesche($0) }
    case .archivieren: if let p = postfach.spezial(k, "ARCHIVE") { weg { await postfach.verschiebe($0, nach: p) } } else { ansicht.meldung = "Dieses Postfach hat keinen Ordner „Archiv“." }
    case .verschieben: if !ziel.isEmpty { ansicht.oeffneBogen { VerschiebenBogen(l: postfach.ordner(k).filter { $0.pfad != ordner }) { p in weg { await postfach.verschiebe($0, nach: p) } } } }
    case .naechste, .vorige: if !l.isEmpty { ansicht.satz = l[min(max((i ?? (t == .naechste ? -1 : 1)) + (t == .naechste ? 1 : -1), 0), l.count - 1)] }
    }
  }
  /// Aktionen für mehrere gewählte Mails.
  private func auswahl(_ k: String) -> some View {
    HStack {
      Text("\(mehr.count) ausgewählt").bold(); Button("Gelesen") { alle { await postfach.setze($0, gelesen: true) } }
      Menu("Mehr") {
        Button("Ungelesen") { alle { await postfach.setze($0, gelesen: false) } }; Button("Markieren") { alle { await postfach.setze($0, markiert: true) } }
        Menu("Kategorie") { ForEach(postfach.kategorien) { c in Button(c.name) { alle { postfach.setzeKategorie($0, c.id, true) } } } }
        Menu("Verschieben") { ForEach(postfach.ordner(k).filter { $0.pfad != ordner }) { o in Button(o.titel) { alle(true) { await postfach.verschiebe($0, nach: o.pfad) } } } }
        if !postfach.schritte.isEmpty { Menu("QuickSteps") { ForEach(postfach.schritte) { q in Button(q.name) { alle { await postfach.fuehreAus(q.tut, $0) } } } } }
      }.fixedSize()
      Button("Papierkorb", systemImage: "trash") { alle(true) { await postfach.loesche($0) } }.labelStyle(.iconOnly).help("In den Papierkorb")
    }.padding(.horizontal, 10).padding(.bottom, 8)
  }
  private func alle(_ weg: Bool = false, _ los: @escaping (Mail) async -> Void) { let l = mehr.compactMap(postfach.mail); if weg { mehr = []; ansicht.satz = nil }; Task { for m in l { await los(m) } } }
}

private struct MailDetail: View {
  let m: Mail
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(Postfach.self) private var postfach
  @State private var inhalt: MailInhalt?
  @State private var formatiert = true
  @State private var kurz = ""
  @State private var sendet = false
  var body: some View {
    let z = postfach.zuordnung(m)
    VStack(alignment: .leading, spacing: 8) {
      HStack { Text(m.betreff.isEmpty ? "(ohne Betreff)" : m.betreff).font(.title3.weight(.semibold)).textSelection(.enabled); if inhalt?.wichtig == true { Marke(marke: ("wichtig", .rot)) }; ForEach(postfach.kategorien(m)) { Marke(marke: ($0.name, $0.ton)) } }
      Text("Von: \(m.vonName.isEmpty ? m.von : "\(m.vonName) <\(m.von)>")\nAn: \(m.an)" + (m.cc.isEmpty ? "" : "\nCc: \(m.cc)") + "\n\(zeitText(m.zeitpunkt))").font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
      HStack {
        if let f = stand.satz("faelle", z.fallId) { Button("Fall \(f.text("fallnummer")) · \(stand.anzeigeName(f))") { ansicht.zeige(.faelle, f.id) }.buttonStyle(.link) } else if let f = stand.firma(z.firmaId) { Button(stand.voll(f)) { ansicht.zeige(.firmen, f.id) }.buttonStyle(.link) } else { Text("Nicht zugeordnet").foregroundStyle(.secondary) }
        Button("Zuordnen …") { ansicht.oeffneBogen { Zuordnen(m: m) } }
        if m.eingehend, z.fallId.isEmpty { Button("Neuer Schadensfall …") { neuerFall() } }; Button("Person …") { ansicht.oeffneBogen { PersonBogen(m: m) } }
      }
      let faden = stand.einstellung("mailUnterhaltung", "1") == "1" ? postfach.unterhaltung(m) : []
      if !faden.isEmpty {
        DisclosureGroup("Unterhaltung (\(faden.count + 1))") {
          ScrollView { VStack(spacing: 4) { ForEach(faden) { x in Button { ansicht.satz = x.id } label: { HStack { Text(x.eingehend ? (x.vonName.isEmpty ? x.von : x.vonName) : "An: " + x.an).fontWeight(x.gelesen ? .regular : .semibold); Text(x.text.prefix(90).replacingOccurrences(of: "\n", with: " ")).foregroundStyle(.secondary); Spacer(); Text(zeitText(x.zeitpunkt)).foregroundStyle(.secondary) }.font(.callout).lineLimit(1).contentShape(Rectangle()) }.buttonStyle(.plain) } } }.frame(maxHeight: min(150, Double(faden.count) * 22))
        }
      }
      if let e = inhalt.flatMap({ Einladung($0.einladung) }) { EinladungZeile(e: e, m: m) }
      if let an = inhalt?.lesebestaetigung, !an.isEmpty, m.eingehend, !postfach.bestaetigt(m) { HStack { Text("Der Absender möchte eine Lesebestätigung.").font(.callout).foregroundStyle(.secondary); Button("Senden") { Task { await postfach.bestaetige(m, an) } } } }
      if let a = inhalt?.anhaenge.filter({ !$0.inline }), !a.isEmpty { ScrollView(.horizontal) { HStack { ForEach(a.indices, id: \.self) { i in Menu(a[i].name) { Button("Öffnen") { ansicht.oeffne(a[i].name, a[i].daten) }; Button("Sichern unter …") { ansicht.sichere(a[i].name, UTType(filenameExtension: (a[i].name as NSString).pathExtension) ?? .data) { a[i].daten } } }.fixedSize() } } } }
      if inhalt?.html.isEmpty == false { Picker("Darstellung", selection: $formatiert) { Text("Formatiert").tag(true); Text("Nur Text").tag(false) }.pickerStyle(.segmented).labelsHidden().fixedSize() }
      Divider()
      if formatiert, let h = inhalt?.html, !h.isEmpty { MailHtml(html: h) } else { ScrollView { Text(m.text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) } }
    }.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .task { inhalt = postfach.inhalt(m); if !m.gelesen { await postfach.setze(m, gelesen: true) } }
    .safeAreaInset(edge: .bottom) {
      VStack(spacing: 10) {
      if m.eingehend {
        HStack { Menu("Vorlage") { ForEach(postfach.bausteine) { b in Button(b.titel) { kurz = b.text } } }.fixedSize(); TextField("Schnell antworten …", text: $kurz, axis: .vertical).lineLimit(1...4).textFieldStyle(.roundedBorder); Button(sendet ? "Sendet …" : "Senden") { antworteKurz() }.disabled(sendet || kurz.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
      }
      Umbruch {
        Button("Papierkorb", systemImage: "trash") { Task { await postfach.loesche(m); if postfach.mail(m.id) == nil { ansicht.satz = nil } } }
        Menu("Verschieben") { ForEach(postfach.ordner(m.konto).filter { $0.pfad != m.ordner }) { o in Button(o.titel) { Task { await postfach.verschiebe(m, nach: o.pfad); if postfach.mail(m.id) == nil { ansicht.satz = nil } } } } }.fixedSize()
        mehrMenue
        if postfach.spezial(m.konto, "DRAFTS") == m.ordner { Button("Weiterschreiben …") { ansicht.oeffneBogen { MailBogen(e: postfach.entwurf(aus: m), konto: m.konto, zu: postfach.zuordnung(m), alt: m) } } }; Button("Weiterleiten …") { ansicht.leiteWeiter(m, postfach) }; Button("Allen antworten …") { ansicht.antworte(m, postfach, alle: true) }; Button("Antworten …") { ansicht.antworte(m, postfach) }.buttonStyle(.borderedProminent)
      }
      }.frame(maxWidth: .infinity, alignment: .leading).padding(12).background(.bar)
    }
  }
  private var mehrMenue: some View {
    Menu("Mehr") {
      MailEinordnen(m: m)
      if !postfach.schritte.isEmpty { Menu("QuickSteps") { ForEach(postfach.schritte) { q in Button(q.name) { Task { await postfach.fuehreAus(q.tut, m); if postfach.mail(m.id) == nil { ansicht.satz = nil } } } } } }
      Divider()
      if m.eingehend {
        if let p = postfach.spezial(m.konto, "JUNK"), p != m.ordner { Button("Spam") { ab(p) } }; Button("Aufräumen …") { ansicht.oeffneBogen { AufraeumenBogen(m: m) } }
        let sonst = postfach.fokus(m) == "SONSTIGE"; Button(sonst ? "Immer nach „Relevant“ verschieben" : "Immer nach „Sonstige“ verschieben") { postfach.setzeFokus(m, sonst ? "RELEVANT" : "SONSTIGE") }
        Button("Regel daraus machen …") { var r = MailRegel(); r.von = m.von; let neu = r; ansicht.oeffneBogen { RegelBogen(r: neu) } }
        if let a = inhalt?.abmelden, !a.isEmpty { Button("Newsletter abbestellen …") { bestelleAb(a) } }
      }
      Button("Aufgabe daraus …") { var a = stand.neueAufgabe(m.betreff); a.setze("text", String(m.text.prefix(2000))); let neu = a; ansicht.oeffneBogen { AufgabeBogen(a: neu) } }
      Divider()
      Button("Als PDF sichern …") { ansicht.sicherePdf("E-Mail", postfach.druckHtml(m), .hoch) }
      Button("Als .eml sichern …") { ansicht.sichere("E-Mail.eml", .emailMessage) { postfach.quelle(m) ?? Data() } }
      Button("Quelltext ansehen …") { let t = String(decoding: (postfach.quelle(m) ?? Data()).prefix(60000), as: UTF8.self); ansicht.oeffneBogen { Einblick(titel: "Quelltext", breite: 720) { Text(t).font(.caption.monospaced()).textSelection(.enabled) } } }
    }.fixedSize()
  }
  private func ab(_ p: String) { Task { await postfach.verschiebe(m, nach: p); if postfach.mail(m.id) == nil { ansicht.satz = nil } } }
  private func bestelleAb(_ a: String) {
    if a.hasPrefix("https://") { ansicht.frage("Abmeldeseite im Browser öffnen?", a, "Öffnen") { if let u = URL(string: a) { NSWorkspace.shared.open(u) } }; return }
    guard let u = URLComponents(string: a) else { return }; var e = MailEntwurf(); e.an = u.path; e.betreff = u.queryItems?.first { $0.name.lowercased() == "subject" }?.value ?? "Abmelden"; e.text = "Bitte abmelden."; let neu = e; ansicht.oeffneBogen { MailBogen(e: neu, konto: m.konto) }
  }
  private func antworteKurz() {
    var e = postfach.antwort(auf: m); let name = m.vonName; e.text = "Guten Tag\(name.isEmpty ? "" : " " + name),\n\n\(kurz)" + e.text; sendet = true; let neu = e
    Task { do { try await postfach.sende(neu, konto: m.konto, zu: postfach.zuordnung(m)); kurz = ""; ansicht.meldung = "Antwort gesendet." } catch { ansicht.meldung = error.localizedDescription }; sendet = false }
  }
  private func neuerFall() {
    // Mail erst zuordnen, wenn der Fall wirklich angelegt ist
    let f = stand.neuerFall(["kundeName": .text(m.vonName), "kundeEmail": .text(m.von), "beschreibung": .text(String(m.text.prefix(2000)))])
    ansicht.oeffneBogen { SatzBogen("Neuer Schadensfall", fallFelder, f) { stand.speichereFall($0); postfach.ordneZu(m, fall: f.id); ansicht.zeige(.faelle, f.id) } }
  }
}
/// Zeigt fremdes HTML ohne Skripte und ohne Netzzugriff: Absender erfahren nicht, ob und wann die Mail gelesen wurde.
struct MailHtml: NSViewRepresentable {
  let html: String
  final class Waechter: NSObject, WKNavigationDelegate {
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction) async -> WKNavigationActionPolicy {
      guard a.navigationType == .linkActivated else { return a.request.url?.absoluteString == "about:blank" ? .allow : .cancel }
      if let u = a.request.url, ["http", "https"].contains(u.scheme?.lowercased() ?? "") {
        let f = NSAlert(); f.messageText = "Link im Browser öffnen?"; f.informativeText = u.absoluteString; f.addButton(withTitle: "Öffnen"); f.addButton(withTitle: "Abbrechen")
        if f.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(u) }
      }
      return .cancel
    }
  }
  static let sperre = "<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; style-src 'unsafe-inline'; img-src data:\"><meta charset=\"utf-8\"><style>body{font:13px -apple-system,sans-serif;background:#fff;color:#111}</style>"
  func makeCoordinator() -> Waechter { Waechter() }
  func makeNSView(context c: Context) -> WKWebView {
    let k = WKWebViewConfiguration(); k.websiteDataStore = .nonPersistent(); k.defaultWebpagePreferences.allowsContentJavaScript = false
    let w = WKWebView(frame: .zero, configuration: k); w.navigationDelegate = c.coordinator; w.loadHTMLString(Self.sperre + html, baseURL: nil); return w
  }
  func updateNSView(_ w: WKWebView, context: Context) {}
}
struct Zuordnen: View {
  let m: Mail
  @State private var fall = ""
  @State private var firma = ""
  @Environment(Stand.self) private var stand
  @Environment(Postfach.self) private var postfach
  @Environment(\.dismiss) private var zu
  var body: some View {
    Bogen(titel: "E-Mail zuordnen", knopf: "Zuordnen", ok: { postfach.ordneZu(m, fall: fall, firma: firma); zu() }) {
      Picker("Schadensfall", selection: $fall) { Text("–").tag(""); ForEach(stand.faelle(.alle)) { Text("\($0.text("fallnummer")) · \(stand.anzeigeName($0))").tag($0.id) } }
      Picker("oder Firma", selection: $firma) { Text("–").tag(""); ForEach(stand.firmen) { Text(stand.firmaName($0.id)).tag($0.id) } }.disabled(!fall.isEmpty)
      Text("Die Mail kommt in den Verlauf des Falls oder die Kontakthistorie der Firma. Anhänge werden Anlagen des Falls.").font(.callout).foregroundStyle(.secondary)
    }.onAppear { let z = postfach.zuordnung(m); fall = z.fallId; firma = z.firmaId }
  }
}
struct MailBogen: View {
  @State var e: MailEntwurf
  let konto: String
  var zu = Zuordnung()
  /// Entwurf auf dem Server, aus dem diese Mail stammt
  var alt: Mail?
  @Environment(Stand.self) private var stand
  @Environment(Postfach.self) private var postfach
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var schliesse
  @State private var laeuft = false
  @State private var fehler = ""
  @State private var mehr = false
  @State private var nachfassen = ""
  @State private var am: Date?
  @State private var feld: Schreibfeld
  /// Signatur, die gerade im Text steht
  @State private var signatur: String?
  init(e: MailEntwurf, konto: String, zu: Zuordnung = Zuordnung(), alt: Mail? = nil) { _e = State(initialValue: e); self.konto = konto; self.zu = zu; self.alt = alt; _feld = State(initialValue: Schreibfeld(html: e.html)) }
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack { Text("E-Mail").font(.headline); Spacer(); Text("von \(postfach.konten.first { $0.art == konto }?.adresse ?? "")").foregroundStyle(.secondary) }
      TextField("An", text: $e.an); if mehr || !e.cc.isEmpty { TextField("Cc", text: $e.cc); TextField("Bcc", text: $e.bcc) }
      TextField("Betreff", text: $e.betreff); Formatleiste(feld: feld)
      Schreibflaeche(text: $e.text, feld: feld).frame(minHeight: 280).overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
      ForEach(e.anhaenge.indices, id: \.self) { i in HStack { Label(e.anhaenge[i].name, systemImage: "paperclip"); Button("Entfernen") { e.anhaenge.remove(at: i) }.buttonStyle(.link) } }
      if let am { HStack { DatePicker("Senden am", selection: Binding(get: { am }, set: { self.am = $0 }), in: Date()...); Button("Sofort senden") { self.am = nil } } }
      if !nachfassen.isEmpty { HStack { TagWahl(titel: "Nachfassen ohne Antwort am", tag: $nachfassen); Button("Nicht nachfassen") { nachfassen = "" } } }
      if !fehler.isEmpty { Text(fehler).foregroundStyle(Farbe.rot.farbe) }
      HStack {
        Menu("Vorlage") {
          ForEach(postfach.bausteine) { b in Button(b.titel) { e.text = b.text + e.text } }
          if let f = stand.firma(zu.firmaId) { Divider(); ForEach(firmenvorlagen) { v in Button(v.titel) { let s = stand.firmenbrief(v, f); e.betreff = s.betreff; e.text = s.text } } }
        }.fixedSize()
        if !postfach.signaturen.isEmpty {
          Menu("Signatur") {
            let eigene = postfach.signatur(konto); if !eigene.isEmpty { Button("Vom Postfach") { unterschreibe(eigene, "") } }
            ForEach(postfach.signaturen) { s in Button(s.name) { unterschreibe(s.text, s.html) } }; Divider(); Button("Ohne Signatur") { unterschreibe("", "") }
          }.fixedSize()
        }
        Menu("Optionen") {
          Toggle("Lesebestätigung anfordern", isOn: $e.lesebestaetigung); Toggle("Als wichtig kennzeichnen", isOn: $e.wichtig); Button("Nachfassen, wenn keine Antwort kommt") { nachfassen = plusTage(heute(), 7) }; Divider()
          Button("In einer Stunde senden") { am = Date().addingTimeInterval(3600) }; Button("Morgen um 8 Uhr senden") { am = acht(plusTage(heute(), 1)) }; Button("Montag um 8 Uhr senden") { am = acht(plusTage(montag(heute()), 7)) }
        }.fixedSize()
        Button("Datei anhängen …", systemImage: "paperclip") { for u in waehleDateien() { if let d = try? Data(contentsOf: u) { e.anhaenge.append(MailAnhang(name: u.lastPathComponent, typ: UTType(filenameExtension: u.pathExtension)?.preferredMIMEType ?? "application/octet-stream", daten: d)) } } }
        if !mehr, e.cc.isEmpty { Button("Cc/Bcc") { mehr = true } }
        Spacer(); Button("Abbrechen", role: .cancel) { schliesse() }.keyboardShortcut(.cancelAction); Button("Als Entwurf sichern") { entwurf() }.keyboardShortcut("s").disabled(laeuft)
        Button(laeuft ? "Sendet …" : am == nil ? "Senden" : "Planen") { sende() }.keyboardShortcut(.return).buttonStyle(.borderedProminent).disabled(laeuft || mailAdressen(e.an).isEmpty)
      }
    }.textFieldStyle(.roundedBorder).padding(20).frame(width: 860)
  }
  private func unterschreibe(_ t: String, _ html: String) { feld.ersetze(signatur ?? postfach.signatur(konto), durch: Schreibfeld.text(html) ?? NSAttributedString(string: t, attributes: Schreibfeld.grund)); signatur = t }
  private func acht(_ tag: String) -> Date { alsDatum(tag).flatMap { Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: $0) } ?? Date() }
  private func entwurf() { e.html = feld.html; laeuft = true; fehler = ""; Task { do { try await postfach.legeEntwurf(e, konto: konto, statt: alt); schliesse() } catch { fehler = error.localizedDescription }; laeuft = false } }
  private func sende() {
    e.html = feld.html; laeuft = true; fehler = ""; let sek = Int(stand.einstellung("mailRueckgaengig", "5")) ?? 5
    if !nachfassen.isEmpty { postfach.fasseNach(e, am: nachfassen) }
    if am != nil || sek > 0 {
      let id = postfach.plane(e, konto: konto, zu: zu, am: am ?? Date().addingTimeInterval(Double(sek))); if let alt { Task { await postfach.loesche(alt) } }; schliesse()
      if am == nil { ansicht.ausgang = id; Task { try? await Task.sleep(for: .seconds(Double(sek) + 0.2)); if ansicht.ausgang == id { ansicht.ausgang = nil }; await postfach.sendeFaellige(); if !postfach.fehler.isEmpty { ansicht.meldung = postfach.fehler } } }
      return
    }
    Task { do { try await postfach.sende(e, konto: konto, zu: zu); if let alt { await postfach.loesche(alt) }; schliesse(); if !postfach.fehler.isEmpty { ansicht.meldung = postfach.fehler } } catch { fehler = error.localizedDescription }; laeuft = false }
  }
}
private struct KontoBogen: View {
  @State var k: MailKonto
  @State private var passwort = ""
  @State private var fehler = ""
  @State private var laeuft = false
  @Environment(Postfach.self) private var postfach
  @Environment(\.dismiss) private var zu
  var body: some View {
    Bogen(titel: k.art == "SCHADEN" ? "Schadens-Postfach" : k.art == "ALLGEMEIN" ? "Allgemeines Postfach" : "Weiteres Postfach", knopf: laeuft ? "Prüfe …" : "Prüfen und sichern", gesperrt: laeuft || mailAdressen(k.adresse).isEmpty || passwort.isEmpty || k.imapHost.isEmpty || k.smtpHost.isEmpty, breite: 520, ok: los) {
      Menu("Anbieter übernehmen") { ForEach(mailAnbieter) { a in Button(a.id) { k.imapHost = a.imap; k.imapPort = 993; k.imapSicherheit = .ssl; k.smtpHost = a.smtp; k.smtpPort = a.smtpPort; k.smtpSicherheit = a.sicherheit } } }
      TextField("E-Mail-Adresse", text: $k.adresse); SecureField("Passwort", text: $passwort); TextField("Absendername", text: $k.name); TextField("Benutzername (falls abweichend)", text: $k.benutzer)
      Section("Posteingang (IMAP)") { TextField("Server", text: $k.imapHost); TextField("Port", value: $k.imapPort, format: .number.grouping(.never)); sicherheit($k.imapSicherheit) }
      Section("Versand (SMTP)") { TextField("Server", text: $k.smtpHost); TextField("Port", value: $k.smtpPort, format: .number.grouping(.never)); sicherheit($k.smtpSicherheit) }
      TextField("Signatur", text: $k.signatur, axis: .vertical).lineLimit(3...8)
      if !fehler.isEmpty { Text(fehler).foregroundStyle(Farbe.rot.farbe) }
      Text("Das Passwort liegt nur im Schlüsselbund dieses Macs, Mails werden nicht in die Cloud geladen.").font(.caption).foregroundStyle(.secondary)
    }.frame(maxHeight: 720)
  }
  private func sicherheit(_ s: Binding<Sicherheit>) -> some View { Picker("Verschlüsselung", selection: s) { Text("SSL/TLS").tag(Sicherheit.ssl); Text("STARTTLS").tag(Sicherheit.starttls) } }
  private func los() {
    laeuft = true; fehler = ""
    Task { do { try await postfach.speichere(k, passwort: passwort); Schluesselbund.merke(passwort, "postfach-" + k.art); zu(); await postfach.rufeAb() } catch { fehler = error.localizedDescription }; laeuft = false }
  }
}
