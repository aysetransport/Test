import Foundation

// Druckfassung und E-Rechnung. Zeichengleich mit belegHtml() und eRechnungXml() in web/index.html (Test: paritaet.json) –
// der Kunde bekommt dasselbe Dokument, egal aus welcher App.

private let maskiert: [Character: String] = ["&": "&amp;", "<": "&lt;", ">": "&gt;", "\"": "&quot;", "'": "&#39;"]
private func esc(_ s: String) -> String { s.reduce(into: "") { $0 += maskiert[$1] ?? String($1) } }
private func mitFaellig(_ s: String, _ b: Datensatz) -> String {
  guard let r = s.range(of: "{FAELLIG}") else { return s }
  return s.replacingCharacters(in: r, with: datumText(b.text("faelligAm")))
}
private func passt(_ s: String, _ muster: String) -> Bool { s.range(of: muster, options: [.regularExpression, .caseInsensitive]) != nil }
private func plzOrt(_ t: String) -> (plz: String, ort: String) {
  let s = t.trimmingCharacters(in: .whitespaces)
  guard passt(s, "^\\d{4,5}\\s+.+$") else { return ("", s) }
  let teile = s.split(maxSplits: 1, whereSeparator: \.isWhitespace)
  return (String(teile[0]), teile[1].trimmingCharacters(in: .whitespaces))
}
private let hinweisElektronisch = "Dieses Dokument wurde elektronisch erstellt und ist ohne Unterschrift und Stempel gültig."

@MainActor public extension Stand {
  func belegHtml(_ b: Datensatz) -> String {
    let fid = b.text("firmaId"), f = firma(fid) ?? Datensatz([:]), adr = rechnungsAdresse(fid), s = b.summen, kto = bankverbindung(fid), k = rechnungsKontakt(fid)
    let rd = { (n: String) in esc(self.einstellung(n)) }
    let absatz = { (t: String) in esc(mitFaellig(t, b)).replacingOccurrences(of: "\n", with: "<br>") }
    let zeile = { (l: String, w: String) in "<tr><td>\(l)</td><td>\(w)</td></tr>" }
    let zeilen = b.positionen.enumerated().map { i, p in
      "<tr><td>\(i + 1)</td><td>\(esc(p.bez))\(p.einheit.isEmpty ? "" : "<br><small>\(esc(p.einheit))</small>")</td>\n    <td class=\"r\">\(zahlText(p.menge).replacingOccurrences(of: ".", with: ","))</td><td class=\"r\">\(geld(p.einzelCent))</td><td class=\"r\">\(geld(p.summe))</td></tr>"
    }.joined()
    let zr = b.art == "ANGEBOT" ? nil : leistungszeitraum(b), alt = beleg(b.text("korrekturVon")), bezug = beleg(b.text("bezug"))
    let frist = b.art == "RECHNUNG" ? zeile("Fällig am:", datumText(b.text("faelligAm")))
      : b.art == "GUTSCHRIFT" ? bezug.map { zeile("Zu Rechnung:", "\(esc($0.nummer)) vom \(datumText($0.text("datum")))") } ?? ""
      : zeile("Gültig bis:", datumText(b.text("faelligAm")))
    let gf = einstellung("geschaeftsfuehrer")
    let unterschrift = b.text("unterzeichner") == "GF" && !gf.isEmpty ? "\(esc(gf))<br>Geschäftsführer<br>" : einstellung("bearbeiter").isEmpty ? "" : rd("bearbeiter") + "<br>"
    let bezahlt = b.cent("bezahltCent")
    return """
    <!doctype html><html lang="de"><head><meta charset="utf-8"><title>\(b.artName) \(esc(b.nummer))</title><style>
        @page{size:A4;margin:15mm 0 12mm}@page:first{margin-top:0}body{font:10.5pt/1.45 Arial,Helvetica,sans-serif;color:#111;margin:0}.seite{padding:20mm 20mm 30mm 25mm;position:relative;min-height:235mm}
        .absender{font-size:7.5pt;border-bottom:1px solid #999;display:inline-block;margin-top:27mm}.empf{margin-top:3mm;height:30mm}
        .info{position:absolute;top:50mm;right:20mm;font-size:9.5pt}.info td{padding:0 0 0 8px}h1{font-size:14pt;margin:18mm 0 6mm}
        table.pos{width:100%;border-collapse:collapse;margin:6mm 0}table.pos th{text-align:left;border-bottom:1.5px solid #111;padding:4px}table.pos td{border-bottom:1px solid #ddd;padding:4px;vertical-align:top}table.pos tr,.summe,.schluss{break-inside:avoid}h1{break-after:avoid}
        .r{text-align:right}.summe td{padding:2px 4px}.summe .b{font-weight:bold;border-top:1.5px solid #111}
        .fuss{position:absolute;bottom:10mm;left:25mm;right:20mm;font-size:7.5pt;color:#444;border-top:1px solid #999;padding-top:2mm;display:flex;gap:10mm}
        .kopf{position:absolute;top:12mm;right:20mm;text-align:right;font-weight:bold;font-size:13pt}</style></head><body><div class="seite">
        <div class="kopf">\(rd("name"))</div>
        <div class="absender">\(esc(["name", "strasse", "plzOrt"].map { einstellung($0) }.filter { !$0.isEmpty }.joined(separator: " · ")))</div>
        <div class="empf">\(esc(firma(fid) == nil ? "" : firmaName(fid)))<br>\(k.map { "z. Hd. \(esc($0.text("name")))<br>" } ?? "")\(adr.map { esc($0.text("strasse")) + "<br>" + esc([$0.text("plz"), $0.text("ort")].filter { !$0.isEmpty }.joined(separator: " ")) } ?? "")</div>
        <table class="info">\(zeile("\(b.artName)-Nr.:", esc(b.nummer)))\(zeile("Datum:", datumText(b.text("datum"))))
          \(f.text("kundennummer").isEmpty ? "" : zeile("Kunden-Nr.:", esc(f.text("kundennummer"))))\(f.text("ustId").isEmpty ? "" : zeile("Ihre USt-IdNr.:", esc(f.text("ustId"))))
          \(zr.map { zeile("Leistungszeitraum:", datumText($0.von) + ($0.bis != $0.von ? " – " + datumText($0.bis) : "")) } ?? "")
          \(alt.map { zeile("Ersetzt Rechnung:", "\(esc($0.nummer)) vom \(datumText($0.text("datum")))") } ?? "")
          \(frist)</table>
        <h1>\(b.status == "STORNIERT" ? "Storno – " : "")\(b.text("korrekturVon").isEmpty ? b.artName : "Korrigierte Rechnung") \(esc(b.nummer))</h1>
        <p>\(k.map { "Guten Tag \(esc($0.text("name")))," } ?? "Sehr geehrte Damen und Herren,")</p><p>\(absatz(b.text("einleitung")))</p>
        <table class="pos"><thead><tr><th>Pos.</th><th>Leistung</th><th class="r">Menge</th><th class="r">Einzelpreis</th><th class="r">Gesamt</th></tr></thead><tbody>\(zeilen)</tbody></table>
        <table class="summe" style="margin-left:auto"><tr><td>Summe netto</td><td class="r">\(geld(s.netto))</td></tr><tr><td>zzgl. \(zahlText(b.mwstProzent)) % MwSt.</td><td class="r">\(geld(s.mwst))</td></tr>
          <tr class="b"><td class="b">Gesamtbetrag</td><td class="r b">\(geld(s.brutto))</td></tr>\(bezahlt == 0 ? "" : "<tr><td>bereits bezahlt</td><td class=\"r\">\(geld(bezahlt))</td></tr><tr class=\"b\"><td class=\"b\">offen</td><td class=\"r b\">\(geld(offen(b)))</td></tr>")</table>
        <div class="schluss"><p>\(absatz(b.text("schluss")))</p><p>Mit freundlichen Grüßen<br>\(unterschrift)\(rd("name"))</p></div>
        <p style="font-size:8.5pt;color:#555;margin-top:6mm">\(hinweisElektronisch)</p>
        <div class="fuss"><div>\(rd("name"))<br>\(rd("strasse"))<br>\(rd("plzOrt"))</div><div>\(einstellung("telefon").isEmpty ? "" : "Tel. \(rd("telefon"))<br>")\(rd("email"))</div>
          <div>\(gf.isEmpty ? "" : "Geschäftsführer: \(esc(gf))<br>")\(einstellung("steuer").isEmpty ? "" : "St.-Nr. \(rd("steuer"))<br>")\(einstellung("ustId").isEmpty ? "" : "USt-IdNr. \(rd("ustId"))")</div><div>\(esc(kto.bank))<br>\(kto.iban.isEmpty ? "" : "IBAN \(esc(kto.iban))")<br>\(kto.bic.isEmpty ? "" : "BIC \(esc(kto.bic))")</div>
          \(einstellung("fuss").isEmpty ? "" : "<div>\(rd("fuss"))</div>")</div></div></body></html>
    """
  }
  func dateiname(_ b: Datensatz) -> String {
    "\(b.artName)_\(b.nummer)_\(firma(b.text("firmaId"))?.text("name") ?? "")".replacingOccurrences(of: "[\\s/:]+", with: "_", options: .regularExpression)
  }

  private func kaeuferMail(_ fid: String) -> String {
    [firma(fid)?.text("eRechnungEmail"), rechnungsKontakt(fid, mitMail: true)?.text("email"), firma(fid)?.text("email")].compactMap { $0 }.first { !$0.isEmpty } ?? ""
  }

  /// Fehlende Pflichtangaben für eine gültige XRechnung (leer = alles da).
  func eRechnungLuecken(_ b: Datensatz) -> [String] {
    let fid = b.text("firmaId"), adr = rechnungsAdresse(fid)
    let pruefungen: [(Bool, String)] = [
      (einstellung("name").isEmpty, "Eigene Firmendaten: Firmenname"),
      (einstellung("strasse").isEmpty || plzOrt(einstellung("plzOrt")).plz.isEmpty, "Eigene Firmendaten: Straße, PLZ und Ort"),
      (einstellung("ustId").isEmpty && einstellung("steuer").isEmpty, "Eigene Firmendaten: USt-IdNr. oder Steuernummer"),
      (einstellung("email").isEmpty, "Eigene Firmendaten: E-Mail"),
      (einstellung("telefon").isEmpty, "Eigene Firmendaten: Telefon"),
      (bankverbindung(fid).iban.isEmpty, "Bankverbindung (IBAN)"),
      (firma(fid)?.text("name").isEmpty ?? true, "Firma des Kunden"),
      (["strasse", "plz", "ort"].contains { adr?.text($0).isEmpty ?? true }, "Rechnungsadresse des Kunden (Straße, PLZ, Ort)"),
      (kaeuferMail(fid).isEmpty, "E-Mail des Kunden für E-Rechnungen"),
      (b.positionen.isEmpty, "Mindestens eine Position"),
    ]
    return pruefungen.filter(\.0).map(\.1)
  }

  /// XRechnung 3.0 (CII) für Rechnungen und Gutschriften.
  func eRechnungXml(_ b: Datensatz) -> String {
    let fid = b.text("firmaId"), f = firma(fid) ?? Datensatz([:]), adr = rechnungsAdresse(fid) ?? Datensatz([:]), kto = bankverbindung(fid), s = b.summen, eigen = plzOrt(einstellung("plzOrt"))
    let satz = zahlText(b.mwstProzent), kat = b.mwstProzent > 0 ? "S" : "E"
    let rd = { (n: String) in esc(self.einstellung(n)) }
    let betrag = { (c: Int) in (c < 0 ? "-" : "") + "\(abs(c) / 100)." + String(format: "%02d", abs(c) % 100) }
    let tag = { (iso: String) in iso.replacingOccurrences(of: "-", with: "") }
    let d = { (iso: String) in "<udt:DateTimeString format=\"102\">\(tag(iso))</udt:DateTimeString>" }
    let ohneLeer = { (t: String) in esc(t.replacingOccurrences(of: "\\s", with: "", options: .regularExpression)) }
    let steuer = { (summen: Summen?) in
      "<ram:ApplicableTradeTax>\(summen.map { "<ram:CalculatedAmount>\(betrag($0.mwst))</ram:CalculatedAmount>" } ?? "")<ram:TypeCode>VAT</ram:TypeCode>\(kat == "E" && summen != nil ? "<ram:ExemptionReason>Steuerfrei</ram:ExemptionReason>" : "")\(summen.map { "<ram:BasisAmount>\(betrag($0.netto))</ram:BasisAmount>" } ?? "")<ram:CategoryCode>\(kat)</ram:CategoryCode><ram:RateApplicablePercent>\(satz)</ram:RateApplicablePercent></ram:ApplicableTradeTax>"
    }
    let einheit = { (t: String) in [("std|stunde|^h$", "HUR"), ("km|kilometer", "KMT"), ("tag", "DAY"), ("monat", "MON"), ("kg|kilo", "KGM"), ("liter|^l$", "LTR")].first { passt(t, $0.0) }?.1 ?? "C62" }
    let zeilen = b.positionen.enumerated().map { i, p in
      """
      <ram:IncludedSupplyChainTradeLineItem><ram:AssociatedDocumentLineDocument><ram:LineID>\(i + 1)</ram:LineID></ram:AssociatedDocumentLineDocument>
      <ram:SpecifiedTradeProduct><ram:Name>\(esc(p.bez.isEmpty ? "Leistung" : p.bez))</ram:Name>\(p.einheit.isEmpty ? "" : "<ram:Description>\(esc(p.einheit))</ram:Description>")</ram:SpecifiedTradeProduct>
      <ram:SpecifiedLineTradeAgreement><ram:NetPriceProductTradePrice><ram:ChargeAmount>\(betrag(abs(p.einzelCent)))</ram:ChargeAmount></ram:NetPriceProductTradePrice></ram:SpecifiedLineTradeAgreement>
      <ram:SpecifiedLineTradeDelivery><ram:BilledQuantity unitCode="\(einheit(p.einheit))">\(zahlText(p.einzelCent < 0 ? -p.menge : p.menge))</ram:BilledQuantity></ram:SpecifiedLineTradeDelivery>
      <ram:SpecifiedLineTradeSettlement>\(steuer(nil))<ram:SpecifiedTradeSettlementLineMonetarySummation><ram:LineTotalAmount>\(betrag(p.summe))</ram:LineTotalAmount></ram:SpecifiedTradeSettlementLineMonetarySummation></ram:SpecifiedLineTradeSettlement></ram:IncludedSupplyChainTradeLineItem>
      """
    }.joined(separator: "\n")
    let zr = leistungszeitraum(b), bezug = (b.art == "GUTSCHRIFT" ? beleg(b.text("bezug")) : nil) ?? beleg(b.text("korrekturVon")), bezahlt = min(b.cent("bezahltCent"), s.brutto)
    let referenz = [f.text("leitwegId"), b.text("bestellnummer"), f.text("kundennummer")].first { !$0.isEmpty } ?? b.nummer
    let mwstNr = { (id: String, schema: String) in id.isEmpty ? "" : "<ram:SpecifiedTaxRegistration><ram:ID schemeID=\"\(schema)\">\(id)</ram:ID></ram:SpecifiedTaxRegistration>" }
    let faellig = b.text("faelligAm")
    return """
    <?xml version="1.0" encoding="UTF-8"?>
    <rsm:CrossIndustryInvoice xmlns:rsm="urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100" xmlns:ram="urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100" xmlns:qdt="urn:un:unece:uncefact:data:standard:QualifiedDataType:100" xmlns:udt="urn:un:unece:uncefact:data:standard:UnqualifiedDataType:100">
    <rsm:ExchangedDocumentContext><ram:BusinessProcessSpecifiedDocumentContextParameter><ram:ID>urn:fdc:peppol.eu:2017:poacc:billing:01:1.0</ram:ID></ram:BusinessProcessSpecifiedDocumentContextParameter>
    <ram:GuidelineSpecifiedDocumentContextParameter><ram:ID>urn:cen.eu:en16931:2017#compliant#urn:xeinkauf.de:kosit:xrechnung_3.0</ram:ID></ram:GuidelineSpecifiedDocumentContextParameter></rsm:ExchangedDocumentContext>
    <rsm:ExchangedDocument><ram:ID>\(esc(b.nummer))</ram:ID><ram:TypeCode>\(b.art == "GUTSCHRIFT" ? 381 : b.text("korrekturVon").isEmpty ? 380 : 384)</ram:TypeCode><ram:IssueDateTime>\(d(b.text("datum")))</ram:IssueDateTime>\(b.text("einleitung").isEmpty ? "" : "<ram:IncludedNote><ram:Content>\(esc(mitFaellig(b.text("einleitung"), b)))</ram:Content></ram:IncludedNote>")</rsm:ExchangedDocument>
    <rsm:SupplyChainTradeTransaction>
    \(zeilen)
    <ram:ApplicableHeaderTradeAgreement><ram:BuyerReference>\(esc(referenz))</ram:BuyerReference>
    <ram:SellerTradeParty><ram:Name>\(rd("name"))</ram:Name><ram:DefinedTradeContact><ram:PersonName>\(esc(einstellung("bearbeiter", einstellung("name"))))</ram:PersonName><ram:TelephoneUniversalCommunication><ram:CompleteNumber>\(rd("telefon"))</ram:CompleteNumber></ram:TelephoneUniversalCommunication><ram:EmailURIUniversalCommunication><ram:URIID>\(rd("email"))</ram:URIID></ram:EmailURIUniversalCommunication></ram:DefinedTradeContact>
    <ram:PostalTradeAddress><ram:PostcodeCode>\(esc(eigen.plz))</ram:PostcodeCode><ram:LineOne>\(rd("strasse"))</ram:LineOne><ram:CityName>\(esc(eigen.ort))</ram:CityName><ram:CountryID>DE</ram:CountryID></ram:PostalTradeAddress>
    <ram:URIUniversalCommunication><ram:URIID schemeID="EM">\(rd("email"))</ram:URIID></ram:URIUniversalCommunication>
    \(mwstNr(ohneLeer(einstellung("ustId")), "VA"))\(mwstNr(rd("steuer"), "FC"))</ram:SellerTradeParty>
    <ram:BuyerTradeParty><ram:Name>\(esc(firmaName(fid)))</ram:Name><ram:PostalTradeAddress><ram:PostcodeCode>\(esc(adr.text("plz")))</ram:PostcodeCode><ram:LineOne>\(esc(adr.text("strasse")))</ram:LineOne><ram:CityName>\(esc(adr.text("ort")))</ram:CityName><ram:CountryID>DE</ram:CountryID></ram:PostalTradeAddress>
    <ram:URIUniversalCommunication><ram:URIID schemeID="EM">\(esc(kaeuferMail(fid)))</ram:URIID></ram:URIUniversalCommunication>\(mwstNr(ohneLeer(f.text("ustId")), "VA"))</ram:BuyerTradeParty>
    \(b.text("bestellnummer").isEmpty ? "" : "<ram:BuyerOrderReferencedDocument><ram:IssuerAssignedID>\(esc(b.text("bestellnummer")))</ram:IssuerAssignedID></ram:BuyerOrderReferencedDocument>")</ram:ApplicableHeaderTradeAgreement>
    <ram:ApplicableHeaderTradeDelivery>\(zr != nil ? "" : "<ram:ActualDeliverySupplyChainEvent><ram:OccurrenceDateTime>\(d(b.text("datum")))</ram:OccurrenceDateTime></ram:ActualDeliverySupplyChainEvent>")</ram:ApplicableHeaderTradeDelivery>
    <ram:ApplicableHeaderTradeSettlement><ram:InvoiceCurrencyCode>EUR</ram:InvoiceCurrencyCode>
    <ram:SpecifiedTradeSettlementPaymentMeans><ram:TypeCode>58</ram:TypeCode><ram:PayeePartyCreditorFinancialAccount><ram:IBANID>\(ohneLeer(kto.iban))</ram:IBANID><ram:AccountName>\(rd("name"))</ram:AccountName></ram:PayeePartyCreditorFinancialAccount>\(kto.bic.isEmpty ? "" : "<ram:PayeeSpecifiedCreditorFinancialInstitution><ram:BICID>\(ohneLeer(kto.bic))</ram:BICID></ram:PayeeSpecifiedCreditorFinancialInstitution>")</ram:SpecifiedTradeSettlementPaymentMeans>
    \(steuer(s))
    \(zr.map { "<ram:BillingSpecifiedPeriod><ram:StartDateTime>\(d($0.von))</ram:StartDateTime><ram:EndDateTime>\(d($0.bis))</ram:EndDateTime></ram:BillingSpecifiedPeriod>" } ?? "")
    <ram:SpecifiedTradePaymentTerms><ram:Description>\(b.art == "GUTSCHRIFT" ? "Gutschrift" : "Zahlbar ohne Abzug bis " + datumText(faellig))</ram:Description>\(faellig.isEmpty ? "" : "<ram:DueDateDateTime>\(d(faellig))</ram:DueDateDateTime>")</ram:SpecifiedTradePaymentTerms>
    <ram:SpecifiedTradeSettlementHeaderMonetarySummation><ram:LineTotalAmount>\(betrag(s.netto))</ram:LineTotalAmount><ram:TaxBasisTotalAmount>\(betrag(s.netto))</ram:TaxBasisTotalAmount><ram:TaxTotalAmount currencyID="EUR">\(betrag(s.mwst))</ram:TaxTotalAmount><ram:GrandTotalAmount>\(betrag(s.brutto))</ram:GrandTotalAmount><ram:TotalPrepaidAmount>\(betrag(bezahlt))</ram:TotalPrepaidAmount><ram:DuePayableAmount>\(betrag(s.brutto - bezahlt))</ram:DuePayableAmount></ram:SpecifiedTradeSettlementHeaderMonetarySummation>
    \(bezug.map { "<ram:InvoiceReferencedDocument><ram:IssuerAssignedID>\(esc($0.nummer))</ram:IssuerAssignedID><ram:FormattedIssueDateTime><qdt:DateTimeString format=\"102\">\(tag($0.text("datum")))</qdt:DateTimeString></ram:FormattedIssueDateTime></ram:InvoiceReferencedDocument>" } ?? "")</ram:ApplicableHeaderTradeSettlement>
    </rsm:SupplyChainTradeTransaction>
    </rsm:CrossIndustryInvoice>

    """
  }
}
