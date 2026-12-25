# Benutzerhandbuch

**DesKilo — Ihr Raum, gemeinsam genutzt.**

## Unabhängige Unternehmen, vernetzte Menschen

DesKilo ist ein konfigurierbares ERP für Selbstständige, Lebensmittelgeschäfte, Einzelhandel, Yoga- und Fitnessstudios, Sprachschulen, Coworking, Vermietung, Parkplätze und kleine Organisationen mit Standorten in verschiedenen Ländern. Ein Workspace steht für ein Unternehmen mit optionalen Standorten und Ressourcen. Der persönliche Me-Bereich verbindet Aktivitäten über Unternehmen hinweg, ohne deren Daten oder Berechtigungen zusammenzuführen. Je nach Konfiguration verwalten Unternehmen Kurse, Buchungen, Einkauf, Lager, Kassenverkäufe und Finanzen.

- **Wissen, wo man sitzen kann.** Ein lebendiger Raumplan, Buchungen für halbe Tage oder Stunden, Ein- und Auschecken, ein gemeinsamer Kalender.
- **Wissen, was man schuldet.** Ein ehrliches Konto pro Mitglied: Beitrag, zusätzliche Tage, gemeinsame Ausgaben, Zahlungen, Abrechnungen und Rechnungen — dieselben Zahlen für das Mitglied und für die Person, die den Raum führt.
- **Auf Ihre Art.** Rollen, Freigaben, Öffnungszeiten, Preise, Wortlaut und Farben legen Sie selbst fest, in wenigen Bildschirmen, ohne Vermieterplattform dazwischen.
- **Teil eines Netzwerks sein.** Ein persönliches Konto begleitet Sie in jeden Raum, dem Sie beitreten; Räume, die gefunden werden wollen, veröffentlichen eine Seite, und Menschen können sich privat schreiben.

DesKilo ist freie Software (AGPL-3.0). Es läuft auf Telefon, Tablet, Computer und im Browser, spricht Deutsch, Englisch, Französisch, Spanisch und Italienisch und hält die Daten Ihrer Gemeinschaft portabel: Nutzen Sie den gehosteten Dienst oder betreiben Sie das Backend selbst.

## Einen eigenen Raum gründen

Für den Anfang brauchen Sie kein Gebäude, keinen Businessplan und kein IT-Team. Ein paar Schreibtische im Hinterzimmer, der Sitzungsraum eines Vereins, zwei Etagen über einem Café: Wo Menschen zum Arbeiten zusammenkommen, gibt DesKilo ihnen einen buchbaren Plan, Regeln, auf die sie sich einigen, und ein Konto, das niemand mehr in einer Tabelle führen muss.

In etwa zwanzig Minuten haben Sie einen Raum, dem man beitreten kann: einen Namen, einen Plan, Öffnungszeiten und jemanden, der zustimmt. Geld, Rechnungen, ein Kiosk an der Tür und ein eigener Look kommen später — wenn Sie sie wollen, in der Reihenfolge, die Ihnen passt. Probieren Sie zuerst alles im Demo-Arbeitsbereich aus, der niemandem gehört und nichts kostet, und folgen Sie dann der [Einrichtungsanleitung](help:setup.guide.how-to-read) vom ersten Schritt bis zur ersten Buchung.

> **Tipp** Öffnen Sie die Demo, wechseln Sie zwischen Inhaberin, Administrator und Mitglied und buchen Sie einen Schreibtisch. Zehn Minuten dort sagen mehr als jede Beschreibung.

## Beim Projekt mitmachen

DesKilo entsteht offen, in einer kleinen Gemeinschaft, und es ist Platz für Sie:

- **Ausprobieren und uns sagen, was auffällt.** Installieren Sie die App (die Web-App braucht nichts; der geschlossene Android-Test und die iPhone-Beta über TestFlight stehen Testern offen) und berichten Sie, was Sie überrascht.
- **Ihr Wissen teilen.** Wer einen Coworking-Space betreibt, lernt Dinge, die kein Entwickler kennt. Sagen Sie uns, was Ihre Gemeinschaft braucht und was im Weg stand.
- **Die Anleitungen übersetzen und verbessern.** Dieses Handbuch und die Einrichtungsanleitung sind Textdateien in fünf Sprachen, mit Screenshots, die ein einziger Befehl neu aufnimmt; eine Korrektur ist eine kleine Änderung.
- **Mitbauen.** Code, Roadmap und offene Issues sind öffentlich, samt den Konventionen, die neue Mitwirkende brauchen.
- **Hosten.** Betreiben Sie ein eigenes Backend für Ihre Gemeinschaft oder bitten Sie um die Nutzung des Referenz-Deployments.

[Das Projekt auf GitHub](https://github.com/fdittgen-png/deskilo) · [Web-App öffnen](https://fdittgen-png.github.io/deskilo/) · [Android-Test](https://play.google.com/apps/testing/de.deskilo.app) · [iPhone-Beta](https://testflight.apple.com/join/RgFX9zBe)

## So nutzen Sie dieses Handbuch

**Zielgruppe:** Alle

Jeder Abschnitt beantwortet eine Frage — *„Wie kann ich …?“* — und nennt zuerst, für wen er gedacht ist, damit Sie überspringen können, was Sie nicht betrifft. Die Screenshots stammen aus dem Demo-Arbeitsbereich *Atelier du Marché*, dessen Personen und Zahlen erfunden sind.

*Wählen Sie Ihren Weg*

| Sie sind … | Hier beginnen |
|---|---|
| Neu bei DesKilo | [Erste Schritte](help:user.start.overview) |
| Ein Mitglied, das Plätze bucht | [Reservieren](help:user.reserve.overview) · [Geld](help:user.money.overview) |
| Ein Administrator | [Zusammenarbeit](help:user.collaborate.overview) · [Mitglieder und Tarife](help:user.people.overview) |
| Ein Inhaber, der seinen Raum einrichtet | [Ihr Raum](help:user.space.overview) · [Abrechnung](help:user.people.overview) · [Steuern und Rechnungen](help:user.invoicing.overview) |
| Betreiber einer Installation | [Erweitert](help:user.advanced.overview) |

**Gut zu wissen**

- In der App öffnet jedes `?` neben einem Feld dieses Handbuch an der passenden Stelle.
- Die Zeile „Zielgruppe“ nennt die kleinste betroffene Gruppe: *Mitglied*, *Administrator:in*, *Inhaber*, *Mitinhaber*, *Abrechnungsadministrator:in* oder *Betreiber:in*. Was Sie in der App sehen, hängt von Ihrer Rolle und von den vom Inhaber aktivierten Funktionen ab.
- Blauer Text ist ein Link: zu einem anderen Abschnitt oder direkt zum Bildschirm.

## Erste Schritte

DesKilo ist der Ort, an dem eine Gemeinschaft, die sich einen Arbeitsbereich teilt, ihre Plätze bucht, ihre Mitgliedschaften führt und abrechnet, was zu zahlen ist. Dieses Kapitel führt Sie vom ersten Start bis zu einem Space, in dem Sie arbeiten können.

In diesem Kapitel:
- [Was DesKilo ist und wer was tut](help:user.start.what-is)
- [Konto erstellen oder anmelden](help:user.start.account)
- [Vergessenes Passwort zurücksetzen](help:user.start.forgot-password)
- [Den Demobereich erkunden](help:user.start.demo)
- [Einem Workspace beitreten](help:user.start.join)
- [Einen Workspace erstellen](help:user.start.create)
- [Einen Workspace finden](help:user.start.find)
- [Ich: Ihr Zuhause und Ihre Spaces](help:user.me.home)
- [Ihre Spaces ordnen](help:user.me.organise)
- [Profile: ein Konto, mehrere Spaces](help:user.profile.profiles)
- [Sich zurechtfinden](help:user.start.navigation)
- [Die Karte „Erste Schritte“ und die Tipps](help:user.start.get-started)
- [Ein Unternehmen mit der Einrichtungsführung der App einrichten](help:user.start.questionnaire)

### Was DesKilo ist und wer was tut

**Zielgruppe:** Alle

Sie möchten wissen, wofür die App da ist und was Sie darin tun dürfen. DesKilo beantwortet drei alltägliche Fragen eines gemeinsam genutzten Arbeitsbereichs: Wo kann ich arbeiten, was schulde ich, und wer muss das genehmigen? Rund um die Spaces steht **Ich**, Ihr eigenes Konto, das Sie in jeden Space begleitet, dem Sie angehören.

[Interaktives Beispiel auf Englisch](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=de-overview) · Erkunden Sie Willow Yoga. Wählen Sie Sam für den persönlichen Kalender und dann Willow Yoga für die Aufgaben des Studios.

![](assets/help/images/user-roles-matrix.de.b8fa17aa9.jpg)

Innerhalb eines Spaces hängt es von Ihrer Rolle ab, was Sie tun dürfen. Rollen addieren sich: Alle sind Mitglied, die anderen Rollen kommen obendrauf.

| Rolle | Wofür sie gedacht ist |
|---|---|
| Mitglied | Plätze buchen, ein- und auschecken, Nachrichten schreiben, das eigene Geld im Blick behalten. |
| Administrator:in | Alles, was ein Mitglied tut, dazu das Handeln für andere Mitglieder und das Genehmigen von Anfragen, soweit die Inhaberin oder der Inhaber es erlaubt hat. |
| Inhaber | Alles: der Raumplan, die Preise, die Rollen und die Einstellungen des Spaces. Ein Space behält immer mindestens eine Inhaberin oder einen Inhaber. |
| Mitinhaber | Ein aktiver Mitinhaber hat schon jetzt die Rechte des Inhabers. Ein Nachfolger, die passive Variante, übernimmt, wenn der Inhaber geht oder ihn befördert. |
| Kiosk-Gerät | Ein Tablet an der Wand, das den Plan zeigt. Mitglieder handeln dort mit ihrem Badge. |

**Schritte**

1. Öffnen Sie [Einstellungen](app:/settings), das **Mein Konto** heißt, wenn Sie nichts verwalten.
2. Wählen Sie **Was Sie hier tun können**.
3. Lesen Sie, welche Rolle Ihnen welche Möglichkeit gibt. Ein Mitglied sieht **Wie alle Mitglieder**; eine Administratorin oder ein Administrator sieht zusätzlich **Aus der Rolle Administrator:in**.

**Gut zu wissen**

- Die Inhaberin oder der Inhaber legt in der Rollenmatrix fest, was Administratoren und andere Rollen tun dürfen. Zwei Spaces können sich daher unterscheiden.
- Ein Space kann neben diesen noch weitere Rollen haben, zum Beispiel eine für die Abrechnung. Sie erscheinen in derselben Liste.
- Es gibt keine Einladung, die jemanden zum Inhaber macht: Nur ein bestehender Inhaber überträgt die Inhaberschaft.

**Siehe auch:** [Die Rollenmatrix](help:user.roles.matrix) · [Einem Workspace beitreten](help:user.start.join)

### Drei Wege durch dieses Handbuch

**Zielgruppe:** Alle

Sie müssen nicht erst alles lesen. Wählen Sie den Weg, der zu dem passt, was Sie jetzt tun möchten: Jeder Schritt ist ein Abschnitt dieses Handbuchs, in der Reihenfolge, in der Sie ihn brauchen.

| Weg | Schritte, der Reihe nach | Fertig, wenn |
|---|---|---|
| Zum ersten Mal als Mitglied | [Konto erstellen oder anmelden](help:user.start.account) → [Einem Workspace beitreten](help:user.start.join) → [Einen Platz buchen](help:user.reserve.book) → [Ihre Abrechnung lesen](help:user.money.statement) → [Ein- und Auschecken](help:user.reserve.check-in) | Sie haben gebucht, wissen, was es kostet, und haben sich an- und abgemeldet. |
| Einen Space in Betrieb nehmen | [Ein paar gemeinsame Plätze](help:setup.features.profile-tiny) → [Räume, Tische und Plätze zeichnen](help:user.space.editor.rooms) → [Arbeitszeiten](help:user.workspace.availability.working-hours) → [Buchungsgrenzen](help:user.workspace.availability.limits) → [Ein Mitglied einladen](help:user.members.invite) → [Der Kalender-Tab](help:user.reserve.calendar) | Ein Mitglied, das Sie eingeladen haben, hat gebucht, und Sie sehen die Buchung. |
| Der erste Monatsabschluss | [Rechnungsstellung im Überblick](help:user.money.invoicing) → [Was die App ausstellt und was bei Ihrer Steuerberatung bleibt](help:user.invoicing.scope) → [Der Monatsabschluss-Assistent](help:user.invoicing.wizard) → [Offene Rechnungen nachverfolgen und begleichen](help:user.invoicing.open) → [Buchhaltungsexporte](help:user.invoicing.accounting-export) | Der Monat ist im Umfang der App abgerechnet, die Zahlungen sind zugeordnet und die Datei liegt bei Ihrer Steuerberatung. |

**Gut zu wissen**

- Ein kleiner Space braucht nur die ersten beiden Wege. Rechnungen, Umsatzsteuer und die erweiterten Funktionen können warten, bis der Space sie braucht, und das Ausschalten einer Funktion löscht nichts.
- Die Einrichtungsanleitung erklärt das Warum und die Reihenfolge für einen neuen Space; dieses Handbuch erklärt die Handgriffe.

**Siehe auch:** [Was DesKilo ist und wer was tut](help:user.start.what-is) · [Die Reihenfolge beim Einschalten](help:setup.features.order)

### Konto erstellen oder anmelden

**Zielgruppe:** Alle

Sie möchten hinein, ob zum ersten oder zum hundertsten Mal. Ein Konto gilt in jedem Space, dem Sie auf demselben Server beitreten.

![](assets/help/images/user-start-account.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie die App. Der Anmeldebildschirm fragt nach Ihrer **E-Mail** und Ihrem **Passwort**.
2. Zum Anmelden tippen Sie auf **Anmelden**.
3. Für ein neues Konto tippen Sie auf **Neu hier? Konto erstellen**, tragen einen **Anzeigename** ein und tippen auf **Konto erstellen**. Das Passwort braucht mindestens 8 Zeichen.
4. Wenn der Server es anbietet, tippen Sie unter **oder weiter mit** auf **Google**.
5. Manche Server verlangen zuerst die Bestätigung Ihrer Adresse. Der Bildschirm **Sehen Sie in Ihr E-Mail-Postfach** meldet, dass ein Link verschickt wurde: Öffnen Sie ihn auf diesem Gerät. Kommt nichts an, schauen Sie im Spam-Ordner nach oder tippen Sie auf **E-Mail erneut senden**.

![](assets/help/images/user-start-account--create.de.b8fa17aa9.jpg)

**Gut zu wissen**

- Die Augen-Schaltfläche neben dem Passwort zeigt oder verbirgt, was Sie eintippen.
- Bei der ersten Anmeldung werden Sie gebeten, die Datenschutzbestimmungen zu lesen und zu akzeptieren, bevor sich irgendetwas anderes öffnet.
- Ein neues Konto ohne Space landet auf [Ich](app:/me), wo Sie einen Space finden, ihm beitreten oder einen gründen können.
- **Mit Einladung beitreten** auf dem Anmeldebildschirm merkt sich Ihr Vorhaben: Sie legen Ihr Konto an und fügen dann Ihre Einladung ein.

**Siehe auch:** [Vergessenes Passwort zurücksetzen](help:user.start.forgot-password) · [Einem Workspace beitreten](help:user.start.join) · [Ihre Daten, Ihre Rechte](help:user.privacy.consent)

### Ihr Konto, Ihre Spaces und Ihr Server

**Zielgruppe:** Alle

Sie möchten wissen, was Sie von einem Space zum nächsten begleitet und warum die App Sie manchmal erneut anmelden lässt. Dieses Handbuch verwendet vier Wörter, immer im selben Sinn:

| Wort | Die Frage, die es beantwortet | Was es ist |
|---|---|---|
| Konto | Wer bin ich? | Ihre E-Mail, Ihr Passwort, Ihr Name und Ihre persönlichen Einstellungen. Es liegt auf einem Server. |
| Mitgliedschaft | Was darf ich in diesem Space? | Ihre Rolle, Ihr Tarif, Ihre Buchungen und Ihr Geld in einem Space. Jeder Space legt seine eigenen Regeln fest. |
| Server | Wo wird dieser Space aufbewahrt? | Die Installation, die den Space speichert: der gemeinsame Referenzserver oder einer, den eine Organisation selbst betreibt. |
| Sitzung | Bin ich hier angemeldet? | Ihre Anmeldung auf diesem Gerät, bei jeweils einem Server. |

**Gut zu wissen**

- Ein Konto gilt für alle Spaces auf demselben Server: Wer dort einem weiteren Space beitritt, erhält eine Mitgliedschaft, kein neues Konto.
- Ein Space auf einem anderen Server braucht ein Konto auf diesem Server. Ihn zu öffnen wechselt den Server und bittet Sie, sich dort anzumelden; Ihr Konto auf dem ersten Server bleibt, wie es ist.
- Ein Serverwechsel meldet Sie ab, weil Ihr Konto auf dem Server liegt, den Sie verlassen.

**Siehe auch:** [Konto erstellen oder anmelden](help:user.start.account) · [Ich: Ihr Zuhause und Ihre Spaces](help:user.me.home) · [Ihr eigener Server](help:user.backend.server)

### Vergessenes Passwort zurücksetzen

**Zielgruppe:** Alle

Sie wissen Ihr Passwort nicht mehr. Sie erhalten per E-Mail einen Einmalcode und setzen damit ein neues. Es gibt keinen Link zum Anklicken, deshalb funktioniert es auch dort, wo sich Links nicht in der App öffnen.

![](assets/help/images/user-start-forgot-password.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie auf dem Anmeldebildschirm auf **Passwort vergessen?**.
2. Geben Sie Ihre **E-Mail** ein und tippen Sie auf **Code senden**.
3. Öffnen Sie die E-Mail und kopieren Sie den Code.
4. Tragen Sie ihn bei **Code aus der E-Mail** ein, wählen Sie ein **Neues Passwort** und tippen Sie auf **Neues Passwort setzen**.

**Gut zu wissen**

- Die Meldung **Passwort aktualisiert — Sie sind angemeldet.** bestätigt, dass es geklappt hat; Sie müssen sich nicht erneut anmelden.
- Ein ungültiger oder abgelaufener Code wird abgelehnt: Fordern Sie einen neuen an.
- Wird der Code akzeptiert, das Passwort aber nicht gespeichert, tippen Sie auf **Neues Passwort erneut speichern**.

**Siehe auch:** [Konto erstellen oder anmelden](help:user.start.account)

### Den Demobereich erkunden

**Zielgruppe:** Alle

Sie möchten sich umsehen, bevor Sie sich festlegen. Die Demo ist ein erfundener Space, Atelier du Marché: Die Personen, Buchungen und Rechnungen sind ausgedacht, nichts, was Sie tun, erreicht einen echten Space, und ein Konto brauchen Sie nicht.

![](assets/help/images/user-start-demo.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie auf dem Anmeldebildschirm auf **Den Demobereich erkunden**.
2. Lesen Sie den Hinweis und tippen Sie dann auf **Loslegen**.
3. Tippen Sie oben in der Leiste auf **Ansicht als**, um zu wählen, durch wessen Augen Sie schauen: **Inhaber**, **Administrator:in**, **Mitglied** oder **Das Kiosk-Tablet**, das Wandtablet, an dem Mitglieder einchecken. Die vier klappen in der Leiste auf, der aktuelle markiert.
4. Tippen Sie auf **Demo zurücksetzen** und bestätigen Sie, um alles wieder auf den Anfang zu stellen: Was Sie dort getan haben, geht verloren.
5. Tippen Sie auf **Demo verlassen**, wenn Sie fertig sind.

![](assets/help/images/user-start-demo--bar.de.b8fa17aa9.jpg)

**Gut zu wissen**

- Die Leiste trägt die Aufschrift **Demo** und bleibt über jedem Bildschirm, damit Sie sie nicht mit einem echten Space verwechseln.
- Denselben Bildschirm als Inhaber, als Administratorin und als Mitglied zu sehen, ist der schnellste Weg zu lernen, was jede Rolle kann.
- Die Demo bleibt auf diesem Gerät. Wenn Sie sie verlassen, entsteht kein Konto.
- **Entdecken** unter Ich listet den Demo-Space, seine zwei erfundenen Nachbarn Le Quai Numérique und La Fabrique des Halles und die anderen Orte der Demo. Lesen Sie eine Seite und ihre **Angebote und Preise**, bitten Sie um Aufnahme oder schreiben Sie den Gastgebern mit **Nachricht senden**: Die Demo antwortet, und niemand Echtes erhält etwas. Als Inhaber oder Administrator finden Sie unter **Nachrichten** die Besuchsanfrage einer Unbekannten, die Sie beantworten können.

**Siehe auch:** [Was DesKilo ist und wer was tut](help:user.start.what-is) · [Konto erstellen oder anmelden](help:user.start.account)

### Einem Workspace beitreten

**Zielgruppe:** Alle

Sie haben eine Workspace-ID, einen QR-Code oder eine Einladungsnachricht erhalten und möchten hinein. Sie beantragen den Beitritt als Mitglied, und ein Administrator lässt Sie ein.

![](assets/help/images/user-start-join.de.b8fa17aa9.jpg)

**Schritte**

1. Melden Sie sich an und tippen Sie auf [Ich](app:/me) auf **Mit Code beitreten**. Vom Anmeldebildschirm bringt Sie **Mit Einladung beitreten** dorthin, sobald Sie ein Konto haben.
2. Lassen Sie auf **Willkommen bei DesKilo** die Auswahl **Workspace beitreten** stehen.
3. Tragen Sie die Workspace-ID bei **Einladungscode** ein oder fügen Sie die ganze Einladungsnachricht ein: Die ID wird automatisch gefunden. **Einfügen** liest sie aus der Zwischenablage, und **QR-Code scannen** öffnet die Kamera für einen gedruckten Code.
4. Tippen Sie auf **Einladung prüfen**. Die Karte **Vor dem Beitritt prüfen** nennt den Workspace, seinen Server, die angebotene Rolle und ob ein Administrator zustimmen muss.
5. Tippen Sie auf **Bereich beitreten**.

**Gut zu wissen**

- Bis ein Administrator zustimmt, sehen Sie **Mitgliedschaft im Bereich wartet auf Freigabe**. **Erneut prüfen** aktualisiert die Anzeige; Ihre anderen Spaces und Ihr Konto bleiben verfügbar.
- Sie treten genau mit der Rolle bei, die die Einladung enthält. Die Workspace-ID führt immer als Mitglied hinein; ein persönlicher Admin-Code gilt einmalig und führt als Administrator hinein.
- Ein abgelaufener oder ersetzter Code wird auf dem Bildschirm erklärt: Bitten Sie den Absender um einen aktuellen.
- Im Browser kann die Kamera nicht scannen: Tippen Sie die ID ein oder fügen Sie die Nachricht ein.
- Nennt die Karte einen anderen Server, schaltet **Diesen Server verwenden** dieses Gerät darauf um.

**Siehe auch:** [Die Workspace-ID](help:user.workspace.code) · [Ich: Ihr Zuhause und Ihre Spaces](help:user.me.home)

### Einen Workspace erstellen

**Zielgruppe:** Alle

Sie leiten eine Gemeinschaft und möchten einen eigenen Space. Sie werden sofort dessen Inhaber.

![](assets/help/images/user-start-create.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Einen Workspace erstellen](app:/onboarding) über **Space gründen** auf [Ich](app:/me).
2. Tragen Sie einen **Name des Workspace** ein und tippen Sie auf **Weiter**. **Vorgeschlagene Einstellungen verwenden** springt direkt zum letzten Schritt.
3. Wählen Sie bei **Wo** das **Land**; **Währung** und **Zeitzone** folgen daraus, und Sie können sie ändern.
4. Wählen Sie auf demselben Bildschirm unter **Was erstellt wird** zwischen **Ein Test-Arbeitsbereich**, **Ein echter Arbeitsbereich** und **Ein verknüpftes Test- und Echt-Paar**.
5. Wählen Sie bei **Beginnen mit** **Leerer Raum**, um Ihren eigenen Plan zu zeichnen, oder eine fertige Vorlage.
6. Lesen Sie bei **Bestätigen**, was erstellt wird, und tippen Sie auf **Workspace erstellen**.

![](assets/help/images/user-start-create--where.de.b8fa17aa9.jpg)

**Gut zu wissen**

- Die Auswahl beginnt bei **Ein Test-Arbeitsbereich**, der zum Ausprobieren sicher ist: Jeder Bildschirm und jedes Dokument weist darauf hin, und es gibt keine echte Abrechnung. Ein echter Workspace stellt Rechnungen aus, die geschuldet sind.
- Das Paar gibt Ihnen zwei Spaces mit demselben Namen, einen zum Ausprobieren und einen echten. Beide gehören Ihnen.
- Geht die Antwort unterwegs verloren, behält die App Ihre Eingaben und bietet **Wie gesendet wiederholen** an, damit Sie den Space nie doppelt anlegen.
- Der neue Space öffnet sich, sobald er existiert. Seine Einrichtung behandeln die Kapitel für Inhaber.

**Siehe auch:** [Ein Unternehmen mit der Einrichtungsführung der App einrichten](help:user.start.questionnaire) · [Die Workspace-ID](help:user.workspace.code)

### Einen Workspace finden

**Zielgruppe:** Alle

Sie haben keinen Code, möchten aber einen Space in Ihrer Nähe finden. Spaces, die eine Seite veröffentlichen, erscheinen in einem öffentlichen Verzeichnis.

![](assets/help/images/user-start-find.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie auf dem Anmeldebildschirm auf **Arbeitsplatz finden** oder öffnen Sie auf [Ich](app:/me) **Entdecken**.
2. Tragen Sie einen Namen oder einen Ort bei **Workspaces suchen** ein.
3. Wechseln Sie mit der Schaltfläche oben zwischen **Karte** und **Liste**.
4. Wählen Sie auf einer Karte **Ansehen**, um die öffentliche Seite zu lesen. Die angebotenen Aktionen hängen vom Betrieb ab; **Beitritt anfragen** beantragt eine Mitgliedschaft und **Eintreten** öffnet einen Betrieb, dem Sie bereits angehören.

Die Karten zeigen veröffentlichte Ausstattung, Barrierefreiheit und reguläre Zeiten neben Bild, Ort und Betriebsart. Die Seite gliedert dieselben Angaben, den Überblick, weitere Angaben und Kontaktmöglichkeiten. **Nicht veröffentlicht** bedeutet unbekannt: Es bedeutet weder, dass eine Ausstattung fehlt, noch dass der Ort nicht barrierefrei ist. Die Zeiten gelten in der Zeitzone des Betriebs und garantieren keine aktuelle Verfügbarkeit. Scheitert die Aktualisierung, kennzeichnet ein Hinweis die beibehaltenen Angaben; **Erneut versuchen** fragt dieselbe Quelle erneut ab.

**Filter** grenzt Discover nach dem ein, was Unternehmen veröffentlichen: Ausstattung und Barrierefreiheit, zusammen mit der Art des Unternehmens und den eingegebenen Wörtern. Wählen Sie die Angaben, die Sie brauchen; ein Unternehmen erscheint nur, wenn es alle veröffentlicht. Ein Unternehmen, das zu einer Angabe nichts veröffentlicht, erscheint dafür nicht, denn Unveröffentlichtes ist unbekannt. Kann ein Verzeichnis nicht nach diesen Angaben filtern, sagt ein Hinweis, dass es nicht gefragt wurde: Seine Unternehmen fehlen im Ergebnis, sie sind nicht abwesend. Suche, Filter und Auswahl bleiben erhalten, wenn Sie eine Seite öffnen und zurückgehen oder den Tab wechseln und zurückkehren.

**Gut zu wissen**

- Nur Spaces, die sichtbar sein wollten, werden aufgelistet. In der Demo zeigt die Karte den Demo-Space und zwei erfundene Nachbarn; ihre Seiten, eine Aufnahmeanfrage und eine Nachricht an ihre Gastgeber bleiben in der Demo.
- Sie können ohne Konto stöbern; zum Beitreten brauchen Sie eines.

**Siehe auch:** [Einem Workspace beitreten](help:user.start.join)

### Ich: Ihr Zuhause und Ihre Spaces

**Zielgruppe:** Alle

Sie möchten einen Ort, der zeigt, wer Sie sind und welchen Spaces Sie angehören. **Ich** gehört Ihnen allein und übernimmt nie die Farben eines Spaces. Unter Ihrem Namen listet **Meine Spaces** jeden Space als eine Karte auf.

![](assets/help/images/user-me-home.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Ich](app:/me). Schulden Sie irgendwo Geld, steht oben eine Karte mit **Zu zahlen**, die Ihre Finanzen öffnet.
2. Suchen Sie Ihren Space unter **Meine Spaces**. Ein echter Space hat die Schaltfläche **Arbeitsbereich öffnen**; ein Space mit Testzwilling hat zusätzlich **Testbereich**.
3. Tippen Sie auf die Schaltfläche, um einzutreten. Der Bildschirm füllt sich mit Farbe, Muster und Logo des Spaces, dann öffnet sich der Space.
4. Tippen Sie unter der Liste auf **Mit Code beitreten** oder **Space gründen**, um einen weiteren hinzuzufügen.

![](assets/help/images/user-me-home--card.de.b8fa17aa9.jpg)

**Gut zu wissen**

- Die kleine Uhr auf einer Schaltfläche markiert die Seite, die Sie zuletzt benutzt haben.
- Die kleine Zahl auf einer Schaltfläche zählt, was dort auf Sie wartet, getrennt für den echten Space und seinen Testzwilling. Halten Sie die Schaltfläche gedrückt, um den ganzen Satz zu lesen.
- Das Muster am linken Rand der Karte ist die Identität des Spaces. Sind Animationen ausgeschaltet, öffnet sich der Space einfach.
- Ein Space, der noch **Wartet auf Freigabe**, zeigt das statt Ihrer Rolle.
- Ein Space auf einem anderen Server zeigt *Auf … öffnen* mit dem Namen dieses Servers; beim Öffnen wechselt die App den Server und bittet Sie, sich dort anzumelden.
- **Als Nächstes** zeigt auch einen gebuchten Kurs, nicht nur einen Platz. Solange der Betrieb die Erfassung öffnet, erfasst **Einchecken** Sie dort für den Kurs; lehnt er ab (zu früh, oder das Team hat Sie als nicht erschienen vermerkt), nennt die Meldung den Grund.
- Gehören Sie zu mehreren Betrieben, nennt **Wartet auf Sie** auch jeden Betrieb, in dem etwas auf Sie wartet: wie viel zu entscheiden ist und seit wann. **Öffnen** führt zur Liste dieses Betriebs. Ein Testbetrieb ist so benannt und steht zuletzt.

**Siehe auch:** [Ihre Spaces ordnen](help:user.me.organise) · [Profile: ein Konto, mehrere Spaces](help:user.profile.profiles)

### Ihre Spaces ordnen

**Zielgruppe:** Alle

Sie gehören mehreren Spaces an und möchten Ihre eigene Reihenfolge. Herzen, Gruppen, Sterne und die Reihenfolge gehören Ihnen und bleiben auf diesem Gerät.

![](assets/help/images/user-me-organise.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie auf [Ich](app:/me) auf die drei Punkte an der Karte eines Spaces.
2. Wählen Sie **Zu den Favoriten hinzufügen**: Der Space wandert zu **Favoriten** und zeigt ein Herz.
3. Wählen Sie **In Gruppe verschieben…**, um ihn in eine andere Gruppe zu legen, oder tippen Sie auf die Ordner-Schaltfläche über der Liste für **Neue Gruppe**.
4. Tippen Sie auf einen der fünf Sterne, um den Space zu bewerten, oder auf **Keine Bewertung**, um die Bewertung zu entfernen.
5. Tragen Sie bei **Meine Spaces durchsuchen** etwas ein, um zu filtern, und wählen Sie mit der Sortier-Schaltfläche **Meine Reihenfolge**, **Zuletzt genutzt**, **Am besten bewertet** oder **A–Z**.

![](assets/help/images/user-me-organise--favourite.de.b8fa17aa9.jpg)

**Gut zu wissen**

- Solange Sie keine Karte selbst verschoben haben, stehen die zuletzt genutzten Spaces oben. Ihr erstes Verschieben behält die Reihenfolge, die Sie sehen, und macht sie zu **Meine Reihenfolge**.
- Halten Sie in **Meine Reihenfolge** eine Karte eine Sekunde lang gedrückt, um sie zu ziehen, oder nutzen Sie **Nach oben** und **Nach unten**.
- Tippen Sie auf den Namen einer Gruppe, um sie einzuklappen. Selbst angelegte Gruppen lassen sich über ihr Menü umbenennen oder löschen; **Favoriten** und **Andere** sind immer da.
- **Diesen Space verlassen** steht im selben Menü. Sie sind dann kein Mitglied mehr; Buchungen, Rechnungen und Nachrichten bleiben beim Space. Inhaber übergeben den Space zuerst.
- **Meine Spaces verwalten** ganz unten öffnet die Profilliste.

**Siehe auch:** [Profile: ein Konto, mehrere Spaces](help:user.profile.profiles) · [Meine Daten löschen](help:user.privacy.erase)

### Ihr Kalender

**Zielgruppe:** Alle

Ein Kalender vereint die Termine aller Unternehmen, mit denen Sie verbunden sind: Ihre Buchungen und die Kurse, die Sie besuchen oder geben, Ihre wartenden Anträge und die getroffenen Entscheidungen sowie die Rechnungen und Mahnungen, die ein Unternehmen Ihnen geschickt hat, auch wenn Sie dort kein Mitglied sind. Er ist immer da. Wenn Sie ihn nicht nutzen, blenden Sie ihn für sich unter **Ich** → **Einstellungen** aus: Dort blenden Sie auch **Gemeinsame Besprechungen**, **Kalenderexport und Abonnement**, **Entdecken** und **Nachrichten** aus. Eine ausgeblendete Funktion verschwindet auf all Ihren Geräten aus Menü und Seiten und kommt unverändert zurück, wenn Sie sie wieder einblenden. **Start**, Ihre Bereiche und **Meine Daten**, wo die erhaltenen Rechnungen sind, bleiben immer da.

[Interaktives Beispiel auf Englisch](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=de-calendar) · Sam bucht um 9 Uhr einen Schreibtisch und gibt um 18 Uhr einen Yogakurs. Vergleichen Sie Sams Kalender mit der Buchung bei North Desk.

**Schritte**

1. Öffnen Sie in Ich das Menü und wählen Sie **Kalender** (auch unter **Erweitert** in Ich › Ich).
2. Wählen Sie **Tag**, **3 Tage**, **Woche** oder **Monat**, als **Kalender** oder als **Liste**, und blättern Sie mit den Pfeilen oder **Heute**.
3. Jeder Termin nennt sein Unternehmen, in dessen Farbe. Eine Besprechung, auf die Sie noch nicht geantwortet haben, trägt **Noch nicht bestätigt**, eine abgesagte **Abgesagt**.
4. Grenzen Sie mit **Unternehmen** (oder **Alle Unternehmen**) und mit **Buchungen & Anwesenheit**, **Hinweise & Nachrichten** oder **Finanzen** ein.
5. Tippen Sie auf einen Termin, um sein Unternehmen, seine Uhrzeit und bei einem erhaltenen Dokument Nummer und Betrag zu lesen, und öffnen Sie ihn von dort: in seinem Unternehmen, oder in **Meine Finanzen**, wenn ein anderes Unternehmen ihn Ihnen gesendet hat.

Ein Kurs, den Sie leiten, steht einmal da, als **Kurs, den Sie geben** oder **Kurs, den Sie organisieren**. In einem Unternehmen, dessen Projekte Sie lesen dürfen, stehen auch deren Termine: Arbeit mit Uhrzeit zu dieser Uhrzeit, andere Arbeit sowie der erste und der letzte Tag eines Projekts als **Ganztägig**, **Erster Tag** oder **Letzter Tag** oben am Tag. Jeder nennt den Titel und das Unternehmen, nie einen Betrag oder einen Kunden. **Projekte** grenzt den Kalender darauf ein, und ein geöffneter Termin führt zum Projekt in seinem Unternehmen. Ihre Kalenderadresse gibt solche Tage als Datum ohne Uhrzeit weiter und lässt sie weg, solange sie nur zeigt, wann Sie beschäftigt sind.

**Eine Besprechung verschieben.** Ziehen Sie eine Besprechung, die Sie organisieren, auf ihre neue Zeit, oder ziehen Sie an ihrem Ende; jeder Gast wird erneut gefragt. Auf dem Smartphone halten Sie sie, bis sie sich löst, und bewegen sie dann. Jeder andere Termin wird in seinem Unternehmen verschoben. Mit der Tastatur geht T zu heute, D, W und M wählen Tag, Woche und Monat, A die Liste; die Pfeiltasten gehen von Termin zu Termin, und die Eingabetaste öffnet einen.

**Ihr Kalender anderswo.** Die Download-Schaltfläche oben speichert die angezeigten Termine als Kalenderdatei (.ics), die Outlook, Apple Kalender oder Google Kalender importieren, jeden Termin vollständig. Um stattdessen einen anderen Kalender aktuell zu halten, tippen Sie auf **Aus einem anderen Kalender abonnieren** und **Meine Adresse erstellen**: Sie zeigt **Nur belegte Zeiten** (wann Sie belegt sind, als „Belegt“, und sonst nichts), außer Sie wählen **Jeder Termin vollständig**. Die Adresse wird nur einmal gezeigt: **Adresse kopieren** und als Abonnement in Ihrem anderen Kalender hinzufügen. Sie folgt dem, was sich hier ändert. **Neue Adresse** ersetzt sie (die aktuelle funktioniert nicht mehr), und **Adresse entfernen** beendet sie. Eine Adresse im Gebrauch auf alle Details umzustellen, eine neue Adresse zu erstellen oder sie zu entfernen, fragt jeweils zuerst nach und sagt, was sich ändert.

**Besprechungen.** Um Personen außerhalb eines Unternehmens zu treffen, tippen Sie auf **Neue Besprechung** (das Personensymbol oben): Geben Sie **Was**, den **Tag**, **Beginn** und **Ende**, **Wo** oder einen **Link zum Teilnehmen** (eine Adresse, die mit https:// beginnt), eine **Notiz** an und **Personen einladen**. Sie können die Personen einladen, mit denen Sie ein Unternehmen teilen und die es erlauben. Die Besprechung erscheint im Kalender jedes Gastes, der sie öffnet, um **Zusagen** oder **Ablehnen** zu wählen; eine abgelehnte Besprechung verlässt seinen Kalender. Öffnen Sie eine Besprechung, die Sie organisieren, um die Antwort jedes Gastes zu sehen, um die **Besprechung ändern** (eine neue Zeit fragt jeden Gast erneut) oder um **Absagen**: Sie bleibt im Kalender jedes Gastes, als **Abgesagt** markiert, bis der Gast sie ablehnt. Ein Gast sieht die anderen Gäste, deren Namen er sehen darf, und von den übrigen nur die Anzahl. Ihre Abonnement-Adresse enthält die Besprechungen, die Sie organisieren oder zugesagt haben. Eine Besprechung über Mitternacht oder mehrere Tage endet an dem Tag, den Sie unter **Endet am** wählen, höchstens eine Woche später.

**Kurse.** In Ich › **Entdecken** zeigt **Kurse** die Kurse, die Sie buchen können, eine Woche nach der anderen, als **Liste** oder als **Kalender**. **Filter** grenzt sie auf einen Kurs, eine Fachkraft oder eine Stufe ein, wenn es eine Auswahl gibt. **Buchen** bucht Ihren Platz sofort; die Bestätigung nennt den Betrieb, die Uhrzeit in der Zeitzone dieses Betriebs und bis wann die Stornierung kostenlos ist, und **Zu meinem Kalender hinzufügen** speichert den Kurs als Kalenderdatei. Tippen Sie auf einen Kurs, um alles über ihn zu lesen und ihn erneut zu speichern. **Buchung stornieren** sagt zuerst, welcher Kurs, in welchem Betrieb und wann.

**Ihre Kurse in Ihrer Liste.** Unter **Meine Daten** › **Buchungen** stehen Ihre Kurse unter Ihren Platzbuchungen, in **Kurse**, mit denselben Reitern **Anstehend**, **Vergangen** und **Storniert**, demselben Zeitraum und demselben Filter nach Betrieb. Jeder Kurs zeigt Tag und Uhrzeit in der Zeitzone seines Betriebs, wer ihn gibt, wo, und wo Sie stehen: gebucht (mit dem Ende der kostenlosen Stornierung), Ihre Nummer auf der Warteliste, ein für Sie bis zu einer Uhrzeit gehaltener Platz, **Teilgenommen** oder **Verpasst**. **Buchung stornieren**, **Verzichten** und **Platz nehmen** wirken in dem Betrieb, aus dem der Kurs gelesen wurde, nachdem gesagt wurde, welcher Kurs, in welchem Betrieb und wann; **Platz behalten** ändert nichts. Lehnt der Betrieb ab, sagt der Kurs warum, mit **Erneut versuchen**; kam die Antwort nicht an, sendet **Erneut senden** dieselbe Anfrage, nie eine zweite Buchung. Ein Betrieb, dessen Kurse nicht gelesen werden konnten, sagt es mit **Erneut versuchen**. Mit einem Bildschirmleser nennt jede Schaltfläche ihren Kurs, Tag, Uhrzeit und Betrieb.

**Gut zu wissen**

- Eine erhaltene Rechnung zeigt ihre Nummer und ihren Betrag. Sonst wird nichts von diesem Unternehmen gezeigt.
- Nur Sie lesen Ihren Kalender. Ein Assistent, der für Sie handelt, liest ihn nicht.
- Ein Assistent, der für Sie handelt, kann keine Besprechung anlegen, ändern oder beantworten.
- Können die Termine nicht gelesen werden, sagt der Kalender es und bietet **Erneut versuchen** an.

**Siehe auch:** [Ihre Spaces ordnen](help:user.me.organise)

### Abwesenheit

**Zielgruppe:** Mitglied

**Schritte**

1. Öffnen Sie in **Ich** den **Kalender** und tippen Sie oben auf **Abwesenheit**. Wer Kurse gibt, findet dasselbe in der Woche der Anwesenheitsseite.
2. Tippen Sie auf **Abwesenheit anfragen**, wählen Sie die Tage oder den Vormittag oder Nachmittag eines Tages und einen Grund. Senden Sie die Anfrage.
3. Wenn Sie jetzt nicht kommen können, tippen Sie auf **Melden, dass ich ab jetzt fehle**. Das gilt sofort und hat kein Ende, bis Sie auf **Ich bin zurück** tippen.
4. Lesen Sie, wo jede Anfrage steht. **Länger wegbleiben** fragt weitere Tage an, **Zurückziehen** nimmt zurück, was noch nicht begonnen hat.

**Gut zu wissen**

- Eine Anfrage, die niemand beantwortet hat, ist nicht genehmigt. Die Seite sagt das.
- Den Grund lesen nur Sie und wer entscheidet. Alle anderen, die planen, sehen das Wort „abwesend“.
- Eine Abwesenheit ändert von selbst keinen Kurs. Wer plant, findet die Termine ohne Lehrkraft unter **Was Sie erledigen müssen** und öffnet dort die Liste.
- Wer entscheidet, wird bei den Freigaben unter **Abwesenheit eines Mitglieds** festgelegt.

### Meine Honorare

**Zielgruppe:** Mitglied

Eine freie Lehrkraft liest hier, was ihre Stunden eines Monats eingebracht haben, sobald der Betrieb die Abrechnung bestätigt hat.

**Schritte**

1. Öffnen Sie unter **Ich** den **Kalender** und tippen Sie oben auf **Meine Honorare**. Die Schaltfläche erscheint, sobald eine Abrechnung mit Ihren Stunden bestätigt ist.
2. Lesen Sie jeden Monat, den neuesten zuerst: jede Stunde mit Tag, Leistung, Minuten, Anwesenheit, Satz und Honorar, und die Summe. Eine ausgefallene Stunde steht mit 0 da. Bei Anpassungen und Korrekturen steht, wofür sie sind.

**Gut zu wissen**

- Sie lesen nur Ihre eigenen Zeilen: nichts von einer anderen Lehrkraft und keine Zahlen des Betriebs.
- Stimmt etwas nicht, sagen Sie es dem Betrieb. Ein bestätigter Monat ändert sich nicht: Die Korrektur steht auf der nächsten Abrechnung.

### Profile: ein Konto, mehrere Spaces

**Zielgruppe:** Alle

Ein Konto kann zu vielen Spaces gehören. Jeder Space gibt Ihnen dort ein Profil: Ihre Rolle und Ihre eigenen Daten. Die Profilliste zeigt alle und entscheidet, mit welchem die App sich öffnet.

![](assets/help/images/user-profile-profiles--row.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Profile](app:/profiles) oder tippen Sie auf [Ich](app:/me) auf **Meine Spaces verwalten**.
2. Lesen Sie jede Zeile: den Namen des Spaces, Ihre Rolle dort und die Umgebung, in der er liegt.
3. Tippen Sie auf eine Zeile, um zu diesem Profil zu wechseln. Das Häkchen steht für **Aktives Profil**. Die App öffnet sich beim nächsten Mal damit, auf jedem Gerät.
4. Um ein Profil zum Standard zu machen, ohne zu ihm zu wechseln, tippen Sie auf den Stern (**Beim Start als Standard verwenden**); ein zweiter Tipp hebt es wieder auf.
5. Tippen Sie auf **Profil hinzufügen**, um einem weiteren Space beizutreten oder einen zu gründen.

**Gut zu wissen**

- Ein Space mit Testzwilling zeigt eine Zeile, die sich in zwei Auswahlmöglichkeiten öffnet: **Entwicklung — zum Ausprobieren** und **Produktion — die Rechnungen sind geschuldet**. Tippen Sie auf die gewünschte; das Häkchen folgt.
- Alles, was Sie in der App sehen, gehört zum aktiven Space.
- Ihr Konto, Ihr Foto und Ihre Sprache gehören nicht zu einem Profil: Sie liegen in Ich und sind überall gleich.

**Siehe auch:** [Ich: Ihr Zuhause und Ihre Spaces](help:user.me.home) · [Einem Workspace beitreten](help:user.start.join)

### Sich zurechtfinden

**Zielgruppe:** Alle

Sie sind in einem Space und möchten einen Bildschirm erreichen. Alles liegt in einem Menü, und ein paar Schaltflächen sitzen oben.

![](assets/help/images/user-start-navigation--menu.de.bb6f8a2ed.jpg)

**Schritte**

1. Tippen Sie oben links auf die Schaltfläche ☰. Das Menü öffnet sich mit dem Namen Ihres Spaces, **Zurück zu Ich** und den täglichen Zielen: **Reservieren**, **Kalender**, **Mitglieder**, **Meine Finanzen**.
2. Tippen Sie auf ein Ziel, um es zu öffnen. Eine blaue Zahl daneben zählt, was dort wartet.
3. Öffnen Sie unter **Verwalten** **Reporting**, **Mitglieder und Zugang**, **Verkauf & Zahlungseingang**, **Geld & Buchhaltung** oder **Workspace einrichten**, um die Verwaltungswerkzeuge zu sehen, die Ihre Rolle zulässt. Eine Gruppe listet ihre Seiten des Alltags direkt unter ihrem Namen; was gelesen wird, wartet eine Ebene tiefer unter **Berichte**, was eingerichtet wird, unter **Einrichtung**. Die Zahl neben **Berichte** oder **Einrichtung** zählt ihre Seiten. Eine Gruppe zeigt alle ihre Seiten, auch eine Ihrer Hauptaktivitäten: **Kasse** steht auch in **Verkauf & Zahlungseingang**, **Stundenplan** in **Kurse und Termine**. Nur eine der beiden Zeilen ist hervorgehoben: die der Gruppe, solange die Gruppe offen ist, sonst die der Hauptaktivität. Es ist immer nur eine Gruppe offen: Wenn Sie eine andere öffnen, schließt sich die bisher offene, außer die angezeigte Seite liegt darin.
4. Ganz unten, unter **Dieser Space**, sind **Aufgaben-Assistent**, **Dokumentbibliothek**, **Datenschutz & Daten** und **Einstellungen** immer griffbereit.
5. Tippen Sie oben rechts auf den Avatar oder auf **Zurück zu Ich**, um den Space zu verlassen und zu [Ich](app:/me) zurückzukehren.

![](assets/help/images/user-start-navigation--groups.de.bb6f8a2ed.jpg)

**Gut zu wissen**

- Die Ziele kommen und gehen mit den Funktionen, die der Inhaber eingeschaltet hat, und mit Ihrer Rolle. Ein einfaches Mitglied sieht keine der Verwaltungsgruppen.
- Das Menü und die Leiste beginnen mit Ihren Hauptaktivitäten, in der Reihenfolge, in der Ihre Rolle arbeitet: ein Mitglied beginnt mit **Reservieren**, dann dem **Kalender** und den Kursen; das Team beginnt mit dem **Kalender**, dann **Reservieren**, den Kursen und der Kasse; die Inhaber beginnen mit der Übersicht. Wo das Menü auch **Kurse und Termine** zeigt, heißen die buchbaren Kurse **Kurs buchen**: Die Seite trägt diesen Namen und ist die erste Seite der Gruppe, ihr Pfad lautet also **Kurse und Termine › Kurs buchen**. Mit eingeschalteter **Hauptaktivität zuerst** wählt das Unternehmen in den Einstellungen, welche für sein Team und für seine Mitglieder zuerst kommt.
- Ein Unternehmen öffnet mit der ersten dieser Aktivitäten, egal auf welchem Weg Sie hineingehen: von **Me**, von **Meine Unternehmen**, nachdem Sie es angelegt haben oder ihm beigetreten sind, oder beim Start der App. Wer ein Unternehmen mit eingeschalteter Übersicht führt, beginnt mit der Übersicht; ohne sie mit der nächsten Aktivität, die das Unternehmen hat. Ein Link, den Sie öffnen, geht vor, ebenso die Seite, die Sie auf diesem Gerät zuletzt verlassen haben.
- Wenn Ihr Space Ereignisse eingeschaltet hat, sammelt **Ereignisse** oben rechts (das Ablagesymbol mit einer Zahl), was geschehen ist und was auf Ihre Entscheidung wartet; enthält der Kalender die Hinweise, nutzen Sie dessen Ansicht **Hinweise**. **Raumcode scannen** und **Workspace bearbeiten** erscheinen auf dem Reservieren-Bildschirm, wenn Sie sie nutzen dürfen.
- In einem breiten Fenster bleibt das Menü als Seitenleiste offen. Ein schmales Fenster oder vergrößerte Schrift nutzt das Menü ☰.
- In den Apps für Smartphones und Computer können Sie mit dem [Navigationsstil](help:user.profile.settings.navigation) in den Einstellungen die klassische untere Leiste mit der runden Schaltfläche **Reservieren** wählen. Wischen Sie diese Leiste nach unten für eine Vollbildansicht; wischen Sie nach oben oder drücken Sie lange auf die Schaltfläche **Reservieren**, um sie zurückzuholen. Ein Browser nutzt immer das Menü.

![](assets/help/images/user-start-navigation--header.de.bb6f8a2ed.jpg)

![](assets/help/images/user-start-navigation--sidebar.de.b5d6c3db6.jpg)

**Siehe auch:** [Navigationsstil](help:user.profile.settings.navigation) · [Ich: Ihr Zuhause und Ihre Spaces](help:user.me.home)

### Der Überblick über den Raum

**Zielgruppe:** Administrator:in · Inhaber

Sie öffnen den Raum und möchten zuerst sehen, was auf Sie wartet, dann die Zahlen, die Sie lesen dürfen.

<!-- image: user-start-workspace-overview -->

**Schritte**

1. Öffnen Sie [Überblick](app:/workspace-overview).
2. Lesen Sie **Zu erledigen**: was auf Sie wartet, und eine Zeile, die die Anfragen zählt, über die im Raum noch niemand entschieden hat. „Nichts wartet auf Sie“ heißt, dass nichts ansteht.
3. Lesen Sie **Kennzahlen**: Die vier Zahlen, die über Ihre Art von Geschäft am meisten sagen, stehen zuerst. Tippen Sie auf eine Kachel, um zu öffnen, woher ihre Zahl kommt.
4. Tippen Sie auf **Weitere Zahlen** für die übrigen, gruppiert nach **Kapazität**, **Verkauf**, **Einkauf**, **Geld** und **Personen**.
5. Tippen Sie auf **Anpassen**, um die gewünschten Kacheln in Ihrer Reihenfolge anzuheften.
6. Tippen Sie auf **Alle Kennzahlen** für die vollständige Analyseseite.

**Gut zu wissen**

- In einem Geschäft ohne Orte beginnt die Seite mit **Ihr Geschäft**: **Einem Kunden eine Rechnung stellen**, **Angebote**, **Kunden**, **Rechnungen** und **Me**, jeweils nur, wenn die Funktion eingeschaltet ist und Ihre Rolle sie nutzen darf.
- Sie sehen nur die Zahlen, die Ihre Rolle lesen darf. Eine Zahl, die nicht gelesen werden konnte, sagt es und bietet **Erneut versuchen** an; eine, die der Raum nicht kennen kann, zeigt **Nicht verfügbar**. Keine davon ist je null.
- Welche vier zuerst stehen, hängt von der gewählten Art des Geschäfts ab:
  - Studio: **Gebuchte Plätze der nächsten Tage**, **Bald endende Karten**, **Fakturiert**, **Noch zu bezahlen**.
  - Praxis und Salon: **Kommende Termine**, **Noch zu bezahlen**, **Fakturiert**, **Zu zahlen**.
  - Laden: **Verkäufe heute**, **Waren zum Nachbestellen**, **Zu zahlen**, **Noch zu bezahlen**.
  - Freiberufler:in und Dienstleistungsunternehmen: **Fakturiert**, **Noch zu bezahlen**, **Offene Angebote**, **Zu zahlen**.
  - Verein: **Aktive Mitgliedschaften**, **Noch zu bezahlen**, **Wartet auf eine Entscheidung**, **Zu zahlen**.
  - Coworking-Space und ein Geschäft ohne gewählte Art: **Platzauslastung**, **Aktive Mitgliedschaften**, **Fakturiert**, **Noch zu bezahlen**.
- Eine Zahl, deren Funktion ausgeschaltet ist, die Ihre Rolle nicht lesen darf oder die keine Antwort hat, gehört nicht zu den vier: Die nächste für Ihre Art von Geschäft rückt nach. Die ohne Antwort steht unter **Weitere Zahlen** und sagt, warum.
- Die Kacheln, die Sie anheften, stehen vor den vier, und jede steht dort nur einmal.
- Wie eine Zahl gezählt wird, steht auf der Analyseseite unter **So wird gezählt**.
- **Aktive Mitgliedschaften** zählt die aktiven Personen mit einem Plan über 0 oder einer laufenden Mitgliedschaft des Studios, jede einmal; die Zahl der aktiven Personen steht darunter. **Überfällige Forderungen** lässt Rechnungen ohne nachgewiesene Fälligkeit oder in der Warteschleife weg und zählt sie getrennt. Beides sind Zahlen von heute: Es wird kein Verlauf aufbewahrt.
- **Eingänge auf der Bank** und **Ausgänge von der Bank** addieren die Konten einer Währung. Bei mehreren Konten bleiben Überträge zwischen Ihren eigenen Konten außen vor, und die Kachel sagt es. Zwei Währungen stehen in zwei Zeilen und werden nie addiert. **Unvollständig** heißt, dass für einige Tage ein Kontoauszug fehlt.
- **Gebuchte Plätze, nächste 7 Tage** zählt die belegten Plätze der Kurse ab heute, ohne abgesagte Kurse und Termine. **Bald endende Karten** zählt die laufenden Karten, von denen wenige Kurse oder wenige Tage übrig sind; die Kachel sagt, wie viele. Jede öffnet ihre Liste und ist nur da, wenn Ihre Rolle diese Liste öffnen darf und die Funktion eingeschaltet ist.
- **Anpassen** braucht das Recht, die Zahlen des Raums zu lesen, und den Berichtsdesigner.
- Der Inhaber schaltet die Seite unter den Funktionen als **Überblick über den Raum** ein. Ist sie aus, bleiben die Aufmerksamkeitsliste und die Analyseseite, wie sie sind.

**Siehe auch:** [Sich zurechtfinden](help:user.start.navigation)

### Die Karte „Erste Schritte“ und die Tipps

**Zielgruppe:** Alle

Sie öffnen einen Space und wissen nicht, was Sie zuerst tun sollen. Die Karte **Erste Schritte** nennt Ihnen einen nächsten Schritt, und kurze Tipps erklären jeden Bildschirm.

![](assets/help/images/user-start-get-started--card.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Reservieren](app:/reserve). Die Karte **Erste Schritte in** Ihrem Space erscheint oben auf dem Plan.
2. Folgen Sie der angebotenen Aktion, zum Beispiel **Zeit zum Buchen wählen**.
3. Tippen Sie auf **Jetzt nicht**, um sie wegzulegen.
4. Um sie zurückzuholen, öffnen Sie oben auf dem Plan das Ansichtsmenü, das **Plan** anzeigt, und wählen Sie **Erste Schritte**.

**Gut zu wissen**

- Für Inhaber oder Administratoren sagt die Karte, was fehlt, bevor jemand buchen kann, mit **Einrichtung abschließen**.
- Tipps sind kleine Karten auf jedem Bildschirm. **Hinweis ausblenden** verbirgt einen, und **Nächster Tipp** zeigt einen anderen.
- Sie können jeden ausgeblendeten Tipp mit [Hinweise wiederherstellen](help:user.profile.settings.restore-hints) wieder anzeigen.

**Siehe auch:** [Hinweise wiederherstellen](help:user.profile.settings.restore-hints) · [Sich zurechtfinden](help:user.start.navigation)

### Ein Unternehmen mit der Einrichtungsführung der App einrichten

**Zielgruppe:** Inhaber

Richten Sie Ihr Unternehmen direkt in DesKilo ein. Die Einrichtungsführung passt sich der Art des Unternehmens, den gewählten Funktionen und den gespeicherten Einstellungen an.

**Schritte**

1. Legen Sie Ihren Space in der App an oder öffnen Sie ihn.
2. Öffnen Sie die Einrichtungsführung über das Menü des Space.
3. Wählen Sie das passende Ziel und sehen Sie sich die nötigen Aufgaben an.
4. Folgen Sie der empfohlenen Aktion, nehmen Sie die betreffenden Einstellungen vor und speichern Sie sie.
5. Prüfen Sie die Bereitschaft und klären Sie blockierte oder ungeprüfte Aufgaben, bevor Sie den echten Betrieb aufnehmen.

**Gut zu wissen**

- Der Fortschritt zeigt die gespeicherte Konfiguration, nicht den bloßen Besuch einer Aufgabe.
- Die Aufgaben hängen von der Art des Unternehmens, den aktivierten Prozessen und den Berechtigungen ab.
- Die Online-Einrichtungsanleitung ist Dokumentation, kein eigenes Konfigurationsformular.

**Siehe auch:** [Einen Workspace erstellen](help:user.start.create) · [Den Space importieren (XML)](help:user.workspace.export.space-import)

## Reservieren

Einen Platz zu buchen ist das Herzstück von DesKilo: Sie sehen sich den Plan Ihres Spaces an, wählen Tag und Uhrzeit, tippen auf einen freien Platz und bestätigen. Dieses Kapitel folgt diesem Weg und behandelt dann, was drumherum geschieht: die Regeln, denen Sie begegnen, Ein- und Auschecken, das Ändern einer Buchung und den Kalender, in dem alles Terminierte liegt.

In diesem Kapitel:
- [Die Reservierungsübersicht und der Raumplan](help:user.reserve.hub)
- [Sich auf dem Plan zurechtfinden](help:user.reserve.plan-levels)
- [Die Plätze als Liste sehen](help:user.reserve.list)
- [Tag und Uhrzeit wählen](help:user.reserve.when)
- [Tagesansicht](help:user.reserve.day-view)
- [Wochenansicht](help:user.reserve.week-view)
- [Monatsansicht](help:user.reserve.month-view)
- [Einen Platz buchen](help:user.reserve.book)
- [Das Buchungsblatt](help:user.reservations.booking-sheet)
- [Sofort einchecken, wenn Sie schon da sind](help:user.reserve.walk-up)
- [Einen ganzen Tisch, Raum oder eine ganze Etage buchen](help:user.reserve.whole-space)
- [Für jemand anderen buchen](help:user.reserve.for-someone)
- [Eine Buchung wiederholen](help:user.reserve.series)
- [Die Regeln, denen Sie beim Buchen begegnen](help:user.reserve.policies)
- [Schließtage und Feiertage](help:user.reserve.closed-days)
- [Ein- und Auschecken](help:user.reserve.check-in)
- [Einen Raumcode scannen](help:user.reserve.scan)
- [Eine Buchung ändern oder stornieren](help:user.reserve.change)
- [Wenn eine Buchung auf Bestätigung wartet](help:user.reserve.awaiting)
- [Der Kalender-Tab](help:user.reserve.calendar)
- [Tag, Woche, Monat und Liste im Kalender](help:user.reserve.calendar-views)
- [Eine Buchung im Kalender verschieben oder verlängern](help:user.reserve.calendar-move)
- [Entscheidungen, die im Kalender auf Sie warten](help:user.reserve.calendar-decisions)
- [Den Kalender filtern](help:user.reserve.calendar-filters)
- [Eine Buchung im eigenen Kalender speichern](help:user.reserve.calendar-file)

### Die Reservierungsübersicht und der Raumplan

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie möchten sehen, welche Plätze frei sind. Die Reservierungsübersicht öffnet sich auf dem Raumplan einer Etage Ihres Spaces, gezeichnet für den Tag und die Uhrzeit, die Sie gerade ansehen.

![](assets/help/images/user-reserve-hub.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Reservieren](app:/reserve).
2. Lesen Sie den Plan: Jeder Platz trägt seinen Namen, ein kleines Symbol und eine Farbe, die sagt, was er ist.
3. Tippen Sie auf einen Platz, um mit ihm zu handeln. Ein freier Platz öffnet das Buchungsblatt; Ihr eigener Platz bietet Einchecken und Stornieren an; bei dem Platz eines anderen erfahren Sie, wer ihn hat und bis wann.
4. Die Legende unter dem Datum erklärt die Farben. Sie ist auf dem Plan und in der Tages-, Wochen- und Monatsansicht dieselbe.

| Zustand | Was er bedeutet |
|---|---|
| **Frei** | Niemand hat den Platz in der gewählten Zeit. |
| **Reserviert** | Jemand hat ihn gebucht. |
| **Eingecheckt** | Die Person, die gebucht hat, ist angekommen. |
| **Meine** | Es ist Ihre Buchung. |
| **Gesperrt** | Der Platz ist außer Betrieb, zum Beispiel wegen Wartung. |
| **Geschlossen** | Der Space ist an diesem Tag geschlossen (Tages-, Wochen- und Monatsansicht). |

**Gut zu wissen**

- Ein belegter Platz zeigt, wer dort ist: einen Anfangsbuchstaben oder ein Foto, wenn die Person eines festgelegt hat und Ihr Space Fotos auf dem Plan zeigt. Ein kleiner grüner Punkt bedeutet, dass die Person die App gerade benutzt.
- Ein ganzer Tisch, Raum oder eine ganze Etage, die gebucht sind, sagen das auf dem Plan, mit dem Namen der Person, die sie hat.
- Manche Spaces zeigen weniger Zustände: Ein gebuchter und ein eingecheckter Platz sehen dann gleich aus, und gesperrt heißt **Nicht verfügbar**.
- Konnte die aktuelle Verfügbarkeit nicht geladen werden, meldet ein Banner **offline** mit der Zeit der letzten Daten und einer Schaltfläche **Erneut versuchen**, denn ein als frei gezeigter Platz kann inzwischen vergeben sein.

**Siehe auch:** [Tag und Uhrzeit wählen](help:user.reserve.when) · [Das Buchungsblatt](help:user.reservations.booking-sheet)

### Sich auf dem Plan zurechtfinden

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie möchten die Etage, den Raum oder den Tisch erreichen, den Sie im Sinn haben. Der Plan lässt sich verschieben, zoomen und von einer Etage zur anderen umschalten.

![](assets/help/images/user-reserve-plan-levels.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie oben rechts auf dem Plan auf den Namen der Etage, zum Beispiel 1. Etage, und wählen Sie eine andere. Ihre Wahl bleibt für das nächste Mal erhalten, wenn Sie die Übersicht öffnen.
2. Zoomen Sie mit zwei Fingern oder mit **Vergrößern** und **Verkleinern**. Ziehen Sie die Bildlaufleisten an den Rändern, um sich zu bewegen.
3. Tippen Sie auf **Plan an den Bildschirm anpassen**, um die ganze Etage wieder ins Bild zu holen.
4. Lesen Sie die Raumnamen in der Ecke jedes Raums. Tippen Sie auf einen Platz darin, um ihn zu buchen.

**Gut zu wissen**

- Die Etagenauswahl bietet nur dann ein Menü, wenn Ihr Space mehr als eine Etage hat.
- Eine Etage, ein Raum oder ein Tisch, der als Ganzes buchbar ist, zeigt eine eigene Schaltfläche oder reagiert auf Doppeltippen: siehe [Einen ganzen Tisch, Raum oder eine ganze Etage buchen](help:user.reserve.whole-space).

**Siehe auch:** [Die Plätze als Liste sehen](help:user.reserve.list) · [Tagesansicht](help:user.reserve.day-view)

### Die Plätze als Liste sehen

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie mögen Zeilen lieber als eine Zeichnung, oder der Plan ist auf einem kleinen Bildschirm schwer zu lesen. Die Liste zeigt dieselben Plätze, Etage für Etage und Tisch für Tisch.

![](assets/help/images/user-reserve-list.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie in [Reservieren](app:/reserve) auf **Listenansicht**, die Schaltfläche neben dem Ansichtsmenü.
2. Suchen Sie den Platz. Jede Zeile nennt ihn und sagt, ob er frei, reserviert oder Ihrer ist.
3. Tippen Sie bei einer freien Zeile auf **Reservieren**, um das Buchungsblatt zu öffnen.
4. Um zur Zeichnung zurückzukehren, tippen Sie auf **Planansicht**.

**Gut zu wissen**

- Die Liste folgt dem gewählten Tag und der gewählten Uhrzeit, genau wie der Plan.
- Sind Favoriten und Bewertungen eingeschaltet, trägt jede Zeile außerdem ein Herz (**Zu Favoriten hinzufügen**) und Sterne.

**Siehe auch:** [Tag und Uhrzeit wählen](help:user.reserve.when) · [Das Buchungsblatt](help:user.reservations.booking-sheet)

### Tag und Uhrzeit wählen

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie möchten für einen anderen Tag buchen oder für eine Zeit, die nicht jetzt ist. Die zwei Reihen von Bedienelementen oben in der Übersicht sagen, was Sie ansehen und wann.

![](assets/help/images/user-reserve-when.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie auf das Datum, zum Beispiel 14. Mai, und wählen Sie einen Tag im Kalender. Sie können bis zu einem Jahr vorausschauen.
2. Wählen Sie die Uhrzeit. Bucht Ihr Space halbe Tage, tippen Sie auf **Vormittag**, **Nachmittag** oder **Ganzer Tag**. Bucht er stundenweise oder in einem freien Zeitraum, tippen Sie auf die erste Zeit, um **Von** festzulegen, und auf die zweite, um **Bis** festzulegen.
3. Lesen Sie die Zeile unter den Bedienelementen: Sie nennt den Tag, den Zeitraum und die Stunden in der Zeitzone des Workspace und, wenn sie abweicht, in Ihrer.
4. Um zu heute zurückzukehren, tippen Sie auf **Jetzt**.

**Gut zu wissen**

- Welche Bedienelemente Sie sehen, richtet sich nach den Regeln des Spaces: Manche Spaces buchen halbe Tage, manche nur ganze Tage, manche jede Zeit in einem Raster.
- Auf dem Smartphone sind die Tagesabschnitt-Chips kleine Symbole für einen halben oder ganzen Tag. Halten Sie eines gedrückt, um seinen Namen und seine Stunden zu lesen.
- Der Plan antwortet für die gewählte Zeit: Ein als frei gezeigter Platz ist für die ganze Dauer frei.
- Wo pro halbem Tag gebucht wird, ist der Zeitraum, mit dem Sie beginnen, Ihr üblicher, festgelegt unter [Standard-Buchungszeitraum](help:user.profile.settings.default-period).

**Siehe auch:** [Die Reservierungsübersicht und der Raumplan](help:user.reserve.hub) · [Einen Platz buchen](help:user.reserve.book)

### Tagesansicht

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie möchten sehen, wer im Lauf des Tages wo ist, nicht nur in einem Moment. Die Ansicht **Tag** legt jeden Platz als Zeile entlang der Stunden aus.

![](assets/help/images/user-reserve-day-view.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie in [Reservieren](app:/reserve) das Ansichtsmenü, das zunächst **Plan** anzeigt, und wählen Sie **Tag**.
2. Wählen Sie den Tag mit der Datumsschaltfläche. Wählen Sie eine Etage mit den Chips über den Zeilen: **Alle Etagen** oder eine Etage.
3. Lesen Sie die Balken. Jeder ist eine Buchung, mit dem Namen der Person, die sie hat; Ihre heben sich in der Farbe von **Meine** ab.
4. Tippen Sie auf eine freie Strecke einer Zeile, um diesen Platz für die gewählte Zeit zu buchen. Tippen Sie auf Ihre eigene Buchung, um ihre Details zu öffnen; tippen Sie auf die einer anderen Person, um zu sehen, wer sie hält und bis wann.

**Gut zu wissen**

- Ein geschlossener Tag wird als geschlossen gezeichnet und lässt sich nicht buchen.
- Das Menü hinter dem Bedienelement **Ansicht** enthält auch **Woche** und **Monat**.

**Siehe auch:** [Wochenansicht](help:user.reserve.week-view) · [Eine Buchung ändern oder stornieren](help:user.reserve.change)

### Wochenansicht

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie möchten in den nächsten Tagen einen freien Vormittag oder Nachmittag finden. Die Ansicht **Woche** zeigt die Plätze an der Seite und die Wochentage in der Breite.

![](assets/help/images/user-reserve-week-view.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie das Ansichtsmenü und wählen Sie **Woche**.
2. Suchen Sie Ihren Tag. Jeder Tag hat zwei Zellen nebeneinander, den Vormittag und den Nachmittag. Eine gefüllte Zelle zeigt den Anfangsbuchstaben der Person, die sie hat.
3. Tippen Sie auf eine leere Zelle, um diese Tageshälfte auf diesem Platz zu buchen.
4. Tippen Sie oben auf einen Tagesnamen, um in der Ansicht **Tag** zu diesem Tag zu springen.

**Gut zu wissen**

- Geschlossene Tage sind grau und tragen ein Schließzeichen.
- Wählen Sie mit den Chips über dem Raster **Alle Etagen** oder eine Etage.

**Siehe auch:** [Tagesansicht](help:user.reserve.day-view) · [Monatsansicht](help:user.reserve.month-view)

### Monatsansicht

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie möchten wissen, an welchen Tagen noch Platz ist. Die Ansicht **Monat** zählt für jeden Tag die freien Plätze.

![](assets/help/images/user-reserve-month-view.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie das Ansichtsmenü und wählen Sie **Monat**.
2. Lesen Sie jeden Tag: die Zahl der freien Plätze von der Gesamtzahl, zum Beispiel 6/6. Geschlossene Tage zeigen **Zu**.
3. Tippen Sie auf einen Tag, um ihn in der Ansicht **Tag** zu öffnen, wo Sie sehen, wer gebucht hat.

**Gut zu wissen**

- Die Zählung umfasst alle Etagen des Spaces.
- Heute ist eingekreist.

**Siehe auch:** [Schließtage und Feiertage](help:user.reserve.closed-days) · [Tagesansicht](help:user.reserve.day-view)

### Einen Platz buchen

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie möchten einen Platz für einen bestimmten Tag und eine bestimmte Zeit. Vom Plan aus sind es wenige Tipps: der Tag, die Zeit, der Platz und eine Bestätigung.

[Interaktives Beispiel auf Englisch](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=de-desk) · Sehen Sie die Buchung von Tisch 14 aus Sicht von North Desk. Die Teilnehmerliste von Willow Yoga bleibt für North Desk unsichtbar.

**Schritte**

1. Öffnen Sie [Reservieren](app:/reserve) und wählen Sie Tag und Uhrzeit, wie unter [Tag und Uhrzeit wählen](help:user.reserve.when) beschrieben.
2. Wählen Sie die Etage, wenn Ihr Space mehrere hat.
3. Tippen Sie auf einen freien Platz. Das Buchungsblatt öffnet sich dafür.
4. Prüfen Sie die Zeile, die den Platz und den Zeitraum nennt, ändern Sie, was nötig ist, und tippen Sie auf **Reservieren**.
5. Eine Meldung bestätigt die Buchung. Tippen Sie darin auf **Details**, um die neue Buchung zu öffnen.

**Gut zu wissen**

- Es ist nichts gebucht, bis Sie auf **Reservieren** tippen.
- Wurde der Platz vor einer Sekunde vergeben, sagt Ihnen das die App, statt ihn doppelt zu buchen.
- Bricht die Verbindung ab, nachdem Sie getippt haben, können Sie auf dem Bildschirm **Ihre Buchungsanfrage** prüfen, was passiert ist, dieselbe Anfrage fortsetzen oder sie verwerfen. Eine Anfrage wird nie zweimal gebucht.
- An einem geschlossenen Tag sagt der Plan **An diesem Tag geschlossen** und bietet den nächsten offenen Tag an.

**Siehe auch:** [Das Buchungsblatt](help:user.reservations.booking-sheet) · [Die Regeln, denen Sie beim Buchen begegnen](help:user.reserve.policies)

### Das Buchungsblatt

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie haben auf einen freien Platz getippt, und das Blatt öffnet sich. Es zeigt, was Sie buchen wollen, und lässt Sie es vor der Bestätigung anpassen. Das Blatt schlägt nur vor: Die Regeln des Spaces werden geprüft, wenn Sie bestätigen.

![](assets/help/images/user-reservations-booking-sheet.de.b8fa17aa9.jpg)

**Schritte**

1. Lesen Sie die Zusammenfassung: Workspace, Etage, Tisch und Platz, für wen die Buchung gilt, der Tag, die Stunden und die Wiederholung.
2. Passen Sie den Zeitraum an. Bei halben Tagen tippen Sie auf **Vormittag**, **Nachmittag** oder **Ganzer Tag**. In einem Zeitraster legen Sie **Von** und **Bis** fest; in einem Minutenraster bestimmt ein Regler namens **Dauer** die Länge. Verschieben Sie **Von**, bleibt die Länge und **Bis** wandert mit, bis zur nächsten Buchung oder zum Ende des Tages.
3. Öffnen Sie **Weitere Optionen**, um die Buchung zu wiederholen.
4. Fügen Sie den Platz optional mit dem Herz zu Ihren Favoriten hinzu oder bewerten Sie ihn mit den Sternen.
5. Tippen Sie auf **Reservieren**.

**Gut zu wissen**

- Ist der gewählte Zeitraum nicht erlaubt, nennt eine rote Zeile unter dem Zeitraum den Grund, und **Reservieren** bleibt ausgegraut.
- Unter Ihrer Wahl steht, was diese Buchung nutzt: halbe Tage des Tarifs, zum Beispiel „Im Tarif: 13 von 46 halben Tagen genutzt“, halbe Tage einer Mehrfachkarte oder der Betrag für das, was außerhalb des Tarifs liegt. Lässt der Tarif nichts mehr zu, steht es an derselben Stelle, mit dem nächsten Schritt. Buchen Sie für jemand anderen, steht dessen Name davor. Eine Wiederholung sagt es für jeden Monat.
- Fehlt eine Angabe, zum Beispiel weil Sie die Mehrfachkarten des Mitglieds nicht sehen dürfen, sagt das Blatt, dass der Betrag auf der Abrechnung steht.
- Folgt auf demselben Platz eine weitere Buchung, sagt das Blatt, dass der Platz ab dieser Zeit reserviert ist, und beendet Ihre Buchung dort.
- Administratoren sehen **Buchen für** und, um einen Platz zu sperren, **Ressource verwalten**.
- Umfasst der gewählte Zeitraum den jetzigen Moment, erscheint ein Schalter **Sofort einchecken**, standardmäßig aus.

**Siehe auch:** [Sofort einchecken, wenn Sie schon da sind](help:user.reserve.walk-up) · [Eine Buchung wiederholen](help:user.reserve.series) · [Für jemand anderen buchen](help:user.reserve.for-someone)

### Sofort einchecken, wenn Sie schon da sind

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie stehen an einem freien Platz und möchten ihn sofort nehmen. Auf dem Plan von heute bietet das Buchungsblatt zwei Aktionen nebeneinander an.

![](assets/help/images/user-reserve-walk-up.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Reservieren](app:/reserve) auf heute, ohne eine andere Zeit zu wählen, und tippen Sie auf einen freien Platz.
2. Wählen Sie oben im Blatt **Reservieren** oder **Jetzt einchecken**.
3. **Reservieren** behält den gewählten Zeitraum. **Jetzt einchecken** schaltet auf den aktuellen Zeitraum um und markiert Sie als anwesend.
4. Tippen Sie zur Bestätigung auf **Einchecken**.

**Gut zu wissen**

- Das Einchecken endet dort, wo die nächste Buchung auf diesem Platz beginnt, und das Blatt sagt es Ihnen.
- Ein spontanes Einchecken muss heute beginnen.
- Wo pro halbem Tag gebucht wird, endet das Einchecken mit dem aktuellen halben Tag oder mit dem Tag, wenn Ihr üblicher Zeitraum der ganze Tag ist.

**Siehe auch:** [Ein- und Auschecken](help:user.reserve.check-in) · [Die Regeln, denen Sie beim Buchen begegnen](help:user.reserve.policies)

### Einen ganzen Tisch, Raum oder eine ganze Etage buchen

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie brauchen den ganzen Tisch, den ganzen Raum oder die ganze Etage, für eine Besprechung oder einen Tag. Spaces, die dafür eingerichtet sind, lassen sich als Ganzes buchen.

![](assets/help/images/user-reserve-whole-space.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie auf dem Plan doppelt auf den Tisch, den Raum oder die leere Etage. Für eine Etage können Sie auch auf **Etage reservieren** tippen, die Schaltfläche unter der Etagenauswahl.
2. Das Blatt nennt den Space, den Zeitraum und, falls es einen gibt, den **Preis je Halbtag**.
3. Tippen Sie auf **Einchecken**, um ihn jetzt zu nehmen, oder auf **Reservieren**, um ihn für den gezeigten Zeitraum zu buchen.
4. Wählen Sie im Buchungsblatt, das sich öffnet, den Zeitraum und tippen Sie auf **Reservieren**.

**Gut zu wissen**

- Ein Mitglied braucht das Recht, ganze Spaces zu buchen; Inhaber und Administratoren haben es. Ohne dieses Recht sagt das Blatt **Sie dürfen keinen ganzen Tisch, kein Büro und keine ganze Etage reservieren.**
- Ein ganzer Space lässt sich nicht buchen, solange einer seiner Plätze in diesem Zeitraum belegt ist, und kein Platz lässt sich buchen, solange sein Tisch, Raum oder seine Etage als Ganzes gebucht ist.
- Verlangt der Inhaber eine Freigabe, sperrt eine Buchung eines ganzen Spaces den Space sofort und wartet auf die Prüfenden; lehnen sie ab, wird sie storniert.

**Siehe auch:** [Wenn eine Buchung auf Bestätigung wartet](help:user.reserve.awaiting) · [Einen Raumcode scannen](help:user.reserve.scan)

### Für jemand anderen buchen

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten einen Platz im Namen eines Mitglieds buchen. Administratoren können das Mitglied im Buchungsblatt auswählen.

![](assets/help/images/user-reserve-for-someone.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie in [Reservieren](app:/reserve) auf einen freien Platz, um das Buchungsblatt zu öffnen.
2. Öffnen Sie **Buchen für** und wählen Sie das Mitglied.
3. Die Zusammenfassung lautet nun **Buchung für** dieses Mitglied, und die Schaltfläche wechselt zu **Zur Bestätigung senden**.
4. Tippen Sie auf **Zur Bestätigung senden**. Eine Meldung lautet **Zur Bestätigung an** das Mitglied **gesendet**.

**Gut zu wissen**

- Für eine Person ohne Konto heißt die Schaltfläche **Reservieren**: Sie kann nicht bestätigen, die Buchung gilt also sofort und eine Meldung nennt, für wen reserviert ist.
- Das Mitglied muss zustimmen, bevor die Buchung besteht. Es findet die Anfrage in seinem Kalender und in seinen Benachrichtigungen.
- Eine für jemand anderen gemachte Buchung wird nie eingecheckt und kann sich nicht wiederholen.
- Das Feld **Buchen für** erscheint nur, wenn der Inhaber Administratoren erlaubt, für Mitglieder zu buchen. Für eine ganze Etage entscheidet der Inhaber, wer sie zuweisen darf.

**Siehe auch:** [Wenn eine Buchung auf Bestätigung wartet](help:user.reserve.awaiting) · [Entscheidungen, die im Kalender auf Sie warten](help:user.reserve.calendar-decisions)

### Eine Buchung wiederholen

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie sitzen jeden Dienstag am selben Platz oder einen Monat lang an jedem Werktag. Eine wiederkehrende Buchung legt alle Termine auf einmal an.

![](assets/help/images/user-reserve-series.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie das Buchungsblatt auf einem freien Platz und am ersten gewünschten Tag.
2. Öffnen Sie **Weitere Optionen**.
3. Wählen Sie unter **Wiederholen** **Täglich**, **Jeden Werktag** oder **Wöchentlich**. Standard ist **Keine Wiederholung**.
4. Legen Sie **Wiederholen bis** fest, das letzte Datum. Das Blatt schlägt vier Wochen im Voraus vor.
5. Tippen Sie auf **Reservieren**. Ein Dialog sagt Ihnen, wie viele Buchungen angelegt wurden.

**Gut zu wissen**

- Termine, die sich nicht buchen ließen, sind im Dialog aufgelistet und werden übersprungen. Die übrigen bleiben bestehen.
- Um eine wiederkehrende Buchung zu stornieren, öffnen Sie einen ihrer Termine und wählen **Diesen Termin stornieren** oder **Diesen und folgende stornieren**.
- Sie können eine einzelne Buchung auch über **Zeit ändern** in ihren Details in eine wiederkehrende verwandeln.
- Wiederholen wird nicht angeboten, wenn Sie für jemand anderen buchen.

**Siehe auch:** [Eine Buchung ändern oder stornieren](help:user.reserve.change) · [Das Buchungsblatt](help:user.reservations.booking-sheet)

### Die Regeln, denen Sie beim Buchen begegnen

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie wollten buchen, und die App hat abgelehnt, oder Sie fragen sich, was erlaubt ist. Ihr Inhaber legt die Regeln des Spaces fest; das ist, was Sie davon sehen.

| Regel | Was Sie sehen |
|---|---|
| Öffnungszeiten und offene Tage | Der Plan und die Ansichten folgen dem Arbeitstag, standardmäßig 08:00 bis 17:00 Uhr, mit der Teilung der halben Tage um 12:00 Uhr. Ein geschlossener Tag sagt **An diesem Tag geschlossen**. |
| Außerhalb der Öffnungszeiten | Hängt vom Space ab. Aus: **Buchungen außerhalb der Öffnungszeiten sind nicht erlaubt.** Nur spontan: Sie können vor Ort einchecken, aber nicht im Voraus buchen. Frei: erlaubt, nie gezählt oder berechnet. Berechnet: erlaubt und als Nutzung gezählt, außer an einem Tag, an dem Sie bereits eine reguläre Buchung haben. |
| Vergangene Buchungen | Eine Buchung an einem Tag, der bereits zu Ende ist, wird abgelehnt, es sei denn, der Inhaber erlaubt vergangene Buchungen: **Diese Buchung liegt vollständig in der Vergangenheit.** Früher am selben Tag wird sie als vergangener Besuch erfasst. |
| Grenzen | Eine Buchung hat einen weitesten Horizont (**Zu weit voraus**, standardmäßig 90 Tage), eine kürzeste und eine längste Dauer (**Zu kurz**, **Zu lang**) und endet an dem Tag, an dem sie beginnt. |
| Ein Platz zur Zeit | Standardmäßig dürfen Sie in einem Zeitraum eine Buchung haben: **Sie haben in diesem Zeitraum bereits eine Buchung**. Ein Administrator kann Ihnen mehr erlauben. |
| Reservierungslimit | **Reservierungslimit erreicht**, wenn Sie die meisten offenen Buchungen halten, die Ihnen erlaubt sind. |
| Tage in Ihrem Tarif | Sind die Tage Ihres Tarifs aufgebraucht, gilt die Einstellung des Inhabers für Sie: Buchungen können enden, Sie werden eventuell gebeten, ein Paket zu kaufen, oder die zusätzlichen Tage werden berechnet. Was gilt, sagt das Buchungsblatt, bevor Sie auf **Reservieren** tippen. |

**Schritte**

1. Wird ein Zeitraum abgelehnt, lesen Sie die rote Zeile darunter im Buchungsblatt.
2. Ändern Sie den Tag, die Zeit oder den Platz, oder fragen Sie einen Administrator.
3. Sind Ihre Tage aufgebraucht, öffnen Sie [Finanzen](app:/money), um Ihren Tarif zu sehen, und tippen Sie, wo angeboten, auf **Zusätzliche halbe Tage beantragen**.

**Gut zu wissen**

- Dieselben Regeln gelten auf dem Plan, in der Reservierungsübersicht, bei einem gescannten Code und am Kiosk an der Wand.
- Die App prüft einen Zeitraum, bevor sie ihn anbietet, daher erscheinen die meisten Ablehnungen im Blatt und nicht erst nach dem Tippen.

**Siehe auch:** [Buchungsrichtlinien](help:user.workspace.availability.policies) · [Gleichzeitige Reservierungen](help:user.members.simultaneous) · [Reservierungslimit](help:user.members.reservation-limit)

### Schließtage und Feiertage

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie möchten wissen, warum ein Tag nicht buchbar ist. Ihr Space ist an manchen Wochentagen und an den vom Inhaber hinzugefügten Schließtagen geschlossen, zum Beispiel an Feiertagen.

![](assets/help/images/user-reserve-closed-days.de.b8fa17aa9.jpg)

**Schritte**

1. Wählen Sie den Tag in [Reservieren](app:/reserve). Ein geschlossener Tag zeigt ein Banner, **An diesem Tag geschlossen**.
2. Tippen Sie auf die Abkürzung im Banner, die „Anzeigen“ und den nächsten offenen Tag nennt, um dorthin zu springen.
3. In **Monat** zeigen geschlossene Tage **Zu**; in **Woche** sind sie grau mit einem Zeichen; in **Tag** sind sie als geschlossen markiert, unter dem Legendeneintrag **Geschlossen**.
4. Im Kalender sind geschlossene Tage schattiert, und ein Tag, den der Inhaber aus einem Grund geschlossen hat, nennt ihn.

**Gut zu wissen**

- An einem geschlossenen Tag tragen die Plätze das Symbol für gesperrt und lassen sich weder buchen noch einchecken.
- Feiertage erscheinen genau wie jeder andere Schließtag.

**Siehe auch:** [Monatsansicht](help:user.reserve.month-view) · [Schließtage](help:user.workspace.availability.closure-days) · [Offene Wochentage](help:user.workspace.availability.open-weekdays)

### Ein- und Auschecken

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie kommen an Ihrem Platz an und gehen später wieder. Einchecken sagt, dass Sie da sind; Auschecken gibt frei, was Sie nicht mehr brauchen.

![](assets/help/images/user-reserve-check-in.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Reservieren](app:/reserve), suchen Sie den Tag Ihrer Buchung und tippen Sie auf Ihren eigenen Platz, den mit der Markierung **Meine**.
2. Tippen Sie auf **Einchecken**. Ist es ausgegraut, sagt es Ihnen, wann es öffnet, zum Beispiel „Einchecken ab 14. Mai“.
3. Wenn Sie gehen, tippen Sie erneut auf Ihren Platz und dann auf **Auschecken**. Der Rest der Buchung wird sofort für andere freigegeben.
4. Die Buchung lautet dann **Abgeschlossen: ausgecheckt um** und die Uhrzeit.

**Gut zu wissen**

- Das Einchecken öffnet 15 Minuten vor dem Beginn oder einen Rasterschritt vorher, wenn das Raster gröber ist. Wo pro halbem Tag, pro Tag oder pro echter Stunde gebucht wird, öffnet es für den ganzen Tag der Buchung.
- Es schließt, wenn die Buchung endet: **Diese Reservierung ist vorbei — Einchecken ist nicht mehr möglich.**
- Sind Sie noch an einem anderen Ort eingecheckt, checken Sie dort zuerst aus.
- Ist das automatische Ein- und Auschecken an, schließt sich eine Buchung, die niemand ein- oder ausgecheckt hat, selbst ab, sobald ihre Zeit vorbei ist. Ohne diese Funktion lautet eine Buchung, bei der Sie nicht eingecheckt haben, **Dieser Zeitraum ist ohne Check-in vorbei.**
- An einem Kiosk an der Wand checken Sie mit Ihrem Badge ein; siehe [Ihr Badge](help:user.profile.settings.badge) und [NFC-Badge-Check-in](help:user.badges.nfc).

**Siehe auch:** [Einen Raumcode scannen](help:user.reserve.scan) · [Eine Buchung ändern oder stornieren](help:user.reserve.change)

### Einen Raumcode scannen

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie stehen vor einem Tisch, einem Raum oder einem Platz mit einer QR-Karte oder vor einem Stuhl mit einem NFC-Tag. Das Scannen zeigt, was Sie dort tun können, ohne den Plan zu durchsuchen.

![](assets/help/images/user-reserve-scan.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie in [Reservieren](app:/reserve) auf **Raumcode scannen**, das Scannersymbol oben auf dem Bildschirm.
2. Richten Sie die Kamera auf die Karte oder tippen Sie die aufgedruckte Nummer bei **Code** ein und tippen Sie auf **Bestätigen**. Halten Sie Ihr Smartphone an den NFC-Tag eines Stuhls, wo das Gerät es unterstützt.
3. Wählen Sie bei einem Platz **Einchecken**, **Reservieren** oder **Auschecken**, dieselben Aktionen wie am Kiosk, ohne den Badge-Schritt.
4. Bei einem Tisch, einem Büro oder einer Etage zeigt das Blatt Zustand, Zeitraum und **Preis je Halbtag**; tippen Sie auf **Einchecken**, **Reservieren** oder **Auf dem Plan anzeigen**.

**Gut zu wissen**

- Hat jemand anderes den Space, sagt das Blatt, wer, und bietet an, dieser Person eine Nachricht zu schreiben.
- Ein Code, der nicht aus diesem Workspace stammt, sagt **Kein Raumcode dieses Workspace.** Ein entfernter Space sagt **Dieser Code passt zu keinem Raum mehr.**
- Im Browser ist die Kamera nicht verfügbar: Tippen Sie stattdessen den Code ein. Ein NFC-Tag identifiziert nur Plätze.
- Das Scannersymbol erscheint nur, wenn Ihr Space QR-Codes verwendet.

**Siehe auch:** [Einen ganzen Tisch, Raum oder eine ganze Etage buchen](help:user.reserve.whole-space) · [Ein- und Auschecken](help:user.reserve.check-in)

### Eine Buchung ändern oder stornieren

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Ihre Pläne haben sich geändert. Sie können eine Buchung verschieben, verkürzen, verlängern oder stornieren, solange sie nicht genutzt wurde.

![](assets/help/images/user-reserve-change.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie die Buchung: Tippen Sie in der Ansicht **Tag** oder **Woche** darauf, im Kalender, oder tippen Sie auf **Details** in der Meldung, die auf eine Buchung folgt.
2. Bei einer Buchung, die noch nicht begonnen hat, tippen Sie auf **Zeit ändern**, um einen anderen Zeitraum zu wählen, oder auf **Reservierung stornieren**, um sie zu entfernen. Im Kalender können Sie sie auch [auf ihre neue Zeit ziehen](help:user.reserve.calendar-move).
   Eine Platzbuchung bietet außerdem **Platz ändern**: Tippen Sie auf dem Plan auf einen freien Platz, und die Buchung wird in einem Schritt dorthin verlegt, mit ihrer Zeit. Nichts wird storniert, Ihr bisheriger Platz geht unterwegs also nicht verloren.
3. Wählen Sie bei einer wiederkehrenden Buchung **Diesen Termin stornieren** oder **Diesen und folgende stornieren**.
4. Bei einer Buchung, in die Sie eingecheckt sind, erscheinen **Länger bleiben** und **Früher beenden**, wenn die Regeln des Spaces ein späteres oder früheres Ende erlauben. Der Beginn verschiebt sich nicht.
5. Tippen Sie bei einer Buchung, die begonnen hat, eingecheckt oder abgeschlossen ist, und wenn Ihr Space Löschanfragen erlaubt, auf **Löschung beantragen**, nennen Sie auf Wunsch einen Grund und tippen Sie auf **Anfrage senden**.

**Gut zu wissen**

- **Löschung beantragen** löscht nichts: Ein Inhaber oder Administrator entscheidet, ob das Einchecken nur vergessen wurde, dann bleibt die Buchung, oder ob die Buchung nie genutzt wurde, dann wird sie entfernt.
- Ein Administrator, oder wer Reservierungen verwalten darf, kann dasselbe mit der Buchung eines anderen tun: Aus dem Plan, dem Kalender oder der Seite des Mitglieds öffnet sich dieselbe Ansicht. Sie nennt, wessen Buchung es ist, und bietet **Zeit ändern**, **Platz ändern** und **Reservierung stornieren**. Das Mitglied wird informiert. Eine gemietete Buchung kann so nur storniert werden.
- Steht die Miete einer Buchung schon auf einer Rechnung, nennt die App diese Rechnung, bevor die Buchung storniert wird.
- Eine Buchung, über die noch entschieden wird, behält bis dahin ihren Platz und ihre Zeiten. Stornieren lässt sie sich.
- Wo Buchungen eines ganzen Tisches, Raums oder einer Etage eine Freigabe brauchen, bekommt eine solche Buchung nicht mehr Zeit: Buchen Sie dafür neu.
- **Auf dem Plan anzeigen** springt zum Platz auf dem Plan.

**Siehe auch:** [Ein- und Auschecken](help:user.reserve.check-in) · [Eine Buchung im eigenen Kalender speichern](help:user.reserve.calendar-file) · [Eine Buchung wiederholen](help:user.reserve.series)

### Wenn eine Buchung auf Bestätigung wartet

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Eine Buchung oder Anfrage lautet **wartet auf Bestätigung**. Das heißt nicht, dass etwas schiefgegangen ist: Jemand muss noch Ja sagen.

**Schritte**

1. Sehen Sie nach, was wartet: Der Kalender listet es mit den Worten **wartet auf Bestätigung**, und eine an Sie gerichtete Entscheidung steht unter **Hinweise**. Die Buchung selbst zeigt **Wartet auf eine Entscheidung** im Kalender, in Ihren Buchungen und auf der Seite des Mitglieds.
2. Ist es Ihre Entscheidung, tippen Sie dort auf **Annehmen** oder auf das Kreuz.
3. Warten Sie auf jemand anderen, ist von Ihnen nichts nötig; die Antwort kommt als Benachrichtigung und im Kalender.

Was auf eine Bestätigung wartet:

- Eine Buchung, die ein Administrator für Sie gemacht hat: Sie bestätigen sie.
- Eine Buchung eines ganzen Spaces, wenn der Inhaber verlangt, dass Prüfende sie freigeben. Der Space bleibt gesperrt, solange sie wartet, und eine Ablehnung storniert die Buchung.
- Eine Anfrage, eine bereits begonnene, eingecheckte oder abgeschlossene Buchung zu löschen.

**Gut zu wissen**

- Wer prüfen darf und wie viele zustimmen müssen, ist die Regel des Inhabers; siehe [Validierungsregeln](help:user.validation.overview).
- Eine Anfrage zeigt ihren Fortschritt, zum Beispiel 1/2 Validierungen, und später ihr Ergebnis: bestätigt, abgelehnt, zurückgewiesen oder abgelaufen.

**Siehe auch:** [Für jemand anderen buchen](help:user.reserve.for-someone) · [Entscheidungen, die im Kalender auf Sie warten](help:user.reserve.calendar-decisions)

### Der Kalender-Tab

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie möchten alles Terminierte an einem Ort: Ihre Buchungen, Kurse, Hinweise, Nachrichten, fällige Zahlungen. Der Kalender zeigt alles an seinem Tag und zu seiner Uhrzeit, und jeder Eintrag öffnet seine Quelle.

![](assets/help/images/user-reserve-calendar.de.b254ff59b.jpg)

**Schritte**

1. Öffnen Sie [Kalender](app:/calendar). **Mein Kalender** enthält Ihre eigenen Termine; **Plätze** zeigt, wer welchen Platz hat. Wer die Kurse plant, hat außerdem **Kurse**.
2. Blättern Sie mit den Pfeilen, oder wischen Sie auf dem Smartphone seitwärts. **Heute** bringt Sie zurück.
3. Tippen Sie auf einen Eintrag, um ihn zu öffnen: Eine Buchung öffnet ihre Details, eine Nachricht ihre Unterhaltung, eine Rechnung ihr Blatt.
4. Zum Buchen tippen Sie in **Plätze** auf freie Zeit: **Neue Buchung** öffnet sich mit dem Platz und der Uhrzeit.

**Gut zu wissen**

- Die Buchungen in **Plätze** sehen alle im Space, weil der Plan allen die Belegung zeigt. Nachrichten und Geld bleiben privat für Sie und für die Personen, die die Regeln des Spaces zulassen.
- Mit der Finanz- oder Mitgliederberechtigung öffnen Sie in **Filter** den Kalender eines anderen Mitglieds. Was der Server nicht erlaubt, wird über den Tagen genannt und sieht nie wie ein leerer Tag aus.
- Stellen Sie Rechnungen im Verkauf aus, steht Projektarbeit mit Datum und Uhrzeit, etwa erfasste Zeit, im Kalender und öffnet ihr Projekt. Arbeit ohne Uhrzeit und das Projekt selbst stehen nicht darin.
- Ihr Space kann den Kalender auf Buchungen oder auf eine Liste beschränken.

**Siehe auch:** [Tag, Woche, Monat und Liste im Kalender](help:user.reserve.calendar-views) · [Eine Buchung im Kalender verschieben oder verlängern](help:user.reserve.calendar-move) · [Eine Buchung im eigenen Kalender speichern](help:user.reserve.calendar-file)

### Tag, Woche, Monat und Liste im Kalender

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie möchten einen Tag, eine Woche oder einen Monat auf einen Blick sehen oder als Liste lesen.

![](assets/help/images/user-reserve-calendar-views.de.b254ff59b.jpg)

**Schritte**

1. Wählen Sie über den Tagen **Tag**, **3 Tage**, **Woche** oder **Monat**. Ist wenig Platz, steht die Auswahl hinter der Schaltfläche **Ansicht**.
2. Wählen Sie die Form: **Kalender** setzt die Einträge auf ihre Stunden, **Liste** stellt sie untereinander, und in **Plätze** gibt **Nach Platz** jedem Platz eine Zeile.
3. Tippen Sie in **Monat** auf einen Tag: Auf dem Smartphone stehen seine Einträge unter dem Monat, am Computer öffnet sich der Tag.
4. Geschlossene Tage und Stunden sind schattiert; ein aus einem Grund geschlossener Tag nennt ihn.

**Gut zu wissen**

- Einträge zur selben Stunde stehen nebeneinander. Enthält ein Tag mehr, als hineinpasst, sagt eine Zahl, wie viele; tippen Sie darauf, um alle zu sehen.
- Der Kalender zeigt auch das Fälligkeitsdatum einer Zahlung und jede geplante Ausgabe, die fällig wird.
- Mit der Tastatur: T geht zu heute, D, W und M wählen Tag, Woche und Monat, A die Liste. Die Pfeiltasten gehen von Eintrag zu Eintrag, und die Eingabetaste öffnet einen.
- Halten Sie Strg gedrückt und drehen Sie das Mausrad, um die Stunden höher oder niedriger zu machen.

**Siehe auch:** [Der Kalender-Tab](help:user.reserve.calendar) · [Schließtage und Feiertage](help:user.reserve.closed-days)

### Eine Buchung im Kalender verschieben oder verlängern

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Ihre Pläne haben sich geändert. Nehmen Sie die Buchung im Kalender und setzen Sie sie dorthin, wo sie hingehört; storniert wird dabei nichts.

**Schritte**

1. Öffnen Sie [Kalender](app:/calendar) und zeigen Sie die Tage, die Sie brauchen.
2. Ziehen Sie die Buchung auf ihren neuen Tag oder ihre neue Uhrzeit. Auf dem Smartphone halten Sie sie, bis sie sich löst, und bewegen sie dann.
3. Um sie zu verlängern oder zu kürzen, ziehen Sie an ihrem Ende.
4. Für einen anderen Platz wählen Sie in **Plätze** die Form **Nach Platz** und ziehen die Buchung in die Zeile dieses Platzes.
5. Eine Meldung bestätigt die neue Zeit. **Rückgängig** setzt die Buchung zurück.

**Gut zu wissen**

- Solange Sie sie halten, sagt der Kalender, ob sie passt. Ist der Platz vergeben oder der Space geschlossen, ändert sich nichts.
- Sie verschieben Ihre eigenen Buchungen. Wer Reservierungen verwalten darf, verschiebt die aller Mitglieder; die App fragt vorher, weil das Mitglied informiert wird.
- Eine Buchung, die begonnen hat, behält ihren Beginn und ihren Platz. Eine, die auf eine Entscheidung wartet, und eine gemietete bleiben, wie sie sind.
- Mit der Tastatur: Die Leertaste nimmt die Buchung, die Pfeiltasten tragen sie, mit der Umschalttaste nur ihr Ende, die Leertaste setzt sie ab, und Esc setzt sie zurück.

**Siehe auch:** [Eine Buchung ändern oder stornieren](help:user.reserve.change) · [Tag, Woche, Monat und Liste im Kalender](help:user.reserve.calendar-views)

### Entscheidungen, die im Kalender auf Sie warten

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie wurden gebeten, etwas zu bestätigen. Die Zahl an **Hinweise** im Kalender sagt, wie viele Entscheidungen auf Sie warten.

![](assets/help/images/user-reserve-calendar-decisions.de.b254ff59b.jpg)

**Schritte**

1. Öffnen Sie [Kalender](app:/calendar) und wählen Sie **Hinweise**. Jede wartende Entscheidung ist eine Karte mit einem kurzen Text und dem Datum, an dem sie gesendet wurde.
2. Lesen Sie die Karte. Sie kann zeigen, wie viele Validierungen sie hat, zum Beispiel 1/2 Validierungen.
3. Tippen Sie auf **Annehmen**, um zuzustimmen, oder auf das Kreuz, um abzulehnen.

**Gut zu wissen**

- Haben Sie geantwortet, bleibt die Entscheidung mit ihrem Ergebnis in der Liste.
- Hat Ihr Kalender keine **Hinweise**, stehen die Entscheidungen über **Mein Kalender**, unter **Zu entscheiden**.

**Siehe auch:** [Wenn eine Buchung auf Bestätigung wartet](help:user.reserve.awaiting) · [Validierungsregeln](help:user.validation.overview)

### Den Kalender filtern

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie suchen nur Buchungen oder nur einen Raum. **Filter** zeigt, was Sie brauchen, und lässt den Rest weg.

![](assets/help/images/user-reserve-calendar-filters.de.b254ff59b.jpg)

**Schritte**

1. Öffnen Sie **Mein Kalender**, **Plätze** oder **Kurse** und tippen Sie auf **Filter**.
2. Wählen Sie in **Mein Kalender** eine oder mehrere Arten, etwa **Buchungen**, **Kurse** oder **Fällige Zahlungen**; **Alle** zeigt jede Art. In **Plätze** wählen Sie die Ebene, die Art des Platzes, das Mitglied oder den Status, in **Kurse** den Kurs, die Fachkraft oder den Raum.
3. Was Sie gewählt haben, steht über den Tagen. Tippen Sie auf das Kreuz daran, um es wieder wegzunehmen.

**Gut zu wissen**

- Welche Arten angeboten werden, hängt davon ab, was Ihr Space eingeschaltet hat, zum Beispiel Validierungen.
- Sind Kurse eingeschaltet, zeigt **Kurse** die Kurse, die Sie gebucht haben, auf die Sie warten oder die Sie leiten, mit Raum und Uhrzeit. Tippen Sie auf einen, um ihn zu öffnen.
- Ein Link auf die Seite öffnet dieselben Tage in derselben Ansicht.

**Siehe auch:** [Der Kalender-Tab](help:user.reserve.calendar) · [Tag, Woche, Monat und Liste im Kalender](help:user.reserve.calendar-views)

### Eine Buchung im eigenen Kalender speichern

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie möchten eine Buchung, oder alles auf dem Bildschirm, im Kalender Ihres Smartphones oder Computers haben. Die App schreibt eine Standard-Kalenderdatei, die Google, Outlook, Apple und andere importieren.

![](assets/help/images/user-reserve-calendar-file.de.b254ff59b.jpg)

**Schritte**

1. Für eine Buchung öffnen Sie sie und tippen auf **Kalenderdatei speichern**. Lesen Sie die Vorschau: den **Termin**, **Wann**, **Ort**, **Status** und den Namen der **Datei**. Öffnen Sie **Dateiinhalt**, um die Datei selbst zu lesen.
2. Tippen Sie auf **Speichern**. Die App speichert die Datei, meist in Ihrem Download-Ordner, und sagt Ihnen, wo; öffnen Sie sie mit Ihrem Kalender.
3. Für alles auf dem Bildschirm öffnen Sie den [Kalender](app:/calendar), wählen die Tage und die Filter und tippen im Menü über den Tagen auf **Als Kalenderdatei speichern**.

**Gut zu wissen**

- Die Datei einer Buchung enthält die Zeit, den Ort, den Namen des Workspace und ob die Buchung bestätigt oder storniert ist. Keinen Betrag, keinen Namen, keine E-Mail-Adresse. Die Datei des Kalenders sagt, was der Bildschirm sagt, auch Namen und Beträge.
- Sie ist eine Momentaufnahme: Ändert sich eine Buchung später, ändert sich eine bereits gespeicherte Datei nicht.
- Hat sich die Buchung zwischen der Vorschau und **Speichern** geändert, wird nichts geschrieben, und die Vorschau aktualisiert sich.
- Ihr Inhaber kann diese Funktion ausschalten.

**Siehe auch:** [Eine Buchung ändern oder stornieren](help:user.reserve.change) · [Der Kalender-Tab](help:user.reserve.calendar)

## Zusammenarbeiten: Mitglieder, Anfragen, Nachrichten und das weitere Netzwerk

In diesem Kapitel:
- [Das Mitgliederverzeichnis](help:user.collaborate.directory) und [die Seite eines Mitglieds](help:user.collaborate.member-page)
- [Einem Mitglied schreiben](help:user.collaborate.contact)
- [Ereignisse und Bestätigungen](help:user.collaborate.events), [annehmen oder ablehnen](help:user.collaborate.accept) und [Was auf Sie wartet](help:user.collaborate.attention)
- [Validierungsregeln, Bereich für Bereich](help:user.validation.overview) (Administratoren und Inhaber)
- [Nachrichten](help:user.collaborate.messages), [neue Unterhaltungen und Gruppen](help:user.collaborate.messages-new), [Nachrichtenanfragen](help:user.collaborate.message-requests) und [Blockieren](help:user.collaborate.block)
- [Benachrichtigungen](help:user.collaborate.notifications)
- [Entdecken](help:user.collaborate.discover), [Ihr öffentliches Profil](help:user.collaborate.public-profile) und [Ihre Besuche als Gast](help:user.collaborate.guest-visits)

### Das Mitgliederverzeichnis

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie möchten sehen, wer in Ihrem Workspace ist, wer heute da ist und wer gleich kommt.

![](assets/help/images/user-collaborate-directory.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Mitglieder](app:/directory) im Menü (oder in der unteren Leiste, wenn Sie den klassischen Navigationsstil gewählt haben).
2. Lesen Sie jede Karte: Foto oder Initialen, Name, Rollenabzeichen (**Inhaber** oder **Administrator:in**; einfache Mitglieder tragen keines), die Statuszeile der Person und zwei kleine Chips.
3. Lesen Sie die Chips. Der erste ist die Buchung: **Eingecheckt** mit dem Platz, **Jetzt reserviert** oder die nächste Buchung (Tag, Uhrzeit, Platz). Der zweite sagt **Online** oder wann die Person zuletzt gesehen wurde.
4. Tippen Sie auf eine Karte, um [die Seite des Mitglieds](help:user.collaborate.member-page) zu öffnen.
5. Ziehen Sie die Liste nach unten, um sie zu aktualisieren.

**Gut zu wissen**

- Es werden nur aktive Mitglieder aufgelistet, in alphabetischer Reihenfolge.
- In der Liste steht keine E-Mail-Adresse. Administratoren und Inhaber finden eine Person über ihre Adresse und lesen sie auf der Seite der Person. Mitglieder sehen keine Adresse: Zwischen Mitgliedern bleibt der Kontakt freiwillig.
- Hat Ihr Inhaber eine WhatsApp-Gruppe eingerichtet, steht über der Liste eine Zeile **WhatsApp-Gruppe öffnen**.

**Siehe auch:** [Die Seite eines Mitglieds](help:user.collaborate.member-page) · [Einem Mitglied schreiben](help:user.collaborate.contact)

### Die Seite eines Mitglieds

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie möchten wissen, ob ein Kollege oder eine Kollegin da ist, wann er oder sie als Nächstes kommt und wie Sie ihn oder sie erreichen.

![](assets/help/images/user-collaborate-member-page.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie in [Mitglieder](app:/directory) auf eine Karte.
2. Lesen Sie die obere Karte: Foto, Rolle, Anwesenheit und die eigene Statuszeile der Person. Weiter unten sehen Sie, wie lange sie schon Mitglied ist.
3. Lesen Sie **Gerade jetzt**: ob die Person eingecheckt ist, in dieser Minute eine Buchung hat oder wann ihre nächste Buchung ist. Tippen Sie auf eine Buchung, um sie zu öffnen.
4. Nutzen Sie die Schaltflächen: **Nachrichten**, **Auf WhatsApp schreiben** und, für Administratoren, **E-Mail**.

**Gut zu wissen**

- **Kontakt** zeigt eine WhatsApp-Nummer nur, wenn die Person sich entschieden hat, sie zu teilen.
- Wo Sie sie sehen dürfen, stehen Geldwerte (offene Rechnungen, Zahlungen, der laufende Monat) auf derselben Seite. Ihre eigenen sehen Sie immer; die einer anderen Person nur mit dem Recht, Finanzen einzusehen.
- Administratoren und Inhaber erhalten außerdem einen Bereich **Verwalten** mit **Mitgliedschaft**, **Buchungsregeln**, **Abrechnung** und **Ausweise & Zugang**, wobei jede Zeile ihren aktuellen Wert zeigt.

**Siehe auch:** [Einem Mitglied schreiben](help:user.collaborate.contact) · [Die Aktionen des Mitglieds](help:user.members.actions)

### Einem Mitglied schreiben

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie möchten einen Kollegen oder eine Kollegin etwas fragen, ohne den Workspace zu verlassen.

![](assets/help/images/user-collaborate-contact.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Mitglieder](app:/directory), tippen Sie auf eine Karte, um die Seite des Mitglieds zu öffnen, und tippen Sie dann auf **Nachrichten**.
2. Schreiben Sie in das Feld **Ihre Nachricht**.
3. Tippen Sie auf **Senden**.

**Gut zu wissen**

- Nachrichten lesen sich von der ältesten zur neuesten, unter Tagestrennern. Ein Haken unter Ihrer Nachricht bedeutet, dass sie zugestellt wurde; ein blauer Doppelhaken bedeutet, dass sie gelesen wurde.
- Tippen Sie auf **…** neben einer Sprechblase für die Nachrichtenaktionen (mit einem Emoji reagieren, markieren, kopieren, innerhalb von 15 Minuten bearbeiten, weiterleiten, löschen). Die Büroklammer hängt eine Reservierung oder einen Space an; die andere Person sieht einen Link, der sie öffnet.
- Dafür braucht Ihr Workspace die Funktion **Mitglieder-Benachrichtigungen**.

**Siehe auch:** [Nachrichten](help:user.collaborate.messages)

### Ereignisse und Bestätigungen

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie möchten sehen, was im Workspace geschehen ist und was auf eine Antwort wartet.

![](assets/help/images/user-collaborate-events.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie in der oberen Leiste auf **Ereignisse** (das Ablagesymbol mit einer Zahl) oder öffnen Sie [Ereignisse](app:/events) im Menü. Die Seite öffnet sich auf **Hinweise**.
2. Lesen Sie oben **Zu entscheiden**: Anfragen, die Sie brauchen. Was auf jemand anderen wartet, ist unter **Wartet auf andere** zugeklappt; tippen Sie darauf, um zu sehen, auf wen.
3. Lesen Sie den Verlauf darunter. Jede Zeile sagt, was geschehen ist; eine Sanduhr bedeutet ausstehend, ein grüner Haken bedeutet bestätigt. Geldzeilen zeigen, wer sie validiert hat und wann.
4. Tippen Sie auf **Filter** und grenzen Sie den Verlauf mit den Chips ein: **Alle**, **Nachrichten**, **Reservierung**, **Check-ins**, **Finanzen**, **Mitglieder**, dann **Ungelesen** oder **Gelesen**.
5. Tippen Sie neben **Gruppieren nach** auf **Typ**, **Datum** oder **Mitglied**, um den Verlauf in Gruppen zu falten; tippen Sie auf das Gruppensymbol, um zur flachen Liste zurückzukehren.

**Gut zu wissen**

- Ein Ereignis entsteht, sobald etwas gebucht, geändert oder storniert wird, eine Zahlung oder Ausgabe erfasst wird, zusätzliche halbe Tage oder eine Löschung beantragt werden, sich eine Rolle ändert oder jemand beitritt.
- Mitglieder sehen ihre eigenen Ereignisse; Administratoren und Inhaber sehen die aller.
- Ihr Filter wird gemerkt. Die Schaltfläche Filter sagt, wie viele Chips an sind. Die Zahl an der Schaltfläche Ereignisse ist das, was Sie zu entscheiden haben, plus das, was neu ist; die Seite zeigt dieselbe Zahl.
- **Meine Nachrichten öffnen** neben dem Filter führt Sie zu Ihren [Unterhaltungen](help:user.collaborate.messages).

**Siehe auch:** [Eine Anfrage annehmen oder ablehnen](help:user.collaborate.accept) · [Validierungsregeln](help:user.validation.overview)

### Eine Anfrage annehmen oder ablehnen

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Jemand hat Sie gebeten, etwas zu bestätigen, und Sie möchten antworten.

![](assets/help/images/user-collaborate-accept.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Ereignisse](app:/events).
2. Suchen Sie die Anfrage unter **Zu entscheiden**.
3. Tippen Sie auf **Annehmen** oder auf das rote Kreuz, um **Ablehnen** zu wählen.

**Gut zu wissen**

- Wenn ein Administrator etwas für Sie tut (einen Platz bucht, Ihre Zahlung erfasst), bleibt es ausstehend, bis Sie bestätigen. Was Sie für sich selbst tun, braucht nie Ihre eigene Bestätigung.
- Niemand bestätigt die eigene Anfrage: Sie wartet auf eine andere Person oder auf die Ausnahme der Regel. Die einzige weitere Ausnahme: Ein Inhaber, der als Einziger entscheiden kann, entscheidet sie ([Validierungsregeln](help:user.validation.overview)).
- Ihre eigene wartende Anfrage nennt, was vorgeschlagen wurde, und **Wartet auf:** mit den Namen. Steht dort **Zurückziehen**, können Sie sie zurücknehmen, solange sie nicht entschieden ist: Nichts ändert sich, und niemand wird mehr gefragt. Eine Buchung oder eine Ausgabe nehmen Sie dort zurück, wo Sie sie erfasst haben; mit einer stornierten Buchung endet auch ihre Anfrage.
- Sind Sie Inhaber und kann sonst niemand entscheiden, bietet die Anfrage **Selbst entscheiden** an, und die Liste dessen, was Sie braucht, führt sie auf. Die Entscheidung wird als allein getroffen festgehalten. Wer eingeladen, aber noch nicht beigetreten ist, ein pausiertes Mitglied und ein Mitglied ohne Anmeldung zählen nicht. Sobald eine zweite Person entscheiden kann, wartet Ihre nächste Anfrage auf sie.
- Auf einer Testseite, die nie echt war, entscheidet der Inhaber die eigene Anfrage auch dann, wenn jemand anderes es könnte: siehe [Wofür ein Testspace da ist](help:user.advanced.test-space).
- Eine Buchung, eine Zahlung, eine Leistung oder ein gelöschter Nutzungseintrag, den Sie für eine Person mit Konto erfassen, wartet auf diese Person, auch wenn sie pausiert oder ausgetreten ist. Die Anfrage sagt es, und Sie können sie zurücknehmen.
- Nach sieben Tagen ohne Antwort wird ein Vorgang, der etwas anlegt oder ändert (etwa eine Buchung, die ein Administrator für Sie vornimmt), automatisch bestätigt; eine Löschung oder eine Belastung läuft stattdessen ab.
- Eine Zeile kann einen Fortschritt wie „1/2 Validierungen“ zeigen, wenn die Regel mehrere verlangt.

**Siehe auch:** [Ereignisse und Bestätigungen](help:user.collaborate.events) · [Erforderliche Validierungen](help:user.validation.required-count)

### Was auf Sie wartet

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie möchten einen Ort, der antwortet: Braucht mich heute etwas?

**Schritte**

1. Öffnen Sie [Was auf Sie wartet](app:/attention) über das Menü. In der Übersicht zeigt **Zu erledigen** die ersten fünf Zeilen, und „Alle (n)“ öffnet die ganze Liste.
2. Lesen Sie die Zusammenfassung oben („3 Sachen warten auf Sie“), dann die Zeilen unter ihren Überschriften: **Geld, das abfließt**, **Eine Person wartet**, **Arbeit, die wartet**, **Ein Monat, der schließt**, **Einrichtung, die nicht tut, was sie sagt** und zuletzt **Für Sie**. Jede Überschrift zeigt, wie viele Zeilen sie hat. Die teuersten Verzögerungen kommen zuerst, und unter einer Überschrift kommt zuerst, was überfällig ist oder am längsten wartet.
3. Tippen Sie auf eine Zeile, um sie zu erledigen: Sie öffnet den Bildschirm, auf dem die Arbeit getan wird.

**Gut zu wissen**

- Dieser Bildschirm existiert nur, wenn Ihr Workspace die Funktion **Was auf Sie wartet** eingeschaltet hat; ohne sie führt die Adresse zurück zur Startseite, und die Übersicht zeigt ihre ersten Zeilen ohne „Alle (n)“.
- Eine Zeile steht für eine Art von Arbeit: „2 Beitrittsanfragen annehmen“ ist eine Zeile für zwei Personen, während jede zu bestätigende Anfrage eine eigene Zeile ist. Wartet nichts, sagt der Bildschirm **Nichts wartet auf Sie**.
- Sie sehen nur die Arbeit, die Sie tun dürfen: Eine Zeile verlangt, dass ihre Funktion eingeschaltet ist, und die Berechtigung des Bildschirms, den sie öffnet. Neben den zu bestätigenden Anfragen und den Personen, die beitreten möchten, sammelt die Liste Geld (Einkaufsbelege zur Entscheidung, noch unbezahlte Kursplätze, Bankbewegungen zum Zuordnen, Umsatzsteuererklärungen zum Einreichen, Abrechnungsberichte und Lieferanten-E-Rechnungen zum Ansehen, das „Zu erledigen“ der Rechnungsstellung), Lager (Artikel am Meldebestand, Zählungen zum Genehmigen oder Durchführen, Umlagerungen zum Empfangen) und Personen (Anfragen zu personenbezogenen Daten, Verknüpfungen, die andere Unternehmen angefragt haben).
- **Für Sie** ist Ihre eigene Arbeit in diesem Unternehmen, nach allem, worauf das Unternehmen wartet: ein Ihnen angebotener Kursplatz, den Sie annehmen, bevor das Angebot endet (öffnet die Kurse); eine Ihrer Buchungen ohne Antwort (öffnet die Buchungsseite, die den Server erneut fragt); Ihre noch zu zahlenden Belege dieses Unternehmens, wobei der zuerst fällige bestimmt, wo die Zeile steht (öffnet Ihre Finanzen für dieses Unternehmen); Nachrichtenanfragen zum Annehmen oder Ignorieren (öffnen Ihre Nachrichten); und Ihr Assistentenzugang, der bald endet. Ein Mitglied ohne weitere Berechtigung sieht nur diesen Abschnitt.
- Konnte ein Teil der Liste nicht gelesen werden, sagt es eine Zeile über den Überschriften („1 Teil konnte nicht gelesen werden, es kann also etwas fehlen“); tippen Sie auf die Zeile dieses Teils, um ihn erneut zu lesen. Der Rest der Liste wird trotzdem angezeigt.
- Er listet auch Konfiguration, die noch fehlt: „Einzurichten: …“ für jeden erforderlichen Bereich der Einrichtungsliste, der nicht bereit ist (nur für jemanden, der den Space konfiguriert), und „… eingeschaltete Funktionen warten auf „…““, wenn eine ausgeschaltete Funktion andere zurückhält. Ein Tippen öffnet den Bildschirm, auf dem es eingerichtet wird, oder **Funktionen**.

**Siehe auch:** [Ereignisse und Bestätigungen](help:user.collaborate.events)

### Validierungsregeln, Bereich für Bereich

**Zielgruppe:** Inhaber

Sie entscheiden für jede Art von Handlung, ob zuerst eine Person sie bestätigen muss, und wer.

![](assets/help/images/user-validation-overview.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Validierungsregeln](app:/validation) (sie stehen auch in den Einstellungen).
2. Lesen Sie die drei Gruppen: **Finanzen**, **Buchungen** und **Personen und Rollen**. Jede nennt, was unverändert bleibt, bis die Handlung angenommen ist.
3. Lesen Sie eine Karte von links nach rechts: Jemand fragt an, die Personen, die validieren dürfen, es tritt in Kraft. Eine Karte sagt **Erbt den Standard** oder **Angepasst**.
4. Tippen Sie auf eine Karte, um ihre Regel zu bearbeiten. Tippen Sie auf **Standardregel**, um zu ändern, was alle anderen Karten erben.

**Gut zu wissen**

- Eine Regel deckt Handlungen ab wie Zahlungen, Ausgaben, Leistungen, zusätzliche halbe Tage, Buchungslöschungen, Reservierungen, verspätetes Einchecken in einen Kurs, Vertretungen für eine Einheit, Rollenwechsel, neue Mitglieder, Rechnungen, Erstattungen und Abonnementänderungen.
- Jede Entscheidung ist ein Ereignis: wer entschieden hat, wann und worüber. Nichts wird stillschweigend validiert.
- Das Banner oben gilt für jede Regel: **Niemand gibt das Eigene frei**. Ein Inhaber, der als Einziger entscheiden kann, tut es, und das wird festgehalten.
- Jede Karte sagt, wer jetzt nach ihr entscheiden kann: **Können jetzt entscheiden:** mit den Namen oder **Nur Sie: Sie entscheiden über Ihr Eigenes**. Eine Regel, die mehr Personen verlangt, als Sie haben, bleibt, wie Sie sie geschrieben haben, und ihre Karte sagt es, zum Beispiel „2 Freigaben, aber nur 1 Person kann freigeben“.
- Sie brauchen die Berechtigung, Validierungsregeln zu konfigurieren; Inhaber haben sie immer.

**Siehe auch:** [Erforderliche Validierungen](help:user.validation.required-count) · [Die Rollenmatrix](help:user.roles.matrix)

### Erforderliche Validierungen

**Zielgruppe:** Inhaber

Sie legen fest, wie viele Personen bestätigen müssen, bevor die Handlung durchgeht.

![](assets/help/images/user-validation-required-count.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie in [Validierungsregeln](app:/validation) auf eine Karte.
2. Tippen Sie neben **Erforderliche Validierungen** auf Plus oder Minus.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Eine ist der Normalfall; zwei sind bei Geld üblich.
- Verlangen Sie mehr Validierungen, als es Personen gibt, die sie geben dürfen, warnt das Blatt **Nicht genügend berechtigte Validierer.** und speichert nicht: Eine Regel, die niemand erfüllen kann, würde die Handlung für immer blockieren.

**Siehe auch:** [Wer validieren darf](help:user.validation.who-may)

### Wer validieren darf

**Zielgruppe:** Inhaber

Sie legen fest, welche Personen die Bestätigung geben dürfen.

![](assets/help/images/user-validation-who-may.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie in [Validierungsregeln](app:/validation) auf eine Karte.
2. Wählen Sie unter **Wer prüft** **Admins**, **Benannte Personen** oder **Alle Mitglieder**.
3. Lassen Sie bei **Admins** **Admins dürfen validieren** eingeschaltet und wählen Sie **Alle Admins** oder tippen Sie auf die Namen bestimmter Administratoren. Schalten Sie es aus, validieren nur Inhaber.
4. Wählen Sie bei **Benannte Personen** genau die Personen, die Sie möchten.
5. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Der Inhaber darf immer validieren.
- Eine benannte Liste ist eine bewusste Entscheidung: Wer später Administrator wird, wird ihr nicht hinzugefügt.
- Die Auswahl des Geltungsbereichs erscheint, wenn Ihr Workspace die Funktion Validierungsbereiche eingeschaltet hat; sonst arbeitet eine Regel mit Administratoren.

**Siehe auch:** [Ein Inhaber ist erforderlich](help:user.validation.owner-required)

### Ein Inhaber ist erforderlich

**Zielgruppe:** Inhaber

Für manche Handlungen genügt die Zustimmung eines Administrators allein nicht.

![](assets/help/images/user-validation-owner-required.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie in [Validierungsregeln](app:/validation) auf eine Karte.
2. Schalten Sie **Inhaber muss immer validieren** ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Mindestens eine der Bestätigungen kommt dann von einem Inhaber, was auch immer die geforderte Anzahl sagt. Die Karte zeigt „und der Inhaber, immer“.

**Siehe auch:** [Erforderliche Validierungen](help:user.validation.required-count) · [Ein Inhaber darf die eigene Anfrage bestätigen](help:user.validation.owner-self)

### Ein Inhaber darf die eigene Anfrage bestätigen

**Zielgruppe:** Inhaber

Andere könnten entscheiden, und Sie wollen als Inhaber Ihre eigenen Anfragen trotzdem selbst erledigen. Allein in Ihrem Space brauchen Sie keinen Schalter: Die Anfrage bietet **Selbst entscheiden** an.

![](assets/help/images/user-validation-owner-self.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie in [Validierungsregeln](app:/validation) auf eine Karte.
2. Schalten Sie **Die Inhaberschaft darf das Eigene freigeben** ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Ist es aus, wartet die eigene Anfrage eines Inhabers auf jemand anderen, außer niemand sonst kann sie entscheiden und die Regel verlangt eine Person: Dann entscheidet der Inhaber, und das wird festgehalten. Ist es an, erledigt der Inhaber sie selbst, auch wenn jemand anderes es könnte.
- Das ist allein die Ausnahme des Inhabers: Ein Administrator validiert nie seine eigene Handlung.
- Der Schalter erscheint, wenn Ihr Workspace die Funktion Validierungskette eingeschaltet hat.

**Siehe auch:** [Die eigene Anfrage eines Inhabers automatisch validieren](help:user.validation.auto-validate-owner)

### Nacheinander

**Zielgruppe:** Inhaber

Sie möchten die Bestätigungen der Reihe nach einholen, damit die zweite Person die Entscheidung der ersten sieht.

![](assets/help/images/user-validation-sequential.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie in [Validierungsregeln](app:/validation) auf eine Karte.
2. Schalten Sie **Nacheinander** ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Die nächste Validierung wird erbeten, sobald die vorherige durch ist, und der Validierungsverlauf nummeriert jeden Schritt.
- Es ist langsamer; nutzen Sie es, wenn die Reihenfolge zählt.
- Bei Geldregeln können Sie zusätzlich **Nur über diesem Betrag** festlegen: Kleinere Beträge gelten sofort. Der Betrag steht in der Währung Ihres Raums, mit deren Nachkommastellen. Ein Text, der kein Betrag ist, wird nicht gespeichert.

**Siehe auch:** [Erforderliche Validierungen](help:user.validation.required-count)

### Die eigene Anfrage eines Inhabers automatisch validieren

**Zielgruppe:** Inhaber

Sie möchten keine Benachrichtigung zu einer Frage, die bereits geklärt ist.

![](assets/help/images/user-validation-auto-validate-owner.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie in [Validierungsregeln](app:/validation) auf die Karte **Buchungslöschung**.
2. Schalten Sie **Inhaber löschen ohne Validierung** ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Der eigene Löschantrag eines Inhabers erledigt sich dann selbst und bleibt im Verlauf als **Automatisch bestätigt** markiert, sodass die Spur lückenlos bleibt.
- Dieser Schalter existiert nur bei der Regel **Buchungslöschung** und ist standardmäßig aus.

**Siehe auch:** [Die eigene Anfrage eines Administrators automatisch validieren](help:user.validation.auto-validate-admin)

### Die eigene Anfrage eines Administrators automatisch validieren

**Zielgruppe:** Inhaber

Sie möchten, dass Administratoren ihre eigenen Buchungen ohne Warten löschen.

![](assets/help/images/user-validation-auto-validate-admin.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie in [Validierungsregeln](app:/validation) auf die Karte **Buchungslöschung**.
2. Schalten Sie **Admins löschen ohne Validierung** ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Er ist unabhängig vom Schalter für Inhaber: Jeder Inhaber ist auch Administrator, ein einziger Schalter könnte also nicht „Inhaber ja, Administratoren nein“ sagen.
- Standardmäßig aus und nur für Buchungslöschungen.

**Siehe auch:** [Die eigene Anfrage eines Inhabers automatisch validieren](help:user.validation.auto-validate-owner)

### Nachrichten

**Zielgruppe:** Alle

Sie möchten alle Ihre Unterhaltungen in einer Liste, gleich zu welchem Space oder Server sie gehören.

![](assets/help/images/user-collaborate-messages.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Nachrichten](app:/me?tab=messages) in Ich.
2. Lesen Sie jede Zeile: den Titel, den Zusammenhang (zum Beispiel „In“ einem Space, „Von Person zu Person“, „Gruppe“), die letzte Nachricht und die Zahl der ungelesenen.
3. Filtern Sie mit **Alle**, **Ungelesen** oder **Archiviert**, öffnen Sie **Markiert** für die Nachrichten, die Sie markiert haben, oder tippen Sie auf die Lupe, um zu suchen.
4. Halten Sie eine Zeile gedrückt, um sie mit **Oben anheften**, **Benachrichtigungen stumm**, **Als ungelesen markieren** oder **Archivieren** zu bearbeiten.
5. Tippen Sie auf eine Zeile, um die Unterhaltung zu öffnen.

**Gut zu wissen**

- Unterhaltungen von Ihren anderen verbundenen Servern erscheinen in derselben Liste, mit dem Namen des Servers.
- Nur die Personen einer Unterhaltung können sie öffnen; Inhaber und Administratoren eines Space können sie nicht lesen. Nachrichten sind nicht Ende-zu-Ende-verschlüsselt: Wer den Server betreibt, auf dem eine Unterhaltung liegt, kann technisch darauf zugreifen. Siehe [Ihre Daten, Ihre Rechte](help:user.privacy.consent).
- Eine Nachricht, die Sie geschrieben haben, zeigt einen Haken, wenn sie zugestellt ist, und einen blauen Doppelhaken, sobald sie gelesen wurde.
- Eine archivierte Unterhaltung behält ihren Verlauf. Eine stummgeschaltete bleibt still, wird aber weiter mitgezählt.
- Aus dem Workspace führt **Meine Nachrichten öffnen** (in den Hinweisen) hierher.

**Siehe auch:** [Einem Mitglied schreiben](help:user.collaborate.contact) · [Eine Unterhaltung oder eine Gruppe beginnen](help:user.collaborate.messages-new)

### Eine Unterhaltung oder eine Gruppe beginnen

**Zielgruppe:** Alle

Sie möchten jemandem Neuen schreiben oder mehreren Personen auf einmal.

![](assets/help/images/user-collaborate-messages-new.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie in [Nachrichten](app:/me?tab=messages) auf **Neue Unterhaltung**.
2. Geben Sie unter **Erreichbare Personen suchen** einen Namen ein und tippen Sie auf die Lupe.
3. Tippen Sie auf die Person; der Chat öffnet sich.
4. Für eine Gruppe tippen Sie stattdessen auf **Neue Gruppe**, geben ihr einen **Gruppenname**, wählen **Personen hinzufügen** und tippen auf **Gruppe erstellen**.

![](assets/help/images/user-collaborate-messages-group.de.b8fa17aa9.jpg)

**Gut zu wissen**

- Sie finden Personen, die sich dafür entschieden haben, erreichbar zu sein: Jede Person entscheidet unter **Wer ein Gespräch mit mir beginnen darf**.
- Tippen Sie in einer Gruppe auf ihren Namen, um die Mitglieder zu sehen; ein Administrator kann Personen hinzufügen oder entfernen, die Gruppe umbenennen oder erlauben, dass nur Administratoren schreiben (**Nur Admins dürfen schreiben**). Jeder kann **Gruppe verlassen**.
- Eine lange Nachricht ist auf 4000 Zeichen begrenzt.
- Ein Space steht nur einmal in der Liste. Teilen Sie nur seine Testseite, trägt sein Name das Zeichen **DEV**, ebenso jedes Gespräch darin.
- Wer die Mitglieder verwaltet, liest auch, wie viele Personen des Space kein Konto haben: Sie erhalten keine Nachrichten. **Einladen** listet sie auf, **E-Mail schreiben** öffnet Ihr eigenes Mailprogramm mit ihren Adressen als Blindkopien.

**Siehe auch:** [Nachrichtenanfragen](help:user.collaborate.message-requests)

### Nachrichtenanfragen

**Zielgruppe:** Alle

Jemand, von dem Sie nicht hören wollten, hat Ihnen geschrieben, und Sie entscheiden, was geschieht.

**Schritte**

1. Öffnen Sie [Nachrichten](app:/me?tab=messages). Eine Karte **Nachrichtenanfragen** erscheint über Ihren Unterhaltungen, wenn es eine gibt.
2. Lesen Sie die erste Nachricht.
3. Tippen Sie auf **Annehmen**, um daraus eine Unterhaltung zu machen, auf **Ignorieren**, um sie auszublenden, oder auf **Blockieren**, um jeden Kontakt zu beenden.

**Gut zu wissen**

- Die Karte sagt es deutlich: Diese Personen gehören nicht zu denen, von denen Sie sich ansprechen lassen wollten, und sie erfahren nicht, was Sie entscheiden.
- Wer Ihnen zuerst schreiben darf, legen Sie in Ich unter **Wer ein Gespräch mit mir beginnen darf** fest.

**Siehe auch:** [Jemanden blockieren](help:user.collaborate.block) · [Wer meine Daten sehen kann](help:user.privacy.visibility)

### Jemanden blockieren

**Zielgruppe:** Alle

Sie möchten, dass eine Person Sie nicht mehr sieht und Ihnen nicht mehr schreibt.

![](assets/help/images/user-collaborate-me-privacy--blocked.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie bei einer Nachrichtenanfrage auf **Blockieren** oder in einer Unterhaltung auf **Person blockieren**.
2. Bestätigen Sie.
3. Um es rückgängig zu machen, öffnen Sie Ich, dann **Blockierte Personen**, und tippen Sie neben dem Namen auf **Blockierung aufheben**.

**Gut zu wissen**

- Eine Blockierung wirkt in beide Richtungen: Keiner von Ihnen sieht oder erreicht den anderen.
- Die Person erfährt es nicht.

**Siehe auch:** [Nachrichtenanfragen](help:user.collaborate.message-requests)

### Benachrichtigungen

**Zielgruppe:** Alle

Sie möchten wissen, was Sie alarmiert, und auf diesem Gerät Benachrichtigungen ausschalten, wenn Sie es vorziehen.

![](assets/help/images/user-collaborate-notifications.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Datenschutz & Daten](app:/privacy).
2. Schalten Sie mit **Push-Benachrichtigungen auf diesem Gerät** Push ein oder aus.
3. Um eine Unterhaltung stummzuschalten, halten Sie sie in [Nachrichten](app:/me?tab=messages) gedrückt und wählen **Benachrichtigungen stumm**.

**Gut zu wissen**

- Sie werden über Anfragen benachrichtigt, die auf Ihre Bestätigung warten, und über Nachrichten: im Feed und an der Glocke, per Push, wenn Ihre Installation Push eingerichtet hat, und in der installierten App (nicht im Browser) mit einer Erinnerung auf Ihrem Gerät 15 Minuten vor einer Buchung, für die Sie noch nicht eingecheckt haben.
- DesKilo versendet keine eigenen E-Mails: Die einzigen E-Mails sind die Ihres Kontos (Bestätigung der Anmeldung, Zurücksetzen des Passworts).
- Die Glocke und das App-Symbol zeigen dieselbe Zahl: Ihre ausstehenden Bestätigungen, die Neuigkeiten, die Sie noch nicht geöffnet haben, und ungelesene Nachrichten an den ganzen Space. Direktnachrichten werden unter [Nachrichten](app:/me?tab=messages) gezählt.
- Ist es aus, funktioniert die App weiter; an dieses Gerät wird nichts gesendet. Es gibt keine getrennten Schalter je Kategorie. Blockiert Ihr System die Benachrichtigungen der App, erlauben Sie sie in den Systemeinstellungen. Ein Browser, der ein Nein bekommen hat, fragt nicht noch einmal: Erlauben Sie sie in den Einstellungen der Seite, neben ihrer Adresse.

**Siehe auch:** [Ereignisse und Bestätigungen](help:user.collaborate.events) · [Ihre Daten, Ihre Rechte](help:user.privacy.consent)

### Entdecken

**Zielgruppe:** Alle

Sie möchten Workspaces finden, die sich selbst veröffentlichen, und deren Gastgebern schreiben.

![](assets/help/images/user-collaborate-discover.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Entdecken](app:/me?tab=discover) in Ich. Es öffnet sich auf der Karte.
2. Tippen Sie bei **Workspaces suchen** etwas ein und tippen Sie auf die Lupe.
3. Wischen Sie durch die Karten unter der Karte oder tippen Sie auf das Pin-Symbol einer Karte, um **Auf der Karte anzeigen** zu wählen.
4. Tippen Sie auf die Listen-Schaltfläche, um zu **Liste** zu wechseln, und auf die Karten-Schaltfläche, um zu **Karte** zurückzukehren.
5. Tippen Sie auf einen Workspace, um seine öffentliche Seite zu lesen: Beschreibung, Adresse, Kontakte, Website, öffentlicher Raumplan.
6. Nutzen Sie **An die Gastgeber schreiben**, die Chat-Schaltfläche neben einem Gastgeber, **Eintreten** oder **Workspace-Profil beantragen**, je nachdem, was der Workspace anbietet.

**Gut zu wissen**

- Es erscheinen nur Workspaces, deren Inhaber **Im öffentlichen Verzeichnis sichtbar** gewählt hat. Passt keiner, sagt der Bildschirm **Keine veröffentlichten Workspaces gefunden.**
- Wenn Sie jemandem schreiben oder um Aufnahme bitten, verbindet Sie die App zuerst mit dem Server dieses Workspace und fragt Sie, bevor etwas gesendet wird.
- Ihre Nachrichten mit Personen auf anderen Servern erscheinen in [Nachrichten](help:user.collaborate.messages); verwalten Sie diese Server unter **Verbundene Server**.
- Inhaber veröffentlichen ihre Seite in ihren Einstellungen.

**Siehe auch:** [Eine Unterhaltung oder eine Gruppe beginnen](help:user.collaborate.messages-new)

### Verfügbarkeit suchen

**Zielgruppe:** Alle

Sie wollen wissen, welche der in Entdecken gelisteten Betriebe einen Arbeitsplatz, einen Raum, einen Parkplatz oder ein Büro für Sie frei haben, und ihre Preise vergleichen.

**Schritte**

1. Suchen Sie in [Entdecken](app:/discover) die Betriebe, die Sie fragen wollen.
2. Tippen Sie oben auf **Diese Betriebe nach Verfügbarkeit fragen**.
3. Wählen Sie **Was**, **Für wie viele Personen** und die Daten (morgen, wenn Sie sie nicht ändern), dann tippen Sie auf **Suchen**. Mit **Anhalten** behalten Sie nur, was bereits zurückkam.
4. Lesen Sie die Antwort jedes Betriebs unter seinem Namen: **Verfügbar**, **Verfügbar, Listenpreis**, **Kein Platz an diesen Daten**, **Beantwortet diese Suche nicht**, **Hat nicht geantwortet** oder **Antwort abgelaufen: erneut suchen**.
5. Tippen Sie neben einem Angebot auf **Öffnen**, um die Seite des Betriebs zu lesen und dort zu buchen.

**Gut zu wissen**

- Jeder Betrieb antwortet für sich. Eine Suche bucht nichts: Der Betrieb bestätigt beim Buchen seine Öffnungszeiten, Regeln und Freigabe.
- Preise stehen nur nebeneinander, wenn sie für dasselbe gelten: dieselbe Einheit, das Angebot, für wie viele, wer es nutzen darf, dieselbe Steuerbehandlung und die Gebühren. **Am günstigsten** kennzeichnet den niedrigsten noch gültigen angebotenen Preis; ein Angebot, das nicht verglichen werden kann, sagt warum.
- Antwortet ein Betrieb nicht, sagt die Seite, dass die Suche unvollständig ist. Das ist nie dasselbe wie kein Platz.
- Die Installation entscheidet, ob diese Suche angeboten wird.

### Ihr öffentliches Profil

**Zielgruppe:** Alle

Sie möchten, dass Menschen außerhalb Ihrer Spaces ein paar Worte über Sie lesen können.

![](assets/help/images/user-collaborate-me-privacy--public-profile.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie Ich, dann den Abschnitt **Datenschutz**.
2. Schalten Sie **Öffentliches Profil** ein und bestätigen Sie **Veröffentlichen**.
3. Tippen Sie auf **Link kopieren** und teilen Sie ihn.
4. Schalten Sie es jederzeit aus, um es zurückzuziehen.

**Gut zu wissen**

- Jeder mit dem Link, angemeldet oder nicht, liest Ihren Namen. Ihr Beruf und Ihre Vorstellung erscheinen nur, solange **Über mich** für **Alle Angemeldeten** sichtbar ist. Kontaktdaten, Anwesenheit und Spaces bleiben privat.
- Ein Link zu einem zurückgezogenen oder unbekannten Profil sagt **Dieses Profil ist nicht öffentlich.**
- **Wie andere mich sehen** zeigt vorab, was jedes Publikum sieht.

**Siehe auch:** [Wer meine Daten sehen kann](help:user.privacy.visibility)

### Ihre Besuche als Gast

**Zielgruppe:** Alle

Sie haben darum gebeten, einen Space zu besuchen, ohne Mitglied zu werden, und möchten das verfolgen.

**Schritte**

1. Öffnen Sie Ich, dann Home.
2. Suchen Sie **Meine Besuche**: Jeder Besuch zeigt den Space, die Zeit und einen Status (**Angefragt**, **Bestätigt**, **Abgelehnt**, **Abgesagt** oder **Abgelaufen**).
3. Um einen noch bevorstehenden zurückzuziehen, tippen Sie auf **Diesen Besuch absagen**.

**Gut zu wissen**

- Ein Besuch ist keine Mitgliedschaft: Er gibt keine Rolle und kein Abonnement.
- Die Liste erscheint nur, wenn Sie Besuche haben, und nur dort, wo der Space die Funktion **Gastbesuche** eingeschaltet hat.

**Siehe auch:** [Entdecken](help:user.collaborate.discover)

## Einstellungen & Profil und Ihre Daten

Alles Persönliche an DesKilo liegt an zwei Orten: in **Ich**, das in jedem Workspace Ihnen gehört, und in den **Einstellungen**, wo ein einzelner Workspace aufbewahrt, was zu Ihrer Mitgliedschaft dort gehört. Dieses Kapitel führt durch beides, dann durch Ihre Datenschutzrechte und die Möglichkeit, einen eigenen Server zu betreiben.

In diesem Kapitel:
- [Wie die Einstellungen aufgebaut sind](help:user.settings.organisation) und [der Schalter nur für diesen Workspace](help:user.settings.scope)
- Ihr Konto: [Foto](help:user.profile.settings.photo), [persönliche Angaben](help:user.profile.settings.personal-info), [Adresse](help:user.profile.settings.address), [USt-IdNr.](help:user.profile.settings.vat-id), [Zahlungsbedingungen](help:user.profile.settings.payment-terms), [WhatsApp](help:user.profile.settings.whatsapp), [Status](help:user.profile.settings.status), [Standard-Buchungszeitraum](help:user.profile.settings.default-period)
- Ihr Badge: [das Badge](help:user.profile.settings.badge) und [seine PIN](help:user.profile.settings.badge-pin)
- Wie die App aussieht und liest: [Sprache](help:user.profile.settings.language), [Design](help:user.profile.settings.theme), [Navigation](help:user.profile.settings.navigation), [Zahlen und Daten](help:user.profile.settings.regional-formats), [Uhr](help:user.profile.settings.clock), [Zeitzone](help:user.profile.settings.device-zone), [Hinweise](help:user.profile.settings.restore-hints), [Frontkamera](help:user.profile.settings.front-camera), [verknüpfte Konten](help:user.profile.settings.linked-accounts)
- Datenschutz und Ihre Daten: [wer meine Daten sehen kann](help:user.privacy.visibility), [wer mich sieht](help:user.privacy.audiences), [öffentliches Profil](help:user.privacy.public-profile), [Export](help:user.privacy.export), [Löschen](help:user.privacy.erase), [Anträge auf Betroffenenrechte](help:user.privacy.requests), [Push](help:user.privacy.push), [Fehlerberichte](help:user.privacy.error-reports), [Ihre Rechte](help:user.privacy.consent)
- [Ihr eigener Server](help:user.backend.server)

### Wie die Einstellungen aufgebaut sind

**Zielgruppe:** Alle

Sie möchten wissen, wo eine Einstellung liegt, bevor Sie danach suchen.

![](assets/help/images/user-settings-overview.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Einstellungen](app:/settings). Nennt Ihr Workspace sie **Mein Konto**, ist es derselbe Bildschirm.
2. Bleiben Sie auf **Meine Einstellungen** für alles, was Sie betrifft. Inhaber und Administratoren sehen zusätzlich **Workspace verwalten**, das die Konfiguration des Workspace enthält; Mitglieder, die nichts verwalten, sehen keinen zweiten Tab.
3. Am Telefon springen Sie mit den drei Abkürzungen unter den Tabs: **Mein Konto**, **Meine Mitgliedschaft**, **Erweitert**. Am Computer ist jeder Bereich eine Karte der Seite, nebeneinander: sein Name, eine Zeile zu Ihrem Stand (Ihr Name, Ihre Rolle) und seine Einträge.
4. Öffnen Sie **Zurück zu Ich**, um zu Ihrer Seite Ich zurückzukehren.

**Gut zu wissen**

- **Mein Konto** ist eine kurze Karte: Sie verweist auf Ich, wo Ihr Foto, Ihre Sprache, Ihr Design und Ihre Anmeldungen für jeden Workspace liegen.
- **Meine Mitgliedschaft** betrifft nur diesen Workspace: was Sie hier tun können, Ihr Badge und Ihre PIN, Ihr Status, Ihr Standard-Buchungszeitraum, Ihre Zahlungsbedingungen und die Dokumente.
- **Erweitert** beginnt geschlossen. Es betrifft dieses Gerät: den Server, Push, die Frontkamera.
- Unter den Abschnitten finden Sie auch **Hilfe**, die App-Version, die Datenschutzerklärung und **Abmelden**.

**Siehe auch:** [Der Schalter nur für diesen Workspace](help:user.settings.scope) · [Ihr eigener Server](help:user.backend.server)

### Eine Einstellung nur für diesen Workspace wählen

**Zielgruppe:** Alle

Sie möchten in einem Workspace Englisch und in den anderen Französisch, oder nur in einem davon ein dunkles Design.

![](assets/help/images/user-settings-scope.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Einstellungen](app:/settings) und sehen Sie sich **Mein Konto** an.
2. Schalten Sie **Nur für diesen Arbeitsbereich** ein. Die Zeilen für Sprache, Design und Regionales erscheinen gleich dort.
3. Ändern Sie, was Sie möchten. Es gilt nur für diesen Workspace.
4. Zum Rückgängigmachen tippen Sie auf **Meine Standardwerte verwenden**.

**Gut zu wissen**

- Ist der Schalter aus, bearbeiten Sie Ihre Standardwerte, die überall gelten.
- Eine Einstellung, die Sie nur für diesen Workspace geändert haben, steht in der Karte unter **In diesem Space**.
- Der Schalter umfasst Sprache, Erscheinungsbild und regionale Formate, sonst nichts.

**Siehe auch:** [App-Sprache](help:user.profile.settings.language) · [Design](help:user.profile.settings.theme) · [Zahlen und Daten](help:user.profile.settings.regional-formats)

### Ihr Konto und Foto

**Zielgruppe:** Alle

Sie möchten, dass Menschen Sie im Verzeichnis, auf dem Plan und in Nachrichten erkennen.

![](assets/help/images/user-profile-settings-photo.de.b8fa17aa9.jpg)

![](assets/help/images/user-profile-settings-photo-sheet.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Ich](app:/me?tab=me). Ihr Konto sind die Blöcke **Profil**, **Einstellungen**, **Erweitert** und **Datenschutz** dieser Seite.
2. Tippen Sie auf **Foto**.
3. Wählen Sie **Foto auswählen** und suchen Sie ein Bild aus, oder wählen Sie **Foto entfernen**.

**Gut zu wissen**

- Die Zeile sagt **Zum Hinzufügen eines Fotos tippen**, bis Sie eines haben, danach **Zum Ändern tippen**.
- Wer Ihr Foto sieht, entscheiden Sie: siehe [Wer mich sieht](help:user.privacy.audiences).
- Ihr Konto gehört Ihnen über Workspaces hinweg; Ihre Stellung in einem Workspace steht in dessen Einstellungen.

**Siehe auch:** [Profile](help:user.profile.profiles) · [Wer mich sieht](help:user.privacy.audiences)

### Persönliche Angaben

**Zielgruppe:** Alle

Sie möchten, dass Ihre Rechnungen und Briefe Ihren Namen und Ihre Angaben richtig tragen.

![](assets/help/images/user-profile-settings-personal-info.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Ich](app:/me?tab=me) und tippen Sie auf **Persönliche Angaben**.
2. Wählen Sie eine **Anrede**, wenn Sie eine vor Ihrem Namen gedruckt haben möchten, und füllen Sie dann **Vorname**, **Nachname**, **Firma (optional)**, die Adresse, **Telefon** und **E-Mail für Dokumente** aus.
3. Prüfen Sie **Auf Ihren Dokumenten**, das zeigt, wie es gedruckt wird.
4. Beantworten Sie die Fragen, die Ihr Workspace unter einer eigenen Überschrift ergänzt, und tippen Sie dann auf **Speichern**.

**Gut zu wissen**

- Ihr Nachname und Ihr Ort werden in Großbuchstaben geschrieben, wie auf amtlicher Post.
- Ein leeres Formular zeigt **Noch nicht ausgefüllt**.
- Die Antworten auf die Fragen Ihres Workspace sind personenbezogene Daten: Sie gehören zu Ihrem Export und werden gelöscht, wenn Sie den Space verlassen.

**Siehe auch:** [Ihre Adresse](help:user.profile.settings.address) · [Ihre USt-IdNr.](help:user.profile.settings.vat-id)

### Ihre Adresse

**Zielgruppe:** Alle

Sie möchten, dass Rechnungen an die richtige Stelle gehen.

![](assets/help/images/user-profile-settings-address.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Ich](app:/me?tab=me) und tippen Sie auf **Persönliche Angaben**.
2. Füllen Sie **Straße und Hausnummer**, **Postleitzahl** und **Ort** aus.
3. Wählen Sie Ihr **Land** und tippen Sie dann auf **Speichern**.

**Gut zu wissen**

- Nutzt Ihr Workspace das Formular für persönliche Angaben nicht, zeigt Ich stattdessen eine einfachere Zeile **Adresse** mit einer Auswahl **Land**.
- Die Adresse wird auf Ihren Rechnungen gedruckt.

**Siehe auch:** [Persönliche Angaben](help:user.profile.settings.personal-info)

### Ihre USt-IdNr.

**Zielgruppe:** Alle

Sie werden als Unternehmen abgerechnet und möchten, dass die Rechnung Ihre Umsatzsteuer-Identifikationsnummer zeigt.

![](assets/help/images/user-profile-settings-vat-id.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Ich](app:/me?tab=me) und tippen Sie auf **Persönliche Angaben**.
2. Tragen Sie Ihre Nummer bei **USt-IdNr. (optional)** ein.
3. Ergänzen Sie Ihr **Handelsregister / Kennung (optional)**, falls Sie eines haben, und tippen Sie dann auf **Speichern**.

**Gut zu wissen**

- Lassen Sie es leer, wenn Sie Privatperson sind.
- Ob eine Rechnung Umsatzsteuer enthält, hängt von dieser Nummer und vom Land ab; der Workspace wendet seine eigenen Regeln an.

**Siehe auch:** [Persönliche Angaben](help:user.profile.settings.personal-info)

### Ihre Zahlungsbedingungen

**Zielgruppe:** Mitglied

Sie möchten wissen, zu welchen Bedingungen Sie abgerechnet werden.

![](assets/help/images/user-profile-settings-payment-terms.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Einstellungen](app:/settings) und tippen Sie unter **Meine Mitgliedschaft** auf **Zahlungsbedingungen**.
2. Lesen Sie das Abzeichen: **Standard des Spaces** oder **Eigene des Mitglieds**, wenn mit Ihnen Bedingungen vereinbart wurden.
3. Lesen Sie die Bedingungen: Sie können sie nicht selbst ändern. Um sie ändern zu lassen, wenden Sie sich an eine:n Administrator:in.

**Gut zu wissen**

- Ein:e Administrator:in oder Inhaber mit der Berechtigung schlägt eine Änderung auf Ihrer Mitgliedsseite vor: **Änderung beantragen**, nur die zu ändernden Felder (ein leer gelassenes Feld behält den Wortlaut des Workspace), ein **Grund (optional)**, dann **Antrag senden**.
- Der Workspace legt diese Bedingungen fest; eine Änderung durchläuft seine Validierung und gilt, sobald sie validiert ist.

**Siehe auch:** [Ihre USt-IdNr.](help:user.profile.settings.vat-id)

### Ihre WhatsApp-Nummer

**Zielgruppe:** Alle

Sie möchten, dass Kolleginnen und Kollegen Sie auf WhatsApp erreichen, oder die Nummer nicht mehr teilen.

![](assets/help/images/user-profile-settings-whatsapp.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Ich](app:/me?tab=me) und tippen Sie auf **WhatsApp**.
2. Tragen Sie Ihre Nummer bei **WhatsApp-Nummer** ein, mit der Landesvorwahl.
3. Tippen Sie auf **Speichern**. Um nichts mehr zu teilen, leeren Sie das Feld und speichern.

**Gut zu wissen**

- Es steht auf **Nicht geteilt**, bis Sie es festlegen.
- Wer die Nummer sieht, legen Sie unter **WhatsApp und E-Mail** in [Wer mich sieht](help:user.privacy.audiences) fest.
- Die Zeile erscheint nur, wenn Ihr Workspace WhatsApp nutzt.

**Siehe auch:** [Wer mich sieht](help:user.privacy.audiences)

### Ihre Statuszeile

**Zielgruppe:** Mitglied

Sie möchten eine kurze Zeile neben Ihrem Namen, etwa „Im Gespräch · ab 14:00 wieder da“.

![](assets/help/images/user-profile-settings-status.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Einstellungen](app:/settings) und tippen Sie unter **Meine Mitgliedschaft** auf **Status**.
2. Tragen Sie Ihre Zeile bei **Status** ein.
3. Tippen Sie auf **Speichern**. Zum Löschen leeren Sie das Feld und speichern.

**Gut zu wissen**

- Sie ist optional und kurz; das Feld hält Sie an seiner Grenze auf.
- Mitglieder Ihrer Workspaces sehen sie im Mitgliederverzeichnis.
- Es steht **Kein Status**, bis Sie einen schreiben.

**Siehe auch:** [Wer mich sieht](help:user.privacy.audiences)

### Standard-Buchungszeitraum

**Zielgruppe:** Mitglied

Sie buchen meist denselben halben Tag und möchten ihn schon vorgewählt haben.

**Schritte**

1. Öffnen Sie [Einstellungen](app:/settings) und tippen Sie unter **Meine Mitgliedschaft** auf **Standard-Buchungszeitraum**.
2. Wählen Sie **Vormittag**, **Nachmittag**, **Ganzer Tag** oder **Keine Präferenz (ganzer Tag)**.

**Gut zu wissen**

- Es wählt nur vor: Sie können den Zeitraum bei jeder Buchung weiterhin ändern.
- Die Zeile erscheint nur, wenn die Buchungseinrichtung Ihres Workspace eine Auswahl anbietet.

**Siehe auch:** [Das Buchungsblatt](help:user.reservations.booking-sheet)

### Ihr Badge

**Zielgruppe:** Mitglied

Sie möchten ein Badge oder eine Karte, die Sie an der Tür oder am Kiosk ausweist.

![](assets/help/images/user-profile-settings-badge.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Einstellungen](app:/settings) und tippen Sie unter **Meine Mitgliedschaft** auf **Mein Badge**.
2. Tippen Sie auf **Neuer Badge**, um Ihren QR-Code zu erhalten, dann auf **Als PDF speichern**, um ihn zu drucken, oder tippen Sie auf **Karte registrieren** und halten Sie Ihre RFID- oder NFC-Karte an die Rückseite des Geräts.
3. Um ein Badge außer Dienst zu stellen, tippen Sie auf **Widerrufen**.

**Gut zu wissen**

- Ein neuer QR-Code wird nur einmal angezeigt: Speichern Sie ihn sofort.
- Ein widerrufenes Badge funktioniert sofort nicht mehr. Stellen Sie lieber ein neues aus, als das alte zu suchen.
- **Meldet mich an** ist standardmäßig aus: Ein Badge, das Sie eincheckt, meldet Sie nicht an, bis Sie es einschalten, und dafür brauchen Sie zuerst eine PIN.
- **Neuer Badge** setzt die Funktion **QR-Badges** voraus und **Karte registrieren** die Funktion **RFID-/NFC-Badges**; Ihr Workspace bietet möglicherweise nur eine davon an.

**Siehe auch:** [Ihre Badge-PIN](help:user.profile.settings.badge-pin)

### Ihre Badge-PIN

**Zielgruppe:** Mitglied

Sie möchten sich durch Scannen Ihres Badges anmelden, statt Ihre E-Mail einzutippen.

![](assets/help/images/user-profile-settings-badge-pin.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Einstellungen](app:/settings) und tippen Sie unter **Meine Mitgliedschaft** auf **Meine PIN**.
2. Wählen Sie **PIN setzen**, geben Sie sie bei **Neue PIN** ein, wiederholen Sie sie bei **Wiederholen** und speichern Sie.
3. Öffnen Sie **Mein Badge** und schalten Sie **Meldet mich an** für das gewünschte Badge ein.

**Gut zu wissen**

- Die Zeile lautet **Noch keine PIN** oder **PIN gesetzt**.
- Nur Sie können sie festlegen, und niemand, auch kein Inhaber, kann sie wieder auslesen.
- **PIN ändern** ersetzt sie; **PIN entfernen** schaltet die Badge-Anmeldung für alle Ihre Badges aus.
- Ein Badge meldet Sie in seinem eigenen Bereich an. Wer einen anderen Bereich besitzt oder verwaltet, meldet sich mit dem Passwort an, nicht mit dem Badge.

**Siehe auch:** [Ihr Badge](help:user.profile.settings.badge)

### App-Sprache

**Zielgruppe:** Alle

Sie möchten die App in Ihrer eigenen Sprache.

![](assets/help/images/user-profile-settings-language.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Ich](app:/me?tab=me) und tippen Sie auf **Sprache**.
2. Wählen Sie eine Sprache oder **Systemstandard**, um Ihrem Smartphone zu folgen.

**Gut zu wissen**

- Sie gilt für jeden Workspace, es sei denn, Sie legen für einen einzelnen Workspace eine fest mit [Nur für diesen Arbeitsbereich](help:user.settings.scope).
- Jede Sprache steht in ihrem eigenen Namen, sodass Sie Ihre immer finden.

**Siehe auch:** [Zahlen und Daten](help:user.profile.settings.regional-formats)

### Design

**Zielgruppe:** Alle

Sie möchten die App heller oder dunkler.

![](assets/help/images/user-profile-settings-theme.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Ich](app:/me?tab=me) und tippen Sie auf **Design**.
2. Wählen Sie **Systemstandard**, **Hell** oder **Dunkel**.

**Gut zu wissen**

- **Systemstandard** folgt dem eigenen Hell-Dunkel-Schalter Ihres Smartphones.
- Wie die Sprache lässt es sich nur für einen Workspace festlegen.

**Siehe auch:** [App-Sprache](help:user.profile.settings.language)

### Navigationsstil

**Zielgruppe:** Alle

Sie bevorzugen die untere Leiste oder das Menü, das Sie vom Web kennen.

**Schritte**

1. Öffnen Sie [Ich](app:/me?tab=me) und tippen Sie auf **Navigation**.
2. Wählen Sie **Standard für dieses Gerät**, **Klassisch: die untere Leiste und der runde Knopf** oder **Menü: das Hamburger-Menü wie im Web**.

**Gut zu wissen**

- Die Zeile ist in der Webversion ausgeblendet, die immer das Menü nutzt, und erscheint nur, wenn Ihr Workspace sie anbietet.
- Wenn Ihr Unternehmen die Reihenfolge der Hauptaktivitäten wählen lässt, zeigen die Einstellungen eines Bereichs auch **Was Ihr Menü eröffnet**: Stellen Sie eine Ihrer Hauptaktivitäten auf diesem Gerät an den Anfang oder behalten Sie **Wie Ihr Unternehmen es festgelegt hat**.

**Siehe auch:** [Wie die Einstellungen aufgebaut sind](help:user.settings.organisation)

### Zahlen und Daten

**Zielgruppe:** Alle

Sie möchten Beträge und Daten so geschrieben haben, wie Sie sie lesen, unabhängig von der Sprache der App.

![](assets/help/images/user-profile-settings-regional-formats.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Region & Formate](app:/formats).
2. Tippen Sie auf **Zahlen & Daten** und wählen Sie eine Region oder **Automatisch**, um der Sprache der App zu folgen.
3. Prüfen Sie die Vorschauzeile darüber: Sie zeigt einen Betrag, ein Datum und eine Uhrzeit so, wie Sie sie sehen werden.

**Gut zu wissen**

- Es ist unabhängig von der Sprache: Eine englische App kann französische Daten schreiben.
- Es lässt sich mit [Nur für diesen Arbeitsbereich](help:user.settings.scope) nur für einen Workspace festlegen.
- Die Zeile erscheint nur, wenn Ihr Workspace **Region & Formate** nutzt.

**Siehe auch:** [Uhr](help:user.profile.settings.clock)

### Uhr

**Zielgruppe:** Alle

Sie bevorzugen Uhrzeiten im 24-Stunden- oder im 12-Stunden-Format.

![](assets/help/images/user-profile-settings-clock.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Region & Formate](app:/formats).
2. Wählen Sie unter **Uhr** **Auto**, **24h** oder **12h**.

**Gut zu wissen**

- **Auto** macht, was Ihre Region macht.
- Es ändert, wie Uhrzeiten geschrieben werden, nie, was sie bedeuten.
- Die Zeile erscheint nur, wenn Ihr Workspace **Region & Formate** nutzt.

**Siehe auch:** [Zeiten in meiner Zeitzone anzeigen](help:user.profile.settings.device-zone)

### Zeiten in meiner Zeitzone anzeigen

**Zielgruppe:** Alle

Sie sind unterwegs und möchten Uhrzeiten so, wie Ihre eigene Uhr sie zeigt.

![](assets/help/images/user-profile-settings-device-zone.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Region & Formate](app:/formats).
2. Schalten Sie **Zeiten in meiner Zeitzone anzeigen** ein.

**Gut zu wissen**

- Ist es aus, stehen die Zeiten in der Zone des Workspace, in der gebucht wird. Das ist die Voreinstellung.
- Ist es an, folgen die Zeiten Ihrem Gerät und sind gekennzeichnet, wo sie von denen des Workspace abweichen.
- Die Zeile erscheint nur, wenn Ihr Workspace **Region & Formate** nutzt.

**Siehe auch:** [Uhr](help:user.profile.settings.clock)

### Hinweise wiederherstellen

**Zielgruppe:** Alle

Sie haben die Hilfe-Hinweise ausgeblendet und möchten sie nun zurück.

![](assets/help/images/user-profile-settings-restore-hints.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Ich](app:/me?tab=me).
2. Tippen Sie auf **Hilfe-Hinweise wieder anzeigen**.

**Gut zu wissen**

- Eine Meldung bestätigt: **Die Hilfe-Hinweise werden wieder angezeigt.**
- Sonst wird nichts zurückgesetzt.
- Die Zeile erscheint nur, wenn Ihr Workspace Hilfe-Hinweise nutzt.

**Siehe auch:** [Wie die Einstellungen aufgebaut sind](help:user.settings.organisation)

### Frontkamera zum Scannen

**Zielgruppe:** Alle

Sie scannen Badges mit einem an der Wand montierten Tablet, dessen Rückkamera zur Wand zeigt.

![](assets/help/images/user-profile-settings-front-camera.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Einstellungen](app:/settings) und öffnen Sie **Erweitert**.
2. Schalten Sie **Mit der Frontkamera scannen** ein, um die Kamera auf der Bildschirmseite zu nutzen, oder aus für die Rückkamera.

**Gut zu wissen**

- Sie ist standardmäßig an und gilt nur für dieses Gerät.

**Siehe auch:** [Ihr Badge](help:user.profile.settings.badge)

### Verknüpfte Konten

**Zielgruppe:** Alle

Sie möchten sich außer mit Ihrer E-Mail auch mit einer anderen Identität anmelden, etwa einem Google-Konto.

![](assets/help/images/user-profile-settings-linked-accounts.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Ich](app:/me?tab=me) und tippen Sie auf **Verknüpfte Konten**.
2. Tippen Sie neben einem Anbieter auf **Verknüpfen** und schließen Sie den Vorgang im Browser ab.
3. Um eines zu entfernen, tippen Sie auf **Trennen**.

**Gut zu wissen**

- Eine verknüpfte Identität zeigt **Verknüpft**.

**Siehe auch:** [Profile](help:user.profile.profiles)

### Datenschutz: wer meine Daten sehen kann

**Zielgruppe:** Alle

Sie möchten wissen, wer was über Sie lesen kann und wer tatsächlich nachgesehen hat.

![](assets/help/images/user-privacy-overview.de.b8fa17aa9.jpg)

![](assets/help/images/user-privacy-visibility.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Datenschutz & Daten](app:/privacy).
2. Tippen Sie auf **Wer meine Daten sehen kann**.
3. Lesen Sie die Regel für jede Kategorie, die Personen, die sie heute nennt, und **Wer auf Ihre Daten zugegriffen hat**.

**Gut zu wissen**

- Ihre Daten werden nie verfolgt oder verkauft. Rollen entscheiden, wer sie liest, und der Server setzt das durch.
- Das Blatt nennt die Regel; es gibt daran nichts einzuschalten. Um zu wählen, was andere Mitglieder von Ihrem Profil sehen, nutzen Sie [Wer mich sieht](help:user.privacy.audiences).

**Siehe auch:** [Wer mich sieht](help:user.privacy.audiences) · [Ihre Daten, Ihre Rechte](help:user.privacy.consent)

### Wählen, wer mich sieht

**Zielgruppe:** Alle

Sie möchten Punkt für Punkt entscheiden, wer Ihren Namen, Ihre Kurzbiografie, Ihre Kontaktdaten und Ihre Anwesenheit sieht.

![](assets/help/images/user-privacy-audiences--card.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Ich](app:/me?tab=me) und scrollen Sie zu **Datenschutz**, zur Karte **Wer mich sieht**.
2. Tippen Sie auf einen Punkt: **Über mich**, **Name und Foto**, **Beruf und Kurzprofil**, **WhatsApp und E-Mail**, **Heute im Space** oder **Wer ein Gespräch mit mir beginnen darf**.
3. Wählen Sie ein Publikum, zum Beispiel **Niemand**, **Mitglieder meiner Spaces** oder **Mitglieder ausgewählter Spaces**, haken Sie Spaces an, wenn Sie welche gewählt haben, und tippen Sie auf **Speichern**.
4. Prüfen Sie **Wie andere mich sehen** am Fuß der Karte.

**Gut zu wissen**

- Nichts ist öffentlich, es sei denn, Sie wählen es.
- Wenn Sie ein Publikum erweitern, werden Sie zuerst um Bestätigung gebeten.
- **Blockierte Personen** unter der Karte listet, wen Sie blockiert haben; diese Personen können Sie weder sehen noch erreichen, und Sie können sie nicht erreichen. Tippen Sie auf **Blockierung aufheben**, um es rückgängig zu machen.
- **Alle Angemeldeten** wird nur für manche Einträge angeboten, etwa **Name und Foto** und **Beruf und Kurzprofil**. **WhatsApp und E-Mail** und **Heute im Space** gehen nie über Ihre eigenen Spaces hinaus.

**Siehe auch:** [Öffentliches Profil](help:user.privacy.public-profile) · [Wer meine Daten sehen kann](help:user.privacy.visibility)

### Sehen, welche Betriebe mich kennen

**Zielgruppe:** Alle

Sie möchten wissen, welche Betriebe Sie kennen, in welcher Eigenschaft und seit wann, und welche Teile Ihres Profils sie erreichen.

**Schritte**

1. Öffnen Sie [Ich](app:/me?tab=me) und scrollen Sie zu **Datenschutz**.
2. Gehen Sie zu **Betriebe, die mich kennen**. Jeder Betrieb steht dort einmal, mit dem, was Sie für ihn sind: **Mitglied**, **Beitritt angefragt**, **Fachkraft**, **Zugang zu Rechnungen** oder **Gast in einem Kurs**.
3. Tippen Sie auf einen Betrieb. **Woher er Sie kennt** nennt die Tage jeder Eigenschaft, **Was ihn aus Ihrem Profil erreicht** die Teile, die er lesen kann.
4. Beenden Sie, was Sie beenden können: **Diesen Ort verlassen** bei einer Mitgliedschaft, **Diesen Zugang beenden** bei einem Zugang zu Rechnungen, **Herausnehmen** bei einem Teil, für den Sie den Betrieb gewählt haben. Die Frage nennt Ihre dort gebuchten Plätze und die offenen Rechnungen oder sagt, dass sie nicht bekannt sind. Wenn Sie dort unterrichten, endet mit dem Verlassen auch die Verknüpfung mit Ihrem Lehrereintrag; der Eintrag bleibt beim Betrieb. Bestätigen Sie.

**Gut zu wissen**

- Was beendet ist, bleibt in der Liste, mit dem Tag, an dem es endete. Hat der Betrieb keinen Tag festgehalten, sagt die Liste das.
- Die Teile folgen Ihrer Wahl unter **Wer mich sieht**: Ändern Sie etwas, ändert sich die Liste mit.
- Die Liste gilt für diese Installation. Eine Buchung, die Sie als Gast ohne Anmeldung gemacht haben, steht nicht darin, und andere Installationen, die Sie verbunden haben, antworten für sich selbst.
- Wenn Sie den Beitritt anfragen, sieht der Betrieb Ihren Namen und Ihr Foto. Ihre E-Mail-Adresse wird mit der Anfrage nicht gezeigt.
- Als Mitglied sehen alle im Bereich Ihren Namen und Ihr Foto. Ihre WhatsApp-Nummer, Ihr Status und wann Sie zuletzt da waren folgen Ihrer Wahl unter **Wer mich sieht**.
- Die Administratoren, die Ihnen Rechnungen stellen oder das Mitgliederverzeichnis führen, sehen, was sie zum Abrechnen brauchen: Name, Firma, Adresse, Telefon, E-Mail, USt-IdNr., rechtliche Kennung und bevorzugte Sprache. Ihren Geburtstag sehen, wenn Sie ihn angegeben haben, nur die, die das Mitgliederverzeichnis führen.
- Wer etwas beendet, storniert keine Buchung und keine Rechnung. Es endet nur bei diesem Betrieb: Ihr Konto und die anderen Eigenschaften bleiben.
- Einen Einsatz beendet der Betrieb, nicht Sie, und er beantwortet eine Beitrittsanfrage. Wem der Betrieb gehört, der übergibt ihn, bevor er geht.
- Drei Dinge sind getrennt: Ein Zugang, den Sie hier beenden, endet sofort. Eine Anfrage an einen Betrieb einer anderen Installation ist unterwegs, bis er antwortet. Und der Betrieb behält die Rechnungen und Unterlagen, die er aufbewahren muss.
- Die Betriebe, zu denen Sie gehören, sehen Ihren Namen und Ihr Foto immer. Die Wahl bei **Name und Foto** gilt für alle anderen.
- **Meine belegten Zeiten** ist für einen Betrieb, bei dem Sie unterrichten. Wählen Sie ihn, und er erfährt, wann Sie bei einem anderen Betrieb auf diesem Server belegt sind: Anfang und Ende, sonst nichts. Er bietet dann keinen Termin an und verschiebt keine Stunde auf diese Zeit. Ein Betrieb auf einem anderen Server erfährt „nicht bekannt“, nie „frei“. Schalten Sie es aus, und ab diesem Moment wird nichts mehr mitgeteilt.

**Siehe auch:** [Wählen, wer mich sieht](help:user.privacy.audiences)

### Ein öffentliches Profil veröffentlichen

**Zielgruppe:** Alle

Sie möchten eine Seite mit Ihrem Namen und ein paar Worten, die Menschen ohne Konto lesen können.

![](assets/help/images/user-privacy-public-profile.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Ich](app:/me?tab=me) und suchen Sie **Öffentliches Profil** in der Karte **Wer mich sieht**.
2. Schalten Sie es ein und bestätigen Sie mit **Veröffentlichen**.
3. Tippen Sie auf **Link kopieren**, um ihn zu teilen.

**Gut zu wissen**

- Jeder mit dem Link liest Ihren Namen, Ihren Beruf und Ihre Kurzbiografie. Kontaktdaten, Anwesenheit und Spaces bleiben privat.
- Ist es aus, sehen Personen, die nicht angemeldet sind, nichts von Ihnen.

**Siehe auch:** [Wählen, wer mich sieht](help:user.privacy.audiences)

### Meine Daten exportieren

**Zielgruppe:** Alle

Sie möchten eine Kopie von allem, was DesKilo über Sie speichert.

![](assets/help/images/user-privacy-export.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Datenschutz & Daten](app:/privacy).
2. Tippen Sie auf **Meine Daten exportieren**.
3. Speichern oder teilen Sie die erzeugte Datei.

**Gut zu wissen**

- Es ist eine einzige JSON-Datei, die in dem Moment erstellt wird, in dem Sie darum bitten.
- Die Zeile erscheint nur, wenn Ihr Workspace den Datenexport anbietet.

**Siehe auch:** [Anträge auf Betroffenenrechte](help:user.privacy.requests)

### Meine Daten löschen

**Zielgruppe:** Alle

Sie möchten einen Workspace verlassen und Ihre Daten löschen lassen.

![](assets/help/images/user-privacy-erase.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Datenschutz & Daten](app:/privacy).
2. Tippen Sie auf **Diesen Bereich verlassen und meine Daten löschen**.
3. Lesen Sie, was geschehen wird, geben Sie das Bestätigungswort ein und tippen Sie auf **Löschen**.

**Gut zu wissen**

- Es storniert Ihre offenen Buchungen und schwärzt Ihre Nachrichten in diesem Bereich. Ihr Profil wird geleert, wenn dies Ihr letzter Space ist; vergangene Buchungen bleiben als Belegungsnachweis des Bereichs.
- Buchhaltungsunterlagen bleiben für die gesetzliche Aufbewahrungsfrist erhalten, mit Kennung und nicht mit Namen.
- Die Zeile ist immer da, ob der Datenexport an ist oder nicht. **Löschen** wird erst angeboten, wenn das Bestätigungswort genau eingegeben ist; ein falsches Wort sendet nichts. Bearbeitet Ihr Workspace Datenanfragen selbst, werden Sie gebeten, stattdessen eine Rechteanfrage zu stellen. Für einen Inhaber ist die Zeile ausgegraut; er muss den Workspace zuvor übergeben, unter Mitinhaberschaft.

**Siehe auch:** [Meine Daten exportieren](help:user.privacy.export)

### Anträge auf Betroffenenrechte

**Zielgruppe:** Alle

Sie möchten den Workspace um eine Kopie, eine Berichtigung, eine Einschränkung oder die Löschung bitten und einen Nachweis behalten.

![](assets/help/images/user-privacy-requests.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Datenschutz & Daten](app:/privacy) und tippen Sie auf **Meine Anträge auf Betroffenenrechte**.
2. Tippen Sie auf **Antrag stellen** und wählen Sie, was Sie verlangen: eine Kopie Ihrer Daten einsehen, sie mitnehmen, sie berichtigen, ihre Nutzung einschränken, einer Nutzung widersprechen oder sie löschen.
3. Ergänzen Sie **Einzelheiten (optional)** und tippen Sie auf **Antrag senden**.

**Gut zu wissen**

- Der Space antwortet innerhalb eines Kalendermonats; das Blatt zeigt das Datum.
- Jeder Antrag zeigt, ob er eingegangen, verlängert (mit neuem Datum und Grund), beantwortet oder abgelehnt wurde.

**Siehe auch:** [Meine Daten exportieren](help:user.privacy.export) · [Meine Daten löschen](help:user.privacy.erase)

### Push-Benachrichtigungen auf diesem Gerät

**Zielgruppe:** Alle

Sie möchten verhindern, dass Benachrichtigungen an dieses Gerät gesendet werden, oder sie wieder einschalten.

![](assets/help/images/user-privacy-push.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Datenschutz & Daten](app:/privacy).
2. Schalten Sie **Push-Benachrichtigungen auf diesem Gerät** aus oder ein.

**Gut zu wissen**

- Ist es aus, funktioniert die App weiter, und an dieses Gerät wird nichts gesendet.
- Ist es an, gehen die Adresse dieses Geräts und jede Benachrichtigung an den Push-Dienst.

**Siehe auch:** [Ihre Daten, Ihre Rechte](help:user.privacy.consent)

### Fehlerberichte senden

**Zielgruppe:** Alle

Sie möchten wissen, was die App sendet, wenn etwas schiefgeht, oder es abstellen.

<!-- image: user-privacy-error-reports -->

**Schritte**

1. Öffnen Sie [Datenschutz & Daten](app:/privacy).
2. Schalten Sie **Fehlerberichte senden** aus oder ein. Es ist an, bis Sie es ausschalten, und die Wahl bleibt auf diesem Gerät gespeichert.

**Gut zu wissen**

- Ein Bericht geht nur an die Installation, bei der Sie angemeldet sind, nie an ein anderes Unternehmen. Ihr Betreiber liest ihn; die Unternehmen, bei denen Sie Mitglied sind, sehen ihn nicht.
- Er nennt die App-Version, die Plattform, die Art des Fehlers und die Stelle der App, an der er auftrat. Er enthält nie, was Sie eingegeben haben, den Text des Fehlers, eine E-Mail-Adresse, einen Namen oder einen Schlüssel.
- Jede Person sendet höchstens eine festgelegte Zahl von Berichten pro Stunde, ein Bericht hat eine Größengrenze, und die Installation löscht Berichte nach einer festgelegten Zahl von Tagen. Alle drei legt der Betreiber fest.
- Ist es aus, verlässt nichts das Gerät: Der Fehler bleibt im Protokoll dieses Geräts. Ein mit Ihrem Konto verbundener Assistent sendet nie einen Bericht.
- Wo ein Unternehmen **Formularzeiten** einschaltet, erlaubt derselbe Schalter der App auch zu senden, wie lange jedes Formular zum Anzeigen brauchte und worauf es wartete: das Adressmuster des Formulars, die Namen dessen, was es geladen hat, und wie lange jeder Teil dauerte. Nie eine Kennung, eine Eingabe, eine E-Mail-Adresse oder einen Namen; die Installation bereinigt sie vor dem Speichern noch einmal. Aus, verlässt keine Zeit das Gerät.

**Siehe auch:** [Ihre Daten, Ihre Rechte](help:user.privacy.consent)

### Ihre Daten, Ihre Rechte

**Zielgruppe:** Alle

Sie möchten noch einmal nachlesen, was Sie zu Ihren Daten akzeptiert haben.

![](assets/help/images/user-privacy-consent.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Datenschutz & Daten](app:/privacy).
2. Tippen Sie auf **Ihre Daten, Ihre Rechte**.
3. Lesen Sie den Text: was verarbeitet wird und wo, was nie geschieht, wer was sieht, Nachrichten, Push-Benachrichtigungen, wer verantwortlich ist, wie lange und welche Rechte Sie haben.

**Gut zu wissen**

- Er zeigt das Datum und die Version, die Sie akzeptiert haben; ändert sich der Text, werden Sie erneut um Ihre Zustimmung gebeten.
- **Datenschutzerklärung**, gleich darunter, öffnet die vollständige Erklärung online.

**Siehe auch:** [Wer meine Daten sehen kann](help:user.privacy.visibility)

### Ihr eigener Server

**Zielgruppe:** Alle

Standardmäßig nutzt die App den Dienst von DesKilo. Ihre Gemeinschaft betreibt womöglich einen eigenen Server, und Sie möchten sich damit verbinden.

![](assets/help/images/user-backend-server.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Einstellungen](app:/settings), dann **Erweitert**, dann **Server**.
2. Wählen Sie **Mit bestehender Organisation verbinden**.
3. Tippen Sie auf **Server-QR scannen** oder fügen Sie den Code bei **Server-Code** ein.
4. Speichern Sie. Die App meldet Sie ab und nutzt den neuen Server, sobald sie das nächste Mal geöffnet wird.

**Gut zu wissen**

- Sie brauchen nie einen Administratorschlüssel.
- **Server der App verwenden** bringt Sie jederzeit zum Standard zurück.
- Ihr Konto liegt auf einem Server, deshalb meldet Sie der Wechsel ab.

**Siehe auch:** [So betreiben Sie einen eigenen](help:user.backend.how)

### So betreiben Sie einen eigenen

**Zielgruppe:** Alle

Sie leiten eine Gemeinschaft und möchten DesKilo selbst hosten.

![](assets/help/images/user-backend-how.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie den Bildschirm **Server** und tippen Sie auf **Eigenen Server verwenden**.
2. Folgen Sie den vier angezeigten Schritten: ein Projekt auf supabase.com anlegen, das Schema installieren, die Projekt-URL und den veröffentlichbaren Schlüssel kopieren, beides einfügen und **Verbindung testen**.
3. Oder tippen Sie auf **Neue Instanz anlegen** für die geführte Einrichtung.

**Gut zu wissen**

- Der Test sagt Ihnen, was nicht stimmt: nicht erreichbare Adresse, abgelehnter Schlüssel oder fehlende Tabellen.
- Mitglieder treten demselben Server bei, indem sie den QR-Code auf diesem Bildschirm scannen.
- Die Betreiberseite, Umgebungen und Bereitstellung, steht im Kapitel für Fortgeschrittene.

**Siehe auch:** [Ihr eigener Server](help:user.backend.server)

## Finanzen

Alles, was Sie schulden, bezahlt haben und was Ihnen in Rechnung gestellt wurde, finden Sie im Reiter **Meine Finanzen**: ein Ort, um den Monat zu lesen, zu begleichen, eine Rechnung zu finden und eine Änderung zu beantragen.

In diesem Kapitel:
- [Ihre Abrechnung lesen](help:user.money.statement) und [was eine Rechnung ändert](help:user.money.statement.invoiced)
- [Offenes bezahlen](help:user.money.payments) und [eine Zahlung erfassen](help:user.money.payments.record)
- [Ihre Rechnungen](help:user.money.invoices) und [was jede Buchung gekostet hat](help:user.money.usage)
- [Finanzmeldungen](help:user.money.alerts), [Berichte](help:user.money.reports) und [Ihre verhandelten Preise](help:user.money.negotiation)
- [Ein Dokument öffnen](help:user.money.documents.library) aus der Bibliothek
- [Eine Ausgabe einreichen](help:user.money.expense) und [eine Ausgabe genehmigen oder ablehnen](help:user.money.expense.approve)
- [Wie Beträge angezeigt werden](help:user.money.amounts) und [Ihre Finanzen in allen Workspaces](help:user.money.finances)
- Für Abrechnungsadministrator:innen: [Rechnungsstellung im Überblick](help:user.money.invoicing)

### Ihre Abrechnung lesen

**Zielgruppe:** Mitglied

Sie möchten wissen, wo der Monat steht: was Sie genutzt haben, was es kostet und was noch zu begleichen ist.

![](assets/help/images/user-money-statement--top.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Meine Finanzen](app:/money) und bleiben Sie auf **Abrechnung**.
2. Blättern Sie mit den Pfeilen neben dem Monatsnamen zu anderen Monaten.
3. Lesen Sie zuerst **Saldo**: **Ausstehend** in Rot bedeutet, dass Sie den Betrag schulden, **Beglichen** bedeutet, dass nichts mehr offen ist.
4. Lesen Sie darunter **Diesen Monat**: die genutzten Tage von den Tagen, die Ihr Tarif enthält, und die verbleibenden Tage.
5. Lesen Sie die folgenden Karten: Ihr Abonnement, zusätzliche halbe Tage, Services, Pakete, offene Posten und **Zahlungen & Gutschriften**.

**Gut zu wissen**

- Ein gebuchter Vor- oder Nachmittag zählt als halber Tag, daher sehen Sie vielleicht Werte wie 0,5 Tage.
- Ohne Tarif steht dort **Sie haben keinen Tarif**, ohne Monatsgebühr und ohne halbe Tage: nur der Saldo und was Sie genutzt haben.
- Die Karte nennt auch die Regel Ihres Tarifs. Bei Abrechnung nach Verbrauch zeigt sie immer den Satz für Zusatztage; bei den beiden anderen Regeln weist sie Sie darauf hin, eine:n Administrator:in zu fragen oder ein Paket zu kaufen, sobald alle Ihre Tage genutzt sind.
- Eine Zeile mit dem Vermerk „wartet auf Bestätigung“ muss noch von jemandem bestätigt werden und zählt noch nicht.
- Tippen Sie auf das PDF-Symbol neben dem Monat, um die Abrechnung zu exportieren.

**Siehe auch:** [Offenes bezahlen](help:user.money.payments) · [Was jede Buchung gekostet hat](help:user.money.usage)

### Wenn ein Monat in Rechnung gestellt wurde

**Zielgruppe:** Mitglied

Sie möchten wissen, welcher Betrag maßgeblich ist, sobald der Workspace Ihnen für einen Monat eine Rechnung geschickt hat.

![](assets/help/images/user-money-statement-invoiced--card.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Meine Finanzen](app:/money) und gehen Sie mit dem linken Pfeil zum abgerechneten Monat zurück.
2. Suchen Sie die Karte **Rechnung** (oder **Gutschrift**, wenn die Summe negativ ist) mit ihrer Nummer.
3. Lesen Sie den Status auf der Karte, dann **Rechnungsbetrag**; eine teilweise bezahlte Rechnung zeigt außerdem **Bereits bezahlt** und **Restbetrag**.

**Gut zu wissen**

- Sobald ein Monat in Rechnung gestellt ist, entscheidet die Rechnung, ob er beglichen ist. Die Zahlung, die sie ausgleicht, geht meist erst in einem späteren Monat ein; der Saldo des Monats ist daher nicht mehr maßgeblich.
- Eine Gutschrift lautet „Der Workspace schuldet Ihnen diesen Betrag“: Sie müssen nichts bezahlen. Hat sie nur eine Rechnung gesenkt, die Sie noch nicht ganz bezahlt hatten, sagt sie, dass nichts zurückzuzahlen ist.

**Siehe auch:** [Ihre Rechnungen](help:user.money.invoices)

### Offenes bezahlen

**Zielgruppe:** Mitglied

Sie möchten Ihren Saldo begleichen und wissen, wie der Workspace das Geld erwartet.

![](assets/help/images/user-money-payments.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Meine Finanzen](app:/money) und wählen Sie **Zahlungen**.
2. Prüfen Sie **Saldo** unter **Zahlen**; überfällige Rechnungen aus allen Zeiträumen werden darüber hervorgehoben.
3. Lesen Sie die **Zahlungshinweise**: die Bankverbindung, den anzugebenden Verwendungszweck und die anderen Zahlungswege, die der Workspace akzeptiert. Tippen Sie auf eine IBAN oder einen Wert, um ihn zu kopieren.
4. Wenn die Schaltfläche vorhanden ist, tippen Sie auf **Online bezahlen**.
5. Haben Sie auf anderem Weg bezahlt, [erfassen Sie die Zahlung](help:user.money.payments.record).

**Gut zu wissen**

- Die Hinweise erscheinen nur, solange etwas offen ist, und nur, wenn der Workspace sie eingerichtet hat. Fehlen sie, fragen Sie Ihre Administrator:in, wie Sie bezahlen können.
- Eine Online-Zahlung, die der Anbieter noch nicht bestätigt hat, erscheint als **Online-Zahlung ausstehend**: Der Saldo zeigt weiterhin den offenen Betrag, bis sie bestätigt ist.
- Unter **Anfragen** können Sie außerdem eine Ausgabe einreichen, **Zusätzliche halbe Tage beantragen** oder, wenn Ihr Tarif mit Paketen arbeitet, **Paket kaufen**.

**Siehe auch:** [Eine Zahlung erfassen](help:user.money.payments.record) · [Eine Ausgabe einreichen](help:user.money.expense)

### Eine Zahlung erfassen

**Zielgruppe:** Mitglied

Sie haben per Überweisung, bar oder auf anderem Weg bezahlt und möchten, dass der Workspace es erfährt.

![](assets/help/images/user-money-payments-record.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Meine Finanzen](app:/money), wählen Sie **Zahlungen** und tippen Sie auf **Zahlung erfassen**.
2. Geben Sie den **Betrag** ein.
3. Tippen Sie auf die Zahlungsart: **Überweisung**, **Bar**, **PayPal**, **TWINT**, **Karte**, **Wero**, **Lydia**, **Wise**, **Scheck** oder **Sonstiges**. Tippen Sie erneut darauf, um die Auswahl aufzuheben.
4. Prüfen Sie **Zahlungsdatum** und **Gilt für**, den Monat, den diese Zahlung begleicht.
5. Fügen Sie eine **Notiz (optional)** hinzu und tippen Sie auf **Zur Bestätigung einreichen**.

**Gut zu wissen**

- Ihre Zahlung ist beim Absenden noch nicht endgültig. Sie wartet als „wartet auf Bestätigung“, bis die vom Workspace bestimmten Personen sie bestätigen, wie in den [Validierungsregeln](help:user.validation.overview) festgelegt. Erst dann begleicht sie Ihren Saldo.
- Haben Sie mehr bezahlt, als eine Rechnung verlangte, kann das Unternehmen den Rest als Ihr Guthaben behalten. Solange das auf eine Freigabe wartet, steht das Guthaben in Ihrem Saldo, bezahlt aber nichts; wird die Zahlung abgelehnt, fällt das Guthaben weg. Nach der Freigabe weist das Unternehmen es einer Ihrer Rechnungen zu.
- Solange Ihre Zahlung wartet, steht dort **Wartet auf:** mit den Namen. Sind Sie Inhaber und kann sonst niemand entscheiden, bietet sie **Selbst entscheiden** an, und die Entscheidung wird als allein getroffen festgehalten.
- Ihr Zahlungsdatum darf nicht in der Zukunft liegen. **Gilt für** reicht bis einen Monat voraus, um im Voraus zu bezahlen.

**Siehe auch:** [Offenes bezahlen](help:user.money.payments) · [Finanzmeldungen](help:user.money.alerts)

### Ihre Rechnungen

**Zielgruppe:** Mitglied

Sie möchten eine Rechnung finden, sehen, ob sie bezahlt ist, und ihr PDF erhalten.

![](assets/help/images/user-money-invoices.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Meine Finanzen](app:/money) und wählen Sie **Rechnungen**.
2. Lesen Sie die Liste, die neueste zuerst. Jede Zeile zeigt die Nummer, einen Status-Chip, den Monat, das Datum und den Betrag.
3. Tippen Sie auf eine Rechnung, um sie zu öffnen.
4. Tippen Sie auf **Schnellansicht**, um sie auf dem Bildschirm zu lesen, auf **PDF herunterladen**, um sie zu speichern, oder auf **PDF teilen**, um sie zu versenden.

![](assets/help/images/user-money-invoices-detail.de.b8fa17aa9.jpg)

**Gut zu wissen**

- Die Status sind **Offen**, **Wartet auf Bestätigung**, **Bezahlt**, **Teilweise bezahlt**, **Teilweise bezahlt · Restbetrag storniert** und **Erstattet**. Eine offene Rechnung nennt ihre Fälligkeit oder die Zahl der Tage, die sie überfällig ist, und wie viele Erinnerungen Sie erhalten haben. Am Fälligkeitstag selbst steht dort **Heute fällig**; überfällig ist sie ab dem Tag danach.
- Tippen Sie bei einer offenen Rechnung auf das Zahlungssymbol, um zu **Zahlungen** zu gelangen.
- Eine offene Rechnung in Euro lässt sich ohne Abtippen überweisen: Tippen Sie auf **Zahlungsdaten kopieren**, oder scannen Sie den Code mit Ihrer Banking-App. Der Code steht auch auf der Rechnung und auf einer Mahnung und verlangt, was noch zu zahlen ist.
- Ist die Liste leer, hat der Workspace Ihnen noch nichts in Rechnung gestellt; er stellt einen Monat nach dem Abschluss in Rechnung.
- Rechnungen lassen sich nicht bearbeiten. Eine falsche Rechnung wird als **Fehlerhaft** markiert und durch eine neue ersetzt; die fehlerhafte verschwindet aus Ihrer Liste. Werden Rechnungen zu einer zusammengefasst, ersetzt die zusammengefasste Rechnung sie in Ihrer Liste.
- Eine Position nach Stunden, Tagen oder Gewicht (zum Beispiel *1.5 h zu 90 EUR* oder *0.75 kg zu 12.5 EUR je 10 kg*) zeigt unter ihrer Bezeichnung die genaue Menge, ihre Einheit und den erfassten Preis, so wie das PDF sie druckt; ihr Betrag ist der bei der Ausstellung festgelegte. Eine Position, die eine neuere Version der App erfasst hat, wird unverändert gezeigt und sagt, dass sie hier nicht verwendet werden kann: Aktualisieren Sie die App, um damit zu arbeiten.

**Siehe auch:** [Offenes bezahlen](help:user.money.payments) · [Ihre Finanzen in allen Workspaces](help:user.money.finances)

### Was jede Buchung gekostet hat

**Zielgruppe:** Mitglied · Administrator:in

Sie möchten Buchung für Buchung sehen, was in diesem Monat berechnet wurde.

![](assets/help/images/user-money-usage.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Meine Finanzen](app:/money) und wählen Sie **Nutzung**.
2. Wählen Sie den Monat mit den Pfeilen.
3. Lesen Sie jede Karte: den Tag, die Uhrzeit, den Platz, dann **Gebucht**, **Anwesend** und **Berechnet**.
4. Tippen Sie bei einer Buchung, die Sie früher verlassen haben, auf **Die Zeit berechnen, in der ich da war**, nennen Sie auf Wunsch einen Grund und tippen Sie auf **Anfragen**.
5. Für eine Zusammenfassung des Monats tippen Sie auf **Verbrauchsbericht des Monats**.

**Gut zu wissen**

- Eine Buchung, bei der niemand eingecheckt hat, wird vollständig berechnet, und die Karte weist darauf hin.
- Über Ihre Anfrage entscheiden nie Sie selbst: Jemand anderes nimmt sie an oder lehnt sie ab. Eine korrigierte Zeile zeigt weiterhin, was sie vorher war.
- Administratoren können beantragen, **Diesen Satz entfernen**.

**Siehe auch:** [Berichte](help:user.money.reports) · [Das Buchungsblatt](help:user.reservations.booking-sheet)

### Finanzmeldungen

**Zielgruppe:** Mitglied · Administrator:in

Sie möchten sehen, was in Gelddingen auf Sie wartet, ohne den ganzen Feed zu lesen.

![](assets/help/images/user-money-alerts.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Meine Finanzen](app:/money).
2. Tippen Sie auf **Finanzmeldungen**, die Zeile ganz oben. Die Zahl an der Glocke zeigt, wie viele warten.
3. Lesen Sie die Liste: zuerst die Anfragen, die Sie bestätigen müssen, dann die Geldereignisse.

**Gut zu wissen**

- Das ist die gewohnte Meldungsansicht der [Ereignisse](app:/events), bereits auf Geld gefiltert.
- Zahlungen, Ausgaben und zusätzliche halbe Tage, die Sie eingereicht haben, erscheinen hier, solange sie auf Bestätigung warten, und zeigen, wer sie bestätigt oder abgelehnt hat.
- Die Zeile erscheint, wenn die Funktion **Ereignis-Tab** eingeschaltet ist.

**Siehe auch:** [Eine Ausgabe genehmigen oder ablehnen](help:user.money.expense.approve)

### Berichte: Schnellansicht, Download, Teilen

**Zielgruppe:** Mitglied

Sie möchten ein Dokument über Ihr eigenes Geld, zum Lesen, Aufbewahren oder Weitergeben an Ihre Buchhaltung.

![](assets/help/images/user-money-reports.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Meine Finanzen](app:/money) und wählen Sie **Dokumente**.
2. Wählen Sie mit den Pfeilen den Monat, für Berichte, die von einem Monat abhängen.
3. Tippen Sie auf einen Bericht: **Meine Konditionen**, **Zahlungsbericht**, **Verbrauchsbericht** oder **Monatsabrechnung (PDF)**.
4. Wählen Sie **Schnellansicht**, **PDF herunterladen** oder **PDF teilen**.

![](assets/help/images/user-money-reports-actions.de.b8fa17aa9.jpg)

**Gut zu wissen**

- Dieselben drei Möglichkeiten erscheinen bei jedem Bericht und jeder Rechnung.
- Die **Schnellansicht** zeigt das Dokument auf dem Bildschirm, ohne etwas zu speichern.
- Ein Bericht, den Sie nicht sehen, ist in Ihrem Workspace nicht eingeschaltet.

**Siehe auch:** [Ihre Rechnungen](help:user.money.invoices) · [Ihre verhandelten Preise](help:user.money.negotiation)

### Ihre verhandelten Preise

**Zielgruppe:** Mitglied

Sie möchten wissen, ob Sie den Tarif des Workspace zahlen oder einen eigens für Sie vereinbarten Preis.

![](assets/help/images/user-money-negotiation--card.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Meine Finanzen](app:/money) und wählen Sie **Dokumente**.
2. Lesen Sie **Meine verhandelten Preise**: Bei **Monatsbeitrag**, **Überschreitung je halben Tag** und **Rabatt auf Zuschläge** zeigt **Tarif**, was alle zahlen, und **Meine**, was Sie zahlen.
3. Tippen Sie auf **Wer das sehen kann**, um zu erfahren, wer Ihre Preise lesen darf.

**Gut zu wissen**

- „Sie sind im Tarif des Workspace“ bedeutet, dass keine Vereinbarung gilt; Ihre Spalte zeigt einen Strich.
- Gilt eine Vereinbarung, nennt die Karte den Monat, seit dem sie gilt, und der Tarifwert ist durchgestrichen.
- Eine für Sie vorgeschlagene Vereinbarung wartet als „wartet auf Bestätigung“ und gilt erst nach der Bestätigung.
- Eine Vereinbarung können Sie hier nicht ändern; eine Administrator:in schlägt sie vor. Siehe [Preisverhandlung](help:user.members.negotiation).

**Siehe auch:** [Ihre Abrechnung lesen](help:user.money.statement)

### Ein Dokument aus der Bibliothek öffnen

**Zielgruppe:** Mitglied

Sie möchten die Satzung, eine Anleitung oder die Abschlüsse lesen, die Ihr Workspace geteilt hat.

**Schritte**

1. Öffnen Sie [Meine Finanzen](app:/money), wählen Sie **Dokumente** und tippen Sie auf **Dokumentbibliothek**, oder gehen Sie direkt zu [Dokumentbibliothek](app:/documents).
2. Suchen Sie Ihr Dokument unter seiner Kategorie: **Satzung & Rechtliches**, **Finanzberichte**, **Protokolle**, **Anleitungen & Handbücher** oder **Weitere Dokumente**.
3. Tippen Sie darauf. Es öffnet sich in Ihrem Browser von dort, wo es gespeichert ist.

**Gut zu wissen**

- Sie sehen nur die Dokumente, die Ihre Rolle lesen darf; ein Schloss kennzeichnet jene, die auf **Admins und Inhaber** oder **Nur Inhaber** beschränkt sind.
- Die Bibliothek enthält Links. Wer die Datei öffnen darf, wird dort entschieden, wo sie gespeichert ist, nicht in DesKilo.
- Administratoren mit der entsprechenden Berechtigung fügen Dokumente hinzu und entfernen sie; siehe [Dokumenttitel](help:user.documents.title).

**Siehe auch:** [Berichte](help:user.money.reports)

### Eine Ausgabe einreichen

**Zielgruppe:** Mitglied

Sie haben etwas für den Raum bezahlt und möchten, dass der Workspace es Ihnen erstattet.

![](assets/help/images/user-money-expense.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Meine Finanzen](app:/money), wählen Sie **Zahlungen** und tippen Sie auf **Ausgabe einreichen**.
2. Geben Sie den **Betrag** ein.
3. Wählen Sie eine **Kategorie**: **Kaffee & Küche**, **Ausstattung**, **Verbrauchsmaterial** oder **Sonstiges**.
4. Schreiben Sie eine **Beschreibung**.
5. Wenn Sie etwas gekauft haben, das Mitglieder nutzen werden, schalten Sie **Das ist ein Vorrat für den Raum** ein (die Option erscheint, wenn Ihr Workspace **Vorräte aus Ausgaben** eingeschaltet hat) und tragen Sie den Artikel, die Menge und den Einzelpreis ein.
6. Tippen Sie auf **Zur Bestätigung einreichen**.

**Gut zu wissen**

- Sie sehen „Ausgabe eingereicht – wartet auf Genehmigung“. Die Ausgabe zählt erst, wenn sie bestätigt ist.
- Ein bestätigter Vorrat kommt als Service ins Regal: Mitglieder, die ihn nutzen, bezahlen dafür.
- In einem umsatzsteuerpflichtigen Bereich mit eingeschalteter **Vorsteuer** wählen Sie **Umsatzsteuer auf diese Ausgabe** und den **Abziehbaren Anteil (%)** — 100 %, außer ein Teil der Ausgabe ist privat oder dient einer steuerfreien Tätigkeit. Sobald die Ausgabe genehmigt ist, wird ihre abziehbare Vorsteuer in der Umsatzsteuererklärung des Genehmigungsmonats abgezogen. Schalten Sie **Ein Anlagegut** für eine Ausstattung ein, die der Bereich behält und abschreibt: ihre Vorsteuer wird in einer eigenen Zeile erklärt. Eine geplante Ausgabe fragt dasselbe einmal, und jede Fälligkeit übernimmt es.
- Wiederkehrende Kosten haben einen eigenen Zugang, **Geplante Ausgaben**, neben dieser Schaltfläche.

**Siehe auch:** [Eine Ausgabe genehmigen oder ablehnen](help:user.money.expense.approve)

### Die Umsatzsteuer einer Ausgabe

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Eine Ausgabe enthält Umsatzsteuer, und der Raum soll den richtigen Teil davon abziehen.

**Schritte**

1. Wählen Sie im Ausgabenformular, oder in **Geplante Ausgaben**, die **Umsatzsteuer auf diese Ausgabe**: einen Satz, oder **Ohne Umsatzsteuer**.
2. Geben Sie den **Abziehbarer Anteil (%)** ein: 100, außer ein Teil der Ausgabe ist privat oder dient einer steuerfreien Tätigkeit.
3. Schalten Sie **Ein Anlagegut** ein für Ausstattung, die der Raum behält und abschreibt.
4. Für eine im Ausland gekaufte Leistung ohne Steuer Ihres Landes schalten Sie **Bei einem Lieferanten im Ausland gekauft** ein. Der eingegebene Betrag ist dann die Bemessungsgrundlage: Der Raum schuldet darauf die Bezugsteuer und zieht seinen Anteil ab.

**Gut zu wissen**

- Die Felder erscheinen, wenn der Raum umsatzsteuerpflichtig ist und **Vorsteuer** eingeschaltet ist.
- **Bei einem Lieferanten im Ausland gekauft** erscheint nur, wenn die Abrechnung Ihres Landes ein Feld für diese Steuer hat, zum Beispiel die Schweizer Abrechnung (Ziffer 383).
- Eine geplante Ausgabe fragt einmal, und jedes Vorkommen übernimmt die Antwort.
- Die abziehbare Steuer zählt im Monat, in dem die Ausgabe genehmigt wird.

**Siehe auch:** [Eine Ausgabe einreichen](help:user.money.expense) · [Die Schweizer Abrechnung: Ziffern 205 und 383](help:user.money.vat.ch-return)

### Eine Ausgabe genehmigen oder ablehnen

**Zielgruppe:** Administrator:in · Inhaber

Eine Ausgabe wartet, und Sie entscheiden, ob der Workspace sie bezahlt.

![](assets/help/images/user-money-expense-approve.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Ereignisse](app:/events) oder tippen Sie in [Meine Finanzen](app:/money) auf **Finanzmeldungen**.
2. Suchen Sie unter **Zu entscheiden** die Zeile mit dem Betrag und dem Mitglied.
3. Tippen Sie auf **Annehmen**, um sie zu bestätigen, oder auf das Kreuz, um sie **Ablehnen**.

**Gut zu wissen**

- Manche Ausgaben brauchen mehr als eine Bestätigung. Die Zeile zeigt, wie viele erledigt sind, etwa „1/2 Bestätigungen“.
- Wer bestätigen darf und wie viele Bestätigungen nötig sind, legen die [Validierungsregeln](help:user.validation.overview) fest.
- Jede Entscheidung bleibt an der Zeile: wer bestätigt oder abgelehnt hat und wann. Das Mitglied sieht das Ergebnis.
- **Finanzmeldungen** in Finanzen erscheint nur, wenn die Funktion **Ereignis-Tab** eingeschaltet ist.

**Siehe auch:** [Finanzmeldungen](help:user.money.alerts)

### Die Seite Verkauf

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten alles, was der Raum verkauft und in Rechnung stellt, an einem Ort finden.

<!-- image: user-money-sales -->

**Schritte**

1. Öffnen Sie [Verkauf](app:/money/sales), oder tippen Sie in [Meine Finanzen](app:/money) auf **Verkauf**.
2. Tippen Sie auf **Leistungen**, um zu ändern, was Mitglieder kaufen können. Die Zeile erscheint, wenn Sie die Leistungen verwalten dürfen.
3. Tippen Sie auf **Rechnungen**, um Rechnungen auszustellen und zu verfolgen.
4. Tippen Sie auf **Gästepässe** für die am Empfang verkauften Pässe, wenn der Raum welche verkauft.
5. Tippen Sie auf **Rechnungsregister** für die Liste aller ausgestellten Rechnungen, oder auf **Tarife und Pakete**, um die Preise zu ändern. **Tarife und Pakete** erscheint, wenn Sie die Abrechnungsregeln verwalten dürfen.

**Gut zu wissen**

- Jede Zeile öffnet den Bildschirm, den sie immer geöffnet hat, mit denselben Rechten. Die Seite fasst sie nur zusammen.
- Die Seite erscheint, wenn die Rechnungsstellung im Raum eingeschaltet ist und Sie Administrator:in sind.

**Siehe auch:** [Rechnungsstellung im Überblick](help:user.money.invoicing) · [Die Seite Einkauf und Einkauf / Ausgabe hinzufügen](help:user.money.purchases)

### Einen Gästepass verkaufen und widerrufen

**Zielgruppe:** Administrator:in · Inhaber

Ein Gast, der kein Mitglied ist, nimmt einen Platz für einen Tag oder einige Stunden, zahlt am Empfang und erhält eine Rechnung.

![](assets/help/images/user-money-guest-passes--sale.en.b37e2c0fb.jpg)

*Verkaufte Pässe*

**Schritte**

1. Öffnen Sie [Gästepässe](app:/money/guest-passes) oder **Gästepässe** auf der Seite [Verkauf](app:/money/sales).
2. Tippen Sie beim ersten Mal auf **Pass hinzufügen**: sein **Name**, **Pro Tag** oder **Pro Stunde**, der **Preis pro Einheit** und **Im Verkauf**.
3. Tippen Sie auf **Pass verkaufen**, wählen Sie den **Pass** und den **Platz**, die Tage (**Von**, **Bis**) sowie Namen und Kontakt des Gastes, und haken Sie **Am Empfang bezahlt** an, wenn er bezahlt hat.
4. **Verkaufte Pässe** listet jeden Pass mit dem, was **Genutzt** wurde. Um Pässe zurückzunehmen, wählen Sie sie aus, tippen Sie auf **Widerrufen** und bestätigen Sie.

**Gut zu wissen**

- Der Gast wird kein Mitglied; sein Name und sein Kontakt stehen auf der Rechnung.
- Widerrufen storniert die Buchungen, die noch nicht begonnen haben. Die schon begonnenen Tage bleiben, und kein Geld bewegt sich: Korrigieren Sie die Rechnung des Gastes auf ihrer Seite, wenn ihm Geld zurücksteht.
- **Widerrufen, Rechnung nicht korrigiert** listet die widerrufenen Pässe, deren Rechnung noch auf ihre Korrektur wartet; **Rechnung öffnen** bringt Sie dorthin.
- Ein Stundenpass gilt für einen Tag; ein Tagespass dauert 1 bis 31 Tage.

**Siehe auch:** [Die Seite Verkauf](help:user.money.sales) · [Eine Rechnung verfolgen](help:user.invoicing.open)

### Die Seite Einkauf und Einkauf / Ausgabe hinzufügen

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie haben etwas für den Raum gekauft, oder ein Lieferant hat eine Rechnung geschickt, und Sie möchten es erfassen.

<!-- image: user-money-purchases -->

**Schritte**

1. Öffnen Sie [Einkauf](app:/money/purchases), oder tippen Sie in [Meine Finanzen](app:/money) auf **Einkauf**.
2. Tippen Sie auf **Einkauf / Ausgabe hinzufügen**.
3. Wenn Sie Lieferantenrechnungen erfassen dürfen, beantworten Sie **Wer hat bezahlt?**:
   - **Ich habe selbst bezahlt**: Das Ausgabenformular öffnet sich. Nach der Genehmigung schuldet der Raum Ihnen den Betrag.
   - **Noch nicht bezahlt**: eine Lieferantenrechnung, die der Raum noch bezahlen muss.
   - **Der Raum hat schon bezahlt**: Erfassen Sie die Rechnung. Nach der Genehmigung erfassen Sie ihre Zahlung unter **Zu zahlen**.
   - **Gutschrift eines Lieferanten**: Der Lieferant nimmt einen Teil einer Rechnung zurück. Siehe [Die Gutschrift eines Lieferanten erfassen](help:user.money.purchases.credit-note).
4. Füllen Sie das Formular aus, das sich öffnet, und speichern Sie es.

**Gut zu wissen**

- Ohne das Recht, Lieferantenrechnungen zu erfassen, entfällt die Frage, und das Ausgabenformular öffnet sich.
- Die übrigen Schaltflächen der Seite öffnen **Lieferanten**, **Einkäufe** (die Liste der Einkaufsbelege), den Mietvertrag, die Ausstattung und die angemieteten Räume, jeweils wenn der Raum sie nutzt.
- **Einkäufe** listet Lieferantenrechnungen und die Belege, die Mitglieder für den Raum bezahlt haben, jeweils ein Beleg. Die Reiter heißen **Belege** und **Zu zahlen**.

**Siehe auch:** [Eine Ausgabe einreichen](help:user.money.expense) · [Eine Lieferantenrechnung, von der Erfassung bis zur Genehmigung](help:user.money.purchases.bills)

### Eine Lieferantenrechnung, von der Erfassung bis zur Genehmigung

**Zielgruppe:** Administrator:in · Inhaber

Ein Lieferant hat eine Rechnung geschickt, und der Raum soll sie schulden, mit der Genehmigung einer zweiten Person.

**Schritte**

1. Öffnen Sie nach einer Lieferung die Bestellung und tippen Sie auf **Lieferantenrechnung erfassen**: Das Formular öffnet sich mit den Zeilen der Bestellung. Ohne Bestellung tippen Sie in **Einkäufe** auf **Lieferantenrechnung hinzufügen**, oder nutzen Sie **Einkauf / Ausgabe hinzufügen**.
2. Füllen Sie das Formular aus: siehe [Eine Lieferantenrechnung ausfüllen](help:user.money.purchases.bill-form).
3. Tippen Sie auf **Entwurf speichern**. Auf der Seite der Rechnung steht: „Ein Entwurf: Reichen Sie ihn zur Genehmigung ein, wenn er vollständig ist.“
4. Tippen Sie auf **Zur Genehmigung einreichen**.
5. Eine andere Person öffnet [Lieferantenrechnungen zur Genehmigung](app:/money/purchases/approvals) und tippt auf **Genehmigen**, oder auf **Ablehnen** mit Begründung. Sie arbeiten allein? Öffnen Sie sie selbst.
6. Nach der Genehmigung schuldet der Raum dem Lieferanten die Rechnung, bis sie bezahlt ist.

**Gut zu wissen**

- Eine Rechnung braucht ihren Lieferanten, ihr Datum und einen Betrag, bevor sie eingereicht werden kann. Bis dahin können Sie sie korrigieren: siehe [Einen Rechnungsentwurf ändern](help:user.money.purchases.bill-draft).
- Die Schaltfläche auf der Seite der Bestellung ist da, sobald Ware angenommen wurde und solange keine Rechnung die Bestellung nennt.
- Über eine Rechnung, die Sie erfasst oder eingereicht haben, entscheidet eine andere Person: Ihre Seite zeigt **Wartet auf:** und die Namen derer, die es können.
- Kann sonst niemand entscheiden, tun Sie es: Auf der Schaltfläche steht **Genehmigen (nur Sie können das)**. Wer eingeladen, aber noch nicht beigetreten ist, ein pausiertes Mitglied und ein Mitglied ohne Anmeldung zählen nicht. Die Entscheidung bleibt auf der Seite der Rechnung unter **Entschieden von der einzigen Person, die es konnte** und in den Ereignissen. Sobald eine zweite Person entscheiden kann, wartet Ihre nächste Rechnung auf sie.
- Auf einer Testseite, die nie echt war, genehmigt und bezahlt der Inhaber die eigene Rechnung allein, auch wenn jemand anderes es könnte. Die Seite sagt, wer auf der echten Seite entscheiden würde: siehe [Wofür ein Testspace da ist](help:user.advanced.test-space).
- **Sich selbst bis zu einem Betrag erlauben** auf einer wartenden Rechnung öffnet die Einstellung **Eine Person darf Rechnungen allein genehmigen unter**. Darunter entscheiden Sie über eigene Rechnungen, Gutschriften und Erstattungen, wenn Sie das Recht haben. Ein Betrag in einer anderen Währung zählt mit dem Wechselkurs, den eine andere Person dafür erfasst hat; sonst entscheidet eine andere Person. 0 behält die Regel bei, dass eine andere Person entscheidet. Eigenes abzulehnen braucht immer eine andere Person, außer Sie sind die einzige.
- Ein Wort sagt, wo die Rechnung steht, auf ihrer Seite und in der Liste: siehe [Wo eine Lieferantenrechnung steht](help:user.money.purchases.bill-state).
- Eine Rechnung, die mehr berechnet als die angenommene Ware, ist nach der Genehmigung **Gesperrt**. Berichtigt der Lieferant sie, tippen Sie auf ihrer Seite auf **Gutschrift erfassen**: siehe [Die Gutschrift eines Lieferanten erfassen](help:user.money.purchases.credit-note).
- Eine Rechnung zu erfassen braucht **Lieferantenrechnungen erfassen**. Über sie zu entscheiden braucht **Ausgaben genehmigen**.

**Siehe auch:** [Was der Raum schuldet: Zu zahlen](help:user.money.purchases.to-pay) · [Lieferantensalden](help:user.money.suppliers.balance)

### Wo eine Lieferantenrechnung steht

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten auf einen Blick sehen, worauf eine Lieferantenrechnung wartet, und den nächsten Schritt tun.

**Schritte**

1. Öffnen Sie [Einkauf](app:/money/purchases) und tippen Sie auf **Einkäufe**. Die Spalte **Stand** sagt, wo jede Rechnung steht; auf dem Telefon steht es auf der Karte der Rechnung.
2. Tippen Sie auf die Rechnung. Die erste Zeile ihrer Seite nennt denselben Stand, darunter den nächsten Schritt.
3. Tun Sie, was der Stand verlangt, wie in der Tabelle.

| Stand | Was er bedeutet | Was zu tun ist |
|---|---|---|
| **Entwurf** | Die Rechnung ist noch nicht eingereicht. | Tippen Sie auf **Bearbeiten**, um sie zu korrigieren, dann auf **Zur Genehmigung einreichen**. |
| **Wartet auf Genehmigung** | Eine andere Person entscheidet. Die Seite nennt, wer es kann. | Wer es kann, tippt auf **Genehmigen** oder **Ablehnen**. |
| **Gesperrt** | Die Rechnung weicht von der angenommenen Ware ab, und nichts wird bezahlt, bis Sie entscheiden. | Tippen Sie auf die Schaltfläche, die mit **Freigeben und** beginnt, und nennen Sie den Grund: Danach ist der ganze Betrag geschuldet. Oder tippen Sie auf **Gutschrift erfassen**. |
| **Zu zahlen** | Sie lesen, was noch offen ist und wann es fällig ist. | Tippen Sie auf **Zahlung erfassen**. |
| **Bezahlt** | Nichts ist mehr offen. Sie lesen den Tag der letzten Zahlung. | Nichts. |
| **Durch Gutschrift ausgeglichen** | Nichts ist mehr offen, und eine Gutschrift hat den Rest ausgeglichen. | Nichts. Was der Lieferant Ihnen noch schuldet, kann seine nächste Rechnung bezahlen. |

**Wenn der Lieferant Ihnen Geld schuldet.** Eine Gutschrift kann mehr zurücknehmen, als von ihrer Rechnung noch offen war. Die nächste Rechnung dieses Lieferanten im Stand **Zu zahlen** sagt es dann, zum Beispiel „Atelier Plume schuldet Ihnen 97,59 €“. Tippen Sie auf **Für diese Rechnung verwenden**, prüfen Sie den Betrag und bestätigen Sie. Die Seite sagt, was von der Rechnung danach noch offen ist und was der Lieferant Ihnen noch schuldet.

**Gut zu wissen**

- Nichts wird ausgeglichen, bevor Sie bestätigen, und Sie können auch nur einen Teil des Guthabens verwenden. Von mehreren Guthaben wird das älteste zuerst angeboten, eines nach dem anderen. Ein Guthaben bezahlt Rechnungen in seiner eigenen Währung.
- Eine teilweise bezahlte Rechnung bleibt **Zu zahlen** und sagt, was noch offen ist.
- Ein versehentlich verwendetes Guthaben nehmen Sie wie eine Zahlung zurück, mit **Stornieren**.
- Eine Rechnung freizugeben braucht **Ausgaben genehmigen**, eine Gutschrift zu erfassen **Lieferantenrechnungen erfassen**, und zu zahlen oder ein Guthaben zu verwenden **Zahlungen an Mitglieder erfassen**.

**Siehe auch:** [Eine Lieferantenrechnung, von der Erfassung bis zur Genehmigung](help:user.money.purchases.bills) · [Was der Raum schuldet: Zu zahlen](help:user.money.purchases.to-pay)

### Eine Lieferantenrechnung ausfüllen

**Zielgruppe:** Administrator:in · Inhaber

Vor Ihnen liegt der Beleg des Lieferanten, und Sie wollen erfassen, was er berechnet und welche Umsatzsteuer das Unternehmen abziehen darf.

**Schritte**

1. Wählen Sie den **Lieferant**.
2. Geben Sie die **Rechnungsnummer** und das **Rechnungsdatum** ein, die auf dem Beleg stehen.
3. Rechnet die Rechnung eine Bestellung ab, wählen Sie diese unter **Bestellung**. Ihre Zeilen werden für Sie eingetragen.
4. Geben Sie den **Gesamtbetrag inkl. Steuer** der Zeile ein.
5. Wählen Sie den Steuersatz unter **Umsatzsteuer auf diese Ausgabe**, oder **Ohne Umsatzsteuer**.
6. Sagen Sie unter **Wofür ist es?**, wofür Sie es gekauft haben: zum Beispiel **Laufender Bedarf**, **Eingekaufte Dienstleistung**, **Handelsware zum Weiterverkauf** oder **Langlebige Ausstattung**.
7. Darf ein Teil der Steuer nicht abgezogen werden, tippen Sie auf **Mehr zu dieser Zeile** und senken Sie den **Abziehbarer Anteil (%)**.
8. Tippen Sie für alles Weitere auf dem Beleg auf **Position hinzufügen**.
9. Vergleichen Sie **MwSt.** und **Gesamt** unter den Zeilen mit dem Beleg.
10. Wählen Sie die **Kategorie**, prüfen Sie die **Fälligkeit** und tippen Sie auf **Entwurf speichern**.

**Gut zu wissen**

- **Was die App vorschlägt.** Der Steuersatz, der abziehbare Anteil und der Zweck kommen aus der Bestellung, dem Artikel, der letzten Rechnung dieses Lieferanten oder der Kategorie. Was Sie selbst wählen, bleibt, auch wenn Sie danach etwas anderes ändern. Bei einem Lieferanten im Ausland schlägt nur die Bestellung oder eine frühere Rechnung einen Satz vor; sonst wählen Sie ihn selbst.
- **Was abgezogen wird.** Der Satz unter einer Zeile nennt ihren Steuersatz, ihre Steuer und wie viel davon abziehbar ist. Eine Rechnung, deren Zeile keinen Steuersatz hat, zieht nichts ab, bis ihre Umsatzsteuer angegeben ist: siehe [Rechnungen, die in der Voranmeldung fehlen](help:user.money.vat.left-out).
- **Mehr zu dieser Zeile** enthält auch **Darin enthaltene Steuer**, für einen Beleg, der um einen Cent abweicht, die **Beschreibung**, den **Gekaufter Artikel** mit Menge und Einheit und **Wo die Kosten anfallen**. Die letzten beiden stehen dort, wenn das Unternehmen sie nutzt.
- **Die Bestellung.** Die Beträge beginnen bei dem, was die angenommene Ware noch zu berechnen lässt, frühere Rechnungen abgezogen; solange nichts angenommen wurde, beim Gesamtbetrag der Bestellung. Korrigieren Sie sie auf das, was auf dem Beleg steht. Zeilen, die Sie vorher eingegeben haben, bleiben neben denen der Bestellung stehen: Entfernen Sie, was doppelt berechnet würde. Unter **Abgleich mit der Bestellung** bietet eine Zeile, die mehr berechnet als angenommen wurde, **Angenommene Menge übernehmen** an.
- **Die Fälligkeit** wird aus dem Rechnungsdatum und dem Zahlungsziel des Lieferanten berechnet, sonst aus dem üblichen Zahlungsziel des Unternehmens. Ein Tag, den Sie selbst eingeben, bleibt.
- Ein Unternehmen ohne Umsatzsteuer sieht keinen Satz, keinen Anteil und keine Steuersumme.

**Siehe auch:** [Die Kategorie einer Lieferantenrechnung](help:user.money.purchases.category) · [Ausgabenkategorien](help:user.money.expense.categories) · [Eine Lieferung erfassen](help:user.money.purchases.delivery)

### Einen Rechnungsentwurf ändern

**Zielgruppe:** Administrator:in · Inhaber

Sie haben eine Lieferantenrechnung gespeichert und wollen sie korrigieren, bevor sie zur Genehmigung geht.

**Schritte**

1. Öffnen Sie den Entwurf in **Einkäufe** und tippen Sie auf **Bearbeiten**. Das Formular zeigt alles, was Sie gespeichert haben.
2. Korrigieren Sie, was falsch ist, und tippen Sie auf **Entwurf speichern**.
3. Tippen Sie auf **Zur Genehmigung einreichen**, wenn die Rechnung vollständig ist.

**Gut zu wissen**

- **Jemand anderes hat den Entwurf inzwischen geändert.** Es wird nichts gespeichert, und das Formular sagt es. Ihre Eingaben sind noch da: Notieren Sie, was Sie brauchen, tippen Sie auf **Neu laden und meine Eingaben verwerfen** und geben Sie es noch einmal ein.
- **Jemand hat den Entwurf inzwischen eingereicht.** Er ist kein Entwurf mehr: Das Formular schließt sich und sagt, dass Ihre Eingaben nicht gespeichert wurden.
- **Eine Rechnung ohne Datum wird nicht eingereicht.** Die App sagt, dass das Datum fehlt. Tippen Sie auf **Bearbeiten**, geben Sie das **Rechnungsdatum** vom Beleg ein, speichern Sie und reichen Sie die Rechnung noch einmal ein.
- Nur ein Entwurf lässt sich bearbeiten, und es braucht **Lieferantenrechnungen erfassen**.

**Siehe auch:** [Eine Lieferantenrechnung, von der Erfassung bis zur Genehmigung](help:user.money.purchases.bills) · [Eine Lieferantenrechnung ausfüllen](help:user.money.purchases.bill-form)

### Eine Lieferung erfassen

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Die Ware einer Bestellung ist gekommen, und Sie wollen festhalten, was angekommen ist, und sie im Lager haben.

**Schritte**

1. Öffnen Sie die gesendete Bestellung und tippen Sie auf **Wareneingang erfassen**.
2. Kam alles wie bestellt, prüfen Sie den Tag unter **Angekommen am** und tippen Sie auf **Lieferung erfassen**. Das ist alles.
3. Wenn nicht, tippen Sie auf **Etwas ist anders**. Jede Zeile zeigt, was bestellt wurde; geben Sie unter **Angekommen** ein, was kam, und unter **Abgelehnt**, was Sie davon abgelehnt haben, mit dem Grund.
4. Für einen anderen Platz, eine Charge oder andere Kosten einer Zeile tippen Sie auf **Anderer Platz, andere Charge oder Kosten**.

**Gut zu wissen**

- **Ware, die Sie selbst eingekauft und mitgebracht haben**, braucht vorher keine Bestellung: Wählen Sie unter **Neue Bestellung** den Lieferanten, die Artikel und die Mengen und tippen Sie auf **Schon da**. Die Bestellung wird gespeichert und ohne E-Mail als gesendet markiert, und dieses Formular öffnet sich. Schließen Sie es, wartet die Bestellung auf ihre Lieferung.
- **Eine Bestellung, die Sie selbst schon aufgegeben haben**, am Telefon oder im Shop des Lieferanten: Schließen Sie das Formular mit **Speichern und als gesendet markieren** ab. Die Bestellung wird in einem Schritt gespeichert und als gesendet markiert, ohne E-Mail, und ihre Seite öffnet sich. Gelingt das Markieren nicht, bleibt der Entwurf bestehen und die Seite nennt den Grund: Tippen Sie dort auf **Als gesendet markieren**.
- Eine Zeile einer neuen Bestellung beginnt mit der Einheit, dem Preis und der MwSt., mit denen der Artikel eingekauft wird; bei einem Lieferanten im Ausland wählen Sie die MwSt. selbst. **Zuletzt bezahlt** zeigt den Preis der letzten Rechnung. Ändern Sie den Preis, behält **Für diesen Lieferanten merken** ihn für die nächste Bestellung, sobald diese gesendet ist.
- Angenommen ist, was ankam, abzüglich des Abgelehnten. Abgelehnte Ware kommt nie ins Lager.
- **Ware ins Lager legen** ist eingeschaltet, wenn der Betrieb einen Artikel der Bestellung im Lager führt. Die Ware geht an den Stammplatz jedes Artikels, zum Preis der Bestellung. Schalten Sie es aus, um nur die Lieferung zu erfassen.
- **Platz für die ganze Lieferung** schickt jede Zeile an einen Platz. Bei nur einem Platz erscheint das Feld nicht.
- Eine Bestellung in anderer Währung hat keine bekannten Kosten: Geben Sie den Gesamtbetrag in Ihrer Währung ein oder lassen Sie es.
- Bricht die Verbindung beim Speichern ab, sagt das Formular, dass die Lieferung gespeichert sein kann. Tippen Sie auf **Prüfen**: Die Bestellung wird neu gelesen.
- Die Seite der Bestellung zeigt jeden Artikel einmal: was bestellt, erhalten, abgelehnt und im Lager ist, den Preis und die Summe vor MwSt. Tippen Sie auf die Menge im Lager, um zu sehen, wohin die Ware ging.
- Ein Entwurf hat noch keine Nummer. Er nennt den Tag, an dem er begonnen wurde, seine Zeilen und seine Summe, damit Sie zwei Entwürfe unterscheiden.
- Sobald Ware angenommen ist und keine Rechnung die Bestellung nennt, öffnet **Lieferantenrechnung erfassen** die Rechnung mit Lieferant und Bestellung.
- Eine zur Bestellung erfasste Rechnung steht auf ihrer Seite mit Nummer, Status und Betrag, ebenso eine Gutschrift. Tippen Sie darauf, um sie zu öffnen; **Zurück** führt wieder zur Bestellung. Eine zurückgezogene Rechnung wird nicht genannt.
- Hat der Lieferant abgelehnte Ware berechnet? Sobald diese Rechnung genehmigt ist, zeigt die Bestellung **Gutschrift erfassen**: siehe [Die Gutschrift eines Lieferanten erfassen](help:user.money.purchases.credit-note).

**Siehe auch:** [Eine Lieferantenrechnung, von der Erfassung bis zur Genehmigung](help:user.money.purchases.bills)

### Die Gutschrift eines Lieferanten erfassen

**Zielgruppe:** Administrator:in · Inhaber

Ein Lieferant nimmt einen Teil einer Rechnung zurück, zum Beispiel für abgelehnte Ware, und der geschuldete Betrag soll wieder stimmen.

**Schritte**

1. Beginnen Sie dort, wo Sie sind. Tippen Sie auf der Seite einer gesperrten Rechnung, oder der Bestellung, deren abgelehnte Ware berechnet wurde, auf **Gutschrift erfassen**. Für jede andere genehmigte Rechnung tippen Sie in **Einkäufe** auf **Einkauf / Ausgabe hinzufügen**, wählen **Gutschrift eines Lieferanten**, dann unter **Lieferant** den Lieferanten und unter **Welche Rechnung berichtigt sie?** die Rechnung.
2. Geben Sie die **Nummer der Gutschrift** ein und prüfen Sie das **Datum der Gutschrift**: Beides steht auf dem Papier.
3. Vergleichen Sie **Was zurückgenommen wird** mit dem Papier. Ware, die berechnet, aber nicht angenommen wurde, ist schon eingetragen; jede andere Zeile beginnt bei nichts. Korrigieren Sie das Feld **Zurückgenommene Menge** oder, bei einer Zeile ohne Menge, das Feld **Zurückgenommener Betrag mit MwSt.**
4. Lesen Sie die letzte Zeile. Sie sagt, was auf der Rechnung danach noch offen ist, oder was der Lieferant Ihnen danach schuldet.
5. Tippen Sie auf **Speichern und anwenden**. Die Gutschrift zählt sofort, und ihre Seite öffnet sich. Um sie später anzuwenden, tippen Sie auf **Entwurf speichern**.

**Gut zu wissen**

- **Sie dürfen sie nicht selbst anwenden?** Dann gibt es nur **Entwurf speichern**, und das Formular sagt, wer sie anwenden kann. Diese Person öffnet den Entwurf in **Einkäufe** und tippt auf **Auf die Rechnung anwenden**. Erfassen braucht **Lieferantenrechnungen erfassen**, Anwenden braucht **Ausgaben genehmigen**.
- **Eine gesperrte Rechnung** wird von selbst frei, sobald das, was sie noch berechnet, zur angenommenen Ware passt.
- **Eine bezahlte Rechnung** bleibt bezahlt: Der Lieferant schuldet Ihnen, was die Gutschrift zurücknimmt. Kommt das Geld, wählen Sie bei dieser Bewegung die Gutschrift: siehe [Bankbewegungen zuordnen](help:user.money.bank.lines).
- **Rechnung und Gutschriften nennen einander.** Die Rechnung führt sie unter **Gutschriften zu dieser Rechnung** auf, jede als **Angewendet**, **Noch nicht angewendet** oder **Zurückgezogen**; die Gutschrift nennt die Rechnung, die sie korrigiert. Tippen Sie darauf, um sie zu öffnen. Solange ein Entwurf schon alle abgelehnte Ware zurücknimmt, zeigt die Bestellung stattdessen **Entwurf der Gutschrift öffnen**.

**Siehe auch:** [Eine Lieferantenrechnung, von der Erfassung bis zur Genehmigung](help:user.money.purchases.bills) · [Eine Lieferung erfassen](help:user.money.purchases.delivery)

### Die Kategorie einer Lieferantenrechnung

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten jede Lieferantenrechnung danach einordnen, wofür das Geld ausgegeben wurde, damit Einkäufe derselben Art zusammen zu finden sind.

**Schritte**

1. Wählen Sie beim Erfassen einer Rechnung ihre **Kategorie** (optional) unter den Ausgabenkategorien des Unternehmens, oder **Keine Kategorie**. Sobald Sie den **Lieferant** wählen, wird die Kategorie der letzten Rechnung dieses Lieferanten vorgeschlagen: „Vorgeschlagen aus der letzten Rechnung dieses Lieferanten“.
2. Um die Rechnungen einer Art zu finden, öffnen Sie **Einkäufe** und wählen über der Liste der Belege eine **Kategorie**. **Alle Kategorien** zeigt wieder alle Belege.
3. Um die Kategorie einer Rechnung im Entwurf zu ändern, öffnen Sie sie aus der Liste und wählen in ihrem Detail eine andere **Kategorie**. Nur die Kategorie ändert sich; der Rest des Entwurfs bleibt, wie er ist.

**Gut zu wissen**

- Die Kategorien sind dieselbe Liste wie für Ausgaben, gepflegt unter **Ausgabenkategorien**. Ohne diese Funktion hat eine Rechnung keine Kategorie und die Liste keinen Filter.
- Der Vorschlag folgt dem Lieferanten, bis Sie selbst eine Kategorie wählen. Eine seit jener letzten Rechnung zurückgezogene Kategorie wird nicht vorgeschlagen.
- Sobald eine Rechnung zur Genehmigung eingereicht ist, ändert sich ihre Kategorie nicht mehr: Ihr Detail zeigt sie. Sie in einem Entwurf zu ändern braucht **Lieferantenrechnungen erfassen**.
- Ein Entwurf behält eine Kategorie, die nach ihrer Wahl zurückgezogen wurde; für keine andere Rechnung wird eine zurückgezogene Kategorie angeboten. Der Filter bietet auch zurückgezogene Kategorien an, damit ältere Rechnungen darunter zu finden bleiben.

**Siehe auch:** [Ausgabenkategorien](help:user.money.expense.categories) · [Eine Lieferantenrechnung, von der Erfassung bis zur Genehmigung](help:user.money.purchases.bills)

### Was der Raum schuldet: Zu zahlen

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten sehen, was der Raum noch schuldet, und erfassen, was bezahlt wurde.

**Schritte**

1. Öffnen Sie in **Einkäufe** den Reiter **Zu zahlen**, oder öffnen Sie [Geld](app:/money/cash) und tippen Sie auf **Zu zahlen**.
2. Lesen Sie **Lieferanten geschuldet** für genehmigte Rechnungen und **Den Mitgliedern geschuldet** für die Erstattungen genehmigter Belege.
3. Tippen Sie in einer Zeile auf **Zahlung erfassen**. Geben Sie den **Gezahlter Betrag**, das Datum (**Bezahlt am**), die **Zahlungsart** und, wenn Sie möchten, eine **Referenz (optional)** ein.
4. Für ein Mitglied, das dem Raum ebenfalls Geld schuldet, tippen Sie stattdessen auf **Mit einer Rechnung verrechnen**. Wählen Sie die **Rechnung**: Die Forderung begleicht diese offene Rechnung, statt ausgezahlt zu werden.
5. Um eine Lieferantengutschrift anzuwenden, tippen Sie bei der Gutschrift auf **Auf die Rechnung anwenden**. Wie Sie eine eingeben: siehe [Die Gutschrift eines Lieferanten erfassen](help:user.money.purchases.credit-note).

**Gut zu wissen**

- Erfassen Sie nur Geld, das tatsächlich gezahlt wurde. Die Zahlung wird von Ihnen gemeldet; die Bank bestätigt sie nicht.
- Eine falsche Zahlung wird nie gelöscht. Tippen Sie auf **Stornieren** und nennen Sie den Grund. Eine Zahlung, die schon einer Rechnung zugeordnet ist, kann nicht storniert werden.
- Eine Verrechnung lässt Umsatz und Umsatzsteuer der Rechnung unverändert; nur ihre Zahlung wird erklärt.
- Eine Gutschrift gilt für eine genehmigte Rechnung desselben Lieferanten, auch für eine gesperrte oder bezahlte, und nimmt nie mehr zurück, als die Rechnung berechnet hat. Was über den offenen Betrag hinausgeht, schuldet der Lieferant Ihnen: siehe [Wo eine Lieferantenrechnung steht](help:user.money.purchases.bill-state). Eine andere Person als die, die sie erfasst hat, wendet sie an, und eine andere Person als das Mitglied, dem sie zusteht, bezahlt, verrechnet oder storniert eine Erstattung, außer es kann sonst niemand oder der Betrag liegt unter dem der Einstellung **Eine Person darf Rechnungen allein genehmigen unter**. Dieser Betrag gilt in der Währung des Raums; eine Erstattung oder Gutschrift in einer anderen Währung zählt mit dem Wechselkurs, den eine andere Person dafür erfasst hat.
- In den Einstellungen des Raums bedeutet **Eine zweite Person erfasst Zahlungen ab**: Eine Zahlung ab diesem Betrag kann nicht von der Person erfasst werden, die die bezahlte Rechnung genehmigt hat. Ein Betrag in einer anderen Währung zählt mit dem Wechselkurs, den eine andere Person dafür erfasst hat; sonst erfasst eine andere Person die Zahlung. 0 schaltet die Regel aus. Kann nur die genehmigende Person Zahlungen erfassen, erfasst sie sie selbst, und das bleibt in den Ereignissen.
- Eine Zahlung zu erfassen braucht **Zahlungen an Mitglieder erfassen**; eine Verrechnung braucht **Rechnungen ausstellen & Zahlungen zuordnen**.

**Siehe auch:** [Die Seite Geld](help:user.money.cash)

### Der Mietvertrag der Räume

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Der Raum mietet seine Räumlichkeiten, und Sie möchten Miete und Nebenkosten einmal erfassen, mit ihrem Verlauf.

<!-- image: user-money-purchases-lease -->

**Schritte**

1. Öffnen Sie [Einkauf](app:/money/purchases) und tippen Sie auf **Mietvertrag**.
2. Tippen Sie auf **Mietvertrag hinzufügen**. Wählen Sie den **Vermieter (ein Lieferant)**, schreiben Sie die **Räume (Adresse)** und den **Beginn**. Ergänzen Sie **Fest bis**, **Kündigungsfrist in Monaten**, die **Kaution** und eine **Indexierung (Notiz)**, wenn der Vertrag sie vorsieht.
3. Tippen Sie unter **Miete und Nebenkosten** auf **Neuer Betrag**. Wählen Sie die **Kostenart** (**Miete**, **Nebenkostenvorauszahlung** oder **Andere Kosten**), den **Betrag**, den Rhythmus (**Zahlung**) und den Starttag (**Ab**).
4. Ändert sich die Miete, fügen Sie ab ihrem Datum einen **Neuer Betrag** hinzu. Er ersetzt den geltenden Betrag; der frühere bleibt im Verlauf.
5. Um den Vertrag zu beenden, tippen Sie auf **Kündigen**. Geben Sie **Gekündigt am**, **Der Vertrag endet am** und **Warum endet er?** ein.
6. Rechnet der Vermieter die Nebenkosten des Jahres ab, tippen Sie auf **Nebenkosten abrechnen**. Geben Sie den Zeitraum, den **Abgerechneter Betrag** und den Zahltag (**Fällig am**) ein.

**Gut zu wissen**

- Erfassen Sie den Vermieter zuerst als Lieferanten.
- Nach der Kündigung enden die geplanten Beträge am Vertragsende. Bereits vorgelegte Fälligkeiten bleiben erhalten.
- Eine Abrechnung zieht die im Zeitraum gezahlten Vorauszahlungen ab: Ein Saldo ist am gewählten Tag fällig, ein Überschuss wird als Gutschrift erfasst. Ein Zeitraum wird nur einmal abgerechnet.
- Den Vertrag zu erfassen braucht **Mietvertrag der Räume erfassen**; der Raum muss **Mietvertrag der Räume** eingeschaltet haben.

**Siehe auch:** [Mietfälligkeiten und die Rechnungen, die sie decken](help:user.money.purchases.commitments) · [Lieferantensalden](help:user.money.suppliers.balance)

### Mietfälligkeiten und die Rechnungen, die sie decken

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Der Mietvertrag oder ein gemieteter Raum erwartet jeden Monat Miete, und Sie möchten jeden Monat der Rechnung des Vermieters zuordnen, ohne die Kosten doppelt zu zählen.

**Schritte**

1. Tippen Sie in **Mietvertrag** oder **Gemietete Räume** auf **Fälligkeiten**.
2. Lesen Sie jeden Monat: **Erwartet**, **Teilweise zugeordnet** oder **Zugeordnet**.
3. Tippen Sie bei einem Monat auf **Rechnung zuordnen**. Wählen Sie die **Rechnung** und die **Zeile der Rechnung** und geben Sie den **Gedeckter Betrag** ein.
4. Weicht die Rechnung von dem ab, was der Monat erwartet, tippen Sie auf **Abweichung akzeptieren** und schreiben Sie **Warum die Rechnung abweicht**.
5. Eine falsche Zuordnung machen Sie mit **Rückgängig** und Begründung rückgängig.

**Gut zu wissen**

- Eine einem Monat zugeordnete Rechnung ersetzt dessen Erwartung; sie fügt nie zweite Kosten hinzu.
- Zuordnen lassen sich nur offene oder genehmigte Lieferantenrechnungen des Vermieters, bis zu dem, was der Monat noch erwartet.
- Eine akzeptierte Abweichung geht an die Validierenden: Nichts ändert sich, bevor sie entscheiden.

**Siehe auch:** [Der Mietvertrag der Räume](help:user.money.purchases.lease) · [Gemietete Räume](help:user.money.purchases.rented-rooms)

### Gemietete Räume

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Der Raum mietet Räume bei einem Vermieter, und Mitglieder sollen sie nur während der Miete buchen, und nur die Mitglieder, die Sie wählen.

<!-- image: user-money-purchases-rented-rooms -->

**Schritte**

1. Öffnen Sie im Grundriss bei der Etage **Als Ganzes reservierbar** und schalten Sie **Wir mieten diese Etage von jemand anderem** ein; oder schalten Sie es in **Gemietete Räume** unter **Etagen** ein. Ihre Räume sind dann nur innerhalb einer Miete buchbar.
2. Öffnen Sie [Einkauf](app:/money/purchases), tippen Sie auf **Gemietete Räume** und bei einem Raum auf **Diesen Raum mieten**.
3. Wählen Sie den **Vermieter**, den **Erster Tag** und, wenn die Miete endet, den **Letzter Tag (optional)**. Geben Sie die **Monatliche Kosten für den Space** und die **Gebühr pro Halbtag für ein Mitglied (optional)** ein.
4. Wählen Sie, wer buchen darf: **Für alle Mitglieder offen**, oder **Zusätzlich offen für diese Mitglieder**, **Zusätzlich offen für diese Rollen** oder **Zusätzlich offen für diese Tarife**, jeweils mit eigener Gebühr, wenn Sie möchten.
5. Um den Raum an Ihre Kunden zu vermieten, schalten Sie **An Kunden vermieten** ein. Der Schalter ist da, wenn der Space Plätze an Kunden vermietet. Prüfen Sie zuerst Ihren Mietvertrag: Ob der Vermieter das erlaubt, regelt der Vertrag.
6. Setzen Sie den **Status** auf **Aktiv: buchbar** und tippen Sie auf **Speichern**.

**Gut zu wissen**

- Ein gemieteter Raum ist nur während seiner Mietzeit buchbar, und nur für die gewählten Personen. Sonst sieht ihn niemand.
- **An Kunden vermieten** zeigt den Raum niemandem und lässt niemanden selbst buchen: Nur wer Plätze vermietet, bucht ihn für einen Kunden, innerhalb der Mietzeit. Schalten Sie es wieder aus, bleiben die schon gebuchten Vermietungen; neue werden abgelehnt.
- Solange der Status **Entwurf: nicht buchbar** ist, kann niemand buchen. Ist die Miete **Beendet**, ist der Raum bis zu einer neuen Miete nicht buchbar.
- Die monatlichen Kosten erscheinen unter **Fälligkeiten**, um sie den Rechnungen des Vermieters zuzuordnen.
- Gemietete Räume zu verwalten braucht **Standorte verwalten und den Grundriss bearbeiten**; der Raum muss **Gemietete Räume** eingeschaltet haben.

**Siehe auch:** [Mietfälligkeiten und die Rechnungen, die sie decken](help:user.money.purchases.commitments)

### Das Anlagenverzeichnis

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Der Raum hat langlebige Ausstattung gekauft, und Sie möchten sie erfassen und so behandeln, wie Ihre Steuerberatung entscheidet.

<!-- image: user-money-purchases-equipment -->

**Schritte**

1. Klassifizieren Sie die Zeile beim Einkauf als langlebige Ausstattung.
2. Öffnen Sie [Einkauf](app:/money/purchases), tippen Sie auf **Anlagen** und dann auf **Anlage erfassen**. Wählen Sie die **Einkaufszeile** und geben Sie die **Bezeichnung der Anlage** ein.
3. Tippen Sie auf **Behandlung festlegen**. Wählen Sie **Als Anlage aktivieren** oder **Als Aufwand buchen**, schreiben Sie die **Grundlage der Entscheidung** und ergänzen Sie **Nutzungsbereit seit** nur, wenn Sie es wissen.
4. Um die Zahlen Ihrer Steuerberatung festzuhalten, tippen Sie auf **Bewertungen des Steuerberaters** und **Datei importieren** (oder **Einen Vermögenswert erfassen**). Prüfen Sie die Vorschau und tippen Sie auf **Bestätigen**.

**Gut zu wissen**

- Jedes Stück zeigt seinen Stand: **Behandlung offen**, **Aktiviert, in Gebrauch**, **Als Aufwand gebucht** oder **Ausgeschieden**.
- Die Kosten stehen fest, sobald der abziehbare Vorsteueranteil des Einkaufs qualifiziert ist.
- Bewertungen sind nur Belege: Aus ihnen wird nichts gebucht, und eine leere Zahl bleibt unbekannt. Ein späterer Stapel ersetzt den früheren und sagt, warum.
- Erfassen braucht **Lieferantenrechnungen erfassen**; Behandlung und Bewertungen brauchen **Tarife und Abrechnungsregeln verwalten** und **Workspace-Finanzen einsehen**.

**Siehe auch:** [Eine Lieferantenrechnung, von der Erfassung bis zur Genehmigung](help:user.money.purchases.bills)

### Die Seite Geld

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten das erfasste Geld sehen, das hereinkam und hinausging, und was noch zu zahlen ist.

<!-- image: user-money-cash -->

**Schritte**

1. Öffnen Sie [Geld](app:/money/cash), oder tippen Sie in [Meine Finanzen](app:/money) auf **Geld**.
2. Tippen Sie auf **Ein- und Ausgänge nach Monat** für die erfassten Zahlungen, Monat für Monat.
3. Tippen Sie auf **Zu zahlen** für das, was der Raum noch schuldet.
4. Tippen Sie auf **Kontoauszüge**, um einen Auszug zu importieren und seine Zeilen zuzuordnen, wenn der Raum sie nutzt.

**Gut zu wissen**

- Die Seite zeigt erfasste Zahlungen, keinen abgestimmten Kontostand.
- Sie erscheint für Administrator:innen, wenn der Raumstatus oder der Einkauf eingeschaltet ist.

**Siehe auch:** [Was der Raum schuldet: Zu zahlen](help:user.money.purchases.to-pay)

### Bankkonten

**Zielgruppe:** Administrator:in · Inhaber

Ein Bankkonto ist ein einziger Datensatz des Unternehmens: das Konto, in das seine Kontoauszüge eingelesen werden, gleich unter welchem Namen die Dateien der Bank es führen.

**Schritte**

1. Öffnen Sie **Einstellungen**, dann **Stammdaten**, dann **Bankkonten**.
2. Tippen Sie auf **Bankkonto hinzufügen** und geben Sie **Kontoname**, **IBAN**, gegebenenfalls **Weitere Kennungen** und die Namen an, unter denen es **Auch bekannt als** ist (einer pro Zeile), seine **Währung** und, wenn das Unternehmen hier seine Bücher führt, sein **Sachkonto**.
3. Wählen Sie beim Einlesen eines Auszugs sein Konto: Eine Datei desselben Kontos unter zwei Namen liest nie eine Buchung zweimal ein.

**Gut zu wissen**

- **Auszüge ohne Konto** listet die Namen, unter denen Auszüge eingelesen wurden und die noch kein Konto trägt. Tippen Sie auf **Einem Konto hinzufügen**, um einen Namen seinem Konto hinzuzufügen: Seine Auszüge gehören dann zu diesem Konto.
- Ein Name, eine IBAN oder eine Kennung gehört nur zu einem Konto.
- Ein nicht mehr genutztes Konto wird archiviert: Seine Auszüge behalten es.

### Bankbewegungen zuordnen

**Zielgruppe:** Administrator:in · Inhaber

Jede Bewegung eines importierten Kontoauszugs wartet, bis eine Person sagt, was sie ist. Ein Vorschlag ist nur ein Vorschlag: Entschieden ist erst, was Sie bestätigen.

**Schritte**

1. Öffnen Sie [Kontoauszüge](app:/money/bank) und tippen Sie auf einen Auszug: Seine Bewegungen stehen unter **2 · Bewegungen zuordnen**.
2. Geldeingang: Tippen Sie auf die Bewegung und wählen Sie die Rechnung, die sie bezahlt. Die wahrscheinlichen stehen zuerst, jede mit ihrem Grund: *Betrag gleich, Nummer im Text, 2 Tage Abstand*. **Zahlung prüfen** öffnet sich und zeigt je Rechnung, was offen ist, was diese Zahlung deckt und was noch offen bleibt. Prüfen Sie es und tippen Sie auf die Schaltfläche, die den Betrag nennt, etwa **150,00 € für 2 Rechnungen bestätigen**. Ergeben Rechnungen zusammen genau den eingegangenen Betrag, sind sie schon gewählt. **1 Zuordnung per Referenz bestätigen** bestätigt in einem Schritt die Bewegungen, deren Referenz eine Rechnung über genau den offenen Betrag nennt.
3. Geldeingang eines Kunden ohne Rechnung: Tippen Sie auf **Noch keine Rechnung: Zahlung eines Kunden**, wählen Sie den **Kunden** und tippen Sie auf **Zahlung erfassen**. Die Bewegung gilt dann als Zahlung dieses Kunden, in Rechnungen zuzuordnen.
4. Eine Zahlung eines Kunden, die auf ihre Zuordnung wartet: Tippen Sie darauf, dann auf **Rechnungen öffnen**, um sie unter **Zu tun** einer oder mehreren Rechnungen zuzuordnen, auf **Mit einer Rechnung abgleichen**, um hier eine Rechnung zu begleichen, oder auf **Zurücknehmen**, wenn es nicht das Geld dieses Kunden ist.
5. Geldausgang: Tippen Sie auf die Bewegung. Wählen Sie die bereits als geleistet erfasste Zahlung oder unter **Offene Rechnungen, die sie bezahlt** die Rechnung des Lieferanten. DesKilo zeigt, was die Rechnung noch schuldet, was diese Bewegung bezahlt und was danach offen bleibt. Tippen Sie auf die Schaltfläche, die den Betrag nennt, etwa **300,00 € für Rechnung F-2041 bestätigen**. Eine Rechnung wird vorgeschlagen, wenn das Geld an die IBAN des Lieferanten ging oder die Bewegung den Lieferanten nennt und genau den offenen Betrag bezahlt.
6. Eine Bewegung, die einer eines anderen Auszugs gleicht: Tippen Sie darauf und wählen Sie **Es ist ein Duplikat** oder **Behalten**.
7. Geldeingang von einem Zahlungsanbieter: Tippen Sie auf die Bewegung, dann auf **Eine Auszahlung eines Anbieters ist eingegangen**. Wählen Sie die Auszahlung und tippen Sie auf **Als eingegangen markieren**. Eine Auszahlung über denselben Betrag wird vorgeschlagen, wenn nur sie innerhalb der Tage des Zuordnungsfensters erwartet wird.
8. Eine Bankgebühr, eine Steuer, ein Übertrag zwischen eigenen Konten oder eine private Bewegung: Tippen Sie auf die Bewegung, dann auf **Beiseitelegen**. Wählen Sie **Was es ist**, fügen Sie eine **Notiz** hinzu (nötig bei **Sonstiges**) und tippen Sie auf **Beiseitelegen**.
9. Geldeingang, den ein Kunde bereits gemeldet und Sie angenommen haben: Tippen Sie auf die Bewegung. Unter **Vom Kunden gemeldete Zahlungen** steht die Zahlung desselben Betrags zuerst, mit dem Tag, an dem der Kunde bezahlt haben will, und der Zahl der beglichenen Rechnungen; ist sie die einzige, ist sie schon gewählt. Tippen Sie auf **Bestätigen**.
10. Geldausgang, der eine erstattete Gutschrift zurückbezahlt hat: Tippen Sie auf die Bewegung, wählen Sie die Gutschrift unter **Erstattungen auf Gutschriften** und tippen Sie auf die Schaltfläche, die den Betrag nennt. Eine in mehreren Teilen erstattete Gutschrift steht für jeden Teil einmal in der Liste: Jede Bewegung bezahlt einen Teil zurück, und DesKilo zeigt, was noch zu erstatten ist.
11. Ein Übertrag zwischen eigenen Konten: Tippen Sie auf die Bewegung, die ein Konto verlassen hat. **Ein Übertrag zwischen eigenen Konten?** schlägt die Bewegungen Ihrer anderen Konten über denselben Betrag innerhalb der Tage des Zuordnungsfensters vor, die Überweisungen der Bank zuerst, die erste gewählt. Tippen Sie auf **Paaren** oder auf **Anders entscheiden**, um zu den anderen Möglichkeiten zu gehen.
12. Zurückgekommenes Geld: Tippen Sie auf die eingehende Bewegung. **Eine zurückgekommene Zahlung?** schlägt die Zahlungen vom selben Konto über denselben Betrag vor, den nächsten Tag zuerst, und kommt zuerst, wenn der Text der Bank eine zurückgegebene Lastschrift nennt. Füllen Sie **Warum sie zurückkam** aus und tippen Sie auf **Rückkehr bestätigen** oder auf **Anders entscheiden**, um zu den anderen Möglichkeiten zu gehen.
13. Geldeingang, mit dem ein Lieferant Geld zurückzahlt: Tippen Sie auf die Bewegung. **Zahlt ein Lieferant Geld zurück?** zeigt, was Ihre Lieferanten aus Gutschriften noch schulden, die des Zahlenden zuerst, jede mit ihrem Betrag: *Erstattung von Fibre Nord, Gutschrift GS-7*. Tippen Sie auf die Gutschrift, die zurückgezahlt wird, und die Bewegung ist zugeordnet, oder auf **Anders entscheiden**, um zu den anderen Möglichkeiten zu gehen. In einem breiten Fenster stehen dieselben Gutschriften neben der Bewegung, über den Rechnungen.
14. Geldausgang für eine Rechnung, die noch nicht bezahlt werden kann: Tippen Sie auf die Bewegung. DesKilo nennt die Rechnung dieses Lieferanten über denselben Betrag und sagt, warum sie wartet, etwa *FN-9, 49,90 €, ist angehalten: sie weicht von der angenommenen Ware ab*. Tippen Sie auf **Rechnung öffnen**, um sie zu lesen. Geben Sie sie im [Einkauf](app:/money/purchases) frei, genehmigen oder vervollständigen Sie sie dort und bestätigen Sie dann hier die Zahlung. **Lieferantenrechnung erfassen** ist für eine Rechnung, die Sie noch nicht erfasst haben.

**Gut zu wissen**

- Beim Prüfen einer Zahlung können Sie einen Betrag ändern, eine Rechnung entfernen oder auf **Weitere Rechnung hinzufügen** tippen. **Rechnung ändern** führt zurück zur Liste, **Kunden ändern** beginnt mit einem anderen Kunden von vorn.
- Deckt eine Zahlung weniger als die Rechnung, bleibt der Rest offen; eine Notiz ist nicht nötig. Was über die Rechnungen hinaus gezahlt wurde, bleibt als Guthaben des Kunden. Bei einer einzelnen Rechnung können Sie stattdessen eine Gutschrift über den Überschuss erstellen oder die Zahlung trotzdem mit Begründung akzeptieren.
- Schlägt das Speichern fehl, bleibt die Prüfung offen, mit allem, was Sie eingegeben haben: Tippen Sie auf **Erneut versuchen**, die Zahlung wird trotzdem nur einmal gebucht. Nach **Noch keine Antwort** tippen Sie auf **Erneut prüfen**: DesKilo liest die Bewegung und sagt, ob die Zahlung gebucht ist.
- Ein Geldeingang, der mehrere Rechnungen bezahlt oder ein Guthaben hinterlassen hat, zeigt es: *2 Rechnungen · 150,00 € zugeordnet · 0,00 € Guthaben*. Tippen Sie auf eine zugeordnete Bewegung, um jede bezahlte Rechnung zu sehen, auch über eine Gutschrift, mit ihrem Betrag und dem noch offenen Rest; tippen Sie auf eine Rechnung, um sie zu öffnen. **Rückgängig machen** ist dort eine eigene Schaltfläche und fragt nach einem Grund.
- Eine von mehreren Rechnungen lässt sich einzeln zurücknehmen: Tippen Sie auf die Bewegung, dann auf das Symbol zum Rückgängigmachen neben der Rechnung, und nennen Sie den Grund. Diese Rechnung ist um den Betrag wieder offen, die übrigen bleiben bezahlt, und das Geld ist für eine andere Rechnung desselben Kunden frei: **Restliche … zuordnen**, mit dem Betrag, ordnet es einer zu. Eine Zuordnung, die eine Gutschrift erzeugt hat, wird so nicht zurückgenommen.
- Jede Entscheidung wird an der Bewegung zurückgenommen, mit einem Grund, der festgehalten bleibt: **Rückgängig machen** öffnet die Rechnung oder die ausgehende Zahlung wieder. Wird eine aus einer Bewegung bezahlte Rechnung zurückgenommen, bleibt sie bezahlt, außer Sie schalten auch **Auch die Zahlung der Rechnung aufheben: Die Rechnung ist wieder offen** ein.
- **Zurücknehmen** hebt die Zahlung eines Kunden durch eine Korrektur auf seinem Konto auf und öffnet die Bewegung wieder. Eine bereits einer Rechnung zugeordnete Zahlung wird zuerst dort zurückgenommen.
- Eine Rechnung wird aus einer Bewegung mit dem Valutadatum der Bank per Überweisung bezahlt, und nur für einen Betrag, den die Rechnung noch schuldet.
- Die Zahl der noch zuzuordnenden Bewegungen lässt die Zahlung eines Kunden aus: Sie zählt in Rechnungen unter **Zu tun**, bis sie zugeordnet ist.
- Eine als eingegangen markierte Auszahlung trägt nichts in die Bücher ein: Die enthaltenen Zahlungen und die Auszahlung selbst werden aus der Abrechnung des Anbieters erfasst. Eine Auszahlung geht über eine einzige Bewegung ein.
- Auch eine beiseitegelegte Bewegung trägt nichts ein: keine Ausgabe, keinen Übertrag zwischen Konten. Sie verlässt nur die noch zuzuordnenden Bewegungen.
- **Wieder öffnen** öffnet den Eingang einer Auszahlung oder eine beiseitegelegte Bewegung wieder, mit einem Grund, der festgehalten bleibt.
- Zwei als Übertrag zwischen eigenen Konten gepaarte Bewegungen tragen nichts in die Bücher ein: Beide werden als solcher beiseitegelegt und nennen einander. Das Paaren erfordert sowohl **Rechnungen ausstellen & Zahlungen zuordnen** als auch **Zahlungen an Mitglieder erfassen**. Wird eine wieder geöffnet, öffnen sich beide.
- Eine Rückkehr macht jede Zahlung der ausgehenden Bewegung mit Ihrer Begründung rückgängig, und eine damit bezahlte Rechnung ist wieder fällig; beide Bewegungen werden als zurückgekommene Zahlung beiseitegelegt und nennen einander. Wird eine wieder geöffnet, öffnen sich beide; die Zahlungen bleiben rückgängig gemacht.
- Eine einer gemeldeten Zahlung zugeordnete Bewegung trägt nichts Neues ein: Die Zahlung hat ihre Rechnungen schon beglichen. Zwei gemeldete Zahlungen desselben Betrags werden beide gezeigt, keine ist vorgewählt. **Lösen** öffnet die Bewegung wieder, mit einem Grund, der festgehalten bleibt; die Zahlung behält ihre Rechnungen.
- Eine Rechnung oder Erstattung, deren Nummer im Text der Bank steht, ist beim Öffnen der Bewegung schon gewählt: Prüfen Sie den Betrag, bevor Sie bestätigen. Passt nur der Betrag, steht **Vorgeschlagen** dabei, und Sie wählen selbst.
- Auch die Bewegung einer Erstattung trägt nichts Neues ein: Die Erstattung ist auf der Gutschrift schon erfasst, und sie oder einer ihrer Teile muss über diesen Betrag bestätigt sein. Die Rücknahme öffnet die Bewegung mit einem Grund wieder; die Erstattung bleibt.
- Eine Rechnung bezahlen oder diese Zahlung zurücknehmen erfordert **Zahlungen an Mitglieder erfassen**; einen Geldeingang zuordnen oder als Zahlung eines Kunden erfassen erfordert **Rechnungen ausstellen & Zahlungen zuordnen**.
- Die Erstattung eines Lieferanten nimmt den kleineren Betrag: was von der Bewegung oder was von der Gutschrift übrig ist. Eine größere Bewegung bleibt mit dem Rest offen, für eine andere Gutschrift desselben Lieferanten. Kosten und Umsatzsteuer werden nicht gebucht: Das hat die Gutschrift schon getan. Zum Zurücknehmen tippen Sie auf die Bewegung, auf **Erstattung rückgängig machen**, falls ein Teil noch offen ist, und nennen den Grund: Der Lieferant schuldet den Betrag wieder. In einem abgeschlossenen Buchungszeitraum geht beides nicht. Beides erfordert **Zahlungen an Mitglieder erfassen**.

### Katalog der Mitgliedschaften und Karten

**Zielgruppe:** Administrator:in · Inhaber

Alles, was ein Kunde kauft, um das Unternehmen zu nutzen, steht auf einer Seite: die Mitgliedschaften, die Mehrfachkarten mit einer Zahl von Nutzungen und die Einzelnutzungen, die des Coworkings wie die des Studios. Jeder Eintrag sagt, was eine Nutzung ist (ein halber Tag, eine Einheit, ein Tag oder eine Stunde), wie viele Nutzungen er enthält oder welchen Anteil am Monat eine Mitgliedschaft erlaubt, wie lange die Nutzungen gelten und den Preis.

**Schritte**

1. Schalten Sie **Katalog der Mitgliedschaften und Karten** unter **Einstellungen**, dann **Funktionen** ein.
2. Öffnen Sie **Einstellungen**, dann **Stammdaten**, dann **Katalog der Mitgliedschaften und Karten**. **Mitgliedschaften**, **Mehrfachkarten** und **Einzelnutzungen** listen, was angeboten wird; **Nicht mehr angeboten** listet den Rest.
3. Tippen Sie auf eine Karte oder Mitgliedschaft des Studios, um sie hier zu ändern; **Produkt hinzufügen** legt eine an, die Archiv-Schaltfläche bietet sie nicht mehr an und **Wieder anbieten** nimmt sie zurück ins Angebot. Die Anteile und Preisstufen, die Karten, die Tagespakete und die Gästepässe öffnen weiterhin die Seite, auf der sie bearbeitet werden.
4. Auf der Seite eines Mitglieds zeigt **Was es besitzt** seine laufende Mitgliedschaft und die Nutzungen, die ihm in jeder Einheit bleiben.
5. Mit eingeschalteter Kasse legt die Kassen-Schaltfläche einer Karte oder eines Tagespakets den Kassenartikel fest, der sie verkauft. Wird dieser Artikel an der Kasse verkauft, erhält die Kundin oder der Kunde die Karte oder die zusätzlichen Halbtage des Monats; ein korrigierter Beleg nimmt sie zurück.

**Gut zu wissen**

- Mit eingeschaltetem Katalog bezahlt eine in Stunden gezählte Karte einen Termin nach seiner Dauer: Ein zweistündiger Termin verbraucht zwei Stunden, und eine Stornierung gibt sie zurück.
- Eine Mitgliedschaft nach Anteil wird nach der Preisstufe berechnet, in die ihr Anteil fällt: Ändert sich eine Stufe, ändert sich hier ihr Preis.
- Ein Tagespaket gilt bis zum Ende des Monats, in dem es gekauft wurde; eine Karte für ihre Monate oder ohne Ablauf.
- Mit eingeschaltetem Katalog nutzt eine Platzbuchung über den Monatsanteil hinaus die in Halbtagen gezählten Karten des Mitglieds, die zuerst ablaufenden zuerst; eine stornierte oder verschobene Buchung gibt die Halbtage zurück.
- Die Seite dient zum Lesen und Finden: Ein Eintrag wird weiterhin auf der Seite geändert, die ihn führt.

### Ausgabenkategorien

**Zielgruppe:** Administrator:in · Inhaber

Die Kategorien, unter denen eine Ausgabe, ein Beleg oder eine Lieferantenrechnung erfasst wird, sind die eigene Liste des Unternehmens, in seinen eigenen Worten. Ein Unternehmen beginnt mit vier: Kaffee & Küche, Verbrauchsmaterial, Ausstattung und Sonstiges.

**Schritte**

1. Öffnen Sie **Einstellungen**, dann **Stammdaten**, dann **Ausgabenkategorien**.
2. Tippen Sie auf **Neue Kategorie**, geben Sie den **Name** ein und speichern Sie. Tippen Sie auf eine Kategorie, um sie umzubenennen, oder ordnen Sie sie mit **Nach oben** und **Nach unten** in der Reihenfolge, in der das Ausgabenformular sie anbietet.
3. Berechnet das Unternehmen Umsatzsteuer, können Sie auch den **Üblicher USt-Satz (%)** und den **Üblicher abziehbarer Anteil (%)** der hier abgelegten Rechnungen eingeben. Beides ist optional.
4. Tippen Sie bei einer nicht mehr gebrauchten Kategorie auf **Stilllegen**: Sie wird für neue Ausgaben nicht mehr angeboten. **Stillgelegte Kategorien** führt sie mit **Wieder aktivieren** auf.

**Gut zu wissen**

- Eine Ausgabe behält die Kategorie, unter der sie erfasst wurde: Umbenennen oder Stilllegen ändert nie, was schon erfasst ist.
- Eine vorgegebene Kategorie steht in den Worten der App, bis Sie ihr einen eigenen Namen geben; ein leerer Name gibt die Worte der App zurück.
- Zwei aktive Kategorien können nicht denselben Namen tragen. Eine Kategorie wird nie gelöscht, nur stillgelegt.
- Das Ausgabenformular, das Belegformular und das Formular einer Lieferantenrechnung bieten nur die Kategorien dieser Liste an.
- **Der übliche USt-Satz** wird auf einer Lieferantenrechnung dieser Kategorie eingetragen, wenn weder die Bestellung noch der Artikel noch die letzte Rechnung dieses Lieferanten einen Satz nennt. Bleibt er leer, gilt der Regelsatz des Unternehmens. Bei einem Lieferanten im Ausland wird er nicht vorgeschlagen.
- **Der übliche abziehbare Anteil** wird eingetragen, wenn die letzte Rechnung dieses Lieferanten keinen nennt. Bleibt er leer, ist die ganze Umsatzsteuer abziehbar.
- Auf der Rechnung können Sie anders wählen, und Ihre Wahl bleibt. Ein neuer üblicher Satz oder Anteil ändert keine schon gespeicherte Rechnung.

**Siehe auch:** [Eine Lieferantenrechnung ausfüllen](help:user.money.purchases.bill-form)

### Leistungskategorien

**Zielgruppe:** Administrator:in · Inhaber

Die Kategorien, unter denen die Leistungen auf der Leistungsseite und auf der öffentlichen Seite geführt werden, sind die eigene Liste des Unternehmens, in seinen eigenen Worten. Ein Unternehmen beginnt mit den Texten, die seine Leistungen schon trugen.

**Schritte**

1. Öffnen Sie **Einstellungen**, dann **Stammdaten**, dann **Leistungskategorien**.
2. Tippen Sie auf **Neue Kategorie**, geben Sie den **Name** ein und speichern Sie. Tippen Sie auf eine Kategorie, um sie umzubenennen, oder ordnen Sie sie mit **Nach oben** und **Nach unten**.
3. Tippen Sie bei einer nicht mehr gebrauchten Kategorie auf **Stilllegen**: Sie wird für weitere Leistungen nicht mehr angeboten. **Stillgelegte Kategorien** führt sie mit **Wieder aktivieren** auf.
4. Wählen Sie im Blatt einer Leistung ihre **Kategorie** aus dieser Liste, oder **Keine Kategorie**.

**Gut zu wissen**

- Eine Leistung behält ihre Kategorie: Umbenennen ändert den Namen an allen Leistungen, die sie tragen, und Stilllegen lässt sie an ihnen.
- Im Blatt einer bereits geführten Leistung ist **Verkaufseinheit** die Einheit, in der eine Zeile sie verkauft. Leer folgt sie der Gruppe der Leistung; die leere Auswahl gibt sie an die Gruppe zurück.
- Zwei aktive Kategorien können nicht denselben Namen tragen. Eine Kategorie wird nie gelöscht, nur stillgelegt.
- Das Blatt einer Leistung bietet nur die Kategorien dieser Liste an.

### Exportprofile der Buchhaltung

**Zielgruppe:** Administrator:in · Inhaber

Die Nummern, die die Datei eines Steuerberaters braucht, werden einmal je Aussteller festgehalten, statt bei jedem Export eingetippt zu werden. Für DATEV sind das die Berater- und Mandantennummer, die Kontenlänge und das erste Debitoren- und Kreditorenkonto. Ein Export geht von seinem Profil aus, und das Exportprotokoll nennt das verwendete Profil.

**Schritte**

1. Öffnen Sie **Einstellungen**, dann **Stammdaten**, dann **Exportprofile der Buchhaltung**.
2. Tippen Sie auf **Neues Profil**, wählen Sie den **Aussteller** (einen Standort oder das ganze Unternehmen), tragen Sie die Nummern ein und speichern Sie. Tippen Sie auf ein Profil, um seine Nummern zu ändern.
3. Tippen Sie bei einem nicht mehr gebrauchten Profil auf **Stilllegen**: Kein Export geht mehr von ihm aus. **Stillgelegte Profile** führt sie mit **Wieder aktivieren** auf.
4. Wählen Sie beim DATEV-Export das **Profil**, und die Nummern sind ausgefüllt. Schalten Sie **Diese Nummern festhalten** ein, um das Eingetippte für den nächsten Export zu behalten.

**Gut zu wissen**

- Jeder Aussteller hat ein aktives DATEV-Profil.
- Ein Export, der von einem Profil ausging, zeigt es im Exportprotokoll, was auch später mit dem Profil geschieht.
- Die Beraternummer hat 1 bis 7 Ziffern, die Mandantennummer 1 bis 5; die Kontenlänge liegt zwischen 4 und 8.

### Profile für die Umsatzsteuer-Voranmeldung

**Zielgruppe:** Administrator:in · Inhaber

Wer die Umsatzsteuererklärungen abgibt, wird je Land festgehalten, mit dem Tag, ab dem die Angaben gelten: Finanzamt, Steuernummer, Anmeldezeitraum, die italienische erklärende Person und die spanischen Kennzeichen. Jede Erklärung behält die Angaben, mit denen sie erstellt wurde; die Datei einer abgegebenen Erklärung ändert sich nicht, wenn sich das Unternehmen oder die Angaben später ändern.

**Schritte**

1. Öffnen Sie **Einstellungen**, dann **Stammdaten**, dann **Profile für die Umsatzsteuer-Voranmeldung**.
2. Tippen Sie auf **Erklärungsangaben hinzufügen**, wählen Sie das **Land** und den Tag, ab dem die Angaben gelten, füllen Sie aus, was das Land verlangt, und speichern Sie.
3. Um die Angaben zu ändern, tippen Sie auf eine Zeile: Eine neue Zeile beginnt mit ihren Angaben und einem eigenen Tag. Die frühere Zeile bleibt für die Erklärungen, die mit ihr erstellt wurden.
4. Tippen Sie bei einer Zeile, die nicht mehr gilt, auf **Stilllegen**. **Stillgelegte Profile** listet sie, mit **Wieder aktivieren**.

**Gut zu wissen**

- Eine Erklärung hält beim Erstellen das Unternehmen fest, wie es ist, und die Zeile, die am letzten Tag des Zeitraums gilt. Erneut erstellt, übernimmt sie beides neu; abgegeben, behält sie es.
- Fragt eine Umsatzsteuerdatei zum ersten Mal die Angaben des Landes ab (die italienische erklärende Person, die spanischen Kennzeichen, die Steuernummer), werden die Antworten hier ab dem ersten Tag des Zeitraums festgehalten: Die nächste Datei fragt nichts mehr.
- Eine Erklärung, die vor dieser Funktion abgegeben wurde, hat keine festgehaltenen Angaben: Ihre Datei fragt sie erneut ab und sagt es.

### Zahlungsprofile

**Zielgruppe:** Administrator:in · Inhaber

Ein Zahlungsprofil sagt, wann eine Rechnung oder Eingangsrechnung fällig ist: die Tage nach ihrem Datum, dann bis zum Monatsende oder nicht. Es trägt außerdem ein Skonto (einen Prozentsatz und seine Tage), den Verzugszins als Jahressatz und die Mahnpauschale. Ein Profil ist der Standard des Unternehmens; ein Mitglied oder ein Lieferant kann ein eigenes haben.

**Schritte**

1. Öffnen Sie **Einstellungen**, dann **Stammdaten**, dann **Zahlungsprofile**.
2. Tippen Sie auf **Neues Profil**, geben Sie **Bezeichnung** und **Tage bis zur Fälligkeit** an, schalten Sie **Dann bis zum Ende dieses Monats** ein, wo es gilt, und füllen Sie **Skonto (%)** mit **Skonto innerhalb von (Tagen)**, **Verzugszins (% pro Jahr)** und **Mahnpauschale** aus, wo das Unternehmen sie angibt. Schalten Sie **Standard des Unternehmens** für das Profil ein, dem ein Mitglied oder ein Lieferant ohne eigenes folgt.
3. Tippen Sie bei einem Profil auf den Stern, um es zum Standard zu machen, oder auf **Stilllegen**, um es nicht mehr anzubieten; ein stillgelegtes Profil kommt mit **Wieder aktivieren** zurück.
4. Für ein Mitglied öffnen Sie seine Seite: Die Karte **Zahlungsbedingungen** nennt das Profil, nach dem seine Rechnungen fällig sind. Wer Zahlungsbedingungen ändern darf, wählt ein anderes **Zahlungsprofil** und tippt auf **Dieses Profil beantragen**; die Änderung geht in die Freigabe wie eine Änderung des Bedingungstexts.
5. Für einen Lieferanten öffnen Sie seine **Kontakte** und wählen sein **Zahlungsprofil** unter den mit ihm vereinbarten Bedingungen.
6. Auf einem Angebot oder einer freien Rechnung zeigt **Zahlungsbedingungen** die **Bedingungen des Kunden**; wählen Sie ein anderes Profil, wenn nur dieses Dokument anders fällig ist. Eine Rechnung schlägt dann ihr Fälligkeitsdatum nach diesem Profil vor.

**Gut zu wissen**

- Eine Rechnung ist nach dem Profil ihres Mitglieds fällig, sonst nach dem Standardprofil, sonst nach den Tagen der Mahneinstellungen. Das Datum wird bei der Ausstellung festgelegt: Eine spätere Änderung des Profils verschiebt keine ausgestellte Rechnung.
- Auch der Druck folgt dem Profil: Rechnung, Entwurf oder Proforma, Abrechnung, Vereinbarung und Zahlungsschreiben eines Mitglieds drucken die Zahlungsklauseln des geltenden Profils (das des Mitglieds, sonst das Standardprofil), der Bericht des Unternehmens die des Standardprofils. Die Rechtsgrundlage von Verzugszinsen und Pauschale wird für das Land des Unternehmens zitiert. Eine Klausel, die das Unternehmen selbst in seinen Rechnungsangaben geschrieben hat, geht weiterhin vor.
- Eine Eingangsrechnung schlägt ihr Fälligkeitsdatum nach dem Profil ihres Lieferanten vor, sonst nach den Tagen des Lieferanten.
- Das Standardprofil wird nie stillgelegt: Machen Sie zuerst ein anderes zum Standard. Ein Profil wird nie gelöscht.
- Die Texte, die das Unternehmen schon als Zahlungsbedingungen druckte, bleiben in einem eingebauten Profil, **Die Bedingungen des Unternehmens**, das dort der Standard ist, wo die Mahneinstellungen ihre Tage angeben.
- Ein Angebot behält das Profil, mit dem es versandt wurde; eine Änderung beginnt damit, und die Rechnung aus dem angenommenen Angebot wird unter ihm ausgestellt. Die ausgestellte Rechnung druckt die Bedingungen dieses Profils, nicht die des Kunden, ebenso das Angebot selbst.

### Lieferantenkontakte und Bedingungen

**Zielgruppe:** Administrator:in · Inhaber

Ein Lieferant hat Kontakte mit je einer Rolle, einer davon ist sein bevorzugter Einkaufskontakt. Außerdem trägt er, was einmal vereinbart wurde: die Währung seiner Bestellungen, die Tage bis zur Fälligkeit seiner Rechnungen und die Tage bis zur Lieferung seiner Bestellungen.

[Interaktives Beispiel auf Englisch](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=de-order) · Willow Yoga bestellt zwölf Matten. Vergleichen Sie den Einkauf des Studios mit dem Verkauf des Lieferanten. Dieser benötigt keine Teilnehmerdaten.

**Schritte**

1. Öffnen Sie **Einkäufe**, dann **Lieferanten**, und tippen Sie bei einem Lieferanten auf **Kontakte**.
2. Tippen Sie auf **Neuer Kontakt**, geben Sie **Name**, **Rolle**, **E-Mail** und **Telefon** an und schalten Sie **Bevorzugter Einkaufskontakt** für die Person ein, an die eine neue Bestellung geht. Ein anderer bisher bevorzugter Kontakt ist es dann nicht mehr.
3. Geben Sie unter **Mit diesem Lieferanten vereinbarte Bedingungen** die **Währung seiner Bestellungen**, die **Tage bis zur Fälligkeit einer Rechnung nach ihrem Datum** und die **Tage, nach denen eine Bestellung nach dem Versand ihre Ware erwartet** an und speichern Sie.
4. Öffnen Sie **Einstellungen**, dann **Stammdaten**, dann **Kontaktrollen**, um Rollen hinzuzufügen, umzubenennen, zu ordnen oder stillzulegen.

**Gut zu wissen**

- Der bevorzugte Einkaufskontakt hat eine E-Mail-Adresse. Eine neue Bestellung an den Lieferanten beginnt mit dieser Adresse als Empfänger und mit der Lieferzeit als erwartetem Tag; was Sie darüber tippen, bleibt.
- Ein stillgelegter Kontakt ist nicht mehr bevorzugt und kann wieder aktiviert werden. Ein Kontakt wird nie gelöscht.
- Der alte Kontakttext eines Lieferanten kann mit **Aus dem alten Kontakttext einen Kontakt machen** sein erster Kontakt werden.
- Die Rollen sind Bestellungen, Rechnungen und Zahlungen, Lieferung, Buchhaltung und Sonstiges, bis Sie eine eigene Liste führen.
- Eine neue Rechnung des Lieferanten schlägt ihr Fälligkeitsdatum vor: das Rechnungsdatum (oder heute) plus die Tage bis zur Fälligkeit. Die Bestellung und ihre E-Mail nennen den bevorzugten Einkaufskontakt.
- Die Zuordnung eines Lieferantenartikels zu einem Artikel (**Lager → Artikel → Lieferantenartikel bearbeiten**) trägt auch, was ein Einkauf braucht, alles optional: eine **Einkaufsbeschreibung**, den **Preis ohne MwSt.** je Einheit, in der Sie einkaufen, die **Mindestbestellmenge** (ein Vielfaches des **Bestellvielfachen**) und die **Lieferzeit in Tagen**. Wählen Sie diesen Artikel in einer Bestellung beim Lieferanten, beginnt eine leere Zeile damit: Beschreibung, Einheit, die auf Mindestmenge und Vielfaches angehobene Menge, Preis und, aus der Lieferzeit, der erwartete Tag (der längste der Zeilen, sonst der des Lieferanten). Was Sie eingegeben haben, bleibt, und die Bestellung behält, womit sie begann: Eine spätere Änderung des Artikels schreibt sie nie um. Ein Preis in einer anderen Währung als der der Bestellung wird unter dem Feld gezeigt und nicht angewendet.

### Lieferantensalden

**Zielgruppe:** Administrator:in · Inhaber

**Lieferanten** steht im Menü, sobald **Einkäufe** oder **Vorräte aus Ausgaben** eingeschaltet ist. Öffnen Sie **Einkauf** und dann **Lieferanten**. Der offene Betrag je Lieferant ist vom Jahresbetrag der Einkaufsbelege getrennt; verschiedene Währungen werden getrennt angezeigt. Ein zurückgestellter Betrag gehört zum offenen Saldo, ist aber derzeit nicht zahlbar.

Wählen Sie **Lieferantenverbindlichkeiten anzeigen**, um dessen Rechnungen und Restbeträge zu sehen. Nutzen Sie **Mehr laden**, wenn angeboten. Ist der Saldo oder die Liste nicht verfügbar, versuchen Sie es erneut, statt null anzunehmen. Einkäufe muss aktiviert sein; Sie brauchen die Berechtigung, Finanzen einzusehen oder Einkäufe zu verwalten.

Ein Lieferant, der auch eines Ihrer Mitglieder oder einer Ihrer Rechnungskunden ist (eine Lehrkraft, die Ihnen Matten verkauft, ein Unternehmen, dem Sie Rechnungen stellen und das Ihre Lampen repariert), kann damit als dieselbe Person verknüpft werden: Wählen Sie im Lieferantendatensatz **Mit Mitglied oder Kunde verknüpfen** und dann das Mitglied oder den Kunden; wer den Namen des Lieferanten trägt, steht zuerst. Der Datensatz zeigt dann **Auch Mitglied** oder **Auch Rechnungskunde**, der Datensatz des Mitglieds oder Kunden **Auch Lieferant**. Die Verknüpfung bewegt kein Geld: Was Sie dem Lieferanten schulden und was die Person Ihnen schuldet, bleiben zwei getrennte Beträge. Verknüpfen und Trennen brauchen die Rechte für Einkauf und Rechnungskunden; hat jemand die Verknüpfung inzwischen geändert, erfahren Sie es und sehen sie so, wie sie jetzt ist.

Ein Lieferant oder eine Lehrkraft mit eigenem Unternehmen bei DesKilo kann auch mit diesem Unternehmen verknüpft werden, mit dessen Zustimmung. Der Datensatz oder das Blatt der Lehrkraft zeigt es dann unter **Verknüpftes Unternehmen**: siehe [Mit einem verknüpften Unternehmen arbeiten](help:user.money.customers.link).

Ist die Verknüpfung einer Lehrkraft mit ihrem Unternehmen bestätigt, können Sie diesem Unternehmen auch erlauben, die von der Lehrkraft bei Ihnen gehaltenen Kurse zu lesen, um Ihnen Rechnungen zu stellen: Schalten Sie an der Verknüpfung der Lehrkraft **Gehaltene Kurse und ihre Stunden mit …** ein. Gelesen wird Monat für Monat jeder gehaltene Kurs (beendet und nicht abgesagt) mit Tag, Zeiten und Leistung sowie die Stunden insgesamt; sonst nichts von Ihrem Unternehmen: kein Raum, keine Teilnehmenden, kein Preis. Schalten Sie es aus, um die Freigabe zurückzunehmen. Im Unternehmen der Lehrkraft erscheinen die Kurse in Ihrem Datensatz als Rechnungskunde unter **Für diesen Kunden gehaltene Kurse**, sobald dieser Kunde mit Ihrem Unternehmen verknüpft ist.

### Rechnungskunden

**Zielgruppe:** Administrator:in · Inhaber

Öffnen Sie **Verkauf & Zahlungseingang** und dann **Rechnungskunden**. Hier verwalten Sie die Personen und Unternehmen, denen Sie Rechnungen stellen, mit oder ohne Konto. Sie sind keine Mitglieder: Sie haben kein Konto, sehen nichts von Ihrem Betrieb und zählen nicht zu Ihren Mitgliedern.

Wählen Sie **Kunden hinzufügen** und geben Sie eine Firma oder einen Namen, die Anschrift, das Land (jedes Land, aus einer Liste in Ihrer Sprache gewählt; hat das Land eine Liste von Regionen, wird auch die Region daraus gewählt), die USt-IdNr. und eine E-Mail-Adresse für die Rechnung an. Ein neuer Kunde beginnt mit Ihrem eigenen Land, und nur der Name ist Pflicht: Was eine Rechnung darüber hinaus braucht, wird beim Erstellen der Rechnung gefragt. Ist **USt-IdNr.-Prüfung (VIES)** eingeschaltet, fragt **Mit der USt-IdNr. suchen** das Register der EU und trägt Namen und Anschrift ein, die es hat; Sie prüfen sie und können sie vor dem Speichern ändern. Eine selbst eingetippte Nummer wird nur auf ihre Form geprüft. **Abgerechnet als** (Unternehmen oder Privatperson) bestimmt die Pflichtangaben und die steuerliche Behandlung; nur wer Rechnungen ausstellen darf, kann es ändern. Wählen Sie einen Kunden, um seinen Datensatz zu öffnen, und dann **Bearbeiten**, um ihn zu ändern. Hat jemand anderes den Kunden seit dem Öffnen geändert, wird nichts gespeichert und Sie öffnen ihn erneut. Lässt sich die Liste nicht lesen, versuchen Sie es erneut, statt sie für leer zu halten. Eine Änderung schreibt nie eine bereits ausgestellte Rechnung um: Jede behält Namen und Anschrift, mit denen sie ausgestellt wurde.

Ein versehentlich angelegter Kunde wird nie gelöscht: Öffnen Sie ihn und wählen Sie **Archivieren**. Nach einer Rückfrage ist er als **Archiviert** markiert und wird für kein neues Angebot, keinen neuen Auftrag und keine neue Rechnung mehr angeboten; bereits erstellte Dokumente nennen ihn weiter, und **Zurückholen** bietet ihn wieder an. Ein Mitglied, das eine Rechnungsidentität gewählt hat, steht in derselben Liste, markiert als **Mitglied**; seine Rechnungsidentität wird beim Mitglied geändert, nicht hier archiviert. Wer die Kunden nur lesen darf, öffnet jeden und liest alle Felder.

**Kundengruppen.** Teilen Sie Ihre Kunden in eigene Gruppen ein: Öffnen Sie **Einstellungen**, dann **Stammdaten**, dann **Kundengruppen**, tippen Sie auf **Neue Gruppe** und geben Sie einen **Code** (höchstens 20 Zeichen, keiner doppelt) und einen **Namen** an. Sobald es eine Gruppe gibt, bietet das Formular eines Kunden **Kundengruppe** an, und die Liste hat je Gruppe einen Filter, der nur deren Kunden zeigt. Eine nicht mehr benötigte Gruppe wird archiviert: Sie bleibt bei den Kunden, die sie haben, und wird keinem weiteren gegeben, bis **Zurückholen** sie wieder anbietet. Gruppen anlegen und ändern darf, wer Rechnungskunden verwalten darf.

**Weitere Adressen.** Der Datensatz eines Kunden nennt unter **Weitere Adressen** die Orte, die Sie neben seiner Rechnungsanschrift führen, etwa ein Lager oder ein zweites Geschäft. Wählen Sie **Neue Adresse** und geben Sie den **Namen der Adresse**, den **Empfänger**, die Anschrift, das Land und bei Bedarf ein Telefon und eine Notiz an. Schalten Sie **Standard für Lieferungen** bei der Adresse ein, an die Waren gewöhnlich gehen: Ein Kunde hat höchstens einen Standard, und ein neuer ersetzt ihn. **Archivieren** behält eine Adresse im Datensatz, als **Archiviert** markiert; ein archivierter Standard lässt den Kunden ohne Standard, und **Zurückholen** bringt die Adresse zurück, ohne sie wieder zum Standard zu machen. Diese Adressen ändern nie eine Rechnung: Sie nennt die Rechnungsanschrift des Kunden. Anlegen und ändern darf sie, wer Rechnungskunden verwalten darf.

Ein Kunde kann auch einer Ihrer Lieferanten sein. Dürfen Sie Einkäufe und Rechnungskunden verwalten, fragt sein Datensatz **Ist dieser Kunde auch einer Ihrer Lieferanten?**: Wählen Sie **Mit Lieferant verknüpfen** und dann den Lieferanten; ein Lieferant mit dem Namen des Kunden steht zuerst. Der Datensatz zeigt dann **Auch Lieferant** und was Sie diesem Lieferanten schulden, eine Zeile je Währung; es wird nie von dem abgezogen, was der Kunde Ihnen schuldet. Wählen Sie die Zeile, um den Lieferanten zu öffnen, und gehen Sie zurück, um wieder beim Kunden zu sein. Nur wer Lieferanten öffnen darf, sieht etwas davon.

Ein Kunde, der selbst DesKilo nutzt, kann mit seinem Unternehmen verknüpft werden: siehe [Mit einem verknüpften Unternehmen arbeiten](help:user.money.customers.link).

### Kontozugang für einen Rechnungskunden

**Zielgruppe:** Administrator:in · Inhaber

Öffnen Sie **Verkauf & Zahlungseingang** und dann **Rechnungskunden**, öffnen Sie einen Kunden und wählen Sie **Verwalten** unter **Kontozugang**. Hier lassen Sie einen Kunden seine eigenen Rechnungen in seinem eigenen Konto lesen, ohne ihn zum Mitglied zu machen. Sie brauchen das Recht, Rechnungskunden zu verwalten.

Wählen Sie **Einladungscode erstellen**. Der Code wird einmal angezeigt, mit seinem letzten Tag: Geben Sie ihn dem Kunden sofort weiter, denn er kann nicht erneut gelesen werden. Der Kunde gibt ihn unter **Meine Finanzen** bei **Rechnungscode verwenden** ein, prüft, wer ihn einlädt, und nimmt an. Bis dahin wartet die Einladung nur. Ein Code gilt für ein Konto; ein Kunde kann von mehreren Konten gelesen werden, jedes einzeln eingeladen, und ein Konto kann mehrere Kunden lesen: Wer privat und für ein Unternehmen kauft, behält so zwei getrennte Schuldner.

Die Liste zeigt jede Einladung als eingeladen, liest, abgelaufen oder beendet. **Zugang beenden** stoppt das Lesen ab dann; nichts wird gelöscht, die Rechnungen und ihr Verlauf bleiben unverändert. Der Kunde ist nie ein Mitglied: Aus dem Zugang folgen keine Buchung, kein Verzeichnis, keine Community, keine Rolle und kein Tarif. Kann die Liste nicht gelesen werden, versuchen Sie es erneut, statt sie für leer zu halten; kommt eine Antwort nicht an, wählen Sie **Einladungscode erstellen** noch einmal: Dieselbe Anfrage ergibt dieselbe Einladung, nie eine zweite.

**Siehe auch:** [Rechnungskunden](help:user.money.customers.billing)

### Mit einem verknüpften Unternehmen arbeiten

**Zielgruppe:** Administrator:in · Inhaber

Wenn ein Kunde, ein Lieferant oder eine Lehrkraft von Ihnen ein Unternehmen ist, das ebenfalls DesKilo nutzt, können Sie beide verknüpfen. Eine Verknüpfung sagt, wer wer ist, und gibt keiner Seite ein Recht im Unternehmen der anderen: Was ein Kunde von Ihren Rechnungen liest, kommt weiterhin aus dem **Kontozugang**.

**Schritte**

1. Bitten Sie das andere Unternehmen um einen Verknüpfungscode. Dessen Administrator öffnet **Workspace**, dann **Verknüpfungscodes für Lieferanten**, wählt **Code erstellen** und kopiert ihn mit **Code kopieren**. Der Code wird nur dann gezeigt; er gilt einmal, zwei Wochen lang.
2. Bei einem Kunden oder Lieferanten, den Sie schon haben, wählen Sie **Verwalten** unter **Verknüpftes Unternehmen**, geben den Code ein und wählen **Unternehmen anfragen**. Bei einer Lehrkraft tun Sie dasselbe in ihrem Blatt.
3. Haben Sie den Kunden oder Lieferanten noch nicht, beginnen Sie einen neuen, geben den Code unter **Ist das Unternehmen bei DesKilo? Geben Sie seinen Code ein** ein und wählen **Verknüpfung anfragen**. Der Datensatz entsteht nur mit dem Namen; die übrigen Angaben folgen mit der Bestätigung.
4. Das andere Unternehmen erfährt es in seinem Posteingang. Sein Administrator öffnet **Workspace**, dann **Verknüpfte Unternehmen**, und wählt **Bestätigen** oder **Ablehnen**. Beim Bestätigen wird gefragt, ob Sie zu den eigenen Lieferanten oder Kunden hinzukommen: als neuer Datensatz, als ein vorhandener oder **Nicht hinzufügen**. Eine Antwort verknüpft dann beide Richtungen.
5. Sie erfahren die Antwort. Der Datensatz sagt danach, mit welchem Unternehmen er verknüpft ist und seit wann.

**Gut zu wissen**

- **Deren Angaben.** Steht im Datensatz etwas anderes, als das Unternehmen über sich angibt, erscheint **Die eigenen Angaben des Unternehmens weichen ab**, mit beiden Angaben nebeneinander. **Deren Angaben übernehmen** speichert sie in Ihrem Datensatz; von selbst ändert sich nichts. Eine ausgestellte Rechnung behält, was sie sagte. Bankdaten kommen nie über eine Verknüpfung: Nehmen Sie sie von der Rechnung. Ein neuer Datensatz, den Sie beim Bestätigen einer Verknüpfung anlegen, enthält die Angaben sofort, wenn der Administrator des anderen Unternehmens angefragt hat; sonst enthält er nur den Namen, bis dieser Administrator zustimmt.
- **Schreiben.** **Schreiben** im Datensatz schickt eine Nachricht an die Person, die der Verknüpfung zugestimmt hat. Auch das Menü einer Rechnung, eines Auftrags oder einer Lieferantenrechnung hat es; die Nachricht beginnt dann mit der Nummer des Dokuments.
- **Geschäfte mit diesem Kunden.** Der Datensatz eines Kunden zeigt **Schuldet** (noch offen, vor nicht zugeordneten Zahlungen), **Offene Aufträge** (Entwürfe und bestätigte) und **Neu**; damit beginnen Sie ein Angebot, einen Auftrag oder eine Rechnung für diesen Kunden.
- **Was Sie mieten.** Führt ein Unternehmen Sie als verknüpften Kunden, zeigt **Verknüpfte Unternehmen** unter **Was Sie bei verknüpften Unternehmen mieten** jeden Platz, die Zeit und was berechnet wurde. Dafür brauchen Sie das Recht, Einkäufe zu verwalten.
- Zum Anfragen brauchen Sie für einen Kunden das Recht, Rechnungskunden zu verwalten, für einen Lieferanten das für Einkäufe und für eine Lehrkraft das für Leistungen.
- Ein vertippter, benutzter, abgelaufener oder widerrufener Code wird mit denselben Worten abgelehnt. Eine erneute Anfrage nach einer verlorenen Antwort fragt nur einmal; nach einer Ablehnung nehmen Sie einen neuen Code.
- Jede Seite beendet die Verknüpfung mit **Verknüpfung beenden**. Deren Angaben, das Schreiben aus dem Datensatz und die Liste des Gemieteten enden dann. Ihre Datensätze und Dokumente bleiben.

**Siehe auch:** [Rechnungskunden](help:user.money.customers.billing) · [Kontozugang für einen Rechnungskunden](help:user.money.customers.access)

### Eine Kundenrechnung ohne Monat

**Zielgruppe:** Administrator:in · Inhaber

Sie haben heute eine Leistung für einen benannten Kunden erbracht (eine Beratung, eine Stunde, ein vereinbartes Ergebnis) und wollen sie jetzt abrechnen, ohne Buchung, Abonnement oder Monat dahinter. Sie brauchen das Recht, Rechnungen auszustellen, und die Funktion **Einzelrechnungen**.

[Interaktives Beispiel auf Englisch](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=de-invoice) · Sam stellt Willow Yoga eine Unterrichtsstunde in Rechnung. Vergleichen Sie Sams Ausgangsrechnung mit der Eingangsrechnung des Studios.

**Schritte**

1. Öffnen Sie **Rechnungen**, tippen Sie auf **Neu** und wählen Sie **Rechnung für Waren oder Leistungen**. Die andere Möglichkeit, **Monatsrechnung eines Mitglieds**, gilt für einen Monat mit Buchungen und Leistungen; kann Ihr Betrieb nur eine von beiden nutzen, öffnet sie sich sofort.
2. Wählen Sie den **Kunden**. Die Liste zeigt zuerst Ihre Rechnungskunden, dann die Mitglieder; ab acht Namen können Sie nach Name oder Ort suchen. **Neuer Kunde**, die letzte Zeile, legt einen an und kehrt mit ihm als Auswahl zurück. Name, Adresse und USt-IdNr. stehen danach unter dem Feld und noch einmal auf der geprüften Rechnung; **Ändern** öffnet den Datensatz, aus dem sie stammen. Setzen Sie dann Leistungsdatum und Fälligkeit.
3. Fügen Sie die Zeilen hinzu: eine Beschreibung, eine Menge, eine Einheit und einen Preis. Ein Artikel aus dem Katalog ist optional, eine Einzelleistung schreiben Sie in Worten. Ein Artikel bringt seinen Preis, **Der Preis enthält die Steuer** und seinen Satz mit. Unter dem Preis steht, woher er kommt: **Verhandelter Preis** mit diesem Kunden oder **Listenpreis**. Die Positionen sind dieselbe Tabelle wie in [einem Angebot](help:user.money.quotes): Die Eingabetaste im Einzelpreis der letzten Position beginnt die nächste.
4. Wählen Sie **Rechnung prüfen**. Die Vorschau zeigt Beträge und Steuer genau so, wie sie ausgestellt werden, oder was noch fehlt.
5. Wählen Sie **Rechnung ausstellen**, um zu bestätigen. Die Rechnung wird nummeriert, wie ausgestellt aufbewahrt und geöffnet.

**Gut zu wissen**

- Ein anderer Kunde oder ein anderes Leistungsdatum bringt den Preis, der dafür gilt. Ein eingetippter Preis bleibt, ebenso der Preis eines gespeicherten Entwurfs. Konnte ein Preis nicht gelesen werden, steht das unter dem Preis.
- Der MwSt.-Satz zeigt immer seine Zahl und woher er kommt: vom Artikel, von der Leistung oder als üblicher Satz des Betriebs. Ein Betrieb ohne MwSt. sieht keinen Satz, nur den geltenden Grund.
- Die Liste **Einheit** enthält die Einheiten Ihres Betriebs und dazu Stunde, Tag, Woche, Monat, Jahr und Pauschale. Eine neue Zeile beginnt mit Stück.
- Der mit einem Kunden vereinbarte Preis gilt auch auf einer Rechnung, auch wenn der Betrieb weder Angebote noch Aufträge nutzt. Kann der Preis nicht gelesen werden, bleibt ein von Ihnen eingegebener Preis stehen, und die Position sagt **Der hinterlegte Preis konnte nicht gelesen werden. Versuchen Sie es erneut.**; kein anderer Preis tritt an seine Stelle.
- Dasselbe Kundenfeld steht auf einem Angebot und auf einem Auftrag. Wer als **Kunde ohne Namen** aufgeführt ist, hat noch keinen Namen: Wählen Sie ihn, und sein Datensatz öffnet sich, damit Sie ihn eintragen können.
- Die Rechnung hat keinen Abrechnungsmonat: Eine zweite, eigene Rechnung desselben Kunden im selben Monat ist eine eigene Rechnung, und die Monatsrechnung, falls vorhanden, bleibt unberührt.
- Beträge und Steuer berechnet immer der Server, nie der Bildschirm; der Preis steht in der Währung des Betriebs.
- Ihr Entwurf bleibt beim Ändern der Fenstergröße oder nach einer abgelehnten Prüfung erhalten. Kommt die Antwort auf **Rechnung ausstellen** nicht an, stellt dieselbe Bestätigung nie eine zweite Rechnung aus: Suchen Sie sie erneut.
- Spätere Änderungen an Katalog oder Kunde ändern eine ausgestellte Rechnung nie.
- Zahlt der Kunde, öffnen Sie die Rechnung und tippen Sie auf **Zahlung erhalten**: siehe [Eine Rechnung verfolgen](help:user.invoicing.open).
- Eine Zeile aus dem Bestand beginnt in der Verkaufseinheit des Artikels: die Auswahl **Einheit** bietet die Einheiten, in die der Artikel umrechnet (seine Verkaufs-, Einkaufs- und Bestandseinheit und die mit einer Umrechnung darauf), dieselben, die die Rechnung annimmt. Eine Zeile ohne Artikel oder mit einem Artikel ohne Bestandsführung bietet die Einheiten des Betriebs. Dieselbe Auswahl und dieselbe Regel gelten für Verkäufe, Angebote, Einkäufe, Wareneingänge und Einsätze Für eine Einheit, in die der Artikel noch nicht umrechnet, hat ein Mitglied, das den Artikel bearbeiten darf, am Ende der Liste **Umrechnung hinzufügen…**: Einheit wählen, angeben, wie viele Einheiten des Artikels sie enthält (1 Karton = 12 Stück), und die Zeile übernimmt sie. Die Einheiten selbst werden auf der Seite Stammdaten angelegt..
- Fehlt die Adresse, die Antwort zur Umsatzsteuer oder eine Nummer Ihres Unternehmens, öffnet **Jetzt eintragen** das Blatt **Was Ihre Rechnungen angeben müssen**. Es fragt nur danach; tippen Sie auf **Speichern**, und Sie sind wieder in der Rechnung.

**Siehe auch:** [Rechnungskunden](help:user.money.customers.billing) · [Rechnungen ohne Monat bezahlen](help:user.money.finances.standalone)

### Waren auf einer Rechnung

**Zielgruppe:** Administrator:in · Inhaber

Eine Zeile mit **Aus dem Bestand verkauft** auf einer Rechnung ohne Monat (oder auf einem angenommenen Angebot, das Sie in Rechnung stellen) verkauft einen Artikel, den Sie auf Lager führen. Der Bestand folgt der Rechnung.

**Gut zu wissen**

- Das Ausstellen nimmt die Waren heraus. Wenn Sie **Rechnung ausstellen** wählen, gehen die Waren von dem Ort ab, der unter **Lagereinstellungen** → **Lagerregeln** → **Ort, von dem auf Rechnung verkaufte Waren abgehen** steht, im selben Schritt, in dem die Rechnung ihre Nummer erhält. Ein Artikel mit Losen geht aus dem Los ab, das die Zeile nennt, sonst zuerst aus dem mit dem frühesten Ablaufdatum; ein Artikel, der Stück für Stück geführt wird, geht mit den Stücken ab, die die Zeile nennt.
- Ein Fehlbestand wird vor dem Ausstellen gemeldet. **Rechnung prüfen** nennt die Zeile, deren Waren nicht vorrätig sind. Das Ausstellen wird abgelehnt, und nichts wird nummeriert, es sei denn, das Unternehmen erlaubt **Bestand darf unter null fallen**. Auch dann fällt ein Artikel mit Losen oder Stück für Stück nie unter null.
- Die Rechnung als fehlerhaft markieren bringt die Waren zurück. **Als fehlerhaft markieren** bringt sie an den Ort zurück, von dem sie abgingen, mit ihrem Los und ihren Stücken, erfasst als Kundenrückgabe dieser Rechnung. Waren, die der Kunde schon über den Bestand zurückgegeben hat, kommen nicht ein zweites Mal zurück.
- Eine Monatsrechnung trägt keine Lagerartikel, und ihr Bestand bleibt unberührt.

**Siehe auch:** [Eine Kundenrechnung ohne Monat](help:user.money.invoices.standalone) · [Eine Zeile aus Ihren Leistungen wählen](help:user.money.lines.service)

### Gutschriften

**Zielgruppe:** Administrator:in · Inhaber

Eine Gutschrift korrigiert eine zu Recht ausgestellte Rechnung ohne Monat: Der Kunde gibt zwei von drei Artikeln zurück, oder eine Leistung fiel kleiner aus. Sie ist ein eigenes nummeriertes Dokument, das die Rechnung und die gutgeschriebenen Positionen und Mengen nennt, zu den berechneten Preisen und der berechneten Umsatzsteuer. Sie brauchen das Recht, Rechnungen auszustellen, und die Funktion **Gutschriften zu Rechnungen**.

**Schritte**

1. Öffnen Sie die Rechnung und wählen Sie **Mehr** → **Korrekturen** → **Gutschrift ausstellen**.
2. Geben Sie Position für Position an, wie viel gutgeschrieben wird. Jede Position nennt, wie viel noch gutgeschrieben werden kann; **Alles Verbleibende gutschreiben** füllt alle aus.
3. Wählen Sie den **Grund**: **Beschädigt**, **Falscher Artikel**, **Preis nachträglich vereinbart** oder **Anderer Grund**, um ihn in eigenen Worten zu schreiben.
4. Enthält die Rechnung Waren, wählen Sie unter **Wohin geht die Ware?**: **Zurück an ihren Lagerort**, **Anderer Lagerort** oder **Der Kunde behält sie**.
5. Tippen Sie auf **Beträge prüfen** und lesen Sie **Netto**, **MwSt.** und **Gesamt**. Darunter steht **Danach noch zu zahlen** oder **Zurückzuzahlen**. **Angaben ändern** führt zurück, und Ihre Eingaben bleiben erhalten.
6. Wählen Sie **Gutschrift ausstellen**. Sie erhält ihre Nummer aus der Gutschriftenserie und erscheint in der Rechnungsliste.

**Gut zu wissen**

- Gutschrift oder als fehlerhaft markieren. **Als fehlerhaft markieren** sagt, dass die Rechnung nie hätte ausgestellt werden dürfen, und eine Ersatzrechnung folgt. Eine Gutschrift lässt die Rechnung, wie sie war, und korrigiert sie ganz oder teilweise. Sobald eine Rechnung eine Gutschrift hat, korrigieren ihre Gutschriften sie: Sie kann nicht mehr zusätzlich als fehlerhaft markiert werden, und **Diese Rechnung stornieren, irrtümlich ausgestellt** wird nicht mehr angeboten.
- Nie mehr als berechnet. Eine Position kann in mehreren Gutschriften gutgeschrieben werden, aber nie über ihre berechnete Menge hinaus; die Gutschrift, die den Rest einer Position nimmt, nimmt genau den Rest ihres Betrags.
- Sie senkt die Rechnung einmal. Was die Gutschrift abzieht, wird nicht mehr verlangt: nicht auf der Rechnung, nicht in einer Mahnung, nicht beim Zuordnen einer Zahlung. Eine durch beides beglichene Rechnung lautet zum Beispiel **Ausgeglichen: 3.559,20 € bezahlt, 177,60 € gutgeschrieben**, ihre Gutschrift **Von der Rechnung abgezogen**.
- Zurückgezahlt wird nur, was der Kunde zu viel bezahlt hat. **Erstattungen auszahlen** unter **Zu tun** nennt eine Gutschrift nur, solange auf sie etwas zurückzuzahlen ist, und beim Kunden steht dann **Sie schulden** mit dem Betrag.
- Wo Sie sie finden. Der Filter **Gutschriften** über der Rechnungsliste zeigt alle, jede benannt und mit einem Betrag unter null; sie senken die Zahl **Berechnet** ihres Monats. Unter **Was geschah** nennt die Rechnung ihre Gutschriften und die Gutschrift ihre Rechnung: Tippen Sie darauf, um sie zu öffnen. Darunter stehen der Grund, wenn einer erfasst wurde, und was wann zurückgezahlt wurde.
- Die Ware geht dorthin, wo Sie es wählen. Bei beschädigter Ware ist **Der Kunde behält sie** vorgeschlagen, sonst **Zurück an ihren Lagerort**. Ware, die zurückkommt, wird als Kundenrücknahme der Gutschrift verbucht, nie mehr, als noch beim Kunden ist: Bereits über das Lager zurückgegebene Waren zählen.
- Was gedruckt wird. Der Kunde liest die korrigierte Rechnung, die gutgeschriebenen Positionen mit ihrer Umsatzsteuer und den Grund.
- Gutschriften sind ausgeschaltet. **Mehr** zeigt dann **Gutschrift ausstellen (ausgeschaltet)**. Tippen Sie darauf und wählen Sie **Einschalten und fortfahren**. Dafür brauchen Sie das Recht **Workspace-Einstellungen bearbeiten**; ohne dieses Recht lesen Sie, wer es kann.
- Eine Abschreibung nimmt den Betrag, der nach den Gutschriften noch offen ist.
- Die E-Rechnung nennt die Rechnung. Die E-Rechnung einer Gutschrift (UBL oder das CII im Factur-X) nennt Nummer und Datum der Rechnung, die sie gutschreibt. Kann diese Rechnung nicht gelesen werden, wird die E-Rechnung nicht erstellt, und Sie erfahren es.
- Kommt die Antwort auf **Gutschrift ausstellen** nicht an, suchen Sie die Gutschrift zuerst. Bis die Antwort bekannt ist, bleiben die Angaben wie gesendet, und erneutes Senden schreibt nie doppelt gut.

**Siehe auch:** [Eine Gutschrift zurückzahlen](help:user.money.invoices.pay-back) · [Eine Kundenrechnung ohne Monat](help:user.money.invoices.standalone) · [Waren auf einer Rechnung](help:user.money.invoices.goods)

### Eine Gutschrift zurückzahlen

**Zielgruppe:** Administrator:in · Inhaber

Das Unternehmen schuldet einem Kunden Geld aus einer Gutschrift. Sie erfassen, wie viel an welchem Tag und auf welche Art zurückgezahlt wird, auf einmal oder in Teilen.

**Schritte**

1. Öffnen Sie die Gutschrift und tippen Sie auf **Zurückzahlen**. Sie finden sie auch unter **Zu tun** in **Erstattungen auszahlen**.
2. Prüfen Sie den **Betrag**. Vorgeschlagen ist alles, was offen ist; geben Sie weniger ein, um einen Teil zurückzuzahlen.
3. Wählen Sie den **Tag**: vom Tag der Gutschrift bis heute.
4. Wählen Sie die **Art der Rückzahlung**: **Bar**, **Überweisung**, **Karte** oder **Sonstiges**. Soll kein Geld hinausgehen, [behalten Sie den Betrag als Guthaben](help:user.money.invoices.keep-credit).
5. Lesen Sie die Zeile unten: Sie sagt, was danach noch zurückzuzahlen ist. Tippen Sie auf **Zurückzahlen**.

**Gut zu wissen**

- Der Rest bleibt offen. Die Gutschrift bleibt in **Erstattungen auszahlen**, bis alles zurückgezahlt ist. Ihre Seite nennt jeden Teil mit Betrag, Tag und Art.
- DesKilo erfasst die Rückzahlung, überweist aber kein Geld. Führen Sie die Überweisung bei Ihrer Bank aus.
- Vielleicht muss eine zweite Person zustimmen, wie für **Erstattung** in den [Validierungsregeln](help:user.validation.overview) festgelegt. Die Rückzahlung zählt, sobald sie freigegeben ist; bis dahin kann für diese Gutschrift keine weitere erfasst werden.
- Die Grenze **Nur über diesem Betrag** zählt alle Teile einer Gutschrift zusammen. Auch ein kleiner Teil braucht daher die Freigabe, sobald die Teile zusammen die Grenze erreichen.

**Siehe auch:** [Gutschriften](help:user.money.invoices.credit-note) · [Den Betrag als Guthaben behalten](help:user.money.invoices.keep-credit)

### Den Betrag als Guthaben behalten

**Zielgruppe:** Administrator:in · Inhaber

Der Kunde kauft wieder ein und ist einverstanden, den Betrag einer Gutschrift für die nächste Rechnung zu verwenden.

**Schritte**

1. Öffnen Sie die Gutschrift und tippen Sie auf **Zurückzahlen**.
2. Geben Sie den **Betrag** ein: alles oder einen Teil.
3. Wählen Sie unter **Art der Rückzahlung** **Als Guthaben für die nächste Rechnung behalten** und tippen Sie auf **Als Guthaben behalten**.
4. Ist die nächste Rechnung ausgestellt, öffnen Sie sie, wählen Sie **Mehr** → **Eine Zahlung zuordnen** und dann das Guthaben.

**Gut zu wissen**

- Es geht kein Geld hinaus. Der Betrag zählt weder als ausgezahlt noch, wenn er die nächste Rechnung bezahlt, als eingegangen.
- Sie wählen die Rechnung. Das Guthaben wird nicht von selbst von einer Rechnung abgezogen.
- Für die zweite Person gelten dieselben Regeln wie bei einer Rückzahlung.

**Siehe auch:** [Eine Gutschrift zurückzahlen](help:user.money.invoices.pay-back) · [Eine erhaltene Zahlung zuordnen](help:user.invoicing.payments)

### Angebote

**Zielgruppe:** Administrator:in · Inhaber

Öffnen Sie **Verkauf & Zahlungseingang** und dann **Angebote**. Hier machen Sie einem Rechnungskunden ein Angebot, bevor Sie ihm eine Rechnung stellen.

Wählen Sie **Neues Angebot**, den Kunden, die Daten und fügen Sie die Positionen hinzu. **Entwurf speichern** behält ihn; **Senden** friert diese Revision ein, nimmt die nächste Referenz der Angebotsreihe und berechnet die Beträge aus Ihren eigenen Steuereinstellungen. Ein Entwurf zeigt keine Beträge: Sie entstehen erst beim Senden. Ein gesendetes Angebot ändert sich nie: **Ändern** erzeugt eine weitere Revision, **Angebot stornieren** zieht es zurück. Ein Angebot nach seinem Datum gilt als abgelaufen. Ein Angebot berechnet, bucht und bezahlt nichts; die Rechnung zu einem angenommenen kommt danach.

**Die Positionen sind eine Tabelle.** Am Computer oder Tablet ist jede Position eine Zeile: **Beschreibung**, **Menge**, **Einheit**, **Einzelpreis**, **Steuersatz** und **Gesamt**; **Gewünscht bis** ist nur dann eine Spalte, wenn die Positionen eigene Tage haben. Auf dem Telefon ist jede Position eine Karte. Eine Position, die Sie noch nicht begonnen haben, bietet Artikel und Leistung sofort an. Was eine Position sonst haben kann (Artikel, Leistung und Variante, wohin die Ware geht, **Der Preis enthält die Steuer**, für wie viele Einheiten der Preis gilt, woher der Preis kommt), öffnet die Schaltfläche **Mehr zu dieser Position** darunter; eine Markierung an der Schaltfläche zeigt, dass dort etwas angegeben ist, und eine Position, der davon etwas fehlt, öffnet sich von selbst. Unter einem Einzelpreis, der die Steuer enthält, steht **inkl. MwSt.** Die Tabulatortaste geht in Leserichtung durch die Zeile, und die Eingabetaste im Einzelpreis der letzten Position oder in ihrer Nummer beginnt die nächste. Ein Auftrag und eine Rechnung ohne Monat werden genauso geschrieben.

**Ein Entwurf darf unfertig warten.** **Entwurf speichern** behält auch ein Angebot, in dessen Positionen noch ein Text, ein Artikel, eine Variante, eine Menge, ein Preis oder eine Einheit fehlt. Nichts wird für Sie eingesetzt: Ein Preis, den Sie weglassen, bleibt leer, er ist nicht 0, und ein Artikel, dessen Varianten eigene Preise haben, hat keinen Preis, bis Sie die Variante wählen. Anstelle der Summe steht dann **Summe, sobald jede Position einen Preis hat**. Die Seite nennt die erste Position, in der etwas fehlt, und sagt, was dort zu tun ist; **Zum Feld** führt Sie hin. **Senden** sendet nichts, solange etwas fehlt, weder im Editor noch auf der eigenen Seite des Angebots; dort öffnet **Zum Feld** den Editor an diesem Feld.

Möchte der Kunde die Ware bis zu einem bestimmten Tag, setzen Sie **Gewünscht bis**. Dieser Tag gilt dann für jede Position: Jede zeigt ihn gesperrt an, bis Sie ihn leeren und den Positionen eigene Tage geben. Er darf nicht vor dem Datum des Angebots liegen. Ein Auftrag aus dem Angebot übernimmt den Tag, sofern er nicht schon vorbei ist.

**Woher der Preis einer Position kommt.** Eine Position, die einen Artikel oder eine Leistung Ihres Katalogs verkauft, nimmt den hinterlegten Preis für den Kunden und das Datum des Dokuments und sagt unter der Position, woher er kommt. Ein mit diesem Kunden für den Artikel vereinbarter Preis geht vor (**Verhandelter Preis**). Sonst gilt der niedrigere Preis aus der heutigen Aktion (**Aktionspreis**), oder ohne Aktion dem **Listenpreis**, und dem Listenpreis abzüglich des mit dem Kunden vereinbarten Prozentsatzes (**Verhandelter Rabatt**). Der Listenpreis und gegebenenfalls der Prozentsatz stehen daneben. Tippen Sie auf die Herkunft des Preises, um den verwendeten Preis, den ersetzten Listenpreis und den ersten Tag der Vereinbarung mit dem Kunden zu sehen. Geben Sie einen anderen Preis ein, steht dort **Preis von Hand eingegeben**: Er bleibt, auch wenn Sie die Menge ändern, bis Sie **Hinterlegten Preis übernehmen** wählen. Sind **Preisverhandlungen** oder **Aktionen** ausgeschaltet, zählt dieser Teil nicht. Hat sich ein hinterlegter Preis seit dem Speichern des Entwurfs geändert, wird das Senden des Angebots mit beiden Preisen abgelehnt: Öffnen und speichern Sie den Entwurf, um die neuen zu übernehmen, prüfen Sie sie und senden Sie ihn dann.

Hat der Kunde geantwortet, wählen Sie bei einem gesendeten Angebot **Antwort festhalten**: Sie halten seine Antwort als Aussteller fest (angenommen oder abgelehnt, das Datum, wie sie Sie erreicht hat); es ist Ihr Vermerk, nicht seine Unterschrift, und ein Angebot nach seinem Datum kann nicht mehr angenommen werden. Bei einem angenommenen Angebot wählen Sie **Dieses Angebot berechnen**, legen die Daten fest und **Rechnung prüfen**: Die Rechnung wird aus der angenommenen Revision vorab berechnet und mit dem Angenommenen verglichen. Weicht sie ab (Datum, Kundendaten oder Steuerangaben haben sich geändert), bestätigen Sie, dass Sie sie geprüft haben; was noch nicht ausgestellt werden kann, wird genannt. Dann **Rechnung ausstellen**: Ein Angebot ergibt eine Rechnung, was danach auch mit ihr geschieht.

Wie lange ein neues Angebot gültig bleibt, wenn Sie kein Enddatum angeben, und die längste Gültigkeit, die Sie zulassen, sind Ihre eigenen Einstellungen: **Ein neues Angebot gilt für** (zunächst 30 Tage) und **Ein Angebot gilt höchstens** (zunächst 365 Tage), in den Einstellungen des Arbeitsbereichs. Eine längere Gültigkeit wird beim Speichern des Angebots abgelehnt.

**Positionsnummern.** Jede Position eines Angebots oder Kundenauftrags hat eine Nummer mit höchstens vier Ziffern, und die Positionen stehen in der Reihenfolge ihrer Nummern. Ein neues Dokument nummeriert seine Positionen 0010, 0020, 0030; eine am Ende hinzugefügte Position erhält die letzte Nummer plus 10. Die Pfeile neben der Nummer einer Position verschieben sie nach oben oder unten: Sie erhält eine Nummer zwischen ihren neuen Nachbarn (ganz oben die Hälfte der ersten) und die anderen Positionen behalten ihre. Nur wenn dort keine Nummer frei ist, rücken die folgenden Positionen um eins auf, bis zur nächsten Lücke, und ein Hinweis nennt die geänderten Positionen. Sie können eine Nummer selbst eingeben, so geschrieben, wie Sie sie wollen (007 bleibt 007): nur Ziffern, von 1 bis 9999, und keine, die eine andere Position schon hat (007 und 0007 sind dieselbe Nummer). **Positionen neu nummerieren** setzt jede Position auf 0010, 0020, … zurück. Ein aus einem Angebot erstellter Auftrag behält die Nummern des Angebots, und das gedruckte Angebot und die Auftragsbestätigung zeigen sie. Der Abstand von 10 ist Ihre Einstellung **Positionen von Angeboten und Aufträgen zählen in Schritten von** in den Arbeitsbereichseinstellungen.

Bei einem gesendeten Angebot öffnet **PDF teilen** das Angebot als Dokument: ein Angebot mit eigener Referenz und Gültigkeit, dem Kunden, den Positionen und dem, was sie ergeben, so wie beim Senden festgeschrieben (netto, Umsatzsteuer je Satz und Gesamtbetrag). Es ist nie eine Rechnung und trägt keine Rechnungsnummer. Sie können es ansehen, speichern oder teilen.

### Kundenaufträge

**Zielgruppe:** Administrator:in · Inhaber

Öffnen Sie **Verkauf & Zahlungseingang** und dann **Kundenaufträge**. Hier halten Sie fest, was ein Rechnungskunde bestellt hat (per Telefon, per E-Mail oder an der Theke), bevor Sie liefern und in Rechnung stellen. Die Funktion ist aus, bis Sie sie unter **Funktionen** einschalten; sie braucht die Rechnungskunden.

Wählen Sie **Neuer Auftrag**, den Kunden, **Bestellt am** und, wenn der Kunde einen Tag genannt hat, **Gewünscht bis**, die **Referenz des Kunden**, falls er eine angegeben hat, und die Positionen. **Entwurf speichern** behält ihn; **Auftrag bestätigen** friert diese Revision ein, nimmt die nächste Nummer der Auftragsreihe (zu Beginn ORD- und das Jahr) und berechnet die Beträge nach Ihren eigenen Steuereinstellungen. Ein Entwurf zeigt keine Beträge: Sie entstehen erst mit der Bestätigung. Die Preise seiner Positionen funktionieren wie bei [einem Angebot](help:user.money.quotes), nach dem Kunden des Auftrags und **Bestellt am**, und werden beim Bestätigen ebenso geprüft; eine Position aus einem angenommenen Angebot behält den angebotenen Preis.

**Zuerst Art und Projekt.** Die **Auftragsart** steht neben dem Kunden, das **Projekt** darunter. Läuft für den gewählten Kunden genau ein Projekt, schlägt ein neuer Auftrag es vor: Er wird zum **Projektauftrag**, und das Feld sagt, dass es das einzige laufende Projekt dieses Kunden ist. Mit **Nicht für ein Projekt** lehnen Sie es ab; das bleibt so, auch wenn Sie den Kunden wechseln. Solange Sie nicht gewählt haben, bringt ein anderer Kunde seinen eigenen Vorschlag mit oder keinen. Bei mehreren laufenden Projekten wird nichts vorgeschlagen. Ein Entwurf, den Sie wieder öffnen, behält, was Sie gespeichert haben. Können die Projekte nicht gelesen werden, sagt das Feld es, und nichts wird vorgeschlagen: **Erneut versuchen** liest sie noch einmal. Die Währung, die **Zahlungsart**, der Rabatt, die Lieferung und der **Ansprechpartner** stehen unter den Positionen als **Mehr zu diesem Auftrag**.

Ein Auftrag darf unfertig warten wie ein Angebot: **Entwurf speichern** behält ihn, die Seite nennt, was fehlt, **Zum Feld** führt hin, und **Auftrag bestätigen** bestätigt nichts, bis jede Position vollständig ist.

Ein bestätigter Auftrag ändert sich nie. Unter **Korrekturen** öffnet **Ändern** eine weitere Revision zum Bearbeiten und Bestätigen, **Entwurf verwerfen** gibt eine Revision auf, die Sie nicht mehr wollen (ein nie bestätigter Auftrag verschwindet mit ihr), und **Auftrag stornieren** zieht einen bestätigten Auftrag zurück, mit dem Grund, den Sie angeben. Ein bestätigter Auftrag wird nie gelöscht. Jede Position behält den Preis, zu dem sie bestätigt wurde, auch wenn Sie Menge, Tag oder Text ändern. Nur eine neue Position oder eine, deren Artikel, Variante oder Einheit Sie ändern, nimmt den hinterlegten Preis des Tages. Soll eine unveränderte Position den Preis des Tages erhalten, wählen Sie unter ihrem Preis **Hinterlegten Preis übernehmen**.

**Wo er steht.** Ein noch nicht bestätigter Auftrag zeigt **Offen**, ein zurückgezogener **Storniert**. Ein bestätigter Auftrag sagt in der ersten Zeile seiner Seite und in der Liste, was geliefert und was noch zu zahlen ist, zum Beispiel **12 von 20 geliefert · nicht berechnet** oder **Geliefert · INV-0098, 288,00 € zu zahlen**, und **Erledigt**, sobald alles geliefert und bezahlt ist. Ein Auftrag nur mit Dienstleistungen sagt nichts von einer Lieferung, und Waren in verschiedenen Einheiten werden als Positionen gezählt. Ein Auftrag, dessen Änderung noch nicht bestätigt ist, zeigt in der Liste **Revision 2 im Entwurf** und auf seiner Seite **Bestätigt · Änderung offen**: seine bestätigte Revision gilt, bis die Änderung bestätigt oder verworfen ist. Die Filter über der Liste wählen nach Stand und sagen, wie viele Aufträge jeder umfasst. Im Auftrag sagt **Verlauf**, wer ihn angelegt, jede Änderung begonnen, jede Revision bestätigt, geliefert, in Rechnung gestellt oder storniert hat, und wann, das Neueste zuerst; **Frühere anzeigen** ergänzt die Ereignisse davor. Eine Lieferung und die Rechnung, die dort stehen, sind Links: die Lieferung führt zu ihrer Zeile auf derselben Seite, die Rechnung zu ihrer eigenen Seite.

**Vom angenommenen Angebot zur bezahlten Rechnung.** Die Seite eines Angebots und eines Auftrags bietet den nächsten Schritt als gefüllte Schaltfläche an und daneben einen weiteren Schritt, den Sie gehen können. Ein gesendetes Angebot bietet **Antwort festhalten** an. Ein angenommenes Angebot mit Waren bietet **Auftrag anlegen** an, solange Aufträge eingeschaltet sind, und daneben **Dieses Angebot berechnen**; eines nur mit Dienstleistungen bietet zuerst **Dieses Angebot berechnen** an. Ein bestätigter Auftrag, von dem noch Waren zu liefern sind, bietet zum Beispiel **Liefern · noch 12 von 20** an und daneben **Diesen Auftrag berechnen**; ist nichts mehr zu liefern oder enthält er nur Dienstleistungen, bietet er **Diesen Auftrag berechnen** an. Ein berechneter und gelieferter Auftrag bietet **Rechnung öffnen** an. Wer keine Rechnungen ausstellen darf, findet für diese Schritte keine Schaltfläche: die Seite nennt den nächsten Schritt und sagt, wer ihn gehen kann.

**Wenn Ware fehlt.** Verlangt ein Auftrag mehr, als Sie haben, zeigt seine Seite unter den Zeilen die Karte **Fehlt noch**, auch bei einem Entwurf: Sie sehen es, bevor Sie bestätigen. Für jede Zeile, der etwas fehlt, sagt sie, was noch zu liefern ist und wie viel davon im Lager liegt oder unterwegs ist, zum Beispiel **8 von 12 fehlen noch: 4 im Lager**. Was anderen Aufträgen zugesagt ist, wird zuerst abgezogen. Wer einkaufen darf, sieht außerdem zu jedem am Artikel hinterlegten Lieferanten, wie viel zu kaufen ist, was es kostet und an welchem Tag es käme, verglichen mit dem gewünschten Tag; bei den weiteren steht, was sie mehr oder weniger kosten als der erste und wie viele Tage früher oder später sie liefern. Wählen Sie je Zeile einen und drücken Sie **Bestellentwurf erstellen**: Für jeden gewählten Lieferanten entsteht ein Entwurf, nichts wird bestellt oder gesendet, und die Karte sagt danach, was schon in einem Bestellentwurf steht. Wer nicht einkaufen darf, liest nur die Mengen, keinen Lieferanten und keinen Preis. Nichts wird reserviert, und der Auftrag lässt sich trotzdem bestätigen. Die Karte sieht, wer den Bestand sehen oder einkaufen darf, solange **Lager: Artikel, Orte, Lieferungen, Bewegungen** eingeschaltet ist; für den Entwurf braucht es auch **Bei Lieferanten bestellen** und **Meldebestände**.

**Was ein Angebot oder ein Auftrag einbringen würde.** Wer Kosten sehen darf, findet auf der Seite eines Angebots und eines Auftrags mit Ware die geschlossene Zeile **Geschätzter Deckungsbeitrag**. Geschlossen zeigt sie keine Zahl, und sie ist bei jedem Öffnen der Seite wieder geschlossen, weil ein Kunde neben Ihnen stehen kann. Geöffnet sagt sie zum Beispiel **252,00 €, 46,7 % vom Nettoverkauf** und darunter den Nettoverkauf, was aus Ihrem Lager kommt und zu welchen Kosten, was schon geliefert ist und was beim bevorzugten Lieferanten noch einzukaufen ist. Fracht, Arbeit und Steuer sind nicht enthalten. Fehlen Kosten, steht dort **Nicht vollständig** mit dem Namen der Ware; dann gibt es weder eine Summe noch einen Prozentsatz. Erfassen Sie die Kosten beim Wareneingang oder einen Preis am Artikel des Lieferanten, und die Zeile ist vollständig. Sie wird nie gedruckt oder gesendet, und wer keine Kosten sehen darf, findet sie nicht.

**Liefern, dann berechnen.** Das Formular der Lieferung beginnt mit dem Tag und dem Ort, von dem die Waren abgehen, zum Beispiel **Heute · ab MAIN**: eine Lieferung geschieht heute, ab dem Ort, von dem Ihr Betrieb verkauft (eine Einstellung des Betriebs). Sobald alles geliefert ist, stehen die Waren unter **Geliefert** statt unter **Zu liefern**. Sie dürfen auch zuerst berechnen: **Rechnung prüfen** sagt dann unter der vereinbarten Summe, was noch nicht abgegangen ist, zum Beispiel **126 von 126 noch zu liefern**. Das hält Sie nicht auf.

**Alles mit einem Druck.** Liegen alle Waren eines angenommenen Angebots oder eines bestätigten Auftrags an dem Ort, von dem Sie verkaufen, heißt die gefüllte Schaltfläche **Alles liefern und berechnen**, die einzelnen Schritte stehen daneben oder unter **Mehr**. Ihr Blatt sagt, was entsteht, zum Beispiel **Auftrag, Lieferung von 3 Positionen heute ab MAIN, Rechnung 3.736,80 € inkl. USt.**; drücken Sie dort die Schaltfläche, oder wählen Sie **Etwas ist anders**, um zu den einzelnen Schritten zurückzukehren. Auftrag, Lieferung und Rechnung behalten je ihre eigene Nummer und ihren Platz im Verlauf, und das Senden der Rechnung bleibt ein eigener Schritt. Geht ein Schritt nicht durch, bleiben die davor bestehen: Das Blatt sagt, was fehlt und warum, und seine Schaltfläche macht den Rest, nie etwas doppelt. Ergäbe die Rechnung einen anderen Betrag als gesagt, wird nichts berechnet, und ihre Prüfung öffnet sich. Die Schaltfläche fehlt, wenn zu wenig auf Lager ist, wenn Ware für einen späteren Tag gewünscht ist oder an mehrere Adressen geht, wenn der Auftrag eine Anzahlung hat, bei einem Rückgabeauftrag, wenn eine Warenposition keinen Artikel nennt oder in einer anderen Einheit steht, als Ihr Lager zählt, und wenn Sie den Bestand nicht sehen dürfen.

**Gesendetes oder Bestätigtes ändern.** Unter **Mehr** öffnet **Ändern** den Editor mit der nächsten Revision, einer Kopie der letzten. Bis diese Revision hinausgeht, sagt die Seite, dass sie ein Entwurf ist und welche Revision der Kunde hat oder gilt, und behält deren Summe, zum Beispiel **Revision 1: 240,00 € inkl. MwSt.** (ohne die letzten Worte, wenn keine MwSt. darin ist). Die gefüllte Schaltfläche heißt **Weiter bearbeiten**; daneben stehen **Revision 2 senden** bei einem Angebot und **Revision 2 bestätigen** bei einem Auftrag. Die Liste zeigt **Revision 2 im Entwurf**.

**Welche Art er ist.** Ein Auftrag ist ein **Kundenauftrag**, ein **Rücksendeauftrag**, ein **Projektauftrag** oder ein **Thekenauftrag**; wählen Sie die Art unter **Auftragsart** im Editor. Ein Auftrag aus einem Angebot und jeder Auftrag aus der Zeit vor den Arten ist ein Kundenauftrag. Die Art kann sich ändern, bis der Auftrag zum ersten Mal bestätigt ist; danach steht sie fest, auch wenn Sie den Auftrag ändern. Ein **Rücksendeauftrag** nennt unter **Zurückgegebener Auftrag** einen bestätigten oder berechneten Auftrag desselben Kunden und nimmt nur Positionen dieses Auftrags zurück, nicht mehr als geliefert und noch nicht von einem anderen Rücksendeauftrag zurückgenommen wurde; ein stornierter Rücksendeauftrag gibt frei, was er hielt. Vorerst ist ein Rücksendeauftrag ein Beleg: Sie bestätigen, drucken und stornieren ihn, aber auf ihn wird keine Ware geliefert und er wird nicht berechnet. Ein **Projektauftrag** nennt eines Ihrer Projekte und wird nur angeboten, solange das Projektbuch verfügbar ist (Einzelrechnungen eingeschaltet). Ein **Thekenauftrag** wird an der Theke für später aufgenommen. Alle Arten teilen die Auftragsnummern. Die Liste filtert mit der Auswahl darüber nach Art, und der Auftrag wie sein gedruckter Titel nennen die Art („Rücksendeauftrag“ und seine Nummer).

**Seine Währung.** Ein Auftrag ist in der Währung Ihres Unternehmens: Alle seine Preise sind in dieser Währung, die unter **Währung** im Editor und am Auftrag steht. Ist der Auftrag bestätigt, steht seine Währung fest, auch wenn Sie ihn ändern. Eine Position hat keine eigene Währung. Die Liste zeigt den Betrag jedes Auftrags in seiner eigenen Währung und addiert nur Beträge einer Währung: In zwei Währungen bestätigte Aufträge ergeben zwei Summen, nie eine.

**Wie er bezahlt wird.** Ein Kunde kann eine übliche Zahlungsart haben: Wählen Sie sie unter **Übliche Zahlungsart** im Editor des Kunden (angezeigt, solange Kundenaufträge eingeschaltet sind). Ein neuer Auftrag dieses Kunden zeigt sie unter **Zahlungsart** und übernimmt sie, außer Sie wählen eine andere Zahlungsart oder **Keine**. Der Auftrag behält seine Zahlungsart, wenn sich die des Kunden später ändert, und ist der Auftrag bestätigt, steht seine Zahlungsart mit ihm fest; eine Änderung behält sie. Der Auftrag und seine gedruckte Bestätigung nennen **Zahlungsart:** neben den Zahlungsbedingungen. Ist der Auftrag berechnet, sagen der Auftrag und die Liste, ob seine Rechnung **Unbezahlt**, **Teilweise bezahlt** mit dem noch offenen Betrag oder **Bezahlt** ist: Das wird an der Rechnung und ihren Zahlungen abgelesen, sodass eine zurückgenommene Zahlung sie wieder öffnet. Eine stornierte Rechnung zeigt **Rechnung storniert**, und auf sie ist nichts offen; der Auftrag bleibt berechnet. Eine Gutschrift senkt den offenen Betrag, und eine ganz gutgeschriebene Rechnung zeigt **Gutgeschrieben**. Vor der Rechnung wird nichts angezeigt. Die Rechnung des Auftrags übernimmt die Zahlungsart: Sie druckt dieselbe Angabe **Zahlungsart:** neben ihren Zahlungsbedingungen, und auch ihre elektronische Form nennt sie, Ihr Konto dabei nur bei einer Überweisung. Eine Rechnung ohne Auftrag oder eine früher ausgestellte nennt keine Zahlungsart. Die Zahlungsart ist eine Angabe: Sie löst keine Gebühr und keine Zahlung aus.

**Im Voraus bezahlt.** Kommt Geld vor der Rechnung an, öffnen Sie den bestätigten Auftrag und wählen **Zahlung erfassen**: Der Kunde ist der des Auftrags, die Zahlungsart die dort vereinbarte und der Betrag der Rest seiner Summe; ändern Sie, was abweicht. Die Zahlungen eines Auftrags übersteigen nie seine Summe. Wie jede Zahlung, die Sie für jemand anderen erfassen, wartet sie auf ihre Bestätigung, und bis dahin sagt der Auftrag, dass der Betrag darauf wartet. Ein Kunde ohne Konto kann sie nicht bestätigen, das tun Ihre Prüfer: jemand anderes als Sie, oder Sie als Inhaber, wenn in der Validierungsregel für Zahlungen **Die Inhaberschaft darf das Eigene freigeben** eingeschaltet ist. Danach sagt der Auftrag, wie viel im Voraus erhalten wurde, und das Geld ist ein Guthaben auf dem Konto des Kunden. Sie ist keine Rechnung, und es wird keine Umsatzsteuer darauf berechnet: Je nach dem Recht, dem Ihr Unternehmen unterliegt, kann eine Anzahlung eine eigene Rechnung erfordern. Ist der Auftrag abgerechnet, schlägt er **… dieser Rechnung zuordnen** vor; das öffnet die Zahlung mit den offenen Rechnungen des Kunden, nichts wird von selbst zugeordnet. Stornieren Sie den Auftrag, bleibt das Guthaben auf dem Konto des Kunden. Ist der Auftrag berechnet, wird eine Zahlung auf seiner Rechnung erfasst, wie auf jeder anderen: Öffnen Sie sie und tippen Sie auf **Zahlung erhalten**; dieselbe Zahlungsart und der noch offene Betrag sind schon eingetragen, siehe [Eine Rechnung verfolgen](help:user.invoicing.open).

**Ein Rabatt auf den Auftrag.** Unter **Auftragsrabatt** im Editor geben Sie einen Prozentsatz von 0 bis 100 auf den ganzen Auftrag. Jede Position, die etwas aus Ihrem Katalog verkauft, kostet dann ihren Listenpreis abzüglich dieses Prozentsatzes und zeigt **Auftragsrabatt** mit dem Listenpreis und dem Prozentsatz daneben. Er tritt an die Stelle dessen, was mit dem Kunden vereinbart ist, und einer Aktion, auch wenn diese niedriger sind: Neben der Position lesen Sie weiterhin, was der **verhandelte Preis wäre**. Von Hand eingegebene Preise bleiben, ebenso Positionen, die nichts aus dem Katalog verkaufen, etwa eine Lieferpauschale, und Artikel ohne Listenpreis. Der Rabatt wird immer vom Listenpreis abgezogen und zählt daher einmal, so oft Sie auch speichern. Leeren Sie das Feld und speichern Sie, nehmen die Positionen wieder ihre hinterlegten Preise. Eine Änderung behält den Rabatt und die bestätigten Preise; ändern Sie dort den Rabatt, werden seine Positionen neu berechnet. Der höchste erlaubte Rabatt ist die Einstellung **Höchster Rabatt auf einen Auftrag**. Ein Angebot hat keinen solchen Rabatt.

**Mit wem sprechen.** Der Datensatz eines Kunden listet unter **Kontakte** die Personen, die Sie bei diesem Kunden kennen (angezeigt, solange Kundenaufträge eingeschaltet sind). Wer die Kunden verwaltet, fügt mit **Neuer Kontakt** einen hinzu: Name, Funktion, E-Mail, Telefon und eine Notiz, und kann einen zum **Bevorzugten Kontakt** machen. **Stilllegen** lässt einen Kontakt auf den Aufträgen, die ihn nennen, schlägt ihn aber für nichts Neues mehr vor, und **Zurückholen** macht das rückgängig; **Löschen** entfernt die Daten der Person beim Kunden, und ein Auftrag, der sie nannte, behält seine eigene Kopie. Im Auftragseditor schlägt **Ansprechpartner** die Kontakte des Kunden vor, den bevorzugten zuerst, dann, wenn der Kunde mit einem anderen Unternehmen verbunden ist, die Personen auf dessen veröffentlichter Karte. Wählen Sie **Andere Person**, um jemanden einzugeben, und **Als Kontakt speichern**, um ihn als Kontakt des Kunden zu behalten. Der Auftrag behält eine Kopie der Person; ist er bestätigt, steht diese Kopie fest, sodass ein später geänderter oder gelöschter Kontakt sie unverändert lässt. Die Seite des Auftrags nennt **Ansprechpartner:**, und das Teilen seiner Bestätigung schlägt zuerst die E-Mail des Ansprechpartners vor, sonst die des Kunden.

**Ein Kunde, den man einmal trifft.** Ist **Einmalkunden** eingeschaltet (unter den Kundenaufträgen), bietet ein neuer Auftrag über dem Kunden den Schalter **Einmalkunde**: Er ersetzt die Kundenliste durch das Identitätsformular des Kunden, direkt im Auftrag, mit denselben Feldern und Prüfungen wie der Editor eines Kunden. Ein Name oder eine Firma genügt; eine E-Mail oder ein Land, das nicht passt, wird unter seinem Feld gemeldet, und nichts wird gespeichert, solange es nicht passt. Das erste Speichern des Auftrags legt den Kunden an; die Kundenliste und die Auswahllisten lassen ihn danach weg, während der Auftrag, sein Ausdruck und seine Rechnung ihn nennen. Einen anzulegen braucht das Recht, die Kunden zu verwalten. Ein **Thekenauftrag** öffnet sich mit diesem Formular. Bis der Auftrag zum ersten Mal bestätigt ist, können Sie den Kunden im Editor des Auftrags noch berichtigen; danach sind seine Angaben mit dem Auftrag festgeschrieben. Wird der Entwurf verworfen, wird der Kunde wieder entfernt, sofern ihn nicht schon etwas anderes nennt. Auf der Seite des Auftrags sagt **Einmalkunde** es, und wer die Kunden verwaltet, kann **Als Kunden behalten** wählen, um ihn wie jeden anderen zu führen.

Ein Auftrag ist keine Rechnung: Durch ihn ist nichts geschuldet, gebucht oder bezahlt, und er erhält keine Rechnungsnummer. Wer Rechnungen ausstellt, nimmt Aufträge auf und bestätigt sie; wer die Finanzen liest, sieht sie.

**Aus einem Angebot.** Hat der Kunde ein Angebot angenommen, öffnen Sie es und wählen Sie **Auftrag anlegen**: Der Auftrag wird als Entwurf für denselben Kunden geschrieben, mit den angenommenen Positionen, der Bestellnummer des Kunden als Referenz und den Notizen des Angebots. Prüfen und bestätigen Sie ihn wie jeden Auftrag. Der Auftrag zeigt **Aus Angebot** und die Nummer des Angebots, einen Tipp vom Angebot entfernt; das Angebot bietet dann **Auftrag öffnen** statt **Dieses Angebot berechnen**, denn es wird über seinen Auftrag berechnet, nie daneben. Ein Angebot hat höchstens einen Auftrag: Erneutes Anfragen, auch durch eine zweite Person, öffnet denselben Auftrag. Wird der Auftrag storniert, kann das Angebot wieder direkt berechnet werden. Ohne Kundenaufträge wird ein angenommenes Angebot wie bisher berechnet.

**Berechnet.** Ein bestätigter Auftrag bietet **Diesen Auftrag berechnen**. Legen Sie Leistungs- und Fälligkeitsdatum fest und wählen Sie **Rechnung prüfen**: Die Rechnung wird nach Ihren eigenen Steuereinstellungen berechnet und dem Betrag gegenübergestellt, den der Auftrag festgeschrieben hat; weicht sie ab (das Datum, die Angaben des Kunden oder die Steuerdaten haben sich geändert), bestätigen Sie, dass Sie sie geprüft haben. **Rechnung ausstellen** stellt sie einmal aus: Erneutes Anfragen, auch durch eine zweite Person, ergibt dieselbe Rechnung, und eine Antwort, die nicht zurückkam, wird im Auftrag nachgesehen, bevor etwas anderes angeboten wird. Die Rechnung trägt die Referenz des Kunden und die **Zahlungsbedingungen**, die der Auftrag nennt; danach ist der Auftrag berechnet und öffnet seine Rechnung; er kann nicht mehr geändert oder storniert werden. Ein Auftrag mit einer offenen Änderung wird berechnet, sobald die Änderung bestätigt oder verworfen ist. Stammt der Auftrag aus einem Angebot, wird das Angebot mit ihm berechnet, durch dieselbe Rechnung.

**Geliefert.** Gehen Waren mit eigenen Lieferungen hinaus, zeigt ein bestätigter Auftrag seine Warenpositionen mit dem, was von jeder übrig ist; **Liefern** nimmt eine Position ganz oder teilweise aus dem Lager, nie mehr als übrig ist, und ein bereits berechneter Auftrag kann noch geliefert werden. Was geliefert wurde, zählt entlang der ganzen Kette: Was das Angebot vor dem Auftrag geliefert hat, was der Auftrag geliefert hat und was seine Rechnung geliefert hat, zählt einmal, sodass nichts zweimal hinausgeht und die Rechnung nichts herausnimmt. Ein Angebot mit einem Auftrag liefert über seinen Auftrag. Ein Auftrag, aus dem etwas geliefert wurde, wird nicht storniert: Berechnen Sie ihn, und eine Gutschrift bringt zurück, was zurückgegeben wird. In der Liste zeigt **Zu liefern** die Aufträge, bei denen noch Waren zu liefern sind.

**Wie die Ware übergeben wird und wohin sie geht.** Sind Warenlieferungen eingeschaltet, sagen Angebot und Auftrag, wie die Ware übergeben wird: wie sie steht, an der Theke, zur Abholung durch den Kunden oder als Lieferung an eine Adresse. Ein neues Dokument übernimmt, was in den Einstellungen unter **Übergabe der Ware bei neuen Angeboten und Aufträgen** steht; ein Thekenauftrag wird an der Theke übergeben. Für eine Lieferung wählen Sie eine Adresse des Kunden: seine eigene oder eine aus seinem Datensatz. Das Dokument behält diese Adresse so, wie sie bei der Auswahl war, auch wenn der Datensatz sich später ändert. Ein Auftrag über zu liefernde Ware wird nur mit einer Adresse bestätigt; die Auftragsbestätigung druckt beides, und ein Auftrag aus einem Angebot übernimmt beides. Geht die Ware in ein anderes Land als das des Kunden, warnt die Seite: Die MwSt. bleibt die des Kunden, ebenso die Adresse auf der Rechnung.

**Eine Zeile, die woandershin geht, der Transporteur und seine Sendungsnummer.** In einem Dokument, das geliefert wird, kann jede Warenzeile unter **Lieferadresse dieser Zeile** eine andere Adresse des Kunden nennen; eine Zeile ohne eigene Adresse geht mit dem Dokument. Eine Lieferung geht an eine Adresse, deshalb ordnet das Lieferfenster die Zeilen nach Adresse und erfasst für jede eine Lieferung. Eine Lieferung behält die Adresse, an die sie ging, auch wenn sich der Kundendatensatz später ändert. Ist die Ware unterwegs, nimmt **Transporteur und Sendungsnummer** an der Lieferung den Namen des Transporteurs und die Nummer auf, beides lässt sich später ändern oder leeren; der Verlauf des Auftrags zeigt es. Der Lieferschein druckt die Adresse, den Transporteur und die Nummer.

**In Teilen oder vollständig geliefert.** Teillieferungen sind erlaubt, bis Sie etwas anderes sagen. Sperren Sie sie für das ganze Unternehmen in den Einstellungen unter **Aufträge in Teilen liefern**, oder wählen Sie **Teillieferung** bei einer Kundengruppe, einem Kunden, einem Auftrag oder einer seiner Zeilen: **Erlaubt**, **Gesperrt: nur vollständig** oder übernommen. Die nächstliegende Angabe gilt: die Zeile vor dem Auftrag, der Auftrag vor dem Kunden, der Kunde vor seiner Gruppe, die Gruppe vor dem Unternehmen; eine übernommene Wahl nennt ihre Herkunft, zum Beispiel „Übernommen: gesperrt (Kundengruppe)“. Ist eine Zeile gesperrt, füllt **Liefern** alles ein, was von ihr offen ist, sperrt die Menge und sagt, warum. Ist nur diese Zeile gesperrt, können Sie sie für eine spätere Lieferung zurücklassen; ist der Auftrag selbst gesperrt, geht alles Offene zusammen hinaus, außer den Zeilen, die Teile erlauben. Was beim Auftrag und seinen Zeilen steht, ist mit der Bestätigung fest; was Kunde, Gruppe und Unternehmen sagen, wird am Tag der Lieferung gelesen. Kunden und Gruppen stellt ein, wer die Rechnungskunden verwaltet.

**Was noch offen ist.** Die Liste sagt bei jedem Auftrag **Teilweise geliefert** oder **Geliefert**, und der Filter **Teilweise geliefert** zeigt nur die Aufträge, die zum Teil hinausgingen. **Noch zu liefern** über der Liste macht daraus eine Reihe je Zeile, von der etwas offen ist, der früheste gewünschte Tag zuerst; tippen Sie auf eine Reihe, um den Auftrag zu öffnen. In der Demo hat Atelier Lumi, ein Kunde in einer Gruppe, sechs Tassen bestellt und vier erhalten: Zwei sind offen.

**Wenn der Rest nicht mehr kommt.** Einen bestätigten Auftrag, der zum Teil geliefert ist, können Sie abschließen: Öffnen Sie ihn und wählen Sie unter **Mehr** die Aktion **Rest abschließen**, mit dem Grund. Der Auftrag heißt dann **Abgeschlossen · 6 von 8 geliefert**, steht nicht mehr unter **Noch zu liefern**, und seine Rechnung nimmt, was geliefert wurde. Ein Auftrag, der schon eine Rechnung hat, behält seinen Rest. Hat der Kunde mehr angezahlt, als die gelieferte Ware kostet, nennt die App den Unterschied: Zahlen Sie ihn zuerst zurück.

**Die Auftragsbestätigung.** Ein bestätigter Auftrag hat sein Dokument: Wählen Sie unter **Auftragsbestätigung** **Ansehen**, um es anzuzeigen, zu speichern oder zu teilen, wie bei einem Angebot. Sie trägt die Nummer des Auftrags, den Tag der Aufnahme und den Wunschtermin, die eigene Referenz Ihres Kunden, das Angebot, aus dem der Auftrag stammt, die Positionen mit ihren Beträgen, wie sie bestätigt wurden, die Umsatzsteuer je Satz und die Zahlungsbedingungen, die der Auftrag nennt. Sie ist keine Rechnung und trägt keine Rechnungsnummer. Ist der Briefstandard eingeschaltet, steht die Adresse Ihres Kunden im Fenster des Umschlags. Liegt ein Preis unter dem Listenpreis, steht der Listenpreis daneben, gegebenenfalls mit dem abgezogenen Prozentsatz. Gibt es einen Rabatt auf den Auftrag, steht er unter den Daten des Auftrags.

### Eine Zeile aus Ihren Leistungen wählen

**Zielgruppe:** Administrator:in · Inhaber

Auf einem Angebot und auf einer Rechnung ohne Monat kann jede Zeile aus Ihrem Leistungskatalog gewählt werden, statt sie neu zu schreiben. Öffnen Sie in der Zeile **Leistung aus dem Katalog** und wählen Sie eine. Die Zeile wird mit dem Namen der Leistung gefüllt (wenn die Beschreibung leer ist oder noch der Name der zuvor gewählten Leistung), mit ihrem Preis als Preis inklusive Umsatzsteuer, ihrem Steuersatz und dem, was sie liefert; die Zeile merkt sich, aus welcher Leistung sie stammt. Mit **Keine Leistung (freie Zeile)** schreiben Sie eine Zeile in eigenen Worten: beide Arten lassen sich in einem Dokument mischen.

**Gut zu wissen**

- Die Leistung bringt die Einheit mit, für die ihr Preis gilt: die Einheit, in der sie verkauft wird, sonst einen Tag bei einer Leistung von 8 Stunden und eine Stunde bei einer von 60 Minuten. Eine Leistung jeder anderen Dauer zählt als ein Stück, zum Preis des Ganzen. Eine Einheit, die Sie danach wählen, bleibt. Bietet Ihr Betrieb die Einheit nicht an, zählt die Zeile Stück und sagt es.
- **Neue Leistung** am Ende der Liste legt eine Leistung aus der Zeile heraus an, für alle, die die Leistungen verwalten dürfen. Sie kommen zur Zeile zurück, die neue Leistung ist gewählt, und was Sie getippt hatten, bleibt.
- Alles, was die Leistung eingetragen hat, bleibt in der Zeile änderbar. In der Zeile steht, was Sie mit dem Kunden vereinbart haben.
- Eine spätere Änderung oder Stilllegung der Leistung im Katalog ändert kein bereits geschriebenes Angebot, keinen Entwurf und keine Rechnung. Eine stillgelegte Leistung bleibt in der Zeile sichtbar, die sie enthält, und wird für neue Zeilen nicht mehr angeboten.
- Artikel im Bestand sind keine Leistungen: Wählen Sie sie in der Zeile mit **Aus dem Bestand verkauft**.
- Eine Leistung, die nicht zu Ihren aktiven Leistungen gehört, wird beim Speichern des Angebots oder des Entwurfs abgelehnt, die Zeile wird genannt.

### Waren getrennt von der Rechnung liefern

**Zielgruppe:** Administrator:in · Inhaber

Sie stellen Waren jetzt in Rechnung und übergeben sie später, auf einmal oder in Teilen, oder Sie liefern sie auf ein angenommenes Angebot, bevor Sie es in Rechnung stellen.

Mit eingeschalteten **Warenlieferungen** (unter dem Lager) bucht das Ausstellen einer Rechnung nichts aus dem Lager aus: jede Warenzeile behält ihre Menge **Zu liefern**. Die ausgestellte Rechnung und das angenommene Angebot führen ihre Warenzeilen mit dem, was von jeder noch übrig ist, und wer Rechnungen ausstellt, drückt **Liefern**, gibt ein, was jetzt je Zeile geht, und bestätigt. Eine Zeile nimmt nicht mehr, als übrig ist; eine Menge von null wird einfach nicht geliefert. Die Waren verlassen das Lager mit der Lieferung, so wie die Rechnung sie früher ausbuchte, und die Lieferungen stehen unter den Zeilen. Auf ein Angebot gelieferte Waren zählen, wenn das Angebot zur Rechnung wird, die dann nichts mehr ausbucht. Das Stornieren der Rechnung oder eine Gutschrift auf eine Zeile bringt nur zurück, was geliefert wurde.

Jede Lieferung druckt ihren **Lieferschein**: der Kunde im Fenster, der Tag, an dem die Waren gingen, die Rechnung oder das Angebot, auf das sie verkauft wurden, jede Zeile mit dem, was diese Lieferung nahm und was davon übrig ist, und kein Preis. In der Demo hat das Referenzunternehmen zwanzig Tassen in Rechnung gestellt und zwölf geliefert: acht sind noch zu liefern.

### Leistungsaufträge

**Zielgruppe:** Administrator:in · Inhaber

Öffnen Sie **Verkauf & Zahlungseingang** und dann **Leistungsaufträge**. Hier verfolgen Sie jede bestellte Leistung, von der Bestellung bis zur erledigten Arbeit.

Öffnen Sie den Auftrag einer Position eines angenommenen Angebots mit **Diese Leistung verfolgen** im Angebot, oder wählen Sie **Neuer Auftrag**, um direkt einen zu vereinbaren, vor jedem Angebot oder jeder Rechnung: den Kunden, was bestellt ist und wie viel. Ein Auftrag ist **Bestellt**, dann **Begonnen**, dann **Erledigt**; bevor er erledigt ist, können Sie ihn **stornieren** und geben dazu den Grund an. Jeder Schritt bleibt im Verlauf.

Angebot, Rechnung und Zahlungen bleiben daneben genau wie sie sind: Der Auftrag zeigt die Rechnungen, auf denen er abgerechnet ist, was bezahlt wurde und jede Korrektur, aber das Verfolgen der Arbeit stellt nichts in Rechnung, kassiert nichts und ändert nichts. Für jede bestellte Position gibt es genau einen Auftrag, gleich wie Sie ihn erreichen: vom Angebot oder von der Rechnung, die ihn abgerechnet hat.

Ein direkt erfasster Auftrag wird von seiner Seite aus abgerechnet. **Abrechnen** öffnet eine neue Rechnung, in der Kunde und Position des Auftrags schon stehen: Geben Sie den Preis ein, prüfen Sie sie und wählen Sie **Rechnung ausstellen**; die ausgestellte Position wird mit dem Auftrag verknüpft, der sich mit der Rechnung unter **Abgerechnet auf** wieder öffnet. Haben Sie ihn anders abgerechnet, listet **Rechnung verknüpfen** die Positionen der an diesen Kunden ausgestellten Rechnungen: Wählen Sie die, die ihn abgerechnet hat. Eine Position, die schon mit einem anderen Auftrag verknüpft ist, oder die eines anderen Kunden wird abgelehnt, und nichts wird verknüpft.

Wird ein Schritt abgelehnt, weil sich der Auftrag inzwischen geändert hat, wird er neu gelesen und Sie versuchen es noch einmal; kam keine Antwort, wird dieselbe Anfrage erneut gesendet und der Server beantwortet sie nur einmal.

### Lager

**Zielgruppe:** Administrator:in · Inhaber

Öffnen Sie **Lager** im Menü, direkt unter **Einkäufe und Lieferanten**. Alles zu Artikeln und Beständen erreichen Sie dort, und nur dort wird es eingerichtet. Ihre Seiten des Alltags stehen direkt unter ihrem Namen; **Berichte** enthält den Lagerwert und den Verfallsbericht, **Einrichtung** die Lagerorte, die Packeinheiten, die Artikelgruppen und die Lagereinstellungen.

- **Lager** zeigt, was nach Artikel, Variante, Charge und Lagerort vorrätig ist, mit der genauen Menge. Die Seite hat zwei Reiter, **Bestand** und **Bewegungen**. **Bewegungen** ist das Protokoll jeder Bewegung; öffnen Sie eine, um zu sehen, was sich bewegt hat, wie gespeichert und wie eingegeben.
- **Umlagerungen** zeigt die Ware, die zwischen zwei Standorten unterwegs ist; hier lagern Sie Ware um, empfangen, was angekommen ist, und entnehmen Ware.
- **Artikel** ist das Artikelregister: die Lagereinstellungen jedes Artikels, seine Varianten und seine Lieferantenartikel.
- **Lagerorte** enthält die Standorte, Zonen, Regale und Fächer mit ihren Adressen.
- **Lagereinstellungen** hält jeden Lagerparameter auf einer Seite: die Lagerfunktionen mit ihren Schaltern und die Lagerregeln. Eine Lagereinstellung, die Sie anderswo finden, verweist hierher. Jede Regel ändert, wer ihr eigenes Recht hat (die meisten **Workspace-Einstellungen bearbeiten**, die Zähl- und Ablaufregeln **Waren ein- und auslagern**); eine Regel, die Sie nicht ändern dürfen, zeigt ihren Wert und nennt das Recht, das sie ändert.

**Wenn noch nichts auf Lager ist.** Ohne Ort oder ohne Artikel bietet die Seite **Lager** an: **Ersten Ort hinzufügen** und **Ersten Artikel hinzufügen**. Gibt es beides, sagt sie *Es ist noch nichts auf Lager.* und bietet zwei Wege für den Anfang. **Eingeben, was in Ihren Regalen liegt** öffnet eine neue Bestandszählung: Wählen Sie Artikel und Ort, geben Sie ein, wie viel dort liegt, und erfassen Sie es. Sobald die Zählung angewendet ist, ist die Ware auf Lager. Ein Artikel, der nach Chargen geführt wird oder Varianten hat, kommt stattdessen mit einer Lieferung herein. **Neue Bestellung** bestellt Ware bei einem Lieferanten. Jede Schaltfläche erscheint nur, wo ihre Funktion eingeschaltet ist (*Bestandszählungen*, *Bei Lieferanten bestellen*) und Ihre Rolle es erlaubt. Der leere Reiter **Bewegungen** sagt *Hier steht künftig jede Lieferung, jede Umlagerung, jeder Verkauf und jede Korrektur Ihrer Ware.*

**Ware umlagern.** Unter **Umlagerungen** nimmt **Ware umlagern** einen Artikel von einem Platz und legt ihn auf einen anderen. Zwei Plätze desselben Standorts bewegen die Ware sofort; Plätze verschiedener Standorte verladen sie auf den Weg, und sie bleibt dort, sichtbar unter **Umlagerungen**, bis der andere Standort sie empfängt. **Empfangen** bei einer Ladung nimmt alles oder einen Teil davon auf einen Platz des Zielstandorts; was Sie auslassen, bleibt unterwegs. Eine Menge gilt genau so, wie Sie sie eingeben, und eine Anfrage über mehr als vorrätig ist, wird ganz abgelehnt: nichts bewegt sich.

**Ware entnehmen.** Ist die Funktion *Ware entnehmen* eingeschaltet und darf Ihre Rolle Bestände bewegen, erfasst **Ware entnehmen**, was der Betrieb verbraucht hat oder was verloren ging; es verlässt den Bestand endgültig. Ein Verlust nennt seinen Grund: Wählen Sie ihn – abgelaufen, beschädigt, verdorben, fehlt oder Sonstiges – und fügen Sie bei Bedarf eine Notiz hinzu; ein Verlust ohne Grund wird nicht erfasst. Grund und Notiz stehen bei der Bewegung.

Ein Verkauf, der nicht bestätigt werden kann, weil das Hauptlager weniger enthält als verlangt, nennt, was das Lager enthält, und bietet **Lager öffnen** für diesen Artikel an.

Ein Eintrag erscheint nur, wenn seine Funktion eingeschaltet ist und Ihre Rolle die Seite erlaubt: Wer nur ansehen darf, sieht die Seiten, nicht die Einstellungen. Der Einkauf behält, was eingekauft wird; der Verkauf, was verkauft wird.

### Lagerorte und Adressen

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten festlegen, wo etwas lagert, damit Wareneingang, Zählung und Kommissionierung wissen, wohin.

Öffnen Sie **Lager → Einrichtung → Lagerorte**. Ein Lagerort hat eine Ebene: **Standort** (eine Filiale oder ein Zentrallager), **Zone** (Verkaufsfläche, Lagerraum, Hof), **Gang**, **Regalfeld** und **Fach** oder **Behälter**. Ein Lagerort liegt nur direkt unter der darüberliegenden Ebene: eine Zone unter einem Standort, ein Gang unter einer Zone, ein Regalfeld unter einem Gang, ein Fach unter einem Regalfeld. Eine Theke, eine Küche, ein Fahrzeug, eine Maschine oder ein Fach-Slot lässt sich überall einordnen. Ein Lager, das vor den Ebenen angelegt wurde, gilt als Standort.

Jeder Lagerort hat eine **Adresse** aus den Codes seiner übergeordneten Lagerorte: `MAIN-SALES-A03-B02-S4` ist das Hauptgeschäft, die Verkaufsfläche, Gang 3, Regalfeld 2, Fach 4. Der Code eines Lagerorts muss sich nur von den Nachbarn unter demselben übergeordneten Lagerort unterscheiden, daher kann jedes Regalfeld sein Fach `S4` haben. Benennen Sie einen Lagerort um, folgen die Adressen darunter. Geben Sie einen Teil einer Adresse, einen Namen oder einen Barcode in die Suche ein, um einen Lagerort zu finden. Ein Lagerort wird überall, wo er erscheint, mit seiner Adresse gelesen: im Lager, in den Bewegungen, auf dem Weg einer Umlagerung und bei den Lagerorten, die eine Bewegung anbietet. **Etiketten drucken** erstellt ein PDF der angezeigten Lagerorte, je ein Etikett: die Adresse groß, darunter den Namen und einen Barcode (den des Lagerorts, sonst seine Adresse), den ein Scan wiederfindet.

**Gut zu wissen**
- Ein Standort legt fest, ob er **Lieferungen von Lieferanten annimmt**; ausgeschaltet kommt Ware nur per Umlagerung von einem anderen Standort an.
- Ein Lagerort unter einem Standort ist **Kommissionierung** (Verkaufsfläche) oder **Reserve** (Lagerbestand); das ist ein Hinweis, nie eine Menge.
- Das Zeichen zwischen den Ebenen ist die Einstellung des Unternehmens **Trennzeichen in einer Lagerort-Adresse** (Bindestrich, Punkt, Schrägstrich oder Doppelpunkt); nur die Schreibweise der Adresse ändert sich. Sie steht in den **Lagereinstellungen**.

### Nachbestellen: was knapp ist und was zu bestellen ist

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten sehen, was bald ausgeht, und es bestellen, ohne die Regale durchzugehen.

Fällt ein Artikel auf seinen Meldebestand, erhält, wer den Lagerbestand oder den Einkauf verwalten darf, **eine Meldung** im Posteingang (unter Geld): Artikel, Standort, vorrätige Menge und Meldebestand. Sie kommt einmal, solange der Bestand knapp bleibt, und sagt es, wenn er wieder über den Meldebestand steigt. Ein Tipp darauf öffnet diese Seite.

Öffnen Sie **Lager → Nachbestellen** (die Funktion *Meldebestände* muss aktiv sein). Die Seite hat zwei Listen.

- **Niedriger Bestand** listet jeden Artikel oder jede Variante auf oder unter ihrem Meldebestand, oder die es sind, sobald ihre Bestellungen gezählt sind, je Standort. Darunter stehen drei Zahlen: was **vorrätig** ist, was **bestellt** ist (an einen Lieferanten gesendet und noch nicht geliefert) und was **zugesagt** ist (aus Kundenaufträgen noch zu liefern). Was in Bestellentwürfen steht, wird getrennt genannt. Hat ein Artikel Meldebestände an mehreren Standorten, gelten bestellt und zugesagt für alle Orte zusammen, und der Vorschlag zählt sie nicht. Eine Bestellzeile in einer Einheit ohne Umrechnung in die Einheit des Artikels wird nicht gezählt, und die Seite sagt es. Gelesen wird aus dem Lagerbuch, exakt, in der Einheit des Artikels; ein Artikel ohne Meldebestand wird nie gelistet. Ein Lagerort im Transit zählt nicht als vorrätig.
- **Was zu bestellen ist** gruppiert, was knapp ist, nach dem Lieferanten, dessen Artikel als **bevorzugt** markiert ist, in der Einkaufseinheit dieses Artikels, auf ganze Einheiten aufgerundet. Ein Artikel ohne bevorzugten Lieferantenartikel steht unter **Kein Lieferant gewählt**: Markieren Sie einen in den Lieferantenartikeln des Artikels. Ein knapper Artikel, den eine gesendete Bestellung schon deckt, zeigt **Unterwegs** anstelle der Schaltfläche.

**Bestellentwurf erstellen** erstellt aus einer Gruppe einen Einkaufsbestellungs-Entwurf. Er übernimmt Preis, Beschreibung, Mindestmenge und Bestellvielfaches des Lieferantenartikels und erwartet die Ware nach der längsten Lieferzeit. Eine Zeile, deren Artikel keinen Preis in der Währung der Bestellung hat, bleibt bei 0: Die Seite sagt, wie viele Zeilen einen Preis brauchen, und **Bestellentwurf öffnen** führt dorthin. Es ist nur ein Entwurf: Nichts wird bestellt oder gesendet, bis Sie ihn in den Einkaufsbestellungen bestätigen. Dafür brauchen Sie das Recht, Einkäufe zu verwalten; derselbe Entwurf, zweimal angefordert, entsteht nur einmal.

**Wenn der Rest einer Lieferung nicht mehr kommt.** Öffnen Sie die Bestellung, von der ein Teil ankam, und wählen Sie **Rest abschließen**, mit dem Grund. Die Bestellung heißt dann **Abgeschlossen · 6 von 8 erhalten**, und der Bestand erwartet die fehlende Ware nicht mehr. Auf ihr wird nichts mehr empfangen: Ware, die doch noch kommt, bestellen Sie neu.

Die **Meldebestände** (unter den beiden Listen) machen einen Artikel knapp. Jeder zeigt Artikel, Standort, die Schwelle und was dann zu bestellen ist: eine Menge, *bis* zu einem Niveau, oder nichts (er meldet nur). Wer den Lagerbestand verwalten darf, legt einen mit **Meldebestand hinzufügen** an oder öffnet einen zum Ändern. Schwelle und Menge sind exakte Zahlen (ein Dezimalkomma genügt); ein Auffüllniveau muss über dem Meldebestand liegen, ein Meldebestand nennt eine Menge oder ein Niveau, nicht beides, und ein Artikel hat einen Meldebestand je Standort (und Variante). Artikel, Variante und Standort lassen sich danach nicht ändern: Legen Sie einen neuen an. Ein abgeschalteter Meldebestand bleibt erhalten und meldet nichts.

### Das Artikelregister

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten eine Liste, die für jeden Artikel und jede Variante sagt, was es ist, was es kostet und einbringt, wohin es gehört und wie viel es gibt.

Öffnen Sie **Lager → Artikel**. Jeder Artikel zeigt seinen Namen, seinen Preis, den Bestand und seinen festen Lagerort, und ein Abzeichen, wenn dem Artikel etwas fehlt: *Niedriger Bestand* oder *Kein Preis*. Auf einem Telefon ist jeder Artikel eine Karte; auf einem quer gehaltenen Tablet oder einem Computer stehen die Artikel in einer Tabelle mit den Spalten **Name**, **Preis inkl. MwSt.**, **MwSt.**, **Bestand**, **Fester Lagerort**, **Gruppe** und **Status**, sortiert per Klick auf **Name**, **Preis inkl. MwSt.** oder **Bestand**. Ein Betrieb, der keine MwSt. berechnet, sieht **Preis** und keine Spalte **MwSt.** Ein Klick auf einen Artikel öffnet ihn, um alles über ihn zu sehen und zu ändern ([Die Seite eines Artikels](help:user.money.stock.item)); Sie können auch direkt in der Liste handeln ([Einen Artikel aus der Liste bearbeiten](help:user.money.stock.actions)).

- **Filtern** Sie nach einem Lagerort, um zu sehen, was dort und darunter eingelagert ist, oder wählen Sie den Chip *Ohne festen Lagerort*, um zu sehen, was keinen hat. Der Chip erscheint nur, solange Sie mehr als einen Ort haben, ebenso das graue *Kein fester Lagerort* bei einem Artikel: Es ist keine Warnung.
- **Suchen** Sie nach Name, Barcode oder Adresse. Einen Barcode in die Suche eingeben oder scannen und bestätigen öffnet diesen Artikel.
- Lange Listen werden seitenweise geladen: Wählen Sie *Mehr anzeigen*.
- Solange es keinen Artikel gibt, sagt die Seite *Noch keine Artikel. Fügen Sie hinzu, was Sie verkaufen oder auf Lager halten.* und bietet **Artikel hinzufügen** an.
- Die zuletzt bekannten Kosten erscheinen auf der Seite des Artikels nur, wenn Ihre Rolle Finanzen sehen oder Einkäufe verwalten darf; sonst steht dort *Kosten nicht angezeigt*. Kosten, die noch keine Lieferung geliefert hat, bleiben *Kosten unbekannt*, nie null.

### Einen Artikel aus der Liste bearbeiten

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten eine Sache an einem Artikel ändern – seinen Preis, seinen Lagerort, seine Gruppe –, ohne seine Seite zu öffnen.

- **Auf einem Telefon** endet jede Karte mit einer Reihe von Chips, jeder ein Symbol mit einem Wort: **Bearbeiten** (Name, Preis und MwSt.), **Lagerort**, **Gruppe**, **Tags**, **Einstellungen**, **Varianten** und **Lieferanten**. Wischen Sie die Reihe seitwärts, wenn sie nicht passt. Ein Chip öffnet denselben Editor wie die Seite des Artikels; tippen Sie die Karte selbst an, um die Seite zu öffnen.
- **Auf einem quer gehaltenen Tablet oder einem Computer** haken Sie das Kästchen am Anfang einer Zeile an. Die Leiste über der Tabelle nennt dann den Artikel und bietet **Artikel bearbeiten**, **Lagerort**, **Gruppe**, **Tags**, **Lagereinstellungen**, **Varianten**, **Lieferantenartikel** und **Öffnen**. Das Kästchen wählt den Artikel nur für die Leiste; ein Klick auf jede andere Stelle der Zeile öffnet den Artikel neben der Liste. Die Pfeiltasten gehen durch die Zeilen, die Leertaste hakt eine an und die Eingabetaste öffnet sie; **Auswahl aufheben** nimmt das Häkchen weg. Dieselben Aktionen stehen im Menü jeder Zeile: Klicken Sie auf ihre drei Punkte oder mit der rechten Maustaste auf die Zeile.
- Ist nichts angehakt, sagt die Leiste *Haken Sie einen Artikel an, um ihn zu bearbeiten* und bietet **Artikel hinzufügen**. Suche, Lagerort und *Ohne festen Lagerort* stehen links in ihr.

**Gut zu wissen**

- Angeboten wird nur, was Ihre Rolle erlaubt: Auf einem Telefon und im Menü einer Zeile fehlen die übrigen Aktionen, wer den Bestand nur sehen darf, hat also keine; in der Leiste auf einem Computer sind sie ausgegraut. **Artikel bearbeiten** verlangt das Recht, Leistungen zu verwalten, oder das Recht, das Lager zu verwalten, alles andere das Recht, das Lager zu verwalten.
- Nach dem Speichern liest die Liste den Artikel neu: Die Zeile bleibt angehakt und zeigt die neuen Werte.
- **Gruppe** und **Tags** erscheinen, wo der Betrieb Artikelgruppen und Tags nutzt.

**Siehe auch:** [Das Artikelregister](help:user.money.stock.registry) · [Die Seite eines Artikels](help:user.money.stock.item)

### Die Seite eines Artikels

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten alles über einen Artikel an einem Ort sehen und jeden Teil dort ändern, wo Sie ihn lesen.

Tippen Sie auf einem Telefon die Karte eines Artikels unter **Lager → Artikel** an: Er öffnet sich als eigene Seite. Auf einem quer gehaltenen Tablet oder einem Computer klicken Sie auf seine Zeile oder drücken auf ihr die Eingabetaste: Er öffnet sich neben der Liste, die ihre Suche, Filter und das Häkchen behält. Die Adresse nennt den geöffneten Artikel: Ein Link oder erneutes Laden öffnet denselben, und Zurück schließt ihn. Jeder Teil der Seite hat seine eigene Aktion, benannt nach dem, was sie ändert:

- **Übersicht**: Preis, MwSt., Einheit, Barcode und zuletzt bekannte Kosten. **Artikel bearbeiten** öffnet das Formular mit demselben Namen.
- **Bestand**: der Bestand und der feste Lagerort des Artikels oder jeder Variante, und **Wo er liegt**: die ersten Orte, an denen er liegt (**Alle Orte ansehen** zeigt alle). **Festen Lagerort ändern** sagt, wohin der Artikel gehört: Gang, Fach oder Behälter. Es ist ein Hinweis für Einlagerung, Zählung und Kommissionierung: Bestand kann anderswo liegen, und eine Änderung bewegt nichts. **Einheiten, Codes und Verfolgung bearbeiten** öffnet die Lagereinstellungen des Artikels.
- **Gruppe und Tags**, wo das Unternehmen sie nutzt: die Gruppe des Artikels. **Gruppe ändern** verschiebt ihn und zeigt, woher jede Einstellung kommt; **Tags bearbeiten** bindet seine Tags oder nimmt sie außer Dienst.
- **Varianten**: die Varianten im Verkauf mit ihren eigenen Preisen. **Varianten bearbeiten** fügt welche hinzu oder ändert sie.
- **Lieferantenartikel**: die Artikel von Lieferanten, die auf diesen Artikel verweisen. **Lieferantenartikel bearbeiten** ordnet einen weiteren zu. Ein Artikel ohne eigene Einheit folgt der Einheit, in der die Gruppe seines Artikels einkauft; die erste Wahl der Liste, **Von der Artikelgruppe**, führt zurück zur Gruppe. **Was zu bestellen ist** und der daraus erzeugte Bestellentwurf kaufen in dieser Einheit, in ganzen Einheiten. Der Preis steht in der Währung der Bestellungen bei diesem Lieferanten, sonst in der Ihres Betriebs; **Andere Währung** ändert sie. Die Liste sagt, was jeder Lieferant verlangt, zum Beispiel **Atelier Plume · AP-204 · 215,00 € je Stück · 5 Tage**. **Diesen Artikel nicht mehr verwenden** gilt sofort, und **Rückgängig** nimmt es zurück: Ein solcher Artikel steht unter **Nicht mehr verwendet**, schlägt weder Preis noch Bestellung vor, und **Diesen Artikel wieder verwenden** holt ihn zurück.

**Neuer Artikel** und **Artikel bearbeiten** sind ein Formular. Es fragt nach dem Namen, dem **Preis inkl. MwSt.** mit dem **Steuersatz** daneben, worin der Artikel **gezählt** wird, dem Barcode und dem Heimatort. Unter dem Preis steht, was vor der Steuer bleibt, schon während Sie tippen; ein Unternehmen, das keine MwSt. berechnet, sieht einen Preis und keinen Satz. Ein neuer Artikel beginnt mit dem Satz des zuletzt angelegten Artikels und, wenn es nur einen Ort gibt, mit diesem.

- **Mehr** zeigt die **Beschreibung** und die **Verkaufseinheit**; sie folgt der Einheit, bis Sie eine andere wählen. Bei einem vorhandenen Artikel öffnet **Kategorie, Aktion und öffentliche Seite** den Rest über dem Formular: Was Sie eingegeben haben, bleibt stehen und wird mit dem Formular gespeichert.
- **Wurde nur ein Teil gespeichert**, bleibt das Formular offen und nennt, was gespeichert ist, was nicht und warum. Speichern Sie noch einmal: Nur der Rest wird gesendet.
- **Hat jemand anderes den Artikel inzwischen geändert**, nennt das Formular, was jetzt gespeichert ist. Ein Feld, das Sie nicht berührt haben, übernimmt den neuen Wert. Prüfen Sie die Felder und speichern Sie noch einmal.
- **Können die Steuersätze oder die Orte nicht gelesen werden**, sagt es das Formular und bietet **Erneut versuchen** an.
- **Wer was ändern darf.** Name, Preis, Steuersatz und Beschreibung brauchen das Recht, Leistungen zu verwalten, alles andere das Recht, den Bestand zu verwalten. Was Sie nicht ändern dürfen, ist ausgegraut, und das nötige Recht steht dabei.

**Gut zu wissen**

- **Artikel bearbeiten** braucht das Recht, Leistungen zu verwalten, oder das Recht, das Lager zu verwalten; jede andere Aktion das Recht, das Lager zu verwalten. Wer das Lager nur sehen darf, liest Übersicht, Bestand und Varianten ohne Aktion.
- **Verkaufseinheit** und **Einkaufseinheit** im Editor des Artikels sind die Einheiten, in denen eine Zeile beginnt. Leer folgen sie live der Gruppe des Artikels: das Feld zeigt *Gruppe: <Einheit>*. Eine gewählte Einheit gehört dem Artikel, und **Die der Gruppe übernehmen** gibt sie zurück. Die Bestandseinheit ist festgelegt, sobald sich der Bestand in ihr bewegt hat.
- Die Abzeichen oben auf der Seite nennen, was dem Artikel noch fehlt.
- Nach dem Speichern zeigt die Seite den neuen Wert sofort, die Liste ebenso.

**Siehe auch:** [Das Artikelregister](help:user.money.stock.registry) · [Artikelgruppen](help:user.money.stock.groups)

### Artikelgruppen

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten einmal festlegen, was eine Familie von Artikeln gemeinsam hat – wie lange sie hält, wie sie nachverfolgt und wie oft sie gezählt wird – und jeden Artikel folgen lassen.

Öffnen Sie **Lager → Einrichtung → Artikelgruppen** (dafür ist die Funktion *Artikelgruppen* unter der Lagerverwaltung nötig). Eine Gruppe hat einen Namen, steht oben oder in einer anderen Gruppe (eine Ebene Untergruppen, nicht mehr) und trägt die Einstellungen, die Sie wählen: **Nachverfolgung**, **Haltbarkeit**, **Tag-Modus**, **Lagereinheit**, **Zählen alle n Tage**, **Mindestalter** und **Nach Gewicht verkauft**. Eine Einstellung, die Sie auf *Nicht festgelegt* lassen, wird auf dieser Ebene nicht entschieden.

- **Ein Artikel folgt seiner Gruppe, solange er keinen eigenen Wert hat.** Es gilt der eigene Wert des Artikels, sonst der seiner Untergruppe, sonst der seiner Gruppe. Öffnen Sie einen Artikel unter **Lager → Artikel** und wählen Sie **Gruppe ändern**, um zu sehen, woher jede Einstellung kommt (*Von Getränke seit 3. Dez.* oder *Eigener Wert*), ihn in eine andere Gruppe zu verschieben und einen eigenen Wert mit **Wert der Gruppe verwenden** zurückzugeben. In den **Lagereinstellungen** des Artikels steht *Eigener Wert* neben einer Einstellung, bei der der Artikel gegenüber seiner Gruppe einen eigenen Wert behält (Nachverfolgung, Haltbarkeit, Bestandseinheit).
- **Jede Änderung wird vorab gezeigt.** Beim Speichern einer Gruppe sehen Sie zuerst, was die Änderung erreicht: *gilt für 1, 1 behalten ihren eigenen Wert, 0 sind nicht erreichbar*. Erst das zweite Speichern wendet sie an; jede Änderung dazwischen verlangt eine neue Vorschau. Ein Artikel, den die Änderung nicht erreichen kann (etwa eine Einheit bei einem Artikel mit Bewegungen), wird aufgeführt, und die Änderung der Gruppe wird für die anderen trotzdem gespeichert.
- **Vorschläge und Preise.** Eine Gruppe kann einem neuen Artikel eine **Standard-Einkaufseinheit** mit ihrem Faktor (eine Zahl oder ein Bruch wie 1/3), einen **Meldebestand und eine Nachbestellmenge** und eine **Lagerzone** vorschlagen: Sie werden als Ausgangswert in einen neuen Artikel kopiert und erreichen keinen bestehenden. **Steuersatz**, **Leistungsart**, **Preisrundung** und **Zielmarge auf die Kosten** zeigt und setzt nur, wer Leistungen verwalten und die Finanzen sehen darf; für alle anderen werden sie weder angezeigt noch durch ein Speichern geändert.
- **Steuer und Wareneingangseinheit.** Eine Gruppe nennt auch die **Umsatzsteuer beim Verkauf**, die **Vorsteuer beim Einkauf** (je aus den Sätzen des Betriebs gewählt) und die **Einheit beim Wareneingang** mit ihrem Faktor. Wie die Einheiten der Gruppe werden sie live befolgt: Ein Artikel ohne eigenen Wert liest den aktuellen der Gruppe und sagt es, eine Änderung der Gruppe erreicht ihn sofort, und ein Artikel kann einen eigenen nehmen und der Gruppe zurückgeben. Eine neue Bestell- oder Rechnungszeile für den Artikel beginnt unter diesem Satz, und ein Wareneingang bietet die Eingangseinheit neben den Einheiten der Zeile an. Sie werden nur von wem Leistungen verwalten und die Finanzen sehen darf angezeigt und gesetzt.
- **Verlauf.** Das Blatt der Gruppe listet jede Änderung mit der Zahl der erreichten Artikel; die Herkunftszeile eines Artikels nennt, seit wann.
- Eine Untergruppe kann keine Untergruppen haben; Tags pro Stück brauchen Nachverfolgung pro Stück; eine Gruppe, die noch Artikel verwenden, wird nicht gelöscht (verschieben Sie sie zuerst). Bereits Festgehaltenes – Rechnungen, Wareneingänge, Bewegungen – ändert sich nie.
- Gruppen ändern braucht das Recht, das Lager zu verwalten; sie lesen das Recht, es einzusehen.

### Regaletiketten und Preisschilder

**Zielgruppe:** Administrator:in · Inhaber

Die Regale sollen Namen, Preis und Barcode jedes Artikels zeigen, gedruckt aus dem, was DesKilo schon weiß.

Dafür braucht es die Funktion *Regaletiketten und Preisschilder* unter der Lagerverwaltung. Eine Artikelgruppe, oder ein Artikel mit eigenem Wert, nennt ein **Etikettenformat** aus einer Liste:

- **Regaletiketten, A4, 2 × 7** und **Regaletiketten, A4, 3 × 8**: ein Bogen Etiketten, als PDF erstellt und an Drucken oder Teilen des Systems gegeben.
- **Preisschild, 58-mm-Rolle** und **Preisschild, 80-mm-Rolle**: Schilder, die nacheinander auf dem Kassendrucker dieses Geräts gedruckt werden.

Wählen Sie das Format im Blatt der Gruppe (**Etikettenformat**) oder für einen Artikel unter **Gruppe ändern** (**Etikettenformat dieses Artikels**). Ein Artikel folgt dem Format seiner Gruppe, außer er behält ein eigenes.

Zum Drucken öffnen Sie **Lager → Artikel** und wählen **Etiketten drucken**. Haken Sie die Artikel an (oder **Alle angezeigten**), stellen Sie die Exemplare je Artikel ein (standardmäßig eines) und prüfen Sie das **Format dieses Drucks**: Es beginnt mit dem Format, das die meisten angehakten Artikel haben. **Vorschau** zeigt die Etiketten so, wie sie gedruckt werden — die A4-Seiten im Raster des Formats oder die Schilder in der Breite der Rolle — und **Drucken** druckt sie.

- **Was ein Etikett zeigt.** Den Namen des Artikels; seinen Preis, wie die Kasse ihn verkauft, in der Währung des Unternehmens; wird er in einer anderen Einheit als seiner Lagereinheit verkauft (eine Flasche zu 0,75 l), den Preis je Lagereinheit (je l, kg oder Stück); und seinen Barcode: seine GTIN als EAN-13, sonst seinen eigenen Code als Code 128.
- **Angeboten wird nur, was dieses Gerät drucken kann.** Ohne Kassendrucker auf diesem Gerät werden keine Preisschilder angeboten; auf einem 58-mm-Drucker nur das 58-mm-Schild.
- **Artikel mit anderem Format.** Artikel mit einem anderen eigenen Format werden im für diesen Druck gewählten gedruckt, und der Dialog sagt, wie viele es sind.
- **Format neu zu wählen.** Ein Etikettenformat, das als freier Text eingegeben wurde, bevor die Formate eine Liste waren, behält sein Format, wenn sein Text eines nennt; jedes andere wird geleert, und Gruppe oder Artikel zeigen *Format neu zu wählen* mit dem früheren Text, bis ein Format gewählt ist.
- Etiketten drucken setzt das Recht voraus, das Lager zu sehen. Ist die Funktion aus, wird kein Format angeboten und nichts gedruckt; ein bereits gesetztes Format bleibt erhalten.

### Mit einem Scanner arbeiten

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten Ware per Scan annehmen, umlagern und ausbuchen, ohne ein Feld anzutippen.

Ein Barcode-Scanner im Tastaturmodus (er tippt den Code und drückt die Eingabetaste) funktioniert in den Blättern zum Umlagern und Ausbuchen, beim Einlagern einer Lieferung sowie unter **Lager → Artikel** und **Lager → Einrichtung → Lagerplätze**. Sie müssen kein Feld vorher antippen. Ein Textfeld mit Fokus behält seine eigene Eingabe: Was Sie tippen, wird nie für einen Scan gehalten.

- **Erst den Lagerplatz scannen, dann die Artikel.** Ein Platzcode setzt den aktuellen Platz; er bleibt, bis Sie einen anderen scannen, und steht oben (*Einlagern in …*). Beim Umlagern ist der erste Platz die Quelle und der zweite das Ziel. Ein Artikel-, Varianten- oder Verpackungscode bezeichnet den Artikel und zählt ihn: Ein Kartoncode addiert die genaue Menge des Kartons (zum Beispiel 12 Stück), ein Chargenetikett setzt die Charge.
- **Ein wiederholter Scan** addiert eins, oder – wenn Ihr Betrieb es in den Lagereinstellungen so gewählt hat (*Wiederholter Scan*) – führt Sie ins Mengenfeld.
- **Ein Code, der nichts bezeichnet,** meldet *Unbekannter Code … — einem Artikel zuordnen?*; wer das Lager verwalten darf, kann die Artikel öffnen und ihn einem zuordnen. Ein Platz, der keine Ware aufnehmen kann, oder ein Artikel, der nicht auf Lager geführt wird, wird in Worten abgelehnt, und nichts wird ausgefüllt.
- **Ein Scan sendet nichts.** Er füllt nur das Formular; die Taste, die Sie drücken, führt denselben Befehl mit denselben Rechten aus wie ohne Scanner.
- **Die Kamera.** Auf einem Telefon oder Tablet öffnet **Mit der Kamera scannen** (in der Scan-Leiste eines Warenblatts) die Kamera als Scanner: Produkt-Barcodes (EAN-13, EAN-8, UPC-A/E, Code 128) und die 2D-Etiketten von Lagerplätzen und GS1-Produkten (DataMatrix, QR). Jeder Code nimmt denselben Weg wie bei einem tippenden Scanner, und die Kamera bleibt für wiederholte Scans offen; sie nennt, wie viele Codes sie gelesen hat, und die letzte Zeile. Ein Barcode mit falscher Prüfziffer wurde *nicht sauber gelesen*: Scannen Sie erneut, es wird nichts gesendet. Ein GS1-Etikett setzt den Artikel und, wo der Artikel Chargen oder Verfall nachverfolgt, Charge und Verfallsdatum. Wie ein Lesen bestätigt wird (nichts, Vibration, Klick), ist eine Geräteeinstellung unter **Lager → Einrichtung → Lagereinstellungen → Scanner**. Startet die Kamera nicht, erlauben Sie DesKilo den Kamerazugriff in den Geräteeinstellungen; im Browser oder auf einem Desktop tippen Sie den Code oder nutzen einen Hardware-Scanner.
- **Einstellungen.** Ob gescannt wird, bestimmt die Funktion *Scanner* des Betriebs unter der Lagerverwaltung. Die längste Lücke zwischen zwei Tasten eines Scans (ein Mensch tippt langsamer als ein Scanner) und was einen Code beendet (Eingabe, Tab oder beides) gehören dem Gerät, unter **Lager → Einrichtung → Lagereinstellungen → Scanner**.

### Tags mit dem NFC des Telefons

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten einen NFC-Chip einem Artikel oder Lagerplatz zuordnen und Chips bei der Arbeit lesen – mit dem Telefon, das Sie ohnehin haben.

Ist die Funktion *Tags* eingeschaltet und liest Ihr Telefon NFC, lesen **Tags bearbeiten** auf der Seite eines Artikels und die Tag-Taste an jeder Zeile von **Lager → Einrichtung → Lagerplätze** einen Tag, und die Scan-Leiste eines Warenblatts zeigt **Tag lesen**. Auf einem Gerät ohne NFC (ein Desktop, die meisten Tablets, ein Telefon mit ausgeschaltetem NFC) fehlt die Taste: Nutzen Sie dort einen Scanner oder ein Handlesegerät.

- **Tag zuordnen.** Öffnen Sie die Tags eines Artikels oder Lagerplatzes, tippen Sie auf **Tag lesen** und halten Sie den Chip an die Rückseite des Telefons. Ein Lesevorgang ordnet einen Tag zu. Liest man denselben Chip nochmals, heißt es, er sei hier schon zugeordnet, und nichts Neues entsteht; ein Chip, der etwas anderem zugeordnet ist, wird abgelehnt und nennt, welchem. Ein Eigentümer kann mehrere Tags tragen. Der Server nimmt den Code in jeder Schreibweise und mit Leerzeichen, Doppelpunkten oder Bindestrichen.
- **Tag außer Betrieb nehmen**, der verloren, beschädigt oder ersetzt ist: Wählen Sie den Grund. Ein kürzlich außer Betrieb genommener Tag kann nicht sofort wieder zugeordnet werden (die Wartezeit ist eine Lagereinstellung), und ein Tag an einem Stück, das noch auf Lager ist, kann nicht außer Betrieb genommen werden.
- **Lesen in einem Warenblatt.** Ein Chip wird wie ein gescannter Code gelesen: Ein Platz-Tag setzt den aktuellen Platz, ein Artikel-Tag zählt den Artikel. Ein Chip, der in einem Blatt zweimal gelesen wird, wird ignoriert (*bereits gelesen*); ein Chip, der nichts bezeichnet, meldet *Unbekannter Tag*.
- **UHF-Etiketten** kann ein Telefon nicht lesen. Ein Artikel, der nur solche hat, sagt *nutzen Sie das RFID-Lesegerät*.
- Zuordnen braucht das Recht, das Lager zu verwalten; Lesen das Recht, es einzusehen.

### Kasse

**Zielgruppe:** Administrator:in · Inhaber

Sie bedienen Kundschaft an der Theke und möchten jeden Verkauf in Sekunden, nummeriert und bar abschließen.

Öffnen Sie **Kasse** im Verkaufsmenü (sie braucht die Funktion Kassenbons und das Recht, Rechnungen auszustellen). Die Artikel sind Tasten: ein Tipp bucht einen, ein weiterer Tipp einen mehr. Tippen Sie auf eine Zeile, um die **Verkaufte Menge** genau einzugeben, zum Beispiel 0,350 für Wiegeware (ein Komma wird als Punkt gelesen; die Menge muss über null liegen, mit höchstens sechs Dezimalstellen). Der Server bepreist den Warenkorb inklusive Steuer, und die Kasse zeigt **Zu zahlender Betrag**; auf dem Telefon wird nichts berechnet.

Drücken Sie **Bar kassieren** und geben Sie **Gegeben** ein (oder **Passend**). Weniger als der Gesamtbetrag wird abgelehnt, bevor etwas gesendet wird. Der Server nummeriert den Verkauf, und die Kasse nennt das Rückgeld; **Nächster Kunde** beginnt einen leeren Warenkorb. Derselbe Verkauf, zweimal gesendet, verkauft nie doppelt.

Wo Ihr Land die Kasse noch nicht erlaubt, nennt die Kasse den fehlenden Vorgang und bietet nichts an: nichts wird nummeriert und nichts kassiert. Eine Warenzeile braucht die Lagerverwaltung; eine Ablehnung des Servers erscheint in Worten.

Ein rückverfolgter Artikel nennt, woraus er entnommen wurde. Verkaufen Sie einen chargengeführten Artikel, ohne eine Charge zu wählen, entnimmt der Verkauf ihn den vorrätigen Chargen, die zuerst ablaufende zuerst und nie eine abgelaufene; unter der verkauften Zeile zeigt die Kasse den Code jeder Charge wie beim Wareneingang mit der entnommenen Menge, zum Beispiel **Charge SUP-A × 2 · Charge SUP-B × 1**, und jedes Stück mit seinem Tag. Nutzt das Unternehmen einen Scanner, scannen Sie den Tag eines Stücks, um dieses Stück zu buchen: Der Verkauf nimmt genau die gescannten Stücke, und dasselbe Stück zweimal wird abgelehnt. Diese Rückverfolgungs-IDs werden mit dem Beleg festgeschrieben: Eine spätere Änderung einer Charge oder eines Tags ändert einen bereits ausgestellten Beleg nie. Im Lager nennt die Rückverfolgung einer Charge oder eines Stücks den Beleg, mit dem es verkauft wurde. Die Kasse nimmt die Ware von ihrem Verkaufsort und von allen Orten darunter – dem Hauptlager `MAIN`, sofern Sie keinen anderen wählen: je Kasse beim Bearbeiten der Kasse oder für den ganzen Betrieb in der Einstellung *Ort, von dem die Kasse verkauft*. Von einem Ort daneben, etwa einem Lager, wird nicht verkauft.

Um die Charge selbst zu wählen, tippen Sie auf der Zeile auf **Charge wählen**: Die vorrätigen Chargen stehen mit ihrem Datum und dem Rest da, die zuerst ablaufende zuerst. Eine abgelaufene Charge wird gezeigt und kann nicht gewählt werden. **Die zuerst ablaufende (vom Bestand gewählt)** überlässt die Wahl wieder dem Bestand. Ein Artikel ohne Chargenverfolgung sagt, dass es keine Charge zu wählen gibt.

**Bestand auf den Tasten.** Ein Artikel, dessen Kasseneinstellung **Bestand an der Kasse anzeigen** an seiner Artikelgruppe oder am Artikel selbst eingeschaltet ist, zeigt auf seiner Taste, wie viele auf Lager sind, in seiner Lagereinheit (**12 auf Lager**). Die Zahl zählt die Orte des Betriebs, die Bestand führen, weder Verluste noch Ware unterwegs, und wird nach jedem Verkauf neu gelesen. Sie ist nur ein Hinweis: Die Kasse verkauft einen Artikel auch bei 0. Diese Funktion wird beantragt: Schalten Sie zuerst **Bestand auf den Kassentasten** im Bildschirm **Funktionen** ein.

#### Warenkorb

Der **Warenkorb** listet, was der Kunde kauft, in der Reihenfolge der Eingabe; leer sagt er *Tippen Sie auf einen Artikel, um einen Verkauf zu beginnen.* Tippen Sie auf eine Zeile, um ihre **Verkaufte Menge** zu ändern, oder nehmen Sie sie mit *… aus dem Warenkorb nehmen* heraus, solange sie nicht bezahlt ist. Der Server preist jede Zeile nach einer Änderung neu, und die Kasse zeigt den **Zu zahlender Betrag** mit Steuer.

**Kunden angeben** unter den Zeilen wählt das Mitglied, an das verkauft wird, nach seinem Namen; der Bon gehört dann ihm und druckt seinen Namen unter dem Datum, wie jede Kopie davon. **Kunde** ändert ihn, solange der Verkauf nicht bezahlt ist, und **Kein Kunde** nimmt ihn weg. Wo das Unternehmen bei jedem Verkauf einen Kunden angibt (die Theken-Einstellung **Verkäufe ohne genannten Kunden**), sagt die Kasse das, solange keiner angegeben ist, und lehnt die Zahlung ohne Kunden ab. Der nächste Kunde beginnt ohne. Solange die Kasse offline verkauft, behält ein Verkauf keinen Kunden.

**Notiz hinzufügen** unter den Zeilen schreibt die Notiz des Kunden zum Verkauf: bis zu 500 Zeichen, auf dem Bon unter der Zahlung gedruckt. Ändern Sie sie mit **Notiz auf dem Bon**, solange der Verkauf nicht bezahlt ist; leer gespeichert, verschwindet sie. Der nächste Kunde beginnt ohne Notiz. Solange die Kasse offline verkauft, behält ein Verkauf keine Notiz.

#### Schnelltasten

Jeder an der Theke verkaufte Artikel ist eine Taste, in der Farbe, die ihm seine Artikelgruppe gibt. Haben Artikel eine Kassenkategorie, zeigen Chips über den Tasten jeweils eine Kategorie; **Alle** zeigt alle Tasten. Ein Scanner tippt in **Code scannen**: ein gescannter Code bucht seinen Artikel wie ein Tippen, ein erneuter Scan fügt einen weiteren hinzu. Ein Code, der nichts bezeichnet, oder ein Artikel, der keine Taste ist, wird in Worten abgelehnt. Auf einem Telefon oder Tablet liest die Kamerataste neben dem Feld (**Mit der Kamera scannen**) Codes auf dieselbe Weise und bleibt für den nächsten offen; was die Kasse aus jedem Code macht, steht unter der Kamera. Startet die Kamera nicht, erlauben Sie DesKilo den Kamerazugriff in den Einstellungen des Geräts. Eine Kasse mit angeordneten Tasten zeigt die Tasten, die ihre Anordnung setzt; die Chips erscheinen bei einer Kasse ohne Anordnung.

#### Gewogene Ware

Ein nach Gewicht verkaufter Artikel fragt beim Tippen auf seine Taste nach dem **Gewicht in** kg (in der Einheit des Artikels): geben Sie das genaue Gewicht der Waage ein, zum Beispiel 0,350. Kein Gewicht oder ein Gewicht von 0 wird mit *Wiegen Sie diesen Artikel zuerst.* abgelehnt. Wird derselbe Artikel erneut gewogen, kommt genau dieses Gewicht zu seiner Zeile hinzu.

Um ihn **Nach Preis** zu verkaufen, wählen Sie diese Auswahl und geben im Feld **Gewünschter Betrag** den Betrag ein, zum Beispiel 5,00 Käse: die Kasse zeigt das genaue Gewicht, das er zum Preis des Artikels ergibt, bucht dieses Gewicht, und die Zeile behält *5,00 gewünscht*. Ergibt kein Gewicht den Betrag genau, nennt die Kasse den Betrag, den das Gewicht ergibt. Ein Betrag von 0 wird unter seinem Feld abgelehnt.

#### Bar kassieren

**Bar kassieren** fragt nach dem gegebenen Betrag (**Gegeben**); die angebotenen Scheine ergeben sich aus der Währung, und **Passend** nimmt den Gesamtbetrag. Weniger als der Gesamtbetrag wird abgelehnt, bevor etwas gesendet wird. Die Kasse nennt dann das Rückgeld, und **Nächster Kunde** beginnt einen leeren Warenkorb. Ist die Kartenzahlung eingerichtet, bezahlt **Mit Karte kassieren** denselben Warenkorb mit Karte.

### Rechnung bezahlen

**Zielgruppe:** Administrator:in · Inhaber

Ein Kunde bezahlt an der Kasse eine bereits ausgestellte Rechnung. Das ist kein neuer Verkauf: Die Rechnung wird um den gezahlten Betrag beglichen.

**Schritte**

1. Tippen Sie in **Kasse** auf **Rechnung bezahlen**.
2. Wählen Sie die **Rechnung**: Die Kasse listet die offenen, vom Kunden des Verkaufs, wenn einer genannt ist.
3. Geben Sie den gezahlten **Betrag** ein, höchstens den offenen Betrag, und wählen Sie **Bezahlt mit**.
4. Tippen Sie auf **Zahlung annehmen**: Die Kasse nennt den Beleg und was noch offen ist.

**Gut zu wissen**

- Eine Zahlung ist ein eigener Beleg und erhöht den Umsatz nicht: Der Tagesabschluss zählt sie in der Kasse, nicht bei den Verkäufen.
- Jede Teilzahlung hat ihren eigenen Beleg; die Rechnung ist bezahlt, sobald sie den offenen Betrag erreichen.
- Eine Barzahlung ist sofort bestätigt; eine andere Zahlung wartet wie jede Zahlung auf ihre Freigabe.
- In Frankreich wird die Zahlung im Journal als Zahlung erfasst, außerhalb der Umsatzsummen. In Deutschland signiert die TSE sie bei Kassenpflicht zuerst als Forderungsauflösung, mit dem Betrag je Zahlart und ohne Aufteilung nach Umsatzsteuer (die Steuer stand auf der Rechnung); der Beleg trägt die TSE-Werte und den QR-Code oder den Ausfall. Eine deutsche Kasse storniert eine solche Zahlung noch nicht.
- Um eine Zahlung rückgängig zu machen, öffnen Sie ihren Beleg unter **Kassenbelege** und tippen Sie auf **Diese Zahlung zurückbuchen**: Ihre Zahlungsmittel werden aus der Lade der offenen Kasse ausgezahlt, und der Betrag ist auf der Rechnung wieder fällig. Die jüngste Zahlung einer Rechnung wird zuerst zurückgebucht; aus der Buchhaltung wird nichts gelöscht.

### Den Beleg drucken und die Kassenlade öffnen

**Zielgruppe:** Administrator:in · Inhaber

Sie verkaufen an einer Theke mit einem Bondrucker in Ihrem Netz (80 oder 58 mm, ESC/POS), vielleicht mit einer daran angeschlossenen Kassenlade.

Schalten Sie **Bondrucker** ein (es braucht Kassensitzungen). Jedes Gerät einer Kasse stellt seinen eigenen Drucker ein: Tippen Sie nach einem Verkauf auf **Bondrucker einrichten** oder öffnen Sie **Bondrucker** und geben Sie die Adresse des Druckers in Ihrem Netz (Adresse des Druckers) und seinen Port ein (9100, sofern der Drucker nichts anderes sagt), die Papierbreite, den Zeichensatz, ob eine Kassenlade daran hängt und ob ein Verkauf von selbst, nach Rückfrage oder nur auf Wunsch druckt. **Testdruck** druckt eine Testseite.

Nach einem Barverkauf öffnet sich die Kassenlade. **Beleg drucken** druckt den Beleg; **Kopie drucken** druckt ihn erneut als **KOPIE 1**, **KOPIE 2** usw.: Eine Kopie wird gezählt und erhält nie eine neue Belegnummer. Die Taste **Schublade öffnen** eines Kassenlayouts öffnet die Lade außerhalb eines Verkaufs. Ist der Drucker nicht erreichbar, sagt die Kasse **Beleg nicht gedruckt — der Verkauf ist abgeschlossen. Erneut drucken oder den Beleg zeigen und teilen.**: Der Verkauf ist in jedem Fall abgeschlossen, und der Beleg kann gezeigt und geteilt werden. Im Browser wird nichts gedruckt: Drucken braucht die App.

Im Browser hat die Kasse keinen eigenen Drucker: **Beleg drucken** öffnet den Druckdialog des Browsers mit dem Beleg auf einer Seite in der Breite der Kassenrolle (80 oder 58 mm, aus **Bondrucker**), und **Kopie drucken** druckt ihn erneut als Kopie markiert, auf dieselbe Weise gezählt. Ein später geöffneter Beleg und der Tagesbericht bieten dasselbe. Die Kassenlade öffnet sich nicht aus dem Browser.

Bisher getestet: die Bytes gegen Referenzdateien und ein lokaler Empfänger. Noch kein Druckermodell wurde ausprobiert.

### Kasse öffnen, zählen und schließen

**Zielgruppe:** Administrator:in · Inhaber

Sie führen eine Kassenschublade und wollen am Tagesende wissen, dass das Geld darin stimmt.

Öffnen Sie **Kassen und Schubladen** im Verkaufsmenü (es braucht die Funktion Kassensitzungen und das Recht, Rechnungen auszustellen oder die Finanzen zu sehen). Jede Kasse des Betriebs steht mit ihrem Zustand in der Liste. Wer die Standorte verwaltet, legt mit **Kasse hinzufügen** eine Kasse an und kann sie umbenennen oder abschalten. Im Blatt einer Kasse legt **Scheine und Münzen dieser Kasse** fest, mit welchen sie gezählt wird; eine Schublade ohne 1- und 2-Cent-Münzen etwa listet diese nie auf. Eine Zählung mit einem Schein oder einer Münze, die die Kasse nicht führt, wird abgelehnt.

Eine neue Kasse wird im selben Blatt eingerichtet wie eine bestehende: ihr **Standort**, **Beleg nach einem Verkauf**, was ihre Lade öffnet und **Scheine und Münzen dieser Kasse**. Die ganze Kasse wird auf einmal gespeichert: Wird ein Teil abgelehnt, sagt das Blatt welcher, und an der Kasse ändert sich nichts. Eine Lade behält mindestens einen Schein oder eine Münze.

**Beleg nach einem Verkauf** im Blatt einer Kasse legt fest, was die Kasse nach einem Verkauf mit dem Beleg tut: **Drucken** druckt ihn von selbst auf dem Bondrucker der Kasse, **Zum Teilen öffnen** öffnet ihn zum Teilen, **Nichts von selbst** überlässt ihn dem Kassierer. **Wie der Bondrucker dieses Geräts eingestellt ist** folgt der Einstellung **Bondrucker** des Geräts. Was auch gewählt ist, der Kassierer kann den Beleg weiterhin drucken oder zeigen.

**Kassenlade öffnet über** im Blatt einer Kasse legt fest, was die Kassenlade öffnet, eine Wahl je Kasse, damit Drucker und Terminal nie dieselbe Lade öffnen: **Den Bondrucker** öffnet sie nach einem Barverkauf, **Das Kassenterminal** überlässt sie dem Terminal der Kasse und kein Drucker öffnet sie, **Nichts: sie wird von Hand geöffnet** öffnet sie durch nichts. **Wie der Drucker dieses Geräts eingestellt ist** überlässt es wie bisher der Einstellung **Bondrucker** des Geräts. Drucker und Terminal werden nur angeboten, wenn das Unternehmen sie nutzt. Die Taste **Schublade öffnen** sagt es, wenn die Lade der Kasse nicht an ihrem Drucker hängt.

**Terminal-Konsole** auf derselben Seite zeigt, was ein Kassenterminal gerade bucht: den neuesten offenen Verkauf des Unternehmens, Zeile für Zeile, mit dem Preis, der Steuer und der Summe, die Deskilo ihm gibt. Sie zeigt den Verkauf nur; dort wird nichts verkauft oder bezahlt. Ist auf keinem Terminal ein Verkauf offen, sagt sie das.

#### Kasse öffnen

Tippen Sie auf **Kasse öffnen**, geben Sie das **Wechselgeld in der Schublade** ein (oder, wenn Ihr Betrieb nach Stückelung zählt, die Anzahl jedes Scheins und jeder Münze, die die Kasse auflistet; eine Währung, deren Scheine die App nicht kennt, wird mit dem eingetippten Wert jedes Stücks gezählt) und bestätigen Sie. Eine Kasse hat jeweils eine offene Sitzung, und mit Kassensitzungen verkauft die Kasse nur auf einer offenen Sitzung: ohne offene Sitzung bietet sie **Kasse öffnen** statt des Verkaufs an.

**Einlage oder Entnahme** erfasst Bargeld, das in die Schublade gelegt oder entnommen wird, mit einem **Grund** aus der Liste Ihres Betriebs: angeboten werden nur die Gründe für diese Richtung, mit ihrem Namen. Eine Entnahme über dem Limit des Betriebs erfasst, wer ausgehende Zahlungen erfassen darf.

#### Zählen und schließen

**Zählen und schließen** fragt nach dem **Im Fach gezählten Bargeld** und dem, was **Zur Bank gebracht** wird. Zählt der Betrieb blind, wird das erwartete Bargeld vor dem Zählen nicht angezeigt; wer die Finanzen sehen darf, sieht es und beim Eintippen die Differenz.

#### Zähldifferenz

Eine Zählung, die vom erwarteten Bargeld abweicht, wird nur mit ihrem Grund geschlossen, den die Kasse erfragt: einem der Gründe des Betriebs für eine **Zähldifferenz**. Nach dem Schließen nennt die Kasse das Erwartete, das Gezählte und die Differenz. Unbeantwortete Kartenzahlungen stehen getrennt und zählen nie als Bargeld. Eine geschlossene Zählung ändert sich nie: Später gefundenes Geld wird mit **Einlage oder Entnahme** in der nächsten Sitzung der Kasse erfasst.

**Noch nicht gesendete Verkäufe**. Bargeld, das dieses Gerät in der Sitzung offline verkauft und noch nicht gesendet hat, steht nicht im erwarteten Bargeld. Das Schließen nennt, wie viele Verkäufe und wie viel Bargeld auf diesem Gerät warten und dass eine Differenz, die sie erklären, dieses Geld ist; **Jetzt senden** sendet sie und liest das erwartete Bargeld neu. Solange sie warten, schließt nur eine Leitung, mit **Trotzdem schließen: Die Verkäufe bleiben für eine Leitung auf diesem Gerät**. Das Schließen spricht nur von diesem Gerät: Ein anderes Gerät der Sitzung behält seine eigenen Verkäufe und sendet sie selbst.

**Bargeldgründe**. Die Gründe stehen unter **Stammdaten** › **Bargeldgründe**, wo sie bearbeitet, wer die Kassen einrichten darf. Jeder Betrieb hat **Wechselgeld**, **Ausgabe**, **Zählfehler** und **Sonstiges**, von der App in jeder Sprache benannt. **Grund hinzufügen** legt einen eigenen mit seinem **Namen** (wie Sie ihn tippen) an und mit dem, wofür er **Verwendet für** wird: **Einlage**, **Entnahme** oder eine **Zähldifferenz**. Ein Grund mit **Archiviert** wird nicht mehr angeboten; die mit ihm erfassten Bewegungen behalten ihn. Die Gründe, die ein Betrieb früher als eine Liste tippte, wurden einmal zu seinen Gründen, seine eigenen Wörter so, wie er sie tippte. Ist die Funktion **Bargeldgründe** aus, bietet die Kasse die Gründe weiter an, wie sie sind, und keiner wird bearbeitet. Ein Grund kann auch für einen **Geänderter Preis** oder eine **Abweichung bei der Bestandszählung** dienen: **Kulanz** und **Beschädigt** kommen für einen geänderten Preis, und **Zählfehler** und **Sonstiges** dienen auch der Bestandszählung. Ist **Gründe für Bestandszählungen** eingeschaltet, nennt eine abweichende Zählung einen davon unter **Grund** neben ihren Worten.

#### Tagesabschluss

**Tagesabschluss.** Wer die Finanzen sehen darf, öffnet **Tagesabschluss** in der Kassenschublade und tippt auf **Tag abschließen**, sobald jede Kasse geschlossen ist (eine noch offene Kasse wird genannt und verweigert den Abschluss). Die geschlossenen Sitzungen des Tages werden zu einem nummerierten Bericht: jede Sitzung mit Erwartetem, Gezähltem, Differenz und Grund, die Einnahmen nach Zahlungsart und Steuersatz, das ein- und entnommene Bargeld, die Erstattungen und der Bereich der Belegnummern. **Abgeschlossene Tage** listet die bereits erstellten Berichte; ein abgeschlossener Tag wird nie geändert. Das ist die eigene Aufzeichnung des Betriebs; den rechtlichen Inhalt, den ein Land vom Tagesabschluss verlangt, liefert ein eigenes Modul.

**Als A4 für die Buchhaltung speichern** speichert den Bericht als PDF auf einem A4-Blatt, auf jedem Gerät und gleich, worauf die Kasse druckt. In der Demo ist der Samstag der Vordertheke schon abgeschlossen: eröffnet mit 150,00, zwanzig Verkäufe (neunzehn bar, einer per Karte, deren Antwort verloren ging und aus dem Journal des Terminals gelesen wurde; zwei mit an der Waage gewogenen Bohnen, einer mit einem Rabatt, den eine vorgesetzte Person freigab), 12,40 Hafermilch aus der Schublade für ihre Rechnung bezahlt, und 952,14 gezählt gegen 952,64 erwartet; die fehlenden 0,50 sind mit **Coin dropped** geschlossen.

#### TSE (Deutschland)

In Deutschland ist ein Verkauf an der Kasse abgeschlossen, sobald eine TSE (technische Sicherheitseinrichtung) ihn signiert. Mit **TSE an der Kasse (Deutschland)** verbindet ein deutscher Betrieb seine Cloud-TSE von fiskaly SIGN DE: Die Kassenschublade bietet **Signatureinheit** an, wer die Standorte verwaltet, und nur der Inhaber verbindet sie. Der Inhaber gibt die **TSS-ID** ein, die fiskaly für die TSS anzeigt, wählt **Test** oder **Live** und gibt **API-Schlüssel**, **API-Geheimnis** und **Admin-PIN der TSS** einmal ein: Sie bleiben auf dem Server und werden nie wieder angezeigt. Beim erneuten Öffnen zeigt jedes Feld, dass es gesetzt ist; leer gelassen bleibt der gesetzte Wert. Wer sonst die Standorte verwaltet, sieht, ob die TSE verbunden ist, wie viele Kassen signieren und wie viele TSE-Ausfälle offen sind, und erfährt, dass nur der Inhaber sie verbindet.

Jeder Verkauf einer deutschen Kasse hat dann eine TSE-Transaktion ab seiner ersten Position: der erste Artikel im Warenkorb startet sie, jede Änderung des Warenkorbs aktualisiert dieselbe Transaktion, und die Zahlung beendet sie und signiert den Verkauf. Ist die Zahlung angefragt, wartet der Warenkorb auf die Antwort der TSE: um ihn zu ändern, wird die Zahlung des Verkaufs zuerst abgebrochen, und ein signierter Verkauf wird so abgeschlossen, wie er signiert wurde. Ein Verkauf, der vor der Zahlung aufgegeben wird (Warenkorb geleert oder für den nächsten Kunden verworfen), wird bei der TSE abgebrochen, und ein Verkauf, der beim Schließen der Kassensitzung noch offen ist, dann; was die TSE nicht erreichte, wird dort abgebrochen, sobald sie wieder antwortet. Hat die Kasse die TSE noch nicht erreicht, fragt sie sie ein weiteres Mal, bevor sie den Verkauf verweigert, nie in einer Schleife. Der Beleg druckt die TSE-Transaktion, ihren Start und ihr Ende, den Signaturzähler, die Signatur, die Seriennummer der TSE und die der Kasse sowie den QR-Code der TSE. Ist die TSE nicht erreichbar, ist der Verkauf trotzdem abgeschlossen, der Ausfall wird festgehalten, und der Beleg druckt **TSE-Ausfall: dieser Beleg ist nicht von der TSE signiert**. Eine Korrektur eines deutschen Verkaufs (eine Rückgabe oder ein Storno seiner Positionen) wird genauso signiert, als eigene Transaktion mit den Beträgen, die sie gutschreibt, negativ, und ihr Beleg druckt sie; ist die TSE nicht erreichbar, ist sie mit ihrem Ausfall abgeschlossen. Auch das Geld, das für eine Korrektur zurückgegeben wird, und Bargeld, das in die Schublade eingelegt oder ihr entnommen wird, werden signiert, jeweils als eigene Transaktion; ist die TSE nicht erreichbar, werden sie mit dem Ausfall erfasst. In der Demo ist die Kasse des Hauses in Leipzig eine deutsche Kasse: ein Becher, von der TSE signiert und zurückgenommen, auch die Rückgabe signiert, und ein zweiter, verkauft, während die TSE nicht erreichbar war.

**Inbetriebnahme.** Eine Kasse verkauft erst, wenn sie dort, wo sie steht, in Betrieb genommen ist. Die Bereitschaft der Kasse (die Checklisten-Schaltfläche an der Kasse) nennt unter **Inbetriebnahme**, was das Land verlangt: in Frankreich unter der Kassenpflicht das **Zertifikat oder Bescheinigung der App-Version** und die **Installationskennung der Kasse**; in Deutschland die **Zertifizierung der TSE** der verbundenen TSS, für jede Kasse die **Registrierung der Kasse als Client beim TSE-Anbieter** und eine **Live** verbundene TSE (eine Test-TSS nimmt nichts in Betrieb). Der Inhaber erfasst jeden Nachweis mit **Nachweis erfassen**: seine Referenz, die App-Version, die er abdeckt, wo er eine abdeckt, und wahlweise bis wann er gilt. Ein Nachweis für eine andere Version, einen anderen Standort oder eine andere TSS, oder einer, dessen Datum vorbei ist, zählt nicht mehr. Ohne ihn kann der Inhaber eine **Befreiung erteilen**, mit ihrer **Grundlage** und dem Tag, an dem sie **Läuft ab am**, beides Pflicht; die Bereitschaft sagt dann **Befreit bis** zu diesem Tag, danach ist die Kasse wieder nicht in Betrieb genommen. Die Inbetriebnahme wird beim Öffnen einer Kasse und vor der Nummerierung jedes Verkaufs erneut geprüft. Ein Kassierer sieht den Stand und seine Daten; die Nachweise, die Grundlage der Befreiung und der Grund eines Ausfalls werden dem Inhaber und wer die Standorte verwaltet gezeigt. In Deutschland verkauft eine Kasse, deren TSE nicht antwortet, weiter; jeder Beleg druckt den TSE-Ausfall und seit wann er besteht. Ist der Ausfall älter, als **Die Kasse verkauft ohne ihre TSE weiter für** erlaubt (eine Einstellung der Kasse, standardmäßig 48 Stunden: ein Produktstandard, keine gesetzliche Schwelle, von einer Steuerberatung zu bestätigen), werden neue Verkäufe abgelehnt, bis die TSE antwortet oder der Inhaber **Verkauf wieder öffnen** wählt und eine **Begründung** angibt, die den Verkauf für einen weiteren Zeitraum öffnet. Standardmäßig warnt die Inbetriebnahme nur: Eine nicht in Betrieb genommene Kasse öffnet und verkauft weiter unter einem Hinweis, was fehlt, jede Sitzung und jeder Beleg hält es fest, und auch die Frist bei TSE-Ausfall warnt nur. Der Inhaber stellt **Inbetriebnahme der Kassen** mit **Modus der Inbetriebnahme ändern** auf **Durchsetzen**, was erst angenommen wird, wenn die Nachweise oder eine Befreiung vorliegen; dann gelten die Ablehnungen oben.

#### Steuerexport und Mitteilungsbogen (Deutschland)

Mit **TSE an der Kasse (Deutschland)** findet, wer die Daten exportieren darf (der Inhaber und die Buchhaltung), auf der Kassenseite **Steuerexport**. Wählen Sie den Zeitraum **Von** und **Bis**, fügen Sie mit **Export des TSE-Anbieters beifügen** den Export Ihres TSE-Anbieters bei, wenn Sie ihn heruntergeladen haben, und drücken Sie **Exportieren**: Die App schreibt die Kassendaten im Format der Finanzverwaltung (DSFinV-K) als eine Datei zum Speichern, mit den Stammdaten, jedem Beleg mit seinen Positionen, Zahlungen und TSE-Werten, den Ein- und Auszahlungen, den Erstattungen und den Tagesabschlüssen. Jeder Datensatz wird in der DSFinV-K-Version des Tages seiner Aufzeichnung geschrieben: 2.4 bis zum 31. Dezember 2028, danach 3.0; ein Zeitraum über diesen Tag hinweg ergibt einen Ordner je Version. Der Export des Anbieters wird unverändert beigefügt. Jeder Export wird mit Person, Zeitraum und Prüfsumme festgehalten; derselbe Zeitraum ergibt erneut dieselben Bytes, und die App sagt es. Ein Zeitraum mit einer noch offenen Kassensitzung wird abgelehnt: **Schließen Sie zuerst jede Kasse**.

**Mitteilungsbogen** zeigt, was das Unternehmen dem Finanzamt für jede Kasse und jede TSE mitteilt (§ 146a Abs. 4 AO): die Kasse, Seriennummer und Art der TSE und wann sie in und außer Gebrauch kamen, aus den gespeicherten Daten. Die Mitteilung machen Sie selbst über ELSTER; die App übermittelt nichts, kopieren Sie die Übersicht mit **Kopieren**. Die Verfahrensdokumentation der Kasse liegt in den Dokumenten des Repositorys (docs/domain/de-verfahrensdokumentation-kasse.md).

### Das Kassenjournal führen (Frankreich)

**Zielgruppe:** Administrator:in · Inhaber

Ein französisches Unternehmen mit Pflicht zur sicheren Kasse hält jeden Kassensatz unveränderbar, verkettet und je Zeitraum abgeschlossen (Art. 286 I 3° bis CGI).

Schalten Sie **Kassenjournal (Frankreich)** unter Funktionen ein; es wird nur in Frankreich angeboten, mit Kassensitzungen. Ab dann wird jeder Verkauf, jede Korrektur, jeder Nachdruck (als Duplikat mit seiner Nummer), jedes Öffnen oder Schließen der Kasse, jede Bareinlage oder -entnahme, jede Änderung einer Kasse oder einer Kasseneinstellung und jeder Tagesabschluss einmal ins Journal geschrieben. Jeder Eintrag ist mit dem vorigen verkettet und mit dem Schlüssel des Unternehmens signiert, und niemand kann ihn ändern oder löschen, auch nicht der Inhaber. Die fortlaufenden Summen jeder Kasse wachsen nur. Solange ein französisches Unternehmen eine Kassenpflicht erklärt, verkauft, zählt und schließt seine Kasse nur mit eingeschaltetem Journal; ohne es sagt die Kasse, wo es einzuschalten ist.

Wer die Finanzen sehen darf, öffnet **Kassenjournal** in der Kassenlade. Der erste Knopf schließt den letzten Monat ab, der zweite das letzte Jahr: ein Zeitraum wird einmal abgeschlossen, nach seinem Ende, und nur wenn jeder seiner Einträge signiert ist (die Signaturen kommen in ein bis zwei Minuten). Jeder abgeschlossene Zeitraum wird aufgeführt; **Archiv speichern** bewahrt ihn als Datei auf, die das Unternehmen behält. **Ein Archiv prüfen** liest ein aufbewahrtes Archiv wieder ein und sagt, ob jeder Eintrag noch mit dem vorigen verkettet ist und jede Signatur mit dem öffentlichen Schlüssel des Unternehmens gilt: ein entfernter, geänderter oder verschobener Eintrag wird gefunden.

Ein Monat wird abgeschlossen, sobald jede seiner Kassensitzungen geschlossen und in einem Tagesabschluss ist, ein Geschäftsjahr, sobald jeder seiner Monate abgeschlossen ist. Das Geschäftsjahr läuft zwölf Monate ab dem **Monat, in dem das Geschäftsjahr beginnt** (eine Einstellung der Kasse, standardmäßig Januar) und trägt den Namen des Jahres, in dem es beginnt; ein Jahr, das sich mit einem abgeschlossenen überschneidet, wird abgelehnt. Ein Abschluss hält fest, was sein Zeitraum enthält, Kasse für Kasse: Ein Eintrag, der nach dem Ende des Zeitraums und vor seinem Abschluss geschrieben wurde (ein späterer Tagesabschluss, eine geänderte Einstellung), kommt nur als Nachweis ins Archiv, damit die Kette den Abschluss erreicht, und zählt nie in den Summen des Zeitraums. Das Archiv enthält jeden öffentlichen Schlüssel, den das Unternehmen verwendet hat, und eine Anleitung auf Französisch, es ohne die App zu prüfen. **Ein Archiv prüfen** sagt dann getrennt, ob es ein steuerlicher Nachweis ist: Der Abschluss ist signiert, jeder Eintrag mit einem Schlüssel des Unternehmens signiert, und Einträge und Summen sind genau die, die der Abschluss nennt. Eine Zahlung einer Rechnung an der Kasse wird als Zahlung journalisiert: verkettet und signiert wie jeder Eintrag, nie als Verkauf gezählt.

Das deckt das Journal ab: die technischen Bedingungen einer unveränderbaren Kasse. Es ist keine Zertifizierung: für diese Software besteht kein Zertifikat (NF 525 oder gleichwertig), und die Bereitschaft der Kasse sagt es. In der Demo schließt das Referenzunternehmen den letzten Monat seiner Theke ab und prüft das Archiv.

### Die Tasten der Kasse in Kategorien gruppieren

**Zielgruppe:** Administrator:in · Inhaber

Sie verkaufen viele Artikel an der Theke und möchten, dass die Kasse sie unter wenigen Chips zeigt — Kaffee, Frisch, Geschenke — in der Reihenfolge, die Sie wählen.

Die Kasse gruppiert ihre Tasten unter Chips, einem je **Kassenkategorie**, in der Reihenfolge der Liste Ihres Betriebs; **Alle** zeigt jede Taste. Eine Gruppe wählt ihre Kategorie in ihrem Blatt (**Kassenkategorie**), und ein Artikel ohne eigene zeigt die seiner Gruppe. Gewählt werden kann nur eine Kategorie der Liste, nie ein getipptes Wort: zwei Schreibweisen desselben Worts sind immer ein Chip.

Schalten Sie **Kassenkategorien** ein (das braucht Kassensitzungen) und öffnen Sie **Stammdaten** › **Kassenkategorien**, wo bearbeitet, wer die Kassen einrichten darf. **Kategorie hinzufügen** legt eine mit ihrem **Name** an; eine andere aktive Kategorie gleichen Namens wird abgelehnt. Die Pfeile schieben eine Kategorie nach oben oder unten: das ist die Reihenfolge der Chips an der Kasse. Eine **Archiviert** markierte Kategorie wird nicht mehr angeboten; die Gruppen und Artikel, die sie tragen, behalten sie, und ihr Chip bleibt, solange eine Taste sie trägt. Die Kategorien, die ein Betrieb bisher an Gruppen und Artikeln tippte, wurden einmal zu seiner Liste: Schreibweisen, die sich nur in Groß- und Kleinschreibung oder Leerzeichen unterschieden, wurden eine Kategorie, benannt wie am häufigsten geschrieben. Ist die Funktion aus, nutzen die Kasse und das Gruppenblatt die Liste, wie sie ist, und keine wird bearbeitet.

### Ihre Kasse gestalten

**Zielgruppe:** Administrator:in · Inhaber

Sie verkaufen an einer Theke und möchten, dass die Kasse zu Ihrem Verkauf passt: große Tasten für gewogenes Brot, Kategorieseiten für eine Bar, zuerst ein Scanfeld für einen Baumarkt.

Schalten Sie **Kassenlayouts** ein (setzt Kassensitzungen voraus). In **Kassen und Schubladen** drückt jemand, der die Kassen gestalten darf (standardmäßig Inhaber und Administratoren), die Layout-Schaltfläche einer Kasse. Eine Kasse ohne Layout beginnt mit einer Vorlage: **Einzelhandel**, **Bäckerei und Wiegeware**, **Café und Bar**, **Studiotheke** oder **Baumarkt und Katalog**.

Das Layout hat ein Raster für jede Breite, in der die Kasse benutzt wird: **Telefonbreite**, **Tabletbreite** und **Desktopbreite**. **Element hinzufügen** setzt eine Artikeltaste, eine Funktionstaste (etwa **Bar kassieren** oder **Nächster Kunde**), einen Ziffernblock, einen Rechner, den Warenkorb, Summe und Rückgeld oder ein anderes Werkzeug an den ersten freien Platz, an den es passt. Tippen Sie ein Element an, um es auszuwählen; die Schaltflächen unter dem Raster verschieben es und machen es Schritt für Schritt breiter, schmaler, höher oder niedriger. Ein Schritt, der das Raster verlassen, auf einem anderen Element liegen oder ein Werkzeug zu klein machen würde, wird nicht angeboten.

Die Ausrichtungstaste neben den Größen wechselt zwischen dem Raster **Quer** und **Hoch**: Telefon und Tablet werden in beiden Ausrichtungen angeordnet, der Arbeitsplatz nur quer. Eine Größe, die noch nicht anders herum angeordnet ist, beginnt mit ihrem üblichen Raster, gedreht, und wird gespeichert, sobald Sie es ändern; bis dahin zeigt eine so gehaltene Kasse wie bisher das übliche Raster. Eine hoch oder quer gehaltene Kasse zeigt das passende Raster, wo die Seite eines hat.

**Speichern** behält einen Entwurf; **An die Kasse veröffentlichen** macht ihn zum Layout der Kasse. Ein Layout, das während eines offenen Verkaufs veröffentlicht wird, ändert diesen Verkauf nicht: Sobald der Warenkorb leer ist, bietet die Kasse **Neues Layout laden** an und zeigt das neue Layout, wenn Sie darauf tippen. Hat jemand anderes das Layout geändert, seit Sie es geöffnet haben, wird das Speichern mit **Jemand hat dieses Layout geändert; laden Sie es neu.** abgelehnt. Ein Layout, das der Server nicht annehmen kann, wird mit seinem ersten Problem abgelehnt. Eine Kasse ohne veröffentlichtes Layout behält die Tasten, die sie aus Ihren Artikeln erzeugt. Ein Layout ohne Artikel- und ohne Kategorietaste verkauft nichts: Die Kasse und ihr Gerät behalten die Tasten, die sie aus Ihren Artikeln bilden, und der Editor sagt es, bevor Sie es veröffentlichen.

Ein Kassenterminal zeigt höchstens 6 Seiten eines Layouts und 24 Tasten je Seite. Im Editor einer Kasse mit Terminal sagt ein größeres Layout das: Das Terminal behält sein bisheriges Layout, bis das veröffentlichte passt.

An der Kasse wirken die Tasten so, wie Sie sie platziert haben. Der **Ziffernblock** tippt eine Menge im Dezimalzeichen Ihrer Sprache (1,5); die nächste Artikeltaste verkauft diese Menge, und ein gewogener Artikel nimmt sie als Gewicht, statt danach zu fragen. **Menge ×** setzt die getippte Menge stattdessen auf die letzte Zeile. Der **Rechner** rechnet genau, und **Auf die gewählte Zeile** macht sein Ergebnis zur Menge dieser Zeile: der Zeile, die Sie im Warenkorb berührt haben, sonst der letzten. Wer einen Preis ändern darf, bekommt mit **Als Preis übernehmen** das Ergebnis als Preis der Zeile angeboten und wird nach dem Grund gefragt. Der Block tippt in das Feld mit dem Fokus (einen Barcode in das Scanfeld), und ein Gewicht, ein Preis oder das übergebene Bargeld bekommen denselben Block in ihrem Fenster. Eine **Kategorietaste** öffnet die Seite, die sie nennt.

**Auf eine andere Kasse kopieren** speichert das Layout als Entwurf einer anderen Kasse, um es dort zu veröffentlichen. **Auf die erzeugten Tasten zurücksetzen** entfernt nach Ihrer Bestätigung Layout und Entwurf dieser Kasse: Die Kasse nutzt wieder die Tasten, die sie aus Ihren Artikeln erzeugt. In der Demo zeigt die **Bakery counter** die Bäckerei-Vorlage mit Ziffernblock und Rechner.

**Preis ändern** ändert den Preis der letzten Zeile: Geben Sie den neuen Preis (oder vorher auf dem Ziffernblock) und einen **Grund** ein, den der Beleg neben dem Preis des Artikels festhält. Dafür braucht es das Recht **Preis an der Kasse ändern** (standardmäßig Inhaber und Administratoren); ohne es sagt die Kasse das, und die Zeile bleibt beim Preis des Artikels. **Rabatt auf eine Zeile** zieht einen Prozentsatz vom Artikelpreis der letzten Zeile ab, höchstens **Größter Rabatt an der Kasse** (standardmäßig 0, also kein Rabatt an der Kasse); ein größerer Rabatt wird mit der Grenze abgelehnt. Eine Zeile nimmt einen Rabatt oder einen geänderten Preis, nicht beides. Ein Verkauf, den die Kasse nach dem Offline-Verkauf sendet, behält seinen Preis innerhalb der Offline-Preistoleranz. Die Gründe Ihres Betriebs für einen geänderten Preis werden über dem Grund angeboten: Tippen Sie einen an, wird sein Name zu den Worten, die Sie noch ändern können; der Beleg behält beides.

Ein Rabatt über **Größter Rabatt an der Kasse** braucht jemanden mit dem Recht **Rabatt über der Grenze an der Kasse freigeben** (standardmäßig Inhaber und Administratoren). Eine Kassenkraft mit diesem Recht gibt den Rabatt; jede andere tippt unter der Ablehnung auf **Vorgesetzte Person fragen**, wählt jemanden mit dem Recht, und diese Person gibt ihre PIN ein. Der Rabatt gilt dann für diesen Verkauf, diesen Artikel und höchstens diesen Prozentsatz, und die Zeile nennt, wer ihn freigegeben hat. Eine falsche PIN wird abgelehnt und die Zeile behält ihren Preis; nach zu vielen falschen PINs warten die Freigaben dieser Person, wie bei einem Badge; ein Verkauf, der sich inzwischen geändert hat, wird erneut gefragt.

**Letzten Beleg nachdrucken** zeigt den Beleg des letzten Verkaufs erneut, gekennzeichnet als **KOPIE 1**, **KOPIE 2** usw. Eine Kopie erhält nie eine neue Belegnummer, und jede gedruckte Kopie wird gezählt.

**Pfandrückgabe** nimmt das Pfand des zuletzt erfassten Artikels zurück (etwa die Flaschen eines Wasserkastens): Geben Sie vorher die Anzahl auf dem Ziffernblock ein, sonst wird eines genommen. Das Pfand wird vom Verkauf abgezogen und steht als **Pfand zurückgenommen** auf dem Beleg; es kommt mit dem Verkauf zurück in den Bestand. Dafür braucht es das Recht **Preis an der Kasse ändern**, offline geht es nicht, ein nach Charge oder Etikett verfolgtes Pfand wird nicht an der Kasse zurückgenommen, und ein Verkauf, dessen Summe nicht über null läge, wird nicht abgeschlossen (zahlen Sie das Pfand dann aus der Kassenlade aus).

#### Das Raster

Jedes Element liegt auf dem Raster der darüber gewählten Breite. Drücken Sie lange auf ein Element und ziehen Sie es an eine andere Stelle (mit der Maus: drücken und ziehen): Ein Umriss zeigt, wo es landet, rot dort, wo es nicht hin kann, und lassen Sie es dort los, kehrt es an seinen Platz zurück. Der Griff an der Ecke des ausgewählten Elements macht es größer oder kleiner. Die Schaltflächen unter dem Raster tun dasselbe Schritt für Schritt, und mit der Tastatur verschieben die Pfeiltasten das ausgewählte Element, Umschalt mit einer Pfeiltaste ändert seine Größe. Ein Element verlässt nie das Raster, liegt nie auf einem anderen und wird nie kleiner, als sein Werkzeug braucht.

#### Die Elemente zum Hinzufügen

**Element hinzufügen** zeigt alles, was eine Kasse anzeigen kann: Artikeltasten, Kategorietasten, Funktionstasten, Ziffernblock, Rechner, Scanfeld, Warenkorb, Summe und Rückgeld, vorgeschlagene Scheine sowie Kunde und Notiz. Eine Artikeltaste fragt, welchen Artikel sie verkauft; eine Funktionstaste fragt, welche Funktion sie ausführt.

An der Kasse folgen diese Elemente dem Verkauf. **Summe und Rückgeld** zeigt den zu zahlenden Betrag und, sobald ein Verkauf bar bezahlt ist, das Rückgeld. Der Warenkorb zeigt, wie viele Positionen der Verkauf hat und was sie ergeben; die Positionen ändern Sie im Warenkorb neben den Tasten. **Vorgeschlagene Scheine** bietet die Scheine an, die ein Kunde geben kann: Tippen Sie auf einen, wird der Verkauf damit bar bezahlt, und die Kasse nennt das Rückgeld. Das Scanfeld sitzt in seinem Element; ein Layout ohne dieses behält das Scanfeld über den Tasten.

**Studiokarten** zeigt eine Taste für jede Karte, Probestunde oder Einzelstunde, die der Betrieb an der Kasse verkauft, wenn die Funktion **Sitzungskarten** eingeschaltet ist. Ein Produkt erscheint erst, wenn es den Artikel nennt, als den es **An der Kasse verkauft als** wird (Stammdaten › Karten und Mitgliedschaften). Ein Tippen bucht es wie einen Artikel; wählen Sie zuerst den Kunden, denn die Karte gehört ihm, sobald der Verkauf bezahlt ist.

#### Vorschau

Die Vorschau zeigt die Seite in der gewählten Breite so, wie die Kasse sie anordnet, in den Proportionen der Kasse, und reagiert auf kein Tippen. Auf einem breiten Bildschirm steht sie neben dem Raster; auf einem Telefon öffnet **Vorschau anzeigen** sie unter dem Raster.

### Wenn die Kasse offline ist

**Zielgruppe:** Administrator:in · Inhaber

Sie verkaufen an der Kasse und die Verbindung geht verloren: Sie möchten weiter verkaufen und sicher sein, dass nichts verloren geht oder doppelt gezählt wird.

Schalten Sie **Offline verkaufen, nur bar** ein (die Funktion Kassensitzungen wird vorausgesetzt). Bekommt ein Aufruf an den Server keine Antwort, meldet die Kasse **Offline – nur Barzahlung. Die Verkäufe bleiben auf diesem Gerät und werden gesendet, sobald die Verbindung wieder da ist.** und verkauft weiter, nur gegen Bargeld, zu den Preisen, die sie zuletzt online kannte; ein Artikel ohne Preis auf dem Gerät wird nicht verkauft. Jeder Verkauf bleibt auf dem Gerät unter der nächsten Nummer seiner Kassensitzung; der Beleg trägt **Offline erfasst** mit dieser Nummer und **Nicht signiert. Der Beleg wird an den Server gesendet, sobald die Verbindung wieder da ist.** – eine Belegnummer erhält er erst, wenn der Server ihn empfangen hat.

Die Kasse sucht ihre Verbindung von selbst wieder, **Verbindung jetzt suchen** tut es sofort. Ist die Verbindung zurück, werden die Verkäufe der Reihe nach gesendet, jeder unter der Nummer, mit der er entstand; ein bereits empfangener Verkauf wird also nie doppelt gezählt. Die Kasse sagt dann, wie viele erfasst wurden und, für jeden vom Server abgelehnten Verkauf, warum (zum Beispiel: der Preis hat sich stärker geändert als erlaubt, oder der Artikel wird nicht mehr verkauft); das Bargeld eines abgelehnten Verkaufs bleibt in der Kassenzählung. Wurde die Sitzung inzwischen geschlossen, sagt die Kasse: „Die Sitzung wurde geschlossen: Diese Verkäufe bleiben für eine Leitung auf dem Gerät.“ Die Verkäufe bleiben auf dem Gerät, bis eine Leitung sie bearbeitet hat.

Drei Einstellungen des Betriebs begrenzen, was angenommen wird: **Die Kasse darf ohne Verbindung verkaufen für**, **Verkäufe ohne Verbindung je Kassensitzung höchstens** und **Der Preis eines Verkaufs ohne Verbindung darf abweichen um**. Sind die Offline-Daten des Geräts nicht lesbar, wird offline nichts verkauft, und die Kasse sagt, warum. Daten einer neueren Version der App warten, bis die App aktualisiert ist: Nichts wird verworfen. Hat der Speicher des Geräts nicht geantwortet, versucht **Erneut lesen** es noch einmal. Lesbare, aber nicht stimmige Daten repariert eine Leitung mit **Offline-Daten reparieren**: Jeder unterscheidbare Verkauf bleibt einmal erhalten und wird gesendet, zwei verschiedene Verkäufe unter einer Nummer werden zurückgehalten. Gar nicht lesbare Daten verwirft eine Leitung mit **Offline-Daten verwerfen**, nach einer Warnung: Die Verkäufe darin werden nicht gesendet. Vor einer Reparatur oder einem Verwerfen werden die Daten so, wie sie waren, mit der entscheidenden Person auf dem Gerät beiseitegelegt; ist dafür kein Platz, wird nichts verworfen. Reparieren oder verwerfen kann nur, wer die Kassen gestalten darf; eine Kassenkraft erfährt, dass eine Leitung entscheidet.

### Belege und Kartenantworten an der Kasse

**Zielgruppe:** Administrator:in · Inhaber

Sie kassieren am Tresen mit Karte oder müssen einen Verkauf nachträglich korrigieren und möchten sehen, was die Kasse erstellt hat und was noch wartet.

**Mit Karte kassieren** fragt das Terminal nach dem Gesamtbetrag; die Antwort des Terminals entscheidet den Verkauf: **Angenommen** schließt ihn ab, **Abgelehnt** lässt den Warenkorb anders bezahlen, und bei **Keine Antwort** bleibt der Verkauf unter **Warten auf eine Kartenantwort** in den **Kassenbelegen** (über **Belege** an der Kasse), wo die Karte nie erneut angefragt wird. Wer die Finanzen sehen darf, erfasst, was das Terminal gezeigt hat, und der Verkauf wird einmal abgeschlossen.

 Die **Kassenbelege** listen, was die Kasse erstellt hat. **Diesen Verkauf korrigieren** stellt eine Korrektur als neuen Beleg aus, der das Original nennt, für die Menge jeder genannten Zeile (höchstens, was die Zeile noch hat) mit einem **Grund**. **Geld zurückgeben** zahlt den Betrag einer Korrektur zurück (höchstens, was sie gutschreibt), die zurückgenommene Ware wird dazu erfasst; nichts wird zweimal zurückgegeben.

### Etikettierte Stücke an der Kasse

**Zielgruppe:** Administrator:in · Inhaber

Sie verkaufen Waren mit einem Etikett, eines pro Stück oder eines pro Charge, und möchten, dass die Kasse sie über ihr Etikett bucht und genauso zurücknimmt.

- **Ein Stück über sein Etikett.** An der Kasse bucht das Etikett eines Stücks genau dieses Stück: eine Zeile seines Artikels, die es nennt. Ein zweites Stück desselben Artikels kommt auf dieselbe Zeile. Dasselbe Etikett zweimal gelesen wird abgelehnt, denn ein Stück wird einmal verkauft. Ist der Verkauf bezahlt, verlässt das Stück das Lager als verkauft. Ein Stück, das nicht im Lager ist oder das eine andere Kasse zuerst verkauft hat, wird abgelehnt, und die Kasse sagt es.
- **Eine Charge über ihr Etikett.** Ist *Etiketten an der Kasse* eingeschaltet (Einstellungen → Funktionen, unter den Kassensitzungen), bucht das Etikett einer Charge einen Artikel aus dieser Charge; jedes weitere Lesen fügt der Zeile einen hinzu.
- **Das NFC des Telefons.** Ist *Etiketten an der Kasse* eingeschaltet und nutzt der Betrieb Etiketten, sitzt der NFC-Leser des Telefons neben dem Scanfeld. Ein gelesenes Etikett geht dorthin, wo ein gescannter Code hingeht.
- **Ein Stück zurücknehmen.** Nach einer Korrektur zeigt **Zurücknehmen** die Etiketten der Stücke, die die Zeile verkauft hat. Kreuzen Sie die zurückgekommenen Stücke an: Es kommen so viele zurück, wie Sie ankreuzen, und jedes Stück kommt einmal zurück. Ein nie verkauftes oder schon zurückgekommenes Stück wird mit seinem Etikett abgelehnt. Ein zurückgekommenes und erneut verkauftes Stück gehört zum neuen Verkauf.
- Verkaufen und Zurücknehmen über das Etikett funktioniert mit und ohne *Etiketten an der Kasse*: Ein stückweise verfolgter Artikel wird anders nicht verkauft.

### RFID-Tags: eines pro Charge oder eines pro Stück

**Zielgruppe:** Administrator:in · Inhaber

Sie entscheiden, ob ein Tag an einem Artikel eine Charge oder ein einzelnes Stück bezeichnet und was ein Massenlesen zählt.

Mit der Funktion *Tags* hat ein Artikel einen **Tag-Modus**, der an seiner Gruppe steht und beim Artikel bleibt, solange er keinen eigenen Wert hat. Öffnen Sie die Gruppeneinstellungen eines Artikels (**Gruppe ändern** auf seiner Seite unter **Lager → Artikel**) und lesen Sie **Etikett an diesem Artikel**: Es sagt, woher der Wert kommt (*Von Drinks seit 3. Dez.* oder *Eigener Wert*), lässt dem Artikel einen eigenen Wert geben, und **Wert der Gruppe verwenden** gibt ihn zurück.

- **Keine Tags.** Der Artikel trägt kein Tag.
- **Ein Tag pro Charge.** Ein Tag bezeichnet eine Charge oder eine Verpackung: eine Kiste, einen Eimer, einen Karton. Beim Lesen zählt eine Charge, nie ein Stück.
- **Ein Tag pro Stück.** Ein Tag bezeichnet ein Stück; der Artikel muss dafür stückweise geführt werden. Unter **Tags** des Artikels listet **Einzeln etikettierte Stücke (n)** jedes Stück mit seinem Tag.

- Ein Massenlesen zählt Stücke nur bei Artikeln mit einem Tag pro Stück. Bei einem Artikel mit einem Tag pro Charge zählt es Chargen und zeigt die erfasste Menge der Charge neben der Zählung, nie als gezählte Zahl.
- Der Modus eines Artikels, der schon Tags hat, ändert sich erst, wenn die Tags zurückgegeben sind oder der Bestand null ist; eine Änderung der Gruppe überspringt den Artikel dann und führt ihn als beibehalten auf. Ein Tag an einem Lagerplatz bezeichnet immer genau einen Platz.
- Ein Tag-Code ist ein UHF-Etikett (EPC; ein SGTIN-96 liest der Server als GTIN und Seriennummer) oder ein NFC-Chip, in Großbuchstaben-Hex gespeichert und im Betrieb über Artikel, Stücke und Plätze eindeutig. Zum Binden und Zurückgeben braucht es das Recht, das Lager zu verwalten, zum Lesen das Recht, es zu sehen.

### Packeinheiten

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten, dass Ware in der Palette oder dem Karton reist, in dem sie ankam, oder in eigenen Kisten, und trotzdem wissen, wo jede Charge und jedes Stück ist.

Mit der Funktion *Packeinheiten* öffnen Sie **Lager → Einrichtung → Packeinheiten**. Eine Einheit hat einen eigenen Code (und das Etikett des Lieferanten, wenn sie auf einer etikettierten Palette kam), eine Art (Palette, Karton, Kiste, Schachtel), einen Ort und einen Inhalt: Artikel mit Charge, Menge und Stücken. Die Liste zeigt die offenen Einheiten, an einem Ort oder überall.

- **Einheit anlegen.** Drücken Sie *Einheit anlegen*: Code, Art, Ort und Inhalt. Eine Einheit beansprucht nur **losen** Bestand an diesem Ort (was der Ort hält minus dem, was andere Einheiten dort schon halten); mehr zu verlangen wird abgelehnt, mit der losen Menge.
- **Bewegen.** *Bewegen* bringt den ganzen Inhalt in einer Anfrage an einen anderen Ort: jede Charge und jedes Stück behält seine Spur. Hat jemand die Einheit seit Ihrem Lesen bewegt oder ausgepackt, wird die Bewegung abgelehnt und Sie lesen neu.
- **Auspacken.** *Auspacken* lässt den Inhalt, wo er ist, lose; die Einheit ist nicht mehr offen.
- **In Kisten umpacken.** *In Kisten umpacken* nimmt eine Menge aus einer Einheit und legt sie in eigene Kisten (Anzahl Kisten, Menge je Kiste). Was hineinkommt, ist genau, was herauskam: der Bestand ändert sich nie, und eine Charge ist über das Umpacken auf beiden Seiten zu finden. Umgepackt wird an einem Ort; die neuen Kisten bewegen Sie danach.

- Ware, die in einer Einheit gepackt ist, kann nicht lose entnommen werden: der Server lehnt ab und nennt die Einheit. Bewegen oder packen Sie die Einheit zuerst aus.
- Wie ein Artikel verfolgt wird, wählen Sie je Artikel (oder erben ihn von der Gruppe): nicht verfolgt, nach Charge (mit Ablaufdatum, wo gesetzt) oder je Stück (ein Etikett pro Stück).

### Der Verfallsbericht

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten zu einem gewählten Datum wissen, was im Bestand abgelaufen ist und was bald abläuft, und es drucken.

Mit der Funktion *Verfallsbericht* öffnen Sie **Lager → Berichte → Verfallsbericht**. Er listet jede Charge im Bestand und jedes Stück eines stückweise geführten Artikels, die zum Stichtag **abgelaufen** sind (ihr Mindesthaltbarkeitsdatum liegt davor) oder ab dann **ablaufen**, je eine Zeile mit Artikel, Charge, Lagerplatz, Menge in ihrer Einheit und dem Abstand ihres Datums zum Stichtag (*vor 6 T.*, *heute*, *in 9 T.*). Die Liste ist nach Datum, dann nach Lagerplatz sortiert; eine Charge ohne Bestand fehlt, ein Stück zeigt sein Tag.

- **Stichtag.** Heute im Kalender des Betriebs, bis Sie einen anderen Tag wählen.
- **Was aufgelistet wird.** *Abgelaufen*, *Läuft ab* oder *Abgelaufen und ablaufend*.
- **Vorausschau.** Wie viele Tage nach dem Datum als ablaufend gelten. Leer gilt die Einstellung des Betriebs (30 Tage, wenn nicht geändert).
- **Lagerplatz und Artikelgruppe.** Nur, was ein Platz enthält, oder die Artikel einer Gruppe (mit ihren Untergruppen).

- **Bericht drucken** öffnet die Berichtsmaschine: Schnellansicht, Speichern oder Teilen. Der Bericht ist das Dokument `stock_expiry`: Sein Layout bearbeiten Sie wie jeden anderen Bericht im Berichtsdesigner; dort stehen auch die Wörter und die Datenfelder.
- Eine Liste mit mehr als 2.000 Zeilen wird abgeschnitten und sagt es: Datum, Lagerplatz oder Gruppe eingrenzen. Zum Sehen und Drucken genügt das Recht, den Bestand zu sehen.

### Viele Etiketten lesen

**Zielgruppe:** Mitglied

Sind die Funktionen *Etiketten* und *Etikettenlesung* an, bietet eine Zähl-Aufgabe **Viele Etiketten lesen**. Halten Sie ein UHF-Lesegerät (es tippt wie eine Tastatur) vor das Regal: Jede Etikette wird einmal behalten, wie oft sie auch gelesen wird, bis zur größten Zahl von Etiketten je Lesung (**500**, sofern Ihre Administration keine andere Zahl festlegt). Das Blatt zeigt während des Lesens, wie viele Stücke je Artikel gefunden wurden; unbekannte Etiketten, Stücke, die nicht im Bestand sind, und Etiketten ohne Stück stehen getrennt.

- **Lesen beenden** friert die Summe ein, danach **Zählung füllen**. Vorher ändert sich nichts, und ein Wiederholen antwortet nur einmal.
- Eine Zeile eines stückgeführten Artikels wird durch die an ihrem Platz gelesenen Stücke ihres Artikels gezählt; andere Zeilen bleiben offen. Die erste Lesung einer Zeile gilt: Die Etikette einer schon gezählten Zeile wird ausgelassen.
- Wer nur zählen darf, sieht, was gelesen wurde, nie was erwartet war. Wer das Lager verwaltet, sieht auch, welche erwarteten Stücke nicht gelesen wurden.
- Die Zählung wartet danach wie jede Zählung auf ihre Freigabe; kein Bestand bewegt sich.

### Wo ist es

**Zielgruppe:** Mitglied

Öffnen Sie eine Zeile im **Lager**, um **Wo ist es** für diesen Artikel (oder diese Charge) zu sehen: jeder Platz, der ihn hält, mit Menge, Variante und Charge. Für einen anderen Standort geladene Ware nennt, von welchem Platz zu welchem. Was zu einem Kunden oder in einen Verlust ging oder zurückkam, steht getrennt mit der Bewegung, die es bewegt hat: jeder Platz außerhalb sagt, wie viel zu ihm hinausgegangen oder von ihm hereingekommen ist. Die Stücke eines stückgeführten Artikels stehen mit Platz, Zustand und Etiketten.

- **Jetzt** ist, was das Lager in diesem Moment hält; **An einem Tag…** zeigt, was es am Ende dieses Tages hielt, aus den Bewegungen nachgerechnet. Ansehen ändert nichts.
- Die Menge oben ist, was vor Ort ist: die Plätze des Betriebs ergeben sie. Für einen anderen Standort geladene Ware zählt getrennt, unterwegs, und nur einmal.
- An einem vergangenen Tag wird Ware unterwegs als eine Menge gezeigt, ohne die Transfers, mit denen sie fährt; die Stücke schon, ab dem Tag, an dem sie verfolgt werden (ein früher entstandenes Stück hat davor keinen Verlauf).
- Tippen Sie auf einen Platz mit einer Charge, um **Alle Bewegungen** dieser Charge zu sehen, von der Lieferung, mit der sie kam, bis zu ihrem Abgang; die Zeitleisten-Schaltfläche eines Stücks zeigt **Alle Bewegungen dieses Stücks**. Ein Beleg, den Sie nicht sehen dürfen, wird mit seiner Art genannt, nie weggelassen.
- **Rückverfolgungscode suchen** (die Code-Schaltfläche oben im **Lager**) nimmt einen Chargencode wie geliefert, den Code auf dem Etikett einer Charge oder das Etikett eines Stücks, eingegeben oder gescannt. Sie listet die Chargen und Stücke, die ihn tragen, und die Verkäufe, die davon genommen haben. Tippen Sie auf eine Charge oder ein Stück für alle seine Bewegungen; tippen Sie auf einen Verkauf, um zu sehen, was diese Bonzeile genommen hat: jede Charge mit ihrer Menge, jedes Stück mit seinem Etikett. Ein Bon, den Sie nicht sehen dürfen, wird mit seiner Art genannt und öffnet sich nicht. Wird nichts gefunden, steht das da; eine abgelehnte oder fehlgeschlagene Suche sagt es und kann wiederholt werden.

### Lagerwert und Herkunft der Ware

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten sehen, was der Lagerbestand wert ist, woher eine Lieferung kam und ob sie bezahlt wurde.

Öffnen Sie **Lager → Berichte → Lagerwert** (dafür braucht es das Recht, den Einkauf zu verwalten oder die Finanzen einzusehen). Die Seite zeigt die **bekannten Kosten** des Bestands zu einem Stichtag, mit dem Zeitpunkt der Berechnung und der Zahl der Bewegungen. Es ist ein *operativer Wert*: die erfassten Bewegungen zu den erfassten Chargenkosten. Er ist kein gebuchter Lagerbuchsaldo und nennt keinen Wareneinsatz.

Ware mit **unbekannten** Kosten (eine Charge ohne Kosten oder Ware ohne Charge) steht nach Menge in einer Liste und ist **nicht** in der Summe; die Seite sagt *Nicht vollständig*, solange es sie gibt, und bekannte Kosten von null sind eine bewertete Zeile, keine unbekannten. Eine später erfasste Bewegung mit früherem Datum ändert eine spätere Berechnung, nie die zuvor erfassten Tatsachen.

Öffnen Sie eine Bewegung (**Lager → Bewegungen**) und lesen Sie **Woher es kam**: den Wareneingang, die Bestellung, die mit ihr verknüpften Lieferantenrechnungen, was jede schuldet und die Zahlungen und Stornos, die sie ausgleichen. Gezeigt wird nur, was erfasst ist; nichts wird über Name, Datum oder Betrag zugeordnet. Ein Teil, den Sie nicht sehen dürfen, sagt *wird Ihnen nicht angezeigt* (das heißt nicht „unbezahlt“); ein Teil ohne Erfassung sagt *nicht verknüpft*; eine gekürzte Liste sagt es. Eine Rechnung zu verknüpfen ändert nie, was die Ware kostet. Sie zu öffnen ändert nichts.

### Rückgaben, Korrekturen und Zählungen

**Zielgruppe:** Administrator:in · Inhaber

Sie wollen Ware zurücknehmen, eine Bewegung rückgängig machen oder eine falsche Zahl im Regal berichtigen, ohne die Geschichte zu ändern.

Öffnen Sie eine Bewegung unter **Lager → Bewegungen**. Wo die Funktion *Rückgaben und Korrekturen* an ist und Ihre Rolle Ware bewegen darf, sagt die Seite, wie viel dieser Bewegung noch rückgängig gemacht werden kann, und bietet an: **Rückgabe vom Kunden** (bei einem Verkauf), **Rückgabe an den Lieferanten** (bei einer Lieferung) oder **Diese Bewegung korrigieren** (bei den übrigen). Das Formular zeigt vor der Bestätigung, was bewegt wurde und was bleibt. Eine Rückgabe an den Lieferanten verlässt den Ort, an dem die Ware jetzt liegt; Ware vom Kunden kommt an den Ort zurück, den Sie wählen. Eine Korrektur ist eine Gegenbewegung, und eine Korrektur kann selbst korrigiert werden.

**Zählungen.** Wo die Funktion *Bestandszählungen* an ist, listet **Lager → Bestandszählungen** auf, was gegen das Buch gezählt wurde. **Zählen** erfasst einen Artikel an einem Ort und bewegt nichts: Die Zählung wartet auf jemanden, der Anpassungen genehmigen darf, und sagt das. Die Genehmigung wendet genau die Differenz an, und nur wenn sich der Bestand seit der Zählung nicht bewegt hat; sonst verlangt sie eine neue Zählung. Wer gezählt hat, genehmigt die eigene Zählung nicht, solange es jemand anderen gibt; der Inhaber eines Ein-Personen-Unternehmens tut beides.

**Gut zu wissen**

- Eine Rückgabe oder Korrektur übersteigt nie, was die rückgängig gemachte Bewegung erlaubt, wie oft sie auch gesendet wird.
- Dadurch wird nichts bezahlt, erstattet oder gutgeschrieben: Geht es um Geld, korrigieren Sie es in der Rechnung oder der Lieferantenzahlung.
- Dasselbe Formular nach einer verlorenen Antwort erneut zu senden, erfasst es nur einmal.

### Zyklische Zählungen

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten Teile des Lagers nach Zeitplan prüfen, während der Laden geöffnet bleibt, ohne eine vollständige Inventur.

Öffnen Sie **Lager → Zyklische Zählungen** (die Funktionen *Lagerzählungen* und *Zyklische Zählungen* müssen aktiv sein). Die Seite hat bis zu drei Reiter.

- **Zu zählen** listet die Aufgaben. Wer zählen darf (oder das Lager verwaltet), öffnet eine Aufgabe und zählt sie **blind**: Jede Zeile nennt, was und wo zu zählen ist, nie, was der Buchbestand erwartet, damit die Zahl die Zählung nicht beeinflusst. Scannen oder tippen Sie einen Barcode, um die Zeile zu finden, dann **Zählen** und geben ein, was Sie vorgefunden haben, oder **Überspringen** mit einem Grund. Wer nur zählen darf, erfährt, dass die Zeile gezählt ist, sonst nichts; wer das Lager verwaltet, erfährt die Abweichung. Die Aufgabe ist abgeschlossen, wenn jede Zeile gezählt oder übersprungen ist.
- **Pläne** (für wen das Lager verwaltet) sagen, was und wann gezählt wird: *Orte* (mit allem darin), *Artikel* oder *Hoher Wert* (Ware im Wert von mindestens einer Grenze, Ihrer oder der des Unternehmens), einmal oder alle n Tage ab einem Fälligkeitstag. Ist ein Plan fällig, erzeugt er eine Aufgabe mit seinen Zeilen; derselbe Tag erzeugt nie zwei.
- **Verlauf** sagt für jeden Artikel an jedem Ort, wann er zuletzt gezählt wurde und wie viele Zählungen exakt waren.

Eine gezählte Zeile ist eine Zählung der *Lagerzählungen*: Sie wartet auf jemanden, der Anpassungen genehmigen darf, und nur eine genehmigte Zählung ändert einen Bestand, genau um ihre Abweichung und nur, wenn sich das Lager seither nicht bewegt hat. Eine Aufgabe, die nach den Überfälligkeitstagen des Unternehmens noch offen ist, löst eine Meldung im Posteingang aus, die diese Seite öffnet; sie endet, wenn die Aufgabe abgeschlossen ist.

### Wie Beträge angezeigt werden

**Zielgruppe:** Alle

Sie möchten eine Zahl lesen, ohne sich zu fragen, was sie enthält.

**Gut zu wissen**

- Beträge verwenden die Währung Ihres Workspace und Ihr Zahlenformat. Eine Rechnung behält die Währung, in der sie ausgestellt wurde.
- In der Abrechnung tragen Kosten ein Minuszeichen, Zahlungen und Gutschriften ein Plus. Ein roter Saldo ist Geld, das Sie schulden.
- Wo ein Preis die Umsatzsteuer enthält, steht das dabei, zum Beispiel „inkl. 20 % USt.“. Das Rechnungs-PDF listet die enthaltene Umsatzsteuer auf.
- Erhebt Ihr Workspace keine Umsatzsteuer, wird keine angezeigt.
- Tage werden in ganzen und halben Tagen angezeigt.

**Siehe auch:** [Ihre Abrechnung lesen](help:user.money.statement) · [Ihre Rechnungen](help:user.money.invoices)

### Ihre Finanzen in allen Workspaces

**Zielgruppe:** Mitglied

Sie gehören mehreren Spaces an und möchten alle Ihre Rechnungen, Zahlungen und Erinnerungen an einem Ort sehen.

**Schritte**

1. Öffnen Sie [Meine Finanzen](app:/money), wählen Sie **Zahlungen** oder **Rechnungen** und tippen Sie bei Ihrem Space auf der Karte **Ihre Finanzen in allen Workspaces** auf *Für … öffnen*.
2. Wählen Sie einen Reiter: **Ausstehend**, **Bezahlt**, **Zahlungen** oder **Erinnerungen**.
3. Wenn Sie mehreren Spaces angehören, filtern Sie oben nach Space.

**Gut zu wissen**

- **Ausstehend** zeigt „Nichts zu zahlen – Sie sind auf dem aktuellen Stand“, wenn Sie nichts schulden.
- **Erinnerungen** listet die erhaltenen Erinnerungen mit ihrer Stufe auf.
- Vollständiger Verlauf, Nutzung und andere Server sind von demselben Bildschirm aus erreichbar.
- Eine noch zu zahlende Rechnung zeigt **Anzugebende Referenz**: die Referenz, die auf der Rechnung steht und bei ihrer Ausstellung festgelegt wurde. Kopieren Sie sie mit der Kopierschaltfläche und geben Sie sie bei Ihrer Überweisung an, damit das Unternehmen Ihre Zahlung auf seinem Kontoauszug findet. Eine ältere Rechnung oder eine von einem Server, der sie nicht nennt, zeigt keine.
- Wenn Sie **Ich habe bezahlt** wählen, fragt die Bestätigung nach dem **Tag der Überweisung**: heute, in der Zeitzone des Unternehmens, sofern Sie ihn nicht ändern. Ein künftiger Tag wird abgelehnt.

**Siehe auch:** [Ihre Rechnungen](help:user.money.invoices)

### Rechnungen, die ein Betrieb als Kunde auf Sie ausgestellt hat

**Zielgruppe:** Mitglied

Ein Betrieb, der Ihnen Rechnungen stellt, kann Ihnen einen Code geben, damit Sie lesen, was er Ihnen in Rechnung stellt, in Ihrem eigenen Konto, ohne ihm beizutreten.

**Schritte**

1. Öffnen Sie [Meine Finanzen](app:/money) und wählen Sie unter **Ausstehend** **Rechnungscode verwenden**.
2. Geben Sie den Code ein und wählen Sie **Code prüfen**. Sie sehen, welcher Betrieb Sie einlädt und auf wen seine Rechnungen ausgestellt sind.
3. Wählen Sie **Annehmen**. Die Rechnungen erscheinen unter **Als Kunde in Rechnung gestellt**.

**Gut zu wissen**

- Eine Karte pro Betrieb und pro Schuldner: Wer privat und für ein Unternehmen kauft, hat zwei Karten, und zwei Schuldner eines Betriebs werden nie addiert. Beträge verschiedener Währungen werden ebenfalls nie addiert.
- Diese Rechnungen zählen nicht zu dem, was Sie als Mitglied schulden, und stehen weder in Ihren Mitgliederlisten noch in Ihren Exporten.
- Ein Code, der nicht verwendet werden kann (falsch, abgelaufen, zurückgezogen oder schon von einem anderen Konto angenommen), bekommt immer dieselbe Antwort: Fragen Sie den Betrieb nach einem neuen.
- Annehmen macht Sie nicht zum Mitglied des Betriebs. Der Betrieb kann den Zugang beenden, und Sie auch; beim Beenden wird nichts gelöscht.
- Wenn Sie bezahlt haben, wählen Sie auf der Karte **Als bezahlt melden** und bestätigen Sie: Ihre offenen Rechnungen werden für diesen Schuldner als bezahlt gemeldet, und der Betrieb bestätigt die Zahlung. Lehnt der Betrieb ab, wird der Grund angezeigt und nichts gespeichert; geht die Antwort verloren, melden Sie erneut.
- Um online zu bezahlen, wählen Sie auf der Karte **Bezahlen** und bestätigen Sie: Die Zahlung öffnet sich für diesen Schuldner über den Betrag, den seine offenen Rechnungen noch schulden, beim Zahlungsanbieter des Betriebs. Nimmt der Betrieb keine Online-Zahlungen an, wird Ihnen das gesagt; eine unterbrochene Zahlung kann von denselben Rechnungen aus fortgesetzt werden.

**Siehe auch:** [Ihre Finanzen in allen Workspaces](help:user.money.finances)

### Rechnungen ohne Monat bezahlen

**Zielgruppe:** Mitglied

Ein Betrieb hat Ihnen Rechnungen ausgestellt, die zu keinem Monat gehören. Sie werden zusammen und für sich bezahlt.

**Schritte**

1. Öffnen Sie [Meine Finanzen](app:/money) und haken Sie die Rechnungen ohne Monat an, die Sie bezahlen wollen. Sie gehören zu einem Betrieb und einer Währung.
2. Eine Leiste zeigt, wie viele Sie angehakt haben, und ihre Summe. Wählen Sie **Bezahlen** für die Online-Zahlung oder **Ich habe bezahlt**, wenn Sie schon anders bezahlt haben.
3. Die Bestätigung listet die Rechnungen und eine Summe. Bestätigen Sie: Es öffnet sich eine Zahlung, oder es wird eine Meldung gesendet.

**Gut zu wissen**

- Rechnungen ohne Monat und Monatsrechnungen werden nie zusammen bezahlt: Ist eine Art angehakt, lässt sich die andere nicht anhaken, und eine Zeile sagt es. Lehnt der Betrieb eine Mischung trotzdem ab, erfahren Sie es, und es wird nichts belastet.
- Der Betrag ist, was die Rechnungen noch offen haben. Hat er sich geändert, aktualisieren Sie und versuchen Sie es erneut.
- Ging die Antwort unterwegs verloren, wählen Sie **Bezahlen** erneut: Es ist dieselbe Zahlung, wiedergefunden, nie eine zweite. Eine Zahlung gilt erst als bezahlt, wenn der Betrieb sie erhalten hat.
- Das Geld wird in dem Monat gebucht, in dem es eintrifft. Was eine Rechnung nicht aufnimmt, bleibt Ihr Guthaben beim Betrieb, bis es zugeordnet wird.
- Ein Betrieb, dessen Zahlungsdienst zu alt ist, sagt das, bevor etwas gesendet wird.

**Siehe auch:** [Ihre Finanzen über Spaces hinweg](help:user.money.finances)

### Ihre Unternehmen auf einen Blick

**Zielgruppe:** Administrator:in · Inhaber

Sie führen oder verwalten ein oder mehrere Unternehmen und möchten von Ich aus sehen, was jedem noch zusteht und was jedes zu zahlen hat.

**Schritte**

1. Öffnen Sie [Meine Finanzen](app:/money). Wenn Sie die Finanzen eines Unternehmens lesen dürfen, bietet ein Umschalter oben **Persönlich** und **Meine Unternehmen** an.
2. Wählen Sie **Meine Unternehmen**. Jedes Unternehmen hat eine Karte mit einem Block je Währung: **Einzuziehen**, **Gemeldet, wartet auf Bestätigung**, **Eingegangen, noch nicht zugeordnet** und **Wartet auf Freigabe**.
3. Tippen Sie auf einen Betrag, um die Rechnungen dahinter zu sehen, **Mehr anzeigen**, wenn es mehr gibt, und tippen Sie auf eine Rechnung, um sie im jeweiligen Unternehmen zu öffnen.
4. Unter **Zu zahlen** stehen **Lieferanten** und **Ausgaben, die Mitgliedern zustehen** getrennt; tippen Sie auf eine davon, um die Verpflichtungen dahinter zu sehen.

**Gut zu wissen**

- Währungen werden nie zusammengezählt, und nichts wird gegen das aufgerechnet, was das Unternehmen schuldet. Eine Rückerstattung an Kunden (**Rückerstattungen an Kunden**) ist eine eigene Zeile.
- Ein zurückgehaltener Betrag ist Teil dessen, was bleibt, kein Zuschlag.
- Ein Unternehmen, das nicht gelesen werden konnte, sagt das, mit **Erneut versuchen**; das heißt nicht, dass nichts geschuldet wird. Ein Unternehmen, dessen Finanzen Sie nicht lesen dürfen, erscheint nicht.
- Kunde eines Unternehmens zu sein, gibt keinen Zugang zu dessen Zahlen. Eine Zeile zu öffnen führt Sie nur zum Unternehmen: Was Sie dort tun dürfen, entscheidet Ihre Rolle.

**Siehe auch:** [Ihre Finanzen über alle Bereiche](help:user.money.finances)

### Rechnungsstellung im Überblick

**Zielgruppe:** Abrechnungsadministrator:in · Inhaber

Sie stellen die Rechnungen des ganzen Arbeitsbereichs aus, mahnen sie und möchten wissen, wo Sie anfangen.

![](assets/help/images/user-money-invoicing--summary.en.b37e2c0fb.jpg)

*Offen an Sie*

**Schritte**

1. Öffnen Sie die [Rechnungsstellung](app:/invoices).
2. Lesen Sie **Offen an Sie**: was **Überfällig** und was **Noch nicht fällig** ist.
3. Arbeiten Sie **Zu tun** ab: Jeder Eintrag öffnet sich mit **Ansehen**, bis dort **Alles ist erledigt.** steht.
4. Lesen Sie darunter die Kunden und ihre Rechnungen; tippen Sie auf **Neu** für eine einzelne Rechnung und auf **Mehr** für die anderen Werkzeuge.

**Gut zu wissen**

- Rechnungen werden nie bearbeitet oder gelöscht. Eine falsche wird mit einer Ersatzrechnung korrigiert.
- Der ganze Ablauf, vom Abrechnen des Monats über das Zuordnen der Zahlungen bis zum Auszahlen der Gutschriften, steht in Kapitel 08: Beginnen Sie mit [Der Bildschirm Rechnungsstellung](help:user.invoicing.hub).

**Siehe auch:** [Den Monat abrechnen](help:user.invoicing.month) · [Mahnregeln](help:user.money.reminders.rules)

## Ihr Space, von Ihnen eingerichtet (Workspace-Einstellungen)

Dieses Kapitel richtet sich an die Menschen, die einen Space betreiben: Inhaber, Mitinhaber und die Administratoren, denen sie die Einstellungen anvertrauen. Hier zeichnen Sie die Etagen, legen fest, wer wann kommen darf, wählen die Funktionen, geben dem Space sein Aussehen und seine Wörter und ziehen eine Kopie von allem.

In diesem Kapitel:
- [Etagen, Räume und Tische zeichnen](help:user.space.editor.levels)
- [Mit der Workspace-ID einladen](help:user.workspace.code)
- [Festlegen, wann der Space geöffnet ist](help:user.workspace.availability.open-weekdays)
- [Funktionen ein- und ausschalten](help:user.features.processes)
- [Die Workspace-Einstellungen ausfüllen](help:user.workspace.settings.country)
- [Dem Space Farben und Wörter geben](help:user.workspace.settings.wording)
- [Festlegen, wer was darf](help:user.roles.matrix)
- [Ein Wand-Tablet und Badges betreiben](help:user.kiosk.mode)
- [Eine Dokumentenbibliothek führen](help:user.documents.add)
- [Den Space exportieren und importieren](help:user.workspace.export.space-xml)

> **Tipp** Die meisten Bildschirme dieses Kapitels finden Sie im Menü unter **Workspace**, **Verfügbarkeit**, **Funktionen** und **Rollen**. Jeder Eintrag erscheint nur für Personen mit der nötigen Berechtigung, und manche nur, solange ihre Funktion eingeschaltet ist. Administrator:innen sehen diese Bildschirme nur, wenn der Inhaber ihnen die Berechtigung in der Rollenmatrix gegeben hat.

### Space-Editor: etagen hinzufügen, umbenennen und löschen

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten dem Gebäude seine Etagen geben, in der Reihenfolge, die man erwartet. Der **Workspace-Editor** listet jede Etage des Spaces auf.

![](assets/help/images/user-space-editor-levels.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Workspace-Editor](app:/editor) oder tippen Sie auf dem Bildschirm Reservieren auf **Workspace bearbeiten**.
2. Tippen Sie auf **Etage hinzufügen**, tragen Sie den Namen ein und tippen Sie auf **Speichern**.
3. Ziehen Sie den Griff links neben einer Etage, um die Reihenfolge zu ändern.
4. Tippen Sie auf die drei Punkte (**Etagen-Aktionen**), um eine Etage zu **Umbenennen** oder zu **Löschen**.
5. Tippen Sie auf eine Etage, um darauf zu zeichnen.

**Gut zu wissen**

- Das Löschen einer Etage entfernt jedes Büro, jeden Tisch und jeden Platz darauf. Die Bestätigung sagt, was mit Buchungen geschieht, die darauf verweisen.
- Die Zeile unter jeder Etage zeigt, ob sie **Als Ganzes buchbar** oder **Nicht als Ganzes buchbar** ist.
- Ohne Etage zeigt der Editor **Noch keine Etagen. Fügen Sie die erste Etage Ihres Workspace hinzu.**

**Siehe auch:** [Eine ganze Etage buchbar machen](help:user.space.editor.level-booking) · [Räume, Tische und Plätze zeichnen](help:user.space.editor.rooms)

### Mitglieder eine ganze Etage buchen lassen

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten, dass ein Team für einen Tag eine komplette Etage übernehmen kann.

![](assets/help/images/user-space-editor-level-booking.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie im [Workspace-Editor](app:/editor) in der Zeile der Etage auf die Ebenen-Schaltfläche.
2. Schalten Sie **Als Ganzes buchbar** ein.
3. Tragen Sie den **Preis je Halbtag** ein.
4. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Die Ebenen-Schaltfläche ist gefüllt, wenn die Etage als Ganzes buchbar ist.
- Eine ganze Etage, ein ganzes Büro oder einen ganzen Tisch zu buchen, setzt außerdem die Funktion **Tisch-, Büro- & Etagen-Reservierungen** voraus. Jedes Mitglied braucht das Recht, Etagen zu reservieren; Administratoren haben es automatisch. Siehe [Ein Funktionsschalter](help:user.features.switch).

**Siehe auch:** [Eigenschaften von Büro und Tisch](help:user.space.editor.office)

### Räume, Tische und Plätze zeichnen

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten, dass der Plan auf dem Bildschirm wie die echte Etage aussieht. Alles liegt in einem Raum: Sie zeichnen einen Raum, setzen Tische hinein und dann Plätze an die Tische.

![](assets/help/images/user-space-editor-rooms.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie eine Etage im [Workspace-Editor](app:/editor). Eine leere Etage bietet **Ersten Raum zeichnen** an.
2. Tippen Sie auf **Büro** und ziehen Sie auf dem Raster, um einen Raum zu zeichnen.
3. Tippen Sie auf **Tisch** und ziehen Sie im Raum, um einen Tisch zu zeichnen.
4. Tippen Sie auf **Platz** und dann auf einen Tisch, um ihm einen Platz hinzuzufügen.
5. Tippen Sie auf **Bild** und dann auf die Stelle, an der eine Illustration stehen soll.
6. Tippen Sie auf ein Element, um es auszuwählen. Die Leiste unten bietet **Duplizieren**, **Eigenschaften** und **Löschen**.

**Gut zu wissen**

- Tippen Sie ein zweites Mal auf das aktive Werkzeug, legen Sie es wieder ab, und die Zeichenfläche wechselt zurück zum Auswählen.
- Die App lehnt eine Form ab, die **Überschneidet ein vorhandenes Element.** oder **Muss vollständig innerhalb eines Büros liegen.** Plätze lassen sich nur auf einem Tisch setzen, und ein voller Tisch meldet **Auf diesem Tisch ist kein Platz mehr.**
- Die Bild-Schaltfläche oben rechts setzt, ersetzt oder entfernt das **Hintergrundbild** der Etage, zum Beispiel einen Scan des echten Plans.
- Das Löschen eines Raums nimmt seine Tische und Plätze mit.

**Siehe auch:** [Eigenschaften eines Platzes](help:user.space.editor.seat) · [Tisch-Transparenz](help:user.workspace.settings.desk-transparency)

### Ein Büro oder einen Tisch benennen und mit einem Preis versehen

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten, dass ein Raum oder ein Tisch einen eigenen Namen trägt und als Ganzes buchbar ist.

![](assets/help/images/user-space-editor-office.de.b8fa17aa9.jpg)

**Schritte**

1. Wählen Sie das Büro oder den Tisch auf der Etage aus und tippen Sie auf **Eigenschaften**.
2. Ändern Sie **Name des Büros** (oder **Name des Tisches**).
3. Schalten Sie **Als Ganzes buchbar** ein, wenn jemand es komplett mit allem darin reservieren darf.
4. Tragen Sie den **Preis je Halbtag** ein, der erscheint.
5. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Das Preisfeld erscheint nur, solange der Schalter an ist.
- Ein als Ganzes buchbarer Raum lässt sich nur reservieren, solange nichts darin gebucht ist.

**Siehe auch:** [Eine ganze Etage buchbar machen](help:user.space.editor.level-booking) · [Eigenschaften eines Platzes](help:user.space.editor.seat)

### Einen Platz vermieten

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie vermieten eine Etage, ein Büro, einen Tisch oder einen Platz Ihres Unternehmens an eine Firma, die kein Mitglied ist, für eine Anzahl Stunden, Halbtage, Tage, Wochen, Monate oder Jahre oder für eine freie Zeit, und möchten sie in einem Schritt buchen und berechnen.

**Schritte**

1. Schalten Sie **Vermietung von Räumen** (mit **Rechnungskunden**) auf der Funktionsseite ein.
2. Öffnen Sie [Räume und Vermietung](app:/money/space-rental) unter **Verkauf & Zahlungseingang** oder über die Karte **Mietpreise** auf der Seite **Stammdaten** und tippen Sie unter **Plätze und Preise** auf den Platz. **Preis hinzufügen** für jede Zeile seiner Preisliste: eine **Einheit**, die Stufe, die sie abdeckt (**Von**, **Bis**; ein leeres **Bis** hat kein Ende), **Pro Einheit** oder **Insgesamt**, und ihr **Preis**. Zum Beispiel: Tag 1–4 je 120 €, Tag ab 5 je 100 €, Woche ab 1 je 450 €.
3. Tippen Sie auf derselben Seite auf **Vermieten**; oder tippen Sie im Plan auf den Platz, dann auf **Vermieten**. Beides öffnet dasselbe Formular.
4. Wählen Sie den **Kunden**, oder tippen Sie auf **Neuer Kunde**, um einen anzulegen, und das **Mietobjekt**: einen Platz, eine ganze Etage oder einen ganzen Standort. Die Liste zeigt, was einen Preis hat; **Mietobjekte ohne Preis anzeigen** zeigt den Rest.
5. Wählen Sie den **Tag**, **Von** und **Bis**; oder unter **Dauer** eine Einheit und ihre Anzahl, zum Beispiel 1 Monat. Das Formular zeigt die Zeit und den Preis mit seiner Mehrwertsteuer, zum Beispiel „2 × Stunde · 24,00 € = 48,00 € inkl. MwSt. 20 % (netto 40,00 €)“.
6. Um den Platz jede Woche oder jeden Monat wieder zu vermieten, wählen Sie unter **Wiederholt sich** **Wöchentlich** oder **Monatlich** und als **Letzter Tag** das Ende. Das Formular nennt die belegten Termine, zum Beispiel „3 von 24 Terminen sind belegt: …“, und zeigt den Preis der übrigen zusammen.
7. Tippen Sie auf **Vermieten**. Mit **Vermieten und abrechnen** wird der Platz genauso vermietet, und es öffnet sich eine neue Rechnung für diesen Kunden mit der Vermietung.

**Gut zu wissen**

- Ein Tisch, ein Büro oder ein Platz ohne eigene Preise wird nicht nach den Preisen des übergeordneten Platzes berechnet, außer Sie schalten **Die Preise von … verwenden** in seiner Preisliste ein.
- Eine Dauer wird in ihrer Einheit berechnet, nach der Zeile, deren Stufe die Anzahl enthält; eine Vermietung bis zu einer Uhrzeit zum niedrigsten Gesamtpreis der Zeilen des Platzes.
- Die Stufen einer Einheit dürfen sich nicht überschneiden; die Preisliste sagt es vor dem Speichern.
- Die Vermietung ist eine Buchung des Platzes für den Kunden: Niemand sonst bucht ihn dann (eine vermietete Etage hält alles darin), und ein Kurs darin lehnt die Zeit ab.
- Der Betrag wird dem Kunden auf sein Konto berechnet; wird die Buchung storniert, wird er zurückgenommen. Steht die Vermietung schon auf einer Rechnung, bleibt diese Rechnung, wie sie ist: Die Frage vor dem Stornieren nennt sie, und **Rechnung gutschreiben** öffnet eine Gutschrift nur für diese Vermietung. Ein Platz ohne Preis für diese Dauer kann nicht vermietet werden: Die Aufgabe sagt es, und **Preis festlegen** öffnet seine Mietpreise.
- Ein Platz auf einer Etage, die Sie von jemand anderem mieten, wird nur an einen Kunden vermietet, wenn sein Mietvertrag es mit **An Kunden vermieten** sagt. Sonst sagt es die Aufgabe, und wer die gemieteten Räume verwalten darf, fährt mit **Gemietete Räume öffnen** fort. Ist kein aktiver Mietvertrag erfasst, sagt es die Aufgabe; wer die gemieteten Räume verwalten darf, fährt mit **Mietvertrag erfassen** fort oder mit **Es ist unsere eigene Etage**, um die Etage als Ihre zu kennzeichnen; dann ist der Platz vermietbar.
- Eine wiederholte Vermietung hat höchstens 60 Termine. Jeder behält seine Uhrzeit und ist eine Buchung mit eigener Belastung: Wird einer storniert, bleiben die anderen. Ein Monat ohne diesen Tag nimmt seinen letzten Tag.
- Nur belegte Termine werden ausgelassen. Wird ein Termin aus einem anderen Grund abgelehnt, zum Beispiel weil ein Preis fehlt, wird kein Termin gebucht und das Formular nennt ihn. Ein ganzer Standort wiederholt sich nicht.
- Mit **Vermieten und abrechnen** kommen bei einer wiederholten Vermietung die Termine im Monat des ersten Termins auf die Rechnung. Spätere Termine warten: Sobald ihr Tag gekommen ist, steht der Kunde in der [Rechnungsstellung](app:/invoices) unter **Zu tun**.
- **Kommende Vermietungen** zeigt die ab jetzt vermieteten Plätze; tippen Sie auf eine, um sie zu stornieren. Für eine andere Zeit oder einen anderen Platz stornieren Sie sie und vermieten den Platz neu. **Wir mieten** auf derselben Seite enthält, was Sie von anderen mieten: den Mietvertrag der Räumlichkeiten und die gemieteten Etagen.

### Einen Platz einrichten

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten, dass ein Platz zeigt, wohin der Stuhl blickt, was dazugehört und wann er außer Betrieb ist.

![](assets/help/images/user-space-editor-seat.de.b8fa17aa9.jpg)

**Schritte**

1. Wählen Sie den Platz auf der Etage aus und tippen Sie auf **Eigenschaften**.
2. Ändern Sie **Name des Platzes**.
3. Wählen Sie die **Sitzrichtung**: Der Pfeil zeigt auf dem Plan, wohin der Stuhl blickt.
4. Wählen Sie einen **Stuhltyp**.
5. Tippen Sie auf das **Zubehör**, das zu diesem Platz gehört. Ein Preis daneben ist ein Aufpreis je Halbtag.
6. Trägt der Platz einen Tag, geben Sie seine Nummer bei **NFC/RFID-Tag** ein oder nutzen Sie **Jetzt einen Tag lesen**. Das Tag-Feld erscheint, wenn die Funktion **NFC/RFID-Tags an Stühlen** eingeschaltet ist, und zum Lesen brauchen Sie ein Gerät, das Tags lesen kann.
7. Schalten Sie **Gesperrt (Wartung)** ein, um den Platz außer Betrieb zu nehmen, und tippen Sie dann auf **Speichern**.

**Gut zu wissen**

- Eine Tag-Nummer kann nur zu einem Stuhl gehören: **Dieser Tag ist bereits mit einem anderen Stuhl verknüpft.**
- Gibt es noch kein Zubehör, bietet das Blatt **Noch keine Ausstattung — jetzt einrichten** an.

**Siehe auch:** [NFC-Badge-Check-in](help:user.badges.nfc)

### Die Workspace-ID

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten, dass Menschen Ihren Space finden und den Beitritt anfragen. Der Bildschirm **Workspace-ID & QR** zeigt die Einladung für Mitglieder: einen QR-Code und die ID dahinter.

![](assets/help/images/user-workspace-code.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Workspace-ID & QR](app:/workspace-code). Der Tab **Mitglieder-Einladung** ist geöffnet.
2. Tippen Sie auf **ID kopieren**, um die ID irgendwo einzufügen, oder auf **Als PNG teilen**, um den QR-Code zu drucken oder zu veröffentlichen.
3. Um eine einprägsame ID zu wählen, tippen Sie auf **Workspace-ID ändern**, geben 4 bis 20 Buchstaben oder Ziffern ein und tippen auf **Speichern**.

**Gut zu wissen**

- Die ID ist in ganz DesKilo einmalig. Ist sie vergeben oder nicht 4 bis 20 Buchstaben oder Ziffern lang, sagt die App „Diese ID wurde abgelehnt“.
- Wer den Code scannt oder die ID eingibt, fragt den Beitritt als Mitglied an. Ohne Freigabe kommt niemand hinein.
- Sobald Sie die ID ändern, funktioniert die alte nicht mehr. Drucken Sie den QR-Code neu.
- Der Tab **Einladung als Administrator:in** ist für Inhaber und Mitinhaber.

**Siehe auch:** [Einladung als Administrator:in](help:user.workspace.code.admin) · [Jemanden einladen](help:user.workspace.code.invite)

### Einen Administrator einladen

**Zielgruppe:** Inhaber

Sie möchten jemanden dazuholen, der den Space mitleiten hilft. Der Tab **Einladung als Administrator:in** gibt Ihnen einen Code für genau eine Person.

![](assets/help/images/user-workspace-code-admin.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Workspace-ID & QR](app:/workspace-code) und tippen Sie auf **Einladung als Administrator:in**.
2. Geben Sie der vorgesehenen Person den Code oder seinen QR-Code.
3. Für den nächsten Administrator tippen Sie auf **Neuer Code für Administrator:innen**.

**Gut zu wissen**

- Der Code nimmt eine Person als Administrator auf, dann läuft er ab.
- Es gibt keine Einladung als Inhaber. Nur ein Inhaber kann die Inhaberschaft übertragen, unter **Mitglieder & Tarife**.

**Siehe auch:** [Die Workspace-ID](help:user.workspace.code) · [Die Rollenmatrix](help:user.roles.matrix)

### Jemanden per Nachricht einladen

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten eine freundliche, fertige Einladung schicken statt eines nackten Codes.

![](assets/help/images/user-workspace-code-invite.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie auf [Workspace-ID & QR](app:/workspace-code) auf **Jemanden einladen**.
2. Füllen Sie **Vorname (optional)**, **Nachname (optional)** und, wenn Sie möchten, die Telefonnummer aus.
3. Tippen Sie unter **Rollen bei der Ankunft** auf jede Rolle, die diese Person beim Beitritt erhalten soll.
4. Wählen Sie die **Sprache der Nachricht**.
5. Senden Sie sie mit **WhatsApp**, **SMS** oder **Teilen…**.

**Gut zu wissen**

- Die Nachricht erklärt die Schritte: herunterladen, Konto anlegen, beitreten. Sie ist in der gewählten Sprache verfasst und geht von der [Sprache des Arbeitsbereichs](help:user.workspace.settings.language) aus.
- Jede Nachricht trägt ihren eigenen persönlichen Code. Einen eigenen Text können Sie unter [Einladungstext](help:user.workspace.settings.invitation-message) schreiben.

**Siehe auch:** [Die Workspace-ID](help:user.workspace.code)

### Geöffnete Wochentage

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten, dass der Space nur an den Tagen geöffnet ist, an denen Sie arbeiten. Der Bildschirm **Verfügbarkeit** beginnt mit den Wochentagen.

![](assets/help/images/user-workspace-availability--open-weekdays.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Verfügbarkeit](app:/availability).
2. Tippen Sie unter **Geöffnete Wochentage** auf einen Tag, um ihn zu öffnen oder zu schließen.

**Gut zu wissen**

- Mindestens ein Wochentag muss geöffnet bleiben.
- Eine Buchung, die einen geschlossenen Wochentag berührt, wird abgelehnt, und der Plan zeigt diesen Tag als geschlossen.

**Siehe auch:** [Schließtage](help:user.workspace.availability.closure-days) · [Buchungsraster](help:user.workspace.availability.granularity)

### Buchungsraster

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten, dass Buchungen einem Rhythmus folgen, der zu Ihrem Space passt: halbe Tage, ganze Tage oder beliebige Zeiten.

![](assets/help/images/user-workspace-availability--granularity.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Verfügbarkeit](app:/availability).
2. Wählen Sie unter **Buchungsraster** die Form einer Buchung.

**Gut zu wissen**

- Zur Wahl stehen **Freier Zeitraum**, **5-Minuten-Slots**, **15-Minuten-Slots**, **30-Minuten-Slots**, **1-Stunden-Slots**, **Halbe Tage (Vormittag & Nachmittag)**, **Nur ganze Tage** und **Echte Uhrzeiten (exakt von–bis, Halb-/Ganztage als Schnellwahl)**. **Echte Uhrzeiten** erscheint, wenn die Funktion **Arbeitszeiten** eingeschaltet ist.
- Der Plan, das Buchungsblatt, ein gescannter Code und der Kiosk bieten nur an, was das Raster erlaubt.

**Siehe auch:** [Arbeitszeiten](help:user.workspace.availability.working-hours)

### Arbeitszeiten

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten, dass ein Vormittag, ein Nachmittag und ein Tag überall dasselbe bedeuten.

![](assets/help/images/user-workspace-availability--working-hours.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Verfügbarkeit](app:/availability).
2. Tippen Sie unter **Arbeitszeiten** auf **Tagesbeginn**, **Halbtagsgrenze** und **Tagesende** und stellen Sie jeweils die Zeit ein.
3. Bei dem Raster *Echte Uhrzeiten* legen Sie zusätzlich **Stunden, die als halber Tag gelten** und **Stunden, die als ganzer Tag gelten** fest.

**Gut zu wissen**

- Halbtags- und Ganztagsfenster in Reservierungen, Check-in und Abrechnung folgen diesen Zeiten.
- Das kleine Etikett unter dem Titel sagt, ob die Zeiten der Produktstandard sind, aus einer Vorlage stammen oder Ihre eigenen sind. **Auf Vorlage zurücksetzen** und **Auf Produktstandard zurücksetzen** holen sie zurück.
- Der Tag muss der Reihe nach laufen: Beginn, dann Halbtagsgrenze, dann Ende.
- Dieser Abschnitt gehört zur Funktion **Arbeitszeiten**.

**Siehe auch:** [Außerhalb der Öffnungszeiten](help:user.workspace.availability.outside-hours)

### Schließtage

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten den Space für einen Feiertag, eine Augustwoche oder einen Tag für den Klempner schließen, ohne dass jemand bucht.

![](assets/help/images/user-workspace-availability--closure-days.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Verfügbarkeit](app:/availability) und gehen Sie zu **Schließtage**.
2. Tippen Sie auf **Schließtag hinzufügen**, wählen Sie das Datum und, wenn Sie möchten, einen **Grund (optional)**.
3. Um einen zu entfernen, tippen Sie auf den Papierkorb daneben.

**Gut zu wissen**

- Eine Buchung an einem Schließtag wird abgelehnt, und der Grund wird angezeigt.
- Tage, die schon abgerechnet sind, kann der Feiertage-Generator nicht zu Schließtagen machen.

**Siehe auch:** [Feiertage](help:user.workspace.availability.public-holidays)

### Feiertage

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten die Feiertage eines ganzen Jahres auf einmal als Schließtage eintragen.

**Schritte**

1. Tippen Sie in [Verfügbarkeit](app:/availability) unter **Schließtage** auf **Feiertage hinzufügen**.
2. Wählen Sie das Jahr mit den Pfeilen. Das Blatt listet die Daten auf, die zu Schließtagen würden.
3. Tippen Sie auf die Schaltfläche unten, um sie anzulegen.
4. Lieber eine Open-Data-Liste? Tippen Sie auf **Feiertage importieren (Open Data)**, wählen Sie die Region und bestätigen Sie.

**Gut zu wissen**

- Vor Ihrer Bestätigung wird nichts angelegt, und bereits vorhandene Tage sind markiert.
- Bereits abgerechnete Monate werden übersprungen.
- Diese Einträge erscheinen, wenn die Funktion **Feiertage** eingeschaltet ist. **Feiertage importieren (Open Data)** braucht außerdem die Funktion **Feiertage importieren**.
- Ein erneuter Import desselben Jahres und derselben Region zeigt zuerst, was die Open-Data-Quelle geändert hat: umbenannte Tage, nicht mehr genannte Tage (sie bleiben, bis Sie sie entfernen) und doppelt genannte Daten. Ihre eigenen Schließtage werden nie überschrieben, und neue Tage sind nicht angehakt, damit ein Feiertag, an dem Sie geöffnet haben, offen bleibt. Jeder importierte Tag nennt Quelle, Jahr, Region und die letzte Bestätigung.

**Siehe auch:** [Schließtage](help:user.workspace.availability.closure-days)

### Buchungsregeln

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten die Buchungsregeln lockern oder verschärfen. Was Sie hier festlegen, gilt für jeden Weg zu buchen: die App, einen gescannten Code und den Kiosk.

![](assets/help/images/user-workspace-availability--policies.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Verfügbarkeit](app:/availability) und gehen Sie zu **Buchungsregeln**.
2. Schalten Sie die gewünschten Regeln ein oder aus.
3. Legen Sie unter **Außerhalb der Öffnungszeiten** und **Buchungsgrenzen** den Rest fest.

**Gut zu wissen**

- Die beiden Schalter sind standardmäßig aus.
- Dieser Abschnitt gehört zur Funktion **Buchungsregeln**.
- Die Zeile **Was der Plan unterscheidet** darunter erklärt die Zustände, die Mitglieder auf dem Plan sehen.

**Siehe auch:** [Vergangene Buchungen erlauben](help:user.workspace.availability.allow-past) · [Admins dürfen Mitglieder auschecken](help:user.workspace.availability.admin-checkout) · [Buchungsgrenzen](help:user.workspace.availability.limits)

### Vergangene Buchungen erlauben

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten, dass Mitglieder eine Buchung nachträglich erfassen können, in einem Space, der Anwesenheit später festhält.

**Schritte**

1. Schalten Sie in [Verfügbarkeit](app:/availability) unter **Buchungsregeln** **Vergangene Buchungen erlauben** ein.

**Gut zu wissen**

- Ist es aus, wird eine Buchung abgelehnt, die an einem früheren Tag schon zu Ende war.
- Ein früheres Zeitfenster am selben Tag zu buchen, ist immer erlaubt.

**Siehe auch:** [Buchungsregeln](help:user.workspace.availability.policies)

### Administratoren dürfen auschecken

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten, dass das Personal abends den Raum schließt und vergessene Check-ins beendet.

**Schritte**

1. Schalten Sie in [Verfügbarkeit](app:/availability) unter **Buchungsregeln** **Admins dürfen Mitglieder auschecken** ein.

**Gut zu wissen**

- Ist es aus, ist das Auschecken streng persönlich.
- Ist es an, kann ein Administrator den laufenden Check-in eines Mitglieds beenden.

**Siehe auch:** [Buchungsregeln](help:user.workspace.availability.policies)

### Außerhalb der Öffnungszeiten

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten festlegen, was geschieht, wenn jemand früh kommt oder lange bleibt. Eine Antwort gilt für jedes Raster.

![](assets/help/images/user-workspace-availability--outside-hours.de.b8fa17aa9.jpg)

**Schritte**

1. Suchen Sie in [Verfügbarkeit](app:/availability) **Außerhalb der Öffnungszeiten**.
2. Wählen Sie **Aus**, **Nur spontan**, **Frei** oder **Berechnet**.

**Gut zu wissen**

- **Aus**: nichts außerhalb der Zeiten, keine Vorausbuchung, kein spontanes Kommen.
- **Nur spontan**: Spontane Check-ins bleiben möglich, auch abendliche Überstunden, aber eine Vorausbuchung außerhalb der Zeiten wird abgelehnt.
- **Frei**: erlaubt, nie gezählt und nie berechnet.
- **Berechnet**: erlaubt und wie normale Nutzung gezählt, außer an einem Tag, an dem das Mitglied schon eine reguläre Buchung hat.
- Eine Buchung, die die Arbeitszeiten berührt, ist eine normale Buchung.

**Siehe auch:** [Arbeitszeiten](help:user.workspace.availability.working-hours)

### Buchungsgrenzen

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten festlegen, wie weit im Voraus gebucht werden darf, wie kurz oder lang eine Buchung sein darf und wie viele jemand gleichzeitig halten darf.

![](assets/help/images/user-workspace-availability--limits.de.b8fa17aa9.jpg)

**Schritte**

1. Suchen Sie in [Verfügbarkeit](app:/availability) **Gleichzeitige Reservierungen pro Mitglied** und nutzen Sie die Schaltflächen Minus und Plus.
2. Legen Sie unter **Buchungsgrenzen** den **Vorausbuchungs-Horizont**, die **Längste Serie**, die **Mindestdauer** und die **Höchstdauer** fest.

**Gut zu wissen**

- **Längste Serie** ist, wie viele Tage nach ihrer ersten Buchung eine wiederkehrende Buchung laufen darf (180 Tage, solange Sie es nicht ändern). Ein späteres Ende wird abgelehnt.
- **Gleichzeitige Reservierungen pro Mitglied** ist die Zahl überlappender Buchungen, die ein Mitglied halten darf. Bei 1 bleibt es bei einem Platz zur Zeit.
- Eine Buchung endet an dem Tag, an dem sie beginnt, also ist ein ganzer Tag das Längste.
- Die Mindestdauer darf die Höchstdauer nicht überschreiten, sonst würde keine Buchung angenommen. Der Bildschirm warnt Sie.
- Jede Ablehnung nennt die Grenze und ihren Wert.

**Siehe auch:** [Buchungsregeln](help:user.workspace.availability.policies)

### Ganze Prozesse ein- oder ausschalten

**Zielgruppe:** Inhaber · Mitinhaber

Sie möchten einen Überblick, was der Space kann, und einen ganzen Bereich auf einmal einschalten. Der Bildschirm **Funktionen** öffnet sich mit einer Karte je Geschäftsprozess.

![](assets/help/images/user-features-processes.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Funktionen](app:/features). Die Ansicht **Prozesse** ist geöffnet.
2. Lesen Sie jede Karte: ihren Zustand, wie viele Unterprozesse aktiv sind und wie viele Funktionen laufen.
3. Öffnen Sie eine Karte und tippen Sie auf **Einschalten** oder **Ausschalten** für den ganzen Prozess oder einen Unterprozess.
4. Lesen Sie die Vorschau und bestätigen Sie dann.

**Gut zu wissen**

- Eine Karte ist **Aktiv**, wenn alle ihre Funktionen laufen, **Teilweise**, wenn einige laufen, **Verfügbar**, wenn noch keine an ist, und **Braucht Aufmerksamkeit**, wenn eine Funktion an ist, aber auf eine ausgeschaltete Voraussetzung wartet.
- Die Chips **Alle**, **Aktiv**, **Verfügbar** und **Braucht Aufmerksamkeit** grenzen die Karten ein, und **Prozesse und Funktionen suchen** erreicht alles.
- Die Vorschau listet auf, was eingeschaltet wird, was **Ebenfalls nötig** aus einem anderen Prozess ist und was schon an ist. Etwas auszuschalten, das andere Funktionen brauchen, wird abgelehnt, bis Sie wählen, was mit diesen geschieht.

**Siehe auch:** [Ein Funktionsschalter](help:user.features.switch)

### Ein Funktionsschalter

**Zielgruppe:** Inhaber · Mitinhaber

Sie möchten eine einzelne Funktion ein- oder ausschalten.

![](assets/help/images/user-features-switches.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Funktionen](app:/features) und tippen Sie auf **Schalter**.
2. Finden Sie die Funktion mit **Funktionen durchsuchen** oder grenzen Sie die Liste mit **Geändert** oder **Reife** ein.
3. Legen Sie ihren Schalter um.

**Gut zu wissen**

- Schalten Sie eine Funktion ein, erscheint jeder Teil von ihr: der Tab, die Schaltfläche, der Link. Schalten Sie sie aus, bleibt nichts davon übrig, nicht einmal ein gespeicherter Link.
- Eine Funktion, die eine andere braucht, steht darunter mit **Benötigt** und sagt „Wartet auf die Funktion darüber“, solange die übergeordnete aus ist. Ihre eigene Wahl bleibt erhalten.
- Eine Funktion einzuschalten kann auch einschalten, was sie braucht. Die App sagt es Ihnen.
- Eine Funktion in **Alpha** fragt zuerst nach Ihrer Bestätigung: Sie kann sich ändern und hat bekannte Grenzen. Eine Funktion in **Beta** trägt ein kleines Zeichen und geht sofort an.
- Um mehrere auf einmal einzuschalten, tippen Sie auf **Zusammen einschalten**, kreuzen sie an und tippen auf **Einschalten**. Alle gehen in einem Schritt an, mit dem, was sie brauchen, oder keine.
- Was bereits geschehen ist, bleibt geschehen. Eine Rechnung, die bei eingeschalteter Funktion ausgestellt wurde, behält ihren Inhalt.

**Siehe auch:** [Ganze Prozesse ein- oder ausschalten](help:user.features.processes)

### Was für ein Unternehmen ist es?

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie führen ein Studio, eine Praxis oder einen Salon statt eines Coworking-Space und möchten, dass die App dazu passt. Der Einrichtungsleitfaden fragt es im ersten Schritt; hier können Sie es später ändern.

![](assets/help/images/user-workspace-settings--business-kind.de.b800f8256.jpg)

**Schritte**

1. Öffnen Sie [Workspace](app:/workspace-settings?section=business), Abschnitt **Betrieb**.
2. Tippen Sie auf **Was für ein Unternehmen ist es?**, wählen Sie eine Art und kreuzen Sie darunter weitere Arten an, wenn das Unternehmen mehreres ist (optional).
3. Lesen Sie die Listen **Kommt dazu** und **Fällt weg**, nehmen Sie das Kreuz weg, wo Sie etwas nicht möchten, und tippen Sie auf **Das nehmen**.

**Gut zu wissen**

- Jede Art erhält, was ihr erster Tag braucht: Leistungen mit Kategorien und Preisen, **Rechnungskunden**, Monatsrechnungen und **Einzelrechnungen**, **Gutschriften zu Rechnungen**, **USt-Verwaltung**, **Einkäufe** und **Vorräte aus Ausgaben**. **Studio**, **Praxis**, **Salon** und **Dienstleistungsunternehmen** erhalten außerdem Online-Zahlung, Nachrichten und eine öffentliche Seite.
- Mit **Kurse und Termine** buchen die Mitglieder die Kurse des Stundenplans ([Kurse](help:user.sessions.booking)) und mit **Termine** eine freie Zeit ([Termine](help:user.sessions.appointments)); Sie können auch für einen Kunden buchen ([Für einen Kunden buchen](help:user.sessions.book-for-client)). Mit **Sitzungskarten** verkaufen Sie Mehrfachkarten, Probestunden und Einzeltermine mit ihrer Rechnung ([Karten und Mitgliedschaften](help:user.sessions.products)).
- Eine Art ohne Plätze schaltet alles rund um Plätze aus — Sitzplätze, Raumplan, Kiosk, Räume. Was bleibt, steht unter **Bleibt an**.
- Nichts ändert sich vor **Speichern**; **Abbrechen** lässt alles, wie es ist. Eine spätere Wahl schlägt erneut vor und schaltet nie stillschweigend um.
- Eine noch nicht stabile Funktion wird nur eingeschaltet, wenn Sie sie ankreuzen; sonst später unter **Funktionen**.
- Coworking schlägt seine Plätze vor, und Plätze auszuschalten löscht nichts: Schalten Sie sie wieder ein, und Raumplan und Buchungen sind zurück.

- **Freiberufler** ist für eine Person, die Kunden Dienstleistungen verkauft: Orte bleiben ausgeschaltet, eingeschaltet werden Rechnungen, Rechnungskunden, Angebote und Einkäufe, nie ein Anbieter, Nachrichten oder eine öffentliche Seite.
- **Laden** ist für einen Betrieb, der Ware einkauft, lagert und verkauft. Er lässt die Platzbuchung aus und schlägt das Lager vor (Wareneingang, Ausbuchen, Chargen nach Datum, Meldebestände), Leistungen als Katalog, Einkäufe und Bestellungen. Außerdem wählen Sie die **Art des Ladens** – Lebensmittelgeschäft, Bäckerei, Metzgerei, Blumenladen, Späti, Großhandel oder anderer Laden: Sie ändert Wörter und Beispiele, nie das Verhalten der App. Wenn Sie nach Gewicht verkaufen, schalten Sie in den Lagereinstellungen **Ware wird nach Gewicht verkauft** ein; ein neuer Artikel wird dann in Kilogramm vorgeschlagen. Die Kasse (**Kassenbelege**, **Kassensitzungen und Tagesabschluss**) wird jedem Laden vorgeschlagen und in Frankreich, Deutschland und Spanien eingeschaltet, den Ländern, für die die App eine Kasse hat; RFID-Tags werden angeboten, nie vorgeschlagen.
- **Verein** ist für einen Klub, einen Verein oder eine Genossenschaft. Orte bleiben ausgeschaltet; vorgeschlagen werden ein Beitrag je Mitglied, Rechnungen, Einkäufe, Nachrichten, Dokumente und Ereignisse. Eine Ausgabe oder eine Zahlung wartet auf eine Entscheidung; wer allein ist, entscheidet allein.
- Me nennt die Art, die jedes Ihrer Geschäfte gewählt hat, neben Land und Währung.

**Siehe auch:** [Funktionen](help:user.features.processes)

### Land

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten, dass der Space weiß, wo er seinen Sitz hat. **Workspace** zeigt die Liste seiner Abschnitte: Am Computer bleibt die Liste neben dem Abschnitt stehen, den Sie lesen; auf dem Telefon kommt zuerst die Liste, und ein Abschnitt öffnet sich an ihrer Stelle.

![](assets/help/images/user-workspace-settings--country.de.b800f8256.jpg)

**Schritte**

1. Öffnen Sie [Workspace](app:/workspace-settings?section=general), Abschnitt **Allgemeine Angaben**.
2. Wählen Sie das **Land**.
3. Tippen Sie unten auf **Speichern**.

**Gut zu wissen**

- Das Land schlägt die Währung und die Zeitzone vor und bestimmt, welche Umsatzsteuersätze angeboten werden.
- Sobald der Space ein Dokument ausgestellt oder Geld erfasst hat, lässt sich das Land nicht mehr ändern: Beim Speichern erscheint „Währung und Land stehen fest, sobald dieser Space ein Dokument ausgestellt oder Geld erfasst hat. Es wurde nichts gespeichert.“
- **Speichern** schreibt das ganze Formular zusammen. Hat zwischenzeitlich jemand diese Einstellungen geändert, wird nichts gespeichert, und was Sie eingegeben haben, bleibt auf dem Bildschirm.

**Siehe auch:** [Währung und Zeitzone](help:user.workspace.settings.currency-timezone)

### Währung und Zeitzone

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten, dass Preise und Tage so gezählt werden, wie Ihr Space zählt.

![](assets/help/images/user-workspace-settings--currency-timezone.de.b800f8256.jpg)

**Schritte**

1. Wählen Sie in [Workspace](app:/workspace-settings?section=general) unter **Allgemeine Angaben** die **Währung**.
2. Suchen Sie die **Zeitzone** und wählen Sie sie aus.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Die Währung wird aus dem Land vorgeschlagen. Sie können sie überschreiben, bis der Space ein Dokument ausgestellt oder Geld erfasst hat; danach steht sie fest.
- Die Zeitzone ist nicht nur Kosmetik: Ein Arbeitstag, eine Halbtagsgrenze und ein Schließtag werden alle in ihr gezählt, sodass ein Mitglied im Ausland den Tag des Spaces sieht und nicht seinen eigenen.

**Siehe auch:** [Land](help:user.workspace.settings.country)

### Sprache des Arbeitsbereichs

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten, dass Einladungen und Dokumente die Sprache Ihrer Gemeinschaft sprechen.

![](assets/help/images/user-workspace-settings--language.de.b800f8256.jpg)

**Schritte**

1. Öffnen Sie in [Workspace](app:/workspace-settings?section=general) unter **Allgemeine Angaben** die **Sprache des Arbeitsbereichs**.
2. Wählen Sie eine Sprache oder **App-Sprache des Absenders**.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Einladungen werden standardmäßig in dieser Sprache geschrieben.
- Sie ist nicht Ihre eigene App-Sprache. Diese ändert nur, was Sie sehen, und liegt in Ihren persönlichen Einstellungen.

**Siehe auch:** [Einladungstext](help:user.workspace.settings.invitation-message)

### Papier der Dokumente

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten, dass Ihre Rechnungen und Briefe auf dem Papier gedruckt werden, das Ihr Land verwendet.

![](assets/help/images/user-workspace-settings--paper.de.b800f8256.jpg)

**Schritte**

1. Öffnen Sie in [Workspace](app:/workspace-settings?section=general) unter **Allgemeine Angaben** das **Papier der Dokumente**.
2. Behalten Sie das in Ihrem Land übliche Papier, oder wählen Sie ein anderes, das es erlaubt.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Die USA und Kanada drucken auf US Letter; die anderen Länder auf A4, außer Sie wählen US Letter.
- In der Schweiz wird nur A4 angeboten: Eine Rechnung endet mit einem Zahlteil auf A4.
- Auf US Letter steht die Anschrift für einen US-Fensterumschlag #10 (4 1/8 × 9 1/2 Zoll, ein Fenster links): Falten Sie den Brief in drei Teile, das Adressfeld nach außen, und schieben Sie ihn unten in den Umschlag. Ein Fenster links und eines rechts bedeuten beide dieses eine Fenster; der Empfänger hat Platz für fünf Zeilen; eine längere Anschrift steht stattdessen vollständig am Anfang des Textes, und das Fenster bleibt leer.
- Eine Rechnung behält das Papier, auf dem sie ausgestellt wurde. Ein anderes Papier gilt für die danach ausgestellten Rechnungen.
- Ein Brief, eine Mahnung, ein Kontoauszug oder ein Bericht wird auf dem Papier gedruckt, das beim Drucken gewählt ist.
- Zieht der Arbeitsbereich in ein Land, das das gewählte Papier nicht verwendet, folgt er dem dort üblichen Papier.

**Siehe auch:** [Land](help:user.workspace.settings.country)

### Stammdaten

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Stammdaten sind die Listen, mit denen Ihr Unternehmen eingerichtet ist und die seine Auswahlfelder lesen: die Einheiten, die Steuersätze, die Artikel, die Lieferanten und der Rest. **Stammdaten** zeigt jede Art an einem Ort, nach Gruppen. Jede Karte nennt die Art, sagt in einer Zeile, was sie ist und wie viele Einträge sie enthält, und öffnet den Bildschirm, der sie bearbeitet.

**Schritte**

1. Öffnen Sie in [Workspace](app:/workspace-settings?section=appearance) die **Stammdaten**, oder wählen Sie im Menü unter **Workspace einrichten** die **Stammdaten**.
2. Tippen Sie in **Suchen**, um nur die Karten zu behalten, deren Name passt.
3. Tippen Sie auf eine Karte und bearbeiten Sie ihre Einträge auf dem Bildschirm, den sie öffnet.

**Gut zu wissen**

- Sie sehen eine Karte nur, wenn Sie ihren Bildschirm öffnen dürfen: Ihre Funktion ist eingeschaltet und Sie haben ihre Berechtigung.
- Eine Anzahl, die nicht gelesen werden kann, sagt es, mit **Erneut versuchen**; sie wird nie als 0 angezeigt.

#### Maße und Steuern

**Maßeinheiten** mit ihren Umrechnungen und **Steuersätze**. Die Einheiten sind immer da, ob die Funktion **Maßeinheiten** eingeschaltet ist oder nicht.

#### Verkaufskatalog

**Artikel**, **Artikelgruppen** und **Leistungen**: was das Unternehmen lagert und verkauft.

#### Lagerorte und Bestand

**Lagerorte**, wo die Waren lagern, und **Kassen**: die Kassen am Tresen, jede mit ihrer Tastenbelegung, und **Geräte**: die Kassenterminals, jedes per QR-Code oder Code verbunden (siehe [Geräte](help:user.workspace.settings.devices)).

**Kursräume**: siehe [Kursräume](help:user.sessions.rooms).

#### Geschäftspartner

**Lieferanten**, **Rechnungskunden** und **Kundengruppen**.

#### Organisation

**Standorte**: die Adressen des Unternehmens und die Ebenen an jeder.

**Fachkräfte**: siehe [Fachkräfte](help:user.sessions.practitioners).

**Nummernkreise**: wie jedes Journal seine Belege nummeriert (Präfix, Datum, Stellen, Neustart des Zählers), wenn die Funktion **Nummernkreise** eingeschaltet ist und Sie **Tarife und Abrechnungsregeln verwalten** dürfen. Die Karte öffnet [Nummernkreise](app:/settings/number-sequences).

**Aufbewahrungsrichtlinien** und **Datenspeicher**, wenn das Unternehmen seine Datenschutzverzeichnisse führt (siehe [Datenschutzverzeichnisse](help:user.workspace.settings.privacy-records)).

### Kursräume

**Zielgruppe:** Administrator:in · Inhaber

Sie führen die Räume, in denen Ihre Sitzungen stattfinden: ihre Art und wie viele Personen jeder fasst.

**Schritte**

1. Öffnen Sie **Stammdaten** und tippen Sie auf **Kursräume**.
2. Tippen Sie auf **Raum hinzufügen**, geben Sie dem Raum einen Namen, seine **Raumart** und seine **Kapazität**, und speichern Sie.

**Gut zu wissen**

- Die Karte erscheint, wenn die Funktion **Kurse und Termine** eingeschaltet ist und Sie die Leistungen verwalten dürfen.
- Zwei genutzte Räume tragen nie denselben Namen. Ein Raum wird nie gelöscht: Nehmen Sie ihn außer Betrieb und holen Sie ihn aus der Liste zurück.
- Die **Raumart** wird mit der Raumart verglichen, die eine Leistung verlangt; leer gilt für jede Art. Wählen Sie eine aus der Liste oder legen Sie mit **Neue Raumart** eine weitere an; zwei Schreibweisen desselben Wortes sind eine Raumart.

**Siehe auch:** [Fachkräfte](help:user.sessions.practitioners)

### Fachkräfte

**Zielgruppe:** Administrator:in · Inhaber

Sie führen, wer Ihre Sitzungen gibt, welche Leistungen jede Person gibt und wann sie arbeitet.

**Schritte**

1. Öffnen Sie **Stammdaten** und tippen Sie auf **Fachkräfte**.
2. Tippen Sie auf **Fachkraft hinzufügen**, füllen Sie **Angezeigter Name** und **Ein paar Zeilen zur Person** aus und wählen Sie die **Angebotene Leistungen**.
3. Fügen Sie die Zeiten und Ausnahmen hinzu (unten) und speichern Sie.

**Gut zu wissen**

- Wählbar sind nur Leistungen, die als Sitzung angeboten werden: Gibt es keine, sagt es das Blatt.
- Die öffentliche Seite zeigt eine Fachkraft erst, wenn sie selbst zugestimmt hat; ein geänderter Name oder Text fragt erneut.
- Eine Fachkraft wird nie gelöscht: Nehmen Sie sie außer Betrieb und holen Sie sie aus der Liste zurück.
- **Konto** verknüpft die Person mit ihrer Mitgliedschaft: Öffnen Sie sie, tippen Sie auf **Ändern** und wählen Sie ein aktives Mitglied, das noch keine Fachkraft ist. Die Person findet dann die Stunden, die sie gibt, unter ihren eigenen und wird benachrichtigt; **Verknüpfung aufheben** beendet das, und für sie bestätigte Abrechnungen bleiben ihre. Es wird sofort geschrieben, nicht mit **Speichern**, und verlangt das Recht, die Leistungen zu verwalten, und das Recht, die Mitglieder zu verwalten.
- Eine Lehrkraft mit eigenem Unternehmen in der App kann mit diesem verknüpft werden, mit dessen Zustimmung: Öffnen Sie die Lehrkraft und nutzen Sie **Verknüpftes Unternehmen** (zum Code siehe [Mit einem verknüpften Unternehmen arbeiten](help:user.money.customers.link)).

#### Zeiten und Ausnahmen

**Wochenzeiten**: Jede Zeile ist ein Tag mit Beginn und Ende; **Zeiten hinzufügen** fügt den nächsten Tag über den Arbeitstag des Unternehmens hinzu. **Ausnahmen**: ein Datum mit Beginn und Ende, und **Arbeitet zu diesen Zeiten** eingeschaltet für zusätzliche Zeiten oder ausgeschaltet für Zeiten ohne Arbeit. Zwei Zeilen desselben Tages dürfen aneinandergrenzen (9:00–12:00 und 12:00–14:00), sich aber nie überschneiden; eine Ausnahme braucht ihr Datum. Eine Zeile, die eine Regel verletzt, sagt es darunter, und nichts wird gespeichert, bevor sie korrigiert ist.

**Anderswo belegt**: Wer bei Ihnen unterrichtet, kann Ihren Betrieb wissen lassen, wann er bei einem anderen Betrieb auf demselben Server belegt ist. Sie erfahren nur Anfang und Ende, als Zeit der Abwesenheit: Dann wird kein Termin angeboten und keine Stunde dorthin verschoben. Von einem Betrieb auf einem anderen Server ist nichts bekannt; das heißt nie, dass die Person frei ist. **Minuten zwischen zwei Orten** (0 bis 240): Lässt eine verschobene Stunde weniger Zeit, sagt die Planung, dass die Zeit für den Weg knapp ist. Fahren Sie mit einem Grund fort, der bei der Änderung bleibt, oder gehen Sie zurück zum Entwurf. Kundinnen und Kunden betrifft das nicht.

#### Tätigkeitsverhältnisse

Wie die Person für den Betrieb arbeitet, jedes mit seinen Daten; mehrere können gleichzeitig laufen. Tippen Sie auf **Tätigkeitsverhältnis hinzufügen**, wählen Sie **Wie die Person hier arbeitet** — **Inhaber**, **Angestellt** (mit einem Mitglied des Betriebs verknüpft), **Freiberuflich** oder **Von einem anderen Betrieb gestellt** (jeweils mit einem Ihrer Lieferanten verknüpft) — und den ersten Tag unter **Ab**; **Beenden** beendet eines heute. Zwei derselben Art überschneiden sich nie, eines, das an einem Tag endet, und das nächste, das an diesem Tag beginnt, aber schon. Freiberufliche und Gestellte brauchen den **Einkauf**: solange er aus ist, sind diese beiden ausgegraut, mit dem Grund. **Auch angestellt** öffnet das Mitglied und **Auch Lieferant** den Lieferanten, für wer sie lesen darf: das Mitglied mit dem Recht auf die Löhne, den Lieferanten mit dem Recht auf den Einkauf. Eine Person von vorher oder ohne Tätigkeitsverhältnis zeigt **Nicht angegeben**. Nichts hier stellt jemandem etwas in Rechnung oder zahlt jemanden. Unter **Leistungen in diesem Tätigkeitsverhältnis** kann ein Tätigkeitsverhältnis die Leistungen nennen, die die Person darin gibt — angestellt für die Kurse, freiberuflich für die Einzelstunden; keine gewählt umfasst alle ihre Leistungen. Um sie zu ändern, beenden Sie das Tätigkeitsverhältnis und fügen an diesem Tag ein neues hinzu.

**Siehe auch:** [Kursräume](help:user.sessions.rooms) · [Als Sitzung angeboten](help:user.money.services.session)

#### Termine ohne Tätigkeitsverhältnis

Unter den Fachkräften stehen die kommenden Termine, deren Tätigkeitsverhältnis zu wählen ist. Ein Termin wird in dem Tätigkeitsverhältnis seiner Fachkraft gegeben, das an seinem Tag gilt und seine Leistung umfasst, und übernimmt es von selbst, wenn es genau eines gibt; **Nicht angegeben** zählt nur, wenn kein angegebenes ihn umfasst. Ein Termin wartet, wenn **Mehrere Tätigkeitsverhältnisse kommen in Frage** — wählen Sie eines unter **Gegeben als** —, wenn sein Tätigkeitsverhältnis ist bis dahin beendet (ein beendetes Tätigkeitsverhältnis listet seine kommenden Termine), oder wenn **Kein Tätigkeitsverhältnis umfasst diese Leistung an diesem Tag**: dann ändern Sie die Tätigkeitsverhältnisse der Fachkraft. Eine Wahl über die einer anderen Person hinweg wird abgelehnt und die Liste neu gelesen. Ein abgeschlossener Termin behält sein Tätigkeitsverhältnis, auch wenn es später endet. Verkäufer eines Termins ist immer der Betrieb; nichts hier stellt jemandem etwas in Rechnung oder zahlt jemanden.

### Stundenplan

**Zielgruppe:** Administrator:in · Inhaber

Sie tragen Ihre Kurse einmal in die Woche ein; ihre Sitzungen werden für die kommenden Wochen angelegt.

**Schritte**

1. Öffnen Sie **Stammdaten** und tippen Sie auf **Stundenplan**.
2. Tippen Sie auf **Kurs zur Woche hinzufügen**, wählen Sie den **Kurs** oder **Neuer Kurs** (siehe [Ihr erster Kurs](help:user.sessions.timetable.first)), **Lehrende und Organisierende** (oder die **Fachkraft**, wenn eine Person jeden Kurs leitet), den **Raum** oder **Noch kein Raum** und den **Tag**. Stellen Sie den **Beginn** ein.
3. Prüfen Sie **Dauer in Minuten** und **Plätze** (aus dem Kurs übernommen) und den **Erster Tag**, dann speichern: Die Seite sagt, wie viele Sitzungen angelegt wurden.

**Gut zu wissen**

- Der Stundenplan ist eine Woche, die für jede Woche steht. Zeigen Sie ihn als Kalender, **Nach Raum**, **Nach Fachkraft** oder als **Liste**. Ein Tippen auf einen Kurs öffnet ihn, ein Tippen auf freie Zeit fügt dort einen Kurs hinzu. Die Wochen im Voraus und die Schließtage stehen darüber.
- Ziehen Sie einen Kurs auf einen anderen Tag oder eine andere Uhrzeit, ziehen Sie an seinem Ende oder ziehen Sie ihn zu einem anderen Raum oder einer anderen Fachkraft. Das wird sofort für alle kommenden Termine gespeichert, und **Rückgängig** nimmt es zurück. Ein Kurs mit nur einem Termin steht im Kalender unter **Kurse**.
- An einem Schließtag oder Feiertag wird keine Sitzung angelegt; ein Kurs am Samstag oder Sonntag wird wie jeder andere angelegt.
- Tippen Sie oben auf die Zeile mit den Wochen im Voraus, dann auf **Wochen im Voraus**, um zu ändern, wie viele Wochen im Voraus Sitzungen angelegt werden; jede Stunde kommen die nächsten hinzu.
- Eine Fachkraft oder ein Raum, die zu der Zeit schon belegt sind, werden abgelehnt, und die Meldung nennt den Tag.
- **Wenn an dem Tag die Uhr umgestellt wird** unter **Mehr** entscheidet über eine Uhrzeit, die die Umstellung überspringt oder wiederholt: **Zeit vor der Umstellung** oder **Zeit nach der Umstellung**.
- Wird ein Eintrag außer Betrieb genommen, entfallen seine Sitzungen ohne Buchung; eine gebuchte Sitzung bleibt, wie sie ist. **Ausgemustert** listet solche Kurse, um sie zurückzuholen.
- Planen Sie einen Kurs, den Sie selbst geben, und haben Sie Ihrer Nennung noch nicht zugestimmt, fragt das Kursformular einmal: **Meinen Namen den Kunden zeigen**. Nur Sie selbst können zustimmen.

**Siehe auch:** [Kurse im Kalender planen](help:user.sessions.planner) · [Fachkräfte](help:user.sessions.practitioners) · [Kursräume](help:user.sessions.rooms)

#### Ihr erster Kurs

Ein Studio, das noch keine Kurse, Lehrenden oder Räume hat, setzt seinen ersten Kurs mit einem einzigen Formular in den Stundenplan.

1. Tippen Sie in **Stundenplan** auf **Kurs zur Woche hinzufügen**. **Neuer Kurs**, **Sie** und **Noch kein Raum** sind schon gewählt.
2. Füllen Sie **Name des Kurses** und **Preis** aus. Unter dem Preis steht, was Kunden zahlen.
3. Tippen Sie auf jeden **Tag**, an dem der Kurs stattfindet, und stellen Sie den **Beginn** ein.
4. Prüfen Sie **Dauer in Minuten** (60) und **Plätze** (12, oder so viele, wie der Raum fasst, wenn es weniger sind), dann tippen Sie auf **Speichern**.

- Mehrere Tage werden auf einmal gespeichert, alle mit derselben Uhrzeit. Danach steht jeder Tag für sich im Stundenplan: Öffnen Sie ihn, um nur diesen Tag zu ändern.
- Der Kurs steht dann unter **Leistungen**, und wer ihn gibt, unter **Fachkräfte**. **Sie** verknüpft Ihr eigenes Konto; Kunden lesen Ihren Namen erst, wenn Sie zustimmen.
- Auch mit **Noch kein Raum** kann der Kurs gebucht werden: Stundenplan und Kalender sagen es, und Kunden lesen keinen Ort. Öffnen Sie ihn später und wählen Sie den **Raum**.
- Kann ein Tag nicht gespeichert werden, weil die Lehrperson oder der Raum belegt ist, wird nichts gespeichert, und das Formular behält, was Sie eingetragen haben.

**Siehe auch:** [Als Sitzung angeboten](help:user.money.services.session) · [Fachkräfte](help:user.sessions.practitioners) · [Kursräume](help:user.sessions.rooms)

#### Eine Kursreihe im Stundenplan

Eine Kursreihe ist eine Folge von Terminen, die man als Ganzes bucht und bezahlt: zum Beispiel sechs Montagabende zu einem Preis.

1. Bieten Sie die Leistung als **Eine Kursreihe** an (siehe [Als Sitzung angeboten](help:user.money.services.session)).
2. Tippen Sie im **Stundenplan** auf **Kurs zur Woche hinzufügen** und wählen Sie diese Leistung. Das Formular fragt dann auch nach der Kursreihe.
3. Füllen Sie **Titel der Kursreihe** und **Anzahl der Termine** aus.
4. Schreiben Sie unter **Preis dieser Kursreihe**, was die ganze Kursreihe kostet. Leer gelassen kostet sie so viel wie ihre Leistung.
5. Stellen Sie Tag, Uhrzeit und **Erster Tag** ein und speichern Sie.

- Die Kursreihe hat ab ihrem ersten Tag einen Termin je Woche. Ein Schließtag wird übersprungen: Die Anzahl der Termine bleibt gleich.
- Die Kursreihe hat mindestens so viele Termine, wie schon stattfanden oder gebucht sind.
- Ein neuer Preis gilt für alle, die danach buchen. Wer gebucht hat, behält den vereinbarten Betrag.

**Siehe auch:** [Eine Kursreihe buchen](help:user.sessions.course) · [Teilnehmerliste](help:user.sessions.roster)

#### Lehrende und Organisierende

Einen Kurs können mehrere Personen gemeinsam leiten: Lehrende, die ihn geben, und Organisierende, die die Teilnehmenden empfangen und einchecken.

1. Öffnen Sie im **Stundenplan** den Kurs und gehen Sie zu **Lehrende und Organisierende**.
2. Tippen Sie unter **Hinzufügen** auf die Person. Wer diesen Kurs gibt, kommt als Lehrperson dazu, alle anderen für die Organisation.
3. Wählen Sie neben jedem Namen **Lehrperson** oder **Organisation** und legen Sie mit den Pfeilen die Reihenfolge fest. An erster Stelle steht eine Lehrperson: Sie **Leitet den Kurs**.
4. Speichern Sie.

- Wer bucht, liest die Namen in dieser Reihenfolge, von allen, die ihrer Nennung zugestimmt haben.
- Im Kalender unter **Kurse** nennt ein Kurs alle, die ihn leiten, die leitende Person zuerst.
- Wer organisiert, findet den Kurs unter den eigenen, liest die Teilnehmerliste und checkt die Personen ein. Die Notiz zum Kurs und die Akten der Kundschaft bleiben bei den Lehrenden.
- Ein einzelner Termin kann eigene Personen und Plätze haben: Tippen Sie im Kalender unter **Kurse** auf den Kurs, ändern Sie **Lehrende und Organisierende** oder **Plätze**, tippen Sie auf **Zum Entwurf hinzufügen** und dann auf **Veröffentlichen**. **Lehrende und Organisierende des Stundenplans übernehmen** und **Plätze des Stundenplans übernehmen** geben dem Termin zurück, was der Stundenplan sagt.
- Um einen Termin für Buchungen zu schließen, setzen Sie seine **Plätze** auf die Zahl der schon gebuchten. Niemand kann mehr buchen, und wer anfragt, wartet auf einen Platz.

**Siehe auch:** [Fachkräfte](help:user.sessions.practitioners) · [Teilnehmerliste](help:user.sessions.roster)

### Kurse im Kalender planen

**Zielgruppe:** Administrator:in · Inhaber

Eine Woche ist nicht wie die anderen: Eine Lehrkraft fehlt, ein Raum ist belegt, ein Kurs kommt dazu. Ändern Sie sie im Kalender; wer bucht, sieht nichts davon, bis Sie veröffentlichen.

**Schritte**

1. Öffnen Sie den [Kalender](app:/calendar) und wählen Sie **Kurse**. Zeigen Sie die Tage als Kalender, **Nach Raum**, **Nach Fachkraft** oder als **Liste**.
2. Ziehen Sie einen Kurs auf seinen neuen Tag, seine neue Uhrzeit, seinen neuen Raum oder seine neue Fachkraft. Der Kalender fragt, ob sich nur dieser Termin ändert oder jede Woche ab ihm.
3. Tippen Sie auf freie Zeit oder auf **Neuer Kurs**, um einen hinzuzufügen. Tippen Sie auf einen Kurs, um seine Personen oder Plätze an diesem Termin zu ändern oder **Diesen Termin absagen** zu wählen.
4. Jede Änderung steht im Entwurf unter den Tagen. Tippen Sie auf **Prüfen**, um die Änderungen zu lesen oder eine herauszunehmen, und dann auf **Veröffentlichen**.

**Gut zu wissen**

- Wer den Termin gebucht hat, den Sie verlegen, zieht mit um und wird einmal informiert, außer die **Hinweise zu Einheiten** sind ausgeschaltet. Unter **Prüfen** können Sie es anders wählen: **Kurs unverändert lassen**, **Mit den Gebuchten verlegen** oder **Für die Gebuchten absagen**, was zurückgibt, womit der Platz bezahlt wurde. Eine Änderung für jede Woche lässt gebuchte Termine, wie sie sind.
- **Veröffentlichen** wendet alle Änderungen an oder keine: Passt eine nicht mehr, bleibt der Entwurf und nennt sie. Danach nennt eine Liste die gebuchten Kurse, die geblieben, verlegt oder abgesagt sind, und jeden Termin, der nicht geändert wurde, weil sein Raum belegt ist.
- **Letzte Woche kopieren** fügt jeden Kurs der Vorwoche hinzu, den der Stundenplan nicht von selbst wiederbringt. Ein schon kopierter Kurs wird nicht noch einmal kopiert.
- **Nach Projekt** gibt jedem Projekt eine Zeile mit seiner datierten Arbeit; ein Tippen öffnet das Projekt. Angeboten wird es, wer Rechnungen im Verkauf ausstellt.

**Siehe auch:** [Stundenplan](help:user.sessions.timetable) · [Einen Raum reservieren](help:user.sessions.reserve-room) · [Tag, Woche, Monat und Liste im Kalender](help:user.reserve.calendar-views)

### Karten und Mitgliedschaften

**Zielgruppe:** Administrator:in · Inhaber

Sie führen, was Ihr Unternehmen verkauft, um seine Termine zu bezahlen: eine Mehrfachkarte, eine Probestunde, einen Einzeltermin oder eine Mitgliedschaft.

**Schritte**

1. Öffnen Sie **Stammdaten** und tippen Sie auf **Karten und Mitgliedschaften**.
2. Tippen Sie auf **Produkt hinzufügen** und wählen Sie die Art: **Mehrfachkarte**, **Probestunde**, **Einzeltermin** oder **Mitgliedschaft**.
3. Geben Sie ihm einen Namen und was es enthält: für eine Karte oder eine Probestunde die **Termine** und wie viele Tage es ab der Aktivierung **gültig** ist; für eine Mitgliedschaft die **Erlaubten Termine** (unbegrenzt, pro Woche oder pro Monat). Die Zahlen sind schon ausgefüllt: eine Karte wie die nach Namen erste im Verkauf, sonst 10 Termine und 180 Tage; eine Probestunde oder ein Einzeltermin 1 Termin und 30 Tage. Eine Zahl, die Sie eingegeben haben, bleibt, wenn Sie die Art ändern.
4. Tragen Sie den **Preis** mit MwSt. ein; der Betrag ohne MwSt. steht darunter. Wählen Sie die **Abgedeckten Leistungskategorien** (keine: jede Terminleistung) und, wenn die Kasse es verkauft, den Artikel, als den es **An der Kasse verkauft** wird. Speichern Sie.

**Gut zu wissen**

- Die Karte erscheint, wenn die Funktion **Sitzungskarten** eingeschaltet ist und Sie die Leistungen verwalten dürfen.
- Mit eingeschaltetem **Katalog der Mitgliedschaften und Karten** ist diese Seite der Katalog, beschränkt auf das, was in Sitzungen gezählt wird, und die Karten und Mitgliedschaften des Studios werden dort geändert.
- Eine Änderung gilt ab dem nächsten Verkauf. Was jemand bereits besitzt, behält die Bedingungen, zu denen es verkauft wurde.
- Zwei aktive Produkte werden nie als derselbe Kassenartikel verkauft.
- Hat jemand das Produkt geändert, seit Sie es geöffnet haben, wird Ihre Änderung abgelehnt und die Liste neu geladen.
- Ein Produkt wird nie gelöscht: Tippen Sie auf **Ausmustern**, um es nicht mehr zu verkaufen, und auf **Zurückholen** in der Liste **Ausgemustert**.

**Siehe auch:** [Kursräume](help:user.sessions.rooms)

### Kurse

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie buchen einen Platz in den Kursen der kommenden Wochen (8, wenn das Unternehmen nichts anderes einstellt), setzen sich auf die Warteliste eines vollen Kurses und stornieren.

[Interaktives Beispiel auf Englisch](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=de-class) · Léa bucht einen von zwölf Plätzen. Vergleichen Sie ihre persönliche Bestätigung mit den elf freien Plätzen in der Studioansicht.

**Schritte**

1. Öffnen Sie **Kurse**. Die kommenden Kurse stehen als Liste nach Tagen; wählen Sie **Woche** oder **Monat** und **Kalender**, um sie auf ihren Stunden zu sehen. Jeder nennt seinen Raum, wer ihn leitet und wie viele Plätze frei sind oder wie viele Personen warten. Leiten mehrere Personen einen Kurs, stehen dort alle, die ihrer Nennung zugestimmt haben, die leitende Person zuerst; hat niemand zugestimmt, steht dort **Fachkraft nicht genannt**. **Filter** grenzt die Liste auf einen Kurs, eine Fachkraft oder eine Stufe ein. Ein Kurs mit Preis zeigt ihn mit der MwSt., oder **Von Ihrer Karte abgedeckt**, wenn etwas, das Sie besitzen, ihn bezahlt; ein kostenloser Kurs sagt nichts über Geld.
2. Tippen Sie auf **Buchen** für einen Platz oder auf **Auf die Warteliste**, wenn der Kurs voll ist. Die Meldung danach bietet **Rückgängig** an, solange die Rückgabe des Platzes nichts kostet.
3. Um stattdessen an einem anderen Termin zu kommen, tippen Sie auf den Kurs, dann auf **Termin wechseln** und beim gewünschten Termin auf **Hierhin wechseln**.
4. Um einen Platz zurückzugeben, tippen Sie auf **Buchung stornieren**; auf der Warteliste auf **Liste verlassen**.

**Gut zu wissen**

- Bezahlt nichts, was Sie besitzen, den Kurs, wird die Buchung abgelehnt und die Meldung nennt den Preis des Kurses. Solange der Betrieb eine Karte dafür verkauft, steht **Diesen Platz kaufen** neben der Meldung. Konnten die Preise nicht gelesen werden, sagt die Seite das und zeigt keinen; buchen können Sie trotzdem.
- Wird ein Platz frei, nimmt ihn die erste wartende Person. Muss zuerst bezahlt werden, wird der Platz eine Weile für sie gehalten: **Platz nehmen** bucht ihn; danach geht er an die nächste Person.
- **Termin wechseln** führt zu einem anderen Termin desselben Kurses, der noch einen Platz hat, und nimmt mit, womit bezahlt wurde. Ihr Platz bleibt Ihrer, bis der neue es ist. Angeboten wird es, solange das Stornieren kostenlos ist.
- Eine Stornierung nach der Frist des Unternehmens ist verspätet: Sie werden zuerst gefragt, und nach der Regel des Unternehmens kann die genutzte Sitzung verbraucht bleiben. Eine Buchung behält die Regel, unter der sie gemacht wurde.
- Kommt die Antwort nicht an, ist **Erneut senden** sicher: nichts wird doppelt gebucht.
- **Buchung stornieren** und **Liste verlassen** fragen zuerst und nennen den Kurs; **Platz behalten** ändert nichts.
- Mit einem Bildschirmleser nennt jede Schaltfläche ihren Kurs: Tag, Uhrzeit, Raum und Fachkraft.
- Eine Kursreihe wird ganz gebucht: alle ihre Termine oder keiner ([Eine Kursreihe buchen](help:user.sessions.course)).

### Eine Kursreihe buchen

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie buchen eine Kursreihe als Ganzes: Eine Schaltfläche gibt Ihnen einen Platz an jedem kommenden Termin, zu einem Preis.

**Schritte**

1. Öffnen Sie **Kurse** und suchen Sie einen Termin der Kursreihe. Seine Schaltfläche heißt **Kursreihe buchen**.
2. Tippen Sie darauf. Das Fenster nennt die Kursreihe, jeden kommenden Termin und den Preis der ganzen Kursreihe.
3. Tippen Sie im Fenster auf **Kursreihe buchen**: Jeder Termin ist gebucht. Bei einer Kursreihe auf Anfrage steht dort **Kursreihe anfragen**; das sendet eine Anfrage für alle Termine.
4. Um die Kursreihe aufzugeben, tippen Sie auf **Kursreihe stornieren**.

**Gut zu wissen**

- Ein Termin einer Kursreihe wird mit der Kursreihe gebucht, nicht einzeln. Ist ein Termin voll, nennt ihn die Meldung und die Kursreihe wird nicht gebucht: Jeder Termin braucht einen Platz. Eine Kursreihe hat keine Warteliste.
- Der Preis ist einmal geschuldet, für die ganze Kursreihe, und das Studio rechnet ihn mit einer Rechnung mit Ihnen ab. Eine Karte bezahlt keine Kursreihe. Hat die Kursreihe schon begonnen, buchen Sie die noch kommenden Termine zum vollen Preis.
- Sie können bis zur Frist des ersten mit der Kursreihe gebuchten Termins stornieren: Dann schulden Sie nichts, und eine schon ausgestellte Rechnung wird gutgeschrieben. Danach entscheidet die Regel des Betriebs für verspätete Stornierungen über den ganzen Betrag; hat dieser erste Termin begonnen, werden Ihre kommenden Plätze frei und der Betrag bleibt.
- Geben Sie einen einzelnen Abend auf, wird Ihr Platz an diesem Abend frei und kein Betrag ändert sich. Sagt der Betrieb einen von mehreren Abenden ab, regelt er das mit Ihnen.

**Siehe auch:** [Kurse](help:user.sessions.booking) · [Teilnahme an einem Kurs anfragen](help:user.sessions.requests)

### Teilnahme an einem Kurs anfragen

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

An manchen Kursen nimmt man auf Anfrage teil: Sie fragen an, und das Studio nimmt an oder lehnt ab.

**Schritte**

1. Öffnen Sie **Kurse**. Ein Kurs auf Anfrage zeigt **Teilnahme auf Anfrage** unter seinen Plätzen, und seine Schaltfläche heißt **Teilnahme anfragen**.
2. Tippen Sie auf **Teilnahme anfragen**, schreiben Sie eine **Nachricht (optional)** für die Person, die entscheidet, und tippen Sie auf **Anfrage senden**.
3. Der Kurs zeigt nun **Wartet auf das Studio**. Um die Anfrage zurückzunehmen, tippen Sie auf **Zurückziehen** und bestätigen mit **Zurückziehen**; **Behalten** ändert nichts.

**Gut zu wissen**

- Eine wartende Anfrage hält keinen Platz. Angenommen, wird Ihr Platz gebucht, wobei die Regeln des Kurses und was ihn bezahlt erneut geprüft werden, und Sie werden benachrichtigt. Ist der Kurs dann ausgebucht, wird die Annahme abgelehnt und die Anfrage wartet weiter, oder Sie kommen auf die Warteliste, wie der Betrieb es einstellt (**Kurse: Anfrage annehmen, wenn ausgebucht**).
- Anfragen enden 24 Stunden vor dem Beginn, sofern der Betrieb nichts anderes einstellt (**Kurse: Anfragen enden vor dem Beginn**); eine dann noch wartende Anfrage verfällt.
- Die Nachricht enthält höchstens 280 Zeichen, sofern der Betrieb nichts anderes einstellt (**Kurse: Länge der Nachricht einer Anfrage**); bei 0 wird keine Nachricht angeboten.
- Eine nicht angenommene Anfrage zeigt das am Kurs, mit dem Grund, wenn einer genannt wurde; Sie können erneut anfragen.
- Eine Kursreihe wird einmal angefragt, für alle ihre Termine, mit **Kursreihe anfragen** ([Eine Kursreihe buchen](help:user.sessions.course)).
- Kommt die Antwort nicht an, senden Sie erneut: Die Anfrage wird nie zweimal gesendet.

**Siehe auch:** [Kurse](help:user.sessions.booking)

### Meine Karten und Mitgliedschaften

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Ihre Karten, Probestunden, Einzelstunden und Mitgliedschaften im Betrieb, in dem Sie sind: was übrig ist und bis wann, und Ihre monatlichen Abonnements.

**Schritte**

1. Öffnen Sie **Kurse** und tippen Sie auf **Meine Karten und Mitgliedschaften**, oder tippen Sie es in **Meine Finanzen** an.
2. Jede Karte zeigt die übrigen von den verkauften Einheiten und den Tag, bis zu dem sie gilt; eine Mitgliedschaft mit Kontingent zeigt die in dieser Woche oder diesem Monat genutzten Einheiten.
3. Unter **Monatliche Abonnements** zeigt jedes seinen Preis pro Monat, den nächsten abgerechneten Monat und den Tag, an dem eine Pause, eine Kündigung oder ein Ende wirkt.

**Gut zu wissen**

- Was Sie haben, behält die Bedingungen seines Verkaufs: eine spätere Änderung des Produkts ändert hier nichts.
- Eine verkaufte, noch nicht bezahlte Karte zeigt **Wartet auf die Zahlung**; sie bezahlt eine Einheit, sobald ihre Zahlung beglichen ist.
- Pausierte Tage verschieben das Ende einer Karte um ebenso viele Tage; eine Einheit an diesen Tagen wird nicht von ihr bezahlt.
- Um ein Abonnement zu pausieren oder zu kündigen, wenden Sie sich an den Betrieb: Er nimmt die Änderung vor, und die Abrechnung folgt ihr.

### Eine online gekaufte Karte widerrufen

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Senden Sie eine Widerrufsmitteilung zu einer online gekauften Karte oder Mitgliedschaft und lesen Sie, was daraus wurde.

**Schritte**

1. Vor dem Kauf sagt das Fenster, bis wann hier eine Mitteilung zur Karte gesendet werden kann, dass keine Frist hinterlegt ist, oder dass ein einzelner Kurs an einem festen Termin ausgenommen ist.
2. Öffnen Sie **Kurse**, dann **Meine Karten und Mitgliedschaften**, oder das Kursverzeichnis unter **Ich**, wenn Sie kein Mitglied sind. **Online gekaufte Karten** zeigt Ihre Karten.
3. Tippen Sie auf **Diesen Kauf widerrufen**, lesen Sie, was abgesagt wird, schreiben Sie auf Wunsch eine Nachricht und tippen Sie auf **Mitteilung senden**.
4. Das Fenster zeigt, wann die Mitteilung einging, was zurückging und was noch offen ist. Derselbe Text bleibt unter **Online gekaufte Karten** stehen.

**Gut zu wissen**

- Kommende gebuchte Kurse, die die Karte bezahlt, werden abgesagt. Besuchte, versäumte oder zu spät abgesagte Kurse bleiben nach den Regeln des Betriebs genutzt.
- Was nicht genutzt wurde, wird mit einer Gutschrift gutgeschrieben. Die App bewegt kein Geld: Der Betrieb vermerkt, ob der Betrag erstattet oder als Guthaben behalten wurde.
- Ist keine Frist hinterlegt, wird Ihre Mitteilung aufbewahrt, und Ihre Karte bleibt unverändert, bis der Betrieb entscheidet.
- Für den Betrieb: Offene Mitteilungen stehen bei den Zahlungen, die noch zuzuordnen sind, und jede auf ihrer Rechnung. Wer die Abrechnung verwaltet, klärt sie; eine Mitteilung annehmen oder die Gutschrift erneut versuchen verlangt auch das Recht, Rechnungen auszustellen.

### Meine Hinweise

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Wenn der Betrieb Hinweise zu Einheiten sendet, werden Sie im Konto und per Push über die Kurse informiert, die Sie buchen: die bestätigte Buchung, eine Erinnerung vor dem Beginn, ein von der Warteliste für Sie freigehaltener Platz, ein abgesagter Kurs.

**Schritte**

1. Öffnen Sie **Kurse** und tippen Sie auf **Meine Hinweise**.
2. Schalten Sie **Wenn eine Buchung bestätigt ist** oder **Eine Erinnerung vor Beginn der Einheit** aus oder ein. Jeder Schalter wird sofort gespeichert.
3. Tippen Sie auf einen Eintrag in Ihrem Konto, um den Kurs zu öffnen, um den es geht.

**Gut zu wissen**

- Ein für Sie freigehaltener Platz und ein abgesagter Kurs werden immer mitgeteilt: Sie ändern, was Sie tun müssen oder was Sie bezahlt haben.
- Ein Push nennt nie den Kurs, die Zeit oder den Ort; der Eintrag in Ihrem Konto tut es.
- Eine Erinnerung wird kurz vor dem Versand erneut geprüft: Ein verschobener, abgesagter oder von Ihnen stornierter Kurs sendet keine, ebenso wenig eine nach der Buchung ausgeschaltete Erinnerung.
- Der Betrieb legt in seinen Einstellungen fest, wie lange vor einem Kurs die Erinnerung kommt (Kurse: wer gebucht hat, erinnern); 0 sendet keine.
- Erreicht ein Push Ihr Telefon nicht, bleibt der Eintrag in Ihrem Konto, und Ihre Buchung bleibt unberührt.
- Wenn Sie Kurse leiten, erscheinen drei weitere Schalter: Jemand bucht einen Ihrer Kurse nach der Stornofrist, jemand storniert seinen Platz danach, und einer Ihrer Kurse wird mangels Buchungen abgesagt. Jeder Eintrag öffnet die Teilnehmenden des Kurses. Was Sie selbst getan haben, wird Ihnen nicht mitgeteilt, und übernimmt eine andere Lehrkraft einen Kurs, gehen dessen Mitteilungen nicht mehr an Sie.
- Verkauft der Betrieb Karten, erscheint ein weiterer Schalter: **Meine Karte läuft bald ab**. Eine Karte, ein Probekurs oder eine befristet verkaufte Mitgliedschaft wird einmal im Konto und per Push gemeldet, wenn ihr letzter Tag näher rückt, mit ihrem Namen und diesem Tag; der Eintrag öffnet Ihre Karten und Mitgliedschaften, wo Sie verlängern. Nichts wird gemeldet, wenn Sie verlängert haben, sie verlängert oder aufgebraucht wurde oder ein laufendes Abo sie erneuert. Wie viele Tage vorher, legt der Betrieb in seinen Einstellungen fest (Kurse: auf das baldige Ende einer Karte hinweisen); 0 benachrichtigt niemanden.

### Termin buchen

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Bietet der Betrieb Termine an (eine Massage, eine Einzelstunde), buchen Sie einen in der freien Zeit einer behandelnden Person: eine Leistung, eine behandelnde Person oder egal wer, einen Tag und eine der freien Zeiten.

**Schritte**

1. Öffnen Sie **Kurse** und tippen Sie auf **Termin buchen**.
2. Wählen Sie unter **Was** die Leistung, unter **Mit wem** eine behandelnde Person oder **Egal wer**.
3. Wählen Sie einen **Tag**, dann eine der **Freien Zeiten**, und tippen Sie auf **Buchen**.

**Gut zu wissen**

- Die freien Zeiten ergeben sich aus den Arbeitszeiten der behandelnden Person, abzüglich dessen, was schon gebucht ist, mit der Zeit, die die Leistung davor und danach freihält. Der Betrieb legt diese Zeiten und den Abstand zwischen zwei freien Zeiten in seinen Einstellungen fest (Termine: Abstand zwischen freien Zeiten, freigehaltene Zeit davor, freigehaltene Zeit danach); eine Leistung kann auf ihrem Blatt unter **Terminzeiten** eigene festlegen.
- Verlangt eine Leistung eine Anzahlung (einen Anteil ihres Preises, vom Unternehmen oder im Blatt der Leistung unter **Terminzeiten** festgelegt), reserviert die Buchung die Zeit und stellt die Anzahlungsrechnung aus. Die Zeit bleibt so lange reserviert, wie das Unternehmen festlegt (30 Minuten, wenn nichts anderes eingestellt ist), und die Reservierung endet vor dem Ende der kostenlosen Stornierung. Bezahlen Sie die Rechnung in Ihren Finanzen: **Bezahlen** in der Bestätigung öffnet sie. Rechtzeitig vollständig bezahlt, ist der Termin bestätigt.
- Ist sie am Ende der Reservierung nicht bezahlt, wird die Zeit wieder frei und die Anzahlungsrechnung durch eine Gutschrift aufgehoben: Sie schulden nichts. Geld, das trotzdem eingeht, bleibt Ihr Guthaben beim Unternehmen, das vermerkt, ob es erstattet wurde oder als Guthaben bleibt; der Termin kommt nicht zurück.
- Eine Anzahlung wird nur verlangt, wo das Land des Unternehmens sie in Rechnung stellt (derzeit Frankreich und das Vereinigte Königreich); anderswo kann eine Leistung, die eine verlangt, nicht gebucht werden, und ihr Blatt sagt warum. Eine Zeit zu nah am Ende ihrer kostenlosen Stornierung wird nicht für eine Anzahlung reserviert, und Sie halten höchstens so viele unbezahlte Anzahlungen, wie das Unternehmen erlaubt (Termine: unbezahlte Anzahlungen pro Person, eine, wenn nichts anderes eingestellt ist).
- Für das Unternehmen: Eine Anzahlung, die nach dem Ende ihrer Reservierung bezahlt wurde, steht oben unter **Zahlungen zuordnen**, wo die Person, die die Abrechnung verwaltet, sie als **Erstattet** oder **Als Guthaben behalten** vermerkt.
- Ist ein Raum zugleich ein Platz, den Mitglieder buchen (ein Büro, ein Tisch), wird darin eine Zeit nur angeboten, solange niemand diesen Platz, die Ebene, auf der er liegt, oder einen Platz darin zu dieser Zeit gebucht hat. Ein anderer freier Raum derselben Art bietet die Zeit weiterhin an.
- **Egal wer** gibt die Zeit der ersten behandelnden Person, die sie frei hat, in einer festen Reihenfolge. Genannt werden nur Personen, die der Anzeige zugestimmt haben.
- Hat jemand anderes dieselbe Zeit kurz vor Ihnen gebucht, werden Sie informiert und Ihnen die **Nächsten freien Zeiten** angeboten: Tippen Sie eine an, um sie zu wählen.
- Bricht die Verbindung beim Buchen ab, tippen Sie auf **Erneut senden**: Sie werden nie doppelt gebucht.
- Ihr Termin erscheint danach unter **Kurse** wie ein Kurs für eine Person. Solange die kostenlose Stornierung läuft, öffnet **Verschieben** daneben die freien Zeiten derselben Leistung: wählen Sie eine und tippen Sie **Verschieben auf**. Eine Anzahlung, bezahlt oder noch reserviert, und der Preis gehen mit, und die alte Zeit ist wieder frei.
- **Stornieren** gibt die Zeit frei. Rechtzeitig storniert, wird eine bezahlte Anzahlung per Gutschrift erstattet; eine unbezahlte wird per Gutschrift storniert, wie am Ende ihrer Reservierung. Nach Ende der kostenlosen Stornierung storniert, oder wenn Sie nicht kommen, können die Regeln der Leistung die Anzahlung einbehalten: der Betrieb behandelt sie so, wie seine Inhaberin oder sein Inhaber es gewählt hat.
- Hat der Termin stattgefunden, wird Ihnen der Rest des Preises (der Preis abzüglich der Anzahlung) berechnet, mit Verweis auf die Anzahlungsrechnung; beide ergeben den Preis.
- Für den Betrieb: unter **Einstellungswerte**, unterhalb der Einstellungen der Termine und solange eine Anzahlung verlangt wird (vom Betrieb oder von einer seiner Leistungen), legt **Einbehaltene Anzahlungen bei später Absage** fest, wie eine einbehaltene Anzahlung behandelt wird: wie berechnet einbehalten, per Gutschrift storniert mit einer nicht steuerbaren Stornoentschädigung, oder per Gutschrift erstattet. Die für Ihr Land vorgeschlagene Behandlung ist vorausgewählt; stimmen Sie sie mit Ihrer Steuerberatung ab und tippen Sie dann **Diese Wahl bestätigen**. Bis dahin wird jede Anzahlung erstattet. Der Verlauf der Einstellungen hält fest, wer wann gewählt hat. Eine Gutschrift wird mit der Person wie jede Gutschrift ausgeglichen (erstattet oder mit einer Rechnung verrechnet); nichts wird automatisch erstattet.
- Unter **Ich** erscheint ein Termin als Termin, neben Ihren Kursen und Plätzen. Ein verbundener Assistent kann für Sie einen Termin buchen, nach denselben Regeln.

### Die Kundenakte eines Kunden führen

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Die Kundenakte eines Kunden hält Notizen zu ihm für einen Zweck fest, und die Einwilligungen, die er gegeben hat. Sie steht im Datensatz des Mitglieds, Reiter **Kundenakte**, und im Datensatz eines Rechnungskunden unter **Kundenakten**.

**Schritte**

1. Öffnen Sie den Kunden, dann **Kundenakte**.
2. Tippen Sie auf **Neue Akte**, nennen Sie ihren Zweck und tippen Sie auf **Speichern**.
3. Öffnen Sie die Akte und tippen Sie auf **Notiz hinzufügen**; tippen Sie auf eine Notiz, um sie zu berichtigen.
4. Tippen Sie auf **Einwilligung erfassen**: der Zweck, die Fassung des Dokuments, die Entscheidung und, wenn Sie sie für den Kunden erfassen, wo er sie gegeben hat.

**Gut zu wissen**

- Eine Fachkraft liest die Akte eines Kunden, solange ein Termin mit ihm bevorsteht, und einige Monate nach dem letzten; der Einrichtungsschritt **Kundenakten: Lesezeitraum** legt fest, wie viele. Ein Termin zählt, wenn jemand anderes ihn gebucht hat oder der Kunde gekommen ist.
- Danach öffnet nur eine Zuweisung durch die Aktenverwaltung die Akte. Eine als sensibel markierte Notiz lesen nur ihr Verfasser, eine zugewiesene Fachkraft und die Verwaltung.
- Eine Berichtigung überschreibt nie: jede Fassung bleibt. Hat jemand die Notiz geändert, seit Sie sie geöffnet haben, erfahren Sie es und öffnen sie neu.
- Jedes Öffnen einer Akte wird festgehalten. Eine Seite, die Sie nicht öffnen dürfen, sagt nur, dass sie Ihnen verschlossen ist.
- Eine Einwilligung gilt für die Fassung des Dokuments, die sie nennt; eine neue Fassung wird neu erfragt. Ein Widerruf ist eine neue Entscheidung, die früheren bleiben.
- **Wer die Akte dieses Kunden gelesen hat** öffnet eine Liste: wer etwas geöffnet hat, wann, aus welchem Grund, was geöffnet wurde und wie viele Notizfassungen, das Neueste zuerst; tippen Sie auf eine Zeile, um zu sehen, was diese Person gelesen hat. Nur Personen mit dem Recht **Zugriffe auf Kundenakten einsehen** sehen sie: der Inhaber und wem er es auf der Rollenseite gibt. Die Liste sagt nie, was in einer Akte steht, und öffnet keine.
- Die Aktenverwaltung kann die **Akte für den Kunden exportieren**, zum Beispiel wenn der Kunde darum bittet. Geben Sie den Grund an: Er wird aufbewahrt, und der Kunde kann ihn im Export seiner eigenen Daten lesen. Die Datei (JSON) enthält die Akten, jede Fassung der Notizen, die Einwilligungen und die Zuweisungen. Sie lässt weg und sagt es auch: ob das Unternehmen eine Akte länger aufbewahren muss und wer sie gelesen hat. Jeder Export steht in der Liste, wer gelesen hat.
- Eine exportierte, gedruckte oder weitergegebene Datei liegt außerhalb von DesKilo: Was hier später geändert oder entfernt wird, ändert diese Kopien nicht.

### Kundenakten aussondern

**Zielgruppe:** Administrator:in · Inhaber

Die Seite ist für alle da, die die Kundenakten verwalten, solange die Kundenakten eingeschaltet sind. Die Zeile „Kundenakten, deren Aufbewahrungsrichtlinie abgelaufen ist“ steht auf der Mitgliederseite und auf der Datenschutzseite.

Eine Akte, die das Ende ihrer Aufbewahrungsrichtlinie erreicht hat, ist **fällig**. Die Seite führt auf, was heute nach dem Tag des Betriebs fällig ist: um wessen Akte es geht, ihre Art, wann sie angelegt wurde, nach welcher Richtlinie und Fassung sie aufbewahrt wird, was mit ihr geschieht und seit wann sie fällig ist. Was in einer Akte steht, zeigt sie nie. Wurde eine Mitgliedschaft gelöscht, sind auch die Akten über diese Person fällig.

**Was jede Handlung tut**

- **Anonym gemacht:** der Inhalt und die Verbindung zum Kunden werden entfernt. Von einer anonym gemachten Akte bleiben ihre Art, die Richtlinie, nach der sie aufbewahrt wurde, und der Tag, an dem sie angelegt wurde.
- **Gelöscht:** die Akte wird mit allem, was darin steht, entfernt.
- **Archiviert:** die Akte bleibt und ist lesbar, wird aber nicht mehr geändert.

Anonym machen und Löschen lassen sich nicht zurücknehmen.

**Schritte**

1. Seite öffnen. Vorab ist nichts gewählt.
2. Akten ankreuzen oder alle wählen, die gezeigt werden und gehen können.
3. Auf die Schaltfläche tippen. Die Rückfrage nennt für jede Handlung die Zahl der Akten. Bestätigen.
4. Lesen, was aus jeder Akte wurde: erledigt, unverändert mit dem Grund, oder fehlgeschlagen. Jede Akte wird in diesem Moment noch einmal geprüft: eine, die sich seither geändert hat, gesperrt oder nicht mehr fällig ist, bleibt, wie sie ist.

Kommt keine Antwort an, sagt die Seite, dass sie das Ergebnis nicht kennt. Noch einmal fragen: es ist dieselbe Aussonderung, und nichts geschieht zweimal.

**Eine Akte bewahren: die Aufbewahrungssperre**

Eine Aufbewahrungssperre bewahrt Akten vor der Aussonderung, bis jemand sie aufhebt. Sie gilt für eine Akte oder für alle Kundenakten des Betriebs. Die Seite führt die bestehenden Sperren unter den Akten auf, die für den ganzen Betrieb zuerst: wer sie gesetzt hat, wann und warum, und bei einer Akte Kundin oder Kunde, Art, Tag und Zustand. Wer die Kundenakten verwaltet, sieht die Sperren, setzt sie und hebt sie auf; sonst wird niemandem eine gezeigt.

- **Setzen:** Tippe bei einer Akte auf **Sperre setzen** oder unter der Liste auf **Alle Akten sperren** und schreibe den Grund. Eine Sperre für alle Akten hält die Aussonderung bei allen an, solange sie besteht, was auch fällig ist.
- **Nachsehen:** Tippe bei einer gesperrten Akte auf **Warum sie bewahrt wird**.
- **Aufheben:** Tippe auf **Sperre aufheben** und schreibe den Grund. Das Aufheben selbst sondert nichts aus; eine fällige Akte, die keine andere Sperre bewahrt, lässt sich danach wählen. War jemand anderes schneller, sagt die Seite das.

**Einer Akte zur Prüfung eine Richtlinie zuweisen**

1. Tippe bei der Akte auf **Richtlinie zuweisen**. Gezeigt werden die geltenden Richtlinien für Akten ihrer Art, jede mit ihren Monaten und dem, was am Ende geschieht.
2. Wähle eine und bestätige. Das Zuweisen sondert nichts aus; von da an sagt die Richtlinie, wann die Akte fällig ist.

Hat jemand die Akte inzwischen geändert, sagt die Seite das und zeigt sie neu. Passt keine Richtlinie, legt eine an, wer die Einstellungen des Betriebs ändern darf, unter **Aufbewahrungsrichtlinien**.

**Gut zu wissen**

- Nichts wird von selbst ausgesondert. Eine Aussonderung beginnt immer mit einem Menschen auf dieser Seite.
- Ein späterer Tag zeigt, was bis dahin fällig wird. Diese Ansicht blickt nur voraus; aussondern lässt sich aus ihr nichts.
- Eine Akte, die eine **Aufbewahrungssperre** bewahrt, wird gezeigt und sagt das. Sie lässt sich nicht wählen und bleibt, solange die Sperre besteht.
- **Zu prüfen** führt die Akten auf, die keine Richtlinie aussondert, jede mit ihrem Grund: sie nennt keine Richtlinie, ihre Richtlinie ist zurückgezogen, noch nicht in Kraft, wurde seither geändert oder nennt keine Frist.
- Was nach einer Aussonderung bleibt: die Einwilligungen, die Liste, wer eine Akte geöffnet hat, und der Eintrag, dass ausgesondert wurde.
- Was nicht erfasst ist: Kopien außerhalb von DesKilo, etwa exportierte Dateien und Ausdrucke, und Sicherungen, bis sie ablaufen.
- Der Betrieb legt seine Fristen fest und steht für sie ein. DesKilo schlägt keine vor.

### Beschäftigung und Beschäftigte

**Zielgruppe:** Inhaber · Administrator:in
Ist die Funktion „Beschäftigte“ eingeschaltet, steht im Datensatz eines Mitglieds der Abschnitt **Beschäftigung** an der Stelle des Schalters. Er zeigt die Bedingungen von heute, die **nächste Änderung**, den **Verlauf** und ob ein **Bankkonto** angegeben ist. Von hier wird nichts gezahlt oder gebucht, und die App rechnet kein Brutto, kein Netto und keine Steuer: Der Betrag ist der, den das Lohnbüro angibt.

**Wer was liest**

- Du liest deine eigenen Bedingungen und dein eigenes Bankkonto.
- „Lohn einsehen“ liest die Bedingungen aller und ob ein Konto angegeben ist.
- „Lohn verwalten“ liest die Bedingungen und die Konten und ändert sie.
- Ein Inhaber, dessen Rolle keines der beiden Rechte hat, liest nur, ob ein Konto angegeben ist.
- Sonst hat niemand den Abschnitt.

**Eine Beschäftigung ändern** (mit „Lohn verwalten“)

- **Anstellungsbedingungen hinzufügen** ab einem Tag. Noch offene Bedingungen enden am Tag davor; das Formular sagt es, bevor du speicherst.
- **Diese Bedingungen berichtigen**, wenn etwas falsch angegeben wurde.
- **Beschäftigung beenden** mit ihrem letzten Tag. Bedingungen, die später beginnen würden, werden zurückgenommen; das Formular nennt sie.
- **Bankkonto angeben** oder sagen, dass es keines mehr gibt. Ein Konto, das die Prüfung nicht besteht, bleibt und ist gekennzeichnet.

Der Verlauf behält jede Fassung. Ein Betrag, den niemand angegeben hat, heißt „Betrag nicht angegeben“ und zählt nie als null. Hat jemand anderes die Beschäftigung geändert, während du geschrieben hast, sagt es das Formular, liest neu und behält deine Eingaben.

**Die Seite Beschäftigte** steht im Menü für alle, die eines der beiden Rechte haben. Sie führt für jede Person auf: seit wann, Betrag, Grundlage, Fälligkeitstag, Konto und nächste Änderung, mit einer Summe je Währung. Wer keinen Betrag hat, wird neben der Summe genannt.

**Abwesenheiten** stehen im selben Datensatz für alle, die Mitglieder verwalten dürfen, solange die Abwesenheiten eingeschaltet sind: eine Abwesenheit für diese Person beantragen, sie jetzt abwesend melden und das beenden, wenn sie zurück ist. Die Person sieht es unter Ich. Der Grund steht nicht im Datensatz.

### Teilnehmerliste

**Zielgruppe:** Administrator:in · Inhaber

Die für einen Kurs gebuchten Personen, wer gekommen ist und wer nicht: Checken Sie sie beim Eintreffen ein.

**Schritte**

1. Öffnen Sie **Teilnehmerliste** im Menü. Sie listet die Sitzungen des Tages mit der Zahl der Anwesenden und Gebuchten; **Meine** zeigt die Sitzungen, die Sie halten, **Alle** jede Sitzung (alle nur, wenn Ihre Rechte es erlauben); halten Sie keine Sitzung, öffnet die Liste mit allen und bietet **Meine** nur an, wenn Sie einen Raum halten. Die Pfeile wechseln den Tag.
2. Tippen Sie auf eine Sitzung. Ihre Personen stehen unter **Teilnehmende**, jede mit ihrem Status. In einem breiten Fenster stehen sie neben der Liste des Tages; ein weiterer Tipp zeigt die Personen einer anderen Sitzung.
3. Tippen Sie auf **Einchecken**, wenn eine Person eintrifft. Tippen Sie auf **Nicht erschienen** für eine Person, die nach Beginn der Sitzung nicht da ist, und auf **Rückgängig**, um sie wieder zu buchen.
4. Kommt jemand ohne Buchung oder möchte jemand einen Platz in einer kommenden Sitzung, tippen Sie auf **Kunden hinzufügen**. Geben Sie mindestens zwei Buchstaben des Namens ein und wählen Sie die Person, oder tippen Sie auf **Neuer Kunde** und geben Sie **Vorname** und **Nachname** ein. Das Fenster sagt, was jetzt geschieht und was bezahlt. Ist die Erfassung offen, tippen Sie auf **Hinzufügen und erfassen**: Die Person wird in einem Schritt gebucht und eingecheckt. Davor tippt, wer für Kunden bucht, auf **Buchen**, bei einem vollen Kurs auf **Auf die Warteliste setzen**.

**Gut zu wissen**

- Sie brauchen die Rechte **Teilnehmerlisten der Kurse sehen**, um eine Liste zu lesen, und **Anwesenheit in Kursen erfassen**, um einzuchecken. Administratoren haben sie standardmäßig; andere erhalten sie über die Rollenverwaltung.
- Das Team erfasst standardmäßig ab 30 Minuten vor dem Beginn (Einstellung **Kurse: Erfassung öffnet vor dem Beginn**); eine Person erfasst sich in der App ab 15 Minuten vorher bis zum Ende selbst (**Kurse: Selbsterfassung öffnet vor dem Beginn**, 0 schaltet es aus), nie über einen Platz, den das Team als nicht erschienen markiert hat. Wer zu früh eincheckt, liest, wann es öffnet: **Das Einchecken öffnet um 12:00.**
- Neben der Ankunftszeit nennt die Teilnehmerliste, wie erfasst wurde, wenn es nicht das Team war: **Über die App eingecheckt** für eine Person, die sich selbst erfasst hat, **Am Eingang eingecheckt** für einen Badge am Tablet am Eingang.
- Die Anwesenheit schließt standardmäßig 30 Minuten nach dem Ende (Einstellung **Kurse: Anwesenheit bleibt nach dem Ende offen für**): danach wird niemand mehr erfasst oder markiert, und wer nicht gekommen ist, gilt dann nach der No-Show-Regel des Betriebs als nicht erschienen.
- Nach dem Schließen kann eine als nicht erschienen markierte Person, die doch da war, noch zählen: Tippen Sie in ihrer Zeile auf **Verspätetes Einchecken melden**. Das ist eine Anfrage, über die die Validierenden entscheiden (Validierungsregel **Verspätetes Einchecken in einen Kurs**); die Zeile bleibt **Nicht erschienen**, bis sie angenommen ist. Angenommen, gilt die Person als eingecheckt und was ihr Platz verbraucht hat, kommt einmal zurück; abgelehnt, ändert sich nichts. Ein Platz wird einmal geprüft, und für die Anfrage gibt es keine Frist.
- Bei einer noch bevorstehenden Einheit unter **Meine** tippen Sie auf **Vertretung anfragen**, wenn Sie sie nicht geben können. Fügen Sie bei Bedarf einen Hinweis hinzu und tippen Sie auf **Anfrage senden**: Die Personen, die die Einheiten planen, erhalten sie einmal und entscheiden darüber (Validierungsregel **Vertretung für eine Einheit**). Sie bleiben die leitende Person, bis die Planung dies ändert; solange eine Anfrage offen ist, wird eine zweite für dieselbe Einheit abgelehnt.
- Über den Personen einer Einheit steht ihre **Notiz zur Einheit**: ein kurzer organisatorischer Hinweis (der Raum hat sich geändert, die Matten mitbringen), höchstens 500 Zeichen. Tippen Sie auf **Notiz schreiben** oder **Notiz bearbeiten** und dann auf **Notiz speichern**; die Notiz zeigt, wer sie zuletzt geschrieben hat und wann, und eine leere Notiz entfernt sie. Die leitende Person der Einheit und wer für alle leitenden Personen bucht, lesen und schreiben sie; eine andere leitende Person sieht nichts davon. Gesundheit oder Falldetails einer Kundin oder eines Kunden gehören nie hierher, sondern in die Kundenakte.
- Das Wort für die Personen folgt der Art des Betriebs (Teilnehmer, oder Kunden für eine Praxis oder einen Salon) und kann unter **Wortwahl** umbenannt werden.
- Ein spontaner Teilnehmer belegt einen Platz der Sitzung, und eine fehlende Karte hält an der Tür niemanden auf: Ein bezahlter Kurs nimmt, was die Person hält; gibt es nichts zu nehmen, bleibt der Platz **offen**. Dasselbe gilt, wenn Sie für jemand anderen buchen. Wer für sich selbst bucht oder sich selbst hinzufügt, braucht wie bisher eine Karte, ebenso jede Person, die Ihr Assistent hinzufügt.
- Wer die Abrechnung oder die Leistungen verwaltet, liest unter jedem Namen, was bezahlt hat, **Karte · noch 9** oder **Mitgliedschaft**, oder **Keine Karte · 20,00 € inkl. MwSt. offen**, und über den Personen, wie viele Plätze offen sind und mit welchem Betrag. Alle anderen sehen keinen Betrag und nichts zur Bezahlung. Ein offener Platz wird auf eine von drei Arten bezahlt, am Telefon im Menü der Zeile: **Karte verwenden**, wenn die Person eine hält, **Karte verkaufen**, deren Rechnung bezahlt sein muss, bevor die Karte zählt, oder **Diese Stunde berechnen**: Das stellt eine einzige Rechnung über den Kurs zu seinem Preis inkl. MwSt. aus und braucht das Recht, Rechnungen auszustellen. Ein Platz wird nie doppelt berechnet. Wird die Rechnung storniert, ist der Platz wieder offen; durch eine Gutschrift nicht. Ein rechtzeitig abgesagter Platz schuldet nichts, und eine schon ausgestellte Rechnung wird gutgeschrieben; ein spät abgesagter ohne Karte schuldet ebenfalls nichts. Wer nicht gekommen ist, schuldet den Kurs, außer Ihre Regeln sagen, dass ein Fernbleiben nichts kostet. Plätze, die gebucht wurden, bevor der Kurs einen Preis hatte, bleiben kostenlos.
- Ein Platz einer Kursreihe nennt die Kursreihe und ihren einen Betrag, **Kursreihe: Breathwork · 90,00 £ offen für die ganze Kursreihe**. **Diese Kursreihe berechnen** stellt eine einzige Rechnung über die ganze Kursreihe aus; von einem Abend aus beglichen, ist sie an allen bezahlt. Eine Karte bezahlt keine Kursreihe. Eine Kursreihe, die jemand storniert hat und noch schuldet, steht unter den Personen ihres ersten Termins, unter **Stornierte Kursreihen, noch offen**, und wird dort berechnet.
- Wer die Abrechnung verwaltet und die Teilnehmerlisten sieht, findet die offenen Plätze auch unter **Was auf Sie wartet**: wie viele es sind und was sie zusammen schulden, inklusive MwSt., auch die vergangener Tage. Die Zeile öffnet den Kurs, der am längsten wartet, und verschwindet, sobald jeder Platz bezahlt ist. Eine Kursreihe zählt einmal, mit ihrem ganzen Betrag.
- Ein neuer Kunde wird nur mit Namen geführt: ohne Anmeldung, ohne Abonnement, ohne Mitgliedschaft. Zwei Kunden gleichen Namens bleiben zwei Personen; wählen Sie also die gefundene, bevor Sie eine neue anlegen.
- Bricht die Verbindung ab, tippen Sie erneut auf **Hinzufügen und erfassen**: Die Person wird nie zweimal hinzugefügt.

### Raum reservieren

**Zielgruppe:** Administrator:in · Inhaber

Eine Fachkraft hält einen Raum für eine Zeit, und niemand sonst erhält dort einen Kurs, einen Termin oder eine Buchung.

**Schritte**

1. Öffnen Sie **Teilnehmerliste** oder im [Kalender](app:/calendar) **Kurse**, gehen Sie zum Tag und tippen Sie auf **Raum reservieren**.
2. Sagen Sie, wofür der Raum ist: **Einheiten des Betriebs** oder **Eigene Kunden der Fachkraft**. Nichts ist für Sie vorgewählt. Wer die Leistungen verwaltet, wählt auch die Fachkraft, oder **Reinigung oder Wartung**, um den Raum für niemanden zu sperren.
3. Stellen Sie Tag und Zeiten ein. Alle Räume stehen in der Liste: Freie lassen sich wählen, die anderen sind grau und nennen den Grund (was den Raum belegt und bis wann, oder eine Regel des Betriebs).
4. Wählen Sie einen Raum und tippen Sie auf **Reservieren**. Er steht dann an diesem Tag unter **Reservierte Räume**, im Kalender unter **Kurse** und für die Fachkraft unter **Meine Räume diese Woche** in **Meine**.
5. Tippen Sie auf eine Reservierung, um sie zu öffnen. **Reservierung verschieben** gibt ihr einen anderen Raum, Tag oder eine andere Zeit; **Reservierung stornieren** gibt den Raum frei.
6. In einer Reservierung für die Einheiten des Betriebs tippt die Planung auf **Hier einen Kurs planen**: Das Formular öffnet sich mit Raum, Tag, Zeit und Fachkraft.

**Gut zu wissen**

- Mit dem Recht **Räume reservieren** reserviert eine Fachkraft nur für sich selbst; sie braucht dafür ihren eigenen Eintrag als Fachkraft. Wer **Services & Pakete verwalten** hat, reserviert für alle und ist an die folgenden Regeln nicht gebunden.
- Zeiten, Vorlauf, kürzeste und längste Dauer, eigene Kunden und die Freigabe werden für den Betrieb und je Raum eingestellt (**Räume: Freigabe** und die Einstellungen daneben).
- Eine Reservierung, die auf eine Freigabe wartet, hält ihren Raum bereits. Verschiebt eine verwaltende Person sie, entscheidet jemand anderes darüber.
- Wer nur die Teilnehmerliste sehen darf, liest, dass ein Raum **Belegt** ist und wann, nie von wem oder wofür.
- Ein Kurs in einer Reservierung bleibt ein Entwurf, bis Sie auf **Veröffentlichen** tippen: Kunden sehen vorher nichts. Die Planung lehnt einen Kurs in einem Raum ab, den jemand anderes hält.
- Eine Reservierung, in der bereits Personen gebucht sind, wird weder verschoben noch storniert; Ihnen wird gesagt, wie viele es sind. Verschieben Sie diese Einheiten oder sagen Sie sie zuerst ab.
- Bricht die Verbindung ab, tippen Sie erneut auf **Reservieren**: Der Raum wird nur einmal reserviert.

**Siehe auch:** [Teilnehmerliste](help:user.sessions.roster) · [Stundenplan](help:user.sessions.timetable)

### Einen Raum für eigene Kunden mieten

**Zielgruppe:** Administrator:in · Inhaber

Eine Fachkraft, die einen Raum für eigene Kunden reserviert, zahlt seinen Preis. Sie liest ihn, bevor sie bestätigt, und findet ihn danach in der Reservierung.

**Schritte**

1. Tippen Sie unter den Räumen bei einem Raum auf **Mietpreise** und legen Sie fest, was eine Stunde, ein halber Tag oder ein Tag kostet, für alle Fachkräfte oder für eine davon.
2. Öffnen Sie eine Fachkraft und tippen Sie auf **Kunden wählen**: Ihre Räume stehen auf den Rechnungen dieses Kunden. Ohne ihn kann sie keinen Raum für eigene Kunden reservieren.
3. Reserviert eine Fachkraft einen Raum für **Eigene Kunden der Fachkraft**, zeigt das Formular den Preis, wie er zustande kommt und bis wann Stornieren kostenlos ist. Nichts wird gesendet, bevor der Preis gelesen ist.
4. Tippen Sie auf die Reservierung, um den Preis, das Berechnete und die Rechnung zu lesen. **Reservierung stornieren** sagt zuerst, was die Stornierung kostet.
5. Eine Fachkraft, die die Teilnehmerliste nicht sieht, öffnet **Meine Räume** im Menü oder im Kalender unter **Ich**.
6. Wer Rechnungen ausstellt, öffnet **Reservierte Räume** im Menü, wählt den Tag und tippt auf den gemieteten Raum. **Kunden wählen** legt dort fest, wer zahlt. Nach der Nutzung erstellt **Jetzt abrechnen** die Rechnung sofort statt zum üblichen Zeitpunkt; ihre Nummer steht dann dort, und **Rechnung öffnen** öffnet sie.

**Gut zu wissen**

- Den Preis lesen die Fachkraft und wer die Finanzen sehen darf. Wer nur die Leistungen verwaltet, liest, dass ein Preis gilt.
- Der Preis wird bei der Reservierung festgehalten: Spätere Preisänderungen ändern ihn nicht. Ändert er sich, während das Formular offen ist, sehen Sie sich zuerst den neuen an.
- Eine zu späte Stornierung kostet den Anteil, den der Betrieb festgelegt hat. Sie kostet nichts, wenn der Betrieb storniert oder den Raum selbst reserviert oder verschoben hat.
- Reserviert der Betrieb einen Raum für eine Fachkraft oder verschiebt er ihre Reservierung, wird sie benachrichtigt. Die Mitteilung nennt Raum und Zeit, nicht den Preis, und öffnet die Reservierung.
- Wer nur Rechnungen ausstellt, liest bei einem gemieteten Raum die Fachkraft, die Zeit und ob er abgerechnet ist, nicht die Notiz. Bei jeder anderen Reservierung steht **Belegt**. Verschieben oder stornieren kann diese Person nichts.
- Was eine Rechnung aufhält, steht unter **Jetzt abrechnen**: kein Kunde gewählt, keine Leistung in der Einstellung **Raummiete: Leistung auf der Rechnung**, oder der Preis wurde in einer anderen Währung vereinbart. Beheben Sie es und tippen Sie noch einmal: Eine Rechnung wird nie doppelt erstellt.

**Siehe auch:** [Raum reservieren](help:user.sessions.reserve-room)

### Teilnahmeanfragen

**Zielgruppe:** Administrator:in · Inhaber

Nehmen Sie die wartenden Anfragen zur Teilnahme an einem Kurs an oder lehnen Sie sie ab, und legen Sie fest, wie an einer Einheit teilgenommen wird.

**Schritte**

1. Öffnen Sie **Teilnehmerliste**. Solange Anfragen warten, steht **Teilnahmeanfragen** über dem Tag: Jede nennt die Person, den Kurs und seine Zeit, ihre Nachricht und wann sie verfällt. Die Anfragen einer Einheit stehen auch über ihren Personen.
2. Tippen Sie auf **Annehmen**: Die Person ist gebucht.
3. Oder tippen Sie auf **Ablehnen**, schreiben Sie einen **Grund (optional)**, den die Person liest, und tippen Sie auf **Anfrage ablehnen**.
4. Um festzulegen, wie an einer Einheit teilgenommen wird, öffnen Sie ihre Personen und wählen **Art der Teilnahme an dieser Einheit**: **Wie in der Leistung eingestellt**, **Platz buchen** oder **Auf Anfrage**. Die Wahl wird sofort gespeichert.

**Gut zu wissen**

- Es entscheidet, wer für alle bucht. Die Lehrperson der Einheit entscheidet auch über ihre eigenen Einheiten, wenn **Kurse: wer über eine Anfrage entscheidet** auf **Wer für alle bucht, und die Lehrperson für ihre Einheiten** steht. Niemand entscheidet über die eigene Anfrage.
- Die Annahme bucht den Platz, wobei die Regeln des Kurses und was ihn bezahlt erneut geprüft werden. Ein ausgebuchter Kurs lehnt die Annahme ab und die Anfrage wartet weiter, es sei denn, **Kurse: Anfrage annehmen, wenn ausgebucht** setzt die Person auf die Warteliste.
- Ein Grund enthält höchstens 500 Zeichen; ein längerer wird unter dem Feld gemeldet.
- Nehmen zwei Personen gleichzeitig für den letzten Platz an, geht eine Annahme durch, und der anderen wird gesagt, dass der Kurs ausgebucht ist.
- Eine unbeantwortete Anfrage verfällt, wenn die Anfragen vor dem Beginn enden. Die Person wird über jede Entscheidung benachrichtigt.
- Die Art der Teilnahme einer Leistung wird an der Leistung festgelegt (**Art der Teilnahme**), die des Betriebs in **Kurse: Art der Teilnahme**. Die eigene Art einer Einheit legt nur fest, wer die Leistungen verwaltet.

**Siehe auch:** [Teilnehmerliste](help:user.sessions.roster)

### Für einen Kunden buchen

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Das Team bucht jeden Kunden in einen kommenden Kurs oder einen Termin mit jedem Behandler; ein Behandler bucht Termine für Kunden in seinen eigenen freien Zeiten.

**Schritte**

1. Öffnen Sie **Teilnehmerliste** und tippen Sie in der Leiste auf **Für einen Kunden buchen**. Die Leistungen stehen unter **Kurse** und **Termine**.
2. Für einen Kurs tippen Sie auf ihn, dann auf einen seiner kommenden Termine: Jeder zeigt, wie viele Plätze belegt sind. Wählen Sie den Kunden oder tippen Sie auf **Neuer Kunde**, lesen Sie, was geschieht und was bezahlt, und tippen Sie auf **Buchen**.
3. Für einen Termin geben Sie mindestens zwei Buchstaben des Kundennamens ein und wählen den Kunden, oder tippen Sie auf **Neuer Kunde** und geben Sie **Vorname** und **Nachname** ein.
4. Wählen Sie unter **Was** die Leistung und unter **Mit wem** den Behandler. Wählen Sie einen **Tag**, dann eine der **Freie Zeiten**, und tippen Sie auf **Buchen**.

**Gut zu wissen**

- Einen Kunden in einen Kurs zu buchen, braucht **Reservierungen anderer verwalten** oder **Services & Pakete verwalten**.
- Vor dem Buchen nennt das Fenster die Karte oder Mitgliedschaft, die bezahlt, oder den Betrag, der offen bleibt. Ein voller Kurs setzt den Kunden auf die Warteliste; das verbraucht nichts von einer Karte.
- Eine Buchung ist kein Besuch: Als anwesend gilt der Kunde erst ab der Erfassung.
- Sie brauchen das Recht **Termine für meine Kunden buchen**, um mit sich selbst als Behandler zu buchen, oder **Reservierungen anderer verwalten** oder **Services & Pakete verwalten**, um mit jedem Behandler zu buchen. Das erste hat niemand standardmäßig; ein Inhaber vergibt es in der Rollenverwaltung.
- Mit dem Recht für Ihre eigenen Kunden werden unter **Mit wem** nur Sie angeboten, und der Server lehnt jeden anderen Behandler ab: „Sie können nur Ihre eigenen Termine buchen.“
- Die Suche zeigt nur Namen und wann Sie den Kunden zuletzt in einer Sitzung hatten. Sie zeigt weder Saldo noch Kundenakte.
- Eine Buchung, die Sie für einen Kunden anlegen und die der Kunde weder wahrgenommen noch bestätigt hat, öffnet Ihnen keine Kundenakte.
- Die freien Zeiten, die Anzahlung und die **Nächste freie Zeiten** folgen denselben Regeln wie ein Termin, den eine Person für sich selbst bucht.
- Ein neuer Kunde wird nur mit Namen geführt: ohne Anmeldung, ohne Abonnement, ohne Mitgliedschaft.
- Am Empfang, auf einem großen Fenster, tippen Sie auf einen kommenden Termin und dann auf **Neu zuweisen**, um ihn zur selben Zeit einem anderen Behandler zu geben: Wählen Sie den **Behandler** unter denen, die den Service anbieten, behalten Sie den Raum oder wählen Sie unter **Raum** einen anderen freien derselben Art, und tippen Sie auf **Neu zuweisen**. Der Kunde behält dieselbe Buchung. Sie können den Termin auch in die Zeile der anderen Fachkraft ziehen.
- Neu zuweisen erfordert **Reservierungen anderer verwalten** oder **Services & Pakete verwalten**. Der Server lehnt einen Behandler ab, der den Service nicht anbietet, der zu dieser Zeit nicht arbeitet oder nicht frei ist (er nennt seine nächste freie Zeit), und einen Raum, der dann nicht frei ist; bei einer Ablehnung ändert sich nichts.

### Kunden

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Die Personen, die zu Ihren Terminen kommen, als Tabelle: was jede besitzt und bis wann, ihr letzter Besuch, ihre späten Absagen und ihr Nichterscheinen.

**Schritte**

1. Öffnen Sie **Kunden** im Menü, in der Gruppe des Studios.
2. Geben Sie einen Teil eines Namens in den Filter ein, um jemanden zu finden, oder tippen Sie auf **Besitzt etwas**, um nur die zu behalten, die gerade eine Karte oder eine Mitgliedschaft besitzen.
3. Tippen Sie auf die Überschrift einer Spalte, um danach zu sortieren: **Bis** stellt das zuerst Endende nach oben.
4. Um vor jeder Buchung zu verkaufen, tippen Sie auf **Karte verkaufen**. Geben Sie den Namen des Kunden ein und wählen Sie ihn, wählen Sie das Produkt (jedes zeigt seinen Preis mit MwSt. und was es enthält) und tippen Sie auf **Karte verkaufen**. Die Rechnung wird geschrieben, und die Karte zählt, sobald sie bezahlt ist.
5. Für jemand Neues tippen Sie auf **Neuer Kunde** (am Telefon unter ⋮) und buchen den ersten Kurs oder Termin. Danach steht die Person in der Liste, und Sie können ihr eine Karte verkaufen.

**Gut zu wissen**

- Mitarbeitende mit **Reservierungen anderer verwalten** oder **Services & Pakete verwalten** sehen alle Kunden: Eine Person erscheint, sobald sie für einen Termin gebucht ist oder etwas besitzt. Unter **Besitzt** zeigt eine Karte die übrigen Termine, eine pausierte den Tag, an dem die Pause endet, und eine verkaufte, noch nicht bezahlte sagt es.
- Ein Praktiker mit **Teilnehmerlisten der Kurse sehen**, **Anwesenheit in Kursen erfassen** oder **Termine für meine Kunden buchen** sieht nur seine eigenen Kunden, mit ihrem letzten Besuch bei ihm. Er sieht nichts davon, was ein Kunde besitzt, keine späte Absage und kein Nichterscheinen.
- Die Spalte **Offen** und der Filter **Mit offenem Betrag** erscheinen nur für Personen mit **Workspace-Finanzen einsehen** oder **Rechnungen ausstellen & Zahlungen zuordnen**. Jede Währung steht in ihrer eigenen Zeile; Beträge in zwei Währungen werden nie addiert.
- Ein fehlendes Produkt legen Sie im Verkauf mit **Neue Karte oder Mitgliedschaft** an, wenn Sie die Leistungen verwalten dürfen. Ein Verkauf schreibt eine Rechnung: Sind Rechnungen an Kunden ausgeschaltet, wird er abgelehnt und sagt es. Bricht die Verbindung ab, tippen Sie erneut auf **Karte verkaufen**: Es wird nur einmal verkauft.

### Honorarabrechnungen

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Ein Honorar ist, was eine freie Lehrkraft für einen Termin oder eine Stunde verdient. Eine Abrechnung je Lieferant und Monat sammelt die gegebenen Stunden, sagt, was Sie dafür schulden, und sorgt dafür, dass Sie es nur einmal schulden.

**Schritte**

1. Öffnen Sie die Lehrkraft unter **Fachkräfte**. Tippen Sie bei einer Zusammenarbeit, die einen Lieferanten nennt, auf **Honorar festlegen** und wählen Sie **Je Termin** oder **Je Stunde**, den Betrag und den ersten Tag, für jede Leistung oder für eine. Es zählt das Honorar, das am Tag der Stunde gilt.
2. Öffnen Sie **Honorarabrechnungen** im Menü, wählen Sie Monat und Lieferant und tippen Sie auf **Abrechnung erstellen**. Jede Stunde ist eine Zeile mit Tag, Leistung, Minuten, Anwesenheit, Satz und Honorar; eine ausgefallene Stunde steht mit 0 da. **Aktualisieren** liest die Stunden und die Honorare neu.
3. Sehen Sie unter **Zu klärende Stunden** nach: Dort steht eine Stunde ohne Zusammenarbeit, ohne Honorar oder mit offener Anwesenheit, mit der Schaltfläche, die zum Fehlenden führt. Klären Sie sie, oder lassen Sie sie für die nächste Abrechnung.
4. Tippen Sie auf **Anpassung hinzufügen** für einen Betrag neben den Stunden, etwa Fahrtkosten. Mit einem Minuszeichen wird er abgezogen.
5. Wenn der Monat vorbei ist, tippen Sie auf **Abrechnung bestätigen**. Die Frage sagt, was geschuldet wird. Danach ändern sich die Zeilen nicht mehr, und jede Lehrkraft liest ihre eigenen.
6. Wenn die Rechnung des Lieferanten kommt, erfassen Sie sie unter **Einkäufe** und tippen Sie in der Abrechnung auf **Rechnung des Lieferanten verknüpfen**. Das geht vor und nach dem Bestätigen.

**Gut zu wissen**

- Was das Bestätigen bewirkt, legt die Einstellung **Honorare: beim Bestätigen einer Abrechnung** fest: Es entsteht sofort ein Beleg, oder es entsteht keiner und die Rechnung des Lieferanten wird erwartet. Ein hier erstellter Beleg ist Ihre eigene Aufzeichnung und keine Rechnung der Lehrkraft; er weist keine Steuer aus und wird erst geschuldet, wenn eine zweite Person ihn genehmigt hat.
- Eine Rechnung, die vor der Genehmigung verknüpft wird, tritt an die Stelle des Belegs. Eine, die danach verknüpft wird, wird dazu abgelegt und muss denselben Betrag haben und keine Steuer ausweisen. In beiden Fällen werden die Honorare einmal geschuldet.
- **Die Beträge weichen ab**: Lautet die Rechnung auf einen anderen Betrag, sehen Sie beide und die Differenz. Nehmen Sie sie an, wird die Rechnung geschuldet; gehen Sie zurück, ändert sich nichts. Wird eine verknüpfte Rechnung später geändert, zeigt die Abrechnung die Differenz: Korrigieren Sie den Beleg, solange er nicht genehmigt ist, oder übernehmen Sie die Differenz als Anpassung in die nächste Abrechnung.
- Wurde der Beleg abgelehnt, wird durch ihn nichts geschuldet: Tippen Sie auf **Beleg neu erstellen**, oder verknüpfen Sie eine andere Rechnung.
- Ein bestätigter Monat bleibt, wie er ist. Tippen Sie in der nächsten Abrechnung auf **Frühere Stunde korrigieren**, wählen Sie die Stunde und geben Sie das richtige Honorar ein: Nur der fehlende oder zu viel gezahlte Betrag kommt dort hinzu.
- Angestellte erhalten kein Honorar und keine Abrechnung. Ein Honorar, mit dem eine bestätigte Stunde abgerechnet wurde, lässt sich beenden, aber nicht ändern.
- DesKilo zahlt die Lehrkraft nicht, stellt ihre Rechnung nicht aus und behält keine Steuer ein.

### Datenschutzverzeichnisse

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Ein Unternehmen kann seine Datenschutzverzeichnisse führen: seine **Aufbewahrungsrichtlinien**, wie lange es aufbewahrt, was jede umfasst, und auf welcher Grundlage, und seine **Datenspeicher**, wo es personenbezogene Daten speichert, zu welchem Zweck und nach welcher Richtlinie. Ein Datenschutzhinweis und eine Aufbewahrungssperre nennen dann eine Richtlinie, statt sie in Worten zu beschreiben. Ein Unternehmen ohne Verzeichnis schreibt seine Aufbewahrung wie bisher in Worten. Die Funktion **Datenschutzverzeichnisse** schaltet dies ein.

**Schritte**

1. Öffnen Sie **Stammdaten**, dann **Aufbewahrungsrichtlinien**, und tippen Sie auf **Richtlinie hinzufügen**. Geben Sie einen Namen, die **Frist in Monaten** (leer, wenn die Grundlage die Frist bestimmt, etwa die Dauer eines Vertrags) und die **Rechtsgrundlage oder Grund** an und speichern Sie.
2. Öffnen Sie **Datenspeicher** und tippen Sie auf **Datenspeicher hinzufügen**. Geben Sie einen Namen und den **Zweck der Verarbeitung** an, wählen Sie seine **Aufbewahrungsrichtlinie** und speichern Sie.
3. Tippen Sie bei einem nicht mehr genutzten Eintrag auf **Stilllegen**; **Zurückgezogene Einträge** listet ihn, mit **Wieder aktivieren**.
4. Wenn Sie eine Aufbewahrungssperre setzen, wählen Sie neben ihrem Grund die **Aufbewahrungsrichtlinie**, der sie folgt.

**Gut zu wissen**

- Ein Datenschutzhinweis, der eine Richtlinie nennt, zeigt ihre Frist und Grundlage aus dem Verzeichnis. Eine später zurückgezogene Richtlinie bleibt auf den Hinweisen, Speichern und Sperren, die sie nennen; ein neuer Eintrag nennt nur eine aktive Richtlinie.
- Zwei aktive Einträge einer Art können keinen Namen teilen. Ein Eintrag wird nie gelöscht, nur zurückgezogen.
- Eine Frist ist eine ganze Zahl von Monaten von 1 bis 1200.

### Maßeinheiten

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Ihre Artikel, Angebote und Rechnungen werden in Einheiten gemessen, und manche Einheiten rechnen sich in andere um: 1 km sind 1000 m. Jeder Betrieb beginnt mit den üblichen Einheiten (Stück, g, kg, ml, cl, l, mm, cm, m, km, m², min, h); eigene ergänzen Sie selbst, etwa eine Kabeltrommel zu 50 m.

![](assets/help/images/user-workspace-settings--units.de.b800f8256.jpg)

**Schritte**

1. Tippen Sie in [Maßeinheiten](app:/settings/units), erreichbar über **Stammdaten**, auf **Neue Einheit**.
2. Füllen Sie **Einheitencode** (er lässt sich später nicht mehr ändern), **Ihre Bezeichnung der Einheit**, **Sie misst** und **Eine Einheit entspricht** in der Basiseinheit der Messgröße aus: 1000 für ein km in m, 0,001 für ein mm.
3. Optional tragen Sie **UN/ECE-Code (für E-Rechnungen)** ein, den E-Rechnungen mitführen (KMT für ein km).
4. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Eine Standardeinheit behält ihre Größe und ihren Faktor; Sie können ihr eine eigene Bezeichnung geben.
- Eine Einheit in Verwendung (ein darin gezählter Artikel, eine Lagerbewegung, ein Angebot oder eine Rechnungszeile) behält Größe und Faktor für immer: Eine Korrektur ist eine neue Einheit. Eine Einheit, die niemand verwendet, lässt sich archivieren (**Archivieren**) und wieder anzeigen (**Wieder anzeigen**).
- Eine Umrechnung ist exakt: 2,5 km sind 2500 m. Zwei Arten von Einheiten rechnen sich nie um, und ein Ergebnis, das sechs Nachkommastellen nicht fassen, wird abgelehnt, nie gerundet.
- Nur Inhaber und Administratoren mit der Berechtigung, die Einstellungen des Workspace zu ändern, pflegen die Einheiten.
- Die Einheiten sind immer da. Die Funktion **Maßeinheiten** unter **Funktionen** entscheidet, ob Angebote und Rechnungen Ihre eigenen Einheiten anbieten und ob die Auswahlfelder eines Artikels jede Einheit anbieten; solange sie aus ist, bieten sie nur die üblichen Einheiten an.

**Siehe auch:** [Papier der Dokumente](help:user.workspace.settings.paper)

### Geräte

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Ein Kassenterminal ist der kleine Bildschirm an der Theke, der Zahlungen annimmt. Sie verbinden es unter **Geräte** mit Ihrem Unternehmen: Die App liest den QR-Code des Terminals, zeigt, welches Terminal es ist, und gibt Ihnen den Code, der es mit einer Kasse verbindet. Das Terminal wartet dann auf Ihre Freigabe.

**Schritte**

1. Schalten Sie **Kassenterminals** unter **Funktionen** ein (es braucht **Kassensitzungen und Tagesabschluss** und ist aus, bis Sie es anfordern).
2. Halten Sie am Terminal die **BOOT**-Taste 3 Sekunden gedrückt: Es zeigt seinen QR-Code und seinen Code, etwa 3DNGP-UN9CG. Ein noch nicht eingerichtetes Terminal zeigt sie von selbst.
3. Halten Sie unter [Geräte](app:/settings/devices) den QR-Code vor die Kamera. Vergleichen Sie das Terminal und seinen **Fingerabdruck** mit dem Bildschirm des Terminals.
4. Wählen Sie die **Kasse**, der das Terminal dient, und tippen Sie auf **Verbindungscode erhalten**. Der Code gilt einmal, nur für dieses Terminal, so viele Minuten, wie Ihre Einstellungen vorgeben (standardmäßig 5).
5. Hat das Terminal den Code verwendet, erscheint es in der Liste als **Wartet auf Ihre Freigabe**. Tippen Sie auf **Freigeben**, prüfen Sie, dass der Bildschirm des Terminals den von der App genannten Fingerabdruck zeigt, und bestätigen Sie: Das Terminal ist **Verbunden**.

**Gut zu wissen**

- Nur der Inhaber des Unternehmens erhält einen Code, gibt ein Terminal frei oder entfernt es. Wer die Einstellungen öffnen darf, sieht die Liste.
- **Entfernen** beendet die Verbindung eines Terminals mit dem Unternehmen. Um es wieder zu nutzen, verbinden Sie es mit einem neuen Code.
- Den Code neben dem QR-Code einzutippen (wo es keine Kamera gibt) zeigt, welches Terminal es ist; zum Verbinden scannen Sie seinen QR-Code. Ein Terminal, dessen QR-Code zum Verbinden nicht angenommen wird, braucht zuerst die neue Firmware.
- Ein Terminal ohne WLAN (vorerst das Elecrow CrowPanel Advance 10.1) erreicht das Unternehmen über das Gerät, an dem es steckt. Stecken Sie es an einen Computer, ein Telefon oder ein Tablet, auf dem DesKilo geöffnet ist, und tippen Sie dort unter **Terminals an diesem Gerät** auf **Über dieses Gerät verbinden**; verbinden Sie es dann wie jedes Terminal mit seinem QR-Code, solange dieser Computer läuft.
- **Auf seinem eigenen Gerät geprüft**. Bevor ein Terminal ohne WLAN einen Code erhält, fordert das Gerät, an dem es angeschlossen ist, es über das Kabel auf zu beweisen, dass es das Terminal ist, dessen QR-Code Sie gescannt haben, und prüft, dass der Server Ihres Unternehmens antwortet. Scannen Sie seinen QR-Code auf diesem Gerät: Auf jedem anderen nennt Geräte das zu verwendende Gerät und vergibt keinen Code. Endet die Prüfung, sagt Geräte warum: Kein solches Terminal ist über dieses Gerät verbunden, eine andere App belegt einen Anschluss, der Server ist nicht erreichbar, das Terminal am Kabel ist ein anderes oder für einen anderen Server eingerichtet, oder nichts hat rechtzeitig geantwortet. **Erneut versuchen** prüft es noch einmal. Ein vergebener und noch nicht übernommener Code wird beim erneuten Scannen wieder gezeigt, nie ein zweiter; die App wartet, bis das Terminal ihn übernimmt, und **Erneut warten** wartet noch einmal.
- **Wartezeiten** unter **Terminals an diesem Gerät** legt in Sekunden fest, wie lange dieses Gerät auf die Antwort des Terminals auf seine Prüfung, auf die Antwort des Servers und auf die Übernahme des Codes durch das Terminal wartet (standardmäßig 10, 10 und 120, jeweils von 3 bis 900). Sie gelten nur auf diesem Gerät.
- **Von selbst wiedergefunden.** Ein Terminal, das über dieses Gerät verbunden ist, wird von selbst wieder verbunden, wenn es zurückkommt: nachdem sein Kabel gezogen und wieder eingesteckt wurde, nach dem Ruhezustand des Computers, an einem anderen Anschluss oder wenn DesKilo neu startet. Inzwischen zeigt **Terminals an diesem Gerät**, dass es gesucht wird, mit den bisherigen Versuchen; endet die Suche, steht dort, dass das Terminal nicht wiedergefunden wurde, und **Vergessen** beendet die Suche. Auch **Beenden** an einem Terminal beendet das. Ein Terminal, das Sie gerade von diesem Gerät aus installiert haben, wird beim Start verbunden, ohne erneut **Über dieses Gerät verbinden** zu drücken. Jeder Anschluss sagt, was er ist (der Installationsanschluss des Terminals, sein eigener USB oder ein Anschluss unbekannter Art) und warum er nicht nutzbar ist: Eine andere App belegt ihn, der Computer verweigert ihn, oder der Treiber des USB-Chips des Terminals ist nicht installiert. Im selben Fenster **Wartezeiten** legt **Ein Terminal wiederfinden** den ersten Versuch (nach 2 Sekunden), die längste Pause zwischen zwei Versuchen (60 Sekunden), das Ende der Suche (nach 60 Minuten) und die Wartezeit, bis sich ein Terminal an einem Anschluss meldet (12 Sekunden), fest. Sie werden nur auf diesem Gerät gespeichert.
- Ein Terminal mit Touchscreen, das der App folgt (Verwendung **auto**), zeigt ebenfalls einen wechselnden QR-Code und verbindet sich selbst wie ein Terminal ohne Touchscreen: Tippen Sie auf **Verbinden**, nichts ist einzugeben.
- Ein Code, den ein falsches Terminal zu oft vorlegt, ist verbraucht (standardmäßig 5-mal). Beide Zahlen stehen in den Einstellungen des Unternehmens: **Verbindungscode eines Geräts: Minuten** und **Verbindungscode eines Geräts: Versuche**.
- Ein Terminal verkauft nur für einen Kassierer, der es in seiner eigenen Anmeldung freigegeben hat. **Ein Kassierer bleibt an einem Kassenterminal angemeldet für** (standardmäßig 30 Minuten) legt fest, wie lange eine Freigabe gilt, nie länger als die Anmeldung des Kassierers; Abmelden beendet sie.
- **Auf einem Kassenterminal verkaufen.** In **Kassen und Schubladen** listet **Kassenterminals** die verbundenen Terminals für alle, die verkaufen dürfen. Ein Terminal, das **Bittet um einen Kassierer**, bietet **Auf diesem Terminal in meinem Namen verkaufen** an: Von da an verkauft es in Ihrem Namen bis zur angezeigten Zeit (**Sie verkaufen darauf bis** …). **Beenden** hält es an; das Terminal behält seinen Warenkorb und bittet erneut um einen Kassierer. Unter **Geräte** sagt jedes Terminal, wer darauf verkauft und bis wann, und der Inhaber kann es **Beenden**.
- Ein Terminal zeigt höchstens 6 Seiten des Layouts seiner Kasse und 24 Tasten je Seite. Ist das veröffentlichte Layout größer, sagt das die Karte des Terminals in **Geräte**, und das Terminal behält sein bisheriges Layout.
- **Vorschau auf dem Terminal** zeigt, was ein Terminal vom veröffentlichten Layout seiner Kasse zeigt, bevor Sie ein Terminal verbinden (sobald eine Kasse gewählt ist) und auf der Karte jedes Terminals: jede Seite in den Proportionen des Terminals, die Tasten, die es ausführt, und die Tasten, die es ausgraut, mit Grund: ein Artikel, der nicht mehr verkauft wird, eine Kategorietaste, deren Seite es nicht zeigt, oder eine Taste, die es noch nicht ausführt (nur an der Kasse der App).
- **Preisschild**. Auf der Karte eines verbundenen Terminals macht **Verwendung** es zu einer **Kasse** oder einem **Preisschild**. Ein Preisschild zeigt einen Artikel, unter **Angezeigter Artikel** aus den Artikeln gewählt, die das Unternehmen verkauft: seinen Namen und seinen Preis, jede Minute neu gelesen. Es verkauft nichts und fragt nach keinem Kassierer. Ein Terminal, das eine Zahlung hält, bleibt eine Kasse, bis diese Zahlung geklärt ist. Ein Artikel, der nicht mehr verkauft wird, lässt das Schild leer; erreicht das Terminal den Server nicht, behält es den letzten Preis und sagt, seit wann.
- **Platzanzeige**. **Verwendung** kann ein verbundenes Terminal auch zur **Platzanzeige** eines Platzes Ihres Plans machen, gewählt unter **Angezeigter Platz**: ein Sitz, ein Tisch, ein Raum oder eine Ebene. Das Terminal zeigt den Namen des Platzes, frei oder belegt mit der Zeit der Buchung, und die nächste Buchung des Tages; eine Buchung des Tisches, Raums oder der Ebene, die den Platz enthält, zählt auch. Es zeigt nie, wer gebucht hat. Es zeigt den Code des Platzes: Wer ihn mit der Deskilo-App scannt, checkt dort ein oder bucht, als er selbst. Erreicht das Terminal den Server nicht, behält es, was es zuletzt zeigte, und sagt, seit wann; einen Platz, den es nicht lesen konnte, zeigt es nie als frei.
- **Kiosk**. **Verwendung** kann ein verbundenes Terminal zum **Kiosk** einer Etage machen, gewählt unter **Angezeigte Etage**: ein Wandbildschirm am Eingang, der jeden Platz dieser Etage (die als Ganzes gebuchten Räume und Tische, dann die Sitze) frei oder belegt mit der Zeit der Buchung zeigt, und die nächste Buchung des Tages. Er zeigt nie, wer gebucht hat. Ein Tippen auf einen Platz öffnet seinen Code: Wer ihn mit der Deskilo-App scannt, checkt dort ein oder bucht, als er selbst; die Karte schließt sich nach einer Minute von selbst. Hat die Etage mehr Plätze, als das Terminal zeigt, sagt es das. Erreicht das Terminal den Server nicht, behält es, was es zuletzt zeigte, und sagt, seit wann; einen Platz, den es nicht lesen konnte, zeigt es nie als frei. Ein Terminal, das der App folgt (das 10,1-Zoll-Board), wechselt hier zwischen **Kasse** und **Kiosk**, ohne neue Installation.
- **Ein Board ohne Touchscreen** (das kleine Board) verbindet sich selbst. Einmal für sein Netzwerk eingerichtet, zeigt es seinen QR-Code von selbst: Scannen Sie ihn, wählen Sie die Kasse und tippen Sie auf **Verbinden**. Nach wenigen Sekunden erscheint es als **Wartet auf Ihre Freigabe**: Geben Sie es frei und wählen Sie dann unter **Verwendung**, ob es ein **Preisschild** oder eine **Platzanzeige** ist, und das Board zeigt es. Sein QR-Code ändert sich bei jedem Anzeigen und alle paar Minuten, solange er angezeigt wird: Nur der QR-Code, den es jetzt zeigt, verbindet es.
- Ein Terminal, das eine Zahlung hält, die es nicht belegen konnte, zeigt das auf seiner Karte: Betrag, Beleg und seit wann. **Entfernen** entfernt es trotzdem, nachdem Sie bestätigt haben, welchen Beleg Sie an der Kasse prüfen; ein Code, der es mit einer anderen Kasse verbinden würde, wartet, bis diese Zahlung geklärt ist.
- Die Karte jedes Terminals zeigt seine Firmware und **Letzter Kontakt** mit Datum und Uhrzeit, zu der der Server zuletzt von ihm gehört hat, oder **Noch kein Kontakt**. Das ist eine Zeit, kein Zeichen, dass das Terminal gerade an ist: Lesen Sie sie mit Blick auf die Uhr.
- Ein Code enthält nie 0, O, 1, I oder L. Ein falsches Zeichen oder zwei vertauschte werden sofort abgelehnt, in Worten unter dem Feld; Groß- und Kleinschreibung, Leerzeichen und Bindestriche spielen keine Rolle.

### Auf ein Terminal installieren

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Ein neues Terminal, oder eines, das neu beginnen soll, wird von dem Computer aus installiert, an dem es steckt: Die App schreibt die Firmware und die Einstellungen des Terminals über das USB-Kabel, ohne weiteres Programm.

**Schritte**

1. Stecken Sie das Terminal mit einem datenfähigen USB-Kabel an dieses Gerät. Es erscheint unter **Terminals an diesem Gerät** in [Geräte](app:/settings/devices).
2. Tippen Sie neben seinem Anschluss auf **Auf ein Terminal installieren**.
3. Tippen Sie auf **Paketdateien wählen** und wählen Sie install.json und die darin genannten Abbilder, so wie der Firmware-Build sie für Ihr Terminal packt.
4. Prüfen Sie das **Terminalmodell**, wie auf dem Terminal aufgedruckt. Wählen Sie seine **Verwendung** und die **Sprache des Bildschirms**.
5. Geben Sie bis zu drei WLAN-Netze und ihre Passwörter ein, in der Reihenfolge, in der das Terminal sie versucht.
6. Tippen Sie auf **Installieren**. Die App zeigt jeden Schritt: das Terminal im Download-Modus, das geprüfte Paket, das Schreiben, den Neustart.

**Gut zu wissen**

- Das Terminal erreicht die Installation, bei der diese App angemeldet ist, mit deren öffentlichem Schlüssel: Sonst ist nichts einzugeben.
- Ein Paket für ein anderes Terminalmodell oder einen anderen Chip wird abgelehnt, bevor etwas geschrieben wird. Ebenso ein Abbild, das nicht dem entspricht, was das Paket angibt.
- Jedes Abbild wird nach dem Schreiben vom Terminal zurückgelesen. Liest sich eines nicht gleich zurück, wird das Terminal nicht damit neu gestartet: Versuchen Sie es erneut.
- Was das Terminal enthielt, wird ersetzt, auch seine WLAN-Netze. Verbinden Sie es danach mit seinem QR-Code, wie oben.
- Unter Windows braucht der USB-Chip des Terminals zuerst seinen Treiber (die meisten Terminals haben einen CH340 oder einen CP2102). Ein Terminal ohne Treiber, ein Anschluss, den eine andere App nutzt, und ein Anschluss, den der Computer verweigert, werden jeweils in Worten gesagt.
- Bevor etwas geschrieben wird, liest die App den ganzen Speicher des Terminals in eine Sicherung auf diesem Gerät. Die Sicherung enthält die Anmeldung des Terminals und seine WLAN-Einstellungen: Sie ist verschlüsselt, nur dieses Gerät kann sie lesen, und sie wird gelöscht, sobald die Installation abgeschlossen ist, wenn das Terminal vergessen wird, oder nach den Tagen, die unter **Wartezeiten** › **Abschluss einer Installation** eingestellt sind.
- Die App liest den Chip des Terminals, seine Revision und seine Adresse und zeigt sie an. Mehrere Terminalmodelle teilen sich einen Chip: Dann fragt die App **Welches Terminal ist das?**, bevor etwas geschrieben wird.
- Eine unterbrochene Installation (Kabel gezogen, Computer im Ruhezustand) bietet am selben Anschluss **Fortsetzen** an: Sie geht ab ihrem letzten zurückgelesenen Schritt weiter. **Neu beginnen** gibt sie auf und löscht ihre Sicherung.
- Ein Terminal an seiner USB-Verbindung (das CrowPanel P4) ist fertig, sobald es sich nach dem Neustart meldet, seinen Stand nennt und seinen ersten Bildschirm in seiner Verwendung zeigt. Jeder dieser Schritte hat seine eigene Wartezeit unter **Wartezeiten** › **Abschluss einer Installation**, und der Schritt, auf den gewartet wird, wird genannt. Ein Terminal im WLAN ist mit seinem Neustart fertig.
- **Aktualisieren** schreibt ein neueres Paket desselben Terminals und behält seine Einstellungen, seine Identität und seine nicht abgerechneten Verkäufe. **Reparieren** schreibt dieselbe Version erneut und behält sie ebenfalls. Beide fragen nicht nach den Netzen.
- **Konfigurieren**, neben einem Terminal, das sich gemeldet hat, wählt seine Verwendung, seinen Ort oder seine Anzeige wie auf seiner Karte, ohne es zu beschreiben; dann wartet die App, bis das Terminal seine neue Verwendung zeigt.

### Ein Terminal aktualisieren

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Die Firmware eines Terminals wird über die Verbindung aktualisiert, die es nutzt. Ein Terminal im WLAN holt sich eine neuere Firmware selbst. Ein Terminal an seiner USB-Verbindung (das CrowPanel P4) sucht nicht danach: Es wird aus der App über sein Kabel aktualisiert. In beiden Fällen behält das Terminal seine Einstellungen, seine Identität und seine nicht abgeschlossenen Verkäufe, und eine neue Firmware, die nicht richtig startet, macht das Terminal selbst wieder rückgängig.

**Schritte** (ein Terminal an seiner USB-Verbindung)

1. Stecken Sie das Terminal mit einem datenfähigen USB-Kabel an dieses Gerät. Es erscheint unter **Terminals an diesem Gerät** in [Geräte](app:/settings/devices) und nennt die Firmware, die es ausführt.
2. Tippen Sie neben seinem Anschluss auf **Aktualisieren**.
3. Tippen Sie auf **Paketdateien wählen** und wählen Sie install.json und die darin genannten Abbilder einer neueren Version für dasselbe Terminalmodell.
4. Tippen Sie auf **Aktualisieren**. Die App zeigt jeden Schritt wie bei einer Installation, und das Terminal ist fertig, sobald es sich nach dem Neustart meldet und seinen ersten Bildschirm zeigt.

**Gut zu wissen**

- **Aktualisieren** schreibt nur eine neuere Version als die, die das Terminal ausführt. Ein Paket, das nicht neuer ist, oder ein Terminal, dessen Version noch nicht bekannt ist, wird abgelehnt, bevor etwas geschrieben wird: Verbinden Sie das Terminal zuerst oder installieren Sie es.
- **Über WLAN** sucht ein Terminal eine Minute nach dem Start nach einer Aktualisierung, danach alle sechs Stunden. Es nimmt nur eine Aktualisierung an, die mit einem Schlüssel signiert ist, dem seine Firmware vertraut, die für sein eigenes Terminalmodell und seinen Chip gebaut ist, neuer ist als die laufende Version und nicht unter der niedrigsten erlaubten Version liegt. Eine Firmware, die keinem Schlüssel vertraut, nimmt nie eine Aktualisierung über WLAN an.
- Das Terminal schreibt die neue Firmware neben die laufende, während es weiter verkauft, und prüft sie vollständig, bevor es sie verwendet. Ein abgebrochener Download wird bis zu dreimal erneut versucht; ein gescheiterter ändert nichts, und das Terminal läuft mit seiner Firmware weiter.
- Das Terminal startet erst in die neue Firmware neu, wenn nichts im Gang ist: keine gesendete und unbeantwortete Zahlung, keine aufbewahrte und nicht abgeschlossene Zahlung, kein Warenkorb und kein Bildschirm in Benutzung. Bis dahin wartet es. Für die Aktualisierung wird nichts gelöscht.
- **Rückkehr zur vorherigen Firmware.** Nach dem Neustart ist die neue Firmware auf Probe. Ihre Aufzeichnungen müssen sich öffnen lassen, und ihr Bildschirm sowie ihre Touch-Eingabe oder Tasten müssen sofort funktionieren; der Server muss innerhalb von sechs Versuchen im Abstand von 30 Sekunden antworten. Bis dahin wird keine Zahlung angenommen und keine Aufzeichnung geändert. Schlägt eine Prüfung fehl oder startet das Terminal neu, bevor die Firmware angenommen wurde, kehrt das Terminal selbst zu der Firmware zurück, von der es kam. Eine Aktualisierung über WLAN bringt nie eine ältere Version.
- **Reparieren** schreibt die Version, die das Terminal ausführt, über sein Kabel erneut, nachdem es nicht starten konnte oder seine Prüfungen nicht bestanden hat: der Weg zurück für ein Terminal, das nicht mehr hochfährt. Auch ein Terminal, dessen Version nicht bekannt ist, lässt sich reparieren. Ein Paket einer anderen Version wird abgelehnt.
- **Aktualisieren** und **Reparieren** behalten die Einstellungen, die Identität und die nicht abgeschlossenen Verkäufe des Terminals und fragen nicht nach den WLAN-Netzen. Ein Paket, das sie überschreiben würde, wird abgelehnt, bevor etwas geschrieben wird. Vor dem Schreiben legt die App wie bei einer Installation eine Sicherung des Terminalspeichers auf diesem Gerät an, und eine abgebrochene Aktualisierung bietet am selben Anschluss **Fortsetzen** oder **Neu beginnen** an.

### Organisation

**Zielgruppe:** Inhaber

Ihr Unternehmen hat Standorte im Ausland, in einem anderen Land oder einer anderen Währung. Jeder davon ist ein Haus: ein eigenes Unternehmen mit den Regeln seines Landes, seiner Währung und seiner eigenen Buchhaltung. Zusammen bilden sie eine Organisation mit einem Hauptsitz.

**Schritte**

1. Öffnen Sie in [Workspace](app:/workspace-settings?section=business) unter **Betrieb** die **Organisation**.
2. Gehört das Unternehmen noch zu keiner Organisation, tippen Sie auf **Dieses Unternehmen zum Hauptsitz einer Organisation machen** und geben Sie ihr einen Namen.
3. Tippen Sie auf **Eines meiner Unternehmen hinzufügen**, um ein anderes Unternehmen, dessen Inhaber Sie sind, zu einem Haus der Organisation zu machen.
4. Tippen Sie neben einem Haus auf **Aus der Organisation nehmen**, um es wieder zu einem eigenständigen Unternehmen zu machen.
5. Tippen Sie neben einem Haus, dessen Inhaber Sie sind, auf **Zum Hauptsitz machen**. Der Inhaber eines anderen Hauses sieht dort **Die Organisation verlassen**.
6. Tippen Sie auf **Ein Haus im Ausland hinzufügen**, um ein eigenes Unternehmen in einem anderen Land oder einer anderen Währung anzulegen: Wählen Sie zuerst sein Land; Währung, Zeitzone und die Sprache seiner Dokumente werden daraus vorgeschlagen. Das Formular sagt, was übernommen wird, was inaktiv ankommt und mit Preisen zu versehen ist und was nicht übernommen wird. Tippen Sie auf **Das Haus anlegen**: Sie landen darin, und seine Startseite zeigt einmal, wie es entstand.
7. Im neuen Haus zeigt die Startseite seine erste Aufgabe: zuerst die Steuersätze seines Landes, dann **Ihre Preise festlegen** für die inaktiv angekommenen Leistungen und Pakete. Geben Sie jedem einen Preis (0 macht es kostenlos) und einen Satz und aktivieren Sie es; Beitragsstufen, Dokumentlayout und -links, Zahlungsangaben und Bankkonto legt das Haus selbst fest. Tippen Sie auf **Fertig**, wenn nichts mehr übrig ist.
8. Schalten Sie in einem Haus, das Ihnen gehört, **Mitglieder der anderen Häuser sind hier willkommen** ein, um ein Mitglied eines anderen Hauses der Organisation auf Anfrage sofort aufzunehmen, zu den Bedingungen dieses Hauses für neue Mitglieder. Aus: Die Anfrage wartet auf Ihre Entscheidung, die das Haus nennt, aus dem die Person kommt.

**Gut zu wissen**

- Jedes Haus zeigt sein Land, seine Währung und Ihre eigene Rolle dort. Wer ein Haus sonst noch besitzt, steht im Haus selbst.
- Ein Mitglied eines Hauses sieht die anderen Häuser der Organisation auf Ich unter **Weitere Häuser von** der Organisation und tippt auf **Um Aufnahme bitten**. Eine Frage sagt zuerst, was das bedeutet: Sein Profil wird für dieses Haus sichtbar, ein eigenes Unternehmen mit eigenen Bedingungen, Preisen und eigener Währung.
- Unter Ich stehen die Häuser zusammen unter dem Namen der Organisation: zuerst der Hauptsitz, dann nach Land.
- In einem Haus tippen Sie oben auf den Namen des Unternehmens, um in ein anderes Haus der Organisation zu wechseln.
- Beträge in verschiedenen Währungen stehen nebeneinander und werden nie addiert.
- Der Hauptsitz geht zuletzt: Nehmen Sie zuerst die anderen Häuser heraus.
- Nur ein Inhaber des Unternehmens und des Hauptsitzes darf die Organisation ändern.

**Siehe auch:** [Land](help:user.workspace.settings.country)

### Meine Unternehmen

**Zielgruppe:** Inhaber · Administrator:in

Sie führen zwei oder mehr Unternehmen und wollen auf einen Blick sehen, wo jedes heute steht. Die App öffnet **Meine Unternehmen**.

**Schritte**

1. Öffnen Sie die App: Wer zwei oder mehr Unternehmen führt, landet auf **Meine Unternehmen**, eine Karte pro Unternehmen.
2. Jede Karte zeigt die Buchungen des Tages (und die Sitzungen), die Entscheidungen, die auf Sie warten, und die offenen Rechnungen, mit den überfälligen und ihrem Betrag in der Währung des Unternehmens.
3. Tippen Sie auf eine Karte, um das Unternehmen zu öffnen; auf die Entscheidungen, um sie zu öffnen, oder auf die überfällige Zeile, um seine Rechnungen zu öffnen.

**Gut zu wissen**

- Beträge in verschiedenen Währungen werden nie addiert. Unternehmen mit derselben Währung erhalten eine eigene Summe, die sagt, wenn eines davon keine Zahl geliefert hat.
- Ein Unternehmen, dessen Zahlen Sie nicht lesen dürfen, sagt es, und eines, das nicht geantwortet hat, behält sein **Erneut versuchen**. Die anderen Karten werden trotzdem gezeigt.
- Heute ist der Tag jedes Unternehmens, in seiner Zeitzone.
- Schalten Sie **Im zuletzt genutzten Unternehmen öffnen** ein, um wie bisher im zuletzt genutzten Unternehmen zu öffnen. Diese Wahl wird auf diesem Gerät gespeichert.
- Wer nur ein Unternehmen hat, öffnet weiter darin. Der Inhaber kann die Seite mit der Funktion **Übersicht meiner Unternehmen** ausschalten.

**Siehe auch:** [Organisation](help:user.workspace.settings.organisation)

### Adresse im Briefkopf

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten Ihre Postadresse auf dem Papier, das der Space verschickt.

![](assets/help/images/user-workspace-settings--address.de.b800f8256.jpg)

**Schritte**

1. Tippen Sie in [Workspace](app:/workspace-settings?section=general) unter **Allgemeine Angaben** auf **Adresse des Workspace**: Es öffnet sich [Rechtliche Identität & E-Rechnung](app:/legal-identity).
2. Füllen Sie Straße, Postleitzahl und Ort aus und tippen Sie auf **Speichern**.

**Gut zu wissen**

- Die Adresse wird einmal eingegeben: Briefe, Rechnungen und E-Rechnungen nehmen sie von dort.
- Nur ein Inhaber kann sie ändern. Alle anderen, die diese Seite öffnen, lesen sie.

**Siehe auch:** [Land](help:user.workspace.settings.country)

### WhatsApp-Gruppe

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten, dass Mitglieder die WhatsApp-Gruppe Ihrer Gemeinschaft finden.

![](assets/help/images/user-workspace-settings-community--whatsapp-group.de.b254ff59b.jpg)

**Schritte**

1. Öffnen Sie in [Workspace](app:/workspace-settings?section=community) **Gemeinschaft und Einladungen**.
2. Fügen Sie den Einladungslink der Gruppe bei **Link zur WhatsApp-Gruppe** ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Der Link muss ein Einladungslink von chat.whatsapp.com sein, sonst sagt das Feld es.
- Lassen Sie es leer, um nichts anzuzeigen.

**Siehe auch:** [Einladungstext](help:user.workspace.settings.invitation-message)

### Einladungstext

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten, dass Einladungen nach Ihnen klingen, in jeder Sprache, die Sie nutzen.

![](assets/help/images/user-workspace-settings-community--invitation-message.de.b254ff59b.jpg)

**Schritte**

1. Öffnen Sie in [Workspace](app:/workspace-settings?section=community) **Gemeinschaft und Einladungen**.
2. Wählen Sie unter **Sprache der Nachricht**, in welcher Sprache Sie den Text bearbeiten.
3. Schreiben Sie den Text. Tippen Sie auf ein Etikett wie {firstName} oder {inviteLink}, um es dort einzufügen, wo der Cursor steht.
4. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Lassen Sie das Feld leer, um die eingebaute Nachricht in dieser Sprache zu verwenden.
- Die Zeile **Sprache der Nachricht** sagt nur, welcher Entwurf auf dem Bildschirm steht. Sie wird nicht gespeichert und öffnet sich jedes Mal mit der Sprache des Workspace.
- Die Etiketten werden beim Senden einer Einladung gefüllt. Der Code und der Link kommen von der App, fügen Sie sie also nicht selbst ein.

**Siehe auch:** [Jemanden per Nachricht einladen](help:user.workspace.code.invite)

### Neue Mitglieder gleich starten lassen

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten, dass alle, die beitreten, mit demselben Abonnement und derselben Regel beginnen, wenn ihre Tage aufgebraucht sind.

![](assets/help/images/user-workspace-settings-members--defaults.de.b800f8256.jpg)

**Schritte**

1. Öffnen Sie in [Workspace](app:/workspace-settings?section=membership) **Neue Mitglieder**.
2. Stellen Sie den Prozentsatz **Abonnement** mit den Schaltflächen Minus und Plus ein.
3. Wählen Sie **Gesperrt, sobald aufgebraucht**, **Nutzungsabhängig zahlen** oder **Muss ein Paket kaufen**.
4. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Bis Sie wählen, startet, wer selbst beitritt, bei 100 %, und Buchungen sind gesperrt, sobald das Kontingent aufgebraucht ist. In einem Bereich ohne buchbare Plätze beginnt man ohne Tarif.
- Setzen Sie den Anteil auf 0, steht dort **Kein Tarif**: Neue Mitglieder zahlen dann keine monatliche Gebühr.
- Wen Sie selbst anlegen, beginnt ohne Tarif, solange Sie im Formular keinen wählen.
- Das eigene Abonnement eines Mitglieds legen Sie später auf dessen Seite fest.

**Siehe auch:** [Das Abonnement eines Mitglieds](help:user.members.subscription)

### Die Kalender einrichten

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Ein Studio plant in Schritten von fünf Minuten, ein Büro bucht halbe Tage. Sagen Sie einmal, wie die Kalender Ihres Unternehmens aussehen und wann sie fragen. Das gilt für den Kalender, den Stundenplan, die Termine und die Kurse zum Buchen.

**Schritte**

1. Öffnen Sie [Workspace](app:/workspace-settings), tippen Sie auf **Betrieb** → **Einstellungswerte** und gehen Sie zu **Buchungen**.
2. Wählen Sie **Gezeigte Stunden** und **Tage einer Woche** und womit sich der Kalender öffnet: **Erste Ansicht am Computer** und **Erste Ansicht am Telefon**.
3. Stellen Sie **Schritt beim Verschieben** und **Dauer eines neuen Eintrags** auf die Minuten, in denen Ihr Unternehmen arbeitet.
4. Unter **Wofür eine Farbe steht** wählen Sie, ob eine Farbe den Kurs, die Person oder den Raum bedeutet.

**Gut zu wissen**

- **Vor dem Verschieben fragen** steht zu Beginn auf **Wenn es andere betrifft**: Ihre eigene Buchung verschiebt sich sofort, die Buchung einer anderen Person nach einer Rückfrage. **Rückgängig** nimmt eine Verschiebung zurück.
- Ist **Einträge direkt im Kalender ändern** ausgeschaltet, wird ein Eintrag zum Ändern geöffnet, und nichts lässt sich von Hand verschieben.
- **Platz für jede Stunde** kann mehr vom Tag auf einmal zeigen. Am Computer machen Strg und das Mausrad die Stunden für Sie selbst größer oder kleiner.

**Siehe auch:** [Tag, Woche, Monat und Liste im Kalender](help:user.reserve.calendar-views) · [Stundenplan](help:user.sessions.timetable)

### Wortwahl

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten, dass die App Ihre Wörter verwendet: einen anderen Namen für einen Platz, für einen Status auf dem Plan, für einen Tab.

![](assets/help/images/user-workspace-settings-wording.de.b800f8256.jpg)

**Schritte**

1. Öffnen Sie in [Workspace](app:/workspace-settings?section=appearance) **Darstellung und Bezeichnungen** und tippen Sie auf **Wortwahl**.
2. Finden Sie ein Wort mit **Wort suchen** oder tippen Sie auf **Nur geänderte**, um zu sehen, was Sie umbenannt haben.
3. Tippen Sie auf den Stift daneben und geben Sie Ihr Wort ein, je Sprache.

**Gut zu wissen**

- Das Wort des Produkts bleibt unter Ihrem sichtbar, sodass Sie sehen, was Sie ersetzen.
- **Zurücksetzen** entfernt Ihr Wort, statt das des Produkts zu kopieren. Der Begriff folgt dann dem Produkt, wenn sich dessen Wortlaut ändert.
- Die Begriffe sind danach gruppiert, wo sie erscheinen: **Legende**, **Der Bereich**, **Navigation**, **Buchung** und **Termine und Kurse**, wenn Ihr Unternehmen Termine oder Kurse anbietet.
- **Termine und Kurse** enthält, was Sie anbieten und wer es gibt. Ihre Unternehmensart bringt eigene Wörter mit: Die Leitenden eines Studios sind Lehrkräfte; eine Praxis gibt Termine bei Therapeuten; ein Salon gibt Termine bei Friseuren. Ein Wort, das Sie eingeben, ersetzt das Ihrer Unternehmensart. Unter jedem Wort kennzeichnet **Begriff Ihrer Unternehmensart** das Wort Ihrer Unternehmensart und **Produktbegriff** das des Produkts.

**Siehe auch:** [Farben](help:user.workspace.settings.colours)

### Farben

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten, dass die App Ihre Farbe trägt. Wählen Sie eine, und die App leitet daraus ihr helles und ihr dunkles Design ab.

![](assets/help/images/user-workspace-settings-colours--colours.de.b254ff59b.jpg)

**Schritte**

1. Öffnen Sie in [Workspace](app:/workspace-settings?section=appearance) **Darstellung und Bezeichnungen** und tippen Sie auf **Farben**. Die Zeile ist da, solange **Farben des Arbeitsbereichs** in den Funktionen eingeschaltet ist.
2. Tippen Sie auf eine der Farben oder geben Sie einen Code wie #0F766E bei **Farbe** ein.
3. Prüfen Sie **So sieht es aus**, in **Hell** und **Dunkel**.
4. Tippen Sie auf **Speichern**. **Produktfarben** entfernt Ihre.

**Gut zu wissen**

- Die App wahrt ihren eigenen Kontrast. Wäre eine Farbe irgendwo unlesbar, wird sie abgelehnt, und der Bildschirm nennt das Paar.
- Unter **Raumfarben** können Sie bis zu acht eigene Farben für die Räume auf dem Plan hinzufügen.
- Das DesKilo-Zeichen, die Farben der Platzzustände und das Banner der Produktivumgebung werden nie umgestaltet.

**Siehe auch:** [Muster](help:user.workspace.settings.pattern) · [Symbol und Emblem](help:user.workspace.settings.branding)

### Muster

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten, dass sich Ihr Space leicht von den anderen unterscheiden lässt, denen eine Person angehört.

![](assets/help/images/user-workspace-settings-colours--pattern.de.b254ff59b.jpg)

**Schritte**

1. Öffnen Sie [Farben](app:/settings/colours).
2. Tippen Sie unter **Muster** auf **Einfarbig**, **Streifen**, **Punkte**, **Raster** oder **Wellen**.

**Gut zu wissen**

- Das Muster zeichnet Ihre Farbe auf die Karte dieses Spaces in Ich, auf seinen Chip und während der Space sich öffnet.
- Es wird gespeichert, sobald Sie es antippen.

**Siehe auch:** [Farben](help:user.workspace.settings.colours)

### Symbol und Emblem

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten ein kleines Zeichen, das für den Space steht: Buchstaben auf einer Farbe oder Ihr eigenes Logo.

![](assets/help/images/user-workspace-settings-colours--branding.de.b254ff59b.jpg)

**Schritte**

1. Öffnen Sie [Farben](app:/settings/colours) und gehen Sie zu **Symbol**.
2. Geben Sie ein oder zwei **Buchstaben** ein, wählen Sie eine Farbe und tippen Sie auf **Speichern**.
3. Tippen Sie unter **Emblem** auf **Bild auswählen**, um Ihr Logo hinzuzufügen. **Entfernen** nimmt es weg.

**Gut zu wissen**

- Buchstaben auf einer Farbe sind in einem Workspace einmalig. Hat ein anderer Space schon dieselben, bittet die App Sie, die Farbe oder die Buchstaben zu ändern.
- Das Emblem steht im Menü unter dem Namen der App und während jemand diesen Space öffnet. Es wird höchstens 512 Pixel breit neu gezeichnet, und die eigenen Angaben des Fotos, etwa wo es aufgenommen wurde, werden nicht behalten.
- Das Emblem ersetzt nie das DesKilo-Logo.

**Siehe auch:** [Farben](help:user.workspace.settings.colours)

### Tisch-Transparenz

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie haben den Plan über ein Foto gezeichnet und möchten, dass der Raum durch die Möbel scheint.

![](assets/help/images/user-workspace-settings-appearance--desk-transparency.de.b254ff59b.jpg)

**Schritte**

1. Öffnen Sie in [Workspace](app:/workspace-settings?section=appearance) **Darstellung und Bezeichnungen**.
2. Ziehen Sie den Regler **Tisch-Transparenz**. Der Wert erscheint als *Deckkraft*.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Senken Sie die Deckkraft, damit das Hintergrundfoto einer Etage durch die Tische scheint.
- Stellen Sie sie auf 100 %, wenn die Plätze wichtiger sind als der Raum.

**Siehe auch:** [Räume, Tische und Plätze zeichnen](help:user.space.editor.rooms)

### Öffentliche Workspace-Seite

**Zielgruppe:** Inhaber

Sie möchten, dass Menschen außerhalb Ihres Spaces ihn finden und sehen, was er bietet.

Wählen Sie **Ausstattung** und **Barrierefreiheit** nur für Angaben, die Sie bestätigen können. Eine nicht angekreuzte Option veröffentlicht keine Information zu diesem Punkt; sie bedeutet nicht, dass der Betrieb unzugänglich ist. Die **Öffnungszeiten** folgen den konfigurierten Wochentagen, Arbeitszeiten und der Zeitzone eines Betriebs mit buchbaren Plätzen. Ändern Sie diese über **Verfügbarkeit bearbeiten**. Solange sie nicht konfiguriert sind, steht dort **Nicht veröffentlicht**. Ein Betrieb ohne buchbare Plätze kann seine üblichen Zeiten als Text in der eigenen Zeitzone angeben. Das sind regelmäßige Öffnungszeiten, keine Zusage aktueller Verfügbarkeit und kein Schließkalender. Das Speichern anderer Felder erhält diese Angaben; das Abwählen entfernt eine Angabe aus der veröffentlichten Liste.

![](assets/help/images/user-workspace-settings-public-page.de.b800f8256.jpg)

**Schritte**

1. Öffnen Sie [Öffentliche Workspace-Seite](app:/settings/public-page) oder tippen Sie in **Workspace** unter **Betrieb** darauf.
2. Schalten Sie **Im öffentlichen Verzeichnis sichtbar** ein.
3. Wählen Sie die Art des Gastgebers und füllen Sie **Beschreibung**, **Öffentliche Adresse**, **Öffentliche E-Mail**, **Öffentliche Telefonnummer** und **Website** aus.
4. Tippen Sie auf **Speichern und externe Ansicht öffnen**.

**Gut zu wissen**

- Felder mit **Aus den Arbeitsbereichsangaben** folgen den eigenen Angaben des Workspace. **Arbeitsbereichsangaben verwenden** stellt sie wieder her, nachdem Sie sie geändert haben.
- **Alle öffentlichen Daten auf die Arbeitsbereichsangaben zurücksetzen** ersetzt jedes Feld, das eine Entsprechung im Workspace hat.
- Administratoren können selbst wählen, ob sie als öffentliche Administratoren angezeigt werden.

**Siehe auch:** [Entdecken und das öffentliche Netzwerk](help:user.collaborate.discover)

### Die Rollenmatrix

**Zielgruppe:** Inhaber · Mitinhaber

Sie möchten festlegen, welche Berechtigungen jede Rolle hat. **Rollen** zeigt eine Karte je Rolle mit einem Haken für jede Berechtigung, die sie hat.

[Interaktives Beispiel auf Englisch](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=de-access) · Sam kann unterrichten, ohne die Konten des Studios einzusehen. Vergleichen Sie diese Rolle mit Sams eigenem Geschäftsbereich.

![](assets/help/images/user-roles-matrix.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Rollen](app:/roles).
2. Setzen oder entfernen Sie auf der Karte einer Rolle den Haken bei einer Berechtigung wie **Rollen & Berechtigungen verwalten**, **Mitglieder verwalten**, **Workspace-Einstellungen bearbeiten** oder **Rechnungen ausstellen & Zahlungen zuordnen**.

**Gut zu wissen**

- Jeder hat genau eine Basisrolle: Nutzer, Administrator, Mitinhaber oder Inhaber. Weitere Rollen kommen hinzu und nehmen nie etwas weg.
- Der Inhaber hat immer jede Berechtigung, deshalb ist diese Karte gesperrt. Ein Mitinhaber darf weniger haben.
- Wer keine Rollen verwalten darf, sieht die Matrix nur lesend, mit hervorgehobener **Ihre Rolle**.
- Eine Berechtigung wird vom Server an jeder Stelle geprüft, daher entfernt das Abwählen sie überall auf einmal.
- Der Eintrag **Rollen** erscheint, wenn die Funktion **Rollenverwaltung** eingeschaltet ist.

**Siehe auch:** [Rollen, die dieser Space festlegt](help:user.roles.space) · [Mitinhaber](help:user.roles.co-owners)

### Rollen, die dieser Space festlegt

**Zielgruppe:** Inhaber · Mitinhaber

Sie möchten Rollen, die zu Ihrem Space passen, etwa Gastgeber oder Buchhalter, zusätzlich zu den grundlegenden.

![](assets/help/images/user-roles-space.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie in [Rollen](app:/roles) auf **Die Rollen dieses Bereichs** oder öffnen Sie [Rollen dieses Spaces](app:/settings/roles-of-this-space). Dieser Bildschirm erscheint, wenn die Funktion **Rollen, die dieser Bereich festlegt** eingeschaltet ist.
2. Tippen Sie auf **Rolle hinzufügen**.
3. Geben Sie der Rolle einen Namen und wählen Sie dann, **Was sie ergänzt**.
4. Tippen Sie auf **Rolle speichern**.
5. Um sie einem Mitglied zu geben, öffnen Sie die Seite des Mitglieds, suchen Sie **Rollen** und tippen Sie auf **Rolle hinzufügen**.

**Gut zu wissen**

- Jede Rolle ergänzt Berechtigungen zu dem, was ihre Inhaber schon dürfen. Keine nimmt etwas weg, und der Inhaber behält immer jede Berechtigung.
- Eine Rolle, die Sie nicht mehr wollen, lässt sich beiseitelegen, indem Sie **In Gebrauch** ausschalten.
- Der Schlüssel der Rolle ändert sich nie: Die Personen, die sie haben, verweisen darauf.
- Niemand kann sich selbst eine Rolle geben. Eine Rolle, die Rollen verwaltet, kann nur der Inhaber vergeben.

**Siehe auch:** [Die Rollenmatrix](help:user.roles.matrix)

### Mitinhaber

**Zielgruppe:** Inhaber

Sie möchten, dass der Space weiterbesteht, falls Sie einmal zurücktreten.

**Schritte**

1. Öffnen Sie [Mitglieder & Tarife](app:/members) und wählen Sie das Mitglied.
2. Wählen Sie unter **Mit-Inhaberschaft** einen aktiven Mitinhaber oder einen Nachfolger.
3. Um jetzt zu übergeben, wählen Sie **Jetzt zum Inhaber machen**.

**Gut zu wissen**

- Ein aktiver Mitinhaber hat schon jetzt die Berechtigungen des Inhabers. Ein Nachfolger, angezeigt als **Nachfolge**, wartet und wird Inhaber, wenn er aktiviert wird oder der Inhaber geht.
- Geht der letzte Inhaber, wird der am besten geeignete Mitinhaber automatisch Inhaber, aktive vor Nachfolgern.
- Mitinhaber gehören zur Funktion **Mitinhaber**.

**Siehe auch:** [Mit-Inhaberschaft](help:user.members.co-ownership) · [Die Rollenmatrix](help:user.roles.matrix)

### Kiosk-Modus: ein Wand-Tablet für den Check-in

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten ein Tablet an der Tür, an dem sich Menschen mit einem Badge einchecken.

**Schritte**

1. Legen Sie ein Konto für das Tablet an, treten Sie damit dem Workspace bei und nutzen Sie in [Mitglieder & Tarife](app:/members) bei diesem Mitglied **Zum Kiosk-Gerät machen**.
2. Achten Sie darauf, dass **Kiosk-Modus** in [Funktionen](app:/features) eingeschaltet ist.
3. Öffnen Sie auf dem Tablet die App. Sie fragt **Kiosk-Modus starten?**. Tippen Sie auf **Kiosk-Modus starten**.
4. Ein Mitglied tippt auf einen Platz oder auf **Diese Etage** und hält ein Badge hin: eine Karte oder einen gedruckten QR-Code.

**Gut zu wissen**

- Der Kiosk-Modus startet nie von selbst. **Jetzt nicht — App normal öffnen** öffnet die App wie gewohnt, was bei der Einrichtung praktisch ist.
- Im Kiosk-Modus zeigt das Tablet nur den Plan. Um ihn zu verlassen, starten Sie das Tablet neu. Um das Konto wieder zu einem normalen Mitglied zu machen, nutzen Sie **Kiosk-Gerät** unter **Einstellungen** auf dem Gerät oder **Kiosk zu Mitglied zurücksetzen** in **Mitglieder & Tarife**.
- Das Blatt, das sich öffnet, nennt die Regel, der es folgt. An einem Schließtag sagt der Kiosk gleich zu Beginn „Der Workspace ist heute geschlossen“.
- Das Badge ist die Bestätigung: Es identifiziert das Mitglied, führt die Aktion aus, und der Bildschirm leert sich für die nächste Person. Ein Platz, den jemand anderes hält, zeigt, wer ihn hält, und verweist Sie auf die App.
- Wo das Unternehmen über ganze Räume und Etagen entscheidet, wartet eine am Tablet gebuchte Etage auf diese Entscheidung, wie in der App. Das Tablet sagt dann **Gebucht. Das Unternehmen entscheidet noch darüber.**
- Badges haben ihre eigenen Funktionen, **RFID-/NFC-Badges** und QR-Badges, beide unter **Kiosk-Modus**.
- Ein Wand-Tablet lässt sich hier nicht zeigen: Der Kiosk startet nur auf einem Gerät, das als solches markiert ist.
- Mit **Kurse und Termine** checkt das Tablet auch für Kurse ein. Ein Unternehmen mit Plätzen behält seinen Plan und erhält **Check-in für Kurse** in der Ecke; ein Studio ohne Plätze zeigt nur den Check-in am Eingang. Die Person zeigt ihren Ausweis vor und wird auf ihrem Platz im Kurs eingecheckt, der gerade zum Einchecken offen ist. Ein unbekannter oder entzogener Ausweis, eine Person ohne offenen Kurs und ein Tablet, das kein Kiosk-Gerät mehr ist, werden jeweils mit ihrem Grund abgelehnt. Kommt die Antwort nicht an, kann der Ausweis gefahrlos erneut vorgezeigt werden: Niemand wird doppelt eingecheckt.

**Siehe auch:** [NFC-Badge-Check-in](help:user.badges.nfc) · [Raum-QR-Codes (PDF)](help:user.workspace.export.space-qr)

### NFC-Badge-Check-in

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten, dass Mitglieder sich mit dem Antippen einer Karte einchecken, ohne Smartphone.

![](assets/help/images/user-badges-nfc.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [RFID-/NFC-Badges](app:/nfc-config).
2. Schalten Sie **NFC-Badge-Check-in aktivieren** ein.
3. Lesen Sie die Zeile **Dieses Gerät**: Sie sagt, ob dieses Gerät Karten lesen kann.
4. Geben Sie jedem Mitglied eine Karte in [Mitglieder & Tarife](app:/members): Öffnen Sie die Badges des Mitglieds, tippen Sie auf **Karte registrieren** und halten Sie die Karte an die Rückseite des Geräts.

**Gut zu wissen**

- Sie brauchen ein Android-Gerät mit NFC. iPads haben kein NFC, und QR-Badges funktionieren dort weiterhin.
- Die Badge-Verwaltung lässt Sie auch einen **Neuer Badge** ausstellen, einen **Widerrufen** und **Als PDF speichern** zum Drucken. Ein widerrufenes Badge lässt sich endgültig löschen.
- **Meldet mich an** ist standardmäßig aus: Ein Badge, das Sie eincheckt, meldet Sie nicht an, bis das Mitglied es wählt.
- Jedes Mitglied kann sein eigenes Badge auch in seinen persönlichen Einstellungen erstellen.
- Sicherheit der Badge-Anmeldung: Fehlgeschlagene PIN-Versuche aller Karten eines Workspaces teilen ein Limit, standardmäßig 50 innerhalb des Sperrfensters (standardmäßig 15 Minuten). In den Workspace-Einstellungen → Sicherheit kann ein Eigentümer das Limit auf 1–50 senken. Sobald es erreicht ist, pausiert die Badge-Anmeldung, bis die Versuche aus dem Zeitfenster fallen; Eigentümer erhalten eine Warnung in den Ereignissen. Andere Workspaces bleiben verfügbar.
- Beim Verwalten der Badges eines Mitglieds erscheint ein Hinweis zur PIN-Erneuerung, wenn die erfasste Länge unter dem aktuellen Minimum liegt oder unbekannt ist, weil die PIN vor der Längenerfassung gesetzt wurde. Ältere PINs bleiben bis zur Änderung durch ihren Inhaber gültig; die Verwaltung zeigt weder PIN noch Hash an.

**Siehe auch:** [Ein Wand-Tablet für den Check-in](help:user.kiosk.mode)

### Ein Dokument zur Bibliothek hinzufügen

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten Satzung, Anleitungen, Abschlüsse und Protokolle an einem Ort für die Mitglieder sammeln, die sie brauchen. Die Bibliothek enthält Links, keine Dateien.

![](assets/help/images/user-documents-add.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Dokumente](app:/documents) und tippen Sie auf die Plus-Schaltfläche.
2. Füllen Sie **Bezeichnung** und **Link (https://…)** aus.
3. Wählen Sie **Gespeichert auf**, **Kategorie** und **Sichtbar für**.
4. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Die Bibliothek braucht die Funktion **Dokumentbibliothek** und die Berechtigung, sie zu verwalten.
- Entfernen Sie ein Dokument über seinen Papierkorb: Es fragt zuerst **Dokument entfernen?**
- Mitglieder, die die Bibliothek öffnen dürfen, sehen die Dokumente, die sie sehen dürfen, nach Kategorie gruppiert.

**Siehe auch:** [Dokumenttitel](help:user.documents.title) · [Link](help:user.documents.url) · [Sichtbar für](help:user.documents.role)

### Dokumenttitel

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten, dass Mitglieder ein Dokument auf einen Blick erkennen.

**Schritte**

1. Tragen Sie im Formular zum Hinzufügen eines Dokuments die **Bezeichnung** ein.

**Gut zu wissen**

- Ein Dokument braucht einen Titel und einen https://-Link, sonst wird **Speichern** abgelehnt.
- Schreiben Sie ihn für die Leserin oder den Leser, denn es ist die Zeile, die sie in der Bibliothek sehen.

**Siehe auch:** [Ein Dokument zur Bibliothek hinzufügen](help:user.documents.add)

### Link

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten, dass sich das Dokument dort öffnet, wo es schon liegt.

**Schritte**

1. Fügen Sie den Freigabelink aus Ihrem Laufwerk bei **Link (https://…)** ein.

**Gut zu wissen**

- DesKilo speichert den Link, nicht die Datei. Die Zugriffsrechte werden weiter dort verwaltet, wo das Dokument liegt.
- Der Link muss mit https:// beginnen.

**Siehe auch:** [Gespeichert auf](help:user.documents.provider)

### Gespeichert auf

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten, dass Mitglieder sehen, wo das Dokument aufbewahrt wird.

**Schritte**

1. Wählen Sie **Gespeichert auf**: Google Drive, OneDrive, SharePoint, Dropbox, Nextcloud oder Link.

**Gut zu wissen**

- Es ist ein Etikett mit einem Symbol. Es wird nichts für Sie abgerufen.

**Siehe auch:** [Link](help:user.documents.url)

### Kategorie

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten, dass sich die Bibliothek wie ein aufgeräumtes Regal liest.

**Schritte**

1. Wählen Sie eine **Kategorie**: **Satzung & Rechtliches**, **Anleitungen & Handbücher**, **Finanzberichte**, **Protokolle** oder **Weitere Dokumente**.

**Gut zu wissen**

- Die Bibliothek gruppiert Dokumente unter diesen Überschriften und zeigt nur eine Überschrift, die ein Dokument enthält.

**Siehe auch:** [Sichtbar für](help:user.documents.role)

### Sichtbar für

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten manche Dokumente für alle und manche nur für den Vorstand.

**Schritte**

1. Wählen Sie **Sichtbar für**: **Alle Mitglieder**, **Admins und Inhaber** oder **Nur Inhaber**.

**Gut zu wissen**

- Der Server setzt es durch. Ein Mitglied, das ein Dokument nicht sehen darf, erhält es gar nicht erst.

**Siehe auch:** [Ein Dokument zur Bibliothek hinzufügen](help:user.documents.add)

### Den Space exportieren (XML)

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten eine Datei mit Etagenplan und Einstellungen, als Sicherung, zur Wiederverwendung oder zum Umzug in einen anderen Space.

![](assets/help/images/user-workspace-settings-tools--tools.de.b800f8256.jpg)

**Schritte**

1. Öffnen Sie [Workspace](app:/workspace-settings?section=tools) und gehen Sie zu **Vorlagen und Daten**.
2. Tippen Sie auf **Workspace exportieren (XML)**.

**Gut zu wissen**

- Sie enthält Einstellungen und den Etagenplan. Nie enthält sie Mitglieder, Buchungen oder Geldangaben, auch nicht den Einladungscode oder Zahlungszugangsdaten.
- Ist **Konfiguration in der Raumdatei** an, enthält die Datei auch Tarife, Umsatzsteuersätze, Regeln, Rollen und mehr.
- Die Datei wird auf Ihrem Gerät gespeichert.

**Siehe auch:** [Den Space importieren (XML)](help:user.workspace.export.space-import)

### Den Space importieren (XML)

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten eine exportierte Datei auf einen Space anwenden.

**Schritte**

1. Tippen Sie in [Workspace](app:/workspace-settings?section=tools) unter **Vorlagen und Daten** auf **Workspace importieren (XML)**.
2. Wählen Sie die Datei und lesen Sie die Vorschau: Etagen, Büros, Tische, Plätze und Konfiguration.
3. Tippen Sie auf **Ersetzen und importieren**.

**Gut zu wissen**

- Sie ersetzt den aktuellen Etagenplan und überschreibt die Einstellungen. Das lässt sich nicht rückgängig machen.
- Sobald ein Space Buchungen hat, wird nur die Konfiguration angewendet. Der Etagenplan bleibt erhalten, und die App sagt es.
- Eine Datei, die nicht lesbar oder nicht von DesKilo ist, wird mit einer klaren Meldung abgelehnt.
- Enthält die Datei eine Konfiguration und ist **Konfiguration in der Raumdatei** in diesem Space ausgeschaltet, fragt die App zuerst: **Aktivieren und übernehmen** wendet sie an, **Ohne Konfiguration importieren** importiert den Rest, und die Vorschau zeigt dann „Konfiguration: nicht übernommen.“ Nur wer die Konfiguration ändern darf, bekommt das Einschalten angeboten.

**Siehe auch:** [Den Space exportieren (XML)](help:user.workspace.export.space-xml)

### Die Konfiguration exportieren (PDF)

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten ein Dokument mit jedem Parameter, zum Lesen, Unterschreiben oder um es einem Steuerberater zu geben.

![](assets/help/images/user-workspace-export-reports.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Berichte](app:/reports?section=documents) und wählen Sie **Workspace-Dokumente**.
2. Tippen Sie auf **Konfiguration exportieren (PDF)**.

**Gut zu wissen**

- Es ist ein vollständiger Schnappschuss von Einstellungen, Mitgliedern und Etagenplan. Es ist ein Nachweis, keine Sicherung: Nur die XML-Datei lässt sich wieder importieren.

**Siehe auch:** [Den Space exportieren (XML)](help:user.workspace.export.space-xml)

### Arbeitsbereichsbericht

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten den Space als Dokument: seine Plätze, Preise und Regeln.

**Schritte**

1. Öffnen Sie [Berichte](app:/reports?section=documents) und wählen Sie **Workspace-Dokumente**.
2. Tippen Sie auf **Arbeitsbereichsbericht**.

**Gut zu wissen**

- Er wird aus der Workspace-Vorlage des Berichtseditors erstellt, sein Aussehen folgt also dem Design, das Sie gewählt haben.

**Siehe auch:** [Die Konfiguration exportieren (PDF)](help:user.workspace.export.config-pdf)

### Raum-QR-Codes (PDF)

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten eine QR-Karte an jedem Platz, Tisch, Büro und jeder Etage, damit Menschen durch Scannen buchen oder einchecken.

**Schritte**

1. Öffnen Sie [Berichte](app:/reports?section=documents) und wählen Sie **Workspace-Dokumente**.
2. Tippen Sie auf **Raum-QR-Codes (PDF)**.
3. Wählen Sie **Kartengröße**, **Größe des QR-Codes** und die **Informationen auf der Karte** und tippen Sie dann auf **Speichern**.
4. Drucken, schneiden und kleben Sie jede Karte an ihren Platz.

**Gut zu wissen**

- Es braucht die Funktion **Raum-QR-Codes**.
- Das Scannen einer Karte öffnet dasselbe Blatt, das der Kiosk zeigt.

**Siehe auch:** [Ein Wand-Tablet für den Check-in](help:user.kiosk.mode)

### Die Daten exportieren (Excel)

**Zielgruppe:** Inhaber · Administrator:in mit Berechtigung

Sie möchten Ihre Zahlen für eigene Auswertungen in einer Tabelle.

**Schritte**

1. Öffnen Sie [Berichte](app:/reports?section=documents) und wählen Sie **Workspace-Dokumente**.
2. Tippen Sie auf **Daten exportieren (Excel)**.

**Gut zu wissen**

- Sie kommt als eine ZIP-Datei: eine Arbeitsmappe mit einem Tab für Buchungen, Zahlungen, Rechnungen, Mitglieder und Etagenplan, ein Verzeichnis, das die Zeilen zählt, und die gespeicherten Dateien des Spaces.
- Es braucht die Funktion **Datenexport (Excel)** und die Berechtigung, Daten zu exportieren. Es ist nur ein Export: Nichts liest ihn wieder ein.

**Siehe auch:** [Den Space exportieren (XML)](help:user.workspace.export.space-xml)

### Standorte

**Zielgruppe:** Inhaber · Administrator:in

Sie betreiben mehr als eine Adresse und möchten, dass jede Etage und jedes Mitglied zum richtigen Standort gehört.

**Schritte**

1. Schalten Sie **Standorte** in [Funktionen](app:/features) ein.
2. Öffnen Sie [Standorte](app:/settings/sites) und tippen Sie auf **Standort hinzufügen**.
3. Füllen Sie **Name des Standorts**, **Straße und Hausnummer**, **Postleitzahl**, **Ort** und **Land** aus. Das Formular beginnt mit der Adresse Ihres Unternehmens: Ändern Sie sie in die des Standorts. Nur der Name ist Pflicht.
4. Speichern Sie und wählen Sie dann die Etagen, die dazugehören.

**Gut zu wissen**

- **Standorte** braucht keine Plätze: Auch ein Studio oder ein Laden mit einer zweiten Adresse schaltet die Funktion ein. Nur ein Unternehmen mit Plätzen hat Ebenen zu wählen.
- Der Standardstandort trägt die Adresse des Workspace. Der Heimatstandort eines Mitglieds ist die Adresse auf seinen Dokumenten.
- **Diesen Standort löschen** schickt seine Etagen und Mitglieder zurück an den Standardstandort.
- Ein Standort, der eine eigene juristische Person ist, kann seine eigene Registrierung und Umsatzsteuernummer tragen.

## Mitglieder, Tarife und Abrechnung

Dieses Kapitel richtet sich an Inhaber und Abrechnungsadministratoren. Es folgt dem Geld von der Person bis zur Preisliste: wer in Ihrem Space ist und in welchem Tarif, wie jeder Tarif bepreist ist, was Sie sonst noch verkaufen, wie Mitglieder Sie bezahlen und welche Kosten Sie selbst tragen.

In diesem Kapitel:
- [Mitglieder & Tarife](help:user.members.list): die Liste, die Mitgliederseite und alles, was Sie für eine Person einstellen können
- [Abrechnung](help:user.money.billing.fee-bands): Gebührenbänder, Abo-Stufen, Tagespakete und der Rechnungsplan
- [Leistungen und Zubehör](help:user.money.services.overview): die Extras, die Sie verkaufen
- [Zahlungshinweise und Online-Zahlungen](help:user.money.payments.methods): wie Mitglieder Sie bezahlen
- [Geplante Ausgaben](help:user.money.expenses.schedule): Kosten, die von selbst wiederkehren

### Mitglieder & Tarife

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten sehen, wer in Ihrem Space ist und in welchem Tarif, und jede Person öffnen, um ihre Einstellungen zu ändern.

![](assets/help/images/user-members-list.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Mitglieder & Tarife](app:/members) im Menü.
2. Lesen Sie jede Zeile: den Namen, den Anteil des Tarifs (oder **Kein Abo**), die Rolle und, wenn er vom Üblichen abweicht, einen Status: **Ausstehend**, **Pausiert** oder **Ausgetreten**.
3. Tippen Sie auf eine Zeile, um die [Mitgliederseite](help:user.members.page) dieser Person zu öffnen.

**Gut zu wissen**

- Haben Personen einen vollen Tarif, den niemand gewählt hat, nennt eine Zeile über der Liste ihre Zahl und die Kosten dieser Tarife im Monat. **Ansehen** nennt die Personen, **Diese Tarife entfernen** beendet die Tarife. Bereits fakturierte Monate bleiben unverändert.
- Wurden Leistungen oder Zahlungen einer Person ohne Konto nie gebucht, nennt eine Karte über der Liste ihre Zahl, die Person und den Betrag. **Alle buchen** bucht genau diesen Betrag, **Alle verwerfen** bucht nichts. Was eine Ihrer Prüfregeln einer anderen Person überlässt, bleibt offen, und eine Meldung nennt, auf wen es wartet. Hat sich seit dem Öffnen der Seite etwas geändert, wird nichts gebucht und die Karte zeigt den neuen Betrag.
- Eine Zeile zeigt außerdem die Chips **max** und **gleichzeitig**, wenn Sie ein [Reservierungslimit](help:user.members.reservation-limit) oder mehr als eine [gleichzeitige Reservierung](help:user.members.simultaneous) festgelegt haben.
- In der Liste steht keine E-Mail-Adresse; Sie finden eine Person über ihre Adresse und lesen sie auf ihrer Seite. Am Computer fügt **Spalten** über der Tabelle die Spalte mit der E-Mail hinzu, nur für Sie.
- Ein als Kiosk angemeldetes Wandtablet ist mit **Gerät** gekennzeichnet, ein Unternehmen, das Sie als verwaltetes Profil führen, mit **Unternehmen**. Die Filter **Personen**, **Geräte** und **Unternehmen** über der Liste zeigen jeweils nur eine Art.
- Je nach eingeschalteten Funktionen bietet die obere Leiste (Symbolschaltflächen mit Kurzinfo) **Alle Admins benachrichtigen**, **Verwaltetes Profil anlegen** und, für Inhaber, **Mitglied einladen** und **Abrechnung**.
- Administratoren erreichen diesen Bildschirm ebenfalls; die Bedienelemente, die Geld oder Rollen ändern, bleiben beim Inhaber.

**Siehe auch:** [Ein Mitglied einladen](help:user.members.invite) · [Abrechnung](help:user.money.billing.fee-bands)

### Ein Mitglied einladen

**Zielgruppe:** Inhaber

Sie möchten, dass jemand Ihrem Space beitritt.

**Schritte**

1. Tippen Sie in [Mitglieder & Tarife](app:/members) auf **Mitglied einladen**.
2. Teilen Sie die Workspace-ID oder ihren QR-Code, wie unter [Die Workspace-ID](help:user.workspace.code) beschrieben.
3. Wenn die Person den Beitritt anfragt, erscheint ihre Zeile als **Ausstehend**. Öffnen Sie sie und wählen Sie **Mitgliedschaft bestätigen** oder **Mitgliedschaft ablehnen**.

**Gut zu wissen**

- Beim Ablehnen können Sie einen kurzen Kommentar hinzufügen.
- Bis Sie entscheiden, hat die Person keinen Zugang zum Space.

**Siehe auch:** [Ausstehende und pausierte Mitglieder](help:user.members.pending) · [Ein verwaltetes Profil anlegen](help:user.members.managed)

### Ein verwaltetes Profil anlegen

**Zielgruppe:** Administrator:in · Inhaber

Jemand hat noch kein Konto, Sie möchten aber für diese Person buchen, Rechnungen stellen und alles verwalten. Sie legen ein Profil an, führen es selbst und übergeben es, wenn die Person beitritt.

![](assets/help/images/user-members-managed.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie in [Mitglieder & Tarife](app:/members) auf **Verwaltetes Profil anlegen**.
2. Tragen Sie die Identität der Person ein und speichern Sie. Die Mitgliederseite trägt dann einen Chip **Verwaltet**. In einem Bereich mit buchbaren Plätzen sagt **Tarif**, womit die Person beginnt: **Kein Tarif**, solange Sie keine Stufe mit ihrem Monatspreis wählen.
3. Um die Angaben später zu korrigieren, öffnen Sie die Mitgliederseite und wählen **Identität bearbeiten**.
4. Wenn die Person bereit ist, wählen Sie **An die Person übergeben**. Das erzeugt einen persönlichen Code, der an dieses Profil gebunden ist.
5. Sie haben es sich anders überlegt, bevor der Code verwendet wurde? Wählen Sie **Übergabe zurückziehen**.

**Gut zu wissen**

- Verlangt Ihr Bereich eine Freigabe für Tarifänderungen, wartet auch ein hier gewählter Tarif darauf: Bis dahin hat die Person keinen Tarif.
- Wer den Code verwendet, übernimmt das Profil mit seinen Reservierungen, Rechnungen und seinem Abo, sobald Sie die Mitgliedschaft bestätigen.
- An ein verwaltetes Mitglied kann niemand eine Nachricht senden, denn niemand würde sie lesen.
- Die Funktion muss unter [Funktionen](help:user.features.switch) eingeschaltet sein.

**Siehe auch:** [Die Mitgliederseite](help:user.members.page)

### Die Mitgliederseite

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten alles über eine Person auf einer Seite haben: wer sie ist, was sie gebucht hat, wie Sie sie erreichen, was sie schuldet und jede Einstellung, die Sie ändern können.

![](assets/help/images/user-members-page--top.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie in [Mitglieder & Tarife](app:/members) auf ein Mitglied.
2. Lesen Sie den oberen Teil der Seite: **Gerade jetzt** zeigt die nächsten Buchungen, danach folgen die Kontaktdaten und die finanzielle Lage.
3. Nutzen Sie die Schaltflächen unter dem Namen für eine schnelle Aktion. Je nach Funktionen und Ihren Rechten sehen Sie einige davon: **Nachrichten**, **E-Mail**, **Leistung hinzufügen** oder **Finanzvereinbarung senden**.
4. Springen Sie zu **Verwalten**, um die Einstellungen der Person zu ändern, gruppiert als **Mitgliedschaft**, **Buchungsregeln**, **Abrechnung** und **Ausweise & Zugang**.

**Gut zu wissen**

- Jede Einstellungszeile zeigt ihren aktuellen Wert, sodass Sie sie selten öffnen müssen, um die Antwort zu kennen.
- Ihre eigene Seite ist kürzer: Niemand kann sich selbst Rechte geben.
- Ist die Seite für Ihren Space nicht eingeschaltet, erscheinen dieselben Aktionen in einer Liste, wenn Sie auf die Zeile tippen.
- Die Seite nennt auch die Lehrkraft und den Lieferanten, die die Person außerdem ist, wenn Sie die Lehrkräfte oder Lieferanten lesen dürfen; geht ein Mitglied, erfahren die Mitgliederverwalter, welche Rollen ohne es bleiben.

**Siehe auch:** [Die Aktionen des Mitglieds](help:user.members.actions) · [Rollen und Mit-Inhaber](help:user.roles.matrix)

### Die Aktionen des Mitglieds

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten wissen, welche Einstellung wo liegt und wer sie ändern darf.

![](assets/help/images/user-members-actions--membership.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie eine [Mitgliederseite](help:user.members.page) und gehen Sie zu **Verwalten**.
2. Wählen Sie unter **Mitgliedschaft** **Mitgliedschaft pausieren** oder **Mitgliedschaft reaktivieren**, legen Sie die [Mit-Inhaberschaft](help:user.members.co-ownership) fest oder wählen Sie **Zum Kiosk-Gerät machen**.
3. Legen Sie unter **Buchungsregeln** das [Reservierungslimit](help:user.members.reservation-limit), die [Gleichzeitigen Reservierungen](help:user.members.simultaneous) und die [USt-Behandlung](help:user.members.vat-treatment) fest; der Schalter **Buchungen ganzer Bereiche** erscheint, wenn die Funktion eingeschaltet ist.
4. Legen Sie unter **Abrechnung** das [Abo](help:user.members.subscription), [Wenn die Tage aufgebraucht sind](help:user.members.overage-policy) und die [Preisverhandlung](help:user.members.negotiation) fest.
5. Öffnen Sie unter **Ausweise & Zugang** **Badges**, um die Badges der Person auszustellen oder zu widerrufen.

**Gut zu wissen**

- Änderungen an Abrechnung und Mitgliedschaft liegen beim Inhaber. Administratoren legen die Buchungslimits fest.
- Ihre eigenen Limits oder Ihre eigene Mit-Inhaberschaft können Sie nie ändern.
- Die meisten dieser Zeilen gibt es nur bei aktiven Mitgliedern.

**Siehe auch:** [Buchungsregeln](help:user.members.reservation-limit) · [Gruppe Abrechnung](help:user.members.subscription)

### Ausstehende und pausierte Mitglieder

**Zielgruppe:** Administrator:in · Inhaber

Ein Neuzugang wartet auf Ihre Entscheidung oder ein Mitglied macht eine Pause, und der Space soll entsprechend damit umgehen.

![](assets/help/images/user-members-pending--membership.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie das Mitglied, dessen Zeile **Ausstehend** anzeigt.
2. Wählen Sie unter **Mitgliedschaft** **Mitgliedschaft bestätigen**, um die Person einzulassen, oder **Mitgliedschaft ablehnen**, um sie abzulehnen.
3. Um ein aktives Mitglied anzuhalten, öffnen Sie seine Seite und wählen **Mitgliedschaft pausieren**.
4. Um es zurückzuholen, wählen Sie **Mitgliedschaft reaktivieren**.

**Gut zu wissen**

- Die Entscheidung über ein neues Mitglied kann auch über die Validierungsregeln getroffen werden, wie unter [Validierungsregeln](help:user.validation.overview) beschrieben.
- Das Pausieren ist Inhabern vorbehalten und behält den gesamten Verlauf.
- Ein Mitglied, das gegangen ist, zeigt **Ausgetreten** und kann nicht pausiert werden.
- Eine Pause und eine Änderung des Anteils zählen in ganzen Monaten, ab dem ersten Monat, dessen erster Tag auf ihr Datum oder danach fällt; nichts wird anteilig berechnet. Ein bereits abgerechneter Monat behält, was seine Rechnung sagt; eine Änderung zählt ab dem ersten noch nicht abgerechneten Monat. Ein ab dem Monatsersten pausierter Monat schuldet keine Abonnementgebühr und enthält keine Halbtage; eine Pause ab dem 15. lässt diesen Monat voll berechnet und macht den nächsten frei. Der Reiter **Tarif** eines Mitglieds listet die geplanten Änderungen mit den berechneten und freien Monaten und der ersten Abrechnung, auf der eine Änderung des Anteils erscheint. Beim Ändern eines Tarifs wählen Sie **So bald wie möglich** oder **Ab dem Ersten eines Monats**; eine Pause nimmt den Tag, an dem sie beginnt, und, falls bekannt, den Tag **Wieder aktiv am**. Vor dem Anwenden sagt die Aufgabe, was die Änderung an Geld bedeutet und wie viele Buchungen in die freien Monate fallen; ein nicht mögliches Datum wird mit dem frühesten möglichen abgelehnt.

**Siehe auch:** [Ein Mitglied einladen](help:user.members.invite)

### Das Abo eines Mitglieds

**Zielgruppe:** Inhaber

Sie möchten festlegen, auf welchen Anteil der Tage des Monats ein Mitglied Anspruch hat. Der Anteil bestimmt das Gebührenband, und das Band bestimmt den Monatspreis.

![](assets/help/images/user-members-subscription.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie die Mitgliederseite, gehen Sie zu **Abrechnung** und tippen Sie auf **Abo**.
2. Wählen Sie **Kein Abo**, eine der angebotenen Stufen oder geben Sie unter **Individuell (1–100)** eine Zahl ein.
3. Tippen Sie auf eine Stufe, um sie zu übernehmen, oder bei einem individuellen Wert auf **Speichern**.

**Gut zu wissen**

- Die angebotenen Stufen sind die, die Sie unter [Abo-Stufen](help:user.money.billing.levels) gewählt haben.
- Als Inhaber können Sie immer einen individuellen Wert eingeben.
- **Kein Abo** ist für Besucher, die Mehrfachkarten kaufen. Es lässt sich nicht mit Abrechnung nach Verbrauch kombinieren: Wählen Sie zuerst einen Block oder ein Paket.

**Siehe auch:** [Gebührenbänder](help:user.money.billing.fee-bands) · [Wenn die Tage aufgebraucht sind](help:user.members.overage-policy)

### Wenn die Tage aufgebraucht sind

**Zielgruppe:** Inhaber

Sie möchten entscheiden, was geschieht, wenn ein Mitglied sein ganzes Monatskontingent genutzt hat.

![](assets/help/images/user-members-overage-policy.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie die Mitgliederseite, gehen Sie zu **Abrechnung** und tippen Sie auf **Wenn die Tage aufgebraucht sind**.
2. Wählen Sie **Weitere Buchung sperren**, **Mehrverbrauch berechnen (nach Verbrauch)** oder **Paketkauf verlangen**.

**Gut zu wissen**

- Die Abrechnung nach Verbrauch ist für ein Mitglied ohne Abo ausgegraut, weil es sonst kostenlos buchen könnte.
- Der Preis für den Mehrverbrauch stammt aus dem [Gebührenband](help:user.money.billing.band-overage); die Pakete stammen aus den [Tagespaketen](help:user.money.billing.packages).

**Siehe auch:** [Das Abo eines Mitglieds](help:user.members.subscription)

### Reservierungslimit

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten begrenzen, wie viele offene Reservierungen ein Mitglied insgesamt halten kann.

![](assets/help/images/user-members-reservation-limit.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie die Mitgliederseite, gehen Sie zu **Buchungsregeln** und tippen Sie auf **Reservierungslimit**.
2. Tippen Sie auf **Kein Limit**, eine Vorgabe (1, 2, 3, 5 oder 10) oder geben Sie unter **Individuell (1–100)** eine Zahl ein.
3. Tippen Sie bei einer eigenen Zahl auf **Speichern**.

**Gut zu wissen**

- Es zählt alle offenen Reservierungen, egal wann sie liegen. Das ist etwas anderes als [gleichzeitige Reservierungen](help:user.members.simultaneous), die Überschneidungen zählen.
- Die Liste zeigt **max** und die Zahl neben dem Mitglied.
- Ihr eigenes Limit können Sie nicht festlegen.

**Siehe auch:** [Buchungslimits](help:user.workspace.availability.limits)

### Gleichzeitige Reservierungen

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten einem Mitglied erlauben, zeitlich überlappende Buchungen zu halten, zum Beispiel zwei Plätze gleichzeitig.

![](assets/help/images/user-members-simultaneous.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie die Mitgliederseite, gehen Sie zu **Buchungsregeln** und tippen Sie auf **Gleichzeitige Reservierungen**.
2. Wählen Sie **Standard des Spaces** oder eine Zahl: 1, 2, 3 oder 5.

**Gut zu wissen**

- **Standard des Spaces** folgt der Zahl, die unter [Verfügbarkeit](help:user.workspace.availability.policies) festgelegt ist; eins bedeutet einen Platz zur Zeit.
- Es ist nicht dasselbe wie das [Reservierungslimit](help:user.members.reservation-limit), das alle offenen Buchungen zählt.
- Ihre eigene Zahl können Sie nicht festlegen.

**Siehe auch:** [Buchungsrichtlinien](help:user.workspace.availability.policies)

### USt-Behandlung

**Zielgruppe:** Administrator:in · Inhaber

Sie möchten der App sagen, wer dieses Mitglied umsatzsteuerlich ist, damit seine Rechnungen die richtige Steuer tragen.

![](assets/help/images/user-members-vat-treatment.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie die Mitgliederseite, gehen Sie zu **Buchungsregeln** und tippen Sie auf **USt-Behandlung**.
2. Wählen Sie **Automatisch**, **Inlands-USt**, **Steuerschuldnerschaft des Empfängers**, **Außerhalb der EU** oder **Befreiter Käufer**.
3. Geben Sie bei **Befreiter Käufer** den **Befreiungsgrund (auf der Rechnung gedruckt)** ein.
4. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- **Automatisch** wendet den Leistungsort an: Ein Arbeitsplatz, ein Büro oder ein Raum trägt Ihre Umsatzsteuer für jeden Kunden; nur eine allgemeine Dienstleistung (siehe [Leistungsort einer Leistung](help:user.money.services.supply)) fällt für ein Unternehmen in einem anderen EU-Land unter die Steuerschuldnerschaft des Empfängers oder ist für ein Unternehmen außerhalb der EU nicht steuerbar. Ein Verbraucher zahlt Ihre Umsatzsteuer, wo immer er lebt. Der Dialog zeigt, was die gewählte Behandlung mit jeder Art von Position macht.
- **Steuerschuldnerschaft des Empfängers** ist nur für ein Mitglied gedacht, das Leistungen ohne Bezug zu den Räumlichkeiten kauft: Sie gilt für alle Positionen.
- Dieselbe Gruppe bietet die **Kundeneigenschaft** (**Unternehmer**, **Verbraucher** oder **Nicht angegeben**), die bestimmt, welche Zahlungsklauseln eine Rechnung druckt. Dafür brauchen Sie das Recht, Rechnungen auszustellen.
- **Steuerschuldnerschaft des Empfängers**, **Außerhalb der EU** und **Befreiter Käufer** werden erfasst, aber die Rechnungen solcher Mitglieder lassen sich in der App noch nicht ausstellen: Sie werden außerhalb der App mit Ihrer Buchhaltung ausgestellt.
- Die Funktion **USt nach Kunde** muss eingeschaltet sein, damit die Zeile USt-Behandlung erscheint, und zwar für Administratoren und Inhaber; die Sätze legen Sie unter [Steuersätze](help:user.money.vat.rates) fest.

**Siehe auch:** [USt-Regime](help:user.money.vat.regime)

### Preisverhandlung

**Zielgruppe:** Abrechnungsadministrator:in · Inhaber

Sie haben mit einem Mitglied einen Preis vereinbart, der von Ihrem Tarif abweicht, und möchten ihn als Vereinbarung erfassen, statt den Tarif zu überschreiben.

![](assets/help/images/user-members-negotiation.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie die Mitgliederseite, gehen Sie zu **Abrechnung** und tippen Sie auf **Preisverhandlung**.
2. Lesen Sie die Tabelle: Die erste Zeile ist der **Monatsbeitrag**, mit dem heutigen Preis des Mitglieds und dem neuen daneben. **Leistung hinzufügen** bringt eine Zeile für eine Leistung oder ein Paket, **Hinzufügen** eine für **Überschreitung je halben Tag** oder **Rabatt auf Zuschläge**. Ändern Sie nur die Preise, die abweichen; die **Auslastung** steht über der Tabelle.
3. Fügen Sie bei Bedarf eine **Notiz** hinzu.
4. Tippen Sie auf **Zur Prüfung vorschlagen**.

**Gut zu wissen**

- Eine Zeile, die dem Tarif gleicht, schlägt nichts vor. Was heute vereinbart ist, erscheint wieder als Zeilen, mit dem Tarif daneben. Der neue Monatsbeitrag steht über der Schaltfläche.
- Die Vereinbarung wartet auf die Validierung, bevor sie gilt, wie unter [Validierungsregeln](help:user.validation.overview) beschrieben.
- Solange ein vorgeschlagener Preis wartet, nennen die Preise des Mitglieds, was vorgeschlagen wurde, seit wann und **Wartet auf:** mit den Namen. **Zurückziehen** nimmt Ihren eigenen Vorschlag zurück. Sind Sie Inhaber und kann sonst niemand entscheiden, erledigt ihn **Selbst entscheiden**, und das wird festgehalten.
- Sobald sie aktiv ist, sieht das Mitglied sie auf seiner Finanzseite, mit **Wer das sehen kann**. Personen, die Verhandlungen nur ansehen dürfen, sehen sie als **Nur lesen**.

**Siehe auch:** [Gebührenbänder](help:user.money.billing.fee-bands)

### Mit-Inhaberschaft

**Zielgruppe:** Inhaber

Sie möchten, dass jemand die Inhaberschaft mit Ihnen teilt oder übernimmt, falls Sie gehen.

![](assets/help/images/user-members-co-ownership.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie die Mitgliederseite, gehen Sie zu **Mitgliedschaft** und tippen Sie auf **Mit-Inhaberschaft**.
2. Wählen Sie **Keine Mit-Inhaberschaft**, *Aktiver Mitinhaber* oder **Nachfolge**.
3. Um einen Mitinhaber sofort zum vollen Inhaber zu machen, wählen Sie **Jetzt zum Inhaber machen**.

**Gut zu wissen**

- Eine aktive Mit-Inhaberin hat sofort Inhaber-Rechte und übernimmt automatisch, wenn Sie gehen.
- Eine Nachfolgerin wird Inhaberin, wenn sie befördert wird oder der Inhaber geht.
- Die Zeile zeigt in der Mitgliederliste **Mitinhaber** oder **Nachfolge**.
- Sie setzt voraus, dass die Funktion **Mitinhaber** eingeschaltet ist, und Sie können Ihre eigene Mit-Inhaberschaft nicht ändern.

**Siehe auch:** [Die Rollenmatrix](help:user.roles.matrix)

### Gebührenbänder

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten Ihre Tarife bepreisen: was ein Monat für jeden Anteil der Tage kostet und was ein zusätzlicher halber Tag kostet.

![](assets/help/images/user-money-billing-fee-bands--bands.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Abrechnung](app:/billing) im Menü.
2. Unter **Gebührenbänder** zeigt die Tabelle Bereich, Monatsbeitrag und Mehrverbrauch jedes Bands. Tippen Sie auf ein Band, um neben der Tabelle **Bis %**, **Monatsbeitrag** und **Mehrverbrauch** festzulegen, und dann auf **Übernehmen**.
3. Tippen Sie auf **Band hinzufügen**, um das letzte Band zu teilen. Um ein Band zu entfernen, öffnen Sie es und tippen auf **Band entfernen**.
4. Wählen Sie den **Steuersatz**, mit dem der Tarif besteuert wird. Er wird mit der Seite gespeichert.
5. Tippen Sie auf **Speichern**, um die Bänder zu speichern.

**Gut zu wissen**

- Jede Zeile beginnt dort, wo die vorherige endet, und die letzte endet immer bei 100 %. Passen die Bänder nicht zusammen, meldet der Bildschirm „Bänder müssen aufsteigen und bei 100 % enden.“
- Die Preise sind Bruttopreise: Die Umsatzsteuer ist enthalten, wenn Ihr Space sie erhebt.
- Beim Entfernen eines Bands wird sein Bereich mit dem davor zusammengeführt.

**Siehe auch:** [Das Abo eines Mitglieds](help:user.members.subscription) · [Abo-Stufen](help:user.money.billing.levels)

#### Bis %

Die Obergrenze des Bands, von 1 bis 100. Das nächste Band beginnt dort, wo dieses endet, sodass ein Prozentsatz immer in genau ein Band fällt. Das letzte Band ist fest auf 100 gesetzt.

#### Monatsbeitrag

Was ein Monat in diesem Band kostet. Wenn Sie Umsatzsteuer erheben, zeigt die Zeile den enthaltenen Steueranteil.

#### Mehrverbrauch

Der Preis für einen halben Tag über dem Kontingent, für Mitglieder, deren Regelung die Abrechnung nach Verbrauch ist.

### Abo-Stufen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten wählen, welche Prozentsätze Sie anbieten, wenn Sie jemandem einen Tarif geben.

![](assets/help/images/user-money-billing-fee-bands--levels.de.b8fa17aa9.jpg)

**Schritte**

1. Suchen Sie in der [Abrechnung](app:/billing) die **Abo-Stufen**.
2. Die Tabelle listet die vorgeschlagenen Stufen (25 %, 50 %, 75 %, 100 %) und Ihre eigenen. Tippen Sie auf eine vorgeschlagene Stufe, um sie anzubieten oder nicht, und dann auf **Übernehmen**.
3. Um eine eigene hinzuzufügen, tippen Sie auf **Stufe hinzufügen**, geben unter **Stufe (1–100)** eine Zahl ein und tippen erneut auf **Stufe hinzufügen**.
4. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Die gewählten Stufen sind die, die beim [Abo](help:user.members.subscription) eines Mitglieds angeboten werden.
- Um eine selbst hinzugefügte Stufe zu entfernen, öffnen Sie sie und tippen auf **Stufe entfernen**.

**Siehe auch:** [Gebührenbänder](help:user.money.billing.fee-bands)

#### Stufenwert

Ein Prozentsatz von 1 bis 100: der Anteil der Tage des Monats, den der Tarif enthält.

#### Verhandelten Wert erlauben

Der Schalter **Individuell verhandelten Wert erlauben** wird zusammen mit den Stufen gespeichert. Als Inhaber können Sie im **Abo** eines Mitglieds immer einen eigenen Prozentsatz eingeben, unabhängig von diesem Schalter.

### Tagespakete

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten Mitgliedern, deren Kontingent aufgebraucht ist, Tagesblöcke verkaufen.

![](assets/help/images/user-money-billing-fee-bands--packages.de.b8fa17aa9.jpg)

**Schritte**

1. Suchen Sie in der [Abrechnung](app:/billing) die **Tagespakete**. Die Tabelle zeigt Tage, Preis und Steuersatz jedes Pakets und einen Schalter. Tippen Sie auf ein Paket, um es neben der Tabelle zu korrigieren.
2. Schalten Sie ein Paket aus, um es nicht mehr zu verkaufen, oder wieder ein, um es erneut zu verkaufen.
3. Um ein Paket anzulegen, folgen Sie [Neues Paket](help:user.money.billing.package-new).

**Gut zu wissen**

- Mitglieder, deren Regelung **Paketkauf verlangen** lautet, kaufen diese, wenn ihre Tage aufgebraucht sind.
- Ein bereits verkauftes Paket behält Preis, Tage und Satz. Um sie zu ändern, schalten Sie es aus und fügen ein neues hinzu.

**Siehe auch:** [Wenn die Tage aufgebraucht sind](help:user.members.overage-policy)

### Neues Paket

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten Ihrer Preisliste einen Tagesblock hinzufügen.

![](assets/help/images/user-money-billing-fee-bands--new.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie in der [Abrechnung](app:/billing) unter **Tagespakete** auf **Paket hinzufügen**. Geben Sie den Namen, die Tage und den Preis ein.
2. Wählen Sie den **Steuersatz**.
3. Tippen Sie auf **Paket hinzufügen**, um es hinzuzufügen.

**Gut zu wissen**

- Das Paket ist ab dem Moment, in dem es erscheint, eingeschaltet im Verkauf.
- Ist die Funktion Mehrfachkarten eingeschaltet, steht darunter eine Tabelle **Mehrfachkarten**. Tippen Sie auf eine Mehrfachkarte, um sie zu korrigieren, oder fügen Sie eine auf dieselbe Weise hinzu.
- Um eine Mehrfachkarte zu verkaufen, öffnen Sie die Seite des Mitglieds und tippen auf **Mehrfachkarte verkaufen**. Wählen Sie sie aus der Liste, die den Preis mit MwSt. und die Gültigkeit zeigt; die Schaltfläche nennt den Betrag, bevor Sie tippen.

**Siehe auch:** [Tagespakete](help:user.money.billing.packages)

#### Paketname

Was Mitglieder beim Kauf sehen und was die Rechnungszeile sagt.

#### Tage des Pakets

Wie viele Tage das Paket gewährt, einen oder mehr.

#### Paketpreis

Der Preis des ganzen Pakets, brutto. Die Zeile zeigt die Tage, den Preis und, wenn Umsatzsteuer anfällt, die enthaltene Umsatzsteuer.

### Rechnungsplan

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten wählen, wann die beiden automatischen Rechnungen hinausgehen: das Abo vor dem Monat und der Verbrauch des Monats danach.

**Schritte**

1. Öffnen Sie [Workspace](app:/workspace-settings?section=payments) und die Gruppe **Zahlungen & Abrechnung**.
2. Tippen Sie auf **Rechnungsplan**.
3. Schalten Sie unter **Abo, im Voraus** **Automatisch erstellen** ein oder aus und wählen Sie **Tage vor Monatsbeginn**. Die Zeile darunter nennt das sich ergebende Datum.
4. Schalten Sie unter **Der gerade beendete Monat** **Automatisch erstellen** ein oder aus. Schalten Sie **Auch wenn nichts zu zahlen ist** ein, um ein Dokument mit dem Betrag null zu senden.
5. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Jede Hälfte braucht ihre Funktion, eingeschaltet unter [Funktionen](help:user.features.switch): „Abo-Rechnungen“ und „Monatsend-Rechnungen“.
- Die Abo-Rechnung kann daher einen Monat nennen, der noch nicht begonnen hat.

**Siehe auch:** [Mahnregeln](help:user.money.reminders.rules) · [Gebührenbänder](help:user.money.billing.fee-bands)

### Eine Leistung

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie verkaufen etwas, das kein Sitzplatz ist: ein Schließfach, Drucken, Kaffee. Sie legen es einmal an und fügen es mit einem Tipp zum Monat eines Mitglieds hinzu.

![](assets/help/images/user-money-services-overview.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Leistungen](app:/services) im Menü.
2. Tippen Sie auf eine Leistung, um sie zu bearbeiten, oder auf die Plus-Schaltfläche, um eine **Neue Leistung** anzulegen.
3. Tragen Sie den [Namen](help:user.money.services.name), den [Preis](help:user.money.services.price) und, wenn Sie Umsatzsteuer erheben, den **Steuersatz** ein.
4. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Eine Leistung wird nie gelöscht, nur deaktiviert, weil Rechnungen auf sie verweisen.
- Eine Leistung, die aus einem Bestand stammt, zeigt, wie viele noch übrig sind, oder **Ausverkauft**.
- Um eine für ein Mitglied zu erfassen, nutzen Sie **Leistung hinzufügen** auf seiner Seite. Wählen Sie die Leistung und die Menge; die Schaltfläche nennt den Betrag. Es gilt der laufende Monat; mit **Anderer Monat** gehen Sie zurück.
- **Auf unserer öffentlichen Seite zeigen**: Die öffentliche Seite, ihre Karte in Entdecken und die Suche nach Leistungen zeigen die ersten 12 öffentlichen Leistungen, in der Reihenfolge der Leistungsliste (Kategorie, dann Name). Die Liste nennt, wie viele Leistungen öffentlich sind, und markiert die, die die Seite nicht zeigt.
- **Vergleichsbedingungen**: Ist eine Leistung öffentlich, geben Sie an, wofür der Preis gilt, was sie bietet, für wie viele Personen, wer sie nutzen darf und welche Gebühren hinzukommen. Besucher vergleichen ihren Preis nur dann mit dem eines anderen Ortes, wenn jede dieser Angaben gemacht ist, in derselben Währung; eine Angabe auf **Nicht angegeben** zeigt die Leistung für sich, nie in einer Rangfolge.

**Siehe auch:** [Zubehör](help:user.money.accessories) · [Die Mitgliederseite](help:user.members.page)

#### Name der Leistung

Was die Rechnungszeile sagt. Wenn Sie sie umbenennen, ändern sich nur neue Dokumente.

#### Preis der Leistung

Der Preis einer Einheit, brutto: Das Mitglied zahlt genau diesen Betrag, und die Umsatzsteuer ist darin enthalten. Der **Steuersatz** bestimmt nur, wie viel davon Steuer ist.

#### Leistungsort einer Leistung

Wo die Umsatzsteuer auf diese Leistung geschuldet wird. **Mit den Räumlichkeiten verbunden**, die Voreinstellung eines Betriebs, der Plätze bucht, behält Ihre Umsatzsteuer für jeden Kunden: Ein Arbeitsplatz, ein Büro, ein Raum und alles, was vor Ort genutzt wird, werden dort besteuert, wo das Gebäude liegt. Wählen Sie **Allgemeine Dienstleistung (nicht mit den Räumlichkeiten verbunden)** nur für das, was nicht an das Gebäude gebunden ist, etwa Postbearbeitung oder ein virtuelles Büro: Für ein Unternehmen in einem anderen EU-Land fällt diese Position dann unter die Steuerschuldnerschaft des Empfängers, für ein Unternehmen außerhalb der EU ist sie nicht steuerbar; ein Verbraucher zahlt weiterhin Ihre Umsatzsteuer. Jede erfasste Leistung behält die Wahl, die bei ihrer Erfassung galt. Ein Betrieb, der keine Plätze bucht, beginnt eine neue Leistung dagegen als allgemeine Dienstleistung, eine Voreinstellung, die Sie bestätigen: Jede Wahl in der Liste sagt, wie sie besteuert wird. Eine bestehende Leistung behält ihre Klasse, wenn Sie die Platzbuchung ein- oder ausschalten. Das Feld erscheint, wenn Sie Umsatzsteuer berechnen und die Funktion **Leistungsort je Leistung** eingeschaltet ist oder Ihr Betrieb keine Plätze bucht. Es steht hinter **Mehr**, dessen Zeile die aktuelle Wahl nennt.

#### Aktiv

Beim Bearbeiten einer Leistung entscheidet der Schalter **Aktiv**, ob sie noch verkauft werden kann. Schalten Sie ihn bei einer eingestellten Leistung aus; die Liste graut sie aus und schreibt **Inaktiv**.

#### Als Sitzung angeboten

Mit eingeschalteter Funktion **Kurse und Termine** sagt **Angeboten als**, ob die Leistung **Ein Kurs**, **Ein Termin** oder **Eine Kursreihe** ist, oder **Keine Sitzung**. Die Art des Unternehmens bestimmt, was zuerst steht: ein **Studio** nennt zuerst **Ein Kurs**, eine **Praxis** oder ein **Salon** **Ein Termin**. Eine Sitzung hat eine Dauer, und die **Übliche Teilnehmerzahl** liegt zwischen 1 und 1000. **Stufe**, **Raumart** und **Online gegeben** sind freiwillig. Eine Angebotsform, die diese Version nicht kennt, erscheint als **Anders angeboten** und bleibt, wie sie ist. Eine neue Leistung beginnt mit dieser Form; wählen Sie in der Liste eine andere. **Stufe** und **Raumart** wählen Sie aus den verwendeten, mit **Neue Stufe** und **Neue Raumart** am Ende der Liste; **Jeder Raum** verlangt keine Raumart. Hat kein benutzter Raum die Raumart, sagt es die Leistung in der Liste und im Formular, mit **Raumart wählen**: Ein Termin kann dann nicht gebucht werden, ein Kurs lässt sich weiterhin ohne Raum planen.

Ein Kurs des Stundenplans kostet, was seine Leistung kostet, inklusive MwSt.: Eine Karte, eine Mitgliedschaft oder eine Probestunde bezahlt den Platz. Ein neuer Preis gilt für die kommenden Kurse, die niemand gebucht hat; ein gebuchter Kurs behält den Preis, zu dem er gebucht wurde. Ein Kurs zu 0 ist kostenlos, und eine Sitzung einer Kursreihe hat keinen eigenen Preis. Wer bucht, liest diesen Preis neben dem Kurs, mit seinem MwSt.-Satz, oder dass die eigene Karte ihn abdeckt. Die noch unbezahlten Plätze stehen unter **Was auf Sie wartet** für alle, die die Abrechnung verwalten.

Mit eingeschalteter Funktion **Kurse auf Anfrage** hat ein Kurs oder eine Kursreihe auch eine **Art der Teilnahme**: **Wie im Betrieb eingestellt** (die Einstellung Kurse: Art der Teilnahme, **Platz buchen**, solange Sie sie nicht ändern), **Platz buchen** oder **Auf Anfrage**. Auf Anfrage sendet eine Person eine Anfrage, und wer für alle bucht, nimmt sie an oder lehnt sie ab; eine angenommene Anfrage bucht den Platz und prüft die Regeln des Kurses erneut, und eine wartende Anfrage hält keinen Platz. Ein Termin wird immer gebucht. Die Einstellungen legen fest, wann Anfragen vor dem Beginn enden (24 Stunden, solange Sie es nicht ändern), wie lang die Nachricht einer Anfrage sein darf, wer entscheidet (auf Wunsch auch die Lehrperson für ihre eigenen Einheiten) und was das Annehmen bewirkt, wenn der Kurs ausgebucht ist.

#### Aktion

Mit eingeschalteter Funktion **Aktionspreise** kann eine Leistung oder ein Artikel einen **Aktionspreis** tragen, mit **Erster Tag** und **Letzter Tag**, beide freiwillig: leer heißt keine Grenze auf dieser Seite. Solange das Datum Ihres Unternehmens dazwischen liegt, berechnet die Kasse den Aktionspreis, eine aus dem Katalog gewählte Angebots- oder Rechnungszeile übernimmt ihn, und ein Preisschild zeigt ihn mit dem regulären Preis darüber, durchgestrichen. Ein Rabatt an der Kasse wird vom Aktionspreis abgezogen. Der Aktionspreis liegt über null und unter dem regulären Preis, und der letzte Tag liegt am oder nach dem ersten; ein regulärer Preis, der darunter gesenkt wird, wird abgelehnt. Ein Beleg oder eine Rechnung behält den berechneten Preis: eine Korrektur erstattet diesen Preis, ob die Aktion vorbei ist oder nicht. Leeren Sie den Aktionspreis, um eine Aktion zu beenden.

### Zubehör

**Zielgruppe:** Administrator:in · Inhaber

Sie vermieten Ausstattung zu einem Platz, etwa einen Monitor oder einen Stuhl, und berechnen für jeden halben Tag einen Aufpreis.

![](assets/help/images/user-money-accessories-edit.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Zubehör](app:/accessories) im Menü.
2. Tippen Sie auf ein Zubehör oder auf die Plus-Schaltfläche für ein **Neues Zubehör**.
3. Tragen Sie **Bezeichnung** und **Aufpreis pro halbem Tag** ein; wählen Sie den **Steuersatz**, wenn Ihr Space Umsatzsteuer erhebt.
4. Schalten Sie **Aktiv** aus, um es nicht mehr anzubieten, und tippen Sie dann auf **Speichern**.

**Gut zu wissen**

- Die Liste zeigt jeden Aufpreis als Betrag „pro halbem Tag“ oder **Kein Aufpreis**.
- Wie Leistungen werden Zubehörteile deaktiviert, nie gelöscht.
- Die Funktion muss unter [Funktionen](help:user.features.switch) eingeschaltet sein.

**Siehe auch:** [Eine Leistung](help:user.money.services.overview)

### Zahlungsarten und Zahlungshinweise

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten, dass Mitglieder wissen, wie sie Sie per Überweisung oder Wallet bezahlen, ohne dass Sie jedes Mal die Angaben schicken müssen.

![](assets/help/images/user-money-payments-methods.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie die [Zahlungshinweise](app:/payment-methods) im Menü.
2. Füllen Sie aus, was zutrifft: **IBAN**, **Bankname**, **Kontonummer**, die Bankleitzahl, **BIC / SWIFT**.
3. Fügen Sie die Wallets hinzu, die Sie akzeptieren: **PayPal.me-Link oder -Name**, **Wero-Telefonnummer**, **Lydia-Telefonnummer oder -Nutzername**, **Wisetag oder Wise-Zahlungslink**.
4. Fügen Sie einen **Hinweis zum Verwendungszweck** hinzu, wenn Mitglieder etwas angeben sollen.
5. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Mitglieder sehen diese Angaben auf einer unbezahlten Abrechnung. Lassen Sie alles leer, um nichts anzuzeigen.
- Das Feld für die Bankleitzahl trägt den Namen nach Ihrem Land: Sort Code, Routing Number oder Bankleitzahl.
- Das ist manuelle Zahlung. Damit Mitglieder in der App per Karte bezahlen können, siehe [Der Zahlungsanbieter](help:user.money.payments.provider).

**Siehe auch:** [Zugangsdaten des Anbieters](help:user.money.payments.credentials)

### Der Zahlungsanbieter

**Zielgruppe:** Inhaber

Sie möchten, dass Mitglieder eine offene Rechnung online auf Ihr eigenes Anbieterkonto bezahlen.

![](assets/help/images/user-money-payments-provider.de.b8fa17aa9.jpg)

**Schritte**

1. Schalten Sie die Funktion Online-Zahlungen unter [Funktionen](help:user.features.switch) ein.
2. Öffnen Sie [Online-Zahlungen](app:/payment-config) im Menü.
3. Suchen Sie den Anbieter, den Sie nutzen: **PayPal**, **Kreditkarte (Stripe)**, **Mollie — iDEAL, Bancontact…** oder **Wero (über Mollie)**.
4. Tragen Sie seine Schlüssel ein, wie unter [Zugangsdaten des Anbieters](help:user.money.payments.credentials) beschrieben, und tippen Sie auf **Speichern**.
5. Prüfen Sie, dass auf der Karte **Eingerichtet** steht.

**Gut zu wissen**

- Jeder Anbieter ist eine eigene Karte mit einem Status-Chip, **Eingerichtet** oder **Nicht eingerichtet**.
- Wero wird über Mollie bezahlt: Tragen Sie auf der Wero-Karte denselben Mollie-API-Schlüssel und dieselbe Rückkehr-URL ein wie auf der Mollie-Karte.
- Anbieter berechnen eigene Gebühren. Der manuelle Überweisungsweg bleibt kostenlos.
- **Entfernen** löscht einen Anbieter.

**Siehe auch:** [Zahlungsarten](help:user.money.payments.methods)

#### Zugangsdaten des Anbieters

Die Schlüssel stammen aus dem eigenen Dashboard des Anbieters: **Client-ID**, **Secret**, **Umgebung**, **Webhook-ID** und **Rückkehr-URL** für PayPal; **Secret Key**, **Webhook-Signaturgeheimnis** und **Rückkehr-URL** für Stripe; **API-Schlüssel** und **Rückkehr-URL** für Mollie und Wero. Halten Sie Test- und Live-Schlüssel getrennt: Alle Schlüssel, die Sie eingeben, müssen zum selben Modus gehören.

Ein Produktionsbereich nimmt Zahlungen nur mit Live-Schlüsseln an: Mit Testschlüsseln wird die Online-Zahlung eines Mitglieds abgelehnt. Für Stripe hört der Webhook-Endpunkt auch auf **charge.dispute.created** und **charge.refunded**: Eine Zahlung, die der Anbieter rückgängig macht (eine Erstattung oder ein Widerspruch), wird dann als rückgängig gemacht markiert, und Sie berichtigen den Saldo des Mitglieds. Solange niemand, der die Finanzen sieht, sie unter **Vom Anbieter rückgängig gemacht** auf dem Zahlungsbildschirm als **Angesehen** markiert hat, nennt die Übersicht, wie viele Rückbuchungen warten.

Eine Installation, die Zahlungen nur probt, kann `DESKILO_ALLOW_TEST_PAYMENTS=true` in der Umgebung ihrer Funktionen setzen: Dann werden Bestellungen mit Testschlüsseln eröffnet und Ereignisse im Testmodus verarbeitet; auf einer Installation, die echte Zahlungen annimmt, darf diese Einstellung nie gesetzt sein.

Geheimnisse werden auf dem Server gespeichert und nie wieder angezeigt. Ein gespeichertes zeigt **Gesetzt — leer lassen zum Behalten**; geben Sie einen neuen Wert ein, um es zu ersetzen.

### Geplante Ausgaben

**Zielgruppe:** Mitglied · Administrator:in · Inhaber

Sie bezahlen etwas, das wiederkehrt, etwa Internet oder Strom. Sie beschreiben es einmal, und die App legt Ihnen jeden Fälligkeitstermin vor.

![](assets/help/images/user-money-expenses-schedule.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Finanzen](app:/money) und den Bereich **Zahlungen**.
2. Tippen Sie auf **Geplante Ausgaben**. Bestehende Pläne zeigen ihren Betrag, ihre Regel, ihren Status und den nächsten Termin.
3. Tippen Sie auf **Wiederkehrende Ausgabe planen** und füllen Sie das Formular aus, wie unter [Was](help:user.money.expenses.what) und den folgenden Feldern beschrieben.
4. Tippen Sie auf **Planen**.

**Gut zu wissen**

- Ein neuer Plan ist **Wartet auf Validierung**, bis die Prüfenden ihn bestätigen, danach **Aktiv**. Er kann auch als **Abgelehnt** oder **Beendet** enden.
- Jeder Fälligkeitstermin wird Ihnen dann vorgelegt, bevor er zählt: Bestätigen Sie ihn zum validierten Betrag oder zu einem anderen Betrag mit einer Erklärung, der erneut validiert wird.
- Tippen Sie auf **Diesen Plan beenden**, um einen zu stoppen. Beendete stehen unter **Beendet und abgelehnt**.
- Eine Rechnung, die das Unternehmen per Lastschrift bezahlt hat, bietet nach ihrer Freigabe in ihrem Detail **Das kommt jeden Monat wieder** an: Dieses Formular öffnet sich mit **Das Unternehmen zahlt den Lieferanten** gewählt und mit Lieferant, Betrag und Tag vorgeschlagen, monatlich ab einem Monat nach der Lastschrift. Das Angebot erscheint nicht mehr, sobald dieser Lieferant einen Vertrag über diesen Betrag hat.
- Die Funktion muss unter [Funktionen](help:user.features.switch) eingeschaltet sein.

**Siehe auch:** [Validierungsregeln](help:user.validation.overview)

#### Was

![](assets/help/images/user-money-expenses-what.de.b8fa17aa9.jpg)

Der Name, den jedes Auftreten trägt, zum Beispiel Internet. Schreiben Sie ihn so, wie Sie ihn später lesen möchten. Der **Betrag** ist, was ein Auftreten kostet, und die **Beschreibung** ist ein optionaler Text für die Person, die validiert.

#### Betrag

Was ein Auftreten kostet, in der Währung Ihres Workspace. Ein anderer Betrag bei der Bestätigung braucht eine Erklärung und wird erneut validiert.

#### Beschreibung

Optionaler Text für die Prüfenden, etwa eine Vertragsnummer oder eine Lieferantenreferenz.

#### Erstes Auftreten

Das Datum, an dem das erste fällig wird. Jedes spätere Datum zählt von hier an.

#### Alle

Das Intervall, eine Zahl und eine Einheit: Tage, Wochen, Monate oder Jahre. Alle 1 Monat bedeutet „monatlich“.

#### Anzahl der Wiederholungen

Das Feld **Wiederholungen (leer = bis zum Enddatum)**: wie viele Auftreten angelegt werden.

#### Bis

**Bis (optional)** ist das Datum, nach dem nichts mehr angelegt wird. Bei Zahl und Datum zusammen endet die Serie mit dem, was zuerst eintritt. Ohne beides läuft sie, bis Sie sie beenden.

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

### Was die App ausstellt und was bei Ihrer Steuerberatung bleibt

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten wissen, bevor Sie sich darauf verlassen, welche Rechnungen DesKilo selbst ausstellt und welche Sie weiterhin mit Ihrer Steuerberatung ausstellen. Das ist der Umfang dieser Version.

| Situation | In der App | Außerhalb der App |
|---|---|---|
| Ein Space in der Europäischen Union, im Vereinigten Königreich, in der Schweiz oder in Kanada, umsatzsteuerpflichtig oder außerhalb des Anwendungsbereichs der Umsatzsteuer | Rechnungen ausgestellt, nummeriert, versendet und verfolgt | — |
| Ein Platz, ein Büro oder ein Raum, für jeden Kunden, auch im Ausland | Mit Ihrer Umsatzsteuer ausgestellt: Ort der Leistung ist das Gebäude | — |
| Ein Space in einem anderen Land | Buchungen, Abrechnungen und Zahlungen | Die Rechnungen, mit Ihrer Steuerberatung |
| Das steuerbefreite Regime | — | Die Rechnungen, mit Ihrer Steuerberatung |
| Reverse-Charge, Ausfuhr, befreiter Käufer | Beim Mitglied erfasst | Die Rechnungen, mit Ihrer Steuerberatung |
| E-Rechnung | Die Datei nach EN 16931, an die von Ihnen eingerichtete Plattform übermittelt | Die Wahl der Plattform und was das nationale Verfahren von Ihnen verlangt |
| Buchhaltung | Exporte, aus Rechnungen und Zahlungen neu aufgebaut | Das Hauptbuch, der Abschluss und die Bücher |
| Umsatzsteuer-Voranmeldung | Die Beträge, aus Rechnungen und Zahlungen berechnet | Die Abgabe beim Finanzamt |

**Gut zu wissen**

- Die E-Rechnung hat drei Schritte: DesKilo erzeugt die strukturierte Rechnung; der Connector übermittelt sie an Ihre Plattform; die Plattform stellt sie dem Kunden und der Behörde nach dem nationalen Verfahren zu. Eine gültige Datei ist nur der erste Schritt.
- In Frankreich darf nur eine zugelassene Plattform (plateforme agréée) Rechnungen im Rahmen der Reform übermitteln, und DesKilo ist keine: Richten Sie die Plattform Ihrer Wahl ein. Alle betroffenen Unternehmen müssen ab dem 1. September 2026 E-Rechnungen empfangen können; kleine und mittlere Unternehmen und Kleinstunternehmen müssen sie ab dem 1. September 2027 ausstellen.
- DesKilo führt keine doppelte Buchführung: Ihre Steuerberatung ergänzt die exportierten Dateien.
- Diese Tabelle ändert sich mit der App. Wenn eine Zeile in die App wandert, sagt dieser Abschnitt es.

**Siehe auch:** [Eine Rechnung ausstellen](help:user.invoicing.new-invoice) · [Die E-Rechnungs-Plattform](help:user.money.einvoice.overview) · [Buchhaltungsexporte](help:user.invoicing.accounting-export) · [Steuerregime](help:user.money.vat.regime)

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

### Art der Organisation

**Zielgruppe:** Inhaber

Sie führen entweder ein Unternehmen oder einen gemeinnützigen Verein, und Ihre Rechnungen sollen entsprechend lauten.

![](assets/help/images/user-money-legal-seller-kind--f.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Rechtliche Identität & E-Rechnung](app:/legal-identity) und blättern Sie zu den **Rechnungsangaben**.
2. Wählen Sie **Unternehmen** oder **Verein (gemeinnützig)**.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Bei einem Verein ändern sich die Beispieltexte (zum Beispiel eine Eintragung wie RNA statt eines Handelsregisters). Welche Zahlungsklauseln gedruckt werden, hängt von Ihrem Land und von der Eigenschaft des Kunden ab, nicht von der Organisationsform.
- Ein Verein ohne wirtschaftliche Tätigkeit liegt normalerweise außerhalb der Umsatzsteuer. Der Bildschirm warnt Sie, wenn Sie für einen Verein „steuerfrei“ wählen; klären Sie die richtige Wahl mit Ihrer Buchhaltung.

**Siehe auch:** [Kundeneigenschaft](help:user.money.legal.customer-capacity) · [Steuerregime](help:user.money.vat.regime)

### Standard-Kundeneigenschaft

**Zielgruppe:** Inhaber

Geschäftskunden und Privatpersonen schulden nicht dieselben Zahlungsklauseln. Sie legen den Standard für den Workspace fest.

![](assets/help/images/user-money-legal-customer-capacity--f.de.b8fa17aa9.jpg)

**Schritte**

1. Suchen Sie bei den **Rechnungsangaben** die **Standard-Kundeneigenschaft**.
2. Wählen Sie **Nicht angegeben**, **Unternehmer** oder **Verbraucher**.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Die gesetzlichen Standardwerte für Verzugszinsen, Beitreibungspauschale und Skonto gelten nur für Geschäftskunden eines Space in Frankreich; für andere Länder wird nichts gedruckt, außer was Sie selbst geschrieben haben. Ein Verbraucher erhält die Beitreibungspauschale nie.
- Die eigene Kundeneigenschaft eines Mitglieds hat Vorrang vor diesem Standard.
- Jede Rechnung behält die Klauseln, mit denen sie ausgestellt wurde.

**Siehe auch:** [Verzugszinsen](help:user.money.legal.late-penalty) · [Beitreibungspauschale](help:user.money.legal.recovery)

### Rechtsform und Kapital

**Zielgruppe:** Inhaber

Ihre Rechnungen nennen die Rechtsform Ihres Unternehmens und, wo es zutrifft, sein Stammkapital.

![](assets/help/images/user-money-legal-legal-form--f.de.b8fa17aa9.jpg)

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

### Handelsregister

**Zielgruppe:** Inhaber

Sie zeigen, wo Ihre Organisation eingetragen ist.

![](assets/help/images/user-money-legal-registration--f.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie bei den **Rechnungsangaben** auf **Handelsregister**.
2. Geben Sie die Eintragungszeile ein, zum Beispiel „Amtsgericht München, HRB 123456“. Ein Verein könnte eine Vereinsregisternummer eingeben, und eine SIRET, falls er eine hat.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Diese Zeile ist eine Angabe, die auf dem Dokument gedruckt wird. Die Kennung, die die E-Rechnung selbst braucht, ist je nach Regime die [Registernummer](help:user.money.legal.legal-id) oder die [Umsatzsteuer-ID](help:user.money.vat.number).

**Siehe auch:** [Rechtsform und Kapital](help:user.money.legal.legal-form)

### Zahlungsbedingungen

**Zielgruppe:** Inhaber

Sie geben an, wann Rechnungen fällig sind.

![](assets/help/images/user-money-legal-payment-terms--f.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie bei den **Rechnungsangaben** auf **Zahlungsbedingungen**.
2. Geben Sie Ihre Bedingungen ein, zum Beispiel „Zahlung innerhalb von 30 Tagen ab Rechnungsdatum“.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Bleibt das Feld leer, drucken Rechnungen „Zahlung bei Erhalt.“
- Ein Mitglied kann eigene Zahlungsbedingungen haben; diese werden dann auf den Dokumenten dieses Mitglieds gedruckt.
- Mahnungen lesen diesen Text nicht: Sie zählen ab dem Rechnungsdatum plus **Tage zum Bezahlen vor der ersten Erinnerung** in den Mahnregeln. Die Zahlungsbedingungen sind nur das, was das Dokument druckt. Die erste ist am Tag danach fällig.

**Siehe auch:** [Mahnregeln](help:user.money.reminders.rules)

### Verzugszinsen

**Zielgruppe:** Inhaber

Sie geben an, was bei verspäteter Zahlung gilt.

![](assets/help/images/user-money-legal-late-penalty--f.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie bei den **Rechnungsangaben** auf **Verzugszinsen**.
2. Geben Sie Ihre Klausel ein oder lassen Sie das Feld leer.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Bleibt das Feld leer, wird nichts für Sie erfunden, außer bei einem Space in Frankreich, der einem Geschäftskunden eine Rechnung stellt: Dann wird der gesetzliche Wortlaut gedruckt (das Dreifache des gesetzlichen Zinssatzes).
- Klären Sie mit Ihrer Buchhaltung, welche Klausel für Ihr Land gilt.

**Siehe auch:** [Standard-Kundeneigenschaft](help:user.money.legal.customer-capacity)

### Beitreibungspauschale

**Zielgruppe:** Inhaber

Sie geben die feste Pauschale für Beitreibungskosten an.

![](assets/help/images/user-money-legal-recovery--f.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie bei den **Rechnungsangaben** auf **Mahnpauschale**.
2. Geben Sie Ihre Klausel ein oder lassen Sie das Feld leer.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Bleibt das Feld leer, wird die feste Pauschale von 40 € nur auf Rechnungen eines Space in Frankreich an einen Geschäftskunden gedruckt.
- Ein Verbraucher erhält diese Angabe nie.

**Siehe auch:** [Standard-Kundeneigenschaft](help:user.money.legal.customer-capacity)

### Skonto

**Zielgruppe:** Inhaber

Sie geben an, ob frühes Zahlen einen Nachlass bringt.

![](assets/help/images/user-money-legal-escompte--f.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie bei den **Rechnungsangaben** auf **Skonto**.
2. Geben Sie die Bedingungen Ihres Nachlasses ein oder lassen Sie das Feld leer.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Bleibt das Feld leer, drucken Rechnungen eines Space in Frankreich an einen Geschäftskunden „Kein Skonto bei früher Zahlung.“; anderswo entfällt die Zeile, sofern Sie keine schreiben.

**Siehe auch:** [Zahlungsbedingungen](help:user.money.legal.payment-terms)

### Berufshaftpflicht

**Zielgruppe:** Inhaber

Wenn Ihre Tätigkeit verlangt, dass Sie Ihre Berufshaftpflichtversicherung nennen, wird sie auf Ihren Rechnungen gedruckt.

![](assets/help/images/user-money-legal-insurance--f.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie bei den **Rechnungsangaben** auf **Berufshaftpflicht**.
2. Geben Sie den Versicherer, die Police und den räumlichen Geltungsbereich so ein, wie sie lauten sollen.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Es gibt keinen Standard: Ein leeres Feld druckt nichts.
- Ob Sie die Angabe machen müssen, hängt von Ihrer Tätigkeit ab. Fragen Sie Ihre Buchhaltung.

**Siehe auch:** [Besondere Angaben](help:user.money.legal.special-mentions)

### Besondere Angaben

**Zielgruppe:** Inhaber

Eine eigene Zeile, die auf jeder Rechnung stehen muss.

![](assets/help/images/user-money-legal-special-mentions--f.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie bei den **Rechnungsangaben** auf **Besondere Angaben**.
2. Geben Sie den Text ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Ist das Feld leer, wird nichts gedruckt.
- Unter den Angaben legt das **Adressfenster**, sobald die Funktion **Adressfenster** eingeschaltet ist, fest, wo die Adresse des Empfängers sitzt, damit sie durch ein Fensterkuvert sichtbar ist.

**Siehe auch:** [Die PDF-Vorlage der Rechnung](help:user.money.reports.invoice-template)

### Steuerregime

**Zielgruppe:** Inhaber

Sie erklären, wie Ihre Organisation umsatzsteuerlich dasteht. Die Wahl entscheidet, welche Nummer Ihre Dokumente brauchen.

![](assets/help/images/user-money-vat-regime--f.de.b8fa17aa9.jpg)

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

### Reverse-Charge für EU-Unternehmen

**Zielgruppe:** Inhaber

Wenn Sie Umsatzsteuer berechnen und ein Unternehmen in einem anderen EU-Land in Rechnung stellen, kann die Steuer vom Kunden geschuldet sein.

![](assets/help/images/user-money-vat-reverse-charge--f.de.b8fa17aa9.jpg)

**Schritte**

1. Wählen Sie **Umsatzsteuerpflichtig (berechnet USt.)** als Regime.
2. Schalten Sie **Reverse-Charge für EU-Unternehmen** ein oder aus.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Ein: Eine allgemeine Dienstleistung (nicht mit den Räumlichkeiten verbunden) an ein Unternehmen in einem anderen EU-Land fällt unter die Steuerschuldnerschaft des Empfängers. Ein Arbeitsplatz, ein Büro oder ein Raum nie: Er trägt Ihre Umsatzsteuer, gleich welche Umsatzsteuer-ID der Kunde hat. Die App stellt eine solche Rechnung aus, sobald die Umsatzsteuer-ID des Kunden in [VIES](help:user.money.vat.vies) als gültig bestätigt wurde; sonst, oder wenn diese Funktion ausgeschaltet ist, stellen Sie sie außerhalb der App mit Ihrer Buchhaltung aus.
- Aus: Schalten Sie es aus, wenn Sie nie Unternehmen im Ausland in Rechnung stellen.
- Die Option erscheint nur beim Regime „umsatzsteuerpflichtig“.

**Siehe auch:** [USt-Behandlung eines Mitglieds](help:user.members.vat-treatment)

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

**Siehe auch:** [Reverse-Charge für EU-Unternehmen](help:user.money.vat.reverse-charge) · [Leistungsort einer Leistung](help:user.money.services.supply)

### Zusammenfassende Meldung

**Zielgruppe:** Inhaber

In jedem Monat, in dem Leistungen an Unternehmen in anderen EU-Ländern unter die Steuerschuldnerschaft des Empfängers fallen, erwartet das Finanzamt deren Liste: die Zusammenfassende Meldung in Deutschland, die DES in Frankreich, das Modelo 349 in Spanien.

**Schritte**

1. Öffnen Sie [Umsatzsteuer-Voranmeldungen](app:/vat-declarations) und wählen Sie den Zeitraum.
2. Tippen Sie auf **Zusammenfassende Meldung (CSV)**.
3. Reichen Sie sie über das Portal der Finanzverwaltung ein oder geben Sie sie Ihrer Buchhaltung.

**Gut zu wissen**

- Die Liste summiert je Monat und USt-IdNr. des Kunden, was Ihre ausgestellten Rechnungen unter die Steuerschuldnerschaft des Empfängers gestellt haben; ein Arbeitsplatz mit Ihrer Umsatzsteuer erscheint nie.
- Solange eine Meldung fällig ist, zeigt die **Rechnungsstellung** einen Hinweis: **Für** den Monat **ist eine Zusammenfassende Meldung fällig**.
- Die Datei hat feste Spalten: Zeitraum, Land, USt-IdNr., Kunde, Betrag, Belege.
- Sie braucht die Funktion **Zusammenfassende Meldung**.

**Siehe auch:** [USt-IdNr.-Prüfung (VIES)](help:user.money.vat.vies) · [Reverse-Charge für EU-Unternehmen](help:user.money.vat.reverse-charge)

### Wann die Umsatzsteuer entsteht

**Zielgruppe:** Inhaber

Die Umsatzsteuer jeder Rechnung entsteht an dem Tag, den das Gesetz Ihres Landes bestimmt — bei Zahlungseingang, mit Ausführung der Leistung oder mit der Rechnung. Sie behalten diese Regel oder wählen die Option, die Ihr Land erlaubt.

![](assets/help/images/user-money-vat-due--f.de.b8fa17aa9.jpg)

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

**Siehe auch:** [Die Umsatzsteuer-Voranmeldung vorbereiten](help:user.money.vat.declaration)

### Steuerkonto

**Zielgruppe:** Inhaber

Ihre Buchhaltung möchte die vereinnahmte Umsatzsteuer auf einem bestimmten Konto verbucht haben.

![](assets/help/images/user-money-vat-account--f.de.b8fa17aa9.jpg)

**Schritte**

1. Wählen Sie **Umsatzsteuerpflichtig (berechnet USt.)** als Regime.
2. Geben Sie Ihre Kontonummer im **Steuerkonto** ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Der Buchhaltungsexport verbucht die vereinnahmte Umsatzsteuer auf diesem Konto. Bleibt das Feld leer, wird 445710 verwendet.

**Siehe auch:** [Buchhaltungsexporte](help:user.invoicing.accounting-export)

### Umsatzsteuer-ID

**Zielgruppe:** Inhaber

Ihre Umsatzsteuer-Identifikationsnummer erscheint auf Ihren Rechnungen und E-Rechnungen.

![](assets/help/images/user-money-vat-number--f.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Rechtliche Identität & E-Rechnung](app:/legal-identity).
2. Geben Sie die Nummer bei der **Umsatzsteuer-ID** ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Das Feld erscheint bei den Regimen „steuerfrei“ und „steuerpflichtig“. Außerhalb der Umsatzsteuer wird es durch die Registernummer ersetzt.
- Ihre Mitglieder haben in ihren Einstellungen eine eigene Umsatzsteuer-ID für ihre Dokumente.

**Siehe auch:** [Registernummer](help:user.money.legal.legal-id)

### Grund der Steuerbefreiung

**Zielgruppe:** Inhaber

Wenn keine Umsatzsteuer berechnet wird, verlangt das Gesetz meist, dass der Grund auf der Rechnung steht.

![](assets/help/images/user-money-vat-exemption-reason--f.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Rechtliche Identität & E-Rechnung](app:/legal-identity).
2. Geben Sie die Rechtsgrundlage bei **Grund der Steuerbefreiung** ein, zum Beispiel „Kein Ausweis von Umsatzsteuer, da Kleinunternehmer gemäß § 19 UStG“.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Die App kann nicht wissen, welche Grundlage für Sie gilt. Lassen Sie sich den genauen Wortlaut von Ihrer Buchhaltung geben.
- Der Wortlaut wird auf der Rechnung gedruckt. Zurzeit stellt die App unter dem Regime „steuerfrei“ keine Rechnungen selbst aus: Sie werden außerhalb der App mit Ihrer Buchhaltung ausgestellt.

**Siehe auch:** [Steuerregime](help:user.money.vat.regime)

### Registernummer

**Zielgruppe:** Inhaber

Wenn Sie außerhalb der Umsatzsteuer stehen, identifiziert Sie Ihre Registernummer auf E-Rechnungen.

![](assets/help/images/user-money-legal-legal-id--f.de.b8fa17aa9.jpg)

**Schritte**

1. Stellen Sie das **Steuerregime** auf **Nicht der Umsatzsteuer unterliegend**.
2. Geben Sie die Nummer bei der **Registernummer** ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Bei den anderen Regimen wird dieses Feld durch die Umsatzsteuer-ID ersetzt.
- Ein Verein nutzt meist seine Eintragung (zum Beispiel RNA oder SIRET, falls vergeben).

**Siehe auch:** [Handelsregister](help:user.money.legal.registration)

### Strukturierte Adresse

**Zielgruppe:** Inhaber

Eine E-Rechnung braucht Ihre Adresse in einzelnen Teilen, nicht als ein Textblock.

![](assets/help/images/user-money-legal-address--f.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Rechtliche Identität & E-Rechnung](app:/legal-identity).
2. Füllen Sie **Straße**, **Postleitzahl** und **Ort** aus.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Die Straße beginnt mit der Adresse, die schon in den Workspace-Einstellungen steht, sodass Sie sie ergänzen, statt sie neu einzutippen.
- Ohne die Postanschrift des Workspace können keine Rechnungen ausgestellt werden.

**Siehe auch:** [Adresse im Briefkopf](help:user.workspace.settings.address)

### Die Sätze festlegen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie listen die Umsatzsteuersätze auf, die Ihre Rechnungen verwenden dürfen. Was Mitglieder zahlen, ändert sich nicht: Die Preise enthalten die Umsatzsteuer, und die Steuer wird daraus herausgerechnet.

![](assets/help/images/user-money-vat-rates--f.de.b8fa17aa9.jpg)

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

### Steuergruppen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Eine Gruppe sagt, um welche Art von Satz es sich handelt, damit die Rechnung ihn in die richtige Kategorie einordnet.

![](assets/help/images/user-money-vat-groups.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [USt](app:/vat).
2. Wählen Sie bei jedem Satz, sobald die Funktion **USt-Gruppen** eingeschaltet ist, eine **Gruppe**: **Regelsatz**, **Zwischensatz**, **Ermäßigt**, **Stark ermäßigt**, **Nullsatz**, **Steuerfrei**, **Nicht steuerbar**, **Pfand (außerhalb der USt)** oder **Verbrauchsteuerpflichtig**.
3. Wählen Sie bei einer steuerfreien oder nicht steuerbaren Gruppe den erscheinenden **Befreiungsvermerk**: den Artikel der Mehrwertsteuerrichtlinie, der sie befreit, oder **Nicht der Mehrwertsteuer unterliegend**. Die Rechnung druckt den gesetzlichen Wortlaut in der Sprache Ihrer Dokumente; ein vor der Liste geschriebener Vermerk bleibt sichtbar, bis Sie einen wählen.
4. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- **Was in welche Gruppe fällt** listet Beispiele für Ihr Land auf, nur als Orientierung.
- Eine Zeile außerhalb der Umsatzsteuer, etwa ein Pfand zur Rückgabe, darf nicht mit besteuerten Zeilen in einem Dokument stehen; stellen Sie sie gesondert aus.

**Siehe auch:** [Die Sätze festlegen](help:user.money.vat.rates)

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

### Einen Satz per Gesetz ändern

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Ein Satz ändert sich ab einem bestimmten Datum. Frühere Leistungen behalten den alten Wert; der neue gilt ab diesem Tag.

![](assets/help/images/user-money-vat-change-by-law.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [USt](app:/vat) und stellen Sie sicher, dass der Satz gespeichert ist.
2. Tippen Sie beim Satz auf die Schaltfläche **Änderung per Gesetz**.
3. Geben Sie **Neuer Satz %** und **Wirksam ab** ein, so geschrieben, wie Sie Daten schreiben, oder im Kalender gewählt. Ein Tag, der nicht nach dem Beginn des jetzigen Satzes liegt, wird unter dem Feld gemeldet; nichts Eingegebenes geht verloren.
4. Tippen Sie im Seitenbereich (auf dem Telefon in einem Blatt) auf **Speichern**, dann auf dem Bildschirm auf **Speichern**.

**Gut zu wissen**

- Der alte Satz endet an diesem Datum und ein neuer beginnt; der Stern wandert mit, wenn es der Standard war.
- Bereits Ausgestelltes wird nicht umgehängt.

**Siehe auch:** [Die Sätze festlegen](help:user.money.vat.rates)

### Die Umsatzsteuer-Voranmeldung vorbereiten

**Zielgruppe:** Inhaber

Sie möchten die Umsatzsteuer eines Zeitraums aus Ihren Rechnungen und Zahlungseingängen berechnet haben, bereit zur Abgabe beim Finanzamt oder zur Übergabe an Ihre Buchhaltung. Wer die Finanzen lesen darf, öffnet die Seite, liest die Erklärungen und exportiert ihre Dateien; nur der Eigentümer erstellt und reicht eine Erklärung ein.

![](assets/help/images/user-money-vat-declaration.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie die [Umsatzsteuer-Voranmeldung](app:/vat-declarations).
2. Wählen Sie den **Zeitraum** und tippen Sie auf **Vorbereiten**.
3. Öffnen Sie das Ergebnis mit **PDF** oder **XML-Export**, oder sehen Sie sich den **MwSt-Bericht (PDF)** und den **MwSt-Bericht (CSV)** an.
4. Geben Sie die Voranmeldung selbst beim Finanzamt ab (oder über Ihren Steuerberater), tippen Sie dann auf **Als abgegeben markieren** und geben Sie die **Referenz der Eingangsbestätigung des Finanzamts** ein.

**Gut zu wissen**

- **In einer Voranmeldung können Rechnungen fehlen.** Sie nennt jede einzelne, und vor der Abgabe fragt die App nach: siehe [Rechnungen, die in der Voranmeldung fehlen](help:user.money.vat.left-out).
- Es gibt sie nur beim Regime „umsatzsteuerpflichtig“. Der Hinweis oben sagt, wann die Umsatzsteuer des Zeitraums entsteht.
- Der Server berechnet die Beträge aus den Rechnungen, den einzeln erfassten Zahlungseingängen und dem Steuerzeitpunkt jeder Rechnung. Jeder Steuersatz wird nach Kategorie aufgeteilt: Regelsatz, Reverse Charge, steuerfrei und Nullsatz bleiben getrennt. Sammelrechnungen bleiben außen vor; ihre Zahlung zählt für die zusammengefassten Rechnungen.
- Eine Voranmeldung geht von **Entwurf** über **Vorbereitet** zu **Abgegeben**. Erneutes Vorbereiten ersetzt die Beträge; abgegeben ändert sie nichts mehr. Hat sich seit der Vorbereitung eine Rechnung oder Zahlung des Zeitraums geändert, verweigert die App das Markieren als abgegeben, bis Sie sie erneut vorbereiten.
- Die Liste **Zeitraum** bietet nur Zeiträume der Länge an, die unter **Voranmeldungszeitraum** in [Rechtliche Identität & E-Rechnung](app:/legal-identity) gewählt ist — monatlich, vierteljährlich oder jährlich; vierteljährlich, solange Sie nichts gewählt haben. Ein Zeitraum, der sich mit einer abgegebenen Voranmeldung überschneidet, kann nicht vorbereitet werden.
- **PDF** und **XML-Export** führen die Felder des Formulars Ihres Landes auf — die deutsche UStVA, die französische CA3, die britische VAT-Erklärung, die Schweizer MWST-Abrechnung, die kanadische GST/HST-Erklärung, das spanische Modelo 303, die italienische periodische Abrechnung —, jeder Betrag so gerundet, wie das Formular es verlangt: Bemessungsgrundlagen der UStVA in vollen Euro ohne Cent, die CA3 in ganzen Euro, die britischen Felder 6 bis 9 in ganzen Pfund. Die Umsätze werden nach Kategorie getrennt (Ausfuhren, innergemeinschaftliche Leistungen, steuerfreie Umsätze), die Vorsteuer auf Anlagegüter getrennt vom Rest. Andere Länder erhalten ein Feld je Steuersatz.
- In Deutschland und Frankreich schreiben **ELSTER-Datei (UStVA)** und **EDI-TVA-Datei (CA3)** die vorbereitete Erklärung im Format, das der Abgabeweg annimmt, aus denselben Feldern wie das PDF. Geben Sie die ELSTER-Datei an Ihre Übermittlungssoftware oder Ihre Steuerberatung, die EDI-TVA-Datei an Ihren EDI-Partner; die App übermittelt nichts. Die ELSTER-Datei fragt jedes Mal nach der Steuernummer (sie ist nicht die USt-IdNr.) und umfasst einen Monat oder ein Quartal; die EDI-TVA-Datei nimmt die SIREN aus der Registernummer oder aus einer französischen USt-IdNr.
- Ein abgegebener Zeitraum ist gesperrt. Ändert sich darin später etwas — eine stornierte Rechnung, eine verspätet mit früherem Datum erfasste Zahlung —, bleibt die abgegebene Voranmeldung, wie sie war, und die nächste Voranmeldung, die Sie vorbereiten, trägt den Unterschied als **Berichtigung für** diesen Zeitraum in einer eigenen Zeile (§ 17 UStG). Mit der Abgabe dieser Voranmeldung wird die Berichtigung festgehalten, sie wird also nur einmal erklärt. Auf dem deutschen Formular fließt sie in die Kennzahlen des Steuersatzes im laufenden Zeitraum ein; auf der französischen CA3 in die Zeilen 15 und 21.
- Mit eingeschalteter **Vorsteuer** listet die Erklärung auch die **Abziehbare Vorsteuer** der im Zeitraum genehmigten Ausgaben auf, je Steuersatz und getrennt von den Umsätzen, und die Summen zeigen die **Zahllast** oder den **Erstattungsanspruch**. Auf den Formularen geht sie in Kz 66 der UStVA, Zeile 20 der CA3, Box 4 im Vereinigten Königreich, Ziffer 400 in der Schweiz und Zeile 108 in Kanada.
- Die App übermittelt keine Voranmeldung: Deutschland gibt über ELSTER ab, Frankreich über EDI-TVA oder den Unternehmensbereich von impots.gouv. Die E-Rechnungsplattform transportiert nur Rechnungen.
- Sie ist eine Hilfe zur Abgabe, keine Steuerberatung. Prüfen Sie sie vor der Abgabe anhand Ihrer Buchhaltung.

**Siehe auch:** [Wann die Umsatzsteuer entsteht](help:user.money.vat.due) · [Buchhaltungsexporte](help:user.invoicing.accounting-export)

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

**Siehe auch:** [Die Umsatzsteuer-Voranmeldung vorbereiten](help:user.money.vat.declaration) · [Eine Lieferantenrechnung ausfüllen](help:user.money.purchases.bill-form)

### Die E-Rechnungs-Plattform

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie sagen DesKilo, wohin es Ihre Rechnungen als maschinenlesbare Dateien senden soll.

![](assets/help/images/user-money-einvoice-overview--f.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie die [E-Rechnungs-Plattform](app:/einvoice-config) (auch erreichbar über **Rechtliche Identität & E-Rechnung**).
2. Füllen Sie **Upload-URL** und **Token oder Zugangsdaten** aus, dazu die beiden optionalen Felder, wenn Ihre Plattform sie verlangt.
3. Tippen Sie auf **Speichern**. **Plattform entfernen** löscht die Einstellungen.

**Gut zu wissen**

- Jede Plattform, die einen Upload mit einem Token annimmt, funktioniert: eine zugelassene Plattform, ein Peppol-Zugangspunkt, eine nationale Plattform.
- Der Token wird auf dem Server gespeichert und nie wieder angezeigt.
- Die gültige Datei ist eine Rechnung nach EN 16931. Ob Ihr Land eine Plattform verlangt und welche, klären Sie mit Ihrer Buchhaltung.
- Die Datei zu übermitteln ist der zweite von drei Schritten: siehe [Was die App ausstellt und was bei Ihrer Steuerberatung bleibt](help:user.invoicing.scope).
- In Italien, Spanien, Polen und Rumänien wird keine echte Rechnung ausgestellt, bevor der Betreiber der Installation die Produktivzulassung der nationalen Plattform (in Italien das SdI) erfasst hat: ihre Referenz und ihren Tag, unter **Nationale E-Rechnungskanäle** auf seiner Seite **Meine Bereiche**. Prüfen Sie zuerst die Verbindung: **Testdokument senden** im Schritt E-Rechnung des Einrichtungsleitfadens: Die Proforma des laufenden Monats eines Mitglieds geht mit einer Testnummer an die Testumgebung der Plattform, mit deren Test-Zugangsdaten. Nichts wird ausgestellt, nummeriert oder gebucht. Sobald die Plattform es annimmt, sagt der Schritt, dass der Test angenommen ist; die echte Ausstellung öffnet er nicht. Neue Zugangsdaten oder eine andere Identität des Verkäufers verlangen einen neuen Test und eine neue Erfassung. Ein Bereich, der schon auf einen Test hin ausstellte, stellt weiter aus, bis der Betreiber seine Zulassung erfasst.

**Siehe auch:** [Eine E-Rechnung senden](help:user.money.einvoice.send) · [Rechtliche Identität](help:user.money.legal.identity)

### Upload-URL

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Die Adresse, unter der Ihre Plattform Rechnungen entgegennimmt.

![](assets/help/images/user-money-einvoice-endpoint--f.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie die [E-Rechnungs-Plattform](app:/einvoice-config).
2. Fügen Sie die Adresse bei **Upload-URL** ein, genau so, wie Ihre Plattform sie dokumentiert.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Sie stammt aus der Dokumentation Ihrer Plattform oder von Ihrem Anbieter.

**Siehe auch:** [Token oder Zugangsdaten](help:user.money.einvoice.token)

### Token oder Zugangsdaten

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Das Geheimnis, das der Plattform beweist, dass der Upload von Ihnen stammt.

![](assets/help/images/user-money-einvoice-token--f.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie die [E-Rechnungs-Plattform](app:/einvoice-config).
2. Fügen Sie den Schlüssel bei **Token oder Zugangsdaten** ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Nach dem Speichern steht auf dem Bildschirm „Ein Token ist gespeichert“. Geben Sie nur dann einen neuen ein, wenn Sie ihn ersetzen wollen.
- Er wird auf dem Server aufbewahrt und kommt nie wieder heraus.

**Siehe auch:** [Auth-Header](help:user.money.einvoice.auth-header)

### Auth-Header

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Der Name des Headers, der den Token trägt.

![](assets/help/images/user-money-einvoice-auth-header--f.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie die [E-Rechnungs-Plattform](app:/einvoice-config).
2. Erwartet Ihre Plattform einen anderen Header als den üblichen, geben Sie seinen Namen bei **Auth-Header (Standard Authorization)** ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Bleibt das Feld leer, wird `Authorization` verwendet.

**Siehe auch:** [Feldname der Datei](help:user.money.einvoice.file-field)

### Feldname der Datei

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Der Name des Formularfelds, das die Rechnungsdatei trägt.

![](assets/help/images/user-money-einvoice-file-field--f.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie die [E-Rechnungs-Plattform](app:/einvoice-config).
2. Erwartet Ihre Plattform einen anderen Feldnamen, geben Sie ihn bei **Feldname der Datei (Standard file)** ein.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Bleibt das Feld leer, wird `file` verwendet.

**Siehe auch:** [Upload-URL](help:user.money.einvoice.endpoint)

### Zustelldienst des Kunden

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Ihr Kunde erhält seine Rechnungen vielleicht nicht über eine staatliche Plattform, sondern über seinen eigenen Peppol-Zugangspunkt, ein Portal oder einen vereinbarten Upload-Dienst.

![](assets/help/images/user-money-einvoice-customer-delivery--f.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie die [E-Rechnungs-Plattform](app:/einvoice-config).
2. Füllen Sie beim **Zustelldienst des Kunden** dieselben vier Felder aus wie oben.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Er ist von der staatlichen Plattform getrennt. Beide können eingerichtet sein, und jede Rechnung bietet beide Sendewege an.

**Siehe auch:** [Eine E-Rechnung senden](help:user.money.einvoice.send)

### UAT-Endpunkt und -Token

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten üben, bevor Sie echte Rechnungen senden.

![](assets/help/images/user-money-einvoice-uat--f.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie die [E-Rechnungs-Plattform](app:/einvoice-config).
2. Füllen Sie unter **Testumgebungen (UAT / Dev)** **UAT-Upload-URL** und **UAT-Token oder Zugangsdaten** aus.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Die Wahl der Umgebung erscheint beim Senden nur, solange der Entwicklermodus eingeschaltet ist.
- Ein Testversand wird als Testversand protokolliert.

**Siehe auch:** [Dev-Endpunkt und -Token](help:user.money.einvoice.dev)

### Dev-Endpunkt und -Token

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Ein zweiter Test-Endpunkt, für die Entwicklung.

![](assets/help/images/user-money-einvoice-dev--f.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie die [E-Rechnungs-Plattform](app:/einvoice-config).
2. Füllen Sie unter **Testumgebungen (UAT / Dev)** **Dev-Upload-URL** und **Dev-Token oder Zugangsdaten** aus.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Es gelten dieselben Regeln wie bei UAT. Der echte Versand geht immer an den Produktiv-Endpunkt.

**Siehe auch:** [UAT-Endpunkt und -Token](help:user.money.einvoice.uat)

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

**Siehe auch:** [Die E-Rechnungs-Plattform](help:user.money.einvoice.overview) · [Der Bildschirm Rechnungsstellung](help:user.invoicing.hub)

### Die PDF-Vorlage der Rechnung

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten, dass Ihre Rechnungen nach Ihnen aussehen: Logo, Layout, Wortlaut.

![](assets/help/images/user-money-reports-invoice-template.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Berichte](app:/reports?section=templates) und den Reiter **Vorlagen**.
2. Tippen Sie auf **Berichtseditor**.

**Gut zu wissen**

- Die Vorlage ändert nur das PDF. Das XML der E-Rechnung wird nie angetastet.
- Eine ausgestellte Rechnung behält das Original, mit dem sie ausgestellt wurde: eine später geänderte Vorlage ändert nur die danach ausgestellten Rechnungen. Bilder, die eine Rechnung größer machen, als ein Original sein darf, verhindern, dass ihr Original aufbewahrt wird; verwenden Sie kleinere Bilder.
- Jede Person mit der Berechtigung, Dokumente zu gestalten, kann das tun.
- Eine Vorlage, die sich nicht darstellen lässt, blockiert nie ein Dokument: Das eingebaute Layout übernimmt.

**Siehe auch:** [Der Berichtseditor](help:user.money.reports.editor)

### Der Berichtseditor

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie gestalten ein Dokument auf einer Seite, statt Code zu schreiben.

![](assets/help/images/user-money-reports-editor.de.b8fa17aa9.jpg)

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

### Fertige Vorlagen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie beginnen mit einem fertigen Entwurf und ändern, was Sie möchten.

![](assets/help/images/user-money-reports-presets.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie den [Berichtseditor](app:/report-editor) und wählen Sie ein Dokument.
2. Tippen Sie auf **Vorlagen** und wählen Sie **Professionell**, **Klassisch**, **Einfach**, **Ausführlich** oder **Formeller Brief**.
3. Bestätigen Sie das Ersetzen, wenn die App fragt, bearbeiten Sie dann und **Speichern** Sie.

**Gut zu wissen**

- Das Ersetzen eines Layouts lässt sich mit **Rückgängig** zurücknehmen.
- Die strukturellen Berichte (Kontenplan, Badges, QR-Karten) haben ein mitgeliefertes Layout.
- Rechnungsvorlagen tragen bereits Ihre rechtlichen Angaben. Sie drucken weiterhin nur, was Sie unter den [Rechnungsangaben](help:user.money.legal.identity) eingegeben haben.

**Siehe auch:** [Der Berichtseditor](help:user.money.reports.editor)

### Ein Entwurf pro Sprache

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Ihre Mitglieder lesen ihre Dokumente in ihrer eigenen Sprache.

![](assets/help/images/user-money-reports-languages--f.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie den [Berichtseditor](app:/report-editor).
2. Wählen Sie unter dem Dokument **Standard (alle Sprachen)** oder eine der Sprachen EN, FR, DE, ES, IT.
3. Bearbeiten Sie die Bänder für diese Sprache und **Speichern** Sie. **Für diese Sprache den Standard verwenden** entfernt einen eigenen Entwurf.

**Gut zu wissen**

- Ein Punkt an einer Sprache bedeutet, dass sie einen eigenen Entwurf hat; sonst erbt sie den Standard.
- Das Dokument eines Mitglieds wird in dessen Sprache gedruckt, wenn dafür ein Entwurf existiert, sonst in der Standardsprache des Workspace.

**Siehe auch:** [Sprache des Workspace](help:user.workspace.settings.language)

### Der Bildschirm Rechnungsstellung

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie öffnen die Rechnungsstellung und sehen, was Ihnen geschuldet wird, was als Nächstes zu tun ist und die Rechnungen jedes Kunden.

![](assets/help/images/user-invoicing-hub--tasks.en.b37e2c0fb.jpg)

*Zu tun*

**Schritte**

1. Öffnen Sie die [Rechnungsstellung](app:/invoices).
2. Lesen Sie **Offen an Sie**: was **Überfällig** ist, was **Noch nicht fällig** ist, und die Zahlen **Berechnet im** und **Eingegangen im** dieses Monats.
3. Arbeiten Sie **Zu tun** ab: Jeder Eintrag sagt, was zu tun ist und für wie viele, und öffnet sich mit **Ansehen**. Ist nichts mehr übrig, steht dort **Alles ist erledigt.**
4. Wählen Sie darunter **Offen**, **Überfällig**, **Zu bestätigen**, **Bezahlt** oder **Gutschriften**, und lesen Sie die Liste nach **Kunden** oder nach **Rechnungen**. **Suchen** findet einen Kunden oder eine Nummer.
5. Tippen Sie auf **Neu** für eine einzelne Rechnung und auf **Mehr** für **Bezahlte und abgeschlossene Rechnungen**, **Meine eigenen Rechnungen**, **Rechnungsregister**, **PDF-Vorlage der Rechnung** und **So funktioniert die Abrechnung**.

**Gut zu wissen**

- Ein Kunde mit Vermietungen bis heute, die auf keiner Rechnung stehen, hat unter **Zu tun** einen eigenen Eintrag: Name, Anzahl der Vermietungen, Betrag und **Abrechnen**. Die Schaltfläche öffnet eine neue Rechnung mit diesen Vermietungen; die Seite des Kunden zeigt dieselbe Zeile. Spätere Termine einer wiederholten Vermietung warten, bis ihr Tag gekommen ist.
- Eine Gutschrift, die der Betrieb schuldet, zählt nie zu dem, was Ihnen geschuldet wird: Sie wartet in **Erstattungen auszahlen**.
- Jeder Status ist ein Wort und eine Farbe: **Heute fällig**, **Zahlung eingegangen · zuzuordnen**, **Wartet auf die Bestätigung des Kunden**, **Angehalten**. Eine Rechnung ist ab dem Tag nach ihrer Fälligkeit überfällig: Erst dann zählt sie die Tage, und erst dann wird eine Mahnung angeboten.
- Ihre eigenen Rechnungen finden Sie in Ihren Finanzen unter **Meine eigenen Rechnungen**.
- Rechnungen werden nie bearbeitet oder gelöscht: Eine falsche wird mit einer Ersatzrechnung korrigiert.
- Solange die Liste noch gelesen wird, steht dort **Noch nicht alles gelesen.** statt einer Zahl; gezählt wird, wenn alles da ist.
- Im Menü zählt die Zahl neben **Rechnungen**, was in den Rechnungen des Betriebs auf Sie wartet. Die Zahl neben **Meine Finanzen** betrifft nur Ihr eigenes Geld.

**Siehe auch:** [Den Monat abrechnen](help:user.invoicing.month) · [Eine Rechnung verfolgen](help:user.invoicing.open)

### Den Monat abrechnen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Im gerade beendeten Monat sind noch Kunden abzurechnen, und Sie stellen ihre Rechnungen in einem Durchgang aus.

![](assets/help/images/user-invoicing-month--review.en.b37e2c0fb.jpg)

*Muss ergänzt werden*

**Schritte**

1. Suchen Sie in der [Rechnungsstellung](app:/invoices) unter **Zu tun** den Eintrag mit dem Monat (zum Beispiel „April abrechnen“) und tippen Sie auf **Ansehen**.
2. Lesen Sie die Liste: Jeder Kunde mit etwas abzurechnen ist angehakt, mit seinem Betrag. **Alle** hakt alle zusammen an oder ab.
3. Ein Kunde mit **Muss ergänzt werden** sagt, was fehlt. Tippen Sie auf **Ergänzen**, vervollständigen Sie es und kehren Sie zurück: Der Kunde wird neu gelesen.
4. Tippen Sie auf die Schaltfläche zum Ausstellen mit Anzahl und Betrag.
5. Lesen Sie, was geschah (**Ausgestellt**, **Wartet auf eine Freigabe** oder **Nicht erledigt**), und tippen Sie auf **Fertig**.

**Gut zu wissen**

- Ein Monat, dessen Gutschriften die Kosten übersteigen, ergibt eine Gutschrift: Der Betrieb schuldet sie, und sie wartet in **Erstattungen auszahlen**.
- Fehlt eine Angabe Ihres Betriebs, wird das einmal oben gesagt, mit einem einzigen **Ergänzen**; nichts wird ausgestellt, solange sie fehlt.
- Was nicht erledigt wurde, bleibt in **Zu tun**, und **Für diese wiederholen** versucht es erneut, ohne etwas doppelt auszustellen.
- **Proforma ansehen** zeigt die Rechnung eines Kunden, bevor es sie gibt.

**Siehe auch:** [Der Bildschirm Rechnungsstellung](help:user.invoicing.hub) · [Eine Gutschrift auszahlen](help:user.invoicing.refunds)

### Eine Rechnung ausstellen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie stellen einem Mitglied einen Monat in Rechnung.

![](assets/help/images/user-invoicing-new-invoice.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie in der [Rechnungsstellung](app:/invoices) auf **Neu**. Für einen ganzen Monat siehe [Den Monat abrechnen](help:user.invoicing.month).
2. Wählen Sie das **Mitglied** und den Monat. Die Positionen stammen aus dem Erfassten.
3. Schalten Sie **Detaillierten Anhang aufnehmen (Check-ins, Services, Zahlungen)** ein, wenn Sie ihn wünschen.
4. Tippen Sie auf **Rechnung ausstellen**.

**Gut zu wissen**

- Rechnungen werden aus erfassten Daten abgeleitet und lassen sich nicht von Hand zusammenstellen. Die letzte Zeile ist der **Saldo**.
- Ein Monat kann pro Mitglied nur einmal abgerechnet werden, und bei einem laufenden Monat werden Sie gewarnt, dass sich Positionen ändern können.
- Fehlt eine erforderliche Angabe, listet **Vor der Ausstellung bitte ergänzen** sie auf (Adresse, Umsatzsteuer-ID, Befreiungsgrundlage, Steuersatz; auch das Land des Space, das ein Mitgliedstaat der Europäischen Union, das Vereinigte Königreich, die Schweiz oder Kanada sein muss).
- In dieser Version ist das Ausstellen in der App für Spaces in den Mitgliedstaaten der Europäischen Union, im Vereinigten Königreich, in der Schweiz und in Kanada möglich, auch für Kunden im Ausland: Ein Arbeitsplatz, ein Büro oder ein Raum trägt Ihre Umsatzsteuer, wo immer der Kunde lebt. Ausfuhrrechnungen, Rechnungen an befreite Käufer und eine Steuerschuldnerschaft des Empfängers ohne gültige VIES-Prüfung werden außerhalb der App mit Ihrer Buchhaltung ausgestellt, und eine allgemeine Dienstleistung an einen Kunden im Ausland braucht zuerst dessen Kundeneigenschaft (Unternehmer oder Verbraucher).
- Eine ausgestellte Rechnung ist signiert und unveränderlich.

**Siehe auch:** [Monatsabschluss-Assistent](help:user.invoicing.wizard)

### Ein Kundenprojekt führen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie legen ein Projekt für einen Kunden an, erfassen die Arbeit daran und sehen, was es einbringt und was es kostet.

**Schritte**

1. Öffnen Sie unter **Verkauf & Zahlungseingang** die [Projekte](app:/money/projects) und tippen Sie auf **Neues Projekt**.
2. Geben Sie die **Bezeichnung** ein und wählen Sie den **Kunden**. Einen Kunden, der noch nicht in der Liste steht, legen Sie an ihrem Ende mit **Neuer Kunde** an. Alles andere ist freiwillig.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Der **Beginn** ist heute, bis Sie ihn ändern. Geben Sie das **Ende** oder eine **Dauer** in Tagen, Wochen oder Monaten an: Es gilt, was Sie zuletzt eingegeben haben, und das andere wird daraus berechnet. Ein neuer Beginn lässt das Ende stehen; liegt das Ende vor dem Beginn, steht das unter dem Feld.
- An **Geplante Stunden** und **Budget ohne MwSt.** wird das Projekt gemessen.
- Die Kategorie steht unter **Mehr**. **Neue Kategorie** legt dort eine an, für alle, die die Einstellungen des Unternehmens ändern dürfen. Ohne Kategorie ist das Projekt einfach nicht zugeordnet.
- Tippen Sie im geöffneten Projekt auf **+ Zeit**, **+ Verkauf**, **+ Einkauf**, **+ Person** oder **+ Termin**. Das Projekt ist schon gewählt.
- Geben Sie eine Zeit so ein, wie Sie sie sagen: „2 T“, „7,5 h“, „1:30“ oder „90 min“. Ein Tag hat acht Stunden, und das Feld zeigt, wie es gelesen wurde, zum Beispiel „2 Tage = 16 h“. Eine Zahl allein sind Stunden.
- Macht eine freie Mitarbeiterin oder ein freier Mitarbeiter die Arbeit, wählen Sie den Lieferanten und geben Sie neben Ihrem Preis die **Kosten ohne MwSt. / h** ein. Vorgeschlagen wird, was dieser Lieferant zuletzt in diesem Projekt verlangt hat, sonst in einem anderen. Der Eintrag zeigt danach, wie beide Beträge entstehen: „16 h × 80,00 € = 1.280,00 € · Kosten 840,00 € (Atelier Plume)“.
- Die Lieferantenrechnung, die aus einem Eintrag entsteht, rechnet die MwSt. hinzu, zum Satz der letzten Rechnung dieses Lieferanten, sonst zu Ihrem eigenen Regelsatz. Vergleichen Sie sie mit dem Beleg, bevor Sie sie einreichen. Ein früherer Eintrag mit „inkl. MwSt.“ behält seinen Betrag.
- Die Liste ist Ihre eigene: Öffnen Sie **Einstellungen**, dann **Stammdaten**, dann **Leistungskategorien**, um eine hinzuzufügen oder umzubenennen. Ein neuer Name erscheint bei jedem Projekt, das ihr zugeordnet ist.
- Eine stillgelegte Kategorie wird für ein neues Projekt nicht angeboten.
- Ein Projekt, das angelegt wurde, bevor Kategorien gewählt wurden, behält die Worte, die es erhalten hat. Sind diese Worte der Name einer Ihrer Kategorien, wird das Projekt ihr zugeordnet; sonst zeigt es seine Worte, gefolgt von „keine Kategorie“.
- Um ein Projekt zu ändern, öffnen Sie es und tippen Sie auf **Projekt bearbeiten**: Das Formular, mit dem es angelegt wurde, öffnet sich mit Name, Kunde, Kategorie, Daten und Grenzen. Worte, die keine Kategorie sind, stehen unter der Auswahl, gefolgt von „keine Kategorie“, bis Sie eine wählen; ohne Auswahl gespeichert, behält das Projekt seine Worte.
- Wird die Änderung abgelehnt, etwa weil ein neuer Zeitraum erfasste Arbeit außerhalb ließe, bleibt das Formular mit Ihren Eingaben offen und sagt es.
- Können die Kategorien, die Kunden oder die Lieferanten nicht gelesen werden, nennt das Formular den Grund und bietet **Erneut versuchen** an; Ihre Eingaben bleiben stehen.
- Projekte stehen unter **Verkauf & Zahlungseingang**, neben den Angeboten und den Aufträgen. Auf einem breiten Bildschirm öffnet sich ein Projekt neben der Liste.
- Um ein Projekt abzurechnen, öffnen Sie es und tippen Sie auf **Zeit und Verkäufe abrechnen**. Seine erfasste Zeit (die Stunden zum Stundensatz) und seine Verkäufe (je eines zu seinem Preis) kommen in einen Rechnungsentwurf, jede Zeile nach dem Projekt benannt, die Zeit zuerst. Der Entwurf öffnet sich, um wie jede Rechnung geprüft und ausgestellt zu werden. Jeder Eintrag nennt danach diesen Entwurf, sodass nichts zweimal abgerechnet wird; ein geplanter Termin wird nicht abgerechnet. Die Schaltfläche erscheint, solange das Projekt noch nicht abgerechnete Zeit oder Verkäufe hat.

**Siehe auch:** [Eine Rechnung ausstellen](help:user.invoicing.new-invoice)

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
- Ein Meilenstein kann den Tag tragen, den Sie zugesagt haben: **Zugesagt für**. Rückt er nach hinten, zeigt das Diagramm diesen Tag weiter. Das **Ende** des Projekts ist im Diagramm sein **Termin**.
- Ist eine Aufgabe erledigt, geben Sie **Wirklich begonnen am** und **Wirklich beendet am** ein: Was auf sie wartet, wird von diesen Tagen an geplant.
- Den Zeitplan gibt es, sobald **Projektzeitplan** unter [Funktionen](app:/features) eingeschaltet ist. **Als Kalenderdatei speichern** gibt seine Tage an Outlook, Apple Kalender oder Google Kalender weiter.

**Siehe auch:** [Ein Kundenprojekt führen](help:user.invoicing.projects) · [Tag, Woche, Monat und Liste im Kalender](help:user.reserve.calendar-views)

### Eine Rechnung verfolgen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie öffnen eine Rechnung und sehen, wo sie steht, was geschah und das eine, was jetzt zu tun ist.

![](assets/help/images/user-invoicing-open--history.en.b37e2c0fb.jpg)

*Was geschah*

**Schritte**

1. Tippen Sie in der [Rechnungsstellung](app:/invoices) auf einen Kunden und dann auf die Rechnung (oder tippen Sie in der Liste nach **Rechnungen** darauf).
2. Lesen Sie oben, was vom Gesamtbetrag offen ist und wann es fällig ist, oder **Vollständig bezahlt**.
3. Lesen Sie **Was geschah**: die Ausstellung, ob und wann sie per E-Mail gesendet wurde, das Fälligkeitsdatum, jede Mahnung, eine vom Kunden gemeldete Zahlung, die Zahlung.
4. Nutzen Sie die Aktion unten: **Zahlung erhalten**, die Mahnung mit ihrer Stufe teilen, **Zahlung bestätigen**, **Zahlung zuordnen** oder **Zurückzahlen**.
5. Tippen Sie auf **Mehr** für das PDF (**PDF ansehen**, **PDF herunterladen**, **PDF teilen**), **Mahnungen anhalten**, **Eine Zahlung zuordnen** und die **Korrekturen**: **Mit einer Ersatzrechnung korrigieren**, **Diese Rechnung stornieren, irrtümlich ausgestellt**, **Den Rest abschreiben**.

**Eine Zahlung erfassen.** Der Kunde zahlt an der Theke, oder das Geld ist auf Ihrem Konto: Tippen Sie auf der Rechnung auf **Zahlung erhalten**. Der **Betrag** ist das, was noch offen ist, der **Tag** ist heute; ändern Sie beides, wenn es anders war, der Tag liegt aber nie nach heute. Wählen Sie die **Zahlungsart**: **Bar**, **Karte**, **Überweisung**, **Scheck** oder eine andere; die auf der Rechnung vereinbarte oder die zuletzt benutzte ist schon gewählt. Bei Bedarf **Notiz hinzufügen**, dann auf **Speichern** tippen. Die Rechnung eines Auftrags wird genauso bezahlt, auf ihrer eigenen Seite.

**Ein Teil davon oder mehr als offen ist.** Vor dem Speichern sagt das Formular, wozu der Betrag führt: **Die Rechnung ist bezahlt**, wie viel offen bleibt oder wie viel als Guthaben des Kunden bleibt. Nach einem Teil bleibt **Zahlung erhalten** für den Rest auf der Seite. Ein Guthaben bezahlt eine andere Rechnung, sobald Sie es ihr zuordnen.

**Wenn die Zahlung wartet.** Ohne Validierungsregel für Zahlungen zählt eine Zahlung, die Sie für einen Kunden erfassen, sofort. Mit einer Regel kann sie warten: Die Seite sagt dann **Wartet auf die Bestätigung des Kunden** oder, wenn der Kunde keinen Zugang hat, **Wartet auf eine zweite Freigabe**. Die zweite Person findet sie unter **Wartet auf Ihre Bestätigung**, siehe [Eine Anfrage annehmen oder ablehnen](help:user.collaborate.accept). Eine Zahlung auf Ihre eigene Rechnung wartet auf jemand anderen, der auf der Rechnung auf **Zahlung bestätigen** oder **Nicht erhalten** tippt; sind Sie Inhaber und sagt die Regel **Die Inhaberschaft darf das Eigene freigeben** und verlangt nur eine Person, oder kann sonst niemand entscheiden, zählt sie sofort. Solange eine Zahlung wartet, lässt sich auf dieser Rechnung keine weitere erfassen.

**Gut zu wissen**

- **Per E-Mail** sendet die Rechnung an die Kontakt-E-Mail des Kunden, und **Erneut senden** sendet sie noch einmal. Eine vom Anbieter angenommene E-Mail beweist nicht, dass sie gelesen wurde.
- Von der Testseite geht die Rechnung an Sie, nicht an den Kunden, und die Seite sagt es vor dem Senden: siehe [Wofür ein Testspace da ist](help:user.advanced.test-space).
- Ist sie angehalten, geht keine Mahnung hinaus, bis Sie sie freigeben.
- Ersetzen oder Stornieren wird angeboten, solange der Rechnung nichts zugeordnet ist, **Den Rest abschreiben**, sobald ein Teil bezahlt wurde. Eine Rechnung wird nie bearbeitet.
- Ein Kunde, der eine Zahlung meldet, wartet auf Sie: Prüfen Sie Ihre Bank, dann **Zahlung bestätigen** oder **Nicht erhalten**. Diese Knöpfe hat nur, wer jetzt darüber entscheiden darf; alle anderen lesen **Wartet auf eine zweite Freigabe**.
- **Angewandte Steuerregeln**, eingeklappt unter den Beträgen, nennt die datierten Steuerregeln, nach denen die Rechnung oder Gutschrift erstellt wurde: die Regel, den Tag, an dem ihre Fassung beginnt, und den Tag, zu dem sie gelesen wurde. Eine Gutschrift nennt die der Rechnung, die sie berichtigt. Bei einem älteren Dokument fehlt dieser Teil. Um die Zeilen zu drucken, setzen Sie das Feld `tax_rules` in Ihre Rechnungsvorlage; keine fertige Vorlage druckt sie.

**Siehe auch:** [Mahnungen teilen](help:user.invoicing.reminders) · [Eine eingegangene Zahlung zuordnen](help:user.invoicing.payments)

### Mahnungen teilen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

In Ihrem Raum werden Mahnungen von Hand geteilt, und einige sind fällig.

![](assets/help/images/user-invoicing-reminders--queue.en.b37e2c0fb.jpg)

*Zu teilende Mahnungen*

**Schritte**

1. Suchen Sie in der [Rechnungsstellung](app:/invoices) unter **Zu tun** **Mahnungen von Hand teilen** und tippen Sie auf **Ansehen**.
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

### Eine eingegangene Zahlung zuordnen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Eine Zahlung steht schon auf dem Konto des Kunden, zum Beispiel aus dem Kontoauszug, und Sie sagen, welche Rechnungen sie bezahlt. Geld, das für eine Rechnung eingeht, erfassen Sie mit **Zahlung erhalten** auf der Rechnung: siehe [Eine Rechnung verfolgen](help:user.invoicing.open).

![](assets/help/images/user-invoicing-payments--payment.en.b37e2c0fb.jpg)

*Zahlungen zuordnen*

![](assets/help/images/user-invoicing-payments--assignment.en.b37e2c0fb.jpg)

*Rechnungen zuordnen*

**Schritte**

1. Suchen Sie in der [Rechnungsstellung](app:/invoices) unter **Zu tun** **Zahlungen zuordnen**, tippen Sie auf **Ansehen** und dann beim Kunden auf **Zuordnen**.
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

### Eine Gutschrift auszahlen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Der Betrieb schuldet einem Kunden Geld aus einer Gutschrift, und Sie erfassen, dass es ausgezahlt wurde.

![](assets/help/images/user-invoicing-refunds--refund.en.b254ff59b.jpg)

*Der Betrieb schuldet diese Erstattung*

**Schritte**

1. Suchen Sie in der [Rechnungsstellung](app:/invoices) unter **Zu tun** **Erstattungen auszahlen** und tippen Sie auf **Ansehen**.
2. Tippen Sie auf den Kunden und dann auf die Gutschrift: Dort steht **Erstattung offen** und **Der Betrieb schuldet diese Erstattung**.
3. Tippen Sie auf **Zurückzahlen**, prüfen Sie Betrag, Tag und Art, und tippen Sie dann auf **Zurückzahlen**. [Eine Gutschrift zurückzahlen](help:user.money.invoices.pay-back) erklärt das Formular.

**Gut zu wissen**

- Eine Gutschrift zählt nie zu **Offen an Sie**.
- Ist alles zurückgezahlt, steht bei der Gutschrift **Erstattet**, und sie verlässt **Zu tun**.

**Siehe auch:** [Den Monat abrechnen](help:user.invoicing.month)

### Die Seite eines Kunden und sein Kontoauszug

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten alles zu einem Kunden: was er schuldet, seine Rechnungen und einen Kontoauszug zum Versenden.

![](assets/help/images/user-invoicing-customer--balance.en.b37e2c0fb.jpg)

*Schuldet*

![](assets/help/images/user-invoicing-customer--story.en.b37e2c0fb.jpg)

*Verlauf*

**Schritte**

1. Tippen Sie in der [Rechnungsstellung](app:/invoices) auf den Kunden.
2. Lesen Sie, was er **Schuldet**, oder **Nichts offen**, und ein Guthaben: Zahlungen, die noch keine Rechnung genommen hat.
3. Lesen Sie die **Rechnungen** und den **Verlauf**: Ausstellungen, Zahlungen, geteilte Mahnungen, gemeldete Zahlungen.
4. Tippen Sie auf **Kontoübersicht** für die offenen Posten zum heutigen Tag oder auf **Kontoauszug für einen Zeitraum** für die Bewegungen zwischen zwei Daten mit Anfangs- und Endsaldo.

**Gut zu wissen**

- Ein Kontoauszug ist in einer Währung; gibt es mehrere, wählen Sie eine.
- Ist nichts offen, gibt es keine Kontoübersicht zum heutigen Tag zu drucken.
- In einem Kontoauszug für einen Zeitraum werden Salden vor dem ersten erfassten Tag aus den heutigen Daten rekonstruiert, und der Auszug sagt es.

**Siehe auch:** [Eine eingegangene Zahlung zuordnen](help:user.invoicing.payments)

### Der Monatsabschluss-Assistent

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Ein geführter Weg für die Geldroutine: ausstellen, senden, mahnen, Zahlungen erfassen, zuordnen und abschließen.

![](assets/help/images/user-invoicing-wizard.de.b8fa17aa9.jpg)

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

### Rechnungen zu einer zusammenfassen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Ein Mitglied hat mehrere offene Rechnungen und soll nur eine bezahlen.

![](assets/help/images/user-invoicing-settlement.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie in der [Rechnungsstellung](app:/invoices) auf **Mehr** und auf **Rechnungen zu einer zusammenfassen**.
2. Wählen Sie mindestens zwei offene Rechnungen desselben Mitglieds.
3. Bestätigen Sie. Sie werden gefragt, ob die zusammengefassten Rechnungen angehängt werden sollen.

**Gut zu wissen**

- Die neue Rechnung ist, was geschuldet und angemahnt wird. Die Originale bleiben dahinter lesbar.
- Zeilen und Umsatzsteuer werden übernommen; die Umsatzsteuererklärung zählt die Originale nur einmal.

**Siehe auch:** [Offene Rechnungen](help:user.invoicing.open)

### Eine gemeinsame Ausgabe verteilen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Ein Kostenpunkt, den die Gemeinschaft teilt, wird auf die Mitglieder aufgeteilt.

![](assets/help/images/user-invoicing-shared-expense.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Meine Finanzen](app:/money) und tippen Sie neben **Einkäufe** auf **Ausgabe verteilen**.
2. Beschreiben Sie **Die Ausgabe** und wählen Sie dann **Verteilen nach**: **Gleich**, **Abo**, **Nutzung** oder **Eigener Schlüssel**.
3. Prüfen Sie die **Anteile**, wählen Sie jemanden ab, um ihn **Ausnehmen**, und tippen Sie auf **Anteile buchen**.

**Gut zu wissen**

- Sobald sie gebucht sind (nach der Freigabe, falls eine Regel sie verlangt), landen die Anteile als Zeilen auf der nächsten Nutzungsrechnung jedes Mitglieds.
- **Umkehrung — als Gutschriften zurückgeben** gibt das Geld zurück.
- **Diese Regel merken** schlägt die angepasste Regel im nächsten Monat erneut vor.

**Siehe auch:** [Der Monatsabschluss-Assistent](help:user.invoicing.wizard)

### Mahnregeln

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie entscheiden, wann und wie oft eine überfällige Rechnung angemahnt wird.

![](assets/help/images/user-money-reminders-rules.de.b8fa17aa9.jpg)

**Schritte**

1. Tippen Sie in der [Rechnungsstellung](app:/invoices) auf **Mehr** und auf **Mahnregeln**.
2. Legen Sie die **Anzahl der Mahnstufen**, die **Tage zum Bezahlen vor der ersten Erinnerung** und die **Tage zwischen den Mahnungen** fest.
3. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Mahnungen drucken die Zahlungsangaben, die Sie eingerichtet haben.
- Eine Mahnung wird zur Rechnung vermerkt und erscheint als Badge *Erinnert*.

**Siehe auch:** [Automatische Mahnungen](help:user.money.reminders.automatic) · [Zahlungsbedingungen](help:user.money.legal.payment-terms)

### Automatische Mahnungen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten, dass Mahnungen von selbst hinausgehen.

![](assets/help/images/user-money-reminders-automatic.de.b8fa17aa9.jpg)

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

### Das Rechnungsregister

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Alle Rechnungen in einer sortierbaren Liste.

![](assets/help/images/user-invoicing-register.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie das [Rechnungsregister](app:/invoice-register).
2. Wählen Sie das **Jahr** oder **Alle Jahre**.
3. Sortieren Sie nach **Nummer**, **Datum**, **Bezeichnung** oder **Betrag**; die Summe steht unten.

**Gut zu wissen**

- Mitglieder sehen ihre eigenen; wer Rechnungen ausstellt, sieht die des Workspace.
- Der Buchhaltungsexport beginnt hier.

**Siehe auch:** [Buchhaltungsexporte](help:user.invoicing.accounting-export)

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

### Buchhaltungsexporte

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie übergeben Ihrer Buchhaltung die Rechnungen und Zahlungen des Jahres.

![](assets/help/images/user-invoicing-accounting-export.de.b8fa17aa9.jpg)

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

**Siehe auch:** [Steuerkonto](help:user.money.vat.account) · [Das Rechnungsregister](help:user.invoicing.register)

### Geht der Zeitraum auf?

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Bevor Zahlen an Ihre Buchhaltung gehen, sehen Sie, ob ein Zeitraum aufgeht: was Kunden am Anfang schuldeten, was sich bewegt hat und was sie am Ende schulden.

**Schritte**

1. Öffnen Sie [Buchhaltung & MwSt](app:/money/accounting) und gehen Sie zu **Geht der Zeitraum auf?**.
2. Tippen Sie auf die Daten, um einen anderen Zeitraum zu wählen, dann auf **Diesen Zeitraum prüfen**. Ein großer Betrieb wartet einige Sekunden.
3. Lesen Sie die erste Zeile, dann die Tabelle jeder Währung, dann die Abweichungen. Tippen Sie auf eine Zeile, um ihren Beleg zu öffnen.

**Gut zu wissen**

- Fünf Teile werden geprüft: **Kundensalden**, **Buchungen**, **Zahlungen über Anbieter**, **Laufende Prüfungen** und **An die Buchhaltung gesendet**. Der Zeitraum geht nur auf, wenn alle fünf aufgehen.
- **Nicht geprüft** heißt, dass ein Teil nicht gelesen werden konnte. Es heißt nie, dass der Teil stimmt. Führen Sie die Prüfung erneut aus oder wählen Sie einen kürzeren Zeitraum.
- **Bekannt und richtig** zeigt, was ungewöhnlich aussieht und stimmt, etwa eine Steuer, die zu einem anderen Monat gehört.
- **Nicht festgehalten** neben **An die Buchhaltung gesendet** heißt, dass Buchungszeiträume und Buchhaltungssysteme ausgeschaltet sind. Das ist eine Einstellung, kein Fehler.
- Die Prüfung nennt auch eine Rechnung, wenn in einem abgeschlossenen Zeitraum ein anderer Zahlungseingang steht, als die Zahlungen dieser Tage ergeben. Sie entscheiden: Öffnen Sie den Zeitraum mit einem Grund wieder und exportieren Sie ihn erneut, oder lassen Sie die Abweichung von Ihrer Buchhaltung in einem offenen Zeitraum buchen. Zu viel im abgeschlossenen Zeitraum: Kunden im Soll, Bank im Haben. Zu wenig: umgekehrt.
- Eine Zahlung, die Sie erst nach dem Abschluss ihres Monats genehmigen, wird am Tag der Genehmigung gebucht. Ihr Text in den Büchern nennt den Tag, an dem das Geld eingegangen ist.
- Die Prüfung zeigt nur. Sie berichtigt nichts und bucht nichts.
- Bei mehreren Standorten betreffen die Buchungen und die Exporte nur den gewählten Standort. Die übrigen Teile betreffen den ganzen Betrieb.

**Siehe auch:** [Buchhaltungsexporte](help:user.invoicing.accounting-export) · [Übertragungen](help:user.invoicing.transfers)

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

### Die Buchhaltung

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie führen die Bücher in DesKilo, oder Ihr Steuerberater führt sie, und Sie möchten die Dateien des Jahres mit jedem Beleg darin.

**Schritte**

1. Öffnen Sie [Buchhaltung](app:/money/accounting/chart) unter **Kasse und Buchhaltung** oder über die Karte auf der Seite **Stammdaten**. Die Seite zeigt drei Schritte mit ihrem Stand und öffnet beim ersten offenen. Bei mehreren Standorten wählen Sie den Standort in der Leiste.
2. Beantworten Sie **Wer führt Ihre Bücher?**: **Ich selbst, hier** oder **Mein Steuerberater**. Aussteller, Währung und Jahresbeginn sind ausgefüllt; **Ändern** zeigt sie. **Ich selbst, hier** legt auch die vorgeschlagenen Konten an.
3. Unter **Konten** legen Sie ein Konto an oder tippen eines an, um es zu bearbeiten. Unter **Buchungsarten** tippen Sie neben einer Art auf **Ändern**, wählen das Konto und den Tag, ab dem es gilt, und speichern.
4. Unter **Journale und Export** tippen Sie auf eine Datei. Kann eine Datei nicht erstellt werden, steht der Grund daneben, mit einer Schaltfläche zum passenden Schritt.

**Gut zu wissen**

- Die Konten gelten ab dem Beginn des Jahres mit Ihrem ersten Beleg. Beginnen Ihre später, zählt die Seite die ausgelassenen Belege und bietet an, die Konten ab diesem Tag anzuwenden. Eine abgeschlossene Periode wird nie geändert.
- Waren und Leistungen können eigene Konten haben. Sobald **Warenverkauf** und **Wareneinkauf zum Weiterverkauf** ein Konto haben, gehen Rechnungszeilen mit Waren und Einkäufe mit dem Zweck **Handelsware zum Weiterverkauf** dorthin; ohne Konto bleiben sie bei Erlösen und Vorräten.
- Es wird kein Journal geschrieben, solange die Bücher keinen Beleg des Jahres enthalten: Die Seite sagt, wie viele fehlen.
- Sobald eine Buchungsart ein Konto benutzt, bleiben Nummer, Typ und Buchungen unverändert. Ein Konto ohne Buchungsart lässt sich entfernen.
- Eine Änderung gilt ab ihrem Tag und schreibt nichts Früheres um.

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

**Siehe auch:** [Übertragungen: die digitale Verbindung zu Ihrem Buchhaltungssystem](help:user.invoicing.transfers)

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

### Business-Analysen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie sehen sich an, wie der Workspace abschneidet.

**Schritte**

1. Öffnen Sie die [Business-Analysen](app:/bi) oder im Menü **Reporting**.
2. Wählen Sie die **Zeitraumlänge** (**Monat**, **Quartal**, **Jahr**), einen Vergleich und, wo angeboten, eine Gruppierung.
3. Lesen Sie die Analysen nach Bereich, etwa **Finanzen** (**Fakturiert**, **Eingenommen**) und **Flächen und Kapazität**.
4. Speichern Sie unter **Ansichten** eine Ansicht oder tippen Sie auf **Als PDF exportieren**.

**Angezeigte Analysen** wählt, welche Analysen die Seite zeigt und in welcher Reihenfolge: Haken Sie die gewünschten an und ziehen Sie den Griff einer Zeile, um sie zu verschieben (die Pfeile daneben tun dasselbe über die Tastatur). Ihre Auswahl wird für Sie in diesem Arbeitsbereich auf jedem Gerät gemerkt und beim nächsten Mal wieder geöffnet; eine Adresse, die Analysen nennt, oder eine geöffnete Ansicht hat für diesen Besuch Vorrang. **Zurück zum Standard** löscht sie.

**Gut zu wissen**

- Sie sehen nur Analysen, die Sie lesen dürfen.
- Eingenommen sind Zahlungen, die Rechnungen zugeordnet sind. Es ist kein Gewinn: Es sind keine Kosten in der Zahl.
- Der laufende Zeitraum ist unvollständig; seine Zahlen ändern sich noch.
- Unter einer Zahl steht höchstens eine Zeile: die, die ihre Bedeutung ändert, etwa dass der Zeitraum noch läuft oder dass etwas nicht mitgezählt ist.
- **So wird gezählt** am Ende der Seite öffnet alles Übrige: zuerst, einmal, was die Zahlen gemeinsam haben, dann die eigenen Hinweise jeder Zahl unter ihrem Namen. Das PDF druckt die Hinweise bei jeder Zahl.

**Siehe auch:** [Der Bildschirm Rechnungsstellung](help:user.invoicing.hub)

### Kosten, Fälligkeiten und geteilte Kosten in der Analyse

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten die Einkaufsseite der Analyse: was der Raum ausgegeben hat, noch schuldet und noch zu zahlen erwartet, und wie geteilte Kosten auf jede Ressource fallen.

**Schritte**

1. Öffnen Sie [Geschäftsanalyse](app:/bi) und wählen Sie die Monate.
2. Lesen Sie **Betriebsaufwand (erfasst)**, **Fakturiert abzüglich erfasstem Betriebsaufwand**, **Bilanzielle Abschreibungen (erfasst)** und **Angeschaffte Ausstattung (aktiviert)**.
3. Lesen Sie **Ausgezahlt (erfasst)**, **Noch abzurechnen (Verträge)** und **Voraussichtlich zu zahlen (offen + Verträge)** für die Geldseite.
4. Lesen Sie **Geteilte Kosten nach Ressource** und tippen Sie auf **Verteilungsregeln**, um festzulegen, wie eine Einkaufskategorie auf Etagen und Büros verteilt wird.
5. Wählen Sie in einer Regel die **Einkaufskategorie** (oder **Eine Einkaufszeile**), die **Gewichte (ganze Zahlen; leer oder 0: kein Anteil)**, die **Grundlage (warum diese Gewichte)** und **Gültig ab**, dann speichern. **Regel beenden** beendet sie ab diesem Monat.

**Gut zu wissen**

- Die Zahlen sagen, was sie zählen. **Fakturiert abzüglich erfasstem Betriebsaufwand** ist kein Gewinn: Abschreibungen, Löhne und Bankgebühren fehlen. **Ausgezahlt (erfasst)** sind erfasste Zahlungen, kein abgestimmter Kontostand. Darunter sagt die Karte, wie viel davon die Bank bestätigt hat: der Teil dieser Zahlungen, den importierte Kontoauszugszeilen tragen, gezählt im Monat, in dem die Zahlung gemeldet wurde, auch wenn die Bank sie später gebucht hat. Eine zurückgekommene Zahlung ist nicht bestätigt.
- Abschreibungen sind nur bekannt, wenn bestätigte Buchwerte Ihrer Steuerberatung genau die gewählten Monate abdecken; sonst unbekannt, nie 0.
- Kosten, die keine Regel verteilt, bleiben unverteilt, nie gleichmäßig geteilt. Die Verteilung ist eine Analyse: Kein Mitglied wird belastet und kein Beleg ändert sich.
- Jede Kostenzeile wird einmal verteilt, ein Quartal ist also auf den Cent die Summe seiner Monate. Eine Einkaufszeile, die ihren Schreibtisch, ihr Büro oder ihre Etage nennt, zählt dort vor jeder Kategorieregel; eine, die nur ihren Standort nennt und die keine Regel verteilt, zählt beim Standort. **Zeilen hinter den Beträgen** öffnet für jede Ressource und jeden Standort die Kostenzeilen hinter dem Betrag, mit der Regel und der Fassung, die jede verteilt hat.
- Verteilungsregeln brauchen **Tarife und Abrechnungsregeln verwalten**.

**Siehe auch:** [Business-Analysen](help:user.invoicing.bi) · [Das Anlagenverzeichnis](help:user.money.purchases.equipment)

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

### Ein Space hat zwei Seiten

**Zielgruppe:** Inhaber

Sie möchten einen Ort zum Ausprobieren, ohne die echten Buchungen und Rechnungen anzufassen. Ein Space kann als Paar angelegt werden: eine Testseite und eine echte Seite mit demselben Namen.

![](assets/help/images/user-advanced-environments.de.b8fa17aa9.jpg)

**Schritte**

1. Lassen Sie beim Anlegen eines Space **Das Paar Entwicklung und Produktion anlegen** angehakt. Beide Seiten gehören Ihnen von der ersten Sekunde an.
2. Sie haben schon einen einzelnen Space? Öffnen Sie die [Einstellungen](app:/settings), gehen Sie zu **Governance** und tippen Sie auf **Zwilling anlegen**. Die Konfiguration wird einmal kopiert.
3. Ab dann sind die beiden Seiten unabhängig. Nur eine Ausrollung bringt etwas von der einen auf die andere.

**Gut zu wissen**

- Die Entwicklungsseite heißt **Entwicklung — zum Ausprobieren**. Die Produktionsseite heißt **Produktion — die Rechnungen sind geschuldet**.
- Jedes auf der Entwicklungsseite gedruckte Dokument trägt ein Wasserzeichen, damit es nicht mit einem echten verwechselt wird.
- **Zwilling anlegen** erscheint nur, wenn die Funktion **Umgebungspaare** eingeschaltet ist, und nur für den Inhaber. Das Ausspielen zwischen den Seiten liegt bei den Inhabern der Deploy-Berechtigungen.
- Mitglieder, Buchungen, Rechnungen und Zahlungen werden nie zwischen den Seiten kopiert.

**Siehe auch:** [Eine Seite betreten](help:user.advanced.enter-environment) · [Ein Testspace](help:user.advanced.test-space)

### Die echte oder die Testseite betreten

**Zielgruppe:** Alle

Sie möchten einen Space auf der Seite öffnen, die Sie brauchen. Ihr Konto sieht beide Seiten eines Paars, jede mit einer eigenen Schaltfläche.

**Schritte**

1. Öffnen Sie [Ich](app:/me) und suchen Sie den Space unter **Meine Spaces**.
2. Tippen Sie auf **Arbeitsbereich öffnen** für die echte Seite oder auf **Testbereich** für die Seite zum Üben.
3. Oder öffnen Sie die [Profile](app:/profiles): Das Paar ist eine Karte. Tippen Sie darauf, dann auf **Umgebung wählen** zwischen **DEV** und **PROD**.

**Gut zu wissen**

- Eine Seite, die Sie nicht betreten dürfen, ist ausgegraut und tut nichts.
- Wer Mitglied der echten Seite ist, ist immer auch Mitglied der Testseite.
- Die Test-Schaltfläche trägt den Hinweis „Testbereich: Übungsbuchungen und -rechnungen“; die echte „Echte Buchungen und Rechnungen“.

**Siehe auch:** [Wer ausrollen darf](help:user.advanced.deploy-permissions)

### Wofür ein Testspace da ist

**Zielgruppe:** Inhaber

Sie wollen Preise, Regeln oder den Plan ändern und zuerst die Wirkung sehen. Tun Sie es im Testspace.

**Schritte**

1. Betreten Sie die Testseite mit **Testbereich**.
2. Konfigurieren Sie, importieren Sie eine Space-Datei, laden Sie eine Kollegin oder einen Kollegen ein, stellen Sie eine Probe-Rechnung aus, verschieben Sie Plätze, drucken Sie.
3. Wenn alles stimmt, [rollen Sie es auf die echte Seite aus](help:user.advanced.deploy).

**Gut zu wissen**

- Der Schalter **Art des Space** in den [Einstellungen](app:/settings) (unter **Governance**) sagt, welche Art ein Space ist. Nur Inhaber sehen ihn.
- Wenn Sie einen Space zur Produktion erklären, fragt die App **Diesen Space zur Produktion erklären?** — das Banner verschwindet und Dokumente verlieren ihr Wasserzeichen. Bereits ausgestellte Rechnungen behalten das Wasserzeichen, das sie hatten.
- Erklären Sie einen Space nur dann zur Produktion, wenn die Rechnungen, die ihn verlassen, wirklich geschuldet sind.
- **Als zweite Person entscheiden (Testseite)**: Auf einer Testseite, die nie echt war, trifft ihr Inhaber die Entscheidungen, die sonst auf eine zweite Person warten: eine Anfrage, eine Lieferantenrechnung, eine Zahlung, eine Forderung, eine Gutschrift. Die Seite nennt, wer auf der echten Seite entscheiden würde, und der Verlauf hält fest, dass allein auf der Testseite entschieden wurde. Ein Space, der einmal echt war, fragt weiter seine zweite Person, auch nachdem er auf Test umgestellt wurde.
- Eine Rechnung, eine Mahnung oder eine Bestellung, die Sie von der Testseite per E-Mail senden, geht an Sie, nie an den Kunden oder den Lieferanten. Ihr Betreff beginnt mit [Test], und die Seite sagt es vor dem Senden. Eine Benachrichtigung von der Testseite sagt am Anfang, dass sie ein Test ist.
- Unter dem Schalter **Art des Space** sagt die Testseite eines Paars, was sie enthält. **Hier erfundene Namen zeigen** ersetzt Namen, Adressen und Fotos auf dem Bildschirm durch erfundene, nur auf dieser Seite; am Gespeicherten ändert sich nichts.
- Wenn Sie jemanden einladen, können Sie wählen, ob die Person auch den Produktions-Space erreicht: **Testbereich** oder **Produktions-Workspace**. Dem Testspace tritt sie in jedem Fall bei.

**Siehe auch:** [Ein Space hat zwei Seiten](help:user.advanced.environments)

### Wer ausrollen und in die Produktion darf

**Zielgruppe:** Inhaber · Mitinhaber

Sie entscheiden, wer die echte Seite anfassen darf. Drei Berechtigungen in der Rollenmatrix steuern das.

**Schritte**

1. Öffnen Sie die [Rollen](app:/roles).
2. Suchen Sie **Den Produktionsraum betreten**, **In die Entwicklung ausrollen** und **In die Produktion ausrollen**.
3. Schalten Sie jede für die Rollen ein, die sie brauchen.

**Gut zu wissen**

- Inhaber und Mitinhaber haben alle drei. Administratoren haben **In die Entwicklung ausrollen** und **Den Produktionsraum betreten**. Mitglieder haben keine, bis Sie sie vergeben.
- Wer in die Produktion ausrollen darf, darf immer auch in die Entwicklung ausrollen.
- Eine Rolle betritt die Produktionsseite nur, solange sie **Den Produktionsraum betreten** hat: Eine Einladung oder ein Beitritt in die Produktion wird sonst abgelehnt, und die App sagt warum.

**Siehe auch:** [Die Rollenmatrix](help:user.roles.matrix) · [Zwischen den Seiten ausrollen](help:user.advanced.deploy)

### Zwischen den beiden Seiten ausrollen

**Zielgruppe:** Inhaber · Mitinhaber · Administrator:in

Sie haben die Konfiguration auf einer Seite festgelegt und möchten, dass die andere sie bekommt.

**Schritte**

1. Stellen Sie sich auf die Seite, in die geschrieben werden soll, und öffnen Sie [Einstellungen](app:/settings) → **Governance** → [Ausrollung](app:/deployment).
2. Haken Sie an, was mitreisen soll. Die Objekte sind gruppiert als **Konfiguration**, **Stammdaten** und **Berichte**; was ein Objekt **braucht**, wird mit angehakt.
3. Tippen Sie auf **Aus der PROD holen…** (von der Entwicklungsseite aus) oder **Aus der DEV holen…** (von der Produktionsseite aus).
4. Lesen Sie die Vorschau: **Was sich auf der Produktionsseite ändert**, oder auf der Entwicklungsseite. Wenn beide Seiten übereinstimmen, steht dort **Keine Änderung**.
5. Bestätigen Sie. Die Frage nennt die Seite, in die geschrieben wird: **In diese DEV ausrollen?** oder **In diese PROD ausrollen?**

**Gut zu wissen**

- Eine Ausrollung geht immer in die Seite, auf der Sie stehen. Nichts kann versehentlich auf die andere Seite geschoben werden.
- Jede Ausrollung landet im **Journal**. **Zurückrollen** bei der letzten stellt wieder her, was die Seite vorher hatte.
- Raumpläne werden zusammengeführt: Was nur diese Seite hat, bleibt erhalten, weil ein Platz eine Buchung tragen kann. Badge-Tags reisen nie mit.
- Mitglieder, Buchungen, Rechnungen, Zahlungen, Ereignisse und Zugangsdaten reisen nie mit.
- Der Eintrag erscheint nur, wenn die Funktion **Ausrollungen** eingeschaltet ist, der Space einen Zwilling hat und Sie eine Ausroll-Berechtigung haben.

**Siehe auch:** [Wer ausrollen darf](help:user.advanced.deploy-permissions)

### Status des Workspace und das Jahresarchiv

**Zielgruppe:** Inhaber · Administrator:in · Abrechnungsadministrator:in

Sie möchten auf einen Blick sehen, was der Space in Rechnung gestellt und eingenommen hat, und eine vollständige Datei des Jahres für Ihre Unterlagen.

**Schritte**

1. Öffnen Sie die [Lage des Arbeitsbereichs](app:/money/status). Wählen Sie die Monate bei **Von** und **Bis**.
2. Lesen Sie **Fakturiert**, **Gutschriften**, **Zugeordnete Zahlungen**, **Eingegangene Zahlungen**, **Erstattete Ausgaben**, **Umgelegte Ausgaben** und **Gewährte Gutschriften**; **Netto** fasst es zusammen. Tippen Sie auf den Drucker, um die **Lage drucken**.
3. Wählen Sie für die Jahresdatei in den Rechnungsexporten **Jahresarchiv (zip)**.

**Gut zu wissen**

- **Netto** ist weder ein Gewinn noch ein Kontostand. Zugeordnete und eingegangene Zahlungen überschneiden sich, addieren Sie sie also nicht.
- Die Lage erscheint, wenn die Funktion **Lage des Arbeitsbereichs** eingeschaltet ist.
- Ein Entwicklungsspace erzeugt mit DEV gekennzeichnete Dateien: Sie sind nicht die echten Bücher.

**Siehe auch:** [Workspace-Bericht](help:user.workspace.export.workspace-report)

### Einen eigenen Server betreiben

**Zielgruppe:** Betreiber:in · Inhaber

Sie möchten die Daten Ihrer Gemeinschaft auf einem Server, den Sie kontrollieren, oder Sie gehören einer Organisation an, die einen betreibt.

**Schritte**

1. Lesen Sie unter [So betreiben Sie Ihren eigenen](help:user.backend.how), wie ein Server eingerichtet wird.
2. Richten Sie die App auf jedem Gerät darauf aus: [Ihr eigener Server](help:user.backend.server).
3. Prüfen Sie [Ich](app:/me) → **Wo meine Spaces liegen**: Dort stehen die Server, die dieses Konto nutzt.

**Gut zu wissen**

- Die App zeigt für die Anmeldung auf einen Server; **Dieses Gerät nutzt** zeigt, auf welchen. Die weiteren Server, denen Sie angehören, erscheinen unter **Wo meine Spaces liegen**.
- Eine Einladung wird nur auf ihrem eigenen Server geprüft, treten Sie einem Space also bei, während die App auf den Server zeigt, der sie ausgestellt hat.
- Ein Betreiber kann Assistenten für die ganze Installation einschalten — siehe [Freigaben](help:user.advanced.assistants-approve).

**Siehe auch:** [Ihr eigener Server](help:user.backend.server)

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

### Assistenten: was sie sind

**Zielgruppe:** Alle

Ein KI-Assistent wie Claude oder ChatGPT kann in DesKilo Dinge für Sie nachsehen und buchen. Er handelt als Sie, nur in den Workspaces und für die Aktionen, die Sie freigeben.

![](assets/help/images/user-advanced-assistants-policy.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie die [Assistenten](app:/assistants). **Wo Sie hier stehen** listet, was für Sie noch fehlt: **Anmeldung mit Google**, **Identität für Assistenten**, **Freigabe der Datenbank**, **Angebot des Arbeitsbereichs**, **Ihre Rolle**, **Ihre Zustimmung**, **Server**.
2. Arbeiten Sie die Liste ab; jede Zeile sagt, wer den nächsten Schritt tut.

**Gut zu wissen**

- Mehrere Personen wirken mit: Sie, die Inhaberin oder ein Administrator des Workspace, eine Datenbankadministratorin und der Betreiber der Installation. Keine einzelne Person kann alles öffnen.
- Das Einschalten von Assistenten gibt für sich allein niemandem etwas.
- Unter **Verbundene Assistenten** sehen Sie, was verbunden ist, und können es **Trennen**. **Ihre Nutzung durch Assistenten heute** zählt **Anfragen**, **Abgelehnt**, **Ausgeführt** und **Wartet auf Validierung**.

**Siehe auch:** [Einen Assistenten verbinden](help:user.advanced.assistants-connect)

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

### Was Assistenten in einem Workspace dürfen

**Zielgruppe:** Inhaber · Administrator:in

Sie entscheiden, welche Dienste ein Workspace Assistenten anbietet.

**Schritte**

1. Öffnen Sie den [Assistentenzugriff](app:/settings/assistants).
2. Schalten Sie **Assistentendienste anbieten** ein.
3. Wählen Sie unter **Daten, auf die ein Assistent zugreifen darf** **Nur eigene Daten** oder **Ganzer Arbeitsbereich**.
4. Haken Sie die Vorgänge an, in Gruppen: **Eigene Buchungen und Konto**, **Finanzanfragen**, **Mitgliedschaftsanfragen**, **Freigaben**, **Kurse, Termine und Kunden**.
5. Tippen Sie auf **Speichern**.

**Gut zu wissen**

- Die Vorgänge lauten etwa „Freie Plätze ansehen“, „Einen Platz für Sie buchen“, „Sie einchecken“ oder „Ihre noch nicht begonnenen Buchungen stornieren“.
- Assistenten erhalten reduzierte Antworten. Mit den **Optionalen Angaben** erlauben Sie mehr; jede Person entscheidet dennoch selbst.
- Bereits verbundene Assistenten erhalten neue Dienste erst, wenn jede Person erneut freigibt.
- Schalten Sie zuerst die Funktion **MCP-Schnittstelle** unter [Funktionen](app:/features) ein. Sie ist standardmäßig aus.
- Das ist für Personen mit der Integrations-Berechtigung; Inhaber haben sie immer.

**Siehe auch:** [Ein Funktionsschalter](help:user.features.switch)

### Fehlerberichte

**Zielgruppe:** Betreiber:in

Sie betreiben die Installation und möchten sehen, was in den angemeldeten Apps schiefgegangen ist.

<!-- image: user-advanced-error-reports -->

**Schritte**

1. Öffnen Sie [Installation: Assistenten](app:/installation/assistants).
2. Tippen Sie auf **Fehlerberichte**. Die neuesten stehen oben.
3. Tippen Sie auf einen Bericht, um seinen von der App geschwärzten Stack zu lesen. **Ältere Berichte** liest die nächsten.

**Gut zu wissen**

- Ein Bericht nennt die Stelle in der App und die Art des Fehlers, seinen Code, die App-Version, die Plattform und die Zeit. Er enthält nie, was eine Person eingegeben hat, eine E-Mail-Adresse, einen Namen oder einen Schlüssel.
- Nur der Betreiber der Installation liest sie; die Unternehmen der Installation sehen sie nie.
- In den Einstellungen legen **Fehlerberichte pro Person und Stunde**, **Größter Fehlerbericht** und **Fehlerberichte aufbewahren für** fest, wie viele ankommen, wie groß und wie lange. Jede Person kann Berichte auf ihrem Gerät ausschalten.

**Siehe auch:** [Fehlerberichte senden](help:user.privacy.error-reports)

### Diagnose

**Zielgruppe:** Betreiber:in

Sie betreiben die Installation und möchten an einer Stelle sehen, was in den Apps schiefging und wo die Zeit jedes Formulars bleibt.

**Schritte**

1. Öffnen Sie **Orte**. Als Betreiber der Installation sehen Sie **Diagnose** neben **Betrieb gründen**.
2. **Fehler** listet die Fehlerberichte, die neuesten zuerst, wie unter Fehlerberichte.
3. **Leistung** listet die im gewählten Zeitraum (letzter Tag, letzte Woche oder letzte zwei Wochen) geöffneten Formulare, die langsamsten zuerst: wie oft jedes geöffnet wurde, wie lange es meist zum Anzeigen brauchte und wie lange die langsamen Öffnungen dauerten.
4. Tippen Sie auf ein Formular, um zu sehen, wo seine Zeit blieb: die geladenen Daten, die Serveraufrufe, Aufgaben wie ein PDF und die langsamen Bilder, jeweils mit Summe, langsamem Fall und längstem Wert, dann die längsten Wartezeiten des Formulars.

**Gut zu wissen**

- Zeiten kommen nur von Unternehmen, die **Formularzeiten** eingeschaltet haben, und nur von Personen, deren Datenschutz-Schalter Fehlerberichte erlaubt.
- Eine Zeit nennt das Formular nach seinem Adressmuster und das, worauf es wartete, nach seinem Namen, nie eine Kennung, eine Eingabe, eine E-Mail-Adresse oder einen Namen; die Installation bereinigt sie vor dem Speichern noch einmal.
- In den Einstellungen legen **Formularzeiten pro Person und Stunde**, **Kürzeste gespeicherte Formularzeit**, **Formularzeiten aufbewahren** und **Formularzeiten pro Sendung** fest, wie viele ankommen und wie lange.

**Siehe auch:** [Fehlerberichte](help:user.advanced.error-reports)

### Der Aufgabenrekorder und geführte Touren

**Zielgruppe:** Alle

Sie möchten jemandem zeigen, wie eine Aufgabe geht, oder es selbst gezeigt bekommen. Zeichnen Sie die Aufgabe einmal auf, machen Sie daraus eine Anleitung und folgen Sie ihr Schritt für Schritt in der echten App.

![](assets/help/images/user-advanced-wizard.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie den [Aufgaben-Assistenten](app:/task-wizard): im Menü auf einem breiten Bildschirm oder unter **Erweitert** in [Ich](app:/me).
2. **Anleitungen** enthält Ihre eigenen Anleitungen und die mitgelieferten, etwa **Einen Platz buchen**.
3. **Aufzeichnungen** listet die Aufgaben, die Sie aufgezeichnet haben, und **Eine Aufgabe aufzeichnen** startet eine neue.
4. **Werkzeuge** öffnet eine Aufgabendatei ohne Konto.

**Gut zu wissen**

- Alles bleibt auf Ihrem Gerät, bis Sie es exportieren.
- Der Aufgabenrekorder ist eine Funktion (**Aufgabenrekorder**). Ist sie aus, erscheint der Aufgaben-Assistent nicht in den Menüs.
- Zum Aufzeichnen oder zum Befolgen einer Anleitung müssen Sie angemeldet sein.

**Siehe auch:** [Eine Aufgabe aufzeichnen](help:user.advanced.recorder-record) · [Einer Anleitung folgen](help:user.advanced.guide-play)

### Eine Aufgabe aufzeichnen

**Zielgruppe:** Alle

Sie möchten festhalten, was Sie tun, damit daraus ein Dokument oder eine Anleitung werden kann.

![](assets/help/images/user-advanced-record.de.b8fa17aa9.jpg)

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

### Supportdetails

**Zielgruppe:** Alle

Sie wenden sich an den Support und möchten senden, was ihm hilft, ohne etwas Privates preiszugeben.

![](assets/help/images/user-advanced-support.de.b8fa17aa9.jpg)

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

### Wenn etwas nicht funktioniert

**Zielgruppe:** Alle

Etwas sieht falsch aus. Versuchen Sie dies, der Reihe nach.

**Schritte**

1. Suchen Sie eine Meldung auf dem Bildschirm; die meisten sagen, was zu tun ist. „Etwas ist schiefgelaufen. Bitte versuchen Sie es erneut.“ ist einen neuen Versuch wert.
2. Prüfen Sie, ob Sie auf der Seite sind, auf der Sie sich glauben: **Testbereich** oder **Arbeitsbereich öffnen** in [Ich](app:/me).
3. Prüfen Sie die [Funktionen](app:/features): Eine im Menü fehlende Funktion ist meist eine ausgeschaltete. Nur ein Inhaber kann das ändern.
4. Prüfen Sie den Server unter [Ihr eigener Server](help:user.backend.server): **Dieses Gerät nutzt** nennt ihn.
5. Bereiten Sie die [Supportdetails](help:user.advanced.support) vor und senden Sie sie.

**Gut zu wissen**

- Was Sie sehen, hängt von Ihrer Rolle ab: Ein fehlender Bildschirm kann eine Berechtigung sein. Fragen Sie Ihren Inhaber.
- Administratoren können unter **Erweitert** in den [Einstellungen](app:/settings) den **Entwicklermodus** einschalten. Er fügt einen Bildschirm [Entwickler](app:/developer) hinzu, auf dem **Protokoll exportieren** und **Protokoll leeren** dem Support helfen. Er gilt für jedes Mitglied des Workspace.
- Einen Fehler können Sie auch im Bereich „Über“ der App melden: **Fehler melden / Funktion vorschlagen**.
- Eine Anleitung, die bei **Auf das Ergebnis wird gewartet …** hängt, bedeutet, dass keine Antwort kam: Prüfen Sie das Ergebnis, bevor Sie es erneut versuchen.

**Siehe auch:** [Supportdetails](help:user.advanced.support)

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
| **Umgebung** | Die Entwicklungsseite (Test) oder die Produktionsseite (echt) eines Space. |
| Zwilling | Die andere Seite eines Paars. |
| **Ausrollung** | Konfiguration von einer Seite eines Paars auf die andere übertragen. |
| **Assistent** | Ein KI-Werkzeug, das mit Ihrem Konto verbunden ist und nur so handelt, wie Sie es erlauben. |
| **Betreiber** | Die Person, die die Installation betreibt, mit der die App spricht. |

**Gut zu wissen**

- Inhaber können unter **Wortwahl** die Wörter ändern, die ein Space verwendet; die App zeigt dann die des Space.

**Siehe auch:** [Wortwahl](help:user.workspace.settings.wording)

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

# Einrichtungsanleitung

**DesKilo — bauen Sie Ihren Space, Schritt für Schritt.** Für alle, die ein Unternehmen mit buchbaren Plätzen (einen Coworking-Space, einen Vereinsraum, ein gemeinsames Büro) oder ohne Plätze (eine Praxis, ein Studio, einen Salon, eine freiberufliche Tätigkeit, ein anderes Dienstleistungsunternehmen) aufbauen wollen und wissen möchten, was möglich ist, was nötig ist und in welcher Reihenfolge.

## So nutzen Sie diese Anleitung

**Zielgruppe:** Inhaber · Mitinhaber · Administrator:in · Betreiber:in

Diese Anleitung erklärt das *Warum*, die *Reihenfolge* und die *Folgen* beim Einrichten eines Spaces. Die einzelnen Klicks stehen im [Benutzerhandbuch](help:user.guide.how-to-read); jeder Abschnitt hier verweist auf die genaue Stelle. Das durchgehende Beispiel ist der Demo-Space *Atelier du Marché* in Pézenas: ein Verein mit einem Raum, einigen Tischen und einer monatlichen Mitgliedschaft. Die Personen und Zahlen sind erfunden.

*Drei Stufen, in dieser Reihenfolge*

| Stufe | Was Sie tun | Wie lange |
|---|---|---|
| *Öffnen* | Einen Ort, Öffnungszeiten, die Personen, die bestätigen, und eine Einladung. Am Ende können Mitglieder buchen. | etwa 20 Minuten |
| *Betreiben* | Rollen, Tarife, Zahlungen, Benachrichtigungen. Am Ende kann der Space im Alltag laufen. | ein Nachmittag, auf mehrere Tage verteilt |
| *Wachsen* | Rechnungen und Steuern, Berichte, ein Kiosk an der Tür, Auswertungen, Assistenten. Nur, wenn Sie sie brauchen. | wenn es so weit ist |

Nur die Stufe *Öffnen* ist zum Start nötig. Sie können nach jeder Stufe aufhören: Nichts drängt Sie weiter.

*Finden Sie Ihren Weg*

| Sie möchten … | Hier beginnen |
|---|---|
| Wissen, welche Schritte Ihre Art von Unternehmen hat, mit oder ohne Plätze | [Was für ein Unternehmen ist es?](help:setup.kind.overview) |
| Wissen, was DesKilo kann und was Sie vorbereiten sollten | [Bevor Sie beginnen](help:setup.before.overview) |
| Einen Ort, den Mitglieder noch heute buchen können | [Den Ort aufbauen](help:setup.place.overview) |
| Festlegen, wer was darf und wer bestätigt | [Die Rollenmatrix](help:user.roles.matrix) |
| Für die Mitgliedschaft Geld verlangen | [Geld](help:setup.money.overview) |
| Den Mitgliedern mitteilen, was passiert | [Benachrichtigungen](help:setup.notify.overview) |
| Rechnungen ausstellen und die Umsatzsteuer melden | [Rechnungen](help:setup.money.invoicing) · [Umsatzsteuer](help:setup.money.vat) |
| Ein Wand-Tablet, Berichte oder Auswertungen | [Kiosk](help:user.kiosk.mode) · [Der Berichtseditor](help:user.money.reports.editor) · [Geschäftsauswertungen](help:user.invoicing.bi) |
| Einen Assistenten für sich handeln lassen | [Assistenten](help:user.advanced.assistants) |

*Zwei Begleiter*

- **Die Einrichtungsführung der App** lässt Sie Ihr Unternehmen direkt in DesKilo einrichten. Folgen Sie den empfohlenen Aufgaben und prüfen Sie die Bereitschaft anhand der gespeicherten Einstellungen. Siehe [Ein Unternehmen mit der Einrichtungsführung der App einrichten](help:user.start.questionnaire).

- **Der Demobereich** lässt Sie zuerst üben, ohne dass etwas Echtes auf dem Spiel steht. Siehe [Der Demobereich](help:user.advanced.demo).

**Gut zu wissen**

- Jeder Abschnitt nennt in der zweiten Zeile seine Zielgruppe, damit Sie überspringen können, was Sie nicht betrifft.
- Ein Block, der mit **Achtung** beginnt, markiert eine Entscheidung, die sich nur schwer rückgängig machen lässt, und sagt, ab wann.
- Diese Anleitung bescheinigt nichts Rechtliches oder Steuerliches: Sie sagt, was die App tut und was Sie mit einer Steuerberatung klären sollten.

## Mit der Art des Unternehmens beginnen

Die erste Frage der Einrichtung betrifft weder Etagen noch Tarife: Sie lautet **Was für ein Unternehmen ist es?** Die Antwort entscheidet, welche Schritte Ihnen begegnen. Ein Coworking-Space, ein Vereinsraum oder ein gemeinsames Büro hat Plätze zum Buchen und durchläuft alle Schritte. Eine Praxis, ein Studio, ein Salon, eine freiberufliche Tätigkeit oder ein anderes Dienstleistungsunternehmen hat keine Plätze und begegnet den Schritten dazu nicht. Dieses Kapitel zeigt die Frage, was ein Unternehmen ohne Plätze nicht bekommt, und ein Beispiel vom Schritt zur Art bis zur ersten Rechnung.

In diesem Kapitel:
- [Was für ein Unternehmen ist es?](help:setup.kind.choose)
- [Was ein Unternehmen ohne Plätze nicht bekommt](help:setup.kind.without-places)
- [Ein durchgespieltes Beispiel: eine Praxis ohne Plätze](help:setup.kind.example)

### Was für ein Unternehmen ist es?

**Zielgruppe:** Inhaber · Mitinhaber

Sie möchten, dass die App zu Ihrem Unternehmen passt, bevor Sie etwas einrichten. Der erste Schritt des Leitfadens in der App, **Name, Land und Zeitzone**, beginnt mit dieser Frage.

<!-- image: setup-kind-choose -->

*Die Arten*

| Art | Was es ist |
|---|---|
| **Coworking-Space** | Mitglieder buchen Plätze, Tische und Räume auf einem Raumplan. |
| **Studio** | Kurse und Unterricht: Yoga, Tanz, Musik, Kunst. |
| **Praxis** | Termine: Massage, Therapie, Coaching, Beratung. |
| **Salon** | Kosmetik, Friseur, Nägel, Tattoo. |
| **Freiberufler:in** | Eine Person, die ihre eigenen Leistungen verkauft und abrechnet: Kunden, Angebote und Rechnungen, ohne Räume. |
| **Laden** | Ware, die eingekauft, gelagert und verkauft wird: ein Feinkostladen, eine Bäckerei, eine Metzgerei, ein Blumenladen oder ein Späti. |
| **Dienstleistungsunternehmen** | Jedes andere Unternehmen, das seine Leistungen verkauft. |
| **Verein** | Ein Klub, ein Verein oder eine Genossenschaft mit Mitgliedern, die einen Beitrag zahlen, und einem Vorstand, der entscheidet. |

**Schritte**

1. Öffnen Sie [Workspace](app:/workspace-settings?section=business) oder gehen Sie den ersten Schritt des Einrichtungsleitfadens.
2. Tippen Sie auf **Was für ein Unternehmen ist es?** und wählen Sie eine Art. Ist das Unternehmen mehreres, kreuzen Sie unter **Es ist auch … (optional)** weitere Arten an.
3. Lesen Sie die beiden Listen **Kommt dazu** und **Fällt weg**. Jede Zeile ist angekreuzt: Nehmen Sie das Kreuz weg, wo Sie etwas nicht möchten. Was eine Zeile braucht oder was mit ihr wegfällt, steht darunter. Ein **Laden** wählt hier auch seine Art. Tippen Sie dann auf **Das nehmen**.

**Gut zu wissen**

- Bis **Das nehmen** ändert sich nichts; dann werden die Art, die Art des Ladens und die Funktionen zusammen gespeichert. Eine später gewählte Art schlägt neu vor und schaltet nie etwas stillschweigend um.
- **Coworking-Space** schlägt seine Plätze vor und was der erste Tag braucht. Was ein Unternehmen schon hat, wird nicht noch einmal vorgeschlagen.
- Die meisten Funktionen sind in der **Beta**. Die App sagt es einmal über der Liste und fragt nicht weiter; nur eine Funktion in **Alpha** hat ein eigenes Kästchen, das Sie selbst ankreuzen.
- Was es in Ihrem Land noch nicht gibt, steht da, bevor Sie zustimmen: eine fehlende Kasse oder Rechnungen, die auf den nationalen Kanal warten. Was Sie behalten, steht unter **Bleibt an**.
- Jede Art erhält, was ihr erster Tag braucht: Leistungen mit Kategorien und Preisen, **Rechnungskunden**, Monatsrechnungen und **Einzelrechnungen**, **Gutschriften zu Rechnungen**, **USt-Verwaltung**, **Einkäufe** und **Vorräte aus Ausgaben**. **Studio**, **Praxis**, **Salon** und **Dienstleistungsunternehmen** erhalten außerdem Online-Zahlung, Nachrichten und eine öffentliche Seite.
- **Studio**, **Praxis** und **Salon** schlagen außerdem **Kurse und Termine**, **Sitzungskarten**, **Termine** und **Hinweise zu Einheiten** vor; ein Studio dazu **Kurse auf Anfrage** und **Raumreservierungen**. Ein Studio bietet seine Leistungen zuerst als Kurse an, eine Praxis oder ein Salon als Termine ([Als Sitzung angeboten](help:user.money.services.session)).
- Mit **Kurse und Termine** buchen die Mitglieder die Kurse des Stundenplans ([Kurse](help:user.sessions.booking)), ganze Kursreihen, jede mit ihrem Titel, der Anzahl ihrer Termine und ihrem Preis ([Eine Kursreihe im Stundenplan](help:user.sessions.timetable.course)), und mit **Termine** eine freie Zeit ([Termine](help:user.sessions.appointments)); Sie können auch für einen Kunden buchen ([Für einen Kunden buchen](help:user.sessions.book-for-client)). Mit **Sitzungskarten** verkaufen Sie Mehrfachkarten, Probestunden und Einzeltermine mit ihrer Rechnung ([Karten und Mitgliedschaften](help:user.sessions.products)).
- **Freiberufler:in** und **Dienstleistungsunternehmen** schlagen außerdem **Kundenangebote** und **Leistungsverfolgung** vor. **Laden** schlägt das Lager, die Bestellungen und die Kasse vor. Die Kasse (**Kassenbelege**, **Kassensitzungen und Tagesabschluss**) wird jedem Laden vorgeschlagen und in Frankreich, Deutschland und Spanien eingeschaltet, den Ländern, für die die App eine Kasse hat.
- Ein **Verein** schlägt außerdem Nachrichten, das **Mitgliederverzeichnis**, die **Mitgliedsseite**, die **Dokumentbibliothek** und den **Ereignis-Tab** vor, aber keinen Zahlungsanbieter, keine öffentliche Seite und keine Angebote.

**Siehe auch:** [Was für ein Unternehmen ist es? (Benutzerhandbuch)](help:user.workspace.settings.business-kind) · [Ganze Prozesse ein- oder ausschalten](help:user.features.processes)

### Was ein Unternehmen ohne Plätze nicht bekommt

**Zielgruppe:** Inhaber · Mitinhaber

Sie führen eine Praxis, ein Studio, einen Salon, eine freiberufliche Tätigkeit oder ein anderes Dienstleistungsunternehmen und möchten wissen, welche Schritte nicht für Sie sind. Eine Art ohne Plätze schaltet alles rund um Plätze aus: Sitzplätze, Raumplan, Kiosk, Räume.

*Schritte, die einem Unternehmen ohne Plätze nicht angeboten werden*

| Schritt | Warum er fehlt |
|---|---|
| **Plätze auf dem Plan** | Es gibt keine Räume, Tische oder Sitzplätze zu zeichnen. |
| **Preise und Tarife** | Sie bepreisen die Anwesenheit an einem Ort, brauchen also die Plätze ebenso wie die Abrechnung. |
| **Buchungsgrenzen** | Sie begrenzen, wie weit im Voraus, wie lange und wie viele Plätze gleichzeitig Mitglieder buchen. |
| **Kiosk und Ausweise** | Ein Tablet am Eingang und Mitgliedsausweise gehören zu einem Ort. |
| **Eine erste Buchung** | Es gibt keinen Platz zu buchen. |
| **Ein mit dem Coworking geteilter Kursraum** | Er macht einen Kursraum zu einem der Plätze und braucht sie daher. |
| **Vermietete Räume** | Vermietet wird ein Büro oder eine Etage des Grundrisses. |

*Schritte, die nicht um Plätze gehen, bleiben, zum Beispiel*

- **Name, Land und Zeitzone**, **Öffnungszeiten** und **Was Mitglieder dürfen**.
- **Mitglieder einladen**, **Leistungen**, **Wie Mitglieder zahlen** und **Online-Zahlung**.
- Die Schritte der Rechnungsstellung: **Rechtliche Angaben**, **Umsatzsteuer**, **Rechnungsnummern**, **Rechnungsbild**, **E-Rechnung**, **Buchhaltung** und **Zahlungserinnerungen**.

**Gut zu wissen**

- Die Schritte kommen zurück, wenn das Unternehmen von einer Art ist, die Plätze hat, oder wenn Plätze wieder eingeschaltet werden. Nichts wird gelöscht: Raumplan und Buchungen sind mit ihnen wieder da.
- Der Rest dieser Anleitung ist um *Atelier du Marché* herum geschrieben, das Plätze hat. Wo ein Abschnitt vom Raumplan, von Sitzplätzen, vom Kiosk oder von Buchungsregeln handelt, überspringt ihn ein Unternehmen ohne Plätze.

**Siehe auch:** [Ihren Space prüfen](help:setup.place.check) · [Ganze Prozesse ein- oder ausschalten](help:user.features.processes)

### Ein durchgespieltes Beispiel: eine Praxis ohne Plätze

**Zielgruppe:** Inhaber · Mitinhaber

Sie möchten eine ganze Einrichtung für ein Unternehmen ohne Plätze sehen, von der Art bis zur ersten Rechnung. Das Beispiel ist die Praxis des Demo-Workspace, *Lindner Beratung*, eine Beratungspraxis in Berlin. Ihre Personen und Zahlen sind erfunden; öffnen Sie sie im [Demo-Workspace](help:user.advanced.demo), um mitzugehen.

**Schritte**

1. **Was für ein Unternehmen ist es?** Wählen Sie **Praxis**. Der Vorschlag schaltet Plätze aus und lässt Rechnungsstellung, Online-Zahlung, Nachrichten und die öffentliche Seite eingeschaltet. Tippen Sie auf **Das nehmen**.
2. **Name, Land und Zeitzone.** Nennen Sie sie *Lindner Beratung*, Land Deutschland, Währung EUR, Zeitzone Europe/Berlin (siehe [Land, Währung, Zeitzone und Sprache](help:setup.place.where)).
3. **Öffnungszeiten** und **Was Mitglieder dürfen.** Die Kunden der Praxis sind ihre Mitglieder: Legen Sie die Öffnungstage fest und was ein Kunde von seinem eigenen Konto sieht. Einen Schritt **Plätze auf dem Plan** gibt es nicht.
4. **Leistungen.** Listen Sie auf, was die Praxis verkauft, jeweils mit Name, Preis und Steuersatz (siehe [Eine Leistung](help:user.money.services.overview)). Einen Schritt **Preise und Tarife** gibt es nicht: Eine Leistung hat ihren eigenen Preis.
5. **Rechtliche Angaben.** Wählen Sie das Steuerregime **Umsatzsteuerpflichtig (berechnet USt.)**, tragen Sie die Registernummer und die Adresse Kastanienallee 12, 10435 Berlin ein (siehe [Ihre rechtliche Identität, und was Sie Ihren Steuerberater fragen](help:setup.money.identity)).
6. **Umsatzsteuer** und **Rechnungsnummern.** Die Praxis erhebt die deutsche Umsatzsteuer von 19 % und behält die Rechnungsnummern, die die App vorschlägt (siehe [Umsatzsteuer im Überblick](help:setup.money.vat)).
7. **Die erste Rechnung.** Öffnen Sie [Rechnungsstellung](app:/invoices), tippen Sie auf **Neu**, wählen Sie den Kunden und den Monat und tippen Sie dann auf **Rechnung ausstellen** (siehe [Eine Rechnung ausstellen](help:user.invoicing.new-invoice)).

**Gut zu wissen**

- Die Demo-Praxis zeigt das Ergebnis: drei Jahre monatlicher Rechnungen für ihre eigenen Leistungen, in Euro mit deutscher Umsatzsteuer, und einen leeren Raumplan.
- Rechnungen in DesKilo auszustellen funktioniert für die Mitgliedstaaten der Europäischen Union, das Vereinigte Königreich, die Schweiz und Kanada, und die Praxis liegt in Deutschland.
- Kein Schritt dieser Liste wartet auf einen Platz: Die Praxis kann am ersten Tag Rechnungen stellen.

**Siehe auch:** [Geld und Steuern](help:setup.money.overview) · [Rechnungen von Hand oder automatisch](help:setup.money.invoicing)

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

### Was DesKilo kann

**Zielgruppe:** Inhaber · Mitinhaber

Sie möchten das Ganze überblicken, bevor Sie etwas auswählen. DesKilo gliedert seine Funktionen in neun Prozesse; der Bildschirm **Funktionen** zeigt zu jedem Prozess eine Karte mit seinem Zustand.

![](assets/help/images/setup-before-processes.de.b8fa17aa9.jpg)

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
- Braucht eine Funktion eine andere, schaltet sie diese mit ein, und der Bildschirm nennt, was dazugekommen ist. Siehe [Ein Funktionsschalter](help:user.features.switch).
- Funktionen mit dem Vermerk Alpha fragen beim Einschalten nach Ihrer Zustimmung. Funktionen in der Beta tragen ein kleines Zeichen und fragen nicht.

**Siehe auch:** [Funktionen ein- und ausschalten](help:user.features.processes)

### Was nötig ist und was optional

**Zielgruppe:** Inhaber · Mitinhaber · Administrator:in

Der Einrichtungsleitfaden bleibt nach der Einrichtung im Menü des Arbeitsbereichs erreichbar. Die Übersicht nennt den Arbeitsbereich, das gewählte Ziel und die verbleibenden Pflichtaufgaben. Öffnen Sie die Ergebnisdetails, um die einzelnen Meilensteine zu sehen. Die empfohlene Aktion führt zu einer Aufgabe, die Sie jetzt erledigen können; Aufgaben, die auf einen anderen Schritt oder den Betreiber warten, sind entsprechend gekennzeichnet. Eine nicht verfügbare Prüfung bedeutet nicht, dass die Aufgabe erledigt ist. Der Fortschritt beruht auf gespeicherten Einstellungen: Das Öffnen einer Aufgabe schließt sie nicht ab. Jede Aufgabe zeigt weiterhin Arbeitsbereich, Ziel und Status sowie das nächste Ziel.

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

### Ein Test-Space oder ein echter

**Zielgruppe:** Inhaber · Mitinhaber · Betreiber:in

Sie möchten Dinge ohne Folgen ausprobieren und danach den echten Space betreiben. Ein Space kann ein Test sein, ein echter oder ein verknüpftes Paar mit demselben Namen.

![](assets/help/images/setup-before-environment.de.b8fa17aa9.jpg)

| Option | Wählen Sie sie, wenn … | Was passiert |
|---|---|---|
| **Ein Test-Arbeitsbereich** | Sie lernen. | Jeder Bildschirm und jedes Dokument sagt, dass es ein Test ist: Dokumente tragen ein Wasserzeichen. Keine echte Abrechnung. |
| **Ein echter Arbeitsbereich** | Sie Ihre Einstellungen kennen. | Die Rechnungen, die er ausstellt, sind geschuldet. |
| **Ein verknüpftes Test- und Echt-Paar** | Sie Änderungen proben wollen, bevor die echten Mitglieder sie sehen. | Zwei Spaces, beide Ihre. Nur ein Deployment überträgt Konfiguration vom einen zum anderen; Mitglieder, Buchungen, Rechnungen und Zahlungen wandern nie mit. |

**Gut zu wissen**

- Die Auswahl steht zu Beginn auf der Testoption.
- Die Umgebung ist eine Erklärung des Inhabers; jede Person mit der Berechtigung zur Konfiguration (der Inhaber immer) kann sie später ändern, und bereits ausgestellte Rechnungen behalten das Wasserzeichen, das sie trugen. Beginnen Sie daher mit einem Test-Space, wenn Sie unsicher sind.
- Um ohne eigenen Space zu üben, nutzen Sie den Demobereich.

**Siehe auch:** [Ein Space hat zwei Seiten](help:user.advanced.environments) · [Einen Workspace erstellen](help:user.start.create) · [Ein Test-Space](help:user.advanced.test-space)

### Mit einer Vorlage oder bei null beginnen

**Zielgruppe:** Inhaber

Sie möchten einen Vorsprung, ohne an fremde Entscheidungen gebunden zu sein. Beim Erstellen eines Spaces bietet **Beginnen mit** die Auswahl **Leerer Raum** oder eine fertige Vorlage an und ist auf *A tiny space* voreingestellt; wählen Sie *Leerer Raum*, wenn Sie eine leere Fläche möchten.

![](assets/help/images/setup-before-template.de.b8fa17aa9.jpg)

*Die zwei eingebauten Vorlagen*

| Vorlage | Was sie einrichtet |
|---|---|
| A tiny space | Zwei Etagen, vier Tische, acht Plätze, sonst nichts: genug, um vom ersten Moment an zu buchen, zu scannen und zu stöbern. |
| Association de coworking (France) | Halbe Tage 7:00–13:00 und 13:00–19:00 Uhr, Montag bis Freitag, Feiertage, Mitgliedschaften zu 50 % und 100 %, zwei Vorauszahlungsblöcke mit halben Tagen (10 und 20), Vorstandsrollen (Schatzmeister, Schriftführer, Raumwart), ein Kalender für Bestätigungen und zwei buchungsbereite Etagen. Sie stellt außerdem die Sprache des Arbeitsbereichs auf Französisch und die Umsatzsteuerregelung auf *nicht umsatzsteuerpflichtig*; nur drei Wörter werden umbenannt (Place, Étage, Réservations). Der Name der Vorlage ist in jeder App-Sprache französisch. |

**Gut zu wissen**

- Eine Vorlage bringt nie Ihre rechtliche Identität, Bankdaten, Standorte, Einladungen oder Dokumentenlinks mit: Die gehören Ihnen, und die Bereitschaftsliste nennt sie (die rechtliche Identität, bei eingeschalteten **Rechnungen**, als eigenen Bereich).
- In einem aus einer Vorlage erstellten Space können Rechnungen eingeschaltet sein, ohne dass Sie etwas ausstellen können, solange die Identität fehlt.
- Wenden Sie eine Vorlage auf einen Space an, der schon Tarife hat, ersetzt sie dessen Gebührenstufen: Nutzen Sie sie für einen neuen Space.

**Siehe auch:** [Einen Workspace erstellen](help:user.start.create)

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

**Siehe auch:** [Festlegen, wer was darf](help:user.roles.matrix) · [Berechtigungen für Deployments](help:user.advanced.deploy-permissions)

## Den Ort aufbauen

Dieses Kapitel baut die erste Stufe, *Öffnen*: wo der Space liegt, wie er aussieht, wann er geöffnet ist und welche Regeln für Buchungen gelten. In etwa zwanzig Minuten kann der Space gebucht werden. Das Beispiel ist das *Atelier du Marché*, ein Verein in Pézenas mit zwei Etagen und einem Raum.

In diesem Kapitel:
- [Land, Währung, Zeitzone und Sprache](help:setup.place.where)
- [Der Grundriss](help:setup.place.plan)
- [Öffnungszeiten und Buchungsregeln](help:setup.place.times)
- [Schließtage und Feiertage](help:setup.place.closure)
- [Ihren Space prüfen](help:setup.place.check)

### Land, Währung, Zeitzone und Sprache

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten, dass der Space weiß, wo er zu Hause ist. Diese vier Angaben bestimmen mehr, als man denkt.

![](assets/help/images/setup-place-country.de.b800f8256.jpg)

*Was jede Angabe bestimmt*

| Angabe | Was sie festlegt |
|---|---|
| **Land** | Die vorgeschlagene Währung und Zeitzone sowie die Feiertage, die als Schließtage angeboten werden (siehe unten). |
| **Währung** | Wie jeder Betrag angezeigt und gezählt wird. |
| **Zeitzone** | Was ein Arbeitstag, eine Halbtagsgrenze und ein Schließtag bedeuten; ein Mitglied im Ausland sieht den Tag des Spaces. |
| **Sprache des Arbeitsbereichs** | Die Sprache, in der Einladungen und geteilte Nachrichtenverweise standardmäßig geschrieben werden. |

**Schritte**

1. Öffnen Sie [Workspace](app:/workspace-settings?section=general) und gehen Sie zu **Allgemeine Angaben**.
2. Wählen Sie das **Land**; **Währung** und **Zeitzone** folgen, und Sie können sie korrigieren. Für das Atelier du Marché: Frankreich, EUR, Europe/Paris.
3. Wählen Sie die **Sprache des Arbeitsbereichs** und tippen Sie auf **Speichern**.

> **Achtung** Wählen Sie Land und Währung am ersten Tag richtig. Beträge werden als einfache Zahlen gespeichert; sobald der Space ein Dokument ausgestellt oder Geld erfasst hat, lehnt der Server deshalb jede Änderung von beiden ab: „Währung und Land stehen fest, sobald dieser Space ein Dokument ausgestellt oder Geld erfasst hat. Es wurde nichts gespeichert.“

**Gut zu wissen**

- Die App listet viele Länder, doch Rechnungen innerhalb von DesKilo auszustellen funktioniert für die Mitgliedstaaten der Europäischen Union, das Vereinigte Königreich, die Schweiz und Kanada. In Spanien, Italien, Polen und Rumänien muss zuerst die nationale Rechnungsplattform für Ihren Betrieb geöffnet sein. Anderswo führen Sie die Kontoauszüge hier weiter und stellen Rechnungen außerhalb der App aus.
- Was jedes Land in diesem Build kann, Vorgang für Vorgang (Umsatzsteuermeldung, E-Rechnungen, die Kasse), steht in der [Länderabdeckung](https://github.com/fdittgen-png/deskilo/blob/master/docs/domain/COUNTRY_COVERAGE.md). Ein Standort in einem anderen Land mit der Währung des Arbeitsbereichs bleibt ein Standort dieses Arbeitsbereichs; eine andere Währung macht ihn zu einem Haus, einem eigenen Unternehmen mit den Regeln seines Landes: nutzen Sie **Ein Haus im Ausland hinzufügen** (siehe [Organisation](help:user.workspace.settings.organisation)).
- Die Sprache des Arbeitsbereichs ist nicht Ihre eigene App-Sprache; die steht in Ihren persönlichen Einstellungen.

**Siehe auch:** [Land](help:user.workspace.settings.country) · [Währung und Zeitzone](help:user.workspace.settings.currency-timezone) · [Sprache des Arbeitsbereichs](help:user.workspace.settings.language)

### Der Grundriss

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten, dass der Plan auf dem Bildschirm dem echten Ort gleicht. Er besteht aus vier Ebenen: Etagen, dann Büros (Räume), dann Tische, dann Plätze. Ein Mitglied bucht einen Platz; einen Platz zählt die Bereitschaftsliste.

![](assets/help/images/setup-place-rooms.de.b8fa17aa9.jpg)

**Schritte**

1. Skizzieren Sie auf Papier: Etagen, Räume, Tische, Plätze.
2. Öffnen Sie den [Workspace-Editor](app:/editor) und fügen Sie die Etagen mit **Etage hinzufügen** hinzu.
3. Öffnen Sie eine Etage und zeichnen Sie jeden Raum mit **Büro**, darin dann **Tisch** und **Platz**.
4. Darf ein Team einen Raum oder eine Etage für einen Tag nehmen, schalten Sie in dessen Eigenschaften die Buchung des ganzen Raums ein.

**Gut zu wissen**

- Beginnen Sie klein: eine erste Etage, ein Raum, ein paar Plätze. Alles lässt sich später ergänzen.
- Eine ganze Etage, ein Büro oder ein Tisch ist nur buchbar, wenn **Tisch-, Büro- & Etagen-Reservierungen** eingeschaltet ist und das Mitglied die Berechtigung hat.
- Die eingebaute Vorlage A tiny space gibt Ihnen zwei Etagen, vier Tische und acht Plätze zum Anpassen.
- Eine Etage zu löschen entfernt alles darauf, und ein Plan-Import wird abgelehnt, sobald Buchungen existieren.

**Siehe auch:** [Etagen hinzufügen, umbenennen und löschen](help:user.space.editor.levels) · [Räume, Tische und Plätze zeichnen](help:user.space.editor.rooms) · [Mitglieder eine ganze Etage buchen lassen](help:user.space.editor.level-booking)

### Öffnungszeiten und Buchungsregeln

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten, dass Buchungen dem Rhythmus Ihres Ortes folgen. Ein Bildschirm, **Verfügbarkeit**, enthält die Tage, die Form einer Buchung, die Arbeitszeiten und die Regeln. Der Server wendet sie überall an: auf dem Plan, im Buchungsblatt, bei gescannten Codes und am Kiosk.

![](assets/help/images/setup-place-availability--times.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Verfügbarkeit](app:/availability).
2. Wählen Sie unter **Geöffnete Wochentage** die Tage (mindestens einen) und die **Buchungsgranularität**.
3. Legen Sie die **Arbeitszeiten** fest: **Tagesbeginn**, **Halbtagsgrenze**, **Tagesende**.
4. Entscheiden Sie unter **Buchungsregeln** über **Vergangene Buchungen erlauben**, **Außerhalb der Öffnungszeiten** und die **Buchungsgrenzen**.

![](assets/help/images/setup-place-availability--rules.de.b8fa17aa9.jpg)

*Empfohlene Ausgangspunkte (Vorschläge, keine Vorschriften; die Voreinstellung für **Außerhalb der Öffnungszeiten** ist **Berechnet**, und die Vereinsvorlage ändert daran nichts)*

| Szenario | Granularität | Zeiten | Außerhalb der Zeiten | Vergangene Buchungen | Grenzen |
|---|---|---|---|---|---|
| Ein paar gemeinsame Tische | **Freier Zeitraum** oder **1-Stunden-Slots** | Tag 8:00–17:00 Uhr | **Frei** | Aus | Eine Buchung gleichzeitig; Vorlauf 30 Tage |
| Ein Vereinsraum (Atelier du Marché) | **Halbe Tage (Vormittag & Nachmittag)** | 7:00, Grenze 13:00, Ende 19:00 Uhr | **Aus** | Aus | Eine Buchung gleichzeitig; Vorlauf 90 Tage |
| Ein Coworking mit halben Tagen | **Halbe Tage (Vormittag & Nachmittag)** | 8:00, Grenze 12:00, Ende 18:00 Uhr | **Berechnet** | Aus | Ein oder zwei gleichzeitig; Vorlauf 90 Tage |

**Gut zu wissen**

- Außerhalb der Öffnungszeiten verweigert **Aus** alles, **Nur spontan** erlaubt Buchungen ohne Voranmeldung, **Frei** erlaubt sie ohne Zählung, **Berechnet** zählt wie gewöhnliche Nutzung, außer an einem Tag, an dem das Mitglied schon eine reguläre Buchung hat.
- Der Tag muss der Reihe nach laufen: Beginn, dann Grenze, dann Ende; die Mindestdauer darf die Höchstdauer nicht überschreiten.
- Eine Buchung endet an dem Tag, an dem sie beginnt. Vergangene Buchungen sind standardmäßig aus; ein früheres Zeitfenster am selben Tag zu buchen ist immer erlaubt.
- Halbtags- und Ganztagsfenster steuern auch das Einchecken und die Abrechnung; legen Sie also die Zeiten fest, bevor Sie Preise setzen.

**Siehe auch:** [Geöffnete Wochentage](help:user.workspace.availability.open-weekdays) · [Granularität](help:user.workspace.availability.granularity) · [Arbeitszeiten](help:user.workspace.availability.working-hours) · [Außerhalb der Öffnungszeiten](help:user.workspace.availability.outside-hours) · [Buchungsgrenzen](help:user.workspace.availability.limits)

### Schließtage und Feiertage

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten, dass der Space an Feiertagen geschlossen ist, ohne dass jemand sie versehentlich bucht.

![](assets/help/images/setup-place-availability--closure.de.b8fa17aa9.jpg)

**Schritte**

1. Gehen Sie in [Verfügbarkeit](app:/availability) zu **Schließtage**.
2. Tippen Sie auf **Feiertage hinzufügen** (sehen Sie die Schaltfläche nicht, schalten Sie zuerst die Funktion *Feiertage* ein; sie ist standardmäßig aus), um ein ganzes Jahr auf einmal anzulegen, oder auf **Schließtag hinzufügen** für ein einzelnes Datum wie einen Inventurtag.
3. Prüfen Sie die Liste und entfernen Sie jeden Tag, an dem Sie tatsächlich arbeiten.

**Gut zu wissen**

- Eingebaute Feiertagslisten gibt es für Frankreich und Deutschland. Für andere Länder schalten Sie *Feiertage* und *Feiertage importieren* ein (offene Daten, braucht eine Verbindung). Nichts wird angelegt, bevor Sie bestätigen.
- Eine Buchung an einem Schließtag wird abgelehnt, und der Plan zeigt den Tag mit seinem Grund als geschlossen.
- Bereits abgerechnete Monate werden übersprungen; legen Sie Schließtage also vor Monatsabschluss an.

**Siehe auch:** [Schließtage](help:user.workspace.availability.closure-days) · [Feiertage](help:user.workspace.availability.public-holidays)

### Ihren Space prüfen

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten den Beweis, dass der Space bereit ist, bevor Sie jemanden einladen. Zwei Karten zeigen es.

![](assets/help/images/setup-place-get-started--card.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Workspace](app:/workspace-settings?section=business): Die Karte **Einrichtung dieses Workspace** listet jeden Bereich mit seinem Zustand und dem nächsten Schritt auf.
2. Öffnen Sie [Reservieren](app:/reserve). Inhaber und Administratoren mit der Berechtigung zur Konfiguration sehen die Karte *Erste Schritte in* Ihrem Space. Fehlt etwas, steht dort *Bevor hier jemand buchen kann*, mit **Einrichtung abschließen**.
3. Buchen Sie zum Test selbst einen Platz und stornieren Sie ihn wieder.

**Gut zu wissen**

- Bereit heißt bereit für eine erste Buchung: Öffnungstage, Zeitzone, Währung, mindestens ein Platz, Mitglieder, die buchen dürfen, und genug Bestätigende.
- Alles Optionale, etwa Tarife oder Zahlungen, können Sie mit **Später** zurückstellen; es verhindert das Öffnen nicht.
- Beide Karten hängen von der Funktion *Karte „Erste Schritte“* ab.
- **Jetzt nicht** blendet die Karte auf diesem Gerät aus; das Ansichtsmenü auf dem Plan holt sie mit **Erste Schritte** zurück.

**Ergebnis** Ein Space, den Mitglieder buchen können. Als Nächstes: die ersten Personen einladen, dann die Rollen und Tarife der zweiten Stufe.

**Siehe auch:** [Die Karte „Erste Schritte“ und die Tipps](help:user.start.get-started) · [Mit der Workspace-ID einladen](help:user.workspace.code) · [Rollen](help:user.roles.matrix)

## Wählen, was Ihr Space anbietet

Ein Space ist kein einzelnes Produkt mit hundert Einstellungen. Er besteht aus einer Handvoll Dinge, die Sie einzeln zum Angebot machen. Dieses Kapitel erklärt, wie DesKilo gliedert, was es kann, was ein neuer Space schon mitbringt, wie die Teile voneinander abhängen und in welcher Reihenfolge Sie sie einschalten, damit Sie nie etwas anbieten, das Sie noch nicht betreiben können.

In diesem Kapitel:
- [Funktionen und Prozesse](help:setup.features.what)
- [Kern und Plattform: was ein neuer Space hat](help:setup.features.tiers)
- [Funktionen, die andere Funktionen brauchen](help:setup.features.dependencies)
- [Ausschalten löscht nichts](help:setup.features.off)
- [Beta, Nicht bewertet und die Frage vor dem Einschalten](help:setup.features.maturity)
- [Drei Ausgangspunkte](help:setup.features.profiles)
- [Ergänzungen neben den Stufen](help:setup.features.additions)
- [Die Reihenfolge beim Einschalten](help:setup.features.order)
- [Eine Funktion sicher einschalten](help:setup.features.safely)
- [Funktionen vermeiden, die sich widersprechen](help:setup.features.consistency)
- [Die Funktionslandkarte](help:setup.features.map)

### Funktionen und Prozesse

**Zielgruppe:** Inhaber · Mitinhaber

Sie möchten wissen, was Sie schalten, wenn Sie **Funktionen** öffnen. Alles, was DesKilo über die Grundlagen hinaus kann, ist eine Funktion mit eigenem Schalter. Damit hundert Schalter lesbar bleiben, gruppiert der Bildschirm sie nach ihrem Zweck.

![](assets/help/images/setup-features-what.de.b8fa17aa9.jpg)

*So ist es aufgebaut*

- Ein *Prozess* ist eine betriebliche Aufgabe, zum Beispiel **Abrechnung & Zahlungen** oder **Kalender und Koordination**. Es gibt neun.
- Ein *Teilprozess* ist ein Schritt dieser Aufgabe: **Rechnungsstellung**, **Zahlungseingang** und **USt-Verwaltung** sind drei der fünf Schritte von **Abrechnung & Zahlungen**.
- Eine *Funktion* ist ein Schalter innerhalb eines Teilprozesses: **Rechnungen**, **Mahnwesen**, **USt-Voranmeldungen**.

*Die neun Prozesse und ihre Teilprozesse*

| Prozess | Teilprozesse |
|---|---|
| **Arbeitsbereich und Zugang** | **Personen und Mitgliedschaften** · **Zutritt** |
| **Raumverwaltung** | **Raumstruktur** · **Öffnungstage und Zeiten** · **Raumdarstellung** |
| **Buchungen und Nutzung** | **Plätze und Räume buchen** · **Anwesenheit und Nutzung** |
| **Kalender und Koordination** | **Kalenderansichten** · **Entscheidungen und Freigaben** · **Mitgliederkommunikation** |
| **Mitgliedschaftsangebote** | **Leistungen und Preise** |
| **Abrechnung & Zahlungen** | **Finanzübersicht** · **Rechnungsstellung** · **Zahlungseingang** · **Gemeinsame Ausgaben** · **USt-Verwaltung** |
| **Dokumente und Informationen** | **Dokumentbereitstellung** · **Berichtsgestaltung** · **Datenzugriff und Exporte** |
| **Betrieb und Verwaltung** | **Konfiguration und Bereitstellung** · **App-Bedienung** |
| **Integrationen und Automatisierung** | **Externer Versand** |

**Gut zu wissen**

- Eine Funktion gehört genau einem Prozess an, auch wenn sie eine Funktion eines anderen braucht. Die Karte sagt es: „Alles einzuschalten braucht auch: Finanzen-Tab (Abrechnung & Zahlungen)“.
- Mitgliedschaftsmodelle und der Grundrisseditor sind keine Funktionen: Sie sind immer da. Ihre Einstellungen stehen unter Workspace und Abrechnung, nicht auf diesem Bildschirm. Vorausbezahlte Mehrfachkarten sind eine Funktion: siehe **Mehrfachkarten**.
- Eine Funktion auszuschalten blendet sie auf jedem Bildschirm aus, auf dem sie erschien; das ist keine Berechtigung. Wer was darf, entscheiden Sie unter [Rollen](help:user.roles.matrix).

**Siehe auch:** [Was DesKilo kann](help:setup.before.what) · [Ganze Prozesse ein- oder ausschalten](help:user.features.processes)

### Kern und Plattform: was ein neuer Space hat

**Zielgruppe:** Inhaber · Mitinhaber

Sie möchten wissen, was Mitglieder am ersten Tag vorfinden, bevor Sie etwas geschaltet haben.

![](assets/help/images/setup-features-tiers.de.b8fa17aa9.jpg)

Jede Funktion gehört zu einer von zwei Stufen, und ein neuer Space wird aus ihnen erstellt:

| Stufe | In den Worten der App | Was ein neuer Space bekommt |
|---|---|---|
| **Kern** | Was jeder Space braucht. Ab dem ersten Tag an. | An, wenn die Funktion von Anfang an an sein soll. |
| **Plattform** | Auf Wunsch, nie vorausgesetzt. Schalten Sie ein, was dieser Space wirklich nutzt. | Aus. Unter **Schalter** stehen sie in der Stufe **Plattform**. |

Ein neuer Space startet mit 45 eingeschalteten Funktionen, alle aus dem Kern (46, wenn Sie den Test-Zwilling gleichzeitig erstellen: Dann ist auch **Umgebungspaare** an). In einfachen Worten:

- Buchen: einen Platz auf dem Plan reservieren, eine Buchung wiederholen (**Serienbuchung**), für andere buchen (**Für andere buchen**), einen halb gebuchten Platz als teilweise belegt sehen (**Tagesverlauf eines Platzes**), eine Buchung in einem persönlichen Kalender speichern (**Kalenderdatei einer Buchung**), Buchungsregeln wie vergangene Buchungen und Zeiten außerhalb der Öffnungszeiten (**Buchungsregeln**, **Buchungsprüfung**), die Löschung einer vergangenen Buchung beantragen (**Lösch-Anträge für Buchungen**), QR-Karten für Plätze drucken (**Raum-QR-Codes**), einstellbare Arbeitszeiten (**Arbeitszeiten**).
- Personen: der Community-Tab (**Mitgliederverzeichnis**), eine Seite pro Mitglied (**Mitgliedsseite**), die zentrale Rollenmatrix (**Rollenverwaltung** und **Rollen vergeben**), persönliche Angaben für Briefe und Rechnungen (**Persönliche Angaben**), unterscheidbare Initialen bei Avataren (**Eindeutige Avatar-Initialen**).
- Kalender und Nachrichten: der Kalender in mehreren Ansichten (**Kalender-Tab**, **Kalender-Hub**, **Kalenderansichten**), der Aktivitätsfeed und Bestätigungen (**Ereignis-Tab**), private und Gruppenunterhaltungen (**Mitglieder-Benachrichtigungen**, **Nachrichten, überarbeitet**) mit Verweisen, Weiterleiten, Erwähnungen, Wischgesten und Schutz vor Bildschirmaufnahmen, die Gruppierung des Benachrichtigungsfeeds (**Gruppierung der Benachrichtigungen**) und die Schaltfläche, um den Gastgebern einer veröffentlichten Seite zu schreiben (**An die Gastgeber schreiben**).
- Geld: der Tab Finanzen mit seinen vier Ansichten (**Finanzen-Tab**, **Finanzen in vier Ansichten**), Rechnungen (**Rechnungen**), ein Leistungskatalog (**Leistungen**), ein PDF der Monatsrechnung (**PDF-Export**).
- Dokumente und Daten: die Dokumentbibliothek (**Dokumentbibliothek**), Datenexport für den Inhaber (**Datenexport (Excel)**) sowie Export und Löschung der eigenen Daten durch jedes Mitglied (**Export & Löschung**).
- Komfort: Hilfehinweise, die Karte „Erste Schritte“, Favoriten und Bewertungen für Plätze, Animationen, regionale Formate und die Wahl des Navigationsstils.
- Zustellung: **Push-Benachrichtigungen**, die Telefone erst erreichen, wenn die Betreiberin oder der Betreiber der Installation den Push-Dienst eingerichtet hat (siehe [Wie Mitglieder informiert werden](help:setup.notify.channels)).
- Plan aufräumen: **Räume mit Historie löschen** und **Einraum-Etagen nach der Etage benennen**.

Alles andere gehört zur Plattform und ist aus: Kiosk und Badges, mehrere Standorte, Zubehör-Aufpreise, Online-Zahlungen, USt-Verwaltung, der Weg einer Rechnung, Berichtsgestaltung, Ausrollungen, WhatsApp, die Assistentenschnittstelle und der Rest.

**Gut zu wissen**

- Die Funktion Rechnungen ist von Anfang an an, doch ausstellen lässt sich nichts, bevor Ihre rechtliche Identität vollständig ist; **Einrichtung dieses Workspace** markiert sie mit **Vor der Rechnungsstellung nötig**. Siehe [Funktionen vermeiden, die sich widersprechen](help:setup.features.consistency).
- Ein bestehender Space ändert sich nie, wenn DesKilo ändert, was ein neuer Space bekommt.
- Beginnen Sie mit einer Vorlage, kann die Vorlage zusätzlich zu diesem Satz einige Funktionen ein- oder ausschalten. Siehe [Drei Ausgangspunkte](help:setup.features.profiles).

**Siehe auch:** [Ein Funktionsschalter](help:user.features.switch)

### Funktionen, die andere Funktionen brauchen

**Zielgruppe:** Inhaber · Mitinhaber

Sie möchten etwas einschalten und sicher sein, dass es funktioniert, oder etwas ausschalten, ohne zu zerstören, was daran hängt.

Viele Funktionen hängen unter einer anderen. **Online-Zahlungen** braucht **Finanzen-Tab**; **Mahnwesen** braucht **Rechnungen**; **Automatische Zahlungserinnerungen** braucht **Mahnwesen**; **USt-Voranmeldungen** braucht **USt-Verwaltung**, die wiederum **Rechnungen** braucht. In der Liste **Schalter** zeigt eine Funktion, die eine andere braucht, **Benötigt** gefolgt vom Namen ihrer übergeordneten Funktion.

*Was die App tut*

| Sie | Die App |
|---|---|
| Schalten eine Funktion ein, deren übergeordnete Funktion aus ist | Schaltet die ganze Kette ein und nennt, was mit eingeschaltet wurde: „Ebenfalls eingeschaltet: …“. |
| Schalten eine übergeordnete Funktion aus | Löscht die Entscheidungen ihrer untergeordneten Funktionen nicht. Sie bleiben so gespeichert, wie Sie sie gesetzt haben, bewirken aber nichts; die Zeile sagt „Wartet auf die Funktion darüber — schalte sie ein, dann wirkt auch diese wieder“. |
| Schalten die übergeordnete Funktion wieder ein | Die untergeordneten Funktionen, die an waren, wirken sofort wieder. |
| Schalten einen ganzen Prozess oder Teilprozess aus, während ihn noch etwas braucht | Lehnt ab und nennt, wer ihn braucht („… wird noch benötigt von: …“), es sei denn, Sie wählen **Trotzdem ausschalten, Einstellungen behalten** oder schalten die abhängigen Funktionen mit aus. |

**Gut zu wissen**

- Eine untergeordnete Funktion, die an ist, aber auf ihre übergeordnete wartet, lässt ihren Prozess **Braucht Aufmerksamkeit** anzeigen. Das ist der eine Zustand, in dem ein Schalter und die App sich widersprechen; ein Blick lohnt sich. Siehe [Eine Funktion sicher einschalten](help:setup.features.safely).
- Eine übergeordnete Funktion kann in einem anderen Prozess liegen als ihre untergeordnete: **Leistungen** (Mitgliedschaftsangebote) braucht **Finanzen-Tab** (Abrechnung & Zahlungen). Die Karte warnt dann, dass alles Einschalten auch die andere braucht.
- Geprüft wird die Funktion, nicht eine Berechtigung: Eine Rolle, die etwas darf, reicht nie, wenn die Funktion aus ist.

**Siehe auch:** [Ein Funktionsschalter](help:user.features.switch) · [Ganze Prozesse ein- oder ausschalten](help:user.features.processes)

### Ausschalten löscht nichts

**Zielgruppe:** Inhaber · Mitinhaber

Sie möchten es sich später anders überlegen können und müssen daher wissen, was ein Schalter nicht berührt.

Eine Funktion auszuschalten stoppt neue Vorgänge. Es löscht keinen einzigen Datensatz: Rechnungen, Buchungen, Nachrichten, Rollen und Einstellungen bleiben, wo sie sind, und wieder Einschalten bringt sie zurück. Was schon geschehen ist, bleibt geschehen: Eine Rechnung, die ausgestellt wurde, als die Funktion an war, behält ihren Inhalt.

Dahinter ordnet DesKilo die Aktionen einer schaltbaren Funktion in drei Arten ein:

| Art | Was der Schalter damit macht | Beispiel |
|---|---|---|
| Neue Arbeit (*acceptNew*) | Hört auf, wenn die Funktion aus ist. | Eine neue Unterhaltung mit den Gastgebern beginnen; einem Mitglied eine eigene Rolle geben; einen Platz sperren; eine neue Online-Zahlung starten. |
| Bereits offene Arbeit (*serviceExisting*) | Läuft weiter, damit nichts in der Luft hängt. | Eine schon begonnene Unterhaltung beantworten; eine eigene Rolle zurücknehmen; eine Platzsperre aufheben; eine schon offene Zahlung abschließen. |
| Unsichere Wege (*suspended*) | Bleiben zu, was auch der Schalter sagt. | Für einen Weg reserviert, den der Server als unsicher beurteilt; heute ist keine Aktion so eingestuft. |

Drei Funktionen sagen es in ihrer Zeile mit diesen Worten: „Aus: nichts Neues beginnt; was schon offen ist, kann noch beantwortet und geschlossen werden.“ Es sind **An die Gastgeber schreiben**, **Rollen dieses Bereichs** und **Admins können Plätze sperren**. **Auto-Check-in/-out am Tagesende** stoppt, wenn es aus ist, auch seinen Durchlauf am Tagesende, doch seine Zeile sagt das nicht. Auf einem Server, der das nicht bestätigen kann, steht in der Zeile: „verlassen Sie sich nicht darauf“.

**Gut zu wissen**

- Bereits zugesagtes Geld wird immer abgewickelt: Eine Zahlungsrückführung oder eine Erstattung blockiert nie ein Schalter.
- Ist **Online-Zahlungen** aus, lehnt der Server eine neue Online-Zahlung ab; eine bereits offene wird trotzdem abgeschlossen. Ihre Zeile enthält dazu keinen Hinweis.
- Ein Schalter ist kein Weg, etwas vor einer einzelnen Person zu verbergen. Dafür nutzen Sie [Rollen](help:user.roles.matrix).

**Siehe auch:** [Ein Funktionsschalter](help:user.features.switch)

### Beta, Nicht bewertet und die Frage vor dem Einschalten

**Zielgruppe:** Inhaber · Mitinhaber

Sie sehen ein kleines Wort unter dem Namen einer Funktion und möchten wissen, was Sie damit anfangen sollen.

![](assets/help/images/setup-features-maturity.de.b8fa17aa9.jpg)

Jede Zeile von **Schalter** trägt ein Reifeabzeichen, das sagt, wie weit die Funktion anhand von Belegen geprüft wurde:

| Abzeichen | Es bedeutet |
|---|---|
| **Nicht bewertet** | Noch niemand hat sie anhand von Belegen beurteilt. Das sagt nichts Schlechtes über sie. |
| **Alpha** | Beurteilt, in einem frühen Stadium. |
| **Beta** | Beurteilt, mit bekannten Grenzen; ihre Tests laufen bei jeder Änderung. |
| **Stabil** | Beurteilt und zusätzlich mit echten Anbietern, Geräten oder Betreibern erprobt. |

Zum Zeitpunkt dieses Textes stehen die meisten Funktionen auf **Nicht bewertet**, achtzehn auf **Beta**, und keine hat bisher **Stabil** erreicht.

*Was die App fragt*

1. Legen Sie den Schalter einer Funktion mit **Alpha** um.
2. Die App fragt **Experimentelle Funktion einschalten?** und sagt: „Noch nicht als stabil bewertet: … Sie kann sich ändern und hat bekannte Grenzen. Nur einschalten, wenn dieser Space das akzeptiert.“
3. Sie nennt die Stufe jeder Funktion und die Funktionen, die mit eingeschaltet würden, weil sie gebraucht werden.
4. Tippen Sie zum Akzeptieren auf **Einschalten** oder auf **Abbrechen**: Dann wird nichts gespeichert.

**Gut zu wissen**

- Nur Funktionen mit **Alpha** fragen. Funktionen mit **Beta** tragen ein kleines Zeichen neben dem Namen und gehen sofort an.
- Um mehrere Funktionen auf einmal einzuschalten, tippen Sie auf der Seite Funktionen auf **Zusammen einschalten**, kreuzen sie an und tippen auf **Einschalten**. Was sie brauchen, kommt mit. Hat inzwischen jemand die Funktionen geändert, wird nichts umgeschaltet, und die App sagt es.
- Zu den Beta-Funktionen gehören zum Zeitpunkt dieses Textes **Rechnungen**, **Online-Zahlungen**, **USt-Verwaltung**, **Mehrfachkarten**, **Gemeinsame Ausgaben**, **Nutzungssätze**, **Buchungsregeln**, **Serienbuchung**, **Buchungsprüfung**, **Lösch-Anträge für Buchungen**, **Finanzen in vier Ansichten**, **Vorräte aus Ausgaben**, **Prüfer nach Rolle oder Person**, **Verkettete Freigaben**, **Auto-Check-in/-out am Tagesende**, **Datenexport (Excel)**, **E-Rechnungszustellung an Kunden** und **Der Demobereich**. Lesen Sie die Grenzen jeder Funktion mit **Mehr**, bevor Sie sich bei Geld darauf verlassen.
- Einige davon gehören zum Kern und sind in einem neuen Space schon an. Sie starten ohne die Frage eingeschaltet; sie erscheint erst, wenn Sie eine davon wieder einschalten.
- **Reife** grenzt die Liste auf eine Stufe ein; so sehen Sie schnell alles Experimentelle, das Ihr Space schon nutzt.

**Siehe auch:** [Ein Funktionsschalter](help:user.features.switch)

### Drei Ausgangspunkte

**Zielgruppe:** Inhaber · Mitinhaber

Wählen Sie mit den Fragen zu Buchungen, Geld und täglichem Betrieb, was Ihr Unternehmen tut. Gefragt wird nur, was zu Ihrer Art von Unternehmen passt oder was es schon tut; ein Unternehmen, das seine Art nicht genannt hat, sieht alle Fragen. Kann ein Ja noch nicht kommen, sagt die Zeile unter der Frage, was zuerst nötig ist. Prüfen und Übernehmen bleiben beim Scrollen sichtbar. Prüfen Sie die Anzahl der betroffenen Einstellungen und ihre konkreten Folgen vor dem Übernehmen; allein das Antworten ändert nichts. Detaillierte Prozessstufen und Schnellstarts stehen im erweiterten Abschnitt. Eine bewusst gewählte Stufe bleibt beim Beantworten weiterer Fragen erhalten; mit der Aktion für empfohlene Stufen kehren Sie zu den Empfehlungen zurück. „Noch nicht sicher“ behält die bisherige Antwort bei und verhindert das Übernehmen, bis Sie sie geklärt haben; diese Wahl wird mit Ihren Antworten gespeichert. Eine Antwort, die Sie nicht selbst gegeben haben, nennt unter ihrer Frage ihre Herkunft (angenommen nach dem, was das Unternehmen schon tut, beantwortet, bevor Antworten ihre Herkunft behielten, vorgeschlagen von Ihrer Art von Unternehmen oder aus den eigenen Angaben des Unternehmens gelesen), bis Sie sie bestätigen oder ändern. Sobald Sie das Umsatzsteuerregime auf der Seite der rechtlichen Identität gespeichert haben, beantwortet es, ob das Unternehmen umsatzsteuerpflichtig ist. Antworten aus einer Datei (etwa aus einer importierten Workspace-Datei) kommen zum Bestätigen an, nie als Ihre eigenen.

Sie möchten nicht hundert Dinge entscheiden. Hier sind drei realistische Ausgangspunkte; jeder nennt genau, was an ist. Wählen Sie den nächstliegenden und passen Sie ihn dann an.

Der erste braucht keine Vorlage. Der zweite ist die fertige Vorlage der App. Der dritte wird aus den Funktionen selbst zusammengesetzt. Sie sind nach dem benannt, was sie bieten, nicht nach einer Größe.

### Ergänzungen neben den Stufen

**Zielgruppe:** Inhaber · Mitinhaber

Eine Stufe ist ein Schritt innerhalb eines Prozesses; eine Ergänzung ist eine Fähigkeit, die Sie einzeln ein- oder ausschalten, sobald ihr Prozess die nötige Stufe erreicht hat. Es gibt siebzehn. Sie stehen im erweiterten Bereich, jeweils unter ihrem Prozess, mit eigenem Schalter und einem Satz dazu, was sie tun.

*Menschen und Plätze*

- **Ein Tablet am Eingang**: Mitglieder melden sich mit Badge, QR-Code oder Foto an.
- **Mehrfachkarten**: Sie verkaufen Besuche im Voraus, und jeder Besuch verbraucht einen davon.
- **Gästepässe**: Mitglieder bringen mit einem Pass Gäste mit.
- **Kundenakten**: Notizen zu einem Kunden und seine Einwilligungen, nur für Berechtigte lesbar.
- **Personal**: wer seit wann und zu welchen Bedingungen beschäftigt ist und wer gerade fehlt.

*Kurse*

- **Kurse und Termine**: Kunden buchen einen Kurs oder eine freie Zeit und zahlen mit einem Pass, wenn Sie Pässe verkaufen.
- **Räume und Honorare der Lehrkräfte**: Lehrkräfte reservieren einen Raum, und was eine freie Lehrkraft verdient, wird zu einer Abrechnung im Monat.

*Verkauf*

- **Angebote**: Ein Angebot wird zur Rechnung, sobald der Kunde es annimmt.
- **Kundenaufträge**: Was ein Kunde bestellt hat, wird auf einmal oder in mehreren Schritten geliefert und berechnet.
- **Projekte**: Eine beauftragte Leistung wird vom Anfang bis zum Ende verfolgt, mit Aufgaben und Meilensteinen.
- **Verkauf an der Kasse**: Sie verkaufen an der Theke, mit Belegen, Bargeld und Tagesabschluss.
- **Mitgliedschaften auf Rechnung**: Die Mitgliedschaft wird im Voraus berechnet, die Nutzung darüber hinaus am Monatsende.
- **Zahlungserinnerungen**: Unbezahlte Rechnungen werden nach einem Zeitplan per E-Mail angemahnt.

*Einkauf und Lager*

- **Lager**: Waren mit Chargen, Zählungen, Etiketten und Lieferungen.

*Das Unternehmen selbst*

- **Mehrere Adressen**: Jede Adresse hat eigene Angaben, und ein Dokument nennt die Adresse, um die es geht.
- **Mietvertrag und Anlagen**: der Mietvertrag Ihrer Räume mit seinen Zahlungen und ein Verzeichnis dessen, was Ihnen gehört.
- **Dokumentgestaltung**: eigene Layouts und Texte für Rechnungen und Briefe.

**Gut zu wissen**

- **Was jede braucht.** Die Ergänzungen unter *Verkauf*, **Mehrfachkarten**, **Gästepässe** und **Dokumentgestaltung** brauchen Geld ab Rechnungen; die beiden unter *Kurse* brauchen Geld ab Kontoauszügen. **Lager** braucht Einkauf ab Ausgaben, **Mietvertrag und Anlagen** die Stufe **Voller Einkauf**. **Ein Tablet am Eingang** braucht Buchungen ab der einfachen Stufe oder eingeschaltete **Kurse und Termine**. **Kundenakten**, **Personal** und **Mehrere Adressen** brauchen vorher nichts.
- **Was ein Schnellstart mitbringt.** **Basis** bringt keine Ergänzung. **Standard** bringt **Zahlungserinnerungen**, **Mehrfachkarten**, **Gästepässe**, **Dokumentgestaltung** und **Mitgliedschaften auf Rechnung**. **Komplett** bringt diese und dazu **Ein Tablet am Eingang**, **Lager**, **Mehrere Adressen**, **Kundenakten** und **Personal**. Ein Unternehmen, das keine Plätze bucht, bekommt durch einen Schnellstart keine Plätze und kein Tablet, keine Mehrfachkarten und keine Gästepässe.
- **Sie bleibt an.** Eine eingeschaltete Ergänzung bleibt an, wenn Sie eine Stufe ändern oder einen Schnellstart wählen, der sie nicht nennt.
- **Angepasst.** Sind nur einige Funktionen einer Ergänzung an, sagt sie das und bleibt so, bis Sie sie umschalten: Antworten oder eine geänderte Stufe berühren sie nie.
- **Vorgeschlagen.** Wer Rechnungen stellt, bekommt **Zahlungserinnerungen**, **Mehrfachkarten**, **Gästepässe** und **Dokumentgestaltung** vorgeschlagen, und **Mitgliedschaften auf Rechnung**, wenn Mitglieder Ihnen Geld schulden; jede bleibt aus, bis Sie sie einschalten.
- **Zuerst nötig.** Eine Ergänzung, deren Stufe oder übergeordnete Funktion fehlt, wird nicht angewendet; eine Zeile nennt, was Sie zuerst wählen: den Bereich und seine Stufe, etwa „Zuerst nötig: Buchungen, Geteilte Plätze“, oder bis zu drei Funktionen und wie viele weitere es sind. **Räume und Honorare der Lehrkräfte** brauchen **Kurse und Termine**.
- **Der Assistent.** Ein verbundener Assistent kann eine Ergänzung ebenfalls umschalten, über ihren Namen; wie bei den Stufen bestätigen Sie die Änderung zuerst in der App.
- **Dateien.** Eine importierte Workspace-Datei nennt den Zustand jeder Ergänzung; eine dieser App unbekannte Ergänzung bleibt, wie sie ist.

### Ein paar gemeinsame Plätze

**Zielgruppe:** Inhaber

Sie betreiben eine Handvoll Tische oder Räume, die gebucht werden, und sonst noch nichts. Erstellen Sie den Space unter **Beginnen mit** mit **Leerer Raum** oder mit der Vorlage „A tiny space“: zwei Etagen, vier Tische und acht Plätze, genug zum Buchen, Scannen und Stöbern.

Die Vorlage schaltet keine Funktionen, der Space hat also genau die 45 Kernfunktionen aus [Kern und Plattform](help:setup.features.tiers). Darüber hinaus ist nichts eingeschaltet. Lassen Sie für dieses Profil den Rest in Ruhe:

- Buchen, Kalender, Nachrichten, Verzeichnis, QR-Karten für Plätze, die Dokumentbibliothek und Hilfehinweise sind alle da.
- **Finanzen-Tab** und **Rechnungen** sind an, zeigen aber nur einen leeren Kontoauszug, bis Sie Ihre rechtliche Identität und Tarife eingeben.
- Außerhalb von Plan und Öffnungszeiten muss nichts eingerichtet werden. Siehe [Ihr Ort](help:setup.place.overview).

> **Tipp** Wenn Sie nie etwas berechnen, können Sie die Geldfunktionen ohne Schaden eingeschaltet lassen: Mitglieder sehen dann einfach nichts zu bezahlen.

### Ein Verein mit einem Raum

**Zielgruppe:** Inhaber

Sie sind ein französischer Verein, der sich einen Raum teilt, mit einem Vorstand, zahlenden Mitgliedern und Halbtagsbuchungen. Wählen Sie unter **Beginnen mit** die Vorlage „Association de coworking (France)“. Sie richtet die Öffnungsregeln, Gebührenstufen zu 50 % und 100 %, zwei Vorauszahlungsblöcke, die Rollen des Vorstands, französische Begriffe und zwei Etagen ein und bringt dieses Funktionsprofil mit:

- Die 45 Kernfunktionen, **außer** vier, die sie ausschaltet: **Ereignis-Tab**, **Mitgliederverzeichnis**, **Mitgliedsseite** und **Gruppierung der Benachrichtigungen**. Ein kleiner Verein braucht neben seinen Unterhaltungen keinen Ereignisfeed und kein Verzeichnis.
- Vier, die sie einschaltet, weil der Vorstand sie braucht: **Freigaben im Kalender** (Entscheidungen im Kalender angezeigt), **Mehrfachkarten** (vorausbezahlte halbe Tage für Personen ohne Abo, Beta), **Rollen dieses Bereichs** (Schatzmeister, Schriftführer, Raumbeauftragter) und **Wortwahl des Arbeitsbereichs** (die eigenen Begriffe des Vereins).

Das ergibt 45 − 4 + 4 = 45 eingeschaltete Funktionen. Die Vorlage bringt keine Identität mit; Adresse, Registernummer und Bankdaten geben also weiterhin Sie ein, und die Umsatzsteuerregelung beginnt als „nicht steuerbar“.

**Gut zu wissen**

- Mehrfachkarten ist Beta und wird von der Vorlage ohne die Frage eingeschaltet; das ist die Entscheidung der Vorlage, und Sie können es ausschalten.
- Die Vorlage lässt **Rechnungen** aus dem Kern an. Ein Verein, der keine Rechnungen stellt, kann es so lassen.

### Ein Coworking, das Rechnungen stellt

**Zielgruppe:** Inhaber

Sie vermieten Tische an Mitglieder und schicken ihnen jeden Monat Rechnungen, in einem Land, für das die App Rechnungen ausstellt. Es gibt keine fertige Vorlage; dieses Profil ist also eine Liste dessen, was Sie zum Kern hinzufügen, in dieser Reihenfolge. Alles daran hängt an **Finanzen-Tab** und **Rechnungen**, die schon an sind.

| # | Einschalten | Warum | Braucht |
|---|---|---|---|
| 1 | **Nummernkreise** | Legen Sie fest, wie Dokumente nummeriert werden, bevor das erste existiert. | **Rechnungen** |
| 2 | **Abo-Rechnungen** | Der Mitgliedsbeitrag wird vor dem Monat berechnet, für den er gilt. | **Rechnungen** |
| 3 | **Nutzungssätze** | Eine Aufzeichnung der wirklich genutzten Zeit (Beta). | **Rechnungen** |
| 4 | **Monatsabschluss-Rechnungen** | Was der Monat über das Abo hinaus gekostet hat, wird gesondert berechnet. | **Rechnungen** |
| 5 | **Rechnungsassistent** | Ein geführter Monatsabschluss für die Person, die abrechnet. | **Rechnungen** |
| 6 | **Der Weg einer Rechnung** | Jede Rechnung zeigt, wo sie steht und wer am Zug ist. | **Rechnungen** |
| 7 | **Rechnungs-PDF-Vorlage** | Ihr eigener Einleitungs- und Fußtext auf dem PDF. | **Rechnungen** |
| 8 | **Mitgliederberichte** | Die Finanzvereinbarung und der monatliche Zahlungsbericht für Mitglieder. | **Finanzen-Tab** |
| 9 | **Mahnwesen** | Mahnstufen, ein Schreiben pro Stufe, „Mahnung fällig“ bei verspäteten Rechnungen. | **Rechnungen** |
| 10 | **Verbrauchsbericht** | Ein Brief am Monatsende mit dem, was genutzt wurde. | **Nutzungssätze** |

Fügen Sie dann nur hinzu, was auf Sie zutrifft:

- **USt-Verwaltung** (Beta), wenn Ihr Space für die Umsatzsteuer registriert ist. Dann **USt-Voranmeldungen** und, wenn Ihre Steuerberatung es verlangt, **USt-Satzversionen** und **USt-Gruppen**.
- **Admins stellen Rechnungen aus**, wenn eine Abrechnungsadministration sie ausstellen soll. Der Inhaber kann es immer.
- **Online-Zahlungen** (Beta) nur, wenn Sie einen Zahlungsanbieter anbinden.
- **Automatische Zahlungserinnerungen** erst, nachdem Sie gelesen haben, [was sie tun](help:setup.money.reminders).
- **Zubehör-Aufpreise**, **Mehrfachkarten** und **Gemeinsame Ausgaben**, wenn Sie diese Dinge berechnen.

**Gut zu wissen**

- Vervollständigen Sie vor der ersten Rechnung Ihre rechtliche Identität und die Umsatzsteuer. Siehe [Rechtliche Identität und Rechnungen](help:setup.money.identity).
- Das Ausstellen funktioniert hier für Spaces in den Mitgliedstaaten der Europäischen Union, im Vereinigten Königreich, in der Schweiz und in Kanada. In Spanien, Italien, Polen und Rumänien muss zuerst die nationale Rechnungsplattform für Ihren Betrieb geöffnet sein. Anderswo führen Sie die Kontoauszüge hier weiter und stellen Rechnungen außerhalb der App aus.
- Schalten Sie diese einzeln ein und stellen Sie zuerst in einem Test-Space eine Testrechnung aus. Siehe [Die Reihenfolge beim Einschalten](help:setup.features.order).

**Siehe auch:** [Geld und Rechnungen](help:setup.money.overview) · [Mit einer Vorlage oder bei null beginnen](help:setup.before.template)

### Waren verkaufen oder lagern

**Zielgruppe:** Inhaber

Sie verkaufen Waren oder führen ein Lager und möchten wissen, wo Artikel, Orte, Lieferungen und Bewegungen zu finden sind. Alles beginnt mit einem Schalter, dann folgen einige weitere, in dieser Reihenfolge.

| # | Tun Sie das | Wo es danach zu finden ist |
|---|---|---|
| 1 | Schalten Sie **Lager: Artikel, Orte, Lieferungen, Bewegungen** ein (unter **Leistungen**). | Im Menü erscheint eine Gruppe **Lager**: Lager (mit dem Reiter Bewegungen), Umlagerungen und Artikel sofort, Orte und Lagereinstellungen unter **Einrichtung**. |
| 2 | Legen Sie Ihren ersten Ort an: **Lager → Einrichtung → Orte → Ort hinzufügen** (zum Beispiel das Hauptlager, dann die Regale darin). | **Lager → Einrichtung → Orte** |
| 3 | Legen Sie Ihren ersten Artikel an: **Lager → Artikel → Artikel hinzufügen**. Ein Artikel ist eine Leistung, die Sie im Lager führen: Wählen Sie sie, und ihre Lagereinstellungen öffnen sich mit eingeschalteter Einstellung (Einheit, Verpackungseinheiten, Codes). Legen Sie die Leistung zuerst unter **Leistungen** an, falls sie fehlt. | **Lager → Artikel** |
| 4 | Schalten Sie **Einkäufe** und **Bei Lieferanten bestellen** ein, um Ware zu bestellen, dann **Wareneingang ins Lager**, um eine Lieferung aus ihrer Bestellung einzulagern. | **Einkauf & Lieferanten → Bestellungen**, dann **Lieferung erfassen** |
| 5 | Schalten Sie **Ware entnehmen** ein für das, was das Lager verlässt (verkauft, verbraucht, verloren), **Chargen und Verfall** für Ware mit Chargen oder Mindesthaltbarkeit und **Meldebestände**, um zu erfahren, was knapp ist. | **Lager → Bewegungen** (Entnahme), **Lager → Nachbestellen** |

Nehmen Sie dann eine Lieferung an, bewegen Sie Ware auf ein Regal und entnehmen Sie eine: Die Lagerseite zeigt jeden Vorgang sofort.

**Gut zu wissen**

- Ein Unternehmen, das das Lager eingeschaltet hat, aber noch keinen Ort und keinen Artikel besitzt, sieht auf der Lagerseite **Ersten Ort hinzufügen** und **Ersten Artikel hinzufügen**.
- Das Ausschalten einer Funktion löscht nichts: Was erfasst wurde, bleibt und ist wieder lesbar.
- Probieren Sie es zuerst in der Demo aus, wo der Laden schon ein Lager führt. Siehe [Ausschalten löscht nichts](help:setup.features.off).

**Siehe auch:** [Die Reihenfolge beim Einschalten](help:setup.features.order) · [Funktionen, die andere brauchen](help:setup.features.dependencies)

### Die Reihenfolge beim Einschalten

**Zielgruppe:** Inhaber · Mitinhaber

Sie möchten den Tag vermeiden, an dem alles an ist und nichts funktioniert. Gehen Sie einen Prozess nach dem anderen durch und sehen Sie jeden aus der Sicht eines Mitglieds an, bevor Sie weitergehen.

![](assets/help/images/setup-features-order.de.b8fa17aa9.jpg)

**Schritte**

1. Behalten Sie den Kern und bringen Sie die Grundlagen zum Laufen: die Plätze, die Öffnungszeiten, einen Tarif. Siehe [Ihr Ort](help:setup.place.overview).
2. Öffnen Sie [Funktionen](app:/features) und öffnen Sie eine Prozesskarte. Wählen Sie den Prozess, der zu Ihrem nächsten Bedarf passt, nicht den, der am vollständigsten aussieht.
3. Tippen Sie bei einem Teilprozess auf **Einschalten** oder öffnen Sie eine einzelne Funktion unter **Schalter**.
4. Lesen Sie die Vorschau: was **Ebenfalls nötig** ist und was schon an ist.
5. Sehen Sie es als Mitglied an: Melden Sie sich als eines an (mit einem zweiten Konto oder auf der Testseite Ihres Spaces) und tun Sie, was ein Mitglied täte.
6. Erst dann gehen Sie zum nächsten Prozess.

*Eine sinnvolle Reihenfolge*

| Schritt | Prozess | Warum an dieser Stelle |
|---|---|---|
| 1 | **Raumverwaltung** | Ohne Ort und Öffnungszeiten lässt sich nichts buchen. |
| 2 | **Buchungen und Nutzung** | Buchungsregeln prägen alles, was danach kommt. |
| 3 | **Arbeitsbereich und Zugang** | Rollen und wer bestätigt, vor der ersten Einladung. |
| 4 | **Kalender und Koordination** | Nachrichten und Freigaben setzen voraus, dass es Personen gibt. |
| 5 | **Mitgliedschaftsangebote**, dann **Abrechnung & Zahlungen** | Preise vor Rechnungen; rechtliche Identität vor der ersten Rechnung. |
| 6 | **Dokumente und Informationen**, **Integrationen und Automatisierung** | Sie kleiden ein und liefern aus, was die anderen erzeugen. |
| 7 | **Betrieb und Verwaltung** | Paare, Ausrollungen und Übertragungen, wenn der Space es wert ist, kopiert zu werden. |

**Gut zu wissen**

- Einschalten ist billig, und Ausschalten löscht nichts; ein falscher Schritt kostet also Zeit, keine Daten. Die Ausnahme ist alles, was eine Rechnung ausstellt: siehe [Entscheidungen, die sich schwer rückgängig machen lassen](help:setup.before.permanent).
- Ein Test-Space ist der richtige Ort, um einen Prozess auszuprobieren. Siehe [Ein Test-Space oder ein echter](help:setup.before.environment) und [Ein Test-Space](help:user.advanced.test-space).
- Laden Sie Mitglieder zuletzt ein, nach den Rollen, den Freigaberegeln und den Tarifen, denen sie begegnen werden.

**Siehe auch:** [Ganze Prozesse ein- oder ausschalten](help:user.features.processes)

### Eine Funktion sicher einschalten

**Zielgruppe:** Inhaber · Mitinhaber

Sie sind dabei, eine Funktion zu ändern, und möchten die Wirkung sehen, bevor es sie gibt.

![](assets/help/images/setup-features-safely.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Funktionen](app:/features). Die Ansicht **Prozesse** wird angezeigt.
2. Tippen Sie auf **Braucht Aufmerksamkeit**. Es bleiben nur die Prozesse, die etwas enthalten, das an ist, aber wartet.
3. Öffnen Sie eine Karte. Eine Funktion mit dem Vermerk „An, wartet auf“ eine benannte übergeordnete Funktion ist das, was Sie beheben müssen.
4. Beheben Sie es, indem Sie die übergeordnete Funktion einschalten oder die Funktion ausschalten.
5. Um eine einzelne Funktion zu ändern, tippen Sie auf **Schalter**, suchen Sie sie mit **Funktionen durchsuchen** und legen Sie ihren Schalter um.
6. Lesen Sie die Frage oder die Zeile „Ebenfalls eingeschaltet“ und bestätigen Sie.

*Was „zurückgehalten“ bedeutet*

Eine Funktion ist zurückgehalten, wenn Sie sie gewählt haben, aber etwas, das sie braucht, aus ist. Ihr eigener Schalter bleibt an, weshalb man es leicht übersieht: Der Bildschirm sagt, die Funktion sei an, und die App bietet sie nicht an. Die Karte sagt, wie viele Funktionen zurückgehalten sind („… sind an, warten aber auf eine ausgeschaltete Voraussetzung“) und auf welche Voraussetzung sie warten; beheben Sie es direkt in [Funktionen](app:/features). [Was auf Sie wartet](help:user.collaborate.attention) zeigt dasselbe als eine Zeile pro ausgeschalteter Voraussetzung.

Auf anderes, worauf eine Funktion warten kann, geht dieser Bildschirm nicht ein. Eine Funktion kann an und voll erlaubt sein, während ihre Angaben fehlen: Ihre rechtliche Identität, ein Standort, ein Zahlungsanbieter. Diese erscheinen in **Einrichtung dieses Workspace**, in den Workspace-Einstellungen unter **Betrieb**: die rechtliche Identität, bei eingeschalteten **Rechnungen**, als **Rechtliche Identität und Adresse des Space**, der Rest unter **Angaben, die Ihre Funktionen brauchen (Identität, Bank, Plattformen)**.

**Gut zu wissen**

- Hat jemand anderes die Funktionen geändert, während Sie hinsahen, schreibt die App nichts und sagt es: „Die Funktionen haben sich inzwischen geändert, daher wurde nichts gespeichert.“ Sehen Sie die Liste noch einmal an und schalten Sie erneut.
- **Geändert** zählt die Schalter, die vom Standard der Registry abweichen. In einem neuen Space zeigt es schon eine Zahl (die Plattformfunktionen, die ausgeschaltet starten); es ist also keine Zählung Ihrer eigenen Änderungen.
- Nur ein Inhaber oder Mitinhaber kann Funktionen schreiben. Der Server prüft es im Moment des Schreibens noch einmal.

**Siehe auch:** [Ganze Prozesse ein- oder ausschalten](help:user.features.processes) · [Ein Funktionsschalter](help:user.features.switch)

### Funktionen vermeiden, die sich widersprechen

**Zielgruppe:** Inhaber · Mitinhaber · Abrechnungsadministrator:in

Sie möchten wissen, welche Kombinationen einen Space halb funktionsfähig lassen und welche davon die App für Sie abfängt.

Die App hat Schutzvorkehrungen für manche Widersprüche und für andere keine. In der Tabelle ist eine Schutzvorkehrung, was die App tut; eine Lücke ist, was in Ihrer Verantwortung bleibt.

| Wenn Sie … haben | Schutz in der App | Verbleibende Lücke |
|---|---|---|
| **Rechnungen** an, keine rechtliche Identität | Das Ausstellen wird verweigert; **Vor der Ausstellung bitte ergänzen** listet die fehlende Adresse, Umsatzsteuernummer usw. auf. Der Bedarf erscheint auch in **Einrichtung dieses Workspace**, als **Rechtliche Identität und Adresse des Space**, **Vor der Rechnungsstellung nötig**, und in Was auf Sie wartet. | Die Funktion ist ab dem ersten Tag an; nichts hindert Sie also daran, Mitglieder einzuladen und einen Monat laufen zu lassen, bevor die Identität existiert. |
| Ein Land außerhalb der Europäischen Union, des Vereinigten Königreichs, der Schweiz und Kanadas | Das Ausstellen sagt, das Land „muss ein Mitgliedstaat der Europäischen Union, das Vereinigte Königreich, die Schweiz oder Kanada sein, um hier auszustellen“. Führen Sie die Kontoauszüge hier weiter und stellen Sie Rechnungen außerhalb der App aus. | Nichts warnt Sie, wenn Sie das Land wählen oder die Rechnungsstellung einschalten. |
| Für die Umsatzsteuer registriert, kein gültiger Satz | Das Ausstellen wird verweigert, bis ein Standardsatz gilt. Die Beschreibung von **USt-Verwaltung** und die Warnung auf dem Bildschirm der rechtlichen Identität sagen es. | Bei ausgeschalteter **USt-Verwaltung** ist die Konfiguration verborgen, während die gespeicherten Sätze weiter gelten. Prüfen Sie die Sätze nach dem Ausschalten. |
| **Online-Zahlungen** an, kein Anbieter | Eine neue Online-Zahlung wird abgelehnt, wenn die Funktion aus ist; der fehlende Anbieter erscheint in **Einrichtung dieses Workspace**. | Sie können sie ohne Anbieter einschalten. Binden Sie ihn zuerst an: [Zahlungsanbieter](help:user.money.payments.provider). |
| **Kiosk-Modus** an, keine Badges und kein Kiosk-Mitglied | **RFID-/NFC-Badges**, **QR-Badges**, **Mitgliederfotos am Kiosk** und **Mit Ausweis anmelden** können ohne ihn nicht an sein. | Nichts prüft, ob ein Kiosk-Mitglied existiert oder ein Badge ausgegeben wurde. Siehe [Ein Wand-Tablet betreiben](help:user.kiosk.mode). |
| **Standorte** an, kein Standort | **Mindestens ein Standort** erscheint unter den Angaben, die Ihre Funktionen brauchen. | Der Schalter kann ohne Standort an sein. |
| **Push-Benachrichtigungen** an, kein Push-Dienst | Mitglieder bekommen weiterhin alles in der App. | Telefone erhalten nichts, bis die Betreiberin oder der Betreiber der Installation den Push-Dienst eingerichtet hat. Siehe [Wie Mitglieder informiert werden](help:setup.notify.channels). |
| **Mahnwesen** an, **Automatische Zahlungserinnerungen** an | Die zweite kann ohne die erste nicht an sein. | Der Server versendet sie jeden Morgen, sofern die Installation Aufgaben plant; sonst werden sie versendet, wenn ein Administrator Finanzen öffnet. Der Schalter und die Funktionsbeschreibung sagen es; der Betreiber Ihres Servers weiß, was zutrifft. |
| Eine Freigaberegel verlangt mehr Prüfer, als es gibt | **Einrichtung dieses Workspace** sagt „Eine Regel verlangt mehr Prüfer, als dieser Bereich hat“, und **Rollen und wer Anfragen bestätigt** wird erforderlich, gleich welche Art von Anfrage. | Anfragen, die vor Ihrer Korrektur angelegt wurden, können nicht abgeschlossen werden und verfallen nach sieben Tagen. Siehe [Wer bestätigt](help:user.validation.overview). |
| **Lösch-Anträge für Buchungen** an, niemand zum Bestätigen | Dieselbe Bereitschaftszeile. | Dieselbe Lücke. |
| **Tisch-, Büro- & Etagen-Reservierungen** an | **Admins können Etagen zuweisen** braucht sie. | Jedes Mitglied braucht außerdem das Recht; nichts prüft, ob es jemand hat. |
| Eine untergeordnete Funktion an, ihre übergeordnete aus | **Braucht Aufmerksamkeit** und „Wartet auf die Funktion darüber“. | Keine: Dieser Fall ist vollständig abgedeckt. |
| Ein Space aus einer Vorlage | Die Vorlage nennt, was Sie selbst eingeben müssen (Identität, Bank, Standort). | Sie bringt nichts davon mit; ein Space kann also mit eingeschalteten **Rechnungen** starten, ohne dass etwas ausgestellt werden kann. |

**Gut zu wissen**

- Die Faustregel: Bringt eine Funktion Ihren Namen, Ihr Geld oder Ihre rechtlichen Pflichten auf ein Dokument, vervollständigen Sie ihre Angaben, bevor Sie es den Mitgliedern sagen.
- **Einrichtung dieses Workspace** ist eine Liste, keine Sperre. Sie hindert Sie nie daran, etwas einzuschalten.
- Die Prüfung „Bevor hier jemand buchen kann“ spricht nur über die erforderlichen Bereiche: die Zeitzone, die Währung, einen geöffneten Wochentag, mindestens einen Platz, Mitglieder mit **Buchen und Reservierungen nutzen** und genug Bestätigende. Bei eingeschalteten **Rechnungen** ist auch die rechtliche Identität erforderlich, aber vor der Rechnungsstellung: Die Karte des Space sagt „Vor der Rechnungsstellung“, die Karte unter Reservieren nennt sie nie.

**Siehe auch:** [Rechtliche Identität und Rechnungen](help:setup.money.identity) · [Probelauf](help:setup.money.dry-run)

### Die Funktionslandkarte

**Zielgruppe:** Inhaber · Mitinhaber

Sie möchten einen Ort, der für die wichtigsten Funktionen sagt, was Mitglieder bekommen, was sie brauchen und wer sie einrichten muss. „Braucht“ nennt zuerst die übergeordnete Funktion, dann die Angaben außerhalb des Bildschirms Funktionen. „Wer“ ist die Person, die etwas tun muss, bevor die Funktion nützt; „Niemand“ heißt, sie funktioniert, sobald sie an ist.

*Arbeitsbereich und Zugang*

| Funktion | Was sie Mitgliedern bringt | Was sie braucht | Wer richtet sie ein |
|---|---|---|---|
| **Mitgliederverzeichnis** | Der Community-Tab: wer da ist, Status, Anwesenheit. | | Niemand |
| **Mitinhaber** | Inhaberrechte für ernannte Personen, jetzt oder bei Nachfolge. | | Inhaber |
| **Rollenverwaltung** | Die Matrix, welche Rolle welche Berechtigung hat. | | Inhaber |
| **Rollen vergeben** | Ein Abschnitt Rollen auf jeder Mitgliedsseite. | **Rollenverwaltung** | Inhaber |
| **Rollen dieses Bereichs** | Eigene Rollen, etwa Schatzmeister oder Schriftführer. | | Inhaber |
| **Fragen dieses Bereichs** | Eigene Fragen im Identitätsformular. | | Inhaber |
| **Persönliche Angaben** | Name, Adresse, Telefon und Kennungen, die Briefe drucken. | | Mitglieder |
| **Verwaltete Profile** | Mitglieder ohne Konto, für die gebucht und abgerechnet wird. | **Mitgliederverzeichnis** | Administrator:in |
| **Mitgliedsseite** | Eine Seite pro Mitglied. | **Mitgliederverzeichnis** | Niemand |
| **Gastbesuche** | Eine Person, die kein Mitglied ist, kann um einen Besuch bitten. | | Wer Besuche zulässt |
| **Kiosk-Modus** | Ein Wand-Tablet, das auf den Live-Plan festgelegt ist. | Ein Tablet und ein Kiosk-Mitglied | Inhaber |
| **RFID-/NFC-Badges** | Einchecken durch Auflegen einer Karte. | **Kiosk-Modus**, Android mit NFC, ausgegebene Badges | Inhaber |
| **QR-Badges** | Druckbare QR-Badge-Karten. | **Kiosk-Modus** | Inhaber |
| **Mit Ausweis anmelden** | Badge und PIN statt Eintippen einer E-Mail-Adresse. | **RFID-/NFC-Badges** | Inhaber, dann jedes Mitglied |
| **NFC/RFID-Tags an Stühlen** | Ein Chip an einem Stuhl öffnet seinen Platz. | Tags | Inhaber |
| **Raum-QR-Codes** | Druckbare QR-Karten pro Platz. | | Niemand |

*Raumverwaltung*

| Funktion | Was sie Mitgliedern bringt | Was sie braucht | Wer richtet sie ein |
|---|---|---|---|
| **Standorte** | Mehrere Adressen, jede mit eigener Registrierung, mit oder ohne Plätze. | Mindestens ein Standort | Inhaber |
| **Räume mit Historie löschen** | Inhaber können einen Platz löschen, der vergangene Buchungen hat. | | Niemand |
| **Admins können Plätze sperren** | Plätze, die für Wartung als nicht buchbar markiert sind. | | Inhaber |
| **Arbeitszeiten** | Der Arbeitstag und die Buchung auf genaue Uhrzeiten. | | Inhaber |
| **Feiertage** | Schließtage aus den Feiertagen eines Jahres. | | Inhaber |
| **Feiertage importieren** | Feiertage eines Landes oder einer Region importiert. | **Feiertage** | Inhaber |
| **Platzauslastung** | Eine Monatszahl dazu, wie viel gebucht wurde. | | Inhaber |
| **Mitgliederfotos auf dem Plan** | Fotos der Belegenden auf den Plätzen. | | Niemand |
| **Wortwahl des Arbeitsbereichs** | Die eigenen Begriffe des Spaces für einige Beschriftungen. | | Inhaber |
| **Farben des Arbeitsbereichs** | Die Markenfarbe und die Raumfarben. | | Inhaber |
| **Öffentlicher Workspace-Eintrag** | Eine öffentliche Seite mit dem, was Sie zeigen möchten, und wo Sie auf der Karte sind. | | Inhaber |

*Buchungen und Nutzung*

| Funktion | Was sie Mitgliedern bringt | Was sie braucht | Wer richtet sie ein |
|---|---|---|---|
| **Serienbuchung** | Eine Buchung wiederholen. | | Niemand |
| **Für andere buchen** | Admins buchen für Mitglieder. | | Niemand |
| **Tisch-, Büro- & Etagen-Reservierungen** | Einen ganzen Tisch, ein Büro oder eine Etage buchen. | Ein pro Mitglied erteiltes Recht | Inhaber |
| **Admins können Etagen zuweisen** | Admins weisen diese Reservierungen zu. | **Tisch-, Büro- & Etagen-Reservierungen** | Inhaber |
| **Buchungsregeln** | Vergangene Buchungen, Buchungen außerhalb der Zeiten, Check-out durch Admins. | | Inhaber |
| **Buchungsprüfung** | Jede Oberfläche prüft die Regeln und nennt den Grund. | **Buchungsregeln** | Niemand |
| **Auto-Check-in/-out am Tagesende** | Nicht ausgecheckte Buchungen schließen sich selbst ab. | | Inhaber |
| **Nutzungssätze** | Die wirklich genutzte Zeit und ein Antrag, ungenutzte Zeit nicht abzurechnen. | **Rechnungen** | Abrechnungsadministrator:in |

*Kalender und Koordination*

| Funktion | Was sie Mitgliedern bringt | Was sie braucht | Wer richtet sie ein |
|---|---|---|---|
| **Kalender-Tab**, **Kalender-Hub**, **Kalenderansichten** | Monat, Woche und Agenda, mit allem, was ein Datum hat. | | Niemand |
| **Freigaben im Kalender** | Entscheidungen, angezeigt, wenn sie getroffen wurden. | **Kalender-Hub** | Niemand |
| **Ereignis-Tab** | Der Aktivitätsfeed und Bestätigungen. | | Niemand |
| **Gruppierung der Benachrichtigungen** | Benachrichtigungen im Feed gruppiert. | | Niemand |
| **Prüfer nach Rolle oder Person** | Eine Regel kann benennen, wer bestätigt und wie viele. | | Inhaber |
| **Verkettete Freigaben** | Freigaben, die nacheinander erbeten werden. | | Inhaber |
| **Lösch-Anträge für Buchungen** | Ein Mitglied beantragt, eine vergangene Buchung zu löschen. | Ein Prüfer | Inhaber |
| **Mitglieder-Benachrichtigungen** | Private und Gruppenunterhaltungen. | | Niemand |
| **Nachrichten, überarbeitet** | Posteingangsleiste, Anheften, Stummschalten, Archivieren, Entwürfe. | | Niemand |
| **An die Gastgeber schreiben** | Wer Ihre Seite findet, kann Ihnen schreiben. | Eine veröffentlichte Seite | Inhaber |
| **Erwähnungen in Gruppen**, **Nachrichten weiterleiten**, **Schutz vor Bildschirmaufnahmen** | Zusätze für Nachrichten. | **Mitglieder-Benachrichtigungen** | Niemand |

*Mitgliedschaftsangebote*

| Funktion | Was sie Mitgliedern bringt | Was sie braucht | Wer richtet sie ein |
|---|---|---|---|
| **Leistungen** | Ein Katalog dessen, was man verbrauchen und bezahlen kann. | **Finanzen-Tab** | Abrechnungsadministrator:in |
| **Zubehör-Aufpreise** | Bepreistes Platzzubehör pro halbem Tag. | **Finanzen-Tab** | Abrechnungsadministrator:in |
| **Preisverhandlungen** | Eigene Konditionen für ein Mitglied. | **Finanzen-Tab** | Abrechnungsadministrator:in |
| **Zahlungsbedingungen je Mitglied** | Eigene Zahlungsfristen. | **Rechnungen** | Abrechnungsadministrator:in |
| **Mehrfachkarten** | Vorausbezahlte halbe Tage (Beta). | **Rechnungen**, ein definierter Block | Abrechnungsadministrator:in |

*Abrechnung & Zahlungen*

| Funktion | Was sie Mitgliedern bringt | Was sie braucht | Wer richtet sie ein |
|---|---|---|---|
| **Finanzen-Tab** | Der Tab Finanzen: Kontoauszug, Zahlungen, Ausgaben. | | Niemand |
| **Finanzen in vier Ansichten** | Kontoauszug, Zahlungen, Rechnungen, Dokumente. | **Finanzen-Tab** | Niemand |
| **Mitgliederberichte** | Die Vereinbarung und der monatliche Zahlungsbericht. | **Finanzen-Tab** | Abrechnungsadministrator:in |
| **Rechnungen** | Unveränderliche, signierte Rechnungen (Beta). | **Finanzen-Tab**, rechtliche Identität, Umsatzsteuer, FR oder DE | Abrechnungsadministrator:in |
| **Admins stellen Rechnungen aus** | Administratoren stellen sie auch aus. | **Rechnungen** | Inhaber |
| **Abo-Rechnungen** | Der Beitrag, vor seinem Monat berechnet. | **Rechnungen**, ein Datum | Abrechnungsadministrator:in |
| **Monatsabschluss-Rechnungen** | Nutzung, nach dem Monat berechnet. | **Rechnungen** | Abrechnungsadministrator:in |
| **Rechnungen zusammenfassen** | Mehrere offene Rechnungen als eine. | **Rechnungen** | Abrechnungsadministrator:in |
| **Der Weg einer Rechnung** | Wo jede Rechnung steht. | **Rechnungen** | Niemand |
| **Rechnungsassistent** | Ein geführter Monatsabschluss. | **Rechnungen** | Abrechnungsadministrator:in |
| **Nummernkreise** | Nummerierung pro Journal. | **Rechnungen** | Abrechnungsadministrator:in |
| **Online-Zahlungen** | Online bezahlen (Beta). | **Finanzen-Tab**, ein Zahlungsanbieter | Inhaber |
| **Mahnwesen** | Mahnstufen und Schreiben. | **Rechnungen**, Regeln | Abrechnungsadministrator:in |
| **Automatische Zahlungserinnerungen** | Erinnerungen, die sich selbst versenden. | **Mahnwesen** | Abrechnungsadministrator:in |
| **Vorräte aus Ausgaben** | Eingekaufte Vorräte werden zu Leistungen. | **Leistungen** | Abrechnungsadministrator:in |
| **Geplante Ausgaben** | Wiederkehrende Kosten, eingeplant. | **Finanzen-Tab** | Abrechnungsadministrator:in |
| **Gemeinsame Ausgaben** | Kosten, die unter Mitgliedern geteilt werden. | **Rechnungen** | Abrechnungsadministrator:in |
| **Umlage-Assistent** | Eine geführte Aufteilung einer gemeinsamen Ausgabe. | **Gemeinsame Ausgaben** | Abrechnungsadministrator:in |
| **Buchführung** | Wer die offiziellen Bücher führt. | **Rechnungen** | Abrechnungsadministrator:in |
| **USt-Verwaltung** | Umsatzsteuersätze und Auswahllisten (Beta). | **Rechnungen**, Umsatzsteuerregelung | Abrechnungsadministrator:in |
| **USt-Voranmeldungen** | Die periodische Erklärung. | **USt-Verwaltung** | Abrechnungsadministrator:in |
| **USt-Gruppen**, **USt-Satzversionen**, **USt nach Kunde** | Feinere Umsatzsteuerbehandlung. | **USt-Verwaltung** | Abrechnungsadministrator:in |

*Dokumente und Informationen, Betrieb, Integrationen*

| Funktion | Was sie Mitgliedern bringt | Was sie braucht | Wer richtet sie ein |
|---|---|---|---|
| **Dokumentbibliothek** | Satzung, Protokolle, Anleitungen, je Rolle. | | Inhaber |
| **PDF-Export** | Die Monatsrechnung als PDF. | | Niemand |
| **Rechnungs-PDF-Vorlage** | Ihre Texte auf der Rechnung. | **Rechnungen** | Inhaber |
| **Berichtsdesigner**, **Positionierte Berichtslayouts**, **Berichtstexte** | Gestaltete Berichte. | **Rechnungs-PDF-Vorlage** | Inhaber |
| **Verbrauchsbericht** | Ein Monatsbrief darüber, was genutzt wurde. | **Nutzungssätze** | Abrechnungsadministrator:in |
| **MwSt-Bericht** | Jede steuerpflichtige Zeile, mit CSV. | **USt-Voranmeldungen** | Abrechnungsadministrator:in |
| **Datenzugriffsprotokoll** | Mitglieder sehen, wer ihre Finanzen angesehen hat. | **Finanzen-Tab** | Niemand |
| **Datenexport (Excel)** | Der Inhaber exportiert die Daten als Arbeitsmappe (Beta). | Die Berechtigung **Buchhaltung und Daten exportieren** | Inhaber |
| **Export & Löschung** | Ein Mitglied exportiert und löscht seine eigenen Daten. | | Niemand |
| **Aufnahmemodus** | Ersetzt auf dem Bildschirm echte Personen durch erfundene. | | Inhaber |
| **Umgebungspaare**, **Ausrollungen** | Eine Testseite und eine echte Seite, mit Ausrollung. | | Inhaber |
| **Konfiguration in der Raumdatei** | Die gesamte Konfiguration reist in der Raumdatei mit. | **Datenexport (Excel)** | Inhaber |
| **Instanz-Assistent** | Einen neuen Server aus der App erstellen. | | Betreiber:in |
| **Was auf Sie wartet** | Eine geordnete Liste dessen, was auf Sie wartet. | | Niemand |
| **Aufgabenrekorder** | Die Schritte einer Aufgabe aufzeichnen und wiedergeben. | | Niemand |
| **Push-Benachrichtigungen** | Ausstehende Bestätigungen auf dem Telefon. | Der Push-Dienst der Installation | Betreiber:in |
| **WhatsApp-Integration** | Ein Chat mit einem Mitglied mit einem Tipp, der Gruppenlink. | **Mitgliederverzeichnis** | Inhaber |
| **E-Rechnungszustellung an Kunden** | Versand an die eigene Plattform des Kunden (Beta). | **Rechnungen**, ein Konto | Abrechnungsadministrator:in |
| **MCP-Schnittstelle** | Ein Assistent kann angebunden werden. | Eine Freigabe je Person, von der Installation genehmigt | Inhaber, dann Betreiber:in |

**Gut zu wissen**

- Die Namen sind die der Liste **Schalter**. Dort steht auch die Stufe Kern oder Plattform jeder Funktion.
- Einige Funktionen sind hier nicht aufgeführt. Komfortfunktionen (Hilfehinweise, Animationen, Navigationsstil, regionale Formate) haben keine Tabellenzeile: Sie funktionieren, sobald sie an sind.

**Siehe auch:** [Wer was tut](help:setup.before.who) · [Funktionen ein- und ausschalten](help:user.features.processes)

## Personen, Rollen und Entscheidungen

Ein Space besteht aus seinen Menschen. Bevor Sie den ersten einladen, entscheiden Sie drei Dinge: wer was darf, wie jemand hineinkommt und welche Handlungen eine zweite Person brauchen, die zustimmt. Sie sind schnell festgelegt und mühsam zu reparieren, sobald vierzig Personen sich darauf verlassen.

In diesem Kapitel:
- [Wer in einer echten Organisation was tut](help:setup.people.organisation)
- [Die Rollenmatrix: so wenig Rechte wie nötig](help:setup.people.matrix)
- [Mitinhaber: mehr als eine Person, die handeln kann](help:setup.people.coowner)
- [Wie Personen beitreten](help:setup.people.join)
- [Die Einladungsnachricht, Sprache für Sprache](help:setup.people.invitation)
- [Verwaltete Profile](help:setup.people.managed)
- [Freigabe: woraus eine Regel besteht](help:setup.people.validation)
- [Drei Vorlagen zum Kopieren](help:setup.people.presets)
- [Anfragen vermeiden, die ewig warten](help:setup.people.stuck)
- [Die erste Woche Ihrer Mitglieder](help:setup.people.first-week)

Das durchgehende Beispiel ist das *Atelier du Marché*. Stellen Sie sich vor, ein Verein führt es: Ada ist die Präsidentin, Chiara die Schriftführerin, Bruno der Schatzmeister. Jeder Schritt unten wird an diesem Space gezeigt.

### Wer in einer echten Organisation was tut

**Zielgruppe:** Inhaber · Mitinhaber

Sie möchten die Personen Ihrer Organisation den Rollen zuordnen, die DesKilo kennt, damit niemand mehr hält, als seine Aufgabe verlangt.

![](assets/help/images/setup-people-members.de.b8fa17aa9.jpg)

*Die vier Grundrollen*

| Rolle | Wofür sie da ist | Im Verein |
|---|---|---|
| **Inhaber** | Die Person, die für den Space einsteht und jede Berechtigung hat. Nur ein Inhaber kann die Inhaberschaft erteilen. | Ada, die Präsidentin. |
| **Mitinhaber** | Ein zweiter Schlüssel. Hat standardmäßig jede Berechtigung und kann übernehmen, wenn der Inhaber geht. | Die Vizepräsidentin, falls der Vorstand eine hat. |
| **Administrator** | Führt den Alltag: Mitglieder, Buchungen für andere, den Kiosk, Dokumente, Leistungen. Hat, was die Matrix gibt, und nicht mehr. | Chiara, die Schriftführerin. |
| **Benutzer** | Die Person, die den Space nutzt. Hat nur die Alltagsberechtigungen, die Sie geben. | Bruno, ein Mitglied wie die anderen. |

Jede Person hat genau eine Grundrolle. Eine Rolle, die der Space selbst festlegt, etwa *Gastgeber* oder *Buchhaltung*, kommt darauf und nimmt nie etwas weg.

*Ein Schatzmeister, ohne Administrator zu sein*

Bruno führt die Bücher, soll aber den Grundriss nicht bearbeiten und keine neuen Mitglieder freigeben. Geben Sie ihm die Grundrolle **Benutzer** und fügen Sie eine eigene Rolle hinzu, zum Beispiel *Buchhaltung*, mit vier Berechtigungen: **Workspace-Finanzen einsehen**, **Rechnungen ausstellen & Zahlungen zuordnen**, **Buchhaltung und Daten exportieren** und **Kennzahlen des Arbeitsbereichs lesen**. Nicht mehr. Eine solche Rolle ist nicht eingebaut; Sie legen sie mit den folgenden Schritten an.

![](assets/help/images/setup-people-roles-space.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Rollen dieses Bereichs](app:/settings/roles-of-this-space) und tippen Sie auf **Rolle hinzufügen**. Siehe [Rollen dieses Bereichs](help:user.roles.space).
2. Geben Sie der Rolle einen Namen, wählen Sie **Was sie ergänzt** und tippen Sie auf **Rolle speichern**.
3. Öffnen Sie die Person unter [Mitglieder & Tarife](app:/members), suchen Sie **Rollen** und tippen Sie auf **Rolle hinzufügen**.

**Gut zu wissen**

- **Rollen dieses Bereichs** ist eine eigene Funktion und in einem neuen Space aus. Schalten Sie sie unter [Funktionen](app:/features) ein.
- Niemand kann sich selbst eine Rolle geben. Eine Rolle zu geben braucht **Rollen & Berechtigungen verwalten**, und nur ein Inhaber kann eine Rolle geben, die das enthält.
- Eine Rolle, die der Space festlegt, gilt sofort und wird festgehalten. Nur wenn jemand zum Administrator gemacht wird oder es nicht mehr ist, greift die Freigaberegel **Rollenwechsel**.

**Ergebnis** Jede Person des Vorstands hat die Berechtigungen ihrer Aufgabe, und der Inhaber bleibt der Einzige, der das ändern kann.

**Siehe auch:** [Die Rollenmatrix](help:user.roles.matrix)

### Die Rollenmatrix: so wenig Rechte wie nötig

**Zielgruppe:** Inhaber · Mitinhaber

Sie möchten, dass jede Rolle hat, was sie braucht, und sonst nichts. Das ist das Prinzip der geringsten Rechte: klein beginnen, hinzufügen, wenn jemand fragt, denn eine einmal gegebene Berechtigung nimmt man selten ohne Verstimmung zurück.

![](assets/help/images/setup-people-roles-matrix.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Rollen](app:/roles). Es gibt eine Karte pro Rolle: **Inhaber**, **Mitinhaber**, **Administrator** (der Inhaber kann sie umbenennen) und **Benutzer**.
2. Lesen Sie zuerst die Karte **Administrator**. Sie zeigt, was ein Administrator heute in Ihrem Space hat.
3. Entfernen Sie den Haken bei dem, was Sie nicht abgeben möchten. Setzen Sie die Alltagsberechtigungen, die die Karte **Benutzer** braucht (siehe unten).

*Was ein Administrator standardmäßig hat*

| Gruppe | Berechtigungen |
|---|---|
| Personen | **Mitglieder verwalten**, **Persönliche Daten der Mitglieder lesen** |
| Buchungen und der Ort | **Reservierungen anderer verwalten**, **Kiosk und Badges bedienen**, **Standorte verwalten und den Grundriss bearbeiten** |
| Geld, lesen und genehmigen | **Workspace-Finanzen einsehen**, **Ausgaben genehmigen**, **Services & Pakete verwalten**, **Geschäftsvereinbarungen einsehen**, **Geschäftsvereinbarungen verwalten**, **Änderung der Zahlungsbedingungen beantragen**, **Buchhaltung und Daten exportieren** |
| Die Kasse | **Kassen gestalten**, **Preis an der Kasse ändern**, **Rabatt über der Grenze an der Kasse freigeben** |
| Kurse | **Teilnehmerlisten der Kurse sehen**, **Anwesenheit in Kursen erfassen** |
| Dokumente und Kennzahlen | **Dokumentbibliothek verwalten**, **Kennzahlen des Arbeitsbereichs lesen** |
| Zwei Seiten eines Spaces | **In die Entwicklung ausrollen**, **Den Produktionsraum betreten** |

Ein Administrator hat nicht **Rollen & Berechtigungen verwalten**, **Validierungsregeln konfigurieren**, **Workspace-Einstellungen bearbeiten**, **Tarife und Abrechnungsregeln verwalten**, **Dokumente gestalten**, **Integrationen verwalten**, **Konfiguration verwalten** oder **In die Produktion ausrollen**. Eine Mit-Inhaberin hat alle, bis Sie einige abwählen. Der Inhaber hat sie immer alle.

> **Achtung** In einem neuen Space ist die Karte **Benutzer** leer. Die sechs Alltagsberechtigungen (**Den Messenger nutzen**, **Buchen und Reservierungen nutzen**, **Den Kalender sehen**, **Das Mitgliederverzeichnis sehen**, **Das eigene Konto und die eigenen Rechnungen sehen**, **Die geteilten Dokumente sehen**) gelten nur über die Matrix oder eine Rolle. Solange Sie sie nicht angehakt haben, kann ein beitretendes Mitglied den Plan nicht öffnen. Die Demo zeigt sie schon angehakt, was das verdeckt. **Einrichtung dieses Workspace** zeigt **Was Mitglieder dürfen** als **Nötig für eine erste Buchung**, bis die Karte **Benutzer** **Buchen und Reservierungen nutzen** hält; die fünf anderen prüft sie nicht. Haken Sie sie bei der Karte **Benutzer** an, und bei der Karte **Administrator**, wenn auch Administratoren buchen, und testen Sie dann mit einem zweiten Konto.

**Gut zu wissen**

- Standardmäßig kann ein Administrator alle Finanzen und die persönlichen Daten jedes Mitglieds lesen. Sind Ihre Administratoren Ehrenamtliche, überlegen Sie, ob sie das sollen.
- **Admins stellen Rechnungen aus** (eine Funktion, standardmäßig aus, unter **Rechnungen**) gibt Administratoren **Rechnungen ausstellen & Zahlungen zuordnen**, was auch immer die Matrix sagt. Besser ist der Haken in der Matrix oder eine eigene Rolle, was genauer ist.
- Entfernen Sie eine Berechtigung, verschwindet sie überall zugleich; der Server prüft sie, nicht nur das Menü.
- Jede Änderung der Matrix wird als Ereignis festgehalten. Die Funktion **Rollenverwaltung** zeigt nur den Bildschirm; ist sie aus, gilt die gespeicherte Matrix weiter, Sie können sie nur nicht bearbeiten.

**Ergebnis** Eine Matrix, die Sie pro Rolle in einem Satz erklären können.

**Siehe auch:** [Die Rollenmatrix](help:user.roles.matrix) · [Wer was tut](help:setup.before.who)

### Mitinhaber: mehr als eine Person, die handeln kann

**Zielgruppe:** Inhaber · Mitinhaber

Sie möchten, dass der Space weiterläuft, wenn Sie krank, verreist oder fort sind. Jeder Space braucht mehr als eine Person, die handeln kann. Standardmäßig haben nur Inhaber und Mitinhaber die Berechtigungen, die Funktionen, Rollen, Freigaberegeln und die Workspace-ID ändern, und nur ein Inhaber kann einen weiteren Inhaber machen.

![](assets/help/images/setup-people-coowner.de.b8fa17aa9.jpg)

*Die zwei Arten*

| Art | Was sie bewirkt | Wählen Sie sie, wenn … |
|---|---|---|
| *Aktiver Mitinhaber* | Hat jetzt die Berechtigungen des Inhabers und übernimmt, wenn der Inhaber geht. | Sie die Arbeit teilen: die Vizepräsidentin, ein Partner. |
| **Nachfolge** | Wartet. Wird Inhaber, wenn Sie sie befördern oder wenn Sie gehen. | Sie nur einen Erben möchten. |

**Schritte**

1. Schalten Sie die Funktion **Mitinhaber** unter [Funktionen](app:/features) ein. In einem neuen Space ist sie aus.
2. Öffnen Sie die Person unter [Mitglieder & Tarife](app:/members), gehen Sie zu **Verwalten** und tippen Sie auf **Mit-Inhaberschaft**.
3. Wählen Sie den aktiven Mitinhaber oder **Nachfolge**. Um sofort zu übergeben, wählen Sie **Jetzt zum Inhaber machen**.

**Gut zu wissen**

- Geht der letzte Inhaber, wird die geeignetste Mit-Inhaberin von selbst Inhaber, eine aktive vor einer Nachfolgerin.
- Zwei Administratoren sind nicht dasselbe: Ein Administrator hat nur, was die Matrix gibt, und kann die Inhaberschaft nie weitergeben.
- Eine Regel mit **Inhaber muss immer validieren** verlangt einen Inhaber. Prüfen Sie auf Ihrer Testseite, dass Ihre Mit-Inhaberin weiterhin so entscheiden kann, wie Sie erwarten.

**Ergebnis** Der Space hat eine zweite Person, die handeln kann.

**Siehe auch:** [Mit-Inhaberinnen](help:user.roles.co-owners) · [Mit-Inhaberschaft](help:user.members.co-ownership)

### Wie Personen beitreten

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten wählen, wie Personen zu Ihrem Space kommen und wer sie hereinlässt. Es gibt vier Wege, und jeder endet am selben Punkt: Eine Person bittet um Beitritt, und jemand entscheidet.

![](assets/help/images/setup-people-workspace-code.de.b8fa17aa9.jpg)

| Weg | Was die Person erhält | Was sie wird |
|---|---|---|
| Die Workspace-ID | Ein kurzes Wort, in der App einzutippen. | Mitglied, nach Freigabe. |
| Der QR-Code | Dieselbe ID als Bild zum Drucken oder Aushängen (**Als PNG teilen**). | Mitglied, nach Freigabe. |
| Eine Einladungsnachricht | Ein Text mit persönlichem Code, für eine Person gültig, in der Sprache Ihrer Wahl. | Die Rolle, die Sie anbieten, nach Freigabe. |
| Ein Administratorcode | Ein Code für eine Person aus dem Tab **Einladung als Administrator:in**. | Einmalig Administrator. |

**Schritte**

1. Öffnen Sie [Workspace-ID & QR](app:/workspace-code). Wählen Sie mit **Workspace-ID ändern** eine ID, die man sich merken kann: 4 bis 20 Buchstaben oder Ziffern, in ganz DesKilo eindeutig.
2. Tippen Sie für eine namentlich bekannte Person auf **Jemanden einladen**. Tragen Sie den Namen ein, haken Sie **Rollen bei der Ankunft** an, wenn sie eine Rolle bekommen soll, wählen Sie die **Sprache der Nachricht** und senden Sie.
3. Bittet jemand um Beitritt, steht in seiner Zeile unter [Mitglieder & Tarife](app:/members) **Ausstehend**. Öffnen Sie sie und wählen Sie **Mitgliedschaft bestätigen** oder **Mitgliedschaft ablehnen**.

**Gut zu wissen**

- Niemand kommt ohne Entscheidung hinein. Bis sie getroffen ist, sieht die neue Person einen Wartebildschirm und sonst nichts.
- Die Entscheidung folgt der Regel für **Neues Mitglied** unter [Freigaberegeln](app:/validation): Standardmäßig genügt ein Inhaber oder Administrator; verlangen Sie zwei, bleibt die Person nach der ersten Freigabe ausstehend.
- Ändern Sie die Workspace-ID, funktioniert die alte nicht mehr. Drucken Sie den QR-Code neu.
- Es gibt keine Einladung als Inhaber. Die Inhaberschaft wird unter **Mitglieder & Tarife** erteilt.

**Ergebnis** Personen finden Sie, und Sie entscheiden, wer bleibt.

**Siehe auch:** [Die Workspace-ID](help:user.workspace.code) · [Einem Workspace beitreten](help:user.start.join) · [Ausstehende und pausierte Mitglieder](help:user.members.pending)

### Die Einladungsnachricht, Sprache für Sprache

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten eine Einladung, die nach Ihrem Space klingt, in der Sprache der Person, die sie erhält. Jede Sprache hat ihren eigenen Text; die, die Sie nicht schreiben, fällt auf die eingebaute Nachricht zurück.

![](assets/help/images/setup-people-invite.de.b8fa17aa9.jpg)

![](assets/help/images/setup-people-invitation-message--message.de.b254ff59b.jpg)

**Schritte**

1. Öffnen Sie [Workspace](app:/workspace-settings?section=community) und gehen Sie zu **Gemeinschaft und Einladungen**.
2. Wählen Sie unter **Sprache der Nachricht** die Sprache, für die Sie schreiben. Die Zeile öffnet sich mit der Sprache Ihres Arbeitsbereichs.
3. Schreiben Sie den Text. Tippen Sie auf einen Platzhalter, um ihn an der Cursorposition einzufügen. Die Grenze liegt bei 2000 Zeichen.
4. Wiederholen Sie das für jede Sprache, die Ihre Mitglieder nutzen, und tippen Sie dann auf **Speichern**.

*Die Platzhalter*

| Platzhalter | Wird gefüllt mit |
|---|---|
| `{firstName}` `{lastName}` `{phone}` | Dem, was Sie unter **Jemanden einladen** eingetippt haben. Leer, wenn Sie nichts eingetippt haben. |
| `{workspaceName}` | Dem Namen Ihres Spaces. |
| `{workspaceId}` | Dem persönlichen Einladungscode dieser Nachricht (nicht der öffentlichen Workspace-ID). |
| `{inviteLink}` | Einem Link, der die App auf dem richtigen Server mit ausgefülltem Code öffnet. |
| `{downloadUrl}` | Der Store-Seite der App. |
| `{role}` | Der Rolle, die die Einladung anbietet, in der Sprache der Nachricht. |

**Gut zu wissen**

- Lassen Sie das Feld leer, schreibt die App ihre eigene Nachricht in dieser Sprache. Sie erklärt die Schritte: herunterladen, Konto anlegen, mit dem Code beitreten.
- Fügen Sie keinen Code und keinen Link selbst ein. Jeder Versand erzeugt seinen eigenen Code, für eine Person gültig.
- Ein falsch geschriebener Platzhalter bleibt im gesendeten Text sichtbar: Lesen Sie die Vorschau, bevor Sie senden.
- Die eingebaute Nachricht sagt der Person, dass der Code nur einmal verwendbar und 14 Tage gültig ist.

**Ergebnis** Eine Einladung, der Ihre Mitglieder folgen können, ohne Sie zu fragen.

**Siehe auch:** [Einladungsnachricht](help:user.workspace.settings.invitation-message) · [Jemanden per Nachricht einladen](help:user.workspace.code.invite)

### Verwaltete Profile

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten für jemanden buchen, abrechnen und verwalten, der noch kein Konto hat: einen Besucher, ein älteres Mitglied, eine Person, die Papier bevorzugt.

**Schritte**

1. Schalten Sie **Verwaltete Profile** unter [Funktionen](app:/features) ein.
2. Tippen Sie unter [Mitglieder & Tarife](app:/members) auf **Verwaltetes Profil anlegen** und füllen Sie die Identität aus. In einem Bereich mit buchbaren Plätzen sagt **Tarif**, womit die Person beginnt: **Kein Tarif**, solange Sie keine Stufe mit ihrem Monatspreis wählen.
3. Ist die Person so weit, öffnen Sie ihre Seite und wählen **An die Person übergeben**. Das erzeugt einen persönlichen, an das Profil gebundenen Code.

**Gut zu wissen**

- Wer den Code einlöst, übernimmt das Profil mit seinen Buchungen, Rechnungen und seinem Abo, sobald Sie die Mitgliedschaft bestätigen.
- Nehmen Sie die Übergabe mit **Übergabe zurückziehen** zurück, wenn der Code noch nicht benutzt wurde.

**Siehe auch:** [Ein verwaltetes Profil anlegen](help:user.members.managed)

### Freigabe: woraus eine Regel besteht

**Zielgruppe:** Inhaber

Sie möchten Handlung für Handlung wählen, ob eine zweite Person zustimmen muss. Ein Freigabebereich ist eine Art von Handlung mit eigener Regel: *eine Zahlung*, *eine Ausgabe*, *ein neues Mitglied*, *eine Buchungslöschung*. Unter **Freigaberegeln** stehen die Bereiche in drei Gruppen.

![](assets/help/images/setup-people-validation-overview.de.b8fa17aa9.jpg)

| Gruppe | Bereiche, in einfachen Worten | Während sie wartet |
|---|---|---|
| **Finanzen** | Eine Zahlung, eine Ausgabe, eine Leistung, eine Rechnung, die ihrer Zahlung zugeordnet wird, eine ausgestellte oder stornierte Rechnung, eine Erstattung, eine Abschreibung, eine Preisvereinbarung, eine gemeinsame Ausgabe, eine geplante Ausgabe, eine Änderung der Zahlungsbedingungen, ein vorzeitiger Austritt, ein entfernter Nutzungssatz | Der Betrag zählt auf keinem Kontoauszug. |
| **Buchungen** | **Zusätzliche Halbtage**, um die ein Mitglied bittet, **Ganzraum-Reservierungen**, eine Buchung, die ein Administrator für ein Mitglied macht, eine **Buchungslöschung**, ein **Verspätetes Einchecken in einen Kurs** nach Schließen der Anwesenheit, eine **Vertretung für eine Einheit**, um die eine leitende Person bittet | Der Platz bleibt, wie er war. |
| **Personen und Rollen** | **Neues Mitglied**, ein Rollenwechsel, eine Statusänderung, eine Abo-Änderung, eine Änderung der Berechtigungsmatrix | Die Person behält den Zugang, den sie jetzt hat. |

Jeder Bereich beginnt mit **Erbt den Standard**: eine Freigabe durch einen beliebigen Administrator oder Inhaber. Die **Standardregel** ist die Regel, die alle anderen erben. Ein Bereich, den Sie öffnen und speichern, wird **Angepasst**.

*Die Stellschrauben einer Regel*

| Einstellung | Was sie bedeutet | Braucht |
|---|---|---|
| **Erforderliche Validierungen** | Wie viele Personen zustimmen müssen. | |
| **Wer prüft** | **Admins**, **Benannte Personen** oder **Alle Mitglieder**. Der Inhaber darf immer. | **Prüfer nach Rolle oder Person**: Ohne sie wird die Auswahl nicht angezeigt, und Administratoren validieren. Prüfen Sie nach dem Ausschalten noch einmal die Regeln, die **Benannte Personen** nannten |
| **Admins dürfen validieren** | Aus: nur Inhaber validieren. | |
| **Inhaber muss immer validieren** | Eine der Zustimmungen muss von einem Inhaber kommen. | |
| **Die Inhaberschaft darf das Eigene freigeben** | Die eigene Anfrage des Inhabers bleibt nicht auf jemand anderen wartend liegen. Ein Administrator bekommt das nie. | **Verkettete Freigaben** |
| **Nacheinander** | Die zweite Person wird gefragt, sobald die erste zugestimmt hat. | **Verkettete Freigaben** |
| **Nur über diesem Betrag** | Darunter gilt die Handlung sofort. Der Betrag steht in der Währung des Raums. Nur Finanzbereiche. | **Verkettete Freigaben** |
| **Admins löschen ohne Validierung** / **Inhaber löschen ohne Validierung** | Ihre eigene **Buchungslöschung** erledigt sich selbst und bleibt als automatisch validiert markiert. Standardmäßig aus. | |

![](assets/help/images/setup-people-validation-sheet.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Freigaberegeln](app:/validation). Tippen Sie auf **Standardregel** und entscheiden Sie, was alles andere erbt.
2. Tippen Sie auf einen Bereich, stellen Sie die Schrauben ein und tippen Sie auf **Speichern**.
3. Halten Sie die Ausnahmen gering. Jede Ausnahme ist eine Sache mehr, die Sie im Kopf behalten müssen, wenn jemand fragt: „Warum wartet das?“

**Gut zu wissen**

- Niemand validiert die eigene Handlung. Sie wartet auf jemand anderen, es sei denn, die Ausnahme für den Inhaber ist eingeschaltet oder der Inhaber kann als Einziger entscheiden. Dann entscheidet er, und das wird festgehalten.
- Jede Entscheidung wird festgehalten: wer, wann, wozu.
- Eine Anfrage, die niemand beantwortet, verfällt nach sieben Tagen, beim nächsten Öffnen von Ereignisse durch irgendjemanden aufgeräumt. Eine Handlung, die ein Administrator für ein Mitglied vornahm, wird stattdessen automatisch bestätigt.

**Siehe auch:** [Freigaberegeln, Bereich für Bereich](help:user.validation.overview) · [Wer validieren darf](help:user.validation.who-may) · [Automatisch validieren](help:user.validation.auto-validate-admin)

### Drei Vorlagen zum Kopieren

**Zielgruppe:** Inhaber

Sie möchten einen Regelsatz, den Sie heute kopieren und später verfeinern können. Wählen Sie einen; jeder stützt sich auf den Standardkreis, Inhaber und Administratoren, es ist also keine zusätzliche Funktion nötig.

| Vorlage | Wählen Sie sie, wenn … | Was Sie einstellen | Benötigte Prüfer |
|---|---|---|---|
| *Offener Beitritt* | Sie die Menschen kennen, die Ihren Code scannen werden. | Nichts. Jeder Bereich erbt den Standard: eine Freigabe durch einen beliebigen Inhaber oder Administrator. Ein Beitritt ist trotzdem nie automatisch. | 1 (Sie) |
| *Beitritte freigeben* | Ein Vorstand entscheidet, wer hereinkommt. | **Neues Mitglied**: **Erforderliche Validierungen** 2, **Inhaber muss immer validieren** an. | 2: ein Inhaber und ein Administrator |
| *Beitritte und Buchungen freigeben* | Plätze oder ganze Räume knapp sind oder Buchungslöschungen einen Zeugen brauchen. | *Beitritte freigeben*, dazu bei **Ganzraum-Reservierungen**, **Zusätzliche Halbtage** und **Buchungslöschung**: **Erforderliche Validierungen** 1. | Mindestens 2, bequem 3 |

Im Verein: Ada ist Inhaberin, Chiara Administratorin. Mit *Beitritte freigeben* bestätigen Ada und Chiara jede neue Person gemeinsam. Mit der dritten Vorlage ist ein ganzer Raum, den Bruno bucht, für ihn sofort blockiert, aber Ada oder Chiara können ihn noch ablehnen, und eine Löschung, die Chiara beantragt, entscheidet Ada, nicht Chiara.

**Schritte**

1. Öffnen Sie [Freigaberegeln](app:/validation).
2. Tippen Sie auf **Neues Mitglied**, stellen Sie ein, was die Tabelle sagt, und tippen Sie auf **Speichern**.
3. Wiederholen Sie das für die dritte Vorlage bei den anderen drei Bereichen.
4. Öffnen Sie **Mitglieder & Tarife** und zählen Sie Ihre aktiven Inhaber und Administratoren. Es müssen mindestens so viele sein wie in der letzten Spalte.

**Gut zu wissen**

- Eine gewöhnliche Buchung eines Mitglieds wird durch diese Vorlagen nie zur Freigabe zurückgehalten. Es warten ein ganzer Raum, zusätzliche Halbtage, eine Löschung und der Beitritt.
- Eine Vorlage ist ein Ausgangspunkt. Erhöhen Sie eine Zahl erst, wenn Sie genug Personen haben, die antworten.

**Siehe auch:** [Erforderliche Validierungen](help:user.validation.required-count) · [Ein Inhaber ist erforderlich](help:user.validation.owner-required)

### Anfragen vermeiden, die ewig warten

**Zielgruppe:** Inhaber · Mitinhaber

Sie möchten sicher sein, dass jede Anfrage, für die Sie eine Regel anlegen, beantwortet werden kann. Eine Regel, die mehr Prüfer braucht, als es gibt, wird nicht überall abgelehnt: Die Anfrage wird angelegt, niemand kann sie abschließen, und sie verfällt nach sieben Tagen.

> **Achtung** Der Editor zählt einen zusätzlichen Prüfer für die betroffene Person und lässt Sie daher **Erforderliche Validierungen** um eins über den Personen speichern, die Sie haben. Diese zusätzliche Zustimmung gibt es nur bei einer Buchung, die ein Administrator für ein Mitglied gemacht hat, und bei einigen Zahlungen. Bei einem Beitritt oder einer Finanzanfrage gibt es sie nicht. Verlassen Sie sich nicht darauf, dass der Editor für Sie zählt.

*Zählen Sie, bevor Sie verlangen*

| Sie verlangen | Sie brauchen, außer der Person, die fragt |
|---|---|
| 1 | Einen aktiven Inhaber oder Administrator |
| 2 | Zwei aktive Inhaber oder Administratoren |
| 2 mit **Inhaber muss immer validieren** | Einen Inhaber und eine weitere Person |
| Eine Liste **Benannte Personen** | Jede Person darauf muss aktiv sein; ein neuer Administrator wird nicht automatisch hinzugefügt |

*So prüfen Sie es*

1. Öffnen Sie [Freigaberegeln](app:/validation) und lesen Sie jede angepasste Karte: „Alle Admins — beliebige 2“ bedeutet zwei Personen.
2. Öffnen Sie [Mitglieder & Tarife](app:/members). Zählen Sie die aktiven Inhaber und Administratoren. Pausierte und ausgetretene Personen zählen nicht.
3. Öffnen Sie **Einrichtung dieses Workspace** unter [Workspace](app:/workspace-settings?section=business). Der Bereich **Rollen und wer Anfragen bestätigt** sagt „Eine Regel verlangt mehr Prüfer, als dieser Bereich hat“, wenn zu wenige gezählt werden. Der Bereich wird dann erforderlich, gleich welche Art von Anfrage, und [Was auf Sie wartet](help:user.collaborate.attention) meldet ihn.
4. Öffnen Sie [Ereignisse](app:/events). **Zu entscheiden** zeigt, was wartet, und eine Zeile zeigt „1/2 Validierungen“.

**Gut zu wissen**

- Der Editor selbst sagt **Nicht genügend berechtigte Validierer.**, wenn eine Zahl die verfügbaren Personen deutlich übersteigt. Er fängt nicht jeden Fall ab.
- Ein einzelner Inhaber entscheidet die eigene Anfrage, wo die Regel eine Person verlangt: Sie bietet **Selbst entscheiden** an. Eine Regel, die zwei verlangt, bleibt, wie sie ist, und wartet: Fügen Sie einen Administrator hinzu oder verringern Sie die Zahl.
- Einen Administrator zu pausieren oder zu entfernen kann eine Regel unterbesetzt zurücklassen. Zählen Sie nach jeder Änderung des Teams neu.

**Ergebnis** Jede Regel kann von Personen beantwortet werden, die es gibt.

**Siehe auch:** [Erforderliche Validierungen](help:user.validation.required-count) · [Stimmig bleiben](help:setup.consistent.overview)

### Die erste Woche Ihrer Mitglieder

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten, dass Ihre ersten Mitglieder zurechtkommen, ohne Sie zu fragen. Was Sie ihnen in der ersten Woche sagen, entscheidet, wie viel Sie in der zweiten beantworten.

*Bevor Sie jemanden einladen*

1. Melden Sie sich als zweite Person mit einem Testkonto an und treten Sie Ihrem Space bei. Prüfen Sie, dass Sie den Plan öffnen und einen Platz buchen können.
2. Bestätigen Sie dieses Konto als Mitglied, und lassen Sie auch den zweiten Prüfer bestätigen, wenn Sie zwei verlangen.

**Schritte**

1. Senden Sie die Einladungsnachricht. Sie sagt den Personen, wie sie die App herunterladen, ein Konto anlegen und beitreten. Siehe [Einem Workspace beitreten](help:user.start.join).
2. Bestätigen Sie jede neue Person am selben Tag. Wer einen Tag wartet, beginnt mit einem Zweifel.
3. Sagen Sie ihnen die drei ersten Dinge: den Plan und das Buchen ([Einen Platz reservieren](help:user.reserve.book)), das Einchecken ([Ein- und Auschecken](help:user.reserve.check-in)) und wo ihre Anfragen warten ([Ereignisse](help:user.collaborate.events)).
4. Sagen Sie ihnen, was Sie über sie sehen und was sie selbst steuern ([Wer meine Daten sehen kann](help:user.privacy.visibility)).
5. Nennen Sie eine Person, die man fragen kann, und wo: im Messenger oder am Empfang.

**Gut zu wissen**

- Tut ein Administrator etwas für ein Mitglied, bleibt es ausstehend, bis das Mitglied bestätigt. Warnen Sie es, sonst wirkt die erste Buchung, die Sie für jemanden machen, wie ein Fehler. Eine Person ohne Konto kann nicht bestätigen: Eine Buchung, die Sie für sie machen, gilt sofort, und eine Leistung oder Zahlung wird sofort gebucht, außer eine Ihrer Prüfregeln fragt eine andere Person.
- Mitglieder, die keine Push-Benachrichtigungen nutzen, finden trotzdem alles unter **Ereignisse**.
- Beim ersten Besuch von Reservieren zeigt die Karte **Erste Schritte** den Inhabern, was noch fehlt. Mitglieder haben ihre eigenen kurzen Tipps. Siehe [Die Karte „Erste Schritte“ und die Tipps](help:user.start.get-started).

**Ergebnis** Personen, die wissen, wie man bucht, wie man eincheckt und wen man fragt.

**Siehe auch:** [Woche 0 bis Woche 4](help:setup.training.overview) · [Wie Mitglieder informiert werden](help:setup.notify.members)

## Geld und Steuern

Für Inhaber und Abrechnungsadministratoren, die entscheiden wollen, wie ein Space bezahlt wird. Dieses Kapitel behandelt die Entscheidungen und ihre Reihenfolge; die einzelnen Klicks stehen im Benutzerhandbuch, und jeder Abschnitt verweist dorthin.

> **Achtung** DesKilo erfasst, berechnet und druckt, was Sie angeben, und prüft, ob die erforderlichen Angaben vorhanden sind. Es bescheinigt weder Ihre Rechnungen noch Ihre umsatzsteuerliche Behandlung noch Ihre Buchführung. Wo dieses Kapitel „fragen Sie Ihren Steuerberater“ sagt, tun Sie das bitte.

In diesem Kapitel:
- Ob Mitglieder überhaupt zahlen und wer die Rechnungen ausstellt
- Wie ein Tarif aufgebaut ist, mit Zahlen aus dem Demo-Space *Atelier du Marché*
- Wie Mitglieder Sie bezahlen
- Ihre rechtliche Identität und die Fragen für Ihren Steuerberater
- Rechnungen von Hand oder automatisch, Mahnungen und Umsatzsteuer im Überblick
- Die Geldentscheidungen, die sich nicht mehr zurücknehmen lassen, und wie Sie gefahrlos üben

### Zuerst entscheiden: Zahlen die Mitglieder, und wer stellt die Rechnungen aus?

**Zielgruppe:** Inhaber

Sie legen fest, wie weit DesKilo in Ihre Finanzen hineinreicht. Alles Weitere in diesem Kapitel folgt aus dieser einen Wahl. Sie lässt sich später leicht ausbauen, aber schwer zurückbauen, sobald Rechnungen existieren.

![](assets/help/images/setup-money-paths.de.b8fa17aa9.jpg)

**Bevor Sie beginnen**

Beantworten Sie zwei Fragen: Zahlen Ihnen die Mitglieder etwas für den Space, und sollen die rechtsgültigen Rechnungen aus DesKilo kommen?

| Weg | Wählen Sie ihn, wenn | Was geschieht |
|---|---|---|
| 1. Kein Geld | Der Space ist kostenlos, oder die Mitglieder sind Freunde, die die Miete außerhalb der App teilen | Sie lassen die Geldfunktionen aus. Mitglieder buchen; niemand wird abgerechnet. |
| 2. Kontoauszüge und Zahlungen, Rechnungen außerhalb | Sie haben schon einen Steuerberater oder ein Rechnungsprogramm, oder Sie arbeiten in einem Land, für das DesKilo keine Rechnungen ausstellen kann | Mitglieder haben einen Monatsauszug, Sie erfassen die eingegangenen Zahlungen und exportieren die Zahlen für Ihren Steuerberater. Die rechtsgültigen Rechnungen entstehen anderswo. |
| 3. Rechnungen von DesKilo | Sie sind in der Europäischen Union, im Vereinigten Königreich, in der Schweiz oder in Kanada und wissen, ob Sie Umsatzsteuer berechnen | DesKilo erzeugt aus den Buchungen signierte, fortlaufend nummerierte Rechnungen, auf denen Ihre rechtliche Identität steht. |

**Schritte**

1. Wählen Sie Ihren Weg aus der Tabelle.
2. Schalten Sie bei Weg 2 oder 3 die benötigten Geldfunktionen unter [Funktionen](help:user.features.switch) ein: **Rechnungen** ist die Grundlage für alles, was ausgestellt wird; die Funktionen darunter (**Abo-Rechnungen**, **Monatsabschluss-Rechnungen**, **Mahnwesen**, **USt-Verwaltung**) kommen einzeln dazu.
3. Fahren Sie bei Weg 3 mit [Ihrer rechtlichen Identität](help:setup.money.identity) fort, und zwar vor der ersten Buchung, nicht danach.

**Gut zu wissen**

- Die App stellt Rechnungen für einen Workspace in einem Mitgliedstaat der **Europäischen Union**, im **Vereinigten Königreich**, in der **Schweiz** oder in **Kanada** aus. In Spanien, Italien, Polen und Rumänien muss zuerst die nationale Rechnungsplattform für Ihren Betrieb geöffnet sein. In jedem anderen Land nehmen Sie Weg 2: Die Kontoauszüge bleiben verfügbar, und Rechnungen stellen Sie außerhalb der App aus.
- Der Server verweigert die Ausstellung, wenn eine Angabe fehlt oder wenn die Behandlung eine ist, die DesKilo nicht abdeckt; die Liste **Vor der Ausstellung bitte ergänzen** nennt den Grund. Grenzüberschreitende Umsätze, Reverse-Charge und Ausfuhren müssen Sie mit Ihrem Steuerberater prüfen und außerhalb der App ausstellen.
- Auch ein Kleinunternehmen, das keine Umsatzsteuer berechnet (§ 19 UStG; in Frankreich „franchise en base“), stellt seine Rechnungen hier aus: Statt der Umsatzsteuer steht der gesetzliche Hinweis darauf.
- Eine Funktion auszuschalten stoppt neue Vorgänge dieser Art; gelöscht wird nichts.
- Sie können dauerhaft bei Weg 2 bleiben. Viele Vereine tun das.

**Ergebnis**

Sie wissen, welcher der drei Wege Ihrer ist und welche Funktionen er braucht.

**Siehe auch:** [Rechnungsstellung im Überblick](help:user.money.invoicing) · [Ganze Prozesse ein- oder ausschalten](help:user.features.processes)

### Einen Tarif entwerfen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie verwandeln die Frage „Was ist ein Platz wert?“ in Zahlen, die DesKilo jeden Monat ohne Ihr Zutun anwendet.

![](assets/help/images/setup-money-bands--bands.de.b8fa17aa9.jpg)

**Bevor Sie beginnen**

Behalten Sie das Modell im Kopf. Es liest sich von links nach rechts, und jeder Schritt speist den nächsten:

1. Abo-Anteil in Prozent: Ein Mitglied hält einen Anteil am Monat: 25, 50, 75 oder 100 %, oder einen Wert, den Sie zulassen.
2. Halbtage-Kontingent: Der Anteil wird zu einer Anzahl Halbtage für den Monat: Zahl der Öffnungstage mal zwei mal Prozentsatz, aufgerundet.
3. Gebührenband: Der Prozentsatz fällt in genau ein Band, das die Monatsgebühr und den Preis für einen zusätzlichen Halbtag festlegt. Ein Band gilt „über seinem Anfang, bis einschließlich seines Endes“, und die Bänder zusammen müssen 0 bis 100 % ohne Lücke abdecken.
4. Regel bei Überschreitung: Ist das Kontingent aufgebraucht, wird jedes Mitglied entweder gesperrt, mit dem Preis für die Überschreitung belastet oder gebeten, ein Paket zu kaufen.
5. Pakete und Leistungen: Ein Tagespaket verkauft zusätzliche Halbtage im Voraus zu einem Preis, den Sie festlegen; Leistungen (ein Kaffee, ein Schließfach, Drucken) werden obendrauf verkauft.

**Schritte**

1. Legen Sie unter **Abo-Stufen** fest, welche Prozentsätze Sie anbieten und ob ein Inhaber einen ausgehandelten Wert eintragen darf (siehe [Abo-Stufen](help:user.money.billing.levels)).
2. Legen Sie unter **Gebührenbänder** pro Bereich eine Zeile an: die Obergrenze, die Monatsgebühr und den Preis bei Überschreitung (siehe [Gebührenbänder](help:user.money.billing.fee-bands)).
3. Bestimmen Sie die Standardregel für Mitglieder, deren Tage aufgebraucht sind: [Wenn die Tage aufgebraucht sind](help:user.members.overage-policy).
4. Ergänzen Sie die [Tagespakete](help:user.money.billing.packages) und [Leistungen](help:user.money.services.overview), die Sie verkaufen.

**Gut zu wissen**

- Die Rechenweise wird auf jedem ausgestellten Dokument eingefroren. Ein geänderter Preis gilt ab dem nächsten Monat, nie für einen bereits abgerechneten.
- Öffnungszeiten und Schließtage bestimmen, wie viele Öffnungstage ein Monat hat, und damit die Größe des Kontingents. Legen Sie sie zuerst fest.
- Ein Mitglied ohne Abo ist für Besucher gedacht, die Zehnerkarten kaufen; sie können nicht nach Verbrauch abgerechnet werden.

**Siehe auch:** [Abrechnung](help:user.money.billing.fee-bands) · [Das Abo eines Mitglieds](help:user.members.subscription)

### Ein durchgerechnetes Beispiel

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie begleiten ein Mitglied durch einen Monat, mit den Zahlen des *Atelier du Marché*, damit Sie Ihre eigenen Zahlen auf dieselbe Weise prüfen können.

![](assets/help/images/setup-money-packages--packages.de.b8fa17aa9.jpg)

**Bevor Sie beginnen**

Der Demo-Space hat drei Gebührenbänder, in Euro und inklusive Umsatzsteuer. Die Zahlen stammen aus der Demo und sind keine Empfehlung.

| Band | Monatsgebühr | Zusätzlicher Halbtag | Halbtage in einem Monat mit 22 Öffnungstagen |
|---|---|---|---|
| bis 25 % | 0,00 | 15,00 | 11 |
| über 25 %, bis 50 % | 150,00 | 8,00 | 22 |
| über 50 %, bis 100 % | 250,00 | 0,00 | 44 (bei 100 %) |

**Schritte**

1. Ein Mitglied hält 50 %. In einem Monat mit 22 Öffnungstagen beträgt das Kontingent 22 × 2 × 50 / 100 = 22 Halbtage.
2. 50 % fallen in das zweite Band (über 25, bis 50): Die Gebühr beträgt 150,00, egal wie viel das Mitglied nutzt.
3. Das Mitglied bucht 24 Halbtage. Zwei liegen über dem Kontingent, je 8,00: macht 16,00.
4. Der Monat kostet 150,00 + 16,00 = 166,00, vor etwaigen Leistungen. In der Demo sind die Preise Bruttopreise: Die 20 % Umsatzsteuer sind enthalten, und der Bildschirm zeigt sie unter jedem Preis an.
5. Vergleichen Sie mit einem Paket: Das 5-Tage-Paket der Demo kostet 40,00 und bringt 10 Halbtage (5 Tage, je zwei Halbtage), also 4,00 pro Halbtag. Gegenüber 8,00 bei Überschreitung lohnt es sich ab dem sechsten zusätzlichen Halbtag im Monat.

**Gut zu wissen**

- Ein Preis von 0,00 bei Überschreitung bedeutet: Zusätzliche Halbtage kosten bei Abrechnung nach Verbrauch nichts.
- Der Kontoauszug, den ein Mitglied sieht, zeigt dieselben Zeilen: Gebühr, enthalten, genutzt, zusätzlich, Überschreitung.
- Preise werden inklusive Umsatzsteuer angezeigt, wenn die Umsatzsteuer aktiv ist; die Steuer wird daraus herausgerechnet.
- Wenn Sie mit einem Mitglied andere Bedingungen vereinbaren, lesen Sie [Preisverhandlung](help:setup.money.negotiation).

**Ergebnis**

Sie können die Rechnung eines Mitglieds aus drei Zahlen vorhersagen: seinem Prozentsatz, den Öffnungstagen und den Buchungen.

**Siehe auch:** [Ihren Kontoauszug lesen](help:user.money.statement) · [Was jede Buchung gekostet hat](help:user.money.usage)

### Preisverhandlung

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten, dass ein Mitglied andere Bedingungen als im Tarif bekommt, und zwar nachvollziehbar.

**Schritte**

1. Schalten Sie die Funktion Preisverhandlung unter [Funktionen](help:user.features.switch) ein.
2. Schlagen Sie auf der Mitgliedsseite Bedingungen vor: eine andere Monatsgebühr, einen anderen Satz bei Überschreitung, einen Nachlass auf Zusatzleistungen, Stückpreise oder einen Belegungsanteil (siehe [Preisverhandlung](help:user.members.negotiation)).
3. Lassen Sie die Validierungsregel für Preisverhandlungen entscheiden, wer sie bestätigt.

**Gut zu wissen**

- Der Tarif bleibt der Standard; ein ausgehandelter Preis gehört zu genau einem Mitglied.
- Ihn sehen das Mitglied, die Inhaber und die Personen mit dem Recht, Geschäftsvereinbarungen einzusehen; jeder Lesezugriff wird protokolliert.
- Legen Sie Ihre Linie fest, bevor Sie anfangen: Eine Ausnahme, die stillschweigend gewährt wird, wird schnell zum Preis, den alle verlangen.

**Siehe auch:** [Ihre ausgehandelten Preise](help:user.money.negotiation)

### Wie Mitglieder Sie bezahlen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie bestimmen, wohin das Geld eines Mitglieds fließt und wie viel Arbeit DesKilo Ihnen dabei abnimmt.

![](assets/help/images/setup-money-payment-instructions.de.b8fa17aa9.jpg)

**Schritte**

1. Beginnen Sie mit dem kostenlosen Weg: Tragen Sie die [Zahlungsanweisungen](help:user.money.payments.methods) ein, also Ihre IBAN und Bankverbindung sowie, was Sie akzeptieren, PayPal.me, Wero, Lydia oder Wise, dazu einen Hinweis zum Verwendungszweck. Eine vertippte IBAN, BIC, QR-IBAN oder Bankleitzahl wird unter ihrem Feld abgelehnt, mit dem, was nicht stimmt, bevor etwas gespeichert wird.
2. Mitglieder sehen diese Angaben auf einem unbezahlten Kontoauszug. Wenn eine Zahlung auf Ihrem Konto eingeht, [erfassen](help:user.money.payments.record) Sie oder ein Abrechnungsadministrator sie.
3. Nur wenn Mitglieder in der App bezahlen sollen, verbinden Sie unter [Online-Zahlungen](help:user.money.payments.provider) einen Anbieter: PayPal, Stripe oder Mollie. Dafür brauchen Sie die Funktion **Online-Zahlungen** und ein eigenes Konto beim Anbieter.

**Gut zu wissen**

- DesKilo erfasst Zahlungen; auf dem manuellen Weg bewegt es nie Geld.
- Ein Anbieter berechnet eigene Gebühren und erhält die Schlüssel Ihres Kontos (das Blatt für die Zugangsdaten erklärt, wie sie eingegeben werden).
- Ist **Online-Zahlungen** aus, wird eine neue Online-Zahlung abgelehnt; eine bereits offene kann noch abgeschlossen werden.
- Ein Space, der aus einer Vorlage entsteht, übernimmt keine Zahlungsangaben: Tragen Sie sie in jedem Space ein. Ein Konfigurationsexport enthält sie dagegen.

**Siehe auch:** [Bezahlen, was Sie schulden](help:user.money.payments) · [Zugangsdaten des Anbieters](help:user.money.payments.credentials)

### Ihre rechtliche Identität, und was Sie Ihren Steuerberater fragen

**Zielgruppe:** Inhaber

Sie teilen DesKilo mit, wer verkauft, damit jede Rechnung Sie korrekt benennt. Das ist der Teil, den Sie mit einem Fachmann klären sollten.

![](assets/help/images/setup-money-legal--top.de.b8fa17aa9.jpg)

**Bevor Sie beginnen**

Der Bildschirm heißt [Rechtliche Identität & E-Rechnung](app:/legal-identity). Halten Sie bereit:

- Ihre Organisationsform: Unternehmen oder gemeinnütziger Verein;
- Ihre Antwort auf **Berechnen Sie Umsatzsteuer?**: **Unsere Tätigkeit unterliegt nicht der Umsatzsteuer (Verein, öffentliche Einrichtung)**, **Wir liegen unter der Grenze für Kleinunternehmer** oder **Wir berechnen Umsatzsteuer**. DesKilo stellt in allen drei Fällen Rechnungen aus;
- Ihre Registernummer und, falls vorhanden, Ihre Umsatzsteuer-Identifikationsnummer;
- Ihre Postanschrift, wie sie in Ihrer Eintragung steht;
- den Grund, warum keine Umsatzsteuer berechnet wird, falls Sie keine berechnen.

> **Achtung** Das Steuerregime zu wählen ist eine steuerliche Entscheidung, keine Software-Einstellung. Ein Verein ohne wirtschaftliche Tätigkeit liegt normalerweise außerhalb der Umsatzsteuer, und der Bildschirm warnt Sie, wenn Sie für ihn „steuerfrei“ wählen. Bestätigen Sie die Wahl, bevor Sie die erste Rechnung ausstellen.

**Schritte**

1. Öffnen Sie [Rechtliche Identität & E-Rechnung](app:/legal-identity) und arbeiten Sie von oben nach unten: zuerst die Antwort auf **Berechnen Sie Umsatzsteuer?**, dann die Kennungen, die Adresse und die **Rechnungsangaben**.
2. Tragen Sie die Zahlungsbedingungen, die Hinweise zum Zahlungsverzug und die weiteren Angaben ein, die Ihr Land verlangt (siehe [Ihre rechtliche Identität](help:user.money.legal.identity)).
3. Tippen Sie auf **Speichern** und lesen Sie die Rechnungsvorlage einmal gemeinsam mit Ihrem Steuerberater durch (siehe [Die PDF-Vorlage der Rechnung](help:user.money.reports.invoice-template)).

> **Tipp** Fragen für Ihren Steuerberater:

> 1. Welche Organisationsform und welches Steuerregime habe ich?
> 2. Wie lauten meine Registernummer und meine Umsatzsteuer-Identifikationsnummer, und wie schreibe ich sie?
> 3. Wenn ich keine Umsatzsteuer berechne: Mit welchem Gesetzestext begründe ich das?
> 4. Welche Angaben müssen auf meinen Rechnungen stehen (Zahlungsziel, Verzugszinsen, Einziehungspauschale, Skonto, Versicherung)?
> 5. Wie sind Rechnungen zu nummerieren, und beginnt die Nummer jedes Jahr oder jeden Monat neu?
> 6. Wann entsteht die Umsatzsteuer auf meine Leistungen nach der Regel meines Landes (Zahlung, Leistungsmonat, Rechnung), und soll ich eine andere Grundlage wählen, etwa die Ist-Versteuerung?
> 7. Muss ich E-Rechnungen an eine staatliche Plattform senden, und an welche?
> 8. Brauche ich regelmäßige Umsatzsteuer-Voranmeldungen, und wie oft?

**Gut zu wissen**

- Bereits ausgestellte Rechnungen behalten die Identität, mit der sie signiert wurden; eine Änderung gilt für die nächsten.
- Nur ein Inhaber oder ein aktiver Mitinhaber kann diesen Bildschirm öffnen, und die Funktion **Rechnungen** muss eingeschaltet sein.
- Ein Space, der aus einer Vorlage entsteht, übernimmt Ihre Identität nicht: Tragen Sie sie neu ein. Ein Deployment zwischen den beiden Seiten eines Paars übernimmt sie.
- Sie können die Antwort später ändern: Ihre Umsatzsteuer-Identifikationsnummer und Ihre Registernummer bleiben beide erhalten.
- Hat das Unternehmen noch keinen Steuersatz, trägt das Speichern der Antwort die üblichen Sätze Ihres Landes ein, auch wenn Sie keine Umsatzsteuer berechnen: Sie kaufen trotzdem mit Umsatzsteuer ein.
- Die erste Rechnung wartet, bis die Frage beantwortet ist. Fehlt einer Rechnung, einem Monat oder einem Angebot eine Angabe von Ihnen, öffnet **Jetzt eintragen** das Blatt **Was Ihre Rechnungen angeben müssen**. Es fragt nur, was fehlt: die Adresse, die Antwort zur Umsatzsteuer oder eine Nummer. Tippen Sie auf **Speichern**, und Sie sind wieder in Ihrem Dokument.
- Wer die Einstellungen des Unternehmens nicht ändern darf, liest, was fehlt und wer es eintragen kann.

**Siehe auch:** [Steuerregime](help:user.money.vat.regime) · [Die E-Rechnungs-Plattform](help:user.money.einvoice.overview) · [Art der Organisation](help:user.money.legal.seller-kind)

### Rechnungen von Hand oder automatisch

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie entscheiden, ob jemand jeden Monat die Knöpfe drückt oder DesKilo das übernimmt.

**Schritte**

1. Arbeiten Sie im ersten Monat von Hand: Öffnen Sie [Rechnungsstellung](app:/invoices), lesen Sie **Auszustellen** und stellen Sie die Rechnung eines Mitglieds aus (siehe [Eine Rechnung ausstellen](help:user.invoicing.new-invoice)).
2. Für den Alltag nutzen Sie den [Monatsabschluss-Assistenten](help:user.invoicing.wizard): Er führt durch **Prüfen**, **Ausstellen**, **Senden**, **Mahnen**, **Zahlungen**, **Zuordnen**, **Abschließen** und **Zusammenfassung**.
3. Zum Automatisieren schalten Sie **Abo-Rechnungen** und **Monatsabschluss-Rechnungen** unter [Funktionen](help:user.features.switch) ein und legen die Tage im [Rechnungsplan](help:user.money.billing.schedule) fest.

**Gut zu wissen**

- Pro Monat gibt es zwei Dokumente: die Abogebühr, die vor dem Monat ausgestellt wird, und das, was der Monat tatsächlich gekostet hat, ausgestellt danach. Eine Rechnung kann einige Tage vordatiert sein (standardmäßig drei, einstellbar im Rechnungsplan); eine Rechnung vom 29. August kann also den September betreffen.
- Auf dem Server stellt ein täglicher Lauf beide aus, wenn die Datenbank der Installation ihren Scheduler aktiviert hat; fragen Sie im Zweifel den Betreiber.
- Jede Rechnungsart (Abo, Monatsabschluss) kann pro Mitglied und Monat einmal ausgestellt werden. Rechnungen lassen sich weder bearbeiten noch löschen; eine falsche wird als fehlerhaft markiert und ersetzt.
- Standardmäßig stellen der Inhaber und die Mitinhaber Rechnungen aus. **Admins stellen Rechnungen aus** erweitert das auf die Administratoren.

**Siehe auch:** [Der Bildschirm Rechnungsstellung](help:user.invoicing.hub) · [Eine Rechnung verfolgen](help:user.invoicing.open)

### Zahlungserinnerungen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie bestimmen, ab wann eine Zahlung überfällig ist und wer nachfasst.

![](assets/help/images/setup-money-reminders.de.b8fa17aa9.jpg)

**Schritte**

1. Schalten Sie **Mahnwesen** unter [Funktionen](help:user.features.switch) ein. Es liegt unter **Rechnungen**.
2. Legen Sie in den [Mahnregeln](help:user.money.reminders.rules) die Zahl der Stufen und die Fristen fest: Tage zum Bezahlen vor der ersten Mahnung, Tage zwischen den Mahnungen.
3. Entscheiden Sie, ob Mahnungen von selbst hinausgehen: Schalten Sie im selben Dialog **Automatische Mahnungen** ein (siehe [Automatische Mahnungen](help:user.money.reminders.automatic)); auch die Funktion **Automatische Zahlungserinnerungen** muss eingeschaltet sein.

**Gut zu wissen**

- Die Frist bis zur ersten Mahnung gilt zugleich als Ihr Zahlungsziel. Legen Sie es mit den [Zahlungsbedingungen](help:user.money.legal.payment-terms) fest.
- Automatische Mahnungen laufen einmal täglich auf dem Server, wenn die Datenbank ihren Scheduler aktiviert hat. Sie laufen auch, wenn jemand mit dem Recht, Rechnungen auszustellen (ein Inhaber, ein Mitinhaber oder, wenn **Admins stellen Rechnungen aus** an ist, ein Administrator), die Finanzen öffnet; ein Space ohne Scheduler bekommt sie also an den Tagen, an denen jemand hinsieht. Der Schalter und die Funktionsbeschreibung sagen es ebenfalls; der Betreiber Ihres Servers weiß, was zutrifft.
- Die Funktion **Mahnwesen** stellt nur die Regeln bereit. Eine Mahnung geht erst dann von selbst hinaus, wenn **Automatische Mahnungen** in den Mahnregeln eingeschaltet ist; das ist zunächst aus, bis Sie es wählen.
- Übersprungen werden Rechnungen mit ausstehender oder angehaltener Zahlung und Rechnungen ohne erfasstes Zahlungsziel.
- Das Mitglied erhält einen Hinweis in seinem Feed und, wenn Push eingerichtet ist, eine allgemein gehaltene Benachrichtigung; siehe [Menschen informieren](help:setup.notify.overview).

**Siehe auch:** [Zahlungsbedingungen](help:user.money.legal.payment-terms)

### Umsatzsteuer im Überblick

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten wissen, was die Umsatzsteuer von Ihnen verlangt, bevor Sie sie einschalten.

![](assets/help/images/setup-money-vat--rates.de.b8fa17aa9.jpg)

**Schritte**

1. Schalten Sie **USt-Verwaltung** unter [Funktionen](help:user.features.switch) nur ein, wenn Sie umsatzsteuerpflichtig sind.
2. Legen Sie die Sätze unter [USt](app:/vat) fest: **Übliche Sätze übernehmen** für Ihr Land, dann genau einen davon als Standard markieren (siehe [Die Sätze festlegen](help:user.money.vat.rates)).
3. Ordnen Sie jedem Satz seine Gruppe zu, und wo es zutrifft, einen Befreiungsgrund (siehe [USt-Gruppen](help:user.money.vat.groups)).
4. Ändert das Gesetz einen Satz, verwenden Sie **Änderung per Gesetz**, damit ältere Rechnungen ihren Satz behalten (siehe [Einen Satz per Gesetz ändern](help:user.money.vat.change-by-law)).
5. Müssen Sie Erklärungen abgeben, schalten Sie **USt-Voranmeldungen** ein und bereiten Sie jeden Zeitraum unter [USt-Voranmeldung](help:user.money.vat.declaration) vor.

**Gut zu wissen**

- Ein Katalog der Sätze liegt für die EU-Mitgliedstaaten, die Schweiz, Norwegen und Kanada bei. Ihn aktuell zu halten, wenn ein Staat einen Satz ändert, ist Ihre Aufgabe.
- Wer umsatzsteuerpflichtig ist, aber keinen gültigen Standardsatz hat, dem verweigert der Server die Ausstellung. Die Beschreibung von **USt-Verwaltung** und die Warnung auf dem Bildschirm der rechtlichen Identität sagen es.
- Der Server berechnet jede Voranmeldung aus Ihren Rechnungen, Zahlungseingängen und Steuerzeitpunkten. Geben Sie sie selbst beim Finanzamt ab und markieren Sie sie dann mit der Referenz der Eingangsbestätigung als abgegeben: Die App übermittelt nichts.
- Wählen Sie unter **Voranmeldungszeitraum** in der rechtlichen Identität, wie oft Sie melden. Ein abgegebener Zeitraum ist gesperrt: Was sich darin später ändert, wird in der nächsten Meldung als Berichtigung erklärt.
- Das Journal der Voranmeldungen hat einen eigenen Nummernkreis.
- Beim MwSt.-Satz sagt ein Satz von 0 %, ob er **Nullsatz**, **Steuerbefreit** oder **Nicht steuerbar** ist; ein befreiter oder nicht steuerbarer Satz wählt seinen **Befreiungsgrund** aus einer Liste; jede Leistung wählt einen der Sätze, und zwei Sätze tragen nie denselben Namen.

**Siehe auch:** [Steuerregime](help:user.money.vat.regime) · [Wann die Umsatzsteuer fällig wird](help:user.money.vat.due)

### Was sich nicht rückgängig machen lässt

**Zielgruppe:** Inhaber

Sie möchten vor der ersten Rechnung wissen, was Sie danach nicht mehr ändern können.

![](assets/help/images/setup-money-numbering.de.b8fa17aa9.jpg)

> **Achtung** Ab der ersten ausgestellten Rechnung ist das Folgende endgültig. Entscheiden Sie es vorher mit Ihrem Steuerberater.

| Entscheidung | Was endgültig wird | Wann |
|---|---|---|
| Eine ausgestellte Rechnung | Sie ist signiert und unveränderlich: Beträge, Beteiligte, Steueraufschlüsselung und Tarifberechnung bleiben, wie gedruckt. Eine Korrektur ist eine Stornierung, eine Gutschrift oder eine Erstattung, jeweils ein neues Dokument. | Bei der Ausstellung |
| Rechnungsnummer | Nummern sind lückenlos und werden im Moment der Ausstellung in der Datenbank vergeben. Die nächste Nummer lässt sich erhöhen, nie senken. Ein neues Format gilt ab dann. Ein Neubeginn der Zählung darf nicht häufiger sein als das Datum, das die Nummer druckt. | Bei der ersten Ausstellung |
| Ein abgerechneter Monat | Ein Monat, für den ein Mitglied eine Rechnung hat, ist für dieses Mitglied abgeschlossen. Schließtage und Feiertagsimporte überspringen solche Monate und nennen sie. | Bei der ersten Rechnung dafür |
| Umsatzsteuersätze | Sätze werden nach Datum versioniert und nie bearbeitet. Eine eingereichte Voranmeldung wird nie neu berechnet. | Bei der ersten Verwendung |
| Währung und Land | Beträge werden als ganze kleinste Einheiten ohne Umrechnung gespeichert. Sobald der Space ein Dokument ausgestellt oder Geld erfasst hat, lehnt der Server jede Änderung von beiden ab. | Beim ersten Dokument oder der ersten Zahlung |

**Schritte**

1. Öffnen Sie [Nummernkreise](app:/settings/number-sequences) und legen Sie für jedes Journal (Rechnungen, Gutschriften, Voranmeldungen, Mitglieder, Zahlungen und, wenn das Unternehmen sie erstellt, Angebote und Kundenaufträge) Präfix, Suffix, Datumsteil, Stellenzahl und Neubeginn fest. Der Bildschirm braucht die Funktion **Nummernkreise**.
2. Zeigen Sie das Ergebnis Ihrem Steuerberater vor der ersten Rechnung.
3. Wählen Sie Land, Währung und Zeitzone in den [Workspace-Einstellungen](help:user.workspace.settings.country), bevor irgendjemand bucht.

**Gut zu wissen**

- Ein Angebot und ein Kundenauftrag erhalten ihre Nummer aus ihrem eigenen Kreis (standardmäßig QUO-, ORD-), sobald sie angelegt werden: Ein Entwurf zeigt sie bereits, Senden oder Bestätigen behält sie. Die beiden Kreise erscheinen, solange **Kundenangebote** und **Kundenaufträge** eingeschaltet sind.
- Nummern gehen nicht verloren: Ein Dokument, dessen Ausstellung scheitert, verbraucht keine.
- Die zwei Zustände eines Space, Test und Produktion, gibt es, damit nichts hiervon ernsthaft ausprobiert wird; siehe [einen gefahrlosen Probelauf](help:setup.money.dry-run).
- Die Zahlungsreferenz einer Rechnung besteht aus den Buchstaben und Ziffern ihrer Nummer, höchstens 21, und wird bei der Ausstellung festgelegt: Sie steht auf der Rechnung, das Mitglied sieht sie in Meine Finanzen, und der Bankabgleich liest sie. Lassen Präfix und Suffix keinen Platz dafür, sagt es die Rechnungsserie unter ihrer Vorschau.

**Siehe auch:** [Das Rechnungsregister](help:user.invoicing.register) · [Währung und Zeitzone](help:user.workspace.settings.currency-timezone)

### Ein gefahrloser Probelauf in einem Test-Space

**Zielgruppe:** Inhaber

Sie üben die gesamte Geldroutine einmal durch, ohne dass etwas Echtes auf dem Spiel steht.

**Schritte**

1. Erstellen oder öffnen Sie einen Test-Workspace (**Ein Test-Arbeitsbereich** oder die DEV-Seite eines verbundenen Paars); siehe [Test-Space](help:user.advanced.test-space) und [Umgebungen](help:user.advanced.environments).
2. Tragen Sie die rechtliche Identität, die Sätze, den Tarif und die Zahlungsanweisungen so ein, wie Sie sie betreiben wollen.
3. Laden Sie zwei oder drei Personen ein, einige Tage zu buchen; fügen Sie für eine davon eine Leistung hinzu.
4. Führen Sie den [Monatsabschluss-Assistenten](help:user.invoicing.wizard) von Anfang bis Ende durch und lesen Sie das Rechnungs-PDF.
5. Erfassen Sie eine Zahlung, lassen Sie eine Mahnung fällig werden und lesen Sie den Kontoauszug aus Sicht des Mitglieds.
6. Zeigen Sie die PDFs und den Buchhaltungsexport Ihrem Steuerberater.

**Gut zu wissen**

- Ein Test-Space versieht jedes Dokument mit einem Wasserzeichen und weist es als Test aus; geschuldet wird nichts.
- Wer einen Space zur Produktion erklärt, entfernt das Wasserzeichen; bereits ausgestellte Rechnungen behalten es.
- Das Paar kann die Konfiguration von einer Seite auf die andere übertragen, Zugangsdaten reisen aber nicht mit.

**Ergebnis**

Ein erster Monat, den Sie schon gesehen haben, und eine Liste von Fragen, die beantwortet sind, bevor sie etwas kosten.

**Siehe auch:** [Die zwei Umgebungen](help:user.advanced.environments) · [Buchhaltungsexporte](help:user.invoicing.accounting-export)

## Menschen informieren

Für Inhaber, die möchten, dass Mitglieder und Administratoren von dem erfahren, was wichtig ist, und nur davon. Dieses Kapitel beschreibt, was DesKilo tatsächlich sendet, wer es erhält, was Sie einstellen und was Sie dem Betreiber der Installation überlassen.

In diesem Kapitel:
- Die Kanäle, in einfachen Worten
- Eine Tabelle: was geschieht, wer informiert wird, über welchen Kanal und was ein Mitglied ändern kann
- Was Sie einstellen und was der Betreiber für Push tun muss
- Ein Testplan mit zwei Konten
- Wie Sie sowohl Überflutung als auch Stille vermeiden

### Die Kanäle, in einfachen Worten

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten ein klares Bild davon, auf welchen Wegen DesKilo eine Person erreichen kann, bevor Sie Ihren Mitgliedern etwas versprechen.

![](assets/help/images/setup-notify-features.de.b8fa17aa9.jpg)

**Bevor Sie beginnen**

Es gibt sechs Wege, und sie sind nicht gleichwertig. Das meiste geschieht innerhalb der App.

| Kanal | Was es ist | Was es braucht |
|---|---|---|
| Der Ereignis-Feed und die Glocke | Alles, was im Space geschieht, wird in einen Feed geschrieben. Die Glocke zählt neue Meldungen und die Entscheidungen, die auf Sie warten. | **Ereignis-Tab**; **Gruppierung der Benachrichtigungen** ist eine Option obendrauf |
| Nachrichten | Private und Gruppenunterhaltungen zwischen Mitgliedern, mit Lesebestätigungen und Links zu einer Buchung oder einem Raum. | **Mitglieder-Benachrichtigungen** |
| Push | Eine kurze Benachrichtigung auf Handy oder Computer, auch bei geschlossener App. Der Text ist allgemein gehalten: keine Namen, keine Uhrzeiten. | **Push-Benachrichtigungen** an, **und** eine Push-Einrichtung durch den Betreiber; siehe [Aufgabe des Betreibers](help:setup.notify.operator) |
| Die Check-in-Erinnerung | Eine Benachrichtigung auf dem eigenen Gerät des Mitglieds, 15 Minuten vor einer Buchung, für die es noch nicht eingecheckt hat. | Die Systemberechtigung des Mitglieds. Nicht in der Browserversion. |
| Zahlungserinnerungen | Ein Hinweis im Feed und ein Push an das Mitglied, dessen Rechnung überfällig ist. | **Mahnwesen** und **Automatische Zahlungserinnerungen**; siehe [Zahlungserinnerungen](help:setup.money.reminders) |
| WhatsApp | Ein Gruppenlink, den Sie veröffentlichen, und die WhatsApp-Nummer, die ein Mitglied freiwillig teilt. Die App öffnet WhatsApp; vom Server wird nichts gesendet. | **WhatsApp-Integration** |

**Gut zu wissen**

- DesKilo versendet keine eigenen E-Mails außer den Konto-E-Mails (Bestätigung der Anmeldung, Zurücksetzen des Passworts). Einladungen sind Texte, die Sie von Ihrem eigenen Handy aus teilen.
- Es gibt keine Abonnements pro Ereignis: Ein Mitglied kann nicht wählen „Informiert mich über Ausgaben, aber nicht über Buchungen“.
- Eine Benachrichtigung kann sich wie jeder Push verspäten oder verloren gehen; der Feed und die Nachrichtenliste sind das Protokoll.

**Siehe auch:** [Benachrichtigungen](help:user.collaborate.notifications) · [Ereignisse & Bestätigungen](help:user.collaborate.events)

### Wer wird worüber informiert

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten Ereignis für Ereignis wissen, wer davon erfährt und wie.

![](assets/help/images/setup-notify-events.de.b8fa17aa9.jpg)

**Bevor Sie beginnen**

Push wird nur für die fünf unten mit „Push“ gekennzeichneten Zeilen gesendet. Jedes andere Ereignis (eine Buchung, eine erfasste Zahlung, ein neues Mitglied) erscheint im Feed und sonst nirgends.

| Quelle | Ereignis | Wer wird informiert | Kanal | Was das Mitglied ändern kann |
|---|---|---|---|---|
| Validierungsregeln | Eine Anfrage braucht eine Bestätigung | Die Personen, die die Regel nennt (Feed, **Zu entscheiden**); der Push geht nur an das Mitglied, um das es in der Anfrage geht, nie an die Person, die sie gestellt hat; Validierer erhalten also nur dann einen Push, wenn sie dieses Mitglied sind. Text: „Jemand braucht Ihre Bestätigung.“ | Feed, Glocke; Push | Push auf dem Gerät ausschalten |
| Reservierungen | Ein Administrator storniert die Buchung eines anderen | Das verdrängte Mitglied sowie jeder aktive Administrator und Inhaber außer der handelnden Person. Text: „Eine Reservierung wurde von einem Administrator entfernt.“ | Feed; Push | Push auf dem Gerät ausschalten |
| Reservierungen | Wer Reservierungen verwaltet, ändert den Platz oder die Zeiten der Buchung eines anderen | Das Mitglied, dem die Buchung gehört. Text: „Eine Ihrer Buchungen wurde geändert.“ | Feed; Push | Push auf dem Gerät ausschalten |
| Zahlungserinnerungen | Eine Rechnung ist über das Zahlungsziel hinaus, und eine Mahnstufe wird fällig | Das Mitglied, für das die Rechnung ausgestellt ist. Die eigene Rechnung eines Inhabers erreicht den Inhaber. Text: „Eine Zahlungserinnerung wartet auf Sie.“ | Hinweis im Feed; Push | Push auf dem Gerät ausschalten |
| Mitglieder-Benachrichtigungen | Eine neue Nachricht | Direktnachricht: der Empfänger. Gruppe: die Teilnehmenden außer dem Absender. Eine von einem Mitglied stummgeschaltete Unterhaltung bleibt für dieses Mitglied still. Text: „Sie haben eine neue Nachricht.“ | Nachrichten, Glocke; Push | Unterhaltung stummschalten, anheften oder archivieren; Push ausschalten |
| Erwähnungen in Nachrichten | Eine Gruppennachricht nennt jemanden | Die genannten Personen, auch in einer stummgeschalteten Unterhaltung. Text: „Sie wurden in einer Unterhaltung erwähnt.“ | Nachrichten; Push | Push ausschalten |
| Reservierungen | Eine Buchung steht bevor | Das Mitglied, das gebucht hat, auf seinem eigenen Gerät, 15 Minuten vor Beginn, für Buchungen der nächsten sieben Tage | Lokale Benachrichtigung | Die Systemberechtigung verweigern |
| WhatsApp-Integration | Es wird nichts gesendet | Der Gruppenlink erscheint im Verzeichnis; ein Mitglied kann seine Nummer teilen | Öffnet WhatsApp | Die Nummer teilen oder verbergen |

**Gut zu wissen**

- Ist die App geöffnet, wird ein Push zu einer entfernten Buchung durch eine Benachrichtigung in der Sprache des Mitglieds ersetzt. Bei Nachrichten, Erwähnungen, Bestätigungen und Zahlungserinnerungen zeigt die geöffnete App derzeit ihren allgemeinen Text („Jemand braucht Ihre Bestätigung.“). Die allgemeinen englischen Texte der Tabelle erscheinen, wenn die App im Hintergrund oder geschlossen ist.
- Ein Administrator wird nur über das informiert, worauf er reagiert oder was eine Regel ihm zuweist; es gibt keine Gesamtübersicht über „alles“.
- Mitglieder sehen ihre eigenen Ereignisse; Administratoren und Inhaber sehen die aller.

**Siehe auch:** [Validierungsregeln](help:user.validation.overview) · [Nachrichten](help:user.collaborate.messages)

### Was Sie einstellen

**Zielgruppe:** Inhaber

Sie entscheiden, welche dieser Kanäle in Ihrem Space existieren und wer worüber entscheiden soll.

![](assets/help/images/setup-notify-validation.de.b8fa17aa9.jpg)

**Schritte**

1. Öffnen Sie [Funktionen](help:user.features.switch) und prüfen Sie die Schalter für Benachrichtigungen: **Push-Benachrichtigungen**, **Mitglieder-Benachrichtigungen**, **Ereignis-Tab**, **Gruppierung der Benachrichtigungen**, **Mahnwesen**, **Automatische Zahlungserinnerungen** und **WhatsApp-Integration**.
2. Legen Sie die [Validierungsregeln](help:user.validation.overview) fest: für jede Art von Anfrage, wie viele Validierungen nötig sind und wer sie geben darf. Das bestimmt, wer gefragt wird und damit, wer eine wartende Entscheidung sieht.
3. Entscheiden Sie, ob die eigene Anfrage eines Administrators oder Inhabers sich selbst erledigt; siehe [Eigene Anfrage eines Administrators automatisch validieren](help:user.validation.auto-validate-admin) und [Eigene Anfrage eines Inhabers automatisch validieren](help:user.validation.auto-validate-owner). Eine bereits erledigte Anfrage meldet sich bei niemandem.
4. Schreiben Sie die Einladungsnachricht, die Mitglieder erhalten, und fügen Sie den Link zur Community-Gruppe ein; siehe [Einladungsnachricht](help:user.workspace.settings.invitation-message) und [WhatsApp-Gruppe](help:user.workspace.settings.whatsapp-group).
5. Schalten Sie **Lösch-Anträge für Buchungen** ein, wenn Mitglieder beantragen dürfen, eine vergangene oder eingecheckte Buchung zu löschen: Dann muss jemand antworten.

**Gut zu wissen**

- Voreinstellungen für einen neuen Space: Der Ereignis-Tab, die Mitglieder-Benachrichtigungen und die Gruppierung sind an; **Mahnwesen** und **Automatische Zahlungserinnerungen** sind als Funktionen an, aber es wird keine Mahnung gesendet, bis Sie **Automatische Mahnungen** in den Mahnregeln einschalten.
- **Push-Benachrichtigungen** ist standardmäßig an, liefert aber nichts, bis der Betreiber es eingerichtet hat.
- Eine Funktion auszuschalten stoppt neue Aktivität dieser Art. Vorhandenes wird nicht gelöscht.
- Rollen bestimmen, wer was sehen und beantworten kann; siehe [Die Rollenmatrix](help:user.roles.matrix).

**Siehe auch:** [Wer darf validieren](help:user.validation.who-may) · [Erforderliche Validierungen](help:user.validation.required-count)

### Aufgabe des Betreibers: Push zum Laufen bringen

**Zielgruppe:** Betreiber:in · Inhaber

Sie möchten Push auf den Handys Ihrer Mitglieder und müssen wissen, wer was tut.

**Bevor Sie beginnen**

Push gehört nicht von selbst zur App. Betreiben Sie Ihren Space auf der gemeinsamen Referenzinstallation, fragen Sie deren Betreiber, ob Push eingerichtet ist. Betreiben Sie eine eigene Installation, sind Sie oder Ihre technische Ansprechperson der Betreiber.

**Schritte**

1. Legen Sie ein Firebase-Projekt an und bauen Sie die App damit. Ohne das bleibt die App bei lokalen Benachrichtigungen, und ein Mitglied sieht **Diese Version hat keine Push-Benachrichtigungen**. Die für F-Droid vorbereitete Version hat gar kein Push ([F-Droid-Status](https://github.com/fdittgen-png/deskilo/blob/master/docs/guides/fdroid.md#status)).
2. Fügen Sie für iPhone und Mac dem Firebase-Projekt einen Apple-Push-Schlüssel hinzu.
3. Hinterlegen Sie den Dienstkonto-Schlüssel von Firebase als Geheimnis des Servers und stellen Sie die Push-Funktion bereit.
4. Bei einer eigenen Installation setzt der Builder die Zeile `push_config` Ihrer Datenbank auf die URL und den Schlüssel Ihrer eigenen Push-Funktion, und der Doctor prüft sie. `dart run tool/instance.dart push --ref <ref>` setzt sie erneut. Der Builder setzt dort, wo die Funktionen bereitgestellt werden, außerdem die Funktionseinstellung `DESKILO_APP_URL` auf die Web-Adresse Ihrer App, damit die Funktionen, die zur App zurückverlinken (die Assistenten-Schnittstelle und die Buchhaltungs-Anmeldung), ihre Links bilden können; der Doctor meldet sie, wenn sie fehlt oder eine andere Adresse trägt, und `dart run tool/instance.dart auth --ref <ref> --site-url <Web-Adresse der App>` setzt sie erneut.
5. Testen Sie mit zwei Konten, wie im [Testplan](help:setup.notify.test) beschrieben.

**Gut zu wissen**

- Ohne die Schritte 1 bis 4 wird nichts gepusht, was die Schalter auch sagen. Der Feed, die Glocke und die Nachrichten funktionieren weiterhin.
- Die ausführliche Checkliste ist für den Betreiber: siehe [Plattformen](help:user.advanced.platforms) und [Ihr eigener Server](help:user.advanced.own-server).
- Der Push-Text enthält nie einen Namen oder eine Uhrzeit: Das ist Absicht, aus Datenschutzgründen.
- Hinterlegen Sie das Push-Geheimnis pro Installation: Speichern Sie denselben privaten Zufallswert zuerst in Vault als `deskilo_push_shared_secret`, danach als `PUSH_SHARED_SECRET` für die Push-Funktion. Testen Sie anschließend eine Nachricht und eine Zahlungserinnerung. Ohne das Geheimnis nimmt die Push-Funktion nur die Dienstzugangsdaten an: Die Push-Kopie einer Nachricht oder Erinnerung wird erst versendet, wenn das Geheimnis hinterlegt ist. Die Nachrichten und Erinnerungen selbst kommen im Feed, in der Glocke und in der Nachrichtenliste an. Kopieren Sie das Geheimnis niemals in die App oder die Setup-XML.

**Siehe auch:** [Push-Benachrichtigungen auf diesem Gerät](help:user.privacy.push)

### Was Mitglieder selbst steuern

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten Ihren Mitgliedern ehrlich sagen, was sie ausschalten können.

![](assets/help/images/setup-notify-push.de.b8fa17aa9.jpg)

**Schritte**

1. Ein Mitglied öffnet [Datenschutz & Daten](app:/privacy) und stoppt oder setzt Push auf diesem Gerät mit **Push-Benachrichtigungen auf diesem Gerät** fort.
2. In [Nachrichten](app:/me?tab=messages) drückt ein Mitglied lange auf eine Unterhaltung, um sie mit **Oben anheften**, **Benachrichtigungen stumm**, **Als ungelesen markieren** oder **Archivieren** zu verwalten.
3. In den Systemeinstellungen des Handys kann ein Mitglied Benachrichtigungen ganz verweigern, auch die Check-in-Erinnerungen.
4. In seinem Profil entscheidet ein Mitglied, ob es eine WhatsApp-Nummer teilt.

**Gut zu wissen**

- Eine stummgeschaltete Unterhaltung bleibt still, wird aber weiter mitgezählt; eine Erwähnung hebt die Stummschaltung auf.
- Wer Push auf einem Gerät ausschaltet, ist auf einem anderen nicht betroffen.
- Es gibt keine Schalter pro Kategorie. Braucht ein Mitglied weniger Lärm, schaltet es Unterhaltungen stumm; braucht es keinen, schaltet es Push aus.

**Siehe auch:** [Benachrichtigungen](help:user.collaborate.notifications) · [Ihre Daten, Ihre Rechte](help:user.privacy.consent)

### Ein Testplan: Senden Sie sich von jedem eine

**Zielgruppe:** Inhaber · Administrator:in · Betreiber:in

Sie stellen sicher, dass jeder Kanal funktioniert, bevor Ihre Mitglieder sich darauf verlassen.

**Bevor Sie beginnen**

Tun Sie das in einem Test-Space (siehe [einen gefahrlosen Probelauf](help:setup.money.dry-run)). Sie brauchen zwei Konten: Ihres als Inhaber und ein zweites als Mitglied, auf einem anderen Handy, in einem anderen Browser oder auf demselben Handy nach dem Abmelden. Der Demo-Space zeigt Ihnen die Bildschirme mit seinen Personas, sendet aber keinen echten Push.

**Schritte**

1. Nachricht: Schreiben Sie vom Mitgliedskonto aus in [Nachrichten](app:/me?tab=messages) an den Inhaber. Im Inhaberkonto zählt die Glocke sie, und die Unterhaltung erscheint ungelesen. Öffnen Sie sie: Die Nachricht des Mitglieds zeigt eine Lesebestätigung.
2. Erwähnung: Nennen Sie in einer Gruppenunterhaltung den Inhaber (die Erwähnungsfunktion des Nachrichtendienstes muss an sein). Ist Push eingerichtet, zeigt das Handy des Inhabers „Sie wurden in einer Unterhaltung erwähnt.“
3. Entscheidung: Beantragen Sie als Mitglied das Löschen einer vergangenen Buchung (die Funktion **Lösch-Anträge für Buchungen** muss an sein). Der Inhaber sieht den Antrag unter **Zu entscheiden** in [Ereignisse](app:/events); beantworten Sie ihn und beobachten Sie, wie sich der Feed des Mitglieds ändert.
4. Entfernung: Entfernen Sie als Inhaber eine künftige Buchung des Mitglieds. Der Feed des Mitglieds zeigt es, und ein Handy mit Push zeigt „Eine Reservierung wurde von einem Administrator entfernt.“
5. Erinnerung: Buchen Sie als Mitglied einen Platz, der in etwa 20 Minuten beginnt (eine Buchung, die in weniger als 15 Minuten beginnt, erhält keine Erinnerung). Etwa 15 Minuten vor Beginn zeigt das Handy des Mitglieds die Check-in-Erinnerung.
6. Zahlungserinnerung: Schalten Sie bei eingeschaltetem **Mahnwesen** in den Mahnregeln **Automatische Mahnungen** mit einer kurzen Frist bis zur ersten Mahnung ein, stellen Sie eine Probe-Rechnung mit Zahlungsziel aus, warten Sie die Frist ab und öffnen Sie dann als Inhaber oder Mitinhaber die Finanzen; der Feed des Mitglieds zeigt den Hinweis.
7. Stummschalten: Schalten Sie als Mitglied die Unterhaltung stumm, senden Sie vom Inhaber eine weitere Nachricht und prüfen Sie, dass nichts klingelt, der Zähler für Ungelesenes aber steigt.

**Gut zu wissen**

- Die Schritte 2 und 4 zeigen nur dann einen Push, wenn die Einrichtung des Betreibers vollständig ist. Scheitern sie, während die anderen funktionieren, liegt der Fehler in der Einrichtung, nicht in Ihren Regeln.
- In der Browserversion der App gibt es keine Check-in-Erinnerung.
- Ein Handy, das Benachrichtigungen blockiert, zeigt überhaupt nichts; prüfen Sie zuerst die Systemeinstellungen.

**Ergebnis**

Sie haben mit eigenen Augen jeden Kanal gesehen, auf den sich ein Mitglied verlassen wird.

**Siehe auch:** [Die Kanäle](help:setup.notify.channels) · [Eine Unterhaltung oder Gruppe beginnen](help:user.collaborate.messages-new)

### Überflutung vermeiden, und Stille vermeiden

**Zielgruppe:** Inhaber · Administrator:in

Sie möchten, dass Menschen erfahren, was sie betrifft, und nicht überschüttet werden.

**Schritte**

1. Lassen Sie **Gruppierung der Benachrichtigungen** an: Mitglieder und Administratoren können den Feed nach Art, Tag oder Mitglied zusammenfalten.
2. Verlangen Sie eine Validierung nur dort, wo eine Entscheidung wirklich nötig ist: Jede Regel, die eine Validierung verlangt, erzeugt eine Anfrage, die jemand beantworten muss. Siehe [Validierungsregeln](help:user.validation.overview).
3. Nutzen Sie die Schalter für die automatische Validierung bei Anfragen, deren Antwort offensichtlich ist.
4. Sehen Sie ab und zu bei [Was auf Sie wartet](help:user.collaborate.attention) vorbei: Dort ist gereiht, was wartet.

**Gut zu wissen**

- Überflutung entsteht durch Regeln, die zu oft fragen, oder durch zu viele Administratoren für eine Regel.
- Stille entsteht durch eine Regel, die niemand beantworten kann: Verlangen Sie zwei Validierungen, obwohl es nur den Inhaber gibt, oder nennen Sie Administratoren, die gegangen sind, bleiben Anfragen für immer offen. Die Karte zur Einrichtungsbereitschaft zeigt jede Regel mit zu wenigen Validierern an, und Was auf Sie wartet meldet sie.
- Stille entsteht auch durch Push ohne Einrichtung, durch Mitglieder, die Push ausgeschaltet haben, und durch ein System, das Benachrichtigungen blockiert.
- Automatische Zahlungserinnerungen ersetzen nicht den gelegentlichen Blick auf die offenen Rechnungen.

**Siehe auch:** [Wer darf validieren](help:user.validation.who-may) · [Erforderliche Validierungen](help:user.validation.required-count)

## Dokumente und Berichte

**Zielgruppe:** Inhaber · Mitinhaber · Abrechnungsadministrator:in

Alles, was DesKilo druckt oder exportiert, kommt aus einer Engine und einem Ort zum Gestalten. Dieses Kapitel sagt Ihnen, welche Dokumente es gibt, in welcher Reihenfolge Sie sie vorbereiten, was Sie Ihrem Steuerberater übergeben können und wo ein KI-Assistent helfen kann und wo nicht. Die Klicks stehen im Benutzerhandbuch; hier erfahren Sie die Gründe und die Reihenfolge.

Das durchgehende Beispiel ist der Demo-Space *Atelier du Marché*.

### Die Dokumente, die die App erzeugt

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten wissen, was es gibt, bevor Sie etwas gestalten, und wer welches Dokument erhält.

![](assets/help/images/setup-reports-hub.de.b8fa17aa9.jpg)

Jedes Dokument ist eine eigene *Art*. Jede Art hat ihr eigenes Layout; wenn Sie die Rechnung ändern, ändert sich also nie der Kontoauszug.

| Dokument | Wer es erhält | Wo Sie es finden |
|---|---|---|
| Rechnung und Gutschrift (ein gemeinsames Layout) | Das Mitglied oder der Kunde eines abgerechneten Monats | [Rechnungsstellung](help:user.invoicing.hub) |
| Proforma-Rechnung | Ein Mitglied, das ein Angebot oder eine Vorauszahlungsaufforderung braucht | Derselbe Bildschirm |
| Kontoauszug | Das Mitglied (sein Konto über einen Zeitraum) | [Der Kontoauszug](help:user.money.statement) |
| Vereinbarung | Das Mitglied (die ausgehandelten Bedingungen) | [Preisverhandlung](help:user.money.negotiation) |
| Zahlungen, Nutzung | Das Mitglied, der Abrechnungsadministrator | [Zahlungen](help:user.money.payments) · [Nutzung](help:user.money.usage) |
| Mahnschreiben, Stufe 1 bis 9 | Das Mitglied mit einer überfälligen Rechnung | [Mahnregeln](help:user.money.reminders.rules) |
| Workspace-Bericht und Workspace-Status | Sie, der Vorstand, ein Prüfer | **Berichte** |
| Umsatzsteuer-Voranmeldung | Sie, danach die Steuerplattform | [Die periodische Umsatzsteuer-Voranmeldung](help:user.money.vat.declaration) |
| Ausweise, Raum-QR-Codes | Mitglieder an der Tür, Ihre Wände | [Raum-QR-Codes](help:user.workspace.export.space-qr) · [Ausweise](help:user.badges.nfc) |

**Gut zu wissen**

- Der Bildschirm **Berichte** ordnet sie je nach Ihren Berechtigungen unter **Finanzberichte**, **Workspace-Dokumente**, **Geschäftsanalyse** und **Vorlagen** ein.
- Einige Berichte (Kontenplan, Ausweise, QR-Karten) haben ein einziges mitgeliefertes Layout. Die anderen lassen sich neu gestalten.
- Dokumente aus einem Test-Space tragen ein Wasserzeichen, das darauf hinweist. Siehe [Wofür ein Test-Space da ist](help:user.advanced.test-space).

**Siehe auch:** [Berichte](help:user.money.reports) · [Die PDF-Vorlage der Rechnung](help:user.money.reports.invoice-template)

### Der Editor, in Worten für Inhaber

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten einen Brief, der nach Ihnen aussieht, ohne eine Auszeichnungssprache zu lernen.

![](assets/help/images/setup-reports-professional.de.b8fa17aa9.jpg)

Ein Dokument ist eine Seite aus mehreren Streifen, in der App **Bänder** genannt. Der *Kopf* trägt Ihren Briefkopf und den Empfänger. Der *Rumpf* trägt die Zeilen. Der *Fortsetzungsstreifen* beginnt auf Seite zwei, und der *Fuß* wiederholt sich auf jeder Seite mit Ihren Zahlungsbedingungen und rechtlichen Angaben. Sie bearbeiten sie unter **Entwurf** und prüfen sie in der **Vorschau**; **Markup** zeigt dieselben Bänder als Text für den Tag, an dem Sie das brauchen.

Der Designer öffnet mit dem, was heute gedruckt wird. Ein Dokument, das niemand gestaltet hat, zeigt die Standardgestaltung, und eine Zeile darüber sagt es. Ihre erste Änderung kommt zu dieser Gestaltung hinzu und macht sie zu Ihrer eigenen; bis dahin wird nichts gespeichert. Eine Sprache ohne eigene Gestaltung zeigt ebenso die der Standardsprache, eine Proforma die der Rechnung. Wo der Standardbrief ein Dokument druckt, ersetzt Ihre erste Änderung den Brief. **Auf Standard zurücksetzen** nimmt Ihre eigene Gestaltung wieder weg: Das Dokument kehrt zum Standard zurück, eine Sprache zur Standardsprache. Gefragt wird nur, wenn Sie etwas Eigenes verlieren würden, und Rückgängig holt es zurück.

Zwei Personen können gleichzeitig an den Gestaltungen arbeiten. Speichern ändert nur, was Sie geändert haben: Was jemand anderes gespeichert hat, während Ihre Seite offen war, bleibt. Haben beide dasselbe Dokument in derselben Sprache geändert, gilt, was zuletzt gespeichert wurde. Lassen sich die gespeicherten Gestaltungen nicht lesen, wird nichts gespeichert, und Ihre Arbeit bleibt auf der Seite offen.

Bevor etwas gespeichert wird, druckt Speichern jede Gestaltung, die Sie geändert haben, zur Probe: mit Ihrem neuesten Dokument dieser Art, wenn es eines gibt, mit einem Beispiel, in dem jedes Feld gefüllt ist, und ohne Daten. Lässt sich eine nicht drucken, wird nichts gespeichert. Die Meldung nennt das Dokument, die Sprache, die Stelle und die Ursache, und der Designer öffnet dieses Dokument. Eine Gestaltung, die Sie nicht geändert haben, wird nicht geprüft und hält Sie nie auf. Bilder gehören nicht zur Probe.

| Baustein | Was er Ihnen bringt | Wählen Sie ihn, wenn |
|---|---|---|
| Vorlagen (**Professionell**, **Klassisch**, **Einfach**, **Ausführlich**, **Formeller Brief**) | Ein fertiges Layout als Ausgangspunkt. Die Vorlagen unterscheiden sich für Rechnungen, Proforma-Rechnungen, Kontoauszüge, Vereinbarungen und Mahnungen; Dokumente mit fester Struktur haben ein einziges mitgeliefertes Layout | Immer: Beginnen Sie mit **Professionell** und ändern Sie wenig |
| Ein Layout pro Sprache | Ein Mitglied liest das Dokument in seiner eigenen Sprache | Ihre Mitglieder lesen nicht alle dieselbe Sprache |
| Briefkopf und Fensterumschlag | Absender, Empfänger und Text sitzen dort, wo ein Fensterumschlag sie erwartet | Sie versenden Rechnungen auf Papier |
| Positioniertes Layout (XML) | Jedes Element ist in Millimetern platziert, für ein nationales Formular | Ein Dokument muss einem festen Formular entsprechen |
| Bildbibliothek | Ein Logo, ein Stempel oder eine Unterschrift, die in mehreren Layouts verwendet werden | Sie haben ein Logo |
| Layout-Austausch | Ein Layout wird in eine Datei geschrieben und wieder eingelesen | Eine Person oder ein Werkzeug außerhalb der App bearbeitet es |

Zwei Tatsachen bewahren Sie vor Überraschungen. Der Briefstandard druckt den Empfänger im Fenster rechts für einen französischen Space und links für einen deutschen, sofern Sie das nicht ändern. Und ein Layout, das sich nicht darstellen lässt, blockiert nie ein Dokument: Dann übernimmt das eingebaute Layout. War es Ihr eigenes Layout, sagt die App es Ihnen; den Grund und die Stelle im Layout nennt das Protokoll auf dem Bildschirm [Entwickler](app:/developer).

**Wer gestalten darf.** Der Inhaber und alle, die auf der Seite [Rollen](app:/roles) das Recht **Dokumente gestalten** haben. Die Bilder gehören dazu: Wer das Recht hat, fügt der Bildbibliothek Bilder hinzu und ersetzt sie. **Dokumentbibliothek verwalten** ist ein anderes Recht: Es betrifft die Links der Dokumentbibliothek und öffnet den Berichtseditor nicht.

> **Achtung** Die Formulierungen in einem Layout sind keine Rechtsberatung. Aussehen und Übersetzung allein stellen weder rechtliche Konformität her noch erfüllen sie eine Pflicht zur elektronischen Rechnung. Was eine Rechnung enthalten muss, legen Sie unter [Ihre rechtliche Identität](help:user.money.legal.identity) fest; Ihr Steuerberater bestätigt es.

**Siehe auch:** [Der Berichtseditor](help:user.money.reports.editor) · [Fertige Vorlagen](help:user.money.reports.presets) · [Ein Layout pro Sprache](help:user.money.reports.languages)

### Die Reihenfolge, der Sie folgen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie wollen Dokumente gestalten und es einmal tun, in der richtigen Reihenfolge.

![](assets/help/images/setup-reports-presets.de.b8fa17aa9.jpg)

**Schritte**

1. Legen Sie zuerst Ihre rechtliche Identität fest: Organisationsform, Anschrift, Registereintrag, Steuerregime und die besonderen Angaben. Ein Layout druckt nur, was Sie dort eingegeben haben. Siehe [Ihre rechtliche Identität](help:user.money.legal.identity).
2. Öffnen Sie den [Berichtseditor](app:/report-editor), wählen Sie das Dokument und beginnen Sie mit **Professionell** unter **Vorlagen**.
3. Fügen Sie für jede Sprache, die Ihre Mitglieder lesen, eine Sprachversion hinzu. Wählen Sie **EN**, **FR**, **DE**, **ES** oder **IT** unter dem Dokument. Siehe [Ein Layout pro Sprache](help:user.money.reports.languages).
4. Prüfen Sie jede Version mit der **Schnellvorschau**. Sie verwendet Ihre neueste Rechnung oder Beispieldaten, wenn es keine gibt.
5. Proben Sie in einem Test-Space: Betreten Sie ihn, stellen Sie eine Probe-Rechnung aus, drucken Sie sie und senden Sie sie Ihrem Steuerberater. Siehe [Wofür ein Test-Space da ist](help:user.advanced.test-space).
6. Frieren Sie das Layout vor der ersten Rechnung ein. Schreiben Sie auf, was Sie entschieden haben, und ändern Sie ein Layout nur, wenn sich eine Vorschrift ändert.

**Gut zu wissen**

- Das Ersetzen eines Layouts lässt sich mit **Rückgängig** zurücknehmen, bis Sie den Editor verlassen.
- Eine ausgestellte Rechnung ist ein eingefrorenes Dokument. Ein späteres Ändern des Layouts betrifft neue Dokumente, nie die bereits ausgestellten.
- Steht derselbe Wortlaut in zwei Sprachen, bitten Sie jemanden, der die zweite Sprache liest, die Vorschau zu lesen.

> **Achtung** Die Rechnungsnummer und die auf einer Rechnung gedruckten rechtlichen Angaben werden mit der ersten ausgestellten Rechnung endgültig. Klären Sie sie davor, nicht danach.

**Ergebnis:** Jedes Dokument, das Sie versenden werden, sieht nach Ihnen aus, in jeder Sprache, und wurde einmal von jemand anderem als Ihnen gelesen.

**Siehe auch:** [Ihre rechtliche Identität](help:user.money.legal.identity) · [Die PDF-Vorlage der Rechnung](help:user.money.reports.invoice-template)

### Was Sie Ihrem Steuerberater übergeben

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten, dass Ihr Steuerberater hat, was er braucht, und weiß, was die App nicht behauptet.

![](assets/help/images/setup-reports-export.de.b8fa17aa9.jpg)

Beginnen Sie beim [Rechnungsregister](app:/invoice-register), das jede Rechnung mit ihrem Status auflistet, und tippen Sie auf **Buchhaltungsexport**. Jedes Format sagt im Blatt, was es beansprucht.

| Datei | Was sie beansprucht | Was sie nicht beansprucht |
|---|---|---|
| FEC | Das französische Format, das eine Prüfung verlangt, aus Rechnungen und Zahlungen neu aufgebaut | Vollständige Bücher. Die vervollständigt Ihr Steuerberater |
| DATEV | Eine Austauschdatei für die Programme deutscher Steuerberater, von einer Person gelesen und gebucht | Eine Abgabe oder eine Übergabe für eine Betriebsprüfung |
| SAF-T | Die internationale Struktur, bewusst unvollständig: Rechnungen und Zahlungen, kein Hauptbuch | Eine vollständige Buchhaltungsdatei. Das steht im Kopf der Datei |
| SAF-T PT, Sage 50 | Ein portugiesisches Aufsichtsformat (nicht zertifiziert) und ein britisch-irisches Austauschformat, je nach Ihrem Land | Eine Abgabe oder eine Zertifizierung |
| Buchhaltungs-CSV, Prüfpfad, Jahresarchiv (zip) | Eine Lesehilfe für Ihren Steuerberater | Eine Abgabe |

Die Liste der Formate hängt von Ihrem Land ab. FEC und DATEV verlangen Ihre Kontonummern, FEC zusätzlich Ihre Registernummer: Halten Sie sie bereit. Die Umsatzsteuerzahlen für den Zeitraum finden Sie unter [Die periodische Umsatzsteuer-Voranmeldung](help:user.money.vat.declaration).

*Was die App nicht leistet*

- Sie führt Rechnungen, Zahlungen und ein laufendes Konto je Mitglied. Eine doppelte Buchführung über einen Kontenplan führt sie nicht, sie kann also eine Buchhaltungssoftware nicht ersetzen.
- Einige Pflichten bleiben bei Ihnen und Ihrem Steuerberater: vollständige Bücher, zertifizierte Software, wo Ihr Land sie verlangt, und die Annahme durch die zuständige Behörde.
- Eine Datei bleibt gesperrt, bis die Probleme in der Quelle behoben sind.

**Gut zu wissen**

- Ein Export ist ein Lesezugriff. Sie können ihn für jeden Zeitraum wiederholen.
- Bereiten Sie vor der ersten Rechnung eine kurze Zusammenfassung für Ihren Steuerberater vor: Ihr Steuerregime, wann die Umsatzsteuer fällig wird, die gewählte Nummerierung und die gewünschten Exporte. Siehe [Hilfe durch KI](help:setup.reports.ai).

**Siehe auch:** [Buchhaltungsexporte](help:user.invoicing.accounting-export) · [Das Rechnungsregister](help:user.invoicing.register) · [Umsatzsteuerkonto](help:user.money.vat.account)

### Geschäftsanalyse im Überblick

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie möchten sehen, wie der Space läuft, sobald er in Betrieb ist, ohne Tabellenkalkulation.

![](assets/help/images/setup-reports-documents.de.b8fa17aa9.jpg)

Die **Geschäftsanalyse** zeigt Zahlen nach Bereichen: in Rechnung gestellt und eingenommen, Auslastung und Kapazität. Sie wählen einen Zeitraum (Monat, Quartal oder Jahr), vergleichen ihn mit einem anderen, speichern eine Ansicht und exportieren sie als PDF. Sie sehen nur die Analysen, die Ihre Rolle lesen darf.

Eingenommen sind die Zahlungen, die Rechnungen zugeordnet sind. Das ist kein Gewinn, denn Kosten sind in der Zahl nicht enthalten, und der laufende Zeitraum ist unvollständig.

Für ein Dokument über den ganzen Space enthält der Reiter **Workspace-Dokumente** den **Arbeitsbereichsbericht**, **Raum-QR-Codes (PDF)**, **Daten exportieren (Excel)** und **Konfiguration exportieren (PDF)**. Nutzen Sie die letzten beiden als Sicherungskopie vor einer großen Änderung.

**Siehe auch:** [Geschäftsanalyse](help:user.invoicing.bi) · [Exporte](help:user.workspace.export.workspace-report)

### Hilfe durch einen KI-Assistenten

**Zielgruppe:** Inhaber · Mitinhaber

Ein KI-Chatwerkzeug kann Ihnen bei den Worten rund um Ihre Einrichtung Stunden sparen. Es kann nicht derjenige sein, der entscheidet, was rechtlich oder steuerlich richtig ist. Dieser Abschnitt handelt von Werkzeugen, die Sie außerhalb von DesKilo nutzen; die Assistentenverbindung in der App wird am Ende beschrieben.

*Wofür ein externes Werkzeug taugt*

- Die Einladungsnachricht entwerfen, die Sie Ihren ersten Mitgliedern schicken. Siehe [Die Einladungsnachricht](help:user.workspace.settings.invitation-message). Die Platzhalter wie Vorname oder Einladungslink bleiben, wie sie sind.
- Die besonderen Angaben formulieren, die Sie Ihrem Steuerberater vorlegen, als Entwurf zum Prüfen, nie als endgültigen Text.
- Den Wortlaut eines Layouts in eine andere Sprache übersetzen, sodass Sie ihn nur noch durchsehen müssen.
- Einem Mitglied einen Bericht oder einen Kontoauszug in einfachen Worten erklären.
- Die Zusammenfassung Ihrer Entscheidungen für den Steuerberater vorbereiten: Land, Organisationsform, Steuerregime, Nummerierung, Exporte.
- Das Bild hinter Ihrem Grundriss entwerfen, aus Fotos, in einem Bildwerkzeug.

*Was es nicht entscheiden darf*

- Die rechtlichen Angaben einer Rechnung, die umsatzsteuerliche Behandlung einer Tätigkeit, den Grund, warum keine Umsatzsteuer berechnet wird, und die Steuersätze.
- Alles, was endgültig wird: ein Format der Rechnungsnummer, ein Steuerregime, die Währung, eine ausgestellte Rechnung.
- Ob etwas den Vorschriften entspricht. Eine selbstsichere Antwort ist keine geprüfte, und Ihr Steuerberater ist es.

*Der sichere Ablauf*

1. Bitten Sie das Werkzeug um einen Entwurf. Geben Sie ihm ein Szenario, nicht die Namen Ihrer Mitglieder oder andere personenbezogene Daten.
2. Fügen Sie den Entwurf in das Feld ein, im **Berichtseditor** oder in den Einstellungen.
3. Sehen Sie ihn sich in der **Vorschau** mit Beispieldaten an.
4. Schicken Sie den Text mit rechtlicher Wirkung an Ihren Steuerberater und warten Sie die Antwort ab.
5. Probieren Sie den gesamten Ablauf in einem Test-Space aus, bevor Sie den echten nutzen.

> **Achtung** Fügen Sie keinen Token, kein Passwort, keine Bankverbindung und keine personenbezogenen Daten eines Mitglieds in ein externes Werkzeug ein.

*Die eigene Assistentenverbindung von DesKilo*

Die App lässt einen Assistenten wie Claude oder ChatGPT über ein Protokoll namens MCP für ein Mitglied handeln. Sie ist standardmäßig aus und eine Funktion, die Sie einschalten (**MCP-Schnittstelle**, siehe [Ein Funktionsschalter](help:user.features.switch)). Sie ist in Schichten aufgebaut, sodass nicht eine einzelne Person alles öffnen kann.

![](assets/help/images/setup-reports-assistants.de.b8fa17aa9.jpg)

| Schicht | Wer | Was er tut |
|---|---|---|
| Die Installation | Der Betreiber | Schaltet Assistenten für die Installation ein. |
| Der Workspace | Sie, der Inhaber | Schalten die Funktion ein und wählen dann unter [Was Assistenten dürfen](help:user.advanced.assistants-policy), welche Dienste angeboten werden und ob ein Assistent nur eigene Datensätze oder den ganzen Workspace sieht. |
| Die Datenbank | Ein Datenbankadministrator | Genehmigt die Anfrage jeder Person. |
| Das Mitglied | Jedes Mitglied | Bittet einmal um Genehmigung und wählt diesen Workspace. |
| Eine Anfrage mit Auswirkung | Das Mitglied, auf seinem Gerät | Bestätigt die genaue Anfrage, die weiterhin Ihren Validierungsregeln folgt. |

Der Assistent eines Mitglieds arbeitet mit den eigenen Datensätzen dieses Mitglieds: freie Plätze finden und beschreiben, Favoriten und Bewertungen, die eigene Reservierung buchen, ändern oder stornieren, das Löschen einer begonnenen Buchung beantragen, ein- und auschecken, den eigenen Kontoauszug und die Rechnungen lesen sowie die Validierungen auflisten und beantworten, um die man gebeten wird. Einige Anfragen (Rechnung ausstellen, Rechnung stornieren, Erstattung, Statusänderung eines Mitglieds, Abo-Anteil) sind nur für Mitarbeitende: Sie brauchen Mitarbeiterrechte, die Bestätigung der Person in der App und danach Ihre Validierungsregeln. Es gibt keine Operation, die einen Space konfiguriert: Ein Assistent kann keine Funktion einschalten, keinen Tarif festlegen, keine Rolle ändern und keinen Plan zeichnen. Er kann Ihren Space nicht für Sie einrichten und handelt nur im Rahmen dessen, was Sie freigeben.

**Gut zu wissen**

- Assistenten einzuschalten gewährt von sich aus niemandem etwas.
- Jede Genehmigung läuft ab; der Bildschirm sagt, wie viele Tage bleiben.
- Lesen Sie die Schritte unter [Genehmigungen und Bestätigungen für Assistenten](help:user.advanced.assistants-approve).

**Siehe auch:** [Assistenten: was sie sind](help:user.advanced.assistants) · [Einen Assistenten verbinden](help:user.advanced.assistants-connect)

### Mit einer Entwicklerin oder einem Entwickler arbeiten: die Layoutdatei und das Berichtswerkzeug

**Zielgruppe:** Inhaber · Betreiber:in

Jemand Technisches hilft Ihnen, und ein Layout muss außerhalb der App bearbeitet oder nachgewiesen werden.

**Schritte**

1. Schreiben Sie im [Berichtseditor](app:/report-editor) mit **Diese Vorlage exportieren** das Layout in eine einzelne Datei. Die Datei erklärt, was ihre Felder bedeuten und welche Platzhalter es gibt. **Vorlage importieren** liest sie wieder ein; eine Datei für einen anderen Bericht oder aus einer neueren Version wird mit Begründung abgelehnt.
2. Ein Entwickler kann das Layout in einem Terminal mit dem Berichtswerkzeug prüfen, das im Handbuch für technische Administratoren beschrieben ist: `check` misst ein Layout gegen den Fensterumschlag-Vertrag und endet mit einem Fehlercode, wenn Tinte im Fenster landet; `render` erzeugt das PDF; `sample` schreibt eine Datendatei mit jedem Platzhalter; `describe` listet das Vokabular auf.
3. Importieren Sie die Datei zurück in der App, sehen Sie sie mit der **Schnellvorschau** an und tippen Sie auf **Speichern**.

**Gut zu wissen**

- Der Layout-Austausch ist eine Funktion (**Berichtsvorlagen exportieren und importieren**) unter den Berichtsfunktionen in [Funktionen](app:/features). Schalten Sie sie zuerst ein.
- Ein positioniertes Layout hat eine eigene Datei: **XML exportieren** und **XML importieren**. Ohne eigenes Layout gibt ein Dokument seinen Standardbrief als Ausgangspunkt aus. Die Datei kommt genau so zurück, wie sie geschrieben wurde, mit ihren Schleifen und Bedingungen. Ein Layout, das nicht lesbar ist, wird abgelehnt, und die App nennt die Stelle des Fehlers.
- Eine Vorlagendatei und eine Layoutdatei nennen ihre Sprache. Ist es nicht die Sprache auf dem Bildschirm, fragt die App einmal, öffnet diese Sprache und importiert die Datei dort. Eine Sprache, die der Editor nicht anbietet, wird abgelehnt. Die Vorlagendatei enthält auch den Streifen oben auf Seite 2.
- Das Werkzeug braucht den Quellcode der App; es ist für die Person gedacht, die Ihre Installation betreibt, nicht für den täglichen Gebrauch.

**Siehe auch:** [Der Berichtseditor](help:user.money.reports.editor) · [Die PDF-Vorlage der Rechnung](help:user.money.reports.invoice-template)

## Stimmig bleiben

Ein Space kann auf zwei Arten falsch sein: durch eine fehlende Einstellung und durch zwei Einstellungen, die sich widersprechen. DesKilo fängt manches von beidem ab und sagt es auf dem Bildschirm. Dieses Kapitel listet auf, was erkannt wird und wo Sie es sehen, sagt offen, was nicht erkannt wird, und gibt Ihnen eine Prüfung für die Zeit vor der Eröffnung sowie eine kurze Routine für jeden Monat.

In diesem Kapitel:
- [Die Schutzmechanismen der App](help:setup.consistent.guards)
- [Die Fehler, die die Schutzmechanismen nicht erkennen](help:setup.consistent.gaps)
- [Die Prüfung vor dem Start](help:setup.consistent.audit)
- [Die Monatsroutine](help:setup.consistent.monthly)
- [Wenn etwas falsch aussieht](help:setup.consistent.wrong)
- [Was sich nicht rückgängig machen lässt](help:setup.consistent.irreversible)

Das durchgehende Beispiel ist das *Atelier du Marché*. Seine Inhaberin Ada führt die Prüfung einmal in einem Test-Space durch und noch einmal im echten.

### Die Schutzmechanismen der App

**Zielgruppe:** Inhaber · Mitinhaber · Administrator:in · Abrechnungsadministrator:in

Sie möchten wissen, auf welche Ihrer Fehler die App hinweist und wo sie es tut, damit Sie am richtigen Ort nachsehen.

![](assets/help/images/setup-consistent-features-attention.de.b8fa17aa9.jpg)

| Schutz | Was er erkennt | Wo Sie es sehen |
|---|---|---|
| Eine Funktion, die eine andere braucht | Eine Funktion kann ohne die, die sie braucht, nicht arbeiten. Wer eine Funktion einschaltet, schaltet ihre übergeordnete ein und erfährt, was dazugekommen ist. Wer eine übergeordnete ausschaltet, hält die untergeordneten zurück und behält deren eigene Wahl. | **Funktionen**: der Schaltablauf mit Vorschau, **Benötigt** und **Wartet auf die Funktion darüber** |
| Ein zurückgehaltener Prozess | Eine Funktion, die an ist, aber auf etwas wartet, das aus ist. | **Funktionen**, Ansicht **Prozesse**: der Zustand **Braucht Aufmerksamkeit** und sein Filter-Chip |
| Die Bereitschaftsliste | Eine Zeile pro Bereich des Space, mit Zustand, Verantwortlichem und Ort der Einstellung. Bereiche: **Öffnungstage, Zeitzone und Währung**, **Buchbare Plätze im Grundriss**, **Mitgliedschaftsmodelle und Tarife**, **Die ersten Mitglieder einladen**, **Wie Mitglieder bezahlen**, **Rollen und wer Anfragen bestätigt**, **Export und Wiederherstellung**, **Was Mitglieder dürfen**, **Angaben, die Ihre Funktionen brauchen (Identität, Bank, Plattformen)**, **Eine erste Buchung** und, wenn es zutrifft, **Rechtliche Identität und Adresse des Space** (nur bei eingeschalteten **Rechnungen**), **Server und Datenbankversion** sowie **Assistentenzugang (optional)** (Letzterer nur bei eingeschalteter MCP-Schnittstelle). | **Einrichtung dieses Workspace**, oben in [Workspace](app:/workspace-settings?section=business) |
| Die Zeile, die eine erste Buchung verhindert | Die Bereiche, die die Liste als **Nötig für eine erste Buchung** markiert: eine Zeitzone, eine Währung, einen Öffnungstag, einen Platz, Mitglieder mit **Buchen und Reservierungen nutzen** (ein neuer Space gewährt ihnen nichts) und, wenn eine Validierungsregel gleich welcher Art mehr Validierer verlangt, als es gibt, diese Validierer. Der Rest ist optional und lässt sich mit **Später** beiseitelegen. | **Bevor hier jemand buchen kann**, auf der Karte „Erste Schritte“ in [Reservieren](app:/reserve) |
| Die Zeile, die eine erste Rechnung verhindert | Bei eingeschalteten **Rechnungen** die rechtliche Identität und die Adresse des Space. Ohne sie kann keine Rechnung ausgestellt werden, deshalb lässt sich der Bereich nicht beiseitelegen. | **Einrichtung dieses Workspace**: der Bereich **Rechtliche Identität und Adresse des Space**, markiert mit **Vor der Rechnungsstellung nötig**; solange er der nächste Schritt ist, lautet die Überschrift der Karte „Vor der Rechnungsstellung: …“ |
| Was Ihre Funktionen lokal noch brauchen | Bankverbindung, ein Anbieter für Online-Zahlungen, ein E-Rechnungs-Konto, ein Standort. Die rechtliche Identität steht nicht hier: Bei eingeschalteten **Rechnungen** ist sie ein eigener Bereich (oben). | Dieselbe Karte, Bereich **Angaben, die Ihre Funktionen brauchen (Identität, Bank, Plattformen)**, mit **Einrichten** und **Empfohlen** |
| Der Rechnungsschutz | Eine Rechnung wird abgelehnt, bis sie vollständig ist: die Anschrift des Workspace, seine Umsatzsteuer-Identifikationsnummer, ein Land, für das die App Rechnungen ausstellt, eine Rechtsgrundlage für eine Befreiung, Name, Anschrift und Umsatzsteuer-Identifikationsnummer des Mitglieds bei Reverse-Charge, ein gültiger Steuersatz, eine Erklärung für jede mit 0 % abgerechnete Zeile. Grenzüberschreitende, Reverse-Charge-, Ausfuhr- und steuerfreie Rechnungen werden abgelehnt: Stellen Sie sie außerhalb der App aus. | **Vor der Ausstellung bitte ergänzen**, mit den fehlenden Punkten |
| Der Schutz bei Online-Zahlungen | Ist **Online-Zahlungen** aus, lehnt der Server eine neue Online-Zahlung ab. Eine bereits offene wird noch abgeschlossen. | Die Zahlungsbildschirme (die Funktionszeile trägt dazu keinen Hinweis) |
| Der Validierungsschutz | **Erforderliche Validierungen** über der Zahl der verfügbaren Personen, bei jeder Art von Anfrage. | **Nicht genügend berechtigte Validierer.** im Regeleditor; „Eine Regel verlangt mehr Prüfer, als dieser Bereich hat“ in der Bereitschaftsliste, wo **Rollen und wer Anfragen bestätigt** dann erforderlich wird |
| Die Sperre von Währung und Land | Sobald der Space ein Dokument ausgestellt oder Geld erfasst hat, lehnt der Server jede Änderung von **Währung** oder **Land** ab, ob aus dem Einstellungsformular, einem Import oder anderswo. Die Zeitzone ist nicht gesperrt. | „Währung und Land stehen fest, sobald dieser Space ein Dokument ausgestellt oder Geld erfasst hat. Es wurde nichts gespeichert.“ beim Speichern in [Workspace](app:/workspace-settings?section=general) |
| Der Posteingang des Inhabers | Was noch zu konfigurieren ist: eine Zeile „Einzurichten: …“ für jeden erforderlichen Bereich der Bereitschaftsliste, der nicht bereit ist, und eine Zeile „… eingeschaltete Funktionen warten auf „…““ für jede ausgeschaltete Funktion, die andere zurückhält. | [Was auf Sie wartet](help:user.collaborate.attention); ein Tippen öffnet den Bildschirm, auf dem es eingerichtet wird, oder **Funktionen** |
| Der Schutz der Nummernkreise | Ein Neubeginn, der häufiger ist als das in der Nummer gedruckte Datum, wird abgelehnt. | [Nummernkreise](app:/settings/number-sequences), beim Speichern |
| Die Reifeprüfung | Eine Funktion, die als **Alpha** oder **Beta** eingestuft ist. | Eine Rückfrage, bevor Sie sie einschalten, und ein Abzeichen auf jedem Schalter |
| Die Prüfung beim Ersetzen des Plans | Das Ersetzen des Grundrisses oder der Einstellungen aus einer Datei. | Eine Warnung, dass es sich nicht rückgängig machen lässt. Der Plan wird abgelehnt, sobald Reservierungen existieren |
| Die Prüfung der Dateigröße | Eine Datei, die größer ist, als der Space liest: ein Kontoauszug, eine Konfiguration zum Wiederherstellen, eine Lieferanten-E-Rechnung, ein Berichtsentwurf oder Layout, die Bewertungen des Buchhalters. Sie wird abgelehnt, bevor sie gelesen wird, und nichts ändert sich. Die Grenzen sind **Größte Kontoauszugsdatei** (5 MiB, sofern nicht geändert), **Größte Konfigurationsdatei zum Wiederherstellen** (10 MiB), **Größte Lieferanten-E-Rechnungsdatei** (10 MiB), **Größte Berichtsentwurfsdatei** (2 MiB) und **Größte Bewertungsdatei** (2 MiB); der Plattformbetreiber legt sie fest. | „Die Datei ist größer, als diese Stelle liest. Nichts wurde geändert.“ Die Grenzen: [Profile](app:/profiles) → **Alle Arbeitsbereiche (Plattformbetreiber)** → **Plattform-Einstellungen (Standardwerte)**, unter **Geschäft** und **Abrechnungsläufe** |

**Gut zu wissen**

- **Einrichtung dieses Workspace** ist eine Liste, keine Sperre. Sie hindert Sie nie daran, etwas einzuschalten.
- Die meisten Schutzmechanismen greifen, wenn Sie versuchen auszustellen, zu zahlen oder zu buchen, nicht wenn Sie eine Einstellung wählen. Deshalb gibt es die Prüfung unten.
- Der Posteingang des Inhabers ([Was auf Sie wartet](help:user.collaborate.attention)) meldet nur die erforderlichen Bereiche und die zurückgehaltenen Funktionen. Die optionalen Bereiche bleiben in der Bereitschaftsliste: Lesen Sie sie selbst.

**Siehe auch:** [Funktionen vermeiden, die sich widersprechen](help:setup.features.consistency) · [Ihren Space prüfen](help:setup.place.check)

### Die Fehler, die die Schutzmechanismen nicht erkennen

**Zielgruppe:** Inhaber · Mitinhaber · Abrechnungsadministrator:in

Sie möchten die ehrliche Liste dessen, was in Ihrer Verantwortung bleibt. Das sind Konfigurationen, die die App Sie anlegen lässt, ohne zu warnen. Für jede gibt es einen Weg, sie von Hand zu vermeiden.

| Fehler | Warum nichts ihn verhindert | Vermeiden Sie ihn durch |
|---|---|---|
| Ein Land außerhalb der Europäischen Union, des Vereinigten Königreichs, der Schweiz und Kanadas wählen und Rechnungen erwarten | Die App bietet mehr Länder und Steuersätze an, als sie Rechnungen ausstellt. In Spanien, Italien, Polen und Rumänien stellt sie aus, sobald die nationale Rechnungsplattform für Ihren Betrieb geöffnet ist. Bei der Länderwahl sagt Ihnen das nichts. | Entscheiden, bevor Sie Mitgliedern eine Rechnung versprechen. Anderswo bleiben die Kontoauszüge in der App, und Rechnungen stellen Sie außerhalb aus. |
| Umsatzsteuerpflichtig sein, ohne dass ein Satz gilt | Die Ausstellung wird abgelehnt, aber erst bei der ersten Rechnung. Die Beschreibung von **USt-Verwaltung** und die Warnung auf dem Bildschirm der rechtlichen Identität sagen es; vorher hält Sie nichts auf. Ist **USt-Verwaltung** aus, ist die Konfiguration verborgen, die gespeicherten Sätze gelten aber weiter. | Den Satz unter [USt](app:/vat) vor dem ersten Monatsabschluss ergänzen und eine Probe-Rechnung ausstellen. |
| **Online-Zahlungen** an, ohne Anbieter | Sie können es einschalten; der fehlende Anbieter erscheint nur als Punkt in der Bereitschaftsliste. | Zuerst den Anbieter verbinden, dann einschalten. |
| **Rechnungen** an, ohne rechtliche Identität | Die Funktion ist vom ersten Tag an an. Die Bereitschaftsliste markiert die Identität mit **Vor der Rechnungsstellung nötig**, und Was auf Sie wartet meldet sie, aber nichts hindert Sie daran, Mitglieder einzuladen und einen Monat laufen zu lassen; die Ablehnung kommt bei der Ausstellung. | Die Identität eintragen, bevor Sie Mitgliedern sagen, dass sie Rechnungen bekommen. |
| Eine Regel, die mehr Validierer braucht, als Sie haben | Der Editor lässt Sie eine Regel speichern, die über der Zahl der verfügbaren Personen liegt. Die Bereitschaftsliste markiert dann **Rollen und wer Anfragen bestätigt** als erforderlich, gleich welche Art von Anfrage, aber Anfragen, die vor Ihrer Korrektur angelegt wurden, können nicht abgeschlossen werden und laufen nach sieben Tagen ab. | Nach jeder Regel die aktiven Inhaber und Administratoren zählen. Siehe [Anfragen vermeiden, die ewig warten](help:setup.people.stuck). |
| Mitglieder, die den Plan nicht öffnen können | In einem neuen Space ist die Karte **Benutzer** unter [Rollen](app:/roles) leer. Die Bereitschaftsliste markiert **Was Mitglieder dürfen**, bis Mitglieder **Buchen und Reservierungen nutzen** halten, prüft aber nur diese eine: Die fünf anderen alltäglichen Berechtigungen kreuzen Sie selbst an. | Die alltäglichen Berechtigungen ankreuzen und einmal mit einem zweiten Konto beitreten. |
| Ein Space, der aus einer Vorlage entsteht | Eine Vorlage übernimmt nie die Identität, die Bankverbindung, Standorte oder Einladungen. | Den Bereich **Angaben, die Ihre Funktionen brauchen (Identität, Bank, Plattformen)** als To-do-Liste behandeln. |
| Eine Einstellungsdatei, die mehr verspricht, als sie hält | Die Datei enthält die Rollenmatrix mit allen Berechtigungen, Ihre eigenen Rollen, jede Validierungsregel, die Rechnungs- und Mitgliedsnummerierung und die Preise des ganzen Space; nicht aber die Mitglieder, den Umsatzsteuerzeitraum, den Namen des Space oder die Zugangsdaten zur E-Rechnung. Ist **Konfiguration in der Raumdatei** im Ziel aus, fragt der Import zuerst: **Aktivieren und übernehmen** oder **Ohne Konfiguration importieren**. Ein Plan wird nicht ersetzt, sobald Reservierungen existieren. | Das, was sie nicht enthält, von Hand neu eintragen und die Vorschau lesen, bevor Sie auf **Ersetzen und importieren** tippen. |
| Mahnungen, die nie laufen | Sie laufen jeden Morgen auf dem Server, sofern die Installation Aufgaben plant (pg_cron); sonst, wenn ein Administrator die Finanzen öffnet. Der Schalter und die Funktionsbeschreibung sagen es, können aber nicht erkennen, was für Ihre Installation zutrifft. Sie bleiben auch stumm, wenn **Automatische Zahlungserinnerungen** aus ist. | Den Betreiber fragen, ob es den Scheduler gibt, und selbst die Finanzen öffnen, wenn nicht. Siehe [Automatische Mahnungen](help:user.money.reminders.automatic). |
| Die Zeitzone ändern, sobald Geld im Spiel ist | Der Server sperrt Währung und Land, sobald der Space ein Dokument ausgestellt oder Geld erfasst hat, nicht aber die Zeitzone, in der jeder Arbeitstag, jeder halbe Tag und jeder Schließtag gezählt wird. | Sie am ersten Tag wählen. Siehe [Schwer rückgängig zu machende Entscheidungen](help:setup.before.permanent). |
| Eine Nummerierung oder ein Umsatzsteuerzeitraum, der nicht zum Format Ihres Steuerberaters passt | Die App vergleicht sie nicht mit dem Buchhaltungsexport des Landes. | Ihren Steuerberater vor der Ausstellung nach dem Nummernformat und dem Export fragen, den er nutzt. Siehe [Buchhaltungsexporte](help:user.invoicing.accounting-export). |
| Einen Test für den echten Space halten | Über das Wasserzeichen auf gedruckten Dokumenten hinaus ist der Unterschied leicht zu übersehen. | Vor dem Handeln auf das Banner des Test-Space und die in [Ich](app:/me) angezeigte Seite achten. |

**Gut zu wissen**

- Ein Kiosk ohne Kiosk-Mitglied, eine Standortfunktion ohne Standort, Push ohne Push-Dienst: [Funktionen vermeiden, die sich widersprechen](help:setup.features.consistency).
- Die App ist bei Rechnungen strenger, als es aussieht, und bei allem anderen lockerer. Stellen Sie im Zweifel in einem Test-Space eine Probe-Rechnung aus.

**Siehe auch:** [Ein gefahrloser Probelauf](help:setup.money.dry-run)

### Die Prüfung vor dem Start

**Zielgruppe:** Inhaber · Mitinhaber

Sie wollen einen Beleg, kein Gefühl, bevor Sie öffnen. Einunddreißig Prüfpunkte, in drei Stufen. Führen Sie *Öffnen* durch, bevor Sie jemanden einladen, *Betreiben*, bevor Sie etwas zu Geld versprechen, *Wachsen*, bevor die erste Rechnung hinausgeht. Tun Sie es zuerst in einem Test-Space, mit einer zweiten Person.

*Öffnen: ein Ort, an dem man buchen kann*

| # | Prüfpunkt | Wo | So sieht es richtig aus |
|---|---|---|---|
| 1 | Land, Währung, Zeitzone | [Workspace](app:/workspace-settings?section=general), **Allgemeine Angaben** | Atelier du Marché: Frankreich, EUR, Europe/Paris, festgelegt vor dem ersten Dokument oder der ersten Zahlung, danach sind Währung und Land gesperrt |
| 2 | Sprache des Workspace | Derselbe Bildschirm | Die Sprache, in der Ihre Einladungen geschrieben sind |
| 3 | Öffnungstage und -zeiten | [Verfügbarkeit](app:/availability) | Die Tage, an denen Sie öffnen, sind angekreuzt; die Zeiten passen zum Tag |
| 4 | Schließtage | Verfügbarkeit, Schließtage | Feiertage und Schließungen der nächsten Monate sind eingetragen, vor dem ersten Monatsende |
| 5 | Mindestens ein Platz | [Workspace-Editor](app:/editor) | Jeder Raum, den Sie vermieten, hat Plätze |
| 6 | Bereitschaft | **Einrichtung dieses Workspace** | Unter **Öffnungstage, Zeitzone und Währung**, **Buchbare Plätze im Grundriss** und **Was Mitglieder dürfen** braucht nichts eine Konfiguration |
| 7 | Sie haben einen Platz gebucht | [Reservieren](app:/reserve) | Der Platz wird gebucht, eingecheckt und storniert, ohne Überraschung |
| 8 | Die Workspace-ID | [Workspace-ID & QR](app:/workspace-code) | Die ID lässt sich laut aussprechen; der QR-Code ist gedruckt |
| 9 | Alltägliche Berechtigungen | [Rollen](app:/roles) | **Benutzer** hält die sechs alltäglichen Berechtigungen, darunter **Buchen und Reservierungen nutzen** |
| 10 | Ein zweites Konto ist beigetreten | Ein anderes Gerät | Es wurde genehmigt und konnte den Plan öffnen und buchen |
| 11 | Mehr als eine Person kann handeln | [Mitglieder & Tarife](app:/members) | Ein Inhaber plus ein Mitinhaber oder ein Administrator, alle **Aktiv** |
| 12 | Zahl der Validierungen | [Validierungsregeln](app:/validation) | Keine Regel verlangt mehr Validierer als aktive Inhaber und Administratoren; **Rollen und wer Anfragen bestätigt** braucht keine Konfiguration |
| 13 | Die Einladung in jeder Sprache | **Gemeinschaft und Einladungen** | Sie haben jede Version einmal gelesen; kein Platzhalter bleibt unausgefüllt |
| 14 | Die Seite, auf der Sie sind | [Ich](app:/me) | Das Banner des Test-Space wird angezeigt oder nicht, wie beabsichtigt |

*Betreiben: Menschen zahlen und Rollen halten*

| # | Prüfpunkt | Wo | So sieht es richtig aus |
|---|---|---|---|
| 15 | Gebührenbänder | [Abrechnung](app:/billing) | Jeder Anteil, den ein Mitglied wählen kann, fällt in ein Band; keine Lücke zwischen 0 und 100 Prozent |
| 16 | Angebotene Tarife | Abrechnung, Stufen | Nur die Tarife, die Sie verkaufen wollen |
| 17 | Womit neue Mitglieder starten | **Neue Mitglieder**, im Workspace | Das Abo und die Regel bei aufgebrauchten Tagen sind die von Ihnen gewählten |
| 18 | Pakete und Leistungen | Abrechnung, [Leistungen](app:/services) | Namen und Preise lesen sich für ein Mitglied richtig |
| 19 | Wie Mitglieder bezahlen | **Wie Mitglieder bezahlen** in der Bereitschaftsliste | Der Bereich steht auf **Bereit**, und die erwartete Bankverbindung (IBAN, Verwendungszweck) wird in den Einstellungen angezeigt; ein Anbieter allein setzt ihn ebenfalls auf bereit |
| 20 | Online-Zahlungen | [Funktionen](app:/features) | Aus, außer ein Anbieter ist verbunden |
| 21 | Administratoren | Mitglieder & Tarife | Jeder ist eine Person, der Sie die Daten aller Mitglieder anvertrauen würden |
| 22 | Administrator-Karte der Matrix | Rollen | Sie können jedes Häkchen lesen und vertreten |
| 23 | Wer wird worüber informiert | [Wie Mitglieder informiert werden](help:setup.notify.members) | Mitglieder finden alles unter **Ereignisse**; Push nur, wenn der Betreiber es eingerichtet hat |
| 24 | Kiosk und Ausweise | [Funktionen](app:/features) | Aus, oder ein Kiosk-Mitglied existiert und Ausweise sind ausgegeben |
| 25 | Standorte | Funktionen | Aus, oder mindestens ein Standort existiert |
| 26 | Zurückgehaltene Funktionen | **Funktionen**, **Braucht Aufmerksamkeit** | Der Filter zeigt keinen Prozess, und Was auf Sie wartet hat keine Zeile über wartende Funktionen |

*Wachsen: Rechnungen, Steuern und Unterlagen*

| # | Prüfpunkt | Wo | So sieht es richtig aus |
|---|---|---|---|
| 27 | Rechtliche Identität | [Rechtliche Identität & E-Rechnung](app:/legal-identity) | **Rechtliche Identität und Adresse des Space** steht auf **Bereit**, und **Vor der Ausstellung bitte ergänzen** zeigt nichts, wenn Sie eine Probe-Rechnung beginnen |
| 28 | Steuerregime und Sätze | [USt](app:/vat) | Das Regime ist das, das Ihr Steuerberater genannt hat; für Ihren Standard gilt ein Satz |
| 29 | Nummernformat | [Nummernkreise](app:/settings/number-sequences) | Sie haben die Vorschau gelesen, und Ihr Steuerberater ist einverstanden |
| 30 | Eine Probe-Rechnung | Test-Space, Monatsabschluss-Assistent | Sie wurde ausgestellt, in jeder Sprache, die Ihre Mitglieder lesen, ohne fehlenden Punkt |
| 31 | Ein aktueller Export | **Export und Wiederherstellung** | „Ein aktueller Export ist erfasst“ |

**Schritte**

1. Drucken Sie die drei Tabellen aus oder kopieren Sie sie in Ihre Notizen.
2. Gehen Sie *Öffnen* durch und haken Sie jede Zeile ab, wenn Sie die Spalte *So sieht es richtig aus* sehen, nicht wenn Sie sich daran erinnern.
3. Tun Sie dasselbe für *Betreiben* und *Wachsen* im Test-Space, für die Zeilen von *Wachsen* mit Ihrem Steuerberater.
4. Wiederholen Sie die Zeilen, die sich geändert haben, wenn Sie in den echten Space wechseln. Eine Vorlage oder eine Einstellungsdatei übernimmt nicht alle.

**Ergebnis** Eine Liste, die Sie jemandem zeigen können, und ein Space, den Sie arbeiten gesehen haben, bevor jemand von ihm abhängt.

**Siehe auch:** [Woche 0 bis Woche 4](help:setup.training.overview) · [Ein gefahrloser Probelauf](help:setup.money.dry-run) · [Die Reihenfolge, der Sie folgen](help:setup.reports.sequence)

### Die Monatsroutine

**Zielgruppe:** Inhaber · Administrator:in · Abrechnungsadministrator:in

Sie möchten eine kurze Gewohnheit, die den Space stimmig hält, in zehn Minuten am Monatsende.

**Schritte**

1. Öffnen Sie **Einrichtung dieses Workspace**. Jeder Bereich steht weiter auf **Bereit** oder **Hier nicht nötig** oder wurde bewusst beiseitegelegt.
2. Öffnen Sie [Ereignisse](app:/events). **Zu entscheiden** ist leer oder klein, und kein Mitglied ist länger als ein, zwei Tage **Ausstehend**.
3. Zählen Sie das Team neu. Wer gegangen ist oder pausiert, kann eine Regel zu knapp machen. Siehe [Anfragen vermeiden, die ewig warten](help:setup.people.stuck).
4. Schließen Sie den Monat: Schließtage sind eingetragen, der Monatsabschluss-Assistent ist durchgelaufen, Zahlungserinnerungen sind hinausgegangen (automatisch jeden Morgen oder beim Öffnen der Finanzen, wo die Datenbank keinen Scheduler hat). Siehe [Der Monatsabschluss-Assistent](help:user.invoicing.wizard).
5. Ziehen Sie den Datenexport und öffnen Sie **Funktionen**, um zu prüfen, dass nach den Änderungen des Monats kein Prozess Aufmerksamkeit braucht.

**Gut zu wissen**

- Schreiben Sie das Datum des letzten Durchlaufs in die erste Zeile Ihrer Notizen; so weiß die nächste Person, wann es zuletzt stimmte.
- Alles, was im Monat an der Rollenmatrix oder an einer Validierungsregel geändert wurde, ist eine weitere Prüfung der Zeilen 9, 11 und 12 der Prüfung wert.

**Ergebnis** Ein Space, der bleibt, was Sie eingerichtet haben.

**Siehe auch:** [Die Prüfung vor dem Start](help:setup.consistent.audit)

### Wenn etwas falsch aussieht

**Zielgruppe:** Inhaber · Mitinhaber · Administrator:in

Sie möchten wissen, was Sie in welcher Reihenfolge versuchen und wen Sie fragen.

![](assets/help/images/setup-consistent-recovery-export.de.b8fa17aa9.jpg)

**Schritte**

1. Lesen Sie die Meldung auf dem Bildschirm. Die meisten sagen, was zu tun ist.
2. Prüfen Sie die Seite. Sehen Sie auf das Banner des Test-Space und auf die in [Ich](app:/me) angezeigte Seite. Auf der Testseite gedruckte Dokumente tragen ein Wasserzeichen, und dort wird nichts geschuldet; die echte Seite stellt Rechnungen aus, die geschuldet sind.
3. Prüfen Sie [Funktionen](app:/features) und [Rollen](app:/roles): Eine fehlende Funktion ist eine Funktion, die aus ist, oder eine Berechtigung, die niemand angekreuzt hat.
4. Öffnen Sie **Einrichtung dieses Workspace** und lesen Sie den Bereich, der zum Symptom passt.
5. Bereiten Sie **Supportdetails** unter [Hilfe](app:/help) vor: Wählen Sie **Letzte Stunde** oder **Letzte 24 Stunden**, **Vorschau vorbereiten**, lesen Sie sie, **Speichern** Sie und senden Sie die Datei. Sie enthält nur Zahlen und Prüfungen, keine Identitäten, Zugangsdaten oder Geschäftsdaten.
6. Ziehen Sie vor jeder größeren Änderung den Datenexport (unten).

*Wen Sie fragen*

| Worum es geht | Fragen Sie |
|---|---|
| Eine Einstellung Ihres Space, eine Regel, eine Rolle | Sich selbst, dann Ihren Mitinhaber |
| Eine Rechnung, die Umsatzsteuer, eine Nummer | Ihren Steuerberater, mit der Probe-Rechnung |
| Ein Bereich, der **Wartet auf jemand anderen** oder **Der Serverbetreiber** sagt | Den Betreiber Ihrer Installation |
| Ein Assistent, der nicht genehmigt ist | Einen Datenbankadministrator |
| Ein Fehler, den Sie sich nicht erklären können | Den Support, mit der Support-Datei |

*Der Wiederherstellungsexport*

1. Öffnen Sie [Berichte](app:/reports?section=documents) und wählen Sie **Workspace-Dokumente**.
2. Tippen Sie auf **Daten exportieren (Excel)**. Dafür brauchen Sie die Funktion **Datenexport (Excel)** und die Berechtigung **Buchhaltung und Daten exportieren**. Sie erhalten eine ZIP-Datei: eine Arbeitsmappe mit einem Blatt je Datensatz, ein Manifest mit der Zeilenzahl und die gespeicherten Dateien.
3. Tippen Sie auf **Konfiguration exportieren (PDF)** für eine Aufzeichnung der Parameter und, im **Workspace**, auf **Workspace exportieren (XML)** für Plan und Einstellungen.

**Gut zu wissen**

- Ein abgeschlossener Datenexport wird erfasst; der Bereich **Export und Wiederherstellung** der Bereitschaftsliste zeigt das 90 Tage lang an und meldet dann, dass der Export älter ist.
- Das PDF ist eine Aufzeichnung, keine Sicherung. Nur das XML lässt sich wieder importieren, und es enthält nie Mitglieder oder Geldbeträge.
- Bewahren Sie die Datei an einem Ort auf, den nur Sie öffnen können: Sie enthält Ihre Mitglieder.

**Siehe auch:** [Supportdetails](help:user.advanced.support) · [Wenn etwas nicht funktioniert](help:user.advanced.troubleshooting) · [Die Daten exportieren (Excel)](help:user.workspace.export.excel)

### Was sich nicht rückgängig machen lässt

**Zielgruppe:** Inhaber · Mitinhaber · Abrechnungsadministrator:in

Sie möchten eine Seite, die sagt, wo Sie langsamer werden sollten. Die vollständige Liste mit dem, was Sie stattdessen tun können, steht unter [Schwer rückgängig zu machende Entscheidungen](help:setup.before.permanent). Dies ist die Zusammenfassung.

> **Achtung** Eine ausgestellte Rechnung ändert sich nie, und ihre Nummer wird nie wiederverwendet. Ein Fehler wird mit einer Stornierung, einer Gutschrift oder einem Erstattungsantrag korrigiert, nicht mit einer Bearbeitung.

| Entscheidung | Endgültig ab | Behandelt in |
|---|---|---|
| Format und Reihenfolge der Rechnungsnummer | Der ersten ausgestellten Rechnung | [Schwer rückgängig zu machende Entscheidungen](help:setup.before.permanent) |
| Der abgerechnete Monat eines Mitglieds | Dem Moment, in dem die Rechnung ausgestellt wird | [Geld](help:setup.money.permanent) |
| Rechtliche Angaben auf der Rechnung | Der ersten ausgestellten Rechnung | [Die Reihenfolge, der Sie folgen](help:setup.reports.sequence) |
| Steuerregime und Sätze | Sätze werden nach Datum versioniert und nie bearbeitet; eine eingereichte Voranmeldung wird nie neu berechnet | [Geld](help:setup.money.permanent) |
| Land und Währung | Vom Server gesperrt, sobald der Space ein Dokument ausgestellt oder Geld erfasst hat: Beträge werden nicht umgerechnet | [Schwer rückgängig zu machende Entscheidungen](help:setup.before.permanent) |
| Zeitzone | Nie gesperrt, aber die Tage werden in ihr gezählt: Wählen Sie sie am ersten Tag | [Schwer rückgängig zu machende Entscheidungen](help:setup.before.permanent) |
| Ersetzen des Grundrisses | Wird abgelehnt, sobald eine Reservierung existiert; das Löschen eines Stockwerks entfernt, was darauf ist | [Schwer rückgängig zu machende Entscheidungen](help:setup.before.permanent) |
| Die Workspace-ID | Wenn Sie sie ändern, hört die alte sofort auf zu funktionieren; drucken Sie den QR-Code neu | [Wie Menschen beitreten](help:setup.people.join) |
| Eigentümerschaft | Ein Inhaber kann sie abgeben; es gibt keine Einladung zum Inhaber | [Mitinhaber](help:setup.people.coowner) |
| Eine Änderung an der Matrix oder an einer Validierung | Sie wird als Ereignis erfasst und wirkt sofort für alle | [Die Rollenmatrix](help:setup.people.matrix) |
| Test oder echt | Ein echter Space stellt Rechnungen aus, die geschuldet sind | [Bevor Sie beginnen](help:setup.before.overview) |
| Ein geteilter Export | Eine geteilte Datei lässt sich nicht zurückrufen | [Wenn etwas falsch aussieht](help:setup.consistent.wrong) |

**Gut zu wissen**

- Eine Funktion auszuschalten löscht nie Daten.
- Eine Datei mit Zugangsdaten ist keine Sicherung. Halten Sie Tokens aus jeder Datei heraus, die Sie versenden.

**Ergebnis** Sie wissen, welche Zeilen Sie zweimal lesen sollten.

**Siehe auch:** [Bevor Sie beginnen](help:setup.before.overview)

## In vier Wochen lernen

**Zielgruppe:** Inhaber · Mitinhaber

Sie müssen DesKilo nicht verstehen, bevor Sie anfangen. Sie müssen es in der richtigen Reihenfolge verstehen und jeden Schritt dort üben, wo ein Fehler nichts kostet. Dieses Kapitel ist ein Vier-Wochen-Pfad mit etwa einer halben Stunde pro Tag, mit einer Woche Umschauen vorab. Jede Woche endet mit einer Checkliste: Sind alle Kästchen angekreuzt, machen Sie weiter.

Die Regel des ganzen Pfads: *an der Demo lernen, in einem Test-Space aufbauen und erst dann den echten Space anfassen.*

### Woche 0: Die Demo erkunden

**Zielgruppe:** Inhaber

Sie möchten das fertige Produkt sehen, bevor Sie Entscheidungen treffen. Der Demo-Workspace *Atelier du Marché* ist erfunden, für alle offen und ändert nichts Echtes.

**Schritte**

1. Tippen Sie auf dem Anmeldebildschirm auf **Den Demobereich erkunden** und dann auf **Loslegen**. Sind Sie bereits angemeldet, tippen Sie stattdessen bei einem Einrichtungsschritt auf **In der Demo ausprobieren**: Sie bleiben angemeldet, und die Demo öffnet sich bei diesem Schritt. Siehe [Der Demo-Workspace](help:user.advanced.demo).
2. Wechseln Sie mit **Ansicht als** zwischen **Inhaber**, **Administrator:in** und **Mitglied**, und schauen Sie einmal durch **Das Kiosk-Tablet**, das Wandtablet, an dem Mitglieder einchecken. Machen Sie unten die drei Übungen jeder Person.
3. Tippen Sie auf **Demo zurücksetzen** und bestätigen Sie, wenn Sie den Anfangszustand wiederhaben möchten: Was Sie dort getan haben, geht verloren.
4. Haben Sie die Demo aus Ihrem Bereich geöffnet, tippen Sie am Ende auf **Zurück zu meinem Bereich**: Sie kehren zum selben Einrichtungsbildschirm zurück, mit den noch nicht angewendeten Auswahlen. Änderungen in der Demo erreichen nie Ihren Bereich.

*Als Mitglied*

| Übung | Erwartetes Ergebnis |
|---|---|
| Buchen Sie auf dem Plan einen Platz für morgen. Siehe [Einen Platz buchen](help:user.reserve.book). | Der Platz wird auf Ihrem Plan zu *Reserviert*, und die Buchung steht in Ihrem Kalender. |
| Öffnen Sie Ihren Kontoauszug. Siehe [Der Kontoauszug](help:user.money.statement). | Sie sehen, was Sie für den Zeitraum schulden, bezahlt haben und offen ist. |
| Senden Sie eine Nachricht an ein anderes Mitglied. Siehe [Nachrichten](help:user.collaborate.messages). | Die Nachricht erscheint in der Unterhaltung mit einem einfachen Haken (gesendet); ein doppelter Haken erscheint, wenn die andere Person sie öffnet. |

*Als Administrator:in*

| Übung | Erwartetes Ergebnis |
|---|---|
| Öffnen Sie die Mitgliederliste und lesen Sie die Seite eines Mitglieds. | Sie sehen Tarif, Status und Konto. |
| Beantworten Sie den offenen Antrag eines anderen Mitglieds (zum Beispiel Brunos zusätzliche Halbtage). Siehe [Validierungsregeln](help:user.validation.overview). | Der Antrag verschwindet aus Ihrer Liste, und sein Status ändert sich für die antragstellende Person. Ein Antrag, den Sie selbst gestellt haben, wie das Druckerpapier, wartet auf den Inhaber; andere brauchen vielleicht auch den Inhaber und bleiben offen. |
| Öffnen Sie das [Rechnungsregister](app:/invoice-register) und lesen Sie eine Rechnung. | Sie sehen die Zeilen, den Status und ein Integritätszeichen. |

*Als Inhaber*

| Übung | Erwartetes Ergebnis |
|---|---|
| Öffnen Sie [Funktionen](app:/features) und lesen Sie die Karten zweier Prozesse. Siehe [Funktionen und Prozesse](help:user.features.processes). | Sie sehen, welche Fähigkeiten an sind und welche auf eine Voraussetzung warten, und warum. |
| Öffnen Sie [Rollen](app:/roles) und vergleichen Sie **Administrator** mit **Inhaber**. | Der Inhaber hält jede Berechtigung, der Administrator einen Teil davon. |
| Beantworten Sie den Ausgabenantrag der Administratorin für das Druckerpapier. Siehe [Validierungsregeln](help:user.validation.overview). | Der Antrag verschwindet aus Ihrer Liste, und die Administratorin sieht ihn von Ihnen bestätigt. |
| Öffnen Sie den Berichtseditor und öffnen Sie die **Schnellvorschau** einer Rechnung. Siehe [Der Berichtseditor](help:user.money.reports.editor). | Sie sehen eine Rechnung, gesetzt mit der Vorlage, die Sie bearbeiten. |

*Sie sind fertig, wenn*

- [ ] Sie in einem Satz sagen können, was jede der drei Personen sieht, was die anderen nicht sehen.
- [ ] Sie gefunden haben, wo eine Anfrage validiert, wo eine Rechnung gelesen und wo eine Funktion geschaltet wird.
- [ ] Sie drei Dinge aufgeschrieben haben, die Sie in Ihrem eigenen Space wollen, und drei, die Sie nicht wollen.

**Siehe auch:** [Erste Schritte](help:user.start.get-started) · [Die Wörter der App](help:user.advanced.glossary)

### Woche 1: Öffnen

**Zielgruppe:** Inhaber

Sie bauen den Ort und seine Öffnungszeiten in einem Test-Space auf, sodass ein Mitglied buchen könnte. Noch wird nichts in Rechnung gestellt.

**Schritte**

1. Legen Sie einen eigenen Test-Space an oder betreten Sie die Testseite Ihres Space. Siehe [Einen Workspace erstellen](help:user.start.create) und [Wofür ein Test-Space da ist](help:user.advanced.test-space).
2. Legen Sie Land, Währung, Zeitzone und Sprache fest. Siehe [Land](help:user.workspace.settings.country).
3. Zeichnen Sie im [Space-Editor](app:/editor) eine Ebene mit einem Raum und drei Plätzen. Siehe [Der Grundriss-Editor](help:user.space.overview).
4. Wählen Sie die Öffnungstage, die Granularität und die Arbeitszeiten. Siehe [Öffnungstage](help:user.workspace.availability.open-weekdays).
5. Fügen Sie einen Schließtag hinzu. Siehe [Schließtage](help:user.workspace.availability.closure-days).
6. Behalten Sie die Standardfunktionen. Öffnen Sie [Funktionen](app:/features) nur, um zu lesen, was an ist.
7. Buchen Sie als Sie selbst und checken Sie dann ein und aus. Siehe [Ein- und auschecken](help:user.reserve.check-in).
8. Haken Sie unter [Rollen](app:/roles) die Alltagsberechtigungen auf der Karte **Benutzer** an, teilen Sie dann die Workspace-ID mit einer Person und lassen Sie sie beitreten. Siehe [Die Workspace-ID](help:user.workspace.code).

**Gut zu wissen**

- Ein Space ist buchbar, sobald er eine Zeitzone, eine Währung, mindestens einen Öffnungstag und mindestens einen Platz hat und Mitglieder **Buchen und Reservierungen nutzen** halten. Alles andere kann warten.
- Ein Grundriss lässt sich nicht mehr durch einen Import ersetzen, sobald eine Reservierung existiert.

*Sie sind fertig, wenn*

- [ ] Eine zweite Person den Space mit seiner ID gefunden und ohne Ihre Hilfe einen Platz gebucht hat.
- [ ] Sie erklären können, warum der Plan einen Platz als *Reserviert*, *Frei* oder *Gesperrt* zeigt.
- [ ] Sie Ihre Öffnungsregeln auswendig kennen: Tage, Zeiten, Halbtagsgrenze.

**Siehe auch:** [Arbeitszeiten](help:user.workspace.availability.working-hours) · [Buchungsregeln](help:user.workspace.availability.policies)

### Woche 2: Betreiben

**Zielgruppe:** Inhaber · Administrator:in

Sie entscheiden, wer was darf, was jedes Mitglied zahlt und wer worüber informiert wird. Sie tun das mit einer zweiten Person, weil sich Regeln erst zeigen, wenn jemand anderes ihnen begegnet.

![](assets/help/images/setup-training-roles.de.b8fa17aa9.jpg)

**Schritte**

1. Spielen Sie mit einer zweiten Person eine Validierung durch. Machen Sie sie zum Administrator, legen Sie für Buchungen eine erforderliche Validierung fest, buchen Sie dann als Mitglied und lassen Sie den Administrator bestätigen. Siehe [Validierungsregeln](help:user.validation.overview) und [Rollen](help:user.roles.space).
2. Erhöhen Sie die erforderliche Zahl auf zwei und sehen Sie, wie die Anfrage wartet. Senken Sie sie dann wieder. Eine Regel, die mehr Validierer braucht, als es gibt, lässt Anfragen ewig warten.
3. Schreiben Sie die Tarife zuerst auf Papier: Abo-Stufen in Prozent, das Gebührenband jeder Stufe, den Preis über das Kontingent hinaus. Tragen Sie sie dann in der Abrechnung ein und weisen Sie dem Mitglied die Stufe unter Mitglieder & Tarife zu. Siehe [Mitglieder & Tarife](help:user.members.subscription).
4. Geben Sie der zweiten Person eine Stufe und lassen Sie sie über ihr Kontingent hinaus buchen. Lesen Sie den Kontoauszug.
5. Testen Sie die Benachrichtigungen: eine Nachricht, eine offene Anfrage, eine stornierte Buchung. Siehe [Benachrichtigungen](help:user.collaborate.notifications).
6. Öffnen Sie [Rollen](app:/roles) und prüfen Sie, was ein Administrator darf. Entfernen Sie eine Berechtigung und sehen Sie, was für ihn verschwindet.

**Gut zu wissen**

- Benachrichtigungen in der App funktionieren sofort. Push-Benachrichtigungen brauchen zusätzlich die Einrichtung durch den Betreiber, sodass ein Test auf einem Handy nichts zeigen kann. Fragen Sie Ihren Betreiber.
- Automatische Zahlungserinnerungen laufen einmal täglich auf dem Server, wenn die Installation ihren Scheduler hat, und auch, wenn eine berechtigte Person die Finanzen öffnet.

*Sie sind fertig, wenn*

- [ ] Sie gesehen haben, wie eine Anfrage die von Ihnen eingerichtete Validierung durchläuft, und eine, die wartet.
- [ ] Ihre Tarife auf ein Blatt passen und der Kontoauszug des Test-Mitglieds zu Ihrer Rechnung passt.
- [ ] Sie wissen, wer worüber informiert wird.

**Siehe auch:** [Validierungsregeln](help:user.validation.overview) · [Rollen und Berechtigungen](help:user.roles.matrix)

### Woche 3: Wachsen

**Zielgruppe:** Inhaber · Abrechnungsadministrator:in

Sie stellen die erste Rechnung aus, in zwei Sprachen, im Test-Space, mit Ihrem Steuerberater an Ihrer Seite.

**Schritte**

1. Tragen Sie Ihre rechtliche Identität und Ihr Steuerregime gemeinsam mit Ihrem Steuerberater ein. Siehe [Ihre rechtliche Identität](help:user.money.legal.identity) und [Steuerregime](help:user.money.vat.regime).
2. Schließen Sie einen Monat ab und stellen Sie im Test-Space eine Probe-Rechnung aus. Siehe [Der Monatsabschluss-Assistent](help:user.invoicing.wizard).
3. Öffnen Sie die Rechnung mit dem Layout **Professionell**, dann in einer zweiten Sprache. Siehe [Ein Layout pro Sprache](help:user.money.reports.languages).
4. Exportieren Sie das Register für den Zeitraum in dem Format, das Ihr Steuerberater nutzt. Siehe [Buchhaltungsexporte](help:user.invoicing.accounting-export).
5. Stellen Sie dem Steuerberater drei Fragen: Stimmen die Angaben? Stimmt die umsatzsteuerliche Behandlung? Können Sie die Datei lesen?
6. Schreiben Sie die Antworten auf. Sie werden zur Vorgabe für den echten Space.

**Gut zu wissen**

- Die App stellt Rechnungen in den Mitgliedstaaten der Europäischen Union, im Vereinigten Königreich, in der Schweiz und in Kanada aus; anderswo führen Sie die Kontoauszüge hier weiter und stellen Rechnungen außerhalb der App aus. Sie lehnt die Ausstellung ab, wenn etwas Wesentliches fehlt, und nennt, was fehlt.
- Rechnungen in einem Test-Space tragen ein Wasserzeichen, das darauf hinweist.

> **Achtung** Nach der ersten ausgestellten Rechnung im echten Space ist die Rechnung eingefroren, ihre Nummer kann nicht wiederverwendet werden, und der Monat ist für das Mitglied gesperrt. Korrekturen laufen über eine Stornierung, eine Gutschrift oder eine Erstattung.

*Sie sind fertig, wenn*

- [ ] Eine Probe-Rechnung existiert, in zwei Sprachen, von Ihrem Steuerberater gelesen.
- [ ] Sie eine Datei für den Steuerberater exportiert haben und er sie öffnen konnte.
- [ ] Sie die Antworten schriftlich haben.

**Siehe auch:** [Dokumente und Berichte](help:setup.reports.overview) · [Das Rechnungsregister](help:user.invoicing.register)

### Woche 4: Live gehen

**Zielgruppe:** Inhaber · Mitinhaber

Sie wechseln von der Probe in den echten Space, und Sie tun es nicht allein: Fünf Menschen laden Sie ein zuzusehen.

*Die Checkliste für den Start*

1. Entscheiden Sie, ob Sie Ihren Test-Space als Probeseite behalten oder den echten Space anlegen. Hat der Space zwei Seiten, stellen Sie von der Testseite auf die echte bereit. Siehe [Zwischen den beiden Seiten bereitstellen](help:user.advanced.deploy).
2. Legen Sie stattdessen den echten Space an, wiederholen Sie, was funktioniert hat: dasselbe Land, dieselbe Währung und Zeitzone, denselben Plan, dieselben Regeln, Tarife und Rollen. Eine Vorlage, eine Konfigurationsübertragung oder ein Deployment zwischen den beiden Seiten übernimmt das meiste. Siehe [Export, Import und Konfiguration](help:user.workspace.export.space-xml).
3. Tragen Sie Ihre rechtliche Identität im echten Space neu ein. Eine Vorlage übernimmt sie nie; ein Deployment zwischen den beiden Seiten übernimmt sie, aber nie Zugangsdaten. Prüfen Sie sie in jedem Fall.
4. Erklären Sie den Space erst dann zur Produktion, wenn die Rechnungen, die ihn verlassen, wirklich geschuldet sind. Siehe [Die echte oder die Testseite betreten](help:user.advanced.enter-environment).
5. Laden Sie fünf Menschen ein, nicht fünfzig. Siehe [Die Einladungsnachricht](help:user.workspace.settings.invitation-message).
6. Beobachten Sie ihre ersten Buchungen. Öffnen Sie [Reservieren](app:/reserve) und lesen Sie, was die Karte **Erste Schritte** noch verlangt.
7. Ziehen Sie nach einer Woche Bilanz: Welche Frage wurde gestellt, welche Regel hat überrascht, welche Einstellung möchten Sie jetzt ändern.

**Gut zu wissen**

- Zugangsdaten wie E-Rechnungs-Tokens oder Schlüssel von Zahlungsanbietern reisen nie zwischen Spaces. Geben Sie sie neu ein.
- Eine Sicherungskopie vor der ersten Rechnung ist billig. Siehe [Dokumente und Berichte](help:setup.reports.accountant).

*Sie sind fertig, wenn*

- [ ] Fünf echte Menschen gebucht haben, ohne Sie zu fragen, wie.
- [ ] Sie wissen, wo Sie nachsehen, wenn etwas nicht funktioniert.
- [ ] Sie Ihren ersten Monatsabschluss eingeplant haben.

**Siehe auch:** [Ein Space hat zwei Seiten](help:user.advanced.environments)

### Zwanzig Wörter der Einrichtung

**Zielgruppe:** Inhaber · Mitinhaber

Die Entscheidungen, denen Sie begegnen werden, haben Namen. Hier steht, was jeder davon in DesKilo bedeutet.

| Begriff | Bedeutung |
|---|---|
| Granularität | Die Einheit einer Buchung: Halbtag, Tag, Stunde oder Minuten. Sie bestimmt, wie der Plan geschnitten ist. |
| Halbtagsgrenze | Die Uhrzeit, die einen Vormittag von einem Nachmittag trennt, festgelegt mit Beginn und Ende des Arbeitstags. |
| Überschreitung | Nutzung über das Kontingent eines Mitglieds hinaus. Sie wählen: sperren, direkt abrechnen oder Pakete verkaufen. |
| Gebührenband | Der Preis eines Abos, nach dem Prozentsatz des Kontingents, den das Mitglied nimmt. |
| Validierungsbereich | Eine Art von Anfrage mit eigener Regel: eine Buchung, eine Ausgabe, eine Erstattung und andere. |
| Quorum | Die Zahl der Validierer, die eine Anfrage braucht. Mehr, als es Personen zum Validieren gibt, lässt sie warten. |
| Fälligkeit | Der Moment, in dem die Umsatzsteuer entsteht: bei Zahlungseingang, im Monat der Leistung oder mit der Rechnung, wie das Gesetz des Landes es bestimmt, sofern das Unternehmen keine andere Grundlage gewählt hat (Ist-Versteuerung). |
| Neubeginn der Nummerierung | Wie oft die Rechnungsnummer wieder von vorn beginnt. Das darf nicht häufiger sein als das auf der Rechnung gedruckte Datum. |
| Umgebungspaar | Eine Testseite und eine echte Seite eines Space. |
| Vorlage | Eine gespeicherte Einrichtung (Plan, Regeln, Tarife, Rollen), die Sie auf einen neuen Space anwenden können. Sie übernimmt nie Identität oder Zahlungsangaben. |
| Bereitschaft | Die Checkliste in den Workspace-Einstellungen unter **Betrieb**, die sagt, was fehlt, bevor Menschen buchen können und bevor die erste Rechnung ausgestellt wird. |
| Zurückgehalten | Eine Funktion, die an ist, aber auf eine andere wartet, die aus ist. |
| Kiosk | Ein gemeinsamer Bildschirm an der Tür, an dem Mitglieder ein- und auschecken. |
| Ausweis | Eine Karte oder ein Tag, den ein Mitglied zum Einchecken an einem Kiosk vorzeigt. |
| Verwaltetes Profil | Ein Mitglied, das Sie für jemanden ohne Konto führen und später mit einem Code übergeben. |
| Schließtag | Ein Tag, an dem der Space geschlossen ist, etwa ein Feiertag. |
| Wortwahl (Lexikon) | Die Wörter, die Sie in der App ersetzen, damit sie zu Ihrem Ort passen, etwa wie ein Mitglied genannt wird. |
| Wiederherstellungsexport | Eine Kopie der Einstellungen und Daten, die Sie vor einer großen Änderung sichern. Sie erscheint in der Bereitschaftsliste. |
| Angebotene Stufe | Eine Abo-Stufe, die Sie Mitgliedern anbieten. Sie muss existieren, bevor jemand sie wählt. |
| Verkäuferart | Die Art der Organisation, die Sie beim Rechnungsstellen sind. Sie bestimmt die Standardangaben. |

**Siehe auch:** [Die Wörter der App](help:user.advanced.glossary)

### Wo Sie Hilfe bekommen

**Zielgruppe:** Alle

Sie stecken bei einem Feld oder einer Entscheidung fest.

**Schritte**

1. Tippen Sie auf das **?** neben einem Feld. Die Anleitung öffnet sich an diesem Feld.
2. Öffnen Sie die [Hilfe](app:/help) und suchen Sie darin, oder springen Sie über **Inhalt**. Tipps auf Bildschirmen lassen sich mit **Nächster Tipp** durchblättern.
3. Wenn die App selbst versagt, öffnen Sie **Supportdetails** und senden Sie die Vorschau. Siehe [Supportdetails](help:user.advanced.support).
4. Bei einer Entscheidung zu Recht oder Steuern fragen Sie Ihren Steuerberater. Bei Ihrer Installation fragen Sie deren Betreiber. Wie andere Inhaber es gemacht haben, fragen Sie Ihre Community.

**Gut zu wissen**

- Die Anleitung funktioniert offline und in Ihrer Sprache.
- Wenden Sie sich mit der Datei aus **Supportdetails** an den Support. Sie enthält keine Identität und keine Geschäftsdaten.

**Siehe auch:** [Wo es mehr Hilfe gibt](help:user.advanced.help)

### Der Spickzettel

**Zielgruppe:** Inhaber · Mitinhaber

Die gesamte Einrichtung auf einer Seite. *Umkehrbar* sagt Ihnen, ob Sie Ihre Meinung ändern können, nachdem Sie es getan haben.

| Schritt | Wo in der App | Wie lange | Umkehrbar? |
|---|---|---|---|
| 1. Land, Währung, Zeitzone, Sprache | [Workspace-Einstellungen](app:/workspace-settings?section=general) | 5 Minuten | Ja, bis zum ersten Dokument oder zur ersten Zahlung; danach sind Währung und Land gesperrt |
| 2. Grundriss | [Space-Editor](app:/editor) | 30 Minuten | Ja, bis zur ersten Reservierung; danach Objekt für Objekt bearbeiten |
| 3. Öffnungsregeln | Verfügbarkeit | 10 Minuten | Ja |
| 4. Funktionen | [Funktionen](app:/features) | 10 Minuten | Ja. Ausschalten stoppt die neue Nutzung und löscht nichts |
| 5. Rollen und Validierung | [Rollen](app:/roles) | 20 Minuten | Ja, aber eine Regel, die zu viele Validierer braucht, blockiert Anfragen |
| 6. Tarife und Stufen | [Abrechnung](app:/billing) (Stufen werden unter Mitglieder & Tarife zugewiesen) | 1 Stunde | Ja für die Zukunft; ausgestellte Beträge bleiben |
| 7. Rechtliche Identität und Steuerregime | Rechtliche Identität | 1 Stunde mit Ihrem Steuerberater | Vorsicht nach der ersten Rechnung |
| 8. Rechnungsnummerierung und Angaben | Rechtliche Identität | 20 Minuten | Nein, nach der ersten Rechnung |
| 9. Berichtslayouts | [Berichtseditor](app:/report-editor) | 1 Stunde | Ja für neue Dokumente; ausgestellte bleiben |
| 10. Einladungsnachricht | Workspace-Einstellungen | 10 Minuten | Ja |
| 11. Test der Benachrichtigungen | Nachrichten, Anfragen | 20 Minuten | Ja |
| 12. Probe-Rechnung auf der Testseite | Rechnungsstellung | 1 Stunde | Nur auf der Testseite |
| 13. Echter Space oder Bereitstellung | [Ich](app:/me) | 1 Stunde | Vorsicht: Produktion heißt, Rechnungen sind geschuldet |
| 14. Die ersten fünf einladen | Workspace-Einstellungen | 10 Minuten | Ja |

**Siehe auch:** [Die Reihenfolge, der Sie folgen](help:setup.reports.sequence)
