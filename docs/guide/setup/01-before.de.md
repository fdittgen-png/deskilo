<!-- anchor: setup.before.overview -->
## Bevor Sie beginnen

Etwas Vorbereitung erspart Ihnen später die zwei teuersten Dinge: Dinge noch einmal einzutippen und Entscheidungen, die sich nicht zurücknehmen lassen. Dieses Kapitel zeigt, was DesKilo kann, was Sie zum Öffnen wirklich brauchen und was Sie bereithalten sollten.

In diesem Kapitel:
- [Was DesKilo kann](help:setup.before.what)
- [Was nötig ist und was optional](help:setup.before.necessary)
- [Ein Test-Space oder ein echter](help:setup.before.environment)
- [Mit einer Vorlage oder bei null beginnen](help:setup.before.template)
- [Was Sie vorbereiten sollten](help:setup.before.prepare)
- [Entscheidungen, die sich schwer rückgängig machen lassen](help:setup.before.permanent)
- [Wer was tut](help:setup.before.who)

<!-- anchor: setup.before.what -->
### Was DesKilo kann

**Zielgruppe:** Inhaber · Mitinhaber

Sie möchten das Ganze überblicken, bevor Sie etwas auswählen. DesKilo gliedert seine Funktionen in neun Prozesse; der Bildschirm **Funktionen** zeigt zu jedem Prozess eine Karte mit seinem Zustand.

<p><img src="images/setup-before-processes.de.jpg" width="280"></p>

*Die neun Prozesse in einfachen Worten*

| Prozess | Was ein Mitglied davon hat |
|---|---|
| **Arbeitsbereich und Zugang** | Einen Weg hinein: Beitritt mit der Workspace-ID, eine Rolle, einen Badge. |
| **Raumverwaltung** | Einen Ort, der dem echten gleicht: Etagen, Räume, Tische, Öffnungszeiten. |
| **Buchungen und Nutzung** | Einen Tisch oder Raum buchen, ein- und auschecken, sehen, was frei ist. |
| **Kalender und Koordination** | Einen Kalender, Nachrichten und Anfragen, die jemand bestätigt. |
| **Mitgliedschaftsangebote** | Einen Tarif, Preise für Leistungen und Vereinbarungen. |
| **Abrechnung & Zahlungen** | Einen Kontoauszug, Rechnungen, Zahlung, Mahnungen, Umsatzsteuer. |
| **Dokumente und Informationen** | Dokumente zum Lesen, Berichte zum Drucken, die eigenen Daten zum Exportieren. |
| **Betrieb und Verwaltung** | Einen Space mit eigenen Farben und eigenen Wörtern. |
| **Integrationen und Automatisierung** | Benachrichtigungen und Dokumente, die über externe Dienste zugestellt werden. |

**Gut zu wissen**

- Ein neuer Space startet mit einer sinnvollen Auswahl eingeschalteter Funktionen; Sie müssen nicht über jede einzeln entscheiden. Eine Funktion auszuschalten stoppt nur neue Vorgänge und löscht nichts.
- Braucht eine Funktion eine andere, schaltet sie diese mit ein, nach einer Frage, die alles nennt, was angeht. Siehe [Ein Funktionsschalter](help:user.features.switch).
- Funktionen mit dem Vermerk Alpha fragen beim Einschalten nach Ihrer Zustimmung. Funktionen in der Beta tragen ein kleines Zeichen und fragen nicht.

**Siehe auch:** [Funktionen ein- und ausschalten](help:user.features.processes)

<!-- anchor: setup.before.necessary -->
### Was nötig ist und was optional

**Zielgruppe:** Inhaber · Mitinhaber · Administrator:in

Der Einrichtungsassistent bleibt im Menü unter **Workspace einrichten** > **Bereich konfigurieren**. Er nennt das erste Ziel Ihres Unternehmens und die Schritte davor, höchstens zwei, mit einer Zeile wie „1 von 2 erledigt“. Nur diese sind für den Anfang nötig. Was warten kann, steht unter **Später**, was fertig ist, unter **Erledigt**. Ist das Ziel erreicht, verschwindet seine Überschrift. **Prüfen und live gehen** zeigt, was bereit ist und was noch offen ist. Siehe [das erste Ziel jeder Art von Unternehmen](help:user.start.questionnaire).

Der Assistent sagt auch, ob diese erste Buchung oder Rechnung wirklich möglich ist. Ein Satz wie **Sie können die erste Buchung annehmen.** heißt: DesKilo hat es gerade geprüft. Sonst nennt der Assistent das eine, das fehlt, zum Beispiel **Alle Kurstermine sind ausgebucht.**, mit der Schaltfläche zu der Seite, auf der Sie es ergänzen. **Konnte nicht geprüft werden** heißt, dass es im Moment niemand weiß; es ist also kein Ja. Tippen Sie auf **Erneut versuchen**. Derselbe Satz steht in der Übersicht und unter **Prüfen und live gehen**.

Ist alles Nötige erledigt, hat **Prüfen und live gehen** die Schaltfläche **Live gehen**. Ein Testunternehmen ohne echte Seite wird selbst zum echten: DesKilo fragt **Diesen Space für echt erklären?**, und nach Ihrem Ja steht auf der Seite **Dieses Unternehmen ist live.** Das können nur Inhaber oder Mitinhaber.

- Beispieldaten müssen vorher weg. Solange es welche gibt, sagt die Seite das und hat an der Stelle der Schaltfläche **Beispieldaten löschen**. Vorher wird gefragt, mit der Zahl der Mitglieder, Buchungen und Zahlungen, die wegfallen; Ihre eigenen bleiben.
- Ein Unternehmen, das einmal ein gewähltes Datum hatte, bleibt ein Testunternehmen. Beginnen Sie mit einem neuen richtig.
- In einem Paar bleibt die Testseite ein Test. **Live gehen** bringt Sie auf die echte Seite; dort wählen Sie unter [Ausrollung](app:/deployment), was kopiert wird. Ist **Ausrollungen** dort ausgeschaltet, tippen Sie zuerst auf **Einschalten**.

Sie möchten den kürzesten Weg zu einem Space, den man buchen kann. Die App führt eine Bereitschaftsliste namens **Einrichtung dieses Workspace** und sagt Inhabern auf dem Bildschirm Reservieren unter *Bevor hier jemand buchen kann*, was noch fehlt.

*Was vor der ersten Buchung da sein muss*

1. **Öffnungstage, Zeitzone und Währung**: eine Zeitzone, eine Währung und mindestens ein geöffneter Wochentag.
2. **Buchbare Plätze im Grundriss**: mindestens ein Platz.
3. **Rollen und wer Anfragen bestätigt**: zählt nur, wenn eine Validierungsregel, gleich welcher Art, mehr Bestätigende verlangt, als der Space hat. Eine Regel, die zwei Freigaben verlangt, während nur Sie im Space sind, ließe Anfragen für immer warten.
4. **Was Mitglieder dürfen**: Mitglieder halten **Buchen und Reservierungen nutzen**. Ein neuer Space gewährt ihnen nichts, ein beitretendes Mitglied kann also nicht buchen, bis Sie es unter [Rollen](app:/roles) ankreuzen.

Eine weitere Zeile, **Server und Datenbankversion**, blockiert nur, wenn der Server hinter dieser App zurückliegt; dann wartet sie auf die Betreiberin oder den Betreiber des Servers. Und solange **Rechnungen** eingeschaltet ist, ist auch **Rechtliche Identität und Adresse des Space** erforderlich: Die Liste markiert sie mit **Vor der Rechnungsstellung nötig**, weil ohne sie keine Rechnung ausgestellt werden kann.

*Was optional ist und auf später warten kann*

- **Mitgliedschaftsmodelle und Tarife**
- **Die ersten Mitglieder einladen**
- **Wie Mitglieder bezahlen**
- **Export und Wiederherstellung**
- **Angaben, die Ihre Funktionen brauchen (Identität, Bank, Plattformen)**
- **Eine erste Buchung**

Jeden dieser Punkte können Sie mit **Später** zurückstellen und wieder hervorholen; die Liste zeigt, ob ein Schritt **Einzurichten**, **Bereit**, **Hier nicht nötig** oder **Wartet auf jemand anderen** ist. Zwei weitere Zustände gibt es: **Noch nicht geprüft** (**Export und Wiederherstellung** wird erst nach einem echten Export in den letzten 90 Tagen Bereit) und eine Zeile, die nicht gelesen werden konnte.

**Gut zu wissen**

- Die Liste nennt, wer handelt: **Sie**, **Der Serverbetreiber** oder **Eine Datenbankadministration**.
- Optional heißt nicht unwichtig: Bankdaten, ein Zahlungsanbieter oder ein Standort sind Angaben, die Ihre Funktionen brauchen, und die Liste nennt sie.
- Schalten Sie Rechnungen ohne rechtliche Identität ein, lässt die App das zu; die Liste und [Was auf Sie wartet](help:user.collaborate.attention) nennen sie, und das Ausstellen einer Rechnung wird verweigert, mit dem Hinweis, was fehlt.

**Siehe auch:** [Ihren Space prüfen](help:setup.place.check) · [Die Karte „Erste Schritte“ und die Tipps](help:user.start.get-started)

<!-- anchor: setup.before.environment -->
### Ein Test-Space oder ein echter

**Zielgruppe:** Inhaber · Mitinhaber · Betreiber:in

Sie möchten Dinge ohne Folgen ausprobieren und danach den echten Space betreiben. Ein Space kann ein Test sein, ein echter oder ein verknüpftes Paar mit demselben Namen.

<p><img src="images/setup-before-environment.de.jpg" width="280"></p>

| Option | Wählen Sie sie, wenn … | Was passiert |
|---|---|---|
| **Ein Test-Arbeitsbereich** | Sie lernen. | Jeder Bildschirm und jedes Dokument sagt, dass es ein Test ist: Dokumente tragen ein Wasserzeichen. Keine echte Abrechnung. |
| **Ein echter Arbeitsbereich** | Sie Ihre Einstellungen kennen. | Die Rechnungen, die er ausstellt, sind geschuldet. |
| **Ein verknüpftes Test- und Echt-Paar** | Sie Änderungen proben wollen, bevor die echten Mitglieder sie sehen. | Zwei Spaces, beide Ihre. Nur ein Deployment überträgt Konfiguration vom einen zum anderen; Mitglieder, Buchungen, Rechnungen und Zahlungen wandern nie mit. |

**Gut zu wissen**

- Die Auswahl steht zu Beginn auf der Testoption.
- Die Umgebung ist eine Erklärung des Inhabers; jede Person mit der Berechtigung zur Konfiguration (der Inhaber immer) kann sie später ändern, und bereits ausgestellte Rechnungen behalten das Wasserzeichen, das sie trugen. Beginnen Sie daher mit einem Test-Space, wenn Sie unsicher sind.
- Um ohne eigenen Space zu üben, nutzen Sie den Demobereich.

**Siehe auch:** [Ein Space hat zwei Seiten](help:user.advanced.environments) · [Arbeitsbereich erstellen](help:user.start.create) · [Ein Test-Space](help:user.advanced.test-space)

<!-- anchor: setup.before.template -->
### Mit einer Vorlage oder bei null beginnen

**Zielgruppe:** Inhaber

Sie möchten einen Vorsprung, ohne an fremde Entscheidungen gebunden zu sein. Wo Plätze gebucht werden, zeigt der Bildschirm **Ihr Raumplan** jeden Plan als Bild. **Leerer Plan** kommt zuerst und ist gewählt: Behalten Sie ihn, um Ihre Räume selbst zu zeichnen, oder tippen Sie auf einen fertigen Plan wie *Ein kleiner Raum*. Ein Unternehmen ohne Plätze findet stattdessen auf dem Bildschirm **Womit Sie beginnen** die Konfiguration für seine Art, ein Yogastudio zum Beispiel *Yoga- und Bewegungsstudio*. **Leer beginnen** kommt dort zuerst und ist gewählt. **Inhalt ansehen** zeigt alles, was eine Konfiguration mitbringt, bevor Sie sie nehmen, und **Alle zeigen** zeigt die für andere Arten.

<p><img src="images/setup-before-template.de.jpg" width="280"></p>

*Die eingebauten Vorlagen*

| Vorlage | Was sie einrichtet |
|---|---|
| Ein kleiner Raum | Zwei Etagen, vier Tische, acht Plätze, sonst nichts: genug, um vom ersten Moment an zu buchen, zu scannen und zu stöbern. |
| Association de coworking (France) | Halbe Tage 7:00–13:00 und 13:00–19:00 Uhr, Montag bis Freitag, Feiertage, Mitgliedschaften zu 50 % und 100 %, zwei Vorauszahlungsblöcke mit halben Tagen (10 und 20), Vorstandsrollen (Schatzmeister, Schriftführer, Raumwart), ein Kalender für Bestätigungen und zwei buchungsbereite Etagen. Nur drei Wörter werden umbenannt (Place, Étage, Réservations). Sprache und Umsatzsteuerstatus geben Sie selbst an. Vorgeschlagen wird sie in Frankreich; anderswo steht sie unter **Alle zeigen**, und ihre Preise in Euro bleiben weg, wenn Sie in einer anderen Währung rechnen. Der Name der Vorlage ist in jeder App-Sprache französisch. |
| Yoga- und Bewegungsstudio | Ein Raum, drei Unterrichtsstunden, ein Anfängerkurs, Einzelstunden, eine Probestunde und eine Zehnerkarte. |
| Praxis mit Terminen | Ein Behandlungsraum, Ersttermin und Folgetermin, ein längerer Termin, einer per Video und eine Serie von sechs Behandlungen. |
| Friseursalon | Zwei Plätze und fünf Termine vom Haarschnitt bis zur Farbe, geöffnet von Dienstag bis Samstag. |
| Kleiner Laden | Drei Warengruppen, fünf Artikel, ein Zwölferkarton für den Einkauf, geöffnet von Montag bis Samstag. |
| Dienstleistungsbetrieb | Erstbesuch, Anfahrt, Arbeitsstunden und regelmäßige Wartung, mit Angeboten und Rechnungen. |
| Freiberuflich tätig | Erstgespräch, Stunden, Tage, ein Workshop und Arbeit zum Festpreis, mit Angeboten und Rechnungen. |

**Gut zu wissen**

- Eine Vorlage bringt nie Ihre rechtliche Identität, Bankdaten, Standorte, Einladungen oder Dokumentenlinks mit: Die gehören Ihnen, und die Bereitschaftsliste nennt sie (die rechtliche Identität, bei eingeschalteten **Rechnungen**, als eigenen Bereich).
- In einem aus einer Vorlage erstellten Space können Rechnungen eingeschaltet sein, ohne dass Sie etwas ausstellen können, solange die Identität fehlt.
- Wenden Sie eine Vorlage auf einen Space an, der schon Tarife hat, ersetzt sie dessen Gebührenstufen: Nutzen Sie sie für einen neuen Space.
- Die sechs Konfigurationen für eine Art von Unternehmen werden in der Sprache geschrieben, in der Sie den Arbeitsbereich erstellen. Sie können danach alles umbenennen.
- Sie enthalten keinen Preis und keine Person. Was keinen Preis hat, bleibt ausgeschaltet, bis Sie einen festlegen, und am Ende des Erstellens lesen Sie, was noch zu tun ist: Ihre Preise, und wer unterrichtet oder die Termine übernimmt.
- Jede Konfiguration funktioniert in jedem Land. Kennt die App für Ihres keine Feiertage, sagt sie es am Ende und führt Sie zu den Öffnungstagen; die Schließtage eines anderen Landes bleiben weg und werden genannt.
- In einem bestehenden Unternehmen ändert eine Konfiguration weder den bestätigten Umsatzsteuerstatus noch die Sprache.
- Sie können eine auch später nehmen, in der [Bibliothek Ihres Arbeitsbereichs](help:user.workspace.export.library). Was Sie unter demselben Namen schon haben, bleibt, wie es ist, mit seinem Preis.
- Ist eine neuere Version von dem da, was Sie genommen haben, sagt es die Bibliothek. Nichts wird von selbst aktualisiert.

**Siehe auch:** [Arbeitsbereich erstellen](help:user.start.create) · [Raumbibliothek](help:user.workspace.export.library)

<!-- anchor: setup.before.prepare -->
### Was Sie vorbereiten sollten

**Zielgruppe:** Inhaber

Sie möchten die Fakten griffbereit haben, damit die Einrichtung Minuten statt Tage dauert. Sammeln Sie zuerst Folgendes.

**Bevor Sie beginnen**

- [ ] Die **rechtliche Identität**: Verein oder Unternehmen, eingetragener Name, Adresse, Register- und Umsatzsteuernummer, falls vorhanden.
- [ ] Eine **Steuerberatung** (oder jemand, der steuerliche Entscheidungen bestätigt): Rechnungen und Umsatzsteuer sollten Sie von einer Fachperson prüfen lassen.
- [ ] Eine Vorstellung vom Tarif: kostenlos, eine pauschale Mitgliedschaft oder ein Prozentsatz der Tage mit einer monatlichen Gebühr.
- [ ] Die **Bankdaten**, auf die Mitglieder zahlen (IBAN und BIC oder das in Ihrem Land übliche Verfahren).
- [ ] Eine Liste der ersten Personen: Namen und E-Mail-Adressen, und wer Anfragen bestätigt.
- [ ] Eine Skizze des Grundrisses: Etagen, Räume, wie viele Tische und Plätze, und ob ein ganzer Raum buchbar sein soll.
- [ ] Ihre Öffnungstage und -zeiten und die Tage, an denen Sie schließen.

**Gut zu wissen**

- Sie können ohne rechtliche Identität und Bankdaten öffnen; vor der ersten Rechnung brauchen Sie beides.
- Zeichnen Sie die Skizze zuerst auf Papier. Die App zeichnet Etagen, Räume, Tische und Plätze; einen Plan, den Sie sich schon überlegt haben, geben Sie schneller ein.

**Siehe auch:** [Die Einrichtungsfragen in der App beantworten](help:setup.features.profiles)

<!-- anchor: setup.before.permanent -->
### Entscheidungen, die sich schwer rückgängig machen lassen

**Zielgruppe:** Inhaber · Mitinhaber

Sie möchten wissen, bei welchen Entscheidungen Sie sich Zeit lassen sollten. Die meisten Einstellungen können Sie jeden Tag ändern. Diese nicht, oder nicht sauber.

> **Achtung** Eine ausgestellte Rechnung ändert sich nie, und ihre Nummer wird nie wieder vergeben. Haben Sie sich geirrt, korrigieren Sie mit einer Stornierung, einer Gutschrift oder einer Erstattungsanfrage, nicht mit einer Änderung.

| Entscheidung | Ab wann sie endgültig ist | Was stattdessen zu tun ist |
|---|---|---|
| Format und Folge der Rechnungsnummer | Die nächste Nummer lässt sich erhöhen, nie senken. Nach der ersten Rechnung können Sie vom Datum nicht mehr weniger drucken, als die Reihe zeigt. | Das Format in der Vorschau ansehen, die Steuerberatung fragen, dann ausstellen. |
| Der Monat einer ausgestellten Rechnung | Ist der Monat eines Mitglieds einmal abgerechnet, ist er gesperrt; Schließtage und Feiertagsimporte überspringen ihn. | Schließtage vor dem Monatsende festlegen. |
| Umsatzsteuerregelung und Steuersätze | Sätze werden nach Datum versioniert und nie bearbeitet; eine übermittelte Umsatzsteuererklärung wird nie neu berechnet. | Ab einem Datum einen neuen Satz hinzufügen; die Regelung mit der Steuerberatung entscheiden. |
| Land, Währung, Zeitzone | Beträge werden als Zahlen ohne Umrechnung gespeichert. Sobald der Space ein Dokument ausgestellt oder Geld erfasst hat, lehnt der Server jede Änderung von Währung oder Land ab. Die Zeitzone wird nie gesperrt, aber jeder Tag wird in ihr gezählt. | Sie am ersten Tag richtig wählen; siehe [Den Ort aufbauen](help:setup.place.overview). |
| Ersetzen des Grundrisses | Ein Plan-Import wird abgelehnt, sobald Buchungen existieren. | Etagen und Räume einzeln im Editor bearbeiten. |
| Workspace-ID | Sie ist das, was Mitglieder eintippen und worauf die gedruckten QR-Codes zeigen. Sie können sie (4 bis 20 Buchstaben oder Ziffern) mit **Workspace-ID ändern** ändern, aber die alte ID funktioniert sofort nicht mehr. | Eine kurze, einprägsame ID wählen, bevor Sie etwas drucken; wenn nötig, früh ändern. |
| Test oder echt | Ein echter Space stellt Rechnungen aus, die geschuldet sind; Dokumente des Test-Spaces tragen ein Wasserzeichen. | In einem Test-Space beginnen, übertragen, wenn Sie bereit sind. |
| Eine Regel, die mehr Bestätigende braucht, als Sie haben | Anfragen warten für immer. | Zählen Sie Ihre Bestätigenden, bevor Sie zwei verlangen. |

**Gut zu wissen**

- Eine Funktion auszuschalten löscht nie Daten.
- Eine Etage zu löschen entfernt jedes Büro, jeden Tisch und jeden Platz darauf.

**Siehe auch:** [Geld](help:setup.money.permanent)

<!-- anchor: setup.before.who -->
### Wer was tut

**Zielgruppe:** Inhaber · Mitinhaber · Administrator:in · Betreiber:in

Sie möchten wissen, wen Sie wofür ansprechen. Drei Personen können beteiligt sein, und die Bereitschaftsliste nennt sie.

| Wer | Was sie tun |
|---|---|
| **Inhaber** (und *Mitinhaber*) | Alles rund um den Space: Etagen, Zeiten, Funktionen, Rollen, Tarife, rechtliche Identität, Einladungen, Deployments. Mitinhaber haben standardmäßig alle Berechtigungen; der Inhaber entscheidet, was Administratoren dürfen. |
| **Betreiber** | Betreibt die Installation: den Server und seine Geheimnisse sowie die Datenbank-Updates. Nötig, damit Push-Benachrichtigungen funktionieren, und für alles, was die Bereitschaftsliste **Wartet auf jemand anderen** nennt. |
| **Datenbankadministration** | Genehmigt den Zugang eines Mitglieds für Assistenten. |

**Gut zu wissen**

- Auf einer gemeinsam genutzten Installation ist der Betreiber meist der der Plattform, nicht Sie.
- Administratoren handeln im Rahmen der Berechtigungen, die der Inhaber ihnen in der [Rollenmatrix](help:user.roles.matrix) gegeben hat.
- Steht in einem Abschnitt **Der Serverbetreiber**, kann die App es von Ihrem Bildschirm aus nicht erledigen.
- Betreiben Sie einen eigenen Server und möchte sich ein Unternehmen dort mit einem Unternehmen auf einem anderen Server verbinden, braucht Ihr Server zuerst ein Geheimnis und zwei Funktionen: [die Schritte für Betreiber](https://github.com/fdittgen-png/deskilo/blob/master/docs/guides/OPERATIONS.md#businesses-on-other-servers-the-messages-between-two-servers) (auf Englisch). Danach nennt der Betreiber jedes Servers den anderen in der [Diagnose](help:user.advanced.diagnostics) unter **Betriebe**. Was die Unternehmen dann tun, steht unter [Mit einem Unternehmen auf einem anderen Server verbinden](help:user.money.customers.other-server).
- Ob der Server seine regelmäßige Arbeit erledigt, etwa Erinnerungen und Rechnungen, steht in der Diagnose unter **Aufträge**: [Die Aufträge der Installation](help:user.advanced.jobs).

**Siehe auch:** [Festlegen, wer was darf](help:user.roles.matrix) · [Berechtigungen für Deployments](help:user.advanced.deploy-permissions)

<!-- anchor: setup.owner.move -->
### Einen Betrieb auf einen anderen Server umziehen

**Zielgruppe:** Inhaber · Betreiber:in

Ein Betrieb kann ganz auf einen anderen DesKilo-Server gehen, mit allem, was darin ist. Der Inhaber stimmt in der App zu, die Betreiber der beiden Server führen es aus.

| Wer | Was zu tun ist |
|---|---|
| **Betreiber des neuen Servers** | Legt einen Platz für diesen einen Betrieb an und gibt dem Inhaber eine Zeile Text. |
| **Inhaber** | Stimmt dem neuen Server in der App zu. |
| **Betreiber des alten Servers** | Legt den Betrieb still und macht die letzte Kopie. |
| **Betreiber des neuen Servers** | Spielt die Kopie ein und gibt eine Quittung zurück. |
| **Betreiber des alten Servers** | Gibt den Betrieb mit dieser Quittung ab. |
| **Inhaber** | Liest den Code auf derselben Seite und gibt ihn dem Betreiber des neuen Servers, der den Betrieb damit startet. |
| **Mitglieder** | Lesen jeweils einen Code auf dem alten Server und geben ihn auf dem neuen unter **Ich war schon Mitglied** ein. |

Ein Betrieb mit Mitgliedern zieht noch nicht um.

**Wenn jemand auf dem alten Server keinen Code lesen kann**

Auf der Seite **Umzug auf einen anderen Server** sieht der Inhaber die Personen des Betriebs und wer gekommen ist. Bei jeder Person, die noch nicht gekommen ist, steht **Neuer Code**. Dieser Code gilt einmal, nur für diese Person und sieben Tage lang; ein neuerer beendet ihn. Die App zeigt ihn nur einmal: Geben Sie ihn der Person selbst, nicht in einer Gruppe. Die Person gibt ihn auf derselben Seite **Ich war schon Mitglied** ein. In der Liste steht bei ihr, dass sie ohne einen Code des alten Servers gekommen ist. Sterne, Favoriten und anderes Persönliches warten, bis die Person auch ihren Code des alten Servers eingibt.

**Wenn die falsche Person gekommen ist**

1. Drücken Sie bei dieser Person **Mitgliedschaft beenden**. Das geht dreißig Tage lang, nachdem sie gekommen ist.
2. Lesen Sie, was geschieht: Das Konto verliert den Betrieb sofort, auf jedem Gerät und für jeden Assistenten. Auch was es verbunden hatte, endet, etwa Geräte, verschickte Einladungen und die Ausweise des Mitgliedseintrags. Erstellen Sie neue Ausweise für die richtige Person.
3. Schreiben Sie den Grund. Er steht im Verlauf unter der Liste.
4. Erstellen Sie einen neuen Code für die richtige Person. Die alten Codes dieses Mitgliedseintrags gelten nie wieder, und das Persönliche vom alten Server kommt nie mehr.

**Jemand anderes hat den Code dieser Person** bei einem Namen heißt: Ein anderes Konto hat den richtigen Code des alten Servers eingegeben. Fragen Sie nach, wer gekommen ist, und beenden Sie die Mitgliedschaft, wenn es die falsche Person war.

**Die alten Daten auf dem alten Server**

Nach dem Umzug bleiben die Daten auf dem alten Server, bis der Inhaber zustimmt, dass sie gelöscht werden. Unter **Diagnose**, **Betriebe** findet der Betreiber die Liste **Weggezogene Betriebe**: wann jeder umgezogen ist, wie groß die letzte Kopie war, wie weit die Frage ist und was im Weg steht. **Den Inhaber erneut fragen** lässt die Frage jetzt kommen. Nur der Inhaber kann Ja sagen, und kein Knopf löscht hier etwas.

**Wenn Sie eine Sicherung des alten Servers zurückspielen**

- Ein weggezogener Betrieb kann wieder hier sein. **Sicherheitsprüfung starten** sagt dann **Ein weggezogener Betrieb ist wieder hier** und nennt die Adresse, unter der er jetzt zu Hause ist. Der Server legt ihn in der folgenden Nacht zur Ruhe und fragt den Inhaber neu. Auch die Liste nennt ihn.
- Eine Sicherung von vor dem Umzug weiß nichts vom Umzug. Legen Sie den Betrieb selbst zur Ruhe, bevor Sie jemanden hineinlassen.

**Siehe auch:** [Die Schritte des Inhabers](Benutzerhandbuch#einen-betrieb-auf-einen-anderen-server-umziehen)
