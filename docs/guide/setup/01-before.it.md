<!-- anchor: setup.before.overview -->
## Prima di iniziare

Un po’ di preparazione le risparmia le due cose che costano di più in seguito: riscrivere tutto e prendere decisioni che non si possono più cambiare. Questo capitolo mostra che cosa fa DesKilo, che cosa serve davvero per aprire e che cosa tenere a portata di mano.

In questo capitolo:
- [Che cosa può fare DesKilo](help:setup.before.what)
- [Che cosa è necessario e che cosa è facoltativo](help:setup.before.necessary)
- [Uno spazio di prova o uno reale](help:setup.before.environment)
- [Partire da un modello o da zero](help:setup.before.template)
- [Che cosa preparare](help:setup.before.prepare)
- [Decisioni difficili da annullare](help:setup.before.permanent)
- [Chi fa che cosa](help:setup.before.who)

<!-- anchor: setup.before.what -->
### Che cosa può fare DesKilo

**Destinatari:** Proprietario · Comproprietario

Vuole avere un quadro d’insieme prima di scegliere qualsiasi cosa. DesKilo raggruppa le sue funzionalità in nove processi; la schermata **Funzionalità** mostra una scheda per ogni processo con il suo stato.

<p><img src="images/setup-before-processes.it.jpg" width="280"></p>

*I nove processi, in parole semplici*

| Processo | Che cosa offre a un membro |
|---|---|
| **Spazio e accesso** | Un ingresso: partecipare con l’ID dello spazio, un ruolo, un badge. |
| **Gestione degli spazi** | Un luogo uguale a quello reale: piani, sale, scrivanie, orari di apertura. |
| **Prenotazioni e utilizzo** | Prenotare una scrivania o una sala, registrare l’arrivo e la partenza, vedere che cosa è libero. |
| **Calendario e coordinamento** | Un calendario, messaggi e richieste che qualcuno conferma. |
| **Offerte per i membri** | Un piano, i prezzi dei servizi e gli accordi. |
| **Fatturazione e pagamenti** | Un estratto conto, fatture, pagamento, solleciti, IVA. |
| **Documenti e informazioni** | Documenti da leggere, rapporti da stampare, i propri dati da esportare. |
| **Operazioni e amministrazione** | Uno spazio con i suoi colori e le sue parole. |
| **Integrazioni e automazione** | Notifiche e documenti recapitati tramite servizi esterni. |

**Da sapere**

- Un nuovo spazio parte con un insieme ragionevole di funzionalità attive: non deve deciderle una per una. Disattivare una funzionalità blocca solo le nuove operazioni e non cancella nulla.
- Una funzionalità che ne richiede un’altra attiva anche quella, dopo una domanda che nomina tutto ciò che si attiva. Veda [Un interruttore di funzionalità](help:user.features.switch).
- Le funzionalità contrassegnate come alpha chiedono il suo consenso quando le attiva. Quelle in beta portano un piccolo segno e non chiedono nulla.

**Vedi anche:** [Attivare e disattivare le funzionalità](help:user.features.processes)

<!-- anchor: setup.before.necessary -->
### Che cosa è necessario e che cosa è facoltativo

**Destinatari:** Proprietario · Comproprietario · Amministratore

La guida alla configurazione resta nel menu, sotto **Configurare lo spazio** > **Configurare lo spazio**. Indica il primo obiettivo della Sua attività e i passi che lo precedono, al massimo due, con una riga come «1 di 2 fatti». Solo questi servono per cominciare. Ciò che può aspettare si trova sotto **Più tardi**, ciò che è concluso sotto **Fatto**. Raggiunto l’obiettivo, il suo titolo scompare. **Controlla e apri** mostra che cosa è pronto e che cosa resta da fare. Veda [il primo obiettivo di ogni tipo di attività](help:user.start.questionnaire).

La guida dice anche se quella prima prenotazione o fattura è davvero possibile. Una frase come **Può ricevere la Sua prima prenotazione.** significa che DesKilo lo ha appena verificato. Altrimenti la guida nomina l’unica cosa che manca, per esempio **Tutte le lezioni sono al completo.**, con il pulsante per la pagina in cui rimediare. **Impossibile verificare** significa che per ora nessuno lo sa, quindi non è un sì: tocchi **Riprova**. La stessa frase si trova nella panoramica e in **Controlla e apri**.

Quando tutto il necessario è fatto, **Controlla e apri** ha il pulsante **Aprire**. Un’attività di prova senza lato reale diventa essa stessa quella reale: DesKilo chiede **Dichiarare reale questo spazio?** e, dopo il Suo sì, la pagina dice **Questa attività è aperta.** Può farlo solo il proprietario o un comproprietario.

- I dati di esempio devono sparire prima. Finché ce ne sono, la pagina lo dice e ha **Cancella i dati di esempio** al posto del pulsante. Prima chiede conferma, con il numero di membri, prenotazioni e pagamenti che spariscono; i Suoi restano.
- Un’attività che ha avuto una volta una data scelta resta di prova. Inizi davvero con una nuova.
- In una coppia, il lato di prova resta di prova. **Aprire** La porta al lato reale, dove sceglie in [Distribuzione](app:/deployment) che cosa copiare. Se **Distribuzioni** è disattivata lì, tocchi prima **Attivare**.

Vuole conoscere la strada più breve verso uno spazio prenotabile. L’app tiene un elenco di preparazione chiamato **Configurazione di questo spazio** e, nella schermata Prenota, indica ai proprietari che cosa manca con «Prima che qualcuno possa prenotare qui».

*Che cosa deve esserci prima della prima prenotazione*

1. **Giorni di apertura, fuso orario e valuta**: un fuso orario, una valuta e almeno un giorno della settimana aperto.
2. **Posti prenotabili sulla planimetria**: almeno un posto.
3. **Ruoli e chi convalida le richieste**: conta solo quando una regola di convalida, di qualsiasi tipo, chiede più validatori di quanti ne abbia lo spazio. Una regola che chiede due approvazioni, con lei sola nello spazio, lascerebbe le richieste in attesa per sempre.
4. **Cosa possono fare i membri**: i membri possiedono **Prenotare e usare le prenotazioni**. Un nuovo spazio non concede loro nulla, quindi un membro che entra non può prenotare finché lei non lo spunta in [Ruoli](app:/roles).

Un’altra riga, **Server e versione del database**, blocca soltanto quando il server è indietro rispetto a questa app; in quel caso si attende l’operatore del server. E finché **Fatture** è attiva, è richiesta anche **L'identità legale e l'indirizzo dello spazio**: l’elenco la segna **Necessario prima di fatturare**, perché senza di essa non si può emettere alcuna fattura.

*Che cosa è facoltativo e può essere rimandato*

- **Piani di iscrizione e tariffe**
- **Invitare i primi membri**
- **Come pagano i membri**
- **Esportazione e ripristino**
- **Dati richiesti dalle funzioni (identità, banca, piattaforme)**
- **Una prima prenotazione**

Ognuno di questi passaggi può essere messo da parte con **Più tardi** e ripreso in seguito; l’elenco indica se un passaggio è **Da configurare**, **Pronto**, **Non necessario qui** o **In attesa di un’altra persona**. Esistono altri due stati: **Non ancora verificato** (**Esportazione e ripristino** diventa Pronto solo dopo un’esportazione reale negli ultimi 90 giorni) e una riga che non è stato possibile leggere.

**Da sapere**

- L’elenco indica chi deve agire: **Lei**, **L’operatore del server** o **Un amministratore del database**.
- Facoltativo non significa poco importante: coordinate bancarie, un fornitore di pagamento o una sede sono dati richiesti dalle funzioni, e l’elenco li indica.
- Se attiva la fatturazione senza identità legale, l’app lo consente; l’elenco e [Che cosa richiede la Sua attenzione](help:user.collaborate.attention) la segnalano, e l’emissione di una fattura viene rifiutata, dicendo che cosa manca.

**Vedi anche:** [Verificare il suo spazio](help:setup.place.check) · [La scheda Primi passi e i suggerimenti](help:user.start.get-started)

<!-- anchor: setup.before.environment -->
### Uno spazio di prova o uno reale

**Destinatari:** Proprietario · Comproprietario · Operatore

Vuole provare senza conseguenze e poi gestire lo spazio reale. Uno spazio può essere di prova, reale oppure una coppia collegata con lo stesso nome.

<p><img src="images/setup-before-environment.it.jpg" width="280"></p>

| Opzione | La scelga quando | Che cosa succede |
|---|---|---|
| **Uno spazio di prova** | Sta imparando. | Ogni schermata e ogni documento dichiara di essere una prova: i documenti portano una filigrana. Nessuna fatturazione reale. |
| **Uno spazio reale** | Conosce le sue impostazioni. | Le fatture che emette sono dovute. |
| **Una coppia collegata di prova e reale** | Vuole provare le modifiche prima che le vedano i membri reali. | Due spazi, entrambi suoi. Solo un rilascio sposta la configurazione dall’uno all’altro; membri, prenotazioni, fatture e pagamenti non viaggiano mai. |

**Da sapere**

- Il selettore parte dall’opzione di prova.
- L’ambiente è una dichiarazione del proprietario; chiunque abbia il permesso di configurazione (il proprietario sempre) può cambiarlo in seguito, e le fatture già emesse conservano la filigrana che portavano: se ha dei dubbi, cominci con uno spazio di prova.
- Per fare pratica senza uno spazio proprio, usi lo spazio dimostrativo.

**Vedi anche:** [Uno spazio ha due lati](help:user.advanced.environments) · [Creare uno spazio di lavoro](help:user.start.create) · [Uno spazio di prova](help:user.advanced.test-space)

<!-- anchor: setup.before.template -->
### Partire da un modello o da zero

**Destinatari:** Proprietario

Vuole un vantaggio iniziale senza essere vincolato alle scelte di altri. Dove si prenotano posti, la schermata **La Sua planimetria** mostra ogni pianta come immagine. **Pianta vuota** viene per prima ed è quella scelta: la tenga per disegnare le Sue sale, oppure tocchi una pianta pronta come *Un piccolo spazio*. Un'attività senza posti trova invece, nella schermata **Da dove parte**, la configurazione fatta per il suo genere: uno studio di yoga, per esempio, trova *Studio di yoga e movimento*. **Inizia da vuoto** viene per prima ed è quella scelta. **Vedere il contenuto** mostra tutto ciò che una configurazione porta prima che Lei la prenda, e **Mostra tutto** mostra quelle per altre attività.

<p><img src="images/setup-before-template.it.jpg" width="280"></p>

*I modelli integrati*

| Modello | Che cosa configura |
|---|---|
| Un piccolo spazio | Due piani, quattro scrivanie, otto posti, nient’altro: abbastanza per prenotare, scansionare ed esplorare fin dal primo minuto. |
| Association de coworking (France) | Mezze giornate 7:00–13:00 e 13:00–19:00, dal lunedì al venerdì, giorni festivi, iscrizioni al 50 % e al 100 %, due carnet prepagati di mezze giornate (10 e 20), ruoli del consiglio (tesoriere, segretario, responsabile della sala), un calendario per le convalide e due piani pronti per le prenotazioni. Vengono rinominate solo tre parole (Place, Étage, Réservations). La lingua e la posizione IVA le indica Lei. È proposto in Francia; altrove si trova sotto **Mostra tutto**, e i suoi prezzi in euro restano fuori se conta in un'altra valuta. Il nome del modello è in francese in tutte le lingue dell’app. |
| Studio di yoga e movimento | Una sala, tre lezioni, un corso per principianti, lezioni individuali, una lezione di prova e un carnet da dieci lezioni. |
| Studio su appuntamento | Una sala trattamenti, il primo appuntamento e quello di controllo, uno più lungo, uno in video e un ciclo di sei trattamenti. |
| Salone di parrucchiere | Due poltrone e cinque appuntamenti dal taglio al colore, aperto dal martedì al sabato. |
| Piccolo negozio | Tre gruppi di articoli, cinque articoli, una scatola da dodici per gli acquisti, aperto dal lunedì al sabato. |
| Impresa di servizi | Prima visita, uscita, ore di lavoro e manutenzione regolare, con preventivi e fatture. |
| Libero professionista | Primo incontro, ore, giornate, un workshop e lavoro a prezzo fisso, con preventivi e fatture. |

**Da sapere**

- Un modello non contiene mai la sua identità legale, le coordinate bancarie, le sedi, gli inviti o i link ai documenti: sono suoi, e l’elenco di preparazione li indica (l’identità legale, con **Fatture** attiva, come un’area a sé).
- Uno spazio creato da un modello può avere la fatturazione attiva e nulla con cui emettere finché non aggiunge l’identità.
- Applicare un modello a uno spazio che ha già delle tariffe sostituisce le sue fasce di tariffa: lo usi su uno spazio nuovo.
- Le sei configurazioni fatte per un genere di attività sono scritte nella lingua in cui Lei crea lo spazio. Dopo può rinominare tutto.
- Non contengono alcun prezzo né alcuna persona. Ciò che non ha un prezzo resta disattivato finché non ne fissa uno, e alla fine della creazione legge che cosa resta da fare: i Suoi prezzi, e chi tiene le lezioni o gli appuntamenti.
- Ogni configurazione funziona in ogni paese. Se l’app non conosce i giorni festivi del Suo, lo dice alla fine e La porta ai giorni di apertura; i giorni di chiusura di un altro paese restano fuori e vengono nominati.
- Usata in un'attività che esiste già, una configurazione non cambia né la posizione IVA confermata né la lingua.
- Può prenderne una anche più tardi, nella [biblioteca del Suo spazio](help:user.workspace.export.library). Ciò che ha già con lo stesso nome resta com'è, con il suo prezzo.
- Quando c'è una versione più recente di ciò che ha preso, la biblioteca lo dice. Nulla si aggiorna da solo.

**Vedi anche:** [Creare uno spazio di lavoro](help:user.start.create) · [Biblioteca degli spazi](help:user.workspace.export.library)

<!-- anchor: setup.before.prepare -->
### Che cosa preparare

**Destinatari:** Proprietario

Vuole avere i dati a portata di mano, così che la configurazione richieda minuti e non giorni. Raccolga prima queste cose.

**Prima di iniziare**

- [ ] L’**identità legale**: associazione o società, denominazione registrata, indirizzo, numeri di registrazione e di partita IVA se li ha.
- [ ] Un **commercialista** (o qualcuno che confermi le scelte fiscali): fatture e IVA sono la parte da verificare con un professionista.
- [ ] Un’idea di tariffa: gratuita, un’iscrizione forfettaria o una percentuale di giorni con una quota mensile.
- [ ] Le **coordinate bancarie** su cui i membri pagheranno (IBAN e BIC, o il metodo in uso nel suo Paese).
- [ ] Un elenco delle prime persone: nomi e indirizzi e-mail, e chi approverà le richieste.
- [ ] Uno schizzo della planimetria: piani, sale, quante scrivanie e quanti posti, e se una sala intera può essere prenotata.
- [ ] I suoi giorni e orari di apertura, e i giorni di chiusura.

**Da sapere**

- Può aprire senza identità legale e senza coordinate bancarie; le servono prima della prima fattura.
- Faccia prima lo schizzo su carta. L’app disegna piani, sale, scrivanie e posti; è più veloce inserire una pianta a cui ha già pensato.

**Vedi anche:** [Rispondere alle domande di configurazione nell'app](help:setup.features.profiles)

<!-- anchor: setup.before.permanent -->
### Decisioni difficili da annullare

**Destinatari:** Proprietario · Comproprietario

Vuole sapere su quali scelte rallentare. La maggior parte delle impostazioni si può cambiare in qualsiasi giorno. Queste no, o non senza conseguenze.

> **Attenzione** Una fattura emessa non cambia mai e il suo numero non viene mai riutilizzato. Se sbaglia, corregge con uno storno, una nota di credito o una richiesta di rimborso, non con una modifica.

| Decisione | Quando diventa definitiva | Che cosa fare invece |
|---|---|---|
| Formato e sequenza del numero di fattura | Il numero successivo può essere aumentato, mai diminuito. Dopo la prima fattura non può più stampare una parte della data inferiore a quella che la serie mostra. | Veda l’anteprima del formato, chieda al commercialista, poi emetta. |
| Il mese di una fattura emessa | Quando il mese di un membro è fatturato, è bloccato; i giorni di chiusura e le importazioni dei giorni festivi lo saltano. | Imposti i giorni di chiusura prima della fine del mese. |
| Regime IVA e aliquote | Le aliquote hanno una versione per data e non si modificano mai; una dichiarazione IVA trasmessa non viene mai ricalcolata. | Aggiunga una nuova aliquota da una data; decida il regime con il commercialista. |
| Paese, valuta, fuso orario | Gli importi sono memorizzati come numeri, senza conversione. Quando lo spazio ha emesso un documento o registrato denaro, il server rifiuta qualsiasi cambio di valuta o paese. Il fuso orario non è mai bloccato, ma ogni giorno si conta in esso. | Li scelga bene il primo giorno; veda [Costruire il luogo](help:setup.place.overview). |
| Sostituzione della planimetria | L’importazione di una pianta viene rifiutata quando esistono prenotazioni. | Modifichi piani e sale uno per uno nell’editor. |
| ID dello spazio | È ciò che i membri digitano e ciò a cui puntano i codici QR stampati. Può cambiarlo (da 4 a 20 lettere o cifre) con **Cambia l'ID dello spazio**, ma il vecchio ID smette subito di funzionare. | Scelga un ID breve e facile da ricordare prima di stampare qualsiasi cosa; se deve, lo cambi presto. |
| Prova o reale | Uno spazio reale emette fatture dovute; i documenti di prova portano una filigrana. | Cominci in uno spazio di prova, poi rilasci quando è pronto. |
| Una regola che richiede più validatori di quanti ne abbia | Le richieste restano in attesa per sempre. | Conti i suoi validatori prima di richiederne due. |

**Da sapere**

- Disattivare una funzionalità non cancella mai i dati.
- Eliminare un piano rimuove tutti gli uffici, le scrivanie e i posti che contiene.

**Vedi anche:** [Denaro](help:setup.money.permanent)

<!-- anchor: setup.before.who -->
### Chi fa che cosa

**Destinatari:** Proprietario · Comproprietario · Amministratore · Operatore

Vuole sapere a chi rivolgersi per che cosa. Possono essere coinvolte tre persone, e l’elenco di preparazione le nomina.

| Chi | Che cosa fa |
|---|---|
| **Proprietario** (e *Comproprietario*) | Tutto ciò che riguarda lo spazio: piani, orari, funzionalità, ruoli, tariffe, identità legale, inviti, rilasci. I comproprietari hanno per impostazione predefinita tutti i permessi; il proprietario decide che cosa possono fare gli amministratori. |
| **Operatore** | Gestisce l’installazione: il server e i suoi segreti, e gli aggiornamenti del database. Serve perché le notifiche push funzionino e per tutto ciò che l’elenco di preparazione chiama **In attesa di un’altra persona**. |
| **Amministratore del database** | Approva l’accesso di un membro per gli assistenti. |

**Da sapere**

- In un’installazione condivisa l’operatore è di solito quello della piattaforma, non Lei.
- Gli amministratori agiscono nei limiti dei permessi che il proprietario ha dato loro nella [matrice dei ruoli](help:user.roles.matrix).
- Se una sezione dice **L’operatore del server**, l’app non può farlo dalla sua schermata.
- Se ha un server proprio e un’azienda che vi si trova vuole collegarsi a un’azienda su un altro server, al Suo server servono prima un segreto e due funzioni: [i passaggi per gli operatori](https://github.com/fdittgen-png/deskilo/blob/master/docs/guides/OPERATIONS.md#businesses-on-other-servers-the-messages-between-two-servers) (in inglese). Poi l’operatore di ogni server indica l’altro in [Diagnostica](help:user.advanced.diagnostics), sotto **Aziende**. Che cosa fanno poi le aziende sta in [Collegarsi a un’azienda su un altro server](help:user.money.customers.other-server).
- Se il server fa il suo lavoro regolare, come i solleciti e le fatture, si vede in Diagnostica sotto **Attività**: [Le attività dell'installazione](help:user.advanced.jobs).

**Vedi anche:** [Decidere chi può fare che cosa](help:user.roles.matrix) · [Permessi di rilascio](help:user.advanced.deploy-permissions)

<!-- anchor: setup.owner.move -->
### Trasferire un’attività su un altro server

**Destinatari:** Proprietario · Operatore

Un’attività può andare tutta intera su un altro server DesKilo, con tutto ciò che contiene. Il proprietario dà il suo accordo nell’app; i gestori dei due server fanno il lavoro.

| Chi | Che cosa fa |
|---|---|
| **Gestore del nuovo server** | Prepara un posto per questa sola attività e dà al proprietario una riga di testo. |
| **Proprietario** | Dà il suo accordo per il nuovo server nell’app. |
| **Gestore del vecchio server** | Mette a riposo l’attività e fa l’ultima copia. |
| **Gestore del nuovo server** | Installa la copia e restituisce una ricevuta. |
| **Gestore del vecchio server** | Lascia andare l’attività con quella ricevuta. |
| **Proprietario** | Legge il codice nella stessa pagina e lo dà al gestore del nuovo server, che con esso avvia l’attività. |
| **Membri** | Ciascuno legge un codice sul vecchio server e lo scrive sul nuovo in **Ero già membro**. |

Un’attività con membri non viene ancora trasferita.

**Quando qualcuno non può leggere un codice sul vecchio server**

Nella pagina **Trasferire su un altro server** il titolare vede le persone dell’attività e chi è arrivato. Accanto a ogni persona che non è arrivata c’è **Nuovo codice**. Questo codice vale una sola volta, solo per quella persona e per sette giorni; uno più recente lo annulla. L’app lo mostra una sola volta: lo consegni di persona, non in un gruppo. La persona lo scrive nella stessa pagina **Ero già membro**. L’elenco indica che è arrivata senza un codice del vecchio server. Stelle, preferiti e altre cose personali attendono finché la persona scrive anche il suo codice del vecchio server.

**Quando è arrivata la persona sbagliata**

1. Prema **Termina l’iscrizione** accanto a quella persona. È possibile per trenta giorni dopo il suo arrivo.
2. Legga che cosa succede: l’account perde subito l’attività, su ogni dispositivo e per ogni assistente. Termina anche ciò che aveva collegato, come dispositivi, inviti spediti e i badge della scheda del membro. Crei nuovi badge per la persona giusta.
3. Scriva il motivo. Resta nella cronologia sotto l’elenco.
4. Crei un nuovo codice per la persona giusta. I vecchi codici di questa scheda non valgono mai più, e ciò che è personale sul vecchio server non tornerà più.

**Qualcun altro ha il codice di questa persona** accanto a un nome significa che un altro account ha scritto il codice giusto del vecchio server. Chieda chi è arrivato e termini l’iscrizione se era la persona sbagliata.

**I vecchi dati sul vecchio server**

Dopo il trasferimento i dati restano sul vecchio server finché il proprietario non accetta che vengano cancellati. In **Diagnostica**, **Aziende** l’operatore trova l’elenco **Attività trasferite altrove**: quando ciascuna si è trasferita, quanto era grande l’ultima copia, a che punto è la domanda e che cosa la blocca. **Chiedere di nuovo al proprietario** fa arrivare la domanda adesso. Solo il proprietario può dire sì, e qui nessun pulsante cancella qualcosa.

**Quando ripristina un backup del vecchio server**

- Un’attività trasferita può essere di nuovo qui. **Avvia il controllo di sicurezza** dice allora **Un’attività trasferita è di nuovo qui** e indica l’indirizzo dove si trova ora. Il server la mette a riposo la notte seguente e chiede di nuovo al suo proprietario. Anche l’elenco lo dice.
- Un backup precedente al trasferimento non ne sa nulla. Metta lei stesso l’attività a riposo prima di far entrare qualcuno.

**Vedi anche:** [I passi del proprietario](Guida-utente#trasferire-unattività-su-un-altro-server)
