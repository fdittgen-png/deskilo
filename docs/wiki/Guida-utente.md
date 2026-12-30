# Guida utente

**DesKilo — il tuo spazio, insieme.** *Altre lingue: [English](User-Guide) · [Français](Guide-utilisateur) · [Deutsch](Benutzerhandbuch) · [Español](Guia-de-usuario).*

<!-- anchor: user.guide.about -->
## Imprese indipendenti, persone connesse

DesKilo è un ERP configurabile per freelance, negozi alimentari, attività commerciali, studi di yoga e fitness, scuole di lingue, coworking, noleggi, parcheggi e piccole organizzazioni con sedi in diversi Paesi. Uno spazio di lavoro rappresenta un'impresa, con sedi e risorse facoltative. Lo spazio personale Me collega le attività tra imprese senza unificarne dati o autorizzazioni. Secondo la configurazione, le imprese gestiscono corsi, prenotazioni, acquisti, scorte, vendite alla cassa e finanze.

- **Sapere dove sedersi.** Una pianta viva degli spazi, prenotazioni per mezze giornate o per ore, check-in e check-out, un calendario condiviso.
- **Sapere quanto si deve.** Un conto onesto per ogni membro: quota, giorni in più, spese comuni, pagamenti, estratti e fatture — le stesse cifre per il membro e per chi gestisce lo spazio.
- **Farlo a modo vostro.** Ruoli, approvazioni, orari, prezzi, termini e colori li decidete voi, in poche schermate, senza una piattaforma di proprietari in mezzo.
- **Far parte di una rete.** Un solo account personale vi segue in ogni spazio a cui aderite; gli spazi che vogliono essere trovati pubblicano una pagina e le persone possono scriversi in privato.

DesKilo è software libero (AGPL-3.0). Funziona su telefono, tablet, computer e nel browser, parla italiano, inglese, francese, tedesco e spagnolo e mantiene portabili i dati della vostra comunità: usate il servizio ospitato oppure fate girare voi il backend.

<!-- anchor: user.guide.start-your-own -->
## Create il vostro spazio

Per cominciare non servono un edificio, un business plan o un team informatico. Qualche scrivania in un retrobottega, la sala riunioni di un’associazione, due piani sopra un caffè: dove le persone si ritrovano per lavorare, DesKilo offre una pianta da prenotare, regole scelte insieme e un conto che nessuno deve più tenere in un foglio di calcolo.

In una ventina di minuti potete avere uno spazio a cui ci si può unire: un nome, una pianta, gli orari e qualcuno che dica di sì. Il denaro, le fatture, un chiosco all’ingresso e un aspetto tutto vostro verranno dopo — quando vorrete, nell’ordine che preferite. Provate prima tutto nello spazio dimostrativo, che non appartiene a nessuno e non costa nulla, poi seguite la [Guida di avvio](Guida-di-avvio#come-usare-questa-guida) dal primo passo alla prima prenotazione.

> **Consiglio** Aprite la demo, passate dalla proprietaria a un amministratore e a un membro, e prenotate una scrivania. Dieci minuti lì vi diranno più di qualsiasi descrizione.

<!-- anchor: user.guide.join -->
## Unitevi al progetto

DesKilo nasce in modo aperto, da una piccola comunità, e c’è posto anche per voi:

- **Provatelo e diteci.** Installate l’app (la versione web non richiede nulla; il test chiuso Android e la beta iPhone su TestFlight sono aperti ai tester) e raccontateci cosa vi sorprende.
- **Condividete ciò che sapete.** Gestire uno spazio di coworking insegna cose che nessuno sviluppatore conosce. Diteci di cosa ha bisogno la vostra comunità e cosa vi ha ostacolato.
- **Traducete e migliorate le guide.** Questa guida e la Guida di avvio sono file di testo in cinque lingue, con schermate che un solo comando rifà; una correzione è una piccola modifica.
- **Costruite.** Il codice, la roadmap e le segnalazioni aperte sono pubblici, con le convenzioni che servono a chi arriva.
- **Ospitate.** Fate girare il vostro backend per la vostra comunità, oppure chiedete di usare il deployment di riferimento.

[Il progetto su GitHub](https://github.com/fdittgen-png/deskilo) · [Aprire l’app web](https://fdittgen-png.github.io/deskilo/) · [Test chiuso Android](https://play.google.com/apps/testing/de.deskilo.app) · [Beta iPhone](https://testflight.apple.com/join/RgFX9zBe)

<!-- anchor: user.guide.how-to-read -->
## Come usare questa guida

**Destinatari:** Tutti

Ogni sezione risponde a una domanda — *«come faccio a…?»* — e comincia dalle persone a cui è rivolta, così puoi saltare ciò che non ti riguarda. Gli screenshot provengono dallo spazio dimostrativo, *Atelier du Marché*, le cui persone e cifre sono inventate.

*Scegli il tuo percorso*

| Sei… | Parti da qui |
|---|---|
| Nuovo su DesKilo | [Primi passi](#primi-passi) |
| Un membro che prenota posti | [Prenotare](#prenota) · [Denaro](#finanze) |
| Un amministratore | [Collaborare](#collaborare-membri-richieste-messaggi-e-la-rete-più-ampia) · [Membri e piani](#membri-piani-e-fatturazione) |
| Un proprietario che configura il suo spazio | [Il tuo spazio](#il-suo-spazio-configurato-da-lei-impostazioni-dello-spazio) · [Fatturazione](#membri-piani-e-fatturazione) · [Imposte e fatture](#imposte-fatturazione-e-contabilità) |
| Chi gestisce un’installazione | [Avanzato](#avanzate) |

**Da sapere**

- Nell’app, ogni `?` accanto a un campo apre questa guida proprio in quel punto.
- La riga «Destinatari» indica il gruppo più ristretto interessato: *Membro*, *Amministratore*, *Proprietario*, *Comproprietario*, *Amministratore fatturazione* oppure *Operatore*. Ciò che vedi nell’app dipende dal tuo ruolo e dalle funzioni attivate dal proprietario.
- Il testo blu è un link: a un’altra sezione o alla schermata stessa.

<!-- anchor: user.start.overview -->
## Primi passi

DesKilo è il luogo in cui una comunità che condivide uno spazio di lavoro prenota i propri posti, gestisce le adesioni e salda ciò che deve. Questo capitolo la accompagna dal primo avvio fino a uno spazio in cui può lavorare.

In questo capitolo:
- [Che cos'è DesKilo e chi fa cosa](#che-cosè-deskilo-e-chi-fa-cosa)
- [Creare un account o accedere](#creare-un-account-o-accedere)
- [Reimpostare una password dimenticata](#reimpostare-una-password-dimenticata)
- [Esplorare lo spazio dimostrativo](#esplorare-lo-spazio-dimostrativo)
- [Aderire a uno spazio](#aderire-a-uno-spazio)
- [Creare uno spazio](#creare-uno-spazio)
- [Trovare uno spazio](#trovare-uno-spazio)
- [Io: la sua giornata e i suoi posti](#io-la-sua-giornata-e-i-suoi-posti)
- [Tenere in ordine i propri posti](#tenere-in-ordine-i-propri-posti)
- [Profili: un account, più spazi](#profili-un-account-più-spazi)
- [Orientarsi nell'app](#orientarsi-nellapp)
- [La scheda Primi passi e i suggerimenti](#la-scheda-primi-passi-e-i-suggerimenti)
- [Configurare un'attività con la configurazione guidata dell'app](#configurare-unattività-con-la-configurazione-guidata-dellapp)

<!-- anchor: user.start.what-is -->
### Che cos'è DesKilo e chi fa cosa

**Destinatari:** Tutti

Vuole sapere a cosa serve l'app e che cosa può farci. DesKilo risponde a tre domande di tutti i giorni in uno spazio condiviso: dove posso lavorare, che cosa devo e chi deve approvare. Attorno agli spazi c'è **Io**, il suo account personale, che la segue in ogni spazio a cui appartiene.

[Simulazione in inglese](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=it-overview) · Esplora Willow Yoga. Seleziona Sam per vedere il calendario personale e poi Willow Yoga per scoprire cosa gestisce il centro.

<p><img src="images/user-roles-matrix.it.b8fa17aa9.jpg" width="280"></p>

All'interno di uno spazio, ciò che può fare dipende dal suo ruolo. I ruoli si sommano: tutti sono membri, gli altri ruoli si aggiungono a questo.

| Ruolo | A cosa serve |
|---|---|
| Membro | Prenotare posti, registrare ingresso e uscita, scrivere messaggi, seguire i propri conti. |
| Amministratore | Tutto ciò che fa un membro, più agire per conto degli altri membri e approvare richieste, nei limiti stabiliti dal proprietario. |
| Proprietario | Tutto: la piantina, i prezzi, i ruoli e le impostazioni dello spazio. Uno spazio ha sempre almeno un proprietario. |
| Comproprietario | Un comproprietario attivo detiene subito i permessi del proprietario. Un successore, quello passivo, subentra quando il proprietario se ne va o lo promuove. |
| Dispositivo chiosco | Un tablet a muro che mostra la piantina. I membri vi agiscono con il proprio badge. |

**Passaggi**

1. Apra [Impostazioni](https://fdittgen-png.github.io/deskilo/#/settings), che si chiama **Il mio account** quando non amministra nulla.
2. Scelga **Cosa può fare qui**.
3. Legga quale ruolo le dà ciascuna possibilità. Un membro vede **Come tutti i membri**; un amministratore vede anche **Dal ruolo Amministratore**.

**Da sapere**

- Il proprietario decide nella matrice dei ruoli che cosa possono fare gli amministratori e gli altri ruoli, quindi due spazi possono differire.
- Uno spazio può avere anche altri ruoli, per esempio uno per la fatturazione. Compaiono nello stesso elenco.
- Non esiste un invito che renda qualcuno proprietario: solo un proprietario esistente può conferire la proprietà.

**Vedi anche:** [La matrice dei ruoli](#la-matrice-dei-ruoli) · [Aderire a uno spazio](#aderire-a-uno-spazio)

<!-- anchor: user.start.paths -->
### Tre percorsi in questa guida

**Destinatari:** Tutti

Non deve leggere tutto prima. Scelga il percorso che corrisponde a ciò che vuole fare ora: ogni passo è una sezione di questa guida, nell'ordine in cui Le serve.

| Percorso | Passi, in ordine | Fatto quando |
|---|---|---|
| Prima volta come membro | [Creare un account o accedere](#creare-un-account-o-accedere) → [Aderire a uno spazio](#aderire-a-uno-spazio) → [Prenotare un posto](#prenotare-un-posto) → [Leggere il proprio estratto](#leggere-il-proprio-estratto) → [Check-in e check-out](#check-in-e-check-out) | Ha prenotato, sa quanto costa e ha registrato l'arrivo e l'uscita. |
| Mettere in servizio uno spazio | [Pochi posti condivisi](Guida-di-avvio#pochi-posti-condivisi) → [Disegnare stanze, scrivanie e posti](#disegnare-stanze-scrivanie-e-posti) → [Orari di lavoro](#orari-di-lavoro) → [Limiti di prenotazione](#limiti-di-prenotazione) → [Invitare un membro](#invitare-un-membro) → [La scheda Calendario](#la-scheda-calendario) | Un membro che ha invitato ha prenotato e Lei vede la prenotazione. |
| La prima chiusura del mese | [La fatturazione in sintesi](#la-fatturazione-in-sintesi) → [Che cosa emette l'app e che cosa resta al Suo commercialista](#che-cosa-emette-lapp-e-che-cosa-resta-al-suo-commercialista) → [L'assistente di chiusura mensile](#lassistente-di-chiusura-mensile) → [Sollecitare e saldare le fatture aperte](#seguire-una-fattura) → [Esportazioni contabili](#esportazioni-contabili) | Il mese è fatturato nei limiti dell'app, i pagamenti sono abbinati e il file è dal Suo commercialista. |

**Da sapere**

- Uno spazio piccolo ha bisogno solo dei primi due percorsi. Fatturazione, IVA e funzioni avanzate possono aspettare finché lo spazio non ne ha bisogno, e disattivare una funzione non cancella nulla.
- La guida di avvio spiega il perché e l'ordine per un nuovo spazio; questa guida spiega i gesti.

**Vedi anche:** [Che cos'è DesKilo e chi fa cosa](#che-cosè-deskilo-e-chi-fa-cosa) · [L’ordine in cui attivare le cose](Guida-di-avvio#lordine-in-cui-attivare-le-cose)

<!-- anchor: user.start.account -->
### Creare un account o accedere

**Destinatari:** Tutti

Vuole entrare, che sia la prima volta o la centesima. Un solo account vale in tutti gli spazi a cui aderisce sullo stesso server.

<p><img src="images/user-start-account.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra l'app. La schermata di accesso chiede la sua **E-mail** e la sua **Password**.
2. Per accedere, tocchi **Accedi**.
3. Per creare un nuovo account, tocchi **Nuovo qui? Crea un account**, inserisca un **Nome visualizzato** e tocchi **Crea account**. La password deve avere almeno 8 caratteri.
4. Se il server la offre, tocchi **Google** sotto **oppure continua con**.
5. Alcuni server chiedono prima di confermare il suo indirizzo. La schermata **Controlli la sua e-mail** indica che è stato inviato un link: lo apra su questo dispositivo. Se non arriva nulla, controlli la cartella dello spam o tocchi **Invia di nuovo l'e-mail**.

<p><img src="images/user-start-account--create.it.b8fa17aa9.jpg" width="280"></p>

**Da sapere**

- Il pulsante a forma di occhio accanto alla password mostra o nasconde ciò che digita.
- Al primo accesso Le viene chiesto di leggere e accettare le condizioni sulla privacy prima che si apra qualsiasi altra cosa.
- Un nuovo account senza spazi arriva su [Io](https://fdittgen-png.github.io/deskilo/#/me), dove può trovare, aderire a o creare uno spazio.
- **Entra con un invito** nella schermata di accesso tiene a mente lo scopo: crea il suo account, poi incolla il suo invito.

**Vedi anche:** [Reimpostare una password dimenticata](#reimpostare-una-password-dimenticata) · [Aderire a uno spazio](#aderire-a-uno-spazio) · [I suoi dati, i suoi diritti](#i-suoi-dati-i-suoi-diritti)

<!-- anchor: user.start.identity -->
### Il Suo account, i Suoi spazi e il Suo server

**Destinatari:** Tutti

Vuole sapere che cosa La segue da uno spazio all'altro e perché l'app a volte Le chiede di accedere di nuovo. Questa guida usa quattro parole, sempre nello stesso senso:

| Parola | La domanda a cui risponde | Che cos'è |
|---|---|---|
| Account | Chi sono? | La Sua e-mail, la password, il nome e le impostazioni personali. Risiede su un server. |
| Adesione | Che cosa posso fare in questo spazio? | Il Suo ruolo, il Suo piano, le Sue prenotazioni e il Suo denaro in uno spazio. Ogni spazio fissa le proprie regole. |
| Server | Dove è conservato questo spazio? | L'installazione che memorizza lo spazio: il server di riferimento condiviso, o uno che un'organizzazione gestisce da sé. |
| Sessione | Ho effettuato l'accesso qui? | Il Suo accesso su questo dispositivo, a un solo server alla volta. |

**Da sapere**

- Un account vale per tutti gli spazi dello stesso server: aderire a un altro spazio lì aggiunge un'adesione, non un account.
- Uno spazio conservato su un altro server richiede un account su quel server. Aprirlo cambia server e Le chiede di accedere lì; il Suo account sul primo server resta com'è.
- Cambiare server La disconnette, perché il Suo account risiede sul server che lascia.

**Vedi anche:** [Creare un account o accedere](#creare-un-account-o-accedere) · [Io: la sua giornata e i suoi posti](#io-la-sua-giornata-e-i-suoi-posti) · [Il suo server](#il-suo-server)

<!-- anchor: user.start.forgot-password -->
### Reimpostare una password dimenticata

**Destinatari:** Tutti

Non ricorda più la password. Riceve un codice monouso per e-mail e lo usa per impostarne una nuova. Non c'è alcun link da aprire, quindi funziona anche dove i link non aprono l'app.

<p><img src="images/user-start-forgot-password.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Nella schermata di accesso, tocchi **Password dimenticata?**.
2. Digiti la sua **E-mail** e tocchi **Invia codice**.
3. Apra l'e-mail e copi il codice.
4. Lo digiti in **Codice ricevuto via e-mail**, scelga una **Nuova password** e tocchi **Imposta la nuova password**.

**Da sapere**

- Il messaggio **Password aggiornata — ha effettuato l'accesso.** conferma che ha funzionato; non deve accedere di nuovo.
- Un codice non valido o scaduto viene rifiutato: ne richieda uno nuovo.
- Se il codice è accettato ma la password non viene salvata, tocchi **Salva di nuovo la nuova password**.

**Vedi anche:** [Creare un account o accedere](#creare-un-account-o-accedere)

<!-- anchor: user.start.demo -->
### Esplorare lo spazio dimostrativo

**Destinatari:** Tutti

Vuole dare un'occhiata prima di impegnarsi. La demo è uno spazio inventato, Atelier du Marché: persone, prenotazioni e fatture sono fittizie, nulla di ciò che fa raggiunge uno spazio reale e non serve alcun account.

<p><img src="images/user-start-demo.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Nella schermata di accesso, tocchi **Esplora lo spazio dimostrativo**.
2. Legga la nota, poi tocchi **Inizia**.
3. Tocchi **Vedi come** nella barra in alto per scegliere con quali occhi guardare: **Proprietario**, **Amministratore**, **Membro** o **Il tablet del chiosco**, il tablet a parete dove i membri registrano l'arrivo. I quattro si aprono nella barra, con quello attuale segnato.
4. Tocchi **Reimposta la demo** e confermi per rimettere tutto come all'inizio: quello che ha fatto lì va perso.
5. Tocchi **Esci dalla demo** quando ha finito.

<p><img src="images/user-start-demo--bar.it.bee5c9eb1.jpg" width="280"></p>

**Da sapere**

- La barra è contrassegnata da **Demo** e resta sopra ogni schermata, così non può scambiarla per uno spazio reale.
- Vedere la stessa schermata come proprietario, amministratore e membro è il modo più rapido per capire che cosa può fare ciascun ruolo.
- La demo resta su questo dispositivo. Uscirne non crea un account.
- **Scopri** in Io elenca lo spazio dimostrativo, i suoi due vicini inventati Le Quai Numérique e La Fabrique des Halles, e gli altri luoghi della demo. Legga una pagina e i suoi **Piani e prezzi**, chieda di aderire o scriva ai gestori con **Invia un messaggio**: risponde la demo e nessuna persona reale riceve nulla. Come proprietario o amministratore, in **Messaggi** trova la richiesta di visita di una sconosciuta a cui rispondere.

**Vedi anche:** [Che cos'è DesKilo e chi fa cosa](#che-cosè-deskilo-e-chi-fa-cosa) · [Creare un account o accedere](#creare-un-account-o-accedere)

<!-- anchor: user.start.join -->
### Aderire a uno spazio

**Destinatari:** Tutti

Ha ricevuto un ID dello spazio, un codice QR o un messaggio di invito e vuole entrare. Chiede di aderire come membro e un amministratore la accoglie.

<p><img src="images/user-start-join.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Acceda e apra [I miei posti](https://fdittgen-png.github.io/deskilo/#/me/spaces), poi scelga **Entra con un codice**. Un nuovo account trova **Ho un codice d'invito** nella sua prima pagina. Dalla schermata di accesso, **Entra con un invito** la porta lì non appena ha un account.
2. Su **Benvenuto su DesKilo**, lasci selezionato **Unirsi a uno spazio**.
3. Digiti l'ID dello spazio in **Codice di invito**, oppure incolli l'intero messaggio di invito: l'ID viene trovato automaticamente. **Incolla** lo legge dagli appunti e **Scansiona codice QR** apre la fotocamera su un codice stampato.
4. Tocchi **Controlla l’invito**. La scheda **Controlli prima di aderire** indica lo spazio, il suo server, il ruolo offerto e se un amministratore deve approvare.
5. Tocchi **Aderisci allo spazio**.

**Da sapere**

- Finché un amministratore non approva, vede **Adesione allo spazio in attesa di approvazione**. **Controlla di nuovo** aggiorna la schermata e i suoi altri spazi e il suo account restano disponibili.
- Aderisce esattamente con il ruolo che l'invito indica. L'ID dello spazio permette sempre di aderire come membro; un codice amministratore personale vale una sola volta, come amministratore.
- Un codice scaduto o sostituito viene spiegato sullo schermo: chieda a chi l'ha inviato uno aggiornato.
- In un browser la fotocamera non può scansionare: digiti l'ID o incolli il messaggio.
- Se la scheda indica un altro server, **Usa questo server** fa passare questo dispositivo a quel server.

**Vedi anche:** [L'ID dello spazio](#lid-dello-spazio-di-lavoro) · [Io: la sua giornata e i suoi posti](#io-la-sua-giornata-e-i-suoi-posti)

<!-- anchor: user.start.create -->
### Creare uno spazio

**Destinatari:** Tutti

Gestisce una piccola attività o dirige una comunità e vuole uno spazio tutto Suo. Ne diventa subito il proprietario. L'app chiede una cosa per schermata: il nome, il luogo, di cosa si occupa, come lavora, la Sua planimetria se da Lei si prenotano posti, e mostra tutto un'ultima volta prima di creare qualcosa.

<p><img src="images/user-start-create.it.b03cfc0ae.jpg" width="280"></p>

**Passaggi**

1. Apra [Crea uno spazio](https://fdittgen-png.github.io/deskilo/#/onboarding), oppure scelga **Crea un'attività** nel menu a tre puntini di [I miei posti](https://fdittgen-png.github.io/deskilo/#/me/spaces).
2. Risponda a ogni schermata e tocchi **Avanti**. Le parti qui sotto dicono che cosa chiede ciascuna; **Indietro** conserva ciò che ha inserito.
3. Nell'ultima schermata, legga ciò che verrà creato e tocchi **Crea spazio**.

**Da sapere**

- Il selettore parte da **Uno spazio di prova**, che è sicuro per fare esperimenti: ogni schermata e ogni documento lo indicano e non c'è alcuna fatturazione reale. Uno spazio reale emette fatture da pagare.
- La coppia le dà due spazi con lo stesso nome, uno per provare e uno reale. Li possiede entrambi.
- Se la risposta si perde lungo il percorso, l'app conserva i suoi dati e propone **Riprova com'era**, così non crea mai lo spazio due volte.
- Il nuovo spazio si apre non appena esiste. La sua configurazione è trattata nei capitoli per i proprietari.
- Un server può essere pieno o chiuso alle nuove aziende. Il primo passo allora lo dice: chieda al gestore del server o colleghi un altro server.

**Vedi anche:** [Configurare un'attività con la configurazione guidata dell'app](#configurare-unattività-con-la-configurazione-guidata-dellapp) · [L'ID dello spazio](#lid-dello-spazio-di-lavoro)

<!-- anchor: user.start.create.name -->
#### Nome

Digiti il **Nome dello spazio**. **Usa le impostazioni proposte** mantiene il paese, la valuta e il fuso orario proposti dall'app e porta direttamente a **Di cosa si occupa?**: a questo può rispondere solo Lei.

<!-- anchor: user.start.create.where -->
#### Dove

Scelga il **Paese**; la **Valuta** e il **Fuso orario** ne conseguono e può modificarli. Sotto **Cosa creare**, scelga **Uno spazio di prova**, **Uno spazio reale** o **Una coppia collegata di prova e reale**.

<p><img src="images/user-start-create--where.it.b03cfc0ae.jpg" width="280"></p>

<!-- anchor: user.start.create.kind -->
#### Di cosa si occupa?

Scelga l'attività che La descrive meglio. Un negozio indica anche di che tipo è. Se fa più di una cosa, apra **Facciamo anche …** e spunti le altre: ognuna porta le proprie domande.

<p><img src="images/user-start-kind.it.b03cfc0ae.jpg" width="280"></p>

<!-- anchor: user.start.create.work -->
#### Come lavora?

Le domande sono compilate con ciò che è consueto per la Sua attività. Modifichi ciò che per Lei è diverso. La tabella dice che cosa si chiede a ogni attività; **Addebita l’IVA** si chiede a tutte, in un paese che ha l'IVA.

<p><img src="images/user-start-work.it.b03cfc0ae.jpg" width="280"></p>

| Attività | Che cosa le si chiede, oltre all'IVA |
|---|---|
| Spazio di coworking | Offre lezioni o appuntamenti · Emette fatture · I membri Le devono denaro (affitto, carnet, extra) · Vende al banco |
| Studio | Da Lei si prenotano posti · Emette fatture · I membri Le devono denaro (affitto, carnet, extra) · Vende al banco |
| Ambulatorio | Nient’altro |
| Salone | Emette fatture · Vende al banco · Tiene merce in magazzino |
| Libero professionista | Offre lezioni o appuntamenti · Fa preventivi · Riceve ordini · Segue progetti per i clienti |
| Negozio | Emette fatture · Vende al banco · Fa preventivi · Riceve ordini · Tiene merce in magazzino |
| Impresa di servizi | Offre lezioni o appuntamenti · Fa preventivi · Riceve ordini · Segue progetti per i clienti · Tiene merce in magazzino |
| Associazione | Offre lezioni o appuntamenti · Emette fatture · I membri Le devono denaro (affitto, carnet, extra) · Vende al banco |

**Vende al banco** si chiede solo in un paese di cui l'app conosce le regole di cassa. Quando non resta nulla da chiedere, questa schermata non compare.

Se risponde sì a **Addebita l’IVA**, l'aliquota abituale del Suo paese diventa la Sua. Se risponde no, inizia come piccola impresa sotto il limite del Suo paese, un'associazione come fuori campo IVA, e le Sue fatture stampano la frase di quel motivo. Il passaggio **Identità legale** della [configurazione guidata](#configurare-unattività-con-la-configurazione-guidata-dellapp) Le mostra la frase prima della prima fattura e Le permette di indicare un altro motivo.

<!-- anchor: user.start.create.plan -->
#### La Sua planimetria

Vede questa schermata solo dove si prenotano posti: in uno spazio di coworking e in un'attività che risponde sì a **Da Lei si prenotano posti**. Ogni pianta è un'immagine. **Pianta vuota** viene per prima ed è quella scelta; tocchi un'altra pianta per partire da quella. **Vedere il contenuto** mostra che cosa porta una pianta.

<p><img src="images/user-start-plan.it.b03cfc0ae.jpg" width="280"></p>

<!-- anchor: user.start.create.confirm -->
#### Conferma

Legga il nome, il luogo, l'attività, la Sua risposta sull'IVA, la pianta e gli elenchi **Si attiva** e **Resta disattivato**. **Modifica**, accanto al nome, al luogo o all'attività, La riporta a quella schermata, e **Avanti** La fa tornare qui. Non si crea nulla finché non tocca **Crea spazio**.

<p><img src="images/user-start-confirm.it.b03cfc0ae.jpg" width="280"></p>

<!-- anchor: user.start.find -->
### Trovare uno spazio

**Destinatari:** Tutti

Non ha un codice ma vorrebbe trovare un posto vicino a Lei. Le attività che pubblicano una pagina compaiono in un elenco pubblico.

<p><img src="images/user-start-find.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Tocchi **Trova un posto** nella schermata di accesso, oppure apra [Scopri](https://fdittgen-png.github.io/deskilo/#/me/discover) in Io.
2. Digiti una città, un servizio o un nome nel campo di ricerca in alto.
3. Scelga un tipo di attività sulla riga sottostante, oppure lasci **Tutti i tipi**. In fondo alla riga superiore, **Salvati** mostra solo i posti che ha salvato e **Filtri** serve a scegliere servizi e accessibilità.
4. Passi dall'**Elenco** alla **Mappa** e viceversa.
5. Tocchi un posto per leggerne la pagina pubblica. Su uno schermo largo si apre accanto all’elenco. Le azioni disponibili dipendono da ciò che l’attività supporta; **Chiedi di entrare** richiede l’adesione ed **Entra** apre un’attività di cui fa già parte.

Di ogni posto vede l’immagine, la posizione e il tipo di attività. La sua pagina raggruppa i dati pubblicati: la panoramica, le dotazioni, l’accessibilità, gli orari abituali, le informazioni aggiuntive e le opzioni di contatto. **Non pubblicato** significa sconosciuto: non indica che manchi una dotazione o che il luogo sia inaccessibile. Gli orari usano il fuso dell’attività e non garantiscono la disponibilità effettiva. Se l’aggiornamento non riesce, un avviso identifica i dati conservati e **Riprova** interroga di nuovo la stessa fonte.

**Filtri** restringe Scopri in base a ciò che le attività pubblicano: servizi e accessibilità, insieme al tipo di attività e alle parole digitate. Scelga i dati che Le servono; un’attività compare solo se li pubblica tutti. Un’attività che non pubblica nulla su un dato non compare per quel criterio, perché ciò che non è pubblicato è sconosciuto. Se un elenco non sa filtrare per questi dati, un avviso dice che non è stato interpellato: le sue attività mancano dal risultato, non ne sono assenti. La ricerca, i filtri e la selezione restano quando apre una pagina e torna indietro, o passa a un’altra pagina di Io e ritorna.

**Da sapere**

- Sono elencate solo le attività che hanno scelto di essere visibili. Nella demo la mappa mostra lo spazio dimostrativo e due vicini inventati; le loro pagine, una richiesta di adesione e un messaggio ai loro gestori restano nella demo.
- Può guardare senza un account; per aderire ne serve uno.

**Vedi anche:** [Aderire a uno spazio](#aderire-a-uno-spazio)

<!-- anchor: user.me.home -->
### Io: la sua giornata e i suoi posti

**Destinatari:** Tutti

Vuole vedere in un solo punto ciò che viene dopo, ciò che La aspetta e quanto deve, in tutte le attività a cui appartiene. **Io** è solo suo. Non prende mai l'aspetto di un'attività; ogni attività mantiene un solo colore in tutte le pagine di Io.

<p><img src="images/user-me-home.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Io](https://fdittgen-png.github.io/deskilo/#/me). Si apre su **Oggi**. **In arrivo** mostra la prenotazione o la lezione che viene per prima, con il colore dell'attività, e sotto le lezioni per cui è in lista d'attesa.
2. Legga **La aspetta**: le fatture da pagare, le richieste in attesa e i messaggi non letti, ciascuno con il pulsante per occuparsene. **Denaro** somma ciò che ha da pagare, un importo per valuta; l'elenco si trova in **Le mie finanze**. Tocchi l'occhio per mostrare le somme; si nascondono di nuovo appena lascia l'app.
3. Apra [I miei posti](https://fdittgen-png.github.io/deskilo/#/me/spaces) per entrare in un'attività. Tocchi **Apri**, oppure **Apri l'attività di prova** per il lato su cui esercitarsi. Lo schermo si riempie del colore, del motivo e del logo dell'attività, poi l'attività si apre. La ricerca restringe i suoi posti per nome e dice quanti ne mostra; se non ne trova, **Cerca in Scopri** chiede lì le stesse parole.
4. Per aggiungere un posto, scelga **Entra con un codice** in alto, oppure **Crea un'attività** nel menu a tre puntini.

<p><img src="images/user-me-home--card.it.bee5c9eb1.jpg" width="280"></p>

In Io trova cinque pagine: **Oggi**, **Calendario**, **I miei posti**, **Messaggi** e **Scopri**. Ciò che La riguarda come persona si apre dalla sua foto, sotto **Il Suo account**: **I miei dati**, **Privacy e account** e **Aiuto e assistente**. Ogni pagina è fatta allo stesso modo: in alto il nome e i pulsanti, più sotto una o due righe che restringono ciò che vede, poi le voci. Tocchi una voce per leggerla. Su uno schermo largo si apre accanto alla pagina, su un telefono sopra di essa.

**Da sapere**

- Finché un'attività apre le presenze, **Check-in** compare accanto alla prenotazione o alla lezione in **In arrivo**. Se l'attività rifiuta (troppo presto, o il personale L'ha segnata come assente), il messaggio dice perché.
- Se fa parte di più attività, **La aspetta** nomina anche ciascuna di quelle in cui qualcosa La aspetta: quante cose ci sono da decidere e da quando. **Apri** porta all'elenco di quell'attività. Un'attività di prova è indicata come tale e viene per ultima.
- Il numero accanto a un posto conta ciò che La aspetta lì. Un posto in cui la sua richiesta è ancora aperta mostra **Richiesta inviata · in attesa di risposta** invece del suo ruolo.
- Un posto che si trova su un altro server sta sotto il nome di quel server e si apre lì, con l'account che ha su quel server.
- Un’azienda sta in un quadrato con gli angoli arrotondati, una persona in un cerchio. Un’azienda su un altro server mostra solo le prime lettere del suo nome, mai la sua immagine (veda [Icona dell’azienda](#icona-dellazienda)).

**Vedi anche:** [Tenere in ordine i propri posti](#tenere-in-ordine-i-propri-posti) · [Profili: un account, più spazi](#profili-un-account-più-spazi)

<!-- anchor: user.me.organise -->
### Tenere in ordine i propri posti

**Destinatari:** Tutti

Appartiene a più attività e vuole un ordine tutto suo. Cuori, gruppi, stelle e ordine sono solo suoi: nessuna attività li vede.

<p><img src="images/user-me-organise.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [I miei posti](https://fdittgen-png.github.io/deskilo/#/me/spaces) e tocchi i tre puntini accanto a un posto.
2. Scelga **Aggiungi ai preferiti**: il posto passa in **Preferiti**.
3. Scelga **Sposta in un gruppo…** per inserirlo in un altro gruppo. **Nuovo gruppo** si trova lì e anche nel menu a tre puntini in alto nella pagina.
4. Scelga **La mia valutazione** e dia da una a cinque stelle, oppure **Nessuna valutazione** per cancellarle.
5. Digiti qualche lettera in **Cerca nei miei posti** per trovarne uno. Il pulsante di ordinamento offre **Il mio ordine**, **Usati di recente**, **Meglio valutati** e **A–Z**; **Tutti**, **Attivi**, **Richieste e visite** e **Passati** scelgono quali posti vedere.

<p><img src="images/user-me-organise--favourite.it.bee5c9eb1.jpg" width="280"></p>

**Da sapere**

- Finché non ha spostato alcun posto, i posti usati per ultimi sono in cima. Il Suo primo spostamento mantiene l'ordine che vede e lo trasforma in **Il mio ordine**.
- In **Il mio ordine**, tenga premuto un posto per un secondo per trascinarlo, oppure usi **Sposta su** e **Sposta giù** nel suo menu.
- Tocchi il nome di un gruppo per comprimerlo. I gruppi che ha creato possono essere rinominati o eliminati dal loro menu; **Preferiti** e **Altri** ci sono sempre.
- **Lascia questo posto** si trova alla fine del menu di un posto. Smette di essere membro; prenotazioni, fatture e messaggi restano all'attività. I proprietari cedono prima l'attività.

**Vedi anche:** [Profili: un account, più spazi](#profili-un-account-più-spazi) · [Cancellare i miei dati](#cancellare-i-miei-dati)

<!-- anchor: user.me.calendar -->
### Il suo calendario

**Destinatari:** Tutti

Un solo calendario riunisce le date di tutte le attività a cui è collegato: le sue prenotazioni e le lezioni che segue o tiene, le richieste in attesa e le decisioni prese, e le fatture e i solleciti che un'attività le ha inviato, anche se non ne è membro. È sempre presente. Se non lo usa, lo nasconda per sé in [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account), sotto **Ciò che mostra Io**: nello stesso punto si nascondono **Riunioni condivise**, **Esportazione e abbonamento del calendario**, **Scopri** e **Messaggi**. Una funzione nascosta scompare dal menu e dalle pagine su tutti i Suoi dispositivi e torna com'era quando la mostra di nuovo. **Oggi**, **I miei posti** e **I miei dati**, dove sono le fatture ricevute, restano sempre.

[Simulazione in inglese](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=it-calendar) · Sam prenota una scrivania alle 9 e tiene una lezione di yoga alle 18. Confronta il calendario di Sam con la prenotazione visibile a North Desk.

<p><img src="images/user-me-calendar.it.bee5c9eb1.jpg" width="280"></p>

**Passi**

1. In Io, apra il [Calendario](https://fdittgen-png.github.io/deskilo/#/me/calendar).
2. Scelga **Giorno**, **3 giorni**, **Settimana** o **Mese**, come **Calendario** o come **Elenco**, e si sposti con le frecce o **Oggi**.
3. Ogni data nomina la sua attività, nel colore di questa. Una riunione a cui non ha ancora risposto porta **Non ancora confermato**, una annullata **Annullato**.
4. Restringa le date a una sola attività (o **Tutte le attività**) e con **Prenotazioni e presenza**, **Avvisi e messaggi** o **Finanze**. Le Sue richieste e le decisioni prese compaiono solo in **Avvisi e messaggi**.
5. Tocchi una data per leggerne l'attività, l'ora e, per un documento ricevuto, il numero e l'importo, e la apra da lì: nella sua attività, oppure in **Le mie finanze** quando gliel'ha inviata un'altra attività.

Una lezione che lei conduce compare una volta, come **Lezione che tiene** o **Lezione che organizza**. In un'attività di cui può leggere i progetti compaiono anche le loro date: il lavoro con un orario a quell'ora, l'altro lavoro e il primo e l'ultimo giorno di un progetto in cima alla giornata, come **Tutto il giorno**, **Primo giorno** o **Ultimo giorno**. Ognuna indica il titolo e l'attività, mai un importo o un cliente. **Progetti** restringe il calendario a queste date, e aprirne una porta al progetto nella sua attività. L'indirizzo del suo calendario trasmette questi giorni come date senza orario, e li omette finché mostra solo quando è occupato.

Il lavoro che le è stato affidato in un progetto e il tempo che ha registrato sono nel suo calendario anche se non legge i progetti dell’attività: con l’ora o il giorno, il luogo, il titolo e l’attività. Il tempo in attesa di una decisione si vede, quello rifiutato no. Aprendolo si arriva alla sua pagina **Tempo**. Il calendario contiene anche ogni fattura di cui si occupa per qualcun altro, in ogni attività, e dice di chi è. Il giorno di scadenza dice quanto è **ancora da pagare**, che un pagamento attende l’approvazione o che non c’è più niente da pagare. Aprendolo si vede quella fattura nelle sue finanze. Il suo indirizzo del calendario non trasmette né l’importo né il nome.

**Spostare una riunione.** Trascini una riunione che organizza sulla sua nuova ora, oppure ne tiri la fine; a ogni invitato viene chiesto di nuovo. Sul telefono la tenga premuta finché si solleva, poi la sposti. Ogni altra data si sposta nella sua attività. Con la tastiera, T va a oggi, D, W e M scelgono giorno, settimana e mese, A l'elenco; le frecce vanno da una data all'altra e Invio ne apre una.

**Il Suo calendario altrove.** **Salva come file di calendario**, nel menu a tre puntini in alto, salva le date sullo schermo come file di calendario (.ics) che Outlook, Calendario Apple o Google Calendar importano, ogni data per intero. Per tenere aggiornato un altro calendario, scelga nello stesso menu **Si abboni da un altro calendario** e tocchi **Crea il mio indirizzo**: mostra **Solo orari occupati** (quando è impegnato, con la parola «Occupato», e nient'altro), a meno che non scelga **Ogni data per intero**. L'indirizzo viene mostrato una sola volta: **Copia l'indirizzo** e lo aggiunga come abbonamento nell'altro calendario. Segue ciò che cambia qui. **Nuovo indirizzo** lo sostituisce (quello attuale smette di funzionare) e **Rimuovi l'indirizzo** lo chiude. Passare un indirizzo in uso a tutti i dettagli, crearne uno nuovo o rimuoverlo chiede prima conferma, dicendo cosa cambia.

**Riunioni.** Per incontrare persone al di fuori di qualsiasi attività, tocchi **Nuova riunione** in alto: indichi **Che cosa**, il **Giorno**, l'**Inizio** e la **Fine**, **Dove** o un **Link per partecipare** (un indirizzo che inizia con https://), una **Nota**, e **Inviti persone**. Può invitare le persone con cui condivide un'attività e che lo consentono. La riunione entra nel calendario di ogni ospite, che la apre e sceglie **Accetti** o **Rifiuti**; una riunione rifiutata lascia il suo calendario. Apra una riunione che organizza per vedere la risposta di ogni ospite, poi **Modifichi la riunione** (un nuovo orario chiede di nuovo a ogni ospite) o **La annulli**: resta nel calendario di ogni ospite, segnata **Annullata**, finché l'ospite non la rifiuta. Un ospite vede gli altri ospiti di cui può vedere il nome, e solo il numero degli altri. Il Suo indirizzo di abbonamento porta le riunioni che organizza o che ha accettato. Una riunione oltre la mezzanotte o di più giorni termina il giorno scelto in **Termina il**, al massimo una settimana dopo.

**Lezioni.** In Io › **Scopri**, **Lezioni** mostra i corsi che può prenotare, una settimana alla volta, come **Elenco** o come **Calendario**. **Filtri** li restringe a un corso, un professionista o un livello, quando c’è una scelta. **Prenotare** prenota subito il Suo posto; la conferma nomina l’attività, l’orario nel fuso orario di quell’attività e fino a quando la cancellazione è gratuita, e **Aggiungi al calendario di questo dispositivo** salva il corso come file di calendario. Tocchi un corso per leggerne tutto e per salvarlo di nuovo. **Annullare la prenotazione** dice prima quale corso, in quale attività e quando.

**Le sue lezioni nel suo elenco.** In [I miei dati](https://fdittgen-png.github.io/deskilo/#/me/data?view=reservations) › **Prenotazioni**, le sue lezioni stanno sotto le prenotazioni dei posti, in **Lezioni**. **In arrivo**, **Passate** e **Annullate**, il periodo e l’attività restringono entrambi gli elenchi. Ogni lezione mostra giorno e orario nel fuso orario della sua attività, chi la tiene, dove, e a che punto è lei: prenotata (con fino a quando la cancellazione è gratuita), il suo numero in lista d’attesa, un posto tenuto per lei fino a un’ora, **Frequentata** o **Persa**. Tocchi una lezione per leggerla e per usare **Annullare la prenotazione** o **Rinuncia**; **Prendi il posto** sta sulla lezione stessa. Tutti e tre agiscono nell’attività da cui la lezione è stata letta, dopo aver detto quale corso, in quale attività e quando; **Tenere il posto** non cambia nulla. Se l’attività rifiuta, la lezione dice perché con **Riprova**; se la risposta non è arrivata, **Invia di nuovo** invia la stessa richiesta, mai una seconda prenotazione. Un’attività le cui lezioni non sono state lette lo dice con **Riprova**. Con un lettore di schermo, ogni pulsante nomina la sua lezione, il giorno, l’orario e l’attività.

<p><img src="images/user-me-reservations.it.bee5c9eb1.jpg" width="280"></p>

**Buono a sapersi**

- Una fattura ricevuta mostra il suo numero e il suo importo. Nient'altro di quell'attività viene mostrato.
- Un file di calendario e l'indirizzo del Suo calendario non contengono richieste né decisioni.
- Solo lei legge il suo calendario. Un assistente che agisce per lei non lo legge.
- Un assistente che agisce per Lei non può creare, modificare né rispondere a una riunione.
- Se le date non possono essere lette, il calendario lo dice e propone **Riprova**.

**Vedi anche:** [Tenere in ordine i propri posti](#tenere-in-ordine-i-propri-posti)

<!-- anchor: user.sessions.absences -->
### Assenze

**Destinatari:** Membro

**Passaggi**

1. In **Io**, apra il [Calendario](https://fdittgen-png.github.io/deskilo/#/me/calendar), tocchi i tre puntini in alto e scelga **Assenze**. Chi tiene lezioni trova lo stesso nella settimana della pagina delle presenze.
2. Tocchi **Chiedere un’assenza**, scelga i giorni, o la mattina o il pomeriggio di un giorno, e un motivo. Invii la richiesta.
3. Se ora non può venire, tocchi **Segnalare che sono assente da ora**. Vale subito e non ha fine finché non tocca **Sono tornato**.
4. Legga a che punto è ogni richiesta. **Prolungare l’assenza** chiede altri giorni, **Ritirare** annulla ciò che non è iniziato.

**Da sapere**

- Una richiesta senza risposta non è approvata. La pagina lo dice.
- Il motivo lo leggono solo lei e chi decide. Le altre persone che pianificano vedono la parola «assente».
- Un’assenza non cambia nessuna lezione da sola. Chi pianifica trova le sessioni senza insegnante tra ciò che lo attende e apre l’elenco da lì.
- Chi decide si imposta nelle approvazioni, alla voce **Assenza di un membro**.

<!-- anchor: user.sessions.my-fees -->
### I miei compensi

**Destinatari:** Membro

Un professionista esterno legge qui quanto gli hanno reso le sessioni di un mese, appena l'azienda ha confermato il rendiconto.

**Passaggi**

1. In **Io**, apra il [Calendario](https://fdittgen-png.github.io/deskilo/#/me/calendar), tocchi i tre puntini in alto e scelga **I miei compensi**. La voce compare quando viene confermato un rendiconto con le Sue sessioni.
2. Legga ogni mese, a partire dal più recente: ogni sessione con giorno, servizio, minuti, presenze, tariffa e compenso, e il totale. Una sessione annullata compare a 0. Le rettifiche e le correzioni indicano a che cosa si riferiscono.

**Da sapere**

- Lei legge solo le proprie righe: nulla di un altro professionista, né alcuna cifra dell'azienda.
- Se qualcosa non è corretto, lo dica all'azienda. Un mese confermato non cambia: la correzione compare sul rendiconto successivo.

<!-- anchor: user.profile.profiles -->
### Profili: un account, più spazi

**Destinatari:** Tutti

Un account può appartenere a molti spazi. Ogni spazio le dà un profilo: il suo ruolo e i suoi dati. L'elenco dei profili li mostra tutti e decide con quale si apre l'app.

<p><img src="images/user-profile-profiles--row.it.b7202cc01.jpg" width="280"></p>

**Passaggi**

1. Apra [Profili](https://fdittgen-png.github.io/deskilo/#/profiles), oppure scelga **Gestisci le attività di questo server** nel menu a tre puntini di [I miei posti](https://fdittgen-png.github.io/deskilo/#/me/spaces).
2. Legga ogni riga: il nome dello spazio, il suo ruolo e l'ambiente in cui si trova.
3. Tocchi una riga per passare a quel profilo. Il segno di spunta indica il **Profilo attivo**. La prossima volta l'app si apre con esso, su ogni dispositivo.
4. Perché l'app apra per prima un profilo senza passarci ora, tocchi la casa (**Apri per prima**); si riempie e dice **Si apre per prima**. Un secondo tocco lo toglie.
5. Per aderire a un altro spazio o crearne uno, passi da [I miei posti](https://fdittgen-png.github.io/deskilo/#/me/spaces).

**Da sapere**

- Uno spazio con un gemello di prova mostra una sola riga che si apre in due scelte, **Attività di prova** e **Attività reale**. Tocchi quella che vuole; il segno di spunta la segue.
- Tutto ciò che vede nell'app appartiene allo spazio attivo.
- Il suo account, la sua foto e la sua lingua non fanno parte di un profilo: sono in Io e sono uguali ovunque.

**Vedi anche:** [Io: la sua giornata e i suoi posti](#io-la-sua-giornata-e-i-suoi-posti) · [Aderire a uno spazio](#aderire-a-uno-spazio)

<!-- anchor: user.start.navigation -->
### Orientarsi nell'app

**Destinatari:** Tutti

È in uno spazio e vuole raggiungere una schermata. Tutto si trova in un unico menu e pochi pulsanti stanno in alto.

<p><img src="images/user-start-navigation--menu.it.bb6f8a2ed.jpg" width="280"></p>

**Passaggi**

1. Tocchi il pulsante ☰ in alto a sinistra. Il menu si apre con il nome del suo spazio, **Torna a Io** e le destinazioni di ogni giorno: **Prenota**, **Calendario**, **Membri**, **Le mie finanze**.
2. Tocchi una destinazione per aprirla. Un numero blu accanto indica ciò che vi attende.
3. Sotto **Gestire**, apra **Reportistica**, **Membri e accesso**, **Vendite e incassi**, **Cassa e contabilità** o **Configurare lo spazio** per vedere gli strumenti di amministrazione che il suo ruolo consente. Un gruppo elenca le sue pagine di ogni giorno direttamente sotto il suo nome; ciò che si consulta attende sotto **Report** e ciò che si configura sotto **Configurazione**, un livello più in basso. Il numero accanto a **Report** o **Configurazione** conta le sue pagine. Un gruppo mostra tutte le sue pagine, anche quella di una delle sue attività principali: **Cassa** è anche in **Vendite e incassi**, **Orario** in **Lezioni e appuntamenti**. Solo una delle due righe è evidenziata: quella del gruppo finché il gruppo è aperto, altrimenti quella dell'attività principale. È aperto un solo gruppo alla volta: aprirne un altro chiude quello aperto, a meno che contenga la pagina sullo schermo.
4. In fondo, sotto **Questo spazio**, **Assistente attività**, **Biblioteca documenti**, **Privacy e dati** e **Impostazioni** sono sempre a portata di mano.
5. Tocchi l'avatar in alto a destra, oppure **Torna a Io**, per lasciare lo spazio e tornare a [Io](https://fdittgen-png.github.io/deskilo/#/me).

<p><img src="images/user-start-navigation--groups.it.bb6f8a2ed.jpg" width="280"></p>

**Da sapere**

- Le destinazioni vanno e vengono con le funzioni attivate dal proprietario e con il suo ruolo. Un semplice membro non vede nessuno dei gruppi di amministrazione.
- Il menu e la barra iniziano con le vostre attività principali, nell'ordine in cui lavora il vostro ruolo: un membro inizia con **Prenota**, poi il **Calendario** e i corsi; lo staff inizia con il **Calendario**, poi **Prenota**, i corsi e la cassa; i titolari iniziano con la panoramica. Dove il menu mostra anche **Lezioni e appuntamenti**, i corsi da prenotare si chiamano **Prenota una lezione**: la pagina porta questo nome ed è la prima pagina del gruppo, quindi il suo percorso si legge **Lezioni e appuntamenti › Prenota una lezione**. Con **Attività principale per prima** attivata, l'azienda sceglie nelle impostazioni quale viene per prima per il suo staff e per i suoi membri.
- Un'attività si apre sulla prima di queste attività principali, da qualunque parte Lei entri: da **Io**, da **Le mie attività**, dopo averla creata o avervi aderito, o all'avvio dell'app. Chi gestisce un'attività con la panoramica attivata inizia dalla panoramica; senza, dalla successiva attività principale disponibile. Un link che Lei apre ha la precedenza, e così l'ultima pagina lasciata su questo dispositivo.
- Se il suo spazio ha attivato gli Eventi, **Eventi** in alto a destra (l'icona del vassoio con un conteggio) raccoglie ciò che è successo e ciò che attende la sua decisione; quando il Calendario contiene gli avvisi, usi la sua vista **Avvisi**. **Scansiona un codice spazio** e **Modifica spazio** compaiono nella schermata Prenota quando può usarli.
- In una finestra larga, il menu resta aperto come barra laterale. Una finestra stretta o un testo ingrandito usano il menu ☰.
- Nelle app per telefoni e computer, lo [Stile di navigazione](#stile-di-navigazione) nelle Impostazioni le permette di scegliere la classica barra in basso con il pulsante rotondo **Prenota**. Faccia scorrere quella barra verso il basso per una vista a schermo intero; verso l'alto, o con una pressione lunga sul pulsante **Prenota**, per riportarla. Un browser usa sempre il menu.

<p><img src="images/user-start-navigation--header.it.bb6f8a2ed.jpg" width="280"></p>

<p><img src="images/user-start-navigation--sidebar.it.b5d6c3db6.jpg" width="560"></p>

**Vedi anche:** [Stile di navigazione](#stile-di-navigazione) · [Io: la sua giornata e i suoi posti](#io-la-sua-giornata-e-i-suoi-posti)

<!-- anchor: user.start.workspace-overview -->
### La panoramica dello spazio

**Destinatari:** Amministratore · Proprietario

Apre lo spazio e vuole vedere prima ciò che La aspetta, poi le cifre che può leggere.

<!-- image: user-start-workspace-overview -->

**Passaggi**

1. Apra [Panoramica](https://fdittgen-png.github.io/deskilo/#/workspace-overview).
2. Legga **Da fare**: ciò che La aspetta, e una riga che conta le richieste che nessuno ha ancora deciso nello spazio. «Niente la aspetta» significa che non c'è nulla.
3. Legga **Indicatori chiave**: le quattro cifre che dicono di più sul Suo tipo di attività vengono per prime. Tocchi un riquadro per aprire il punto da cui viene la sua cifra.
4. Tocchi **Altre cifre** per le altre, raggruppate in **Capacità**, **Vendite**, **Acquisti**, **Cassa** e **Persone**.
5. Tocchi **Personalizzi** per fissare i riquadri che vuole, nel Suo ordine.
6. Tocchi **Tutti gli indicatori** per la pagina di analisi completa.

**Da sapere**

- In un’attività senza luoghi la pagina inizia con **La sua attività**: **Fatturare a un cliente**, **Preventivi**, **Clienti**, **Fatture** e **Io**, ciascuno solo quando la sua funzione è attiva e il suo ruolo può usarla.
- Vede solo le cifre che il Suo ruolo può leggere. Una cifra che non è stato possibile leggere lo dice e offre **Riprova**; una che lo spazio non può conoscere mostra **Non disponibile**. Nessuna delle due è mai zero.
- Le prime quattro dipendono dal tipo di attività scelto:
  - Studio: **Posti prenotati nei prossimi giorni**, **Carnet in scadenza**, **Fatturato**, **Ancora da incassare**.
  - Ambulatorio e salone: **Prossimi appuntamenti**, **Ancora da incassare**, **Fatturato**, **Da pagare**.
  - Negozio: **Vendite di oggi**, **Articoli da riordinare**, **Da pagare**, **Ancora da incassare**.
  - Libero professionista e impresa di servizi: **Fatturato**, **Ancora da incassare**, **Preventivi aperti**, **Da pagare**.
  - Associazione: **Iscrizioni attive**, **Ancora da incassare**, **In attesa di una decisione**, **Da pagare**.
  - Spazio di coworking, e attività senza un tipo scelto: **Occupazione dei posti**, **Iscrizioni attive**, **Fatturato**, **Ancora da incassare**.
- Una cifra la cui funzione è disattivata, che il Suo ruolo non può leggere o che non ha risposta non è tra le quattro: la successiva per il Suo tipo di attività prende il suo posto. Quella senza risposta sta sotto **Altre cifre** e dice perché.
- I riquadri che fissa vengono prima delle quattro, e ciascuno vi compare una sola volta.
- Come si conta una cifra si legge nella pagina di analisi, sotto **Come si conta**.
- **Iscrizioni attive** conta le persone attive con un piano superiore a 0 o un abbonamento dello studio in corso, ciascuna una volta; il numero di persone attive è indicato sotto. **Crediti scaduti** esclude le fatture senza scadenza provata o in sospeso e le conta a parte. Sono cifre di oggi: non se ne conserva lo storico.
- **Entrate in banca** e **Uscite dalla banca** sommano i conti della stessa valuta. Con più conti, i giroconti tra i Suoi conti restano esclusi, e il riquadro lo dice. Due valute stanno su due righe e non si sommano mai. **Parziale** significa che per alcuni giorni manca l'estratto conto.
- **Posti prenotati, prossimi 7 giorni** conta i posti occupati delle lezioni da oggi, senza le lezioni annullate e gli appuntamenti. **Carnet in scadenza** conta i carnet in corso a cui restano poche lezioni o pochi giorni; il riquadro dice quanti. Ciascuno apre il proprio elenco ed è presente solo se il Suo ruolo può aprire quell'elenco e la funzione è attiva.
- **Personalizzi** richiede il diritto di leggere le cifre dello spazio e il designer dei report.
- Il proprietario attiva la pagina come **Panoramica dello spazio** tra le funzioni. Disattivata, l'elenco delle attenzioni e la pagina di analisi restano come sono.

**Vedi anche:** [Orientarsi nell'app](#orientarsi-nellapp)

<!-- anchor: user.start.get-started -->
### La scheda Primi passi e i suggerimenti

**Destinatari:** Tutti

Apre uno spazio e non sa da dove cominciare. La scheda **Primi passi** le indica un passo successivo e brevi suggerimenti spiegano ogni schermata.

<p><img src="images/user-start-get-started--card.it.b7202cc01.jpg" width="280"></p>

**Passaggi**

1. Apra [Prenota](https://fdittgen-png.github.io/deskilo/#/reserve). La scheda **Primi passi in**, seguita dal nome del suo spazio, compare in cima alla piantina.
2. Segua l'azione che propone, per esempio **Scegli un orario da prenotare**.
3. Tocchi **Non ora** per metterla da parte.
4. Per riportarla, apra il menu di visualizzazione in cima alla piantina, quello che indica **Piantina**, e scelga **Primi passi**.

**Da sapere**

- Per un proprietario o un amministratore la scheda indica che cosa manca prima che qualcuno possa prenotare, con **Completa la configurazione**.
- I suggerimenti sono piccole schede su ogni schermata. **Nascondi suggerimento** ne nasconde uno e **Suggerimento successivo** ne mostra un altro.
- Può mostrare di nuovo tutti i suggerimenti nascosti con [Ripristinare i suggerimenti](#ripristinare-i-suggerimenti).

**Vedi anche:** [Ripristinare i suggerimenti](#ripristinare-i-suggerimenti) · [Orientarsi nell'app](#orientarsi-nellapp)

<!-- anchor: user.start.questionnaire -->
### Configurare un'attività con la configurazione guidata dell'app

**Destinatari:** Proprietario

La guida alla configurazione porta la Sua attività al suo primo obiettivo, per esempio la prima fattura, la prima prenotazione o il primo preventivo. Prima ci sono al massimo due passi. Tutto il resto può aspettare.

<p><img src="images/user-start-guide-goal.it.b7202cc01.jpg" width="280"></p>

<p><img src="images/user-start-guide-goal--wide.it.b7202cc01.jpg" width="560"></p>

**Passaggi**

1. Crei o apra la Sua attività nell'app.
2. Apra **Configurare lo spazio** > **Configurare lo spazio**. Il titolo indica il Suo primo obiettivo e sotto, se l'obiettivo ha dei passi, si legge a che punto è: «0 di 2 fatti».
3. Il passo successivo si trova su una scheda. Tocchi **Continua**, compili la pagina e salvi.
4. Dove la scheda mostra **Valori abituali**, l'app ha scelto ciò che prende la maggior parte delle attività del Suo tipo. Tocchi **Mantieni** per accettare o **Modifica** per indicare i Suoi.
5. Faccia l'altro passo dell'obiettivo. Ora la riga dice «1 di 2 fatti».
6. Quando la scheda dice **Può ricevere la Sua prima prenotazione.** o la stessa cosa per un altro obiettivo, tocchi il suo pulsante. Apre la pagina in cui lo fa: una nuova fattura, un nuovo preventivo, il calendario, la pianta, le quote o la pagina in cui si registra il tempo.

**Pronto** significa che la prima cosa si può fare davvero adesso. Una frase come **Può ricevere la Sua prima prenotazione.** compare solo quando DesKilo lo ha appena verificato. Altrimenti la guida nomina l’unica cosa che manca, per esempio **Tutte le lezioni sono al completo.**, con il pulsante per la pagina in cui rimediare. **Impossibile verificare** significa che per ora nessuno lo sa, quindi non è un sì: tocchi **Riprova**. La stessa frase si trova nella panoramica e in **Controlla e apri**.

**Scegliere un altro primo obiettivo**

Il tipo della Sua attività suggerisce soltanto un obiettivo. Decide Lei.

1. Nella guida alla configurazione, vada alla scheda **Che cosa vuole fare per prima?** e tocchi **Cambia**. La scheda manca quando non c'è un altro obiettivo da scegliere e una volta raggiunto l'obiettivo suggerito.
2. Selezioni un obiettivo. **Suggerito** si trova sotto quello abituale per il Suo tipo di attività.
3. Tocchi **Iniziare da qui**. La guida porta ora a questo obiettivo.

L'elenco contiene gli obiettivi la cui funzione è attiva. Scegliere un obiettivo non attiva nessuna funzione. Due obiettivi richiedono una funzione che non tutte le attività hanno:

- **Invii il Suo primo preventivo** richiede **Preventivi ai clienti**. Il suo passo è **Identità legale**, e ci deve essere un cliente.
- **Registri il Suo primo tempo** richiede **Tempo dei membri**. Non ha nessun passo; ci deve essere un progetto aperto.

Un libero professionista e un'impresa di servizi trovano questi due subito dopo la fattura.

La Sua scelta è anche un'impostazione: **Valori delle impostazioni** > **Attività** > **Che cosa fare per prima**. Lì può tornare a **Ciò che si adatta al tipo di attività** o prendere **Nessun obiettivo**.

Quando il Suo obiettivo è raggiunto, una scheda lo dice, per esempio **Il Suo primo preventivo è inviato.**, e propone il successivo. Tocchi **Poi: Invii la Sua prima fattura** per continuare, o **Nient’altro** per una guida senza obiettivo. Nulla si apre da solo.

*L'obiettivo che l'app suggerisce a ogni tipo di attività*

| Tipo di attività | Obiettivo suggerito | I suoi passi |
|---|---|---|
| **Spazio di coworking** | Riceva la prima prenotazione di un posto | **Posti sulla pianta** · **Prezzi e piani** |
| **Studio** | Riceva la prima prenotazione di una lezione | **Lezioni e appuntamenti** · **Orario settimanale** |
| **Ambulatorio** · **Salone** | Riceva il Suo primo appuntamento | **Lezioni e appuntamenti** · **Insegnanti e orari** |
| **Negozio** · **Libero professionista** · **Impresa di servizi** | Invii la Sua prima fattura | **Identità legale** · **Come riceve i pagamenti** |
| **Associazione** | Addebiti la prima quota associativa | **Prezzi e piani** · **Invitare membri** |

**Da sapere**

- Un passo che ne aspetta un altro dice quale. Se una funzione è disattivata, i suoi passi scompaiono e subentra l'obiettivo successivo adatto alla Sua attività.
- **Più tardi** contiene i passi che possono aspettare, **Fatto** quelli conclusi. Entrambi sono chiusi; il numero dopo il nome dice quanti sono.
- Dopo **Mantieni**, **Annulla** ritira il Suo sì finché non chiude l'app.
- Raggiunto l'obiettivo, il suo titolo scompare. I passi sotto **Più tardi** restano per quando Le serviranno.
- Aprire un passo non lo conclude. Lo conclude ciò che salva.
- Sotto l'elenco, **Che cosa fa la Sua attività** cambia le funzioni che usa e **Controlla e apri** mostra che cosa è pronto, che cosa resta da fare e che cosa è pubblico. **Impostazioni avanzate** è chiuso più in basso.
- Su un telefono, una barra in basso riporta alla guida e porta al passo successivo. In una finestra larga, l'elenco resta accanto alla pagina del passo.
- Quando sceglie il paese, in **Nome, paese e fuso orario** o per un'altra attività, una frase dice se le fatture, le fatture elettroniche e la dichiarazione IVA sono pronte lì. **Altro** apre i dettagli.
- La guida di avvio online è documentazione, non un modulo di configurazione separato.

**Vedi anche:** [Creare uno spazio](#creare-uno-spazio) · [Importare lo spazio (XML)](#importare-lo-spazio-xml)

<!-- anchor: user.reserve.overview -->
## Prenota

Prenotare un posto è il cuore di DesKilo: guarda la piantina del suo spazio, sceglie un giorno e un orario, tocca un posto libero e conferma. Questo capitolo segue quel percorso, poi tratta ciò che c'è intorno: le regole che incontra, il check-in e il check-out, la modifica di una prenotazione e il Calendario, dove si raccoglie tutto ciò che ha una data.

In questo capitolo:
- [L'hub Prenota e la piantina](#lhub-prenota-e-la-piantina)
- [Orientarsi nella piantina](#orientarsi-nella-piantina)
- [Vedere i posti come elenco](#vedere-i-posti-come-elenco)
- [Scegliere il giorno e l'orario](#scegliere-il-giorno-e-lorario)
- [Vista giornaliera](#vista-giornaliera)
- [Vista settimanale](#vista-settimanale)
- [Vista mensile](#vista-mensile)
- [Prenotare un posto](#prenotare-un-posto)
- [La scheda di prenotazione](#la-scheda-di-prenotazione)
- [Fare il check-in subito quando è già sul posto](#fare-il-check-in-subito-quando-è-già-sul-posto)
- [Prenotare un'intera scrivania, una sala o un piano](#prenotare-unintera-scrivania-una-sala-o-un-piano)
- [Prenotare per un'altra persona](#prenotare-per-unaltra-persona)
- [Ripetere una prenotazione](#ripetere-una-prenotazione)
- [Le regole che incontra quando prenota](#le-regole-che-incontra-quando-prenota)
- [Giorni di chiusura e festivi](#giorni-di-chiusura-e-festivi)
- [Check-in e check-out](#check-in-e-check-out)
- [Scansionare un codice spazio](#scansionare-un-codice-spazio)
- [Modificare o annullare una prenotazione](#modificare-o-annullare-una-prenotazione)
- [Quando una prenotazione è in attesa di conferma](#quando-una-prenotazione-è-in-attesa-di-conferma)
- [La scheda Calendario](#la-scheda-calendario)
- [Giorno, settimana, mese ed elenco nel Calendario](#giorno-settimana-mese-ed-elenco-nel-calendario)
- [Spostare o prolungare una prenotazione nel Calendario](#spostare-o-prolungare-una-prenotazione-nel-calendario)
- [Le decisioni che la aspettano nel Calendario](#le-decisioni-che-la-aspettano-nel-calendario)
- [Filtrare il Calendario](#filtrare-il-calendario)
- [Salvare una prenotazione nel proprio calendario](#salvare-una-prenotazione-nel-proprio-calendario)

<!-- anchor: user.reserve.hub -->
### L'hub Prenota e la piantina

**Destinatari:** Membro · Amministratore · Proprietario

Vuole vedere quali posti sono liberi. L'hub Prenota si apre sulla piantina di un piano del suo spazio, disegnata per il giorno e l'orario che sta guardando.

<p><img src="images/user-reserve-hub.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Prenota](https://fdittgen-png.github.io/deskilo/#/reserve).
2. Legga la piantina: ogni posto riporta il proprio nome, un piccolo simbolo e un colore che dice di che stato si tratta.
3. Tocchi un posto per agire su di esso. Un posto libero apre la scheda di prenotazione; il suo posto offre il check-in e l'annullamento; il posto di un'altra persona le dice chi lo occupa e fino a quando.
4. La legenda sotto la data spiega i colori. È la stessa sulla piantina e nelle viste Giorno, Settimana e Mese.

| Stato | Che cosa significa |
|---|---|
| **Libera** | Nessuno occupa il posto nell'orario che ha scelto. |
| **Prenotata** | Qualcuno lo ha prenotato. |
| **Con check-in** | La persona che lo ha prenotato è arrivata. |
| **Mia** | È una sua prenotazione. |
| **Bloccata** | Il posto è fuori servizio, per esempio per manutenzione. |
| **Giorno chiuso** | Lo spazio è chiuso quel giorno (viste Giorno, Settimana e Mese). |

**Da sapere**

- Un posto occupato mostra chi c'è: un'iniziale, oppure una foto se la persona ne ha impostata una e il suo spazio mostra le foto sulla piantina. Un piccolo punto verde indica che la persona sta usando l'app in questo momento.
- Un tavolo, una sala o un piano interi prenotati lo dicono sulla piantina, con il nome di chi li occupa.
- Alcuni spazi mostrano meno stati: un posto prenotato e un posto con check-in appaiono allora uguali, e il bloccato si legge **Non disponibile**.
- Quando non è stato possibile caricare l'ultima disponibilità, un banner indica **offline** con l'ora degli ultimi dati e un pulsante **Riprova**, perché un posto mostrato libero potrebbe essere stato preso nel frattempo.

**Vedi anche:** [Scegliere il giorno e l'orario](#scegliere-il-giorno-e-lorario) · [La scheda di prenotazione](#la-scheda-di-prenotazione)

<!-- anchor: user.reserve.plan-levels -->
### Orientarsi nella piantina

**Destinatari:** Membro · Amministratore · Proprietario

Vuole raggiungere il piano, la sala o la scrivania che ha in mente. La piantina può essere spostata, ingrandita e passata da un piano all'altro.

<p><img src="images/user-reserve-plan-levels.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Tocchi il nome del piano in alto a destra nella piantina, per esempio Primo piano, e scelga un altro piano. La sua scelta viene mantenuta per la prossima volta che aprirà l'hub.
2. Ingrandisca con due dita, oppure con **Ingrandisci** e **Riduci**. Trascini le barre di scorrimento lungo i bordi per spostarsi.
3. Tocchi **Adatta la pianta allo schermo** per riportare in vista l'intero piano.
4. Legga i nomi delle sale nell'angolo di ciascuna. Tocchi un posto al suo interno per prenotarlo.

**Da sapere**

- Il selettore del piano offre un menu solo quando il suo spazio ha più di un piano.
- Un piano, una sala o una scrivania prenotabili per intero mostrano un proprio pulsante o un doppio tocco: vedi [Prenotare un'intera scrivania, una sala o un piano](#prenotare-unintera-scrivania-una-sala-o-un-piano).

**Vedi anche:** [Vedere i posti come elenco](#vedere-i-posti-come-elenco) · [Vista giornaliera](#vista-giornaliera)

<!-- anchor: user.reserve.list -->
### Vedere i posti come elenco

**Destinatari:** Membro · Amministratore · Proprietario

Preferisce le righe a un disegno, oppure la piantina è difficile da leggere su uno schermo piccolo. L'elenco mostra gli stessi posti, piano per piano e scrivania per scrivania.

<p><img src="images/user-reserve-list.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In [Prenota](https://fdittgen-png.github.io/deskilo/#/reserve), tocchi **Vista elenco**, il pulsante accanto al menu delle viste.
2. Trovi il posto. Ogni riga lo nomina e indica se è libero, prenotato o suo.
3. Tocchi **Prenota** su una riga libera per aprire la scheda di prenotazione.
4. Per tornare al disegno, tocchi **Vista piantina**.

**Da sapere**

- L'elenco segue il giorno e l'orario che ha scelto, esattamente come la piantina.
- Con preferiti e valutazioni attivati, ogni riga riporta anche un cuore (**Aggiungi ai preferiti**) e delle stelle.

**Vedi anche:** [Scegliere il giorno e l'orario](#scegliere-il-giorno-e-lorario) · [La scheda di prenotazione](#la-scheda-di-prenotazione)

<!-- anchor: user.reserve.when -->
### Scegliere il giorno e l'orario

**Destinatari:** Membro · Amministratore · Proprietario

Vuole prenotare per un altro giorno, o per un orario che non è adesso. Le due righe di comandi in alto nell'hub indicano che cosa guarda e quando.

<p><img src="images/user-reserve-when.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Tocchi la data, per esempio 14 maggio, e scelga un giorno nel calendario. Può guardare fino a un anno in avanti.
2. Scelga l'orario. Se il suo spazio prenota per mezze giornate, tocchi **Mattina**, **Pomeriggio** o **Giornata intera**. Se prenota a ore o su una fascia oraria libera, tocchi il primo orario per impostare **Dalle** e il secondo per impostare **Alle**.
3. Legga la riga sotto i comandi: indica il giorno, il periodo e le ore nel fuso orario dello spazio e, se diverso, nel suo.
4. Per tornare a oggi, tocchi **Adesso**.

**Da sapere**

- I comandi che vede dipendono dalle regole dello spazio: alcuni spazi prenotano per mezze giornate, altri solo per giornate intere, altri a qualsiasi ora su una griglia.
- Su un telefono i pulsanti delle parti di giornata sono piccole icone di una mezza giornata o di una giornata intera. Tenga premuta un'icona per leggerne il nome e le ore.
- La piantina risponde per l'orario che ha scelto: un posto mostrato libero è libero per tutta la durata.
- Dove le prenotazioni sono per mezza giornata, il periodo da cui parte è quello abituale, impostato in [Periodo di prenotazione predefinito](#periodo-di-prenotazione-predefinito).

**Vedi anche:** [L'hub Prenota e la piantina](#lhub-prenota-e-la-piantina) · [Prenotare un posto](#prenotare-un-posto)

<!-- anchor: user.reserve.day-view -->
### Vista giornaliera

**Destinatari:** Membro · Amministratore · Proprietario

Vuole vedere chi è dove durante la giornata, non solo in un istante. La vista **Giorno** dispone ogni posto come una riga lungo le ore.

<p><img src="images/user-reserve-day-view.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In [Prenota](https://fdittgen-png.github.io/deskilo/#/reserve), apra il menu delle viste, che all'inizio indica **Piantina**, e scelga **Giorno**.
2. Scelga il giorno con il pulsante della data. Scelga un piano con i chip sopra le righe: **Tutti i piani** o un piano.
3. Legga le barre. Ognuna è una prenotazione, con il nome di chi la occupa; le sue risaltano con il colore di **Mia**.
4. Tocchi un tratto libero di una riga per prenotare quel posto nell'orario che ha scelto. Tocchi la sua prenotazione per aprirne i dettagli; tocchi quella di un'altra persona per vedere chi la occupa e fino a quando.

**Da sapere**

- Un giorno di chiusura è disegnato come chiuso e non può essere prenotato.
- Il menu dietro il comando **Vista** contiene anche **Settimana** e **Mese**.

**Vedi anche:** [Vista settimanale](#vista-settimanale) · [Modificare o annullare una prenotazione](#modificare-o-annullare-una-prenotazione)

<!-- anchor: user.reserve.week-view -->
### Vista settimanale

**Destinatari:** Membro · Amministratore · Proprietario

Vuole trovare una mattina o un pomeriggio libero nei prossimi giorni. La vista **Settimana** mostra i posti sul lato e i giorni della settimana in orizzontale.

<p><img src="images/user-reserve-week-view.it.b8fa17aa9.jpg" width="420"></p>

**Passaggi**

1. Apra il menu delle viste e scelga **Settimana**.
2. Trovi il suo giorno. Ogni giorno ha due celle affiancate, la mattina e il pomeriggio. Una cella piena mostra l'iniziale di chi la occupa.
3. Tocchi una cella vuota per prenotare quella metà della giornata su quel posto.
4. Tocchi il nome di un giorno in alto per passare a quel giorno nella vista **Giorno**.

**Da sapere**

- I giorni chiusi sono in grigio e portano un segno di chiusura.
- Scelga **Tutti i piani** o un piano con i chip sopra la griglia.

**Vedi anche:** [Vista giornaliera](#vista-giornaliera) · [Vista mensile](#vista-mensile)

<!-- anchor: user.reserve.month-view -->
### Vista mensile

**Destinatari:** Membro · Amministratore · Proprietario

Vuole sapere quali giorni hanno ancora posto. La vista **Mese** conta i posti liberi per ogni giorno.

<p><img src="images/user-reserve-month-view.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra il menu delle viste e scelga **Mese**.
2. Legga ogni giorno: il numero di posti liberi sul totale, per esempio 6/6. I giorni chiusi indicano **Chiuso**.
3. Tocchi un giorno per aprirlo nella vista **Giorno**, dove vede chi ha prenotato.

**Da sapere**

- Il conteggio riguarda tutti i piani dello spazio.
- Oggi è cerchiato.

**Vedi anche:** [Giorni di chiusura e festivi](#giorni-di-chiusura-e-festivi) · [Vista giornaliera](#vista-giornaliera)

<!-- anchor: user.reserve.book -->
### Prenotare un posto

**Destinatari:** Membro · Amministratore · Proprietario

Vuole un posto per un certo giorno e un certo orario. Dalla piantina bastano pochi tocchi: il giorno, l'orario, il posto e una conferma.

[Simulazione in inglese](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=it-desk) · Guarda la prenotazione della scrivania 14 dal punto di vista di North Desk. I nomi degli allievi di Willow Yoga restano riservati.

**Passaggi**

1. Apra [Prenota](https://fdittgen-png.github.io/deskilo/#/reserve) e scelga il giorno e l'orario, come descritto in [Scegliere il giorno e l'orario](#scegliere-il-giorno-e-lorario).
2. Scelga il piano, se il suo spazio ne ha più di uno.
3. Tocchi un posto libero. La scheda di prenotazione si apre su di esso.
4. Controlli la riga che indica il posto e il periodo, modifichi ciò che serve e tocchi **Prenota**.
5. Un messaggio conferma la prenotazione. Tocchi **Dettagli** nel messaggio per aprire la nuova prenotazione.

**Da sapere**

- Nulla viene prenotato finché non tocca **Prenota**.
- Se il posto è stato preso un secondo prima, l'app Le dice così invece di prenotarlo due volte.
- Se la connessione si interrompe dopo il suo tocco, la schermata **La sua richiesta di prenotazione** le permette di verificare che cosa è successo, di riprendere la stessa richiesta o di lasciarla perdere. Una richiesta non viene mai prenotata due volte.
- In un giorno di chiusura la piantina indica **Chiuso in questo giorno** e propone il successivo giorno di apertura.

**Vedi anche:** [La scheda di prenotazione](#la-scheda-di-prenotazione) · [Le regole che incontra quando prenota](#le-regole-che-incontra-quando-prenota)

<!-- anchor: user.reservations.booking-sheet -->
### La scheda di prenotazione

**Destinatari:** Membro · Amministratore · Proprietario

Ha toccato un posto libero e la scheda si apre. Mostra ciò che sta per prenotare e le permette di regolarlo prima di confermare. La scheda si limita a proporre: le regole dello spazio vengono verificate quando conferma.

<p><img src="images/user-reservations-booking-sheet.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Legga il riepilogo: lo spazio di lavoro, il piano, la scrivania e il posto, per chi è la prenotazione, il giorno, le ore e la ripetizione.
2. Regoli il periodo. Con le mezze giornate, tocchi **Mattina**, **Pomeriggio** o **Giornata intera**. Su una griglia oraria, imposti **Dalle** e **Fino alle**; su una griglia al minuto un cursore chiamato **Durata** imposta la lunghezza. Se sposta **Dalle**, la durata resta e **Fino alle** si sposta con essa, fino alla prenotazione seguente o alla fine della giornata.
3. Apra **Altre opzioni** per ripetere la prenotazione.
4. Se vuole, aggiunga il posto ai preferiti con il cuore, oppure lo valuti con le stelle.
5. Tocchi **Prenota**.

**Da sapere**

- Se il periodo scelto non è consentito, una riga rossa sotto il periodo ne spiega il motivo e **Prenota** resta in grigio.
- Sotto la Sua scelta si legge che cosa usa questa prenotazione: mezze giornate del piano, per esempio «Nel piano: 13 di 46 mezze giornate usate», mezze giornate di un carnet, oppure l'importo di ciò che è fuori dal piano. Quando il piano non ne ammette altre, lo dice nello stesso punto, con il passo seguente. Se prenota per un'altra persona, il suo nome sta davanti. Una ripetizione lo dice per ogni mese.
- Quando manca un dato, per esempio perché Lei non può vedere i carnet del membro, la scheda dice che l'importo si trova nell'estratto conto.
- Se un'altra prenotazione segue sullo stesso posto, la scheda indica che il posto è prenotato da quell'ora e ferma la sua prenotazione lì.
- Gli amministratori vedono **Prenota per** e, per bloccare un posto, **Gestisci risorsa**.
- Quando il periodo scelto comprende questo momento, compare un interruttore **Check-in immediato**, disattivato per impostazione predefinita.

**Vedi anche:** [Fare il check-in subito quando è già sul posto](#fare-il-check-in-subito-quando-è-già-sul-posto) · [Ripetere una prenotazione](#ripetere-una-prenotazione) · [Prenotare per un'altra persona](#prenotare-per-unaltra-persona)

<!-- anchor: user.reserve.walk-up -->
### Fare il check-in subito quando è già sul posto

**Destinatari:** Membro · Amministratore · Proprietario

È in piedi davanti a un posto libero e vuole occuparlo subito. Nella piantina di oggi la scheda di prenotazione offre due azioni affiancate.

<p><img src="images/user-reserve-walk-up.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Prenota](https://fdittgen-png.github.io/deskilo/#/reserve) su oggi, senza altro orario scelto, e tocchi un posto libero.
2. In cima alla scheda scelga **Prenota** o **Check-in adesso**.
3. **Prenota** mantiene il periodo che ha scelto. **Check-in adesso** passa al periodo in corso e la segna come presente.
4. Tocchi **Check-in** per confermare.

**Da sapere**

- Il check-in si ferma dove inizia la prenotazione successiva su quel posto, e la scheda Le dice così.
- Un check-in sul posto deve iniziare oggi.
- Dove le prenotazioni sono per mezza giornata, il check-in termina con la mezza giornata in corso, oppure con la giornata quando il suo periodo abituale è la giornata intera.

**Vedi anche:** [Check-in e check-out](#check-in-e-check-out) · [Le regole che incontra quando prenota](#le-regole-che-incontra-quando-prenota)

<!-- anchor: user.reserve.whole-space -->
### Prenotare un'intera scrivania, una sala o un piano

**Destinatari:** Membro · Amministratore · Proprietario

Ha bisogno dell'intero tavolo, dell'intera sala o dell'intero piano, per una riunione o per una giornata. Gli spazi predisposti a questo scopo possono essere prenotati per intero.

<p><img src="images/user-reserve-whole-space.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Sulla piantina, tocchi due volte la scrivania, la sala o il piano vuoto. Per un piano può anche toccare **Prenota il piano**, il pulsante sotto il selettore del piano.
2. La scheda indica lo spazio, il periodo e il **Prezzo per mezza giornata** quando c'è.
3. Tocchi **Check-in** per occuparlo subito, oppure **Prenota** per prenotarlo per il periodo mostrato.
4. Nella scheda di prenotazione che si apre, scelga il periodo e tocchi **Prenota**.

**Da sapere**

- Un membro ha bisogno del diritto di prenotare spazi interi; i proprietari e gli amministratori ce l'hanno. Senza di esso la scheda indica **Non è autorizzato a prenotare un tavolo, ufficio o piano intero.**
- Uno spazio intero non può essere prenotato se uno dei suoi posti è occupato in quel periodo, e nessun posto può essere prenotato mentre il suo tavolo, la sua sala o il suo piano sono prenotati per intero.
- Dove il proprietario richiede un'approvazione, la prenotazione di uno spazio intero blocca subito lo spazio e attende i convalidatori; se la rifiutano, viene annullata.

**Vedi anche:** [Quando una prenotazione è in attesa di conferma](#quando-una-prenotazione-è-in-attesa-di-conferma) · [Scansionare un codice spazio](#scansionare-un-codice-spazio)

<!-- anchor: user.reserve.for-someone -->
### Prenotare per un'altra persona

**Destinatari:** Amministratore · Proprietario

Vuole prenotare un posto a nome di un membro. Gli amministratori possono scegliere il membro nella scheda di prenotazione.

<p><img src="images/user-reserve-for-someone.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Tocchi un posto libero in [Prenota](https://fdittgen-png.github.io/deskilo/#/reserve) per aprire la scheda di prenotazione.
2. Apra **Prenota per** e scelga il membro.
3. Il riepilogo ora indica **Prenotazione per** quel membro e il pulsante diventa **Invia per conferma**.
4. Tocchi **Invia per conferma**. Un messaggio indica che la richiesta è stata inviata al membro per conferma.

**Da sapere**

- Per una persona senza account il pulsante dice **Prenota**: non può confermare, quindi la prenotazione vale subito e un messaggio dice per chi è.
- Il membro deve accettare prima che la prenotazione esista. Trova la richiesta nel suo Calendario e nelle sue notifiche.
- Una prenotazione fatta per un'altra persona non ha mai il check-in e non può ripetersi.
- Il campo **Prenota per** compare solo se il proprietario consente agli amministratori di prenotare per i membri. Per un piano intero, è il proprietario a decidere chi può assegnarlo.

**Vedi anche:** [Quando una prenotazione è in attesa di conferma](#quando-una-prenotazione-è-in-attesa-di-conferma) · [Le decisioni che la aspettano nel Calendario](#le-decisioni-che-la-aspettano-nel-calendario)

<!-- anchor: user.reserve.series -->
### Ripetere una prenotazione

**Destinatari:** Membro · Amministratore · Proprietario

Si siede nello stesso posto ogni martedì, oppure ogni giorno feriale per un mese. Una prenotazione ripetuta crea tutte le date in una volta.

<p><img src="images/user-reserve-series.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra la scheda di prenotazione su un posto libero e sul primo giorno che vuole.
2. Apra **Altre opzioni**.
3. In **Ripeti**, scelga **Ogni giorno**, **Ogni giorno feriale** o **Ogni settimana**. L'impostazione predefinita è **Non si ripete**.
4. Imposti **Ripeti fino al**, l'ultima data. La scheda propone quattro settimane in avanti.
5. Tocchi **Prenota**. Una finestra Le dice quante prenotazioni sono state create.

**Da sapere**

- Le date che non è stato possibile prenotare sono elencate nella finestra e saltate. Le altre restano valide.
- Per annullare una prenotazione ripetuta, apra una delle sue date e scelga **Annulla questa occorrenza** o **Annulla questa e le successive**.
- Può anche trasformare una singola prenotazione in una ripetuta da **Modifica orario** nei suoi dettagli.
- La ripetizione non è offerta quando prenota per un'altra persona.

**Vedi anche:** [Modificare o annullare una prenotazione](#modificare-o-annullare-una-prenotazione) · [La scheda di prenotazione](#la-scheda-di-prenotazione)

<!-- anchor: user.reserve.policies -->
### Le regole che incontra quando prenota

**Destinatari:** Membro · Amministratore · Proprietario

Ha provato a prenotare e l'app ha detto di no, oppure si chiede che cosa sia consentito. Il suo proprietario stabilisce le regole dello spazio; ecco ciò che ne vede.

| Regola | Che cosa vede |
|---|---|
| Orari e giorni di apertura | La piantina e le viste seguono la giornata lavorativa, dalle 08:00 alle 17:00 per impostazione predefinita, con la divisione delle mezze giornate alle 12:00. Un giorno chiuso indica **Chiuso in questo giorno**. |
| Fuori dagli orari di apertura | Dipende dallo spazio. Disattivato: **Le prenotazioni fuori dagli orari di apertura non sono consentite.** Solo spontanee: può fare il check-in sul posto ma non prenotare in anticipo. Libero: consentito, mai conteggiato né addebitato. A pagamento: consentito e conteggiato come utilizzo, tranne in un giorno in cui ha già una prenotazione ordinaria. |
| Prenotazioni nel passato | Una prenotazione in un giorno già concluso viene rifiutata, a meno che il proprietario consenta le prenotazioni passate: **Questa prenotazione è interamente nel passato.** Prima, nello stesso giorno, viene registrata come visita passata. |
| Limiti | Una prenotazione ha un orizzonte massimo (**Troppo lontano**, 90 giorni per impostazione predefinita), una durata minima e una massima (**Troppo breve**, **Troppo lunga**) e termina nel giorno in cui inizia. |
| Un posto alla volta | Per impostazione predefinita può avere una sola prenotazione in un dato periodo: **Ha già una prenotazione in quel periodo**. Un amministratore può consentirne di più. |
| Limite di prenotazioni | **Limite di prenotazioni raggiunto** quando ha il numero massimo di prenotazioni aperte che le è consentito. |
| Giorni del suo piano | Quando i giorni del suo piano finiscono, si applica l'impostazione del proprietario per Lei: le prenotazioni possono fermarsi, può esserLe chiesto di acquistare un pacchetto, oppure i giorni in più vengono addebitati. La scheda di prenotazione lo dice prima che Lei tocchi **Prenota**. |

**Passaggi**

1. Quando un periodo viene rifiutato, legga la riga rossa sotto di esso nella scheda di prenotazione.
2. Cambi il giorno, l'orario o il posto, oppure si rivolga a un amministratore.
3. Se i suoi giorni sono esauriti, apra [Denaro](https://fdittgen-png.github.io/deskilo/#/money) per vedere il suo piano e, dove offerto, tocchi **Richiedi mezze giornate extra**.

**Da sapere**

- Le stesse regole valgono sulla piantina, nell'hub Prenota, su un codice scansionato e al chiosco a muro.
- L'app verifica un periodo prima di offrirlo, perciò la maggior parte dei rifiuti compare nella scheda e non dopo il suo tocco.

**Vedi anche:** [Regole di prenotazione](#regole-di-prenotazione) · [Prenotazioni simultanee](#prenotazioni-simultanee) · [Limite di prenotazioni](#limite-di-prenotazioni)

<!-- anchor: user.reserve.closed-days -->
### Giorni di chiusura e festivi

**Destinatari:** Membro · Amministratore · Proprietario

Vuole sapere perché un giorno non può essere prenotato. Il suo spazio è chiuso in alcuni giorni della settimana e nei giorni di chiusura aggiunti dal proprietario, come i festivi.

<p><img src="images/user-reserve-closed-days.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Scelga il giorno in [Prenota](https://fdittgen-png.github.io/deskilo/#/reserve). Un giorno chiuso mostra un banner, **Chiuso in questo giorno**.
2. Tocchi la scorciatoia nel banner, che indica « Mostra » e il successivo giorno di apertura, per andarci.
3. In **Mese**, i giorni chiusi indicano **Chiuso**; in **Settimana** sono in grigio con un segno; in **Giorno** sono contrassegnati come chiusi, sotto la voce di legenda **Giorno chiuso**.
4. Nel Calendario, i giorni chiusi sono ombreggiati e un giorno che il proprietario ha chiuso per un motivo lo indica.

**Da sapere**

- In un giorno chiuso i posti portano il simbolo di blocco e non possono essere prenotati né usati per il check-in.
- I giorni festivi compaiono esattamente come qualsiasi altro giorno di chiusura.

**Vedi anche:** [Vista mensile](#vista-mensile) · [Giorni di chiusura](#giorni-di-chiusura) · [Giorni di apertura](#giorni-di-apertura)

<!-- anchor: user.reserve.check-in -->
### Check-in e check-out

**Destinatari:** Membro · Amministratore · Proprietario

Arriva al suo posto e più tardi se ne va. Il check-in dice che è presente; il check-out libera ciò che non Le serve più.

<p><img src="images/user-reserve-check-in.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Prenota](https://fdittgen-png.github.io/deskilo/#/reserve), trovi il giorno della sua prenotazione e tocchi il suo posto, quello contrassegnato da **Mia**.
2. Tocchi **Check-in**. Se è in grigio, indica quando si apre, per esempio « Il check-in apre il 14 maggio ».
3. Quando se ne va, tocchi di nuovo il suo posto e tocchi **Check-out**. Il resto della prenotazione viene subito liberato per gli altri.
4. La prenotazione indica allora **Completata: uscita registrata alle** e l'ora.

**Da sapere**

- Il check-in si apre 15 minuti prima dell'inizio, oppure un passo di griglia prima quando la griglia è più larga. Dove le prenotazioni sono per mezza giornata, per giorno o per ora effettiva, si apre per l'intera giornata della prenotazione.
- Si chiude quando la prenotazione termina: **Questa prenotazione è terminata — il check-in non è più possibile.**
- Se risulta ancora presente altrove, faccia prima il check-out lì.
- Con il check-in e il check-out automatici attivi, una prenotazione senza check-in o check-out si completa da sola una volta passato il suo orario. Senza, una prenotazione senza check-in indica **Questo periodo è finito senza check-in.**
- Al chiosco a muro fa il check-in con il suo badge; vedi [Il suo badge](#il-suo-badge) e [Check-in con badge NFC](#check-in-con-badge-nfc).

**Vedi anche:** [Scansionare un codice spazio](#scansionare-un-codice-spazio) · [Modificare o annullare una prenotazione](#modificare-o-annullare-una-prenotazione)

<!-- anchor: user.reserve.scan -->
### Scansionare un codice spazio

**Destinatari:** Membro · Amministratore · Proprietario

È davanti a una scrivania, a una sala o a un posto che porta una scheda QR, oppure a una sedia con un tag NFC. La scansione mostra che cosa può fare lì, senza cercare nella piantina.

<p><img src="images/user-reserve-scan.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In [Prenota](https://fdittgen-png.github.io/deskilo/#/reserve), tocchi **Scansiona un codice spazio**, l'icona dello scanner in alto nella schermata.
2. Punti la fotocamera sulla scheda, oppure digiti il numero stampato in **Codice** e tocchi **Conferma**. Avvicini il telefono al tag NFC di una sedia, dove il dispositivo lo supporta.
3. Per un posto, scelga **Check-in**, **Prenota** o **Check-out**, le stesse azioni del chiosco, senza il passaggio del badge.
4. Per un tavolo, un ufficio o un piano, la scheda mostra il suo stato, il suo periodo e il suo **Prezzo per mezza giornata**; tocchi **Check-in**, **Prenota** o **Mostra sulla pianta**.

**Da sapere**

- Se lo spazio è occupato da qualcun altro, la scheda dice chi è e propone di scrivergli.
- Un codice che non appartiene a questo spazio di lavoro indica **Non è un codice spazio di questo workspace.** Uno spazio rimosso indica **Questo codice non corrisponde più a nessuno spazio qui.**
- In un browser la fotocamera non è disponibile: digiti invece il codice. Un tag NFC identifica solo i posti.
- L'icona dello scanner compare solo quando il suo spazio usa i codici QR.

**Vedi anche:** [Prenotare un'intera scrivania, una sala o un piano](#prenotare-unintera-scrivania-una-sala-o-un-piano) · [Check-in e check-out](#check-in-e-check-out)

<!-- anchor: user.reserve.change -->
### Modificare o annullare una prenotazione

**Destinatari:** Membro · Amministratore · Proprietario

I suoi piani sono cambiati. Può spostare una prenotazione, accorciarla, prolungarla o annullarla, finché non è stata usata.

<p><img src="images/user-reserve-change.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra la prenotazione: la tocchi nella vista **Giorno** o **Settimana**, nel Calendario, oppure tocchi **Dettagli** nel messaggio che segue una prenotazione.
2. Per una prenotazione non ancora iniziata, tocchi **Modifica orario** per scegliere un altro periodo, oppure **Annulla prenotazione** per eliminarla. Nel Calendario può anche [trascinarla sul nuovo orario](#spostare-o-prolungare-una-prenotazione-nel-calendario).
   Una prenotazione di un posto offre anche **Cambia posto**: tocchi un posto libero sulla pianta e la prenotazione vi viene spostata in un solo passaggio, con il suo orario. Non si annulla nulla, quindi il posto che aveva non va perso lungo la strada.
3. Per una prenotazione ripetuta, scelga **Annulla questa occorrenza** o **Annulla questa e le successive**.
4. Per una prenotazione in cui ha fatto il check-in, **Restare più a lungo** e **Terminare prima** compaiono quando le regole dello spazio consentono una fine più tarda o più precoce. L'inizio non si sposta.
5. Per una prenotazione già iniziata, con check-in o conclusa, e se il suo spazio consente le richieste di eliminazione, tocchi **Richiedi eliminazione**, indichi un motivo se lo desidera e tocchi **Invia richiesta**.

**Da sapere**

- **Richiedi eliminazione** non elimina nulla: un proprietario o un amministratore decide se il check-in è stato solo dimenticato, nel qual caso la prenotazione resta, oppure se la prenotazione non è mai stata usata, nel qual caso viene rimossa.
- Un amministratore, o chi ha il diritto di gestire le prenotazioni, fa lo stesso con la prenotazione di un'altra persona: dalla pianta, dal Calendario o dalla pagina del membro si apre la stessa scheda. Indica di chi è la prenotazione e offre **Modifica orario**, **Cambia posto** e **Annulla prenotazione**. Il membro viene avvisato. Una prenotazione in affitto si può così solo annullare.
- Se l'affitto di una prenotazione è già su una fattura, l'app nomina quella fattura prima dell'annullamento.
- Una prenotazione che attende una decisione conserva fino ad allora il suo posto e i suoi orari. Si può annullare.
- Dove le prenotazioni di una scrivania intera, di una sala o di un piano richiedono un'approvazione, una prenotazione di questo tipo non riceve più tempo: fare una nuova prenotazione.
- **Mostra sulla pianta** porta al posto sulla piantina.

**Vedi anche:** [Check-in e check-out](#check-in-e-check-out) · [Salvare una prenotazione nel proprio calendario](#salvare-una-prenotazione-nel-proprio-calendario) · [Ripetere una prenotazione](#ripetere-una-prenotazione)

<!-- anchor: user.reserve.awaiting -->
### Quando una prenotazione è in attesa di conferma

**Destinatari:** Membro · Amministratore · Proprietario

Una prenotazione o una richiesta indica **in attesa di conferma**. Non significa che qualcosa sia andato storto: qualcuno deve ancora dire di sì.

**Passaggi**

1. Guardi che cosa è in attesa: il Calendario lo elenca con le parole **in attesa di conferma**, e una decisione che Le è destinata sta in **Avvisi**. La prenotazione stessa mostra **In attesa di una decisione** nel Calendario, nelle Sue prenotazioni e nella pagina del membro.
2. Se spetta a Lei decidere, tocchi lì **Accetta** o la croce.
3. Se sta aspettando qualcun altro, non Le serve fare nulla; la risposta arriva come notifica e nel Calendario.

Che cosa attende una conferma:

- Una prenotazione fatta per Lei da un amministratore: la conferma Lei.
- La prenotazione di uno spazio intero, quando il proprietario chiede ai convalidatori di approvarla. Lo spazio resta bloccato nell'attesa e un rifiuto annulla la prenotazione.
- Una richiesta di eliminare una prenotazione già iniziata, con check-in o conclusa.

**Da sapere**

- Chi può convalidare e quanti devono essere d'accordo è una regola del proprietario; vedi [Regole di convalida](#regole-di-convalida-ambito-per-ambito).
- Una richiesta mostra il suo avanzamento, per esempio 1/2 convalide, e poi il suo esito: convalidata, rifiutata, respinta o scaduta.

**Vedi anche:** [Prenotare per un'altra persona](#prenotare-per-unaltra-persona) · [Le decisioni che la aspettano nel Calendario](#le-decisioni-che-la-aspettano-nel-calendario)

<!-- anchor: user.reserve.calendar -->
### La scheda Calendario

**Destinatari:** Membro · Amministratore · Proprietario

Vuole tutto ciò che ha una data in un unico posto: le Sue prenotazioni, le lezioni, gli avvisi, i messaggi, i pagamenti in scadenza. Il Calendario mostra ogni cosa nel suo giorno e alla sua ora, e ogni voce apre la propria origine.

<p><img src="images/user-reserve-calendar.it.b800f8256.jpg" width="280"></p>

**Passaggi**

1. Apra [Calendario](https://fdittgen-png.github.io/deskilo/#/calendar). **Il mio calendario** contiene le Sue date; **Posti** mostra chi ha quale posto. Chi pianifica i corsi ha anche **Corsi**.
2. Si sposti con le frecce, oppure scorra di lato sul telefono. **Oggi** La riporta al giorno di oggi.
3. Tocchi una voce per aprirla: una prenotazione apre i suoi dettagli, un messaggio la sua conversazione, una fattura la sua scheda.
4. Per prenotare, tocchi un orario libero in **Posti**: **Nuova prenotazione** si apre con il posto e l'ora.

**Da sapere**

- Tutti nello spazio vedono le prenotazioni in **Posti**, perché la piantina mostra l'occupazione a tutti. I messaggi e il denaro restano privati per Lei e per le persone che le regole dello spazio autorizzano.
- Con il permesso sulle finanze o sui membri apre il calendario di un altro membro in **Filtri**. Ciò che il server non consente è nominato sopra i giorni e non sembra mai un giorno vuoto.
- Il lavoro di progetto sta nel Calendario nel suo giorno e apre il suo progetto: il lavoro con un'ora a quell'ora, un evento senza ora in testa al suo giorno. Se emette fatture dalle Vendite, vede il lavoro di tutta l'azienda. Gli altri membri di un team vedono i propri eventi e tempi, che portano alla pagina **Tempo**.
- Il Suo spazio può limitare il Calendario alle prenotazioni oppure a un elenco.

**Vedi anche:** [Giorno, settimana, mese ed elenco nel Calendario](#giorno-settimana-mese-ed-elenco-nel-calendario) · [Spostare o prolungare una prenotazione nel Calendario](#spostare-o-prolungare-una-prenotazione-nel-calendario) · [Salvare una prenotazione nel proprio calendario](#salvare-una-prenotazione-nel-proprio-calendario)

<!-- anchor: user.reserve.calendar-views -->
### Giorno, settimana, mese ed elenco nel Calendario

**Destinatari:** Membro · Amministratore · Proprietario

Vuole vedere un giorno, una settimana o un mese a colpo d'occhio, oppure leggerli come elenco.

<p><img src="images/user-reserve-calendar-views.it.b800f8256.jpg" width="280"></p>

**Passaggi**

1. Scelga **Giorno**, **3 giorni**, **Settimana** o **Mese** sopra i giorni. Dove c'è poco spazio, le scelte stanno dietro il pulsante **Vista**.
2. Scelga la forma: **Calendario** mette le voci sulle loro ore, **Elenco** le mette una sotto l'altra e, in **Posti**, **Per posto** dà una riga a ogni posto.
3. In **Mese**, tocchi un giorno: sul telefono le sue voci stanno sotto il mese, sul computer si apre il giorno.
4. I giorni e gli orari di chiusura sono ombreggiati; un giorno chiuso per un motivo lo indica.

**Da sapere**

- Le voci della stessa ora stanno una accanto all'altra. Quando un giorno ne contiene più di quante ce ne stiano, un numero dice quante; lo tocchi per vederle tutte.
- Il Calendario mostra anche la data di scadenza di un pagamento e ogni spesa programmata in scadenza.
- Con la tastiera: T va a oggi, D, W e M scelgono giorno, settimana e mese, A l'elenco. Le frecce vanno da una voce all'altra e Invio ne apre una.
- Tenga premuto Ctrl e giri la rotellina del mouse per ingrandire o ridurre le ore.

**Vedi anche:** [La scheda Calendario](#la-scheda-calendario) · [Giorni di chiusura e festivi](#giorni-di-chiusura-e-festivi)

<!-- anchor: user.reserve.calendar-move -->
### Spostare o prolungare una prenotazione nel Calendario

**Destinatari:** Membro · Amministratore · Proprietario

I Suoi piani sono cambiati. Prenda la prenotazione nel Calendario e la metta dove deve stare; nel frattempo non viene annullato nulla.

**Passaggi**

1. Apra [Calendario](https://fdittgen-png.github.io/deskilo/#/calendar) e mostri i giorni che Le servono.
2. Trascini la prenotazione sul nuovo giorno o sulla nuova ora. Sul telefono la tenga premuta finché si solleva, poi la sposti.
3. Per allungarla o accorciarla, ne tiri la fine.
4. Per un altro posto, scelga **Per posto** in **Posti** e trascini la prenotazione sulla riga di quel posto.
5. Un messaggio conferma il nuovo orario. **Annulla** rimette la prenotazione al suo posto.

**Da sapere**

- Mentre la tiene, il Calendario dice se va bene. Se il posto è occupato o lo spazio è chiuso, non cambia nulla.
- Lei sposta le Sue prenotazioni. Chi ha il diritto di gestire le prenotazioni sposta quelle di tutti; l'app chiede prima, perché il membro viene avvisato.
- Una prenotazione già iniziata mantiene l'inizio e il posto. Quella in attesa di una decisione e quella in affitto restano come sono.
- Con la tastiera: la barra spaziatrice prende la prenotazione, le frecce la portano, con Maiusc solo la fine, la barra spaziatrice la posa ed Esc la rimette a posto.

**Vedi anche:** [Modificare o annullare una prenotazione](#modificare-o-annullare-una-prenotazione) · [Giorno, settimana, mese ed elenco nel Calendario](#giorno-settimana-mese-ed-elenco-nel-calendario)

<!-- anchor: user.reserve.calendar-decisions -->
### Le decisioni che la aspettano nel Calendario

**Destinatari:** Membro · Amministratore · Proprietario

Le è stato chiesto di confermare qualcosa. Il numero su **Avvisi** nel Calendario dice quante decisioni La aspettano.

<p><img src="images/user-reserve-calendar-decisions.it.b800f8256.jpg" width="280"></p>

**Passaggi**

1. Apra [Calendario](https://fdittgen-png.github.io/deskilo/#/calendar) e scelga **Avvisi**. Ogni decisione in attesa è una scheda con un breve testo e la data di invio.
2. Legga la scheda. Può mostrare quante convalide ha, per esempio 1/2 convalide.
3. Tocchi **Accetta** per approvare, oppure la croce per rifiutare.

**Da sapere**

- Una volta data la risposta, la decisione resta nell'elenco con il suo esito.
- Se il Suo Calendario non ha **Avvisi**, le decisioni stanno sopra **Il mio calendario**, sotto **Da decidere**.

**Vedi anche:** [Quando una prenotazione è in attesa di conferma](#quando-una-prenotazione-è-in-attesa-di-conferma) · [Regole di convalida](#regole-di-convalida-ambito-per-ambito)

<!-- anchor: user.reserve.calendar-filters -->
### Filtrare il Calendario

**Destinatari:** Membro · Amministratore · Proprietario

Cerca solo prenotazioni, oppure una sola sala. **Filtri** mostra ciò che Le serve e lascia fuori il resto.

<p><img src="images/user-reserve-calendar-filters.it.b800f8256.jpg" width="280"></p>

**Passaggi**

1. Apra **Il mio calendario**, **Posti** o **Corsi** e tocchi **Filtri**.
2. In **Il mio calendario** scelga uno o più tipi, come **Prenotazioni**, **Lezioni** o **Scadenze**; **Tutti** mostra ogni tipo. In **Posti** scelga il livello, il tipo di posto, il membro o lo stato; in **Corsi** la lezione, il professionista o la sala.
3. Ciò che ha scelto sta sopra i giorni. Tocchi la sua croce per toglierlo. Se arriva da un singolo luogo, per esempio dal contratto di locazione, vi sta **Luogo** con il suo nome.

**Da sapere**

- I tipi offerti dipendono da ciò che il Suo spazio ha attivato, per esempio le convalide.
- Con le lezioni attive, **Lezioni** mostra le lezioni che ha prenotato, che attende o che tiene, con sala e orario. Ne tocchi una per aprirla.
- Un link alla pagina apre gli stessi giorni nella stessa vista.

**Vedi anche:** [La scheda Calendario](#la-scheda-calendario) · [Giorno, settimana, mese ed elenco nel Calendario](#giorno-settimana-mese-ed-elenco-nel-calendario)

<!-- anchor: user.reserve.calendar-file -->
### Salvare una prenotazione nel proprio calendario

**Destinatari:** Membro · Amministratore · Proprietario

Vuole una prenotazione, o tutto ciò che è sullo schermo, nel calendario del Suo telefono o del Suo computer. L'app scrive un file di calendario standard che Google, Outlook, Apple e altri importano.

<p><img src="images/user-reserve-calendar-file.it.b800f8256.jpg" width="280"></p>

**Passaggi**

1. Per una prenotazione, la apra e tocchi **Salva file calendario**. Legga l'anteprima: l'**Evento**, **Quando**, **Luogo**, **Stato** e il nome del **File**. Apra **Contenuto del file** per leggere il file stesso.
2. Tocchi **Salva**. L'app salva il file, di solito nella cartella dei download, e Le dice dove; lo apra con il Suo calendario.
3. Per tutto ciò che è sullo schermo, apra il [Calendario](https://fdittgen-png.github.io/deskilo/#/calendar), scelga i giorni e i filtri e tocchi **Salva come file di calendario** nel menu sopra i giorni.

**Da sapere**

- Il file di una prenotazione contiene l'orario, il posto, il nome dello spazio di lavoro e se la prenotazione è confermata o annullata. Nessun importo, nessun nome, nessun indirizzo e-mail. Il file del Calendario dice ciò che dice lo schermo, nomi e importi compresi.
- È un'istantanea: se una prenotazione cambia più tardi, un file già salvato non cambia.
- Se la prenotazione è cambiata tra l'anteprima e **Salva**, non viene scritto nulla e l'anteprima si aggiorna.
- Il Suo proprietario può disattivare questa funzione.

**Vedi anche:** [Modificare o annullare una prenotazione](#modificare-o-annullare-una-prenotazione) · [La scheda Calendario](#la-scheda-calendario)

<!-- anchor: user.collaborate.overview -->
## Collaborare: membri, richieste, messaggi e la rete più ampia

In questo capitolo:
- [L'elenco dei membri](#lelenco-dei-membri) e [la pagina di un membro](#la-pagina-di-un-membro)
- [Scrivere a un membro](#scrivere-a-un-membro)
- [Eventi e conferme](#eventi-e-conferme), [accettare o rifiutare](#accettare-o-rifiutare-una-richiesta) e [Cosa ti aspetta](#cosa-ti-aspetta)
- [Regole di convalida, ambito per ambito](#regole-di-convalida-ambito-per-ambito) (amministratori e proprietari)
- [Messaggi](#messaggi), [nuove conversazioni e gruppi](#avviare-una-conversazione-o-un-gruppo), [richieste di messaggio](#richieste-di-messaggio) e [blocco](#bloccare-qualcuno)
- [Notifiche](#notifiche)
- [Scopri](#scopri), [il suo profilo pubblico](#il-suo-profilo-pubblico) e [le sue visite come ospite](#le-sue-visite-come-ospite)

<!-- anchor: user.collaborate.directory -->
### L'elenco dei membri

**Destinatari:** Membro · Amministratore · Proprietario

Vuole vedere chi c'è nel suo spazio di lavoro, chi è presente oggi e chi sta per arrivare.

<p><img src="images/user-collaborate-directory.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Membri](https://fdittgen-png.github.io/deskilo/#/directory) dal menu (o dalla barra in basso se ha scelto lo stile di navigazione classico).
2. Legga ogni scheda: foto o iniziali, nome, badge del ruolo (**Proprietario** o **Amministratore**; i semplici membri non ne hanno), la riga di stato della persona e due piccoli chip.
3. Legga i chip. Il primo riguarda la prenotazione: **Con check-in** con il posto, **Prenotato ora**, oppure la prenotazione successiva (giorno, ora, posto). Il secondo indica **Online**, oppure quando la persona è stata vista l'ultima volta.
4. Tocchi una scheda per aprire [la pagina del membro](#la-pagina-di-un-membro).
5. Trascini l'elenco verso il basso per aggiornarlo.

**Da sapere**

- Sono elencati solo i membri attivi, in ordine alfabetico.
- L'elenco non mostra alcun indirizzo e-mail. Gli amministratori e i proprietari trovano una persona con il suo indirizzo e lo leggono nella pagina di quella persona. I membri non vedono alcun indirizzo: tra membri, il contatto resta su scelta.
- I gruppi WhatsApp destinati a lei stanno sopra l'elenco. Un tocco apre il gruppo in WhatsApp; nel menu della riga ci sono **Ci sono già** e **Il link non funziona**.
- Se dice **Ci sono già**, il suo nome viene dato più avanti a chi gestisce i gruppi quando il gruppo non è più destinato a lei. DesKilo lo chiede prima di annotarlo.

**Vedi anche:** [La pagina di un membro](#la-pagina-di-un-membro) · [Scrivere a un membro](#scrivere-a-un-membro)

<!-- anchor: user.collaborate.member-page -->
### La pagina di un membro

**Destinatari:** Membro · Amministratore · Proprietario

Vuole sapere se un collega c'è, quando verrà la prossima volta e come raggiungerlo.

<p><img src="images/user-collaborate-member-page.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Tocchi una scheda in [Membri](https://fdittgen-png.github.io/deskilo/#/directory).
2. Legga la scheda in alto: foto, ruolo, presenza e la riga di stato della persona. Più in basso vede da quanto tempo è membro.
3. Legga **In questo momento**: se la persona ha fatto il check-in, ha una prenotazione in questo minuto, oppure quando è la sua prossima prenotazione. Tocchi una prenotazione per aprirla.
4. Usi i pulsanti: **Messaggi**, **Chatta su WhatsApp** e, per gli amministratori, **E-mail**.

**Da sapere**

- **Contatti** mostra un numero WhatsApp solo se la persona ha scelto di condividerlo.
- Dove può vederli, le cifre sul denaro (fatture aperte, pagamenti, mese in corso) si trovano nella stessa pagina. Vede sempre le sue; quelle di un'altra persona solo con il diritto di vedere le finanze.
- Gli amministratori e i proprietari hanno anche un'area **Gestisci** con **Iscrizione**, **Regole di prenotazione**, **Fatturazione** e **Badge e accesso**, ogni riga con il suo valore attuale.

**Vedi anche:** [Scrivere a un membro](#scrivere-a-un-membro) · [Le azioni sul membro](#le-azioni-sul-membro)

<!-- anchor: user.collaborate.contact -->
### Scrivere a un membro

**Destinatari:** Membro · Amministratore · Proprietario

Vuole chiedere qualcosa a un collega senza lasciare lo spazio di lavoro.

<p><img src="images/user-collaborate-contact.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Membri](https://fdittgen-png.github.io/deskilo/#/directory), tocchi una scheda per aprire la pagina del membro e poi tocchi **Messaggi**.
2. Scriva nel campo **Il suo messaggio**.
3. Tocchi **Invia**.

**Da sapere**

- I messaggi si leggono dal più vecchio al più recente, sotto i separatori dei giorni. Una spunta sotto il suo messaggio significa che è stato consegnato; una doppia spunta blu significa che è stato letto.
- Tocchi i **…** accanto a un fumetto per le azioni sul messaggio (reagire con una emoji, contrassegnare con una stella, copiare, modificare entro 15 minuti, inoltrare, eliminare). Il pulsante con la graffetta allega una prenotazione o uno spazio; l'altra persona vede un link che lo apre.
- Serve la funzione **Notifiche tra membri** del suo spazio di lavoro.

**Vedi anche:** [Messaggi](#messaggi)

<!-- anchor: user.collaborate.events -->
### Eventi e conferme

**Destinatari:** Membro · Amministratore · Proprietario

Vuole vedere che cosa è successo nello spazio di lavoro e che cosa attende una risposta.

<p><img src="images/user-collaborate-events.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Tocchi **Eventi** nella barra in alto (l'icona del vassoio con un numero), oppure apra [Eventi](https://fdittgen-png.github.io/deskilo/#/events) dal menu. La pagina si apre su **Avvisi**.
2. Legga **Da decidere** in cima: le richieste che hanno bisogno di Lei. Ciò che attende un'altra persona è ripiegato sotto **In attesa di altre persone**; lo tocchi per vedere chi.
3. Legga il flusso sotto. Ogni riga dice che cosa è successo; una clessidra significa in sospeso, una spunta verde significa confermato. Le righe di denaro mostrano chi le ha convalidate e quando.
4. Tocchi **Filtra** e restringa il flusso con i chip: **Tutti**, **Messaggi**, **Prenotazione**, **Check-in**, **Denaro**, **Membri**, poi **Non letti** o **Letti**.
5. Tocchi **Tipo**, **Data** o **Membro** accanto a **Raggruppa per** per raccogliere il flusso in gruppi; tocchi il simbolo dei gruppi per tornare all'elenco semplice.

**Da sapere**

- Un evento viene creato ogni volta che qualcosa viene prenotato, modificato o annullato, che un pagamento o una spesa viene registrato, che vengono richieste mezze giornate extra o un'eliminazione, che un ruolo cambia o che qualcuno aderisce.
- I membri vedono i propri eventi; gli amministratori e i proprietari vedono quelli di tutti.
- Il suo filtro viene ricordato. Il pulsante Filtra dice quanti chip sono attivi. Il numero sul pulsante Eventi è ciò che Lei deve decidere più ciò che è nuovo; la pagina mostra lo stesso numero.
- **Apri i miei messaggi**, accanto al filtro, la porta alle sue [conversazioni](#messaggi).

**Vedi anche:** [Accettare o rifiutare una richiesta](#accettare-o-rifiutare-una-richiesta) · [Regole di convalida](#regole-di-convalida-ambito-per-ambito)

<!-- anchor: user.collaborate.accept -->
### Accettare o rifiutare una richiesta

**Destinatari:** Membro · Amministratore · Proprietario

Qualcuno Le ha chiesto di confermare qualcosa e Lei vuole rispondere.

<p><img src="images/user-collaborate-accept.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Eventi](https://fdittgen-png.github.io/deskilo/#/events).
2. Trovi la richiesta sotto **Da decidere**.
3. Tocchi **Accetta**. Oppure tocchi la croce rossa, scriva un **Motivo (facoltativo)** e tocchi **Rifiuta**.

**Da sapere**

- **Il motivo di un rifiuto** si può dare per ogni tipo di richiesta, e può restare vuoto. Chi ha chiesto lo legge accanto alla richiesta, come tutte le altre persone che possono vedere quella richiesta.
- Quando un amministratore fa qualcosa per Lei (prenota un posto, registra un suo pagamento), resta in sospeso finché non conferma. Ciò che fa per sé non ha mai bisogno della sua conferma.
- Nessuno conferma la propria richiesta: attende un'altra persona, oppure l'eccezione prevista dalla regola. L'unica altra eccezione: un proprietario che è l'unica persona a poter decidere la decide ([regole di convalida](#regole-di-convalida-ambito-per-ambito)).
- La Sua richiesta in attesa dice che cosa è stato proposto e **In attesa di:** con i nomi. Se mostra **Ritira**, può riprenderla finché non è decisa: non cambia nulla e nessuno viene più interpellato. Una prenotazione o una spesa si riprende dove è stata fatta; annullando una prenotazione si ritira anche la sua richiesta.
- Se Lei è il proprietario e nessun altro può decidere, la richiesta offre **Decidere da sé**, e l'elenco di ciò che La attende la mostra. La decisione viene registrata come presa da soli. Una persona invitata che non è ancora entrata, un membro in pausa e un membro senza accesso non contano. Appena una seconda persona può decidere, la Sua prossima richiesta la aspetta.
- Su un lato di prova che non è mai stato reale, il proprietario decide la propria richiesta anche se un'altra persona potrebbe farlo: veda [A che cosa serve uno spazio di prova](#a-che-cosa-serve-uno-spazio-di-prova).
- Una prenotazione, un pagamento, un servizio o la rimozione di una registrazione d'uso che Lei inserisce per una persona con un account attende quella persona, anche se è in pausa o se n'è andata. La richiesta lo dice, e Lei può riprenderla.
- Dopo sette giorni senza risposta, un atto che crea o modifica qualcosa (un amministratore che prenota per Lei, ad esempio) viene confermato automaticamente; un'eliminazione, un addebito o il tempo di un membro su un progetto scade invece.
- Una riga può mostrare un avanzamento come « 1/2 convalide » quando la regola ne richiede diverse.

**Vedi anche:** [Eventi e conferme](#eventi-e-conferme) · [Validazioni richieste](#validazioni-richieste)

<!-- anchor: user.collaborate.attention -->
### Cosa ti aspetta

**Destinatari:** Membro · Amministratore · Proprietario

Vuole un unico posto che risponda: oggi c'è qualcosa che ha bisogno di me?

**Passaggi**

1. Apra [Cosa ti aspetta](https://fdittgen-png.github.io/deskilo/#/attention) dal menu. Nella panoramica, **Da fare** mostra le prime cinque righe e dice quante attività sono («5 di 6 attività mostrate»); «Vedi tutte (6)» apre l'elenco intero.
2. Legga il riepilogo in alto («3 cose la aspettano»), poi le righe sotto i loro titoli: **Denaro che esce**, **Una persona che aspetta**, **Lavoro che aspetta**, **Un mese che si chiude**, **Configurazione che non fa ciò che dice** e, per ultimo, **Per lei**. Ogni titolo indica quante righe ha. I ritardi più costosi vengono per primi, e sotto un titolo viene prima ciò che è scaduto o aspetta da più tempo.
3. Tocchi una riga per occuparsene: apre la schermata in cui si fa il lavoro.

**Da sapere**

- Questa schermata esiste solo se il suo spazio di lavoro ha attivato la funzione **Cosa la aspetta**; senza di essa l'indirizzo riporta alla pagina iniziale, e la panoramica mostra le sue prime righe senza «Vedi tutte».
- Una riga rappresenta un tipo di lavoro: «Ammettere 2 persone che chiedono di entrare» è una riga per due persone, mentre ogni richiesta da confermare è una riga a sé. Quando non c'è nulla in attesa, la schermata indica **Niente la aspetta**.
- Vede solo il lavoro che può fare: una riga richiede che la sua funzione sia attiva e il permesso della schermata che apre. Oltre alle richieste da confermare e alle persone che chiedono di entrare, l'elenco raccoglie il denaro (documenti d'acquisto da decidere, posti a lezione da pagare, movimenti bancari da abbinare, dichiarazioni IVA da presentare, rapporti di regolamento e fatture elettroniche del fornitore da esaminare, il «Da fare» della fatturazione), il magazzino (articoli al punto di riordino, conteggi da approvare o da fare, trasferimenti da ricevere) e le persone (richieste sui dati personali, collegamenti chiesti da altre aziende).
- **Per lei** raccoglie il suo lavoro in questa azienda, dopo tutto ciò che l'azienda aspetta: un posto a lezione offerto a lei, da prendere prima che l'offerta scada (apre le lezioni); una sua prenotazione ancora senza risposta (apre la pagina delle prenotazioni, che interroga di nuovo il server); i suoi documenti di questa azienda ancora da pagare, e quello in scadenza per primo decide dove sta la riga (apre le sue finanze per questa azienda); le richieste di messaggio da accettare o ignorare (aprono i suoi messaggi); e il suo accesso agli assistenti che termina presto. Un membro senza nessun altro permesso vede solo questa sezione.
- Quando non è stato possibile leggere una parte dell'elenco, una riga sopra i titoli lo dice («Non è stato possibile leggere 1 parte: potrebbe mancare qualcosa»); tocchi la riga di quella parte per rileggerla. Il resto dell'elenco viene mostrato comunque.
- Elenca anche la configurazione non completata: «Da configurare: …» per ogni area obbligatoria dell'elenco di configurazione che non è pronta (solo per chi configura lo spazio), e «… funzioni attivate attendono «…»» quando una funzione spenta ne trattiene altre. Un tocco apre la schermata in cui si configura, oppure **Funzionalità**.

**Vedi anche:** [Eventi e conferme](#eventi-e-conferme)

<!-- anchor: user.validation.overview -->
### Regole di convalida, ambito per ambito

**Destinatari:** Proprietario

Decide, per ogni tipo di atto, se una persona deve prima confermarlo e chi.

<p><img src="images/user-validation-overview.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Regole di convalida](https://fdittgen-png.github.io/deskilo/#/validation) (si trova anche nelle Impostazioni).
2. Legga i tre gruppi: **Denaro**, **Prenotazioni** e **Persone e ruoli**. Ognuno indica che cosa resta invariato finché l'atto non è accettato.
3. Legga una scheda da sinistra a destra: qualcuno chiede, le persone che possono convalidare, ha effetto. Una scheda indica **Eredita la predefinita** o **Personalizzata**.
4. Tocchi una scheda per modificarne la regola. Tocchi **Regola predefinita** per cambiare ciò che ogni altra scheda eredita.

**Da sapere**

- Una regola copre atti come pagamenti, spese, servizi, mezze giornate extra, eliminazioni di prenotazioni, prenotazioni, check-in in ritardo a un corso, sostituti per una sessione, cambi di ruolo, nuovi membri, fatture, rimborsi e modifiche di abbonamento.
- Ogni decisione è un evento: chi ha deciso, quando e su che cosa. Nulla viene convalidato in silenzio.
- Il banner in alto vale per ogni regola: **Nessuno convalida il proprio**. Un proprietario che è l'unica persona a poter decidere lo fa, e viene registrato.
- Ogni scheda dice chi può decidere ora: **Possono decidere ora:** con i nomi, oppure **Solo Lei: decide sul proprio**. Una regola che chiede più persone di quante ne ha resta come l'ha scritta, e la sua scheda lo dice, per esempio «2 approvazioni, ma solo 1 persona può approvare».
- Serve il permesso di configurare le regole di convalida; i proprietari ce l'hanno sempre.

**Vedi anche:** [Validazioni richieste](#validazioni-richieste) · [La matrice dei ruoli](#la-matrice-dei-ruoli)

<!-- anchor: user.validation.required-count -->
### Validazioni richieste

**Destinatari:** Proprietario

Sceglie quante persone devono confermare prima che l'atto vada a buon fine.

<p><img src="images/user-validation-required-count.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Tocchi una scheda in [Regole di convalida](https://fdittgen-png.github.io/deskilo/#/validation).
2. Tocchi il più o il meno accanto a **Validazioni richieste**.
3. Tocchi **Salva**.

**Da sapere**

- Una è il caso abituale; due è frequente per il denaro.
- Se chiede più validazioni di quante siano le persone che possono darle, la scheda avverte **Validatori idonei insufficienti.** e non salva: una regola che nessuno può soddisfare bloccherebbe l'atto per sempre.

**Vedi anche:** [Chi può convalidare](#chi-può-convalidare)

<!-- anchor: user.validation.who-may -->
### Chi può convalidare

**Destinatari:** Proprietario

Sceglie quali persone sono autorizzate a dare la conferma.

<p><img src="images/user-validation-who-may.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Tocchi una scheda in [Regole di convalida](https://fdittgen-png.github.io/deskilo/#/validation).
2. Sotto **Chi convalida**, scelga **Admin**, **Persone designate** o **Tutti i membri**.
3. Per **Admin**, lasci attivo **Gli admin possono validare** e scelga **Tutti gli admin** oppure tocchi i nomi di amministratori specifici. Lo disattivi e convalidano solo i proprietari.
4. Per **Persone designate**, scelga esattamente le persone che vuole.
5. Tocchi **Salva**.

**Da sapere**

- Il proprietario può sempre convalidare.
- Un elenco nominativo è una scelta deliberata: chi in seguito diventa amministratore non vi viene aggiunto.
- La scelta dell'ambito compare quando il suo spazio di lavoro ha attivato la funzione degli ambiti di convalida; altrimenti una regola funziona con gli amministratori.

**Vedi anche:** [È richiesto un proprietario](#è-richiesto-un-proprietario)

<!-- anchor: user.validation.owner-required -->
### È richiesto un proprietario

**Destinatari:** Proprietario

Per alcuni atti l'approvazione di un amministratore da sola non basta.

<p><img src="images/user-validation-owner-required.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Tocchi una scheda in [Regole di convalida](https://fdittgen-png.github.io/deskilo/#/validation).
2. Attivi **Il proprietario deve sempre validare**.
3. Tocchi **Salva**.

**Da sapere**

- Almeno una delle conferme proviene allora da un proprietario, qualunque sia il numero richiesto. La scheda mostra « e il proprietario, sempre ».

**Vedi anche:** [Validazioni richieste](#validazioni-richieste) · [Un proprietario può confermare la propria richiesta](#un-proprietario-può-confermare-la-propria-richiesta)

<!-- anchor: user.validation.owner-self -->
### Un proprietario può confermare la propria richiesta

**Destinatari:** Proprietario

Altri potrebbero decidere e Lei, come proprietario, vuole comunque risolvere le proprie richieste. Se è solo nel Suo spazio non serve alcun interruttore: la richiesta offre **Decidere da sé**.

<p><img src="images/user-validation-owner-self.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Tocchi una scheda in [Regole di convalida](https://fdittgen-png.github.io/deskilo/#/validation).
2. Attivi **La proprietà può convalidare il proprio**.
3. Tocchi **Salva**.

**Da sapere**

- Disattivato, la richiesta di un proprietario attende qualcun altro, a meno che nessun altro possa deciderla e la regola chieda una sola persona: allora la decide il proprietario, e viene registrato. Attivato, il proprietario la risolve anche quando qualcun altro potrebbe farlo.
- È un'eccezione del solo proprietario: un amministratore non convalida mai il proprio atto.
- L'interruttore compare quando il suo spazio di lavoro ha attivato la funzione della catena di convalida.

**Vedi anche:** [Convalida automatica della richiesta di un proprietario](#convalida-automatica-della-richiesta-di-un-proprietario)

<!-- anchor: user.validation.sequential -->
### Una dopo l'altra

**Destinatari:** Proprietario

Vuole che le conferme vengano raccolte in ordine, così che la seconda persona veda la decisione della prima.

<p><img src="images/user-validation-sequential.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Tocchi una scheda in [Regole di convalida](https://fdittgen-png.github.io/deskilo/#/validation).
2. Attivi **Una dopo l’altra**.
3. Tocchi **Salva**.

**Da sapere**

- La convalida successiva viene richiesta una volta superata la precedente, e il percorso di convalida numera ogni passaggio.
- È più lento; lo usi quando l'ordine conta.
- Sulle regole di denaro può anche impostare **Solo oltre questo importo**: gli importi inferiori si applicano subito. L'importo è nella valuta del Suo spazio, con i suoi decimali. Un testo che non è un importo non viene salvato.

**Vedi anche:** [Validazioni richieste](#validazioni-richieste)

<!-- anchor: user.validation.auto-validate-owner -->
### Convalida automatica della richiesta di un proprietario

**Destinatari:** Proprietario

Non vuole una notifica per una questione già chiusa.

<p><img src="images/user-validation-auto-validate-owner.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In [Regole di convalida](https://fdittgen-png.github.io/deskilo/#/validation), tocchi la scheda **Eliminazione prenotazione**.
2. Attivi **I proprietari eliminano senza validazione**.
3. Tocchi **Salva**.

**Da sapere**

- La richiesta di eliminazione di un proprietario si risolve allora da sola e resta contrassegnata **Convalidato automaticamente** nel flusso, così il percorso resta continuo.
- Questo interruttore esiste solo sulla regola **Eliminazione prenotazione** ed è disattivato per impostazione predefinita.

**Vedi anche:** [Convalida automatica della richiesta di un amministratore](#convalida-automatica-della-richiesta-di-un-amministratore)

<!-- anchor: user.validation.auto-validate-admin -->
### Convalida automatica della richiesta di un amministratore

**Destinatari:** Proprietario

Vuole che gli amministratori eliminino le proprie prenotazioni senza attendere.

<p><img src="images/user-validation-auto-validate-admin.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In [Regole di convalida](https://fdittgen-png.github.io/deskilo/#/validation), tocchi la scheda **Eliminazione prenotazione**.
2. Attivi **Gli admin eliminano senza validazione**.
3. Tocchi **Salva**.

**Da sapere**

- È indipendente dall'interruttore del proprietario: ogni proprietario è anche un amministratore, quindi un solo interruttore non potrebbe dire « proprietari sì, amministratori no ».
- Disattivato per impostazione predefinita, e solo per le eliminazioni di prenotazioni.

**Vedi anche:** [Convalida automatica della richiesta di un proprietario](#convalida-automatica-della-richiesta-di-un-proprietario)

<!-- anchor: user.collaborate.messages -->
### Messaggi

**Destinatari:** Tutti

Vuole tutte le sue conversazioni in un unico elenco, a qualunque attività o server appartengano.

<p><img src="images/user-collaborate-messages.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Messaggi](https://fdittgen-png.github.io/deskilo/#/me/messages) in Io.
2. Legga ogni riga: con chi è la conversazione, a che cosa appartiene (un'attività nel suo colore, « Da persona a persona » o « Gruppo »), l'ultimo messaggio e il conteggio dei non letti. In cima sta ciò che ha fissato, poi vengono **Oggi**, **Ieri** e **Prima**.
3. Restringa l'elenco con **Tutti**, **Non letti** o **Archiviati**, con una sola attività, oppure con **Da persona a persona**. Digiti qualche lettera in **Cerca** per trovare una conversazione o le parole di un messaggio.
4. Tenga premuta una riga, oppure ci faccia clic con il tasto destro del mouse, per **Fissa in alto**, **Silenzia le notifiche**, **Segna come non letto** o **Archivia**.
5. Tocchi una riga per aprire la conversazione. Su uno schermo largo si apre accanto all'elenco. Tenga premuto un messaggio per usare **Contrassegna** o **Inoltra** o per copiarlo; i suoi può anche cambiarli con **Modifica** o eliminarli.

**Da sapere**

- **Contrassegnati**, nel menu a tre puntini in alto, elenca i messaggi che ha contrassegnato con una stella.
- Le conversazioni dei suoi altri server collegati compaiono nello stesso elenco, con il nome del server.
- Solo le persone di una conversazione possono aprirla; i proprietari e gli amministratori di un'attività non possono leggerla. I messaggi non sono cifrati end-to-end: chi gestisce il server su cui vive una conversazione può tecnicamente accedervi. Veda [I suoi dati, i suoi diritti](#i-suoi-dati-i-suoi-diritti).
- Un messaggio che ha scritto mostra una spunta quando è consegnato e una doppia spunta colorata una volta letto. Una conversazione archiviata conserva la sua cronologia. Una silenziata resta muta ma viene comunque conteggiata.
- Dallo spazio di lavoro, **Apri i miei messaggi** (in Avvisi) porta qui.
- In una conversazione a due, **Continua su WhatsApp** apre WhatsApp con il numero dell'altra persona, se le permette di vederlo. Prima legge e cambia il testo. DesKilo non sa che cosa vi scrive.
- Una conversazione di gruppo legata a un gruppo WhatsApp mostra **Continua su WhatsApp** alle persone a cui quel gruppo è destinato. Lei cambia il testo, lo copia e lo incolla nel gruppo. Gli ultimi messaggi vanno con il testo solo se attiva **Portare gli ultimi messaggi**. Chi amministra la conversazione sceglie il gruppo nei dettagli, in **Gruppo WhatsApp**.
- Tornando in DesKilo può annotare di aver continuato lì, o scrivere ciò che è stato concordato. Senza la sua risposta non viene scritto nulla.
- Se non vede alcun numero, può chiederlo una volta alla settimana e condividere insieme il suo solo con quella persona. **Il Suo numero è condiviso**, nella conversazione, permette di ritirarlo.

**Vedi anche:** [Scrivere a un membro](#scrivere-a-un-membro) · [Avviare una conversazione o un gruppo](#avviare-una-conversazione-o-un-gruppo)

<!-- anchor: user.collaborate.messages-new -->
### Avviare una conversazione o un gruppo

**Destinatari:** Tutti

Vuole scrivere a qualcuno di nuovo, o a più persone insieme.

<p><img src="images/user-collaborate-messages-new.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. In [Messaggi](https://fdittgen-png.github.io/deskilo/#/me/messages), tocchi **Nuova conversazione**.
2. Digiti un nome: le persone compaiono fin dalla prima lettera.
3. Tocchi la persona; la conversazione si apre.
4. Per un gruppo, scelga **Nuovo gruppo** nel menu a tre puntini in alto, gli dia un **Nome del gruppo**, **Aggiungi persone** e tocchi **Crea gruppo**.

<p><img src="images/user-collaborate-messages-group.it.bee5c9eb1.jpg" width="280"></p>

**Da sapere**

- Trova le persone che hanno scelto di essere raggiungibili: ciascuna decide sotto **Chi può scrivermi?**.
- In un gruppo, tocchi il suo nome per vedere i membri; un amministratore può aggiungere o rimuovere persone, rinominarlo o consentire di scrivere solo agli amministratori (**Solo gli admin possono scrivere**). Chiunque può **Esci dal gruppo**.
- Un messaggio lungo è limitato a 4000 caratteri.
- Uno spazio compare una sola volta. Se Lei ne condivide solo il lato di prova, il suo nome porta il segno **Prova**, come ogni conversazione al suo interno.
- Chi gestisce i membri legge anche quante persone dello spazio non hanno un account: non ricevono messaggi. **Invitarle** le elenca, **Scrivere un’e-mail** apre il Suo programma di posta con i loro indirizzi in copia nascosta.

**Vedi anche:** [Richieste di messaggio](#richieste-di-messaggio)

<!-- anchor: user.collaborate.message-requests -->
### Richieste di messaggio

**Destinatari:** Tutti

Qualcuno da cui non aveva scelto di ricevere messaggi Le ha scritto, e Lei decide che cosa succede.

**Passaggi**

1. Apra [Messaggi](https://fdittgen-png.github.io/deskilo/#/me/messages). **Richieste di messaggio** compare sopra le sue conversazioni quando ce n'è una.
2. Legga il primo messaggio.
3. Tocchi **Accetta** per trasformarlo in una conversazione, **Ignora** per nasconderlo, oppure **Blocca** per interrompere ogni contatto.

**Da sapere**

- La pagina lo dice chiaramente: queste persone sono al di fuori di quelle da cui ha scelto di essere raggiungibile e non vengono informate di ciò che decide.
- Chi può scriverle per primo si imposta in [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account), sotto **Chi può scrivermi?**.

**Vedi anche:** [Bloccare qualcuno](#bloccare-qualcuno) · [Chi può vedere i miei dati](#privacy-chi-può-vedere-i-miei-dati)

<!-- anchor: user.collaborate.block -->
### Bloccare qualcuno

**Destinatari:** Tutti

Vuole che una persona smetta di vederla e di scriverle.

<p><img src="images/user-collaborate-me-privacy--blocked.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Tocchi **Blocca** su una richiesta di messaggio, oppure **Blocca questa persona** in una conversazione.
2. Confermi.
3. Per annullare, apra [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account), vada a **Persone bloccate** e tocchi **Sblocca** accanto al nome.

**Da sapere**

- Il blocco funziona in entrambe le direzioni: nessuno dei due vede né raggiunge l'altro.
- La persona non viene avvisata.

**Vedi anche:** [Richieste di messaggio](#richieste-di-messaggio)

<!-- anchor: user.collaborate.notifications -->
### Notifiche

**Destinatari:** Tutti

Vuole sapere che cosa la avvisa e, se preferisce, disattivare gli avvisi su questo dispositivo.

<p><img src="images/user-collaborate-notifications.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Privacy e dati](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Usi l'interruttore **Notifiche push su questo dispositivo** per attivare o disattivare le notifiche push.
3. Per silenziare una conversazione, la tenga premuta in [Messaggi](https://fdittgen-png.github.io/deskilo/#/me/messages) e scelga **Silenzia le notifiche**.

**Da sapere**

- Viene avvisato delle richieste in attesa della sua conferma e dei messaggi: nel feed e sulla campanella, con una push quando la sua installazione ha configurato le push e, nell'app installata (non nel browser), con un promemoria sul suo dispositivo 15 minuti prima di una prenotazione per la quale non ha ancora fatto il check-in.
- DesKilo non invia e-mail proprie: le sole e-mail sono quelle del suo account (conferma di iscrizione, reimpostazione della password).
- La campanella e l'icona dell'app mostrano lo stesso numero: le sue conferme in sospeso, le novità che non ha ancora aperto e i messaggi non letti rivolti a tutto lo spazio. I messaggi diretti sono contati in [Messaggi](https://fdittgen-png.github.io/deskilo/#/me/messages).
- Disattivate, l'app continua a funzionare; nulla viene inviato a questo dispositivo. Non ci sono interruttori separati per categoria. Se il suo sistema blocca le notifiche dell'app, le consenta nelle impostazioni di sistema. Un browser che ha ricevuto un no non lo chiede più: le consenta nelle impostazioni della pagina, accanto al suo indirizzo.

**Vedi anche:** [Eventi e conferme](#eventi-e-conferme) · [I suoi dati, i suoi diritti](#i-suoi-dati-i-suoi-diritti)

<!-- anchor: user.collaborate.discover -->
### Scopri

**Destinatari:** Tutti

Vuole trovare le attività che si pubblicano e scrivere ai loro gestori.

<p><img src="images/user-collaborate-discover.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Scopri](https://fdittgen-png.github.io/deskilo/#/me/discover) in Io.
2. Digiti una città, un servizio o un nome nel campo di ricerca in alto, oppure scelga un tipo di attività sulla riga sottostante.
3. Passi dall'**Elenco** alla **Mappa** e viceversa. Sulla mappa, tocchi un segnaposto o faccia scorrere le schede per andare da un posto all'altro.
4. Tocchi un posto per leggerne la pagina pubblica: descrizione, indirizzo, contatti, sito web, piantina pubblica. Su uno schermo largo si apre accanto all'elenco.
5. Usi **Invia un messaggio**, il pulsante della chat accanto a un gestore, **Chiedi di entrare** o **Entra**, secondo ciò che l'attività offre. Il segnalibro conserva un posto per dopo: **Salvati** mostra solo quei posti.

**Da sapere**

- Compaiono solo le attività il cui proprietario ha scelto **Visibile nella directory pubblica**. Se nessuna corrisponde, la pagina lo dice e propone di tornare indietro.
- Scrivere a qualcuno o chiedere di aderire la collega prima al server di quell'attività e le chiede conferma prima di inviare qualsiasi cosa.
- I suoi messaggi con persone su altri server compaiono in [Messaggi](#messaggi); gestisca quei server sotto **Server collegati** in [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account).
- I proprietari pubblicano la propria pagina dalle proprie impostazioni.
- Un'attività di prova porta il segno **Prova**: lì nulla è prenotato o fatturato davvero. Un'attività pubblicata insieme al suo lato di prova appare una sola volta, come quella reale.

**Vedi anche:** [Trovare uno spazio](#trovare-uno-spazio) · [Avviare una conversazione o un gruppo](#avviare-una-conversazione-o-un-gruppo)

<!-- anchor: user.collaborate.availability-search -->
### Cerca disponibilità

**Destinatari:** Tutti

Vuole sapere quali delle attività elencate in Scopri hanno una postazione, una sala, un posto auto o un ufficio libero per Lei, e confrontarne i prezzi.

**Passaggi**

1. Cerchi in [Scopri](https://fdittgen-png.github.io/deskilo/#/me/discover) le attività da interpellare.
2. Tocchi i tre puntini in alto e scelga **Cerca disponibilità presso queste attività**.
3. Scelga **Cosa**, **Per quante persone** e le date (domani, se non le cambia), poi tocchi **Cerca**. Tocchi **Interrompi** per tenere solo ciò che è già arrivato.
4. Legga la risposta di ogni attività sotto il suo nome: **Disponibile**, **Disponibile, prezzo di listino**, **Nessun posto in queste date**, **Non risponde a questa ricerca**, **Non ha risposto** o **Risposta scaduta: cerchi di nuovo**.
5. Tocchi **Apri** accanto a un'offerta per leggere la pagina dell'attività e prenotare lì. Le risposte restano aperte dietro quella pagina.

**Da sapere**

- Ogni attività risponde per sé. Una ricerca non prenota nulla: l'attività conferma orari, regole e approvazione quando prenota.
- I prezzi stanno fianco a fianco solo quando valgono per la stessa cosa: la stessa unità, ciò che si offre, per quante persone, chi può usufruirne, lo stesso trattamento fiscale e i costi. **Il più economico** indica il prezzo preventivato più basso ancora valido; un'offerta che non si può confrontare dice perché.
- Quando un'attività non risponde, la pagina dice che la ricerca è incompleta. Non è mai la stessa cosa di nessun posto.
- L'installazione decide se questa ricerca è offerta.

<!-- anchor: user.collaborate.public-profile -->
### Il suo profilo pubblico

**Destinatari:** Tutti

Vuole che le persone esterne ai suoi spazi possano leggere qualche parola su di Lei.

<p><img src="images/user-collaborate-me-privacy--public-profile.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account) e vada a **Chi mi vede**.
2. Attivi **Profilo pubblico** e confermi **Pubblica**.
3. Tocchi **Copia il link** e lo condivida.
4. Lo disattivi in qualsiasi momento per ritirarlo.

**Da sapere**

- Chiunque abbia il link, connesso o no, legge il suo nome. La sua professione e la sua presentazione compaiono solo finché **Professione e biografia** è mostrato a **Chiunque abbia effettuato l'accesso**. I recapiti, la presenza e gli spazi restano privati.
- Un link a un profilo ritirato o sconosciuto indica **Questo profilo non è pubblico.**
- **Come mi vedono gli altri** mostra in anteprima ciò che vede ciascun pubblico.

**Vedi anche:** [Chi può vedere i miei dati](#privacy-chi-può-vedere-i-miei-dati)

<!-- anchor: user.collaborate.guest-visits -->
### Le sue visite come ospite

**Destinatari:** Tutti

Ha chiesto di visitare uno spazio senza diventarne membro e vuole seguirne l'andamento.

**Passaggi**

1. Apra [I miei posti](https://fdittgen-png.github.io/deskilo/#/me/spaces) e vada a **Le mie visite**. Con **Richieste e visite** compaiono senza i posti.
2. Legga ogni visita: l'attività, il giorno e gli orari, e a che punto è (**Richiesta**, **Confermata**, **Rifiutata**, **Annullata** o **Scaduta**).
3. Per ritirarne una ancora futura, la tocchi, scelga **Annulla questa visita** e confermi.

**Da sapere**

- Una visita non è un'adesione: non dà alcun ruolo né alcun abbonamento.
- L'elenco compare solo quando ha delle visite, e solo dove lo spazio ha attivato la funzione **Visite degli ospiti**.

**Vedi anche:** [Scopri](#scopri)

<!-- anchor: user.settings.overview -->
## Impostazioni e profilo, e i suoi dati

Tutto ciò che è personale in DesKilo si trova in due posti: **Io**, che è suo in ogni spazio di lavoro, e **Impostazioni**, dove un singolo spazio di lavoro conserva ciò che riguarda la sua iscrizione lì. Ciò che è suo sta in una sola pagina di Io, [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account), che si apre dalla sua foto. Questo capitolo percorre entrambi, poi i suoi diritti sulla privacy e la possibilità di gestire un proprio server.

In questo capitolo:
- [Come sono organizzate le Impostazioni](#come-sono-organizzate-le-impostazioni) e [l'interruttore solo per lo spazio](#scegliere-unimpostazione-solo-per-questo-spazio)
- Il suo account: [foto](#il-suo-account-e-la-sua-foto), [dati personali](#dati-personali), [indirizzo](#il-suo-indirizzo), [partita IVA](#la-sua-partita-iva), [condizioni di pagamento](#le-sue-condizioni-di-pagamento), [WhatsApp](#il-suo-numero-whatsapp), [stato](#la-sua-riga-di-stato), [periodo di prenotazione predefinito](#periodo-di-prenotazione-predefinito)
- Il suo badge: [il badge](#il-suo-badge) e [il suo PIN](#il-pin-del-suo-badge)
- Aspetto e lettura dell'app: [lingua](#lingua-dellapp), [tema](#tema), [navigazione](#stile-di-navigazione), [numeri e date](#numeri-e-date), [orologio](#orologio), [fuso orario](#mostra-gli-orari-nel-mio-fuso), [suggerimenti](#ripristinare-i-suggerimenti), [fotocamera frontale](#fotocamera-frontale-per-la-scansione), [account collegati](#account-collegati)
- Privacy e dati personali: [chi può vedere i miei dati](#privacy-chi-può-vedere-i-miei-dati), [chi mi vede](#scegliere-chi-mi-vede), [profilo pubblico](#pubblicare-un-profilo-pubblico), [esportazione](#esportare-i-miei-dati), [cancellazione](#cancellare-i-miei-dati), [richieste sui diritti](#richieste-sui-diritti), [notifiche push](#notifiche-push-su-questo-dispositivo), [segnalazioni di errore](#inviare-le-segnalazioni-di-errore), [i suoi diritti](#i-suoi-dati-i-suoi-diritti)
- [Il suo server](#il-suo-server)

<!-- anchor: user.settings.organisation -->
### Come sono organizzate le Impostazioni

**Destinatari:** Tutti

Vuole sapere dove si trova un'impostazione prima di mettersi a cercarla.

<p><img src="images/user-settings-overview.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Impostazioni](https://fdittgen-png.github.io/deskilo/#/settings). Se il suo spazio di lavoro la chiama **Il mio account**, è la stessa schermata.
2. Resti su **Le mie impostazioni** per tutto ciò che la riguarda. I proprietari e gli amministratori vedono anche **Gestisci spazio**, che contiene la configurazione dello spazio di lavoro; i membri che non amministrano nulla non vedono una seconda scheda.
3. Su un telefono, usi le tre scorciatoie sotto le schede per spostarsi: **Il mio account**, **La mia iscrizione**, **Avanzate**. Su un computer ogni sezione è una scheda della pagina, una accanto all'altra: il suo nome, una riga sulla sua situazione (il suo nome, il suo ruolo) e le sue voci.
4. Apra **Torna a Io** per tornare alla sua pagina Io.

**Da sapere**

- **Il mio account** è una breve scheda: rimanda a Io, dove la sua foto, la lingua, il tema e gli accessi valgono per ogni spazio di lavoro.
- **La mia iscrizione** riguarda solo questo spazio di lavoro: che cosa può fare qui, il suo badge e il suo PIN, il suo stato, il suo periodo di prenotazione predefinito, le sue condizioni di pagamento e i documenti.
- **Avanzate** parte chiusa. Riguarda questo dispositivo: il server, le notifiche push, la fotocamera frontale.
- Sotto le sezioni trova anche **Aiuto**, la versione dell'app, l'informativa sulla privacy e **Esci**.

**Vedi anche:** [L'interruttore solo per lo spazio](#scegliere-unimpostazione-solo-per-questo-spazio) · [Il suo server](#il-suo-server)

<!-- anchor: user.settings.scope -->
### Scegliere un'impostazione solo per questo spazio

**Destinatari:** Tutti

Vuole l'italiano in uno spazio di lavoro e il francese negli altri, oppure un tema scuro in uno solo.

<p><img src="images/user-settings-scope.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Impostazioni](https://fdittgen-png.github.io/deskilo/#/settings) e guardi **Il mio account**.
2. Attivi **Solo per questo spazio**. Le righe della lingua, del tema e dei formati regionali compaiono proprio lì.
3. Cambi ciò che vuole. Vale solo per questo spazio di lavoro.
4. Per annullare, tocchi **Usa i miei valori predefiniti**.

**Da sapere**

- Con l'interruttore disattivato, modifica i suoi valori predefiniti, quelli che valgono ovunque.
- Un'impostazione cambiata solo per questo spazio di lavoro è elencata sotto **In questo spazio** nella scheda.
- L'interruttore riguarda la lingua, l'aspetto e i formati regionali, nient'altro.

**Vedi anche:** [Lingua dell'app](#lingua-dellapp) · [Tema](#tema) · [Numeri e date](#numeri-e-date)

<!-- anchor: user.profile.settings.photo -->
### Il suo account e la sua foto

**Destinatari:** Tutti

Vuole che le persone la riconoscano nell'elenco dei membri, sulla piantina e nei messaggi.

<p><img src="images/user-profile-settings-photo.it.bee5c9eb1.jpg" width="280"></p>
<p><img src="images/user-profile-settings-photo-sheet.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account) in Io. La pagina ha cinque parti: **Profilo**, **Chi mi vede**, **Preferenze**, **Collegamenti** e **Aiuto**. La riga in alto porta a ciascuna.
2. Tocchi **Foto**.
3. Scelga **Scegli una foto** e selezioni un'immagine, oppure scelga **Rimuovi foto**.

**Da sapere**

- La riga indica **Tocchi per aggiungere una foto** finché non ne ha una, poi **Tocchi per cambiare**.
- Chi vede la sua foto lo decide Lei: vedi [Chi mi vede](#scegliere-chi-mi-vede).
- Il suo account è suo in tutti gli spazi di lavoro; la sua posizione in uno spazio si trova nelle sue Impostazioni.

**Vedi anche:** [Profili](#profili-un-account-più-spazi) · [Chi mi vede](#scegliere-chi-mi-vede)

<!-- anchor: user.profile.settings.personal-info -->
### Dati personali

**Destinatari:** Tutti

Vuole che le sue fatture e le sue lettere riportino correttamente il suo nome e i suoi dati.

<p><img src="images/user-profile-settings-personal-info.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account) e tocchi **Dati personali**.
2. Scelga una **Formula di cortesia** se desidera che venga stampata prima del suo nome, poi compili **Nome**, **Cognome**, **Società (facoltativo)**, l'indirizzo, **Telefono** ed **E-mail per i documenti**.
3. Controlli **Sui suoi documenti**, che mostra come verrà stampato.
4. Risponda alle eventuali domande che il suo spazio di lavoro aggiunge sotto il proprio titolo, poi tocchi **Salva**.

**Da sapere**

- Il cognome e la città vengono scritti in maiuscolo, come nella posta ufficiale.
- Un modulo vuoto mostra **Non ancora compilati**.
- Le risposte alle domande del suo spazio di lavoro sono dati personali: fanno parte della sua esportazione e vengono cancellate quando lascia lo spazio.

**Vedi anche:** [Il suo indirizzo](#il-suo-indirizzo) · [La sua partita IVA](#la-sua-partita-iva)

<!-- anchor: user.profile.settings.address -->
### Il suo indirizzo

**Destinatari:** Tutti

Vuole che le fatture siano inviate nel posto giusto.

<p><img src="images/user-profile-settings-address.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account) e tocchi **Dati personali**.
2. Compili **Via e numero**, **CAP** e **Città**.
3. Scelga il suo **Paese**, poi tocchi **Salva**.

**Da sapere**

- Dove il suo spazio di lavoro non usa il modulo dei dati personali, la pagina mostra una riga **Indirizzo** più semplice con una scelta del **Paese**.
- L'indirizzo viene stampato sulle sue fatture.

**Vedi anche:** [Dati personali](#dati-personali)

<!-- anchor: user.profile.settings.vat-id -->
### La sua partita IVA

**Destinatari:** Tutti

Le viene fatturato come impresa e vuole che la fattura riporti la sua partita IVA.

<p><img src="images/user-profile-settings-vat-id.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account) e tocchi **Dati personali**.
2. Digiti il suo numero in **Partita IVA (facoltativo)**.
3. Aggiunga il suo **Identificativo società (facoltativo)** se ne ha uno, poi tocchi **Salva**.

**Da sapere**

- Lo lasci vuoto se è un privato.
- Se una fattura riporta l'IVA dipende da questo numero e dal paese; lo spazio di lavoro applica le proprie regole.

**Vedi anche:** [Dati personali](#dati-personali)

<!-- anchor: user.profile.settings.payment-terms -->
### Le sue condizioni di pagamento

**Destinatari:** Membro

Vuole sapere a quali condizioni le viene fatturato.

<p><img src="images/user-profile-settings-payment-terms.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Impostazioni](https://fdittgen-png.github.io/deskilo/#/settings) e, sotto **La mia iscrizione**, tocchi **Condizioni di pagamento**.
2. Legga l'etichetta: **Predefinita dello spazio**, oppure **Proprie del membro** se le condizioni sono state concordate con Lei.
3. Legga le condizioni: non può modificarle da sé. Per farle cambiare, si rivolga a un amministratore.

**Da sapere**

- Un amministratore o proprietario con il permesso propone una modifica dalla sua scheda di membro: **Richiedi una modifica**, solo i campi da cambiare (un campo lasciato vuoto mantiene la formulazione dello spazio di lavoro), un **Motivo (facoltativo)**, poi **Invia richiesta**.
- Lo spazio di lavoro stabilisce queste condizioni; una modifica segue la sua convalida e si applica una volta convalidata.

**Vedi anche:** [La sua partita IVA](#la-sua-partita-iva)

<!-- anchor: user.profile.settings.whatsapp -->
### Il suo numero WhatsApp

**Destinatari:** Tutti

Vuole che i colleghi possano raggiungerla su WhatsApp, oppure smettere di condividere il numero.

<p><img src="images/user-profile-settings-whatsapp.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account) e tocchi **WhatsApp**.
2. Digiti il suo numero in **Numero WhatsApp**, con il prefisso internazionale.
3. Tocchi **Salva**. Per smettere di condividerlo, svuoti il campo e salvi.

**Da sapere**

- Indica **Non condiviso** finché non lo imposta.
- Chi vede il numero si decide sotto **Chi può vedere i miei recapiti?** in [Chi mi vede](#scegliere-chi-mi-vede).
- Può anche condividere il numero con una sola persona, dalla conversazione con lei, qualunque sia quella scelta. **Condiviso con … persone** in [Chi mi vede](#scegliere-chi-mi-vede) le elenca, ognuna con **Ritira**.

**Vedi anche:** [Chi mi vede](#scegliere-chi-mi-vede)

<!-- anchor: user.profile.settings.status -->
### La sua riga di stato

**Destinatari:** Membro

Vuole una breve riga accanto al suo nome, come « In videochiamata · torno alle 14:00 ».

<p><img src="images/user-profile-settings-status.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Impostazioni](https://fdittgen-png.github.io/deskilo/#/settings) e, sotto **La mia iscrizione**, tocchi **Stato**.
2. Digiti la sua riga in **Stato**.
3. Tocchi **Salva**. Per cancellarla, svuoti il campo e salvi.

**Da sapere**

- È facoltativa e breve; il campo si ferma al suo limite.
- I membri dei suoi spazi di lavoro la vedono nell'elenco dei membri.
- Indica **Nessuno stato** finché non ne scrive uno.

**Vedi anche:** [Chi mi vede](#scegliere-chi-mi-vede)

<!-- anchor: user.profile.settings.default-period -->
### Periodo di prenotazione predefinito

**Destinatari:** Membro

Di solito prenota la stessa mezza giornata e vuole averla già scelta.

**Passaggi**

1. Apra [Impostazioni](https://fdittgen-png.github.io/deskilo/#/settings) e, sotto **La mia iscrizione**, tocchi **Periodo di prenotazione predefinito**.
2. Scelga **Mattina**, **Pomeriggio**, **Giornata intera** o **Nessuna preferenza (giornata intera)**.

**Da sapere**

- Preseleziona soltanto: può comunque cambiare il periodo ogni volta che prenota.
- La riga compare solo quando la configurazione delle prenotazioni del suo spazio di lavoro offre una scelta.

**Vedi anche:** [La scheda di prenotazione](#la-scheda-di-prenotazione)

<!-- anchor: user.profile.settings.badge -->
### Il suo badge

**Destinatari:** Membro

Vuole un badge o una tessera che la identifichi alla porta o al chiosco.

<p><img src="images/user-profile-settings-badge.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Impostazioni](https://fdittgen-png.github.io/deskilo/#/settings) e, sotto **La mia iscrizione**, tocchi **Il mio badge**.
2. Tocchi **Nuovo badge** per ottenere il suo codice QR, poi **Salva come PDF** per stamparlo, oppure tocchi **Registra tessera** e avvicini la sua tessera RFID o NFC al retro del dispositivo.
3. Per ritirare un badge, tocchi **Revoca**.

**Da sapere**

- Un nuovo codice QR viene mostrato una sola volta: lo salvi subito.
- Un badge revocato smette di funzionare subito. Ne emetta uno nuovo invece di cercare il vecchio.
- **Mi fa accedere** è disattivato per impostazione predefinita: un badge che registra il suo check-in non la fa accedere finché non lo attiva, e prima serve un PIN.
- **Nuovo badge** richiede la funzione **Badge QR** e **Registra tessera** la funzione **Badge RFID / NFC**; il suo spazio di lavoro potrebbe offrirne solo una.

**Vedi anche:** [Il PIN del suo badge](#il-pin-del-suo-badge)

<!-- anchor: user.profile.settings.badge-pin -->
### Il PIN del suo badge

**Destinatari:** Membro

Vuole accedere scansionando il suo badge invece di digitare la sua e-mail.

<p><img src="images/user-profile-settings-badge-pin.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Impostazioni](https://fdittgen-png.github.io/deskilo/#/settings) e, sotto **La mia iscrizione**, tocchi **Il mio PIN**.
2. Scelga **Imposta un PIN**, lo inserisca in **Nuovo PIN**, lo ripeta in **Ripetilo** e salvi.
3. Apra **Il mio badge** e attivi **Mi fa accedere** per il badge che vuole.

**Da sapere**

- La riga indica **Nessun PIN** o **PIN impostato**.
- Solo Lei può impostarlo, e nessuno, nemmeno un proprietario, può rileggerlo.
- **Cambia PIN** lo sostituisce; **Rimuovi PIN** disattiva l'accesso con badge per tutti i suoi badge.
- Un badge la fa accedere al proprio spazio. Il proprietario o l'amministratore di un altro spazio accede con la password, non con il badge.

**Vedi anche:** [Il suo badge](#il-suo-badge)

<!-- anchor: user.profile.settings.language -->
### Lingua dell'app

**Destinatari:** Tutti

Vuole l'app nella sua lingua.

<p><img src="images/user-profile-settings-language.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account) e tocchi **Lingua**.
2. Scelga una lingua, oppure **Predefinita di sistema** per seguire il suo telefono.

**Da sapere**

- Vale per ogni spazio di lavoro, a meno che non ne imposti una per un solo spazio con [Solo per questo spazio](#scegliere-unimpostazione-solo-per-questo-spazio).
- Ogni lingua è scritta con il proprio nome, così può sempre trovare la sua.

**Vedi anche:** [Numeri e date](#numeri-e-date)

<!-- anchor: user.profile.settings.theme -->
### Tema

**Destinatari:** Tutti

Vuole l'app più chiara o più scura.

<p><img src="images/user-profile-settings-theme.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account) e tocchi **Tema**.
2. Scelga **Predefinito di sistema**, **Chiaro** o **Scuro**.

**Da sapere**

- **Predefinito di sistema** segue l'interruttore chiaro e scuro del suo telefono.
- Come la lingua, può essere impostato per un solo spazio di lavoro.

**Vedi anche:** [Lingua dell'app](#lingua-dellapp)

<!-- anchor: user.profile.settings.navigation -->
### Stile di navigazione

**Destinatari:** Tutti

Preferisce la barra in basso, oppure il menu che conosce dal web.

**Passaggi**

1. Apra [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account) e tocchi **Navigazione**.
2. Scelga **Predefinito per questo dispositivo**, **Classica: la barra inferiore e il pulsante rotondo** o **Menu: l'hamburger, come sul web**.

**Da sapere**

- La riga è nascosta nella versione web, che usa sempre il menu, e compare solo quando il suo spazio di lavoro la offre.
- Quando la Sua azienda permette di scegliere l'ordine delle attività principali, le Impostazioni di uno spazio mostrano anche **Cosa apre il Suo menu**: metta una delle Sue attività principali per prima su questo dispositivo, oppure mantenga **Come l'ha impostato la Sua azienda**.

**Vedi anche:** [Come sono organizzate le Impostazioni](#come-sono-organizzate-le-impostazioni)

<!-- anchor: user.profile.settings.regional-formats -->
### Numeri e date

**Destinatari:** Tutti

Vuole importi e date scritti come li legge Lei, qualunque sia la lingua dell'app.

<p><img src="images/user-profile-settings-regional-formats.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Regione e formati](https://fdittgen-png.github.io/deskilo/#/formats).
2. Tocchi **Numeri e date** e scelga una regione, oppure **Automatico** per seguire la lingua dell'app.
3. Controlli la riga di anteprima sopra: mostra un importo, una data e un'ora come li vedrà.

**Da sapere**

- È indipendente dalla lingua: un'app in inglese può scrivere date alla francese.
- Può essere impostato per un solo spazio di lavoro con [Solo per questo spazio](#scegliere-unimpostazione-solo-per-questo-spazio).
- La riga compare solo quando il suo spazio di lavoro usa **Regione e formati**.

**Vedi anche:** [Orologio](#orologio)

<!-- anchor: user.profile.settings.clock -->
### Orologio

**Destinatari:** Tutti

Preferisce gli orari su 24 ore o su 12 ore.

<p><img src="images/user-profile-settings-clock.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Regione e formati](https://fdittgen-png.github.io/deskilo/#/formats).
2. Sotto **Orologio**, scelga **Auto**, **24h** o **12h**.

**Da sapere**

- **Auto** fa ciò che fa la sua regione.
- Cambia il modo in cui gli orari sono scritti, mai ciò che significano.
- La riga compare solo quando il suo spazio di lavoro usa **Regione e formati**.

**Vedi anche:** [Mostra gli orari nel mio fuso](#mostra-gli-orari-nel-mio-fuso)

<!-- anchor: user.profile.settings.device-zone -->
### Mostra gli orari nel mio fuso

**Destinatari:** Tutti

È in viaggio e vuole gli orari come li mostra il suo orologio.

<p><img src="images/user-profile-settings-device-zone.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Regione e formati](https://fdittgen-png.github.io/deskilo/#/formats).
2. Attivi **Mostra gli orari nel mio fuso**.

**Da sapere**

- Disattivato, gli orari sono nel fuso dello spazio di lavoro, quello in cui si fanno le prenotazioni. È l'impostazione predefinita.
- Attivato, gli orari seguono il suo dispositivo e sono indicati ovunque differiscano da quelli dello spazio di lavoro.
- La riga compare solo quando il suo spazio di lavoro usa **Regione e formati**.

**Vedi anche:** [Orologio](#orologio)

<!-- anchor: user.profile.settings.restore-hints -->
### Ripristinare i suggerimenti

**Destinatari:** Tutti

Ha nascosto i suggerimenti di aiuto e ora li vuole di nuovo.

<p><img src="images/user-profile-settings-restore-hints.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account) e vada a **Preferenze**.
2. Tocchi **Mostra di nuovo i suggerimenti di aiuto**.

**Da sapere**

- Un messaggio conferma: **I suggerimenti di aiuto saranno mostrati di nuovo.**
- Nient'altro viene reimpostato.
- La riga compare solo quando il suo spazio di lavoro usa i suggerimenti di aiuto.

**Vedi anche:** [Come sono organizzate le Impostazioni](#come-sono-organizzate-le-impostazioni)

<!-- anchor: user.profile.settings.front-camera -->
### Fotocamera frontale per la scansione

**Destinatari:** Tutti

Scansiona i badge con un tablet a muro la cui fotocamera posteriore guarda la parete.

<p><img src="images/user-profile-settings-front-camera.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Impostazioni](https://fdittgen-png.github.io/deskilo/#/settings) e apra **Avanzate**.
2. Attivi **Scansiona con la fotocamera frontale** per usare la fotocamera dal lato dello schermo, oppure lo disattivi per la fotocamera posteriore.

**Da sapere**

- È attivata per impostazione predefinita e vale solo per questo dispositivo.

**Vedi anche:** [Il suo badge](#il-suo-badge)

<!-- anchor: user.profile.settings.linked-accounts -->
### Account collegati

**Destinatari:** Tutti

Vuole accedere anche con un'altra identità, come un account Google, oltre che con la sua e-mail.

<p><img src="images/user-profile-settings-linked-accounts.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account) e tocchi **Account collegati**.
2. Tocchi **Collega** accanto a un provider e termini nel browser.
3. Per rimuoverne uno, tocchi **Scollega**.

**Da sapere**

- Un'identità collegata indica **Collegato**.

**Vedi anche:** [Profili](#profili-un-account-più-spazi)

<!-- anchor: user.privacy.visibility -->
### Privacy: chi può vedere i miei dati

**Destinatari:** Tutti

Vuole sapere chi può leggere che cosa su di Lei, e chi ha effettivamente guardato.

<p><img src="images/user-privacy-overview.it.bee5c9eb1.jpg" width="280"></p>
<p><img src="images/user-privacy-visibility.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Privacy e dati](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Tocchi **Chi può vedere i miei dati**. Se appartiene a più attività, apra **Privacy e dati** da Io e scelga prima lì l'attività: il pannello la nomina e risponde per essa, qualunque sia quella aperta.
3. Legga ogni riga: di che cosa si tratta e, per nome, le persone che oggi possono leggerlo oltre a Lei. **Solo Lei.** significa che nessun altro può farlo. **Impiego e retribuzione**, **Schede clienti** e **Documenti di fatturazione: accessi concessi** compaiono solo quando La riguardano.
4. Sotto, legga **Chi ha consultato i suoi dati**. Se l'attività usa assistenti, **Assistenti e app collegate** apre la pagina con quelli che ha collegato.

**Da sapere**

- I suoi dati non vengono mai tracciati né venduti. I ruoli decidono chi li legge, e il server lo fa rispettare.
- I nomi sono quelli di oggi: un nuovo ruolo o un appuntamento successivo può aggiungere qualcuno.
- La scheda enuncia la regola; non c'è nulla da attivare. Per scegliere che cosa gli altri membri vedono del suo profilo, usi [Chi mi vede](#scegliere-chi-mi-vede).

**Vedi anche:** [Chi mi vede](#scegliere-chi-mi-vede) · [I suoi dati, i suoi diritti](#i-suoi-dati-i-suoi-diritti)

<!-- anchor: user.privacy.audiences -->
### Scegliere chi mi vede

**Destinatari:** Tutti

Vuole decidere, voce per voce, chi vede il suo nome, la sua biografia, i suoi recapiti e la sua presenza.

<p><img src="images/user-privacy-audiences--card.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account) e vada a **Chi mi vede**.
2. Sotto ogni voce ci sono i suoi pubblici: **Nome e foto**, **Professione e biografia**, **Chi può vedere i miei recapiti?**, **Oggi sul posto**, **Chi può scrivermi?** e **I miei orari occupati**.
3. Tocchi un pubblico, per esempio **Nessuno** o **Membri dei miei posti**: vale subito. **Membri di posti scelti** apre l'elenco dei suoi posti; ne selezioni alcuni e tocchi **Salva**.
4. Controlli **Come mi vedono gli altri**: mostra il suo profilo come lo legge ciascuno di loro.

**Da sapere**

- Nulla è pubblico se non lo sceglie Lei.
- Allargare un pubblico Le chiede prima una conferma.
- **Persone bloccate**, più in basso, elenca chi ha bloccato; queste persone non possono vederla né raggiungerla e Lei non può raggiungerle. Tocchi **Sblocca** per annullare.
- **Chiunque abbia effettuato l'accesso** è offerto solo per alcune voci, come **Nome e foto** e **Professione e biografia**. **Chi può vedere i miei recapiti?** e **Oggi sul posto** non vanno mai oltre i suoi posti. Anche con **Nessuno**, gli amministratori delle sue attività vedono ciò che serve alla sua iscrizione; **Vedere quali attività mi conoscono**, sotto la risposta, porta alla lista.

**Vedi anche:** [Profilo pubblico](#pubblicare-un-profilo-pubblico) · [Chi può vedere i miei dati](#privacy-chi-può-vedere-i-miei-dati)

<!-- anchor: user.privacy.business-sees -->
### Vedere quali attività mi conoscono

**Destinatari:** Tutti

Vuole sapere quali attività la conoscono, a quale titolo e da quando, e quali parti del suo profilo arrivano loro.

**Passaggi**

1. Apra [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account) e vada a **Chi mi vede**.
2. Vada a **Attività che mi conoscono**. Ogni attività vi compare una volta, con ciò che lei è per essa: **Membro**, **Richiesta di adesione**, **Professionista**, **Accesso alle fatture** o **Ospite di un corso**.
3. Tocchi un'attività. **Come la conosce** indica i giorni di ogni titolo, **Che cosa le arriva dal suo profilo** le parti che può leggere.
4. Termini ciò che dipende da lei: **Lascia questo posto** per un'adesione, **Termina questo accesso** per un accesso alle fatture, **Togli** per una parte per cui ha scelto l'attività. La domanda indica i posti che ha prenotato lì e le fatture aperte, o dice che non si conoscono. Se insegna lì, lasciando il posto termina anche il collegamento con la sua scheda di insegnante, che resta presso l'attività. Confermi.

**Da sapere**

- Ciò che è terminato resta nell'elenco, con il giorno in cui è terminato. Se l'attività non ha registrato il giorno, l'elenco lo dice.
- Le parti seguono le sue scelte in **Chi mi vede**: ne cambi una, e l'elenco cambia con essa.
- L'elenco riguarda questa installazione. Una prenotazione fatta come ospite senza accedere non vi compare, e le altre installazioni che ha collegato rispondono per sé.
- Quando chiede di unirsi, l'attività vede il suo nome e la sua foto. Il suo indirizzo e-mail non accompagna la richiesta.
- Una volta socio, tutti nello spazio vedono il suo nome e la sua foto. Il suo numero WhatsApp, il suo stato e quando è stato presente l'ultima volta seguono le sue scelte in **Chi mi vede**.
- Gli amministratori che le fatturano o tengono il registro dei soci vedono ciò che serve per fatturarle: nome, società, indirizzo, telefono, e-mail, partita IVA, identificativo legale e lingua preferita. Il suo compleanno, se lo ha indicato, lo vede solo chi tiene il registro dei soci.
- Terminare qualcosa non annulla né prenotazioni né fatture. Termina solo in questa attività: il suo account e gli altri titoli restano.
- Una collaborazione la termina l'attività, non lei, ed è l'attività a rispondere a una richiesta di adesione. Il proprietario cede l'attività prima di uscire.
- Tre cose sono distinte: un accesso che termina qui finisce subito; una richiesta a un'attività di un'altra installazione è in viaggio finché questa non risponde; e l'attività conserva le fatture e i documenti che ha il dovere di conservare.
- Le attività di cui fa parte vedono sempre il suo nome e la sua foto. La scelta in **Nome e foto** vale per tutti gli altri.
- **I miei orari occupati** riguarda un’attività in cui insegna. La scelga e saprà quando è occupato in un’altra attività di questo server: l’inizio e la fine, nient’altro. Non propone allora alcun appuntamento e non sposta alcuna lezione in quegli orari. A un’attività di un altro server si risponde «non noto», mai «libero». Lo disattivi e da quel momento non si comunica più nulla.

**Vedi anche:** [Scegliere chi mi vede](#scegliere-chi-mi-vede)

<!-- anchor: user.privacy.public-profile -->
### Pubblicare un profilo pubblico

**Destinatari:** Tutti

Vuole una pagina con il suo nome e qualche parola che le persone possano leggere senza un account.

<p><img src="images/user-privacy-public-profile.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account), vada a **Chi mi vede** e trovi **Profilo pubblico**.
2. Lo attivi e confermi con **Pubblica**.
3. Tocchi **Copia il link** per condividerlo.

**Da sapere**

- Chiunque abbia il link legge il suo nome, la sua professione e la sua biografia. I recapiti, la presenza e gli spazi restano privati.
- Disattivato, chi non ha effettuato l'accesso non vede nulla di Lei.

**Vedi anche:** [Scegliere chi mi vede](#scegliere-chi-mi-vede)

<!-- anchor: user.privacy.export -->
### Esportare i miei dati

**Destinatari:** Tutti

Vuole una copia di tutto ciò che DesKilo conserva su di Lei.

<p><img src="images/user-privacy-export.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Privacy e dati](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Tocchi **Esporta i miei dati**.
3. Salvi o condivida il file prodotto.

**Da sapere**

- È un unico file JSON, creato nel momento in cui lo richiede.
- La riga compare solo quando il suo spazio di lavoro offre l'esportazione dei dati.

**Vedi anche:** [Richieste sui diritti](#richieste-sui-diritti)

<!-- anchor: user.privacy.erase -->
### Cancellare i miei dati

**Destinatari:** Tutti

Vuole lasciare uno spazio di lavoro e far cancellare i suoi dati.

<p><img src="images/user-privacy-erase.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Privacy e dati](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Tocchi **Lasciare … e cancellare i miei dati**. La riga nomina l'attività di cui si tratta. Se appartiene a più attività, apra **Privacy e dati** da Io e scelga prima lì l'attività; quella aperta resta aperta.
3. Legga ciò che farà, digiti la parola di conferma e tocchi **Cancella**.

**Da sapere**

- Annulla le sue prenotazioni aperte ed elimina i messaggi che ha inviato in questa attività. I messaggi da persona a persona, fuori da ogni attività, restano finché lei non li elimina. Le prenotazioni passate restano come registro di occupazione dell'attività.
- Il suo profilo viene cancellato quando nient'altro ne ha bisogno. Resta finché lei è membro di un'altra attività, anche in pausa, finché una richiesta di adesione attende la risposta o finché ha accesso a delle fatture. Prima di cancellare, la domanda indica per che cosa resta.
- Per sparire ovunque, cancelli i suoi dati in ogni attività, anche dove la sua iscrizione è in pausa. L'ultima cancella il profilo.
- Se appartiene a più attività e ne lascia una che non è aperta, resta collegato e nell'attività che ha aperto. Se lascia quella aperta, o l'unica che ha, viene scollegato.
- Ciò che questo dispositivo conservava dell'attività lasciata se ne va con essa, anche un cronometro in corso e i tempi non ancora salvati. Li salvi prima, se l'attività deve averli.
- Le registrazioni contabili restano per il periodo di conservazione previsto dalla legge, per identificativo e non per nome.
- La riga c'è sempre, che l'esportazione dei dati sia attiva o no. **Cancella** è offerto solo quando la parola di conferma è digitata esattamente; una parola sbagliata non invia nulla. Se il suo spazio gestisce da sé le richieste sui dati, le viene indicato di presentare una richiesta di diritti. La riga è in grigio per un proprietario, che deve prima cedere lo spazio di lavoro, sotto Comproprietà.

**Vedi anche:** [Esportare i miei dati](#esportare-i-miei-dati)

<!-- anchor: user.privacy.requests -->
### Richieste sui diritti

**Destinatari:** Tutti

Vuole chiedere allo spazio di lavoro una copia, una correzione, una limitazione o la cancellazione, e conservarne una traccia.

<p><img src="images/user-privacy-requests.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Privacy e dati](https://fdittgen-png.github.io/deskilo/#/privacy) e tocchi **Le mie richieste di esercizio dei diritti**.
2. Tocchi **Nuova richiesta** e scelga che cosa chiede: vedere una copia dei suoi dati, portarli altrove, correggerli, limitarne l'uso, opporsi a un uso, o cancellarli.
3. Aggiunga i **Dettagli (facoltativo)** e tocchi **Invia la richiesta**.

**Da sapere**

- Lo spazio risponde entro un mese di calendario; la scheda mostra la data.
- Ogni richiesta indica se è stata ricevuta, prorogata (con la nuova data e il motivo), evasa o rifiutata.

**Vedi anche:** [Esportare i miei dati](#esportare-i-miei-dati) · [Cancellare i miei dati](#cancellare-i-miei-dati)

<!-- anchor: user.privacy.push -->
### Notifiche push su questo dispositivo

**Destinatari:** Tutti

Vuole che non vengano più inviate notifiche a questo dispositivo, oppure riattivarle.

<p><img src="images/user-privacy-push.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Privacy e dati](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Disattivi o attivi **Notifiche push su questo dispositivo**.

**Da sapere**

- Disattivate, l'app continua a funzionare e nulla viene inviato a questo dispositivo.
- Attivate, l'indirizzo di questo dispositivo e ogni notifica vanno al servizio push.

**Vedi anche:** [I suoi dati, i suoi diritti](#i-suoi-dati-i-suoi-diritti)

<!-- anchor: user.privacy.error-reports -->
### Inviare le segnalazioni di errore

**Destinatari:** Tutti

Vuole sapere che cosa invia l'app quando qualcosa va storto, oppure impedirlo.

<!-- image: user-privacy-error-reports -->

**Passaggi**

1. Apra [Privacy e dati](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Disattivi o attivi **Inviare le segnalazioni di errore**. Resta attivo finché non lo disattiva, e la scelta è conservata su questo dispositivo.

**Da sapere**

- Una segnalazione va solo all'installazione a cui ha effettuato l'accesso, mai a un'altra società. Il suo operatore la legge; le aziende di cui è membro non la vedono.
- Indica la versione dell'app, la piattaforma, il tipo di errore, il punto dell'app in cui è avvenuto e il nome che il programma stesso dà alla parte che non ha funzionato. Non contiene mai ciò che ha digitato, il testo dell'errore, un indirizzo e-mail, il nome di una persona o una chiave.
- Un rifiuto che l'app prevede, per esempio un posto già occupato, non è un errore e non viene inviato.
- Ogni persona invia al massimo un numero stabilito di segnalazioni all'ora, una segnalazione ha una dimensione massima e l'installazione elimina le segnalazioni dopo un numero stabilito di giorni. L'operatore stabilisce tutti e tre.
- Disattivato, nulla lascia il dispositivo: l'errore resta nel registro di questo dispositivo. Un assistente collegato al Suo account non invia mai una segnalazione.
- Dove un'azienda attiva **Tempi dei moduli**, lo stesso interruttore consente anche all'app di inviare quanto ha impiegato ogni modulo a comparire e cosa ha atteso: lo schema di indirizzo del modulo, i nomi di ciò che ha caricato e la durata di ogni parte. Mai un identificativo, un valore digitato, un indirizzo e-mail o un nome; l'installazione li ripulisce di nuovo prima di conservarli. Disattivato, nessun tempo lascia il dispositivo.

**Vedi anche:** [I suoi dati, i suoi diritti](#i-suoi-dati-i-suoi-diritti)

<!-- anchor: user.privacy.consent -->
### I suoi dati, i suoi diritti

**Destinatari:** Tutti

Vuole rileggere ciò che ha accettato riguardo ai suoi dati.

<p><img src="images/user-privacy-consent.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Privacy e dati](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Tocchi **I suoi dati, i suoi diritti**.
3. Legga il testo: che cosa viene trattato e dove, che cosa non viene mai fatto, chi vede che cosa, i messaggi, le notifiche push, chi è responsabile, per quanto tempo, e i suoi diritti.

**Da sapere**

- Mostra la data e la versione che ha accettato; una modifica del testo richiede di nuovo la sua accettazione.
- **Informativa sulla privacy**, subito sotto, apre l'informativa completa online.
- Il testo dice anche che cosa riceve un altro server quando un’azienda si collega a una di lì: veda [Collegarsi a un’azienda su un altro server](#collegarsi-a-unazienda-su-un-altro-server).

**Vedi anche:** [Chi può vedere i miei dati](#privacy-chi-può-vedere-i-miei-dati)

<!-- anchor: user.backend.server -->
### Il suo server

**Destinatari:** Tutti

Per impostazione predefinita l'app usa il servizio di DesKilo. La sua comunità può gestire un proprio server e Lei vuole collegarsi.

<p><img src="images/user-backend-server.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Impostazioni](https://fdittgen-png.github.io/deskilo/#/settings), poi **Avanzate**, poi **Server**.
2. Scelga **Collega un'organizzazione esistente**.
3. Tocchi **Scansiona un QR del server**, oppure incolli il codice in **Codice server**.
4. Salvi. L'app la disconnette e usa il nuovo server la prossima volta che si apre.

**Da sapere**

- Non ha mai bisogno di una chiave amministratore.
- **Usa il server dell'app** la riporta in qualsiasi momento a quello predefinito.
- Il suo account risiede su un server, ed è per questo che cambiare la disconnette.

**Vedi anche:** [Come gestire il proprio](#come-gestire-il-proprio)

<!-- anchor: user.backend.how -->
### Come gestire il proprio

**Destinatari:** Tutti

Dirige una comunità e vuole ospitare DesKilo da sé.

<p><img src="images/user-backend-how.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra la schermata **Server** e tocchi **Usare il suo server**.
2. Segua i quattro passaggi indicati: creare un progetto su supabase.com, installare lo schema, copiare l'URL del progetto e la chiave pubblicabile, poi incollarli e **Prova la connessione**.
3. Oppure tocchi **Crea una nuova istanza** per la configurazione guidata.

**Da sapere**

- Il test Le dice che cosa non va: indirizzo irraggiungibile, chiave rifiutata o tabelle mancanti.
- I membri si uniscono allo stesso server scansionando il QR su questa schermata.
- Il lato operatore, gli ambienti e la distribuzione, si trova nel capitolo avanzato.

**Vedi anche:** [Il suo server](#il-suo-server)

<!-- anchor: user.money.overview -->
## Finanze

Tutto ciò che deve, ha pagato e le è stato fatturato si trova nella scheda **Le mie finanze**: un unico posto per leggere il mese, saldarlo, trovare una fattura e chiedere una modifica.

In questo capitolo:
- [Leggere il proprio estratto](#leggere-il-proprio-estratto) e [che cosa cambia una fattura](#quando-un-mese-è-stato-fatturato)
- [Pagare quanto dovuto](#pagare-quanto-dovuto) e [registrare un pagamento](#registrare-un-pagamento)
- [Le Sue fatture](#le-sue-fatture) e [quanto è costata ogni prenotazione](#quanto-è-costata-ogni-prenotazione)
- [Avvisi finanziari](#avvisi-finanziari), [report](#report-anteprima-download-condivisione) e [i Suoi prezzi negoziati](#i-suoi-prezzi-negoziati)
- [Aprire un documento](#aprire-un-documento-della-biblioteca) della biblioteca
- [Inviare una spesa](#inviare-una-spesa) e [approvarla o rifiutarla](#approvare-o-rifiutare-una-spesa)
- [Costi ricorrenti](#costi-ricorrenti): ciò che l'azienda paga regolarmente ai suoi fornitori
- [Importare dati da un file](#importare-dati-da-un-file): clienti, fornitori, articoli e giacenze iniziali da un altro programma
- [Come sono mostrati gli importi](#come-sono-mostrati-gli-importi) e [le Sue finanze in tutti gli spazi](#le-sue-finanze-in-tutti-gli-spazi)
- Per gli amministratori di fatturazione: [La fatturazione in sintesi](#la-fatturazione-in-sintesi)

<!-- anchor: user.money.statement -->
### Leggere il proprio estratto

**Destinatari:** Membro

Vuole sapere a che punto è il mese: che cosa ha utilizzato, quanto costa e che cosa resta da saldare.

<p><img src="images/user-money-statement--top.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/money) e resti su **Estratto**.
2. Usi le frecce accanto al nome del mese per scorrere gli altri mesi.
3. Legga prima il **Saldo**: **Da pagare** in rosso significa che Lei è in debito, **Saldato** significa che non resta nulla.
4. Legga poi **Questo mese**: i giorni utilizzati su quelli inclusi nel Suo piano e i giorni rimanenti.
5. Legga le schede successive: abbonamento, mezze giornate extra, servizi, pacchetti, posizioni aperte e **Pagamenti e crediti**.

**Da sapere**

- Una mattina o un pomeriggio prenotati valgono mezza giornata: può quindi vedere valori come 0,5 giorni.
- Senza piano la pagina dice **Non ha alcun piano** e non mostra né costo mensile né mezze giornate, solo il saldo e ciò che ha usato.
- La scheda indica anche la regola del suo piano. Con il pagamento a consumo mostra sempre la tariffa dei giorni extra; con le altre due regole la invita a chiedere a un amministratore o ad acquistare un pacchetto una volta utilizzati tutti i giorni.
- Una riga contrassegnata come «in attesa di convalida» attende che qualcuno la confermi e non è ancora conteggiata.
- Tocchi l'icona PDF accanto al mese per esportare il conteggio.

**Vedi anche:** [Pagare quanto dovuto](#pagare-quanto-dovuto) · [Quanto è costata ogni prenotazione](#quanto-è-costata-ogni-prenotazione)

<!-- anchor: user.money.statement.invoiced -->
### Quando un mese è stato fatturato

**Destinatari:** Membro

Vuole sapere di quale cifra fidarsi quando lo spazio Le ha inviato la fattura di un mese.

<p><img src="images/user-money-statement-invoiced--card.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/money) e torni al mese fatturato con la freccia sinistra.
2. Cerchi la scheda chiamata **Fattura** (o **Nota di credito** quando il totale è negativo) seguita dal suo numero.
3. Legga lo stato sulla scheda, poi il **Totale fattura**; una fattura pagata in parte mostra anche **Già pagato** e **Residuo da pagare**.

**Da sapere**

- Quando un mese è fatturato, è la fattura a stabilire se è saldato. Il pagamento che lo salda di solito arriva in un mese successivo, quindi il saldo del mese non è più il riferimento.
- Una nota di credito riporta «Lo spazio ti deve questo importo: non hai nulla da pagare». Se ha solo ridotto una fattura che non aveva pagato per intero, dice che non c'è nulla da rimborsare.

**Vedi anche:** [Le Sue fatture](#le-sue-fatture)

<!-- anchor: user.money.payments -->
### Pagare quanto dovuto

**Destinatari:** Membro

Vuole saldare il Suo saldo e sapere come lo spazio si aspetta di ricevere il denaro.

<p><img src="images/user-money-payments.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/money) e scelga **Pagamenti**.
2. Controlli il **Saldo** sotto **Pagare**; le fatture scadute di tutti i periodi sono segnalate sopra.
3. Legga le **Istruzioni di pagamento**: le coordinate bancarie, il riferimento di pagamento da indicare e gli altri modi accettati dallo spazio. Tocchi un IBAN o un valore per copiarlo.
4. Se il pulsante è presente, tocchi **Paga online**.
5. Dopo aver pagato in un altro modo, [registri il pagamento](#registrare-un-pagamento).

**Da sapere**

- Le istruzioni compaiono solo finché c'è qualcosa da pagare e solo se lo spazio le ha configurate. Se non c'è nulla, chieda al Suo amministratore come pagare.
- Un pagamento online non ancora confermato dal fornitore appare come **Pagamento online in sospeso**: il saldo continua a mostrare quanto è dovuto fino alla conferma.
- Sotto **Richieste** può anche inviare una spesa, chiedere **Richiedi mezze giornate extra** oppure, se il Suo piano funziona a pacchetti, **Acquista un pacchetto**.

**Vedi anche:** [Registrare un pagamento](#registrare-un-pagamento) · [Inviare una spesa](#inviare-una-spesa)

<!-- anchor: user.money.payments.record -->
### Registrare un pagamento

**Destinatari:** Membro

Ha pagato con bonifico, in contanti o in un altro modo e vuole che lo spazio lo sappia.

<p><img src="images/user-money-payments-record.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/money), scelga **Pagamenti** e tocchi **Registra un pagamento**.
2. Inserisca l'**Importo**.
3. Tocchi il modo in cui ha pagato: **Bonifico**, **Contanti**, **PayPal**, **TWINT**, **Carta**, **Wero**, **Lydia**, **Wise**, **Assegno** o **Altro**. Lo tocchi di nuovo per deselezionarlo.
4. Controlli la **Data del pagamento** e **Si applica a**, il mese che questo pagamento salda.
5. Aggiunga una **Nota (facoltativa)**, poi tocchi **Invia per conferma**.

**Da sapere**

- Il pagamento non è definitivo quando lo invia. Resta «in attesa di convalida» finché le persone scelte dallo spazio non lo confermano, secondo le [Regole di convalida](#regole-di-convalida-ambito-per-ambito). Solo allora salda il Suo saldo.
- Se ha pagato più di quanto chiedeva una fattura, l'azienda può tenere il resto come Suo credito. Finché questo attende un'approvazione, il credito è nel Suo saldo ma non paga nulla; se il pagamento è rifiutato, il credito viene tolto. Dopo l'approvazione, l'azienda lo assegna a una delle Sue fatture.
- Finché il pagamento attende, dice **In attesa di:** con i nomi. Se Lei è il proprietario e nessun altro può decidere, offre **Decidere da sé**, e la decisione viene registrata come presa da soli.
- La data del pagamento non può essere nel futuro. **Si applica a** può arrivare fino a un mese avanti, per pagare in anticipo.

**Vedi anche:** [Pagare quanto dovuto](#pagare-quanto-dovuto) · [Avvisi finanziari](#avvisi-finanziari)

<!-- anchor: user.money.invoices -->
### Le Sue fatture

**Destinatari:** Membro

Vuole trovare una fattura, vedere se è pagata e ottenerne il PDF.

<p><img src="images/user-money-invoices.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/money) e scelga **Fatture**.
2. Legga l'elenco, dalla più recente. Ogni riga mostra il numero, un indicatore di stato, il mese, la data e l'importo.
3. Tocchi una fattura per aprirla.
4. Tocchi **Anteprima rapida** per leggerla sullo schermo, **Scarica PDF** per salvarla o **Condividi PDF** per inviarla.

<p><img src="images/user-money-invoices-detail.it.b8fa17aa9.jpg" width="280"></p>

**Da sapere**

- Gli stati sono **Aperta**, **In attesa di convalida**, **Pagata**, **Parzialmente pagata**, **Parzialmente pagata · saldo annullato** e **Rimborsata**. Una fattura aperta indica la scadenza o i giorni di ritardo e quanti solleciti ha ricevuto. Il giorno stesso della scadenza indica **Scade oggi**; è in ritardo dal giorno dopo.
- Tocchi l'icona del pagamento su una fattura aperta per passare a **Pagamenti**.
- Una fattura aperta in euro si paga con bonifico senza digitare nulla: tocchi **Copia i dati di pagamento** oppure scansioni il codice con l’app della Sua banca. Il codice è anche sulla fattura e su un sollecito, e chiede quanto resta da pagare.
- Se l'elenco è vuoto, lo spazio non Le ha ancora fatturato nulla; fattura un mese solo dopo la sua chiusura.
- Le fatture non si possono modificare. Una fattura sbagliata è contrassegnata come **Errata** e sostituita da una nuova, e quella errata scompare dal Suo elenco. Quando più fatture vengono raggruppate in una, la fattura raggruppata le sostituisce nel suo elenco.
- Una riga fatturata a ore, a giorni o a peso (ad esempio *1.5 h a 90 EUR*, oppure *0.75 kg a 12.5 EUR per 10 kg*) mostra sotto la descrizione la quantità esatta, la sua unità e il prezzo inserito, come li stampa il PDF; il suo importo è quello fissato all'emissione della fattura. Una riga registrata da una versione più recente dell'app è mostrata così com'è e indica che non può essere usata qui: per lavorarci occorre aggiornare l'app.

**Vedi anche:** [Pagare quanto dovuto](#pagare-quanto-dovuto) · [Le Sue finanze in tutti gli spazi](#le-sue-finanze-in-tutti-gli-spazi)

<!-- anchor: user.money.usage -->
### Quanto è costata ogni prenotazione

**Destinatari:** Membro · Amministratore

Vuole vedere, prenotazione per prenotazione, che cosa è stato fatturato questo mese.

<p><img src="images/user-money-usage.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/money) e scelga **Utilizzo**.
2. Scelga il mese con le frecce.
3. Legga ogni scheda: il giorno, l'orario, il posto, poi **Prenotato**, **Presente** e **Fatturato**.
4. Per una prenotazione che ha lasciato in anticipo, tocchi **Fattura il tempo in cui c’ero**, aggiunga se lo desidera un motivo e tocchi **Chiedi**.
5. Per un riepilogo del mese, tocchi **Report dei consumi del mese**.

**Da sapere**

- Una prenotazione senza check-in è fatturata per intero, e la scheda lo indica.
- La Sua richiesta non la decide mai Lei: qualcun altro la accetta o la rifiuta. Una riga corretta continua a mostrare ciò che era prima.
- Gli amministratori possono chiedere di **Rimuovi questo rilevamento**.

**Vedi anche:** [Report](#report-anteprima-download-condivisione) · [La scheda di prenotazione](#la-scheda-di-prenotazione)

<!-- anchor: user.money.alerts -->
### Avvisi finanziari

**Destinatari:** Membro · Amministratore

Vuole vedere che cosa La attende in materia di denaro, senza leggere tutto il flusso.

<p><img src="images/user-money-alerts.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/money).
2. Tocchi **Avvisi finanziari**, la riga in alto. Il numero sulla campana indica quanti ne attendono.
3. Legga l'elenco: prima le richieste da confermare, poi gli eventi di denaro.

**Da sapere**

- È la consueta vista degli avvisi di [Eventi](https://fdittgen-png.github.io/deskilo/#/events), già filtrata sul denaro.
- Pagamenti, spese e mezze giornate extra che ha inviato compaiono qui in attesa di conferma e mostrano chi li ha convalidati o rifiutati.
- La riga compare quando la funzione **Scheda Eventi** è attiva.

**Vedi anche:** [Approvare o rifiutare una spesa](#approvare-o-rifiutare-una-spesa)

<!-- anchor: user.money.reports -->
### Report: anteprima, download, condivisione

**Destinatari:** Membro

Vuole un documento sul Suo denaro, da leggere, conservare o inviare al Suo commercialista.

<p><img src="images/user-money-reports.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/money) e scelga **Documenti**.
2. Scelga il mese con le frecce, per i report che dipendono da un mese.
3. Tocchi un report: **Le mie condizioni**, **Report dei pagamenti**, **Report dei consumi** o **Estratto del mese (PDF)**.
4. Scelga **Anteprima rapida**, **Scarica PDF** o **Condividi PDF**.

<p><img src="images/user-money-reports-actions.it.b8fa17aa9.jpg" width="280"></p>

**Da sapere**

- Le stesse tre scelte compaiono su ogni report e su ogni fattura.
- **Anteprima rapida** mostra il documento sullo schermo senza salvare nulla.
- Un report che non vede non è attivato nel Suo spazio.

**Vedi anche:** [Le Sue fatture](#le-sue-fatture) · [I Suoi prezzi negoziati](#i-suoi-prezzi-negoziati)

<!-- anchor: user.money.negotiation -->
### I Suoi prezzi negoziati

**Destinatari:** Membro

Vuole sapere se paga la tariffa dello spazio o un prezzo concordato solo per Lei.

<p><img src="images/user-money-negotiation--card.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/money) e scelga **Documenti**.
2. Legga **I miei prezzi negoziati**. I Suoi prezzi sono in tre gruppi: **Ogni mese** è ciò che deve tutti i mesi, **Solo se usato** è ciò che costa una mezza giornata oltre la Sua quota, un servizio, un pacchetto o un posto, e quando, **Incluso** è ciò che ha senza pagare di più. **Le mie condizioni** stampa gli stessi gruppi; il suo titolo è **Panoramica dei prezzi** finché nessun accordo è confermato, poi **Accordo**.
3. Tocchi **Chi può vedere questo** per sapere chi può leggere i Suoi prezzi.

**Da sapere**

- «Sei alla tariffa dello spazio» significa che non si applica nessun accordo; i prezzi sono quelli dello spazio. **Non fissato** significa che nessuno ha ancora fissato quel prezzo.
- Quando si applica un accordo, la scheda indica da quale giorno, e i Suoi prezzi sostituiscono la tariffa.
- Un accordo proposto per Lei resta «in attesa di convalida» e si applica solo dopo la convalida.
- Un nuovo accordo confermato che inizia più tardi è annunciato sotto i prezzi, con il suo giorno. Fino ad allora valgono i prezzi mostrati.
- Qui non può modificare un accordo; lo propone un amministratore. Veda [Negoziazione dei prezzi](#negoziazione-di-prezzo).

**Vedi anche:** [Leggere il proprio estratto](#leggere-il-proprio-estratto)

<!-- anchor: user.money.documents.library -->
### Aprire un documento della biblioteca

**Destinatari:** Membro

Vuole lo statuto, una guida o i bilanci che il Suo spazio ha condiviso.

**Passaggi**

1. Apra [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/money), scelga **Documenti** e tocchi **Biblioteca documenti**, oppure vada direttamente a [Biblioteca documenti](https://fdittgen-png.github.io/deskilo/#/documents).
2. Trovi il Suo documento nella sua categoria: **Statuto e legale**, **Bilanci**, **Verbali**, **Guide e manuali** o **Altri documenti**.
3. Lo tocchi. Si apre nel browser da dove è archiviato.

**Da sapere**

- Vede solo i documenti che il Suo ruolo può leggere; un lucchetto segna quelli riservati ad **Admin e proprietari** o **Solo proprietari**.
- La biblioteca contiene collegamenti. Chi può aprire il file è deciso dove è archiviato, non in DesKilo.
- Gli amministratori con il permesso adatto aggiungono e rimuovono documenti; veda [Titolo del documento](#titolo-del-documento).

**Vedi anche:** [Report](#report-anteprima-download-condivisione)

<!-- anchor: user.money.expense -->
### Inviare una spesa

**Destinatari:** Membro

Ha pagato qualcosa per lo spazio e vuole che lo spazio Le rimborsi la somma.

<p><img src="images/user-money-expense.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/money), scelga **Pagamenti** e tocchi **Invia una spesa**.
2. Inserisca l'**Importo**.
3. Scelga una **Categoria**: **Caffè e cucina**, **Attrezzatura**, **Materiale** o **Altro**.
4. Scriva una **Descrizione**.
5. Se ha acquistato qualcosa che i membri useranno, attivi **È una scorta per lo spazio** (l'opzione compare quando il suo spazio di lavoro ha attivato **Scorte dalle spese**) e indichi l'articolo, la quantità e il prezzo unitario.
6. Tocchi **Invia per conferma**.

**Da sapere**

- Vede «Spesa inviata — in attesa di approvazione». La spesa conta solo dopo la conferma.
- Una scorta confermata va a scaffale come servizio: i membri che la usano la pagano.
- In uno spazio soggetto IVA con **IVA a credito** attivata, scelga l'**IVA su questa spesa** e la **Quota detraibile (%)** — 100 % salvo che una parte della spesa sia privata o serva un'attività esente. Una volta approvata la spesa, la sua IVA detraibile è sottratta nella dichiarazione IVA del mese dell'approvazione. Attivi **Un bene strumentale** per un'attrezzatura che lo spazio conserva e ammortizza: la sua IVA è dichiarata su una riga propria. Una spesa programmata chiede lo stesso una volta, e ogni scadenza lo riporta.
- Ciò che Lei anticipa regolarmente ha una porta a parte, **Spese programmate**, accanto a questo pulsante. Ciò che l'azienda paga regolarmente a un fornitore si inserisce in [Costi ricorrenti](#costi-ricorrenti).

**Vedi anche:** [Approvare o rifiutare una spesa](#approvare-o-rifiutare-una-spesa)

<!-- anchor: user.money.expenses.vat -->
### L'IVA di una spesa

**Destinatari:** Membro · Amministratore · Proprietario

Una spesa contiene IVA, e vuole che lo spazio ne detragga la parte giusta.

**Passaggi**

1. Nel modulo della spesa, o in **Spese programmate**, scelga l'**IVA su questa spesa**: un'aliquota, oppure **Senza IVA**.
2. Inserisca la **Quota detraibile (%)**: 100, salvo che una parte della spesa sia privata o serva un'attività esente.
3. Attivi **Un bene strumentale** per un'attrezzatura che lo spazio conserva e ammortizza.
4. Per un servizio acquistato all'estero senza l'imposta del Suo paese, attivi **Acquistato da un fornitore all'estero**. L'importo inserito è allora la base: lo spazio deve su di esso l'imposta sull'acquisto e ne detrae la sua quota.

**Da sapere**

- I campi compaiono quando lo spazio è soggetto all'IVA e **IVA a credito** è attiva.
- **Acquistato da un fornitore all'estero** compare solo se la dichiarazione del Suo paese ha una casella per questa imposta, per esempio il rendiconto svizzero (cifra 383).
- Una spesa programmata lo chiede una volta, e ogni occorrenza ne riprende la risposta.
- L'IVA detraibile conta nel mese in cui la spesa viene approvata.

**Vedi anche:** [Inviare una spesa](#inviare-una-spesa) · [Il rendiconto svizzero: cifre 205 e 383](#il-rendiconto-svizzero-cifre-205-e-383)

<!-- anchor: user.money.expense.approve -->
### Approvare o rifiutare una spesa

**Destinatari:** Amministratore · Proprietario

Una spesa è in attesa e Lei decide se lo spazio la paga.

<p><img src="images/user-money-expense-approve.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Eventi](https://fdittgen-png.github.io/deskilo/#/events), oppure tocchi **Avvisi finanziari** in [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/money).
2. Cerchi sotto **Da decidere** la riga che indica l'importo e il membro.
3. Tocchi **Accetta** per confermarla, oppure la croce per **Rifiuta**.

**Da sapere**

- Alcune spese richiedono più di una convalida. La riga indica quante sono state date, ad esempio «1/2 convalide».
- Chi può convalidare e quante convalide servono si stabilisce nelle [Regole di convalida](#regole-di-convalida-ambito-per-ambito).
- Ogni decisione resta sulla riga: chi ha confermato o rifiutato, e quando. Il membro vede l'esito.
- **Avvisi finanziari** in Finanze compare solo quando la funzione **Scheda Eventi** è attiva.

**Vedi anche:** [Avvisi finanziari](#avvisi-finanziari)

<!-- anchor: user.money.sales -->
### La pagina Vendite

**Destinatari:** Amministratore · Proprietario

Vuole trovare in un solo posto tutto ciò che lo spazio vende e fattura.

<!-- image: user-money-sales -->

**Passaggi**

1. Apra [Vendite](https://fdittgen-png.github.io/deskilo/#/money/sales), oppure tocchi **Vendite** in [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/money).
2. Tocchi **Servizi** per cambiare ciò che i soci possono acquistare. La riga compare se può gestire i servizi.
3. Tocchi **Fatture** per emettere e seguire le fatture.
4. Tocchi **Pass ospite** per i pass venduti all'accoglienza, se lo spazio li vende.
5. Tocchi **Registro fatture** per l'elenco di tutte le fatture emesse, oppure **Tariffe e pacchetti** per cambiare i prezzi. **Tariffe e pacchetti** compare se può gestire le regole di fatturazione.

**Da sapere**

- Ogni riga apre la schermata che ha sempre aperto, con gli stessi diritti. La pagina si limita a raccoglierle.
- La pagina compare quando la fatturazione è attiva nello spazio e Lei è amministratore.

**Vedi anche:** [La fatturazione in sintesi](#la-fatturazione-in-sintesi) · [La pagina Acquisti e Aggiungi acquisto / spesa](#la-pagina-acquisti-e-aggiungi-acquisto--spesa)

<!-- anchor: user.money.guest-passes -->
### Vendere e revocare un pass ospite

**Destinatari:** Amministratore · Proprietario

Un ospite che non è membro occupa un posto per un giorno o qualche ora, paga all'accoglienza e riceve una fattura.

<p><img src="images/user-money-guest-passes--sale.en.b37e2c0fb.jpg" width="280"></p>

*Pass venduti*

<details>
<summary>Schermata completa (in inglese)</summary>

<p><img src="images/user-money-guest-passes.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Passaggi**

1. Apra [Pass ospite](https://fdittgen-png.github.io/deskilo/#/money/guest-passes), oppure **Pass ospite** nella pagina [Vendite](https://fdittgen-png.github.io/deskilo/#/money/sales).
2. La prima volta, tocchi **Aggiungere un pass**: il suo **Nome**, **Al giorno** o **All'ora**, il **Prezzo per unità** e **In vendita**.
3. Tocchi **Vendere un pass**, scelga il **Pass** e il **Posto**, i giorni (**Dalle**, **Alle**) e il nome e il contatto dell'ospite, e spunti **Pagato all'accoglienza** se ha pagato.
4. **Pass venduti** elenca ogni pass con ciò che è stato **Usato**. Per ritirare dei pass, li selezioni, tocchi **Revoca** e confermi.

**Da sapere**

- L'ospite non diventa membro; il suo nome e il suo contatto sono stampati sulla fattura.
- Revocare annulla le prenotazioni non ancora iniziate. I giorni già iniziati restano, e nessun denaro si muove: corregga la fattura dell'ospite nella sua pagina se gli spetta un rimborso.
- **Revocati, fattura non corretta** elenca i pass revocati la cui fattura attende ancora la correzione; **Apri la fattura** la porta lì.
- Un pass orario vale per un giorno; un pass giornaliero dura da 1 a 31 giorni.

**Vedi anche:** [La pagina Vendite](#la-pagina-vendite) · [Seguire una fattura](#seguire-una-fattura)

<!-- anchor: user.money.purchases -->
### La pagina Acquisti e Aggiungi acquisto / spesa

**Destinatari:** Membro · Amministratore · Proprietario

Ha comprato qualcosa per lo spazio, o un fornitore ha mandato una fattura, e vuole registrarla.

<!-- image: user-money-purchases -->

**Passaggi**

1. Apra [Acquisti](https://fdittgen-png.github.io/deskilo/#/money/purchases), oppure tocchi **Acquisti** in [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/money).
2. Tocchi **Aggiungi acquisto / spesa**.
3. Se può registrare le fatture dei fornitori, risponda a **Chi ha pagato?**:
   - **Ho pagato io**: si apre il modulo della spesa. Una volta approvata, lo spazio Le deve l'importo.
   - **Non ancora pagato**: una fattura fornitore che lo spazio deve ancora pagare.
   - **Lo spazio ha già pagato**: registri la fattura. Una volta approvata, registri il suo pagamento da **Da pagare**.
   - **Nota di credito di un fornitore**: il fornitore storna una parte di una fattura. Veda [Registrare la nota di credito di un fornitore](#registrare-la-nota-di-credito-di-un-fornitore).
4. Compili il modulo che si apre e lo salvi.

**Da sapere**

- Senza il diritto di registrare le fatture dei fornitori, la domanda viene saltata e si apre il modulo della spesa.
- Gli altri pulsanti della pagina aprono **Fornitori**, **Acquisti** (l'elenco dei documenti di acquisto), i [costi ricorrenti](#costi-ricorrenti), la locazione, le attrezzature e le sale prese in affitto, ciascuno quando lo spazio lo usa.
- **Acquisti** elenca le fatture dei fornitori e le ricevute che i soci hanno pagato per lo spazio, un documento ciascuna. Le schede sono **Documenti** e **Da pagare**.

**Vedi anche:** [Inviare una spesa](#inviare-una-spesa) · [Una fattura fornitore, dalla registrazione all'approvazione](#una-fattura-fornitore-dalla-registrazione-allapprovazione)

<!-- anchor: user.money.purchases.bills -->
### Una fattura fornitore, dalla registrazione all'approvazione

**Destinatari:** Amministratore · Proprietario

Un fornitore ha mandato una fattura e vuole che lo spazio la debba, con l'approvazione di una seconda persona.

**Passaggi**

1. Dopo una consegna, apra l'ordine e tocchi **Registrare la fattura del fornitore**: il modulo si apre con le righe dell'ordine. Senza ordine, tocchi **Aggiungi fattura fornitore** in **Acquisti**, oppure usi **Aggiungi acquisto / spesa**.
2. Compili il modulo: veda [Compilare una fattura fornitore](#compilare-una-fattura-fornitore).
3. Tocchi **Salva bozza**. La pagina della fattura dice: «Una bozza: la invii all'approvazione quando è completa.»
4. Tocchi **Invia all'approvazione**.
5. Un'altra persona apre [Fatture fornitori da approvare](https://fdittgen-png.github.io/deskilo/#/money/purchases/approvals) e tocca **Approva**, oppure **Rifiuta** indicando il motivo. Lavora da solo? La apra Lei.
6. Una volta approvata, la fattura è dovuta al fornitore finché non viene pagata.

**Da sapere**

- Una fattura ha bisogno del suo fornitore, della sua data e di un importo prima di poter essere inviata. Fino ad allora può correggerla: veda [Modificare una fattura in bozza](#modificare-una-fattura-in-bozza).
- Il pulsante nella pagina dell'ordine c'è appena della merce è stata accettata e finché nessuna fattura nomina l'ordine.
- Un'altra persona decide una fattura che Lei ha registrato o inviato: la sua pagina mostra **In attesa di:** e i nomi di chi può.
- Se nessun altro può decidere, decide Lei: il pulsante dice **Approva (Lei è l'unica persona che può farlo)**. Una persona invitata che non è ancora entrata, un membro in pausa e un membro senza accesso non contano. La decisione resta nella pagina della fattura, sotto **Deciso dall'unica persona che poteva**, e negli eventi. Appena una seconda persona può decidere, la Sua prossima fattura la aspetta.
- Su un lato di prova che non è mai stato reale, il proprietario approva e paga da solo la propria fattura, anche se un'altra persona potrebbe farlo. La pagina dice chi deciderebbe sul lato reale: veda [A che cosa serve uno spazio di prova](#a-che-cosa-serve-uno-spazio-di-prova).
- **Consentirselo fino a un importo**, su una fattura in attesa, apre l'impostazione **Una sola persona può approvare una fattura sotto**. Al di sotto Lei decide sulle proprie fatture, note di credito e rimborsi, se ne ha il diritto. Un importo in un'altra valuta conta al cambio che un'altra persona ha registrato per esso; altrimenti decide un'altra persona. 0 mantiene la regola per cui decide un'altra persona. Respingere ciò che è proprio richiede sempre un'altra persona, a meno che Lei sia l'unica.
- Una parola dice a che punto è la fattura, sulla sua pagina e nella lista: veda [A che punto è una fattura fornitore](#a-che-punto-è-una-fattura-fornitore).
- Una fattura che addebita più della merce accettata è **In sospeso** una volta approvata. Quando il fornitore la corregge, tocchi **Registra la nota di credito** nella sua pagina: veda [Registrare la nota di credito di un fornitore](#registrare-la-nota-di-credito-di-un-fornitore).
- Registrare una fattura richiede **Registrare le fatture dei fornitori**. Deciderla richiede **Approvare le spese**.

**Vedi anche:** [Ciò che lo spazio deve: Da pagare](#ciò-che-lo-spazio-deve-da-pagare) · [Saldi dei fornitori](#saldi-dei-fornitori)

<!-- anchor: user.money.purchases.bill-state -->
### A che punto è una fattura fornitore

**Destinatari:** Amministratore · Proprietario

Vuole vedere a colpo d'occhio che cosa attende una fattura fornitore e fare il passo successivo.

**Passaggi**

1. Apra [Acquisti](https://fdittgen-png.github.io/deskilo/#/money/purchases) e tocchi **Acquisti**. La colonna **Stato** dice a che punto è ogni fattura; su un telefono lo stato è sulla scheda della fattura.
2. Tocchi la fattura. La prima riga della sua pagina dice lo stesso stato, con il passo successivo sotto.
3. Faccia ciò che lo stato richiede, come indica la tabella.

| Stato | Che cosa significa | Che cosa fare |
|---|---|---|
| **Bozza** | La fattura non è ancora stata inviata. | Tocchi **Modifica** per correggerla, poi **Invia all'approvazione**. |
| **In attesa di approvazione** | Decide un'altra persona. La pagina nomina chi può. | Chi può tocca **Approva** o **Rifiuta**. |
| **In sospeso** | La fattura differisce dalla merce accettata, e nulla viene pagato finché Lei non decide. | Tocchi il pulsante che inizia con **Sbloccare e dovere** e indichi il motivo: è poi dovuto l'intero importo. Oppure tocchi **Registra la nota di credito**. |
| **Da pagare** | Legge quanto resta e quando scade. | Tocchi **Registra pagamento**. |
| **Pagata** | Non resta nulla. Legge il giorno dell'ultimo pagamento. | Nulla. |
| **Saldata con nota di credito** | Non resta nulla, e una nota di credito ha saldato il resto. | Nulla. Ciò che il fornitore Le deve ancora può pagare la sua prossima fattura. |

**Quando il fornitore Le deve denaro.** Una nota di credito può riprendere più di quanto restava della sua fattura. La prossima fattura di quel fornitore nello stato **Da pagare** lo dice, per esempio «Atelier Plume Le deve 97,59 €». Tocchi **Usarlo per questa fattura**, controlli l'importo e confermi. La pagina dice quanto resta poi da pagare e quanto il fornitore Le deve ancora.

**Da sapere**

- Nulla viene saldato prima della Sua conferma, e può usare anche solo una parte del credito. Di più crediti viene proposto prima il più vecchio, uno alla volta. Un credito paga fatture nella propria valuta.
- Una fattura pagata in parte resta **Da pagare** e dice quanto resta.
- Un credito usato per errore si riprende come un pagamento, con **Storna**.
- Sbloccare una fattura richiede **Approvare le spese**, registrare una nota di credito **Registrare le fatture dei fornitori**, e pagare o usare un credito **Registrare i pagamenti ai soci**.

**Vedi anche:** [Una fattura fornitore, dalla registrazione all'approvazione](#una-fattura-fornitore-dalla-registrazione-allapprovazione) · [Ciò che lo spazio deve: Da pagare](#ciò-che-lo-spazio-deve-da-pagare)

<!-- anchor: user.money.purchases.bill-form -->
### Compilare una fattura fornitore

**Destinatari:** Amministratore · Proprietario

Ha davanti il documento del fornitore e vuole registrare ciò che addebita e l'IVA che l'azienda può detrarre.

**Passaggi**

1. Scelga il **Fornitore**.
2. Inserisca il **Numero di fattura** e la **Data della fattura** riportati sul documento.
3. Se la fattura addebita un ordine, lo scelga in **Ordine di acquisto**. Le sue righe vengono compilate per Lei.
4. Inserisca il **Totale imposte incluse** della riga.
5. Scelga l'aliquota in **IVA su questa spesa**, oppure **Senza IVA**.
6. In **A cosa serve?**, dica per che cosa l'ha comprato: per esempio **Uso quotidiano**, **Servizio acquistato**, **Merci per la rivendita** o **Attrezzatura durevole**.
7. Se una parte dell'IVA non si può detrarre, tocchi **Altro su questa riga** e abbassi la **Quota detraibile (%)**.
8. Tocchi **Aggiungi una riga** per ogni altra cosa riportata sul documento.
9. Confronti **IVA** e **Totale**, sotto le righe, con il documento.
10. Scelga la **Categoria**, controlli la **Scadenza** e tocchi **Salva bozza**.

**Da sapere**

- **Ciò che l'app propone.** L'aliquota IVA, la quota detraibile e l'uso vengono dall'ordine, dall'articolo, dall'ultima fattura di questo fornitore o dalla categoria. Ciò che sceglie Lei resta, anche se poi cambia altro. Per un fornitore all'estero solo l'ordine o una fattura precedente propone un'aliquota; altrimenti la scelga Lei.
- **Ciò che si detrae.** La frase sotto una riga indica la sua aliquota, la sua IVA e quanta di questa IVA è detraibile. Una fattura con una riga senza aliquota IVA non detrae nulla finché la sua IVA non è indicata: veda [Fatture che mancano nella dichiarazione IVA](#fatture-che-mancano-nella-dichiarazione-iva).
- **Altro su questa riga** contiene anche **Imposta inclusa**, per un documento che differisce di un centesimo, la **Descrizione**, l'**Articolo acquistato** con quantità e unità, e **Dove si imputa il costo**. Gli ultimi due ci sono quando l'azienda li usa.
- **L'ordine.** Gli importi partono da ciò che la merce accettata lascia da fatturare, tolte le fatture precedenti; finché nulla è accettato, dal totale dell'ordine. Li corregga secondo il documento. Le righe che aveva già inserito restano accanto a quelle dell'ordine: rimuova ciò che sarebbe addebitato due volte. In **Confronto con l'ordine**, una riga che fattura più dell'accettato offre **Usa la quantità accettata**.
- **La scadenza** si calcola dalla data della fattura e dal termine di pagamento del fornitore, altrimenti dal termine abituale dell'azienda. Un giorno inserito da Lei resta.
- Un'azienda senza IVA non vede né aliquota, né quota, né totale IVA.
- **I giorni di una fattura.** Da un addebito il modulo dice quando la banca ha pagato, per esempio **Pagata il 3 gennaio 2027, dalla banca**. Non è ancora la data della fattura: inserisca la **Data della fattura** o tocchi **La fattura ha la stessa data**. Senza la sua data la fattura resta una bozza; intanto può annotare quando è arrivata in **Ricevuta il**.
- **Questo si ripete regolarmente** fa di una fattura un costo ricorrente del suo fornitore: veda [Costi ricorrenti](#costi-ricorrenti).

**Vedi anche:** [La categoria di una fattura fornitore](#la-categoria-di-una-fattura-fornitore) · [Categorie di spesa](#categorie-di-spesa) · [Registrare una consegna](#registrare-una-consegna)

<!-- anchor: user.money.purchases.bill-draft -->
### Modificare una fattura in bozza

**Destinatari:** Amministratore · Proprietario

Ha salvato una fattura fornitore e vuole correggerla prima di inviarla all'approvazione.

**Passaggi**

1. Apra la bozza in **Acquisti** e tocchi **Modifica**. Il modulo mostra tutto ciò che ha salvato.
2. Corregga ciò che è sbagliato e tocchi **Salva bozza**.
3. Tocchi **Invia all'approvazione** quando la fattura è completa.

**Da sapere**

- **Un'altra persona ha modificato la bozza nel frattempo.** Non viene salvato nulla, e il modulo lo dice. I Suoi dati sono ancora lì: annoti ciò che Le serve, tocchi **Ricaricare e scartare i miei dati** e lo inserisca di nuovo.
- **Qualcuno ha inviato la bozza nel frattempo.** Non è più una bozza: il modulo si chiude e dice che i Suoi dati non sono stati salvati.
- **Una fattura senza data non viene inviata.** L'app dice che manca la data. Tocchi **Modifica**, inserisca la **Data della fattura** riportata sul documento, salvi e invii di nuovo la fattura.
- Si può modificare solo una bozza, e richiede **Registrare le fatture dei fornitori**.

**Vedi anche:** [Una fattura fornitore, dalla registrazione all'approvazione](#una-fattura-fornitore-dalla-registrazione-allapprovazione) · [Compilare una fattura fornitore](#compilare-una-fattura-fornitore)

<!-- anchor: user.money.purchases.delivery -->
### Registrare una consegna

**Destinatari:** Proprietario · Amministratore con il permesso

La merce di un ordine è arrivata e vuoi annotare ciò che è arrivato e averlo a magazzino.

**Passaggi**

1. Apri l’ordine inviato e tocca **Registra una consegna**.
2. Se tutto è arrivato come ordinato, controlla il giorno in **Arrivato il** e tocca **Registra la consegna**. È tutto.
3. Altrimenti tocca **Qualcosa è diverso**. Ogni riga mostra ciò che è stato ordinato; inserisci in **Arrivato** ciò che è arrivato e in **Rifiutato** ciò che ne hai rifiutato, con il motivo.
4. Per un altro posto, un lotto o un altro costo di una riga, tocca **Altro posto, lotto o costo**.

**Da sapere**

- **La merce che hai comprato e portato tu** non ha bisogno di un ordine prima: in **Nuovo ordine** scegli il fornitore, gli articoli e le quantità, poi tocca **Già qui**. L’ordine è salvato e segnato come inviato, senza e-mail, e si apre questo modulo. Se lo chiudi, l’ordine aspetta la sua consegna.
- **Un ordine che ha già fatto Lei**, per telefono o nel negozio del fornitore: concluda il modulo con **Salva e segna come inviato**. L’ordine viene salvato e segnato come inviato in un solo passo, senza e-mail, e si apre la sua pagina. Se non si riesce a segnarlo, la bozza resta e la pagina dice perché: tocchi lì **Segna come inviato**.
- Una riga di un nuovo ordine parte con l’unità, il prezzo e l’IVA con cui si compra l’articolo; per un fornitore estero l’IVA la scegli tu. **Ultimo prezzo pagato** mostra il prezzo dell’ultima fattura. Se cambi il prezzo, **Ricorda per questo fornitore** lo conserva per il prossimo ordine, appena questo è inviato. A un’azienda non registrata ai fini IVA non viene chiesta alcuna aliquota: il prezzo di una riga è quanto paga, imposte incluse.
- È accettato ciò che è arrivato meno ciò che è rifiutato. La merce rifiutata non entra mai a magazzino.
- **Metti la merce a magazzino** è attivo quando l’attività tiene a magazzino un articolo dell’ordine. La merce va al posto abituale di ogni articolo, al prezzo dell’ordine. Disattivalo per registrare solo la consegna.
- **L’IVA che non può detrarre** fa parte del costo di questa merce. Dodici sacchetti a 6,35 sono 76,20 senza IVA; una volta approvata la fattura del fornitore con 4,19 di questa IVA, costano 80,39. La fattura deve appartenere all’ordine e nominare l’articolo. Un costo che ha inserito Lei, e un prezzo che comprende già l’IVA, restano come sono.
- **Posto per tutta la consegna** manda ogni riga in un solo posto. Con un solo posto il campo non compare.
- Un ordine in un’altra valuta non ha un costo noto: inserisci il totale nella tua valuta, o lascialo.
- Se la connessione cade durante il salvataggio, il modulo dice che la consegna può essere salvata. Tocca **Controlla**: l’ordine viene riletto.
- La pagina dell’ordine mostra ogni articolo una volta: quanto è ordinato, ricevuto, rifiutato e a magazzino, il prezzo e il totale senza IVA, o imposte incluse se l’azienda non è registrata ai fini IVA. Tocchi la quantità a magazzino per vedere dove è andata la merce.
- **La variante ordinata.** Se un articolo esiste in più colori o taglie, la riga chiede quale si vuole; l’ordine, la sua pagina stampata e il ricevimento la indicano. All’arrivo della merce il modulo parte dalla variante ordinata; se è arrivato altro se ne sceglie un’altra e l’ordine resta com’era. Con un’azienda collegata la variante viene trasmessa: se il fornitore ne sceglie un’altra, prima viene chiesto il consenso, e se non ha un codice per quella ordinata la sceglie prima di confermare.
- Una bozza non ha ancora un numero. Indica il giorno in cui è stata iniziata, le righe e il totale, per distinguere due bozze.
- Quando della merce è stata accettata e nessuna fattura nomina l’ordine, **Registrare la fattura del fornitore** apre la fattura con il fornitore e l’ordine scelti.
- Una fattura registrata per l’ordine sta nella sua pagina con numero, stato e importo, e così una nota di credito. La tocchi per aprirla; **Indietro** riporta all’ordine. Una fattura ritirata non viene nominata.
- Il fornitore ha fatturato merce rifiutata? Una volta approvata quella fattura, l’ordine mostra **Registra la nota di credito**: veda [Registrare la nota di credito di un fornitore](#registrare-la-nota-di-credito-di-un-fornitore).
- **Che cosa succede alla merce che rifiuta.** Se l'ordine non è collegato, il modulo chiede **Che cosa succede alla merce rifiutata?** Scelga **Il fornitore la invia di nuovo**: quella quantità è di nuovo aperta nell'ordine e la riceve più tardi come ogni altra consegna. Oppure scelga **La questione è chiusa**. Può cambiare la risposta nella pagina dell'ordine: **Alla fine viene inviata di nuovo** oppure **Non arriva più**. Se l'ordine è collegato, il modulo non chiede nulla: il fornitore dice se la merce viene inviata di nuovo, e il Suo ordine lo mostra.
- Per la merce che viene inviata di nuovo non c'è una seconda fattura né una nota di credito. Per quella che non arriva più, il fornitore Le deve una nota di credito se è stata fatturata.

**Vedi anche:** [Una fattura fornitore, dalla registrazione all'approvazione](#una-fattura-fornitore-dalla-registrazione-allapprovazione)

<!-- anchor: user.money.purchases.credit-note -->
### Registrare la nota di credito di un fornitore

**Destinatari:** Amministratore · Proprietario

Un fornitore storna una parte di una fattura, per esempio per merce che Lei ha rifiutato, e Lei vuole che il dovuto sia di nuovo giusto.

**Passaggi**

1. Cominci da dove si trova. Nella pagina di una fattura bloccata, o dell'ordine la cui merce rifiutata è stata fatturata, tocchi **Registra la nota di credito**. Per ogni altra fattura approvata, tocchi **Aggiungi acquisto / spesa** in **Acquisti**, scelga **Nota di credito di un fornitore**, poi il **Fornitore** e la fattura sotto **Quale fattura corregge?**.
2. Inserisca il **Numero della nota di credito** e controlli la **Data della nota di credito**: entrambi sono sul documento.
3. Confronti **Che cosa viene stornato** con il documento. La merce fatturata ma non accettata è già compilata; ogni altra riga parte da niente. Corregga la **Quantità stornata** oppure, su una riga senza quantità, l'**Importo stornato, IVA inclusa**.
4. Legga l'ultima riga. Dice quanto resterà da pagare sulla fattura, o quanto il fornitore Le dovrà.
5. Tocchi **Salva e applica**. La nota di credito conta subito e si apre la sua pagina. Per applicarla più tardi, tocchi **Salva bozza**.

**Da sapere**

- **Non può applicarla Lei?** Allora c'è solo **Salva bozza**, e il modulo dice chi può applicarla. Quella persona apre la bozza in **Acquisti** e tocca **Applica alla sua fattura**. Registrarla richiede **Registrare le fatture dei fornitori**, applicarla richiede **Approvare le spese**.
- **Una fattura bloccata** si sblocca da sola appena ciò che addebita ancora corrisponde alla merce accettata.
- **Una fattura pagata** resta pagata: il fornitore Le deve ciò che la nota di credito storna. Quando arriva il denaro, scelga la nota di credito su quel movimento: veda [Assegnare i movimenti bancari](#assegnare-i-movimenti-bancari).
- **La fattura e le sue note di credito si nominano a vicenda.** La fattura le elenca sotto **Note di credito di questa fattura**, ciascuna come **Applicata**, **Non ancora applicata** o **Ritirata**; la nota di credito nomina la fattura che corregge. Ne tocchi una per aprirla. Finché una bozza storna già tutta la merce rifiutata, l'ordine mostra invece **Apri la bozza della nota di credito**.

**Vedi anche:** [Una fattura fornitore, dalla registrazione all'approvazione](#una-fattura-fornitore-dalla-registrazione-allapprovazione) · [Registrare una consegna](#registrare-una-consegna)

<!-- anchor: user.money.purchases.linked -->
### Una fattura di un’azienda collegata

**Destinatari:** Amministratore · Proprietario

Un’azienda collegata che La rifornisce Le invia la sua fattura direttamente. Nessuno la ridigita: Lei la guarda, la registra, ed è una bozza nei Suoi acquisti.

**Passaggi**

1. La fattura si trova in [Cosa la aspetta](https://fdittgen-png.github.io/deskilo/#/attention), con il suo numero, l’azienda e l’importo. Più fatture vi stanno in una sola riga. In [Acquisti](https://fdittgen-png.github.io/deskilo/#/money/purchases) attendono sotto **Fatture di attività collegate**.
2. Tocchi la fattura. La pagina è compilata con le righe, l’IVA e la scadenza come le indica il venditore, e il fornitore è la Sua scheda di quell’azienda.
3. Legga ciò che è detto in alto: **Da controllare** e **Conto nuovo**, quando c’è qualcosa.
4. Scelga **Registra**. La fattura è ora una bozza di acquisto, e si apre la sua pagina. Da lì viene inviata all’approvazione e pagata come ogni altra fattura.

**Da sapere**

- **Da controllare** nomina ciò che va guardato: c’è già un’altra fattura con questo numero (se è quasi uguale, viene indicato che cosa cambia), il numero fiscale non è quello che ha registrato, o la fattura è arrivata due volte con conti di pagamento diversi. Può comunque registrare la fattura.
- **Conto nuovo.** L’app dice **Conto nuovo. Chieda a … prima di pagare** con il nome dell’azienda quando non ha ancora deciso su nessuna fattura di questa azienda con questo conto. Chieda per una via che già conosce, non con i dati della fattura. **Scrivere** invia un messaggio all’azienda: la fattura resta aperta come l’ha lasciata, e **Apri la conversazione** La porta lì. La scheda del fornitore non viene modificata. L’avviso si trova anche sulla pagina dell’acquisto finché non è approvato o rifiutato.
- **Una nota di credito** si apre con la fattura che corregge. Se l’app non trova una Sua fattura approvata, la scelga sotto **Quale fattura corregge?**. Poi la salvi come in [Registrare la nota di credito di un fornitore](#registrare-la-nota-di-credito-di-un-fornitore).
- **Si registra una volta.** Se qualcuno è stato più veloce, l’app lo dice e apre quella bozza.
- **Senza il diritto di registrare acquisti** (**Registrare le fatture dei fornitori**) può leggere la fattura, e la registra chi gestisce gli acquisti. Per vederla Le serve **Consultare le finanze dello spazio**.
- Nulla viene approvato, contabilizzato o pagato da solo. Il venditore non viene a sapere che cosa Lei fa della fattura, a meno che Lei attivi che venga avvisato di un rifiuto: veda [Rifiutare una fattura e avvisare il fornitore](#rifiutare-una-fattura-e-avvisare-il-fornitore).

**Vedere anche:** [Inviare una fattura direttamente a un’azienda collegata](#inviare-una-fattura-direttamente-a-unazienda-collegata) · [Lavorare con un’azienda collegata](#lavorare-con-unazienda-collegata) · [Una fattura fornitore, dalla registrazione all'approvazione](#una-fattura-fornitore-dalla-registrazione-allapprovazione)

<!-- anchor: user.money.purchases.refusal -->
### Rifiutare una fattura e avvisare il fornitore

**Destinatari:** Amministratore · Proprietario

Una fattura di un’azienda collegata è sbagliata, e il fornitore deve poter leggere perché senza una Sua telefonata. Se ne occupa un interruttore nel collegamento. All’inizio è disattivato.

**Passaggi**

1. Apra il fornitore e scelga **Gestire** in **Azienda collegata**.
2. Attivi **Avvisare … quando rifiuta una fattura**; vi compare il nome del fornitore.
3. Se una fattura è sbagliata, apra **Fatture elettroniche ricevute** da [Contabilità e IVA](https://fdittgen-png.github.io/deskilo/#/money/accounting), la cerchi in **Fatture dei fornitori** e tocchi **Respingi**.
4. Scriva il **Motivo**. Prima del pulsante legge **Il fornitore leggerà questo motivo.** Poi tocchi **Respingi**.

**Da sapere**

- **Che cosa legge il fornitore.** Il Suo motivo e il giorno, e se una fattura è stata aperta. Non si dice mai altro: né chi l’ha rifiutata, né se una fattura è registrata o pagata.
- **Da quando vale.** Da quando lo attiva. Ciò che ha rifiutato prima non viene detto, e il fornitore sa se una fattura è stata aperta solo per quelle che arrivano dopo. Un rifiuto che è stato detto resta al fornitore, anche se Lei lo disattiva o se il collegamento termina.
- **Finché è disattivato,** il fornitore legge **Consegnata** per ogni fattura, che Lei l’abbia aperta, rifiutata o nessuna delle due cose.
- **Rifiuti prima di registrare.** Una fattura che è già un Suo acquisto non si può più respingere lì, e un rifiuto non si può ritirare. Il fornitore corregge una fattura rifiutata con una nota di credito e ne invia una nuova.
- **Chi può farlo.** Le servono **Approvare le spese** e **Consultare le finanze dello spazio**. L’interruttore c’è solo dove la Sua azienda ha **Fatture elettroniche ricevute**, cioè con **Fatture** e **Recapito delle fatture al cliente** nelle [Funzionalità](https://fdittgen-png.github.io/deskilo/#/features). Se è già attivo, resta finché Lei non lo disattiva. Per un’azienda su un altro server questo interruttore non esiste.

**Vedi anche:** [Una fattura di un’azienda collegata](#una-fattura-di-unazienda-collegata) · [Fatture elettroniche ricevute](#fatture-elettroniche-ricevute) · [Lavorare con un’azienda collegata](#lavorare-con-unazienda-collegata)

<!-- anchor: user.money.purchases.category -->
### La categoria di una fattura fornitore

**Destinatari:** Amministratore · Proprietario

Vuole classificare ogni fattura fornitore secondo ciò per cui si è speso, così da ritrovare insieme gli acquisti dello stesso tipo.

**Passaggi**

1. Quando registra una fattura, scelga la sua **Categoria** (facoltativa) tra le categorie di spesa dell'azienda, oppure **Nessuna categoria**. Appena sceglie il **Fornitore**, viene proposta la categoria dell'ultima fattura di quel fornitore: «Proposta dall'ultima fattura di questo fornitore».
2. Per ritrovare le fatture di un tipo, apra **Acquisti** e scelga una **Categoria** sopra l'elenco dei documenti. **Tutte le categorie** mostra di nuovo tutti i documenti.
3. Per cambiare la categoria di una fattura in bozza, la apra dall'elenco e scelga un'altra **Categoria** nel suo dettaglio. Cambia solo la categoria; il resto della bozza resta com'è.

**Da sapere**

- Le categorie sono lo stesso elenco delle spese, tenuto in **Categorie di spesa**. Senza questa funzione, una fattura non ha categoria e l'elenco non ha filtro.
- La proposta segue il fornitore finché non sceglie Lei una categoria. Una categoria ritirata dopo quell'ultima fattura non viene proposta.
- Una volta inviata all'approvazione, la categoria di una fattura non cambia più: il suo dettaglio la mostra. Cambiarla in una bozza richiede **Registrare le fatture dei fornitori**.
- Una bozza conserva una categoria ritirata dopo che è stata scelta; una categoria ritirata non è offerta per nessun'altra fattura. Il filtro offre anche le categorie ritirate, così le fatture più vecchie restano reperibili sotto di esse.

**Vedi anche:** [Categorie di spesa](#categorie-di-spesa) · [Una fattura fornitore, dalla registrazione all'approvazione](#una-fattura-fornitore-dalla-registrazione-allapprovazione)

<!-- anchor: user.money.purchases.to-pay -->
### Ciò che lo spazio deve: Da pagare

**Destinatari:** Amministratore · Proprietario

Vuole vedere ciò che lo spazio deve ancora e registrare ciò che è stato pagato.

**Passaggi**

1. In **Acquisti**, apra la scheda **Da pagare**, oppure apra [Cassa](https://fdittgen-png.github.io/deskilo/#/money/cash) e tocchi **Da pagare**.
2. Legga **Dovuto ai fornitori** per le fatture approvate e **Dovuto ai soci** per i rimborsi delle ricevute approvate.
3. Tocchi **Registra pagamento** su una riga. Inserisca l'**Importo pagato**, la data (**Pagato il**), il **Metodo** e, se vuole, un **Riferimento (facoltativo)**.
4. Per un socio che deve anche denaro allo spazio, tocchi invece **Compensa con una fattura**. Scelga la **Fattura**: il credito salda quella fattura aperta invece di essere pagato.
5. Per applicare una nota di credito del fornitore, tocchi **Applica alla sua fattura** sulla nota di credito. Per inserirne una, veda [Registrare la nota di credito di un fornitore](#registrare-la-nota-di-credito-di-un-fornitore).

**Da sapere**

- Registri solo il denaro effettivamente pagato. Il pagamento è dichiarato da Lei; la banca non lo conferma.
- Un pagamento errato non viene mai cancellato. Tocchi **Storna** e indichi il motivo. Un pagamento già applicato a una fattura non può essere stornato.
- Una compensazione mantiene le vendite e l'IVA della fattura; ne spiega solo il pagamento.
- Una nota di credito si applica a una fattura approvata dello stesso fornitore, anche in sospeso o pagata, e non storna mai più di quanto la fattura ha addebitato. Ciò che supera l'importo aperto glielo deve il fornitore: veda [A che punto è una fattura fornitore](#a-che-punto-è-una-fattura-fornitore). La applica una persona diversa da chi l'ha registrata, e una persona diversa dal membro a cui è dovuto paga, compensa o storna un rimborso, salvo che nessun altro possa o che l'importo sia sotto quello dell'impostazione **Una sola persona può approvare una fattura sotto**. Questo importo è nella valuta dello spazio; un rimborso o una nota di credito in un'altra valuta conta al cambio che un'altra persona ha registrato per esso.
- Nelle impostazioni dello spazio, **Una seconda persona registra i pagamenti a partire da** significa che un pagamento di almeno quell'importo non può essere registrato dalla persona che ha approvato la fattura che paga. Un importo in un'altra valuta conta al cambio che un'altra persona ha registrato per esso; altrimenti un'altra persona registra il pagamento. 0 disattiva la regola. Se chi ha approvato è l'unica persona che può registrare pagamenti, lo registra, e ciò resta negli eventi.
- Registrare un pagamento richiede **Registrare i pagamenti ai soci**; una compensazione richiede **Emettere fatture e riconciliare pagamenti**.

**Vedi anche:** [La pagina Cassa](#la-pagina-cassa)

<!-- anchor: user.money.purchases.recurring -->
### Costi ricorrenti

**Destinatari:** Proprietario · Amministratore con il permesso

L'azienda paga regolarmente un fornitore, per internet o un'assicurazione, e Lei vuole vedere che cosa è atteso ogni volta.

**Passaggi**

1. Apra [Acquisti](https://fdittgen-png.github.io/deskilo/#/money/purchases) e tocchi [Costi ricorrenti](https://fdittgen-png.github.io/deskilo/#/money/recurring-costs). L'elenco mostra ogni contratto in corso con il fornitore, il prezzo e il prossimo giorno atteso. **Terminati** mostra quelli conclusi.
2. Tocchi **Nuovo costo ricorrente**. Non serve alcuna fattura.
3. Scelga il **Fornitore**, dica di che cosa si tratta e inserisca l'**Importo** e il giorno del primo pagamento.
4. Indichi ogni quanto si ripete in **Ogni**. In **Fine** dica quando smette: **Quando lo termina**, **Dopo un numero di volte** o **In un giorno**.
5. Tocchi **Programma**.

**Da sapere**

- **Da dove si trova.** **Questo si ripete regolarmente** apre lo stesso modulo con ciò che lì è noto: nella pagina di un fornitore, in una fattura fornitore e su un'uscita di denaro della banca. Una fattura approvata che un addebito bancario ha pagato offre **Questo torna ogni mese**.
- **Un primo giorno nel passato.** Il modulo dice quante scadenze passate saranno attese dopo il salvataggio. Le loro fatture si abbinano in seguito.
- **Un fornitore con un contratto in corso.** Da una fattura, da un addebito o dal fornitore, DesKilo chiede prima se è una delle sue fatture. Tocchi il contratto per abbinarla, per esempio **Abbina a Internet, 24,99 €**, oppure **Un altro** per inserire un secondo contratto.
- Gli affitti non sono elencati qui: veda [Il contratto di locazione dei locali](#il-contratto-di-locazione-dei-locali) e [Sale in affitto](#sale-in-affitto). Ciò che Lei anticipa e Le viene rimborsato è un'altra cosa: veda [Spese programmate](#spese-programmate).
- Servono **Registrare le fatture dei fornitori** e **Spese programmate** attivata in [Funzionalità](#un-interruttore-di-funzionalità).

**Vedi anche:** [Abbinare le fatture di un costo ricorrente](#abbinare-le-fatture-di-un-costo-ricorrente) · [Cambiare il prezzo di un costo ricorrente o terminarlo](#cambiare-il-prezzo-di-un-costo-ricorrente-o-terminarlo)

<!-- anchor: user.money.purchases.recurring-bills -->
### Abbinare le fatture di un costo ricorrente

**Destinatari:** Proprietario · Amministratore con il permesso

È arrivata una fattura o un addebito bancario e vuole che prenda il posto di ciò che il contratto attendeva.

**Passaggi**

1. Apra [Costi ricorrenti](https://fdittgen-png.github.io/deskilo/#/money/recurring-costs) e tocchi il contratto. Sotto **Scadenze** ogni scadenza è **Atteso**, **Parzialmente abbinato** o **Abbinato**.
2. Tocchi **Abbina una fattura** su una scadenza. Scelga la **Fattura** e la **Riga della fattura**, e inserisca l'**Importo coperto**.
3. Se c'è solo l'addebito, apra il suo movimento in [Estratti conto](https://fdittgen-png.github.io/deskilo/#/money/bank). Sotto **Previsto da un contratto** scelga la scadenza che paga, poi tocchi **Registrare la fattura del fornitore**.
4. Il modulo nomina la scadenza. Una volta salvata, la fattura va in approvazione ed è abbinata a quella scadenza.

**Da sapere**

- Una fattura abbinata sostituisce ciò che era atteso; non aggiunge mai un secondo costo.
- **Non abbinare a questa scadenza** nel modulo ne fa una fattura come le altre.
- Se la fattura è stata salvata ma non abbinata, DesKilo lo dice. La abbini nella pagina del contratto.
- Una fattura che differisce dal prezzo e un abbinamento errato si trattano come per un affitto: veda [Le scadenze del canone e le fatture che le coprono](#le-scadenze-del-canone-e-le-fatture-che-le-coprono).

**Vedi anche:** [Compilare una fattura fornitore](#compilare-una-fattura-fornitore) · [Assegnare i movimenti bancari](#assegnare-i-movimenti-bancari)

<!-- anchor: user.money.purchases.recurring-change -->
### Cambiare il prezzo di un costo ricorrente o terminarlo

**Destinatari:** Proprietario · Amministratore con il permesso

Il fornitore applica un nuovo prezzo, oppure il contratto è finito.

**Passaggi**

1. Apra [Costi ricorrenti](https://fdittgen-png.github.io/deskilo/#/money/recurring-costs) e tocchi il contratto.
2. Per un altro prezzo tocchi **Nuovo prezzo**. Inserisca l'**Importo** e, sotto **Valido dal**, il primo giorno. Il modulo dice da quale scadenza conta il prezzo. Tocchi **Salva il nuovo prezzo**.
3. Per chiudere il contratto tocchi **Termina**, scelga l'**Ultimo giorno** e, se vuole, un motivo. Tocchi di nuovo **Termina**.

**Da sapere**

- Le scadenze precedenti mantengono il loro prezzo. La pagina del contratto elenca tutti i prezzi sotto **Prezzi**.
- Una scadenza già abbinata a una fattura, o con un prezzo proprio, lo mantiene: scelga un giorno successivo per il nuovo prezzo.
- Ciò che è atteso dopo l'ultimo giorno scompare. Le scadenze abbinate a una fattura restano.

**Vedi anche:** [Costi ricorrenti](#costi-ricorrenti)

<!-- anchor: user.money.purchases.lease -->
### Il contratto di locazione dei locali

**Destinatari:** Proprietario · Amministratore con il permesso

Lo spazio prende in affitto i suoi locali, e vuole registrare una sola volta il canone e le spese che deve, con la loro storia.

<!-- image: user-money-purchases-lease -->

**Passaggi**

1. Apra [Acquisti](https://fdittgen-png.github.io/deskilo/#/money/purchases) e tocchi **Contratto di locazione**.
2. Tocchi **Aggiungi un contratto**. Un contratto si registra in tre passaggi. In **I locali**, scelga il **Locatore (un fornitore)** e scriva i **Locali (indirizzo)**. Aggiunga **Fisso fino al**, **Preavviso in mesi** e il **Deposito** se il contratto li prevede; il resto è ripiegato sotto **Superficie e indicizzazione**.
3. In **Che cosa comprende**, selezioni i piani o le sale che prende in affitto: veda [I luoghi compresi in un contratto di locazione](#i-luoghi-compresi-in-un-contratto-di-locazione).
4. In **Inizio e affitto**, indichi l'**Inizio**, il **Primo importo** e la frequenza (**Pagamento**). **I primi periodi** mostrano che cosa sarà dovuto e per quali giorni. Tocchi **Attiva il contratto** e il contratto è in corso. Oppure tocchi **Salva bozza** e lo finisca un altro giorno con **Continua la bozza**.
5. Per le spese, o quando il canone cambia, tocchi **Nuovo importo** in **Canone e spese**. Scelga la **Voce** (**Canone**, **Anticipo spese** o **Altra voce**), l'**Importo**, la frequenza (**Pagamento**) e il giorno di inizio (**Dal**). Sostituisce l'importo in vigore della stessa voce; il precedente resta nella storia.
6. Per terminare il contratto, tocchi **Dare disdetta**. Inserisca **Disdetta data il**, **Il contratto termina il** e **Perché termina?**. Viene poi elencato ciò che è ancora previsto nei luoghi: veda [Come vengono usati i luoghi di un contratto di locazione](#come-vengono-usati-i-luoghi-di-un-contratto-di-locazione).
7. Quando il locatore fattura le spese dell'anno, tocchi **Conguagliare le spese**. Inserisca il periodo, l'**Importo fatturato** e il giorno di pagamento (**Scadenza il**).

**Da sapere**

- Registri prima il locatore come fornitore.
- Dopo la disdetta, gli importi programmati si fermano al giorno in cui il contratto termina. Le scadenze già presentate restano.
- Un conguaglio detrae gli anticipi pagati nel periodo: un saldo è dovuto nel giorno scelto, un'eccedenza è registrata come credito. Un periodo si conguaglia una sola volta.
- Registrare il contratto richiede **Registrare il contratto di locazione**; lo spazio deve avere attivato **Contratto di locazione dei locali**.
- **Ripartizione dell'affitto**, su un contratto in corso, dice quale regola divide l'affitto fra le sue sale, o che nessuna lo fa, che due regole lo reclamano o che è la fattura stessa a indicare il posto. Si legge dall'ultima fattura approvata collegata all'affitto. Tocchi la riga per aprire la regola, se può modificare le regole. Vede la riga se può leggere il contratto e le cifre dei costi. Altro nella [guida del titolare](#costi-scadenze-e-costi-condivisi-nellanalisi).

**Vedi anche:** [Le scadenze del canone e le fatture che le coprono](#le-scadenze-del-canone-e-le-fatture-che-le-coprono) · [Saldi dei fornitori](#saldi-dei-fornitori)

<!-- anchor: user.money.purchases.lease.places -->
### I luoghi compresi in un contratto di locazione

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole sapere quale sala fa parte di quale contratto e non prendere mai in affitto due volte la stessa sala.

**Passaggi**

1. Apra [Acquisti](https://fdittgen-png.github.io/deskilo/#/money/purchases) e tocchi **Contratto di locazione**. Registri un nuovo contratto, oppure tocchi **Modifica** su uno in corso.
2. In **Luoghi compresi**, selezioni che cosa prende in affitto: un piano, una sala, un tavolo o un posto, oppure un'intera sede se ne ha più di una. Un piano comprende tutte le sue sale. Se ne affitta solo alcune, selezioni quelle e non il piano.
3. Quando un luogo è rifiutato, il motivo compare sotto la scelta. Se il luogo fa parte di un altro contratto in corso, tolga qui la selezione, oppure gli dia prima un ultimo giorno nell'altro contratto.
4. Quando un luogo lascia un contratto in corso, tocchi **Modifica** sul contratto, tolga la selezione e scelga l'ultimo giorno del luogo. Fa parte del contratto fino a quel giorno compreso.

**Da sapere**

- Può tralasciare i luoghi e indicarli più tardi. Il contratto è in corso lo stesso.
- Una bozza non blocca nessuno: due bozze possono indicare la stessa sala. Un contratto in corso conserva i suoi luoghi fino al suo ultimo giorno, e nessun altro contratto può prenderli per gli stessi giorni, nemmeno come bozza.
- Indicare i luoghi non ripartisce il canone tra loro. Il canone resta un solo costo del contratto.
- Un luogo aggiunto a un contratto in corso ne fa parte da oggi. Se subentra a uno che se ne va, comincia il giorno dopo.

**Vedi anche:** [Il contratto di locazione dei locali](#il-contratto-di-locazione-dei-locali) · [Come vengono usati i luoghi di un contratto di locazione](#come-vengono-usati-i-luoghi-di-un-contratto-di-locazione) · [Sale in affitto](#sale-in-affitto)

<!-- anchor: user.money.purchases.lease.use -->
### Come vengono usati i luoghi di un contratto di locazione

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole sapere a che cosa serve una sala in affitto e che cosa vi è ancora previsto quando il contratto termina.

**Passaggi**

1. Apra [Acquisti](https://fdittgen-png.github.io/deskilo/#/money/purchases) e tocchi **Contratto di locazione**. Su un contratto in corso che indica i suoi luoghi, tocchi **Come viene usato**. Si apre la settimana di oggi.
2. Passi a un'altra settimana con le frecce **Settimana precedente** e **Settimana successiva**, oppure tocchi **Scegli un giorno**.
3. Legga che cosa sta sotto ogni luogo: se si può prenotare, le sue sale dei corsi, le lezioni e le prenotazioni della settimana con giorno e ora. **Non usato questa settimana** indica che non vi è previsto nulla.
4. Tocchi **Mostra nel calendario** per aprire un luogo nel calendario, nella stessa settimana. Vede questo luogo, ciò che ne fa parte e le prenotazioni che lo occupano insieme ad altro. Sopra i giorni sta **Luogo** con il suo nome; tocchi la sua croce per rivedere tutti i luoghi.
5. Dopo aver dato la disdetta, o tolto un luogo da un contratto in corso, si apre **Cosa finisce con esso**. Vi trova le lezioni, le lezioni settimanali e le prenotazioni ancora previste nei luoghi dopo il loro ultimo giorno.

**Da sapere**

- Nulla viene annullato e nessuno viene avvisato. Decide Lei che cosa fare delle lezioni e delle prenotazioni.
- Ciò che un altro contratto in corso, o un altro luogo di questo contratto, copre ancora non è nell'elenco. Una bozza non copre nulla.
- Può rileggere l'elenco in **Come viene usato**, sotto i luoghi.
- Se la disdetta attende una decisione, vede l'elenco per la fine richiesta. Il contratto prosegue finché la disdetta non è accettata.
- Qui non si vede chi ha prenotato, solo il luogo e l'ora.
- La pagina di un luogo indica il contratto che lo copre, e il suo ultimo giorno se c'è. Lo vede solo chi può leggere il contratto.

**Vedi anche:** [Il contratto di locazione dei locali](#il-contratto-di-locazione-dei-locali) · [I luoghi compresi in un contratto di locazione](#i-luoghi-compresi-in-un-contratto-di-locazione) · [Filtrare il Calendario](#filtrare-il-calendario)

<!-- anchor: user.money.purchases.commitments -->
### Le scadenze del canone e le fatture che le coprono

**Destinatari:** Proprietario · Amministratore con il permesso

Il contratto o una sala in affitto attende un canone ogni mese, e vuole abbinare ogni mese alla fattura del locatore, senza contare il costo due volte.

**Passaggi**

1. In **Contratto di locazione** o **Sale in affitto**, tocchi **Scadenze**.
2. Legga ogni mese: **Atteso**, **Parzialmente abbinato** o **Abbinato**.
3. Tocchi **Abbina una fattura** su un mese. Scelga la **Fattura** e la **Riga della fattura**, e inserisca l'**Importo coperto**.
4. Se la fattura differisce da ciò che il mese attende, tocchi **Accetta la differenza** e scriva **Perché la fattura è diversa**.
5. Un abbinamento errato si annulla con **Annulla** e il suo motivo.

**Da sapere**

- Una fattura abbinata a un mese sostituisce l'attesa di quel mese; non aggiunge mai un secondo costo.
- Si abbinano solo fatture fornitore del locatore in attesa o approvate, fino a quanto il mese attende ancora.
- Una differenza accettata va ai validatori: nulla cambia finché non decidono.

**Vedi anche:** [Il contratto di locazione dei locali](#il-contratto-di-locazione-dei-locali) · [Sale in affitto](#sale-in-affitto)

<!-- anchor: user.money.purchases.rented-rooms -->
### Sale in affitto

**Destinatari:** Proprietario · Amministratore con il permesso

Lo spazio prende in affitto sale da un locatore, e vuole che i membri le prenotino solo durante l'affitto, e solo quelli che sceglie Lei.

<!-- image: user-money-purchases-rented-rooms -->

**Passaggi**

1. Nella planimetria, apra **Prenotabile per intero** sul piano e attivi **Questo piano ci è affittato da qualcun altro**; oppure lo attivi in **Sale in affitto**, sotto **Piani**. Le sue sale si prenotano allora solo all'interno di una locazione.
2. Apra [Acquisti](https://fdittgen-png.github.io/deskilo/#/money/purchases), tocchi **Sale in affitto** e poi **Affittare questa sala** su una sala.
3. Scelga il **Locatore**, il **Primo giorno** e, se l'affitto termina, l'**Ultimo giorno (facoltativo)**. Inserisca il **Costo mensile per lo spazio** e la **Tariffa per mezza giornata per un membro (facoltativa)**.
4. Scelga chi può prenotare: **Aperta a tutti i membri**, oppure **Aperta anche a questi membri**, **Aperta anche a questi ruoli** o **Aperta anche a questi piani**, ciascuno con la propria tariffa se vuole.
5. Per affittare la sala ai Suoi clienti, attivi **Affittare ai clienti**. L'opzione c'è quando lo spazio affitta posti ai clienti. Controlli prima il Suo contratto: è il contratto a dire se il locatore lo permette.
6. Metta lo **Stato** su **Attivo: prenotabile** e tocchi **Salva**.

**Da sapere**

- Una sala in affitto si prenota solo nel periodo dell'affitto, e solo dalle persone scelte. Nessun altro la vede.
- **Affittare ai clienti** non mostra la sala a nessuno e non permette a nessuno di prenotarla da sé: solo chi affitta i posti la prenota per un cliente, nel periodo dell'affitto. Se la disattiva, gli affitti già prenotati restano; i nuovi sono rifiutati.
- Finché lo stato è **Bozza: non prenotabile**, nessuno può prenotarla. Una volta **Terminato** l'affitto, la sala non è prenotabile fino a un nuovo affitto.
- Il costo mensile compare in **Scadenze**, da abbinare alle fatture del locatore.
- Gestire le sale in affitto richiede **Gestire sedi e modificare la planimetria**; lo spazio deve avere attivato **Sale in affitto**.

**Vedi anche:** [Le scadenze del canone e le fatture che le coprono](#le-scadenze-del-canone-e-le-fatture-che-le-coprono)

<!-- anchor: user.money.purchases.equipment -->
### Il registro delle attrezzature

**Destinatari:** Proprietario · Amministratore con il permesso

Lo spazio ha acquistato un'attrezzatura durevole, e vuole registrarla e trattarla come decide il Suo commercialista.

<!-- image: user-money-purchases-equipment -->

**Passaggi**

1. Sull'acquisto, classifichi la riga come attrezzatura durevole.
2. Apra [Acquisti](https://fdittgen-png.github.io/deskilo/#/money/purchases), tocchi **Attrezzature** e poi **Registra un'attrezzatura**. Scelga la **Riga d'acquisto** e dia il **Nome dell'attrezzatura**.
3. Tocchi **Decidi il trattamento**. Scelga **Capitalizza come attrezzatura** o **Imputa a costo**, scriva il **Fondamento della decisione** e aggiunga **In uso dal** solo se lo sa.
4. Per conservare le cifre del Suo commercialista, tocchi **Valutazioni del commercialista** e **Importare un file** (o **Inserire un bene**). Controlli l'anteprima e tocchi **Conferma**.

**Da sapere**

- Ogni attrezzatura mostra il suo stato: **In attesa di trattamento**, **Capitalizzata, in uso**, **Imputata a costo** o **Dismessa**.
- Il costo è noto quando la quota di IVA detraibile dell'acquisto è qualificata.
- Le valutazioni sono solo documentazione: non se ne registra nulla, e una cifra vuota resta sconosciuta. Un lotto successivo sostituisce il precedente e dice perché.
- Registrare richiede **Registrare le fatture dei fornitori**; decidere il trattamento e le valutazioni richiedono **Gestire tariffe e regole di fatturazione** e **Consultare le finanze dello spazio**.

**Vedi anche:** [Una fattura fornitore, dalla registrazione all'approvazione](#una-fattura-fornitore-dalla-registrazione-allapprovazione)

<!-- anchor: user.money.cash -->
### La pagina Cassa

**Destinatari:** Amministratore · Proprietario

Vuole vedere il denaro registrato in entrata e in uscita, e ciò che resta da pagare.

<!-- image: user-money-cash -->

**Passaggi**

1. Apra [Cassa](https://fdittgen-png.github.io/deskilo/#/money/cash), oppure tocchi **Cassa** in [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/money).
2. Tocchi **Entrate e uscite per mese** per i pagamenti registrati, mese per mese.
3. Tocchi **Da pagare** per ciò che lo spazio deve ancora.
4. Tocchi **Estratti conto** per importare un estratto e riconciliarne le righe, se lo spazio li usa.

**Da sapere**

- La pagina mostra pagamenti registrati, non un saldo bancario riconciliato.
- Compare per gli amministratori quando lo stato dello spazio o gli acquisti sono attivi.

**Vedi anche:** [Ciò che lo spazio deve: Da pagare](#ciò-che-lo-spazio-deve-da-pagare)

<!-- anchor: user.money.bank.accounts -->
### Conti bancari

**Destinatari:** Amministratore · Proprietario

Un conto bancario è un unico record dell'attività: il conto in cui si importano i suoi estratti, qualunque nome gli diano i file della banca.

**Passaggi**

1. Apra **Impostazioni**, poi **Dati anagrafici**, poi **Conti bancari**.
2. Tocchi **Aggiungere un conto bancario** e indichi **Nome**, **IBAN**, eventuali **Altri identificativi** e i nomi con cui è **Noto anche come** (uno per riga), la **Valuta** e, se l'attività tiene qui la contabilità, il **Conto contabile**.
3. All'importazione di un estratto, scelga il suo conto: un file dello stesso conto con due nomi non importa mai due volte un movimento.

**Da sapere**

- **Estratti senza conto** elenca i nomi con cui sono stati importati estratti e che nessun conto porta ancora. Tocchi **Aggiungere a un conto** per aggiungere un nome al suo conto: i suoi estratti sono allora di quel conto.
- Un nome, un IBAN o un identificativo appartiene a un solo conto.
- Un conto non più usato si archivia: i suoi estratti lo conservano.

<!-- anchor: user.money.bank.lines -->
### Assegnare i movimenti bancari

**Destinatari:** Amministratore · Proprietario

Ogni movimento di un estratto importato attende che una persona dica che cos'è. Un suggerimento è solo una proposta: nulla è deciso finché non lo confermi.

**Passaggi**

1. Apri [Estratti conto](https://fdittgen-png.github.io/deskilo/#/money/bank) e tocca un estratto: i suoi movimenti sono elencati sotto **2 · Assegnare i movimenti**. L'attività **Abbinare 17 movimenti bancari** sotto **Da fare**, e **Movimenti bancari da abbinare** nella contabilità, portano direttamente a questo lavoro: se un solo estratto ha movimenti da trattare, si apre con questi in alto e quelli già trattati sotto. Se più estratti ne hanno, questi vengono per primi, ciascuno con il numero da trattare.
2. Denaro in entrata: tocca il movimento e scegli la fattura che paga. Le più probabili sono in cima, ognuna con il suo motivo: *Importo uguale, numero nel testo, 2 giorni di distanza*. Si apre **Controlla il pagamento**, che mostra per ogni fattura quanto è aperto, quanto copre questo pagamento e quanto resta. Controlla e tocca il pulsante che indica l'importo, per esempio quello per 150,00 € e 2 fatture. Se alcune fatture danno insieme esattamente l'importo ricevuto, sono già scelte. Quando DesKilo è sicuro di alcuni movimenti, un pulsante li indica con il loro totale, per esempio **Confermi i 3 abbinamenti sicuri · 1.234,00 €**. Sicuro vuol dire: il testo della banca indica una sola fattura aperta, con il suo numero o il suo riferimento, e l'importo è esattamente quanto deve ancora. L'elenco si apre prima che si scriva qualcosa; tolga la spunta a ciò che non vuole e confermi. Un abbinamento che non riesce è indicato con il suo motivo, gli altri restano fatti e **Riprova** invia solo ciò che resta.
3. Denaro in entrata da un cliente ancora senza fattura: tocchi il movimento, poi **Non è una fattura** e **Ancora nessuna fattura: pagamento di un cliente**, scelga il **Cliente** e tocchi **Registra il pagamento**. Il movimento si legge allora come pagamento di quel cliente, da assegnare in Fatture.
4. Un pagamento di un cliente in attesa di assegnazione: toccalo, poi **Apri Fatture** per assegnarlo in **Da fare** a una o più fatture, **Abbina a una fattura** per saldare qui una fattura, oppure **Ritira** se non è denaro di quel cliente.
5. Denaro in uscita: tocca il movimento. Scegli il pagamento già registrato come eseguito oppure, sotto **Fatture aperte che paga**, la fattura del fornitore. DesKilo mostra quanto la fattura deve, quanto paga questo movimento e quanto resta da pagare. Tocca il pulsante che indica l'importo, per esempio **Confermi 300,00 € per la fattura F-2041**. Una fattura è suggerita quando il denaro è andato all'IBAN del fornitore, o il movimento nomina il fornitore, e paga esattamente quanto resta.
6. Un movimento simile a uno di un altro estratto: toccalo e scegli **È un duplicato** o **Conservarlo**.
7. Denaro in entrata da un fornitore di pagamenti: tocchi il movimento, poi **Non è una fattura** e **È arrivato un versamento di un fornitore di pagamenti**. Scelga il versamento e tocchi **Segnalo come arrivato**. Un versamento dello stesso importo è suggerito quando solo lui è previsto entro i giorni della finestra di abbinamento.
8. Denaro in uscita senza fattura, come una commissione bancaria: tocchi il movimento, poi **Non è una fattura**. Sotto **Commissione bancaria o altro costo** la categoria **Spese bancarie** e **Senza IVA** sono già scelte. Tocchi il pulsante che indica l'importo, per esempio **Registrare 18,90 € come Spese bancarie**: il costo è nei libri con la data della banca. Per un altro costo scelga prima la **Categoria**; se vuole, aggiunga una **Nota**.
9. Interessi, o altro denaro in entrata che non paga una fattura: tocchi il movimento, poi **Non è una fattura**. Sotto **Interessi o altro ricavo** tocchi il pulsante che indica l'importo, per esempio **Registrare 4,20 € come Interessi o altro ricavo**. Un ricavo con IVA richiede una fattura: **Apri Fatture** La porta lì.
10. Un movimento come uno precedente: sotto compare *Come l’ultima volta*, con il giorno e ciò che era allora, e un pulsante che fa la stessa cosa, per esempio **Registrare 18,90 € come Spese bancarie**. Basta toccarlo una volta, e senza quel tocco non si registra nulla. Un costo è registrato così senza IVA. Una categoria non più in uso è solo nominata: ne scelga un'altra.
11. Un movimento che non sa ancora spiegare: lo tocchi, poi **Non è una fattura** e **Metti da parte**. In **Che cos'è** è già indicato **Da chiarire**. Scriva nella **Nota** che cosa deve scoprire e tocchi **Metti da parte**. Il movimento resta da fare e sta con la sua nota in cima all'elenco. Quando sa che cos'è, lo tocchi e decida come per ogni altro.
12. Un'imposta, un giroconto tra conti propri o un movimento privato: tocchi il movimento, poi **Non è una fattura** e **Metti da parte**. In **Che cos'è** scelga **Imposta**, **Giroconto tra conti propri**, **Privato** o **Altro**, aggiunga una **Nota** (necessaria per **Altro**) e tocchi **Metti da parte**. La nota scritta un passo prima è già lì.
13. Un incasso che un cliente ha già dichiarato e che avete accettato: toccate il movimento. In **Pagamenti dichiarati dal cliente** il pagamento dello stesso importo compare per primo, con il giorno in cui dice di aver pagato e quante fatture ha saldato; se è l'unico, è già scelto. Toccate **Confermi**.
14. Un'uscita che ha rimborsato una nota di credito: toccate il movimento, scegliete la nota di credito in **Rimborsi su note di credito** e toccate il pulsante che indica l'importo. Una nota di credito rimborsata in più parti compare una volta per ogni parte: ogni movimento rimborsa una parte, e DesKilo mostra quanto resta da rimborsare.
15. Un giroconto tra i vostri conti: toccate il movimento che ha lasciato un conto. **Un giroconto tra i Suoi conti?** propone i movimenti degli altri conti dello stesso importo entro i giorni della finestra di abbinamento, prima i bonifici della banca, il primo scelto. Toccate **Abbinarli**, oppure **Decidere diversamente** per passare alle altre scelte.
16. Denaro tornato: toccate il movimento in entrata. **Un pagamento tornato?** propone i pagamenti usciti dallo stesso conto dello stesso importo, il giorno più vicino per primo, e viene per primo quando l'etichetta della banca indica un addebito diretto respinto. Compilate **Perché è tornato** e toccate **Conferma il ritorno**, oppure **Decidere diversamente** per passare alle altre scelte.
17. Denaro in entrata che un fornitore Le restituisce: tocchi il movimento. **Un fornitore Le restituisce denaro?** elenca quanto i Suoi fornitori devono ancora per le loro note di credito, prima quelle di chi paga, ognuna con il suo importo: *Rimborso di Fibre Nord, nota di credito GS-7*. Tocchi quella rimborsata e il movimento è abbinato, oppure **Decidere diversamente** per passare alle altre scelte. In una finestra larga le stesse note di credito stanno accanto al movimento, sopra le fatture.
18. Denaro in uscita per una fattura che non si può ancora pagare: tocchi il movimento. DesKilo indica la fattura di quel fornitore dello stesso importo e dice perché attende, per esempio *FN-9, 49,90 €, è bloccata: differisce dalla merce accettata*. Tocchi **Aprire la fattura** per leggerla. La sblocchi, la approvi o la completi in [Acquisti](https://fdittgen-png.github.io/deskilo/#/money/purchases), poi confermi qui il pagamento. **Registrare la fattura del fornitore** serve per una fattura che non ha ancora registrato.
19. Denaro in uscita per una fattura corretta e pagata: la registri dal movimento con **Registrare la fattura del fornitore**, oppure apra il movimento da cui è stata registrata, poi tocchi **La fattura è corretta e pagata · 793,43 €**. La fattura è approvata e il movimento le è abbinato. Il pulsante c'è quando Lei può approvare quella fattura e la fattura ha la sua data, la valuta del movimento ed esattamente l'importo che ne resta. Altrimenti DesKilo dice perché, per esempio *La fattura è più alta di 10,00 €.* o *In attesa di: Marc, per approvare la fattura*. Se qualcuno modifica la fattura nel frattempo, nulla è approvato e Lei vede la fattura com'è ora.
20. Contante di una cassa che qualcuno ha portato in banca: tocchi il movimento. **Contanti di una cassa?** elenca le chiusure delle casse il cui contante non è ancora arrivato, ognuna con la cassa, il giorno e l'importo. Quella che corrisponde riporta **Suggerimento: importo e giorno corrispondono**; la tocchi, oppure ne tocchi un'altra. Se nessuna spicca, tocchi **Non è una fattura** e **Sono arrivati contanti da una cassa** per vederle tutte. Un movimento può portare il contante di più chiusure, e una chiusura può arrivare in più movimenti. Ciò che resta del movimento si può registrare solo con **Registra il resto come ricavo**. Tocchi di nuovo il movimento e **Annulla l'abbinamento con la cassa** per tornare indietro.

Una commissione bancaria, con la categoria già scelta:

<p><img src="images/user-money-bank-cost--f.it.b7eabd466.jpg" width="280"></p>

Un movimento come quello del mese scorso, con il pulsante che lo registra allo stesso modo:

<p><img src="images/user-money-bank-list--f.it.b7eabd466.jpg" width="280"></p>

Un movimento ancora da chiarire, in cima all'elenco:

<p><img src="images/user-money-bank-clarify--f.it.b7eabd466.jpg" width="280"></p>

Un accredito di carte con la commissione che la banca ha trattenuto:

<p><img src="images/user-money-bank-fee--f.it.b7eabd466.jpg" width="280"></p>

**Da sapere**

- Sopra ogni estratto una riga dice se è completo: *Iniziale 100,00 € + movimenti 40,00 € = finale 140,00 € · I conti tornano*. Sotto si legge **Segue l’ultimo estratto** oppure quanto manca, per esempio *Mancano 50,00 € tra due estratti*: importi allora l'estratto intermedio. *5 spiegati su 6* conta i movimenti che non attendono più nessuno. L'anteprima dice lo stesso prima di importare un file.
- Il **Rapporto di riconciliazione bancaria** comincia con quella riga ed elenca poi i movimenti sotto **Abbinati**, **Messi da parte**, **Da chiarire** e **Aperti**, ogni elenco con il suo totale. Un costo o un ricavo registrato sta sotto **Abbinati**. Ciò che il rapporto non può sapere sta una sola volta, alla fine.
- Mentre controlli un pagamento puoi cambiare un importo, togliere una fattura o toccare **Aggiungi un'altra fattura**. **Cambia fattura** torna all'elenco, **Cambia cliente** ricomincia con un altro cliente.
- Un pagamento che copre meno della fattura lascia aperto il resto, senza chiedere una nota. Quanto è pagato oltre le fatture resta come credito del cliente. Con una sola fattura puoi invece creare una nota di credito per l'eccedenza, o accettare comunque il pagamento con una motivazione.
- Se il salvataggio non riesce, il controllo resta aperto con tutto ciò che hai inserito: tocca **Riprova**; il pagamento è comunque registrato una sola volta. Dopo **Ancora nessuna risposta**, tocca **Controlla di nuovo**: DesKilo rilegge il movimento e dice se il pagamento è registrato.
- Un'entrata che ha pagato più fatture, o ha lasciato un credito, lo indica: *2 fatture · 150,00 € assegnati · 0,00 € a credito*. Tocca un movimento assegnato per vedere ogni fattura che ha pagato, anche tramite una nota di credito, con il suo importo e quanto resta da pagare; tocca una fattura per aprirla. **Annulla l'abbinamento** è lì un pulsante a parte e chiede un motivo.
- **Un pagamento di più clienti.** L'accredito di un terminale per carte, per esempio 245,00 €, contiene spesso il denaro di più clienti. Se le fatture di quel giorno o del giorno prima danno l'importo esatto in un solo modo, il movimento le propone con tutti i nomi: basta controllarle e confermare una volta. Senza proposta si sceglie la prima fattura e si aggiungono le altre con **Aggiungi un'altra fattura**, cercando per nome, numero o importo. Ciò che resta è libero sul movimento: l'elenco indica *2 fatture · 235,00 € assegnati · 10,00 € liberi* e lo conta ancora tra le cose da fare. Toccando il movimento si aggiunge la fattura successiva o si annulla la parte di un cliente. Un movimento registrato come pagamento di un cliente va ripreso prima di usarlo per un altro.
- **La commissione che la banca ha trattenuto da un accredito di carte.** I clienti hanno pagato 250,00 € con carta e la banca accredita 245,00 €. Scelga le fatture per 250,00 € e metta la spunta a **La banca ha trattenuto una commissione di 5,00 €**: l'importo è la differenza, non si scrive. Il pulsante indica allora entrambe le cose, per esempio **Pagare 3 fatture · registrare 5,00 € come Spese bancarie**. Le fatture sono pagate per intero e la commissione è un costo. Senza la spunta resta aperta una parte delle fatture. Se è passata solo la commissione, la pagina lo dice: riprovi con le fatture o tocchi **Annullare la commissione**.
- Una fra più fatture si annulla da sola: tocca il movimento, poi il simbolo di annullamento accanto alla fattura, e di' perché. Quella fattura deve di nuovo l'importo, le altre restano pagate e il denaro è libero per un'altra fattura dello stesso cliente: **Assegna i restanti**, con l'importo, glielo assegna. Un abbinamento che ha creato una nota di credito non si annulla così.
- Ogni decisione si annulla dal movimento, con un motivo che resta registrato: l'annullamento riapre la fattura o il pagamento in uscita. Annullare una fattura pagata da un movimento la lascia pagata, a meno che tu non attivi anche **Annulla anche il pagamento della fattura: la fattura torna aperta**.
- Anche ciò che ha registrato come costo, commissione o ricavo si annulla dal movimento: lo tocchi, poi il simbolo di annullamento accanto alla registrazione, e dica perché. Una scrittura contraria dello stesso giorno lo toglie dai libri, il motivo resta registrato e il movimento è di nuovo da fare. Una commissione di cui i pagamenti del movimento hanno bisogno si annulla solo dopo di loro. In un periodo chiuso dei libri non si registra e non si annulla nulla.
- **Ritira** annulla il pagamento di un cliente con una correzione sul suo conto e riapre il movimento. Un pagamento già assegnato a una fattura si annulla prima lì.
- **L'IVA di un costo, e quando è meglio una fattura.** Se il documento della banca riporta l'IVA e la Sua attività lavora con l'IVA, scelga l'aliquota in **IVA** prima di registrare: la parte detraibile conta come IVA a credito. Se un fornitore Le invia una fattura per quel denaro, usi **Registrare la fattura del fornitore** invece di registrare un costo, così la fattura stessa è nei libri.
- **Una seconda persona per un costo.** Dall'importo dell'impostazione **Una sola persona può approvare una fattura sotto** un'altra persona deve approvare un costo o una commissione, a meno che Lei non sia l'unica a poterlo fare; con 0 sono tutti i costi. DesKilo allora non registra nulla e lo dice. Tocchi **Registrare la fattura del fornitore**: una fattura può attendere la sua approvazione. Senza la commissione le fatture di un accredito di carte si possono comunque pagare in parte.
- Una fattura è pagata da un movimento alla data valuta della banca, con bonifico, e solo per un importo che la fattura deve ancora.
- Il numero di movimenti da assegnare non conta il pagamento di un cliente: è contato in Fatture, **Da fare**, finché non è assegnato.
- Un versamento segnato come arrivato non registra nulla nei libri: i pagamenti che contiene e il versamento stesso sono registrati dal resoconto del fornitore. Un versamento arriva con un solo movimento.
- Anche un movimento messo da parte non registra nulla: né spesa, né giroconto. Esce soltanto dai movimenti da assegnare. **Da chiarire** è l'eccezione: il movimento resta da fare. Una commissione bancaria si registra come costo e non si mette da parte. Quella messa da parte in precedenza come **Commissione bancaria** mantiene quel nome; per averla nei libri, la apra di nuovo con **Riapri** e registri il costo.
- **Riapri** riapre l'arrivo di un versamento o un movimento messo da parte, con un motivo che resta registrato.
- Due movimenti abbinati come giroconto tra i vostri conti non registrano nulla in contabilità: entrambi sono messi da parte come tale e si nominano a vicenda. Abbinarli richiede sia **Emettere fatture e riconciliare pagamenti** sia **Registrare i pagamenti ai soci**. Riaprirne uno li riapre entrambi.
- Un ritorno annulla ogni pagamento fatto dal movimento in uscita, con il vostro motivo, e una fattura che ha pagato torna da pagare; i due movimenti sono messi da parte come pagamento tornato e si nominano a vicenda. Riaprirne uno li riapre entrambi; i pagamenti restano annullati.
- Un movimento collegato a un pagamento dichiarato non registra nulla di nuovo: il pagamento ha già saldato le sue fatture. Due pagamenti dichiarati dello stesso importo sono mostrati entrambi e nessuno è scelto per voi. **Stacca** riapre il movimento, con un motivo che resta registrato; il pagamento conserva le sue fatture.
- Una fattura o un rimborso il cui numero si trova nel testo della banca è già scelto quando apri il movimento: controlla l'importo prima di confermare. Se corrisponde solo l'importo, è indicato come **Proposto** e scegli tu.
- Anche il movimento di un rimborso non registra nulla di nuovo: il rimborso è già registrato sulla nota di credito, e il rimborso stesso, o una sua parte, deve essere confermato per quell'importo. L'annullamento riapre il movimento con un motivo; il rimborso resta.
- Pagare una fattura o annullare quel pagamento richiede **Registrare i pagamenti ai soci**; abbinare denaro in entrata o registrare il pagamento di un cliente richiede **Emettere fatture e riconciliare pagamenti**. Anche registrare o annullare un costo richiede **Registrare i pagamenti ai soci**; un ricavo e la commissione trattenuta da un accredito richiedono **Emettere fatture e riconciliare pagamenti**. Solo un movimento nella valuta della Sua attività si può registrare come costo o ricavo.
- Il rimborso di un fornitore prende il minore dei due importi: quanto resta del movimento o quanto resta della nota di credito. Un movimento più grande resta aperto con il resto, per un'altra nota di credito dello stesso fornitore. Non viene registrato alcun costo né IVA: lo ha già fatto la nota di credito. Per tornare indietro, tocchi il movimento, poi **Annulla il rimborso** se una parte è ancora aperta, e dica perché: il fornitore deve di nuovo l'importo. In un periodo contabile chiuso non è possibile né l'una né l'altra cosa. Entrambe richiedono **Registrare i pagamenti ai soci**.

<!-- anchor: user.money.use.catalogue -->
### Catalogo di abbonamenti e carnet

**Destinatari:** Amministratore · Proprietario

Tutto ciò che un cliente acquista per usare l'azienda è su una sola pagina: gli abbonamenti, i carnet di un numero di usi e gli usi singoli, quelli del coworking come quelli dello studio. Ogni voce indica che cos'è un uso (una mezza giornata, una sessione, un giorno o un'ora), quanti usi contiene o quale quota del mese consente un abbonamento, quanto restano validi gli usi e il prezzo.

**Passaggi**

1. Attivi **Catalogo di abbonamenti e carnet** in **Impostazioni**, poi **Funzionalità**.
2. Apra **Impostazioni**, poi **Dati di base**, poi **Catalogo di abbonamenti e carnet**. **Abbonamenti**, **Carnet** e **Usi singoli** elencano ciò che è offerto; **Non più offerti** elenca il resto.
3. Tocchi un carnet o un abbonamento dello studio per modificarlo qui; **Aggiungi un prodotto** ne crea uno, il pulsante di archivio smette di offrirlo e **Offrire di nuovo** lo rimette in vendita. Le quote e le fasce tariffarie, i carnet, i pacchetti di giorni e i pass ospite aprono ancora la pagina in cui si modificano.
4. Nella scheda di un membro, **Ciò che possiede** mostra l'abbonamento in corso e gli usi che gli restano in ogni unità.
5. Con la cassa attiva, il pulsante di cassa di un carnet o di un pacchetto di giorni indica l'articolo di cassa che lo vende. Vendere quell'articolo alla cassa dà al cliente il carnet o le mezze giornate in più del mese; uno scontrino corretto le riprende.

**Da sapere**

- Con il catalogo attivo, un carnet contato in ore paga un appuntamento in base alla sua durata: un appuntamento di due ore ne usa due, e annullarlo le restituisce.
- Un abbonamento a quota è tariffato secondo la fascia in cui cade la sua quota: cambiare una fascia ne cambia qui il prezzo.
- Un pacchetto di giorni è valido fino alla fine del mese in cui è stato acquistato; un carnet per i suoi mesi, o senza scadenza.
- Con il catalogo attivo, una prenotazione di posto oltre la quota del mese usa i carnet del membro contati in mezze giornate, prima quelli che scadono prima; annullare o spostare la prenotazione restituisce le mezze giornate.
- La pagina serve a leggere e a trovare: una voce si modifica sempre nella pagina che la gestisce.
- In ogni elenco, i carnet e gli abbonamenti dello studio stanno insieme sotto l'[attività](#una-categoria-che-è-unattività) per cui valgono, dopo le voci del coworking. Lo stesso accade quando si vende un carnet, o con un carnet si acquista un posto in una lezione.

<!-- anchor: user.money.expense.categories -->
### Categorie di spesa

**Destinatari:** Amministratore · Proprietario

Le categorie sotto cui si registra una spesa, un giustificativo o una fattura fornitore sono l’elenco proprio dell’attività, con parole proprie. Un’attività inizia con sette: Caffè e cucina, Materiale, Attrezzatura, Affitto, Abbonamenti, Spese bancarie e Altro.

**Passaggi**

1. Apra **Impostazioni**, poi **Dati anagrafici**, poi **Categorie di spesa**.
2. Tocchi **Nuova categoria**, indichi il **Nome** e salvi. Tocchi una categoria per rinominarla, oppure usi **Sposta su** e **Sposta giù** per ordinarle come le propone il modulo di spesa.
3. Se l’attività addebita l’IVA, può inserire anche l’**Aliquota IVA abituale (%)** e la **Quota detraibile abituale (%)** delle fatture archiviate qui. Entrambe sono facoltative.
4. Tocchi **Ritirare** su una categoria non più usata: non viene più proposta per una spesa nuova. **Categorie ritirate** le elenca, con **Ripristinare**.

**Da sapere**

- Una spesa conserva la categoria sotto cui è stata registrata: rinominare o ritirare una categoria non cambia mai ciò che è già registrato.
- Una categoria predefinita si legge con le parole dell’app finché Lei non le dà un nome proprio; salvare un nome vuoto restituisce le parole dell’app.
- Due categorie attive non possono avere lo stesso nome. Una categoria non viene mai eliminata, solo ritirata.
- Il modulo di spesa, quello del giustificativo e quello di una fattura fornitore propongono solo le categorie di questo elenco.
- **L’aliquota IVA abituale** viene compilata su una fattura fornitore di questa categoria quando né l’ordine, né l’articolo, né l’ultima fattura di questo fornitore indicano un’aliquota. Se è vuota, vale l’aliquota ordinaria dell’attività. Per un fornitore all’estero non viene proposta.
- **La quota detraibile abituale** viene compilata quando l’ultima fattura di questo fornitore non ne indica una. Se è vuota, tutta l’IVA è detraibile.
- Sulla fattura può scegliere diversamente, e la Sua scelta resta. Una nuova aliquota o una nuova quota abituale non cambia alcuna fattura già salvata.

**Vedi anche:** [Compilare una fattura fornitore](#compilare-una-fattura-fornitore)

<!-- anchor: user.money.service.categories -->
### Categorie di servizi

**Destinatari:** Amministratore · Proprietario

Le categorie sotto cui sono presentati i servizi, nella pagina dei servizi e nella pagina pubblica, sono l’elenco proprio dell’attività, con parole proprie. Un’attività inizia con i testi che i suoi servizi portavano già.

**Passaggi**

1. Aprire **Impostazioni**, poi **Dati anagrafici**, poi **Categorie di servizi**.
2. Toccare **Nuova categoria**, indicare il **Nome** e salvare. Toccare una categoria per rinominarla, oppure usare **Sposta su** e **Sposta giù** per ordinarle.
3. Toccare **Ritirare** su una categoria non più usata: non viene più proposta a un altro servizio. **Categorie ritirate** le elenca, con **Ripristinare**.
4. Nella scheda di un servizio, scegliere la sua **Categoria** da questo elenco, oppure **Nessuna categoria**.

**Da sapere**

- Un servizio conserva la sua categoria: rinominarne una cambia il nome su tutti i servizi che la portano, e ritirarne una la lascia su di essi.
- Nella scheda di un servizio già registrato, **Unità di vendita** è l’unità in cui una riga lo vende. Se vuota, segue il gruppo del servizio; la scelta vuota la restituisce al gruppo.
- Due categorie attive non possono avere lo stesso nome. Una categoria non viene mai eliminata, solo ritirata.
- La scheda di un servizio propone solo le categorie di questo elenco.

<!-- anchor: user.money.service.categories.activity -->
#### Una categoria che è un’attività

Con **Lezioni e appuntamenti** attivo, una categoria può essere un’attività: qualcosa che si insegna o si cura, come lo yoga, il francese o il massaggio. Toccare la categoria, oppure **Nuova categoria**. Sotto il nome la sua scheda ha quattro parti. Ognuna può restare vuota, e ciò che è vuoto resta come nell’azienda.

- **Tipo di attività** è uno dei tipi offerti, per esempio **Scuola di lingue** o **Studio di fisioterapia**, e porta le parole di quel tipo. Con **Nessuno: una categoria come le altre**, la categoria resta un nome.
- **Parole proprie** dice come questa attività chiama le sue lezioni, chi le dà e chi viene, nella lingua in cui è l’app mentre si scrive. Un campo vuoto conserva la parola che vi si legge.
- **Sale e insegnanti** dice dove si svolge l’attività e chi la dà. Senza alcuna scelta sono **Tutte le sale** e **Tutte le persone che danno i suoi servizi**.
- **Regole di prenotazione** dice quando la prenotazione apre e chiude, il termine per annullare, quanto costa un annullamento tardivo o un’assenza, il minimo di partecipanti, i posti che una persona può prenotare e la lista d’attesa. La regola dell’azienda si legge sotto ogni campo; compilare solo ciò che qui è diverso.

Ogni servizio della categoria parla allora con le parole della sua attività: sulla scheda di una lezione, nella pagina di prenotazione, nell’elenco presenze e negli avvisi. In un’azienda che dà yoga e ripetizioni, le ripetizioni hanno un tutor e degli allievi, lo yoga un insegnante e dei partecipanti. Una lezione o un appuntamento si svolge solo nelle sale della sua attività e con le sue persone: un’altra scelta non viene salvata, e il motivo si legge accanto alla sala o alla persona. I carnet stanno insieme sotto l’attività per cui valgono.

**Vedi anche:** [Carnet e abbonamenti](#carnet-e-abbonamenti) · [Sale delle sessioni](#sale-delle-sessioni) · [Quali corsi e sedute offre?](Guida-di-avvio#quali-corsi-e-sedute-offre)

<!-- anchor: user.money.accounting.export.profiles -->
### Profili di esportazione contabile

**Destinatari:** Amministratore · Proprietario

I numeri che servono al file di un commercialista sono conservati una volta per ogni emittente invece di essere digitati a ogni esportazione. Per DATEV sono i numeri di consulente e di cliente, la lunghezza dei conti e i primi conti di debitori e creditori. Un’esportazione parte dal suo profilo, e il registro delle esportazioni nomina il profilo usato.

**Passaggi**

1. Aprire **Impostazioni**, poi **Dati anagrafici**, poi **Profili di esportazione contabile**.
2. Toccare **Nuovo profilo**, scegliere l’**Emittente** (una sede, o l’intera attività), compilare i numeri e salvare. Toccare un profilo per cambiare i suoi numeri.
3. Toccare **Ritirare** su un profilo non più usato: nessuna esportazione parte da esso. **Profili ritirati** li elenca, con **Ripristinare**.
4. Nell’esportazione DATEV, scegliere il **Profilo** e i numeri sono compilati. Attivare **Conservare questi numeri** per tenere quanto digitato per la prossima esportazione.

**Da sapere**

- Ogni emittente ha un profilo DATEV attivo.
- Un’esportazione partita da un profilo lo mostra nel registro delle esportazioni, qualunque cosa accada poi al profilo.
- Il numero di consulente ha da 1 a 7 cifre e quello di cliente da 1 a 5; la lunghezza dei conti va da 4 a 8.

<!-- anchor: user.money.vat.filing.profiles -->
### Profili di dichiarazione IVA

**Destinatari:** Amministratore · Proprietario

Chi presenta le dichiarazioni IVA viene conservato per Paese, con il giorno da cui si applica ciascun insieme di dati: l’ufficio delle entrate, il numero fiscale tedesco (Steuernummer), la periodicità, il dichiarante italiano e gli indicatori spagnoli. Ogni dichiarazione conserva i dati con cui è stata preparata: il file di una dichiarazione presentata non cambia quando l’impresa o i suoi dati cambiano in seguito.

**Passaggi**

1. Aprire **Impostazioni**, poi **Dati anagrafici**, poi **Profili di dichiarazione IVA**.
2. Toccare **Aggiunga dati di dichiarazione**, scegliere il **Paese** e il giorno da cui si applicano i dati, compilare ciò che il Paese richiede e salvare.
3. Per cambiare i dati, toccare una riga: una nuova riga parte dai suoi dati con un giorno proprio. La riga precedente resta per le dichiarazioni preparate con essa.
4. Toccare **Ritirare** su una riga che non si applica più. **Profili ritirati** le elenca, con **Ripristinare**.

**Da sapere**

- Una dichiarazione registra, quando viene preparata, l’impresa così com’è e la riga in vigore l’ultimo giorno del periodo. Preparata di nuovo, li riprende; presentata, li conserva.
- La prima volta che un file IVA chiede i dati del Paese (il dichiarante italiano, gli indicatori spagnoli, la Steuernummer), le risposte vengono conservate qui dal primo giorno del periodo: il file successivo non chiede più nulla.
- Una dichiarazione presentata prima di questa funzione non ha dati registrati: il suo file li chiede di nuovo e lo indica.

<!-- anchor: user.money.payment.term.profiles -->
### Profili di pagamento

**Destinatari:** Amministratore · Proprietario

Un profilo di pagamento dice quando scade una fattura o una fattura del fornitore: i giorni dopo la data, poi fino alla fine di quel mese oppure no. Porta anche uno sconto per pagamento anticipato (una percentuale e i suoi giorni), la penale di mora come tasso annuo e l’indennità di recupero. Un profilo è quello predefinito dell’azienda; un membro o un fornitore può averne uno proprio.

**Passaggi**

1. Aprire **Impostazioni**, poi **Dati anagrafici**, poi **Profili di pagamento**.
2. Toccare **Nuovo profilo**, indicare **Nome** e **Giorni alla scadenza**, attivare **Poi fino alla fine di quel mese** dove vale, e compilare **Sconto per pagamento anticipato (%)** con **Sconto entro (giorni)**, **Penale di mora (% annuo)** e **Indennità di recupero** dove l’azienda li indica. Attivare **Predefinito dell'azienda** per il profilo che segue un membro o un fornitore senza un profilo proprio.
3. Su un profilo, toccare la stella per renderlo predefinito, o **Ritirare** per non offrirlo più; un profilo ritirato torna con **Ripristinare**.
4. Per un membro, aprire la sua pagina: la scheda **Condizioni di pagamento** nomina il profilo secondo cui scadono le sue fatture. Un amministratore che può cambiare le condizioni di pagamento sceglie un altro **Profilo di pagamento** e tocca **Richiedere questo profilo**; la modifica passa in convalida come una modifica del testo delle condizioni.
5. Per un fornitore, aprire i suoi **Contatti** e scegliere il suo **Profilo di pagamento** tra le condizioni concordate con lui.
6. Su un preventivo o una fattura libera, **Condizioni di pagamento** mostra **Condizioni del cliente**; scelga un altro profilo quando solo questo documento scade diversamente. La fattura propone allora la sua scadenza secondo quel profilo.

**Da sapere**

- Una fattura scade secondo il profilo del suo membro, altrimenti secondo il profilo predefinito, altrimenti secondo i giorni delle impostazioni dei solleciti. La data si fissa all’emissione: cambiare un profilo in seguito non sposta nessuna fattura emessa.
- Anche la stampa segue il profilo: una fattura, una bozza o proforma, l'estratto, l'accordo e la lettera di pagamento di un membro stampano le clausole di pagamento del profilo in vigore (quello del membro, altrimenti il predefinito), e il rapporto dell'attività quelle del predefinito. La norma della penale di mora e dell'indennità di recupero è citata per il paese dell'attività. Una clausola che l'attività ha scritto nelle sue menzioni di fattura prevale sempre.
- Una fattura del fornitore propone la sua scadenza secondo il profilo del fornitore, altrimenti secondo i giorni del fornitore.
- Il profilo predefinito non si ritira mai: renda prima predefinito un altro. Un profilo non si elimina mai.
- I testi che l’azienda stampava già come condizioni di pagamento restano in un profilo integrato, **Le condizioni dell'azienda**, che è il predefinito dove le impostazioni dei solleciti indicano i loro giorni.
- Un preventivo conserva il profilo con cui è stato inviato; una modifica parte da esso, e la fattura del preventivo accettato è emessa con esso. La fattura emessa stampa le condizioni di quel profilo, non quelle del cliente, e così il preventivo stesso.

<!-- anchor: user.money.supplier.contacts -->
### Contatti e condizioni dei fornitori

**Destinatari:** Amministratore · Proprietario

Un fornitore ha contatti, ciascuno con un ruolo, e uno di essi è il suo contatto di acquisto preferito. Porta anche quanto concordato una volta: la valuta dei suoi ordini, i giorni di scadenza delle sue fatture e i giorni di consegna dei suoi ordini.

[Simulazione in inglese](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=it-order) · Willow Yoga ordina dodici tappetini. Confronta l’acquisto del centro con la vendita del fornitore, che non ha bisogno dei dati degli allievi.

**Passaggi**

1. Aprire **Acquisti**, poi **Fornitori**, e toccare **Contatti** su un fornitore. Per un fornitore che non ha ancora, tocchi **Aggiungi fornitore**. Se il fornitore è forse già qui, il modulo lo dice: [Chi è già qui](#chi-è-già-qui).
2. Toccare **Nuovo contatto**, indicare **Nome**, **Ruolo**, **E-mail** e **Telefono**, e attivare **Contatto di acquisto preferito** per la persona a cui è indirizzato un nuovo ordine. Un altro contatto che era preferito smette di esserlo.
3. In **Condizioni concordate con questo fornitore** inserire **Valuta dei suoi ordini**, **Giorni di scadenza di una fattura dopo la sua data** e **Giorni di consegna attesi per un ordine dopo il suo invio**, e salvare.
4. Aprire **Impostazioni**, poi **Dati anagrafici**, poi **Ruoli dei contatti** per aggiungere, rinominare, ordinare o ritirare i ruoli.

**Da sapere**

- Il contatto di acquisto preferito ha un indirizzo e-mail. Un nuovo ordine al fornitore parte con quell’indirizzo come destinatario e con il tempo di consegna come giorno atteso; ciò che si scrive sopra resta.
- Un contatto ritirato non è più preferito e si può ripristinare. Un contatto non viene mai eliminato.
- Se qualcun altro ha cambiato un valore del fornitore, delle sue condizioni o di un contatto mentre il modulo era aperto, nulla viene sovrascritto: il modulo resta aperto con ciò che ha scritto e mostra il valore salvato ora, chi l’ha cambiato e quando. Tocchi **Prendi** o **Tieni il mio**, poi salvi. Le modifiche di valori diversi restano tutte.
- Il vecchio testo di contatto di un fornitore può diventare il suo primo contatto con **Fare un contatto dal vecchio testo di contatto**.
- I ruoli sono Ordini, Fatture e pagamenti, Consegna, Contabilità e Altro finché non si tiene un elenco proprio.
- Una nuova fattura del fornitore propone la sua scadenza: la data della fattura (o oggi) più i giorni di scadenza. L’ordine e la sua e-mail nominano il contatto di acquisto preferito.
- L'associazione di un articolo del fornitore a un articolo (**Magazzino → Articoli → Modifica gli articoli del fornitore**) porta anche ciò che serve a un acquisto, tutto facoltativo: una **Descrizione di acquisto**, il **Prezzo senza IVA** di un'unità di acquisto, la **Quantità minima d'ordine** (un multiplo del **Multiplo d'ordine**) e i **Tempi di consegna in giorni**. Quando sceglie quell'articolo in un ordine al fornitore, una riga vuota parte da questi valori: la descrizione, l'unità, la quantità portata al minimo e al multiplo, il prezzo e, dai tempi di consegna, il giorno atteso (il più lungo delle righe, altrimenti quello del fornitore). Ciò che ha digitato resta, e l'ordine conserva ciò con cui è partito: una modifica successiva dell'articolo non lo riscrive mai. Un prezzo in una valuta diversa da quella dell'ordine è mostrato sotto il campo e non viene applicato.

<!-- anchor: user.money.suppliers.balance -->
### Saldi dei fornitori

**Destinatari:** Amministratore · Proprietario

**Fornitori** è nel menu non appena è attivo **Acquisti** o **Scorte dalle spese**. Apra **Acquisti** e poi **Fornitori**. Il saldo da pagare a ciascun fornitore è distinto dalla spesa annuale dei documenti di acquisto; le valute sono mostrate separatamente. Un importo in sospeso fa parte del saldo, ma non è attualmente pagabile.

Scelga **Vedi debiti verso il fornitore** per consultare le sue fatture e gli importi residui. Usi **Carica altro** quando disponibile. Se il saldo o l'elenco non sono disponibili, riprovi invece di considerarli zero. Acquisti deve essere attivo e serve il permesso di vedere le finanze o gestire gli acquisti.

Un fornitore che è anche uno dei suoi membri o clienti fatturati (un insegnante che le vende tappetini, un'azienda a cui emette fattura e che ripara le sue lampade) può essere collegato a loro come la stessa persona: nella scheda del fornitore scelga **Collega a un membro o cliente** e poi il membro o il cliente; chi porta il nome del fornitore compare per primo. La scheda indica allora **Anche membro** o **Anche cliente fatturato**, e la scheda del membro o del cliente **Anche fornitore**. Il collegamento non sposta denaro: ciò che deve al fornitore e ciò che la persona le deve restano due importi separati. Collegare e scollegare richiedono i permessi su acquisti e clienti fatturati; se qualcuno ha cambiato il collegamento nel frattempo, ne è avvisato e lo vede com'è ora. Prima che un fornitore collegato sia archiviato, l'attività nomina gli altri ruoli che la persona mantiene; veda [Ruoli qui](#ruoli-qui).

Un fornitore o un insegnante con una propria azienda su DesKilo può essere collegato anche a quell’azienda, con il suo consenso. La scheda la mostra allora in **Azienda collegata**: veda [Lavorare con un’azienda collegata](#lavorare-con-unazienda-collegata).

Una volta confermato il collegamento di un insegnante con la sua attività, può anche permettere a quell'attività di leggere le lezioni che l'insegnante ha tenuto da Lei, per fatturarLe: sul collegamento dell'insegnante, attivi **Condividere le lezioni tenute e le loro ore con …**. Legge, mese per mese, ogni lezione completata e tenuta per essa, con giorno, orari e servizio, e le ore in tutto; nient'altro della Sua attività: né sala, né partecipanti, né prezzo. Lo disattivi per ritirare la condivisione. Nell'attività dell'insegnante, le lezioni compaiono nella Sua scheda di cliente fatturato, sotto **Lezioni tenute per questo cliente**, non appena quel cliente è collegato alla Sua attività.

Le lezioni tenute per un'attività sono quelle che l'insegnante ha dato con un rapporto di lavoro che ha quell'attività come fornitore, entro i giorni di quel rapporto. Servono due cose: sulla scheda dell'insegnante, in **Rapporti di lavoro**, un rapporto con quel fornitore, e sulla scheda del fornitore il suo collegamento con l'attività. Finché ne manca una, il collegamento dell'insegnante dice quale, con la strada per arrivarci, e l'attività legge che non c'è ancora un rapporto di lavoro. La condivisione comincia da oggi e mostra **Condivise dal …**; in **Primo giorno condiviso** inserisca un giorno precedente e scelga **Salva**. Una condivisione di prima di questa scelta conta dal giorno in cui il collegamento è stato confermato. Un collegamento terminato e rifatto non condivide nulla finché non lo riattiva.

<!-- anchor: user.money.customers.billing -->
### Clienti fatturati

**Destinatari:** Amministratore · Proprietario

Aprire **Vendite e incassi** e poi **Clienti fatturati**. Qui si tengono le persone e le aziende a cui si fattura, con o senza account. Non sono membri: non hanno un account, non vedono nulla dell'attività e non contano tra i membri.

Scegliere **Aggiungere un cliente** e indicare un'azienda o un nome, l'indirizzo postale, il paese (qualsiasi paese, scelto da un elenco nella sua lingua; se il paese ha un elenco di regioni, anche la regione si sceglie da lì), la partita IVA e un indirizzo e-mail per la fattura. Un nuovo cliente inizia con il paese della propria azienda, e solo il nome è obbligatorio: ciò che serve in più a una fattura viene chiesto quando la si crea. Con **Verifica della partita IVA (VIES)** attiva, **Cerca con la partita IVA** interroga il registro dell'UE e compila il nome e l'indirizzo che possiede; li si controlla e si possono cambiare prima di salvare. Un numero scritto a mano è controllato solo nella forma. **Fatturato come** (azienda o privato) determina le diciture legali e il trattamento fiscale; solo chi può emettere fatture può modificarlo. Scegliere un cliente per aprirne la scheda, poi **Modifica** per cambiarlo. Se qualcun altro lo ha cambiato dopo l'apertura, non viene salvato nulla e si deve riaprirlo. Se l'elenco non può essere letto, riprovare invece di darlo per vuoto. Modificare un cliente non riscrive mai una fattura già emessa: ognuna conserva il nome e l'indirizzo con cui è stata emessa. Se il cliente è forse già qui, il modulo lo dice: [Chi è già qui](#chi-è-già-qui).

Un cliente aggiunto per errore non viene mai cancellato: aprirlo e scegliere **Archivia**. Dopo una domanda è segnato come **Archiviato** e non viene più proposto per un nuovo preventivo, servizio o fattura; i documenti già fatti continuano a nominarlo, e **Ripristina** lo propone di nuovo. Un membro che ha scelto un'identità di fatturazione compare nello stesso elenco, segnato come **Membro**; la sua identità di fatturazione si modifica con il membro, non si archivia qui. Chi può solo leggere i clienti apre ognuno e ne legge tutti i campi. Prima, l'attività nomina gli altri ruoli che la persona mantiene; veda [Ruoli qui](#ruoli-qui). Se un cliente è presente due volte, può unire le due schede; veda [Due schede di una stessa persona](#due-schede-di-una-stessa-persona).

**Un cliente diventa membro.** Apra il cliente e scelga **Rendi membro** (servono il diritto di gestire i clienti e quello di gestire i membri): compare tra i membri, e numero, fatture, carnet e prenotazioni restano. Se qualcuno ha accesso alle sue fatture, la pagina chiede se questo accesso resta o termina; il passo non si può annullare lì.

Chi è uscito come membro ed è ancora cliente compare nello stesso elenco, con la riga «Era membro fino a» e il mese. È proposto ovunque Lei scelga un cliente e riceve le fatture sulla scheda che aveva; non può prenotare nulla. Come ci si arriva: [Terminare un'iscrizione](#terminare-uniscrizione).

**Gruppi di clienti.** Si possono ordinare i clienti in gruppi propri: aprire **Impostazioni**, poi **Dati anagrafici**, poi **Gruppi di clienti**, toccare **Nuovo gruppo** e indicare un **Codice** (al massimo 20 caratteri, mai due uguali) e un **Nome**. Appena esiste un gruppo, la scheda di un cliente propone **Gruppo di clienti**, e l’elenco ha un filtro per gruppo che mostra solo i suoi clienti. Un gruppo che non serve più si archivia: resta sui clienti che lo hanno e non viene dato a nessun altro, finché **Ripristina** non lo propone di nuovo. Creare e modificare i gruppi richiede il diritto di gestire i clienti fatturati.

**Altri indirizzi.** La scheda di un cliente elenca, sotto **Altri indirizzi**, i luoghi tenuti oltre all’indirizzo di fatturazione, come un magazzino o un secondo negozio. Scegliere **Nuovo indirizzo** e indicare il **Nome dell’indirizzo**, il **Destinatario**, l’indirizzo postale, il paese e, se serve, un telefono e una nota. Attivare **Predefinito per la consegna** su quello dove vanno di solito le merci: un cliente ha al massimo un indirizzo predefinito, e uno nuovo lo sostituisce. **Archivia** tiene l’indirizzo nella scheda, segnato come **Archiviato**; un predefinito archiviato lascia il cliente senza alcuno, e **Ripristina** lo riporta senza renderlo di nuovo predefinito. Questi indirizzi non cambiano mai una fattura: essa nomina l’indirizzo di fatturazione del cliente. Aggiungerli e modificarli richiede il diritto di gestire i clienti fatturati.

Un cliente può essere anche uno dei suoi fornitori. Se lei può gestire acquisti e clienti fatturati, la sua scheda chiede **Questo cliente è anche uno dei suoi fornitori?**: scelga **Collega a un fornitore** e poi il fornitore; un fornitore con il nome del cliente compare per primo. La scheda indica allora **Anche fornitore** e ciò che lei deve a quel fornitore, una riga per valuta; non viene mai tolto da ciò che il cliente le deve. Scelga la riga per aprire il fornitore e torni indietro per ritrovare il cliente. Solo chi può aprire i fornitori vede tutto questo.

Un cliente che usa anch’esso DesKilo può essere collegato alla sua azienda: veda [Lavorare con un’azienda collegata](#lavorare-con-unazienda-collegata).

<!-- anchor: user.money.customers.access -->
### Accesso con account per un cliente fatturato

**Destinatari:** Amministratore · Proprietario

Apra **Vendite e incassi** e poi **Clienti fatturati**, apra un cliente e scelga **Gestire** sotto **Accesso con account**. Qui permette a un cliente di leggere le proprie fatture dal proprio account, senza farne un membro. Serve il diritto di gestire i clienti fatturati.

Scelga **Creare un codice d'invito**. Il codice viene mostrato una sola volta, con il suo ultimo giorno: lo consegni subito al cliente, perché non può essere riletto. Il cliente lo inserisce in **Usare un codice di fatturazione**, sotto **Le mie finanze**, verifica chi lo invita e accetta. Fino ad allora l'invito resta in attesa. Un codice vale per un account; un cliente può essere letto da più account, ciascuno invitato a parte, e un account può leggere più clienti: chi acquista a titolo personale e per un'azienda mantiene due debitori distinti.

L'elenco mostra ogni invito come invitato, in lettura, scaduto o terminato. **Terminare l'accesso** ferma la lettura da quel momento; non viene cancellato nulla, le fatture e la loro cronologia restano come sono. Il cliente non è mai un membro: dall'accesso non derivano prenotazioni, elenco, community, ruolo né piano. Se l'elenco non può essere letto, riprovi invece di crederlo vuoto; se una risposta non arriva, scelga di nuovo **Creare un codice d'invito**: la stessa richiesta dà lo stesso invito, mai un secondo.

**Vedere anche:** [Clienti fatturati](#clienti-fatturati)

<!-- anchor: user.money.customers.link -->
### Lavorare con un’azienda collegata

**Destinatari:** Amministratore · Proprietario

Quando un Suo cliente, fornitore o insegnante è un’azienda che usa anch’essa DesKilo, può collegare le due. Un collegamento dice chi è chi e non dà a nessuna delle parti diritti nell’azienda dell’altra: ciò che un cliente legge delle Sue fatture viene sempre dall’**Accesso con account**.

**Passaggi**

1. Chieda all’altra azienda un codice di collegamento. Il suo amministratore apre **Spazio di lavoro**, poi **Codici di collegamento per i fornitori**, sceglie **Crea un codice** e lo copia con **Copia il codice**. Il codice è mostrato solo allora; vale una volta, per due settimane.
2. Per un cliente o fornitore che ha già, scelga **Gestire** in **Azienda collegata**, inserisca il codice e scelga **Chiedi all’azienda**. Per un insegnante faccia lo stesso nella sua scheda.
3. Se non lo ha ancora, inizi un nuovo cliente o fornitore, inserisca il codice in **È su DesKilo? Inserisca il suo codice** e scelga **Chiedere il collegamento**. La scheda nasce con il solo nome; gli altri dati arrivano con la conferma.
4. L’altra azienda è avvisata nella sua posta in arrivo. Il suo amministratore apre **Spazio di lavoro**, poi **Aziende collegate**, e sceglie **Conferma** o **Rifiuta**. Alla conferma gli viene chiesto se aggiungerLa ai propri fornitori o clienti: una scheda nuova, una che ha già o **Non aggiungerla**. Una sola risposta collega allora entrambe le direzioni.
5. Lei riceve la risposta. La scheda dice poi con quale azienda è collegata e da quando.

**Da sapere**

- **I suoi dati.** Se la scheda dice altro da ciò che l’azienda dichiara di sé, mostra **I suoi dati sono diversi**, con i due valori uno accanto all’altro. **Usa quelli dell’azienda** li salva nella Sua scheda; nulla cambia da solo. Una fattura già emessa conserva ciò che diceva. I dati bancari non arrivano mai da un collegamento: li prenda dalla fattura. Una scheda nuova creata alla conferma di un collegamento contiene subito i suoi dati se lo ha chiesto l’amministratore dell’altra azienda; altrimenti contiene solo il nome finché quell’amministratore non è d’accordo.
- **Scrivere.** **Scrivere** nella scheda invia un messaggio alla persona che ha accettato il collegamento. C’è anche nel menu di una fattura, di un ordine o di una fattura fornitore; il messaggio inizia allora con il numero del documento.
- **Affari con questo cliente.** La scheda di un cliente mostra **Deve** (quanto resta, prima dei pagamenti non ancora abbinati), **Ordini aperti** (bozze e confermati) e **Nuovo**, che inizia un preventivo, un ordine o una fattura per quel cliente.
- **Ordini di un’azienda collegata.** Nel collegamento di un cliente o di un fornitore, un interruttore riprende automaticamente ciò che quell’azienda invia sugli ordini. All’inizio è disattivato: veda [Riprendere automaticamente ciò che invia un’azienda collegata](#riprendere-automaticamente-ciò-che-invia-unazienda-collegata).
- **Fatture rifiutate.** Nel collegamento di un fornitore, un secondo interruttore avvisa quell’azienda quando Lei rifiuta una sua fattura, e le dice perché. All’inizio è disattivato: veda [Rifiutare una fattura e avvisare il fornitore](#rifiutare-una-fattura-e-avvisare-il-fornitore).
- **Che cosa noleggia.** Se un’azienda La tiene come cliente collegato, **Aziende collegate** mostra in **Che cosa noleggia dalle aziende collegate** ogni posto prenotato come noleggio o con un addebito di noleggio, l’orario e quanto addebitato, dal giorno in cui il collegamento è stato confermato. Per leggerlo serve il permesso di gestire gli acquisti.
- Chiedere richiede il permesso di gestire i clienti fatturati per un cliente, gli acquisti per un fornitore e i servizi per un insegnante.
- Un codice errato, usato, scaduto o revocato è rifiutato con le stesse parole. Chiedere di nuovo dopo una risposta persa chiede una volta sola; dopo un rifiuto usi un codice nuovo.
- Ciascuna parte termina il collegamento con **Termina il collegamento**. Cessano allora i suoi dati, i messaggi dalla scheda e l’elenco di ciò che si noleggia. Le Sue schede e i Suoi documenti restano.
- Se la Sua azienda può collegarsi anche ad altri server, il pulsante si chiama **Collega azienda** invece di **Gestire** e chiede prima dov’è l’altra azienda: scelga **Su questo server**. Per l’altra via veda [Collegarsi a un’azienda su un altro server](#collegarsi-a-unazienda-su-un-altro-server).

**Vedere anche:** [Clienti fatturati](#clienti-fatturati) · [Accesso con account per un cliente fatturato](#accesso-con-account-per-un-cliente-fatturato) · [Una fattura di un’azienda collegata](#una-fattura-di-unazienda-collegata) · [Ordini con aziende collegate](#ordini-con-aziende-collegate)

<!-- anchor: user.money.customers.other-server -->
### Collegarsi a un’azienda su un altro server

**Destinatari:** Amministratore · Proprietario

Un Suo fornitore o cliente usa anch’esso DesKilo, ma su un altro server. Lei collega le due aziende: ognuna conferma chi è l’altra e su quale server lavora.

> **Attenzione** È in prova. Gli ordini e le loro risposte passano tra i due server, veda [Che cosa passa tra due server](#che-cosa-passa-tra-due-server). Consegne, fatture e pagamenti non ancora: li gestisca come oggi.

**Passaggi**

1. Prima i gestori dei due server indicano ognuno il server dell’altro, vedere [Diagnostica](#diagnostica). Prima di questo l’app non propone alcun collegamento.
2. Attivi **Ordini con aziende collegate**, poi **Aziende su altri server**, in [Funzionalità](https://fdittgen-png.github.io/deskilo/#/features).
3. Apra il fornitore o il cliente e scelga **Collega azienda** in **Azienda collegata**.
4. In **Su un altro server** scelga **Crea un invito** o **Apri un invito**. Un’azienda lo crea, l’altra lo apre e acconsente; poi acconsente anche la prima.

**Da sapere**

- **Chi può farlo.** Creare e aprire un invito richiede il diritto **Registrare le fatture dei fornitori** per un fornitore e **Gestire i clienti fatturati** per un cliente. Solo un admin dell’azienda può acconsentire.
- **Che cosa vede l’altra azienda.** Il nome, il paese e il codice fiscale della Sua azienda, l’indirizzo del Suo server e se è un’azienda reale o di prova. Finché Lei non le invia un ordine, nient’altro della Sua azienda.
- Un’azienda reale si collega solo a un’azienda reale, una di prova solo a una di prova.
- Per un’azienda sul Suo stesso server scelga **Su questo server** e [lavori con un’azienda collegata](#lavorare-con-unazienda-collegata).

**Vedere anche:** [Invitare un’azienda su un altro server](#invitare-unazienda-su-un-altro-server) · [Aprire un invito](#aprire-un-invito-da-un-altro-server) · [Guarda e acconsenti](#guarda-e-acconsenti) · [Sospendere, rinnovare o terminare un collegamento](#sospendere-rinnovare-o-terminare-un-collegamento) · [Ordinare a un fornitore su un altro server](#ordinare-a-un-fornitore-su-un-altro-server) · [Rispondere a un ordine da un altro server](#rispondere-a-un-ordine-da-un-altro-server)

<!-- anchor: user.money.customers.other-server.invite -->
### Invitare un’azienda su un altro server

**Destinatari:** Amministratore · Proprietario

Lei crea un invito e lo manda all’altra azienda per una via di cui si fida.

**Passaggi**

1. Apra il fornitore o il cliente, scelga **Collega azienda**, poi **Crea un invito**, e confermi con **Crea un invito**.
2. La pagina mostra l’invito come testo e come codice. Usi **Copia** o **Condividi**, oppure lasci che l’altra azienda scansioni il codice dal Suo schermo.
3. Lo mandi solo alla persona interessata, per una via di cui si fida, per esempio al numero o all’indirizzo che ha già usato con lei.
4. Quando l’altra azienda ha acconsentito, il fornitore o il cliente mostra **In attesa del Suo consenso**, e l’app glielo ricorda: **Acconsentire al collegamento con un’azienda su un altro server**. Prosegua con [Guarda e acconsenti](#guarda-e-acconsenti).

**Da sapere**

- L’invito è mostrato solo questa volta. Vale una volta, per sette giorni se il gestore non ha fissato un altro termine. Se non lo ha più, scelga **Creane un altro**: quello vecchio allora non vale più.
- Chi ha l’invito può leggere il nome, il paese e il codice fiscale della Sua azienda e l’indirizzo del Suo server, e può rispondere al posto dell’azienda interessata. Per questo Lei confronta i dati prima di acconsentire.
- Se è arrivato alla persona sbagliata, scelga **Ritira l’invito**. Da quel momento non apre più nulla.

**Vedere anche:** [Collegarsi a un’azienda su un altro server](#collegarsi-a-unazienda-su-un-altro-server)

<!-- anchor: user.money.customers.other-server.open -->
### Aprire un invito da un altro server

**Destinatari:** Amministratore · Proprietario

Un’altra azienda Le ha mandato un invito. Lei guarda chi è e acconsente.

**Passaggi**

1. Apra il fornitore o il cliente di cui si tratta, scelga **Collega azienda**, poi **Apri un invito**. Se non ha ancora una scheda, apra **Spazio di lavoro**, poi **Aziende collegate**, e scelga lì **Apri un invito**.
2. Incolli il testo in **Invito**, oppure usi **Scansiona codice** se il Suo dispositivo ha una fotocamera adatta.
3. Scelga **Mostra azienda**. Vede i dati sotto **Ricevuto da** e il nome dell’altro server.
4. Se la pagina chiede quale fornitore o cliente è, ne scelga uno o ne crei uno nuovo; quello nuovo è già compilato con questi dati.
5. Confronti i dati come descritto in [Guarda e acconsenti](#guarda-e-acconsenti). Poi un admin sceglie **Acconsenti**, e la scheda mostra **In attesa dell’altra azienda**.

**Da sapere**

- **Mostra azienda** comunica al server da cui viene l’invito solo l’indirizzo e il numero tecnico del Suo server e se la Sua è un’azienda di prova. Il nome, il paese e il codice fiscale della Sua azienda partono solo quando un admin sceglie **Acconsenti**.
- Se l’altra azienda vuole essere il Suo fornitore, apra l’invito presso un fornitore; se vuole essere un Suo cliente, presso un cliente. La pagina lo dice quando non è quello giusto.
- Un invito già usato, ritirato, scaduto o incompleto non si può aprire. Ne chieda uno nuovo.

**Vedere anche:** [Collegarsi a un’azienda su un altro server](#collegarsi-a-unazienda-su-un-altro-server)

<!-- anchor: user.money.customers.other-server.agree -->
### Guarda e acconsenti

**Destinatari:** Amministratore · Proprietario

Prima di acconsentire Lei si accerta che l’azienda dietro l’invito sia quella che conosce.

**Passaggi**

1. Apra il fornitore o il cliente e scelga **Guarda e acconsenti**. Se ha aperto un invito, gli stessi dati stanno su quella pagina.
2. Legga ciò che sta sotto **Ricevuto da**: il nome, il paese, il **Codice fiscale**, il server e se è un’**Azienda reale**.
3. Chieda all’azienda se è tutto giusto, tramite un contatto che conosce già, per esempio al telefono. Non usi un numero o un indirizzo arrivati con l’invito.
4. Se è tutto giusto, un admin sceglie **Acconsenti**. La scheda mostra **Collegata** appena l’altro server ha risposto.

**Da sapere**

- **Ricevuto da** nomina il server che ha inviato i dati. Nessuno ha verificato se il nome e il codice fiscale sono veri: a questo serve la Sua telefonata.
- Se nel frattempo l’altra azienda dice di sé qualcosa di diverso, non si conclude nulla. La pagina mostra i dati nuovi e nomina ciò che è **Ora diverso**. Confronti di nuovo.
- Se qualcosa non va, non acconsenta. Scelga **Termina il collegamento** nella scheda e avvisi l’azienda che conosce.

**Vedere anche:** [Invitare un’azienda su un altro server](#invitare-unazienda-su-un-altro-server) · [Sospendere, rinnovare o terminare un collegamento](#sospendere-rinnovare-o-terminare-un-collegamento)

<!-- anchor: user.money.customers.other-server.state -->
### Sospendere, rinnovare o terminare un collegamento

**Destinatari:** Amministratore · Proprietario

Il fornitore o il cliente mostra a che punto è il collegamento con l’altro server, e Lei decide come prosegue.

| Che cosa dice | Che cosa significa |
|---|---|
| **In attesa del Suo consenso** | L’altra azienda ha acconsentito. Un admin della Sua azienda guarda e acconsente. |
| **In attesa dell’altra azienda** | Lei ha acconsentito; manca ancora la risposta dell’altra parte. |
| **Collegata** | Entrambe hanno acconsentito. |
| **Sospeso da Lei**, **Sospeso dall’altra azienda** | Il collegamento resta, ma non si scambia nulla finché la parte che lo ha sospeso non lo riprende. |
| **Terminato** | Il collegamento è finito. Uno nuovo richiede un nuovo invito. |

**Passaggi**

1. Per fermarsi un po’, scelga **Sospendi**. **Riprendi** lo rimette in funzione.
2. Per avere nuove chiavi, scelga **Rinnova le chiavi** e mandi il nuovo invito come il primo. L’altra azienda lo apre, ed entrambe acconsentono di nuovo. Fino ad allora valgono le chiavi di prima.
3. Per chiudere del tutto, scelga **Termina il collegamento** e confermi. L’altra azienda viene avvisata. Il Suo fornitore o cliente e tutti i documenti restano. Che cosa succede agli ordini in viaggio: [Che cosa passa tra due server](#che-cosa-passa-tra-due-server).

**Da sapere**

- **Quando servono nuove chiavi.** Un telefono o una casella di posta con l’invito è finito in mani sbagliate, oppure l’altra azienda è passata a un altro server. Se ha un sospetto, scelga prima **Sospendi**, poi **Rinnova le chiavi**, e **Riprendi** quando entrambe hanno acconsentito.
- **Un altro server.** La pagina dice allora **Questa azienda ha ora un altro server.** e mostra il vecchio indirizzo e il nuovo. Chieda all’azienda del nuovo indirizzo, tramite un contatto che conosce, prima di acconsentire.
- **Un messaggio non è arrivato.** Se l’altro server tace a lungo, il messaggio viene inviato di nuovo da solo: chieda all’azienda se il suo server funziona. Se l’altro server non ha accettato il messaggio, chieda all’azienda di guardarlo con il suo gestore; nuove chiavi spesso aiutano.
- **Sospendi** e **Termina il collegamento** funzionano anche dopo che **Aziende su altri server** è stata disattivata.
- Se l’altra azienda si è trasferita, la scheda indica dove si trova ora e che serve il suo nuovo invito. L’indirizzo è un testo da confrontare: chieda conferma tramite un contatto che conosce prima di aprire l’invito. Gli ordini aspettano finché entrambi non hanno accettato di nuovo.

**Vedere anche:** [Collegarsi a un’azienda su un altro server](#collegarsi-a-unazienda-su-un-altro-server) · [Che cosa passa tra due server](#che-cosa-passa-tra-due-server)

<!-- anchor: user.money.customers.other-server.order -->
### Ordinare a un fornitore su un altro server

**Destinatari:** Amministratore · Proprietario

Lei invia un ordine direttamente al server del Suo fornitore. Lì arriva come ordine, e nessuno lo scrive una seconda volta.

Il fornitore è [collegato](#collegarsi-a-unazienda-su-un-altro-server), ed entrambe le aziende hanno attivato **Aziende su altri server** in [Funzionalità](https://fdittgen-png.github.io/deskilo/#/features). Lei usa inoltre **Ordinare ai fornitori**, il fornitore **Ordini clienti**. Le serve il diritto **Registrare le fatture dei fornitori**.

**Passaggi**

1. Scriva l’ordine come sempre e apra la bozza in [Ordini di acquisto](https://fdittgen-png.github.io/deskilo/#/money/purchase-orders).
2. Scelga **Invia al server del fornitore**. L’ordine ora è **Inviato**, e il suo contenuto è fissato.
3. Legga sull’ordine come prosegue: prima **In attesa di consegna**, poi **Ricevuto**.
4. Attenda che dica **Confermato**. Ricevuto non significa accettato: l’ordine vale quando il fornitore lo conferma.

**Da sapere**

- **Che cosa riceve l’altro server.** Il numero dell’ordine e il giorno per cui lo desidera, ogni riga con testo, codice articolo, quantità, unità, prezzo netto e aliquota IVA, e il nome e l’indirizzo della Sua azienda. Nulla del Suo magazzino né delle Sue note.
- **Una sola strada alla volta.** Un ordine andato al server del fornitore non va anche per e-mail. Se un’e-mail dell’ordine potrebbe essere in viaggio, dica prima se è arrivata. Dopo un rifiuto o un ritiro sceglie di nuovo la strada.
- **Quando non può inviare.** Entrambe le parti devono avere accettato il collegamento, che non deve essere sospeso; la pagina lo dice. Un ordine ha da 1 a 100 righe, nella valuta in cui il fornitore accetta ordini.

**Vedere anche:** [A che punto è un ordine verso un altro server](#a-che-punto-è-un-ordine-verso-un-altro-server) · [Quando un ordine dice Da controllare](#quando-un-ordine-dice-da-controllare) · [Che cosa passa tra due server](#che-cosa-passa-tra-due-server)

<!-- anchor: user.money.customers.other-server.order-state -->
### A che punto è un ordine verso un altro server

**Destinatari:** Amministratore · Proprietario

Il Suo ordine dice a che punto è sul server del fornitore e da quando. Nell’elenco degli ordini di acquisto lo legge sotto **Server**.

| Dice | Che cosa significa |
|---|---|
| **In attesa di consegna** | L’ordine è in viaggio verso il server del fornitore. |
| **Ricevuto** | Il server del fornitore lo ha. Nessuno lo ha ancora accettato. |
| **Confermato** | Il fornitore accetta l’ordine così come Lei lo ha inviato. L’ordine vale. |
| **Rifiutato** | Il fornitore non lo accetta; il motivo è scritto accanto. L’ordine è di nuovo una bozza. |
| **Ritiro in corso** | Lei lo ritira, e il server del fornitore non ha ancora risposto. |
| **Ritirato** | Il fornitore non ha più l’ordine. È di nuovo una bozza. |
| **Da controllare** | Qualcuno deve guardarlo, veda [Quando un ordine dice Da controllare](#quando-un-ordine-dice-da-controllare). |

**Passaggi**

1. Per ritirare un ordine che nessuno ha confermato, scelga **Ritira l'ordine** e confermi. Il fornitore può confermarlo prima che questo arrivi: allora l’ordine vale e dice **Confermato**.
2. Se il fornitore ha rifiutato, legga il motivo, modifichi la bozza e scelga ancora **Invia al server del fornitore**. Può anche inviarlo in altro modo.
3. Se il fornitore ha confermato, guardi sotto **Che cosa è stato scelto**: per ogni riga che il server del fornitore non ha saputo riconoscere dice quale articolo ha scelto il fornitore, oppure che la riga è venduta come scritta.

**Da sapere**

- **Che cosa è stato scelto** manca quando ogni riga era chiara.
- Un ordine confermato non si può più ritirare. Se lo annulla, avvisi Lei il fornitore.
- **Nella demo,** con lo sguardo di **Proprietario**, gli ordini di acquisto alla torrefazione mostrano la maggior parte di questi stati.

**Vedere anche:** [Ordinare a un fornitore su un altro server](#ordinare-a-un-fornitore-su-un-altro-server) · [Rispondere a un ordine da un altro server](#rispondere-a-un-ordine-da-un-altro-server) · [Quando un ordine dice Da controllare](#quando-un-ordine-dice-da-controllare)

<!-- anchor: user.money.customers.other-server.order-answer -->
### Rispondere a un ordine da un altro server

**Destinatari:** Amministratore · Proprietario

Un cliente su un altro server ha ordinato da Lei. L’ordine è già una bozza tra i Suoi ordini clienti; Lei lo conferma o lo rifiuta.

Le serve il diritto **Emettere fatture e riconciliare pagamenti**, e **Ordini clienti** e **Aziende su altri server** attivati in [Funzionalità](https://fdittgen-png.github.io/deskilo/#/features).

**Passaggi**

1. Apra l’ordine da [Cosa la aspetta](https://fdittgen-png.github.io/deskilo/#/attention), dove c’è scritto **Rispondere all'ordine di …**, o da [Ordini clienti](https://fdittgen-png.github.io/deskilo/#/money/orders), dove c’è scritto **Attende la Sua risposta**. Dice chi lo ha inviato e quando.
2. Una riga che il Suo server non ha saputo riconoscere dice perché: nessun articolo ha il codice, ne corrispondono diversi, manca la variante, o l’unità non è conosciuta qui. Scelga **Scegli** accanto alla riga.
3. Cerchi l’articolo inteso e indichi la sua variante se ne ha, oppure scelga **Vendi come scritto**.
4. Quando nessuna riga è più aperta, scelga **Conferma l'ordine**. L’acquirente legge che vale e che cosa ha scelto Lei.
5. Se non accetta l’ordine, scelga **Rifiuta** e scriva **Perché rifiuta**. L’acquirente legge il motivo, e la bozza qui scompare.

**Da sapere**

- **Dove va la merce.** L'ordine indica **Consegnare a** con l'indirizzo dell'acquirente. La bozza non lo riprende da sola: lo inserisca lì se consegna.
- **Lei conferma ciò che è stato ordinato.** Testo, quantità e prezzo restano come li ha inviati l’acquirente, senza sconto e senza i supplementi che DesKilo altrimenti aggiunge da solo. Se deve valere altro, rifiuti e dica che cosa può offrire.
- **Vendi come scritto** non lega la riga a nessun Suo articolo; il Suo magazzino quindi non la conta.
- **Ritirato.** Se l’acquirente ritira l’ordine prima della Sua risposta, la bozza scompare da sola. Dopo la conferma nessuna delle due parti può modificare l’ordine finché dura il collegamento.
- **Nella demo,** con lo sguardo di **Proprietario**, un ordine di Atelier Lumi attende tra gli ordini clienti, con una riga da scegliere.

**Vedere anche:** [A che punto è un ordine verso un altro server](#a-che-punto-è-un-ordine-verso-un-altro-server) · [Quando un ordine dice Da controllare](#quando-un-ordine-dice-da-controllare) · [Che cosa passa tra due server](#che-cosa-passa-tra-due-server)

<!-- anchor: user.money.customers.other-server.order-check -->
### Quando un ordine dice Da controllare

**Destinatari:** Amministratore · Proprietario

È successo qualcosa che nessun server può decidere per Lei. L’ordine dice perché, e [Cosa la aspetta](https://fdittgen-png.github.io/deskilo/#/attention) lo elenca come **Controllare l'ordine con …**.

| Che cosa è successo | Che cosa fa Lei |
|---|---|
| I due server hanno ordini diversi con lo stesso nome. | Confronti le righe con l’altra azienda e concordate quale vale. |
| È arrivata una risposta che non corrisponde all’ordine. Nulla è stato cambiato. | Chieda all’altra azienda che cosa risulta da loro. |
| Il collegamento è terminato mentre l’ordine era in viaggio. | Chieda all’altra azienda se ha l’ordine prima di inviare di nuovo. |
| L’ordine era confermato e poi è stato annullato qui. | Avvisi l’altra azienda: non lo viene a sapere da sola. |
| L’altra azienda al momento non accetta ordini da altri server. | Chieda di attivarlo, oppure invii l’ordine in altro modo. |
| Il fornitore accetta ordini in un’altra valuta. | Cambi la valuta, oppure invii l’ordine in altro modo. |
| L’altro server accetta meno righe. | Divida l’ordine in più ordini. |
| Il server del fornitore non ha potuto farne una bozza. | Chieda al fornitore che cosa manca, poi lo invii di nuovo. |
| Una parte è un’azienda reale e l’altra di prova. | Si colleghi con la parte giusta dell’altra azienda. |
| L’altro server non ha potuto leggere il messaggio. | Chieda ai due gestori di confrontare le versioni e intanto chiarisca l’ordine direttamente. |

**Passaggi**

1. Apra l’ordine e legga la frase sotto **Da controllare**.
2. Risolva la questione come dice la tabella.
3. Scelga **L'ho controllato**. L’ordine esce allora da **Cosa la aspetta**; nient’altro cambia.

**Da sapere**

- **Il server del fornitore non lo ha accettato.** L’ordine è allora di nuovo una bozza: lo modifichi e lo invii ancora, oppure lo invii in altro modo.
- **Il collegamento è terminato.** Un ordine mai partito è di nuovo una bozza; uno già partito resta **Inviato**. Dal fornitore la bozza resta: si può confermare o scartare come sempre, ma l’acquirente non lo viene a sapere da solo.

**Vedere anche:** [A che punto è un ordine verso un altro server](#a-che-punto-è-un-ordine-verso-un-altro-server) · [Rispondere a un ordine da un altro server](#rispondere-a-un-ordine-da-un-altro-server) · [Collegarsi a un’azienda su un altro server](#collegarsi-a-unazienda-su-un-altro-server)

<!-- anchor: user.money.customers.other-server.exchange -->
### Che cosa passa tra due server

**Destinatari:** Amministratore · Proprietario

Due aziende collegate su server diversi si scambiano ordini, ma non ancora tutto ciò che ne segue. Il resto lo fa come finora.

| Che cosa | Tra due server |
|---|---|
| Un ordine di acquisto | Va al fornitore; l’acquirente può ritirarlo finché non è confermato. |
| La risposta del fornitore | Va all’acquirente: confermato, oppure rifiutato con il motivo. |
| La modifica o l’annullamento di un ordine confermato | Non passa. Vi accordiate direttamente; chi annulla avvisa l’altra parte. |
| Preventivi, consegne, fatture, note di credito e pagamenti | Non passano ancora. Li invii e li registri come oggi. |

**Da sapere**

- **In pausa.** Non passa nulla, in nessuna direzione. Un ordine o una risposta in viaggio attende e parte dopo **Riprendi**. Nel frattempo un nuovo ordine può andare per e-mail.
- **Terminato.** Gli ordini a cui nessuno aveva risposto dicono **Da controllare** da entrambe le parti. Gli ordini confermati restano come sono.
- **L’altro server tace.** Il messaggio viene inviato di nuovo da solo. Non serve inviare l’ordine una seconda volta.
- **Disattivato.** Senza **Aziende su altri server** non parte né arriva più alcun ordine. A un ordine in corso si può ancora rispondere, o ritirarlo, nella sua pagina.

**Vedere anche:** [Ordinare a un fornitore su un altro server](#ordinare-a-un-fornitore-su-un-altro-server) · [Rispondere a un ordine da un altro server](#rispondere-a-un-ordine-da-un-altro-server) · [Collegarsi a un’azienda su un altro server](#collegarsi-a-unazienda-su-un-altro-server)

<!-- anchor: user.money.invoices.linked -->
### Inviare una fattura direttamente a un’azienda collegata

**Destinatari:** Amministratore · Proprietario

Il suo cliente è un’azienda collegata e la sua fattura deve arrivarci senza passare da un PDF. Le serve il diritto di emettere fatture, e il collegamento deve essere confermato.

**Passaggi**

1. Prepari la fattura o la nota di credito come sempre, fino all’ultimo passaggio prima dell’emissione.
2. Guardi la riga spuntata **Va direttamente a** con il nome dell’azienda. La lasci spuntata per consegnare la fattura; tolga la spunta per inviarla da sé. Se il cliente è collegato a più aziende, l’app chiede invece **A quale azienda va?** e le nomina una per una: ne scelga una, oppure **A nessuna di queste**.
3. Emetta la fattura. Viene consegnata subito dopo, e l’app dice **Consegnata a** con il nome dell’azienda.
4. Apra la fattura più tardi per vedere a che punto è: **Consegnata a** con il nome e il giorno, oppure **Non consegnata** con **Invia di nuovo**.

**Da sapere**

- **Non consegnata.** La fattura è emessa e resta com’è; solo la strada verso l’altra azienda non ha funzionato, oppure la spunta è stata tolta. **Invia di nuovo** la consegna; per quante volte la invii, l’altra azienda la ha una volta sola.
- **Lì non si ricevono fatture.** Se l’altra azienda non tiene i suoi acquisti in DesKilo, l’app dice che non riceve fatture qui. Invii il PDF come prima.
- **Una fattura precedente.** Una fattura emessa prima della conferma del collegamento non parte da sola. La apra, scelga **Altro** e poi **Invia a** con il nome dell’azienda.
- **Più aziende collegate.** L’app non ne sceglie nessuna per Lei. Senza risposta la fattura viene emessa, non va da nessuna parte, e l’app dice **Non consegnata: scelga nella fattura a quale azienda va**. Apra la fattura e scelga **Invia a** con il nome dell’azienda; c’è un pulsante per ciascuna. Può farlo anche dopo **A nessuna di queste**. Quando un’azienda ha la fattura, questa non va a nessun’altra.
- **La nota di credito segue la sua fattura.** Va all’azienda che ha la fattura, e l’app non lo chiede di nuovo.
- **Quando il collegamento è terminato.** L’azienda conserva la fattura che ha. Una nota di credito su quella fattura dice **Non va a …: il collegamento è terminato**, con il nome dell’azienda, e non va a nessun’altra. La invii in PDF.
- **Più fatture insieme.** Ogni cliente ha la sua riga, e le fatture vengono consegnate una dopo l’altra. Quelle non consegnate vengono nominate.
- Sotto **Consegnata a** poche parole dicono che ne è stato della fattura: veda [Che ne è stato di una fattura inviata](#che-ne-è-stato-di-una-fattura-inviata). Se è approvata o pagata, glielo dice l’altra azienda stessa.
- La riga manca finché il collegamento attende la sua risposta. Una fattura annullata non si può inviare.

**Vedere anche:** [Lavorare con un’azienda collegata](#lavorare-con-unazienda-collegata) · [Una fattura cliente senza mese](#una-fattura-cliente-senza-mese) · [Una fattura di un’azienda collegata](#una-fattura-di-unazienda-collegata)

<!-- anchor: user.money.invoices.became -->
### Che ne è stato di una fattura inviata

**Destinatari:** Amministratore · Proprietario

Ha inviato una fattura a un’azienda collegata e vuole sapere se è arrivata e se l’azienda la accetta.

**Passaggi**

1. Apra la fattura. Sotto **Consegnata a**, con il nome e il giorno, sta una di queste tre indicazioni:
   - **Consegnata**: l’azienda ha la fattura. Non si dice altro.
   - **Non ancora aperta da nessuno**: la fattura è lì e finora nessuno l’ha aperta.
   - **Rifiutata**, con il giorno: l’azienda non accetta la fattura. Il motivo che indica sta sotto.
2. Se la fattura è stata rifiutata e l’azienda ha ragione, la corregga: scelga **Altro** → **Correzioni** → **Emetta una nota di credito** e accrediti l’intera fattura (veda [Note di credito](#note-di-credito)). La nota di credito va alla stessa azienda.
3. Scriva una nuova fattura con i dati giusti. Viene consegnata come ogni altra.

**Da sapere**

- **Nessuna delle tre indicazioni dice che la fattura è pagata.** I pagamenti li vede solo nella Sua azienda.
- **Consegnata** non dice altro che questo. Lo legge anche quando l’azienda non Le dice di più, perfino se ha aperto o rifiutato la fattura. Lo decide l’altra azienda nel suo collegamento con Lei.
- **Un rifiuto non cambia nulla da solo.** La fattura resta emessa e aperta finché Lei non la corregge.
- **Quando il collegamento è terminato,** continua a leggere un rifiuto che è stato detto prima. Una nota di credito dice allora **Non va a …: il collegamento è terminato**, con il nome dell’azienda. La invii in altro modo: la apra, salvi il PDF e lo trasmetta Lei.

**Vedi anche:** [Inviare una fattura direttamente a un’azienda collegata](#inviare-una-fattura-direttamente-a-unazienda-collegata) · [Note di credito](#note-di-credito) · [Rifiutare una fattura e avvisare il fornitore](#rifiutare-una-fattura-e-avvisare-il-fornitore)

<!-- anchor: user.money.invoices.standalone -->
### Una fattura cliente senza mese

**Destinatari:** Amministratore · Proprietario

Oggi ha reso un servizio a un cliente indicato (una consulenza, una lezione, un risultato concordato) e vuole fatturarlo subito, senza prenotazione, abbonamento o mese alle spalle. Servono il diritto di emettere fatture e la funzione **Fatture singole**.

[Simulazione in inglese](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=it-invoice) · Sam fattura una lezione a Willow Yoga. Confronta la fattura di vendita di Sam con la fattura di acquisto registrata dal centro.

**Passaggi**

1. Apra **Fatture**, tocchi **Nuova** e scelga **Fattura per beni o servizi**. L’altra scelta, **Fattura del mese di un membro**, vale per un mese di prenotazioni e servizi; se la sua azienda può usarne una sola, si apre subito.
2. Scelga il **cliente**. L'elenco mostra prima i clienti da fatturare, poi i membri; da otto nomi in su può cercare per nome o città. **Nuovo cliente**, l'ultima riga, ne aggiunge uno e torna con quello già scelto. Nome, indirizzo e partita IVA compaiono poi sotto il campo e di nuovo sulla fattura verificata; **Modifica** apre la scheda da cui provengono. Indichi poi la data della prestazione e la scadenza.
3. Aggiunga le righe: una descrizione, una quantità, un'unità e un prezzo. Scegliere un articolo dal catalogo è facoltativo; una prestazione occasionale si scrive a parole. Un articolo porta il suo prezzo, **Il prezzo include l’imposta** e la sua aliquota. Sotto il prezzo è indicata l’origine: **Prezzo negoziato** con questo cliente o **Prezzo di listino**. Le righe formano la stessa tabella che in [un preventivo](#preventivi): il tasto Invio nel prezzo unitario dell'ultima riga inizia la successiva.
4. Scelga **Verificare la fattura**. L'anteprima mostra importi e imposta esattamente come saranno emessi, oppure ciò che manca ancora.
5. Scelga **Emettere la fattura** per confermare. La fattura viene numerata, conservata così come emessa e aperta.

**Da sapere**

- Un altro cliente o un’altra data della prestazione porta il prezzo che vale per loro. Un prezzo digitato resta, come il prezzo di una bozza salvata. Se un prezzo non è stato letto, è detto sotto il prezzo.
- L’aliquota IVA mostra sempre la sua cifra e l’origine: l’articolo, il servizio o l’aliquota abituale dell’azienda. Un’azienda che non applica l’IVA non vede alcuna aliquota, solo il motivo in vigore.
- **Lavori su un edificio o terreno all'estero.** Sono tassati dove si trova l'edificio. Una riga che viene da un progetto con questo tipo di prestazione, o da un servizio il cui **Luogo della prestazione** è **Connesso ai locali**, chiede il **Paese dell’edificio** sotto **Altro su questa riga**. Parte dal Suo paese; in patria non cambia nulla. Per un altro paese, attivi **Il cliente deve l’IVA in questo paese** quando sa che è così.
- **Finché non è confermato, la fattura non viene emessa.** La riga dice che cosa fare, e **Vai al campo** porta lì. Solo a un'impresa si può fatturare così: se il cliente lo è, imposti **Fatturato come** su **Professionista** nei suoi dati. Per un cliente privato, forse deve registrarsi ai fini IVA in quel paese. L'app non La registra da nessuna parte e non indica alcuna aliquota di un altro paese: in caso di dubbio, chieda a un commercialista.
- **Quando viene chiesto di nuovo.** Un altro cliente, un altro paese o un altro tipo di prestazione annulla la conferma. La domanda su un edificio all'estero viene posta anche per un cliente il cui **Trattamento IVA** è impostato su **IVA nazionale**.
- **Perché una riga è senza IVA** si legge accanto ad essa sulla fattura verificata. Un'impresa di Colonia che tinteggia un ufficio a Strasburgo per un'impresa francese legge: «Senza IVA: l’edificio si trova in questo paese: Francia, l’IVA è dovuta lì».
- **Un preventivo non chiede ancora il paese**, e nemmeno un ordine cliente. Quando ne fa la fattura, controlli sulla riga il paese dell'edificio prima di emetterla.
- Un'azienda francese che applica l'IVA vede **Bene o servizio?** su una riga scritta a parole. La sua fattura indica allora se addebita beni, servizi o entrambi; finché una riga resta senza risposta, non indica nulla. Un articolo o un servizio del catalogo e un noleggio lo dicono da soli.
- L’elenco **Unità** contiene le unità della sua azienda e, insieme, ora, giorno, settimana, mese, anno e forfait. Una nuova riga parte dal pezzo.
- Il prezzo concordato con un cliente vale anche su una fattura, anche se l’azienda non usa né preventivi né ordini. Se il prezzo non può essere letto, un prezzo digitato resta, e la riga dice **Impossibile leggere il prezzo configurato. Riprovare.**; nessun altro prezzo prende il suo posto.
- Lo stesso campo cliente si trova su un preventivo e su un ordine. Un **Cliente senza nome** non ha ancora un nome: lo scelga e si apre la sua scheda, dove può inserirlo.
- La fattura non ha un mese di fatturazione: una seconda fattura distinta dello stesso cliente nello stesso mese è una fattura a sé, e la fattura mensile, se c'è, resta intatta.
- Importi e imposta li calcola sempre il server, mai presi dalla schermata; il prezzo è nella valuta dell'attività.
- La bozza resta com'è quando si ridimensiona la finestra o una verifica viene rifiutata. Se la risposta a **Emettere la fattura** non arriva, la stessa conferma non emette mai una seconda fattura: la si cerchi di nuovo.
- Modificare poi il catalogo o il cliente non cambia mai una fattura emessa.
- Quando il cliente paga, apra la fattura e tocchi **Pagamento ricevuto**: vedere [Seguire una fattura](#seguire-una-fattura).
- Una riga venduta dalle scorte parte nell’unità di vendita dell’articolo: il selettore **Unità** offre le unità in cui l’articolo si converte (le sue unità di vendita, di acquisto e di giacenza e quelle che si convertono in esse), le stesse che la fattura accetterà. Una riga senza articolo, o un articolo senza gestione delle scorte, offre le unità dell’attività. Lo stesso selettore e la stessa regola servono vendite, preventivi, acquisti, ricezioni e incarichi Per un’unità in cui l’articolo non si converte ancora, un membro che può modificare l’articolo trova **Aggiungi una conversione…** in fondo all’elenco: scelga l’unità, indichi quante unità dell’articolo contiene (1 scatola = 12 pezzi) e la riga la prende. Le unità si creano nella pagina Dati anagrafici..
- Quando manca l'indirizzo, la risposta sull'IVA o un numero della Sua impresa, **Inserirlo ora** apre **Che cosa devono indicare le Sue fatture**. Viene chiesto solo quello; tocchi **Salva** e tornerà alla fattura.

**Vedere anche:** [Clienti fatturati](#clienti-fatturati) · [Pagare fatture senza mese](#pagare-fatture-senza-mese)

<!-- anchor: user.money.invoices.goods -->
### Beni su una fattura

**Destinatari:** Amministratore · Proprietario

Una riga segnata **Venduto dalle scorte** su una fattura senza mese (o su un preventivo accettato che Lei fattura) vende un articolo che tiene a scorta. Le scorte seguono la fattura.

**Da sapere**

- L'emissione fa uscire i beni. Quando sceglie **Emettere la fattura**, i beni escono dal luogo indicato in **Impostazioni del magazzino** → **Regole del magazzino** → **Luogo da cui escono i beni venduti in fattura**, nello stesso passo in cui la fattura riceve il suo numero. Un articolo gestito a lotti esce dal lotto che la riga indica, altrimenti prima da quello con la scadenza più vicina; un articolo gestito pezzo per pezzo esce con i pezzi che la riga indica.
- Una mancanza è segnalata prima dell'emissione. **Verificare la fattura** nomina la riga i cui beni non sono disponibili. La sua emissione è rifiutata, e nulla viene numerato, a meno che l'attività consenta **Le scorte possono scendere sotto zero**. Anche allora, un articolo gestito a lotti o pezzo per pezzo non scende mai sotto zero.
- Quando annulla la fattura, le viene chiesto dove sono i suoi beni. Ciò che è tornato rientra nel luogo da cui è uscito, con il suo lotto e i suoi pezzi, registrato come reso del cliente di quella fattura; ciò che il cliente tiene è elencato nella sua pagina. Per i beni già resi tramite le scorte non viene chiesto nulla. Veda [La merce di una fattura annullata](#la-merce-di-una-fattura-annullata).
- Una fattura mensile non porta articoli a scorta, e le sue scorte non sono toccate.
- La merce che va in un altro Paese, o a un cliente senza Paese, viene verificata prima dell’emissione. [Ordini clienti](#ordini-clienti) dice che cosa viene chiesto e chi può rispondere.

**Vedere anche:** [Una fattura cliente senza mese](#una-fattura-cliente-senza-mese) · [Scegliere una riga tra i propri servizi](#scegliere-una-riga-tra-i-propri-servizi)

<!-- anchor: user.money.invoices.goods-cancelled -->
### La merce di una fattura annullata

**Destinatari:** Amministratore · Proprietario

Annulla una fattura la cui merce è già uscita. Lei dice dove si trova, e nulla di ciò che il cliente tiene viene dimenticato.

**Passaggi**

1. Apra la fattura e scelga **Altro** → **Correzioni** → **Annulla questa fattura, emessa per errore**.
2. Risponda a **Dove si trova la merce?** per ogni riga: **È tornata** o **Ancora dal cliente**. Se la merce è uscita con la fattura, **È tornata** è già scelto. Se è uscita con una consegna, non c'è nulla di già scelto.
3. Tocchi **Segna come errata**. È possibile solo quando ogni riga ha una risposta. Ciò che è tornato rientra nel luogo da cui è uscito, con il suo lotto e i suoi pezzi.
4. Apra il cliente in [Fatturazione](https://fdittgen-png.github.io/deskilo/#/invoices). Ciò che tiene è elencato sotto **Consegnato, non fatturato**, con il giorno in cui è uscito e il numero della fattura annullata.
5. Se il cliente tiene la merce, tocchi **Fattura di nuovo**: si apre una bozza con questa merce, che emette come di consueto.
6. Se la merce torna più tardi, tocchi **Ricevuto indietro**. Scelga il luogo in **La merce torna a** e il **Giorno del rientro**, descriva lo **Stato della merce (facoltativo)** e tocchi **Registra**.

**Da sapere**

- Fatturare di nuovo la merce non la scarica una seconda volta dal magazzino. Lasci l'articolo, l'unità e la quantità di queste righe come sono, altrimenti la fattura non si può emettere. Finché non è emessa, la merce resta nell'elenco.
- Se un annullamento deve essere approvato, chi lo approva legge per quante righe la merce è tornata e per quante è ancora dal cliente.
- Ha risposto **È tornata** per errore? Corregga quel reso in **Magazzino → Movimenti**: la merce è allora di nuovo dal cliente ed è nell'elenco. **Mostra l’elenco** lo apre.
- **Fattura di nuovo** richiede il diritto di emettere fatture. **Ricevuto indietro** richiede il diritto di muovere il magazzino e la funzione *Resi e correzioni*.

**Una nota di credito.** Lei annulla una nota di credito la cui merce si trova nel Suo magazzino. La stessa domanda compare per ogni riga, con il luogo in cui si trova la merce:

- **Resta qui**: non si sposta nulla. Ciò che è uscito con una consegna può essere rispedito o inserito in una nuova nota di credito; il resto può solo essere inserito in una nuova nota di credito, e la finestra lo dice.
- **È uscita di nuovo**: la merce passa da quel luogo al cliente. Se non è più lì, non viene annullato nulla, e il messaggio indica la merce e il luogo.

Se l’ordine di questa merce è chiuso, la finestra lo nomina: **Resta qui** lo riapre. La sua cronologia mostra la chiusura e la riapertura.

**Vedere anche:** [Beni su una fattura](#beni-su-una-fattura) · [Resi, correzioni e conteggi](#resi-correzioni-e-conteggi) · [La pagina di un cliente e il suo estratto conto](#la-pagina-di-un-cliente-e-il-suo-estratto-conto)

<!-- anchor: user.money.invoices.credit-note -->
### Note di credito

**Destinatari:** Amministratore · Proprietario

Una nota di credito corregge una fattura senza mese emessa a ragione: il cliente rende due articoli su tre, o un servizio è risultato più piccolo. È un documento numerato a sé che cita la fattura e le righe e quantità che accredita, ai prezzi e all'IVA fatturati. Le servono il diritto di emettere fatture e la funzione **Note di credito sulle fatture**.

**Passaggi**

1. Apra la fattura e scelga **Altro** → **Correzioni** → **Emetta una nota di credito**.
2. Indichi, riga per riga, quanto accreditare. Ogni riga dice quanto resta da accreditare; **Accrediti tutto il residuo** le compila tutte.
3. Scelga il **Motivo**: **Danneggiato**, **Articolo sbagliato**, **Prezzo concordato in seguito** o **Altro motivo** per scriverlo con parole Sue.
4. Se la fattura contiene merce, scelga in **Dove va la merce?**: **Di nuovo alla sua ubicazione**, **Un’altra ubicazione** o **Il cliente la tiene**.
5. Tocchi **Controllare gli importi** e legga **Netto**, **IVA** e **Totale**. Sotto sta **Ancora da pagare dopo** o **Da rimborsare**. **Modificare i dati** riporta indietro, e quanto ha indicato resta.
6. Scelga **Emetta la nota di credito**. Prende il numero dalla serie delle note di credito e compare nell'elenco delle fatture.

**Da sapere**

- Una nota di credito o segnare come errata. **Segna come errata** dice che la fattura non avrebbe mai dovuto essere emessa, e segue una fattura sostitutiva. Una nota di credito lascia la fattura com'era e ne corregge una parte o il tutto. Appena una fattura ha una nota di credito, la correggono le sue note di credito: non può più essere anche segnata come errata, e **Annulla questa fattura, emessa per errore** non è più proposto.
- Mai più di quanto fatturato. Una riga può essere accreditata in più note di credito, ma mai oltre la quantità fatturata; la nota di credito che prende l'ultimo di una riga prende esattamente quanto resta del suo importo.
- Riduce la fattura una sola volta. Quanto la nota di credito detrae non è più chiesto: né sulla fattura, né in un sollecito, né abbinando un pagamento. Una fattura saldata da entrambi riporta per esempio **Saldata: 3.559,20 € pagati, 177,60 € accreditati**, e la sua nota di credito **Detratta dalla fattura**.
- Si rimborsa solo quanto il cliente ha pagato in più. **Pagare i rimborsi** in **Da fare** cita una nota di credito solo finché resta qualcosa da rimborsare, e il cliente riporta allora **Lei deve** con l'importo.
- Dove trovarla. Il filtro **Note di credito** sopra l'elenco delle fatture le mostra tutte, ciascuna con il suo nome e un importo sotto zero, o di 0,00 quando la merce resa e la sua cauzione si compensano; riducono la cifra **Fatturato** del loro mese. In **Cosa è successo** la fattura nomina le sue note di credito e la nota di credito la sua fattura: ne tocchi una per aprirla. Sotto stanno il motivo, se è stato registrato, e quanto è stato rimborsato e quando.
- La merce va dove sceglie Lei. Per la merce danneggiata è proposto **Il cliente la tiene**, altrimenti **Di nuovo alla sua ubicazione**. La merce che torna è registrata come reso del cliente della nota di credito, mai più di quanto è ancora presso il cliente: contano i beni già resi tramite il magazzino.
- Che cosa è stampato. Il cliente legge la fattura corretta, le righe accreditate con la loro IVA e il motivo.
- Note di credito disattivate. **Altro** mostra allora **Emettere una nota di credito (disattivato)**. La tocchi e scelga **Attivare e continuare**. Serve il diritto **Modificare le impostazioni dello spazio**; senza, legge chi può farlo.
- Uno stralcio prende l'importo ancora dovuto dopo le note di credito.
- La fattura elettronica cita la fattura. La fattura elettronica di una nota di credito (UBL, o il CII contenuto nel Factur-X) indica numero e data della fattura che accredita. Se quella fattura non può essere letta, la fattura elettronica non viene prodotta e Le viene detto.
- Se la risposta a **Emetta la nota di credito** non arriva, la cerchi prima. Finché non è nota, i dati restano come inviati, e inviarli di nuovo non accredita mai due volte.

**Vedi anche:** [Rimborsare una nota di credito](#rimborsare-una-nota-di-credito) · [Una fattura cliente senza mese](#una-fattura-cliente-senza-mese) · [Beni su una fattura](#beni-su-una-fattura)

<!-- anchor: user.money.invoices.pay-back -->
### Rimborsare una nota di credito

**Destinatari:** Amministratore · Proprietario

L'azienda deve del denaro a un cliente per una nota di credito. Lei registra quanto è rimborsato, in quale giorno e in quale modo, tutto insieme o in parti.

**Passaggi**

1. Apra la nota di credito e tocchi **Rimborsare**. La trova anche in **Da fare**, sotto **Pagare i rimborsi**.
2. Controlli l'**Importo**. È proposto tutto il dovuto; indichi meno per rimborsare una parte.
3. Scelga il **Giorno**: dal giorno della nota di credito a oggi.
4. Scelga la **Modalità di rimborso**: **Contanti**, **Bonifico**, **Carta** o **Altro**. Per non versare denaro, [tenga l'importo come credito](#tenere-limporto-come-credito).
5. Legga la riga in basso: dice quanto resta poi da rimborsare. Tocchi **Rimborsare**.

**Da sapere**

- Il resto rimane aperto. La nota di credito resta in **Pagare i rimborsi** finché tutto è rimborsato. La sua pagina elenca ogni parte con importo, giorno e modalità.
- DesKilo registra il rimborso, ma non invia il denaro. Faccia il bonifico presso la Sua banca.
- Può servire l'approvazione di una seconda persona, secondo la regola per **Rimborso** nelle [Regole di validazione](#regole-di-convalida-ambito-per-ambito). Il rimborso conta quando è approvato; fino ad allora non se ne può indicare un altro per questa nota di credito. Nel frattempo la nota di credito resta nell'elenco di quanto devono i clienti, con il rimborso in attesa; ne esce quando tutto è rimborsato.
- Il limite **Solo oltre questo importo** conta insieme tutte le parti di una nota di credito. Anche una parte piccola richiede quindi l'approvazione appena le parti raggiungono il limite.

**Vedi anche:** [Note di credito](#note-di-credito) · [Tenere l'importo come credito](#tenere-limporto-come-credito)

<!-- anchor: user.money.invoices.keep-credit -->
### Tenere l'importo come credito

**Destinatari:** Amministratore · Proprietario

Il cliente comprerà di nuovo e accetta di usare l'importo di una nota di credito per la prossima fattura.

**Passaggi**

1. Apra la nota di credito e tocchi **Rimborsare**.
2. Indichi l'**Importo**: tutto o una parte.
3. In **Modalità di rimborso** scelga **Tenere come credito per la prossima fattura**, poi tocchi **Tenere come credito**.
4. Quando la prossima fattura è emessa, la apra, scelga **Altro** → **Abbina un pagamento** e poi il credito.

**Da sapere**

- Non esce denaro. L'importo non conta né come versato né, quando paga la prossima fattura, come incassato.
- È Lei a scegliere la fattura. Il credito non è detratto da solo da una fattura.
- Per la seconda persona valgono le stesse regole di un rimborso.

**Vedi anche:** [Rimborsare una nota di credito](#rimborsare-una-nota-di-credito) · [Abbinare un pagamento ricevuto](#abbinare-un-pagamento-ricevuto)

<!-- anchor: user.money.quotes -->
### Preventivi

**Destinatari:** Amministratore · Proprietario

Aprire **Vendite e incassi** e poi **Preventivi**. Qui si fa un'offerta a un cliente fatturato prima di fatturargli.

Scegliere **Nuovo preventivo**, il cliente, le date e aggiungere le righe. **Salva bozza** la conserva; **Invia** congela quella revisione, prende il riferimento successivo della serie dei preventivi e calcola gli importi in base alle impostazioni fiscali proprie. Una bozza non mostra importi: esistono solo dopo l'invio. Un preventivo inviato non cambia mai: **Modifica** crea un'altra revisione e **Annulla il preventivo** lo ritira. Un'offerta oltre la sua data risulta scaduta. Un preventivo non fattura, non registra e non incassa nulla; la fatturazione di uno accettato viene dopo.

**Le righe formano una tabella.** Su un computer o un tablet ogni riga sta su una linea: **Descrizione**, **Quantità**, **Unità**, **Prezzo unitario**, **Aliquota IVA** e **Totale**; **Desiderato entro il** è una colonna solo finché le righe hanno giorni propri. Su un telefono ogni riga è una scheda. Una riga non ancora iniziata offre subito il suo articolo e il suo servizio. Il resto che una riga può avere (l'articolo, il servizio e la variante, dove va la merce, **Il prezzo include l’imposta**, per quante unità vale il prezzo, da dove viene il prezzo) si apre sotto con il pulsante **Altro su questa riga**; un segno sul pulsante dice che lì è indicato qualcosa, e una riga a cui manca uno di questi dati si apre da sola. Sotto un prezzo unitario che include l’imposta si legge **IVA inclusa**. Il tasto Tab percorre la riga nell'ordine di lettura, e il tasto Invio nel prezzo unitario dell'ultima riga, o nel suo numero, inizia la successiva. Un ordine e una fattura senza mese si scrivono allo stesso modo.

<p><img src="images/user-money-quotes.it.ba30ca6c4.jpg" width="560"></p>

**Una bozza può attendere incompleta.** **Salva bozza** conserva anche un preventivo alle cui righe manca ancora un testo, un articolo, una variante, una quantità, un prezzo o un'unità. Nulla viene inserito al Suo posto: un prezzo tralasciato resta vuoto, non è 0, e un articolo le cui varianti hanno prezzi propri non ha prezzo finché non si sceglie la variante. Al posto del totale il preventivo indica allora **Totale appena ogni riga ha un prezzo**. La pagina nomina la prima riga a cui manca qualcosa e dice che cosa fare; **Vai al campo** porta fin lì. **Invia** non invia nulla finché manca una parte, né nell'editor né nella pagina del preventivo, dove **Vai al campo** apre l'editor su quel campo.

Se il cliente vuole gli articoli entro un certo giorno, indicare **Desiderato entro il**. Quel giorno vale allora per ogni riga: ciascuna lo mostra, bloccato, finché non lo si cancella per dare alle righe i loro giorni. Non può precedere la data del preventivo. Un ordine fatto dal preventivo riprende quel giorno, a meno che sia già passato.

**Da dove viene il prezzo di una riga.** Una riga che vende un articolo o un servizio del catalogo prende il suo prezzo configurato, per il cliente e la data del documento, e indica sotto la riga da dove viene. Un prezzo concordato con quel cliente per l'articolo viene per primo (**Prezzo negoziato**). Altrimenti è il più basso tra la promozione del giorno (**Prezzo promozionale**), o il **Prezzo di listino** senza promozione, e il prezzo di listino meno la percentuale concordata con il cliente (**Sconto negoziato**). Il prezzo di listino, e la percentuale se c'è, stanno accanto. Toccare l'origine del prezzo per vedere il prezzo applicato, il prezzo di listino che sostituisce e il primo giorno dell'accordo con il cliente. Inserendo un altro prezzo la riga mostra **Prezzo inserito a mano**: resta, anche cambiando la quantità, finché non si sceglie **Usa il prezzo configurato**. Con **Negoziazioni di prezzo** o **Promozioni** disattivate, quella parte non conta. Se un prezzo configurato è cambiato da quando la bozza è stata salvata, l'invio del preventivo è rifiutato con entrambi i prezzi: aprire la bozza e salvarla per riprendere i nuovi, controllarli e poi inviarla.

Quando il cliente ha risposto, scegliere **Registrare la risposta** su un preventivo inviato: si registra la sua risposta come emittente (accettato o rifiutato, la data, come è arrivata); è l'annotazione dell'emittente, non la firma del cliente, e un'offerta oltre la sua data non può più essere accettata. Per un preventivo accettato scegliere **Fatturare questo preventivo**, fissare le date e **Controllare la fattura**: la fattura viene mostrata in anteprima dalla revisione accettata e confrontata con quanto accettato. Se differisce (sono cambiati la data, i dati del cliente o i fatti fiscali), si conferma di averla rivista; ciò che non può ancora essere emesso viene indicato. Poi **Emettere la fattura**: un preventivo dà una sola fattura, oltre a quella del suo acconto, qualunque cosa succeda poi a quella fattura. Per farsi pagare una parte prima di fatturare, veda [Un acconto su un preventivo](#un-acconto-su-un-preventivo).

Per quanto tempo un nuovo preventivo resta valido quando non indica una data di fine, e la validità massima che accetta, sono impostazioni proprie: **Un nuovo preventivo è valido per** (all’inizio 30 giorni) e **Un preventivo può essere valido al massimo** (all’inizio 365 giorni), nelle impostazioni dello spazio. Una validità maggiore viene rifiutata al salvataggio del preventivo.

**Numeri di riga.** Ogni riga di un preventivo o di un ordine cliente ha un numero di al massimo quattro cifre, e le righe seguono l'ordine dei loro numeri. Un nuovo documento numera le righe 0010, 0020, 0030; una riga aggiunta in fondo prende l'ultimo numero più 10. Le frecce accanto al numero di una riga la spostano su o giù: prende un numero tra le sue nuove vicine (la metà del primo in cima) e le altre righe tengono il loro. Solo quando lì non resta alcun numero libero, le righe seguenti avanzano di uno, fino al prossimo spazio, e una nota indica le righe cambiate. Può scrivere un numero da sé, come lo vuole (007 resta 007): solo cifre, da 1 a 9999, e nessuno che un'altra riga abbia già (007 e 0007 sono lo stesso numero). **Rinumera le righe** riporta ogni riga a 0010, 0020, …. Un ordine fatto da un preventivo tiene i numeri del preventivo, e il preventivo e la conferma d'ordine stampati li mostrano. Lo scarto di 10 è la sua impostazione **Le righe di preventivi e ordini sono numerate a passi di**, nelle impostazioni dello spazio.

Quando il Suo cliente ordina con i propri numeri, questi La portano all’articolo: veda [Codici dei clienti](#codici-dei-clienti).

Su un preventivo inviato, **Condividi il PDF** apre l’offerta come documento: un preventivo, con un riferimento proprio e la durata di validità, il cliente, le righe e quanto risultano, così come sono state fissate all’invio (il netto, l’IVA per aliquota e il totale). Non è mai una fattura e non reca alcun numero di fattura. Può visualizzarlo, salvarlo o condividerlo.

<!-- anchor: user.money.quotes.deposit -->
### Un acconto su un preventivo

**Destinatari:** Amministratore · Proprietario

Il suo cliente ha accettato un preventivo e paga una parte prima che Lei cominci. Quella parte ha una fattura propria, con la sua IVA, e la fattura finale la detrae.

**Passaggi**

1. Apra il preventivo accettato, o l'ordine confermato, con o senza un preventivo alle spalle, e scelga **Chiedere un acconto** sotto **Altro**. Nell'ordine lo propone anche il modulo **Registra un pagamento**, sotto la sua indicazione.
2. Scelga **Una percentuale** (è proposto il 30 %) o **Un importo**, IVA inclusa. Fissi la **Data di scadenza** e tocchi **Controllare la fattura**: legge l'imponibile, l'IVA e il totale, ripartiti tra le aliquote del preventivo. Nulla è ancora emesso.
3. Tocchi **Emettere la fattura**, poi **Aprire la fattura** per inviarla come ogni altra.
4. Quando l'acconto è pagato, tocchi **Fatturare il resto**, che sta al posto di **Fatturare questo preventivo**. Il controllo mostra le righe concordate, sotto l'acconto detratto e ciò che resta.

**Che cosa riceve il cliente.** Una fattura con un numero proprio, che cita il preventivo e, se ha chiesto una percentuale, quella percentuale. In Francia l'acconto di un cliente privato si chiama *arrhes*. La fattura finale cita il numero della fattura di acconto. Il suo titolo è **Fattura finale**.

**Che cosa dice il preventivo.** Il preventivo mostra **Acconto** con il suo importo e la sua fattura, che si apre da lì. L'ordine lo elenca sotto **Acconti**, con la sua IVA. Sotto si legge come è pagato: non ancora pagato e il giorno di scadenza, pagato in parte e ciò che resta da pagare, **Un pagamento è in attesa di approvazione.** oppure il giorno del pagamento.

**Se non è pagato.** Il resto si può fatturare solo quando l'acconto è pagato per intero. Fino ad allora **Controllare la fattura** dice che cosa manca e offre due vie: **Registra un pagamento**, oppure **Annulla la fattura di acconto** con una nota di credito. Poi fattura il tutto o chiede un altro acconto. Se un pagamento è in attesa di approvazione, prima va approvato.

**Quando il suo resto è abbuonato.** Il cliente ha pagato una parte dell'acconto e **Stralcia il resto** sulla sua fattura è stato approvato. L'ordine nomina allora i due importi, per esempio «40,00 pagati, 60,00 abbuonati», non si chiede più nulla e il resto dell'ordine si può fatturare. La fattura finale detrae l'acconto intero, non solo quanto è stato pagato: la parte abbuonata è una perdita della Sua impresa e il cliente non la deve più.

**Restituirlo.** Finché il resto non è fatturato, emetta una nota di credito sulla fattura di acconto e rimborsi il denaro. Dopo si accredita prima la fattura finale: tutto ciò che è tornato in una sola nota di credito, insieme alla riga che detrae l'acconto. Poi si può accreditare la fattura di acconto.

**Quando l'aliquota IVA cambia dopo l'acconto.** In Francia e nel Regno Unito la parte pagata in anticipo conserva l'aliquota con cui è stata pagata. Sotto ciò che è venduto, la fattura finale mostra quella parte due volte: tolta all'aliquota di oggi, poi all'aliquota con cui è stata pagata. Dopo detrae l'acconto. Un esempio, con un acconto di 110,00 al 10 % e un'aliquota che ora è del 12 %:

| Riga | IVA inclusa |
|---|---|
| Venduto: 1.000,00 senza IVA, al 12 % | 1.120,00 |
| Parte pagata in anticipo, all'aliquota di oggi | −112,00 |
| Parte pagata in anticipo, con IVA al 10 % | 110,00 |
| Meno la fattura di acconto | −110,00 |
| **Da pagare** | **1.008,00** |

La dichiarazione IVA riporta ogni parte alla sua aliquota. Una nota di credito prende insieme le righe di questo acconto, nella stessa quantità.

- **Francia:** conta il giorno in cui è arrivato il denaro. Se il cliente paga l'acconto dopo il cambio, la fattura finale non si può emettere. Se quindi un acconto non è ancora pagato quando l'aliquota cambia, annulli la sua fattura con una nota di credito e chieda di nuovo l'acconto. Se la Sua azienda ha scelto di dovere l'IVA alla fattura, conta invece il giorno della fattura di acconto.
- **Regno Unito:** conta il giorno della fattura di acconto, anche se il denaro arriva più tardi. L'app non offre la scelta della nuova aliquota per la parte già pagata.

**Dopo un tale cambio in Germania.** L'aliquota nuova vale per tutta la vendita: ciò che è venduto figura con l'aliquota nuova, e l'acconto è detratto con il suo importo e la sua IVA. Con le stesse cifre: 1.000,00 senza IVA al 12 % fanno 1.120,00, meno l'acconto di 110,00 al 10 % restano 1.010,00 da pagare, di cui 110,00 di IVA (120,00 meno i 10,00 dell'acconto). La dichiarazione del periodo della fattura finale riporta i 120,00 e toglie i 10,00.

**In Austria** l'app non emette la fattura finale dopo un tale cambio; il controllo Glielo dice.

**Da sapere**

- Un preventivo ha un solo acconto alla volta, superiore a zero e inferiore al suo totale. Quando è stato accreditato per intero, può chiederne un altro. Un ordine può averne più di uno, uno dopo l'altro: il successivo quando il precedente è pagato, e insieme mai oltre il suo totale.
- Se l'ordine è diventato più piccolo del suo acconto, il resto non si può fatturare: annulli la fattura di acconto e fatturi il tutto.
- La fattura finale non si può emettere quando la parte pagata non può conservare la sua aliquota: in Francia quando è stata pagata dopo il cambio, e quando una nuova aliquota è stata inserita in ritardo, dopo un acconto che avrebbe già dovuto averla. In Austria vale dopo ogni cambio. La verifica lo dice; un consulente fiscale può dirLe come si fattura questa vendita.
- L'acconto su un preventivo è possibile dove il paese della sua azienda lo fattura: oggi la Francia, il Regno Unito, la Germania e l'Austria. In Spagna l'app emette una fattura di acconto solo per il denaro già ricevuto su un ordine; chiesta su un preventivo viene rifiutata, come in ogni altro paese, e Lei fattura il preventivo per intero.
- Le serve il diritto di emettere fatture e, per un acconto su un preventivo, i **Preventivi ai clienti** attivati. Se sono disattivati, l'ordine mostra ancora un acconto già chiesto, e il resto si fattura da lì.

**Vedi anche:** [Seguire una fattura](#seguire-una-fattura) · [Note di credito](#note-di-credito) · [Rimborsare una nota di credito](#rimborsare-una-nota-di-credito)

<!-- anchor: user.money.orders -->
### Ordini clienti

**Destinatari:** Amministratore · Proprietario

Aprire **Vendite e incassi** e poi **Ordini clienti**. Qui si annota ciò che un cliente fatturato ha ordinato (per telefono, per e-mail o al banco) prima di consegnarlo e fatturarlo. La funzione è disattivata finché non la si attiva in **Funzionalità**; richiede i clienti fatturati.

Scegliere **Nuovo ordine**, il cliente, **Ordinato il** e, se il cliente ha chiesto un giorno, **Desiderato entro il**, il **Riferimento del cliente** se ne ha dato uno, e le righe. **Salva bozza** la conserva; **Conferma l'ordine** congela quella revisione, prende il numero successivo della serie degli ordini (ORD- e l'anno, per cominciare) e calcola gli importi secondo le proprie impostazioni fiscali. Una bozza non mostra importi: esistono solo una volta confermato l'ordine. I prezzi delle sue righe funzionano come su [un preventivo](#preventivi), secondo il cliente dell'ordine e **Ordinato il**, e sono controllati allo stesso modo alla conferma; una riga che viene da un preventivo accettato mantiene il prezzo offerto.

**Prima il tipo e il progetto.** Il **Tipo di ordine** sta accanto al cliente e il **Progetto** sotto. Quando per il cliente scelto è in corso esattamente un progetto, un nuovo ordine lo propone: diventa un **Ordine di progetto**, e il campo dice che è l'unico progetto in corso di questo cliente. Scegliere **Per nessun progetto** per rifiutarlo; resta rifiutato, anche se si cambia cliente. Finché non è stata fatta una scelta, un altro cliente porta la propria proposta, o nessuna. Con più progetti in corso non viene proposto nulla. Una bozza riaperta conserva ciò che è stato salvato. Se i progetti non si possono leggere, il campo lo dice e non viene proposto nulla: **Riprova** li legge di nuovo. La valuta, il **Metodo di pagamento**, lo sconto, la consegna e il **Referente** stanno sotto le righe, in **Altro su questo ordine**.

Un ordine può attendere incompleto come un preventivo: **Salva bozza** lo conserva, la pagina nomina ciò che manca, **Vai al campo** porta fin lì, e **Conferma l'ordine** non conferma nulla finché ogni riga non è completa.

Un ordine confermato non cambia mai. In **Correzioni**, **Modifica** apre un'altra revisione da modificare e confermare, **Scarta la bozza** abbandona una revisione che non si vuole più (un ordine mai confermato sparisce con essa) e **Annulla l'ordine** ritira un ordine confermato, con il motivo indicato. Un ordine confermato non viene mai cancellato. Ogni riga mantiene il prezzo a cui è stata confermata, anche cambiando la quantità, il giorno o il testo. Solo una riga nuova, o una di cui si cambia l'articolo, la variante o l'unità, prende il prezzo configurato del giorno. Per dare a una riga mantenuta il prezzo del giorno, scegliere **Usa il prezzo configurato** sotto il suo prezzo.

**A che punto è.** Un ordine non ancora confermato mostra **Aperto**, uno ritirato **Annullato**. Un ordine confermato dice nella prima riga della sua pagina e nell'elenco che cosa è stato consegnato e che cosa resta da pagare, per esempio **12 di 20 consegnati · non fatturato** o **Consegnato · INV-0098, 288,00 € da pagare**, e **Concluso** quando tutto è consegnato e pagato. Un ordine di soli servizi non dice nulla della consegna, e i beni in unità diverse si contano per righe. Un ordine la cui modifica non è ancora confermata mostra **Revisione 2 in bozza** nell'elenco e **Confermato · modifica aperta** nella sua pagina: la sua revisione confermata vale finché la modifica non viene confermata o scartata. I filtri sopra l'elenco scelgono per stato e dicono quanti ordini comprende ciascuno. Nell'ordine, **Cronologia** dice chi lo ha creato, ha aperto ogni modifica, confermato ogni revisione, consegnato, fatturato o annullato, e quando, dal più recente; **Mostra precedenti** aggiunge gli eventi di prima. Una consegna e la fattura nominate lì sono collegamenti: la consegna porta alla sua riga nella stessa pagina, la fattura alla propria pagina.

**Dal preventivo accettato alla fattura pagata.** La pagina di un preventivo e quella di un ordine offrono il passo successivo nel pulsante pieno e, accanto, un altro passo possibile. Un preventivo inviato offre **Registrare la risposta**. Un preventivo accettato con beni offre **Creare l'ordine** finché gli ordini di vendita sono attivi, con **Fatturare questo preventivo** accanto; uno di soli servizi offre prima **Fatturare questo preventivo**. Un ordine confermato con beni da consegnare offre, per esempio, **Consegna · restano 12 di 20**, con **Fatturare questo ordine** accanto; quando non resta nulla, o per soli servizi, offre **Fatturare questo ordine**. Un ordine fatturato e consegnato offre **Aprire la fattura**. Chi non può emettere fatture non trova un pulsante per questi passi: la pagina nomina il successivo e dice chi può farlo.

**Quando manca merce.** Quando un ordine chiede più merce di quanta ne ha, la sua pagina mostra sotto le righe la scheda **Ancora necessario**, anche su una bozza: lo vede prima di confermare. Per ogni riga a cui manca qualcosa dice quanto resta da consegnare e quanto è a magazzino o in arrivo, per esempio **Mancano ancora 8 su 12: 4 a magazzino**. Quanto è promesso ad altri ordini viene tolto per primo. Chi può acquistare vede inoltre, per ogni fornitore registrato sull'articolo, quanto c'è da acquistare, a quale prezzo e il giorno in cui arriverebbe rispetto al giorno desiderato; per gli altri dice quanto costano in più o in meno del primo e quanti giorni prima o dopo arrivano. Ne scelga uno per riga e prema **Crea bozza d'ordine**: viene creata una bozza per ogni fornitore scelto, non si ordina né si invia nulla, e da allora la scheda dice che cosa è già in una bozza. Chi non può acquistare legge solo le quantità, senza fornitore né prezzo. Nulla viene riservato, e l'ordine si può confermare comunque. La scheda è per chi può vedere il magazzino o acquistare, finché **Magazzino: articoli, posizioni, consegne, movimenti** è attivo; per creare la bozza servono anche **Ordinare ai fornitori** e **Punti di riordino**.

**Quanto renderebbe un preventivo o un ordine.** Chi può vedere i costi trova una riga chiusa **Margine stimato** nella pagina di un preventivo e di un ordine che vende merce. Chiusa non mostra alcuna cifra, ed è di nuovo chiusa ogni volta che apre la pagina, perché un cliente può trovarsi accanto a Lei. Aperta dice per esempio **252,00 €, 46,7 % della vendita netta**, e sotto la vendita netta, che cosa viene dal Suo magazzino e a quale costo, che cosa è già consegnato e che cosa resta da acquistare dal fornitore preferito. Trasporto, manodopera e imposte non sono compresi. Quando manca un costo dice **Incompleto** e nomina la merce; allora non dà né una somma né una percentuale. Registri il costo al ricevimento o un prezzo sull'articolo del fornitore, e la riga è completa. Non viene mai stampata né inviata, e chi non può vedere i costi non la trova.

**Consegnare, poi fatturare.** Il modulo della consegna comincia con il giorno e il luogo da cui partono i beni, per esempio **Oggi · da MAIN**: una consegna si fa oggi, dal luogo da cui vende la Sua attività (un'impostazione dello spazio). Quando tutto è partito, i beni stanno sotto **Consegnato** invece che sotto **Da consegnare**. Può fatturare prima: **Controllare la fattura** dice allora sotto il totale concordato che cosa non è ancora partito, per esempio **126 di 126 ancora da consegnare**. Non La ferma.

**Un altro giorno, un altro luogo, lotti e pezzi.** Tocchi **Cambia giorno o luogo** per registrare in **Consegnato il** una consegna di un giorno passato, mai prima della conferma dell’ordine, o per scegliere un altro luogo in **Da**. Se tutto è in un solo luogo, il pulsante dice **Cambia giorno**. Se i beni sono in un solo altro luogo, il modulo lo propone; se sono in più luoghi e non in quello abituale, lo chiede. Per i beni gestiti per lotto o pezzo per pezzo, usi **Scansioni o digiti un lotto o un pezzo**: ogni codice va alla sua riga. Un lotto può restare senza nome, allora esce per primo quello che scade prima; ogni pezzo va indicato. Se un codice è rifiutato, il modulo dice perché e conserva ciò che ha scansionato. Per indicarli serve il diritto di vedere le giacenze. **Consegnare tutto e fatturare** si ferma a questi pezzi, apre questo modulo e poi prosegue con la fattura. Quando tutto è consegnato, la fattura propone il giorno dell’ultima consegna come **Data della prestazione**; può cambiarlo.

**Riprendere la merce.** Il cliente ne ha rifiutata una parte? Tocchi **Riprendere la merce** accanto alla consegna, inserisca quanto è tornato e risponda a **Che cosa succede a questa merce?** Nulla è scelto in anticipo.

- **Viene inviata di nuovo:** la quantità è di nuovo aperta nell'ordine, e anche in quello del cliente se i due sono collegati. La consegna come sempre. La fattura resta com'è: nessuna nota di credito, nessuna seconda fattura.
- **La questione è chiusa:** la merce non è di nuovo aperta. Se è stata fatturata, la accrediti con una nota di credito.

*Esempio:* consegna 8 sacchetti, il cliente ne accetta 5 e ne rifiuta 3. Riprenda i 3 e scelga **Viene inviata di nuovo**: entrambi gli ordini mostrano 3 aperti. Consegni i 3 sacchetti buoni. Alla fine 8 sono consegnati, 8 accettati e 8 fatturati.

- Ciò che un cliente collegato ha accettato non viene inviato di nuovo. Se lo riprende, chiuda la questione e lo accrediti.
- Se l'ordine nomina i pezzi di una riga, si può inviare di nuovo solo la riga intera.
- Se tutto ciò che ha consegnato è tornato per essere inviato di nuovo, può ancora annullare l'ordine. Se l'ordine collegato del cliente è già completo o chiuso, non è possibile.
- Quando l'ordine è chiuso o annullato, il reso non può più essere corretto.

**Tutto in una volta.** Quando tutta la merce di un preventivo accettato o di un ordine confermato si trova nel luogo da cui Lei vende, il pulsante pieno è **Consegnare tutto e fatturare**, con i singoli passi accanto o in **Altro**. La sua scheda dice che cosa verrà fatto, per esempio **Ordine, consegna di 3 righe oggi da MAIN, fattura 3.736,80 € IVA incl.**; prema lì il pulsante, oppure scelga **Qualcosa è diverso** per tornare ai singoli passi. Ordine, consegna e fattura mantengono ciascuno il proprio numero e il proprio posto nella cronologia, e l'invio della fattura resta un passo a sé. Se un passo non riesce, quelli precedenti restano validi: la scheda dice che cosa manca e perché, e il suo pulsante fa il resto, mai qualcosa due volte. Se la fattura desse un importo diverso da quello detto, non viene fatturato nulla e si apre il suo controllo. Il pulsante non è offerto quando la giacenza è insufficiente, quando della merce è richiesta per un giorno successivo o va a più indirizzi, quando l'ordine ha un acconto, per un ordine di reso, quando una riga di merce non nomina un articolo o è in un'unità diversa da quella del Suo magazzino, o quando Lei non può vedere le giacenze.

**Modificare ciò che è inviato o confermato.** In **Altro**, **Modifica** apre l'editor sulla revisione successiva, una copia dell'ultima. Finché quella revisione non esce, la pagina dice che è una bozza e quale revisione ha il cliente o è in vigore, e conserva il totale di questa, per esempio **Revisione 1: 240,00 € IVA inclusa** (senza le ultime parole quando non c'è IVA). Il pulsante pieno è **Continua a modificare**; accanto ci sono **Invia la revisione 2** per un preventivo e **Conferma la revisione 2** per un ordine. L'elenco mostra **Revisione 2 in bozza**.

**Di che tipo è.** Un ordine è un **Ordine di vendita**, un **Ordine di reso**, un **Ordine di progetto** o un **Ordine al banco**; sceglietelo in **Tipo di ordine** nell'editor. Un ordine creato da un preventivo, e ogni ordine preso prima che esistessero i tipi, è un ordine di vendita. Il tipo può cambiare finché l'ordine non è confermato la prima volta; poi è fissato, anche quando modificate l'ordine. Un **ordine di reso** indica, in **Ordine reso**, un ordine confermato o fatturato dello stesso cliente, e riprende solo righe di quell'ordine, non più di quanto consegnato e non ancora ripreso da un altro ordine di reso; un ordine di reso annullato libera ciò che teneva. Per ora un ordine di reso è un documento: lo confermate, lo stampate e lo annullate, ma non si consegna merce su di esso e non viene fatturato. Un **ordine di progetto** indica uno dei vostri progetti ed è proposto solo finché il registro dei progetti è disponibile (fatture singole attive). Un **ordine al banco** è preso al banco per dopo. Tutti i tipi condividono i numeri d'ordine. L'elenco si filtra per tipo con il selettore sopra, e l'ordine e il suo titolo stampato nominano il tipo («Ordine di reso» e il suo numero).

**Spese di consegna.** Il trasporto e l’imballaggio arrivano sull’ordine come righe proprie, da soli o a mano: vedi [Spese di consegna](#spese-di-consegna).

**La sua valuta.** Un ordine è nella valuta della vostra azienda: tutti i suoi prezzi sono in quella valuta, mostrata in **Valuta** nell'editor e sull'ordine. Una volta confermato l'ordine, la sua valuta è fissata, anche quando lo modificate. Una riga non ha una valuta propria. L'elenco mostra l'importo di ogni ordine nella sua valuta e somma solo importi di una stessa valuta: ordini confermati in due valute danno due totali, mai uno.

**Come viene pagato.** Un cliente può avere un metodo di pagamento abituale: sceglietelo in **Metodo di pagamento abituale** nell'editor del cliente (mostrato finché gli ordini dei clienti sono attivi). Un nuovo ordine di quel cliente lo mostra in **Metodo di pagamento** e lo prende, salvo che scegliate un altro metodo o **Nessuno**. L'ordine tiene il suo metodo quando quello del cliente cambia dopo, e una volta confermato l'ordine il suo metodo è fissato con esso; una modifica lo tiene. L'ordine e la sua conferma stampata indicano **Metodo di pagamento:** accanto alle condizioni di pagamento. Una volta fatturato l'ordine, l'ordine e l'elenco dicono se la sua fattura è **Non pagata**, **Pagata in parte** con ciò che resta da pagare, o **Pagata**: si legge dalla fattura e dai suoi pagamenti, così un pagamento annullato la riapre. Una fattura che avete annullato mostra **Fattura annullata** e non deve più nulla; l'ordine resta fatturato. Una nota di credito riduce ciò che resta da pagare, e una fattura accreditata per intero mostra **Accreditata**. Prima della fattura non si mostra nulla. La fattura dell'ordine riprende il metodo: stampa la stessa indicazione **Metodo di pagamento:** accanto alle sue condizioni di pagamento, e anche la sua forma elettronica lo indica, con il vostro conto solo per un bonifico. Una fattura senza ordine, o emessa prima, non indica alcun metodo. Il metodo è un'informazione: non aggiunge spese e non avvia alcun pagamento.

**In una fattura raggruppata.** Se raggruppa la fattura di un ordine con altre in una sola (veda [Raggruppare le fatture](#raggruppare-le-fatture-in-una-sola)), l’ordine dice in quale fattura raggruppata si trova, e un pulsante la apre. Il pagamento si chiede e si registra lì: **Registra un pagamento** per quell’ordine viene rifiutato e indica la fattura raggruppata. L’ordine la segue: **Non pagata**, poi **Pagata in parte** senza importo, perché un pagamento parziale non viene ripartito tra le fatture, e **Pagata** appena la fattura raggruppata è pagata. Lo stesso vale per una fattura di acconto dell’ordine. Se la fattura raggruppata viene annullata, l’ordine torna come prima.

**Pagato in anticipo.** Quando il denaro arriva prima della fattura, apra l'ordine confermato e scelga **Registra un pagamento**: il cliente è quello dell'ordine, il metodo quello concordato e l'importo ciò che resta del suo totale; cambi ciò che è diverso. I pagamenti di un ordine non superano mai il suo totale. Come ogni pagamento che registra per qualcun altro, attende la sua conferma, e fino ad allora l'ordine dice che l'importo la attende. Un cliente senza account non può confermarlo, lo fanno i suoi validatori: qualcuno diverso da Lei, oppure Lei come proprietario se la regola di convalida dei pagamenti dice **La proprietà può convalidare il proprio**. Poi l'ordine dice quanto è stato ricevuto in anticipo, e il denaro è un credito sul conto del cliente. Dove il paese della sua azienda fattura gli acconti, il pagamento riceve una fattura propria: veda più sotto **Una fattura di acconto per il denaro ricevuto**. Altrove il modulo dice, prima della registrazione, che l'IVA su questo denaro può essere dovuta appena viene ricevuto e che l'app non emette alcun documento per questo nel Suo paese; il pagamento sta poi in un elenco accanto alla dichiarazione IVA, veda [Fatture che mancano nella dichiarazione IVA](#fatture-che-mancano-nella-dichiarazione-iva). Un'azienda senza IVA non legge questa frase. Una volta fatturato, l'ordine propone **Assegna … a questa fattura**, che apre il pagamento con le fatture aperte del cliente; nulla viene assegnato da solo. Se annulla l'ordine, il credito resta sul conto del cliente. Quando l'ordine è fatturato, un pagamento si registra sulla sua fattura, come su ogni altra: la apra e tocchi **Pagamento ricevuto**; lo stesso metodo e ciò che resta da pagare sono già compilati, vedere [Seguire una fattura](#seguire-una-fattura).

**Una fattura di acconto per il denaro ricevuto.** Oggi in Francia, nel Regno Unito, in Germania, in Austria e in Spagna, con **Fatture singole** attivato, un pagamento che registra su un ordine confermato riceve una fattura di acconto del suo importo esatto appena è confermato, che dietro l'ordine ci sia o no un preventivo. In Spagna c'è una fattura di acconto solo per il denaro ricevuto su un ordine, una per ogni pagamento, e nessuna che chieda il denaro prima che arrivi; faccia controllare dal Suo consulente fiscale la prima che emette. Se la storna con una nota di credito, la dichiarazione IVA e i registri delle fatture emesse la tolgono nel mese in cui Lei ha restituito il denaro. Prima della registrazione il modulo dice l'importo e l'IVA di quella fattura. Se il denaro è arrivato prima del giorno di quella fattura, il documento dice in quale giorno. L'ordine elenca le sue fatture di acconto sotto **Acconti**, ognuna con il suo importo, la sua IVA e lo stato del pagamento, e la fattura finale le detrae tutte. Se manca qualcosa per la fattura, per esempio un indirizzo, il pagamento viene registrato comunque e resta un credito: l'ordine dice che cosa manca, propone **Completa il cliente** o **Completa i dati dell'azienda**, e poi **Emetti la fattura di acconto**. Per chiedere denaro non ancora arrivato, scelga **Chiedere un acconto**: veda [Un acconto su un preventivo](#un-acconto-su-un-preventivo). Finché un tale acconto non è pagato, **Registra un pagamento** registra il denaro sulla sua fattura. Un pagamento con una data in un periodo contabile chiuso non viene registrato; scelga un giorno di uno aperto. Se un pagamento viene ripreso, la fattura di acconto che ne deriva viene accreditata; se la fattura finale l'ha già detratta, o se una parte è stata accreditata, ciò che ne resta è di nuovo da pagare. Se annulla l'ordine, le sue fatture di acconto restano valide: quando restituisce il denaro, le annulli con una nota di credito. In Germania e Austria la dichiarazione IVA riporta una fattura di acconto nel giorno in cui il suo denaro è arrivato: niente finché non è pagata, e una parte nel giorno di quella parte. La fattura finale detrae l'acconto nel suo periodo.

**Quando l'aliquota IVA cambia nel frattempo.** Che cosa riporta allora la fattura finale dipende dal Paese della Sua attività, e in Austria l'app non la emette: veda [Un acconto su un preventivo](#un-acconto-su-un-preventivo). **Controllare la fattura** lo dice prima che si emetta qualcosa.

**Uno sconto sull'ordine.** In **Sconto sull'ordine**, nell'editor, indicare una percentuale da 0 a 100 sull'intero ordine. Ogni riga che vende qualcosa del catalogo costa allora il suo prezzo di listino meno quella percentuale, e mostra **Sconto sull'ordine** con il prezzo di listino e la percentuale accanto. Prende il posto di quanto concordato con il cliente e di una promozione, anche quando sono più bassi: accanto alla riga si legge comunque quale **sarebbe il prezzo negoziato**. I prezzi inseriti a mano restano, come le righe che non vendono nulla del catalogo, per esempio le spese di consegna, e gli articoli senza prezzo di listino. Lo sconto è sempre tolto dal prezzo di listino, quindi conta una volta sola, per quante volte si salvi. Svuotando il campo e salvando, le righe riprendono i prezzi configurati. Una modifica mantiene lo sconto e i prezzi confermati; cambiando lì lo sconto, le sue righe sono ricalcolate. Lo sconto massimo consentito è l'impostazione **Sconto massimo su un ordine**. Un preventivo non ha questo sconto.

**Con chi parlare.** La scheda di un cliente elenca, in **Contatti**, le persone che conoscete presso quel cliente (mostrata finché gli ordini dei clienti sono attivi). Chi gestisce i clienti ne aggiunge una con **Nuovo contatto**: un nome, una funzione, un'e-mail, un telefono e una nota, e può renderne uno il **Contatto preferito**. **Ritira** mantiene un contatto sugli ordini che lo nominano ma non lo suggerisce più per niente di nuovo, e **Ripristina** lo annulla; **Cancella** rimuove i dati della persona dal cliente, e un ordine che la nominava conserva la propria copia. Nell'editor dell'ordine, **Referente** suggerisce i contatti del cliente, il preferito per primo, poi, quando il cliente è collegato a un'altra azienda, le persone della scheda pubblicata di quell'azienda. Scegliete **Altra persona** per inserire qualcuno, e **Salva come contatto** per tenerlo come contatto del cliente. L'ordine conserva una copia della persona; una volta confermato l'ordine, quella copia è fissa, così un contatto modificato o cancellato in seguito la lascia com'era. La pagina dell'ordine indica **Referente:**, e la condivisione della sua conferma propone prima l'e-mail del referente, altrimenti quella del cliente.

**Un cliente incontrato una volta.** Con **Clienti occasionali** attivato (negli ordini cliente), un nuovo ordine offre l'interruttore **Cliente occasionale** sopra il cliente: sostituisce l'elenco dei clienti con la scheda d'identità del cliente, sull'ordine stesso, con gli stessi campi e controlli dell'editor di un cliente. Basta un nome o un'azienda; un'e-mail o un paese che non va è segnalato sotto il suo campo, e nulla viene salvato finché non va. Il primo salvataggio dell'ordine crea il cliente, che l'elenco dei clienti e i selettori poi tralasciano, mentre l'ordine, la sua stampa e la sua fattura lo nominano. Crearne uno richiede il diritto di gestire i clienti. Un **Ordine al banco** si apre su questa scheda. Finché l'ordine non è stato confermato la prima volta, potete ancora correggere il cliente nell'editor dell'ordine; poi i suoi dati sono fissati con l'ordine. Scartare la bozza elimina di nuovo il cliente, a meno che qualcos'altro lo nomini già. Nella pagina dell'ordine, **Cliente occasionale** lo dice, e chi gestisce i clienti può scegliere **Tieni come cliente** per elencarlo come ogni altro.

Un ordine non è una fattura: nulla è dovuto, registrato o pagato per esso, e non prende alcun numero di fattura. Chi emette fatture prende e conferma gli ordini; chi legge le finanze li vede.

**Da un preventivo.** Quando il cliente ha accettato un preventivo, lo apra e scelga **Creare l'ordine**: l'ordine viene scritto come bozza per lo stesso cliente, con le righe accettate, l'ordine d'acquisto del cliente come riferimento e le note del preventivo. Lo controlli e lo confermi come ogni ordine. L'ordine mostra **Dal preventivo** e il numero del preventivo, a un tocco dal preventivo; il preventivo offre allora **Aprire l'ordine** invece di **Fatturare questo preventivo**, perché viene fatturato dal suo ordine, mai accanto. Un preventivo ha al massimo un ordine: richiederlo, anche da parte di una seconda persona, apre lo stesso ordine. Se l'ordine viene annullato, il preventivo può di nuovo essere fatturato direttamente. Senza gli ordini dei clienti, un preventivo accettato viene fatturato come prima.

**Fatturato.** Un ordine confermato offre **Fatturare questo ordine**. Indichi le date della prestazione e di scadenza e scelga **Controllare la fattura**: la fattura è calcolata secondo le Sue impostazioni fiscali e confrontata con il totale che l'ordine ha fissato; se differisce (la data, i dati del cliente o i dati fiscali sono cambiati), Lei conferma di averla esaminata. **Emettere la fattura** la emette una sola volta: richiederlo, anche da parte di una seconda persona, dà la stessa fattura, e una risposta che non è tornata viene cercata nell'ordine prima di offrire qualsiasi altra cosa. La fattura riporta il riferimento del cliente e le **Condizioni di pagamento** indicate dall'ordine; poi l'ordine è fatturato e apre la sua fattura; non può più essere modificato né annullato. Un ordine con una modifica aperta viene fatturato quando la modifica è confermata o scartata. Quando l'ordine viene da un preventivo, il preventivo è fatturato con esso, con la stessa fattura.

**Consegnato.** Quando le merci escono con consegne proprie, un ordine confermato mostra le sue righe di merci con ciò che resta di ciascuna; **Consegnare** toglie dal magazzino tutta o parte di una riga, mai più di quanto resta, e un ordine già fatturato può ancora essere consegnato. Ciò che è stato consegnato conta lungo tutta la catena: ciò che il preventivo ha consegnato prima dell'ordine, ciò che l'ordine ha consegnato e ciò che la sua fattura ha consegnato si contano una sola volta, così nulla esce due volte e la fattura non toglie nulla. Un preventivo con un ordine consegna tramite il suo ordine. Un ordine da cui è stato consegnato qualcosa non si annulla: lo fatturi, e una nota di credito riporta ciò che viene reso. Nell'elenco, **Da consegnare** mostra gli ordini con merci ancora da consegnare.

**Come viene consegnata la merce, e dove va.** Con le consegne di merce attive, un preventivo e un ordine dicono come la merce viene consegnata: così com’è, al banco, ritirata dal cliente o spedita a un indirizzo. Un documento nuovo prende ciò che dice **Consegna della merce nei nuovi preventivi e ordini** nelle impostazioni; un ordine al banco si consegna al banco. Per una spedizione si sceglie un indirizzo del cliente: il suo o uno salvato nella sua scheda. Il documento conserva quell’indirizzo com’era al momento della scelta, anche se la scheda cambia dopo. Un ordine di merce da spedire si conferma solo con un indirizzo; la conferma stampa entrambi, e un ordine nato da un preventivo li riprende entrambi. L’indirizzo sulla fattura resta quello del cliente, ovunque vada la merce.

**La condizione di consegna.** Per la merce ritirata o spedita, un preventivo e un ordine possono dire fin dove Lei la porta: scelga un codice in **Condizione di consegna** e inserisca il luogo in **Luogo della condizione di consegna**, per esempio DAP e Lione. Sotto il campo l’app dice in una riga chi porta la merce e fin dove. Un ordine nato da un preventivo riprende la condizione, e la fattura fatta dall’uno o dall’altro la conserva. Il preventivo, la conferma d’ordine e la fattura la stampano in una riga, esattamente come Lei l’ha inserita: «Condizione di consegna: DAP Lione». Una nota di credito e la fattura elettronica non la riportano. La condizione non decide alcuna IVA. Quando Lei conferma l’IVA nazionale, propone soltanto **Chi spedisce la merce**: con EXW il cliente, con FCA, FAS o FOB un corriere incaricato dal cliente. Con ogni altra condizione la spedisce la Sua azienda, e Lei sceglie se da sola o con un corriere. Può sempre scegliere un altro mittente. Lasci **Nessuna** se non ha concordato alcuna condizione: allora non viene stampato nulla.

**Merce che va all’estero: l’avviso prima di salvare.** Mentre Lei sceglie il cliente, la merce e l’indirizzo, il modulo di un preventivo o di un ordine dice se questa merce può essere fatturata; lo dicono anche la pagina del documento salvato e una fattura senza mese. **Manca un dato per poter fatturare questa merce** indica che cosa manca; **Questa merce non può ancora essere fatturata** dice perché. Una bozza si può sempre salvare, ma il preventivo non viene inviato, l’ordine non viene confermato e la fattura non viene emessa finché la questione non è risolta. Se il modulo dice che non ha potuto verificare la merce, scelga **Riprova**: fino ad allora non conosce la risposta.

**Il cliente o l’indirizzo non ha un Paese.** Il Paese del cliente decide l’IVA della merce, perciò DesKilo non lo indovina. Scelga **Aggiungi il Paese** nell’avviso: il Paese viene conservato nella scheda del cliente o con l’indirizzo di consegna. Serve il diritto di gestire i clienti. Una persona che gestisce i propri dati aggiunge il Paese nel suo profilo.

**Merce per un cliente nazionale che va in un altro Paese o ne proviene.** Qualcuno deve dire che l’IVA del Suo Paese è quella giusta. Salvi il documento, scelga **Conferma l’IVA nazionale** nella sua pagina e indichi chi spedisce la merce e perché l’IVA nazionale è quella giusta. Può confermarlo chi può emettere fatture; in caso di dubbio, chieda prima al Suo consulente fiscale. Il nome, il giorno e il motivo compaiono poi sul preventivo, sull’ordine e sulla fattura, per chi emette fatture o vede le finanze. La stampa per il cliente e la fattura elettronica non li mostrano. Se in seguito la merce segue un’altra strada, la domanda viene posta di nuovo.

**Merce per un cliente all’estero.** Un’impresa in Francia o in Germania la fattura senza IVA quando tutte le condizioni sono soddisfatte; l’avviso nel modulo indica ciascuna di quelle che mancano. [Merce per un altro Paese, senza IVA](#merce-per-un-altro-paese-senza-iva) spiega le condizioni e che cosa resta rifiutato. Un cliente nazionale il cui **Trattamento IVA** non è quello di un cliente nazionale resta rifiutato: se è stato impostato per errore, lo corregga nella scheda del cliente.

**Una riga che va altrove, il corriere e il suo codice.** In un documento con spedizione, ogni riga di merce può indicare un altro indirizzo del cliente in **Indirizzo di consegna di questa riga**; una riga che non ne indica segue il documento. Una consegna va a un solo indirizzo, perciò la finestra di consegna raggruppa le righe per indirizzo e registra una consegna per ciascuno. Una consegna conserva l’indirizzo a cui è andata, anche se la scheda del cliente cambia in seguito. Quando la merce è partita, **Corriere e codice di tracciamento** sulla consegna raccoglie il nome del corriere e il codice, che si possono cambiare o svuotare più tardi; la cronologia dell’ordine lo mostra. Il documento di trasporto stampa l’indirizzo, il corriere e il codice.

**Consegnato in parte o per intero.** La consegna parziale è consentita finché non dite altro. Impeditela per tutta l'azienda nelle impostazioni, in **Consegnare gli ordini in più volte**, oppure scegliete **Consegna parziale** su un gruppo di clienti, un cliente, un ordine o una sua riga: **Consentita**, **Non consentita: consegna completa** o ereditato. Vale il livello più vicino: la riga prima dell'ordine, l'ordine prima del cliente, il cliente prima del suo gruppo, il gruppo prima dell'azienda; una scelta ereditata dice da dove viene, per esempio «Ereditato: non consentita (gruppo di clienti)». Quando una riga non la consente, **Consegnare** inserisce tutto ciò che ne resta, blocca la quantità e dice perché. Se è solo quella riga, potete lasciarla per una consegna successiva; se è l'ordine stesso, tutto ciò che resta parte insieme, tranne le righe che consentono parti. Ciò che dicono l'ordine e le sue righe è fissato con la conferma; ciò che dicono il cliente, il suo gruppo e l'azienda è letto il giorno della consegna. Clienti e gruppi li imposta chi gestisce i clienti di fatturazione.

**Ciò che resta.** L'elenco dice **Consegnato in parte** o **Consegnato** accanto a ogni ordine, e il filtro **Consegnato in parte** mostra solo gli ordini partiti in parte. **Ancora da consegnare**, sopra l'elenco, lo trasforma in una voce per ogni riga di cui resta qualcosa, prima il giorno desiderato più vicino; toccate una voce per aprire il suo ordine. Nella Demo, Atelier Lumi, un cliente di un gruppo, ha ordinato sei tazze e ne ha ricevute quattro: ne restano due.

**Quando il resto non arriva più.** Un ordine confermato e consegnato in parte si può chiudere: lo apra e scelga **Chiudi il resto** sotto **Altro**, con il motivo. L'ordine dice allora **Chiuso · 6 di 8 consegnati**, lascia **Ancora da consegnare**, e la sua fattura prende ciò che è stato consegnato. Prima che Lei confermi, l'app mostra il totale dell'ordine, attuale e dopo la chiusura. Le spese di consegna conservano l'importo concordato e si ripartiscono di nuovo sui beni consegnati. Un ordine che ha già una fattura conserva il suo resto. Se il cliente ha pagato in anticipo più di quanto costano i beni consegnati, l'app nomina la differenza: la rimborsi prima.

**La conferma d'ordine.** Un ordine confermato ha il suo documento: sotto **Conferma d'ordine** scelga **Vedi** per mostrarlo, salvarlo o condividerlo, come per un preventivo. Riporta il numero dell'ordine, il giorno in cui è stato preso e il giorno desiderato, il riferimento del Suo cliente, il preventivo da cui proviene, le righe con il loro importo come sono state confermate, l'IVA per aliquota e le condizioni di pagamento che l'ordine indica. Non è una fattura e non riporta alcun numero di fattura. Quando lo standard di lettera è attivo, l'indirizzo del Suo cliente si trova nella finestra della busta. Quando un prezzo è inferiore a quello di listino, il prezzo di listino sta accanto, con la percentuale tolta se c'è. Se c'è uno sconto sull'ordine, è stampato sotto le date dell'ordine. La conferma riporta anche il codice che il Suo cliente dà a un articolo: veda [Codici dei clienti](#codici-dei-clienti).

<!-- anchor: user.money.goods-abroad -->
### Merce per un altro Paese, senza IVA

**Destinatari:** Amministratore · Proprietario

Lei vende merce a un cliente in un altro Paese e vuole una fattura senza IVA, con tutto ciò che il fisco chiede. Questo vale per le imprese in Francia e in Germania. L’IVA è l’imposta su ciò che Lei vende; «senza IVA» vuol dire che Lei non la addebita, perché la merce è tassata là dove arriva.

**Quando una vendita è senza IVA**

- **Verso un altro Paese dell’Unione europea.** La merce lascia il Suo Paese per quello. Il cliente è un’impresa e ha una partita IVA valida di un Paese dell’Unione diverso dal Suo. La partita IVA è il numero che il fisco dà a un’impresa per questa imposta; inizia con le lettere del suo Paese.
- **Fuori dall’Unione europea.** Lei spedisce la merce da sé o con un corriere che ha incaricato.

DesKilo toglie l’IVA solo quando ci sono tutti questi dati. Non dà nulla per scontato e indica che cosa manca.

**Passaggi**

1. Faccia un preventivo o un ordine per il cliente, con la merce e l’indirizzo di consegna. Gli indirizzi hanno bisogno di un Paese e di un codice postale completo.
2. In **Chi spedisce la merce** scelga **La spediamo noi**, **Un corriere incaricato da noi**, **Un corriere incaricato dal cliente** o **La porta il cliente**.
3. Faccia quello che chiede l’avviso. **Verificare la partita IVA** interroga il servizio di verifica dell’Unione europea.
4. Quando l’avviso dice **Questa merce può essere fatturata** e che è senza IVA, invii il preventivo o confermi l’ordine.
5. Faccia la fattura dal preventivo o dall’ordine. La partita IVA viene verificata di nuovo per il giorno della fattura. Se il servizio non risponde, la fattura aspetta: riprovi più tardi.

**Esempio.** La Sua impresa è in Francia. Lei vende 100 tazze a 9,50 € a un’impresa di Amburgo, e un corriere che Lei ha incaricato le porta là. Con il 20 % di IVA la fattura sarebbe di 1.140,00 €. Senza IVA è di 950,00 €. La Demo mostra questa vendita in Atelier du Marché.

**Da sapere**

- **Che cosa dice la fattura.** Non addebita IVA e dice perché. Per una vendita all’interno dell’Unione riporta anche la Sua partita IVA e quella del cliente. La vendita entra nella Sua dichiarazione IVA e nell’elenco delle vendite verso altri Paesi dell’Unione.
- **Più partite IVA.** Un cliente registrato in più Paesi le ha tutte nella sua scheda, in **Partite IVA di altri Paesi**. Un preventivo o un ordine prende il numero del Paese in cui va la merce. **Partita IVA del cliente**, nel modulo, permette di sceglierne un’altra.
- **Che cosa resta rifiutato.** La merce per un privato in un altro Paese dell’Unione; quella che lascia l’Unione ed è ritirata dal cliente o dal suo corriere; un acconto per merce che va all’estero; i luoghi con regole IVA proprie, come alcune isole; la merce che va in un terzo Paese, che non è quello del cliente; e una fattura per questa merce fatta senza preventivo né ordine. Le imprese di Paesi diversi da Francia e Germania non possono ancora fatturare qui merce a un cliente all’estero.
- **La dichiarazione francese delle vendite.** Per un mese con una fattura di merce venduta all’estero, DesKilo non può ancora scrivere il file **E-reporting Francia (B2C, internazionale, pagamenti)**; indica quella fattura. La fattura è giusta e non va corretta: dichiari quel mese con il Suo commercialista.
- **Che cosa può fare in questi casi.** Conservi il preventivo o l’ordine come bozza ed emetta la fattura della merce fuori da DesKilo, con il Suo commercialista. Le prestazioni per lo stesso cliente possono stare su un documento a parte. Invece di un acconto, fatturi la merce per intero una volta consegnata.
- **La responsabilità resta Sua.** DesKilo verifica i dati che conosce; non sostituisce una consulenza. In caso di dubbio decide il Suo consulente fiscale. Gli faccia vedere anche l’esportazione contabile di queste vendite prima di farvi affidamento.

**Vedi anche:** [Ordini clienti](#ordini-clienti) · [I documenti che provano il trasporto](#i-documenti-che-provano-il-trasporto)

<!-- anchor: user.money.goods-proofs -->
### I documenti che provano il trasporto

**Destinatari:** Amministratore · Proprietario

Lei ha fatturato merce senza IVA e deve poter dimostrare che è partita davvero. Senza questa prova il fisco può chiederLe l’IVA più tardi. DesKilo Le dice quali documenti mancano e annota che cosa dice ciascuno.

**Passaggi**

1. Apra la fattura. **Prova del trasporto** mostra ogni Paese in cui è andata la merce, che cosa manca e il giorno entro cui averlo.
2. Tocchi **Aggiungi un documento**. Scelga il tipo e indichi chi lo ha emesso, il numero e la data.
3. Conservi il documento stesso con le carte della Sua impresa: DesKilo tiene solo ciò che dice.
4. **Fatture senza tutti i documenti di trasporto** elenca ogni fattura a cui ne manca ancora uno. **Cosa la aspetta** le conta e porta lì.

**Quali documenti**

- **All’interno dell’Unione europea:** due documenti che concordano e vengono da due emittenti indipendenti da Lei, dal cliente e tra loro, per esempio il documento di trasporto e il pagamento del trasporto. Se il cliente spedisce la merce o ha incaricato il corriere, serve anche la sua dichiarazione scritta. Li abbia entro il giorno 10 del mese dopo la consegna.
- **Un venditore in Germania** può usare al loro posto la conferma di arrivo del cliente: basta da sola.
- **Fuori dall’Unione europea:** il certificato elettronico di uscita, che la dogana dà quando la merce lascia l’Unione, o un altro documento che la Sua autorità accetta.

**Esempio.** Per le 100 tazze spedite ad Amburgo è registrato il documento del corriere. Il secondo documento manca, perciò la fattura è nell’elenco. Quando il pagamento del trasporto è registrato, ne esce.

**Da sapere**

- Un documento mancante non cambia la fattura da solo. Che cosa significa per la Sua IVA lo decide Lei con il Suo consulente fiscale.
- Un documento registrato non si può modificare. Con **Ritira** lo ritira indicando un motivo e aggiunge quello giusto; quello ritirato resta leggibile.
- Registra i documenti chi può emettere fatture; li legge chi vede le finanze. Una fattura annullata o interamente accreditata non ne richiede.

**Vedi anche:** [Merce per un altro Paese, senza IVA](#merce-per-un-altro-paese-senza-iva) · [Cosa la aspetta](#cosa-ti-aspetta)

<!-- anchor: user.money.delivery-charges -->
### Spese di consegna

**Destinatari:** Amministratore · Proprietario

Lei vuole il trasporto, l’imballaggio o la movimentazione sui Suoi preventivi e ordini, con l’IVA giusta e senza pensarci ogni volta. La funzione è disattivata finché non attiva **Spese di consegna** in **Funzionalità**; richiede gli ordini clienti.

**Passaggi**

1. Apra **Impostazioni**, poi **Dati anagrafici**, poi [Spese di consegna](https://fdittgen-png.github.io/deskilo/#/money/delivery-charges), e tocchi **Aggiungi una spesa di consegna**. Indichi il **Codice**, il **Nome sul documento** e l’**IVA**.
2. Attivi **Si aggiunge da sola** se ogni preventivo e ogni ordine con consegna deve riceverla, e inserisca l’**Importo senza IVA**. In **Gratis da questo valore di merce senza IVA** indica quando non si addebita più.
3. In un preventivo o in un ordine le spese stanno sotto le righe, in **Spese di consegna**. Quella che si aggiunge da sola viene calcolata al salvataggio. **Aggiungi una spesa** ne aggiunge una a mano, con l’importo che Lei scrive.
4. Per farne a meno, la tolga lì: non torna su quel documento finché non la aggiunge di nuovo. Per farne sempre a meno, scelga **Non addebitate** in **Spese di consegna** di un cliente o di un gruppo di clienti. Un singolo ordine o una singola riga si esclude allo stesso modo.

**Da sapere**

- **IVA come la merce** significa che la spesa ha l’aliquota della merce che accompagna. Se questa ha più aliquote, la spesa si ripartisce secondo il valore e occupa una riga per aliquota. Una spesa con **Un’aliquota propria** non si ripartisce mai.
- Per l’IVA, una spesa di consegna fa parte della merce che accompagna: diventa esigibile lo stesso giorno, e i rapporti la contano con essa. Una spesa con un’aliquota propria ha la scelta **Tipo di spesa**. Scelga **Un servizio a sé** solo quando la merce viaggia a rischio del cliente e Lei riaddebita il trasporto esattamente al suo costo.
- Una spesa è una riga come le altre: si stampa, si conferma e si fattura con il resto. Non si consegna mai, e né un listino né uno sconto la cambia.
- Dove le spese sono bloccate, il documento dice da che cosa, e quella aggiunta a mano viene rifiutata al salvataggio. Per tutta l’attività decide l’impostazione **Addebitare la consegna**.
- Quando cambia o disattiva una spesa che si aggiunge da sola, una bozza ne tiene conto al prossimo salvataggio. Quella aggiunta a mano conserva il suo importo. Un ordine confermato conserva le spese con cui è stato confermato finché non lo modifica.

**Vedi anche:** [Preventivi](#preventivi) · [Ordini clienti](#ordini-clienti)

<!-- anchor: user.money.customer-codes -->
### Codici dei clienti

**Destinatari:** Amministratore · Proprietario

Il Suo cliente ordina con i numeri che usa lui stesso. Lei vuole trovare il Suo articolo con quel numero, e che il cliente lo legga su ciò che riceve.

**Passaggi**

1. Attivi **Codici dei clienti** in **Funzionalità**. La funzione richiede i clienti fatturati e il magazzino.
2. Apra un cliente in [Clienti fatturati](https://fdittgen-png.github.io/deskilo/#/money/customers) e tocchi **Aggiungere un codice** sotto **Codici propri**. Oppure apra un articolo in [Articoli](https://fdittgen-png.github.io/deskilo/#/stock/items): gli stessi codici si trovano lì sotto **Codici dei clienti**.
3. Scelga l’**Articolo** e il **Tipo di codice**, inserisca il **Codice** e, se sta su una scatola e non sul pezzo, l’**Unità che porta il codice**. Attivi **Codice preferito** per quello che il cliente deve leggere.
4. In un preventivo o in un ordine, scelga il cliente e usi **Scansioni o digiti un codice** sopra le righe. L’articolo passa su una riga, e sotto il campo si legge di chi era il codice. Anche l’elenco degli articoli lo trova con il codice del cliente.

**Da sapere**

- I Suoi codici e le Sue etichette vengono prima. Quando un codice indica più di un articolo, sceglie Lei quale. Un articolo che è già su una riga Le viene mostrato, e nulla viene modificato.
- L’ordine, la sua conferma e il documento di trasporto riportano il codice preferito sotto la riga, per esempio **Suo articolo: LUMI-MUG**. Un codice per l’unità della riga viene prima di uno senza unità. Una riga senza codice preferito non dice nulla, e una fattura non ne riporta mai.
- Un ordine confermato conserva i codici con cui è stato confermato, anche se poi li modifica. Finché la funzione è disattivata nessun documento riporta un codice; i codici restano salvati.
- Chi può vedere i clienti fatturati vede i codici. Per aggiungerli e modificarli serve anche **Movimentare la merce in entrata e in uscita**. Un codice che non vuole più non viene eliminato: disattivi **In uso**, e non trova più nulla.

**Vedi anche:** [Preventivi](#preventivi) · [Ordini clienti](#ordini-clienti) · [Consegnare le merci a parte dalla fattura](#consegnare-le-merci-a-parte-dalla-fattura)

<!-- anchor: user.money.orders.linked -->
### Ordini con aziende collegate

**Destinatari:** Amministratore · Proprietario

Anche il Suo cliente o il Suo fornitore usa DesKilo, e il Suo preventivo o il Suo ordine deve arrivare lì senza essere scritto una seconda volta.

Le due aziende sono collegate in entrambe le direzioni: una è il cliente, l’altra il fornitore (veda [Lavorare con un’azienda collegata](#lavorare-con-unazienda-collegata)). Entrambe hanno attivato **Ordini con aziende collegate** in [Funzionalità](https://fdittgen-png.github.io/deskilo/#/features). Per un preventivo o un ordine di vendita Le serve il diritto **Emettere fatture e riconciliare pagamenti**, per un ordine di acquisto il diritto **Registrare le fatture dei fornitori**.

<!-- image: user-money-orders-linked -->

**Passaggi**

1. Invii il preventivo, confermi l’ordine di vendita o invii l’ordine di acquisto come sempre. La sua pagina ha allora una scheda con il nome dell’azienda collegata.
2. Scelga **Invia a … in DesKilo**. Se il cliente o il fornitore è collegato a più aziende, c’è un pulsante per ciascuna. L’altra azienda legge le condizioni: il numero, le righe con quantità e prezzi netti, e le date. Non legge altro del documento.
3. La scheda dice a che punto è il documento: da quando attende e in quale versione, che è stato accettato, che è stato rimandato indietro e perché, oppure che il collegamento è terminato.
4. Quando il documento ha una nuova versione, scelga **Invia la nuova versione**. Fino ad allora l’altra azienda ha la versione precedente.

**Da sapere**

- **Quando è accettato.** L’altra azienda ha allora il proprio ordine. Da un preventivo accettato Lei crea il Suo ordine di vendita con **Creare l'ordine**, come sempre. Da quel momento la scheda dice se i due documenti concordano: veda [Quando cambia un ordine condiviso](#quando-cambia-un-ordine-condiviso).
- **Quando torna indietro.** Modifichi prima il preventivo e invii la nuova versione. Un ordine può anche ripartire così com’è, con **Invia di nuovo**.
- **Un articolo, più taglie.** Quando il fornitore ha un codice per ogni taglia e nessuno per l’articolo, il Suo ordine non indica alcun codice. La riga Le chiede allora di indicare la taglia nel testo; se Lei è il fornitore, una riga il cui articolo ha più taglie attende nella Sua bozza finché non ne ha scelta una.
- **Importi netti.** Tutti gli importi sono netti; la Sua IVA compare nel Suo documento. Una riga il cui totale non deriva da un prezzo in centesimi interi non si può inviare: l’app indica la riga e non viene inviato nulla.
- **Un’azienda reale e un’azienda di prova** non si scambiano nulla, in nessuna direzione: né preventivi né ordini. L’app dice **Un’azienda reale e un’azienda di prova non si scambiano ordini.**
- **Quando il collegamento termina,** i documenti delle due aziende restano come sono. Ciò che era ancora in attesa non si può più accettare.

**Vedi anche:** [Inviato da aziende collegate](#inviato-da-aziende-collegate) · [Lavorare con un’azienda collegata](#lavorare-con-unazienda-collegata) · [Preventivi](#preventivi) · [Ordinare a un fornitore su un altro server](#ordinare-a-un-fornitore-su-un-altro-server)

<!-- anchor: user.money.orders.received -->
### Inviato da aziende collegate

**Destinatari:** Amministratore · Proprietario

Un fornitore collegato Le ha inviato un preventivo o un ordine, oppure un cliente collegato ha ordinato da Lei. Lei legge, risponde, e da lì nasce il Suo ordine. Ciò che una di loro chiede di modificare in un ordine che avete entrambi attende nello stesso posto: veda [Quando cambia un ordine condiviso](#quando-cambia-un-ordine-condiviso).

<!-- image: user-money-orders-received -->

**Passaggi**

1. Apra [Ordini di acquisto](https://fdittgen-png.github.io/deskilo/#/money/purchase-orders) per ciò che ha inviato un fornitore, oppure [Ordini clienti](https://fdittgen-png.github.io/deskilo/#/money/orders) per ciò che ha inviato un cliente. Si trova sopra l’elenco, sotto **Inviato da aziende collegate**, con il totale netto. Se fa parte di più aziende, **La aspetta** in Io lo conta tra ciò che c’è da decidere in questa.
2. Lo tocchi per leggere le righe, il totale netto e le date. Se è stato inviato più di una volta, **Versioni** dice che cosa ha cambiato ogni versione.
3. Scelga **Accetta**. Nasce il Suo documento: da un preventivo il Suo ordine di acquisto, che risulta già **Inviato**; da un ordine di vendita la bozza di un ordine di acquisto; da un ordine di acquisto la bozza di un ordine di vendita.
4. Oppure scelga **Chiedi una modifica** per un preventivo, **Rimanda indietro** per un ordine, e scriva il motivo sotto **Che cosa deve cambiare**. L’altra azienda lo legge e può inviare una nuova versione.

**Da sapere**

- **Chi può rispondere.** Chi può scrivere l’ordine: con il diritto **Registrare le fatture dei fornitori** a ciò che inviano i fornitori, con **Emettere fatture e riconciliare pagamenti** a ciò che inviano i clienti. Gli altri non lo vedono.
- **Aggiungi ai miei articoli.** Una riga di un fornitore che non è ancora un Suo articolo lo diventa con **Aggiungi ai miei articoli**. L’articolo non è in vendita: gli dia un prezzo di vendita e attivi **Può essere venduto** quando vuole venderlo. Se il fornitore indica un codice articolo, il prossimo ordine trova l’articolo da solo. Il pulsante c’è finché **Magazzino: articoli, posizioni, consegne, movimenti** è attivo, per chi può anche gestire i servizi e il magazzino, e non sulla riga di un servizio.
- **Una nuova versione mentre legge.** La pagina la mostra e lo dice. Nulla è risposto finché non risponde a quella versione.
- **Nella demo,** con lo sguardo di **Proprietario**, un preventivo di Kessler Conseil inviato due volte attende tra gli ordini di acquisto dell’Atelier du Marché.

**Vedi anche:** [Ordini con aziende collegate](#ordini-con-aziende-collegate) · [Registrare una consegna](#registrare-una-consegna) · [Una fattura di un’azienda collegata](#una-fattura-di-unazienda-collegata)

<!-- anchor: user.money.orders.changes -->
### Quando cambia un ordine condiviso

**Destinatari:** Amministratore · Proprietario

Un’azienda collegata e Lei avete ciascuno il proprio documento dello stesso ordine. Quando una parte modifica o annulla il suo, l’altra viene interpellata e risponde.

**Passaggi**

1. Apra [Ordini di acquisto](https://fdittgen-png.github.io/deskilo/#/money/purchase-orders) oppure [Ordini clienti](https://fdittgen-png.github.io/deskilo/#/money/orders). Ciò che attende la Sua risposta si trova sopra l’elenco, sotto **Inviato da aziende collegate**. Se fa parte di più aziende, **La aspetta** in Io lo conta tra ciò che c’è da decidere in questa.
2. Lo tocchi. Si apre il Suo ordine, e la scheda con il nome dell’azienda dice che cosa deve cambiare e perché. In un ordine di acquisto la scheda si trova sopra le righe.
3. Scelga **Accetta**. Un ordine di acquisto viene modificato subito. Per un ordine di vendita nasce una bozza modificata; vale quando qualcuno sceglie **Conferma l'ordine**.
4. Oppure scelga **Rimanda indietro** e scriva perché sotto **Il Suo motivo**. L’altra azienda lo legge, e il Suo ordine resta com’è.

**Da sapere**

- **Che cosa dice la scheda.** I due documenti dicono la stessa cosa, una parte attende la risposta dell’altra, oppure i due sono diversi e perché.
- **Quando modifica il Suo.** Confermi l’ordine di vendita modificato come sempre: l’acquirente viene interpellato. Per un ordine di acquisto inviato, veda [Chiedere a un fornitore di modificare un ordine](#chiedere-a-un-fornitore-di-modificare-un-ordine).
- **Annullare e chiudere il resto.** Scelga **Annulla l’ordine** o **Chiudi il resto** come sempre. All’altra azienda viene chiesto di fare altrettanto, e legge il motivo che Lei ha scritto. Se viene chiesto a Lei di annullare, scelga **Annulla anche il mio ordine**. È possibile solo finché nulla è arrivato, è stato consegnato o figura su una fattura; altrimenti l’ordine resta.
- **Nella demo,** con lo sguardo di **Proprietario**, Kessler Conseil chiede di modificare un ordine di acquisto dell’Atelier du Marché, quello il cui numero finisce con 0007: 16 cuscini da meditazione («Meditation cushion») invece di 20, e una settimana più tardi.

**Vedi anche:** [Quando i due documenti sono diversi](#quando-i-due-documenti-sono-diversi) · [Riprendere automaticamente ciò che invia un’azienda collegata](#riprendere-automaticamente-ciò-che-invia-unazienda-collegata) · [Inviato da aziende collegate](#inviato-da-aziende-collegate)

<!-- anchor: user.money.orders.shipment -->
### Quando un fornitore collegato spedisce

**Destinatari:** Amministratore · Proprietario

Un fornitore collegato dichiara in quale giorno spedisce il Suo ordine e che cosa ha già spedito. Lei legge entrambe le cose sul Suo ordine di acquisto. Vale come ricevuto solo ciò che registra Lei.

**Passaggi**

1. Apra l’ordine in [Ordini di acquisto](https://fdittgen-png.github.io/deskilo/#/money/purchase-orders). Sopra le righe stanno il giorno entro cui desidera la merce e il giorno in cui il fornitore dichiara di spedire. Una riga spedita in un altro giorno ha una frase propria.
2. In **In viaggio** legge ogni consegna: il giorno della spedizione, quanto di quale riga, il corriere e il codice di tracciamento. Il simbolo accanto al codice lo copia.
3. Quando la merce è qui, scelga **Registra una consegna**. Il modulo parte dalle quantità in viaggio. Le confronti con quanto è arrivato e corregga ciò che non corrisponde.

**Da sapere**

- **Nulla avviene da solo.** Ciò che il fornitore dichiara non cambia né il Suo ordine né il Suo magazzino.
- **Quando tutto è arrivato.** Le consegne restano sull’ordine, ora in **Quanto è stato spedito**.
- **Merce rispedita.** La consegna con cui è arrivata dice quanto ne è stato rispedito.
- **Merce che ha rifiutato.** Ciò che ha rifiutato e che il fornitore ha ripreso conta una volta sola. Se lo invia di nuovo, è di nuovo aperto nel Suo ordine e, appena parte, lo legge come in viaggio.
- **Quando il fornitore è Lei.** Apra l’ordine in [Ordini clienti](https://fdittgen-png.github.io/deskilo/#/money/orders), scelga **Fissa le date di spedizione** e inserisca ogni consegna con **Consegnare**. **Corriere e codice di tracciamento**, sulla consegna, accoglie il codice appena lo ha. Il cliente collegato legge tutte e tre le cose, e i moduli lo dicono con il suo nome.
- **Nella demo,** con lo sguardo di **Proprietario**, l’ordine di acquisto il cui numero finisce con 0009 ha in viaggio tre rulli in schiuma su cinque («Foam roller»).

**Vedi anche:** [Registrare una consegna](#registrare-una-consegna) · [Consegnare le merci a parte dalla fattura](#consegnare-le-merci-a-parte-dalla-fattura) · [Quando cambia un ordine condiviso](#quando-cambia-un-ordine-condiviso)

<!-- anchor: user.money.orders.wish -->
### Chiedere a un fornitore di modificare un ordine

**Destinatari:** Amministratore · Proprietario

Ha inviato un ordine a un fornitore collegato e Le serve di più, di meno o un’altra data. Il Suo ordine resta com’è finché il fornitore non conferma la modifica.

**Passaggi**

1. Apra l’ordine in [Ordini di acquisto](https://fdittgen-png.github.io/deskilo/#/money/purchase-orders) e scelga **Chiedi una modifica** sulla scheda con il nome del fornitore.
2. Cambi una **Quantità** o la data sotto **Desiderato entro il**, tolga una riga con **Rimuovi la riga** o ne aggiunga una con **Aggiungi una riga**. Non indica alcun prezzo: i prezzi vengono dal fornitore.
3. Scelga **Invia a …**. La scheda dice allora che la Sua modifica attende la risposta.

**Da sapere**

- **Quando è accettata.** Il fornitore ha una bozza modificata del suo ordine di vendita. Quando la conferma come Lei ha chiesto, il Suo ordine è modificato. Se conferma qualcosa di diverso, questo attende la Sua risposta.
- **Quando è rifiutata.** La scheda mostra il motivo del fornitore, e il Suo ordine resta com’è.
- **Che cosa non è più possibile.** Una quantità inferiore a ciò che è arrivato o figura su una fattura. Una riga di cui è arrivato qualcosa resta nell’ordine.
- **Un’altra modifica.** Finché una attende, il modulo parte da quella, e ciò che invia allora prende il suo posto.

**Vedi anche:** [Quando cambia un ordine condiviso](#quando-cambia-un-ordine-condiviso) · [Registrare una consegna](#registrare-una-consegna)

<!-- anchor: user.money.orders.differ -->
### Quando i due documenti sono diversi

**Destinatari:** Amministratore · Proprietario

Una modifica è stata rifiutata, oppure uno dei due ordini non ha potuto riceverla. La scheda mostra allora i due documenti e dice che cosa lo impedisce, per esempio merce arrivata o una fattura.

**Passaggi**

1. Apra l’ordine e confronti **Il mio documento** con quello dell’altra azienda.
2. Se è giusto il loro, scelga **Riprendi la loro versione**. Un ordine di acquisto viene modificato subito; per un ordine di vendita nasce una bozza modificata, che qualcuno conferma.
3. Se è giusto il Suo, scelga **Invia la mia versione**. L’altra azienda viene interpellata e risponde.
4. Se uno dei due è annullato, scelga **Annulla anche il mio ordine**, oppure **Chiedi a … di annullare** quando quello annullato è il Suo.

**Da sapere**

- **Se non fa nulla,** i due documenti restano come sono, e la scheda continua a dire che sono diversi.
- **Manca un pulsante.** C’è solo finché il passo è possibile. Concordi il resto con l’altra azienda.
- **Nella demo,** con lo sguardo di **Proprietario**, è l’ordine di acquisto dell’Atelier du Marché il cui numero finisce con 0008: 30 bande elastiche («Exercise band»), ordinate a 6,50 e confermate da Kessler Conseil a 7,20. Ogni parte legge il motivo dato dall’altra.

**Vedi anche:** [Quando cambia un ordine condiviso](#quando-cambia-un-ordine-condiviso) · [Ordini con aziende collegate](#ordini-con-aziende-collegate)

<!-- anchor: user.money.orders.automatic -->
### Riprendere automaticamente ciò che invia un’azienda collegata

**Destinatari:** Amministratore · Proprietario

Accetta comunque gli ordini e le piccole modifiche di un’azienda collegata. Un interruttore nel collegamento lo fa senza che nessuno prema un pulsante, fino al limite che Lei stabilisce.

**Passaggi**

1. Apra il cliente o il fornitore e scelga **Gestire** in **Azienda collegata**.
2. Attivi **Riprendere automaticamente ciò che … invia sugli ordini**. Sotto è scritto da quando è attivo e da chi è stato attivato.
3. Scelga **Fissa il limite** e indichi fino a quale percentuale, fino a quale importo, o entrambi. Senza limite ogni modifica Le viene chiesta.
4. Lo disattivi nello stesso posto quando vuole.

**Da sapere**

- **Chi può attivarlo.** All’inizio è disattivato. Per un cliente Le serve il diritto **Emettere fatture e riconciliare pagamenti**, per un fornitore il diritto **Registrare le fatture dei fornitori**.
- **Che cosa viene ripreso.** Un ordine che arriva diventa la Sua bozza. La modifica di un fornitore entro il limite entra nel Suo ordine di acquisto; quella di un cliente crea una bozza modificata del Suo ordine di vendita. Un annullamento viene seguito. La scheda dice allora **Ripreso automaticamente**, per una modifica con il limite entro cui era.
- **Come si misura il limite.** Sempre rispetto all’ordine come è stato inviato la prima volta, in più e in meno: così molte piccole modifiche non si sommano senza essere viste. La percentuale vale per il totale e per quantità e prezzo di ogni riga. L’importo vale per il totale e, riga per riga, per quanto un nuovo prezzo e una nuova quantità costano in più o in meno. Un prezzo più alto con una quantità minore si vede quindi anche se il totale resta uguale.
- **Che cosa aspetta Lei.** Un preventivo, sempre; e nulla viene confermato automaticamente. Una modifica oltre il limite aspetta, e la scheda dice perché. Un’altra valuta, un altro articolo, un’altra variante o unità, e una riga aggiunta o tolta aspettano sempre. Aspetta anche ciò che non si può riprendere, per esempio una modifica di merce che figura su una fattura, e aspetta tutto quando la persona che l’ha attivato non c’è più o ha perso il diritto.
- **Attivato prima che esistesse il limite.** Il limite parte allora da 0 %, e le modifiche Le vengono chieste. Un avviso nel collegamento lo dice finché Lei non sceglie **Ho capito** o stabilisce un limite.
- **Quando termina.** Termina con il collegamento.

**Vedi anche:** [Lavorare con un’azienda collegata](#lavorare-con-unazienda-collegata) · [Quando cambia un ordine condiviso](#quando-cambia-un-ordine-condiviso)

<!-- anchor: user.money.lines.service -->
### Scegliere una riga tra i propri servizi

**Destinatari:** Amministratore · Proprietario

In un preventivo e in una fattura senza mese, ogni riga può essere scelta dal catalogo dei servizi invece di essere scritta da zero. Nella riga, aprire **Servizio del catalogo** e sceglierne uno. La riga viene compilata con il nome del servizio (quando la descrizione è vuota o porta ancora il nome del servizio scelto prima), il suo prezzo come prezzo IVA inclusa, la sua aliquota IVA e ciò che fornisce, e ricorda da quale servizio proviene. Scegliere **Nessun servizio (riga libera)** per scrivere una riga con parole proprie: i due tipi possono convivere in uno stesso documento.

**Da sapere**

- Il servizio porta l’unità per cui vale il suo prezzo: quella in cui si vende, altrimenti un giorno per un servizio di 8 ore e un’ora per uno di 60 minuti. Un servizio di qualunque altra durata conta come un pezzo, al prezzo dell’insieme. Un’unità scelta in seguito resta. Quando l’azienda non offre l’unità, la riga conta pezzi e lo dice.
- **Nuovo servizio**, alla fine dell’elenco, crea un servizio dalla riga, per chi può gestire i servizi. Si torna alla riga con il nuovo servizio scelto, e ciò che era stato scritto resta.
- Tutto ciò che il servizio ha compilato resta modificabile nella riga. Nella riga resta ciò che è stato concordato con il cliente.
- Modificare o ritirare poi il servizio dal catalogo non cambia mai un preventivo, una bozza o una fattura già scritti. Un servizio ritirato resta visibile nella riga che lo contiene e non viene più proposto per una riga nuova.
- Gli articoli tenuti in magazzino non sono servizi: si scelgono con **Venduto dalle scorte** nella riga.
- Un servizio che non è tra i servizi attivi viene rifiutato al salvataggio del preventivo o della bozza, e la riga viene indicata.

<!-- anchor: user.money.goods-delivery -->
### Consegnare le merci a parte dalla fattura

**Destinatari:** Amministratore · Proprietario

Fatturate le merci ora e le consegnate più tardi, in una volta o in parti, oppure le consegnate su un preventivo accettato prima di fatturarlo.

Con **Consegne di merci** attive (sotto il magazzino), emettere una fattura non scarica nulla dal magazzino: ogni riga di merce mantiene la sua quantità **Da consegnare**. La fattura emessa e il preventivo accettato elencano le loro righe di merce con ciò che resta di ciascuna, e chi emette fatture preme **Consegnare**, inserisce ciò che parte ora su ogni riga e conferma. Una riga non prende più di quanto resta; una quantità zero semplicemente non viene consegnata. Le merci escono dal magazzino con la consegna, come prima le scaricava la fattura, e le consegne sono elencate sotto le righe. Le merci consegnate su un preventivo contano quando il preventivo diventa la sua fattura, che allora non scarica più nulla. Stornare una riga riporta solo ciò che è stato consegnato. Quando annulla la fattura, dice per ogni riga consegnata se la sua merce è tornata: veda [La merce di una fattura annullata](#la-merce-di-una-fattura-annullata).

Alcuni clienti vogliono un proprio codice su ogni unità che ricevono. Lo si attiva nel codice del cliente per l’articolo: nella pagina dell’articolo sotto **Codici dei clienti** o nella scheda del cliente sotto **Codici propri**, apra il codice, attivi **Codice preferito** e poi **Un codice su ogni unità**. Alla consegna, sotto una riga simile stanno allora **Codice di ogni unità** e quanti ce ne sono già, per esempio 2 di 3: scansioni o digiti un codice e prema Invio, poi il successivo, oppure incolli un elenco intero. I codici sono la numerazione del cliente e non vengono cercati fra i Suoi; ciascuno sta una sola volta in una consegna, e ne servono tanti quante sono le unità che escono. Poi la riga nell’elenco delle **Consegne** dice, per esempio, 3 codici; li apra per copiarli insieme o scelga **Stampare etichette**: un’etichetta per unità con il nome dell’articolo e il codice come codice a barre, nei formati di etichetta che già usa, senza prezzo. Un codice che non entra in alcun codice a barre viene stampato come testo, e la finestra lo dice prima. Nella demo, Atelier Lumi vuole un codice su ogni tazza.

Ogni consegna stampa il suo **Documento di trasporto**: il cliente nella finestra, il giorno in cui le merci sono partite, la fattura o il preventivo su cui sono state vendute, ogni riga con ciò che questa consegna ha preso e ciò che ne resta, e nessun prezzo. Sotto la riga stanno un lotto con il suo giorno di scadenza e un pezzo con il suo codice; l’elenco delle **Consegne** mostra lo stesso. Nella demo, l'attività di riferimento ha fatturato venti tazze e ne ha consegnate dodici: otto restano da consegnare. Il documento di trasporto di un ordine cliente riporta anche il codice che il Suo cliente dà a un articolo: veda [Codici dei clienti](#codici-dei-clienti).

<!-- anchor: user.money.engagements -->
### Servizi in corso

**Destinatari:** Amministratore · Proprietario

Aprite **Vendite e incassi** e poi **Servizi in corso**. Qui seguite ogni servizio che vi è stato ordinato, dall'ordine al lavoro concluso.

Aprite l'avanzamento di una riga di un preventivo accettato con **Seguire questo servizio** sul preventivo, oppure scegliete **Nuovo servizio** per concordarne uno direttamente, prima di qualsiasi preventivo o fattura: il cliente, ciò che è ordinato e in che quantità. Un servizio è **Ordinato**, poi **Avviato**, poi **Concluso**; prima che sia concluso potete **Annullare il servizio**, indicando il motivo. Ogni passaggio resta nella sua cronologia.

Il preventivo, la fattura e i pagamenti restano esattamente come sono: il servizio mostra le fatture su cui è fatturato, quanto è stato pagato ed eventuali correzioni, ma seguire il lavoro non fattura, non incassa e non cambia nulla. Esiste un solo servizio per riga ordinata, comunque lo raggiungiate: dal preventivo o dalla fattura che l'ha fatturato.

Un servizio impegnato direttamente si fattura dalla sua pagina. **Fatturarlo** apre una nuova fattura con il cliente e la riga del servizio già scritti: indica il prezzo, controllala e **Emettere la fattura**; la riga emessa viene collegata al servizio, che si riapre con la fattura sotto **Fatturato su**. Se l'hai fatturato in altro modo, **Collega una fattura** elenca le righe delle fatture emesse a quel cliente: scegli quella che l'ha fatturato. Una riga già collegata a un altro servizio, o quella di un altro cliente, viene rifiutata e nulla viene collegato.

Se un passaggio viene rifiutato perché il servizio è cambiato nel frattempo, viene riletto e riprovate; se non è arrivata risposta, la stessa richiesta viene reinviata e il server la soddisfa una volta sola.

<!-- anchor: user.money.from-file -->
### Importare dati da un file

**Destinatari:** Proprietario · Amministratore con il permesso

Viene da un altro programma e vuole avere qui i Suoi clienti, i Suoi fornitori e le Sue merci senza scriverli uno a uno.

<p><img src="images/user-money-from-file.it.b4b5360e5.jpg" width="280"></p>

**Passaggi**

1. Apra **Dati anagrafici** e tocchi [Importare dati da un file](https://fdittgen-png.github.io/deskilo/#/settings/master-data/files).
2. Sulla scheda di ciò che importa, tocchi **Scarica il modello**.
3. Scriva una riga per ogni voce e salvi la tabella come cartella di Excel (.xlsx) o come CSV.
4. Sulla stessa scheda, tocchi **Scegli un file** e prenda la Sua tabella.
5. Tocchi il pulsante che dice quante righe sono state lette, per esempio **Controlla 8 righe**.
6. Legga il risultato: che cosa si può importare, che cosa c’è già e quali righe sono rifiutate. Non è stato ancora scritto nulla.
7. Tocchi il pulsante che dice quante voci si importano, per esempio **Importa 6 clienti** o **Metti 5 articoli in magazzino**.

<p><img src="images/user-money-from-file-checked.it.b4b5360e5.jpg" width="280"></p>

<p><img src="images/user-money-from-file-checked--wide.it.b4b5360e5.jpg" width="560"></p>

**L’ordine.** La pagina mostra quattro tipi di dati nell’ordine in cui si importano: **Clienti**, **Fornitori**, **Articoli**, **Giacenze iniziali**. Gli articoli vengono prima delle giacenze, perché una riga di giacenza indica il suo articolo con il numero nel vecchio sistema.

**Il modello.** La prima riga dà il nome alle colonne; la lasci com’è. Le due righe seguenti cominciano con # e non vengono lette: i titoli nella Sua lingua e un esempio. Scriva le Sue righe sotto di esse.

**Le righe rifiutate.** Ognuna dice perché, per esempio perché manca un nome o perché un numero compare due volte. Le altre righe si possono importare senza di essa. **Salva le righe rifiutate** Le dà una tabella con queste sole righe, ognuna con la sua riga nel file e il motivo. Le corregga in quella tabella e la importi come ogni altra.

**Chi è già qui.** Una riga su qualcuno che la Sua attività conosce lo dice con le parole dei moduli, con chi è e a che titolo: **Probabilmente la stessa persona o azienda**, **Potrebbe essere la stessa persona o azienda**, oppure solo il nome in una riga piccola. La tocchi per aprire la scheda che c’è già e scelga **Con una nota** per vedere solo queste righe. La nota non unisce e non rifiuta nulla: la riga viene importata se Lei non la toglie dal file. Vedi [Chi è già qui](#chi-è-già-qui).

**Articoli senza prezzo.** Una riga con il prezzo vuoto viene importata come articolo non in vendita. Il risultato dice quanti sono e nomina i primi. Scriva 0 per ciò che è gratuito. Per vendere più tardi un articolo del genere, lo apra, scelga **Modifica l’articolo** e attivi **Vendo questo articolo**: il modulo chiede il prezzo.

**Numeri vecchi e nuovi.** Quando clienti, fornitori o articoli sono stati importati, **Salva i numeri vecchi e nuovi** Le dà una tabella con il numero nel vecchio sistema accanto al numero attuale. Per un articolo è il codice a barre.

**Annullare l’importazione di un file.** Apra il file sotto **File importati finora** e scelga **Altro** → **Annulla l’importazione di questo file**. L’app chiede **Annullare l’importazione di questo file?** e dice che cosa succede. Scelga **Annulla l’importazione** o **Lasciare com’è**. Clienti e fornitori passano in archivio, gli articoli vengono disattivati e le quantità escono di nuovo dal magazzino con un movimento proprio. Nulla viene eliminato, e lo stesso file si può importare di nuovo. Finché una delle voci è in uso, per esempio un cliente che ha una fattura, l’importazione non viene annullata, e la pagina elenca che cosa lo impedisce.

**Da sapere**

- Vede le schede di ciò che può creare anche a mano: i clienti con **Gestire i clienti fatturati**, i fornitori con **Registrare le fatture dei fornitori**, gli articoli con **Movimentare la merce in entrata e in uscita**, le giacenze iniziali con questo diritto e **Approvare le rettifiche di magazzino**.
- Membri, prenotazioni, fatture e listini prezzi non si importano da un file, e le colonne sono quelle del modello.
- Un file ha di solito al massimo 10.000 righe; divida un file più lungo. Il contenuto delle righe resta di solito 30 giorni sul server; poi restano solo il numero nel vecchio sistema, il risultato e la voce creata. Chi ha **Modificare le impostazioni dello spazio** cambia entrambi in [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=business): **Righe di un file da un altro sistema** e **Giorni in cui si conservano i valori di un tale file**.
- Se la connessione si interrompe, nulla va perso: **Continua** riprende da dove si era fermato, e nulla viene importato due volte.

> **Consiglio** Nella Demo, **Prendere un esempio** su ogni scheda porta una tabella già compilata.

**Vedi anche:** [Dati anagrafici](#dati-anagrafici) · [Magazzino](#magazzino)

<!-- anchor: user.money.stock -->
### Magazzino

**Destinatari:** Amministratore · Proprietario

Aprite **Magazzino** nel menu, subito sotto **Acquisti e fornitori**. Tutto ciò che riguarda articoli e giacenze si raggiunge lì, e solo lì si imposta. Le sue pagine di ogni giorno stanno direttamente sotto il suo nome; **Report** riunisce il valore del magazzino e il rapporto di scadenza, e **Configurazione** le ubicazioni, le unità di movimentazione, i gruppi di articoli e le impostazioni del magazzino.

- **Magazzino** mostra ciò che è disponibile per articolo, variante, lotto e ubicazione, con la quantità esatta. La pagina ha due schede, **Disponibile** e **Movimenti**. **Movimenti** è il registro di ogni movimento; ne apra uno per vedere cosa si è mosso, come memorizzato e come inserito.
- **Trasferimenti** mostra la merce in viaggio tra due sedi; da qui si sposta la merce, si riceve ciò che è arrivato e si preleva merce.
- **Articoli** è il registro degli articoli: le impostazioni di magazzino di ciascuno, le sue varianti e i suoi articoli del fornitore.
- **Ubicazioni** raccoglie i siti, le zone, gli scaffali e i contenitori con i loro indirizzi.
- **Impostazioni del magazzino** tiene ogni parametro del magazzino in una pagina: le funzioni del magazzino con i loro interruttori e le regole del magazzino. Un'impostazione del magazzino trovata altrove rimanda qui. Ogni regola la cambia chi ha il suo diritto (la maggior parte **Modificare le impostazioni dello spazio**, le regole di conteggio e di scadenza **Movimentare la merce in entrata e in uscita**); una regola che non può cambiare mostra il suo valore e dice quale diritto la cambia.

**Quando non c’è ancora nulla in magazzino.** Senza una posizione o senza un articolo, la pagina **Magazzino** offre **Aggiungi la sua prima posizione** e **Aggiungi il suo primo articolo**. Con entrambi dice *Non c’è ancora nulla in magazzino.* e offre due modi per cominciare: **Inserire ciò che c’è sui Suoi scaffali**, per la merce che ha già, e **Nuovo ordine di acquisto**, per ordinarne a un fornitore. Ogni pulsante compare solo se il Suo ruolo lo consente, e l’ordine solo dove *Ordinare ai fornitori* è attivo. La scheda **Movimenti**, vuota, dice *Qui comparirà ogni consegna, trasferimento, vendita e correzione della sua merce.*

**Ciò che c’è sui Suoi scaffali il primo giorno.** **Inserire ciò che c’è sui Suoi scaffali** mostra ogni articolo che non si è mai mosso, una riga per ciascuno. Inserisca la posizione, quanti ce ne sono e quanto è costata un’unità, IVA esclusa. Lasci vuoto il costo se nessuno lo conosce: la merce è comunque in magazzino, e il valore del magazzino la nomina sotto *Costo ignoto*. Un articolo tenuto per lotti, per data di scadenza o con un tag su ogni pezzo lo chiede nella sua riga, e ogni variante ha una riga propria. **Confermare** registra ciò che ha inserito; una riga che non può essere registrata resta e dice perché. Un articolo aggiunto più tardi offre **Giacenza iniziale** in **Articoli** finché non si è mai mosso.

<p><img src="images/user-stock-opening.it.b4cc9279a.jpg" width="280"></p>

Inserire la giacenza iniziale richiede due diritti, **Movimentare la merce in entrata e in uscita** e **Approvare le rettifiche di magazzino**. Con il solo primo, il pulsante apre un nuovo conteggio di magazzino, dove *Conteggi di magazzino* è attivo: scelga l’articolo e la posizione, scriva quanto c’è e lo registri. Una volta applicato il conteggio, la merce è in magazzino. Un conteggio non chiede quanto è costata, e un articolo tenuto per lotti o con varianti entra invece con una consegna.

**Spostare merce.** In **Trasferimenti**, **Spostare merce** porta un articolo da un luogo a un altro. Due luoghi della stessa sede spostano la merce subito; luoghi di sedi diverse la caricano «in viaggio», dove resta, visibile in **Trasferimenti**, finché l'altra sede non la riceve. **Ricevere** su un carico ne prende tutto o una parte su un luogo della sede di destinazione; ciò che si lascia da parte resta in viaggio. Una quantità è esatta come la si digita, e una richiesta di più di quanto disponibile viene rifiutata per intero: nulla si sposta.

**Prelevare merce.** Quando la funzione *Prelevare merce* è attiva e il vostro ruolo può muovere le giacenze, **Prelevare merce** registra ciò che l'attività ha consumato o perso, e che esce definitivamente dalle giacenze. Una perdita dice perché: scegliete la causa — scaduta, danneggiata, deteriorata, mancante o altro — e aggiungete una nota se volete; una perdita senza causa non viene registrata. La causa e la nota sono mostrate con il movimento.

Una vendita che non si può confermare perché il magazzino principale contiene meno del richiesto indica ciò che il magazzino contiene e propone **Aprire il magazzino** per quell'articolo.

Una voce compare solo quando la sua funzione è attiva e il vostro ruolo consente la sua pagina: chi può solo guardare vede le pagine, non le impostazioni. Gli acquisti tengono ciò che si compra; le vendite, ciò che si vende.

<!-- anchor: user.money.stock.places -->
### Ubicazioni e indirizzi

**Destinatari:** Amministratore · Proprietario

Lei vuole indicare dove si tiene ogni cosa, perché ricevimento, conteggio e prelievo sappiano dove andare.

Apra **Magazzino → Configurazione → Ubicazioni**. Un’ubicazione ha un livello: **Sede** (una filiale o un deposito centrale), **Zona** (area di vendita, retro, cortile), **Corsia**, **Campata** e **Scaffale** o **Cassetto**. Un’ubicazione sta solo sotto il livello immediatamente superiore: una zona sotto una sede, una corsia sotto una zona, una campata sotto una corsia, uno scaffale sotto una campata. Un banco, una cucina, un veicolo, una macchina o uno slot si colloca ovunque. Un magazzino creato prima dei livelli conta come sede.

Ogni ubicazione ha un **indirizzo**, scritto con i codici dei suoi livelli superiori: `MAIN-SALES-A03-B02-S4` è il negozio principale, l’area di vendita, la corsia 3, la campata 2, lo scaffale 4. Il codice di un’ubicazione deve solo differire da quelli accanto sotto lo stesso livello superiore, quindi ogni campata può avere il proprio scaffale `S4`. Se rinomina un’ubicazione, gli indirizzi sotto di esso lo seguono. Digiti una parte di un indirizzo, un nome o un codice a barre nella ricerca per trovare un’ubicazione. Un’ubicazione si legge con il suo indirizzo ovunque compaia: nel magazzino, nei movimenti, nel percorso di un trasferimento e nelle ubicazioni che un movimento propone. **Stampa le etichette** crea un PDF delle ubicazioni mostrate, un’etichetta ciascuna: l’indirizzo in grande, il nome sotto e un codice a barre (quello dell’ubicazione, altrimenti il suo indirizzo) che una scansione ritrova.

**Dove si trova** indica in quale parte dell’edificio è un’ubicazione: un piano, una sala o un tavolo della sua pianta, per esempio l’armadio dello studio. Un’ubicazione che non è dentro un’altra può trovarsi anche in una sede intera. Un’ubicazione dentro un’altra si trova dove si trova quella, finché non ne sceglie una per lei. Se un luogo della pianta ha lo stesso nome, il modulo lo propone e basta un tocco. L’elenco mostra dove si trova ogni ubicazione. Questo non sposta merce e non dà diritti a nessuno. A un’azienda senza pianta non viene chiesto.

**Da sapere**
- Una sede indica se **riceve dai fornitori**; disattivato, la merce vi arriva solo per trasferimento da un’altra sede.
- Un’ubicazione sotto una sede è **prelievo** (area di vendita) o **riserva** (scorta); è un’indicazione, mai una quantità.
- Il carattere tra i livelli è l’impostazione dell’azienda **Separatore nell’indirizzo di un’ubicazione** (trattino, punto, barra o due punti); cambia solo come si scrive l’indirizzo. Si imposta in **Impostazioni del magazzino**.

<!-- anchor: user.money.stock.reorder -->
### Riordino: cosa è basso e cosa ordinare

**Destinatari:** Amministratore · Proprietario

Lei vuole vedere cosa sta per finire e ordinarlo senza scorrere gli scaffali.

Quando un articolo scende al suo punto di riordino, chi può gestire il magazzino o gli acquisti riceve **un avviso** nella posta in arrivo (sotto Denaro): l’articolo, la sede, la disponibilità e il punto. Viene dato una sola volta finché la scorta resta bassa, e lo dice quando la scorta risale sopra il punto. Toccandolo si apre questa pagina.

Apra **Magazzino → Riordino** (la funzione *Punti di riordino* deve essere attiva). La pagina ha due elenchi.

- **Scorta bassa** elenca ogni articolo o variante al suo punto di riordino o sotto, o che lo sarà una volta contati i suoi ordini, per sede. Sotto stanno tre cifre: ciò che è **disponibile**, ciò che è **in ordine** (inviato a un fornitore e non ancora consegnato) e ciò che è **promesso** (da consegnare sugli ordini dei clienti). Ciò che è in bozze d’ordine è detto a parte. Quando un articolo ha un punto di riordino in più sedi, in ordine e promesso valgono per tutti i luoghi insieme e la proposta non li conta. Una riga d’ordine in un’unità senza conversione verso quella dell’articolo non è contata, e la pagina lo dice. La lista viene letta dal registro del magazzino, esatta, nell’unità dell’articolo; un articolo senza punto di riordino non compare mai. Un’ubicazione in transito non conta come giacenza.
- **Cosa ordinare** raggruppa ciò che è basso per fornitore il cui articolo è indicato come **preferito**, nell’unità d’acquisto di quell’articolo, arrotondata a unità intere. Un articolo senza articolo del fornitore preferito compare sotto **Nessun fornitore scelto**: ne indichi uno negli articoli del fornitore dell’articolo. Un articolo basso che un ordine inviato copre già indica **In arrivo** al posto del pulsante.

**Crea bozza d’ordine** crea una bozza d’ordine d’acquisto da un gruppo. Prende il prezzo, la descrizione, il minimo e il multiplo d’ordine dell’articolo del fornitore, e attende la merce dopo il tempo di consegna più lungo. Una riga il cui articolo non ha un prezzo nella valuta dell’ordine resta a 0: la pagina dice quante righe hanno bisogno di un prezzo, e **Apri la bozza d'ordine** porta lì. È solo una bozza: nulla viene ordinato o inviato finché non la conferma negli ordini d’acquisto. Serve il diritto di gestire gli acquisti; chiedere due volte la stessa bozza la crea una sola volta. Se l’ordine è per il progetto di un cliente, lo scelga sotto **Progetto** nella bozza: l’ordine e la sua fattura compaiono allora sulla [pagina del progetto](#seguire-un-progetto-cliente).

**Quando il resto di una consegna non arriva più.** Apra l'ordine d'acquisto di cui è arrivata una parte e scelga **Chiudi il resto**, con il motivo. L'ordine dice allora **Chiuso · 6 di 8 ricevuti**, e il magazzino non attende più i beni mancanti. Non vi si può ricevere altro: ciò che arriva ancora si ordina di nuovo.

I **punti di riordino** (sotto le due liste) rendono basso un articolo. Ognuno mostra l’articolo, la sede, il livello e che cosa ordinare allora: una quantità, *fino a* un livello, o niente (segnala soltanto). Chi può gestire il magazzino ne aggiunge uno con **Aggiungi un punto di riordino** o ne apre uno per modificarlo. Il livello e la quantità sono numeri esatti (la virgola decimale va bene); un livello fino a cui ordinare deve essere sopra il punto, un punto indica una quantità o un livello, non entrambi, e un articolo ha un punto per sede (e variante). L’articolo, la variante e la sede di un punto non si cambiano dopo: ne crei un altro. Un punto disattivato viene conservato e non segnala nulla.
<!-- anchor: user.money.stock.registry -->
### Il registro degli articoli

**Destinatari:** Amministratore · Proprietario

Lei vuole un’unica lista che dica, per ogni articolo e variante, che cos’è, quanto costa e a quanto si vende, dove va e quanto ce n’è.

Apra **Magazzino → Articoli**. Ogni articolo mostra il suo nome, il suo prezzo, ciò che è disponibile e la sua ubicazione abituale, e un contrassegno quando all’articolo manca qualcosa: *Scorta bassa* o *Senza prezzo*. Su un telefono ogni articolo è una scheda; su un tablet tenuto in orizzontale o su un computer gli articoli formano una tabella con le colonne **Nome**, **Prezzo IVA inclusa**, **IVA**, **Disponibile**, **Ubicazione abituale**, **Gruppo** e **Stato**, ordinata con un clic su **Nome**, **Prezzo IVA inclusa** o **Disponibile**. Un’attività che non applica l’IVA vede **Prezzo** e nessuna colonna **IVA**. Un solo clic su un articolo lo apre, per vedere e modificare tutto ([La pagina di un articolo](#la-pagina-di-un-articolo)); può anche agire dalla lista ([Agire su un articolo dalla lista](#agire-su-un-articolo-dalla-lista)).

- **Filtri** per un’ubicazione per vedere ciò che vi è sistemato e nelle ubicazioni sottostanti, oppure scelga il chip *Senza ubicazione abituale* per vedere ciò che non ne ha. Il chip compare solo finché ha più di una posizione, come il *Nessuna ubicazione abituale* in grigio su un articolo: non è un avviso.
- **Non in vendita e gratuito.** Un articolo che Lei non vende mostra **Non in vendita** al posto di un prezzo. Il chip *Gratuito* tiene gli articoli attivi che vende al prezzo di 0; *Tutti gli articoli* riporta gli altri.
- **Cerchi** per nome, codice a barre o indirizzo. Digitare o scansionare un codice a barre nella ricerca e confermare apre quell’articolo.
- Le liste lunghe si caricano a pagine: scelga *Mostra altri*.
- Finché non c’è alcun articolo, la pagina dice *Nessun articolo per ora. Aggiunga ciò che vende o tiene in magazzino.* e offre **Aggiungi un articolo**.
- L’ultimo costo noto compare sulla pagina dell’articolo solo se il suo ruolo può vedere le finanze o gestire gli acquisti; altrimenti dice *costo non mostrato*. Un costo che nessuna consegna ha ancora dato resta *costo sconosciuto*, mai zero.

<!-- anchor: user.money.stock.actions -->
### Agire su un articolo dalla lista

**Destinatari:** Amministratore · Proprietario

Lei vuole cambiare una cosa di un articolo — il prezzo, l’ubicazione, il gruppo — senza aprirne la pagina.

- **Su un telefono**, ogni scheda termina con una fila di chip, ciascuno un’icona e una parola: **Modifica** (nome, prezzo e IVA), **Ubicazione**, **Gruppo**, **Tag**, **Varianti** e **Fornitori**. Faccia scorrere la fila di lato quando non ci sta. Un chip apre lo stesso editor della pagina dell’articolo; tocchi la scheda stessa per aprire la pagina.
- **Su un tablet tenuto in orizzontale o su un computer**, spunti la casella all’inizio di una riga. La barra sopra la tabella nomina allora l’articolo e offre **Modifica l’articolo**, **Ubicazione**, **Gruppo**, **Tag**, **Varianti**, **Articoli del fornitore** e **Apri**. La casella sceglie soltanto l’articolo per la barra; un clic in qualsiasi altro punto della riga apre l’articolo accanto alla lista. Le frecce scorrono le righe, Spazio ne spunta una e Invio la apre; **Annulla la selezione** toglie la spunta. Le stesse azioni sono nel menu di ogni riga: faccia clic sui suoi tre puntini, o con il tasto destro sulla riga.
- Senza nulla di spuntato, la barra dice *Spunti un articolo per agire su di esso* e offre **Aggiungi un articolo**. La ricerca, l’ubicazione e *Senza ubicazione abituale* stanno alla sua sinistra.

**Da sapere**

- Viene offerto solo ciò che il Suo ruolo consente: su un telefono e nel menu di una riga le altre azioni non compaiono, quindi chi può solo vedere il magazzino non ne ha nessuna; nella barra, su un computer, sono in grigio. **Modifica l’articolo** richiede il diritto di gestire i servizi o quello di gestire il magazzino, il resto quello di gestire il magazzino.
- Dopo un salvataggio la lista rilegge l’articolo: la riga resta spuntata e mostra i nuovi valori.
- **Gruppo** e **Tag** compaiono dove l’attività usa i gruppi di articoli e i tag.

**Vedi anche:** [Il registro degli articoli](#il-registro-degli-articoli) · [La pagina di un articolo](#la-pagina-di-un-articolo)

<!-- anchor: user.money.stock.item -->
### La pagina di un articolo

**Destinatari:** Amministratore · Proprietario

Lei vuole tutto ciò che riguarda un articolo in un solo posto, e modificare ogni parte dove la legge.

Su un telefono, tocchi la scheda di un articolo in **Magazzino → Articoli**: si apre come una pagina a sé. Su un tablet tenuto in orizzontale o su un computer, faccia clic sulla sua riga o prema Invio su di essa: si apre accanto alla lista, che conserva la sua ricerca, i suoi filtri e la spunta. L’indirizzo nomina l’articolo aperto: un collegamento o un ricaricamento apre lo stesso, e tornare indietro lo chiude. Ogni parte della pagina ha la sua azione, che porta il nome di ciò che modifica:

- **Panoramica**: il prezzo, l’IVA, l’unità, il codice a barre e l’ultimo costo noto. **Modifica l’articolo** apre [il modulo con lo stesso nome](#nuovo-articolo-e-modifica-larticolo).
- **Una scheda per ogni uso**: **Vendo questo articolo**, **Acquisto questo articolo**, **Lo tengo a magazzino**, **Ha lotti o una data di scadenza** e **In scatole o confezioni**. Ognuna mostra ciò che è salvato: il prezzo e l’unità di vendita, l’unità di acquisto, l’ubicazione abituale e il punto di riordino, ogni confezione con il suo prezzo e il suo codice. Un uso che l’articolo non ha dice **No**. Sotto un valore che il gruppo propone sta **Dal gruppo Bevande** o **Valore proprio**. **Modifica** apre [il modulo dell’articolo](#nuovo-articolo-e-modifica-larticolo) in quel punto.
- **Magazzino**: ciò che è disponibile e l’ubicazione abituale, dell’articolo o di ogni variante, e **Dove si trova**: le prime ubicazioni che lo contengono (**Tutte le ubicazioni** le mostra tutte). **Modifica l’ubicazione abituale** dice dove va l’articolo: la sua corsia, scaffale o cassetto. È un’indicazione per sistemare, contare e prelevare: la merce può stare altrove e cambiarla non sposta nulla. Per un articolo si apre il modulo, per una sola taglia una piccola scheda.
- **Gruppo e tag**, dove l’attività li usa: il gruppo dell’articolo. **Modifica il gruppo** apre il modulo in quel punto; **Etichetta e valori del gruppo** mostra che cos’altro dà il gruppo e da quando, come l’etichetta e il suo formato; **Modifica i tag** associa o ritira i suoi tag.
- **In taglie o colori**: le taglie e i colori in vendita, con i loro prezzi. **Modifica** ne aggiunge o li cambia.
- **Fatto di**, dove l’azienda lo usa: i componenti di un piatto o di un kit, e quanti se ne possono ancora fare. **Modifica** apre il modulo in quel punto, e **Modifica i componenti** sotto una taglia cambia quelli di quella taglia. Legga [Di cosa è fatto un articolo](#di-cosa-è-fatto-un-articolo).
- **Articoli del fornitore**: gli articoli dei fornitori che indicano questo articolo. **Modifica gli articoli del fornitore** ne associa un altro. Un articolo senza unità propria segue l'unità in cui il gruppo del suo articolo lo acquista; la prima scelta dell'elenco, **Dal gruppo dell'articolo**, riporta al gruppo. **Cosa ordinare** e l'ordine in bozza che ne nasce acquistano in quell'unità, in unità intere. Il prezzo è nella valuta degli ordini a quel fornitore, altrimenti in quella della Sua attività; **Altra valuta** la cambia. L'elenco dice che cosa chiede ciascun fornitore, per esempio **Atelier Plume · AP-204 · 215,00 € per pezzo · 5 giorni**. **Non usare più questo articolo** vale subito, e **Annulla** torna indietro: un articolo così sta sotto **Non più usati**, non propone né prezzo né ordine, e **Usare di nuovo questo articolo** lo riporta in uso.

**Da sapere**

- **Modifica l’articolo** richiede il diritto di gestire i servizi o quello di gestire il magazzino; ogni altra azione quello di gestire il magazzino. Chi può solo vedere il magazzino legge la panoramica, il magazzino e le varianti, senza alcuna azione.
- **Unità di vendita** e **Unità di acquisto**, nell'editor dell'articolo, sono le unità in cui parte una riga. Lasciate vuote, seguono il gruppo dell'articolo in tempo reale: il campo indica *Gruppo: <unità>*. Quella scelta è dell'articolo, e **Usi quella del gruppo** la restituisce. L'unità di giacenza è fissa quando la giacenza si è già mossa in essa.
- I contrassegni in cima alla pagina dicono che cosa manca ancora all’articolo.
- Dopo un salvataggio la pagina mostra subito il nuovo valore, e così la lista.

**Vedi anche:** [Il registro degli articoli](#il-registro-degli-articoli) · [Gruppi di articoli](#gruppi-di-articoli)

<!-- anchor: user.money.stock.composition -->
### Di cosa è fatto un articolo

**Destinatari:** Amministratore · Proprietario

Vende qualcosa che prepara da sé, un piatto o una confezione regalo, e vuole sapere quanti ne può ancora fare con la giacenza.

Apra l’articolo in **Magazzino → Articoli** (serve la funzione *Di cosa è fatto un articolo*). La scheda **Fatto di** elenca i suoi componenti.

1. Scelga **Modifica i componenti** e il primo **Componente**. Indichi la **Quantità** che entra in una unità dell’articolo, la sua **Unità** e lo **Scarto (%)**.
2. **Aggiungi un componente** aggiunge il successivo, **Rimuovi questo componente** ne toglie uno.
3. Salvi. La scheda mostra i componenti e, per esempio, **Basta per 14**.

- **Quantità e unità.** Può usare ogni unità da cui il componente si converte, per esempio i grammi di una farina tenuta in chili.
- **Lo scarto** è ciò che si perde per strada. Si aggiunge alla quantità: 0,25 kg con il 2 % di scarto richiedono 0,255 kg.
- **Basta per** è calcolato su ciò che si trova nelle sue posizioni, scarto compreso. Decide il componente che finisce per primo. Legge questo numero solo chi può vedere il magazzino. Quando un’unità non è più convertibile, la scheda lo dice invece di mostrare un numero.
- **Varianti.** Una variante senza componenti propri è fatta **Come per tutto l’articolo**. **Modifica i componenti** sotto la variante le dà i suoi.
- **Articoli fatti di articoli.** Un componente può essere a sua volta composto: gli articoli possono essere annidati fino a cinque livelli, e ogni componente sta una sola volta in una lista.
- **Nessuna giacenza propria.** Un articolo composto non è tenuto in giacenza. Finché ce n’è, il modulo rifiuta i componenti e dice quanta ce n’è: la esaurisca o la scarichi prima. Tolto l’ultimo componente, torna a essere un articolo comune.

**Da sapere**

- Quando vende un articolo simile, i suoi componenti escono dalla giacenza: alla cassa, su una fattura, con una consegna o alla conferma di un addebito. Contano i componenti del giorno della vendita. Ciò che scade prima esce prima.
- Se un componente non basta, non si vende e non si preleva nulla. Il messaggio dice quale componente manca.
- Un reso riporta in giacenza ciò che è uscito con la vendita, anche se nel frattempo ha cambiato i componenti.
- L’articolo in sé non si riceve, non si conta e non si sposta mai. Lo faccia con i suoi componenti.
- I componenti salvati non vengono mai sovrascritti: ogni salvataggio è un nuovo elenco, che vale dal suo giorno.
- Cambiare i componenti richiede il diritto di gestire i servizi o quello di gestire il magazzino. Chi può solo vedere il magazzino legge la scheda, senza il pulsante.
- Se nel frattempo qualcun altro ha salvato i componenti, quanto ha scritto resta nel modulo. **Rileggi i componenti** mostra i suoi.

**Vedi anche:** [La pagina di un articolo](#la-pagina-di-un-articolo) · [Il registro degli articoli](#il-registro-degli-articoli)

<!-- anchor: user.money.stock.item-form -->
### Nuovo articolo e Modifica l’articolo

**Destinatari:** Amministratore · Proprietario

Lei vuole dire che cos’è un articolo, quanto costa e se lo vende, lo acquista o entrambe le cose.

**Nuovo articolo** e **Modifica l’articolo** sono un unico modulo. Chiede il nome, se Lei vende e acquista l’articolo, il **Prezzo IVA inclusa** con l’**Aliquota IVA** accanto, l’unità in cui l’articolo è **contato**, il codice a barre e la posizione abituale. Sotto il prezzo c’è quanto resta prima dell’IVA, calcolato mentre scrive; un’azienda che non applica l’IVA vede un prezzo e nessuna aliquota. Un nuovo articolo parte dall’aliquota dell’ultimo articolo creato e, se c’è una sola posizione, da quella.

**A che cosa serve l’articolo.** Lo dicono due interruttori; in un nuovo articolo sono entrambi attivi.

- **Vendo questo articolo** lo propone in una fattura, in un preventivo e in un ordine cliente, e alla cassa. Lo disattivi per ciò che consuma Lei: il modulo non chiede allora alcun prezzo e la lista dice **Non in vendita**. Un prezzo precedente resta conservato e ricompare quando lo riattiva.
- **Acquisto questo articolo** lo propone in un ordine di acquisto e in una fattura fornitore.
- Una riga che ha già l’articolo lo mantiene e dice **Non più venduto** o **Non più acquistato**. Nulla di ciò che ha scritto cambia.

**Che cosa ne fa Lei?** Sotto questi campi ogni uso dell’articolo ha un interruttore. L’uso che Lei attiva apre i suoi campi nello stesso modulo.

- **Lo tengo a magazzino**: il suo posto fisso, e quando va riordinato.
- **Ha lotti o una data di scadenza**: per lotto o per data, e la durata.
- **In scatole o confezioni**: ogni confezione con la sua quantità, il suo prezzo e il suo codice.
- **In taglie o colori**: una riga per ogni taglia o colore.
- **Fatto di altri articoli**: che cosa contiene e quanto.

**L’esempio.** Sotto gli usi si trova **Esempio**: che cosa fanno al magazzino e al denaro l’acquisto e la vendita di questo articolo, calcolato da ciò che c’è nel modulo in quel momento. Con un’unità di acquisto ne arrivano due; senza, ne arrivano dieci nell’unità in cui si conta. Poi si vende un pezzo e uno di ogni confezione, al massimo tre confezioni. Ogni riga dice che cosa resta in magazzino e che cosa paga il cliente. Un articolo in taglie mostra l’esempio per una sola taglia. Per un articolo fatto di altri, il blocco elenca che cosa esce dal magazzino quando se ne vende uno. L’esempio non salva nulla e non sposta nulla: lo fa solo **Salva**. Viene ricalcolato mezzo secondo dopo la Sua ultima modifica.

- **Guadagnato IVA esclusa** è ciò che paga il cliente senza IVA, meno ciò che paga Lei. Compare solo quando il prezzo di acquisto è noto, e solo per le persone che possono vedere le finanze. Un’azienda che non applica l’IVA legge **Guadagnato**.
- **Una confezione costa più dei suoi pezzi uno per uno**: controlli il prezzo della confezione.
- **Ci perde denaro**: il prezzo IVA esclusa è sotto il prezzo di acquisto. Anche questo compare solo per le persone che possono vedere le finanze.
- **Non è un numero intero**: la confezione contiene una parte dell’unità in cui conta, per esempio un terzo di rotolo, e il magazzino può mostrare molti decimali.
- **Oggi in offerta**: l’esempio usa il prezzo dell’offerta.

Nessuno di questi avvisi La ferma: può salvare l’articolo lo stesso. Se l’esempio non può essere calcolato, tocchi **Riprova**. Se un campo non si può leggere, il blocco lo nomina.

La cassa vende solo pezzi singoli. Una confezione si vende su una fattura e, se la Sua azienda ha una cassa, la riga della confezione lo dice.

**Il gruppo.** Scelga il **Gruppo** dell’articolo e ciò che dice il gruppo va nei campi: come si distingue la merce, la durata, l’unità, l’aliquota IVA, l’unità di vendita e, per un nuovo articolo, il posto abituale. Se il gruppo non dice nulla, vale il gruppo superiore. Sotto un campo così c’è **Dal gruppo Bevande**. Se cambia il valore, la riga dice **Valore proprio**; **Usa il valore del gruppo** lo riporta indietro. Ciò che ha scritto prima di scegliere il gruppo resta. Ciò che il gruppo dà senza un campo in questo modulo è elencato sotto di esso.

**Salva** salva tutto. Un articolo nuovo con altri usi va in vendita per ultimo. Se una parte è rifiutata, il modulo la nomina e dice che cosa è già salvato; **Salva** riprende da lì. Se Lei chiude il modulo prima, l’articolo resta nell’elenco, non in vendita. Un uso disattivato dice che cosa il salvataggio toglie.

**Il prezzo.** Un articolo che Lei vende ne ha bisogno. Se lo lascia vuoto, il modulo chiede: *Quanto costa? Inserisca 0 se è gratuito.* Con 0 l’articolo è gratuito: la lista, la pagina dell’articolo, la cassa e la Sua pagina pubblica dicono **Gratuito**. Una fattura, un preventivo e una ricevuta mostrano l’importo.

**Un prezzo che il modulo calcola.** Quando il gruppo dell’articolo ha un margine, il modulo chiede **Quanto paga per un pezzo?** e compila il prezzo: ciò che Lei paga, più il margine, arrotondato per eccesso come dice il gruppo. 4,00 € con un margine del 50 % danno 6,00 €. La riga sotto il prezzo dice da dove viene. Se la Sua attività applica l’IVA, inserisca ciò che paga IVA esclusa: il modulo aggiunge l’IVA, 7,20 € al 20 %, perché il Suo prezzo la comprende. Se non la applica, inserisca ciò che paga IVA inclusa, perché non ne recupera nulla. Ciò che inserisce qui serve solo a calcolare il prezzo e non viene salvato. Per un articolo che ha già, il modulo prende il prezzo del Suo fornitore quando ne conosce esattamente uno, altrimenti lo chiede a Lei. Un prezzo inserito da Lei resta, qualunque cosa cambi dopo; **Usa la proposta: 6,00 €** mette l’altro al suo posto. Tutto questo si vede solo con il diritto di gestire i servizi e il diritto di vedere le finanze.

**Quando va riordinato.** Sotto **Lo tengo a magazzino** c’è il **Punto di riordino**: quando ne restano tanti o meno, l’articolo è nella pagina **Riordino**. **Quantità (vuoto: solo segnalare)** dice quanti ordinarne allora. Entrambi valgono per una sede. Se la Sua attività ne ha una sola, i campi sono subito lì; se ne ha più d’una, scelga prima la **Sede**, nessuna è scelta per Lei. Un articolo nuovo prende i due numeri dal suo gruppo, e Lei può inserire i Suoi. Un articolo che ha già mostra ciò che è salvato per ogni sede. Se questa parte non si può salvare, l’articolo è salvato lo stesso: il modulo lo dice, e **Salva** invia solo ciò che manca. Lei vede questi campi se la Sua attività usa i punti di riordino e se ha il diritto di gestire il magazzino.

**Che cosa resta com’è.** Dopo il primo movimento di magazzino non può più cambiare l’unità in cui l’articolo è contato, né il suo tracciamento. Il modulo dice da quando.

**Un codice già in uso.** Se un altro articolo ha già il codice, il modulo nomina quell’articolo. **Apra** lo mostra sopra il Suo modulo, che mantiene ciò che ha scritto.

**Da un ordine di acquisto.** L’elenco **Articolo del catalogo** di una riga termina con **Nuovo articolo**, che apre questo modulo, e **Nuovo servizio**, per ciò che non tiene a magazzino. Il Suo ruolo decide quali vede. Ciò che crea compare subito nella riga. Se nell’elenco manca un articolo, il suo interruttore **Acquisto questo articolo** è disattivato: l’ordine dice sotto le righe quanti articoli non vengono acquistati, e **Articoli** La porta da loro.

- **Altro** mostra la **Descrizione** e l’**Unità di vendita**, che segue l’unità finché Lei non ne sceglie un’altra. Per un articolo esistente, **Categoria, promozione e pagina pubblica** apre il resto sopra il modulo: ciò che ha scritto rimane e viene salvato con il modulo.
- **Se è stata salvata solo una parte**, il modulo resta aperto e indica che cosa è salvato, che cosa no e perché. Salvi di nuovo: viene inviato solo il resto.
- **Se nel frattempo qualcun altro ha modificato l’unità, il codice a barre o un interruttore**, il modulo indica che cosa è salvato ora. Un campo che Lei non ha toccato prende il nuovo valore. Controlli i campi e salvi di nuovo.
- **Se nel frattempo qualcun altro ha modificato il nome, il prezzo, l’aliquota IVA o la descrizione**, nulla viene sovrascritto. Il modulo resta aperto e indica sotto il campo che cosa è salvato ora e che cosa Lei ha visto. **Prendi 4,80 €** mette nel campo il valore salvato, e Lei salva come sempre. **Tieni il mio** salva ciò che ha scritto; il modulo si salva da solo appena nessuna domanda di questo tipo è aperta. Fino ad allora non viene salvato altro del modulo; solo un articolo che toglie dalla vendita ne è tolto subito.
- **Se le aliquote IVA o le posizioni non si possono leggere**, il modulo lo dice e propone **Riprova**.
- **Chi può modificare che cosa.** Nome, prezzo, aliquota e descrizione richiedono il diritto di gestire i servizi, il resto quello di gestire le scorte. Ciò che Lei non può modificare è in grigio, con il diritto necessario.

**Vedi anche:** [La pagina di un articolo](#la-pagina-di-un-articolo) · [Il registro degli articoli](#il-registro-degli-articoli)

<!-- anchor: user.money.stock.groups -->
### Gruppi di articoli

**Destinatari:** Amministratore · Proprietario

Vuole dire una volta ciò che una famiglia di articoli ha in comune — quanto dura, come viene tracciata, ogni quanto viene contata — e che ogni articolo la segua.

Apra **Magazzino → Configurazione → Gruppi di articoli** (serve la funzione *Gruppi di articoli* sotto la gestione del magazzino). Un gruppo ha un nome, sta in alto o dentro un altro gruppo (un solo livello di sottogruppi) e porta le impostazioni che sceglie: **tracciamento**, **durata di conservazione**, **modalità tag**, **unità di magazzino**, **conta ogni n giorni**, **età minima** e **venduto a peso**. Un’impostazione lasciata *Non impostato* non è decisa a questo livello.

- **Un articolo segue il suo gruppo finché non ha un valore proprio.** Vale il valore dell’articolo se ce l’ha, altrimenti quello del suo sottogruppo, altrimenti quello del suo gruppo. Apra un articolo in **Magazzino → Articoli** e scelga **Modifica il gruppo** per spostarlo in un altro gruppo; sotto ogni campo del modulo sta *Dal gruppo Bevande* o *Valore proprio*, e **Usa il valore del gruppo** restituisce un valore proprio. **Etichetta e valori del gruppo**, sulla stessa pagina, mostra ciò per cui il modulo non ha un campo, e da quando il gruppo dà un valore (*Dal gruppo Bevande dal 3 dic.*).
- **Ogni modifica è mostrata in anteprima.** Salvando un gruppo vede prima cosa raggiunge la modifica: *si applica a 1, 1 mantengono il proprio valore, 0 non sono raggiungibili*. Nulla viene applicato finché non salva una seconda volta; ogni modifica intermedia chiede una nuova anteprima. Un articolo che la modifica non può raggiungere (ad esempio un’unità su un articolo che ha già movimenti) viene elencato, e la modifica del gruppo viene salvata per gli altri.
- **Proposte e prezzi.** Un gruppo può proporre a un nuovo articolo un'**unità di acquisto predefinita** con il suo fattore (un numero o una frazione come 1/3), un **punto e una quantità di riordino** e una **zona di giacenza**: vengono copiati in un nuovo articolo come punto di partenza e non raggiungono nessun articolo esistente. L'**aliquota IVA**, il **tipo di operazione**, l'**arrotondamento del prezzo** e il **margine obiettivo sul costo** li mostra e li imposta solo chi può gestire i servizi e vedere le finanze; per tutti gli altri non sono né mostrati né modificati da un salvataggio.
- **Imposta e unità di ricezione.** Un gruppo indica anche l'**IVA alla vendita**, l'**IVA all'acquisto** (ognuna scelta tra le aliquote dell'azienda) e l'**Unità di ricezione delle merci** con il suo fattore. Come le unità del gruppo, sono seguite in diretta: un articolo senza valore proprio legge quello attuale del suo gruppo e lo dice, una modifica del gruppo lo raggiunge subito, e un articolo può prendere il proprio e restituirlo al gruppo. Una nuova riga d'ordine o di fattura per l'articolo parte con quell'aliquota, e una ricezione di merci propone l'unità di ricezione oltre alle unità della riga. Sono mostrate e modificate solo da chi può gestire i servizi e vedere le finanze.
- **Cronologia.** Il foglio del gruppo elenca ogni modifica con quanti articoli ha raggiunto; la riga di origine di un articolo dice da quando.
- Un sottogruppo non può avere sottogruppi; i tag per pezzo richiedono il tracciamento per pezzo; un gruppo ancora usato da articoli non si elimina (li sposti prima). Ciò che è già registrato — fatture, ricezioni, movimenti — non cambia mai.
- Modificare i gruppi richiede il diritto di gestire il magazzino; leggerli, quello di vederlo.
<!-- anchor: user.money.stock.labels -->
### Etichette da scaffale e cartellini prezzo

**Destinatari:** Amministratore · Proprietario

Desidera che gli scaffali mostrino nome, prezzo e codice a barre di ogni articolo, stampati da ciò che DesKilo sa già.

Serve la funzione *Etichette da scaffale e cartellini prezzo* sotto la gestione del magazzino. Un gruppo di articoli, o un articolo che mantiene il proprio, indica un **formato di etichetta** scelto da un elenco:

- **Etichette da scaffale, A4, 2 × 7** ed **Etichette da scaffale, A4, 3 × 8**: un foglio di etichette, creato come PDF e inviato alla stampa o alla condivisione del sistema.
- **Cartellino prezzo, rotolo da 58 mm** e **Cartellino prezzo, rotolo da 80 mm**: cartellini stampati uno dopo l'altro sulla stampante di cassa di questo dispositivo.

Scelga il formato nella scheda del gruppo (**Formato di etichetta**), o per un articolo in **Etichetta e valori del gruppo** sulla sua pagina (**Formato di etichetta di questo articolo**). Un articolo segue il formato del suo gruppo, a meno che non mantenga il proprio.

Per stampare, apra **Magazzino → Articoli** e scelga **Stampare etichette**. Selezioni gli articoli (o **Tutti quelli mostrati**), imposti le copie di ciascuno (una per impostazione predefinita) e controlli il **Formato di questa stampa**: parte dal formato che ha la maggior parte degli articoli selezionati. **Anteprima** mostra le etichette come verranno stampate — le pagine A4 nella griglia del formato, o i cartellini alla larghezza del rotolo — e **Stampare** le stampa.

- **Cosa riporta un'etichetta.** Il nome dell'articolo; il suo prezzo come lo vende la cassa, nella valuta dell'azienda; quando si vende in un'unità diversa dalla sua unità di magazzino (una bottiglia da 0,75 l), il prezzo per unità di magazzino (per l, kg o pezzo); e il suo codice a barre: il suo GTIN come EAN-13, altrimenti il suo codice come Code 128.
- **Si propone solo ciò che questo dispositivo può stampare.** Senza una stampante di cassa impostata su questo dispositivo i cartellini prezzo non sono proposti; su una stampante da 58 mm solo quello da 58 mm.
- **Articoli di un altro formato.** Gli articoli il cui formato proprio è diverso si stampano in quello scelto per questa stampa, e la finestra indica quanti sono.
- **Formato da scegliere di nuovo.** Un formato di etichetta inserito come testo libero prima che i formati fossero un elenco mantiene il suo formato quando il testo ne indica uno; qualsiasi altro viene cancellato, e il gruppo o l'articolo mostra *Formato da scegliere di nuovo* con il testo che conteneva, finché non si sceglie un formato.
- Stampare etichette richiede il diritto di vedere il magazzino. Con la funzione disattivata non si propone alcun formato e non si stampa nulla; un formato già impostato viene conservato.

<!-- anchor: user.money.stock.scanning -->
### Lavorare con uno scanner

**Destinatari:** Amministratore · Proprietario

Vuole ricevere, spostare e scaricare merce scansionando, senza toccare un campo.

Uno scanner di codici a barre in modalità tastiera (digita il codice e preme Invio) funziona nei fogli di spostamento e di prelievo, nello stoccaggio di una consegna e in **Magazzino → Articoli** e **Magazzino → Configurazione → Posizioni**. Non serve toccare prima un campo. Un campo di testo con il focus mantiene la propria digitazione: ciò che scrive non viene mai scambiato per una scansione.

- **Scansioni la posizione, poi gli articoli.** Un codice di posizione imposta la posizione corrente; resta finché non ne scansiona un’altra ed è mostrata in alto (*Sistemazione in …*). In uno spostamento la prima posizione è l’origine e la seconda la destinazione. Un codice di articolo, variante o confezione indica l’articolo e lo conta: un codice di cartone aggiunge la quantità esatta del cartone (ad esempio 12 pezzi) e un’etichetta di lotto imposta il lotto.
- **Una scansione ripetuta** ne aggiunge una in più oppure, se la sua attività l’ha scelto nelle impostazioni del magazzino (*Scansione ripetuta*), la porta sul campo della quantità.
- **Un codice che non indica nulla** dice *Codice … sconosciuto: aggiungerlo a un articolo?*; chi può gestire il magazzino apre gli articoli e lo assegna a uno. Una posizione che non può ricevere merce, o un articolo non tenuto a magazzino, viene rifiutato a parole e non si compila nulla.
- **Una scansione non invia nulla.** Compila solo il modulo; il pulsante che preme esegue lo stesso comando, con gli stessi diritti, che senza scanner.
- **La fotocamera.** Su un telefono o un tablet, **Scansiona con la fotocamera** (nella barra di scansione di un foglio di merce) apre la fotocamera come scanner: codici a barre dei prodotti (EAN-13, EAN-8, UPC-A/E, Code 128) ed etichette 2D di posizioni e prodotti GS1 (DataMatrix, QR). Ogni codice segue lo stesso percorso di uno scanner che digita, e la fotocamera resta aperta per scansioni ripetute, dicendo quanti codici ha letto e l’ultima riga. Un codice a barre con la cifra di controllo errata *non è stato letto bene*: scansioni di nuovo, non viene inviato nulla. Un’etichetta GS1 imposta l’articolo e, dove l’articolo traccia lotti o scadenza, il lotto e la data di scadenza. Come si conferma una lettura (nulla, una vibrazione, un clic) è un’impostazione del dispositivo in **Magazzino → Configurazione → Impostazioni del magazzino → Scanner**. Se la fotocamera non si avvia, consenta l’accesso alla fotocamera per DesKilo nelle impostazioni del dispositivo; in un browser o su un computer, digiti il codice o usi uno scanner hardware.
- **Impostazioni.** L’uso dello scanner dipende dalla funzione *Scanner* dell’attività, sotto la gestione del magazzino. L’intervallo massimo tra due tasti di una scansione (una persona scrive più lentamente di uno scanner) e ciò che termina un codice (Invio, Tab o entrambi) sono del dispositivo, in **Magazzino → Configurazione → Impostazioni del magazzino → Scanner**.

<!-- anchor: user.money.stock.nfc -->
### Tag con l’NFC del telefono

**Destinatari:** Amministratore · Proprietario

Vuole associare un chip NFC a un articolo o a una posizione e leggere chip mentre lavora, con il telefono che ha già.

Con la funzione *Tag* attiva e un telefono che legge l’NFC, **Modifica i tag** sulla pagina di un articolo e il pulsante dei tag di ogni riga di **Magazzino → Configurazione → Posizioni** leggono un tag, e la barra di scansione di un foglio di merce mostra **Leggi un tag**. Il pulsante manca su un dispositivo senza NFC (un computer, la maggior parte dei tablet, un telefono con l’NFC spento): lì usi uno scanner o un lettore portatile.

- **Associare un tag.** Apra i tag di un articolo o di una posizione, tocchi **Leggi un tag** e avvicini il chip al retro del telefono. Una lettura associa un tag. Rileggere lo stesso chip dice che era già associato qui e non associa nulla di nuovo; un chip associato a qualcos’altro viene rifiutato e dice a cosa. Un proprietario può avere più tag. Il server accetta il codice in maiuscolo o minuscolo, con spazi, due punti o trattini.
- **Ritirare un tag** perso, danneggiato o sostituito: scelga il motivo. Un tag ritirato da poco non può essere associato di nuovo subito (l’attesa è un’impostazione del magazzino) e un tag su un pezzo ancora a magazzino non può essere ritirato.
- **Leggere in un foglio di merce.** Un chip si legge come un codice scansionato: un tag di posizione imposta la posizione corrente, uno di articolo conta l’articolo. Un chip letto due volte in un foglio viene ignorato (*già letto*); un chip che non indica nulla dice *Tag sconosciuto*.
- **Le etichette UHF** non sono leggibili da un telefono. Un articolo che ha solo quelle dice *usi il lettore RFID*.
- Associare richiede il diritto di gestire il magazzino; leggere, quello di vederlo.

<!-- anchor: user.money.till -->
### Cassa

**Destinatari:** Amministratore · Proprietario

Serve clienti al banco e vuole ogni vendita in pochi secondi, numerata e pagata in contanti.

Apra **Cassa** nel menu delle vendite (richiede la funzione scontrini di cassa e il diritto di emettere fatture). Gli articoli sono tasti: un tocco ne registra uno, un secondo tocco ne aggiunge un altro. Tocchi una riga per digitare esattamente la **Quantità venduta**, ad esempio 0,350 per un articolo a peso (una virgola è letta come punto; la quantità deve essere maggiore di zero, con al massimo sei decimali). Il server calcola il prezzo del carrello, imposta inclusa, e la cassa mostra **Totale da pagare**; sul telefono non si calcola nulla.

Prema **Incassare in contanti** e digiti i **Contanti dati** (o **Importo esatto**). Meno del totale viene rifiutato prima di inviare qualsiasi cosa. Il server numera la vendita e la cassa dice il resto; **Cliente successivo** riparte da un carrello vuoto. Inviare due volte la stessa vendita non la vende mai due volte.

Dove il suo paese non consente ancora la cassa, questa indica l'operazione mancante e non offre nulla: nulla viene numerato né incassato. Una riga di merce richiede la gestione del magazzino; un rifiuto del server è detto a parole.

Un articolo tracciato indica da dove è stato preso. Quando vende un articolo gestito a lotti senza scegliere un lotto, la vendita lo preleva dai lotti in giacenza, prima quello che scade per primo e mai uno scaduto; sotto la riga venduta la cassa mostra il codice di ogni lotto come è stato ricevuto, con la quantità prelevata, per esempio **Lotto SUP-A × 2 · Lotto SUP-B × 1**, e ogni pezzo con la sua etichetta. Se l'azienda usa un lettore, scansioni l'etichetta di un pezzo per aggiungerlo: la vendita preleva esattamente i pezzi scansionati, e lo stesso pezzo due volte viene rifiutato. Questi identificativi di tracciabilità sono fissati con lo scontrino: modificare in seguito un lotto o un'etichetta non altera mai uno scontrino già emesso. Nel magazzino, la tracciabilità di un lotto o di un pezzo indica lo scontrino che lo ha venduto. La cassa prende la merce dal suo luogo di vendita e da tutti i luoghi sottostanti: il magazzino principale `MAIN`, salvo che ne scelga un altro, per cassa modificando la cassa o per tutta l'attività nell'impostazione *Luogo da cui vende la cassa*. Da un luogo accanto, come un retrobottega, non si vende.

Per scegliere il lotto da sé, prema **Scegliere il lotto** sulla riga: i lotti disponibili sono elencati con la data e quanto resta, il primo a scadere per primo. Un lotto scaduto è mostrato e non può essere scelto. **Il primo a scadere (scelto dal magazzino)** restituisce la scelta al magazzino. Un articolo non tracciato per lotto dice che non ha un lotto da scegliere.

**Giacenza sui tasti.** Un articolo con l'impostazione di cassa **Mostrare la giacenza alla cassa** attiva, sul suo gruppo di articoli o sull'articolo stesso, mostra sul tasto quanti ce ne sono in giacenza, nella sua unità di magazzino (**12 in giacenza**). Il numero conta i luoghi dell'attività che tengono giacenza, né le perdite né la merce in viaggio, e viene riletto dopo ogni vendita. È solo un'informazione: la cassa vende comunque un articolo a 0. È una funzione da richiedere: attivare prima **Giacenza sui tasti di cassa** nella schermata **Funzionalità**.

<!-- anchor: user.money.till.basket -->
#### Carrello

Il **Carrello** elenca ciò che il cliente compra, nell'ordine di battuta; vuoto, dice *Tocchi un articolo per iniziare una vendita.* Tocchi una riga per cambiare la sua **Quantità venduta**, o la tolga con *Togliere … dal carrello*, finché non è pagata. Il server riprezza ogni riga dopo una modifica, e la cassa mostra il **Totale da pagare** con le imposte incluse.

**Indica il cliente** sotto le righe sceglie il membro a cui è fatta la vendita, cercato per nome; lo scontrino è allora suo, e stampa il suo nome sotto la data, come ogni sua copia. **Cliente** lo cambia finché la vendita non è pagata, e **Nessun cliente** lo toglie. Dove l'attività indica un cliente in ogni vendita (l'impostazione del banco **Vendite senza cliente indicato**), la cassa lo dice finché nessuno è indicato, e rifiuta il pagamento senza cliente. Il cliente successivo comincia senza. Mentre la cassa vende offline, una vendita non tiene alcun cliente.

**Aggiungi una nota** sotto le righe scrive la nota del cliente della vendita: fino a 500 caratteri, stampata sullo scontrino sotto il pagamento. La cambi con **Nota sullo scontrino** finché la vendita non è pagata; salvata vuota, sparisce. Il cliente successivo comincia senza nota. Mentre la cassa vende offline, una vendita non tiene alcuna nota.

<!-- anchor: user.money.till.keys -->
#### Tasti rapidi

Ogni articolo venduto al banco è un tasto, nel colore che gli dà il suo gruppo di articoli. Quando gli articoli hanno una categoria di cassa, delle etichette sopra i tasti mostrano una categoria alla volta; **Tutti** mostra tutti i tasti. Un lettore scrive in **Scansiona un codice**: un codice scansionato batte il suo articolo come un tocco, e scansionarlo di nuovo ne aggiunge uno. Un codice che non indica nulla, o un articolo che non è un tasto, è rifiutato a parole. Su un telefono o un tablet, il pulsante della fotocamera accanto al campo (**Scansiona con la fotocamera**) legge i codici allo stesso modo e resta aperto per il successivo; ciò che la cassa fa di ogni codice è detto sotto la fotocamera. Se la fotocamera non si avvia, consenti l'accesso alla fotocamera per DesKilo nelle impostazioni del dispositivo. Una cassa con i tasti disposti mostra i tasti che la sua disposizione colloca; i chip compaiono su una cassa senza disposizione. Su un telefono un comando il cui spazio è troppo piccolo, come **Tastierino numerico** o **Calcolatrice**, è un solo tasto: toccalo e si apre a grandezza piena.

**Quando non c'è ancora niente da vendere.** Una cassa senza articoli in vendita mostra **Ancora niente da vendere**, e una categoria senza articoli lo dice al suo posto. **Scegli gli articoli** apre l'elenco degli articoli tenuti a magazzino che hanno un prezzo: una spunta mette un articolo in vendita alla cassa, toglierla lo ritira dalla vendita, e non cambia nulla che lei non abbia spuntato o tolto. Dopo **Salva** i tasti sono subito sulla cassa e la vendita iniziata resta. **Nuovo articolo** crea un articolo e torna alla cassa. Un articolo con taglie o colori non si vende alla cassa, ma con una fattura. La disposizione della cassa resta com'è: un articolo che non vi ha un tasto si trova in **Tutti gli articoli**. Per scegliere gli articoli serve il diritto di gestire il magazzino; senza, la cassa dice a chi chiedere.

<!-- anchor: user.money.till.weighed -->
#### Articoli pesati

Un articolo venduto a peso chiede il suo **Peso in** kg (nell'unità dell'articolo) quando si tocca il suo tasto: digiti il peso esatto della bilancia, per esempio 0,350. Nessun peso, o un peso di 0, è rifiutato con *Pesi prima questo articolo.* Pesare di nuovo lo stesso articolo aggiunge esattamente quel peso alla sua riga.

Per venderlo **A prezzo**, tocchi questa scelta e digiti l'**Importo richiesto**, per esempio 5,00 di formaggio: la cassa mostra il peso esatto che dà al prezzo dell'articolo e registra quel peso, e la riga conserva *5,00 richiesto*. Quando nessun peso fa esattamente l'importo, la cassa indica l'importo che fa il peso. Un importo di 0 è rifiutato sotto il suo campo.

<!-- anchor: user.money.till.pay -->
#### Incassare in contanti

**Incassare in contanti** chiede i **Contanti dati**; le banconote proposte sono calcolate dalla valuta, e **Importo esatto** prende il totale. Un importo inferiore al totale è rifiutato prima di inviare qualsiasi cosa. La cassa indica poi il resto da dare, e **Cliente successivo** apre un carrello vuoto. Quando il pagamento con carta è configurato, **Incassare con carta** paga lo stesso carrello con carta. Su un telefono il totale, la sua imposta e i due tasti restano in vista in basso, qualunque cosa si scorra; solo una disposizione che sta intera sullo schermo li tiene al loro posto.

<!-- anchor: user.money.till.invoice -->
### Pagare una fattura

**Destinatari:** Amministratore · Proprietario

Un cliente paga alla cassa una fattura già emessa. Non è una nuova vendita: la fattura viene saldata per quanto pagato.

**Passaggi**

1. In **Cassa**, tocchi **Pagare una fattura**.
2. Scelga la **Fattura**: la cassa elenca quelle ancora dovute, del cliente della vendita se indicato.
3. Inserisca l'**Importo** pagato, al massimo quanto ancora dovuto, e scelga **Pagato con**.
4. Tocchi **Incassare**: la cassa indica lo scontrino e quanto resta dovuto.

**Da sapere**

- Un pagamento è uno scontrino a sé e non aggiunge incassi di vendita: la chiusura del giorno lo conta nel cassetto, non nelle vendite.
- Ogni pagamento parziale ha il proprio scontrino; la fattura è pagata quando raggiungono il dovuto.
- Un pagamento in contanti è confermato subito; uno pagato diversamente attende la convalida, come ogni pagamento.
- In Francia il pagamento è registrato nel giornale come pagamento, fuori dai totali delle vendite. In Germania, con l'obbligo di registratore di cassa, la TSE lo firma prima come incasso di un credito, con l'importo per tipo di pagamento e senza ripartizione IVA (l'IVA era sulla fattura); il suo scontrino riporta i valori della TSE e il codice QR, o il guasto. Un pagamento stornato è firmato e registrato nel giornale allo stesso modo, su uno scontrino a sé che cita il pagamento e mostra l'importo in negativo.
- Per annullare un pagamento, apra il suo scontrino in **Scontrini di cassa** e tocchi **Storna questo pagamento**: i suoi mezzi di pagamento vengono restituiti dal cassetto della cassa aperta e l'importo torna dovuto sulla fattura. Il pagamento più recente di una fattura si storna per primo; nulla viene cancellato dalla contabilità.

<!-- anchor: user.money.till-printer -->
### Stampare lo scontrino e aprire il cassetto

**Destinatari:** Amministratore · Proprietario

Vende al banco con una stampante di scontrini nella Sua rete (80 o 58 mm, ESC/POS), forse con un cassetto collegato.

Attivi **Stampante di scontrini** (servono le sessioni di cassa). Il dispositivo di ogni cassa imposta la propria stampante: dopo una vendita prema **Configura la stampante di scontrini**, oppure apra **Stampante di scontrini**, e inserisca l'indirizzo della stampante nella Sua rete (Indirizzo della stampante) e la porta (9100 salvo indicazione diversa della stampante), la larghezza della carta, la tabella di codici, se vi è collegato un cassetto e se una vendita si stampa da sé, dopo una domanda o solo su richiesta. **Stampa di prova** stampa una pagina di prova.

Dopo una vendita in contanti il cassetto si apre. **Stampa lo scontrino** stampa lo scontrino; **Stampa una copia** lo stampa di nuovo contrassegnato **COPIA 1**, **COPIA 2** e così via: una copia è contata e non prende mai un nuovo numero di scontrino. Il tasto **Aprire il cassetto** di un layout di cassa apre il cassetto fuori da una vendita. Quando la stampante non risponde, la cassa dice **Scontrino non stampato — la vendita è completa. Stampi di nuovo, o mostri lo scontrino per condividerlo.**: la vendita è comunque completa, e lo scontrino può essere mostrato e condiviso. In un browser non si stampa nulla: stampare richiede l'app.

In un browser la cassa non ha una stampante propria: **Stampa lo scontrino** apre la finestra di stampa del browser con lo scontrino su una pagina larga quanto il rotolo della cassa (80 o 58 mm, da **Stampante di scontrini**), e **Stampa una copia** lo stampa di nuovo segnato come copia, contata allo stesso modo. Uno scontrino aperto in seguito, e il rapporto giornaliero, offrono lo stesso. Il cassetto non si apre da un browser.

Provato finora: i byte rispetto ai file di riferimento e un ricevitore locale. Nessun modello di stampante è stato ancora provato.

<!-- anchor: user.money.till-drawer -->
### Aprire la cassa, contare e chiudere

**Destinatari:** Amministratore · Proprietario

Si gestisce un cassetto di cassa e si vuole sapere che il denaro al suo interno sia corretto a fine giornata.

Aprire **Casse e cassetti** nel menu delle vendite (richiede la funzione sessioni di cassa e il diritto di emettere fatture o di vedere le finanze). Ogni cassa dell'attività è elencata con il suo stato. Chi gestisce le sedi aggiunge una cassa con **Aggiungere una cassa** e può rinominarla o disattivarla. Nella scheda di una cassa, **Banconote e monete di questo cassetto** stabilisce con quali viene contata; un cassetto senza monete da 1 e 2 centesimi, per esempio, non le elenca mai. Un conteggio che nomina una banconota o una moneta che la cassa non tiene viene rifiutato.

Una nuova cassa si imposta nella stessa scheda di una esistente: la sua **Sede**, **Scontrino dopo una vendita**, ciò che apre il cassetto e **Banconote e monete di questo cassetto**. L’intera cassa viene salvata in una volta: se una parte viene rifiutata, la scheda dice quale e nulla della cassa cambia. Un cassetto conserva almeno una banconota o una moneta.

**Scontrino dopo una vendita**, nella scheda di una cassa, stabilisce cosa fa la cassa dello scontrino una volta fatta la vendita: **Stamparlo** lo stampa da sé sulla stampante di scontrini della cassa, **Aprirlo per condividerlo** lo apre per condividerlo, **Niente da sé** lo lascia al cassiere. **Come è impostata la stampante di scontrini di questo dispositivo** segue l'impostazione **Stampante di scontrini** del dispositivo. Qualunque sia la scelta, il cassiere può sempre stampare o mostrare lo scontrino.

**Il cassetto si apre con**, nella scheda di una cassa, indica cosa apre il cassetto della cassa, una sola scelta per cassa perché stampante e terminale non aprano mai lo stesso cassetto: **La stampante di scontrini** lo apre dopo una vendita in contanti, **Il terminale di cassa** lo lascia al terminale della cassa e nessuna stampante lo apre, **Niente: si apre a mano** non lo apre niente. **Come è impostata la stampante di questo dispositivo** lo lascia all'impostazione **Stampante di scontrini** del dispositivo, come prima. Stampante e terminale sono proposti solo se l'azienda li usa. Il tasto **Aprire il cassetto** lo dice quando il cassetto della cassa non è quello della sua stampante.

**Console del terminale**, nella stessa pagina, mostra ciò che un terminale di cassa sta registrando ora: la vendita aperta più recente dell'attività, riga per riga, con il prezzo, l'imposta e il totale che Deskilo le dà. Mostra soltanto la vendita; lì non si vende né si paga nulla. Se nessuna vendita è aperta su un terminale, lo dice.

<!-- anchor: user.money.till-drawer.open -->
#### Aprire la cassa

Premere **Aprire la cassa**, digitare il **Fondo cassa nel cassetto** (o, se l'attività conta per taglio, quanti pezzi di ogni banconota e moneta elencata dalla cassa; una valuta di cui l'app non conosce le banconote si conta digitando il valore di ciascun pezzo) e confermare. Una cassa ha una sola sessione aperta alla volta e, con le sessioni di cassa, la cassa vende solo su una sessione aperta: senza sessione aperta propone **Aprire la cassa** invece di vendere.

**Versamento o prelievo** registra il denaro messo nel cassetto o prelevato, con un **Motivo** scelto dall'elenco dell'attività: sono proposti, per nome, solo i motivi di quel verso. Un prelievo oltre il limite dell'attività viene registrato da chi può registrare i pagamenti in uscita.

**Una fattura pagata dalla cassa.** In un prelievo, indichi la fattura in **Pagato per l'acquisto** e il suo pagamento viene registrato insieme. Se non è stato possibile, la cassa dice perché e chi può intervenire: la fattura, per esempio, non è ancora approvata, oppure la persona alla cassa non può registrare pagamenti in uscita. La fattura attende allora in **Fatture pagate dalla cassa**; una riga della pagina **Acquisti** vi porta chi può registrare i pagamenti in uscita. **Registra come pagata** la registra con il giorno in cui il denaro è uscito dalla cassa. Se qualcuno ha già registrato quel pagamento a mano, scelga **È il pagamento registrato il …**, perché non sia pagata due volte.

<!-- anchor: user.money.till-drawer.count -->
#### Contare e chiudere

**Contare e chiudere** chiede i **Contanti contati nel cassetto** e quanto viene **Portato in banca**. Quando l'attività conta alla cieca, i contanti attesi non vengono mostrati prima del conteggio; chi può vedere le finanze li vede, insieme alla differenza mentre digita.

<!-- anchor: user.money.till-drawer.difference -->
#### Differenza di conteggio

Un conteggio che differisce dai contanti attesi si chiude solo con il suo motivo, che la cassa richiede: uno dei motivi dell'attività per una **Differenza di conteggio**. Dopo la chiusura la cassa indica quanto era atteso, quanto è stato contato e la differenza. I pagamenti con carta senza risposta sono elencati a parte e mai contati come contanti. Un conteggio chiuso non cambia mai: il denaro ritrovato dopo si registra con **Versamento o prelievo** nella sessione successiva della cassa.

**Una seconda persona per una differenza.** In **Seconda persona per una differenza di cassa**, nelle impostazioni, l'attività sceglie **Mai**, **Sempre** oppure **Oltre il limite**, con l'importo in **Limite di differenza di cassa senza seconda persona**; in più conta come in meno. Una chiusura che la richiede viene rifiutata, e non se ne conserva nulla, finché un'altra persona che può vedere le finanze non inserisce il proprio PIN; il conteggio e il suo motivo restano come li ha inseriti. La chiusura e il rapporto del giorno indicano poi chi ha approvato, o che è stato deciso da solo perché nessun altro poteva. Il contante prelevato a mano con **Versamento o prelievo** ha un limite proprio, **Prelievo massimo senza autorizzazione**: oltre, lo registra solo chi può registrare pagamenti in uscita.

**Vendite non ancora inviate**. Il contante che questo dispositivo ha venduto offline nella sessione e non ha ancora inviato non è nei contanti attesi. La chiusura dice quante vendite e quanto contante attendono su questo dispositivo, e che una differenza che spiegano è quel denaro; **Inviarle ora** le invia e rilegge i contanti attesi. Finché attendono, chiude solo un responsabile, con **Chiudere comunque: le vendite restano su questo dispositivo per un responsabile**. La chiusura parla solo di questo dispositivo: un altro dispositivo della sessione tiene le proprie vendite e le invia da sé.

**Motivi di contante**. I motivi si gestiscono in **Dati anagrafici** › **Motivi di contante**, dove li modifica chi può configurare le casse. Ogni attività ha **Resto**, **Spesa**, **Errore di conteggio** e **Altro**, indicati dall'app in ogni lingua. **Aggiungere un motivo** ne crea uno proprio con il suo **Nome** (così come viene digitato) e ciò per cui è **Usato per**: **Versamento**, **Prelievo** o una **Differenza di conteggio**. Un motivo **Archiviato** non è più proposto; i movimenti registrati con esso lo conservano. I motivi che un'attività digitava come un elenco sono diventati i suoi motivi una volta, le sue parole così come erano state digitate. Con la funzione **Motivi di contante** disattivata, la cassa propone i motivi così come sono, e nessuno viene modificato. Un motivo può servire anche per un **Prezzo modificato** o una **Differenza del conteggio di magazzino**: **Gesto commerciale** e **Danneggiato** vengono per un prezzo modificato, e **Errore di conteggio** e **Altro** servono anche al conteggio di magazzino. Con **Motivi dei conteggi di magazzino** attivato, un conteggio che differisce ne indica uno in **Motivo** accanto alle sue parole.

**Dove va il denaro nella contabilità.** Chi stabilisce i conti vede, nella scheda di un motivo per entrate o uscite di contante, il campo **Conto nella contabilità**. Indica **Denaro in transito** finché Lei non sceglie un conto; se più sedi tengono la contabilità, ognuna ha il suo campo. I conti di ricavo non sono proposti, perché questo denaro non è una vendita. Una modifica vale dal giorno che Lei stabilisce, dopo l’ultimo periodo chiuso.

<!-- anchor: user.money.till-drawer.day-close -->
#### Chiusura della giornata

**Chiusura della giornata.** Chi può vedere le finanze apre **Chiusura della giornata** dal cassetto di cassa e preme **Chiudere la giornata** quando ogni cassa è chiusa (una cassa ancora aperta viene indicata e rifiuta la chiusura). Le sessioni chiuse della giornata diventano un rapporto numerato: ogni sessione con atteso, contato, differenza e motivo, gli incassi per mezzo di pagamento e per aliquota, i contanti versati e prelevati, i rimborsi e l'intervallo dei numeri degli scontrini. **Giornate chiuse** elenca i rapporti già fatti; una giornata chiusa non cambia mai. È la registrazione propria dell'attività; il contenuto legale che un paese richiede alla chiusura della giornata arriva con un proprio modulo.

**Salvare in A4 per la contabilità** salva il rapporto in PDF su un foglio A4, su ogni dispositivo e qualunque sia la carta della cassa. Nella Demo, il sabato del bancone è già chiuso: aperto con 150,00, venti vendite (diciannove in contanti, una con carta la cui risposta era andata persa ed è stata riletta dal giornale del terminale; due con caffè pesato sulla bilancia, una con uno sconto approvato da un responsabile), 12,40 di latte d'avena pagati dal cassetto per la sua fattura, e 952,14 contati contro 952,64 attesi; gli 0,50 mancanti sono stati chiusi con **Coin dropped**.

<!-- anchor: user.money.till-drawer.tse -->
#### TSE (Germania)

In Germania una vendita alla cassa è definitiva appena una TSE (dispositivo tecnico di sicurezza) la firma. Con **TSE alla cassa (Germania)** attiva, un'attività tedesca collega la sua TSE cloud di fiskaly SIGN DE: il cassetto di cassa offre **Unità di firma** a chi gestisce le sedi, e solo il titolare la collega. Il titolare inserisce l'**ID della TSS** che fiskaly mostra per la TSS, sceglie **Test** o **Produzione**, e inserisce una volta la **Chiave API**, il **Segreto API** e il **PIN di amministrazione della TSS**: restano sul server e non vengono più mostrati. Riaperto, ognuno indica che è impostato; lasciato vuoto, mantiene quello impostato. Chi altro gestisce le sedi vede se la TSE è collegata, quante casse firmano e quanti guasti della TSE sono aperti, e gli viene detto che solo il titolare la collega.

Ogni vendita di una cassa tedesca ha allora una transazione TSE dalla sua prima riga: il primo articolo messo nel carrello la avvia, ogni modifica del carrello aggiorna la stessa transazione, e il pagamento la conclude e firma la vendita. Una volta chiesto il pagamento, il carrello attende la risposta della TSE: per modificarlo, il pagamento della vendita viene prima annullato, e una vendita firmata si chiude così come è stata firmata. Una vendita lasciata prima del pagamento (carrello svuotato, o abbandonato per il cliente successivo) ha la sua transazione annullata presso la TSE, e una vendita ancora aperta alla chiusura della sessione di cassa viene annullata allora; ciò che non ha raggiunto la TSE vi viene annullato appena risponde di nuovo. Se la cassa non ha ancora raggiunto la TSE, la interroga un'altra volta prima di rifiutare la vendita, mai in un ciclo. Lo scontrino stampa la transazione TSE, il suo inizio e la sua fine, il contatore delle firme, la firma, il numero di serie della TSE e quello della cassa, e il codice QR della TSE. Quando la TSE non è raggiungibile la vendita resta definitiva, il guasto viene registrato e lo scontrino stampa **Guasto della TSE: questo scontrino non è firmato dalla TSE**. Una correzione di una vendita tedesca (un reso o l'annullamento delle sue righe) viene firmata allo stesso modo, come transazione propria con gli importi che accredita, negativi, e il suo scontrino li stampa; con la TSE non raggiungibile è definitiva con il suo guasto. Anche il denaro restituito per una correzione e i contanti versati nel cassetto o prelevati da esso vengono firmati, ciascuno come transazione propria; con la TSE non raggiungibile vengono registrati con il guasto. Nella Demo, la cassa della casa di Lipsia è tedesca: una tazza firmata dalla TSE e resa, anche il reso firmato, e una seconda venduta mentre la TSE non era raggiungibile.

**Messa in servizio.** Una cassa vende solo una volta messa in servizio dove si trova. La disponibilità della cassa (il pulsante lista di controllo della cassa) indica, sotto **Messa in servizio**, ciò che chiede il paese: in Francia con l'obbligo di cassa il **Certificato o attestazione della versione dell'app** e l'**Identificativo di installazione della cassa**; in Germania la **Certificazione della TSE** della TSS collegata, la **Registrazione della cassa come client presso il fornitore TSE** per ogni cassa e una TSE collegata in produzione (una TSS di prova non mette in servizio nulla). Il titolare registra ciascuna con **Registra una prova**: il suo riferimento, la versione dell'app che copre quando ne copre una, e facoltativamente fino a quando vale. Una prova registrata per un'altra versione, un'altra sede o un'altra TSS, o scaduta, non conta più. Senza, il titolare può **Concedi un'esenzione** con la sua **Motivazione** e il giorno in cui **Scade il**, entrambi obbligatori; la disponibilità dice allora **Esentata fino al** quel giorno, e dopo la cassa non è più messa in servizio. La messa in servizio è verificata di nuovo all'apertura di una cassa e prima che ogni vendita sia numerata. Un cassiere vede lo stato e le sue date; le prove, la motivazione dell'esenzione e il motivo di un guasto sono mostrati al titolare e a chi gestisce le sedi. In Germania una cassa la cui TSE non risponde continua a vendere, e ogni scontrino stampa il guasto della TSE e quando è iniziato; quando il guasto supera quanto consente **La cassa continua senza la sua TSE per** (un'impostazione del banco, 48 ore per impostazione predefinita: un valore del prodotto, non una soglia di legge, da far confermare da un consulente fiscale), le nuove vendite sono rifiutate finché la TSE non risponde o il titolare sceglie **Riapri le vendite** con un **Motivo**, che riapre le vendite per un periodo in più. Per impostazione predefinita la messa in servizio si limita ad avvisare: una cassa non messa in servizio continua ad aprire e vendere sotto un avviso di ciò che manca, ogni sessione e scontrino lo registra, e anche il termine per guasto si limita ad avvisare. Il titolare porta **Messa in servizio delle casse** a **Imporre** con **Cambia la modalità di messa in servizio**, accettato solo quando sono registrate le prove o un'esenzione; allora valgono i rifiuti sopra.

La disponibilità indica anche quanti articoli si possono vendere. Dice pronta la cassa solo quando le regole del paese sono rispettate e almeno un articolo si può vendere; conta anche un articolo gratuito. Se non ce n'è nessuno, mostra **Non si può ancora vendere nessun articolo** e propone **Scegli gli articoli**.

<!-- anchor: user.money.till-drawer.dsfinvk -->
#### Esportazione fiscale e scheda di comunicazione (Germania)

Con **TSE alla cassa (Germania)** attivo, chi può esportare i dati (il titolare e la contabilità) trova **Esportazione fiscale** nella pagina delle casse. Scegliere il periodo **Dal** e **Al**, allegare l'esportazione del fornitore della TSE con **Allegare l'esportazione del fornitore della TSE** se la si è scaricata, e premere **Esporta**: l'app scrive i dati di cassa nel formato dell'amministrazione fiscale (DSFinV-K) in un file da salvare, con i dati anagrafici, ogni scontrino con le sue righe, i pagamenti e i valori della TSE, le entrate e uscite di contanti, i rimborsi e le chiusure giornaliere. Ogni registrazione è scritta nella versione DSFinV-K del giorno in cui è stata registrata: 2.4 fino al 31 dicembre 2028, 3.0 dopo; un periodo che attraversa quel giorno dà una cartella per versione. L'esportazione del fornitore è allegata senza modifiche. Ogni esportazione è registrata con chi l'ha fatta, il periodo e la sua impronta; lo stesso periodo esportato di nuovo dà gli stessi byte, e l'app lo dice. Un periodo con una sessione di cassa ancora aperta è rifiutato: **Chiudere prima ogni cassa**.

**Scheda di comunicazione** mostra ciò che l'impresa comunica al fisco per ogni cassa e ogni TSE (§ 146a(4) AO): la cassa, il numero di serie e il tipo della TSE, e quando sono entrati e usciti dall'uso, da ciò che l'app ha conservato. La comunicazione la fa lei tramite ELSTER; l'app non invia nulla, copi il riepilogo con **Copia**. La documentazione della procedura della cassa, in tedesco, è nei documenti del repository (docs/domain/de-verfahrensdokumentation-kasse.md).

<!-- anchor: user.money.till-journal -->
### Tenere il giornale di cassa (Francia)

**Destinatari:** Amministratore · Proprietario

Un'attività francese tenuta a una cassa sicura mantiene ogni registrazione di cassa inalterabile, concatenata e chiusa per periodo (art. 286 I 3° bis CGI).

Attivi **Giornale di cassa (Francia)** nelle funzioni; è offerto solo in Francia, con le sessioni di cassa. Da allora ogni vendita, correzione, ristampa (segnata come duplicato con il suo numero), apertura o chiusura della cassa, movimento di contanti, modifica di una cassa o di un'impostazione di cassa e chiusura del giorno è scritta una volta nel giornale. Ogni registrazione è concatenata alla precedente e firmata con la chiave dell'attività, e nessuno può modificarla né cancellarla, nemmeno il proprietario. I totali perpetui di ogni cassa possono solo crescere. Finché un'attività francese dichiara un obbligo di registratore di cassa, la sua cassa vende, conta e chiude solo con il giornale attivo; senza, la cassa dice dove attivarlo.

Chi può vedere le finanze apre **Giornale di cassa** dal cassetto della cassa. Il primo pulsante chiude il mese scorso e il secondo l'anno scorso: un periodo si chiude una volta, dopo la sua fine, e solo quando tutte le sue registrazioni sono firmate (le firme arrivano in un paio di minuti). Ogni periodo chiuso è elencato; **Salvare l'archivio** lo conserva come file che l'attività tiene. **Verificare un archivio** rilegge un archivio conservato e dice se ogni registrazione è ancora concatenata alla precedente e se ogni firma è valida con la chiave pubblica dell'attività: una registrazione rimossa, modificata o spostata viene trovata.

Un mese si chiude quando ciascuna delle sue sessioni di cassa è chiusa e in una chiusura giornaliera, e un esercizio quando ciascuno dei suoi mesi è chiuso. L'esercizio copre dodici mesi dal **Mese di inizio dell'esercizio** (un'impostazione della cassa, gennaio per impostazione predefinita) e porta il nome dell'anno in cui inizia; un esercizio che si sovrappone a uno già chiuso viene rifiutato. Una chiusura fissa ciò che il suo periodo contiene, cassa per cassa: una registrazione scritta dopo la fine del periodo e prima della sua chiusura (una chiusura giornaliera successiva, un'impostazione cambiata) entra nell'archivio solo come prova, perché la catena raggiunga la chiusura, e non conta mai nei totali del periodo. L'archivio contiene ogni chiave pubblica usata dall'azienda e una nota in francese per verificarlo senza l'app. **Verificare un archivio** dice allora, a parte, se è una prova fiscale: la chiusura è firmata, ogni registrazione è firmata con una chiave che l'azienda pubblica, e registrazioni e totali sono esattamente quelli che la chiusura dichiara. Un pagamento di una fattura alla cassa è registrato come pagamento: concatenato e firmato come ogni registrazione, mai contato come vendita.

Ecco cosa copre il giornale: le condizioni tecniche di una cassa inalterabile. Non è una certificazione: per questo software non esiste alcun certificato (NF 525 o equivalente), e la prontezza della cassa lo dice. Nella demo, l'attività di riferimento chiude il mese scorso del suo banco e verifica l'archivio.

<!-- anchor: user.money.till-categories -->
### Raggruppare i tasti della cassa in categorie

**Destinatari:** Amministratore · Proprietario

Si vendono molti articoli al banco e si vuole che la cassa li mostri sotto pochi chip — caffè, freschi, regali — nell'ordine scelto.

La cassa raggruppa i tasti sotto chip, uno per categoria di cassa, nell'ordine dell'elenco dell'attività; **Tutti** mostra ogni tasto. Un gruppo sceglie la sua categoria nella sua scheda (**Categoria in cassa**), e un articolo senza una propria mostra quella del gruppo. Si può scegliere solo una categoria dell'elenco, mai una parola digitata: due grafie della stessa parola sono sempre un solo chip.

Attivare **Categorie di cassa** (richiede le sessioni di cassa) e aprire **Dati anagrafici** › **Categorie di cassa**, dove le modifica chi può configurare le casse. **Aggiungi una categoria** ne crea una con il suo **Nome**; un'altra categoria attiva con lo stesso nome viene rifiutata. Le frecce spostano una categoria in alto o in basso: è l'ordine dei chip in cassa. Una categoria **Archiviata** non viene più proposta; i gruppi e gli articoli che la portano la conservano, e il suo chip resta finché un tasto la porta. Le categorie che un'attività digitava su gruppi e articoli sono diventate una volta il suo elenco: le grafie diverse solo per maiuscole o spazi sono diventate una categoria, chiamata come era scritta più spesso. Con la funzione disattivata, la cassa e la scheda del gruppo usano l'elenco così com'è, e nessuna viene modificata.

<!-- anchor: user.money.till-layout -->
### Organizzare la Sua cassa

**Destinatari:** Amministratore · Proprietario

Vende al banco e vuole che la cassa si adatti al Suo modo di vendere: tasti grandi per il pane pesato, pagine per categoria per un bar, prima un campo di scansione per una ferramenta.

Attivi **Layout di cassa** (richiede le sessioni di cassa). In **Casse e cassetti**, chi può organizzare le casse (per impostazione i titolari e gli amministratori) preme il pulsante di layout di una cassa. Una cassa senza layout parte da un modello: **Negozio**, **Panetteria e merce pesata**, **Caffè e bar**, **Reception dello studio** o **Ferramenta e catalogo**.

Il layout ha una griglia per ogni larghezza in cui la cassa è usata: **Larghezza telefono**, **Larghezza tablet** e **Larghezza desktop**. **Aggiungere un elemento** colloca un tasto articolo, un tasto funzione (come **Incassare in contanti** o **Cliente successivo**), un tastierino numerico, una calcolatrice, il carrello, il totale e il resto o un altro strumento nel primo posto libero in cui entra. Tocchi un elemento per selezionarlo; i pulsanti sotto la griglia lo spostano e lo rendono più largo, più stretto, più alto o più basso un passo alla volta. Un passo che uscirebbe dalla griglia, si sovrapporrebbe a un altro elemento o renderebbe uno strumento troppo piccolo non viene offerto.

Il pulsante di orientamento accanto alle dimensioni passa dalla griglia **Orizzontale** a quella **Verticale**: telefono e tablet si dispongono nei due sensi, la scrivania solo in orizzontale. Una dimensione non ancora disposta nell'altro senso parte dalla sua griglia abituale, ruotata, e viene tenuta appena la modifica; fino ad allora una cassa tenuta così mostra la griglia abituale, come prima. Una cassa tenuta in verticale o in orizzontale mostra la griglia corrispondente quando la pagina ne ha una.

**Salvare** conserva una bozza; **Pubblicare sulla cassa** la rende il layout usato dalla cassa. Un layout pubblicato durante una vendita non cambia quella vendita: appena il carrello è vuoto, la cassa propone **Carichi il nuovo layout** e mostra il nuovo layout quando lo si tocca. Se qualcun altro ha modificato il layout da quando lo ha aperto, il salvataggio viene rifiutato con **Qualcuno ha modificato questo layout; lo ricarichi.** Un layout che il server non può accettare viene rifiutato con il suo primo problema. Una cassa senza layout pubblicato mantiene i tasti che genera dai Suoi articoli. Un layout senza tasti di articolo né di categoria non vende nulla: la cassa e il suo terminale mantengono i tasti generati dagli articoli, e l'editor lo dice prima della pubblicazione.

Un terminale di cassa mostra al massimo 6 pagine di un layout e 24 tasti per pagina. Nell'editor di una cassa con terminale, un layout più grande lo dice: il terminale tiene il layout che aveva finché quello pubblicato non ci sta.

Alla cassa, i tasti agiscono come li ha posizionati. Il **tastierino numerico** digita una quantità con il separatore decimale della Sua lingua (1,5); il tasto articolo successivo vende quella quantità, e un articolo pesato la prende come peso invece di chiederlo. **Quantità ×** mette invece la quantità digitata sull'ultima riga. La **calcolatrice** calcola in modo esatto, e **Sulla riga scelta** rende il suo risultato la quantità di quella riga: quella che ha toccato nel carrello, altrimenti l'ultima. Per chi può modificare un prezzo, **Usa come prezzo** propone il risultato come prezzo della riga e ne chiede il motivo. Il tastierino digita nel campo che ha il focus (un codice a barre nel campo di lettura), e un peso, un prezzo o il contante consegnato ricevono lo stesso tastierino nella loro finestra. Un **tasto categoria** apre la pagina che indica.

**Copiare su un'altra cassa** salva il layout come bozza di un'altra cassa, da pubblicare lì. **Tornare ai tasti generati** rimuove, dopo conferma, il layout e la bozza di questa cassa: la cassa usa di nuovo i tasti che crea dai Suoi articoli. Nella demo, il **Bakery counter** mostra il modello Panetteria con tastierino e calcolatrice.

**Cambiare un prezzo** modifica il prezzo dell'ultima riga: digiti il nuovo prezzo (o prima sul tastierino) e un **Motivo**, che lo scontrino conserva accanto al prezzo dell'articolo. Serve il diritto **Modificare un prezzo alla cassa** (titolari e amministratori per impostazione predefinita); senza, la cassa lo dice e la riga resta al prezzo dell'articolo. **Sconto su una riga** toglie una percentuale dal prezzo dell'articolo dell'ultima riga, al massimo **Sconto massimo alla cassa** (0 per impostazione predefinita, cioè nessuno sconto alla cassa); uno sconto maggiore è rifiutato indicando il limite. Una riga prende uno sconto o un prezzo modificato, non entrambi. Una vendita che la cassa invia dopo aver venduto offline mantiene il suo prezzo, entro la tolleranza di prezzo offline. I motivi dell'attività per un prezzo modificato sono proposti sopra il motivo: toccandone uno, il suo nome diventa le parole, che si possono ancora cambiare; lo scontrino conserva entrambi.

Uno sconto oltre **Sconto massimo alla cassa** richiede qualcuno con il diritto **Approvare uno sconto oltre il limite alla cassa** (titolari e amministratori per impostazione predefinita). Un cassiere che lo ha dà lo sconto; ogni altro tocca **Chiedere a un responsabile** sotto il rifiuto, sceglie qualcuno che lo abbia, e quella persona digita il suo PIN. Lo sconto vale allora per questa vendita, questo articolo e al massimo questa percentuale, e la riga nomina chi lo ha approvato. Un PIN errato è rifiutato e la riga mantiene il suo prezzo; dopo troppi PIN errati, le approvazioni di quella persona attendono, come un badge; una vendita cambiata nel frattempo va chiesta di nuovo.

**Ristampare l'ultimo scontrino** mostra di nuovo lo scontrino dell'ultima vendita, contrassegnato **COPIA 1**, **COPIA 2** e così via. Una copia non prende mai un nuovo numero di scontrino, e ogni copia stampata viene contata.

**Reso cauzione** riprende il vuoto dell'ultimo articolo registrato (le bottiglie di una cassa d'acqua, ad esempio): digiti prima il numero sul tastierino, altrimenti se ne riprende uno. Il vuoto è tolto dalla vendita e compare come **Vuoto reso** sullo scontrino; torna in magazzino quando la vendita è fatta. Serve il diritto **Modificare un prezzo alla cassa**, non si fa offline, un vuoto tracciato per lotto o etichetta non viene ripreso alla cassa, e una vendita il cui totale non sarebbe sopra lo zero non viene fatta (paghi allora i vuoti dal cassetto).

<!-- anchor: user.money.till-layout.canvas -->
#### La griglia

Ogni elemento si trova sulla griglia della larghezza scelta sopra. Tenga premuto un elemento e lo trascini in un altro punto (con un mouse, prema e trascini): un contorno mostra dove arriva, in rosso dove non può andare, e torna al suo posto se lo rilascia lì. La maniglia nell'angolo dell'elemento selezionato lo ingrandisce o lo rimpicciolisce. I pulsanti sotto la griglia fanno lo stesso un passo alla volta, e con una tastiera le frecce spostano l'elemento selezionato e Maiusc con una freccia lo ridimensiona. Un elemento non esce mai dalla griglia, non si sovrappone mai a un altro e non diventa mai più piccolo di quanto il suo strumento richiede.

<!-- anchor: user.money.till-layout.catalogue -->
#### Gli elementi che può aggiungere

**Aggiungere un elemento** elenca tutto ciò che una cassa può mostrare: tasti articolo, tasti categoria, tasti funzione, tastierino numerico, calcolatrice, campo di scansione, carrello, totale e resto, banconote suggerite, e cliente e nota. Un tasto articolo chiede quale articolo vende; un tasto funzione chiede quale funzione esegue.

Alla cassa questi elementi seguono la vendita. **Totale e resto** mostra il totale da pagare e, una volta pagata la vendita in contanti, il resto. Il carrello mostra quante righe ha la vendita e il loro importo; le righe si modificano nel carrello accanto ai tasti. **Banconote suggerite** propone le banconote che un cliente può dare: ne tocchi una e la vendita viene pagata in contanti con quella, e la cassa indica il resto. Il campo di scansione occupa il suo elemento; una disposizione senza di esso mantiene il campo di scansione sopra i tasti.

**Abbonamenti dello studio** mostra un tasto per ogni carnet, lezione di prova o lezione singola che l'attività vende in cassa, quando la funzione **Carnet di sessioni** è attiva. Un prodotto compare solo quando indica l'articolo con cui è **Venduto in cassa come** (Dati anagrafici › Carnet e abbonamenti). Un tocco lo aggiunge come un articolo; scelga prima il cliente, perché il carnet diventa suo quando la vendita è pagata.

<!-- anchor: user.money.till-layout.preview -->
#### Anteprima

L'anteprima mostra la pagina alla larghezza scelta come la cassa la dispone, con le proporzioni della cassa, e non reagisce a nessun tocco. Su uno schermo largo sta accanto alla griglia; su un telefono, **Mostra l'anteprima** la apre sotto la griglia.

<!-- anchor: user.money.till-offline -->
### Quando la cassa è offline

**Destinatari:** Amministratore · Proprietario

Vende al banco e la connessione si perde: vuole continuare a vendere ed essere certo che nulla vada perso o venga contato due volte.

Attivi **Vendere offline, solo in contanti** (richiede la funzione delle sessioni di cassa). Quando una chiamata al server non riceve risposta, la cassa indica **Offline: solo contanti. Le vendite restano su questo dispositivo e vengono inviate quando la connessione torna.** e continua a vendere solo in contanti, ai prezzi che aveva all'ultimo collegamento; un articolo di cui il dispositivo non ha il prezzo non viene venduto. Ogni vendita resta sul dispositivo con il numero successivo della sua sessione di cassa; lo scontrino riporta **Registrata offline** con quel numero e **Non firmato. Viene inviato al server quando la connessione torna.**: non ha un numero di scontrino finché il server non l'ha ricevuto.

La cassa cerca da sola la connessione, e **Cerca subito la connessione** lo fa subito. Quando la connessione torna, le vendite vengono inviate in ordine, ciascuna con il numero con cui è stata fatta, così una vendita già ricevuta non viene mai contata due volte. La cassa dice poi quante sono state registrate e, per ogni vendita rifiutata dal server, perché (ad esempio il prezzo è cambiato oltre il consentito, o l'articolo non è più in vendita); i contanti di una vendita rifiutata restano nel conteggio del cassetto. Se nel frattempo la sessione è stata chiusa, la cassa dice: «La sessione è stata chiusa: queste vendite restano sul dispositivo per un responsabile.» Le vendite restano sul dispositivo finché un responsabile non le ha trattate.

Tre impostazioni dell'attività limitano ciò che viene accettato: **La cassa può vendere senza connessione per**, **Vendite senza connessione per sessione di cassa, al massimo** e **Il prezzo di una vendita senza connessione può variare di**. Se i dati offline del dispositivo non sono leggibili, non si vende nulla offline e la cassa dice perché. I dati scritti da una versione più recente dell'app attendono il suo aggiornamento: non si elimina nulla. Se la memoria del dispositivo non ha risposto, **Rileggi** riprova. I dati leggibili ma non coerenti li ripara un responsabile con **Ripara i dati offline**: ogni vendita distinguibile viene conservata una volta e inviata, e due vendite diverse con lo stesso numero vengono trattenute. I dati del tutto illeggibili li elimina un responsabile con **Elimina i dati offline**, dopo un avviso: le loro vendite non vengono inviate. Prima di una riparazione o di un'eliminazione, i dati vengono messi da parte sul dispositivo così com'erano, con chi ha deciso; se non c'è spazio per questa copia, non si elimina nulla. Solo chi può configurare le casse ripara o elimina; a un cassiere viene detto che decide un responsabile.

**Dove sono conservate le vendite e che cosa è stato provato.** Conservare una vendita, riaprire l'app, due finestre aperte e la riparazione sono stati provati sull'archivio che l'app usa davvero:

| Dispositivo | Conservato in | Provato |
| --- | --- | --- |
| Chrome | l'archivio del browser, cifrato | automaticamente, a ogni modifica dell'app |
| Edge su un Mac | l'archivio del browser, cifrato | a mano |
| Safari e Firefox | l'archivio del browser, cifrato | non ancora |
| L'app su Android, iPhone e iPad | il portachiavi del dispositivo | non ancora |
| L'app su un computer Mac, Windows o Linux | il portachiavi del dispositivo | non ancora |

Dove la tabella dice «non ancora» valgono le stesse regole, ma provate una volta con una piccola vendita prima di farci affidamento.

<!-- anchor: user.money.till.receipts -->
### Scontrini e risposte della carta alla cassa

**Destinatari:** Amministratore · Proprietario

Incassa con carta al banco, oppure una vendita va rettificata dopo, e vuole vedere cosa ha fatto la cassa e cosa è ancora in attesa.

**Incassare con carta** chiede il totale al terminale; la risposta del terminale decide la vendita: **Accettata** la conclude, **Rifiutata** lascia il carrello da pagare in altro modo e **Nessuna risposta** lascia la vendita sotto **In attesa della risposta della carta** negli **Scontrini di cassa** (si aprono con **Scontrini** dalla cassa), dove la carta non viene mai richiesta di nuovo. Chi può vedere le finanze registra ciò che il terminale ha mostrato e la vendita viene conclusa una sola volta.

Gli **Scontrini di cassa** elencano ciò che la cassa ha fatto. **Rettificare questa vendita** emette una rettifica come nuovo scontrino che cita l'originale, per la quantità di ogni riga indicata (al massimo quanto resta alla riga) con un **Motivo**. **Restituire denaro** restituisce l'importo di una rettifica (al massimo quanto accredita) e la merce ripresa viene registrata su di essa; nulla viene mai restituito due volte.

**Una seconda persona per un rimborso.** La Sua attività può chiedere che un'altra persona approvi il denaro restituito: in **Seconda persona per un rimborso**, nelle impostazioni, c'è **Mai** (finché nessuno sceglie altro), **Sempre** oppure **Oltre il limite**, con l'importo in **Limite di rimborso senza seconda persona**. Conta tutto ciò che è stato restituito per la stessa vendita, con tutte le correzioni, e per il pagamento di una fattura restituito, tutto ciò che è stato restituito alla cassa per quella fattura. La cassa apre allora l'approvazione: scelga chi approva, e quella persona inserisce il proprio PIN su questo dispositivo. Il rimborso prosegue subito. **Annulla** lascia il rimborso aperto con tutto ciò che ha inserito. Sono proposte solo le persone che possono registrare pagamenti in uscita, e mai Lei; dopo più PIN errati le loro approvazioni restano bloccate per un po'. Se nessun altro può approvare, Lei prosegue da solo, e il registro delle attività e la traccia di controllo lo indicano. Una cassa senza connessione non restituisce denaro: il rimborso attende che torni in linea.

<!-- anchor: user.money.till-tags -->
### Pezzi etichettati alla cassa

**Destinatari:** Amministratore · Proprietario

Vendete merci che portano un'etichetta, una per pezzo o una per lotto, e volete che la cassa le registri dalla loro etichetta e le riprenda allo stesso modo.

- **Un pezzo dalla sua etichetta.** Alla cassa, l'etichetta di un pezzo registra quel pezzo: una riga del suo articolo che lo nomina. Un secondo pezzo dello stesso articolo si aggiunge alla riga. La stessa etichetta letta due volte è rifiutata, perché un pezzo si vende una volta. Pagata la vendita, il pezzo esce dal magazzino come venduto. Un pezzo che non è in magazzino, o che un'altra cassa ha venduto prima, è rifiutato e la cassa lo dice.
- **Un lotto dalla sua etichetta.** Con *Etichette alla cassa* attivo (Impostazioni → Funzioni, sotto le sessioni di cassa), l'etichetta di un lotto registra un articolo di quel lotto; ogni nuova lettura ne aggiunge uno alla stessa riga.
- **L'NFC del telefono.** Con *Etichette alla cassa* attivo, e dove l'azienda usa le etichette, il lettore NFC del telefono è accanto al campo di scansione. Un'etichetta letta va dove va un codice scansionato.
- **Riprendere un pezzo.** Dopo una rettifica, **Riprendere** elenca le etichette dei pezzi venduti dalla riga. Spuntate i pezzi tornati: ne tornano tanti quanti ne spuntate, e ogni pezzo torna una volta. Un pezzo mai venduto, o già tornato, è rifiutato con la sua etichetta. Un pezzo tornato e venduto di nuovo appartiene alla nuova vendita.
- Vendere e riprendere un pezzo dalla sua etichetta funziona con *Etichette alla cassa* attivo o no: un articolo seguito pezzo per pezzo non si vende in altro modo.

<!-- anchor: user.money.stock.rfid -->
### Tag RFID: uno per lotto o uno per pezzo

**Destinatari:** Amministratore · Proprietario

Lei decide se un tag su un articolo indica un lotto o un singolo pezzo, e che cosa conta una lettura massiva.

Con la funzione *Tag* attiva, un articolo ha una **modalità del tag**, impostata sul suo gruppo e mantenuta dall'articolo finché non ha un valore proprio. Apra i valori di gruppo di un articolo (**Etichetta e valori del gruppo** sulla sua pagina in **Magazzino → Articoli**) e legga **Etichetta su questo articolo**: dice da dove viene il valore (*Da Bevande dal 3 dic.* oppure *Valore proprio*), permette di dare all'articolo un valore proprio, e **Usa il valore del gruppo** lo restituisce.

- **Nessun tag.** L'articolo non porta tag.
- **Un tag per lotto.** Un tag indica un lotto o una confezione: una cassa, un secchio, uno scatolone. Leggerlo conta un lotto, mai un pezzo.
- **Un tag per pezzo.** Un tag indica un pezzo, il che richiede che l'articolo sia tracciato pezzo per pezzo. Sotto **Tag** dell'articolo, **Pezzi etichettati uno a uno (n)** elenca ogni pezzo con il suo tag.

- Una lettura massiva conta pezzi solo per gli articoli con un tag per pezzo. Per un articolo con un tag per lotto conta lotti e mostra la quantità registrata del lotto accanto al conteggio, mai come cifra contata.
- La modalità di un articolo che ha già dei tag non cambia finché i tag non sono ritirati o la giacenza non è zero; la modifica di un gruppo salta allora l'articolo e lo elenca come mantenuto. Un tag su un luogo indica sempre un solo luogo.
- Un codice tag è un'etichetta UHF (EPC; il server legge un SGTIN-96 come GTIN e numero di serie) o un chip NFC, salvato in esadecimale maiuscolo e unico nell'azienda tra articoli, pezzi e luoghi. Collegare e ritirare richiedono il diritto di gestire il magazzino; leggere, quello di vederlo.

<!-- anchor: user.money.stock.units -->
### Unità di movimentazione

**Destinatari:** Amministratore · Proprietario

Vuole che la merce viaggi nel bancale o nel cartone in cui è arrivata, o in scatole proprie, sapendo comunque dov'è ogni lotto e ogni pezzo.

Con la funzione *Unità di movimentazione* attiva, apra **Magazzino → Configurazione → Unità di movimentazione**. Un'unità ha un codice proprio (e l'etichetta del fornitore quando è arrivata su un bancale etichettato), un tipo (bancale, cartone, cassa, scatola), un luogo e un contenuto: articoli con il loro lotto, quantità e pezzi. L'elenco mostra le unità aperte, in un luogo o ovunque.

- **Crea un'unità.** Prema *Crea un'unità*: il suo codice, il tipo, il luogo e ciò che contiene. Un'unità reclama solo giacenza **sfusa** in quel luogo (ciò che il luogo detiene meno ciò che altre unità vi detengono già); chiederne di più viene rifiutato e dice quanto è sfuso.
- **Sposta.** *Sposta* porta tutto il contenuto in un altro luogo con una sola richiesta: ogni lotto e ogni pezzo conserva la sua traccia. Se qualcuno ha spostato o disfatto l'unità dopo la sua lettura, lo spostamento viene rifiutato e la rilegga.
- **Disfa.** *Disfa* lascia il contenuto dov'è, sfuso, e l'unità non è più aperta.
- **Riconfeziona in scatole.** *Riconfeziona in scatole* toglie una quantità da un'unità e la mette in scatole proprie (un numero di scatole, una quantità in ciascuna). Ciò che entra è esattamente ciò che è uscito: il totale della giacenza non cambia mai, e un lotto seguito attraverso il riconfezionamento si ritrova da entrambi i lati. Un riconfezionamento avviene in un luogo; sposti poi le scatole nuove.

- La giacenza imballata in un'unità non si può prelevare sfusa: il server rifiuta e nomina l'unità. Sposti o disfi prima l'unità.
- Come si traccia un articolo si sceglie per articolo (o si eredita dal gruppo): non tracciato, per lotto (con data di scadenza dove impostata) o per pezzo (un tag per pezzo).

<!-- anchor: user.money.stock.expiry -->
### Il rapporto di scadenza

**Destinatari:** Amministratore · Proprietario

Vuole sapere, a una data scelta, che cosa in magazzino è scaduto e che cosa sta per scadere, e stamparlo.

Con la funzione *Rapporto di scadenza* attiva, apra **Magazzino → Report → Rapporto di scadenza**. Elenca ogni lotto in giacenza, e ogni pezzo di un articolo tracciato pezzo per pezzo, **scaduto** alla data di riferimento (la sua data è anteriore) o che **scade** da quella data, una riga ciascuno con articolo, lotto, luogo, quantità nella sua unità e distanza della sua data da quella di riferimento (*6 g fa*, *oggi*, *tra 9 g*). L'elenco è ordinato per data e poi per luogo; un lotto senza giacenza non compare, e un pezzo mostra il suo tag.

- **Data di riferimento.** Oggi nel calendario dell'azienda, finché non sceglie un altro giorno.
- **Che cosa elencare.** *Scaduto*, *In scadenza* o *Scaduto e in scadenza*.
- **Orizzonte.** Quanti giorni dopo la data contano come in scadenza. Vuoto, vale l'impostazione dell'azienda (30 giorni salvo modifica).
- **Luogo e gruppo di articoli.** Solo ciò che un luogo contiene, o gli articoli di un gruppo (sottogruppi inclusi).

- **Stampa il rapporto** apre il motore dei rapporti: anteprima rapida, salva o condividi. Il rapporto è il documento `stock_expiry`: il suo layout si modifica come quello di ogni rapporto nel designer dei rapporti, che ne elenca anche le parole e i campi dati.
- Un elenco di più di 2000 righe viene tagliato e lo dice: restringa la data, il luogo o il gruppo. Basta poter vedere la giacenza per consultarlo e stamparlo.

<!-- anchor: user.money.stock.bulkread -->
### Lettura di molte etichette

**Destinatari:** Membro

Con le funzioni *Etichette* e *Lettura di etichette* attive, un'attività di conteggio offre **Leggi molte etichette**. Punti un lettore UHF (digita come una tastiera) verso lo scaffale: ogni etichetta è tenuta una volta, per quante volte sia letta, fino al massimo di etichette di una lettura (**500**, salvo altro valore fissato dal suo amministratore). Il foglio mostra, durante la lettura, quanti pezzi di ogni articolo sono stati trovati; le etichette sconosciute, i pezzi che non sono in giacenza e le etichette senza pezzo sono elencati a parte.

- Prema **Interrompi la lettura** per fissare il totale, poi **Compila il conteggio**. Prima non cambia nulla, e un nuovo tentativo risponde una sola volta.
- Una riga di un articolo seguito a pezzi è contata con i pezzi del suo articolo letti nel suo luogo; le altre righe restano aperte. La prima lettura di una riga è definitiva: l'etichetta di una riga già contata è esclusa.
- Chi può solo contare vede ciò che è stato letto, mai ciò che era atteso. Chi gestisce il magazzino vede anche quali pezzi attesi non sono stati letti.
- Il conteggio attende poi la sua approvazione come ogni conteggio; nessun saldo si muove.
<!-- anchor: user.money.stock.whereis -->
### Dov'è

**Destinatari:** Membro

Apra una riga di **Magazzino** per vedere **Dov'è** quell'articolo (o quel lotto): ogni luogo che lo tiene, con quantità, variante e lotto. La merce caricata per un altro sito dice da quale luogo a quale. Ciò che è uscito verso un cliente o una perdita, o è tornato, è mostrato a parte con il movimento che l'ha spostato: ogni luogo esterno dice quanto vi è uscito o ne è entrato. I pezzi di un articolo seguito a pezzi sono elencati con luogo, stato ed etichette.

- **Adesso** è ciò che il magazzino tiene in questo momento; **In un giorno…** mostra ciò che teneva a fine giornata, ricostruito dai movimenti. Guardare non cambia nulla.
- La quantità in alto è ciò che è in sede: i luoghi dell'attività la sommano. La merce caricata per un altro sito si conta a parte, in viaggio, e una sola volta.
- In un giorno passato la merce in viaggio è mostrata come una sola quantità, senza i trasferimenti con cui viaggia; i pezzi sì, dal giorno in cui sono seguiti (un pezzo fatto prima non ha storico prima).
- Tocchi un luogo che tiene un lotto per vedere **Tutti i movimenti** di quel lotto, dalla consegna con cui è arrivato fino alla sua uscita; il pulsante cronologia di un pezzo mostra **Tutti i movimenti di questo pezzo**. Un documento che non può vedere è indicato con il suo tipo, mai omesso.
- **Cercare un codice di tracciabilità** (il pulsante codice in alto in **Magazzino**) accetta un codice di lotto come ricevuto, il codice sull'etichetta di un lotto o l'etichetta di un pezzo, digitato o scansionato. Elenca i lotti e i pezzi che lo portano e le vendite che li hanno presi. Un tocco su un lotto o un pezzo mostra tutti i suoi movimenti; un tocco su una vendita mostra ciò che quella riga dello scontrino ha preso: ogni lotto con la sua quantità, ogni pezzo con la sua etichetta. Uno scontrino non visibile è indicato dal suo tipo e non si apre. Se non si trova nulla, viene detto; una ricerca rifiutata o non riuscita lo dice e si può ripetere.

<!-- anchor: user.money.stock.value -->
### Valore del magazzino e origine della merce

**Destinatari:** Amministratore · Proprietario

Vuole vedere quanto vale il magazzino, da dove viene una consegna e se è stata pagata.

Apra **Magazzino → Report → Valore del magazzino** (serve il diritto di gestire gli acquisti o di leggere le finanze). La pagina mostra il **costo noto** di ciò che è disponibile, a una data, con il momento del calcolo e il numero di movimenti. È un *valore operativo*: i movimenti registrati al costo registrato di ogni lotto. Non è un saldo contabilizzato del magazzino e non indica un costo del venduto.

La merce dal costo **ignoto** (un lotto ricevuto senza costo, o senza lotto) è elencata per quantità e **non** è nel totale; la pagina dice *Non completo* finché ne esiste, e un costo noto di zero è una riga valorizzata, non ignota. Un movimento registrato dopo con data anteriore cambia un calcolo successivo, mai i fatti registrati prima.

Apra un movimento (**Magazzino → Movimenti**) e legga **Da dove viene**: la ricezione, l’ordine, le fatture fornitore collegate a quell’ordine, quanto deve ciascuna e i pagamenti e gli storni che la regolano. Si mostra solo ciò che è registrato; nulla viene abbinato per nome, data o importo. Una parte che non può vedere dice *non le viene mostrato* (non equivale a non pagato); una parte senza nulla di registrato dice *non collegato*; un elenco troncato lo dice. Collegare una fattura non cambia mai quanto costa la merce. Aprirla non cambia nulla.

<!-- anchor: user.money.stock.reversals -->
### Resi, correzioni e conteggi

**Destinatari:** Amministratore · Proprietario

Vuole riprendere della merce, annullare un movimento o correggere una cifra sbagliata sullo scaffale, senza riscrivere la storia.

Apra un movimento in **Magazzino → Movimenti**. Dove la funzione *Resi e correzioni* è attiva e il suo ruolo può muovere il magazzino, la pagina dice quanto di quel movimento si può ancora annullare e propone: **Reso dal cliente** (per una vendita), **Reso al fornitore** (per una consegna) o **Correggi questo movimento** (per gli altri). Il modulo mostra, prima di confermare, ciò che si è mosso e ciò che resta. Un reso al fornitore parte dal luogo in cui la merce si trova ora; quella che torna da un cliente rientra nel luogo che sceglie, nel giorno che indica, e può annotarne lo stato. Una correzione è un movimento inverso, e una correzione può a sua volta essere corretta. Se corregge il reso della merce di una fattura annullata, il cliente l’ha di nuovo: veda [La merce di una fattura annullata](#la-merce-di-una-fattura-annullata).

Se la merce è uscita con una consegna di un ordine che accetta ancora consegne, un reso del cliente chiede anche **Che cosa succede a questa merce?** Con **Viene inviata di nuovo** la quantità è di nuovo aperta nell'ordine; con **La questione è chiusa** no. Il movimento elenca ogni reso e dice quale merce viene inviata di nuovo. Lo stesso modulo si apre dall'ordine: veda [Ordini clienti](#ordini-clienti).

**Conteggi.** Dove la funzione *Conteggi di magazzino* è attiva, **Magazzino → Conteggi di magazzino** elenca ciò che è stato contato rispetto a ciò che il registro conteneva. **Conta** registra un articolo in un luogo e non muove nulla: il conteggio attende qualcuno che possa approvare le rettifiche, e lo dice. L’approvazione applica esattamente la differenza, e solo se la giacenza non si è mossa dal conteggio; altrimenti dice che bisogna contare di nuovo. Chi ha contato non approva il proprio conteggio finché un altro può farlo; il titolare di un’attività di una sola persona fa entrambe le cose.

**Da sapere**

- Un reso o una correzione non supera mai ciò che consente il movimento che annulla, quante volte sia inviato.
- Non fa alcun pagamento, rimborso o nota di credito: se c’è di mezzo del denaro, lo corregga nella fattura o nel pagamento al fornitore.
- Inviare di nuovo lo stesso modulo dopo una risposta persa lo registra una sola volta.

<!-- anchor: user.money.stock.cycle -->
### Conteggi ciclici

**Destinatari:** Amministratore · Proprietario

Vuole controllare parti del magazzino secondo un calendario, a negozio aperto, senza un inventario completo.

Apra **Magazzino → Conteggi ciclici** (le funzioni *Conteggi di magazzino* e *Conteggi ciclici* devono essere attive). La pagina ha fino a tre schede.

- **Da contare** elenca i compiti. Chi ha il diritto di contare (o gestisce il magazzino) apre un compito e lo conta **alla cieca**: ogni riga dice che cosa contare e dove, mai che cosa si aspetta il registrato, perché la cifra non influenzi il conteggio. Scansioni o digiti un codice a barre per trovare la riga, poi **Conta** e inserisca ciò che ha trovato, oppure **Salta** con un motivo. Chi può solo contare sa che la riga è contata, nient’altro; chi gestisce il magazzino conosce la differenza. Il compito è completo quando ogni riga è contata o saltata.
- **Piani** (per chi gestisce il magazzino) dicono che cosa contare e quando: *Posizioni* (con tutto ciò che contengono), *Articoli* o *Alto valore* (merce di valore minimo una soglia, la sua o quella dell’azienda), una volta o ogni n giorni da un giorno di scadenza. Quando un piano è dovuto, crea un compito con le sue righe; lo stesso giorno non ne crea mai due.
- **Storico** dice, per ogni articolo in ogni posizione, quando è stato contato l’ultima volta e quanti conteggi erano esatti.

Una riga contata è un conteggio dei *Conteggi di magazzino*: attende chi può approvare le rettifiche, e solo un conteggio approvato cambia un saldo, applicando esattamente la sua differenza e solo se il magazzino non si è mosso da allora. Un compito ancora aperto oltre i giorni di ritardo dell’azienda genera un avviso nella posta in arrivo, che apre questa pagina; termina quando il compito è completato.

<!-- anchor: user.money.amounts -->
### Come sono mostrati gli importi

**Destinatari:** Tutti

Vuole leggere una cifra senza dubitare di che cosa comprenda.

**Da sapere**

- Gli importi usano la valuta del Suo spazio e il Suo formato numerico. Una fattura conserva la valuta in cui è stata emessa.
- Sull'estratto, gli addebiti hanno il segno meno, i pagamenti e i crediti il segno più. Un saldo in rosso è denaro che Lei deve.
- Quando un prezzo include l'IVA, lo dice, ad esempio «IVA 20 % incl.». Il PDF della fattura elenca l'IVA contenuta.
- Se il Suo spazio non applica l'IVA, non viene mostrata alcuna IVA.
- I giorni sono mostrati in giorni interi e mezze giornate.

**Vedi anche:** [Leggere il proprio estratto](#leggere-il-proprio-estratto) · [Le Sue fatture](#le-sue-fatture)

<!-- anchor: user.money.finances -->
### Le Sue finanze in tutti gli spazi

**Destinatari:** Membro

Appartiene a più spazi e vuole tutte le Sue fatture, i Suoi pagamenti e i Suoi solleciti in un unico posto.

<p><img src="images/user-money-finances.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Apra [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/me/data?view=finances) in Io: si trovano nella pagina **I miei dati**, che si apre dalla Sua foto. Dalle finanze di uno spazio vi porta anche la scheda **Le sue finanze in tutti gli spazi**.
2. Scelga **Da pagare**, **Pagate**, **Pagamenti** o **Solleciti**.
3. Se appartiene a più attività, ne tocchi una sulla stessa riga per vedere solo i suoi documenti. Il periodo e il tipo di documento stanno sopra, in fondo alla riga.
4. Tocchi una fattura per aprirla nella sua attività. **Paga** serve a pagarla online; nel suo menu a tre puntini, **Ho pagato** segnala che l'ha pagata in altro modo. Su un telefono anche **Paga** si trova in quel menu.

**Da sapere**

- **Da pagare** mette per primo ciò che è scaduto, poi ciò che resta da pagare. Mostra «Niente da pagare — è in regola» quando non deve nulla.
- **Il suo credito** viene lì per ultimo: le note di credito che un'azienda deve ancora rimborsarLe, ciascuna con quanto ne resta, e la loro somma sopra l'elenco. Una che ha solo ridotto una fattura che Lei non aveva pagato si trova sotto **Pagate** e riporta **Detratta dalla fattura**.
- **Solleciti** elenca i solleciti ricevuti, con il loro livello.
- Cronologia completa, utilizzo e altri server sono raggiungibili dalla stessa schermata.
- Una fattura ancora da pagare mostra **Riferimento da indicare**: il riferimento stampato sulla fattura, fissato alla sua emissione. Lo copi con il pulsante di copia e lo indichi nel bonifico, perché l'azienda trovi il Suo pagamento sul proprio estratto conto. Una fattura più vecchia, o di un server che non lo indica, non ne mostra nessuno.
- Quando sceglie **Ho pagato**, la conferma chiede il **Giorno del bonifico**: oggi, nel fuso orario dell'azienda, salvo che Lei lo cambi. Un giorno ancora a venire viene rifiutato.

**Vedi anche:** [Le Sue fatture](#le-sue-fatture)

<!-- anchor: user.money.finances.billed -->
### Fatture che un'azienda ha emesso a Suo nome come cliente

**Destinatari:** Membro

Un'azienda che Le fattura può darLe un codice, così che legga ciò che Le fattura dal Suo account, senza unirsi all'azienda.

**Passaggi**

1. Apra [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/me/data?view=finances), tocchi i tre puntini in alto e scelga **Usare un codice di fatturazione**.
2. Inserisca il codice e scelga **Verificare il codice**. Vede quale azienda La invita e a nome di chi emette le fatture.
3. Scelga **Accettare**. Le fatture compaiono sotto **Fatturato come cliente**.

**Da sapere**

- Le fatture sono elencate per azienda e per debitore: chi acquista a titolo personale e per un'azienda ha due elenchi, e due debitori di una stessa azienda non vengono mai sommati. Gli importi di valute diverse non vengono sommati nemmeno.
- Queste fatture non sono conteggiate con ciò che deve come membro e non compaiono nei Suoi elenchi di membro né nelle esportazioni.
- Un codice che non può essere usato (errato, scaduto, ritirato o già preso da un altro account) riceve sempre la stessa risposta: ne chieda uno nuovo all'azienda.
- Accettare non La rende membro dell'azienda. L'azienda può terminare l'accesso, e anche Lei; alla fine non viene cancellato nulla.
- Se ha pagato, scelga **Dichiari come pagato** accanto al debitore e confermi: le fatture aperte vengono dichiarate pagate per quel debitore, e l'azienda conferma il pagamento. Se l'azienda rifiuta, viene mostrato il motivo e non viene registrato nulla; se la risposta va persa, dichiari di nuovo.
- Per pagare online, scelga **Paga** accanto al debitore e confermi: il pagamento si apre per quel debitore per quanto le sue fatture aperte devono ancora, presso il fornitore di pagamenti dell'azienda. Se l'azienda non accetta pagamenti online, Le viene detto; un pagamento interrotto può essere ripreso dalle stesse fatture.

**Vedere anche:** [Le Sue finanze in tutti gli spazi](#le-sue-finanze-in-tutti-gli-spazi)

<!-- anchor: user.money.finances.standalone -->
### Pagare fatture senza mese

**Destinatari:** Membro

Un'azienda Le ha emesso fatture che non appartengono ad alcun mese. Paghi ciascuna con il proprio pulsante **Paga**, oppure più d'una insieme.

**Passaggi**

1. Apra [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/me/data?view=finances) e spunti le fatture senza mese che vuole pagare insieme. Appartengono a un'azienda e a una valuta.
2. La pagina indica quante ne ha spuntate e il loro totale: accanto all'elenco su uno schermo largo, sotto su un telefono. Scelga **Paga** per pagare online, oppure **Ho pagato** se ha già pagato in altro modo.
3. La conferma elenca le fatture e un solo totale. Confermi: si apre un pagamento oppure viene inviata una sola dichiarazione.

**Da sapere**

- Le fatture senza mese e quelle mensili non si pagano mai insieme: spuntato un tipo, l'altro non si può spuntare, e una riga lo dice. Se l'azienda rifiuta comunque una miscela, Lei ne è informato e non viene addebitato nulla.
- L'importo è ciò che le fatture devono ancora. Se è cambiato, aggiorni e riprovi.
- Se la risposta si è persa per strada, scelga di nuovo **Paga**: è lo stesso pagamento, ritrovato, mai un secondo. Un pagamento figura come pagato solo quando l'azienda lo ha ricevuto.
- Il denaro è contabilizzato nel mese in cui arriva. Ciò che una fattura non assorbe resta un Suo credito presso l'azienda finché non viene assegnato.
- Un'azienda il cui servizio di pagamento è troppo vecchio lo dice prima di inviare qualunque cosa.

**Vedere anche:** [Le Sue finanze tra spazi](#le-sue-finanze-in-tutti-gli-spazi)

<!-- anchor: user.money.businesses -->
### Le attività a colpo d'occhio

**Destinatari:** Amministratore · Proprietario

Si dirigono o si gestiscono una o più attività e si vuole vedere, da Io, ciò che ciascuna è ancora in credito e ciò che ciascuna deve pagare.

**Passaggi**

1. Aprire [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/me/data?view=finances) in Io.
2. Scegliere **Le mie attività**, accanto a **Solleciti**. La scelta compare se è consentito leggere le finanze di un'attività. Ogni attività ha una scheda con un blocco per valuta: **Da incassare**, **Dichiarato, in attesa di conferma**, **Ricevuto, non ancora abbinato** e **In attesa di approvazione**.
3. Toccare un importo per vedere le fatture che lo compongono, **Mostra altro** se ce ne sono altre, e toccare una fattura per aprirla nella sua attività.
4. Sotto **Da pagare**, **Fornitori** e **Spese dovute ai membri** sono elencati a parte; toccarne uno per vedere gli obblighi che lo compongono.

**Da sapere**

- Le valute non vengono mai sommate e nulla viene compensato con ciò che l'attività deve. Un rimborso dovuto ai clienti (**Rimborsi dovuti ai clienti**) è una riga a sé.
- Un importo da pagare sospeso fa parte di ciò che resta, non si aggiunge.
- Un'attività che non ha potuto essere letta lo dice, con **Riprovare**; non significa che non sia dovuto nulla. Un'attività di cui non è consentito leggere le finanze non compare.
- Essere cliente di un'attività non dà accesso ai suoi dati. Aprire una riga porta solo all'attività: ciò che vi si può fare dipende dal ruolo.

**Vedi anche:** [Le finanze in tutti gli spazi](#le-sue-finanze-in-tutti-gli-spazi)

<!-- anchor: user.money.invoicing -->
### La fatturazione in sintesi

**Destinatari:** Amministratore fatturazione · Proprietario

Emette e sollecita le fatture di tutto lo spazio e vuole sapere da dove cominciare.

<p><img src="images/user-money-invoicing--summary.en.b37e2c0fb.jpg" width="280"></p>

*Da incassare*

<details>
<summary>Schermata completa (in inglese)</summary>

<p><img src="images/user-money-invoicing.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Passaggi**

1. Apra [Fatturazione](https://fdittgen-png.github.io/deskilo/#/invoices).
2. Legga **Da incassare**: cosa è **Scaduto** e cosa è **Non ancora scaduto**.
3. Proceda in **Da fare**: ogni voce si apre con **Vedi**, finché indica **È tutto in ordine.**
4. Sotto, legga i clienti e le loro fatture; tocchi **Nuova** per una sola fattura e **Altro** per gli altri strumenti.

**Da sapere**

- Una fattura non si modifica né si cancella. Una sbagliata si corregge con una fattura sostitutiva.
- Tutta la routine, dalla fatturazione del mese all'abbinamento dei pagamenti e al pagamento delle note di credito, è nel capitolo 08: cominci da [La schermata Fatturazione](#la-schermata-fatturazione).

**Vedi anche:** [Fatturare il mese](#fatturare-il-mese) · [Regole di sollecito](#regole-di-sollecito)

<!-- anchor: user.space.overview -->
## Il suo spazio, configurato da Lei (Impostazioni dello spazio)

Questo capitolo è per chi gestisce uno spazio: proprietari, comproprietari e gli amministratori a cui affidano le impostazioni. Qui disegna i piani, decide chi può entrare e quando, sceglie quali funzionalità esistono, dà allo spazio il suo aspetto e le sue parole, e ne prende una copia completa.

In questo capitolo:
- [Disegnare piani, stanze e scrivanie](#editor-dello-spazio-aggiungere-rinominare-ed-eliminare-piani)
- [Invitare le persone con l'ID dello spazio di lavoro](#lid-dello-spazio-di-lavoro)
- [Indicare quando lo spazio è aperto](#giorni-di-apertura)
- [Attivare e disattivare le funzionalità](#attivare-o-disattivare-interi-processi)
- [Compilare le impostazioni dello spazio di lavoro](#paese)
- [Dare allo spazio i suoi colori e le sue parole](#terminologia)
- [Decidere chi può fare che cosa](#la-matrice-dei-ruoli)
- [Gestire un tablet a muro e i badge](#modalità-chiosco-un-tablet-a-muro-per-il-check-in)
- [Tenere una biblioteca di documenti](#aggiungere-un-documento-alla-biblioteca)
- [Esportare e importare lo spazio](#esportare-lo-spazio-xml)

> **Consiglio** La maggior parte delle schermate di questo capitolo si trova nel menu sotto **Spazio di lavoro**, **Disponibilità**, **Funzionalità** e **Ruoli**. Ogni voce compare solo a chi ha il permesso necessario, e alcune solo finché la loro funzionalità è attiva. Un amministratore vede queste schermate solo se il proprietario gli ha dato il permesso nella matrice dei ruoli.

<!-- anchor: user.space.editor.levels -->
### Editor dello spazio: aggiungere, rinominare ed eliminare piani

**Destinatari:** Proprietario · Amministratore

Vuole dare all'edificio i suoi piani, nell'ordine che le persone si aspettano. L'**Editor dello spazio** elenca tutti i piani dello spazio.

<p><img src="images/user-space-editor-levels.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Editor dello spazio](https://fdittgen-png.github.io/deskilo/#/editor), oppure tocchi **Modifica spazio** nella schermata Prenota.
2. Tocchi **Aggiungi piano**, digiti il nome e tocchi **Salva**.
3. Trascini la maniglia a sinistra di un piano per cambiarne l'ordine.
4. Tocchi i tre puntini (**Azioni del piano**) per **Rinomina** o **Elimina** un piano.
5. Tocchi un piano per disegnarci sopra.

**Da sapere**

- Eliminare un piano rimuove tutti gli uffici, le scrivanie e i posti che contiene. La conferma indica che cosa succede alle prenotazioni che li riguardano.
- La riga sotto ogni piano indica se è **Prenotabile per intero** o **Non prenotabile per intero**.
- Senza alcun piano l'editor mostra **Ancora nessun piano. Aggiunga il primo piano del suo spazio.**

**Vedi anche:** [Prenotare un intero piano](#permettere-ai-membri-di-prenotare-un-intero-piano) · [Disegnare stanze, scrivanie e posti](#disegnare-stanze-scrivanie-e-posti)

<!-- anchor: user.space.editor.level-booking -->
### Permettere ai membri di prenotare un intero piano

**Destinatari:** Proprietario · Amministratore

Vuole che una squadra possa prendere un piano completo per un giorno.

<p><img src="images/user-space-editor-level-booking.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Nell'[Editor dello spazio](https://fdittgen-png.github.io/deskilo/#/editor), tocchi il pulsante dei livelli sulla riga del piano.
2. Attivi **Prenotabile per intero**.
3. Digiti il **Prezzo per mezza giornata**.
4. Tocchi **Salva**.

**Da sapere**

- Il pulsante dei livelli è pieno quando il piano è prenotabile per intero.
- Prenotare un intero piano, ufficio o scrivania richiede anche la funzionalità **Prenotazioni di tavolo, ufficio e piano**. Ogni membro deve avere il diritto di prenotare un piano; gli amministratori lo hanno automaticamente. Vedi [Un interruttore di funzionalità](#un-interruttore-di-funzionalità).

**Vedi anche:** [Proprietà di uffici e scrivanie](#dare-un-nome-a-un-ufficio-o-a-una-scrivania-e-fissarne-il-prezzo)

<!-- anchor: user.space.editor.rooms -->
### Disegnare stanze, scrivanie e posti

**Destinatari:** Proprietario · Amministratore

Vuole che la piantina sullo schermo assomigli al piano reale. Tutto sta dentro una stanza: disegna una stanza, ci mette le scrivanie, poi mette i posti sulle scrivanie.

<p><img src="images/user-space-editor-rooms.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra un piano dall'[Editor dello spazio](https://fdittgen-png.github.io/deskilo/#/editor). Un piano vuoto propone **Disegna la prima stanza**.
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

**Vedi anche:** [Proprietà del posto](#configurare-un-posto) · [Trasparenza dei tavoli](#trasparenza-dei-tavoli)

<!-- anchor: user.space.editor.office -->
### Dare un nome a un ufficio o a una scrivania e fissarne il prezzo

**Destinatari:** Proprietario · Amministratore

Vuole che una stanza o una scrivania abbia un nome proprio e si possa prenotare in blocco.

<p><img src="images/user-space-editor-office.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Selezioni l'ufficio o la scrivania sul piano e tocchi **Proprietà**.
2. Modifichi **Nome dell'ufficio** (o **Nome della scrivania**).
3. Attivi **Prenotabile per intero** se qualcuno può riservarlo per intero, con tutto ciò che contiene.
4. Digiti il **Prezzo per mezza giornata** che compare.
5. Tocchi **Salva**.

**Da sapere**

- Il campo del prezzo compare solo finché l'interruttore è attivo.
- Una stanza prenotabile per intero si può riservare solo finché nulla al suo interno è prenotato.

**Vedi anche:** [Prenotare un intero piano](#permettere-ai-membri-di-prenotare-un-intero-piano) · [Proprietà del posto](#configurare-un-posto)

<!-- anchor: user.space.rental -->
### Affittare uno spazio

**Destinatari:** Proprietario · Amministratore fatturazione

Affitta un piano, un ufficio, un tavolo o un posto della sua attività a una società che non è membro, per un numero di ore, mezze giornate, giorni, settimane, mesi o anni, o per un tempo libero, e vuole prenotarlo e addebitarlo in un solo passaggio.

**Passaggi**

1. Attivi **Affitto di spazi** (con **Clienti fatturati**) nella pagina delle funzioni.
2. Apra [Spazi e affitti](https://fdittgen-png.github.io/deskilo/#/money/space-rental), in **Vendite e incassi** o dalla scheda **Tariffe d’affitto** nella pagina **Dati di base**, e tocchi lo spazio in **Spazi e tariffe**. **Aggiungi un prezzo** per ogni riga del suo listino: un’**Unità**, la fascia che copre (**Da**, **A**; una **A** vuota non ha fine), **Per unità** o **In tutto**, e il suo **Prezzo**. Per esempio: giorno 1–4 a 120 € ciascuno, giorno da 5 a 100 € ciascuno, settimana da 1 a 450 € ciascuna.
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
- Con **Affitta e fattura**, la fattura di un affitto ripetuto prende le date del mese della prima. Le date successive aspettano: quando arriva il loro giorno, il cliente è sotto **Da fare** in [Fatturazione](https://fdittgen-png.github.io/deskilo/#/invoices).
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

<p><img src="images/user-space-editor-seat.it.b8fa17aa9.jpg" width="280"></p>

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

**Vedi anche:** [Check-in con badge NFC](#check-in-con-badge-nfc)

<!-- anchor: user.workspace.code -->
### L'ID dello spazio di lavoro

**Destinatari:** Proprietario · Amministratore

Vuole che le persone trovino il suo spazio e chiedano di unirsi. La schermata **ID dello spazio e QR** mostra l'invito per i membri: un codice QR e l'ID che contiene.

<p><img src="images/user-workspace-code.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [ID dello spazio e QR](https://fdittgen-png.github.io/deskilo/#/workspace-code). Viene mostrata la scheda **Invito membro**.
2. Tocchi **Copia ID** per incollare l'ID dove vuole, oppure **Condividi come PNG** per stampare o affiggere il codice QR.
3. Per scegliere un ID facile da ricordare, tocchi **Cambia l'ID dello spazio**, digiti da 4 a 20 lettere o cifre e tocchi **Salva**.

**Da sapere**

- L'ID è unico in tutto DesKilo. Se è già in uso, o non ha da 4 a 20 lettere o cifre, l'app indica *ID rifiutato*.
- Chi scansiona il codice o digita l'ID chiede di unirsi come membro. Nessuno entra senza approvazione.
- Quando cambia l'ID, il vecchio smette di funzionare. Stampi di nuovo il codice QR.
- La scheda **Invito amministratore** è riservata a proprietari e comproprietari.

**Vedi anche:** [Invito amministratore](#invitare-un-amministratore) · [Invitare qualcuno](#invitare-qualcuno-con-un-messaggio)

<!-- anchor: user.workspace.code.admin -->
### Invitare un amministratore

**Destinatari:** Proprietario

Vuole coinvolgere una persona che l'aiuterà a gestire lo spazio. La scheda **Invito amministratore** le dà un codice per una sola persona.

<p><img src="images/user-workspace-code-admin.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [ID dello spazio e QR](https://fdittgen-png.github.io/deskilo/#/workspace-code) e tocchi **Invito amministratore**.
2. Consegni il codice, o il suo QR, alla persona a cui è destinato.
3. Per il prossimo amministratore, tocchi **Nuovo codice amministratore**.

**Da sapere**

- Il codice ammette una sola persona come amministratore, poi scade.
- Non esiste un invito per proprietari. Solo un proprietario può concedere la proprietà, in **Membri e piani**.

**Vedi anche:** [L'ID dello spazio di lavoro](#lid-dello-spazio-di-lavoro) · [La matrice dei ruoli](#la-matrice-dei-ruoli)

<!-- anchor: user.workspace.code.invite -->
### Invitare qualcuno con un messaggio

**Destinatari:** Proprietario · Amministratore

Vuole inviare un invito cordiale e già pronto invece di un semplice codice.

<p><img src="images/user-workspace-code-invite.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In [ID dello spazio e QR](https://fdittgen-png.github.io/deskilo/#/workspace-code), tocchi **Invita qualcuno**.
2. Compili **Nome (facoltativo)**, **Cognome (facoltativo)** e, se vuole, il numero di telefono.
3. Sotto **Ruoli all'arrivo**, tocchi i ruoli che questa persona deve ricevere quando si unisce.
4. Scelga la **Lingua del messaggio**.
5. Lo invii con **WhatsApp**, **SMS** o **Condividi…**.

**Da sapere**

- Il messaggio spiega i passaggi: scaricare l'app, creare un account, unirsi. È scritto nella lingua che sceglie e parte da quella impostata come [Lingua dello spazio](#lingua-dello-spazio).
- Ogni messaggio porta il suo codice personale. Può scrivere un testo suo sotto [Messaggio d'invito](#messaggio-dinvito).

**Vedi anche:** [L'ID dello spazio di lavoro](#lid-dello-spazio-di-lavoro)

<!-- anchor: user.workspace.availability.open-weekdays -->
### Giorni di apertura

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che lo spazio sia aperto solo nei giorni in cui lavorate. La schermata **Disponibilità** inizia con i giorni della settimana.

<p><img src="images/user-workspace-availability--open-weekdays.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Disponibilità](https://fdittgen-png.github.io/deskilo/#/availability).
2. Sotto **Giorni di apertura**, tocchi un giorno per aprirlo o chiuderlo.

**Da sapere**

- Almeno un giorno della settimana deve restare aperto.
- Una prenotazione che tocca un giorno chiuso viene rifiutata, e la piantina disegna quel giorno come chiuso.

**Vedi anche:** [Giorni di chiusura](#giorni-di-chiusura) · [Granularità](#granularità)

<!-- anchor: user.workspace.availability.granularity -->
### Granularità

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che le prenotazioni seguano un ritmo adatto al suo spazio: mezze giornate, giornate intere o l'orario che preferisce.

<p><img src="images/user-workspace-availability--granularity.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Disponibilità](https://fdittgen-png.github.io/deskilo/#/availability).
2. Sotto **Granularità delle prenotazioni**, scelga la forma di una prenotazione.

**Da sapere**

- Le scelte sono **Fascia oraria libera**, **Slot di 5 minuti**, **Slot di 15 minuti**, **Slot di 30 minuti**, **Slot di 1 ora**, **Mezze giornate (mattina e pomeriggio)**, **Solo giornate intere** e **Orari reali (da–a esatto, mezze/giornate come scorciatoie)**. **Orari reali** compare quando la funzionalità **Orario di lavoro** è attiva.
- La piantina, la scheda di prenotazione, un codice scansionato e il chiosco offrono solo ciò che la granularità consente.

**Vedi anche:** [Orari di lavoro](#orari-di-lavoro)

<!-- anchor: user.workspace.availability.working-hours -->
### Orari di lavoro

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che una mattina, un pomeriggio e una giornata significhino la stessa cosa ovunque.

<p><img src="images/user-workspace-availability--working-hours.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Disponibilità](https://fdittgen-png.github.io/deskilo/#/availability).
2. Sotto **Orari di lavoro**, tocchi **Inizio giornata**, **Limite di mezza giornata** e **Fine giornata** e imposti ogni orario.
3. Con la granularità *Orari reali*, imposti anche **Ore fatturate come mezza giornata** e **Ore fatturate come giornata intera**.

**Da sapere**

- Le fasce di mezza giornata e di giornata intera nelle prenotazioni, nel check-in e nella fatturazione seguono questi orari.
- La piccola etichetta sotto il titolo indica se gli orari sono quelli predefiniti del prodotto, provengono da un modello o sono i suoi. **Ripristina il modello** e **Ripristina il valore predefinito** li riportano indietro.
- La giornata deve procedere in ordine: inizio, poi limite di mezza giornata, poi fine.
- Questa sezione fa parte della funzionalità **Orari di lavoro**.

**Vedi anche:** [Fuori dagli orari di apertura](#fuori-dagli-orari-di-apertura)

<!-- anchor: user.workspace.availability.closure-days -->
### Giorni di chiusura

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole chiudere lo spazio per una festa, una settimana d'agosto o il giorno in cui viene l'idraulico, senza che nessuno prenoti.

<p><img src="images/user-workspace-availability--closure-days.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Disponibilità](https://fdittgen-png.github.io/deskilo/#/availability) e vada a **Giorni di chiusura**.
2. Tocchi **Aggiungi giorno di chiusura**, scelga la data e, se vuole, un **Motivo (facoltativo)**.
3. Per rimuoverne uno, tocchi il cestino accanto.

**Da sapere**

- Una prenotazione in un giorno di chiusura viene rifiutata e il motivo viene mostrato.
- I giorni già fatturati non possono essere trasformati in giorni di chiusura dal generatore dei giorni festivi.

**Vedi anche:** [Giorni festivi](#giorni-festivi)

<!-- anchor: user.workspace.availability.public-holidays -->
### Giorni festivi

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole inserire in un colpo solo i giorni festivi di un intero anno come giorni di chiusura.

**Passaggi**

1. In [Disponibilità](https://fdittgen-png.github.io/deskilo/#/availability), sotto **Giorni di chiusura**, tocchi **Aggiungi i giorni festivi**.
2. Usi le frecce per scegliere l'anno. La scheda elenca le date che diventerebbero giorni di chiusura.
3. Tocchi il pulsante in basso per crearli.
4. Preferisce un elenco di dati aperti? Tocchi **Importa i giorni festivi (dati aperti)**, scelga la regione e confermi.

**Da sapere**

- Nulla viene creato prima della sua conferma, e i giorni già presenti sono contrassegnati.
- I mesi già fatturati vengono saltati.
- Queste voci compaiono quando la funzionalità **Giorni festivi** è attiva. **Importa i giorni festivi (dati aperti)** richiede anche la funzionalità **Importa i giorni festivi**.
- Reimportare lo stesso anno e la stessa regione mostra prima cosa ha cambiato la fonte open data: giorni rinominati, giorni non più indicati (restano finché non li rimuove) e date indicate due volte. I Suoi giorni di chiusura non vengono mai sovrascritti, e i giorni nuovi partono non selezionati così una festività in cui resta aperto resta aperta. Ogni giorno importato mostra fonte, anno, regione e ultima conferma.

**Vedi anche:** [Giorni di chiusura](#giorni-di-chiusura)

<!-- anchor: user.workspace.availability.policies -->
### Regole di prenotazione

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole allentare o rendere più severe le regole di prenotazione. Ciò che imposta qui vale per ogni modo di prenotare: l'app, un codice scansionato e il chiosco.

<p><img src="images/user-workspace-availability--policies.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Disponibilità](https://fdittgen-png.github.io/deskilo/#/availability) e vada a **Regole di prenotazione**.
2. Attivi o disattivi le regole che desidera.
3. Sotto **Fuori dagli orari di apertura** e **Limiti di prenotazione**, imposti il resto.

**Da sapere**

- I due interruttori sono disattivati per impostazione predefinita.
- Questa sezione fa parte della funzionalità **Regole di prenotazione**.
- La riga **Cosa distingue la pianta** sotto spiega gli stati che i membri vedono sulla piantina.

**Vedi anche:** [Consentire prenotazioni passate](#consentire-prenotazioni-passate) · [Gli amministratori possono fare il check-out dei membri](#gli-amministratori-possono-fare-il-check-out) · [Limiti di prenotazione](#limiti-di-prenotazione)

<!-- anchor: user.workspace.availability.allow-past -->
### Consentire prenotazioni passate

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che i membri possano registrare una prenotazione a posteriori, per uno spazio che annota le presenze in un secondo momento.

**Passaggi**

1. In [Disponibilità](https://fdittgen-png.github.io/deskilo/#/availability), sotto **Regole di prenotazione**, attivi **Consenti prenotazioni passate**.

**Da sapere**

- Se è disattivato, una prenotazione già terminata in un giorno precedente viene rifiutata.
- Prenotare una fascia precedente nello stesso giorno è sempre consentito.

**Vedi anche:** [Regole di prenotazione](#regole-di-prenotazione)

<!-- anchor: user.workspace.availability.admin-checkout -->
### Gli amministratori possono fare il check-out

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che il personale chiuda la sala la sera e termini i check-in dimenticati.

**Passaggi**

1. In [Disponibilità](https://fdittgen-png.github.io/deskilo/#/availability), sotto **Regole di prenotazione**, attivi **Gli amministratori possono fare il check-out dei membri**.

**Da sapere**

- Se è disattivato, il check-out è strettamente personale.
- Se è attivo, un amministratore può terminare il check-in in corso di un membro.

**Vedi anche:** [Regole di prenotazione](#regole-di-prenotazione)

<!-- anchor: user.workspace.availability.outside-hours -->
### Fuori dagli orari di apertura

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole stabilire che cosa succede quando qualcuno arriva presto o si ferma fino a tardi. Una sola risposta vale per ogni granularità.

<p><img src="images/user-workspace-availability--outside-hours.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In [Disponibilità](https://fdittgen-png.github.io/deskilo/#/availability), trovi **Fuori dagli orari di apertura**.
2. Scelga **Vietato**, **Solo spontaneo**, **Gratis** o **A pagamento**.

**Da sapere**

- **Vietato**: nulla fuori orario, nessuna prenotazione in anticipo, nessun accesso spontaneo.
- **Solo spontaneo**: i check-in senza prenotazione restano possibili, compreso lo straordinario serale, ma la prenotazione in anticipo fuori orario viene rifiutata.
- **Gratis**: consentito, mai conteggiato e mai addebitato.
- **A pagamento**: consentito e conteggiato come un normale utilizzo, tranne nei giorni in cui il membro ha già una prenotazione ordinaria.
- Una prenotazione che tocca gli orari di lavoro è una prenotazione ordinaria.

**Vedi anche:** [Orari di lavoro](#orari-di-lavoro)

<!-- anchor: user.workspace.availability.limits -->
### Limiti di prenotazione

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole stabilire con quanto anticipo si può prenotare, quanto può essere breve o lunga una prenotazione e quante se ne possono avere contemporaneamente.

<p><img src="images/user-workspace-availability--limits.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In [Disponibilità](https://fdittgen-png.github.io/deskilo/#/availability), trovi **Prenotazioni simultanee per membro** e usi i pulsanti meno e più.
2. Sotto **Limiti di prenotazione**, imposti **Orizzonte di prenotazione**, **Serie più lunga**, **Durata minima** e **Durata massima**.

**Da sapere**

- **Serie più lunga** è quanti giorni dopo la prima prenotazione può durare una prenotazione ricorrente (180 giorni se non lo cambia). Una fine successiva viene rifiutata.
- **Prenotazioni simultanee per membro** è il numero di prenotazioni sovrapposte che un membro può avere. Con 1 si ha un solo posto alla volta.
- Una prenotazione termina nel giorno in cui inizia, quindi una giornata intera è il massimo possibile.
- Il minimo non può superare il massimo, altrimenti nessuna prenotazione verrebbe accettata. La schermata la avvisa.
- Ogni rifiuto indica il limite e il suo valore.

**Vedi anche:** [Regole di prenotazione](#regole-di-prenotazione)

<!-- anchor: user.features.processes -->
### Attivare o disattivare interi processi

**Destinatari:** Proprietario · Comproprietario

Vuole una visione d'insieme di ciò che lo spazio sa fare e attivare un'intera area in un colpo solo. La schermata **Funzionalità** si apre con una scheda per ogni processo aziendale.

<p><img src="images/user-features-processes.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Funzionalità](https://fdittgen-png.github.io/deskilo/#/features). Viene mostrata la vista **Processi**.
2. Legga ogni scheda: il suo stato, quanti sottoprocessi sono attivi e quante funzionalità sono attive.
3. Apra una scheda e tocchi **Attiva** o **Disattiva** per l'intero processo o per un sottoprocesso.
4. Legga l'anteprima, poi confermi.

**Da sapere**

- Una scheda è **Attiva** quando tutte le sue funzionalità sono operative, **Parziale** quando solo alcune lo sono, **Disponibile** quando nessuna è ancora attiva e **Richiede attenzione** quando una funzionalità è attiva ma attende un prerequisito disattivato.
- I filtri **Tutti**, **Attiva**, **Disponibile** e **Richiede attenzione** restringono le schede, e **Cerca processi e funzionalità** raggiunge tutto.
- L'anteprima elenca ciò che viene attivato, ciò che è **Necessarie anche** da un altro processo e ciò che è già attivo. Disattivare qualcosa di cui altre funzionalità hanno bisogno viene rifiutato finché non sceglie che cosa ne sarà di loro.

**Vedi anche:** [Un interruttore di funzionalità](#un-interruttore-di-funzionalità)

<!-- anchor: user.features.switch -->
### Un interruttore di funzionalità

**Destinatari:** Proprietario · Comproprietario

Vuole attivare o disattivare una singola funzionalità.

<p><img src="images/user-features-switches.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Funzionalità](https://fdittgen-png.github.io/deskilo/#/features) e tocchi **Interruttori**.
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

**Vedi anche:** [Attivare o disattivare interi processi](#attivare-o-disattivare-interi-processi)

<!-- anchor: user.workspace.settings.business-kind -->
### Che tipo di attività è?

**Destinatari:** Proprietario · Amministratore con il permesso

Gestisce uno studio, un ambulatorio o un salone invece di uno spazio di coworking e vuole che l’app si adatti. La guida di configurazione lo chiede al primo passo; qui può cambiarlo più tardi.

<p><img src="images/user-workspace-settings--business-kind.it.b800f8256.jpg" width="280"></p>

**Passaggi**

1. Apra [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=business), sezione **Attività**.
2. Tocchi **Che tipo di attività è?**, scelga un tipo e, se l’attività è più cose, spunti altri tipi sotto (facoltativo).
3. Legga gli elenchi **Si attiva** e **Si disattiva**, tolga la spunta a ciò che non vuole e tocchi **Usa questo**. Se l’azienda dà lezioni o appuntamenti, la scheda chiede anche [Quali corsi e sedute offre?](Guida-di-avvio#quali-corsi-e-sedute-offre)

**Da sapere**

- Ogni tipo ha ciò che serve al primo giorno: servizi con categorie e prezzi, **Clienti fatturati**, fatture del mese e **Fatture singole**, **Note di credito sulle fatture**, **Gestione IVA**, **Acquisti** e **Scorte dalle spese**. **Studio**, **Ambulatorio**, **Salone** e **Impresa di servizi** hanno anche il pagamento online, i messaggi e una pagina pubblica.
- Con **Lezioni e appuntamenti**, i membri prenotano le lezioni dell’orario ([Lezioni](#lezioni)) e, con **Appuntamenti**, un’ora libera ([Appuntamenti](#prenota-un-appuntamento)); può anche prenotare per un cliente ([Prenotare per un cliente](#prenotare-per-un-cliente)). Con **Carnet di sessioni**, vende carnet, prove e sessioni singole con la loro fattura ([Carnet e abbonamenti](#carnet-e-abbonamenti)).
- Un tipo senza posti disattiva tutto ciò che riguarda i posti — sedute, planimetria, chiosco, sale. Ciò che resta figura sotto **Resta attivo**.
- Nulla cambia prima di **Salva**; **Annulla** lascia tutto com’è. Scegliere un tipo più tardi propone di nuovo e non cambia mai nulla in silenzio.
- Una funzione non ancora stabile si attiva solo se la spunta; altrimenti la attivi più tardi in **Funzioni**.
- Il coworking propone i suoi posti, e disattivare i posti non cancella nulla: li riattivi e planimetria e prenotazioni tornano.

- **Libero professionista** è per una persona che vende servizi ai clienti: tiene disattivati i luoghi e attiva la fatturazione, i clienti di fatturazione, i preventivi e gli acquisti, mai un fornitore, i messaggi o una pagina pubblica.
- **Negozio** è per un’attività che acquista, tiene a magazzino e vende merce. Tiene disattivati i luoghi e propone il magazzino (ricezione, prelievo, lotti per data, punti di riordino), i servizi come catalogo, gli acquisti e gli ordini. Sceglie anche il **tipo di negozio** — alimentari, panificio, macelleria, fiorista, negozio di quartiere, ingrosso o altro negozio: cambia le parole e gli esempi, mai ciò che fa l’app. Se vende a peso, attivi **La merce si vende a peso** nelle impostazioni del magazzino: un nuovo articolo viene allora proposto in chilogrammi. La cassa (**Scontrini di cassa**, **Sessioni di cassa e chiusura della giornata**) è proposta a ogni negozio e attivata in Francia, Germania, Spagna e Regno Unito, i paesi in cui l’app ha una cassa; i tag RFID sono offerti, mai proposti.
- **Associazione** è per un club, un’associazione o una cooperativa. Tiene disattivati i luoghi e propone una quota per membro, le fatture, gli acquisti, i messaggi, i documenti e gli eventi. Una spesa o un pagamento attende una decisione; chi è solo decide da solo.
- Me indica il tipo che ciascuna delle sue attività ha scelto, accanto al paese e alla valuta.
- La stessa sezione ha la riga **Icona dell’azienda**, un’immagine o lettere che accompagnano il suo nome: veda [Icona dell’azienda](#icona-dellazienda).

**Vedi anche:** [Funzioni](#attivare-o-disattivare-interi-processi)

<!-- anchor: user.workspace.settings.country -->
### Paese

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che lo spazio sappia dove ha sede. **Spazio di lavoro** mostra l'elenco delle sue sezioni: su un computer l'elenco resta accanto alla sezione che sta leggendo; su un telefono viene prima l'elenco e una sezione si apre al suo posto.

<p><img src="images/user-workspace-settings--country.it.b800f8256.jpg" width="280"></p>

**Passaggi**

1. Apra [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=general), sezione **Informazioni generali**.
2. Scelga il **Paese**.
3. Tocchi **Salva** in basso.

**Da sapere**

- Il paese propone la valuta e il fuso orario, e decide quali aliquote IVA vengono offerte.
- Quando lo spazio ha emesso un documento o registrato denaro, il paese non si può più cambiare: il salvataggio dice «La valuta e il paese sono fissati non appena lo spazio ha emesso un documento o registrato denaro. Non è stato salvato nulla.»
- **Salva** scrive insieme tutto il modulo. Se nel frattempo qualcuno ha modificato queste impostazioni, non viene salvato nulla e ciò che ha digitato resta sullo schermo.

**Vedi anche:** [Valuta e fuso orario](#valuta-e-fuso-orario)

<!-- anchor: user.workspace.settings.currency-timezone -->
### Valuta e fuso orario

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che i prezzi e i giorni siano contati come li conta il suo spazio.

<p><img src="images/user-workspace-settings--currency-timezone.it.b800f8256.jpg" width="280"></p>

**Passaggi**

1. In [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=general), sotto **Informazioni generali**, scelga la **Valuta**.
2. Cerchi il **Fuso orario** e lo scelga.
3. Tocchi **Salva**.

**Da sapere**

- La valuta viene proposta in base al paese. Può cambiarla finché lo spazio non ha emesso un documento o registrato denaro; dopo è fissata.
- Il fuso orario non è un dettaglio estetico: una giornata lavorativa, il limite di mezza giornata e un giorno di chiusura sono tutti contati in base ad esso, perciò un membro all'estero vede la giornata dello spazio e non la propria.

**Vedi anche:** [Paese](#paese)

<!-- anchor: user.workspace.settings.language -->
### Lingua dello spazio

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che gli inviti e i documenti parlino la lingua della sua comunità.

<p><img src="images/user-workspace-settings--language.it.b800f8256.jpg" width="280"></p>

**Passaggi**

1. In [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=general), sotto **Informazioni generali**, apra **Lingua dello spazio**.
2. Scelga una lingua, oppure **Lingua dell'app del mittente**.
3. Tocchi **Salva**.

**Da sapere**

- Gli inviti sono scritti per impostazione predefinita in questa lingua.
- Non è la lingua della sua app. Quella cambia solo ciò che vede Lei e si trova nelle sue impostazioni personali.

**Vedi anche:** [Messaggio d'invito](#messaggio-dinvito)

<!-- anchor: user.workspace.settings.paper -->
### Carta dei documenti

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che le sue fatture e lettere siano stampate sulla carta che usa il suo paese.

<p><img src="images/user-workspace-settings--paper.it.b800f8256.jpg" width="280"></p>

**Passaggi**

1. In [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=general), sotto **Informazioni generali**, apra **Carta dei documenti**.
2. Mantenga la carta abituale del suo paese, oppure ne scelga un'altra che questo consente.
3. Tocchi **Salva**.

**Da sapere**

- Gli Stati Uniti e il Canada stampano su Lettera USA; gli altri paesi su A4, a meno che Lei scelga Lettera USA.
- In Svizzera è offerto solo l'A4: una fattura termina con una sezione di pagamento stampata su A4.
- Su Lettera USA l'indirizzo si stampa per una busta a finestra americana n. 10 (4 1/8 × 9 1/2 pollici, una finestra a sinistra): pieghi la lettera in tre, con il pannello dell'indirizzo verso l'esterno, e la collochi in fondo alla busta. Una finestra a sinistra e una a destra indicano quest'unica finestra; il destinatario ha spazio per cinque righe; un indirizzo più lungo si stampa per intero all'inizio del testo e la finestra resta vuota.
- Una fattura mantiene la carta con cui è stata emessa. Cambiare carta cambia le fatture emesse dopo.
- Una lettera, un sollecito, un estratto conto o un rapporto si stampa sulla carta scelta al momento della stampa.
- Se lo spazio passa a un paese che non usa la carta scelta, segue la carta abituale di quel paese.

**Vedi anche:** [Paese](#paese)

<!-- anchor: user.workspace.settings.master-data -->
### Dati anagrafici

**Destinatari:** Proprietario · Amministratore con il permesso

I dati anagrafici sono gli elenchi con cui è configurata l’attività e che i suoi selettori leggono: le unità, le aliquote IVA, gli articoli, i fornitori e il resto. **Dati anagrafici** mostra ogni tipo in un unico posto, per gruppi. Ogni scheda nomina il tipo, dice in una riga che cos’è e quanti record contiene, e apre la schermata che lo modifica.

**Passaggi**

1. In [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=appearance), apra **Dati anagrafici**, oppure scelga **Dati anagrafici** sotto **Configurare lo spazio** nel menu.
2. Scriva in **Cerca** per tenere solo le schede il cui nome corrisponde.
3. Tocchi una scheda e modifichi i suoi record nella schermata che apre.

**Da sapere**

- Vede una scheda solo se può aprirne la schermata: la sua funzionalità è attiva e Lei ne ha il permesso.
- Un numero che non si può leggere lo dice, con **Riprova**; non è mai mostrato come 0.

**Vedi anche:** [Importare dati da un file](#importare-dati-da-un-file)

<!-- anchor: user.workspace.master-data.measures -->
#### Misure e imposte

**Unità di misura** con le loro conversioni, e **Aliquote IVA**. Le unità sono sempre qui, che la funzionalità **Unità di misura** sia attiva o no.

<!-- anchor: user.workspace.master-data.catalogue -->
#### Catalogo

**Articoli**, **Gruppi di articoli** e **Servizi**: ciò che l’attività tiene a magazzino e vende.

<!-- anchor: user.workspace.master-data.places -->
#### Ubicazioni e magazzino

**Ubicazioni**, dove si conservano le merci, e **Casse**: le casse al banco, ciascuna con la disposizione dei suoi tasti, e **Dispositivi**: i terminali di cassa, ciascuno collegato tramite il codice QR o il codice (vedi [Dispositivi](#dispositivi)).

**Sale delle sessioni**: vedi [Sale delle sessioni](#sale-delle-sessioni).

<!-- anchor: user.workspace.master-data.partners -->
#### Partner commerciali

**Fornitori**, **Clienti fatturati** e **Gruppi di clienti**.

<!-- anchor: user.workspace.master-data.organisation -->
#### Organizzazione

**Sedi**: gli indirizzi dell’attività e i piani di ciascuno.

**Professionisti**: vedi [Professionisti](#professionisti).

**Serie di numerazione**: come ogni registro numera i suoi documenti (prefisso, data, cifre, azzeramento del contatore), quando la funzione **Serie di numerazione** è attiva e ha **Gestire tariffe e regole di fatturazione**. La scheda apre [Serie di numerazione](https://fdittgen-png.github.io/deskilo/#/settings/number-sequences).

**Politiche di conservazione** e **Archivi di dati**, quando l’attività tiene i propri registri della privacy (vedi [Registri della privacy](#registri-della-privacy)).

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

**Vedi anche:** [Professionisti](#professionisti)

<!-- anchor: user.sessions.practitioners -->
### Professionisti

**Destinatari:** Amministratore · Proprietario

Tiene chi svolge le sessioni, i servizi di ciascuno e quando lavora.

**Passaggi**

1. Apra **Dati anagrafici** e tocchi **Professionisti**.
2. Tocchi **Aggiungi un professionista**, compili **Nome mostrato** e **Qualche riga di presentazione**, e scelga i **Servizi offerti**. Se la persona è forse già qui, il modulo lo dice: [Chi è già qui](#chi-è-già-qui).
3. Aggiunga orari ed eccezioni (sotto) e salvi.

**Da sapere**

- Si possono scegliere solo servizi offerti come sessione: se non ce ne sono, la scheda lo dice.
- La pagina pubblica mostra un professionista solo dopo che ha acconsentito lui stesso; cambiare il nome o le righe lo richiede di nuovo.
- Un professionista non si elimina mai: lo ritiri e lo ripristini dall'elenco dei ritirati. Prima, l'attività nomina gli altri ruoli che la persona mantiene; veda [Ruoli qui](#ruoli-qui).
- **Account del membro** collega la persona alla sua iscrizione: la apra, tocchi **Cambia** e scelga un membro attivo che non sia ancora un professionista. La persona trova allora le lezioni che tiene tra le proprie e viene avvisata; **Togli il collegamento** lo termina, e i rendiconti confermati per lei restano suoi. È scritto subito, non con **Salva**, e richiede il diritto di gestire i servizi e il diritto di gestire i membri.
- Un insegnante con una propria attività nell'app può esservi collegato, con il suo consenso: apra l'insegnante e usi **Azienda collegata** (per il codice, veda [Lavorare con un’azienda collegata](#lavorare-con-unazienda-collegata)).

<!-- anchor: user.sessions.practitioners.hours -->
#### Orari ed eccezioni

**Orari settimanali**: ogni riga è un giorno con un inizio e una fine; **Aggiungi orari** aggiunge il giorno seguente con la giornata lavorativa dell'attività. **Eccezioni**: una data con un inizio e una fine, e **Lavora in questi orari** attivo per ore in più o spento per ore non lavorate. Due righe dello stesso giorno possono toccarsi (9:00–12:00 e 12:00–14:00) ma mai sovrapporsi; un'eccezione ha bisogno della sua data. Una riga che viola una regola lo dice sotto di sé, e nulla si salva prima della correzione.

**Occupato altrove**: chi insegna da lei può far sapere alla sua attività quando è occupato in un’altra attività dello stesso server. Lei conosce solo l’inizio e la fine, come tempo di assenza: allora non si propone alcun appuntamento e nessuna lezione viene spostata in quegli orari. Di un’attività di un altro server non si sa nulla, e questo non significa mai che la persona sia libera. **Minuti necessari tra due luoghi** (da 0 a 240): quando una lezione spostata lascia meno tempo, la pianificazione dice che il tempo per arrivare è poco. Continui con un motivo, conservato con la modifica, oppure torni alla bozza. I clienti non ne sono toccati.

<!-- anchor: user.sessions.practitioners.engagements -->
#### Rapporti di lavoro

Come la persona lavora per l'attività, ciascun rapporto con le sue date; possono valerne diversi insieme. Tocca **Aggiungi un rapporto**, scegli **Come lavora qui** — **Titolare**, **Dipendente** (collegato a un membro dell'attività), **Libero professionista** o **Messo a disposizione da un'altra attività** (ciascuno collegato a uno dei tuoi fornitori) — e il giorno in cui inizia in **Dal**; **Termina** ne chiude uno oggi. Due rapporti dello stesso tipo non si sovrappongono mai, ma uno che termina un giorno e il successivo che inizia quel giorno sì. Un libero professionista o una persona messa a disposizione richiede gli **Acquisti**: finché sono disattivati, quelle due scelte sono in grigio con il motivo. **Anche dipendente** apre il membro e **Anche fornitore** il fornitore, per chi può leggerli: il membro con il diritto sulle paghe, il fornitore con il diritto sugli acquisti. Una persona di prima, o senza rapporto, si legge **Non indicato**. Nulla qui fattura o paga qualcuno. In **Servizi di questo rapporto** un rapporto può nominare i servizi che la persona offre con esso — dipendente per i corsi, libero professionista per le lezioni private; nessuno scelto li copre tutti. Per cambiarli, termina il rapporto e aggiungine un altro quel giorno.

Un rapporto può anche nominare sale e orari, quando lo aggiungi o più tardi: tocca **Sale e orari** sul rapporto. Con delle **Sale** scelte, la persona dà sessioni con questo rapporto solo in quelle; senza alcuna scelta, in **Tutte le sale**. Con **Orari settimanali** propri, valgono questi per le sessioni date con il rapporto; altrimenti valgono quelli del professionista. La riga del rapporto nomina allora le sue sale e indica **orari propri**.

**Vedi anche:** [Sale delle sessioni](#sale-delle-sessioni) · [Offerto come sessione](#offerto-come-sessione)

<!-- anchor: user.sessions.practitioners.waiting -->
#### Sessioni in attesa di un rapporto

Sotto i professionisti, le sessioni in arrivo il cui rapporto è da scegliere. Una sessione è tenuta nel rapporto del suo professionista in vigore quel giorno che copre il suo servizio, e lo prende da sé quando ce n'è esattamente uno; **Non indicato** conta solo se nessun rapporto indicato la copre. Una sessione attende quando **Più rapporti vanno bene** — scegline uno in **Tenuta come** —, quando il suo rapporto sarà terminato per allora (terminare un rapporto elenca le sue sessioni in arrivo), o quando **Nessun rapporto copre questo servizio quel giorno**: allora modifica i rapporti del professionista. Una scelta fatta sopra quella di un altro è rifiutata e l'elenco viene riletto. Una sessione completata mantiene il rapporto in cui è stata tenuta, anche se termina più tardi. Il venditore di una sessione è sempre l'attività; nulla qui fattura o paga qualcuno.

<!-- anchor: user.sessions.timetable -->
### Orario

**Destinatari:** Amministratore · Proprietario

Metti le lezioni una volta nella settimana; le loro sessioni si creano per le prossime settimane.

**Passaggi**

1. Apri **Dati anagrafici** e tocca **Orario**.
2. Tocca **Aggiungi una lezione alla settimana**, scegli la **Lezione** o **Nuova lezione** (vedi [La prima lezione](#la-prima-lezione)), gli **Insegnanti e organizzatori** (o il **Professionista**, quando una sola persona guida ogni lezione), la **Sala** o **Ancora senza sala**, e il **Giorno**. Imposta l'**Ora di inizio**.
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

**Vedi anche:** [Pianificare le lezioni nel Calendario](#pianificare-le-lezioni-nel-calendario) · [Professionisti](#professionisti) · [Sale delle sessioni](#sale-delle-sessioni)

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

**Vedi anche:** [Offerto come sessione](#offerto-come-sessione) · [Professionisti](#professionisti) · [Sale delle sessioni](#sale-delle-sessioni)

<!-- anchor: user.sessions.timetable.course -->
#### Un corso nell'orario

Un corso è una serie di sessioni che si prenotano e si pagano come una cosa sola: sei lunedì sera a un solo prezzo, per esempio.

1. Offri il servizio come **Un corso** (vedi [Offerto come sessione](#offerto-come-sessione)).
2. In **Orario**, tocca **Aggiungi una lezione alla settimana** e scegli quel servizio. Il modulo chiede allora anche il corso.
3. Compila **Titolo del corso** e **Numero di sessioni**.
4. In **Prezzo di questo corso**, scrivi quanto costa l'intero corso. Se vuoto, costa quanto il suo servizio.
5. Imposta il giorno, l'ora e il **Primo giorno**, poi salva.

- Il corso ha una sessione alla settimana dal suo primo giorno. Un giorno di chiusura si salta: il corso mantiene il suo numero di sessioni.
- Il corso ha almeno tante sessioni quante si sono già tenute o sono prenotate.
- Un nuovo prezzo vale per chi prenota da allora in poi. Chi ha prenotato mantiene l'importo accettato.

**Vedi anche:** [Prenotare un corso](#prenotare-un-corso) · [Elenco presenze](#elenco-presenze)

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

**Vedi anche:** [Professionisti](#professionisti) · [Elenco presenze](#elenco-presenze)

<!-- anchor: user.sessions.planner -->
### Pianificare le lezioni nel Calendario

**Destinatari:** Amministratore · Proprietario

Una settimana non è come le altre: manca un insegnante, una sala è occupata, si aggiunge una lezione. La cambi nel Calendario; chi prenota non vede nulla finché Lei non pubblica.

**Passaggi**

1. Apra il [Calendario](https://fdittgen-png.github.io/deskilo/#/calendar) e scelga **Corsi**. Mostri i giorni come calendario, **Per sala**, **Per professionista** o come **Elenco**.
2. Trascini una lezione sul nuovo giorno, sulla nuova ora, sulla nuova sala o sul nuovo professionista. Il Calendario chiede se cambia solo questa data o ogni settimana a partire da essa.
3. Tocchi un orario libero, oppure **Nuovo corso**, per aggiungerne una. Tocchi una lezione per cambiarne le persone o i posti in quella data, oppure per scegliere **Annulla questa data**.
4. Ogni modifica sta nella bozza, sotto i giorni. Tocchi **Rivedi** per leggere le modifiche o toglierne una, poi **Pubblica**.

**Da sapere**

- Chi ha prenotato la data che Lei sposta segue la lezione e viene avvisato una volta, a meno che gli **Avvisi di sessione** siano disattivati. In **Rivedi** può scegliere altrimenti: **Lasciare la lezione com’era**, **Spostarla con le persone iscritte** o **Annullarla per le persone iscritte**, che restituisce ciò che ha pagato il loro posto. Una modifica per ogni settimana lascia come sono le date già prenotate.
- **Pubblica** applica tutte le modifiche o nessuna: se una non va più bene, la bozza resta e la nomina. Dopo, un elenco nomina le lezioni prenotate che sono rimaste, spostate o annullate, e ogni data che non è stata modificata perché la sua sala è occupata.
- **Copia la settimana scorsa** aggiunge ogni lezione della settimana precedente che l'orario non riporta da sé. Una lezione già copiata non viene copiata di nuovo.
- **Per progetto** dà a ogni progetto una riga con il suo lavoro datato; un tocco apre il progetto. È offerto a chi emette fatture dalle Vendite.

**Vedi anche:** [Orario](#orario) · [Prenotare una sala](#prenotare-una-sala) · [Giorno, settimana, mese ed elenco nel Calendario](#giorno-settimana-mese-ed-elenco-nel-calendario)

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
- Se una delle Sue categorie di servizi è un'[attività](#una-categoria-che-è-unattività), i carnet stanno insieme sotto l'attività per cui valgono: alla vendita, all'acquisto di un posto in una lezione e in questa pagina, con il catalogo attivo o disattivato. Un carnet per più di un'attività sta sotto **Più attività**, uno per tutto sotto **Tutte le attività**.
- Una modifica vale per la prossima vendita. Ciò che una persona possiede già conserva le condizioni con cui è stato venduto.
- Due prodotti attivi non sono mai venduti come lo stesso articolo di cassa.
- Se qualcuno ha modificato il prodotto da quando lo ha aperto, la modifica viene rifiutata e l'elenco viene riletto.
- Un prodotto non si elimina mai: tocchi **Ritira** per non venderlo più, e **Ripristina** dall'elenco **Ritirati**.

**Vedi anche:** [Sale delle sessioni](#sale-delle-sessioni)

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
- Un corso si prenota intero: tutte le sue sessioni, o nessuna ([Prenotare un corso](#prenotare-un-corso)).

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

**Vedi anche:** [Lezioni](#lezioni) · [Chiedere di partecipare a una lezione](#chiedere-di-partecipare-a-una-lezione)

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
- Un corso si chiede una volta, per tutte le sue sessioni, con **Richiedi il corso** ([Prenotare un corso](#prenotare-un-corso)).
- Se la risposta non arriva, invii di nuovo: la richiesta non è mai inviata due volte.

**Vedi anche:** [Lezioni](#lezioni)

<!-- anchor: user.sessions.held -->
### I miei carnet e abbonamenti

**Destinatari:** Membro · Amministratore · Proprietario

I suoi carnet, lezioni di prova, lezioni singole e abbonamenti nell'attività in cui si trova: cosa resta e fino a quando, e i suoi abbonamenti mensili.

**Passaggi**

1. Apra **Lezioni** e tocchi **I miei carnet e abbonamenti**, oppure lo scelga nel menu a tre puntini di [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/me/data?view=finances).
2. Ogni carnet mostra le lezioni rimaste su quelle vendute e il giorno fino al quale è valido; un abbonamento con una quota mostra le lezioni usate questa settimana o questo mese.
3. In **Abbonamenti mensili**, ciascuno mostra il prezzo al mese, il prossimo mese fatturato e il giorno in cui una sospensione, una disdetta o una fine ha effetto.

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
- **Termina l’impiego** nel suo ultimo giorno. Le condizioni che inizierebbero dopo vengono ritirate; il modulo le nomina. Prima, l'attività nomina gli altri ruoli che la persona mantiene; veda [Ruoli qui](#ruoli-qui).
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
- Le presenze si chiudono 30 minuti dopo la fine per impostazione predefinita (impostazione **Lezioni: le presenze restano aperte dopo la fine per**): dopo non si registra né si segna più nessuno, e chi non è venuto conta allora come assente secondo la regola delle assenze dell'attività.
- Dopo la chiusura, una persona segnata come assente che invece era presente può ancora contare: tocchi **Segnala un check-in in ritardo** sulla sua riga. È una richiesta che decidono i validatori (regola di validazione **Check-in in ritardo a un corso**); la riga resta **Non è venuto** finché non viene accettata. Accettata, la persona conta come registrata e ciò che il suo posto ha consumato torna una volta; rifiutata, nulla cambia. Un posto viene esaminato una sola volta, e non c'è un termine per chiederlo.
- Su una sessione di **Le mie** ancora da tenere, tocchi **Chiedere un sostituto** se non può tenerla. Aggiunga una nota se lo desidera e tocchi **Inviare la richiesta**: le persone che pianificano le sessioni la ricevono una sola volta e decidono (regola di validazione **Sostituto per una sessione**). Lei resta l'insegnante della sessione finché la pianificazione non lo cambia; finché una richiesta è aperta, una seconda per la stessa sessione viene rifiutata.
- Sopra le persone di una sessione si trova la sua **Nota della sessione**: una breve nota logistica (la sala è cambiata, i tappetini da portare), di 500 caratteri al massimo. Tocchi **Scrivi una nota** o **Modifica la nota**, poi **Salva la nota**; la nota indica chi l'ha scritta per ultimo e quando, e una nota vuota la elimina. Chi tiene la sessione e chi prenota per qualsiasi professionista la leggono e la scrivono; un altro professionista non ne vede nulla. La salute di un cliente o i dettagli del suo caso non vanno mai qui: appartengono alla scheda cliente.
- La parola per le persone segue il tipo di attività (partecipanti, oppure clienti per uno studio o un salone) e può essere rinominata in **Terminologia**.
- Una persona senza prenotazione occupa un posto della sessione, e una tessera mancante non ferma nessuno alla porta: un corso a pagamento usa ciò che la persona possiede e, se non c'è nulla da usare, il posto resta **da pagare**. Lo stesso vale quando Lei prenota un corso per qualcun altro. Chi prenota per sé o si aggiunge da sé ha bisogno di una tessera, come prima, e così ogni persona aggiunta dal Suo assistente.
- Chi gestisce la fatturazione o i servizi legge sotto ogni nome che cosa ha pagato, **Tessera · 9 rimaste** o **Abbonamento**, oppure **Nessuna tessera · 20,00 € IVA inclusa da pagare**, e sopra le persone quanti posti sono da pagare e per quale importo. Gli altri non vedono alcun importo né nulla sul pagamento. Un posto da pagare si salda in tre modi, nel menu della riga su un telefono: **Usa una tessera** quando la persona ne possiede una, **Vendere una tessera**, la cui fattura deve essere pagata prima che la tessera valga, oppure **Addebita questa lezione**, che emette una sola fattura della lezione al suo prezzo IVA inclusa e richiede il diritto di emettere fatture. Un posto non viene mai addebitato due volte. Annullare la fattura rende il posto di nuovo da pagare; una nota di credito no. Un posto annullato in tempo non deve nulla, e una fattura già emessa per esso viene stornata con una nota di credito; uno annullato tardi senza tessera non deve nulla. Chi non è venuto deve la lezione, a meno che le Sue regole dicano che un'assenza non costa nulla. I posti prenotati prima che il corso avesse un prezzo restano gratuiti.
- Un posto di un corso indica il corso e il suo unico importo, **Corso: Breathwork · 90,00 £ da pagare per l'intero corso**. **Addebita questo corso** emette una sola fattura dell'intero corso; saldato da una sera, è pagato in tutte. Una tessera non paga un corso. Un corso che qualcuno ha annullato e deve ancora sta sotto le persone della sua prima sessione, in **Corsi annullati, ancora da pagare**, e si addebita lì.
- Chi gestisce la fatturazione e vede gli elenchi presenze trova i posti da pagare anche in **Cosa la aspetta**: quanti sono e quanto devono in tutto, IVA inclusa, anche quelli dei giorni passati. La riga apre la lezione che attende da più tempo e scompare quando ogni posto è saldato. Un corso conta una volta, con il suo intero importo.
- Un nuovo cliente è registrato solo con il nome: senza accesso, senza abbonamento, senza adesione. Due clienti con lo stesso nome restano due persone: scelga quello trovato prima di aggiungerne uno nuovo. Se qualcuno con questo nome è forse già qui, il modulo lo dice: [Chi è già qui](#chi-è-già-qui).
- Se la connessione cade, tocchi di nuovo **Aggiungere e registrare la presenza**: la persona non viene mai aggiunta due volte.

<!-- anchor: user.sessions.reserve-room -->
### Prenotare una sala

**Destinatari:** Amministratore · Proprietario

Un professionista tiene una sala per un certo tempo, e nessun altro vi riceve una lezione, un appuntamento o una prenotazione.

**Passaggi**

1. Apra **Elenco presenze**, oppure **Corsi** nel [Calendario](https://fdittgen-png.github.io/deskilo/#/calendar), vada al giorno e tocchi **Prenota una sala**.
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

**Vedi anche:** [Elenco presenze](#elenco-presenze) · [Orario](#orario)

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

**Vedi anche:** [Elenco presenze](#elenco-presenze)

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
- Un nuovo cliente è registrato solo con il nome: senza accesso, senza abbonamento, senza adesione. Se qualcuno con questo nome è forse già qui, il modulo lo dice: [Chi è già qui](#chi-è-già-qui).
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
4. Per vendere prima di qualsiasi prenotazione, tocchi **Vendere una tessera**. Scriva il nome del cliente e lo scelga, scelga il prodotto (ognuno mostra il prezzo con IVA e ciò che offre) e tocchi **Vendere una tessera**. La fattura viene emessa, e la tessera vale appena è pagata.
5. Per una persona nuova, tocchi **Nuovo cliente** (su un telefono, sotto ⋮) e prenoti la sua prima lezione o il suo primo appuntamento. Poi è nell'elenco, e può venderle una tessera.
6. Per la fattura, apra la persona e tocchi **Indirizzo e dati fiscali**: si apre il modulo della scheda che ha già. Chi ha un account tiene entrambi nel proprio profilo, e la pagina lo dice.

**Da sapere**

- Il personale con **Gestire le prenotazioni degli altri** o **Gestire servizi e pacchetti** vede tutti i clienti: una persona compare appena è prenotata a una sessione o possiede qualcosa. In **Possiede**, un carnet mostra le sessioni rimaste, uno sospeso il giorno in cui finisce la sospensione, e uno venduto e non ancora pagato lo dice.
- Un professionista con **Vedere gli elenchi dei partecipanti delle lezioni**, **Registrare le presenze alle lezioni** o **Prenotare appuntamenti per i miei clienti** vede solo i propri clienti, con la loro ultima visita con lui. Non vede nulla di ciò che un cliente possiede, né cancellazioni tardive né assenze.
- La colonna **Da pagare** e il filtro **Con importo aperto** compaiono solo per chi ha **Consultare le finanze dello spazio** o **Emettere fatture e riconciliare pagamenti**. Ogni valuta ha la sua riga; importi in due valute non vengono mai sommati.
- Un prodotto che manca si crea dalla vendita con **Nuovo carnet o abbonamento**, se può gestire i servizi. Una vendita emette una fattura: finché le fatture ai clienti sono disattivate, viene rifiutata e lo dice. Se cade la connessione, tocchi di nuovo **Vendere una tessera**: si vende una volta sola.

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

<p><img src="images/user-workspace-settings--units.it.b800f8256.jpg" width="280"></p>

**Passaggi**

1. In [Unità di misura](https://fdittgen-png.github.io/deskilo/#/settings/units), raggiunta da **Dati anagrafici**, tocchi **Nuova unità**.
2. Compili **Codice dell’unità** (non potrà più cambiare), **Il suo nome per l’unità**, **Misura** e **Un’unità equivale a** nell’unità di base di ciò che misura: 1000 per un km contato in m, 0,001 per un mm.
3. Se vuole, compili **Codice UN/ECE (per le fatture elettroniche)**, che le fatture elettroniche riportano (KMT per un km).
4. Tocchi **Salva**.

**Da sapere**

- Un’unità di base mantiene la sua grandezza e il suo fattore; può darle un nome suo.
- Un’unità in uso (un articolo contato con essa, un movimento di magazzino, un preventivo o una riga di fattura) mantiene per sempre grandezza e fattore: una correzione è una nuova unità. Un’unità che nessuno usa può essere archiviata (**Archivia**) e mostrata di nuovo (**Mostra di nuovo**).
- Una conversione è esatta: 2,5 km sono 2500 m. Due tipi di unità non si convertono mai, e un risultato che sei decimali non possono contenere viene rifiutato, mai arrotondato.
- Solo il proprietario e gli amministratori autorizzati a modificare le impostazioni dello spazio gestiscono le unità.
- Le unità sono sempre qui. La funzionalità **Unità di misura** in **Funzionalità** decide se i preventivi e le fatture offrono le unità proprie dell’attività e se i selettori di un articolo offrono ogni unità; finché è disattivata, offrono solo le unità consuete.

**Vedi anche:** [Carta dei documenti](#carta-dei-documenti)

<!-- anchor: user.workspace.settings.devices -->
### Dispositivi

**Destinatari:** Proprietario · Amministratore con il permesso

Un terminale di cassa è il piccolo schermo al banco che incassa. Lo si collega all'attività da **Dispositivi**: l'app legge il codice QR del terminale, mostra di quale terminale si tratta e Le dà il codice che lo collega a una cassa. Il terminale attende poi la Sua approvazione.

**Passaggi**

1. Attivi **Terminali di cassa** in **Funzionalità** (richiede **Sessioni di cassa e chiusura della giornata** ed è disattivato finché non lo richiede).
2. Sul terminale, tenga premuto il pulsante **BOOT** per 3 secondi: mostra il codice QR e il codice, per esempio 3DNGP-UN9CG. Un terminale non ancora configurato li mostra da sé.
3. In [Dispositivi](https://fdittgen-png.github.io/deskilo/#/settings/devices), avvicini il codice QR alla fotocamera. Confronti il terminale e la sua **Impronta** con lo schermo del terminale.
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

1. Colleghi il terminale a questo dispositivo con un cavo USB che trasmette dati. Compare sotto **Terminali su questo dispositivo** in [Dispositivi](https://fdittgen-png.github.io/deskilo/#/settings/devices).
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

1. Colleghi il terminale a questo dispositivo con un cavo USB che trasmette dati. Compare sotto **Terminali su questo dispositivo** in [Dispositivi](https://fdittgen-png.github.io/deskilo/#/settings/devices) e indica il firmware che esegue.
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

1. In [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=business), sotto **Attività**, apra **Organizzazione**.
2. Se l'attività non fa ancora parte di alcuna organizzazione, tocchi **Rendere questa attività la sede di un’organizzazione** e le dia un nome.
3. Tocchi **Aggiungere una delle mie attività** per rendere un'altra attività di cui è titolare una casa dell'organizzazione.
4. Tocchi **Togliere dall’organizzazione** accanto a una casa per renderla di nuovo un'attività indipendente.
5. Tocchi **Renderla sede** accanto a una casa di cui è titolare per renderla la sede. Il titolare di un'altra casa vede **Lasciare l’organizzazione** accanto a essa.
6. Tocchi **Aggiungere una casa all’estero** per creare un'attività a sé in un altro paese o in un'altra valuta: scelga prima il paese; valuta, fuso orario e lingua dei documenti vengono proposti da esso. Il modulo dice cosa viaggia, cosa arriva inattivo da prezzare e cosa non viaggia. Tocchi **Creare la casa**: vi arriva, e la sua pagina iniziale mostra una volta come è nata.
7. Nella nuova casa, la pagina iniziale mostra il suo primo compito: prima le aliquote fiscali del suo paese, poi **Stabilire i prezzi** per i servizi e i pacchetti arrivati inattivi. Dia a ciascuno un prezzo (0 lo rende gratuito) e un'aliquota, e lo attivi; le fasce di quota, l'impaginazione e i collegamenti dei documenti, le istruzioni di pagamento e il conto bancario sono propri della casa. Tocchi **Fatto** quando non resta nulla.
8. In una casa di cui è proprietario, attivi **I membri delle altre case sono i benvenuti qui** per accogliere subito un membro di un'altra casa dell'organizzazione che lo chiede, con le condizioni di questa casa per un nuovo membro. Disattivato, la richiesta attende la sua decisione, che indica la casa da cui proviene la persona.

**Da sapere**

- Ogni casa mostra il suo paese, la sua valuta e il Suo ruolo. Chi altro ne è titolare si legge dentro la casa stessa.
- Un membro di una casa vede le altre case dell'organizzazione in [I miei posti](https://fdittgen-png.github.io/deskilo/#/me/spaces), sotto **Altre case di** l'organizzazione, e tocca **Chiedi di entrare**. Una domanda dice prima cosa significa: il suo profilo diventa visibile a quella casa, che è un'attività a sé con condizioni, prezzi e valuta propri.
- Nella pagina I miei posti, le case sono raggruppate sotto il nome dell'organizzazione: prima la sede, poi per paese.
- Dentro una casa, tocchi il nome dell'attività in alto per passare a un'altra casa dell'organizzazione.
- Gli importi in valute diverse sono mostrati uno accanto all'altro e mai sommati.
- **Panoramica** mette i dati delle case uno accanto all’altro. Quando c’è più di una casa, sotto **Totali per valuta** si legge: **Comprende ciò che queste aziende si sono fatturate tra loro.** Se una casa fattura qualcosa a un’altra, quell’importo è nel totale e non viene tolto.
- La sede esce per ultima: tolga prima le altre case.
- Solo un titolare dell'attività e della sede può modificare l'organizzazione.

**Vedi anche:** [Paese](#paese)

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

**Vedi anche:** [Organizzazione](#organizzazione-1)

<!-- anchor: user.workspace.settings.address -->
### Indirizzo dell'intestazione

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole il suo indirizzo postale sulla carta che lo spazio invia.

<p><img src="images/user-workspace-settings--address.it.b800f8256.jpg" width="280"></p>

**Passaggi**

1. In [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=general), sotto **Informazioni generali**, tocchi **Indirizzo dello spazio**: si apre [Identità legale e fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/legal-identity).
2. Compili la via, il codice postale e la località, poi tocchi **Salva**.

**Da sapere**

- L'indirizzo si inserisce una volta sola: lettere, fatture e fatture elettroniche lo prendono da lì.
- Solo un proprietario può modificarlo. Le altre persone che aprono questa pagina lo leggono.

**Vedi anche:** [Paese](#paese)

<!-- anchor: user.workspace.settings.whatsapp-group -->
### Gruppo WhatsApp

**Destinatari:** Proprietario · Amministratore con il permesso

Ha uno o più gruppi WhatsApp, e ogni persona deve trovare quelli destinati a lei.

<p><img src="images/user-workspace-settings-community--whatsapp-group.it.b254ff59b.jpg" width="280"></p>

**Passaggi**

1. In [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=community), apra **Comunità e inviti**.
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

**Vedi anche:** [Messaggio d'invito](#messaggio-dinvito)

<!-- anchor: user.workspace.settings.invitation-message -->
### Messaggio d'invito

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che gli inviti suonino come Lei, in ogni lingua che usa.

<p><img src="images/user-workspace-settings-community--invitation-message.it.b254ff59b.jpg" width="280"></p>

**Passaggi**

1. In [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=community), apra **Comunità e inviti**.
2. Sotto **Lingua del messaggio**, scelga di quale lingua sta modificando il testo.
3. Scriva il testo. Tocchi un tag come {firstName} o {inviteLink} per inserirlo dove si trova il cursore.
4. Tocchi **Salva**.

**Da sapere**

- Lasci vuoto il campo per usare il messaggio integrato in quella lingua.
- La riga **Lingua del messaggio** indica solo quale bozza è sullo schermo. Non viene salvata e si apre ogni volta sulla lingua dello spazio.
- I tag vengono compilati quando invia un invito. Il codice e il link provengono dall'app, quindi non li incolli Lei.

**Vedi anche:** [Invitare qualcuno con un messaggio](#invitare-qualcuno-con-un-messaggio)

<!-- anchor: user.workspace.settings.new-members -->
### Far partire i nuovi membri allo stesso modo

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che chiunque si unisca inizi con lo stesso abbonamento e con la stessa regola per quando i suoi giorni finiscono.

<p><img src="images/user-workspace-settings-members--defaults.it.b800f8256.jpg" width="280"></p>

**Passaggi**

1. In [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=membership), apra **Nuovi membri**.
2. Imposti la percentuale di **Abbonamento** con i pulsanti meno e più.
3. Scelga **Bloccato una volta esaurito**, **Paga a consumo** o **Deve acquistare un pacchetto**.
4. Tocchi **Salva**.

**Da sapere**

- Finché non sceglie, chi si unisce da sé parte al 100% con le prenotazioni bloccate una volta esaurito il diritto. In uno spazio senza posti da prenotare parte senza piano.
- Porti la percentuale a 0 e si legge **Nessun piano**: i nuovi membri non pagano allora alcun costo mensile.
- Una persona che aggiunge Lei parte senza piano, a meno che non ne scelga uno nel modulo.
- L'abbonamento di un singolo membro si imposta in seguito, nella pagina del membro.

**Vedi anche:** [L'abbonamento di un membro](#labbonamento-di-un-membro)

<!-- anchor: user.workspace.settings.calendar -->
### Impostare i calendari

**Destinatari:** Proprietario · Amministratore con il permesso

Uno studio pianifica a passi di cinque minuti, un ufficio prenota mezze giornate. Dica una volta come appaiono i calendari della Sua attività e quando chiedono. Vale per il Calendario, l'orario, gli appuntamenti e le lezioni da prenotare.

**Passaggi**

1. Apra [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings), tocchi **Attività** → **Valori delle impostazioni** e vada a **Prenotazioni**.
2. Scelga le **Ore mostrate** e i **Giorni di una settimana**, e con che cosa si apre il Calendario: **Prima vista al computer** e **Prima vista sul telefono**.
3. Imposti **Passo di spostamento** e **Durata di una nuova voce** sui minuti con cui lavora la Sua attività.
4. In **Cosa rappresenta un colore** scelga se un colore indica la lezione, la persona o la sala.

**Da sapere**

- **Chiedere prima di spostare** parte da **Quando riguarda altri**: la Sua prenotazione si sposta subito, quella di un'altra persona dopo una domanda. **Annulla** riporta indietro uno spostamento.
- Con **Modificare le voci sul calendario stesso** disattivato, una voce si apre per essere modificata e nulla si sposta a mano.
- **Spazio per ogni ora** può mostrare più ore in una volta. Al computer, Ctrl e la rotella del mouse ingrandiscono o riducono le ore solo per Lei.

**Vedi anche:** [Giorno, settimana, mese ed elenco nel Calendario](#giorno-settimana-mese-ed-elenco-nel-calendario) · [Orario](#orario)

<!-- anchor: user.workspace.settings.wording -->
### Terminologia

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che l'app usi le sue parole: un altro nome per un posto, per uno stato sulla piantina, per una scheda.

<p><img src="images/user-workspace-settings-wording.it.b800f8256.jpg" width="280"></p>

**Passaggi**

1. In [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=appearance), apra **Aspetto e diciture** e tocchi **Terminologia**.
2. Trovi una parola con **Cerca una parola**, oppure tocchi **Solo modificati** per vedere ciò che ha rinominato.
3. Tocchi la matita accanto e digiti la sua parola, per ogni lingua.

**Da sapere**

- La parola del prodotto resta mostrata sotto la sua, così vede ciò che sostituisce.
- **Azzera** rimuove la sua parola invece di copiare quella del prodotto. Il termine segue allora il prodotto quando la sua terminologia cambia.
- I termini sono raggruppati in base a dove compaiono: **Legenda**, **Lo spazio**, **Navigazione**, **Prenotazione**, e **Sessioni** quando la sua attività offre sessioni.
- **Sessioni** raccoglie ciò che offre e chi lo tiene. Il suo tipo di attività porta le proprie parole: chi tiene le lezioni in uno studio è un insegnante; uno studio professionale dà appuntamenti con terapeuti; un salone dà appuntamenti con stilisti. Una parola che lei digita sostituisce quella del suo tipo di attività. Sotto ogni parola, **Parola del suo tipo di attività** indica quella del suo tipo di attività e **Parola del prodotto** quella del prodotto.

**Vedi anche:** [Colori](#colori)

<!-- anchor: user.workspace.settings.colours -->
### Colori

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che l'app porti il suo colore. Ne scelga uno e l'app ne ricava i temi chiaro e scuro.

<p><img src="images/user-workspace-settings-colours--colours.it.b254ff59b.jpg" width="280"></p>

**Passaggi**

1. In [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=appearance), apra **Aspetto e diciture** e tocchi **Colori**. La riga è presente finché **Colori dello spazio** è attivo nelle funzionalità.
2. Tocchi uno dei colori, oppure digiti un codice come #0F766E in **Colore**.
3. Controlli **Come appare**, in **Chiaro** e in **Scuro**.
4. Tocchi **Salva**. **Colori del prodotto** rimuove i suoi.

**Da sapere**

- L'app mantiene il proprio contrasto. Se un colore risultasse illeggibile da qualche parte, viene rifiutato e la schermata indica la coppia interessata.
- Sotto **Colori delle sale** può aggiungere fino a otto colori suoi per le sale sulla piantina.
- Il marchio DesKilo, i colori degli stati dei posti e la striscia che dice se uno spazio è reale o di prova non vengono mai ridisegnati.

**Vedi anche:** [Motivo](#motivo) · [Icona dell’azienda](#icona-dellazienda)

<!-- anchor: user.workspace.settings.pattern -->
### Motivo

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che il suo spazio si distingua facilmente dagli altri a cui una persona appartiene.

<p><img src="images/user-workspace-settings-colours--pattern.it.b254ff59b.jpg" width="280"></p>

**Passaggi**

1. Apra [Colori](https://fdittgen-png.github.io/deskilo/#/settings/colours).
2. Sotto **Motivo**, tocchi **Tinta unita**, **Righe**, **Pois**, **Griglia** oppure **Onde**.

**Da sapere**

- Il motivo disegna il suo colore sul chip di questo spazio e mentre lo spazio si apre. In Io, invece, ogni attività ha uno tra pochi colori fissi, così una persona distingue le date dell'una da quelle dell'altra.
- Si salva non appena lo tocca.

**Vedi anche:** [Colori](#colori)

<!-- anchor: user.workspace.settings.branding -->
### Icona dell’azienda

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole che si veda a colpo d’occhio di quale azienda si tratta. Ogni azienda ha una sola icona: la sua immagine, oppure una o due lettere su un colore, oppure, finché non si sceglie nulla, le prime lettere del suo nome.

<p><img src="images/user-workspace-settings-branding.it.bc048e278.jpg" width="280"></p>

**Passaggi**

1. Apra [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=business), sezione **Attività**, e tocchi **Icona dell’azienda**. Il passo **Nome, paese e fuso orario** della [guida di configurazione](#configurare-unattività-con-la-configurazione-guidata-dellapp) ha la stessa riga, e [Colori](https://fdittgen-png.github.io/deskilo/#/settings/colours) offre la stessa scelta più in basso.
2. Per un’immagine, vada a **Immagine**, tocchi **Scegli un’immagine** e prenda un logo o una foto.
3. Si apre **Scegliere il quadrato**. Trascini l’immagine o la sposti con le frecce, e cambi la **Dimensione dell’immagine**, finché il quadrato contiene ciò che conta. Per un logo largo, attivi **Mostrare l’immagine intera, con spazio intorno**. Sotto vede l’icona in tre dimensioni, in **Chiaro** e in **Scuro**. Tocchi **Usare questa immagine**.
4. Per le lettere, ne digiti una o due sotto **Lettere**, tocchi un colore e poi **Salva**.
5. **Rimuovi** toglie l’immagine o le lettere. **Fatto** chiude il modulo.

<p><img src="images/user-workspace-settings-branding-square.it.bc048e278.jpg" width="280"></p>

**Da sapere**

- L’immagine viene prima delle lettere, e le lettere vengono prima delle prime lettere del nome. Può scegliere entrambe: tolta l’immagine, tornano le sue lettere.
- L’icona accompagna il nome in [I miei posti](https://fdittgen-png.github.io/deskilo/#/me/spaces), dove passa da un’azienda all’altra, nei messaggi, e accanto a prenotazioni, date e lezioni. Il menu mostra l’immagine anche sotto il nome dell’azienda. Non sostituisce mai il logo DesKilo.
- Un’azienda è sempre un quadrato con gli angoli arrotondati, una persona è un cerchio. L’icona aiuta a distinguere le aziende; non prova nulla su chi sia un’azienda.
- Due aziende non hanno mai le stesse lettere sullo stesso colore: l’app ne chiede allora altre. Chi non fa parte dell’azienda vede solo le prime lettere del suo nome. I dettagli propri di una foto, come il luogo in cui è stata scattata, non vengono conservati.

**Vedi anche:** [Colori](#colori) · [I miei posti](#io-la-sua-giornata-e-i-suoi-posti)

<!-- anchor: user.workspace.settings.desk-transparency -->
### Trasparenza dei tavoli

**Destinatari:** Proprietario · Amministratore con il permesso

Ha disegnato la piantina sopra una fotografia e vuole che la stanza si veda attraverso i mobili.

<p><img src="images/user-workspace-settings-appearance--desk-transparency.it.b800f8256.jpg" width="280"></p>

**Passaggi**

1. In [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=appearance), apra **Aspetto e diciture**.
2. Trascini il cursore **Trasparenza dei tavoli**. Il valore è mostrato come *Opacità*.
3. Tocchi **Salva**.

**Da sapere**

- Abbassi l'opacità perché la foto di sfondo di un piano si veda attraverso i tavoli.
- La porti al 100% quando i posti contano più della stanza.

**Vedi anche:** [Disegnare stanze, scrivanie e posti](#disegnare-stanze-scrivanie-e-posti)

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

<p><img src="images/user-workspace-settings-public-page.it.b800f8256.jpg" width="280"></p>

**Passaggi**

1. Apra [Pagina pubblica dello spazio](https://fdittgen-png.github.io/deskilo/#/settings/public-page), oppure la tocchi in **Spazio di lavoro**, sotto **Attività**.
2. Attivi **Visibile nella directory pubblica**.
3. Scelga il tipo di ospite e compili **Descrizione**, **Indirizzo pubblico**, **Email pubblica**, **Telefono pubblico** e **Sito web**.
4. Tocchi **Salva e mostra la vista esterna**.

**Da sapere**

- I campi contrassegnati **Dalle informazioni dello spazio** seguono i dati propri dello spazio. **Usa le informazioni dello spazio** li ripristina dopo che li ha modificati.
- **Ripristina tutti i dati pubblici dalle informazioni dello spazio** sostituisce ogni campo che ha un corrispondente nello spazio.
- Gli amministratori possono scegliere da sé se essere mostrati come amministratori pubblici.
- La pagina di un'attività di prova porta il segno **Prova** per ogni visitatore. Finché è pubblicato anche il lato reale, Scoprire mostra solo quello; la pagina del lato di prova si apre comunque dal suo indirizzo.

**Vedi anche:** [Scoprire e la rete pubblica](#scopri)

<!-- anchor: user.roles.matrix -->
### La matrice dei ruoli

**Destinatari:** Proprietario · Comproprietario

Vuole decidere quali permessi ha ciascun ruolo. **Ruoli** mostra una scheda per ruolo con una spunta per ogni permesso che possiede.

[Simulazione in inglese](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=it-access) · Sam può insegnare senza accedere ai conti del centro. Confronta questo ruolo con lo spazio di lavoro della sua attività autonoma.

<p><img src="images/user-roles-matrix.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Ruoli](https://fdittgen-png.github.io/deskilo/#/roles).
2. Sulla scheda di un ruolo, spunti o tolga la spunta a un permesso come **Gestire ruoli e permessi**, **Gestire i membri**, **Modificare le impostazioni dello spazio** o **Emettere fatture e riconciliare pagamenti**.

**Da sapere**

- Ognuno ha esattamente un ruolo di base: Utente, Amministratore, Comproprietario o Proprietario. Gli altri ruoli si aggiungono ad esso e non tolgono mai nulla.
- Il proprietario ha sempre ogni permesso, quindi la sua scheda è bloccata. Un comproprietario può averne meno.
- Chi non può gestire i ruoli vede la matrice in sola lettura, con **Il suo ruolo** evidenziato.
- Un permesso viene verificato dal server in ogni punto, quindi togliere la spunta lo rimuove ovunque in una volta sola.
- La voce **Ruoli** compare quando la funzionalità **Gestione dei ruoli** è attiva.

**Vedi anche:** [I ruoli definiti da questo spazio](#i-ruoli-definiti-da-questo-spazio) · [Comproprietari](#comproprietari)

<!-- anchor: user.roles.space -->
### I ruoli definiti da questo spazio

**Destinatari:** Proprietario · Comproprietario

Vuole ruoli adatti al suo spazio, come un ospite o un contabile, oltre a quelli di base.

<p><img src="images/user-roles-space.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In [Ruoli](https://fdittgen-png.github.io/deskilo/#/roles), tocchi **I ruoli di questo spazio**, oppure apra [I ruoli definiti da questo spazio](https://fdittgen-png.github.io/deskilo/#/settings/roles-of-this-space). Questa schermata compare quando la funzionalità **Ruoli definiti da questo spazio** è attiva.
2. Tocchi **Aggiungi un ruolo**.
3. Dia un nome al ruolo, poi scelga **Cosa aggiunge**.
4. Tocchi **Salva il ruolo**.
5. Per assegnarlo a un membro, apra la pagina del membro, trovi **Ruoli** e tocchi **Aggiungi un ruolo**.

**Da sapere**

- Ogni ruolo aggiunge permessi a quelli che i suoi titolari hanno già. Nessuno toglie nulla, e il proprietario conserva sempre ogni permesso.
- Un ruolo che non vuole più può essere messo da parte disattivando **In uso**.
- La chiave del ruolo non cambia mai: le persone che lo hanno vi fanno riferimento.
- Nessuno può assegnare un ruolo a se stesso. Un ruolo che gestisce i ruoli può essere assegnato solo dal proprietario.

**Vedi anche:** [La matrice dei ruoli](#la-matrice-dei-ruoli)

<!-- anchor: user.roles.co-owners -->
### Comproprietari

**Destinatari:** Proprietario

Vuole che lo spazio sopravviva se un giorno Lei si facesse da parte.

**Passaggi**

1. Apra [Membri e piani](https://fdittgen-png.github.io/deskilo/#/members) e scelga il membro.
2. Sotto **Comproprietà**, scelga un comproprietario attivo o un successore.
3. Per passare la mano subito, scelga **Promuovi a proprietario ora**.

**Da sapere**

- Un comproprietario attivo ha subito i permessi del proprietario. Un successore, indicato come **Successore**, attende e diventa proprietario quando viene attivato o quando il proprietario se ne va.
- Se se ne va l'ultimo proprietario, il miglior comproprietario diventa automaticamente proprietario, prima l'attivo e poi il successore.
- I comproprietari fanno parte della funzionalità **Comproprietari**.

**Vedi anche:** [Comproprietà](#comproprietà) · [La matrice dei ruoli](#la-matrice-dei-ruoli)

<!-- anchor: user.kiosk.mode -->
### Modalità chiosco: un tablet a muro per il check-in

**Destinatari:** Proprietario · Amministratore

Vuole un tablet vicino alla porta dove le persone fanno il check-in con un badge.

**Passaggi**

1. Crei un account per il tablet, si unisca allo spazio di lavoro con esso e, in [Membri e piani](https://fdittgen-png.github.io/deskilo/#/members), usi **Trasforma in chiosco** su quel membro.
2. Si assicuri che **Modalità chiosco** sia attiva in [Funzionalità](https://fdittgen-png.github.io/deskilo/#/features).
3. Sul tablet, apra l'app. Chiede **Avviare la modalità chiosco?**. Tocchi **Avvia la modalità chiosco**.
4. Un membro tocca un posto, oppure **Questo piano**, e presenta un badge: una tessera o un codice QR stampato.

**Da sapere**

- La modalità chiosco non si avvia mai da sola. **Non ora — apra l'app normalmente** apre l'app come di consueto, comodo per la configurazione.
- In modalità chiosco il tablet mostra solo la piantina. Per uscirne si riavvia il tablet. Per far tornare l'account un normale membro, usi **Dispositivo chiosco** sotto **Impostazioni** sul dispositivo oppure **Riporta il chiosco a membro** in **Membri e piani**.
- La scheda che si apre indica la regola che segue. In un giorno di chiusura il chiosco mostra subito *Lo spazio è chiuso oggi*.
- Il badge è la conferma: identifica il membro, esegue l'azione e la schermata si svuota per la persona successiva. Un posto occupato da un'altra persona mostra chi lo occupa e rimanda all'app.
- Dove l'azienda decide sugli spazi interi, un piano prenotato sul tablet attende questa decisione, come nell'app. Il tablet mostra allora **Prenotato. L'azienda deve ancora decidere.**
- I badge hanno le proprie funzionalità, **Badge RFID / NFC** e i badge QR, entrambe sotto **Modalità chiosco**.
- Un tablet a muro non può essere mostrato qui: il chiosco si avvia solo su un dispositivo contrassegnato come tale.
- Con **Lezioni e appuntamenti** attivi, il tablet registra anche l’arrivo alle sessioni. Un’attività con posti mantiene la piantina e offre **Check-in delle sessioni** nell’angolo; uno studio senza posti mostra solo il check-in all’ingresso. La persona presenta il badge e l’arrivo viene registrato sul suo posto nella sessione aperta in quel momento. Un badge sconosciuto o ritirato, una persona senza sessione aperta e un tablet che non è più un dispositivo chiosco vengono rifiutati, ciascuno con il suo motivo. Se la risposta non arriva, presentare di nuovo il badge è sicuro: nessuno viene registrato due volte.

**Vedi anche:** [Check-in con badge NFC](#check-in-con-badge-nfc) · [Codici QR degli spazi (PDF)](#codici-qr-degli-spazi-pdf)

<!-- anchor: user.badges.nfc -->
### Check-in con badge NFC

**Destinatari:** Proprietario · Amministratore

Vuole che i membri facciano il check-in avvicinando una tessera, senza telefono.

<p><img src="images/user-badges-nfc.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Badge RFID / NFC](https://fdittgen-png.github.io/deskilo/#/nfc-config).
2. Attivi **Abilita il check-in con badge NFC**.
3. Legga la riga **Questo dispositivo**: indica se questo dispositivo può leggere le tessere.
4. Dia a ogni membro una tessera in [Membri e piani](https://fdittgen-png.github.io/deskilo/#/members): apra i badge del membro, tocchi **Registra tessera**, poi avvicini la tessera al retro del dispositivo.

**Da sapere**

- Serve un dispositivo Android con NFC. Gli iPad non hanno NFC, e i badge QR funzionano comunque.
- Il gestore dei badge permette anche di emettere un **Nuovo badge**, di ritirarne uno con **Revoca** e di usare **Salva come PDF** per stamparlo. Un badge revocato può essere eliminato definitivamente.
- **Mi fa accedere** è disattivato per impostazione predefinita: un badge che registra il check-in non fa accedere finché il membro non lo sceglie.
- Ogni membro può anche creare il proprio badge nelle sue impostazioni personali.
- Sicurezza dell’accesso con badge: i PIN errati di tutte le carte dello spazio condividono un limite, 50 per impostazione predefinita nella finestra di blocco (15 minuti per impostazione predefinita). Nelle impostazioni dello spazio → Sicurezza un proprietario può ridurlo a 1–50. Quando viene raggiunto, l’accesso con badge si sospende finché i tentativi escono dalla finestra e i proprietari ricevono un avviso negli eventi. Gli altri spazi restano disponibili.
- Quando si gestiscono i badge di un membro, un avviso chiede di rinnovare il PIN se la lunghezza registrata è inferiore al minimo attuale o sconosciuta perché il PIN precede la registrazione della lunghezza. I vecchi PIN funzionano fino alla modifica da parte del titolare; la gestione non rivela né il PIN né il suo hash.

**Vedi anche:** [Un tablet a muro per il check-in](#modalità-chiosco-un-tablet-a-muro-per-il-check-in)


<!-- anchor: user.documents.add -->
### Aggiungere un documento alla biblioteca

**Destinatari:** Proprietario · Amministratore

Vuole riunire in un solo posto statuti, guide, bilanci e verbali per i membri che ne hanno bisogno. La biblioteca contiene link, non file.

<p><img src="images/user-documents-add.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Documenti](https://fdittgen-png.github.io/deskilo/#/documents) e tocchi il pulsante più.
2. Compili **Titolo** e **Link (https://…)**.
3. Scelga **Archiviato su**, **Categoria** e **Visibile a**.
4. Tocchi **Salva**.

**Da sapere**

- La biblioteca richiede la funzionalità **Biblioteca documenti** e il permesso di gestirla.
- Rimuova un documento con il suo cestino: chiede prima **Rimuovere il documento?**
- I membri che possono aprire la biblioteca vedono i documenti consentiti, raggruppati per categoria.

**Vedi anche:** [Titolo del documento](#titolo-del-documento) · [Link](#link) · [Visibile a](#visibile-a)

<!-- anchor: user.documents.title -->
### Titolo del documento

**Destinatari:** Proprietario · Amministratore

Vuole che i membri riconoscano un documento a colpo d'occhio.

**Passaggi**

1. Nel modulo di aggiunta di un documento, digiti il **Titolo**.

**Da sapere**

- Un documento richiede un titolo e un link https://, altrimenti **Salva** viene rifiutato.
- Lo scriva pensando a chi legge, perché è la riga che vede nella biblioteca.

**Vedi anche:** [Aggiungere un documento alla biblioteca](#aggiungere-un-documento-alla-biblioteca)

<!-- anchor: user.documents.url -->
### Link

**Destinatari:** Proprietario · Amministratore

Vuole che il documento si apra dove già si trova.

**Passaggi**

1. Incolli il link di condivisione del suo drive in **Link (https://…)**.

**Da sapere**

- DesKilo conserva il link, non il file. I diritti di accesso restano gestiti dove si trova il documento.
- Il link deve iniziare con https://.

**Vedi anche:** [Archiviato su](#archiviato-su)

<!-- anchor: user.documents.provider -->
### Archiviato su

**Destinatari:** Proprietario · Amministratore

Vuole che i membri vedano dove è conservato il documento.

**Passaggi**

1. Scelga **Archiviato su**: Google Drive, OneDrive, SharePoint, Dropbox, Nextcloud o *Link*.

**Da sapere**

- È un'etichetta con un'icona. Nulla viene recuperato per Lei.

**Vedi anche:** [Link](#link)

<!-- anchor: user.documents.category -->
### Categoria

**Destinatari:** Proprietario · Amministratore

Vuole che la biblioteca si legga come uno scaffale ordinato.

**Passaggi**

1. Scelga una **Categoria**: **Statuto e legale**, **Guide e manuali**, **Bilanci**, **Verbali** oppure **Altri documenti**.

**Da sapere**

- La biblioteca raggruppa i documenti sotto questi titoli e mostra solo un titolo che ha almeno un documento.

**Vedi anche:** [Visibile a](#visibile-a)

<!-- anchor: user.documents.role -->
### Visibile a

**Destinatari:** Proprietario · Amministratore

Vuole alcuni documenti per tutti e alcuni solo per il consiglio.

**Passaggi**

1. Scelga **Visibile a**: **Tutti i membri**, **Admin e proprietari** oppure **Solo proprietari**.

**Da sapere**

- Lo fa rispettare il server. Un membro che non può vedere un documento non lo riceve affatto.

**Vedi anche:** [Aggiungere un documento alla biblioteca](#aggiungere-un-documento-alla-biblioteca)

<!-- anchor: user.workspace.export.space-xml -->
### Esportare lo spazio (XML)

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole un file con la piantina e le impostazioni, da conservare come copia di sicurezza, da riutilizzare o da trasferire in un altro spazio.

<p><img src="images/user-workspace-settings-tools--tools.it.b800f8256.jpg" width="280"></p>

**Passaggi**

1. Apra [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=tools) e vada a **Modelli e dati**.
2. Tocchi **Esporta lo spazio (XML)**.

**Da sapere**

- Contiene le impostazioni e la piantina. Non contiene mai membri, prenotazioni o dati finanziari, né il codice d'invito o le credenziali di pagamento.
- Con **Configurazione nel file dello spazio** attiva, il file contiene anche tariffe, aliquote IVA, regole, ruoli, le sue unità, le sue attività, i servizi e i carnet, e le sale dei corsi. Un insegnante, un cliente, un carnet venduto e un contatore non viaggiano mai, e un prezzo mantiene la sua valuta: uno spazio che conta in un'altra indica i propri.
- Viaggiano anche le liste che Lei prepara: gruppi e varianti di articoli, categorie di spesa, gruppi di clienti, condizioni di pagamento, addebiti, pass per ospiti e i prezzi dei posti. I codici degli articoli, le ricette, i report e tutto ciò che riguarda la cassa restano, come un prezzo concordato con un insegnante.
- Il file viene salvato sul suo dispositivo.

**Vedi anche:** [Importare lo spazio (XML)](#importare-lo-spazio-xml)

<!-- anchor: user.workspace.export.space-import -->
### Importare lo spazio (XML)

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole applicare a uno spazio un file esportato.

**Passaggi**

1. In [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=tools), sotto **Modelli e dati**, tocchi **Importa lo spazio (XML)**.
2. Scelga il file e legga l'anteprima: piani, uffici, scrivanie, posti e configurazione.
3. Tocchi **Sostituisci e importa**.

**Da sapere**

- Sostituisce la piantina attuale e sovrascrive le impostazioni. Non si può annullare.
- Ciò che questo spazio ha con lo stesso nome resta com'è, come ciò che è stato modificato qui. L'anteprima nomina ogni riga che non arriva e perché, e dopo **Non applicato** le nomina di nuovo, con **Configura** accanto a ciò che si completa qui. Un modello applicato a uno spazio risponde allo stesso modo e cita sotto **Ancora da fare qui** i corsi a cui manca ancora un insegnante.
- Quando uno spazio ha già delle prenotazioni, viene applicata solo la configurazione. La piantina viene mantenuta, e l'app lo dice.
- Un file illeggibile, o che non proviene da DesKilo, viene rifiutato con un messaggio chiaro.
- Quando il file contiene una configurazione e **Configurazione nel file dello spazio** è disattivata in questo spazio, l'app chiede prima: **Attiva e applica** la applica, **Importa senza la configurazione** importa il resto, e l'anteprima indica allora «Configurazione: non applicata.» Solo chi può modificare la configurazione si vede proporre di attivarla.

**Vedi anche:** [Esportare lo spazio (XML)](#esportare-lo-spazio-xml)

<!-- anchor: user.workspace.export.library -->
### Biblioteca degli spazi

**Destinatari:** Proprietario · Comproprietario · Amministratore con il permesso

Vuole partire da una configurazione che qualcuno ha preparato, o conservare la Sua con un nome. La biblioteca mostra entrambe, e può guardare dentro ciascuna prima di prendere qualcosa.

**Passaggi**

1. Attivi **Biblioteca degli spazi** in [Funzionalità](https://fdittgen-png.github.io/deskilo/#/features).
2. Apra [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=tools), vada a **Modelli e dati** e tocchi **Biblioteca degli spazi**.
3. Sotto **Partire dalla biblioteca** trova ciò che l'app porta con sé e ciò che altri Le offrono. Sotto **I suoi modelli** trova ciò che ha salvato.
4. Tocchi **Vedere il contenuto** su una scheda. Legge ciò che la configurazione porta, e **Tutte le impostazioni** le nomina una per una.

**Da sapere**

- Una scheda dice quanti piani, scrivanie e posti arrivano con essa, oppure **Senza pianta**. Sotto legge una descrizione e chi può vederla.
- Guardare non cambia nulla nel Suo spazio.
- Chi può aprire le impostazioni dello spazio vede la biblioteca. Solo un proprietario o un comproprietario attivo salva, prende e condivide.

**Vedi anche:** [Salva questo spazio come modello](#salva-questo-spazio-come-modello) · [Prendere una configurazione dalla biblioteca](#prendere-una-configurazione-dalla-biblioteca) · [Condividere una configurazione](#condividere-una-configurazione)

<!-- anchor: user.workspace.export.library-save -->
### Salva questo spazio come modello

**Destinatari:** Proprietario · Comproprietario

Vuole conservare il modo in cui è configurato il Suo spazio, per una seconda sede o per qualcuno che comincia.

**Passaggi**

1. Nella [biblioteca](https://fdittgen-png.github.io/deskilo/#/library), tocchi **Crea un modello**.
2. Inserisca un **Nome del modello**.
3. Sotto **Cosa viaggia**, tolga la spunta alle parti che devono restare da Lei.
4. Legga ciò che sta sotto **Mai pubblicato**, e i nomi che viaggiano con la pianta.
5. Scelga sotto **Chi può vederlo**, poi tocchi **Salva**.

**Da sapere**

- I Suoi prezzi viaggiano. Uno spazio che conta in un'altra valuta non li prende.
- Le persone non viaggiano mai, né ciò che hanno prenotato o acquistato, né chi tiene un corso. Anche il Suo indirizzo, i numeri fiscali e legali, le coordinate bancarie, le sedi, l'impaginazione dei documenti e i link ai Suoi documenti restano da Lei. I **Testi di invito** viaggiano solo se li seleziona.
- Quando un testo nomina una persona o contiene un indirizzo, un numero o un conto, non viene salvato nulla. L'app dice dove si trova: lo tolga lì, poi salvi di nuovo.
- Salvare di nuovo con lo stesso nome crea la versione successiva, al posto della precedente. Chi può vederlo non cambia, a meno che lei lo modifichi sotto **Chi può vederlo**.

**Vedi anche:** [Condividere una configurazione](#condividere-una-configurazione) · [Esportare lo spazio (XML)](#esportare-lo-spazio-xml)

<!-- anchor: user.workspace.export.library-take -->
### Prendere una configurazione dalla biblioteca

**Destinatari:** Proprietario · Comproprietario

Vuole usare una configurazione preparata senza perdere ciò che ha. Un'anteprima mostra prima ogni parte, e decide Lei.

**Passaggi**

1. Nella [biblioteca](https://fdittgen-png.github.io/deskilo/#/library), tocchi **Vedi le modifiche** sulla scheda.
2. Legga lo stato di ogni parte: **Nuovo**, **Cambia ciò che ha**, **Già uguale** o **Richiede attenzione**.
3. Selezioni ciò che vuole. Ciò che è nuovo è già selezionato. Ciò che cambierebbe qualcosa che ha non lo è, e nemmeno una parte che ha modificato qui: riporta **Personalizzato qui**.
4. Tocchi il pulsante che conta le Sue modifiche. Per i prezzi e i ruoli l'app chiede ancora una volta.

**Da sapere**

- Ciò che ha creato Lei con lo stesso nome resta com'è, e l'anteprima lo nomina.
- Quando ha rinominato o rimosso qualcosa che una versione precedente aveva portato, l'anteprima lo nomina sotto «Rinominato o rimosso qui». Selezioni quella parte e arriva di nuovo, accanto a ciò che ha già.
- Ciò che arriva senza prezzo resta disattivato finché non ne imposta uno. Dopo, **Non applicato** nomina ciò che non è arrivato, e **Ancora da fare qui** ciò che resta da fare.
- Quando c'è una versione più recente, la scheda lo dice e nomina la versione che usa. **Vedi le novità** apre la stessa anteprima: nulla si aggiorna da solo. Un posto che nella nuova versione ha un altro nome arriva accanto a quello vecchio.

**Vedi anche:** [Biblioteca degli spazi](#biblioteca-degli-spazi) · [Importare lo spazio (XML)](#importare-lo-spazio-xml)

<!-- anchor: user.workspace.export.library-share -->
### Condividere una configurazione

**Destinatari:** Proprietario · Comproprietario

Vuole che qualcun altro lavori come Lei: una persona, un'azienda con cui è collegato, o tutte le sedi della Sua organizzazione.

**Passaggi**

1. Nella [biblioteca](https://fdittgen-png.github.io/deskilo/#/library), apra il menu della configurazione sotto **I suoi modelli** e scelga **Le persone che invito**. L'app mostra ciò che contiene e Le chiede di confermare.
2. Apra di nuovo il menu e tocchi **Condividi…**.
3. Inserisca un **Indirizzo e-mail** e tocchi **Invita**, tocchi un'azienda sotto **Aziende collegate**, oppure attivi «Tutte le sedi di» con il nome della Sua organizzazione.
4. Per riprenderla, tocchi la croce accanto al nome, o disattivi le sedi.

**Da sapere**

- Con **Solo io** nessun altro la legge, anche se ci sono nomi nell'elenco. La finestra lo dice e propone di aprirlo. Con **Tutti (la biblioteca)** può leggerla chiunque acceda qui.
- Una persona invitata la legge appena accede con quell'indirizzo. In un'azienda collegata e nelle sedi la legge chi le configura. Un proprietario o un comproprietario attivo può prenderla lì.
- Quando il collegamento termina o una sede lascia l'organizzazione, l'accesso finisce subito. Ciò che è stato preso prima resta.
- Ciò che altri hanno preso è loro. Quando salva una nuova versione, la loro biblioteca lo dice, e decidono loro.

**Vedi anche:** [Salva questo spazio come modello](#salva-questo-spazio-come-modello) · [Organizzazione](#organizzazione-1)

<!-- anchor: user.workspace.export.config-pdf -->
### Esportare la configurazione (PDF)

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole un documento con ogni parametro, da leggere, firmare o consegnare a un commercialista.

<p><img src="images/user-workspace-export-reports.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Report](https://fdittgen-png.github.io/deskilo/#/reports?section=documents) e scelga **Documenti dello spazio**.
2. Tocchi **Esporta configurazione (PDF)**.

**Da sapere**

- È un'istantanea completa di impostazioni, membri e piantina. È una documentazione, non una copia di sicurezza: solo l'XML si può reimportare.

**Vedi anche:** [Esportare lo spazio (XML)](#esportare-lo-spazio-xml)

<!-- anchor: user.workspace.export.workspace-report -->
### Report dello spazio

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole lo spazio sotto forma di documento: i suoi posti, i prezzi e le regole.

**Passaggi**

1. Apra [Report](https://fdittgen-png.github.io/deskilo/#/reports?section=documents) e scelga **Documenti dello spazio**.
2. Tocchi **Report dello spazio**.

**Da sapere**

- Viene prodotto dal modello dello spazio dell'editor dei report, quindi il suo aspetto segue il disegno che ha scelto.

**Vedi anche:** [Esportare la configurazione (PDF)](#esportare-la-configurazione-pdf)

<!-- anchor: user.workspace.export.space-qr -->
### Codici QR degli spazi (PDF)

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole una scheda QR su ogni posto, scrivania, ufficio e piano, in modo che le persone prenotino o facciano il check-in scansionandola.

**Passaggi**

1. Apra [Report](https://fdittgen-png.github.io/deskilo/#/reports?section=documents) e scelga **Documenti dello spazio**.
2. Tocchi **Codici QR degli spazi (PDF)**.
3. Scelga **Dimensione della scheda**, **Dimensione del codice QR** e **Informazioni sulla scheda**, poi tocchi **Salva**.
4. Stampi, ritagli e incolli ogni scheda al suo posto.

**Da sapere**

- Richiede la funzionalità **Codici QR degli spazi**.
- Scansionare una scheda apre la stessa scheda che mostra il chiosco.

**Vedi anche:** [Un tablet a muro per il check-in](#modalità-chiosco-un-tablet-a-muro-per-il-check-in)

<!-- anchor: user.workspace.export.excel -->
### Esportare i dati (Excel)

**Destinatari:** Proprietario · Amministratore con il permesso

Vuole i suoi numeri in un foglio di calcolo per le sue analisi.

**Passaggi**

1. Apra [Report](https://fdittgen-png.github.io/deskilo/#/reports?section=documents) e scelga **Documenti dello spazio**.
2. Tocchi **Esporta i dati (Excel)**.

**Da sapere**

- Arriva come un unico ZIP: una cartella di lavoro con una scheda per prenotazioni, pagamenti, fatture, membri e piantina, un manifesto che conta le righe e i file conservati dello spazio.
- L'originale di ogni fattura elettronica ricevuta è, invariato, come XML o PDF, nella cartella **e-invoices-received** dello ZIP. Se uno non si è potuto leggere, il file **manifest.json** lo nomina e dice perché.
- Richiede la funzionalità **Esportazione dati (Excel)** e il permesso di esportare i dati. È solo un'esportazione: nulla la rilegge.

**Vedi anche:** [Esportare lo spazio (XML)](#esportare-lo-spazio-xml)

<!-- anchor: user.workspace.sites -->
### Sedi

**Destinatari:** Proprietario · Amministratore

Gestisce più di un indirizzo e vuole che ogni piano e ogni membro appartengano a quello giusto.

**Passaggi**

1. Attivi **Sedi** in [Funzionalità](https://fdittgen-png.github.io/deskilo/#/features).
2. Apra [Sedi](https://fdittgen-png.github.io/deskilo/#/settings/sites) e tocchi **Aggiungi una sede**.
3. Compili **Nome della sede**, **Via e numero**, **CAP**, **Città** e **Paese**. Il modulo inizia con l'indirizzo della sua attività: lo sostituisca con quello della sede. Solo il nome è obbligatorio.
4. Salvi, poi scelga i piani che le appartengono. **Da quando?** chiede il giorno in cui il piano cambia sede; è proposto oggi.

**Da sapere**

- **Sedi** non ha bisogno di posti: anche uno studio o un negozio con un secondo indirizzo la attiva. Solo un’attività con posti ha livelli da scegliere.
- La sede predefinita porta l'indirizzo dello spazio di lavoro. La sede di un membro è l'indirizzo che compare sui suoi documenti.
- Un piano resta nella sua sede se due contratti di locazione in corso coprissero poi lo stesso luogo. Dia prima al luogo un ultimo giorno in uno dei contratti: veda [I luoghi compresi in un contratto di locazione](#i-luoghi-compresi-in-un-contratto-di-locazione).
- Quanto precede quel giorno resta alla vecchia sede: i suoi costi e le sue prenotazioni. **Sedi precedenti**, sotto il piano, indica ciascuna con i suoi giorni.
- Un piano cambia sede oggi o in un giorno passato, mai in un periodo chiuso dei libri. Il rifiuto indica il primo giorno aperto.
- **Noto dal** significa che la sede prima di quel giorno non è stata registrata. I costi di un giorno precedente figurano nella prima sede nota.
- **Elimina questa sede** riporta i suoi piani e i suoi membri alla sede predefinita.
- Una sede che è una persona giuridica a sé può avere la propria registrazione e la propria partita IVA.

<!-- anchor: user.people.overview -->
## Membri, piani e fatturazione

Questo capitolo è destinato ai proprietari e agli amministratori di fatturazione. Segue il denaro dalla persona al listino: chi fa parte del Suo spazio e con quale piano, come è tariffato ogni piano, che cos'altro vende, come i membri La pagano e i costi che sostiene Lei stesso.

In questo capitolo:
- [Membri e piani](#membri-e-piani): l'elenco, la pagina del membro e tutto ciò che può impostare per una persona
- [Fatturazione](#fasce-tariffarie): fasce tariffarie, livelli di abbonamento, pacchetti di giorni e calendario di fatturazione
- [Servizi e accessori](#un-servizio): gli extra che vende
- [Istruzioni di pagamento e pagamenti online](#metodi-e-istruzioni-di-pagamento): come i membri La pagano
- [Spese programmate](#spese-programmate): costi che si ripresentano da soli

<!-- anchor: user.members.list -->
### Membri e piani

**Destinatari:** Amministratore · Proprietario

Vuole vedere chi fa parte del Suo spazio, con quale piano, e aprire chiunque per modificarne le impostazioni.

<p><img src="images/user-members-list.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Membri e piani](https://fdittgen-png.github.io/deskilo/#/members) dal menu.
2. Legga ogni riga: il nome, la quota del piano (oppure **Senza abbonamento**), il ruolo e uno stato quando non è quello abituale: **In attesa**, **In pausa** o **Uscito**.
3. Tocchi una riga per aprire la [pagina del membro](#la-pagina-del-membro) di quella persona.

**Da sapere**

- Quando ci sono persone con un piano completo che nessuno ha scelto, una riga sopra l'elenco dice quante sono e quanto costano questi piani al mese. **Vederli** le nomina; **Togliere questi piani** mette fine ai piani. I mesi già fatturati restano invariati.
- Quando addebiti o pagamenti di una persona senza account non sono mai stati registrati, una scheda sopra l'elenco dice quanti sono, di chi e l'importo. **Registrali** registra esattamente quell'importo; **Scartali** non registra nulla. Ciò che una delle sue regole di convalida lascia a qualcun altro resta in sospeso, e un messaggio dice chi si attende. Se qualcosa è cambiato da quando ha aperto la pagina, non viene registrato nulla e la scheda mostra il nuovo importo.
- Una riga mostra anche gli indicatori **max** e **alla volta** quando ha impostato un [limite di prenotazioni](#limite-di-prenotazioni) o più di una [prenotazione simultanea](#prenotazioni-simultanee).
- L'elenco non mostra alcun indirizzo e-mail; può trovare una persona con il suo indirizzo e leggerlo nella sua pagina. Al computer, **Colonne** sopra la tabella aggiunge la colonna dell'e-mail, solo per Lei.
- Un tablet a parete collegato come chiosco è contrassegnato con **Dispositivo**, e un'azienda che Lei gestisce come profilo gestito con **Azienda**. I filtri **Persone**, **Dispositivi** e **Aziende** sopra l'elenco mostrano un solo tipo alla volta.
- In base alle funzioni attive, la barra in alto (pulsanti con icona e suggerimento) offre **Notifica tutti gli admin**, **Aggiungi un profilo gestito** e, per i proprietari, **Invita un membro** e **Fatturazione**.
- Anche gli amministratori accedono a questa schermata; i comandi che cambiano il denaro o i ruoli restano al proprietario.

**Vedi anche:** [Invitare un membro](#invitare-un-membro) · [Fatturazione](#fasce-tariffarie)

<!-- anchor: user.members.invite -->
### Invitare un membro

**Destinatari:** Proprietario

Vuole che qualcuno si unisca al Suo spazio.

**Passaggi**

1. In [Membri e piani](https://fdittgen-png.github.io/deskilo/#/members), tocchi **Invita un membro**.
2. Condivida l'ID dello spazio o il suo codice QR, come descritto in [L'ID dello spazio](#lid-dello-spazio-di-lavoro).
3. Quando la persona chiede di unirsi, la sua riga appare come **In attesa**. La apra e scelga **Approva l'adesione** o **Rifiuta l'adesione**.

**Da sapere**

- Per rifiutare, può aggiungere un breve commento.
- Finché non decide, la persona non ha accesso allo spazio.

**Vedi anche:** [Membri in attesa e in pausa](#membri-in-attesa-e-in-pausa) · [Aggiungere un profilo gestito](#aggiungere-un-profilo-gestito)

<!-- anchor: user.members.managed -->
### Aggiungere un profilo gestito

**Destinatari:** Amministratore · Proprietario

Qualcuno non ha ancora un account, ma Lei vuole prenotare, fatturare e gestire per suo conto. Crea un profilo, lo gestisce Lei e lo consegna quando la persona si unisce.

<p><img src="images/user-members-managed.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In [Membri e piani](https://fdittgen-png.github.io/deskilo/#/members), tocchi **Aggiungi un profilo gestito**.
2. Compili l'identità della persona e salvi. La pagina del membro riporta quindi un indicatore **Gestito**. In uno spazio che prenota posti, **Piano** indica con cosa inizia la persona: **Nessun piano**, a meno che non scelga un livello con il suo prezzo al mese. Se la persona è forse già qui, il modulo lo dice: [Chi è già qui](#chi-è-già-qui).
3. Per correggere i dati in seguito, apra la pagina del membro e scelga **Modifica identità**.
4. Quando la persona è pronta, scelga **Consegna alla persona**. Viene creato un codice personale legato a questo profilo.
5. Ha cambiato idea prima che il codice fosse usato? Scelga **Revoca la consegna**.

**Da sapere**

- Se il Suo spazio richiede l'approvazione dei cambi di piano, anche un piano scelto qui la attende: fino ad allora la persona non ha alcun piano.
- Chi usa il codice rileva il profilo, con le sue prenotazioni, fatture e il suo abbonamento, una volta che Lei approva l'adesione.
- Nessuno può inviare un messaggio a un membro gestito, perché nessuno lo leggerebbe.
- La funzione deve essere attivata in [Funzionalità](#un-interruttore-di-funzionalità).

**Vedi anche:** [La pagina del membro](#la-pagina-del-membro)

<!-- anchor: user.members.already-here -->
### Chi è già qui

**Destinatari:** Amministratore · Proprietario

Lei aggiunge una persona o un'azienda che la Sua attività forse conosce già. Il modulo lo dice prima del salvataggio, così nessuno compare due volte nei Suoi elenchi.

**Passaggi**

1. Compili il modulo di un nuovo cliente fatturato, un profilo gestito, un cliente, un professionista o un fornitore. Ogni volta che lascia un campo, DesKilo confronta ciò che ha inserito con le schede della Sua attività.
2. Legga la riga sotto il campo. Dice chi è già qui e a che titolo: «Sophie Martin è già qui: cliente da marzo 2026, 3 fatture». Sopra compare **Probabilmente la stessa persona o azienda** quando coincide la partita IVA, il numero di registrazione o l'indirizzo e-mail; **Potrebbe essere la stessa persona o azienda** quando coincide il telefono, oppure il nome e il codice postale.
3. Se è la stessa, scelga **Usa questa scheda**. Prosegue con la scheda che c'è già invece di crearne una seconda. Se la persona è qui con un altro ruolo, Lei le aggiunge quello che manca.
4. Se non lo è, scelga **È qualcun altro**. La riga scompare e, appena salva, DesKilo ricorda che non sono la stessa.

**Da sapere**

- Non si unisce nulla: nessuno dei due pulsanti riunisce due schede. Per unire due schede già esistenti, veda [Due schede di una stessa persona](#due-schede-di-una-stessa-persona).
- Quando coincide solo il nome, la riga è piccola e non chiede nulla, perché molte persone hanno lo stesso nome. Usi la scheda se è quella giusta, oppure prosegua semplicemente.
- La riga non La ferma mai: può salvare senza rispondere.
- Un'azienda per cui la persona forse lavora, o una persona che forse è un contatto dell'azienda, viene solo nominata.
- Le righe di [un file che importa](#importare-dati-da-un-file) sono confrontate allo stesso modo, e ognuna dice chi è già qui.

**Vedi anche:** [Clienti fatturati](#clienti-fatturati) · [Aggiungere un profilo gestito](#aggiungere-un-profilo-gestito) · [Professionisti](#professionisti)

<!-- anchor: user.members.page -->
### La pagina del membro

**Destinatari:** Amministratore · Proprietario

Vuole tutto su una persona in un'unica pagina: chi è, che cosa ha prenotato, come contattarla, che cosa deve e ogni impostazione che può modificare.

<p><img src="images/user-members-page--top.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Tocchi un membro in [Membri e piani](https://fdittgen-png.github.io/deskilo/#/members).
2. Legga la parte alta della pagina: **In questo momento** mostra le prossime prenotazioni, poi vengono i recapiti e la posizione finanziaria.
3. Usi i pulsanti sotto il nome per un'azione rapida. In base alle funzioni e ai Suoi diritti vedrà alcuni di questi: **Messaggi**, **E-mail**, **Aggiungi un servizio** o **Invia l'accordo finanziario**.
4. Passi a **Gestisci** per modificare le impostazioni della persona, raggruppate in **Iscrizione**, **Regole di prenotazione**, **Fatturazione** e **Badge e accesso**.

**Da sapere**

- Ogni riga di impostazione mostra il valore attuale, quindi raramente serve aprirla per conoscere la risposta.
- La Sua pagina è più breve: nessuno può concedersi dei diritti da solo.
- Se la pagina non è attivata per il Suo spazio, le stesse azioni compaiono in un elenco quando tocca la riga.
- **Ruoli qui** mostra che cosa è la persona per la Sua attività e permette di aggiungere un ruolo; veda [Ruoli qui](#ruoli-qui). Quando un membro se ne va, chi gestisce i membri sa quali ruoli restano senza di lui.
- **Presente due volte?** unisce due schede della stessa persona o azienda; veda [Due schede di una stessa persona](#due-schede-di-una-stessa-persona).

**Vedi anche:** [Le azioni sul membro](#le-azioni-sul-membro) · [Ruoli e comproprietari](#la-matrice-dei-ruoli)

<!-- anchor: user.members.roles-here -->
### Ruoli qui

**Destinatari:** Amministratore · Proprietario

Una persona può essere più cose per la Sua attività: membro, cliente, insegnante, dipendente, fornitore. Lei vuole vederle insieme, aggiungerne una senza riscrivere il nome e terminarne una senza toccare le altre.

**Passaggi**

1. Apra la [pagina del membro](#la-pagina-del-membro) o la scheda di un [cliente fatturato](#clienti-fatturati) e cerchi **Ruoli qui**. Ogni ruolo ha una riga, con le date quando sono note; tocchi una riga con la freccia per aprire la scheda.
2. Per dare alla persona un altro ruolo, lo scelga sotto **Aggiungi un ruolo**. Si apre il modulo che già conosce, compilato e collegato alla persona.
3. Per terminare un ruolo, vada dove si è sempre terminato. Prima, l'attività nomina i ruoli che restano e, per chi insegna, quante lezioni sono ancora previste.
4. Spunti un ruolo di quell'elenco per terminarlo oggi insieme. Le caselle partono vuote: ciò che non spunta resta com'è.

**Buono a sapersi**

- Vede solo i ruoli che ha il diritto di leggere. **Aggiungi un ruolo** offre solo ciò che manca, è attivo e può essere dato da Lei.
- Un ruolo non dà accesso allo spazio né diritti nell'app.
- Chi insegna o è dipendente è prima di tutto membro: i due ruoli sono offerti sulla pagina di un membro attivo.
- Se un ruolo spuntato non si può terminare, viene nominato e può riprovare. Ciò che è già terminato resta terminato.
- Quando un membro se ne va, la sua scheda di insegnante resta, senza più collegamento alla persona.

**Vedi anche:** [Terminare un'iscrizione](#terminare-uniscrizione) · [Impiego e dipendenti](#impiego-e-dipendenti)

<!-- anchor: user.members.two-records -->
### Due schede di una stessa persona

**Destinatari:** Amministratore · Proprietario

La stessa persona o azienda compare due volte nei Suoi elenchi, per esempio come membro e come cliente fatturato. Lei vuole una sola scheda che mostri tutto, senza modificare alcun documento.

**Passaggi**

1. Apra una delle due: la sua [pagina del membro](#la-pagina-del-membro) o la sua scheda tra i [clienti fatturati](#clienti-fatturati). Sotto **Presente due volte?**, scelga **Unire a un’altra scheda**.
2. Scelga la seconda scheda. Può cercare tra i membri, gli ex membri e i clienti fatturati; chi condivide una parola del nome compare per primo.
3. Legga **In che cosa differiscono**. Si confrontano nome, azienda, indirizzo, Paese, partita IVA, numero di registro, indirizzo e-mail, telefono e metodo di pagamento. Ciò che Lei non ha il diritto di leggere è nominato, ma non mostrato.
4. Scelga sotto **Quale scheda resta?**. Quella scheda conserva i propri dati. L'altra vi confluisce e conserva anche i suoi: non viene cancellato nulla. Una partita IVA o un numero di registro che manca alla scheda che resta viene ripreso dall'altra. Se la scheda che resta ha un proprio accesso e nessun dato di fatturazione, il numero resta dov'è: solo quella persona compila il suo profilo. La separazione lo toglie di nuovo, a meno che sia stato modificato nel frattempo.
5. Legga **Che cosa succede**, poi scelga **Unire**. Si apre la scheda che resta, con una riga per quella che vi è confluita.

**Che cosa passa.** Ciò che deve ancora avvenire passa alla scheda che resta: lezioni future, corsi con lezioni ancora da tenere, tessere con sedute residue, abbonamenti in corso, posti prenotati, bozze di fatture, preventivi e ordini, e inoltre le persone di contatto, gli altri indirizzi e i codici articolo.

**Che cosa resta alla vecchia scheda.** Le fatture emesse, i pagamenti, le tessere esaurite e le lezioni passate restano dove sono stati registrati. Lei li vede insieme a quelli della scheda che resta, e il suo importo aperto conta entrambi. Una fattura emessa non viene mai riscritta: conserva il suo numero, il suo nome e il suo indirizzo. Un pagamento può saldare una fattura dell'una o dell'altra scheda, ma [Raggruppare le fatture in una sola](#raggruppare-le-fatture-in-una-sola) prende solo le fatture di una scheda alla volta.

**Quando viene rifiutato.** La pagina indica ogni motivo. Se è possibile al contrario, lo dice.

- Ha scelto due volte la stessa scheda, o una che non rappresenta né una persona né un'azienda: ne scelga un'altra. Se una è già unita, scelga la scheda in cui è confluita, oppure la separi prima.
- Entrambe hanno un proprio accesso, una delle due insegna qui o una è assunta qui: le schede restano separate.
- La scheda che confluisce ha l'accesso o è di un membro: lasci che resti quella scheda. Può anche terminare prima un'iscrizione.
- La scheda che confluisce ha un ruolo con diritti: tolga prima il ruolo.
- Una è la Sua scheda, ha fascicoli che Lei non può leggere o dati che Lei non vede: chieda a chi può farlo.
- Le partite IVA o i numeri di registro sono diversi: corregga quello sbagliato nella sua scheda.
- Una è una persona, l'altra un'azienda: se sono la stessa, indichi l'azienda in entrambe le schede o in nessuna.
- Entrambe sono collegate a un'attività in DesKilo: termini prima uno dei due collegamenti.
- Entrambe sono prenotate alla stessa lezione, o un posto prenotato non si concilia con le prenotazioni della scheda che resta: annulli una delle due; un posto si può anche spostare.
- La scheda che confluisce ha qualcosa di aperto: un ordine, un preventivo inviato o accettato, addebiti in nessuna fattura, una richiesta che attende una decisione, un pagamento in corso o una sala noleggiata per un giorno futuro. Prima lo concluda.
- Qualcosa deve restare invariato per legge: questo vincolo deve prima terminare.
- L'app non sa descrivere il motivo: la aggiorni e guardi di nuovo.

**Separare di nuovo.** Nella scheda che resta, scelga **Separare di nuovo** nella riga dell'unione. L'altra torna a essere una scheda a sé, e ciò che era passato le ritorna. Ciò che Lei ha aggiunto da allora alla scheda che resta rimane lì. Se qualcosa che era passato è stato usato o modificato, per esempio una tessera, le due restano unite e la pagina lo nomina.

**Buono a sapersi**

- **Clienti fatturati** deve essere attivo, e Le servono i diritti **Gestire i membri** e **Gestire i clienti fatturati**. Chi gestisce solo i membri vede le unioni, ma non può modificarle.
- Nessun accesso e nessun ruolo passa all'altra scheda. Se qualcuno aveva [accesso alle fatture](#accesso-con-account-per-un-cliente-fatturato) della scheda che confluisce, quell'accesso termina, e la separazione non lo ripristina.
- La scheda unita non è più proposta negli elenchi e nelle ricerche. Un vecchio link a essa dice che è stata unita, e **Andare a quella scheda** apre quella che resta.
- Un'e-mail su una vecchia fattura, come un sollecito, va all'indirizzo e-mail della scheda che resta, se ne ha uno.

**Vedi anche:** [Ruoli qui](#ruoli-qui) · [Clienti fatturati](#clienti-fatturati) · [Terminare un'iscrizione](#terminare-uniscrizione)

<!-- anchor: user.members.actions -->
### Le azioni sul membro

**Destinatari:** Amministratore · Proprietario

Vuole sapere dove si trova ogni impostazione e chi può modificarla.

<p><img src="images/user-members-actions--membership.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra una [pagina del membro](#la-pagina-del-membro) e vada a **Gestisci**.
2. In **Iscrizione**, scelga **Sospendi l'iscrizione** o **Riattiva l'iscrizione**, imposti la [Comproprietà](#comproprietà), scelga **Trasforma in chiosco** oppure **Termina l’iscrizione** (vedi [Terminare un'iscrizione](#terminare-uniscrizione)).
3. In **Regole di prenotazione**, imposti il [Limite di prenotazioni](#limite-di-prenotazioni), le [Prenotazioni simultanee](#prenotazioni-simultanee) e il [Trattamento IVA](#trattamento-iva); l'interruttore **Prenotazioni di uno spazio intero** compare quando la funzione è attiva.
4. In **Fatturazione**, imposti l'[Abbonamento](#labbonamento-di-un-membro), [Quando i giorni finiscono](#quando-i-giorni-finiscono) e la [Negoziazione di prezzo](#negoziazione-di-prezzo).
5. In **Badge e accesso**, apra **Badge** per emettere o revocare i badge della persona.

**Da sapere**

- Le modifiche di fatturazione e di iscrizione spettano al proprietario. Gli amministratori impostano i limiti di prenotazione.
- Non può mai modificare i Suoi limiti né la Sua comproprietà.
- Solo i membri attivi offrono la maggior parte di queste righe.

**Vedi anche:** [Regole di prenotazione](#limite-di-prenotazioni) · [Gruppo fatturazione](#labbonamento-di-un-membro)

<!-- anchor: user.members.pending -->
### Membri in attesa e in pausa

**Destinatari:** Amministratore · Proprietario

Un nuovo arrivato attende la Sua decisione, oppure un membro si prende una pausa, e Lei vuole che lo spazio lo tratti di conseguenza.

<p><img src="images/user-members-pending--membership.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra il membro la cui riga indica **In attesa**.
2. Sotto **Iscrizione**, scelga **Approva l'adesione** per far entrare la persona, oppure **Rifiuta l'adesione** per rifiutarla.
3. Per sospendere un membro attivo, apra la sua pagina e scelga **Sospendi l'iscrizione**.
4. Per riammetterlo, scelga **Riattiva l'iscrizione**.

**Da sapere**

- La decisione su un nuovo membro può essere presa anche tramite le regole di convalida, come descritto in [Regole di convalida](#regole-di-convalida-ambito-per-ambito).
- La sospensione è riservata ai proprietari e conserva tutta la cronologia.
- Un membro che se n'è andato mostra **Uscito** e non può essere sospeso.
- Una sospensione e una modifica della quota contano a mesi interi, dal primo mese il cui primo giorno cade alla loro data o dopo; nulla è calcolato pro rata. Un mese già fatturato mantiene quanto indica la sua fattura; una modifica conta dal primo mese non ancora fatturato. Un mese sospeso dal primo giorno non deve alcuna quota di abbonamento e non include mezze giornate; una sospensione che inizia il 15 lascia quel mese addebitato per intero e libera il successivo. La scheda **Piano** di un membro elenca le modifiche programmate, con i mesi addebitati e liberi, e il primo estratto in cui compare una modifica della quota. Per cambiare un piano, scegliete **Il prima possibile** o **Dal primo di un mese**; una sospensione prende il giorno in cui inizia e, se noto, il giorno **Di nuovo attivo il**. Prima di applicare, l'attività dice cosa significa il cambiamento in denaro e quante prenotazioni cadono nei mesi liberati; una data impossibile viene rifiutata con la più vicina possibile.

**Vedi anche:** [Invitare un membro](#invitare-un-membro)

<!-- anchor: user.members.leaving -->
### Terminare un'iscrizione

**Destinatari:** Amministratore · Proprietario

Qualcuno lascia il Suo spazio. Lei termina la sua iscrizione e decide se continuare a fatturargli.

**Passaggi**

1. Apra la [pagina del membro](#la-pagina-del-membro), vada a **Gestisci** e scelga **Termina l’iscrizione**. Serve il diritto di gestire i membri.
2. Legga che cosa termina e che cosa resta. L'iscrizione termina oggi: la persona non può più aprire lo spazio, usare qui un badge né prenotare, e un cambio di piano o una pausa previsti vengono annullati. Le fatture emesse e gli importi aperti restano come sono; le prenotazioni già fatte restano finché qualcuno non le annulla.
3. Sotto **Ancora cliente?**, scelga **Sì, mantieni come cliente** per continuare a fatturare alla persona sulla stessa scheda, oppure **No, non più cliente**. Sì è proposto quando una fattura è ancora aperta o un ordine è ancora in corso, e il motivo sta sotto la domanda.
4. Scelga **Termina l’iscrizione**.

**Da sapere**

- **L'ultimo mese si fattura ancora.** A chi se ne va si fattura il mese del suo ultimo giorno: il piano che aveva il primo giorno di quel mese, per il mese intero, e l'uso come prenotato. Chi se ne va il primo di un mese deve quel mese; chi era in pausa il primo deve solo l'uso. I mesi successivi non si fatturano. Finito il mese, la persona compare in [Fatturare il mese](#fatturare-il-mese) finché non è fatturato; se mancano dati, l'elenco lo dice.
- Prima, l'attività nomina gli altri ruoli che la persona mantiene; veda [Ruoli qui](#ruoli-qui).
- La domanda compare quando **Clienti fatturati** è attivo e Lei può gestire sia i membri sia i clienti fatturati. Chi è già cliente lo resta, e l'attività lo dice. Un cliente non ha accesso allo spazio e non può prenotare nulla.
- Se il Suo spazio vuole la conferma di un validatore, la persona resta membro fino alla decisione. La Sua scelta attende con la richiesta; se la richiesta viene rifiutata, decade.
- Può decidere più tardi: sulla pagina della persona uscita, scelga **Mantieni come cliente**, oppure **Riporta tra i clienti** quando la sua scheda è stata archiviata. L'iscrizione resta terminata. Non è proposto se i dati della persona sono stati cancellati.
- Nessuno termina qui la propria iscrizione, e un proprietario cede prima lo spazio.

**Vedi anche:** [Clienti fatturati](#clienti-fatturati) · [Membri in attesa e in pausa](#membri-in-attesa-e-in-pausa)

<!-- anchor: user.members.subscription -->
### L'abbonamento di un membro

**Destinatari:** Proprietario

Vuole stabilire a quale quota dei giorni del mese ha diritto un membro. La quota determina la fascia tariffaria, e la fascia stabilisce il prezzo mensile.

<p><img src="images/user-members-subscription.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra la pagina del membro, vada a **Fatturazione** e tocchi **Abbonamento**.
2. Scelga **Senza abbonamento**, uno dei livelli che offre, oppure digiti un numero in **Personalizzato (1–100)**.
3. Tocchi un livello per applicarlo, oppure **Salva** per un valore personalizzato.

**Da sapere**

- I livelli proposti sono quelli che ha scelto in [Livelli di abbonamento](#livelli-di-abbonamento).
- Come proprietario può sempre digitare un valore personalizzato.
- **Senza abbonamento** è per i visitatori che acquistano carnet. Non può essere combinato con il pagamento a consumo: scelga prima un blocco o un pacchetto.

**Vedi anche:** [Fasce tariffarie](#fasce-tariffarie) · [Quando i giorni finiscono](#quando-i-giorni-finiscono)

<!-- anchor: user.members.overage-policy -->
### Quando i giorni finiscono

**Destinatari:** Proprietario

Vuole decidere che cosa succede quando un membro ha esaurito l'intera disponibilità mensile.

<p><img src="images/user-members-overage-policy.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra la pagina del membro, vada a **Fatturazione** e tocchi **Quando i giorni finiscono**.
2. Scelga **Blocca ulteriori prenotazioni**, **Addebita l'extra (a consumo)** o **Richiedi l'acquisto di un pacchetto**.

**Da sapere**

- Il pagamento a consumo è disattivato per un membro senza abbonamento, perché gli permetterebbe di prenotare gratis.
- Il prezzo dell'eccedenza deriva dalla [fascia tariffaria](#eccedenza); i pacchetti derivano dai [Pacchetti di giorni](#pacchetti-di-giorni).

**Vedi anche:** [L'abbonamento di un membro](#labbonamento-di-un-membro)

<!-- anchor: user.members.reservation-limit -->
### Limite di prenotazioni

**Destinatari:** Amministratore · Proprietario

Vuole limitare quante prenotazioni aperte un membro può avere in totale.

<p><img src="images/user-members-reservation-limit.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra la pagina del membro, vada a **Regole di prenotazione** e tocchi **Limite di prenotazioni**.
2. Tocchi **Nessun limite**, un valore predefinito (1, 2, 3, 5 o 10), oppure digiti un numero in **Personalizzato (1–100)**.
3. Tocchi **Salva** per un numero personalizzato.

**Da sapere**

- Conta tutte le prenotazioni aperte, qualunque sia la data. È cosa diversa dalle [prenotazioni simultanee](#prenotazioni-simultanee), che contano le sovrapposizioni.
- L'elenco mostra **max** e il numero accanto al membro.
- Non può impostare il Suo limite.

**Vedi anche:** [Limiti di prenotazione](#limiti-di-prenotazione)

<!-- anchor: user.members.simultaneous -->
### Prenotazioni simultanee

**Destinatari:** Amministratore · Proprietario

Vuole consentire a un membro di avere prenotazioni sovrapposte nel tempo, ad esempio due posti contemporaneamente.

<p><img src="images/user-members-simultaneous.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra la pagina del membro, vada a **Regole di prenotazione** e tocchi **Prenotazioni simultanee**.
2. Scelga **Predefinita dello spazio**, oppure un numero: 1, 2, 3 o 5.

**Da sapere**

- **Predefinita dello spazio** segue il numero impostato in [Disponibilità](#regole-di-prenotazione); uno significa un posto alla volta.
- Non è la stessa cosa del [limite di prenotazioni](#limite-di-prenotazioni), che conta tutte le prenotazioni aperte.
- Non può impostare le Sue.

**Vedi anche:** [Regole di prenotazione](#regole-di-prenotazione)

<!-- anchor: user.members.vat-treatment -->
### Trattamento IVA

**Destinatari:** Amministratore · Proprietario

Vuole indicare all'app che cos'è questo membro ai fini dell'IVA, così le sue fatture riportano l'imposta corretta.

<p><img src="images/user-members-vat-treatment.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra la pagina del membro, vada a **Regole di prenotazione** e tocchi **Trattamento IVA**.
2. Scelga **Automatico**, **IVA nazionale**, **Inversione contabile**, **Fuori UE** o **Acquirente esente**.
3. Per **Acquirente esente**, digiti il **Motivo di esenzione (stampato sulla fattura)**.
4. Tocchi **Salva**.

**Da sapere**

- **Automatico** applica il luogo della prestazione: una postazione, un ufficio o una sala porta la Sua IVA per qualsiasi cliente; solo un servizio generico (vedi [Luogo della prestazione di un servizio](#luogo-della-prestazione-di-un-servizio)) va in inversione contabile per un'impresa di un altro Paese UE, o è fuori campo per un'impresa fuori dall'UE. Un consumatore paga la Sua IVA ovunque viva. La finestra mostra cosa fa il trattamento scelto di ogni tipo di riga.
- **Inversione contabile** è pensata solo per un membro che acquista servizi non connessi ai locali: vale per tutte le righe.
- Lo stesso gruppo offre **Qualità del cliente** (**Professionista**, **Consumatore** o **Non indicata**), che stabilisce quali clausole di pagamento stampa una fattura. Richiede il permesso di emettere fatture.
- **Inversione contabile**, **Fuori UE** e **Acquirente esente** vengono registrati, ma le fatture di questi membri non si possono ancora emettere nell'app: si emettono fuori dall'app con il Suo commercialista.
- La funzione **IVA secondo il cliente** deve essere attiva perché compaia la riga del trattamento IVA, visibile ad amministratori e proprietari; le aliquote si impostano in [Aliquote IVA](#impostare-le-aliquote).

**Vedi anche:** [Regime IVA](#regime-iva)

<!-- anchor: user.members.negotiation -->
### Negoziazione di prezzo

**Destinatari:** Amministratore fatturazione · Proprietario

Ha concordato con un membro un prezzo diverso dalla Sua tariffa e vuole registrarlo come accordo, senza sovrascrivere la tariffa.

<p><img src="images/user-members-negotiation.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra la pagina del membro, vada a **Fatturazione** e tocchi **Negoziazione di prezzo**.
2. Legga la tabella: la prima riga è il **Canone mensile**, con quanto il membro paga ora e il nuovo prezzo accanto. **Aggiungi un servizio** porta una riga per un servizio o un pacchetto, e **Aggiungi** una per **Eccedenza per mezza giornata** o **Sconto sui supplementi**. Cambi solo i prezzi che differiscono; l'**Occupazione** sta sopra la tabella.
3. Aggiunga una **Nota** se utile.
4. Tocchi **Proponi per la convalida**.

**Da sapere**

- Una riga uguale alla tariffa non propone nulla. Quanto è concordato oggi torna come righe, con la tariffa accanto. Il nuovo canone mensile sta sopra il pulsante.
- L'accordo attende la convalida prima di applicarsi, come descritto in [Regole di convalida](#regole-di-convalida-ambito-per-ambito).
- Per un mese intero vale un solo accordo: l'ultimo confermato tra quelli già iniziati il primo giorno del mese. Un accordo successivo vale dal suo primo mese, con la sua occupazione; i mesi precedenti mantengono il loro. L'estratto e la fattura di un mese addebitano lo stesso.
- Finché un prezzo proposto attende, i prezzi del membro dicono che cosa è stato proposto, da quando e **In attesa di:** con i nomi. **Ritira** riprende la Sua proposta. Se Lei è il proprietario e nessun altro può decidere, **Decidere da sé** la risolve, e viene registrato.
- Una volta attivo, il membro lo vede nella sua pagina Finanze, con **Chi può vedere questo**. Chi può solo consultare le negoziazioni lo vede come **Sola lettura**.

**Vedi anche:** [Fasce tariffarie](#fasce-tariffarie)

<!-- anchor: user.members.co-ownership -->
### Comproprietà

**Destinatari:** Proprietario

Vuole che qualcuno condivida la proprietà con Lei, oppure subentri se Lei se ne va.

<p><img src="images/user-members-co-ownership.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra la pagina del membro, vada a **Iscrizione** e tocchi **Comproprietà**.
2. Scelga **Nessuna comproprietà**, **Comproprietario attivo** oppure **Successore**.
3. Per rendere subito proprietario a tutti gli effetti un comproprietario, scelga **Promuovi a proprietario ora**.

**Da sapere**

- Un comproprietario attivo ha subito i permessi da proprietario e subentra automaticamente se Lei se ne va.
- Un successore diventa proprietario quando è promosso o quando il proprietario se ne va.
- Nell'elenco dei membri la riga mostra **Comproprietario** o **Successore**.
- Richiede che la funzione **Comproprietari** sia attiva e non può modificare la propria comproprietà.

**Vedi anche:** [La matrice dei ruoli](#la-matrice-dei-ruoli)

<!-- anchor: user.money.billing.fee-bands -->
### Fasce tariffarie

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole fissare il prezzo dei Suoi piani: quanto costa un mese per ogni quota di giorni e quanto costa una mezza giornata extra.

**Senza posti**, la pagina chiede un solo importo: **Canone mensile**, quanto paga un membro ogni mese. In tal caso non ci sono quote né livelli di abbonamento. **Pacchetti di giorni** e il prezzo di una mezza giornata extra compaiono solo dove si prenotano posti. Un'attività che ha già più fasce mantiene la sua tabella.

<p><img src="images/user-money-billing-fee-bands--bands.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Fatturazione](https://fdittgen-png.github.io/deskilo/#/billing) dal menu.
2. Sotto **Fasce tariffarie**, la tabella mostra l'intervallo, il canone mensile e l'eccedenza di ogni fascia. Tocchi una fascia per impostare **Fino a %**, **Canone mensile** ed **Eccedenza** accanto alla tabella, poi tocchi **Applica**.
3. Tocchi **Aggiungi fascia** per dividere l'ultima fascia. Per eliminare una fascia, la apra e tocchi **Rimuovi fascia**.
4. Se addebita l'IVA, scelga l'**Aliquota IVA** a cui è tassata la tariffa. Viene salvata con la pagina. A un'attività non registrata ai fini IVA non si chiede alcuna aliquota, da nessuna parte.
5. Tocchi **Salva** per salvare le fasce.

**Da sapere**

- Ogni riga inizia dove finisce la precedente e l'ultima termina sempre al 100 %. Se le fasce non tornano, la schermata indica «Le fasce devono crescere e terminare al 100%.»
- I prezzi sono lordi: l'IVA è inclusa, se il Suo spazio la applica.
- Eliminare una fascia ne unisce l'intervallo a quella precedente.

**Vedi anche:** [L'abbonamento di un membro](#labbonamento-di-un-membro) · [Livelli di abbonamento](#livelli-di-abbonamento)

<!-- anchor: user.money.billing.band-to -->
#### Fino a %

Il limite superiore della fascia, da 1 a 100. La fascia successiva inizia dove termina questa, quindi una percentuale rientra sempre in una sola fascia. L'ultima fascia è fissa a 100.

<!-- anchor: user.money.billing.band-fee -->
#### Canone mensile

Quanto costa un mese in questa fascia. Quando applica l'IVA, la riga mostra la quota di IVA inclusa.

<!-- anchor: user.money.billing.band-overage -->
#### Eccedenza

Il prezzo di una mezza giornata oltre la disponibilità, per i membri la cui regola è il pagamento a consumo.

<!-- anchor: user.money.billing.levels -->
### Livelli di abbonamento

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole scegliere quali percentuali offrire quando assegna un piano a qualcuno.

<p><img src="images/user-money-billing-fee-bands--levels.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In [Fatturazione](https://fdittgen-png.github.io/deskilo/#/billing), trovi **Livelli di abbonamento**.
2. La tabella elenca i livelli suggeriti (25 %, 50 %, 75 %, 100 %) e i Suoi. Tocchi un livello suggerito per offrirlo o no, poi tocchi **Applica**.
3. Per aggiungerne uno Suo, tocchi **Aggiungi livello**, digiti un numero in **Livello (1–100)** e tocchi di nuovo **Aggiungi livello**.
4. Tocchi **Salva**.

**Da sapere**

- Un'attività senza posti, dove tutti pagano lo stesso, non ha livelli: fissa un solo [Canone mensile](#fasce-tariffarie).
- I livelli che sceglie sono quelli proposti nell'[Abbonamento](#labbonamento-di-un-membro) di un membro.
- Per rimuovere un livello che ha aggiunto, lo apra e tocchi **Rimuovi il livello**.

**Vedi anche:** [Fasce tariffarie](#fasce-tariffarie)

<!-- anchor: user.money.billing.level-value -->
#### Valore del livello

Una percentuale da 1 a 100: la quota dei giorni del mese inclusa nel piano.

<!-- anchor: user.money.billing.custom-level -->
#### Consenti un valore concordato

L'interruttore **Consenti un valore personalizzato concordato** viene salvato insieme ai livelli. Come proprietario può sempre digitare una percentuale personalizzata nell'**Abbonamento** di un membro, qualunque sia lo stato di questo interruttore.

<!-- anchor: user.money.billing.packages -->
### Pacchetti di giorni

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole vendere blocchi di giorni ai membri che hanno esaurito la loro disponibilità.

<p><img src="images/user-money-billing-fee-bands--packages.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In [Fatturazione](https://fdittgen-png.github.io/deskilo/#/billing), trovi **Pacchetti di giorni**. La tabella mostra i giorni, il prezzo e l'aliquota IVA di ogni pacchetto, e un interruttore. Tocchi un pacchetto per correggerlo accanto alla tabella.
2. Disattivi un pacchetto per smettere di venderlo, o lo riattivi per venderlo di nuovo.
3. Per creare un pacchetto, segua [Nuovo pacchetto](#nuovo-pacchetto).

**Da sapere**

- **Pacchetti di giorni** compare solo dove si prenotano posti.
- I membri la cui regola è **Richiedi l'acquisto di un pacchetto** li acquistano quando i loro giorni finiscono.
- Un pacchetto già venduto conserva prezzo, giorni e aliquota. Per cambiarli, lo disattivi e ne aggiunga uno nuovo.

**Vedi anche:** [Quando i giorni finiscono](#quando-i-giorni-finiscono)

<!-- anchor: user.money.billing.package-new -->
### Nuovo pacchetto

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole aggiungere un blocco di giorni al Suo listino.

<p><img src="images/user-money-billing-fee-bands--new.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In [Fatturazione](https://fdittgen-png.github.io/deskilo/#/billing), sotto **Pacchetti di giorni**, tocchi **Aggiungi pacchetto**. Digiti il nome, i giorni e il prezzo.
2. Se addebita l'IVA, scelga la sua **Aliquota IVA**.
3. Tocchi **Aggiungi pacchetto** per aggiungerlo.

**Da sapere**

- Il pacchetto è in vendita non appena compare, attivato.
- Dove la funzione carnet è attiva, sotto compare una tabella **Carnet**. Tocchi un carnet per correggerlo, o ne aggiunga uno allo stesso modo.
- Per vendere un carnet, apra la pagina del membro e tocchi **Vendi un carnet**. Lo scelga dall'elenco, che mostra il prezzo con IVA e la validità; il pulsante indica l'importo prima che Lei lo tocchi.

**Vedi anche:** [Pacchetti di giorni](#pacchetti-di-giorni)

<!-- anchor: user.money.billing.package-name -->
#### Nome del pacchetto

Ciò che i membri vedono quando acquistano e ciò che dice la riga della fattura.

<!-- anchor: user.money.billing.package-days -->
#### Giorni del pacchetto

Quanti giorni concede il pacchetto, uno o più.

<!-- anchor: user.money.billing.package-price -->
#### Prezzo del pacchetto

Il prezzo dell'intero pacchetto, lordo. La riga mostra i giorni, il prezzo e, quando si applica l'IVA, l'IVA inclusa.

<!-- anchor: user.money.billing.schedule -->
### Calendario di fatturazione

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole scegliere quando partono le due fatture automatiche: l'abbonamento prima del mese e il consumo del mese dopo la sua fine.


**Passaggi**

1. Apra [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=payments) e il gruppo **Pagamenti e fatturazione**.
2. Tocchi **Calendario di fatturazione**.
3. Sotto **Abbonamento, in anticipo**, attivi o disattivi **Emetti automaticamente** e scelga i **Giorni prima dell’inizio del mese**. La riga sotto indica la data risultante.
4. Sotto **Il mese appena concluso**, attivi o disattivi **Emetti automaticamente**. Attivi **Anche quando non c’è nulla da pagare** per inviare un documento a zero.
5. Tocchi **Salva**.

**Da sapere**

- Ciascuna metà richiede che la sua funzione sia attivata in [Funzionalità](#un-interruttore-di-funzionalità): «Fatture di abbonamento» e «Fatture di fine mese».
- La fattura di abbonamento può quindi riferirsi a un mese non ancora iniziato.
- Le fatture partono di notte, da sole. Una notte in cui l’esecuzione non ha avuto luogo viene recuperata finché dura il mese. Per i mesi precedenti non viene emesso nulla: li fatturi Lei in [La schermata Fatturazione](#la-schermata-fatturazione).
- Sotto i giorni legge quando è avvenuta l’ultima esecuzione, quante fatture ha emesso e quante no. Tocchi quel numero, o **Mostra i motivi**, per vedere per chi e perché. L’esecuzione successiva riprova.
- Lo stesso elenco nomina le spese previste non registrate e le esecuzioni non riuscite. Vede le spese previste solo se può vedere le spese.

**Vedi anche:** [Regole di sollecito](#regole-di-sollecito) · [Fasce tariffarie](#fasce-tariffarie)

<!-- anchor: user.money.services.overview -->
### Un servizio

**Destinatari:** Proprietario · Amministratore fatturazione

Vende qualcosa che non è un posto: un armadietto, la stampa, il caffè. Lo elenca una volta e lo aggiunge al mese di un membro con un tocco.

<p><img src="images/user-money-services-overview.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Servizi](https://fdittgen-png.github.io/deskilo/#/services) dal menu.
2. Tocchi un servizio per modificarlo, oppure il pulsante più per creare un **Nuovo servizio**.
3. Compili il [Nome](#nome-del-servizio), il [Prezzo](#prezzo-del-servizio) e, se applica l'IVA, l'**Aliquota IVA**.
4. Tocchi **Salva**.

**Da sapere**

- Un servizio non viene mai eliminato, solo disattivato, perché le fatture vi fanno riferimento.
- Se qualcun altro ha modificato lo stesso campo di un servizio mentre Lei lo aveva aperto, nulla viene sovrascritto: il modulo indica sotto il campo che cosa è salvato ora e che cosa Lei ha visto, e Lei prende quel valore o tiene il Suo.
- Un servizio che proviene da una scorta mostra quanti ne restano, oppure **Esaurito**.
- Per registrarne uno per un membro, usi **Aggiungi un servizio** sulla sua pagina. Scelga il servizio e la quantità; il pulsante indica l'importo. Il mese è quello in corso; **Un altro mese** permette di tornare indietro.
- **Mostra sulla nostra pagina pubblica**: la pagina pubblica, la sua scheda in Scopri e la ricerca per servizio riportano i primi 12 servizi pubblici, nell'ordine dell'elenco dei servizi (categoria, poi nome). L'elenco indica quanti servizi sono pubblici e segnala quelli che la pagina non mostra.
- **Condizioni di confronto**: una volta pubblico un servizio, indichi per cosa si intende il prezzo, cosa offre, per quante persone, chi può usufruirne e i costi aggiuntivi. I visitatori confrontano il suo prezzo con quello di un altro luogo solo se ognuna di queste condizioni è indicata, nella stessa valuta; una condizione lasciata su **Non indicato** mostra il servizio a sé, mai in classifica.

**Vedi anche:** [Accessori](#accessori) · [La pagina del membro](#la-pagina-del-membro)

<!-- anchor: user.money.services.name -->
#### Nome del servizio

Ciò che dice la riga della fattura. Se lo rinomina, cambiano solo i nuovi documenti.

<!-- anchor: user.money.services.price -->
#### Prezzo del servizio

Il prezzo di un'unità, lordo: il membro paga esattamente questo importo e l'IVA ne fa parte. L'**Aliquota IVA** decide soltanto quanta parte è imposta.

<!-- anchor: user.money.services.supply -->
#### Luogo della prestazione di un servizio

Dove è dovuta l'IVA su questo servizio. **Connesso ai locali**, il valore predefinito di un'attività che prenota spazi, mantiene la Sua IVA per qualsiasi cliente: una postazione, un ufficio, una sala e ciò che si usa sul posto sono tassati dove si trova l'immobile. Scelga **Servizio generico (non connesso ai locali)** solo per ciò che non è legato all'edificio, come la gestione della posta o un ufficio virtuale: per un'impresa di un altro Paese UE quella riga va allora in inversione contabile, e per un'impresa fuori dall'UE è fuori campo; un consumatore paga sempre la Sua IVA. Ogni addebito registrato conserva la scelta valida in quel momento. Un'attività che non prenota spazi inizia invece un nuovo servizio come servizio generico, un valore predefinito che Lei conferma: ogni scelta dell'elenco dice come è tassata. Un servizio esistente conserva la sua classe quando Lei attiva o disattiva la prenotazione degli spazi. Il campo compare quando Lei applica l'IVA e la funzione **Luogo della prestazione per servizio** è attiva, oppure quando la Sua attività non prenota spazi. Si trova dietro **Altro**, la cui riga dice la scelta attuale.

<!-- anchor: user.money.services.active -->
#### Attivo

Quando modifica un servizio, l'interruttore **Attivo** decide se può ancora essere venduto. Lo disattivi per qualcosa di dismesso; l'elenco lo mostra in grigio e scrive **Inattivo**.

<!-- anchor: user.money.services.session -->
#### Offerto come sessione

Con la funzione **Lezioni e appuntamenti** attiva, **Offerto come** dice se il servizio è **Una lezione**, **Un appuntamento** o **Un corso**, oppure **Non è una sessione**. Il tipo di attività decide quale viene per primo: uno **Studio** mostra prima **Una lezione**, un **Ambulatorio** o un **Salone** **Un appuntamento**. Una sessione ha una durata, e la **Capienza abituale** va da 1 a 1000. **Livello**, **Tipo di sala** e **Erogato online** sono facoltativi. Un modo di offrire che questa versione non conosce appare come **Offerto in altro modo** e resta com'è. Un nuovo servizio comincia con quel modo; ne scelga un altro nell’elenco. **Livello** e **Tipo di sala** si scelgono tra quelli in uso, con **Nuovo livello** e **Nuovo tipo** in fondo all’elenco; **Qualsiasi sala** non ne chiede nessuno. Quando nessuna sala in uso è di quel tipo, il servizio lo dice, nell’elenco e nel suo modulo, con **Scegli un tipo di sala**: un appuntamento allora non si può prenotare, una lezione si può comunque pianificare senza sala.

Una lezione dell'orario costa quanto costa il suo servizio, IVA inclusa: un carnet, un abbonamento o una lezione di prova paga il posto. Un nuovo prezzo vale per le lezioni future che nessuno ha prenotato; una lezione prenotata conserva il prezzo a cui è stata prenotata. Una lezione a 0 è gratuita, e una sessione di un corso non ha un prezzo proprio. Chi prenota legge questo prezzo accanto alla lezione, con la sua aliquota IVA, o che il suo carnet la copre. I posti ancora non pagati stanno in **Cosa la aspetta** per chi gestisce la fatturazione.

Con la funzione **Corsi su richiesta** attiva, una lezione o un corso ha anche un **Modo di partecipare**: **Come lo fissa l’attività** (l’impostazione Corsi: modo di partecipare, **Prenotare un posto** se non la cambia), **Prenotare un posto** o **Su richiesta**. Su richiesta, una persona invia una richiesta e chi prenota per chiunque la accetta o la rifiuta; una richiesta accettata prenota il posto verificando di nuovo le regole del corso, e una richiesta in attesa non trattiene alcun posto. Un appuntamento si prenota sempre. Le impostazioni dicono quando le richieste si chiudono prima dell’inizio (24 ore se non le cambia), quanto può essere lungo il messaggio di una richiesta, chi decide (anche il professionista, per le proprie sessioni, se lo desidera) e cosa fa l’accettazione quando il corso è pieno.

<!-- anchor: user.money.services.promotion -->
#### Promozione

Con la funzione **Prezzi promozionali** attiva, un servizio o un articolo può avere un **Prezzo promozionale**, con un **Primo giorno** e un **Ultimo giorno**, entrambi facoltativi: vuoto, nessun limite da quel lato. Finché la data della sua attività è compresa tra i due, la cassa addebita il prezzo promozionale, una riga di preventivo o di fattura scelta dal catalogo lo prende, e un’etichetta del prezzo lo mostra con il prezzo normale sopra, barrato. Uno sconto alla cassa si calcola sul prezzo promozionale. Il prezzo promozionale è superiore a zero e inferiore al prezzo normale, e l’ultimo giorno è lo stesso del primo o successivo; un prezzo normale abbassato al di sotto viene rifiutato. Uno scontrino o una fattura mantiene il prezzo addebitato: una correzione rimborsa quel prezzo, finita o no la promozione. Svuoti il prezzo promozionale per terminare una promozione.

<!-- anchor: user.money.accessories -->
### Accessori

**Destinatari:** Amministratore · Proprietario

Noleggia attrezzatura insieme a un posto, come un monitor o una sedia, e applica un supplemento per ogni mezza giornata.

<p><img src="images/user-money-accessories-edit.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Accessori](https://fdittgen-png.github.io/deskilo/#/accessories) dal menu.
2. Tocchi un accessorio, oppure il pulsante più per un **Nuovo accessorio**.
3. Compili **Nome** e **Supplemento per mezza giornata**; scelga l'**Aliquota IVA** se il Suo spazio applica l'IVA.
4. Disattivi **Attivo** per smettere di offrirlo, poi tocchi **Salva**.

**Da sapere**

- L'elenco mostra ogni supplemento come importo «per mezza giornata», oppure **Nessun supplemento**.
- Come i servizi, gli accessori si disattivano, non si eliminano mai.
- La funzione deve essere attiva in [Funzionalità](#un-interruttore-di-funzionalità).

**Vedi anche:** [Un servizio](#un-servizio)

<!-- anchor: user.money.payments.methods -->
### Metodi e istruzioni di pagamento

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole che i membri sappiano come pagarLa con bonifico o portafoglio elettronico, senza che Lei invii ogni volta i dati.

<p><img src="images/user-money-payments-methods.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Istruzioni di pagamento](https://fdittgen-png.github.io/deskilo/#/payment-methods) dal menu.
2. Compili ciò che si applica: **IBAN**, **Nome della banca**, **Numero di conto**, il codice della banca, **BIC / SWIFT**.
3. Aggiunga i portafogli che accetta: **Link o nome PayPal.me**, **Numero di telefono Wero**, **Numero di telefono o nome utente Lydia**, **Wisetag o link di pagamento Wise**.
4. Aggiunga un'**Indicazione della causale** se i membri devono citare qualcosa.
5. Tocchi **Salva**.

**Da sapere**

- I membri vedono questi dati su un estratto non pagato. Lasci tutto vuoto per non mostrare nulla.
- Il campo del codice della banca prende il nome dal Suo Paese: sort code, routing number o codice bancario.
- Questo è il pagamento manuale. Per far pagare i membri con carta nell'app, veda [Il fornitore di pagamento](#il-fornitore-di-pagamento).

**Vedi anche:** [Credenziali del fornitore](#credenziali-del-fornitore)

<!-- anchor: user.money.payments.provider -->
### Il fornitore di pagamento

**Destinatari:** Proprietario

Vuole che i membri paghino online un conto aperto, sul Suo account presso il fornitore.

<p><img src="images/user-money-payments-provider.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Attivi la funzione dei pagamenti online in [Funzionalità](#un-interruttore-di-funzionalità).
2. Apra [Pagamenti online](https://fdittgen-png.github.io/deskilo/#/payment-config) dal menu.
3. Trovi il fornitore che usa: **PayPal**, **Carta di credito (Stripe)**, **Mollie — iDEAL, Bancontact…** o **Wero (tramite Mollie)**.
4. Compili le sue chiavi, come descritto in [Credenziali del fornitore](#credenziali-del-fornitore), e tocchi **Salva**.
5. Verifichi che la scheda riporti **Configurato**.

**Da sapere**

- Ogni fornitore è una scheda a sé con un indicatore di stato, **Configurato** o **Non configurato**.
- Wero si paga tramite Mollie: inserisca la stessa chiave API di Mollie e lo stesso URL di ritorno sulla scheda Wero come su quella di Mollie.
- I fornitori applicano le proprie commissioni. Il bonifico manuale resta gratuito.
- **Rimuovi** cancella un fornitore.

**Vedi anche:** [Metodi di pagamento](#metodi-e-istruzioni-di-pagamento)

<!-- anchor: user.money.payments.credentials -->
#### Credenziali del fornitore

Le chiavi provengono dalla dashboard del fornitore: **Client ID**, **Secret**, **Ambiente**, **ID webhook** e **URL di ritorno** per PayPal; **Chiave segreta**, **Segreto di firma webhook** e **URL di ritorno** per Stripe; **Chiave API** e **URL di ritorno** per Mollie e Wero. Tenga separate le chiavi di prova e quelle reali: tutte le chiavi che inserisce devono appartenere alla stessa modalità.

Uno spazio reale incassa solo con chiavi reali: con chiavi di prova, il pagamento online di un membro viene rifiutato. Per Stripe, l'endpoint del webhook ascolta anche **charge.dispute.created** e **charge.refunded**: un pagamento che il fornitore storna (un rimborso o una contestazione) viene allora segnato come stornato, e lei corregge il saldo del membro. Scelga anche **refund.created**, **refund.updated**, **refund.failed**, **charge.dispute.updated**, **charge.dispute.closed**, **charge.dispute.funds_withdrawn** e **charge.dispute.funds_reinstated**: ogni rimborso e ogni contestazione viene allora conservato con il proprio importo, e un pagamento torna valido quando il suo rimborso non è riuscito o la sua contestazione è stata vinta. Un endpoint che invia solo i primi due continua a funzionare. Finché nessuno che vede le finanze lo segna come **Esaminato** sotto **Stornati dal fornitore** nella schermata dei pagamenti, la panoramica indica quanti storni attendono.

Un'installazione che si limita a provare i pagamenti può impostare `DESKILO_ALLOW_TEST_PAYMENTS=true` nell'ambiente delle sue funzioni: gli ordini si aprono allora con chiavi di prova e gli eventi in modalità di prova vengono elaborati; non deve mai essere impostato su un'installazione che incassa pagamenti reali.

I segreti sono conservati sul server e non vengono mai più mostrati. Un segreto salvato riporta **Impostato — lasci vuoto per mantenere**; digiti un nuovo valore per sostituirlo.

<!-- anchor: user.money.expenses.schedule -->
### Spese programmate

**Destinatari:** Membro · Amministratore · Proprietario

Paga qualcosa che si ripresenta, come internet o l'elettricità. La descrive una volta e l'app Le presenta ogni scadenza.

<p><img src="images/user-money-expenses-schedule.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Finanze](https://fdittgen-png.github.io/deskilo/#/money) e la vista **Pagamenti**.
2. Tocchi **Spese programmate**. Le programmazioni esistenti mostrano importo, regola, stato e prossima data.
3. Tocchi **Programma una spesa ricorrente** e compili il modulo, come descritto in [Che cosa](#che-cosa) e nei campi successivi.
4. Tocchi **Programma**.

**Da sapere**

- Una nuova programmazione è **In attesa di validazione** finché i validatori non la confermano, poi **Attiva**. Può anche finire **Rifiutata** o **Terminata**.
- Ogni scadenza Le viene poi presentata prima di essere conteggiata: la confermi all'importo convalidato, oppure a un altro importo con una spiegazione, che viene convalidata di nuovo.
- Tocchi **Termina questa programmazione** per fermarne una. Quelle concluse sono elencate sotto **Terminate e rifiutate**.
- Se può registrare le fatture dei fornitori, il modulo chiede **Chi paga**. **Lo anticipo e mi viene rimborsato** è la programmazione descritta qui. **L'azienda paga il fornitore** crea invece un contratto dell'azienda, che nessuno convalida e le cui fatture vengono approvate: veda [Costi ricorrenti](#costi-ricorrenti).
- La funzione deve essere attiva in [Funzionalità](#un-interruttore-di-funzionalità).

**Vedi anche:** [Regole di convalida](#regole-di-convalida-ambito-per-ambito)

<!-- anchor: user.money.expenses.what -->
#### Che cosa

<p><img src="images/user-money-expenses-what.it.b8fa17aa9.jpg" width="280"></p>

Il nome che ogni occorrenza porta, ad esempio Internet. Lo scriva come vorrà rileggerlo in seguito. L'**Importo** è quanto costa una occorrenza, e la **Descrizione** è un testo facoltativo per chi convalida.

<!-- anchor: user.money.expenses.amount -->
#### Importo

Quanto costa una occorrenza, nella valuta del Suo spazio. Un importo diverso alla conferma richiede una spiegazione e viene convalidato di nuovo.

<!-- anchor: user.money.expenses.description -->
#### Descrizione

Testo facoltativo per i validatori, ad esempio un numero di contratto o un riferimento del fornitore.

<!-- anchor: user.money.expenses.starts-on -->
#### Prima occorrenza

La data della prima scadenza. Ogni data successiva si calcola da qui.

<!-- anchor: user.money.expenses.every -->
#### Ogni

L'intervallo, un numero e un'unità: giorni, settimane, mesi o anni. Ogni 1 mese si legge «mensile».

<!-- anchor: user.money.expenses.times -->
#### Numero di volte

Il campo **Ripetizioni (vuoto = fino alla data di fine)**: quante occorrenze generare.

<!-- anchor: user.money.expenses.ends-on -->
#### Fino al

**Fino al (facoltativo)** è la data dopo la quale non viene più generato nulla. Con un numero e una data insieme, la serie si ferma al primo dei due limiti raggiunto. Senza nessuno dei due, prosegue finché non la termina.

<!-- anchor: user.invoicing.overview -->
## Imposte, fatturazione e contabilità

Per i proprietari e gli amministratori di fatturazione: chi è Lei come venditore, come si gestisce l'IVA, dove vanno le fatture elettroniche, che aspetto hanno i Suoi documenti e il ritmo mensile con cui si emettono, si inviano e si sollecitano le fatture.

> **Attenzione** DesKilo stampa ciò che Lei dichiara e verifica che i dati richiesti siano presenti. Non certifica le Sue fatture, il Suo trattamento IVA né la Sua contabilità. Ogni volta che una sezione qui sotto dice «confermi con il Suo commercialista», lo faccia.

In questo capitolo:
- Che cosa emette l'app da sé e che cosa resta al Suo commercialista
- La Sua identità legale e le menzioni stampate su ogni fattura
- IVA: regime, numero, aliquote, gruppi e dichiarazione periodica
- Fatturazione elettronica: dove viene inviata la fattura leggibile dalle macchine
- Il modello PDF della fattura e l'editor dei report
- Emettere e chiudere un mese: la schermata Fatturazione, la fatturazione del mese, una fattura e un cliente, i pagamenti e le note di credito, l'assistente di chiusura mensile, il raggruppamento, le spese condivise
- I solleciti di pagamento
- Il registro fatture, le esportazioni contabili e l'analisi aziendale

<!-- anchor: user.invoicing.scope -->
### Che cosa emette l'app e che cosa resta al Suo commercialista

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole sapere, prima di affidarsi, quali fatture DesKilo emette da sé e quali continua a emettere con il Suo commercialista. Questo è il perimetro di questa versione.

| Situazione | Nell'app | Fuori dall'app |
|---|---|---|
| Uno spazio nell'Unione europea, nel Regno Unito, in Svizzera o in Canada, che addebiti l'IVA o no | Fatture emesse, numerate, inviate e seguite | — |
| Una postazione, un ufficio o una sala, qualunque sia il cliente, anche all'estero | Emesse con la Sua IVA: il luogo della prestazione è l'edificio | — |
| Lavori su un edificio o terreno all'estero, per un'impresa | Emesse senza IVA, dopo che ha confermato che il cliente la deve lì | I clienti privati e una registrazione IVA all'estero, con il Suo commercialista |
| Uno spazio in un altro paese | Prenotazioni, estratti e pagamenti | Le fatture, con il Suo commercialista |
| Merce venduta a un cliente all’estero, da un’impresa in Francia o in Germania | Fatturata senza IVA quando [tutte le condizioni](#merce-per-un-altro-paese-senza-iva) sono soddisfatte | I casi rifiutati, con il Suo commercialista |
| Un servizio generico a un'impresa di un altro Paese UE | Emesso senza IVA (inversione contabile), una volta che la sua partita IVA è risultata valida | La fattura senza quella verifica, con il Suo commercialista |
| Acquirente esente | Registrato sul membro | Le fatture, con il Suo commercialista |
| Fattura elettronica | Il file EN 16931, inviato alla piattaforma che configura | La scelta della piattaforma e ciò che il sistema nazionale Le chiede |
| Contabilità | Esportazioni ricostruite da fatture e pagamenti | Il libro mastro, la chiusura e i conti |
| Dichiarazione IVA | Gli importi, calcolati da fatture e pagamenti | La presentazione all'amministrazione fiscale |

**Da sapere**

- La fattura elettronica ha tre passi: DesKilo produce la fattura strutturata; il connettore la invia alla Sua piattaforma; la piattaforma la recapita al cliente e all'amministrazione secondo il sistema nazionale. Un file valido è solo il primo passo.
- In Francia solo una piattaforma autorizzata (plateforme agréée) può trasmettere fatture nell'ambito della riforma, e DesKilo non lo è: configuri la piattaforma che sceglie. Tutte le imprese interessate devono poter ricevere fatture elettroniche dal 1° settembre 2026; le PMI e le microimprese devono emetterle dal 1° settembre 2027.
- DesKilo non tiene una contabilità in partita doppia: il Suo commercialista completa i file esportati.
- Questa tabella cambia con l'app. Quando una riga passa nell'app, questa sezione lo dice.

**Vedi anche:** [Emettere una fattura](#emettere-una-fattura) · [La piattaforma di fatturazione elettronica](#la-piattaforma-di-fatturazione-elettronica) · [Esportazioni contabili](#esportazioni-contabili) · [Regime IVA](#regime-iva)

<!-- anchor: user.money.legal.identity -->
### La Sua identità legale

**Destinatari:** Proprietario

Vuole che le Sue fatture La indichino correttamente: chi è, come è registrato e come applica l'IVA.

**Passaggi**

1. Apra [Spazio di lavoro](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=payments) e tocchi **Identità legale e fatturazione elettronica**, oppure vada direttamente a [Identità legale e fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/legal-identity).
2. Proceda dall'alto: prima il regime IVA, poi gli identificativi, l'indirizzo e le **Menzioni di fatturazione**.
3. Tocchi **Salva**: il pulsante resta visibile sotto la pagina ed è offerto appena qualcosa cambia. In una finestra ampia, il nome di ogni sezione sta accanto ai suoi campi.

**Da sapere**

- La schermata mostra solo i campi che il Suo regime IVA richiede: il motivo per cui non si applica l'IVA è chiesto solo se non la applica. Cambi il regime e il modulo si adegua.
- La penale di mora, l'indennizzo per il recupero e lo sconto per pagamento anticipato compaiono dove la legge del Suo paese li richiede sulla fattura a un'impresa (la Francia, per esempio).
- Un campo che il Suo regime o paese non usa resta visibile finché contiene un valore: nulla di salvato viene mai nascosto.
- Le fatture già emesse conservano l'identità con cui sono state firmate. Una modifica vale per le successive.
- Solo i proprietari possono aprire questa schermata.

**Vedi anche:** [Regime IVA](#regime-iva) · [Tipo di organizzazione](#tipo-di-organizzazione) · [Fatturazione elettronica](#la-piattaforma-di-fatturazione-elettronica)

<!-- anchor: user.money.legal.seller-kind -->
### Tipo di organizzazione

**Destinatari:** Proprietario

Gestisce un'impresa oppure un'associazione senza scopo di lucro, e le Sue fatture devono rispecchiarlo.

<p><img src="images/user-money-legal-seller-kind--f.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Identità legale e fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/legal-identity) e scorra fino a **Menzioni di fatturazione**.
2. Scelga **Impresa** o **Associazione (non profit)**.
3. Tocchi **Salva**.

**Da sapere**

- Per un'associazione cambiano i testi di esempio (ad esempio una registrazione come RNA invece di un registro delle imprese). Quali clausole di pagamento vengono stampate dipende dal Suo Paese e dalla qualità del cliente, non dal tipo di organizzazione.
- Un'associazione senza attività commerciale è normalmente fuori dal campo di applicazione dell'IVA. La schermata Le segnala se sceglie «esente» per un'associazione; confermi la scelta giusta con il Suo commercialista.

**Vedi anche:** [Qualità del cliente](#qualità-del-cliente-predefinita) · [Regime IVA](#regime-iva)

<!-- anchor: user.money.legal.customer-capacity -->
### Qualità del cliente predefinita

**Destinatari:** Proprietario

Ai clienti professionisti e ai privati non spettano le stesse clausole di pagamento. Lei imposta il valore predefinito per lo spazio.

<p><img src="images/user-money-legal-customer-capacity--f.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In **Menzioni di fatturazione**, trovi **Qualità del cliente predefinita**.
2. Scelga **Non indicata**, **Professionista** o **Consumatore**.
3. Tocchi **Salva**.

**Da sapere**

- I valori legali predefiniti di penale di mora, indennità di recupero e sconto si applicano solo ai clienti professionisti di uno spazio in Francia; per gli altri Paesi non viene stampato nulla, salvo ciò che ha scritto Lei. Un consumatore non riceve mai l'indennità di recupero.
- La qualità propria di un membro prevale su questo valore predefinito.
- Ogni fattura conserva le clausole con cui è stata emessa.

**Vedi anche:** [Penale di mora](#penale-di-mora) · [Indennità di recupero](#indennità-di-recupero)

<!-- anchor: user.money.legal.legal-form -->
### Forma giuridica e capitale

**Destinatari:** Proprietario

Le Sue fatture indicano la forma giuridica della Sua impresa e, se previsto, il suo capitale sociale.

<p><img src="images/user-money-legal-legal-form--f.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In **Menzioni di fatturazione**, tocchi **Forma giuridica e capitale**.
2. In **Forma giuridica**, scelga la forma della Sua impresa dall'elenco del Suo Paese, ad esempio S.r.l. o S.p.A.
3. Se la forma ha un capitale sociale, lo inserisca in **Capitale sociale**. La riga sottostante mostra la menzione come la stampano le fatture, ad esempio «S.r.l. con capitale sociale di 10.000 €».
4. Tocchi **Salva**.

**Da sapere**

- Se la Sua forma non è nell'elenco, scelga **Altra: mantenere il mio testo** e digiti la riga così come deve essere stampata, fino a 300 caratteri (un'associazione potrebbe scrivere «Associazione non riconosciuta»).
- In un Paese senza elenco digita Lei stesso la riga.
- Se aveva digitato la riga prima che esistesse l'elenco e si legge come una forma dell'elenco, lo schermo propone quella voce; tocchi **Usala** per adottarla, oppure mantenga il Suo testo.
- Verifichi con il Suo commercialista la dicitura esatta richiesta per la Sua forma giuridica.

**Vedi anche:** [Registro delle imprese](#registro-delle-imprese)

<!-- anchor: user.money.legal.registration -->
### Registro delle imprese

**Destinatari:** Proprietario

Indica dove è registrata la Sua organizzazione.

<p><img src="images/user-money-legal-registration--f.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In **Menzioni di fatturazione**, tocchi **Registro delle imprese**.
2. Digiti la riga di registrazione, ad esempio «RCS Saint-Brieuc 680 357 910». Un'associazione può inserire un numero RNA e, se ne ha uno, un SIRET.
3. Tocchi **Salva**.

**Da sapere**

- Questa riga è una menzione stampata sul documento. L'identificativo di cui ha bisogno la fattura elettronica è il [numero di registrazione](#numero-di-registrazione) o la [partita IVA](#partita-iva), a seconda del Suo regime.

**Vedi anche:** [Forma giuridica e capitale](#forma-giuridica-e-capitale)

<!-- anchor: user.money.legal.payment-terms -->
### Condizioni di pagamento

**Destinatari:** Proprietario

Indica entro quando le fatture sono da pagare.

<p><img src="images/user-money-legal-payment-terms--f.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In **Menzioni di fatturazione**, tocchi **Condizioni di pagamento**.
2. Digiti le Sue condizioni, ad esempio «Pagamento entro 30 giorni dalla data della fattura».
3. Tocchi **Salva**.

**Da sapere**

- Lasciato vuoto, le fatture stampano «Pagamento al ricevimento.»
- Un membro può avere condizioni di pagamento proprie; queste vengono stampate sui documenti di quel membro.
- I solleciti non leggono questo testo: contano dalla data della fattura più **Giorni per pagare prima del primo promemoria** nelle regole di sollecito. Le condizioni di pagamento sono solo ciò che il documento stampa. Il primo è previsto il giorno dopo.

**Vedi anche:** [Regole di sollecito](#regole-di-sollecito)

<!-- anchor: user.money.legal.late-penalty -->
### Penale di mora

**Destinatari:** Proprietario

Indica la penale per il pagamento in ritardo.

<p><img src="images/user-money-legal-late-penalty--f.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In **Menzioni di fatturazione**, tocchi **Penale di mora**.
2. Digiti la Sua clausola, oppure la lasci vuota.
3. Tocchi **Salva**.

**Da sapere**

- Lasciato vuoto, non viene inventato nulla al posto Suo, salvo per uno spazio in Francia che fattura a un cliente professionista: allora viene stampata la dicitura di legge (tre volte il tasso di interesse legale).
- Confermi con il Suo commercialista la clausola che si applica al Suo Paese.

**Vedi anche:** [Qualità del cliente predefinita](#qualità-del-cliente-predefinita)

<!-- anchor: user.money.legal.recovery -->
### Indennità di recupero

**Destinatari:** Proprietario

Indica l'indennità forfettaria per i costi di recupero crediti.

<p><img src="images/user-money-legal-recovery--f.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In **Menzioni di fatturazione**, tocchi **Indennità di recupero**.
2. Digiti la Sua clausola, oppure la lasci vuota.
3. Tocchi **Salva**.

**Da sapere**

- Lasciata vuota, l'indennità forfettaria di 40 € viene stampata solo sulle fatture di uno spazio in Francia a un cliente professionista.
- Un consumatore non riceve mai questa menzione.

**Vedi anche:** [Qualità del cliente predefinita](#qualità-del-cliente-predefinita)

<!-- anchor: user.money.legal.escompte -->
### Sconto per pagamento anticipato

**Destinatari:** Proprietario

Indica se pagare in anticipo dà diritto a uno sconto.

<p><img src="images/user-money-legal-escompte--f.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In **Menzioni di fatturazione**, tocchi **Sconto per pagamento anticipato**.
2. Digiti le condizioni del Suo sconto, oppure lasci vuoto.
3. Tocchi **Salva**.

**Da sapere**

- Lasciato vuoto, le fatture di uno spazio in Francia a un cliente professionista stampano «Nessuno sconto per pagamento anticipato.»; altrove la riga è omessa, salvo che ne scriva una.

**Vedi anche:** [Condizioni di pagamento](#condizioni-di-pagamento)

<!-- anchor: user.money.legal.insurance -->
### Assicurazione professionale

**Destinatari:** Proprietario

Se la Sua attività richiede di indicare l'assicurazione professionale, viene stampata sulle Sue fatture.

<p><img src="images/user-money-legal-insurance--f.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In **Menzioni di fatturazione**, tocchi **Assicurazione professionale**.
2. Digiti l'assicuratore, la polizza e la copertura geografica come devono comparire.
3. Tocchi **Salva**.

**Da sapere**

- Non c'è alcun valore predefinito: un campo vuoto non stampa nulla.
- L'obbligo di indicarla dipende dalla Sua attività. Chieda al Suo commercialista.

**Vedi anche:** [Menzioni particolari](#menzioni-particolari)

<!-- anchor: user.money.legal.special-mentions -->
### Menzioni particolari

**Destinatari:** Proprietario

Una Sua riga che deve comparire su ogni fattura.

<p><img src="images/user-money-legal-special-mentions--f.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In **Menzioni di fatturazione**, tocchi **Menzioni particolari**.
2. Digiti il testo.
3. Tocchi **Salva**.

**Da sapere**

- Non viene stampato nulla quando il campo è vuoto.
- Sotto le menzioni, quando la funzione **Finestra indirizzo** è attiva, **Finestra indirizzo** stabilisce dove si trova l'indirizzo del destinatario, in modo che sia visibile attraverso la finestra della busta.

**Vedi anche:** [Il modello PDF della fattura](#il-modello-pdf-della-fattura)

<!-- anchor: user.money.vat.regime -->
### Regime IVA

**Destinatari:** Proprietario

Dichiara la posizione della Sua organizzazione ai fini dell'IVA. La scelta stabilisce quale numero richiedono i Suoi documenti.

<p><img src="images/user-money-vat-regime--f.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Identità legale e fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/legal-identity).
2. Sotto **Addebita l’IVA?**, scelga **La nostra attività è fuori campo IVA (associazione, ente pubblico)**, **Siamo sotto il limite delle piccole imprese** oppure **Addebitiamo l’IVA**.
3. Tocchi **Salva**.

**Da sapere**

- Fuori dal campo di applicazione dell'IVA: non viene stampata alcuna partita IVA; La identifica il numero di registrazione.
- Sotto il limite delle piccole imprese: la partita IVA se ne ha una, altrimenti il numero di registrazione. Se addebita l'IVA, viene richiesta la partita IVA.
- Scegliere il regime è una decisione fiscale, non un'impostazione del software. La confermi con il Suo commercialista prima di emettere fatture.
- In questa versione l'app emette direttamente le fatture per gli spazi negli Stati membri dell'Unione europea, nel Regno Unito, in Svizzera e in Canada, a clienti nazionali, qualunque sia la Sua risposta tra le tre. In Spagna, Italia, Polonia e Romania la piattaforma nazionale di fatturazione deve prima essere aperta per la Sua impresa. Altrove conservi qui gli estratti conto ed emetta le fatture fuori dall'app.

**Vedi anche:** [Partita IVA](#partita-iva) · [Numero di registrazione](#numero-di-registrazione)

<!-- anchor: user.money.vat.small-business-limit -->
### Il limite delle piccole imprese

**Destinatari:** Proprietario

Un’impresa sotto il limite delle piccole imprese non applica l’IVA. DesKilo confronta il Suo fatturato dell’anno con i limiti del Suo paese e La avvisa quando si avvicina a uno o lo supera.

**Passaggi**

1. Apra [Fatturazione](https://fdittgen-png.github.io/deskilo/#/invoices) ed espanda **Note legali**. Se vende a una cassa, lo stesso avviso si trova nella pagina **Chiusura della giornata**.
2. Legga il Suo fatturato, la parte della cassa, il limite e il giorno in cui è stato superato.
3. Se l’avviso dice che le vendite della cassa contano ora, tocchi **Ho letto questo**. Non torna più per quel limite e quell’anno.
4. Quando il regime termina, cambi la Sua risposta a **Addebita l’IVA?** in [Identità legale e fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/legal-identity).

**Da sapere**

- Contano le Sue fatture e le vendite della Sua cassa, senza IVA, secondo i giorni della Sua impresa. Le note di credito e le correzioni alla cassa sono sottratte. Una fattura pagata alla cassa conta una volta, come fattura.
- L’avviso appare per le imprese in Germania e in Francia. Un fatturato esattamente pari al limite non lo ha superato.
- In Germania il primo limite fa terminare il regime con l’anno, il secondo dal giorno in cui viene superato.
- In Francia un’impresa che vende beni ha due coppie di limiti: tutto ciò che vende rispetto ai limiti per i beni, e i soli servizi rispetto ai limiti per i servizi. Senza beni valgono solo i limiti per i servizi.
- Le fatture che non dicono se hanno venduto beni o un servizio contano come servizi. I pasti consumati sul posto e l’alloggio contano con i beni in Francia, ma l’app non li riconosce.
- Le fatture e gli scontrini in un’altra valuta sono nominati e non contano. La vendita di attrezzature che Lei utilizzava conta qui, anche se la legge francese la esclude: la sottragga Lei.
- La legge tedesca conta secondo il giorno del pagamento, mentre l’app conta le fatture secondo il giorno di emissione.
- In Francia, nell’anno in cui inizia, i limiti sono ridotti ai giorni che restano dell’anno. L’app non conosce il Suo primo giorno di attività e mostra i limiti interi.
- L’app non cambia mai da sola la Sua impostazione dell’IVA e non decide quale vendita sia la prima con l’IVA. Chieda all’ufficio delle imposte.

**Vedi anche:** [Motivo del mancato addebito dell'IVA](#motivo-del-mancato-addebito-delliva) · [Regime IVA](#regime-iva)

<!-- anchor: user.money.vat.flat-rate -->
### Regime forfetario in Italia

**Destinatari:** Proprietario

Un'attività italiana che non addebita l'IVA indica in quale regime forfetario si trova. La risposta stabilisce la dicitura delle sue fatture e il codice del regime nelle sue fatture elettroniche.

**Passaggi**

1. Apra [Identità legale e fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/legal-identity).
2. Sotto **Addebita l’IVA?**, scelga una delle due risposte senza IVA.
3. Sotto **Qual è il Suo regime forfetario?**, lasci **Quello ordinario, o nessuno** oppure scelga **Quello delle associazioni (art. 86 D.Lgs. 117/2017)**.
4. Tocchi **Salva**.

**Da sapere**

- La domanda appare solo per un'attività in Italia che non addebita l'IVA. Se non sceglie nulla, vale il regime ordinario.
- L'art. 86 riguarda le organizzazioni di volontariato e le associazioni di promozione sociale iscritte che lo hanno scelto. L'app non lo verifica: lo decida con il Suo consulente.
- Con l'art. 86 la fattura stampa il riferimento a questo articolo. Una fattura elettronica scritta dall'11 gennaio 2027 riporta il codice RF21; scritta prima di quel giorno riporta RF19, perché fino ad allora il formato non ne conosce un altro.
- Una fattura conserva il regime con cui è stata emessa, e la sua nota di credito dice lo stesso, qualunque cosa scelga in seguito.

**Vedi anche:** [Motivo del mancato addebito dell'IVA](#motivo-del-mancato-addebito-delliva) · [Regime IVA](#regime-iva)

<!-- anchor: user.money.vat.reverse-charge -->
### Inversione contabile per imprese UE

**Destinatari:** Proprietario

Quando applica l'IVA e fattura a un'impresa di un altro Paese dell'UE, l'imposta può essere dovuta dal cliente.

<p><img src="images/user-money-vat-reverse-charge--f.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Scelga **Soggetto IVA (applica IVA)** come regime.
2. Attivi o disattivi **Inversione contabile per imprese UE**.
3. Tocchi **Salva**.

**Da sapere**

- Attivata: un servizio generico (non connesso ai locali) a un'impresa di un altro Paese UE va in inversione contabile. Una postazione, un ufficio o una sala mai: porta la Sua IVA, qualunque sia la partita IVA del cliente. L'app emette una fattura del genere una volta che la partita IVA del cliente è risultata valida in [VIES](#verifica-della-partita-iva-vies); altrimenti, o con quella funzione disattivata, Lei la emette fuori dall'app con il Suo commercialista.
- Disattivata: la disattivi se non fattura mai a imprese all'estero.
- L'opzione compare solo per il regime di soggetto IVA.

**Vedi anche:** [Trattamento IVA di un membro](#trattamento-iva)

<!-- anchor: user.money.vat.vies -->
### Verifica della partita IVA (VIES)

**Destinatari:** Proprietario · Amministratore fatturazione

Prima di applicare l'inversione contabile a un servizio generico per un'impresa di un altro Paese UE, l'app ha bisogno di una prova che il cliente sia un'impresa: la sua partita IVA risultata valida in VIES, il registro europeo delle partite IVA.

**Passaggi**

1. Apra la pagina del membro e tocchi **Verifica della partita IVA (VIES)**.
2. Tocchi **Verifica ora**.
3. La riga indica allora **Valida** con il numero di consultazione e la data, **Non valida in VIES** o **VIES non ha risposto**.

**Da sapere**

- Il numero di consultazione viene conservato sul membro e fissato su ogni fattura in inversione contabile come prova.
- L'emissione rifiuta un'inversione contabile senza una verifica valida di quella stessa partita IVA degli ultimi 90 giorni, e lo dice: **Una verifica VIES valida della partita IVA del membro**. Se VIES non risponde, riprovi più tardi; la fattura non torna mai da sola alla Sua IVA.
- Una postazione, un ufficio o una sala non va mai in inversione contabile: non serve alcuna verifica.
- La riga compare a chi può emettere fatture, quando la funzione **Verifica della partita IVA (VIES)** è attiva.

**Vedi anche:** [Inversione contabile per imprese UE](#inversione-contabile-per-imprese-ue) · [Luogo della prestazione di un servizio](#luogo-della-prestazione-di-un-servizio)

<!-- anchor: user.money.vat.recap -->
### Elenchi riepilogativi (Intrastat servizi)

**Destinatari:** Proprietario

Ogni mese in cui applica l'inversione contabile a servizi per imprese di altri Paesi UE, o vende loro merce senza IVA, l'amministrazione si aspetta il loro elenco: gli elenchi Intrastat in Italia, la Zusammenfassende Meldung in Germania; in Francia la DES per i servizi e un elenco a parte per la merce.

**Passaggi**

1. Apra [Dichiarazioni IVA](https://fdittgen-png.github.io/deskilo/#/vat-declarations) e scelga il periodo.
2. Tocchi **Elenco riepilogativo (CSV)**.
3. Lo presenti sul portale dell'amministrazione o lo consegni al Suo commercialista.

**Da sapere**

- L'elenco somma, per mese e per partita IVA del cliente, ciò che le Sue fatture emesse hanno messo in inversione contabile e, su una riga a parte, la merce venduta senza IVA in altri Paesi UE; una postazione con la Sua IVA non compare mai.
- Finché un elenco è dovuto, la **Fatturazione** mostra un avviso: **È dovuto un elenco riepilogativo per** il mese.
- Il file ha colonne fisse: periodo, paese, partita IVA, cliente, importo, documenti, merce o servizi.
- Richiede la funzione **Elenchi riepilogativi (Intrastat servizi)**.

**Vedi anche:** [Verifica della partita IVA (VIES)](#verifica-della-partita-iva-vies) · [Inversione contabile per imprese UE](#inversione-contabile-per-imprese-ue)

<!-- anchor: user.money.vat.due -->
### Quando l'IVA diventa esigibile

**Destinatari:** Proprietario

L'IVA di ogni fattura diventa esigibile il giorno che fissa la legge del suo Paese: all'incasso, all'esecuzione della prestazione o alla fattura. Lei mantiene questa regola o sceglie l'opzione che il suo Paese consente.

<p><img src="images/user-money-vat-due--f.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Scelga **Soggetto IVA (applica IVA)** come regime.
2. In **Esigibilità dell’IVA**, mantenga la prima opzione, la regola di legge del suo Paese, o scelga l'opzione che il suo Paese consente: **All'incasso (IVA per cassa)** in Italia, **Alla fattura (criterio ordinario)** in Francia.
3. Tocchi **Salva**.

**Da sapere**

- La regola di legge per le prestazioni di servizi: l'incasso in Francia; il mese in cui la prestazione è eseguita in Germania e Spagna, gli acconti all'incasso; la fattura o il pagamento, se anteriore, in Italia, nel Regno Unito e in Canada; la fattura in Svizzera.
- All'incasso, una fattura pagata a rate cade in tanti periodi quanti sono i pagamenti; con l'IVA per cassa, ciò che non è incassato diventa esigibile un anno dopo l'operazione. Una nota di credito conta alla sua emissione (all'incasso, al rimborso), mai nel periodo della fattura che corregge.
- La scelta è stampata su ogni fattura e guida allo stesso modo la [dichiarazione IVA](#preparare-la-dichiarazione-iva), il rapporto IVA e le esportazioni FEC e DATEV.
- Quale opzione si applichi a Lei è una questione fiscale per il Suo commercialista.
- Una fattura conserva la regola che ha stampato: emessa per cassa, attende il pagamento; con l'opzione per l'emissione è esigibile all'emissione, qualunque cosa lo spazio scelga in seguito.
- In Italia, se versa l'IVA quando viene pagato, lo dice anche la fattura elettronica: il regime RF17 e un'IVA esigibile più tardi. Segue la regola con cui la fattura è stata emessa, come la frase stampata.

**Vedi anche:** [Preparare la dichiarazione IVA](#preparare-la-dichiarazione-iva) · [Beni e servizi in Francia](#beni-e-servizi-in-francia)

<!-- anchor: user.money.vat.due-goods -->
### Beni e servizi in Francia

**Destinatari:** Proprietario

Lei vende beni e servizi in Francia e vuole sapere in quale mese diventa esigibile l'IVA di ciascuno. Seguono due giorni diversi, anche quando una fattura contiene entrambi:

- I beni: alla loro consegna, anche se la fattura non è pagata.
- Le spese di consegna: con i beni che accompagnano, salvo che la spesa sia **Un servizio a sé**: veda [Spese di consegna](#spese-di-consegna).
- I servizi: al loro incasso. Il pagamento di una parte della fattura conta per i servizi secondo la loro quota.
- Un acconto: al suo incasso, anche per i beni.

**Passaggi**

1. Apra [Identità legale e fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/legal-identity). In **Esigibilità dell’IVA**, mantenga **Servizi all'incasso, beni alla consegna**. Se Lei ha optato per i débits, scelga **Alla fattura (criterio ordinario)**: beni e servizi hanno allora un solo giorno, quello della fattura.
2. Fatturi beni e servizi come preferisce, separati o insieme.
3. Apra [Dichiarazione IVA](https://fdittgen-png.github.io/deskilo/#/vat-declarations) e prepari quella del mese: contiene i beni consegnati nel mese e il denaro ricevuto per i servizi.

Per esempio, una fattura di dicembre contiene 600,00 € di beni e 600,00 € di servizi, IVA del 20 % compresa, e la metà è pagata in gennaio. L'IVA dovuta è di 100,00 € in dicembre, per i beni, e di 50,00 € in gennaio, per la metà dei servizi. Gli ultimi 50,00 € seguono con il resto del denaro.

**Da sapere**

- La fattura lo dice in francese. Con soli servizi: «TVA acquittée sur les encaissements.» Con beni e servizi: «TVA sur les prestations de services acquittée sur les encaissements.» Con soli beni, non dice nulla del giorno.
- Una fattura emessa prima di questa regola conserva quella che ha stampato. Una nota di credito segue la fattura che accredita.
- La regola segue i testi ufficiali francesi (CGI, art. 269, 2). Nessun professionista l'ha ancora confermata: la faccia confermare dal Suo commercialista per la Sua impresa.

**Vedi anche:** [Quando l'IVA diventa esigibile](#quando-liva-diventa-esigibile) · [Preparare la dichiarazione IVA](#preparare-la-dichiarazione-iva)

<!-- anchor: user.money.vat.account -->
### Conto IVA

**Destinatari:** Proprietario

Il Suo commercialista vuole che l'IVA incassata sia registrata su un conto preciso.

<p><img src="images/user-money-vat-account--f.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Scelga **Soggetto IVA (applica IVA)** come regime.
2. Digiti il numero del conto in **Conto IVA**.
3. Tocchi **Salva**.

**Da sapere**

- L'esportazione contabile registra l'IVA incassata su questo conto. Lasciato vuoto, usa 445710.

**Vedi anche:** [Esportazioni contabili](#esportazioni-contabili)

<!-- anchor: user.money.vat.number -->
### Partita IVA

**Destinatari:** Proprietario

Il Suo numero di identificazione IVA compare sulle Sue fatture e fatture elettroniche.

<p><img src="images/user-money-vat-number--f.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Identità legale e fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/legal-identity).
2. Digiti il numero in **Partita IVA**.
3. Tocchi **Salva**.

**Da sapere**

- Il campo sta accanto al numero di registrazione, qualunque cosa risponda sull'IVA. Fuori campo IVA, La identifica il numero di registrazione.
- I Suoi membri hanno una propria partita IVA nelle loro impostazioni, per i loro documenti.

**Vedi anche:** [Numero di registrazione](#numero-di-registrazione)

<!-- anchor: user.money.vat.exemption-reason -->
### Motivo del mancato addebito dell'IVA

**Destinatari:** Proprietario

Quando non si applica l'IVA, la legge di solito vuole che il motivo sia stampato sulla fattura.

<p><img src="images/user-money-vat-exemption-reason--f.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Identità legale e fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/legal-identity).
2. Sotto **Addebita l’IVA?**, legga la frase che le Sue fatture stampano. L'app la prende dalla Sua risposta e dal Suo paese.
3. Per un altro motivo, tocchi **Usare un altro testo** e lo digiti in **Motivo del mancato addebito dell'IVA**.
4. Tocchi **Salva**.

**Da sapere**

- L'app propone la frase consueta. Il Suo commercialista conferma che è quella che si applica a Lei.
- La frase è stampata su ogni fattura senza IVA, anche su quelle di una piccola impresa. L'app emette direttamente queste fatture.
- In Italia le diciture del regime forfetario e dell'IVA per cassa citano la nuova legge dal 1° gennaio 2027. Un documento emesso fino al 31 dicembre 2026 conserva la sua dicitura, anche su una copia e su una nota di credito successiva.

**Vedi anche:** [Regime IVA](#regime-iva)

<!-- anchor: user.money.legal.legal-id -->
### Numero di registrazione

**Destinatari:** Proprietario

Se è fuori dal campo di applicazione dell'IVA, il Suo numero di registrazione La identifica sulle fatture elettroniche.

<p><img src="images/user-money-legal-legal-id--f.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Sotto **Addebita l’IVA?**, scelga **La nostra attività è fuori campo IVA (associazione, ente pubblico)**.
2. Digiti il numero in **Numero di registrazione**.
3. Tocchi **Salva**.

**Da sapere**

- Il campo sta accanto alla partita IVA, qualunque cosa risponda sull'IVA.
- Un'associazione usa di solito la propria registrazione (ad esempio RNA, o SIRET se assegnato).

**Vedi anche:** [Registro delle imprese](#registro-delle-imprese)

<!-- anchor: user.money.legal.address -->
### Indirizzo strutturato

**Destinatari:** Proprietario

Una fattura elettronica richiede il Suo indirizzo in parti separate, non come un unico blocco di testo.

<p><img src="images/user-money-legal-address--f.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Identità legale e fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/legal-identity).
2. Compili **Via**, **CAP** e **Città**.
3. Tocchi **Salva**.

**Da sapere**

- La via parte dall'indirizzo già presente nelle impostazioni dello spazio, quindi lo completa invece di riscriverlo.
- Non si possono emettere fatture senza l'indirizzo postale dello spazio.

**Vedi anche:** [Indirizzo dell'intestazione](#indirizzo-dellintestazione)

<!-- anchor: user.money.vat.rates -->
### Impostare le aliquote

**Destinatari:** Proprietario · Amministratore fatturazione

Elenca le aliquote IVA che le Sue fatture possono usare. Ciò che pagano i membri non cambia: i prezzi comprendono l'IVA e l'imposta ne viene estratta.

<p><img src="images/user-money-vat-rates--f.it.b8fa17aa9.jpg" width="320"></p>

**Passaggi**

1. Apra [IVA](https://fdittgen-png.github.io/deskilo/#/vat) (da **Identità legale e fatturazione elettronica**, tocchi **Aliquote IVA**).
2. Con l'elenco vuoto, tocchi **Usa le aliquote consuete** (se il Suo Paese ha un catalogo) per partire dalle aliquote del Suo Paese, oppure **Aggiungi un'aliquota** e compili il nome e **Aliquota %** (da 0 a 99,99).
3. Tocchi la stella su una sola aliquota per renderla quella predefinita.
4. Tocchi **Salva**.

**Da sapere**

- Le aliquote consuete sono un punto di partenza. Quale operazione rientri in quale aliquota è una questione per il Suo commercialista.
- L'aliquota predefinita è usata dagli abbonamenti e da tutto ciò che non ha un'aliquota propria.
- Un'aliquota ancora usata da una fattura o da un servizio viene conservata, disattivata, invece di essere eliminata.
- Senza alcuna aliquota predefinita in vigore, mentre è soggetto IVA, non si può emettere alcuna fattura; la schermata dell'identità legale lo segnala.
- Questa schermata richiede la funzione **Gestione IVA**; la voce delle aliquote IVA nella schermata dell'identità legale compare solo con il regime di soggetto IVA.

**Vedi anche:** [Gruppi IVA](#gruppi-iva) · [Modifica per legge](#modificare-unaliquota-per-legge)

<!-- anchor: user.money.vat.groups -->
### Gruppi IVA

**Destinatari:** Proprietario · Amministratore fatturazione

Un gruppo dice di che tipo di aliquota si tratta, così la fattura la colloca nella categoria giusta.

<p><img src="images/user-money-vat-groups.it.b8fa17aa9.jpg" width="320"></p>

**Passaggi**

1. Apra [IVA](https://fdittgen-png.github.io/deskilo/#/vat).
2. Su ogni aliquota, quando la funzione **Gruppi IVA** è attiva, scelga un **Gruppo**: **Ordinaria**, **Intermedia**, **Ridotta**, **Super-ridotta**, **Aliquota zero**, **Esente**, **Non soggetta**, **Cauzione (fuori IVA)** o **Con accise**.
3. Per un gruppo esente o non soggetto, scelga la **Dicitura di esenzione** che compare: l'articolo della direttiva IVA che lo esenta, oppure **Non soggetto a IVA**. La fattura ne stampa la formula di legge nella lingua dei documenti; una dicitura scritta prima dell'elenco resta visibile finché non se ne sceglie una.
4. Tocchi **Salva**.

**Da sapere**

- **Cosa rientra in ogni gruppo** elenca esempi per il Suo Paese, solo a titolo indicativo.
- Una riga fuori dall'IVA, come una cauzione rimborsabile, non può condividere un documento con righe tassate; la emetta a parte.

**Vedi anche:** [Impostare le aliquote](#impostare-le-aliquote)

<!-- anchor: user.money.vat.ch-return -->
### Il rendiconto svizzero: cifre 205 e 383

**Destinatari:** Proprietario · Amministratore fatturazione

Il Suo spazio è in Svizzera, e vuole le prestazioni per cui ha optato e l'imposta sull'acquisto nelle cifre giuste.

**Passaggi**

1. In [Identità legale e fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/legal-identity), sotto **Locazione e opzione (Svizzera)**, attivi **Affittiamo solo locali nudi** se affitta locali senza servizi. Poi attivi **Abbiamo optato (art. 22 LIVA)** se ha optato, e inserisca **Opzione efficace dal (AAAA-MM-GG)**.
2. Registri una spesa acquistata all'estero con **Acquistato da un fornitore all'estero** attivo.
3. Apra [Dichiarazione IVA](https://fdittgen-png.github.io/deskilo/#/vat-declarations) e prepari il periodo.
4. Scarichi **Rendiconto IVA, XML eCH-0217 (caricamento nell'ePortal)** e lo carichi nell'ePortal.

**Da sapere**

- La cifra 205 è la parte della Sua cifra d'affari (cifra 200) che è una locazione nuda imposta perché ha optato. Le righe immobiliari della fattura ne danno la parte. Il rendiconto la conta comunque nella cifra 200.
- La cifra 383 è l'imposta sull'acquisto. Viene dichiarata come imposta dovuta, e la sua quota detraibile conta con l'imposta precedente. Non fa parte della cifra d'affari.
- Nel file eCH-0217, le prestazioni optate sono scritte come `opted`, e l'imposta sull'acquisto come un elemento `acquisitionTax` per aliquota.
- Un operatore che modifica le caselle in **Dati di riferimento fiscali** nomina le righe aggiuntive di una casella in **Altre categorie di righe che somma (separate da virgole, ad es. acquisition)**. La cifra 383 porta `acquisition`.

**Vedi anche:** [Preparare la dichiarazione IVA](#preparare-la-dichiarazione-iva) · [L'IVA di una spesa](#liva-di-una-spesa)

<!-- anchor: user.money.vat.change-by-law -->
### Modificare un'aliquota per legge

**Destinatari:** Proprietario · Amministratore fatturazione

Un'aliquota cambia a partire da una data. Le operazioni passate conservano il vecchio valore; quello nuovo si applica da quel giorno.

<p><img src="images/user-money-vat-change-by-law.it.b8fa17aa9.jpg" width="320"></p>

**Passaggi**

1. Apra [IVA](https://fdittgen-png.github.io/deskilo/#/vat) e si assicuri che l'aliquota sia salvata.
2. Tocchi il pulsante **Modifica per legge** sull'aliquota.
3. Digiti la **Nuova aliquota %** e la **Data di effetto**, scritta come scrive le date o scelta dal calendario. Un giorno che non segue l'inizio dell'aliquota attuale è segnalato sotto il campo; nulla di quanto digitato va perso.
4. Tocchi **Salva** nel pannello (un foglio sul telefono), poi **Salva** sulla schermata.

**Da sapere**

- La vecchia aliquota si chiude a quella data e se ne apre una nuova, con la stella spostata se era quella predefinita.
- Nulla di già emesso viene riassegnato.
- Dopo un cambio dell'aliquota, ciò che un cliente ha pagato in anticipo conserva l'aliquota con cui è stato pagato in Francia e nel Regno Unito; in Germania l'aliquota nuova vale per tutta la vendita: veda [Un acconto su un preventivo](#un-acconto-su-un-preventivo).

**Vedi anche:** [Impostare le aliquote](#impostare-le-aliquote)

<!-- anchor: user.money.vat.declaration -->
### Preparare la dichiarazione IVA

**Destinatari:** Proprietario

Vuole l'IVA di un periodo calcolata dalle Sue fatture e dagli incassi, pronta da presentare all'amministrazione finanziaria o da consegnare al Suo commercialista. Chi legge le finanze apre la pagina, legge le dichiarazioni ed esporta i loro file; solo il proprietario prepara e presenta una dichiarazione.

Ciò che Lei vende alla cassa è nelle cifre della dichiarazione, ogni vendita e ogni correzione nel suo giorno e con l’aliquota del suo scontrino. Il denaro restituito non cambia nulla nell’imposta: la cambia la correzione che lo precede. Una fattura pagata alla cassa conta una volta, come fattura. Conta anche una giornata che nessuno ha chiuso, e la pagina la nomina con la sua cassa e il suo importo, perché nei Suoi libri manca ancora. Una casella che contiene vendite alla cassa lo dice; se le sue fatture danno oggi un importo diverso da quello della dichiarazione, sotto ci sono entrambi gli importi.

Una dichiarazione che Lei ha presentato prima che contenesse la cassa non cambia. La pagina dice quante vendite e correzioni vi mancano e il loro totale. Se Lei non le ha dichiarate in altro modo, un proprietario tocca **Riprenderle nella prossima dichiarazione**: la dichiarazione successiva le contiene allora come rettifica. Una vendita che arriva al server dopo la presentazione passa da sola nella dichiarazione successiva.

<p><img src="images/user-money-vat-declaration.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Dichiarazione IVA](https://fdittgen-png.github.io/deskilo/#/vat-declarations).
2. Scelga il **Periodo** e tocchi **Prepara**.
3. Apra il risultato con **PDF** o **Esporta XML**, oppure consulti **Report IVA (PDF)** e **Report IVA (CSV)**.
4. Presenti Lei stesso la dichiarazione all'amministrazione finanziaria (o tramite il Suo commercialista), poi tocchi **Segna come presentata** e inserisca il **Riferimento della ricevuta dell’amministrazione finanziaria**.

**Da sapere**

- **In una dichiarazione possono mancare fatture.** La dichiarazione le nomina una per una, e prima della presentazione l'app Le chiede conferma: veda [Fatture che mancano nella dichiarazione IVA](#fatture-che-mancano-nella-dichiarazione-iva).
- Esiste solo con il regime di soggetto IVA. La nota in alto indica quando l'IVA del periodo diventa esigibile.
- Il server calcola gli importi dalle fatture, dagli incassi registrati uno per uno e dall'esigibilità di ogni fattura. Ogni aliquota è suddivisa per categoria: aliquota ordinaria, inversione contabile, esente e aliquota zero restano separate. Le fatture di raggruppamento sono escluse; il loro pagamento conta per le fatture che raggruppano.
- **Le vendite senza IVA** sono separate per tipo nelle dichiarazioni di Germania, Francia, Svizzera e Spagna: beni venduti all'estero, servizi per clienti all'estero, lavori su immobili all'estero, vendite per cui il cliente deve l'IVA e vendite esenti. Le dichiarazioni del Regno Unito e dell'Italia contano i lavori su immobili all'estero nel totale delle vendite. Una dichiarazione già presentata mantiene i suoi righi. Se una dichiarazione è preparata ma non presentata, la prepari di nuovo.
- Negli altri Paesi, **i lavori su immobili all'estero** stanno su una riga a parte, con il loro importo IVA esclusa. Sono tassati dove si trova l'immobile e non sono in nessun rigo della dichiarazione. Indichi l'importo dove il Suo ufficio fiscale lo richiede; in caso di dubbio, chieda al Suo commercialista.
- Una dichiarazione passa da **Bozza** a **Preparata** e poi a **Presentata**. Prepararla di nuovo sostituisce gli importi; una volta presentata, nulla la modifica. Se una fattura o un incasso del periodo è cambiato dopo la preparazione, l'app si rifiuta di segnarla come presentata finché non la prepara di nuovo.
- L'elenco **Periodo** offre solo periodi della durata scelta in **Periodicità della dichiarazione IVA** in [Identità legale e fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/legal-identity) — mensile, trimestrale o annuale; trimestrale finché Lei non sceglie. Un periodo che si sovrappone a una dichiarazione presentata non può essere preparato.
- **PDF** ed **Esporta XML** elencano i riquadri del modulo del Suo paese — la liquidazione periodica italiana (quadro VP), la CA3 francese, l'UStVA tedesca, la dichiarazione britannica, il rendiconto IVA svizzero, la dichiarazione GST/HST canadese, il Modelo 303 spagnolo — con ogni importo arrotondato come quel modulo richiede: euro interi sulla CA3, euro senza centesimi per le basi dell'UStVA, sterline intere per i riquadri britannici da 6 a 9. Le vendite sono suddivise per categoria (esportazioni, servizi intracomunitari, esenti), l'IVA detraibile sui beni strumentali a parte dal resto. Gli altri paesi ricevono un riquadro per aliquota.
- In Germania e in Francia, **File ELSTER (UStVA)** e **File EDI-TVA (CA3)** scrivono la dichiarazione preparata nel formato che il canale di presentazione accetta, dagli stessi riquadri del PDF. Consegni il file ELSTER al Suo software di trasmissione o al consulente fiscale, il file EDI-TVA al Suo partner EDI; l'app non trasmette nulla. Il file ELSTER chiede ogni volta la Steuernummer (non è la partita IVA) e copre un mese o un trimestre; il file EDI-TVA prende il SIREN dal numero di registrazione o da una partita IVA francese.
- Un periodo dichiarato è bloccato. Se in seguito vi cambia qualcosa — una fattura annullata, un incasso registrato in ritardo con una data anteriore — la dichiarazione presentata resta com'era, e la prossima dichiarazione che Lei prepara riporta la differenza come **Rettifica di** quel periodo, su una riga propria. Presentare quella dichiarazione registra la rettifica, così è dichiarata una sola volta. Sul modulo francese le rettifiche vanno alle righe 15 (IVA da riversare) e 21 (altra IVA da detrarre); altrove si sommano ai riquadri dell'aliquota del periodo in corso.
- Con **IVA a credito** attivata, la dichiarazione elenca anche l'**IVA detraibile** delle spese approvate nel periodo, per aliquota e separata dalle vendite, e i totali mostrano l'**IVA a debito netta** o il **Credito IVA**. Sui moduli va alla riga 20 della CA3, alla Kz 66 dell'UStVA, al riquadro 4 britannico, alla cifra 400 svizzera e alla riga 108 canadese.
- L'app non trasmette dichiarazioni: la Francia presenta tramite EDI-TVA o lo spazio professionale di impots.gouv, la Germania tramite ELSTER. La piattaforma di fatturazione elettronica trasporta solo fatture.
- È un ausilio alla presentazione, non una consulenza fiscale. La verifichi sulla Sua contabilità prima di presentarla.

**Vedi anche:** [Quando l'IVA diventa esigibile](#quando-liva-diventa-esigibile) · [Esportazioni contabili](#esportazioni-contabili)

<!-- anchor: user.money.vat.left-out -->
### Fatture che mancano nella dichiarazione IVA

**Destinatari:** Amministratore · Proprietario

Vuole che ogni fattura fornitore approvata conti nella dichiarazione IVA. DesKilo lascia fuori una fattura finché la sua IVA non è certa, gliela indica e Le permette di indicare ciò che manca.

**Passaggi**

1. Apra [Dichiarazione IVA](https://fdittgen-png.github.io/deskilo/#/vat-declarations) e tocchi **Apri la dichiarazione**. Sopra i riquadri si legge, per esempio: «1 fattura non è in questa dichiarazione: IVA 444,00 €». Sotto c'è ogni fattura con il fornitore, il numero e il motivo.
2. Tocchi **Indicare l'IVA detraibile** accanto alla fattura.
3. Controlli per ogni riga l'aliquota IVA, l'IVA e la **Quota detraibile (%)**, e attivi **Servizio acquistato** se la riga lo è. Se la fattura non ha una data, inserisca la **Data sul documento**.
4. Tocchi **Salva**. La fattura esce dall'elenco.
5. Se la dichiarazione era già preparata, tocchi di nuovo **Prepara**, perché i suoi importi comprendano la fattura.

**Da sapere**

- **Perché una fattura resta fuori.** Ha dell'IVA, ma qualcosa manca o non torna: «Non è indicata l'aliquota IVA.», «Non è indicata la quota detraibile.» o «L'IVA non corrisponde alla sua aliquota.» Questo si corregge qui. Se manca il tasso di cambio, o se la detrazione dell'IVA è disattivata per l'attività, indicare l'IVA non serve e non viene offerto alcun pulsante.
- **Una fattura senza data conta**, nel giorno della sua approvazione. È indicata a parte, perché Lei possa inserire la data che sta sulla carta.
- **Dove si trova ancora.** **Indicare l'IVA detraibile** è anche nella pagina della fattura e in **Acquisti**. Nella tabella di uno schermo grande la fattura ha un segno accanto al fornitore e il pulsante è nella sua riga. L'elenco delle fatture mancanti compare anche in [Il periodo quadra?](#il-periodo-quadra) una volta controllato il periodo.
- **Chi può farlo.** Chi ha il permesso **Approvare le spese**. Gli altri leggono che cosa manca e chi può indicarlo. Se la fattura l'ha inviata Lei, un'altra persona con questo permesso ne indica l'IVA; l'app dice chi può.
- **Ciò che è pagato e dovuto non cambia.** Si indica solo l'IVA. L'importo della fattura resta lo stesso.
- **Prima della presentazione l'app chiede conferma.** Finché manca una fattura, o se l'elenco non è stato letto, **Segna come presentata**, il file di presentazione e **Inviare tramite MTD** chiedono prima. **Annulla** non presenta nulla. **Presentare comunque** prosegue senza le fatture mancanti.
- **Una fattura di un periodo già presentato** resta nell'elenco delle dichiarazioni successive finché non se ne indica l'IVA. La prossima dichiarazione che prepara la riporta allora come correzione.
- Un'attività che non applica l'IVA non la detrae: le sue fatture non chiedono nulla.
- **I pagamenti di ordini senza documento** hanno un elenco proprio, nella pagina della dichiarazione e nella verifica di un periodo: denaro confermato su un ordine che non ha né la sua fattura né una fattura di acconto, con l'ordine, il cliente, il giorno e l'importo. L'elenco non cambia i dati della dichiarazione. Un'azienda senza IVA non ne ha. Ogni pagamento dice perché è lì:
  - L'app non emette fatture di acconto nel Suo paese (oggi lo fa in Francia, nel Regno Unito, in Germania, in Austria e in Spagna): chieda a un consulente fiscale come si dichiara la relativa IVA.
  - Le fatture singole sono disattivate: attivi **Fatture singole** e la fattura di acconto si potrà emettere.
  - Manca qualcosa per la fattura: l'elenco lo nomina. Lo completi nella pagina dell'ordine, poi scelga **Emetti la fattura di acconto**.
  - Non è stata emessa alcuna fattura di acconto, per esempio perché il denaro è arrivato prima che l'app le emettesse: scelga **Emetti la fattura di acconto**. Il pagamento esce dall'elenco, e la verifica e la dichiarazione vengono lette di nuovo.
  - Una parte è andata a un'altra fattura: per il resto non si può emettere una fattura di acconto. Fatturi l'ordine e il pagamento esce dall'elenco.
- **Il denaro di un periodo precedente** resta in quell'elenco finché non ha un documento, e l'elenco lo dice: potrebbe già figurare in una dichiarazione precedente. Guardi lì prima di emettere la fattura di acconto. Il pulsante richiede il diritto di emettere fatture; chi può solo leggere le finanze vede i pagamenti e **Aprire l'ordine**. Prima della presentazione l'app chiede conferma anche per questi pagamenti.

**Vedi anche:** [Preparare la dichiarazione IVA](#preparare-la-dichiarazione-iva) · [Compilare una fattura fornitore](#compilare-una-fattura-fornitore)

<!-- anchor: user.money.einvoice.overview -->
### La piattaforma di fatturazione elettronica

**Destinatari:** Proprietario · Amministratore fatturazione

Indica a DesKilo dove inviare le Sue fatture come file leggibili dalle macchine.

<p><img src="images/user-money-einvoice-overview--f.it.bf4131303.jpg" width="280"></p>

**Passaggi**

1. Apra [Piattaforma di fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/einvoice-config) (raggiungibile anche da **Identità legale e fatturazione elettronica**).
2. Compili **URL di caricamento** e **Token o credenziale**, e i due campi facoltativi se la Sua piattaforma li richiede.
3. Tocchi **Salva**. **Rimuovi la piattaforma** cancella le impostazioni.

**Da sapere**

- Funziona qualsiasi piattaforma che accetti un caricamento con un token: una piattaforma accreditata, un punto di accesso Peppol, una piattaforma nazionale.
- Il token è conservato sul server e non viene mai più mostrato.
- Il file valido è una fattura EN 16931. Se il Suo Paese richieda una piattaforma, e quale, lo confermi con il Suo commercialista.
- Inviare il file è il secondo di tre passi: veda [Che cosa emette l'app e che cosa resta al Suo commercialista](#che-cosa-emette-lapp-e-che-cosa-resta-al-suo-commercialista).
- In Italia, Spagna, Polonia e Romania nessuna fattura reale viene emessa prima che l'operatore dell'installazione abbia registrato l'autorizzazione di produzione della piattaforma nazionale (in Italia lo SdI): il suo riferimento e il suo giorno, in **Canali nazionali di fatturazione elettronica**, che l'operatore trova nei tre puntini di [I miei posti](https://fdittgen-png.github.io/deskilo/#/me/spaces). Verifichi prima la connessione: **Inviare un documento di prova** nel passo fatturazione elettronica della guida di configurazione: la proforma del mese in corso di un membro, con un numero di prova, va all'ambiente di prova della piattaforma con le sue credenziali di prova. Nulla viene emesso, numerato o registrato. Quando la piattaforma lo accetta, il passo dice che la prova è accettata; non apre l'emissione reale. Nuove credenziali o un'altra identità del venditore richiedono una nuova prova e una nuova registrazione. Uno spazio che già emetteva su una prova continua a emettere finché l'operatore non registra la sua autorizzazione.

**Vedi anche:** [Inviare una fattura elettronica](#inviare-una-fattura-elettronica) · [Ricevere le fatture elettroniche dei Suoi fornitori](#ricevere-le-fatture-elettroniche-dei-suoi-fornitori) · [Identità legale](#la-sua-identità-legale)

<!-- anchor: user.money.einvoice.endpoint -->
### URL di caricamento

**Destinatari:** Proprietario · Amministratore fatturazione

L'indirizzo al quale la Sua piattaforma riceve le fatture.

<p><img src="images/user-money-einvoice-endpoint--f.it.bf4131303.jpg" width="280"></p>

**Passaggi**

1. Apra [Piattaforma di fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. Incolli l'indirizzo in **URL di caricamento**, esattamente come lo documenta la Sua piattaforma.
3. Tocchi **Salva**.

**Da sapere**

- Proviene dalla documentazione della Sua piattaforma o dal Suo fornitore.

**Vedi anche:** [Token o credenziale](#token-o-credenziale)

<!-- anchor: user.money.einvoice.token -->
### Token o credenziale

**Destinatari:** Proprietario · Amministratore fatturazione

Il segreto che dimostra alla piattaforma che il caricamento è Suo.

<p><img src="images/user-money-einvoice-token--f.it.bf4131303.jpg" width="280"></p>

**Passaggi**

1. Apra [Piattaforma di fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. Incolli la chiave in **Token o credenziale**.
3. Tocchi **Salva**.

**Da sapere**

- Una volta salvato, la schermata riporta «Un token è salvato». Ne digiti uno nuovo solo per sostituirlo.
- Viene conservato sul server e non ne esce più.

**Vedi anche:** [Header di autenticazione](#header-di-autenticazione)

<!-- anchor: user.money.einvoice.auth-header -->
### Header di autenticazione

**Destinatari:** Proprietario · Amministratore fatturazione

Il nome dell'header che trasporta il token.

<p><img src="images/user-money-einvoice-auth-header--f.it.bf4131303.jpg" width="280"></p>

**Passaggi**

1. Apra [Piattaforma di fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. Se la Sua piattaforma si aspetta un header diverso da quello standard, ne digiti il nome in **Header di autenticazione (Authorization per impostazione predefinita)**.
3. Tocchi **Salva**.

**Da sapere**

- Lasciato vuoto, viene usato `Authorization`.

**Vedi anche:** [Nome del campo file](#nome-del-campo-file)

<!-- anchor: user.money.einvoice.file-field -->
### Nome del campo file

**Destinatari:** Proprietario · Amministratore fatturazione

Il nome del campo del modulo che trasporta il file della fattura.

<p><img src="images/user-money-einvoice-file-field--f.it.bf4131303.jpg" width="280"></p>

**Passaggi**

1. Apra [Piattaforma di fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. Se la Sua piattaforma si aspetta un altro nome di campo, lo digiti in **Nome del campo file (file per impostazione predefinita)**.
3. Tocchi **Salva**.

**Da sapere**

- Lasciato vuoto, viene usato `file`.

**Vedi anche:** [URL di caricamento](#url-di-caricamento)

<!-- anchor: user.money.einvoice.customer-delivery -->
### Servizio di recapito al cliente

**Destinatari:** Proprietario · Amministratore fatturazione

Il Suo cliente può ricevere le fatture altrove che su una piattaforma governativa: il proprio punto di accesso Peppol, un portale o un servizio di caricamento concordato.

<p><img src="images/user-money-einvoice-customer-delivery--f.it.bf4131303.jpg" width="280"></p>

**Passaggi**

1. Apra [Piattaforma di fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. In **Servizio di recapito al cliente**, compili gli stessi quattro campi di cui sopra.
3. Tocchi **Salva**.

**Da sapere**

- È distinto dalla piattaforma governativa. Si possono configurare entrambi e ogni fattura offre entrambi gli invii.

**Vedi anche:** [Inviare una fattura elettronica](#inviare-una-fattura-elettronica)

<!-- anchor: user.money.einvoice.uat -->
### Endpoint e token UAT

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole fare una prova prima di inviare fatture reali.

<p><img src="images/user-money-einvoice-uat--f.it.bf4131303.jpg" width="280"></p>

**Passaggi**

1. Apra [Piattaforma di fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. Sotto **Ambienti di prova (UAT / Dev)**, compili **URL di caricamento UAT** e **Token o credenziale UAT**.
3. Tocchi **Salva**.

**Da sapere**

- La scelta dell'ambiente compare al momento dell'invio solo finché la modalità sviluppatore è attiva.
- Un invio di prova viene registrato come invio di prova.

**Vedi anche:** [Endpoint e token Dev](#endpoint-e-token-dev)

<!-- anchor: user.money.einvoice.dev -->
### Endpoint e token Dev

**Destinatari:** Proprietario · Amministratore fatturazione

Un secondo endpoint di prova, per lo sviluppo.

<p><img src="images/user-money-einvoice-dev--f.it.bf4131303.jpg" width="280"></p>

**Passaggi**

1. Apra [Piattaforma di fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. Sotto **Ambienti di prova (UAT / Dev)**, compili **URL di caricamento Dev** e **Token o credenziale Dev**.
3. Tocchi **Salva**.

**Da sapere**

- Stesse regole dell'UAT. L'invio reale va sempre all'endpoint di produzione.

**Vedi anche:** [Endpoint e token UAT](#endpoint-e-token-uat)

<!-- anchor: user.money.einvoice.send -->
### Inviare una fattura elettronica

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole consegnare una fattura emessa nella sua forma leggibile dalle macchine.

**Passaggi**

1. Apra una fattura in [Fatturazione](https://fdittgen-png.github.io/deskilo/#/invoices) e tocchi **Fattura elettronica (XML)**.
2. Legga la verifica in alto nella scheda: indica se il file è pronto o che cosa manca.
3. Tocchi **Invia alla piattaforma governativa**, **Invia al servizio del cliente**, oppure scarichi o condivida il file (**Scarica Factur-X (PDF)** include l'XML dentro il PDF).

**Da sapere**

- Se manca qualcosa, la scheda lo elenca. **Completare l'identità legale** Le apre la schermata che lo risolve.
- Una fattura firmata prima che completasse la Sua identità conserva ciò con cui è stata emessa. La segni come errata e ne emetta una sostitutiva se è importante.
- Quale canale debba usare un cliente dipende dal Suo Paese e dal cliente. Lo confermi con il Suo commercialista.
- Se la risposta della piattaforma si perde quando il documento potrebbe essere partito, la fattura mostra **esito sconosciuto** e **Invia** non viene più proposto. Verifichi la registrazione della piattaforma, poi tocchi **Registrare cosa è successo** e indichi ciò che ha trovato, perché ne è sicuro e cosa ha verificato. Chi può emettere fatture può farlo una volta; con questo non viene inviato nulla.
- Una fattura già partita non viene riscritta: se la invia di nuovo, vale il file che è partito, anche se nel frattempo le regole sono cambiate. Se la piattaforma l'ha rifiutata, corregga l'errore e la invii di nuovo: parte un nuovo file e quello rifiutato viene conservato.

**Vedi anche:** [La piattaforma di fatturazione elettronica](#la-piattaforma-di-fatturazione-elettronica) · [La schermata Fatturazione](#la-schermata-fatturazione)

<!-- anchor: user.money.einvoice.receive -->
### Ricevere le fatture elettroniche dei Suoi fornitori

**Destinatari:** Proprietario · Amministratore con il permesso

Collega la Sua piattaforma francese una sola volta. Da quel momento le fatture elettroniche dei Suoi fornitori arrivano da sole in DesKilo.

<p><img src="images/user-money-einvoice-receive--f.it.bf4131303.jpg" width="280"></p>

**Passaggi**

1. Apra [Piattaforma di fatturazione elettronica](https://fdittgen-png.github.io/deskilo/#/einvoice-config) e scelga **Piattaforma accreditata francese (PA)** in **Canale**.
2. In **Piattaforma francese**, scelga SUPER PDP e inserisca l'**ID client** e il **Segreto client** del Suo conto. **Apri un conto presso SUPER PDP** La porta alla sua pagina. Con **Un’altra piattaforma con l’interfaccia standard**, inserisca anche i suoi indirizzi.
3. Tocchi **Salva**, poi **Controlla la connessione**. Legge a quale azienda appartiene il conto e se è un conto reale o di prova.
4. Guardi **Ricevi le fatture dei fornitori**. Il primo controllo riuscito del Suo conto reale lo attiva. Con un conto di prova, lo attivi Lei.

**Da sapere**

- Finché è attivo, DesKilo chiede ogni ora alla piattaforma se ci sono nuove fatture. Sotto l'interruttore legge quando ha chiesto l'ultima volta e, se qualcosa è andato storto, che cosa.
- Se disattiva l'interruttore, resta disattivato: un controllo successivo non lo riattiva. Dal lato di prova di un'azienda è disattivato finché non lo attiva lì.
- Se il controllo dice che il numero dell'azienda non è il Suo, usi il conto della Sua azienda o corregga il numero nella Sua identità legale.
- La ricezione funziona non appena il server della Sua azienda ha questa funzione; fino ad allora il controllo dice che la connessione non si può ancora controllare. **Recapito delle fatture al cliente** deve essere attivo, e solo chi ha il permesso **Gestire le integrazioni** può collegare la piattaforma.

**Vedi anche:** [Fatture elettroniche ricevute](#fatture-elettroniche-ricevute) · [La piattaforma di fatturazione elettronica](#la-piattaforma-di-fatturazione-elettronica)

<!-- anchor: user.money.einvoice.received -->
### Fatture elettroniche ricevute

**Destinatari:** Proprietario · Amministratore fatturazione

Trova le fatture elettroniche dei Suoi fornitori in un solo posto e decide su ognuna.

<p><img src="images/user-money-einvoice-received--f.it.bf4131303.jpg" width="280"></p>

**Passaggi**

1. Apra **Fatture elettroniche ricevute** da [Contabilità e IVA](https://fdittgen-png.github.io/deskilo/#/money/accounting), o tocchi la riga sulle fatture elettroniche dei fornitori in **Cosa la aspetta**. Se si occupa anche delle connessioni, la pagina si chiama **Piattaforma di fatturazione elettronica** e le fatture stanno sotto le impostazioni.
2. Guardi sotto **Fatture dei fornitori**. Ciò che la Sua piattaforma ha consegnato viene letto all'apertura della pagina e sta lì come **Da decidere**. Con questo nulla viene approvato o pagato.
3. Per aggiungere una fattura che ha ricevuto Lei, tocchi **Aggiungi una fattura fornitore (XML o PDF)** o trascini il file sulla pagina. DesKilo legge subito un file XML; in un PDF cerca i dati di fattura che contiene. Poi dice se la fattura è nella Sua casella, se c'era già o se è stata messa da parte.
4. Tocchi **Abbina a una spesa** se la spesa è già stata presentata, oppure **Respingi** e indichi un motivo.
5. Guardi anche sotto **Arrivate, non nella sua casella**: ciò che sta lì non è ancora tra le Sue fatture, e dice perché. Tocchi **Salva il file** per guardarlo, e **Archivia comunque** se la fattura è davvero per Lei.

**Da sapere**

- Una fattura indirizzata a un'altra azienda viene messa da parte, come una già presente: la stessa ancora una volta, o una il cui numero ha registrato Lei con una fattura di questo fornitore. Aspetta lì finché una persona non decide.
- **Stesso numero, ma non la stessa.** Due fatture possono avere lo stesso numero, lo stesso giorno e lo stesso totale e differire comunque, per esempio nella scadenza, nelle righe o nelle coordinate bancarie. La seconda dice allora **Stesso numero della fattura del …, ma …** e indica che cosa cambia. Nulla è stato messo da parte: tutte e due stanno qui, e una persona decide quale vale.
- Un file che non si può leggere resta lì con il suo motivo: un PDF senza dati di fattura, un file danneggiato, totali che non tornano. Salvi il file e inserisca la fattura a mano.
- Un PDF può occupare al massimo 10 MB. Se aggiunge di nuovo lo stesso PDF, non viene salvato due volte.
- Un fornitore che è un’azienda collegata viene a sapere del Suo rifiuto solo se Lei lo ha attivato: veda [Rifiutare una fattura e avvisare il fornitore](#rifiutare-una-fattura-e-avvisare-il-fornitore). Ogni altro fornitore non lo viene a sapere da DesKilo. Rifiuti la fattura anche sulla Sua piattaforma.
- Chi vede le finanze può leggere questa pagina senza occuparsi delle connessioni. Per archiviare, abbinare e respingere serve anche il permesso **Approvare le spese**: ciò che è arrivato aspetta finché qualcuno con entrambi non apre la pagina.

**Vedi anche:** [Ricevere le fatture elettroniche dei Suoi fornitori](#ricevere-le-fatture-elettroniche-dei-suoi-fornitori) · [La piattaforma di fatturazione elettronica](#la-piattaforma-di-fatturazione-elettronica)

<!-- anchor: user.money.reports.invoice-template -->
### Il modello PDF della fattura

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole che le Sue fatture Le somiglino: logo, impaginazione, testi.

<p><img src="images/user-money-reports-invoice-template.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Report](https://fdittgen-png.github.io/deskilo/#/reports?section=templates) e la scheda **Modelli**.
2. Tocchi **Editor dei report**.

**Da sapere**

- Il modello cambia solo il PDF. L'XML della fattura elettronica non viene mai toccato.
- Una fattura emessa conserva l'originale con cui è stata emessa: un modello cambiato in seguito cambia solo le fatture emesse dopo. Immagini che rendono una fattura più grande di quanto possa essere un originale impediscono di conservarne l'originale; usi immagini più piccole.
- Chiunque abbia il permesso di progettare i documenti può farlo.
- Un modello che non si riesce a generare non blocca mai un documento: subentra l'impaginazione integrata. Questa stampa sotto i totali le diciture richieste dalla legge, come quando l'IVA diventa esigibile, le condizioni di pagamento e le penali di ritardo; lo stesso vale per le fatture raggruppate stampate dietro una fattura.

**Vedi anche:** [L'editor dei report](#leditor-dei-report)

<!-- anchor: user.money.reports.editor -->
### L'editor dei report

**Destinatari:** Proprietario · Amministratore fatturazione

Progetta un documento su una pagina, invece di scrivere codice.

<p><img src="images/user-money-reports-editor.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Editor dei report](https://fdittgen-png.github.io/deskilo/#/report-editor).
2. Scelga il documento con i chip (Fattura, Proforma, Estratto, solleciti e gli altri report).
3. In **Progetto**, tocchi una riga per modificarla, aggiunga righe o trascini per riordinare. Tocchi **Anteprima** per vederlo con i Suoi dati.
4. Tocchi **Salva**.

**Da sapere**

- La modalità **Markup** modifica le stesse fasce come testo.
- **Inserisci immagine** colloca un logo, un timbro o una firma dalla libreria di immagini.
- **Anteprima rapida** genera subito il documento con la Sua fattura più recente, o con dati di esempio se non ce n'è. **Ripristina il modello predefinito** ripristina l'impaginazione integrata.
- **Esporta questo modello** e **Importa un modello** portano un modello dentro e fuori come file. **Layout posizionato (XML)** serve per i documenti che devono corrispondere a una busta con finestra o a un modulo nazionale.
- Uscendo con modifiche non salvate, viene chiesta conferma.

**Vedi anche:** [Modelli e preimpostazioni](#modelli-già-pronti) · [Lingue](#un-modello-per-lingua)

<!-- anchor: user.money.reports.presets -->
### Modelli già pronti

**Destinatari:** Proprietario · Amministratore fatturazione

Parte da un modello finito e cambia ciò che desidera.

<p><img src="images/user-money-reports-presets.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Editor dei report](https://fdittgen-png.github.io/deskilo/#/report-editor) e scelga un documento.
2. Tocchi **Modelli** e scelga **Professionale**, **Classico**, **Semplice**, **Dettagliato** o **Lettera formale**.
3. Confermi la sostituzione se l'app lo chiede, poi modifichi e **Salva**.

**Da sapere**

- La sostituzione di un'impaginazione si può annullare con **Annulla**.
- I report strutturali (piano dei conti, badge, schede QR) hanno un'unica impaginazione fornita.
- I modelli di fattura contengono già le Sue menzioni legali. Stampano comunque solo ciò che ha inserito in [Menzioni di fatturazione](#la-sua-identità-legale).

**Vedi anche:** [L'editor dei report](#leditor-dei-report)

<!-- anchor: user.money.reports.languages -->
### Un modello per lingua

**Destinatari:** Proprietario · Amministratore fatturazione

I Suoi membri leggono i loro documenti nella propria lingua.

<p><img src="images/user-money-reports-languages--f.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Editor dei report](https://fdittgen-png.github.io/deskilo/#/report-editor).
2. Sotto il documento, scelga **Predefinito (tutte le lingue)** oppure una tra **EN**, **FR**, **DE**, **ES**, **IT**.
3. Modifichi le fasce per quella lingua e **Salva**. **Usa il predefinito per questa lingua** rimuove un modello proprio.

**Da sapere**

- Un punto su una lingua significa che ha un modello proprio; altrimenti eredita quello predefinito.
- Il documento di un membro viene stampato nella sua lingua quando esiste un modello per essa, altrimenti nella lingua predefinita dello spazio.

**Vedi anche:** [Lingua dello spazio](#lingua-dello-spazio)

<!-- anchor: user.invoicing.hub -->
### La schermata Fatturazione

**Destinatari:** Proprietario · Amministratore fatturazione

Apre la fatturazione e vede cosa le è dovuto, cosa resta da fare e le fatture di ogni cliente.

<p><img src="images/user-invoicing-hub--tasks.en.b37e2c0fb.jpg" width="280"></p>

*Da fare*

<details>
<summary>Schermata completa (in inglese)</summary>

<p><img src="images/user-invoicing-hub.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Passaggi**

1. Apra [Fatturazione](https://fdittgen-png.github.io/deskilo/#/invoices).
2. Legga **Da incassare**: cosa è **Scaduto**, cosa è **Non ancora scaduto**, e le cifre **Fatturato a** e **Incassato a** di questo mese.
3. Proceda in **Da fare**: ogni voce dice cosa fare e per quanti, e si apre con **Vedi**. Quando non resta niente, indica **È tutto in ordine.**
4. Sotto, scelga **Aperte**, **Scadute**, **Da confermare**, **Pagate** o **Note di credito**, e legga l'elenco per **Clienti** o per **Fatture**. **Cerca** trova un cliente o un numero.
5. Tocchi **Nuova** per una sola fattura, e **Altro** per **Fatture pagate e chiuse**, **Le mie fatture**, **Registro delle fatture**, **Modello PDF della fattura** e **Come funziona la fatturazione**.

**Da sapere**

- Un cliente con affitti fino a oggi che non sono su nessuna fattura ha una propria voce sotto **Da fare**: il nome, il numero di affitti, l’importo e **Fattura**. Il pulsante apre una nuova fattura con questi affitti; la pagina del cliente mostra la stessa riga. Le date successive di un affitto ripetuto aspettano che arrivi il loro giorno.
- Una fattura che non è stata emessa da sola ha una voce sotto **Da fare**; le spese previste e le esecuzioni non riuscite ne hanno una seconda. **Mostra i motivi** apre l’elenco: il cliente, il mese, il motivo e un pulsante. **Apri cliente** porta all’indirizzo mancante; tornato nell’elenco, tocchi **Emetti**. La riga scompare appena la fattura esiste. Veda [Calendario di fatturazione](#calendario-di-fatturazione).
- Una nota di credito che l'attività deve non conta mai in ciò che le è dovuto: attende in **Pagare i rimborsi**.
- Ogni stato è una parola oltre che un colore: **Scade oggi**, **Pagamento ricevuto · da abbinare**, **In attesa della conferma del cliente**, **Sospesa**. Una fattura è in ritardo dal giorno dopo la scadenza: solo allora conta i giorni di ritardo e solo allora viene proposto un sollecito.
- Le sue fatture sono nelle sue finanze, in **Le mie fatture**.
- Una fattura non si modifica né si cancella: una sbagliata si corregge con una fattura sostitutiva.
- Finché l'elenco è ancora in lettura, indica **Non è ancora stato letto tutto.** al posto di un numero; conta quando c'è tutto.
- Nel menu, il numero accanto a **Fatture** conta ciò che la attende nelle fatture dell'attività. Il numero accanto a **Le mie finanze** riguarda solo il suo denaro.

**Vedi anche:** [Fatturare il mese](#fatturare-il-mese) · [Seguire una fattura](#seguire-una-fattura)

<!-- anchor: user.invoicing.month -->
### Fatturare il mese

**Destinatari:** Proprietario · Amministratore fatturazione

Il mese appena concluso ha clienti ancora da fatturare, e lei li fattura in una volta.

<p><img src="images/user-invoicing-month--review.en.b37e2c0fb.jpg" width="280"></p>

*Da completare*

<details>
<summary>Schermata completa (in inglese)</summary>

<p><img src="images/user-invoicing-month.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Passaggi**

1. In [Fatturazione](https://fdittgen-png.github.io/deskilo/#/invoices), trovi **Fatturare** e il mese in **Da fare**, e tocchi **Vedi**.
2. Legga l'elenco: ogni cliente con qualcosa da fatturare è spuntato, con il suo importo. **Tutti** spunta o toglie la spunta a tutti insieme.
3. Un cliente segnato **Da completare** dice cosa manca. Tocchi **Completa**, completi e torni indietro: il cliente viene riletto.
4. Tocchi **Emetti** con il numero e l'importo.
5. Legga cosa è successo (**Emessa**, **Attende una convalida** o **Non fatto**) e tocchi **Fatto**.

**Da sapere**

- Un mese i cui accrediti superano gli addebiti emette una nota di credito: l'attività la deve, e attende in **Pagare i rimborsi**.
- Un dato che manca alla sua attività è detto una sola volta, in alto, con un solo **Completa**; non si emette niente finché manca.
- Ciò che non è stato fatto resta in **Da fare**, e **Riprova per queste** riprova senza emettere niente due volte.
- Anche chi se n'è andato compare nell'elenco, con «Era membro fino a» e il mese, finché il suo ultimo mese non è fatturato. Che cosa si fattura per quel mese: [Terminare un'iscrizione](#terminare-uniscrizione).
- **Vedi la proforma** mostra la fattura di un cliente prima che esista.

**Vedi anche:** [La schermata Fatturazione](#la-schermata-fatturazione) · [Pagare una nota di credito](#pagare-una-nota-di-credito)

<!-- anchor: user.invoicing.new-invoice -->
### Emettere una fattura

**Destinatari:** Proprietario · Amministratore fatturazione

Fattura un mese a un membro.

<p><img src="images/user-invoicing-new-invoice.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In [Fatturazione](https://fdittgen-png.github.io/deskilo/#/invoices), tocchi **Nuova**. Per fatturare un mese intero, veda [Fatturare il mese](#fatturare-il-mese).
2. Scelga il **Membro** e il mese. Le posizioni derivano da ciò che è stato rilevato.
3. Attivi **Includi l'allegato dettagliato (presenze, servizi, pagamenti)** se lo desidera.
4. Tocchi **Emetti fattura**.

**Da sapere**

- Le fatture derivano dai dati rilevati e non si possono comporre a mano. L'ultima riga è il **Saldo**.
- Un mese si può fatturare una sola volta per membro e un mese ancora in corso Le segnala che le posizioni potrebbero cambiare.
- Può scegliere chi se n'è andato per i mesi in cui era membro. I mesi successivi non si fatturano qui: gli scriva una [fattura per beni o servizi](#una-fattura-cliente-senza-mese).
- Se manca un dato obbligatorio, **Completi questi dati prima dell'emissione** lo elenca (indirizzo, partita IVA, fondamento dell'esenzione, aliquota IVA; anche il Paese dello spazio, che deve essere uno Stato membro dell'Unione europea, il Regno Unito, la Svizzera o il Canada).
- In questa versione l'emissione nell'app è disponibile per gli spazi negli Stati membri dell'Unione europea, nel Regno Unito, in Svizzera e in Canada, anche per clienti all'estero: una postazione, un ufficio o una sala porta la Sua IVA ovunque viva il cliente. Le fatture a un acquirente esente, quelle di merce per l'estero che non soddisfa [tutte le condizioni](#merce-per-un-altro-paese-senza-iva), e un'inversione contabile senza verifica VIES valida, si emettono fuori dall'app con il Suo commercialista, e un servizio generico a un cliente estero richiede prima la sua qualità (professionista o consumatore).
- Una fattura emessa è firmata e immutabile.

**Vedi anche:** [L'assistente di chiusura mensile](#lassistente-di-chiusura-mensile)

<!-- anchor: user.invoicing.projects -->
### Seguire un progetto cliente

**Destinatari:** Proprietario · Amministratore fatturazione

Lei crea un progetto per un cliente, registra il lavoro svolto e vede quanto rende e quanto costa.

<p><img src="images/user-invoicing-project-desk.it.b6547715b.jpg" width="560"></p>

**Passaggi**

1. In **Vendite e incassi**, aprire [Progetti](https://fdittgen-png.github.io/deskilo/#/money/projects) e toccare **Nuovo progetto**.
2. Inserire il **Nome** e scegliere il **Cliente**. Un cliente che non è ancora nell'elenco si crea con **Nuovo cliente**, alla fine dell'elenco. Il resto è facoltativo.
3. Toccare **Salva**.

**Da sapere**

- **La pagina di un progetto ha tre schede.** **Panoramica**: a che punto è il progetto. **Lavoro**: tutto ciò che è stato registrato, con i pulsanti per aggiungere. **Team**: il cliente, chi guida il progetto, i membri e i fornitori. Su uno schermo ampio la pagina si apre accanto all'elenco. Finché **Traguardi del progetto** è attivo, ce n'è una quarta: [Traguardi](#traguardi-e-prezzi-fissi).

<p><img src="images/user-invoicing-project-overview.it.b6547715b.jpg" width="280"></p>

- **Che cosa dicono le cifre.** **Tempo**: lavorato fino a oggi, sulle **Ore previste**. **Budget**: pronto da fatturare, in una bozza o fatturato, sul **Budget IVA esclusa**. **Da fatturare**: ciò che può fatturare ora. **Non pagato**: fatturato e non pagato, con IVA; tutte le altre sono senza. **Ordini clienti**: a quanto ammontano gli ordini confermati di questo progetto e quanto ne è fatturato; la cifra compare appena esiste un ordine di questo tipo. **Margine**: le vendite e gli ordini clienti fatturati, meno i costi.
- Costo e margine sono visibili solo a chi ha il permesso **Registrare le fatture dei fornitori**. Se un costo è stato inserito con l'IVA, al posto del margine c'è **Non noto**.
- Una voce la cui fattura è stata annullata o interamente stornata non conta come vendita e non viene più proposta. La pagina dice quante sono.
- **Che cosa conta, e quante volte.** Una fattura fornitore che segue un ordine di acquisto del progetto è un costo appena Lei la invia; se un lavoro registrato indica la stessa fattura, conta solo il costo di quel lavoro. I documenti in un'altra valuta non sono compresi nelle cifre, salvo una fattura fornitore il cui tasso di cambio è registrato, e la pagina dice quanti mancano.
- **Documenti**, sotto le cifre, elenca gli ordini clienti, le fatture e le note di credito al cliente, gli ordini di acquisto e le fatture fornitore: prima i cinque più recenti, e **Tutti i documenti** mostra gli altri. Ognuno apre la propria pagina. Senza il permesso **Registrare le fatture dei fornitori** Lei non vede né ordini di acquisto né fatture fornitore.
- **Ordinare per il progetto.** **Nuovo ordine di acquisto**, in alto nella panoramica, apre un ordine con il **Progetto** già compilato; viene proposto a chi può ordinare, finché il progetto è aperto. In ogni bozza può scegliere Lei il **Progetto**; quelli chiusi non vengono proposti. La fattura del fornitore arriva al progetto tramite il suo ordine: lo indichi nella fattura, sotto **Ordine di acquisto**.
- La **Cronologia** mostra che cosa viene dopo e che cosa è stato fatto per ultimo. **Tutto il lavoro** apre la scheda **Lavoro**.
- Nella scheda **Lavoro**, toccare **+ Tempo**, **+ Vendita**, **+ Acquisto**, **+ Persona** o **+ Evento**. Il progetto è già scelto. Nel mezzo della Sua giornata, toccare un lavoro nel [Calendario](https://fdittgen-png.github.io/deskilo/#/calendar): il suo progetto si apre in questa scheda, dove si trova quel lavoro.
- **Chi fa che cosa.** Quando l'azienda ha più membri attivi, un evento e un tempo dicono chi se ne occupa. Un evento aperto di cui non si occupa nessuno riporta **ancora nessuno**. Nel modulo il campo si chiama **Chi se ne occupa**; con **Assegna** si affida un evento a un'altra persona.
- **Fatto** conserva, su un evento, il giorno in cui è stato svolto; **Riapri** lo annulla.
- **Dove si svolge un evento.** Un evento ha il campo **Luogo (facoltativo)**, per esempio «Cantiere, via del Mulino 12». Il luogo compare poi sulla riga dell'evento, nel calendario e presso il membro che se ne occupa. Quando l'evento diventa un tempo, la nota di quel tempo nomina il luogo.
- **Prenota uno spazio.** Nella scheda **Lavoro**, **Prenota uno spazio** apre la [pagina di prenotazione](#prenotare-un-posto) per il progetto. Scelga lo spazio e l'orario come sempre. Quando la prenotazione è confermata, il progetto mostra un evento con il suo giorno e i suoi orari. **Prenota senza il progetto** fa solo una prenotazione. Il pulsante c'è finché le prenotazioni sono attive e Lei può farne.
- **Una prenotazione, un evento.** Un evento con uno spazio prenotato prende il giorno e gli orari dalla prenotazione: li modifichi lì, con **Apri la prenotazione**. Se la prenotazione viene annullata, l'evento resta e lo dice. Se toglie l'evento, la prenotazione resta. Chi non può vedere la prenotazione legge solo **Uno spazio è prenotato**.
- **Una prenotazione senza progetto.** Una prenotazione che attendeva una decisione, o che non è potuta entrare nel progetto, figura in **Prenotazioni senza progetto**. **Collega questa prenotazione al progetto** crea il suo evento, una volta sola anche se lo chiede più volte.
- **Già occupato?** Se inserisce un evento a un'ora in cui quella persona ha altro lavoro, il modulo indica **Anche previsto** con quel lavoro. È un avviso; può salvare comunque.
- Nella scheda **Team**, **Aggiungi al team** inserisce un membro o un fornitore, con ciò che fa. Un fornitore non riceve per questo un account. Chi può ordinare apre un **Nuovo ordine di acquisto** dalla voce di un fornitore del team; il fornitore e il progetto sono già scelti.
- **La tariffa di un membro.** Finché **Tempo dei membri** è attivo, i membri del team [registrano da sé il proprio tempo](#registrare-il-suo-tempo-su-un-progetto). Nella scheda **Team**, **Imposta tariffa** dice a quale prezzo si fattura una loro ora. Senza tariffa un membro non può registrare tempo; una nuova tariffa vale solo per il tempo registrato da allora in poi.
- **Il tempo in attesa.** Nella scheda **Lavoro**, **In attesa di una decisione** elenca il tempo dei membri che nessuno ha ancora accettato o che è stato loro restituito. Non conta in nessun totale e non arriva su nessuna fattura. Finché c'è tempo in attesa, il progetto non si può chiudere: chi può decidere lo accetta o lo rifiuta in [Eventi](https://fdittgen-png.github.io/deskilo/#/events).

<p><img src="images/user-invoicing-project-waiting.it.b2f8d7b70.jpg" width="280"></p>

- Scrivere un tempo come lo si dice: «2 g», «7,5 h», «1:30» o «90 min». Un giorno vale otto ore, e il campo mostra come lo ha letto, per esempio «2 giorni = 16 h». Un numero da solo indica le ore.
- Quando il lavoro è svolto da un libero professionista, scegliere il fornitore e inserire il **Costo IVA esclusa / h** accanto al prezzo. Il campo parte da quanto quel fornitore ha chiesto l'ultima volta in questo progetto, altrimenti in un altro.
- **Scegliere il lavoro per una fattura.** Toccare **Fatturare tempo e vendite** in alto nella panoramica. Tutto ciò che è pronto fino a oggi è spuntato, al massimo 100 righe; il lavoro di un giorno successivo sta sotto **Previsto per dopo**, senza spunta, e un evento pianificato non viene proposto. Sotto si trovano il **Totale senza IVA** di quanto è spuntato e la **Data della prestazione**, l'ultimo giorno spuntato. **Creare la bozza** apre la bozza; verificarla ed emetterla come ogni fattura.
- **Ciò che non si spunta resta pronto** per la prossima fattura. Anche una riga tolta dalla bozza è di nuovo pronta. Nulla viene fatturato due volte.
- **La fattura del fornitore viene preparata insieme.** Sotto il totale, una sola spunta crea una bozza di fattura per ogni fornitore il cui lavoro è spuntato, con una riga per voce. Senza questa spunta, la fattura si crea più tardi con **Creare la bozza** sulla voce.
- Questa fattura aggiunge l'IVA, all'aliquota dell'ultima fattura di quel fornitore, altrimenti alla Sua aliquota ordinaria. Confrontarla con il documento prima di inviarla. Il progetto continua a contare il costo che Lei ha inserito, anche se la fattura riporta un altro importo. Il lavoro dei fornitori e le relative fatture si vedono solo con il permesso **Registrare le fatture dei fornitori**.
- **Non fatturabile**, su un tempo o una vendita ancora da fatturare, li tiene fuori da ogni fattura; il loro costo conta comunque. **Fatturabile** annulla questa scelta. Quando il lavoro è in una bozza, nessuno dei due viene proposto.
- **Articoli in una vendita.** Se si tengono scorte, **Venduto dalle scorte**, nel modulo di una vendita, compila il nome, l'unità e il prezzo senza IVA di un'unità. È il prezzo fissato per il giorno della vendita: con un altro giorno viene richiesto di nuovo, a meno che Lei non abbia inserito il Suo. Gli articoli escono dalle scorte con la fattura.
- **Chiudi progetto**, in alto nella panoramica, conclude il lavoro: non si può più aggiungere né fatturare nulla, e tutto resta leggibile. Finché c'è lavoro da fatturare o in una bozza, il progetto resta aperto e dice quanto ne manca: fatturarlo o segnarlo come **Non fatturabile**, emettere le bozze, poi chiudere. **Riapri** annulla la chiusura.
- L'**Inizio** è oggi finché non lo si cambia. Indicare la **Fine** o una **Durata** in giorni, settimane o mesi: vale l'ultima inserita e calcola l'altra. Un nuovo inizio lascia la fine dov'è.
- **Altro**, nel modulo, contiene la categoria, il **Responsabile** (un membro attivo, quando sono più di uno) e, con il permesso **Registrare le fatture dei fornitori**, il **Budget dei costi**. Se l'azienda applica l'IVA, ci sono altri due campi: il **Tipo di prestazione**, che determina l'IVA di quale Paese si applica ai clienti all'estero, e l'**Aliquota IVA** delle bozze di fattura.

<p><img src="images/user-invoicing-project-more.it.b74cb7135.jpg" width="280"></p>

- **Lavori su un edificio all'estero.** Questi lavori sono tassati dove si trova l'edificio, non dove ha sede il cliente. Scelga **Lavori su un edificio o terreno** come **Tipo di prestazione** e compare un campo per il paese: **Paese dell’edificio**. Parte dal Suo paese; in patria non cambia nulla. Per un altro paese, attivi **Il cliente deve l’IVA in questo paese** quando sa che è così. Le bozze di fattura del progetto riprendono entrambi i dati.
- **Un esempio.** Un imbianchino di Colonia tinteggia un ufficio a Strasburgo per un'impresa francese, per 1.200,00 IVA esclusa. Sceglie la Francia e attiva **Il cliente deve l’IVA in questo paese**. La fattura è di 1.200,00, senza IVA.
- **Non confermato, o un cliente privato.** Il progetto si può salvare, ma la sua fattura non viene emessa. Lo confermi sulla riga, oppure corregga il paese. A un cliente privato non si può fatturare così: forse deve registrarsi ai fini IVA in quel paese. L'app non La registra da nessuna parte e non indica alcuna aliquota di un altro paese. In caso di dubbio, chieda a un commercialista prima di fatturare.
- **Un altro cliente, un altro paese o un altro tipo di prestazione** annulla la conferma. Verifichi di nuovo e la riattivi.
- **Nuova categoria**, sotto **Altro**, crea una categoria, per chi può modificare le impostazioni dell'azienda. Per aggiungerne o rinominarne una più tardi, aprire **Impostazioni**, poi **Dati anagrafici**, poi **Categorie di servizi**. Un progetto precedente conserva le sue parole finché non si sceglie una categoria.
- Per modificare un progetto, toccare **Modificare il progetto** nella panoramica. Se la modifica viene rifiutata, per esempio perché un nuovo periodo lascerebbe fuori lavoro registrato, il modulo dice perché e conserva quanto inserito.
- **Quando nel frattempo qualcun altro ha modificato il progetto.** Le modifiche a campi diversi valgono entrambe. Se avete modificato lo stesso campo, il modulo lo nomina e non salva nulla. Toccare di nuovo **Salva** perché valga quanto inserito, oppure **Ricarica il progetto** per vedere com'è ora; quanto inserito va allora perso.

**Vedi anche:** [Emettere una fattura](#emettere-una-fattura)

<!-- anchor: user.invoicing.project-time -->
### Registrare il Suo tempo su un progetto

**Destinatari:** Membro · Amministratore · Proprietario

Ha lavorato a un progetto e le Sue ore devono contare per esso. Le misura con il cronometro o le inserisce Lei, e vede se sono state accettate. La pagina non Le mostra né tariffe né clienti.

<p><img src="images/user-invoicing-project-time.it.b13c41ead.jpg" width="280"></p>

**Passaggi**

1. Apra [Tempo](https://fdittgen-png.github.io/deskilo/#/time) nel menu e tocchi **Avvia**.
2. Tocchi **Interrompi** quando ha finito. Il Suo tempo dice ora **Non ancora salvato**.
3. Tocchi **Completi** su quel tempo. Controlli il **Progetto**, il **Giorno** e la **Durata**, e dica in **Che cosa ha fatto?** qual era il lavoro.
4. Tocchi **Salva**.

Senza cronometro, tocchi **Registra tempo** accanto a **Il mio tempo** e compili lo stesso modulo. Inserisca la **Durata**, per esempio «2 h» o «1:30»; **Ora di inizio (facoltativa)** conserva l'ora in cui ha cominciato. Se è nel team di un solo progetto, è già scelto.

**Da sapere**

- **Mentre il cronometro va.** Tocchi **Indichi progetto e lavoro** per dire che cosa misura, o lo faccia più tardi con **Completi**.
- **Di nuovo lo stesso lavoro.** **Continui** su un tempo, o su un evento in **I miei incarichi**, avvia un nuovo cronometro per quel lavoro. Quello in corso termina in quel momento e attende come **Non ancora salvato**.
- **Solo su questo dispositivo.** Il cronometro resta sul dispositivo su cui l'ha avviato e continua anche con l'app chiusa. **Avvia** e **Interrompi** non richiedono la connessione; **Salva** sì.
- **Scarti** rimuove per sempre un tempo che non ha salvato.
- **Prima di salvare.** Nessun altro vede quel tempo, e non conta.
- **Chi può registrare.** **Tempo** è nel menu finché **Tempo dei membri** è attivo in [Funzionalità](https://fdittgen-png.github.io/deskilo/#/features), per chi ha il diritto **Registrare il proprio tempo sui progetti**. Il modulo offre i progetti aperti il cui team La nomina. Se dice che manca la Sua tariffa, chieda a chi segue il progetto.
- **Una sala per il Suo lavoro.** **Prenota uno spazio** nella pagina **Tempo** apre la [pagina di prenotazione](#prenotare-un-posto); la Sua prenotazione figura poi in **I miei incarichi**. **Collega questa prenotazione a un progetto** fa lo stesso per una prenotazione precedente. Il tempo che ne registra prende il giorno e gli orari dalla prenotazione.
- **Che cosa rifiuta il modulo.** Un giorno che deve ancora venire, un giorno fuori dalle date del progetto e più di 24 ore in una voce. Lo dice al campo, prima di inviare qualcosa.
- **Finché non è accettato.** In **Il mio tempo** dice **In attesa di una decisione**; **Ritira** lo restituisce a Lei. Anche un tempo rifiutato, o a cui nessuno risponde per sette giorni, torna a Lei: dice **Non conta ancora: lo corregga o lo rimuova**, con il motivo se è stato dato. Tocchi **Correggi e invia di nuovo** o **Rimuovere**: fino ad allora non conta.
- **Accettato**, il tempo conta per il progetto e Lei non può più modificarlo. Se la Sua attività non chiede alcuna decisione, il Suo tempo è accettato appena lo salva.

**Vedi anche:** [Accettare o rifiutare una richiesta](#accettare-o-rifiutare-una-richiesta) · [Seguire un progetto cliente](#seguire-un-progetto-cliente)

<!-- anchor: user.invoicing.project-schedule -->
### Pianificare un progetto

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole sapere quando un progetto può finire e quale attività lo decide. La pianificazione disegna le attività, che cosa dipende da che cosa, e le tappe.

**Passaggi**

1. Apra un progetto e tocchi **Pianificazione**.
2. Tocchi **Nuova attività**. Dica **Che cosa c'è da fare** e quanti **Giorni lavorativi** richiede; 0 ne fa una tappa. In **Inizia dopo** scelga le attività che attende.
3. Legga sopra il diagramma quando finisce il progetto. Un'attività segnata **Determina la data di fine** sposta la fine con ogni giorno in più; le altre mostrano i loro **Giorni di margine**.
4. Trascini un'attività su un altro giorno, ne tiri la fine, oppure la trascini su un'altra attività perché inizi dopo di essa. Tutto ciò che l'attende la segue mentre la tiene. **Annulla** toglie la modifica.

**Da sapere**

- Il lavoro è pianificato nei giorni in cui la Sua attività è aperta. **Non prima del** evita che un'attività inizi troppo presto.
- La pianificazione contiene attività e tappe. Un evento con il suo giorno e il suo **Luogo (facoltativo)**, come una riunione di cantiere, si trova nella scheda **Lavoro** e nel [Calendario](https://fdittgen-png.github.io/deskilo/#/calendar).
- Una tappa può portare il giorno che ha promesso: **Promesso per il**. Se slitta, il diagramma continua a mostrare quel giorno. La **Fine** del progetto è la sua **Scadenza** nel diagramma.
- Quando un'attività è fatta, inserisca **Iniziata davvero il** e **Finita davvero il**: ciò che l'attende è pianificato da questi giorni.
- La pianificazione c'è non appena **Pianificazione dei progetti** è attiva, in [Funzionalità](https://fdittgen-png.github.io/deskilo/#/features). **Salva come file di calendario** passa i suoi giorni a Outlook, Calendario Apple o Google Calendar.

**Vedi anche:** [Seguire un progetto cliente](#seguire-un-progetto-cliente) · [Giorno, settimana, mese ed elenco nel Calendario](#giorno-settimana-mese-ed-elenco-nel-calendario)

<!-- anchor: user.invoicing.project-milestones -->
### Traguardi e prezzi fissi

**Destinatari:** Proprietario · Amministratore fatturazione

Ha concordato con un cliente che cosa consegna un progetto ed entro quando, forse ogni parte a un prezzo fisso. I traguardi dicono quanto è consegnato e portano il prezzo su una fattura quando la parte è finita.

**Passaggi**

1. Attivi **Traguardi del progetto** in [Funzioni](https://fdittgen-png.github.io/deskilo/#/features). La pagina di un progetto ha allora la scheda **Traguardi**.
2. Apra un progetto, tocchi **Traguardi**, poi **Aggiungi il primo traguardo**.
3. Dica in **Cosa si consegna** di che cosa si tratta. Il giorno in **Scadenza** è compreso nelle date del progetto; può ometterlo.
4. Gli dia un **Peso**, un numero intero. La riga sotto dice quale percentuale del progetto è oggi.
5. Se ha concordato un prezzo, inserisca il **Prezzo fisso IVA esclusa**. Attivi **Il cliente lo accetta** se nulla si fattura prima del sì del cliente.
6. Quando è finito, tocchi **Segna come raggiunto** e poi, se il cliente lo accetta, **Registra accettazione**. Tocchi quindi **Controlla** per portare il prezzo su una fattura.

**Da sapere**

- **Quanto è consegnato.** La panoramica mostra il peso dei traguardi raggiunti rispetto al peso di tutti e quale viene dopo. Un traguardo con il triplo del peso conta il triplo.
- **Che cosa comprende il prezzo.** Il tempo registrato per un traguardo con un prezzo fa parte di quel prezzo e non si fattura. Attivi **Fatturalo oltre al prezzo** per un'ora che si aggiunge. Se fissa un prezzo più tardi, l'app dice quante ore aperte ne fanno ora parte.
- **Per quale traguardo è un lavoro.** Lo chiede il modulo di un nuovo tempo, evento o vendita. Per un lavoro già registrato tocchi **Scegli traguardo** sulla sua scheda. La scelta di ciò che va in fattura elenca il lavoro per traguardo.
- **Una volta su una bozza o una fattura**, il prezzo e l'accettazione restano come sono. Tolga la riga dalla bozza per cambiarli.
- **Riapri** annulla il raggiungimento. **Archivia** mette da parte un traguardo, **Ripristina** lo riporta. **Rimuovi** c'è solo finché non è mai stato raggiunto e nessun lavoro lo nomina.
- **Chiudere il progetto.** Finché un traguardo con un prezzo attende il cliente, il progetto resta aperto e lo dice.
- Un traguardo con un giorno compare anche nel calendario, per chi fattura, e come segno nella **Pianificazione**. Le tappe che lì pianifica come attività sono cosa a parte: decidono quando finisce il progetto.

**Vedi anche:** [Seguire un progetto cliente](#seguire-un-progetto-cliente) · [Pianificare un progetto](#pianificare-un-progetto)

<!-- anchor: user.invoicing.project-report -->
### Il lavoro di un progetto come rapporto

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole sapere che cosa è stato fatto su un progetto in una settimana o in un mese, da chi e per quale parte, o fatturarlo. L'elenco del lavoro risponde: lo restringa, legga quanto fa in tutto, poi lo stampi, lo esporti o lo fatturi.

**Passaggi**

1. Apra un progetto e tocchi **Lavoro**.
2. Restringa l'elenco: tocchi **Questa settimana**, o **Tutte le date** per scegliere i giorni. **Persona**, **Traguardo**, **Tipo** e **Stato** lo restringono ancora. Su un telefono si trovano dietro **Filtra**, che indica quanti sono attivi.
3. Legga i totali sopra le righe: **Ore**, **Ore fatturabili** e **Vendite nette**.
4. Tocchi **Stampa (PDF)** per un foglio con queste righe e i loro totali, o **Esporta (CSV)** per un file che un foglio di calcolo apre.
5. Per fatturare, spunti il lavoro e tocchi **Fattura la selezione**. La scelta di ciò che va in fattura si apre con queste righe spuntate.
6. **Cancella i filtri** riporta tutto l'elenco.

**Da sapere**

- **I totali sono delle righe mostrate**, non di tutto il progetto. Senza filtro sono le cifre della panoramica.
- **Per giorno di lavoro.** Il lavoro conta nel giorno in cui è stato fatto, non in quello in cui è stato registrato o fatturato. Ciò che è previsto per un giorno successivo non è contato; una riga sotto dice quanto è.
- **Si può spuntare solo il lavoro finito**, cioè quello nello stato **Da fatturare**. Una riga che non si può spuntare dice perché.
- **Traguardo** c'è finché l'attività usa i traguardi. Un filtro su un traguardo o una persona che non c'è più lo dice e lascia l'elenco vuoto.
- **Chi vede che cosa.** **Stampa (PDF)** ed **Esporta (CSV)** richiedono il permesso **Esportare contabilità e dati**. **Costo IVA esclusa** e il lavoro dei fornitori ci sono con il permesso **Registrare le fatture dei fornitori**, sulla pagina, nel file e su carta. Guardi le colonne prima di dare un foglio a un cliente: mostra i costi della Sua attività se Lei può leggerli.
- L'indirizzo della pagina conserva i filtri: un link che condivide apre lo stesso elenco per chi può vederlo.
- **Per il Suo tempo**, la pagina **Tempo** ha la stessa scelta dei giorni. Dice quante ore dei giorni mostrati contano; il tempo che aspetta ancora una risposta non conta.
- **Su tutti i progetti**, l'[Analisi aziendale](https://fdittgen-png.github.io/deskilo/#/bi) mostra **Ore sui progetti** e **Margine dei progetti** per il periodo scelto; una riga porta al suo progetto. Il margine richiede i permessi di vedere le finanze e di registrare le fatture dei fornitori. Lì una fattura conta per intero, anche le sue righe scritte a mano: il margine può quindi differire da quello della pagina del progetto.

**Vedi anche:** [Seguire un progetto cliente](#seguire-un-progetto-cliente) · [Traguardi e prezzi fissi](#traguardi-e-prezzi-fissi) · [Registrare il proprio tempo](#registrare-il-suo-tempo-su-un-progetto)

<!-- anchor: user.invoicing.open -->
### Seguire una fattura

**Destinatari:** Proprietario · Amministratore fatturazione

Apre una fattura e vede a che punto è, cosa è successo e l'unica cosa da fare ora.

<p><img src="images/user-invoicing-open--history.en.b37e2c0fb.jpg" width="280"></p>

*Cosa è successo*

<details>
<summary>Schermata completa (in inglese)</summary>

<p><img src="images/user-invoicing-open.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Passaggi**

1. In [Fatturazione](https://fdittgen-png.github.io/deskilo/#/invoices), tocchi un cliente e poi la fattura (oppure la tocchi nell'elenco per **Fatture**).
2. Legga in alto cosa resta da pagare sul totale e la scadenza, oppure **Pagata per intero**.
3. Legga **Cosa è successo**: l'emissione, se e quando è stata inviata per e-mail, la scadenza, ogni sollecito, un pagamento dichiarato dal cliente, il pagamento.
4. Usi l'azione in basso: **Pagamento ricevuto**, condividere il sollecito con il suo livello, **Conferma il pagamento**, **Abbina il pagamento** o **Rimborsare**.
5. Tocchi **Altro** per il PDF (**Vedi il PDF**, **Scarica il PDF**, **Condividi il PDF**), **Sospendi i solleciti**, **Abbina un pagamento** e le **Correzioni**: **Correggi con una fattura sostitutiva**, **Annulla questa fattura, emessa per errore**, **Stralcia il resto**.

**Registrare un pagamento.** Il cliente paga al banco o il denaro è sul suo conto: tocchi **Pagamento ricevuto** sulla fattura. L'**Importo** è ciò che resta da pagare, il **Giorno** è oggi; li cambi se era diverso, ma il giorno non è mai dopo oggi. Il pagamento conta in quel giorno, anche nella dichiarazione IVA, finché il mese è aperto e la sua dichiarazione non è presentata; altrimenti conta da oggi. Non conta mai prima del giorno della fattura. Scelga la **Modalità di pagamento**: **Contanti**, **Carta**, **Bonifico**, **Assegno** o un'altra; quella concordata sulla fattura, o l'ultima usata, è già scelta. Tocchi **Aggiungi una nota** se serve, poi **Salva**. La fattura di un ordine si paga allo stesso modo, sulla sua pagina.

**Una parte, o più del dovuto.** Prima di salvare, il modulo dice a che cosa porta l'importo: **La fattura è pagata**, quanto resta da pagare o quanto resta come credito del cliente. Dopo una parte, **Pagamento ricevuto** resta sulla pagina per il resto. Un credito paga un'altra fattura quando lei lo abbina.

**Quando il pagamento attende.** Senza una regola di convalida per i pagamenti, un pagamento che lei registra per un cliente conta subito. Con una regola può attendere: la pagina dice allora **In attesa della conferma del cliente** oppure, se il cliente non ha un accesso, **Attende una seconda approvazione**. La seconda persona lo trova sotto **In attesa della sua conferma**, vedere [Accettare o rifiutare una richiesta](#accettare-o-rifiutare-una-richiesta). Un pagamento sulla sua propria fattura attende qualcun altro, che tocca **Conferma il pagamento** o **Non ricevuto** sulla fattura; se lei è proprietario e la regola dice **La proprietà può convalidare il proprio** e chiede una sola persona, o se nessun altro può decidere, conta subito. Finché un pagamento attende, su quella fattura non se ne può registrare un altro.

**Da sapere**

- **Via e-mail** invia la fattura all'indirizzo della scheda di fatturazione del cliente. Se non ne riporta nessuno, va all'indirizzo dell'account del cliente o, per un membro senza account, a quello del profilo che lei tiene per lui. **Invia di nuovo** la invia ancora una volta, all'indirizzo che vi figura in quel momento. I solleciti vanno allo stesso indirizzo. Un'e-mail accettata dal fornitore non prova che sia stata letta.
- Se la pagina dice che il cliente non ha un indirizzo, o che un indirizzo non è completo, **Inserisci l'indirizzo e-mail** apre la scheda in cui si inserisce. Un cliente con un account tiene aggiornato da sé il proprio indirizzo.
- Dal lato di prova la fattura arriva a Lei, non al cliente, e la pagina lo dice prima dell'invio: veda [A che cosa serve uno spazio di prova](#a-che-cosa-serve-uno-spazio-di-prova).
- Sospesa, nessun sollecito parte finché non la riattiva.
- Finché un altro pagamento attende l'approvazione, nessun sollecito parte, né condiviso né via e-mail, e **Stralcia il resto** non è proposto. La pagina dice perché. Rifiuti il pagamento, e tornano entrambi.
- La sostituzione o l'annullamento sono proposti finché niente è abbinato alla fattura, **Stralcia il resto** appena una parte è stata pagata. Una fattura non si modifica mai. Se la sua merce è uscita, l'annullamento chiede dove si trova: veda [La merce di una fattura annullata](#la-merce-di-una-fattura-annullata).
- Un cliente che dice di aver pagato attende la sua risposta: controlli la banca, poi **Conferma il pagamento** o **Non ricevuto**. Solo chi può deciderlo adesso ha questi pulsanti; gli altri leggono **Attende una seconda approvazione**.
- **Regole fiscali applicate**, ripiegato sotto gli importi, nomina le regole fiscali datate con cui è stata fatta la fattura o la nota di credito: la regola, il giorno in cui inizia la sua versione e il giorno per cui è stata letta. Una nota di credito nomina quelle della fattura che corregge. Un documento più vecchio non ha questa parte. Per stampare le righe, metta il campo `tax_rules` nel suo modello di fattura; nessun modello pronto le stampa.

**Vedi anche:** [Condividere i solleciti](#condividere-i-solleciti) · [Abbinare un pagamento ricevuto](#abbinare-un-pagamento-ricevuto)

<!-- anchor: user.invoicing.reminders -->
### Condividere i solleciti

**Destinatari:** Proprietario · Amministratore fatturazione

Nel suo spazio i solleciti si condividono a mano, e alcuni sono dovuti.

<p><img src="images/user-invoicing-reminders--queue.en.b37e2c0fb.jpg" width="280"></p>

*Solleciti da condividere*

<details>
<summary>Schermata completa (in inglese)</summary>

<p><img src="images/user-invoicing-reminders.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Passaggi**

1. In [Fatturazione](https://fdittgen-png.github.io/deskilo/#/invoices), trovi **Condividere i solleciti a mano** in **Da fare** e tocchi **Vedi**.
2. Ogni riga nomina il cliente, l'importo e il ritardo, con il suo livello (Sollecito 1, …). **Anteprima** mostra la lettera.
3. Tocchi **Condividi** su una riga e invii la lettera come preferisce; il pulsante sotto l'elenco condivide la successiva.
4. Se il cliente ha un indirizzo e-mail, **Invia per e-mail** lo invia; un pulsante alla fine invia per e-mail ogni riga che ha un indirizzo.
5. Tocchi **Fatto** quando l'elenco dice cosa è stato condiviso.

**Da sapere**

- Un sollecito è registrato sulla sua fattura solo quando è stato davvero condiviso o inviato. Una condivisione chiusa non registra niente.
- Se del denaro ricevuto non è ancora assegnato, l'elenco le chiede di verificarlo prima (**Da verificare prima: denaro ricevuto e non assegnato**): il cliente potrebbe aver pagato.
- Quando i solleciti partono da soli, questa voce non è in **Da fare**; **Regole** stabilisce come funzionano.
- **Abbina** apre i pagamenti di quel cliente come pagina sopra i solleciti; Indietro torna a questi, come li ha lasciati.

**Vedi anche:** [Regole di sollecito](#regole-di-sollecito) · [Solleciti automatici](#solleciti-automatici)

<!-- anchor: user.invoicing.payments -->
### Abbinare un pagamento ricevuto

**Destinatari:** Proprietario · Amministratore fatturazione

Un pagamento è già sul conto del cliente, per esempio dall'estratto conto, e lei indica quali fatture paga. Per registrare il denaro che arriva per una fattura, usi **Pagamento ricevuto** sulla fattura: vedere [Seguire una fattura](#seguire-una-fattura).

<p><img src="images/user-invoicing-payments--payment.en.b37e2c0fb.jpg" width="280"></p>

*Pagamenti da abbinare*

<p><img src="images/user-invoicing-payments--assignment.en.b37e2c0fb.jpg" width="280"></p>

*Assegna alle fatture*

<details>
<summary>Schermata completa (in inglese)</summary>

<p><img src="images/user-invoicing-payments.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Passaggi**

1. In [Fatturazione](https://fdittgen-png.github.io/deskilo/#/invoices), trovi **Abbinare i pagamenti** in **Da fare** e tocchi **Vedi**, poi **Abbina** sul cliente.
2. **Pagamenti da abbinare** mostra ogni pagamento ricevuto con le fatture che può pagare; **Stesso importo** segna quella che corrisponde.
3. Tocchi quella fattura per abbinarla, oppure **Assegna alle fatture** per ripartire un pagamento su più fatture.
4. In **Assegna alle fatture**, spunti le fatture e controlli gli importi; la più vecchia è pagata per prima. Tocchi **Assegna alle fatture** per confermare.

**Da sapere**

- Ciò che resta del pagamento rimane come credito del cliente, e il foglio dice quanto.
- Una fattura pagata in parte richiede una nota.
- Un abbinamento può attendere una seconda approvazione quando una regola lo chiede. Fino ad allora, un credito tenuto da un pagamento in eccesso è nel saldo del cliente ma non paga nulla. Rifiutare il pagamento toglie quel credito e riapre la fattura.
- Dopo l'approvazione, una persona assegna quel credito a una fattura; nessuna fattura mensile lo detrae da sola. Un pagamento il cui credito paga già una fattura non si può rifiutare finché questo non è annullato.
- Se nel frattempo qualcosa è cambiato, non si registra niente: la pagina rilegge il pagamento e dice perché.
- **Pagamenti da abbinare** è una pagina con un proprio indirizzo: Indietro riporta al punto di partenza. Dopo l'ultimo pagamento resta aperta e dice che non c'è più niente da abbinare.

**Vedi anche:** [Seguire una fattura](#seguire-una-fattura) · [La pagina di un cliente e il suo estratto conto](#la-pagina-di-un-cliente-e-il-suo-estratto-conto)

<!-- anchor: user.invoicing.refunds -->
### Pagare una nota di credito

**Destinatari:** Proprietario · Amministratore fatturazione

L'attività deve del denaro a un cliente per una nota di credito, e lei registra che gli è stato rimborsato.

<p><img src="images/user-invoicing-refunds--refund.en.b254ff59b.jpg" width="280"></p>

*L’attività deve questo rimborso*

<details>
<summary>Schermata completa (in inglese)</summary>

<p><img src="images/user-invoicing-refunds.en.b254ff59b.jpg" width="280"></p>

</details>

**Passaggi**

1. In [Fatturazione](https://fdittgen-png.github.io/deskilo/#/invoices), trovi **Pagare i rimborsi** in **Da fare** e tocchi **Vedi**.
2. Tocchi il cliente e poi la nota di credito: indica **Rimborso dovuto** e **L’attività deve questo rimborso**.
3. Tocchi **Rimborsare**, controlli importo, giorno e modalità, poi tocchi **Rimborsare**. [Rimborsare una nota di credito](#rimborsare-una-nota-di-credito) spiega il modulo.

**Da sapere**

- Una nota di credito non conta mai in **Da incassare**.
- Una volta rimborsato tutto, la nota di credito indica **Rimborsata** e lascia **Da fare**.

**Vedi anche:** [Fatturare il mese](#fatturare-il-mese)

<!-- anchor: user.invoicing.customer -->
### La pagina di un cliente e il suo estratto conto

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole tutto su un cliente: cosa deve, le sue fatture e un estratto conto da inviargli.

<p><img src="images/user-invoicing-customer--balance.en.b37e2c0fb.jpg" width="280"></p>

*Deve*

<p><img src="images/user-invoicing-customer--story.en.b37e2c0fb.jpg" width="280"></p>

*Storia*

<details>
<summary>Schermata completa (in inglese)</summary>

<p><img src="images/user-invoicing-customer.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Passaggi**

1. In [Fatturazione](https://fdittgen-png.github.io/deskilo/#/invoices), tocchi il cliente.
2. Legga cosa **Deve**, oppure **Niente da pagare**, e l'eventuale credito: pagamenti che nessuna fattura ha ancora preso. Ciò che tiene di una fattura annullata vi figura come **Consegnato, non fatturato**: veda [La merce di una fattura annullata](#la-merce-di-una-fattura-annullata).
3. Legga le **Fatture** e la **Storia**: emissioni, pagamenti, solleciti condivisi, pagamenti dichiarati.
4. Tocchi **Estratto conto** per le partite aperte a oggi, oppure **Estratto conto di un periodo** per i movimenti tra due date con il saldo iniziale e finale.

**Da sapere**

- Un estratto conto è in una sola valuta; se ce ne sono più, sceglie lei quale.
- Se non c'è niente di aperto, non c'è un estratto conto a oggi da stampare.
- In un estratto conto di un periodo, i saldi precedenti al primo giorno registrato sono ricostruiti dai dati di oggi, e l'estratto lo dice.
- Un pagamento figura nel giorno in cui è arrivato il denaro. Perciò l'estratto di un giorno precedente, stampato di nuovo, può mostrare un pagamento registrato da allora.

**Vedi anche:** [Abbinare un pagamento ricevuto](#abbinare-un-pagamento-ricevuto)

<!-- anchor: user.invoicing.wizard -->
### L'assistente di chiusura mensile

**Destinatari:** Proprietario · Amministratore fatturazione

Un unico percorso guidato per la routine del denaro: emettere, inviare, sollecitare, registrare i pagamenti, abbinare e chiudere.

<p><img src="images/user-invoicing-wizard.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In [Fatturazione](https://fdittgen-png.github.io/deskilo/#/invoices), tocchi **Altro** e **Assistente di chiusura mensile** (oppure apra l'[Assistente di fatturazione](https://fdittgen-png.github.io/deskilo/#/invoicing/wizard)).
2. Scelga il ciclo: **Inizio mese** (abbonamenti che i membri pagano in anticipo, per il mese a venire) o **Fine mese** (utilizzo, consumi e addebiti extra del mese appena concluso). La data ne propone uno.
3. Segua i passaggi: **Revisione**, **Emetti**, **Invia**, **Sollecita**, **Pagamenti**, **Abbina**, **Chiudi**, **Riepilogo**.
4. Tocchi **Avanti** a ogni passaggio e **Fine** alla fine.

**Da sapere**

- Può deselezionare un membro per escluderlo da un lotto; i membri già coperti risultano come completati.
- **Riepilogo** elenca ciò che il ciclo ha fatto, ciò che è ancora aperto e a chi tocca.
- Un passaggio senza nulla da fare lo dice.

**Vedi anche:** [La schermata Fatturazione](#la-schermata-fatturazione) · [Raggruppare le fatture](#raggruppare-le-fatture-in-una-sola)

<!-- anchor: user.invoicing.settlement -->
### Raggruppare le fatture in una sola

**Destinatari:** Proprietario · Amministratore fatturazione

Un membro ha più fatture aperte e dovrebbe pagarne una sola.

<p><img src="images/user-invoicing-settlement.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In [Fatturazione](https://fdittgen-png.github.io/deskilo/#/invoices), tocchi **Altro** e **Raggruppare le fatture in una**.
2. Scelga almeno due fatture aperte dello stesso membro.
3. Confermi. Le viene chiesto se allegare le fatture raggruppate.

**Da sapere**

- La nuova fattura è quella dovuta e sollecitata. Gli originali restano leggibili dietro di essa.
- Righe e IVA vengono riportate; la dichiarazione IVA conta gli originali una sola volta.
- Un ordine la cui fattura è raggruppata mostra il pagamento della nuova fattura e vi conduce. Un pagamento si registra sulla nuova fattura, non sugli originali, e per un originale non parte alcun sollecito. In **Le mie attività** la nuova fattura conta tra quelle non pagate e scadute, gli originali non più.

**Vedi anche:** [Fatture aperte](#seguire-una-fattura)

<!-- anchor: user.invoicing.shared-expense -->
### Ripartire una spesa condivisa

**Destinatari:** Proprietario · Amministratore fatturazione

Un costo condiviso dalla comunità viene diviso tra i membri.

<p><img src="images/user-invoicing-shared-expense.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Le mie finanze](https://fdittgen-png.github.io/deskilo/#/money) e tocchi **Ripartisci una spesa**, accanto a **Acquisti**.
2. Descriva **La spesa**, poi scelga **Ripartire per**: **Quote uguali**, **Abbonamento**, **Utilizzo** o **Chiave personalizzata**.
3. Controlli le **Quote**, deselezioni chi vuole **Escludere** e tocchi **Registra le quote**.

**Da sapere**

- Una volta contabilizzate (dopo la convalida, se una regola la richiede), le quote finiscono come righe nella prossima fattura di utilizzo di ciascun membro.
- **Storno — restituire come note di credito** restituisce il denaro.
- **Ricorda questa regola** ripropone la regola modificata il mese successivo.

**Vedi anche:** [L'assistente di chiusura mensile](#lassistente-di-chiusura-mensile)

<!-- anchor: user.money.reminders.rules -->
### Regole di sollecito

**Destinatari:** Proprietario · Amministratore fatturazione

Decide quando e con quale frequenza si sollecita una fattura scaduta.

<p><img src="images/user-money-reminders-rules.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. In [Fatturazione](https://fdittgen-png.github.io/deskilo/#/invoices), tocchi **Altro** e **Regole di sollecito**.
2. Imposti **Numero di livelli di sollecito**, **Giorni per pagare prima del primo promemoria** e **Giorni tra i solleciti**.
3. Tocchi **Salva**.

**Da sapere**

- I solleciti stampano le menzioni di pagamento che ha impostato.
- Un sollecito viene registrato sulla fattura e appare come badge **Sollecitato**.

**Vedi anche:** [Solleciti automatici](#solleciti-automatici) · [Condizioni di pagamento](#condizioni-di-pagamento)

<!-- anchor: user.money.reminders.automatic -->
### Solleciti automatici

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole che i solleciti partano da soli.

<p><img src="images/user-money-reminders-automatic.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra **Regole di sollecito** da **Altro** in Fatturazione.
2. Attivi **Solleciti automatici**.
3. Tocchi **Salva**.

**Da sapere**

- Una volta al giorno, le fatture oltre il termine di pagamento registrato ricevono il livello successivo, per l'importo ancora da pagare.
- Mai mentre un pagamento è in sospeso o la fattura è sospesa. Le fatture senza termine registrato restano a Lei.
- Disattivati: invia Lei stesso ogni sollecito.
- Quando viene eseguito: ogni mattina sul server se l'installazione pianifica attività, altrimenti quando un amministratore apre Finanze. L'operatore del Suo server sa quale vale.
- L’accettazione di una richiesta push da parte del server non prova la ricezione su un dispositivo. L’esito resta sconosciuto quando il servizio push non rivela la consegna; il sollecito resta registrato e l’importo dovuto non cambia.

**Vedi anche:** [Regole di sollecito](#regole-di-sollecito)

<!-- anchor: user.invoicing.register -->
### Il registro fatture

**Destinatari:** Proprietario · Amministratore fatturazione

Tutte le fatture in un unico elenco ordinabile.

<p><img src="images/user-invoicing-register.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Registro fatture](https://fdittgen-png.github.io/deskilo/#/invoice-register).
2. Scelga l'**Anno** o **Tutti gli anni**.
3. Ordini per **Numero**, **Data**, **Nome** o **Importo**; il totale è in fondo.

**Da sapere**

- I membri vedono le proprie; chi emette fatture vede quelle dello spazio.
- L'esportazione contabile parte da qui.

**Vedi anche:** [Esportazioni contabili](#esportazioni-contabili)

<!-- anchor: user.money.accounting-journals -->
### I suoi registri contabili

**Destinatari:** Proprietario

Il software del suo commercialista conosce i suoi registri con codici propri, e lei vuole che ogni esportazione li usi.

<!-- image: user-money-accounting-journals -->

**Passaggi**

1. Apra [Contabilità e IVA](https://fdittgen-png.github.io/deskilo/#/money/accounting) e tocchi **Registri contabili**.
2. Per **Vendite**, **Banca**, **Acquisti** e **Operazioni diverse**, inserisca il **Codice** e la **Descrizione** che usa il suo commercialista.
3. Tocchi **Salva**. **Usa i codici standard** rimette i codici standard del paese.

**Da sapere**

- Ogni esportazione contabile dell'app li usa: il FEC, il giornale generico, i libri mastri SAF-T e i libri stampati.
- Un codice non ha a capo, tabulazioni né |, e due registri non condividono mai un codice; il modulo dice quale campo correggere.
- Un codice cambiato cambia anche i numeri di registrazione di un periodo esportato di nuovo.
- Gli invii a Pennylane e Business Central usano anche questi codici; il giornale deve esistere lì con lo stesso codice.

**Vedi anche:** [Esportazioni contabili](#esportazioni-contabili)

<!-- anchor: user.invoicing.accounting-export -->
### Esportazioni contabili

**Destinatari:** Proprietario · Amministratore fatturazione

Consegna al Suo commercialista le fatture e i pagamenti dell'anno.

Ciò che Lei vende alla cassa non è ancora in questi file. Prima che Lei scelga un file, l’app dice quante vendite mancano e il loro totale, e lo dice anche la cartella per il Suo commercialista; il rapporto di giornata ha le cifre per i libri.

<p><img src="images/user-invoicing-accounting-export.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Registro fatture](https://fdittgen-png.github.io/deskilo/#/invoice-register) e tocchi **Esportazione contabile**.
2. In **Esportazione contabile**, scelga un formato, come **FEC (Francia, richiesto in caso di verifica)**, **SAF-T (XML, internazionale)**, **CSV contabile**, **Pista di controllo** o **Archivio dell'esercizio (zip)**. L'elenco dipende dal Suo Paese; alcuni Paesi aggiungono i propri, come **DATEV (Buchungsstapel)**.
3. In **Prima di salvare**, legga la verifica, poi tocchi **Salva file e rapporto**. Se tiene i libri in DesKilo, il CSV contabile mostra prima [se l'anno quadra](#il-periodo-quadra).

**Da sapere**

- Con il CSV contabile, le differenze partono solo dopo che ha spuntato di averle viste. Se i libri sono cambiati dopo il controllo, lo ripeta. Il risultato è nella cartella come `period-check.json`.
- Ogni formato dichiara ciò che sostiene. «Perché il tuo commercialista lo importi e lo verifichi — non è una dichiarazione» non è una dichiarazione dei redditi.
- DesKilo non tiene una contabilità in partita doppia: i file sono ricostruiti dalle fatture e dai pagamenti e il Suo commercialista li completa.
- Un file è bloccato finché non si risolvono i problemi nella fonte. Il messaggio indica che cosa manca e il suo pulsante apre la pagina in cui Lei lo inserisce. Se non c'è un pulsante, il messaggio dice perché, per esempio che la pagina è chiusa per Lei.
- Alcuni formati ricordano che DesKilo non è un software certificato nel Suo Paese.
- I documenti dell'archivio dell'esercizio sono stampati con il suo modello di fattura. Se il modello non si può leggere, nessun archivio viene salvato, e **Riprova** ricomincia.
- **E-reporting Francia (B2C, internazionale, pagamenti)** si fa per un mese. Se ce n'è più di uno, lo scelga in **Mese del rapporto**: l'elenco mostra i mesi con una vendita o un pagamento da dichiarare, e l'ultimo è già scelto. DesKilo scrive il file e non invia nulla.
  - I beni figurano nel mese della loro consegna e i servizi nel mese della loro fattura, anche quando una fattura contiene entrambi. Il denaro dei servizi figura nel mese in cui è arrivato: anche un mese con un solo pagamento ha quindi un rapporto.
  - Se è arrivato denaro per una fattura con beni e servizi, il mese di quel denaro non ha ancora un rapporto: il messaggio indica la fattura.
  - L'acconto di un privato figura tra i pagamenti del mese in cui è arrivato, e la vendita successiva indica solo il resto. L'acconto di un'impresa estera figura tra le vendite, nel giorno della sua fattura.
  - Se ha scelto **Alla fattura (criterio ordinario)**, il rapporto non riporta denaro per i servizi, e un acconto conta nel giorno della sua fattura.
  - Il rapporto di un mese precedente, rifatto, mostra ora anche servizi che prima mancavano. Lo confronti con il file che ha consegnato.

**Vedi anche:** [Conto IVA](#conto-iva) · [Il registro fatture](#il-registro-fatture)

<!-- anchor: user.money.accounting.period-check -->
### Il periodo quadra?

**Destinatari:** Proprietario · Amministratore fatturazione

Prima che le cifre arrivino al Suo commercialista, vede se un periodo quadra: quanto dovevano i clienti all'inizio, che cosa è cambiato e quanto devono alla fine.

Ciò che Lei vende alla cassa non è ancora verificato qui. Accanto al risultato, anche quando tutto torna, Lei legge quante vendite mancano e il loro totale; il rapporto di giornata ha le cifre per i libri.

**Passaggi**

1. Apra [Contabilità e IVA](https://fdittgen-png.github.io/deskilo/#/money/accounting) e vada a **Il periodo quadra?**.
2. Tocchi le date per scegliere un altro periodo, poi **Controlla questo periodo**. Un'attività grande attende alcuni secondi.
3. Legga la prima riga, poi la tabella di ogni valuta, poi le differenze. Tocchi una riga per aprire il suo documento.

**Da sapere**

- Si controllano cinque parti: **Saldi dei clienti**, **Registrazioni contabili**, **Pagamenti dei fornitori di pagamento**, **Controlli permanenti** e **Inviato al commercialista**. Il periodo quadra solo quando quadrano tutte e cinque.
- **Non controllato** significa che una parte non è stata letta. Non significa mai che sia giusta. Ripeta il controllo o scelga un periodo più breve.
- **Noto e corretto** mostra ciò che sembra insolito ed è giusto, come un'imposta che appartiene a un altro mese.
- **Da chiarire** mostra ciò che qualcuno deve scegliere o chiedere, come un fornitore di pagamento le cui commissioni non hanno ancora una scelta. Non conta come differenza.
- **Non registrato** accanto a **Inviato al commercialista** significa che i periodi contabili e i sistemi contabili sono disattivati. È un'impostazione, non un errore.
- Il controllo nomina anche una fattura quando un periodo chiuso contiene un altro importo incassato rispetto ai pagamenti di quei giorni. Decide Lei: riapra il periodo con un motivo e lo esporti di nuovo, oppure faccia registrare la differenza dal Suo commercialista in un periodo aperto. Troppo nel periodo chiuso: clienti in dare, banca in avere. Troppo poco: il contrario.
- Un pagamento conta nel giorno in cui è arrivato il denaro, anche se lo registra o lo approva più tardi, finché quel mese è aperto e la sua dichiarazione IVA non è presentata. Altrimenti è registrato nel giorno in cui lo inserisce o lo approva, e il suo testo nei libri nomina il giorno in cui è arrivato il denaro.
- Il controllo mostra soltanto. Non corregge nulla e non registra nulla.
- Con più sedi, le registrazioni e le esportazioni riguardano solo la sede scelta. Le altre parti riguardano tutta l'attività.

**Vedi anche:** [Esportazioni contabili](#esportazioni-contabili) · [Trasferimenti](#trasferimenti-il-collegamento-digitale-con-il-suo-sistema-contabile)

<!-- anchor: user.invoicing.transfers -->
### Trasferimenti: il collegamento digitale con il Suo sistema contabile

**Destinatari:** Proprietario · Amministratore fatturazione

Tiene i Suoi registri IVA in un altro sistema contabile e deve mostrare come vi sono arrivate le cifre, per esempio per il Making Tax Digital britannico.

**Passaggi**

1. Apra [Contabilità e IVA](https://fdittgen-png.github.io/deskilo/#/money/accounting) e tocchi **Sistemi contabili**.
2. Legga **Trasferimenti**: ogni file consegnato e ogni documento inviato a una connessione nel periodo, ciascuno con lo SHA-256 di ciò che è stato trasmesso.
3. Consegni il **CSV contabile** al Suo commercialista. Il suo `report.json` cita l'elenco dei Trasferimenti dell'anno.

**Da sapere**

- Un collegamento digitale è un file o un invio tramite connessione registrato in **Trasferimenti**. Ribattere le cifre a mano nell'altro sistema non è un collegamento digitale.
- Lo SHA-256 prova che il file ricevuto dall'altro sistema è quello consegnato da DesKilo.
- Un elenco vuoto dice «In questo periodo non è stato consegnato né inviato nulla.»

**Vedi anche:** [Esportazioni contabili](#esportazioni-contabili) · [Dove sono conservate le scritture](#dove-sono-conservate-le-scritture)

<!-- anchor: user.invoicing.accounting-maps -->
### Collegare i vostri record al sistema contabile

**Destinatari:** Proprietario · Amministratore fatturazione

Consegna documenti a Pennylane o a Business Central, e l'altro sistema deve sapere quale dei suoi conti, codici IVA e clienti rappresenta ciascuno dei Suoi record.

**Passaggi**

1. Apra [Contabilità e IVA](https://fdittgen-png.github.io/deskilo/#/money/accounting), tocchi **Sistemi contabili** e poi le corrispondenze della connessione.
2. Tocchi **Aggiungi una corrispondenza** e scelga **Che cosa si associa**: un conto, un codice IVA, un cliente o un articolo.
3. Scelga il record dalla Sua contabilità: il **Ruolo nella contabilità** del Suo piano dei conti, l'**Aliquota IVA** o il **Membro, sede o fornitore**.
4. Indichi il **Codice nel sistema** (o il suo identificativo) usato dall'altro sistema e salvi.

**Da sapere**

- Non digita mai una chiave. L'app la ricava dal record scelto: un record rinominato mantiene il suo collegamento.
- Un'aliquota IVA mantiene il collegamento quando cambia la sua percentuale; un documento viene consegnato con il codice dell'aliquota in vigore alla sua data.
- Un ruolo viene proposto solo se il Suo piano dei conti ha un conto dietro di esso.
- Un collegamento il cui record è stato dismesso, eliminato o mai trovato compare con **Dismesso — da collegare di nuovo**, **Non esiste più — da collegare di nuovo** o **Non collegato a un record — scegline uno**. Resta letto durante le consegne; lo apra e scelga un record per collegarlo di nuovo.

**Vedi anche:** [Trasferimenti: il collegamento digitale con il Suo sistema contabile](#trasferimenti-il-collegamento-digitale-con-il-suo-sistema-contabile)

<!-- anchor: user.invoicing.chart-of-accounts -->
### La contabilità

**Destinatari:** Proprietario · Amministratore fatturazione

Tiene i conti in DesKilo, o li tiene il suo commercialista, e vuole i file dell’anno con ogni documento.

**Passaggi**

1. Apra [Contabilità](https://fdittgen-png.github.io/deskilo/#/money/accounting/chart) in **Cassa e contabilità**, o dalla sua scheda nella pagina **Dati di base**. La pagina mostra quattro passi con il loro stato e si apre al primo da fare. Con più sedi, scelga la sede nella barra.
2. Risponda a **Chi tiene la sua contabilità?**: **Io, qui** o **Il mio commercialista**. Emittente, valuta e inizio dell’anno sono compilati; **Cambia** li mostra. **Io, qui** aggiunge anche i conti proposti.
3. In **Conti**, aggiunga un conto o ne tocchi uno per modificarlo. In **Tipi di scrittura**, tocchi **Cambia** accanto a un tipo, scelga il conto e il giorno da cui vale, e salvi.
4. In **Registri ed esportazione**, tocchi un file. Un file che non si può creare dice perché, con un pulsante verso il passo che risolve il problema.

**Da sapere**

- I conti valgono dall’inizio dell’anno del suo primo documento. Se iniziano più tardi, la pagina conta i documenti esclusi e propone di applicarli da quel giorno. Un periodo chiuso non cambia mai.
- Merci e servizi possono avere conti propri. Quando **Vendita di merci** e **Acquisto di merci per la rivendita** hanno un conto, le righe di fattura che vendono merci e gli acquisti indicati come **Merci per la rivendita** vanno lì; senza un conto restano nei ricavi e nelle rimanenze.
- Nessun registro viene scritto finché i conti non contengono alcun documento dell’anno: la pagina dice quanti ne mancano.
- Quando un tipo di scrittura usa un conto, codice, tipo e registrazioni non cambiano. Un conto senza tipo di scrittura si può eliminare.
- Una modifica vale dal suo giorno e non riscrive nulla di precedente.

<!-- anchor: user.money.accounting.provider-fees -->
### Commissioni dei fornitori di pagamento

**Destinatari:** Proprietario · Amministratore fatturazione

Un fornitore di pagamento trattiene una commissione su ogni pagamento. Lei indica una volta per fornitore come è tassata la commissione, e i libri seguono.

**Passaggi**

1. Apra [Contabilità](https://fdittgen-png.github.io/deskilo/#/money/accounting/chart) e scelga **Commissioni dei fornitori di pagamento**. Un fornitore senza scelta mostra **Da fare**.
2. Tocchi il fornitore e scelga uno dei tre tipi. Il contratto o la fattura del fornitore dice quale.
3. Controlli il giorno in **Vale dal** e salvi. L'app propone il primo giorno con i libri aperti.

**Da sapere**

- **Servizio dall'estero, IVA dovuta da noi**: l'IVA si aggiunge alla commissione, è dovuta e detratta.
- **Con IVA sulla fattura del fornitore**: l'IVA è compresa nella commissione. Il costo è la commissione senza l'IVA.
- **Senza IVA**: l'intera commissione è un costo.
- Un'attività che non addebita IVA registra ogni commissione come costo senza IVA, qualunque sia la scelta. Quando l'attività inizia o smette di addebitare l'IVA, ogni commissione segue la situazione del proprio giorno.
- Finché non sceglie, la commissione vale come servizio dall'estero, e il controllo di un periodo indica il fornitore.
- Una scelta successiva lascia i giorni precedenti come sono. Un giorno dentro o prima di un periodo chiuso è rifiutato. I mesi chiusi o esportati prima che questa scelta esistesse conservano le loro cifre.
- Le commissioni in una valuta diversa da quella dei suoi libri non sono registrate. Il controllo di un periodo indica il fornitore e l'importo.

**Vedi anche:** [Il periodo quadra?](#il-periodo-quadra) · [La contabilità](#la-contabilità)

<!-- anchor: user.invoicing.records-location -->
### Dove sono conservate le scritture

**Destinatari:** Proprietario · Amministratore fatturazione · Operatore

Alcuni paesi stabiliscono dove un'impresa conserva i suoi libri, e vuole sapere che cosa indica l'app per i Suoi.

**Passaggi**

1. Apra [Contabilità](https://fdittgen-png.github.io/deskilo/#/money/accounting/chart) e scelga **Chi tiene i conti**.
2. Legga **Dove sono conservate le scritture**, accanto ai periodi di conservazione.
3. Per un'impresa canadese le cui scritture sono conservate fuori dal Canada, inserisca **Autorizzazione della CRA a conservare le scritture fuori dal Canada** nelle impostazioni dello spazio, sotto **Luogo di conservazione delle scritture**.

**Da sapere**

- L'operatore dell'installazione dichiara **Paese in cui questa installazione conserva i suoi dati**, come lo indica il contratto di hosting. L'app non lo indovina mai. Se non è dichiarato, il riquadro lo dice e non indica alcun luogo.
- Il Canada esige i libri in Canada salvo autorizzazione della CRA; la Germania esige i libri elettronici nell'UE. Il riquadro avvisa quando il paese dichiarato non va bene.
- Un archivio britannico, irlandese, canadese o statunitense contiene le sue tabelle con un `tables/README.txt` che descrive in inglese ogni tabella e colonna, e dice dove sono conservate le scritture.

**La cassa nella contabilità**

- Una giornata di cassa è nella contabilità quando esiste il suo rapporto del giorno: una registrazione con il contante, gli incassi con carta, le vendite, la loro imposta e una differenza nel conteggio. Una cassa senza sessioni non ha un rapporto del giorno: le sue vendite sono registrate quando la giornata è finita. **Una giornata non chiusa non è nella contabilità**; **Il periodo quadra?** la nomina con la sua cassa.
- Una vendita è registrata nel suo giorno, anche se la sessione viene chiusa dopo mezzanotte. Una correzione, e il denaro restituito in altro modo che in contanti dalla cassa, sono registrazioni a parte, nel giorno in cui sono state fatte.
- **I conti.** La cassa ne richiede fino a tre, e solo quando una registrazione li usa: **Cassa**, **Incassi con carta in arrivo** e **Differenze di cassa**. Il piano dei conti proposto indica i numeri su cui le fonti del Suo Paese concordano. Il conto lo sceglie Lei in Italia e in Canada per tutti e tre, in Spagna e nei Paesi Bassi per le carte, in Belgio per le differenze, in Lussemburgo e in Portogallo per le carte e le differenze. Un’esportazione che richiede un conto non scelto lo nomina.
- **Gli incassi con carta** restano sul loro conto finché non è registrato il versamento del fornitore.
- **Una fattura pagata alla cassa** è registrata sulla cassa o sugli incassi con carta, non sulla banca. DATEV senza un libro nell’app fa eccezione: registra una tale fattura sulla banca.
- **Il contante messo o tolto** va sul conto del suo motivo di contante. Lo stabilisca in **Dati anagrafici** › **Motivi di contante**, nel campo **Conto nella contabilità**, con il giorno da cui vale. Va bene ogni conto tranne uno di ricavo: un prelievo del titolare può quindi andare al patrimonio netto. Senza un conto il denaro attende sul conto del denaro in transito; una spesa senza conto è registrata come costo.
- **Il denaro in transito** contiene anche il denaro portato in banca, un acquisto pagato dalla cassa con il suo documento e il contante di una vendita rifiutata. Ognuno ne esce quando è abbinato: il denaro portato in banca con il suo movimento in **Banca**, la fattura con il suo pagamento in **Fatture pagate dalla cassa**. La cassa di una sede che emette le proprie fatture registra i suoi versamenti e il suo cassetto nei libri di quella sede, mentre le fatture dei fornitori stanno nei libri principali: i due importi restano allora sul denaro in transito, uno in ciascun libro. **Il periodo quadra?** nomina ciò che vi resta, con il motivo e l’importo.
- **Nei file.** Sage 50 riceve la giornata come righe di giornale senza codice d’imposta; la dichiarazione IVA di Sage non contiene quindi l’imposta della cassa. Il SAF-T per il Lussemburgo rifiuta un periodo con incassi con carta o una differenza di cassa e dice quale conto non ha posto nell’elenco ufficiale.
- **Tramite una connessione** un pagamento è inviato per intero o per niente. Una fattura pagata in parte in contanti e in parte con carta non è inviata: l’app Le dice di inserirla a mano. Finché il gestore non ha aggiornato la parte server della connessione, le registrazioni della cassa e i pagamenti alla cassa o tramite un fornitore di pagamenti attendono: **Trasferimenti** lo dice per ciascuno, e poi Lei invia di nuovo il periodo.
- **La dichiarazione IVA e la dichiarazione francese delle vendite contengono le vendite alla cassa**, anche quelle di una giornata che nessuno ha chiuso. Quella francese le riporta per giorno, per beni o servizi e per aliquota, con il numero degli scontrini, e il denaro incassato per i servizi. Uno scontrino per un’impresa ferma la dichiarazione e viene nominato: annulli la vendita alla cassa e faccia una fattura al suo posto. La dichiarazione della sales tax degli Stati Uniti non contiene nulla della cassa e lo dice.

**Vedi anche:** [Trasferimenti: il collegamento digitale con il Suo sistema contabile](#trasferimenti-il-collegamento-digitale-con-il-suo-sistema-contabile)

<!-- anchor: user.invoicing.accounting-state -->
### Fermare il nuovo lavoro contabile

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole che i connettori contabili non accettino più nuovo lavoro, per esempio quando cambia commercialista, senza perdere ciò che è già stato inviato.

**Passi**

1. Apra **Sistemi contabili** e legga la scheda **Nuovo lavoro contabile**: indica se i connettori sono **Attivo**, **In manutenzione** o **Ritirato**.
2. Per mettere in pausa, tocchi **Ferma il nuovo lavoro**. Per ammettere di nuovo lavoro, tocchi **Riprendi il nuovo lavoro**.
3. Il proprietario può toccare **Ritira i connettori** dalla manutenzione e **Riapri per la manutenzione** dallo stato ritirato. Entrambi chiedono un **Motivo**.

**Da sapere**

- Finché non viene ammesso nulla di nuovo, può ancora leggere lo storico, revocare una connessione e concludere le consegne già iniziate.
- Il ritiro viene rifiutato finché ci sono consegne in corso; le concluda o le regoli prima.
- La scheda è mostrata solo a chi gestisce i connettori; solo il proprietario vede le azioni di ritiro e riapertura.
- Senza una decisione propria, la scheda segue l'impostazione dei connettori contabili.

**Vedi anche:** [Esportazioni contabili](#esportazioni-contabili)

<!-- anchor: user.invoicing.bi -->
### Analisi aziendale

**Destinatari:** Proprietario · Amministratore fatturazione

Guarda come funziona lo spazio.

**Passaggi**

1. Apra [Analisi aziendale](https://fdittgen-png.github.io/deskilo/#/bi), oppure **Reportistica** nel menu.
2. Scelga la **Durata del periodo** (**Settimana**, **Mese**, **Trimestre**, **Anno**), un confronto e, dove previsto, un raggruppamento.
3. Legga le analisi per area, come **Finanze** (**Fatturato**, **Incassato**) e **Spazi e capacità**.
4. Salvi una vista sotto **Viste**, oppure tocchi **Esporta in PDF**.

<p><img src="images/user-invoicing-bi--week.it.b7eabd466.jpg" width="280"></p>

**Analisi mostrate** sceglie quali analisi mostra la pagina e in che ordine: spunti quelle che vuole e trascini la maniglia di una riga per spostarla (le frecce accanto fanno lo stesso da tastiera). La Sua scelta viene ricordata per Lei in questo spazio, su qualsiasi dispositivo, e si riapre la volta successiva; un indirizzo che nomina analisi, o una vista che apre, prevale per quella visita. **Torna allo standard** la cancella.

**Da sapere**

- Vede solo le analisi che ha il permesso di leggere.
- Incassato sono i pagamenti abbinati alle fatture. Non è un utile: nelle cifre non ci sono costi.
- Ciò che Lei ha venduto alla cassa sta su una riga a parte sotto **Fatturato**, tolte le correzioni, e ciò che la cassa ha incassato sotto **Incassato**. Nessuno dei due è aggiunto alla cifra. Una fattura pagata alla cassa è in **Incassato** e non nella riga.
- Il periodo in corso è parziale; le sue cifre cambiano ancora.
- Sotto una cifra c'è al massimo una riga: quella che ne cambia il significato, per esempio che il periodo non è finito o che qualcosa non è contato.
- **Come si conta**, in fondo alla pagina, apre tutto il resto: prima, una sola volta, ciò che le cifre hanno in comune, poi le note proprie di ogni cifra sotto il suo nome. Il PDF stampa le note con ogni cifra.

**Vedi anche:** [La schermata Fatturazione](#la-schermata-fatturazione)

<!-- anchor: user.invoicing.bi-classes -->
### Le lezioni nell'analisi

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole sapere quanto erano piene le lezioni, che cosa hanno reso e per quanto tempo ha insegnato ogni insegnante.

**Passaggi**

1. Apra [Analisi aziendale](https://fdittgen-png.github.io/deskilo/#/bi) e scelga il periodo. **Settimana** va da lunedì a domenica.
2. Nell'area dello spazio e della capacità, legga **Riempimento delle lezioni**, **Presenze**, **Non si sono presentati**, **Disdette tardive** e **Ancora in attesa all’inizio**.
3. Nell'area delle finanze, legga **Importi in fattura per i corsi**, **Incassato per i corsi** e **Valore dei corsi**.
4. Tocchi una cifra, o **Mostra le righe dietro**, per vedere le lezioni, i documenti, i pagamenti o i posti che la formano. Una riga con la freccia apre la sua lezione. Se ha concordato compensi con insegnanti autonomi, **Compenso della lezione** sta accanto al valore di una lezione; non ne viene detratto.
5. Scelga **Insegnante** in **Raggruppa per** per confrontare gli insegnanti.
6. Sotto **Riempimento delle lezioni**, tocchi **Ore tenute per insegnante** per le ore di ogni insegnante nel periodo.

<p><img src="images/user-invoicing-bi-classes--rows.it.b7eabd466.jpg" width="280"></p>

**Da sapere**

- **Valore dei corsi** è quanto erano costati i posti usati. Non è un secondo incasso e nessun costo ne è tolto.
- Un insegnante pagato a percentuale vede quanto valeva la lezione.
- I dati di pochi clienti non sono mostrati uno per uno.
- Le ore vanno dall'inizio alla fine di ogni lezione tenuta. Una lezione con due insegnanti conta per intero per entrambi; gli appuntamenti non sono contati. I nomi sono in ordine alfabetico.
- Gli importi richiedono il diritto di vedere le finanze; gli insegnanti e le loro ore, quello di vedere i dati personali.
- Un file contiene le cifre del periodo con le loro note: **Esporta in PDF** per la pagina, e un report salvato anche come **CSV (dati)** o **Cartella di lavoro (XLSX)**. Le righe dietro una cifra e le ore per insegnante si leggono sulla pagina e non sono in nessun file. Una settimana non si può esportare.

**Vedi anche:** [Analisi aziendale](#analisi-aziendale)

<!-- anchor: user.invoicing.bi-costs -->
### Costi, scadenze e costi condivisi nell'analisi

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole il lato acquisti dell'analisi: ciò che lo spazio ha speso, deve ancora e prevede ancora di pagare, e come i costi condivisi ricadono su ogni risorsa.

**Passaggi**

1. Apra [Analisi aziendale](https://fdittgen-png.github.io/deskilo/#/bi) e scelga i mesi.
2. Legga **Costi operativi (registrati)**, **Fatturato meno costi operativi registrati**, **Ammortamenti contabili (registrati)** e **Attrezzature acquistate (capitalizzate)**.
3. Legga **Pagato (registrato)**, **Ancora da fatturare (contratti)** e **Previsto da pagare (dovuto + contratti)** per la cassa.
4. Legga **Costi condivisi per risorsa**, e tocchi **Regole di ripartizione** per dire come una categoria di acquisto si ripartisce su piani e uffici.
5. In una regola, scelga la **Categoria di acquisto** (o **Una riga di acquisto**), i **Pesi (numeri interi; vuoto o 0: nessuna quota)**, la **Base (perché questi pesi)** e **In vigore dal**, poi salvi. **Ferma la regola** la termina da questo mese.

**Da sapere**

- Una regola può indicare un'intera **sede**, non solo un piano, una sala, un tavolo o un posto. La quota della sede va alle sue sale in parti uguali, al centesimo; una sala che ha anche un proprio peso riceve entrambe. Un piano che non indica alcuna sede conta per la sede predefinita. Per dividere diversamente l'affitto di un edificio, per esempio in base alla superficie, tolga la sede dalla regola e dia un peso a ogni sala.
- Una sede senza sale tiene la sua quota. Nelle righe dietro gli importi si trova sotto la sede, con la regola che l'ha lasciata lì. Le sale di una sede sono quelle della pianta di oggi, anche per i mesi passati.
- Le cifre dicono che cosa contano. **Fatturato meno costi operativi registrati** non è un utile: non contiene ammortamenti né stipendi, e delle spese bancarie solo quelle registrate. **Pagato (registrato)** sono pagamenti registrati, non un saldo bancario riconciliato. Sotto, la scheda dice quanto ne ha confermato la banca: la parte di quei pagamenti che le righe bancarie importate riportano, contata nel mese in cui ogni pagamento è stato dichiarato, anche se la banca l'ha registrato più tardi. Un pagamento tornato indietro non è confermato.
- Gli ammortamenti sono noti solo se i valori contabili confermati dal Suo commercialista coprono esattamente i mesi scelti; altrimenti sono sconosciuti, mai 0.
- Un costo che nessuna regola ripartisce resta non attribuito, mai diviso in parti uguali. La ripartizione è un'analisi: nessun membro viene fatturato e nessun documento cambia.
- Ogni riga di costo è ripartita una sola volta: un trimestre è quindi, al centesimo, la somma dei suoi mesi. Una riga d'acquisto che indica la sua scrivania, il suo ufficio o il suo piano conta lì prima di ogni regola di categoria; una che indica solo la sua sede e che nessuna regola ripartisce conta sulla sede. **Righe dietro gli importi** apre, per ogni risorsa e ogni sede, le righe di costo che formano il suo importo, con la regola e la revisione che hanno ripartito ciascuna.
- Le regole di ripartizione richiedono **Gestire tariffe e regole di fatturazione**.

**Vedi anche:** [Analisi aziendale](#analisi-aziendale) · [Il registro delle attrezzature](#il-registro-delle-attrezzature)

<!-- anchor: user.advanced.overview -->
## Avanzate

**Destinatari:** Proprietario · Operatore

Ciò che sta attorno al lavoro di ogni giorno: il lato di prova di uno spazio e quello reale, gli assistenti, il registratore di attività e le sue visite guidate, la demo, le app su ogni dispositivo e che cosa fare quando qualcosa non funziona.

In questo capitolo:
- [Uno spazio ha due lati](#uno-spazio-ha-due-lati) · [Entrare in un lato](#entrare-nel-lato-reale-o-in-quello-di-prova) · [Uno spazio di prova](#a-che-cosa-serve-uno-spazio-di-prova) · [Chi può distribuire](#chi-può-distribuire-ed-entrare-nel-lato-reale) · [Distribuire tra i lati](#distribuire-tra-i-due-lati) · [Situazione dello spazio e archivio dell'esercizio](#situazione-dello-spazio-e-archivio-dellesercizio)
- [Il Suo server](#gestire-il-proprio-server) · [Quando un'installazione richiede un'app più recente](#quando-uninstallazione-richiede-unapp-più-recente) · [Pubblicare una nuova versione](#pubblicare-una-nuova-versione-prima-il-server)
- [Assistenti](#assistenti-che-cosa-sono) · [Collegare un assistente](#collegare-un-assistente) · [Approvazioni](#approvazioni-e-conferme-per-gli-assistenti) · [Che cosa possono fare gli assistenti](#che-cosa-possono-fare-gli-assistenti-in-uno-spazio) · [Segnalazioni di errore](#segnalazioni-di-errore)
- [Il registratore di attività](#il-registratore-di-attività-e-le-visite-guidate) · [Registrare un'attività](#registrare-unattività) · [Rivedere una registrazione](#rivedere-modificare-ed-esportare-una-registrazione) · [Creare una guida](#creare-una-guida-da-una-registrazione) · [Seguire una guida](#seguire-una-guida) · [Il menu circolare](#il-menu-circolare) · [Modificare una guida](#modificare-o-riparare-una-guida) · [Riservatezza delle registrazioni](#che-cosa-conserva-una-registrazione)
- [Lo spazio dimostrativo](#lo-spazio-dimostrativo) · [Modalità ripresa](#modalità-ripresa)
- [Piattaforme](#deskilo-sui-suoi-dispositivi) · [Dettagli per l'assistenza](#dettagli-per-lassistenza) · [Quando qualcosa non funziona](#quando-qualcosa-non-funziona)
- [Le parole dell'app](#le-parole-dellapp) · [Accessibilità e tastiera](#accessibilità-e-tastiera) · [Altro aiuto](#dove-trovare-altro-aiuto)

<!-- anchor: user.advanced.environments -->
### Uno spazio ha due lati

**Destinatari:** Proprietario

Vuole un posto dove provare senza toccare le prenotazioni e le fatture reali. Uno spazio può essere una coppia: un lato di prova e un lato reale, con lo stesso nome.

<p><img src="images/user-advanced-environments.it.bee5c9eb1.jpg" width="280"></p>

**Passaggi**

1. Quando crea uno spazio, lasci spuntato **Crea la coppia prova e reale**. Entrambi i lati Le appartengono fin dal primo secondo.
2. Ha già uno spazio isolato? Apra [Impostazioni](https://fdittgen-png.github.io/deskilo/#/settings), vada a **Governance** e tocchi **Crea il suo gemello**. La configurazione viene copiata una sola volta.
3. Da quel momento i due lati sono indipendenti. Solo una distribuzione sposta qualcosa dall'uno all'altro.

**Da sapere**

- Il lato di prova si chiama **Prova — per esercitarsi**. Il lato reale è **Reale — le fatture sono dovute**.
- Ogni documento stampato sul lato di prova porta una filigrana, così non può essere scambiato per uno reale.
- **Crea il suo gemello** compare solo quando la funzione **Coppie di ambienti** è attiva, e solo per il proprietario. Il rilascio tra i due lati spetta a chi ha i permessi di rilascio.
- Membri, prenotazioni, fatture e pagamenti non vengono mai copiati tra i lati.

**Vedi anche:** [Entrare in un lato](#entrare-nel-lato-reale-o-in-quello-di-prova) · [Uno spazio di prova](#a-che-cosa-serve-uno-spazio-di-prova)

<!-- anchor: user.advanced.enter-environment -->
### Entrare nel lato reale o in quello di prova

**Destinatari:** Tutti

Vuole aprire uno spazio dal lato che Le serve. Il Suo account vede entrambi i lati di una coppia, ciascuno con il proprio pulsante.

**Passaggi**

1. Apra [I miei posti](https://fdittgen-png.github.io/deskilo/#/me/spaces) e trovi l'attività.
2. Tocchi **Apri** per il lato reale, oppure **Apri l'attività di prova** per il lato su cui esercitarsi.
3. Oppure apra [Profili](https://fdittgen-png.github.io/deskilo/#/profiles): la coppia è una sola scheda. La tocchi, poi **Scegli un ambiente** tra **Prova** e **Reale**.

**Da sapere**

- Un lato in cui non può entrare è in grigio e non fa nulla.
- Chi è membro del lato reale è sempre membro anche del lato di prova.
- Le prenotazioni e le fatture del lato di prova servono per esercitarsi. **Io** segnala ogni attività con dati di prova e non conta mai le sue fatture in ciò che Lei deve.

**Vedi anche:** [Chi può distribuire](#chi-può-distribuire-ed-entrare-nel-lato-reale)

<!-- anchor: user.advanced.test-space -->
### A che cosa serve uno spazio di prova

**Destinatari:** Proprietario

Sta per cambiare prezzi, regole o la piantina e vuole vedere prima l'effetto. Lo faccia sullo spazio di prova.

**Passaggi**

1. Entri nel lato di prova con **Apri l'attività di prova**, in [I miei posti](https://fdittgen-png.github.io/deskilo/#/me/spaces).
2. Configuri, importi un file dello spazio, inviti un collega, emetta una fattura di prova, sposti i posti, stampi.
3. Quando tutto è a posto, [lo distribuisca sul lato reale](#distribuire-tra-i-due-lati).

**Da sapere**

- L'interruttore **Tipo di spazio** in [Impostazioni](https://fdittgen-png.github.io/deskilo/#/settings) (sotto **Governance**) indica di che tipo è uno spazio. Lo vedono solo i proprietari.
- Dichiarare reale uno spazio fa comparire **Dichiarare reale questo spazio?** — il banner scompare e i documenti perdono la filigrana. Le fatture già emesse conservano la filigrana che avevano.
- Lo dichiari reale solo quando le fatture che escono dallo spazio sono davvero dovute.
- **Decidere come seconda persona (lato di prova)**: su un lato di prova che non è mai stato reale, il suo proprietario prende le decisioni che attendono una seconda persona: una richiesta, una fattura fornitore, un pagamento, un credito, una nota di credito. La pagina dice chi deciderebbe sul lato reale, e la cronologia riporta che si è deciso da soli sul lato di prova. Uno spazio che è stato reale continua a chiedere alla sua seconda persona, anche dopo il passaggio a prova.
- Una fattura, un sollecito o un ordine d'acquisto che Lei invia per e-mail dal lato di prova arriva a Lei, mai al cliente o al fornitore. Il suo oggetto comincia con [Test], e la pagina lo dice prima dell'invio. Una notifica dal lato di prova dice all'inizio che è una prova.
- Sotto l'interruttore **Tipo di spazio**, il lato di prova di una coppia dice che cosa contiene. **Mostrare qui nomi inventati** sostituisce sullo schermo nomi, indirizzi e foto con altri inventati, solo su questo lato; nulla di ciò che è salvato cambia.
- Quando invita qualcuno, può scegliere se raggiunge anche lo spazio reale: **Dare anche accesso allo spazio reale**. In ogni caso la persona entra nello spazio di prova.

**Vedi anche:** [Uno spazio ha due lati](#uno-spazio-ha-due-lati)

<!-- anchor: user.advanced.deploy-permissions -->
### Chi può distribuire ed entrare nel lato reale

**Destinatari:** Proprietario · Comproprietario

Decide chi può toccare il lato reale. Lo controllano tre permessi nella matrice dei ruoli.

**Passaggi**

1. Apra [Ruoli](https://fdittgen-png.github.io/deskilo/#/roles).
2. Trovi **Entrare nello spazio reale**, **Distribuire nel lato di prova** e **Distribuire nel lato reale**.
3. Attivi ciascuno per i ruoli che ne hanno bisogno.

**Da sapere**

- Proprietari e comproprietari li hanno tutti e tre. Gli amministratori hanno **Distribuire nel lato di prova** ed **Entrare nello spazio reale**. I membri non ne hanno nessuno finché Lei non glielo concede.
- Chi può distribuire nel lato reale può sempre distribuire nel lato di prova.
- Un ruolo entra nel lato reale solo finché possiede **Entrare nello spazio reale**: altrimenti un invito o un'adesione al lato reale viene rifiutato e l'app ne spiega il motivo.

**Vedi anche:** [La matrice dei ruoli](#la-matrice-dei-ruoli) · [Distribuire tra i lati](#distribuire-tra-i-due-lati)

<!-- anchor: user.advanced.deploy -->
### Distribuire tra i due lati

**Destinatari:** Proprietario · Comproprietario · Amministratore

Ha messo a punto la configurazione su un lato e vuole che l'altro la riceva.

**Passaggi**

1. Si posizioni sul lato che vuole scrivere e apra [Impostazioni](https://fdittgen-png.github.io/deskilo/#/settings) → **Governance** → [Distribuzione](https://fdittgen-png.github.io/deskilo/#/deployment).
2. Spunti ciò che deve viaggiare. Le entità sono raggruppate in **Configurazione**, **Dati anagrafici** e **Report**; ciò che un'entità **richiede** viene spuntato insieme a essa.
3. Tocchi **Tira da Reale…** (dal lato di prova) o **Tira da Prova…** (dal lato reale).
4. Legga l'anteprima: **Cosa cambia sul lato reale**, oppure sul lato di prova. Quando i due lati coincidono, riporta **Nessuna modifica**.
5. Confermi. La domanda indica il lato che viene scritto: **Distribuire in questa attività di prova?** oppure **Distribuire in questa attività reale?**

**Da sapere**

- Una distribuzione va sempre nel lato su cui si trova. Nulla può essere spinto per errore sull'altro lato.
- L'anteprima nomina ogni riga che non arriva, con il motivo; dopo la distribuzione si legge di nuovo la stessa cosa.
- Ogni distribuzione finisce nel **Giornale**. **Torna indietro** sull'ultima ripristina ciò che il lato conteneva prima.
- Le piantine vengono unite: ciò che c'è solo su questo lato viene conservato, perché un posto può avere una prenotazione. I tag dei badge non viaggiano mai.
- Membri, prenotazioni, fatture, pagamenti, eventi e credenziali non viaggiano mai.
- La voce compare solo quando la funzione **Distribuzioni** è attiva, lo spazio ha un gemello e Lei possiede un permesso di distribuzione.

**Vedi anche:** [Chi può distribuire](#chi-può-distribuire-ed-entrare-nel-lato-reale)

<!-- anchor: user.advanced.status-archive -->
### Situazione dello spazio e archivio dell'esercizio

**Destinatari:** Proprietario · Amministratore · Amministratore fatturazione

Vuole un colpo d'occhio su ciò che lo spazio ha fatturato e incassato, e un file completo dell'anno per i Suoi archivi.

**Passaggi**

1. Apra [Situazione dello spazio](https://fdittgen-png.github.io/deskilo/#/money/status). Scelga i mesi in **Dal** e **Al**.
2. Legga **Fatturato**, **Note di credito**, **Pagamenti abbinati**, **Pagamenti ricevuti**, **Spese rimborsate**, **Spese ripartite** e **Crediti concessi**; **Netto** li riassume. Tocchi la stampante per **Stampa la situazione**.
3. Per il file annuale, scelga **Archivio dell'esercizio (zip)** nelle esportazioni delle fatture.

**Da sapere**

- **Netto** non è né un utile né un saldo bancario. I pagamenti abbinati e quelli ricevuti si sovrappongono, quindi non li sommi.
- La situazione compare quando la funzione **Situazione dello spazio** è attiva.
- Uno spazio di prova produce file contrassegnati DEV: non sono la contabilità reale.

**Vedi anche:** [Report dello spazio](#report-dello-spazio)

<!-- anchor: user.advanced.own-server -->
### Gestire il proprio server

**Destinatari:** Operatore · Proprietario

Vuole i dati della Sua comunità su un server che controlla, oppure appartiene a un'organizzazione che ne gestisce uno.

**Passaggi**

1. Legga come si configura un server in [Come gestire il proprio](#come-gestire-il-proprio).
2. Su ogni dispositivo, indirizzi l'app verso di esso: [Il Suo server](#il-suo-server).
3. Controlli [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account) → **Server collegati**: elenca i server usati da questo account.

**Da sapere**

- L'app punta a un solo server per l'accesso; **Questo dispositivo usa** indica quale. Gli altri server a cui appartiene compaiono sotto **Server collegati**.
- Un invito viene verificato solo sul proprio server, quindi si unisca a uno spazio mentre l'app punta al server che lo ha emesso.
- Un operatore può attivare gli assistenti per l'intera installazione — veda [Approvazioni](#approvazioni-e-conferme-per-gli-assistenti).

**Vedi anche:** [Il Suo server](#il-suo-server)

<!-- anchor: user.advanced.app-floor -->
### Quando un'installazione richiede un'app più recente

**Destinatari:** Operatore · Proprietario

Un'installazione può stabilire che con essa si usi solo un'app più recente. Vuole sapere quando è giustificato e che cosa vedranno i Suoi tester e i membri.

**Passaggi**

1. Alzi la soglia solo quando un'app vecchia sarebbe sbagliata e non soltanto incompleta: una correzione di sicurezza o un cambio di significato dei dati salvati. Una funzione mancante non è un motivo.
2. La alzi in una modifica a sé e solo dopo che l'app più recente è disponibile per tutti i tester e i membri per il periodo di supporto. I tester dell'installazione di riferimento sono bloccati non appena la soglia viene alzata.
3. Dica prima alle persone quale app installare e dove: lo store da cui l'hanno installata, la pagina delle versioni o ricaricando l'app web.
4. Poi apra l'app su un dispositivo più vecchio e verifichi che compaia **Questa app deve essere aggiornata**.

**Da sapere**

- Un'app sotto la soglia vede una sola schermata, **Questa app deve essere aggiornata**, con come aggiornare sulla sua piattaforma, **Controlla di nuovo**, **Impostazioni del server** ed **Esci**. Guida, privacy e demo restano aperte.
- La soglia appartiene a una sola installazione: la stessa app continua a funzionare su tutte le altre installazioni della persona. Quando solo l'installazione di un'azienda rifiuta l'app, solo quell'azienda mostra la schermata, che offre allora anche **Torna a Io**; le Sue altre aziende restano aperte.
- Se la soglia non si può leggere, l'app non è bloccata. Un rifiuto già letto resta finché una risposta più recente lo toglie, e l'app chiede di nuovo al rientro.
- La soglia è una cortesia per le app che la conoscono, non un lucchetto: le regole su denaro e permessi le decide il server, qualunque sia l'app.

**Vedi anche:** [Gestire il proprio server](#gestire-il-proprio-server) · [Piattaforme](#deskilo-sui-suoi-dispositivi)

<!-- anchor: user.advanced.releases -->
### Pubblicare una nuova versione: prima il server

**Destinatari:** Operatore

Lei gestisce un'installazione e sta arrivando una nuova versione dell'app. Il server viene sempre aggiornato prima dell'app, e un'app precedente non viene mai esclusa senza preavviso.

**Passaggi**

1. Aggiorni prima il server: applichi le sue nuove migrazioni, poi le sue funzioni. Per i membri non cambia nulla: un'app già installata continua a funzionare, perché il server aggiunge soltanto.
2. Pubblichi l'app. Prima di ogni caricamento, il treno di rilascio legge l'installazione a cui consegna e si ferma, indicando le migrazioni mancanti, quando l'installazione è indietro, rifiuta la nuova app o non può essere letta. Una volta pubblicata l'app, la versione del server vi risulta *Aggiornato*, e un'app precedente indica *Il server è più recente di questa app: aggiorni l'app appena possibile*.
3. Registri il giorno in cui la nuova app è disponibile su ogni canale: [Profili](https://fdittgen-png.github.io/deskilo/#/profiles) → **Tutti gli spazi (operatore della piattaforma)** → **Disponibilità delle app** → **Aggiungi un'attestazione**, un'attestazione per canale, con la sua prova. I canali contati sono quelli promessi in **Impostazioni della piattaforma (valori predefiniti)** → **Tecnica**.
4. Legga l'innalzamento più vicino in **Disponibilità delle app**: il giorno in cui l'app è diventata disponibile sull'ultimo canale promesso, più il **Periodo di supporto delle app precedenti**. Finché un canale promesso non ha un'attestazione, il numero indica *Non ancora dovuto* con i canali mancanti.
5. Da quel giorno alzi l'app più vecchia accettata dall'installazione, in una migrazione a sé che chiama per prima `public.app_floor_raise_check(<numero>)`. Prima di quel giorno, o finché un canale promesso non ha un'attestazione, la migrazione viene rifiutata (DKY01) e nulla di essa viene applicato. Un'app sotto la nuova soglia mostra **Questa app deve essere aggiornata** con il modo di aggiornarla sulla sua piattaforma; nulla di ciò che il membro ha inserito va perso.

**Da sapere**

- Un'app più recente del suo server indica *Serve un aggiornamento: questa app richiede lo schema …*. È il caso che l'ordine «prima il server» evita.
- Per annullare un innalzamento, riabbassi l'app più vecchia accettata, o tolga il limite, in una nuova migrazione: un'app bloccata torna a funzionare al prossimo avvio o al ritorno in primo piano.
- Il treno di rilascio legge soltanto l'installazione: non applica alcuna migrazione e non cambia chi può pubblicare.
- Non alzi mai l'app più vecchia accettata nella migrazione che per prima richiede la nuova app: i tester di quell'installazione resterebbero bloccati appena viene applicata.

**Vedi anche:** [Gestire il proprio server](#gestire-il-proprio-server) · [Disponibilità delle app](#disponibilità-delle-app)

<!-- anchor: user.advanced.app-availability -->
### Disponibilità delle app

**Destinatari:** Operatore

Lei gestisce l'installazione e registra da quando ogni app è disponibile su ogni canale su cui la promette. Il giorno in cui l'app più vecchia accettata può essere alzata si conta da queste attestazioni.

<!-- image: user-advanced-app-availability -->

**Passaggi**

1. Apra [Profili](https://fdittgen-png.github.io/deskilo/#/profiles) → **Tutti gli spazi (operatore della piattaforma)** → **Disponibilità delle app**. In alto compaiono i canali promessi e il periodo di supporto.
2. Quando un'app è disponibile su un canale, tocchi **Aggiungi un'attestazione** e inserisca il suo **Numero di compatibilità**, il **Canale**, **Disponibile dal** (al più tardi oggi, contato in UTC) e la **Prova**: una scheda dello store, una pagina di rilascio o un commit servito.
3. Sotto ogni numero di compatibilità, dal più recente, legga le sue attestazioni e, o *Innalzamento della soglia al più presto* con la sua data, o *Non ancora dovuto* con i canali promessi che non hanno un'attestazione di quel numero o di uno più recente.
4. Per rettificare un'attestazione, tocchi **Correggi** su di essa: lo stesso modulo, con il suo numero e il suo canale, registra una nuova attestazione che indica quella che corregge.

**Da sapere**

- Solo il proprietario della piattaforma legge e registra le attestazioni.
- L'innalzamento più vicino è il giorno in cui un'app di quel numero o di uno più recente è diventata disponibile sull'ultimo canale promesso, più il periodo di supporto.
- Un'attestazione non viene mai modificata né eliminata. Tra le attestazioni di uno stesso numero e canale conta il giorno più tardo, quindi una correzione non anticipa mai l'innalzamento.
- I canali promessi sono le impostazioni **Tecnica** in **Impostazioni della piattaforma (valori predefiniti)**. Se nessuno è promesso, nessun giorno viene calcolato e una migrazione che alza la soglia viene sempre rifiutata.

**Vedi anche:** [Pubblicare una nuova versione: prima il server](#pubblicare-una-nuova-versione-prima-il-server)

<!-- anchor: user.advanced.assistants -->
### Assistenti: che cosa sono

**Destinatari:** Tutti

Un assistente di intelligenza artificiale come Claude o ChatGPT può controllare e prenotare per Lei in DesKilo. Agisce a Suo nome, solo negli spazi e per le azioni che approva.

<p><img src="images/user-advanced-assistants-policy.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Assistenti](https://fdittgen-png.github.io/deskilo/#/assistants). **A che punto è qui** elenca ciò che ancora manca: **Accesso con Google**, **Identità per gli assistenti**, **Approvazione del database**, **Offerta dello spazio di lavoro**, **Il suo ruolo**, **Il suo consenso**, **Server**.
2. Scorra l'elenco; ogni riga dice chi compie il passo successivo.

**Da sapere**

- Partecipano più persone: Lei, il proprietario o un amministratore dello spazio, un amministratore del database e l'operatore dell'installazione. Nessuno da solo può aprire tutto.
- Attivare gli assistenti non concede nulla a nessuno di per sé.
- Sotto **Assistenti collegati** vede che cosa è collegato e può **Disconnetti**. **Il suo uso degli assistenti oggi** conta **Richieste**, **Rifiutate**, **Applicate** e **In attesa di convalida**.

**Vedi anche:** [Collegare un assistente](#collegare-un-assistente)

<!-- anchor: user.advanced.assistants-connect -->
### Collegare un assistente

**Destinatari:** Membro · Amministratore · Proprietario

Vuole che il Suo assistente lavori con le Sue prenotazioni e il Suo account.

**Passaggi**

1. Apra [Collegare un assistente](https://fdittgen-png.github.io/deskilo/#/assistants/connect). Sotto **Prima di collegare**, ogni riga dovrebbe riportare **Fatto**.
2. Sotto **Quale assistente usa?**, scelga **Claude**, **Claude Code**, **ChatGPT**, **Cursor**, **VS Code** o **Altro**. Copi **Il suo indirizzo DesKilo per gli assistenti** al suo interno come indicano i passaggi.
3. Acceda quando l'assistente lo chiede, poi scelga questo spazio e che cosa l'assistente può farvi.
4. Tocchi **Prova la connessione** e chieda al Suo assistente: «Con DesKilo, quali sono le mie prenotazioni di questa settimana?»

**Da sapere**

- È l'assistente stesso a chiederLe di approvare lo spazio e ogni tipo di operazione; nulla viene scelto al Suo posto.
- Il collegamento richiede la funzione **Interfaccia MCP** nello spazio. Se è disattivata, la schermata Le indica Assistenti.
- Non funziona? **Prova la connessione** dice che cosa sta ancora aspettando.
- **Disconnetti** rimuove l'assistente da ogni spazio di questo database. Ciò che ha già letto non viene ritirato.
- Se la sua attività offre corsi o appuntamenti, il suo assistente può elencarli, prenotarne uno per lei (o metterla in lista d'attesa), annullare la sua prenotazione ed elencare le sue prenotazioni e i suoi carnet. Agisce solo per lei, con le stesse regole dell'app: un corso non ancora aperto, uno pieno senza lista d'attesa o uno che nulla di ciò che possiede paga viene rifiutato, con il motivo. Se a un corso si partecipa su richiesta, il suo assistente può inviare la sua richiesta, con un breve messaggio se lo desidera, e ritirarla finché è in attesa; solo l'attività la accetta o la rifiuta, mai un assistente.
- Se lei può leggere l'elenco degli iscritti o registrare gli arrivi, il suo assistente può farlo anche per lei: elencare i corsi e gli appuntamenti della sua giornata, vedere chi è iscritto a un corso, registrare l'arrivo di una persona, segnare una persona come assente e aggiungere una persona senza prenotazione. Se lei prenota appuntamenti per i clienti, può cercare uno dei suoi clienti per nome e prenotargli un appuntamento. Chiede gli stessi diritti dell'app e dà gli stessi motivi quando rifiuta. Un nuovo cliente viene creato solo dopo la sua conferma nell'app. Se lei prenota sale, può prenotarne una per lei, per l'attività o per il suo lavoro, dopo la sua conferma nell'app.

**Vedi anche:** [Approvazioni](#approvazioni-e-conferme-per-gli-assistenti)

<!-- anchor: user.advanced.assistants-approve -->
### Approvazioni e conferme per gli assistenti

**Destinatari:** Proprietario · Operatore

Gli assistenti sono approvati a livelli, così una persona non può attivarne uno da sola.

**Passaggi**

1. Il proprietario dello spazio (o chi gestisce le integrazioni) apre [Configurazione degli assistenti](https://fdittgen-png.github.io/deskilo/#/settings/assistant-setup) e la percorre: **Attivi gli assistenti per questo spazio di lavoro**, **Scelga cosa possono fare gli assistenti**.
2. Ogni membro chiede una volta: **Chiedi l'approvazione**. Un amministratore del database decide in [Approvazioni degli assistenti](https://fdittgen-png.github.io/deskilo/#/database/assistant-approvals) con **Approva** o **Rifiuta**.
3. L'operatore dell'installazione apre [Installazione: assistenti](https://fdittgen-png.github.io/deskilo/#/installation/assistants) e tocca **Attiva per tutti gli spazi**. La pagina elenca anche **Amministratori della base** e **Client degli assistenti**, ciascuno **Approvato**, **Bloccato** oppure **In attesa di approvazione**.
4. Quando un assistente invia una richiesta ad alto impatto, Le viene chiesto: **Conferma una richiesta dell'assistente**. **Conferma** gli permette di inviare quella richiesta esatta una sola volta; **Rifiuta** non fa nulla.

**Da sapere**

- Le approvazioni e le modifiche dell'installazione richiedono il Suo secondo fattore.
- L'approvazione scade; la schermata indica i giorni rimanenti e Lei chiede di nuovo.
- Una richiesta confermata segue comunque le regole di convalida dello spazio.
- Senza un altro amministratore del database, l'operatore approva l'accesso, con un motivo, per un massimo di 30 giorni.
- In **Indirizzo del visitatore**, l'operatore indica quale intestazione della richiesta dà l'indirizzo di un visitatore della ricerca di disponibilità: **Dietro Cloudflare**, **Proxy proprio** o **Nessuna**. Il limite per visitatore legge solo quell'intestazione; con **Nessuna** vale solo il tetto di ogni attività.

**Vedi anche:** [Che cosa possono fare gli assistenti](#che-cosa-possono-fare-gli-assistenti-in-uno-spazio)

<!-- anchor: user.advanced.assistants-policy -->
### Che cosa possono fare gli assistenti in uno spazio

**Destinatari:** Proprietario · Amministratore

Decide quali servizi uno spazio offre agli assistenti.

**Passaggi**

1. Apra [Accesso degli assistenti](https://fdittgen-png.github.io/deskilo/#/settings/assistants).
2. Attivi **Offri i servizi per assistenti**.
3. Sotto **Dati su cui un assistente può agire**, scelga **Solo i propri dati** o **Tutto lo spazio**.
4. Spunti le operazioni, per gruppi: **Prenotazioni e conto personali**, **Richieste finanziarie**, **Richieste di iscrizione**, **Convalide**, **Corsi, appuntamenti e clienti**.
5. Tocchi **Salva**.

**Da sapere**

- Le operazioni si leggono come «Vedere i posti liberi», «Prenotare un posto per te», «Registrare il tuo arrivo» o «Annullare le tue prenotazioni non ancora iniziate».
- Gli assistenti ricevono risposte ridotte al minimo. **Dettagli facoltativi** permette di consentirne di più; ogni persona sceglie comunque per sé.
- Gli assistenti già collegati ricevono nuovi servizi solo quando ogni persona approva di nuovo.
- Attivi prima la funzione **Interfaccia MCP** in [Funzionalità](https://fdittgen-png.github.io/deskilo/#/features). È disattivata per impostazione predefinita.
- È riservato a chi possiede il permesso sulle integrazioni; i proprietari lo hanno sempre.

**Vedi anche:** [Un interruttore di funzione](#un-interruttore-di-funzionalità)

<!-- anchor: user.advanced.error-reports -->
### Segnalazioni di errore

**Destinatari:** Operatore

Gestisce l'installazione e vuole vedere che cosa è andato storto nelle app collegate.

<!-- image: user-advanced-error-reports -->

**Passaggi**

1. Apra [Installazione: assistenti](https://fdittgen-png.github.io/deskilo/#/installation/assistants).
2. Tocchi **Segnalazioni di errore**. Le più recenti vengono per prime.
3. Tocchi una segnalazione per leggerne lo stack, oscurato dall'app. **Segnalazioni precedenti** legge le successive.

**Da sapere**

- Una segnalazione ha come titolo il nome che il programma dà alla parte che non ha funzionato; un'app precedente non ne invia, e allora al suo posto c'è il tipo di errore. Sotto ci sono il tipo di errore e il punto dell'app, la versione dell'app, la piattaforma, l'ora e il suo codice. Non contiene mai ciò che una persona ha digitato, un indirizzo e-mail, il nome di una persona o una chiave.
- Solo l'operatore dell'installazione le legge; le aziende dell'installazione non le vedono mai.
- Nelle impostazioni, **Segnalazioni di errore per persona e ora**, **Dimensione massima di una segnalazione di errore** e **Conservare le segnalazioni di errore per** stabiliscono quante ne arrivano, quanto grandi e per quanto tempo. Ogni persona può disattivare le segnalazioni sul proprio dispositivo.

**Vedi anche:** [Inviare le segnalazioni di errore](#inviare-le-segnalazioni-di-errore)

<!-- anchor: user.advanced.diagnostics -->
### Diagnostica

**Destinatari:** Operatore

Gestisce l'installazione e vuole vedere, in un solo posto, cosa è andato storto nelle app e dove va il tempo di ogni modulo.

**Passaggi**

1. Apra **Posti**. Come operatore dell'installazione vede **Diagnostica** accanto a **Crea un'attività**.
2. **Errori** elenca le segnalazioni di errore, prima le più recenti, come in Segnalazioni di errore.
3. **Prestazioni** elenca i moduli aperti nel periodo scelto (l'ultimo giorno, l'ultima settimana o le ultime due), prima i più lenti: quante volte è stato aperto ciascuno, quanto ha impiegato di solito a comparire e quanto le aperture lente.
4. Tocchi un modulo per vedere dove è andato il suo tempo: i dati caricati, le chiamate al server, le attività come un PDF e i fotogrammi lenti, ognuno con il totale, il caso lento e il più lungo, poi le attese più lunghe del modulo.
5. **Aziende** mostra quanto è pieno il server: quante aziende ospita e quante ne accetta, la dimensione del database, le persone con un account e le tabelle più grandi. **Modifica il limite** stabilisce il numero e, con **Accetta nuove aziende**, chiude o apre il server. Serve il suo secondo fattore. Sotto, **Altri server con cui lavora questo server** nomina i server le cui aziende possono collegarsi con quelle di qui: **Aggiungi server** e **Rimuovi server** cambiano l’elenco.
6. **Attività** mostra che cosa fa il server da solo, l'ultima esecuzione di ogni attività e che cosa è bloccato: [Le attività dell'installazione](#le-attività-dellinstallazione).

**Da sapere**

- I tempi arrivano solo dalle aziende che hanno attivato **Tempi dei moduli**, e solo dalle persone il cui interruttore Privacy consente le segnalazioni di errore.
- Un tempo indica il modulo con lo schema del suo indirizzo e ciò che ha atteso con il suo nome, mai un identificativo, un valore digitato, un indirizzo e-mail o un nome; l'installazione li ripulisce di nuovo prima di conservarli.
- Nelle impostazioni, **Tempi dei moduli per persona e ora**, **Tempo di modulo più breve conservato**, **Conservare i tempi dei moduli** e **Tempi dei moduli per invio** stabiliscono quanti ne arrivano e per quanto tempo.
- Un server accetta 50 aziende finché lei non cambia il numero; un'azienda e la sua copia di prova contano come una. Riceve un avviso all'80 per cento e quando il server è pieno. Un numero più basso o un server chiuso blocca solo le nuove aziende: quelle presenti continuano.

**Vedi anche:** [Segnalazioni di errore](#segnalazioni-di-errore)

<!-- anchor: user.advanced.jobs -->
### Le attività dell'installazione

**Destinatari:** Operatore

Il Suo server fa da solo una parte del lavoro, a orari fissi: solleciti di pagamento, fatture da emettere, posti liberi per la lista d'attesa. Vuole vedere che lo faccia e sapere che cosa fare quando non succede.

**Passaggi**

1. Apra **Diagnostica**, poi **Attività**. Quelle che qualcuno deve guardare stanno sotto **Da controllare**, le altre sotto **Niente da fare**. Ognuna dice che cosa fa, quando è partita l'ultima volta e, se tiene il conto, quanto ha fatto.
2. Cerchi in questa tabella che cosa dice l'attività:

| Che cosa dice | Che cosa significa | Che cosa fare |
|---|---|---|
| **Questo server non fa nulla da solo** | Il database non ha un pianificatore, la parte che avvia le attività alla loro ora. Si chiama pg_cron. | Lo attivi (passaggio 3), poi inserisca le attività (passaggio 4). |
| **Non pianificata** | Il pianificatore non conosce questa attività, per esempio perché è stato attivato dopo l'installazione del server. | Inserisca le attività mancanti (passaggio 4). |
| **Disattivata nel pianificatore** | Qualcuno ha messo in pausa l'attività. | La riattivi (passaggio 5), a meno che sia voluto. |
| **In ritardo** | Per il doppio dell'intervallo previsto non è iniziata nessuna esecuzione. | Una sola attività: forse un'esecuzione lunga è ancora in corso, guardi di nuovo un'ora dopo. Più attività: il pianificatore è fermo, riavvii il database nel suo pannello. |
| **è fallita e ha annullato tutto** | L'ultima esecuzione si è interrotta e non è rimasto nulla di ciò che aveva iniziato. | L'esecuzione successiva riprova. Se fallisce anche quella, legga il registro del database all'ora indicata (pannello di Supabase, Logs, Postgres): lì c'è l'errore completo. |
| **bloccato** o **bloccati** | L'attività ha fatto tutto il resto. Riprova questi elementi a ogni esecuzione. | Tocchi l'attività: ogni elemento mostra il tipo, il motivo e un identificativo da copiare. Dica all'azienda che cosa va corretto. Se il motivo rimanda al registro, guardi lì all'ora dell'ultima esecuzione. |
| **Non configurata su questo server** | L'attività chiama una funzione del Suo server, e ne manca l'indirizzo o il segreto. Non è un errore finché nessuno la usa. | Per usarla, segua [i passaggi per gli operatori](https://github.com/fdittgen-png/deskilo/blob/master/docs/guides/OPERATIONS.md#the-jobs-of-the-installation) (in inglese). |

3. Per attivare il pianificatore: pannello di Supabase, Database, Extensions, pg_cron. Ogni progetto Supabase lo ha. Su un server Postgres proprio, pg_cron deve prima essere installato e avviarsi con il server. Le esecuzioni successive fanno allora ciò che è dovuto: partono i solleciti e le fatture in attesa.
4. Per inserire le attività mancanti, esegua questo nell'editor SQL. Le attività già presenti restano come sono: `select cron.schedule(j.job, j.schedule, j.command) from public.scheduled_jobs() j where not exists (select 1 from cron.job c where c.jobname = j.job);`
5. Per riattivare le attività in pausa, esegua questo nell'editor SQL: `select cron.alter_job(jobid, active := true) from cron.job where jobname like 'deskilo-%' and not active;`

**Da sapere**

- La pagina non nomina nessuna azienda e nessuna persona, solo identificativi. Il server la rifiuta a tutti tranne che al suo operatore.
- Senza pianificatore, una parte del lavoro si fa quando qualcuno apre Finanze; l'attività dice allora **Si fa quando qualcuno apre Finanze**. Le altre aspettano.
- **file trovati, nulla rimosso** non è un errore: la pulizia segnala soltanto i file che non appartengono a nessuna fattura.
- Un'attività con un nome tecnico invece di una frase viene da un server più recente della Sua app. Aggiorni l'app.
- Il controllo del server segnala le stesse cose: **Avvia il controllo di sicurezza** nell'app, oppure `dart run tool/instance.dart doctor` in un terminale.

**Vedi anche:** [Diagnostica](#diagnostica) · [Chi fa che cosa](Guida-di-avvio#chi-fa-che-cosa)

<!-- anchor: user.advanced.recorder -->
### Il registratore di attività e le visite guidate

**Destinatari:** Tutti

Vuole mostrare a qualcuno come si svolge un'attività, o che La si guidi. Registri l'attività una volta, la trasformi in una guida e la segua passo dopo passo sull'app reale.

<p><img src="images/user-advanced-wizard.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra l'[Assistente attività](https://fdittgen-png.github.io/deskilo/#/task-wizard): nel menu su uno schermo largo, oppure sotto **Aiuto** in [Privacy e account](https://fdittgen-png.github.io/deskilo/#/me/account).
2. **Guide** contiene le Sue guide e quelle fornite con l'app, come **Prenota un posto**.
3. **Registrazioni** elenca le attività che ha registrato e **Registra un'attività** ne avvia una nuova.
4. **Strumenti** apre un file di attività senza account.

**Da sapere**

- Tutto resta sul Suo dispositivo finché non lo esporta.
- Il registratore di attività è una funzione (**Registratore di attività**). Quando è disattivata, l'assistente di attività non compare nei menu.
- Deve aver effettuato l'accesso per registrare o seguire una guida.

**Vedi anche:** [Registrare un'attività](#registrare-unattività) · [Seguire una guida](#seguire-una-guida)

<!-- anchor: user.advanced.recorder-record -->
### Registrare un'attività

**Destinatari:** Tutti

Vuole catturare ciò che fa, perché diventi un documento o una guida.

<p><img src="images/user-advanced-record.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Nel [Registratore di attività](https://fdittgen-png.github.io/deskilo/#/task-recorder), legga **Prima di registrare**.
2. Tocchi **Avvia registrazione**.
3. Svolga l'attività come al solito, su qualsiasi schermata dello spazio o di [Io](https://fdittgen-png.github.io/deskilo/#/me).
4. Usi la barra che riporta **Registrazione in corso** per **Pausa**, **Riprendi**, **Aggiungi una nota** o **Ferma**.

**Da sapere**

- Una registrazione dura fino a 500 passaggi o 30 minuti e viene eliminata dal dispositivo dopo 30 giorni. Un file esportato resta dove l'ha salvato. Viene eliminata al successivo avvio dell’app, non mentre guarda l’elenco. Una registrazione illeggibile resta nell’elenco finché non la elimina.
- Ogni passaggio indica la schermata, l'azione e ciò che l'app ha risposto, come **Prenotato** o **Rifiutato**.
- Accesso, pagamento, messaggi e altre schermate protette lasciano soltanto un segnaposto.
- Se passa a un altro account o a un altro spazio, la registrazione termina.
- Si registra anche la pagina di un preventivo, di un ordine, di un articolo o di una fattura. La registrazione dice che era aperto un preventivo, mai quale.

**Vedi anche:** [Riservatezza delle registrazioni](#che-cosa-conserva-una-registrazione)

<!-- anchor: user.advanced.recorder-review -->
### Rivedere, modificare ed esportare una registrazione

**Destinatari:** Tutti

Vuole controllare ciò che è stato catturato prima di condividerlo.

**Passaggi**

1. Nell'[Assistente attività](https://fdittgen-png.github.io/deskilo/#/task-wizard), tocchi una registrazione sotto **Registrazioni**.
2. Legga i passaggi. Tocchi **Escludi dall'esportazione** su ogni passaggio che non vuole; **Reinserisci** lo riporta.
3. Guardi **Cosa conterrà il file**.
4. Scelga **Esporta un file**, **Esporta un pacchetto dell'attività** o **Esporta come documento Word**.

**Da sapere**

- Escludere un passaggio cambia solo l'esportazione. La registrazione sul dispositivo resta invariata.
- Per leggere il file di un'altra persona, usi **Apri un file di attività** nel [Banco di lavoro delle attività](https://fdittgen-png.github.io/deskilo/#/task-workbench). Nulla viene caricato e non serve alcun account.
- Un file danneggiato o creato da una versione più recente viene rifiutato con un messaggio semplice.
- **Elimina da questo dispositivo** rimuove la registrazione; i file esportati non vengono toccati.

**Vedi anche:** [Creare una guida](#creare-una-guida-da-una-registrazione)

<!-- anchor: user.advanced.guide-make -->
### Creare una guida da una registrazione

**Destinatari:** Tutti

Vuole che altri seguano un'attività che ha registrato.

**Passaggi**

1. Nell'[Assistente attività](https://fdittgen-png.github.io/deskilo/#/task-wizard), tocchi **Crea una guida** accanto a una registrazione. Oppure scelga **Aggiungi una guida** → **Da una delle mie registrazioni** o **Da un file o pacchetto di attività**.
2. Controlli la bozza. Ogni passaggio è scritto come lo vedrà il lettore.
3. Le dia un nome sotto **Nome della guida**.
4. Tocchi **Aggiungi alle mie guide**.

**Da sapere**

- La guida resta sul Suo dispositivo sotto **Guide**. Una guida si può modificare o eliminare: **Elimina questa guida** non tocca la sua registrazione.
- Una guida contiene al massimo 100 passi. Se la registrazione ne ha di più, l'app dice quanti sono e Lei sceglie quelli da includere in **Scegliere i passi**. La registrazione li conserva tutti.
- Se qualcosa è stato rifiutato e Lei lo ha ripetuto, la guida lo chiede una volta sola.
- Un passaggio che prenota attende la risposta reale. Nulla viene fatto al posto del lettore.
- **Salva la guida** la scrive in un file che può consegnare.

**Vedi anche:** [Modificare una guida](#modificare-o-riparare-una-guida)

<!-- anchor: user.advanced.guide-play -->
### Seguire una guida

**Destinatari:** Tutti

Vuole essere accompagnato in un'attività sulle schermate reali.

**Passaggi**

1. Nell'[Assistente attività](https://fdittgen-png.github.io/deskilo/#/task-wizard), tocchi **Avvia la guida** accanto a una delle guide.
2. Un pannello mostra Passo 1 di … e che cosa fare, ad esempio «Tocca “Prenota”.» oppure «Compila “…”, poi esci dal campo.»
3. Tocchi **Apri ed evidenzia** per andare alla schermata giusta e vedere il comando segnalato.
4. Esegua il passaggio da sé. La guida se ne accorge e va avanti. Per un passaggio di sola lettura, tocchi **Fatto**.

**Da sapere**

- Usi **Indietro** e **Salta**, e apra **Tutti i passi** per vedere ciascuno come **Da fare**, **In attesa**, **Fatto**, **Preso atto** o **Saltato**.
- Un passaggio facoltativo offre **Salta**; ogni altro **Continua senza questo passo**. Può lavorare in un altro ordine: un passaggio che la guida non ha visto è **Non visto**, e alla fine si legge quanti ne sono stati tralasciati.
- Un passaggio che prenota attende la risposta: **In attesa del risultato…**. Se viene rifiutato, la guida dice che cosa provare; se non è arrivata alcuna risposta, Le chiede di verificare prima di riprovare.
- Un passaggio su un elemento preciso Le chiede di aprirlo, per esempio «Apra il preventivo desiderato.», e il suo pulsante apre l'elenco. Una volta aperto, la guida vi resta.
- Se ha scritto qualcosa senza salvarlo, la guida chiede prima di aprire un'altra pagina.
- **Interrompi la guida** la termina. Nulla viene annullato.
- La guida appartiene allo spazio in cui ha fatto il suo primo passaggio. In un altro si mette in pausa e li nomina entrambi; torni indietro e tocchi **Riprendi**. Si mette in pausa anche quando cambia l'account o quando il registratore di attività viene disattivato.

**Vedi anche:** [Il menu circolare](#il-menu-circolare)

<!-- anchor: user.advanced.guide-circle -->
### Il menu circolare

**Destinatari:** Tutti

Le serve tutto lo schermo per lavorare, ma vuole la guida a portata di mano. La riduca.

**Passaggi**

1. Nel pannello della guida, tocchi **Riduci la guida**. Si restringe in un piccolo cerchio.
2. Tocchi il cerchio per un menu: Mostra la guida (passo … di …), **Apri ed evidenzia**, un pulsante verso la pagina del passaggio, **Fatto**, **Salta**, **Indietro**, **Riprendi** e **Interrompi la guida**.
3. Scelga **Mostra la guida** per riaprire il pannello.

**Da sapere**

- Il menu offre solo ciò che ha senso adesso: **Riprendi** solo in pausa, **Fatto** solo per un passaggio di sola lettura.
- **Chiudi** nel pannello lo nasconde; la guida resta dov'era.
- Apri ed evidenzia porta alla pagina del passaggio e indica il comando; il pulsante della pagina porta soltanto alla pagina.

**Vedi anche:** [Seguire una guida](#seguire-una-guida)

<!-- anchor: user.advanced.guide-edit -->
### Modificare o riparare una guida

**Destinatari:** Tutti

Una guida si legge male, oppure un passaggio rimanda alla pagina sbagliata. La corregga nella bozza.

**Passaggi**

1. Nell'[Assistente attività](https://fdittgen-png.github.io/deskilo/#/task-wizard), tocchi **Modifica** accanto alla Sua guida.
2. Su un passaggio, tocchi **Scrivi il testo** e digiti il Suo testo.
3. Sotto **Destinazione del passaggio**, scelga la pagina a cui il passaggio si riferisce. Tocchi **Apri ed evidenzia** per verificare.
4. Con i pulsanti di un passaggio può spostarlo su o giù, aggiungere una nota sotto, unirlo al passaggio successivo o eliminarlo. In **Se viene rifiutato** scriva che cosa fare in quel caso. **Annulla** ripristina l’ultima modifica.
5. Attivi **Il lettore può saltarlo** per un passaggio facoltativo.
6. Tocchi **Salva le modifiche**.

**Da sapere**

- Uscendo con modifiche viene prima chiesta conferma. Avviare la guida o mostrare un passaggio conserva le modifiche: l'[Assistente attività](https://fdittgen-png.github.io/deskilo/#/task-wizard) le elenca in **Non ancora salvata**. Chiudendo l’app si perdono; le salvi alla fine.
- Un passaggio contrassegnato **Un'istruzione ancora da scrivere** richiede le Sue parole. **Un passaggio che il registratore non sa descrivere** ed **Esegua questo passaggio da sé** li esegue il lettore.
- I passaggi su schermate protette, come il pagamento, chiedono al lettore di eseguirli da solo.
- Non può far attendere a una guida un esito che la sua azione non ha; quella parte è fissa.
- Una guida che nomina passaggi sconosciuti a questa versione si può leggere, non seguire.

**Vedi anche:** [Creare una guida](#creare-una-guida-da-una-registrazione)

<!-- anchor: user.advanced.recorder-privacy -->
### Che cosa conserva una registrazione

**Destinatari:** Tutti

Vuole sapere esattamente che cosa non lascia traccia.

**Passaggi**

1. Apra il [Registratore di attività](https://fdittgen-png.github.io/deskilo/#/task-recorder).
2. Legga **Prima di registrare**.
3. Lasci disattivato **Cattura i valori (per le segnalazioni)**, a meno che uno sviluppatore non lo abbia chiesto.

**Da sapere**

- Normalmente una registrazione non conserva mai ciò che digita, nomi, importi, messaggi, codici o password.
- Con **Cattura i valori** attivo, conserva anche ciò che digita e sceglie, così uno sviluppatore può riprodurre un problema. Password, dati di pagamento, indirizzi e-mail e numeri di telefono non vengono comunque mai conservati. L'esportazione chiede **Questa registrazione contiene valori**.
- Nulla viene caricato: decide Lei che cosa esportare.
- Condivida un file solo con chi può vedere ciò che ha inserito.

**Vedi anche:** [Registrare un'attività](#registrare-unattività)

<!-- anchor: user.advanced.demo -->
### Lo spazio dimostrativo

**Destinatari:** Tutti

Vuole dare un'occhiata prima di impegnarsi. La demo è uno spazio inventato, aperto a chiunque, senza account.

**Passaggi**

1. Nella schermata di accesso, tocchi **Esplora lo spazio dimostrativo**.
2. Legga la breve nota, poi tocchi **Inizia**.
3. Tocchi **Vedi come** nella barra in alto: si aprono i quattro punti di vista, **Proprietario**, **Amministratore**, **Membro** e **Il tablet del chiosco**, con quello attuale segnato. Ne scelga uno per vedere lo stesso spazio attraverso di esso.
4. Tocchi **Reimposta la demo** e confermi per riportarla all'inizio (quello che ha fatto lì va perso), oppure tocchi **Esci dalla demo**.

**Da sapere**

- Tutto è inventato: persone, prenotazioni e conti. Nulla raggiunge uno spazio reale e nulla lascia il Suo dispositivo.
- Un banner riporta **Demo** su ogni schermata.
- Chiudendo l'app la sessione viene dimenticata.
- L'offerta compare solo quando la funzione **Lo spazio dimostrativo** è attiva.

**Vedi anche:** [Modalità ripresa](#modalità-ripresa)

<!-- anchor: user.advanced.filming -->
### Modalità ripresa

**Destinatari:** Proprietario

Deve mostrare il Suo spazio reale — in un video, in un'immagine o in un intervento — senza mostrarne i membri.

**Passaggi**

1. Apra [Funzionalità](https://fdittgen-png.github.io/deskilo/#/features) e cerchi **Modalità ripresa**.
2. La attivi. Un banner riporta **Modalità ripresa — persone inventate** su ogni schermata.
3. Giri. Quando ha finito, la disattivi di nuovo.

**Da sapere**

- Ogni nome, e-mail, numero di telefono, indirizzo e fotografia diventa una persona inventata, la stessa ovunque. La piantina, le prenotazioni e le cifre restano reali.
- Finché è attiva, i moduli di identità rifiutano di salvare, così i dati inventati non possono sovrascrivere quelli reali.
- Non può nascondere ciò che qualcuno ha digitato, come un messaggio o l'etichetta di un posto. Legga la schermata prima di girare.
- Per un'immagine che non deve riguardare questo spazio, usi [la demo](#lo-spazio-dimostrativo).

**Vedi anche:** [Un interruttore di funzione](#un-interruttore-di-funzionalità)

<!-- anchor: user.advanced.platforms -->
### DesKilo sui Suoi dispositivi

**Destinatari:** Tutti

Vuole usare DesKilo dove lavora. Lo stesso account e gli stessi dati La seguono.

**Passaggi**

1. **Android:** si unisca al test chiuso su Google Play.
2. iPhone e iPad: si unisca alla beta tramite TestFlight.
3. **Computer:** un'immagine disco per macOS o un programma di installazione per Windows dalla pagina delle versioni; oppure apra semplicemente l'app web.
4. **Browser:** apra l'indirizzo che il Suo spazio pubblica. Non c'è nulla da installare.

**Da sapere**

- Una scrivania prenotata su un telefono compare un attimo dopo in una scheda del browser.
- L'immagine disco per macOS dalla pagina delle versioni è firmata e notarizzata da Apple; la apra normalmente.
- Il programma di installazione per Windows non è firmato: Windows SmartScreen segnala un editore sconosciuto; scelga Ulteriori informazioni, poi Esegui comunque.
- La lettura del tag di una sedia funziona nei browser Chromium su Android (servono HTTPS e un tocco); le app Android e iPhone leggono i tag direttamente.
- Una build senza servizi Google e senza push dal cloud è preparata per F-Droid; se si può già installare da F-Droid lo indica la [pagina di stato F-Droid](https://github.com/fdittgen-png/deskilo/blob/master/docs/guides/fdroid.md#status). In essa le notifiche sono locali e la posta in arrivo fa fede.
- Gli aggiornamenti arrivano dal canale da cui ha installato: Google Play, TestFlight, la pagina delle versioni oppure ricaricando l'app web.

**Vedi anche:** [Il Suo badge](#il-suo-badge)

<!-- anchor: user.advanced.support -->
### Dettagli per l'assistenza

**Destinatari:** Tutti

Contatta l'assistenza e vuole inviare ciò che li aiuta, senza esporre nulla di privato.

<p><img src="images/user-advanced-support.it.b8fa17aa9.jpg" width="280"></p>

**Passaggi**

1. Apra [Aiuto](https://fdittgen-png.github.io/deskilo/#/help) e tocchi l'icona dell'assistenza (**Dettagli per l’assistenza**).
2. Scelga **Ultima ora** o **Ultime 24 ore**.
3. Tocchi **Prepara anteprima** e legga ciò che contiene: Anteprima: … byte.
4. Tocchi **Salva**, poi invii il file.

**Da sapere**

- Sono inclusi solo conteggi di eventi limitati e verifiche note. Identità, indirizzi di server, credenziali, dati aziendali e log grezzi sono esclusi.
- Un file condiviso non si può revocare.
- Se il contesto è cambiato, la schermata Le chiede di preparare una nuova anteprima.
- Un operatore può eseguire `doctor --support-json` per il lato server.

**Vedi anche:** [Quando qualcosa non funziona](#quando-qualcosa-non-funziona)

<!-- anchor: user.advanced.troubleshooting -->
### Quando qualcosa non funziona

**Destinatari:** Tutti

Qualcosa sembra sbagliato. Provi questi passaggi, in ordine.

**Passaggi**

1. Cerchi un messaggio sulla schermata; la maggior parte dice che cosa fare. «Qualcosa è andato storto. Riprova.» merita un nuovo tentativo.
2. Verifichi di trovarsi sul lato che crede: **Apri** o **Apri l'attività di prova** in [I miei posti](https://fdittgen-png.github.io/deskilo/#/me/spaces).
3. Controlli [Funzionalità](https://fdittgen-png.github.io/deskilo/#/features): una funzione assente dal menu è di solito una funzione disattivata. Solo un proprietario può cambiarla.
4. Controlli il server sotto [Il Suo server](#il-suo-server): **Questo dispositivo usa** lo indica.
5. Prepari i [Dettagli per l'assistenza](#dettagli-per-lassistenza) e li invii.

**Da sapere**

- Ciò che vede dipende dal Suo ruolo: una schermata mancante può essere un permesso. Chieda al Suo proprietario.
- Gli amministratori possono attivare la **Modalità sviluppatore** sotto **Avanzate** in [Impostazioni](https://fdittgen-png.github.io/deskilo/#/settings). Aggiunge una schermata [Sviluppatore](https://fdittgen-png.github.io/deskilo/#/developer) dove **Esporta registro** e **Svuota registro** aiutano l'assistenza. Vale per ogni membro dello spazio.
- Può anche segnalare un bug dalla sezione Informazioni dell'app: **Segnala un bug / suggerisci una funzione**.
- Una guida bloccata su **In attesa del risultato…** significa che non è arrivata alcuna risposta: verifichi il risultato prima di riprovare.

**Vedi anche:** [Dettagli per l'assistenza](#dettagli-per-lassistenza)

<!-- anchor: user.advanced.glossary -->
### Le parole dell'app

**Destinatari:** Tutti

Le parole che incontra più spesso e che cosa significano qui.

| Parola | Che cosa significa |
|---|---|
| **Spazio** (detto anche spazio di coworking) | Un luogo gestito da una comunità: la sua piantina, i membri, le regole e il denaro. Può appartenere a più spazi. |
| **Io** | Il Suo account personale: profilo, messaggi, spazi e impostazioni, in tutti i Suoi spazi. |
| **Piantina** | La pianta da cui prenota, oppure un piano di abbonamento — veda **Membri e piani**. |
| **Piano** | Un piano o una zona della piantina. Un piano può essere prenotato per intero quando la funzione è attiva. |
| **Scrivania** | Un posto prenotabile. Uffici e sale raggruppano scrivanie. |
| **Mezza giornata** | L'unità in cui si contano prenotazioni e abbonamenti. |
| **Convalida** | Una regola che dice che un'azione richiede una o più conferme prima di contare. |
| **Eventi** | Il flusso di ciò che è accaduto, con in cima le decisioni che La attendono. |
| **Chiosco** | Un tablet condiviso all'ingresso dove le persone effettuano il check-in con un badge. |
| **Funzionalità** | Una funzione che il proprietario attiva o disattiva per l'intero spazio. |
| **Ruolo** | Ciò che una persona può fare in uno spazio. I permessi si impostano per ruolo. |
| **Ambiente** | Il lato di prova o il lato reale di uno spazio. |
| **Gemello** | L'altro lato di una coppia. |
| **Distribuzione** | Spostare la configurazione da un lato di una coppia all'altro. |
| **Assistente** | Uno strumento di intelligenza artificiale collegato al Suo account, che agisce solo come Lei consente. |
| **Operatore** | La persona che gestisce l'installazione con cui l'app comunica. |

**Da sapere**

- I proprietari possono cambiare le parole usate da uno spazio sotto **Terminologia**; l'app mostra allora quelle proprie dello spazio.

**Vedi anche:** [Terminologia](#terminologia)

<!-- anchor: user.advanced.accessibility -->
### Accessibilità e tastiera

**Destinatari:** Tutti

Vuole che l'app si adatti al Suo modo di lavorare.

**Passaggi**

1. Scelga un aspetto sotto [Impostazioni](https://fdittgen-png.github.io/deskilo/#/settings): **Tema**, **Lingua**, **Numeri e date**.
2. Per schermate più calme, attivi l'impostazione di movimento ridotto del Suo dispositivo.
3. Su un computer, prema Esc in una procedura guidata per tornare indietro.

**Da sapere**

- L'impostazione di movimento ridotto del dispositivo prevale sempre sulla funzione **Animazioni dell'interfaccia**; anche un proprietario può disattivare quella funzione.
- Uscire da una procedura guidata con modifiche non salvate chiede prima conferma: **Continua a modificare** o **Scarta**.
- I comandi hanno etichette di testo, così uno screen reader li annuncia.
- Sul web e su un computer, una finestra ampia mostra il menu accanto al contenuto.

**Vedi anche:** [Tema](#tema) · [Lingua dell'app](#lingua-dellapp)

<!-- anchor: user.advanced.help -->
### Dove trovare altro aiuto

**Destinatari:** Tutti

È bloccato su un campo o su una schermata.

**Passaggi**

1. Tocchi il **?** accanto a un campo: la guida si apre su quel campo.
2. Apra [Aiuto](https://fdittgen-png.github.io/deskilo/#/help) per l'intera guida; **Indice** porta a un capitolo.
3. I suggerimenti su una schermata si possono chiudere con **Nascondi suggerimento**; **Suggerimento successivo** e **Suggerimento precedente** li sfogliano, **Scopri di più** apre la guida.
4. Per rivedere i suggerimenti nascosti, usi **Mostra di nuovo i suggerimenti di aiuto** nelle Sue impostazioni.

**Da sapere**

- La guida funziona offline, nella Sua lingua.
- Il Suo amministratore può rispondere alle domande sul Suo spazio; i Dettagli per l'assistenza servono quando si tratta dell'app.

**Vedi anche:** [Ripristinare i suggerimenti](#ripristinare-i-suggerimenti) · [Dettagli per l'assistenza](#dettagli-per-lassistenza)
