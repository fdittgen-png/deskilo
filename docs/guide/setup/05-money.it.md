<!-- anchor: setup.money.overview -->
## Denaro e imposte

Per i proprietari e gli amministratori di fatturazione che stanno per decidere come si paga uno spazio. Questo capitolo parla delle decisioni e del loro ordine; i clic sono nella guida utente, e ogni sezione rimanda ad essa.

> **Attenzione** DesKilo registra, calcola e stampa ciò che Lei dichiara, e verifica che i dati richiesti siano presenti. Non certifica le Sue fatture, il Suo trattamento IVA né la Sua contabilità. Ogni volta che questo capitolo dice «chieda al Suo commercialista», lo faccia.

In questo capitolo:
- Se i membri pagano e chi emette le fatture
- Come si costruisce una tariffa, con le cifre dello spazio dimostrativo *Atelier du Marché*
- Come i membri Le pagano
- La Sua identità legale e le domande da portare al commercialista
- Fatturazione manuale o automatica, solleciti e IVA in breve
- Le decisioni economiche che non si possono annullare e come provarle senza rischi
- Un mese reale dal primo all'ultimo giorno, e come tornare al sistema precedente

<!-- anchor: setup.money.decide -->
### Decida prima: i membri pagano e chi emette le fatture

**Destinatari:** Proprietario

Sceglie fin dove DesKilo arriva nella Sua gestione del denaro. Tutto il resto di questo capitolo discende da questa scelta, che è facile ampliare in seguito e difficile ridurre una volta emesse le fatture.

<p><img src="images/setup-money-paths.it.jpg" width="280"></p>

**Prima di iniziare**

Risponda a due domande: i membri Le pagano lo spazio e vuole che le fatture legali escano da DesKilo?

| Percorso | Lo scelga quando | Che cosa succede |
|---|---|---|
| 1. Nessun denaro | Lo spazio è gratuito, oppure i membri sono amici che dividono l'affitto fuori dall'app | Lascia spente le funzioni economiche. I membri prenotano; nessuno riceve una fattura. |
| 2. Estratti conto e pagamenti, fatture all'esterno | Ha già un commercialista o uno strumento di fatturazione, oppure lavora in un paese per cui DesKilo non può emettere fatture | I membri hanno un estratto conto mensile, Lei registra i pagamenti ricevuti ed esporta le cifre per il commercialista. Le fatture legali vengono prodotte altrove. |
| 3. Fatture emesse da DesKilo | Si trova nell'Unione europea, nel Regno Unito, in Svizzera o in Canada e sa se addebita l'IVA | DesKilo produce fatture firmate e numerate a partire dalle prenotazioni, con la Sua identità legale stampata. |

**Passaggi**

1. Scelga il Suo percorso dalla tabella.
2. Per il percorso 2 o 3, attivi in [Funzionalità](help:user.features.switch) le funzioni economiche che Le servono: **Fatture** è la base di tutto ciò che viene emesso, e le funzioni sottostanti (**Fatture di abbonamento**, **Fatture di fine mese**, **Solleciti di pagamento**, **Gestione IVA**) si attivano una alla volta.
3. Per il percorso 3, prosegua con [la Sua identità legale](help:setup.money.identity) prima della prima prenotazione, non dopo.

**Da sapere**

- L'app emette fatture per uno spazio in uno Stato membro dell'**Unione europea**, nel **Regno Unito**, in **Svizzera** o in **Canada**. In Spagna, Italia, Polonia e Romania la piattaforma nazionale di fatturazione deve prima essere aperta per la Sua impresa. In qualsiasi altro paese usi il percorso 2: gli estratti conto restano disponibili e Lei emette le fatture fuori dall'app.
- Il server rifiuta di emettere, e l'elenco **Completi questi dati prima dell'emissione** ne spiega il motivo, quando manca un dato o quando DesKilo non gestisce quel caso IVA.
- **Clienti di un altro Paese.** Una postazione, un ufficio o una sala porta la Sua IVA ovunque viva il cliente, e l'app emette la fattura. Se la Sua impresa è nell'UE e applica l'IVA, un servizio generico a un'impresa di un altro Paese UE si fattura senza IVA: la deve il cliente (inversione contabile). Per questo attivi le funzioni **Luogo della prestazione per servizio** e **Verifica della partita IVA (VIES)**, lasci attiva **Inversione contabile per imprese UE**, indichi il cliente come **Professionista** e faccia verificare che la sua partita IVA sia valida in VIES.
- Si emettono fuori dall'app, con il Suo commercialista: un servizio generico a un'impresa fuori dall'UE, e ogni fattura a un cliente per cui ha impostato Lei stesso il trattamento IVA su **Inversione contabile**, **Fuori UE** o **Acquirente esente**.
- Anche una piccola impresa che non addebita l'IVA (franchise en base, Kleinunternehmer) emette qui le sue fatture: al posto dell'IVA riportano la dicitura prevista dalla legge.
- Spegnere una funzione ferma le nuove operazioni di quel tipo; non cancella nulla.
- Può restare sul percorso 2 per sempre. Molte associazioni lo fanno.

**Risultato**

Sa quale dei tre percorsi è il Suo e di quali funzioni ha bisogno.

**Vedi anche:** [La fatturazione in sintesi](help:user.money.invoicing) · [Attivare o disattivare interi processi](help:user.features.processes)

<!-- anchor: setup.money.tariff -->
### Progettare una tariffa

**Destinatari:** Proprietario · Amministratore fatturazione

Trasforma la domanda «quanto vale un posto?» in numeri che DesKilo può applicare ogni mese senza di Lei.

<p><img src="images/setup-money-bands--bands.it.jpg" width="280"></p>

**Prima di iniziare**

Tenga a mente il modello. Si legge da sinistra a destra e ogni passo alimenta il successivo:

1. Percentuale di abbonamento: un membro detiene una percentuale del mese: 25, 50, 75 o 100 %, oppure un valore che Lei consente.
2. Quota di mezze giornate: la percentuale diventa un numero di mezze giornate per il mese: i giorni di apertura, per due, per la percentuale, arrotondato per eccesso.
3. Fascia tariffaria: la percentuale rientra in una fascia, che dà la quota mensile e il prezzo di una mezza giornata in più. Una fascia copre «sopra il suo inizio, fino alla sua fine inclusa», e le fasce insieme devono coprire da 0 a 100 % senza buchi.
4. Regola di superamento: quando la quota è esaurita, ogni membro viene bloccato, addebitato al prezzo di superamento oppure invitato ad acquistare un pacchetto.
5. Pacchetti e servizi: un pacchetto di giornate vende in anticipo mezze giornate in più a un prezzo da Lei fissato; i servizi (un caffè, un armadietto, la stampa) si vendono in aggiunta.

**Passaggi**

1. Decida le percentuali da offrire in **Livelli di abbonamento** e se un proprietario può digitare un valore negoziato (vedi [Livelli di abbonamento](help:user.money.billing.levels)).
2. Imposti una riga per ogni intervallo in **Fasce tariffarie**: il suo limite superiore, la quota mensile e il prezzo di superamento (vedi [Fasce tariffarie](help:user.money.billing.fee-bands)).
3. Stabilisca il comportamento predefinito per chi esaurisce la quota: [Quando i giorni finiscono](help:user.members.overage-policy).
4. Aggiunga i [pacchetti di giornate](help:user.money.billing.packages) e i [servizi](help:user.money.services.overview) che vende.

**Da sapere**

- Se da Lei non si prenotano posti, non c'è nulla da progettare: fissi un solo [Canone mensile](help:user.money.billing.fee-bands), quanto paga un membro ogni mese.
- Il calcolo è congelato su ogni documento emesso. Cambiare un prezzo cambia il mese successivo, mai un mese già fatturato.
- Gli orari di apertura e i giorni di chiusura decidono quanti giorni di apertura ha un mese, e quindi la dimensione della quota. Li imposti per primi.
- Un membro senza abbonamento è pensato per i visitatori che acquistano carnet; non può essere a consumo.

**Vedi anche:** [Fatturazione](help:user.money.billing.fee-bands) · [L'abbonamento di un membro](help:user.members.subscription)

<!-- anchor: setup.money.example -->
### Un esempio svolto

**Destinatari:** Proprietario · Amministratore fatturazione

Segue un membro lungo un mese con le cifre di *Atelier du Marché*, così può controllare i Suoi numeri allo stesso modo.

<p><img src="images/setup-money-packages--packages.it.jpg" width="280"></p>

**Prima di iniziare**

Lo spazio dimostrativo ha tre fasce tariffarie, in euro e IVA inclusa. Le cifre sono quelle della demo, non una raccomandazione.

| Fascia | Quota mensile | Mezza giornata in più | Mezze giornate in un mese di 22 giorni di apertura |
|---|---|---|---|
| fino al 25 % | 0,00 | 15,00 | 11 |
| oltre il 25 %, fino al 50 % | 150,00 | 8,00 | 22 |
| oltre il 50 %, fino al 100 % | 250,00 | 0,00 | 44 (al 100 %) |

**Passaggi**

1. Un membro detiene il 50 %. In un mese con 22 giorni di apertura la quota è 22 × 2 × 50 / 100 = 22 mezze giornate.
2. Il 50 % rientra nella seconda fascia (oltre 25, fino a 50): la quota è 150,00, qualunque sia l'uso del membro.
3. Il membro prenota 24 mezze giornate. Due superano la quota, a 8,00 ciascuna: 16,00.
4. Il mese costa 150,00 + 16,00 = 166,00, prima di eventuali servizi. Nella demo i prezzi sono lordi: l'IVA al 20 % è compresa e la schermata la mostra sotto ogni prezzo.
5. Confronti con un pacchetto: il pacchetto da 5 giorni della demo costa 40,00 e aggiunge 10 mezze giornate (5 giorni, due mezze giornate ciascuno), cioè 4,00 a mezza giornata. Rispetto agli 8,00 di superamento conviene dalla sesta mezza giornata in più in un mese.

**Da sapere**

- Un prezzo di superamento di 0,00 significa che le mezze giornate in più non costano nulla a consumo.
- Un giorno si conta in base al tempo prenotato. Usa due mezze giornate quando ci sono prenotazioni che iniziano al mattino e al pomeriggio, o quando il tempo prenotato passa da una metà all'altra ed è più lungo della metà più lunga della giornata di lavoro; altrimenti una. Con gli orari abituali, dalle 08:30 alle 17:30 usa due mezze giornate e dalle 11:30 alle 12:30 una.
- Uno spazio già attivo quando il suo server ha ricevuto questa regola conta così dal primo giorno del mese successivo. I mesi precedenti mantengono il loro estratto conto e la loro fattura. Una prenotazione già fatta per un mese successivo resta, anche se il mese non rientra più nel piano: si può accorciare, spostare o annullare in qualsiasi momento.
- L'estratto conto che il membro vede mostra le stesse righe: quota, inclusi, usati, extra, superamento.
- I prezzi sono mostrati IVA inclusa quando l'IVA è attiva; l'imposta viene estratta da essi.
- Se Lei e un membro concordate altre condizioni, vedi la [negoziazione dei prezzi](help:setup.money.negotiation).

**Risultato**

Può prevedere il conto di un membro con tre numeri: la sua percentuale, i giorni di apertura, le prenotazioni.

**Vedi anche:** [Leggere il proprio estratto conto](help:user.money.statement) · [Quanto è costata ogni prenotazione](help:user.money.usage)

<!-- anchor: setup.money.negotiation -->
### Negoziazione dei prezzi

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole che un membro paghi condizioni diverse dalla tariffa, in modo che ne resti traccia.

**Passaggi**

1. Attivi la funzione di negoziazione dei prezzi in [Funzionalità](help:user.features.switch).
2. Proponga le condizioni nella pagina del membro: una quota mensile diversa, una tariffa di superamento, uno sconto sui supplementi, prezzi unitari o una percentuale di occupazione (vedi [Negoziazione dei prezzi](help:user.members.negotiation)).
3. Lasci che sia la regola di convalida per le negoziazioni di prezzo a decidere chi la conferma.

**Da sapere**

- La tariffa resta quella predefinita; un prezzo negoziato appartiene a un solo membro.
- Lo vedono il membro, i proprietari e le persone autorizzate a consultare gli accordi commerciali, e ogni lettura viene registrata.
- Definisca la Sua politica prima di aprire: un'eccezione concessa in silenzio diventa il prezzo che tutti chiedono.

**Vedi anche:** [I Suoi prezzi negoziati](help:user.money.negotiation)

<!-- anchor: setup.money.pay -->
### Come i membri Le pagano

**Destinatari:** Proprietario · Amministratore fatturazione

Sceglie dove va il denaro di un membro e quanto lavoro DesKilo svolge al Suo posto.

<p><img src="images/setup-money-payment-instructions.it.jpg" width="280"></p>

**Passaggi**

1. Cominci dalla via gratuita: compili le [istruzioni di pagamento](help:user.money.payments.methods): il Suo IBAN e i dati bancari, e quello tra PayPal.me, Wero, Lydia o Wise che accetta, più un suggerimento per la causale. Un IBAN, un BIC, un QR-IBAN o un codice bancario digitato male viene rifiutato sotto il suo campo, con ciò che non va, prima di salvare.
2. I membri vedono questi dati su un estratto conto non pagato. Quando un pagamento arriva sul Suo conto, Lei o un amministratore di fatturazione lo [registra](help:user.money.payments.record).
3. Solo se vuole che i membri paghino dentro l'app, colleghi un fornitore in [Pagamenti online](help:user.money.payments.provider): PayPal, Stripe o Mollie. Servono la funzione **Pagamenti online** e un Suo conto presso il fornitore.

**Da sapere**

- DesKilo registra i pagamenti; con la via manuale non sposta mai denaro.
- Un fornitore applica le proprie commissioni e riceve le chiavi del Suo conto (la scheda delle credenziali spiega come vengono inserite).
- Con **Pagamenti online** spento, un nuovo pagamento online viene rifiutato; uno già aperto può ancora concludersi.
- Uno spazio creato da un modello non porta con sé i dati di pagamento: li inserisca in ogni spazio. Un'esportazione della configurazione li include.

**Vedi anche:** [Pagare ciò che si deve](help:user.money.payments) · [Credenziali del fornitore](help:user.money.payments.credentials)

<!-- anchor: setup.money.identity -->
### La Sua identità legale e che cosa chiedere al commercialista

**Destinatari:** Proprietario

Dice a DesKilo chi vende, così che ogni fattura La indichi correttamente. È la parte da concordare con un professionista.

<p><img src="images/setup-money-legal--top.it.jpg" width="280"></p>

**Prima di iniziare**

La schermata è [Identità legale e fatturazione elettronica](app:/legal-identity). Tenga pronti:

- il tipo di organizzazione: un'impresa oppure un'associazione senza scopo di lucro;
- la Sua risposta a **Addebita l’IVA?**: **La nostra attività è fuori campo IVA (associazione, ente pubblico)**, **Siamo sotto il limite delle piccole imprese** oppure **Addebitiamo l’IVA**. DesKilo emette fatture in tutti e tre i casi;
- il numero di registrazione e, se ne ha uno, il numero di partita IVA;
- il Suo indirizzo postale, come figura nella registrazione;
- il motivo per cui non viene applicata l'IVA, se non ne applica: l'app propone la frase e Lei può indicarne un'altra.

> **Attenzione** Scegliere il regime è una decisione fiscale, non un'impostazione del software. Un'associazione senza attività commerciale è normalmente fuori campo IVA, e la schermata Le segnala se sceglie «esente» per una di esse. Confermi la scelta prima di emettere la prima fattura.

**Passaggi**

1. Apra [Identità legale e fatturazione elettronica](app:/legal-identity) e proceda dall'alto: prima la risposta a **Addebita l’IVA?**, poi gli identificativi, l'indirizzo e le **Menzioni di fatturazione**.
2. Compili le condizioni di pagamento, le menzioni sui ritardi di pagamento e le altre menzioni richieste dal Suo paese (vedi [La Sua identità legale](help:user.money.legal.identity)).
3. Tocchi **Salva**, poi legga una volta il modello di fattura insieme al commercialista (vedi [Il modello PDF della fattura](help:user.money.reports.invoice-template)).

> **Consiglio** Domande da portare al commercialista:
>
> 1. A quale tipo di organizzazione e a quale regime IVA appartengo?
> 2. Quali sono il mio numero di registrazione e la mia partita IVA, e come si scrivono?
> 3. Se non applico l'IVA, quale formulazione di legge lo giustifica?
> 4. Quali menzioni devono comparire sulle mie fatture (termine di pagamento, penale per ritardato pagamento, indennità di recupero, sconto per pagamento anticipato, assicurazione)?
> 5. Come vanno numerate le fatture, e il numero riparte ogni anno o ogni mese?
> 6. Quando diventa esigibile l'IVA sui miei servizi secondo la regola del mio Paese (incasso, mese della prestazione, fattura), e devo optare per un'altra base, come l'IVA per cassa?
> 7. Devo inviare fatture elettroniche a una piattaforma pubblica, e a quale?
> 8. Mi servono dichiarazioni IVA periodiche, e con quale frequenza?

**Da sapere**

- Le fatture già emesse conservano l'identità con cui sono state firmate; una modifica vale per le successive.
- Solo un proprietario o un comproprietario attivo può aprire questa schermata, e la funzione **Fatture** deve essere attiva.
- Uno spazio creato da un modello non porta con sé la Sua identità: la inserisca di nuovo. Un trasferimento tra i due lati di una coppia la include.
- Può cambiare la risposta in seguito: la partita IVA e il numero di registrazione restano entrambi conservati.
- Se l'impresa non ha ancora nessuna aliquota IVA, salvando la risposta si aggiungono le aliquote abituali del Suo paese, anche se non addebita l'IVA: Lei acquista comunque con IVA.
- La prima fattura attende la risposta alla domanda. Quando a una fattura, a un mese o a un preventivo manca un Suo dato, **Inserirlo ora** apre **Che cosa devono indicare le Sue fatture**. Viene chiesto solo ciò che manca: l'indirizzo, la risposta sull'IVA o un numero. Tocchi **Salva** e tornerà al Suo documento.
- Chi non può modificare le impostazioni dell'impresa legge che cosa manca e chi può inserirlo.

**Vedi anche:** [Regime IVA](help:user.money.vat.regime) · [La piattaforma di fatturazione elettronica](help:user.money.einvoice.overview) · [Tipo di organizzazione](help:user.money.legal.seller-kind)

<!-- anchor: setup.money.einvoice-receive -->
### Ricevere fatture elettroniche dai Suoi fornitori (Francia)

**Destinatari:** Proprietario

Da settembre 2026 un'azienda in Francia deve poter ricevere fatture elettroniche. Sceglie una piattaforma una sola volta, e le fatture arrivano da sole in DesKilo.

<p><img src="images/setup-money-einvoice-receive--f.it.jpg" width="280"></p>

**Prima di iniziare**

Tenga pronti:

- un conto della Sua azienda presso una piattaforma francese, con **ID client** e **Segreto client**;
- il Suo **Numero di registrazione** nella Sua [identità legale](app:/legal-identity): dice se una fattura è indirizzata a Lei.

**Passaggi**

1. Attivi **Recapito delle fatture al cliente** in [Funzionalità](app:/features).
2. Apra [Piattaforma di fatturazione elettronica](app:/einvoice-config), colleghi la Sua piattaforma e tocchi **Controlla la connessione** (veda [Ricevere le fatture elettroniche dei Suoi fornitori](help:user.money.einvoice.receive)).
3. Verifichi che **Ricevi le fatture dei fornitori** sia attivo. Un'ora dopo, la riga sotto dice quando è stata interrogata la piattaforma l'ultima volta.
4. Decida chi guarda le fatture che arrivano: quella persona ha bisogno dei permessi **Approvare le spese** e **Consultare le finanze dello spazio**.

**Da sapere**

- Ricevere non dipende dall'inviare: può ricevere fatture elettroniche prima di inviare la prima.
- Un conto di prova serve per provare: da lì non arrivano fatture vere.
- La ricezione funziona non appena il server della Sua azienda ha questa funzione.

**Vedi anche:** [Fatture elettroniche ricevute](help:user.money.einvoice.received) · [Ricevere le fatture elettroniche dei Suoi fornitori](help:user.money.einvoice.receive)

<!-- anchor: setup.money.invoicing -->
### Fatturare a mano o in automatico

**Destinatari:** Proprietario · Amministratore fatturazione

Decide se una persona preme i pulsanti ogni mese o se ci pensa DesKilo.


**Passaggi**

1. Per un primo mese lavori a mano: apra [Fatturazione](app:/invoices), legga **Da emettere** ed emetta la fattura di un membro (vedi [Emettere una fattura](help:user.invoicing.new-invoice)).
2. Per la routine usi l'[assistente di chiusura mensile](help:user.invoicing.wizard): percorre **Revisione**, **Emetti**, **Invia**, **Sollecita**, **Pagamenti**, **Abbina**, **Chiudi** e **Riepilogo**.
3. Per automatizzare, attivi **Fatture di abbonamento** e **Fatture di fine mese** in [Funzionalità](help:user.features.switch), poi imposti i giorni nel [Calendario delle fatture](help:user.money.billing.schedule).

**Da sapere**

- Ogni mese esistono due documenti: la quota di abbonamento, emessa prima del mese, e ciò che il mese è costato davvero, emesso dopo. Una fattura può essere datata alcuni giorni in anticipo (tre per impostazione predefinita, regolabili nel calendario delle fatture), per cui una datata 29 agosto può riguardare settembre.
- Sul server, un'esecuzione giornaliera emette entrambe quando il database dell'installazione ha lo scheduler attivo; se non ne è sicuro, lo chieda all'operatore.
- Ogni tipo di fattura (abbonamento, fine mese) può essere emesso una sola volta per membro e per mese. Le fatture non si possono modificare né eliminare; una fattura sbagliata viene contrassegnata come errata e sostituita.
- Per impostazione predefinita emettono le fatture il proprietario e i comproprietari. **Gli admin emettono fatture** estende questa facoltà agli amministratori.

**Vedi anche:** [La schermata Fatturazione](help:user.invoicing.hub) · [Seguire una fattura](help:user.invoicing.open)

<!-- anchor: setup.money.reminders -->
### Solleciti di pagamento

**Destinatari:** Proprietario · Amministratore fatturazione

Decide quando un pagamento è in ritardo e chi si occupa di sollecitare.

<p><img src="images/setup-money-reminders.it.jpg" width="280"></p>

**Passaggi**

1. Attivi **Solleciti di pagamento** in [Funzionalità](help:user.features.switch). Si trova sotto **Fatture**.
2. Imposti il numero di livelli e i tempi nelle [Regole di sollecito](help:user.money.reminders.rules): giorni per pagare prima del primo sollecito, giorni tra un sollecito e l'altro.
3. Decida se i solleciti partono da soli: attivi **Solleciti automatici** nella stessa finestra (vedi [Solleciti automatici](help:user.money.reminders.automatic)); deve essere attiva anche la funzione **Solleciti di pagamento automatici**.

**Da sapere**

- Il tempo prima del primo sollecito vale anche come Suo termine di pagamento. Lo imposti con i [Termini di pagamento](help:user.money.legal.payment-terms).
- I solleciti automatici girano una volta al giorno sul server quando il database ha lo scheduler attivo. Girano anche quando chi può emettere fatture (un proprietario, un comproprietario o un amministratore, se **Gli admin emettono fatture** è attivo) apre Finanze: così anche uno spazio senza scheduler li riceve, nei giorni in cui qualcuno guarda. Lo dicono anche l'interruttore e la descrizione della funzionalità; l'operatore del Suo server sa quale vale.
- La funzione **Solleciti di pagamento** rende disponibili soltanto le regole. Un sollecito parte da solo solo se **Solleciti automatici** è attivo nelle regole di sollecito, e questo resta spento finché non lo sceglie Lei.
- Saltano una fattura con un pagamento in sospeso o in attesa, e una fattura senza termine di pagamento registrato.
- Il membro riceve un avviso nel suo flusso e, se le notifiche push sono configurate, una notifica generica; vedi [Informare le persone](help:setup.notify.overview).

**Vedi anche:** [Termini di pagamento](help:user.money.legal.payment-terms)

<!-- anchor: setup.money.vat -->
### L'IVA in breve

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole sapere che cosa l'IVA Le chiederà prima di attivarla.

<p><img src="images/setup-money-vat--rates.it.jpg" width="280"></p>

**Passaggi**

1. Solo se è soggetto a IVA, attivi **Gestione IVA** in [Funzionalità](help:user.features.switch).
2. Imposti le aliquote in [IVA](app:/vat): **Usa le aliquote consuete** per il Suo paese, poi ne contrassegni esattamente una come predefinita (vedi [Impostare le aliquote](help:user.money.vat.rates)).
3. Assegni a ogni aliquota il suo gruppo e, dove serve, un motivo di esenzione (vedi [Gruppi IVA](help:user.money.vat.groups)).
4. Quando la legge cambia un'aliquota, usi **Modifica per legge** così che le fatture precedenti mantengano la loro aliquota (vedi [Modificare un'aliquota per legge](help:user.money.vat.change-by-law)).
5. Se deve presentare dichiarazioni, attivi **Dichiarazioni IVA** e prepari ogni periodo in [Dichiarazione IVA](help:user.money.vat.declaration).

**Da sapere**

- Viene fornito un catalogo di aliquote per gli Stati membri dell'UE, la Svizzera, la Norvegia e il Canada. Tenerlo aggiornato quando un governo cambia un'aliquota spetta a Lei.
- Se è registrato senza un'aliquota predefinita in vigore, il server rifiuta di emettere. La descrizione di **Gestione IVA** e l'avviso nella schermata dell'identità legale lo dicono.
- Il server calcola ogni dichiarazione dalle Sue fatture, dagli incassi e dall'esigibilità. La presenti Lei stesso all'amministrazione finanziaria, poi la segni come presentata con il riferimento della ricevuta: l'app non trasmette nulla.
- Scelga la periodicità in **Periodicità della dichiarazione IVA** nell'identità legale. Un periodo presentato è bloccato: ciò che vi cambia in seguito è dichiarato come rettifica nella dichiarazione successiva.
- Il giornale delle dichiarazioni ha una propria serie di numerazione.
- Sull'aliquota IVA, un'aliquota dello 0 % dice se è **Aliquota zero**, **Esente** o **Fuori campo IVA**; un'aliquota esente o fuori campo sceglie il suo **Motivo dell'esenzione** da un elenco; ogni servizio sceglie una delle aliquote, e due aliquote non hanno mai lo stesso nome.

**Vedi anche:** [Regime IVA](help:user.money.vat.regime) · [Quando l'IVA diventa esigibile](help:user.money.vat.due)

<!-- anchor: setup.money.till-second-person -->
### Una seconda persona alla cassa

**Destinatari:** Proprietario

Lei decide quando il denaro esce dalla cassa, o vi manca, solo con un secondo paio d'occhi.

**Passaggi**

1. Apra le impostazioni e cerchi **Seconda persona**.
2. Scelga **Mai**, **Sempre** oppure **Oltre il limite** per **Seconda persona per un rimborso** e per **Seconda persona per una differenza di cassa**.
3. Per **Oltre il limite**, inserisca **Limite di rimborso senza seconda persona** e **Limite di differenza di cassa senza seconda persona**, in centesimi.
4. Dia il PIN e il diritto ad almeno due persone: chi può registrare pagamenti in uscita approva un rimborso, chi può vedere le finanze approva una differenza.

**Da sapere**

- Entrambi sono su **Mai** finché non sceglie altro: la cassa funziona allora come prima.
- Un importo pari al limite non richiede nessuno.
- Il pagamento di una fattura restituito alla cassa conta come un rimborso.
- Il contante prelevato a mano non ne fa parte: ha un limite proprio, **Prelievo massimo senza autorizzazione**.
- Se una sola persona ha il diritto, prosegue da sola, e ogni caso compare nel registro delle attività e nella traccia di controllo.
- Alla cassa: [Differenza di conteggio](help:user.money.till-drawer.difference)

<!-- anchor: setup.money.permanent -->
### Ciò che non si può annullare

**Destinatari:** Proprietario

Vuole sapere, prima della prima fattura, che cosa non potrà più cambiare in seguito.

<p><img src="images/setup-money-numbering.it.jpg" width="280"></p>

> **Attenzione** Dalla prima fattura emessa, le voci qui sotto sono definitive. Le decida prima con il Suo commercialista.

| Decisione | Che cosa diventa definitivo | Quando |
|---|---|---|
| Una fattura emessa | È firmata e immodificabile: importi, parti, ripartizione dell'IVA e calcolo tariffario restano come stampati. Una correzione è un annullamento, una nota di credito o un rimborso, ciascuno un nuovo documento. | All'emissione |
| Numero di fattura | I numeri sono senza interruzioni e vengono assegnati nel database al momento dell'emissione. Il numero successivo può essere alzato, mai abbassato. Un cambio di formato vale da quel momento. Un azzeramento non può essere più frequente della data stampata nel numero. | Alla prima emissione |
| Un mese fatturato | Un mese con una fattura per un membro è chiuso per quel membro. I giorni di chiusura e le importazioni dei giorni festivi saltano questi mesi e li nominano. | Alla prima fattura del mese |
| Aliquote IVA | Le aliquote sono versionate per data, mai modificate. Una dichiarazione IVA presentata non viene mai ricalcolata. | Al primo utilizzo |
| Valuta e paese | Gli importi sono memorizzati in unità minime intere, senza conversione. Quando lo spazio ha emesso un documento o registrato denaro, il server rifiuta di cambiare l'uno o l'altra. | Al primo documento o pagamento |

**Passaggi**

1. Apra [Serie di numerazione](app:/settings/number-sequences) e imposti prefisso, suffisso, parte della data, cifre e azzeramento per ogni giornale (fatture, note di credito, dichiarazioni IVA, membri, pagamenti e, quando l'azienda li emette, preventivi e ordini clienti). La schermata richiede la funzione **Serie di numerazione**.
2. Mostri il risultato al commercialista prima della prima fattura.
3. Scelga paese, valuta e fuso orario nelle [Impostazioni dello spazio](help:user.workspace.settings.country) prima che qualcuno prenoti.

**Da sapere**

- Un preventivo e un ordine cliente prendono il numero dalla propria serie (QUO-, ORD- per impostazione) al momento della creazione: una bozza lo mostra già, e l'invio o la conferma lo mantengono. Le due serie compaiono finché **Preventivi ai clienti** e **Ordini clienti** sono attivi.
- I numeri non si sprecano: un documento la cui emissione fallisce non ne consuma alcuno.
- I due stati di uno spazio, prova e reale, esistono perché nulla di tutto questo venga provato per davvero; vedi [una prova sicura](help:setup.money.dry-run).
- Il riferimento di pagamento di una fattura è formato dalle lettere e cifre del suo numero, al massimo 21, ed è fissato all'emissione: è stampato sulla fattura, il membro lo vede in Le mie finanze e la riconciliazione bancaria lo legge. Quando prefisso e suffisso non gli lasciano spazio, la serie delle fatture lo dice sotto la sua anteprima.

**Vedi anche:** [Il registro fatture](help:user.invoicing.register) · [Valuta e fuso orario](help:user.workspace.settings.currency-timezone)

<!-- anchor: setup.money.dry-run -->
### Una prova sicura in uno spazio di prova

**Destinatari:** Proprietario

Prova una volta l'intera routine economica, senza nulla di reale in gioco.

**Passaggi**

1. Crei o apra uno spazio di prova (**Uno spazio di prova**, oppure il lato di prova di una coppia collegata); vedi [Spazio di prova](help:user.advanced.test-space) e [Ambienti](help:user.advanced.environments).
2. Inserisca l'identità legale, le aliquote, la tariffa e le istruzioni di pagamento come intende gestirle.
3. Inviti due o tre persone a prenotare qualche giorno; aggiunga un servizio per una di loro.
4. Esegua l'[assistente di chiusura mensile](help:user.invoicing.wizard) dall'inizio alla fine e legga il PDF della fattura.
5. Registri un pagamento, lasci scadere un sollecito e legga l'estratto conto come membro.
6. Mostri i PDF e l'esportazione contabile al commercialista.

**Da sapere**

- Uno spazio di prova mette una filigrana su ogni documento e dichiara di essere una prova; nulla è dovuto.
- Dichiarare reale uno spazio toglie la filigrana; le fatture già emesse conservano la propria.
- La coppia può trasferire la configurazione da un lato all'altro, ma le credenziali non viaggiano.

**Risultato**

Un primo mese già visto e un elenco di domande risolte prima che costino qualcosa.

**Vedi anche:** [I due ambienti](help:user.advanced.environments) · [Esportazioni contabili](help:user.invoicing.accounting-export)

<!-- anchor: setup.money.real-month -->
### Un mese reale, dal primo all'ultimo giorno

**Destinatari:** Proprietario · Amministratore fatturazione

Lei gestisce la Sua attività con DesKilo per un mese intero e vuole sapere che cosa fare in quale giorno. Non serve conoscere la contabilità. Che cosa deve fare la Sua attività glielo dice il commercialista.

Le pagine per la banca, gli acquisti e il magazzino ci sono quando le loro funzioni sono attive: vedi [Funzionalità](help:user.features.switch). Provi prima il mese in uno spazio di prova, come in [una prova sicura](help:setup.money.dry-run).

<!-- anchor: setup.money.real-month.before -->
#### Prima del primo giorno

Una fattura non cambia più una volta emessa. Perciò queste cose vengono prima:

1. Inserisca l'indirizzo e la partita IVA della Sua attività in [Identità legale e fatturazione elettronica](app:/legal-identity).
2. Se applica l'IVA, prepari le Sue aliquote: vedi [Impostare le aliquote](help:user.money.vat.rates).
3. Apra i Suoi articoli uno per uno e guardi l'aliquota IVA di ciascuno. Un nuovo articolo comincia con l'aliquota dell'ultimo articolo creato. Se era un libro con un'aliquota ridotta, anche la tazza creata dopo comincia con l'aliquota ridotta.
4. Aggiunga il Suo conto bancario: vedi [Conti bancari](help:user.money.bank.accounts).
5. Guardi il **Prossimo numero** delle Sue fatture in [Serie di numerazione](app:/settings/number-sequences). La pagina non ha un campo per un altro numero iniziale. Se prima faceva le fatture con un altro programma, inserisca un **Prefisso** che lì non ha mai usato. Così nessun numero esiste due volte.
6. Se tiene la contabilità qui: indichi la forma giuridica e il numero di registrazione in [Identità legale e fatturazione elettronica](app:/legal-identity), perché il file contabile ha bisogno di entrambi. Poi apra [Contabilità](app:/money/accounting/chart), aggiunga un conto per le spese della Sua banca (627000 in Francia) e lo scelga per **Spese bancarie** in **Tipi di scrittura**. Senza, si trovano fra tutti gli altri costi.

<!-- anchor: setup.money.real-month.day -->
#### Ogni giorno

- *Vende qualcosa.* Faccia la fattura lo stesso giorno. Per la merce, scelga l'articolo sotto **Venduto dalle scorte**: esce così dal magazzino con la fattura. Vedi [Una fattura cliente senza mese](help:user.money.invoices.standalone).
- *Un cliente paga con la carta* e il Suo fornitore di pagamenti non è collegato a DesKilo. Lasci aperta la fattura finché il denaro del fornitore non è sul Suo estratto conto. Lì salda la fattura e registra la commissione del fornitore in un solo passaggio. Se prima tocca **Pagamento ricevuto** sulla fattura, la commissione non viene registrata con essa.
- *Arriva della merce.* Registri la consegna sul suo ordine, poi la fattura del fornitore. Vedi [Registrare una consegna](help:user.money.purchases.delivery).
- *Torna della merce.* Apra la fattura, tocchi **Altro**, poi **Emetta una nota di credito**, e indichi dove va la merce. Vedi [Note di credito](help:user.money.invoices.credit-note).

<!-- anchor: setup.money.real-month.week -->
#### Ogni settimana

1. Scarichi dalla Sua banca il file con i movimenti. Apra [Estratti conto](app:/money/bank) e tocchi **Importa un estratto**.
2. Scorra i movimenti finché ognuno non ha il suo posto. Il denaro in entrata paga una fattura aperta, quello in uscita la fattura di un fornitore. Tutto il resto è sotto **Non è una fattura**, per esempio le spese bancarie. Vedi [Assegnare i movimenti bancari](help:user.money.bank.lines). Anche il denaro proprio versato o prelevato è lì: vedere [Denaro proprio versato o prelevato](help:user.money.bank.own).
3. Se un fornitore di pagamenti ha trattenuto la sua commissione, scelga le fatture che quel denaro paga. Poi spunti la riga che indica la commissione, per esempio **La banca ha trattenuto una commissione di 2,59 €**.
4. Se non sa che cosa sia un movimento, lo metta da parte come **Da chiarire** e si informi.
5. Apra [Fatturazione](app:/invoices) e guardi **Aperte**. Solleciti chi è in ritardo: vedi [Condividere i solleciti](help:user.invoicing.reminders).
6. Guardi **Da pagare** in [Acquisti](app:/money/purchases) e paghi presso la Sua banca ciò che è in scadenza. Il pagamento compare sul Suo prossimo estratto conto, e lì lo assegna alla fattura.

> **Attenzione** Un movimento messo da parte non è nei libri. Vale per ogni tipo, anche per **Privato**. Il commercialista deve saperlo.

<!-- anchor: setup.money.real-month.end -->
#### Alla fine del mese

1. Importi l'ultimo estratto conto. Il **Saldo finale** che DesKilo mostra prima dell'importazione deve essere quello indicato dalla Sua banca.
2. Legga che cosa Le devono ancora i clienti e che cosa Lei deve ancora ai fornitori. Confronti entrambi con le Sue carte.
3. Conti il magazzino e lo confronti con [il valore del magazzino](help:user.money.stock.value). Se una cifra è sbagliata, la corregga con un conteggio: vedi [Resi, correzioni e conteggi](help:user.money.stock.reversals).
4. Faccia controllare il mese a DesKilo: vedi [Il periodo quadra?](help:user.money.accounting.period-check).
5. Apra [Dichiarazione IVA](app:/vat-declarations), scelga il mese e tocchi **Prepara**. Legga l'IVA sulle vendite, l'IVA da detrarre e l'importo da pagare, e li confronti con le Sue fatture e con quelle dei fornitori. DesKilo non invia nulla all'amministrazione fiscale.
6. Apra [Contabilità](app:/money/accounting/chart), vada a **Registri ed esportazione** e crei il file contabile. Contiene l'anno fino a oggi, non solo il mese. La prima volta la pagina Le pone alcune domande: vedi [La contabilità](help:user.invoicing.chart-of-accounts).

*Solo in Francia:* il file contabile si chiama FEC. L'IVA sui beni conta nel giorno della consegna, quella sui servizi nel giorno in cui il cliente paga, salvo che Lei abbia scelto diversamente. Perciò l'IVA di un mese può differire da quella delle sue fatture: vedi [Beni e servizi in Francia](help:user.money.vat.due-goods).

<!-- anchor: setup.money.real-month.accountant -->
#### Che cosa riceve il commercialista

- Il file contabile.
- Le Sue fatture e quelle dei fornitori. Una fattura di un fornitore inserita a mano contiene le cifre e non la carta: consegni anche la carta o il PDF.
- Gli estratti conto: **Scarica il file originale** si trova accanto a ciascuno.
- L'elenco dei movimenti messi da parte. È nel **Rapporto di riconciliazione bancaria**, che apre da ogni estratto conto.

Una cosa DesKilo non la registra e la fa il commercialista: le commissioni trattenute da un fornitore di pagamenti, quando ha messo da parte il suo versamento.

Chieda al commercialista ogni quanto desidera ricevere tutto questo e se manca qualcosa.

<!-- anchor: setup.money.real-month.back -->
#### Se torna al sistema precedente

1. Scelga l'ultimo giorno con DesKilo, meglio l'ultimo giorno di un mese. Il sistema precedente riprende dal giorno dopo. Chieda al commercialista se quel giorno va bene.
2. Disattivi ciò che parte da solo: **Emetti automaticamente** nel [Calendario di fatturazione](help:user.money.billing.schedule) e [Solleciti automatici](help:user.money.reminders.automatic).
3. Concluda il mese come descritto sopra, con il file contabile.
4. Nel [Registro fatture](app:/invoice-register), tocchi **Esportazione contabile** e salvi l'**Archivio dell'esercizio (zip)**. Contiene le Sue fatture in PDF, il loro elenco e i rapporti sui Suoi estratti conto.
5. Salvi gli altri dati con **Esporta i dati (Excel)**: vedi [Esportare i dati](help:user.workspace.export.excel). Le fatture dei fornitori inserite a mano ci sono con le loro cifre. Scarichi anche i file della banca.
6. Inserisca nel sistema precedente ciò che i clienti Le devono ancora e ciò che Lei deve ancora, ogni importo con il numero che ha già.

Le fatture emesse restano in DesKilo e conservano il loro numero. Non le rifaccia nel sistema precedente: il cliente avrebbe due fatture per una sola vendita. Se una è sbagliata, la corregga in DesKilo con una nota di credito.

> **Attenzione** L'archivio dell'esercizio e il file contabile contengono un solo anno: l'ultimo con una fattura o una vendita in cassa. Salvi entrambi prima della prima fattura di un nuovo anno.

**Vedi anche:** [Che cosa consegna al commercialista](help:setup.reports.accountant) · [Ciò che non si può annullare](help:setup.money.permanent) · [Esportazioni contabili](help:user.invoicing.accounting-export)
