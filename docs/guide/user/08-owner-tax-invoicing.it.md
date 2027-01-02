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
| Merce venduta a un cliente all’estero, da un’impresa in Francia o in Germania | Fatturata senza IVA quando [tutte le condizioni](help:user.money.goods-abroad) sono soddisfatte | I casi rifiutati, con il Suo commercialista |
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

**Vedi anche:** [Emettere una fattura](help:user.invoicing.new-invoice) · [La piattaforma di fatturazione elettronica](help:user.money.einvoice.overview) · [Esportazioni contabili](help:user.invoicing.accounting-export) · [Regime IVA](help:user.money.vat.regime)

<!-- anchor: user.money.legal.identity -->
### La Sua identità legale

**Destinatari:** Proprietario

Vuole che le Sue fatture La indichino correttamente: chi è, come è registrato e come applica l'IVA.

**Passaggi**

1. Apra [Spazio di lavoro](app:/workspace-settings?section=payments) e tocchi **Identità legale e fatturazione elettronica**, oppure vada direttamente a [Identità legale e fatturazione elettronica](app:/legal-identity).
2. Proceda dall'alto: prima il regime IVA, poi gli identificativi, l'indirizzo e le **Menzioni di fatturazione**.
3. Tocchi **Salva**: il pulsante resta visibile sotto la pagina ed è offerto appena qualcosa cambia. In una finestra ampia, il nome di ogni sezione sta accanto ai suoi campi.

**Da sapere**

- La schermata mostra solo i campi che il Suo regime IVA richiede: il motivo per cui non si applica l'IVA è chiesto solo se non la applica. Cambi il regime e il modulo si adegua.
- La penale di mora, l'indennizzo per il recupero e lo sconto per pagamento anticipato compaiono dove la legge del Suo paese li richiede sulla fattura a un'impresa (la Francia, per esempio).
- Un campo che il Suo regime o paese non usa resta visibile finché contiene un valore: nulla di salvato viene mai nascosto.
- Le fatture già emesse conservano l'identità con cui sono state firmate. Una modifica vale per le successive.
- Solo i proprietari possono aprire questa schermata.

**Vedi anche:** [Regime IVA](help:user.money.vat.regime) · [Tipo di organizzazione](help:user.money.legal.seller-kind) · [Fatturazione elettronica](help:user.money.einvoice.overview)

<!-- anchor: user.money.legal.seller-kind -->
### Tipo di organizzazione

**Destinatari:** Proprietario

Gestisce un'impresa oppure un'associazione senza scopo di lucro, e le Sue fatture devono rispecchiarlo.

<p><img src="images/user-money-legal-seller-kind--f.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Identità legale e fatturazione elettronica](app:/legal-identity) e scorra fino a **Menzioni di fatturazione**.
2. Scelga **Impresa** o **Associazione (non profit)**.
3. Tocchi **Salva**.

**Da sapere**

- Per un'associazione cambiano i testi di esempio (ad esempio una registrazione come RNA invece di un registro delle imprese). Quali clausole di pagamento vengono stampate dipende dal Suo Paese e dalla qualità del cliente, non dal tipo di organizzazione.
- Un'associazione senza attività commerciale è normalmente fuori dal campo di applicazione dell'IVA. La schermata Le segnala se sceglie «esente» per un'associazione; confermi la scelta giusta con il Suo commercialista.

**Vedi anche:** [Qualità del cliente](help:user.money.legal.customer-capacity) · [Regime IVA](help:user.money.vat.regime)

<!-- anchor: user.money.legal.customer-capacity -->
### Qualità del cliente predefinita

**Destinatari:** Proprietario

Ai clienti professionisti e ai privati non spettano le stesse clausole di pagamento. Lei imposta il valore predefinito per lo spazio.

<p><img src="images/user-money-legal-customer-capacity--f.it.jpg" width="280"></p>

**Passaggi**

1. In **Menzioni di fatturazione**, trovi **Qualità del cliente predefinita**.
2. Scelga **Non indicata**, **Professionista** o **Consumatore**.
3. Tocchi **Salva**.

**Da sapere**

- I valori legali predefiniti di penale di mora, indennità di recupero e sconto si applicano solo ai clienti professionisti di uno spazio in Francia; per gli altri Paesi non viene stampato nulla, salvo ciò che ha scritto Lei. Un consumatore non riceve mai l'indennità di recupero.
- La qualità propria di un membro prevale su questo valore predefinito.
- Ogni fattura conserva le clausole con cui è stata emessa.

**Vedi anche:** [Penale di mora](help:user.money.legal.late-penalty) · [Indennità di recupero](help:user.money.legal.recovery)

<!-- anchor: user.money.legal.legal-form -->
### Forma giuridica e capitale

**Destinatari:** Proprietario

Le Sue fatture indicano la forma giuridica della Sua impresa e, se previsto, il suo capitale sociale.

<p><img src="images/user-money-legal-legal-form--f.it.jpg" width="280"></p>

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

**Vedi anche:** [Registro delle imprese](help:user.money.legal.registration)

<!-- anchor: user.money.legal.registration -->
### Registro delle imprese

**Destinatari:** Proprietario

Indica dove è registrata la Sua organizzazione.

<p><img src="images/user-money-legal-registration--f.it.jpg" width="280"></p>

**Passaggi**

1. In **Menzioni di fatturazione**, tocchi **Registro delle imprese**.
2. Digiti la riga di registrazione, ad esempio «RCS Saint-Brieuc 680 357 910». Un'associazione può inserire un numero RNA e, se ne ha uno, un SIRET.
3. Tocchi **Salva**.

**Da sapere**

- Questa riga è una menzione stampata sul documento. L'identificativo di cui ha bisogno la fattura elettronica è il [numero di registrazione](help:user.money.legal.legal-id) o la [partita IVA](help:user.money.vat.number), a seconda del Suo regime.

**Vedi anche:** [Forma giuridica e capitale](help:user.money.legal.legal-form)

<!-- anchor: user.money.legal.payment-terms -->
### Condizioni di pagamento

**Destinatari:** Proprietario

Indica entro quando le fatture sono da pagare.

<p><img src="images/user-money-legal-payment-terms--f.it.jpg" width="280"></p>

**Passaggi**

1. In **Menzioni di fatturazione**, tocchi **Condizioni di pagamento**.
2. Digiti le Sue condizioni, ad esempio «Pagamento entro 30 giorni dalla data della fattura».
3. Tocchi **Salva**.

**Da sapere**

- Lasciato vuoto, le fatture stampano «Pagamento al ricevimento.»
- Un membro può avere condizioni di pagamento proprie; queste vengono stampate sui documenti di quel membro.
- I solleciti non leggono questo testo: contano dalla data della fattura più **Giorni per pagare prima del primo promemoria** nelle regole di sollecito. Le condizioni di pagamento sono solo ciò che il documento stampa. Il primo è previsto il giorno dopo.

**Vedi anche:** [Regole di sollecito](help:user.money.reminders.rules)

<!-- anchor: user.money.legal.late-penalty -->
### Penale di mora

**Destinatari:** Proprietario

Indica la penale per il pagamento in ritardo.

<p><img src="images/user-money-legal-late-penalty--f.it.jpg" width="280"></p>

**Passaggi**

1. In **Menzioni di fatturazione**, tocchi **Penale di mora**.
2. Digiti la Sua clausola, oppure la lasci vuota.
3. Tocchi **Salva**.

**Da sapere**

- Lasciato vuoto, non viene inventato nulla al posto Suo, salvo per uno spazio in Francia che fattura a un cliente professionista: allora viene stampata la dicitura di legge (tre volte il tasso di interesse legale).
- Confermi con il Suo commercialista la clausola che si applica al Suo Paese.

**Vedi anche:** [Qualità del cliente predefinita](help:user.money.legal.customer-capacity)

<!-- anchor: user.money.legal.recovery -->
### Indennità di recupero

**Destinatari:** Proprietario

Indica l'indennità forfettaria per i costi di recupero crediti.

<p><img src="images/user-money-legal-recovery--f.it.jpg" width="280"></p>

**Passaggi**

1. In **Menzioni di fatturazione**, tocchi **Indennità di recupero**.
2. Digiti la Sua clausola, oppure la lasci vuota.
3. Tocchi **Salva**.

**Da sapere**

- Lasciata vuota, l'indennità forfettaria di 40 € viene stampata solo sulle fatture di uno spazio in Francia a un cliente professionista.
- Un consumatore non riceve mai questa menzione.

**Vedi anche:** [Qualità del cliente predefinita](help:user.money.legal.customer-capacity)

<!-- anchor: user.money.legal.escompte -->
### Sconto per pagamento anticipato

**Destinatari:** Proprietario

Indica se pagare in anticipo dà diritto a uno sconto.

<p><img src="images/user-money-legal-escompte--f.it.jpg" width="280"></p>

**Passaggi**

1. In **Menzioni di fatturazione**, tocchi **Sconto per pagamento anticipato**.
2. Digiti le condizioni del Suo sconto, oppure lasci vuoto.
3. Tocchi **Salva**.

**Da sapere**

- Lasciato vuoto, le fatture di uno spazio in Francia a un cliente professionista stampano «Nessuno sconto per pagamento anticipato.»; altrove la riga è omessa, salvo che ne scriva una.

**Vedi anche:** [Condizioni di pagamento](help:user.money.legal.payment-terms)

<!-- anchor: user.money.legal.insurance -->
### Assicurazione professionale

**Destinatari:** Proprietario

Se la Sua attività richiede di indicare l'assicurazione professionale, viene stampata sulle Sue fatture.

<p><img src="images/user-money-legal-insurance--f.it.jpg" width="280"></p>

**Passaggi**

1. In **Menzioni di fatturazione**, tocchi **Assicurazione professionale**.
2. Digiti l'assicuratore, la polizza e la copertura geografica come devono comparire.
3. Tocchi **Salva**.

**Da sapere**

- Non c'è alcun valore predefinito: un campo vuoto non stampa nulla.
- L'obbligo di indicarla dipende dalla Sua attività. Chieda al Suo commercialista.

**Vedi anche:** [Menzioni particolari](help:user.money.legal.special-mentions)

<!-- anchor: user.money.legal.special-mentions -->
### Menzioni particolari

**Destinatari:** Proprietario

Una Sua riga che deve comparire su ogni fattura.

<p><img src="images/user-money-legal-special-mentions--f.it.jpg" width="280"></p>

**Passaggi**

1. In **Menzioni di fatturazione**, tocchi **Menzioni particolari**.
2. Digiti il testo.
3. Tocchi **Salva**.

**Da sapere**

- Non viene stampato nulla quando il campo è vuoto.
- Sotto le menzioni, quando la funzione **Finestra indirizzo** è attiva, **Finestra indirizzo** stabilisce dove si trova l'indirizzo del destinatario, in modo che sia visibile attraverso la finestra della busta.

**Vedi anche:** [Il modello PDF della fattura](help:user.money.reports.invoice-template)

<!-- anchor: user.money.vat.regime -->
### Regime IVA

**Destinatari:** Proprietario

Dichiara la posizione della Sua organizzazione ai fini dell'IVA. La scelta stabilisce quale numero richiedono i Suoi documenti.

<p><img src="images/user-money-vat-regime--f.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Identità legale e fatturazione elettronica](app:/legal-identity).
2. Sotto **Addebita l’IVA?**, scelga **La nostra attività è fuori campo IVA (associazione, ente pubblico)**, **Siamo sotto il limite delle piccole imprese** oppure **Addebitiamo l’IVA**.
3. Tocchi **Salva**.

**Da sapere**

- Fuori dal campo di applicazione dell'IVA: non viene stampata alcuna partita IVA; La identifica il numero di registrazione.
- Sotto il limite delle piccole imprese: la partita IVA se ne ha una, altrimenti il numero di registrazione. Se addebita l'IVA, viene richiesta la partita IVA.
- Scegliere il regime è una decisione fiscale, non un'impostazione del software. La confermi con il Suo commercialista prima di emettere fatture.
- In questa versione l'app emette direttamente le fatture per gli spazi negli Stati membri dell'Unione europea, nel Regno Unito, in Svizzera e in Canada, a clienti nazionali, qualunque sia la Sua risposta tra le tre. In Spagna, Italia, Polonia e Romania la piattaforma nazionale di fatturazione deve prima essere aperta per la Sua impresa. Altrove conservi qui gli estratti conto ed emetta le fatture fuori dall'app.

**Vedi anche:** [Partita IVA](help:user.money.vat.number) · [Numero di registrazione](help:user.money.legal.legal-id)

<!-- anchor: user.money.vat.small-business-limit -->
### Il limite delle piccole imprese

**Destinatari:** Proprietario

Un’impresa sotto il limite delle piccole imprese non applica l’IVA. DesKilo confronta il Suo fatturato dell’anno con i limiti del Suo paese e La avvisa quando si avvicina a uno o lo supera.

**Passaggi**

1. Apra [Fatturazione](app:/invoices) ed espanda **Note legali**. Se vende a una cassa, lo stesso avviso si trova nella pagina **Chiusura della giornata**.
2. Legga il Suo fatturato, la parte della cassa, il limite e il giorno in cui è stato superato.
3. Se l’avviso dice che le vendite della cassa contano ora, tocchi **Ho letto questo**. Non torna più per quel limite e quell’anno.
4. Quando il regime termina, cambi la Sua risposta a **Addebita l’IVA?** in [Identità legale e fatturazione elettronica](app:/legal-identity).

**Da sapere**

- Contano le Sue fatture e le vendite della Sua cassa, senza IVA, secondo i giorni della Sua impresa. Le note di credito e le correzioni alla cassa sono sottratte. Una fattura pagata alla cassa conta una volta, come fattura.
- L’avviso appare per le imprese in Germania e in Francia. Un fatturato esattamente pari al limite non lo ha superato.
- In Germania il primo limite fa terminare il regime con l’anno, il secondo dal giorno in cui viene superato.
- In Francia un’impresa che vende beni ha due coppie di limiti: tutto ciò che vende rispetto ai limiti per i beni, e i soli servizi rispetto ai limiti per i servizi. Senza beni valgono solo i limiti per i servizi.
- Le fatture che non dicono se hanno venduto beni o un servizio contano come servizi. I pasti consumati sul posto e l’alloggio contano con i beni in Francia, ma l’app non li riconosce.
- Le fatture e gli scontrini in un’altra valuta sono nominati e non contano. La vendita di attrezzature che Lei utilizzava conta qui, anche se la legge francese la esclude: la sottragga Lei.
- In Germania una fattura conta il giorno in cui è pagata, e un pagamento parziale conta per la sua parte. Una nota di credito è sottratta quando Lei restituisce il denaro. Ciò che è fatturato e non ancora pagato sta accanto al fatturato con la sua somma e non conta ancora.
- Se una fattura in Germania o in Francia risulta pagata ma nessuno ha registrato il giorno, l’avviso la nomina e non la conta.
- In Francia vale una nuova regola dal 1° luglio 2026, e l’app la usa per il 2026 e ogni anno successivo: conta il giorno in cui l’IVA sarebbe esigibile. Un servizio conta il giorno in cui è pagato, o il giorno della sua fattura se Lei ha scelto così per la Sua IVA. I beni contano il giorno in cui sono consegnati, o il giorno della fattura se non indica un giorno di consegna.
- Per il 2025 e gli anni precedenti in Francia, e in ogni altro paese, l’app conta una fattura il giorno in cui è emessa. In Francia una fattura per un servizio emessa a dicembre 2025 e pagata a gennaio 2026 conta quindi in entrambi gli anni.
- Quando la regola cambia da un anno all’altro, un importo può non contare in nessuno dei due. In Francia è il passaggio dal 2025 al 2026: il primo anno guarda al giorno della fattura, il secondo al giorno della consegna o del pagamento. I beni consegnati, o il denaro arrivato, nel primo anno per una fattura del secondo mancano allora in entrambi. L’avviso nomina queste fatture con l’importo mancante senza IVA, anche l’anno dopo. Una nota di credito su una di queste fatture è sottratta lo stesso. Chieda al Suo commercialista a quale anno appartiene l’importo.
- La regola francese non è ancora stata confermata da un professionista fiscale. L’avviso lo dice dove indica il giorno che conta.
- In Francia, nell’anno in cui inizia, i limiti sono ridotti ai giorni che restano dell’anno. L’app non conosce il Suo primo giorno di attività e mostra i limiti interi.
- L’app non cambia mai da sola la Sua impostazione dell’IVA e non decide quale vendita sia la prima con l’IVA. Chieda all’ufficio delle imposte.

**Vedi anche:** [Motivo del mancato addebito dell'IVA](help:user.money.vat.exemption-reason) · [Regime IVA](help:user.money.vat.regime)

<!-- anchor: user.money.vat.flat-rate -->
### Regime forfetario in Italia

**Destinatari:** Proprietario

Un'attività italiana che non addebita l'IVA indica in quale regime forfetario si trova. La risposta stabilisce la dicitura delle sue fatture e il codice del regime nelle sue fatture elettroniche.

**Passaggi**

1. Apra [Identità legale e fatturazione elettronica](app:/legal-identity).
2. Sotto **Addebita l’IVA?**, scelga una delle due risposte senza IVA.
3. Sotto **Qual è il Suo regime forfetario?**, lasci **Quello ordinario, o nessuno** oppure scelga **Quello delle associazioni (art. 86 D.Lgs. 117/2017)**.
4. Tocchi **Salva**.

**Da sapere**

- La domanda appare solo per un'attività in Italia che non addebita l'IVA. Se non sceglie nulla, vale il regime ordinario.
- L'art. 86 riguarda le organizzazioni di volontariato e le associazioni di promozione sociale iscritte che lo hanno scelto. L'app non lo verifica: lo decida con il Suo consulente.
- Con l'art. 86 la fattura stampa il riferimento a questo articolo. Una fattura elettronica scritta dall'11 gennaio 2027 riporta il codice RF21; scritta prima di quel giorno riporta RF19, perché fino ad allora il formato non ne conosce un altro.
- Una fattura conserva il regime con cui è stata emessa, e la sua nota di credito dice lo stesso, qualunque cosa scelga in seguito.

**Vedi anche:** [Motivo del mancato addebito dell'IVA](help:user.money.vat.exemption-reason) · [Regime IVA](help:user.money.vat.regime)

<!-- anchor: user.money.vat.reverse-charge -->
### Inversione contabile per imprese UE

**Destinatari:** Proprietario

Quando applica l'IVA e fattura a un'impresa di un altro Paese dell'UE, l'imposta può essere dovuta dal cliente.

<p><img src="images/user-money-vat-reverse-charge--f.it.jpg" width="280"></p>

**Passaggi**

1. Scelga **Soggetto IVA (applica IVA)** come regime.
2. Attivi o disattivi **Inversione contabile per imprese UE**.
3. Tocchi **Salva**.

**Da sapere**

- Attivata: un servizio generico (non connesso ai locali) a un'impresa di un altro Paese UE va in inversione contabile. Una postazione, un ufficio o una sala mai: porta la Sua IVA, qualunque sia la partita IVA del cliente. L'app emette una fattura del genere una volta che la partita IVA del cliente è risultata valida in [VIES](#verifica-della-partita-iva-vies); altrimenti, o con quella funzione disattivata, Lei la emette fuori dall'app con il Suo commercialista.
- Disattivata: la disattivi se non fattura mai a imprese all'estero.
- L'opzione compare solo per il regime di soggetto IVA.

**Vedi anche:** [Trattamento IVA di un membro](help:user.members.vat-treatment)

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

<p><img src="images/user-money-vat-due--f.it.jpg" width="280"></p>

**Passaggi**

1. Scelga **Soggetto IVA (applica IVA)** come regime.
2. In **Esigibilità dell’IVA**, mantenga la prima opzione, la regola di legge del suo Paese, o scelga l'opzione che il suo Paese consente: **All'incasso (IVA per cassa)** in Italia, **Alla fattura (criterio ordinario)** in Francia.
3. Tocchi **Salva**.

**Da sapere**

- La regola di legge per le prestazioni di servizi: l'incasso in Francia; il mese in cui la prestazione è eseguita in Germania e Spagna, gli acconti all'incasso; la fattura o il pagamento, se anteriore, in Italia, nel Regno Unito e in Canada; la fattura in Svizzera.
- All'incasso, una fattura pagata a rate cade in tanti periodi quanti sono i pagamenti; con l'IVA per cassa, ciò che non è incassato diventa esigibile un anno dopo l'operazione. Una nota di credito conta alla sua emissione (all'incasso, al rimborso), mai nel periodo della fattura che corregge.
- La scelta è stampata su ogni fattura e guida allo stesso modo la [dichiarazione IVA](help:user.money.vat.declaration), il rapporto IVA e le esportazioni FEC e DATEV.
- Quale opzione si applichi a Lei è una questione fiscale per il Suo commercialista.
- Una fattura conserva la regola che ha stampato: emessa per cassa, attende il pagamento; con l'opzione per l'emissione è esigibile all'emissione, qualunque cosa lo spazio scelga in seguito.
- In Italia, se versa l'IVA quando viene pagato, lo dice anche la fattura elettronica: il regime RF17 e un'IVA esigibile più tardi. Segue la regola con cui la fattura è stata emessa, come la frase stampata.

**Vedi anche:** [Preparare la dichiarazione IVA](help:user.money.vat.declaration) · [Beni e servizi in Francia](help:user.money.vat.due-goods)

<!-- anchor: user.money.vat.due-goods -->
### Beni e servizi in Francia

**Destinatari:** Proprietario

Lei vende beni e servizi in Francia e vuole sapere in quale mese diventa esigibile l'IVA di ciascuno. Seguono due giorni diversi, anche quando una fattura contiene entrambi:

- I beni: alla loro consegna, anche se la fattura non è pagata.
- Le spese di consegna: con i beni che accompagnano, salvo che la spesa sia **Un servizio a sé**: veda [Spese di consegna](help:user.money.delivery-charges).
- I servizi: al loro incasso. Il pagamento di una parte della fattura conta per i servizi secondo la loro quota.
- Un acconto: al suo incasso, anche per i beni.

**Passaggi**

1. Apra [Identità legale e fatturazione elettronica](app:/legal-identity). In **Esigibilità dell’IVA**, mantenga **Servizi all'incasso, beni alla consegna**. Se Lei ha optato per i débits, scelga **Alla fattura (criterio ordinario)**: beni e servizi hanno allora un solo giorno, quello della fattura.
2. Fatturi beni e servizi come preferisce, separati o insieme.
3. Apra [Dichiarazione IVA](app:/vat-declarations) e prepari quella del mese: contiene i beni consegnati nel mese e il denaro ricevuto per i servizi.

Per esempio, una fattura di dicembre contiene 600,00 € di beni e 600,00 € di servizi, IVA del 20 % compresa, e la metà è pagata in gennaio. L'IVA dovuta è di 100,00 € in dicembre, per i beni, e di 50,00 € in gennaio, per la metà dei servizi. Gli ultimi 50,00 € seguono con il resto del denaro.

**Da sapere**

- La fattura lo dice in francese. Con soli servizi: «TVA acquittée sur les encaissements.» Con beni e servizi: «TVA sur les prestations de services acquittée sur les encaissements.» Con soli beni, non dice nulla del giorno.
- Una fattura emessa prima di questa regola conserva quella che ha stampato. Una nota di credito segue la fattura che accredita.
- La regola segue i testi ufficiali francesi (CGI, art. 269, 2). Nessun professionista l'ha ancora confermata: la faccia confermare dal Suo commercialista per la Sua impresa.

**Vedi anche:** [Quando l'IVA diventa esigibile](help:user.money.vat.due) · [Preparare la dichiarazione IVA](help:user.money.vat.declaration)

<!-- anchor: user.money.vat.account -->
### Conto IVA

**Destinatari:** Proprietario

Il Suo commercialista vuole che l'IVA incassata sia registrata su un conto preciso.

<p><img src="images/user-money-vat-account--f.it.jpg" width="280"></p>

**Passaggi**

1. Scelga **Soggetto IVA (applica IVA)** come regime.
2. Digiti il numero del conto in **Conto IVA**.
3. Tocchi **Salva**.

**Da sapere**

- L'esportazione contabile registra l'IVA incassata su questo conto. Lasciato vuoto, usa 445710.

**Vedi anche:** [Esportazioni contabili](help:user.invoicing.accounting-export)

<!-- anchor: user.money.vat.number -->
### Partita IVA

**Destinatari:** Proprietario

Il Suo numero di identificazione IVA compare sulle Sue fatture e fatture elettroniche.

<p><img src="images/user-money-vat-number--f.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Identità legale e fatturazione elettronica](app:/legal-identity).
2. Digiti il numero in **Partita IVA**.
3. Tocchi **Salva**.

**Da sapere**

- Il campo sta accanto al numero di registrazione, qualunque cosa risponda sull'IVA. Fuori campo IVA, La identifica il numero di registrazione.
- I Suoi membri hanno una propria partita IVA nelle loro impostazioni, per i loro documenti.

**Vedi anche:** [Numero di registrazione](help:user.money.legal.legal-id)

<!-- anchor: user.money.vat.exemption-reason -->
### Motivo del mancato addebito dell'IVA

**Destinatari:** Proprietario

Quando non si applica l'IVA, la legge di solito vuole che il motivo sia stampato sulla fattura.

<p><img src="images/user-money-vat-exemption-reason--f.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Identità legale e fatturazione elettronica](app:/legal-identity).
2. Sotto **Addebita l’IVA?**, legga la frase che le Sue fatture stampano. L'app la prende dalla Sua risposta e dal Suo paese.
3. Per un altro motivo, tocchi **Usare un altro testo** e lo digiti in **Motivo del mancato addebito dell'IVA**.
4. Tocchi **Salva**.

**Da sapere**

- L'app propone la frase consueta. Il Suo commercialista conferma che è quella che si applica a Lei.
- La frase è stampata su ogni fattura senza IVA, anche su quelle di una piccola impresa. L'app emette direttamente queste fatture.
- In Italia le diciture del regime forfetario e dell'IVA per cassa citano la nuova legge dal 1° gennaio 2027. Un documento emesso fino al 31 dicembre 2026 conserva la sua dicitura, anche su una copia e su una nota di credito successiva.

**Vedi anche:** [Regime IVA](help:user.money.vat.regime)

<!-- anchor: user.money.legal.legal-id -->
### Numero di registrazione

**Destinatari:** Proprietario

Se è fuori dal campo di applicazione dell'IVA, il Suo numero di registrazione La identifica sulle fatture elettroniche.

<p><img src="images/user-money-legal-legal-id--f.it.jpg" width="280"></p>

**Passaggi**

1. Sotto **Addebita l’IVA?**, scelga **La nostra attività è fuori campo IVA (associazione, ente pubblico)**.
2. Digiti il numero in **Numero di registrazione**.
3. Tocchi **Salva**.

**Da sapere**

- Il campo sta accanto alla partita IVA, qualunque cosa risponda sull'IVA.
- Un'associazione usa di solito la propria registrazione (ad esempio RNA, o SIRET se assegnato).

**Vedi anche:** [Registro delle imprese](help:user.money.legal.registration)

<!-- anchor: user.money.legal.address -->
### Indirizzo strutturato

**Destinatari:** Proprietario

Una fattura elettronica richiede il Suo indirizzo in parti separate, non come un unico blocco di testo.

<p><img src="images/user-money-legal-address--f.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Identità legale e fatturazione elettronica](app:/legal-identity).
2. Compili **Via**, **CAP** e **Città**.
3. Tocchi **Salva**.

**Da sapere**

- La via parte dall'indirizzo già presente nelle impostazioni dello spazio, quindi lo completa invece di riscriverlo.
- Non si possono emettere fatture senza l'indirizzo postale dello spazio.

**Vedi anche:** [Indirizzo dell'intestazione](help:user.workspace.settings.address)

<!-- anchor: user.money.vat.rates -->
### Impostare le aliquote

**Destinatari:** Proprietario · Amministratore fatturazione

Elenca le aliquote IVA che le Sue fatture possono usare. Ciò che pagano i membri non cambia: i prezzi comprendono l'IVA e l'imposta ne viene estratta.

<p><img src="images/user-money-vat-rates--f.it.jpg" width="320"></p>

**Passaggi**

1. Apra [IVA](app:/vat) (da **Identità legale e fatturazione elettronica**, tocchi **Aliquote IVA**).
2. Con l'elenco vuoto, tocchi **Usa le aliquote consuete** (se il Suo Paese ha un catalogo) per partire dalle aliquote del Suo Paese, oppure **Aggiungi un'aliquota** e compili il nome e **Aliquota %** (da 0 a 99,99).
3. Tocchi la stella su una sola aliquota per renderla quella predefinita.
4. Tocchi **Salva**.

**Da sapere**

- Le aliquote consuete sono un punto di partenza. Quale operazione rientri in quale aliquota è una questione per il Suo commercialista.
- L'aliquota predefinita è usata dagli abbonamenti e da tutto ciò che non ha un'aliquota propria.
- Un'aliquota ancora usata da una fattura o da un servizio viene conservata, disattivata, invece di essere eliminata.
- Senza alcuna aliquota predefinita in vigore, mentre è soggetto IVA, non si può emettere alcuna fattura; la schermata dell'identità legale lo segnala.
- Questa schermata richiede la funzione **Gestione IVA**; la voce delle aliquote IVA nella schermata dell'identità legale compare solo con il regime di soggetto IVA.

**Vedi anche:** [Gruppi IVA](help:user.money.vat.groups) · [Modifica per legge](help:user.money.vat.change-by-law)

<!-- anchor: user.money.vat.groups -->
### Gruppi IVA

**Destinatari:** Proprietario · Amministratore fatturazione

Un gruppo dice di che tipo di aliquota si tratta, così la fattura la colloca nella categoria giusta.

<p><img src="images/user-money-vat-groups.it.jpg" width="320"></p>

**Passaggi**

1. Apra [IVA](app:/vat).
2. Su ogni aliquota, quando la funzione **Gruppi IVA** è attiva, scelga un **Gruppo**: **Ordinaria**, **Intermedia**, **Ridotta**, **Super-ridotta**, **Aliquota zero**, **Esente**, **Non soggetta**, **Cauzione (fuori IVA)** o **Con accise**.
3. Per un gruppo esente o non soggetto, scelga la **Dicitura di esenzione** che compare: l'articolo della direttiva IVA che lo esenta, oppure **Non soggetto a IVA**. La fattura ne stampa la formula di legge nella lingua dei documenti; una dicitura scritta prima dell'elenco resta visibile finché non se ne sceglie una.
4. Tocchi **Salva**.

**Da sapere**

- **Cosa rientra in ogni gruppo** elenca esempi per il Suo Paese, solo a titolo indicativo.
- Una riga fuori dall'IVA, come una cauzione rimborsabile, non può condividere un documento con righe tassate; la emetta a parte.

**Vedi anche:** [Impostare le aliquote](help:user.money.vat.rates)

<!-- anchor: user.money.vat.ch-return -->
### Il rendiconto svizzero: cifre 205 e 383

**Destinatari:** Proprietario · Amministratore fatturazione

Il Suo spazio è in Svizzera, e vuole le prestazioni per cui ha optato e l'imposta sull'acquisto nelle cifre giuste.

**Passaggi**

1. In [Identità legale e fatturazione elettronica](app:/legal-identity), sotto **Locazione e opzione (Svizzera)**, attivi **Affittiamo solo locali nudi** se affitta locali senza servizi. Poi attivi **Abbiamo optato (art. 22 LIVA)** se ha optato, e inserisca **Opzione efficace dal (AAAA-MM-GG)**.
2. Registri una spesa acquistata all'estero con **Acquistato da un fornitore all'estero** attivo.
3. Apra [Dichiarazione IVA](app:/vat-declarations) e prepari il periodo.
4. Scarichi **Rendiconto IVA, XML eCH-0217 (caricamento nell'ePortal)** e lo carichi nell'ePortal.

**Da sapere**

- La cifra 205 è la parte della Sua cifra d'affari (cifra 200) che è una locazione nuda imposta perché ha optato. Le righe immobiliari della fattura ne danno la parte. Il rendiconto la conta comunque nella cifra 200.
- La cifra 383 è l'imposta sull'acquisto. Viene dichiarata come imposta dovuta, e la sua quota detraibile conta con l'imposta precedente. Non fa parte della cifra d'affari.
- Nel file eCH-0217, le prestazioni optate sono scritte come `opted`, e l'imposta sull'acquisto come un elemento `acquisitionTax` per aliquota.
- Un operatore che modifica le caselle in **Dati di riferimento fiscali** nomina le righe aggiuntive di una casella in **Altre categorie di righe che somma (separate da virgole, ad es. acquisition)**. La cifra 383 porta `acquisition`.

**Vedi anche:** [Preparare la dichiarazione IVA](help:user.money.vat.declaration) · [L'IVA di una spesa](help:user.money.expenses.vat)

<!-- anchor: user.money.vat.change-by-law -->
### Modificare un'aliquota per legge

**Destinatari:** Proprietario · Amministratore fatturazione

Un'aliquota cambia a partire da una data. Le operazioni passate conservano il vecchio valore; quello nuovo si applica da quel giorno.

<p><img src="images/user-money-vat-change-by-law.it.jpg" width="320"></p>

**Passaggi**

1. Apra [IVA](app:/vat) e si assicuri che l'aliquota sia salvata.
2. Tocchi il pulsante **Modifica per legge** sull'aliquota.
3. Digiti la **Nuova aliquota %** e la **Data di effetto**, scritta come scrive le date o scelta dal calendario. Un giorno che non segue l'inizio dell'aliquota attuale è segnalato sotto il campo; nulla di quanto digitato va perso.
4. Tocchi **Salva** nel pannello (un foglio sul telefono), poi **Salva** sulla schermata.

**Da sapere**

- La vecchia aliquota si chiude a quella data e se ne apre una nuova, con la stella spostata se era quella predefinita.
- Nulla di già emesso viene riassegnato.
- Dopo un cambio dell'aliquota, ciò che un cliente ha pagato in anticipo conserva l'aliquota con cui è stato pagato in Francia e nel Regno Unito; in Germania l'aliquota nuova vale per tutta la vendita: veda [Un acconto su un preventivo](help:user.money.quotes.deposit).

**Vedi anche:** [Impostare le aliquote](help:user.money.vat.rates)

<!-- anchor: user.money.vat.declaration -->
### Preparare la dichiarazione IVA

**Destinatari:** Proprietario

Vuole l'IVA di un periodo calcolata dalle Sue fatture e dagli incassi, pronta da presentare all'amministrazione finanziaria o da consegnare al Suo commercialista. Chi legge le finanze apre la pagina, legge le dichiarazioni ed esporta i loro file; solo il proprietario prepara e presenta una dichiarazione.

Ciò che Lei vende alla cassa è nelle cifre della dichiarazione, ogni vendita e ogni correzione nel suo giorno e con l’aliquota del suo scontrino. Il denaro restituito non cambia nulla nell’imposta: la cambia la correzione che lo precede. Una fattura pagata alla cassa conta una volta, come fattura. Conta anche una giornata che nessuno ha chiuso, e la pagina la nomina con la sua cassa e il suo importo, perché nei Suoi libri manca ancora. Una casella che contiene vendite alla cassa lo dice; se le sue fatture danno oggi un importo diverso da quello della dichiarazione, sotto ci sono entrambi gli importi.

Una dichiarazione che Lei ha presentato prima che contenesse la cassa non cambia. La pagina dice quante vendite e correzioni vi mancano e il loro totale. Se Lei non le ha dichiarate in altro modo, un proprietario tocca **Riprenderle nella prossima dichiarazione**: la dichiarazione successiva le contiene allora come rettifica. Una vendita che arriva al server dopo la presentazione passa da sola nella dichiarazione successiva.

<p><img src="images/user-money-vat-declaration.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Dichiarazione IVA](app:/vat-declarations).
2. Scelga il **Periodo** e tocchi **Prepara**.
3. Apra il risultato con **PDF** o **Esporta XML**, oppure consulti **Report IVA (PDF)** e **Report IVA (CSV)**.
4. Presenti Lei stesso la dichiarazione all'amministrazione finanziaria (o tramite il Suo commercialista), poi tocchi **Segna come presentata** e inserisca il **Riferimento della ricevuta dell’amministrazione finanziaria**.

**Da sapere**

- **In una dichiarazione possono mancare fatture.** La dichiarazione le nomina una per una, e prima della presentazione l'app Le chiede conferma: veda [Fatture che mancano nella dichiarazione IVA](help:user.money.vat.left-out).
- Esiste solo con il regime di soggetto IVA. La nota in alto indica quando l'IVA del periodo diventa esigibile.
- **Il report IVA contiene la cassa come la dichiarazione**: una riga per ogni giorno chiuso di una cassa, per ogni giorno che nessuno ha chiuso e per ogni correzione, con la sua aliquota e il numero che ha nei Suoi libri. I giorni non chiusi, e ciò che non è né nell’elenco né nella dichiarazione, sono indicati con il loro importo.
- **In Spagna e in Italia i file accanto alla dichiarazione contengono la cassa.** Il libro spagnolo delle fatture emesse e il messaggio SII hanno una voce per ogni serie continua di scontrini di un giorno, una per uno scontrino singolo e una per ogni correzione. Il Modelo 347 nomina i clienti e quindi non contiene alcuna vendita alla cassa. L’Italia ha un file proprio, **Corrispettivi della cassa per giorno (CSV)**; il registro delle fatture emesse resta senza di essi. Ciò che un file non contiene è indicato con il suo importo prima del salvataggio. Se la cassa non può essere letta, nessun file viene salvato: riprovi.
- Il server calcola gli importi dalle fatture, dagli incassi registrati uno per uno e dall'esigibilità di ogni fattura. Ogni aliquota è suddivisa per categoria: aliquota ordinaria, inversione contabile, esente e aliquota zero restano separate. Le fatture di raggruppamento sono escluse; il loro pagamento conta per le fatture che raggruppano.
- **Le vendite senza IVA** sono separate per tipo nelle dichiarazioni di Germania, Francia, Svizzera e Spagna: beni venduti all'estero, servizi per clienti all'estero, lavori su immobili all'estero, vendite per cui il cliente deve l'IVA e vendite esenti. Le dichiarazioni del Regno Unito e dell'Italia contano i lavori su immobili all'estero nel totale delle vendite. Una dichiarazione già presentata mantiene i suoi righi. Se una dichiarazione è preparata ma non presentata, la prepari di nuovo.
- Negli altri Paesi, **i lavori su immobili all'estero** stanno su una riga a parte, con il loro importo IVA esclusa. Sono tassati dove si trova l'immobile e non sono in nessun rigo della dichiarazione. Indichi l'importo dove il Suo ufficio fiscale lo richiede; in caso di dubbio, chieda al Suo commercialista.
- Una dichiarazione passa da **Bozza** a **Preparata** e poi a **Presentata**. Prepararla di nuovo sostituisce gli importi; una volta presentata, nulla la modifica. Se una fattura o un incasso del periodo è cambiato dopo la preparazione, l'app si rifiuta di segnarla come presentata finché non la prepara di nuovo. Se tiene i periodi contabili, la presentazione chiude il periodo della dichiarazione: può quindi segnarla come presentata dal giorno dopo il suo ultimo giorno.
- L'elenco **Periodo** offre solo periodi della durata scelta in **Periodicità della dichiarazione IVA** in [Identità legale e fatturazione elettronica](app:/legal-identity) — mensile, trimestrale o annuale; trimestrale finché Lei non sceglie. Un periodo che si sovrappone a una dichiarazione presentata non può essere preparato.
- **PDF** ed **Esporta XML** elencano i riquadri del modulo del Suo paese — la liquidazione periodica italiana (quadro VP), la CA3 francese, l'UStVA tedesca, la dichiarazione britannica, il rendiconto IVA svizzero, la dichiarazione GST/HST canadese, il Modelo 303 spagnolo — con ogni importo arrotondato come quel modulo richiede: euro interi sulla CA3, euro senza centesimi per le basi dell'UStVA, sterline intere per i riquadri britannici da 6 a 9. Le vendite sono suddivise per categoria (esportazioni, servizi intracomunitari, esenti), l'IVA detraibile sui beni strumentali a parte dal resto. Gli altri paesi ricevono un riquadro per aliquota.
- In Germania e in Francia, **File ELSTER (UStVA)** e **File EDI-TVA (CA3)** scrivono la dichiarazione preparata nel formato che il canale di presentazione accetta, dagli stessi riquadri del PDF. Consegni il file ELSTER al Suo software di trasmissione o al consulente fiscale, il file EDI-TVA al Suo partner EDI; l'app non trasmette nulla. Il file ELSTER chiede ogni volta la Steuernummer (non è la partita IVA) e copre un mese o un trimestre; il file EDI-TVA prende il SIREN dal numero di registrazione o da una partita IVA francese.
- Un periodo dichiarato è bloccato. Se in seguito vi cambia qualcosa — una fattura annullata, un incasso registrato in ritardo con una data anteriore — la dichiarazione presentata resta com'era, e la prossima dichiarazione che Lei prepara riporta la differenza come **Rettifica di** quel periodo, su una riga propria. Presentare quella dichiarazione registra la rettifica, così è dichiarata una sola volta. Sul modulo francese le rettifiche vanno alle righe 15 (IVA da riversare) e 21 (altra IVA da detrarre); altrove si sommano ai riquadri dell'aliquota del periodo in corso.
- Con **IVA a credito** attivata, la dichiarazione elenca anche l'**IVA detraibile** delle spese approvate nel periodo, per aliquota e separata dalle vendite, e i totali mostrano l'**IVA a debito netta** o il **Credito IVA**. Sui moduli va alla riga 20 della CA3, alla Kz 66 dell'UStVA, al riquadro 4 britannico, alla cifra 400 svizzera e alla riga 108 canadese.
- L'app non trasmette dichiarazioni: la Francia presenta tramite EDI-TVA o lo spazio professionale di impots.gouv, la Germania tramite ELSTER. La piattaforma di fatturazione elettronica trasporta solo fatture.
- È un ausilio alla presentazione, non una consulenza fiscale. La verifichi sulla Sua contabilità prima di presentarla.

**Vedi anche:** [Quando l'IVA diventa esigibile](help:user.money.vat.due) · [Esportazioni contabili](help:user.invoicing.accounting-export)

<!-- anchor: user.money.vat.left-out -->
### Fatture che mancano nella dichiarazione IVA

**Destinatari:** Amministratore · Proprietario

Vuole che ogni fattura fornitore approvata conti nella dichiarazione IVA. DesKilo lascia fuori una fattura finché la sua IVA non è certa, gliela indica e Le permette di indicare ciò che manca.

**Passaggi**

1. Apra [Dichiarazione IVA](app:/vat-declarations) e tocchi **Apri la dichiarazione**. Sopra i riquadri si legge, per esempio: «1 fattura non è in questa dichiarazione: IVA 444,00 €». Sotto c'è ogni fattura con il fornitore, il numero e il motivo.
2. Tocchi **Indicare l'IVA detraibile** accanto alla fattura.
3. Controlli per ogni riga l'aliquota IVA, l'IVA e la **Quota detraibile (%)**, e attivi **Servizio acquistato** se la riga lo è. Se la fattura non ha una data, inserisca la **Data sul documento**.
4. Tocchi **Salva**. La fattura esce dall'elenco.
5. Se la dichiarazione era già preparata, tocchi di nuovo **Prepara**, perché i suoi importi comprendano la fattura.

**Da sapere**

- **Perché una fattura resta fuori.** Ha dell'IVA, ma qualcosa manca o non torna: «Non è indicata l'aliquota IVA.», «Non è indicata la quota detraibile.» o «L'IVA non corrisponde alla sua aliquota.» Questo si corregge qui. Se manca il tasso di cambio, o se la detrazione dell'IVA è disattivata per l'attività, indicare l'IVA non serve e non viene offerto alcun pulsante.
- **Una fattura senza data conta**, nel giorno della sua approvazione. È indicata a parte, perché Lei possa inserire la data che sta sulla carta.
- **Dove si trova ancora.** **Indicare l'IVA detraibile** è anche nella pagina della fattura e in **Acquisti**. Nella tabella di uno schermo grande la fattura ha un segno accanto al fornitore e il pulsante è nella sua riga. L'elenco delle fatture mancanti compare anche in [Il periodo quadra?](help:user.money.accounting.period-check) una volta controllato il periodo.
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

**Vedi anche:** [Preparare la dichiarazione IVA](help:user.money.vat.declaration) · [Compilare una fattura fornitore](help:user.money.purchases.bill-form)

<!-- anchor: user.money.einvoice.overview -->
### La piattaforma di fatturazione elettronica

**Destinatari:** Proprietario · Amministratore fatturazione

Indica a DesKilo dove inviare le Sue fatture come file leggibili dalle macchine.

<p><img src="images/user-money-einvoice-overview--f.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Piattaforma di fatturazione elettronica](app:/einvoice-config) (raggiungibile anche da **Identità legale e fatturazione elettronica**).
2. Compili **URL di caricamento** e **Token o credenziale**, e i due campi facoltativi se la Sua piattaforma li richiede.
3. Tocchi **Salva**. **Rimuovi la piattaforma** cancella le impostazioni.

**Da sapere**

- Funziona qualsiasi piattaforma che accetti un caricamento con un token: una piattaforma accreditata, un punto di accesso Peppol, una piattaforma nazionale.
- Il token è conservato sul server e non viene mai più mostrato.
- Il file valido è una fattura EN 16931. Se il Suo Paese richieda una piattaforma, e quale, lo confermi con il Suo commercialista.
- Inviare il file è il secondo di tre passi: veda [Che cosa emette l'app e che cosa resta al Suo commercialista](help:user.invoicing.scope).
- In Italia, Spagna, Polonia e Romania nessuna fattura reale viene emessa prima che l'operatore dell'installazione abbia registrato l'autorizzazione di produzione della piattaforma nazionale (in Italia lo SdI): il suo riferimento e il suo giorno, in **Canali nazionali di fatturazione elettronica**, che l'operatore trova nei tre puntini di [I miei posti](app:/me/spaces). Verifichi prima la connessione: **Inviare un documento di prova** nel passo fatturazione elettronica della guida di configurazione: la proforma del mese in corso di un membro, con un numero di prova, va all'ambiente di prova della piattaforma con le sue credenziali di prova. Nulla viene emesso, numerato o registrato. Quando la piattaforma lo accetta, il passo dice che la prova è accettata; non apre l'emissione reale. Nuove credenziali o un'altra identità del venditore richiedono una nuova prova e una nuova registrazione. Uno spazio che già emetteva su una prova continua a emettere finché l'operatore non registra la sua autorizzazione.

**Vedi anche:** [Inviare una fattura elettronica](help:user.money.einvoice.send) · [Ricevere le fatture elettroniche dei Suoi fornitori](help:user.money.einvoice.receive) · [Identità legale](help:user.money.legal.identity)

<!-- anchor: user.money.einvoice.endpoint -->
### URL di caricamento

**Destinatari:** Proprietario · Amministratore fatturazione

L'indirizzo al quale la Sua piattaforma riceve le fatture.

<p><img src="images/user-money-einvoice-endpoint--f.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Piattaforma di fatturazione elettronica](app:/einvoice-config).
2. Incolli l'indirizzo in **URL di caricamento**, esattamente come lo documenta la Sua piattaforma.
3. Tocchi **Salva**.

**Da sapere**

- Proviene dalla documentazione della Sua piattaforma o dal Suo fornitore.

**Vedi anche:** [Token o credenziale](help:user.money.einvoice.token)

<!-- anchor: user.money.einvoice.token -->
### Token o credenziale

**Destinatari:** Proprietario · Amministratore fatturazione

Il segreto che dimostra alla piattaforma che il caricamento è Suo.

<p><img src="images/user-money-einvoice-token--f.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Piattaforma di fatturazione elettronica](app:/einvoice-config).
2. Incolli la chiave in **Token o credenziale**.
3. Tocchi **Salva**.

**Da sapere**

- Una volta salvato, la schermata riporta «Un token è salvato». Ne digiti uno nuovo solo per sostituirlo.
- Viene conservato sul server e non ne esce più.

**Vedi anche:** [Header di autenticazione](help:user.money.einvoice.auth-header)

<!-- anchor: user.money.einvoice.auth-header -->
### Header di autenticazione

**Destinatari:** Proprietario · Amministratore fatturazione

Il nome dell'header che trasporta il token.

<p><img src="images/user-money-einvoice-auth-header--f.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Piattaforma di fatturazione elettronica](app:/einvoice-config).
2. Se la Sua piattaforma si aspetta un header diverso da quello standard, ne digiti il nome in **Header di autenticazione (Authorization per impostazione predefinita)**.
3. Tocchi **Salva**.

**Da sapere**

- Lasciato vuoto, viene usato `Authorization`.

**Vedi anche:** [Nome del campo file](help:user.money.einvoice.file-field)

<!-- anchor: user.money.einvoice.file-field -->
### Nome del campo file

**Destinatari:** Proprietario · Amministratore fatturazione

Il nome del campo del modulo che trasporta il file della fattura.

<p><img src="images/user-money-einvoice-file-field--f.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Piattaforma di fatturazione elettronica](app:/einvoice-config).
2. Se la Sua piattaforma si aspetta un altro nome di campo, lo digiti in **Nome del campo file (file per impostazione predefinita)**.
3. Tocchi **Salva**.

**Da sapere**

- Lasciato vuoto, viene usato `file`.

**Vedi anche:** [URL di caricamento](help:user.money.einvoice.endpoint)

<!-- anchor: user.money.einvoice.customer-delivery -->
### Servizio di recapito al cliente

**Destinatari:** Proprietario · Amministratore fatturazione

Il Suo cliente può ricevere le fatture altrove che su una piattaforma governativa: il proprio punto di accesso Peppol, un portale o un servizio di caricamento concordato.

<p><img src="images/user-money-einvoice-customer-delivery--f.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Piattaforma di fatturazione elettronica](app:/einvoice-config).
2. In **Servizio di recapito al cliente**, compili gli stessi quattro campi di cui sopra.
3. Tocchi **Salva**.

**Da sapere**

- È distinto dalla piattaforma governativa. Si possono configurare entrambi e ogni fattura offre entrambi gli invii.

**Vedi anche:** [Inviare una fattura elettronica](help:user.money.einvoice.send)

<!-- anchor: user.money.einvoice.uat -->
### Endpoint e token UAT

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole fare una prova prima di inviare fatture reali.

<p><img src="images/user-money-einvoice-uat--f.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Piattaforma di fatturazione elettronica](app:/einvoice-config).
2. Sotto **Ambienti di prova (UAT / Dev)**, compili **URL di caricamento UAT** e **Token o credenziale UAT**.
3. Tocchi **Salva**.

**Da sapere**

- La scelta dell'ambiente compare al momento dell'invio solo finché la modalità sviluppatore è attiva.
- Un invio di prova viene registrato come invio di prova.

**Vedi anche:** [Endpoint e token Dev](help:user.money.einvoice.dev)

<!-- anchor: user.money.einvoice.dev -->
### Endpoint e token Dev

**Destinatari:** Proprietario · Amministratore fatturazione

Un secondo endpoint di prova, per lo sviluppo.

<p><img src="images/user-money-einvoice-dev--f.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Piattaforma di fatturazione elettronica](app:/einvoice-config).
2. Sotto **Ambienti di prova (UAT / Dev)**, compili **URL di caricamento Dev** e **Token o credenziale Dev**.
3. Tocchi **Salva**.

**Da sapere**

- Stesse regole dell'UAT. L'invio reale va sempre all'endpoint di produzione.

**Vedi anche:** [Endpoint e token UAT](help:user.money.einvoice.uat)

<!-- anchor: user.money.einvoice.send -->
### Inviare una fattura elettronica

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole consegnare una fattura emessa nella sua forma leggibile dalle macchine.

**Passaggi**

1. Apra una fattura in [Fatturazione](app:/invoices) e tocchi **Fattura elettronica (XML)**.
2. Legga la verifica in alto nella scheda: indica se il file è pronto o che cosa manca.
3. Tocchi **Invia alla piattaforma governativa**, **Invia al servizio del cliente**, oppure scarichi o condivida il file (**Scarica Factur-X (PDF)** include l'XML dentro il PDF).

**Da sapere**

- Se manca qualcosa, la scheda lo elenca. **Completare l'identità legale** Le apre la schermata che lo risolve.
- Una fattura firmata prima che completasse la Sua identità conserva ciò con cui è stata emessa. La segni come errata e ne emetta una sostitutiva se è importante.
- Quale canale debba usare un cliente dipende dal Suo Paese e dal cliente. Lo confermi con il Suo commercialista.
- Se la risposta della piattaforma si perde quando il documento potrebbe essere partito, la fattura mostra **esito sconosciuto** e **Invia** non viene più proposto. Verifichi la registrazione della piattaforma, poi tocchi **Registrare cosa è successo** e indichi ciò che ha trovato, perché ne è sicuro e cosa ha verificato. Chi può emettere fatture può farlo una volta; con questo non viene inviato nulla.
- Una fattura già partita non viene riscritta: se la invia di nuovo, vale il file che è partito, anche se nel frattempo le regole sono cambiate. Se la piattaforma l'ha rifiutata, corregga l'errore e la invii di nuovo: parte un nuovo file e quello rifiutato viene conservato.

**Vedi anche:** [La piattaforma di fatturazione elettronica](help:user.money.einvoice.overview) · [La schermata Fatturazione](help:user.invoicing.hub)

<!-- anchor: user.money.einvoice.receive -->
### Ricevere le fatture elettroniche dei Suoi fornitori

**Destinatari:** Proprietario · Amministratore con il permesso

Collega la Sua piattaforma francese una sola volta. Da quel momento le fatture elettroniche dei Suoi fornitori arrivano da sole in DesKilo.

<p><img src="images/user-money-einvoice-receive--f.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Piattaforma di fatturazione elettronica](app:/einvoice-config) e scelga **Piattaforma accreditata francese (PA)** in **Canale**.
2. In **Piattaforma francese**, scelga SUPER PDP e inserisca l'**ID client** e il **Segreto client** del Suo conto. **Apri un conto presso SUPER PDP** La porta alla sua pagina. Con **Un’altra piattaforma con l’interfaccia standard**, inserisca anche i suoi indirizzi.
3. Tocchi **Salva**, poi **Controlla la connessione**. Legge a quale azienda appartiene il conto e se è un conto reale o di prova.
4. Guardi **Ricevi le fatture dei fornitori**. Il primo controllo riuscito del Suo conto reale lo attiva. Con un conto di prova, lo attivi Lei.

**Da sapere**

- Finché è attivo, DesKilo chiede ogni ora alla piattaforma se ci sono nuove fatture. Sotto l'interruttore legge quando ha chiesto l'ultima volta e, se qualcosa è andato storto, che cosa.
- Se disattiva l'interruttore, resta disattivato: un controllo successivo non lo riattiva. Dal lato di prova di un'azienda è disattivato finché non lo attiva lì.
- Se il controllo dice che il numero dell'azienda non è il Suo, usi il conto della Sua azienda o corregga il numero nella Sua identità legale.
- La ricezione funziona non appena il server della Sua azienda ha questa funzione; fino ad allora il controllo dice che la connessione non si può ancora controllare. **Recapito delle fatture al cliente** deve essere attivo, e solo chi ha il permesso **Gestire le integrazioni** può collegare la piattaforma.

**Vedi anche:** [Fatture elettroniche ricevute](help:user.money.einvoice.received) · [La piattaforma di fatturazione elettronica](help:user.money.einvoice.overview)

<!-- anchor: user.money.einvoice.received -->
### Fatture elettroniche ricevute

**Destinatari:** Proprietario · Amministratore fatturazione

Trova le fatture elettroniche dei Suoi fornitori in un solo posto e decide su ognuna.

<p><img src="images/user-money-einvoice-received--f.it.jpg" width="280"></p>

**Passaggi**

1. Apra **Fatture elettroniche ricevute** da [Contabilità e IVA](app:/money/accounting), o tocchi la riga sulle fatture elettroniche dei fornitori in **Cosa la aspetta**. Se si occupa anche delle connessioni, la pagina si chiama **Piattaforma di fatturazione elettronica** e le fatture stanno sotto le impostazioni.
2. Guardi sotto **Fatture dei fornitori**. Ciò che la Sua piattaforma ha consegnato viene letto all'apertura della pagina e sta lì come **Da decidere**. Con questo nulla viene approvato o pagato.
3. Per aggiungere una fattura che ha ricevuto Lei, tocchi **Aggiungi una fattura fornitore (XML o PDF)** o trascini il file sulla pagina. DesKilo legge subito un file XML; in un PDF cerca i dati di fattura che contiene. Poi dice se la fattura è nella Sua casella, se c'era già o se è stata messa da parte.
4. Tocchi **Abbina a una spesa** se la spesa è già stata presentata, oppure **Respingi** e indichi un motivo.
5. Guardi anche sotto **Arrivate, non nella sua casella**: ciò che sta lì non è ancora tra le Sue fatture, e dice perché. Tocchi **Salva il file** per guardarlo, e **Archivia comunque** se la fattura è davvero per Lei.

**Da sapere**

- Una fattura indirizzata a un'altra azienda viene messa da parte, come una già presente: la stessa ancora una volta, o una il cui numero ha registrato Lei con una fattura di questo fornitore. Aspetta lì finché una persona non decide.
- **Stesso numero, ma non la stessa.** Due fatture possono avere lo stesso numero, lo stesso giorno e lo stesso totale e differire comunque, per esempio nella scadenza, nelle righe o nelle coordinate bancarie. La seconda dice allora **Stesso numero della fattura del …, ma …** e indica che cosa cambia. Nulla è stato messo da parte: tutte e due stanno qui, e una persona decide quale vale.
- Un file che non si può leggere resta lì con il suo motivo: un PDF senza dati di fattura, un file danneggiato, totali che non tornano. Salvi il file e inserisca la fattura a mano.
- Un PDF può occupare al massimo 10 MB. Se aggiunge di nuovo lo stesso PDF, non viene salvato due volte.
- Un fornitore che è un’azienda collegata viene a sapere del Suo rifiuto solo se Lei lo ha attivato: veda [Rifiutare una fattura e avvisare il fornitore](help:user.money.purchases.refusal). Ogni altro fornitore non lo viene a sapere da DesKilo. Rifiuti la fattura anche sulla Sua piattaforma.
- Chi vede le finanze può leggere questa pagina senza occuparsi delle connessioni. Per archiviare, abbinare e respingere serve anche il permesso **Approvare le spese**: ciò che è arrivato aspetta finché qualcuno con entrambi non apre la pagina.

**Vedi anche:** [Ricevere le fatture elettroniche dei Suoi fornitori](help:user.money.einvoice.receive) · [La piattaforma di fatturazione elettronica](help:user.money.einvoice.overview)

<!-- anchor: user.money.reports.invoice-template -->
### Il modello PDF della fattura

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole che le Sue fatture Le somiglino: logo, impaginazione, testi.

<p><img src="images/user-money-reports-invoice-template.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Report](app:/reports?section=templates) e la scheda **Modelli**.
2. Tocchi **Editor dei report**.

**Da sapere**

- Il modello cambia solo il PDF. L'XML della fattura elettronica non viene mai toccato.
- Una fattura emessa conserva l'originale con cui è stata emessa: un modello cambiato in seguito cambia solo le fatture emesse dopo. Immagini che rendono una fattura più grande di quanto possa essere un originale impediscono di conservarne l'originale; usi immagini più piccole.
- Chiunque abbia il permesso di progettare i documenti può farlo.
- Un modello che non si riesce a generare non blocca mai un documento: subentra l'impaginazione integrata. Questa stampa sotto i totali le diciture richieste dalla legge, come quando l'IVA diventa esigibile, le condizioni di pagamento e le penali di ritardo; lo stesso vale per le fatture raggruppate stampate dietro una fattura.

**Vedi anche:** [L'editor dei report](help:user.money.reports.editor)

<!-- anchor: user.money.reports.editor -->
### L'editor dei report

**Destinatari:** Proprietario · Amministratore fatturazione

Progetta un documento su una pagina, invece di scrivere codice.

<p><img src="images/user-money-reports-editor.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Editor dei report](app:/report-editor).
2. Scelga il documento con i chip (Fattura, Proforma, Estratto, solleciti e gli altri report).
3. In **Progetto**, tocchi una riga per modificarla, aggiunga righe o trascini per riordinare. Tocchi **Anteprima** per vederlo con i Suoi dati.
4. Tocchi **Salva**.

**Da sapere**

- La modalità **Markup** modifica le stesse fasce come testo.
- **Inserisci immagine** colloca un logo, un timbro o una firma dalla libreria di immagini.
- **Anteprima rapida** genera subito il documento con la Sua fattura più recente, o con dati di esempio se non ce n'è. **Ripristina il modello predefinito** ripristina l'impaginazione integrata.
- **Esporta questo modello** e **Importa un modello** portano un modello dentro e fuori come file. **Layout posizionato (XML)** serve per i documenti che devono corrispondere a una busta con finestra o a un modulo nazionale.
- Uscendo con modifiche non salvate, viene chiesta conferma.

**Vedi anche:** [Modelli e preimpostazioni](help:user.money.reports.presets) · [Lingue](help:user.money.reports.languages)

<!-- anchor: user.money.reports.presets -->
### Modelli già pronti

**Destinatari:** Proprietario · Amministratore fatturazione

Parte da un modello finito e cambia ciò che desidera.

<p><img src="images/user-money-reports-presets.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Editor dei report](app:/report-editor) e scelga un documento.
2. Tocchi **Modelli** e scelga **Professionale**, **Classico**, **Semplice**, **Dettagliato** o **Lettera formale**.
3. Confermi la sostituzione se l'app lo chiede, poi modifichi e **Salva**.

**Da sapere**

- La sostituzione di un'impaginazione si può annullare con **Annulla**.
- I report strutturali (piano dei conti, badge, schede QR) hanno un'unica impaginazione fornita.
- I modelli di fattura contengono già le Sue menzioni legali. Stampano comunque solo ciò che ha inserito in [Menzioni di fatturazione](help:user.money.legal.identity).

**Vedi anche:** [L'editor dei report](help:user.money.reports.editor)

<!-- anchor: user.money.reports.languages -->
### Un modello per lingua

**Destinatari:** Proprietario · Amministratore fatturazione

I Suoi membri leggono i loro documenti nella propria lingua.

<p><img src="images/user-money-reports-languages--f.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Editor dei report](app:/report-editor).
2. Sotto il documento, scelga **Predefinito (tutte le lingue)** oppure una tra **EN**, **FR**, **DE**, **ES**, **IT**.
3. Modifichi le fasce per quella lingua e **Salva**. **Usa il predefinito per questa lingua** rimuove un modello proprio.

**Da sapere**

- Un punto su una lingua significa che ha un modello proprio; altrimenti eredita quello predefinito.
- Il documento di un membro viene stampato nella sua lingua quando esiste un modello per essa, altrimenti nella lingua predefinita dello spazio.

**Vedi anche:** [Lingua dello spazio](help:user.workspace.settings.language)

<!-- anchor: user.invoicing.hub -->
### La schermata Fatturazione

**Destinatari:** Proprietario · Amministratore fatturazione

Apre la fatturazione e vede cosa le è dovuto, cosa resta da fare e le fatture di ogni cliente.

<p><img src="images/user-invoicing-hub--tasks.en.jpg" width="280"></p>

*Da fare*

<details>
<summary>Schermata completa (in inglese)</summary>

<p><img src="images/user-invoicing-hub.en.jpg" width="280"></p>

</details>

**Passaggi**

1. Apra [Fatturazione](app:/invoices).
2. Legga **Da incassare**: cosa è **Scaduto**, cosa è **Non ancora scaduto**, e le cifre **Fatturato a** e **Incassato a** di questo mese.
3. Proceda in **Da fare**: ogni voce dice cosa fare e per quanti, e ha un pulsante che la apre. Quando non resta niente, indica **È tutto in ordine.**
4. Sotto, scelga **Aperte**, **Scadute**, **Da confermare**, **Pagate** o **Note di credito**, e legga l'elenco per **Clienti** o per **Fatture**. **Cerca** trova un cliente o un numero.
5. Tocchi **Nuova** per una sola fattura, e **Altro** per **Fatture pagate e chiuse**, **Le mie fatture**, **Registro delle fatture**, **Modello PDF della fattura** e **Come funziona la fatturazione**.

**Da sapere**

- Un cliente con affitti fino a oggi che non sono su nessuna fattura ha una propria voce sotto **Da fare**: il nome, il numero di affitti, l’importo e **Fattura**. Il pulsante apre una nuova fattura con questi affitti; la pagina del cliente mostra la stessa riga. Le date successive di un affitto ripetuto aspettano che arrivi il loro giorno.
- Una fattura che non è stata emessa da sola ha una voce sotto **Da fare**; le spese previste e le esecuzioni non riuscite ne hanno una seconda. **Mostra i motivi** apre l’elenco: il cliente, il mese, il motivo e un pulsante. **Apri cliente** porta all’indirizzo mancante; tornato nell’elenco, tocchi **Emetti**. La riga scompare appena la fattura esiste. Veda [Calendario di fatturazione](help:user.money.billing.schedule).
- **Fatturato a** conta le stesse fatture della panoramica, dell’analisi dell’attività e del registro, e toglie le note di credito emesse nel mese: una fattura conta nel suo mese di fatturazione e, se non ne ha, nel mese di emissione. Il registro aperto da una cifra elenca le fatture che la compongono.
- Una nota di credito che l'attività deve non conta mai in ciò che le è dovuto: attende in **Pagare i rimborsi**.
- Ogni stato è una parola oltre che un colore: **Scade oggi**, **Pagamento ricevuto · da abbinare**, **In attesa della conferma del cliente**, **Sospesa**. Una fattura è in ritardo dal giorno dopo la scadenza: solo allora conta i giorni di ritardo e solo allora viene proposto un sollecito.
- Le sue fatture sono nelle sue finanze, in **Le mie fatture**.
- Una fattura non si modifica né si cancella: una sbagliata si corregge con una fattura sostitutiva.
- Finché l'elenco è ancora in lettura, indica **Non è ancora stato letto tutto.** al posto di un numero; conta quando c'è tutto.
- Nel menu, il numero accanto a **Fatture** conta ciò che la attende nelle fatture dell'attività. Il numero accanto a **Le mie finanze** riguarda solo il suo denaro.

**Vedi anche:** [Fatturare il mese](help:user.invoicing.month) · [Seguire una fattura](help:user.invoicing.open)

<!-- anchor: user.invoicing.month -->
### Fatturare il mese

**Destinatari:** Proprietario · Amministratore fatturazione

Il mese appena concluso ha clienti ancora da fatturare, e lei li fattura in una volta.

<p><img src="images/user-invoicing-month--review.en.jpg" width="280"></p>

*Da completare*

<details>
<summary>Schermata completa (in inglese)</summary>

<p><img src="images/user-invoicing-month.en.jpg" width="280"></p>

</details>

**Passaggi**

1. In [Fatturazione](app:/invoices), trovi **Fatturare** e il mese in **Da fare**, e tocchi il pulsante di quel mese, per esempio **Controllare aprile 2027**.
2. Legga l'elenco: ogni cliente con qualcosa da fatturare è spuntato, con il suo importo. **Tutti** spunta o toglie la spunta a tutti insieme.
3. Un cliente segnato **Da completare** dice cosa manca. Tocchi **Completa**, completi e torni indietro: il cliente viene riletto.
4. Tocchi **Emetti** con il numero e l'importo.
5. Legga cosa è successo (**Emessa**, **Attende una convalida** o **Non fatto**) e tocchi **Fatto**.

**Da sapere**

- Un mese i cui accrediti superano gli addebiti emette una nota di credito: l'attività la deve, e attende in **Pagare i rimborsi**.
- Un dato che manca alla sua attività è detto una sola volta, in alto, con un solo **Completa**; non si emette niente finché manca.
- Ciò che non è stato fatto resta in **Da fare**, e **Riprova per queste** riprova senza emettere niente due volte.
- Anche chi se n'è andato compare nell'elenco, con «Era membro fino a» e il mese, finché il suo ultimo mese non è fatturato. Che cosa si fattura per quel mese: [Terminare un'iscrizione](help:user.members.leaving).
- **Ancora su nessuna fattura** compare sopra l’elenco solo finché qualcosa di accettato dopo l’invio di una fattura non è su nessuna. **Metti sulla fattura di** con il mese lo fa per una voce, e un pulsante per tutte quelle sicure. Il giorno resta, e niente viene fatturato due volte.
- Una voce **Da controllare** è forse già sulla fattura del suo mese: guardi prima quella fattura. Quando un tocco non basta, la riga dice perché: per chi se n’è andato non arriveranno altre fatture, oppure la contabilità di quel giorno è chiusa.
- **Vedi la proforma** mostra la fattura di un cliente prima che esista.

**Vedi anche:** [La schermata Fatturazione](help:user.invoicing.hub) · [Pagare una nota di credito](help:user.invoicing.refunds)

<!-- anchor: user.invoicing.new-invoice -->
### Emettere una fattura

**Destinatari:** Proprietario · Amministratore fatturazione

Fattura un mese a un membro.

<p><img src="images/user-invoicing-new-invoice.it.jpg" width="280"></p>

**Passaggi**

1. In [Fatturazione](app:/invoices), tocchi **Nuova**. Per fatturare un mese intero, veda [Fatturare il mese](help:user.invoicing.month).
2. Scelga il **Membro** e il mese. Le posizioni derivano da ciò che è stato rilevato.
3. Attivi **Includi l'allegato dettagliato (presenze, servizi, pagamenti)** se lo desidera.
4. Tocchi **Emetti fattura**.

**Da sapere**

- Le fatture derivano dai dati rilevati e non si possono comporre a mano. L'ultima riga è il **Saldo**.
- Un mese si può fatturare una sola volta per membro e un mese ancora in corso Le segnala che le posizioni potrebbero cambiare.
- Può scegliere chi se n'è andato per i mesi in cui era membro. I mesi successivi non si fatturano qui: gli scriva una [fattura per beni o servizi](help:user.money.invoices.standalone).
- Se manca un dato obbligatorio, **Completi questi dati prima dell'emissione** lo elenca (indirizzo, partita IVA, fondamento dell'esenzione, aliquota IVA; anche il Paese dello spazio, che deve essere uno Stato membro dell'Unione europea, il Regno Unito, la Svizzera o il Canada).
- In questa versione l'emissione nell'app è disponibile per gli spazi negli Stati membri dell'Unione europea, nel Regno Unito, in Svizzera e in Canada, anche per clienti all'estero: una postazione, un ufficio o una sala porta la Sua IVA ovunque viva il cliente. Le fatture a un acquirente esente, quelle di merce per l'estero che non soddisfa [tutte le condizioni](help:user.money.goods-abroad), e un'inversione contabile senza verifica VIES valida, si emettono fuori dall'app con il Suo commercialista, e un servizio generico a un cliente estero richiede prima la sua qualità (professionista o consumatore).
- Una fattura emessa è firmata e immutabile.

**Vedi anche:** [L'assistente di chiusura mensile](help:user.invoicing.wizard)

<!-- anchor: user.invoicing.projects -->
### Seguire un progetto cliente

**Destinatari:** Proprietario · Amministratore fatturazione

Lei crea un progetto per un cliente, registra il lavoro svolto e vede quanto rende e quanto costa.

<p><img src="images/user-invoicing-project-desk.it.jpg" width="560"></p>

**Passaggi**

1. In **Vendite e incassi**, aprire [Progetti](app:/money/projects) e toccare **Nuovo progetto**.
2. Inserire il **Nome** e scegliere il **Cliente**. Un cliente che non è ancora nell'elenco si crea con **Nuovo cliente**, alla fine dell'elenco. Il resto è facoltativo.
3. Toccare **Salva**.

**Da sapere**

- **La pagina di un progetto ha tre schede.** **Panoramica**: a che punto è il progetto. **Lavoro**: tutto ciò che è stato registrato, con i pulsanti per aggiungere. **Team**: il cliente, chi guida il progetto, i membri e i fornitori. Su uno schermo ampio la pagina si apre accanto all'elenco. Finché **Traguardi del progetto** è attivo, ce n'è una quarta: [Traguardi](help:user.invoicing.project-milestones).

<p><img src="images/user-invoicing-project-overview.it.jpg" width="280"></p>

- **Che cosa dicono le cifre.** **Tempo**: lavorato fino a oggi, sulle **Ore previste**. **Budget**: pronto da fatturare, in una bozza o fatturato, sul **Budget IVA esclusa**. **Da fatturare**: ciò che può fatturare ora. **Non pagato**: fatturato e non pagato, con IVA; tutte le altre sono senza. **Ordini clienti**: a quanto ammontano gli ordini confermati di questo progetto e quanto ne è fatturato; la cifra compare appena esiste un ordine di questo tipo. **Margine**: le vendite e gli ordini clienti fatturati, meno i costi.
- Costo e margine sono visibili solo a chi ha il permesso **Registrare le fatture dei fornitori**. Se un costo è stato inserito con l'IVA, al posto del margine c'è **Non noto**.
- Una voce la cui fattura è stata annullata o interamente stornata non conta come vendita e non viene più proposta. La pagina dice quante sono.
- **Che cosa conta, e quante volte.** Una fattura fornitore che segue un ordine di acquisto del progetto è un costo appena Lei la invia; se un lavoro registrato indica la stessa fattura, conta solo il costo di quel lavoro. I documenti in un'altra valuta non sono compresi nelle cifre, salvo una fattura fornitore il cui tasso di cambio è registrato, e la pagina dice quanti mancano.
- **Documenti**, sotto le cifre, elenca gli ordini clienti, le fatture e le note di credito al cliente, gli ordini di acquisto e le fatture fornitore: prima i cinque più recenti, e **Tutti i documenti** mostra gli altri. Ognuno apre la propria pagina. Senza il permesso **Registrare le fatture dei fornitori** Lei non vede né ordini di acquisto né fatture fornitore.
- **Ordinare per il progetto.** **Nuovo ordine di acquisto**, in alto nella panoramica, apre un ordine con il **Progetto** già compilato; viene proposto a chi può ordinare, finché il progetto è aperto. In ogni bozza può scegliere Lei il **Progetto**; quelli chiusi non vengono proposti. La fattura del fornitore arriva al progetto tramite il suo ordine: lo indichi nella fattura, sotto **Ordine di acquisto**.
- La **Cronologia** mostra che cosa viene dopo e che cosa è stato fatto per ultimo. **Tutto il lavoro** apre la scheda **Lavoro**.
- Nella scheda **Lavoro**, toccare **+ Tempo**, **+ Vendita**, **+ Acquisto**, **+ Persona** o **+ Evento**. Il progetto è già scelto. Nel mezzo della Sua giornata, toccare un lavoro nel [Calendario](app:/calendar): il suo progetto si apre in questa scheda, dove si trova quel lavoro.
- **Chi fa che cosa.** Quando l'azienda ha più membri attivi, un evento e un tempo dicono chi se ne occupa. Un evento aperto di cui non si occupa nessuno riporta **ancora nessuno**. Nel modulo il campo si chiama **Chi se ne occupa**; con **Assegna** si affida un evento a un'altra persona.
- **Fatto** conserva, su un evento, il giorno in cui è stato svolto; **Riapri** lo annulla.
- **Dove si svolge un evento.** Un evento ha il campo **Luogo (facoltativo)**, per esempio «Cantiere, via del Mulino 12». Il luogo compare poi sulla riga dell'evento, nel calendario e presso il membro che se ne occupa. Quando l'evento diventa un tempo, la nota di quel tempo nomina il luogo.
- **Prenota uno spazio.** Nella scheda **Lavoro**, **Prenota uno spazio** apre la [pagina di prenotazione](help:user.reserve.book) per il progetto. Scelga lo spazio e l'orario come sempre. Quando la prenotazione è confermata, il progetto mostra un evento con il suo giorno e i suoi orari. **Prenota senza il progetto** fa solo una prenotazione. Il pulsante c'è finché le prenotazioni sono attive e Lei può farne.
- **Una prenotazione, un evento.** Un evento con uno spazio prenotato prende il giorno e gli orari dalla prenotazione: li modifichi lì, con **Apri la prenotazione**. Se la prenotazione viene annullata, l'evento resta e lo dice. Se toglie l'evento, la prenotazione resta. Chi non può vedere la prenotazione legge solo **Uno spazio è prenotato**.
- **Una prenotazione senza progetto.** Una prenotazione che attendeva una decisione, o che non è potuta entrare nel progetto, figura in **Prenotazioni senza progetto**. **Collega questa prenotazione al progetto** crea il suo evento, una volta sola anche se lo chiede più volte.
- **Già occupato?** Se inserisce un evento a un'ora in cui quella persona ha altro lavoro, il modulo indica **Anche previsto** con quel lavoro. È un avviso; può salvare comunque.
- Nella scheda **Team**, **Aggiungi al team** inserisce un membro o un fornitore, con ciò che fa. Un fornitore non riceve per questo un account. Chi può ordinare apre un **Nuovo ordine di acquisto** dalla voce di un fornitore del team; il fornitore e il progetto sono già scelti.
- **La tariffa di un membro.** Finché **Tempo dei membri** è attivo, i membri del team [registrano da sé il proprio tempo](help:user.invoicing.project-time). Nella scheda **Team**, **Imposta tariffa** dice a quale prezzo si fattura una loro ora. Senza tariffa il suo tempo conta nelle ore e non è fatturabile; una nuova tariffa vale solo per il tempo registrato da allora in poi.
- **Il tempo in attesa.** Nella scheda **Lavoro**, **In attesa di una decisione** elenca il tempo dei membri che nessuno ha ancora accettato o che è stato loro restituito. Non conta in nessun totale e non arriva su nessuna fattura. Finché c'è tempo in attesa, il progetto non si può chiudere: chi può decidere lo accetta o lo rifiuta in [Eventi](app:/events).

<p><img src="images/user-invoicing-project-waiting.it.jpg" width="280"></p>

- Scrivere un tempo come lo si dice: «2 g», «7,5 h», «1:30» o «90 min». Un giorno vale otto ore, e il campo mostra come lo ha letto, per esempio «2 giorni = 16 h». Un numero da solo indica le ore.
- Quando il lavoro è svolto da un libero professionista, scegliere il fornitore e inserire il **Costo IVA esclusa / h** accanto al prezzo. Il campo parte da quanto quel fornitore ha chiesto l'ultima volta in questo progetto, altrimenti in un altro.
- **Scegliere il lavoro per una fattura.** Toccare **Fatturare tempo e vendite** in alto nella panoramica. Tutto ciò che è pronto fino a oggi è spuntato, al massimo 100 righe; il lavoro di un giorno successivo sta sotto **Previsto per dopo**, senza spunta, e un evento pianificato non viene proposto. Sotto si trovano il **Totale senza IVA** di quanto è spuntato e la **Data della prestazione**, l'ultimo giorno spuntato. **Creare la bozza** apre la bozza; verificarla ed emetterla come ogni fattura.
- **Ciò che non si spunta resta pronto** per la prossima fattura. Anche una riga tolta dalla bozza è di nuovo pronta. Nulla viene fatturato due volte.
- **La fattura del fornitore viene preparata insieme.** Sotto il totale, una sola spunta crea una bozza di fattura per ogni fornitore il cui lavoro è spuntato, con una riga per voce. Senza questa spunta, la fattura si crea più tardi con **Creare la bozza** sulla voce.
- Questa fattura aggiunge l'IVA, all'aliquota dell'ultima fattura di quel fornitore, altrimenti alla Sua aliquota ordinaria. Confrontarla con il documento prima di inviarla. Il progetto continua a contare il costo che Lei ha inserito, anche se la fattura riporta un altro importo. Il lavoro dei fornitori e le relative fatture si vedono solo con il permesso **Registrare le fatture dei fornitori**.
- **Non fatturabile**, su un tempo o una vendita ancora da fatturare, li tiene fuori da ogni fattura; il loro costo conta comunque. Anche il modulo del tempo lo offre, per le ore che lavora per l'azienda stessa: allora non chiede alcun prezzo. **Fatturabile** annulla questa scelta; per un tempo senza prezzo ne viene prima chiesto uno. Quando il lavoro è in una bozza, nessuno dei due viene proposto.
- **Articoli in una vendita.** Se si tengono scorte, **Venduto dalle scorte**, nel modulo di una vendita, compila il nome, l'unità e il prezzo di un'unità, con o senza IVA come è indicato nell'articolo. È il prezzo fissato per il giorno della vendita: con un altro giorno viene richiesto di nuovo, a meno che Lei non abbia inserito il Suo. Gli articoli escono dalle scorte con la fattura.
- **Un prezzo con l'IVA inclusa.** Se la Sua azienda addebita l'IVA, attivi **Il prezzo include l’imposta** sotto il prezzo quando ha concordato un importo con l'IVA. La registrazione successiva comincia con la stessa scelta. La registrazione dice **IVA inclusa** accanto al prezzo; nel file e su carta è in una colonna propria, **Prezzo IVA inclusa**. Per esempio, 120 ore a 50,00 con il 20 % di IVA inclusa sono 6.000,00 in fattura, e il progetto conta 5.000,00 senza IVA. La tariffa di un membro e il prezzo di una tappa sono sempre senza IVA.
- **Chiudi progetto**, in alto nella panoramica, conclude il lavoro: non si può più aggiungere né fatturare nulla, e tutto resta leggibile. Finché c'è lavoro da fatturare o in una bozza, il progetto resta aperto e dice quanto ne manca: fatturarlo o segnarlo come **Non fatturabile**, emettere le bozze, poi chiudere. **Riapri** annulla la chiusura.
- L'**Inizio** è oggi finché non lo si cambia. Indicare la **Fine** o una **Durata** in giorni, settimane o mesi: vale l'ultima inserita e calcola l'altra. Un nuovo inizio lascia la fine dov'è.
- **Altro**, nel modulo, contiene la categoria, il **Responsabile** (un membro attivo, quando sono più di uno) e, con il permesso **Registrare le fatture dei fornitori**, il **Budget dei costi**. Se l'azienda applica l'IVA, ci sono altri due campi: il **Tipo di prestazione**, che determina l'IVA di quale Paese si applica ai clienti all'estero, e l'**Aliquota IVA** delle bozze di fattura.

<p><img src="images/user-invoicing-project-more.it.jpg" width="280"></p>

- **Lavori su un edificio all'estero.** Questi lavori sono tassati dove si trova l'edificio, non dove ha sede il cliente. Scelga **Lavori su un edificio o terreno** come **Tipo di prestazione** e compare un campo per il paese: **Paese dell’edificio**. Parte dal Suo paese; in patria non cambia nulla. Per un altro paese, attivi **Il cliente deve l’IVA in questo paese** quando sa che è così. Le bozze di fattura del progetto riprendono entrambi i dati.
- **Un esempio.** Un imbianchino di Colonia tinteggia un ufficio a Strasburgo per un'impresa francese, per 1.200,00 IVA esclusa. Sceglie la Francia e attiva **Il cliente deve l’IVA in questo paese**. La fattura è di 1.200,00, senza IVA.
- **Non confermato, o un cliente privato.** Il progetto si può salvare, ma la sua fattura non viene emessa. Lo confermi sulla riga, oppure corregga il paese. A un cliente privato non si può fatturare così: forse deve registrarsi ai fini IVA in quel paese. L'app non La registra da nessuna parte e non indica alcuna aliquota di un altro paese. In caso di dubbio, chieda a un commercialista prima di fatturare.
- **Un altro cliente, un altro paese o un altro tipo di prestazione** annulla la conferma. Verifichi di nuovo e la riattivi.
- **Nuova categoria**, sotto **Altro**, crea una categoria, per chi può modificare le impostazioni dell'azienda. Per aggiungerne o rinominarne una più tardi, aprire **Impostazioni**, poi **Dati anagrafici**, poi **Categorie di servizi**. Un progetto precedente conserva le sue parole finché non si sceglie una categoria.
- Per modificare un progetto, toccare **Modificare il progetto** nella panoramica. Se la modifica viene rifiutata, per esempio perché un nuovo periodo lascerebbe fuori lavoro registrato, il modulo dice perché e conserva quanto inserito.
- **Quando nel frattempo qualcun altro ha modificato il progetto.** Le modifiche a campi diversi valgono entrambe. Se avete modificato lo stesso campo, il modulo lo nomina e non salva nulla. Toccare di nuovo **Salva** perché valga quanto inserito, oppure **Ricarica il progetto** per vedere com'è ora; quanto inserito va allora perso.

**Vedi anche:** [Emettere una fattura](help:user.invoicing.new-invoice)

<!-- anchor: user.invoicing.project-time -->
### Registrare il Suo tempo su un progetto

**Destinatari:** Membro · Amministratore · Proprietario

Ha lavorato a un progetto e le Sue ore devono contare per esso. Le misura con il cronometro o le inserisce Lei, e vede se sono state accettate. La pagina non Le mostra né tariffe né clienti.

<p><img src="images/user-invoicing-project-time.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Tempo](app:/time) nel menu e tocchi **Avvia**.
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
- **Chi può registrare.** **Tempo** è nel menu finché **Tempo dei membri** è attivo in [Funzionalità](app:/features), per chi ha il diritto **Registrare il proprio tempo sui progetti**. Il modulo offre i progetti aperti il cui team La nomina. Se lì non ha una tariffa, il modulo dice che questo tempo viene registrato come non fatturabile; chi segue il progetto può dargli un prezzo più tardi. Se emette Lei le fatture, non deve chiedere a nessuno: se nessun progetto aperto La nomina, **Aggiungimi** nella pagina La inserisce in uno con la Sua tariffa, oppure **Nuovo progetto** crea il primo. Se manca solo la tariffa, il modulo offre **Imposta tariffa** accanto a questa riga, e ciò che ha scritto o cronometrato resta.
- **Una sala per il Suo lavoro.** **Prenota uno spazio** nella pagina **Tempo** apre la [pagina di prenotazione](help:user.reserve.book); la Sua prenotazione figura poi in **I miei incarichi**. **Collega questa prenotazione a un progetto** fa lo stesso per una prenotazione precedente. Il tempo che ne registra prende il giorno e gli orari dalla prenotazione.
- **Che cosa rifiuta il modulo.** Un giorno che deve ancora venire, un giorno fuori dalle date del progetto e più di 24 ore in una voce. Lo dice al campo, prima di inviare qualcosa.
- **Finché non è accettato.** In **Il mio tempo** dice **In attesa di una decisione**; **Ritira** lo restituisce a Lei. Anche un tempo rifiutato, o a cui nessuno risponde per sette giorni, torna a Lei: dice **Non conta ancora: lo corregga o lo rimuova**, con il motivo se è stato dato. Tocchi **Correggi e invia di nuovo** o **Rimuovere**: fino ad allora non conta.
- **Accettato**, il tempo conta per il progetto e Lei non può più modificarlo. Se la Sua attività non chiede alcuna decisione, il Suo tempo è accettato appena lo salva.

**Vedi anche:** [Accettare o rifiutare una richiesta](help:user.collaborate.accept) · [Seguire un progetto cliente](help:user.invoicing.projects)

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
- La pianificazione contiene attività e tappe. Un evento con il suo giorno e il suo **Luogo (facoltativo)**, come una riunione di cantiere, si trova nella scheda **Lavoro** e nel [Calendario](app:/calendar).
- Una tappa può portare il giorno che ha promesso: **Promesso per il**. Se slitta, il diagramma continua a mostrare quel giorno. La **Fine** del progetto è la sua **Scadenza** nel diagramma.
- Quando un'attività è fatta, inserisca **Iniziata davvero il** e **Finita davvero il**: ciò che l'attende è pianificato da questi giorni.
- La pianificazione c'è non appena **Pianificazione dei progetti** è attiva, in [Funzionalità](app:/features). **Salva come file di calendario** passa i suoi giorni a Outlook, Calendario Apple o Google Calendar.

**Vedi anche:** [Seguire un progetto cliente](help:user.invoicing.projects) · [Giorno, settimana, mese ed elenco nel Calendario](help:user.reserve.calendar-views)

<!-- anchor: user.invoicing.project-milestones -->
### Traguardi e prezzi fissi

**Destinatari:** Proprietario · Amministratore fatturazione

Ha concordato con un cliente che cosa consegna un progetto ed entro quando, forse ogni parte a un prezzo fisso. I traguardi dicono quanto è consegnato e portano il prezzo su una fattura quando la parte è finita.

**Passaggi**

1. Attivi **Traguardi del progetto** in [Funzioni](app:/features). La pagina di un progetto ha allora la scheda **Traguardi**.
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

**Vedi anche:** [Seguire un progetto cliente](help:user.invoicing.projects) · [Pianificare un progetto](help:user.invoicing.project-schedule)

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
- **Su tutti i progetti**, l'[Analisi aziendale](app:/bi) mostra **Ore sui progetti** e **Margine dei progetti** per il periodo scelto; una riga porta al suo progetto. Il margine richiede i permessi di vedere le finanze e di registrare le fatture dei fornitori. Lì una fattura conta per intero, anche le sue righe scritte a mano: il margine può quindi differire da quello della pagina del progetto.

**Vedi anche:** [Seguire un progetto cliente](help:user.invoicing.projects) · [Traguardi e prezzi fissi](help:user.invoicing.project-milestones) · [Registrare il proprio tempo](help:user.invoicing.project-time)

<!-- anchor: user.invoicing.open -->
### Seguire una fattura

**Destinatari:** Proprietario · Amministratore fatturazione

Apre una fattura e vede a che punto è, cosa è successo e l'unica cosa da fare ora.

<p><img src="images/user-invoicing-open--history.en.jpg" width="280"></p>

*Cosa è successo*

<details>
<summary>Schermata completa (in inglese)</summary>

<p><img src="images/user-invoicing-open.en.jpg" width="280"></p>

</details>

**Passaggi**

1. In [Fatturazione](app:/invoices), tocchi un cliente e poi la fattura (oppure la tocchi nell'elenco per **Fatture**).
2. Legga in alto cosa resta da pagare sul totale e la scadenza, oppure **Pagata per intero**.
3. Legga **Cosa è successo**: l'emissione, se e quando è stata inviata per e-mail, la scadenza, ogni sollecito, un pagamento dichiarato dal cliente, il pagamento.
4. Usi l'azione in basso: **Pagamento ricevuto**, condividere il sollecito con il suo livello, **Conferma il pagamento**, **Abbina il pagamento** o **Rimborsare**.
5. Tocchi **Altro** per il PDF (**Vedi il PDF**, **Scarica il PDF**, **Condividi il PDF**), **Sospendi i solleciti**, **Abbina un pagamento** e le **Correzioni**: **Correggi con una fattura sostitutiva**, **Annulla questa fattura, emessa per errore**, **Stralcia il resto**.

**Registrare un pagamento.** Il cliente paga al banco o il denaro è sul suo conto: tocchi **Pagamento ricevuto** sulla fattura. L'**Importo** è ciò che resta da pagare, il **Giorno** è oggi; li cambi se era diverso, ma il giorno non è mai dopo oggi. Il pagamento conta in quel giorno, anche nella dichiarazione IVA, finché il mese è aperto e la sua dichiarazione non è presentata; altrimenti conta da oggi. Non conta mai prima del giorno della fattura. Scelga la **Modalità di pagamento**: **Contanti**, **Carta**, **Bonifico**, **Assegno** o un'altra; quella concordata sulla fattura, o l'ultima usata, è già scelta. Tocchi **Aggiungi una nota** se serve, poi **Salva**. La fattura di un ordine si paga allo stesso modo, sulla sua pagina.

**Una parte, o più del dovuto.** Prima di salvare, il modulo dice a che cosa porta l'importo: **La fattura è pagata**, quanto resta da pagare o quanto resta come credito del cliente. Dopo una parte, **Pagamento ricevuto** resta sulla pagina per il resto. Un credito paga un'altra fattura quando lei lo abbina.

**Quando il pagamento attende.** Senza una regola di convalida per i pagamenti, un pagamento che lei registra per un cliente conta subito. Con una regola può attendere: la pagina dice allora **In attesa della conferma del cliente** oppure, se il cliente non ha un accesso, **Attende una seconda approvazione**. La seconda persona lo trova sotto **In attesa della sua conferma**, vedere [Accettare o rifiutare una richiesta](help:user.collaborate.accept). Un pagamento sulla sua propria fattura attende qualcun altro, che tocca **Conferma il pagamento** o **Non ricevuto** sulla fattura; se lei è proprietario e la regola dice **La proprietà può convalidare il proprio** e chiede una sola persona, o se nessun altro può decidere, conta subito. Finché un pagamento attende, su quella fattura non se ne può registrare un altro.

**Da sapere**

- **Via e-mail** invia la fattura all'indirizzo della scheda di fatturazione del cliente. Se non ne riporta nessuno, va all'indirizzo dell'account del cliente o, per un membro senza account, a quello del profilo che lei tiene per lui. **Invia di nuovo** la invia ancora una volta, all'indirizzo che vi figura in quel momento. I solleciti vanno allo stesso indirizzo. Un'e-mail accettata dal fornitore non prova che sia stata letta.
- Se la pagina dice che il cliente non ha un indirizzo, o che un indirizzo non è completo, **Inserisci l'indirizzo e-mail** apre la scheda in cui si inserisce. Un cliente con un account tiene aggiornato da sé il proprio indirizzo.
- Dal lato di prova la fattura arriva a Lei, non al cliente, e la pagina lo dice prima dell'invio: veda [A che cosa serve uno spazio di prova](help:user.advanced.test-space).
- Sospesa, nessun sollecito parte finché non la riattiva.
- Finché un altro pagamento attende l'approvazione, nessun sollecito parte, né condiviso né via e-mail, e **Stralcia il resto** non è proposto. La pagina dice perché. Rifiuti il pagamento, e tornano entrambi.
- La sostituzione o l'annullamento sono proposti finché niente è abbinato alla fattura, **Stralcia il resto** appena una parte è stata pagata. Una fattura non si modifica mai. Se la sua merce è uscita, l'annullamento chiede dove si trova: veda [La merce di una fattura annullata](help:user.money.invoices.goods-cancelled).
- Un cliente che dice di aver pagato attende la sua risposta: controlli la banca, poi **Conferma il pagamento** o **Non ricevuto**. Solo chi può deciderlo adesso ha questi pulsanti; gli altri leggono **Attende una seconda approvazione**.
- **Quando un pagamento approvato non salda la sua fattura.** Legge subito quale fattura resta aperta e perché: del pagamento non restava nulla, il pagamento è in un'altra valuta, oppure la fattura era già abbinata, annullata o parte di un'altra. Finché la fattura attende, compare anche in [Cosa la aspetta](app:/attention), anche per un pagamento online, e sulla sua pagina, dove **Abbina il pagamento** apre i pagamenti del cliente. Lo vede lì solo chi può emettere fatture.
- **Regole fiscali applicate**, ripiegato sotto gli importi, nomina le regole fiscali datate con cui è stata fatta la fattura o la nota di credito: la regola, il giorno in cui inizia la sua versione e il giorno per cui è stata letta. Una nota di credito nomina quelle della fattura che corregge. Un documento più vecchio non ha questa parte. Per stampare le righe, metta il campo `tax_rules` nel suo modello di fattura; nessun modello pronto le stampa.

**Vedi anche:** [Condividere i solleciti](help:user.invoicing.reminders) · [Abbinare un pagamento ricevuto](help:user.invoicing.payments)

<!-- anchor: user.invoicing.reminders -->
### Condividere i solleciti

**Destinatari:** Proprietario · Amministratore fatturazione

Nel suo spazio i solleciti si condividono a mano, e alcuni sono dovuti.

<p><img src="images/user-invoicing-reminders--queue.en.jpg" width="280"></p>

*Solleciti da condividere*

<details>
<summary>Schermata completa (in inglese)</summary>

<p><img src="images/user-invoicing-reminders.en.jpg" width="280"></p>

</details>

**Passaggi**

1. In [Fatturazione](app:/invoices), trovi **Condividere i solleciti a mano** in **Da fare** e tocchi **Condividere i solleciti**.
2. Ogni riga nomina il cliente, l'importo e il ritardo, con il suo livello (Sollecito 1, …). **Anteprima** mostra la lettera.
3. Tocchi **Condividi** su una riga e invii la lettera come preferisce; il pulsante sotto l'elenco condivide la successiva.
4. Se il cliente ha un indirizzo e-mail, **Invia per e-mail** lo invia; un pulsante alla fine invia per e-mail ogni riga che ha un indirizzo.
5. Tocchi **Fatto** quando l'elenco dice cosa è stato condiviso.

**Da sapere**

- Un sollecito è registrato sulla sua fattura solo quando è stato davvero condiviso o inviato. Una condivisione chiusa non registra niente.
- Se del denaro ricevuto non è ancora assegnato, l'elenco le chiede di verificarlo prima (**Da verificare prima: denaro ricevuto e non assegnato**): il cliente potrebbe aver pagato.
- Quando i solleciti partono da soli, questa voce non è in **Da fare**; **Regole** stabilisce come funzionano.
- **Abbina** apre i pagamenti di quel cliente come pagina sopra i solleciti; Indietro torna a questi, come li ha lasciati.

**Vedi anche:** [Regole di sollecito](help:user.money.reminders.rules) · [Solleciti automatici](help:user.money.reminders.automatic)

<!-- anchor: user.invoicing.payments -->
### Abbinare un pagamento ricevuto

**Destinatari:** Proprietario · Amministratore fatturazione

Un pagamento è già sul conto del cliente, per esempio dall'estratto conto, e lei indica quali fatture paga. Per registrare il denaro che arriva per una fattura, usi **Pagamento ricevuto** sulla fattura: vedere [Seguire una fattura](help:user.invoicing.open).

<p><img src="images/user-invoicing-payments--payment.en.jpg" width="280"></p>

*Pagamenti da abbinare*

<p><img src="images/user-invoicing-payments--assignment.en.jpg" width="280"></p>

*Assegna alle fatture*

<details>
<summary>Schermata completa (in inglese)</summary>

<p><img src="images/user-invoicing-payments.en.jpg" width="280"></p>

</details>

**Passaggi**

1. In [Fatturazione](app:/invoices), trovi **Abbinare i pagamenti** in **Da fare** e tocchi **Abbinare i pagamenti**, poi **Abbina** sul cliente.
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

**Vedi anche:** [Seguire una fattura](help:user.invoicing.open) · [La pagina di un cliente e il suo estratto conto](help:user.invoicing.customer)

<!-- anchor: user.invoicing.refunds -->
### Pagare una nota di credito

**Destinatari:** Proprietario · Amministratore fatturazione

L'attività deve del denaro a un cliente per una nota di credito, e lei registra che gli è stato rimborsato.

<p><img src="images/user-invoicing-refunds--refund.en.jpg" width="280"></p>

*L’attività deve questo rimborso*

<details>
<summary>Schermata completa (in inglese)</summary>

<p><img src="images/user-invoicing-refunds.en.jpg" width="280"></p>

</details>

**Passaggi**

1. In [Fatturazione](app:/invoices), trovi **Pagare i rimborsi** in **Da fare** e tocchi **Pagare i rimborsi**.
2. Tocchi il cliente e poi la nota di credito: indica **Rimborso dovuto** e **L’attività deve questo rimborso**.
3. Tocchi **Rimborsare**, controlli importo, giorno e modalità, poi tocchi **Rimborsare**. [Rimborsare una nota di credito](help:user.money.invoices.pay-back) spiega il modulo.

**Da sapere**

- Una nota di credito non conta mai in **Da incassare**.
- Una volta rimborsato tutto, la nota di credito indica **Rimborsata** e lascia **Da fare**.

**Vedi anche:** [Fatturare il mese](help:user.invoicing.month)

<!-- anchor: user.invoicing.customer -->
### La pagina di un cliente e il suo estratto conto

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole tutto su un cliente: cosa deve, le sue fatture e un estratto conto da inviargli.

<p><img src="images/user-invoicing-customer--balance.en.jpg" width="280"></p>

*Deve*

<p><img src="images/user-invoicing-customer--story.en.jpg" width="280"></p>

*Storia*

<details>
<summary>Schermata completa (in inglese)</summary>

<p><img src="images/user-invoicing-customer.en.jpg" width="280"></p>

</details>

**Passaggi**

1. In [Fatturazione](app:/invoices), tocchi il cliente.
2. Legga cosa **Deve**, oppure **Niente da pagare**, e l'eventuale credito: pagamenti che nessuna fattura ha ancora preso. Ciò che tiene di una fattura annullata vi figura come **Consegnato, non fatturato**: veda [La merce di una fattura annullata](help:user.money.invoices.goods-cancelled).
3. Legga le **Fatture** e la **Storia**: emissioni, pagamenti, solleciti condivisi, pagamenti dichiarati.
4. Tocchi **Estratto conto** per le partite aperte a oggi, oppure **Estratto conto di un periodo** per i movimenti tra due date con il saldo iniziale e finale.

**Da sapere**

- Un estratto conto è in una sola valuta; se ce ne sono più, sceglie lei quale.
- Se non c'è niente di aperto, non c'è un estratto conto a oggi da stampare.
- In un estratto conto di un periodo, i saldi precedenti al primo giorno registrato sono ricostruiti dai dati di oggi, e l'estratto lo dice.
- Un pagamento figura nel giorno in cui è arrivato il denaro. Perciò l'estratto di un giorno precedente, stampato di nuovo, può mostrare un pagamento registrato da allora.

**Vedi anche:** [Abbinare un pagamento ricevuto](help:user.invoicing.payments)

<!-- anchor: user.invoicing.wizard -->
### L'assistente di chiusura mensile

**Destinatari:** Proprietario · Amministratore fatturazione

Un unico percorso guidato per la routine del denaro: emettere, inviare, sollecitare, registrare i pagamenti, abbinare e chiudere.

<p><img src="images/user-invoicing-wizard.it.jpg" width="280"></p>

**Passaggi**

1. In [Fatturazione](app:/invoices), tocchi **Altro** e **Assistente di chiusura mensile** (oppure apra l'[Assistente di fatturazione](app:/invoicing/wizard)).
2. Scelga il ciclo: **Inizio mese** (abbonamenti che i membri pagano in anticipo, per il mese a venire) o **Fine mese** (utilizzo, consumi e addebiti extra del mese appena concluso). La data ne propone uno.
3. Segua i passaggi: **Revisione**, **Emetti**, **Invia**, **Sollecita**, **Pagamenti**, **Abbina**, **Chiudi**, **Riepilogo**.
4. Tocchi **Avanti** a ogni passaggio e **Fine** alla fine.

**Da sapere**

- Può deselezionare un membro per escluderlo da un lotto; i membri già coperti risultano come completati.
- **Riepilogo** elenca ciò che il ciclo ha fatto, ciò che è ancora aperto e a chi tocca.
- Un passaggio senza nulla da fare lo dice.

**Vedi anche:** [La schermata Fatturazione](help:user.invoicing.hub) · [Raggruppare le fatture](help:user.invoicing.settlement)

<!-- anchor: user.invoicing.settlement -->
### Raggruppare le fatture in una sola

**Destinatari:** Proprietario · Amministratore fatturazione

Un membro ha più fatture aperte e dovrebbe pagarne una sola.

<p><img src="images/user-invoicing-settlement.it.jpg" width="280"></p>

**Passaggi**

1. In [Fatturazione](app:/invoices), tocchi **Altro** e **Raggruppare le fatture in una**.
2. Scelga almeno due fatture aperte dello stesso membro.
3. Confermi. Le viene chiesto se allegare le fatture raggruppate.

**Da sapere**

- La nuova fattura è quella dovuta e sollecitata. Gli originali restano leggibili dietro di essa.
- Righe e IVA vengono riportate; la dichiarazione IVA conta gli originali una sola volta.
- Un ordine la cui fattura è raggruppata mostra il pagamento della nuova fattura e vi conduce. Un pagamento si registra sulla nuova fattura, non sugli originali, e per un originale non parte alcun sollecito. In **Le mie attività** la nuova fattura conta tra quelle non pagate e scadute, gli originali non più.
- Anche ciò per cui una fattura è stata emessa segue la nuova fattura: quando questa è pagata per intero, un pass è valido, un appuntamento che attendeva il suo acconto è confermato e un posto in un corso è prenotato. Un pagamento parziale non cambia ancora nulla.

**Vedi anche:** [Fatture aperte](help:user.invoicing.open)

<!-- anchor: user.invoicing.shared-expense -->
### Ripartire una spesa condivisa

**Destinatari:** Proprietario · Amministratore fatturazione

Un costo condiviso dalla comunità viene diviso tra i membri.

<p><img src="images/user-invoicing-shared-expense.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Le mie finanze](app:/money) e tocchi **Ripartisci una spesa**, accanto a **Acquisti**.
2. Descriva **La spesa**, poi scelga **Ripartire per**: **Quote uguali**, **Abbonamento**, **Utilizzo** o **Chiave personalizzata**.
3. Controlli le **Quote**, deselezioni chi vuole **Escludere** e tocchi **Registra le quote**.

**Da sapere**

- Una volta contabilizzate (dopo la convalida, se una regola la richiede), le quote finiscono come righe nella prossima fattura di utilizzo di ciascun membro.
- **Storno — restituire come note di credito** restituisce il denaro.
- **Ricorda questa regola** ripropone la regola modificata il mese successivo.

**Vedi anche:** [L'assistente di chiusura mensile](help:user.invoicing.wizard)

<!-- anchor: user.money.reminders.rules -->
### Regole di sollecito

**Destinatari:** Proprietario · Amministratore fatturazione

Decide quando e con quale frequenza si sollecita una fattura scaduta.

<p><img src="images/user-money-reminders-rules.it.jpg" width="280"></p>

**Passaggi**

1. In [Fatturazione](app:/invoices), tocchi **Altro** e **Regole di sollecito**.
2. Imposti **Numero di livelli di sollecito**, **Giorni per pagare prima del primo promemoria** e **Giorni tra i solleciti**.
3. Tocchi **Salva**.

**Da sapere**

- I solleciti stampano le menzioni di pagamento che ha impostato.
- Un sollecito viene registrato sulla fattura e appare come badge **Sollecitato**.

**Vedi anche:** [Solleciti automatici](help:user.money.reminders.automatic) · [Condizioni di pagamento](help:user.money.legal.payment-terms)

<!-- anchor: user.money.reminders.automatic -->
### Solleciti automatici

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole che i solleciti partano da soli.

<p><img src="images/user-money-reminders-automatic.it.jpg" width="280"></p>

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

**Vedi anche:** [Regole di sollecito](help:user.money.reminders.rules)

<!-- anchor: user.invoicing.register -->
### Il registro fatture

**Destinatari:** Proprietario · Amministratore fatturazione

Tutte le fatture in un unico elenco ordinabile.

<p><img src="images/user-invoicing-register.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Registro fatture](app:/invoice-register).
2. Scelga l'**Anno** o **Tutti gli anni**.
3. Ordini per **Numero**, **Data**, **Nome** o **Importo**; il totale è in fondo.

**Da sapere**

- I membri vedono le proprie; chi emette fatture vede quelle dello spazio.
- L'esportazione contabile parte da qui.

**Vedi anche:** [Esportazioni contabili](help:user.invoicing.accounting-export)

<!-- anchor: user.money.accounting-journals -->
### I suoi registri contabili

**Destinatari:** Proprietario

Il software del suo commercialista conosce i suoi registri con codici propri, e lei vuole che ogni esportazione li usi.

<!-- image: user-money-accounting-journals -->

**Passaggi**

1. Apra [Contabilità e IVA](app:/money/accounting) e tocchi **Registri contabili**.
2. Per **Vendite**, **Banca**, **Acquisti** e **Operazioni diverse**, inserisca il **Codice** e la **Descrizione** che usa il suo commercialista.
3. Tocchi **Salva**. **Usa i codici standard** rimette i codici standard del paese.

**Da sapere**

- Ogni esportazione contabile dell'app li usa: il FEC, il giornale generico, i libri mastri SAF-T e i libri stampati.
- Un codice non ha a capo, tabulazioni né |, e due registri non condividono mai un codice; il modulo dice quale campo correggere.
- Un codice cambiato cambia anche i numeri di registrazione di un periodo esportato di nuovo.
- Gli invii a Pennylane e Business Central usano anche questi codici; il giornale deve esistere lì con lo stesso codice.

**Vedi anche:** [Esportazioni contabili](help:user.invoicing.accounting-export)

<!-- anchor: user.invoicing.accounting-export -->
### Esportazioni contabili

**Destinatari:** Proprietario · Amministratore fatturazione

Consegna al Suo commercialista le fatture e i pagamenti dell'anno.

I file creati dai libri contengono le giornate chiuse della cassa. L’elenco per il Suo commercialista (CSV) ha una riga per ogni giornata chiusa e aliquota IVA e una per ogni correzione; una fattura pagata alla cassa vi compare una sola volta, come fattura. Gli altri file creati dalle fatture non contengono nessuna vendita alla cassa: prima che Lei scelga un file, l’app dice quante ne mancano e il loro totale. Una giornata che Lei non ha chiuso non è ancora nei libri né nell’elenco, e la cartella per il Suo commercialista lo dice. Se Lei vende solo alla cassa, ottiene comunque i Suoi file: riguardano l’anno più recente con una fattura o una vendita alla cassa.

<p><img src="images/user-invoicing-accounting-export.it.jpg" width="280"></p>

**Passaggi**

1. Apra [Registro fatture](app:/invoice-register) e tocchi **Esportazione contabile**.
2. In **Esportazione contabile**, scelga un formato, come **FEC (Francia, richiesto in caso di verifica)**, **SAF-T (XML, internazionale)**, **CSV contabile**, **Pista di controllo** o **Archivio dell'esercizio (zip)**. L'elenco dipende dal Suo Paese; alcuni Paesi aggiungono i propri, come **DATEV (Buchungsstapel)**.
3. In **Prima di salvare**, legga la verifica, poi tocchi **Salva file e rapporto**. Se tiene i libri in DesKilo, il CSV contabile mostra prima [se l'anno quadra](help:user.money.accounting.period-check).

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

**Vedi anche:** [Conto IVA](help:user.money.vat.account) · [Il registro fatture](help:user.invoicing.register)

<!-- anchor: user.money.accounting.period-check -->
### Il periodo quadra?

**Destinatari:** Proprietario · Amministratore fatturazione

Prima che le cifre arrivino al Suo commercialista, vede se un periodo quadra: quanto dovevano i clienti all'inizio, che cosa è cambiato e quanto devono alla fine.

Ciò che Lei vende alla cassa non è ancora verificato qui. Accanto al risultato, anche quando tutto torna, Lei legge quante vendite mancano e il loro totale; il rapporto di giornata ha le cifre per i libri.

**Passaggi**

1. Apra [Contabilità e IVA](app:/money/accounting) e vada a **Il periodo quadra?**.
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
- Un proprietario chiude un periodo in **Periodi contabili** con **Chiudere un periodo**, quando il suo ultimo giorno è finito nella Sua attività: un mese si può chiudere dal primo giorno del successivo. Il primo giorno si apre dopo l’ultimo periodo chiuso, e ieri è l’ultimo giorno che può scegliere.
- Il controllo mostra soltanto. Non corregge nulla e non registra nulla.
- Con più sedi, le registrazioni e le esportazioni riguardano solo la sede scelta. Le altre parti riguardano tutta l'attività.

**Vedi anche:** [Esportazioni contabili](help:user.invoicing.accounting-export) · [Trasferimenti](help:user.invoicing.transfers)

<!-- anchor: user.invoicing.transfers -->
### Trasferimenti: il collegamento digitale con il Suo sistema contabile

**Destinatari:** Proprietario · Amministratore fatturazione

Tiene i Suoi registri IVA in un altro sistema contabile e deve mostrare come vi sono arrivate le cifre, per esempio per il Making Tax Digital britannico.

**Passaggi**

1. Apra [Contabilità e IVA](app:/money/accounting) e tocchi **Sistemi contabili**.
2. Legga **Trasferimenti**: ogni file consegnato e ogni documento inviato a una connessione nel periodo, ciascuno con lo SHA-256 di ciò che è stato trasmesso.
3. Consegni il **CSV contabile** al Suo commercialista. Il suo `report.json` cita l'elenco dei Trasferimenti dell'anno.

**Da sapere**

- Un collegamento digitale è un file o un invio tramite connessione registrato in **Trasferimenti**. Ribattere le cifre a mano nell'altro sistema non è un collegamento digitale.
- Lo SHA-256 prova che il file ricevuto dall'altro sistema è quello consegnato da DesKilo.
- Un elenco vuoto dice «In questo periodo non è stato consegnato né inviato nulla.»

**Vedi anche:** [Esportazioni contabili](help:user.invoicing.accounting-export) · [Dove sono conservate le scritture](help:user.invoicing.records-location)

<!-- anchor: user.invoicing.accounting-maps -->
### Collegare i vostri record al sistema contabile

**Destinatari:** Proprietario · Amministratore fatturazione

Consegna documenti a Pennylane o a Business Central, e l'altro sistema deve sapere quale dei suoi conti, codici IVA e clienti rappresenta ciascuno dei Suoi record.

**Passaggi**

1. Apra [Contabilità e IVA](app:/money/accounting), tocchi **Sistemi contabili** e poi le corrispondenze della connessione.
2. Tocchi **Aggiungi una corrispondenza** e scelga **Che cosa si associa**: un conto, un codice IVA, un cliente o un articolo.
3. Scelga il record dalla Sua contabilità: il **Ruolo nella contabilità** del Suo piano dei conti, l'**Aliquota IVA** o il **Membro, sede o fornitore**.
4. Indichi il **Codice nel sistema** (o il suo identificativo) usato dall'altro sistema e salvi.

**Da sapere**

- Non digita mai una chiave. L'app la ricava dal record scelto: un record rinominato mantiene il suo collegamento.
- Un'aliquota IVA mantiene il collegamento quando cambia la sua percentuale; un documento viene consegnato con il codice dell'aliquota in vigore alla sua data.
- Un ruolo viene proposto solo se il Suo piano dei conti ha un conto dietro di esso.
- Un collegamento il cui record è stato dismesso, eliminato o mai trovato compare con **Dismesso — da collegare di nuovo**, **Non esiste più — da collegare di nuovo** o **Non collegato a un record — scegline uno**. Resta letto durante le consegne; lo apra e scelga un record per collegarlo di nuovo.

**Vedi anche:** [Trasferimenti: il collegamento digitale con il Suo sistema contabile](help:user.invoicing.transfers)

<!-- anchor: user.invoicing.chart-of-accounts -->
### La contabilità

**Destinatari:** Proprietario · Amministratore fatturazione

Tiene i conti in DesKilo, o li tiene il suo commercialista, e vuole i file dell’anno con ogni documento.

**Passaggi**

1. Apra [Contabilità](app:/money/accounting/chart) in **Cassa e contabilità**, o dalla sua scheda nella pagina **Dati di base**. La pagina mostra quattro passi con il loro stato e si apre al primo da fare. Con più sedi, scelga la sede nella barra.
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

1. Apra [Contabilità](app:/money/accounting/chart) e scelga **Commissioni dei fornitori di pagamento**. Un fornitore senza scelta mostra **Da fare**.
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

**Vedi anche:** [Il periodo quadra?](help:user.money.accounting.period-check) · [La contabilità](help:user.invoicing.chart-of-accounts)

<!-- anchor: user.invoicing.records-location -->
### Dove sono conservate le scritture

**Destinatari:** Proprietario · Amministratore fatturazione · Operatore

Alcuni paesi stabiliscono dove un'impresa conserva i suoi libri, e vuole sapere che cosa indica l'app per i Suoi.

**Passaggi**

1. Apra [Contabilità](app:/money/accounting/chart) e scelga **Chi tiene i conti**.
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
- **La dichiarazione IVA e la dichiarazione francese delle vendite contengono le vendite alla cassa**, anche quelle di una giornata che nessuno ha chiuso. Quella francese le riporta per giorno, per beni o servizi e per aliquota, con il numero degli scontrini, e il denaro incassato per i servizi. Uno scontrino per un’impresa ferma la dichiarazione e viene nominato: annulli la vendita alla cassa e faccia una fattura al suo posto. La dichiarazione della sales tax degli Stati Uniti non contiene nulla della cassa, perché uno scontrino non indica a quale stato né a quale autorità fiscale spetta la sua imposta. La sua pagina e il file che Lei salva indicano numero e somma delle vendite e delle correzioni che mancano, oppure dicono che non è stato possibile contarle. Un’impresa che riscuote la sales tax e non applica l’IVA trova il periodo e il foglio nel menu, in **Dichiarazione IVA**.

**Vedi anche:** [Trasferimenti: il collegamento digitale con il Suo sistema contabile](help:user.invoicing.transfers)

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

**Vedi anche:** [Esportazioni contabili](help:user.invoicing.accounting-export)

<!-- anchor: user.invoicing.bi -->
### Analisi aziendale

**Destinatari:** Proprietario · Amministratore fatturazione

Guarda come funziona lo spazio.

**Passaggi**

1. Apra [Analisi aziendale](app:/bi), oppure **Reportistica** nel menu.
2. Scelga la **Durata del periodo** (**Settimana**, **Mese**, **Trimestre**, **Anno**), un confronto e, dove previsto, un raggruppamento.
3. Legga le analisi per area, come **Finanze** (**Fatturato**, **Incassato**) e **Spazi e capacità**.
4. Salvi una vista sotto **Viste**, oppure tocchi **Esporta in PDF**.

<p><img src="images/user-invoicing-bi--week.it.jpg" width="280"></p>

**Analisi mostrate** sceglie quali analisi mostra la pagina e in che ordine: spunti quelle che vuole e trascini la maniglia di una riga per spostarla (le frecce accanto fanno lo stesso da tastiera). La Sua scelta viene ricordata per Lei in questo spazio, su qualsiasi dispositivo, e si riapre la volta successiva; un indirizzo che nomina analisi, o una vista che apre, prevale per quella visita. **Torna allo standard** la cancella.

**Da sapere**

- Vede solo le analisi che ha il permesso di leggere.
- Fatturato è tutto ciò che l’attività ha fatturato, lo stesso importo in ogni pagina. Una fattura conta nel suo mese di fatturazione; una senza mese di fatturazione, come una fattura singola o quella di un ordine, nel mese di emissione. Una nota di credito è detratta nel mese di emissione, e la riga sotto la cifra la nomina; un mese in cui si è solo accreditato è sotto lo zero. Una fattura annullata e la sua nota di credito non contano.
- Le cifre dei mesi passati possono cambiare con questa regola: prima, alcune pagine tralasciavano una fattura senza mese di fatturazione.
- Incassato sono i pagamenti abbinati alle fatture. Non è un utile: nelle cifre non ci sono costi.
- Ciò che Lei ha venduto alla cassa sta su una riga a parte sotto **Fatturato**, tolte le correzioni, e ciò che la cassa ha incassato sotto **Incassato**. Nessuno dei due è aggiunto alla cifra. Una fattura pagata alla cassa è in **Incassato** e non nella riga.
- Il periodo in corso è parziale; le sue cifre cambiano ancora.
- Sotto una cifra c'è al massimo una riga: quella che ne cambia il significato, per esempio che il periodo non è finito o che qualcosa non è contato.
- **Come si conta**, in fondo alla pagina, apre tutto il resto: prima, una sola volta, ciò che le cifre hanno in comune, poi le note proprie di ogni cifra sotto il suo nome. Il PDF stampa le note con ogni cifra.

**Vedi anche:** [La schermata Fatturazione](help:user.invoicing.hub)

<!-- anchor: user.invoicing.bi-classes -->
### Le lezioni nell'analisi

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole sapere quanto erano piene le lezioni, che cosa hanno reso e per quanto tempo ha insegnato ogni insegnante.

**Passaggi**

1. Apra [Analisi aziendale](app:/bi) e scelga il periodo. **Settimana** va da lunedì a domenica.
2. Nell'area dello spazio e della capacità, legga **Riempimento delle lezioni**, **Presenze**, **Non si sono presentati**, **Disdette tardive** e **Ancora in attesa all’inizio**.
3. Nell'area delle finanze, legga **Importi in fattura per i corsi**, **Incassato per i corsi** e **Valore dei corsi**.
4. Tocchi una cifra, o **Mostra le righe dietro**, per vedere le lezioni, i documenti, i pagamenti o i posti che la formano. Una riga con la freccia apre la sua lezione. Se ha concordato compensi con insegnanti autonomi, **Compenso della lezione** sta accanto al valore di una lezione; non ne viene detratto.
5. Scelga **Insegnante** in **Raggruppa per** per confrontare gli insegnanti.
6. Sotto **Riempimento delle lezioni**, tocchi **Ore tenute per insegnante** per le ore di ogni insegnante nel periodo.

<p><img src="images/user-invoicing-bi-classes--rows.it.jpg" width="280"></p>

**Da sapere**

- **Valore dei corsi** è quanto erano costati i posti usati. Non è un secondo incasso e nessun costo ne è tolto.
- Un insegnante pagato a percentuale vede quanto valeva la lezione.
- I dati di pochi clienti non sono mostrati uno per uno.
- Le ore vanno dall'inizio alla fine di ogni lezione tenuta. Una lezione con due insegnanti conta per intero per entrambi; gli appuntamenti non sono contati. I nomi sono in ordine alfabetico.
- Gli importi richiedono il diritto di vedere le finanze; gli insegnanti e le loro ore, quello di vedere i dati personali.
- Un file contiene le cifre del periodo con le loro note: **Esporta in PDF** per la pagina, e un report salvato anche come **CSV (dati)** o **Cartella di lavoro (XLSX)**. Le righe dietro una cifra e le ore per insegnante si leggono sulla pagina e non sono in nessun file. Una settimana non si può esportare.

**Vedi anche:** [Analisi aziendale](help:user.invoicing.bi)

<!-- anchor: user.invoicing.bi-costs -->
### Costi, scadenze e costi condivisi nell'analisi

**Destinatari:** Proprietario · Amministratore fatturazione

Vuole il lato acquisti dell'analisi: ciò che lo spazio ha speso, deve ancora e prevede ancora di pagare, e come i costi condivisi ricadono su ogni risorsa.

**Passaggi**

1. Apra [Analisi aziendale](app:/bi) e scelga i mesi.
2. Legga **Costi operativi (registrati)**, **Vendite meno costi operativi registrati**, **Ammortamenti contabili (registrati)** e **Attrezzature acquistate (capitalizzate)**.
3. Legga **Pagato (registrato)**, **Ancora da fatturare (contratti)** e **Previsto da pagare (dovuto + contratti)** per la cassa.
4. Legga **Costi condivisi per risorsa**, e tocchi **Regole di ripartizione** per dire come una categoria di acquisto si ripartisce su piani e uffici.
5. In una regola, scelga la **Categoria di acquisto** (o **Una riga di acquisto**), i **Pesi (numeri interi; vuoto o 0: nessuna quota)**, la **Base (perché questi pesi)** e **In vigore dal**, poi salvi. **Ferma la regola** la termina da questo mese.

**Da sapere**

- Una regola può indicare un'intera **sede**, non solo un piano, una sala, un tavolo o un posto. La quota della sede va alle sue sale in parti uguali, al centesimo; una sala che ha anche un proprio peso riceve entrambe. Un piano che non indica alcuna sede conta per la sede predefinita. Per dividere diversamente l'affitto di un edificio, per esempio in base alla superficie, tolga la sede dalla regola e dia un peso a ogni sala.
- Una sede senza sale tiene la sua quota. Nelle righe dietro gli importi si trova sotto la sede, con la regola che l'ha lasciata lì. Le sale di una sede sono quelle della pianta di oggi, anche per i mesi passati.
- Le cifre dicono che cosa contano. **Vendite meno costi operativi registrati** non è un utile: non contiene ammortamenti né stipendi, e delle spese bancarie solo quelle registrate. **Pagato (registrato)** sono pagamenti registrati, non un saldo bancario riconciliato. Sotto, la scheda dice quanto ne ha confermato la banca: la parte di quei pagamenti che le righe bancarie importate riportano, contata nel mese in cui ogni pagamento è stato dichiarato, anche se la banca l'ha registrato più tardi. Un pagamento tornato indietro non è confermato.
- Come vendite contano qui le Sue fatture e le vendite alla Sua cassa, meno le note di credito e le correzioni, tutto al netto delle imposte. Una vendita alla cassa conta nel giorno del suo scontrino. Una fattura pagata alla cassa conta una volta sola, come fattura. Se uno scontrino è in un'altra valuta, o se le sue righe non danno il suo totale, la cifra resta vuota e la scheda dice perché. La merce che acquista è un costo del mese dell'acquisto, non del mese in cui la vende.
- **Una stima dice da che cosa è calcolata.** Dopo il ritmo del mese in corso e dopo la proiezione è scritto quali vendite contengono: **Calcolato solo dalle fatture.** oppure **Calcolato dalle fatture e dalle vendite alla cassa.** I riquadri della panoramica lo dicono tra parentesi. **Fatturato** non contiene mai ciò che ha venduto la cassa; questo sta sotto, su una riga propria.
- Gli ammortamenti sono noti solo se i valori contabili confermati dal Suo commercialista coprono esattamente i mesi scelti; altrimenti sono sconosciuti, mai 0.
- Un costo che nessuna regola ripartisce resta non attribuito, mai diviso in parti uguali. La ripartizione è un'analisi: nessun membro viene fatturato e nessun documento cambia.
- Ogni riga di costo è ripartita una sola volta: un trimestre è quindi, al centesimo, la somma dei suoi mesi. Una riga d'acquisto che indica la sua scrivania, il suo ufficio o il suo piano conta lì prima di ogni regola di categoria; una che indica solo la sua sede e che nessuna regola ripartisce conta sulla sede. **Righe dietro gli importi** apre, per ogni risorsa e ogni sede, le righe di costo che formano il suo importo, con la regola e la revisione che hanno ripartito ciascuna.
- Le regole di ripartizione richiedono **Gestire tariffe e regole di fatturazione**.

**Vedi anche:** [Analisi aziendale](help:user.invoicing.bi) · [Il registro delle attrezzature](help:user.money.purchases.equipment)
