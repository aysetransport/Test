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
  var body: some View {
    @Bindable var ansicht = ansicht
    let k = postfach.konten.contains { $0.art == konto } ? konto : postfach.konten.first?.art ?? "", l = postfach.mails(k, ordner, suche: ansicht.suche)
    Group {
      if postfach.konten.isEmpty {
        ContentUnavailableView { Label("Noch kein Postfach eingerichtet", systemImage: "envelope") } description: { Text("Mails bleiben auf diesem Mac. Das Passwort liegt nur im Schlüsselbund.") } actions: { Button("Postfach einrichten …") { ansicht.oeffneBogen { KontoBogen(k: MailKonto(art: "SCHADEN")) } } }.frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        Geteilt {
          VStack(spacing: 0) {
            HStack {
              if postfach.konten.count > 1 { Picker("Postfach", selection: Binding(get: { k }, set: { konto = $0; ordner = "INBOX"; ansicht.satz = nil })) { ForEach(postfach.konten) { Text($0.adresse).tag($0.art) } }.labelsHidden() }
              Picker("Ordner", selection: $ordner) { ForEach(postfach.ordner(k)) { o in Text(name(o) + (postfach.ungelesen(k, o.pfad) > 0 ? " (\(postfach.ungelesen(k, o.pfad)))" : "")).tag(o.pfad) } }.labelsHidden()
            }.padding(10)
            if !postfach.fehler.isEmpty { Text(postfach.fehler).font(.caption).foregroundStyle(Farbe.rot.farbe).padding(.horizontal, 10) }
            List(selection: $ansicht.satz) {
              ForEach(l) { m in
                let z = postfach.zuordnung(m), wo = stand.satz("faelle", z.fallId).map { "Fall " + $0.text("fallnummer") } ?? stand.firma(z.firmaId)?.text("name") ?? ""
                HStack(alignment: .top, spacing: 6) {
                  Circle().fill(m.gelesen ? .clear : Color.accentColor).frame(width: 8, height: 8).padding(.top, 6).accessibilityLabel(m.gelesen ? "gelesen" : "ungelesen")
                  VStack(alignment: .leading, spacing: 2) {
                    HStack { Text(m.eingehend ? (m.vonName.isEmpty ? m.von : m.vonName) : "An: " + m.an).fontWeight(m.gelesen ? .regular : .semibold).lineLimit(1); Spacer(); if m.markiert { Image(systemName: "star.fill").foregroundStyle(Farbe.gelb.farbe).accessibilityLabel("markiert") }; Text(zeitText(m.zeitpunkt)).font(.caption).foregroundStyle(.secondary) }
                    Text(m.betreff.isEmpty ? "(ohne Betreff)" : m.betreff).lineLimit(1); if !wo.isEmpty { Text(wo).font(.caption).modifier(Ampel(farbe: .blau)) }
                  }
                }.padding(.vertical, 2).tag(m.id)
              }
            }.overlay { if l.isEmpty { Leer(titel: postfach.laeuft ? "Lädt …" : "Keine E-Mails", bild: "envelope").allowsHitTesting(false) } }
          }
        } rechts: { if let m = ansicht.satz.flatMap(postfach.mail) { MailDetail(m: m).id(m.id) } else { Leer(titel: "Keine E-Mail ausgewählt", bild: "envelope") } }
        .searchable(text: $ansicht.suche, prompt: "Betreff, Absender, Text")
      }
    }
    .navigationTitle("Postfach")
    .onChange(of: ordner) { ansicht.satz = nil; Task { await postfach.rufeAb(auch: (k, ordner)) } }
    .toolbar {
      Menu {
        ForEach(postfach.konten) { k in Button("\(k.adresse) bearbeiten …") { ansicht.oeffneBogen { KontoBogen(k: k) } }; Button("\(k.adresse) entfernen …", role: .destructive) { ansicht.frage("Postfach von diesem Mac entfernen?", "Die Mails bleiben beim Anbieter, nur die Kopie auf diesem Mac wird gelöscht.", "Entfernen") { postfach.entferne(k); Schluesselbund.merke("", "postfach-" + k.art); ansicht.satz = nil } } }
        ForEach(["SCHADEN", "ALLGEMEIN"].filter { a in !postfach.konten.contains { $0.art == a } }, id: \.self) { a in Button(a == "SCHADEN" ? "Schadens-Postfach einrichten …" : "Allgemeines Postfach einrichten …") { ansicht.oeffneBogen { KontoBogen(k: MailKonto(art: a)) } } }
      } label: { Label("Postfächer", systemImage: "gearshape") }
      Button("Abrufen", systemImage: "arrow.clockwise") { Task { await postfach.rufeAb(auch: (k, ordner)) } }.disabled(postfach.laeuft || postfach.konten.isEmpty)
      Button("Neue E-Mail", systemImage: "square.and.pencil") { var e = MailEntwurf(); e.text = "\n\n" + postfach.signatur(k); ansicht.oeffneBogen { MailBogen(e: e, konto: k) } }.disabled(postfach.konten.isEmpty)
    }
  }
  private func name(_ o: MailOrdner) -> String { ["INBOX": "Posteingang", "SENT": "Gesendet", "DRAFTS": "Entwürfe", "TRASH": "Papierkorb", "JUNK": "Spam", "ARCHIVE": "Archiv"][o.spezial] ?? o.name }
}

private struct MailDetail: View {
  let m: Mail
  @Environment(Stand.self) private var stand
  @Environment(Ansicht.self) private var ansicht
  @Environment(Postfach.self) private var postfach
  @State private var inhalt: MailInhalt?
  @State private var formatiert = true
  var body: some View {
    let z = postfach.zuordnung(m)
    VStack(alignment: .leading, spacing: 8) {
      Text(m.betreff.isEmpty ? "(ohne Betreff)" : m.betreff).font(.title3.weight(.semibold)).textSelection(.enabled)
      Text("Von: \(m.vonName.isEmpty ? m.von : "\(m.vonName) <\(m.von)>")\nAn: \(m.an)" + (m.cc.isEmpty ? "" : "\nCc: \(m.cc)") + "\n\(zeitText(m.zeitpunkt))").font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
      HStack {
        if let f = stand.satz("faelle", z.fallId) { Button("Fall \(f.text("fallnummer")) · \(stand.anzeigeName(f))") { ansicht.zeige(.faelle, f.id) }.buttonStyle(.link) } else if let f = stand.firma(z.firmaId) { Button(stand.voll(f)) { ansicht.zeige(.firmen, f.id) }.buttonStyle(.link) } else { Text("Nicht zugeordnet").foregroundStyle(.secondary) }
        Button("Zuordnen …") { ansicht.oeffneBogen { Zuordnen(m: m) } }
        if m.eingehend, z.fallId.isEmpty { Button("Neuer Schadensfall …") { neuerFall() } }
      }
      if let a = inhalt?.anhaenge.filter({ !$0.inline }), !a.isEmpty { ScrollView(.horizontal) { HStack { ForEach(a.indices, id: \.self) { i in Menu(a[i].name) { Button("Öffnen") { ansicht.oeffne(a[i].name, a[i].daten) }; Button("Sichern unter …") { ansicht.sichere(a[i].name, UTType(filenameExtension: (a[i].name as NSString).pathExtension) ?? .data) { a[i].daten } } }.fixedSize() } } } }
      if inhalt?.html.isEmpty == false { Picker("Darstellung", selection: $formatiert) { Text("Formatiert").tag(true); Text("Nur Text").tag(false) }.pickerStyle(.segmented).labelsHidden().fixedSize() }
      Divider()
      if formatiert, let h = inhalt?.html, !h.isEmpty { MailHtml(html: h) } else { ScrollView { Text(m.text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) } }
    }.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .task { inhalt = postfach.inhalt(m); if !m.gelesen { await postfach.setze(m, gelesen: true) } }
    .safeAreaInset(edge: .bottom) {
      HStack {
        Button("Papierkorb", systemImage: "trash") { Task { await postfach.loesche(m); if postfach.mail(m.id) == nil { ansicht.satz = nil } } }
        Menu("Verschieben") { ForEach(postfach.ordner(m.konto).filter { $0.pfad != m.ordner }) { o in Button(o.name) { Task { await postfach.verschiebe(m, nach: o.pfad); if postfach.mail(m.id) == nil { ansicht.satz = nil } } } } }.fixedSize()
        Button(m.markiert ? "Markierung entfernen" : "Markieren") { Task { await postfach.setze(m, markiert: !m.markiert) } }; Button("Ungelesen") { Task { await postfach.setze(m, gelesen: false); ansicht.satz = nil } }
        Spacer(); Button("Weiterleiten …") { weiter() }; Button("Allen antworten …") { antworte(true) }; Button("Antworten …") { antworte(false) }.buttonStyle(.borderedProminent)
      }.padding(12).background(.bar)
    }
  }
  private func antworte(_ alle: Bool) { ansicht.oeffneBogen { MailBogen(e: postfach.antwort(auf: m, alle: alle), konto: m.konto, zu: postfach.zuordnung(m)) } }
  private func weiter() {
    var e = MailEntwurf(); e.betreff = "Fwd: " + m.betreff; e.text = "\n\n\(postfach.signatur(m.konto))\n\n---------- Weitergeleitet ----------\nVon: \(m.von)\nAm: \(zeitText(m.zeitpunkt))\nBetreff: \(m.betreff)\n\n\(m.text)"; e.anhaenge = inhalt?.anhaenge.filter { !$0.inline } ?? []
    ansicht.oeffneBogen { MailBogen(e: e, konto: m.konto) }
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
private struct Zuordnen: View {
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
  @Environment(Postfach.self) private var postfach
  @Environment(Ansicht.self) private var ansicht
  @Environment(\.dismiss) private var schliesse
  @State private var laeuft = false
  @State private var fehler = ""
  @State private var mehr = false
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack { Text("E-Mail").font(.headline); Spacer(); Text("von \(postfach.konten.first { $0.art == konto }?.adresse ?? "")").foregroundStyle(.secondary) }
      TextField("An", text: $e.an); if mehr || !e.cc.isEmpty { TextField("Cc", text: $e.cc); TextField("Bcc", text: $e.bcc) }
      TextField("Betreff", text: $e.betreff); TextEditor(text: $e.text).font(.body).frame(minHeight: 280).overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary)).accessibilityLabel("Text der E-Mail")
      ForEach(e.anhaenge.indices, id: \.self) { i in HStack { Label(e.anhaenge[i].name, systemImage: "paperclip"); Button("Entfernen") { e.anhaenge.remove(at: i) }.buttonStyle(.link) } }
      if !fehler.isEmpty { Text(fehler).foregroundStyle(Farbe.rot.farbe) }
      HStack {
        Button("Datei anhängen …", systemImage: "paperclip") { for u in waehleDateien() { if let d = try? Data(contentsOf: u) { e.anhaenge.append(MailAnhang(name: u.lastPathComponent, typ: UTType(filenameExtension: u.pathExtension)?.preferredMIMEType ?? "application/octet-stream", daten: d)) } } }
        if !mehr, e.cc.isEmpty { Button("Cc/Bcc") { mehr = true } }
        Spacer(); Button("Abbrechen", role: .cancel) { schliesse() }.keyboardShortcut(.cancelAction)
        Button(laeuft ? "Sendet …" : "Senden") { sende() }.buttonStyle(.borderedProminent).disabled(laeuft || mailAdressen(e.an).isEmpty)
      }
    }.textFieldStyle(.roundedBorder).padding(20).frame(width: 720)
  }
  private func sende() {
    laeuft = true; fehler = ""
    Task { do { try await postfach.sende(e, konto: konto, zu: zu); schliesse(); if !postfach.fehler.isEmpty { ansicht.meldung = postfach.fehler } } catch { fehler = error.localizedDescription }; laeuft = false }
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
    Bogen(titel: k.art == "SCHADEN" ? "Schadens-Postfach" : "Allgemeines Postfach", knopf: laeuft ? "Prüfe …" : "Prüfen und sichern", gesperrt: laeuft || mailAdressen(k.adresse).isEmpty || passwort.isEmpty || k.imapHost.isEmpty || k.smtpHost.isEmpty, breite: 520, ok: los) {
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
