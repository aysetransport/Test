'use strict';
/**
 * Ayse CRM (vormals Schadensfälle) für Windows. Die Oberfläche ist die Web-App (app/index.html); dieser Hauptprozess
 * ergänzt, was ein Browser nicht kann: E-Mail direkt per IMAP/SMTP, Windows-Benachrichtigungen,
 * Öffnen von Anlagen mit den Programmen des Rechners und ein über Windows verschlüsseltes Passwort.
 */
const { app, BrowserWindow, dialog, ipcMain, Notification, protocol, net, safeStorage, session, shell, Menu, nativeImage, nativeTheme, systemPreferences, screen } = require('electron');
const path = require('node:path');
const fs = require('node:fs');
const os = require('node:os');
const { pathToFileURL } = require('node:url');
const mail = require('./mail');
const { webUpdate } = require('./webupdate');
const scan = require('./scan');
const { autoUpdater } = require('electron-updater');

const ORDNER = path.join(__dirname, 'app');
protocol.registerSchemesAsPrivileged([{ scheme: 'app', privileges: { standard: true, secure: true, supportFetchAPI: true, corsEnabled: true } }]);

// Datenordner bleibt „Schadensfälle“ (frühere Benennung), damit nach der Umbenennung der App alle Daten erhalten bleiben
app.setPath('userData', process.env.SCHADEN_DATEN || path.join(app.getPath('appData'), 'Schadensfälle')); // Tests: eigener Datenordner
if (!app.requestSingleInstanceLock()) app.quit();

let fenster = null;
let update = null; // In-App-Update der Oberfläche (webupdate.js), nach app.whenReady angelegt

// ------------------------------ E-Mail-Konten ------------------------------
// Postfächer wie in der Android-App: SCHADEN (Schadensfälle, Datei mailkonto.json), ALLGEMEIN (mailkonto-allgemein.json)
// und beliebig viele weitere mit eigener Kennung aus der Oberfläche (mailkonto-<kennung>.json).
const art = a => (/^[A-Z][A-Z0-9_]{0,23}$/.test(String(a)) ? a : 'SCHADEN');
const kontoDatei = a => path.join(app.getPath('userData'), art(a) === 'SCHADEN' ? 'mailkonto.json' : `mailkonto-${art(a).toLowerCase()}.json`);
/** Gespeichertes Mail-Konto (Datei je Konto im Datenordner) oder null. */
function ladeKonto(a) {
  try { return JSON.parse(fs.readFileSync(kontoDatei(a), 'utf8')); } catch { return null; }
}
/** Passwort eines Kontos im Klartext – über Windows (safeStorage/DPAPI) entschlüsselt; ältere Konten liegen nur Base64-kodiert. */
function passwort(konto) {
  if (!konto || !konto.passwort) throw new mail.MailFehler('Kein E-Mail-Konto eingerichtet');
  const roh = Buffer.from(konto.passwort, 'base64');
  return konto.verschluesselt ? safeStorage.decryptString(roh) : roh.toString('utf8');
}
const ohnePasswort = k => (k ? Object.fromEntries(Object.entries(k).filter(([n]) => n !== 'passwort' && n !== 'verschluesselt')) : null);

let aufrufer = null; // Fenster, aus dem der laufende Aufruf kommt (mehrere Fenster)
const quelle = () => (aufrufer && !aufrufer.isDestroyed() ? aufrufer : fenster);
/** Registriert einen IPC-Kanal für die Oberfläche: Ergebnis als {ok}, Fehler als {fehler, anmeldung} (preload.js wirft daraus wieder einen Fehler). */
function behandle(kanal, arbeit) {
  ipcMain.handle(kanal, async (_e, ...args) => {
    aufrufer = BrowserWindow.fromWebContents(_e.sender);
    try { return { ok: await arbeit(...args) }; } catch (e) { return { fehler: e.message || String(e), anmeldung: !!e.anmeldung }; }
  });
}

behandle('mail:anbieter', () => mail.ANBIETER);
behandle('web:info', () => update.info());
behandle('web:installieren', () => update.installieren());
behandle('web:ok', () => update.ok());
behandle('web:zuruecksetzen', () => update.zuruecksetzen());
// Update der App selbst (neues Setup): electron-updater lädt es im Hintergrund vom Release „windows-app“ in
// aysetransport/schaden (siehe package.json → build.publish) und installiert es beim Beenden oder auf Wunsch sofort.
let appUpdate = { bereit: false, version: '' };
autoUpdater.on('update-available', i => { appUpdate = { ...appUpdate, version: i.version }; });
autoUpdater.on('update-downloaded', i => { appUpdate = { bereit: true, version: i.version }; });
autoUpdater.on('error', () => {}); // Fehler kommen über app:pruefen gekürzt in der Oberfläche an
behandle('app:pruefen', async () => {
  try { if (app.isPackaged && !process.env.SCHADEN_TEST && !appUpdate.bereit) await autoUpdater.checkForUpdates(); }
  catch (e) { throw new Error(/\b404\b/.test(String(e.message)) ? 'Noch kein App-Update veröffentlicht' : String(e.message || e).split('\n')[0].slice(0, 160)); }
  return appUpdate;
});
behandle('app:installieren', () => {
  if (!appUpdate.bereit) throw new Error('Kein App-Update geladen');
  setImmediate(() => { lageMerken(); autoUpdater.quitAndInstall(true, true); }); // still installieren, danach neu starten
  return true;
});
behandle('scan:geraete', () => scan.geraete());
behandle('scan:stapel', (id, modus) => scan.stapel(id, modus === 'EINZELN' ? 'EINZELN' : 'STAPEL'));
behandle('scan:pruefen', (id, test) => scan.pruefen(id, !!test));
behandle('ocr:lesen', base64 => scan.lesen(base64));
// Fahrerkarten-Ordner (Download-Ordner des Kartenlesers): wählen und neue Dateien seit dem letzten Abruf lesen – nur Tacho-Dateien, nicht in Unterordnern
behandle('ordner:waehlen', async () => { const r = await dialog.showOpenDialog(quelle(), { properties: ['openDirectory'] }); return r.canceled ? '' : r.filePaths[0] || ''; });
behandle('ordner:tacho', (ordner, seit) => fs.readdirSync(String(ordner)).filter(n => /\.(ddd|c1b|tgd|esm)$/i.test(n)).map(n => ({ n, p: path.join(String(ordner), n) }))
  .map(x => ({ ...x, st: fs.statSync(x.p) })).filter(x => x.st.isFile() && x.st.mtimeMs > (Number(seit) || 0) && x.st.size <= 5 * 1024 * 1024)
  .sort((a, b) => a.st.mtimeMs - b.st.mtimeMs).slice(0, 50).map(x => ({ name: x.n, zeit: x.st.mtimeMs, base64: fs.readFileSync(x.p).toString('base64') })));
app.on('will-quit', () => { scan.beenden().catch(() => {}); });
behandle('mail:konto', a => ohnePasswort(ladeKonto(a)));
behandle('mail:einrichten', async (konfig, pw, a) => {
  await mail.pruefe(konfig, pw);
  // Unter Windows verschlüsselt DPAPI das Passwort mit dem Windows-Konto des Benutzers.
  const verschluesselt = safeStorage.isEncryptionAvailable();
  const gespeichert = verschluesselt ? safeStorage.encryptString(pw) : Buffer.from(pw, 'utf8');
  fs.mkdirSync(app.getPath('userData'), { recursive: true });
  fs.writeFileSync(kontoDatei(a), JSON.stringify({ ...konfig, passwort: gespeichert.toString('base64'), verschluesselt }), { mode: 0o600 });
  return ohnePasswort(konfig);
});
behandle('mail:trennen', a => { fs.rmSync(kontoDatei(a), { force: true }); return true; });
behandle('mail:sende', (entwurf, a) => { const k = ladeKonto(a); return mail.sende(k, passwort(k), entwurf); });
// Postfach wie Outlook: ein Einstieg für Ordner, Abgleich, Aktionen, Suche, Anhänge (siehe mail.js „ruf“)
behandle('mail:ruf', (befehl, daten, a) => { const k = ladeKonto(a); return mail.ruf(k, passwort(k), String(befehl), daten || {}); });

// ------------------------------ Rechner-Funktionen ------------------------------
behandle('benachrichtige', (titel, text, ziel) => {
  if (!Notification.isSupported()) return false;
  const n = new Notification({ title: titel, body: text, icon: path.join(ORDNER, 'icon-rund.png') });
  n.on('click', () => { if (fenster) { if (fenster.isMinimized()) fenster.restore(); fenster.focus(); if (ziel) fenster.webContents.send('ziel', ziel); } });
  n.show();
  return true;
});
// Programme und Skripte aus Mails nie direkt starten (Phishing) – nur speichern lassen.
// auch die selteneren Typen, über die Phishing Code startet (z. B. .msc/„GrimResource“, .chm, .xll, ClickOnce, Such- und Bibliotheks-Verknüpfungen)
const AUSFUEHRBAR = /\.(exe|com|scr|pif|bat|cmd|msi|msp|msix|msixbundle|appx|appxbundle|appinstaller|js|jse|vbs|vbe|wsf|wsh|wsc|ws|hta|lnk|url|website|scf|ps1|psm1|psd1|reg|cpl|jar|inf|iso|img|vhdx?|msc|chm|hlp|xll|appref-ms|application|xbap|settingcontent-ms|library-ms|search-ms|searchconnector-ms|diagcab|gadget|onepkg|sct|mde|ade|adp|ins|isp|mst|shb|shs|vxd|sys|dll|ocx)$/i;
behandle('datei:oeffnen', async (name, bytes) => {
  const sicher = String(name || 'Anlage').replace(/[\\/:*?"<>|]/g, '_').replace(/[.\s]+$/, '').slice(0, 120);
  if (AUSFUEHRBAR.test(sicher)) throw new Error(`„${sicher}“ ist ein Programm oder Skript und wird aus Sicherheitsgründen nicht geöffnet. Bitte nur öffnen, wenn der Absender sicher ist: erst speichern, dann prüfen.`);
  const ordner = fs.mkdtempSync(path.join(os.tmpdir(), 'schadensfaelle-'));
  const datei = path.join(ordner, sicher);
  fs.writeFileSync(datei, Buffer.from(bytes));
  // Markierung „aus dem Internet“: Windows SmartScreen und Office (Geschützte Ansicht) warnen dann wie bei Downloads.
  if (process.platform === 'win32') try { fs.writeFileSync(datei + ':Zone.Identifier', '[ZoneTransfer]\r\nZoneId=3\r\n'); } catch {}
  const fehler = await shell.openPath(datei);
  if (fehler) throw new Error(fehler);
  return true;
});
behandle('extern:oeffnen', adresse => {
  if (!/^(mailto:|tel:|sms:|https:)/i.test(String(adresse))) throw new Error('Adresse nicht erlaubt');
  return shell.openExternal(adresse);
});

// ------------------------------ PDF (Angebote, Rechnungen) ------------------------------
/** Erzeugt aus einer fertigen HTML-Seite ein PDF (A4) und liefert es als Base64. */
behandle('pdf:erzeugen', async html => {
  // Über eine Datei statt als data:-Adresse: Electron lehnt Adressen über 2 MB ab, das sind schon ein bis zwei Fotos.
  const ordner = fs.mkdtempSync(path.join(os.tmpdir(), 'schadensfaelle-'));
  const unsichtbar = new BrowserWindow({ show: false, webPreferences: { javascript: false, sandbox: true } });
  try {
    const datei = path.join(ordner, 'seite.html');
    fs.writeFileSync(datei, '\ufeff' + String(html), { mode: 0o600 }); // BOM: immer als UTF-8 lesen
    await unsichtbar.loadFile(datei);
    const pdf = await unsichtbar.webContents.printToPDF({ pageSize: 'A4', printBackground: true, margins: { marginType: 'none' } });
    return Buffer.from(pdf).toString('base64');
  } finally {
    unsichtbar.destroy();
    fs.rm(ordner, { recursive: true, force: true, maxRetries: 3 }, () => {});
  }
});
/** Fragt nach dem Speicherort und legt die Datei dort ab (z. B. ein PDF oder eine Kalenderdatei). */
behandle('datei:speichern', async (vorschlag, base64) => {
  const name = String(vorschlag || 'Datei').replace(/[\\/:*?"<>|]/g, '_').slice(0, 120);
  if (process.env.SCHADEN_TEST) {
    // Tests: ohne Dialog in den Datenordner
    const ziel = path.join(app.getPath('userData'), name);
    fs.writeFileSync(ziel, Buffer.from(String(base64), 'base64'));
    return ziel;
  }
  const { canceled, filePath } = await dialog.showSaveDialog(quelle(), { defaultPath: path.join(app.getPath('documents'), name) });
  if (canceled || !filePath) return '';
  fs.writeFileSync(filePath, Buffer.from(String(base64), 'base64'));
  return filePath;
});

// ------------------------------ Fenster ------------------------------
// Unter Windows sieht die App aus wie eine Windows-11-Anwendung: eigene Titelleiste mit den echten Fenster-Knöpfen
// (Andocken/Snap-Layouts bleiben erhalten), Mica-Hintergrund ab Windows 11 22H2, Akzentfarbe aus den Windows-Einstellungen.
const IST_WINDOWS = process.platform === 'win32';
const windowsBuild = () => (IST_WINDOWS ? Number(String(os.release()).split('.')[2]) || 0 : 0);
const TITEL_HOEHE = 48;
const fensterDatei = () => path.join(app.getPath('userData'), 'fenster.json');
/** Angaben für die Oberfläche: Windows ja/nein, Windows 11, Akzentfarbe, dunkles Design, Höhe der Titelleiste, App-Version. */
function fensterInfo() {
  let akzent = '';
  try { if (IST_WINDOWS) akzent = '#' + systemPreferences.getAccentColor().slice(0, 6); } catch {}
  return { windows: IST_WINDOWS, windows11: windowsBuild() >= 22000, akzent, dunkel: nativeTheme.shouldUseDarkColors, titelHoehe: TITEL_HOEHE, version: app.getVersion() };
}
/** Größe und Lage vom letzten Mal – nur, wenn sie noch auf einen vorhandenen Bildschirm passt. */
function letzteLage() {
  try {
    const l = JSON.parse(fs.readFileSync(fensterDatei(), 'utf8'));
    const sichtbar = screen.getAllDisplays().some(d => l.x < d.workArea.x + d.workArea.width - 80 && l.x + l.width > d.workArea.x + 80 && l.y >= d.workArea.y - 10 && l.y < d.workArea.y + d.workArea.height - 60);
    return sichtbar ? l : { width: l.width, height: l.height, maximiert: l.maximiert };
  } catch { return {}; }
}
/** Merkt Größe, Lage und Maximierung des Hauptfensters für den nächsten Start. */
function lageMerken() {
  if (!fenster || fenster.isDestroyed()) return;
  try { fs.writeFileSync(fensterDatei(), JSON.stringify({ ...fenster.getNormalBounds(), maximiert: fenster.isMaximized() })); } catch {}
}
/** Ein Fenster der App. haupt = das erste (Lage merken, beim Schließen gehen alle zu); sonst ein Unterfenster für mehrere Dinge gleichzeitig. */
function fensterBauen(url, haupt, klein = false) {
  const lage = haupt ? letzteLage() : klein ? { width: 960, height: 860 } : { width: 1100, height: 800 }; // losgekoppelte Mail: Lesefenster
  // Nie größer als der Arbeitsbereich (sonst ragt das Fenster über den Rand, Knöpfe sind unerreichbar – z. B. nach Wechsel des Bildschirms)
  const ar = screen.getDisplayNearestPoint(lage.x != null ? { x: lage.x, y: lage.y } : screen.getCursorScreenPoint()).workArea;
  const breite = Math.min(lage.width || 1280, ar.width), hoehe = Math.min(lage.height || 860, ar.height);
  const w = new BrowserWindow({
    width: breite, height: hoehe, ...(lage.x != null ? { x: Math.max(ar.x, Math.min(lage.x, ar.x + ar.width - breite)), y: Math.max(ar.y, Math.min(lage.y, ar.y + ar.height - hoehe)) } : {}), minWidth: Math.min(380, ar.width), minHeight: Math.min(500, ar.height),
    title: 'Ayse CRM', icon: path.join(ORDNER, 'icon-rund.png'), show: false,
    backgroundColor: nativeTheme.shouldUseDarkColors ? '#000000' : '#F2F2F7', // wie die Oberfläche (Apple-Design, kein Mica)
    ...(IST_WINDOWS ? { titleBarStyle: 'hidden', titleBarOverlay: { color: '#00000000', symbolColor: nativeTheme.shouldUseDarkColors ? '#FFFFFF' : '#000000', height: TITEL_HOEHE } } : {}),
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true, nodeIntegration: false, sandbox: true, spellcheck: true },
  });
  if (haupt) {
    if (lage.maximiert) w.maximize();
    for (const e of ['resize', 'move']) w.on(e, () => { clearTimeout(lageMerken.t); lageMerken.t = setTimeout(lageMerken, 600); });
    w.on('close', lageMerken);
    w.on('closed', () => { for (const x of BrowserWindow.getAllWindows()) x.close(); }); // Hauptfenster zu → App zu
  }
  w.webContents.session.setSpellCheckerLanguages(['de-DE']);
  // Links nach außen (Mail, Telefon, Webseiten) öffnen die Programme des Rechners, nicht ein zweites Fenster.
  w.webContents.setWindowOpenHandler(({ url }) => {
    if (/^(https?:|mailto:|tel:)/i.test(url)) shell.openExternal(url);
    return { action: 'deny' };
  });
  w.webContents.on('will-navigate', (e, url) => {
    if (!url.startsWith('app://')) { e.preventDefault(); if (/^(https?:|mailto:|tel:)/i.test(url)) shell.openExternal(url); }
  });
  // Rechtsklick in Textfeldern und auf markiertem Text: das gewohnte Windows-Menü (mit Rechtschreibvorschlägen).
  w.webContents.on('context-menu', (_e, p) => {
    const eintraege = [];
    for (const v of (p.dictionarySuggestions || []).slice(0, 5)) eintraege.push({ label: v, click: () => w.webContents.replaceMisspelling(v) });
    if (p.misspelledWord) eintraege.push({ label: 'Zum Wörterbuch hinzufügen', click: () => w.webContents.session.addWordToSpellCheckerDictionary(p.misspelledWord) }, { type: 'separator' });
    if (p.isEditable) eintraege.push({ label: 'Rückgängig', role: 'undo', enabled: p.editFlags.canUndo }, { type: 'separator' }, { label: 'Ausschneiden', role: 'cut', enabled: p.editFlags.canCut });
    if (p.isEditable || p.selectionText) eintraege.push({ label: 'Kopieren', role: 'copy', enabled: p.editFlags.canCopy });
    if (p.isEditable) eintraege.push({ label: 'Einfügen', role: 'paste', enabled: p.editFlags.canPaste }, { type: 'separator' }, { label: 'Alles auswählen', role: 'selectAll' });
    if (p.linkURL && /^https?:/i.test(p.linkURL)) eintraege.push({ type: 'separator' }, { label: 'Link kopieren', click: () => require('electron').clipboard.writeText(p.linkURL) });
    if (eintraege.length) Menu.buildFromTemplate(eintraege).popup({ window: w });
  });
  // Windows-Tastenkürzel, die sonst das Anwendungsmenü liefern würde: Zoom (Strg +/−/0), F11 Vollbild, Strg+Umschalt+I nur in Tests nicht nötig.
  w.webContents.on('before-input-event', (e, i) => {
    if (i.type !== 'keyDown') return;
    const wc = w.webContents, z = wc.getZoomFactor();
    if (i.control && (i.key === '+' || i.key === '=' || i.code === 'NumpadAdd')) { wc.setZoomFactor(Math.min(2, Math.round((z + 0.1) * 10) / 10)); e.preventDefault(); }
    else if (i.control && (i.key === '-' || i.code === 'NumpadSubtract')) { wc.setZoomFactor(Math.max(0.6, Math.round((z - 0.1) * 10) / 10)); e.preventDefault(); }
    else if (i.control && (i.key === '0' || i.code === 'Numpad0')) { wc.setZoomFactor(1); e.preventDefault(); }
    else if (i.key === 'F11') { w.setFullScreen(!w.isFullScreen()); e.preventDefault(); }
  });
  w.once('ready-to-show', () => w.show());
  w.loadURL(url);
  return w;
}
function erstelleFenster() { fenster = fensterBauen('app://schaden/index.html', true); }
/** Unterfenster mit einem Bereich und ggf. einem Datensatz (#/beleg/…); es teilt den Datenstand mit dem Hauptfenster. */
behandle('fenster:neu', (bereich, ziel, allein) => {
  // encodeURIComponent lässt !~*'() stehen – Mail-IDs enthalten die mitunter
  const b = /^[a-z]{1,20}$/.test(String(bereich)) ? bereich : '', z = /^#\/[\w%@.\/!~*'()-]{0,400}$/.test(String(ziel)) ? ziel : '';
  const x = fensterBauen(`app://schaden/index.html?neben=1${b ? '&bereich=' + b : ''}${allein === true && z ? '&allein=1' : ''}${z}`, false, allein === true && z);
  return x.id;
});
if (IST_WINDOWS) {
  const allen = () => { for (const w of BrowserWindow.getAllWindows()) w.webContents.send('fenster:info', fensterInfo()); };
  systemPreferences.on('accent-color-changed', allen);
  nativeTheme.on('updated', allen);
}
ipcMain.on('fenster:info', e => { e.returnValue = fensterInfo(); });
/** Farben der Titelleiste (Fenster-Knöpfe) passend zum hellen/dunklen Design der Oberfläche. */
behandle('fenster:titelleiste', (farbe, symbol, thema) => {
  if (['light', 'dark', 'system'].includes(thema)) nativeTheme.themeSource = thema; // Fenster-Knöpfe folgen dem Design der App
  const w = quelle();
  if (!IST_WINDOWS || !w) return false;
  w.setTitleBarOverlay({ color: String(farbe || '#F2F2F7'), symbolColor: String(symbol || '#000000'), height: TITEL_HOEHE });
  return true;
});
/** Zähler auf dem Taskleistensymbol (z. B. ungelesene Mails); png = kleines Abzeichen als Data-URL, leer = entfernen. */
behandle('fenster:zaehler', (anzahl, png) => {
  if (!fenster) return false;
  if (IST_WINDOWS) fenster.setOverlayIcon(anzahl && png ? nativeImage.createFromDataURL(String(png)) : null, anzahl ? `${anzahl} ungelesen` : '');
  else if (app.setBadgeCount) app.setBadgeCount(Number(anzahl) || 0);
  return true;
});
behandle('fenster:blinken', () => { if (fenster && !fenster.isFocused()) fenster.flashFrame(true); return true; });
behandle('fenster:zoom', f => { const w = quelle(); if (w) w.webContents.setZoomFactor(Math.max(0.6, Math.min(2, Number(f) || 1))); return w ? w.webContents.getZoomFactor() : 1; });

app.on('second-instance', () => { if (fenster) { if (fenster.isMinimized()) fenster.restore(); fenster.focus(); } });
app.on('window-all-closed', () => app.quit());
app.whenReady().then(() => {
  update = webUpdate({ datenOrdner: app.getPath('userData'), appOrdner: ORDNER, appVersion: app.getVersion(), holen: u => net.fetch(u, { cache: 'no-store' }) });
  update.beimStart();
  protocol.handle('app', anfrage => {
    const pfad = decodeURIComponent(new URL(anfrage.url).pathname);
    const neu = update.datei(pfad.replace(/^\/+/, '') || 'index.html');
    if (neu) return net.fetch(pathToFileURL(neu).toString());
    const datei = path.normalize(path.join(ORDNER, pfad));
    if (!datei.startsWith(ORDNER + path.sep)) return new Response('Nicht gefunden', { status: 404 });
    return net.fetch(pathToFileURL(datei).toString());
  });
  if (process.env.SCHADEN_TEST) {
    // Tests sprechen nie die echte Cloud an.
    session.defaultSession.webRequest.onBeforeRequest({ urls: ['https://script.google.com/*', 'https://*.googleusercontent.com/*'] }, (_d, cb) => cb({ cancel: true }));
  }
  Menu.setApplicationMenu(null);
  erstelleFenster();
});
