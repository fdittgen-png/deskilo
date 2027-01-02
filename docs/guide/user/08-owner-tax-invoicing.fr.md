<!-- anchor: user.invoicing.overview -->
## Fiscalité, facturation et comptabilité

Pour les propriétaires et les administrateurs facturation : qui vous êtes en tant que vendeur, comment la TVA est gérée, où partent les factures électroniques, à quoi ressemblent vos documents, et le rythme mensuel pour émettre, envoyer et relancer les factures.

> **Attention** DesKilo imprime ce que vous déclarez et vérifie que les informations obligatoires sont présentes. Il ne certifie ni vos factures, ni votre traitement de la TVA, ni votre comptabilité. Chaque fois qu'une section ci-dessous dit « à confirmer avec votre comptable », faites-le.

Dans ce chapitre :
- Ce que l'application émet elle-même, et ce qui reste chez votre comptable
- Votre identité légale et les mentions imprimées sur chaque facture
- La TVA : régime, numéro, taux, groupes et déclaration périodique
- La facturation électronique : où part la facture lisible par une machine
- Le modèle PDF de facture et l'éditeur de rapports
- Émettre et clôturer un mois : l'écran Facturation, la facturation du mois, une facture et un client, les paiements et les avoirs, l'assistant de clôture, le regroupement, les dépenses partagées
- Les relances de paiement
- Le registre des factures, les exports comptables et l'analyse d'activité

<!-- anchor: user.invoicing.scope -->
### Ce que l'application émet, et ce qui reste chez votre comptable

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez savoir, avant de vous y fier, quelles factures DesKilo émet lui-même et lesquelles vous émettez encore avec votre comptable. Voici le périmètre de cette version.

| Situation | Dans l'application | Hors de l'application |
|---|---|---|
| Un espace dans l'Union européenne, au Royaume-Uni, en Suisse ou au Canada, qu'il facture la TVA ou non | Factures émises, numérotées, envoyées et suivies | — |
| Un poste, un bureau ou une salle, quel que soit le client, même à l'étranger | Émis avec votre TVA : le lieu de la prestation est le bâtiment | — |
| Des travaux sur un bâtiment ou un terrain à l'étranger, pour une entreprise | Émis sans TVA, une fois que vous avez confirmé que le client la doit là-bas | Les clients particuliers et une immatriculation à la TVA à l'étranger, avec votre conseiller fiscal |
| Un espace dans un autre pays | Réservations, relevés et paiements | Les factures, avec votre comptable |
| Marchandise vendue à un client à l’étranger, par une entreprise en France ou en Allemagne | Facturée sans TVA quand [toutes les conditions](help:user.money.goods-abroad) sont remplies | Les cas refusés, avec votre comptable |
| Une prestation générale à une entreprise d'un autre pays de l'UE | Émise sans TVA (autoliquidation), une fois son numéro de TVA trouvé valide | La facture sans cette vérification, avec votre comptable |
| Acheteur exonéré | Enregistré sur le membre | Les factures, avec votre comptable |
| Facturation électronique | Le fichier EN 16931, déposé sur la plateforme que vous configurez | Le choix de la plateforme et ce que le dispositif national vous demande |
| Comptabilité | Des exports reconstruits à partir des factures et des paiements | Le grand livre, la clôture et les comptes |
| Déclaration de TVA | Les montants, calculés à partir des factures et des paiements | Son dépôt auprès de l'administration fiscale |

**Bon à savoir**

- La facturation électronique tient en trois étapes : DesKilo produit la facture structurée ; le connecteur la dépose sur votre plateforme ; la plateforme la transmet au client et à l'administration selon le dispositif national. Un fichier valide n'est que la première étape.
- En France, seule une plateforme agréée peut transmettre les factures dans le cadre de la réforme, et DesKilo n'en est pas une : configurez la plateforme que vous choisissez. Toutes les entreprises concernées doivent pouvoir recevoir des factures électroniques à partir du 1er septembre 2026 ; les PME et les microentreprises doivent les émettre à partir du 1er septembre 2027.
- DesKilo ne tient pas de grand livre en partie double : votre comptable complète les fichiers exportés.
- Ce tableau évolue avec l'application. Quand une ligne passe dans l'application, cette section le dit.

**Voir aussi:** [Émettre une facture](help:user.invoicing.new-invoice) · [La plateforme de facturation électronique](help:user.money.einvoice.overview) · [Exports comptables](help:user.invoicing.accounting-export) · [Régime de TVA](help:user.money.vat.regime)

<!-- anchor: user.money.legal.identity -->
### Votre identité légale

**Public:** Propriétaire

Vous voulez que vos factures vous désignent correctement : qui vous êtes, comment vous êtes immatriculé et comment vous facturez la TVA.

**Étapes**

1. Ouvrez [Espace](app:/workspace-settings?section=payments) et touchez **Identité légale et facturation électronique**, ou allez directement à [Identité légale et facturation électronique](app:/legal-identity).
2. Avancez de haut en bas : le régime de TVA d'abord, puis les identifiants, l'adresse et les **Mentions de facturation**.
3. Touchez **Enregistrer** : le bouton reste visible sous la page et n'est proposé qu'une fois quelque chose modifié. Dans une fenêtre large, le nom de chaque section se tient à côté de ses champs.

**Bon à savoir**

- L'écran n'affiche que les champs dont votre régime de TVA a besoin : le motif d'absence de TVA n'est demandé que si vous n'en facturez pas. Changez de régime et le formulaire suit.
- Les pénalités de retard, l'indemnité forfaitaire de recouvrement et l'escompte apparaissent là où la loi de votre pays les exige sur la facture d'un client professionnel (la France, par exemple).
- Un champ que votre régime ou votre pays n'utilise pas reste visible tant qu'il contient une valeur : rien d'enregistré n'est jamais masqué.
- Les factures déjà émises gardent l'identité avec laquelle elles ont été signées. Un changement s'applique aux suivantes.
- Seuls les propriétaires peuvent ouvrir cet écran.

**Voir aussi:** [Régime de TVA](help:user.money.vat.regime) · [Type d'organisation](help:user.money.legal.seller-kind) · [Facturation électronique](help:user.money.einvoice.overview)

<!-- anchor: user.money.legal.seller-kind -->
### Type d'organisation

**Public:** Propriétaire

Vous dirigez soit une entreprise, soit une association à but non lucratif, et vos factures doivent le refléter.

<p><img src="images/user-money-legal-seller-kind--f.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Identité légale et facturation électronique](app:/legal-identity) et descendez jusqu'à **Mentions de facturation**.
2. Choisissez **Entreprise** ou **Association (loi 1901)**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Pour une association, les textes d'exemple changent (par exemple une immatriculation de type RNA plutôt qu'un registre du commerce). Les clauses de paiement imprimées dépendent de votre pays et de la qualité du client, pas du type d'organisation.
- Une association sans activité commerciale est normalement hors du champ de la TVA. L'écran vous avertit si vous choisissez « exonéré » pour une association ; confirmez le bon choix avec votre comptable.

**Voir aussi:** [Qualité du client](help:user.money.legal.customer-capacity) · [Régime de TVA](help:user.money.vat.regime)

<!-- anchor: user.money.legal.customer-capacity -->
### Qualité du client par défaut

**Public:** Propriétaire

Les clients professionnels et les particuliers n'ont pas droit aux mêmes clauses de paiement. Vous fixez la valeur par défaut de l'espace.

<p><img src="images/user-money-legal-customer-capacity--f.fr.jpg" width="280"></p>

**Étapes**

1. Dans **Mentions de facturation**, repérez **Qualité du client par défaut**.
2. Choisissez **Non précisée**, **Professionnel** ou **Consommateur**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Les valeurs légales par défaut des pénalités de retard, de l'indemnité de recouvrement et de l'escompte ne s'appliquent qu'aux clients professionnels d'un espace établi en France ; pour les autres pays, rien n'est imprimé sauf ce que vous avez écrit. Un consommateur ne reçoit jamais l'indemnité de recouvrement.
- La qualité propre à un membre l'emporte sur cette valeur par défaut.
- Chaque facture conserve les clauses avec lesquelles elle a été émise.

**Voir aussi:** [Pénalités de retard](help:user.money.legal.late-penalty) · [Indemnité de recouvrement](help:user.money.legal.recovery)

<!-- anchor: user.money.legal.legal-form -->
### Forme juridique et capital

**Public:** Propriétaire

Vos factures indiquent la forme juridique de votre entreprise et, le cas échéant, son capital social.

<p><img src="images/user-money-legal-legal-form--f.fr.jpg" width="280"></p>

**Étapes**

1. Dans **Mentions de facturation**, touchez **Forme juridique et capital**.
2. Sous **Forme juridique**, choisissez la forme de votre entreprise dans la liste de votre pays, par exemple SARL ou SAS.
3. Si la forme a un capital social, saisissez-le sous **Capital social**. La ligne en dessous montre la mention telle que les factures l'impriment, par exemple « SARL au capital de 7 500 € ».
4. Touchez **Enregistrer**.

**Bon à savoir**

- Si votre forme n'est pas dans la liste, choisissez **Autre : garder mon texte** et saisissez la ligne telle qu'elle doit s'imprimer, jusqu'à 300 caractères (une association écrira peut-être « Association loi 1901 »).
- Dans un pays sans liste, vous saisissez la ligne vous-même.
- Si vous aviez saisi la ligne avant que la liste existe et qu'elle se lit comme une forme de la liste, l'écran propose cette entrée ; touchez **L'utiliser** pour la reprendre, ou gardez votre texte.
- Vérifiez avec votre comptable la formulation exacte exigée pour votre forme juridique.

**Voir aussi:** [Registre du commerce](help:user.money.legal.registration)

<!-- anchor: user.money.legal.registration -->
### Registre du commerce (RCS)

**Public:** Propriétaire

Vous indiquez où votre organisation est immatriculée.

<p><img src="images/user-money-legal-registration--f.fr.jpg" width="280"></p>

**Étapes**

1. Dans **Mentions de facturation**, touchez **Registre du commerce (RCS)**.
2. Saisissez la ligne d'immatriculation, par exemple « RCS Saint-Brieuc 680 357 910 ». Une association peut indiquer un numéro RNA, et un SIRET si elle en a un.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Cette ligne est une mention imprimée sur le document. L'identifiant dont la facture électronique elle-même a besoin est le [numéro d'immatriculation](help:user.money.legal.legal-id) ou le [numéro de TVA](help:user.money.vat.number), selon votre régime.

**Voir aussi:** [Forme juridique et capital](help:user.money.legal.legal-form)

<!-- anchor: user.money.legal.payment-terms -->
### Modalités de règlement

**Public:** Propriétaire

Vous indiquez quand les factures sont dues.

<p><img src="images/user-money-legal-payment-terms--f.fr.jpg" width="280"></p>

**Étapes**

1. Dans **Mentions de facturation**, touchez **Modalités de règlement**.
2. Saisissez vos conditions, par exemple « Paiement sous 30 jours à compter de la date de facture ».
3. Touchez **Enregistrer**.

**Bon à savoir**

- Laissé vide, les factures impriment « Règlement à réception. »
- Un membre peut avoir ses propres modalités de règlement ; elles s'impriment alors sur ses documents à la place.
- Les relances ne lisent pas ce texte : elles comptent à partir de la date de la facture plus **Jours pour payer avant la première relance** dans les règles de relance. Les conditions de paiement sont seulement ce que le document imprime. La première est due le lendemain.

**Voir aussi:** [Règles de relance](help:user.money.reminders.rules)

<!-- anchor: user.money.legal.late-penalty -->
### Pénalités de retard

**Public:** Propriétaire

Vous indiquez la pénalité en cas de paiement tardif.

<p><img src="images/user-money-legal-late-penalty--f.fr.jpg" width="280"></p>

**Étapes**

1. Dans **Mentions de facturation**, touchez **Pénalités de retard**.
2. Saisissez votre clause, ou laissez le champ vide.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Laissé vide, rien n'est inventé à votre place, sauf pour un espace établi en France qui facture un client professionnel : la formulation légale s'imprime alors (trois fois le taux d'intérêt légal).
- Confirmez avec votre comptable la clause qui s'applique à votre pays.

**Voir aussi:** [Qualité du client par défaut](help:user.money.legal.customer-capacity)

<!-- anchor: user.money.legal.recovery -->
### Indemnité de recouvrement

**Public:** Propriétaire

Vous indiquez l'indemnité forfaitaire pour frais de recouvrement.

<p><img src="images/user-money-legal-recovery--f.fr.jpg" width="280"></p>

**Étapes**

1. Dans **Mentions de facturation**, touchez **Indemnité de recouvrement**.
2. Saisissez votre clause, ou laissez le champ vide.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Laissée vide, l'indemnité forfaitaire de 40 € ne s'imprime que sur les factures d'un espace établi en France à un client professionnel.
- Un consommateur ne reçoit jamais cette mention.

**Voir aussi:** [Qualité du client par défaut](help:user.money.legal.customer-capacity)

<!-- anchor: user.money.legal.escompte -->
### Escompte

**Public:** Propriétaire

Vous indiquez si un paiement anticipé donne droit à une remise.

<p><img src="images/user-money-legal-escompte--f.fr.jpg" width="280"></p>

**Étapes**

1. Dans **Mentions de facturation**, touchez **Escompte**.
2. Saisissez les conditions de votre escompte, ou laissez le champ vide.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Laissées vides, les factures d'un espace établi en France à un client professionnel impriment « Aucun escompte pour paiement anticipé. » ; ailleurs, la ligne est omise sauf si vous en rédigez une.

**Voir aussi:** [Modalités de règlement](help:user.money.legal.payment-terms)

<!-- anchor: user.money.legal.insurance -->
### Assurance professionnelle

**Public:** Propriétaire

Si votre activité vous oblige à indiquer votre assurance professionnelle, elle s'imprime sur vos factures.

<p><img src="images/user-money-legal-insurance--f.fr.jpg" width="280"></p>

**Étapes**

1. Dans **Mentions de facturation**, touchez **Assurance professionnelle**.
2. Saisissez l'assureur, le contrat et la couverture géographique tels qu'ils doivent se lire.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Il n'y a pas de valeur par défaut : un champ vide n'imprime rien.
- L'obligation de l'indiquer dépend de votre activité. Demandez à votre comptable.

**Voir aussi:** [Mentions particulières](help:user.money.legal.special-mentions)

<!-- anchor: user.money.legal.special-mentions -->
### Mentions particulières

**Public:** Propriétaire

Une ligne de votre choix qui doit figurer sur chaque facture.

<p><img src="images/user-money-legal-special-mentions--f.fr.jpg" width="280"></p>

**Étapes**

1. Dans **Mentions de facturation**, touchez **Mentions particulières**.
2. Saisissez le texte.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Rien ne s'imprime quand le champ est vide.
- Sous les mentions, lorsque la fonctionnalité **Fenêtre d'adresse** est activée, **Fenêtre d'adresse** règle l'emplacement de l'adresse du destinataire pour qu'elle apparaisse dans une enveloppe à fenêtre.

**Voir aussi:** [Le modèle PDF de facture](help:user.money.reports.invoice-template)

<!-- anchor: user.money.vat.regime -->
### Régime de TVA

**Public:** Propriétaire

Vous déclarez la situation de votre organisation au regard de la TVA. Ce choix détermine le numéro dont vos documents ont besoin.

<p><img src="images/user-money-vat-regime--f.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Identité légale et facturation électronique](app:/legal-identity).
2. Sous **Facturez-vous la TVA ?**, choisissez **Notre activité est hors du champ de la TVA (association, organisme public)**, **Nous sommes sous le seuil des petites entreprises (franchise en base)** ou **Nous facturons la TVA**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Hors du champ de la TVA : aucun numéro de TVA n'est imprimé ; c'est le numéro d'immatriculation qui vous identifie.
- Sous le seuil des petites entreprises : votre numéro de TVA si vous en avez un, sinon votre numéro d'immatriculation. Si vous facturez la TVA, votre numéro de TVA est demandé.
- Choisir le régime est une décision fiscale, pas un réglage logiciel. Confirmez-le avec votre comptable avant d'émettre des factures.
- Dans cette version, l'app émet elle-même les factures pour les espaces établis dans les États membres de l'Union européenne, au Royaume-Uni, en Suisse et au Canada, à des clients nationaux, quelle que soit votre réponse parmi les trois. En Espagne, en Italie, en Pologne et en Roumanie, la plateforme nationale de facturation doit d'abord être ouverte pour votre entreprise. Ailleurs, gardez les relevés ici et émettez les factures en dehors de l'app.

**Voir aussi:** [Numéro de TVA](help:user.money.vat.number) · [Numéro d'immatriculation](help:user.money.legal.legal-id)

<!-- anchor: user.money.vat.small-business-limit -->
### La limite des petites entreprises

**Public:** Propriétaire

Une entreprise sous le seuil des petites entreprises ne facture pas la TVA. DesKilo compare votre chiffre d’affaires de l’année aux limites de votre pays et vous prévient quand il s’en approche ou en dépasse une.

**Étapes**

1. Ouvrez [Facturation](app:/invoices) et dépliez **Mentions légales**. Si vous vendez à une caisse, le même avis se trouve sur la page **Clôture de la journée**.
2. Lisez votre chiffre d’affaires, la part de la caisse, la limite et le jour où elle a été dépassée.
3. Si l’avis dit que les ventes de la caisse comptent maintenant, touchez **J’ai lu ceci**. Il ne revient plus pour cette limite et cette année.
4. Quand votre franchise prend fin, changez votre réponse à **Facturez-vous la TVA ?** dans [Identité légale et facturation électronique](app:/legal-identity).

**Bon à savoir**

- Vos factures et les ventes de votre caisse comptent, hors TVA, selon les jours de votre entreprise. Les avoirs et les corrections à la caisse sont déduits. Une facture payée à la caisse compte une fois, comme facture.
- L’avis apparaît pour les entreprises en Allemagne et en France. Un chiffre d’affaires exactement égal à la limite ne l’a pas dépassée.
- En Allemagne, la première limite met fin à la franchise avec l’année, la seconde dès le jour où elle est dépassée.
- En France, une entreprise qui vend des biens a deux paires de limites : tout ce qu’elle vend face aux limites des biens, et ses services seuls face aux limites des services. Sans vente de biens, seules les limites des services s’appliquent.
- Les factures qui ne disent pas si elles portent sur des biens ou un service comptent comme services. Les repas pris sur place et l’hébergement comptent avec les biens en France, mais l’app ne les reconnaît pas.
- Les factures et les tickets dans une autre monnaie sont nommés et ne comptent pas. La vente de matériel que vous utilisiez compte ici, alors que la loi française l’écarte : déduisez-la vous-même.
- En Allemagne, une facture compte le jour où elle est payée, et un paiement partiel compte pour sa part. Un avoir est déduit quand vous rendez l’argent. Ce qui est facturé et pas encore payé figure à côté du chiffre d’affaires avec son montant et ne compte pas encore.
- Si une facture en Allemagne ou en France est marquée comme payée sans que le jour ait été enregistré, l’avis la nomme et ne la compte pas.
- En France, une nouvelle règle vaut depuis le 1er juillet 2026, et l’app l’applique à 2026 et à chaque année suivante : c’est le jour où la TVA serait exigible qui compte. Un service compte le jour où il est payé, ou le jour de sa facture si vous avez choisi cela pour votre TVA. Les biens comptent le jour de leur livraison, ou le jour de la facture si elle n’indique pas de jour de livraison.
- Pour 2025 et les années précédentes en France, et dans tous les autres pays, l’app compte une facture le jour où elle est émise. En France, une facture de service émise en décembre 2025 et payée en janvier 2026 compte donc dans les deux années.
- Quand la règle change d’une année à l’autre, un montant peut ne compter dans aucune des deux. En France, c’est le passage de 2025 à 2026 : la première année retient le jour de la facture, la seconde le jour de la livraison ou du paiement. Des biens livrés, ou de l’argent reçu, la première année pour une facture de la seconde manquent alors dans les deux. L’avis nomme ces factures avec le montant manquant hors TVA, encore l’année d’après. Un avoir sur une telle facture est déduit malgré tout. Demandez à votre comptable à quelle année le montant appartient.
- La règle française n’a pas encore été confirmée par un professionnel de la fiscalité. L’avis le dit là où il indique le jour qui compte.
- En France, l’année où vous commencez, les limites sont réduites aux jours restants de l’année. L’app ne connaît pas votre premier jour d’activité et montre les limites entières.
- L’app ne change jamais votre réglage de TVA d’elle-même et ne décide pas quelle vente est la première avec TVA. Demandez à votre service des impôts.

**Voir aussi:** [Motif de non-application de la TVA](help:user.money.vat.exemption-reason) · [Régime de TVA](help:user.money.vat.regime)

<!-- anchor: user.money.vat.flat-rate -->
### Régime forfaitaire en Italie

**Public:** Propriétaire

Une entreprise italienne qui ne facture pas la TVA indique le régime forfaitaire dont elle relève. La réponse détermine la mention de ses factures et le code du régime dans ses factures électroniques.

**Étapes**

1. Ouvrez [Identité légale et facturation électronique](app:/legal-identity).
2. Sous **Facturez-vous la TVA ?**, choisissez une des deux réponses sans TVA.
3. Sous **Quel régime forfaitaire est le vôtre ?**, gardez **Le régime ordinaire, ou aucun**, ou choisissez **Celui des associations (art. 86 du décret législatif 117/2017)**.
4. Touchez **Enregistrer**.

**Bon à savoir**

- La question n'apparaît que pour une entreprise en Italie qui ne facture pas la TVA. Sans choix de votre part, le régime ordinaire s'applique.
- L'art. 86 concerne les organisations de bénévoles et les associations de promotion sociale inscrites qui l'ont choisi. L'application ne le vérifie pas : décidez-en avec votre conseil.
- Avec l'art. 86, la facture imprime la référence à cet article. Une facture électronique écrite à partir du 11 janvier 2027 indique le code RF21 ; écrite avant ce jour, elle indique RF19, car le format n'en connaît pas d'autre jusque-là.
- Une facture garde le régime avec lequel elle a été émise, et son avoir dit la même chose, quel que soit votre choix ultérieur.

**Voir aussi:** [Motif de non-application de la TVA](help:user.money.vat.exemption-reason) · [Régime de TVA](help:user.money.vat.regime)

<!-- anchor: user.money.vat.reverse-charge -->
### Autoliquidation pour les entreprises de l'UE

**Public:** Propriétaire

Quand vous facturez la TVA et que vous facturez une entreprise établie dans un autre pays de l'UE, la taxe peut être due par le client.

<p><img src="images/user-money-vat-reverse-charge--f.fr.jpg" width="280"></p>

**Étapes**

1. Choisissez **Assujetti à la TVA (facture la TVA)** comme régime.
2. Activez ou désactivez **Autoliquidation pour les entreprises de l'UE**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Activée : une prestation générale (non rattachée aux locaux) à une entreprise d'un autre pays de l'UE est autoliquidée. Un poste, un bureau ou une salle ne l'est jamais : il porte votre TVA, quel que soit le numéro de TVA du client. L'app émet une telle facture une fois le numéro de TVA du client trouvé valide dans [VIES](#vérification-du-numéro-de-tva-vies) ; sinon, ou si cette fonctionnalité est désactivée, vous l'émettez hors de l'app avec votre comptable.
- Désactivée : désactivez-la si vous ne facturez jamais d'entreprises à l'étranger.
- L'option n'apparaît que pour le régime des assujettis à la TVA.

**Voir aussi:** [Traitement TVA d'un membre](help:user.members.vat-treatment)

<!-- anchor: user.money.vat.vies -->
### Vérification du numéro de TVA (VIES)

**Public:** Propriétaire · Administrateur·rice facturation

Avant d'autoliquider une prestation générale vendue à une entreprise d'un autre pays de l'UE, l'app a besoin d'une preuve que le client est une entreprise : son numéro de TVA trouvé valide dans VIES, le registre européen des numéros de TVA.

**Étapes**

1. Ouvrez la page du membre et touchez **Vérification du numéro de TVA (VIES)**.
2. Touchez **Vérifier maintenant**.
3. La ligne indique alors **Valide** avec le numéro de consultation et la date, **Non valide dans VIES** ou **VIES n'a pas répondu**.

**Bon à savoir**

- Le numéro de consultation est conservé sur le membre et figé sur chaque facture autoliquidée, comme preuve.
- L'émission refuse une autoliquidation sans vérification valide de ce numéro précis datant de moins de 90 jours, et le dit : **Une vérification VIES valide du numéro de TVA du membre**. Quand VIES ne répond pas, réessayez plus tard ; la facture ne repasse jamais d'elle-même à votre TVA.
- Un poste, un bureau ou une salle n'est jamais autoliquidé : aucune vérification n'est nécessaire.
- La ligne apparaît pour qui peut émettre des factures, quand la fonctionnalité **Vérification du numéro de TVA (VIES)** est activée.

**Voir aussi:** [Autoliquidation pour les entreprises de l'UE](#autoliquidation-pour-les-entreprises-de-lue) · [Lieu de prestation d'un service](#lieu-de-prestation-dun-service)

<!-- anchor: user.money.vat.recap -->
### Déclaration européenne de services

**Public:** Propriétaire

Chaque mois où vous autoliquidez des services vendus à des entreprises d'autres pays de l'UE, ou leur vendez de la marchandise sans TVA, l'administration attend leur liste : en France la DES pour les services et un état à part pour la marchandise, la Zusammenfassende Meldung en Allemagne, le modelo 349 en Espagne.

**Étapes**

1. Ouvrez [Déclarations de TVA](https://fdittgen-png.github.io/deskilo/#/vat-declarations) et choisissez la période.
2. Touchez **Déclaration européenne de services (CSV)**.
3. Déposez-la sur le portail de l'administration, ou confiez-la à votre comptable.

**Bon à savoir**

- La liste totalise, par mois et par numéro de TVA du client, ce que vos factures émises ont autoliquidé et, sur une ligne à part, la marchandise vendue sans TVA vers d'autres pays de l'UE ; un poste facturé avec votre TVA n'y figure jamais.
- Tant qu'une déclaration est due, la **Facturation** affiche un avis : **Une déclaration européenne de services est due pour** le mois.
- Le fichier a des colonnes fixes : période, pays, numéro de TVA, client, montant, documents, marchandise ou services.
- Il faut la fonctionnalité **Déclaration européenne de services**.

**Voir aussi:** [Vérification du numéro de TVA (VIES)](#vérification-du-numéro-de-tva-vies) · [Autoliquidation pour les entreprises de l'UE](#autoliquidation-pour-les-entreprises-de-lue)

<!-- anchor: user.money.vat.due -->
### Exigibilité de la TVA

**Public:** Propriétaire

La TVA de chaque facture devient exigible le jour que fixe la loi de votre pays — à l'encaissement, à l'exécution de la prestation ou à la facture. Vous gardez cette règle, ou vous choisissez l'option que votre pays permet.

<p><img src="images/user-money-vat-due--f.fr.jpg" width="280"></p>

**Étapes**

1. Choisissez **Assujetti à la TVA (facture la TVA)** comme régime.
2. Dans **Exigibilité de la TVA**, gardez la première option, la règle légale de votre pays, ou choisissez l'option que votre pays permet : **Sur les débits (à la facture)** en France, **Sur les encaissements (au paiement)** ailleurs.
3. Touchez **Enregistrer**.

**Bon à savoir**

- La règle légale pour les prestations de services : les encaissements en France ; le mois où la prestation est exécutée en Allemagne et en Espagne, les acomptes à leur encaissement ; la facture ou le paiement, au premier des deux, en Italie, au Royaume-Uni et au Canada ; la facture en Suisse.
- Sur les encaissements, une facture payée en plusieurs fois tombe dans autant de périodes que de paiements. Un avoir compte à son émission (sur les encaissements, à son remboursement), jamais dans la période de la facture qu'il corrige.
- Le choix est imprimé sur chaque facture — l'option pour les débits avec la mention légale — et pilote à l'identique la [déclaration de TVA](help:user.money.vat.declaration), le rapport de TVA et les exports FEC et DATEV. Un espace français qui n'avait jamais choisi suit les encaissements pour les services et les livraisons pour les biens, et son propriétaire en est averti une fois.
- L'option qui vous concerne est une question fiscale pour votre comptable.
- Une facture garde la règle qu'elle a imprimée : émise sur les encaissements, elle attend le paiement ; portant l'option pour les débits, elle est exigible dès son émission, quel que soit le choix ultérieur de l'espace.
- En Italie, si vous versez la TVA à l'encaissement, la facture électronique le dit aussi : le régime RF17 et une TVA exigible plus tard. Elle suit la règle avec laquelle la facture a été émise, comme la mention imprimée.

**Voir aussi:** [Préparer la déclaration de TVA](help:user.money.vat.declaration) · [Biens et services en France](help:user.money.vat.due-goods)

<!-- anchor: user.money.vat.due-goods -->
### Biens et services en France

**Public:** Propriétaire

Vous vendez des biens et des services en France et vous voulez savoir quel mois la TVA de chacun devient exigible. Ils suivent deux jours différents, même quand une facture contient les deux :

- Les biens : à leur livraison, même si la facture n'est pas payée.
- Les frais de livraison : avec les biens qu'ils accompagnent, sauf si les frais sont **Un service à part** : voir [Frais de livraison](help:user.money.delivery-charges).
- Les services : à leur encaissement. Le paiement d'une partie de la facture compte pour les services selon leur part dans celle-ci.
- Un acompte : à son encaissement, même pour des biens.

**Étapes**

1. Ouvrez [Identité légale et facturation électronique](app:/legal-identity). Dans **Exigibilité de la TVA**, gardez **Services à l'encaissement, biens à la livraison**. Si vous avez opté pour les débits, choisissez **Sur les débits (à la facture)** : biens et services ont alors un seul jour, celui de la facture.
2. Facturez les biens et les services comme vous le souhaitez, séparément ou ensemble.
3. Ouvrez [Déclaration de TVA](app:/vat-declarations) et préparez celle du mois : elle contient les biens livrés dans le mois et l'argent reçu pour les services.

Par exemple, une facture de décembre contient 600,00 € de biens et 600,00 € de services, TVA de 20 % comprise, et la moitié est payée en janvier. La TVA due est de 100,00 € en décembre, pour les biens, et de 50,00 € en janvier, pour la moitié des services. Les derniers 50,00 € suivent avec le reste de l'argent.

**Bon à savoir**

- La facture le dit. Avec des services seulement : « TVA acquittée sur les encaissements. » Avec des biens et des services : « TVA sur les prestations de services acquittée sur les encaissements. » Avec des biens seulement, elle ne dit rien du jour.
- Une facture émise avant cette règle garde celle qu'elle a imprimée. Un avoir suit la facture qu'il crédite.
- La règle suit les textes officiels (CGI, art. 269, 2). Aucun professionnel ne l'a encore confirmée : faites-la confirmer par votre comptable pour votre entreprise.

**Voir aussi:** [Exigibilité de la TVA](help:user.money.vat.due) · [Préparer la déclaration de TVA](help:user.money.vat.declaration)

<!-- anchor: user.money.vat.account -->
### Compte de TVA

**Public:** Propriétaire

Votre comptable veut que la TVA collectée soit comptabilisée sur un compte précis.

<p><img src="images/user-money-vat-account--f.fr.jpg" width="280"></p>

**Étapes**

1. Choisissez **Assujetti à la TVA (facture la TVA)** comme régime.
2. Saisissez votre numéro de compte dans **Compte de TVA**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- L'export comptable comptabilise la TVA collectée sur ce compte. Laissé vide, il utilise le 445710.

**Voir aussi:** [Exports comptables](help:user.invoicing.accounting-export)

<!-- anchor: user.money.vat.number -->
### Numéro de TVA

**Public:** Propriétaire

Votre numéro d'identification à la TVA figure sur vos factures et vos factures électroniques.

<p><img src="images/user-money-vat-number--f.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Identité légale et facturation électronique](app:/legal-identity).
2. Saisissez le numéro dans **Numéro de TVA**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Le champ se trouve à côté du numéro d'immatriculation, quelle que soit votre réponse sur la TVA. Hors du champ de la TVA, c'est le numéro d'immatriculation qui vous identifie.
- Vos membres ont leur propre numéro de TVA dans leurs réglages, pour leurs documents.

**Voir aussi:** [Numéro d'immatriculation](help:user.money.legal.legal-id)

<!-- anchor: user.money.vat.exemption-reason -->
### Motif de non-application de la TVA

**Public:** Propriétaire

Quand aucune TVA n'est facturée, la loi exige généralement que le motif soit imprimé sur la facture.

<p><img src="images/user-money-vat-exemption-reason--f.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Identité légale et facturation électronique](app:/legal-identity).
2. Sous **Facturez-vous la TVA ?**, lisez la phrase que vos factures impriment. L'app la tire de votre réponse et de votre pays.
3. Pour un autre motif, touchez **Utiliser un autre texte** et saisissez-le dans **Motif de non-application de la TVA**.
4. Touchez **Enregistrer**.

**Bon à savoir**

- L'app propose la phrase habituelle. Votre comptable confirme que c'est bien celle qui s'applique à vous.
- La phrase est imprimée sur chaque facture sans TVA, y compris celles d'une petite entreprise. L'app émet elle-même ces factures.
- En Italie, les mentions du régime forfaitaire et de la TVA à l'encaissement citent la nouvelle loi à partir du 1er janvier 2027. Un document émis jusqu'au 31 décembre 2026 garde sa mention, aussi sur une copie et sur un avoir établi plus tard.

**Voir aussi:** [Régime de TVA](help:user.money.vat.regime)

<!-- anchor: user.money.legal.legal-id -->
### Numéro d'immatriculation

**Public:** Propriétaire

Si vous êtes hors du champ de la TVA, votre numéro d'immatriculation vous identifie sur les factures électroniques.

<p><img src="images/user-money-legal-legal-id--f.fr.jpg" width="280"></p>

**Étapes**

1. Sous **Facturez-vous la TVA ?**, choisissez **Notre activité est hors du champ de la TVA (association, organisme public)**.
2. Saisissez le numéro dans **Numéro d'immatriculation**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Le champ se trouve à côté du numéro de TVA, quelle que soit votre réponse sur la TVA.
- Une association utilise en général son immatriculation (par exemple le RNA, ou le SIRET s'il est attribué).

**Voir aussi:** [Registre du commerce](help:user.money.legal.registration)

<!-- anchor: user.money.legal.address -->
### Adresse structurée

**Public:** Propriétaire

Une facture électronique a besoin de votre adresse en plusieurs parties distinctes, et non d'un bloc de texte.

<p><img src="images/user-money-legal-address--f.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Identité légale et facturation électronique](app:/legal-identity).
2. Remplissez **Rue**, **Code postal** et **Ville**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- La rue part de l'adresse déjà présente dans les réglages de votre espace : vous la complétez au lieu de la ressaisir.
- Les factures ne peuvent pas être émises sans l'adresse postale de l'espace.

**Voir aussi:** [Adresse du papier à en-tête](help:user.workspace.settings.address)

<!-- anchor: user.money.vat.rates -->
### Définir les taux

**Public:** Propriétaire · Administrateur·rice facturation

Vous listez les taux de TVA que vos factures peuvent utiliser. Ce que paient les membres ne change pas : les prix incluent la TVA, et la taxe en est extraite.

<p><img src="images/user-money-vat-rates--f.fr.jpg" width="320"></p>

**Étapes**

1. Ouvrez [TVA](app:/vat) (depuis **Identité légale et facturation électronique**, touchez **Taux de TVA**).
2. Sur une liste vide, touchez **Utiliser les taux usuels** (si votre pays dispose d'un catalogue) pour partir des taux de votre pays, ou **Ajouter un taux** et renseignez le nom et **Taux %** (de 0 à 99,99).
3. Touchez l'étoile sur un seul taux pour en faire le taux par défaut.
4. Touchez **Enregistrer**.

**Bon à savoir**

- Les taux usuels sont un point de départ. Savoir quelle prestation relève de quel taux est une question pour votre comptable.
- Le taux par défaut est utilisé par les abonnements et par tout ce qui n'a pas de taux propre.
- Un taux encore utilisé par une facture ou un service est conservé, désactivé, plutôt que supprimé.
- Sans taux par défaut en vigueur alors que vous êtes assujetti à la TVA, aucune facture ne peut être émise ; l'écran d'identité légale vous en avertit.
- Cet écran demande la fonctionnalité **Gestion de la TVA** ; l'entrée Taux de TVA de l'écran d'identité légale n'apparaît que pour le régime des assujettis à la TVA.

**Voir aussi:** [Groupes de TVA](help:user.money.vat.groups) · [Changement par la loi](help:user.money.vat.change-by-law)

<!-- anchor: user.money.vat.groups -->
### Groupes de TVA

**Public:** Propriétaire · Administrateur·rice facturation

Un groupe dit de quel type de taux il s'agit, pour que la facture le range dans la bonne catégorie.

<p><img src="images/user-money-vat-groups.fr.jpg" width="320"></p>

**Étapes**

1. Ouvrez [TVA](app:/vat).
2. Sur chaque taux, lorsque la fonctionnalité **Groupes de TVA** est activée, choisissez un **Groupe** : **Normal**, **Intermédiaire**, **Réduit**, **Super-réduit**, **Taux zéro**, **Exonéré**, **Non assujetti**, **Consigne (hors TVA)** ou **Produit à accises**.
3. Pour un groupe exonéré ou non assujetti, choisissez la **Mention d'exonération** qui apparaît : l'article de la directive TVA qui l'exonère, ou **Non soumis à la TVA**. La facture en imprime la formule légale dans la langue de vos documents ; une mention saisie avant la liste reste affichée tant que vous n'en choisissez pas une.
4. Touchez **Enregistrer**.

**Bon à savoir**

- **Ce qui relève de chaque groupe** liste des exemples pour votre pays, à titre indicatif seulement.
- Une ligne hors TVA, comme une consigne remboursable, ne peut pas figurer sur le même document que des lignes taxées ; émettez-la séparément.

**Voir aussi:** [Définir les taux](help:user.money.vat.rates)

<!-- anchor: user.money.vat.ch-return -->
### Le décompte suisse : chiffres 205 et 383

**Public:** Propriétaire · Administrateur·rice facturation

Votre espace est en Suisse, et vous voulez les prestations pour lesquelles vous avez opté et l'impôt sur les acquisitions dans les bonnes cases.

**Étapes**

1. Dans [Identité légale et facturation électronique](app:/legal-identity), sous **Location et option (Suisse)**, activez **Nous ne louons que des locaux nus** si vous louez des locaux sans services. Activez ensuite **Nous avons opté (art. 22 LTVA)** si vous avez opté, et saisissez **Option effective dès (AAAA-MM-JJ)**.
2. Enregistrez une dépense achetée à l'étranger avec **Acheté auprès d'un fournisseur à l'étranger** activé.
3. Ouvrez [Déclaration de TVA](app:/vat-declarations) et préparez la période.
4. Téléchargez **Décompte TVA, XML eCH-0217 (téléversement ePortal)** et déposez-le sur l'ePortal.

**Bon à savoir**

- Le chiffre 205 est la part de votre chiffre d'affaires (chiffre 200) qui est une location nue imposée parce que vous avez opté. Les lignes immobilières de la facture donnent cette part. Le décompte la compte toujours dans le chiffre 200.
- Le chiffre 383 est l'impôt sur les acquisitions. Il est déclaré comme impôt dû, et sa part déductible compte avec l'impôt préalable. Il ne fait pas partie du chiffre d'affaires.
- Dans le fichier eCH-0217, les prestations optées sont écrites `opted`, et l'impôt sur les acquisitions un élément `acquisitionTax` par taux.
- Un·e opérateur·rice qui modifie les cases dans **Données de référence fiscales** nomme les lignes supplémentaires d'une case dans **Autres catégories de lignes qu'elle additionne (séparées par des virgules, p. ex. acquisition)**. Le chiffre 383 porte `acquisition`.

**Voir aussi:** [Préparer la déclaration de TVA](help:user.money.vat.declaration) · [La TVA d'une dépense](help:user.money.expenses.vat)

<!-- anchor: user.money.vat.change-by-law -->
### Changer un taux par la loi

**Public:** Propriétaire · Administrateur·rice facturation

Un taux change à partir d'une date donnée. Les anciennes prestations gardent l'ancienne valeur ; la nouvelle s'applique à partir de ce jour.

<p><img src="images/user-money-vat-change-by-law.fr.jpg" width="320"></p>

**Étapes**

1. Ouvrez [TVA](app:/vat) et vérifiez que le taux est enregistré.
2. Touchez le bouton **Changement par la loi** sur le taux.
3. Saisissez **Nouveau taux %** et la **Date d'effet**, écrite comme vous écrivez les dates ou choisie dans le calendrier. Un jour qui ne suit pas le début du taux actuel est signalé sous le champ ; rien de ce que vous avez saisi n'est perdu.
4. Touchez **Enregistrer** dans le panneau (une feuille sur un téléphone), puis **Enregistrer** sur l'écran.

**Bon à savoir**

- L'ancien taux se clôt à cette date et un nouveau s'ouvre, avec l'étoile déplacée s'il était le taux par défaut.
- Rien de ce qui a déjà été émis n'est modifié.
- Après un changement de taux, ce qu'un client a payé d'avance garde le taux auquel il l'a payé en France et au Royaume-Uni ; en Allemagne, le nouveau taux s'applique à toute la vente : voir [Un acompte sur un devis](help:user.money.quotes.deposit).

**Voir aussi:** [Définir les taux](help:user.money.vat.rates)

<!-- anchor: user.money.vat.declaration -->
### Préparer la déclaration de TVA

**Public:** Propriétaire

Vous voulez la TVA d'une période calculée à partir de vos factures et de vos encaissements, prête à déposer auprès de l'administration fiscale ou à remettre à votre comptable. Qui lit les finances ouvre la page, lit les déclarations et en exporte les fichiers ; seul le propriétaire prépare et dépose une déclaration.

Ce que vous vendez à la caisse est dans les chiffres de la déclaration, chaque vente et chaque correction à son jour et au taux de son ticket. L’argent rendu ne change rien à la taxe : c’est la correction qui le précède qui la change. Une facture payée à la caisse compte une fois, comme facture. Une journée que personne n’a clôturée compte aussi, et la page la nomme avec sa caisse et son montant, car elle manque encore dans vos comptes. Une case qui contient des ventes à la caisse le dit ; si ses factures font aujourd’hui un autre montant qu’à la déclaration, les deux montants figurent dessous.

Une déclaration que vous avez déposée avant que la caisse y figure ne change pas. La page dit combien de ventes et de corrections y manquent et leur total. Si vous ne les avez pas déclarées autrement, un propriétaire touche **Les reprendre dans la prochaine déclaration** : la déclaration suivante les contient alors comme régularisation. Une vente qui arrive au serveur après le dépôt passe d’elle-même dans la déclaration suivante.

<p><img src="images/user-money-vat-declaration.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Déclaration de TVA](app:/vat-declarations).
2. Choisissez la **Période** et touchez **Préparer**.
3. Ouvrez le résultat avec **PDF** ou **Export XML**, ou consultez **Rapport de TVA (PDF)** et **Rapport de TVA (CSV)**.
4. Déposez vous-même la déclaration auprès de l'administration fiscale (ou par votre comptable), puis touchez **Marquer comme déposée** et saisissez la **Référence de l’accusé de réception de l’administration fiscale**.

**Bon à savoir**

- **Des factures peuvent manquer dans une déclaration.** Elle nomme chacune d'elles, et l'application vous interroge avant le dépôt : voir [Les factures absentes de la déclaration de TVA](help:user.money.vat.left-out).
- Elle n'existe que sous le régime des assujettis à la TVA. La note en haut indique quand la TVA de la période devient exigible.
- **Le rapport de TVA contient la caisse comme la déclaration** : une ligne pour chaque journée clôturée d’une caisse, pour chaque journée que personne n’a clôturée et pour chaque correction, avec son taux et le numéro qu’elle porte dans vos livres. Les journées non clôturées, et ce qui ne figure ni dans la liste ni dans la déclaration, sont nommés avec leur montant.
- **En Espagne et en Italie, les fichiers à côté de la déclaration contiennent la caisse.** Le livre espagnol des factures émises et le message SII ont une entrée pour chaque suite de tickets d’une journée, une pour un ticket isolé et une pour chaque correction. Le Modelo 347 nomme des clients et ne contient donc aucune vente à la caisse. L’Italie a son propre fichier, **Recettes de la caisse par jour (CSV)** ; son registre des factures émises reste sans elles. Ce qu’un fichier ne contient pas est nommé avec son montant avant l’enregistrement. Si la caisse ne peut pas être lue, aucun fichier n’est enregistré : réessayez.
- Le serveur calcule les montants, à partir des factures, des encaissements enregistrés un à un et de l'exigibilité de chaque facture. Chaque taux est ventilé par catégorie : taux normal, autoliquidation, exonération et taux zéro restent séparés. Les factures de regroupement sont écartées ; leur paiement compte pour les factures qu'elles regroupent.
- **Les ventes sans TVA** figurent séparément selon leur nature dans les déclarations de l'Allemagne, de la France, de la Suisse et de l'Espagne : biens vendus à l'étranger, services pour des clients à l'étranger, travaux sur des immeubles à l'étranger, ventes pour lesquelles le client doit la TVA et ventes exonérées. Les déclarations du Royaume-Uni et de l'Italie comptent les travaux sur des immeubles à l'étranger dans le total des ventes. Une déclaration déjà déposée garde ses cases. Si une déclaration est préparée mais pas déposée, préparez-la de nouveau.
- Dans les autres pays, **les travaux sur des immeubles à l'étranger** figurent sur une ligne à part, avec leur montant hors TVA. Ils sont taxés là où se trouve l'immeuble et ne figurent dans aucune case de la déclaration. Inscrivez ce montant là où votre administration fiscale le demande ; en cas de doute, demandez à votre conseiller fiscal.
- Une déclaration passe de **Brouillon** à **Préparée** puis **Déposée**. La préparer à nouveau remplace les montants ; une fois déposée, plus rien ne la modifie. Si une facture ou un encaissement de la période a changé depuis la préparation, l'application refuse de la marquer déposée tant qu'elle n'a pas été préparée à nouveau. Si vous tenez des périodes comptables, le dépôt clôture la période de la déclaration : vous pouvez donc la marquer comme déposée dès le lendemain de son dernier jour.
- La liste **Période** ne propose que des périodes de la durée choisie sous **Périodicité de la déclaration de TVA** dans [Identité légale et facturation électronique](app:/legal-identity) — mensuelle, trimestrielle ou annuelle ; trimestrielle tant que vous n'avez pas choisi. Une période qui chevauche une déclaration déposée ne peut pas être préparée.
- **PDF** et **Export XML** listent les cases du formulaire de votre pays — la CA3, l'UStVA allemande, la déclaration britannique, le décompte TVA suisse, la déclaration TPS/TVH canadienne, le Modelo 303 espagnol, la liquidation périodique italienne — chaque montant arrondi comme ce formulaire le veut : à l'euro sur la CA3, à l'euro sans les centimes pour les bases de l'UStVA, à la livre pour les cases 6 à 9 britanniques. Les ventes sont ventilées par catégorie (exportations, services intracommunautaires, exonérations), la TVA déductible sur immobilisations à part du reste. Les autres pays reçoivent une case par taux.
- En Allemagne et en France, **Fichier ELSTER (UStVA)** et **Fichier EDI-TVA (CA3)** écrivent la déclaration préparée au format que prend le canal de dépôt, à partir des mêmes cases que le PDF. Remettez le fichier ELSTER à votre logiciel de transmission ou à votre conseiller fiscal, le fichier EDI-TVA à votre partenaire EDI ; l'application ne transmet rien. Le fichier ELSTER demande la Steuernummer à chaque fois (ce n'est pas le numéro de TVA) et couvre un mois ou un trimestre ; le fichier EDI-TVA prend le SIREN dans le numéro d'immatriculation ou dans un numéro de TVA français.
- Une période déposée est verrouillée. Si quelque chose y change ensuite — une facture annulée, un encaissement enregistré tardivement à une date antérieure — la déclaration déposée reste telle quelle, et la prochaine déclaration que vous préparez porte la différence comme **Régularisation de** cette période, sur une ligne à part. Déposer cette déclaration enregistre la régularisation : elle n'est déclarée qu'une fois. Sur la CA3, les régularisations vont aux lignes 15 (TVA à reverser) et 21 (autre TVA à déduire) ; ailleurs, elles s'ajoutent aux cases du taux de la période en cours.
- Avec **TVA déductible** activée, la déclaration liste aussi la **TVA déductible** des dépenses approuvées dans la période, par taux, à part des ventes, et les totaux indiquent la **TVA à payer** ou le **Crédit de TVA**. Sur les formulaires, elle va à la ligne 20 de la CA3, à la Kz 66 de l'UStVA, à la case 4 britannique, au chiffre 400 suisse et à la ligne 108 canadienne.
- L'application ne télétransmet pas de déclaration : la France dépose par EDI-TVA ou l'espace professionnel d'impots.gouv, l'Allemagne par ELSTER. La plateforme de facturation électronique ne transporte que les factures.
- C'est une aide au dépôt, pas un conseil fiscal. Vérifiez-la avec votre comptabilité avant de la déposer.

**Voir aussi:** [Exigibilité de la TVA](help:user.money.vat.due) · [Exports comptables](help:user.invoicing.accounting-export)

<!-- anchor: user.money.vat.left-out -->
### Les factures absentes de la déclaration de TVA

**Public:** Administrateur·rice · Propriétaire

Vous voulez que chaque facture fournisseur approuvée compte dans la déclaration de TVA. DesKilo laisse une facture de côté tant que sa TVA n'est pas certaine, vous la nomme et vous permet d'indiquer ce qui manque.

**Étapes**

1. Ouvrez [Déclaration de TVA](app:/vat-declarations) et touchez **Ouvrir la déclaration**. Au-dessus des cases, vous lisez par exemple : « 1 facture n'est pas dans cette déclaration : TVA 444,00 € ». Chaque facture suit, avec son fournisseur, son numéro et la raison.
2. Touchez **Indiquer la TVA déductible** à côté de la facture.
3. Vérifiez pour chaque ligne le taux de TVA, la TVA et la **Part déductible (%)**, et activez **Prestation achetée** si la ligne en est une. Si la facture n'a pas de date, saisissez la **Date figurant sur le document**.
4. Touchez **Enregistrer**. La facture quitte la liste.
5. Si la déclaration était déjà préparée, touchez de nouveau **Préparer**, pour que ses montants comprennent la facture.

**Bon à savoir**

- **Pourquoi une facture est laissée de côté.** Elle porte de la TVA, mais quelque chose manque ou ne va pas : « Aucun taux de TVA n'est indiqué. », « La part déductible n'est pas indiquée. » ou « La TVA ne correspond pas à son taux. » Cela se répare ici. Si le taux de change manque, ou si la déduction de la TVA est désactivée pour l'entreprise, indiquer la TVA n'y change rien et aucun bouton n'est proposé.
- **Une facture sans date est comptée**, au jour de son approbation. Elle est nommée à part, pour que vous puissiez saisir la date du papier.
- **Où la trouver encore.** **Indiquer la TVA déductible** se trouve aussi sur la page de la facture et dans **Achats**. Dans le tableau d'un grand écran, la facture porte un signe à côté de son fournisseur, et le bouton est dans sa ligne. La liste des factures absentes apparaît aussi sous [La période est-elle juste ?](help:user.money.accounting.period-check) une fois la période vérifiée.
- **Qui peut le faire.** Toute personne qui a le droit **Approuver les dépenses**. Les autres lisent ce qui manque et qui peut l'indiquer. Si vous avez soumis la facture vous-même, une autre personne ayant ce droit indique sa TVA ; l'application dit qui le peut.
- **Ce qui est payé et dû ne change pas.** Seule la TVA est indiquée. Le montant de la facture reste le même.
- **Avant le dépôt, l'application demande confirmation.** Tant qu'une facture manque, ou que la liste n'a pas pu être lue, **Marquer comme déposée**, le fichier de dépôt et **Déposer via MTD** posent d'abord la question. **Annuler** ne dépose rien. **Déclarer quand même** continue sans les factures absentes.
- **Une facture d'une période déjà déposée** reste dans la liste des déclarations suivantes jusqu'à ce que sa TVA soit indiquée. La prochaine déclaration que vous préparez la reprend alors comme correction.
- Une entreprise qui ne facture pas de TVA n'en déduit pas : ses factures ne demandent rien.
- **Les paiements sur commandes sans document** ont leur propre liste, sur la page de la déclaration et dans la vérification d'une période : l'argent confirmé sur une commande qui n'a ni sa facture ni une facture d'acompte, avec la commande, le client, le jour et le montant. La liste ne change pas les chiffres de la déclaration. Une entreprise sans TVA n'en a pas. Chaque paiement dit pourquoi il y figure :
  - L'application n'établit pas de facture d'acompte dans votre pays (elle le fait aujourd'hui en France, au Royaume-Uni, en Allemagne, en Autriche et en Espagne) : demandez à un conseiller fiscal comment déclarer la TVA correspondante.
  - Les factures ponctuelles sont désactivées : activez **Factures ponctuelles**, et la facture d'acompte peut être établie.
  - Il manque quelque chose pour la facture : la liste le nomme. Complétez-le sur la page de la commande, puis choisissez **Établir la facture d'acompte**.
  - Aucune facture d'acompte n'a été établie, par exemple parce que l'argent a été reçu avant que l'application n'en établisse : choisissez **Établir la facture d'acompte**. Le paiement quitte la liste, et la vérification et la déclaration sont relues.
  - Une partie a servi à une autre facture : aucune facture d'acompte ne peut être établie pour le reste. Facturez la commande, et le paiement quitte la liste.
- **L'argent d'une période précédente** reste dans cette liste tant qu'il n'a pas de document, et la liste le dit : il peut déjà figurer dans une déclaration précédente. Regardez-y avant d'établir la facture d'acompte. Le bouton demande le droit d'émettre des factures ; qui peut seulement lire les finances voit les paiements et **Ouvrir la commande**. Avant le dépôt, l'application vous interroge aussi sur ces paiements.

**Voir aussi:** [Préparer la déclaration de TVA](help:user.money.vat.declaration) · [Remplir une facture fournisseur](help:user.money.purchases.bill-form)

<!-- anchor: user.money.einvoice.overview -->
### La plateforme de facturation électronique

**Public:** Propriétaire · Administrateur·rice facturation

Vous indiquez à DesKilo où déposer vos factures sous forme de fichiers lisibles par une machine.

<p><img src="images/user-money-einvoice-overview--f.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Plateforme de facturation électronique](app:/einvoice-config) (accessible aussi depuis **Identité légale et facturation électronique**).
2. Renseignez **URL de dépôt** et **Jeton ou identifiant**, ainsi que les deux champs facultatifs si votre plateforme les demande.
3. Touchez **Enregistrer**. **Supprimer la plateforme** efface les réglages.

**Bon à savoir**

- Toute plateforme qui accepte un envoi avec un jeton fonctionne : une plateforme agréée, un point d'accès Peppol, une plateforme nationale.
- Le jeton est stocké sur le serveur et n'est plus jamais affiché.
- Le fichier valide est une facture EN 16931. Savoir si votre pays impose une plateforme, et laquelle, est à confirmer avec votre comptable.
- Déposer le fichier est la deuxième de trois étapes : voir [Ce que l'application émet, et ce qui reste chez votre comptable](help:user.invoicing.scope).
- En Italie, en Espagne, en Pologne et en Roumanie, aucune facture réelle n'est émise avant que l'opérateur de l'installation ait enregistré l'autorisation de production de la plateforme nationale (en Italie le SdI) : sa référence et son jour, sous **Canaux nationaux de facturation électronique**, que l'opérateur trouve derrière les trois points de [Mes lieux](app:/me/spaces). Vérifiez d'abord la connexion : **Envoyer un document de test** dans l'étape facturation électronique du guide de configuration : la facture pro forma du mois en cours d'un membre, avec un numéro de test, part vers l'environnement de test de la plateforme avec ses identifiants de test. Rien n'est émis, numéroté ni comptabilisé. Une fois la plateforme d'accord, l'étape dit que le test est accepté ; il n'ouvre pas l'émission réelle. De nouveaux identifiants ou une autre identité du vendeur demandent un nouveau test et un nouvel enregistrement. Un espace qui émettait déjà sur un test continue d'émettre jusqu'à ce que l'opérateur enregistre son autorisation.

**Voir aussi:** [Envoyer une facture électronique](help:user.money.einvoice.send) · [Recevoir les factures électroniques de vos fournisseurs](help:user.money.einvoice.receive) · [Identité légale](help:user.money.legal.identity)

<!-- anchor: user.money.einvoice.endpoint -->
### URL de dépôt

**Public:** Propriétaire · Administrateur·rice facturation

L'adresse à laquelle votre plateforme reçoit les factures.

<p><img src="images/user-money-einvoice-endpoint--f.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Plateforme de facturation électronique](app:/einvoice-config).
2. Collez l'adresse dans **URL de dépôt**, exactement comme votre plateforme la documente.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Elle figure dans la documentation de votre plateforme ou chez votre prestataire.

**Voir aussi:** [Jeton ou identifiant](help:user.money.einvoice.token)

<!-- anchor: user.money.einvoice.token -->
### Jeton ou identifiant

**Public:** Propriétaire · Administrateur·rice facturation

Le secret qui prouve à la plateforme que l'envoi vient bien de vous.

<p><img src="images/user-money-einvoice-token--f.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Plateforme de facturation électronique](app:/einvoice-config).
2. Collez la clé dans **Jeton ou identifiant**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Une fois enregistré, l'écran indique « Un jeton est enregistré ». N'en saisissez un nouveau que pour le remplacer.
- Il est conservé sur le serveur et n'en ressort jamais.

**Voir aussi:** [En-tête d'authentification](help:user.money.einvoice.auth-header)

<!-- anchor: user.money.einvoice.auth-header -->
### En-tête d'authentification

**Public:** Propriétaire · Administrateur·rice facturation

Le nom de l'en-tête qui porte le jeton.

<p><img src="images/user-money-einvoice-auth-header--f.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Plateforme de facturation électronique](app:/einvoice-config).
2. Si votre plateforme attend un autre en-tête que l'en-tête standard, saisissez son nom dans **En-tête d’authentification (Authorization par défaut)**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Laissé vide, `Authorization` est utilisé.

**Voir aussi:** [Nom du champ fichier](help:user.money.einvoice.file-field)

<!-- anchor: user.money.einvoice.file-field -->
### Nom du champ fichier

**Public:** Propriétaire · Administrateur·rice facturation

Le nom du champ de formulaire qui porte le fichier de la facture.

<p><img src="images/user-money-einvoice-file-field--f.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Plateforme de facturation électronique](app:/einvoice-config).
2. Si votre plateforme attend un autre nom de champ, saisissez-le dans **Nom du champ fichier (file par défaut)**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Laissé vide, `file` est utilisé.

**Voir aussi:** [URL de dépôt](help:user.money.einvoice.endpoint)

<!-- anchor: user.money.einvoice.customer-delivery -->
### Service de remise au client

**Public:** Propriétaire · Administrateur·rice facturation

Votre client peut recevoir ses factures ailleurs que sur une plateforme gouvernementale : son propre point d'accès Peppol, un portail ou un service de dépôt convenu.

<p><img src="images/user-money-einvoice-customer-delivery--f.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Plateforme de facturation électronique](app:/einvoice-config).
2. Dans **Service de remise au client**, renseignez les mêmes quatre champs que ci-dessus.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Il est distinct de la plateforme gouvernementale. Les deux peuvent être configurés, et chaque facture propose les deux envois.

**Voir aussi:** [Envoyer une facture électronique](help:user.money.einvoice.send)

<!-- anchor: user.money.einvoice.uat -->
### Point de terminaison et jeton UAT

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez faire une répétition avant d'envoyer de vraies factures.

<p><img src="images/user-money-einvoice-uat--f.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Plateforme de facturation électronique](app:/einvoice-config).
2. Sous **Environnements de test (UAT / Dev)**, renseignez **URL d’envoi UAT** et **Jeton ou identifiant UAT**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Le choix de l'environnement n'apparaît à l'envoi que tant que le mode développeur est activé.
- Un envoi de test est enregistré comme un envoi de test.

**Voir aussi:** [Point de terminaison et jeton Dev](help:user.money.einvoice.dev)

<!-- anchor: user.money.einvoice.dev -->
### Point de terminaison et jeton Dev

**Public:** Propriétaire · Administrateur·rice facturation

Un second point de terminaison de test, pour le développement.

<p><img src="images/user-money-einvoice-dev--f.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Plateforme de facturation électronique](app:/einvoice-config).
2. Sous **Environnements de test (UAT / Dev)**, renseignez **URL d’envoi Dev** et **Jeton ou identifiant Dev**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Mêmes règles que pour l'UAT. Le véritable dépôt part toujours vers le point de terminaison de production.

**Voir aussi:** [Point de terminaison et jeton UAT](help:user.money.einvoice.uat)

<!-- anchor: user.money.einvoice.send -->
### Envoyer une facture électronique

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez remettre une facture émise sous sa forme lisible par une machine.

**Étapes**

1. Ouvrez une facture dans [Facturation](app:/invoices) et touchez **Facture électronique (XML)**.
2. Lisez le contrôle en haut de la feuille : il indique si le fichier est prêt ou ce qui manque.
3. Touchez **Envoyer à la plateforme gouvernementale**, **Envoyer au service du client**, ou téléchargez ou partagez le fichier (**Télécharger le Factur-X (PDF)** porte le XML à l'intérieur du PDF).

**Bon à savoir**

- Si quelque chose manque, la feuille le liste. **Compléter l'identité légale** vous mène à l'écran qui le corrige.
- Une facture signée avant que vous ayez complété votre identité garde ce avec quoi elle a été émise. Marquez-la comme erronée et émettez-en une de remplacement si cela compte.
- Le canal que doit utiliser un client dépend de votre pays et du client. Confirmez avec votre comptable.
- Si la réponse de la plateforme se perd alors que le document a peut-être été envoyé, la facture affiche **résultat inconnu** et **Envoyer** n'est plus proposé. Vérifiez l'enregistrement de la plateforme, puis touchez **Consigner ce qui s'est passé** et indiquez ce que vous avez constaté, pourquoi vous en êtes sûr et ce que vous avez vérifié. Une personne autorisée à émettre des factures peut le faire une fois ; rien n'est envoyé par ce geste.
- Une facture déjà partie n'est pas réécrite : si vous l'envoyez de nouveau, c'est le fichier parti qui vaut, même si les règles ont changé depuis. Si la plateforme l'a refusée, corrigez l'erreur et envoyez-la de nouveau : un nouveau fichier part, et le fichier refusé est conservé.

**Voir aussi:** [La plateforme de facturation électronique](help:user.money.einvoice.overview) · [L'écran Facturation](help:user.invoicing.hub)

<!-- anchor: user.money.einvoice.receive -->
### Recevoir les factures électroniques de vos fournisseurs

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous connectez votre plateforme française une seule fois. Ensuite, les factures électroniques de vos fournisseurs arrivent d'elles-mêmes dans DesKilo.

<p><img src="images/user-money-einvoice-receive--f.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Plateforme de facturation électronique](app:/einvoice-config) et choisissez **Plateforme agréée (PA)** sous **Canal**.
2. Sous **Plateforme française**, choisissez SUPER PDP et saisissez l'**Identifiant client** et le **Secret client** de votre compte. **Ouvrir un compte chez SUPER PDP** vous mène à sa page. Avec **Une autre plateforme avec l’interface standard**, saisissez aussi ses adresses.
3. Touchez **Enregistrer**, puis **Vérifier la connexion**. Vous lisez à quelle entreprise appartient le compte, et s'il s'agit d'un compte réel ou d'un compte de test.
4. Regardez **Recevoir les factures des fournisseurs**. La première vérification réussie de votre propre compte réel l'active. Avec un compte de test, activez-le vous-même.

**Bon à savoir**

- Tant que c'est activé, DesKilo demande chaque heure à la plateforme s'il y a de nouvelles factures. Sous l'interrupteur, vous lisez quand il a demandé pour la dernière fois, et ce qui n'a pas marché le cas échéant.
- Si vous désactivez l'interrupteur, il le reste : une vérification ultérieure ne le réactive pas. Du côté test d'une entreprise, il est désactivé jusqu'à ce que vous l'activiez là.
- Si la vérification dit que le numéro d'entreprise n'est pas le vôtre, utilisez le compte de votre propre entreprise, ou corrigez le numéro dans votre identité légale.
- La réception fonctionne dès que le serveur de votre entreprise dispose de cette fonction ; d'ici là, la vérification dit que la connexion ne peut pas encore être vérifiée. **Remise des factures au client** doit être activée, et seule une personne ayant l'autorisation **Gérer les intégrations** peut connecter la plateforme.

**Voir aussi:** [Factures électroniques reçues](help:user.money.einvoice.received) · [La plateforme de facturation électronique](help:user.money.einvoice.overview)

<!-- anchor: user.money.einvoice.received -->
### Factures électroniques reçues

**Public:** Propriétaire · Administrateur·rice facturation

Vous trouvez les factures électroniques de vos fournisseurs au même endroit et décidez de chacune.

<p><img src="images/user-money-einvoice-received--f.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez **Factures électroniques reçues** depuis [Comptabilité et TVA](app:/money/accounting), ou touchez la ligne sur les factures électroniques des fournisseurs dans **Ce qui vous attend**. Si vous vous occupez aussi des connexions, la page s'appelle **Plateforme de facturation électronique** et les factures se trouvent sous les réglages.
2. Regardez sous **Factures fournisseurs**. Ce que votre plateforme a remis est lu à l'ouverture de la page et s'y trouve avec la mention **À traiter**. Rien n'est approuvé ni payé pour autant.
3. Pour ajouter une facture que vous avez reçue vous-même, touchez **Ajouter une facture fournisseur (XML ou PDF)** ou déposez le fichier sur la page. DesKilo lit un fichier XML aussitôt ; dans un PDF, il cherche les données de facture qui l'accompagnent. Il dit ensuite si la facture est dans votre boîte, y était déjà ou a été mise de côté.
4. Touchez **Rapprocher d’une dépense** si la dépense a déjà été déposée, ou **Rejeter** et donnez un motif.
5. Regardez aussi sous **Arrivées, hors de votre boîte** : ce qui s'y trouve n'est pas encore parmi vos factures, et la raison est indiquée. Touchez **Enregistrer le fichier** pour le regarder, et **Classer quand même** si la facture est bien pour vous.

**Bon à savoir**

- Une facture adressée à une autre entreprise est mise de côté, tout comme une facture déjà présente : la même une seconde fois, ou une facture dont vous avez saisi vous-même le numéro avec une facture de ce fournisseur. Elle y attend qu’une personne décide.
- **Même numéro, mais pas la même.** Deux factures peuvent avoir le même numéro, le même jour et le même total et différer quand même, par exemple par l’échéance, les lignes ou les coordonnées bancaires. La seconde affiche alors **Même numéro que la facture du …, mais …** et nomme ce qui diffère. Rien n’a été mis de côté : les deux sont ici, et une personne décide laquelle est la bonne.
- Un fichier illisible y reste avec sa raison : un PDF sans données de facture, un fichier endommagé, des totaux qui ne concordent pas. Enregistrez le fichier et saisissez la facture à la main.
- Un PDF peut peser 10 Mo au plus. Si vous ajoutez à nouveau le même PDF, il n'est pas gardé deux fois.
- Un fournisseur qui est une entreprise liée n’apprend votre refus que si vous l’avez activé : voir [Refuser une facture et prévenir le fournisseur](help:user.money.purchases.refusal). Tout autre fournisseur ne l’apprend pas par DesKilo. Refusez la facture aussi sur votre plateforme.
- Qui voit les finances peut lire cette page sans s'occuper des connexions. Pour classer, rapprocher et rejeter, il faut aussi l'autorisation **Approuver les dépenses** : ce qui est arrivé attend qu'une personne ayant les deux ouvre la page.

**Voir aussi:** [Recevoir les factures électroniques de vos fournisseurs](help:user.money.einvoice.receive) · [La plateforme de facturation électronique](help:user.money.einvoice.overview)

<!-- anchor: user.money.reports.invoice-template -->
### Le modèle PDF de facture

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez que vos factures soient à votre image : logo, mise en page, formulations.

<p><img src="images/user-money-reports-invoice-template.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Rapports](app:/reports?section=templates) et l'onglet **Modèles**.
2. Touchez **Éditeur de rapports**.

**Bon à savoir**

- Le modèle ne change que le PDF. Le XML de la facture électronique n'est jamais modifié.
- Une facture émise garde l'original avec lequel elle a été émise : un modèle modifié ensuite ne change que les factures émises après. Des images qui rendent une facture plus lourde qu'un original ne peut l'être empêchent de conserver son original ; utilisez des images plus légères.
- Toute personne autorisée à concevoir des documents peut le faire.
- Un modèle qui ne s'affiche pas ne bloque jamais un document : la mise en page intégrée prend le relais. Elle imprime sous les totaux les mentions exigées par la loi, comme l'exigibilité de la TVA, les conditions de paiement et les pénalités de retard ; les factures regroupées imprimées derrière une facture aussi.

**Voir aussi:** [L'éditeur de rapports](help:user.money.reports.editor)

<!-- anchor: user.money.reports.editor -->
### L'éditeur de rapports

**Public:** Propriétaire · Administrateur·rice facturation

Vous concevez un document sur une page, sans écrire de code.

<p><img src="images/user-money-reports-editor.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Éditeur de rapports](app:/report-editor).
2. Choisissez le document avec les pastilles (Facture, Proforma, Relevé, relances et les autres rapports).
3. Dans **Conception**, touchez une ligne pour la modifier, ajoutez des lignes, ou faites-les glisser pour les réordonner. Touchez **Aperçu** pour voir le résultat avec vos données.
4. Touchez **Enregistrer**.

**Bon à savoir**

- Le mode **Balisage** modifie les mêmes bandes sous forme de texte.
- **Insérer une image** place un logo, un tampon ou une signature depuis la bibliothèque d'images.
- **Aperçu rapide** s'affiche instantanément avec votre facture la plus récente, ou des données d'exemple s'il n'y en a pas. **Réinitialiser au modèle par défaut** rétablit la mise en page intégrée.
- **Exporter cette maquette** et **Importer une maquette** font entrer et sortir une maquette sous forme de fichier. **Maquette positionnée (XML)** sert aux documents qui doivent correspondre à une enveloppe à fenêtre ou à un formulaire national.
- Quitter avec un travail non enregistré demande d'abord confirmation.

**Voir aussi:** [Modèles prêts à l'emploi](help:user.money.reports.presets) · [Langues](help:user.money.reports.languages)

<!-- anchor: user.money.reports.presets -->
### Modèles prêts à l'emploi

**Public:** Propriétaire · Administrateur·rice facturation

Vous partez d'une maquette terminée et vous changez ce que vous voulez.

<p><img src="images/user-money-reports-presets.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Éditeur de rapports](app:/report-editor) et choisissez un document.
2. Touchez **Modèles** et choisissez **Professionnel**, **Classique**, **Simple**, **Détaillé** ou **Lettre formelle**.
3. Confirmez le remplacement si l'app le demande, puis modifiez et **Enregistrer**.

**Bon à savoir**

- Le remplacement d'une mise en page peut être annulé avec **Annuler**.
- Les rapports structurels (plan comptable, badges, cartes QR) ont une seule mise en page fournie.
- Les modèles de facture portent déjà vos mentions légales. Ils n'impriment toujours que ce que vous avez saisi sous [Mentions de facturation](help:user.money.legal.identity).

**Voir aussi:** [L'éditeur de rapports](help:user.money.reports.editor)

<!-- anchor: user.money.reports.languages -->
### Une maquette par langue

**Public:** Propriétaire · Administrateur·rice facturation

Vos membres lisent leurs documents dans leur propre langue.

<p><img src="images/user-money-reports-languages--f.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Éditeur de rapports](app:/report-editor).
2. Sous le document, choisissez **Par défaut (toutes langues)** ou l'une des langues **EN**, **FR**, **DE**, **ES**, **IT**.
3. Modifiez les bandes pour cette langue et **Enregistrer**. **Utiliser le défaut pour cette langue** supprime une maquette propre.

**Bon à savoir**

- Un point sur une langue signifie qu'elle a sa propre maquette ; sinon elle hérite de celle par défaut.
- Le document d'un membre s'imprime dans sa langue quand une maquette existe pour elle, sinon dans la langue par défaut de l'espace.

**Voir aussi:** [Langue de l'espace](help:user.workspace.settings.language)

<!-- anchor: user.invoicing.hub -->
### L'écran Facturation

**Public:** Propriétaire · Administrateur·rice facturation

Vous ouvrez la facturation et voyez ce qu'on vous doit, ce qu'il reste à faire et les factures de chaque client.

<p><img src="images/user-invoicing-hub--tasks.en.jpg" width="280"></p>

*À faire*

<details>
<summary>Capture complète (en anglais)</summary>

<p><img src="images/user-invoicing-hub.en.jpg" width="280"></p>

</details>

**Étapes**

1. Ouvrez [Facturation](app:/invoices).
2. Lisez **À recevoir** : ce qui est **En retard**, ce qui est **Pas encore échu**, et ce qui a été **Facturé en** et **Encaissé en** ce mois-ci.
3. Avancez dans **À faire** : chaque entrée dit quoi faire, pour combien, et a un bouton qui l'ouvre. Quand il ne reste rien, elle indique **Tout est à jour.**
4. En dessous, choisissez **Ouvertes**, **En retard**, **À confirmer**, **Payées** ou **Avoirs**, et lisez la liste par **Clients** ou par **Factures**. **Rechercher** trouve un client ou un numéro.
5. Touchez **Nouvelle** pour une seule facture, et **Plus** pour **Factures payées et closes**, **Mes propres factures**, **Registre des factures**, **Modèle PDF des factures** et **Comment fonctionne la facturation**.

**Bon à savoir**

- Un client dont des locations jusqu’à aujourd’hui ne sont sur aucune facture a sa propre entrée sous **À faire** : son nom, le nombre de locations, le montant et **Facturer**. Le bouton ouvre une nouvelle facture avec ces locations ; la page du client montre la même ligne. Les dates suivantes d’une location répétée attendent que leur jour soit venu.
- Une facture qui n’a pas été émise d’elle-même a une entrée sous **À faire** ; les dépenses prévues et les passages qui n’ont pas abouti en ont une seconde. **Voir les raisons** ouvre la liste : le client, le mois, la raison et un bouton. **Ouvrir le client** mène à l’adresse manquante ; de retour dans la liste, touchez **Émettre**. La ligne disparaît dès que la facture existe. Voir [Calendrier de facturation](help:user.money.billing.schedule).
- **Facturé en** compte les mêmes factures que la vue d’ensemble, l’analyse de l’activité et le registre, et déduit les avoirs émis dans le mois : une facture compte dans son mois de facturation et, si elle n’en a pas, dans le mois de son émission. Le registre ouvert depuis un chiffre montre les factures qui le composent.
- Un avoir que l'entreprise doit n'est jamais compté dans ce qu'on vous doit : il attend dans **Rembourser les avoirs**.
- Chaque statut est un mot autant qu'une couleur : **Échéance aujourd’hui**, **Paiement reçu · à rapprocher**, **En attente de la confirmation du client**, **Suspendue**. Une facture est en retard à partir du lendemain de son échéance : c’est seulement alors qu’elle compte les jours de retard et qu’une relance est proposée.
- Vos propres factures sont dans vos finances, sous **Mes propres factures**.
- Une facture ne se modifie ni ne se supprime : une facture fausse est corrigée par une facture de remplacement.
- Tant que la liste est en cours de lecture, elle indique **Tout n’est pas encore lu.** au lieu d'un nombre ; elle compte quand tout est là.
- Dans le menu, le nombre à côté de **Factures** compte ce qui vous attend dans les factures de l'entreprise. Celui à côté de **Mes finances** ne concerne que votre propre argent.

**Voir aussi:** [Facturer le mois](help:user.invoicing.month) · [Suivre une facture](help:user.invoicing.open)

<!-- anchor: user.invoicing.month -->
### Facturer le mois

**Public:** Propriétaire · Administrateur·rice facturation

Le mois qui vient de s'achever a des clients encore à facturer, et vous les facturez en une fois.

<p><img src="images/user-invoicing-month--review.en.jpg" width="280"></p>

*À compléter*

<details>
<summary>Capture complète (en anglais)</summary>

<p><img src="images/user-invoicing-month.en.jpg" width="280"></p>

</details>

**Étapes**

1. Dans [Facturation](app:/invoices), trouvez **Facturer** et le mois dans **À faire**, et touchez le bouton de ce mois, par exemple **Vérifier avril 2027**.
2. Lisez la liste : chaque client qui a quelque chose à facturer est coché, avec son montant. **Tous** coche ou décoche tout ensemble.
3. Un client marqué **À compléter** dit ce qui manque. Touchez **Compléter**, complétez, puis revenez : le client est relu.
4. Touchez **Émettre** avec le nombre et le montant.
5. Lisez ce qui s'est passé (**Émise**, **Attend une validation** ou **Non fait**) et touchez **Terminé**.

**Bon à savoir**

- Un mois dont les crédits dépassent les frais émet un avoir : l'entreprise le doit, et il attend dans **Rembourser les avoirs**.
- Une information qui manque à votre entreprise est dite une seule fois, en haut, avec un seul **Compléter** ; rien n'est émis tant qu'elle manque.
- Ce qui n'a pas été fait reste dans **À faire**, et **Réessayer pour celles-ci** réessaie sans rien émettre deux fois.
- Qui est parti figure aussi dans la liste, avec « Était membre jusqu'en » et le mois, jusqu'à ce que son dernier mois soit facturé. Ce qui est facturé pour ce mois : [Mettre fin à une adhésion](help:user.members.leaving).
- **Sur aucune facture** n’apparaît au-dessus de la liste que tant qu’un montant accepté après l’envoi d’une facture ne figure sur aucune. **Mettre sur la facture de** suivi du mois le fait pour une entrée, et un bouton pour toutes celles qui sont sûres. Le jour reste, et rien n’est facturé deux fois.
- Une entrée **À vérifier** figure peut-être déjà sur la facture de son mois : regardez d’abord cette facture. Quand un geste ne suffit pas, la ligne dit pourquoi : aucune autre facture ne viendra pour une personne partie, ou les comptes de ce jour sont clos.
- **Voir la proforma** montre la facture d'un client avant qu'elle n'existe.

**Voir aussi:** [L'écran Facturation](help:user.invoicing.hub) · [Rembourser un avoir](help:user.invoicing.refunds)

<!-- anchor: user.invoicing.new-invoice -->
### Émettre une facture

**Public:** Propriétaire · Administrateur·rice facturation

Vous facturez un membre pour un mois.

<p><img src="images/user-invoicing-new-invoice.fr.jpg" width="280"></p>

**Étapes**

1. Dans [Facturation](app:/invoices), touchez **Nouvelle**. Pour facturer tout un mois, voyez [Facturer le mois](help:user.invoicing.month).
2. Choisissez le **Membre** et le mois. Les positions viennent de ce qui a été suivi.
3. Activez **Inclure l'annexe détaillée (présences, services, paiements)** si vous la souhaitez.
4. Touchez **Émettre la facture**.

**Bon à savoir**

- Les factures sont dérivées des données suivies et ne se composent pas à la main. La dernière ligne est le **Solde**.
- Un mois ne peut être facturé qu'une fois par membre, et un mois encore en cours vous avertit que les positions peuvent changer.
- Vous pouvez choisir une personne partie pour les mois où elle était membre. Les mois suivants ne sont pas facturés ici : faites-lui une [facture de biens ou de services](help:user.money.invoices.standalone).
- Si une information obligatoire manque, **Complétez ces informations avant d'émettre** la liste (adresse, numéro de TVA, fondement de l'exonération, taux de TVA ; aussi le pays de l'espace, qui doit être un État membre de l'Union européenne, le Royaume-Uni, la Suisse ou le Canada).
- Dans cette version, l'émission dans l'app est disponible pour les espaces établis dans les États membres de l'Union européenne, au Royaume-Uni, en Suisse et au Canada, y compris pour des clients à l'étranger : un poste, un bureau ou une salle porte votre TVA où que vive le client. Les factures à un acheteur exonéré, celles de marchandise pour l'étranger qui ne remplit pas [toutes les conditions](help:user.money.goods-abroad), et une autoliquidation sans vérification VIES valide, sont émises hors de l'app avec votre comptable, et une prestation générale à un client à l'étranger demande d'abord sa qualité (professionnel ou consommateur).
- Une facture émise est signée et immuable.

**Voir aussi:** [Assistant de clôture](help:user.invoicing.wizard)

<!-- anchor: user.invoicing.projects -->
### Mener un projet client

**Public:** Propriétaire · Administrateur·rice facturation

Vous créez un projet pour un client, vous saisissez le travail effectué et vous voyez ce qu'il rapporte et ce qu'il coûte.

<p><img src="images/user-invoicing-project-desk.fr.jpg" width="560"></p>

**Étapes**

1. Dans **Ventes et encaissements**, ouvrez [Projets](app:/money/projects) et touchez **Nouveau projet**.
2. Saisissez le **Nom** et choisissez le **Client**. Un client absent de la liste se crée avec **Nouveau client**, à la fin de celle-ci. Le reste est facultatif.
3. Touchez **Enregistrer**.

**Bon à savoir**

- **La page d'un projet a trois onglets.** **Aperçu** : où en est le projet. **Travail** : tout ce qui a été saisi, avec les boutons pour en ajouter. **Équipe** : le client, qui dirige le projet, les membres et les fournisseurs. Sur un grand écran, la page s'ouvre à côté de la liste. Tant que **Jalons de projet** est activé, il y en a un quatrième : [Jalons](help:user.invoicing.project-milestones).

<p><img src="images/user-invoicing-project-overview.fr.jpg" width="280"></p>

- **Ce que disent les chiffres.** **Temps** : travaillé jusqu'à aujourd'hui, sur les **Heures prévues**. **Budget** : prêt à facturer, sur un brouillon ou facturé, sur le **Budget HT**. **À facturer** : ce que vous pouvez facturer maintenant. **Non réglé** : facturé et non payé, TVA comprise ; tous les autres sont hors TVA. **Commandes clients** : ce que représentent les commandes confirmées de ce projet, et la part déjà facturée ; ce chiffre apparaît dès qu'il existe une telle commande. **Marge** : les ventes et les commandes clients facturées, moins les coûts.
- Le coût et la marge ne sont visibles qu'avec le droit **Saisir les factures fournisseur**. Quand un coût a été saisi avec la TVA, **Inconnu** remplace la marge.
- Une entrée dont la facture a été annulée ou entièrement créditée ne compte pas comme vente et n'est plus proposée. La page dit combien il y en a.
- **Ce qui compte, et combien de fois.** Une facture fournisseur qui suit un bon de commande du projet est un coût dès que vous la soumettez ; quand un travail enregistré nomme la même facture, seul le coût de ce travail compte. Les documents dans une autre devise ne sont pas compris dans les chiffres, sauf une facture fournisseur dont le taux de change est enregistré, et la page dit combien il en manque.
- **Documents**, sous les chiffres, liste les commandes clients, les factures et les avoirs adressés au client, les bons de commande et les factures fournisseur : d'abord les cinq plus récents, et **Tous les documents** montre les autres. Chacun ouvre sa propre page. Sans le droit **Saisir les factures fournisseur**, vous ne voyez ni bons de commande ni factures fournisseur.
- **Commander pour le projet.** **Nouveau bon de commande**, en haut de l'aperçu, ouvre une commande où le **Projet** est déjà rempli ; il est proposé à qui peut commander, tant que le projet est ouvert. Sur chaque brouillon, vous pouvez choisir le **Projet** vous-même ; les projets clôturés ne sont pas proposés. La facture du fournisseur rejoint le projet par sa commande : indiquez celle-ci dans la facture, sous **Bon de commande**.
- La **Chronologie** montre ce qui vient ensuite et ce qui a été fait en dernier. **Tout le travail** ouvre l'onglet **Travail**.
- Dans l'onglet **Travail**, touchez **+ Temps**, **+ Vente**, **+ Achat**, **+ Personne** ou **+ Événement**. Le projet est déjà choisi. Au milieu de votre journée, touchez un travail dans le [Calendrier](app:/calendar) : son projet s'ouvre sur cet onglet, là où se trouve ce travail.
- **Qui fait quoi.** Dès que l'entreprise a plusieurs membres actifs, un événement et un temps disent qui s'en charge. Un événement ouvert dont personne ne s'occupe indique **encore personne**. Dans le formulaire, le champ s'appelle **Qui s’en charge** ; avec **Attribuer**, vous confiez un événement à quelqu'un d'autre.
- **Terminé** garde, sur un événement, le jour où il a été fait ; **Rouvrir** l'annule.
- **Où un événement a lieu.** Un événement a un champ **Lieu (facultatif)**, par exemple « Chantier, 12 rue du Moulin ». Le lieu figure alors sur la ligne de l'événement, dans le calendrier et chez le membre qui s'en charge. Quand l'événement devient un temps, la note de ce temps nomme le lieu.
- **Réserver un espace.** Dans l'onglet **Travail**, **Réserver un espace** ouvre la [page de réservation](help:user.reserve.book) pour le projet. Choisissez l'espace et l'horaire comme d'habitude. Dès que la réservation est confirmée, le projet montre un événement avec son jour et ses horaires. **Réserver sans le projet** ne fait qu'une réservation. Le bouton est là tant que les réservations sont activées et que vous pouvez en faire.
- **Une réservation, un événement.** Un événement avec un espace réservé prend son jour et ses horaires de la réservation : modifiez-les là, avec **Ouvrir la réservation**. Si la réservation est annulée, l'événement reste et le dit. Si vous retirez l'événement, la réservation reste. Qui ne peut pas voir la réservation lit seulement **Un espace est réservé**.
- **Une réservation sans projet.** Une réservation qui attendait une décision, ou qui n'a pas pu entrer dans le projet, figure sous **Réservations sans projet**. **Lier cette réservation au projet** crée son événement, une seule fois même si vous insistez.
- **Déjà pris ?** Si vous saisissez un événement à une heure où cette personne a un autre travail, le formulaire indique **Aussi prévu** avec ce travail. C'est une indication ; vous pouvez enregistrer quand même.
- Dans l'onglet **Équipe**, **Ajouter à l’équipe** fait entrer un membre ou un fournisseur, avec ce qu'il fait. Un fournisseur ne reçoit pas de compte pour autant. Qui peut commander ouvre un **Nouveau bon de commande** depuis la fiche d'un fournisseur de l'équipe ; le fournisseur et le projet sont déjà choisis.
- **Le tarif d'un membre.** Tant que **Temps des membres** est activé, les membres de l'équipe [saisissent leur temps eux-mêmes](help:user.invoicing.project-time). Dans l'onglet **Équipe**, **Définir le tarif** fixe le prix auquel une de leurs heures est facturée. Sans tarif, son temps compte dans les heures et n'est pas facturable ; un nouveau tarif ne vaut que pour le temps saisi ensuite.
- **Le temps en attente.** Dans l'onglet **Travail**, **En attente d'une décision** liste le temps des membres que personne n'a encore accepté ou qui leur a été renvoyé. Il ne compte dans aucun total et n'arrive sur aucune facture. Tant que du temps attend, le projet ne peut pas être clôturé : qui peut décider l'accepte ou le refuse dans [Événements](app:/events).

<p><img src="images/user-invoicing-project-waiting.fr.jpg" width="280"></p>

- Écrivez une durée comme vous la dites : « 2 j », « 7,5 h », « 1:30 » ou « 90 min ». Une journée compte huit heures, et le champ montre comment il a lu la saisie, par exemple « 2 jours = 16 h ». Un nombre seul compte des heures.
- Quand un indépendant fait le travail, choisissez le fournisseur et saisissez le **Coût HT / h** à côté de votre prix. Le champ reprend ce que ce fournisseur a demandé en dernier sur ce projet, sinon sur un autre.
- **Choisir le travail d'une facture.** Touchez **Facturer le temps et les ventes** en haut de l'aperçu. Tout ce qui est prêt jusqu'à aujourd'hui est coché, 100 lignes au plus ; le travail d'un jour à venir se trouve sous **Prévu pour plus tard**, sans coche, et un événement planifié n'est pas proposé. En dessous figurent le **Total hors TVA** de ce qui est coché et la **Date de la prestation**, le dernier jour coché. **Créer le brouillon** ouvre le brouillon ; vérifiez-le et émettez-le comme toute facture.
- **Ce que vous ne cochez pas reste prêt** pour la prochaine facture. Une ligne que vous retirez du brouillon est prête à nouveau, elle aussi. Rien n'est facturé deux fois.
- **La facture du fournisseur est préparée en même temps.** Sous le total, une seule coche crée un brouillon de facture pour chaque fournisseur dont le travail est coché, avec une ligne par entrée. Sans cette coche, vous créez la facture plus tard avec **Créer le brouillon** sur l'entrée.
- Cette facture ajoute la TVA, au taux de la dernière facture de ce fournisseur, sinon à votre propre taux normal. Comparez-la au document avant de la soumettre. Le projet continue de compter le coût que vous avez saisi, même si la facture indique un autre montant. Le travail des fournisseurs et ses factures ne sont visibles qu'avec le droit **Saisir les factures fournisseur**.
- **Non facturable**, sur un temps ou une vente encore à facturer, l'écarte de toute facture ; son coût compte quand même. Le formulaire du temps le propose aussi, pour les heures que vous travaillez pour l'entreprise elle-même : il ne demande alors aucun prix. **Facturable** annule ce choix ; pour un temps sans prix, l'application en demande d'abord un. Dès que le travail est sur un brouillon, aucun des deux n'est proposé.
- **Des articles dans une vente.** Si vous tenez un stock, **Vendu depuis le stock**, dans le formulaire d'une vente, remplit le nom, l'unité et le prix d'une unité, avec ou sans TVA selon le prix de l'article. C'est le prix fixé pour le jour de la vente : un autre jour le redemande, sauf si vous avez saisi le vôtre. Les articles quittent le stock avec la facture.
- **Un prix TVA comprise.** Si votre entreprise facture la TVA, activez **Le prix est TTC** sous le prix quand vous avez convenu d'un montant TVA comprise. La saisie suivante commence avec le même choix. La saisie indique **TVA comprise** à côté du prix ; dans le fichier et sur papier, il a sa propre colonne, **Prix TTC**. Par exemple, 120 heures à 50,00 avec 20 % de TVA comprise font 6 000,00 sur la facture, et le projet compte 5 000,00 hors TVA. Le tarif d'un membre et le prix d'un jalon sont toujours hors TVA.
- **Clôturer le projet**, en haut de l'aperçu, met fin au travail : plus rien ne peut être ajouté ni facturé, et tout reste lisible. Tant que du travail est encore à facturer ou sur un brouillon, le projet reste ouvert et dit combien il en reste : facturez-le ou marquez-le **Non facturable**, émettez les brouillons, puis clôturez. **Rouvrir** annule la clôture.
- Le **Début** est aujourd'hui tant que vous ne le changez pas. Indiquez la **Fin** ou une **Durée** en jours, semaines ou mois : la dernière saisie compte et calcule l'autre. Un nouveau début laisse la fin où elle est.
- **Plus**, dans le formulaire, contient la catégorie, le **Responsable** (un membre actif, dès qu'il y en a plusieurs) et, avec le droit **Saisir les factures fournisseur**, le **Budget de coûts**. Quand l'entreprise facture la TVA, deux champs s'y ajoutent : le **Type de prestation**, qui détermine la TVA de quel pays s'applique aux clients à l'étranger, et le **Taux de TVA** des brouillons de facture.

<p><img src="images/user-invoicing-project-more.fr.jpg" width="280"></p>

- **Travaux sur un bâtiment à l'étranger.** Ces travaux sont taxés là où se trouve le bâtiment, et non là où est établi le client. Choisissez **Travaux sur un bâtiment ou un terrain** comme **Type de prestation** : un champ de pays apparaît, **Pays du bâtiment**. Il commence par votre propre pays ; chez vous, rien ne change. Pour un autre pays, activez **Le client doit la TVA dans ce pays** une fois que vous savez que c'est le cas. Les brouillons de facture du projet reprennent les deux.
- **Un exemple.** Un peintre de Cologne repeint un bureau à Strasbourg pour une entreprise française, pour 1 200,00 hors TVA. Il choisit la France et active **Le client doit la TVA dans ce pays**. La facture s'élève à 1 200,00, sans TVA.
- **Pas confirmé, ou un client particulier.** Le projet peut être enregistré, mais sa facture n'est pas émise. Confirmez-le sur la ligne, ou corrigez le pays. Un client particulier ne peut pas être facturé ainsi : vous devrez peut-être vous immatriculer à la TVA dans ce pays. L'application ne vous immatricule nulle part et ne donne aucun taux de TVA d'un autre pays. En cas de doute, demandez à un conseiller fiscal avant de facturer.
- **Un autre client, un autre pays ou un autre type de prestation** annule la confirmation. Vérifiez alors et activez-la de nouveau.
- **Nouvelle catégorie**, sous **Plus**, crée une catégorie, pour qui peut modifier les paramètres de l'entreprise. Pour en ajouter ou en renommer une plus tard, ouvrez **Paramètres**, puis **Données de base**, puis **Catégories de services**. Un projet plus ancien garde ses propres mots jusqu'à ce que vous choisissiez une catégorie.
- Pour modifier un projet, touchez **Modifier le projet** dans l'aperçu. Si la modification est refusée, par exemple parce qu'une nouvelle période laisserait du travail enregistré en dehors, le formulaire dit pourquoi et garde votre saisie.
- **Quand quelqu'un d'autre a modifié le projet entre-temps.** Des modifications de champs différents restent toutes les deux. Si vous avez modifié le même champ, le formulaire le nomme et n'enregistre rien. Touchez de nouveau **Enregistrer** pour garder votre saisie, ou **Recharger le projet** pour voir l'état actuel ; votre saisie est alors perdue.

**Voir aussi:** [Émettre une facture](help:user.invoicing.new-invoice)

<!-- anchor: user.invoicing.project-time -->
### Saisir votre temps sur un projet

**Public:** Membre · Administrateur·rice · Propriétaire

Vous avez travaillé sur un projet et vos heures doivent compter pour lui. Vous les mesurez au chronomètre ou les saisissez vous-même, et vous voyez si elles ont été acceptées. La page ne vous montre ni tarif ni client.

<p><img src="images/user-invoicing-project-time.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Temps](app:/time) dans le menu et touchez **Démarrer**.
2. Touchez **Arrêter** quand vous avez fini. Votre temps indique alors **Pas encore enregistré**.
3. Touchez **Compléter** sur ce temps. Vérifiez le **Projet**, le **Jour** et la **Durée**, et dites sous **Qu’avez-vous fait ?** quel était le travail.
4. Touchez **Enregistrer**.

Sans chronomètre, touchez **Saisir du temps** à côté de **Mon temps** et remplissez le même formulaire. Indiquez la **Durée**, par exemple « 2 h » ou « 1:30 » ; **Heure de début (facultatif)** garde l'heure à laquelle vous avez commencé. Si vous n'êtes que dans l'équipe d'un seul projet, il est déjà choisi.

**Bon à savoir**

- **Pendant que le chronomètre tourne.** Touchez **Indiquer le projet et le travail** pour dire ce qu'il mesure, ou faites-le plus tard avec **Compléter**.
- **Le même travail, encore.** **Reprendre** sur un temps, ou sur un événement sous **Mes tâches**, démarre un nouveau chronomètre pour ce travail. Celui qui tourne s'arrête à ce moment et attend comme **Pas encore enregistré**.
- **Sur cet appareil seulement.** Le chronomètre reste sur l'appareil où vous l'avez démarré et continue quand l'application est fermée. **Démarrer** et **Arrêter** n'ont pas besoin de connexion ; **Enregistrer**, si.
- **Abandonner** retire définitivement un temps que vous n'avez pas enregistré.
- **Avant d'enregistrer.** Personne d'autre ne voit ce temps, et il ne compte pas.
- **Qui peut saisir.** **Temps** figure dans le menu tant que **Temps des membres** est activé sous [Fonctionnalités](app:/features), pour qui a le droit **Saisir son temps sur les projets**. Le formulaire propose les projets ouverts dont l'équipe vous nomme. Si vous n'y avez pas de tarif, il dit que ce temps est enregistré comme non facturable ; la personne qui suit le projet peut lui donner un prix plus tard. Si vous émettez vous-même les factures, vous n'avez personne à solliciter : si aucun projet ouvert ne vous nomme, **M'ajouter** sur la page vous inscrit à l'un d'eux avec votre tarif, ou **Nouveau projet** crée le premier. S'il ne manque que le tarif, le formulaire propose **Définir le tarif** à côté de cette ligne, et ce que vous avez saisi ou chronométré reste.
- **Une salle pour votre travail.** **Réserver un espace** sur la page **Temps** ouvre la [page de réservation](help:user.reserve.book) ; votre réservation apparaît ensuite sous **Mes tâches**. **Lier cette réservation à un projet** fait de même pour une réservation antérieure. Le temps que vous en saisissez prend son jour et ses horaires de la réservation.
- **Ce que le formulaire refuse.** Un jour à venir, un jour en dehors des dates du projet et plus de 24 heures dans une saisie. Il le dit au champ, avant tout envoi.
- **Tant qu'il n'est pas accepté.** Sous **Mon temps**, il indique **En attente d'une décision** ; **Retirer** vous le rend. Un temps refusé, ou resté sept jours sans réponse, vous revient aussi : il indique **Pas encore compté : corrigez-le ou retirez-le**, avec le motif s'il y en a un. Touchez **Corriger et renvoyer** ou **Retirer** : d'ici là, il ne compte pas.
- **Accepté**, le temps compte pour le projet et vous ne pouvez plus le modifier. Si votre activité ne demande aucune décision, votre temps est accepté dès que vous l'enregistrez.

**Voir aussi:** [Accepter ou refuser une demande](help:user.collaborate.accept) · [Mener un projet client](help:user.invoicing.projects)

<!-- anchor: user.invoicing.project-schedule -->
### Planifier un projet

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez savoir quand un projet peut se terminer, et quelle tâche en décide. Le planning dessine les tâches, ce qui dépend de quoi, et les jalons.

**Étapes**

1. Ouvrez un projet et touchez **Planning**.
2. Touchez **Nouvelle tâche**. Dites **Ce qu'il y a à faire** et combien de **Jours ouvrés** il faut ; 0 en fait un jalon. Sous **Commence après**, choisissez les tâches qu'elle attend.
3. Lisez au-dessus du diagramme quand le projet se termine. Une tâche marquée **Détermine la date de fin** déplace la fin avec chaque jour qu'elle dure en plus ; les autres montrent leurs **Jours de marge**.
4. Faites glisser une tâche vers un autre jour, tirez sur sa fin, ou faites-la glisser sur une autre tâche pour qu'elle commence après elle. Tout ce qui l'attend suit tant que vous la tenez. **Annuler** défait la modification.

**Bon à savoir**

- Le travail est prévu les jours où votre entreprise est ouverte. **Pas avant** empêche une tâche de commencer trop tôt.
- Le planning contient les tâches et les jalons. Un événement avec son jour et son **Lieu (facultatif)**, par exemple une réunion de chantier, se trouve dans l'onglet **Travail** et dans le [Calendrier](app:/calendar).
- Un jalon peut porter le jour que vous avez **Promis pour le** ; s'il recule, le diagramme continue de montrer ce jour. La **Fin** du projet est son **Échéance** dans le diagramme.
- Quand une tâche est faite, saisissez **Réellement commencé le** et **Réellement terminé le** : ce qui l'attend est planifié à partir de ces jours.
- Le planning existe dès que **Planning de projet** est activé, sous [Fonctionnalités](app:/features). **Enregistrer comme fichier d'agenda** transmet ses jours à Outlook, Calendrier Apple ou Google Agenda.

**Voir aussi:** [Mener un projet client](help:user.invoicing.projects) · [Jour, semaine, mois et liste dans le Calendrier](help:user.reserve.calendar-views)

<!-- anchor: user.invoicing.project-milestones -->
### Jalons et prix fixes

**Public:** Propriétaire · Administrateur·rice facturation

Vous avez convenu avec un client de ce qu'un projet livre et pour quand, peut-être chaque partie à un prix fixe. Les jalons disent combien est livré et mettent le prix sur une facture une fois la partie terminée.

**Étapes**

1. Activez **Jalons de projet** sous [Fonctions](app:/features). La page d'un projet a alors l'onglet **Jalons**.
2. Ouvrez un projet, touchez **Jalons**, puis **Ajouter le premier jalon**.
3. Dites sous **Ce qui est livré** de quoi il s'agit. Le jour sous **Échéance** est compris dans les dates du projet ; vous pouvez l'omettre.
4. Donnez-lui un **Poids**, un nombre entier. La ligne en dessous dit combien de pour cent du projet cela fait aujourd'hui.
5. Si vous avez convenu d'un prix, saisissez le **Prix fixe HT**. Activez **Le client l'accepte** si rien n'est facturé avant l'accord du client.
6. Quand c'est fait, touchez **Marquer comme atteint**, puis **Enregistrer l'acceptation** si le client l'accepte. Touchez ensuite **Vérifier** pour mettre le prix sur une facture.

**Bon à savoir**

- **Ce qui est livré.** L'aperçu montre le poids des jalons atteints par rapport au poids de tous, et lequel vient ensuite. Un jalon trois fois plus lourd compte trois fois plus.
- **Ce que le prix comprend.** Le temps saisi pour un jalon qui a un prix fait partie de ce prix et n'est pas facturé. Activez **Le facturer en plus du prix** pour une heure qui s'y ajoute. Si vous fixez un prix plus tard, l'application dit combien d'heures ouvertes en font désormais partie.
- **Pour quel jalon est un travail.** Le formulaire d'un temps, d'un événement ou d'une vente le demande. Pour un travail déjà saisi, touchez **Choisir le jalon** sur sa carte. Le choix de ce qui va sur une facture présente le travail par jalon.
- **Une fois sur un brouillon ou une facture**, le prix et l'acceptation restent tels quels. Retirez la ligne du brouillon pour les changer.
- **Rouvrir** annule le fait qu'il est atteint. **Archiver** met un jalon de côté, **Restaurer** le ramène. **Retirer** n'existe que s'il n'a jamais été atteint et qu'aucun travail ne le nomme.
- **Clôturer le projet.** Tant qu'un jalon avec un prix attend le client, le projet reste ouvert et le dit.
- Un jalon daté figure aussi dans le calendrier, pour qui facture, et comme repère sur le **Planning**. Les jalons que vous y planifiez comme tâches sont distincts : ils décident de la fin du projet.

**Voir aussi:** [Mener un projet client](help:user.invoicing.projects) · [Planifier un projet](help:user.invoicing.project-schedule)

<!-- anchor: user.invoicing.project-report -->
### Le travail d'un projet sous forme de rapport

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez savoir ce qui a été fait sur un projet en une semaine ou un mois, par qui et pour quelle partie, ou le facturer. La liste du travail y répond : restreignez-la, lisez ce qu'elle représente, puis imprimez-la, exportez-la ou facturez-la.

**Étapes**

1. Ouvrez un projet et touchez **Travail**.
2. Restreignez la liste : touchez **Cette semaine**, ou **Toutes les dates** pour choisir les jours. **Personne**, **Jalon**, **Type** et **État** la restreignent davantage. Sur un téléphone, ils se trouvent derrière **Filtrer**, qui indique combien sont actifs.
3. Lisez les totaux au-dessus des lignes : **Heures**, **Heures facturables** et **Ventes HT**.
4. Touchez **Imprimer (PDF)** pour une feuille avec ces lignes et leurs totaux, ou **Exporter (CSV)** pour un fichier qu'un tableur ouvre.
5. Pour facturer, cochez le travail et touchez **Facturer la sélection**. Le choix de ce qui va sur la facture s'ouvre avec ces lignes cochées.
6. **Effacer les filtres** ramène toute la liste.

**Bon à savoir**

- **Les totaux sont ceux des lignes affichées**, pas de tout le projet. Sans filtre, ce sont les chiffres de l'aperçu.
- **Par jour de travail.** Le travail compte au jour où il a été fait, pas au jour où il a été saisi ou facturé. Ce qui est prévu pour un jour ultérieur n'est pas compté ; une ligne en dessous dit combien c'est.
- **Seul le travail terminé peut être coché**, c'est-à-dire celui dans l'état **À facturer**. Une ligne qui ne peut pas être cochée dit pourquoi.
- **Jalon** est là tant que l'entreprise utilise les jalons. Un filtre sur un jalon ou une personne qui n'existe plus le dit et laisse la liste vide.
- **Qui voit quoi.** **Imprimer (PDF)** et **Exporter (CSV)** demandent le droit **Exporter la comptabilité et les données**. **Coût HT** et le travail des fournisseurs sont là avec le droit **Saisir les factures fournisseur**, sur la page, dans le fichier et sur papier. Regardez les colonnes avant de remettre une feuille à un client : elle montre vos coûts si vous avez le droit de les lire.
- L'adresse de la page garde les filtres : un lien que vous partagez ouvre la même liste pour qui a le droit de la voir.
- **Pour votre propre temps**, la page **Temps** a le même choix de jours. Elle dit combien d'heures des jours affichés comptent ; le temps qui attend encore une réponse ne compte pas.
- **Sur tous les projets**, l'[Analyse d'activité](app:/bi) montre **Heures sur les projets** et **Marge des projets** pour la période choisie ; une ligne mène à son projet. La marge demande les droits de voir les finances et de saisir les factures fournisseur. Une facture y compte en entier, y compris ses lignes saisies à la main : la marge peut donc différer de celle de la page du projet.

**Voir aussi:** [Mener un projet client](help:user.invoicing.projects) · [Jalons et prix fixes](help:user.invoicing.project-milestones) · [Saisir votre temps](help:user.invoicing.project-time)

<!-- anchor: user.invoicing.open -->
### Suivre une facture

**Public:** Propriétaire · Administrateur·rice facturation

Vous ouvrez une facture et voyez où elle en est, ce qui s'est passé et la seule chose à faire maintenant.

<p><img src="images/user-invoicing-open--history.en.jpg" width="280"></p>

*Ce qui s’est passé*

<details>
<summary>Capture complète (en anglais)</summary>

<p><img src="images/user-invoicing-open.en.jpg" width="280"></p>

</details>

**Étapes**

1. Dans [Facturation](app:/invoices), touchez un client, puis la facture (ou touchez-la dans la liste par **Factures**).
2. Lisez le haut : ce qui reste dû sur le total et l'échéance, ou **Payée en totalité**.
3. Lisez **Ce qui s’est passé** : l'émission, si et quand elle a été envoyée par e-mail, l'échéance, chaque relance, un paiement déclaré par le client, le paiement.
4. Utilisez l'action du bas : **Paiement reçu**, **Partager la relance** avec son niveau, **Confirmer le paiement**, **Rapprocher le paiement** ou **Rembourser**.
5. Touchez **Plus** pour le PDF (**Voir le PDF**, **Télécharger le PDF**, **Partager le PDF**), **Suspendre les relances**, **Rapprocher un paiement** et les **Corrections** : **Corriger par une facture de remplacement**, **Annuler cette facture, émise par erreur**, **Passer le reste en perte**.

**Enregistrer un paiement.** Le client paie au comptoir ou l'argent est sur votre compte : touchez **Paiement reçu** sur la facture. Le **Montant** est ce qui reste dû, le **Jour** est aujourd'hui ; modifiez l'un ou l'autre s'il était différent, mais le jour n'est jamais après aujourd'hui. Le paiement compte ce jour-là, aussi dans la déclaration de TVA, tant que le mois est ouvert et que sa déclaration n'est pas déposée ; sinon il compte à partir d'aujourd'hui. Il ne compte jamais avant le jour de la facture. Choisissez le **Mode de paiement** : **Espèces**, **Carte**, **Virement**, **Chèque** ou un autre ; celui convenu sur la facture, ou le dernier utilisé, est déjà choisi. **Ajouter une note** si besoin, puis touchez **Enregistrer**. La facture d'une commande se paie de la même façon, sur sa propre page.

**Une partie, ou plus que le montant dû.** Avant d'enregistrer, le formulaire dit à quoi mène le montant : **La facture est payée**, combien reste à payer, ou combien reste en crédit pour le client. Après une partie, **Paiement reçu** reste sur la page pour le reste. Un crédit paie une autre facture dès que vous l'en rapprochez.

**Quand le paiement attend.** Sans règle de validation pour les paiements, un paiement que vous enregistrez pour un client compte tout de suite. Avec une règle, il peut attendre : la page indique alors **En attente de la confirmation du client** ou, si le client n'a pas d'accès, **Attend une seconde validation**. La seconde personne le trouve sous **En attente de votre confirmation**, voir [Accepter ou refuser une demande](help:user.collaborate.accept). Un paiement sur votre propre facture attend quelqu'un d'autre, qui touche **Confirmer le paiement** ou **Non reçu** sur la facture ; si vous êtes propriétaire et que la règle dit **Le propriétaire peut valider le sien** et ne demande qu'une personne, ou si personne d'autre ne peut décider, il compte tout de suite. Tant qu'un paiement attend, aucun autre ne peut être enregistré sur cette facture.

**Bon à savoir**

- **Par e-mail** envoie la facture à l'adresse de la fiche de facturation du client. Si elle n'en porte aucune, la facture part à l'adresse du compte du client ou, pour un membre sans compte, à celle du profil que vous tenez pour lui. **Renvoyer** l'envoie une fois de plus, à l'adresse qui y figure alors. Les relances partent à la même adresse. Un e-mail accepté par le fournisseur ne prouve pas qu'il a été lu.
- Quand la page dit que le client n'a pas d'adresse, ou qu'une adresse n'est pas complète, **Saisir l'adresse e-mail** ouvre la fiche où elle se saisit. Un client qui a un compte tient lui-même son adresse à jour.
- Depuis le côté test, la facture vous parvient à vous, pas au client, et la page le dit avant l'envoi : voir [À quoi sert un espace de test](help:user.advanced.test-space).
- Suspendue, aucune relance ne part tant que vous ne la levez pas.
- Tant qu'un autre paiement attend sa validation, aucune relance ne part, ni partagée ni par e-mail, et **Passer le reste en perte** n'est pas proposé. La page dit pourquoi. Refusez le paiement, et les deux reviennent.
- Le remplacement ou l'annulation sont proposés tant que rien n'est rapproché de la facture, **Passer le reste en perte** dès qu'une partie a été payée. Une facture ne se modifie jamais. Si sa marchandise est partie, l'annulation demande où elle est : voir [La marchandise d'une facture annulée](help:user.money.invoices.goods-cancelled).
- Un client qui dit avoir payé attend votre réponse : vérifiez votre banque, puis **Confirmer le paiement** ou **Non reçu**. Seule une personne qui peut en décider maintenant a ces boutons ; les autres lisent **Attend une seconde validation**.
- **Quand un paiement approuvé ne règle pas sa facture.** Vous lisez aussitôt quelle facture reste ouverte et pourquoi : il ne restait rien du paiement pour elle, le paiement est dans une autre devise, ou la facture était déjà rapprochée, annulée ou reprise dans une autre. Tant que la facture attend, cela figure aussi dans [Ce qui vous attend](app:/attention), même pour un paiement en ligne, et sur sa page, où **Rapprocher le paiement** ouvre les paiements du client. Seules les personnes qui peuvent émettre des factures le voient là.
- **Règles fiscales appliquées**, replié sous les montants, nomme les règles fiscales datées selon lesquelles la facture ou l'avoir a été établi : la règle, le jour où sa version commence et le jour auquel elle a été lue. Un avoir nomme celles de la facture qu'il corrige. Un document plus ancien n'a pas cette partie. Pour imprimer ces lignes, placez le champ `tax_rules` dans votre modèle de facture ; aucun modèle prêt à l'emploi ne les imprime.

**Voir aussi:** [Partager les relances](help:user.invoicing.reminders) · [Rapprocher un paiement reçu](help:user.invoicing.payments)

<!-- anchor: user.invoicing.reminders -->
### Partager les relances

**Public:** Propriétaire · Administrateur·rice facturation

Dans votre espace, les relances se partagent à la main, et certaines sont dues.

<p><img src="images/user-invoicing-reminders--queue.en.jpg" width="280"></p>

*Relances à partager*

<details>
<summary>Capture complète (en anglais)</summary>

<p><img src="images/user-invoicing-reminders.en.jpg" width="280"></p>

</details>

**Étapes**

1. Dans [Facturation](app:/invoices), trouvez **Partager les relances à la main** dans **À faire** et touchez **Partager les relances**.
2. Chaque ligne nomme le client, le montant et le retard, avec son niveau (Relance 1, …). **Aperçu** montre la lettre.
3. Touchez **Partager** sur une ligne et envoyez la lettre comme vous le souhaitez ; le bouton sous la liste partage la suivante.
4. Quand le client a une adresse e-mail, **Envoyer par e-mail** l'envoie ; un bouton à la fin envoie par e-mail chaque ligne qui a une adresse.
5. Touchez **Terminé** quand la file dit ce qui a été partagé.

**Bon à savoir**

- Une relance n'est enregistrée sur sa facture que si elle a vraiment été partagée ou envoyée. Un partage que vous avez fermé n'enregistre rien.
- Si de l'argent reçu n'est pas encore affecté, la file vous demande de le vérifier d'abord (**À vérifier d'abord : argent reçu et non affecté**) : le client a peut-être payé.
- Quand les relances partent d'elles-mêmes, cette entrée n'est pas dans **À faire** ; **Règles** dit comment elles fonctionnent.
- **Rapprocher** ouvre les paiements de ce client dans une page au-dessus des relances ; Retour y ramène, telles que vous les avez laissées.

**Voir aussi:** [Règles de relance](help:user.money.reminders.rules) · [Relances automatiques](help:user.money.reminders.automatic)

<!-- anchor: user.invoicing.payments -->
### Rapprocher un paiement reçu

**Public:** Propriétaire · Administrateur·rice facturation

Un paiement est déjà sur le compte du client, par exemple depuis le relevé bancaire, et vous dites quelles factures il paie. Pour enregistrer l'argent reçu pour une facture, utilisez **Paiement reçu** sur la facture : voir [Suivre une facture](help:user.invoicing.open).

<p><img src="images/user-invoicing-payments--payment.en.jpg" width="280"></p>

*Paiements à rapprocher*

<p><img src="images/user-invoicing-payments--assignment.en.jpg" width="280"></p>

*Affecter aux factures*

<details>
<summary>Capture complète (en anglais)</summary>

<p><img src="images/user-invoicing-payments.en.jpg" width="280"></p>

</details>

**Étapes**

1. Dans [Facturation](app:/invoices), trouvez **Rapprocher des paiements** dans **À faire** et touchez **Rapprocher des paiements**, puis **Rapprocher** sur le client.
2. **Paiements à rapprocher** montre chaque paiement reçu avec les factures qu'il peut payer ; **Même montant** marque celle qui correspond.
3. Touchez cette facture pour la rapprocher, ou **Affecter aux factures** pour répartir un paiement sur plusieurs.
4. Dans **Affecter aux factures**, cochez les factures et vérifiez les montants ; la plus ancienne est payée d'abord. Touchez **Affecter aux factures** pour confirmer.

**Bon à savoir**

- Ce qui reste du paiement reste en crédit sur le compte du client, et la feuille dit combien.
- Une facture payée en partie demande une note.
- Un rapprochement peut attendre une seconde approbation quand une règle le demande. D'ici là, un crédit gardé d'un trop-perçu figure dans le solde du client mais ne paie rien. Rejeter le paiement reprend ce crédit et rouvre la facture.
- Une fois l'approbation donnée, une personne affecte cet avoir à une facture ; aucune facture mensuelle ne le déduit d'elle-même. Un paiement dont l'avoir paie déjà une facture ne peut pas être rejeté tant que cela n'est pas annulé.
- Rien n'est enregistré si quelque chose a changé entre-temps : la page relit le paiement et dit pourquoi.
- **Paiements à rapprocher** est une page avec sa propre adresse : Retour ramène d'où vous venez. Après le dernier paiement, elle reste ouverte et dit qu'il n'y a plus rien à rapprocher.

**Voir aussi:** [Suivre une facture](help:user.invoicing.open) · [La page d'un client et son relevé](help:user.invoicing.customer)

<!-- anchor: user.invoicing.refunds -->
### Rembourser un avoir

**Public:** Propriétaire · Administrateur·rice facturation

L'entreprise doit de l'argent à un client sur un avoir, et vous enregistrez qu'il a été remboursé.

<p><img src="images/user-invoicing-refunds--refund.en.jpg" width="280"></p>

*L’entreprise doit ce remboursement*

<details>
<summary>Capture complète (en anglais)</summary>

<p><img src="images/user-invoicing-refunds.en.jpg" width="280"></p>

</details>

**Étapes**

1. Dans [Facturation](app:/invoices), trouvez **Rembourser les avoirs** dans **À faire** et touchez **Rembourser les avoirs**.
2. Touchez le client, puis l'avoir : il indique **Remboursement dû** et **L’entreprise doit ce remboursement**.
3. Touchez **Rembourser**, vérifiez le montant, le jour et le mode, puis touchez **Rembourser**. [Rembourser un avoir au client](help:user.money.invoices.pay-back) explique le formulaire.

**Bon à savoir**

- Un avoir n'est jamais compté dans **À recevoir**.
- Une fois tout remboursé, l'avoir indique **Remboursée** et quitte **À faire**.

**Voir aussi:** [Facturer le mois](help:user.invoicing.month)

<!-- anchor: user.invoicing.customer -->
### La page d'un client et son relevé

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez tout sur un client : ce qu'il doit, ses factures et un relevé à lui envoyer.

<p><img src="images/user-invoicing-customer--balance.en.jpg" width="280"></p>

*Doit*

<p><img src="images/user-invoicing-customer--story.en.jpg" width="280"></p>

*Historique*

<details>
<summary>Capture complète (en anglais)</summary>

<p><img src="images/user-invoicing-customer.en.jpg" width="280"></p>

</details>

**Étapes**

1. Dans [Facturation](app:/invoices), touchez le client.
2. Lisez ce qu'il **Doit**, ou **Rien à payer**, et son crédit éventuel : les paiements qu'aucune facture n'a encore pris. Ce qu'il garde d'une facture annulée y figure sous **Livré, non facturé** : voir [La marchandise d'une facture annulée](help:user.money.invoices.goods-cancelled).
3. Lisez les **Factures** et l'**Historique** : émissions, paiements, relances partagées, paiements déclarés.
4. Touchez **Relevé de compte** pour les éléments ouverts à ce jour, ou **Relevé sur une période** pour les mouvements entre deux dates avec le solde d'ouverture et de clôture.

**Bon à savoir**

- Un relevé est dans une seule devise ; s'il y en a plusieurs, vous choisissez laquelle.
- S'il n'y a rien d'ouvert, il n'y a pas de relevé à ce jour à imprimer.
- Dans un relevé sur une période, les soldes avant le premier jour enregistré sont reconstitués à partir des données d'aujourd'hui, et le relevé le dit.
- Un paiement figure au jour où l'argent est arrivé. Le relevé d'un jour passé, imprimé à nouveau, peut donc montrer un paiement que vous avez saisi depuis.

**Voir aussi:** [Rapprocher un paiement reçu](help:user.invoicing.payments)

<!-- anchor: user.invoicing.wizard -->
### L'assistant de clôture

**Public:** Propriétaire · Administrateur·rice facturation

Un seul parcours guidé pour la routine financière : émettre, envoyer, relancer, enregistrer les paiements, rapprocher et clôturer.

<p><img src="images/user-invoicing-wizard.fr.jpg" width="280"></p>

**Étapes**

1. Dans [Facturation](app:/invoices), touchez **Plus** puis **Assistant de clôture** (ou ouvrez l'[Assistant de facturation](app:/invoicing/wizard)).
2. Choisissez la passe : **Début de mois** (abonnements que les membres paient d'avance, pour le mois à venir) ou **Fin de mois** (usage, consommation et frais supplémentaires du mois qui vient de s'achever). La date en propose une.
3. Suivez les étapes : **Revue**, **Émettre**, **Envoyer**, **Relancer**, **Paiements**, **Rapprocher**, **Clôturer**, **Récapitulatif**.
4. Touchez **Suivant** à chaque étape, et **Terminer** à la fin.

**Bon à savoir**

- Vous pouvez décocher un membre pour l'exclure d'un lot ; les membres déjà traités apparaissent comme faits.
- **Récapitulatif** liste ce que la passe a fait, ce qui reste ouvert et à qui c'est le tour.
- Une étape sans rien à faire le dit.

**Voir aussi:** [L'écran Facturation](help:user.invoicing.hub) · [Regrouper des factures](help:user.invoicing.settlement)

<!-- anchor: user.invoicing.settlement -->
### Regrouper des factures en une seule

**Public:** Propriétaire · Administrateur·rice facturation

Un membre a plusieurs factures ouvertes et ne doit en payer qu'une.

<p><img src="images/user-invoicing-settlement.fr.jpg" width="280"></p>

**Étapes**

1. Dans [Facturation](app:/invoices), touchez **Plus** puis **Regrouper des factures en une**.
2. Choisissez au moins deux factures ouvertes du même membre.
3. Confirmez. On vous demande si vous voulez joindre les factures regroupées.

**Bon à savoir**

- La nouvelle facture est celle qui est due et relancée. Les originales restent lisibles derrière elle.
- Les lignes et la TVA sont reprises ; la déclaration de TVA compte les originales une seule fois.
- Une commande dont la facture est regroupée montre le paiement de la nouvelle facture et y mène. Un paiement s’enregistre sur la nouvelle facture, pas sur les originales, et aucune relance ne part pour une originale. Dans **Mes entreprises**, la nouvelle facture compte parmi les impayées et les factures en retard, les originales n’y comptent plus.
- Ce pour quoi une facture a été établie suit aussi la nouvelle facture : dès qu’elle est payée en entier, un pass est valable, un rendez-vous qui attendait son acompte est confirmé et une place dans un cours est réservée. Un paiement partiel ne change encore rien.

**Voir aussi:** [Factures en cours](help:user.invoicing.open)

<!-- anchor: user.invoicing.shared-expense -->
### Répartir une dépense partagée

**Public:** Propriétaire · Administrateur·rice facturation

Un coût partagé par la communauté est réparti entre les membres.

<p><img src="images/user-invoicing-shared-expense.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Mes finances](app:/money) et touchez **Répartir une dépense**, à côté de **Achats**.
2. Décrivez **La dépense**, puis choisissez **Répartir selon** : **Parts égales**, **Abonnement**, **Usage** ou **Clé personnalisée**.
3. Vérifiez les **Parts**, décochez toute personne à **Exclure**, et touchez **Comptabiliser les parts**.

**Bon à savoir**

- Une fois comptabilisées (après validation, si une règle l'exige), les parts arrivent en lignes sur la prochaine facture d'usage de chaque membre.
- **Annulation — rendre sous forme d'avoirs** restitue l'argent.
- **Mémoriser cette règle** reproposera la règle ajustée le mois suivant.

**Voir aussi:** [L'assistant de clôture](help:user.invoicing.wizard)

<!-- anchor: user.money.reminders.rules -->
### Règles de relance

**Public:** Propriétaire · Administrateur·rice facturation

Vous décidez quand et à quelle fréquence une facture en retard est relancée.

<p><img src="images/user-money-reminders-rules.fr.jpg" width="280"></p>

**Étapes**

1. Dans [Facturation](app:/invoices), touchez **Plus** puis **Règles de relance**.
2. Réglez **Nombre de niveaux de relance**, **Jours pour payer avant la première relance** et **Jours entre les relances**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Les relances impriment les mentions de paiement que vous avez configurées.
- Une relance est enregistrée sur la facture et apparaît comme un badge **Rappelé**.

**Voir aussi:** [Relances automatiques](help:user.money.reminders.automatic) · [Modalités de règlement](help:user.money.legal.payment-terms)

<!-- anchor: user.money.reminders.automatic -->
### Relances automatiques

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez que les relances partent toutes seules.

<p><img src="images/user-money-reminders-automatic.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez **Règles de relance** depuis **Plus** dans Facturation.
2. Activez **Relances automatiques**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Une fois par jour, les factures qui ont dépassé leur échéance enregistrée passent au niveau suivant, pour le montant encore dû.
- Jamais tant qu'un paiement est en attente ou que la facture est suspendue. Les factures sans échéance enregistrée vous sont laissées.
- Désactivées : vous envoyez chaque relance vous-même.
- Quand cela s'exécute : chaque matin sur le serveur si l'installation planifie des tâches, sinon quand un administrateur ouvre Finances. L'opérateur de votre serveur sait ce qui s'applique.
- L’acceptation d’une demande push par le serveur ne prouve pas sa réception par un appareil. Le résultat reste inconnu lorsque le service push ne révèle pas la livraison ; le rappel reste enregistré et la somme due ne change pas.

**Voir aussi:** [Règles de relance](help:user.money.reminders.rules)

<!-- anchor: user.invoicing.register -->
### Le registre des factures

**Public:** Propriétaire · Administrateur·rice facturation

Toutes les factures dans une seule liste triable.

<p><img src="images/user-invoicing-register.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Registre des factures](app:/invoice-register).
2. Choisissez l'**Année** ou **Toutes les années**.
3. Triez par **Numéro**, **Date**, **Nom** ou **Montant** ; le total est en bas.

**Bon à savoir**

- Les membres voient les leurs ; les personnes qui émettent des factures voient celles de l'espace.
- L'export comptable part d'ici.

**Voir aussi:** [Exports comptables](help:user.invoicing.accounting-export)

<!-- anchor: user.money.accounting-journals -->
### Vos journaux comptables

**Public:** Propriétaire

Le logiciel de votre comptable connaît vos journaux sous ses propres codes, et vous voulez que chaque export les utilise.

<!-- image: user-money-accounting-journals -->

**Étapes**

1. Ouvrez [Comptabilité et TVA](app:/money/accounting) et touchez **Journaux comptables**.
2. Pour **Ventes**, **Banque**, **Achats** et **Opérations diverses**, saisissez le **Code** et le **Libellé** qu'utilise votre comptable.
3. Touchez **Enregistrer**. **Utiliser les codes standard** remet les codes standard du pays.

**Bon à savoir**

- Chaque export comptable de l'application les utilise : le FEC, le journal générique, les grands livres SAF-T et les livres imprimés.
- Un code n'a ni saut de ligne, ni tabulation, ni |, et deux journaux n'ont jamais le même code ; le formulaire dit quel champ corriger.
- Un code modifié change aussi les numéros d'écriture d'une période exportée à nouveau.
- Les envois vers Pennylane et Business Central utilisent aussi ces codes ; le journal doit y exister sous le même code.

**Voir aussi:** [Exports comptables](help:user.invoicing.accounting-export)

<!-- anchor: user.invoicing.accounting-export -->
### Exports comptables

**Public:** Propriétaire · Administrateur·rice facturation

Vous remettez à votre comptable les factures et les paiements de l'année.

Les fichiers établis à partir des livres contiennent les journées clôturées de la caisse. La liste pour votre comptable (CSV) a une ligne pour chaque journée clôturée et chaque taux de TVA, et une pour chaque correction ; une facture payée à la caisse y figure une seule fois, comme facture. Les autres fichiers établis à partir des factures ne contiennent aucune vente à la caisse : avant que vous choisissiez un fichier, l’application dit combien il en manque et leur total. Une journée que vous n’avez pas clôturée n’est encore ni dans les livres ni dans la liste, et le dossier pour votre comptable le dit. Si vous ne vendez qu’à la caisse, vous obtenez aussi vos fichiers : ils portent sur l’année la plus récente avec une facture ou une vente à la caisse.

<p><img src="images/user-invoicing-accounting-export.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Registre des factures](app:/invoice-register) et touchez **Export comptable**.
2. Dans **Export comptable**, choisissez un format, comme **FEC (France, exigé en cas de contrôle)**, **SAF-T (XML, international)**, **CSV comptable**, **Piste d’audit** ou **Archive de l'exercice (zip)**. La liste dépend de votre pays ; quelques pays ajoutent le leur, comme **DATEV (Buchungsstapel)**.
3. Dans **Avant d’enregistrer**, lisez le contrôle, puis touchez **Enregistrer le fichier et le rapport**. Si vous tenez des livres dans DesKilo, le CSV comptable montre d'abord [si l'année est juste](help:user.money.accounting.period-check).

**Bon à savoir**

- Avec le CSV comptable, les écarts ne partent qu'après que vous avez coché que vous les avez vus. Si les livres ont changé depuis la vérification, relancez-la. Son résultat est dans le dossier sous le nom `period-check.json`.
- Chaque format dit ce qu'il prétend être. « Pour que votre comptable l’importe et le vérifie — ce n’est pas une déclaration » n'est pas une déclaration fiscale.
- DesKilo ne tient pas de grand livre en partie double : les fichiers sont reconstruits à partir des factures et des paiements, et votre comptable les complète.
- Un fichier est bloqué tant que les problèmes de la source ne sont pas corrigés. Le message nomme ce qui manque, et son bouton ouvre la page où vous le saisissez. Sans bouton, le message dit pourquoi, par exemple que la page vous est fermée.
- Certains formats précisent que DesKilo n'est pas un logiciel certifié dans votre pays.
- Les documents de l'archive de l'exercice sont imprimés avec votre propre modèle de facture. Si le modèle ne peut pas être lu, aucune archive n'est enregistrée, et **Réessayer** recommence.
- **E-reporting (ventes aux particuliers, international, encaissements)** se fait pour un mois. S'il y en a plusieurs, choisissez-le dans **Mois du rapport** : la liste montre les mois avec une vente ou un paiement à déclarer, et le dernier est déjà choisi. DesKilo écrit le fichier et n'envoie rien.
  - Les biens figurent au mois de leur livraison et les services au mois de leur facture, même quand une facture contient les deux. L'argent des services figure au mois où il est arrivé : un mois avec un seul paiement a donc aussi son rapport.
  - Si de l'argent est arrivé pour une facture avec des biens et des services, le mois de cet argent n'a pas encore de rapport : le message nomme la facture.
  - L'acompte d'un particulier figure parmi les paiements du mois où il est arrivé, et la vente qui suit n'indique que le reste. L'acompte d'une entreprise à l'étranger figure parmi les ventes, au jour de sa facture.
  - Si vous avez choisi **Sur les débits (à la facture)**, le rapport n'indique aucun argent pour les services, et un acompte compte au jour de sa facture.
  - Le rapport d'un mois passé, refait, montre maintenant aussi des services qui manquaient. Comparez-le avec le fichier que vous avez remis.

**Voir aussi:** [Compte de TVA](help:user.money.vat.account) · [Le registre des factures](help:user.invoicing.register)

<!-- anchor: user.money.accounting.period-check -->
### La période est-elle juste ?

**Public:** Propriétaire · Administrateur·rice facturation

Avant que les chiffres partent chez votre comptable, vous voyez si une période est juste : ce que les clients devaient au début, ce qui a changé et ce qu'ils doivent à la fin.

Ce que vous vendez à la caisse n’est pas encore vérifié ici. À côté du résultat, même quand tout concorde, vous lisez combien de ventes manquent et leur total ; le rapport de journée a les chiffres pour les comptes.

**Étapes**

1. Ouvrez [Comptabilité et TVA](app:/money/accounting) et allez à **La période est-elle juste ?**.
2. Touchez les dates pour choisir une autre période, puis touchez **Vérifier cette période**. Une grande entreprise attend quelques secondes.
3. Lisez la première ligne, puis le tableau de chaque devise, puis les écarts. Touchez une ligne pour ouvrir son document.

**Bon à savoir**

- Cinq parties sont vérifiées : **Soldes des clients**, **Écritures comptables**, **Paiements des prestataires**, **Contrôles permanents** et **Envoyé au comptable**. La période n'est juste que si les cinq le sont.
- **Non vérifié** veut dire qu'une partie n'a pas pu être lue. Cela ne veut jamais dire qu'elle est juste. Relancez la vérification ou choisissez une période plus courte.
- **Connu et correct** montre ce qui paraît inhabituel et qui est juste, comme une taxe qui appartient à un autre mois.
- **À clarifier** montre ce que quelqu'un doit choisir ou demander, comme un prestataire de paiement dont les frais n'ont pas encore de choix. Cela ne compte pas comme un écart.
- **Non enregistré** à côté de **Envoyé au comptable** veut dire que les périodes comptables et les systèmes comptables sont désactivés. C'est un réglage, pas une erreur.
- La vérification nomme aussi une facture quand une période clôturée contient un autre montant encaissé que les paiements de ces jours. C'est vous qui décidez : rouvrez la période avec un motif et exportez-la à nouveau, ou faites enregistrer l'écart par votre comptable dans une période ouverte. Trop dans la période clôturée : clients au débit, banque au crédit. Pas assez : l'inverse.
- Un paiement compte le jour où l'argent est arrivé, même si vous le saisissez ou l'approuvez plus tard, tant que ce mois est ouvert et que sa déclaration de TVA n'est pas déposée. Sinon il est enregistré le jour de la saisie ou de l'approbation, et son libellé dans les livres nomme le jour où l'argent est arrivé.
- Un propriétaire clôture une période sous **Périodes comptables** avec **Clôturer une période**, une fois son dernier jour passé dans votre entreprise : un mois se clôture dès le premier jour du suivant. Le premier jour s’ouvre après la dernière période clôturée, et hier est le dernier jour que vous pouvez choisir.
- La vérification montre seulement. Elle ne corrige rien et n'enregistre aucune écriture.
- Avec plusieurs sites, les écritures et les exports ne concernent que le site choisi. Les autres parties concernent toute l'entreprise.

**Voir aussi:** [Exports comptables](help:user.invoicing.accounting-export) · [Transferts](help:user.invoicing.transfers)

<!-- anchor: user.invoicing.transfers -->
### Transferts : le lien numérique vers votre système comptable

**Public:** Propriétaire · Administrateur·rice facturation

Vous tenez vos registres de TVA dans un autre système comptable, et vous devez montrer comment les chiffres y sont arrivés, par exemple pour le Making Tax Digital britannique.

**Étapes**

1. Ouvrez [Comptabilité et TVA](app:/money/accounting) et touchez **Systèmes comptables**.
2. Lisez **Transferts** : chaque fichier remis et chaque document livré à une connexion sur la période, chacun avec le SHA-256 de ce qui a été transmis.
3. Remettez le **CSV comptable** à votre comptable. Son `report.json` cite la liste des Transferts de l'année.

**Bon à savoir**

- Un lien numérique est un fichier ou une livraison par connexion enregistré dans **Transferts**. Recopier des chiffres à la main dans l'autre système n'est pas un lien numérique.
- Le SHA-256 prouve que le fichier reçu par l'autre système est celui que DesKilo a remis.
- Une liste vide indique « Rien n'a été remis ni envoyé dans cette période. »

**Voir aussi:** [Exports comptables](help:user.invoicing.accounting-export) · [Où les registres sont conservés](help:user.invoicing.records-location)

<!-- anchor: user.invoicing.accounting-maps -->
### Relier vos éléments au système comptable

**Public:** Propriétaire · Administrateur·rice facturation

Vous remettez des documents à Pennylane ou à Business Central, et l'autre système doit savoir quel compte, quel code de taxe et quel client représente chacun de vos éléments.

**Étapes**

1. Ouvrez [Comptabilité et TVA](app:/money/accounting), touchez **Systèmes comptables**, puis les correspondances de la connexion.
2. Touchez **Ajouter une correspondance** et choisissez **Ce qui est mis en correspondance** : un compte, un code de TVA, un client ou un article.
3. Choisissez l'élément dans votre propre comptabilité : le **Rôle dans la comptabilité** de votre plan comptable, le **Taux de TVA**, ou le **Membre, site ou fournisseur**.
4. Indiquez le **Code dans le système** (ou son identifiant) que l'autre système utilise, puis enregistrez.

**Bon à savoir**

- Vous ne saisissez jamais de clé. L'application la déduit de l'élément choisi : un élément renommé garde sa correspondance.
- Un taux de TVA garde sa correspondance quand son pourcentage change ; un document est remis avec le code du taux en vigueur à sa date.
- Un rôle n'est proposé que si votre plan comptable a un compte derrière lui.
- Une correspondance dont l'élément a été désactivé, supprimé ou jamais retrouvé est listée avec **Retiré — à relier de nouveau**, **Disparu — à relier de nouveau** ou **Non relié à un élément — choisissez-en un**. Elle reste lue lors des remises ; ouvrez-la et choisissez un élément pour la relier de nouveau.

**Voir aussi:** [Transferts : le lien numérique vers votre système comptable](help:user.invoicing.transfers)

<!-- anchor: user.invoicing.chart-of-accounts -->
### La comptabilité

**Public:** Propriétaire · Administrateur·rice facturation

Vous tenez les comptes dans DesKilo, ou votre comptable les tient, et vous voulez les fichiers de l’année avec chaque document.

**Étapes**

1. Ouvrez [Comptabilité](app:/money/accounting/chart) sous **Caisse et comptabilité**, ou par sa carte de la page **Données de base**. La page montre quatre étapes avec leur état et s’ouvre à la première à faire. Avec plusieurs sites, choisissez le site dans la barre.
2. Répondez à **Qui tient votre comptabilité ?** : **Moi, ici** ou **Mon comptable**. L’émetteur, la devise et le début de l’année sont remplis ; **Modifier** les montre. **Moi, ici** ajoute aussi les comptes proposés.
3. Sous **Comptes**, ajoutez un compte ou touchez-en un pour le modifier. Sous **Types d’écriture**, touchez **Modifier** à côté d’un type, choisissez le compte et le jour où il commence, puis enregistrez.
4. Sous **Journaux et export**, touchez un fichier. Un fichier impossible à créer dit pourquoi, avec un bouton vers l’étape qui règle le problème.

**Bon à savoir**

- Les comptes s’appliquent dès le début de l’année de votre premier document. S’ils commencent plus tard, la page compte les documents oubliés et propose de les appliquer dès ce jour. Une période clôturée n’est jamais modifiée.
- Les marchandises et les services peuvent avoir leurs propres comptes. Dès que **Ventes de marchandises** et **Achats de marchandises à revendre** ont un compte, les lignes de facture qui vendent des marchandises et les achats marqués **Marchandises à revendre** y vont ; sans compte, ils restent dans les produits et les stocks.
- Aucun journal n’est écrit tant que les comptes ne contiennent aucun document de l’année : la page dit combien manquent.
- Dès qu’un type d’écriture utilise un compte, son numéro, son type et ses écritures ne changent plus. Un compte sans type d’écriture peut être supprimé.
- Un changement vaut à partir de son jour et ne réécrit rien d’antérieur.

<!-- anchor: user.money.accounting.provider-fees -->
### Frais des prestataires de paiement

**Public:** Propriétaire · Administrateur·rice facturation

Un prestataire de paiement retient des frais sur chaque paiement. Vous indiquez une fois par prestataire comment ces frais sont taxés, et les livres suivent.

**Étapes**

1. Ouvrez [Comptabilité](app:/money/accounting/chart) et choisissez **Frais des prestataires de paiement**. Un prestataire sans choix affiche **À faire**.
2. Touchez le prestataire et choisissez l'un des trois types. Le contrat ou la facture du prestataire dit lequel.
3. Vérifiez le jour sous **Valable à partir du** et enregistrez. L'app propose le premier jour dont les livres sont ouverts.

**Bon à savoir**

- **Service de l'étranger, TVA due par nous** : la TVA s'ajoute aux frais ; elle est due et déduite.
- **Avec TVA sur la facture du prestataire** : la TVA est comprise dans les frais. La charge est le montant des frais sans la TVA.
- **Sans TVA** : la totalité des frais est une charge.
- Une entreprise qui ne facture pas de TVA comptabilise chaque frais en charge sans TVA, quel que soit le choix. Quand l'entreprise commence ou cesse de facturer la TVA, chaque frais suit la situation de son propre jour.
- Tant que vous n'avez pas choisi, les frais comptent comme un service de l'étranger, et la vérification d'une période nomme le prestataire.
- Un choix ultérieur laisse les jours précédents tels quels. Un jour dans ou avant une période clôturée est refusé. Les mois clôturés ou exportés avant l'existence de ce choix gardent leurs chiffres.
- Les frais dans une autre monnaie que celle de vos livres ne sont pas comptabilisés. La vérification d'une période nomme le prestataire et le montant.

**Voir aussi:** [La période est-elle juste ?](help:user.money.accounting.period-check) · [La comptabilité](help:user.invoicing.chart-of-accounts)

<!-- anchor: user.invoicing.records-location -->
### Où les registres sont conservés

**Public:** Propriétaire · Administrateur·rice facturation · Opérateur·rice

Certains pays disent où une entreprise conserve ses livres, et vous voulez savoir ce que l'application indique pour la vôtre.

**Étapes**

1. Ouvrez [Comptabilité](app:/money/accounting/chart) et choisissez **Qui tient les comptes**.
2. Lisez **Où les registres sont conservés**, à côté des durées de conservation.
3. Pour une entreprise canadienne dont les registres sont conservés hors du Canada, saisissez **Autorisation de l'ARC de conserver les registres hors du Canada** dans les paramètres de l'espace, sous **Lieu de conservation des registres**.

**Bon à savoir**

- L'opérateur·rice de l'installation déclare **Pays où cette installation conserve ses données**, comme le contrat d'hébergement l'indique. L'application ne le devine jamais. Non déclaré, la tuile le dit et n'indique aucun lieu.
- Le Canada fait conserver les livres au Canada sauf autorisation de l'ARC ; l'Allemagne fait conserver les livres électroniques dans l'UE. La tuile avertit quand le pays déclaré ne convient pas.
- Une archive britannique, irlandaise, canadienne ou américaine contient ses tables avec un `tables/README.txt` qui décrit en anglais chaque table et chaque colonne, et dit où les registres sont conservés.

**La caisse dans la comptabilité**

- Une journée de caisse figure dans la comptabilité dès que son rapport de journée existe : une écriture avec les espèces, les encaissements par carte, les ventes, leur taxe et un écart de comptage. Une caisse sans sessions n’a pas de rapport de journée : ses ventes sont comptabilisées quand la journée est terminée. **Une journée non clôturée ne figure pas dans la comptabilité** ; **La période est-elle juste ?** la nomme avec sa caisse.
- Une vente est comptabilisée à son propre jour, même si la session est fermée après minuit. Une correction, et l’argent rendu autrement qu’en espèces depuis la caisse, sont des écritures à part, au jour où elles ont été faites.
- **Les comptes.** La caisse en demande jusqu’à trois, et seulement quand une écriture s’en sert : **Caisse**, **Encaissements par carte en attente** et **Écarts de caisse**. Le plan comptable proposé indique les numéros sur lesquels les sources de votre pays s’accordent. Vous choisissez vous-même le compte en Italie et au Canada pour les trois, en Espagne et aux Pays-Bas pour les cartes, en Belgique pour les écarts, au Luxembourg et au Portugal pour les cartes et les écarts. Un export qui a besoin d’un compte non choisi le nomme.
- **Les encaissements par carte** restent sur leur compte jusqu’à la comptabilisation du versement du prestataire.
- **Une facture payée à la caisse** est comptabilisée en caisse ou en encaissements par carte, pas en banque. DATEV sans livre dans l’application fait exception : une telle facture y est comptabilisée en banque.
- **L’argent mis dans la caisse ou retiré** va sur le compte de son motif d’espèces. Fixez-le sous **Données de base** › **Motifs d’espèces**, dans le champ **Compte dans la comptabilité**, avec le jour à partir duquel il vaut. Tout compte convient sauf un compte de produits : un retrait de l’exploitant peut donc aller en capitaux propres. Sans compte, l’argent attend sur le compte de l’argent en transit ; une dépense sans compte est comptabilisée en charges.
- **L’argent en transit** contient aussi l’argent déposé à la banque, un achat payé depuis la caisse avec son document et les espèces d’une vente refusée. Chacun le quitte dès qu’il est rapproché : l’argent déposé à la banque avec son mouvement sous **Banque**, la facture avec son paiement sous **Factures payées depuis la caisse**. La caisse d’un site qui émet ses propres factures enregistre ses dépôts et son tiroir dans les livres de ce site, tandis que les factures des fournisseurs figurent dans les livres principaux : les deux montants restent alors en argent en transit, un dans chaque livre. **La période est-elle juste ?** nomme ce qui y reste, avec son motif et son montant.
- **Dans les fichiers.** Sage 50 reçoit la journée en lignes de journal sans code de taxe : la déclaration de TVA de Sage ne contient donc pas la taxe de la caisse. Le SAF-T du Luxembourg refuse une période avec des encaissements par carte ou un écart de caisse, et dit quel compte n’a pas de place dans la liste officielle.
- **Par une connexion**, un paiement est envoyé en entier ou pas du tout. Une facture payée en partie en espèces et en partie par carte n’est pas envoyée : l’application vous dit de la saisir à la main. Tant que l’exploitant n’a pas mis à jour la partie serveur de la connexion, les écritures de la caisse et les paiements à la caisse ou par un prestataire de paiement attendent : **Transferts** le dit pour chacun, et vous envoyez ensuite de nouveau la période.
- **La déclaration de TVA et la déclaration française des ventes contiennent les ventes à la caisse**, y compris celles d’une journée que personne n’a clôturée. La déclaration française les donne par jour, par biens ou services et par taux, avec le nombre de tickets, et l’argent encaissé pour les services. Un ticket pour une entreprise arrête la déclaration et y est nommé : reprenez la vente à la caisse et faites une facture à la place. La déclaration de taxe de vente des États-Unis ne contient rien de la caisse, car un ticket n’indique pas à quel État ni à quelle administration fiscale revient sa taxe. Sa page et le fichier que vous enregistrez donnent le nombre et la somme des ventes et des corrections qui manquent, ou disent qu’elles n’ont pas pu être comptées. Une entreprise qui perçoit la taxe de vente et ne facture pas de TVA trouve la période et la feuille dans le menu, sous **Déclaration de TVA**.

**Voir aussi:** [Transferts : le lien numérique vers votre système comptable](help:user.invoicing.transfers)

<!-- anchor: user.invoicing.accounting-state -->
### Arrêter le nouveau travail comptable

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez que vos connecteurs comptables n'acceptent plus de nouveau travail, par exemple en changeant de comptable, sans perdre ce qui a déjà été envoyé.

**Étapes**

1. Ouvrez **Systèmes comptables** et lisez la carte **Nouveau travail comptable** : elle indique si les connecteurs sont **Actif**, **En maintenance** ou **Retiré**.
2. Pour mettre en pause, touchez **Arrêter le nouveau travail**. Pour admettre de nouveau du travail, touchez **Reprendre le nouveau travail**.
3. Le propriétaire peut toucher **Retirer les connecteurs** depuis la maintenance, et **Rouvrir en maintenance** depuis l'état retiré. Les deux demandent un **Motif**.

**Bon à savoir**

- Tant que rien de nouveau n'est admis, vous pouvez encore lire l'historique, révoquer une connexion et terminer les livraisons déjà commencées.
- Le retrait est refusé tant que des livraisons sont en cours ; terminez-les ou réglez-les d'abord.
- La carte n'est montrée qu'aux personnes qui gèrent les connecteurs ; seul le propriétaire voit les actions de retrait et de réouverture.
- Sans décision propre, la carte suit le réglage des connecteurs comptables.

**Voir aussi :** [Exports comptables](help:user.invoicing.accounting-export)

<!-- anchor: user.invoicing.bi -->
### Analyse d'activité

**Public:** Propriétaire · Administrateur·rice facturation

Vous regardez comment l'espace se porte.

**Étapes**

1. Ouvrez [Analyse d’activité](app:/bi), ou **Reporting** dans le menu.
2. Choisissez la **Durée de la période** (**Semaine**, **Mois**, **Trimestre**, **Année**), une comparaison, et un regroupement là où il est proposé.
3. Lisez les analyses par domaine, comme **Finances** (**Facturé**, **Encaissé**) et **Espaces et capacité**.
4. Enregistrez une vue sous **Vues**, ou touchez **Exporter en PDF**.

<p><img src="images/user-invoicing-bi--week.fr.jpg" width="280"></p>

**Analyses affichées** choisit les analyses que la page montre et leur ordre : cochez celles que vous voulez et faites glisser la poignée d’une ligne pour la déplacer (les flèches à côté font de même au clavier). Votre choix est mémorisé pour vous dans cet espace, sur tout appareil, et s’ouvre de nouveau la fois suivante ; une adresse qui nomme des analyses, ou une vue que vous ouvrez, l’emporte pour cette visite. **Retour au standard** l’efface.

**Bon à savoir**

- Vous ne voyez que les analyses que vous avez le droit de lire.
- « Facturé » est tout ce que l’entreprise a facturé, le même montant sur chaque page. Une facture compte dans son mois de facturation ; une facture sans mois de facturation, comme une facture isolée ou celle d’une commande, dans le mois de son émission. Un avoir est déduit dans le mois de son émission, et la ligne sous le chiffre le nomme ; un mois où l’on a seulement émis des avoirs est en dessous de zéro. Une facture annulée et son avoir ne comptent pas.
- Les chiffres des mois passés peuvent changer avec cette règle : auparavant, certaines pages laissaient de côté une facture sans mois de facturation.
- « Encaissé » désigne les paiements rapprochés des factures. Ce n'est pas un bénéfice : aucun coût n'entre dans le chiffre.
- Ce que vous avez vendu à la caisse figure sur une ligne à part sous **Facturé**, corrections déduites, et ce que la caisse a encaissé sous **Encaissé**. Ni l’un ni l’autre n’est ajouté au chiffre. Une facture payée à la caisse est dans **Encaissé** et pas dans la ligne.
- La période en cours est partielle ; ses chiffres changent encore.
- Sous un chiffre se trouve au plus une ligne : celle qui en change le sens, par exemple que la période n'est pas terminée ou que quelque chose n'est pas compté.
- **Comment c'est compté**, à la fin de la page, ouvre tout le reste : d'abord, une seule fois, ce que les chiffres ont en commun, puis les remarques propres à chaque chiffre sous son nom. Le PDF imprime les remarques avec chaque chiffre.

**Voir aussi:** [L'écran Facturation](help:user.invoicing.hub)

<!-- anchor: user.invoicing.bi-classes -->
### Les cours dans l'analyse

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez savoir si vos cours étaient remplis, ce qu'ils ont rapporté et combien de temps chaque enseignant a donné cours.

**Étapes**

1. Ouvrez [Analyse d’activité](app:/bi) et choisissez la période. **Semaine** va du lundi au dimanche.
2. Dans le domaine de l'espace et de la capacité, lisez **Remplissage des cours**, **Présence**, **Absents**, **Annulations tardives** et **Encore en attente au début**.
3. Dans le domaine des finances, lisez **Facturé pour les cours**, **Encaissé pour les cours** et **Valeur des cours**.
4. Touchez un chiffre, ou **Afficher les lignes derrière**, pour voir les cours, documents, paiements ou places qui le composent. Une ligne avec une flèche ouvre son cours. Si vous avez convenu d'honoraires avec des enseignants indépendants, **Honoraires du cours** figure à côté de la valeur d'un cours ; ils n'en sont pas déduits.
5. Choisissez **Enseignant** sous **Regrouper par** pour comparer les enseignants.
6. Sous **Remplissage des cours**, touchez **Heures données par enseignant** pour les heures de chaque enseignant sur la période.

<p><img src="images/user-invoicing-bi-classes--rows.fr.jpg" width="280"></p>

**Bon à savoir**

- **Valeur des cours** est ce qu'avaient coûté les places utilisées. Ce n'est pas une seconde recette, et aucun coût n'en est retiré.
- Un enseignant payé au pourcentage voit ce que valait le cours.
- Les chiffres de quelques clients ne sont pas montrés un par un.
- Les heures vont du début à la fin de chaque cours donné. Un cours à deux enseignants compte en entier pour les deux ; les rendez-vous ne sont pas comptés. Les noms sont dans l'ordre alphabétique.
- Les montants demandent le droit de voir les finances ; les enseignants et leurs heures, celui de voir les données personnelles.
- Un fichier contient les chiffres de la période avec leurs notes : **Exporter en PDF** pour la page, et un rapport enregistré aussi en **CSV (données)** ou **Classeur (XLSX)**. Les lignes derrière un chiffre et les heures par enseignant se lisent sur la page et ne sont dans aucun fichier. Une semaine ne peut pas être exportée.

**Voir aussi:** [Analyse d'activité](help:user.invoicing.bi)

<!-- anchor: user.invoicing.bi-costs -->
### Charges, échéances et charges partagées dans l'analyse

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez le côté achats de l'analyse : ce que l'espace a dépensé, doit encore et s'attend encore à payer, et comment les charges partagées pèsent sur chaque ressource.

**Étapes**

1. Ouvrez [Analyse d’activité](app:/bi) et choisissez les mois.
2. Lisez **Charges d'exploitation (enregistrées)**, **Ventes moins charges d'exploitation enregistrées**, **Amortissements comptables (enregistrés)** et **Équipement acquis (immobilisé)**.
3. Lisez **Payé (enregistré)**, **Reste à facturer (contrats)** et **À payer attendu (dû + contrats)** pour la trésorerie.
4. Lisez **Charges partagées par ressource**, et touchez **Règles de répartition** pour dire comment une catégorie d'achat se répartit sur les étages et les bureaux.
5. Dans une règle, choisissez la **Catégorie d'achat** (ou **Une ligne d'achat**), les **Poids (nombres entiers ; vide ou 0 : aucune part)**, la **Base (pourquoi ces poids)** et **En vigueur à partir du**, puis enregistrez. **Arrêter la règle** y met fin à partir de ce mois.

**Bon à savoir**

- Une règle peut nommer un **site** entier, pas seulement un étage, une salle, une table ou une place. La part du site va à ses salles à parts égales, au centime près ; une salle qui a aussi son propre poids reçoit les deux. Un étage qui ne nomme aucun site compte pour le site par défaut. Pour partager autrement le loyer d'un bâtiment, par exemple selon la surface, retirez le site de la règle et donnez un poids à chaque salle.
- Un site sans aucune salle garde sa part. Dans les lignes derrière les montants, elle figure sous le site, avec la règle qui l'y a laissée. Les salles d'un site sont celles du plan d'aujourd'hui, aussi pour les mois passés.
- Les chiffres disent ce qu'ils comptent. **Ventes moins charges d'exploitation enregistrées** n'est pas un bénéfice : ni amortissements, ni salaires, et seulement les frais bancaires que vous avez enregistrés. **Payé (enregistré)** reprend les paiements enregistrés, pas un solde bancaire rapproché. En dessous, la carte dit combien en a confirmé la banque : la part de ces paiements que portent les lignes bancaires importées, comptée dans le mois où chaque paiement a été déclaré, même si la banque l'a comptabilisé plus tard. Un paiement revenu n'est pas confirmé.
- Comptent ici comme ventes vos factures et les ventes à votre caisse, moins les avoirs et les corrections, le tout hors taxe. Une vente à la caisse compte le jour de son ticket. Une facture payée à la caisse compte une seule fois, comme facture. Si un ticket est dans une autre devise, ou si ses lignes ne donnent pas son total, le chiffre reste vide et la carte dit pourquoi. Les marchandises que vous achetez sont des charges du mois de l'achat, pas du mois où vous les vendez.
- **Une estimation dit à partir de quoi elle est calculée.** Derrière le rythme du mois en cours et derrière la projection figure ce qu'elles comprennent : **Calculé à partir des factures seulement.** ou **Calculé à partir des factures et des ventes à la caisse.** Les tuiles de l'aperçu le disent entre parenthèses. **Facturé** ne comprend jamais ce que la caisse a vendu ; cela figure en dessous, sur une ligne à part.
- Les amortissements ne sont connus que si les valeurs comptables confirmées par votre expert-comptable couvrent exactement les mois choisis ; sinon ils sont inconnus, jamais 0.
- Une charge qu'aucune règle ne répartit reste non affectée, jamais partagée à parts égales. La répartition est une analyse : aucun membre n'est facturé et aucun document ne change.
- Chaque ligne de coût est répartie une seule fois : un trimestre est donc, au centime près, la somme de ses mois. Une ligne d'achat qui nomme son poste, son bureau ou son étage y est comptée avant toute règle de catégorie ; une ligne qui ne nomme que son site et qu'aucune règle ne répartit est comptée sur le site. **Lignes derrière les montants** ouvre, pour chaque ressource et chaque site, les lignes de coût qui font son montant, avec la règle et la révision qui ont réparti chacune.
- Les règles de répartition demandent **Gérer les tarifs et règles de facturation**.

**Voir aussi:** [Analyse d'activité](help:user.invoicing.bi) · [Le registre des équipements](help:user.money.purchases.equipment)
