'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { erstelleUmgebung } = require('./gas-umgebung');

const PIN = 'geheim-2026';
const A = '11111111-1111-4111-8111-111111111111';
const B = '22222222-2222-4222-8222-222222222222';
const V1 = 'aaaaaaaa-0000-4000-8000-000000000001';
const N1 = 'bbbbbbbb-0000-4000-8000-000000000001';

function eingerichtet() {
  const u = erstelleUmgebung();
  u.aufruf('pinFestlegen', PIN);
  u.sync = anfrage => u.aufruf('sync', PIN, anfrage);
  return u;
}
const fall = (id, extra = {}) => ({
  id, fallnummer: '2026-001', kundeName: 'Anna Becker', status: 'NEU', schadensart: 'WARE',
  erstelltAm: '2026-11-10T08:00:00Z', geaendertAm: '2026-11-10T08:00:00Z', ...extra,
});

test('PIN wird beim ersten Verbinden festgelegt und danach verlangt', () => {
  const u = erstelleUmgebung();
  assert.equal(u.aufruf('status').eingerichtet, false);
  assert.throws(() => u.aufruf('anmelden', PIN), /PIN noch nicht festgelegt/);
  assert.throws(() => u.aufruf('pinFestlegen', '1234567'), /mindestens 8 Zeichen/);
  assert.equal(erstelleUmgebung().aufruf('pinFestlegen', '19781978').eingerichtet, true);

  u.aufruf('pinFestlegen', PIN);
  assert.equal(u.aufruf('status').eingerichtet, true);
  assert.throws(() => u.aufruf('pinFestlegen', 'andere-pin'), /bereits eine PIN/);
  assert.throws(() => u.aufruf('anmelden', 'falsch'), /PIN falsch/);
  assert.equal(u.aufruf('anmelden', PIN).rev, 0);
  assert.ok(!JSON.stringify([...u.eigenschaften]).includes(PIN), 'PIN darf nicht im Klartext gespeichert sein');
});

test('nach acht falschen Eingaben ist eine Stunde gesperrt – auch für die richtige PIN', () => {
  const u = eingerichtet();
  for (let i = 0; i < 7; i++) assert.throws(() => u.aufruf('anmelden', 'falsch'), /PIN falsch/);
  u.aufruf('anmelden', PIN); // richtige Eingabe setzt den Zähler zurück
  for (let i = 0; i < 8; i++) assert.throws(() => u.aufruf('anmelden', 'falsch'), /PIN falsch/);
  assert.throws(() => u.aufruf('anmelden', PIN), /GESPERRT/);
  u.zeitVor(59 * 60000);
  assert.throws(() => u.aufruf('anmelden', PIN), /GESPERRT/);
  u.zeitVor(2 * 60000);
  assert.equal(u.aufruf('anmelden', PIN).rev, 0);
});

test('Sperre wird mit jedem weiteren Fehlversuch doppelt so lang; ein PIN-Token arbeitet trotz Sperre weiter', () => {
  const u = eingerichtet();
  const token = u.aufruf('anmelden', PIN).token;
  assert.match(token, /^T:/, 'PIN-Anmeldung liefert ein Sitzungs-Token');
  for (let i = 0; i < 8; i++) assert.throws(() => u.aufruf('anmelden', 'falsch'), /PIN falsch/);
  assert.ok(u.aufruf('sync', token, { seit: 0 }), 'Geräte mit Token sind von der Sperre nicht betroffen');
  u.zeitVor(61 * 60000);
  assert.throws(() => u.aufruf('anmelden', 'falsch'), /PIN falsch/);
  u.zeitVor(119 * 60000);
  assert.throws(() => u.aufruf('anmelden', PIN), /GESPERRT/, 'zweite Sperre: 2 Stunden');
  u.zeitVor(2 * 60000);
  assert.equal(u.aufruf('anmelden', PIN).rev, 0);
  // PIN-Anmeldung abgeschaltet → PIN-Token gilt nicht mehr
  u.eigenschaften.set('PIN_AUS', '1');
  assert.throws(() => u.aufruf('stand', token), /PIN_AUS/);
});

test('viele Benutzer: jeder in einer eigenen Eigenschaft (Google erlaubt höchstens 9 KB je Eigenschaft), alte Liste wird übernommen', () => {
  const u = eingerichtet();
  u.eigenschaften.set('BENUTZER', JSON.stringify({ alt1: { id: 'alt1', login: 'altfahrer', name: 'Alt', rolle: 'FAHRER', version: 1, salz: 's', hash: 'h' } }));
  for (let i = 0; i < 40; i++) u.aufruf('benutzerSpeichern', PIN, { login: 'fahrer' + i, name: 'Fahrer Nummer ' + i, rolle: 'FAHRER', mitarbeiterId: '99999999-0000-4000-8000-' + String(i).padStart(12, '0'), passwort: 'fahrer-' + i + 'xx' });
  const liste = u.aufruf('benutzerListe', PIN);
  assert.equal(liste.length, 41);
  assert.ok(liste.some(b => b.login === 'altfahrer'), 'Benutzer aus der alten Liste bleibt');
  assert.equal(u.eigenschaften.has('BENUTZER'), false, 'alte Sammel-Eigenschaft ist aufgelöst');
  assert.ok([...u.eigenschaften.values()].every(v => v.length < 9000), 'keine Eigenschaft über 9 KB');
  assert.ok(u.aufruf('einloggen', 'fahrer39', 'fahrer-39xx').token);
  u.aufruf('benutzerLoeschen', PIN, liste.find(b => b.login === 'fahrer3').id);
  assert.equal(u.aufruf('benutzerListe', PIN).length, 40);
});

test('unbekannte Funktionen und interne Helfer sind nicht aufrufbar', () => {
  const u = eingerichtet();
  assert.throws(() => u.aufruf('ladeDaten_', PIN), /Unbekannte Funktion/);
  assert.throws(() => u.aufruf('pinZuruecksetzen', PIN), /Unbekannte Funktion/);
  assert.throws(() => u.aufruf('constructor', PIN), /Unbekannte Funktion/);
  assert.equal(u.post('kein json').error !== undefined, true);
});

test('pinZuruecksetzen setzt sofort eine neue PIN (kein Moment ohne PIN) und behält die Daten', () => {
  const u = eingerichtet();
  u.sync({ seit: 0, faelle: [fall(A)] });
  const neu = u.kontext.pinZuruecksetzen();
  assert.equal(u.aufruf('status').eingerichtet, true);
  assert.throws(() => u.aufruf('pinFestlegen', 'fremde-pin-9'), /bereits eine PIN/);
  assert.throws(() => u.aufruf('sync', PIN, { seit: 0 }), /PIN falsch/);
  assert.equal(u.aufruf('sync', neu, { seit: 0 }).faelle.length, 1);
});

test('zwei Geräte vergeben dieselbe Rechnungsnummer: der zweite Entwurf wird umnummeriert, Versendetes und Externes nicht', () => {
  const u = eingerichtet();
  const beleg = (id, extra = {}) => ({ id, firmaId: '', art: 'RECHNUNG', nummer: 'RE2026-0042', datum: '2026-11-10', status: 'ENTWURF', positionen: '[]', mwstProzent: 19, geaendertAm: '2026-11-10T08:00:00Z', ...extra });
  const R1 = 'cccccccc-0000-4000-8000-000000000001', R2 = 'cccccccc-0000-4000-8000-000000000002', R3 = 'cccccccc-0000-4000-8000-000000000003', R4 = 'cccccccc-0000-4000-8000-000000000004';
  u.sync({ seit: 0, belege: [beleg(R1)] });
  const z = u.sync({ seit: 0, belege: [beleg(R2)] });
  const nr = Object.fromEntries(z.belege.map(b => [b.id, b.nummer]));
  assert.deepEqual(nr, { [R1]: 'RE2026-0042', [R2]: 'RE2026-0043' });
  // Das Gerät bearbeitet den Entwurf noch mit der alten Nummer: er behält seine neue
  const b = u.sync({ seit: z.rev, belege: [beleg(R2, { notiz: 'x', geaendertAm: '2026-11-11T08:00:00Z' })] });
  assert.equal(b.belege.find(x => x.id === R2).nummer, 'RE2026-0043');
  // Schon versendet bzw. fremde Nummer (Gutschriftverfahren): nie umnummerieren
  const c = u.sync({ seit: 0, belege: [beleg(R3, { status: 'OFFEN' }), beleg(R4, { extern: true })] });
  assert.deepEqual([c.belege.find(x => x.id === R3).nummer, c.belege.find(x => x.id === R4).nummer], ['RE2026-0042', 'RE2026-0042']);
});

test('ein Gerät lädt hoch, das andere bekommt nur Neues', () => {
  const u = eingerichtet();
  const erste = u.sync({ seit: 0, faelle: [fall(A)] });
  assert.equal(erste.rev, 1);
  assert.equal(erste.faelle[0].kundeName, 'Anna Becker');

  const geraetB = u.sync({ seit: 0, kennung: erste.kennung });
  assert.deepEqual(geraetB.faelle.map(f => f.id), [A]);
  const nichtsNeues = u.sync({ seit: geraetB.rev, kennung: erste.kennung });
  assert.deepEqual([nichtsNeues.faelle, nichtsNeues.verlauf, nichtsNeues.anlagen], [[], [], []]);
  assert.equal(u.aufruf('stand', PIN).rev, 1);
});

test('bei gleichzeitigen Änderungen gewinnt der spätere Stand, der Verlierer bekommt ihn zurück', () => {
  const u = eingerichtet();
  const k = u.sync({ seit: 0, faelle: [fall(A)] }).kennung;
  u.sync({ seit: 1, kennung: k, faelle: [fall(A, { status: 'IN_PRUEFUNG', geaendertAm: '2026-11-10T10:00:00Z' })] });

  const veraltet = u.sync({ seit: 1, kennung: k, faelle: [fall(A, { kundeName: 'Alt', geaendertAm: '2026-11-10T09:00:00Z' })] });
  assert.equal(veraltet.faelle[0].status, 'IN_PRUEFUNG');
  assert.equal(veraltet.faelle[0].kundeName, 'Anna Becker');

  // Auch wenn das Gerät den neueren Stand laut „seit“ schon kennen müsste, bekommt es ihn erneut.
  const nochmal = u.sync({ seit: veraltet.rev, kennung: k, faelle: [fall(A, { kundeName: 'Alt', geaendertAm: '2026-11-10T09:00:00Z' })] });
  assert.equal(nochmal.faelle.length, 1);
  // Unverändert erneut gesendet: kein neuer Stand, nichts zurück.
  const gleich = u.sync({ seit: nochmal.rev, kennung: k, faelle: [nochmal.faelle[0]] });
  assert.equal(gleich.rev, nochmal.rev);
  assert.equal(gleich.faelle.length, 0);
});

test('Zeitpunkte werden unabhängig von der Schreibweise verglichen', () => {
  const u = eingerichtet();
  u.sync({ seit: 0, faelle: [fall(A, { geaendertAm: '2026-11-10T09:00:00.500Z' })] });
  const frueher = u.sync({ seit: 0, faelle: [fall(A, { kundeName: 'Früher', geaendertAm: '2026-11-10T09:00:00Z' })] });
  assert.equal(frueher.faelle[0].kundeName, 'Anna Becker');
  const spaeter = u.sync({ seit: 0, faelle: [fall(A, { kundeName: 'Später', geaendertAm: '2026-11-10T10:00:00+01:00' })] });
  assert.equal(spaeter.faelle[0].kundeName, 'Anna Becker', '10:00 +01:00 ist 09:00 UTC und damit nicht später');
});

test('zwei Geräte vergeben dieselbe Fallnummer: der zweite Fall wird umnummeriert', () => {
  const u = eingerichtet();
  u.sync({ seit: 0, faelle: [fall(A)] });
  const zweiter = u.sync({ seit: 0, faelle: [fall(B, { kundeName: 'Carl Demir' })] });
  const nummern = Object.fromEntries(zweiter.faelle.map(f => [f.id, f.fallnummer]));
  assert.deepEqual(nummern, { [A]: '2026-001', [B]: '2026-002' });
  // Eine spätere Bearbeitung mit der alten Nummer bringt die Dublette nicht zurück.
  const bearbeitet = u.sync({ seit: zweiter.rev, faelle: [fall(B, { fallnummer: '2026-001', geaendertAm: '2026-11-11T08:00:00Z' })] });
  assert.equal(bearbeitet.faelle.find(f => f.id === B).fallnummer, '2026-002');
});

test('Löschen entfernt Inhalt, Verlauf, Anlagen und Dateien und lässt sich nicht rückgängig bearbeiten', () => {
  const u = eingerichtet();
  u.sync({
    seit: 0, faelle: [fall(A)],
    verlauf: [{ id: V1, fallId: A, zeitpunkt: '2026-11-10T08:05:00Z', typ: 'NOTIZ', text: 'Kundin angerufen' }],
    anlagen: [{ id: N1, fallId: A, anzeigename: 'foto.jpg', mimeType: 'image/jpeg', groesseBytes: 3, hinzugefuegtAm: '2026-11-10T08:06:00Z' }],
  });
  u.aufruf('anlageHochladen', PIN, N1, Buffer.from([1, 2, 3]).toString('base64'));
  assert.equal(u.dateien('Schadensfaelle/anlagen').length, 1);

  const geloescht = u.sync({ seit: 0, faelle: [{ id: A, geloescht: true, geaendertAm: '2026-11-10T09:00:00Z' }] });
  assert.deepEqual(geloescht.faelle.map(f => [f.id, f.geloescht, f.kundeName]), [[A, true, undefined]]);
  assert.deepEqual(geloescht.verlauf.map(v => [v.geloescht, v.text]), [[true, undefined]]);
  assert.deepEqual(geloescht.anlagen.map(a => [a.geloescht, a.anzeigename]), [[true, undefined]]);
  assert.equal(u.dateien('Schadensfaelle/anlagen').length, 0);
  assert.ok(!u.datei('Schadensfaelle/daten.json').bytes.toString().includes('Anna Becker'), 'personenbezogene Daten sind entfernt');

  // Ein anderes Gerät bearbeitet den Fall noch und hängt etwas an: Es erfährt von der Löschung.
  const spaet = u.sync({
    seit: 3, faelle: [fall(A, { kundeName: 'Bearbeitet', geaendertAm: '2026-11-12T09:00:00Z' })],
    verlauf: [{ id: 'aaaaaaaa-0000-4000-8000-000000000002', fallId: A, zeitpunkt: '2026-11-12T09:00:00Z', typ: 'NOTIZ', text: 'zu spät' }],
  });
  assert.equal(spaet.faelle.find(f => f.id === A).geloescht, true);
  assert.equal(spaet.verlauf.find(v => v.id.endsWith('2')).geloescht, true);
  assert.throws(() => u.aufruf('anlageLaden', PIN, N1), /Anlage unbekannt/);
});

test('Verlaufseinträge werden hinzugefügt und einzeln gelöscht, aber nicht verändert', () => {
  const u = eingerichtet();
  u.sync({ seit: 0, faelle: [fall(A)], verlauf: [{ id: V1, fallId: A, zeitpunkt: '2026-11-10T08:05:00Z', typ: 'ANRUF', text: 'Original' }] });
  const geaendert = u.sync({ seit: 0, verlauf: [{ id: V1, fallId: A, zeitpunkt: '2026-11-10T08:05:00Z', typ: 'ANRUF', text: 'Manipuliert' }] });
  assert.equal(geaendert.verlauf[0].text, 'Original');
  const weg = u.sync({ seit: geaendert.rev, kennung: geaendert.kennung, verlauf: [{ id: V1, fallId: A, geloescht: true }] });
  assert.deepEqual(weg.verlauf.map(v => v.geloescht), [true]);
});

test('Anlagen: Inhalt kommt unverändert zurück, doppeltes Hochladen schadet nicht', () => {
  const u = eingerichtet();
  const bytes = Buffer.from(Array.from({ length: 5000 }, (_, i) => i % 256));
  const meta = { id: N1, fallId: A, anzeigename: 'Lieferschein.pdf', mimeType: 'application/pdf', groesseBytes: 1, hinzugefuegtAm: '2026-11-10T08:06:00Z' };
  assert.throws(() => u.aufruf('anlageHochladen', PIN, N1, bytes.toString('base64')), /Anlage unbekannt/);

  const vorher = u.sync({ seit: 0, faelle: [fall(A)], anlagen: [meta] });
  assert.equal(vorher.anlagen[0].vorhanden, false);
  assert.throws(() => u.aufruf('anlageLaden', PIN, N1), /noch nicht hochgeladen/);
  assert.throws(() => u.aufruf('anlageHochladen', PIN, N1, ''), /leer/);

  u.aufruf('anlageHochladen', PIN, N1, bytes.toString('base64'));
  u.aufruf('anlageHochladen', PIN, N1, bytes.toString('base64'));
  assert.equal(u.dateien('Schadensfaelle/anlagen').length, 1);

  const nachher = u.sync({ seit: vorher.rev, kennung: vorher.kennung });
  assert.deepEqual(nachher.anlagen.map(a => [a.vorhanden, a.groesseBytes, 'dateiId' in a]), [[true, 5000, false]]);
  const geladen = u.aufruf('anlageLaden', PIN, N1);
  assert.equal(geladen.mimeType, 'application/pdf');
  assert.ok(Buffer.from(geladen.base64, 'base64').equals(bytes));
});

test('zu große Anlagen werden abgelehnt', () => {
  const u = eingerichtet();
  u.sync({ seit: 0, faelle: [fall(A)], anlagen: [{ id: N1, fallId: A, anzeigename: 'video.mp4', mimeType: 'video/mp4' }] });
  const zuGross = Buffer.alloc(25 * 1024 * 1024 + 1).toString('base64');
  assert.throws(() => u.aufruf('anlageHochladen', PIN, N1, zuGross), /größer als 25 MB/);
});

test('ein Gerät mit fremder Bestandskennung bekommt alles', () => {
  const u = eingerichtet();
  const erste = u.sync({ seit: 0, faelle: [fall(A)] });
  assert.equal(u.sync({ seit: 99, kennung: erste.kennung }).faelle.length, 0);
  assert.equal(u.sync({ seit: 99, kennung: 'anderer-bestand' }).faelle.length, 1);
  assert.equal(u.sync({ seit: 99 }).faelle.length, 1);
});

test('Eingaben werden bereinigt: fremde Felder fallen weg, kaputte Werte werden ersetzt', () => {
  const u = eingerichtet();
  const r = u.sync({ seit: 0, faelle: [{
    id: A.toUpperCase(), kundeName: 'x'.repeat(30000), beifahrer1: 'Ali Kaya', beifahrer2: 42, status: 'drop table', schadensdatum: '10.11.2026',
    forderungCent: '45000', vergleichCent: -5, wartetAuf: 'VERSICHERUNG', rev: 999, admin: true, geaendertAm: 'unsinn',
  }] });
  const f = r.faelle[0];
  assert.equal(f.id, A);
  assert.equal(f.kundeName.length, 20000);
  assert.deepEqual([f.beifahrer1, f.beifahrer2], ['Ali Kaya', '42']);
  assert.deepEqual([f.status, f.schadensdatum, f.forderungCent, f.vergleichCent, f.wartetAuf, f.rev, f.admin],
    ['NEU', null, 45000, null, 'VERSICHERUNG', 1, undefined]);
  assert.ok(!Number.isNaN(Date.parse(f.geaendertAm)));
  assert.throws(() => u.sync({ seit: 0, faelle: [{ id: '../../etc/passwd' }] }), /Ungültige Kennung/);
  assert.equal(u.sync({ seit: 0 }).faelle.length, 1, 'eine kaputte Anfrage ändert nichts');
});

test('Daten liegen als lesbare Datei in Drive; täglich entsteht eine Sicherung, höchstens 14 bleiben', () => {
  const u = eingerichtet();
  u.sync({ seit: 0, faelle: [fall(A)] });
  const gespeichert = JSON.parse(u.datei('Schadensfaelle/daten.json').bytes.toString('utf8'));
  assert.equal(gespeichert.faelle[A].kundeName, 'Anna Becker');
  assert.equal(u.dateien('Schadensfaelle/sicherungen').length, 0);

  for (let tag = 1; tag <= 20; tag++) {
    u.zeitVor(24 * 3600 * 1000);
    const zeit = new Date(Date.parse('2026-11-10T08:00:00Z') + tag * 3600000).toISOString();
    u.sync({ seit: 0, faelle: [fall(A, { kundeName: 'Stand ' + tag, geaendertAm: zeit })] });
    u.sync({ seit: 0, faelle: [fall(A, { kundeName: 'Stand ' + tag + 'b', geaendertAm: zeit.replace('.000Z', '.500Z') })] });
  }
  const sicherungen = u.dateien('Schadensfaelle/sicherungen');
  assert.equal(sicherungen.length, 14);
  const juengste = sicherungen.map(d => d.name).sort().at(-1);
  assert.match(JSON.parse(u.datei('Schadensfaelle/sicherungen/' + juengste).bytes.toString()).faelle[A].kundeName, /^Stand 19b$/);
});

test('wird der Drive-Ordner gelöscht, beginnt ein neuer Bestand mit neuer Kennung', () => {
  const u = eingerichtet();
  const alt = u.sync({ seit: 0, faelle: [fall(A)] });
  u.wurzel.ordner.find(o => o.name === 'Schadensfaelle').setTrashed(true);
  const neu = u.sync({ seit: alt.rev, kennung: alt.kennung });
  assert.notEqual(neu.kennung, alt.kennung);
  assert.equal(neu.rev, 0);
});

test('eine leere Cloud behält ihre Kennung – sonst würden Geräte endlos neu hochladen', () => {
  const u = eingerichtet();
  const kennung = u.aufruf('anmelden', PIN).kennung;
  assert.equal(u.aufruf('stand', PIN).kennung, kennung);
  assert.equal(u.sync({ seit: 0 }).kennung, kennung);
  assert.equal(u.dateien('Schadensfaelle').filter(d => d.name === 'daten.json').length, 1);
});

test('Auftraggeber: Kontaktdaten am Fall und eigene Liste mit denselben Abgleichregeln', () => {
  const u = eingerichtet();
  const AG = 'cccccccc-0000-4000-8000-000000000001';
  const r = u.sync({ seit: 0, faelle: [fall(A, { auftraggeber: 'Möbelhaus', auftraggeberKontakt: 'Frau Kaya', auftraggeberTelefon: '02191 1', auftraggeberEmail: 'dispo@x.example' })],
    auftraggeber: [{ id: AG, name: 'Möbelhaus', rechtsform: 'GmbH', status: 'INTERESSENT', email: 'dispo@x.example', website: 'moebel.example', geaendertAm: '2026-11-10T08:00:00Z', fremd: 1 }] });
  assert.deepEqual([r.faelle[0].auftraggeberKontakt, r.faelle[0].auftraggeberTelefon, r.faelle[0].auftraggeberEmail], ['Frau Kaya', '02191 1', 'dispo@x.example']);
  assert.deepEqual(r.auftraggeber.map(e => [e.name, e.rechtsform, e.status, e.telefon, e.website, e.fremd]), [['Möbelhaus', 'GmbH', 'INTERESSENT', '', 'moebel.example', undefined]]);

  const aelter = u.sync({ seit: r.rev, kennung: r.kennung, auftraggeber: [{ id: AG, name: 'Alt', geaendertAm: '2026-11-09T08:00:00Z' }] });
  assert.equal(aelter.auftraggeber[0].name, 'Möbelhaus', 'der neuere Stand gewinnt und geht an das Gerät zurück');
  const weg = u.sync({ seit: aelter.rev, kennung: r.kennung, auftraggeber: [{ id: AG, geloescht: true, geaendertAm: '2026-11-11T08:00:00Z' }] });
  assert.deepEqual(weg.auftraggeber.map(e => [e.geloescht, e.name]), [[true, undefined]]);
  const spaeter = u.sync({ seit: weg.rev, kennung: r.kennung, auftraggeber: [{ id: AG, name: 'Wieder da?', geaendertAm: '2026-11-12T08:00:00Z' }] });
  assert.equal(spaeter.auftraggeber[0].geloescht, true, 'gelöscht bleibt gelöscht');
  assert.equal(u.aufruf('status').api, 20);
});

test('CRM: Ansprechpartner, Preise usw. gleichen sich ab und verschwinden mit ihrer Firma', () => {
  const u = eingerichtet();
  const F = 'dddddddd-0000-4000-8000-000000000001';
  const K = 'dddddddd-0000-4000-8000-000000000002';
  const P = 'dddddddd-0000-4000-8000-000000000003';
  const W = 'dddddddd-0000-4000-8000-000000000004';
  const AK = 'dddddddd-0000-4000-8000-000000000005';
  const t = '2026-11-10T08:00:00Z';
  const r = u.sync({ seit: 0,
    faelle: [fall(A, { auftraggeber: 'Seats and Sofas', auftraggeberUuid: F })],
    auftraggeber: [{ id: F, name: 'Seats and Sofas', status: 'AKTIV', geaendertAm: t }],
    ansprechpartner: [{ id: K, firmaId: F, name: 'Jana Krüger', thema: 'Disposition', email: 'jana@seats.example', geaendertAm: t, boese: '<script>' }],
    preise: [{ id: P, firmaId: F, bezeichnung: 'Tourpauschale', betragCent: 18950, einheit: 'pro Tour', gueltigAb: '2026-01-01', geaendertAm: t }],
    aufgaben: [{ id: W, firmaId: F, faelligAm: '2026-11-20', text: 'Preise nachverhandeln', erledigt: false, geaendertAm: t }],
    aktivitaeten: [{ id: AK, firmaId: F, datum: 'kaputt', art: 'ANRUF', text: 'Telefonat', geaendertAm: t }] });
  assert.equal(r.faelle[0].auftraggeberUuid, F);
  assert.deepEqual(r.ansprechpartner.map(k => [k.name, k.thema, k.firmaId, k.boese]), [['Jana Krüger', 'Disposition', F, undefined]]);
  assert.deepEqual(r.preise.map(p => [p.betragCent, p.gueltigAb, p.einheit]), [[18950, '2026-01-01', 'pro Tour']]);
  assert.equal(r.aufgaben[0].erledigt, false);
  assert.equal(r.aktivitaeten[0].datum, '2026-11-10', 'ein Kontakt bekommt immer ein Datum');
  assert.deepEqual([r.adressen, r.dokumente], [[], []]);

  // Ein zweites Gerät hakt die Wiedervorlage ab – die spätere Änderung gewinnt.
  const erledigt = u.sync({ seit: r.rev, kennung: r.kennung, aufgaben: [{ id: W, firmaId: F, faelligAm: '2026-11-20', text: 'Preise nachverhandeln', erledigt: true, geaendertAm: '2026-11-11T08:00:00Z' }] });
  assert.equal(erledigt.aufgaben[0].erledigt, true);
  const aelter = u.sync({ seit: erledigt.rev, kennung: r.kennung, aufgaben: [{ id: W, firmaId: F, text: 'alt', erledigt: false, geaendertAm: '2026-11-09T08:00:00Z' }] });
  assert.equal(aelter.aufgaben[0].erledigt, true, 'der neuere Stand geht an das Gerät zurück');

  // Firma löschen: alles, was an ihr hängt, ist mit weg – auch was ein Gerät später noch schickt.
  const weg = u.sync({ seit: aelter.rev, kennung: r.kennung, auftraggeber: [{ id: F, geloescht: true, geaendertAm: '2026-11-12T08:00:00Z' }] });
  assert.deepEqual(weg.ansprechpartner.map(k => [k.id, k.geloescht]), [[K, true]]);
  assert.deepEqual(weg.preise.map(p => p.geloescht), [true]);
  const nachzuegler = u.sync({ seit: weg.rev, kennung: r.kennung, dokumente: [{ id: N1, firmaId: F, titel: 'Vertrag', geaendertAm: '2026-11-13T08:00:00Z' }] });
  assert.equal(nachzuegler.dokumente[0].geloescht, true);
  assert.equal(u.sync({ seit: 0 }).faelle[0].auftraggeber, 'Seats and Sofas', 'der Fall bleibt erhalten');
});

test('CRM: Zusammenführen zweier Firmen – umgehängte Einträge überleben die Löschung der zweiten', () => {
  const u = eingerichtet();
  const F1 = 'eeeeeeee-0000-4000-8000-000000000001';
  const F2 = 'eeeeeeee-0000-4000-8000-000000000002';
  const K = 'eeeeeeee-0000-4000-8000-000000000003';
  const t = '2026-11-10T08:00:00Z', spaeter = '2026-11-10T09:00:00Z';
  const r = u.sync({ seit: 0, auftraggeber: [{ id: F1, name: 'Media Markt', geaendertAm: t }, { id: F2, name: 'media markt', geaendertAm: t }],
    ansprechpartner: [{ id: K, firmaId: F2, name: 'Herr Ott', geaendertAm: t }] });
  const z = u.sync({ seit: r.rev, kennung: r.kennung, auftraggeber: [{ id: F2, geloescht: true, geaendertAm: spaeter }],
    ansprechpartner: [{ id: K, firmaId: F1, name: 'Herr Ott', geaendertAm: spaeter }] });
  assert.deepEqual(z.ansprechpartner.map(k => [k.firmaId, k.geloescht]), [[F1, undefined]]);
  assert.equal(z.auftraggeber.find(f => f.id === F2).geloescht, true);
});

test('Belege (Angebote/Rechnungen) gleichen sich ab; Firmenfelder, die eine App nicht kennt, bleiben erhalten', () => {
  const u = eingerichtet();
  const F = 'ffffffff-0000-4000-8000-000000000001', R = 'ffffffff-0000-4000-8000-000000000002';
  const r = u.sync({ seit: 0, auftraggeber: [{ id: F, name: 'Seats', kundennummer: 'K-1001', ustId: 'DE123', zahlungszielTage: '30', schlagworte: 'Möbel', geaendertAm: '2026-11-10T08:00:00Z' }],
    belege: [{ id: R, firmaId: F, art: 'RECHNUNG', nummer: 'RE-2026-0001', datum: '2026-11-10', faelligAm: '2026-11-24', status: 'OFFEN',
      positionen: JSON.stringify([{ bez: 'Tourpauschale', menge: 2, einzelCent: 18950 }]), mwstProzent: 19, bezahltCent: 0, geaendertAm: '2026-11-10T08:00:00Z' }] });
  assert.equal(r.belege[0].nummer, 'RE-2026-0001');
  assert.equal(JSON.parse(r.belege[0].positionen)[0].einzelCent, 18950);
  // Die Android-App kennt Kundennummer & Co. nicht und schickt die Firma ohne diese Felder.
  const z = u.sync({ seit: r.rev, kennung: r.kennung, auftraggeber: [{ id: F, name: 'Seats and Sofas', geaendertAm: '2026-11-11T08:00:00Z' }] });
  assert.deepEqual([z.auftraggeber[0].name, z.auftraggeber[0].kundennummer, z.auftraggeber[0].ustId, z.auftraggeber[0].zahlungszielTage, z.auftraggeber[0].schlagworte],
    ['Seats and Sofas', 'K-1001', 'DE123', '30', 'Möbel']);
});

test('Benutzer-Logins: Admin legt Fahrer an, Fahrer sieht nur Eigenes und ändert nur Erlaubtes', () => {
  const u = eingerichtet();
  const ALI = 'a1a1a1a1-0000-4000-8000-000000000001', BEN = 'b2b2b2b2-0000-4000-8000-000000000002', CEM = 'c3c3c3c3-0000-4000-8000-000000000003';
  const F1 = 'f1f1f1f1-0000-4000-8000-000000000001', F2 = 'f2f2f2f2-0000-4000-8000-000000000002';
  const T1 = 'd1d1d1d1-0000-4000-8000-000000000001', T2 = 'd2d2d2d2-0000-4000-8000-000000000002';
  const heute = new Date().toISOString().slice(0, 10), jetzt = new Date().toISOString();
  const ma = (id, name) => ({ id, firmaId: '', name, rolle: 'FAHRER', aktiv: true, stundenlohnCent: 1500, tagessatzCent: 12000, geaendertAm: jetzt });
  u.sync({ seit: 0, auftraggeber: [{ id: F1, name: 'Möbel Krause', status: 'AKTIV', geaendertAm: jetzt }, { id: F2, name: 'Geheim GmbH', status: 'AKTIV', geaendertAm: jetzt }],
    mitarbeiter: [ma(ALI, 'Ali'), ma(BEN, 'Ben'), ma(CEM, 'Cem')],
    touren: [{ id: T1, firmaId: '', datum: heute, kennzeichen: 'RS-AT 100', auftraggeberId: F1, fahrerId: ALI, beifahrerIds: BEN, name: 'Küche', geaendertAm: jetzt },
      { id: T2, firmaId: '', datum: heute, kennzeichen: 'RS-AT 200', auftraggeberId: F2, fahrerId: CEM, name: 'Fremd', geaendertAm: jetzt }],
    preise: [{ id: 'e1e1e1e1-0000-4000-8000-000000000001', firmaId: F1, bezeichnung: 'Montage', betragCent: 25000, geaendertAm: jetzt }],
    personaleintraege: [{ id: 'e2e2e2e2-0000-4000-8000-000000000001', firmaId: '', mitarbeiterId: ALI, art: 'LOHN', datum: '2026-10-01', bruttoCent: 300000, geaendertAm: jetzt }] });

  // Nur der Admin verwaltet Benutzer; Passwörter nie im Klartext
  assert.equal(u.aufruf('status').benutzer, false);
  assert.throws(() => u.aufruf('benutzerSpeichern', PIN, { login: 'Ali', rolle: 'FAHRER', passwort: '123' }), /mindestens 6/);
  u.aufruf('benutzerSpeichern', PIN, { login: 'Ali.Demir', name: 'Ali Demir', rolle: 'FAHRER', mitarbeiterId: ALI, passwort: 'fahrer-123' });
  u.aufruf('benutzerSpeichern', PIN, { login: 'buero', name: 'Büro', rolle: 'DISPO', passwort: 'buero-123' });
  assert.throws(() => u.aufruf('benutzerSpeichern', PIN, { login: 'ali.demir', rolle: 'FAHRER', passwort: 'xxxxxxx' }), /gibt es schon/);
  assert.ok(!JSON.stringify([...u.eigenschaften]).includes('fahrer-123'));
  assert.equal(u.aufruf('status').benutzer, true);

  assert.throws(() => u.aufruf('einloggen', 'ali.demir', 'falsch'), /Benutzername oder Passwort falsch/);
  const ali = u.aufruf('einloggen', 'ALI.DEMIR', 'fahrer-123');
  assert.equal(ali.rolle, 'FAHRER'); assert.ok(ali.token.startsWith('T:'));
  assert.throws(() => u.aufruf('benutzerListe', ali.token), /Nur für Admins/);

  // Sicht des Fahrers: eigene Tour, deren Firma, Team ohne Lohn; keine fremde Tour, keine Preise, keine Personalakte
  const r = u.aufruf('sync', ali.token, { seit: 0 });
  assert.equal(r.ansicht, 'FAHRER');
  assert.deepEqual(r.touren.map(t => t.id), [T1]);
  assert.deepEqual(r.auftraggeber.map(f => f.name), ['Möbel Krause']);
  assert.deepEqual(r.mitarbeiter.map(m => m.name).sort(), ['Ali', 'Ben']);
  assert.ok(r.mitarbeiter.every(m => m.stundenlohnCent === undefined));
  assert.equal(r.preise.length, 0); assert.equal(r.personaleintraege.length, 0); assert.equal(r.belege.length, 0);

  // Erlaubt: Status der eigenen Tour, eigene Zeit, Krankmeldung, neuer Schadensfall; verboten: fremde Tour, fremde Zeit, Tourdaten, Firmen
  const zurueck = u.aufruf('sync', ali.token, { seit: 0,
    touren: [{ id: T1, status: 'ERLEDIGT', kmEnde: 1234, name: 'umbenannt', fahrerId: CEM, geaendertAm: new Date(Date.now() + 1000).toISOString() },
      { id: T2, status: 'STORNIERT', geaendertAm: new Date(Date.now() + 1000).toISOString() }],
    zeiten: [{ id: 'e3e3e3e3-0000-4000-8000-000000000001', mitarbeiterId: ALI, datum: heute, beginn: '07:00', ende: '15:00', pauseMin: 30, quelle: 'STEMPEL', geaendertAm: jetzt },
      { id: 'e3e3e3e3-0000-4000-8000-000000000002', mitarbeiterId: CEM, datum: heute, beginn: '07:00', ende: '15:00', geaendertAm: jetzt }],
    abwesenheiten: [{ id: 'e4e4e4e4-0000-4000-8000-000000000001', mitarbeiterId: ALI, von: heute, bis: heute, grund: 'Krank', geaendertAm: jetzt }],
    faelle: [fall('e5e5e5e5-0000-4000-8000-000000000001', { tourId: T1, fahrerId: ALI })],
    auftraggeber: [{ id: F2, name: 'gehackt', geaendertAm: new Date(Date.now() + 1000).toISOString() }],
    personaleintraege: [{ id: 'e2e2e2e2-0000-4000-8000-000000000001', mitarbeiterId: ALI, art: 'LOHN', datum: '2026-10-01', bruttoCent: 999999, geaendertAm: new Date(Date.now() + 1000).toISOString() }] });
  assert.equal(zurueck.faelle.length, 1, 'eigener Schadensfall ist sichtbar');
  const admin = u.aufruf('sync', PIN, { seit: 0 }), t1 = admin.touren.find(t => t.id === T1), t2 = admin.touren.find(t => t.id === T2);
  assert.deepEqual([t1.status, t1.kmEnde, t1.name, t1.fahrerId], ['ERLEDIGT', 1234, 'Küche', ALI]);
  assert.equal(t2.status, 'GEPLANT');
  assert.deepEqual(admin.zeiten.map(z => z.mitarbeiterId), [ALI]);
  assert.equal(admin.abwesenheiten.length, 1);
  assert.equal(admin.auftraggeber.find(f => f.id === F2).name, 'Geheim GmbH');
  assert.equal(admin.personaleintraege[0].bruttoCent, 300000);

  // Disposition: alles außer Lohndaten
  const buero = u.aufruf('einloggen', 'buero', 'buero-123');
  const rd = u.aufruf('sync', buero.token, { seit: 0 });
  assert.equal(rd.touren.length, 2); assert.equal(rd.preise.length, 1); assert.equal(rd.personaleintraege.length, 0);
  // Disposition pflegt die Personalakte, aber nie Lohnabrechnungen
  const neuJetzt = new Date(Date.now() + 1500).toISOString();
  u.aufruf('sync', buero.token, { seit: 0, personaleintraege: [
    { id: 'e7e7e7e7-0000-4000-8000-000000000001', firmaId: '', mitarbeiterId: ALI, art: 'GESPRAECH', datum: '2026-11-01', text: 'Feedback', bruttoCent: 1, geaendertAm: neuJetzt },
    { id: 'e7e7e7e7-0000-4000-8000-000000000002', firmaId: '', mitarbeiterId: ALI, art: 'LOHN', datum: '2026-11-01', bruttoCent: 5, geaendertAm: neuJetzt },
    { id: 'e2e2e2e2-0000-4000-8000-000000000001', firmaId: '', mitarbeiterId: ALI, art: 'GESPRAECH', datum: '2026-10-01', geaendertAm: neuJetzt }] });
  const akte = u.aufruf('sync', PIN, { seit: 0 }).personaleintraege;
  assert.deepEqual(akte.map(x => [x.art, x.bruttoCent ?? null]).sort(), [['GESPRAECH', null], ['LOHN', 300000]], 'Gespräch gespeichert ohne Betrag, Lohn unverändert, kein neuer Lohn');
  assert.deepEqual(u.aufruf('sync', buero.token, { seit: 0 }).personaleintraege.map(x => x.art), ['GESPRAECH']);
  assert.ok(rd.mitarbeiter.every(m => m.stundenlohnCent === undefined && m.tagessatzCent === undefined));
  // Lohnabrechnungen in der Personalakte sieht und lädt nur der Admin
  const LA = 'e6e6e6e6-0000-4000-8000-000000000001', FS = 'e6e6e6e6-0000-4000-8000-000000000002';
  u.aufruf('sync', PIN, { seit: 0, anlagen: [{ id: LA, fallId: ALI, anzeigename: 'Lohnabrechnung – Oktober 2026.pdf', mimeType: 'application/pdf', groesseBytes: 3, hinzugefuegtAm: jetzt },
    { id: FS, fallId: ALI, anzeigename: 'Führerschein – vorne.jpg', mimeType: 'image/jpeg', groesseBytes: 3, hinzugefuegtAm: jetzt }] });
  assert.deepEqual(u.aufruf('sync', buero.token, { seit: 0 }).anlagen.map(x => x.id), [FS]);
  assert.equal(u.aufruf('sync', PIN, { seit: 0 }).anlagen.length, 2);
  assert.throws(() => u.aufruf('anlageLaden', buero.token, LA), /Kein Zugriff/);
  u.aufruf('sync', buero.token, { seit: 0, mitarbeiter: [{ ...ma(ALI, 'Ali D.'), stundenlohnCent: 1, tagessatzCent: 1, geaendertAm: new Date(Date.now() + 2000).toISOString() }] });
  const nachDispo = u.aufruf('sync', PIN, { seit: 0 }).mitarbeiter.find(m => m.id === ALI);
  assert.deepEqual([nachDispo.name, nachDispo.stundenlohnCent, nachDispo.tagessatzCent], ['Ali D.', 1500, 12000], 'Disposition ändert Namen, aber nicht den Lohn');

  // Sperren beendet die Sitzung sofort; Abmelden ebenso
  const liste = u.aufruf('benutzerListe', PIN), aliB = liste.find(b => b.login === 'ali.demir');
  u.aufruf('benutzerSpeichern', PIN, { ...aliB, aktiv: false });
  assert.throws(() => u.aufruf('sync', ali.token, { seit: 0 }), /erneut anmelden/);
  assert.throws(() => u.aufruf('einloggen', 'ali.demir', 'fahrer-123'), /falsch/);
  u.aufruf('abmelden', buero.token);
  assert.throws(() => u.aufruf('stand', buero.token), /erneut anmelden/);
  // Nach acht Fehlversuchen ist der Login gesperrt
  for (let i = 0; i < 8; i++) assert.throws(() => u.aufruf('einloggen', 'buero', 'falsch'), /falsch/);
  assert.throws(() => u.aufruf('einloggen', 'buero', 'buero-123'), /GESPERRT/);
});

test('Statuslink: Kunde sieht den Lieferstatus ohne Anmeldung und bewertet einmal', () => {
  const u = eingerichtet();
  const T = 'f1f1f1f1-0000-4000-8000-000000000001', F = 'f2f2f2f2-0000-4000-8000-000000000002', CODE = 'Ab12Cd34Ef56Gh78Ij90';
  const jetzt = new Date().toISOString();
  u.sync({ seit: 0, auftraggeber: [{ id: F, name: 'Möbel Krause', status: 'AKTIV', geaendertAm: jetzt }],
    touren: [{ id: T, firmaId: '', datum: '2026-11-20', kennzeichen: 'RS-AT 100', auftraggeberId: F, fahrerId: 'x', zeitfenster: '8–12 Uhr', statusCode: CODE, kundeName: 'Frau Meier', kundeTelefon: '0171 9', geaendertAm: jetzt }] });
  assert.throws(() => u.aufruf('sendungsstatus', 'kurz'), /ungültig/);
  assert.throws(() => u.aufruf('sendungsstatus', 'Xb12Cd34Ef56Gh78Ij90'), /ungültig/);
  const s = u.aufruf('sendungsstatus', CODE);
  assert.deepEqual([s.statusText, s.zeitfenster, s.im_auftrag, s.bewertbar], ['Geplant', '8–12 Uhr', 'Möbel Krause', false]);
  assert.ok(!JSON.stringify(s).includes('0171'), 'keine Telefonnummer im Status');
  assert.throws(() => u.aufruf('bewerten', CODE, 5, 'super'), /erst nach der Lieferung/);
  // Fahrer liefert ab
  u.sync({ seit: 0, touren: [{ id: T, firmaId: '', datum: '2026-11-20', kennzeichen: 'RS-AT 100', auftraggeberId: F, fahrerId: 'x', zeitfenster: '8–12 Uhr', statusCode: CODE, status: 'ERLEDIGT', abgeliefertAm: jetzt, empfaenger: 'Meier', geaendertAm: new Date(Date.now() + 1000).toISOString() }] });
  assert.equal(u.aufruf('sendungsstatus', CODE).bewertbar, true);
  assert.throws(() => u.aufruf('bewerten', CODE, 9), /1 bis 5/);
  u.aufruf('bewerten', CODE, 4, 'Pünktlich, freundlich');
  assert.throws(() => u.aufruf('bewerten', CODE, 1), /schon bewertet/);
  // Ein Gerät mit altem Stand speichert die Tour später – die Bewertung bleibt
  u.sync({ seit: 0, touren: [{ id: T, firmaId: '', datum: '2026-11-20', kennzeichen: 'RS-AT 100', auftraggeberId: F, fahrerId: 'x', statusCode: CODE, status: 'ERLEDIGT', notiz: 'neu', geaendertAm: new Date(Date.now() + 60000).toISOString() }] });
  const t = u.sync({ seit: 0 }).touren.find(x => x.id === T);
  assert.deepEqual([t.bewertung, t.bewertungText, t.notiz], [4, 'Pünktlich, freundlich', 'neu']);
});

test('Stopps: mehrere Kunden je Tour, Fahrer hakt ab, Statuslink je Stopp mit Bewertung', () => {
  const u = eingerichtet();
  const ALI = 'a1a1a1a1-0000-4000-8000-000000000009', T = 'f3f3f3f3-0000-4000-8000-000000000001', T2 = 'f3f3f3f3-0000-4000-8000-000000000002';
  const S1 = 'f4f4f4f4-0000-4000-8000-000000000001', S2 = 'f4f4f4f4-0000-4000-8000-000000000002', S3 = 'f4f4f4f4-0000-4000-8000-000000000003';
  const heute = new Date().toISOString().slice(0, 10), jetzt = new Date().toISOString(), C2 = 'Stopp2Code0000000000';
  const stopp = (id, nr, tourId, extra = {}) => ({ id, firmaId: '', tourId, reihenfolge: nr, art: 'LIEFERUNG', kundeName: 'Kunde ' + nr, adresse: 'Str. ' + nr, geaendertAm: jetzt, ...extra });
  u.sync({ seit: 0, mitarbeiter: [{ id: ALI, firmaId: '', name: 'Ali', rolle: 'FAHRER', aktiv: true, geaendertAm: jetzt }],
    touren: [{ id: T, firmaId: '', datum: heute, kennzeichen: 'RS-AT 100', fahrerId: ALI, geaendertAm: jetzt }, { id: T2, firmaId: '', datum: heute, kennzeichen: 'RS-AT 200', fahrerId: 'x', geaendertAm: jetzt }],
    stopps: [stopp(S1, 1, T), stopp(S2, 2, T, { statusCode: C2, zeitfenster: '10–12 Uhr' }), stopp(S3, 1, T2)] });
  u.aufruf('benutzerSpeichern', PIN, { login: 'ali', name: 'Ali', rolle: 'FAHRER', mitarbeiterId: ALI, passwort: 'fahrer-123' });
  const ali = u.aufruf('einloggen', 'ali', 'fahrer-123');
  assert.deepEqual(u.aufruf('sync', ali.token, { seit: 0 }).stopps.map(x => x.id).sort(), [S1, S2], 'nur Stopps eigener Touren');
  // Tour unterwegs, Stopp 1 offen → Kunde 2 sieht „1 Stopp vor Ihnen“
  u.aufruf('sync', ali.token, { seit: 0, touren: [{ id: T, status: 'UNTERWEGS', geaendertAm: new Date(Date.now() + 1000).toISOString() }] });
  let st = u.aufruf('sendungsstatus', C2);
  assert.deepEqual([st.statusText, st.stoppsVorher, st.kunde, st.zeitfenster], ['Unterwegs', 1, 'Kunde 2', '10–12 Uhr']);
  // Fahrer hakt Stopp 1 ab und versucht, Adresse und fremden Stopp zu ändern
  u.aufruf('sync', ali.token, { seit: 0, stopps: [{ ...stopp(S1, 1, T), status: 'ERLEDIGT', erledigtAm: jetzt, empfaenger: 'Herr 1', adresse: 'gehackt', geaendertAm: new Date(Date.now() + 2000).toISOString() },
    { ...stopp(S3, 1, T2), status: 'ERLEDIGT', geaendertAm: new Date(Date.now() + 2000).toISOString() }] });
  const admin = u.sync({ seit: 0 }).stopps;
  const s1 = admin.find(x => x.id === S1), s3 = admin.find(x => x.id === S3);
  assert.deepEqual([s1.status, s1.empfaenger, s1.adresse, s3.status], ['ERLEDIGT', 'Herr 1', 'Str. 1', 'OFFEN']);
  assert.equal(u.aufruf('sendungsstatus', C2).stoppsVorher, 0);
  assert.throws(() => u.aufruf('bewerten', C2, 5), /erst nach der Lieferung/);
  u.aufruf('sync', ali.token, { seit: 0, stopps: [{ ...stopp(S2, 2, T), status: 'ERLEDIGT', erledigtAm: jetzt, empfaenger: 'Frau 2', geaendertAm: new Date(Date.now() + 3000).toISOString() }] });
  st = u.aufruf('sendungsstatus', C2);
  assert.deepEqual([st.statusText, st.empfaenger, st.bewertbar], ['Zugestellt', 'Frau 2', true]);
  u.aufruf('bewerten', C2, 5, 'Top');
  assert.equal(u.sync({ seit: 0 }).stopps.find(x => x.id === S2).bewertung, 5);
});

test('Hauptadmin: verwaltet Admins, schaltet die Cloud-PIN ab; Notfall-Funktion schaltet sie wieder ein', () => {
  const u = eingerichtet();
  u.aufruf('benutzerSpeichern', PIN, { login: 'niclas.lueg', name: 'Niclas', rolle: 'ADMIN', passwort: 'geheim-123' });
  u.aufruf('benutzerSpeichern', PIN, { login: 'chef2', name: 'Zweiter Admin', rolle: 'ADMIN', passwort: 'geheim-456' });
  u.aufruf('benutzerSpeichern', PIN, { login: 'buero', name: 'Büro', rolle: 'DISPO', passwort: 'buero-123' });
  const liste = u.aufruf('benutzerListe', PIN), n = liste.find(b => b.login === 'niclas.lueg');
  // Ohne Hauptadmin lässt sich die PIN nicht abschalten
  assert.throws(() => u.aufruf('pinAnmeldung', PIN, false), /Hauptadmin festlegen/);
  u.aufruf('benutzerSpeichern', PIN, { ...n, hauptadmin: true });
  assert.equal(u.aufruf('benutzerListe', PIN).filter(b => b.hauptadmin).map(b => b.login).join(), 'niclas.lueg');
  // Abschalten nur angemeldet als Hauptadmin-Login
  assert.throws(() => u.aufruf('pinAnmeldung', PIN, false), /als Hauptadmin/);
  const nl = u.aufruf('einloggen', 'niclas.lueg', 'geheim-123');
  assert.equal(nl.hauptadmin, true);
  // Ein anderer Admin darf keine Admins ändern
  const c2 = u.aufruf('einloggen', 'chef2', 'geheim-456');
  assert.throws(() => u.aufruf('benutzerSpeichern', c2.token, { ...n, rolle: 'DISPO' }), /nur der Hauptadmin/);
  assert.throws(() => u.aufruf('pinAnmeldung', c2.token, false), /Nur der Hauptadmin/);
  assert.throws(() => u.aufruf('benutzerLoeschen', c2.token, n.id), /Hauptadmin kann nicht gelöscht/);
  assert.throws(() => u.aufruf('benutzerSpeichern', nl.token, { ...n, aktiv: false }), /bleibt Admin und aktiv/);
  // Hauptadmin schaltet die PIN ab
  assert.deepEqual(u.aufruf('pinAnmeldung', nl.token, false), { pinAus: true });
  assert.equal(u.aufruf('status').pinAus, true);
  assert.throws(() => u.aufruf('sync', PIN, { seit: 0 }), /PIN_AUS/);
  assert.ok(u.aufruf('sync', nl.token, { seit: 0 }).rolle === 'ADMIN');
  // Notfall im Script-Editor
  u.kontext.notfallPinAnmeldungEinschalten();
  assert.equal(u.aufruf('status').pinAus, false);
  assert.ok(u.aufruf('sync', PIN, { seit: 0 }));
});

test('Selbst-Update: lädt Code.gs, prüft Prüfsumme, ersetzt Code, neue Version auf derselben Bereitstellung; nur Hauptadmin', () => {
  const crypto = require('node:crypto');
  const sha = x => crypto.createHash('sha256').update(x, 'utf8').digest('hex');
  const neuerCode = '// neue Fassung\nvar API_VERSION = 21;';
  const web = { 'cloud-update.json': JSON.stringify({ stand: 500, api: 21, version: '4.16.0', sha256: sha(neuerCode) }), 'cloud/Code.gs': neuerCode };
  const api = [], projekt = { files: [{ name: 'appsscript', type: 'JSON', source: '{}' }, { name: 'Code', type: 'SERVER_JS', source: 'alt' }] };
  let deployment = { deploymentConfig: { versionNumber: 7 } }, statusApi = 21;
  const antwort = (code, text) => ({ getResponseCode: () => code, getContentText: () => text });
  const UrlFetchApp = { fetch(url, opt = {}) {
    if (url.startsWith('https://aysetransport.github.io/schaden/')) { const p = url.replace('https://aysetransport.github.io/schaden/', '').replace(/\?.*$/, ''); return web[p] != null ? antwort(200, web[p]) : antwort(404, ''); }
    if (url.startsWith('https://script.googleapis.com/v1/projects/SKRIPT')) {
      const pfad = url.replace('https://script.googleapis.com/v1/projects/SKRIPT', ''), m = (opt.method || 'get').toLowerCase(), body = opt.payload ? JSON.parse(opt.payload) : null;
      api.push([m, pfad, body]);
      if (pfad === '/content' && m === 'get') return antwort(200, JSON.stringify(projekt));
      if (pfad === '/content' && m === 'put') { projekt.files = body.files; return antwort(200, '{}'); }
      if (pfad === '/versions') return antwort(200, JSON.stringify({ versionNumber: 8 }));
      if (pfad.startsWith('/deployments/DEP') && m === 'get') return antwort(200, JSON.stringify(deployment));
      if (pfad.startsWith('/deployments/DEP') && m === 'put') { deployment = body; return antwort(200, '{}'); }
    }
    if (url === 'https://script.google.com/macros/s/DEP/exec') return antwort(200, JSON.stringify({ ok: { api: statusApi } }));
    throw new Error('unerwartet: ' + url);
  } };
  const ScriptApp = { getScriptId: () => 'SKRIPT', getOAuthToken: () => 'TOKEN', getService: () => ({ getUrl: () => 'https://script.google.com/macros/s/DEP/exec' }),
    getProjectTriggers: () => [], deleteTrigger() {}, newTrigger: () => ({ timeBased: () => ({ everyDays: () => ({ atHour: () => ({ create() {} }) }) }) }) };
  const u = erstelleUmgebung({ UrlFetchApp, ScriptApp });
  u.aufruf('pinFestlegen', 'pin-1234');
  assert.equal(u.aufruf('status').selbstUpdate, true);
  const info = u.aufruf('cloudUpdateInfo', 'pin-1234');
  assert.equal(info.verfuegbar.api, 21);
  const r = u.aufruf('cloudAktualisieren', 'pin-1234');
  assert.deepEqual(r, { neu: true, vorher: 20, api: 21, version: 8 });
  assert.equal(projekt.files.find(f => f.name === 'Code').source, neuerCode, 'Code ersetzt');
  assert.equal(deployment.deploymentConfig.versionNumber, 8, 'dieselbe Bereitstellung zeigt auf die neue Version');
  assert.equal(u.eigenschaften.get('CODE_STAND'), '500');
  assert.equal(u.aufruf('cloudAktualisieren', 'pin-1234').neu, false, 'kein zweites Mal');
  // Prüfsumme falsch → nichts geändert
  web['cloud-update.json'] = JSON.stringify({ stand: 600, api: 21, sha256: 'falsch' });
  const anzahl = api.length;
  assert.throws(() => u.aufruf('cloudAktualisieren', 'pin-1234'), /Prüfsumme/);
  assert.equal(api.length, anzahl, 'keine Änderung am Projekt');
  // neue Version antwortet nicht → zurück auf vorherige
  web['cloud-update.json'] = JSON.stringify({ stand: 700, api: 22, sha256: sha(neuerCode) }); statusApi = 21;
  assert.throws(() => u.aufruf('cloudAktualisieren', 'pin-1234'), /vorherige Version ist wieder aktiv/);
  assert.equal(deployment.deploymentConfig.versionNumber, 8, 'zurückgesetzt');
  // nur Hauptadmin
  u.aufruf('benutzerSpeichern', 'pin-1234', { login: 'dispo', name: 'Dispo', rolle: 'DISPO', passwort: 'geheim-1' });
  const t = u.aufruf('einloggen', 'dispo', 'geheim-1').token;
  assert.throws(() => u.aufruf('cloudAktualisieren', t), /Hauptadmin/);
  assert.equal(u.aufruf('cloudAutoUpdate', 'pin-1234', true), true);
});

test('Firmen-Aliase werden gespeichert; ältere Apps ohne das Feld löschen sie nicht', () => {
  const u = eingerichtet(), id = 'a1a1a1a1-0000-4000-8000-0000000000a1';
  u.sync({ seit: 0, auftraggeber: [{ id, name: 'Möbel Krause GmbH', aliase: 'Moebel Krause, Krause alt', geaendertAm: '2026-11-20T08:00:00Z' }] });
  u.sync({ seit: 0, auftraggeber: [{ id, name: 'Möbel Krause GmbH', telefon: '0211 1', geaendertAm: '2026-11-21T08:00:00Z' }] }); // ältere App
  const f = u.sync({ seit: 0 }).auftraggeber.find(x => x.id === id);
  assert.deepEqual([f.aliase, f.telefon], ['Moebel Krause, Krause alt', '0211 1']);
});

test('Sitzungen verlängern sich bei Nutzung – nur ungenutzte laufen nach 90 Tagen ab', () => {
  const u = eingerichtet();
  const token = u.aufruf('anmelden', PIN).token;
  u.zeitVor(50 * 864e5); assert.ok(u.aufruf('stand', token), 'nach 50 Tagen genutzt → verlängert');
  u.zeitVor(80 * 864e5); assert.ok(u.aufruf('stand', token), 'nach insgesamt 130 Tagen noch gültig');
  u.zeitVor(91 * 864e5); assert.throws(() => u.aufruf('stand', token), /erneut anmelden/, '91 Tage ungenutzt → abgelaufen');
});

test('Anmeldung: erfundene Benutzernamen legen keine eigenen Zähler an (Eigenschaften-Speicher bleibt klein)', () => {
  const u = eingerichtet();
  u.aufruf('benutzerSpeichern', PIN, { login: 'ali', name: 'Ali', rolle: 'FAHRER', mitarbeiterId: '99999999-0000-4000-8000-0000000000aa', passwort: 'fahrer-123' });
  const vorher = u.eigenschaften.size;
  for (let i = 0; i < 50; i++) assert.throws(() => u.aufruf('einloggen', 'x'.repeat(500) + i, 'falsch'), /falsch|GESPERRT/);
  assert.ok(u.eigenschaften.size <= vorher + 1, 'höchstens ein gemeinsamer Zähler');
  assert.ok(u.aufruf('einloggen', 'ali', 'fahrer-123').token, 'echte Benutzer sind von der Sperre unbekannter Namen nicht betroffen');
  assert.throws(() => u.aufruf('einloggen', 'ali', 'falsch'), /falsch/);
  assert.ok([...u.eigenschaften.keys()].includes('FEHL_ali'), 'echte Benutzer haben ihren eigenen Zähler');
});

test('Geräteuhr in der Zukunft gewinnt keinen Konflikt: spätere Änderung aus dem Büro kommt an', () => {
  const u = eingerichtet();
  u.sync({ seit: 0, faelle: [fall(A, { kundeName: 'Handy', geaendertAm: '2030-01-01T00:00:00Z' })] });
  const gespeichert = u.sync({ seit: 0 }).faelle.find(f => f.id === A);
  assert.ok(Date.parse(gespeichert.geaendertAm) < Date.parse('2027-01-01'), 'Zeit wurde auf „jetzt“ gekappt');
  u.zeitVor(60000);
  u.sync({ seit: 0, faelle: [fall(A, { kundeName: 'Büro', geaendertAm: new Date(Date.now() + 60000).toISOString() })] });
  assert.equal(u.sync({ seit: 0 }).faelle.find(f => f.id === A).kundeName, 'Büro');
});

test('Vorschüsse: eigene Datei (nie im CRM-Abgleich), nur Hauptadmin, Mitarbeiterstamm nur lesend, spätere Änderung gewinnt', () => {
  const u = eingerichtet();
  const MA = 'cccccccc-0000-4000-8000-000000000001', MB = 'cccccccc-0000-4000-8000-000000000002', V = 'dddddddd-0000-4000-8000-000000000001';
  const jetzt = new Date().toISOString();
  u.sync({ seit: 0, mitarbeiter: [{ id: MA, firmaId: '', name: 'Ali Demir', personalnummer: '17', rolle: 'FAHRER', aktiv: true, stundenlohnCent: 1500, geaendertAm: jetzt },
    { id: MB, firmaId: '', name: 'Ben Alt', rolle: 'FAHRER', aktiv: true, austritt: '2020-01-31', geaendertAm: jetzt }] });
  // Mitarbeiterstamm: nur Name, Nummer, aktiv – keine Lohndaten
  let r = u.aufruf('vorschussLaden', PIN);
  assert.deepEqual(r.eintraege, []);
  assert.deepEqual(r.mitarbeiter.find(m => m.id === MA), { id: MA, name: 'Ali Demir', personalnummer: '17', aktiv: true, rolle: 'FAHRER' });
  assert.equal(r.mitarbeiter.find(m => m.id === MB).aktiv, false, 'ausgetreten');
  // anlegen, Prüfung der Eingaben
  r = u.aufruf('vorschussSpeichern', PIN, [{ id: V, mitarbeiterId: MA, art: 'VORSCHUSS', weg: 'BAR', datum: '2026-11-03', betragCent: 50000, notiz: 'Kaution Wohnung', geaendertAm: jetzt }]);
  assert.equal(r.eintraege.length, 1);
  assert.throws(() => u.aufruf('vorschussSpeichern', PIN, [{ id: V, mitarbeiterId: MA, datum: '2026-11-03', betragCent: 0 }]), /Betrag fehlt/);
  assert.throws(() => u.aufruf('vorschussSpeichern', PIN, [{ id: 'x', mitarbeiterId: MA, datum: '2026-11-03', betragCent: 5 }]), /Ungültige Kennung/);
  // ältere Änderung verliert
  u.aufruf('vorschussSpeichern', PIN, [{ id: V, mitarbeiterId: MA, datum: '2026-11-03', betragCent: 1, geaendertAm: '2020-01-01T00:00:00Z' }]);
  assert.equal(u.aufruf('vorschussLaden', PIN).eintraege[0].betragCent, 50000);
  // getrennt: weder in daten.json noch im Abgleich
  const sync = u.sync({ seit: 0 });
  assert.ok(!JSON.stringify(sync).includes('Kaution'), 'nicht im Abgleich');
  // nur Hauptadmin: Büro (DISPO) und Admin ohne Hauptadmin-Recht nicht
  u.aufruf('benutzerSpeichern', PIN, { login: 'buero', name: 'Büro', rolle: 'DISPO', passwort: 'buero-123' });
  u.aufruf('benutzerSpeichern', PIN, { login: 'admin2', name: 'Admin', rolle: 'ADMIN', passwort: 'admin-123' });
  for (const [l, p] of [['buero', 'buero-123'], ['admin2', 'admin-123']]) {
    const t = u.aufruf('einloggen', l, p).token;
    assert.throws(() => u.aufruf('vorschussLaden', t), /Nur der Hauptadmin/);
    assert.throws(() => u.aufruf('vorschussSpeichern', t, []), /Nur der Hauptadmin/);
  }
  u.aufruf('benutzerSpeichern', PIN, { login: 'chef', name: 'Chef', rolle: 'ADMIN', hauptadmin: true, passwort: 'chef-12345' });
  const chef = u.aufruf('einloggen', 'chef', 'chef-12345');
  assert.equal(chef.hauptadmin, true);
  assert.equal(u.aufruf('vorschussLaden', chef.token).eintraege.length, 1);
  // löschen
  u.aufruf('vorschussSpeichern', chef.token, [{ id: V, mitarbeiterId: MA, datum: '2026-11-03', betragCent: 50000, geloescht: true, geaendertAm: new Date(Date.now() + 1000).toISOString() }]);
  assert.equal(u.aufruf('vorschussLaden', PIN).eintraege[0].geloescht, true);
});

test('Tour-Bestätigung je Mitarbeiter: erst wenn das ganze Team bestätigt hat, gilt die Tour als bestätigt', () => {
  const u = eingerichtet(), jetzt = new Date().toISOString();
  const ALI = 'a1a1a1a1-0000-4000-8000-000000000001', BEN = 'a1a1a1a1-0000-4000-8000-000000000002', T = 'd1d1d1d1-0000-4000-8000-000000000002', CODE = 'Ma12Hr34Er56Co78De90';
  u.sync({ seit: 0, touren: [{ id: T, firmaId: '', datum: '2026-12-19', kennzeichen: 'RS-AT 2', fahrerId: ALI, beifahrerIds: BEN, fahrerCode: CODE, gesendetAm: jetzt, geaendertAm: jetzt }] });
  assert.throws(() => u.aufruf('tourBestaetigen', CODE, 'fremd-id'), /ungültig/);
  const a = u.aufruf('tourBestaetigen', CODE, ALI);
  let t = u.sync({ seit: 0 }).touren[0];
  assert.deepEqual([Object.keys(JSON.parse(t.bestaetigtVon)), t.bestaetigtAm || ''], [[ALI], '']);
  assert.equal(u.aufruf('tourBestaetigen', CODE, ALI).bestaetigtAm, a.bestaetigtAm, 'zweimal öffnen ändert nichts');
  u.aufruf('tourBestaetigen', CODE, BEN);
  t = u.sync({ seit: 0 }).touren[0];
  assert.deepEqual(Object.keys(JSON.parse(t.bestaetigtVon)).sort(), [ALI, BEN].sort());
  assert.ok(t.bestaetigtAm, 'ganzes Team bestätigt');
});

test('API 20: Fahrer bestätigt die Tour per Link, lädt eigene Unterschrift/Führerschein hoch; neue Felder bleiben erhalten; Quittung am Vorschuss', () => {
  const u = eingerichtet();
  const ALI = 'a1a1a1a1-0000-4000-8000-000000000001', F = 'f1f1f1f1-0000-4000-8000-000000000001', T = 'd1d1d1d1-0000-4000-8000-000000000001', Z = 'e1e1e1e1-0000-4000-8000-000000000001';
  const CODE = 'Fa12Hr34Er56Co78De90', heute = new Date().toISOString().slice(0, 10), jetzt = new Date().toISOString();
  u.sync({ seit: 0, auftraggeber: [{ id: F, name: 'Möbel Krause', status: 'AKTIV', fahrerHinweis: 'Rampe 3, Schuhüberzieher', geaendertAm: jetzt }],
    mitarbeiter: [{ id: ALI, firmaId: '', name: 'Ali', rolle: 'FAHRER', aktiv: true, tagessatzCent: 12000, geaendertAm: jetzt }],
    fahrzeuge: [{ id: Z, firmaId: '', kennzeichen: 'RS-AT 1', massenspeicherBis: '2027-01-31', geaendertAm: jetzt }],
    touren: [{ id: T, firmaId: '', datum: heute, kennzeichen: 'RS-AT 1', auftraggeberId: F, fahrerId: ALI, uhrzeit: '07:00', fahrerCode: CODE, gesendetAm: jetzt, gesendetAn: 'Ali', gesendetHash: 'abc', geaendertAm: jetzt }],
    faelle: [fall(V1, { gewicht: '120', geaendertAm: jetzt })] });
  let d = u.sync({ seit: 0 });
  assert.equal(d.auftraggeber[0].fahrerHinweis, 'Rampe 3, Schuhüberzieher');
  assert.deepEqual([d.mitarbeiter[0].tagessatzCent, d.fahrzeuge[0].massenspeicherBis, d.faelle[0].gewicht, d.touren[0].gesendetHash], [12000, '2027-01-31', '120', 'abc']);
  // ältere App ohne das Feld löscht den Hinweis nicht
  u.sync({ seit: 0, auftraggeber: [{ id: F, name: 'Möbel Krause GmbH', status: 'AKTIV', geaendertAm: new Date(Date.now() + 1000).toISOString() }] });
  assert.equal(u.sync({ seit: 0 }).auftraggeber[0].fahrerHinweis, 'Rampe 3, Schuhüberzieher');
  // Bestätigung ohne Anmeldung, nur einmal; falscher Code scheitert
  assert.throws(() => u.aufruf('tourBestaetigen', 'kurz'), /ungültig/);
  assert.throws(() => u.aufruf('tourBestaetigen', 'Xa12Hr34Er56Co78De90'), /ungültig oder abgelaufen/);
  const b1 = u.aufruf('tourBestaetigen', CODE), b2 = u.aufruf('tourBestaetigen', CODE);
  assert.deepEqual([b1.kennzeichen, b1.uhrzeit, b2.bestaetigtAm], ['RS-AT 1', '07:00', b1.bestaetigtAm]);
  assert.ok(!JSON.stringify(b1).includes('Ali'), 'kein Name im Ergebnis');
  assert.equal(u.sync({ seit: 0 }).touren[0].bestaetigtAm, b1.bestaetigtAm);
  // Fahrer: eigene Unterschrift ja, fremde Kennung oder andere Dokumente nein
  u.aufruf('benutzerSpeichern', PIN, { login: 'ali', name: 'Ali', rolle: 'FAHRER', mitarbeiterId: ALI, passwort: 'fahrer-123' });
  const tok = u.aufruf('einloggen', 'ali', 'fahrer-123').token;
  const anl = (id, fallId, anzeigename) => ({ id, fallId, anzeigename, mimeType: 'image/png', groesseBytes: 3, hinzugefuegtAm: jetzt });
  u.aufruf('sync', tok, { seit: 0, anlagen: [anl('c1c1c1c1-0000-4000-8000-000000000001', ALI, 'Unterschrift – Unterweisung.png'), anl('c1c1c1c1-0000-4000-8000-000000000002', ALI, 'Arbeitsvertrag.png'),
    anl('c1c1c1c1-0000-4000-8000-000000000003', 'b2b2b2b2-0000-4000-8000-000000000002', 'Unterschrift – fremd.png'), anl('c1c1c1c1-0000-4000-8000-000000000004', ALI, 'Führerschein – vorne.jpg')] });
  assert.deepEqual(u.sync({ seit: 0 }).anlagen.map(a => a.anzeigename).sort(), ['Führerschein – vorne.jpg', 'Unterschrift – Unterweisung.png']);
  u.aufruf('anlageHochladen', tok, 'c1c1c1c1-0000-4000-8000-000000000001', Buffer.from('png').toString('base64'));
  // Vorschuss-Quittung: Unterschrift bleibt, auch wenn eine ältere App den Eintrag ohne das Feld speichert
  const V = 'dddddddd-0000-4000-8000-000000000009', sig = 'data:image/png;base64,iVBORw0KGgo=';
  u.aufruf('vorschussSpeichern', PIN, [{ id: V, mitarbeiterId: ALI, datum: heute, betragCent: 5000, unterschrift: sig, geaendertAm: jetzt }]);
  u.aufruf('vorschussSpeichern', PIN, [{ id: V, mitarbeiterId: ALI, datum: heute, betragCent: 6000, geaendertAm: new Date(Date.now() + 2000).toISOString() }]);
  assert.deepEqual([u.aufruf('vorschussLaden', PIN).eintraege[0].betragCent, u.aufruf('vorschussLaden', PIN).eintraege[0].unterschrift], [6000, sig]);
  u.aufruf('vorschussSpeichern', PIN, [{ id: V, mitarbeiterId: ALI, datum: heute, betragCent: 6000, unterschrift: 'javascript:alert(1)', geaendertAm: new Date(Date.now() + 4000).toISOString() }]);
  assert.equal(u.aufruf('vorschussLaden', PIN).eintraege[0].unterschrift, '');
});

test('Büro mit altem Stand überschreibt keine Meldung des Fahrers – und der Fahrer keine neue Notiz des Büros', () => {
  const u = eingerichtet(), heute = new Date().toISOString().slice(0, 10);
  const ALI = 'a1a1a1a1-0000-4000-8000-000000000001', T = 'd1d1d1d1-0000-4000-8000-000000000001', S = 'd3d3d3d3-0000-4000-8000-000000000001', CODE = 'Ab12Cd34Ef56Gh78Ij90';
  const am = () => { u.zeitVor(1000); return u.kontext.zeitpunkt_('x'); }; // jede Änderung eine Sekunde später, nach der Uhr der Cloud
  u.sync({ seit: 0, mitarbeiter: [{ id: ALI, firmaId: '', name: 'Ali', rolle: 'FAHRER', aktiv: true, geaendertAm: am() }],
    touren: [{ id: T, firmaId: '', datum: heute, fahrerId: ALI, name: 'Küche', fahrerCode: CODE, gesendetHash: 'abc', geaendertAm: am() }],
    stopps: [{ id: S, firmaId: '', tourId: T, kundeName: 'Becker', geaendertAm: am() }] });
  u.aufruf('benutzerSpeichern', PIN, { login: 'ali', name: 'Ali', rolle: 'FAHRER', mitarbeiterId: ALI, passwort: 'fahrer-123' });
  const tok = u.aufruf('einloggen', 'ali', 'fahrer-123').token, stand = () => { const r = u.sync({ seit: 0 }); return { t: r.touren[0], s: r.stopps[0] }; };
  const buero = extra => u.sync({ seit: 0, touren: [{ ...extra, geaendertAm: am() }] }), fahrer = d => { u.zeitVor(1000); u.aufruf('sync', tok, { seit: 0, ...d }); };
  const alt = stand();
  u.zeitVor(1000); u.aufruf('tourBestaetigen', CODE, ALI);
  fahrer({ touren: [{ ...alt.t, status: 'ERLEDIGT', empfaenger: 'Frau Becker', abgeliefertAm: '12:00', notiz: 'Problem (11:50): Klingel defekt' }], stopps: [{ ...alt.s, status: 'ERLEDIGT', empfaenger: 'Frau Becker' }] });

  buero({ ...alt.t, notiz: 'Tor 3', name: 'Küche Becker' });
  u.sync({ seit: 0, stopps: [{ ...alt.s, zeitfenster: '10–12', geaendertAm: am() }] });
  let n = stand();
  assert.deepEqual([n.t.status, n.t.empfaenger, n.t.abgeliefertAm, n.t.name, n.t.notiz], ['ERLEDIGT', 'Frau Becker', '12:00', 'Küche Becker', 'Tor 3\nProblem (11:50): Klingel defekt']);
  assert.ok(n.t.bestaetigtAm && n.t.bestaetigtVon, 'Bestätigung bleibt');
  assert.deepEqual([n.s.status, n.s.empfaenger, n.s.zeitfenster], ['ERLEDIGT', 'Frau Becker', '10–12']);

  // Fahrer mit altem Stand: Status kommt an, die Notiz des Büros bleibt
  fahrer({ touren: [{ ...alt.t, status: 'UNTERWEGS' }] });
  assert.deepEqual([stand().t.status, stand().t.notiz], ['UNTERWEGS', 'Tor 3\nProblem (11:50): Klingel defekt']);
  // Mit aktuellem Stand ändert das Büro alles, auch zurück; eine Absage gilt auch mit altem Stand; neue Nachricht = neu bestätigen
  buero({ ...stand().t, status: 'GEPLANT', empfaenger: '', notiz: '' });
  assert.deepEqual([stand().t.status, stand().t.empfaenger, stand().t.notiz], ['GEPLANT', '', '']);
  buero({ ...alt.t, status: 'STORNIERT' });
  assert.equal(stand().t.status, 'STORNIERT');
  buero({ ...stand().t, gesendetHash: 'neu', bestaetigtAm: '', bestaetigtVon: '' });
  assert.deepEqual([stand().t.bestaetigtAm, stand().t.bestaetigtVon], ['', '']);
});

test('Firma löschen: Rechnungen und Lagerposten bleiben erhalten – auch eine neue Rechnung von einem Gerät, das die Löschung noch nicht kannte', () => {
  const u = eingerichtet();
  const F = 'eeeeeeee-0000-4000-8000-000000000001', R1 = 'eeeeeeee-0000-4000-8000-000000000002', R2 = 'eeeeeeee-0000-4000-8000-000000000003', K = 'eeeeeeee-0000-4000-8000-000000000004';
  const t = '2026-11-10T08:00:00Z', pos = JSON.stringify([{ bez: 'Montage', menge: 1, einzelCent: 10000 }]);
  u.sync({ seit: 0, auftraggeber: [{ id: F, name: 'Alt GmbH', status: 'AKTIV', geaendertAm: t }],
    belege: [{ id: R1, firmaId: F, art: 'RECHNUNG', nummer: 'R2026-0001', status: 'OFFEN', positionen: pos, geaendertAm: t }],
    ansprechpartner: [{ id: K, firmaId: F, name: 'Jana', geaendertAm: t }] });
  u.sync({ seit: 0, auftraggeber: [{ id: F, geloescht: true, geaendertAm: '2026-11-11T08:00:00Z' }] });
  const nachher = u.sync({ seit: 0, belege: [{ id: R2, firmaId: F, art: 'RECHNUNG', nummer: 'R2026-0002', status: 'OFFEN', positionen: pos, geaendertAm: '2026-11-12T08:00:00Z' }] });
  const belege = Object.fromEntries(nachher.belege.map(b => [b.id, b]));
  assert.equal(belege[R1].positionen, pos); assert.ok(!belege[R1].geloescht);
  assert.equal(belege[R2].positionen, pos); assert.ok(!belege[R2].geloescht);
  assert.ok(nachher.ansprechpartner.find(k => k.id === K).geloescht, 'Ansprechpartner gehen mit der Firma');
});

test('Fahrer: bestätigte Zeiten bleiben unverändert, eigene Zeiten kann er nicht selbst bestätigen; ohne verknüpften Mitarbeiter sieht er nichts Fremdes', () => {
  const u = eingerichtet();
  const ALI = 'a1a1a1a1-0000-4000-8000-000000000009', Z1 = 'a1a1a1a1-0000-4000-8000-000000000010', Z2 = 'a1a1a1a1-0000-4000-8000-000000000011';
  const jetzt = new Date().toISOString(), spaeter = new Date(Date.now() + 60000).toISOString(), heute = jetzt.slice(0, 10);
  u.sync({ seit: 0, mitarbeiter: [{ id: ALI, firmaId: '', name: 'Ali', rolle: 'FAHRER', aktiv: true, geaendertAm: jetzt }],
    zeiten: [{ id: Z1, firmaId: '', mitarbeiterId: ALI, datum: heute, beginn: '07:00', ende: '15:00', bestaetigt: true, geaendertAm: jetzt }],
    faelle: [fall(A, { kundeName: 'Geheim Kunde', fahrerId: '' })] });
  u.aufruf('benutzerSpeichern', PIN, { login: 'ali', name: 'Ali', rolle: 'FAHRER', mitarbeiterId: ALI, passwort: 'fahrer-123' });
  const ali = u.aufruf('einloggen', 'ali', 'fahrer-123');
  const r = u.aufruf('sync', ali.token, { seit: 0, zeiten: [{ id: Z1, firmaId: '', mitarbeiterId: ALI, datum: heute, beginn: '07:00', ende: '22:00', bestaetigt: true, geaendertAm: spaeter },
    { id: Z2, firmaId: '', mitarbeiterId: ALI, datum: heute, beginn: '16:00', ende: '17:00', bestaetigt: true, geaendertAm: spaeter }] });
  const z = Object.fromEntries(u.sync({ seit: 0 }).zeiten.map(x => [x.id, x]));
  assert.equal(z[Z1].ende, '15:00'); assert.equal(z[Z1].bestaetigt, true);
  assert.equal(z[Z2].bestaetigt, false);
  assert.equal(r.faelle.length, 0, 'Fall ohne Fahrer gehört nicht Ali');

  // Fahrer-Login ohne Mitarbeiter: lässt sich nicht anlegen; ein schon vorhandener sieht keine Fälle ohne Fahrer
  assert.throws(() => u.aufruf('benutzerSpeichern', PIN, { login: 'lose', name: 'Lose', rolle: 'FAHRER', passwort: 'fahrer-456' }), /verknüpften Mitarbeiter/);
  u.aufruf('benutzerSpeichern', PIN, { login: 'lose', name: 'Lose', rolle: 'FAHRER', mitarbeiterId: ALI, passwort: 'fahrer-456' });
  const roh = JSON.parse(u.eigenschaften.get([...u.eigenschaften.keys()].find(k => k.startsWith('BENUTZER_') && u.eigenschaften.get(k).includes('"lose"'))));
  roh.mitarbeiterId = ''; u.eigenschaften.set([...u.eigenschaften.keys()].find(k => k.startsWith('BENUTZER_') && u.eigenschaften.get(k).includes('"lose"')), JSON.stringify(roh));
  const lose = u.aufruf('einloggen', 'lose', 'fahrer-456');
  assert.equal(u.aufruf('sync', lose.token, { seit: 0 }).faelle.length, 0);
});

test('jede Antwort der Cloud trägt ihre Uhrzeit (Geräte gleichen damit ihre Uhr aus)', () => {
  const u = eingerichtet(), vorher = Date.now();
  const a = u.post(JSON.stringify({ fn: 'status', args: [] })), f = u.post(JSON.stringify({ fn: 'gibtsnicht', args: [] }));
  assert.ok(a.zeit >= vorher && a.zeit <= Date.now()); assert.ok(f.error && f.zeit >= vorher);
});

test('Fahrer: Abfahrtskontrolle und Mangel-Fotos am Fahrzeug der eigenen Tour kommen im Büro an, fremde Fahrzeuge nicht', () => {
  const u = eingerichtet();
  const ALI = 'a1a1a1a1-0000-4000-8000-000000000011', Z1 = 'c1c1c1c1-0000-4000-8000-000000000001', Z2 = 'c2c2c2c2-0000-4000-8000-000000000002';
  const heute = new Date().toISOString().slice(0, 10), jetzt = new Date().toISOString();
  u.sync({ seit: 0, mitarbeiter: [{ id: ALI, firmaId: '', name: 'Ali', rolle: 'FAHRER', aktiv: true, geaendertAm: jetzt }],
    fahrzeuge: [{ id: Z1, firmaId: '', kennzeichen: 'RS-AT 100', geaendertAm: jetzt }, { id: Z2, firmaId: '', kennzeichen: 'RS-AT 200', geaendertAm: jetzt }],
    touren: [{ id: 'd1d1d1d1-0000-4000-8000-000000000011', firmaId: '', datum: heute, kennzeichen: 'rs at100', fahrerId: ALI, geaendertAm: jetzt }] });
  u.aufruf('benutzerSpeichern', PIN, { login: 'ali', name: 'Ali', rolle: 'FAHRER', mitarbeiterId: ALI, passwort: 'fahrer-123' });
  const ali = u.aufruf('einloggen', 'ali', 'fahrer-123');
  const foto = (id, fallId, name) => ({ id, fallId, anzeigename: name, mimeType: 'image/jpeg', groesseBytes: 1, hinzugefuegtAm: jetzt });
  const r = u.aufruf('sync', ali.token, { seit: 0,
    fahrzeugeintraege: [{ id: 'e7e7e7e7-0000-4000-8000-000000000001', fahrzeugId: Z1, art: 'KONTROLLE', datum: heute, text: 'Mängel: Licht', geaendertAm: jetzt }],
    anlagen: [foto('e8e8e8e8-0000-4000-8000-000000000001', Z1, 'Foto Mangel – licht.jpg'), foto('e8e8e8e8-0000-4000-8000-000000000002', Z2, 'Foto Mangel – fremd.jpg'),
      foto('e8e8e8e8-0000-4000-8000-000000000003', Z1, 'Fahrzeugschein.jpg')] });
  // Das Handy behält seine Kontrolle und sein Foto, sieht aber keine anderen Fahrzeug-Dokumente
  assert.deepEqual(r.fahrzeugeintraege.map(x => x.art), ['KONTROLLE']);
  assert.deepEqual(r.anlagen.map(a => a.anzeigename), ['Foto Mangel – licht.jpg']);
  const buero = u.sync({ seit: 0 });
  assert.deepEqual(buero.fahrzeugeintraege.map(x => [x.fahrzeugId, x.art]), [[Z1, 'KONTROLLE']]);
  assert.deepEqual(buero.anlagen.map(a => a.anzeigename), ['Foto Mangel – licht.jpg']);
});
