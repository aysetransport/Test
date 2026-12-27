package de.aysetransport.schaden

import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.Base64
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * Läuft im Emulator (Workflow android-pdf.yml): Die Web-App legt eine vollständige Rechnung an und erzeugt über den
 * echten Android-Weg (window.desktop.pdf → Geraet.pdf → Druck-Adapter der WebView) das Beleg-PDF; belegPdf bettet
 * die XRechnung ein (ZUGFeRD). Beide PDFs landen in files/zugferd/, der Workflow prüft sie mit veraPDF (PDF/A-3b).
 */
@RunWith(AndroidJUnit4::class)
class ZugferdPdfTest {

    @Test
    fun rechnungsPdfTraegtXRechnung() {
        ActivityScenario.launch(MainActivity::class.java).use { szene ->
            fun js(code: String): String? {
                var ergebnis: String? = null
                val fertig = CountDownLatch(1)
                szene.onActivity { it.webView.evaluateJavascript(code) { r -> ergebnis = r; fertig.countDown() } }
                fertig.await(30, TimeUnit.SECONDS)
                return ergebnis
            }
            fun warte(code: String, sekunden: Int): String {
                repeat(sekunden * 2) {
                    val r = js(code)
                    if (r != null && r != "null" && r != "false") return r
                    Thread.sleep(500)
                }
                throw AssertionError("Zeitüberschreitung bei: $code")
            }

            warte("typeof belegPdf === 'function' && typeof S !== 'undefined' && !!S.einstellungen", 90)
            js(START)
            val antwort = JSONObject(JSONArray("[" + warte("window.__zf ? JSON.stringify(window.__zf) : null", 120) + "]").getString(0))
            assertTrue(antwort.optString("fehler"), !antwort.has("fehler"))

            var ordner: File? = null
            szene.onActivity { ordner = File(it.filesDir, "zugferd").apply { mkdirs() } }
            File(ordner, "android-original.pdf").writeBytes(Base64.getDecoder().decode(antwort.getString("roh")))
            File(ordner, "android-zugferd.pdf").writeBytes(Base64.getDecoder().decode(antwort.getString("pdf")))

            assertEquals("Pflichtangaben vollständig", "[]", antwort.getJSONArray("luecken").toString())
            assertTrue("XRechnung eingebettet (sonst Rückfall auf PDF + XML)", antwort.getBoolean("xml"))
            assertTrue("eingebettete XML ist die XRechnung des Belegs", antwort.getBoolean("gleich"))
        }
    }

    private companion object {
        /** Gleiche Testdaten wie der Web-Test „E-Rechnung: XRechnung (CII)…“. */
        const val START = """
window.__zf = null;
(async () => {
  try {
    S.einstellungen.bearbeiter = 'Max Mustermann';
    S.einstellungen.rechnung = { ...rechnungsDaten(), name: 'Ayse Transport UG', strasse: 'Musterstraße 1', plzOrt: '12345 Musterstadt', telefon: '0123 456789', email: 'info@example.de',
      ustId: 'DE987654321', steuer: '126/5000/1234', iban: 'DE89 3704 0044 0532 0130 00', bic: 'COBADEFFXXX', bank: 'Musterbank' };
    const fid = uuid(); S.auftraggeber[fid] = { id: fid, name: 'Muster Möbel', rechtsform: 'GmbH', ustId: 'DE123456789', kundennummer: 'K-100', geaendertAm: jetztIso() };
    Aktionen.crmSpeichern('adressen', { firmaId: fid, art: 'RECHNUNG', strasse: 'Industriestraße 5', plz: '47803', ort: 'Krefeld' });
    Aktionen.crmSpeichern('ansprechpartner', { firmaId: fid, name: 'Buchhaltung', thema: 'Abrechnung', email: 'rechnung@example.com' });
    const id = BelegAktionen.neu('RECHNUNG', fid);
    BelegAktionen.speichern({ ...S.belege[id], status: 'OFFEN', datum: '2026-11-20', faelligAm: '2026-12-04', leistungVon: '2026-11-01', leistungBis: '2026-11-15',
      positionen: JSON.stringify([{ bez: 'Tourpauschale Krefeld & Umgebung', einheit: 'pro Tour', menge: 12, einzelCent: 55025 }, { bez: 'Montage', einheit: 'Std', menge: 3.5, einzelCent: 4500 }]) });
    const b = S.belege[id], roh = await window.desktop.pdf(belegHtml(b)), r = await belegPdf(b);
    const gleich = r.xml && (await eRechnungAusPdf(Uint8Array.from(atob(r.pdf), c => c.charCodeAt(0)))) === eRechnungXml(b);
    window.__zf = { roh, pdf: r.pdf, xml: r.xml, gleich, luecken: eRechnungLuecken(b) };
  } catch (e) { window.__zf = { fehler: String((e && e.stack) || e) }; }
})();
'gestartet'
"""
    }
}
