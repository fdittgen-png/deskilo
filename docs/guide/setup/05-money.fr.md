<!-- anchor: setup.money.overview -->
## Argent et fiscalité

Ce chapitre s'adresse à vous qui allez décider comment un espace se finance. Il parle des décisions et de leur ordre ; les clics sont dans le guide d'utilisation, et chaque section y renvoie.

> **Attention** DesKilo enregistre, calcule et imprime ce que vous déclarez, et vérifie que les informations obligatoires sont présentes. Il ne certifie ni vos factures, ni votre traitement de la TVA, ni votre comptabilité. Chaque fois que ce chapitre dit « demandez à votre expert-comptable », faites-le.

Dans ce chapitre :
- Les membres paient-ils, et qui émet les factures
- Comment se construit un tarif, avec les chiffres de l'espace de démonstration *Atelier du Marché*
- Comment les membres vous paient
- Votre identité légale, et les questions à poser à votre expert-comptable
- Facturation manuelle ou automatique, relances, et la TVA en résumé
- Les décisions financières irréversibles, et comment répéter sans risque
- Un vrai mois du premier au dernier jour, et comment revenir à votre ancien système

<!-- anchor: setup.money.decide -->
### D'abord décider : les membres paient-ils, et qui émet les factures

**Public:** Propriétaire

Vous choisissez jusqu'où DesKilo va dans votre gestion financière. Tout le reste de ce chapitre découle de ce choix. Il est facile d'aller plus loin plus tard, mais difficile de revenir en arrière une fois que des factures existent.

<p><img src="images/setup-money-paths.fr.jpg" width="280"></p>

**Avant de commencer**

Répondez à deux questions : les membres vous paient-ils pour l'espace, et voulez-vous que les factures légales sortent de DesKilo ?

| Voie | À choisir quand | Ce qui se passe |
|---|---|---|
| 1. Pas d'argent | L'espace est gratuit, ou les membres sont des amis qui se partagent le loyer en dehors de l'app | Vous laissez désactivées les fonctions financières. Les membres réservent ; personne n'est facturé. |
| 2. Relevés et paiements, factures à l'extérieur | Vous avez déjà un expert-comptable ou un outil de facturation, ou vous travaillez dans un pays pour lequel DesKilo ne peut pas émettre de factures | Les membres ont un relevé mensuel, vous enregistrez les paiements reçus, et vous exportez les chiffres pour votre expert-comptable. Les factures légales sont produites ailleurs. |
| 3. Factures émises par DesKilo | Vous êtes dans l'Union européenne, au Royaume-Uni, en Suisse ou au Canada, et vous savez si vous facturez la TVA | DesKilo produit des factures signées et numérotées à partir de ce qui a été réservé, avec votre identité légale imprimée dessus. |

**Étapes**

1. Choisissez votre voie dans le tableau.
2. Pour la voie 2 ou 3, activez les fonctions financières dont vous avez besoin dans [Fonctionnalités](help:user.features.switch) : **Factures** est la base de tout ce qui est émis, et les fonctions placées en dessous (**Factures d'abonnement**, **Factures de fin de mois**, **Relances de paiement**, **Gestion de la TVA**) s'activent une à une.
3. Pour la voie 3, passez à [votre identité légale](help:setup.money.identity) avant la première réservation, pas après.

**Bon à savoir**

- L'app émet des factures pour un espace situé dans un État membre de l'**Union européenne**, au **Royaume-Uni**, en **Suisse** ou au **Canada**. En Espagne, en Italie, en Pologne et en Roumanie, la plateforme nationale de facturation doit d'abord être ouverte pour votre entreprise. Dans tout autre pays, prenez la voie 2 : les relevés restent disponibles, et vous émettez les factures en dehors de l'app.
- Le serveur refuse d'émettre, et la liste **Complétez ces informations avant d'émettre** vous dit pourquoi, quand une information manque ou quand DesKilo ne gère pas le cas de TVA.
- **Clients d'un autre pays.** Un poste, un bureau ou une salle porte votre TVA où que vive le client, et l'app émet la facture. Si votre entreprise est dans l'UE et facture la TVA, une prestation générale à une entreprise d'un autre pays de l'UE est facturée sans TVA : le client la doit (autoliquidation). Pour cela, activez les fonctionnalités **Lieu de prestation par service** et **Vérification du numéro de TVA (VIES)**, laissez **Autoliquidation pour les entreprises de l'UE** activée, indiquez le client comme **Professionnel** et faites vérifier que son numéro de TVA est valide dans VIES.
- À émettre hors de l'app, avec votre expert-comptable : une prestation générale à une entreprise hors de l'UE, et toute facture à un client dont vous avez vous-même réglé le traitement de la TVA sur **Autoliquidation**, **Hors UE** ou **Acheteur exonéré**.
- Une petite entreprise qui ne facture pas la TVA (franchise en base ; Kleinunternehmer en Allemagne) émet aussi ses factures ici : elles portent la mention prévue par la loi à la place de la TVA.
- Désactiver une fonction arrête les nouvelles opérations de ce type ; rien n'est supprimé.
- Vous pouvez rester sur la voie 2 pour toujours. Beaucoup d'associations le font.

**Résultat**

Vous savez laquelle des trois voies est la vôtre, et de quelles fonctions elle a besoin.

**Voir aussi:** [La facturation en un coup d'œil](help:user.money.invoicing) · [Activer ou désactiver des processus entiers](help:user.features.processes)

<!-- anchor: setup.money.tariff -->
### Concevoir un tarif

**Public:** Propriétaire · Administrateur·rice facturation

Vous transformez « combien vaut une place ? » en chiffres que DesKilo applique chaque mois sans vous.

<p><img src="images/setup-money-bands--bands.fr.jpg" width="280"></p>

**Avant de commencer**

Gardez le modèle en tête. Il se lit de gauche à droite, et chaque étape alimente la suivante :

1. Pourcentage d'abonnement : un membre détient un pourcentage du mois : 25, 50, 75 ou 100 %, ou une valeur que vous autorisez.
2. Quota de demi-journées : le pourcentage devient un nombre de demi-journées pour le mois : le nombre de jours ouverts, multiplié par deux, multiplié par le pourcentage, arrondi au supérieur.
3. Palier tarifaire : le pourcentage tombe dans un palier, qui donne le tarif mensuel et le prix d'une demi-journée supplémentaire. Un palier couvre « au-dessus de son début, jusqu'à sa fin incluse », et les paliers réunis doivent couvrir de 0 à 100 % sans trou.
4. Règle de dépassement : quand le quota est épuisé, chaque membre est soit bloqué, soit facturé au prix du dépassement, soit invité à acheter un forfait.
5. Forfaits et services : un forfait de jours vend à l'avance des demi-journées supplémentaires au prix que vous fixez ; les services (un café, un casier, l'impression) se vendent en plus.

**Étapes**

1. Décidez des pourcentages que vous proposez sous **Niveaux d'abonnement**, et si un propriétaire peut saisir une valeur négociée (voir [Niveaux d'abonnement](help:user.money.billing.levels)).
2. Définissez une ligne par tranche dans **Paliers tarifaires** : sa limite haute, le tarif mensuel et le prix du dépassement (voir [Paliers tarifaires](help:user.money.billing.fee-bands)).
3. Choisissez la règle par défaut pour les membres qui n'ont plus de jours : [Quand les jours sont épuisés](help:user.members.overage-policy).
4. Ajoutez les [forfaits de jours](help:user.money.billing.packages) et les [services](help:user.money.services.overview) que vous vendez.

**Bon à savoir**

- Si l'on ne réserve pas de places chez vous, il n'y a rien à concevoir : fixez un seul [Tarif mensuel](help:user.money.billing.fee-bands), ce qu'un membre paie chaque mois.
- Le calcul est figé sur chaque document émis. Modifier un prix change le mois suivant, jamais un mois déjà facturé.
- Les horaires d'ouverture et les jours de fermeture décident du nombre de jours ouverts dans un mois, donc de la taille du quota. Réglez-les d'abord.
- Un membre sans abonnement est prévu pour les visiteurs qui achètent des carnets ; il ne peut pas être au paiement à l'usage.

**Voir aussi:** [Facturation](help:user.money.billing.fee-bands) · [L'abonnement d'un membre](help:user.members.subscription)

<!-- anchor: setup.money.example -->
### Un exemple pas à pas

**Public:** Propriétaire · Administrateur·rice facturation

Vous suivez un membre pendant un mois avec les chiffres de l'*Atelier du Marché*, pour pouvoir vérifier les vôtres de la même façon.

<p><img src="images/setup-money-packages--packages.fr.jpg" width="280"></p>

**Avant de commencer**

L'espace de démonstration a trois paliers tarifaires, en euros et TVA comprise. Les chiffres sont ceux de la démo, pas une recommandation.

| Palier | Tarif mensuel | Demi-journée en plus | Demi-journées dans un mois de 22 jours ouverts |
|---|---|---|---|
| jusqu'à 25 % | 0,00 | 15,00 | 11 |
| au-dessus de 25 %, jusqu'à 50 % | 150,00 | 8,00 | 22 |
| au-dessus de 50 %, jusqu'à 100 % | 250,00 | 0,00 | 44 (à 100 %) |

**Étapes**

1. Un membre détient 50 %. Dans un mois de 22 jours ouverts, le quota est de 22 × 2 × 50 / 100 = 22 demi-journées.
2. 50 % tombe dans le deuxième palier (au-dessus de 25, jusqu'à 50) : le tarif est de 150,00, quoi que le membre consomme.
3. Le membre réserve 24 demi-journées. Deux dépassent le quota, à 8,00 chacune : 16,00.
4. Le mois coûte 150,00 + 16,00 = 166,00, avant tout service. Dans la démo, les prix sont TTC : la TVA de 20 % est comprise dedans, et l'écran l'indique sous chaque prix.
5. Comparez avec un forfait : le forfait de 5 jours de la démo coûte 40,00 et ajoute 10 demi-journées (5 jours, deux demi-journées chacun), soit 4,00 la demi-journée. Face à 8,00 de dépassement, il devient rentable dès la sixième demi-journée supplémentaire d'un mois.

**Bon à savoir**

- Un prix de dépassement de 0,00 signifie que les demi-journées supplémentaires ne coûtent rien au paiement à l'usage.
- Une journée est comptée selon le temps qui y est réservé. Elle utilise deux demi-journées quand des réservations commencent le matin et l'après-midi, ou quand le temps réservé passe d'une moitié à l'autre et dépasse la plus longue moitié de la journée de travail ; sinon une seule. Avec les horaires habituels, 08:30 à 17:30 utilise deux demi-journées et 11:30 à 12:30 une seule.
- Un espace déjà en activité quand son serveur a reçu cette règle compte ainsi à partir du premier jour du mois suivant. Les mois précédents gardent leur relevé et leur facture. Une réservation déjà faite pour un mois ultérieur reste, même si le mois ne tient plus dans le plan : elle peut être raccourcie, déplacée ou annulée à tout moment.
- Le relevé que voit un membre montre les mêmes lignes : tarif, inclus, utilisé, en plus, dépassement.
- Les prix s'affichent TTC quand la TVA est activée ; la taxe en est extraite.
- Si vous convenez avec un membre de conditions différentes, voir [la négociation des prix](help:setup.money.negotiation).

**Résultat**

Vous pouvez prévoir la facture d'un membre à partir de trois nombres : son pourcentage, les jours ouverts, les réservations.

**Voir aussi:** [Lire votre relevé](help:user.money.statement) · [Ce qu'a coûté chaque réservation](help:user.money.usage)

<!-- anchor: setup.money.negotiation -->
### Négociation des prix

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez qu'un membre paie des conditions différentes de celles du tarif, en laissant une trace.

**Étapes**

1. Activez la fonction de négociation des prix dans [Fonctionnalités](help:user.features.switch).
2. Proposez des conditions sur la fiche du membre : un tarif mensuel différent, un taux de dépassement, une remise sur les suppléments, des prix unitaires ou un pourcentage d'occupation (voir [Négociation des prix](help:user.members.negotiation)).
3. Laissez la règle de validation des négociations de prix décider qui la confirme.

**Bon à savoir**

- Le tarif reste la référence ; un prix négocié appartient à un seul membre.
- Il est visible du membre, des propriétaires et des personnes autorisées à consulter les accords commerciaux, et chaque lecture est journalisée.
- Fixez votre politique avant de commencer : une exception accordée discrètement devient vite le prix que tout le monde réclame.

**Voir aussi:** [Vos prix négociés](help:user.money.negotiation)

<!-- anchor: setup.money.pay -->
### Comment les membres vous paient

**Public:** Propriétaire · Administrateur·rice facturation

Vous choisissez où va l'argent d'un membre, et quelle part du travail DesKilo fait pour vous.

<p><img src="images/setup-money-payment-instructions.fr.jpg" width="280"></p>

**Étapes**

1. Commencez par la voie gratuite : renseignez les [instructions de paiement](help:user.money.payments.methods) : votre IBAN et vos coordonnées bancaires, ainsi que PayPal.me, Wero, Lydia ou Wise si vous les acceptez, plus une indication de référence. Un IBAN, un BIC, un QR-IBAN ou un code bancaire mal saisi est refusé sous son champ, avec ce qui ne va pas, avant tout enregistrement.
2. Les membres voient ces informations sur un relevé impayé. Quand un paiement arrive sur votre compte, vous ou un·e administrateur·rice facturation [l'enregistrez](help:user.money.payments.record).
3. Seulement si vous voulez que les membres paient dans l'app, connectez un prestataire dans [Paiements en ligne](help:user.money.payments.provider) : PayPal, Stripe ou Mollie. Cela demande la fonction **Paiements en ligne** et votre propre compte chez le prestataire.

**Bon à savoir**

- DesKilo enregistre les paiements ; avec la voie manuelle, il ne déplace jamais d'argent.
- Un prestataire prélève ses propres frais et reçoit les clés de votre compte (la fiche des identifiants explique comment elles se saisissent).
- Quand **Paiements en ligne** est désactivé, un nouveau paiement en ligne est refusé ; un paiement déjà ouvert peut encore se régler.
- Un espace créé à partir d'un modèle ne reprend pas les coordonnées de paiement : saisissez-les dans chaque espace. Un export de configuration, lui, les reprend.

**Voir aussi:** [Régler ce que vous devez](help:user.money.payments) · [Identifiants du prestataire](help:user.money.payments.credentials)

<!-- anchor: setup.money.identity -->
### Votre identité légale, et ce qu'il faut demander à votre expert-comptable

**Public:** Propriétaire

Vous dites à DesKilo qui vend, pour que chaque facture vous désigne correctement. C'est la partie à régler avec un professionnel.

<p><img src="images/setup-money-legal--top.fr.jpg" width="280"></p>

**Avant de commencer**

L'écran est [Identité légale et facturation électronique](app:/legal-identity). Préparez :

- votre type d'organisation : une entreprise, ou une association à but non lucratif ;
- votre réponse à **Facturez-vous la TVA ?** : **Notre activité est hors du champ de la TVA (association, organisme public)**, **Nous sommes sous le seuil des petites entreprises (franchise en base)** ou **Nous facturons la TVA**. DesKilo émet des factures dans les trois cas ;
- votre numéro d'immatriculation (SIREN ou SIRET en France), et votre numéro de TVA si vous en avez un ;
- votre adresse postale, telle qu'elle figure sur votre immatriculation ;
- la raison pour laquelle aucune TVA n'est facturée, si vous n'en facturez pas : l'application propose la phrase, et vous pouvez en donner une autre.

> **Attention** Choisir le régime est une décision fiscale, pas un réglage logiciel. Une association sans activité commerciale est normalement hors champ de la TVA, et l'écran vous avertit si vous choisissez « exonéré » pour elle. Confirmez ce choix avant d'émettre la première facture.

**Étapes**

1. Ouvrez [Identité légale et facturation électronique](app:/legal-identity) et avancez depuis le haut : d'abord la réponse à **Facturez-vous la TVA ?**, puis les identifiants, l'adresse et les **Mentions de facturation**.
2. Renseignez les conditions de paiement, les mentions de retard de paiement et les autres mentions que votre pays exige (voir [Votre identité légale](help:user.money.legal.identity)).
3. Touchez **Enregistrer**, puis relisez une fois le modèle de facture avec votre expert-comptable (voir [Le modèle PDF de facture](help:user.money.reports.invoice-template)).

> **Astuce** Les questions à poser à votre expert-comptable :
>
> 1. Dans quel type d'organisation et quel régime de TVA suis-je ?
> 2. Quels sont mon numéro d'immatriculation et mon numéro de TVA, et comment les écrire ?
> 3. Si je ne facture pas de TVA, quelle mention légale le justifie ?
> 4. Quelles mentions doivent figurer sur mes factures (délai de paiement, pénalité de retard, indemnité forfaitaire de recouvrement, escompte pour paiement anticipé, assurance) ?
> 5. Comment numéroter les factures, et la numérotation repart-elle chaque année ou chaque mois ?
> 6. Quand la TVA sur mes prestations devient-elle exigible selon la règle de mon pays (encaissement, mois de la prestation, facture), et dois-je opter pour une autre base, comme les débits ?
> 7. Dois-je envoyer des factures électroniques à une plateforme publique, et laquelle ?
> 8. Ai-je besoin de déclarations de TVA périodiques, et à quel rythme ?

**Bon à savoir**

- Les factures déjà émises gardent l'identité avec laquelle elles ont été signées ; une modification s'applique aux suivantes.
- Seul un propriétaire ou un copropriétaire actif peut ouvrir cet écran, et la fonction **Factures** doit être activée.
- Un espace créé à partir d'un modèle ne reprend pas votre identité : saisissez-la de nouveau. Un déploiement entre les deux côtés d'une paire, lui, la reprend.
- Vous pouvez changer de réponse plus tard : votre numéro de TVA et votre numéro d'immatriculation sont tous deux conservés.
- Si l'entreprise n'a encore aucun taux de TVA, enregistrer la réponse ajoute les taux habituels de votre pays, même si vous ne facturez pas la TVA : vous achetez quand même avec TVA.
- La première facture attend que la question ait sa réponse. Quand il manque une de vos informations à une facture, à un mois ou à un devis, **Le saisir maintenant** ouvre **Ce que vos factures doivent indiquer**. Seul ce qui manque est demandé : l'adresse, la réponse sur la TVA ou un numéro. Touchez **Enregistrer** et vous revenez à votre document.
- La personne qui ne peut pas modifier les réglages de l'entreprise lit ce qui manque et qui peut le saisir.

**Voir aussi:** [Régime de TVA](help:user.money.vat.regime) · [La plateforme de facturation électronique](help:user.money.einvoice.overview) · [Type d'organisation](help:user.money.legal.seller-kind)

<!-- anchor: setup.money.einvoice-receive -->
### Recevoir les factures électroniques de vos fournisseurs (France)

**Public:** Propriétaire

Depuis septembre 2026, une entreprise en France doit pouvoir recevoir des factures électroniques. Vous choisissez une plateforme une seule fois, et les factures arrivent d'elles-mêmes dans DesKilo.

<p><img src="images/setup-money-einvoice-receive--f.fr.jpg" width="280"></p>

**Avant de commencer**

Préparez :

- un compte de votre propre entreprise auprès d'une plateforme française, avec son **Identifiant client** et son **Secret client** ;
- votre **Numéro d'immatriculation** dans votre [identité légale](app:/legal-identity) : c'est lui qui dit si une facture vous est adressée.

**Étapes**

1. Activez **Remise des factures au client** dans [Fonctionnalités](app:/features).
2. Ouvrez [Plateforme de facturation électronique](app:/einvoice-config), connectez votre plateforme et touchez **Vérifier la connexion** (voir [Recevoir les factures électroniques de vos fournisseurs](help:user.money.einvoice.receive)).
3. Vérifiez que **Recevoir les factures des fournisseurs** est activé. Une heure plus tard, la ligne en dessous dit quand la plateforme a été interrogée pour la dernière fois.
4. Décidez qui regarde les factures qui arrivent : cette personne a besoin des autorisations **Approuver les dépenses** et **Consulter les finances de l'espace**.

**Bon à savoir**

- Recevoir ne dépend pas d'envoyer : vous pouvez recevoir des factures électroniques avant d'envoyer la première.
- Un compte de test sert à essayer : aucune vraie facture n'arrive par lui.
- La réception fonctionne dès que le serveur de votre entreprise dispose de cette fonction.

**Voir aussi:** [Factures électroniques reçues](help:user.money.einvoice.received) · [Recevoir les factures électroniques de vos fournisseurs](help:user.money.einvoice.receive)

<!-- anchor: setup.money.invoicing -->
### Facturer à la main ou automatiquement

**Public:** Propriétaire · Administrateur·rice facturation

Vous décidez si une personne appuie sur les boutons chaque mois ou si DesKilo s'en charge.


**Étapes**

1. Pour un premier mois, travaillez à la main : ouvrez [Facturation](app:/invoices), lisez **À émettre**, et émettez la facture d'un membre (voir [Émettre une facture](help:user.invoicing.new-invoice)).
2. Pour une routine, utilisez l'[assistant de clôture du mois](help:user.invoicing.wizard) : il passe par **Revue**, **Émettre**, **Envoyer**, **Relancer**, **Paiements**, **Rapprocher**, **Clôturer** et **Récapitulatif**.
3. Pour automatiser, activez **Factures d'abonnement** et **Factures de fin de mois** dans [Fonctionnalités](help:user.features.switch), puis réglez les jours dans [Calendrier de facturation](help:user.money.billing.schedule).

**Bon à savoir**

- Deux documents existent par mois : le tarif d'abonnement, émis avant le mois, et ce que le mois a réellement coûté, émis après. Une facture peut être datée de quelques jours à l'avance (trois par défaut, réglables dans le calendrier de facturation) ; une facture datée du 29 août peut donc désigner septembre.
- Côté serveur, une exécution quotidienne émet les deux quand la base de données de l'installation a son planificateur activé ; en cas de doute, demandez à l'opérateur.
- Chaque type de facture (abonnement, fin de mois) ne peut être émis qu'une fois par membre et par mois. Une facture ne se modifie ni ne se supprime ; une facture erronée est marquée comme telle et remplacée.
- Par défaut, le propriétaire et les copropriétaires émettent les factures. **Les admins émettent des factures** étend ce droit aux administrateurs.

**Voir aussi:** [L'écran Facturation](help:user.invoicing.hub) · [Suivre une facture](help:user.invoicing.open)

<!-- anchor: setup.money.reminders -->
### Relances de paiement

**Public:** Propriétaire · Administrateur·rice facturation

Vous décidez à partir de quand un paiement est en retard, et qui relance.

<p><img src="images/setup-money-reminders.fr.jpg" width="280"></p>

**Étapes**

1. Activez **Relances de paiement** dans [Fonctionnalités](help:user.features.switch). Elle se trouve sous **Factures**.
2. Réglez le nombre de niveaux et les délais dans [Règles de relance](help:user.money.reminders.rules) : jours pour payer avant la première relance, jours entre deux relances.
3. Décidez si les relances partent toutes seules : activez **Relances automatiques** dans la même fenêtre (voir [Relances automatiques](help:user.money.reminders.automatic)) ; la fonction **Relances de paiement automatiques** doit aussi être activée.

**Bon à savoir**

- Le délai avant la première relance est aussi lu comme votre délai de paiement. Réglez-le avec les [Conditions de paiement](help:user.money.legal.payment-terms).
- Les relances automatiques s'exécutent une fois par jour sur le serveur quand la base de données a son planificateur activé. Elles s'exécutent aussi quand une personne autorisée à émettre des factures (un propriétaire, un copropriétaire, ou un administrateur si **Les admins émettent des factures** est activé) ouvre les Finances : un espace sans planificateur les reçoit donc, les jours où quelqu'un regarde. L'interrupteur et la description de la fonctionnalité le disent aussi ; l'opérateur de votre serveur sait ce qui s'applique.
- La fonction **Relances de paiement** ne fait que rendre les règles disponibles. Une relance ne part toute seule que si **Relances automatiques** est activé dans les règles de relance, ce qui n'est pas le cas tant que vous ne l'avez pas choisi.
- Elles ignorent une facture dont un paiement est en attente ou suspendu, et une facture sans délai de paiement enregistré.
- Le membre reçoit une alerte dans son fil et, si les notifications push sont configurées, une notification générique ; voir [Informer les gens](help:setup.notify.overview).

**Voir aussi:** [Conditions de paiement](help:user.money.legal.payment-terms)

<!-- anchor: setup.money.vat -->
### La TVA en résumé

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez savoir ce que la TVA va vous demander avant de l'activer.

<p><img src="images/setup-money-vat--rates.fr.jpg" width="280"></p>

**Étapes**

1. Seulement si vous êtes assujetti à la TVA, activez **Gestion de la TVA** dans [Fonctionnalités](help:user.features.switch).
2. Réglez les taux dans [TVA](app:/vat) : **Utiliser les taux usuels** de votre pays, puis marquez-en un seul comme taux par défaut (voir [Régler les taux](help:user.money.vat.rates)).
3. Donnez à chaque taux son groupe, et un motif d'exonération là où il s'applique (voir [Groupes de TVA](help:user.money.vat.groups)).
4. Quand la loi change un taux, utilisez **Changement par la loi** pour que les anciennes factures gardent leur taux (voir [Changer un taux par la loi](help:user.money.vat.change-by-law)).
5. Si vous devez déposer des déclarations, activez **Déclarations de TVA** et préparez chaque période dans [Déclaration de TVA](help:user.money.vat.declaration).

**Bon à savoir**

- Un catalogue de taux est fourni pour les États membres de l'UE, la Suisse, la Norvège et le Canada. Le tenir à jour quand un gouvernement modifie un taux relève de vous.
- Si vous êtes assujetti sans taux par défaut en vigueur, le serveur refuse d'émettre. La description de **Gestion de la TVA** et l'avertissement de l'écran d'identité légale le disent.
- Le serveur calcule chaque déclaration à partir de vos factures, de vos encaissements et de l'exigibilité. Déposez-la vous-même auprès de l'administration fiscale, puis marquez-la déposée avec la référence de l'accusé de réception : l'application ne transmet rien.
- Choisissez la périodicité sous **Périodicité de la déclaration de TVA** dans l'identité légale. Une période déposée est verrouillée : ce qui y change ensuite est déclaré en régularisation dans la déclaration suivante.
- Le journal des déclarations a sa propre série de numéros.
- Sur le taux de TVA, un taux de 0 % indique s'il est **Taux zéro**, **Exonéré** ou **Hors du champ de la TVA** ; un taux exonéré ou hors champ choisit son **Motif d'exonération** dans une liste ; chaque service choisit l'un des taux, et deux taux ne portent jamais le même nom.

**Voir aussi:** [Régime de TVA](help:user.money.vat.regime) · [Quand la TVA devient exigible](help:user.money.vat.due)

<!-- anchor: setup.money.till-second-person -->
### Une deuxième personne à la caisse

**Public:** Propriétaire

Vous décidez quand l'argent ne quitte la caisse, ou n'y manque, qu'avec un deuxième regard.

**Étapes**

1. Ouvrez les réglages et cherchez **Deuxième personne**.
2. Choisissez **Jamais**, **Toujours** ou **Au-dessus de la limite** pour **Deuxième personne pour un remboursement** et pour **Deuxième personne pour un écart de caisse**.
3. Pour **Au-dessus de la limite**, saisissez **Limite de remboursement sans deuxième personne** et **Limite d’écart de caisse sans deuxième personne**, en centimes.
4. Donnez le code PIN et le droit à deux personnes au moins : qui peut enregistrer des paiements sortants approuve un remboursement, qui peut voir les finances approuve un écart.

**Bon à savoir**

- Les deux sont sur **Jamais** tant que vous ne choisissez rien d'autre : la caisse fonctionne alors comme avant.
- Un montant égal à la limite ne demande personne.
- Le paiement d'une facture repris à la caisse compte comme un remboursement.
- L'argent retiré à la main n'en fait pas partie : il a sa propre limite, **Plus grand retrait sans autorisation**.
- Si une seule personne a le droit, elle poursuit seule, et chaque cas figure dans le journal d'activité et dans la piste d'audit.
- À la caisse : [Écart de comptage](help:user.money.till-drawer.difference)

<!-- anchor: setup.money.permanent -->
### Ce qui ne se défait pas

**Public:** Propriétaire

Vous voulez savoir, avant la première facture, ce que vous ne pourrez plus changer ensuite.

<p><img src="images/setup-money-numbering.fr.jpg" width="280"></p>

> **Attention** À partir de la première facture émise, les éléments ci-dessous sont définitifs. Décidez-les d'abord avec votre expert-comptable.

| Décision | Ce qui devient définitif | Quand |
|---|---|---|
| Une facture émise | Elle est signée et immuable : montants, parties, ventilation de TVA et calcul du tarif restent tels qu'imprimés. Une correction est une annulation, un avoir ou un remboursement, chacun étant un nouveau document. | À l'émission |
| Numéro de facture | Les numéros se suivent sans trou et sont attribués dans la base de données au moment de l'émission. Le prochain numéro peut être relevé, jamais abaissé. Un changement de format s'applique à partir de là. Une remise à zéro ne peut pas être plus fréquente que la date que le numéro imprime. | À la première émission |
| Un mois facturé | Un mois comportant une facture pour un membre est clos pour ce membre. Les jours de fermeture et les imports de jours fériés ignorent ces mois et les nomment. | À la première facture de ce mois |
| Taux de TVA | Les taux sont versionnés par date, jamais modifiés. Une déclaration de TVA soumise n'est jamais recalculée. | À la première utilisation |
| Devise et pays | Les montants sont stockés en unités mineures entières, sans conversion. Dès que l'espace a émis un document ou enregistré de l'argent, le serveur refuse de changer l'un ou l'autre. | Au premier document ou paiement |

**Étapes**

1. Ouvrez [Séquences de numérotation](app:/settings/number-sequences) et réglez le préfixe, le suffixe, la partie date, les chiffres et la remise à zéro pour chaque journal (factures, avoirs, déclarations de TVA, membres, paiements, et, quand l'entreprise en établit, devis et commandes clients). L'écran demande la fonction **Séquences de numérotation**.
2. Montrez le résultat à votre expert-comptable avant la première facture.
3. Choisissez le pays, la devise et le fuseau horaire dans [Réglages de l'espace](help:user.workspace.settings.country) avant que quiconque réserve.

**Bon à savoir**

- Un devis et une commande client prennent leur numéro dans leur propre série (QUO-, ORD- par défaut) dès leur création : un brouillon l'affiche déjà, et l'envoi ou la confirmation le garde. Les deux séries sont listées tant que **Devis clients** et **Commandes clients** sont activées.
- Les numéros ne sont pas gaspillés : un document dont l'émission échoue n'en prend aucun.
- Les deux états d'un espace, test et réel, existent pour que rien de tout cela ne soit essayé pour de vrai ; voir [une répétition sans risque](help:setup.money.dry-run).
- La référence de paiement d'une facture est faite des lettres et chiffres de son numéro, 21 au plus, et fixée à l'émission : elle est imprimée sur la facture, montrée au membre dans Mes finances et lue par le rapprochement bancaire. Quand le préfixe et le suffixe ne lui laissent pas de place, la série des factures le dit sous son aperçu.

**Voir aussi:** [Le registre des factures](help:user.invoicing.register) · [Devise et fuseau horaire](help:user.workspace.settings.currency-timezone)

<!-- anchor: setup.money.dry-run -->
### Une répétition sans risque dans un espace de test

**Public:** Propriétaire

Vous répétez une fois toute la routine financière, sans rien risquer de réel.

**Étapes**

1. Créez ou ouvrez un espace de test (**Un espace de test**, ou le côté test d'une paire liée) ; voir [Espace de test](help:user.advanced.test-space) et [Environnements](help:user.advanced.environments).
2. Saisissez l'identité légale, les taux, le tarif et les instructions de paiement tels que vous comptez les utiliser.
3. Invitez deux ou trois personnes à réserver quelques jours ; ajoutez un service pour l'une d'elles.
4. Parcourez l'[assistant de clôture du mois](help:user.invoicing.wizard) du début à la fin et lisez le PDF de la facture.
5. Enregistrez un paiement, laissez une relance arriver à échéance, et lisez le relevé comme le membre.
6. Montrez les PDF et l'export comptable à votre expert-comptable.

**Bon à savoir**

- Un espace de test met un filigrane sur chaque document et indique qu'il s'agit d'un test ; rien n'est dû.
- Déclarer un espace réel retire le filigrane ; les factures déjà émises gardent le leur.
- La paire peut tirer la configuration d'un côté vers l'autre, mais les identifiants ne voyagent pas.

**Résultat**

Un premier mois que vous avez déjà vu, et une liste de questions réglées avant qu'elles ne coûtent quoi que ce soit.

**Voir aussi:** [Les deux environnements](help:user.advanced.environments) · [Exports comptables](help:user.invoicing.accounting-export)

<!-- anchor: setup.money.real-month -->
### Un vrai mois, du premier au dernier jour

**Public:** Propriétaire · Administrateur·rice facturation

Vous gérez votre entreprise avec DesKilo pendant un mois entier et voulez savoir quoi faire quel jour. Aucune connaissance en comptabilité n'est nécessaire. Ce que votre entreprise doit faire de son côté, votre expert-comptable vous le dit.

Les pages pour la banque, les achats et le stock sont là une fois leurs fonctions activées : voir [Fonctionnalités](help:user.features.switch). Essayez d'abord le mois dans un espace de test, comme dans [une répétition sans risque](help:setup.money.dry-run).

<!-- anchor: setup.money.real-month.before -->
#### Avant le premier jour

Une facture ne change plus une fois émise. Ces points passent donc en premier :

1. Saisissez l'adresse et le numéro de TVA de votre entreprise dans [Identité légale et facturation électronique](app:/legal-identity).
2. Si vous facturez la TVA, préparez vos taux : voir [Définir les taux](help:user.money.vat.rates).
3. Ouvrez vos articles un par un et regardez le taux de TVA de chacun. Un nouvel article commence avec le taux du dernier article créé. Si c'était un livre à taux réduit, la tasse créée ensuite commence elle aussi avec le taux réduit.
4. Ajoutez votre compte bancaire : voir [Comptes bancaires](help:user.money.bank.accounts).
5. Regardez **Prochain numéro** pour vos factures dans [Séquences de numérotation](app:/settings/number-sequences). La page n'a pas de champ pour un autre numéro de départ. Si vous avez déjà fait des factures avec un autre logiciel, saisissez un **Préfixe** que vous n'y avez jamais utilisé. Ainsi, aucun numéro n'existe deux fois.
6. Si vous tenez les comptes ici : indiquez votre forme juridique et votre numéro d'immatriculation dans [Identité légale et facturation électronique](app:/legal-identity), car le fichier comptable a besoin des deux. Ouvrez ensuite [Comptabilité](app:/money/accounting/chart), ajoutez un compte pour les frais de votre banque (627000 en France) et choisissez-le pour **Frais bancaires** sous **Types d’écriture**. Sans lui, ils se trouvent parmi toutes les autres charges.

<!-- anchor: setup.money.real-month.day -->
#### Chaque jour

- *Vous vendez quelque chose.* Faites la facture le jour même. Pour des marchandises, choisissez l'article sous **Vendu depuis le stock** : elles sortent alors du stock avec la facture. Voir [Une facture client sans mois](help:user.money.invoices.standalone).
- *Un client paie par carte*, et votre prestataire de paiement n'est pas connecté à DesKilo. Laissez la facture ouverte jusqu'à ce que l'argent du prestataire soit sur votre relevé bancaire. Là, vous réglez la facture et comptabilisez les frais du prestataire en une seule fois. Si vous touchez **Paiement reçu** sur la facture avant cela, les frais ne sont pas comptabilisés avec elle.
- *Des marchandises arrivent.* Enregistrez la livraison sur sa commande, puis la facture du fournisseur. Voir [Enregistrer une livraison](help:user.money.purchases.delivery).
- *Des marchandises reviennent.* Ouvrez la facture, touchez **Plus**, puis **Émettre un avoir**, et dites où vont les marchandises. Voir [Avoirs](help:user.money.invoices.credit-note).

<!-- anchor: setup.money.real-month.week -->
#### Chaque semaine

1. Téléchargez auprès de votre banque le fichier de vos mouvements. Ouvrez [Relevés bancaires](app:/money/bank) et touchez **Importer un relevé**.
2. Parcourez les mouvements jusqu'à ce que chacun ait sa place. L'argent reçu règle une facture ouverte, l'argent sorti règle une facture de fournisseur. Tout le reste se trouve sous **Pas une facture**, par exemple les frais bancaires. Voir [Affecter les mouvements bancaires](help:user.money.bank.lines). Votre propre argent, apporté ou retiré, s'y trouve aussi : voir [Apport ou prélèvement personnel](help:user.money.bank.own).
3. Si un prestataire de paiement a gardé ses frais, choisissez les factures que cet argent règle. Cochez ensuite la ligne qui nomme les frais, par exemple **La banque a retenu des frais de 2,59 €**.
4. Si vous ne savez pas ce qu'est un mouvement, mettez-le de côté comme **À éclaircir** et renseignez-vous.
5. Ouvrez [Facturation](app:/invoices) et regardez **Ouvertes**. Relancez qui est en retard : voir [Partager les relances](help:user.invoicing.reminders).
6. Regardez **À payer** dans [Achats](app:/money/purchases) et payez auprès de votre banque ce qui est dû. Le paiement figure sur votre prochain relevé, et vous l'y rapprochez de la facture.

> **Attention** Un mouvement mis de côté n'est pas dans les livres. C'est vrai pour chaque sorte, aussi pour **Privé**. Votre expert-comptable doit le savoir.

<!-- anchor: setup.money.real-month.end -->
#### À la fin du mois

1. Importez le dernier relevé. Le **Solde final** que DesKilo affiche avant l'import doit être celui qu'indique votre banque.
2. Lisez ce que les clients vous doivent encore, et ce que vous devez encore aux fournisseurs. Comparez les deux avec vos papiers.
3. Comptez votre stock et comparez-le avec [la valeur du stock](help:user.money.stock.value). Si un chiffre est faux, corrigez-le par un comptage : voir [Retours, corrections et comptages](help:user.money.stock.reversals).
4. Laissez DesKilo vérifier le mois : voir [La période est-elle juste ?](help:user.money.accounting.period-check).
5. Ouvrez [Déclaration de TVA](app:/vat-declarations), choisissez le mois et touchez **Préparer**. Lisez la TVA sur vos ventes, la TVA à déduire et le montant à payer, et comparez-les avec vos factures et celles de vos fournisseurs. DesKilo n'envoie rien à l'administration fiscale.
6. Ouvrez [Comptabilité](app:/money/accounting/chart), allez à **Journaux et export** et créez le fichier comptable. Il contient l'année jusqu'ici, pas seulement le mois. La première fois, la page vous pose quelques questions : voir [La comptabilité](help:user.invoicing.chart-of-accounts).

*Seulement en France :* le fichier comptable s'appelle FEC. La TVA sur les biens compte au jour de la livraison, la TVA sur les services au jour où le client paie, sauf si vous avez choisi autrement. La TVA d'un mois peut donc différer de celle de ses factures : voir [Biens et services en France](help:user.money.vat.due-goods).

<!-- anchor: setup.money.real-month.accountant -->
#### Ce que reçoit votre expert-comptable

- Le fichier comptable.
- Vos factures et celles de vos fournisseurs. Une facture de fournisseur que vous avez saisie contient les chiffres et non le papier : remettez aussi le papier ou le PDF.
- Les relevés bancaires : **Télécharger le fichier d'origine** se trouve à côté de chacun.
- La liste des mouvements mis de côté. Elle figure dans le **Rapport de rapprochement bancaire**, que vous ouvrez depuis chaque relevé.

Il y a une chose que DesKilo ne comptabilise pas ; votre expert-comptable s'en charge : les frais gardés par un prestataire de paiement, quand vous avez mis son versement de côté.

Demandez à votre expert-comptable à quel rythme il souhaite recevoir tout cela, et s'il manque quelque chose.

<!-- anchor: setup.money.real-month.back -->
#### Si vous revenez à votre ancien système

1. Choisissez le dernier jour avec DesKilo, de préférence le dernier jour d'un mois. L'ancien système reprend le lendemain. Demandez à votre expert-comptable si ce jour convient.
2. Désactivez ce qui part tout seul : **Émettre automatiquement** dans le [Calendrier de facturation](help:user.money.billing.schedule), et [Relances automatiques](help:user.money.reminders.automatic).
3. Terminez le mois comme décrit plus haut, avec le fichier comptable.
4. Dans le [Registre des factures](app:/invoice-register), touchez **Export comptable** et enregistrez l'**Archive de l'exercice (zip)**. Elle contient vos factures en PDF, leur liste et les rapports sur vos relevés bancaires.
5. Enregistrez vos autres données avec **Exporter les données (Excel)** : voir [Exporter les données](help:user.workspace.export.excel). Les factures de fournisseurs que vous avez saisies y sont en chiffres. Téléchargez aussi les fichiers de la banque.
6. Saisissez dans l'ancien système ce que les clients vous doivent encore et ce que vous devez encore, chaque montant avec le numéro qu'il porte déjà.

Les factures émises restent dans DesKilo et gardent leur numéro. Ne les refaites pas dans l'ancien système : votre client aurait deux factures pour une seule vente. Si l'une d'elles est fausse, corrigez-la dans DesKilo par un avoir.

> **Attention** L'archive de l'exercice et le fichier comptable contiennent une seule année : la dernière qui a une facture ou une vente en caisse. Enregistrez les deux avant la première facture d'une nouvelle année.

**Voir aussi:** [Ce que vous remettez à votre expert-comptable](help:setup.reports.accountant) · [Ce qui ne se défait pas](help:setup.money.permanent) · [Exports comptables](help:user.invoicing.accounting-export)
