'use strict';
// Erzeugt Tests/AyseTests/paritaet.json: erfundene Belege und was die Web-App (web/index.html) daraus macht.
// Nach Änderungen an Rechnungslogik, Druckvorlage oder E-Rechnung der Web-App neu ausführen:  node mac/Tests/paritaet.js
const fs = require('node:fs'), path = require('node:path');
const { chromium } = require('playwright');
const { starteWebseite } = require('../../cloud/test/mock-server');
const { betriebsdaten, tankbons, betriebAuswerten } = require('./betrieb');

const einstellungen = { name: 'Muster & Söhne Transport', strasse: 'Musterstraße 1', plzOrt: '12345 Musterstadt', telefon: '0123 456789', email: 'info@example.de', steuer: '126/5000/1234', ustId: 'DE 987654321',
  iban: 'DE89 3704 0044 0532 0130 00', bic: 'COBADEFFXXX', bank: 'Musterbank', geschaeftsfuehrer: 'Gerda <Chefin>', bearbeiter: 'Max Mustermann', fuss: 'HRB 1', finanzAb: '2021-01-01' };
const pos = (...l) => JSON.stringify(l.map(([bez, einheit, menge, einzelCent]) => ({ bez, einheit, menge, einzelCent })));
const F = 'f0000001', F2 = 'f0000002';
const beleg = (id, art, status, x) => ({ id, firmaId: F, art, status, nummer: `${art[0]}2026-${id.slice(-4)}`, datum: '2026-11-20', faelligAm: '2099-12-04', mwstProzent: 19, bezahltCent: 0, mahnstufe: 0, bezug: '', notiz: '', einleitung: 'für unsere Leistungen:', schluss: 'Bitte bis {FAELLIG} zahlen.\nDanke & Gruß', ...x });
const tabellen = {
  auftraggeber: [{ id: F, name: 'Möbel "Krause"', rechtsform: 'GmbH', ustId: 'DE 123456789', kundennummer: 'K-100', email: 'post@example.com' }, { id: F2, name: 'Neu', leitwegId: '991-1', rechnungIban: 'DE02 1203 0000 0000 2020 51', eRechnungEmail: 'er@example.com' }],
  adressen: [{ id: 'ad000001', firmaId: F, art: 'HAUPTSITZ', strasse: 'Haupt 1', plz: '47803', ort: 'Krefeld' }, { id: 'ad000002', firmaId: F, art: 'RECHNUNG', strasse: 'Rechnungsweg 2', plz: '47800', ort: 'Krefeld' }],
  ansprechpartner: [{ id: 'c0000001', firmaId: F, name: 'Jana Krüger', thema: 'Buchhaltung', email: 'rechnung@example.com' }],
  belege: [
    beleg('b0000001', 'RECHNUNG', 'OFFEN', { positionen: pos(['Tour Krefeld & <Umgebung>', 'pro Tour', 12, 55025], ['Montage', 'Std', 3.5, 4500]), leistungVon: '2026-11-01', leistungBis: '2026-11-15', bestellnummer: 'B-77', unterzeichner: 'GF' }),
    beleg('b0000002', 'RECHNUNG', 'TEILBEZAHLT', { positionen: pos(['Lieferung', 'km', 0.5, 1999], ['Nachlass', '', 1, -333]), bezahltCent: 300, faelligAm: '2020-01-01', mahnstufe: 2 }),
    beleg('b0000003', 'GUTSCHRIFT', 'OFFEN', { positionen: pos(['Preisnachlass', '', 1, 10000]), bezug: 'b0000001' }),
    beleg('b0000004', 'RECHNUNG', 'STORNIERT', { positionen: pos(['Alt', '', 1, 100000]), ersetztDurch: 'b0000005' }),
    beleg('b0000005', 'RECHNUNG', 'OFFEN', { positionen: pos(['Neu', 'Tage', 1, 90000]), korrekturVon: 'b0000004' }),
    beleg('b0000006', 'GUTSCHRIFT', 'BEZAHLT', { positionen: pos(['Storno', '', 1, 100000]), bezug: 'b0000004' }),
    beleg('b0000007', 'ANGEBOT', 'OFFEN', { positionen: pos(['Umzug', 'pauschal', 1, 123456789]) }),
    beleg('b0000008', 'RECHNUNG', 'BEZAHLT', { firmaId: F2, mwstProzent: 0, positionen: pos(['Steuerfrei', 'Monat', 2, 5050]), bezahltCent: 10100, bezahltAm: '2026-11-25' }),
    beleg('b0000009', 'RECHNUNG', 'OFFEN', { positionen: pos(['Ganz gutgeschrieben', '', 1, 1000]) }),
    beleg('b0000010', 'GUTSCHRIFT', 'OFFEN', { positionen: pos(['Minus geschrieben', '', 1, -1000]), bezug: 'b0000009' }),
    beleg('b0000011', 'RECHNUNG', 'ENTWURF', { positionen: '[]' }),
    beleg('b0000012', 'RECHNUNG', 'BEZAHLT', { datum: '2020-05-05', positionen: pos(['Vor dem Stichtag', '', 1, 5000]), bezahltCent: 5950 }),
  ],
};
const geldTexte = ['1.234,56', '1,234.56', '1234,56 €', '450', '12.50', '1,5', '1.234', '1.234.567', '', 'abc', '1,234', '1,2,3', '12.5.1', ','];
const mengen = ['1.234', '1,5', '1.27', '3', '1.234,5', '-2'];

(async () => {
  const seite = await starteWebseite(path.join(__dirname, '../../web')), browser = await chromium.launch();
  const s = await (await browser.newContext({ serviceWorkers: 'block' })).newPage();
  await s.route('https://**', r => r.abort());
  await s.addInitScript(() => localStorage.setItem('schadensfaelle-v1', JSON.stringify({ nurLokal: true })));
  await s.goto(seite.url); await s.waitForFunction(() => window.__appBereit);
  const web = await s.evaluate(({ einstellungen: e, tabellen, geldTexte, mengen }) => {
    S.einstellungen.rechnung = e; S.einstellungen.bearbeiter = e.bearbeiter; S.einstellungen.finanzAb = e.finanzAb;
    for (const [t, l] of Object.entries(tabellen)) for (const d of l) merke(t, { ...d });
    return {
      belege: Object.fromEntries(alle('belege').map(b => [b.id, { ...belegSummen(b), offen: offenCent(b), umsatz: umsatzNetto(b), marke: belegMarke(b)[0], loeschbar: b.status === 'ENTWURF' || stornoLoeschbar(b), html: belegHtml(b), xml: b.art === 'ANGEBOT' ? '' : eRechnungXml(b), luecken: b.art === 'ANGEBOT' ? [] : eRechnungLuecken(b) }])),
      nummern: ['RECHNUNG', 'ANGEBOT', 'GUTSCHRIFT'].map(a => naechsteBelegNummer(a, 2026)), geld: geldTexte.map(t => [t, geldLesen(t)]), mengen: mengen.map(t => [t, mengeLesen(t)]),
    };
  }, { einstellungen, tabellen, geldTexte, mengen });
  await s.reload(); await s.waitForFunction(() => window.__appBereit); // leerer Stand für den Betrieb
  const betrieb = { tabellen: betriebsdaten(), tankbons };
  betrieb.web = await s.evaluate(`(${betriebAuswerten})(${JSON.stringify(betrieb.tabellen)}, ${JSON.stringify(tankbons)})`);
  await browser.close(); await seite.schliessen();
  fs.writeFileSync(path.join(__dirname, 'AyseTests/betrieb.json'), JSON.stringify(betrieb, null, 1) + '\n');
  fs.writeFileSync(path.join(__dirname, 'AyseTests/paritaet.json'), JSON.stringify({ einstellungen, tabellen, web }, null, 1) + '\n');
  console.log(Object.keys(web.belege).length, 'Belege,', web.nummern.join(' '));
})();
