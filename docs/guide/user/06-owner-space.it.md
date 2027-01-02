<!-- anchor: user.space.overview -->
## Il suo spazio, configurato da Lei (Impostazioni dello spazio)

Questo capitolo è per chi gestisce uno spazio: proprietari, comproprietari e gli amministratori a cui affidano le impostazioni. Qui disegna i piani, decide chi può entrare e quando, sceglie quali funzionalità esistono, dà allo spazio il suo aspetto e le sue parole, e ne prende una copia completa.

In questo capitolo:
- [Disegnare piani, stanze e scrivanie](help:user.space.editor.levels)
- [Invitare le persone con l'ID dello spazio di lavoro](help:user.workspace.code)
- [Indicare quando lo spazio è aperto](help:user.workspace.availability.open-weekdays)
- [Attivare e disattivare le funzionalità](help:user.features.processes)
- [Compilare le impostazioni dello spazio di lavoro](help:user.workspace.settings.country)
- [Dare allo spazio i suoi colori e le sue parole](help:user.workspace.settings.wording)
- [Decidere chi può fare che cosa](help:user.roles.matrix)
- [Gestire un tablet a muro e i badge](help:user.kiosk.mode)
- [Tenere una biblioteca di documenti](help:user.documents.add)
- [Esportare e importare lo spazio](help:user.workspace.export.space-xml)

> **Consiglio** La maggior parte delle schermate di questo capitolo si trova nel menu sotto **Spazio di lavoro**, **Disponibilità**, **Funzionalità** e **Ruoli**. Ogni voce compare solo a chi ha il permesso necessario, e alcune solo finché la loro funzionalità è attiva. Un amministratore vede queste schermate solo se il proprietario gli ha dato il permesso nella matrice dei ruoli.

<!-- anchor: user.space.editor.levels -->
### Editor dello spazio: aggiungere, rinominare ed eliminare piani

**Destinatari:** Proprietario · Amministratore

Vuole dare all'edificio i suoi piani, nell'ordine che le persone si aspettano. L'**Editor dello spazio** elenca tutti i piani dello spazio.

<p><img src="images/user-space-editor-levels.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Editor dello spazio](app:/editor), oppure tocchi **Modifica spazio** nella schermata Prenota.
2. Tocchi **Aggiungi piano**, digiti il nome e tocchi **Salva**.
3. Trascini la maniglia a sinistra di un piano per cambiarne l'ordine.
4. Tocchi i tre puntini (**Azioni del piano**) per **Rinomina** o **Elimina** un piano.
5. Tocchi un piano per disegnarci sopra.

**Da sapere**

- Eliminare un piano rimuove tutti gli uffici, le scrivanie e i posti che contiene. La conferma indica che cosa succede alle prenotazioni che li riguardano.
- La riga sotto ogni piano indica se è **Prenotabile per intero** o **Non prenotabile per intero**.
- Senza alcun piano l'editor mostra **Ancora nessun piano. Aggiunga il primo piano del suo spazio.**

**Vedi anche:** [Prenotare un intero piano](help:user.space.editor.level-booking) · [Disegnare stanze, scrivanie e posti](help:user.space.editor.rooms)

<!-- anchor: user.space.editor.level-booking -->
### Permettere ai membri di prenotare un intero piano

**Destinatari:** Proprietario · Amministratore

Vuole che una squadra possa prendere un piano completo per un giorno.

<p><img src="images/user-space-editor-level-booking.it.jpg" width="280"></p>

**Passaggi**

1. Nell'[Editor dello spazio](app:/editor), tocchi il pulsante dei livelli sulla riga del piano.
2. Attivi **Prenotabile per intero**.
3. Digiti il **Prezzo per mezza giornata**.
4. Tocchi **Salva**.

**Da sapere**

- Il pulsante dei livelli è pieno quando il piano è prenotabile per intero.
- Prenotare un intero piano, ufficio o scrivania richiede anche la funzionalità **Prenotazioni di tavolo, ufficio e piano**. Ogni membro deve avere il diritto di prenotare un piano; gli amministratori lo hanno automaticamente. Vedi [Un interruttore di funzionalità](help:user.features.switch). Finché la funzione è disattivata, l'interruttore lo dice, con **Attivare** per chi può attivare le funzioni.

**Vedi anche:** [Proprietà di uffici e scrivanie](help:user.space.editor.office)

<!-- anchor: user.space.editor.rooms -->
### Disegnare stanze, scrivanie e posti

**Destinatari:** Proprietario · Amministratore

Vuole che la piantina sullo schermo assomigli al piano reale. Tutto sta dentro una stanza: disegna una stanza, ci mette le scrivanie, poi mette i posti sulle scrivanie.

<p><img src="images/user-space-editor-rooms.it.jpg" width="280"></p>

**Passaggi**

1. Apra un piano dall'[Editor dello spazio](app:/editor). Un piano vuoto propone **Disegna la prima stanza**.
2. Tocchi **Ufficio** e trascini sulla griglia per disegnare una stanza.
3. Tocchi **Scrivania** e trascini dentro la stanza per disegnare una scrivania.
4. Tocchi **Posto**, poi tocchi una scrivania per aggiungervi un posto.
5. Tocchi **Immagine**, poi tocchi il punto in cui deve andare un'illustrazione.
6. Tocchi un elemento per selezionarlo. La barra in basso offre **Duplica**, **Proprietà** ed **Elimina**.

**Da sapere**

- Toccando una seconda volta lo strumento attivo lo si rimette giù, e la tela torna a selezionare.
- L'app rifiuta una forma che *si sovrappone a un elemento esistente* o che *deve trovarsi completamente all'interno di un ufficio*. I posti si possono collocare solo su una scrivania, e una scrivania piena indica **Non c’è più posto su questo tavolo.**
- Il pulsante con l'immagine in alto a destra imposta, sostituisce o rimuove l'**Immagine di sfondo** del piano, per esempio la scansione della piantina reale.
- Eliminare una stanza elimina anche le sue scrivanie e i suoi posti.

**Vedi anche:** [Proprietà del posto](help:user.space.editor.seat) · [Trasparenza dei tavoli](help:user.workspace.settings.desk-transparency)

<!-- anchor: user.space.editor.office -->
### Dare un nome a un ufficio o a una scrivania e fissarne il prezzo

**Destinatari:** Proprietario · Amministratore

Vuole che una stanza o una scrivania abbia un nome proprio e si possa prenotare in blocco.

<p><img src="images/user-space-editor-office.it.jpg" width="280"></p>

**Passaggi**

1. Selezioni l'ufficio o la scrivania sul piano e tocchi **Proprietà**.
2. Modifichi **Nome dell'ufficio** (o **Nome della scrivania**).
3. Attivi **Prenotabile per intero** se qualcuno può riservarlo per intero, con tutto ciò che contiene.
4. Digiti il **Prezzo per mezza giornata** che compare.
5. Tocchi **Salva**.

**Da sapere**

- Il campo del prezzo compare solo finché l'interruttore è attivo.
- Una stanza prenotabile per intero si può riservare solo finché nulla al suo interno è prenotato.

**Vedi anche:** [Prenotare un intero piano](help:user.space.editor.level-booking) · [Proprietà del posto](help:user.space.editor.seat)

<!-- anchor: user.space.rental -->
### Affittare uno spazio

**Destinatari:** Proprietario · Amministratore fatturazione

Affitta un piano, un ufficio, un tavolo o un posto della sua attività a una società che non è membro, per un numero di ore, mezze giornate, giorni, settimane, mesi o anni, o per un tempo libero, e vuole prenotarlo e addebitarlo in un solo passaggio.

**Passaggi**

1. Attivi **Affitto di spazi** (con **Clienti fatturati**) nella pagina delle funzioni.
2. Apra [Spazi e affitti](app:/money/space-rental), in **Vendite e incassi** o dalla scheda **Tariffe d’affitto** nella pagina **Dati di base**, e tocchi lo spazio in **Spazi e tariffe**. **Aggiungi un prezzo** per ogni riga del suo listino: un’**Unità**, la fascia che copre (**Da**, **A**; una **A** vuota non ha fine), **Per unità** o **In tutto**, e il suo **Prezzo**. Per esempio: giorno 1–4 a 120 € ciascuno, giorno da 5 a 100 € ciascuno, settimana da 1 a 450 € ciascuna.
3. Nella stessa pagina, tocchi **Affitta**; oppure sulla pianta tocchi lo spazio, poi **Affitta**. Entrambi aprono lo stesso modulo.
4. Scelga il **Cliente**, o tocchi **Nuovo cliente** per aggiungerne uno, e lo **Spazio da affittare**: uno spazio, un piano o un’intera sede. L’elenco mostra ciò che ha una tariffa; **Mostrare gli spazi senza tariffa** mostra il resto.
5. Scelga il **Giorno**, **Dalle** e **Fino alle**; oppure in **Durata** un’unità e quante, per esempio 1 mese. Il modulo mostra l’orario e il prezzo con la sua IVA, per esempio «2 × ora · 24,00 € = 48,00 € IVA 20% inclusa (netto 40,00 €)».
6. Per affittare di nuovo lo spazio ogni settimana o ogni mese, scelga **Ogni settimana** o **Ogni mese** in **Si ripete**, e l’**Ultimo giorno**. Il modulo nomina le date occupate, per esempio «3 date su 24 sono occupate: …», e mostra il prezzo delle altre insieme.
7. Tocchi **Affitta**. Con **Affitta e fattura** lo spazio è affittato allo stesso modo e si apre una nuova fattura per questo cliente con l’affitto.

**Da sapere**

- Un tavolo, un ufficio o un posto senza prezzi propri non è addebitato ai prezzi dello spazio superiore, a meno che non attivi **Usare i prezzi di …** nel suo listino.
- Una durata è addebitata nella sua unità, dalla riga la cui fascia contiene il numero; un affitto fino a un orario, al totale più basso delle righe dello spazio.
- Le fasce di una stessa unità non si sovrappongono; il listino lo dice prima di salvare.
- L’affitto è una prenotazione dello spazio per il cliente: nessun altro lo prenota in quel momento (un piano affittato occupa tutto ciò che contiene), e un corso che vi si tiene rifiuta quell’orario.
- L’importo è addebitato sul conto del cliente; annullare la prenotazione lo riprende. Se l’affitto è già su una fattura, quella fattura resta com’è: la domanda prima dell’annullamento la nomina, e **Stornare la fattura** apre una nota di credito solo per questo affitto. Uno spazio senza tariffa per quella durata non può essere affittato: l’attività lo dice, e **Fissare la tariffa** apre le sue tariffe d’affitto.
- Anche un membro può affittare: lo scelga in **Cliente**, dove i membri vengono dopo i clienti, e nessuno viene registrato due volte. Chi affitta vede la prenotazione, e solo Lei la modifica o la annulla.
- Uno spazio su un piano che Lei prende in affitto da altri è affittato a un cliente solo quando il suo contratto lo dice, con **Affittare ai clienti**. Altrimenti l’attività lo dice, e chi può gestire le sale in affitto prosegue con **Aprire le sale in affitto**. Quando non è registrato alcun contratto attivo, l’attività lo dice; chi può gestire i locali affittati prosegue con **Registrare il contratto**, o con **Il piano è nostro** per indicare che il piano è Suo, il che rende lo spazio affittabile.
- Un affitto ripetuto ha al massimo 60 date. Ognuna mantiene il suo orario ed è una prenotazione con il proprio addebito: annullarne una lascia le altre. Un mese senza quel giorno prende il suo ultimo giorno.
- Sono escluse solo le date occupate. Se una data è rifiutata per un altro motivo, per esempio una tariffa mancante, non viene prenotata alcuna data e il modulo la nomina. Una sede intera non si ripete.
- Con **Affitta e fattura**, la fattura di un affitto ripetuto prende le date del mese della prima. Le date successive aspettano: quando arriva il loro giorno, il cliente è sotto **Da fare** in [Fatturazione](app:/invoices).
- **Affitti in arrivo** mostra gli spazi affittati da ora in poi; ne tocchi uno per annullarlo. Per un altro orario o un altro spazio, lo annulli e affitti di nuovo lo spazio. **Prendiamo in affitto**, nella stessa pagina, riunisce ciò che Lei affitta da altri: il contratto dei locali e i piani in affitto.

<!-- anchor: user.space.place-page -->
### Tutto su un luogo

**Destinatari:** Tutti

Vuole sapere a cosa serve una sala, una stanza, un ufficio, un tavolo, una sala riunioni, un piano o una sede intera, e che cosa vi succede dopo.

**Passaggi**

1. Sulla pianta, tocchi il luogo e poi **Tutto su questo luogo**. La stessa via si trova accanto a una sala corsi, a un posto di magazzino, a un luogo di un contratto di locazione e a una sede.
2. In alto ci sono la sede, il piano e la sala in cui si trova; ne tocchi uno per aprire la sua pagina.
3. **A cosa serve** ha una riga per ogni uso, in poche parole: **Prenotazioni**, **Corsi**, **Dato in affitto**, **Merci conservate qui**, **Cassa**, **Contratto di locazione** e **Quota dei costi**. Tocchi una riga per aprire la pagina relativa.
4. **I prossimi appuntamenti qui** nomina le prossime prenotazioni e i prossimi corsi delle due settimane a venire.
5. In **Usarlo anche per altro**, scelga per esempio **Tenere corsi qui** o **Conservare merci qui**. Il modulo si apre con questo luogo già inserito.

**Da sapere**

- Vede solo le righe di cui può aprire la pagina. Una riga che manca non significa che il luogo non serva a quello.
- Conta anche ciò che si trova nel luogo. Ciò che vale per tutto il piano o tutta la sede è detto con il suo nome, per esempio un contratto «(per Piano terra)».
- La pagina ha un indirizzo proprio: può copiarlo o salvarlo tra i preferiti. Chi la apre vede ciò che può vedere.
- Un posto singolo e un posto auto non hanno una pagina propria; li tocchi sulla pianta.

<!-- anchor: user.space.site-figures -->
### Le sedi a confronto

**Destinatari:** Proprietario · Amministratore

La sua attività ha più di una sede e vuole vedere quanto ciascuna ha incassato e speso e come è stata usata.

**Passaggi**

1. Apra **Reportistica**, poi **Sedi a confronto**. Anche la pagina di una sede porta lì, con **Confronta le sedi**.
2. Scelga mese, trimestre o anno e si sposti con le frecce. La pagina inizia con il mese in corso.
3. Ogni sede ha una riga, o una scheda sul telefono: **Prenotazioni**, **Noleggi**, **Corsi**, **Costi**, **Ore usate** e **Merci oggi**.
4. Guardi **Senza sede**: questi importi non indicano alcuna sede. Sotto, la pagina dice perché e, dove può fare qualcosa, apre il modulo che li colloca.
5. **Totale** è la cifra di tutta l’attività.

**Da sapere**

- Le prenotazioni sono senza imposte, i noleggi e i corsi con imposte. Perciò la pagina non somma cifre di tipo diverso e non mostra alcun utile. Due valute restano separate.
- Le merci sono quelle di oggi, qualunque periodo abbia scelto.
- Vede solo le cifre che può aprire anche per tutta l’attività. Una che manca non viene nominata.
- Un piano che ha cambiato sede conta in ciascuna sede per i giorni in cui era lì. Una sede eliminata resta, segnata come eliminata, nei periodi in cui aveva qualcosa.

<!-- anchor: user.space.editor.seat -->
### Configurare un posto

**Destinatari:** Proprietario · Amministratore

Vuole che un posto indichi in che direzione guarda la sedia, che cosa lo accompagna e quando è fuori servizio.

<p><img src="images/user-space-editor-seat.it.jpg" width="280"></p>

**Passaggi**

1. Selezioni il posto sul piano e tocchi **Proprietà**.
2. Modifichi **Nome del posto**.
3. Scelga la **Direzione di seduta**: la freccia mostra in che direzione guarda la sedia sulla piantina.
4. Scelga un **Tipo di sedia**.
5. Tocchi gli **Accessori** che appartengono a questo posto. Un prezzo accanto a un accessorio è un supplemento per mezza giornata.
6. Se il posto ha un tag, digiti il suo numero in **Tag NFC/RFID**, oppure usi **Leggi un tag ora**. Il campo del tag compare quando la funzionalità **Tag NFC/RFID delle sedie** è attiva, e la lettura richiede un dispositivo in grado di leggere i tag.
7. Attivi **Bloccato (manutenzione)** per mettere il posto fuori servizio, poi tocchi **Salva**.

**Da sapere**

- Il numero di un tag può appartenere a una sola sedia: **Questo tag è già collegato a un'altra sedia.**
- Se non c'è ancora alcun accessorio, la scheda propone **Nessun accessorio — configurali**.

**Vedi anche:** [Check-in con badge NFC](help:user.badges.nfc)

<!-- anchor: user.workspace.code -->
### L'ID dello spazio di lavoro

**Destinatari:** Proprietario · Amministratore

Vuole che le persone trovino il suo spazio e chiedano di unirsi. La schermata **ID dello spazio e QR** mostra l'invito per i membri: un codice QR e l'ID che contiene.

<p><img src="images/user-workspace-code.it.jpg" width="280"></p>

**Passaggi**

1. Apra [ID dello spazio e QR](app:/workspace-code). Viene mostrata la scheda **Invito membro**.
2. Tocchi **Copia ID** per incollare l'ID dove vuole, oppure **Condividi come PNG** per stampare o affiggere il codice QR.
3. Per scegliere un ID facile da ricordare, apra il menu della pagina, scelga **Cambia l'ID dello spazio** e confermi: i codici QR stampati e i messaggi con il vecchio ID smettono di funzionare. Poi digiti da 4 a 20 lettere o cifre e tocchi **Salva**.

**Da sapere**

- L'ID è unico in tutto DesKilo. Se è già in uso, o non ha da 4 a 20 lettere o cifre, l'app indica *ID rifiutato*.
- Chi scansiona il codice o digita l'ID chiede di unirsi come membro. Nessuno entra senza approvazione.
- Quando cambia l'ID, il vecchio smette di funzionare. Stampi di nuovo il codice QR.
- La scheda **Invito amministratore** è riservata a proprietari e comproprietari.

**Vedi anche:** [Invito amministratore](help:user.workspace.code.admin) · [Invitare qualcuno](help:user.workspace.code.invite)

<!-- anchor: user.workspace.code.admin -->
### Invitare un amministratore

**Destinatari:** Proprietario

Vuole coinvolgere una persona che l'aiuterà a gestire lo spazio. La scheda **Invito amministratore** le dà un codice per una sola persona.

<p><img src="images/user-workspace-code-admin.it.jpg" width="280"></p>

**Passaggi**

1. Apra [ID dello spazio e QR](app:/workspace-code) e tocchi **Invito amministratore**.
2. Consegni il codice, o il suo QR, alla persona a cui è destinato.
3. Per il prossimo amministratore, tocchi **Nuovo codice amministratore**.

**Da sapere**

- Il codice ammette una sola persona come amministratore, poi scade.
- Non esiste un invito per proprietari. Solo un proprietario può concedere la proprietà, in **Membri e piani**.

**Vedi anche:** [L'ID dello spazio di lavoro](help:user.workspace.code) · [La matrice dei ruoli](help:user.roles.matrix)

<!-- anchor: user.workspace.code.invite -->
### Invitare qualcuno con un messaggio

**Destinatari:** Proprietario · Amministratore

Vuole inviare un invito cordiale e già pronto invece di un semplice codice.

<p><img src="images/user-workspace-code-invite.it.jpg" width="280"></p>

**Passaggi**

1. In [ID dello spazio e QR](app:/workspace-code), tocchi **Invita qualcuno**.
2. Compili **Nome (facoltativo)**, **Cognome (facoltativo)** e, se vuole, il numero di telefono.
3. Sotto **Ruoli all'arrivo**, tocchi i ruoli che questa persona deve ricevere quando si unisce.
4. Scelga la **Lingua del messaggio**.
5. Lo invii con **WhatsApp**, **SMS** o **Condividi…**. Il codice e il messaggio restano nella finestra, ciascuno con un pulsante per copiare, finché non la chiude; **Creare il codice senza inviarlo** li mostra senza inviare nulla.

**Da sapere**

- Il messaggio spiega i passaggi: scaricare l'app, creare un account, unirsi. È scritto nella lingua che sceglie e parte da quella impostata come [Lingua dello spazio](help:user.workspace.settings.language).
- Ogni messaggio porta il suo codice personale. Può scrivere un testo suo sotto [Messaggio d'invito](help:user.workspace.settings.invitation-message).

**Vedi anche:** [L'ID dello spazio di lavoro](help:user.workspace.code)

<!-- anchor: user.workspace.availability.open-weekdays -->
### Giorni di apertura

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che lo spazio sia aperto solo nei giorni in cui lavorate. La schermata **Disponibilità** inizia con i giorni della settimana.

<p><img src="images/user-workspace-availability--open-weekdays.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Disponibilità](app:/availability).
2. Sotto **Giorni di apertura**, tocchi un giorno per aprirlo o chiuderlo.

**Da sapere**

- Almeno un giorno della settimana deve restare aperto.
- Una prenotazione che tocca un giorno chiuso viene rifiutata, e la piantina disegna quel giorno come chiuso.

**Vedi anche:** [Giorni di chiusura](help:user.workspace.availability.closure-days) · [Granularità](help:user.workspace.availability.granularity)

<!-- anchor: user.workspace.availability.granularity -->
### Granularità

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che le prenotazioni seguano un ritmo adatto al suo spazio: mezze giornate, giornate intere o l'orario che preferisce.

<p><img src="images/user-workspace-availability--granularity.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Disponibilità](app:/availability).
2. Sotto **Granularità delle prenotazioni**, scelga la forma di una prenotazione.

**Da sapere**

- Le scelte sono **Fascia oraria libera**, **Slot di 5 minuti**, **Slot di 15 minuti**, **Slot di 30 minuti**, **Slot di 1 ora**, **Mezze giornate (mattina e pomeriggio)**, **Solo giornate intere** e **Orari reali (da–a esatto, mezze/giornate come scorciatoie)**. **Orari reali** compare quando la funzionalità **Orario di lavoro** è attiva.
- La piantina, la scheda di prenotazione, un codice scansionato e il chiosco offrono solo ciò che la granularità consente.

**Vedi anche:** [Orari di lavoro](help:user.workspace.availability.working-hours)

<!-- anchor: user.workspace.availability.working-hours -->
### Orari di lavoro

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che una mattina, un pomeriggio e una giornata significhino la stessa cosa ovunque.

<p><img src="images/user-workspace-availability--working-hours.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Disponibilità](app:/availability).
2. Sotto **Orari di lavoro**, tocchi **Inizio giornata**, **Limite di mezza giornata** e **Fine giornata** e imposti ogni orario.
3. Con la granularità *Orari reali*, imposti anche **Ore fatturate come mezza giornata** e **Ore fatturate come giornata intera**.

**Da sapere**

- Le fasce di mezza giornata e di giornata intera nelle prenotazioni, nel check-in e nella fatturazione seguono questi orari.
- La piccola etichetta sotto il titolo indica se gli orari sono quelli predefiniti del prodotto, provengono da un modello o sono i suoi. **Ripristina il modello** e **Ripristina il valore predefinito** li riportano indietro.
- La giornata deve procedere in ordine: inizio, poi limite di mezza giornata, poi fine.
- Questa sezione fa parte della funzionalità **Orari di lavoro**.

**Vedi anche:** [Fuori dagli orari di apertura](help:user.workspace.availability.outside-hours)

<!-- anchor: user.workspace.availability.closure-days -->
### Giorni di chiusura

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole chiudere lo spazio per una festa, una settimana d'agosto o il giorno in cui viene l'idraulico, senza che nessuno prenoti.

<p><img src="images/user-workspace-availability--closure-days.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Disponibilità](app:/availability) e vada a **Giorni di chiusura**.
2. Tocchi **Aggiungi giorno di chiusura**, scelga la data e, se vuole, un **Motivo (facoltativo)**.
3. Per rimuoverne uno, tocchi il cestino accanto.

**Da sapere**

- Una prenotazione in un giorno di chiusura viene rifiutata e il motivo viene mostrato.
- I giorni già fatturati non possono essere trasformati in giorni di chiusura dal generatore dei giorni festivi.

**Vedi anche:** [Giorni festivi](help:user.workspace.availability.public-holidays)

<!-- anchor: user.workspace.availability.public-holidays -->
### Giorni festivi

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole inserire in un colpo solo i giorni festivi di un intero anno come giorni di chiusura.

**Passaggi**

1. In [Disponibilità](app:/availability), sotto **Giorni di chiusura**, tocchi **Aggiungi i giorni festivi**.
2. Usi le frecce per scegliere l'anno. La scheda elenca le date che diventerebbero giorni di chiusura.
3. Tocchi il pulsante in basso per crearli.
4. Preferisce un elenco di dati aperti? Tocchi **Importa i giorni festivi (dati aperti)**, scelga la regione e confermi.

**Da sapere**

- Nulla viene creato prima della sua conferma, e i giorni già presenti sono contrassegnati.
- I mesi già fatturati vengono saltati.
- Queste voci compaiono quando la funzionalità **Giorni festivi** è attiva. **Importa i giorni festivi (dati aperti)** richiede anche la funzionalità **Importa i giorni festivi**.
- Reimportare lo stesso anno e la stessa regione mostra prima cosa ha cambiato la fonte open data: giorni rinominati, giorni non più indicati (restano finché non li rimuove) e date indicate due volte. I Suoi giorni di chiusura non vengono mai sovrascritti, e i giorni nuovi partono non selezionati così una festività in cui resta aperto resta aperta. Ogni giorno importato mostra fonte, anno, regione e ultima conferma.

**Vedi anche:** [Giorni di chiusura](help:user.workspace.availability.closure-days)

<!-- anchor: user.workspace.availability.policies -->
### Regole di prenotazione

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole allentare o rendere più severe le regole di prenotazione. Ciò che imposta qui vale per ogni modo di prenotare: l'app, un codice scansionato e il chiosco.

<p><img src="images/user-workspace-availability--policies.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Disponibilità](app:/availability) e vada a **Regole di prenotazione**.
2. Attivi o disattivi le regole che desidera.
3. Sotto **Fuori dagli orari di apertura** e **Limiti di prenotazione**, imposti il resto.

**Da sapere**

- I due interruttori sono disattivati per impostazione predefinita.
- Questa sezione fa parte della funzionalità **Regole di prenotazione**.
- La riga **Cosa distingue la pianta** sotto spiega gli stati che i membri vedono sulla piantina.

**Vedi anche:** [Consentire prenotazioni passate](help:user.workspace.availability.allow-past) · [Gli amministratori possono fare il check-out dei membri](help:user.workspace.availability.admin-checkout) · [Limiti di prenotazione](help:user.workspace.availability.limits)

<!-- anchor: user.workspace.availability.allow-past -->
### Consentire prenotazioni passate

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che i membri possano registrare una prenotazione a posteriori, per uno spazio che annota le presenze in un secondo momento.

**Passaggi**

1. In [Disponibilità](app:/availability), sotto **Regole di prenotazione**, attivi **Consenti prenotazioni passate**.

**Da sapere**

- Se è disattivato, una prenotazione già terminata in un giorno precedente viene rifiutata.
- Prenotare una fascia precedente nello stesso giorno è sempre consentito.

**Vedi anche:** [Regole di prenotazione](help:user.workspace.availability.policies)

<!-- anchor: user.workspace.availability.admin-checkout -->
### Gli amministratori possono fare il check-out

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che il personale chiuda la sala la sera e termini i check-in dimenticati.

**Passaggi**

1. In [Disponibilità](app:/availability), sotto **Regole di prenotazione**, attivi **Gli amministratori possono fare il check-out dei membri**.

**Da sapere**

- Se è disattivato, il check-out è strettamente personale.
- Se è attivo, un amministratore può terminare il check-in in corso di un membro.

**Vedi anche:** [Regole di prenotazione](help:user.workspace.availability.policies)

<!-- anchor: user.workspace.availability.outside-hours -->
### Fuori dagli orari di apertura

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole stabilire che cosa succede quando qualcuno arriva presto o si ferma fino a tardi. Una sola risposta vale per ogni granularità.

<p><img src="images/user-workspace-availability--outside-hours.it.jpg" width="280"></p>

**Passaggi**

1. In [Disponibilità](app:/availability), trovi **Fuori dagli orari di apertura**.
2. Scelga **Vietato**, **Solo spontaneo**, **Gratis** o **A pagamento**.

**Da sapere**

- **Vietato**: nulla fuori orario, nessuna prenotazione in anticipo, nessun accesso spontaneo.
- **Solo spontaneo**: i check-in senza prenotazione restano possibili, compreso lo straordinario serale, ma la prenotazione in anticipo fuori orario viene rifiutata.
- **Gratis**: consentito, mai conteggiato e mai addebitato.
- **A pagamento**: consentito e conteggiato come un normale utilizzo, tranne nei giorni in cui il membro ha già una prenotazione ordinaria.
- Una prenotazione che tocca gli orari di lavoro è una prenotazione ordinaria.

**Vedi anche:** [Orari di lavoro](help:user.workspace.availability.working-hours)

<!-- anchor: user.workspace.availability.limits -->
### Limiti di prenotazione

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole stabilire con quanto anticipo si può prenotare, quanto può essere breve o lunga una prenotazione e quante se ne possono avere contemporaneamente.

<p><img src="images/user-workspace-availability--limits.it.jpg" width="280"></p>

**Passaggi**

1. In [Disponibilità](app:/availability), trovi **Prenotazioni simultanee per membro** e usi i pulsanti meno e più.
2. Sotto **Limiti di prenotazione**, imposti **Orizzonte di prenotazione**, **Serie più lunga**, **Durata minima** e **Durata massima**.

**Da sapere**

- **Serie più lunga** è quanti giorni dopo la prima prenotazione può durare una prenotazione ricorrente (180 giorni se non lo cambia). Una fine successiva viene rifiutata.
- **Prenotazioni simultanee per membro** è il numero di prenotazioni sovrapposte che un membro può avere. Con 1 si ha un solo posto alla volta.
- Una prenotazione termina nel giorno in cui inizia, quindi una giornata intera è il massimo possibile.
- Il minimo non può superare il massimo, altrimenti nessuna prenotazione verrebbe accettata. La schermata la avvisa.
- Ogni rifiuto indica il limite e il suo valore.

**Vedi anche:** [Regole di prenotazione](help:user.workspace.availability.policies)

<!-- anchor: user.features.processes -->
### Attivare o disattivare interi processi

**Destinatari:** Proprietario · Comproprietario

Vuole una visione d'insieme di ciò che lo spazio sa fare e attivare un'intera area in un colpo solo. La schermata **Funzionalità** si apre con una scheda per ogni processo aziendale.

<p><img src="images/user-features-processes.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Funzionalità](app:/features). Viene mostrata la vista **Processi**.
2. Legga ogni scheda: il suo stato, quanti sottoprocessi sono attivi e quante funzionalità sono attive.
3. Apra una scheda e tocchi **Attiva** o **Disattiva** per l'intero processo o per un sottoprocesso.
4. Legga l'anteprima, poi confermi.

**Da sapere**

- Una scheda è **Attiva** quando tutte le sue funzionalità sono operative, **Parziale** quando solo alcune lo sono, **Disponibile** quando nessuna è ancora attiva e **Richiede attenzione** quando una funzionalità è attiva ma attende un prerequisito disattivato.
- I filtri **Tutti**, **Attiva**, **Disponibile** e **Richiede attenzione** restringono le schede, e **Cerca processi e funzionalità** raggiunge tutto.
- L'anteprima elenca ciò che viene attivato, ciò che è **Necessarie anche** da un altro processo e ciò che è già attivo. Disattivare qualcosa di cui altre funzionalità hanno bisogno viene rifiutato finché non sceglie che cosa ne sarà di loro.

**Vedi anche:** [Un interruttore di funzionalità](help:user.features.switch)

<!-- anchor: user.features.switch -->
### Un interruttore di funzionalità

**Destinatari:** Proprietario · Comproprietario

Vuole attivare o disattivare una singola funzionalità.

<p><img src="images/user-features-switches.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Funzionalità](app:/features) e tocchi **Interruttori**.
2. Trovi la funzionalità con **Cerca funzionalità**, oppure restringa l'elenco con **Modificate** o **Maturità**.
3. Sposti il suo interruttore.

**Da sapere**

- Attivi una funzionalità e ne compare ogni parte: la scheda, il pulsante, il link. La disattivi e non ne resta nulla, nemmeno un link salvato.
- Una funzionalità che ne richiede un'altra sta sotto di essa con **Richiede** e indica *In attesa della funzione qui sopra* finché quella principale è disattivata. La sua scelta viene conservata.
- Attivare una funzionalità può attivare anche ciò che le serve, anche se sta altrove nell'elenco. Una sola domanda nomina prima tutto, e un sì lo attiva.
- Se una funzionalità con cui lavora ne richiede un'altra che è stata disattivata, una riga di questa pagina propone di attivarla o di disattivare anche la funzionalità. Finché non sceglie, tutto funziona come prima.
- Una funzionalità in **Alfa** chiede prima una conferma: può cambiare e ha limiti noti. Una funzionalità **Beta** porta un piccolo segno e si attiva subito.
- Per attivarne più di una in una volta, tocchi **Attiva insieme**, le spunti e tocchi **Attiva**. Si attivano tutte in un passo, con ciò di cui hanno bisogno, oppure nessuna.
- Ciò che è già stato fatto resta com'è. Una fattura emessa mentre una funzionalità era attiva conserva ciò che riporta.

**Vedi anche:** [Attivare o disattivare interi processi](help:user.features.processes)

<!-- anchor: user.workspace.settings.business-kind -->
### Che tipo di attività è?

**Destinatari:** Proprietario · Amministratore con il permesso

Gestisce uno studio, un ambulatorio o un salone invece di uno spazio di coworking e vuole che l’app si adatti. La guida di configurazione lo chiede al primo passo; qui può cambiarlo più tardi.

<p><img src="images/user-workspace-settings--business-kind.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Spazio di lavoro](app:/workspace-settings?section=business), sezione **Attività**.
2. Tocchi **Che tipo di attività è?**, scelga un tipo e, se l’attività è più cose, spunti altri tipi sotto (facoltativo).
3. Legga gli elenchi **Si attiva** e **Si disattiva**, tolga la spunta a ciò che non vuole e tocchi **Usa questo**. Se l’azienda dà lezioni o appuntamenti, la scheda chiede anche [Quali corsi e sedute offre?](help:setup.kind.activities)

**Da sapere**

- Ogni tipo ha ciò che serve al primo giorno: servizi con categorie e prezzi, **Clienti fatturati**, fatture del mese e **Fatture singole**, **Note di credito sulle fatture**, **Gestione IVA**, **Acquisti** e **Scorte dalle spese**. **Studio**, **Ambulatorio**, **Salone** e **Impresa di servizi** hanno anche il pagamento online, i messaggi e una pagina pubblica.
- Con **Lezioni e appuntamenti**, i membri prenotano le lezioni dell’orario ([Lezioni](help:user.sessions.booking)) e, con **Appuntamenti**, un’ora libera ([Appuntamenti](help:user.sessions.appointments)); può anche prenotare per un cliente ([Prenotare per un cliente](help:user.sessions.book-for-client)). Con **Carnet di sessioni**, vende carnet, prove e sessioni singole con la loro fattura ([Carnet e abbonamenti](help:user.sessions.products)).
- Un tipo senza posti disattiva tutto ciò che riguarda i posti — sedute, planimetria, chiosco, sale. Ciò che resta figura sotto **Resta attivo**.
- Nulla cambia prima di **Salva**; **Annulla** lascia tutto com’è. Scegliere un tipo più tardi propone di nuovo e non cambia mai nulla in silenzio.
- Una funzione non ancora stabile si attiva solo se la spunta; altrimenti la attivi più tardi in **Funzioni**.
- Il coworking propone i suoi posti, e disattivare i posti non cancella nulla: li riattivi e planimetria e prenotazioni tornano.

- **Libero professionista** è per una persona che vende servizi ai clienti: tiene disattivati i luoghi e attiva la fatturazione, i clienti di fatturazione, i preventivi e gli acquisti, mai un fornitore, i messaggi o una pagina pubblica.
- **Negozio** è per un’attività che acquista, tiene a magazzino e vende merce. Tiene disattivati i luoghi e propone il magazzino (ricezione, prelievo, lotti per data, punti di riordino), i servizi come catalogo, gli acquisti e gli ordini. Sceglie anche il **tipo di negozio** — alimentari, panificio, macelleria, fiorista, negozio di quartiere, ingrosso o altro negozio: cambia le parole e gli esempi, mai ciò che fa l’app. Se vende a peso, attivi **La merce si vende a peso** nelle impostazioni del magazzino: un nuovo articolo viene allora proposto in chilogrammi. La cassa (**Scontrini di cassa**, **Sessioni di cassa e chiusura della giornata**) è proposta a ogni negozio e attivata in Francia, Germania, Spagna e Regno Unito, i paesi in cui l’app ha una cassa; i tag RFID sono offerti, mai proposti.
- **Associazione** è per un club, un’associazione o una cooperativa. Tiene disattivati i luoghi e propone una quota per membro, le fatture, gli acquisti, i messaggi, i documenti e gli eventi. Una spesa o un pagamento attende una decisione; chi è solo decide da solo.
- Me indica il tipo che ciascuna delle sue attività ha scelto, accanto al paese e alla valuta.
- La stessa sezione ha la riga **Icona dell’azienda**, un’immagine o lettere che accompagnano il suo nome: veda [Icona dell’azienda](help:user.workspace.settings.branding).

**Vedi anche:** [Funzioni](help:user.features.processes)

<!-- anchor: user.workspace.settings.country -->
### Paese

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che lo spazio sappia dove ha sede. **Spazio di lavoro** mostra l'elenco delle sue sezioni: su un computer l'elenco resta accanto alla sezione che sta leggendo; su un telefono viene prima l'elenco e una sezione si apre al suo posto.

<p><img src="images/user-workspace-settings--country.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Spazio di lavoro](app:/workspace-settings?section=general), sezione **Informazioni generali**.
2. Scelga il **Paese**.
3. Tocchi **Salva** in basso.

**Da sapere**

- Il paese propone la valuta e il fuso orario, e decide quali aliquote IVA vengono offerte.
- Quando lo spazio ha emesso un documento o registrato denaro, il paese non si può più cambiare: il salvataggio dice «La valuta e il paese sono fissati non appena lo spazio ha emesso un documento o registrato denaro. Non è stato salvato nulla.»
- **Salva** scrive insieme tutto il modulo. Se nel frattempo qualcuno ha modificato queste impostazioni, non viene salvato nulla e ciò che ha digitato resta sullo schermo.

**Vedi anche:** [Valuta e fuso orario](help:user.workspace.settings.currency-timezone)

<!-- anchor: user.workspace.settings.currency-timezone -->
### Valuta e fuso orario

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che i prezzi e i giorni siano contati come li conta il suo spazio.

<p><img src="images/user-workspace-settings--currency-timezone.it.jpg" width="280"></p>

**Passaggi**

1. In [Spazio di lavoro](app:/workspace-settings?section=general), sotto **Informazioni generali**, scelga la **Valuta**.
2. Cerchi il **Fuso orario** e lo scelga.
3. Tocchi **Salva**.

**Da sapere**

- La valuta viene proposta in base al paese. Può cambiarla finché lo spazio non ha emesso un documento o registrato denaro; dopo è fissata.
- Il fuso orario non è un dettaglio estetico: una giornata lavorativa, il limite di mezza giornata e un giorno di chiusura sono tutti contati in base ad esso, perciò un membro all'estero vede la giornata dello spazio e non la propria.

**Vedi anche:** [Paese](help:user.workspace.settings.country)

<!-- anchor: user.workspace.settings.language -->
### Lingua dello spazio

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che gli inviti e i documenti parlino la lingua della sua comunità.

<p><img src="images/user-workspace-settings--language.it.jpg" width="280"></p>

**Passaggi**

1. In [Spazio di lavoro](app:/workspace-settings?section=general), sotto **Informazioni generali**, apra **Lingua dello spazio**.
2. Scelga una lingua, oppure **Lingua dell'app del mittente**.
3. Tocchi **Salva**.

**Da sapere**

- Gli inviti sono scritti per impostazione predefinita in questa lingua.
- Non è la lingua della sua app. Quella cambia solo ciò che vede Lei e si trova nelle sue impostazioni personali.

**Vedi anche:** [Messaggio d'invito](help:user.workspace.settings.invitation-message)

<!-- anchor: user.workspace.settings.paper -->
### Carta dei documenti

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che le sue fatture e lettere siano stampate sulla carta che usa il suo paese.

<p><img src="images/user-workspace-settings--paper.it.jpg" width="280"></p>

**Passaggi**

1. In [Spazio di lavoro](app:/workspace-settings?section=general), sotto **Informazioni generali**, apra **Carta dei documenti**.
2. Mantenga la carta abituale del suo paese, oppure ne scelga un'altra che questo consente.
3. Tocchi **Salva**.

**Da sapere**

- Gli Stati Uniti e il Canada stampano su Lettera USA; gli altri paesi su A4, a meno che Lei scelga Lettera USA.
- In Svizzera è offerto solo l'A4: una fattura termina con una sezione di pagamento stampata su A4.
- Su Lettera USA l'indirizzo si stampa per una busta a finestra americana n. 10 (4 1/8 × 9 1/2 pollici, una finestra a sinistra): pieghi la lettera in tre, con il pannello dell'indirizzo verso l'esterno, e la collochi in fondo alla busta. Una finestra a sinistra e una a destra indicano quest'unica finestra; il destinatario ha spazio per cinque righe; un indirizzo più lungo si stampa per intero all'inizio del testo e la finestra resta vuota.
- Una fattura mantiene la carta con cui è stata emessa. Cambiare carta cambia le fatture emesse dopo.
- Una lettera, un sollecito, un estratto conto o un rapporto si stampa sulla carta scelta al momento della stampa.
- Se lo spazio passa a un paese che non usa la carta scelta, segue la carta abituale di quel paese.

**Vedi anche:** [Paese](help:user.workspace.settings.country)

<!-- anchor: user.workspace.settings.master-data -->
### Dati anagrafici

**Destinatari:** Proprietario · Amministratore con il permesso

I dati anagrafici sono gli elenchi con cui è configurata l’attività e che i suoi selettori leggono: le unità, le aliquote IVA, gli articoli, i fornitori e il resto. **Dati anagrafici** mostra ogni tipo in un unico posto, per gruppi. Ogni scheda nomina il tipo, dice in una riga che cos’è e quanti record contiene, e apre la schermata che lo modifica.

**Passaggi**

1. In [Spazio di lavoro](app:/workspace-settings?section=appearance), apra **Dati anagrafici**, oppure scelga **Dati anagrafici** sotto **Configurare lo spazio** nel menu.
2. Scriva in **Cerca** per tenere solo le schede il cui nome corrisponde.
3. Tocchi una scheda e modifichi i suoi record nella schermata che apre.

**Da sapere**

- Vede una scheda solo se può aprirne la schermata: la sua funzionalità è attiva e Lei ne ha il permesso.
- Un numero che non si può leggere lo dice, con **Riprova**; non è mai mostrato come 0.

**Vedi anche:** [Importare dati da un file](help:user.money.from-file)

<!-- anchor: user.workspace.master-data.measures -->
#### Misure e imposte

**Unità di misura** con le loro conversioni, e **Aliquote IVA**. Le unità sono sempre qui, che la funzionalità **Unità di misura** sia attiva o no.

<!-- anchor: user.workspace.master-data.catalogue -->
#### Catalogo

**Articoli**, **Gruppi di articoli** e **Servizi**: ciò che l’attività tiene a magazzino e vende.

<!-- anchor: user.workspace.master-data.places -->
#### Ubicazioni e magazzino

**Ubicazioni**, dove si conservano le merci, e **Casse**: le casse al banco, ciascuna con la disposizione dei suoi tasti, e **Dispositivi**: i terminali di cassa, ciascuno collegato tramite il codice QR o il codice (vedi [Dispositivi](help:user.workspace.settings.devices)).

**Sale delle sessioni**: vedi [Sale delle sessioni](help:user.sessions.rooms).

<!-- anchor: user.workspace.master-data.partners -->
#### Partner commerciali

**Fornitori**, **Clienti fatturati** e **Gruppi di clienti**.

<!-- anchor: user.workspace.master-data.organisation -->
#### Organizzazione

**Sedi**: gli indirizzi dell’attività e i piani di ciascuno.

**Professionisti**: vedi [Professionisti](help:user.sessions.practitioners).

**Serie di numerazione**: come ogni registro numera i suoi documenti (prefisso, data, cifre, azzeramento del contatore), quando la funzione **Serie di numerazione** è attiva e ha **Gestire tariffe e regole di fatturazione**. La scheda apre [Serie di numerazione](app:/settings/number-sequences). Quando una serie ha quasi esaurito le sue cifre, la sua scheda dice da quale numero in poi ne hanno una in più.

**Politiche di conservazione** e **Archivi di dati**, quando l’attività tiene i propri registri della privacy (vedi [Registri della privacy](help:user.workspace.settings.privacy-records)).

<!-- anchor: user.sessions.rooms -->
### Sale delle sessioni

**Destinatari:** Amministratore · Proprietario

Tiene le sale in cui si svolgono le sessioni: il loro tipo e quante persone accoglie ciascuna.

**Passaggi**

1. Apra **Dati anagrafici** e tocchi **Sale delle sessioni**.
2. Tocchi **Aggiungi una sala**, dia alla sala un nome, il suo **Tipo di sala** e la sua **Capienza**, e salvi.

**Da sapere**

- La scheda compare quando la funzione **Lezioni e appuntamenti** è attiva e può gestire i servizi.
- Due sale in uso non hanno mai lo stesso nome. Una sala non si elimina mai: la ritiri e la ripristini dall'elenco delle ritirate.
- Il **Tipo di sala** si confronta con il tipo di sala che un servizio richiede; lo lasci vuoto per qualsiasi tipo. Ne scelga uno dall’elenco o ne crei un altro con **Nuovo tipo**; due grafie della stessa parola sono un solo tipo.
- **Questa sala è uno spazio** indica quale piano, sala, tavolo o **Sala riunioni** della sua pianta è; una lezione al suo interno e una prenotazione di quel luogo non si sovrappongono mai.

**Vedi anche:** [Professionisti](help:user.sessions.practitioners)

<!-- anchor: user.sessions.practitioners -->
### Professionisti

**Destinatari:** Amministratore · Proprietario

Tiene chi svolge le sessioni, i servizi di ciascuno e quando lavora.

**Passaggi**

1. Apra **Dati anagrafici** e tocchi **Professionisti**.
2. Tocchi **Aggiungi un professionista**, compili **Nome mostrato** e **Qualche riga di presentazione**, e scelga i **Servizi offerti**. Se la persona è forse già qui, il modulo lo dice: [Chi è già qui](help:user.members.already-here).
3. Aggiunga orari ed eccezioni (sotto) e salvi.

**Da sapere**

- Si possono scegliere solo servizi offerti come sessione: se non ce ne sono, la scheda lo dice.
- La pagina pubblica mostra un professionista solo dopo che ha acconsentito lui stesso; cambiare il nome o le righe lo richiede di nuovo.
- Un professionista non si elimina mai: lo ritiri e lo ripristini dall'elenco dei ritirati. Prima, l'attività nomina gli altri ruoli che la persona mantiene; veda [Ruoli qui](help:user.members.roles-here).
- **Account del membro** collega la persona alla sua iscrizione: la apra, tocchi **Cambia** e scelga un membro attivo che non sia ancora un professionista. La persona trova allora le lezioni che tiene tra le proprie e viene avvisata; **Togli il collegamento** lo termina, e i rendiconti confermati per lei restano suoi. È scritto subito, non con **Salva**, e richiede il diritto di gestire i servizi e il diritto di gestire i membri.
- Un insegnante con una propria attività nell'app può esservi collegato, con il suo consenso: apra l'insegnante e usi **Azienda collegata** (per il codice, veda [Lavorare con un’azienda collegata](help:user.money.customers.link)).

<!-- anchor: user.sessions.practitioners.hours -->
#### Orari ed eccezioni

**Orari settimanali**: ogni riga è un giorno con un inizio e una fine; **Aggiungi orari** aggiunge il giorno seguente con la giornata lavorativa dell'attività. **Eccezioni**: una data con un inizio e una fine, e **Lavora in questi orari** attivo per ore in più o spento per ore non lavorate. Due righe dello stesso giorno possono toccarsi (9:00–12:00 e 12:00–14:00) ma mai sovrapporsi; un'eccezione ha bisogno della sua data. Una riga che viola una regola lo dice sotto di sé, e nulla si salva prima della correzione.

**Occupato altrove**: chi insegna da lei può far sapere alla sua attività quando è occupato in un’altra attività dello stesso server. Lei conosce solo l’inizio e la fine, come tempo di assenza: allora non si propone alcun appuntamento e nessuna lezione viene spostata in quegli orari. Di un’attività di un altro server non si sa nulla, e questo non significa mai che la persona sia libera. **Minuti necessari tra due luoghi** (da 0 a 240): quando una lezione spostata lascia meno tempo, la pianificazione dice che il tempo per arrivare è poco. Continui con un motivo, conservato con la modifica, oppure torni alla bozza. I clienti non ne sono toccati.

<!-- anchor: user.sessions.practitioners.engagements -->
#### Rapporti di lavoro

Come la persona lavora per l'attività, ciascun rapporto con le sue date; possono valerne diversi insieme. Tocca **Aggiungi un rapporto**, scegli **Come lavora qui** — **Titolare**, **Dipendente** (collegato a un membro dell'attività), **Libero professionista** o **Messo a disposizione da un'altra attività** (ciascuno collegato a uno dei tuoi fornitori) — e il giorno in cui inizia in **Dal**; **Termina** ne chiude uno oggi. Due rapporti dello stesso tipo non si sovrappongono mai, ma uno che termina un giorno e il successivo che inizia quel giorno sì. Un libero professionista o una persona messa a disposizione richiede gli **Acquisti**: finché sono disattivati, quelle due scelte sono in grigio con il motivo. **Anche dipendente** apre il membro e **Anche fornitore** il fornitore, per chi può leggerli: il membro con il diritto sulle paghe, il fornitore con il diritto sugli acquisti. Una persona di prima, o senza rapporto, si legge **Non indicato**. Nulla qui fattura o paga qualcuno. In **Servizi di questo rapporto** un rapporto può nominare i servizi che la persona offre con esso — dipendente per i corsi, libero professionista per le lezioni private; nessuno scelto li copre tutti. Per cambiarli, termina il rapporto e aggiungine un altro quel giorno.

Un rapporto può anche nominare sale e orari, quando lo aggiungi o più tardi: tocca **Sale e orari** sul rapporto. Con delle **Sale** scelte, la persona dà sessioni con questo rapporto solo in quelle; senza alcuna scelta, in **Tutte le sale**. Con **Orari settimanali** propri, valgono questi per le sessioni date con il rapporto; altrimenti valgono quelli del professionista. La riga del rapporto nomina allora le sue sale e indica **orari propri**.

**Vedi anche:** [Sale delle sessioni](help:user.sessions.rooms) · [Offerto come sessione](help:user.money.services.session)

<!-- anchor: user.sessions.practitioners.waiting -->
#### Sessioni in attesa di un rapporto

Sotto i professionisti, le sessioni in arrivo il cui rapporto è da scegliere. Una sessione è tenuta nel rapporto del suo professionista in vigore quel giorno che copre il suo servizio, e lo prende da sé quando ce n'è esattamente uno; **Non indicato** conta solo se nessun rapporto indicato la copre. Una sessione attende quando **Più rapporti vanno bene** — scegline uno in **Tenuta come** —, quando il suo rapporto sarà terminato per allora (terminare un rapporto elenca le sue sessioni in arrivo), o quando **Nessun rapporto copre questo servizio quel giorno**: allora modifica i rapporti del professionista. Una scelta fatta sopra quella di un altro è rifiutata e l'elenco viene riletto. Una sessione completata mantiene il rapporto in cui è stata tenuta, anche se termina più tardi. Il venditore di una sessione è sempre l'attività; nulla qui fattura o paga qualcuno.

<!-- anchor: user.sessions.timetable -->
### Orario

**Destinatari:** Amministratore · Proprietario

Metti le lezioni una volta nella settimana; le loro sessioni si creano per le prossime settimane.

**Passaggi**

1. Apri **Dati anagrafici** e tocca **Orario**.
2. Tocca **Aggiungi una lezione alla settimana**, scegli la **Lezione** o **Nuova lezione** (vedi [La prima lezione](help:user.sessions.timetable.first)), gli **Insegnanti e organizzatori** (o il **Professionista**, quando una sola persona guida ogni lezione), la **Sala** o **Ancora senza sala**, e il **Giorno**. Imposta l'**Ora di inizio**.
3. Controlla **Durata in minuti** e **Posti** (presi dalla lezione) e il **Primo giorno**, poi salva: la pagina dice quante sessioni sono state create.

**Da sapere**

- L'orario è una settimana che vale per tutte. Lo mostri come calendario, **Per sala**, **Per professionista** o come **Elenco**. Un tocco su una lezione la apre, un tocco su un orario libero vi aggiunge una lezione. Le settimane di anticipo e i giorni di chiusura stanno sopra.
- Trascini una lezione su un altro giorno o un'altra ora, ne tiri la fine, oppure la trascini su un'altra sala o un altro professionista. Viene salvata subito per tutte le date future, e **Annulla** la riporta com'era. Una lezione di una sola data sta nel Calendario, sotto **Corsi**.
- Nessuna sessione si crea in un giorno di chiusura o festivo; una lezione del sabato o della domenica si crea come le altre.
- Tocca la riga in alto che dice con quante settimane di anticipo, poi **Settimane di anticipo**, per cambiare con quante settimane di anticipo si creano le sessioni; ogni ora si aggiungono le successive.
- Un professionista o una sala già occupati a quell'ora vengono rifiutati, e il messaggio dice il giorno.
- Sotto **Altro**, **Quando l'ora cambia quel giorno** decide un'ora che il cambio d'ora salta o ripete: **Ora prima del cambio** o **Ora dopo il cambio**.
- Ritirare una voce toglie le sue sessioni senza prenotazioni; una sessione prenotata resta com'è. **Ritirati** elenca queste lezioni, per ripristinarle.
- Quando pianifica una lezione che tiene Lei e non ha ancora accettato di essere mostrato, il modulo della lezione lo chiede una volta: **Mostrare il mio nome ai clienti**. Solo Lei può accettare.

**Vedi anche:** [Pianificare le lezioni nel Calendario](help:user.sessions.planner) · [Professionisti](help:user.sessions.practitioners) · [Sale delle sessioni](help:user.sessions.rooms)

<!-- anchor: user.sessions.timetable.first -->
#### La prima lezione

Uno studio che non ha ancora lezioni, insegnanti o sale mette la sua prima lezione nell'orario con un solo modulo.

1. In **Orario** tocchi **Aggiungi una lezione alla settimana**. **Nuova lezione**, **Lei** e **Ancora senza sala** sono già scelti.
2. Compili il **Nome della lezione** e il suo **Prezzo**. Sotto il prezzo sta quanto paga un cliente.
3. Tocchi ogni **Giorno** in cui si tiene la lezione e imposti l'**Ora di inizio**.
4. Controlli **Durata in minuti** (60) e **Posti** (12, o quanti ne contiene la sala se sono meno), poi tocchi **Salva**.

- Più giorni si salvano in una volta, tutti alla stessa ora. Poi ogni giorno sta da solo nell'orario: lo apra per modificare solo quel giorno.
- La lezione fa allora parte dei Suoi **Servizi**, e chi la tiene dei Suoi **Professionisti**. **Lei** collega il Suo account; i clienti leggono il Suo nome solo quando Lei accetta.
- Con **Ancora senza sala** la lezione si può prenotare: l'orario e il Calendario lo dicono, e i clienti non leggono alcun luogo. La apra più tardi e scelga la **Sala**.
- Se un giorno non si può salvare, perché l'insegnante o la sala è già occupata, non si salva nulla e il modulo conserva ciò che ha scritto.

**Vedi anche:** [Offerto come sessione](help:user.money.services.session) · [Professionisti](help:user.sessions.practitioners) · [Sale delle sessioni](help:user.sessions.rooms)

<!-- anchor: user.sessions.timetable.course -->
#### Un corso nell'orario

Un corso è una serie di sessioni che si prenotano e si pagano come una cosa sola: sei lunedì sera a un solo prezzo, per esempio.

1. Offri il servizio come **Un corso** (vedi [Offerto come sessione](help:user.money.services.session)).
2. In **Orario**, tocca **Aggiungi una lezione alla settimana** e scegli quel servizio. Il modulo chiede allora anche il corso.
3. Compila **Titolo del corso** e **Numero di sessioni**.
4. In **Prezzo di questo corso**, scrivi quanto costa l'intero corso. Se vuoto, costa quanto il suo servizio.
5. Imposta il giorno, l'ora e il **Primo giorno**, poi salva.

- Il corso ha una sessione alla settimana dal suo primo giorno. Un giorno di chiusura si salta: il corso mantiene il suo numero di sessioni.
- Il corso ha almeno tante sessioni quante si sono già tenute o sono prenotate.
- Un nuovo prezzo vale per chi prenota da allora in poi. Chi ha prenotato mantiene l'importo accettato.

**Vedi anche:** [Prenotare un corso](help:user.sessions.course) · [Elenco presenze](help:user.sessions.roster)

<!-- anchor: user.sessions.timetable.leaders -->
#### Insegnanti e organizzatori

Più persone possono guidare insieme una lezione: insegnanti, che la danno, e organizzatori, che accolgono le persone e ne registrano l'arrivo.

1. In **Orario**, apra la lezione e vada a **Insegnanti e organizzatori**.
2. Sotto **Aggiungi**, tocchi la persona. Chi dà questa lezione entra come insegnante, chiunque altro come organizzatore.
3. Scelga **Insegnante** o **Organizzatore** accanto a ogni nome e imposti l'ordine con le frecce. Al primo posto c'è un insegnante: **Guida il corso**.
4. Salvi.

- Chi prenota legge i nomi in quest'ordine, quelli di chi ha accettato di essere nominato.
- Nel Calendario, sotto **Corsi**, una lezione nomina tutti quelli che la conducono, prima la persona responsabile.
- Un organizzatore trova la lezione tra le proprie, legge l'elenco presenze e registra gli arrivi. La nota della lezione e le schede dei clienti restano agli insegnanti.
- Una data può avere persone e posti propri: tocchi la lezione nel Calendario, sotto **Corsi**, cambi **Insegnanti e organizzatori** o **Posti**, tocchi **Aggiungi alla bozza**, poi **Pubblica**. **Usa gli insegnanti e gli organizzatori dell’orario** e **Usa i posti dell’orario** ridanno alla data ciò che dice l'orario.
- Per chiudere una data alle prenotazioni, metta in **Posti** il numero di quelli già prenotati. Nessun altro può prenotare, e chi lo chiede attende un posto.

**Vedi anche:** [Professionisti](help:user.sessions.practitioners) · [Elenco presenze](help:user.sessions.roster)

<!-- anchor: user.sessions.planner -->
### Pianificare le lezioni nel Calendario

**Destinatari:** Amministratore · Proprietario

Una settimana non è come le altre: manca un insegnante, una sala è occupata, si aggiunge una lezione. La cambi nel Calendario; chi prenota non vede nulla finché Lei non pubblica.

**Passaggi**

1. Apra il [Calendario](app:/calendar) e scelga **Corsi**. Mostri i giorni come calendario, **Per sala**, **Per professionista** o come **Elenco**.
2. Trascini una lezione sul nuovo giorno, sulla nuova ora, sulla nuova sala o sul nuovo professionista. Il Calendario chiede se cambia solo questa data o ogni settimana a partire da essa.
3. Tocchi un orario libero, oppure **Nuovo corso**, per aggiungerne una. Tocchi una lezione per cambiarne le persone o i posti in quella data, oppure per scegliere **Annulla questa data**.
4. Ogni modifica sta nella bozza, sotto i giorni. Tocchi **Rivedi** per leggere le modifiche o toglierne una, poi **Pubblica**.

**Da sapere**

- Chi ha prenotato la data che Lei sposta segue la lezione e viene avvisato una volta, a meno che gli **Avvisi di sessione** siano disattivati. In **Rivedi** può scegliere altrimenti: **Lasciare la lezione com’era**, **Spostarla con le persone iscritte** o **Annullarla per le persone iscritte**, che restituisce ciò che ha pagato il loro posto. Una modifica per ogni settimana lascia come sono le date già prenotate.
- **Pubblica** applica tutte le modifiche o nessuna: se una non va più bene, la bozza resta e la nomina. Dopo, un elenco nomina le lezioni prenotate che sono rimaste, spostate o annullate, e ogni data che non è stata modificata perché la sua sala è occupata.
- Una lezione iniziata resta com’è, con le sue persone e ciò che ha pagato i loro posti, e nessuna lezione va a un orario già passato: **Rivedi** la nomina, con giorno e ora, prima che Lei pubblichi.
- **Copia la settimana scorsa** aggiunge ogni lezione della settimana precedente che l'orario non riporta da sé. Una lezione già copiata non viene copiata di nuovo.
- **Per progetto** dà a ogni progetto una riga con il suo lavoro datato; un tocco apre il progetto. È offerto a chi emette fatture dalle Vendite.

**Vedi anche:** [Orario](help:user.sessions.timetable) · [Prenotare una sala](help:user.sessions.reserve-room) · [Giorno, settimana, mese ed elenco nel Calendario](help:user.reserve.calendar-views)

<!-- anchor: user.sessions.products -->
### Carnet e abbonamenti

**Destinatari:** Amministratore · Proprietario

Tiene ciò che l'attività vende per pagare le sue sessioni: un carnet di più sessioni, una prova, una sessione singola o un abbonamento.

**Passaggi**

1. Apra **Dati anagrafici** e tocchi **Carnet e abbonamenti**.
2. Tocchi **Aggiungi un prodotto** e ne scelga il tipo: **Carnet**, **Prova**, **Sessione singola** o **Abbonamento**.
3. Gli dia un nome e ciò che offre: per un carnet o una prova, le **Sessioni** e per quanti giorni è **Valido** dall'attivazione; per un abbonamento, le **Sessioni consentite** (illimitate, a settimana o al mese). I numeri sono già compilati: un carnet come il primo in vendita, in ordine di nome, altrimenti 10 sessioni e 180 giorni; una prova o una sessione singola, 1 sessione e 30 giorni. Un numero che ha scritto resta quando cambia il tipo.
4. Indichi il **Prezzo** con IVA; l'importo senza IVA compare sotto. Scelga le **Categorie di servizi coperte** (nessuna: tutti i servizi a sessione) e, se la cassa lo vende, l'articolo come cui è **Venduto in cassa**. Salvi.

**Da sapere**

- La scheda compare quando la funzione **Carnet di sessioni** è attiva e può gestire i servizi.
- Con il **Catalogo di abbonamenti e carnet** attivo, questa pagina è il catalogo limitato a ciò che si conta in sessioni, e i carnet e gli abbonamenti dello studio si modificano lì.
- Se una delle Sue categorie di servizi è un'[attività](help:user.money.service.categories.activity), i carnet stanno insieme sotto l'attività per cui valgono: alla vendita, all'acquisto di un posto in una lezione e in questa pagina, con il catalogo attivo o disattivato. Un carnet per più di un'attività sta sotto **Più attività**, uno per tutto sotto **Tutte le attività**.
- Una modifica vale per la prossima vendita. Ciò che una persona possiede già conserva le condizioni con cui è stato venduto.
- Due prodotti attivi non sono mai venduti come lo stesso articolo di cassa.
- Se qualcuno ha modificato il prodotto da quando lo ha aperto, la modifica viene rifiutata e l'elenco viene riletto.
- Un prodotto non si elimina mai: tocchi **Ritira** per non venderlo più, e **Ripristina** dall'elenco **Ritirati**.

**Vedi anche:** [Sale delle sessioni](help:user.sessions.rooms)

<!-- anchor: user.sessions.booking -->
### Lezioni

**Destinatari:** Membro · Amministratore · Proprietario

Prenota un posto nelle lezioni delle prossime settimane (8, se l'attività non imposta un altro numero), si iscrive alla lista d'attesa di una lezione al completo e annulla.

[Simulazione in inglese](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=it-class) · Léa prenota uno dei dodici posti. Confronta la conferma personale con gli undici posti ancora disponibili per il centro.

**Passaggi**

1. Apra **Lezioni**. Le prossime lezioni stanno in un elenco per giorno; scelga **Settimana** o **Mese** e **Calendario** per vederle sulle loro ore. Ognuna nomina la sua sala, chi la conduce e quanti posti restano o quante persone attendono. Una lezione condotta da più persone nomina tutte quelle che hanno accettato di essere mostrate, prima la responsabile; se nessuna ha accettato, si legge **Professionista non indicato**. **Filtri** restringe l'elenco a una lezione, un professionista o un livello. Una lezione con un prezzo lo mostra con la sua IVA, oppure **Coperta dal Suo carnet** quando qualcosa che possiede la paga; una lezione gratuita non dice nulla di denaro.
2. Tocchi **Prenotare** per un posto, o **Lista d'attesa** quando la lezione è al completo. Il messaggio che segue offre **Annulla** finché restituire il posto non costa nulla.
3. Per venire in un'altra data, tocchi la lezione, poi **Cambia data**, poi **Scegli questa** accanto alla data che vuole.
4. Per restituire un posto, tocchi **Annullare la prenotazione**; in lista d'attesa, **Lasciare la lista**.

**Da sapere**

- Se nulla di ciò che possiede paga la lezione, la prenotazione viene rifiutata e il messaggio dice quanto costa. Finché l'attività vende un carnet per quella lezione, **Acquista questo posto** compare accanto al messaggio. Se non è stato possibile leggere i prezzi, la pagina lo dice e non ne mostra nessuno; può prenotare comunque.
- Quando si libera un posto, lo prende la prima persona in attesa. Se prima bisogna pagare, il posto le è tenuto per un po': **Prendere il posto** lo prenota; trascorso quel tempo, passa alla persona successiva.
- **Cambia data** porta a un'altra data della stessa lezione che ha ancora un posto e porta con sé ciò che l'ha pagata. Il Suo posto resta Suo finché non lo è il nuovo. È offerto finché l'annullamento è gratuito.
- Un annullamento dopo il termine dell'attività è tardivo: le viene chiesto prima, e secondo la regola dell'attività la sessione usata può restare consumata. Una prenotazione mantiene la regola con cui è stata fatta.
- Se la risposta non arriva, **Invia di nuovo** è sicuro: niente viene prenotato due volte.
- **Annullare la prenotazione** e **Lasciare la lista** chiedono prima e indicano la lezione; **Tenere il posto** non cambia nulla.
- Con un lettore di schermo, ogni pulsante indica la sua lezione: giorno, ora, sala e professionista.
- Un corso si prenota intero: tutte le sue sessioni, o nessuna ([Prenotare un corso](help:user.sessions.course)).

<!-- anchor: user.sessions.course -->
### Prenotare un corso

**Destinatari:** Membro · Amministratore · Proprietario

Prenota un corso come una cosa sola: un pulsante le dà un posto in ogni data futura, a un solo prezzo.

**Passaggi**

1. Apra **Lezioni** e trovi una sessione del corso. Il suo pulsante è **Prenota il corso**.
2. Lo tocchi. La finestra indica il corso, ogni data futura e il prezzo dell'intero corso.
3. Tocchi **Prenota il corso** nella finestra: ogni data è prenotata. Un corso su richiesta ha invece **Richiedi il corso**, che invia una sola richiesta per tutte le sue date.
4. Per rinunciare al corso, tocchi **Annulla il corso**.

**Da sapere**

- Una sessione di un corso si prenota con il corso, non da sola. Quando una data è al completo, il messaggio la indica e il corso non viene prenotato: serve un posto in ogni data. Un corso non ha lista d'attesa.
- Il prezzo è dovuto una volta, per l'intero corso, e lo studio lo salda con lei con una sola fattura. Una tessera non paga un corso. Se il corso è già iniziato, prenota le date che restano al prezzo intero.
- Può annullare fino al termine della prima sessione prenotata con il corso: allora non deve nulla, e una fattura già emessa viene stornata con una nota di credito. Dopo, la regola dell'attività per gli annullamenti tardivi decide sull'intero importo; una volta iniziata quella prima sessione, i suoi posti futuri si liberano e l'importo resta.
- Rinunciare a una sola sera libera il suo posto quella sera e non cambia alcun importo. Se l'attività annulla una sera su più sere, lo regola con lei.

**Vedi anche:** [Lezioni](help:user.sessions.booking) · [Chiedere di partecipare a una lezione](help:user.sessions.requests)

<!-- anchor: user.sessions.requests -->
### Chiedere di partecipare a una lezione

**Destinatari:** Membro · Amministratore · Proprietario

Ad alcune lezioni si partecipa su richiesta: lei chiede, e lo studio accetta o rifiuta.

**Passaggi**

1. Apra **Lezioni**. Una lezione su richiesta mostra **Su richiesta** sotto i suoi posti, e il suo pulsante è **Chiedi di partecipare**.
2. Tocchi **Chiedi di partecipare**, scriva un **Messaggio (facoltativo)** per chi decide e tocchi **Invia la richiesta**.
3. La lezione mostra ora **In attesa dello studio**. Per ritirare la richiesta, tocchi **Ritira** e confermi con **Ritira**; **Tenerla** non cambia nulla.

**Da sapere**

- Una richiesta in attesa non tiene alcun posto. Accettata, il suo posto è prenotato verificando di nuovo le regole della lezione e ciò che la paga, e lei ne è informato. Se la lezione è piena in quel momento, l’accettazione è rifiutata e la richiesta continua ad attendere, oppure lei passa in lista d’attesa, come imposta l’attività (**Corsi: accettare una richiesta quando è pieno**).
- Le richieste si chiudono 24 ore prima dell’inizio, salvo diversa impostazione (**Corsi: chiusura delle richieste prima dell’inizio**); una richiesta ancora in attesa scade allora.
- Il messaggio contiene al massimo 280 caratteri, salvo diversa impostazione (**Corsi: lunghezza del messaggio di una richiesta**); con 0 non è offerto alcun messaggio.
- Una richiesta non accettata lo indica sulla lezione, con il motivo se è stato dato; può chiedere di nuovo.
- Un corso si chiede una volta, per tutte le sue sessioni, con **Richiedi il corso** ([Prenotare un corso](help:user.sessions.course)).
- Se la risposta non arriva, invii di nuovo: la richiesta non è mai inviata due volte.

**Vedi anche:** [Lezioni](help:user.sessions.booking)

<!-- anchor: user.sessions.held -->
### I miei carnet e abbonamenti

**Destinatari:** Membro · Amministratore · Proprietario

I suoi carnet, lezioni di prova, lezioni singole e abbonamenti nell'attività in cui si trova: cosa resta e fino a quando, e i suoi abbonamenti mensili.

**Passaggi**

1. Apra **Lezioni** e tocchi **I miei carnet e abbonamenti**, oppure lo scelga nel menu a tre puntini di [Le mie finanze](app:/me/data?view=finances).
2. Ogni carnet mostra le lezioni rimaste su quelle vendute e il giorno fino al quale è valido; un abbonamento con una quota mostra le lezioni usate questa settimana o questo mese.
3. In **Abbonamenti mensili**, ciascuno mostra il prezzo al mese, il mese in corso, il prossimo mese fatturato e il giorno in cui una sospensione, una disdetta o una fine ha effetto. **Terminare l'abbonamento** lo chiude con il mese in corso, senza dare un motivo; la domanda indica l'ultimo giorno.

**Da sapere**

- Ciò che possiede mantiene le condizioni della sua vendita: una modifica successiva del prodotto non cambia nulla qui.
- Un carnet venduto e non ancora pagato mostra **In attesa del pagamento**; paga una lezione una volta saldato il suo pagamento.
- Le date sospese spostano la fine di un carnet di altrettanti giorni; una lezione in quelle date non è pagata con esso.
- Per sospendere o disdire un abbonamento, si rivolga all'attività: fa la modifica, e la fatturazione la segue.

<!-- anchor: user.sessions.withdrawal -->
### Recedere da un abbonamento acquistato online

**Destinatari:** Membro · Amministratore · Proprietario

Invii un avviso di recesso per un abbonamento acquistato online e legga com’è andata.

**Passaggi**

1. Prima dell’acquisto, la finestra dice fino a quando si può inviare qui un avviso per l’abbonamento, che nessun periodo è registrato, o che una sola lezione a data fissa è esclusa.
2. Apra **Lezioni** e **I miei carnet e abbonamenti**, oppure l’elenco delle lezioni in **Io** se non è membro. **Abbonamenti acquistati online** mostra i suoi abbonamenti.
3. Tocchi **Recedere da questo acquisto**, legga che cosa viene annullato, aggiunga un messaggio se vuole e tocchi **Invia avviso**.
4. La finestra mostra quando l’avviso è stato ricevuto, che cosa è stato restituito e che cosa resta aperto. Lo stesso testo resta in **Abbonamenti acquistati online**.

**Da sapere**

- Le lezioni prenotate future pagate dall’abbonamento vengono annullate. Le lezioni frequentate, mancate o annullate troppo tardi restano usate, secondo le regole dell’azienda.
- Ciò che non è stato usato viene accreditato con una nota di credito. L’app non sposta denaro: l’azienda indica se la somma è stata rimborsata o tenuta come credito.
- Se nessun periodo è registrato, il suo avviso viene conservato e l’abbonamento resta com’è finché l’azienda decide.
- Per l’azienda: gli avvisi aperti si trovano nella schermata dei pagamenti da abbinare, e ciascuno sulla sua fattura. Li definisce chi gestisce la fatturazione; accettare un avviso o riprovare l’accredito richiede anche il diritto di emettere fatture.

<!-- anchor: user.sessions.notices -->
### Avvisi che ricevo

**Destinatari:** Membro · Amministratore · Proprietario

Quando l’attività invia gli avvisi di sessione, viene avvisato nel suo account e con una notifica sulle lezioni che prenota: la prenotazione confermata, un promemoria prima dell’inizio, un posto tenuto per lei dalla lista d’attesa, una lezione annullata.

**Passaggi**

1. Apra **Lezioni** e tocchi **Avvisi che ricevo**.
2. Attivi o disattivi **Quando una prenotazione è confermata** o **Un promemoria prima che inizi la sessione**. Ogni interruttore viene salvato subito.
3. Tocchi una voce del suo account per aprire la lezione di cui parla.

**Da sapere**

- Un posto tenuto per lei e una lezione annullata sono sempre comunicati: cambiano ciò che deve fare o ciò che ha pagato.
- Una notifica non dice mai quale lezione, quando né dove; la voce del suo account sì.
- Un promemoria viene controllato di nuovo poco prima dell’invio: una lezione spostata, annullata o che lei ha disdetto non ne invia, e nemmeno un promemoria disattivato dopo la prenotazione.
- L’attività stabilisce quanto prima di una lezione arriva il promemoria, nelle sue impostazioni (Corsi: ricordare a chi ha prenotato); 0 non ne invia.
- Se una notifica non raggiunge il suo telefono, la voce del suo account resta e la sua prenotazione non viene toccata.
- Se tiene dei corsi, compaiono altri tre interruttori: qualcuno prenota una delle sue lezioni dopo il termine di annullamento, qualcuno annulla il suo posto dopo di esso, e una sua lezione viene annullata per poche prenotazioni. Ogni voce apre i partecipanti della lezione. Non viene avvisato di ciò che ha fatto lei stesso, e quando un altro insegnante prende una lezione, i suoi avvisi non sono più per lei.
- Se l'attività vende carnet, compare un altro interruttore: **Il mio carnet sta per scadere**. Un carnet, una prova o un abbonamento venduto per un periodo viene segnalato una volta nel suo account e con una notifica quando si avvicina l'ultimo giorno, con il suo nome e quel giorno; la voce apre i suoi carnet e abbonamenti, dove lo rinnova. Non viene segnalato nulla se lo ha rinnovato, se è stato prolungato o esaurito, o se un abbonamento in corso lo rinnova. L'attività stabilisce quanti giorni prima nelle sue impostazioni (Corsi: avvisare che un carnet sta per scadere); 0 non avvisa nessuno.

<!-- anchor: user.sessions.appointments -->
### Prenota un appuntamento

**Destinatari:** Membro · Amministratore · Proprietario

Quando l’attività offre appuntamenti (un massaggio, una lezione privata), ne prenota uno in un orario libero di un professionista: un servizio, un professionista o chiunque, un giorno e uno degli orari liberi.

**Passaggi**

1. Apra **Lezioni** e tocchi **Prenota un appuntamento**.
2. In **Cosa**, scelga il servizio; in **Con chi**, un professionista o **Chiunque**.
3. Scelga un **Giorno**, poi uno degli **Orari liberi**, e tocchi **Prenota**.

**Da sapere**

- Gli orari liberi derivano dagli orari del professionista, meno ciò che è già prenotato, con il tempo che il servizio tiene libero prima e dopo. L’attività fissa questi tempi e l’intervallo tra due orari liberi nelle sue impostazioni (Appuntamenti: intervallo tra gli orari liberi, tempo tenuto libero prima, tempo tenuto libero dopo); un servizio può fissare i propri sulla sua scheda, in **Tempi dell’appuntamento**.
- Quando un servizio chiede un acconto (una parte del suo prezzo, fissata dall’azienda o nella scheda del servizio in **Tempi dell’appuntamento**), la prenotazione tiene l’orario ed emette la fattura d’acconto. L’orario resta riservato per il tempo fissato dall’azienda (30 minuti salvo altra impostazione) e la prenotazione finisce prima della fine della cancellazione gratuita. Paghi la fattura dalle Sue finanze: **Paga** nella conferma le apre. Pagato per intero in tempo, l’appuntamento è confermato.
- Se non è pagato quando la prenotazione finisce, l’orario torna libero e la fattura d’acconto è stornata da una nota di credito: non deve nulla. Il denaro che arriva comunque resta il Suo credito presso l’azienda, che annota se è stato rimborsato o resta come credito; l’appuntamento non torna.
- Un acconto è chiesto solo dove il paese dell’azienda lo fattura (oggi Francia e Regno Unito); altrove un servizio che lo chiede non si può prenotare e la sua scheda dice perché. Un orario troppo vicino alla fine della sua cancellazione gratuita non è riservato con acconto, e Lei ha al massimo tanti acconti non pagati quanti l’azienda ne consente (Appuntamenti: acconti non pagati per persona, uno salvo altra impostazione).
- Per l’azienda: un acconto pagato dopo la fine della sua prenotazione compare in cima a **Pagamenti da abbinare**, dove chi gestisce la fatturazione lo segna come **Rimborsato** o **Tenuto come credito**.
- Quando una sala è anche uno spazio che i membri prenotano (un ufficio, un tavolo), vi si offre un orario solo se nessuno ha prenotato quello spazio, il piano in cui si trova o un posto al suo interno, per quell’orario. Un’altra sala libera dello stesso tipo continua a offrire l’orario.
- **Chiunque** assegna l’orario al primo professionista che lo ha libero, in un ordine fisso. Sono nominati solo i professionisti che hanno accettato di essere mostrati.
- Se qualcun altro ha prenotato lo stesso orario poco prima di Lei, viene avvisato e Le vengono proposti gli **Orari liberi successivi**: ne tocchi uno per sceglierlo.
- Se la connessione cade durante la prenotazione, tocchi **Invia di nuovo**: non viene mai prenotato due volte.
- Il Suo appuntamento compare poi in **Lezioni** come una lezione di una persona. Finché dura la cancellazione gratuita, **Spostare** accanto apre gli orari liberi dello stesso servizio: ne scelga uno e tocchi **Spostare a**. Un acconto, pagato o ancora trattenuto, e il prezzo seguono l’appuntamento, e l’orario precedente torna libero.
- **Annullare** libera l’orario. Annullato in tempo, un acconto pagato è restituito con una nota di credito; uno non pagato è stornato con una nota di credito, come alla fine della sua prenotazione. Annullato dopo la cancellazione gratuita, o se non si presenta, le regole del servizio possono trattenere l’acconto: l’attività lo tratta come ha scelto il titolare.
- Quando l’appuntamento ha avuto luogo, Le viene fatturato il resto del prezzo (il prezzo meno l’acconto), citando la fattura di acconto; le due danno il prezzo.
- Prima della prenotazione la pagina mostra il prezzo, la durata, il professionista e l’acconto con l’ora entro cui va pagato. Prima di una cancellazione la domanda dice se un acconto pagato viene restituito o trattenuto, e perché, oppure che l’attività può addebitare il prezzo.
- Per l’attività: un appuntamento avvenuto senza acconto figura con il suo prezzo tra ciò che La aspetta, finché non viene fatturato dalla sua pagina. Anche un appuntamento mancato o cancellato in ritardo vi figura, se le regole del servizio lo fanno pagare, e la sua fattura dice quale dei due era. Così vengono proposti per la fatturazione gli appuntamenti dal 1º gennaio 2027 in poi; quelli precedenti restano come sono.
- Per l’attività: in **Valori delle impostazioni**, sotto le impostazioni degli appuntamenti e finché è chiesto un acconto (dall’attività o da uno dei suoi servizi), **Acconti trattenuti su una cancellazione tardiva** stabilisce come viene trattato un acconto trattenuto: trattenuto come fatturato, stornato con una nota di credito e un indennizzo di cancellazione fuori campo IVA, oppure restituito con una nota di credito. Il trattamento suggerito per il suo paese è preselezionato; lo confermi con il suo commercialista, poi tocchi **Confermare questa scelta**. Finché non lo fa, ogni acconto viene restituito. La cronologia delle impostazioni conserva chi ha scelto e quando. Una nota di credito si regola con la persona come ogni nota di credito (rimborsata o compensata con una fattura); nulla è rimborsato automaticamente.
- In **Io**, un appuntamento compare come tale, accanto alle Sue lezioni e ai Suoi posti. Un assistente che ha collegato può prenotare un appuntamento per Lei, con le stesse regole.

<!-- anchor: user.members.client-records -->
### Tenere la scheda di un cliente

**Destinatari:** Membro · Amministratore · Proprietario

La scheda di un cliente conserva note su di lui per una finalità, e i consensi che ha dato. Si trova nella scheda del membro, scheda **Scheda cliente**, e nella scheda di un cliente di fatturazione, sotto **Schede clienti**.

**Passaggi**

1. Apra il cliente, poi **Scheda cliente**.
2. Tocchi **Nuova scheda**, dica a cosa serve e tocchi **Salva**.
3. Apra la scheda e tocchi **Aggiungi una nota**; tocchi una nota per correggerla.
4. Tocchi **Registra un consenso**: la finalità, la versione del documento, la decisione e, se lo registra per il cliente, dove l’ha dato.

**Da sapere**

- Un professionista legge la scheda di un cliente finché c’è un appuntamento con lui in arrivo, e per alcuni mesi dopo l’ultimo; il passo di configurazione **Schede clienti: periodo di lettura** fissa quanti. Un appuntamento conta quando l’ha prenotato qualcun altro, o quando il cliente è venuto.
- Oltre, solo l’assegnazione dell’amministratore delle schede apre la scheda. Una nota segnata come sensibile è letta solo dal suo autore, da un professionista assegnato e dall’amministratore.
- Una correzione non sovrascrive mai: ogni versione resta. Se qualcuno ha cambiato la nota da quando l’ha aperta, Le viene detto e la riapre.
- Ogni apertura di una scheda viene registrata. Una pagina che non può aprire dice solo che Le è chiusa.
- Un consenso copre la versione del documento che nomina; una nuova versione si chiede di nuovo. Una revoca è una nuova decisione, e le precedenti restano.
- **Chi ha letto la scheda di questo cliente** apre un elenco: chi ha aperto qualcosa, quando, per quale motivo, che cosa è stato aperto e quante versioni di note, il più recente per primo; tocchi una riga per vedere che cosa ha letto quella persona. Lo vedono solo le persone con il diritto **Vedere chi ha letto le schede clienti**: il proprietario e chi lo riceve da lui nella pagina dei ruoli. L’elenco non dice mai che cosa contiene una scheda e non ne apre nessuna.
- L’amministratore delle schede può toccare **Esporta la scheda per il cliente**, per esempio quando il cliente la chiede. Indichi il motivo: è conservato, e il cliente può leggerlo nell’esportazione dei propri dati. Il file (JSON) contiene le schede, ogni versione delle note, i consensi e le assegnazioni. Lascia fuori, e lo dice, se l’azienda deve conservare una scheda più a lungo e chi l’ha letta. Ogni esportazione sta nell’elenco di chi ha letto.
- Un file esportato, stampato o consegnato si trova fuori da DesKilo: ciò che qui viene poi cambiato o rimosso non cambia quelle copie.

<!-- anchor: user.members.client-record-disposal -->
### Eliminare schede clienti

**Destinatari:** Amministratore · Proprietario

La pagina è per chi amministra le schede dei clienti, finché sono attive. La riga «Schede arrivate al termine della loro politica» si trova nella pagina dei membri e nella pagina della privacy.

Una scheda arrivata al termine della sua politica di conservazione è **scaduta**. La pagina elenca ciò che è scaduto oggi, secondo il giorno dell’attività: di chi è la scheda, il suo tipo, quando è stata creata, con quale politica e versione è conservata, che cosa ne sarà fatto e da quando è scaduta. Non mostra mai che cosa dice una scheda. Quando un’iscrizione è stata cancellata, sono scadute anche le schede su quella persona.

**Che cosa fa ogni azione**

- **Resa anonima:** il contenuto e il legame con il cliente vengono tolti. Di una scheda resa anonima restano il suo tipo, la politica con cui era conservata e il giorno in cui è stata creata.
- **Cancellata:** la scheda viene tolta con tutto ciò che contiene.
- **Archiviata:** la scheda resta e si può leggere, e non cambia più.

Rendere anonimo e cancellare non si possono annullare.

**Passaggi**

1. Aprire la pagina. Nulla è scelto in anticipo.
2. Spuntare le schede, o scegliere tutte quelle mostrate che possono andare.
3. Toccare il pulsante. La domanda dice per ogni azione quante schede sono. Confermare.
4. Leggere che cosa è stato di ogni scheda: fatto, lasciata com’è con il motivo, o non riuscito. Ogni scheda viene esaminata di nuovo in quel momento: quella cambiata nel frattempo, bloccata o non più scaduta resta com’è.

Se la risposta non arriva, la pagina dice che non conosce l’esito. Chiedere di nuovo: è la stessa eliminazione e nulla avviene due volte.

**Conservare una scheda: il blocco**

Un blocco impedisce di eliminare schede finché qualcuno non lo toglie. Vale per una scheda o per tutte le schede clienti dell’attività. La pagina elenca i blocchi in vigore sotto le schede, prima quello di tutta l’attività: chi l’ha messo, quando e perché, e di una scheda il cliente, il tipo, il giorno e lo stato. Chi amministra le schede clienti vede i blocchi, li mette e li toglie; non sono mostrati a nessun altro.

- **Mettere:** tocca **Metti un blocco** accanto a una scheda, o **Blocca tutte le schede** sotto l’elenco, e scrivi il motivo. Un blocco su tutte le schede ferma l’eliminazione per tutti i clienti finché dura, qualunque cosa sia scaduta.
- **Vedere perché:** tocca **Perché è conservata** accanto a una scheda bloccata.
- **Togliere:** tocca **Togli il blocco** e scrivi il motivo. Toglierlo non elimina nulla; una scheda scaduta che nessun altro blocco tiene si può scegliere dopo. Se qualcuno l’ha tolto prima, la pagina lo dice.

**Assegnare una politica a una scheda da rivedere**

1. Accanto alla scheda tocca **Assegna una politica**. Sono mostrate le politiche in vigore per schede del suo tipo, ognuna con i suoi mesi e ciò che accade alla fine.
2. Scegline una e conferma. Assegnarla non elimina nulla; da allora la politica dice quando la scheda scade.

Se qualcuno ha modificato la scheda nel frattempo, la pagina lo dice e la mostra di nuovo. Se nessuna politica è adatta, la definisce chi può cambiare le impostazioni dell’attività in **Politiche di conservazione**.

**Da sapere**

- Nulla si elimina da solo. Un’eliminazione comincia sempre con una persona su questa pagina.
- Un giorno successivo mostra ciò che sarà scaduto entro allora. Quella vista guarda solo avanti; da lì non si può eliminare nulla.
- Una scheda tenuta da un **blocco** è mostrata e lo dice. Non si può scegliere e resta finché dura il blocco.
- **Da rivedere** elenca le schede che nessuna politica elimina, ognuna con il suo motivo: non nomina una politica, la sua politica è ritirata, non ancora in vigore, è cambiata nel frattempo o non fissa alcun termine.
- Che cosa resta dopo un’eliminazione: i consensi, l’elenco di chi ha aperto una scheda e la nota che l’eliminazione è avvenuta.
- Che cosa non è compreso: le copie fuori da DesKilo, come i file esportati e le stampe, e i backup finché non scadono.
- L’attività fissa i suoi termini e ne risponde. DesKilo non ne propone.

<!-- anchor: user.members.employment -->
### Impiego e dipendenti

**Destinatari:** Proprietario · Amministratore
Con la funzione «Dipendenti» attiva, la scheda di un membro ha la sezione **Impiego** al posto dell’interruttore. Mostra le condizioni di oggi, la **prossima modifica**, la **cronologia** e se è indicato un **conto bancario**. Da qui non si paga né si contabilizza nulla, e l’app non calcola lordo, netto o imposte: l’importo è quello indicato dall’ufficio paghe.

**Chi legge che cosa**

- Tu leggi le tue condizioni e il tuo conto bancario.
- «Vedere le paghe» legge le condizioni di tutti e se è indicato un conto.
- «Gestire le paghe» legge le condizioni e i conti, e li modifica.
- Un proprietario il cui ruolo non ha nessuno dei due diritti legge solo se è indicato un conto.
- Nessun altro ha la sezione.

**Modificare un impiego** (con «Gestire le paghe»)

- **Aggiungi condizioni** da un giorno. Quelle ancora aperte terminano il giorno prima; il modulo lo dice prima di salvare.
- **Correggi queste condizioni** quando qualcosa è stato indicato male.
- **Termina l’impiego** nel suo ultimo giorno. Le condizioni che inizierebbero dopo vengono ritirate; il modulo le nomina. Prima, l'attività nomina gli altri ruoli che la persona mantiene; veda [Ruoli qui](help:user.members.roles-here).
- **Indica il conto bancario**, o di’ che non c’è più. Un conto che non supera il controllo resta ed è contrassegnato.

La cronologia conserva ogni versione. Un importo che nessuno ha indicato si legge «Importo non indicato» e non conta mai come zero. Se qualcun altro ha modificato l’impiego mentre scrivevi, il modulo lo dice, rilegge e conserva i tuoi dati.

**La pagina Dipendenti** è nel menu per chi ha uno dei due diritti. Elenca per ogni persona da quando, l’importo, la base, la scadenza, il conto e la prossima modifica, con un totale per valuta. Chi non ha un importo è nominato accanto al totale.

**Le assenze** stanno sulla stessa scheda per chi può gestire i membri, con le assenze attive: chiedere un’assenza per questa persona, segnalarla assente ora e terminarla al ritorno. La persona lo vede in Io. Il motivo non è mostrato sulla scheda.

<!-- anchor: user.sessions.roster -->
### Elenco presenze

**Destinatari:** Amministratore · Proprietario

Le persone prenotate a un corso, chi è venuto e chi no: le registri quando arrivano.

**Passaggi**

1. Apra **Elenco presenze** dal menu. Elenca le sessioni di oggi con quanti sono venuti e quanti sono prenotati; **Le mie** mostra le sessioni che tiene lei, **Tutte** ogni sessione (tutte solo se i suoi diritti lo consentono); se non tiene alcuna sessione, l'elenco si apre su tutte e offre **Le mie** solo se tiene una sala. Le frecce cambiano giorno.
2. Tocchi una sessione. Le sue persone sono elencate sotto **Partecipanti**, ciascuna con il suo stato. In una finestra larga compaiono accanto all'elenco del giorno; un altro tocco mostra le persone di un'altra sessione.
3. Tocchi **Registra presenza** quando una persona arriva. Tocchi **Non è venuto** per una persona assente a sessione iniziata, e **Annulla** per prenotarla di nuovo.
4. Quando qualcuno arriva senza prenotazione, o vuole un posto in una sessione in arrivo, tocchi **Aggiungere un cliente**. Digiti almeno due lettere del nome e lo scelga, oppure tocchi **Nuovo cliente** e inserisca **Nome** e **Cognome**. La scheda dice che cosa accade ora e che cosa paga. Con la registrazione delle presenze aperta, tocchi **Aggiungere e registrare la presenza**: la persona è prenotata e registrata in un solo passaggio. Prima, chi prenota per i clienti tocca **Prenotare**; se la lezione è al completo, **Mettere in lista d’attesa**.

**Da sapere**

- Servono i diritti **Vedere gli elenchi dei partecipanti delle lezioni** per leggere un elenco e **Registrare le presenze alle lezioni** per registrare le presenze. Gli amministratori li hanno per impostazione predefinita; gli altri li ricevono tramite la gestione dei ruoli.
- Il personale registra da 30 minuti prima dell'inizio per impostazione predefinita (impostazione **Lezioni: apertura delle presenze prima dell'inizio**); una persona si registra dall'app da 15 minuti prima fino alla fine (**Lezioni: apertura della registrazione autonoma prima dell'inizio**, 0 la disattiva), mai su un posto che il personale ha segnato come assente. Chi si registra troppo presto legge quando si apre: **La registrazione si apre alle 12:00.**
- Accanto all'ora di arrivo, l'elenco dice come è stata registrata la persona quando non è stato il personale: **Registrato dall'app** per chi si è registrato da sé, **Registrato all'ingresso** per un badge al tablet dell'ingresso.
- Quando una lezione è piena, la **Lista d'attesa** sta sotto le sue persone: prima chi ha un posto libero riservato, con l'ora fino a cui lo è, poi le altre con il loro numero. Chiamale se non usano l'app. La lista sparisce quando la lezione è finita, e gli appuntamenti non ne hanno.
- Le presenze si chiudono 30 minuti dopo la fine per impostazione predefinita (impostazione **Lezioni: le presenze restano aperte dopo la fine per**): dopo non si registra né si segna più nessuno, e chi non è venuto conta allora come assente secondo la regola delle assenze dell'attività.
- Dopo la chiusura, una persona segnata come assente che invece era presente può ancora contare: tocchi **Segnala un check-in in ritardo** sulla sua riga. È una richiesta che decidono i validatori (regola di validazione **Check-in in ritardo a un corso**); la riga resta **Non è venuto** finché non viene accettata. Accettata, la persona conta come registrata e ciò che il suo posto ha consumato torna una volta; rifiutata, nulla cambia. Un posto viene esaminato una sola volta, e non c'è un termine per chiederlo.
- Su una sessione di **Le mie** ancora da tenere, tocchi **Chiedere un sostituto** se non può tenerla. Aggiunga una nota se lo desidera e tocchi **Inviare la richiesta**: le persone che pianificano le sessioni la ricevono una sola volta e decidono (regola di validazione **Sostituto per una sessione**). Lei resta l'insegnante della sessione finché la pianificazione non lo cambia; finché una richiesta è aperta, una seconda per la stessa sessione viene rifiutata.
- Sopra le persone di una sessione si trova la sua **Nota della sessione**: una breve nota logistica (la sala è cambiata, i tappetini da portare), di 500 caratteri al massimo. Tocchi **Scrivi una nota** o **Modifica la nota**, poi **Salva la nota**; la nota indica chi l'ha scritta per ultimo e quando, e una nota vuota la elimina. Chi tiene la sessione e chi prenota per qualsiasi professionista la leggono e la scrivono; un altro professionista non ne vede nulla. La salute di un cliente o i dettagli del suo caso non vanno mai qui: appartengono alla scheda cliente.
- La parola per le persone segue il tipo di attività (partecipanti, oppure clienti per uno studio o un salone) e può essere rinominata in **Terminologia**.
- Una persona senza prenotazione occupa un posto della sessione, e una tessera mancante non ferma nessuno alla porta: un corso a pagamento usa ciò che la persona possiede e, se non c'è nulla da usare, il posto resta **da pagare**. Lo stesso vale quando Lei prenota un corso per qualcun altro. Chi prenota per sé o si aggiunge da sé ha bisogno di una tessera, come prima, e così ogni persona aggiunta dal Suo assistente.
- Chi gestisce la fatturazione o i servizi legge sotto ogni nome che cosa ha pagato, **Tessera · 9 rimaste** o **Abbonamento**, oppure **Nessuna tessera · 20,00 € IVA inclusa da pagare**, e sopra le persone quanti posti sono da pagare e per quale importo. Gli altri non vedono alcun importo né nulla sul pagamento. Un posto da pagare si salda in tre modi, nel menu della riga su un telefono: **Usa una tessera** quando la persona ne possiede una, **Vendere una tessera**, la cui fattura deve essere pagata prima che la tessera valga, oppure **Addebita questa lezione**, che emette una sola fattura della lezione al suo prezzo IVA inclusa e richiede il diritto di emettere fatture. Un posto non viene mai addebitato due volte. Annullare la fattura rende il posto di nuovo da pagare; una nota di credito no. Un posto annullato in tempo non deve nulla, e una fattura già emessa per esso viene stornata con una nota di credito; uno annullato tardi senza tessera non deve nulla. Chi non è venuto deve la lezione, a meno che le Sue regole dicano che un'assenza non costa nulla. I posti prenotati prima che il corso avesse un prezzo restano gratuiti.
- Un posto di un corso indica il corso e il suo unico importo, **Corso: Breathwork · 90,00 £ da pagare per l'intero corso**. **Addebita questo corso** emette una sola fattura dell'intero corso; saldato da una sera, è pagato in tutte. Una tessera non paga un corso. Un corso che qualcuno ha annullato e deve ancora sta sotto le persone della sua prima sessione, in **Corsi annullati, ancora da pagare**, e si addebita lì.
- Chi gestisce la fatturazione e vede gli elenchi presenze trova i posti da pagare anche in **Cosa la aspetta**: quanti sono e quanto devono in tutto, IVA inclusa, anche quelli dei giorni passati. La riga apre la lezione che attende da più tempo e scompare quando ogni posto è saldato. Un corso conta una volta, con il suo intero importo.
- Un nuovo cliente è registrato solo con il nome: senza accesso, senza abbonamento, senza adesione. Due clienti con lo stesso nome restano due persone: scelga quello trovato prima di aggiungerne uno nuovo. Se qualcuno con questo nome è forse già qui, il modulo lo dice: [Chi è già qui](help:user.members.already-here).
- Se la connessione cade, tocchi di nuovo **Aggiungere e registrare la presenza**: la persona non viene mai aggiunta due volte.

<!-- anchor: user.sessions.reserve-room -->
### Prenotare una sala

**Destinatari:** Amministratore · Proprietario

Un professionista tiene una sala per un certo tempo, e nessun altro vi riceve una lezione, un appuntamento o una prenotazione.

**Passaggi**

1. Apra **Elenco presenze**, oppure **Corsi** nel [Calendario](app:/calendar), vada al giorno e tocchi **Prenota una sala**.
2. Dica a cosa serve la sala: **Sessioni dell’attività** o **Clienti propri del professionista**. Nulla è scelto al posto suo. Chi gestisce i servizi sceglie anche il professionista, oppure **Pulizia o manutenzione** per bloccare la sala senza nessuno.
3. Imposti il giorno e gli orari. Sono elencate tutte le sale: quelle libere si possono scegliere, le altre sono in grigio con il motivo (che cosa occupa la sala e fino a quando, o una regola dell'attività).
4. Scelga una sala e tocchi **Prenota**. Compare quel giorno sotto **Sale prenotate**, nel Calendario sotto **Corsi** e, per il professionista, sotto **Le mie sale questa settimana** in **Le mie**.
5. Tocchi una prenotazione per aprirla. **Sposta la prenotazione** le dà un'altra sala, un altro giorno o un'altra ora; **Annulla la prenotazione** libera la sala.
6. In una prenotazione per le sessioni dell'attività, chi pianifica tocca **Pianifica una lezione qui**: il modulo si apre con sala, giorno, ora e professionista già compilati.

**Da sapere**

- Il diritto **Prenotare sale** permette a un professionista di prenotare solo per sé; gli serve la propria scheda di professionista. Chi ha **Gestire servizi e pacchetti** prenota per chiunque e non è vincolato dalle regole seguenti.
- Gli orari, l'anticipo, la durata minima e massima, i clienti propri e l'approvazione si impostano per l'attività e per ogni sala (**Sale: approvazione** e le impostazioni accanto).
- Una prenotazione in attesa di approvazione tiene già la sua sala. Se la sposta chi gestisce i servizi, decide un'altra persona.
- Chi può solo vedere l'elenco presenze legge che una sala è **Occupata** e quando, mai da chi né perché.
- Una lezione pianificata in una prenotazione resta una bozza finché non tocca **Pubblica**: prima i clienti non vedono nulla. La pianificazione rifiuta una lezione in una sala tenuta da qualcun altro.
- Una prenotazione in cui ci sono già persone iscritte non si sposta né si annulla; le viene detto quante sono. Sposti o annulli prima quelle sessioni.
- Se la connessione cade, tocchi di nuovo **Prenota**: la sala viene prenotata una sola volta.

**Vedi anche:** [Elenco presenze](help:user.sessions.roster) · [Orario](help:user.sessions.timetable)

<!-- anchor: user.sessions.room-hire -->
### Noleggiare una sala per i propri clienti

**Destinatari:** Amministratore · Proprietario

Un professionista che prenota una sala per i propri clienti ne paga il prezzo. Lo legge prima di confermare e poi lo ritrova nella prenotazione.

**Passaggi**

1. Nell'elenco delle sale, tocchi **Prezzi di noleggio** su una sala e fissi quanto costa un'ora, una mezza giornata o una giornata, per tutti i professionisti o per uno di loro.
2. Apra un professionista e tocchi **Scegli il cliente**: le sue sale sono fatturate a questo cliente. Senza non può prenotare una sala per i propri clienti.
3. Quando un professionista prenota una sala per **Clienti propri del professionista**, il modulo mostra il prezzo, come si calcola e fino a quando l'annullamento è gratuito. Nulla viene inviato prima che il prezzo sia letto.
4. Tocchi la prenotazione per leggere il prezzo, l'importo addebitato e la fattura. **Annulla la prenotazione** dice prima quanto costa annullare.
5. Un professionista che non vede l'elenco presenze apre **Le mie sale** dal menu o dal calendario di **Io**.
6. Chi emette le fatture apre **Sale prenotate** dal menu, sceglie il giorno e tocca la sala noleggiata. **Scegli il cliente** stabilisce lì chi paga. Dopo l'uso della sala, **Fattura ora** crea subito la fattura invece che al momento abituale; il suo numero appare allora lì, e **Apri la fattura** la apre.

**Da sapere**

- Il prezzo è letto dal professionista e da chi può vedere le finanze. Chi gestisce solo i servizi legge che si applica un prezzo.
- Il prezzo è conservato alla prenotazione: cambiare i prezzi dopo non lo cambia. Se cambia mentre il modulo è aperto, guardi prima quello nuovo.
- Annullare troppo tardi costa la quota fissata dall'attività. Non costa nulla quando annulla l'attività, o quando è stata lei a prenotare o spostare la sala.
- Quando l'attività prenota una sala per un professionista o sposta la sua prenotazione, lui viene avvisato. L'avviso nomina la sala e l'ora, non il prezzo, e apre la prenotazione.
- Chi emette solo le fatture legge di una sala noleggiata il professionista, l'ora e se è fatturata, non la nota. Ogni altra prenotazione dice **Occupata**. Questa persona non sposta e non annulla nulla.
- Ciò che trattiene una fattura è detto sotto **Fattura ora**: nessun cliente scelto, nessun servizio nell'impostazione **Noleggio sale: servizio in fattura**, o il prezzo concordato in un'altra valuta. Lo corregga e tocchi di nuovo: una fattura non viene mai creata due volte.

**Vedi anche:** [Prenotare una sala](#prenotare-una-sala)

<!-- anchor: user.sessions.requests.decide -->
### Richieste di partecipazione

**Destinatari:** Amministratore · Proprietario

Accetti o rifiuti le richieste di partecipare a una lezione che attendono una decisione, e imposti come si partecipa a una sessione.

**Passaggi**

1. Apra **Elenco presenze**. Finché ci sono richieste in attesa, **Richieste di partecipazione** compare sopra il giorno: ciascuna nomina la persona, la lezione e il suo orario, il suo messaggio e quando scade. Le richieste di una sessione compaiono anche sopra le sue persone.
2. Tocchi **Accetta**: la persona è prenotata.
3. Oppure tocchi **Rifiuta**, scriva un **Motivo (facoltativo)** che la persona leggerà e tocchi **Rifiuta la richiesta**.
4. Per impostare come si partecipa a una sessione, apra le sue persone e scelga **Modo di partecipare a questa sessione**: **Come lo imposta il suo servizio**, **Prenotare un posto** o **Su richiesta**. La scelta è salvata subito.

**Da sapere**

- Decide chi prenota per chiunque. Il professionista della sessione decide anche le proprie sessioni quando **Corsi: chi decide una richiesta** è **Lo staff, e il professionista per le proprie sessioni**. Nessuno decide la propria richiesta.
- Accettare prenota il posto verificando di nuovo le regole della lezione e ciò che la paga. Una lezione piena rifiuta l’accettazione e la richiesta continua ad attendere, a meno che **Corsi: accettare una richiesta quando è pieno** metta la persona in lista d’attesa.
- Un motivo contiene al massimo 500 caratteri; uno più lungo è segnalato sotto il campo.
- Quando due persone accettano insieme l’ultimo posto, un’accettazione passa e all’altra è detto che la lezione è piena.
- Una richiesta senza risposta scade quando le richieste si chiudono prima dell’inizio. La persona è informata di ogni decisione.
- Il modo di partecipare di un servizio si imposta sul servizio (**Modo di partecipare**), quello dell’attività in **Corsi: modo di partecipare**. Solo chi gestisce i servizi imposta quello di una sessione.

**Vedi anche:** [Elenco presenze](help:user.sessions.roster)

<!-- anchor: user.sessions.book-for-client -->
### Prenotare per un cliente

**Destinatari:** Membro · Amministratore · Proprietario

Il personale prenota per qualsiasi cliente una lezione in arrivo, o un appuntamento con qualsiasi professionista; un professionista prenota appuntamenti per i clienti nei propri orari liberi.

**Passaggi**

1. Apra **Elenco presenze** e tocchi **Prenotare per un cliente** nella barra. I servizi sono sotto **Lezioni** e **Appuntamenti**.
2. Per una lezione, la tocchi, poi una delle sue date in arrivo: ognuna mostra quanti posti sono occupati. Scelga il cliente o tocchi **Nuovo cliente**, legga che cosa accade e che cosa paga, poi tocchi **Prenotare**.
3. Per un appuntamento, digiti almeno due lettere del nome del cliente e lo scelga, oppure tocchi **Nuovo cliente** e inserisca **Nome** e **Cognome**.
4. In **Cosa**, scelga il servizio; in **Con chi**, il professionista. Scelga un **Giorno**, poi uno degli **Orari liberi**, e tocchi **Prenota**.

**Da sapere**

- Prenotare una lezione per un cliente richiede **Gestire le prenotazioni degli altri** o **Gestire servizi e pacchetti**.
- Prima di prenotare, la scheda indica la tessera o l'abbonamento che paga, o l'importo che resta da saldare. Una lezione al completo mette il cliente in lista d'attesa, che non consuma nulla di una tessera.
- Una prenotazione non è una visita: il cliente conta come presente dalla registrazione della presenza.
- Le serve il diritto **Prenotare appuntamenti per i miei clienti** per prenotare con sé stesso come professionista, oppure **Gestire le prenotazioni degli altri** o **Gestire servizi e pacchetti** per prenotare con qualsiasi professionista. Nessuno ha il primo per impostazione predefinita; un proprietario lo assegna nella gestione dei ruoli.
- Con il diritto per i propri clienti, in **Con chi** è proposto solo Lei, e il server rifiuta qualsiasi altro professionista: «Lei può prenotare solo i propri appuntamenti.»
- La ricerca mostra solo nomi, con l'ultima volta che ha avuto il cliente in una sessione. Non mostra alcun saldo né alcuna scheda cliente.
- Una prenotazione che fa per un cliente, a cui il cliente non ha partecipato né l'ha confermata, non Le apre alcuna scheda cliente.
- Gli orari liberi, l'acconto e gli **Orari liberi successivi** seguono le stesse regole di un appuntamento che una persona prenota per sé.
- Un nuovo cliente è registrato solo con il nome: senza accesso, senza abbonamento, senza adesione. Se qualcuno con questo nome è forse già qui, il modulo lo dice: [Chi è già qui](help:user.members.already-here).
- Al banco, su una finestra grande, tocchi un appuntamento futuro e poi **Riassegna** per affidarlo a un altro professionista alla stessa ora: scelga il **Professionista** tra quelli che offrono il servizio, mantenga la sala o ne scelga un'altra libera dello stesso tipo in **Sala**, e tocchi **Riassegna**. Il cliente mantiene la stessa prenotazione. Può anche trascinare l'appuntamento sulla riga dell'altro professionista.
- Riassegnare richiede **Gestire le prenotazioni degli altri** o **Gestire servizi e pacchetti**. Il server rifiuta un professionista che non offre il servizio, che non lavora o non è libero a quell'ora (indica il suo prossimo orario libero), e una sala che non è libera; quando rifiuta, non cambia nulla.

<!-- anchor: user.sessions.customers -->
### Clienti

**Destinatari:** Membro · Amministratore · Proprietario

Le persone che vengono alle Sue sessioni, in una tabella: ciò che ciascuna possiede e fino a quando, la sua ultima visita, le sue cancellazioni tardive e le assenze.

Anche chi finora ha ricevuto solo una fattura viene trovato quando Lei prenota o vende e può prenotare per tutti: scriva il nome o il cognome. Per questo non serve un account, e la persona entra in questa tabella con la sua prima tessera o la sua prima prenotazione.

**Passaggi**

1. Apra **Clienti** dal menu, nel gruppo dello studio.
2. Scriva parte di un nome nel filtro per trovare qualcuno, oppure tocchi **Possiede qualcosa** per tenere chi possiede ora un carnet o un abbonamento.
3. Tocchi l'intestazione di una colonna per ordinare: **Fino al** mette in alto ciò che finisce per primo.
4. Per vendere prima di qualsiasi prenotazione, tocchi **Vendere una tessera**. Scriva il nome del cliente e lo scelga, scelga il prodotto (ognuno mostra il prezzo con IVA e ciò che offre) e tocchi **Vendere una tessera**. La fattura viene emessa, e la tessera vale appena è pagata. Un abbonamento con un prezzo si vende al mese: scelga se comincia oggi o il primo del mese successivo, e legga quali giorni copre il primo prezzo.
5. Per una persona nuova, tocchi **Nuovo cliente** (su un telefono, sotto ⋮) e prenoti la sua prima lezione o il suo primo appuntamento. Poi è nell'elenco, e può venderle una tessera.
6. Per la fattura, apra la persona e tocchi **Indirizzo e dati fiscali**: si apre il modulo della scheda che ha già. Chi ha un account tiene entrambi nel proprio profilo, e la pagina lo dice.

**Da sapere**

- Il personale con **Gestire le prenotazioni degli altri** o **Gestire servizi e pacchetti** vede tutti i clienti: una persona compare appena è prenotata a una sessione o possiede qualcosa. In **Possiede**, un carnet mostra le sessioni rimaste, uno sospeso il giorno in cui finisce la sospensione, e uno venduto e non ancora pagato lo dice.
- Un professionista con **Vedere gli elenchi dei partecipanti delle lezioni**, **Registrare le presenze alle lezioni** o **Prenotare appuntamenti per i miei clienti** vede solo i propri clienti, con la loro ultima visita con lui. Non vede nulla di ciò che un cliente possiede, né cancellazioni tardive né assenze.
- Nella pagina di un cliente, ogni abbonamento mensile mostra il mese in corso e il successivo; chi può emettere fatture lo chiude lì con **Terminare l'abbonamento**, e la domanda indica l'ultimo giorno.
- La colonna **Da pagare** e il filtro **Con importo aperto** compaiono solo per chi ha **Consultare le finanze dello spazio** o **Emettere fatture e riconciliare pagamenti**. Ogni valuta ha la sua riga; importi in due valute non vengono mai sommati.
- Un prodotto che manca si crea dalla vendita con **Nuovo carnet o abbonamento**, se può gestire i servizi. Una vendita emette una fattura: finché le fatture ai clienti sono disattivate, viene rifiutata e lo dice. Viene rifiutata anche finché i dati dell'attività per le fatture sono incompleti, e nomina ciò che manca. Se cade la connessione, tocchi di nuovo **Vendere una tessera**: si vende una volta sola.
- Chi gestisce la fatturazione trova nella vendita anche **Valida subito, pagata più tardi**. La usi quando prima fattura e poi viene pagato, per esempio da un datore di lavoro a fine mese: la tessera vale dal giorno della vendita, la sua fattura resta aperta e il motivo indicato resta registrato con la tessera. La lasci disattivata quando la persona paga ora o online: la tessera vale allora una volta pagata.
- La fattura di una tessera e quella di un mese di abbonamento scadono secondo le condizioni di pagamento del cliente, o altrimenti secondo quelle della sua attività. Pagata subito alla reception, è saldata, qualunque giorno riporti.
- Quando la fattura di una tessera viene annullata, o note di credito la restituiscono per intero, la tessera finisce: non paga più nulla, e le visite fatte con essa restano nello storico. I posti prenotati con essa per dopo restano prenotati, e decide lei che cosa farne. Una fattura accreditata in parte non cambia nulla.

<!-- anchor: user.sessions.fees -->
### Rendiconti dei compensi

**Destinatari:** Proprietario · Amministratore con il permesso

Un compenso è ciò che un professionista esterno guadagna per una sessione o per un'ora. Un rendiconto per fornitore e mese raccoglie le sessioni tenute, dice quanto Lei deve e fa sì che lo debba una volta sola.

**Passaggi**

1. Apra la persona da **Professionisti**. Sotto un incarico che indica un fornitore, tocchi **Fissa un compenso** e scelga **Per sessione** o **All’ora**, l'importo e il primo giorno, per ogni servizio o per uno solo. Conta il compenso in vigore il giorno della sessione. Con **Quota del valore** inserisce una percentuale al posto dell’importo: al 60 %, una sessione del valore di 149,00, IVA inclusa, dà un compenso di 89,40. L’insegnante vede sul proprio rendiconto il valore di ciascuna di queste sessioni.
2. Apra **Rendiconti dei compensi** dal menu, scelga il mese e il fornitore, e tocchi **Prepara il rendiconto**. Ogni sessione è una riga con giorno, servizio, minuti, presenze, tariffa e compenso; una sessione annullata compare a 0. **Aggiorna** rilegge le sessioni e i compensi.
3. Guardi **Sessioni da definire**: vi compare una sessione senza incarico, senza compenso o con le presenze ancora aperte, con il pulsante che porta a ciò che manca. Con una quota, vi attende anche una sessione che qualcuno deve ancora pagare o che non è ancora fatturata. La definisca, oppure la lasci al prossimo rendiconto.
4. Tocchi **Aggiungi una rettifica** per un importo a parte rispetto alle sessioni, come una trasferta. Con un segno meno viene detratto.
5. Quando il mese è finito, tocchi **Conferma il rendiconto**. La domanda dice che cosa sarà dovuto. Dopo, le righe non cambiano più, e ogni professionista legge le proprie.
6. Quando arriva la fattura del fornitore, la registri in **Acquisti**, poi tocchi **Collega la fattura del fornitore** sul rendiconto. Può collegarla prima o dopo la conferma.

**Da sapere**

- Se dopo la conferma un pagamento viene rimborsato o una fattura corretta, il rendiconto confermato resta com’è. Il successivo aperto indica la sessione sotto **Sessioni con valore cambiato**, con il valore e il compenso di allora e di ora. **Riporta la differenza** apre la rettifica già compilata; nulla viene corretto finché Lei non la salva.
- L'effetto della conferma si sceglie in **Compensi: alla conferma di un rendiconto**: viene creato subito un documento, oppure non se ne crea nessuno e si attende la fattura del fornitore. Il documento creato qui è una Sua registrazione, non la fattura del professionista; non indica imposte ed è dovuto solo quando una seconda persona lo ha approvato.
- **Un fornitore, un'altra scelta**: dove imposta il compenso, **Alla conferma di un rendiconto di questo fornitore** lo decide solo per questo fornitore: **Creare il documento da approvare** o **Attendere la fattura dell’insegnante**. Vale per tutti coloro che insegnano tramite lui. Per un fornitore con partita IVA l'attesa è proposta, perché la sua fattura indica l'IVA e un documento creato qui no.
- La fattura del fornitore prende il posto del documento creato qui, anche quando è già approvato, purché non sia stato pagato o accreditato nulla. Il documento approvato viene allora ritirato: **Acquisti** lo mostra sostituito dalla fattura, un **Ritiro di una fattura** con la data di oggi lo toglie dai libri, e nessun mese precedente cambia. La fattura deve ancora essere approvata prima di essere dovuta. In entrambi i casi i compensi sono dovuti una volta sola.
- Per ritirare un documento approvato serve l'autorizzazione **Approvare le spese**. Se ha registrato Lei stesso la fattura, la collega un'altra persona con questa autorizzazione, a meno che la Sua attività non Le permetta di decidere da solo.
- Un documento su cui è stato pagato o accreditato qualcosa resta. Una fattura dell'importo ancora dovuto che non indica imposte vi viene allegata; ogni altra è rifiutata. Se un pagamento è stato registrato per errore, lo storni sul documento e colleghi di nuovo la fattura. Altrimenti una nota di credito del fornitore riprende ciò che è di troppo e un'altra fattura aggiunge ciò che manca.
- **Gli importi differiscono**: se la fattura ha un altro importo, Lei vede entrambi e la differenza. Se la accetta, è dovuta la fattura; se torna indietro, non cambia nulla. Se una fattura collegata viene modificata in seguito, il rendiconto mostra la differenza: corregga il documento finché non è approvato, oppure riporti la differenza nel prossimo rendiconto come rettifica.
- Se il documento è stato respinto, non è dovuto nulla: tocchi **Crea di nuovo il documento**, oppure colleghi un'altra fattura.
- Un mese confermato resta com'è. Sul rendiconto successivo, tocchi **Correggi una sessione precedente**, scelga la sessione e indichi il compenso giusto: vi si aggiunge solo l'importo che manca, o pagato in più.
- Un dipendente non ha né compenso né rendiconto. Un compenso con cui è stata pagata una sessione confermata può terminare, ma non cambiare.
- DesKilo non paga il professionista, non emette la sua fattura e non trattiene imposte.

<!-- anchor: user.workspace.settings.privacy-records -->
### Registri della privacy

**Destinatari:** Proprietario · Amministratore con il permesso

Un’attività può tenere i propri registri della privacy: le sue **Politiche di conservazione**, per quanto tempo conserva ciò che ciascuna copre e su quale base, e i suoi **Archivi di dati**, dove conserva dati personali, per quale finalità e secondo quale politica. Un’informativa sulla privacy e un blocco di conservazione indicano allora una politica invece di descriverla a parole. Un’attività che non ne tiene scrive la propria conservazione a parole, come prima. La funzione **Registri della privacy** la attiva.

**Passaggi**

1. Apri **Dati anagrafici**, poi **Politiche di conservazione**, e tocca **Aggiungi una politica**. Indica un nome, il **Periodo in mesi** (vuoto quando la base fissa il termine, come la durata di un contratto) e la **Base giuridica o motivo**, poi salva.
2. Apri **Archivi di dati** e tocca **Aggiungi un archivio di dati**. Indica un nome e la **Finalità del trattamento**, scegli la sua **Politica di conservazione** e salva.
3. Tocca **Ritirare** su un registro non più in uso; **Registri ritirati** lo elenca, con **Ripristinare**.
4. Quando imposti un blocco di conservazione, scegli accanto al suo motivo la **Politica di conservazione** che segue.

**Buono a sapersi**

- Un’informativa sulla privacy che indica una politica mostra il suo periodo e la sua base dal registro. Una politica ritirata in seguito resta sulle informative, sugli archivi e sui blocchi che la indicano; uno nuovo indica solo una politica attiva.
- Due registri attivi dello stesso tipo non possono condividere un nome. Un registro non viene mai eliminato, solo ritirato.
- Un periodo è un numero intero di mesi da 1 a 1200.

<!-- anchor: user.workspace.settings.units -->
### Unità di misura

**Destinatari:** Proprietario · Amministratore con il permesso

I suoi articoli, preventivi e fatture sono misurati in unità, e alcune unità si convertono in altre: 1 km sono 1000 m. Ogni attività parte con quelle usuali (pezzo, g, kg, ml, cl, l, mm, cm, m, km, m², min, h); lei aggiunge le sue, per esempio una matassa di cavo da 50 m.

<p><img src="images/user-workspace-settings--units.it.jpg" width="280"></p>

**Passaggi**

1. In [Unità di misura](app:/settings/units), raggiunta da **Dati anagrafici**, tocchi **Nuova unità**.
2. Compili **Codice dell’unità** (non potrà più cambiare), **Il suo nome per l’unità**, **Misura** e **Un’unità equivale a** nell’unità di base di ciò che misura: 1000 per un km contato in m, 0,001 per un mm.
3. Se vuole, compili **Codice UN/ECE (per le fatture elettroniche)**, che le fatture elettroniche riportano (KMT per un km).
4. Tocchi **Salva**.

**Da sapere**

- Un’unità di base mantiene la sua grandezza e il suo fattore; può darle un nome suo.
- Un’unità in uso (un articolo contato con essa, un movimento di magazzino, un preventivo o una riga di fattura) mantiene per sempre grandezza e fattore: una correzione è una nuova unità. Un’unità che nessuno usa può essere archiviata (**Archivia**) e mostrata di nuovo (**Mostra di nuovo**).
- Una conversione è esatta: 2,5 km sono 2500 m. Due tipi di unità non si convertono mai, e un risultato che sei decimali non possono contenere viene rifiutato, mai arrotondato.
- Solo il proprietario e gli amministratori autorizzati a modificare le impostazioni dello spazio gestiscono le unità.
- Le unità sono sempre qui. La funzionalità **Unità di misura** in **Funzionalità** decide se i preventivi e le fatture offrono le unità proprie dell’attività e se i selettori di un articolo offrono ogni unità; finché è disattivata, offrono solo le unità consuete.

**Vedi anche:** [Carta dei documenti](help:user.workspace.settings.paper)

<!-- anchor: user.workspace.settings.devices -->
### Dispositivi

**Destinatari:** Proprietario · Amministratore con il permesso

Un terminale di cassa è il piccolo schermo al banco che incassa. Lo si collega all'attività da **Dispositivi**: l'app legge il codice QR del terminale, mostra di quale terminale si tratta e Le dà il codice che lo collega a una cassa. Il terminale attende poi la Sua approvazione.

**Passaggi**

1. Attivi **Terminali di cassa** in **Funzionalità** (richiede **Sessioni di cassa e chiusura della giornata** ed è disattivato finché non lo richiede).
2. Sul terminale, tenga premuto il pulsante **BOOT** per 3 secondi: mostra il codice QR e il codice, per esempio 3DNGP-UN9CG. Un terminale non ancora configurato li mostra da sé.
3. In [Dispositivi](app:/settings/devices), avvicini il codice QR alla fotocamera. Confronti il terminale e la sua **Impronta** con lo schermo del terminale.
4. Scelga la **Cassa** servita dal terminale e tocchi **Ottenere un codice di collegamento**. Il codice vale una sola volta, solo per questo terminale, per i minuti indicati dalle impostazioni (5 per impostazione predefinita).
5. Quando il terminale ha usato il codice, compare nell'elenco come **In attesa della Sua approvazione**. Tocchi **Approvare**, verifichi che lo schermo del terminale mostri l'impronta indicata dall'app e confermi: il terminale è **Collegato**.

**Da sapere**

- Solo il titolare dell'attività ottiene un codice, approva un terminale o lo rimuove. Chi può aprire le impostazioni vede l'elenco.
- **Rimuovere** termina il collegamento di un terminale con l'attività. Per usarlo di nuovo, lo colleghi con un nuovo codice.
- Digitare il codice accanto al QR (dove non c'è fotocamera) mostra di quale terminale si tratta; per collegarlo, scansioni il suo codice QR. Un terminale il cui codice QR non viene accettato per il collegamento ha bisogno prima del nuovo firmware.
- Un terminale senza Wi-Fi (per ora l'Elecrow CrowPanel Advance 10.1) raggiunge l'attività tramite il dispositivo a cui è collegato. Lo colleghi a un computer, telefono o tablet con DesKilo aperto e, su quel dispositivo, tocchi **Collega tramite questo dispositivo** in **Terminali su questo dispositivo**; poi lo colleghi con il suo codice QR come ogni terminale, finché quel computer resta acceso.
- **Verificato sul suo dispositivo**. Prima che un terminale senza Wi-Fi riceva un codice, il dispositivo a cui è collegato gli chiede, tramite il cavo, di dimostrare di essere il terminale di cui ha scansionato il codice QR, e verifica che il server della Sua attività risponda. Scansioni il suo codice QR su quel dispositivo: su qualsiasi altro, Dispositivi indica il dispositivo da usare e non dà alcun codice. Quando la verifica si ferma, Dispositivi dice perché: nessun terminale così è collegato tramite questo dispositivo, un'altra app usa una porta, il server non è raggiungibile, il terminale sul cavo è un altro o è configurato per un altro server, oppure nulla ha risposto in tempo. **Riprova** lo verifica di nuovo. Un codice dato e non ancora preso viene mostrato di nuovo quando scansiona di nuovo il terminale, mai un secondo; l'app attende che il terminale lo prenda, e **Attendere ancora** attende un'altra volta.
- **Attese** in **Terminali su questo dispositivo** imposta, in secondi, quanto questo dispositivo attende la risposta del terminale alla sua verifica, quella del server e la presa del codice da parte del terminale (10, 10 e 120 per impostazione predefinita, ciascuna da 3 a 900). Sono salvate solo su questo dispositivo.
- **Ritrovato da solo.** Un terminale collegato tramite questo dispositivo viene ricollegato da solo quando ritorna: dopo che il suo cavo è stato staccato e ricollegato, dopo la sospensione del computer, su un'altra porta o quando DesKilo si riavvia. Nel frattempo **Terminali su questo dispositivo** indica che lo si cerca, con i tentativi fatti; quando la ricerca finisce, indica che il terminale non è stato ritrovato, e **Dimentica** smette di cercarlo. Anche **Interrompi** su un terminale pone fine a questo. Un terminale che Lei ha appena installato da questo dispositivo viene collegato all'avvio, senza premere di nuovo **Collega tramite questo dispositivo**. Ogni porta indica che cosa è (la porta di installazione del terminale, il suo USB proprio o una porta di tipo sconosciuto) e perché non si può usare: un'altra app la occupa, il computer la rifiuta, oppure il driver del chip USB del terminale non è installato. Nella stessa finestra **Attese**, **Ritrovare un terminale** imposta il primo tentativo (dopo 2 secondi), la pausa più lunga tra due tentativi (60 secondi), quando smettere di cercare (dopo 60 minuti) e quanto una porta attende che un terminale si presenti (12 secondi). Sono conservati solo su questo dispositivo.
- Un terminale con schermo tattile impostato per seguire l'app (il suo uso **auto**) mostra anch'esso un codice QR che cambia, e si collega da solo come un terminale senza schermo tattile: tocchi **Collega**, niente da digitare.
- Un codice presentato troppe volte da un terminale sbagliato si esaurisce (5 volte per impostazione predefinita). Entrambi i numeri sono nelle impostazioni dell'attività: **Codice di collegamento di un dispositivo: minuti** e **Codice di collegamento di un dispositivo: tentativi**.
- Un terminale vende solo per un cassiere che lo ha autorizzato dal proprio accesso. **Un cassiere resta connesso a un terminale di cassa per** (30 minuti per impostazione predefinita) stabilisce quanto dura un'autorizzazione, mai più dell'accesso del cassiere; uscire la termina.
- **Vendere su un terminale di cassa.** In **Casse e cassetti**, **Terminali di cassa** elenca i terminali collegati per chi può vendere. Un terminale che **Chiede un cassiere** propone **Vendere su questo terminale a mio nome**: da quel momento vende a Suo nome fino all'ora indicata (**Lei vende su di esso fino alle** …). **Terminare** lo ferma; il terminale conserva il carrello e chiede di nuovo un cassiere. In **Dispositivi**, ogni terminale indica chi vende su di esso e fino a quando, e il proprietario può **Terminare**.
- Un terminale mostra al massimo 6 pagine del layout della sua cassa e 24 tasti per pagina. Quando il layout pubblicato è più grande, la scheda del terminale in **Dispositivi** lo dice, e il terminale tiene il layout che aveva.
- **Anteprima sul terminale** mostra cosa un terminale mostra del layout pubblicato della sua cassa, prima di collegare un terminale (una volta scelta la cassa) e sulla scheda di ogni terminale: ogni pagina nelle proporzioni del terminale, i tasti che esegue e quelli che mette in grigio con il motivo: un articolo non più in vendita, un tasto di categoria la cui pagina non mostra, o un tasto che non esegue ancora (solo alla cassa dell'app).
- **Cartellino prezzo**. Sulla scheda di un terminale connesso, **Uso** lo rende una **Cassa** o un **Cartellino prezzo**. Un cartellino mostra un articolo, scelto in **Articolo mostrato** tra gli articoli che l'attività vende: il suo nome e il suo prezzo, riletti ogni minuto. Non vende nulla e non chiede alcun cassiere. Un terminale che tiene un pagamento resta una cassa finché quel pagamento non è regolato. Un articolo non più venduto lascia il cartellino vuoto; quando il terminale non raggiunge il server, tiene l'ultimo prezzo e dice da quando.
- **Display del posto**. **Uso** può anche rendere un terminale connesso il **Display del posto** di un posto della vostra pianta, scelto in **Posto mostrato**: una sedia, una scrivania, una sala o un piano. Il terminale mostra il nome del posto, libero o occupato con l'orario della prenotazione, e la prossima prenotazione del giorno; conta anche una prenotazione della scrivania, della sala o del piano che contiene il posto. Non mostra mai chi ha prenotato. Mostra il codice del posto: chi lo scansiona con l'app Deskilo fa il check-in o prenota lì, a proprio nome. Quando il terminale non raggiunge il server, tiene ciò che mostrava e dice da quanto; non mostra mai libero un posto che non ha potuto leggere.
- **Chiosco**. **Uso** può rendere un terminale connesso il **Chiosco** di un piano, scelto in **Piano mostrato**: uno schermo a parete all'ingresso che mostra ogni posto di quel piano (le sale e le scrivanie prenotate per intero, poi i posti) libero o occupato con l'orario della prenotazione, e la prossima prenotazione del giorno. Non mostra mai chi ha prenotato. Un tocco su un posto apre il suo codice: chi lo scansiona con l'app Deskilo fa il check-in o prenota lì, a proprio nome; la scheda si chiude da sola dopo un minuto. Un piano con più posti di quanti il terminale ne mostri lo dice. Quando il terminale non raggiunge il server, mantiene ciò che mostrava e dice da quando; non mostra mai libero un posto che non ha potuto leggere. Un terminale impostato per seguire l'app (la scheda da 10,1 pollici) passa qui da **Cassa** a **Chiosco**, senza nuova installazione.
- **Una scheda senza schermo tattile** (la scheda piccola) si collega da sola. Impostata una volta per la sua rete, mostra da sola il suo codice QR: lo scansioni, scelga la cassa e tocchi **Collega**. In pochi secondi compare **In attesa della Sua approvazione**: la approvi, poi scelga in **Uso** se è un **Cartellino prezzo** o un **Display del posto**, e la scheda lo mostra. Il suo codice QR cambia ogni volta che viene mostrato e ogni pochi minuti mentre lo è: solo il codice QR mostrato ora la collega.
- Un terminale che tiene un pagamento che non ha potuto confermare lo indica sulla sua scheda: l'importo, lo scontrino e da quando. **Rimuovere** lo rimuove comunque, una volta confermato dopo aver letto quale scontrino controllare alla cassa; un codice che lo collegherebbe a un'altra cassa attende che quel pagamento sia risolto.
- La scheda di ogni terminale indica il suo firmware e **Ultimo contatto** con la data e l'ora in cui il server lo ha sentito l'ultima volta, oppure **Nessun contatto finora**. È un'ora, non un segno che il terminale sia acceso: la legga guardando l'orologio.
- Un codice non contiene mai 0, O, 1, I o L. Un carattere sbagliato, o due invertiti, viene rifiutato subito, a parole sotto il campo; maiuscole, spazi e trattini non contano.

<!-- anchor: user.workspace.settings.devices-install -->
### Installa su un terminale

**Destinatari:** Proprietario · Amministratore con il permesso

Un terminale nuovo, o uno da far ripartire da zero, si installa dal computer a cui è collegato: l'app scrive il firmware e le impostazioni del terminale tramite il cavo USB, senza altri programmi.

**Passaggi**

1. Colleghi il terminale a questo dispositivo con un cavo USB che trasmette dati. Compare sotto **Terminali su questo dispositivo** in [Dispositivi](app:/settings/devices).
2. Tocchi **Installa su un terminale** accanto alla sua porta.
3. Tocchi **Scegli i file del pacchetto** e scelga install.json e le immagini che nomina, come le impacchetta la compilazione del firmware per il suo terminale.
4. Verifichi il **Modello di terminale**, come stampato sul terminale. Scelga il suo **Uso** e la **Lingua del suo schermo**.
5. Inserisca fino a tre reti Wi-Fi e le loro password, nell'ordine in cui il terminale le prova.
6. Tocchi **Installa**. L'app mostra ogni passo: il terminale in modalità download, il pacchetto verificato, la scrittura, il riavvio.

**Da sapere**

- Il terminale raggiungerà l'installazione a cui questa app è collegata, con la sua chiave pubblica: non c'è altro da inserire.
- Un pacchetto costruito per un altro modello di terminale o un altro chip viene rifiutato prima di scrivere qualsiasi cosa. Così anche un'immagine che non è ciò che il pacchetto dichiara.
- Il terminale rilegge ogni immagine dopo averla scritta. Se una non si rilegge uguale, il terminale non viene riavviato: riprovi.
- Ciò che il terminale conteneva viene sostituito, comprese le sue reti Wi-Fi. Poi lo colleghi con il suo codice QR, come sopra.
- Su Windows, il chip USB del terminale ha prima bisogno del suo driver (la maggior parte dei terminali ha un CH340 o un CP2102). Un terminale collegato senza driver, una porta usata da un'altra app e una porta che il computer rifiuta vengono detti ciascuno a parole.
- Prima di scrivere qualsiasi cosa, l'app legge tutta la memoria del terminale in un backup su questo dispositivo. Il backup contiene l'accesso del terminale e le sue impostazioni Wi-Fi: è cifrato, solo questo dispositivo può leggerlo, e viene eliminato appena l'installazione è conclusa, quando il terminale viene dimenticato, o dopo i giorni impostati in **Attese** › **Fine di un'installazione**.
- L'app legge il chip del terminale, la sua revisione e il suo indirizzo, e li mostra. Più modelli di terminale condividono un chip: allora l'app chiede **Quale terminale è questo?** prima di scrivere qualsiasi cosa.
- Un'installazione interrotta (cavo staccato, computer in stop) propone **Riprendi** sulla stessa porta: riparte dall'ultimo passo riletto. **Ricomincia** la abbandona ed elimina il suo backup.
- Un terminale sul suo collegamento USB (il CrowPanel P4) è pronto quando si presenta dopo il riavvio, dice a che punto è e mostra la sua prima schermata nel suo uso. Ognuno di questi passi ha la sua attesa in **Attese** › **Fine di un'installazione**, e il passo atteso viene nominato. Un terminale in Wi-Fi è pronto al riavvio.
- **Aggiorna** scrive un pacchetto più recente dello stesso terminale e mantiene le sue impostazioni, la sua identità e le sue vendite non chiuse. **Ripara** riscrive la stessa versione e li mantiene anch'esso. Nessuno dei due chiede le reti.
- **Configura**, accanto a un terminale che si è presentato, sceglie il suo uso, il suo posto o ciò che mostra, come sulla sua scheda, senza scriverlo; poi l'app attende che il terminale mostri il suo nuovo uso.

<!-- anchor: user.workspace.settings.devices-update -->
### Aggiorna un terminale

**Destinatari:** Proprietario · Amministratore con il permesso

Il firmware di un terminale si aggiorna tramite il collegamento che usa. Un terminale in Wi-Fi prende da solo un firmware più recente. Un terminale sul suo collegamento USB (il CrowPanel P4) non lo cerca: si aggiorna dall'app, tramite il suo cavo. In entrambi i casi il terminale conserva le sue impostazioni, la sua identità e le sue vendite non saldate, e un nuovo firmware che non si avvia bene viene annullato dal terminale stesso.

**Passaggi** (un terminale sul suo collegamento USB)

1. Colleghi il terminale a questo dispositivo con un cavo USB che trasmette dati. Compare sotto **Terminali su questo dispositivo** in [Dispositivi](app:/settings/devices) e indica il firmware che esegue.
2. Tocchi **Aggiorna** accanto alla sua porta.
3. Tocchi **Scegli i file del pacchetto** e scelga install.json e le immagini che nomina, di una versione più recente per lo stesso modello di terminale.
4. Tocchi **Aggiorna**. L'app mostra ogni passaggio, come per un'installazione, e il terminale è pronto non appena si annuncia dopo il riavvio e mostra la sua prima schermata.

**Da sapere**

- **Aggiorna** scrive solo una versione più recente di quella che il terminale esegue. Un pacchetto che non è più recente, o un terminale la cui versione non è ancora nota, viene rifiutato prima di scrivere qualsiasi cosa: colleghi prima il terminale, oppure lo installi.
- **Tramite Wi-Fi**, un terminale cerca un aggiornamento un minuto dopo l'avvio, poi ogni sei ore. Accetta solo un aggiornamento firmato con una chiave di cui il suo firmware si fida, costruito per il proprio modello di terminale e il proprio chip, più recente della versione che esegue e non inferiore alla versione più bassa consentita. Un firmware che non si fida di alcuna chiave non accetta mai un aggiornamento tramite Wi-Fi.
- Il terminale scrive il nuovo firmware accanto a quello che esegue mentre continua a vendere, e lo verifica per intero prima di usarlo. Un download che si interrompe viene ritentato fino a tre volte; uno fallito non cambia nulla, e il terminale continua con il suo firmware.
- Il terminale si riavvia con il nuovo firmware solo quando non c'è nulla in corso: nessun pagamento inviato e senza risposta, nessun pagamento conservato e non saldato, nessun carrello né schermata in uso. Fino ad allora attende. Nulla viene cancellato per fare posto all'aggiornamento.
- **Ritorno indietro.** Dopo il riavvio il nuovo firmware è in prova. Le sue registrazioni devono aprirsi, e il suo schermo e il suo touch o i suoi tasti devono funzionare subito; il server deve rispondere entro sei tentativi, a 30 secondi l'uno dall'altro. Fino ad allora non si accetta alcun pagamento e nessuna registrazione cambia. Se una verifica non riesce, o il terminale si riavvia prima che il firmware sia accettato, il terminale torna da solo al firmware da cui proveniva. Un aggiornamento tramite Wi-Fi non porta mai una versione più vecchia.
- **Ripara** riscrive, tramite il suo cavo, la versione che il terminale esegue, dopo che non è riuscito ad avviarsi o a superare le sue verifiche: la via del ritorno per un terminale che non si avvia più. Anche un terminale la cui versione non è nota si può riparare. Un pacchetto di un'altra versione viene rifiutato.
- **Aggiorna** e **Ripara** conservano le impostazioni, l'identità e le vendite non saldate del terminale, e non chiedono le reti Wi-Fi. Un pacchetto che le sovrascriverebbe viene rifiutato prima di scrivere qualsiasi cosa. Prima di scrivere, l'app conserva un backup della memoria del terminale su questo dispositivo, come per un'installazione, e un aggiornamento interrotto offre **Riprendi** o **Ricomincia** sulla stessa porta.

<!-- anchor: user.workspace.settings.organisation -->
### Organizzazione

**Destinatari:** Proprietario

La Sua attività ha sedi all'estero, in un altro paese o in un'altra valuta. Ognuna di esse è una casa: un'attività a sé con le regole del suo paese, la sua valuta e la sua contabilità. Insieme formano un'organizzazione con una sede.

**Passaggi**

1. In [Spazio di lavoro](app:/workspace-settings?section=business), sotto **Attività**, apra **Organizzazione**.
2. Se l'attività non fa ancora parte di alcuna organizzazione, tocchi **Rendere questa attività la sede di un’organizzazione** e le dia un nome.
3. Tocchi **Aggiungere una delle mie attività** per rendere un'altra attività di cui è titolare una casa dell'organizzazione.
4. Tocchi **Togliere dall’organizzazione** accanto a una casa per renderla di nuovo un'attività indipendente.
5. Tocchi **Renderla sede** accanto a una casa di cui è titolare per renderla la sede. Il titolare di un'altra casa vede **Lasciare l’organizzazione** accanto a essa.
6. Tocchi **Aggiungere una casa all’estero** per creare un'attività a sé in un altro paese o in un'altra valuta: scelga prima il paese; valuta, fuso orario e lingua dei documenti vengono proposti da esso. Il modulo dice cosa viaggia, cosa arriva inattivo da prezzare e cosa non viaggia. Tocchi **Creare la casa**: vi arriva, e la sua pagina iniziale mostra una volta come è nata.
7. Nella nuova casa, la pagina iniziale mostra il suo primo compito: prima le aliquote fiscali del suo paese, poi **Stabilire i prezzi** per i servizi e i pacchetti arrivati inattivi. Dia a ciascuno un prezzo (0 lo rende gratuito) e un'aliquota, e lo attivi; le fasce di quota, l'impaginazione e i collegamenti dei documenti, le istruzioni di pagamento e il conto bancario sono propri della casa. Tocchi **Fatto** quando non resta nulla.
8. In una casa di cui è proprietario, attivi **I membri delle altre case sono i benvenuti qui** per accogliere subito un membro di un'altra casa dell'organizzazione che lo chiede, con le condizioni di questa casa per un nuovo membro. Disattivato, la richiesta attende la sua decisione, che indica la casa da cui proviene la persona.

**Da sapere**

- Ogni casa mostra il suo paese, la sua valuta e il Suo ruolo. Chi altro ne è titolare si legge dentro la casa stessa.
- Un membro di una casa vede le altre case dell'organizzazione in [I miei posti](app:/me/spaces), sotto **Altre case di** l'organizzazione, e tocca **Chiedi di entrare**. Una domanda dice prima cosa significa: il suo profilo diventa visibile a quella casa, che è un'attività a sé con condizioni, prezzi e valuta propri.
- Nella pagina I miei posti, le case sono raggruppate sotto il nome dell'organizzazione: prima la sede, poi per paese.
- Dentro una casa, tocchi il nome dell'attività in alto per passare a un'altra casa dell'organizzazione.
- Gli importi in valute diverse sono mostrati uno accanto all'altro e mai sommati.
- **Panoramica** mette i dati delle case uno accanto all’altro. Quando c’è più di una casa, sotto **Totali per valuta** si legge: **Comprende ciò che queste aziende si sono fatturate tra loro.** Se una casa fattura qualcosa a un’altra, quell’importo è nel totale e non viene tolto.
- La sede esce per ultima: tolga prima le altre case.
- Solo un titolare dell'attività e della sede può modificare l'organizzazione.

**Vedi anche:** [Paese](help:user.workspace.settings.country)

<!-- anchor: user.businesses.summary -->
### Le mie attività

**Destinatari:** Proprietario · Amministratore

Gestisce due o più attività e vuole vedere a colpo d'occhio a che punto è ciascuna oggi. L'app si apre su **Le mie attività**.

**Passaggi**

1. Apra l'app: chi gestisce due o più attività arriva su **Le mie attività**, una scheda per attività.
2. Ogni scheda mostra le prenotazioni del giorno (e le sessioni), le decisioni che la attendono e le fatture da incassare, con quelle scadute e il loro importo nella valuta dell'attività.
3. Tocchi una scheda per aprire quell'attività; tocchi le decisioni per aprirle, o la riga scaduta per aprirne le fatture.

**Da sapere**

- Gli importi in valute diverse non vengono mai sommati. Le attività con la stessa valuta hanno un totale proprio, che dice quando una di esse non ha dato cifre.
- Un'attività di cui non può leggere le cifre lo dice, e una che non ha risposto conserva il suo **Riprova**. Le altre schede sono mostrate comunque.
- Oggi è il giorno di ciascuna attività, nel suo fuso orario.
- Attivi **Aprire sull'ultima attività usata** per aprire nell'ultima attività usata, come prima. Questa scelta resta su questo dispositivo.
- Chi ha una sola attività continua ad aprirsi in essa. Il proprietario può disattivare la pagina con la funzione **Riepilogo delle mie attività**.

**Vedi anche:** [Organizzazione](help:user.workspace.settings.organisation)

<!-- anchor: user.workspace.settings.address -->
### Indirizzo dell'intestazione

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole il suo indirizzo postale sulla carta che lo spazio invia.

<p><img src="images/user-workspace-settings--address.it.jpg" width="280"></p>

**Passaggi**

1. In [Spazio di lavoro](app:/workspace-settings?section=general), sotto **Informazioni generali**, tocchi **Indirizzo dello spazio**: si apre [Identità legale e fatturazione elettronica](app:/legal-identity).
2. Compili la via, il codice postale e la località, poi tocchi **Salva**.

**Da sapere**

- L'indirizzo si inserisce una volta sola: lettere, fatture e fatture elettroniche lo prendono da lì.
- Solo un proprietario può modificarlo. Le altre persone che aprono questa pagina lo leggono.

**Vedi anche:** [Paese](help:user.workspace.settings.country)

<!-- anchor: user.workspace.settings.whatsapp-group -->
### Gruppo WhatsApp

**Destinatari:** Proprietario · Amministratore con il permesso

Ha uno o più gruppi WhatsApp, e ogni persona deve trovare quelli destinati a lei.

<p><img src="images/user-workspace-settings-community--whatsapp-group.it.jpg" width="280"></p>

**Passaggi**

1. In [Spazio di lavoro](app:/workspace-settings?section=community), apra **Comunità e inviti**.
2. Tocchi **Aggiungi un gruppo** e inserisca il nome, a cosa serve il gruppo e il **Link di invito**. Per averlo, apra il gruppo in WhatsApp, tocchi il nome e scelga «Invita tramite link».
3. In **Per chi** scelga tutti, determinati ruoli o le persone di un'attività, di una lezione, di un corso o di una sede.
4. Tocchi **Salva**. La riga di un gruppo riapre il suo modulo; il suo menu lo sposta, mostra il **Codice QR da appendere** e lo elimina.

**Da sapere**

- Ogni gruppo sta sopra l'elenco dei membri, e solo per le persone a cui è destinato. Nessun altro ne conosce il nome o il link.
- Il codice QR porta a una pagina di DesKilo, che controlla ogni volta se il gruppo è destinato alla persona. Una stampa resta valida quando sostituisce il link.
- La scheda di una lezione alla prenotazione e la sua voce nell'**Orario** mostrano il gruppo destinato alla persona. Chi può cambiare la lezione vi trova **Inviare a WhatsApp**: un testo con la lezione, il giorno, l'ora e la sala, **Come previsto**, **Modificato** o **Annullato**. Non nomina nessun partecipante. Lo copi, apra WhatsApp e lo incolli.
- Quando qualcuno che ha detto **Ci sono già** se ne va, perde il ruolo o da 14 giorni non ha più un posto nella lezione, **Cosa la aspetta** le dice di toglierlo dal gruppo in WhatsApp. DesKilo non sa chi è nel gruppo e non toglie nessuno. Poi tocchi **Fatto**.
- Se reimposta il link in WhatsApp, quello vecchio non funziona più: inserisca qui quello nuovo. Lo faccia anche quando un gruppo per tutti diventa solo per alcuni.
- La riga di un gruppo dice quante persone segnalano che il suo link non funziona.
- Le **Versioni precedenti dell'app** conoscono un solo gruppo. Mostrano il link del gruppo scelto lì anche a chi ha l'iscrizione ancora in attesa o sospesa. Con **Nessuno** non mostrano alcun link.

**Vedi anche:** [Messaggio d'invito](help:user.workspace.settings.invitation-message)

<!-- anchor: user.workspace.settings.invitation-message -->
### Messaggio d'invito

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che gli inviti suonino come Lei, in ogni lingua che usa.

<p><img src="images/user-workspace-settings-community--invitation-message.it.jpg" width="280"></p>

**Passaggi**

1. In [Spazio di lavoro](app:/workspace-settings?section=community), apra **Comunità e inviti**.
2. Sotto **Lingua del messaggio**, scelga di quale lingua sta modificando il testo.
3. Scriva il testo. Tocchi un tag come {firstName} o {inviteLink} per inserirlo dove si trova il cursore.
4. Tocchi **Salva**.

**Da sapere**

- Lasci vuoto il campo per usare il messaggio integrato in quella lingua.
- La riga **Lingua del messaggio** indica solo quale bozza è sullo schermo. Non viene salvata e si apre ogni volta sulla lingua dello spazio.
- I tag vengono compilati quando invia un invito. Il codice e il link provengono dall'app, quindi non li incolli Lei.

**Vedi anche:** [Invitare qualcuno con un messaggio](help:user.workspace.code.invite)

<!-- anchor: user.workspace.settings.new-members -->
### Far partire i nuovi membri allo stesso modo

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che chiunque si unisca inizi con lo stesso abbonamento e con la stessa regola per quando i suoi giorni finiscono.

<p><img src="images/user-workspace-settings-members--defaults.it.jpg" width="280"></p>

**Passaggi**

1. In [Spazio di lavoro](app:/workspace-settings?section=membership), apra **Nuovi membri**.
2. Imposti la percentuale di **Abbonamento** con i pulsanti meno e più.
3. Scelga **Bloccato una volta esaurito**, **Paga a consumo** o **Deve acquistare un pacchetto**.
4. Tocchi **Salva**.

**Da sapere**

- Finché non sceglie, chi si unisce da sé parte al 100% con le prenotazioni bloccate una volta esaurito il diritto. In uno spazio senza posti da prenotare parte senza piano.
- Porti la percentuale a 0 e si legge **Nessun piano**: i nuovi membri non pagano allora alcun costo mensile.
- Una persona che aggiunge Lei parte senza piano, a meno che non ne scelga uno nel modulo.
- L'abbonamento di un singolo membro si imposta in seguito, nella pagina del membro.

**Vedi anche:** [L'abbonamento di un membro](help:user.members.subscription)

<!-- anchor: user.workspace.settings.calendar -->
### Impostare i calendari

**Destinatari:** Proprietario · Amministratore con il permesso

Uno studio pianifica a passi di cinque minuti, un ufficio prenota mezze giornate. Dica una volta come appaiono i calendari della Sua attività e quando chiedono. Vale per il Calendario, l'orario, gli appuntamenti e le lezioni da prenotare.

**Passaggi**

1. Apra [Spazio di lavoro](app:/workspace-settings), tocchi **Attività** → **Valori delle impostazioni** e vada a **Prenotazioni**.
2. Scelga le **Ore mostrate** e i **Giorni di una settimana**, e con che cosa si apre il Calendario: **Prima vista al computer** e **Prima vista sul telefono**.
3. Imposti **Passo di spostamento** e **Durata di una nuova voce** sui minuti con cui lavora la Sua attività.
4. In **Cosa rappresenta un colore** scelga se un colore indica la lezione, la persona o la sala.

**Da sapere**

- **Chiedere prima di spostare** parte da **Quando riguarda altri**: la Sua prenotazione si sposta subito, quella di un'altra persona dopo una domanda. **Annulla** riporta indietro uno spostamento.
- Con **Modificare le voci sul calendario stesso** disattivato, una voce si apre per essere modificata e nulla si sposta a mano.
- **Spazio per ogni ora** può mostrare più ore in una volta. Al computer, Ctrl e la rotella del mouse ingrandiscono o riducono le ore solo per Lei.

**Vedi anche:** [Giorno, settimana, mese ed elenco nel Calendario](help:user.reserve.calendar-views) · [Orario](help:user.sessions.timetable)

<!-- anchor: user.workspace.settings.wording -->
### Terminologia

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che l'app usi le sue parole: un altro nome per un posto, per uno stato sulla piantina, per una scheda.

<p><img src="images/user-workspace-settings-wording.it.jpg" width="280"></p>

**Passaggi**

1. In [Spazio di lavoro](app:/workspace-settings?section=appearance), apra **Aspetto e diciture** e tocchi **Terminologia**.
2. Trovi una parola con **Cerca una parola**, oppure tocchi **Solo modificati** per vedere ciò che ha rinominato.
3. Tocchi la matita accanto e digiti la sua parola, per ogni lingua.

**Da sapere**

- La parola del prodotto resta mostrata sotto la sua, così vede ciò che sostituisce.
- **Azzera** rimuove la sua parola invece di copiare quella del prodotto. Il termine segue allora il prodotto quando la sua terminologia cambia.
- I termini sono raggruppati in base a dove compaiono: **Legenda**, **Lo spazio**, **Navigazione**, **Prenotazione**, e **Sessioni** quando la sua attività offre sessioni.
- **Sessioni** raccoglie ciò che offre e chi lo tiene. Il suo tipo di attività porta le proprie parole: chi tiene le lezioni in uno studio è un insegnante; uno studio professionale dà appuntamenti con terapeuti; un salone dà appuntamenti con stilisti. Una parola che lei digita sostituisce quella del suo tipo di attività. Sotto ogni parola, **Parola del suo tipo di attività** indica quella del suo tipo di attività e **Parola del prodotto** quella del prodotto.

**Vedi anche:** [Colori](help:user.workspace.settings.colours)

<!-- anchor: user.workspace.settings.colours -->
### Colori

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che l'app porti il suo colore. Ne scelga uno e l'app ne ricava i temi chiaro e scuro.

<p><img src="images/user-workspace-settings-colours--colours.it.jpg" width="280"></p>

**Passaggi**

1. In [Spazio di lavoro](app:/workspace-settings?section=appearance), apra **Aspetto e diciture** e tocchi **Colori**. La riga è presente finché **Colori dello spazio** è attivo nelle funzionalità.
2. Tocchi uno dei colori, oppure digiti un codice come #0F766E in **Colore**.
3. Controlli **Come appare**, in **Chiaro** e in **Scuro**.
4. Tocchi **Salva**. **Colori del prodotto** rimuove i suoi.

**Da sapere**

- L'app mantiene il proprio contrasto. Se un colore risultasse illeggibile da qualche parte, viene rifiutato e la schermata indica la coppia interessata.
- Sotto **Colori delle sale** può aggiungere fino a otto colori suoi per le sale sulla piantina.
- Il marchio DesKilo, i colori degli stati dei posti e la striscia che dice se uno spazio è reale o di prova non vengono mai ridisegnati.

**Vedi anche:** [Motivo](help:user.workspace.settings.pattern) · [Icona dell’azienda](help:user.workspace.settings.branding)

<!-- anchor: user.workspace.settings.pattern -->
### Motivo

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che il suo spazio si distingua facilmente dagli altri a cui una persona appartiene.

<p><img src="images/user-workspace-settings-colours--pattern.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Colori](app:/settings/colours).
2. Sotto **Motivo**, tocchi **Tinta unita**, **Righe**, **Pois**, **Griglia** oppure **Onde**.

**Da sapere**

- Il motivo disegna il suo colore sul chip di questo spazio e mentre lo spazio si apre. In Io, invece, ogni attività ha uno tra pochi colori fissi, così una persona distingue le date dell'una da quelle dell'altra.
- Si salva non appena lo tocca.

**Vedi anche:** [Colori](help:user.workspace.settings.colours)

<!-- anchor: user.workspace.settings.branding -->
### Icona dell’azienda

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che si veda a colpo d’occhio di quale azienda si tratta. Ogni azienda ha una sola icona: la sua immagine, oppure una o due lettere su un colore, oppure, finché non si sceglie nulla, le prime lettere del suo nome.

<p><img src="images/user-workspace-settings-branding.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Spazio di lavoro](app:/workspace-settings?section=business), sezione **Attività**, e tocchi **Icona dell’azienda**. Il passo **Nome, paese e fuso orario** della [guida di configurazione](help:user.start.questionnaire) ha la stessa riga, e [Colori](app:/settings/colours) offre la stessa scelta più in basso.
2. Per un’immagine, vada a **Immagine**, tocchi **Scegli un’immagine** e prenda un logo o una foto.
3. Si apre **Scegliere il quadrato**. Trascini l’immagine o la sposti con le frecce, e cambi la **Dimensione dell’immagine**, finché il quadrato contiene ciò che conta. Per un logo largo, attivi **Mostrare l’immagine intera, con spazio intorno**. Sotto vede l’icona in tre dimensioni, in **Chiaro** e in **Scuro**. Tocchi **Usare questa immagine**.
4. Per le lettere, ne digiti una o due sotto **Lettere**, tocchi un colore e poi **Salva**.
5. **Rimuovi** toglie l’immagine o le lettere. **Fatto** chiude il modulo.

<p><img src="images/user-workspace-settings-branding-square.it.jpg" width="280"></p>

**Da sapere**

- L’immagine viene prima delle lettere, e le lettere vengono prima delle prime lettere del nome. Può scegliere entrambe: tolta l’immagine, tornano le sue lettere.
- L’icona accompagna il nome in [I miei posti](app:/me/spaces), dove passa da un’azienda all’altra, nei messaggi, e accanto a prenotazioni, date e lezioni. Il menu mostra l’immagine anche sotto il nome dell’azienda. Non sostituisce mai il logo DesKilo.
- Un’azienda è sempre un quadrato con gli angoli arrotondati, una persona è un cerchio. L’icona aiuta a distinguere le aziende; non prova nulla su chi sia un’azienda.
- Due aziende non hanno mai le stesse lettere sullo stesso colore: l’app ne chiede allora altre. Chi non fa parte dell’azienda vede solo le prime lettere del suo nome. I dettagli propri di una foto, come il luogo in cui è stata scattata, non vengono conservati.

**Vedi anche:** [Colori](help:user.workspace.settings.colours) · [I miei posti](help:user.me.home)

<!-- anchor: user.workspace.settings.desk-transparency -->
### Trasparenza dei tavoli

**Destinatari:** Proprietario · Amministratore con il permesso

Ha disegnato la piantina sopra una fotografia e vuole che la stanza si veda attraverso i mobili.

<p><img src="images/user-workspace-settings-appearance--desk-transparency.it.jpg" width="280"></p>

**Passaggi**

1. In [Spazio di lavoro](app:/workspace-settings?section=appearance), apra **Aspetto e diciture**.
2. Trascini il cursore **Trasparenza dei tavoli**. Il valore è mostrato come *Opacità*.
3. Tocchi **Salva**.

**Da sapere**

- Abbassi l'opacità perché la foto di sfondo di un piano si veda attraverso i tavoli.
- La porti al 100% quando i posti contano più della stanza.

**Vedi anche:** [Disegnare stanze, scrivanie e posti](help:user.space.editor.rooms)

<!-- anchor: user.workspace.settings.clock -->
### Impostare la data e l’ora di un’azienda di prova

**Destinatari:** Proprietario

Lei sceglie il giorno in cui si trova un’azienda di prova, per vedere una fine mese o un sollecito senza aspettare. Un’azienda reale ha sempre l’ora reale.

1. Attivi **Data e ora di un’azienda di prova** nelle funzioni.
2. Apra **Data e ora di questa azienda di prova** nelle impostazioni dell’azienda.
3. Scelga una data e un’ora, oppure prema **Giorno dopo** o **Inizio del mese dopo**.
4. Legga che cosa succederà e prema **Imposta questa data**. I giorni intermedi vengono percorsi uno dopo l’altro, ciascuno con i suoi lavori.
5. Se un giorno si ferma, corregga la causa e prema **Riprova il giorno**.
6. Prema **Torna all’ora reale** quando ha finito. Fatture e prenotazioni mantengono la loro data.

Tutti nell’azienda vedono la data in cima a ogni pagina. Un’azienda che ha avuto una data scelta resta di prova. Da lì il titolare torna anche all’ora reale. Fatture, ordini, pagamenti online e prenotazioni dicono quando sono stati creati in realtà, e l’elenco delle modifiche dice chi ha cambiato la data.

**Vedi anche:** [Disegnare stanze, scrivanie e posti](help:user.space.editor.rooms)

<!-- anchor: user.workspace.settings.move -->
### Trasferire un’attività su un altro server

**Destinatari:** Proprietario

Dalle impostazioni della sua attività lei la lascia trasferire su un altro server DesKilo. I gestori dei due server fanno il resto.

1. Attivi **Aziende su altri server** nelle funzioni.
2. Apra **Spazio di lavoro**, **Attività**, **Trasferire su un altro server**.
3. Prema **Inserisci la riga del nuovo server**, incolli la riga intera e prema **Verifica il server**. L’app chiede al server di quell’indirizzo chi è.
4. Legga il nome, l’indirizzo e il Paese. Prema **Do il mio accordo** e confermi con il suo secondo fattore.

**Da sapere**

- Un’attività con membri non viene ancora trasferita.
- La pagina indica che cosa ricollega sul nuovo server: conto di pagamento, fatture elettroniche, casse, pannelli e altro. Una riga passa da sola a **Di nuovo collegato**.
- Prima della partenza indica quante fatture, solleciti e registrazioni ricorrenti crea la prima esecuzione.
- Se un fornitore segnala ancora un pagamento al vecchio server, compare lì in **Arrivato in ritardo**. Il nuovo server lo registra da solo. Rimborsi e storni li confronta a mano.
- **Partner su altri server** indica, per ogni azienda collegata, se il vecchio server le ha detto dove si trova Lei ora. **Non raggiunto** significa: la informi Lei.
- Le chiavi non si spostano. Sul nuovo server scelga **Creare l’invito** accanto a ogni partner e lo invii tramite un contatto che conosce. Quando entrambi hanno accettato, gli ordini aperti proseguono da soli.
- Quando dà il suo accordo non si sposta nulla. Finché il vecchio server non lascia andare l’attività, può accettare un altro posto, e l’attività può restare dov’è.
- Dopo l’ultimo passo nessuno può più scrivere sul vecchio server.
- Il codice apre la copia una sola volta. L’app lo mostra solo in questa pagina e non lo conserva sul suo dispositivo.

Sul nuovo server la stessa pagina mostra al titolare **Chi è arrivato**: chi ha confermato con il suo codice, chi ha preso il suo posto senza codice e chi non è ancora arrivato.

**Vedi anche:** [Chi fa che cosa](Guida-di-avvio#trasferire-unattività-su-un-altro-server)

<!-- anchor: user.workspace.moved -->
### Quando la sua attività si è trasferita

**Destinatari:** Tutti

Un’attività può trasferirsi su un altro server DesKilo. Se poi la apre qui, una pagina le dice prima dove si trova ora e da quando. Qui non si può più modificare nulla; ciò che vede è lo stato di quel giorno.

1. Prema **Mostra il mio codice**. La pagina mostra un codice che è solo suo. Lo copi o lo annoti.
2. Prema **Vai lì** e acceda al nuovo server, oppure prema **Copia l’indirizzo** e lo scriva a mano.
3. Sul nuovo server apra **Ero già membro** e scriva il codice.
4. Prema **Ottieni i miei dati** per scaricare ciò che è conservato qui su di lei.
5. Prema **Vedi l’attività com’era** per consultarla. Può leggere, non modificare.

Il titolare vi trova anche l’accesso alla pagina del trasferimento.

Quando il proprietario accetta che i vecchi dati vengano cancellati, la pagina indica il giorno. Vada sul nuovo server prima di quel giorno: dopo, il suo codice non vale più.

<!-- anchor: user.workspace.old-records -->
### Vecchi dati su questo server

**Destinatari:** Proprietario

La sua attività si è trasferita e i suoi vecchi dati sono ancora sul vecchio server. Lei decide se vengono cancellati. Senza il suo sì restano.

1. Sul vecchio server apra **Cosa la aspetta** e prema la riga dei vecchi dati. Compare alcuni giorni prima che il server glielo chieda.
2. Se la pagina offre un file, prema **Salvare il file** o **Non mi serve**. Contiene ciò che sa solo il vecchio server: chi ha letto quale registrazione e i pagamenti arrivati tardi.
3. Legga che cosa se ne va e che cosa resta. La pagina nomina il server accanto alla sua attività. Prema **Sì, cancellarli** o **No, conservarli**.
4. Per un sì scriva il nome dell’attività e confermi con il suo secondo fattore.

**Da sapere**

- L’operatore del server stabilisce dopo quanti giorni riceve la domanda. All’inizio sono 30.
- I vecchi dati vengono cancellati sette giorni dopo il suo sì, durante la notte. Fino ad allora **Ritirare il mio sì** li conserva.
- Dopo un no restano, e la domanda torna più avanti.
- Ciò che è cancellato non si può recuperare. Il vecchio server conserva il nome dell’attività, dove si trova ora e il giorno del trasferimento. I partner lì conservano gli ordini che condividono con lei.
- Appena comincia la cancellazione, i codici del vecchio server non valgono più. Prima di dire sì guardi sul nuovo server chi non è ancora arrivato.

**Vedi anche:** [Quando la sua attività si è trasferita](#quando-la-sua-attività-si-è-trasferita)

<!-- anchor: user.workspace.member-before -->
### Ero già membro

**Destinatari:** Tutti

La sua attività è arrivata su questo server da un altro. Con il codice del vecchio server riprende il suo posto, con le sue prenotazioni e i suoi documenti.

1. Nella pagina in cui inserisce un invito, prema **Ero già membro**.
2. Scriva il codice. Spazi, trattini, maiuscole e minuscole non contano.
3. Prema **Conferma**, poi **Apri**.

Se prima del trasferimento doveva ancora essere ammesso, continua ad attendere qui. Dopo dieci codici sbagliati in un’ora deve aspettare un’ora. Un’iscrizione in pausa non ha codice: chieda al titolare.

**Se è l’attività stessa ad averle dato un codice,** lo scriva nello stesso punto. Vale sette giorni. Con esso è di nuovo membro, ma le sue stelle, i suoi preferiti e altre cose personali attendono: scriva qui anche il suo codice del vecchio server, e arrivano anche loro.

Se una pagina dice che l’attività ha terminato questa iscrizione e pensa che sia un errore, chieda all’attività.

<!-- anchor: user.workspace.settings.public-page -->
### Pagina pubblica dello spazio

**Destinatari:** Proprietario

Vuole che chi è fuori dal suo spazio lo trovi e veda che cosa offre.

Seleziona **Dotazioni** e **Accessibilità** solo per informazioni che puoi confermare. Una casella non selezionata non pubblica informazioni su quel punto; non significa che l’attività sia inaccessibile. Gli **Orari di apertura** seguono giorni, orari di lavoro e fuso configurati per un’attività con posti prenotabili. Usa **Modifica disponibilità** per cambiarli. Finché non sono configurati, la pagina indica **Non pubblicato**. Un’attività senza posti prenotabili può scrivere una nota sugli orari abituali nel proprio fuso. Sono orari regolari, non una promessa di disponibilità in tempo reale né un elenco di chiusure. Salvare un altro campo conserva queste informazioni; deselezionare una voce la rimuove dall’elenco pubblicato.

<p><img src="images/user-workspace-settings-public-page.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Pagina pubblica dello spazio](app:/settings/public-page), oppure la tocchi in **Spazio di lavoro**, sotto **Attività**.
2. Attivi **Visibile nella directory pubblica**.
3. Scelga il tipo di ospite e compili **Descrizione**, **Indirizzo pubblico**, **Email pubblica**, **Telefono pubblico** e **Sito web**.
4. Tocchi **Salva e mostra la vista esterna**.

**Da sapere**

- I campi contrassegnati **Dalle informazioni dello spazio** seguono i dati propri dello spazio. **Usa le informazioni dello spazio** li ripristina dopo che li ha modificati.
- **Ripristina tutti i dati pubblici dalle informazioni dello spazio** sostituisce ogni campo che ha un corrispondente nello spazio.
- Gli amministratori possono scegliere da sé se essere mostrati come amministratori pubblici.
- La pagina di un'attività di prova porta il segno **Prova** per ogni visitatore. Finché è pubblicato anche il lato reale, Scoprire mostra solo quello; la pagina del lato di prova si apre comunque dal suo indirizzo.

**Vedi anche:** [Scoprire e la rete pubblica](help:user.collaborate.discover)

<!-- anchor: user.roles.matrix -->
### La matrice dei ruoli

**Destinatari:** Proprietario · Comproprietario

Vuole decidere quali permessi ha ciascun ruolo. **Ruoli** mostra una scheda per ruolo con una spunta per ogni permesso che possiede.

[Simulazione in inglese](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=it-access) · Sam può insegnare senza accedere ai conti del centro. Confronta questo ruolo con lo spazio di lavoro della sua attività autonoma.

<p><img src="images/user-roles-matrix.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Ruoli](app:/roles).
2. Sulla scheda di un ruolo, spunti o tolga la spunta a un permesso come **Gestire ruoli e permessi**, **Gestire i membri**, **Modificare le impostazioni dello spazio** o **Emettere fatture e riconciliare pagamenti**.

**Da sapere**

- Ognuno ha esattamente un ruolo di base: Utente, Amministratore, Comproprietario o Proprietario. Gli altri ruoli si aggiungono ad esso e non tolgono mai nulla.
- Il proprietario ha sempre ogni permesso, quindi la sua scheda è bloccata. Un comproprietario può averne meno.
- Chi non può gestire i ruoli vede la matrice in sola lettura, con **Il suo ruolo** evidenziato.
- Un permesso viene verificato dal server in ogni punto, quindi togliere la spunta lo rimuove ovunque in una volta sola.
- La voce **Ruoli** compare quando la funzionalità **Gestione dei ruoli** è attiva.

**Vedi anche:** [I ruoli definiti da questo spazio](help:user.roles.space) · [Comproprietari](help:user.roles.co-owners)

<!-- anchor: user.roles.space -->
### I ruoli definiti da questo spazio

**Destinatari:** Proprietario · Comproprietario

Vuole ruoli adatti al suo spazio, come un ospite o un contabile, oltre a quelli di base.

<p><img src="images/user-roles-space.it.jpg" width="280"></p>

**Passaggi**

1. In [Ruoli](app:/roles), tocchi **I ruoli di questo spazio**, oppure apra [I ruoli definiti da questo spazio](app:/settings/roles-of-this-space). Questa schermata compare quando la funzionalità **Ruoli definiti da questo spazio** è attiva.
2. Tocchi **Aggiungi un ruolo**.
3. Dia un nome al ruolo, poi scelga **Cosa aggiunge**.
4. Tocchi **Salva il ruolo**.
5. Per assegnarlo a un membro, apra la pagina del membro, trovi **Ruoli** e tocchi **Aggiungi un ruolo**.

**Da sapere**

- Ogni ruolo aggiunge permessi a quelli che i suoi titolari hanno già. Nessuno toglie nulla, e il proprietario conserva sempre ogni permesso.
- Un ruolo che non vuole più può essere messo da parte disattivando **In uso**.
- La chiave del ruolo non cambia mai: le persone che lo hanno vi fanno riferimento.
- Nessuno può assegnare un ruolo a se stesso. Un ruolo che gestisce i ruoli può essere assegnato solo dal proprietario.

**Vedi anche:** [La matrice dei ruoli](help:user.roles.matrix)

<!-- anchor: user.roles.co-owners -->
### Comproprietari

**Destinatari:** Proprietario

Vuole che lo spazio sopravviva se un giorno Lei si facesse da parte.

**Passaggi**

1. Apra [Membri e piani](app:/members) e scelga il membro.
2. Sotto **Comproprietà**, scelga un comproprietario attivo o un successore.
3. Per passare la mano subito, scelga **Promuovi a proprietario ora**.

**Da sapere**

- Un comproprietario attivo ha subito i permessi del proprietario. Un successore, indicato come **Successore**, attende e diventa proprietario quando viene attivato o quando il proprietario se ne va.
- Se se ne va l'ultimo proprietario, il miglior comproprietario diventa automaticamente proprietario, prima l'attivo e poi il successore.
- I comproprietari fanno parte della funzionalità **Comproprietari**.

**Vedi anche:** [Comproprietà](help:user.members.co-ownership) · [La matrice dei ruoli](help:user.roles.matrix)

<!-- anchor: user.kiosk.mode -->
### Modalità chiosco: un tablet a muro per il check-in

**Destinatari:** Proprietario · Amministratore

Vuole un tablet vicino alla porta dove le persone fanno il check-in con un badge.

**Passaggi**

1. Crei un account per il tablet, si unisca allo spazio di lavoro con esso e, in [Membri e piani](app:/members), usi **Trasforma in chiosco** su quel membro.
2. Si assicuri che **Modalità chiosco** sia attiva in [Funzionalità](app:/features).
3. Sul tablet, apra l'app. Chiede **Avviare la modalità chiosco?**. Tocchi **Avvia la modalità chiosco**.
4. Un membro tocca un posto, oppure **Questo piano**, e presenta un badge: una tessera o un codice QR stampato.

**Da sapere**

- La modalità chiosco non si avvia mai da sola. **Non ora — apra l'app normalmente** apre l'app come di consueto, comodo per la configurazione.
- In modalità chiosco il tablet mostra solo la piantina. Per uscirne si riavvia il tablet. Per far tornare l'account un normale membro, usi **Dispositivo chiosco** sotto **Impostazioni** sul dispositivo oppure **Riporta il chiosco a membro** in **Membri e piani**.
- La scheda che si apre indica la regola che segue. In un giorno di chiusura il chiosco mostra subito *Lo spazio è chiuso oggi*.
- Il badge è la conferma: identifica il membro, esegue l'azione e la schermata si svuota per la persona successiva. Un posto occupato da un'altra persona mostra chi lo occupa e rimanda all'app.
- Nessuno trova le scelte della persona di prima. Dopo un minuto senza tocchi la scheda aperta chiede **È ancora lì?** e si chiude 15 secondi dopo (entrambi i tempi si impostano nel passo [Chiosco e badge](app:/setup/step/kiosk) della configurazione); **Mi serve più tempo** la tiene aperta più a lungo. La prenotazione parte dall'ora che è, anche se la scheda è aperta da molto, e dopo un badge non riconosciuto tutto ciò che si era scelto è ancora lì.
- Dove l'azienda decide sugli spazi interi, un piano prenotato sul tablet attende questa decisione, come nell'app. Il tablet mostra allora **Prenotato. L'azienda deve ancora decidere.**
- I badge hanno le proprie funzionalità, **Badge RFID / NFC** e i badge QR, entrambe sotto **Modalità chiosco**.
- Un tablet a muro non può essere mostrato qui: il chiosco si avvia solo su un dispositivo contrassegnato come tale.
- Con **Lezioni e appuntamenti** attivi, il tablet registra anche l’arrivo alle sessioni. Un’attività con posti mantiene la piantina e offre **Check-in delle sessioni** nell’angolo; uno studio senza posti mostra solo il check-in all’ingresso. La persona presenta il badge e l’arrivo viene registrato sul suo posto nella sessione aperta in quel momento. Un badge sconosciuto o ritirato, una persona senza sessione aperta e un tablet che non è più un dispositivo chiosco vengono rifiutati, ciascuno con il suo motivo. Se la risposta non arriva, presentare di nuovo il badge è sicuro: nessuno viene registrato due volte.

**Vedi anche:** [Check-in con badge NFC](help:user.badges.nfc) · [Codici QR degli spazi (PDF)](help:user.workspace.export.space-qr)

<!-- anchor: user.badges.nfc -->
### Check-in con badge NFC

**Destinatari:** Proprietario · Amministratore

Vuole che i membri facciano il check-in avvicinando una tessera, senza telefono.

<p><img src="images/user-badges-nfc.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Badge RFID / NFC](app:/nfc-config).
2. Attivi **Abilita il check-in con badge NFC**.
3. Legga la riga **Questo dispositivo**: indica se questo dispositivo può leggere le tessere.
4. Dia a ogni membro una tessera in [Membri e piani](app:/members): apra i badge del membro, tocchi **Registra tessera**, poi avvicini la tessera al retro del dispositivo.

**Da sapere**

- Serve un dispositivo Android con NFC. Gli iPad non hanno NFC, e i badge QR funzionano comunque.
- Il gestore dei badge permette anche di emettere un **Nuovo badge**, di ritirarne uno con **Revoca** e di usare **Salva come PDF** per stamparlo. Un badge revocato può essere eliminato definitivamente.
- **Mi fa accedere** è disattivato per impostazione predefinita: un badge che registra il check-in non fa accedere finché il membro non lo sceglie.
- Ogni membro può anche creare il proprio badge nelle sue impostazioni personali.
- Sicurezza dell’accesso con badge: i PIN errati di tutte le carte dello spazio condividono un limite, 50 per impostazione predefinita nella finestra di blocco (15 minuti per impostazione predefinita). Nelle impostazioni dello spazio → Sicurezza un proprietario può ridurlo a 1–50. Quando viene raggiunto, l’accesso con badge si sospende finché i tentativi escono dalla finestra e i proprietari ricevono un avviso negli eventi. Gli altri spazi restano disponibili.
- Quando si gestiscono i badge di un membro, un avviso chiede di rinnovare il PIN se la lunghezza registrata è inferiore al minimo attuale o sconosciuta perché il PIN precede la registrazione della lunghezza. I vecchi PIN funzionano fino alla modifica da parte del titolare; la gestione non rivela né il PIN né il suo hash.

**Vedi anche:** [Un tablet a muro per il check-in](help:user.kiosk.mode)


<!-- anchor: user.documents.add -->
### Aggiungere un documento alla biblioteca

**Destinatari:** Proprietario · Amministratore

Vuole riunire in un solo posto statuti, guide, bilanci e verbali per i membri che ne hanno bisogno. La biblioteca contiene link, non file.

<p><img src="images/user-documents-add.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Documenti](app:/documents) e tocchi il pulsante più.
2. Compili **Titolo** e **Link (https://…)**.
3. Scelga **Archiviato su**, **Categoria** e **Visibile a**.
4. Tocchi **Salva**.

**Da sapere**

- La biblioteca richiede la funzionalità **Biblioteca documenti** e il permesso di gestirla.
- Rimuova un documento con il suo cestino: chiede prima **Rimuovere il documento?**
- I membri che possono aprire la biblioteca vedono i documenti consentiti, raggruppati per categoria.

**Vedi anche:** [Titolo del documento](help:user.documents.title) · [Link](help:user.documents.url) · [Visibile a](help:user.documents.role)

<!-- anchor: user.documents.title -->
### Titolo del documento

**Destinatari:** Proprietario · Amministratore

Vuole che i membri riconoscano un documento a colpo d'occhio.

**Passaggi**

1. Nel modulo di aggiunta di un documento, digiti il **Titolo**.

**Da sapere**

- Un documento richiede un titolo e un link https://, altrimenti **Salva** viene rifiutato.
- Lo scriva pensando a chi legge, perché è la riga che vede nella biblioteca.

**Vedi anche:** [Aggiungere un documento alla biblioteca](help:user.documents.add)

<!-- anchor: user.documents.url -->
### Link

**Destinatari:** Proprietario · Amministratore

Vuole che il documento si apra dove già si trova.

**Passaggi**

1. Incolli il link di condivisione del suo drive in **Link (https://…)**.

**Da sapere**

- DesKilo conserva il link, non il file. I diritti di accesso restano gestiti dove si trova il documento.
- Il link deve iniziare con https://.

**Vedi anche:** [Archiviato su](help:user.documents.provider)

<!-- anchor: user.documents.provider -->
### Archiviato su

**Destinatari:** Proprietario · Amministratore

Vuole che i membri vedano dove è conservato il documento.

**Passaggi**

1. Scelga **Archiviato su**: Google Drive, OneDrive, SharePoint, Dropbox, Nextcloud o *Link*.

**Da sapere**

- È un'etichetta con un'icona. Nulla viene recuperato per Lei.

**Vedi anche:** [Link](help:user.documents.url)

<!-- anchor: user.documents.category -->
### Categoria

**Destinatari:** Proprietario · Amministratore

Vuole che la biblioteca si legga come uno scaffale ordinato.

**Passaggi**

1. Scelga una **Categoria**: **Statuto e legale**, **Guide e manuali**, **Bilanci**, **Verbali** oppure **Altri documenti**.

**Da sapere**

- La biblioteca raggruppa i documenti sotto questi titoli e mostra solo un titolo che ha almeno un documento.

**Vedi anche:** [Visibile a](help:user.documents.role)

<!-- anchor: user.documents.role -->
### Visibile a

**Destinatari:** Proprietario · Amministratore

Vuole alcuni documenti per tutti e alcuni solo per il consiglio.

**Passaggi**

1. Scelga **Visibile a**: **Tutti i membri**, **Admin e proprietari** oppure **Solo proprietari**.

**Da sapere**

- Lo fa rispettare il server. Un membro che non può vedere un documento non lo riceve affatto.

**Vedi anche:** [Aggiungere un documento alla biblioteca](help:user.documents.add)

<!-- anchor: user.workspace.export.space-xml -->
### Esportare lo spazio (XML)

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole un file con la piantina e le impostazioni, da conservare come copia di sicurezza, da riutilizzare o da trasferire in un altro spazio.

<p><img src="images/user-workspace-settings-tools--tools.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Spazio di lavoro](app:/workspace-settings?section=tools) e vada a **Modelli e dati**.
2. Tocchi **Esporta lo spazio (XML)**.

**Da sapere**

- Contiene le impostazioni e la piantina. Non contiene mai membri, prenotazioni o dati finanziari, né il codice d'invito o le credenziali di pagamento.
- Con **Configurazione nel file dello spazio** attiva, il file contiene anche tariffe, aliquote IVA, regole, ruoli, le sue unità, le sue attività, i servizi e i carnet, e le sale dei corsi. Un insegnante, un cliente, un carnet venduto e un contatore non viaggiano mai, e un prezzo mantiene la sua valuta: uno spazio che conta in un'altra indica i propri.
- Viaggiano anche le liste che Lei prepara: gruppi e varianti di articoli, categorie di spesa, gruppi di clienti, condizioni di pagamento, addebiti, pass per ospiti e i prezzi dei posti. I codici degli articoli, le ricette, i report e tutto ciò che riguarda la cassa restano, come un prezzo concordato con un insegnante.
- Il file viene salvato sul suo dispositivo.

**Vedi anche:** [Importare lo spazio (XML)](help:user.workspace.export.space-import)

<!-- anchor: user.workspace.export.space-import -->
### Importare lo spazio (XML)

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole applicare a uno spazio un file esportato.

**Passaggi**

1. In [Spazio di lavoro](app:/workspace-settings?section=tools), sotto **Modelli e dati**, tocchi **Importa lo spazio (XML)**.
2. Scelga il file e legga l'anteprima: piani, uffici, scrivanie, posti e configurazione.
3. Tocchi **Sostituisci e importa**.

**Da sapere**

- Sostituisce la piantina attuale e sovrascrive le impostazioni. Non si può annullare.
- Ciò che questo spazio ha con lo stesso nome resta com'è, come ciò che è stato modificato qui. L'anteprima nomina ogni riga che non arriva e perché, e dopo **Non applicato** le nomina di nuovo, con **Configura** accanto a ciò che si completa qui. Un modello applicato a uno spazio risponde allo stesso modo e cita sotto **Ancora da fare qui** i corsi a cui manca ancora un insegnante.
- Quando uno spazio ha già delle prenotazioni, viene applicata solo la configurazione. La piantina viene mantenuta, e l'app lo dice.
- Un file illeggibile, o che non proviene da DesKilo, viene rifiutato con un messaggio chiaro.
- Quando il file contiene una configurazione e **Configurazione nel file dello spazio** è disattivata in questo spazio, l'app chiede prima: **Attiva e applica** la applica, **Importa senza la configurazione** importa il resto, e l'anteprima indica allora «Configurazione: non applicata.» Solo chi può modificare la configurazione si vede proporre di attivarla.

**Vedi anche:** [Esportare lo spazio (XML)](help:user.workspace.export.space-xml)

<!-- anchor: user.workspace.export.library -->
### Biblioteca degli spazi

**Destinatari:** Proprietario · Comproprietario · Amministratore con il permesso

Vuole partire da una configurazione che qualcuno ha preparato, o conservare la Sua con un nome. La biblioteca mostra entrambe, e può guardare dentro ciascuna prima di prendere qualcosa.

**Passaggi**

1. Attivi **Biblioteca degli spazi** in [Funzionalità](app:/features).
2. Apra [Spazio di lavoro](app:/workspace-settings?section=tools), vada a **Modelli e dati** e tocchi **Biblioteca degli spazi**.
3. Sotto **Partire dalla biblioteca** trova ciò che l'app porta con sé e ciò che altri Le offrono. Sotto **I suoi modelli** trova ciò che ha salvato.
4. Tocchi **Vedere il contenuto** su una scheda. Legge ciò che la configurazione porta, e **Tutte le impostazioni** le nomina una per una.

**Da sapere**

- Una scheda dice quanti piani, scrivanie e posti arrivano con essa, oppure **Senza pianta**. Sotto legge una descrizione e chi può vederla.
- Guardare non cambia nulla nel Suo spazio.
- Chi può aprire le impostazioni dello spazio vede la biblioteca. Solo un proprietario o un comproprietario attivo salva, prende e condivide.

**Vedi anche:** [Salva questo spazio come modello](help:user.workspace.export.library-save) · [Prendere una configurazione dalla biblioteca](help:user.workspace.export.library-take) · [Condividere una configurazione](help:user.workspace.export.library-share)

<!-- anchor: user.workspace.export.library-save -->
### Salva questo spazio come modello

**Destinatari:** Proprietario · Comproprietario

Vuole conservare il modo in cui è configurato il Suo spazio, per una seconda sede o per qualcuno che comincia.

**Passaggi**

1. Nella [biblioteca](app:/library), tocchi **Crea un modello**.
2. Inserisca un **Nome del modello**.
3. Sotto **Cosa viaggia**, tolga la spunta alle parti che devono restare da Lei.
4. Legga ciò che sta sotto **Mai pubblicato**, e i nomi che viaggiano con la pianta.
5. Scelga sotto **Chi può vederlo**, poi tocchi **Salva**.

**Da sapere**

- I Suoi prezzi viaggiano. Uno spazio che conta in un'altra valuta non li prende.
- Le persone non viaggiano mai, né ciò che hanno prenotato o acquistato, né chi tiene un corso. Anche il Suo indirizzo, i numeri fiscali e legali, le coordinate bancarie, le sedi, l'impaginazione dei documenti e i link ai Suoi documenti restano da Lei. I **Testi di invito** viaggiano solo se li seleziona.
- Quando un testo nomina una persona o contiene un indirizzo, un numero o un conto, non viene salvato nulla. L'app dice dove si trova: lo tolga lì, poi salvi di nuovo.
- Salvare di nuovo con lo stesso nome crea la versione successiva, al posto della precedente. Chi può vederlo non cambia, a meno che lei lo modifichi sotto **Chi può vederlo**.

**Vedi anche:** [Condividere una configurazione](help:user.workspace.export.library-share) · [Esportare lo spazio (XML)](help:user.workspace.export.space-xml)

<!-- anchor: user.workspace.export.library-take -->
### Prendere una configurazione dalla biblioteca

**Destinatari:** Proprietario · Comproprietario

Vuole usare una configurazione preparata senza perdere ciò che ha. Un'anteprima mostra prima ogni parte, e decide Lei.

**Passaggi**

1. Nella [biblioteca](app:/library), tocchi **Vedi le modifiche** sulla scheda.
2. Legga lo stato di ogni parte: **Nuovo**, **Cambia ciò che ha**, **Già uguale** o **Richiede attenzione**.
3. Selezioni ciò che vuole. Ciò che è nuovo è già selezionato. Ciò che cambierebbe qualcosa che ha non lo è, e nemmeno una parte che ha modificato qui: riporta **Personalizzato qui**.
4. Tocchi il pulsante che conta le Sue modifiche. Per i prezzi e i ruoli l'app chiede ancora una volta.

**Da sapere**

- Ciò che ha creato Lei con lo stesso nome resta com'è, e l'anteprima lo nomina.
- Quando ha rinominato o rimosso qualcosa che una versione precedente aveva portato, l'anteprima lo nomina sotto «Rinominato o rimosso qui». Selezioni quella parte e arriva di nuovo, accanto a ciò che ha già.
- Una funzione che usa non viene mai disattivata. Ciò che la configurazione ha di attivo si attiva.
- Sopra il pulsante l'app dice che cosa non arriva: i prezzi in un'altra valuta e le aliquote IVA di un altro paese. Le cose stesse arrivano; scelga poi la loro aliquota IVA.
- Ciò che arriva senza prezzo resta disattivato finché non ne imposta uno. Dopo, **Non applicato** nomina ciò che non è arrivato, e **Ancora da fare qui** ciò che resta da fare.
- Quando c'è una versione più recente, la scheda lo dice e nomina la versione che usa. **Vedi le novità** apre la stessa anteprima: nulla si aggiorna da solo. Un posto che nella nuova versione ha un altro nome arriva accanto a quello vecchio.

**Vedi anche:** [Biblioteca degli spazi](help:user.workspace.export.library) · [Importare lo spazio (XML)](help:user.workspace.export.space-import)

<!-- anchor: user.workspace.export.library-share -->
### Condividere una configurazione

**Destinatari:** Proprietario · Comproprietario

Vuole che qualcun altro lavori come Lei: una persona, un'azienda con cui è collegato, o tutte le sedi della Sua organizzazione.

**Passaggi**

1. Nella [biblioteca](app:/library), apra il menu della configurazione sotto **I suoi modelli** e scelga **Le persone che invito**. L'app mostra ciò che contiene e Le chiede di confermare.
2. Apra di nuovo il menu e tocchi **Condividi…**.
3. Inserisca un **Indirizzo e-mail** e tocchi **Invita**, tocchi un'azienda sotto **Aziende collegate**, oppure attivi «Tutte le sedi di» con il nome della Sua organizzazione.
4. Per riprenderla, tocchi la croce accanto al nome, o disattivi le sedi.

**Da sapere**

- Con **Solo io** nessun altro la legge, anche se ci sono nomi nell'elenco. La finestra lo dice e propone di aprirlo. Con **Tutti (la biblioteca)** può leggerla chiunque acceda qui.
- Una persona invitata la legge appena accede con quell'indirizzo. In un'azienda collegata e nelle sedi la legge chi le configura. Un proprietario o un comproprietario attivo può prenderla lì.
- Quando il collegamento termina o una sede lascia l'organizzazione, l'accesso finisce subito. Ciò che è stato preso prima resta.
- Ciò che altri hanno preso è loro. Quando salva una nuova versione, la loro biblioteca lo dice, e decidono loro.

**Vedi anche:** [Salva questo spazio come modello](help:user.workspace.export.library-save) · [Organizzazione](help:user.workspace.settings.organisation)

<!-- anchor: user.workspace.export.config-pdf -->
### Esportare la configurazione (PDF)

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole un documento con ogni parametro, da leggere, firmare o consegnare a un commercialista.

<p><img src="images/user-workspace-export-reports.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Report](app:/reports?section=documents) e scelga **Documenti dello spazio**.
2. Tocchi **Esporta configurazione (PDF)**.

**Da sapere**

- È un'istantanea completa di impostazioni, membri e piantina. È una documentazione, non una copia di sicurezza: solo l'XML si può reimportare.

**Vedi anche:** [Esportare lo spazio (XML)](help:user.workspace.export.space-xml)

<!-- anchor: user.workspace.export.workspace-report -->
### Report dello spazio

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole lo spazio sotto forma di documento: i suoi posti, i prezzi e le regole.

**Passaggi**

1. Apra [Report](app:/reports?section=documents) e scelga **Documenti dello spazio**.
2. Tocchi **Report dello spazio**.

**Da sapere**

- Viene prodotto dal modello dello spazio dell'editor dei report, quindi il suo aspetto segue il disegno che ha scelto.

**Vedi anche:** [Esportare la configurazione (PDF)](help:user.workspace.export.config-pdf)

<!-- anchor: user.workspace.export.space-qr -->
### Codici QR degli spazi (PDF)

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole una scheda QR su ogni posto, scrivania, ufficio e piano, in modo che le persone prenotino o facciano il check-in scansionandola.

**Passaggi**

1. Apra [Report](app:/reports?section=documents) e scelga **Documenti dello spazio**.
2. Tocchi **Codici QR degli spazi (PDF)**.
3. Scelga **Dimensione della scheda**, **Dimensione del codice QR** e **Informazioni sulla scheda**, poi tocchi **Salva**.
4. Stampi, ritagli e incolli ogni scheda al suo posto.

**Da sapere**

- Richiede la funzionalità **Codici QR degli spazi**.
- Scansionare una scheda apre la stessa scheda che mostra il chiosco.

**Vedi anche:** [Un tablet a muro per il check-in](help:user.kiosk.mode)

<!-- anchor: user.workspace.export.excel -->
### Esportare i dati (Excel)

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole i suoi numeri in un foglio di calcolo per le sue analisi.

**Passaggi**

1. Apra [Report](app:/reports?section=documents) e scelga **Documenti dello spazio**.
2. Tocchi **Esporta i dati (Excel)**.

**Da sapere**

- Arriva come un unico ZIP: una cartella di lavoro con una scheda per prenotazioni, pagamenti, fatture, membri e piantina, un manifesto che conta le righe e i file conservati dello spazio.
- L'originale di ogni fattura elettronica ricevuta è, invariato, come XML o PDF, nella cartella **e-invoices-received** dello ZIP. Se uno non si è potuto leggere, il file **manifest.json** lo nomina e dice perché.
- Richiede la funzionalità **Esportazione dati (Excel)** e il permesso di esportare i dati. È solo un'esportazione: nulla la rilegge.

**Vedi anche:** [Esportare lo spazio (XML)](help:user.workspace.export.space-xml)

<!-- anchor: user.workspace.sites -->
### Sedi

**Destinatari:** Proprietario · Amministratore

Gestisce più di un indirizzo e vuole che ogni piano e ogni membro appartengano a quello giusto.

**Passaggi**

1. Attivi **Sedi** in [Funzionalità](app:/features).
2. Apra [Sedi](app:/settings/sites) e tocchi **Aggiungi una sede**.
3. Compili **Nome della sede**, **Via e numero**, **CAP**, **Città** e **Paese**. Il modulo inizia con l'indirizzo della sua attività: lo sostituisca con quello della sede. Solo il nome è obbligatorio.
4. Salvi, poi scelga i piani che le appartengono. **Da quando?** chiede il giorno in cui il piano cambia sede; è proposto oggi.

**Da sapere**

- **Sedi** non ha bisogno di posti: anche uno studio o un negozio con un secondo indirizzo la attiva. Solo un’attività con posti ha livelli da scegliere.
- La sede predefinita porta l'indirizzo dello spazio di lavoro. La sede di un membro è l'indirizzo che compare sui suoi documenti.
- Un piano resta nella sua sede se due contratti di locazione in corso coprissero poi lo stesso luogo. Dia prima al luogo un ultimo giorno in uno dei contratti: veda [I luoghi compresi in un contratto di locazione](help:user.money.purchases.lease.places).
- Quanto precede quel giorno resta alla vecchia sede: i suoi costi e le sue prenotazioni. **Sedi precedenti**, sotto il piano, indica ciascuna con i suoi giorni.
- Un piano cambia sede oggi o in un giorno passato, mai in un periodo chiuso dei libri. Il rifiuto indica il primo giorno aperto.
- **Noto dal** significa che la sede prima di quel giorno non è stata registrata. I costi di un giorno precedente figurano nella prima sede nota.
- **Elimina questa sede** riporta i suoi piani e i suoi membri alla sede predefinita.
- Una sede che è una persona giuridica a sé può avere la propria registrazione e la propria partita IVA.
