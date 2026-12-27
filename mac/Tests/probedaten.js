'use strict';
// Schreibt die erfundenen Belege aus paritaet.json als lokalen Stand der App (Ordner = AYSE_DATEN) – für den Probestart.
const fs = require('node:fs'), path = require('node:path');
const { einstellungen, tabellen } = JSON.parse(fs.readFileSync(path.join(__dirname, 'AyseTests/paritaet.json'), 'utf8'));
fs.mkdirSync(process.argv[2], { recursive: true });
fs.writeFileSync(path.join(process.argv[2], 'stand.json'), JSON.stringify({ tabellen, einstellungen: { ...einstellungen, apiUrl: 'http://127.0.0.1:9/exec' }, seit: 1, kennung: 'x', rolle: 'ADMIN', name: 'Probe' }));
fs.writeFileSync(path.join(process.argv[2], 'token'), 'T:probe');
