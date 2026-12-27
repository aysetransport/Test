import CoreGraphics
import Foundation

// E-Rechnungen lesen (XRechnung/ZUGFeRD als CII oder UBL) und ZUGFeRD-PDF schreiben – wie eRechnungLesen() und zugferdPdf() in web/index.html.

public struct ERechnung: Identifiable, Sendable {
  public struct Partei: Sendable { public var name = "", strasse = "", plz = "", ort = "", ustId = "" }
  public struct Posten: Sendable { public var bez = "", menge = "", einheit = "", preis = "", summe = "" }
  public let id = UUID()
  public var format = "", nummer = "", gutschrift = false, datum = "", faellig = "", iban = "", referenz = "", verkaeufer = Partei(), kaeufer = Partei(), posten: [Posten] = [], netto = 0, steuer = 0, brutto = 0, offen = 0
  /// Steuersatz aus den Summen
  public var mwst: Double { netto == 0 ? 19 : (Double(steuer) / Double(netto) * 100).rounded() }
}
private func cent(_ t: String) -> Int { rundeCent((Double(t) ?? 0) * 100) }

/// Liest eine XML-Datei oder ein PDF mit eingebetteter E-Rechnung.
public func eRechnungLesen(_ daten: Data) throws -> ERechnung {
  guard daten.starts(with: Data("%PDF".utf8)) else { return try eRechnungLesen(xml: daten) }
  guard let xml = pdfAnhaenge(daten).first(where: { $0.name.lowercased().hasSuffix(".xml") })?.daten else { throw CloudFehler("In diesem PDF steckt keine E-Rechnung (kein ZUGFeRD/Factur-X)") }
  return try eRechnungLesen(xml: xml)
}
func eRechnungLesen(xml: Data) throws -> ERechnung {
  // Keine externen Entitäten: Die Datei kommt von außen und darf nichts nachladen.
  guard let doc = try? XMLDocument(data: xml, options: [.nodeLoadExternalEntitiesNever]), doc.dtd == nil, let wurzel = doc.rootElement() else { throw CloudFehler("Keine gültige XML-Datei") }
  func alle(_ el: XMLElement?, _ n: String) -> [XMLElement] {
    (el?.children ?? []).compactMap { $0 as? XMLElement }.flatMap { ($0.localName == n ? [$0] : []) + alle($0, n) }
  }
  func eins(_ el: XMLElement?, _ pfad: String...) -> XMLElement? { pfad.reduce(el) { e, n in alle(e, n).first } }
  func text(_ el: XMLElement?) -> String { el?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
  func datum(_ e: XMLElement?) -> String { treffer(text(e).replacingOccurrences(of: "-", with: ""), "^(\\d{4})(\\d{2})(\\d{2})").map { "\($0[1])-\($0[2])-\($0[3])" } ?? "" }
  var r = ERechnung()
  switch wurzel.localName ?? "" {
  case "CrossIndustryInvoice":
    let partei = { (n: String) -> ERechnung.Partei in
      let p = eins(wurzel, n)
      return .init(name: text(eins(p, "Name")), strasse: text(eins(p, "LineOne")), plz: text(eins(p, "PostcodeCode")), ort: text(eins(p, "CityName")), ustId: text(alle(p, "ID").first { $0.attribute(forName: "schemeID")?.stringValue == "VA" }))
    }
    let s = eins(wurzel, "SpecifiedTradeSettlementHeaderMonetarySummation"), kopf = eins(wurzel, "ExchangedDocument")
    r.format = "CII (XRechnung/ZUGFeRD)"; r.nummer = text(eins(kopf, "ID")); r.gutschrift = text(eins(kopf, "TypeCode")) == "381"
    r.datum = datum(eins(kopf, "IssueDateTime", "DateTimeString")); r.faellig = datum(eins(wurzel, "DueDateDateTime", "DateTimeString"))
    r.verkaeufer = partei("SellerTradeParty"); r.kaeufer = partei("BuyerTradeParty"); r.referenz = text(eins(wurzel, "BuyerReference")); r.iban = text(eins(wurzel, "IBANID"))
    r.posten = alle(wurzel, "IncludedSupplyChainTradeLineItem").map { .init(bez: text(eins($0, "SpecifiedTradeProduct", "Name")), menge: text(eins($0, "BilledQuantity")), einheit: eins($0, "BilledQuantity")?.attribute(forName: "unitCode")?.stringValue ?? "",
      preis: text(eins($0, "NetPriceProductTradePrice", "ChargeAmount")), summe: text(eins($0, "LineTotalAmount"))) }
    r.netto = cent(text(eins(s, "TaxBasisTotalAmount"))); r.steuer = cent(text(eins(s, "TaxTotalAmount"))); r.brutto = cent(text(eins(s, "GrandTotalAmount"))); r.offen = cent(text(eins(s, "DuePayableAmount")))
  case let art where art == "Invoice" || art == "CreditNote":
    let gs = art == "CreditNote", s = eins(wurzel, "LegalMonetaryTotal")
    let partei = { (n: String) -> ERechnung.Partei in
      let p = eins(wurzel, n, "Party"), name = text(eins(p, "PartyLegalEntity", "RegistrationName"))
      return .init(name: name.isEmpty ? text(eins(p, "PartyName", "Name")) : name, strasse: text(eins(p, "StreetName")), plz: text(eins(p, "PostalZone")), ort: text(eins(p, "CityName")), ustId: text(eins(p, "PartyTaxScheme", "CompanyID")))
    }
    r.format = "UBL (XRechnung)"; r.nummer = text((wurzel.children ?? []).compactMap { $0 as? XMLElement }.first { $0.localName == "ID" }); r.gutschrift = gs
    r.datum = datum(eins(wurzel, "IssueDate")); r.faellig = datum(eins(wurzel, "DueDate")); r.verkaeufer = partei("AccountingSupplierParty"); r.kaeufer = partei("AccountingCustomerParty")
    r.referenz = text(eins(wurzel, "BuyerReference")); r.iban = text(eins(wurzel, "PayeeFinancialAccount", "ID"))
    r.posten = alle(wurzel, gs ? "CreditNoteLine" : "InvoiceLine").map { .init(bez: text(eins($0, "Item", "Name")), menge: text(eins($0, gs ? "CreditedQuantity" : "InvoicedQuantity")), preis: text(eins($0, "Price", "PriceAmount")), summe: text(eins($0, "LineExtensionAmount"))) }
    r.netto = cent(text(eins(s, "TaxExclusiveAmount"))); r.steuer = cent(text(eins(wurzel, "TaxTotal", "TaxAmount"))); r.brutto = cent(text(eins(s, "TaxInclusiveAmount"))); r.offen = cent(text(eins(s, "PayableAmount")))
  default: throw CloudFehler("Unbekanntes Format – erwartet XRechnung oder ZUGFeRD (CII bzw. UBL)")
  }
  return r
}

/// In ein PDF eingebettete Dateien.
public func pdfAnhaenge(_ daten: Data) -> [(name: String, daten: Data)] {
  guard let p = CGDataProvider(data: daten as CFData), let doc = CGPDFDocument(p), let kat = doc.catalog else { return [] }
  var r: [(String, Data)] = []
  func dict(_ d: CGPDFDictionaryRef, _ k: String) -> CGPDFDictionaryRef? { var x: CGPDFDictionaryRef?; return CGPDFDictionaryGetDictionary(d, k, &x) ? x : nil }
  func ast(_ d: CGPDFDictionaryRef, _ tiefe: Int) {
    guard tiefe < 20 else { return }
    var l: CGPDFArrayRef?
    if CGPDFDictionaryGetArray(d, "Kids", &l), let l { for i in 0..<CGPDFArrayGetCount(l) { var k: CGPDFDictionaryRef?; if CGPDFArrayGetDictionary(l, i, &k), let k { ast(k, tiefe + 1) } } }
    if CGPDFDictionaryGetArray(d, "Names", &l), let l {
      for i in stride(from: 1, to: CGPDFArrayGetCount(l), by: 2) {
        var f: CGPDFDictionaryRef?, s: CGPDFStreamRef?, n: CGPDFStringRef?, format = CGPDFDataFormat.raw
        guard CGPDFArrayGetDictionary(l, i, &f), let f, let ef = dict(f, "EF"), CGPDFDictionaryGetStream(ef, "F", &s) || CGPDFDictionaryGetStream(ef, "UF", &s), let s, let inhalt = CGPDFStreamCopyData(s, &format) else { continue }
        let name = CGPDFDictionaryGetString(f, "UF", &n) || CGPDFDictionaryGetString(f, "F", &n) ? n.flatMap { CGPDFStringCopyTextString($0) as String? } ?? "" : ""
        r.append((name, inhalt as Data))
      }
    }
  }
  if let namen = dict(kat, "Names"), let dateien = dict(namen, "EmbeddedFiles") { ast(dateien, 0) }
  return r
}

/// Kleines sRGB-Farbprofil (ICC v2, Gamma 2,2) – PDF/A verlangt ein eingebettetes Ausgabeprofil.
private func srgbIcc() -> Data {
  func u32(_ v: Int) -> [UInt8] { [24, 16, 8, 0].map { UInt8((v >> $0) & 255) } }
  func f(_ v: Double) -> [UInt8] { u32(Int((v * 65536).rounded())) }
  let s = { (t: String) in Array(t.utf8) }, null = { (n: Int) in [UInt8](repeating: 0, count: n) }
  let xyz = { (x: Double, y: Double, z: Double) in s("XYZ ") + null(4) + f(x) + f(y) + f(z) }, kurve = s("curv") + null(4) + u32(1) + [2, 0x33]
  let tags: [(String, [UInt8])] = [("desc", s("desc") + null(4) + u32(5) + s("sRGB") + null(1 + 4 + 4 + 3 + 67)), ("cprt", s("text") + null(4) + s("Public Domain") + null(1)), ("wtpt", xyz(0.9642, 1, 0.8249)),
    ("rXYZ", xyz(0.4361, 0.2225, 0.0139)), ("gXYZ", xyz(0.3851, 0.7169, 0.0971)), ("bXYZ", xyz(0.1431, 0.0606, 0.7141)), ("rTRC", kurve), ("gTRC", kurve), ("bTRC", kurve)]
  var pos = 132 + tags.count * 12, tabelle: [UInt8] = [], daten: [UInt8] = []
  for (sig, d) in tags { tabelle += s(sig) + u32(pos) + u32(d.count); let voll = d + null((4 - d.count % 4) % 4); daten += voll; pos += voll.count }
  let kopf = u32(pos) + null(4) + u32(0x02100000) + s("mntrRGB XYZ ") + null(12) + s("acsp") + null(28) + f(0.9642) + f(1) + f(0.8249) + null(48)
  return Data(kopf + u32(tags.count) + tabelle + daten)
}

@MainActor public extension Stand {
  /// Macht aus dem PDF eines Belegs eine ZUGFeRD-Rechnung (Profil XRECHNUNG): hängt Metadaten, Farbprofil und die XRechnung
  /// als inkrementelle Aktualisierung an; das Original bleibt unverändert davor.
  func zugferdPdf(_ pdf: Data, _ b: Datensatz) throws -> Data {
    let unbekannt = CloudFehler("PDF-Aufbau unbekannt"), txt = String(data: pdf, encoding: .isoLatin1) ?? ""
    guard let ab = txt.range(of: "trailer", options: .backwards), let wurzel = treffer(String(txt[ab.lowerBound...]), "/Root\\s+(\\d+)\\s+0\\s+R")?[1], let groesse = treffer(String(txt[ab.lowerBound...]), "/Size\\s+(\\d+)").flatMap({ Int($0[1]) }),
      let xref = alleTreffer(txt, "startxref\\s+(\\d+)\\s+%%EOF").last?[1], !txt[ab.lowerBound...].contains("/Encrypt"), treffer(String(txt.prefix(20)), "^%PDF-1\\.\\d\\r?\\n%[\\x80-\\xff]{4}") != nil,
      let r = try? NSRegularExpression(pattern: "(?:^|\\s)\(wurzel) 0 obj\\s*<<(.*?)>>\\s*endobj", options: .dotMatchesLineSeparators), let m = r.firstMatch(in: txt, range: NSRange(txt.startIndex..., in: txt)), let kr = Range(m.range(at: 1), in: txt) else { throw unbekannt }
    let kat = txt[kr].replacingOccurrences(of: "/Version\\s*/1\\.\\d", with: "", options: .regularExpression)
    guard treffer(kat, "/(Names|AF|Metadata|OutputIntents)\\b") == nil else { throw unbekannt }

    let xml = Data(eRechnungXml(b).utf8), icc = srgbIcc(), jetzt = Date(), datei = "xrechnung.xml", titel = "\(b.artName) \(b.nummer)"
    let form = DateFormatter(); form.locale = Locale(identifier: "en_US_POSIX")
    form.dateFormat = "yyyyMMddHHmmss"; var pdfDatum = "D:" + form.string(from: jetzt)
    form.dateFormat = "xxx"; let zone = form.string(from: jetzt); pdfDatum += zone.replacingOccurrences(of: ":", with: "'") + "'"
    form.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"; let isoDatum = form.string(from: jetzt) + zone
    let hex16 = "<FEFF" + titel.utf16.map { String(format: "%04X", $0) }.joined() + ">"
    let felder = [("DocumentFileName", "Name of the embedded XML invoice file"), ("DocumentType", "INVOICE"), ("Version", "The actual version of the XML schema"), ("ConformanceLevel", "The conformance level of the embedded XML data")]
    let xmp = Data("""
    <?xpacket begin="\u{feff}" id="W5M0MpCehiHzreSzNTczkc9d"?>
    <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
    <rdf:Description rdf:about="" xmlns:pdfaid="http://www.aiim.org/pdfa/ns/id/"><pdfaid:part>3</pdfaid:part><pdfaid:conformance>B</pdfaid:conformance></rdf:Description>
    <rdf:Description rdf:about="" xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title><rdf:Alt><rdf:li xml:lang="x-default">\(esc(titel))</rdf:li></rdf:Alt></dc:title></rdf:Description>
    <rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/"><xmp:CreateDate>\(isoDatum)</xmp:CreateDate><xmp:ModifyDate>\(isoDatum)</xmp:ModifyDate><xmp:CreatorTool>Ayse CRM</xmp:CreatorTool></rdf:Description>
    <rdf:Description rdf:about="" xmlns:pdf="http://ns.adobe.com/pdf/1.3/"><pdf:Producer>Ayse CRM</pdf:Producer></rdf:Description>
    <rdf:Description rdf:about="" xmlns:fx="urn:factur-x:pdfa:CrossIndustryDocument:invoice:1p0#"><fx:DocumentType>INVOICE</fx:DocumentType><fx:DocumentFileName>\(datei)</fx:DocumentFileName><fx:Version>3.0</fx:Version><fx:ConformanceLevel>XRECHNUNG</fx:ConformanceLevel></rdf:Description>
    <rdf:Description rdf:about="" xmlns:pdfaExtension="http://www.aiim.org/pdfa/ns/extension/" xmlns:pdfaSchema="http://www.aiim.org/pdfa/ns/schema#" xmlns:pdfaProperty="http://www.aiim.org/pdfa/ns/property#">
    <pdfaExtension:schemas><rdf:Bag><rdf:li rdf:parseType="Resource">
    <pdfaSchema:schema>Factur-X PDFA Extension Schema</pdfaSchema:schema><pdfaSchema:namespaceURI>urn:factur-x:pdfa:CrossIndustryDocument:invoice:1p0#</pdfaSchema:namespaceURI><pdfaSchema:prefix>fx</pdfaSchema:prefix>
    <pdfaSchema:property><rdf:Seq>\(felder.map { "<rdf:li rdf:parseType=\"Resource\"><pdfaProperty:name>\($0.0)</pdfaProperty:name><pdfaProperty:valueType>Text</pdfaProperty:valueType><pdfaProperty:category>external</pdfaProperty:category><pdfaProperty:description>\($0.1)</pdfaProperty:description></rdf:li>" }.joined())</rdf:Seq></pdfaSchema:property>
    </rdf:li></rdf:Bag></pdfaExtension:schemas></rdf:Description>
    </rdf:RDF></x:xmpmeta>
    <?xpacket end="w"?>
    """.utf8)
    let n = (xml: groesse, datei: groesse + 1, xmp: groesse + 2, icc: groesse + 3, info: groesse + 4)
    let strom = { (kopf: String, d: Data) in Data("<<\(kopf) /Length \(d.count)>>\nstream\n".utf8) + d + Data("\nendstream".utf8) }
    let objekte: [(Int, Data)] = [
      (n.xml, strom("/Type /EmbeddedFile /Subtype /text#2Fxml /Params <</ModDate (\(pdfDatum)) /Size \(xml.count)>>", xml)),
      (n.datei, Data("<</Type /Filespec /F (\(datei)) /UF (\(datei)) /Desc (Factur-X/ZUGFeRD XRechnung) /AFRelationship /Alternative /EF <</F \(n.xml) 0 R /UF \(n.xml) 0 R>>>>".utf8)),
      (n.xmp, strom("/Type /Metadata /Subtype /XML", xmp)), (n.icc, strom("/N 3", icc)),
      (n.info, Data("<</Title \(hex16) /Producer (Ayse CRM) /Creator (Ayse CRM) /CreationDate (\(pdfDatum)) /ModDate (\(pdfDatum))>>".utf8)),
      (Int(wurzel) ?? 0, (("<<" + kat.trimmingCharacters(in: .whitespacesAndNewlines)).data(using: .isoLatin1) ?? Data()) + Data(" /Version /1.7 /Metadata \(n.xmp) 0 R /AF [\(n.datei) 0 R] /Names <</EmbeddedFiles <</Names [(\(datei)) \(n.datei) 0 R]>>>> /OutputIntents [<</Type /OutputIntent /S /GTS_PDFA1 /OutputConditionIdentifier (sRGB) /Info (sRGB IEC61966-2.1) /DestOutputProfile \(n.icc) 0 R>>]>>".utf8))]
    var alles = Data(pdf), lage: [(Int, Int)] = []
    alles[7] = 0x37 // PDF/A-3 setzt PDF 1.7 voraus (gleiche Länge, alle Positionen bleiben)
    if alles.last != 10 { alles.append(10) }
    for (nr, inhalt) in objekte { lage.append((nr, alles.count)); alles += Data("\(nr) 0 obj\n".utf8) + inhalt + Data("\nendobj\n".utf8) }
    let kennung = UUID().uuidString.replacingOccurrences(of: "-", with: ""), start = alles.count
    alles += Data(("xref\n" + lage.sorted { $0.0 < $1.0 }.map { "\($0.0) 1\n\(String(format: "%010d", $0.1)) 00000 n \n" }.joined()).utf8)
    alles += Data("trailer\n<</Size \(n.info + 1) /Root \(wurzel) 0 R /Info \(n.info) 0 R /Prev \(xref) /ID [<\(kennung)> <\(kennung)>]>>\nstartxref\n\(start)\n%%EOF\n".utf8)
    return alles
  }
}
