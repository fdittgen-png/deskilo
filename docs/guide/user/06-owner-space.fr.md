<!-- anchor: user.space.overview -->
## Votre espace, configuré par vous (Réglages de l'espace)

Ce chapitre s'adresse aux personnes qui font vivre un espace : propriétaires, copropriétaires et administrateurs à qui ils confient les réglages. Vous y dessinez les étages, décidez qui peut entrer et quand, choisissez les fonctionnalités qui existent, donnez à l'espace son aspect et ses mots, et gardez une copie de tout.

Dans ce chapitre :
- [Dessiner vos étages, vos pièces et vos tables](help:user.space.editor.levels)
- [Inviter des personnes avec l'ID de l'espace](help:user.workspace.code)
- [Dire quand l'espace est ouvert](help:user.workspace.availability.open-weekdays)
- [Activer et désactiver des fonctionnalités](help:user.features.processes)
- [Remplir les réglages de l'espace](help:user.workspace.settings.country)
- [Donner à l'espace ses couleurs et ses mots](help:user.workspace.settings.wording)
- [Décider qui peut faire quoi](help:user.roles.matrix)
- [Faire tourner une tablette murale et des badges](help:user.kiosk.mode)
- [Tenir une bibliothèque de documents](help:user.documents.add)
- [Exporter et importer l'espace](help:user.workspace.export.space-xml)

> **Astuce** La plupart des écrans de ce chapitre se trouvent dans le menu, sous **Espace**, **Disponibilité**, **Fonctionnalités** et **Rôles**. Chaque entrée n'apparaît que pour les personnes qui détiennent la permission nécessaire, et certaines seulement quand leur fonctionnalité est activée. Un administrateur ne voit ces écrans que si le propriétaire lui en a donné l'autorisation dans la matrice des rôles.

<!-- anchor: user.space.editor.levels -->
### Éditeur d'espace : ajouter, renommer et supprimer des étages

**Public:** Propriétaire · Administrateur·rice

Vous voulez donner au bâtiment ses étages, dans l'ordre que l'on attend. L'**Éditeur d'espace** liste tous les étages de l'espace.

<p><img src="images/user-space-editor-levels.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez l'[Éditeur d'espace](app:/editor), ou touchez **Modifier l'espace** sur l'écran Réserver.
2. Touchez **Ajouter un étage**, saisissez le nom et touchez **Enregistrer**.
3. Faites glisser la poignée à gauche d'un étage pour changer l'ordre.
4. Touchez les trois points (**Actions de l'étage**) pour **Renommer** ou **Supprimer** un étage.
5. Touchez un étage pour y dessiner.

**Bon à savoir**

- Supprimer un étage supprime tous les bureaux, tables et places qui s'y trouvent. La confirmation indique ce que deviennent les réservations qui les concernent.
- La ligne sous chaque étage indique s'il est **Réservable en entier** ou **Non réservable en entier**.
- Sans aucun étage, l'éditeur affiche **Aucun étage pour l'instant. Ajoutez le premier étage de votre espace.**

**Voir aussi:** [Réserver un étage entier](help:user.space.editor.level-booking) · [Dessiner pièces, tables et places](help:user.space.editor.rooms)

<!-- anchor: user.space.editor.level-booking -->
### Laisser les membres réserver un étage entier

**Public:** Propriétaire · Administrateur·rice

Vous voulez qu'une équipe puisse prendre un étage complet pour une journée.

<p><img src="images/user-space-editor-level-booking.fr.jpg" width="280"></p>

**Étapes**

1. Dans l'[Éditeur d'espace](app:/editor), touchez le bouton de couches sur la ligne de l'étage.
2. Activez **Réservable en entier**.
3. Saisissez le **Prix par demi-journée**.
4. Touchez **Enregistrer**.

**Bon à savoir**

- Le bouton de couches est plein quand l'étage est réservable en entier.
- Réserver un étage, un bureau ou une table en entier demande aussi la fonctionnalité **Réservations de table, bureau et niveau**. Chaque membre doit avoir le droit de réserver un niveau ; les administrateurs l'ont automatiquement. Voir [Un interrupteur de fonctionnalité](help:user.features.switch). Tant que la fonction est désactivée, l'interrupteur le dit, avec **Activer** pour qui peut activer les fonctions.

**Voir aussi:** [Propriétés d'un bureau ou d'une table](help:user.space.editor.office)

<!-- anchor: user.space.editor.rooms -->
### Dessiner pièces, tables et places

**Public:** Propriétaire · Administrateur·rice

Vous voulez que le plan à l'écran ressemble à l'étage réel. Tout se place dans une pièce : vous dessinez une pièce, y mettez des tables, puis des places sur les tables.

<p><img src="images/user-space-editor-rooms.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez un étage depuis l'[Éditeur d'espace](app:/editor). Un étage vide propose **Dessiner la première pièce**.
2. Touchez **Bureau** et faites glisser sur la grille pour dessiner une pièce.
3. Touchez **Table** et faites glisser dans la pièce pour dessiner une table.
4. Touchez **Place**, puis touchez une table pour y ajouter une place.
5. Touchez **Image**, puis touchez l'endroit où une illustration doit se trouver.
6. Touchez un élément pour le sélectionner. La barre du bas propose **Dupliquer**, **Propriétés** et **Supprimer**.

**Bon à savoir**

- Toucher une deuxième fois l'outil actif le repose, et le canevas revient à la sélection.
- L'application refuse une forme qui **Chevauche un élément existant.** ou qui **Doit être entièrement à l'intérieur d'un bureau.** Les places ne peuvent aller que sur une table, et une table pleine indique **Plus de place sur cette table.**
- Le bouton image en haut à droite définit, remplace ou retire l'**Image de fond** de l'étage, par exemple un scan du plan réel.
- Supprimer une pièce supprime aussi ses tables et ses places.

**Voir aussi:** [Propriétés d'une place](help:user.space.editor.seat) · [Transparence des tables](help:user.workspace.settings.desk-transparency)

<!-- anchor: user.space.editor.office -->
### Nommer un bureau ou une table et y mettre un prix

**Public:** Propriétaire · Administrateur·rice

Vous voulez qu'une pièce ou une table porte son propre nom et puisse être réservée d'un seul bloc.

<p><img src="images/user-space-editor-office.fr.jpg" width="280"></p>

**Étapes**

1. Sélectionnez le bureau ou la table sur l'étage et touchez **Propriétés**.
2. Modifiez **Nom du bureau** (ou **Nom de la table**).
3. Activez **Réservable en entier** si l'on peut le réserver au complet, avec tout ce qu'il contient.
4. Saisissez le **Prix par demi-journée** qui apparaît.
5. Touchez **Enregistrer**.

**Bon à savoir**

- Le champ du prix n'apparaît que lorsque l'interrupteur est activé.
- Une pièce réservable en entier ne peut être réservée que si rien de ce qu'elle contient n'est réservé.

**Voir aussi:** [Réserver un étage entier](help:user.space.editor.level-booking) · [Propriétés d'une place](help:user.space.editor.seat)

<!-- anchor: user.space.rental -->
### Louer un espace

**Public:** Propriétaire · Administrateur·rice facturation

Vous louez un niveau, un bureau, une table ou une place de votre entreprise à une société qui n’est pas membre, pour un nombre d’heures, de demi-journées, de jours, de semaines, de mois ou d’années, ou pour un temps libre, et voulez le réserver et le facturer en une fois.

**Étapes**

1. Activez **Location d’espaces** (avec **Clients facturés**) sur la page des fonctions.
2. Ouvrez [Espaces et locations](app:/money/space-rental), sous **Ventes et encaissements** ou depuis la carte **Tarifs de location** de la page **Données de base**, et touchez l’espace sous **Espaces et tarifs**. **Ajouter un tarif** pour chaque ligne de sa grille : une **Unité**, la tranche qu’elle couvre (**De**, **À** ; un **À** vide est sans fin), **À l’unité** ou **Au total**, et son **Prix**. Par exemple : jour 1–4 à 120 € l’unité, jour à partir de 5 à 100 € l’unité, semaine à partir de 1 à 450 € l’unité.
3. Sur la même page, touchez **Louer** ; ou sur le plan, touchez l’espace, puis **Louer**. Les deux ouvrent le même formulaire.
4. Choisissez le **Client**, ou touchez **Nouveau client** pour en ajouter un, et l’**Espace à louer** : un espace, un étage ou un site entier. La liste montre ce qui a un tarif ; **Afficher les espaces sans tarif** montre le reste.
5. Choisissez le **Jour**, **De** et **Jusqu'à** ; ou sous **Durée** une unité et son nombre, par exemple 1 mois. Le formulaire montre l’horaire et le prix avec sa TVA, par exemple « 2 × heure · 24,00 € = 48,00 € TVA 20 % comprise (HT 40,00 €) ».
6. Pour louer l’espace de nouveau chaque semaine ou chaque mois, choisissez **Chaque semaine** ou **Chaque mois** sous **Se répète**, et le **Dernier jour**. Le formulaire nomme les dates déjà prises, par exemple « 3 dates sur 24 sont prises : … », et montre le prix des autres ensemble.
7. Touchez **Louer**. Avec **Louer et facturer**, l’espace est loué de la même façon, puis une nouvelle facture s’ouvre pour ce client avec la location.

**Bon à savoir**

- Une table, un bureau ou une place sans tarif propre n’est pas facturé aux tarifs de son parent, sauf si vous activez **Utiliser les tarifs de …** sur sa grille.
- Une durée est facturée dans son unité, par la ligne dont la tranche contient le nombre ; une location jusqu’à une heure donnée est facturée au total le plus bas des lignes de l’espace.
- Les tranches d’une même unité ne se chevauchent pas ; la grille le signale avant l’enregistrement.
- La location est une réservation de l’espace pour le client : personne d’autre ne le réserve à ce moment (un niveau loué bloque tout ce qu’il contient), et un cours qui s’y tient refuse ce créneau.
- Le client est facturé sur son compte ; annuler la réservation reprend le montant. Si la location est déjà sur une facture, cette facture reste telle quelle : la question avant l’annulation la nomme, et **Faire un avoir** ouvre un avoir pour cette seule location. Un espace sans tarif pour cette durée ne peut pas être loué : la tâche le dit, et **Fixer le tarif** ouvre ses tarifs de location.
- Un membre peut louer aussi : choisissez-le sous **Client**, où les membres suivent les clients, et personne n’est saisi une seconde fois. La personne qui loue voit la réservation, et vous seul la modifiez ou l’annulez.
- Un espace situé à un étage que vous louez à quelqu’un d’autre n’est loué à un client que si son bail le dit, avec **Louer à des clients**. Sinon, la tâche le dit, et qui peut gérer les salles louées poursuit avec **Ouvrir les salles louées**. Quand aucun bail actif n’est enregistré, la tâche le dit ; qui peut gérer les locaux loués poursuit avec **Enregistrer le bail**, ou avec **Cet étage est à nous** pour indiquer que l’étage est le vôtre, ce qui rend l’espace louable.
- Une location répétée compte 60 dates au plus. Chacune garde son heure et est une réservation facturée à part : en annuler une laisse les autres. Un mois sans ce jour prend son dernier jour.
- Seules les dates déjà prises sont laissées de côté. Si une date est refusée pour une autre raison, par exemple un tarif manquant, aucune date n’est réservée et le formulaire la nomme. Un site entier ne se répète pas.
- Avec **Louer et facturer**, la facture d’une location répétée prend les dates du mois de la première. Les dates suivantes attendent : une fois leur jour venu, le client figure sous **À faire** dans la [Facturation](app:/invoices).
- **Locations à venir** montre les espaces loués à partir de maintenant ; touchez-en une pour l’annuler. Pour une autre heure ou un autre espace, annulez-la et louez de nouveau l’espace. **Nous prenons en location**, sur la même page, réunit ce que vous louez à d’autres : le bail des locaux et les étages loués.

<!-- anchor: user.space.place-page -->
### Tout sur un lieu

**Public:** Tout le monde

Vous voulez savoir à quoi sert une salle, une pièce, un bureau, une table, une salle de réunion, un étage ou un site entier, et ce qui s’y passe ensuite.

**Étapes**

1. Sur le plan, touchez le lieu, puis **Tout sur ce lieu**. Le même chemin se trouve à côté d’une salle de cours, d’un emplacement de stock, d’un lieu d’un bail et d’un site.
2. En haut figurent le site, l’étage et la salle où il se trouve ; touchez l’un d’eux pour ouvrir sa page.
3. **À quoi il sert** a une ligne par usage, en quelques mots : **Réservations**, **Cours**, **Donné en location**, **Marchandises rangées ici**, **Caisse**, **Bail** et **Part des frais**. Touchez une ligne pour ouvrir la page correspondante.
4. **La suite dans ce lieu** nomme les prochaines réservations et les prochains cours des deux semaines à venir.
5. Sous **L’utiliser aussi pour autre chose**, choisissez par exemple **Y donner des cours** ou **Y ranger des marchandises**. Le formulaire s’ouvre avec ce lieu déjà rempli.

**Bon à savoir**

- Vous ne voyez que les lignes dont vous pouvez ouvrir la page. Une ligne absente ne veut pas dire que le lieu ne sert pas à cela.
- Ce qui se trouve dans le lieu compte aussi. Ce qui vaut pour tout l’étage ou tout le site est dit avec son nom, par exemple un bail « (pour Rez-de-chaussée) ».
- La page a sa propre adresse : vous pouvez la copier ou l’ajouter à vos favoris. Qui l’ouvre voit ce qu’il a le droit de voir.
- Une place seule et une place de parking n’ont pas de page à elles ; touchez-les sur le plan.

<!-- anchor: user.space.site-figures -->
### Les sites côte à côte

**Public:** Propriétaire · Administrateur·rice

Votre entreprise a plusieurs sites, et vous voulez voir ce que chacun a rapporté et coûté, et comment il a été utilisé.

**Étapes**

1. Ouvrez **Reporting**, puis **Sites côte à côte**. La page d’un site y mène aussi, avec **Comparer les sites**.
2. Choisissez le mois, le trimestre ou l’année et avancez ou reculez avec les flèches. La page commence par le mois en cours.
3. Chaque site a une ligne, ou une carte sur un téléphone : **Réservations**, **Locations**, **Cours**, **Coûts**, **Heures utilisées** et **Stock du jour**.
4. Regardez **Sans site** : ces montants ne nomment aucun site. En dessous, la page dit pourquoi et, là où vous pouvez agir, ouvre le formulaire qui les situe.
5. **Total** est le chiffre de toute l’entreprise.

**Bon à savoir**

- Les réservations sont hors taxe, les locations et les cours taxe comprise. La page n’additionne donc pas des chiffres de nature différente et n’affiche aucun bénéfice. Deux devises restent séparées.
- Le stock est celui d’aujourd’hui, quelle que soit la période choisie.
- Vous ne voyez que les chiffres que vous pouvez aussi ouvrir pour toute l’entreprise. Un chiffre absent n’est pas nommé.
- Un étage qui a changé de site compte à chaque site pour les jours où il y était. Un site supprimé reste, marqué comme supprimé, dans les périodes où il avait quelque chose.

<!-- anchor: user.space.editor.seat -->
### Configurer une place

**Public:** Propriétaire · Administrateur·rice

Vous voulez qu'une place indique de quel côté la chaise est tournée, ce qui l'accompagne et quand elle est hors service.

<p><img src="images/user-space-editor-seat.fr.jpg" width="280"></p>

**Étapes**

1. Sélectionnez la place sur l'étage et touchez **Propriétés**.
2. Modifiez **Nom de la place**.
3. Choisissez le **Sens d'assise** : la flèche montre de quel côté la chaise est tournée sur le plan.
4. Choisissez un **Type de chaise**.
5. Touchez les **Accessoires** qui appartiennent à cette place. Un prix affiché à côté d'un accessoire est un supplément par demi-journée.
6. Si la place porte un tag, saisissez son numéro dans **Tag NFC/RFID**, ou utilisez **Lire un tag maintenant**. Le champ du tag apparaît quand la fonctionnalité **Tags NFC/RFID des chaises** est activée, et la lecture demande un appareil capable de lire les tags.
7. Activez **Bloquée (maintenance)** pour mettre la place hors service, puis touchez **Enregistrer**.

**Bon à savoir**

- Un numéro de tag ne peut appartenir qu'à une seule chaise : **Ce tag est déjà associé à une autre chaise.**
- Sans aucun accessoire, la feuille propose **Aucun équipement — les configurer**.

**Voir aussi:** [Pointage par badge NFC](help:user.badges.nfc)

<!-- anchor: user.workspace.code -->
### L'ID de l'espace

**Public:** Propriétaire · Administrateur·rice

Vous voulez que l'on trouve votre espace et que l'on demande à le rejoindre. L'écran **ID de l'espace et QR** présente l'invitation de membre : un code QR et l'ID qui s'y cache.

<p><img src="images/user-workspace-code.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [ID de l'espace et QR](app:/workspace-code). L'onglet **Invitation membre** s'affiche.
2. Touchez **Copier l'ID** pour le coller où vous voulez, ou **Partager en PNG** pour imprimer ou afficher le code QR.
3. Pour choisir un ID facile à retenir, ouvrez le menu de la page, choisissez **Changer l'ID de l'espace** et confirmez : les QR codes imprimés et les messages avec l'ancien ID cessent de fonctionner. Saisissez ensuite 4 à 20 lettres ou chiffres et touchez **Enregistrer**.

**Bon à savoir**

- L'ID est unique dans tout DesKilo. S'il est déjà pris, ou s'il n'a pas 4 à 20 lettres ou chiffres, l'application répond **ID refusé**.
- Toute personne qui scanne le code ou saisit l'ID demande à rejoindre l'espace comme membre. Personne n'entre sans approbation.
- Une fois l'ID changé, l'ancien cesse de fonctionner. Imprimez de nouveau le code QR.
- L'onglet **Invitation administrateur·rice** est réservé aux propriétaires et copropriétaires.

**Voir aussi:** [Invitation administrateur](help:user.workspace.code.admin) · [Inviter quelqu'un](help:user.workspace.code.invite)

<!-- anchor: user.workspace.code.admin -->
### Inviter un administrateur

**Public:** Propriétaire

Vous voulez accueillir une personne qui vous aidera à faire vivre l'espace. L'onglet **Invitation administrateur·rice** vous donne un code valable pour une seule personne.

<p><img src="images/user-workspace-code-admin.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [ID de l'espace et QR](app:/workspace-code) et touchez **Invitation administrateur·rice**.
2. Remettez le code, ou son QR, à la personne concernée.
3. Pour l'administrateur suivant, touchez **Nouveau code administrateur·rice**.

**Bon à savoir**

- Le code admet une seule personne comme administrateur, puis il expire.
- Il n'y a pas d'invitation de propriétaire. Seul un propriétaire peut accorder la propriété, dans **Membres et forfaits**.

**Voir aussi:** [L'ID de l'espace](help:user.workspace.code) · [La matrice des rôles](help:user.roles.matrix)

<!-- anchor: user.workspace.code.invite -->
### Inviter quelqu'un par message

**Public:** Propriétaire · Administrateur·rice

Vous voulez envoyer une invitation chaleureuse et toute prête plutôt qu'un simple code.

<p><img src="images/user-workspace-code-invite.fr.jpg" width="280"></p>

**Étapes**

1. Sur [ID de l'espace et QR](app:/workspace-code), touchez **Inviter quelqu'un**.
2. Remplissez **Prénom (facultatif)**, **Nom (facultatif)** et, si vous le souhaitez, le numéro de téléphone.
3. Sous **Rôles à l'arrivée**, touchez chaque rôle que cette personne doit recevoir en rejoignant l'espace.
4. Choisissez la **Langue du message**.
5. Envoyez-le avec **WhatsApp**, **SMS** ou **Partager…**. Le code et le message restent dans la fenêtre, chacun avec un bouton pour copier, jusqu'à ce que vous la fermiez ; **Créer le code sans l'envoyer** les montre sans rien envoyer.

**Bon à savoir**

- Le message explique les étapes : télécharger, créer un compte, rejoindre. Il est écrit dans la langue que vous choisissez, et part de celle définie comme [Langue de l'espace](help:user.workspace.settings.language).
- Chaque message porte son propre code personnel. Vous pouvez écrire votre propre texte sous [Message d'invitation](help:user.workspace.settings.invitation-message).

**Voir aussi:** [L'ID de l'espace](help:user.workspace.code)

<!-- anchor: user.workspace.availability.open-weekdays -->
### Jours d'ouverture

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que l'espace ne soit ouvert que les jours où vous travaillez. L'écran **Disponibilité** commence par les jours de la semaine.

<p><img src="images/user-workspace-availability--open-weekdays.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Disponibilité](app:/availability).
2. Sous **Jours d'ouverture**, touchez un jour pour l'ouvrir ou le fermer.

**Bon à savoir**

- Au moins un jour de la semaine doit rester ouvert.
- Une réservation qui touche un jour fermé est refusée, et le plan dessine ce jour comme fermé.

**Voir aussi:** [Jours de fermeture](help:user.workspace.availability.closure-days) · [Granularité](help:user.workspace.availability.granularity)

<!-- anchor: user.workspace.availability.granularity -->
### Granularité

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que les réservations suivent un rythme qui convient à votre espace : demi-journées, journées entières, ou à l'heure que l'on veut.

<p><img src="images/user-workspace-availability--granularity.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Disponibilité](app:/availability).
2. Sous **Granularité de réservation**, choisissez la forme d'une réservation.

**Bon à savoir**

- Les choix sont **Plage horaire libre**, **Créneaux de 5 minutes**, **Créneaux de 15 minutes**, **Créneaux de 30 minutes**, **Créneaux d'une heure**, **Demi-journées (matin et après-midi)**, **Journées entières uniquement** et **Heures réelles (de–à exact, demi/journées en raccourcis)**. **Heures réelles** apparaît quand la fonctionnalité **Horaires de travail** est activée.
- Le plan, la feuille de réservation, un code scanné et la borne ne proposent que ce que la granularité permet.

**Voir aussi:** [Horaires de travail](help:user.workspace.availability.working-hours)

<!-- anchor: user.workspace.availability.working-hours -->
### Horaires de travail

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez qu'une matinée, un après-midi et une journée signifient la même chose partout.

<p><img src="images/user-workspace-availability--working-hours.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Disponibilité](app:/availability).
2. Sous **Horaires de travail**, touchez **Début de journée**, **Limite de demi-journée** et **Fin de journée** et réglez chaque heure.
3. Avec la granularité **Heures réelles**, réglez aussi **Heures facturées comme demi-journée** et **Heures facturées comme journée complète**.

**Bon à savoir**

- Les fenêtres de demi-journée et de journée dans les réservations, le pointage et la facturation suivent ces horaires.
- La petite étiquette sous le titre indique si les horaires sont ceux du produit, viennent d'un modèle ou sont les vôtres. **Revenir au modèle** et **Revenir à la valeur par défaut** les rétablissent.
- La journée doit suivre l'ordre : début, puis limite de demi-journée, puis fin.
- Cette section fait partie de la fonctionnalité **Horaires de travail**.

**Voir aussi:** [En dehors des heures d'ouverture](help:user.workspace.availability.outside-hours)

<!-- anchor: user.workspace.availability.closure-days -->
### Jours de fermeture

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez fermer l'espace pour un jour férié, une semaine d'août ou le passage du plombier, sans que personne ne puisse réserver.

<p><img src="images/user-workspace-availability--closure-days.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Disponibilité](app:/availability) et allez à **Jours de fermeture**.
2. Touchez **Ajouter un jour de fermeture**, choisissez la date et, si vous le souhaitez, un **Motif (facultatif)**.
3. Pour en retirer un, touchez la corbeille à côté.

**Bon à savoir**

- Une réservation un jour de fermeture est refusée et le motif s'affiche.
- Les jours déjà facturés ne peuvent pas être transformés en jours de fermeture par le générateur de jours fériés.

**Voir aussi:** [Jours fériés](help:user.workspace.availability.public-holidays)

<!-- anchor: user.workspace.availability.public-holidays -->
### Jours fériés

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez créer d'un coup tous les jours fériés d'une année comme jours de fermeture.

**Étapes**

1. Dans [Disponibilité](app:/availability), sous **Jours de fermeture**, touchez **Ajouter les jours fériés**.
2. Utilisez les flèches pour choisir l'année. La feuille liste les dates qui deviendraient des jours de fermeture.
3. Touchez le bouton du bas pour les créer.
4. Vous préférez une liste de données ouvertes ? Touchez **Importer les jours fériés (données ouvertes)**, choisissez la région et confirmez.

**Bon à savoir**

- Rien n'est créé avant votre confirmation, et les jours qui existent déjà sont signalés.
- Les mois déjà facturés sont ignorés.
- Ces entrées apparaissent quand la fonctionnalité **Jours fériés** est activée. **Importer les jours fériés (données ouvertes)** demande aussi la fonctionnalité **Importer les jours fériés**.
- Réimporter la même année et la même région montre d’abord ce que la source open data a changé : jours renommés, jours qu’elle ne liste plus (ils restent jusqu’à ce que vous les retiriez) et dates listées deux fois. Vos propres jours de fermeture ne sont jamais écrasés, et les nouveaux jours ne sont pas cochés : un jour férié où vous restez ouvert le reste. Chaque jour importé indique sa source, son année, sa région et sa dernière confirmation.

**Voir aussi:** [Jours de fermeture](help:user.workspace.availability.closure-days)

<!-- anchor: user.workspace.availability.policies -->
### Règles de réservation

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez assouplir ou durcir les règles de réservation. Ce que vous réglez ici vaut pour toutes les façons de réserver : l'application, un code scanné et la borne.

<p><img src="images/user-workspace-availability--policies.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Disponibilité](app:/availability) et allez à **Règles de réservation**.
2. Activez ou désactivez les règles voulues.
3. Sous **En dehors des heures d'ouverture** et **Limites de réservation**, réglez le reste.

**Bon à savoir**

- Les deux interrupteurs sont désactivés par défaut.
- Cette section fait partie de la fonctionnalité **Règles de réservation**.
- La ligne **Ce que le plan distingue** en dessous explique les états que les membres voient sur le plan.

**Voir aussi:** [Autoriser les réservations passées](help:user.workspace.availability.allow-past) · [Les admins peuvent faire le check-out des membres](help:user.workspace.availability.admin-checkout) · [Limites de réservation](help:user.workspace.availability.limits)

<!-- anchor: user.workspace.availability.allow-past -->
### Autoriser les réservations passées

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que les membres puissent enregistrer une réservation après coup, pour un espace qui note les présences plus tard.

**Étapes**

1. Dans [Disponibilité](app:/availability), sous **Règles de réservation**, activez **Autoriser les réservations passées**.

**Bon à savoir**

- Désactivé, une réservation déjà terminée un jour antérieur est refusée.
- Réserver un créneau antérieur le même jour est toujours permis.

**Voir aussi:** [Règles de réservation](help:user.workspace.availability.policies)

<!-- anchor: user.workspace.availability.admin-checkout -->
### Les administrateurs peuvent faire le check-out

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que l'équipe ferme la salle le soir et termine les pointages que l'on a oublié de clore.

**Étapes**

1. Dans [Disponibilité](app:/availability), sous **Règles de réservation**, activez **Les admins peuvent faire le check-out des membres**.

**Bon à savoir**

- Désactivé, le check-out est strictement personnel.
- Activé, un administrateur peut terminer le pointage en cours d'un membre.

**Voir aussi:** [Règles de réservation](help:user.workspace.availability.policies)

<!-- anchor: user.workspace.availability.outside-hours -->
### En dehors des heures d'ouverture

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez dire ce qui se passe quand quelqu'un arrive tôt ou reste tard. Une seule réponse vaut pour toutes les granularités.

<p><img src="images/user-workspace-availability--outside-hours.fr.jpg" width="280"></p>

**Étapes**

1. Dans [Disponibilité](app:/availability), trouvez **En dehors des heures d'ouverture**.
2. Choisissez **Désactivé**, **Spontané uniquement**, **Libre** ou **Facturé**.

**Bon à savoir**

- **Désactivé** : rien en dehors des horaires, ni réservation à l'avance, ni arrivée spontanée.
- **Spontané uniquement** : les pointages sans réservation restent possibles, heures supplémentaires du soir comprises, mais réserver à l'avance en dehors des horaires est refusé.
- **Libre** : permis, jamais compté et jamais facturé.
- **Facturé** : permis et compté comme un usage ordinaire, sauf un jour où le membre a déjà une réservation classique.
- Une réservation qui touche les horaires de travail est une réservation ordinaire.

**Voir aussi:** [Horaires de travail](help:user.workspace.availability.working-hours)

<!-- anchor: user.workspace.availability.limits -->
### Limites de réservation

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez dire jusqu'à quand à l'avance on peut réserver, quelle durée minimale et maximale une réservation peut avoir, et combien on peut en détenir en même temps.

<p><img src="images/user-workspace-availability--limits.fr.jpg" width="280"></p>

**Étapes**

1. Dans [Disponibilité](app:/availability), trouvez **Réservations simultanées par membre** et utilisez les boutons moins et plus.
2. Sous **Limites de réservation**, réglez **Horizon de réservation**, **Série la plus longue**, **Durée minimale** et **Durée maximale**.

**Bon à savoir**

- **Série la plus longue** est le nombre de jours après sa première réservation pendant lesquels une réservation récurrente peut durer (180 jours sauf si vous le changez). Une fin plus tardive est refusée.
- **Réservations simultanées par membre** est le nombre de réservations qui se chevauchent qu'un membre peut détenir. 1 garde une seule place à la fois.
- Une réservation se termine le jour où elle commence : une journée entière est donc le maximum.
- Le minimum ne peut pas dépasser le maximum, sinon aucune réservation ne serait acceptée. L'écran vous avertit.
- Chaque refus nomme la limite et sa valeur.

**Voir aussi:** [Règles de réservation](help:user.workspace.availability.policies)

<!-- anchor: user.features.processes -->
### Activer ou désactiver des processus entiers

**Public:** Propriétaire · Copropriétaire

Vous voulez une vue d'ensemble de ce que l'espace sait faire, et activer d'un coup tout un domaine. L'écran **Fonctionnalités** s'ouvre sur une carte par processus métier.

<p><img src="images/user-features-processes.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Fonctionnalités](app:/features). La vue **Processus** s'affiche.
2. Lisez chaque carte : son état, combien de sous-processus sont actifs et combien de fonctionnalités sont activées.
3. Ouvrez une carte et touchez **Activer** ou **Désactiver** pour le processus entier ou un sous-processus.
4. Lisez l'aperçu, puis confirmez.

**Bon à savoir**

- Une carte est **Active** quand toutes ses fonctionnalités marchent, **Partiel** quand certaines marchent, **Disponible** quand aucune n'est encore activée, et **À examiner** quand une fonctionnalité est activée mais attend un prérequis désactivé.
- Les pastilles **Tous**, **Actif**, **Disponible** et **À examiner** réduisent les cartes, et **Rechercher processus et fonctionnalités** atteint tout.
- L'aperçu liste ce qui est activé, ce qui est **Également nécessaires** venant d'un autre processus et ce qui est déjà activé. Désactiver quelque chose dont d'autres fonctionnalités ont besoin est refusé tant que vous n'avez pas choisi ce qu'elles deviennent.

**Voir aussi:** [Un interrupteur de fonctionnalité](help:user.features.switch)

<!-- anchor: user.features.switch -->
### Un interrupteur de fonctionnalité

**Public:** Propriétaire · Copropriétaire

Vous voulez activer ou désactiver une seule fonctionnalité.

<p><img src="images/user-features-switches.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Fonctionnalités](app:/features) et touchez **Interrupteurs**.
2. Trouvez la fonctionnalité avec **Rechercher une fonctionnalité**, ou réduisez la liste avec **Modifiées** ou **Maturité**.
3. Basculez son interrupteur.

**Bon à savoir**

- Activez une fonctionnalité et toutes ses parties apparaissent : l'onglet, le bouton, le lien. Désactivez-la et il n'en reste rien, pas même un lien enregistré.
- Une fonctionnalité qui en nécessite une autre se place sous elle avec **Nécessite** et indique **En attente de la fonction au-dessus** tant que la fonctionnalité parente est désactivée. Son propre choix est conservé.
- Activer une fonctionnalité peut aussi activer ce dont elle a besoin, même ailleurs dans la liste. Une seule question nomme d'abord le tout, et un oui l'active.
- Si une fonctionnalité que vous utilisez en nécessite une autre qui a été désactivée, une ligne de cette page propose de l'activer ou de désactiver aussi la fonctionnalité. Tant que vous n'avez pas choisi, tout fonctionne comme avant.
- Une fonctionnalité en **Alpha** vous demande d’abord de confirmer : elle peut changer et a des limites connues. Une fonctionnalité **Bêta** porte une petite marque et s’active aussitôt.
- Pour en activer plusieurs d’un coup, touchez **Activer ensemble**, cochez-les et touchez **Activer**. Toutes s’activent en une étape, avec ce dont elles ont besoin, ou aucune.
- Ce qui est déjà fait reste fait. Une facture émise pendant qu'une fonctionnalité était activée garde son contenu.

**Voir aussi:** [Activer ou désactiver des processus entiers](help:user.features.processes)

<!-- anchor: user.workspace.settings.business-kind -->
### Quel genre d’activité est-ce ?

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous tenez un studio, un cabinet ou un salon plutôt qu’un espace de coworking, et voulez que l’application s’y adapte. Le guide de mise en place le demande à sa première étape ; vous pouvez le changer ici plus tard.

<p><img src="images/user-workspace-settings--business-kind.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Espace](app:/workspace-settings?section=business), rubrique **Activité**.
2. Touchez **Quel genre d’activité est-ce ?**, choisissez un genre et, si l’activité est plusieurs choses, cochez d’autres genres en dessous (facultatif).
3. Lisez les listes **S’active** et **Se désactive**, décochez ce que vous ne voulez pas, puis touchez **Utiliser cela**. Si l’entreprise donne des cours ou des rendez-vous, la fiche demande aussi [Quelles séances proposez-vous ?](help:setup.kind.activities)

**Bon à savoir**

- Chaque genre reçoit ce qu’il faut pour son premier jour : les prestations avec leurs catégories et leurs prix, **Clients facturés**, les factures du mois et **Factures ponctuelles**, **Avoirs sur factures**, **Gestion de la TVA**, **Achats** et **Fournitures via les dépenses**. **Studio**, **Cabinet**, **Salon** et **Entreprise de services** reçoivent aussi le paiement en ligne, les messages et une page publique.
- Avec **Cours et rendez-vous**, les membres réservent les cours de l’emploi du temps ([Cours](help:user.sessions.booking)) et, avec **Rendez-vous**, une heure libre ([Rendez-vous](help:user.sessions.appointments)) ; vous pouvez aussi réserver pour un client ([Réserver pour un client](help:user.sessions.book-for-client)). Avec **Cartes de séances**, vous vendez les cartes, les essais et les séances uniques avec leur facture ([Cartes et abonnements](help:user.sessions.products)).
- Un genre sans places désactive tout ce qui concerne les places — sièges, plan, borne, salles. Ce qui reste figure sous **Reste activé**.
- Rien ne change avant **Enregistrer** ; **Annuler** laisse tout tel quel. Choisir un genre plus tard propose à nouveau et ne change jamais rien en silence.
- Une fonction pas encore stable n’est activée que si vous la cochez ; sinon activez-la plus tard dans **Fonctions**.
- Le coworking propose ses places, et désactiver les places ne supprime rien : réactivez-les et le plan et les réservations reviennent.

- **Indépendant** est pour une personne seule qui vend des services à des clients : il garde les lieux désactivés et active la facturation, les clients de facturation, les devis et les achats, jamais un prestataire, des messages ni une page publique.
- **Commerce** est pour une entreprise qui achète, tient en stock et vend des marchandises. Il garde les lieux désactivés et propose le stock (réception, sortie, lots par date, seuils de réapprovisionnement), les prestations comme catalogue, les achats et les commandes. Vous choisissez aussi le **type de commerce** — épicerie, boulangerie, boucherie, fleuriste, supérette, commerce de gros ou autre commerce : il change les mots et les exemples, jamais ce que fait l’application. Si vous vendez au poids, activez **Les marchandises se vendent au poids** dans les réglages du stock : un nouvel article est alors proposé en kilogrammes. La caisse (**Tickets de caisse**, **Sessions de caisse et clôture de journée**) est proposée à chaque commerce et activée en France, en Allemagne, en Espagne et au Royaume-Uni, les pays où l’application a une caisse ; les puces RFID sont offertes, jamais proposées.
- **Association** est pour un club, une association ou une coopérative. Elle garde les lieux désactivés et propose une cotisation par membre, les factures, les achats, les messages, les documents et les événements. Une dépense ou un paiement attend une décision ; qui est seul décide seul.
- Me nomme le type que chacune de vos activités a choisi, à côté de son pays et de sa devise.
- La même rubrique a la ligne **Icône de l’entreprise**, une image ou des lettres qui accompagnent son nom : voir [Icône de l’entreprise](help:user.workspace.settings.branding).

**Voir aussi:** [Fonctions](help:user.features.processes)

<!-- anchor: user.workspace.settings.country -->
### Pays

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que l'espace sache où il est établi. **Espace** présente la liste de ses rubriques : sur un ordinateur, la liste reste à côté de la rubrique que vous lisez ; sur un téléphone, la liste vient d'abord et une rubrique s'ouvre à sa place.

<p><img src="images/user-workspace-settings--country.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Espace](app:/workspace-settings?section=general), rubrique **Informations générales**.
2. Choisissez le **Pays**.
3. Touchez **Enregistrer** en bas.

**Bon à savoir**

- Le pays propose la devise et le fuseau horaire, et détermine les taux de TVA proposés.
- Dès que l'espace a émis un document ou enregistré de l'argent, le pays ne peut plus être changé : l'enregistrement indique « La devise et le pays sont figés dès que l'espace a émis un document ou enregistré de l'argent. Rien n'a été enregistré. »
- **Enregistrer** écrit tout le formulaire d'un coup. Si quelqu'un a modifié ces réglages entre-temps, rien n'est enregistré et ce que vous avez saisi reste à l'écran.

**Voir aussi:** [Devise et fuseau horaire](help:user.workspace.settings.currency-timezone)

<!-- anchor: user.workspace.settings.currency-timezone -->
### Devise et fuseau horaire

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que les prix et les jours soient comptés comme votre espace les compte.

<p><img src="images/user-workspace-settings--currency-timezone.fr.jpg" width="280"></p>

**Étapes**

1. Dans [Espace](app:/workspace-settings?section=general), sous **Informations générales**, choisissez la **Devise**.
2. Recherchez le **Fuseau horaire** et choisissez-le.
3. Touchez **Enregistrer**.

**Bon à savoir**

- La devise est proposée d'après le pays. Vous pouvez la changer tant que l'espace n'a émis aucun document ni enregistré d'argent ; ensuite, elle est figée.
- Le fuseau horaire n'est pas décoratif : un jour ouvré, une limite de demi-journée et un jour de fermeture sont tous comptés dedans, si bien qu'un membre à l'étranger voit la journée de l'espace plutôt que la sienne.

**Voir aussi:** [Pays](help:user.workspace.settings.country)

<!-- anchor: user.workspace.settings.language -->
### Langue de l'espace

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que les invitations et les documents parlent la langue de votre communauté.

<p><img src="images/user-workspace-settings--language.fr.jpg" width="280"></p>

**Étapes**

1. Dans [Espace](app:/workspace-settings?section=general), sous **Informations générales**, ouvrez **Langue de l'espace**.
2. Choisissez une langue, ou **Langue de l'app de l'expéditeur**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Les invitations sont écrites par défaut dans cette langue.
- Ce n'est pas la langue de votre propre application. Celle-ci ne change que ce que vous voyez, et se trouve dans vos réglages personnels.

**Voir aussi:** [Message d'invitation](help:user.workspace.settings.invitation-message)

<!-- anchor: user.workspace.settings.paper -->
### Papier des documents

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que vos factures et vos lettres s'impriment sur le papier qu'utilise votre pays.

<p><img src="images/user-workspace-settings--paper.fr.jpg" width="280"></p>

**Étapes**

1. Dans [Espace](app:/workspace-settings?section=general), sous **Informations générales**, ouvrez **Papier des documents**.
2. Gardez le papier usuel de votre pays, ou choisissez-en un autre qu'il permet.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Les États-Unis et le Canada impriment sur Lettre US ; les autres pays sur A4, sauf si vous choisissez Lettre US.
- En Suisse, seul l'A4 est proposé : une facture se termine par une section paiement imprimée sur A4.
- Sur Lettre US, l'adresse s'imprime pour une enveloppe à fenêtre américaine n° 10 (4 1/8 × 9 1/2 po, une fenêtre à gauche) : pliez la lettre en trois, le panneau d'adresse vers l'extérieur, et glissez-la au bas de l'enveloppe. Une fenêtre à gauche et une à droite désignent cette seule fenêtre ; le destinataire a la place de cinq lignes ; une adresse plus longue s'imprime en entier au début du texte, et la fenêtre reste vide.
- Une facture garde le papier de son émission. Changer de papier change les factures émises ensuite.
- Une lettre, une relance, un relevé ou un rapport s'imprime sur le papier choisi au moment où vous l'imprimez.
- Si l'espace passe dans un pays qui n'utilise pas le papier choisi, il suit le papier usuel de ce pays.

**Voir aussi:** [Pays](help:user.workspace.settings.country)

<!-- anchor: user.workspace.settings.master-data -->
### Données de base

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Les données de base sont les listes avec lesquelles votre entreprise est configurée et que ses sélecteurs lisent : les unités, les taux de TVA, les articles, les fournisseurs et le reste. **Données de base** montre chaque sorte en un seul endroit, par groupe. Chaque carte nomme la sorte, dit en une ligne ce qu’elle est et combien d’enregistrements elle contient, et ouvre l’écran qui la modifie.

**Étapes**

1. Dans [Espace](app:/workspace-settings?section=appearance), ouvrez **Données de base**, ou choisissez **Données de base** sous **Configurer l’espace** dans le menu.
2. Tapez dans **Rechercher** pour ne garder que les cartes dont le nom correspond.
3. Touchez une carte et modifiez ses enregistrements dans l’écran qu’elle ouvre.

**Bon à savoir**

- Vous ne voyez une carte que si vous pouvez ouvrir son écran : sa fonctionnalité est activée et vous détenez son autorisation.
- Un nombre qui ne peut pas être lu le dit, avec **Réessayer** ; il n’est jamais affiché comme 0.

**Voir aussi:** [Importer des données d’un fichier](help:user.money.from-file)

<!-- anchor: user.workspace.master-data.measures -->
#### Mesures et taxes

**Unités de mesure** avec leurs conversions, et **Taux de TVA**. Les unités sont toujours là, que la fonctionnalité **Unités de mesure** soit activée ou non.

<!-- anchor: user.workspace.master-data.catalogue -->
#### Catalogue de vente

**Articles**, **Groupes d’articles** et **Services** : ce que l’entreprise stocke et vend.

<!-- anchor: user.workspace.master-data.places -->
#### Emplacements et stock

**Emplacements**, où les marchandises sont rangées, et **Caisses** : les caisses du comptoir, chacune avec la disposition de ses touches, et **Appareils** : les terminaux de caisse, chacun relié par son code QR ou son code (voir [Appareils](help:user.workspace.settings.devices)).

**Salles des séances** : voir [Salles des séances](help:user.sessions.rooms).

<!-- anchor: user.workspace.master-data.partners -->
#### Partenaires

**Fournisseurs**, **Clients facturés** et **Groupes de clients**.

<!-- anchor: user.workspace.master-data.organisation -->
#### Organisation

**Sites** : les adresses de l’entreprise et les niveaux de chacune.

**Intervenants** : voir [Intervenants](help:user.sessions.practitioners).

**Séquences de numérotation** : comment chaque journal numérote ses documents (préfixe, date, chiffres, remise à zéro du compteur), quand la fonction **Séquences de numérotation** est active et que vous avez **Gérer les tarifs et règles de facturation**. La carte ouvre [Séquences de numérotation](app:/settings/number-sequences). Quand une série a presque épuisé ses chiffres, sa carte dit à partir de quel numéro il y en a un de plus.

**Politiques de conservation** et **Stockages de données**, quand l’entreprise tient ses registres de confidentialité (voir [Registres de confidentialité](help:user.workspace.settings.privacy-records)).

<!-- anchor: user.sessions.rooms -->
### Salles des séances

**Public:** Administrateur·rice · Propriétaire

Vous tenez les salles où se donnent vos séances : leur type et le nombre de personnes que chacune accueille.

**Étapes**

1. Ouvrez **Données de base** et touchez **Salles des séances**.
2. Touchez **Ajouter une salle**, donnez à la salle un nom, son **Type de salle** et sa **Capacité**, puis enregistrez.

**Bon à savoir**

- La carte apparaît quand la fonction **Cours et rendez-vous** est active et que vous pouvez gérer les prestations.
- Deux salles en service ne portent jamais le même nom. Une salle n'est jamais supprimée : retirez-la, et rétablissez-la depuis la liste des retirées.
- Le **Type de salle** est rapproché du type de salle demandé par une prestation ; laissez-le vide pour tout type. Choisissez-en un dans la liste ou créez-en un autre avec **Nouveau type** ; deux graphies du même mot sont un seul type.
- **Cette salle est un espace** indique quel étage, quelle salle, quelle table ou quelle **Salle de réunion** de votre plan elle est ; un cours dans cette salle et une réservation de ce lieu ne se chevauchent alors jamais.

**Voir aussi:** [Intervenants](help:user.sessions.practitioners)

<!-- anchor: user.sessions.practitioners -->
### Intervenants

**Public:** Administrateur·rice · Propriétaire

Vous tenez qui donne vos séances, les prestations de chacun et ses horaires.

**Étapes**

1. Ouvrez **Données de base** et touchez **Intervenants**.
2. Touchez **Ajouter un intervenant**, remplissez **Nom affiché** et **Quelques lignes de présentation**, et choisissez les **Prestations assurées**. Si la personne est peut-être déjà ici, le formulaire le dit : [Qui est déjà ici](help:user.members.already-here).
3. Ajoutez ses horaires et ses exceptions (ci-dessous), puis enregistrez.

**Bon à savoir**

- Seules les prestations proposées en séance peuvent être choisies : s'il n'y en a aucune, la fiche le dit.
- La page publique ne montre un intervenant qu'une fois qu'il y a consenti lui-même ; changer le nom ou les lignes redemande son accord.
- Un intervenant n'est jamais supprimé : retirez-le, et rétablissez-le depuis la liste des retirés. Avant cela, la tâche nomme les autres rôles que garde la personne ; voir [Rôles ici](help:user.members.roles-here).
- **Compte** relie la personne à son adhésion : ouvrez sa fiche, touchez **Modifier**, puis choisissez un membre actif qui n’est pas encore intervenant. Elle retrouve alors les cours qu’elle donne parmi les siens et en est avertie ; **Retirer le lien** y met fin, et les relevés confirmés pour elle restent les siens. C’est écrit aussitôt, sans **Enregistrer**, et demande le droit de gérer les services et le droit de gérer les membres.
- Un enseignant qui a sa propre entreprise dans l'application peut y être lié, avec son accord : ouvrez l'enseignant et utilisez **Entreprise liée** (pour le code, voir [Travailler avec une entreprise liée](help:user.money.customers.link)).

<!-- anchor: user.sessions.practitioners.hours -->
#### Horaires et exceptions

**Horaires de la semaine** : chaque ligne est un jour avec un début et une fin ; **Ajouter des horaires** ajoute le jour suivant sur la journée de travail de l'entreprise. **Exceptions aux horaires** : une date avec un début et une fin, et **Travaille à ces heures** activé pour des heures en plus ou désactivé pour des heures non travaillées. Deux lignes d'un même jour peuvent se toucher (9:00–12:00 et 12:00–14:00) mais jamais se chevaucher ; une exception a besoin de sa date. Une ligne qui enfreint une règle le dit sous elle, et rien n'est enregistré avant la correction.

**Pris ailleurs** : une personne qui enseigne chez vous peut faire savoir à votre établissement quand elle est prise dans un autre établissement du même serveur. Vous n’apprenez que le début et la fin, comme un temps d’absence : aucun rendez-vous n’est alors proposé, et aucun cours n’y est déplacé. D’un établissement d’un autre serveur, rien n’est connu, ce qui ne signifie jamais que la personne est libre. **Minutes nécessaires entre deux lieux** (de 0 à 240) : quand un cours déplacé laisse moins de temps, la planification dit que le temps pour venir est court. Continuez avec un motif, conservé avec la modification, ou revenez au brouillon. Les clients ne sont pas concernés.

<!-- anchor: user.sessions.practitioners.engagements -->
#### Engagements

Comment la personne travaille pour l'entreprise, chacun avec ses dates ; plusieurs peuvent courir en même temps. Touchez **Ajouter un engagement**, choisissez **Comment la personne travaille ici** — **Propriétaire**, **Salarié** (lié à un membre de l'entreprise), **Indépendant** ou **Mis à disposition par une autre entreprise** (chacun lié à l'un de vos fournisseurs) — et le jour où il commence **À partir du** ; **Terminer** en termine un aujourd'hui. Deux engagements d'un même type ne se chevauchent jamais, mais l'un qui se termine un jour et le suivant qui commence ce jour-là, si. Un indépendant ou une personne mise à disposition demande les **Achats** : tant qu'ils sont désactivés, ces deux choix sont grisés avec la raison. **Aussi salarié** ouvre le membre et **Aussi fournisseur** le fournisseur, pour qui peut les lire : le membre avec le droit sur la paie, le fournisseur avec le droit sur les achats. Une personne d'avant, ou sans engagement, se lit **Non indiqué**. Rien ici ne facture ni ne paie personne. Sous **Prestations de cet engagement**, un engagement peut nommer les prestations que la personne assure à ce titre — salariée pour les cours, indépendante pour les leçons particulières ; aucune choisie les couvre toutes. Pour les changer, terminez l'engagement et ajoutez-en un autre ce jour-là.

Un engagement peut aussi nommer des salles et des horaires, à l'ajout ou plus tard : touchez **Salles et horaires** sur l'engagement. Avec des **Salles** choisies, la personne ne donne de séances à ce titre que dans ces salles ; sans choix, dans **Toutes les salles**. Avec ses propres **Horaires de la semaine**, ce sont eux qui comptent pour les séances données à ce titre ; sinon, ceux de l'intervenant. La ligne de l'engagement nomme alors ses salles et indique **horaires propres**.

**Voir aussi:** [Salles des séances](help:user.sessions.rooms) · [Proposée en séance](help:user.money.services.session)

<!-- anchor: user.sessions.practitioners.waiting -->
#### Séances en attente d’un engagement

Sous les intervenants, les séances à venir dont l'engagement est à choisir. Une séance est donnée sous l'engagement de son intervenant en vigueur ce jour-là qui couvre sa prestation, et le prend d'elle-même quand il n'y en a qu'un ; **Non indiqué** ne compte que si aucun engagement indiqué ne la couvre. Une séance attend quand **Plusieurs engagements conviennent** — choisissez-en un sous **Donnée comme** —, quand son engagement a pris fin d'ici là (terminer un engagement liste ses séances à venir), ou quand **Aucun engagement ne couvre cette prestation ce jour-là** : modifiez alors les engagements de l'intervenant. Un choix fait par-dessus celui de quelqu'un d'autre est refusé et la liste est relue. Une séance terminée garde l'engagement sous lequel elle a été donnée, même s'il prend fin plus tard. Le vendeur d'une séance est toujours l'entreprise ; rien ici ne facture ni ne paie personne.

<!-- anchor: user.sessions.timetable -->
### Emploi du temps

**Public:** Administrateur·rice · Propriétaire

Vous mettez vos cours une fois dans la semaine ; leurs séances sont créées pour les semaines à venir.

**Étapes**

1. Ouvrez **Données de base** et touchez **Emploi du temps**.
2. Touchez **Ajouter un cours à la semaine**, choisissez le **Cours** ou **Nouveau cours** (voir [Votre premier cours](help:user.sessions.timetable.first)), les **Enseignants et organisateurs** (ou l'**Intervenant**, quand une seule personne mène chaque cours), la **Salle** ou **Pas encore de salle**, et le **Jour**. Réglez l'**Heure de début**.
3. Vérifiez **Durée en minutes** et **Nombre de places** (repris du cours) et le **Premier jour**, puis enregistrez : la page dit combien de séances ont été créées.

**Bon à savoir**

- L'emploi du temps est une semaine qui vaut pour toutes. Affichez-le en calendrier, **Par salle**, **Par intervenant** ou en **Liste**. Un appui sur un cours l'ouvre, un appui sur un créneau libre y ajoute un cours. Les semaines à l'avance et les jours de fermeture figurent au-dessus.
- Faites glisser un cours vers un autre jour ou une autre heure, tirez sur sa fin, ou faites-le glisser vers une autre salle ou un autre intervenant. C'est enregistré aussitôt pour toutes les dates à venir, et **Annuler** le défait. Un cours donné à une seule date figure dans le Calendrier, sous **Cours**.
- Aucune séance n'est créée un jour de fermeture ni un jour férié ; un cours du samedi ou du dimanche est créé comme les autres.
- Touchez la ligne du haut qui dit combien de semaines à l'avance, puis **Semaines à l'avance**, pour changer combien de semaines à l'avance les séances sont créées ; chaque heure, les suivantes s'ajoutent.
- Un intervenant ou une salle déjà occupés à cette heure sont refusés, et le message nomme le jour.
- Sous **Plus**, **Quand l'heure change ce jour-là** décide d'une heure que le changement d'heure saute ou répète : **Heure d'avant le changement** ou **Heure d'après le changement**.
- Retirer une ligne enlève ses séances que personne n'a réservées ; une séance réservée reste telle quelle. **Retirés** liste ces cours, pour les rétablir.
- Quand vous planifiez un cours que vous donnez et que vous n'avez pas encore accepté d'être nommé, le formulaire du cours le demande une fois : **Montrer mon nom aux clients**. Vous seul pouvez accepter.

**Voir aussi:** [Planifier les cours dans le Calendrier](help:user.sessions.planner) · [Intervenants](help:user.sessions.practitioners) · [Salles des séances](help:user.sessions.rooms)

<!-- anchor: user.sessions.timetable.first -->
#### Votre premier cours

Un studio qui n'a encore ni cours, ni enseignant, ni salle met son premier cours à l'emploi du temps avec un seul formulaire.

1. Dans **Emploi du temps**, touchez **Ajouter un cours à la semaine**. **Nouveau cours**, **Vous** et **Pas encore de salle** sont déjà choisis.
2. Remplissez le **Nom du cours** et son **Prix**. Sous le prix figure ce que paie un client.
3. Touchez chaque **Jour** où le cours a lieu et réglez l'**Heure de début**.
4. Vérifiez **Durée en minutes** (60) et **Nombre de places** (12, ou autant que la salle en contient si elle en contient moins), puis touchez **Enregistrer**.

- Plusieurs jours sont enregistrés en une fois, tous à la même heure. Chaque jour figure ensuite seul à l'emploi du temps : ouvrez-le pour ne modifier que ce jour.
- Le cours fait alors partie de vos **Services**, et la personne qui le donne de vos **Intervenants**. **Vous** relie votre propre compte ; les clients ne lisent votre nom qu'une fois que vous l'acceptez.
- Avec **Pas encore de salle**, le cours peut être réservé : l'emploi du temps et le Calendrier le disent, et les clients ne lisent aucun lieu. Ouvrez-le plus tard et choisissez la **Salle**.
- Si un jour ne peut pas être enregistré, parce que l'enseignant ou la salle est pris, rien n'est enregistré et le formulaire garde ce que vous avez saisi.

**Voir aussi:** [Proposée en séance](help:user.money.services.session) · [Intervenants](help:user.sessions.practitioners) · [Salles des séances](help:user.sessions.rooms)

<!-- anchor: user.sessions.timetable.course -->
#### Un cycle dans l'emploi du temps

Un cycle est une suite de séances que l'on réserve et que l'on règle comme un tout : six lundis soir pour un seul prix, par exemple.

1. Proposez la prestation en **Un cycle** (voir [Proposée en séance](help:user.money.services.session)).
2. Dans **Emploi du temps**, touchez **Ajouter un cours à la semaine** et choisissez cette prestation. Le formulaire demande alors aussi le cycle.
3. Remplissez **Titre du cycle** et **Nombre de séances**.
4. Dans **Prix de ce cycle**, indiquez ce que coûte le cycle entier. Laissé vide, il coûte ce que coûte sa prestation.
5. Réglez le jour, l'heure et le **Premier jour**, puis enregistrez.

- Le cycle a une séance par semaine à partir de son premier jour. Un jour de fermeture est sauté : le cycle garde son nombre de séances.
- Le cycle compte au moins autant de séances qu'il y en a déjà eu ou qu'il y en a de réservées.
- Un nouveau prix vaut pour qui réserve ensuite. Qui a réservé garde le montant accepté.

**Voir aussi:** [Réserver un cycle](help:user.sessions.course) · [Liste d'appel](help:user.sessions.roster)

<!-- anchor: user.sessions.timetable.leaders -->
#### Enseignants et organisateurs

Plusieurs personnes peuvent mener un cours ensemble : des enseignants, qui le donnent, et des organisateurs, qui accueillent les participants et pointent leur arrivée.

1. Dans **Emploi du temps**, ouvrez le cours et allez à **Enseignants et organisateurs**.
2. Sous **Ajouter**, touchez la personne. Qui donne ce cours arrive comme enseignant, toute autre personne comme organisateur.
3. Choisissez **Enseignant** ou **Organisateur** à côté de chaque nom et réglez l'ordre avec les flèches. En premier se trouve un enseignant : il **Mène le cours**.
4. Enregistrez.

- Les personnes qui réservent lisent les noms dans cet ordre, ceux des personnes qui ont accepté d'être nommées.
- Dans le Calendrier, sous **Cours**, un cours nomme toutes les personnes qui l'animent, la personne responsable en premier.
- Un organisateur trouve le cours parmi les siens, lit sa liste d'appel et pointe les arrivées. La note du cours et les fiches des clients restent aux enseignants.
- Une date peut avoir ses propres personnes et ses propres places : touchez le cours dans le Calendrier, sous **Cours**, changez **Enseignants et organisateurs** ou **Nombre de places**, touchez **Ajouter au brouillon**, puis **Publier**. **Reprendre les enseignants et organisateurs du planning** et **Reprendre les places du planning** rendent à la date ce que dit l'emploi du temps.
- Pour fermer une date à la réservation, mettez son **Nombre de places** au nombre déjà réservé. Personne d'autre ne peut réserver, et qui le demande attend une place.

**Voir aussi:** [Intervenants](help:user.sessions.practitioners) · [Liste d'appel](help:user.sessions.roster)

<!-- anchor: user.sessions.planner -->
### Planifier les cours dans le Calendrier

**Public:** Administrateur·rice · Propriétaire

Une semaine n'est pas comme les autres : un enseignant est absent, une salle est prise, un cours s'ajoute. Modifiez-la dans le Calendrier ; qui réserve n'en voit rien avant votre publication.

**Étapes**

1. Ouvrez le [Calendrier](app:/calendar) et choisissez **Cours**. Affichez les jours en calendrier, **Par salle**, **Par intervenant** ou en **Liste**.
2. Faites glisser un cours vers son nouveau jour, sa nouvelle heure, sa nouvelle salle ou son nouvel intervenant. Le Calendrier demande si seule cette date change, ou chaque semaine à partir d'elle.
3. Touchez un créneau libre, ou **Nouveau cours**, pour en ajouter un. Touchez un cours pour changer ses personnes ou ses places à cette date, ou pour choisir **Annuler cette date**.
4. Chaque modification figure dans le brouillon, sous les jours. Touchez **Vérifier** pour lire les modifications ou en retirer une, puis **Publier**.

**Bon à savoir**

- Qui a réservé la date que vous déplacez suit le cours et en est informé une fois, sauf si les **Avis de séance** sont désactivés. Sous **Vérifier**, vous pouvez choisir autrement : **Garder le cours tel quel**, **Le déplacer avec les personnes inscrites** ou **L’annuler pour les personnes inscrites**, ce qui rend ce qui a payé leur place. Une modification pour chaque semaine laisse telles quelles les dates déjà réservées.
- **Publier** applique toutes les modifications ou aucune : si l'une ne convient plus, le brouillon reste et la nomme. Ensuite, une liste nomme les cours réservés qui ont été gardés, déplacés ou annulés, et chaque date qui n'a pas été modifiée parce que sa salle est prise.
- Un cours qui a commencé reste tel quel, avec ses personnes et ce qui a payé leur place, et aucun cours n'est mis à une heure passée : **Vérifier** le nomme, avec son jour et son heure, avant que vous ne publiiez.
- **Copier la semaine dernière** ajoute chaque cours de la semaine précédente que l'emploi du temps ne ramène pas de lui-même. Un cours déjà copié n'est pas copié de nouveau.
- **Par projet** donne à chaque projet une ligne avec son travail daté ; un appui ouvre le projet. C'est proposé à qui émet des factures depuis les Ventes.

**Voir aussi:** [Emploi du temps](help:user.sessions.timetable) · [Réserver une salle](help:user.sessions.reserve-room) · [Jour, semaine, mois et liste dans le Calendrier](help:user.reserve.calendar-views)

<!-- anchor: user.sessions.products -->
### Cartes et abonnements

**Public:** Administrateur·rice · Propriétaire

Vous tenez ce que votre entreprise vend pour payer ses séances : une carte de plusieurs séances, un essai, une séance unique ou un abonnement.

**Étapes**

1. Ouvrez **Données de base** et touchez **Cartes et abonnements**.
2. Touchez **Ajouter un produit** et choisissez son type : **Carte**, **Essai**, **Séance unique** ou **Abonnement**.
3. Donnez-lui un nom et ce qu'il donne : pour une carte ou un essai, ses **Séances** et le nombre de jours où il est **Valable** à partir de l'activation ; pour un abonnement, les **Séances permises** (illimitées, par semaine ou par mois). Les nombres sont déjà remplis : une carte comme la première en vente, par ordre de nom, sinon 10 séances et 180 jours ; un essai ou une séance unique, 1 séance et 30 jours. Un nombre que vous avez saisi reste quand vous changez le type.
4. Indiquez son **Prix**, TVA comprise ; le montant hors TVA s'affiche dessous. Choisissez les **Catégories de services couvertes** (aucune : tous les services en séance) et, si la caisse le vend, l'article sous lequel il est **Vendu en caisse**. Enregistrez.

**Bon à savoir**

- La carte apparaît quand la fonction **Cartes de séances** est active et que vous pouvez gérer les prestations.
- Avec le **Catalogue des abonnements et carnets** activé, cette page est le catalogue limité à ce qui se compte en séances, et les carnets et abonnements du studio s'y modifient.
- Quand l'une de vos catégories de services est une [activité](help:user.money.service.categories.activity), les cartes sont réunies sous l'activité à laquelle elles servent : à la vente, à l'achat d'une place dans un cours, et sur cette page, que le catalogue soit activé ou non. Une carte pour plus d'une activité figure sous **Plusieurs activités**, une carte pour tout sous **Toutes les activités**.
- Une modification vaut pour la prochaine vente. Ce qu'une personne détient déjà garde les conditions de sa vente.
- Deux produits actifs ne sont jamais vendus comme le même article de caisse.
- Si quelqu'un a modifié le produit depuis que vous l'avez ouvert, votre modification est refusée et la liste est relue.
- Un produit n'est jamais supprimé : touchez **Retirer** pour ne plus le vendre, et **Rétablir** depuis la liste **Retirés**.

**Voir aussi:** [Salles des séances](help:user.sessions.rooms)

<!-- anchor: user.sessions.booking -->
### Cours

**Public:** Membre · Administrateur·rice · Propriétaire

Vous réservez une place dans les cours des prochaines semaines (8, sauf si l'entreprise fixe un autre nombre), vous inscrivez sur la liste d'attente d'un cours complet, et annulez.

[Simulation en anglais](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=fr-class) · Léa réserve une des douze places. Comparez sa confirmation dans son espace personnel avec les onze places encore disponibles pour le studio.

**Étapes**

1. Ouvrez **Cours**. Les cours à venir figurent en liste, jour par jour ; choisissez **Semaine** ou **Mois** et **Calendrier** pour les voir sur leurs heures. Chacun nomme sa salle, qui l'anime et le nombre de places restantes, ou de personnes en attente. Un cours animé par plusieurs personnes nomme toutes celles qui ont accepté d'être nommées, la personne responsable en premier ; si aucune ne l'a accepté, vous lisez **Intervenant non communiqué**. **Filtres** réduit la liste à un cours, un intervenant ou un niveau. Un cours payant affiche son prix avec sa TVA, ou **Couvert par votre carte** quand quelque chose que vous possédez le paie ; un cours gratuit ne dit rien sur l'argent.
2. Touchez **Réserver** pour une place, ou **Liste d'attente** quand le cours est complet. Le message qui suit propose **Annuler** tant que rendre la place ne coûte rien.
3. Pour venir à une autre date, touchez le cours, puis **Changer de date**, puis **Choisir cette date** à côté de celle que vous voulez.
4. Pour rendre une place, touchez **Annuler la réservation** ; sur la liste d'attente, **Quitter la liste**.

**Bon à savoir**

- Si rien de ce que vous possédez ne paie le cours, la réservation est refusée et le message dit ce que coûte le cours. Tant que l'entreprise vend une carte pour ce cours, **Acheter cette place** se trouve à côté du message. Quand les prix n'ont pas pu être lus, la page le dit et n'en affiche aucun ; vous pouvez réserver quand même.
- Quand une place se libère, la première personne en attente la prend. S'il faut d'abord payer, la place lui est réservée un moment : **Prendre la place** la réserve ; passé ce délai, elle va à la personne suivante.
- **Changer de date** mène à une autre date du même cours où il reste une place, et emporte ce qui l'a payée. Votre place reste la vôtre jusqu'à ce que la nouvelle le soit. C'est proposé tant que l'annulation est sans frais.
- Une annulation après le délai de l'entreprise est tardive : on vous le demande d'abord, et selon la règle de l'entreprise la séance utilisée peut rester décomptée. Une réservation garde la règle sous laquelle elle a été faite.
- Si la réponse n'arrive pas, **Renvoyer** est sans risque : rien n'est réservé deux fois.
- **Annuler la réservation** et **Quitter la liste** demandent d'abord et nomment le cours ; **Garder ma place** ne change rien.
- Avec un lecteur d'écran, chaque bouton nomme son cours : son jour, son heure, sa salle et son intervenant.
- Un cycle se réserve en entier : toutes ses séances, ou aucune ([Réserver un cycle](help:user.sessions.course)).

<!-- anchor: user.sessions.course -->
### Réserver un cycle

**Public:** Membre · Administrateur·rice · Propriétaire

Vous réservez un cycle comme un tout : un seul bouton vous donne une place à chaque date à venir, pour un seul prix.

**Étapes**

1. Ouvrez **Cours** et trouvez une séance du cycle. Son bouton est **Réserver le cycle**.
2. Touchez-le. La fenêtre nomme le cycle, chaque date à venir et le prix du cycle entier.
3. Touchez **Réserver le cycle** dans la fenêtre : chaque date est réservée. Un cycle sur demande propose **Demander le cycle**, qui envoie une seule demande pour toutes ses dates.
4. Pour renoncer au cycle, touchez **Annuler le cycle**.

**Bon à savoir**

- Une séance d'un cycle se réserve avec le cycle, pas seule. Quand une date est complète, le message la nomme et le cycle n'est pas réservé : il faut une place à chaque date. Un cycle n'a pas de liste d'attente.
- Le prix est dû une fois, pour le cycle entier, et le studio le règle avec vous par une seule facture. Une carte ne paie pas un cycle. Si le cycle a déjà commencé, vous réservez les dates encore à venir au prix entier.
- Vous pouvez annuler jusqu'au délai de la première séance réservée avec le cycle : vous ne devez alors rien, et une facture déjà émise fait l'objet d'un avoir. Après ce délai, la règle de l'entreprise pour les annulations tardives décide du montant entier ; une fois cette première séance commencée, vos places à venir sont libérées et le montant reste dû.
- Renoncer à un seul soir libère votre place ce soir-là et ne change aucun montant. Si l'entreprise annule un soir parmi plusieurs, elle règle cela avec vous.

**Voir aussi:** [Cours](help:user.sessions.booking) · [Demander à participer à un cours](help:user.sessions.requests)

<!-- anchor: user.sessions.requests -->
### Demander à participer à un cours

**Public:** Membre · Administrateur·rice · Propriétaire

Certains cours se rejoignent sur demande : vous demandez, et le studio accepte ou refuse.

**Étapes**

1. Ouvrez **Cours**. Un cours sur demande affiche **Sur demande** sous ses places, et son bouton est **Demander à participer**.
2. Touchez **Demander à participer**, écrivez un **Message (facultatif)** pour la personne qui décide, puis touchez **Envoyer la demande**.
3. Le cours affiche alors **En attente du studio**. Pour reprendre la demande, touchez **Retirer** et confirmez par **Retirer** ; **La garder** ne change rien.

**Bon à savoir**

- Une demande en attente ne réserve aucune place. Acceptée, votre place est réservée, les règles du cours et ce qui la paie étant vérifiés à nouveau, et vous en êtes informé. Si le cours est complet à ce moment-là, l’acceptation est refusée et la demande continue d’attendre, ou vous passez en liste d’attente, selon le réglage de l’entreprise (**Cours : accepter une demande quand c’est complet**).
- Les demandes se clôturent 24 heures avant le début, sauf réglage contraire (**Cours : clôture des demandes avant le début**) ; une demande encore en attente expire alors.
- Le message contient au plus 280 caractères, sauf réglage contraire (**Cours : longueur du message d’une demande**) ; à 0, aucun message n’est proposé.
- Une demande non acceptée l’indique sur le cours, avec le motif s’il a été donné ; vous pouvez demander à nouveau.
- Un cycle se demande une fois, pour toutes ses séances, avec **Demander le cycle** ([Réserver un cycle](help:user.sessions.course)).
- Si la réponse n’arrive pas, envoyez à nouveau : la demande n’est jamais envoyée deux fois.

**Voir aussi:** [Cours](help:user.sessions.booking)

<!-- anchor: user.sessions.held -->
### Mes cartes et abonnements

**Public:** Membre · Administrateur·rice · Propriétaire

Vos cartes, cours d'essai, séances à l'unité et abonnements dans l'entreprise où vous êtes : ce qu'il reste et jusqu'à quand, et vos abonnements mensuels.

**Étapes**

1. Ouvrez **Cours** et touchez **Mes cartes et abonnements**, ou choisissez-le dans le menu à trois points de [Mes finances](app:/me/data?view=finances).
2. Chaque carte montre les séances restantes sur celles vendues, et le jour jusqu'auquel elle est valable ; un abonnement avec un quota montre les séances utilisées cette semaine ou ce mois-ci.
3. Sous **Abonnements mensuels**, chacun montre son prix par mois, le mois en cours, le prochain mois facturé, et le jour où une suspension, une résiliation ou une fin prend effet. **Mettre fin à l'abonnement** l'arrête avec le mois en cours, sans raison à donner ; la question indique le dernier jour.

**Bon à savoir**

- Ce que vous détenez garde les conditions de sa vente : un changement ultérieur du produit n'y change rien.
- Une carte vendue et pas encore payée affiche **En attente de son paiement** ; elle paie une séance une fois son paiement réglé.
- Des dates de gel repoussent la fin d'une carte d'autant de jours ; une séance à ces dates n'est pas payée par elle.
- Pour suspendre ou résilier un abonnement, adressez-vous à l'entreprise : elle fait le changement, et la facturation le suit.

<!-- anchor: user.sessions.withdrawal -->
### Se rétracter d’un abonnement acheté en ligne

**Public:** Membre · Administrateur·rice · Propriétaire

Envoyez un avis de rétractation pour un abonnement acheté en ligne, et lisez ce qu’il en est advenu.

**Étapes**

1. Avant l’achat, la fenêtre indique jusqu’à quand un avis peut être envoyé ici pour l’abonnement, qu’aucun délai n’est enregistré, ou qu’un seul cours à date fixe est exclu.
2. Ouvrez **Cours**, puis **Mes cartes et abonnements**, ou l’annuaire des cours dans **Moi** si vous n’êtes pas membre. **Abonnements achetés en ligne** liste vos abonnements.
3. Touchez **Se rétracter de cet achat**, lisez ce qui est annulé, ajoutez un message si vous le souhaitez, puis touchez **Envoyer l’avis**.
4. La fenêtre montre quand l’avis a été reçu, ce qui a été rendu et ce qui reste ouvert. Le même texte reste sous **Abonnements achetés en ligne**.

**Bon à savoir**

- Les cours réservés à venir que l’abonnement paie sont annulés. Les cours suivis, manqués ou annulés trop tard restent utilisés, selon les règles de l’entreprise.
- Ce qui n’a pas été utilisé est crédité par un avoir. L’application ne transfère pas d’argent : l’entreprise indique si la somme est remboursée ou gardée comme crédit.
- Si aucun délai n’est enregistré, votre avis est conservé et votre abonnement reste inchangé jusqu’à la décision de l’entreprise.
- Pour l’entreprise : les avis ouverts figurent sur l’écran des paiements à rapprocher, et chacun sur sa facture. La personne qui gère la facturation les règle ; accepter un avis ou réessayer son crédit demande aussi le droit d’émettre des factures.

<!-- anchor: user.sessions.notices -->
### Avis que je reçois

**Public:** Membre · Administrateur·rice · Propriétaire

Quand le commerce envoie les avis de séance, vous êtes averti dans votre compte et par notification pour les cours que vous réservez : la réservation confirmée, un rappel avant le début, une place gardée pour vous depuis la liste d’attente, un cours annulé.

**Étapes**

1. Ouvrez **Cours** et touchez **Avis que je reçois**.
2. Activez ou désactivez **Quand une réservation est confirmée** ou **Un rappel avant le début de la séance**. Chaque interrupteur est enregistré aussitôt.
3. Touchez une entrée de votre compte pour ouvrir le cours dont elle parle.

**Bon à savoir**

- Une place gardée pour vous et un cours annulé sont toujours signalés : ils changent ce que vous avez à faire ou ce que vous avez payé.
- Une notification ne dit jamais quel cours, quand ni où ; l’entrée de votre compte le dit.
- Un rappel est vérifié à nouveau juste avant son envoi : un cours déplacé, annulé ou que vous avez annulé n’en envoie aucun, pas plus qu’un rappel désactivé après la réservation.
- Le commerce fixe combien de temps avant un cours vient le rappel, dans ses réglages (Cours : rappeler à qui a réservé) ; 0 n’en envoie aucun.
- Si une notification ne peut pas atteindre votre téléphone, l’entrée de votre compte reste, et votre réservation n’est pas touchée.
- Si vous animez des cours, trois interrupteurs de plus apparaissent : quelqu’un réserve un de vos cours après sa limite d’annulation, quelqu’un annule sa place après elle, et un de vos cours annulé faute d’inscrits. Chaque entrée ouvre les participants du cours. Vous n’êtes pas averti de ce que vous avez fait vous-même, et quand un autre animateur reprend un cours, ses avis ne sont plus pour vous.
- Si le commerce vend des cartes, un interrupteur de plus apparaît : **Ma carte arrive à échéance**. Une carte, un essai ou un abonnement vendu pour une durée est signalé une fois dans votre compte et par notification quand son dernier jour approche, avec son nom et ce jour ; l’entrée ouvre vos cartes et abonnements, où vous la renouvelez. Rien n’est signalé si vous l’avez renouvelée, si elle a été prolongée ou épuisée, ou si un abonnement en cours la renouvelle. Le commerce fixe combien de jours avant dans ses réglages (Cours : prévenir qu’une carte arrive à échéance) ; 0 ne prévient personne.

<!-- anchor: user.sessions.appointments -->
### Prendre rendez-vous

**Public:** Membre · Administrateur·rice · Propriétaire

Quand le commerce propose des rendez-vous (un massage, un cours particulier), vous en prenez un sur un créneau libre d’un praticien : une prestation, un praticien ou n’importe qui, un jour et l’un des créneaux libres.

**Étapes**

1. Ouvrez **Cours** et touchez **Prendre rendez-vous**.
2. Sous **Quoi**, choisissez la prestation ; sous **Avec qui**, un praticien ou **N’importe qui**.
3. Choisissez un **Jour**, puis l’un des **Créneaux libres**, et touchez **Réserver**.

**Bon à savoir**

- Les créneaux libres viennent des horaires du praticien, moins ce qui est déjà réservé, avec le temps que la prestation garde libre avant et après. Le commerce fixe ces temps et l’intervalle entre deux créneaux dans ses réglages (Rendez-vous : intervalle entre les créneaux, temps gardé libre avant, temps gardé libre après) ; une prestation peut fixer les siens sur sa fiche, sous **Temps du rendez-vous**.
- Quand une prestation demande un acompte (une part de son prix, fixée par l’entreprise ou sur la fiche de la prestation sous **Temps du rendez-vous**), la réservation garde le créneau et émet la facture d’acompte. Le créneau est gardé pendant la durée fixée par l’entreprise (30 minutes sauf réglage contraire) et cette durée se termine avant la fin de l’annulation gratuite. Payez la facture depuis vos finances : **Payer** sur la confirmation les ouvre. Payé en entier à temps, le rendez-vous est confirmé.
- S’il n’est pas payé à la fin de cette durée, le créneau redevient libre et la facture d’acompte est annulée par un avoir : vous ne devez rien. L’argent qui arrive malgré tout reste votre crédit auprès de l’entreprise, qui indique s’il a été remboursé ou gardé en crédit ; le rendez-vous ne revient pas.
- Un acompte n’est demandé que là où le pays de l’entreprise le facture (aujourd’hui la France et le Royaume-Uni) ; ailleurs, une prestation qui en demande un ne peut pas être réservée et sa fiche dit pourquoi. Un créneau trop proche de la fin de son annulation gratuite n’est pas gardé pour un acompte, et vous avez au plus autant d’acomptes impayés que l’entreprise le permet (Rendez-vous : acomptes impayés qu’une personne peut avoir, un sauf réglage contraire).
- Pour l’entreprise : un acompte payé après la fin de sa réservation apparaît en haut de **Paiements à rapprocher**, où la personne qui gère la facturation le marque **Remboursé** ou **Gardé en crédit**.
- Quand une salle est aussi un espace que les membres réservent (un bureau, une table), un créneau n’y est proposé que si personne n’a réservé cet espace, le niveau où il se trouve ou une place à l’intérieur, à ce moment-là. Une autre salle libre du même type propose toujours le créneau.
- **N’importe qui** donne le créneau au premier praticien qui l’a, dans un ordre fixe. Seuls les praticiens qui ont accepté d’être affichés sont nommés.
- Si quelqu’un d’autre a réservé le même créneau juste avant vous, vous en êtes averti et les **Créneaux libres suivants** vous sont proposés : touchez-en un pour le choisir.
- Si la connexion tombe pendant la réservation, touchez **Renvoyer** : vous n’êtes jamais réservé deux fois.
- Votre rendez-vous apparaît ensuite dans **Cours** comme un cours d’une personne. Tant que dure l’annulation gratuite, **Déplacer** à côté ouvre les créneaux libres de la même prestation : choisissez-en un et touchez **Déplacer au**. Un acompte, payé ou encore réservé, et le prix suivent le rendez-vous, et l’ancien créneau redevient libre.
- **Annuler** libère le créneau. Annulé à temps, un acompte payé est rendu par un avoir ; un acompte impayé est annulé par un avoir, comme à la fin de sa réservation. Annulé après l’annulation gratuite, ou si vous ne venez pas, les règles de la prestation peuvent conserver l’acompte : le commerce le traite comme son propriétaire l’a choisi.
- Une fois le rendez-vous passé, le reste du prix (le prix moins l’acompte) vous est facturé, en citant la facture d’acompte ; les deux font le prix.
- Avant la réservation, la page montre le prix, la durée, le praticien et l’acompte (en France, les arrhes) avec l’heure jusqu’à laquelle le payer. Avant une annulation, la question dit si la somme versée est rendue ou gardée, et pourquoi, ou que l’établissement peut facturer le prix.
- Pour l’établissement : un rendez-vous honoré sans acompte figure avec son prix parmi ce qui vous attend, jusqu’à sa facturation depuis sa page. Un rendez-vous manqué ou annulé tardivement y figure aussi, si les règles de la prestation le font payer, et sa facture dit lequel des deux c’était. Les rendez-vous à partir du 1er janvier 2027 sont ainsi proposés à la facturation ; les plus anciens restent comme ils sont.
- Pour le commerce : sous **Valeurs des réglages**, au-dessous des réglages des rendez-vous et tant qu’un acompte est demandé (par le commerce ou par une de ses prestations), **Acomptes conservés sur une annulation tardive** fixe le traitement d’un acompte conservé : conservé tel que facturé, annulé par un avoir avec une indemnité d’annulation hors champ de la TVA, ou rendu par un avoir. Le traitement suggéré pour votre pays est présélectionné ; confirmez-le avec votre comptable, puis touchez **Confirmer ce choix**. Tant que ce n’est pas fait, tout acompte est rendu. L’historique des réglages garde qui l’a choisi et quand. Un avoir se règle avec la personne comme tout avoir (remboursé, ou imputé sur une facture) ; rien n’est remboursé automatiquement.
- Dans **Moi**, un rendez-vous apparaît comme tel, à côté de vos cours et de vos places. Un assistant que vous avez connecté peut prendre un rendez-vous pour vous, selon les mêmes règles.

<!-- anchor: user.members.client-records -->
### Tenir le dossier client d’un client

**Public:** Membre · Administrateur·rice · Propriétaire

Le dossier client d’un client garde des notes sur lui pour une finalité, et les consentements qu’il a donnés. Il se trouve sur la fiche du membre, onglet **Dossier client**, et sur la fiche d’un client facturé, sous **Dossiers clients**.

**Étapes**

1. Ouvrez le client, puis **Dossier client**.
2. Touchez **Nouveau dossier**, dites à quoi il sert, puis **Enregistrer**.
3. Ouvrez le dossier et touchez **Ajouter une note** ; touchez une note pour la corriger.
4. Touchez **Enregistrer un consentement** : la finalité, la version du document, la décision et, si vous l’enregistrez pour le client, où il l’a donné.

**Bon à savoir**

- Un praticien lit le dossier d’un client tant qu’un rendez-vous avec lui est à venir, et quelques mois après le dernier ; l’étape de configuration **Dossiers clients : délai de lecture** fixe combien. Un rendez-vous compte quand quelqu’un d’autre l’a réservé, ou quand le client y est venu.
- Au-delà, seule l’attribution par l’administrateur des dossiers ouvre le dossier. Une note marquée sensible n’est lue que par son auteur, un praticien attribué et l’administrateur.
- Une correction n’écrase jamais : chaque version reste. Si quelqu’un a modifié la note depuis que vous l’avez ouverte, vous en êtes averti et la rouvrez.
- Chaque ouverture d’un dossier est enregistrée. Une page que vous ne pouvez pas ouvrir dit seulement qu’elle vous est fermée.
- Un consentement couvre la version du document qu’il nomme ; une nouvelle version se demande à nouveau. Un retrait est une nouvelle décision, et les précédentes restent.
- **Qui a lu le dossier de ce client** ouvre une liste : qui a ouvert quelque chose, quand, pour quel motif, ce qui a été ouvert et combien de versions de notes, le plus récent d’abord ; touchez une ligne pour voir ce que cette personne a lu. Seules les personnes ayant le droit **Voir qui a lu les dossiers clients** la voient : le propriétaire, et ceux à qui il le donne sur la page des rôles. La liste ne dit jamais ce que contient un dossier et n’en ouvre aucun.
- L’administrateur des dossiers peut **Exporter le dossier pour le client**, par exemple quand le client le demande. Indiquez le motif : il est conservé, et le client peut le lire dans l’export de ses propres données. Le fichier (JSON) contient les dossiers, chaque version des notes, les consentements et les attributions. Il laisse de côté, en le disant, si l’entreprise doit garder un dossier plus longtemps et qui l’a lu. Chaque export figure dans la liste de qui a lu.
- Un fichier exporté, imprimé ou transmis se trouve hors de DesKilo : ce qui est modifié ou supprimé ici plus tard ne change pas ces copies.

<!-- anchor: user.members.client-record-disposal -->
### Éliminer des dossiers clients

**Public:** Administrateur·rice · Propriétaire

La page s’adresse à la personne qui administre les dossiers clients, tant que ces dossiers sont activés. La ligne « Dossiers clients arrivés au terme de leur politique » se trouve sur la page des membres et sur la page de confidentialité.

Un dossier arrivé au terme de sa politique de conservation est **échu**. La page liste ce qui l’est aujourd’hui, selon le jour de l’établissement : de qui parle le dossier, son type, sa date de création, la politique et la version sous lesquelles il est conservé, ce qui en sera fait et depuis quand il est échu. Elle ne montre jamais le contenu d’un dossier. Quand une adhésion a été effacée, les dossiers sur cette personne sont échus eux aussi.

**Ce que fait chaque action**

- **Rendu anonyme :** le contenu et le lien avec le client sont retirés. D’un dossier rendu anonyme, il reste son type, la politique sous laquelle il était conservé et le jour où il a été créé.
- **Effacé :** le dossier est retiré avec tout ce qu’il contient.
- **Archivé :** le dossier reste lisible et ne change plus.

Rendre anonyme et effacer sont irréversibles.

**Étapes**

1. Ouvrir la page. Rien n’est choisi d’avance.
2. Cocher les dossiers, ou choisir tous ceux qui sont affichés et peuvent partir.
3. Appuyer sur le bouton. La question indique pour chaque action le nombre de dossiers. Confirmer.
4. Lire ce qu’est devenu chaque dossier : fait, laissé tel quel avec la raison, ou échoué. Chaque dossier est examiné de nouveau à ce moment : celui qui a changé depuis, qui fait l’objet d’une conservation imposée ou qui n’est plus échu reste tel quel.

Si la réponse n’arrive pas, la page dit qu’elle ne connaît pas le résultat. Demander de nouveau : c’est la même élimination et rien n’est fait deux fois.

**Garder un dossier : la conservation imposée**

Une conservation imposée empêche d’éliminer des dossiers jusqu’à ce que quelqu’un la lève. Elle porte sur un dossier, ou sur tous les dossiers clients de l’établissement. La page liste celles en vigueur sous les dossiers, d’abord celle de tout l’établissement : qui l’a imposée, quand et pourquoi, et pour un dossier son client, son type, son jour et son état. La personne qui administre les dossiers clients les voit, les impose et les lève ; elles ne sont montrées à personne d’autre.

- **Imposer :** touchez **Imposer la conservation** près d’un dossier, ou **Imposer la conservation de tous les dossiers** sous la liste, et écrivez la raison. Celle de tous les dossiers arrête l’élimination pour tous les clients tant qu’elle dure, quoi qu’il soit échu.
- **Voir pourquoi :** touchez **Pourquoi il est gardé** près d’un dossier concerné.
- **Lever :** touchez **Lever la conservation** et écrivez la raison. Lever n’élimine rien ; un dossier échu que rien d’autre ne garde peut ensuite être choisi. Si quelqu’un l’a levée avant vous, la page le dit.

**Choisir une politique pour un dossier à revoir**

1. Près du dossier, touchez **Choisir une politique**. Les politiques en vigueur pour ce type de dossier sont affichées, chacune avec ses mois et ce qui se passe à la fin.
2. Choisissez-en une et confirmez. Ce choix n’élimine rien ; dès lors, la politique dit quand le dossier est échu.

Si quelqu’un a modifié le dossier entre-temps, la page le dit et le montre à nouveau. Si aucune politique ne convient, une personne qui peut modifier les paramètres de l’établissement en définit une sous **Politiques de conservation**.

**Bon à savoir**

- Rien n’est éliminé tout seul. Une élimination commence toujours par une personne sur cette page.
- Un jour ultérieur montre ce qui sera échu d’ici là. Cette vue regarde seulement en avant ; rien ne peut y être éliminé.
- Un dossier sous **conservation imposée** est affiché et le dit. Il ne peut pas être choisi et reste aussi longtemps qu’elle dure.
- **À revoir** liste les dossiers qu’aucune politique n’élimine, chacun avec sa raison : il ne nomme aucune politique, sa politique est retirée, pas encore en vigueur, a changé depuis, ou ne fixe aucune durée.
- Ce qui reste après une élimination : les consentements, la liste des personnes qui ont ouvert un dossier et la mention que l’élimination a eu lieu.
- Ce qui n’est pas couvert : les copies hors de DesKilo, comme les fichiers exportés et les impressions, et les sauvegardes jusqu’à leur expiration.
- L’établissement fixe ses durées et en répond. DesKilo n’en propose aucune.

<!-- anchor: user.members.employment -->
### Emploi et salariés

**Public:** Propriétaire · Administrateur·rice
Quand la fonction « Salariés » est activée, la fiche d’un membre a la section **Emploi** à la place de l’interrupteur. Elle montre les conditions d’aujourd’hui, le **prochain changement**, l’**historique** et si un **compte bancaire** est indiqué. Rien n’est payé ni comptabilisé d’ici, et l’application ne calcule ni brut, ni net, ni impôt : le montant est celui qu’indique le bureau de paie.

**Qui lit quoi**

- Vous lisez vos propres conditions et votre propre compte bancaire.
- « Voir la paie » lit les conditions de tous, et si un compte est indiqué.
- « Gérer la paie » lit les conditions et les comptes, et les modifie.
- Un propriétaire dont le rôle n’a aucun des deux droits lit seulement si un compte est indiqué.
- Personne d’autre n’a la section.

**Modifier un emploi** (avec « Gérer la paie »)

- **Ajouter des conditions** à partir d’un jour. Les conditions encore ouvertes se terminent la veille ; le formulaire le dit avant l’enregistrement.
- **Corriger ces conditions** quand quelque chose a été mal indiqué.
- **Mettre fin à l’emploi** à son dernier jour. Les conditions qui commenceraient plus tard sont annulées ; le formulaire les nomme. Avant cela, la tâche nomme les autres rôles que garde la personne ; voir [Rôles ici](help:user.members.roles-here).
- **Indiquer le compte bancaire**, ou dire qu’il n’y en a plus. Un compte qui ne passe pas le contrôle est conservé et marqué.

L’historique garde chaque version. Un montant que personne n’a donné s’affiche « Montant non indiqué » et ne compte jamais pour zéro. Si quelqu’un d’autre a modifié l’emploi pendant votre saisie, le formulaire le dit, relit les données et garde votre saisie.

**La page Salariés** est dans le menu pour qui détient l’un des deux droits. Elle liste pour chaque personne : depuis quand, le montant, la base, l’échéance, le compte et le prochain changement, avec un total par devise. Qui n’a pas de montant est nommé à côté du total.

**Les absences** figurent sur la même fiche pour qui peut gérer les membres, quand les absences sont activées : demander une absence pour cette personne, la signaler absente maintenant, et y mettre fin à son retour. La personne le voit dans Moi. Le motif n’est pas affiché sur la fiche.

<!-- anchor: user.sessions.roster -->
### Liste d'appel

**Public:** Administrateur·rice · Propriétaire

Les personnes inscrites à un cours, qui est venu et qui ne l'est pas : pointez-les à leur arrivée.

**Étapes**

1. Ouvrez **Liste d'appel** depuis le menu. Elle liste les séances du jour avec le nombre de présents et d'inscrits ; **Les miennes** montre les séances que vous donnez, **Toutes** chaque séance (toutes seulement si vos droits le permettent) ; si vous ne donnez aucune séance, la liste s'ouvre sur toutes et ne propose **Les miennes** que si vous gardez une salle. Les flèches passent à un autre jour.
2. Touchez une séance. Ses personnes sont listées sous **Participants**, chacune avec son état. Dans une fenêtre large, elles s'affichent à côté de la liste du jour ; une autre touche montre les personnes d'une autre séance.
3. Touchez **Pointer** quand une personne arrive. Touchez **N'est pas venu** pour une personne absente une fois la séance commencée, et **Annuler** pour la réinscrire.
4. Quand une personne vient sans réservation, ou veut une place dans une séance à venir, touchez **Ajouter un client**. Saisissez au moins deux lettres de son nom et choisissez-la, ou touchez **Nouveau client** et saisissez un **Prénom** et un **Nom**. La fiche dit ce qui se passe maintenant et ce qui paie. Dès que le pointage est ouvert, touchez **Ajouter et pointer** : la personne est inscrite et pointée en une fois. Avant, qui réserve pour les clients touche **Réserver** ; si le cours est complet, **Mettre en liste d’attente**.

**Bon à savoir**

- Il faut les droits **Voir les listes de présence des cours** pour lire une liste et **Pointer les présences aux cours** pour pointer. Les administrateurs les ont par défaut ; les autres les reçoivent par la gestion des rôles.
- L'équipe pointe à partir de 30 minutes avant le début par défaut (réglage **Cours : ouverture du pointage avant le début**) ; une personne se pointe depuis l'app à partir de 15 minutes avant et jusqu'à la fin (**Cours : pointage par la personne ouvert avant le début**, 0 le désactive), jamais sur une place que l'équipe a marquée comme absente. Qui se pointe trop tôt lit quand le pointage ouvre : **Le pointage ouvre à 12:00.**
- À côté de l'heure d'arrivée, la feuille de présence dit comment la personne a été pointée quand ce n'est pas par l'équipe : **Pointé depuis l'app** pour une personne qui s'est pointée elle-même, **Pointé à l'accueil** pour un badge présenté à la tablette de l'entrée.
- Quand un cours est complet, la **Liste d'attente** figure sous ses participants : d'abord la personne à qui une place libérée est réservée, avec l'heure limite, puis les autres avec leur numéro. Appelez-les si elles n'utilisent pas l'app. La liste disparaît une fois le cours terminé, et les rendez-vous n'en ont pas.
- Les présences closent 30 minutes après la fin par défaut (réglage **Cours : les présences restent ouvertes après la fin pendant**) : plus personne n'est pointé ni marqué ensuite, et qui n'est pas venu compte alors comme absent selon la règle d'absence de l'entreprise.
- Après la clôture, une personne marquée absente qui était bien là peut encore compter : touchez **Signaler un pointage tardif** sur sa ligne. C'est une demande que les validateurs décident (règle de validation **Pointage tardif à un cours**) ; la ligne reste **N'est pas venu** tant qu'elle n'est pas acceptée. Acceptée, la personne compte comme pointée et ce que sa place a consommé revient une fois ; refusée, rien ne change. Une place est examinée une seule fois, et la demande n'a pas de délai.
- Sur une séance de **Les miennes** encore à venir, touchez **Demander un remplaçant** si vous ne pouvez pas l'assurer. Ajoutez une note si vous le souhaitez et touchez **Envoyer la demande** : les personnes qui planifient les séances la reçoivent une fois et en décident (règle de validation **Remplaçant pour une séance**). Vous restez l'intervenant de la séance jusqu'à ce que la planification le change ; tant qu'une demande est ouverte, une seconde pour la même séance est refusée.
- Au-dessus des personnes d'une séance figure sa **Note de la séance** : une courte note logistique (la salle a changé, les tapis à apporter), de 500 caractères au plus. Touchez **Écrire une note** ou **Modifier la note**, puis **Enregistrer la note** ; la note indique qui l'a écrite en dernier et quand, et une note vide la supprime. L'intervenant de la séance et les personnes qui réservent pour tout intervenant la lisent et l'écrivent ; un autre intervenant n'en voit rien. La santé d'un client ou les détails de son dossier n'y figurent jamais : ils relèvent du dossier client.
- Le mot pour les personnes suit le type d'entreprise (participants, ou clients pour un cabinet ou un salon) et peut être renommé dans **Vocabulaire**.
- Une personne sans réservation prend une place de la séance, et l'absence de carte n'arrête personne à la porte : une séance payante prend ce que la personne possède et, s'il n'y a rien à prendre, la place reste **à régler**. Il en va de même quand vous réservez une séance pour quelqu'un d'autre. Une personne qui réserve ou s'ajoute elle-même a besoin d'une carte, comme avant, de même que toute personne ajoutée par votre assistant.
- Qui gère la facturation ou les services lit sous chaque nom ce qui a payé, **Carte · 9 restantes** ou **Abonnement**, ou bien **Sans carte · 20,00 € TTC à régler**, et au-dessus des personnes combien de places restent à régler et pour quel montant. Les autres ne voient aucun montant ni rien sur le paiement. Une place à régler se règle de trois façons, dans le menu de la ligne sur un téléphone : **Utiliser une carte** quand la personne en a une, **Vendre une carte**, dont la facture doit être payée avant que la carte compte, ou **Facturer cette séance**, qui émet une seule facture de la séance à son prix TTC et demande le droit d'émettre des factures. Une place n'est jamais facturée deux fois. Annuler la facture rend la place à régler ; un avoir ne le fait pas. Une place annulée à temps ne doit rien, et une facture déjà émise pour elle fait l'objet d'un avoir ; une place annulée tard sans carte ne doit rien non plus. Qui n'est pas venu doit la séance, sauf si vos règles disent qu'une absence ne coûte rien. Les places réservées avant que la séance ait un prix restent gratuites.
- Une place d'un cycle nomme le cycle et son montant unique, **Cycle : Breathwork · 90,00 £ à régler pour le cycle entier**. **Facturer ce cycle** émet une seule facture du cycle entier ; réglé depuis un soir, il est payé sur tous. Une carte ne paie pas un cycle. Un cycle que quelqu'un a annulé et doit encore figure sous les personnes de sa première séance, sous **Cycles annulés, encore à régler**, et s'y facture.
- Qui gère la facturation et voit les listes d'appel trouve aussi les places à régler dans **Ce qui vous attend** : combien il y en a et ce qu'elles doivent ensemble, TVA comprise, celles des jours passés aussi. La ligne ouvre le cours qui attend depuis le plus longtemps et disparaît quand chaque place est réglée. Un cycle compte une fois, avec son montant entier.
- Un nouveau client est enregistré avec son seul nom : sans connexion, sans abonnement, sans adhésion. Deux clients du même nom restent deux personnes : choisissez celui qui a été trouvé avant d'en ajouter un nouveau. Si quelqu'un de ce nom est peut-être déjà ici, le formulaire le dit : [Qui est déjà ici](help:user.members.already-here).
- Si la connexion tombe, touchez à nouveau **Ajouter et pointer** : la personne n'est jamais ajoutée deux fois.

<!-- anchor: user.sessions.reserve-room -->
### Réserver une salle

**Public:** Administrateur·rice · Propriétaire

Un intervenant garde une salle pour un moment, et personne d'autre n'y reçoit de cours, de rendez-vous ni de réservation.

**Étapes**

1. Ouvrez **Liste d'appel**, ou **Cours** dans le [Calendrier](app:/calendar), allez au jour voulu et touchez **Réserver une salle**.
2. Dites à quoi sert la salle : **Séances de l’entreprise** ou **Les clients de l’intervenant lui-même**. Rien n'est choisi à votre place. La personne qui gère les services choisit aussi l'intervenant, ou **Ménage ou entretien** pour bloquer la salle sans personne.
3. Réglez le jour et les heures. Toutes les salles sont listées : les libres se choisissent, les autres sont grisées avec la raison (ce qui occupe la salle et jusqu'à quand, ou une règle de l'entreprise).
4. Choisissez une salle et touchez **Réserver**. Elle figure alors sous **Salles réservées** ce jour-là, dans le Calendrier sous **Cours**, et pour l'intervenant sous **Mes salles cette semaine** dans **Les miennes**.
5. Touchez une réservation pour l'ouvrir. **Déplacer la réservation** lui donne une autre salle, un autre jour ou une autre heure ; **Annuler la réservation** libère la salle.
6. Dans une réservation pour les séances de l'entreprise, la personne qui planifie touche **Planifier un cours ici** : le formulaire s'ouvre avec la salle, le jour, l'heure et l'intervenant déjà remplis.

**Bon à savoir**

- Le droit **Réserver des salles** permet à un intervenant de réserver pour lui-même seulement ; il lui faut sa propre fiche d'intervenant. Qui a **Gérer les services et forfaits** réserve pour tous et n'est pas tenu par les règles ci-dessous.
- Les heures, le délai, la durée la plus courte et la plus longue, l'accueil de ses propres clients et l'approbation se règlent pour l'entreprise et pour chaque salle (**Salles : approbation** et les réglages voisins).
- Une réservation qui attend une approbation garde déjà sa salle. Si une personne qui gère les services la déplace, une autre personne décide.
- Qui peut seulement voir la liste d'appel lit qu'une salle est **Prise** et quand, jamais par qui ni pour quoi.
- Un cours planifié dans une réservation reste un brouillon jusqu'à ce que vous touchiez **Publier** : les clients ne voient rien avant. Le planning refuse un cours dans une salle gardée par quelqu'un d'autre.
- Une réservation dans laquelle des personnes sont déjà inscrites n'est ni déplacée ni annulée ; leur nombre vous est indiqué. Déplacez ou annulez d'abord ces séances.
- Si la connexion tombe, touchez à nouveau **Réserver** : la salle n'est réservée qu'une fois.

**Voir aussi:** [Liste d'appel](help:user.sessions.roster) · [Emploi du temps](help:user.sessions.timetable)

<!-- anchor: user.sessions.room-hire -->
### Louer une salle pour ses propres clients

**Public:** Administrateur·rice · Propriétaire

Un intervenant qui réserve une salle pour ses propres clients en paie le prix. Il le lit avant de confirmer et le retrouve ensuite dans la réservation.

**Étapes**

1. Dans la liste des salles, touchez **Prix de location** sur une salle et fixez ce que coûte une heure, une demi-journée ou une journée, pour tous les intervenants ou pour l'un d'eux.
2. Ouvrez un intervenant et touchez **Choisir le client** : ses salles sont facturées à ce client. Sans lui, il ne peut pas réserver une salle pour ses propres clients.
3. Quand un intervenant réserve une salle pour **Les clients de l’intervenant lui-même**, le formulaire montre le prix, son calcul et jusqu'à quand l'annulation est gratuite. Rien n'est envoyé avant que le prix soit lu.
4. Touchez la réservation pour lire son prix, ce qui est facturé et la facture. **Annuler la réservation** dit d'abord ce que coûte l'annulation.
5. Un intervenant qui ne voit pas la liste d'appel ouvre **Mes salles** dans le menu ou dans le calendrier de **Moi**.
6. Qui émet les factures ouvre **Salles réservées** dans le menu, choisit le jour et touche la salle louée. **Choisir le client** y fixe qui paie. Une fois la salle utilisée, **Facturer maintenant** établit la facture tout de suite au lieu du moment habituel ; son numéro s'affiche alors, et **Ouvrir la facture** l'ouvre.

**Bon à savoir**

- Le prix est lu par l'intervenant et par qui peut voir les finances. Qui gère seulement les services lit qu'un prix s'applique.
- Le prix est gardé à la réservation : changer les prix ensuite n'y change rien. S'il change pendant que le formulaire est ouvert, vous regardez d'abord le nouveau.
- Annuler trop tard coûte la part fixée par l'entreprise. Cela ne coûte rien quand l'entreprise annule, ou quand elle a elle-même réservé ou déplacé la salle.
- Quand l'entreprise réserve une salle pour un intervenant ou déplace sa réservation, il en est averti. L'avis nomme la salle et l'heure, pas le prix, et ouvre la réservation.
- Qui émet seulement les factures lit pour une salle louée l'intervenant, l'heure et si elle est facturée, pas la note. Toute autre réservation indique **Prise**. Cette personne ne déplace et n'annule rien.
- Ce qui retient une facture est dit sous **Facturer maintenant** : aucun client choisi, aucun service dans le réglage **Location de salles : service sur la facture**, ou un prix convenu dans une autre devise. Corrigez-le et touchez de nouveau : une facture n'est jamais établie deux fois.

**Voir aussi:** [Réserver une salle](#réserver-une-salle)

<!-- anchor: user.sessions.requests.decide -->
### Demandes de participation

**Public:** Administrateur·rice · Propriétaire

Acceptez ou refusez les demandes de participation à un cours qui attendent une décision, et réglez comment on participe à une séance.

**Étapes**

1. Ouvrez **Liste d'appel**. Tant que des demandes attendent, **Demandes de participation** s’affiche au-dessus du jour : chacune nomme la personne, le cours et son heure, son message et quand elle expire. Les demandes d’une séance s’affichent aussi au-dessus de ses personnes.
2. Touchez **Accepter** : la personne est inscrite.
3. Ou touchez **Refuser**, écrivez un **Motif (facultatif)** que la personne lira, et touchez **Refuser la demande**.
4. Pour régler comment on participe à une séance, ouvrez ses personnes et choisissez **Manière de participer à cette séance** : **Comme le prévoit sa prestation**, **Réserver une place** ou **Sur demande**. Le choix est enregistré aussitôt.

**Bon à savoir**

- Décide quiconque réserve pour tout le monde. L’intervenant de la séance décide aussi pour ses propres séances quand **Cours : qui décide d’une demande** vaut **L’équipe, et l’intervenant pour ses séances**. Personne ne décide de sa propre demande.
- Accepter réserve la place, les règles du cours et ce qui la paie étant vérifiés à nouveau. Un cours complet refuse l’acceptation et la demande continue d’attendre, sauf si **Cours : accepter une demande quand c’est complet** met la personne en liste d’attente.
- Un motif contient au plus 500 caractères ; un motif plus long est signalé sous le champ.
- Quand deux personnes acceptent en même temps pour la dernière place, une acceptation passe et l’autre apprend que le cours est complet.
- Une demande sans réponse expire à la clôture des demandes avant le début. La personne est informée de chaque décision.
- La manière de participer d’une prestation se règle sur la prestation (**Manière de participer**), celle de l’entreprise dans **Cours : manière de participer**. Seul qui gère les prestations règle celle d’une séance.

**Voir aussi:** [Liste d'appel](help:user.sessions.roster)

<!-- anchor: user.sessions.book-for-client -->
### Réserver pour un client

**Public:** Membre · Administrateur·rice · Propriétaire

L'équipe inscrit n'importe quel client à un cours à venir, ou réserve un rendez-vous avec n'importe quel praticien ; un praticien réserve des rendez-vous pour ses clients dans ses propres créneaux libres.

**Étapes**

1. Ouvrez **Liste d'appel** et touchez **Réserver pour un client** dans la barre. Les prestations se trouvent sous **Cours** et **Rendez-vous**.
2. Pour un cours, touchez-le, puis l'une de ses dates à venir : chacune montre combien de places sont prises. Choisissez le client ou touchez **Nouveau client**, lisez ce qui se passe et ce qui paie, puis touchez **Réserver**.
3. Pour un rendez-vous, saisissez au moins deux lettres du nom du client et choisissez-le, ou touchez **Nouveau client** et saisissez un **Prénom** et un **Nom**.
4. Sous **Quoi**, choisissez la prestation ; sous **Avec qui**, le praticien. Choisissez un **Jour**, puis l'un des **Créneaux libres**, et touchez **Réserver**.

**Bon à savoir**

- Inscrire un client à un cours demande le droit **Gérer les réservations des autres** ou **Gérer les services et forfaits**.
- Avant de réserver, la fiche nomme la carte ou l'abonnement qui paie, ou le montant qui reste à régler. Un cours complet met le client en liste d'attente, ce qui ne prend rien sur une carte.
- Une réservation n'est pas une visite : le client compte comme présent à partir du pointage.
- Il vous faut le droit **Réserver des rendez-vous pour mes clients** pour réserver avec vous-même comme praticien, ou **Gérer les réservations des autres** ou **Gérer les services et forfaits** pour réserver avec n'importe quel praticien. Personne n'a le premier par défaut ; un propriétaire le donne dans la gestion des rôles.
- Avec le droit pour vos propres clients, vous seul êtes proposé sous **Avec qui**, et le serveur refuse tout autre praticien : « Vous ne pouvez réserver que vos propres rendez-vous. »
- La recherche montre seulement des noms, avec la dernière fois que vous avez eu le client en séance. Elle ne montre ni solde ni dossier client.
- Une réservation que vous faites pour un client, à laquelle il n'est pas venu et qu'il n'a pas confirmée, ne vous ouvre aucun dossier client.
- Les créneaux libres, l'acompte et les **Créneaux libres suivants** suivent les mêmes règles qu'un rendez-vous qu'une personne réserve pour elle-même.
- Un nouveau client est enregistré avec son seul nom : sans connexion, sans abonnement, sans adhésion. Si quelqu'un de ce nom est peut-être déjà ici, le formulaire le dit : [Qui est déjà ici](help:user.members.already-here).
- Au comptoir, sur une grande fenêtre, touchez un rendez-vous à venir puis **Réattribuer** pour le confier à un autre praticien à la même heure : choisissez le **Praticien** parmi ceux qui donnent le service, gardez la salle ou choisissez-en une autre libre du même type sous **Salle**, puis touchez **Réattribuer**. Le client garde la même réservation. Vous pouvez aussi faire glisser le rendez-vous sur la ligne de l'autre praticien.
- Réattribuer demande **Gérer les réservations des autres** ou **Gérer les services et forfaits**. Le serveur refuse un praticien qui ne donne pas le service, qui ne travaille pas ou n'est pas libre à cette heure (il indique son prochain créneau libre), et une salle qui n'est pas libre ; rien ne change quand il refuse.

<!-- anchor: user.sessions.customers -->
### Clientèle

**Public:** Membre · Administrateur·rice · Propriétaire

Les personnes qui viennent à vos séances, en tableau : ce que chacune détient et jusqu'à quand, sa dernière visite, ses annulations tardives et ses absences.

Une personne que vous avez seulement facturée jusqu'ici est trouvée aussi quand vous réservez ou vendez et que vous pouvez réserver pour tout le monde : saisissez son prénom ou son nom. Elle n'a pas besoin de compte pour cela, et rejoint ce tableau avec sa première carte ou sa première réservation.

**Étapes**

1. Ouvrez **Clientèle** depuis le menu, dans le groupe du studio.
2. Saisissez une partie d'un nom dans le filtre pour trouver quelqu'un, ou touchez **Détient quelque chose** pour garder ceux qui détiennent une carte ou un abonnement en ce moment.
3. Touchez l'en-tête d'une colonne pour trier : **Jusqu'au** met en haut ce qui finit en premier.
4. Pour vendre avant toute réservation, touchez **Vendre une carte**. Saisissez le nom du client et choisissez-le, choisissez le produit (chacun montre son prix TVA comprise et ce qu'il donne), puis touchez **Vendre une carte**. La facture est émise, et la carte compte dès qu'elle est payée. Un abonnement avec un prix se vend au mois : choisissez s'il commence aujourd'hui ou le premier du mois suivant, et lisez quels jours le premier prix couvre.
5. Pour une nouvelle personne, touchez **Nouveau client** (sur un téléphone, sous ⋮) et réservez son premier cours ou rendez-vous. Elle est ensuite dans la liste, et vous pouvez lui vendre une carte.
6. Pour sa facture, ouvrez la personne et touchez **Adresse et informations fiscales** : le formulaire de sa fiche existante s’ouvre. Une personne qui a un compte tient les deux dans son propre profil, et la page le dit.

**Bon à savoir**

- L'équipe qui a **Gérer les réservations des autres** ou **Gérer les services et forfaits** voit tous les clients : une personne apparaît dès qu'elle est inscrite à une séance ou détient quelque chose. Sous **Détient**, une carte montre les séances restantes, une carte suspendue le jour où sa suspension finit, et une carte vendue et pas encore payée le dit.
- Un praticien avec **Voir les listes de présence des cours**, **Pointer les présences aux cours** ou **Réserver des rendez-vous pour mes clients** ne voit que ses propres clients, avec leur dernière visite avec lui. Il ne voit rien de ce qu'un client détient, ni annulation tardive ni absence.
- Sur la page d'un client, chaque abonnement mensuel montre le mois en cours et le suivant ; qui peut émettre les factures y met fin avec **Mettre fin à l'abonnement**, et la question indique le dernier jour.
- La colonne **Restant** et le filtre **Avec un montant ouvert** n'apparaissent que pour qui a **Consulter les finances de l'espace** ou **Émettre les factures et rapprocher les paiements**. Chaque devise a sa propre ligne ; des montants en deux devises ne sont jamais additionnés.
- Un produit manquant se crée depuis la vente avec **Nouvelle carte ou abonnement**, si vous pouvez gérer les prestations. Une vente émet une facture : tant que les factures aux clients sont désactivées, elle est refusée et le dit. Elle est aussi refusée tant que les informations de l'établissement pour les factures sont incomplètes, et nomme ce qui manque. Si la connexion tombe, touchez **Vendre une carte** à nouveau : elle n'est vendue qu'une fois.
- Qui gère la facturation trouve aussi **Valable tout de suite, payée plus tard** dans la vente. Utilisez-le quand vous facturez d'abord et êtes payé ensuite, par exemple par un employeur en fin de mois : la carte compte dès le jour de la vente, sa facture reste ouverte, et le motif indiqué est conservé avec la carte. Laissez-le désactivé quand la personne paie maintenant ou en ligne : la carte compte alors une fois payée.
- La facture d'une carte et celle d'un mois d'abonnement sont dues selon les conditions de paiement du client, ou à défaut selon celles de votre entreprise. Payée tout de suite à l'accueil, elle est réglée, quel que soit le jour indiqué.
- Quand la facture d'une carte est annulée, ou que des avoirs la rendent en entier, la carte prend fin : elle ne paie plus rien, et les visites faites avec elle restent dans l'historique. Les places réservées avec elle pour plus tard restent réservées, et vous décidez de leur sort. Une facture créditée en partie ne change rien.

<!-- anchor: user.sessions.fees -->
### Relevés d'honoraires

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Les honoraires sont ce qu'un intervenant indépendant gagne pour une séance ou une heure. Un relevé par fournisseur et par mois réunit les séances données, dit ce que vous devez et fait en sorte que vous ne le deviez qu'une fois.

**Étapes**

1. Ouvrez la personne depuis **Intervenants**. Sous un engagement qui nomme un fournisseur, touchez **Fixer des honoraires**, puis choisissez **Par séance** ou **Par heure**, le montant et le premier jour, pour toutes les prestations ou pour une seule. Ce sont les honoraires en vigueur le jour de la séance qui comptent. Avec **Part de la valeur**, vous saisissez un pourcentage au lieu du montant : à 60 %, une séance d’une valeur de 149,00, TVA comprise, donne 89,40 d’honoraires. L’intervenant voit sur son relevé la valeur de chacune de ces séances.
2. Ouvrez **Relevés d’honoraires** dans le menu, choisissez le mois et le fournisseur, puis touchez **Établir le relevé**. Chaque séance est une ligne avec son jour, sa prestation, ses minutes, les présences, le tarif et les honoraires ; une séance annulée y figure à 0. **Mettre à jour** relit les séances et les honoraires.
3. Regardez **Séances à régler** : une séance sans engagement, sans honoraires ou dont les présences restent ouvertes y figure, avec le bouton qui mène à ce qui manque. Avec une part, une séance que quelqu’un doit encore payer, ou qui n’est pas encore facturée, y attend aussi. Réglez-la, ou laissez-la pour le prochain relevé.
4. Touchez **Ajouter un ajustement** pour un montant à côté des séances, comme un déplacement. Avec un signe moins, il est déduit.
5. Une fois le mois terminé, touchez **Confirmer le relevé**. La question dit ce qui sera dû. Ensuite les lignes ne changent plus, et chaque intervenant lit les siennes.
6. Quand la facture du fournisseur arrive, saisissez-la sous **Achats**, puis touchez **Lier la facture du fournisseur** sur le relevé. Vous pouvez la lier avant ou après la confirmation.

**Bon à savoir**

- Si un paiement est remboursé ou une facture corrigée après la confirmation, le relevé confirmé reste tel quel. Le prochain relevé ouvert indique la séance sous **Séances dont la valeur a changé**, avec la valeur et les honoraires d’alors et de maintenant. **Reprendre la différence** ouvre la correction déjà remplie ; rien n’est corrigé avant que vous l’enregistriez.
- L'effet de la confirmation se règle dans **Honoraires : à la confirmation d’un relevé** : une facture est créée aussitôt, ou aucune ne l'est et celle du fournisseur est attendue. La pièce créée ici est votre propre document, pas la facture de l'intervenant ; elle ne mentionne aucune taxe et n'est due qu'une fois approuvée par une seconde personne.
- **Un fournisseur, un autre choix** : là où vous fixez les honoraires, **À la confirmation d’un relevé de ce fournisseur** le règle pour ce fournisseur seul : **Créer la pièce à approuver** ou **Attendre la facture du professeur**. Cela vaut pour toutes les personnes qui enseignent par lui. Pour un fournisseur qui a un numéro de TVA, l'attente est proposée, car sa facture indique la TVA et une pièce créée ici non.
- La facture du fournisseur prend la place de la pièce créée ici, même si celle-ci est déjà approuvée, tant que rien n'a été payé ni crédité dessus. La pièce approuvée est alors retirée : **Achats** la montre remplacée par la facture, un **Retrait d'une facture** daté d'aujourd'hui l'annule dans les livres, et aucun mois antérieur ne change. La facture doit encore être approuvée avant d'être due. Dans les deux cas, les honoraires sont dus une seule fois.
- Retirer une pièce approuvée demande l'autorisation **Approuver les dépenses**. Si vous avez saisi la facture vous-même, une autre personne qui a cette autorisation la lie, sauf si votre entreprise vous laisse décider seul.
- Une pièce sur laquelle quelque chose a été payé ou crédité reste. Une facture du montant encore dû qui ne mentionne aucune taxe y est jointe ; toute autre est refusée. Si un paiement a été enregistré par erreur, annulez-le sur la pièce et liez la facture à nouveau. Sinon, un avoir du fournisseur reprend ce qui est en trop, et une facture de plus ajoute ce qui manque.
- **Les montants diffèrent** : si la facture porte un autre montant, vous voyez les deux et la différence. Si vous l'acceptez, c'est la facture qui est due ; si vous revenez en arrière, rien ne change. Si une facture liée est modifiée plus tard, le relevé montre la différence : corrigez la facture tant qu'elle n'est pas approuvée, ou reportez la différence sur le prochain relevé, comme ajustement.
- Si la facture a été refusée, rien n'est dû par elle : touchez **Créer la facture à nouveau**, ou liez une autre facture.
- Un mois confirmé reste tel quel. Sur le relevé suivant, touchez **Corriger une séance antérieure**, choisissez la séance et indiquez les honoraires justes : seul le montant manquant, ou versé en trop, s'y ajoute.
- Une personne salariée n'a ni honoraires ni relevé. Des honoraires qui ont servi à une séance confirmée peuvent prendre fin, mais pas être modifiés.
- DesKilo ne paie pas l'intervenant, n'émet pas sa facture et ne retient aucun impôt.

<!-- anchor: user.workspace.settings.privacy-records -->
### Registres de confidentialité

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Une entreprise peut tenir ses registres de confidentialité : ses **Politiques de conservation**, combien de temps elle conserve ce que chacune couvre et sur quelle base, et ses **Stockages de données**, où elle conserve des données personnelles, dans quel but et selon quelle politique. Un avis de confidentialité et un gel de conservation désignent alors une politique au lieu de la décrire en mots. Une entreprise qui n’en tient pas écrit sa conservation en mots, comme avant. La fonction **Registres de confidentialité** l’active.

**Étapes**

1. Ouvrez **Données de base**, puis **Politiques de conservation**, et touchez **Ajouter une politique**. Indiquez un nom, la **Durée en mois** (vide quand la base fixe la durée, comme celle d’un contrat) et la **Base légale ou motif**, puis enregistrez.
2. Ouvrez **Stockages de données** et touchez **Ajouter un stockage de données**. Indiquez un nom et la **Finalité du traitement**, choisissez sa **Politique de conservation**, et enregistrez.
3. Touchez **Retirer** sur un registre qui ne sert plus ; **Registres retirés** le liste, avec **Rétablir**.
4. Quand vous posez un gel de conservation, choisissez la **Politique de conservation** qu’il suit à côté de son motif.

**Bon à savoir**

- Un avis de confidentialité qui désigne une politique affiche sa durée et sa base depuis le registre. Une politique retirée plus tard reste sur les avis, stockages et gels qui la désignent ; un nouveau ne désigne qu’une politique active.
- Deux registres actifs d’un même type ne peuvent pas partager un nom. Un registre n’est jamais supprimé, seulement retiré.
- Une durée est un nombre entier de mois de 1 à 1200.

<!-- anchor: user.workspace.settings.units -->
### Unités de mesure

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vos articles, devis et factures sont mesurés dans des unités, et certaines se convertissent en d’autres : 1 km vaut 1000 m. Chaque entreprise commence avec les unités usuelles (pièce, g, kg, ml, cl, l, mm, cm, m, km, m², min, h) ; vous ajoutez les vôtres, par exemple un touret de câble de 50 m.

<p><img src="images/user-workspace-settings--units.fr.jpg" width="280"></p>

**Étapes**

1. Dans [Unités de mesure](app:/settings/units), atteint depuis **Données de base**, touchez **Nouvelle unité**.
2. Renseignez **Code de l’unité** (il ne pourra plus changer), **Votre nom pour l’unité**, **Elle mesure** et **Une unité vaut** dans l’unité de base de ce qu’elle mesure : 1000 pour un km compté en m, 0,001 pour un mm.
3. Si vous le souhaitez, renseignez **Code UN/ECE (pour les factures électroniques)**, que portent les factures électroniques (KMT pour un km).
4. Touchez **Enregistrer**.

**Bon à savoir**

- Une unité de base garde sa dimension et son facteur ; vous pouvez lui donner votre propre nom.
- Une unité utilisée (un article compté avec elle, un mouvement de stock, un devis ou une ligne de facture) garde pour toujours sa dimension et son facteur : une correction est une nouvelle unité. Une unité que personne n’utilise peut être archivée (**Archiver**) puis affichée de nouveau (**Afficher de nouveau**).
- Une conversion est exacte : 2,5 km font 2500 m. Deux sortes d’unités ne se convertissent jamais, et un résultat que six décimales ne peuvent pas contenir est refusé, jamais arrondi.
- Seuls le propriétaire et les administrateurs autorisés à modifier les réglages de l’espace tiennent les unités.
- Les unités sont toujours là. La fonctionnalité **Unités de mesure** sous **Fonctionnalités** décide si les devis et les factures proposent vos propres unités et si les sélecteurs d’un article proposent toutes les unités ; tant qu’elle est désactivée, ils ne proposent que les unités habituelles.

**Voir aussi:** [Papier des documents](help:user.workspace.settings.paper)

<!-- anchor: user.workspace.settings.devices -->
### Appareils

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Un terminal de caisse est le petit écran du comptoir qui encaisse. Vous le reliez à votre entreprise depuis **Appareils** : l'application lit le code QR du terminal, indique de quel terminal il s'agit et vous donne le code qui le relie à une caisse. Le terminal attend ensuite votre approbation.

**Étapes**

1. Activez **Terminaux de caisse** sous **Fonctionnalités** (il demande **Sessions de caisse et clôture de journée** et reste désactivé tant que vous ne le demandez pas).
2. Sur le terminal, maintenez le bouton **BOOT** 3 secondes : il affiche son code QR et son code, par exemple 3DNGP-UN9CG. Un terminal pas encore configuré les affiche de lui-même.
3. Dans [Appareils](app:/settings/devices), présentez le code QR à la caméra. Comparez le terminal et son **Empreinte** avec l'écran du terminal.
4. Choisissez la **Caisse** que sert le terminal et touchez **Obtenir un code de connexion**. Le code vaut une seule fois, pour ce terminal seulement, pendant les minutes que donnent vos paramètres (5 par défaut).
5. Quand le terminal a utilisé le code, il apparaît dans la liste comme **En attente de votre approbation**. Touchez **Approuver**, vérifiez que l'écran du terminal affiche l'empreinte indiquée par l'application, puis confirmez : le terminal est **Connecté**.

**Bon à savoir**

- Seul le propriétaire de l'entreprise obtient un code, approuve ou retire un terminal. Quiconque peut ouvrir les paramètres voit la liste.
- **Retirer** met fin à la liaison d'un terminal avec l'entreprise. Pour l'utiliser à nouveau, reliez-le avec un nouveau code.
- Saisir le code à côté du QR (là où il n'y a pas de caméra) indique de quel terminal il s'agit ; pour le relier, scannez son code QR. Un terminal dont le code QR n'est pas accepté pour la liaison a d'abord besoin du nouveau micrologiciel.
- Un terminal sans Wi-Fi (pour l'instant l'Elecrow CrowPanel Advance 10.1) joint l'entreprise par l'appareil auquel il est branché. Branchez-le sur un ordinateur, un téléphone ou une tablette où DesKilo est ouvert et, sur cet appareil, touchez **Connecter par cet appareil** sous **Terminaux sur cet appareil** ; reliez-le ensuite avec son code QR comme tout terminal, tant que cet appareil reste allumé.
- **Vérifié sur son propre appareil**. Avant qu'un terminal sans Wi-Fi reçoive un code, l'appareil auquel il est branché lui demande, par le câble, de prouver qu'il est le terminal dont vous avez scanné le code QR, et vérifie que le serveur de votre entreprise répond. Scannez son code QR sur cet appareil : sur tout autre, Appareils nomme l'appareil à utiliser et ne donne aucun code. Quand la vérification s'arrête, Appareils dit pourquoi : aucun terminal de ce nom n'est connecté par cet appareil, un port est tenu par une autre application, le serveur est injoignable, le terminal sur le câble est un autre terminal ou est configuré pour un autre serveur, ou rien n'a répondu à temps. **Réessayer** le vérifie de nouveau. Un code donné et pas encore pris est montré de nouveau quand vous scannez à nouveau le terminal, jamais un second ; l'application attend que le terminal le prenne, et **Attendre encore** attend une fois de plus.
- **Délais d'attente** sous **Terminaux sur cet appareil** règle, en secondes, combien de temps cet appareil attend la réponse du terminal à sa vérification, celle du serveur, et la prise du code par le terminal (10, 10 et 120 par défaut, chacun de 3 à 900). Ils sont gardés sur cet appareil seulement.
- **Retrouvé de lui-même.** Un terminal relié par cet appareil est relié de nouveau de lui-même quand il revient : après que son câble a été débranché puis rebranché, après la veille de l'ordinateur, sur un autre port, ou quand DesKilo redémarre. Entre-temps, **Terminaux sur cet appareil** indique qu'il est recherché, avec le nombre d'essais ; une fois la recherche terminée, il indique que le terminal n'a pas été retrouvé, et **Oublier** arrête de le chercher. **Arrêter** sur un terminal met aussi fin à cela. Un terminal que vous venez d'installer depuis cet appareil est relié dès qu'il démarre, sans appuyer de nouveau sur **Connecter par cet appareil**. Chaque port indique ce qu'il est (le port d'installation du terminal, son USB propre, ou un port de type inconnu) et pourquoi il ne peut pas servir : une autre application l'utilise, l'ordinateur le refuse, ou le pilote de la puce USB du terminal n'est pas installé. Dans la même fenêtre **Délais d'attente**, **Retrouver un terminal** règle le premier essai (après 2 secondes), la pause la plus longue entre deux essais (60 secondes), quand arrêter de chercher (après 60 minutes) et combien de temps un port attend qu'un terminal se nomme (12 secondes). Ils sont gardés sur cet appareil seulement.
- Un terminal à écran tactile réglé pour suivre l'application (son usage **auto**) affiche lui aussi un code QR qui change, et se connecte de lui-même comme un terminal sans écran tactile : touchez **Connecter**, rien à taper.
- Un code présenté trop souvent par un mauvais terminal est épuisé (5 fois par défaut). Les deux nombres se trouvent dans les paramètres de l'entreprise : **Code de connexion d'un appareil : minutes** et **Code de connexion d'un appareil : essais**.
- Un terminal ne vend que pour un caissier qui l'a autorisé, depuis sa propre connexion. **Un caissier reste connecté à un terminal de caisse pendant** (30 minutes par défaut) fixe la durée d'une autorisation, jamais plus longue que la connexion du caissier ; se déconnecter y met fin.
- **Vendre sur un terminal de caisse.** Dans **Caisses et tiroirs**, **Terminaux de caisse** liste les terminaux reliés pour toute personne qui peut vendre. Un terminal qui **Demande un caissier** propose **Vendre sur ce terminal en mon nom** : il vend dès lors à votre nom, jusqu'à l'heure indiquée (**Vous vendez dessus jusqu'à** …). **Terminer** l'arrête ; le terminal garde son panier et demande de nouveau un caissier. Dans **Appareils**, chaque terminal indique qui vend dessus et jusqu'à quand, et le propriétaire peut le **Terminer**.
- Un terminal affiche au plus 6 pages de la disposition de sa caisse, et 24 touches par page. Quand la disposition publiée est plus grande, la fiche du terminal dans **Appareils** le dit, et le terminal garde la disposition qu'il avait.
- **Aperçu sur le terminal** montre ce qu'un terminal affiche de la disposition publiée de sa caisse, avant de relier un terminal (une fois la caisse choisie) et sur la fiche de chaque terminal : chaque page aux proportions du terminal, les touches qu'il exécute, et celles qu'il grise avec la raison : un article qui n'est plus vendu, une touche de catégorie dont il n'affiche pas la page, ou une touche qu'il n'exécute pas encore (seulement à la caisse de l'application).
- **Étiquette de prix**. Sur la carte d'un terminal connecté, **Usage** en fait une **Caisse** ou une **Étiquette de prix**. Une étiquette affiche un article, choisi sous **Article affiché** parmi les articles que l'entreprise vend : son nom et son prix, relus chaque minute. Elle ne vend rien et ne demande aucun caissier. Un terminal qui garde un paiement reste une caisse jusqu'à ce que ce paiement soit réglé. Un article qui n'est plus vendu laisse l'étiquette vide ; quand le terminal n'atteint pas le serveur, il garde le dernier prix et dit depuis quand.
- **Afficheur de place**. **Usage** peut aussi faire d'un terminal connecté l'**Afficheur de place** d'une place de votre plan, choisie sous **Place affichée** : un siège, un bureau, une salle ou un niveau. Le terminal affiche le nom de la place, libre ou occupée avec l'horaire de la réservation, et la prochaine réservation du jour ; une réservation du bureau, de la salle ou du niveau qui contient la place compte aussi. Il n'affiche jamais qui a réservé. Il affiche le code de la place : qui le scanne avec l'app Deskilo s'enregistre ou réserve sur place, en son propre nom. Quand le terminal n'atteint pas le serveur, il garde ce qu'il affichait et dit depuis combien de temps ; il n'affiche jamais une place libre qu'il n'a pas pu lire.
- **Borne**. **Usage** peut faire d'un terminal connecté la **Borne** d'un niveau, choisi sous **Niveau affiché** : un écran mural à l'entrée qui montre chaque place de ce niveau (les salles et bureaux réservés en entier, puis les places) libre ou occupée avec l'heure de la réservation, et la prochaine réservation du jour. Elle ne montre jamais qui a réservé. Un appui sur une place ouvre son code : qui le scanne avec l'app Deskilo s'y enregistre ou réserve, en son nom ; la carte se ferme d'elle-même après une minute. Un niveau qui a plus de places que la borne n'en montre le dit. Quand le terminal n'atteint pas le serveur, il garde ce qu'il montrait et dit depuis quand ; il ne montre jamais libre une place qu'il n'a pas pu lire. Un terminal réglé pour suivre l'app (la carte de 10,1 pouces) passe ici de **Caisse** à **Borne**, sans nouvelle installation.
- **Une carte sans écran tactile** (la petite carte) se connecte d'elle-même. Une fois réglée pour son réseau, elle affiche son QR code d'elle-même : scannez-le, choisissez la caisse et touchez **Connecter**. En quelques secondes, elle apparaît **En attente de votre approbation** : approuvez-la, puis choisissez sous **Usage** si elle est une **Étiquette de prix** ou un **Afficheur de place**, et la carte l'affiche. Son QR code change à chaque affichage et toutes les quelques minutes pendant qu'il est affiché : seul le QR code affiché maintenant la connecte.
- Un terminal qui garde un paiement qu'il n'a pas pu confirmer le dit sur sa fiche : le montant, le ticket et depuis quand. **Retirer** le retire quand même, une fois que vous avez confirmé après avoir lu quel ticket vérifier à la caisse ; un code qui le relierait à une autre caisse attend que ce paiement soit réglé.
- La fiche de chaque terminal indique son micrologiciel et **Dernier contact** avec la date et l'heure où le serveur l'a entendu pour la dernière fois, ou **Aucun contact pour l'instant**. C'est une heure, pas le signe que le terminal est allumé : lisez-la en regardant l'horloge.
- Un code ne contient jamais 0, O, 1, I ni L. Un caractère faux, ou deux inversés, est refusé aussitôt, en clair sous le champ ; majuscules, espaces et tirets ne comptent pas.

<!-- anchor: user.workspace.settings.devices-install -->
### Installer sur un terminal

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Un nouveau terminal, ou un terminal à remettre à zéro, s'installe depuis l'ordinateur sur lequel il est branché : l'application écrit le micrologiciel et les réglages du terminal par le câble USB, sans autre programme.

**Étapes**

1. Branchez le terminal sur cet appareil avec un câble USB qui transmet les données. Il apparaît sous **Terminaux sur cet appareil** dans [Appareils](app:/settings/devices).
2. Touchez **Installer sur un terminal** à côté de son port.
3. Touchez **Choisir les fichiers du paquet** et choisissez install.json et les images qu'il nomme, tels que la compilation du micrologiciel les emballe pour votre terminal.
4. Vérifiez le **Modèle de terminal**, tel qu'imprimé sur le terminal. Choisissez son **Usage** et la **Langue de son écran**.
5. Saisissez jusqu'à trois réseaux Wi-Fi et leurs mots de passe, dans l'ordre où le terminal les essaie.
6. Touchez **Installer**. L'application montre chaque étape : le terminal en mode téléchargement, le paquet vérifié, l'écriture, le redémarrage.

**Bon à savoir**

- Le terminal joindra l'installation à laquelle cette application est connectée, avec sa clé publique : rien d'autre n'est à saisir.
- Un paquet construit pour un autre modèle de terminal ou une autre puce est refusé avant toute écriture. De même pour une image qui ne correspond pas à ce qu'annonce le paquet.
- Chaque image est relue par le terminal après son écriture. Si l'une ne se relit pas à l'identique, le terminal n'est pas redémarré dessus : réessayez.
- Ce que le terminal contenait est remplacé, y compris ses réseaux Wi-Fi. Connectez-le ensuite avec son code QR, comme ci-dessus.
- Sous Windows, la puce USB du terminal a d'abord besoin de son pilote (la plupart des terminaux ont un CH340 ou un CP2102). Un terminal branché sans pilote, un port qu'une autre application utilise et un port que l'ordinateur refuse sont chacun dits en mots.
- Avant toute écriture, l'application lit toute la mémoire du terminal dans une sauvegarde sur cet appareil. La sauvegarde contient la connexion du terminal et ses réglages Wi-Fi : elle est chiffrée, seul cet appareil peut la lire, et elle est supprimée dès que l'installation est terminée, quand le terminal est oublié, ou après les jours réglés sous **Délais d'attente** › **Fin d'une installation**.
- L'application lit la puce du terminal, sa révision et son adresse, et les affiche. Plusieurs modèles de terminal partagent une puce : l'application demande alors **Quel terminal est-ce ?** avant toute écriture.
- Une installation interrompue (câble débranché, ordinateur en veille) propose **Reprendre** sur le même port : elle repart de sa dernière étape relue. **Recommencer** l'abandonne et supprime sa sauvegarde.
- Un terminal sur sa liaison USB (le CrowPanel P4) est prêt quand il se présente après le redémarrage, dit où il en est et affiche son premier écran sur son usage. Chacune de ces étapes a son propre délai sous **Délais d'attente** › **Fin d'une installation**, et l'étape attendue est nommée. Un terminal en Wi-Fi est prêt à son redémarrage.
- **Mettre à jour** écrit un paquet plus récent du même terminal et garde ses réglages, son identité et ses ventes non clôturées. **Réparer** réécrit la même version et les garde aussi. Aucun des deux ne demande les réseaux.
- **Configurer**, à côté d'un terminal qui s'est présenté, choisit son usage, son emplacement ou ce qu'il affiche, comme sur sa fiche, sans l'écrire ; puis l'application attend que le terminal affiche son nouvel usage.

<!-- anchor: user.workspace.settings.devices-update -->
### Mettre à jour un terminal

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Le micrologiciel d'un terminal se met à jour par la liaison qu'il utilise. Un terminal en Wi-Fi prend lui-même un micrologiciel plus récent. Un terminal sur sa liaison USB (le CrowPanel P4) n'en cherche pas : il est mis à jour depuis l'application, par son câble. Dans les deux cas, le terminal garde ses réglages, son identité et ses ventes non réglées, et un nouveau micrologiciel qui démarre mal est annulé par le terminal lui-même.

**Étapes** (un terminal sur sa liaison USB)

1. Branchez le terminal sur cet appareil avec un câble USB qui transmet les données. Il apparaît sous **Terminaux sur cet appareil** dans [Appareils](app:/settings/devices) et indique le micrologiciel qu'il exécute.
2. Touchez **Mettre à jour** à côté de son port.
3. Touchez **Choisir les fichiers du paquet** et choisissez install.json et les images qu'il nomme, d'une version plus récente pour le même modèle de terminal.
4. Touchez **Mettre à jour**. L'application montre chaque étape, comme pour une installation, et le terminal est prêt dès qu'il se signale après son redémarrage et affiche son premier écran.

**Bon à savoir**

- **Mettre à jour** n'écrit qu'une version plus récente que celle du terminal. Un paquet qui n'est pas plus récent, ou un terminal dont la version n'est pas encore connue, est refusé avant que rien ne soit écrit : reliez d'abord le terminal, ou installez-le.
- **En Wi-Fi**, un terminal cherche une mise à jour une minute après son démarrage, puis toutes les six heures. Il ne prend qu'une mise à jour signée par une clé à laquelle son micrologiciel fait confiance, construite pour son propre modèle de terminal et sa puce, plus récente que la version qu'il exécute et pas inférieure à la version la plus basse autorisée. Un micrologiciel qui ne fait confiance à aucune clé ne prend jamais de mise à jour en Wi-Fi.
- Le terminal écrit le nouveau micrologiciel à côté de celui qu'il exécute tout en continuant à vendre, et le vérifie en entier avant de l'utiliser. Un téléchargement interrompu est repris jusqu'à trois fois ; un échec ne change rien, et le terminal continue avec son micrologiciel.
- Le terminal ne redémarre sur le nouveau micrologiciel que lorsque rien n'est en cours : aucun paiement envoyé et sans réponse, aucun paiement gardé et non réglé, aucun panier ni écran en cours d'utilisation. Jusque-là, il attend. Rien n'est supprimé pour faire place à la mise à jour.
- **Retour en arrière.** Après le redémarrage, le nouveau micrologiciel est à l'essai. Ses enregistrements doivent s'ouvrir, et son écran ainsi que son tactile ou ses touches doivent fonctionner tout de suite ; le serveur doit répondre en six essais, à 30 secondes d'intervalle. Jusque-là, aucun paiement n'est pris et aucun enregistrement ne change. Si une vérification échoue, ou si le terminal redémarre avant que le micrologiciel soit accepté, le terminal revient de lui-même au micrologiciel d'où il venait. Une mise à jour en Wi-Fi n'apporte jamais une version plus ancienne.
- **Réparer** réécrit, par son câble, la version que le terminal exécute, après qu'il n'a pas pu démarrer ou réussir ses vérifications : le chemin de retour pour un terminal qui ne démarre plus. Un terminal dont la version n'est pas connue peut aussi être réparé. Un paquet d'une autre version est refusé.
- **Mettre à jour** et **Réparer** gardent les réglages, l'identité et les ventes non réglées du terminal, et ne demandent pas les réseaux Wi-Fi. Un paquet qui les écraserait est refusé avant que rien ne soit écrit. Avant d'écrire, l'application garde une sauvegarde de la mémoire du terminal sur cet appareil, comme pour une installation, et une mise à jour interrompue propose **Reprendre** ou **Recommencer** sur le même port.

<!-- anchor: user.workspace.settings.organisation -->
### Organisation

**Public:** Propriétaire

Votre entreprise a des sites à l'étranger, dans un autre pays ou une autre devise. Chacun d'eux est une maison : une entreprise à part entière avec les règles de son pays, sa devise et sa propre comptabilité. Ensemble, elles forment une organisation avec une tête.

**Étapes**

1. Dans [Espace](app:/workspace-settings?section=business), sous **Activité**, ouvrez **Organisation**.
2. Si l'entreprise n'est encore dans aucune organisation, touchez **Faire de cette entreprise la tête d’une organisation** et donnez-lui un nom.
3. Touchez **Ajouter une de mes entreprises** pour faire d'une autre entreprise dont vous êtes propriétaire une maison de l'organisation.
4. Touchez **Retirer de l’organisation** à côté d'une maison pour en refaire une entreprise indépendante.
5. Touchez **En faire la tête** à côté d'une maison dont vous êtes propriétaire pour en faire la tête. Le propriétaire d'une autre maison voit **Quitter l’organisation** à côté de celle-ci.
6. Touchez **Ajouter une maison à l’étranger** pour créer une entreprise à part entière dans un autre pays ou une autre devise : choisissez d'abord son pays ; sa devise, son fuseau horaire et la langue de ses documents en sont proposés. Le formulaire dit ce qui voyage, ce qui arrive inactif à tarifer et ce qui ne voyage pas. Touchez **Créer la maison** : vous y arrivez, et son accueil montre une fois comment elle a commencé.
7. Dans la nouvelle maison, l'accueil affiche sa première tâche : d'abord les taux de taxe de son pays, puis **Fixer vos prix** pour les services et forfaits arrivés inactifs. Donnez à chacun un prix (0 le rend gratuit) et un taux, puis activez-le ; les tranches de cotisation, la mise en page et les liens des documents, les instructions de paiement et le compte bancaire sont propres à la maison. Touchez **Terminé** quand il ne reste rien.
8. Dans une maison dont vous êtes propriétaire, activez **Les membres des autres maisons sont les bienvenus ici** pour accueillir immédiatement un membre d'une autre maison de l'organisation qui le demande, aux conditions de cette maison pour un nouveau membre. Désactivé, la demande attend votre décision, qui nomme la maison d'où vient la personne.

**Bon à savoir**

- Chaque maison indique son pays, sa devise et votre propre rôle. Qui d'autre en est propriétaire se lit dans la maison elle-même.
- Un membre d'une maison voit les autres maisons de l'organisation dans [Mes lieux](app:/me/spaces), sous **Autres maisons de** l'organisation, et touche **Demander à rejoindre**. Une question dit d'abord ce que cela implique : son profil devient visible pour cette maison, qui est une activité à part entière avec ses propres conditions, prix et devise.
- Dans Mes lieux, les maisons sont regroupées sous le nom de l'organisation : la tête d'abord, puis par pays.
- Dans une maison, touchez le nom de l'entreprise en haut pour passer à une autre maison de l'organisation.
- Les montants dans des devises différentes sont affichés côte à côte et jamais additionnés.
- **Vue d’ensemble** met les chiffres des maisons côte à côte. Dès qu’il y a plus d’une maison, on lit sous **Totaux par devise** : **Comprend ce que ces entreprises se sont facturé entre elles.** Si une maison facture quelque chose à une autre, ce montant est dans le total et n’en est pas retiré.
- La tête part en dernier : retirez d'abord les autres maisons.
- Seul un propriétaire de l'entreprise et de la tête peut modifier l'organisation.

**Voir aussi:** [Pays](help:user.workspace.settings.country)

<!-- anchor: user.businesses.summary -->
### Mes entreprises

**Public:** Propriétaire · Administrateur·rice

Vous gérez deux entreprises ou plus et voulez voir d'un coup d'œil où en est chacune aujourd'hui. L'application s'ouvre sur **Mes entreprises**.

**Étapes**

1. Ouvrez l'application : une personne qui gère deux entreprises ou plus arrive sur **Mes entreprises**, une carte par entreprise.
2. Chaque carte montre les réservations du jour (et les séances), les décisions qui vous attendent et les factures à encaisser, avec celles en retard et leur montant dans la devise de l'entreprise.
3. Touchez une carte pour ouvrir cette entreprise ; touchez les décisions pour les ouvrir, ou la ligne en retard pour ouvrir ses factures.

**Bon à savoir**

- Les montants de devises différentes ne sont jamais additionnés. Les entreprises d'une même devise ont leur propre total, qui dit quand l'une d'elles n'a pas donné de chiffre.
- Une entreprise dont vous ne pouvez pas lire les chiffres le dit, et une entreprise qui n'a pas répondu garde son **Réessayer**. Les autres cartes s'affichent quand même.
- Aujourd'hui est le jour de chaque entreprise, dans son fuseau horaire.
- Activez **Ouvrir sur la dernière entreprise utilisée** pour ouvrir dans la dernière entreprise utilisée, comme avant. Ce choix est gardé sur cet appareil.
- Une personne qui n'a qu'une entreprise continue de s'ouvrir dedans. Le propriétaire peut désactiver la page avec la fonctionnalité **Synthèse de mes entreprises**.

**Voir aussi:** [Organisation](help:user.workspace.settings.organisation)

<!-- anchor: user.workspace.settings.address -->
### Adresse d'en-tête

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez votre adresse postale sur le papier que l'espace envoie.

<p><img src="images/user-workspace-settings--address.fr.jpg" width="280"></p>

**Étapes**

1. Dans [Espace](app:/workspace-settings?section=general), sous **Informations générales**, touchez **Adresse de l'espace** : [Identité légale et facturation électronique](app:/legal-identity) s'ouvre.
2. Remplissez la rue, le code postal et la ville, puis touchez **Enregistrer**.

**Bon à savoir**

- L'adresse se saisit une seule fois : les courriers, les factures et les factures électroniques la prennent là.
- Seul un propriétaire peut la modifier. Les autres personnes qui ouvrent cette page la lisent.

**Voir aussi:** [Pays](help:user.workspace.settings.country)

<!-- anchor: user.workspace.settings.whatsapp-group -->
### Groupe WhatsApp

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous avez un ou plusieurs groupes WhatsApp, et chaque personne doit trouver ceux qui lui sont destinés.

<p><img src="images/user-workspace-settings-community--whatsapp-group.fr.jpg" width="280"></p>

**Étapes**

1. Dans [Espace](app:/workspace-settings?section=community), ouvrez **Communauté et invitations**.
2. Touchez **Ajouter un groupe** et saisissez le nom, l'usage du groupe et le **Lien d'invitation**. Pour l'obtenir, ouvrez le groupe dans WhatsApp, touchez son nom et choisissez « Inviter via un lien ».
3. Sous **Pour qui**, choisissez tout le monde, certains rôles, ou les personnes d'une activité, d'un cours, d'un cycle ou d'un site.
4. Touchez **Enregistrer**. La ligne d'un groupe rouvre son formulaire ; son menu le déplace, montre son **Code QR à afficher** et le supprime.

**Bon à savoir**

- Chaque groupe se trouve au-dessus de la liste des membres, et seulement pour les personnes à qui il s'adresse. Personne d'autre n'apprend son nom ni son lien.
- Le code QR mène à une page de DesKilo, qui vérifie chaque fois si le groupe s'adresse à la personne. Une affiche reste valable quand vous remplacez le lien.
- La fiche d'un cours à la réservation et son entrée dans l'**Emploi du temps** montrent le groupe destiné à la personne. Qui peut modifier le cours y trouve **Envoyer dans WhatsApp** : un texte avec le cours, le jour, l'heure et la salle, **Comme prévu**, **Modifié** ou **Annulé**. Il ne nomme aucun participant. Copiez-le, ouvrez WhatsApp et collez-le.
- Quand une personne qui a dit **J'en fais partie** s'en va, perd son rôle ou n'a plus de place dans le cours depuis 14 jours, **Ce qui vous attend** vous dit de la retirer du groupe dans WhatsApp. DesKilo ne sait pas qui est dans le groupe et ne retire personne. Touchez ensuite **Fait**.
- Si vous réinitialisez le lien dans WhatsApp, l'ancien ne fonctionne plus : saisissez le nouveau ici. Faites-le aussi quand un groupe ouvert à tous ne l'est plus que pour certains.
- La ligne d'un groupe dit combien de personnes signalent que son lien ne fonctionne pas.
- Les **Anciennes versions de l'application** ne connaissent qu'un seul groupe. Elles montrent aussi le lien du groupe choisi là aux personnes dont l'adhésion est en attente ou suspendue. Avec **Aucun**, elles ne montrent aucun lien.

**Voir aussi:** [Message d'invitation](help:user.workspace.settings.invitation-message)

<!-- anchor: user.workspace.settings.invitation-message -->
### Message d'invitation

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que les invitations vous ressemblent, dans chaque langue que vous utilisez.

<p><img src="images/user-workspace-settings-community--invitation-message.fr.jpg" width="280"></p>

**Étapes**

1. Dans [Espace](app:/workspace-settings?section=community), ouvrez **Communauté et invitations**.
2. Sous **Langue du message**, choisissez la langue du texte que vous modifiez.
3. Écrivez le texte. Touchez une balise comme {firstName} ou {inviteLink} pour l'insérer à l'endroit du curseur.
4. Touchez **Enregistrer**.

**Bon à savoir**

- Laissez la zone vide pour utiliser le message intégré dans cette langue.
- La ligne **Langue du message** indique seulement quel brouillon est à l'écran. Elle n'est pas enregistrée et s'ouvre chaque fois sur la langue de l'espace.
- Les balises sont remplies à l'envoi d'une invitation. Le code et le lien viennent de l'application : ne les collez donc pas vous-même.

**Voir aussi:** [Inviter quelqu'un par message](help:user.workspace.code.invite)

<!-- anchor: user.workspace.settings.new-members -->
### Faire démarrer les nouveaux membres de la même façon

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que chaque personne qui rejoint l'espace commence avec le même abonnement et la même règle quand ses jours sont épuisés.

<p><img src="images/user-workspace-settings-members--defaults.fr.jpg" width="280"></p>

**Étapes**

1. Dans [Espace](app:/workspace-settings?section=membership), ouvrez **Nouveaux membres**.
2. Réglez le pourcentage d'**Abonnement** avec les boutons moins et plus.
3. Choisissez **Bloqué une fois épuisé**, **Paiement à l'usage** ou **Doit acheter un forfait**.
4. Touchez **Enregistrer**.

**Bon à savoir**

- Tant que vous n'avez pas choisi, une personne qui rejoint l'espace d'elle-même commence à 100 %, avec les réservations bloquées une fois le droit épuisé. Dans un espace sans places à réserver, elle commence sans formule.
- Mettez le pourcentage à 0 et il affiche **Aucune formule** : les nouveaux membres ne paient alors aucun montant mensuel.
- Une personne que vous ajoutez vous-même commence sans formule, sauf si vous en choisissez une dans le formulaire.
- L'abonnement propre à un membre se règle plus tard, sur la page du membre.

**Voir aussi:** [L'abonnement d'un membre](help:user.members.subscription)

<!-- anchor: user.workspace.settings.calendar -->
### Régler les calendriers

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Un studio planifie par pas de cinq minutes, un bureau réserve à la demi-journée. Dites une fois à quoi ressemblent les calendriers de votre entreprise et quand ils demandent. Cela vaut pour le Calendrier, l'emploi du temps, les rendez-vous et les cours à réserver.

**Étapes**

1. Ouvrez [Espace](app:/workspace-settings), touchez **Activité** → **Valeurs des réglages** et allez à **Réservations**.
2. Choisissez les **Heures affichées** et les **Jours d’une semaine**, puis ce qui s'ouvre d'abord : **Première vue sur ordinateur** et **Première vue sur téléphone**.
3. Réglez **Pas de déplacement** et **Durée d’un nouvel élément** sur les minutes de votre entreprise.
4. Sous **Ce que représente une couleur**, choisissez si une couleur désigne le cours, la personne ou la salle.

**Bon à savoir**

- **Demander avant de déplacer** est d'abord sur **Quand cela concerne d’autres** : votre propre réservation se déplace aussitôt, celle d'une autre personne après une question. **Annuler** défait un déplacement.
- Quand **Modifier les éléments sur le calendrier même** est désactivé, un élément s'ouvre pour être modifié et rien ne se déplace à la main.
- **Place pour chaque heure** peut montrer davantage de la journée d'un coup. Sur un ordinateur, Ctrl et la molette agrandissent ou réduisent les heures pour vous seul.

**Voir aussi:** [Jour, semaine, mois et liste dans le Calendrier](help:user.reserve.calendar-views) · [Emploi du temps](help:user.sessions.timetable)

<!-- anchor: user.workspace.settings.wording -->
### Vocabulaire

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que l'application emploie vos mots : un autre nom pour une place, pour un état sur le plan, pour un onglet.

<p><img src="images/user-workspace-settings-wording.fr.jpg" width="280"></p>

**Étapes**

1. Dans [Espace](app:/workspace-settings?section=appearance), ouvrez **Apparence et libellés** et touchez **Vocabulaire**.
2. Trouvez un mot avec **Rechercher un mot**, ou touchez **Modifiés seulement** pour voir ce que vous avez renommé.
3. Touchez le crayon à côté du mot et saisissez le vôtre, pour chaque langue.

**Bon à savoir**

- Le mot du produit reste affiché sous le vôtre, pour que vous voyiez ce que vous remplacez.
- **Réinitialiser** supprime votre mot au lieu de copier celui du produit. Le terme suit alors le produit quand son vocabulaire change.
- Les termes sont regroupés selon l'endroit où ils apparaissent : **Légende**, **L'espace**, **Navigation**, **Réservation**, et **Séances** quand votre activité propose des séances.
- **Séances** regroupe ce que vous proposez et qui le donne. Votre type d'activité apporte ses propres mots : les intervenants d'un studio sont des professeurs ; un cabinet donne des rendez-vous avec des thérapeutes ; un salon donne des rendez-vous avec des coiffeurs. Un mot que vous saisissez remplace celui de votre type d'activité. Sous chaque mot, **Mot de votre genre d’activité** signale le mot de votre type d'activité et **Mot du produit** celui du produit.

**Voir aussi:** [Couleurs](help:user.workspace.settings.colours)

<!-- anchor: user.workspace.settings.colours -->
### Couleurs

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que l'application porte votre couleur. Choisissez-en une et l'application en déduit ses thèmes clair et sombre.

<p><img src="images/user-workspace-settings-colours--colours.fr.jpg" width="280"></p>

**Étapes**

1. Dans [Espace](app:/workspace-settings?section=appearance), ouvrez **Apparence et libellés** et touchez **Couleurs**. La ligne est là tant que **Couleurs de l’espace** est activée dans les fonctionnalités.
2. Touchez l'une des couleurs, ou saisissez un code comme #0F766E dans **Couleur**.
3. Vérifiez **Ce que cela donne**, en **Clair** et en **Sombre**.
4. Touchez **Enregistrer**. **Couleurs du produit** supprime les vôtres.

**Bon à savoir**

- L'application garde son propre contraste. Si une couleur était illisible quelque part, elle est refusée et l'écran nomme la paire concernée.
- Sous **Couleurs des salles**, vous pouvez ajouter jusqu'à huit couleurs à vous pour les pièces du plan.
- Le logo DesKilo, les couleurs des états des places et le bandeau qui dit si un espace est réel ou de test ne sont jamais modifiés.

**Voir aussi:** [Motif](help:user.workspace.settings.pattern) · [Icône de l’entreprise](help:user.workspace.settings.branding)

<!-- anchor: user.workspace.settings.pattern -->
### Motif

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que votre espace se distingue facilement des autres auxquels une personne appartient.

<p><img src="images/user-workspace-settings-colours--pattern.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Couleurs](app:/settings/colours).
2. Sous **Motif**, touchez **Uni**, **Rayures**, **Pois**, **Quadrillage** ou **Vagues**.

**Bon à savoir**

- Le motif dessine votre couleur sur la pastille de cet espace et pendant l'ouverture de l'espace. Dans Moi, en revanche, chaque entreprise porte l'une de quelques couleurs fixes, pour que l'on distingue les dates des unes et des autres.
- Il s'enregistre dès que vous le touchez.

**Voir aussi:** [Couleurs](help:user.workspace.settings.colours)

<!-- anchor: user.workspace.settings.branding -->
### Icône de l’entreprise

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que l’on voie d’un coup d’œil de quelle entreprise il s’agit. Chaque entreprise a une seule icône : son image, ou une ou deux lettres sur une couleur, ou, tant que rien n’est choisi, les premières lettres de son nom.

<p><img src="images/user-workspace-settings-branding.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Espace](app:/workspace-settings?section=business), rubrique **Activité**, et touchez **Icône de l’entreprise**. L’étape **Nom, pays et fuseau horaire** du [guide de mise en place](help:user.start.questionnaire) a la même ligne, et [Couleurs](app:/settings/colours) propose le même choix plus bas.
2. Pour une image, allez à **Image**, touchez **Choisir une image** et prenez un logo ou une photo.
3. **Choisir le carré** s’ouvre. Faites glisser l’image ou déplacez-la avec les flèches, et changez la **Taille de l’image**, jusqu’à ce que le carré contienne l’essentiel. Pour un logo large, activez **Montrer l’image entière, avec de l’espace autour**. En dessous, vous voyez l’icône en trois tailles, en **Clair** et en **Sombre**. Touchez **Utiliser cette image**.
4. Pour des lettres, saisissez-en une ou deux sous **Lettres**, touchez une couleur, puis **Enregistrer**.
5. **Retirer** enlève l’image ou les lettres. **Terminé** ferme le formulaire.

<p><img src="images/user-workspace-settings-branding-square.fr.jpg" width="280"></p>

**Bon à savoir**

- L’image passe avant les lettres, et les lettres passent avant les premières lettres du nom. Vous pouvez choisir les deux : une fois l’image retirée, vos lettres reviennent.
- L’icône accompagne le nom dans [Mes lieux](app:/me/spaces), là où vous passez d’une entreprise à l’autre, dans les messages, et à côté des réservations, des dates et des cours. Le menu montre aussi l’image sous le nom de l’entreprise. Elle ne remplace jamais le logo DesKilo.
- Une entreprise est toujours un carré aux coins arrondis, une personne un cercle. L’icône aide à distinguer les entreprises ; elle ne prouve rien sur l’identité d’une entreprise.
- Deux entreprises n’ont jamais les mêmes lettres sur la même couleur : l’application en demande alors d’autres. Qui ne fait pas partie de l’entreprise ne voit que les premières lettres de son nom. Les détails propres à une photo, comme le lieu de la prise de vue, ne sont pas conservés.

**Voir aussi:** [Couleurs](help:user.workspace.settings.colours) · [Mes lieux](help:user.me.home)

<!-- anchor: user.workspace.settings.desk-transparency -->
### Transparence des tables

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous avez dessiné le plan sur une photo et voulez que la pièce apparaisse à travers le mobilier.

<p><img src="images/user-workspace-settings-appearance--desk-transparency.fr.jpg" width="280"></p>

**Étapes**

1. Dans [Espace](app:/workspace-settings?section=appearance), ouvrez **Apparence et libellés**.
2. Faites glisser le curseur **Transparence des tables**. La valeur s'affiche comme **Opacité**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Baissez l'opacité pour que la photo de fond d'un étage apparaisse à travers les tables.
- Remontez-la à 100 % quand les places comptent plus que la pièce.

**Voir aussi:** [Dessiner pièces, tables et places](help:user.space.editor.rooms)

<!-- anchor: user.workspace.settings.clock -->
### Régler la date et l’heure d’une entreprise de test

**Public:** Propriétaire

Vous choisissez le jour où se trouve une entreprise de test, pour voir une fin de mois ou un rappel sans attendre. Une vraie entreprise est toujours à l’heure réelle.

1. Activez **Date et heure d’une entreprise de test** dans les fonctions.
2. Ouvrez **Date et heure de cette entreprise de test** dans les réglages de l’entreprise.
3. Choisissez une date et une heure, ou appuyez sur **Jour suivant** ou **Début du mois suivant**.
4. Lisez ce qui va se passer, puis appuyez sur **Appliquer cette date**. Les jours intermédiaires sont parcourus un par un, chacun avec ses tâches.
5. Si un jour s’arrête, corrigez la cause et appuyez sur **Réessayer ce jour**.
6. Appuyez sur **Revenir à l’heure réelle** à la fin. Les factures et les réservations gardent leur date.

Tous ceux qui travaillent dans l’entreprise voient la date en haut de chaque page. Une entreprise qui a eu une date choisie reste une entreprise de test. De là, le propriétaire revient aussi à l’heure réelle. Les factures, commandes, paiements en ligne et réservations disent quand ils ont été créés en réalité, et la liste des changements dit qui a changé la date.

**Voir aussi:** [Dessiner pièces, tables et places](help:user.space.editor.rooms)

<!-- anchor: user.workspace.settings.move -->
### Déménager une entreprise vers un autre serveur

**Public:** Propriétaire

Depuis les réglages de votre entreprise, vous la laissez déménager vers un autre serveur DesKilo. Les opérateurs des deux serveurs font le reste.

1. Activez **Entreprises sur d'autres serveurs** dans les fonctions.
2. Ouvrez **Espace**, **Activité**, **Déménager vers un autre serveur**.
3. Appuyez sur **Saisir la ligne du nouveau serveur**, collez la ligne entière et appuyez sur **Vérifier le serveur**. L’application demande au serveur de cette adresse qui il est.
4. Lisez le nom, l’adresse et le pays. Appuyez sur **Donner mon accord** et confirmez avec votre second facteur.

**Bon à savoir**

- Une entreprise avec des membres ne déménage pas encore.
- La page indique ce que vous reconnectez sur le nouveau serveur : compte de paiement, factures électroniques, caisses, bornes et autres. Une ligne passe d’elle-même à **De nouveau connecté**.
- Avant le démarrage, elle indique combien de factures, de relances et d’écritures récurrentes le premier passage crée.
- Si un prestataire signale encore un paiement à l’ancien serveur, il figure là-bas sous **Arrivé en retard**. Le nouveau serveur le comptabilise de lui-même. Vous comparez à la main les remboursements et les rétrofacturations.
- **Partenaires sur d’autres serveurs** indique pour chaque entreprise connectée si l’ancien serveur lui a dit où vous êtes maintenant. **Pas joint** signifie : prévenez-la vous-même.
- Les clés ne déménagent pas. Sur le nouveau serveur, choisissez **Créer l’invitation** à côté de chaque partenaire et envoyez-la par un contact qu’il connaît. Quand les deux ont accepté, les commandes en cours reprennent d’elles-mêmes.
- Rien ne déménage quand vous donnez votre accord. Tant que l’ancien serveur n’a pas laissé partir l’entreprise, vous pouvez accepter une autre place, et l’entreprise peut rester où elle est.
- Après la dernière étape, plus personne ne peut écrire sur l’ancien serveur.
- Le code ouvre la copie une seule fois. L’application ne le montre que sur cette page et ne le garde nulle part sur votre appareil.

Sur le nouveau serveur, la même page montre au propriétaire **Qui est arrivé** : qui a confirmé avec son code, qui a pris sa place sans code et qui n’est pas encore arrivé.

**Voir aussi :** [Qui fait quoi](Guide-de-demarrage#déménager-une-entreprise-vers-un-autre-serveur)

<!-- anchor: user.workspace.moved -->
### Quand votre établissement a déménagé

**Public:** Tout le monde

Un établissement peut déménager vers un autre serveur DesKilo. Si vous l’ouvrez ensuite ici, une page vous dit d’abord où il est désormais et depuis quand. Plus rien ne peut être modifié ici ; ce que vous voyez est l’état de ce jour-là.

1. Appuyez sur **Afficher mon code**. La page affiche un code qui n’appartient qu’à vous. Copiez-le ou notez-le.
2. Appuyez sur **Y aller** et connectez-vous au nouveau serveur, ou appuyez sur **Copier l’adresse** et saisissez-la à la main.
3. Sur le nouveau serveur, ouvrez **J’étais déjà membre** et saisissez le code.
4. Appuyez sur **Obtenir mes données** pour télécharger ce qui est enregistré ici à votre sujet.
5. Appuyez sur **Voir l’établissement tel qu’il était** pour le consulter. Vous pouvez lire, pas modifier.

Le propriétaire y trouve aussi l’accès à la page du déménagement.

Quand le propriétaire accepte la suppression des anciennes données, la page indique le jour. Allez sur le nouveau serveur avant ce jour : ensuite, votre code ne fonctionne plus.

<!-- anchor: user.workspace.old-records -->
### Anciennes données sur ce serveur

**Public:** Propriétaire

Votre établissement a déménagé, et ses anciennes données sont encore sur l’ancien serveur. Vous décidez si elles sont supprimées. Sans votre accord, elles restent.

1. Sur l’ancien serveur, ouvrez **Ce qui vous attend** et appuyez sur la ligne des anciennes données. Elle apparaît quelques jours avant la question du serveur.
2. Si la page propose un fichier, appuyez sur **Enregistrer le fichier** ou **Je n’en ai pas besoin**. Il contient ce que seul l’ancien serveur sait : qui a lu quel enregistrement, et les paiements arrivés tard.
3. Lisez ce qui part et ce qui reste. La page nomme le serveur à côté de votre établissement. Appuyez sur **Oui, les supprimer** ou **Non, les garder**.
4. Pour un oui, saisissez le nom de l’établissement et confirmez avec votre second facteur.

**Bon à savoir**

- L’opérateur du serveur fixe après combien de jours vous êtes interrogé. Au départ, c’est 30.
- Les anciennes données sont supprimées sept jours après votre oui, pendant la nuit. Jusque-là, **Retirer mon accord** les garde.
- Après un non, elles restent, et la question revient plus tard.
- Ce qui est supprimé ne peut pas être récupéré. L’ancien serveur garde le nom de l’établissement, où il est désormais et le jour du déménagement. Les partenaires y gardent les commandes qu’ils partagent avec vous.
- Dès que la suppression commence, les codes de l’ancien serveur ne fonctionnent plus. Avant de dire oui, regardez sur le nouveau serveur qui n’est pas encore venu.

**Voir aussi :** [Quand votre établissement a déménagé](#quand-votre-établissement-a-déménagé)

<!-- anchor: user.workspace.member-before -->
### J’étais déjà membre

**Public:** Tout le monde

Votre établissement est arrivé sur ce serveur depuis un autre. Avec le code de l’ancien serveur, vous y retrouvez votre place, avec vos réservations et vos documents.

1. Sur la page où vous saisissez une invitation, appuyez sur **J’étais déjà membre**.
2. Saisissez le code. Les espaces, les tirets, les minuscules et les majuscules ne comptent pas.
3. Appuyez sur **Confirmer**, puis sur **Ouvrir**.

Si vous deviez encore être admis avant le déménagement, vous continuez d’attendre ici. Après dix codes faux en une heure, vous devez attendre une heure. Une adhésion en pause n’a pas de code : demandez au propriétaire.

**Si l’établissement vous a donné lui-même un code,** saisissez-le au même endroit. Il est valable sept jours. Vous êtes alors de nouveau membre, mais vos étoiles, vos favoris et le reste de ce qui est personnel attendent : saisissez ici aussi votre code de l’ancien serveur, et ils arrivent à leur tour.

Si une page dit que l’établissement a mis fin à cette adhésion et que vous pensez que c’est une erreur, adressez-vous à l’établissement.

<!-- anchor: user.workspace.settings.public-page -->
### Page publique de l'espace

**Public:** Propriétaire

Vous voulez que les personnes extérieures à votre espace le trouvent et voient ce qu'il propose.

Choisissez **Équipements** et **Accessibilité** uniquement pour des faits que vous pouvez confirmer. Une case non cochée ne publie aucune information sur ce point ; elle ne signifie pas que l’entreprise est inaccessible. Les **Horaires d’ouverture** suivent les jours, les heures et le fuseau configurés pour une entreprise avec des places réservables. Utilisez **Modifier les disponibilités** pour les changer. Tant que ces horaires ne sont pas configurés, la page indique **Non publié**. Une entreprise sans places réservables peut rédiger une note sur ses horaires habituels dans son propre fuseau. Il ne s’agit ni d’une disponibilité en temps réel ni d’une liste de fermetures. Modifier un autre champ conserve ces faits ; décocher un choix le retire de la liste publiée.

<p><img src="images/user-workspace-settings-public-page.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez la [Page publique de l'espace](app:/settings/public-page), ou touchez-la dans **Espace**, sous **Activité**.
2. Activez **Visible dans l’annuaire public**.
3. Choisissez le type d'hôte, et complétez **Description**, **Adresse publique**, **E-mail public**, **Téléphone public** et **Site internet**.
4. Touchez **Enregistrer et voir la vue externe**.

**Bon à savoir**

- Les champs marqués **Repris des informations de l’espace** suivent les informations propres à l'espace. **Utiliser les informations de l’espace** les rétablit après modification.
- **Rétablir toutes les données publiques depuis les informations de l’espace** remplace chaque champ qui a un équivalent dans l'espace.
- Les administrateurs peuvent choisir eux-mêmes s'ils sont affichés comme administrateurs publics.
- La page d'une entreprise de test porte la marque **Test** pour chaque visiteur. Tant que le côté réel est publié aussi, Découvrir ne montre que celui-ci ; la page du côté de test s'ouvre toujours par son adresse.

**Voir aussi:** [Découvrir et le réseau public](help:user.collaborate.discover)

<!-- anchor: user.roles.matrix -->
### La matrice des rôles

**Public:** Propriétaire · Copropriétaire

Vous voulez décider des permissions que détient chaque rôle. **Rôles** montre une carte par rôle, avec une coche pour chaque permission détenue.

[Simulation en anglais](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=fr-access) · Sam peut donner un cours sans accéder aux comptes du studio. Comparez ce rôle avec son espace de travail indépendant.

<p><img src="images/user-roles-matrix.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Rôles](app:/roles).
2. Sur la carte d'un rôle, cochez ou décochez une permission comme **Gérer les rôles et permissions**, **Gérer les membres**, **Modifier les réglages de l'espace** ou **Émettre les factures et rapprocher les paiements**.

**Bon à savoir**

- Chacun a exactement un rôle de base : Utilisateur, Administrateur, Copropriétaire ou Propriétaire. Les autres rôles s'y ajoutent et ne retirent jamais rien.
- Le propriétaire détient toujours toutes les permissions, cette carte est donc verrouillée. Un copropriétaire peut en détenir moins.
- Toute personne qui ne peut pas gérer les rôles voit la matrice en lecture seule, avec **Votre rôle** en surbrillance.
- Une permission est vérifiée par le serveur partout : la décocher la retire donc partout à la fois.
- L'entrée **Rôles** s'affiche quand la fonctionnalité **Gestion des rôles** est activée.

**Voir aussi:** [Les rôles que cet espace définit](help:user.roles.space) · [Copropriétaires](help:user.roles.co-owners)

<!-- anchor: user.roles.space -->
### Les rôles que cet espace définit

**Public:** Propriétaire · Copropriétaire

Vous voulez des rôles adaptés à votre espace, comme un hôte ou un comptable, en plus des rôles de base.

<p><img src="images/user-roles-space.fr.jpg" width="280"></p>

**Étapes**

1. Dans [Rôles](app:/roles), touchez **Les rôles de cet espace**, ou ouvrez [Les rôles de cet espace](app:/settings/roles-of-this-space). Cet écran apparaît quand la fonctionnalité **Rôles définis par cet espace** est activée.
2. Touchez **Ajouter un rôle**.
3. Donnez un nom au rôle, puis choisissez **Ce qu'il ajoute**.
4. Touchez **Enregistrer le rôle**.
5. Pour le donner à un membre, ouvrez la page du membre, trouvez **Rôles** et touchez **Ajouter un rôle**.

**Bon à savoir**

- Chaque rôle ajoute des permissions à ce que ses titulaires peuvent déjà faire. Aucun ne retire quoi que ce soit, et le propriétaire garde toujours toutes les permissions.
- Un rôle dont vous ne voulez plus peut être mis de côté en désactivant **En usage**.
- La clé du rôle ne change jamais : les personnes qui le détiennent y sont rattachées.
- Personne ne peut se donner un rôle à soi-même. Un rôle qui gère les rôles ne peut être donné que par le propriétaire.

**Voir aussi:** [La matrice des rôles](help:user.roles.matrix)

<!-- anchor: user.roles.co-owners -->
### Copropriétaires

**Public:** Propriétaire

Vous voulez que l'espace survive si vous vous retirez un jour.

**Étapes**

1. Ouvrez [Membres et forfaits](app:/members) et choisissez le membre.
2. Sous **Copropriété**, choisissez un copropriétaire actif ou un successeur.
3. Pour transmettre tout de suite, choisissez **Promouvoir propriétaire maintenant**.

**Bon à savoir**

- Un copropriétaire actif a dès maintenant les permissions du propriétaire. Un successeur, signalé par **Successeur**, attend et devient propriétaire quand il est activé ou quand le propriétaire part.
- Si le dernier propriétaire part, le meilleur copropriétaire devient propriétaire automatiquement, actif avant successeur.
- Les copropriétaires font partie de la fonctionnalité **Copropriétaires**.

**Voir aussi:** [Copropriété](help:user.members.co-ownership) · [La matrice des rôles](help:user.roles.matrix)

<!-- anchor: user.kiosk.mode -->
### Mode borne : une tablette murale pour le pointage

**Public:** Propriétaire · Administrateur·rice

Vous voulez une tablette près de la porte où l'on pointe avec un badge.

**Étapes**

1. Créez un compte pour la tablette, rejoignez l'espace avec lui et, dans [Membres et forfaits](app:/members), utilisez **Transformer en borne** sur ce membre.
2. Vérifiez que le **Mode borne** est activé dans [Fonctionnalités](app:/features).
3. Sur la tablette, ouvrez l'application. Elle demande **Démarrer le mode borne ?**. Touchez **Démarrer le mode borne**.
4. Un membre touche une place, ou **Ce niveau**, et présente un badge : une carte, ou un code QR imprimé.

**Bon à savoir**

- Le mode borne ne démarre jamais tout seul. **Pas maintenant — ouvrir l'appli normalement** ouvre l'application comme d'habitude, ce qui est pratique pour la mise en place.
- En mode borne, la tablette n'affiche que le plan. Pour en sortir, vous redémarrez la tablette. Pour redonner au compte son statut de membre ordinaire, utilisez **Appareil borne** sous **Réglages** sur l'appareil ou **Rétablir comme membre** dans **Membres et forfaits**.
- La feuille qui s'ouvre nomme la règle qu'elle suit. Un jour de fermeture, la borne indique d'emblée que l'espace est fermé aujourd'hui.
- Le badge fait office de confirmation : il identifie le membre, exécute l'action et l'écran se vide pour la personne suivante. Une place tenue par quelqu'un d'autre montre qui la tient et renvoie vers l'application.
- Personne ne retrouve les choix de la personne précédente. Après une minute sans toucher, la feuille ouverte demande **Êtes-vous toujours là ?** et se ferme 15 secondes plus tard (vous réglez ces deux durées à l'étape [Borne et badges](app:/setup/step/kiosk) de la configuration) ; **Il me faut plus de temps** la laisse ouverte plus longtemps. La réservation part de l'heure qu'il est, même si la feuille est ouverte depuis longtemps, et après un badge non reconnu, tout ce qui a été choisi est encore là.
- Là où l'entreprise décide des espaces entiers, un niveau réservé sur la tablette attend cette décision, comme dans l'application. La tablette affiche alors **Réservé. L'entreprise doit encore en décider.**
- Les badges ont leurs propres fonctionnalités, **Badges RFID / NFC** et badges QR, toutes deux sous **Mode borne**.
- Une tablette murale ne peut pas être montrée ici : la borne ne démarre que sur un appareil marqué comme tel.
- Avec **Cours et rendez-vous** activés, la tablette enregistre aussi l’arrivée aux séances. Une entreprise avec des places garde son plan et propose **Pointage des séances** dans le coin ; un studio sans places affiche le pointage seul. La personne présente son badge et son arrivée est enregistrée sur sa place dans la séance ouverte en ce moment. Un badge inconnu ou retiré, une personne sans séance ouverte et une tablette qui n’est plus une borne sont refusés, chacun avec sa raison. Si la réponse n’arrive pas, présenter à nouveau le badge est sans risque : personne n’est enregistré deux fois.

**Voir aussi:** [Pointage par badge NFC](help:user.badges.nfc) · [Codes QR des espaces (PDF)](help:user.workspace.export.space-qr)

<!-- anchor: user.badges.nfc -->
### Pointage par badge NFC

**Public:** Propriétaire · Administrateur·rice

Vous voulez que les membres pointent en approchant une carte, sans téléphone.

<p><img src="images/user-badges-nfc.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Badges RFID / NFC](app:/nfc-config).
2. Activez **Activer le pointage par badge NFC**.
3. Lisez la ligne **Cet appareil** : elle dit si cet appareil sait lire les cartes.
4. Donnez une carte à chaque membre dans [Membres et forfaits](app:/members) : ouvrez les badges du membre, touchez **Enregistrer une carte**, puis tenez la carte contre le dos de l'appareil.

**Bon à savoir**

- Il faut un appareil Android avec NFC. Les iPad n'ont pas de NFC, et les badges QR y fonctionnent quand même.
- Le gestionnaire de badges permet aussi d'émettre un **Nouveau badge**, d'en **Révoquer** un et de l'**Enregistrer en PDF** pour l'imprimer. Un badge révoqué peut être supprimé définitivement.
- **Me connecte** est désactivé par défaut : un badge qui vous pointe ne vous connecte pas tant que le membre ne le choisit pas.
- Chaque membre peut aussi créer son propre badge dans ses réglages personnels.
- Sécurité de la connexion par badge : les échecs de PIN de toutes les cartes de l’espace partagent un plafond, de 50 par défaut pendant la fenêtre de blocage (15 minutes par défaut). Dans les paramètres de l’espace → Sécurité, un propriétaire peut abaisser ce plafond entre 1 et 50. Lorsqu’il est atteint, la connexion par badge est suspendue jusqu’à la sortie des tentatives de cette fenêtre et les propriétaires reçoivent une alerte dans les événements. Les autres espaces restent disponibles.
- Lorsque vous gérez les badges d’un membre, un avis demande de renouveler le PIN si sa longueur enregistrée est inférieure au minimum actuel ou inconnue parce qu’il a été créé avant le suivi de longueur. Les anciens PIN restent utilisables jusqu’à leur modification par leur propriétaire ; le gestionnaire ne révèle ni le PIN ni son empreinte.

**Voir aussi:** [Une tablette murale pour le pointage](help:user.kiosk.mode)


<!-- anchor: user.documents.add -->
### Ajouter un document à la bibliothèque

**Public:** Propriétaire · Administrateur·rice

Vous voulez réunir vos statuts, guides, états financiers et comptes rendus au même endroit pour les membres qui en ont besoin. La bibliothèque contient des liens, pas des fichiers.

<p><img src="images/user-documents-add.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Documents](app:/documents) et touchez le bouton plus.
2. Remplissez **Intitulé** et **Lien (https://…)**.
3. Choisissez **Stocké sur**, **Catégorie** et **Visible par**.
4. Touchez **Enregistrer**.

**Bon à savoir**

- La bibliothèque demande la fonctionnalité **Bibliothèque de documents**, et la permission de la gérer.
- Retirez un document avec sa corbeille : elle demande d'abord **Retirer le document ?**
- Les membres autorisés à ouvrir la bibliothèque voient les documents auxquels ils ont droit, regroupés par catégorie.

**Voir aussi:** [Intitulé du document](help:user.documents.title) · [Lien](help:user.documents.url) · [Visible par](help:user.documents.role)

<!-- anchor: user.documents.title -->
### Intitulé du document

**Public:** Propriétaire · Administrateur·rice

Vous voulez que les membres reconnaissent un document au premier coup d'œil.

**Étapes**

1. Dans le formulaire d'ajout de document, saisissez l'**Intitulé**.

**Bon à savoir**

- Un document a besoin d'un intitulé et d'un lien https://, sinon **Enregistrer** est refusé.
- Écrivez-le pour le lecteur : c'est la ligne qu'il voit dans la bibliothèque.

**Voir aussi:** [Ajouter un document à la bibliothèque](help:user.documents.add)

<!-- anchor: user.documents.url -->
### Lien

**Public:** Propriétaire · Administrateur·rice

Vous voulez que le document s'ouvre là où il se trouve déjà.

**Étapes**

1. Collez le lien de partage de votre espace de stockage dans **Lien (https://…)**.

**Bon à savoir**

- DesKilo conserve le lien, pas le fichier. Les droits d'accès restent gérés là où se trouve le document.
- Le lien doit commencer par https://.

**Voir aussi:** [Stocké sur](help:user.documents.provider)

<!-- anchor: user.documents.provider -->
### Stocké sur

**Public:** Propriétaire · Administrateur·rice

Vous voulez que les membres voient où le document est conservé.

**Étapes**

1. Choisissez **Stocké sur** : Google Drive, OneDrive, SharePoint, Dropbox, Nextcloud ou **Lien**.

**Bon à savoir**

- C'est une étiquette avec une icône. Rien n'est récupéré pour vous.

**Voir aussi:** [Lien](help:user.documents.url)

<!-- anchor: user.documents.category -->
### Catégorie

**Public:** Propriétaire · Administrateur·rice

Vous voulez que la bibliothèque se lise comme une étagère bien rangée.

**Étapes**

1. Choisissez une **Catégorie** : **Statuts et juridique**, **Guides et manuels**, **États financiers**, **Comptes rendus** ou **Autres documents**.

**Bon à savoir**

- La bibliothèque regroupe les documents sous ces rubriques, et n'affiche une rubrique que si elle contient un document.

**Voir aussi:** [Visible par](help:user.documents.role)

<!-- anchor: user.documents.role -->
### Visible par

**Public:** Propriétaire · Administrateur·rice

Vous voulez certains documents pour tout le monde et d'autres pour le bureau seulement.

**Étapes**

1. Choisissez **Visible par** : **Tous les membres**, **Admins et propriétaires** ou **Propriétaires uniquement**.

**Bon à savoir**

- Le serveur le fait respecter. Un membre qui n'a pas le droit de voir un document ne le reçoit pas du tout.

**Voir aussi:** [Ajouter un document à la bibliothèque](help:user.documents.add)

<!-- anchor: user.workspace.export.space-xml -->
### Exporter l'espace (XML)

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez un fichier contenant le plan et les réglages, pour le garder en sauvegarde, le réutiliser ou le déplacer vers un autre espace.

<p><img src="images/user-workspace-settings-tools--tools.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Espace](app:/workspace-settings?section=tools) et allez à **Modèles et données**.
2. Touchez **Exporter l'espace (XML)**.

**Bon à savoir**

- Il contient les réglages et le plan. Il ne contient jamais de membres, de réservations ni de données financières, ni le code d'invitation ou les identifiants de paiement.
- Avec **Configuration dans le fichier de l'espace** activée, le fichier contient aussi les tarifs, les taux de TVA, les règles, les rôles, vos propres unités, vos activités, services et carnets, et les salles des cours. Un professeur, un client, un carnet vendu et un compteur ne voyagent jamais, et un prix garde sa devise : un espace qui compte dans une autre indique les siens.
- Les listes que vous préparez voyagent aussi : groupes et variantes d'articles, catégories de dépenses, groupes de clients, conditions de paiement, frais, pass invités et prix des places. Les codes d'articles, les recettes, les rapports et tout ce qui touche à la caisse restent, comme un prix convenu avec un professeur.
- Le fichier est enregistré sur votre appareil.

**Voir aussi:** [Importer l'espace (XML)](help:user.workspace.export.space-import)

<!-- anchor: user.workspace.export.space-import -->
### Importer l'espace (XML)

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez appliquer un fichier exporté à un espace.

**Étapes**

1. Dans [Espace](app:/workspace-settings?section=tools), sous **Modèles et données**, touchez **Importer l'espace (XML)**.
2. Choisissez le fichier et lisez l'aperçu : étages, bureaux, tables, places et configuration.
3. Touchez **Remplacer et importer**.

**Bon à savoir**

- Cela remplace le plan actuel et écrase les réglages. Impossible de revenir en arrière.
- Ce que cet espace a sous le même nom reste tel quel, comme ce qui a été modifié ici. L'aperçu nomme chaque ligne qui n'arrive pas et pourquoi, et ensuite **Non appliqué** les nomme de nouveau, avec **Configurer** à côté de ce que vous complétez ici. Un modèle appliqué à un espace répond de la même façon et cite sous **Encore à faire ici** les cours qui attendent encore un professeur.
- Dès qu'un espace a des réservations, seule la configuration est appliquée. Le plan est conservé, et l'application le dit.
- Un fichier illisible, ou qui ne vient pas de DesKilo, est refusé avec un message clair.
- Quand le fichier contient une configuration et que **Configuration dans le fichier de l'espace** est désactivée dans cet espace, l'application demande d'abord : **Activer et appliquer** l'applique, **Importer sans la configuration** importe le reste, et l'aperçu indique alors « Configuration : non appliquée. » Seule une personne qui peut modifier la configuration se voit proposer de l'activer.

**Voir aussi:** [Exporter l'espace (XML)](help:user.workspace.export.space-xml)

<!-- anchor: user.workspace.export.library -->
### Bibliothèque d'espaces

**Public:** Propriétaire · Copropriétaire · Administrateur·rice avec l'autorisation

Vous voulez partir d'une configuration que quelqu'un a préparée, ou garder la vôtre sous un nom. La bibliothèque montre les deux, et vous pouvez regarder dans chacune avant de prendre quoi que ce soit.

**Étapes**

1. Activez **Bibliothèque d'espaces** dans [Fonctionnalités](app:/features).
2. Ouvrez [Espace](app:/workspace-settings?section=tools), allez à **Modèles et données** et touchez **Bibliothèque d'espaces**.
3. Sous **Partir de la bibliothèque**, vous trouvez ce que l'application apporte et ce que d'autres vous proposent. Sous **Vos modèles**, vous trouvez ce que vous avez enregistré.
4. Touchez **Voir le contenu** sur une carte. Vous lisez ce que la configuration apporte, et **Tous les réglages** les cite un par un.

**Bon à savoir**

- Une carte dit combien d'étages, de tables et de places viennent avec elle, ou **Sans plan**. En dessous, vous lisez une description et qui peut la voir.
- Regarder ne change rien dans votre espace.
- Toute personne qui peut ouvrir les réglages de l'espace voit la bibliothèque. Seul un propriétaire ou un copropriétaire actif enregistre, prend et partage.

**Voir aussi:** [Enregistrer cet espace comme modèle](help:user.workspace.export.library-save) · [Prendre une configuration dans la bibliothèque](help:user.workspace.export.library-take) · [Partager une configuration](help:user.workspace.export.library-share)

<!-- anchor: user.workspace.export.library-save -->
### Enregistrer cet espace comme modèle

**Public:** Propriétaire · Copropriétaire

Vous voulez garder la façon dont votre espace est configuré, pour une deuxième maison ou pour quelqu'un qui commence.

**Étapes**

1. Dans la [bibliothèque](app:/library), touchez **Créer un modèle**.
2. Saisissez un **Nom du modèle**.
3. Sous **Ce qui voyage**, décochez les parties qui doivent rester chez vous.
4. Lisez ce qui figure sous **Jamais publié**, et les noms qui partent avec le plan.
5. Choisissez sous **Qui peut le voir**, puis touchez **Enregistrer**.

**Bon à savoir**

- Vos prix voyagent. Un espace qui compte dans une autre devise ne les prend pas.
- Les personnes ne voyagent jamais, ni ce qu'elles ont réservé ou acheté, ni qui donne un cours. Votre adresse, vos numéros fiscaux et légaux, vos coordonnées bancaires, vos sites, la mise en page de vos documents et les liens vers vos documents restent aussi chez vous. Les **Textes d'invitation** ne voyagent que si vous les cochez.
- Quand un texte nomme une personne ou contient une adresse, un numéro ou un compte, rien n'est enregistré. L'application dit où il se trouve : retirez-le là, puis enregistrez de nouveau.
- Enregistrer de nouveau sous le même nom crée la version suivante, à la place de la précédente. Qui peut le voir ne change pas, sauf si vous le modifiez sous **Qui peut le voir**.

**Voir aussi:** [Partager une configuration](help:user.workspace.export.library-share) · [Exporter l'espace (XML)](help:user.workspace.export.space-xml)

<!-- anchor: user.workspace.export.library-take -->
### Prendre une configuration dans la bibliothèque

**Public:** Propriétaire · Copropriétaire

Vous voulez utiliser une configuration préparée sans perdre ce que vous avez. Un aperçu montre d'abord chaque partie, et vous décidez.

**Étapes**

1. Dans la [bibliothèque](app:/library), touchez **Voir les changements** sur la carte.
2. Lisez l'état de chaque partie : **Nouveau**, **Modifie l'existant**, **Déjà identique** ou **À examiner**.
3. Cochez ce que vous voulez. Ce qui est nouveau est déjà coché. Ce qui modifierait l'existant ne l'est pas, ni une partie que vous avez changée ici : elle porte **Personnalisé ici**.
4. Touchez le bouton qui compte vos changements. Pour les prix et les rôles, l'application demande encore une fois.

**Bon à savoir**

- Ce que vous avez créé vous-même sous le même nom reste tel quel, et l'aperçu le cite.
- Quand vous avez renommé ou retiré quelque chose qu'une version précédente avait apporté, l'aperçu le cite sous « Renommé ou retiré ici ». Cochez cette partie et cela arrive à nouveau, à côté de ce que vous avez.
- Une fonction que vous utilisez n'est jamais désactivée. Ce que la configuration a d'activé s'active.
- Au-dessus du bouton, l'application dit ce qui n'est pas repris : les prix dans une autre devise et les taux de TVA d'un autre pays. Les choses elles-mêmes arrivent ; choisissez ensuite leur taux de TVA.
- Ce qui arrive sans prix reste désactivé jusqu'à ce que vous en fixiez un. Ensuite, **Non appliqué** cite ce qui n'est pas arrivé, et **Encore à faire ici** ce qui reste à faire.
- Quand une version plus récente est là, la carte le dit et cite la version que vous utilisez. **Voir les nouveautés** ouvre le même aperçu : rien n'est mis à jour tout seul. Une place qui porte un autre nom dans la nouvelle version arrive à côté de l'ancienne.

**Voir aussi:** [Bibliothèque d'espaces](help:user.workspace.export.library) · [Importer l'espace (XML)](help:user.workspace.export.space-import)

<!-- anchor: user.workspace.export.library-share -->
### Partager une configuration

**Public:** Propriétaire · Copropriétaire

Vous voulez que quelqu'un d'autre travaille comme vous : une personne, une entreprise à laquelle vous êtes lié, ou toutes les maisons de votre organisation.

**Étapes**

1. Dans la [bibliothèque](app:/library), ouvrez le menu de la configuration sous **Vos modèles** et choisissez **Les personnes que j'invite**. L'application montre ce qu'elle contient et vous demande de confirmer.
2. Ouvrez de nouveau le menu et touchez **Partager…**.
3. Saisissez une **Adresse e-mail** et touchez **Inviter**, touchez une entreprise sous **Entreprises liées**, ou activez « Toutes les maisons de » suivi du nom de votre organisation.
4. Pour la reprendre, touchez la croix à côté du nom, ou désactivez les maisons.

**Bon à savoir**

- Avec **Moi seulement**, personne d'autre ne la lit, même si des noms figurent dans la liste. La fenêtre le dit et propose de l'ouvrir. Avec **Tout le monde (la bibliothèque)**, toute personne qui se connecte ici peut la lire.
- Une personne invitée la lit dès qu'elle se connecte avec cette adresse. Dans une entreprise liée et dans les maisons, ceux qui les configurent la lisent. Un propriétaire ou un copropriétaire actif peut l'y prendre.
- Quand le lien prend fin ou qu'une maison quitte l'organisation, l'accès s'arrête aussitôt. Ce qui a été pris avant reste.
- Ce que d'autres ont pris leur appartient. Quand vous enregistrez une nouvelle version, leur bibliothèque le leur dit, et ils décident.

**Voir aussi:** [Enregistrer cet espace comme modèle](help:user.workspace.export.library-save) · [Organisation](help:user.workspace.settings.organisation)

<!-- anchor: user.workspace.export.config-pdf -->
### Exporter la configuration (PDF)

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez un document de tous les paramètres, à lire, à signer ou à remettre à un comptable.

<p><img src="images/user-workspace-export-reports.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Rapports](app:/reports?section=documents) et choisissez **Documents de l’espace**.
2. Touchez **Exporter la configuration (PDF)**.

**Bon à savoir**

- C'est un instantané complet des réglages, des membres et du plan. C'est un justificatif, pas une sauvegarde : seul le XML peut être réimporté.

**Voir aussi:** [Exporter l'espace (XML)](help:user.workspace.export.space-xml)

<!-- anchor: user.workspace.export.workspace-report -->
### Rapport de l'espace

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez l'espace sous forme de document : ses places, ses prix et ses règles.

**Étapes**

1. Ouvrez [Rapports](app:/reports?section=documents) et choisissez **Documents de l’espace**.
2. Touchez **Rapport de l'espace**.

**Bon à savoir**

- Il est produit par le modèle d'espace de l'éditeur de rapports, son aspect suit donc la mise en page que vous avez choisie.

**Voir aussi:** [Exporter la configuration (PDF)](help:user.workspace.export.config-pdf)

<!-- anchor: user.workspace.export.space-qr -->
### Codes QR des espaces (PDF)

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez une carte QR sur chaque place, table, bureau et étage, pour que l'on réserve ou pointe en la scannant.

**Étapes**

1. Ouvrez [Rapports](app:/reports?section=documents) et choisissez **Documents de l’espace**.
2. Touchez **Codes QR des espaces (PDF)**.
3. Choisissez **Taille de la carte**, **Taille du code QR** et **Informations sur la carte**, puis touchez **Enregistrer**.
4. Imprimez, découpez et collez chaque carte sur sa place.

**Bon à savoir**

- Il faut la fonctionnalité **Codes QR des espaces**.
- Scanner une carte ouvre la même feuille que celle de la borne.

**Voir aussi:** [Une tablette murale pour le pointage](help:user.kiosk.mode)

<!-- anchor: user.workspace.export.excel -->
### Exporter les données (Excel)

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez vos chiffres dans un tableur pour votre propre analyse.

**Étapes**

1. Ouvrez [Rapports](app:/reports?section=documents) et choisissez **Documents de l’espace**.
2. Touchez **Exporter les données (Excel)**.

**Bon à savoir**

- Il arrive sous forme d'un seul ZIP : un classeur avec un onglet pour les réservations, les paiements, les factures, les membres et le plan, un manifeste qui compte les lignes, et les fichiers stockés de l'espace.
- L'original de chaque facture électronique reçue se trouve inchangé, en XML ou en PDF, dans le dossier **e-invoices-received** du ZIP. Si l'un d'eux n'a pas pu être lu, le fichier **manifest.json** le nomme et dit pourquoi.
- Il faut la fonctionnalité **Export des données (Excel)** et l'autorisation d'exporter les données. C'est un export seulement : rien ne le relit.

**Voir aussi:** [Exporter l'espace (XML)](help:user.workspace.export.space-xml)

<!-- anchor: user.workspace.sites -->
### Sites

**Public:** Propriétaire · Administrateur·rice

Vous gérez plus d'une adresse et voulez que chaque étage et chaque membre appartienne au bon site.

**Étapes**

1. Activez **Sites** dans [Fonctionnalités](app:/features).
2. Ouvrez [Sites](app:/settings/sites) et touchez **Ajouter un site**.
3. Remplissez **Nom du site**, **Rue et numéro**, **Code postal**, **Ville** et **Pays**. Le formulaire commence par l'adresse de votre entreprise : remplacez-la par celle du site. Seul le nom est obligatoire.
4. Enregistrez, puis choisissez les étages qui en font partie. **À partir de quand ?** demande le jour où l'étage change de site ; aujourd'hui est proposé.

**Bon à savoir**

- **Sites** n’a pas besoin de places : un studio ou un commerce qui a une deuxième adresse l’active aussi. Seule une activité avec des places a des niveaux à choisir.
- Le site par défaut porte l'adresse de l'espace. Le site d'attache d'un membre est l'adresse figurant sur ses documents.
- Un étage reste sur son site si deux baux en cours devaient alors couvrir le même lieu. Donnez d'abord au lieu un dernier jour dans l'un des baux : voir [Les lieux couverts par un bail](help:user.money.purchases.lease.places).
- Ce qui précède ce jour reste à l'ancien site : ses coûts et ses réservations. **Sites précédents**, sous l'étage, nomme chacun avec ses jours.
- Un étage change de site aujourd'hui ou à un jour passé, jamais dans une période close des livres. Le refus indique le premier jour ouvert.
- **Connu depuis** signifie que le site d'avant ce jour n'a pas été enregistré. Les coûts d'un jour antérieur figurent au premier site connu.
- **Supprimer ce site** renvoie ses étages et ses membres au site par défaut.
- Un site qui est sa propre entité juridique peut porter son propre numéro d'immatriculation et de TVA.
