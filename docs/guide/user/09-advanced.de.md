<!-- anchor: user.advanced.overview -->
## Erweitert

**Zielgruppe:** Inhaber · Betreiber:in

Das, was die tägliche Arbeit umgibt: die Testseite eines Space und die echte, Assistenten, der Aufgabenrekorder mit seinen geführten Touren, die Demo, die Apps auf jedem Gerät und was zu tun ist, wenn etwas nicht funktioniert.

In diesem Kapitel:
- [Ein Space hat zwei Seiten](help:user.advanced.environments) · [Eine Seite betreten](help:user.advanced.enter-environment) · [Ein Testspace](help:user.advanced.test-space) · [Wer ausrollen darf](help:user.advanced.deploy-permissions) · [Zwischen den Seiten ausrollen](help:user.advanced.deploy) · [Status des Workspace und das Jahresarchiv](help:user.advanced.status-archive)
- [Ihr eigener Server](help:user.advanced.own-server) · [Wenn eine Installation eine neuere App verlangt](help:user.advanced.app-floor) · [Eine neue Version veröffentlichen](help:user.advanced.releases)
- [Assistenten](help:user.advanced.assistants) · [Einen Assistenten verbinden](help:user.advanced.assistants-connect) · [Freigaben](help:user.advanced.assistants-approve) · [Was Assistenten dürfen](help:user.advanced.assistants-policy) · [Fehlerberichte](help:user.advanced.error-reports)
- [Der Aufgabenrekorder](help:user.advanced.recorder) · [Eine Aufgabe aufzeichnen](help:user.advanced.recorder-record) · [Eine Aufzeichnung prüfen](help:user.advanced.recorder-review) · [Eine Anleitung erstellen](help:user.advanced.guide-make) · [Einer Anleitung folgen](help:user.advanced.guide-play) · [Das Kreismenü](help:user.advanced.guide-circle) · [Eine Anleitung bearbeiten](help:user.advanced.guide-edit) · [Datenschutz der Aufzeichnungen](help:user.advanced.recorder-privacy)
- [Der Demo-Workspace](help:user.advanced.demo) · [Aufnahmemodus](help:user.advanced.filming)
- [Plattformen](help:user.advanced.platforms) · [Supportdetails](help:user.advanced.support) · [Wenn etwas nicht funktioniert](help:user.advanced.troubleshooting)
- [Die Wörter der App](help:user.advanced.glossary) · [Barrierefreiheit und Tastatur](help:user.advanced.accessibility) · [Mehr Hilfe](help:user.advanced.help)

<!-- anchor: user.advanced.environments -->
### Ein Space hat zwei Seiten

**Zielgruppe:** Inhaber

Sie möchten einen Ort zum Ausprobieren, ohne die echten Buchungen und Rechnungen anzufassen. Ein Space kann als Paar angelegt werden: eine Testseite und eine echte Seite mit demselben Namen.

<p><img src="images/user-advanced-environments.de.jpg" width="280"></p>

**Schritte**

1. Lassen Sie beim Anlegen eines Space **Das Paar Test und Echt anlegen** angehakt. Beide Seiten gehören Ihnen von der ersten Sekunde an.
2. Sie haben schon einen einzelnen Space? Öffnen Sie die [Einstellungen](app:/settings), gehen Sie zu **Governance** und tippen Sie auf **Zwilling anlegen**. Die Konfiguration wird einmal kopiert.
3. Ab dann sind die beiden Seiten unabhängig. Nur eine Ausrollung bringt etwas von der einen auf die andere.

**Gut zu wissen**

- Die Testseite heißt **Test — zum Ausprobieren**. Die echte Seite heißt **Echt — die Rechnungen sind geschuldet**.
- Jedes auf der Testseite gedruckte Dokument trägt ein Wasserzeichen, damit es nicht mit einem echten verwechselt wird.
- **Zwilling anlegen** erscheint nur, wenn die Funktion **Umgebungspaare** eingeschaltet ist, und nur für Inhaber oder Mitinhaber. Das Ausspielen zwischen den Seiten liegt bei den Inhabern der Deploy-Berechtigungen.
- Mitglieder, Buchungen, Rechnungen und Zahlungen werden nie zwischen den Seiten kopiert.

**Siehe auch:** [Eine Seite betreten](help:user.advanced.enter-environment) · [Ein Testspace](help:user.advanced.test-space)

<!-- anchor: user.advanced.enter-environment -->
### Die echte oder die Testseite betreten

**Zielgruppe:** Alle

Sie möchten einen Space auf der Seite öffnen, die Sie brauchen. Ihr Konto sieht beide Seiten eines Paars, jede mit einer eigenen Schaltfläche.

**Schritte**

1. Öffnen Sie [Meine Orte](app:/me/spaces) und suchen Sie den Betrieb.
2. Tippen Sie auf **Öffnen** für die echte Seite oder auf **Testbetrieb öffnen** für die Seite zum Üben.
3. Oder öffnen Sie die [Profile](app:/profiles): Das Paar ist eine Karte. Tippen Sie darauf, dann auf **Umgebung wählen** zwischen **Test** und **Echt**.

**Gut zu wissen**

- Eine Seite, die Sie nicht betreten dürfen, ist ausgegraut und tut nichts.
- Wer Mitglied der echten Seite ist, ist immer auch Mitglied der Testseite.
- Buchungen und Rechnungen auf der Testseite sind zum Ausprobieren. **Ich** kennzeichnet jeden Betrieb mit Testdaten und zählt dessen Rechnungen nie zu dem, was Sie schulden.

**Siehe auch:** [Wer ausrollen darf](help:user.advanced.deploy-permissions)

<!-- anchor: user.advanced.test-space -->
### Wofür ein Testspace da ist

**Zielgruppe:** Inhaber

Sie wollen Preise, Regeln oder den Plan ändern und zuerst die Wirkung sehen. Tun Sie es im Testspace.

**Schritte**

1. Betreten Sie die Testseite mit **Testbetrieb öffnen**, unter [Meine Orte](app:/me/spaces).
2. Konfigurieren Sie, importieren Sie eine Space-Datei, laden Sie eine Kollegin oder einen Kollegen ein, stellen Sie eine Probe-Rechnung aus, verschieben Sie Plätze, drucken Sie.
3. Wenn alles stimmt, [rollen Sie es auf die echte Seite aus](help:user.advanced.deploy).

**Gut zu wissen**

- Der Schalter **Art des Space** in den [Einstellungen](app:/settings) (unter **Governance**) sagt, welche Art ein Space ist. Nur Inhaber und Mitinhaber sehen ihn.
- Wenn Sie einen Space für echt erklären, fragt die App **Diesen Space für echt erklären?** — das Banner verschwindet und Dokumente verlieren ihr Wasserzeichen. Bereits ausgestellte Rechnungen behalten das Wasserzeichen, das sie hatten.
- Erklären Sie einen Space nur dann für echt, wenn die Rechnungen, die ihn verlassen, wirklich geschuldet sind.
- **Als zweite Person entscheiden (Testseite)**: Auf einer Testseite, die nie echt war, trifft ihr Inhaber die Entscheidungen, die sonst auf eine zweite Person warten: eine Anfrage, eine Lieferantenrechnung, eine Zahlung, eine Forderung, eine Gutschrift. Die Seite nennt, wer auf der echten Seite entscheiden würde, und der Verlauf hält fest, dass allein auf der Testseite entschieden wurde. Ein Space, der einmal echt war, fragt weiter seine zweite Person, auch nachdem er auf Test umgestellt wurde.
- Eine Rechnung, eine Mahnung oder eine Bestellung, die Sie von der Testseite per E-Mail senden, geht an Sie, nie an den Kunden oder den Lieferanten. Ihr Betreff beginnt mit [Test], und die Seite sagt es vor dem Senden. Eine Benachrichtigung von der Testseite sagt am Anfang, dass sie ein Test ist.
- Unter dem Schalter **Art des Space** sagt die Testseite eines Paars, was sie enthält. **Hier erfundene Namen zeigen** ersetzt Namen, Adressen und Fotos auf dem Bildschirm durch erfundene, nur auf dieser Seite; am Gespeicherten ändert sich nichts.
- Wenn Sie jemanden einladen, können Sie wählen, ob die Person auch den echten Space erreicht: **Auch Zugang zum echten Raum geben**. Dem Testspace tritt sie in jedem Fall bei.

**Siehe auch:** [Ein Space hat zwei Seiten](help:user.advanced.environments)

<!-- anchor: user.advanced.deploy-permissions -->
### Wer ausrollen und auf die echte Seite darf

**Zielgruppe:** Inhaber · Mitinhaber

Sie entscheiden, wer die echte Seite anfassen darf. Drei Berechtigungen in der Rollenmatrix steuern das.

**Schritte**

1. Öffnen Sie die [Rollen](app:/roles).
2. Suchen Sie **Den echten Raum betreten**, **Auf die Testseite ausrollen** und **Auf die echte Seite ausrollen**.
3. Schalten Sie jede für die Rollen ein, die sie brauchen.

**Gut zu wissen**

- Inhaber und Mitinhaber haben alle drei. Administratoren haben **Auf die Testseite ausrollen** und **Den echten Raum betreten**. Mitglieder haben keine, bis Sie sie vergeben.
- Wer auf die echte Seite ausrollen darf, darf immer auch auf die Testseite ausrollen.
- Eine Rolle betritt die echte Seite nur, solange sie **Den echten Raum betreten** hat: Eine Einladung oder ein Beitritt zur echten Seite wird sonst abgelehnt, und die App sagt warum.

**Siehe auch:** [Die Rollenmatrix](help:user.roles.matrix) · [Zwischen den Seiten ausrollen](help:user.advanced.deploy)

<!-- anchor: user.advanced.deploy -->
### Zwischen den beiden Seiten ausrollen

**Zielgruppe:** Inhaber · Mitinhaber · Administrator:in

Sie haben die Konfiguration auf einer Seite festgelegt und möchten, dass die andere sie bekommt.

**Schritte**

1. Stellen Sie sich auf die Seite, in die geschrieben werden soll, und öffnen Sie [Einstellungen](app:/settings) → **Governance** → [Ausrollung](app:/deployment).
2. Haken Sie an, was mitreisen soll. Die Objekte sind gruppiert als **Konfiguration**, **Stammdaten** und **Berichte**; was ein Objekt **braucht**, wird mit angehakt.
3. Tippen Sie auf **Vom echten Betrieb holen…** (von der Testseite aus) oder **Vom Testbetrieb holen…** (von der echten Seite aus).
4. Lesen Sie die Vorschau: **Was sich auf der echten Seite ändert**, oder auf der Testseite. Wenn beide Seiten übereinstimmen, steht dort **Keine Änderung**.
5. Bestätigen Sie. Die Frage nennt die Seite, in die geschrieben wird: **In diesen Testbetrieb ausrollen?** oder **In diesen echten Betrieb ausrollen?**

**Gut zu wissen**

- Eine Ausrollung geht immer in die Seite, auf der Sie stehen. Nichts kann versehentlich auf die andere Seite geschoben werden.
- Die Vorschau nennt jede Zeile, die nicht ankommt, mit dem Grund; nach der Ausrollung lesen Sie dasselbe noch einmal.
- Jede Ausrollung landet im **Journal**. **Zurückrollen** bei der letzten stellt wieder her, was die Seite vorher hatte.
- Raumpläne werden zusammengeführt: Was nur diese Seite hat, bleibt erhalten, weil ein Platz eine Buchung tragen kann. Badge-Tags reisen nie mit.
- Mitglieder, Buchungen, Rechnungen, Zahlungen, Ereignisse und Zugangsdaten reisen nie mit.
- Der Eintrag erscheint nur, wenn die Funktion **Ausrollungen** eingeschaltet ist, der Space einen Zwilling hat und Sie eine Ausroll-Berechtigung haben.

**Siehe auch:** [Wer ausrollen darf](help:user.advanced.deploy-permissions)

<!-- anchor: user.advanced.status-archive -->
### Status des Workspace und das Jahresarchiv

**Zielgruppe:** Inhaber · Administrator:in · Abrechnungsadministrator:in

Sie möchten auf einen Blick sehen, was der Space in Rechnung gestellt und eingenommen hat, und eine vollständige Datei des Jahres für Ihre Unterlagen.

**Schritte**

1. Öffnen Sie die [Lage des Arbeitsbereichs](app:/money/status). Wählen Sie die Monate bei **Von** und **Bis**.
2. Lesen Sie **In Rechnung gestellt**, **Abgezogene Gutschriften**, **Zugeordnete Zahlungen**, **Eingegangene Zahlungen**, **Erstattete Ausgaben**, **Umgelegte Ausgaben** und **Gewährte Gutschriften**; **Netto** fasst es zusammen. Tippen Sie auf den Drucker, um die **Lage drucken**.
3. Wählen Sie für die Jahresdatei in den Rechnungsexporten **Jahresarchiv (zip)**.

**Gut zu wissen**

- **In Rechnung gestellt** ist, was auch jede andere Seite für diese Monate sagt: Die Gutschriften sind schon abgezogen und stehen daneben.
- **Netto** ist weder ein Gewinn noch ein Kontostand. Zugeordnete und eingegangene Zahlungen überschneiden sich, addieren Sie sie also nicht.
- Die Lage erscheint, wenn die Funktion **Lage des Arbeitsbereichs** eingeschaltet ist.
- Ein Test-Space erzeugt mit DEV gekennzeichnete Dateien: Sie sind nicht die echten Bücher.

**Siehe auch:** [Workspace-Bericht](help:user.workspace.export.workspace-report)

<!-- anchor: user.advanced.own-server -->
### Einen eigenen Server betreiben

**Zielgruppe:** Betreiber:in · Inhaber

Sie möchten die Daten Ihrer Gemeinschaft auf einem Server, den Sie kontrollieren, oder Sie gehören einer Organisation an, die einen betreibt.

**Schritte**

1. Lesen Sie unter [So betreiben Sie Ihren eigenen](help:user.backend.how), wie ein Server eingerichtet wird.
2. Richten Sie die App auf jedem Gerät darauf aus: [Ihr eigener Server](help:user.backend.server).
3. Prüfen Sie [Privatsphäre und Konto](app:/me/account) → **Verbundene Server**: Dort stehen die Server, die dieses Konto nutzt.

**Gut zu wissen**

- Die App zeigt für die Anmeldung auf einen Server; **Dieses Gerät nutzt** zeigt, auf welchen. Die weiteren Server, denen Sie angehören, erscheinen unter **Verbundene Server**.
- Eine Einladung wird nur auf ihrem eigenen Server geprüft, treten Sie einem Space also bei, während die App auf den Server zeigt, der sie ausgestellt hat.
- Ein Betreiber kann Assistenten für die ganze Installation einschalten — siehe [Freigaben](help:user.advanced.assistants-approve).

**Siehe auch:** [Ihr eigener Server](help:user.backend.server)

<!-- anchor: user.advanced.app-floor -->
### Wenn eine Installation eine neuere App verlangt

**Zielgruppe:** Betreiber:in · Inhaber

Eine Installation kann festlegen, dass nur eine neuere App mit ihr benutzt werden darf. Sie möchten wissen, wann das gerechtfertigt ist und was Ihre Tester und Mitglieder sehen.

**Schritte**

1. Heben Sie die Untergrenze nur an, wenn eine alte App falsch statt nur unvollständig wäre: bei einer Sicherheitskorrektur oder wenn sich die Bedeutung gespeicherter Daten ändert. Fehlende Funktionen sind kein Grund.
2. Heben Sie sie in einer eigenen Änderung an, und erst, nachdem die neuere App allen Testern und Mitgliedern über die Unterstützungsdauer zur Verfügung stand. Tester auf der Referenzinstallation sind gesperrt, sobald die Untergrenze angehoben wird.
3. Sagen Sie den Leuten vorher, welche App sie installieren sollen und wo: im Store, aus dem sie sie haben, auf der Seite der Veröffentlichungen oder durch Neuladen der Web-App.
4. Öffnen Sie danach die App auf einem älteren Gerät und prüfen Sie, dass **Diese App braucht ein Update** erscheint.

**Gut zu wissen**

- Eine App unter der Untergrenze sieht einen einzigen Bildschirm, **Diese App braucht ein Update**, mit dem Weg zum Update auf ihrer Plattform, **Erneut prüfen**, **Server-Einstellungen** und **Abmelden**. Hilfe, Datenschutz und die Demo bleiben offen.
- Die Untergrenze gehört zu einer Installation: Dieselbe App arbeitet auf allen anderen Installationen der Person weiter. Lehnt nur die Installation eines Unternehmens die App ab, zeigt nur dieses Unternehmen den Bildschirm, der dann auch **Zurück zu Ich** anbietet; Ihre anderen Unternehmen bleiben offen.
- Lässt sich die Untergrenze nicht lesen, wird die App nicht gesperrt. Eine bereits gelesene Ablehnung bleibt, bis eine neuere Antwort sie aufhebt, und die App fragt bei der Rückkehr erneut.
- Die Untergrenze ist ein Entgegenkommen an Apps, die sie kennen, keine Sperre: Geld- und Berechtigungsregeln entscheidet der Server, egal welche App anfragt.

**Siehe auch:** [Einen eigenen Server betreiben](help:user.advanced.own-server) · [Plattformen](help:user.advanced.platforms)

<!-- anchor: user.advanced.releases -->
### Eine neue Version veröffentlichen: zuerst der Server

**Zielgruppe:** Betreiber:in

Sie betreiben eine Installation, und eine neue Version der App kommt. Der Server wird immer vor der App aktualisiert, und eine ältere App wird nie ohne Vorwarnung ausgesperrt.

**Schritte**

1. Aktualisieren Sie zuerst den Server: Wenden Sie seine neuen Migrationen an, danach seine Funktionen. Für die Mitglieder ändert sich nichts: Eine bereits installierte App arbeitet weiter, denn der Server fügt nur hinzu.
2. Veröffentlichen Sie die App. Vor jedem Upload liest der Release-Zug die Installation, an die er ausliefert, und hält an, mit den fehlenden Migrationen, wenn die Installation zurückliegt, die neue App ablehnt oder nicht gelesen werden kann. Ist die App erschienen, zeigt sie für die Serverversion *Aktuell*, und eine ältere App zeigt *Der Server ist neuer als diese App — aktualisieren Sie die App, sobald Sie können*.
3. Erfassen Sie den Tag, an dem die neue App auf jedem Kanal verfügbar ist: [Profile](app:/profiles) → **Alle Arbeitsbereiche (Plattformbetreiber)** → **Verfügbarkeit der Apps** → **Nachweis hinzufügen**, ein Nachweis je Kanal, mit seinem Beleg. Gezählt werden die Kanäle, die unter **Plattform-Einstellungen (Standardwerte)** → **Technisches** zugesagt sind.
4. Lesen Sie das früheste Anheben in **Verfügbarkeit der Apps** ab: der Tag, an dem die App auf dem letzten zugesagten Kanal verfügbar wurde, plus die **Unterstützungsfrist für ältere Apps**. Solange ein zugesagter Kanal keinen Nachweis hat, zeigt die Nummer *Noch nicht fällig* mit den fehlenden Kanälen.
5. Ab diesem Tag heben Sie die älteste App an, die die Installation annimmt, in einer eigenen Migration, die zuerst `public.app_floor_raise_check(<Nummer>)` aufruft. Vor diesem Tag, oder solange ein zugesagter Kanal keinen Nachweis hat, wird die Migration abgelehnt (DKY01) und nichts von ihr angewendet. Eine App unter der neuen Untergrenze zeigt **Diese App braucht ein Update** mit dem Weg zum Update auf ihrer Plattform; nichts, was das Mitglied eingegeben hat, geht verloren.

**Gut zu wissen**

- Eine App, die neuer als ihr Server ist, zeigt *Aktualisierung nötig: diese App braucht Schema …*. Genau das verhindert die Reihenfolge „zuerst der Server“.
- Um eine Anhebung rückgängig zu machen, senken Sie die älteste angenommene App in einer neuen Migration wieder ab oder entfernen die Grenze: Eine gesperrte App arbeitet beim nächsten Start oder bei der Rückkehr in den Vordergrund wieder.
- Der Release-Zug liest die Installation nur: Er wendet keine Migration an und ändert nicht, wer veröffentlichen darf.
- Heben Sie die älteste angenommene App nie in der Migration an, die die neue App als erste braucht: Die Tester dieser Installation wären gesperrt, sobald sie angewendet ist.

**Siehe auch:** [Einen eigenen Server betreiben](help:user.advanced.own-server) · [Verfügbarkeit der Apps](help:user.advanced.app-availability)

<!-- anchor: user.advanced.app-availability -->
### Verfügbarkeit der Apps

**Zielgruppe:** Betreiber:in

Sie betreiben die Installation und erfassen, seit wann jede App auf jedem Kanal verfügbar ist, auf dem Sie sie zusagen. Der Tag, an dem die älteste angenommene App angehoben werden darf, wird ab diesen Nachweisen gezählt.

<!-- image: user-advanced-app-availability -->

**Schritte**

1. Öffnen Sie [Profile](app:/profiles) → **Alle Arbeitsbereiche (Plattformbetreiber)** → **Verfügbarkeit der Apps**. Oben stehen die zugesagten Kanäle und die Unterstützungsfrist.
2. Ist eine App auf einem Kanal verfügbar, tippen Sie auf **Nachweis hinzufügen** und geben ihre **Kompatibilitätsnummer**, den **Kanal**, **Verfügbar seit** (spätestens heute, in UTC gezählt) und den **Beleg** ein: einen Store-Eintrag, eine Release-Seite oder einen ausgelieferten Commit.
3. Unter jeder Kompatibilitätsnummer, die neueste zuerst, lesen Sie ihre Nachweise und entweder *Frühestes Anheben der Untergrenze* mit seinem Datum oder *Noch nicht fällig* mit den zugesagten Kanälen, die keinen Nachweis dieser oder einer neueren Nummer haben.
4. Um einen Nachweis richtigzustellen, tippen Sie bei ihm auf **Berichtigen**: Dasselbe Formular, mit seiner Nummer und seinem Kanal, erfasst einen neuen Nachweis, der den berichtigten nennt.

**Gut zu wissen**

- Nur der Plattformbetreiber liest und erfasst die Nachweise.
- Das früheste Anheben ist der Tag, an dem eine App dieser oder einer neueren Nummer auf dem letzten zugesagten Kanal verfügbar wurde, plus die Unterstützungsfrist.
- Ein Nachweis wird nie geändert oder gelöscht. Von den Nachweisen einer Nummer und eines Kanals zählt der späteste Tag, eine Berichtigung zieht das Anheben also nie vor.
- Die zugesagten Kanäle sind die Einstellungen **Technisches** unter **Plattform-Einstellungen (Standardwerte)**. Ist keiner zugesagt, wird kein Tag berechnet und eine Migration, die die Untergrenze anhebt, immer abgelehnt.

**Siehe auch:** [Eine neue Version veröffentlichen: zuerst der Server](help:user.advanced.releases)

<!-- anchor: user.advanced.assistants -->
### Assistenten: was sie sind

**Zielgruppe:** Alle

Ein KI-Assistent wie Claude oder ChatGPT kann in DesKilo Dinge für Sie nachsehen und buchen. Er handelt als Sie, nur in den Workspaces und für die Aktionen, die Sie freigeben.

<p><img src="images/user-advanced-assistants-policy.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie die [Assistenten](app:/assistants). **Wo Sie hier stehen** listet, was für Sie noch fehlt: **Anmeldung mit Google**, **Identität für Assistenten**, **Freigabe der Datenbank**, **Angebot des Arbeitsbereichs**, **Ihre Rolle**, **Ihre Zustimmung**, **Server**.
2. Arbeiten Sie die Liste ab; jede Zeile sagt, wer den nächsten Schritt tut.

**Gut zu wissen**

- Mehrere Personen wirken mit: Sie, die Inhaberin oder ein Administrator des Workspace, eine Datenbankadministratorin und der Betreiber der Installation. Keine einzelne Person kann alles öffnen.
- Das Einschalten von Assistenten gibt für sich allein niemandem etwas.
- Unter **Verbundene Assistenten** sehen Sie, was verbunden ist, und können es **Trennen**. **Ihre Nutzung durch Assistenten heute** zählt **Anfragen**, **Abgelehnt**, **Ausgeführt** und **Wartet auf Validierung**.

**Siehe auch:** [Einen Assistenten verbinden](help:user.advanced.assistants-connect)

<!-- anchor: user.advanced.assistants-connect -->
### Einen Assistenten verbinden

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie möchten, dass Ihr Assistent mit Ihren eigenen Buchungen und Ihrem Konto arbeitet.

**Schritte**

1. Öffnen Sie [Einen Assistenten verbinden](app:/assistants/connect). Unter **Bevor Sie verbinden** sollte jede Zeile **Erledigt** sagen.
2. Wählen Sie unter **Welchen Assistenten verwenden Sie?** **Claude**, **Claude Code**, **ChatGPT**, **Cursor**, **VS Code** oder **Andere**. Kopieren Sie **Ihre DesKilo-Adresse für Assistenten** dort hinein, wie die Schritte zeigen.
3. Melden Sie sich an, wenn der Assistent fragt, und wählen Sie dann diesen Workspace und was der Assistent dort tun darf.
4. Tippen Sie auf **Verbindung testen** und fragen Sie Ihren Assistenten: „Was sind mit DesKilo meine Buchungen diese Woche?“

**Gut zu wissen**

- Der Assistent selbst bittet Sie, den Workspace und jede Art von Vorgang freizugeben; nichts wird für Sie entschieden.
- Zum Verbinden braucht der Workspace die Funktion **MCP-Schnittstelle**. Ist sie aus, schickt der Bildschirm Sie zu den Assistenten.
- Es klappt nicht? **Verbindung testen** sagt, worauf noch gewartet wird.
- **Trennen** entfernt den Assistenten aus jedem Workspace dieser Datenbank. Was er schon gelesen hat, wird nicht zurückgenommen.
- Bietet Ihr Unternehmen Kurse oder Termine an, kann Ihr Assistent sie auflisten, einen für Sie buchen (oder Sie auf die Warteliste setzen), Ihre Buchung stornieren und Ihre Buchungen und Karten auflisten. Er handelt nur für Sie, nach denselben Regeln wie die App: Ein noch nicht geöffneter Kurs, ein voller Kurs ohne Warteliste oder ein Kurs, den nichts von Ihrem Guthaben bezahlt, wird mit Begründung abgelehnt. Nimmt ein Kurs Teilnehmer auf Anfrage auf, kann Ihr Assistent Ihre Anfrage senden, auf Wunsch mit einer kurzen Nachricht, und sie zurückziehen, solange sie wartet; nur der Betrieb nimmt sie an oder lehnt sie ab, nie ein Assistent.
- Dürfen Sie die Teilnehmerliste lesen oder Personen einchecken, kann Ihr Assistent das auch für Sie tun: die Kurse und Termine Ihres Tages auflisten, sehen, wer für einen Kurs gebucht ist, eine Person einchecken, eine Person als nicht erschienen markieren und eine Person ohne Buchung hinzufügen. Buchen Sie Termine für Kunden, kann er einen Ihrer Kunden nach Namen suchen und einen Termin für ihn buchen. Er verlangt dieselben Rechte wie die App und nennt dieselben Gründe, wenn er ablehnt. Ein neuer Kunde wird erst angelegt, nachdem Sie ihn in der App bestätigt haben. Wenn Sie Räume reservieren, kann er einen für Sie reservieren, für den Betrieb oder für Ihre eigene Arbeit, sobald Sie es in der App bestätigen.

**Siehe auch:** [Freigaben](help:user.advanced.assistants-approve)

<!-- anchor: user.advanced.assistants-approve -->
### Freigaben und Bestätigungen für Assistenten

**Zielgruppe:** Inhaber · Betreiber:in

Assistenten werden in Schichten freigegeben, damit eine Person nicht allein einen einschalten kann.

**Schritte**

1. Der Inhaber des Workspace (oder wer die Integrationen verwaltet) öffnet die [Assistenten-Einrichtung](app:/settings/assistant-setup) und arbeitet sie ab: **Assistenten für diesen Arbeitsbereich einschalten**, **Festlegen, was Assistenten dürfen**.
2. Jedes Mitglied fragt einmal: **Freigabe anfragen**. Eine Datenbankadministratorin entscheidet in den [Assistenten-Freigaben](app:/database/assistant-approvals) mit **Freigeben** oder **Ablehnen**.
3. Der Betreiber der Installation öffnet [Installation: Assistenten](app:/installation/assistants) und tippt auf **Für alle Arbeitsbereiche einschalten**. Die Seite listet außerdem **Datenbankadministratoren** und **Assistenten-Clients**, jeweils **Freigegeben**, **Gesperrt** oder **Wartet auf Freigabe**.
4. Sendet ein Assistent eine Anfrage mit großer Tragweite, werden Sie gefragt: **Anfrage eines Assistenten bestätigen**. **Bestätigen** lässt ihn genau diese Anfrage einmal senden; **Ablehnen** tut nichts.

**Gut zu wissen**

- Freigaben und die Änderungen der Installation brauchen Ihren zweiten Faktor.
- Die Freigabe läuft ab; der Bildschirm nennt die verbleibenden Tage, und Sie fragen erneut an.
- Eine bestätigte Anfrage folgt weiterhin den Validierungsregeln des Workspace.
- Gibt es keine andere Datenbankadministratorin, gibt der Betreiber den Zugang mit einer Begründung für bis zu 30 Tage frei.
- Unter **Adresse des Aufrufers** gibt der Betreiber an, welcher Anfrage-Header die Adresse eines Besuchers der Verfügbarkeitssuche nennt: **Hinter Cloudflare**, **Eigener Proxy** oder **Keiner**. Das Limit pro Besucher liest nur diesen Header; mit **Keiner** gilt nur die Obergrenze jedes Unternehmens.

**Siehe auch:** [Was Assistenten dürfen](help:user.advanced.assistants-policy)

<!-- anchor: user.advanced.assistants-policy -->
### Was Assistenten in einem Workspace dürfen

**Zielgruppe:** Inhaber · Administrator:in

Sie entscheiden, welche Dienste ein Workspace Assistenten anbietet.

**Schritte**

1. Öffnen Sie den [Assistentenzugriff](app:/settings/assistants).
2. Schalten Sie **Assistentendienste anbieten** ein.
3. Wählen Sie unter **Daten, auf die ein Assistent zugreifen darf** **Nur eigene Daten** oder **Ganzer Arbeitsbereich**.
4. Haken Sie die Vorgänge an, in Gruppen: **Eigene Buchungen und Konto**, **Finanzen**, **Mitgliedschaftsanfragen**, **Freigaben**, **Einrichtung des Raums**, **Kurse, Termine und Kunden**.
5. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Die Vorgänge lauten etwa „Freie Plätze ansehen“, „Einen Platz für Sie buchen“, „Sie einchecken“ oder „Ihre noch nicht begonnenen Buchungen stornieren“.
- Assistenten erhalten reduzierte Antworten. Mit den **Optionalen Angaben** erlauben Sie mehr; jede Person entscheidet dennoch selbst.
- Bereits verbundene Assistenten erhalten neue Dienste erst, wenn jede Person erneut freigibt.
- Schalten Sie zuerst die Funktion **MCP-Schnittstelle** unter [Funktionen](app:/features) ein. Sie ist standardmäßig aus.
- Das ist für Personen mit der Integrations-Berechtigung; Inhaber haben sie immer.

**Siehe auch:** [Ein Funktionsschalter](help:user.features.switch)

<!-- anchor: user.advanced.error-reports -->
### Fehlerberichte

**Zielgruppe:** Betreiber:in

Sie betreiben die Installation und möchten sehen, was in den angemeldeten Apps schiefgegangen ist.

<!-- image: user-advanced-error-reports -->

**Schritte**

1. Öffnen Sie [Installation: Assistenten](app:/installation/assistants).
2. Tippen Sie auf **Fehlerberichte**. Die neuesten stehen oben.
3. Tippen Sie auf einen Bericht, um seinen von der App geschwärzten Stack zu lesen. **Ältere Berichte** liest die nächsten.

**Gut zu wissen**

- Über einem Bericht steht der Name, den das Programm dem fehlgeschlagenen Teil gibt; eine ältere App sendet keinen, dann steht dort die Art des Fehlers. Darunter stehen die Art des Fehlers und die Stelle in der App, die App-Version, die Plattform, die Zeit und sein Code. Er enthält nie, was eine Person eingegeben hat, eine E-Mail-Adresse, den Namen einer Person oder einen Schlüssel.
- **Nummer suchen** zeigt den Bericht zu der Nummer, die Ihnen jemand vorgelesen hat. Derselbe Fehler innerhalb einer Stunde sendet einen Bericht und behält seine Nummer. Gibt es keinen Bericht, hat die Person die Berichte ausgeschaltet, nutzt eine ältere App, oder der Bericht wird nicht mehr aufbewahrt. Hat eine Serverfunktion versagt, steht die Zeile auch in deren Protokoll: Die Kennung der Anfrage beginnt dort mit der Nummer.
- Nur der Betreiber der Installation liest sie; die Unternehmen der Installation sehen sie nie.
- In den Einstellungen legen **Fehlerberichte pro Person und Stunde**, **Größter Fehlerbericht** und **Fehlerberichte aufbewahren für** fest, wie viele ankommen, wie groß und wie lange. Jede Person kann Berichte auf ihrem Gerät ausschalten.

**Siehe auch:** [Fehlerberichte senden](help:user.privacy.error-reports)

<!-- anchor: user.advanced.diagnostics -->
### Diagnose

**Zielgruppe:** Betreiber:in

Sie betreiben die Installation und möchten an einer Stelle sehen, was in den Apps schiefging und wo die Zeit jedes Formulars bleibt.

**Schritte**

1. Öffnen Sie **Orte**. Als Betreiber der Installation sehen Sie **Diagnose** neben **Betrieb gründen**.
2. **Fehler** listet die Fehlerberichte, die neuesten zuerst, wie unter Fehlerberichte.
3. **Leistung** listet die im gewählten Zeitraum (letzter Tag, letzte Woche oder letzte zwei Wochen) geöffneten Formulare, die langsamsten zuerst: wie oft jedes geöffnet wurde, wie lange es meist zum Anzeigen brauchte und wie lange die langsamen Öffnungen dauerten.
4. Tippen Sie auf ein Formular, um zu sehen, wo seine Zeit blieb: die geladenen Daten, die Serveraufrufe, Aufgaben wie ein PDF und die langsamen Bilder, jeweils mit Summe, langsamem Fall und längstem Wert, dann die längsten Wartezeiten des Formulars.
5. **Betriebe** zeigt, wie voll der Server ist: wie viele Betriebe er hat und wie viele er aufnimmt, die Größe der Datenbank, die Personen mit einem Konto und die größten Tabellen. **Grenze ändern** legt die Zahl fest und schließt oder öffnet den Server mit **Neue Betriebe aufnehmen**. Dafür brauchen Sie Ihren zweiten Faktor. Darunter nennt **Andere Server, mit denen dieser Server arbeitet** die Server, mit deren Unternehmen sich die hiesigen verbinden dürfen: **Server hinzufügen** und **Server entfernen** ändern die Liste. **Beispiele für Besucher** lässt jeden sich in erfundenen Betrieben umsehen: [Besuchern erfundene Betriebe zeigen](help:user.advanced.visitors).
6. **Aufträge** zeigt, was der Server von selbst erledigt, wann jeder Auftrag zuletzt lief und was hängt: [Die Aufträge der Installation](help:user.advanced.jobs).

**Gut zu wissen**

- Zeiten kommen nur von Unternehmen, die **Formularzeiten** eingeschaltet haben, und nur von Personen, deren Datenschutz-Schalter Fehlerberichte erlaubt.
- Eine Zeit nennt das Formular nach seinem Adressmuster und das, worauf es wartete, nach seinem Namen, nie eine Kennung, eine Eingabe, eine E-Mail-Adresse oder einen Namen; die Installation bereinigt sie vor dem Speichern noch einmal.
- In den Einstellungen legen **Formularzeiten pro Person und Stunde**, **Kürzeste gespeicherte Formularzeit**, **Formularzeiten aufbewahren** und **Formularzeiten pro Sendung** fest, wie viele ankommen und wie lange.
- Ein Server nimmt 50 Betriebe auf, bis Sie die Zahl ändern; ein Betrieb und seine Testkopie zählen als einer. Sie erhalten einen Hinweis bei 80 Prozent und wenn der Server voll ist. Eine kleinere Zahl oder ein geschlossener Server hält nur neue Betriebe ab: Die vorhandenen laufen weiter.

**Siehe auch:** [Fehlerberichte](help:user.advanced.error-reports)

<!-- anchor: user.advanced.jobs -->
### Die Aufträge der Installation

**Zielgruppe:** Betreiber:in

Ihr Server erledigt einen Teil der Arbeit von selbst, zu festen Zeiten: Zahlungserinnerungen, fällige Rechnungen, freie Kursplätze für die Warteliste. Sie möchten sehen, dass er es tut, und wissen, was zu tun ist, wenn nicht.

**Schritte**

1. Öffnen Sie **Diagnose**, dann **Aufträge**. Was jemand ansehen muss, steht unter **Bitte ansehen**, das Übrige unter **Nichts zu tun**. Jeder Auftrag sagt, was er tut, wann er zuletzt lief und, wo er mitzählt, wie viel er erledigt hat. Ein Testbetrieb, dessen gewähltes Datum an einem Tag hängen bleibt, steht darüber; tippen Sie darauf, um seine Seite des Datums zu öffnen.
2. Suchen Sie in dieser Tabelle, was beim Auftrag steht:

| Was dort steht | Was es bedeutet | Was Sie tun |
|---|---|---|
| **Dieser Server erledigt nichts von selbst** | Die Datenbank hat keinen Zeitplaner, also den Teil, der die Aufträge zu ihrer Zeit startet. Er heißt pg_cron. | Schalten Sie ihn ein (Schritt 3) und tragen Sie die Aufträge ein (Schritt 4). |
| **Nicht eingeplant** | Der Zeitplaner kennt diesen Auftrag nicht, etwa weil er erst nach dem Einrichten des Servers eingeschaltet wurde. | Tragen Sie die fehlenden Aufträge ein (Schritt 4). |
| **Im Zeitplaner ausgeschaltet** | Jemand hat den Auftrag angehalten. | Schalten Sie ihn wieder ein (Schritt 5), außer es ist gewollt. |
| **Überfällig** | Doppelt so lange wie zwischen zwei Läufen hat keiner begonnen. | Ein einzelner Auftrag: Vielleicht dauert ein langer Lauf noch an, sehen Sie eine Stunde später wieder nach. Mehrere Aufträge: Der Zeitplaner steht still, starten Sie die Datenbank in ihrer Verwaltung neu. |
| **ist gescheitert und hat alles zurückgenommen** | Der letzte Lauf brach ab, und nichts, was er begonnen hatte, blieb bestehen. | Der nächste Lauf versucht es erneut. Scheitert auch er, lesen Sie das Protokoll der Datenbank zur angezeigten Zeit (Supabase-Dashboard, Logs, Postgres): Dort steht der ganze Fehler. |
| **hängt** oder **hängen** | Alles andere hat der Auftrag erledigt. Diese Einträge versucht er bei jedem Lauf erneut. | Tippen Sie auf den Auftrag: Jeder Eintrag zeigt seine Art, den Grund und eine Kennung zum Kopieren. Sagen Sie dem Betrieb, was zu berichtigen ist. Verweist der Grund auf das Protokoll, sehen Sie dort zur Zeit des letzten Laufs nach. |
| **Die Serverfunktion dieses Auftrags ist zuletzt am … fehlgeschlagen** | Der Zeitplaner hat die Arbeit übergeben, und die Funktion auf Ihrem Server hat mit einem Fehler geantwortet. | Der nächste Lauf versucht es erneut. Rückt die Zeit mit jedem Lauf weiter, öffnen Sie das Protokoll der Serverfunktionen (Supabase-Dashboard, Edge Functions, Logs) und suchen Sie die Nummer: Die Kennung der Anfrage beginnt mit ihr. |
| **Auf diesem Server nicht eingerichtet** | Der Auftrag ruft eine Funktion Ihres Servers auf, und deren Adresse oder Geheimnis fehlt. Das ist kein Fehler, solange niemand sie nutzt. | Um sie zu nutzen, folgen Sie [den Schritten für Betreiber](https://github.com/fdittgen-png/deskilo/blob/master/docs/guides/OPERATIONS.md#the-jobs-of-the-installation) (auf Englisch). |

3. So schalten Sie den Zeitplaner ein: Supabase-Dashboard, Database, Extensions, pg_cron. Jedes Supabase-Projekt hat ihn. Auf einem eigenen Postgres-Server muss pg_cron zuerst installiert sein und mit dem Server starten. Die nächsten Läufe erledigen dann, was fällig ist: Erinnerungen und Rechnungen, die gewartet haben, gehen hinaus.
4. Um die fehlenden Aufträge einzutragen, führen Sie dies im SQL-Editor aus. Vorhandene Aufträge bleiben, wie sie sind: `select cron.schedule(j.job, j.schedule, j.command) from public.scheduled_jobs() j where not exists (select 1 from cron.job c where c.jobname = j.job);`
5. Um angehaltene Aufträge wieder einzuschalten, führen Sie dies im SQL-Editor aus: `select cron.alter_job(jobid, active := true) from cron.job where jobname like 'deskilo-%' and not active;`

**Gut zu wissen**

- Die Seite nennt keinen Betrieb und keine Person, nur Kennungen. Der Server verweigert sie allen außer seinem Betreiber.
- Ohne Zeitplaner geschieht ein Teil der Arbeit, wenn jemand die Finanzen öffnet; beim Auftrag steht dann **Geschieht, wenn jemand die Finanzen öffnet**. Die anderen warten.
- **Dateien gefunden, nichts gelöscht** ist kein Fehler: Das Aufräumen meldet nur die Dateien, die zu keiner Rechnung gehören.
- Ein Auftrag mit einem technischen Namen statt eines Satzes kommt von einem Server, der neuer ist als Ihre App. Aktualisieren Sie die App.
- Die Prüfung des Servers meldet dasselbe: **Sicherheitsprüfung starten** in der App oder `dart run tool/instance.dart doctor` in einem Terminal.

**Siehe auch:** [Diagnose](help:user.advanced.diagnostics) · [Wer macht was](help:setup.before.who)

<!-- anchor: user.advanced.visitors -->
### Besuchern erfundene Betriebe zeigen

**Zielgruppe:** Betreiber:in

Wer überlegt, DesKilo zu nutzen, möchte einen Betrieb bei der Arbeit sehen, bevor er ein Konto eröffnet. Sie können jeden in erfundenen Betrieben auf Ihrem Server umsehen lassen. Besucher sehen jede Seite, als Inhaber oder als Mitglied, und können nichts ändern.

**Schritte**

1. Legen Sie die Betriebe als Testbetriebe an, nur mit erfundenen Personen. Jede E-Mail-Adresse darin muss auf `.example`, `.test` oder `.invalid` enden oder auf `example.com`, `example.net` oder `example.org`. Einen Betrieb mit einer anderen Adresse lehnt der Server ab und sagt, wo sie steht.
2. Schreiben Sie die Datei des Szenarios. Sie nennt die Betriebe, sagt in bis zu fünf Sprachen, was jeder tut, und enthält das Land, die Währung, die Zeitzone und die Tage. Beginnen Sie mit [diesem Beispiel](https://github.com/fdittgen-png/deskilo/blob/master/docs/examples/island-harbour.scenario.json); [die Schritte für Betreiber](https://github.com/fdittgen-png/deskilo/blob/master/docs/guides/OPERATIONS.md#examples-for-visitors) erklären jede Zeile (auf Englisch).
3. Öffnen Sie **Diagnose**, dann **Betriebe**. Drücken Sie unter **Beispiele für Besucher** auf **Szenario laden** und wählen Sie die Datei.
4. Legen Sie unter **In Ruhe** jeden Betrieb zur Ruhe, mit **Ein anderer Grund**. Er muss so heißen wie in der Datei.
5. Drücken Sie unter **Könnten gezeigt werden** bei dem Betrieb auf **Besuchern zeigen**, lesen Sie, was das bedeutet, und bestätigen Sie.
6. Sehen Sie sich den Eintrag des Betriebs an. **Für Besucher offen seit** und ein Tag: Besucher kommen hinein. **Noch geschlossen**: Er hat mit einem Betrieb zu tun, der nicht gezeigt wird, und eine Rechnung würde ihn nennen. Zeigen Sie auch die dort genannten Betriebe.

**Gut zu wissen**

- **Wegnehmen** schließt einen Betrieb sofort, auch für Besucher, die gerade darin sind. Er ruht weiter, und Sie können ihn wieder zeigen.
- Um in einem Betrieb etwas zu ändern, wecken Sie ihn unter **In Ruhe**. Damit ist er den Besuchern weggenommen. Legen Sie ihn danach wieder zur Ruhe und zeigen Sie ihn neu.
- Unter **Besucher** lesen Sie, wie viele an jedem der letzten Tage kamen. Der Server behält keine Adresse von ihnen.
- In den Einstellungen halten **Besuche der Beispiele je Tag**, **Besuche der Beispiele je Besucher und Tag**, **Minuten, die ein Besuch der Beispiele dauert** und **Abrufe von Besuchern, die zugleich beantwortet werden** den Server für Ihre Betriebe schnell. Bei 0 Besuchen je Tag kommt niemand hinein. **Suchmaschinen dürfen die Beispiele aufführen** ist aus, bis Sie es einschalten.
- Wer den Server betreibt, kann nicht der Inhaber oder das Mitglied sein, durch dessen Augen Besucher sehen.
- Wer auf Ihrem Server angemeldet ist, findet die Beispiele auch im Bereich Ich, unter [Meine Orte](app:/me/spaces).

**Siehe auch:** [Diagnose](help:user.advanced.diagnostics)

<!-- anchor: user.advanced.recorder -->
### Der Aufgabenrekorder und geführte Touren

**Zielgruppe:** Alle

Sie möchten jemandem zeigen, wie eine Aufgabe geht, oder es selbst gezeigt bekommen. Zeichnen Sie die Aufgabe einmal auf, machen Sie daraus eine Anleitung und folgen Sie ihr Schritt für Schritt in der echten App.

<p><img src="images/user-advanced-wizard.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie den [Aufgaben-Assistenten](app:/task-wizard): im Menü auf einem breiten Bildschirm oder unter **Hilfe** in [Privatsphäre und Konto](app:/me/account).
2. **Anleitungen** enthält Ihre eigenen Anleitungen und die mitgelieferten, etwa **Einen Platz buchen**.
3. **Aufzeichnungen** listet die Aufgaben, die Sie aufgezeichnet haben, und **Eine Aufgabe aufzeichnen** startet eine neue.
4. **Werkzeuge** öffnet eine Aufgabendatei ohne Konto.

**Gut zu wissen**

- Alles bleibt auf Ihrem Gerät, bis Sie es exportieren.
- Der Aufgabenrekorder ist eine Funktion (**Aufgabenrekorder**). Ist sie aus, erscheint der Aufgaben-Assistent nicht in den Menüs.
- Zum Aufzeichnen oder zum Befolgen einer Anleitung müssen Sie angemeldet sein.

**Siehe auch:** [Eine Aufgabe aufzeichnen](help:user.advanced.recorder-record) · [Einer Anleitung folgen](help:user.advanced.guide-play)

<!-- anchor: user.advanced.recorder-record -->
### Eine Aufgabe aufzeichnen

**Zielgruppe:** Alle

Sie möchten festhalten, was Sie tun, damit daraus ein Dokument oder eine Anleitung werden kann.

<p><img src="images/user-advanced-record.de.jpg" width="280"></p>

**Schritte**

1. Lesen Sie im [Aufgabenrekorder](app:/task-recorder) **Bevor Sie aufzeichnen**.
2. Tippen Sie auf **Aufzeichnung starten**.
3. Erledigen Sie die Aufgabe wie gewohnt, auf einem beliebigen Bildschirm des Space oder von [Ich](app:/me).
4. Nutzen Sie die Leiste mit der Anzeige **Aufzeichnung läuft**, um zu **Pausieren**, **Fortsetzen**, eine **Notiz hinzufügen** oder zu **Beenden**.

**Gut zu wissen**

- Eine Aufzeichnung dauert bis zu 500 Schritte oder 30 Minuten und wird nach 30 Tagen vom Gerät gelöscht. Eine exportierte Datei bleibt dort, wo Sie sie gespeichert haben. Gelöscht wird beim nächsten Start der App, nicht beim Ansehen der Liste. Eine nicht lesbare Aufzeichnung bleibt in der Liste, bis Sie sie löschen.
- Jeder Schritt nennt den Bildschirm, die Aktion und was die App geantwortet hat, etwa **Gebucht** oder **Abgelehnt**.
- Anmeldung, Zahlung, Nachrichten und andere geschützte Bildschirme hinterlassen nur eine Markierung.
- Wechseln Sie zu einem anderen Konto oder Workspace, endet die Aufzeichnung.
- Auch die Seite eines einzelnen Angebots, einer Bestellung, eines Artikels oder einer Rechnung wird aufgenommen. Die Aufnahme sagt, dass ein Angebot offen war, nie welches.

**Siehe auch:** [Datenschutz der Aufzeichnungen](help:user.advanced.recorder-privacy)

<!-- anchor: user.advanced.recorder-review -->
### Eine Aufzeichnung prüfen, bearbeiten und exportieren

**Zielgruppe:** Alle

Sie möchten prüfen, was erfasst wurde, bevor Sie es teilen.

**Schritte**

1. Tippen Sie im [Aufgaben-Assistenten](app:/task-wizard) unter **Aufzeichnungen** auf eine Aufzeichnung.
2. Lesen Sie die Schritte. Tippen Sie bei jedem Schritt, den Sie nicht wollen, auf **Vom Export ausnehmen**; **Wieder aufnehmen** holt ihn zurück.
3. Sehen Sie sich **Was die Datei enthalten wird** an.
4. Wählen Sie **Datei exportieren**, **Aufgabenpaket exportieren** oder **Als Word-Dokument exportieren**.

**Gut zu wissen**

- Das Ausnehmen eines Schritts ändert nur den Export. Die Aufzeichnung auf dem Gerät bleibt unverändert.
- Um eine Datei von jemand anderem zu lesen, nutzen Sie **Aufgabendatei öffnen** in der [Aufgaben-Werkbank](app:/task-workbench). Nichts wird hochgeladen, und es ist kein Konto nötig.
- Eine beschädigte Datei oder eine Datei, die eine neuere Version erstellt hat, wird mit einer klaren Meldung abgelehnt.
- **Von diesem Gerät löschen** entfernt die Aufzeichnung; exportierte Dateien bleiben unberührt.

**Siehe auch:** [Eine Anleitung erstellen](help:user.advanced.guide-make)

<!-- anchor: user.advanced.guide-make -->
### Aus einer Aufzeichnung eine Anleitung erstellen

**Zielgruppe:** Alle

Sie möchten, dass andere einer Aufgabe folgen können, die Sie aufgezeichnet haben.

**Schritte**

1. Tippen Sie im [Aufgaben-Assistenten](app:/task-wizard) neben einer Aufzeichnung auf **Anleitung erstellen**. Oder wählen Sie **Anleitung hinzufügen** → **Aus einer meiner Aufzeichnungen** oder **Aus einer Aufgabendatei oder einem Paket**.
2. Prüfen Sie den Entwurf. Jeder Schritt ist so geschrieben, wie die lesende Person ihn sehen wird.
3. Geben Sie ihr unter **Name der Anleitung** einen Namen.
4. Tippen Sie auf **Zu meinen Anleitungen hinzufügen**.

**Gut zu wissen**

- Die Anleitung wird auf Ihrem Gerät unter **Anleitungen** aufbewahrt. Eine Anleitung lässt sich bearbeiten oder löschen: **Diese Anleitung löschen** lässt ihre Aufzeichnung unberührt.
- Eine Anleitung nimmt höchstens 100 Schritte auf. Hat die Aufnahme mehr, nennt die App die Zahl und Sie wählen unter **Schritte auswählen** aus, welche hineinkommen. Die Aufnahme behält alle.
- Wurde etwas abgelehnt und Sie haben es wiederholt, verlangt die Anleitung es nur einmal.
- Ein Schritt, der bucht, wartet auf die echte Antwort. Für die lesende Person wird nichts erledigt.
- **Leitfaden speichern** schreibt sie in eine Datei, die Sie weitergeben können.

**Siehe auch:** [Eine Anleitung bearbeiten](help:user.advanced.guide-edit)

<!-- anchor: user.advanced.guide-play -->
### Einer Anleitung folgen

**Zielgruppe:** Alle

Sie möchten auf den echten Bildschirmen durch eine Aufgabe geführt werden.

**Schritte**

1. Tippen Sie im [Aufgaben-Assistenten](app:/task-wizard) neben einer der Anleitungen auf **Anleitung starten**.
2. Ein Fenster zeigt Schritt 1 von … und was zu tun ist, zum Beispiel „Tippen Sie auf ‚Reservieren‘.“ oder „Füllen Sie ‚…‘ aus und verlassen Sie dann das Feld.“
3. Tippen Sie auf **Öffnen und hervorheben**, um zum richtigen Bildschirm zu gelangen und das markierte Bedienelement zu sehen.
4. Führen Sie den Schritt selbst aus. Die Anleitung bemerkt es und geht weiter. Bei einem Leseschritt tippen Sie auf **Erledigt**.

**Gut zu wissen**

- Nutzen Sie **Zurück** und **Überspringen** und öffnen Sie **Alle Schritte**, um jeden als **Offen**, **Wartet**, **Erledigt**, **Bestätigt** oder **Übersprungen** zu sehen.
- Ein freiwilliger Schritt bietet **Überspringen** an, jeder andere **Ohne diesen Schritt weiter**. Sie dürfen in anderer Reihenfolge arbeiten: Was die Anleitung nicht gesehen hat, heißt **Nicht gesehen**, und am Ende steht, wie viele Schritte ausgelassen wurden.
- Ein Schritt, der bucht, wartet auf die Antwort: **Auf das Ergebnis wird gewartet …**. Wird er abgelehnt, sagt die Anleitung, was Sie versuchen können; kam keine Antwort, bittet sie Sie, vor einem neuen Versuch nachzusehen.
- Ein Schritt an einem einzelnen Eintrag bittet Sie, ihn zu öffnen, zum Beispiel „Öffnen Sie das gemeinte Angebot.“; seine Schaltfläche öffnet die Liste. Ist er offen, bleibt die Anleitung dort.
- Haben Sie etwas eingegeben und nicht gespeichert, fragt die Anleitung, bevor sie eine andere Seite öffnet.
- **Anleitung beenden** beendet sie. Nichts wird rückgängig gemacht.
- Die Anleitung gehört zu dem Workspace, in dem Sie dort den ersten Schritt getan haben. In einem anderen pausiert sie und nennt beide; gehen Sie zurück und tippen Sie auf **Fortsetzen**. Sie pausiert auch, wenn sich das Konto ändert oder der Aufgabenrekorder ausgeschaltet wird.

**Siehe auch:** [Das Kreismenü](help:user.advanced.guide-circle)

<!-- anchor: user.advanced.guide-circle -->
### Das Kreismenü

**Zielgruppe:** Alle

Sie brauchen den ganzen Bildschirm zum Arbeiten, möchten die Anleitung aber in der Nähe haben. Verkleinern Sie sie.

**Schritte**

1. Tippen Sie im Anleitungsfenster auf **Anleitung verkleinern**. Sie schrumpft zu einem kleinen Kreis.
2. Tippen Sie auf den Kreis für ein Menü: Anleitung anzeigen (Schritt … von …), **Öffnen und hervorheben**, eine Schaltfläche zur Seite des Schritts, **Erledigt**, **Überspringen**, **Zurück**, **Fortsetzen** und **Anleitung beenden**.
3. Wählen Sie „Anleitung anzeigen“, um das Fenster wieder zu öffnen.

**Gut zu wissen**

- Das Menü bietet nur an, was jetzt sinnvoll ist: **Fortsetzen** nur, solange pausiert ist, **Erledigt** nur bei einem Leseschritt.
- **Schließen** am Fenster blendet es aus; die Anleitung selbst bleibt, wo sie war.
- „Öffnen und hervorheben“ führt Sie zur Seite des Schritts und zeigt auf das Bedienelement; die Seiten-Schaltfläche führt Sie nur zur Seite.

**Siehe auch:** [Einer Anleitung folgen](help:user.advanced.guide-play)

<!-- anchor: user.advanced.guide-edit -->
### Eine Anleitung bearbeiten oder reparieren

**Zielgruppe:** Alle

Eine Anleitung liest sich schlecht, oder ein Schritt zeigt auf die falsche Seite. Beheben Sie es im Entwurf.

**Schritte**

1. Tippen Sie im [Aufgaben-Assistenten](app:/task-wizard) neben Ihrer Anleitung auf **Bearbeiten**.
2. Tippen Sie bei einem Schritt auf **Text schreiben** und geben Sie Ihren eigenen Text ein.
3. Wählen Sie unter **Ziel des Schritts** die Seite, auf die sich der Schritt bezieht. Tippen Sie zum Prüfen auf **Öffnen und hervorheben**.
4. Mit den Schaltflächen am Schritt verschieben Sie ihn nach oben oder unten, fügen darunter eine Notiz hinzu, verbinden ihn mit dem nächsten Schritt oder löschen ihn. Unter **Wenn es abgelehnt wird** schreiben Sie, was dann zu tun ist. **Rückgängig** nimmt die letzte Änderung zurück.
5. Schalten Sie **Darf übersprungen werden** bei einem Schritt ein, der optional ist.
6. Tippen Sie auf **Änderungen speichern**.

**Gut zu wissen**

- Beim Verlassen mit Änderungen wird zuerst gefragt. Wenn Sie die Anleitung starten oder einen Schritt ansehen, bleiben Ihre Änderungen erhalten: der [Aufgaben-Assistent](app:/task-wizard) führt sie unter **Noch nicht gespeichert**. Beim Schließen der App gehen sie verloren; speichern Sie sie am Ende.
- Ein Schritt mit der Kennzeichnung **Eine noch zu schreibende Anweisung** braucht Ihre Worte. **Ein Schritt, den der Rekorder nicht beschreiben kann** und **Diesen Schritt selbst ausführen** erledigt die lesende Person.
- Schritte auf geschützten Bildschirmen, etwa bei der Zahlung, bitten die lesende Person, sie allein auszuführen.
- Sie können eine Anleitung nicht ein Ergebnis erwarten lassen, das ihre Aktion nicht hat; dieser Teil ist fest.
- Eine Anleitung, die Schritte nennt, die diese Version nicht kennt, kann gelesen, aber nicht befolgt werden.

**Siehe auch:** [Eine Anleitung erstellen](help:user.advanced.guide-make)

<!-- anchor: user.advanced.recorder-privacy -->
### Was eine Aufzeichnung behält

**Zielgruppe:** Alle

Sie möchten genau wissen, was nichts zurücklässt.

**Schritte**

1. Öffnen Sie den [Aufgabenrekorder](app:/task-recorder).
2. Lesen Sie **Bevor Sie aufzeichnen**.
3. Lassen Sie **Werte erfassen (für Fehlerberichte)** aus, es sei denn, ein Entwickler hat darum gebeten.

**Gut zu wissen**

- Normalerweise behält eine Aufzeichnung nie, was Sie eintippen, Namen, Beträge, Nachrichten, Codes oder Passwörter.
- Ist das Erfassen von Werten an, behält sie auch, was Sie eintippen und wählen, damit ein Entwickler ein Problem nachstellen kann. Passwörter, Zahlungsdaten, E-Mail-Adressen und Telefonnummern werden trotzdem nie behalten. Beim Exportieren erscheint die Frage **Diese Aufnahme enthält Werte**.
- Nichts wird hochgeladen: Sie entscheiden, was Sie exportieren.
- Teilen Sie eine Datei nur mit Personen, die sehen dürfen, was Sie eingegeben haben.

**Siehe auch:** [Eine Aufgabe aufzeichnen](help:user.advanced.recorder-record)

<!-- anchor: user.advanced.demo -->
### Der Demo-Workspace

**Zielgruppe:** Alle

Sie möchten sich umsehen, bevor Sie sich entscheiden. Die Demo ist ein erfundener Space, offen für alle, ohne Konto.

**Schritte**

1. Tippen Sie auf dem Anmeldebildschirm auf **Den Demobereich erkunden**.
2. Lesen Sie den kurzen Hinweis und tippen Sie dann auf **Loslegen**.
3. Tippen Sie oben in der Leiste auf **Ansicht als**: Die vier Blickwinkel klappen auf, **Inhaber**, **Administrator:in**, **Mitglied** und **Das Kiosk-Tablet**, der aktuelle markiert. Wählen Sie einen, um denselben Space durch ihn zu sehen.
4. Tippen Sie auf **Demo zurücksetzen** und bestätigen Sie, um sie wie am Anfang wiederherzustellen (was Sie dort getan haben, geht verloren), oder tippen Sie auf **Demo verlassen**.

**Gut zu wissen**

- Alles ist erfunden: Personen, Buchungen und Rechnungen. Nichts erreicht einen echten Workspace, und nichts verlässt Ihr Gerät.
- Ein Banner mit **Demo** steht auf jedem Bildschirm.
- Schließen Sie die App, wird die Sitzung vergessen.
- Das Angebot erscheint nur, wenn die Funktion **Der Demobereich** eingeschaltet ist.

**Siehe auch:** [Aufnahmemodus](help:user.advanced.filming)

<!-- anchor: user.advanced.filming -->
### Aufnahmemodus

**Zielgruppe:** Inhaber

Sie müssen Ihren echten Space zeigen — in einem Video, auf einem Bild oder in einem Vortrag —, ohne seine Mitglieder zu zeigen.

**Schritte**

1. Öffnen Sie die [Funktionen](app:/features) und suchen Sie **Aufnahmemodus**.
2. Schalten Sie ihn ein. Ein Banner mit **Aufnahmemodus — erfundene Personen** steht auf jedem Bildschirm.
3. Filmen Sie. Wenn Sie fertig sind, schalten Sie ihn wieder aus.

**Gut zu wissen**

- Jeder Name, jede E-Mail-Adresse, Telefonnummer, Anschrift und jedes Foto wird zu einer erfundenen Person, überall derselben. Der Plan, die Buchungen und die Zahlen bleiben echt.
- Solange er an ist, lassen sich Identitätsformulare nicht speichern, damit erfundene Angaben keine echten überschreiben.
- Er kann nicht verbergen, was jemand getippt hat, etwa eine Nachricht oder eine Platzbezeichnung. Lesen Sie den Bildschirm, bevor Sie filmen.
- Für ein Bild, das nicht von diesem Space sein muss, nutzen Sie [die Demo](help:user.advanced.demo).

**Siehe auch:** [Ein Funktionsschalter](help:user.features.switch)

<!-- anchor: user.advanced.platforms -->
### DesKilo auf Ihren Geräten

**Zielgruppe:** Alle

Sie möchten DesKilo dort nutzen, wo Sie arbeiten. Dasselbe Konto und dieselben Daten folgen Ihnen.

**Schritte**

1. **Android:** Treten Sie dem geschlossenen Test bei Google Play bei.
2. iPhone und iPad: Treten Sie der Beta über TestFlight bei.
3. **Computer:** ein macOS-Disk-Image oder ein Windows-Installer von der Release-Seite; oder öffnen Sie einfach die Web-App.
4. **Browser:** Öffnen Sie die Adresse, die Ihr Workspace veröffentlicht. Nichts zu installieren.

**Gut zu wissen**

- Ein am Handy gebuchter Tisch erscheint einen Moment später in einem Browser-Tab.
- Das macOS-Disk-Image von der Release-Seite ist signiert und von Apple notarisiert; öffnen Sie es wie gewohnt.
- Der Windows-Installer ist nicht signiert: Windows SmartScreen warnt vor einem unbekannten Herausgeber; wählen Sie „Weitere Informationen“ und dann „Trotzdem ausführen“.
- Das Lesen eines Stuhl-Tags funktioniert in Chromium-Browsern auf Android (HTTPS und ein Tippen nötig); die Android- und iPhone-Apps lesen Tags direkt.
- Ein Build ohne Google-Dienste und ohne Cloud-Push ist für F-Droid vorbereitet; ob er schon über F-Droid installiert werden kann, steht auf der [F-Droid-Statusseite](https://github.com/fdittgen-png/deskilo/blob/master/docs/guides/fdroid.md#status). Darin sind Benachrichtigungen lokal, und der Posteingang ist maßgeblich.
- Aktualisierungen kommen über den Kanal, über den Sie installiert haben: Google Play, TestFlight, die Release-Seite oder das erneute Laden der Web-App.

**Siehe auch:** [Ihr Badge](help:user.profile.settings.badge)

<!-- anchor: user.advanced.support -->
### Supportdetails

**Zielgruppe:** Alle

Sie wenden sich an den Support und möchten senden, was ihm hilft, ohne etwas Privates preiszugeben.

<p><img src="images/user-advanced-support.de.jpg" width="280"></p>

**Schritte**

1. Öffnen Sie die [Hilfe](app:/help) und tippen Sie auf das Support-Symbol (**Supportdetails**).
2. Wählen Sie **Letzte Stunde** oder **Letzte 24 Stunden**.
3. Tippen Sie auf **Vorschau vorbereiten** und lesen Sie, was sie enthält: Vorschau: … Bytes.
4. Tippen Sie auf **Speichern** und senden Sie dann die Datei.

**Gut zu wissen**

- Enthalten sind nur begrenzte Ereigniszahlen und bekannte Prüfungen. Identitäten, Serveradressen, Zugangsdaten, Geschäftsdaten und Rohprotokolle sind ausgeschlossen.
- Eine geteilte Datei lässt sich nicht zurückrufen.
- Hat sich der Kontext geändert, bittet der Bildschirm Sie, eine neue Vorschau vorzubereiten.
- Ein Betreiber kann `doctor --support-json` für die Serverseite ausführen.

**Siehe auch:** [Wenn etwas nicht funktioniert](help:user.advanced.troubleshooting)

<!-- anchor: user.advanced.troubleshooting -->
### Wenn etwas nicht funktioniert

**Zielgruppe:** Alle

Etwas sieht falsch aus. Versuchen Sie dies, der Reihe nach.

**Schritte**

1. Suchen Sie eine Meldung auf dem Bildschirm; die meisten sagen, was zu tun ist. „Etwas ist schiefgelaufen. Bitte versuchen Sie es erneut.“ ist einen neuen Versuch wert.
2. Prüfen Sie, ob Sie auf der Seite sind, auf der Sie sich glauben: **Öffnen** oder **Testbetrieb öffnen** in [Meine Orte](app:/me/spaces).
3. Prüfen Sie die [Funktionen](app:/features): Eine im Menü fehlende Funktion ist meist eine ausgeschaltete. Nur ein Inhaber kann das ändern.
4. Prüfen Sie den Server unter [Ihr eigener Server](help:user.backend.server): **Dieses Gerät nutzt** nennt ihn.
5. Bereiten Sie die [Supportdetails](help:user.advanced.support) vor und senden Sie sie.

**Gut zu wissen**

- Was Sie sehen, hängt von Ihrer Rolle ab: Ein fehlender Bildschirm kann eine Berechtigung sein. Fragen Sie Ihren Inhaber.
- Administratoren können unter **Erweitert** in den [Einstellungen](app:/settings) den **Entwicklermodus** einschalten. Er fügt einen Bildschirm [Entwickler](app:/developer) hinzu, auf dem **Protokoll exportieren** und **Protokoll leeren** dem Support helfen. Er gilt für jedes Mitglied des Workspace.
- Einen Fehler können Sie auch im Bereich „Über“ der App melden: **Fehler melden / Funktion vorschlagen**.
- Eine Anleitung, die bei **Auf das Ergebnis wird gewartet …** hängt, bedeutet, dass keine Antwort kam: Prüfen Sie das Ergebnis, bevor Sie es erneut versuchen.

**Siehe auch:** [Supportdetails](help:user.advanced.support)

<!-- anchor: user.advanced.glossary -->
### Die Wörter der App

**Zielgruppe:** Alle

Die Wörter, denen Sie am häufigsten begegnen, und was sie hier bedeuten.

| Wort | Was es bedeutet |
|---|---|
| **Workspace** (auch Space genannt) | Ein Ort, den eine Gemeinschaft führt: ihr Plan, ihre Mitglieder, Regeln und ihr Geld. Sie können mehreren angehören. |
| **Ich** | Ihr eigenes Konto: Profil, Nachrichten, Spaces und Einstellungen, über alle Ihre Spaces hinweg. |
| **Plan** | Entweder der Raumplan, von dem aus Sie buchen, oder ein Mitgliedschaftstarif — siehe **Mitglieder & Tarife**. |
| **Ebene** | Ein Stockwerk oder eine Zone des Plans. Eine Ebene kann als Ganzes reserviert werden, wenn die Funktion eingeschaltet ist. |
| **Tisch** | Ein buchbarer Platz. Büros und Räume fassen Tische zusammen. |
| Halbtag | Die Einheit, in der Buchungen und Abos gezählt werden. |
| **Freigabe** | Eine Regel, die besagt, dass eine Aktion eine oder mehrere Bestätigungen braucht, bevor sie zählt. |
| **Ereignisse** | Der Feed dessen, was passiert ist, mit den auf Sie wartenden Entscheidungen oben. |
| **Kiosk** | Ein gemeinsames Tablet an der Tür, an dem Menschen mit einem Badge einchecken. |
| Funktion | Eine Funktion, die der Inhaber für den ganzen Space ein- oder ausschaltet. |
| **Rolle** | Was eine Person in einem Space tun darf. Berechtigungen werden pro Rolle festgelegt. |
| **Umgebung** | Die Testseite oder die echte Seite eines Space. |
| Zwilling | Die andere Seite eines Paars. |
| **Ausrollung** | Konfiguration von einer Seite eines Paars auf die andere übertragen. |
| **Assistent** | Ein KI-Werkzeug, das mit Ihrem Konto verbunden ist und nur so handelt, wie Sie es erlauben. |
| **Betreiber** | Die Person, die die Installation betreibt, mit der die App spricht. |

**Gut zu wissen**

- Inhaber können unter **Wortwahl** die Wörter ändern, die ein Space verwendet; die App zeigt dann die des Space.

**Siehe auch:** [Wortwahl](help:user.workspace.settings.wording)

<!-- anchor: user.advanced.accessibility -->
### Barrierefreiheit und Tastatur

**Zielgruppe:** Alle

Sie möchten, dass die App zu Ihrer Arbeitsweise passt.

**Schritte**

1. Wählen Sie ein Aussehen in den [Einstellungen](app:/settings): **Design**, **Sprache**, **Zahlen & Daten**.
2. Für ruhigere Bildschirme schalten Sie die Einstellung „Bewegung reduzieren“ Ihres Geräts ein.
3. Drücken Sie am Computer in einem Assistenten Esc, um einen Schritt zurückzugehen.

**Gut zu wissen**

- Die Einstellung „Bewegung reduzieren“ des Geräts hat immer Vorrang vor der Funktion **Oberflächen-Animationen**; ein Inhaber kann diese Funktion auch ausschalten.
- Beim Verlassen eines Assistenten mit nicht gespeicherten Änderungen wird zuerst gefragt: **Weiter bearbeiten** oder **Verwerfen**.
- Bedienelemente tragen Textbeschriftungen, sodass ein Screenreader sie vorliest.
- Im Web und am Computer zeigt ein breites Fenster das Menü neben dem Inhalt.

**Siehe auch:** [Design](help:user.profile.settings.theme) · [App-Sprache](help:user.profile.settings.language)

<!-- anchor: user.advanced.help -->
### Wo es mehr Hilfe gibt

**Zielgruppe:** Alle

Sie hängen an einem Feld oder einem Bildschirm fest.

**Schritte**

1. Tippen Sie auf das **?** neben einem Feld: Die Anleitung öffnet sich an diesem Feld.
2. Öffnen Sie die [Hilfe](app:/help) für die ganze Anleitung; **Inhalt** springt zu einem Kapitel.
3. Tipps auf einem Bildschirm lassen sich mit **Hinweis ausblenden** schließen; **Nächster Tipp** und **Vorheriger Tipp** blättern durch sie, **Mehr erfahren** öffnet die Anleitung.
4. Um ausgeblendete Hinweise wieder zu sehen, nutzen Sie **Hilfe-Hinweise wieder anzeigen** in Ihren Einstellungen.

**Gut zu wissen**

- Die Anleitung funktioniert offline, in Ihrer Sprache.
- Ihre Administratorin kann Fragen zu Ihrem Space beantworten; die Supportdetails helfen, wenn es an der App liegt.

**Siehe auch:** [Hinweise wiederherstellen](help:user.profile.settings.restore-hints) · [Supportdetails](help:user.advanced.support)
