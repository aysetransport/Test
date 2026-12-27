'use strict';
// Erfundener Betrieb (Touren, Personal, Zeiten, Fuhrpark, Schäden) und was die Web-App daraus rechnet – für paritaet.js.
// Läuft in der Seite der Web-App; alle Daten liegen im Jahr 2025, damit das Ergebnis nicht vom heutigen Tag abhängt.
function betriebsdaten() {
  const T = [], tage = ['2025-03-03', '2025-03-04', '2025-03-05', '2025-03-06', '2025-03-07', '2025-03-10', '2025-04-14', '2025-04-15'];
  const tour = (n, tag, x) => T.push({ id: 't' + String(n).padStart(7, '0'), firmaId: '', datum: tag, reihenfolge: n, status: 'ERLEDIGT', kennzeichen: 'RS-AT 100', fahrerId: 'm0000001', beifahrerIds: '', auftraggeberId: 'f0000001', auftraggeber: 'Möbel Krause', einsatzart: 'Lieferung', ...x });
  let n = 0;
  for (const t of tage) { tour(++n, t, { tourNr: 'K' + n, beifahrerIds: 'm0000002' }); tour(++n, t, { kennzeichen: 'RS AT 200', fahrerId: 'm0000003', einsatzart: 'Montage', name: n % 4 ? '' : 'Hamburg', uhrzeit: '06:30' }); }
  tour(++n, '2025-03-04', { kennzeichen: 'RS-AT 100', fahrerId: 'm0000001', auftraggeberId: '', auftraggeber: 'Einmal & Co', einsatzart: '' });
  tour(++n, '2025-03-05', { status: 'STORNIERT' }); tour(++n, '2025-03-06', { kennzeichen: '' }); tour(++n, '2025-03-07', { fahrerId: 'name:Aushilfe Kurt', kennzeichen: 'XX-YY 1' });
  Object.assign(T[0], { belegId: 'r0000001' }); Object.assign(T[1], { belegId: 'r0000001' }); Object.assign(T[2], { belegId: 'r0000001' }); Object.assign(T[3], { belegId: 'r0000002' });
  Object.assign(T[4], { notiz: 'Klingel links', kundeName: 'Frau Öz' });
  const pos = c => JSON.stringify([{ bez: 'Touren', einheit: '', menge: 1, einzelCent: c }]), beleg = (id, art, status, datum, cent, x) => ({ id, firmaId: 'f0000001', art, status, nummer: 'R-' + id.slice(-3), datum, faelligAm: datum, mwstProzent: 19, bezahltCent: 0, mahnstufe: 0, bezug: '', positionen: pos(cent), ...x });
  const zeit = (id, m, datum, beginn, ende, pauseMin, x) => ({ id, firmaId: '', mitarbeiterId: m, datum, beginn, ende, pauseMin, art: 'ARBEIT', quelle: 'ERFASST', ...x });
  return {
    auftraggeber: [{ id: 'f0000001', name: 'Möbel Krause', rechtsform: 'GmbH', fahrerHinweis: 'Rampe 3' }, { id: 'f0000002', name: 'Lager AG' }],
    adressen: [{ id: 'ad000001', firmaId: 'f0000001', art: 'HAUPTSITZ', strasse: 'Haupt 1', plz: '47803', ort: 'Krefeld' }],
    preise: [{ id: 'p0000001', firmaId: 'f0000001', bezeichnung: 'Lieferung', betragCent: 45000, einheit: 'pro Tour' }, { id: 'p0000002', firmaId: 'f0000001', bezeichnung: 'Lieferung', betragCent: 48000, einheit: 'pro Tour', gueltigAb: '2025-04-01' },
      { id: 'p0000003', firmaId: 'f0000001', bezeichnung: 'Montage', betragCent: 52050 }, { id: 'p0000004', firmaId: 'f0000001', bezeichnung: 'Hamburg', betragCent: 99900 }],
    einsatzarten: [{ id: 'e0000001', name: 'Lieferung', beifahrer: 1 }, { id: 'e0000002', name: 'Montage', beifahrer: 1, monteurNoetig: true }],
    touren: T,
    stopps: [{ id: 's0000001', firmaId: '', tourId: 't0000005', reihenfolge: 1, art: 'LIEFERUNG', kundeName: 'Öz', adresse: 'Weg 1, 47803 Krefeld', zeitfenster: '8-10', kundeTelefon: '0151 1', betragCent: 12345 }, { id: 's0000002', firmaId: '', tourId: 't0000005', reihenfolge: 2, art: 'ABHOLUNG', notiz: 'Altgerät 📦' }],
    belege: [beleg('r0000001', 'RECHNUNG', 'OFFEN', '2025-03-31', 160001), beleg('r0000002', 'RECHNUNG', 'BEZAHLT', '2025-03-31', 100000, { bezahltCent: 119000, bezahltAm: '2025-04-10' }), beleg('r0000003', 'GUTSCHRIFT', 'OFFEN', '2025-04-02', 10001, { bezug: 'r0000001' }),
      beleg('r0000004', 'RECHNUNG', 'OFFEN', '2025-04-30', 300001, { firmaId: 'f0000002', leistungVon: '2025-02-20', leistungBis: '2025-04-05' }), beleg('r0000005', 'RECHNUNG', 'STORNIERT', '2025-03-15', 777700), beleg('r0000006', 'RECHNUNG', 'ENTWURF', '2025-03-15', 888800)],
    mitarbeiter: [{ id: 'm0000001', name: 'Ali Demir', rolle: 'FAHRER', telefon: '0151 2', wochenstunden: 40, stundenlohnCent: 1500, urlaubstage: 28, fuehrerschein: 'B', aktiv: true }, { id: 'm0000002', name: 'Ben Öztürk', rolle: 'BEIFAHRER', wochenstunden: 20, stundenlohnCent: 1200, aktiv: true },
      { id: 'm0000003', name: 'Cem Yıldız', rolle: 'BEIDES', monteur: true, tagessatzCent: 18000, nichtBei: 'Andere, Möbel Krause', aktiv: true }, { id: 'm0000004', name: 'Dora Weg', aktiv: false, austritt: '2024-12-31' }],
    personaleintraege: [{ id: 'pe000001', firmaId: '', mitarbeiterId: 'm0000001', art: 'LOHN', datum: '2025-03-01', bruttoCent: 260000, nettoCent: 180000 }, { id: 'pe000002', firmaId: '', mitarbeiterId: 'm0000002', art: 'LOHN', datum: '2025-03-01', bruttoCent: 104000, nettoCent: 80000, kostenCent: 126000 }],
    abwesenheiten: [{ id: 'ab000001', firmaId: '', mitarbeiterId: 'm0000001', von: '2025-04-16', bis: '2025-04-25', grund: 'Urlaub' }, { id: 'ab000002', firmaId: '', mitarbeiterId: 'm0000002', von: '2025-03-10', bis: '2025-03-10', grund: 'Krank' }, { id: 'ab000003', firmaId: '', mitarbeiterId: 'm0000002', von: '2025-12-29', bis: '2026-01-02', grund: 'Urlaub (bezahlt)' }],
    fahrzeuge: [{ id: 'z0000001', firmaId: '', kennzeichen: 'RS-AT 100', status: 'AKTIV', zgg: 7490, leasingRateCent: 50000, aliase: 'RSAT 1' }, { id: 'z0000002', firmaId: '', kennzeichen: 'RS-AT 200', status: 'WERKSTATT', zgg: 3500 }],
    fahrzeugeintraege: [{ id: 'fe000001', firmaId: '', fahrzeugId: 'z0000001', art: 'TANKEN', datum: '2025-03-03', kmStand: 10000, betragCent: 12000, menge: 8000 }, { id: 'fe000002', firmaId: '', fahrzeugId: 'z0000001', art: 'TANKEN', datum: '2025-03-10', kmStand: 10800, betragCent: 13500, menge: 9000 },
      { id: 'fe000003', firmaId: '', fahrzeugId: 'z0000001', art: 'TANKEN', datum: '2025-04-14', kmStand: 11500, betragCent: 21000, menge: 14000 }, { id: 'fe000004', firmaId: '', fahrzeugId: 'z0000001', art: 'REPARATUR', datum: '2025-04-15', betragCent: 33333 }],
    faelle: [{ id: 'fa000001', fallnummer: '2025-0001', status: 'BEI_VERSICHERUNG', tourId: 't0000001', forderungCent: 90000, schadensdatum: '2025-03-03', meldedatum: '2025-03-05', auftraggeber: 'Möbel Krause', auftraggeberUuid: 'f0000001', schadensart: 'WARE' },
      { id: 'fa000002', fallnummer: '2025-0007', status: 'ERLEDIGT', tourId: 't0000004', forderungCent: 20000, vergleichCent: 15000, schadensdatum: '2025-03-04', meldedatum: '2025-03-04', auftraggeber: 'Möbel Krause' }, { id: 'fa000003', fallnummer: '2025-0003', status: 'ABGELEHNT', tourId: 't0000002', forderungCent: 5000, schadensdatum: '2025-03-03', meldedatum: '2025-03-03' }],
    zeiten: [zeit('ze000001', 'm0000001', '2025-03-03', '06:00', '17:30', 45), zeit('ze000002', 'm0000001', '2025-03-04', '03:30', '14:00', 30), zeit('ze000003', 'm0000001', '2025-03-05', '20:00', '04:30', 0), zeit('ze000004', 'm0000001', '2025-03-06', '08:00', '12:00', 0), zeit('ze000005', 'm0000001', '2025-03-06', '12:30', '17:00', 0),
      zeit('ze000006', 'm0000001', '2025-03-09', '08:00', '12:00', 0), zeit('ze000007', 'm0000001', '2025-03-07', '07:00', '16:00', 30, { quelle: 'PLAN' }), zeit('ze000008', 'm0000002', '2025-03-10', '07:00', '12:00', 0), ...['17', '18', '19', '20', '21'].map((t, i) => zeit('ze00001' + i, 'm0000002', '2025-03-' + t, '07:00', '17:45', 45))],
    lager: [{ id: 'l0000001', firmaId: 'f0000002', artikel: 'Sofa', status: 'EINGELAGERT', eingang: '2025-02-10', satzCent: 3001 }, { id: 'l0000002', firmaId: 'f0000002', artikel: 'Tisch', status: 'AUSGELAGERT', eingang: '2025-03-05', ausgang: '2025-03-20', satzCent: 4500, abgerechnetBis: '2025-03-09' }],
  };
}
const tankbons = ['ARAL Tankstelle\nMusterweg 1\nBeleg-Nr. 4711/22\nDiesel 45,67 l\nSUMME EUR 71,23\nMwSt 19% 11,37\nkm-Stand: 123456\nRS-AT 100', 'STAR\n*Zp 04 80,91 1\n*Zp 05 10,00 l\nGesamtbetrag 145,46 EUR', 'Rastplatz\nQuittung 99\n12,00'];
/** In der Seite der Web-App auszuführen. */
function betriebAuswerten(tabellen, bons) {
  Object.assign(S.einstellungen, { bundesland: 'NW', kosten: { gemein: '5', selbstbeteiligung: '500' }, arbeitstageWoche: 5 }); S.einstellungen.finanzAb = '';
  for (const [t, l] of Object.entries(tabellen)) for (const d of l) merke(t, { ...d });
  const von = '2025-01-01', bis = '2025-12-31', t = alle('touren'), ma = alle('mitarbeiter'), wert = r => [r.erloes, r.personal, r.fahrzeug, r.schaeden, r.gemein, r.db];
  return {
    ergebnis: Object.fromEntries(t.map(x => [x.id, wert(tourRechnung(x))])),
    zeilen: belegZeilen().map(z => [z.datum, z.betrag]), preis: Object.fromEntries(t.map(x => [x.id, S.auftraggeber[x.auftraggeberId] ? (preisFuerTour(preiseZum(x.auftraggeberId, x.datum), x) || {}).id || '' : ''])),
    hash: Object.fromEntries(t.map(x => [x.id, tourHash(x)])), hinweise: Object.fromEntries(t.map(x => [x.id, tourHinweise(x).map(h => h[1])])),
    ma: Object.fromEntries(ma.map(m => { const a = maAuswertung(m, von, bis), u = urlaubskonto(m, '2025'); return [m.id, [a.touren, a.tage, a.fahrtage, a.urlaub, a.krank, a.kostenCent, a.schaeden.length, u.genommen]]; })),
    zeit: Object.fromEntries(['2025-03', '2025-04'].flatMap(mo => ma.map(m => { const z = zeitMonat(m, mo); return [m.id + '|' + mo, { zahlen: [z.summe, z.soll, z.ueber, z.sonntag, z.feiertag, z.nacht, z.arbeitstage, z.entwuerfe, z.ohneZeit, z.verstoesse, z.vmaTage, z.lohn, z.wochenUeber48.length], hinweise: z.tage.flatMap(x => x.hinweise.map(h => x.datum + ' ' + h[1])) }]; }))),
    feiertage: Object.fromEntries(['NW', 'BY', 'SN', 'BE'].map(l => [l, feiertage(2025, l)])),
    lager: alle('lager').map(x => { const g = lagergeld(x, '2025-03-01', '2025-03-31'); return [x.id, g.tage, g.cent]; }),
    tanken: bons.map(b => { const r = tankbelegLesen(b); return [r.betragCent, r.liter, r.kz, r.km, r.ort, r.nr, r.unsicher.slice().sort()]; }),
  };
}
if (typeof module !== 'undefined') module.exports = { betriebsdaten, tankbons, betriebAuswerten };
