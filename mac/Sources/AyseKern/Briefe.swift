import Foundation

public enum BriefAn: Hashable, Sendable { case frei, firma(String), person(String) }
/// Briefvorlagen; {FELDER} werden ersetzt. an: FIRMA, MITARBEITER oder FREI
public struct Briefvorlage: Identifiable, Sendable { public let id: String, titel: String, an: String, betreff: String, text: String }
private let vorlagen: [Briefvorlage] = [
  .init(id: "FREI", titel: "Freier Brief", an: "FREI", betreff: "", text: ""),
  .init(id: "URLAUB", titel: "Urlaubsbestätigung", an: "MITARBEITER", betreff: "Bestätigung Ihres Urlaubs", text: "hiermit bestätigen wir Ihren Urlaub vom {VON} bis einschließlich {BIS} ({TAGE} Arbeitstage).\n\nIhr verbleibender Urlaubsanspruch für {JAHR} beträgt danach {REST} Tage.\n\nWir wünschen Ihnen eine erholsame Zeit."),
  .init(id: "BESCHAEFTIGUNG", titel: "Beschäftigungsbescheinigung", an: "MITARBEITER", betreff: "Bescheinigung über das Beschäftigungsverhältnis", text: "hiermit bestätigen wir, dass {NAME}{GEBURT} seit dem {EINTRITT} in unserem Unternehmen als {ROLLE} ({ANSTELLUNG}{STUNDEN}) beschäftigt ist.\n\nDas Arbeitsverhältnis ist ungekündigt.\n\nDiese Bescheinigung wird auf Wunsch des Mitarbeiters zur Vorlage bei Behörden, Vermietern oder Banken ausgestellt."),
  .init(id: "FAHRERKARTE", titel: "Aufforderung Fahrerkarte auslesen", an: "MITARBEITER", betreff: "Auslesen Ihrer Fahrerkarte", text: "Ihre Fahrerkarte muss nach den gesetzlichen Vorgaben spätestens alle 28 Tage ausgelesen werden.\n\nBitte bringen Sie Ihre Fahrerkarte bis zum {FRIST} im Büro vorbei bzw. lesen Sie sie am Kartenleser aus.\n\nVielen Dank."),
  .init(id: "FRISTEN", titel: "Fristen und Nachweise", an: "MITARBEITER", betreff: "Anstehende Fristen und Nachweise", text: "bei Ihnen stehen folgende Nachweise und Termine an:\n\n{FRISTEN}\n\nBitte legen Sie die Unterlagen rechtzeitig im Büro vor bzw. sprechen Sie uns für einen Termin an.\n\nVielen Dank."),
  .init(id: "AUFTRAG", titel: "Auftragsbestätigung", an: "FIRMA", betreff: "Auftragsbestätigung", text: "vielen Dank für Ihren Auftrag. Hiermit bestätigen wir:\n\nLeistung: [Leistung]\nTermin: [Datum, Uhrzeit]\nOrt: [Adresse]\n\nEs gelten die vereinbarten Konditionen:\n{PREISE}\n\nBei Fragen erreichen Sie uns jederzeit."),
  .init(id: "PREISE", titel: "Preisanpassung", an: "FIRMA", betreff: "Anpassung unserer Preise zum [Datum]", text: "aufgrund gestiegener Kosten für Kraftstoff, Maut und Personal passen wir unsere Preise zum [Datum] wie folgt an:\n\n{PREISE}\n\nWir danken für Ihr Verständnis und freuen uns auf die weitere Zusammenarbeit."),
  .init(id: "MAHNUNG", titel: "Mahnung (Rechnung)", an: "FIRMA", betreff: "{STUFE}: Rechnung {NR} vom {RDATUM}", text: "unsere Rechnung {NR} vom {RDATUM} über {BETRAG} war am {FAELLIG} fällig. Bis heute ist der Betrag von {OFFEN} nicht bei uns eingegangen.\n\nBitte überweisen Sie den offenen Betrag bis zum {FRIST} auf unser unten genanntes Konto. Sollte sich Ihre Zahlung mit diesem Schreiben überschnitten haben, betrachten Sie es bitte als gegenstandslos."),
  .init(id: "ABMAHNUNG", titel: "Abmahnung", an: "MITARBEITER", betreff: "Abmahnung", text: "hiermit mahnen wir Sie wegen des folgenden Verhaltens ab:\n\n{VORFALL}\n\nDamit haben Sie gegen Ihre Pflichten aus dem Arbeitsvertrag verstoßen, nämlich [welche Pflicht, z. B. pünktlicher Arbeitsbeginn, Lenk- und Ruhezeiten, Weisung vom …].\n\nWir fordern Sie auf, dieses Verhalten künftig zu unterlassen und Ihre arbeitsvertraglichen Pflichten einzuhalten. Im Wiederholungsfall müssen Sie mit weiteren arbeitsrechtlichen Maßnahmen bis hin zur Kündigung des Arbeitsverhältnisses rechnen.\n\nEine Kopie dieses Schreibens nehmen wir zu Ihrer Personalakte. Sie können dazu eine Gegendarstellung abgeben, die ebenfalls zur Personalakte genommen wird."),
  .init(id: "KUENDIGUNG", titel: "Kündigung (Arbeitsverhältnis)", an: "MITARBEITER", betreff: "Kündigung Ihres Arbeitsverhältnisses", text: "hiermit kündigen wir das mit Ihnen bestehende Arbeitsverhältnis ordentlich und fristgerecht zum [Datum], hilfsweise zum nächstmöglichen Termin.\n\nBitte geben Sie bis zu Ihrem letzten Arbeitstag alle Arbeitsmittel zurück (Schlüssel, Tankkarte, Arbeitskleidung, Unterlagen). Ihr restlicher Urlaubsanspruch für {JAHR} beträgt {REST} Tage.\n\nSie sind verpflichtet, sich spätestens drei Monate vor Beendigung des Arbeitsverhältnisses persönlich bei der Agentur für Arbeit arbeitsuchend zu melden; liegen zwischen Kenntnis und Beendigung weniger als drei Monate, innerhalb von drei Tagen (§ 38 Abs. 1 SGB III). Eine verspätete Meldung kann zu Nachteilen beim Arbeitslosengeld führen.\n\nFür Ihre Mitarbeit bedanken wir uns."),
  .init(id: "KUENDIGUNG_AUFTRAG", titel: "Beendigung der Zusammenarbeit", an: "FIRMA", betreff: "Beendigung unseres Rahmenvertrags", text: "hiermit kündigen wir den Rahmenvertrag vom [Datum] fristgerecht zum [Datum].\n\nBis dahin führen wir alle vereinbarten Touren wie gewohnt aus.\n\nWir bedanken uns für die bisherige Zusammenarbeit."),
]
public let briefHinweise = ["KUENDIGUNG": "Kündigung nur auf Papier mit Originalunterschrift (§ 623 BGB) – nicht per E-Mail, Fax oder WhatsApp. Persönlich übergeben und den Empfang unten quittieren lassen.", "ABMAHNUNG": "Vorfall konkret beschreiben (Datum, Uhrzeit, was genau). Persönlich übergeben und den Empfang quittieren lassen."]

@MainActor public extension Stand {
  // shortcut: eigene Vorlagen liegen wie in der Web-App nur auf diesem Gerät, bei Bedarf als Cloud-Tabelle führen
  var eigeneVorlagen: [String: [String]] {
    get { (try? JSONDecoder().decode([String: [String]].self, from: Data(einstellung("briefVorlagen").utf8))) ?? [:] }
    set { einstellungen["briefVorlagen"] = (try? JSONEncoder().encode(newValue)).map { String(decoding: $0, as: UTF8.self) } ?? "" }
  }
  var briefVorlagen: [Briefvorlage] { vorlagen + eigeneVorlagen.sorted { $0.value[0] < $1.value[0] }.map { .init(id: $0.key, titel: $0.value[0], an: "FREI", betreff: $0.value[1], text: $0.value[2]) } }
  func merkeVorlage(betreff: String, text: String) -> String { let k = "EIGEN_" + kennung().prefix(8); eigeneVorlagen[k] = ["★ " + (betreff.isEmpty ? "Eigene Vorlage" : betreff), betreff, text]; return k }

  func anschrift(_ an: BriefAn) -> [String] {
    switch an {
    case .frei: return []
    case .firma(let id): guard let f = firma(id) else { return [] }; let a = rechnungsAdresse(id), k = ersterKontakt(id); return [voll(f), k.map { "z. Hd. " + $0.text("name") } ?? "", a?.text("strasse") ?? "", a.map { zeile([$0.text("plz"), $0.text("ort")], " ") } ?? ""].filter { !$0.isEmpty }
    case .person(let id): guard let m = mitarbeiter(id) else { return [] }; return [m.text("name")] + m.text("adresse").components(separatedBy: "\n").filter { !$0.isEmpty }
    }
  }
  private func ersterKontakt(_ id: String) -> Datensatz? { vonFirma("ansprechpartner", id).min { deutsch($0.text("name"), $1.text("name")) } }
  func briefMail(_ an: BriefAn) -> String { switch an { case .frei: ""; case .firma(let id): vonFirma("ansprechpartner", id).map { $0.text("email") }.first { !$0.isEmpty } ?? firma(id)?.text("email") ?? ""; case .person(let id): mitarbeiter(id)?.text("email") ?? "" } }
  func unterschrift(chef: Bool) -> String { let gf = einstellung("geschaeftsfuehrer"); return zeile([chef ? (gf.isEmpty ? "" : gf + "\nGeschäftsführer") : einstellung("bearbeiter"), einstellung("name")], "\n") }
  /// Fertiger Brief aus einer Vorlage mit Anrede und Gruß.
  func brief(_ v: String, an: BriefAn, abwesenheit: Datensatz? = nil, eintrag: Datensatz? = nil, werte: [String: String] = [:]) -> Schreiben {
    let v = briefVorlagen.first { $0.id == v } ?? vorlagen[0]; var f: Datensatz?, m: Datensatz?; switch an { case .firma(let id): f = firma(id); case .person(let id): m = mitarbeiter(id); case .frei: break }
    let abw = abwesenheit ?? m.flatMap { abwesenheiten($0.id).last { grundArt($0.text("grund")) == "Urlaub" && max($0.text("bis"), $0.text("von")) >= heute() } }, bis = abw.map { max($0.text("bis"), $0.text("von")) } ?? "", jahr = String((abw?.text("von") ?? heute()).prefix(4))
    var w: [String: String] = ["STUFE": "Mahnung", "NR": "[Rechnungsnummer]", "RDATUM": "[Datum]", "BETRAG": "[Betrag]", "FAELLIG": "[Fälligkeit]", "OFFEN": "[offener Betrag]"]
    w["NAME"] = m?.text("name") ?? f?.text("name") ?? ""; w["JAHR"] = jahr; w["FRIST"] = datumText(plusTage(heute(), 7))
    w["VON"] = abw.map { datumText($0.text("von")) } ?? "[von]"; w["BIS"] = abw == nil ? "[bis]" : datumText(bis); w["TAGE"] = abw.map { "\(arbeitstage($0.text("von"), bis))" } ?? "[Tage]"
    w["REST"] = m.map { "\(urlaubskonto($0, jahr: jahr).rest)" } ?? "[Rest]"
    let geburt = m?.text("geburtstag") ?? "", eintritt = m?.text("eintritt") ?? ""
    w["GEBURT"] = geburt.isEmpty ? "" : ", geboren am \(datumText(geburt)),"; w["EINTRITT"] = eintritt.isEmpty ? "[Eintritt]" : datumText(eintritt)
    w["ROLLE"] = m.map { maRollen.wort($0.text("rolle")).l } ?? ""; w["ANSTELLUNG"] = m.map { anstellungen.wort($0.text("anstellung")).l } ?? ""; w["STUNDEN"] = m?.zahl("wochenstunden").map { ", \(zahlText($0)) Stunden pro Woche" } ?? ""
    let nachweise: [String] = m.map { fristen(mitarbeiter: $0).map { "– \($0.titel): \(datumText($0.datum))" + ($0.tage < 0 ? " (abgelaufen)" : "") } } ?? ["[Fristen]"]
    w["FRISTEN"] = nachweise.isEmpty ? "– derzeit keine" : nachweise.joined(separator: "\n")
    w["PREISE"] = "[Leistungen und Preise]"; if let f, !vonFirma("preise", f.id).isEmpty { w["PREISE"] = preisliste(f).components(separatedBy: "\n").dropFirst().joined(separator: "\n") }
    w["VORFALL"] = eintrag.map { "Am \(datumText($0.text("datum"))): \($0.text("text"))" } ?? "[Datum, Uhrzeit und was genau vorgefallen ist]"
    w.merge(werte) { $1 }
    let ersetze = { (t: String) -> String in w.reduce(t) { $0.replacingOccurrences(of: "{\($1.key)}", with: $1.value) } }
    let anrede = f.flatMap { ersterKontakt($0.id) }.map { "Guten Tag \($0.text("name"))," } ?? m.map { "Hallo \(vorname($0))," } ?? "Sehr geehrte Damen und Herren,", chef = ["KUENDIGUNG", "ABMAHNUNG", "MAHNUNG", "KUENDIGUNG_AUFTRAG", "PREISE"].contains(v.id)
    return Schreiben(an: briefMail(an), betreff: ersetze(v.betreff), text: "\(anrede)\n\n\(ersetze(v.text))\n\nMit freundlichen Grüßen\n\n\n\(unterschrift(chef: chef))")
  }
  func mahnWerte(_ b: Datensatz) -> [String: String] { ["STUFE": mahnstufen[min(b.cent("mahnstufe"), 3)], "NR": b.nummer, "RDATUM": datumText(b.text("datum")), "BETRAG": geld(b.summen.brutto), "FAELLIG": datumText(b.text("faelligAm")), "OFFEN": geld(offen(b))] }
  /// Der Brief steht danach in der Kontakthistorie der Firma bzw. in der Personalakte.
  func vermerkeBrief(_ s: Schreiben, an: BriefAn, fall: String = "") {
    switch an {
    case .firma(let id): merke("aktivitaeten", Datensatz(["id": .text(kennung()), "firmaId": .text(id), "datum": .text(heute()), "art": .text("SONSTIGES"), "kontakt": .text(""), "text": .text("Brief: \(s.betreff)\n\(s.text.prefix(500))")]))
    case .person(let id): speicherePersonalEintrag(Datensatz(["id": .text(kennung()), "mitarbeiterId": .text(id), "art": .text("SONSTIGES"), "datum": .text(heute()), "text": .text("Brief: " + s.betreff)]))
    case .frei: break
    }
    if !fall.isEmpty { vermerkeFall(fall, "BRIEF", "Brief: " + s.betreff) }
  }
}
