<!-- anchor: user.invoicing.overview -->
## Steuern, Rechnungsstellung und Buchhaltung

Für Inhaber und Abrechnungsadministratoren: wer Sie als Verkäufer sind, wie die Umsatzsteuer behandelt wird, wohin E-Rechnungen gehen, wie Ihre Dokumente aussehen und wie der monatliche Rhythmus aus Ausstellen, Versenden und Nachfassen von Rechnungen abläuft.

> **Achtung** DesKilo druckt, was Sie angeben, und prüft, ob die erforderlichen Angaben vorhanden sind. Es bescheinigt weder Ihre Rechnungen noch Ihre Umsatzsteuerbehandlung noch Ihre Buchführung. Wo ein Abschnitt unten „mit Ihrer Buchhaltung klären“ sagt, tun Sie das bitte.

In diesem Kapitel:
- Was die App selbst ausstellt und was bei Ihrer Steuerberatung bleibt
- Ihre rechtliche Identität und die Angaben, die auf jeder Rechnung stehen
- Umsatzsteuer: Regime, Nummer, Sätze, Gruppen und die periodische Erklärung
- E-Rechnung: wohin die maschinenlesbare Rechnung gesendet wird
- Die PDF-Vorlage der Rechnung und der Berichtseditor
- Einen Monat ausstellen und abschließen: der Bildschirm Rechnungsstellung, das Abrechnen des Monats, eine Rechnung und ein Kunde, Zahlungen und Gutschriften, der Monatsabschluss-Assistent, das Zusammenfassen, gemeinsame Ausgaben
- Zahlungserinnerungen
- Das Rechnungsregister, Buchhaltungsexporte und Business-Analysen

<!-- anchor: user.invoicing.scope -->
### Was die App ausstellt und was bei Ihrer Steuerberatung bleibt

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten wissen, bevor Sie sich darauf verlassen, welche Rechnungen DesKilo selbst ausstellt und welche Sie weiterhin mit Ihrer Steuerberatung ausstellen. Das ist der Umfang dieser Version.

| Situation | In der App | Außerhalb der App |
|---|---|---|
| Ein Space in der Europäischen Union, im Vereinigten Königreich, in der Schweiz oder in Kanada, ob er Umsatzsteuer berechnet oder nicht | Rechnungen ausgestellt, nummeriert, versendet und verfolgt | — |
| Ein Platz, ein Büro oder ein Raum, für jeden Kunden, auch im Ausland | Mit Ihrer Umsatzsteuer ausgestellt: Ort der Leistung ist das Gebäude | — |
| Arbeiten an einem Gebäude oder Grundstück im Ausland, für ein Unternehmen | Ohne Umsatzsteuer ausgestellt, sobald Sie bestätigt haben, dass der Kunde sie dort schuldet | Privatkunden und eine Registrierung für die Mehrwertsteuer im Ausland, mit Ihrer Steuerberatung |
| Ein Space in einem anderen Land | Buchungen, Abrechnungen und Zahlungen | Die Rechnungen, mit Ihrer Steuerberatung |
| Ware für einen Kunden im Ausland, verkauft von einem Unternehmen in Frankreich oder Deutschland | Ohne Umsatzsteuer ausgestellt, wenn [jede Voraussetzung](help:user.money.goods-abroad) erfüllt ist | Die abgelehnten Fälle, mit Ihrer Steuerberatung |
| Eine allgemeine Dienstleistung an ein Unternehmen in einem anderen EU-Land | Ohne Umsatzsteuer ausgestellt (Reverse-Charge), sobald dessen USt-IdNr. als gültig bestätigt wurde | Die Rechnung ohne diese Prüfung, mit Ihrer Steuerberatung |
| Befreiter Käufer | Beim Mitglied erfasst | Die Rechnungen, mit Ihrer Steuerberatung |
| E-Rechnung | Die Datei nach EN 16931, an die von Ihnen eingerichtete Plattform übermittelt | Die Wahl der Plattform und was das nationale Verfahren von Ihnen verlangt |
| Buchhaltung | Exporte, aus Rechnungen und Zahlungen neu aufgebaut | Das Hauptbuch, der Abschluss und die Bücher |
| Umsatzsteuer-Voranmeldung | Die Beträge, aus Rechnungen und Zahlungen berechnet | Die Abgabe beim Finanzamt |

**Gut zu wissen**

- Die E-Rechnung hat drei Schritte: DesKilo erzeugt die strukturierte Rechnung; der Connector übermittelt sie an Ihre Plattform; die Plattform stellt sie dem Kunden und der Behörde nach dem nationalen Verfahren zu. Eine gültige Datei ist nur der erste Schritt.
- In Frankreich darf nur eine zugelassene Plattform (plateforme agréée) Rechnungen im Rahmen der Reform übermitteln, und DesKilo ist keine: Richten Sie die Plattform Ihrer Wahl ein. Alle betroffenen Unternehmen müssen ab dem 1. September 2026 E-Rechnungen empfangen können; kleine und mittlere Unternehmen und Kleinstunternehmen müssen sie ab dem 1. September 2027 ausstellen.
- DesKilo führt keine doppelte Buchführung: Ihre Steuerberatung ergänzt die exportierten Dateien.
- Diese Tabelle ändert sich mit der App. Wenn eine Zeile in die App wandert, sagt dieser Abschnitt es.

**Siehe auch:** [Eine Rechnung ausstellen](help:user.invoicing.new-invoice) · [Die E-Rechnungs-Plattform](help:user.money.einvoice.overview) · [Buchhaltungsexporte](help:user.invoicing.accounting-export) · [Steuerregime](help:user.money.vat.regime)

<!-- anchor: user.money.legal.identity -->
### Ihre rechtliche Identität

**Zielgruppe:** Inhaber

Sie möchten, dass Ihre Rechnungen Sie richtig benennen: wer Sie sind, wie Sie eingetragen sind und wie Sie Umsatzsteuer berechnen.

**Schritte**

1. Öffnen Sie [Workspace](app:/workspace-settings?section=payments) und tippen Sie auf **Rechtliche Identität & E-Rechnung**, oder gehen Sie direkt zu [Rechtliche Identität & E-Rechnung](app:/legal-identity).
2. Arbeiten Sie von oben nach unten: zuerst das Steuerregime, dann die Kennungen, die Adresse und die **Rechnungsangaben**.
3. Tippen Sie auf **Speichern**: Die Schaltfläche bleibt unter der Seite sichtbar und wird angeboten, sobald sich etwas geändert hat. In einem breiten Fenster steht der Name jedes Abschnitts neben seinen Feldern.

**Gut zu wissen**

- Der Bildschirm zeigt nur die Felder, die Ihr Steuerregime braucht: Der Grund, warum keine Umsatzsteuer berechnet wird, wird nur gefragt, wenn Sie keine berechnen. Ändern Sie das Regime, folgt das Formular.
- Verzugszinsen, Mahnpauschale und Skonto stehen dort, wo das Recht Ihres Landes sie auf der Rechnung an ein Unternehmen verlangt (zum Beispiel Frankreich).
- Ein Feld, das Ihr Regime oder Land nicht nutzt, bleibt sichtbar, solange es einen Wert enthält: Nichts Gespeichertes wird je ausgeblendet.
- Bereits ausgestellte Rechnungen behalten die Identität, mit der sie signiert wurden. Eine Änderung gilt für die nächsten.
- Nur Inhaber können diesen Bildschirm öffnen.

**Siehe auch:** [Steuerregime](help:user.money.vat.regime) · [Art der Organisation](help:user.money.legal.seller-kind) · [E-Rechnung](help:user.money.einvoice.overview)

<!-- anchor: user.money.legal.seller-kind -->
### Art der Organisation

**Zielgruppe:** Inhaber

Sie führen entweder ein Unternehmen oder einen gemeinnützigen Verein, und Ihre Rechnungen sollen entsprechend lauten.

<p><img src="images/user-money-legal-seller-kind--f.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie [Rechtliche Identität & E-Rechnung](app:/legal-identity) und blättern Sie zu den **Rechnungsangaben**.
2. Wählen Sie **Unternehmen** oder **Verein (gemeinnützig)**.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Bei einem Verein ändern sich die Beispieltexte (zum Beispiel eine Eintragung wie RNA statt eines Handelsregisters). Welche Zahlungsklauseln gedruckt werden, hängt von Ihrem Land und von der Eigenschaft des Kunden ab, nicht von der Organisationsform.
- Ein Verein ohne wirtschaftliche Tätigkeit liegt normalerweise außerhalb der Umsatzsteuer. Der Bildschirm warnt Sie, wenn Sie für einen Verein „steuerfrei“ wählen; klären Sie die richtige Wahl mit Ihrer Buchhaltung.

**Siehe auch:** [Kundeneigenschaft](help:user.money.legal.customer-capacity) · [Steuerregime](help:user.money.vat.regime)

<!-- anchor: user.money.legal.customer-capacity -->
### Standard-Kundeneigenschaft

**Zielgruppe:** Inhaber

Geschäftskunden und Privatpersonen schulden nicht dieselben Zahlungsklauseln. Sie legen den Standard für den Workspace fest.

<p><img src="images/user-money-legal-customer-capacity--f.de.jpg" width="280"></p>

**Schritte**

1. Suchen Sie bei den **Rechnungsangaben** die **Standard-Kundeneigenschaft**.
2. Wählen Sie **Nicht angegeben**, **Unternehmer** oder **Verbraucher**.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Die gesetzlichen Standardwerte für Verzugszinsen, Beitreibungspauschale und Skonto gelten nur für Geschäftskunden eines Space in Frankreich; für andere Länder wird nichts gedruckt, außer was Sie selbst geschrieben haben. Ein Verbraucher erhält die Beitreibungspauschale nie.
- Die eigene Kundeneigenschaft eines Mitglieds hat Vorrang vor diesem Standard.
- Jede Rechnung behält die Klauseln, mit denen sie ausgestellt wurde.

**Siehe auch:** [Verzugszinsen](help:user.money.legal.late-penalty) · [Beitreibungspauschale](help:user.money.legal.recovery)

<!-- anchor: user.money.legal.legal-form -->
### Rechtsform und Kapital

**Zielgruppe:** Inhaber

Ihre Rechnungen nennen die Rechtsform Ihres Unternehmens und, wo es zutrifft, sein Stammkapital.

<p><img src="images/user-money-legal-legal-form--f.de.jpg" width="280"></p>

**Schritte**

1. Tippen Sie bei den **Rechnungsangaben** auf **Rechtsform & Kapital**.
2. Wählen Sie unter **Rechtsform** die Form Ihres Unternehmens aus der Liste Ihres Landes, zum Beispiel GmbH oder UG.
3. Hat die Form ein Stammkapital, geben Sie es unter **Kapital** ein. Die Zeile darunter zeigt die Angabe so, wie Rechnungen sie drucken, zum Beispiel „GmbH, Stammkapital 25.000 €“.
4. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Steht Ihre Form nicht in der Liste, wählen Sie **Andere: eigenen Text behalten** und geben die Zeile so ein, wie sie gedruckt werden soll, bis zu 300 Zeichen (ein Verein könnte „Eingetragener Verein“ schreiben).
- In einem Land ohne Liste geben Sie die Zeile selbst ein.
- Haben Sie die Zeile eingegeben, bevor es die Liste gab, und liest sie sich als eine Form der Liste, bietet der Bildschirm diesen Eintrag an; tippen Sie auf **Übernehmen** oder behalten Sie Ihren Text.
- Klären Sie den genauen Wortlaut, der für Ihre Rechtsform vorgeschrieben ist, mit Ihrer Buchhaltung.

**Siehe auch:** [Handelsregister](help:user.money.legal.registration)

<!-- anchor: user.money.legal.registration -->
### Handelsregister

**Zielgruppe:** Inhaber

Sie zeigen, wo Ihre Organisation eingetragen ist.

<p><img src="images/user-money-legal-registration--f.de.jpg" width="280"></p>

**Schritte**

1. Tippen Sie bei den **Rechnungsangaben** auf **Handelsregister**.
2. Geben Sie die Eintragungszeile ein, zum Beispiel „Amtsgericht München, HRB 123456“. Ein Verein könnte eine Vereinsregisternummer eingeben, und eine SIRET, falls er eine hat.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Diese Zeile ist eine Angabe, die auf dem Dokument gedruckt wird. Die Kennung, die die E-Rechnung selbst braucht, ist je nach Regime die [Registernummer](help:user.money.legal.legal-id) oder die [Umsatzsteuer-ID](help:user.money.vat.number).

**Siehe auch:** [Rechtsform und Kapital](help:user.money.legal.legal-form)

<!-- anchor: user.money.legal.payment-terms -->
### Zahlungsbedingungen

**Zielgruppe:** Inhaber

Sie geben an, wann Rechnungen fällig sind.

<p><img src="images/user-money-legal-payment-terms--f.de.jpg" width="280"></p>

**Schritte**

1. Tippen Sie bei den **Rechnungsangaben** auf **Zahlungsbedingungen**.
2. Geben Sie Ihre Bedingungen ein, zum Beispiel „Zahlung innerhalb von 30 Tagen ab Rechnungsdatum“.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Bleibt das Feld leer, drucken Rechnungen „Zahlung bei Erhalt.“
- Ein Mitglied kann eigene Zahlungsbedingungen haben; diese werden dann auf den Dokumenten dieses Mitglieds gedruckt.
- Mahnungen lesen diesen Text nicht: Sie zählen ab dem Rechnungsdatum plus **Tage zum Bezahlen vor der ersten Erinnerung** in den Mahnregeln. Die Zahlungsbedingungen sind nur das, was das Dokument druckt. Die erste ist am Tag danach fällig.

**Siehe auch:** [Mahnregeln](help:user.money.reminders.rules)

<!-- anchor: user.money.legal.late-penalty -->
### Verzugszinsen

**Zielgruppe:** Inhaber

Sie geben an, was bei verspäteter Zahlung gilt.

<p><img src="images/user-money-legal-late-penalty--f.de.jpg" width="280"></p>

**Schritte**

1. Tippen Sie bei den **Rechnungsangaben** auf **Verzugszinsen**.
2. Geben Sie Ihre Klausel ein oder lassen Sie das Feld leer.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Bleibt das Feld leer, wird nichts für Sie erfunden, außer bei einem Space in Frankreich, der einem Geschäftskunden eine Rechnung stellt: Dann wird der gesetzliche Wortlaut gedruckt (das Dreifache des gesetzlichen Zinssatzes).
- Klären Sie mit Ihrer Buchhaltung, welche Klausel für Ihr Land gilt.

**Siehe auch:** [Standard-Kundeneigenschaft](help:user.money.legal.customer-capacity)

<!-- anchor: user.money.legal.recovery -->
### Beitreibungspauschale

**Zielgruppe:** Inhaber

Sie geben die feste Pauschale für Beitreibungskosten an.

<p><img src="images/user-money-legal-recovery--f.de.jpg" width="280"></p>

**Schritte**

1. Tippen Sie bei den **Rechnungsangaben** auf **Mahnpauschale**.
2. Geben Sie Ihre Klausel ein oder lassen Sie das Feld leer.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Bleibt das Feld leer, wird die feste Pauschale von 40 € nur auf Rechnungen eines Space in Frankreich an einen Geschäftskunden gedruckt.
- Ein Verbraucher erhält diese Angabe nie.

**Siehe auch:** [Standard-Kundeneigenschaft](help:user.money.legal.customer-capacity)

<!-- anchor: user.money.legal.escompte -->
### Skonto

**Zielgruppe:** Inhaber

Sie geben an, ob frühes Zahlen einen Nachlass bringt.

<p><img src="images/user-money-legal-escompte--f.de.jpg" width="280"></p>

**Schritte**

1. Tippen Sie bei den **Rechnungsangaben** auf **Skonto**.
2. Geben Sie die Bedingungen Ihres Nachlasses ein oder lassen Sie das Feld leer.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Bleibt das Feld leer, drucken Rechnungen eines Space in Frankreich an einen Geschäftskunden „Kein Skonto bei früher Zahlung.“; anderswo entfällt die Zeile, sofern Sie keine schreiben.

**Siehe auch:** [Zahlungsbedingungen](help:user.money.legal.payment-terms)

<!-- anchor: user.money.legal.insurance -->
### Berufshaftpflicht

**Zielgruppe:** Inhaber

Wenn Ihre Tätigkeit verlangt, dass Sie Ihre Berufshaftpflichtversicherung nennen, wird sie auf Ihren Rechnungen gedruckt.

<p><img src="images/user-money-legal-insurance--f.de.jpg" width="280"></p>

**Schritte**

1. Tippen Sie bei den **Rechnungsangaben** auf **Berufshaftpflicht**.
2. Geben Sie den Versicherer, die Police und den räumlichen Geltungsbereich so ein, wie sie lauten sollen.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Es gibt keinen Standard: Ein leeres Feld druckt nichts.
- Ob Sie die Angabe machen müssen, hängt von Ihrer Tätigkeit ab. Fragen Sie Ihre Buchhaltung.

**Siehe auch:** [Besondere Angaben](help:user.money.legal.special-mentions)

<!-- anchor: user.money.legal.special-mentions -->
### Besondere Angaben

**Zielgruppe:** Inhaber

Eine eigene Zeile, die auf jeder Rechnung stehen muss.

<p><img src="images/user-money-legal-special-mentions--f.de.jpg" width="280"></p>

**Schritte**

1. Tippen Sie bei den **Rechnungsangaben** auf **Besondere Angaben**.
2. Geben Sie den Text ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Ist das Feld leer, wird nichts gedruckt.
- Unter den Angaben legt das **Adressfenster**, sobald die Funktion **Adressfenster** eingeschaltet ist, fest, wo die Adresse des Empfängers sitzt, damit sie durch ein Fensterkuvert sichtbar ist.

**Siehe auch:** [Die PDF-Vorlage der Rechnung](help:user.money.reports.invoice-template)

<!-- anchor: user.money.vat.regime -->
### Steuerregime

**Zielgruppe:** Inhaber

Sie erklären, wie Ihre Organisation umsatzsteuerlich dasteht. Die Wahl entscheidet, welche Nummer Ihre Dokumente brauchen.

<p><img src="images/user-money-vat-regime--f.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie [Rechtliche Identität & E-Rechnung](app:/legal-identity).
2. Wählen Sie unter **Berechnen Sie Umsatzsteuer?** **Unsere Tätigkeit unterliegt nicht der Umsatzsteuer (Verein, öffentliche Einrichtung)**, **Wir liegen unter der Grenze für Kleinunternehmer** oder **Wir berechnen Umsatzsteuer**.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Nicht der Umsatzsteuer unterliegend: Es wird keine Umsatzsteuer-ID gedruckt; die Registernummer identifiziert Sie.
- Unter der Grenze für Kleinunternehmer: Ihre Umsatzsteuer-ID, falls Sie eine haben, sonst Ihre Registernummer. Berechnen Sie Umsatzsteuer, wird Ihre Umsatzsteuer-ID verlangt.
- Die Wahl des Regimes ist eine steuerliche Entscheidung, keine Software-Einstellung. Klären Sie sie mit Ihrer Buchhaltung, bevor Sie Rechnungen ausstellen.
- In dieser Version stellt die App Rechnungen selbst aus, für Spaces in den Mitgliedstaaten der Europäischen Union, im Vereinigten Königreich, in der Schweiz und in Kanada, an inländische Kunden, gleich welche der drei Antworten Sie geben. In Spanien, Italien, Polen und Rumänien muss zuerst die nationale Rechnungsplattform für Ihren Betrieb geöffnet sein. Anderswo führen Sie die Kontoauszüge hier weiter und stellen Rechnungen außerhalb der App aus.

**Siehe auch:** [Umsatzsteuer-ID](help:user.money.vat.number) · [Registernummer](help:user.money.legal.legal-id)

<!-- anchor: user.money.vat.small-business-limit -->
### Die Grenze für Kleinunternehmer

**Zielgruppe:** Inhaber

Ein Betrieb unter der Grenze für Kleinunternehmer berechnet keine Umsatzsteuer. DesKilo vergleicht Ihren Umsatz des Jahres mit den Grenzen Ihres Landes und sagt Ihnen, wenn er sich einer nähert oder sie überschreitet.

**Schritte**

1. Öffnen Sie [Rechnungsstellung](app:/invoices) und klappen Sie **Rechtliche Hinweise** auf. Wenn Sie an einer Kasse verkaufen, steht derselbe Hinweis auf der Seite **Tagesabschluss**.
2. Lesen Sie Ihren Umsatz, den Anteil der Kasse, die Grenze und den Tag, an dem sie überschritten wurde.
3. Sagt der Hinweis, dass die Verkäufe der Kasse jetzt mitzählen, tippen Sie auf **Ich habe das gelesen**. Für diese Grenze und dieses Jahr kommt er nicht wieder.
4. Endet Ihre Befreiung, ändern Sie Ihre Antwort auf **Berechnen Sie Umsatzsteuer?** in [Rechtliche Identität & E-Rechnung](app:/legal-identity).

**Gut zu wissen**

- Es zählen Ihre Rechnungen und die Verkäufe Ihrer Kasse, ohne Umsatzsteuer, nach den Tagen Ihres Betriebs. Gutschriften und Korrekturen an der Kasse werden abgezogen. Eine an der Kasse bezahlte Rechnung zählt einmal, als Rechnung.
- Der Hinweis erscheint für Betriebe in Deutschland und in Frankreich. Ein Umsatz genau in Höhe der Grenze hat sie nicht überschritten.
- In Deutschland endet die Befreiung bei der ersten Grenze mit dem Jahr, bei der zweiten ab dem Tag, an dem sie überschritten wird.
- In Frankreich gelten für einen Betrieb, der Waren verkauft, zwei Paare von Grenzen: alles, was er verkauft, gegen die Grenzen für Waren, und seine Dienstleistungen allein gegen die Grenzen für Dienstleistungen. Ohne Waren gelten nur die Grenzen für Dienstleistungen.
- Rechnungen, die nicht sagen, ob Waren oder eine Dienstleistung verkauft wurden, zählen als Dienstleistungen. Vor Ort verzehrte Speisen und Beherbergung gehören in Frankreich zu den Waren, die App erkennt sie aber nicht.
- Rechnungen und Belege in einer anderen Währung werden genannt und nicht mitgezählt. Der Verkauf von Betriebsausstattung zählt hier mit, obwohl das französische Recht ihn ausnimmt: Ziehen Sie ihn selbst ab.
- In Deutschland zählt eine Rechnung am Tag ihrer Zahlung, eine Teilzahlung mit ihrem Anteil. Eine Gutschrift wird abgezogen, wenn Sie das Geld zurückgeben. Was berechnet und noch nicht bezahlt ist, steht mit seiner Summe neben dem Umsatz und zählt noch nicht.
- Ist eine Rechnung in Deutschland oder in Frankreich als bezahlt vermerkt, aber kein Zahlungstag festgehalten, nennt der Hinweis sie und zählt sie nicht mit.
- In Frankreich gilt seit dem 1. Juli 2026 eine neue Regel, und die App wendet sie für 2026 und jedes spätere Jahr an: Es zählt der Tag, an dem die Umsatzsteuer fällig würde. Eine Dienstleistung zählt am Tag ihrer Zahlung, oder am Tag ihrer Rechnung, wenn Sie das für Ihre Umsatzsteuer gewählt haben. Waren zählen am Tag ihrer Lieferung, oder am Tag der Rechnung, wenn sie keinen Liefertag nennt.
- Für 2025 und frühere Jahre in Frankreich und in jedem anderen Land zählt die App eine Rechnung am Tag ihrer Ausstellung. Eine Rechnung für eine Dienstleistung in Frankreich, die im Dezember 2025 ausgestellt und im Januar 2026 bezahlt wurde, zählt deshalb in beiden Jahren.
- Wo sich die Regel von einem Jahr zum nächsten ändert, kann ein Betrag in keinem der beiden zählen. In Frankreich ist das der Wechsel von 2025 zu 2026: Das erste Jahr fragt nach dem Tag der Rechnung, das zweite nach dem Tag der Lieferung oder der Zahlung. Waren, die im ersten Jahr geliefert wurden, oder Geld, das im ersten Jahr einging, für eine Rechnung des zweiten fehlen dann in beiden. Der Hinweis nennt diese Rechnungen mit dem fehlenden Betrag ohne Umsatzsteuer, auch noch im Jahr danach. Eine Gutschrift zu einer solchen Rechnung wird trotzdem abgezogen. Fragen Sie Ihre Steuerberatung, in welches Jahr der Betrag gehört.
- Die französische Regel ist noch nicht von einer Steuerberatung bestätigt. Der Hinweis sagt das dort, wo er den Tag nennt, der zählt.
- In Frankreich sind die Grenzen im Jahr der Gründung auf die restlichen Tage des Jahres gekürzt. Die App kennt Ihren ersten Geschäftstag nicht und zeigt die vollen Grenzen.
- Die App ändert Ihre Einstellung zur Umsatzsteuer nie von selbst und entscheidet nicht, welcher Verkauf der erste mit Umsatzsteuer ist. Fragen Sie Ihr Finanzamt.

**Siehe auch:** [Grund der Steuerbefreiung](help:user.money.vat.exemption-reason) · [Steuerregime](help:user.money.vat.regime)

<!-- anchor: user.money.vat.flat-rate -->
### Pauschalregelung in Italien

**Zielgruppe:** Inhaber

Ein italienischer Betrieb, der keine Umsatzsteuer berechnet, gibt an, welche Pauschalregelung für ihn gilt. Die Antwort bestimmt den Hinweis auf seinen Rechnungen und den Code der Regelung in seinen E-Rechnungen.

**Schritte**

1. Öffnen Sie [Rechtliche Identität & E-Rechnung](app:/legal-identity).
2. Wählen Sie unter **Berechnen Sie Umsatzsteuer?** eine der beiden Antworten ohne Umsatzsteuer.
3. Lassen Sie unter **Welche Pauschalregelung gilt für Sie?** **Die gewöhnliche oder keine** stehen, oder wählen Sie **Die für Vereine (Art. 86 des Gesetzesdekrets 117/2017)**.
4. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Die Frage erscheint nur bei einem Betrieb in Italien, der keine Umsatzsteuer berechnet. Ohne Ihre Wahl gilt die gewöhnliche Regelung.
- Art. 86 gilt für eingetragene Freiwilligenorganisationen und Vereine zur sozialen Förderung, die ihn gewählt haben. Die App prüft es nicht: Entscheiden Sie das mit Ihrer Beratung.
- Mit Art. 86 druckt die Rechnung den Verweis auf diesen Artikel. Eine E-Rechnung, die ab dem 11. Januar 2027 geschrieben wird, nennt den Code RF21; eine frühere nennt RF19, weil das Format bis dahin keinen anderen kennt.
- Eine Rechnung behält die Regelung, mit der sie ausgestellt wurde, und ihre Gutschrift nennt dieselbe, gleich was Sie später wählen.

**Siehe auch:** [Grund der Steuerbefreiung](help:user.money.vat.exemption-reason) · [Steuerregime](help:user.money.vat.regime)

<!-- anchor: user.money.vat.reverse-charge -->
### Reverse-Charge für EU-Unternehmen

**Zielgruppe:** Inhaber

Wenn Sie Umsatzsteuer berechnen und ein Unternehmen in einem anderen EU-Land in Rechnung stellen, kann die Steuer vom Kunden geschuldet sein.

<p><img src="images/user-money-vat-reverse-charge--f.de.jpg" width="280"></p>

**Schritte**

1. Wählen Sie **Umsatzsteuerpflichtig (berechnet USt.)** als Regime.
2. Schalten Sie **Reverse-Charge für EU-Unternehmen** ein oder aus.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Ein: Eine allgemeine Dienstleistung (nicht mit den Räumlichkeiten verbunden) an ein Unternehmen in einem anderen EU-Land fällt unter die Steuerschuldnerschaft des Empfängers. Ein Arbeitsplatz, ein Büro oder ein Raum nie: Er trägt Ihre Umsatzsteuer, gleich welche Umsatzsteuer-ID der Kunde hat. Die App stellt eine solche Rechnung aus, sobald die Umsatzsteuer-ID des Kunden in [VIES](#ust-idnr-prüfung-vies) als gültig bestätigt wurde; sonst, oder wenn diese Funktion ausgeschaltet ist, stellen Sie sie außerhalb der App mit Ihrer Buchhaltung aus.
- Aus: Schalten Sie es aus, wenn Sie nie Unternehmen im Ausland in Rechnung stellen.
- Die Option erscheint nur beim Regime „umsatzsteuerpflichtig“.

**Siehe auch:** [USt-Behandlung eines Mitglieds](help:user.members.vat-treatment)

<!-- anchor: user.money.vat.vies -->
### USt-IdNr.-Prüfung (VIES)

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Bevor eine allgemeine Dienstleistung an ein Unternehmen in einem anderen EU-Land unter die Steuerschuldnerschaft des Empfängers fällt, braucht die App einen Nachweis, dass der Kunde ein Unternehmen ist: seine Umsatzsteuer-ID, in VIES, dem EU-Verzeichnis der Umsatzsteuer-IDs, als gültig bestätigt.

**Schritte**

1. Öffnen Sie die Mitgliedsseite und tippen Sie auf **USt-IdNr.-Prüfung (VIES)**.
2. Tippen Sie auf **Jetzt prüfen**.
3. Die Zeile zeigt dann **Gültig** mit Abfragenummer und Datum, **In VIES nicht gültig** oder **VIES hat nicht geantwortet**.

**Gut zu wissen**

- Die Abfragenummer wird beim Mitglied festgehalten und auf jeder Rechnung mit Steuerschuldnerschaft des Empfängers als Nachweis eingefroren.
- Das Ausstellen verweigert eine Steuerschuldnerschaft des Empfängers ohne gültige Prüfung genau dieser Nummer aus den letzten 90 Tagen und sagt es: **Eine gültige VIES-Prüfung der USt-IdNr. des Mitglieds**. Antwortet VIES nicht, versuchen Sie es später erneut; die Rechnung fällt nie von selbst auf Ihre Umsatzsteuer zurück.
- Ein Arbeitsplatz, ein Büro oder ein Raum fällt nie unter die Steuerschuldnerschaft des Empfängers und braucht keine Prüfung.
- Die Zeile erscheint für alle, die Rechnungen ausstellen dürfen, wenn die Funktion **USt-IdNr.-Prüfung (VIES)** eingeschaltet ist.

**Siehe auch:** [Reverse-Charge für EU-Unternehmen](#reverse-charge-für-eu-unternehmen) · [Leistungsort einer Leistung](#leistungsort-einer-leistung)

<!-- anchor: user.money.vat.recap -->
### Zusammenfassende Meldung

**Zielgruppe:** Inhaber

In jedem Monat, in dem Leistungen an Unternehmen in anderen EU-Ländern unter die Steuerschuldnerschaft des Empfängers fallen oder Sie ihnen Ware ohne Umsatzsteuer verkaufen, erwartet das Finanzamt deren Liste: die Zusammenfassende Meldung in Deutschland, das Modelo 349 in Spanien; in Frankreich die DES für Leistungen und eine eigene Liste für Ware.

**Schritte**

1. Öffnen Sie [Umsatzsteuer-Voranmeldungen](https://fdittgen-png.github.io/deskilo/#/vat-declarations) und wählen Sie den Zeitraum.
2. Tippen Sie auf **Zusammenfassende Meldung (CSV)**.
3. Reichen Sie sie über das Portal der Finanzverwaltung ein oder geben Sie sie Ihrer Buchhaltung.

**Gut zu wissen**

- Die Liste summiert je Monat und USt-IdNr. des Kunden, was Ihre ausgestellten Rechnungen unter die Steuerschuldnerschaft des Empfängers gestellt haben, und in einer eigenen Zeile die Ware, die ohne Umsatzsteuer in andere EU-Länder verkauft wurde; ein Arbeitsplatz mit Ihrer Umsatzsteuer erscheint nie.
- Solange eine Meldung fällig ist, zeigt die **Rechnungsstellung** einen Hinweis: **Für** den Monat **ist eine Zusammenfassende Meldung fällig**.
- Die Datei hat feste Spalten: Zeitraum, Land, USt-IdNr., Kunde, Betrag, Belege, Ware oder Leistungen.
- Sie braucht die Funktion **Zusammenfassende Meldung**.

**Siehe auch:** [USt-IdNr.-Prüfung (VIES)](#ust-idnr-prüfung-vies) · [Reverse-Charge für EU-Unternehmen](#reverse-charge-für-eu-unternehmen)

<!-- anchor: user.money.vat.due -->
### Wann die Umsatzsteuer entsteht

**Zielgruppe:** Inhaber

Die Umsatzsteuer jeder Rechnung entsteht an dem Tag, den das Gesetz Ihres Landes bestimmt — bei Zahlungseingang, mit Ausführung der Leistung oder mit der Rechnung. Sie behalten diese Regel oder wählen die Option, die Ihr Land erlaubt.

<p><img src="images/user-money-vat-due--f.de.jpg" width="280"></p>

**Schritte**

1. Wählen Sie **Umsatzsteuerpflichtig (berechnet USt.)** als Regime.
2. Behalten Sie bei **Entstehung der Umsatzsteuer** die erste Option, die gesetzliche Regel Ihres Landes, oder wählen Sie die Option, die Ihr Land erlaubt: **Nach vereinnahmten Entgelten (Ist)** in Deutschland, **Nach vereinbarten Entgelten (Soll)** in Frankreich.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Die gesetzliche Regel für Dienstleistungen: der Zahlungseingang in Frankreich; der Monat der Leistung in Deutschland und Spanien, Anzahlungen bei Zahlungseingang; die Rechnung oder die Zahlung, je nachdem, was zuerst erfolgt, in Italien, im Vereinigten Königreich und in Kanada; die Rechnung in der Schweiz.
- Nach vereinnahmten Entgelten fällt eine in Raten bezahlte Rechnung in so viele Zeiträume, wie sie Zahlungen hatte. Eine Gutschrift zählt bei ihrer Ausstellung (nach vereinnahmten Entgelten bei der Erstattung), nie im Zeitraum der berichtigten Rechnung.
- Die Wahl wird auf jeder Rechnung gedruckt und bestimmt gleichermaßen die [Umsatzsteuererklärung](help:user.money.vat.declaration), den Umsatzsteuerbericht und die FEC- und DATEV-Exporte; DATEV erhält das Datum der Steuerperiode in Feld 116.
- Welche Option für Sie gilt, ist eine steuerliche Frage für Ihre Buchhaltung.
- Eine Rechnung behält die Regel, die sie aufgedruckt hat: auf Zahlungseingänge ausgestellt, wartet sie auf das Geld; mit der Option für die Sollbesteuerung entsteht die Steuer bei Ausstellung, gleich was der Bereich später wählt.
- In Italien steht es auch in der E-Rechnung, wenn Sie die Umsatzsteuer erst bei Zahlung abführen: die Regelung RF17 und eine Steuer, die später fällig wird. Sie folgt der Regel, mit der die Rechnung ausgestellt wurde, wie der gedruckte Satz.

**Siehe auch:** [Die Umsatzsteuer-Voranmeldung vorbereiten](help:user.money.vat.declaration) · [Waren und Dienstleistungen in Frankreich](help:user.money.vat.due-goods)

<!-- anchor: user.money.vat.due-goods -->
### Waren und Dienstleistungen in Frankreich

**Zielgruppe:** Inhaber

Sie verkaufen in Frankreich Waren und Dienstleistungen und möchten wissen, in welchem Monat die Umsatzsteuer jeweils entsteht. Es sind zwei verschiedene Tage, auch wenn eine Rechnung beides enthält:

- Waren: mit der Lieferung, auch wenn die Rechnung noch nicht bezahlt ist.
- Lieferkosten: mit der Ware, zu der sie gehören, außer sie sind **Eine eigene Leistung**: siehe [Lieferkosten](help:user.money.delivery-charges).
- Dienstleistungen: mit der Zahlung. Ist ein Teil der Rechnung bezahlt, zählt er für die Dienstleistungen nach ihrem Anteil daran.
- Eine Anzahlung: mit ihrer Zahlung, auch bei Waren.

**Schritte**

1. Öffnen Sie [Rechtliche Identität & E-Rechnung](app:/legal-identity). Behalten Sie bei **Entstehung der Umsatzsteuer** die Wahl **Dienstleistungen bei Zahlung, Waren bei Lieferung**. Wenn Sie zu den débits optiert haben, wählen Sie **Nach vereinbarten Entgelten (Soll)**: Waren und Dienstleistungen haben dann einen Tag, den der Rechnung.
2. Berechnen Sie Waren und Dienstleistungen, wie Sie möchten, getrennt oder zusammen.
3. Öffnen Sie die [Umsatzsteuer-Voranmeldung](app:/vat-declarations) und erstellen Sie die des Monats: Sie enthält die im Monat gelieferten Waren und das für Dienstleistungen erhaltene Geld.

Ein Beispiel: Eine Rechnung vom Dezember enthält Waren für 600,00 € und Dienstleistungen für 600,00 €, jeweils mit 20 % Umsatzsteuer, und die Hälfte wird im Januar bezahlt. Im Dezember entstehen 100,00 € Umsatzsteuer für die Waren, im Januar 50,00 € für die Hälfte der Dienstleistungen. Die letzten 50,00 € folgen mit dem übrigen Geld.

**Gut zu wissen**

- Die Rechnung sagt es auf Französisch. Nur mit Dienstleistungen: „TVA acquittée sur les encaissements.“ Mit Waren und Dienstleistungen: „TVA sur les prestations de services acquittée sur les encaissements.“ Nur mit Waren sagt sie nichts über den Tag.
- Eine Rechnung, die vor dieser Regel ausgestellt wurde, behält die Regel, die sie aufgedruckt hat. Eine Gutschrift folgt der Rechnung, die sie gutschreibt.
- Die Regel folgt den amtlichen französischen Texten (CGI, Art. 269, 2). Eine Fachperson hat sie noch nicht bestätigt: Lassen Sie sie für Ihr Unternehmen von Ihrer Buchhaltung bestätigen.

**Siehe auch:** [Wann die Umsatzsteuer entsteht](help:user.money.vat.due) · [Die Umsatzsteuer-Voranmeldung vorbereiten](help:user.money.vat.declaration)

<!-- anchor: user.money.vat.account -->
### Steuerkonto

**Zielgruppe:** Inhaber

Ihre Buchhaltung möchte die vereinnahmte Umsatzsteuer auf einem bestimmten Konto verbucht haben.

<p><img src="images/user-money-vat-account--f.de.jpg" width="280"></p>

**Schritte**

1. Wählen Sie **Umsatzsteuerpflichtig (berechnet USt.)** als Regime.
2. Geben Sie Ihre Kontonummer im **Steuerkonto** ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Der Buchhaltungsexport verbucht die vereinnahmte Umsatzsteuer auf diesem Konto. Bleibt das Feld leer, wird 445710 verwendet.

**Siehe auch:** [Buchhaltungsexporte](help:user.invoicing.accounting-export)

<!-- anchor: user.money.vat.number -->
### Umsatzsteuer-ID

**Zielgruppe:** Inhaber

Ihre Umsatzsteuer-Identifikationsnummer erscheint auf Ihren Rechnungen und E-Rechnungen.

<p><img src="images/user-money-vat-number--f.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie [Rechtliche Identität & E-Rechnung](app:/legal-identity).
2. Geben Sie die Nummer bei der **Umsatzsteuer-ID** ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Das Feld steht neben der Registernummer, gleich was Sie zur Umsatzsteuer antworten. Außerhalb der Umsatzsteuer weist die Registernummer Sie aus.
- Ihre Mitglieder haben in ihren Einstellungen eine eigene Umsatzsteuer-ID für ihre Dokumente.

**Siehe auch:** [Registernummer](help:user.money.legal.legal-id)

<!-- anchor: user.money.vat.exemption-reason -->
### Grund der Steuerbefreiung

**Zielgruppe:** Inhaber

Wenn keine Umsatzsteuer berechnet wird, verlangt das Gesetz meist, dass der Grund auf der Rechnung steht.

<p><img src="images/user-money-vat-exemption-reason--f.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie [Rechtliche Identität & E-Rechnung](app:/legal-identity).
2. Lesen Sie unter **Berechnen Sie Umsatzsteuer?** den Satz, den Ihre Rechnungen drucken. Die App nimmt ihn aus Ihrer Antwort und Ihrem Land.
3. Für einen anderen Grund tippen Sie auf **Anderen Text verwenden** und geben ihn bei **Grund der Steuerbefreiung** ein.
4. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Die App schlägt den üblichen Satz vor. Ihre Steuerberatung bestätigt, dass er für Sie gilt.
- Der Satz steht auf jeder Rechnung ohne Umsatzsteuer, auch auf denen eines kleinen Unternehmens. Die App stellt diese Rechnungen selbst aus.
- In Italien nennen die Sätze zur Pauschalregelung und zur Umsatzsteuer bei Zahlung ab dem 1. Januar 2027 das neue Gesetz. Ein bis zum 31. Dezember 2026 ausgestelltes Dokument behält seinen Satz, auch auf einer Kopie und auf einer späteren Gutschrift.

**Siehe auch:** [Steuerregime](help:user.money.vat.regime)

<!-- anchor: user.money.legal.legal-id -->
### Registernummer

**Zielgruppe:** Inhaber

Wenn Sie außerhalb der Umsatzsteuer stehen, identifiziert Sie Ihre Registernummer auf E-Rechnungen.

<p><img src="images/user-money-legal-legal-id--f.de.jpg" width="280"></p>

**Schritte**

1. Wählen Sie unter **Berechnen Sie Umsatzsteuer?** **Unsere Tätigkeit unterliegt nicht der Umsatzsteuer (Verein, öffentliche Einrichtung)**.
2. Geben Sie die Nummer bei der **Registernummer** ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Das Feld steht neben der Umsatzsteuer-ID, gleich was Sie zur Umsatzsteuer antworten.
- Ein Verein nutzt meist seine Eintragung (zum Beispiel RNA oder SIRET, falls vergeben).

**Siehe auch:** [Handelsregister](help:user.money.legal.registration)

<!-- anchor: user.money.legal.address -->
### Strukturierte Adresse

**Zielgruppe:** Inhaber

Eine E-Rechnung braucht Ihre Adresse in einzelnen Teilen, nicht als ein Textblock.

<p><img src="images/user-money-legal-address--f.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie [Rechtliche Identität & E-Rechnung](app:/legal-identity).
2. Füllen Sie **Straße**, **Postleitzahl** und **Ort** aus.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Die Straße beginnt mit der Adresse, die schon in den Workspace-Einstellungen steht, sodass Sie sie ergänzen, statt sie neu einzutippen.
- Ohne die Postanschrift des Workspace können keine Rechnungen ausgestellt werden.

**Siehe auch:** [Adresse im Briefkopf](help:user.workspace.settings.address)

<!-- anchor: user.money.vat.rates -->
### Die Sätze festlegen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie listen die Umsatzsteuersätze auf, die Ihre Rechnungen verwenden dürfen. Was Mitglieder zahlen, ändert sich nicht: Die Preise enthalten die Umsatzsteuer, und die Steuer wird daraus herausgerechnet.

<p><img src="images/user-money-vat-rates--f.de.jpg" width="320"></p>

**Schritte**

1. Öffnen Sie [USt](app:/vat) (tippen Sie unter **Rechtliche Identität & E-Rechnung** auf **Steuersätze**).
2. Tippen Sie bei leerer Liste auf **Übliche Sätze übernehmen** (wenn Ihr Land einen Katalog hat), um mit den Sätzen Ihres Landes zu beginnen, oder auf **Satz hinzufügen** und füllen Sie den Namen und **Satz %** aus (0 bis 99,99).
3. Tippen Sie bei genau einem Satz auf den Stern, um ihn zum Standard zu machen.
4. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Die üblichen Sätze sind ein Ausgangspunkt. Welche Leistung unter welchen Satz fällt, ist eine Frage für Ihre Buchhaltung.
- Der Standardsatz wird von Abos und von allem verwendet, was keinen eigenen Satz hat.
- Ein Satz, den noch eine Rechnung oder eine Leistung verwendet, wird deaktiviert beibehalten statt gelöscht.
- Gilt bei Umsatzsteuerpflicht kein Standardsatz, kann keine Rechnung ausgestellt werden; der Bildschirm der rechtlichen Identität warnt davor.
- Dieser Bildschirm setzt die Funktion **USt-Verwaltung** voraus; der Eintrag Steuersätze im Bildschirm der rechtlichen Identität erscheint nur beim Regime „umsatzsteuerpflichtig“.

**Siehe auch:** [Steuergruppen](help:user.money.vat.groups) · [Änderung per Gesetz](help:user.money.vat.change-by-law)

<!-- anchor: user.money.vat.groups -->
### Steuergruppen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Eine Gruppe sagt, um welche Art von Satz es sich handelt, damit die Rechnung ihn in die richtige Kategorie einordnet.

<p><img src="images/user-money-vat-groups.de.jpg" width="320"></p>

**Schritte**

1. Öffnen Sie [USt](app:/vat).
2. Wählen Sie bei jedem Satz, sobald die Funktion **USt-Gruppen** eingeschaltet ist, eine **Gruppe**: **Regelsatz**, **Zwischensatz**, **Ermäßigt**, **Stark ermäßigt**, **Nullsatz**, **Steuerfrei**, **Nicht steuerbar**, **Pfand (außerhalb der USt)** oder **Verbrauchsteuerpflichtig**.
3. Wählen Sie bei einer steuerfreien oder nicht steuerbaren Gruppe den erscheinenden **Befreiungsvermerk**: den Artikel der Mehrwertsteuerrichtlinie, der sie befreit, oder **Nicht der Mehrwertsteuer unterliegend**. Die Rechnung druckt den gesetzlichen Wortlaut in der Sprache Ihrer Dokumente; ein vor der Liste geschriebener Vermerk bleibt sichtbar, bis Sie einen wählen.
4. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- **Was in welche Gruppe fällt** listet Beispiele für Ihr Land auf, nur als Orientierung.
- Eine Zeile außerhalb der Umsatzsteuer, etwa ein Pfand zur Rückgabe, darf nicht mit besteuerten Zeilen in einem Dokument stehen; stellen Sie sie gesondert aus.

**Siehe auch:** [Die Sätze festlegen](help:user.money.vat.rates)

<!-- anchor: user.money.vat.ch-return -->
### Die Schweizer Abrechnung: Ziffern 205 und 383

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Ihr Raum ist in der Schweiz, und Sie möchten die optierten Leistungen und die Bezugsteuer in den richtigen Ziffern haben.

**Schritte**

1. Schalten Sie in [Rechtliche Identität & E-Rechnung](app:/legal-identity) unter **Vermietung und Option (Schweiz)** **Wir vermieten nur Räume** ein, wenn Sie Räume ohne Dienstleistungen vermieten. Schalten Sie dann **Wir haben optiert (Art. 22 MWSTG)** ein, wenn Sie optiert haben, und geben Sie **Option wirksam ab (JJJJ-MM-TT)** ein.
2. Erfassen Sie eine im Ausland gekaufte Ausgabe mit eingeschaltetem **Bei einem Lieferanten im Ausland gekauft**.
3. Öffnen Sie [Umsatzsteuer-Voranmeldung](app:/vat-declarations) und bereiten Sie die Periode vor.
4. Laden Sie **MWST-Abrechnung, eCH-0217-XML (Upload ins ePortal)** herunter und laden Sie die Datei im ePortal hoch.

**Gut zu wissen**

- Ziffer 205 ist der Teil Ihres Umsatzes (Ziffer 200), der eine reine Vermietung ist und versteuert wird, weil Sie optiert haben. Die Liegenschaftszeilen der Rechnung bestimmen diesen Teil. Die Abrechnung zählt ihn weiterhin in Ziffer 200.
- Ziffer 383 ist die Bezugsteuer. Sie wird als geschuldete Steuer deklariert, und ihr abziehbarer Anteil zählt zur Vorsteuer. Sie gehört nicht zum Umsatz.
- In der eCH-0217-Datei stehen die optierten Leistungen als `opted`, die Bezugsteuer als ein Element `acquisitionTax` je Satz.
- Wer als Betreiber:in die Felder in **Steuer-Referenzdaten** bearbeitet, nennt die zusätzlichen Zeilen eines Felds in **Weitere Zeilenkategorien, die sie zusammenzählt (durch Komma getrennt, z. B. acquisition)**. Ziffer 383 trägt `acquisition`.

**Siehe auch:** [Die Umsatzsteuer-Voranmeldung vorbereiten](help:user.money.vat.declaration) · [Die Umsatzsteuer einer Ausgabe](help:user.money.expenses.vat)

<!-- anchor: user.money.vat.change-by-law -->
### Einen Satz per Gesetz ändern

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Ein Satz ändert sich ab einem bestimmten Datum. Frühere Leistungen behalten den alten Wert; der neue gilt ab diesem Tag.

<p><img src="images/user-money-vat-change-by-law.de.jpg" width="320"></p>

**Schritte**

1. Öffnen Sie [USt](app:/vat) und stellen Sie sicher, dass der Satz gespeichert ist.
2. Tippen Sie beim Satz auf die Schaltfläche **Änderung per Gesetz**.
3. Geben Sie **Neuer Satz %** und **Wirksam ab** ein, so geschrieben, wie Sie Daten schreiben, oder im Kalender gewählt. Ein Tag, der nicht nach dem Beginn des jetzigen Satzes liegt, wird unter dem Feld gemeldet; nichts Eingegebenes geht verloren.
4. Tippen Sie im Seitenbereich (auf dem Telefon in einem Blatt) auf **Speichern**, dann auf dem Bildschirm auf **Speichern**.

**Gut zu wissen**

- Der alte Satz endet an diesem Datum und ein neuer beginnt; der Stern wandert mit, wenn es der Standard war.
- Bereits Ausgestelltes wird nicht umgehängt.
- Was ein Kunde vorausbezahlt hat, behält nach einer Änderung des Satzes in Frankreich und im Vereinigten Königreich den Satz, zu dem es bezahlt wurde; in Deutschland gilt der neue Satz für den ganzen Verkauf: siehe [Eine Anzahlung auf ein Angebot](help:user.money.quotes.deposit).

**Siehe auch:** [Die Sätze festlegen](help:user.money.vat.rates)

<!-- anchor: user.money.vat.declaration -->
### Die Umsatzsteuer-Voranmeldung vorbereiten

**Zielgruppe:** Inhaber

Sie möchten die Umsatzsteuer eines Zeitraums aus Ihren Rechnungen und Zahlungseingängen berechnet haben, bereit zur Abgabe beim Finanzamt oder zur Übergabe an Ihre Buchhaltung. Wer die Finanzen lesen darf, öffnet die Seite, liest die Erklärungen und exportiert ihre Dateien; nur der Eigentümer erstellt und reicht eine Erklärung ein.

Was Sie an der Kasse verkaufen, steht in den Zahlen der Meldung, jeder Verkauf und jede Korrektur an ihrem Tag und mit dem Satz ihres Bons. Zurückgegebenes Geld ändert an der Steuer nichts, das tut die Korrektur davor. Eine an der Kasse bezahlte Rechnung zählt einmal, als Rechnung. Auch ein Tag, den niemand abgeschlossen hat, zählt mit, und die Seite nennt ihn mit Kasse und Betrag, weil er in Ihren Büchern noch fehlt. Ein Feld mit Verkäufen an der Kasse nennt das dazu; ergeben seine Rechnungen heute einen anderen Betrag als bei der Erklärung, stehen beide Beträge darunter.

Eine Meldung, die Sie abgegeben haben, bevor die Kasse darin stand, ändert sich nicht. Die Seite sagt, wie viele Verkäufe und Korrekturen darin fehlen und wie hoch ihre Summe ist. Haben Sie sie nicht auf anderem Weg gemeldet, tippt ein Inhaber auf **In die nächste Voranmeldung aufnehmen**: Die nächste Meldung enthält sie dann als Berichtigung. Ein Verkauf, der den Server erst nach der Abgabe erreicht, kommt von selbst in die nächste Meldung.

<p><img src="images/user-money-vat-declaration.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie die [Umsatzsteuer-Voranmeldung](app:/vat-declarations).
2. Wählen Sie den **Zeitraum** und tippen Sie auf **Vorbereiten**.
3. Öffnen Sie das Ergebnis mit **PDF** oder **XML-Export**, oder sehen Sie sich den **MwSt-Bericht (PDF)** und den **MwSt-Bericht (CSV)** an.
4. Geben Sie die Voranmeldung selbst beim Finanzamt ab (oder über Ihren Steuerberater), tippen Sie dann auf **Als abgegeben markieren** und geben Sie die **Referenz der Eingangsbestätigung des Finanzamts** ein.

**Gut zu wissen**

- **In einer Voranmeldung können Rechnungen fehlen.** Sie nennt jede einzelne, und vor der Abgabe fragt die App nach: siehe [Rechnungen, die in der Voranmeldung fehlen](help:user.money.vat.left-out).
- Es gibt sie nur beim Regime „umsatzsteuerpflichtig“. Der Hinweis oben sagt, wann die Umsatzsteuer des Zeitraums entsteht.
- **Der MwSt-Bericht enthält die Kasse wie die Voranmeldung**: eine Zeile für jeden abgeschlossenen Tag einer Kasse, für jeden nicht abgeschlossenen Tag und für jede Korrektur, mit ihrem Steuersatz und der Nummer aus Ihren Büchern. Nicht abgeschlossene Tage und alles, was weder in der Liste noch in der Voranmeldung steht, werden mit ihrem Betrag genannt.
- **In Spanien und Italien enthalten die Dateien neben der Voranmeldung die Kasse.** Das spanische Buch der ausgestellten Rechnungen und die SII-Meldung haben einen Eintrag für jede fortlaufende Reihe von Belegen eines Tages, einen für einen einzelnen Beleg und einen für jede Korrektur. Das Modelo 347 nennt Kunden und enthält deshalb keinen Verkauf an der Kasse. Italien erhält eine eigene Datei, **Tageseinnahmen der Kasse (CSV)**; das Register der ausgestellten Rechnungen bleibt ohne sie. Was eine Datei nicht enthält, wird vor dem Speichern mit seinem Betrag genannt. Kann die Kasse nicht gelesen werden, wird keine Datei gespeichert: Versuchen Sie es noch einmal.
- Der Server berechnet die Beträge aus den Rechnungen, den einzeln erfassten Zahlungseingängen und dem Steuerzeitpunkt jeder Rechnung. Jeder Steuersatz wird nach Kategorie aufgeteilt: Regelsatz, Reverse Charge, steuerfrei und Nullsatz bleiben getrennt. Sammelrechnungen bleiben außen vor; ihre Zahlung zählt für die zusammengefassten Rechnungen.
- **Umsätze ohne MwSt.** stehen in den Voranmeldungen von Deutschland, Frankreich, der Schweiz und Spanien nach ihrer Art getrennt: ins Ausland verkaufte Waren, Leistungen für Kunden im Ausland, Arbeiten an Gebäuden im Ausland, Umsätze, für die der Kunde die MwSt. schuldet, und steuerfreie Umsätze. Die Voranmeldungen des Vereinigten Königreichs und Italiens zählen Arbeiten an Gebäuden im Ausland in der Summe der Umsätze mit. Eine bereits eingereichte Voranmeldung behält ihre Felder. Ist eine Voranmeldung vorbereitet, aber nicht eingereicht, bereiten Sie sie noch einmal vor.
- In jedem anderen Land stehen **Arbeiten an Gebäuden im Ausland** in einer eigenen Zeile, mit ihrem Betrag ohne MwSt. Sie werden dort besteuert, wo das Gebäude steht, und stehen in keinem Feld der Voranmeldung. Tragen Sie den Betrag dort ein, wo Ihr Finanzamt danach fragt; fragen Sie im Zweifel Ihre Steuerberatung.
- Eine Voranmeldung geht von **Entwurf** über **Vorbereitet** zu **Abgegeben**. Erneutes Vorbereiten ersetzt die Beträge; abgegeben ändert sie nichts mehr. Hat sich seit der Vorbereitung eine Rechnung oder Zahlung des Zeitraums geändert, verweigert die App das Markieren als abgegeben, bis Sie sie erneut vorbereiten. Wo Sie Buchungsperioden führen, schließt die Abgabe die Periode der Erklärung ab; Sie können sie daher ab dem Tag nach ihrem letzten Tag als abgegeben markieren.
- Die Liste **Zeitraum** bietet nur Zeiträume der Länge an, die unter **Voranmeldungszeitraum** in [Rechtliche Identität & E-Rechnung](app:/legal-identity) gewählt ist — monatlich, vierteljährlich oder jährlich; vierteljährlich, solange Sie nichts gewählt haben. Ein Zeitraum, der sich mit einer abgegebenen Voranmeldung überschneidet, kann nicht vorbereitet werden.
- **PDF** und **XML-Export** führen die Felder des Formulars Ihres Landes auf — die deutsche UStVA, die französische CA3, die britische VAT-Erklärung, die Schweizer MWST-Abrechnung, die kanadische GST/HST-Erklärung, das spanische Modelo 303, die italienische periodische Abrechnung —, jeder Betrag so gerundet, wie das Formular es verlangt: Bemessungsgrundlagen der UStVA in vollen Euro ohne Cent, die CA3 in ganzen Euro, die britischen Felder 6 bis 9 in ganzen Pfund. Die Umsätze werden nach Kategorie getrennt (Ausfuhren, innergemeinschaftliche Leistungen, steuerfreie Umsätze), die Vorsteuer auf Anlagegüter getrennt vom Rest. Andere Länder erhalten ein Feld je Steuersatz.
- In Deutschland und Frankreich schreiben **ELSTER-Datei (UStVA)** und **EDI-TVA-Datei (CA3)** die vorbereitete Erklärung im Format, das der Abgabeweg annimmt, aus denselben Feldern wie das PDF. Geben Sie die ELSTER-Datei an Ihre Übermittlungssoftware oder Ihre Steuerberatung, die EDI-TVA-Datei an Ihren EDI-Partner; die App übermittelt nichts. Die ELSTER-Datei fragt jedes Mal nach der Steuernummer (sie ist nicht die USt-IdNr.) und umfasst einen Monat oder ein Quartal; die EDI-TVA-Datei nimmt die SIREN aus der Registernummer oder aus einer französischen USt-IdNr.
- Ein abgegebener Zeitraum ist gesperrt. Ändert sich darin später etwas — eine stornierte Rechnung, eine verspätet mit früherem Datum erfasste Zahlung —, bleibt die abgegebene Voranmeldung, wie sie war, und die nächste Voranmeldung, die Sie vorbereiten, trägt den Unterschied als **Berichtigung für** diesen Zeitraum in einer eigenen Zeile (§ 17 UStG). Mit der Abgabe dieser Voranmeldung wird die Berichtigung festgehalten, sie wird also nur einmal erklärt. Auf dem deutschen Formular fließt sie in die Kennzahlen des Steuersatzes im laufenden Zeitraum ein; auf der französischen CA3 in die Zeilen 15 und 21.
- Mit eingeschalteter **Vorsteuer** listet die Erklärung auch die **Abziehbare Vorsteuer** der im Zeitraum genehmigten Ausgaben auf, je Steuersatz und getrennt von den Umsätzen, und die Summen zeigen die **Zahllast** oder den **Erstattungsanspruch**. Auf den Formularen geht sie in Kz 66 der UStVA, Zeile 20 der CA3, Box 4 im Vereinigten Königreich, Ziffer 400 in der Schweiz und Zeile 108 in Kanada.
- Die App übermittelt keine Voranmeldung: Deutschland gibt über ELSTER ab, Frankreich über EDI-TVA oder den Unternehmensbereich von impots.gouv. Die E-Rechnungsplattform transportiert nur Rechnungen.
- Sie ist eine Hilfe zur Abgabe, keine Steuerberatung. Prüfen Sie sie vor der Abgabe anhand Ihrer Buchhaltung.

**Siehe auch:** [Wann die Umsatzsteuer entsteht](help:user.money.vat.due) · [Buchhaltungsexporte](help:user.invoicing.accounting-export)

<!-- anchor: user.money.vat.left-out -->
### Rechnungen, die in der Voranmeldung fehlen

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten, dass jede genehmigte Lieferantenrechnung in der Umsatzsteuer-Voranmeldung zählt. DesKilo lässt eine Rechnung weg, solange ihre Vorsteuer nicht feststeht, nennt sie Ihnen und lässt Sie das Fehlende angeben.

**Schritte**

1. Öffnen Sie die [Umsatzsteuer-Voranmeldung](app:/vat-declarations) und tippen Sie auf **Erklärung öffnen**. Über den Feldern steht zum Beispiel: „1 Rechnung fehlt in dieser Meldung: Vorsteuer 444,00 €“. Darunter steht jede Rechnung mit Lieferant, Nummer und Grund.
2. Tippen Sie neben der Rechnung auf **Vorsteuer angeben**.
3. Prüfen Sie für jede Zeile den Steuersatz, die Steuer und das Feld **Abziehbarer Anteil (%)**, und schalten Sie **Eingekaufte Dienstleistung** ein, wo es eine ist. Hat die Rechnung kein Datum, geben Sie das **Datum auf dem Beleg** ein.
4. Tippen Sie auf **Speichern**. Die Rechnung verschwindet aus der Liste.
5. War die Voranmeldung schon vorbereitet, tippen Sie noch einmal auf **Vorbereiten**, damit ihre Zahlen die Rechnung enthalten.

**Gut zu wissen**

- **Warum eine Rechnung fehlt.** Sie weist Steuer aus, aber etwas fehlt oder passt nicht: „Es ist kein Steuersatz angegeben.“, „Der abziehbare Anteil ist nicht angegeben.“ oder „Die Steuer passt nicht zum Steuersatz.“ Das beheben Sie hier. Fehlt der Wechselkurs oder ist der Vorsteuerabzug für den Betrieb ausgeschaltet, hilft die Angabe der Vorsteuer nicht, und es gibt keine Schaltfläche.
- **Eine Rechnung ohne Datum zählt**, und zwar am Tag ihrer Genehmigung. Sie wird für sich genannt, damit Sie das Datum vom Papier eintragen können.
- **Wo Sie es noch finden.** **Vorsteuer angeben** steht auch auf der Seite der Rechnung und unter **Einkäufe**. In der Tabelle auf einem großen Bildschirm hat die Rechnung ein Zeichen neben dem Lieferanten, und die Schaltfläche steht in ihrer Zeile. Die Liste der fehlenden Rechnungen erscheint auch unter [Geht der Zeitraum auf?](help:user.money.accounting.period-check), sobald Sie den Zeitraum geprüft haben.
- **Wer es darf.** Wer das Recht **Ausgaben genehmigen** hat. Alle anderen lesen, was fehlt und wer es angeben kann. Haben Sie die Rechnung selbst eingereicht, gibt eine andere Person mit diesem Recht die Vorsteuer an; die App nennt, wer es kann.
- **Was bezahlt und geschuldet ist, bleibt gleich.** Nur die Vorsteuer wird angegeben. Der Betrag der Rechnung ändert sich nicht.
- **Vor der Abgabe fragt die App nach.** Solange eine Rechnung fehlt oder die Liste nicht gelesen werden konnte, fragen **Als abgegeben markieren**, die Datei für das Finanzamt und **Über MTD einreichen** zuerst. **Abbrechen** gibt nichts ab. **Trotzdem abgeben** macht ohne die fehlenden Rechnungen weiter.
- **Eine Rechnung aus einem schon abgegebenen Zeitraum** bleibt in der Liste späterer Voranmeldungen, bis ihre Vorsteuer angegeben ist. Die nächste Voranmeldung, die Sie vorbereiten, führt sie dann als Berichtigung.
- Ein Betrieb, der keine Umsatzsteuer berechnet, zieht keine Vorsteuer ab: Seine Rechnungen verlangen nichts.
- **Zahlungen zu Aufträgen ohne Beleg** stehen in einer eigenen Liste, auf der Seite der Voranmeldung und in der Prüfung eines Zeitraums: bestätigtes Geld auf einem Auftrag, der weder seine Rechnung noch eine Anzahlungsrechnung hat, mit Auftrag, Kunde, Tag und Betrag. Die Liste ändert die Zahlen der Voranmeldung nicht. Ein Unternehmen ohne Umsatzsteuer hat keine. Bei jeder Zahlung steht, warum sie dort ist:
  - Die App erstellt in Ihrem Land keine Anzahlungsrechnung (heute tut sie es in Frankreich, im Vereinigten Königreich, in Deutschland, Österreich und Spanien): Fragen Sie eine Steuerberatung, wie die Umsatzsteuer darauf gemeldet wird.
  - Einzelrechnungen sind ausgeschaltet: Schalten Sie **Einzelrechnungen** ein, dann kann die Anzahlungsrechnung erstellt werden.
  - Für die Rechnung fehlt etwas: Die Liste nennt es. Ergänzen Sie es auf der Seite des Auftrags und wählen Sie dann **Anzahlungsrechnung erstellen**.
  - Es wurde keine Anzahlungsrechnung erstellt, zum Beispiel weil das Geld einging, bevor die App sie erstellte: Wählen Sie **Anzahlungsrechnung erstellen**. Die Zahlung verlässt die Liste, und die Prüfung und die Voranmeldung werden neu gelesen.
  - Ein Teil ging an eine andere Rechnung: Für den Rest kann keine Anzahlungsrechnung erstellt werden. Rechnen Sie den Auftrag ab, dann verlässt die Zahlung die Liste.
- **Geld aus einem früheren Zeitraum** bleibt in dieser Liste, bis es einen Beleg hat, und sagt es: Es kann schon in einer früheren Meldung stehen. Sehen Sie dort nach, bevor Sie die Anzahlungsrechnung erstellen. Der Knopf braucht das Recht, Rechnungen auszustellen; wer die Finanzen nur lesen darf, sieht die Zahlungen und **Auftrag öffnen**. Vor der Abgabe fragt die App auch nach diesen Zahlungen.

**Siehe auch:** [Die Umsatzsteuer-Voranmeldung vorbereiten](help:user.money.vat.declaration) · [Eine Lieferantenrechnung ausfüllen](help:user.money.purchases.bill-form)

<!-- anchor: user.money.einvoice.overview -->
### Die E-Rechnungs-Plattform

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie sagen DesKilo, wohin es Ihre Rechnungen als maschinenlesbare Dateien senden soll.

<p><img src="images/user-money-einvoice-overview--f.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie die [E-Rechnungs-Plattform](app:/einvoice-config) (auch erreichbar über **Rechtliche Identität & E-Rechnung**).
2. Füllen Sie **Upload-URL** und **Token oder Zugangsdaten** aus, dazu die beiden optionalen Felder, wenn Ihre Plattform sie verlangt.
3. Tippen Sie auf **Speichern**. **Plattform entfernen** löscht die Einstellungen.

**Gut zu wissen**

- Jede Plattform, die einen Upload mit einem Token annimmt, funktioniert: eine zugelassene Plattform, ein Peppol-Zugangspunkt, eine nationale Plattform.
- Der Token wird auf dem Server gespeichert und nie wieder angezeigt.
- Die gültige Datei ist eine Rechnung nach EN 16931. Ob Ihr Land eine Plattform verlangt und welche, klären Sie mit Ihrer Buchhaltung.
- Die Datei zu übermitteln ist der zweite von drei Schritten: siehe [Was die App ausstellt und was bei Ihrer Steuerberatung bleibt](help:user.invoicing.scope).
- In Italien, Spanien, Polen und Rumänien wird keine echte Rechnung ausgestellt, bevor der Betreiber der Installation die Produktivzulassung der nationalen Plattform (in Italien das SdI) erfasst hat: ihre Referenz und ihren Tag, unter **Nationale E-Rechnungskanäle**, die der Betreiber hinter den drei Punkten von [Meine Orte](app:/me/spaces) findet. Prüfen Sie zuerst die Verbindung: **Testdokument senden** im Schritt E-Rechnung des Einrichtungsleitfadens: Die Proforma des laufenden Monats eines Mitglieds geht mit einer Testnummer an die Testumgebung der Plattform, mit deren Test-Zugangsdaten. Nichts wird ausgestellt, nummeriert oder gebucht. Sobald die Plattform es annimmt, sagt der Schritt, dass der Test angenommen ist; die echte Ausstellung öffnet er nicht. Neue Zugangsdaten oder eine andere Identität des Verkäufers verlangen einen neuen Test und eine neue Erfassung. Ein Bereich, der schon auf einen Test hin ausstellte, stellt weiter aus, bis der Betreiber seine Zulassung erfasst.

**Siehe auch:** [Eine E-Rechnung senden](help:user.money.einvoice.send) · [E-Rechnungen Ihrer Lieferanten empfangen](help:user.money.einvoice.receive) · [Rechtliche Identität](help:user.money.legal.identity)

<!-- anchor: user.money.einvoice.endpoint -->
### Upload-URL

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Die Adresse, unter der Ihre Plattform Rechnungen entgegennimmt.

<p><img src="images/user-money-einvoice-endpoint--f.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie die [E-Rechnungs-Plattform](app:/einvoice-config).
2. Fügen Sie die Adresse bei **Upload-URL** ein, genau so, wie Ihre Plattform sie dokumentiert.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Sie stammt aus der Dokumentation Ihrer Plattform oder von Ihrem Anbieter.

**Siehe auch:** [Token oder Zugangsdaten](help:user.money.einvoice.token)

<!-- anchor: user.money.einvoice.token -->
### Token oder Zugangsdaten

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Das Geheimnis, das der Plattform beweist, dass der Upload von Ihnen stammt.

<p><img src="images/user-money-einvoice-token--f.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie die [E-Rechnungs-Plattform](app:/einvoice-config).
2. Fügen Sie den Schlüssel bei **Token oder Zugangsdaten** ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Nach dem Speichern steht auf dem Bildschirm „Ein Token ist gespeichert“. Geben Sie nur dann einen neuen ein, wenn Sie ihn ersetzen wollen.
- Er wird auf dem Server aufbewahrt und kommt nie wieder heraus.

**Siehe auch:** [Auth-Header](help:user.money.einvoice.auth-header)

<!-- anchor: user.money.einvoice.auth-header -->
### Auth-Header

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Der Name des Headers, der den Token trägt.

<p><img src="images/user-money-einvoice-auth-header--f.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie die [E-Rechnungs-Plattform](app:/einvoice-config).
2. Erwartet Ihre Plattform einen anderen Header als den üblichen, geben Sie seinen Namen bei **Auth-Header (Standard Authorization)** ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Bleibt das Feld leer, wird `Authorization` verwendet.

**Siehe auch:** [Feldname der Datei](help:user.money.einvoice.file-field)

<!-- anchor: user.money.einvoice.file-field -->
### Feldname der Datei

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Der Name des Formularfelds, das die Rechnungsdatei trägt.

<p><img src="images/user-money-einvoice-file-field--f.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie die [E-Rechnungs-Plattform](app:/einvoice-config).
2. Erwartet Ihre Plattform einen anderen Feldnamen, geben Sie ihn bei **Feldname der Datei (Standard file)** ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Bleibt das Feld leer, wird `file` verwendet.

**Siehe auch:** [Upload-URL](help:user.money.einvoice.endpoint)

<!-- anchor: user.money.einvoice.customer-delivery -->
### Zustelldienst des Kunden

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Ihr Kunde erhält seine Rechnungen vielleicht nicht über eine staatliche Plattform, sondern über seinen eigenen Peppol-Zugangspunkt, ein Portal oder einen vereinbarten Upload-Dienst.

<p><img src="images/user-money-einvoice-customer-delivery--f.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie die [E-Rechnungs-Plattform](app:/einvoice-config).
2. Füllen Sie beim **Zustelldienst des Kunden** dieselben vier Felder aus wie oben.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Er ist von der staatlichen Plattform getrennt. Beide können eingerichtet sein, und jede Rechnung bietet beide Sendewege an.

**Siehe auch:** [Eine E-Rechnung senden](help:user.money.einvoice.send)

<!-- anchor: user.money.einvoice.uat -->
### UAT-Endpunkt und -Token

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten üben, bevor Sie echte Rechnungen senden.

<p><img src="images/user-money-einvoice-uat--f.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie die [E-Rechnungs-Plattform](app:/einvoice-config).
2. Füllen Sie unter **Testumgebungen (UAT / Dev)** **UAT-Upload-URL** und **UAT-Token oder Zugangsdaten** aus.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Die Wahl der Umgebung erscheint beim Senden nur, solange der Entwicklermodus eingeschaltet ist.
- Ein Testversand wird als Testversand protokolliert.

**Siehe auch:** [Dev-Endpunkt und -Token](help:user.money.einvoice.dev)

<!-- anchor: user.money.einvoice.dev -->
### Dev-Endpunkt und -Token

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Ein zweiter Test-Endpunkt, für die Entwicklung.

<p><img src="images/user-money-einvoice-dev--f.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie die [E-Rechnungs-Plattform](app:/einvoice-config).
2. Füllen Sie unter **Testumgebungen (UAT / Dev)** **Dev-Upload-URL** und **Dev-Token oder Zugangsdaten** aus.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Es gelten dieselben Regeln wie bei UAT. Der echte Versand geht immer an den Produktiv-Endpunkt.

**Siehe auch:** [UAT-Endpunkt und -Token](help:user.money.einvoice.uat)

<!-- anchor: user.money.einvoice.send -->
### Eine E-Rechnung senden

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten eine ausgestellte Rechnung in ihrer maschinenlesbaren Form übergeben.

**Schritte**

1. Öffnen Sie eine Rechnung unter [Rechnungsstellung](app:/invoices) und tippen Sie auf **E-Rechnung (XML)**.
2. Lesen Sie die Prüfung oben im Blatt: Sie sagt, ob die Datei bereit ist oder was fehlt.
3. Tippen Sie auf **An die staatliche Plattform senden**, **An den Dienst des Kunden senden**, oder laden Sie die Datei herunter bzw. teilen Sie sie (**Factur-X (PDF) herunterladen** trägt das XML im PDF).

**Gut zu wissen**

- Fehlt etwas, listet das Blatt es auf. **Rechtliche Identität vervollständigen** führt Sie zum Bildschirm, der es behebt.
- Eine Rechnung, die signiert wurde, bevor Sie Ihre Identität vervollständigt haben, behält, womit sie ausgestellt wurde. Markieren Sie sie als fehlerhaft und stellen Sie eine Ersatzrechnung aus, wenn es darauf ankommt.
- Welchen Weg ein Kunde nutzen muss, hängt von Ihrem Land und vom Kunden ab. Klären Sie das mit Ihrer Buchhaltung.
- Geht die Antwort der Plattform verloren, nachdem das Dokument möglicherweise gesendet wurde, zeigt die Rechnung **Ergebnis unbekannt** und **Senden** wird nicht mehr angeboten. Prüfen Sie den Eintrag der Plattform, tippen Sie dann auf **Festhalten, was passiert ist** und geben Sie an, was Sie gefunden haben, woher Sie sicher sind und was Sie geprüft haben. Wer Rechnungen ausstellen darf, kann das einmal tun; dabei wird nichts gesendet.
- Eine Rechnung, die gesendet wurde, wird nicht neu geschrieben: Senden Sie sie erneut, gilt die Datei, die hinausging, auch wenn sich die Regeln seither geändert haben. Hat die Plattform sie abgelehnt, berichtigen Sie den Fehler und senden Sie erneut: Eine neue Datei geht hinaus, und die abgelehnte bleibt aufbewahrt.

**Siehe auch:** [Die E-Rechnungs-Plattform](help:user.money.einvoice.overview) · [Der Bildschirm Rechnungsstellung](help:user.invoicing.hub)

<!-- anchor: user.money.einvoice.receive -->
### E-Rechnungen Ihrer Lieferanten empfangen

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie verbinden Ihre französische Plattform einmal. Danach kommen die elektronischen Rechnungen Ihrer Lieferanten von selbst in DesKilo an.

<p><img src="images/user-money-einvoice-receive--f.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie die [E-Rechnungs-Plattform](app:/einvoice-config) und wählen Sie unter **Kanal** die **Französische zugelassene Plattform (PA)**.
2. Wählen Sie unter **Französische Plattform** SUPER PDP und geben Sie **Client-ID** und **Client-Geheimnis** aus Ihrem Konto dort ein. **Konto bei SUPER PDP eröffnen** führt Sie auf deren Seite. Bei **Eine andere Plattform mit der Standardschnittstelle** geben Sie auch deren Adressen ein.
3. Tippen Sie auf **Speichern** und dann auf **Verbindung prüfen**. Sie lesen, welchem Unternehmen das Konto gehört und ob es ein echtes Konto oder ein Testkonto ist.
4. Sehen Sie nach **Rechnungen von Lieferanten empfangen**. Die erste gute Prüfung Ihres eigenen echten Kontos schaltet es ein. Bei einem Testkonto schalten Sie es selbst ein.

**Gut zu wissen**

- Solange es eingeschaltet ist, fragt DesKilo die Plattform jede Stunde nach neuen Rechnungen. Unter dem Schalter lesen Sie, wann zuletzt gefragt wurde und was gegebenenfalls schiefging.
- Schalten Sie den Schalter aus, bleibt er aus: Eine spätere Prüfung schaltet ihn nicht wieder ein. Auf der Testseite eines Unternehmens ist er aus, bis Sie ihn dort einschalten.
- Sagt die Prüfung, dass die Unternehmensnummer nicht Ihre ist, nehmen Sie das Konto Ihres eigenen Unternehmens oder berichtigen Sie die Nummer in Ihrer rechtlichen Identität.
- Der Empfang funktioniert, sobald der Server Ihres Unternehmens diese Funktion hat; bis dahin sagt die Prüfung, dass die Verbindung noch nicht geprüft werden kann. **E-Rechnungszustellung an Kunden** muss eingeschaltet sein, und nur wer die Berechtigung **Integrationen verwalten** hat, kann die Plattform verbinden.

**Siehe auch:** [Empfangene E-Rechnungen](help:user.money.einvoice.received) · [Die E-Rechnungs-Plattform](help:user.money.einvoice.overview)

<!-- anchor: user.money.einvoice.received -->
### Empfangene E-Rechnungen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie finden die elektronischen Rechnungen Ihrer Lieferanten an einem Ort und entscheiden über jede.

<p><img src="images/user-money-einvoice-received--f.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie **Empfangene E-Rechnungen** über [Buchhaltung & MwSt](app:/money/accounting) oder tippen Sie in **Was auf Sie wartet** auf die Zeile zu den E-Rechnungen der Lieferanten. Kümmern Sie sich auch um die Verbindungen, heißt die Seite **E-Rechnungs-Plattform** und die Rechnungen stehen unter den Einstellungen.
2. Sehen Sie unter **Lieferantenrechnungen** nach. Was Ihre Plattform übergeben hat, wird beim Öffnen der Seite gelesen und steht dort als **Zu entscheiden**. Genehmigt oder bezahlt wird dadurch nichts.
3. Haben Sie eine Rechnung selbst erhalten, tippen Sie auf **Lieferantenrechnung hinzufügen (XML oder PDF)** oder ziehen Sie die Datei auf die Seite. Eine XML-Datei liest DesKilo sofort; in einem PDF sucht es die mitgelieferten Rechnungsdaten. Danach steht da, ob die Rechnung in Ihrem Eingang ist, schon da war oder beiseitegelegt wurde.
4. Tippen Sie auf **Einer Ausgabe zuordnen**, wenn die Ausgabe schon eingereicht ist, oder auf **Ablehnen** und nennen Sie einen Grund.
5. Sehen Sie auch unter **Angekommen, nicht in Ihrem Eingang** nach: Was dort steht, ist noch nicht unter Ihren Rechnungen, und der Grund steht dabei. Tippen Sie auf **Datei speichern**, um es anzusehen, und auf **Trotzdem ablegen**, wenn die Rechnung doch für Sie ist.

**Gut zu wissen**

- Eine Rechnung an ein anderes Unternehmen wird beiseitegelegt, ebenso eine, die schon da ist: dieselbe Rechnung noch einmal, oder eine, deren Nummer Sie selbst mit einer Rechnung dieses Lieferanten erfasst haben. Sie wartet dort, bis jemand entscheidet.
- **Gleiche Nummer, aber nicht gleich.** Zwei Rechnungen können dieselbe Nummer, denselben Tag und denselben Gesamtbetrag haben und sich trotzdem unterscheiden, zum Beispiel im Fälligkeitstag, in den Positionen oder in der Bankverbindung. Die spätere sagt dann **Gleiche Nummer wie die Rechnung vom …, aber …** und nennt, was abweicht. Nichts wurde beiseitegelegt: Beide stehen hier, und ein Mensch entscheidet, welche gilt.
- Eine Datei, die sich nicht lesen lässt, bleibt mit ihrem Grund dort: ein PDF ohne Rechnungsdaten, eine beschädigte Datei, Summen, die nicht stimmen. Speichern Sie die Datei und geben Sie die Rechnung von Hand ein.
- Ein PDF darf höchstens 10 MB groß sein. Fügen Sie dasselbe PDF noch einmal hinzu, wird es nicht zweimal abgelegt.
- Ein Lieferant, der ein verknüpftes Unternehmen ist, erfährt von Ihrer Ablehnung nur, wenn Sie das eingeschaltet haben: siehe [Eine Rechnung ablehnen und es dem Lieferanten sagen](help:user.money.purchases.refusal). Jeder andere Lieferant erfährt es nicht durch DesKilo. Lehnen Sie die Rechnung auch auf Ihrer Plattform ab.
- Wer die Finanzen sieht, kann diese Seite lesen, ohne sich um die Verbindungen zu kümmern. Zum Ablegen, Zuordnen und Ablehnen braucht es auch die Berechtigung **Ausgaben genehmigen**: Was angekommen ist, wartet, bis jemand mit beiden die Seite öffnet.

**Siehe auch:** [E-Rechnungen Ihrer Lieferanten empfangen](help:user.money.einvoice.receive) · [Die E-Rechnungs-Plattform](help:user.money.einvoice.overview)

<!-- anchor: user.money.reports.invoice-template -->
### Die PDF-Vorlage der Rechnung

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten, dass Ihre Rechnungen nach Ihnen aussehen: Logo, Layout, Wortlaut.

<p><img src="images/user-money-reports-invoice-template.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie [Berichte](app:/reports?section=templates) und den Reiter **Vorlagen**.
2. Tippen Sie auf **Berichtseditor**.

**Gut zu wissen**

- Die Vorlage ändert nur das PDF. Das XML der E-Rechnung wird nie angetastet.
- Eine ausgestellte Rechnung behält das Original, mit dem sie ausgestellt wurde: eine später geänderte Vorlage ändert nur die danach ausgestellten Rechnungen. Bilder, die eine Rechnung größer machen, als ein Original sein darf, verhindern, dass ihr Original aufbewahrt wird; verwenden Sie kleinere Bilder.
- Jede Person mit der Berechtigung, Dokumente zu gestalten, kann das tun.
- Eine Vorlage, die sich nicht darstellen lässt, blockiert nie ein Dokument: Das eingebaute Layout übernimmt. Es druckt die gesetzlich vorgeschriebenen Angaben unter die Summen, etwa wann die Umsatzsteuer fällig wird, die Zahlungsbedingungen und die Verzugszinsen; das gilt auch für zusammengefasste Rechnungen, die hinter einer Rechnung gedruckt werden.

**Siehe auch:** [Der Berichtseditor](help:user.money.reports.editor)

<!-- anchor: user.money.reports.editor -->
### Der Berichtseditor

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie gestalten ein Dokument auf einer Seite, statt Code zu schreiben.

<p><img src="images/user-money-reports-editor.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie den [Berichtseditor](app:/report-editor).
2. Wählen Sie das Dokument mit den Chips (Rechnung, Proforma, Abrechnung, Mahnungen und die anderen Berichte).
3. Tippen Sie im **Entwurf** auf eine Zeile, um sie zu bearbeiten, fügen Sie Zeilen hinzu oder ziehen Sie zum Umsortieren. Tippen Sie auf **Vorschau**, um es mit Ihren Daten zu sehen.
4. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Der Modus **Markup** bearbeitet dieselben Bänder als Text.
- **Bild einfügen** setzt ein Logo, einen Stempel oder eine Unterschrift aus der Bildbibliothek ein.
- Die **Schnellvorschau** stellt sofort mit Ihrer neuesten Rechnung dar, oder mit Beispieldaten, wenn es keine gibt. **Auf Standard zurücksetzen** bringt das eingebaute Layout zurück.
- **Diese Vorlage exportieren** und **Vorlage importieren** bringen einen Entwurf als Datei hinein und heraus. Die Option **Positioniertes Layout (XML)** ist für Dokumente gedacht, die zu einem Fensterkuvert oder einem nationalen Formular passen müssen.
- Beim Verlassen mit ungespeicherter Arbeit werden Sie vorher gefragt.

**Siehe auch:** [Vorlagen und Voreinstellungen](help:user.money.reports.presets) · [Sprachen](help:user.money.reports.languages)

<!-- anchor: user.money.reports.presets -->
### Fertige Vorlagen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie beginnen mit einem fertigen Entwurf und ändern, was Sie möchten.

<p><img src="images/user-money-reports-presets.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie den [Berichtseditor](app:/report-editor) und wählen Sie ein Dokument.
2. Tippen Sie auf **Vorlagen** und wählen Sie **Professionell**, **Klassisch**, **Einfach**, **Ausführlich** oder **Formeller Brief**.
3. Bestätigen Sie das Ersetzen, wenn die App fragt, bearbeiten Sie dann und **Speichern** Sie.

**Gut zu wissen**

- Das Ersetzen eines Layouts lässt sich mit **Rückgängig** zurücknehmen.
- Die strukturellen Berichte (Kontenplan, Badges, QR-Karten) haben ein mitgeliefertes Layout.
- Rechnungsvorlagen tragen bereits Ihre rechtlichen Angaben. Sie drucken weiterhin nur, was Sie unter den [Rechnungsangaben](help:user.money.legal.identity) eingegeben haben.

**Siehe auch:** [Der Berichtseditor](help:user.money.reports.editor)

<!-- anchor: user.money.reports.languages -->
### Ein Entwurf pro Sprache

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Ihre Mitglieder lesen ihre Dokumente in ihrer eigenen Sprache.

<p><img src="images/user-money-reports-languages--f.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie den [Berichtseditor](app:/report-editor).
2. Wählen Sie unter dem Dokument **Standard (alle Sprachen)** oder eine der Sprachen EN, FR, DE, ES, IT.
3. Bearbeiten Sie die Bänder für diese Sprache und **Speichern** Sie. **Für diese Sprache den Standard verwenden** entfernt einen eigenen Entwurf.

**Gut zu wissen**

- Ein Punkt an einer Sprache bedeutet, dass sie einen eigenen Entwurf hat; sonst erbt sie den Standard.
- Das Dokument eines Mitglieds wird in dessen Sprache gedruckt, wenn dafür ein Entwurf existiert, sonst in der Standardsprache des Workspace.

**Siehe auch:** [Sprache des Workspace](help:user.workspace.settings.language)

<!-- anchor: user.invoicing.hub -->
### Der Bildschirm Rechnungsstellung

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie öffnen die Rechnungsstellung und sehen, was Ihnen geschuldet wird, was als Nächstes zu tun ist und die Rechnungen jedes Kunden.

<p><img src="images/user-invoicing-hub--tasks.en.jpg" width="280"></p>

*Zu tun*

<details>
<summary>Vollständiger Screenshot (Englisch)</summary>

<p><img src="images/user-invoicing-hub.en.jpg" width="280"></p>

</details>

**Schritte**

1. Öffnen Sie die [Rechnungsstellung](app:/invoices).
2. Lesen Sie **Offen an Sie**: was **Überfällig** ist, was **Noch nicht fällig** ist, und die Zahlen **Berechnet im** und **Eingegangen im** dieses Monats.
3. Arbeiten Sie **Zu tun** ab: Jeder Eintrag sagt, was zu tun ist und für wie viele, und hat eine Schaltfläche, die ihn öffnet. Ist nichts mehr übrig, steht dort **Alles ist erledigt.**
4. Wählen Sie darunter **Offen**, **Überfällig**, **Zu bestätigen**, **Bezahlt** oder **Gutschriften**, und lesen Sie die Liste nach **Kunden** oder nach **Rechnungen**. **Suchen** findet einen Kunden oder eine Nummer.
5. Tippen Sie auf **Neu** für eine einzelne Rechnung und auf **Mehr** für **Bezahlte und abgeschlossene Rechnungen**, **Meine eigenen Rechnungen**, **Rechnungsregister**, **PDF-Vorlage der Rechnung** und **So funktioniert die Abrechnung**.

**Gut zu wissen**

- Ein Kunde mit Vermietungen bis heute, die auf keiner Rechnung stehen, hat unter **Zu tun** einen eigenen Eintrag: Name, Anzahl der Vermietungen, Betrag und **Abrechnen**. Die Schaltfläche öffnet eine neue Rechnung mit diesen Vermietungen; die Seite des Kunden zeigt dieselbe Zeile. Spätere Termine einer wiederholten Vermietung warten, bis ihr Tag gekommen ist.
- Eine Rechnung, die nicht von selbst ausgestellt wurde, hat einen Eintrag unter **Zu tun**; geplante Ausgaben und Läufe, die nicht durchgelaufen sind, haben einen zweiten. **Gründe anzeigen** öffnet die Liste: der Kunde, der Monat, der Grund und eine Schaltfläche. **Kunde öffnen** führt zur fehlenden Adresse; zurück in der Liste tippen Sie auf **Ausstellen**. Die Zeile verschwindet, sobald die Rechnung da ist. Siehe [Rechnungsplan](help:user.money.billing.schedule).
- **Berechnet im** zählt dieselben Rechnungen wie die Übersicht, die Geschäftsanalyse und das Rechnungsregister und zieht die im Monat ausgestellten Gutschriften ab: Eine Rechnung zählt in ihrem Abrechnungsmonat und, wenn sie keinen hat, im Monat der Ausstellung. Das aus einer Zahl geöffnete Register listet die Rechnungen dahinter.
- Eine Gutschrift, die der Betrieb schuldet, zählt nie zu dem, was Ihnen geschuldet wird: Sie wartet in **Erstattungen auszahlen**.
- Jeder Status ist ein Wort und eine Farbe: **Heute fällig**, **Zahlung eingegangen · zuzuordnen**, **Wartet auf die Bestätigung des Kunden**, **Angehalten**. Eine Rechnung ist ab dem Tag nach ihrer Fälligkeit überfällig: Erst dann zählt sie die Tage, und erst dann wird eine Mahnung angeboten.
- Ihre eigenen Rechnungen finden Sie in Ihren Finanzen unter **Meine eigenen Rechnungen**.
- Rechnungen werden nie bearbeitet oder gelöscht: Eine falsche wird mit einer Ersatzrechnung korrigiert.
- Solange die Liste noch gelesen wird, steht dort **Noch nicht alles gelesen.** statt einer Zahl; gezählt wird, wenn alles da ist.
- Im Menü zählt die Zahl neben **Rechnungen**, was in den Rechnungen des Betriebs auf Sie wartet. Die Zahl neben **Meine Finanzen** betrifft nur Ihr eigenes Geld.

**Siehe auch:** [Den Monat abrechnen](help:user.invoicing.month) · [Eine Rechnung verfolgen](help:user.invoicing.open)

<!-- anchor: user.invoicing.month -->
### Den Monat abrechnen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Im gerade beendeten Monat sind noch Kunden abzurechnen, und Sie stellen ihre Rechnungen in einem Durchgang aus.

<p><img src="images/user-invoicing-month--review.en.jpg" width="280"></p>

*Muss ergänzt werden*

<details>
<summary>Vollständiger Screenshot (Englisch)</summary>

<p><img src="images/user-invoicing-month.en.jpg" width="280"></p>

</details>

**Schritte**

1. Suchen Sie in der [Rechnungsstellung](app:/invoices) unter **Zu tun** den Eintrag mit dem Monat (zum Beispiel „April abrechnen“) und tippen Sie auf die Schaltfläche dieses Monats, zum Beispiel **April 2027 prüfen**.
2. Lesen Sie die Liste: Jeder Kunde mit etwas abzurechnen ist angehakt, mit seinem Betrag. **Alle** hakt alle zusammen an oder ab.
3. Ein Kunde mit **Muss ergänzt werden** sagt, was fehlt. Tippen Sie auf **Ergänzen**, vervollständigen Sie es und kehren Sie zurück: Der Kunde wird neu gelesen.
4. Tippen Sie auf die Schaltfläche zum Ausstellen mit Anzahl und Betrag.
5. Lesen Sie, was geschah (**Ausgestellt**, **Wartet auf eine Freigabe** oder **Nicht erledigt**), und tippen Sie auf **Fertig**.

**Gut zu wissen**

- Ein Monat, dessen Gutschriften die Kosten übersteigen, ergibt eine Gutschrift: Der Betrieb schuldet sie, und sie wartet in **Erstattungen auszahlen**.
- Fehlt eine Angabe Ihres Betriebs, wird das einmal oben gesagt, mit einem einzigen **Ergänzen**; nichts wird ausgestellt, solange sie fehlt.
- Was nicht erledigt wurde, bleibt in **Zu tun**, und **Für diese wiederholen** versucht es erneut, ohne etwas doppelt auszustellen.
- Auch wer gegangen ist, steht in der Liste, mit „War Mitglied bis“ und dem Monat, bis der letzte Monat berechnet ist. Was dafür berechnet wird: [Eine Mitgliedschaft beenden](help:user.members.leaving).
- **Noch auf keiner Rechnung** erscheint über der Liste nur, solange etwas auf keiner Rechnung steht, das nach der Rechnung angenommen wurde. **Auf die Rechnung für** mit dem Monat erledigt es für einen Eintrag, eine Schaltfläche für alle eindeutigen. Der Tag bleibt, und nichts wird doppelt berechnet.
- Ein Eintrag **Zu prüfen** steht vielleicht schon auf der Rechnung seines Monats: Sehen Sie zuerst dort nach. Wo ein Tipp nicht reicht, nennt die Zeile den Grund: Für jemanden, der gegangen ist, kommt keine weitere Rechnung, oder die Bücher dieses Tages sind geschlossen.
- **Proforma ansehen** zeigt die Rechnung eines Kunden, bevor es sie gibt.

**Siehe auch:** [Der Bildschirm Rechnungsstellung](help:user.invoicing.hub) · [Eine Gutschrift auszahlen](help:user.invoicing.refunds)

<!-- anchor: user.invoicing.new-invoice -->
### Eine Rechnung ausstellen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie stellen einem Mitglied einen Monat in Rechnung.

<p><img src="images/user-invoicing-new-invoice.de.jpg" width="280"></p>

**Schritte**

1. Tippen Sie in der [Rechnungsstellung](app:/invoices) auf **Neu**. Für einen ganzen Monat siehe [Den Monat abrechnen](help:user.invoicing.month).
2. Wählen Sie das **Mitglied** und den Monat. Die Positionen stammen aus dem Erfassten.
3. Schalten Sie **Detaillierten Anhang aufnehmen (Check-ins, Services, Zahlungen)** ein, wenn Sie ihn wünschen.
4. Tippen Sie auf **Rechnung ausstellen**.

**Gut zu wissen**

- Rechnungen werden aus erfassten Daten abgeleitet und lassen sich nicht von Hand zusammenstellen. Die letzte Zeile ist der **Saldo**.
- Ein Monat kann pro Mitglied nur einmal abgerechnet werden, und bei einem laufenden Monat werden Sie gewarnt, dass sich Positionen ändern können.
- Wer gegangen ist, lässt sich für die Monate wählen, in denen die Person Mitglied war. Spätere Monate werden hier nicht berechnet: Schreiben Sie ihr eine [Rechnung für Waren oder Leistungen](help:user.money.invoices.standalone).
- Fehlt eine erforderliche Angabe, listet **Vor der Ausstellung bitte ergänzen** sie auf (Adresse, Umsatzsteuer-ID, Befreiungsgrundlage, Steuersatz; auch das Land des Space, das ein Mitgliedstaat der Europäischen Union, das Vereinigte Königreich, die Schweiz oder Kanada sein muss).
- In dieser Version ist das Ausstellen in der App für Spaces in den Mitgliedstaaten der Europäischen Union, im Vereinigten Königreich, in der Schweiz und in Kanada möglich, auch für Kunden im Ausland: Ein Arbeitsplatz, ein Büro oder ein Raum trägt Ihre Umsatzsteuer, wo immer der Kunde lebt. Rechnungen an befreite Käufer, Rechnungen über Ware für das Ausland, die nicht [jede Bedingung](help:user.money.goods-abroad) erfüllt, und eine Steuerschuldnerschaft des Empfängers ohne gültige VIES-Prüfung werden außerhalb der App mit Ihrer Buchhaltung ausgestellt, und eine allgemeine Dienstleistung an einen Kunden im Ausland braucht zuerst dessen Kundeneigenschaft (Unternehmer oder Verbraucher).
- Eine ausgestellte Rechnung ist signiert und unveränderlich.

**Siehe auch:** [Monatsabschluss-Assistent](help:user.invoicing.wizard)

<!-- anchor: user.invoicing.projects -->
### Ein Kundenprojekt führen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie legen ein Projekt für einen Kunden an, erfassen die Arbeit daran und sehen, was es einbringt und was es kostet.

<p><img src="images/user-invoicing-project-desk.de.jpg" width="560"></p>

**Schritte**

1. Öffnen Sie unter **Verkauf & Zahlungseingang** die [Projekte](app:/money/projects) und tippen Sie auf **Neues Projekt**.
2. Geben Sie die **Bezeichnung** ein und wählen Sie den **Kunden**. Einen Kunden, der noch nicht in der Liste steht, legen Sie an ihrem Ende mit **Neuer Kunde** an. Alles andere ist freiwillig.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- **Die Seite eines Projekts hat drei Tabs.** **Übersicht**: wo das Projekt steht. **Arbeit**: alles Erfasste, mit den Schaltflächen zum Hinzufügen. **Team**: der Kunde, wer das Projekt leitet, die Mitglieder und die Lieferanten. Auf einem breiten Bildschirm öffnet sich die Seite neben der Liste. Solange **Projekt-Meilensteine** eingeschaltet ist, gibt es einen vierten: [Meilensteine](help:user.invoicing.project-milestones).

<p><img src="images/user-invoicing-project-overview.de.jpg" width="280"></p>

- **Was die Zahlen bedeuten.** **Zeit**: bis heute gearbeitet, gemessen an **Geplante Stunden**. **Budget**: abrechenbar, auf einem Entwurf oder berechnet, gemessen an **Budget ohne MwSt.** **Zu berechnen**: was Sie jetzt abrechnen können. **Unbezahlt**: berechnet und nicht bezahlt, mit MwSt.; alle anderen sind ohne. **Kundenaufträge**: was die bestätigten Aufträge zu diesem Projekt ausmachen und wie viel davon berechnet ist; die Zahl erscheint, sobald es einen solchen Auftrag gibt. **Marge**: der Umsatz und die berechneten Kundenaufträge, abzüglich der Kosten.
- Kosten und Marge sieht nur, wer das Recht **Lieferantenrechnungen erfassen** hat. Wurden Kosten mit MwSt. eingegeben, steht statt der Marge **Unbekannt**.
- Ein Eintrag, dessen Rechnung storniert oder ganz gutgeschrieben wurde, zählt nicht als Verkauf und wird nicht noch einmal angeboten. Die Seite sagt, wie viele es sind.
- **Was zählt, und wie oft.** Eine Lieferantenrechnung zu einer Bestellung des Projekts zählt zu den Kosten, sobald Sie sie einreichen; nennt eine erfasste Arbeit dieselbe Rechnung, zählen nur die Kosten dieser Arbeit. Dokumente in einer anderen Währung sind in den Zahlen nicht enthalten, außer einer Lieferantenrechnung, deren Wechselkurs erfasst ist, und die Seite sagt, wie viele fehlen.
- **Dokumente**, unter den Zahlen, zeigt die Kundenaufträge, die Rechnungen und Gutschriften an den Kunden, die Bestellungen und die Lieferantenrechnungen: zuerst die neuesten fünf, und **Alle Dokumente** zeigt die übrigen. Jedes öffnet seine eigene Seite. Ohne das Recht **Lieferantenrechnungen erfassen** sehen Sie keine Bestellungen und keine Lieferantenrechnungen.
- **Etwas für das Projekt bestellen.** **Neue Bestellung**, oben in der Übersicht, öffnet eine Bestellung, in der das **Projekt** schon eingetragen ist; angeboten wird sie allen, die bestellen dürfen, solange das Projekt offen ist. In jedem Entwurf können Sie das **Projekt** selbst wählen; abgeschlossene werden nicht angeboten. Die Rechnung des Lieferanten kommt über ihre Bestellung zum Projekt: Nennen Sie diese in der Rechnung unter **Bestellung**.
- Der **Verlauf** zeigt, was als Nächstes kommt und was zuletzt getan wurde. **Alle Arbeiten** öffnet den Tab **Arbeit**.
- Tippen Sie im Tab **Arbeit** auf **+ Zeit**, **+ Verkauf**, **+ Einkauf**, **+ Person** oder **+ Termin**. Das Projekt ist schon gewählt. Mitten am Tag tippen Sie im [Kalender](app:/calendar) auf eine Arbeit: Das Projekt dazu öffnet sich in diesem Tab, dort, wo diese Arbeit steht.
- **Wer was macht.** Sobald das Unternehmen mehrere aktive Mitglieder hat, steht bei einem Termin und bei einer Zeit, wer sie macht. Bei einem offenen Termin, den niemand macht, steht **noch niemand**. Im Formular heißt das Feld **Wer macht es**; mit **Zuweisen** geben Sie einen Termin jemand anderem.
- **Erledigt** hält bei einem Termin den Tag fest, an dem er erledigt wurde; **Wieder öffnen** nimmt das zurück.
- **Wo ein Termin stattfindet.** Ein Termin hat das Feld **Ort (optional)**, zum Beispiel „Baustelle, Mühlweg 12“. Der Ort steht dann in der Zeile des Termins, im Kalender und bei dem Mitglied, das ihn wahrnimmt. Wird aus dem Termin eine Zeit, nennt deren Notiz den Ort.
- **Platz reservieren.** Im Tab **Arbeit** öffnet **Platz reservieren** die [Buchungsseite](help:user.reserve.book) für das Projekt. Wählen Sie Platz und Zeit wie immer. Sobald die Buchung gilt, zeigt das Projekt einen Termin mit ihrem Tag und ihren Zeiten. **Ohne das Projekt buchen** macht nur eine Buchung. Die Schaltfläche ist da, solange Buchungen eingeschaltet sind und Sie buchen dürfen.
- **Eine Buchung, ein Termin.** Ein Termin mit reserviertem Platz nimmt Tag und Zeiten aus der Buchung: Ändern Sie sie dort, mit **Buchung öffnen**. Wird die Buchung storniert, bleibt der Termin und sagt es. Entfernen Sie den Termin, bleibt die Buchung. Wer die Buchung nicht sehen darf, liest nur **Ein Platz ist reserviert**.
- **Eine Buchung ohne Projekt.** Hat eine Buchung auf eine Entscheidung gewartet oder kam sie nicht ins Projekt, steht sie unter **Buchungen ohne Projekt**. **Diese Buchung mit dem Projekt verknüpfen** macht daraus den Termin, einmal, auch wenn Sie öfter tippen.
- **Schon belegt?** Geben Sie einen Termin zu einer Uhrzeit ein, zu der die Person andere Arbeit hat, zeigt das Formular **Auch geplant** mit dieser Arbeit. Das ist ein Hinweis; Sie können trotzdem speichern.
- Im Tab **Team** nehmen Sie mit **Ins Team aufnehmen** ein Mitglied oder einen Lieferanten auf, mit der Aufgabe im Projekt. Ein Lieferant bekommt dadurch kein Konto. Wer bestellen darf, beginnt auf der Karte eines Lieferanten eine **Neue Bestellung**; der Lieferant und das Projekt sind schon gewählt.
- **Der Satz eines Mitglieds.** Solange **Zeit der Mitglieder** eingeschaltet ist, [erfassen die Mitglieder des Teams ihre Zeit selbst](help:user.invoicing.project-time). Im Tab **Team** legen Sie mit **Satz festlegen** fest, zu welchem Preis eine Stunde von ihnen berechnet wird. Ohne Satz zählt die Zeit bei den Stunden und ist nicht berechenbar; ein neuer Satz gilt nur für Zeit, die danach erfasst wird.
- **Zeit, die wartet.** Im Tab **Arbeit** steht unter **Wartet auf eine Entscheidung** die Zeit von Mitgliedern, die noch niemand angenommen hat oder die an sie zurückging. Sie zählt in keiner Summe und kommt auf keine Rechnung. Solange Zeit wartet, lässt sich das Projekt nicht abschließen: Wer entscheiden darf, nimmt sie unter [Ereignisse](app:/events) an oder lehnt sie ab.

<p><img src="images/user-invoicing-project-waiting.de.jpg" width="280"></p>

- Geben Sie eine Zeit so ein, wie Sie sie sagen: „2 T“, „7,5 h“, „1:30“ oder „90 min“. Ein Tag hat acht Stunden, und das Feld zeigt, wie es gelesen wurde, zum Beispiel „2 Tage = 16 h“. Eine Zahl allein sind Stunden.
- Macht eine freie Mitarbeiterin oder ein freier Mitarbeiter die Arbeit, wählen Sie den Lieferanten und geben Sie neben Ihrem Preis die **Kosten ohne MwSt. / h** ein. Vorgeschlagen wird, was dieser Lieferant zuletzt in diesem Projekt verlangt hat, sonst in einem anderen.
- **Die Arbeit für eine Rechnung auswählen.** Tippen Sie oben in der Übersicht auf **Zeit und Verkäufe abrechnen**. Alles, was bis heute bereit ist, ist angehakt, höchstens 100 Zeilen; Arbeit mit einem späteren Tag steht ohne Häkchen unter **Für später geplant**, und ein geplanter Termin wird nicht angeboten. Darunter stehen die **Summe vor MwSt.** des Angehakten und das **Leistungsdatum**, der letzte angehakte Tag. **Entwurf erstellen** öffnet den Entwurf; prüfen Sie ihn und stellen Sie ihn aus wie jede Rechnung.
- **Was Sie nicht anhaken, bleibt bereit** für die nächste Rechnung. Auch eine Zeile, die Sie aus dem Entwurf nehmen, ist wieder bereit. Nichts wird zweimal abgerechnet.
- **Die Rechnung des Lieferanten wird gleich vorbereitet.** Unter der Summe legt ein Häkchen für jeden Lieferanten, dessen Arbeit angehakt ist, einen Rechnungsentwurf an, mit einer Zeile je Eintrag. Ohne das Häkchen machen Sie die Rechnung später am Eintrag mit **Entwurf erstellen**.
- Diese Rechnung rechnet die MwSt. hinzu, zum Satz der letzten Rechnung dieses Lieferanten, sonst zu Ihrem eigenen Regelsatz. Vergleichen Sie sie mit dem Beleg, bevor Sie sie einreichen. Das Projekt zählt weiter die Kosten, die Sie eingegeben haben, auch wenn auf der Rechnung ein anderer Betrag steht. Die Arbeit von Lieferanten und ihre Rechnungen sieht nur, wer das Recht **Lieferantenrechnungen erfassen** hat.
- **Nicht berechenbar**, an einer Zeit oder einem Verkauf, der noch abzurechnen ist, hält den Eintrag von jeder Rechnung fern; seine Kosten zählen trotzdem. Auch das Formular für Zeit bietet es an, für Stunden, die Sie für das Unternehmen selbst arbeiten: Dann fragt es nach keinem Preis. **Berechenbar** nimmt das zurück; bei Zeit ohne Preis wird zuerst danach gefragt. Steht die Arbeit auf einem Entwurf, wird beides nicht angeboten.
- **Waren in einem Verkauf.** Führen Sie einen Bestand, füllt **Aus dem Bestand verkauft** im Formular eines Verkaufs den Namen, die Einheit und den Preis für eine Einheit aus, mit oder ohne MwSt., wie er am Artikel steht. Es ist der Preis, der für den Tag des Verkaufs festgelegt ist: Bei einem anderen Tag wird er neu geholt, außer Sie haben selbst einen eingegeben. Die Waren verlassen den Bestand mit der Rechnung.
- **Ein Preis mit MwSt.** Berechnet Ihr Unternehmen MwSt., schalten Sie unter dem Preis **Der Preis enthält die Steuer** ein, wenn Sie einen Betrag mit MwSt. vereinbart haben. Der nächste Eintrag beginnt mit derselben Wahl. Am Eintrag steht neben dem Preis **inkl. MwSt.**; in der Datei und auf Papier steht er in einer eigenen Spalte, **Preis inkl. MwSt.** Zum Beispiel sind 120 Stunden zu 50,00 mit 20 % MwSt. darin 6.000,00 auf der Rechnung, und das Projekt zählt 5.000,00 vor MwSt. Der Satz eines Mitglieds und der Preis eines Meilensteins sind immer ohne MwSt.
- **Projekt abschließen**, oben in der Übersicht, beendet die Arbeit: Nichts kann mehr erfasst oder abgerechnet werden, und alles bleibt lesbar. Solange Arbeit noch abzurechnen ist oder auf einem Entwurf steht, bleibt das Projekt offen und sagt, wie viel übrig ist: Rechnen Sie sie ab oder markieren Sie sie als **Nicht berechenbar**, stellen Sie die Entwürfe aus und schließen Sie dann ab. **Wieder öffnen** nimmt den Abschluss zurück.
- Der **Beginn** ist heute, bis Sie ihn ändern. Geben Sie das **Ende** oder eine **Dauer** in Tagen, Wochen oder Monaten an: Es gilt, was Sie zuletzt eingegeben haben, und das andere wird daraus berechnet. Ein neuer Beginn lässt das Ende stehen.
- **Mehr** im Formular enthält die Kategorie, die **Leitung** (ein aktives Mitglied, sobald es mehrere gibt) und, mit dem Recht **Lieferantenrechnungen erfassen**, das **Kostenbudget**. Berechnet das Unternehmen MwSt., stehen dort zwei weitere Felder: die **Art der Leistung**, von der abhängt, in welchem Land bei Kunden im Ausland die Mehrwertsteuer anfällt, und der **Steuersatz** der Rechnungsentwürfe.

<p><img src="images/user-invoicing-project-more.de.jpg" width="280"></p>

- **Arbeiten an einem Gebäude im Ausland.** Solche Arbeiten werden dort besteuert, wo das Gebäude steht, nicht dort, wo der Kunde sitzt. Wählen Sie als **Art der Leistung** **Arbeiten an einem Gebäude oder Grundstück**, dann erscheint ein Länderfeld: **Land des Gebäudes**. Es beginnt mit Ihrem eigenen Land; im Inland ändert sich nichts. Bei einem anderen Land schalten Sie **Der Kunde schuldet die Mehrwertsteuer in diesem Land** ein, sobald Sie wissen, dass es so ist. Die Rechnungsentwürfe des Projekts übernehmen beides.
- **Ein Beispiel.** Ein Malerbetrieb in Köln streicht für ein französisches Unternehmen ein Büro in Straßburg, für 1.200,00 ohne Umsatzsteuer. Er wählt Frankreich und schaltet **Der Kunde schuldet die Mehrwertsteuer in diesem Land** ein. Die Rechnung lautet auf 1.200,00, ohne Umsatzsteuer.
- **Nicht bestätigt oder ein Privatkunde.** Das Projekt lässt sich speichern, seine Rechnung wird aber nicht ausgestellt. Bestätigen Sie es an der Position oder berichtigen Sie das Land. Einem Privatkunden kann so keine Rechnung gestellt werden: Vielleicht müssen Sie sich in diesem Land für die Mehrwertsteuer registrieren. Die App meldet Sie nirgends an und nennt keinen Steuersatz eines anderen Landes. Fragen Sie im Zweifel eine Steuerberatung, bevor Sie abrechnen.
- **Ein anderer Kunde, ein anderes Land oder eine andere Art der Leistung** nimmt die Bestätigung zurück. Prüfen Sie es dann noch einmal und schalten Sie sie neu ein.
- **Neue Kategorie** unter **Mehr** legt eine Kategorie an, für alle, die die Einstellungen des Unternehmens ändern dürfen. Um später eine hinzuzufügen oder umzubenennen, öffnen Sie **Einstellungen**, dann **Stammdaten**, dann **Leistungskategorien**. Ein früheres Projekt behält seine eigenen Worte, bis Sie eine Kategorie wählen.
- Um ein Projekt zu ändern, tippen Sie in der Übersicht auf **Projekt bearbeiten**. Wird die Änderung abgelehnt, etwa weil ein neuer Zeitraum erfasste Arbeit außerhalb ließe, nennt das Formular den Grund und behält Ihre Eingaben.
- **Wenn inzwischen jemand anderes das Projekt geändert hat.** Änderungen an verschiedenen Feldern gelten beide. Haben Sie beide dasselbe Feld geändert, nennt das Formular es und speichert nichts. Tippen Sie noch einmal auf **Speichern**, damit Ihre Eingaben gelten, oder auf **Projekt neu laden**, um den jetzigen Stand zu sehen; Ihre Eingaben sind dann weg.

**Siehe auch:** [Eine Rechnung ausstellen](help:user.invoicing.new-invoice)

<!-- anchor: user.invoicing.project-time -->
### Ihre Zeit auf einem Projekt erfassen

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie haben an einem Projekt gearbeitet, und Ihre Stunden sollen dafür zählen. Sie messen sie mit dem Timer oder geben sie selbst ein und sehen, ob sie angenommen wurden. Die Seite zeigt Ihnen keinen Satz und keinen Kunden.

<p><img src="images/user-invoicing-project-time.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie im Menü [Zeit](app:/time) und tippen Sie auf **Starten**.
2. Tippen Sie auf **Beenden**, wenn Sie fertig sind. Bei Ihrer Zeit steht nun **Noch nicht gespeichert**.
3. Tippen Sie bei dieser Zeit auf **Fertigstellen**. Prüfen Sie **Projekt**, **Tag** und **Dauer** und schreiben Sie unter **Was haben Sie getan?**, was die Arbeit war.
4. Tippen Sie auf **Speichern**.

Ohne Timer tippen Sie neben **Meine Zeit** auf **Zeit erfassen** und füllen dasselbe Formular aus. Geben Sie die **Dauer** ein, zum Beispiel „2 h“ oder „1:30“; **Startzeit (optional)** hält fest, wann Sie begonnen haben. Sind Sie nur im Team eines Projekts, ist es schon gewählt.

**Gut zu wissen**

- **Während der Timer läuft.** Tippen Sie auf **Projekt und Arbeit angeben**, um zu sagen, wofür er läuft, oder tun Sie es später bei **Fertigstellen**.
- **Dieselbe Arbeit noch einmal.** **Fortsetzen** bei einer Zeit oder bei einem Termin unter **Meine Aufgaben** startet einen neuen Timer für diese Arbeit. Ein laufender Timer endet in diesem Moment und wartet als **Noch nicht gespeichert**.
- **Nur auf diesem Gerät.** Der Timer bleibt auf dem Gerät, auf dem Sie ihn gestartet haben, und läuft weiter, während die App geschlossen ist. **Starten** und **Beenden** brauchen keine Verbindung, **Speichern** schon.
- **Verwerfen** entfernt eine Zeit, die Sie nicht gespeichert haben, endgültig.
- **Bevor Sie speichern.** Niemand sonst sieht die Zeit, und sie zählt nicht.
- **Wer erfassen kann.** **Zeit** steht im Menü, solange **Zeit der Mitglieder** unter [Funktionen](app:/features) eingeschaltet ist, für alle mit dem Recht **Eigene Zeit auf Projekten erfassen**. Das Formular bietet die offenen Projekte an, deren Team Sie nennt. Haben Sie dort keinen Satz, sagt das Formular, dass diese Zeit als nicht berechenbar erfasst wird; wer das Projekt betreut, kann ihr später einen Preis geben. Wenn Sie selbst Rechnungen ausstellen, müssen Sie niemanden fragen: Nennt Sie kein offenes Projekt, nimmt **Mich hinzufügen** auf der Seite Sie mit Ihrem Satz in eines auf, oder **Neues Projekt** legt das erste an. Fehlt nur der Satz, steht im Formular neben dieser Zeile **Satz festlegen**, und was Sie eingegeben oder gestoppt haben, bleibt.
- **Ein Raum für Ihre Arbeit.** **Platz reservieren** auf der Seite **Zeit** öffnet die [Buchungsseite](help:user.reserve.book); Ihre Buchung steht danach unter **Meine Aufgaben**. **Diese Buchung mit einem Projekt verknüpfen** macht dasselbe für eine frühere Buchung. Zeit, die Sie daraus erfassen, nimmt Tag und Zeiten aus der Buchung.
- **Was das Formular ablehnt.** Einen Tag, der erst kommt, einen Tag außerhalb der Projektdaten und mehr als 24 Stunden in einem Eintrag. Es sagt das am Feld, bevor etwas gesendet wird.
- **Bis sie angenommen ist.** Unter **Meine Zeit** steht **Wartet auf eine Entscheidung**; mit **Zurücknehmen** holen Sie sie zurück. Auch eine abgelehnte Zeit und eine, auf die sieben Tage lang niemand antwortet, kommt zu Ihnen zurück: Dort steht **Zählt noch nicht: berichtigen oder entfernen**, mit dem Grund, wenn einer angegeben wurde. Tippen Sie auf **Berichtigen und erneut senden** oder auf **Entfernen**: Bis dahin zählt sie nicht.
- **Angenommen** heißt: Die Zeit zählt für das Projekt, und Sie können sie nicht mehr ändern. Verlangt Ihr Betrieb keine Entscheidung, ist Ihre Zeit angenommen, sobald Sie sie speichern.

**Siehe auch:** [Eine Anfrage annehmen oder ablehnen](help:user.collaborate.accept) · [Ein Kundenprojekt führen](help:user.invoicing.projects)

<!-- anchor: user.invoicing.project-schedule -->
### Ein Projekt planen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten wissen, wann ein Projekt enden kann und welche Aufgabe das bestimmt. Der Zeitplan zeichnet die Aufgaben, was worauf wartet, und die Meilensteine.

**Schritte**

1. Öffnen Sie ein Projekt und tippen Sie auf **Zeitplan**.
2. Tippen Sie auf **Neue Aufgabe**. Sagen Sie, **Was zu tun ist** und wie viele **Arbeitstage** es dauert; 0 macht daraus einen Meilenstein. Unter **Beginnt nach** wählen Sie die Aufgaben, auf die sie wartet.
3. Lesen Sie über dem Diagramm, wann das Projekt endet. Eine Aufgabe mit **Bestimmt das Enddatum** verschiebt das Ende mit jedem Tag, den sie länger dauert; die anderen zeigen ihre **Tage Spielraum**.
4. Ziehen Sie eine Aufgabe auf einen anderen Tag, ziehen Sie an ihrem Ende oder ziehen Sie sie auf eine andere Aufgabe, damit sie nach dieser beginnt. Alles, was auf sie wartet, folgt, solange Sie sie halten. **Rückgängig** nimmt die Änderung zurück.

**Gut zu wissen**

- Gearbeitet wird an den Tagen, an denen Ihr Unternehmen geöffnet ist. **Nicht vor** verhindert, dass eine Aufgabe zu früh beginnt.
- Der Zeitplan enthält Aufgaben und Meilensteine. Ein Termin mit seinem Tag und seinem **Ort (optional)**, etwa eine Baubesprechung, steht auf dem Tab **Arbeit** und im [Kalender](app:/calendar).
- Ein Meilenstein kann den Tag tragen, den Sie zugesagt haben: **Zugesagt für**. Rückt er nach hinten, zeigt das Diagramm diesen Tag weiter. Das **Ende** des Projekts ist im Diagramm sein **Termin**.
- Ist eine Aufgabe erledigt, geben Sie **Wirklich begonnen am** und **Wirklich beendet am** ein: Was auf sie wartet, wird von diesen Tagen an geplant.
- Den Zeitplan gibt es, sobald **Projektzeitplan** unter [Funktionen](app:/features) eingeschaltet ist. **Als Kalenderdatei speichern** gibt seine Tage an Outlook, Apple Kalender oder Google Kalender weiter.

**Siehe auch:** [Ein Kundenprojekt führen](help:user.invoicing.projects) · [Tag, Woche, Monat und Liste im Kalender](help:user.reserve.calendar-views)

<!-- anchor: user.invoicing.project-milestones -->
### Meilensteine und Festpreise

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie haben mit einem Kunden vereinbart, was ein Projekt bis wann liefert, vielleicht jeden Teil zu einem Festpreis. Meilensteine sagen, wie viel geliefert ist, und bringen den Preis auf eine Rechnung, sobald der Teil fertig ist.

**Schritte**

1. Schalten Sie **Projekt-Meilensteine** unter [Funktionen](app:/features) ein. Die Seite eines Projekts hat dann den Tab **Meilensteine**.
2. Öffnen Sie ein Projekt, tippen Sie auf **Meilensteine** und dann auf **Ersten Meilenstein anlegen**.
3. Sagen Sie unter **Was geliefert wird**, was es ist. Der Tag unter **Fällig am** liegt innerhalb der Projektdaten; Sie können ihn weglassen.
4. Geben Sie ein **Gewicht** an, eine ganze Zahl. Die Zeile darunter sagt, wie viel Prozent des Projekts das heute sind.
5. Haben Sie einen Preis vereinbart, tragen Sie den **Festpreis ohne USt** ein. Schalten Sie **Der Kunde nimmt ihn ab** ein, wenn vor dem Ja des Kunden nichts berechnet wird.
6. Ist er fertig, tippen Sie auf **Als erreicht eintragen** und, wenn der Kunde ihn abnimmt, später auf **Abnahme eintragen**. Mit **Prüfen** kommt der Preis dann auf eine Rechnung.

**Gut zu wissen**

- **Wie viel geliefert ist.** Die Übersicht zeigt das Gewicht der erreichten Meilensteine gegen das Gewicht aller und welcher als nächster kommt. Ein Meilenstein mit dreifachem Gewicht zählt dreimal so viel.
- **Was der Preis enthält.** Zeit, die für einen Meilenstein mit Preis erfasst ist, gehört zu diesem Preis und wird nicht berechnet. Schalten Sie **Neben dem Preis abrechnen** ein, wenn eine Stunde dazukommt. Setzen Sie einen Preis erst später, sagt die App, wie viele offene Stunden nun dazugehören.
- **Für welchen Meilenstein eine Arbeit ist.** Das Formular für neue Zeit, Termine und Verkäufe fragt danach. Bei Arbeit, die schon steht, tippen Sie auf ihrer Karte auf **Meilenstein wählen**. Die Auswahl für eine Rechnung listet die Arbeit nach Meilenstein.
- **Auf einem Entwurf oder einer Rechnung** bleiben Preis und Abnahme, wie sie sind. Nehmen Sie die Zeile vom Entwurf, um sie zu ändern.
- **Wieder öffnen** nimmt das Erreichen zurück. **Archivieren** legt einen Meilenstein beiseite, **Wiederherstellen** holt ihn zurück. **Entfernen** gibt es nur, solange er nie erreicht war und keine Arbeit ihn nennt.
- **Das Projekt abschließen.** Solange ein Meilenstein mit Preis auf den Kunden wartet, bleibt das Projekt offen und sagt es.
- Ein Meilenstein mit Tag steht auch im Kalender, für alle, die Rechnungen stellen, und als Marke im **Zeitplan**. Die Meilensteine, die Sie dort als Aufgaben planen, sind davon getrennt: Sie entscheiden, wann das Projekt endet.

**Siehe auch:** [Ein Kundenprojekt führen](help:user.invoicing.projects) · [Ein Projekt planen](help:user.invoicing.project-schedule)

<!-- anchor: user.invoicing.project-report -->
### Die Arbeit eines Projekts als Bericht

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten wissen, was in einer Woche oder einem Monat an einem Projekt getan wurde, von wem und für welchen Teil, oder es abrechnen. Die Liste der Arbeit beantwortet das: Grenzen Sie sie ein, lesen Sie, was sie ergibt, und drucken, exportieren oder berechnen Sie sie.

**Schritte**

1. Öffnen Sie ein Projekt und tippen Sie auf **Arbeit**.
2. Grenzen Sie die Liste ein: Tippen Sie auf **Diese Woche** oder auf **Alle Tage**, um die Tage zu wählen. **Person**, **Meilenstein**, **Art** und **Stand** grenzen weiter ein. Auf dem Telefon stehen sie hinter **Filter**; die Schaltfläche zeigt, wie viele gesetzt sind.
3. Lesen Sie die Summen über den Zeilen: **Stunden**, **Abrechenbare Stunden** und **Umsatz netto**.
4. Tippen Sie auf **Drucken (PDF)** für ein Blatt mit diesen Zeilen und ihren Summen oder auf **Exportieren (CSV)** für eine Datei, die eine Tabellenkalkulation öffnet.
5. Zum Abrechnen haken Sie die Arbeit an und tippen auf **Auswahl abrechnen**. Die Auswahl für die Rechnung öffnet sich mit diesen Zeilen angehakt.
6. **Filter löschen** bringt die ganze Liste zurück.

**Gut zu wissen**

- **Die Summen gelten für die gezeigten Zeilen**, nicht für das ganze Projekt. Ohne Filter sind es die Zahlen der Übersicht.
- **Nach Arbeitstag.** Arbeit zählt an dem Tag, an dem sie getan wurde, nicht an dem, an dem sie erfasst oder berechnet wurde. Was für einen späteren Tag geplant ist, zählt nicht mit; eine Zeile darunter sagt, wie viel es ist.
- **Nur fertige Arbeit lässt sich anhaken**, also Arbeit im Stand **Zu berechnen**. Eine Zeile, die sich nicht anhaken lässt, sagt warum.
- **Meilenstein** gibt es, solange der Betrieb Meilensteine nutzt. Ein Filter für einen Meilenstein oder eine Person, die es nicht mehr gibt, sagt das und lässt die Liste leer.
- **Wer was sieht.** **Drucken (PDF)** und **Exportieren (CSV)** brauchen das Recht **Buchhaltung und Daten exportieren**. **Kosten vor MwSt.** und die Arbeit von Lieferanten gibt es mit dem Recht **Lieferantenrechnungen erfassen**, auf der Seite, in der Datei und auf Papier. Sehen Sie sich die Spalten an, bevor Sie einem Kunden ein Blatt geben: Es zeigt Ihre Kosten, wenn Sie sie lesen dürfen.
- Die Adresse der Seite behält die Filter: Ein Link, den Sie teilen, öffnet dieselbe Liste für alle, die sie sehen dürfen.
- **Für Ihre eigene Zeit** hat die Seite **Zeit** dieselbe Auswahl der Tage. Sie sagt, wie viele Stunden der gezeigten Tage zählen; Zeit, die noch auf eine Antwort wartet, zählt nicht.
- **Über alle Projekte** zeigt die [Geschäftsanalyse](app:/bi) **Stunden auf Projekten** und **Marge der Projekte** für den gewählten Zeitraum; eine Zeile führt zu ihrem Projekt. Die Marge braucht die Rechte, Finanzen zu sehen und Lieferantenrechnungen zu erfassen. Eine Rechnung zählt dort ganz, auch ihre von Hand eingegebenen Zeilen; darum kann die Marge von der auf der Seite des Projekts abweichen.

**Siehe auch:** [Ein Kundenprojekt führen](help:user.invoicing.projects) · [Meilensteine und Festpreise](help:user.invoicing.project-milestones) · [Eigene Zeit erfassen](help:user.invoicing.project-time)

<!-- anchor: user.invoicing.open -->
### Eine Rechnung verfolgen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie öffnen eine Rechnung und sehen, wo sie steht, was geschah und das eine, was jetzt zu tun ist.

<p><img src="images/user-invoicing-open--history.en.jpg" width="280"></p>

*Was geschah*

<details>
<summary>Vollständiger Screenshot (Englisch)</summary>

<p><img src="images/user-invoicing-open.en.jpg" width="280"></p>

</details>

**Schritte**

1. Tippen Sie in der [Rechnungsstellung](app:/invoices) auf einen Kunden und dann auf die Rechnung (oder tippen Sie in der Liste nach **Rechnungen** darauf).
2. Lesen Sie oben, was vom Gesamtbetrag offen ist und wann es fällig ist, oder **Vollständig bezahlt**.
3. Lesen Sie **Was geschah**: die Ausstellung, ob und wann sie per E-Mail gesendet wurde, das Fälligkeitsdatum, jede Mahnung, eine vom Kunden gemeldete Zahlung, die Zahlung.
4. Nutzen Sie die Aktion unten: **Zahlung erhalten**, die Mahnung mit ihrer Stufe teilen, **Zahlung bestätigen**, **Zahlung zuordnen** oder **Zurückzahlen**.
5. Tippen Sie auf **Mehr** für das PDF (**PDF ansehen**, **PDF herunterladen**, **PDF teilen**), **Mahnungen anhalten**, **Eine Zahlung zuordnen** und die **Korrekturen**: **Mit einer Ersatzrechnung korrigieren**, **Diese Rechnung stornieren, irrtümlich ausgestellt**, **Den Rest abschreiben**.

**Eine Zahlung erfassen.** Der Kunde zahlt an der Theke, oder das Geld ist auf Ihrem Konto: Tippen Sie auf der Rechnung auf **Zahlung erhalten**. Der **Betrag** ist das, was noch offen ist, der **Tag** ist heute; ändern Sie beides, wenn es anders war, der Tag liegt aber nie nach heute. Die Zahlung zählt an diesem Tag, auch in der Umsatzsteuererklärung, solange der Monat offen und seine Erklärung nicht abgegeben ist; sonst zählt sie ab heute. Vor dem Tag der Rechnung zählt sie nie. Wählen Sie die **Zahlungsart**: **Bar**, **Karte**, **Überweisung**, **Scheck** oder eine andere; die auf der Rechnung vereinbarte oder die zuletzt benutzte ist schon gewählt. Bei Bedarf **Notiz hinzufügen**, dann auf **Speichern** tippen. Die Rechnung eines Auftrags wird genauso bezahlt, auf ihrer eigenen Seite.

**Ein Teil davon oder mehr als offen ist.** Vor dem Speichern sagt das Formular, wozu der Betrag führt: **Die Rechnung ist bezahlt**, wie viel offen bleibt oder wie viel als Guthaben des Kunden bleibt. Nach einem Teil bleibt **Zahlung erhalten** für den Rest auf der Seite. Ein Guthaben bezahlt eine andere Rechnung, sobald Sie es ihr zuordnen.

**Wenn die Zahlung wartet.** Ohne Validierungsregel für Zahlungen zählt eine Zahlung, die Sie für einen Kunden erfassen, sofort. Mit einer Regel kann sie warten: Die Seite sagt dann **Wartet auf die Bestätigung des Kunden** oder, wenn der Kunde keinen Zugang hat, **Wartet auf eine zweite Freigabe**. Die zweite Person findet sie unter **Wartet auf Ihre Bestätigung**, siehe [Eine Anfrage annehmen oder ablehnen](help:user.collaborate.accept). Eine Zahlung auf Ihre eigene Rechnung wartet auf jemand anderen, der auf der Rechnung auf **Zahlung bestätigen** oder **Nicht erhalten** tippt; sind Sie Inhaber und sagt die Regel **Die Inhaberschaft darf das Eigene freigeben** und verlangt nur eine Person, oder kann sonst niemand entscheiden, zählt sie sofort. Solange eine Zahlung wartet, lässt sich auf dieser Rechnung keine weitere erfassen.

**Gut zu wissen**

- **Per E-Mail** sendet die Rechnung an die Adresse in den Rechnungsdaten des Kunden. Steht dort keine, geht sie an die Adresse seines Kontos oder, bei einem Mitglied ohne Konto, an die im Profil, das Sie für es führen. **Erneut senden** sendet sie noch einmal, an die Adresse, die dann dort steht. Mahnungen gehen an dieselbe Adresse. Eine vom Anbieter angenommene E-Mail beweist nicht, dass sie gelesen wurde.
- Sagt die Seite, dass der Kunde keine Adresse hat oder dass eine Adresse nicht vollständig ist, öffnet **E-Mail-Adresse eintragen** die Stelle, an der sie steht. Ein Kunde mit einem Konto pflegt seine Adresse selbst.
- Von der Testseite geht die Rechnung an Sie, nicht an den Kunden, und die Seite sagt es vor dem Senden: siehe [Wofür ein Testspace da ist](help:user.advanced.test-space).
- Ist sie angehalten, geht keine Mahnung hinaus, bis Sie sie freigeben.
- Solange eine weitere Zahlung auf ihre Freigabe wartet, geht keine Mahnung hinaus, weder geteilt noch per E-Mail, und **Den Rest abschreiben** wird nicht angeboten. Die Seite sagt, warum. Lehnen Sie die Zahlung ab, ist beides wieder möglich.
- Ersetzen oder Stornieren wird angeboten, solange der Rechnung nichts zugeordnet ist, **Den Rest abschreiben**, sobald ein Teil bezahlt wurde. Eine Rechnung wird nie bearbeitet. Ist ihre Ware hinausgegangen, fragt das Stornieren, wo sie ist: siehe [Ware einer stornierten Rechnung](help:user.money.invoices.goods-cancelled).
- Ein Kunde, der eine Zahlung meldet, wartet auf Sie: Prüfen Sie Ihre Bank, dann **Zahlung bestätigen** oder **Nicht erhalten**. Diese Knöpfe hat nur, wer jetzt darüber entscheiden darf; alle anderen lesen **Wartet auf eine zweite Freigabe**.
- **Wenn eine genehmigte Zahlung ihre Rechnung nicht bezahlt.** Sie lesen sofort, welche Rechnung offen bleibt und warum: Von der Zahlung war nichts mehr übrig, sie ist in einer anderen Währung, oder die Rechnung war schon zugeordnet, storniert oder Teil einer anderen. Solange die Rechnung wartet, steht es auch unter [Was auf Sie wartet](app:/attention), auch bei einer Online-Zahlung, und auf ihrer Seite. Dort öffnet **Zahlung zuordnen** die Zahlungen des Kunden. Nur wer Rechnungen ausstellen darf, sieht es dort.
- **Angewandte Steuerregeln**, eingeklappt unter den Beträgen, nennt die datierten Steuerregeln, nach denen die Rechnung oder Gutschrift erstellt wurde: die Regel, den Tag, an dem ihre Fassung beginnt, und den Tag, zu dem sie gelesen wurde. Eine Gutschrift nennt die der Rechnung, die sie berichtigt. Bei einem älteren Dokument fehlt dieser Teil. Um die Zeilen zu drucken, setzen Sie das Feld `tax_rules` in Ihre Rechnungsvorlage; keine fertige Vorlage druckt sie.

**Siehe auch:** [Mahnungen teilen](help:user.invoicing.reminders) · [Eine eingegangene Zahlung zuordnen](help:user.invoicing.payments)

<!-- anchor: user.invoicing.reminders -->
### Mahnungen teilen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

In Ihrem Raum werden Mahnungen von Hand geteilt, und einige sind fällig.

<p><img src="images/user-invoicing-reminders--queue.en.jpg" width="280"></p>

*Zu teilende Mahnungen*

<details>
<summary>Vollständiger Screenshot (Englisch)</summary>

<p><img src="images/user-invoicing-reminders.en.jpg" width="280"></p>

</details>

**Schritte**

1. Suchen Sie in der [Rechnungsstellung](app:/invoices) unter **Zu tun** **Mahnungen von Hand teilen** und tippen Sie auf **Mahnungen teilen**.
2. Jede Zeile nennt den Kunden, den Betrag und den Verzug, mit ihrer Stufe (Mahnung 1, …). **Vorschau** zeigt das Schreiben.
3. Tippen Sie in einer Zeile auf **Teilen** und senden Sie das Schreiben auf dem Weg Ihrer Wahl; die Schaltfläche unter der Liste teilt die nächste.
4. Hat der Kunde eine E-Mail-Adresse, sendet **Per E-Mail senden** sie; eine Schaltfläche am Ende sendet jede Zeile mit Adresse per E-Mail.
5. Tippen Sie auf **Fertig**, wenn die Liste sagt, was geteilt wurde.

**Gut zu wissen**

- Eine Mahnung wird nur dann an ihrer Rechnung erfasst, wenn sie wirklich geteilt oder gesendet wurde. Ein geschlossenes Teilen erfasst nichts.
- Ist eingegangenes Geld noch nicht zugeordnet, bittet die Liste Sie, es zuerst zu prüfen (**Zuerst prüfen: Geld eingegangen und nicht zugeordnet**): Der Kunde hat vielleicht bezahlt.
- Gehen die Mahnungen von selbst hinaus, steht dieser Eintrag nicht in **Zu tun**; **Regeln** legt fest, wie sie funktionieren.
- **Zuordnen** öffnet die Zahlungen dieses Kunden als Seite über den Mahnungen; Zurück führt zu ihnen, wie Sie sie verlassen haben.

**Siehe auch:** [Mahnregeln](help:user.money.reminders.rules) · [Automatische Mahnungen](help:user.money.reminders.automatic)

<!-- anchor: user.invoicing.payments -->
### Eine eingegangene Zahlung zuordnen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Eine Zahlung steht schon auf dem Konto des Kunden, zum Beispiel aus dem Kontoauszug, und Sie sagen, welche Rechnungen sie bezahlt. Geld, das für eine Rechnung eingeht, erfassen Sie mit **Zahlung erhalten** auf der Rechnung: siehe [Eine Rechnung verfolgen](help:user.invoicing.open).

<p><img src="images/user-invoicing-payments--payment.en.jpg" width="280"></p>

*Zahlungen zuordnen*

<p><img src="images/user-invoicing-payments--assignment.en.jpg" width="280"></p>

*Rechnungen zuordnen*

<details>
<summary>Vollständiger Screenshot (Englisch)</summary>

<p><img src="images/user-invoicing-payments.en.jpg" width="280"></p>

</details>

**Schritte**

1. Suchen Sie in der [Rechnungsstellung](app:/invoices) unter **Zu tun** **Zahlungen zuordnen**, tippen Sie auf **Zahlungen zuordnen** und dann beim Kunden auf **Zuordnen**.
2. **Zahlungen zuordnen** zeigt jede eingegangene Zahlung mit den Rechnungen, die sie bezahlen kann; **Gleicher Betrag** kennzeichnet die passende.
3. Tippen Sie auf diese Rechnung, um sie zuzuordnen, oder auf **Rechnungen zuordnen**, um eine Zahlung auf mehrere zu verteilen.
4. Haken Sie in **Rechnungen zuordnen** die Rechnungen an und prüfen Sie die Beträge; die älteste wird zuerst bezahlt. Tippen Sie zur Bestätigung auf **Rechnungen zuordnen**.

**Gut zu wissen**

- Was von der Zahlung übrig bleibt, bleibt als Guthaben des Kunden, und das Blatt sagt, wie viel.
- Eine teilweise bezahlte Rechnung braucht eine Notiz.
- Eine Zuordnung kann auf eine zweite Freigabe warten, wenn eine Regel es verlangt. Bis dahin steht ein Guthaben, das sie aus einer Überzahlung behalten hat, im Saldo des Kunden, bezahlt aber nichts. Wird die Zahlung abgelehnt, fällt dieses Guthaben weg und die Rechnung ist wieder offen.
- Nach der Freigabe weist eine Person dieses Guthaben einer Rechnung zu; keine Monatsrechnung zieht es von selbst ab. Eine Zahlung, deren Guthaben schon eine Rechnung bezahlt, lässt sich erst ablehnen, wenn das rückgängig gemacht ist.
- Hat sich inzwischen etwas geändert, wird nichts erfasst: Die Seite liest die Zahlung neu und sagt, warum.
- **Zahlungen zuordnen** ist eine Seite mit eigener Adresse: Zurück führt dorthin, woher Sie kamen. Nach der letzten Zahlung bleibt sie offen und sagt, dass nichts mehr zuzuordnen ist.

**Siehe auch:** [Eine Rechnung verfolgen](help:user.invoicing.open) · [Die Seite eines Kunden und sein Kontoauszug](help:user.invoicing.customer)

<!-- anchor: user.invoicing.refunds -->
### Eine Gutschrift auszahlen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Der Betrieb schuldet einem Kunden Geld aus einer Gutschrift, und Sie erfassen, dass es ausgezahlt wurde.

<p><img src="images/user-invoicing-refunds--refund.en.jpg" width="280"></p>

*Der Betrieb schuldet diese Erstattung*

<details>
<summary>Vollständiger Screenshot (Englisch)</summary>

<p><img src="images/user-invoicing-refunds.en.jpg" width="280"></p>

</details>

**Schritte**

1. Suchen Sie in der [Rechnungsstellung](app:/invoices) unter **Zu tun** **Erstattungen auszahlen** und tippen Sie auf **Erstattungen auszahlen**.
2. Tippen Sie auf den Kunden und dann auf die Gutschrift: Dort steht **Erstattung offen** und **Der Betrieb schuldet diese Erstattung**.
3. Tippen Sie auf **Zurückzahlen**, prüfen Sie Betrag, Tag und Art, und tippen Sie dann auf **Zurückzahlen**. [Eine Gutschrift zurückzahlen](help:user.money.invoices.pay-back) erklärt das Formular.

**Gut zu wissen**

- Eine Gutschrift zählt nie zu **Offen an Sie**.
- Ist alles zurückgezahlt, steht bei der Gutschrift **Erstattet**, und sie verlässt **Zu tun**.

**Siehe auch:** [Den Monat abrechnen](help:user.invoicing.month)

<!-- anchor: user.invoicing.customer -->
### Die Seite eines Kunden und sein Kontoauszug

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten alles zu einem Kunden: was er schuldet, seine Rechnungen und einen Kontoauszug zum Versenden.

<p><img src="images/user-invoicing-customer--balance.en.jpg" width="280"></p>

*Schuldet*

<p><img src="images/user-invoicing-customer--story.en.jpg" width="280"></p>

*Verlauf*

<details>
<summary>Vollständiger Screenshot (Englisch)</summary>

<p><img src="images/user-invoicing-customer.en.jpg" width="280"></p>

</details>

**Schritte**

1. Tippen Sie in der [Rechnungsstellung](app:/invoices) auf den Kunden.
2. Lesen Sie, was er **Schuldet**, oder **Nichts offen**, und ein Guthaben: Zahlungen, die noch keine Rechnung genommen hat. Was er von einer stornierten Rechnung behält, steht dort als **Geliefert, nicht berechnet**: siehe [Ware einer stornierten Rechnung](help:user.money.invoices.goods-cancelled).
3. Lesen Sie die **Rechnungen** und den **Verlauf**: Ausstellungen, Zahlungen, geteilte Mahnungen, gemeldete Zahlungen.
4. Tippen Sie auf **Kontoübersicht** für die offenen Posten zum heutigen Tag oder auf **Kontoauszug für einen Zeitraum** für die Bewegungen zwischen zwei Daten mit Anfangs- und Endsaldo.

**Gut zu wissen**

- Ein Kontoauszug ist in einer Währung; gibt es mehrere, wählen Sie eine.
- Ist nichts offen, gibt es keine Kontoübersicht zum heutigen Tag zu drucken.
- In einem Kontoauszug für einen Zeitraum werden Salden vor dem ersten erfassten Tag aus den heutigen Daten rekonstruiert, und der Auszug sagt es.
- Eine Zahlung steht an dem Tag, an dem das Geld eingegangen ist. Der Auszug eines früheren Tages kann deshalb, neu gedruckt, eine Zahlung zeigen, die Sie seither erfasst haben.

**Siehe auch:** [Eine eingegangene Zahlung zuordnen](help:user.invoicing.payments)

<!-- anchor: user.invoicing.wizard -->
### Der Monatsabschluss-Assistent

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Ein geführter Weg für die Geldroutine: ausstellen, senden, mahnen, Zahlungen erfassen, zuordnen und abschließen.

<p><img src="images/user-invoicing-wizard.de.jpg" width="280"></p>

**Schritte**

1. Tippen Sie in der [Rechnungsstellung](app:/invoices) auf **Mehr** und **Monatsabschluss-Assistent** (oder öffnen Sie den [Assistenten zur Rechnungsstellung](app:/invoicing/wizard)).
2. Wählen Sie den Lauf: **Monatsanfang** (Abos, die Mitglieder im Voraus für den kommenden Monat zahlen) oder **Monatsende** (Nutzung, Verbrauch und Zusatzkosten des gerade beendeten Monats). Das Datum schlägt einen vor.
3. Folgen Sie den Schritten: **Prüfen**, **Ausstellen**, **Senden**, **Mahnen**, **Zahlungen**, **Zuordnen**, **Abschließen**, **Zusammenfassung**.
4. Tippen Sie bei jedem Schritt auf **Weiter** und am Ende auf **Fertig**.

**Gut zu wissen**

- Sie können ein Mitglied abwählen, um es aus einem Stapel auszunehmen; bereits erledigte Mitglieder erscheinen als erledigt.
- Die **Zusammenfassung** listet auf, was der Lauf getan hat und was noch offen ist und wer am Zug ist.
- Ein Schritt, in dem nichts zu tun ist, sagt das.

**Siehe auch:** [Der Bildschirm Rechnungsstellung](help:user.invoicing.hub) · [Rechnungen zusammenfassen](help:user.invoicing.settlement)

<!-- anchor: user.invoicing.settlement -->
### Rechnungen zu einer zusammenfassen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Ein Mitglied hat mehrere offene Rechnungen und soll nur eine bezahlen.

<p><img src="images/user-invoicing-settlement.de.jpg" width="280"></p>

**Schritte**

1. Tippen Sie in der [Rechnungsstellung](app:/invoices) auf **Mehr** und auf **Rechnungen zu einer zusammenfassen**.
2. Wählen Sie mindestens zwei offene Rechnungen desselben Mitglieds.
3. Bestätigen Sie. Sie werden gefragt, ob die zusammengefassten Rechnungen angehängt werden sollen.

**Gut zu wissen**

- Die neue Rechnung ist, was geschuldet und angemahnt wird. Die Originale bleiben dahinter lesbar.
- Zeilen und Umsatzsteuer werden übernommen; die Umsatzsteuererklärung zählt die Originale nur einmal.
- Ein Auftrag, dessen Rechnung zusammengefasst ist, zeigt die Zahlung der neuen Rechnung und führt zu ihr. Eine Zahlung wird auf der neuen Rechnung erfasst, nicht auf den Originalen, und an ein Original wird niemand erinnert. Unter **Meine Unternehmen** zählt die neue Rechnung zu den unbezahlten und überfälligen, die Originale nicht mehr.
- Auch das, wofür eine Rechnung geschrieben wurde, folgt der neuen Rechnung: Ist diese ganz bezahlt, gilt ein Pass, ist ein Termin bestätigt, der auf seine Anzahlung wartete, und ein Platz im Kurs gebucht. Eine Teilzahlung ändert noch nichts.

**Siehe auch:** [Offene Rechnungen](help:user.invoicing.open)

<!-- anchor: user.invoicing.shared-expense -->
### Eine gemeinsame Ausgabe verteilen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Ein Kostenpunkt, den die Gemeinschaft teilt, wird auf die Mitglieder aufgeteilt.

<p><img src="images/user-invoicing-shared-expense.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie [Meine Finanzen](app:/money) und tippen Sie neben **Einkäufe** auf **Ausgabe verteilen**.
2. Beschreiben Sie **Die Ausgabe** und wählen Sie dann **Verteilen nach**: **Gleich**, **Abo**, **Nutzung** oder **Eigener Schlüssel**.
3. Prüfen Sie die **Anteile**, wählen Sie jemanden ab, um ihn **Ausnehmen**, und tippen Sie auf **Anteile buchen**.

**Gut zu wissen**

- Sobald sie gebucht sind (nach der Freigabe, falls eine Regel sie verlangt), landen die Anteile als Zeilen auf der nächsten Nutzungsrechnung jedes Mitglieds.
- **Umkehrung — als Gutschriften zurückgeben** gibt das Geld zurück.
- **Diese Regel merken** schlägt die angepasste Regel im nächsten Monat erneut vor.

**Siehe auch:** [Der Monatsabschluss-Assistent](help:user.invoicing.wizard)

<!-- anchor: user.money.reminders.rules -->
### Mahnregeln

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie entscheiden, wann und wie oft eine überfällige Rechnung angemahnt wird.

<p><img src="images/user-money-reminders-rules.de.jpg" width="280"></p>

**Schritte**

1. Tippen Sie in der [Rechnungsstellung](app:/invoices) auf **Mehr** und auf **Mahnregeln**.
2. Legen Sie die **Anzahl der Mahnstufen**, die **Tage zum Bezahlen vor der ersten Erinnerung** und die **Tage zwischen den Mahnungen** fest.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Mahnungen drucken die Zahlungsangaben, die Sie eingerichtet haben.
- Eine Mahnung wird zur Rechnung vermerkt und erscheint als Badge *Erinnert*.

**Siehe auch:** [Automatische Mahnungen](help:user.money.reminders.automatic) · [Zahlungsbedingungen](help:user.money.legal.payment-terms)

<!-- anchor: user.money.reminders.automatic -->
### Automatische Mahnungen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten, dass Mahnungen von selbst hinausgehen.

<p><img src="images/user-money-reminders-automatic.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie die **Mahnregeln** über **Mehr** in der Rechnungsstellung.
2. Schalten Sie **Automatische Mahnungen** ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Einmal am Tag erhalten Rechnungen, die ihre festgehaltene Zahlungsfrist überschritten haben, ihre nächste Stufe, über den noch offenen Betrag.
- Nie, solange eine Zahlung aussteht oder die Rechnung angehalten ist. Rechnungen ohne festgehaltene Frist bleiben Ihnen überlassen.
- Aus: Sie senden jede Mahnung selbst.
- Wann es läuft: jeden Morgen auf dem Server, sofern die Installation Aufgaben plant, sonst, wenn ein Administrator die Finanzen öffnet. Der Betreiber Ihres Servers weiß, was zutrifft.
- Eine vom Server angenommene Push-Anfrage beweist keinen Empfang auf einem Gerät. Wenn der Push-Dienst die Geräteauslieferung nicht offenlegt, bleibt das Ergebnis unbekannt; die Erinnerung bleibt erfasst und der geschuldete Betrag unverändert.

**Siehe auch:** [Mahnregeln](help:user.money.reminders.rules)

<!-- anchor: user.invoicing.register -->
### Das Rechnungsregister

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Alle Rechnungen in einer sortierbaren Liste.

<p><img src="images/user-invoicing-register.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie das [Rechnungsregister](app:/invoice-register).
2. Wählen Sie das **Jahr** oder **Alle Jahre**.
3. Sortieren Sie nach **Nummer**, **Datum**, **Bezeichnung** oder **Betrag**; die Summe steht unten.

**Gut zu wissen**

- Mitglieder sehen ihre eigenen; wer Rechnungen ausstellt, sieht die des Workspace.
- Der Buchhaltungsexport beginnt hier.

**Siehe auch:** [Buchhaltungsexporte](help:user.invoicing.accounting-export)

<!-- anchor: user.money.accounting-journals -->
### Ihre Buchungsjournale

**Zielgruppe:** Inhaber

Die Software Ihrer Steuerberatung kennt Ihre Journale unter eigenen Codes, und jeder Export soll sie verwenden.

<!-- image: user-money-accounting-journals -->

**Schritte**

1. Öffnen Sie [Buchhaltung & MwSt](app:/money/accounting) und tippen Sie auf **Buchungsjournale**.
2. Geben Sie für **Verkauf**, **Bank**, **Einkauf** und **Sonstige Buchungen** den **Code** und die **Bezeichnung** ein, die Ihre Steuerberatung verwendet.
3. Tippen Sie auf **Speichern**. **Standardcodes verwenden** stellt die Standardcodes des Landes wieder her.

**Gut zu wissen**

- Jeder Buchhaltungsexport der App verwendet sie: der FEC, das allgemeine Journal, die SAF-T-Hauptbücher und die gedruckten Bücher.
- Ein Code hat keinen Zeilenumbruch, keinen Tabulator und kein |, und zwei Journale teilen nie einen Code; das Formular sagt, welches Feld zu korrigieren ist.
- Ein geänderter Code ändert auch die Buchungsnummern eines erneut exportierten Zeitraums.
- Übermittlungen an Pennylane und Business Central verwenden diese Codes ebenfalls; das Journal muss dort unter demselben Code bestehen.

**Siehe auch:** [Buchhaltungsexporte](help:user.invoicing.accounting-export)

<!-- anchor: user.invoicing.accounting-export -->
### Buchhaltungsexporte

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie übergeben Ihrer Buchhaltung die Rechnungen und Zahlungen des Jahres.

Die Dateien aus den Büchern enthalten die abgeschlossenen Tage der Kasse. Die Liste für Ihr Steuerbüro (CSV) hat eine Zeile für jeden abgeschlossenen Tag und Steuersatz und eine für jede Korrektur; eine an der Kasse bezahlte Rechnung steht darin einmal, als Rechnung. Die übrigen Dateien aus Rechnungen enthalten keinen Verkauf an der Kasse: Bevor Sie eine Datei wählen, sagt die App, wie viele fehlen und wie hoch ihre Summe ist. Ein Tag, den Sie nicht abgeschlossen haben, steht noch nicht in den Büchern und nicht in der Liste; der Ordner für Ihr Steuerbüro sagt es. Auch wenn Sie nur an der Kasse verkaufen, erhalten Sie Ihre Dateien: Sie gelten für das neueste Jahr mit einer Rechnung oder einem Verkauf an der Kasse.

<p><img src="images/user-invoicing-accounting-export.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie das [Rechnungsregister](app:/invoice-register) und tippen Sie auf **Buchhaltungsexport**.
2. Wählen Sie im **Buchhaltungs-Export** ein Format, etwa **FEC (Frankreich, im Prüfungsfall verlangt)**, **SAF-T (XML, international)**, **Buchhaltungs-CSV**, **Prüfpfad** oder **Jahresarchiv (zip)**. Die Liste hängt von Ihrem Land ab; einige Länder fügen eigene hinzu, etwa **DATEV (Buchungsstapel)**.
3. Lesen Sie unter **Vor dem Speichern** die Prüfung und tippen Sie dann auf **Datei und Bericht speichern**. Wenn Sie in DesKilo Bücher führen, zeigt die Buchhaltungs-CSV zuerst, [ob das Jahr aufgeht](help:user.money.accounting.period-check).

**Gut zu wissen**

- Bei der Buchhaltungs-CSV gehen Abweichungen erst hinaus, wenn Sie angekreuzt haben, dass Sie sie gesehen haben. Haben sich die Bücher seit der Prüfung geändert, führen Sie sie erneut aus. Ihr Ergebnis liegt als `period-check.json` im Ordner.
- Jedes Format sagt, was es beansprucht. „Zum Import und zur Prüfung durch Ihre Buchhaltung – keine Einreichung“ ist keine Steuererklärung.
- DesKilo führt kein doppeltes Hauptbuch: Die Dateien werden aus Rechnungen und Zahlungen neu aufgebaut, und Ihre Buchhaltung vervollständigt sie.
- Eine Datei ist gesperrt, bis Probleme in der Quelle behoben sind. Die Meldung nennt, was fehlt, und ihre Schaltfläche öffnet die Seite, auf der Sie es eingeben. Gibt es keine Schaltfläche, sagt die Meldung, warum, zum Beispiel, dass die Seite für Sie geschlossen ist.
- Bei einigen Formaten steht der Hinweis, dass DesKilo in Ihrem Land keine zertifizierte Software ist.
- Die Dokumente im Jahresarchiv werden mit Ihrer eigenen Rechnungsvorlage gedruckt. Lässt sich die Vorlage nicht lesen, wird kein Archiv gespeichert, und **Erneut versuchen** beginnt noch einmal.
- **E-Reporting Frankreich (B2C, International, Zahlungen)** entsteht für einen Monat. Gibt es mehrere, wählen Sie ihn unter **Monat des Berichts**: Dort stehen die Monate mit einem Verkauf oder einer Zahlung, die zu melden sind, und der letzte ist schon gewählt. DesKilo schreibt die Datei und sendet nichts.
  - Waren stehen im Monat ihrer Lieferung und Dienstleistungen im Monat ihrer Rechnung, auch wenn eine Rechnung beides enthält. Geld für Dienstleistungen steht in dem Monat, in dem es einging; auch ein Monat mit nur einer Zahlung hat also einen Bericht.
  - Ging Geld für eine Rechnung mit Waren und Dienstleistungen ein, gibt es für den Monat dieses Geldes noch keinen Bericht: Die Meldung nennt die Rechnung.
  - Die Anzahlung einer Privatperson steht bei den Zahlungen des Monats, in dem sie einging, und der spätere Verkauf nennt nur noch den Rest. Die Anzahlung eines Unternehmens im Ausland steht bei den Verkäufen, am Tag ihrer Rechnung.
  - Haben Sie **Nach vereinbarten Entgelten (Soll)** gewählt, führt der Bericht kein Geld für Dienstleistungen auf, und eine Anzahlung zählt am Tag ihrer Rechnung.
  - Der Bericht eines früheren Monats zeigt, neu erstellt, jetzt auch Dienstleistungen, die vorher fehlten. Vergleichen Sie ihn mit der Datei, die Sie weitergegeben haben.

**Siehe auch:** [Steuerkonto](help:user.money.vat.account) · [Das Rechnungsregister](help:user.invoicing.register)

<!-- anchor: user.money.accounting.period-check -->
### Geht der Zeitraum auf?

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Bevor Zahlen an Ihre Buchhaltung gehen, sehen Sie, ob ein Zeitraum aufgeht: was Kunden am Anfang schuldeten, was sich bewegt hat und was sie am Ende schulden.

Was Sie an der Kasse verkaufen, wird hier noch nicht mitgeprüft. Neben dem Ergebnis steht, auch wenn alles aufgeht, wie viele Verkäufe fehlen und wie hoch ihre Summe ist; die Zahlen für die Bücher stehen im Tagesbericht.

**Schritte**

1. Öffnen Sie [Buchhaltung & MwSt](app:/money/accounting) und gehen Sie zu **Geht der Zeitraum auf?**.
2. Tippen Sie auf die Daten, um einen anderen Zeitraum zu wählen, dann auf **Diesen Zeitraum prüfen**. Ein großer Betrieb wartet einige Sekunden.
3. Lesen Sie die erste Zeile, dann die Tabelle jeder Währung, dann die Abweichungen. Tippen Sie auf eine Zeile, um ihren Beleg zu öffnen.

**Gut zu wissen**

- Fünf Teile werden geprüft: **Kundensalden**, **Buchungen**, **Zahlungen über Anbieter**, **Laufende Prüfungen** und **An die Buchhaltung gesendet**. Der Zeitraum geht nur auf, wenn alle fünf aufgehen.
- **Nicht geprüft** heißt, dass ein Teil nicht gelesen werden konnte. Es heißt nie, dass der Teil stimmt. Führen Sie die Prüfung erneut aus oder wählen Sie einen kürzeren Zeitraum.
- **Bekannt und richtig** zeigt, was ungewöhnlich aussieht und stimmt, etwa eine Steuer, die zu einem anderen Monat gehört.
- **Zu klären** zeigt, was jemand wählen oder erfragen muss, etwa einen Zahlungsanbieter, für dessen Gebühren noch nichts gewählt ist. Es zählt nicht als Abweichung.
- **Nicht festgehalten** neben **An die Buchhaltung gesendet** heißt, dass Buchungszeiträume und Buchhaltungssysteme ausgeschaltet sind. Das ist eine Einstellung, kein Fehler.
- Die Prüfung nennt auch eine Rechnung, wenn in einem abgeschlossenen Zeitraum ein anderer Zahlungseingang steht, als die Zahlungen dieser Tage ergeben. Sie entscheiden: Öffnen Sie den Zeitraum mit einem Grund wieder und exportieren Sie ihn erneut, oder lassen Sie die Abweichung von Ihrer Buchhaltung in einem offenen Zeitraum buchen. Zu viel im abgeschlossenen Zeitraum: Kunden im Soll, Bank im Haben. Zu wenig: umgekehrt.
- Eine Zahlung zählt an dem Tag, an dem das Geld eingegangen ist, auch wenn Sie sie später erfassen oder genehmigen, solange dieser Monat offen und seine Umsatzsteuererklärung nicht abgegeben ist. Sonst wird sie am Tag der Erfassung oder Genehmigung gebucht, und ihr Text in den Büchern nennt den Tag, an dem das Geld eingegangen ist.
- Ein Inhaber schließt eine Periode unter **Buchungsperioden** mit **Periode abschließen** ab, sobald ihr letzter Tag in Ihrem Betrieb vorbei ist: einen Monat also ab dem ersten Tag des nächsten. Der erste Tag öffnet nach der letzten abgeschlossenen Periode, und gestern ist der letzte wählbare Tag.
- Die Prüfung zeigt nur. Sie berichtigt nichts und bucht nichts.
- Bei mehreren Standorten betreffen die Buchungen und die Exporte nur den gewählten Standort. Die übrigen Teile betreffen den ganzen Betrieb.

**Siehe auch:** [Buchhaltungsexporte](help:user.invoicing.accounting-export) · [Übertragungen](help:user.invoicing.transfers)

<!-- anchor: user.invoicing.transfers -->
### Übertragungen: die digitale Verbindung zu Ihrem Buchhaltungssystem

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie führen Ihre Umsatzsteueraufzeichnungen in einem anderen Buchhaltungssystem und müssen zeigen, wie die Zahlen dorthin gelangt sind, zum Beispiel für das britische Making Tax Digital.

**Schritte**

1. Öffnen Sie [Buchhaltung & MwSt](app:/money/accounting) und tippen Sie auf **Buchhaltungssysteme**.
2. Lesen Sie **Übertragungen**: jede ausgegebene Datei und jedes an eine Verbindung gelieferte Dokument der Periode, jeweils mit dem SHA-256 des Übertragenen.
3. Geben Sie die **Buchhaltungs-CSV** an Ihre Steuerberatung. Ihr `report.json` zitiert die Übertragungsliste des Jahres.

**Gut zu wissen**

- Eine digitale Verbindung ist eine in **Übertragungen** erfasste Datei oder Lieferung über eine Verbindung. Zahlen von Hand in das andere System abzutippen, ist keine digitale Verbindung.
- Der SHA-256 belegt, dass die Datei, die das andere System erhielt, die von DesKilo ausgegebene ist.
- Eine leere Liste sagt: „In diesem Zeitraum wurde nichts übergeben oder übermittelt.“

**Siehe auch:** [Buchhaltungsexporte](help:user.invoicing.accounting-export) · [Wo die Aufzeichnungen aufbewahrt werden](help:user.invoicing.records-location)

<!-- anchor: user.invoicing.accounting-maps -->
### Ihre Einträge dem Buchhaltungssystem zuordnen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie liefern Belege an Pennylane oder Business Central, und das andere System muss wissen, welches seiner Konten, Steuercodes und Kunden für welchen Ihrer Einträge steht.

**Schritte**

1. Öffnen Sie [Buchhaltung & USt](app:/money/accounting), tippen Sie auf **Buchhaltungssysteme** und dann bei der Verbindung auf die Zuordnungen.
2. Tippen Sie auf **Zuordnung hinzufügen** und wählen Sie **Was zugeordnet wird**: ein Konto, einen Steuerschlüssel, einen Kunden oder einen Artikel.
3. Wählen Sie den Eintrag aus Ihren eigenen Büchern: die **Rolle in den Büchern** Ihres Kontenplans, den **Steuersatz** oder das **Mitglied, den Standort oder Lieferanten**.
4. Geben Sie den **Code im System** (oder dessen Kennung) an, den das andere System verwendet, und speichern Sie.

**Gut zu wissen**

- Einen Schlüssel tippen Sie nie. Die App leitet ihn aus dem gewählten Eintrag ab: Ein umbenannter Eintrag behält seine Zuordnung.
- Ein Steuersatz behält seine Zuordnung, wenn sich sein Prozentsatz ändert; ein Beleg wird mit dem Code des Satzes geliefert, der an seinem Datum galt.
- Eine Rolle wird nur angeboten, wenn Ihr Kontenplan ein Konto dafür hat.
- Eine Zuordnung, deren Eintrag stillgelegt, gelöscht oder nie gefunden wurde, steht mit **Stillgelegt — neu zuordnen**, **Nicht mehr vorhanden — neu zuordnen** oder **Mit keinem Eintrag verknüpft — wählen Sie einen** in der Liste. Sie wird bei Lieferungen weiter gelesen; öffnen Sie sie und wählen Sie einen Eintrag, um sie neu zuzuordnen.

**Siehe auch:** [Übertragungen: die digitale Verbindung zu Ihrem Buchhaltungssystem](help:user.invoicing.transfers)

<!-- anchor: user.invoicing.chart-of-accounts -->
### Die Buchhaltung

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie führen die Bücher in DesKilo, oder Ihr Steuerberater führt sie, und Sie möchten die Dateien des Jahres mit jedem Beleg darin.

**Schritte**

1. Öffnen Sie [Buchhaltung](app:/money/accounting/chart) unter **Kasse und Buchhaltung** oder über die Karte auf der Seite **Stammdaten**. Die Seite zeigt vier Schritte mit ihrem Stand und öffnet beim ersten offenen. Bei mehreren Standorten wählen Sie den Standort in der Leiste.
2. Beantworten Sie **Wer führt Ihre Bücher?**: **Ich selbst, hier** oder **Mein Steuerberater**. Aussteller, Währung und Jahresbeginn sind ausgefüllt; **Ändern** zeigt sie. **Ich selbst, hier** legt auch die vorgeschlagenen Konten an.
3. Unter **Konten** legen Sie ein Konto an oder tippen eines an, um es zu bearbeiten. Unter **Buchungsarten** tippen Sie neben einer Art auf **Ändern**, wählen das Konto und den Tag, ab dem es gilt, und speichern.
4. Unter **Journale und Export** tippen Sie auf eine Datei. Kann eine Datei nicht erstellt werden, steht der Grund daneben, mit einer Schaltfläche zum passenden Schritt.

**Gut zu wissen**

- Die Konten gelten ab dem Beginn des Jahres mit Ihrem ersten Beleg. Beginnen Ihre später, zählt die Seite die ausgelassenen Belege und bietet an, die Konten ab diesem Tag anzuwenden. Eine abgeschlossene Periode wird nie geändert.
- Waren und Leistungen können eigene Konten haben. Sobald **Warenverkauf** und **Wareneinkauf zum Weiterverkauf** ein Konto haben, gehen Rechnungszeilen mit Waren und Einkäufe mit dem Zweck **Handelsware zum Weiterverkauf** dorthin; ohne Konto bleiben sie bei Erlösen und Vorräten.
- Es wird kein Journal geschrieben, solange die Bücher keinen Beleg des Jahres enthalten: Die Seite sagt, wie viele fehlen.
- Sobald eine Buchungsart ein Konto benutzt, bleiben Nummer, Typ und Buchungen unverändert. Ein Konto ohne Buchungsart lässt sich entfernen.
- Eine Änderung gilt ab ihrem Tag und schreibt nichts Früheres um.

<!-- anchor: user.money.accounting.provider-fees -->
### Gebühren der Zahlungsanbieter

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Ein Zahlungsanbieter behält von jeder Zahlung eine Gebühr ein. Sie geben einmal je Anbieter an, wie diese Gebühr besteuert wird, und die Bücher folgen.

**Schritte**

1. Öffnen Sie [Buchhaltung](app:/money/accounting/chart) und wählen Sie **Gebühren der Zahlungsanbieter**. Ein Anbieter ohne Wahl zeigt **Offen**.
2. Tippen Sie auf den Anbieter und wählen Sie eine der drei Arten. Welche gilt, steht im Vertrag oder auf der Rechnung des Anbieters.
3. Prüfen Sie den Tag unter **Gilt ab** und speichern Sie. Die App schlägt den ersten Tag mit offenen Büchern vor.

**Gut zu wissen**

- **Leistung aus dem Ausland, Umsatzsteuer schulden wir**: Die Umsatzsteuer kommt zur Gebühr hinzu, wird geschuldet und abgezogen.
- **Mit Umsatzsteuer auf der Rechnung des Anbieters**: Die Umsatzsteuer ist in der Gebühr enthalten. Aufwand ist die Gebühr ohne die Umsatzsteuer.
- **Ohne Umsatzsteuer**: Die ganze Gebühr ist Aufwand.
- Ein Geschäft, das keine Umsatzsteuer berechnet, bucht jede Gebühr ohne Umsatzsteuer als Aufwand, gleich was gewählt ist. Beginnt oder endet die Umsatzsteuerpflicht, folgt jede Gebühr dem Stand ihres eigenen Tages.
- Bis Sie wählen, gilt die Gebühr als Leistung aus dem Ausland, und die Prüfung eines Zeitraums nennt den Anbieter.
- Eine spätere Wahl lässt die früheren Tage, wie sie sind. Ein Tag in oder vor einem abgeschlossenen Zeitraum wird abgelehnt. Monate, die abgeschlossen oder exportiert waren, bevor es diese Wahl gab, behalten ihre Zahlen.
- Gebühren in einer anderen Währung als der Ihrer Bücher werden nicht gebucht. Die Prüfung eines Zeitraums nennt den Anbieter und den Betrag.

**Siehe auch:** [Geht der Zeitraum auf?](help:user.money.accounting.period-check) · [Die Buchhaltung](help:user.invoicing.chart-of-accounts)

<!-- anchor: user.invoicing.records-location -->
### Wo die Aufzeichnungen aufbewahrt werden

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in · Betreiber:in

Manche Länder schreiben vor, wo ein Unternehmen seine Bücher aufbewahrt, und Sie möchten wissen, was die App zu Ihren angibt.

**Schritte**

1. Öffnen Sie [Buchhaltung](app:/money/accounting/chart) und wählen Sie **Wer die Bücher führt**.
2. Lesen Sie **Wo die Aufzeichnungen aufbewahrt werden**, neben den Aufbewahrungsfristen.
3. Für ein kanadisches Unternehmen, dessen Aufzeichnungen außerhalb Kanadas liegen, tragen Sie **CRA-Genehmigung zur Aufbewahrung außerhalb Kanadas** in den Einstellungen des Raums unter **Aufbewahrungsort der Aufzeichnungen** ein.

**Gut zu wissen**

- Der oder die Betreiber:in der Installation gibt **Land, in dem diese Installation ihre Daten aufbewahrt** an, wie es der Hosting-Vertrag nennt. Die App errät es nie. Ist es nicht angegeben, sagt die Kachel das und nennt keinen Ort.
- Kanada verlangt die Bücher in Kanada, außer die CRA genehmigt einen anderen Ort; Deutschland verlangt elektronische Bücher in der EU. Die Kachel warnt, wenn das angegebene Land nicht passt.
- Ein britisches, irisches, kanadisches oder US-Archiv enthält seine Tabellen mit einer `tables/README.txt`, die jede Tabelle und Spalte auf Englisch beschreibt und sagt, wo die Aufzeichnungen aufbewahrt werden.

**Die Kasse in den Büchern**

- Ein Tag an der Kasse steht in den Büchern, sobald es seinen Tagesbericht gibt: eine Buchung mit dem Bargeld, den Kartenzahlungen, den Verkäufen, ihrer Steuer und einer Differenz beim Zählen. Eine Kasse ohne Sitzungen hat keinen Tagesbericht: Ihre Verkäufe werden gebucht, wenn der Tag vorbei ist. **Ein Tag, der nicht abgeschlossen ist, steht nicht in den Büchern**; **Geht der Zeitraum auf?** nennt ihn mit seiner Kasse.
- Ein Verkauf wird an seinem eigenen Tag gebucht, auch wenn die Sitzung nach Mitternacht geschlossen wird. Eine Korrektur und Geld, das anders als bar aus der Kasse zurückgegeben wird, sind eigene Buchungen an dem Tag, an dem sie geschehen sind.
- **Die Konten.** Die Kasse braucht bis zu drei, und nur wenn eine Buchung sie verwendet: **Kasse**, **Kartenzahlungen unterwegs** und **Kassendifferenzen**. Der vorgeschlagene Kontenplan trägt die Nummern ein, über die sich die Quellen Ihres Landes einig sind. Selbst wählen Sie das Konto in Italien und Kanada für alle drei, in Spanien und den Niederlanden für die Kartenzahlungen, in Belgien für die Kassendifferenzen, in Luxemburg und Portugal für Kartenzahlungen und Kassendifferenzen. Ein Export, der ein nicht gewähltes Konto braucht, nennt es.
- **Kartenzahlungen** bleiben auf ihrem Konto, bis die Auszahlung des Anbieters gebucht ist.
- **Eine an der Kasse bezahlte Rechnung** wird auf die Kasse oder die Kartenzahlungen gebucht, nicht auf die Bank. Die Ausnahme ist DATEV ohne Buch in der App: Dort wird eine solche Rechnung auf die Bank gebucht.
- **Bargeld, das eingelegt oder entnommen wird,** geht auf das Konto seines Bargeldgrunds. Legen Sie es unter **Stammdaten** › **Bargeldgründe** im Feld **Konto in den Büchern** fest, mit dem Tag, ab dem es gilt. Jedes Konto außer einem Erlöskonto ist möglich, eine Privatentnahme kann also auf das Eigenkapital gehen. Ohne Konto wartet das Geld auf dem Konto für Geld unterwegs; eine Ausgabe ohne Konto wird als Aufwand gebucht.
- **Geld unterwegs** enthält auch das zur Bank gebrachte Geld, einen mit Beleg aus der Kasse bezahlten Einkauf und das Bargeld eines abgelehnten Verkaufs. Beides verlässt es, sobald es zugeordnet ist: das zur Bank gebrachte Geld mit seiner Bewegung unter **Bank**, die Rechnung mit ihrer Zahlung unter **Aus der Kasse bezahlte Rechnungen**. Eine Kasse eines Standorts, der eigene Rechnungen ausstellt, bucht ihre Einzahlungen und ihre Schublade in den Büchern dieses Standorts, während die Rechnungen der Lieferanten in den Hauptbüchern stehen: Beide Summen bleiben dann als Geld unterwegs stehen, je eine in jedem Buch. **Geht der Zeitraum auf?** nennt mit Grund und Summe, was dort übrig ist.
- **In den Dateien.** Sage 50 erhält den Tag als Journalzeilen ohne Steuerschlüssel; die Umsatzsteuererklärung von Sage enthält die Steuer der Kasse deshalb nicht. SAF-T für Luxemburg lehnt einen Zeitraum mit Kartenzahlungen oder einer Kassendifferenz an der Kasse ab und sagt, welches Konto in der amtlichen Liste keinen Platz hat.
- **Über eine Verbindung** wird eine Zahlung ganz oder gar nicht gesendet. Eine Rechnung, die teils bar und teils mit Karte bezahlt wurde, wird nicht gesendet: Die App sagt, dass Sie sie von Hand eintragen. Solange der Betreiber den Serverteil der Verbindung nicht aktualisiert hat, warten die Buchungen der Kasse und die Zahlungen an der Kasse oder über einen Zahlungsdienst: **Übertragungen** sagt es bei jeder davon, und danach übertragen Sie den Zeitraum erneut.
- **Die Umsatzsteuererklärung und die französische Umsatzmeldung enthalten die Verkäufe an der Kasse**, auch die eines nicht abgeschlossenen Tages. Die französische Meldung gibt sie nach Tag, nach Waren oder Leistungen und nach Satz an, mit der Zahl der Bons, dazu das für Leistungen eingenommene Geld. Ein Bon für ein Unternehmen hält die Meldung an und wird genannt: Nehmen Sie den Verkauf an der Kasse zurück und schreiben Sie dafür eine Rechnung. Die Sales-Tax-Meldung der USA enthält nichts von der Kasse, weil ein Bon nicht sagt, für welchen Bundesstaat und welche Steuerbehörde seine Steuer ist. Ihre Seite und die Datei, die Sie speichern, nennen die fehlenden Verkäufe und Korrekturen mit Zahl und Summe oder sagen, dass sie nicht gezählt werden konnten. Ein Unternehmen, das Sales Tax erhebt und keine Umsatzsteuer berechnet, findet den Zeitraum und das Arbeitsblatt im Menü unter **Umsatzsteuer-Voranmeldung**.

**Siehe auch:** [Übertragungen: die digitale Verbindung zu Ihrem Buchhaltungssystem](help:user.invoicing.transfers)

<!-- anchor: user.invoicing.accounting-state -->
### Neue Buchhaltungsarbeit stoppen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten, dass Ihre Buchhaltungsanbindungen keine neue Arbeit mehr annehmen, zum Beispiel beim Wechsel der Buchhaltung, ohne zu verlieren, was bereits gesendet wurde.

**Schritte**

1. Öffnen Sie **Buchhaltungssysteme** und lesen Sie die Karte **Neue Buchhaltungsarbeit**: Sie zeigt, ob die Anbindungen **Aktiv**, in **Wartung** oder **Stillgelegt** sind.
2. Zum Pausieren tippen Sie auf **Neue Arbeit stoppen**. Um wieder Arbeit anzunehmen, tippen Sie auf **Neue Arbeit wieder zulassen**.
3. Die Inhaberin oder der Inhaber kann aus der Wartung **Anbindungen stilllegen** und aus dem stillgelegten Zustand **Für die Wartung wieder öffnen** wählen. Beides verlangt einen **Grund**.

**Gut zu wissen**

- Solange nichts Neues angenommen wird, können Sie den Verlauf weiter lesen, eine Verbindung widerrufen und bereits begonnene Lieferungen beenden.
- Das Stilllegen wird abgelehnt, solange Lieferungen laufen; beenden oder klären Sie sie zuerst.
- Die Karte sehen nur Personen, die die Anbindungen verwalten; nur die Inhaberin oder der Inhaber sieht Stilllegen und Wiedereröffnen.
- Ohne eigene Entscheidung folgt die Karte der Einstellung der Buchhaltungsanbindungen.

**Siehe auch:** [Buchhaltungsexporte](help:user.invoicing.accounting-export)

<!-- anchor: user.invoicing.bi -->
### Business-Analysen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie sehen sich an, wie der Workspace abschneidet.

**Schritte**

1. Öffnen Sie die [Business-Analysen](app:/bi) oder im Menü **Reporting**.
2. Wählen Sie die **Zeitraumlänge** (**Woche**, **Monat**, **Quartal**, **Jahr**), einen Vergleich und, wo angeboten, eine Gruppierung.
3. Lesen Sie die Analysen nach Bereich, etwa **Finanzen** (**Fakturiert**, **Eingenommen**) und **Flächen und Kapazität**.
4. Speichern Sie unter **Ansichten** eine Ansicht oder tippen Sie auf **Als PDF exportieren**.

<p><img src="images/user-invoicing-bi--week.de.jpg" width="280"></p>

**Angezeigte Analysen** wählt, welche Analysen die Seite zeigt und in welcher Reihenfolge: Haken Sie die gewünschten an und ziehen Sie den Griff einer Zeile, um sie zu verschieben (die Pfeile daneben tun dasselbe über die Tastatur). Ihre Auswahl wird für Sie in diesem Arbeitsbereich auf jedem Gerät gemerkt und beim nächsten Mal wieder geöffnet; eine Adresse, die Analysen nennt, oder eine geöffnete Ansicht hat für diesen Besuch Vorrang. **Zurück zum Standard** löscht sie.

**Gut zu wissen**

- Sie sehen nur Analysen, die Sie lesen dürfen.
- Fakturiert ist alles, was der Betrieb in Rechnung gestellt hat, auf jeder Seite derselbe Betrag. Eine Rechnung zählt in ihrem Abrechnungsmonat; eine ohne Abrechnungsmonat, etwa eine einzelne Rechnung oder die eines Auftrags, im Monat der Ausstellung. Eine Gutschrift wird im Monat ihrer Ausstellung abgezogen, und die Zeile unter der Zahl nennt sie; ein Monat, in dem nur gutgeschrieben wurde, liegt unter null. Eine stornierte Rechnung und ihre Gutschrift zählen nicht.
- Zahlen vergangener Monate können sich durch diese Regel ändern: Bisher ließen einige Seiten eine Rechnung ohne Abrechnungsmonat weg.
- Eingenommen sind Zahlungen, die Rechnungen zugeordnet sind. Es ist kein Gewinn: Es sind keine Kosten in der Zahl.
- Was Sie an der Kasse verkauft haben, steht in einer eigenen Zeile unter **Fakturiert**, Korrekturen abgezogen; was die Kasse eingenommen hat, unter **Eingenommen**. Beides ist in der Zahl darüber nicht enthalten. Eine an der Kasse bezahlte Rechnung steht unter **Eingenommen** und nicht in der Zeile.
- Der laufende Zeitraum ist unvollständig; seine Zahlen ändern sich noch.
- Unter einer Zahl steht höchstens eine Zeile: die, die ihre Bedeutung ändert, etwa dass der Zeitraum noch läuft oder dass etwas nicht mitgezählt ist.
- **So wird gezählt** am Ende der Seite öffnet alles Übrige: zuerst, einmal, was die Zahlen gemeinsam haben, dann die eigenen Hinweise jeder Zahl unter ihrem Namen. Das PDF druckt die Hinweise bei jeder Zahl.

**Siehe auch:** [Der Bildschirm Rechnungsstellung](help:user.invoicing.hub)

<!-- anchor: user.invoicing.bi-classes -->
### Kurse in den Analysen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten wissen, wie voll Ihre Kurse waren, was sie eingebracht haben und wie lange jede Lehrkraft unterrichtet hat.

**Schritte**

1. Öffnen Sie die [Business-Analysen](app:/bi) und wählen Sie den Zeitraum. **Woche** reicht von Montag bis Sonntag.
2. Lesen Sie im Bereich Raum und Kapazität **Auslastung der Kurse**, **Anwesenheit**, **Nicht erschienen**, **Spät abgesagt** und **Bei Beginn noch auf der Warteliste**.
3. Lesen Sie im Bereich Finanzen **Für Kurse berechnet**, **Für Kurse erhalten** und **Wert der Kurse**.
4. Tippen Sie auf eine Zahl oder auf **Zeilen dahinter zeigen**, um die Kurse, Belege, Zahlungen oder Plätze zu sehen, aus denen sie besteht. Eine Zeile mit Pfeil öffnet ihren Kurs. Haben Sie mit freien Lehrkräften Honorare vereinbart, steht **Honorar für den Kurs** neben dem Wert eines Kurses; es wird nicht davon abgezogen.
5. Wählen Sie **Lehrkraft** unter **Gruppieren nach**, um Lehrkräfte zu vergleichen.
6. Tippen Sie unter **Auslastung der Kurse** auf **Gegebene Stunden je Lehrkraft**, um die Stunden jeder Lehrkraft im Zeitraum zu sehen.

<p><img src="images/user-invoicing-bi-classes--rows.de.jpg" width="280"></p>

**Gut zu wissen**

- **Wert der Kurse** ist, was die genutzten Plätze gekostet hatten. Das ist keine zweite Einnahme, und es sind keine Kosten abgezogen.
- Eine Lehrkraft, die einen Anteil erhält, sieht, was der Kurs wert war.
- Zahlen zu wenigen Kunden werden nicht einzeln gezeigt.
- Die Stunden zählen vom Anfang bis zum Ende jedes gehaltenen Kurses. Ein Kurs mit zwei Lehrkräften zählt für beide ganz; Termine zählen nicht mit. Die Namen stehen in alphabetischer Reihenfolge.
- Die Beträge brauchen das Recht, Finanzen zu sehen; Lehrkräfte und ihre Stunden das Recht, persönliche Daten zu sehen.
- Eine Datei enthält die Zahlen des Zeitraums mit ihren Hinweisen: **Als PDF exportieren** für die Seite, ein gespeicherter Bericht auch als **CSV (Daten)** oder **Arbeitsmappe (XLSX)**. Die Zeilen hinter einer Zahl und die Stunden je Lehrkraft lesen Sie auf der Seite, sie stehen in keiner Datei. Eine Woche lässt sich nicht exportieren.

**Siehe auch:** [Business-Analysen](help:user.invoicing.bi)

<!-- anchor: user.invoicing.bi-costs -->
### Kosten, Fälligkeiten und geteilte Kosten in der Analyse

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten die Einkaufsseite der Analyse: was der Raum ausgegeben hat, noch schuldet und noch zu zahlen erwartet, und wie geteilte Kosten auf jede Ressource fallen.

**Schritte**

1. Öffnen Sie [Geschäftsanalyse](app:/bi) und wählen Sie die Monate.
2. Lesen Sie **Betriebsaufwand (erfasst)**, **Verkäufe abzüglich erfasstem Betriebsaufwand**, **Bilanzielle Abschreibungen (erfasst)** und **Angeschaffte Ausstattung (aktiviert)**.
3. Lesen Sie **Ausgezahlt (erfasst)**, **Noch abzurechnen (Verträge)** und **Voraussichtlich zu zahlen (offen + Verträge)** für die Geldseite.
4. Lesen Sie **Geteilte Kosten nach Ressource** und tippen Sie auf **Verteilungsregeln**, um festzulegen, wie eine Einkaufskategorie auf Etagen und Büros verteilt wird.
5. Wählen Sie in einer Regel die **Einkaufskategorie** (oder **Eine Einkaufszeile**), die **Gewichte (ganze Zahlen; leer oder 0: kein Anteil)**, die **Grundlage (warum diese Gewichte)** und **Gültig ab**, dann speichern. **Regel beenden** beendet sie ab diesem Monat.

**Gut zu wissen**

- Eine Regel kann einen ganzen **Standort** nennen, nicht nur eine Etage, einen Raum, einen Tisch oder einen Platz. Der Anteil des Standorts geht zu gleichen Teilen an seine Räume, auf den Cent genau; ein Raum mit eigenem Gewicht bekommt beides. Eine Etage ohne Standort zählt zum Hauptstandort. Um die Miete eines Gebäudes anders aufzuteilen, etwa nach Fläche, nehmen Sie den Standort aus der Regel und geben Sie jedem Raum sein eigenes Gewicht.
- Ein Standort ohne Raum behält seinen Anteil. In den Zeilen hinter den Beträgen steht er unter dem Standort, mit der Regel, die ihn dort gelassen hat. Die Räume eines Standorts sind die des heutigen Plans, auch für frühere Monate.
- Die Zahlen sagen, was sie zählen. **Verkäufe abzüglich erfasstem Betriebsaufwand** ist kein Gewinn: Abschreibungen und Löhne fehlen, und von den Bankgebühren zählen nur die erfassten. **Ausgezahlt (erfasst)** sind erfasste Zahlungen, kein abgestimmter Kontostand. Darunter sagt die Karte, wie viel davon die Bank bestätigt hat: der Teil dieser Zahlungen, den importierte Kontoauszugszeilen tragen, gezählt im Monat, in dem die Zahlung gemeldet wurde, auch wenn die Bank sie später gebucht hat. Eine zurückgekommene Zahlung ist nicht bestätigt.
- Als Verkäufe zählen dort Ihre Rechnungen und die Verkäufe an Ihrer Kasse, abzüglich Gutschriften und Korrekturen, alles netto. Ein Verkauf an der Kasse zählt am Tag seines Belegs. Eine an der Kasse bezahlte Rechnung zählt einmal, als Rechnung. Lautet ein Beleg auf eine andere Währung oder ergeben seine Positionen nicht seine Summe, bleibt die Zahl leer und die Karte sagt, warum. Eingekaufte Waren sind Kosten des Monats, in dem Sie sie einkaufen, nicht des Monats, in dem Sie sie verkaufen.
- **Eine Schätzung sagt, woraus sie hochgerechnet ist.** Hinter dem Tempo des laufenden Monats und hinter der Prognose steht, welche Verkäufe darin sind: **Nur aus Rechnungen hochgerechnet.** oder **Aus den Rechnungen und den Verkäufen an der Kasse hochgerechnet.** Die Kacheln der Übersicht sagen es in Klammern. **Fakturiert** enthält nie, was die Kasse verkauft hat; das steht in einer eigenen Zeile darunter.
- Abschreibungen sind nur bekannt, wenn bestätigte Buchwerte Ihrer Steuerberatung genau die gewählten Monate abdecken; sonst unbekannt, nie 0.
- Kosten, die keine Regel verteilt, bleiben unverteilt, nie gleichmäßig geteilt. Die Verteilung ist eine Analyse: Kein Mitglied wird belastet und kein Beleg ändert sich.
- Jede Kostenzeile wird einmal verteilt, ein Quartal ist also auf den Cent die Summe seiner Monate. Eine Einkaufszeile, die ihren Schreibtisch, ihr Büro oder ihre Etage nennt, zählt dort vor jeder Kategorieregel; eine, die nur ihren Standort nennt und die keine Regel verteilt, zählt beim Standort. **Zeilen hinter den Beträgen** öffnet für jede Ressource und jeden Standort die Kostenzeilen hinter dem Betrag, mit der Regel und der Fassung, die jede verteilt hat.
- Verteilungsregeln brauchen **Tarife und Abrechnungsregeln verwalten**.

**Siehe auch:** [Business-Analysen](help:user.invoicing.bi) · [Das Anlagenverzeichnis](help:user.money.purchases.equipment)
