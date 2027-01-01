# Verfahrensdokumentation der Kasse (Deutschland)

Diese Dokumentation beschreibt, was die Kasse von DesKilo in einem deutschen Unternehmen tut. Sie ist die
Vorlage der Verfahrensdokumentation nach den GoBD (Rz. 151 ff.) für den Teil „elektronisches Aufzeichnungssystem“.
Der Betreiber ergänzt sie um seine Organisation: wer die Kasse bedient, wer sie einrichtet, wo die Daten
aufbewahrt werden und wer prüft. Sie beschreibt das Verhalten der Anwendung, nicht ihre interne Sicherung.

Stand: Dezember 2026 (#4370, #4934). Rechtsgrundlagen: § 146a AO, KassenSichV, AEAO zu § 146a,
DSFinV-K (BMF-Bekanntmachung vom 30. Oktober 2026 zur Version 3.0).

## 1. Aufbau der Kasse

- **Kasse** (Kassenplatz): jede Kasse des Unternehmens hat einen Namen, einen Standort und eine Kennung. Eine Kasse
  verkauft in einer **Kassensitzung**, die mit dem Wechselgeld geöffnet und mit der Zählung geschlossen wird; der
  **Tagesabschluss** fasst die geschlossenen Sitzungen eines Geschäftstags zusammen.
- **TSE**: die zertifizierte technische Sicherheitseinrichtung ist eine Cloud-TSE des Anbieters fiskaly
  (SIGN DE). Das Unternehmen verbindet seine TSS (technische Sicherheitseinrichtung des Anbieters) einmal; jede Kasse
  wird dort als eigener Client registriert.
- **Belege**: jeder Verkauf, jede Korrektur und jede Zahlung einer Rechnung an der Kasse ist ein unveränderlicher
  Beleg mit eigener Nummer. Eine Korrektur ist ein neuer Beleg, der den ursprünglichen nennt; ein Beleg wird nie
  geändert oder gelöscht.

## 2. Seriennummern

- Die **Seriennummer der TSE** und die **Seriennummer des Clients** (der Kasse) gibt die TSE bei jeder Signatur
  zurück. Sie werden unverändert mit jedem Beleg gespeichert und auf ihm gedruckt.
- Welche TSE wann in Gebrauch war, ergibt sich aus den signierten Transaktionen: erste und letzte Signatur je
  Seriennummer. Eine ersetzte TSE endet mit dem Beginn ihrer Nachfolgerin.
- Die Zertifizierungs-ID der TSE erfasst der Inhaber bei der Inbetriebnahme als Nachweis (siehe 4).

## 3. Einrichtung

1. Der Inhaber schaltet **TSE an der Kasse (Deutschland)** ein und legt die Kassen an.
2. Der Inhaber verbindet die TSS: ihre ID, Test- oder Livebetrieb, API-Schlüssel, API-Secret und Admin-PIN. Die
   Geheimnisse werden auf dem Server verwahrt und nie wieder angezeigt.
3. Jede Kasse registriert sich beim ersten Signieren als Client der TSS.
4. Die Kassenpflicht (`counter.fiscal_obligation` = Kassenpflicht) gilt für das Unternehmen; ohne sie signiert die
   Kasse nicht.

## 4. Inbetriebnahme und Außerbetriebnahme

- **Inbetriebnahme**: die Bereitschaftsanzeige der Kasse nennt unter „Inbetriebnahme“, was fehlt: die
  TSE-Zertifizierung der verbundenen TSS, die Client-Registrierung jeder Kasse und eine TSS im Livebetrieb. Der
  Inhaber erfasst jeden Nachweis mit seiner Referenz; ein Nachweis für eine andere TSS, einen anderen Standort oder
  nach seinem Ablaufdatum zählt nicht mehr. Standardmäßig warnt die Prüfung nur; im Modus „Durchsetzen“ verkauft
  eine nicht in Betrieb genommene Kasse nicht.
- **Außerbetriebnahme einer Kasse**: eine Kasse wird deaktiviert, nie gelöscht; ihr Ende der Nutzung ist der
  Zeitpunkt der Deaktivierung.
- **Außerbetriebnahme einer TSE**: wird die TSS ersetzt, endet die alte TSE mit der ersten Signatur der neuen. Die
  Daten der alten TSE bleiben mit ihren Belegen gespeichert.

## 5. Mitteilung an das Finanzamt (§ 146a Abs. 4 AO)

- Der **Mitteilungsbogen** (Kassenseite → Steuerexport → Mitteilungsbogen) listet aus den gespeicherten Daten je
  Kasse den Namen, die Kennung und den Zeitraum der Nutzung, je TSE die Seriennummer, die Art (Anbieter und
  Betriebsart) und den Zeitraum der Nutzung, sowie die erfassten Zertifizierungsreferenzen.
- Die Mitteilung macht der **Betreiber selbst über ELSTER**. Die Anwendung übermittelt nichts; sie bietet die
  Übersicht zum Kopieren an.
- **Nachweis des Betreibers**: der Betreiber bewahrt die ELSTER-Übermittlungsbestätigung bei dieser Dokumentation
  auf und erfasst ihre Referenz als Nachweis der Inbetriebnahme, sobald die Anwendung dafür eine Art anbietet.

## 6. Ablauf eines Verkaufs

1. Die erste Position im Warenkorb startet die TSE-Transaktion; jede Änderung des Warenkorbs aktualisiert dieselbe
   Transaktion.
2. Die Zahlung beendet die Transaktion: die TSE signiert die Beträge je Steuersatz und je Zahlart. Erst dann wird
   der Beleg nummeriert und abgeschlossen.
3. Der Beleg (Anzeige, Teilen, Druck und jede Kopie aus demselben unveränderlichen Beleg) trägt die
   Transaktionsnummer, Beginn und Ende, den Signaturzähler, die Signatur, die Seriennummern der TSE und der Kasse und
   den QR-Code der DSFinV-K.
4. Ein abgebrochener Verkauf (geleerter Warenkorb, Sitzung geschlossen) wird bei der TSE abgebrochen.
5. **Korrekturen** werden als eigene Transaktion mit den gutgeschriebenen Beträgen signiert; **Erstattungen** und
   **Ein- und Auszahlungen** als eigene Transaktionen (Geldtransfer).
6. **Zahlung einer Rechnung an der Kasse**: als eigener Beleg, von der TSE als Forderungsauflösung signiert, mit dem
   Betrag je Zahlart und ohne Aufteilung nach Umsatzsteuer (die Steuer stand auf der Rechnung). Sie zählt nicht als
   Umsatz. Wird eine solche Zahlung zurückgebucht, signiert die TSE dies
   vor der Belegnummer ebenso, mit negativen Beträgen je Zahlart; der eigene Beleg verweist auf die Zahlung, und die Lade der
   offenen Schicht zahlt den Betrag aus.

## 7. Ausfall der TSE (AEAO zu § 146a Nr. 1.14)

- Antwortet die TSE nicht, bleibt der Verkauf gültig: der Ausfall wird mit seinem Beginn gespeichert, und der Beleg
  druckt **TSE-Ausfall** mit dem Beginn des Ausfalls, ohne Transaktionsnummer und ohne QR-Code.
- Der Ausfall endet mit der nächsten erfolgreichen Signatur.
- Nach der Ausfallgrenze (Einstellung „TSE-Ausfallgrenze (Stunden)“, standardmäßig 48: ein Produktwert, kein
  gesetzlicher Schwellenwert) verkauft die Kasse im Modus „Durchsetzen“ nicht mehr, bis die TSE antwortet oder der
  Inhaber mit Begründung wieder öffnet.
- Der Betreiber dokumentiert die Ursache und die Dauer eines Ausfalls und bewahrt diese Aufzeichnung auf.

## 8. Datenexport und Abruf der Aufzeichnungen

- **Steuerexport** (Kassenseite → Steuerexport): für einen Zeitraum von höchstens einem Jahr schreibt die Anwendung
  die Kassendaten im Format der DSFinV-K als eine ZIP-Datei: Stammdaten, Belege mit Positionen, Zahlarten,
  Steuersätzen und TSE-Transaktionen, Ein- und Auszahlungen, Erstattungen und Tagesabschlüsse, mit `index.xml`.
- Jede **Position** nennt die Menge mit drei und den Preis einer Einheit inkl. USt mit fünf Nachkommastellen; ein Rabatt
  auf die Position ist im Preis enthalten. Bei einer Rücknahme trägt die Menge das Minus, nicht der Preis.
- Die **Version** jedes Datensatzes richtet sich nach seinem **Aufzeichnungsdatum**, nicht nach dem Exportdatum:
  bis zum 31. Dezember 2028 DSFinV-K 2.4, danach 3.0. Die freiwillige frühere Anwendung von 3.0 für Aufzeichnungen
  des Jahres 2028 wird nicht genutzt. Ein Zeitraum über diesen Tag hinweg ergibt einen Ordner je Version.
- Der **Export des TSE-Anbieters** wird unverändert beigefügt, wie der Betreiber ihn heruntergeladen hat.
- Ein Zeitraum mit einer noch offenen Kassensitzung wird abgelehnt („Schließen Sie zuerst jede Kasse“).
- Jeder Export wird mit Person, Zeitpunkt, Zeitraum, Versionen und SHA-256-Prüfsumme festgehalten. Derselbe
  Zeitraum ergibt erneut dieselben Bytes.
- Exportieren dürfen der Inhaber und die Buchhaltung (Recht „Daten exportieren“), nicht die Aushilfen.
- Eine **Kassen-Nachschau** (§ 146b AO) wird mit diesem Export und dem Mitteilungsbogen bedient; die Belege sind
  außerdem in der Anwendung unter „Kassenbelege“ einzeln abrufbar und als Kopie druckbar.
- Die elektronische Übermittlung an die Finanzverwaltung nimmt der Betreiber vor.

## 9. Versionsgeschichte

| Stand | Änderung |
|---|---|
| CS7 (#4369) | Signatur jedes Verkaufs durch die Cloud-TSE; Ausfallverfahren |
| #4611, #4614 | Korrekturen, Erstattungen, Ein- und Auszahlungen signiert |
| #4931 | Transaktion ab der ersten Position, ein Ergebnis je Start |
| #4932 | Inbetriebnahme mit Nachweisen und Ausnahmen; Ausfallgrenze |
| B6 | Erster Belegdruck mit TSE-Werten und QR-Code aus dem unveränderlichen Beleg |
| #5016 | Zahlung einer Rechnung an der Kasse als Forderungsauflösung signiert |
| #4934 | Zurückgebuchte Zahlung einer Rechnung signiert, in der DSFinV-K negativ und mit Verweis auf die Zahlung |
| #4370, #4934 | DSFinV-K-Export nach Aufzeichnungsdatum (2.4 und 3.0), Exportprotokoll, Mitteilungsbogen |
| #5855 | DSFinV-K-Export: Menge und Preis je Einheit statt des Betrags der ganzen Position |

## 10. Offene Punkte (nicht durchgeführt)

- **Prüfung gegen die amtlichen Schemata und Testdaten**: NICHT DURCHGEFÜHRT. Die Tabellen der Version 2.4 folgen der
  Beschreibung der DSFinV-K; die Version 3.0 übernimmt die veröffentlichten Änderungen (Z_NR, BON_NR und TSE_ID als
  Text, TSE_VORGANGSDATEN verpflichtend, TA_NR je Position, Abrechnungskreis im Bonkopf). Jede Exportdatei nennt
  dies in `provenance.txt`.
- **Zeitlich gemessene, unabhängige Extraktionsübung** (Abruf der Daten eines Zeitraums durch eine nicht beteiligte
  Person, mit gemessener Dauer): NICHT DURCHGEFÜHRT.
- **Abnahme durch den bestellten Prüfer** (Steuerberater oder Prüfer des Betreibers): NICHT DURCHGEFÜHRT.
- **Elektronische Übermittlung** an die Finanzverwaltung: Sache des Betreibers.
