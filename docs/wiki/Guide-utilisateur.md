# Guide utilisateur

**DesKilo — votre espace, ensemble.** *Autres langues : [English](User-Guide) · [Deutsch](Benutzerhandbuch) · [Español](Guia-de-usuario) · [Italiano](Guida-utente).*

<!-- anchor: user.guide.about -->
## Des entreprises indépendantes, des personnes connectées

DesKilo est un ERP configurable pour les indépendants, épiceries, commerces, studios de yoga et de sport, écoles de langues, espaces de coworking, locations, parkings et petites organisations ayant des sites dans différents pays. Un espace de travail représente une entreprise, avec des sites et ressources facultatifs. L’espace personnel Me relie les activités entre entreprises sans fusionner leurs données ni leurs droits. Selon la configuration, les entreprises gèrent les cours, réservations, achats, stocks, ventes en caisse et finances.

- **Savoir où s’asseoir.** Un plan vivant des lieux, des réservations à la demi-journée ou à l’heure, l’arrivée et le départ, un calendrier partagé.
- **Savoir ce que l’on doit.** Un compte honnête par membre : abonnement, jours en plus, dépenses communes, paiements, relevés et factures — les mêmes chiffres pour le membre et pour la personne qui anime l’espace.
- **Faire à sa façon.** Rôles, validations, horaires, tarifs, vocabulaire et couleurs, c’est vous qui décidez, en quelques écrans, sans plateforme de propriétaire au milieu.
- **Appartenir à un réseau.** Un seul compte personnel vous suit dans tous les espaces que vous rejoignez ; les espaces qui veulent être trouvés publient une page, et les personnes peuvent s’écrire en privé.

DesKilo est un logiciel libre (AGPL-3.0). Il fonctionne sur téléphone, tablette, ordinateur et dans le navigateur, parle français, anglais, allemand, espagnol et italien, et laisse les données de votre communauté portables : utilisez le service hébergé, ou faites tourner le serveur vous-même.

<!-- anchor: user.guide.start-your-own -->
## Créer votre propre espace

Pas besoin d’un bâtiment, d’un business plan ni d’une équipe informatique pour commencer. Quelques bureaux dans une arrière-salle, la salle de réunion d’une association, deux étages au-dessus d’un café : dès que des gens se retrouvent pour travailler, DesKilo leur donne un plan à réserver, des règles qu’ils choisissent ensemble, et un compte que personne n’a plus à tenir dans un tableur.

En une vingtaine de minutes, vous pouvez avoir un espace que l’on peut rejoindre : un nom, un plan, des horaires et quelqu’un pour dire oui. L’argent, les factures, une borne à l’entrée et votre propre allure viendront ensuite — quand vous en aurez envie, dans l’ordre qui vous convient. Essayez d’abord tout dans l’espace de démonstration, qui n’appartient à personne et ne coûte rien, puis suivez le [Guide de démarrage](Guide-de-demarrage#comment-utiliser-ce-guide) du premier pas à la première réservation.

> **Astuce** Ouvrez la démo, passez de la propriétaire à un administrateur puis à un membre, et réservez un bureau. Dix minutes vous en apprendront plus que n’importe quelle description.

<!-- anchor: user.guide.join -->
## Rejoindre le projet

DesKilo se construit au grand jour, par une petite communauté, et il y a de la place pour vous :

- **Essayez et dites-nous.** Installez l’application (l’application web n’a besoin de rien ; le test fermé Android et la bêta iPhone TestFlight s’ouvrent aux testeurs) et racontez ce qui vous surprend.
- **Partagez ce que vous savez.** Gérer un espace de coworking apprend des choses qu’aucun développeur ne sait. Dites-nous ce dont votre communauté a besoin et ce qui vous a gênés.
- **Traduisez et améliorez les guides.** Ce guide et le Guide de démarrage sont des fichiers texte en cinq langues, avec des captures qu’une seule commande refait ; une correction est une petite modification.
- **Construisez.** Le code, la feuille de route et les tickets ouverts sont publics, avec les conventions dont un nouveau contributeur a besoin.
- **Hébergez.** Faites tourner votre propre serveur pour votre communauté, ou demandez à utiliser le déploiement de référence.

[Le projet sur GitHub](https://github.com/fdittgen-png/deskilo) · [Ouvrir l’application web](https://fdittgen-png.github.io/deskilo/) · [Test fermé Android](https://play.google.com/apps/testing/de.deskilo.app) · [Bêta iPhone](https://testflight.apple.com/join/RgFX9zBe)

<!-- anchor: user.guide.how-to-read -->
## Comment utiliser ce guide

**Public:** Tout le monde

Chaque section répond à une question — *« comment faire… ? »* — et commence par les personnes concernées : vous passez ce qui n’est pas pour vous. Les captures d’écran viennent de l’espace de démonstration, *Atelier du Marché*, dont les personnes et les chiffres sont inventés.

*Choisissez votre parcours*

| Vous êtes… | Commencez ici |
|---|---|
| Nouveau sur DesKilo | [Premiers pas](#premiers-pas) |
| Un membre qui réserve des places | [Réserver](#réserver) · [Finances](#finances) |
| Un administrateur | [Collaborer](#collaborer--membres-demandes-messages-et-réseau-élargi) · [Membres et formules](#membres-formules-et-facturation) |
| Un propriétaire qui configure son espace | [Votre espace](#votre-espace-configuré-par-vous-réglages-de-lespace) · [Facturation](#membres-formules-et-facturation) · [Taxes et facturation](#fiscalité-facturation-et-comptabilité) |
| Un opérateur d’installation | [Avancé](#avancé) |

**Bon à savoir**

- Dans l’application, chaque `?` à côté d’un champ ouvre ce guide à l’endroit de ce champ.
- La ligne « Public » nomme le plus petit groupe concerné : *Membre*, *Administrateur·rice*, *Propriétaire*, *Copropriétaire*, *Administrateur·rice facturation* ou *Opérateur·rice*. Ce que vous voyez dans l’application dépend de votre rôle et des fonctions activées par votre propriétaire.
- Le texte bleu est un lien : vers une autre section, ou vers l’écran lui-même.

<!-- anchor: user.start.overview -->
## Premiers pas

DesKilo est l'endroit où une communauté qui partage un espace de travail réserve ses places, gère ses adhésions et règle ce qu'elle doit. Ce chapitre vous accompagne du premier lancement jusqu'à un espace dans lequel vous pouvez travailler.

Dans ce chapitre :
- [Ce qu'est DesKilo et qui fait quoi](#ce-quest-deskilo-et-qui-fait-quoi)
- [Créer un compte ou se connecter](#créer-un-compte-ou-se-connecter)
- [Réinitialiser un mot de passe oublié](#réinitialiser-un-mot-de-passe-oublié)
- [Explorer l'espace de démonstration](#explorer-lespace-de-démonstration)
- [Rejoindre un espace](#rejoindre-un-espace)
- [Créer un espace](#créer-un-espace)
- [Trouver un espace](#trouver-un-espace)
- [Moi : votre journée et vos lieux](#moi--votre-journée-et-vos-lieux)
- [Mettre de l'ordre dans vos lieux](#mettre-de-lordre-dans-vos-lieux)
- [Profils : un compte, plusieurs espaces](#profils--un-compte-plusieurs-espaces)
- [S'orienter dans l'application](#sorienter-dans-lapplication)
- [La carte Premiers pas et les astuces](#la-carte-premiers-pas-et-les-astuces)
- [Configurer une entreprise avec le guide de configuration de l'application](#configurer-une-entreprise-avec-le-guide-de-configuration-de-lapplication)

<!-- anchor: user.start.what-is -->
### Ce qu'est DesKilo et qui fait quoi

**Public:** Tout le monde

Vous voulez savoir à quoi sert l'application et ce que vous pouvez y faire. DesKilo répond à trois questions de tous les jours dans un espace partagé : où puis-je travailler, que dois-je, et qui doit valider ceci. Autour des espaces se trouve **Moi**, votre propre compte, qui vous suit dans chaque espace dont vous faites partie.

[Simulation en anglais](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=fr-overview) · Explorez le studio Willow Yoga. Sélectionnez Sam pour voir son agenda personnel, puis Willow Yoga pour découvrir ce que gère le studio.

<p><img src="images/user-roles-matrix.fr.b8fa17aa9.jpg" width="280"></p>

Dans un espace, ce que vous pouvez faire dépend de votre rôle. Les rôles s'additionnent : tout le monde est membre, et les autres viennent en plus.

| Rôle | À quoi il sert |
|---|---|
| Membre | Réserver des places, s'enregistrer et se désenregistrer, écrire des messages, suivre votre propre argent. |
| Administrateur·rice | Tout ce que fait un membre, plus agir pour d'autres membres et approuver des demandes, dans la mesure où le propriétaire l'a permis. |
| Propriétaire | Tout : le plan, les tarifs, les rôles et les réglages de l'espace. Un espace garde toujours au moins un propriétaire. |
| Copropriétaire | Un copropriétaire actif détient dès maintenant les permissions du propriétaire. Un successeur, le copropriétaire passif, prend le relais quand le propriétaire part ou le désigne. |
| Borne | Une tablette au mur qui affiche le plan. Les membres agissent dessus avec leur badge. |

**Étapes**

1. Ouvrez [Réglages](https://fdittgen-png.github.io/deskilo/#/settings), appelé **Mon compte** quand vous n'administrez rien.
2. Choisissez **Ce que vous pouvez faire ici**.
3. Lisez quel rôle vous donne chaque capacité. Un membre voit **Comme tous les membres** ; un administrateur voit aussi **Du rôle Administrateur·rice**.

**Bon à savoir**

- Le propriétaire décide dans la matrice des rôles ce que les administrateurs et les autres rôles peuvent faire : deux espaces peuvent donc différer.
- Un espace peut avoir d'autres rôles que ceux-ci, par exemple un pour la facturation. Ils apparaissent dans la même liste.
- Aucune invitation ne fait de quelqu'un un propriétaire : seul un propriétaire existant peut accorder la propriété.

**Voir aussi:** [La matrice des rôles](#la-matrice-des-rôles) · [Rejoindre un espace](#rejoindre-un-espace)

<!-- anchor: user.start.paths -->
### Trois parcours dans ce guide

**Public:** Tout le monde

Inutile de tout lire d'abord. Choisissez le parcours qui correspond à ce que vous voulez faire maintenant : chaque étape est une section de ce guide, dans l'ordre où vous en avez besoin.

| Parcours | Étapes, dans l'ordre | Terminé quand |
|---|---|---|
| Première utilisation comme membre | [Créer un compte ou se connecter](#créer-un-compte-ou-se-connecter) → [Rejoindre un espace](#rejoindre-un-espace) → [Réserver une place](#réserver-une-place) → [Lire votre relevé](#lire-votre-relevé) → [Check-in et check-out](#check-in-et-check-out) | Vous avez réservé, vous savez ce que cela coûte, et vous avez signalé votre arrivée puis votre départ. |
| Mettre un espace en service | [Quelques places partagées](Guide-de-demarrage#quelques-places-partagées) → [Dessiner pièces, tables et places](#dessiner-pièces-tables-et-places) → [Horaires de travail](#horaires-de-travail) → [Limites de réservation](#limites-de-réservation) → [Inviter un membre](#inviter-un-membre) → [L'onglet Calendrier](#longlet-calendrier) | Un membre que vous avez invité a réservé, et vous voyez sa réservation. |
| Première fin de mois | [La facturation en un coup d'œil](#la-facturation-en-un-coup-dœil) → [Ce que l'application émet, et ce qui reste chez votre comptable](#ce-que-lapplication-émet-et-ce-qui-reste-chez-votre-comptable) → [L'assistant de clôture](#lassistant-de-clôture) → [Relancer et solder les factures en cours](#suivre-une-facture) → [Exports comptables](#exports-comptables) | Le mois est facturé dans le périmètre de l'application, les paiements sont rapprochés et le fichier est chez votre comptable. |

**Bon à savoir**

- Un petit espace n'a besoin que des deux premiers parcours. La facturation, la TVA et les fonctions avancées peuvent attendre que l'espace en ait besoin, et désactiver une fonction ne supprime rien.
- Le guide de démarrage explique le pourquoi et l'ordre pour un nouvel espace ; ce guide explique les gestes.

**Voir aussi:** [Ce qu'est DesKilo et qui fait quoi](#ce-quest-deskilo-et-qui-fait-quoi) · [L’ordre d’activation](Guide-de-demarrage#lordre-dactivation)

<!-- anchor: user.start.account -->
### Créer un compte ou se connecter

**Public:** Tout le monde

Vous voulez entrer, que ce soit pour la première ou la centième fois. Un seul compte fonctionne dans tous les espaces que vous rejoignez sur le même serveur.

<p><img src="images/user-start-account.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez l'application. L'écran de connexion vous demande votre **E-mail** et votre **Mot de passe**.
2. Pour vous connecter, touchez **Se connecter**.
3. Pour créer un compte, touchez **Nouveau ici ? Créez un compte**, ajoutez un **Nom affiché**, puis touchez **Créer le compte**. Le mot de passe doit comporter au moins 8 caractères.
4. Si le serveur la propose, touchez **Google** sous **ou continuer avec**.
5. Certains serveurs demandent d'abord de confirmer votre adresse. L'écran **Consultez vos e-mails** indique qu'un lien a été envoyé : ouvrez-le sur cet appareil. Si rien n'arrive, regardez dans les courriers indésirables ou touchez **Renvoyer l'e-mail**.

<p><img src="images/user-start-account--create.fr.b8fa17aa9.jpg" width="280"></p>

**Bon à savoir**

- Le bouton en forme d'œil à côté du mot de passe affiche ou masque ce que vous saisissez.
- À votre première connexion, on vous demande de lire et d'accepter les conditions de confidentialité avant que quoi que ce soit s'ouvre.
- Un nouveau compte sans espace arrive sur [Moi](https://fdittgen-png.github.io/deskilo/#/me), où vous pouvez trouver, rejoindre ou créer un espace.
- **Rejoindre sur invitation** sur l'écran de connexion garde votre démarche en mémoire : vous créez votre compte, puis vous collez votre invitation.

**Voir aussi:** [Réinitialiser un mot de passe oublié](#réinitialiser-un-mot-de-passe-oublié) · [Rejoindre un espace](#rejoindre-un-espace) · [Vos données, vos droits](#vos-données-vos-droits)

<!-- anchor: user.start.identity -->
### Votre compte, vos espaces et votre serveur

**Public:** Tout le monde

Vous voulez savoir ce qui vous suit d'un espace à l'autre, et pourquoi l'application vous demande parfois de vous reconnecter. Ce guide emploie quatre mots, toujours dans le même sens :

| Mot | La question à laquelle il répond | Ce que c'est |
|---|---|---|
| Compte | Qui suis-je ? | Votre e-mail, votre mot de passe, votre nom et vos réglages personnels. Il réside sur un serveur. |
| Adhésion | Que puis-je faire dans cet espace ? | Votre rôle, votre formule, vos réservations et votre argent dans un espace. Chaque espace fixe ses propres règles. |
| Serveur | Où cet espace est-il conservé ? | L'installation qui stocke l'espace : le serveur de référence partagé, ou celui qu'une organisation exploite elle-même. |
| Session | Suis-je connecté ici ? | Votre connexion sur cet appareil, à un seul serveur à la fois. |

**Bon à savoir**

- Un compte couvre tous les espaces du même serveur : rejoindre un autre espace sur ce serveur ajoute une adhésion, pas un compte.
- Un espace conservé sur un autre serveur demande un compte sur ce serveur. L'ouvrir change de serveur et vous demande de vous y connecter ; votre compte sur le premier serveur reste tel quel.
- Changer de serveur vous déconnecte, parce que votre compte réside sur le serveur que vous quittez.

**Voir aussi:** [Créer un compte ou se connecter](#créer-un-compte-ou-se-connecter) · [Moi : votre journée et vos lieux](#moi--votre-journée-et-vos-lieux) · [Votre propre serveur](#votre-propre-serveur)

<!-- anchor: user.start.forgot-password -->
### Réinitialiser un mot de passe oublié

**Public:** Tout le monde

Vous ne vous souvenez plus de votre mot de passe. Vous recevez un code à usage unique par e-mail et vous l'utilisez pour en définir un nouveau. Il n'y a aucun lien à ouvrir : cela fonctionne donc même là où les liens n'ouvrent pas l'application.

<p><img src="images/user-start-forgot-password.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Sur l'écran de connexion, touchez **Mot de passe oublié ?**.
2. Saisissez votre **E-mail** et touchez **Envoyer le code**.
3. Ouvrez l'e-mail et copiez le code.
4. Saisissez-le dans **Code reçu par e-mail**, choisissez un **Nouveau mot de passe** et touchez **Définir le nouveau mot de passe**.

**Bon à savoir**

- Le message **Mot de passe mis à jour — vous êtes connecté.** confirme que cela a fonctionné ; vous n'avez pas à vous reconnecter.
- Un code invalide ou expiré est refusé : demandez-en un nouveau.
- Si le code est accepté mais que le mot de passe n'est pas enregistré, touchez **Réenregistrer le nouveau mot de passe**.

**Voir aussi:** [Créer un compte ou se connecter](#créer-un-compte-ou-se-connecter)

<!-- anchor: user.start.demo -->
### Explorer l'espace de démonstration

**Public:** Tout le monde

Vous voulez jeter un coup d'œil avant de vous engager. La démo est un espace fictif, Atelier du Marché : les personnes, les réservations et les factures sont inventées, rien de ce que vous faites n'atteint un espace réel, et aucun compte n'est nécessaire.

<p><img src="images/user-start-demo.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Sur l'écran de connexion, touchez **Explorer l'espace de démonstration**.
2. Lisez la note, puis touchez **Commencer**.
3. Touchez **Voir en tant que** dans la bande en haut pour choisir à travers quel regard vous explorez : **Le propriétaire**, **Un administrateur**, **Un membre** ou **La tablette d’accueil**, la tablette murale où les membres s’enregistrent. Les quatre se déplient dans la bande, l’actuel marqué.
4. Touchez **Réinitialiser la démo** et confirmez pour tout remettre comme au départ : ce que vous y avez fait est perdu.
5. Touchez **Quitter la démo** quand vous avez terminé.

<p><img src="images/user-start-demo--bar.fr.bee5c9eb1.jpg" width="280"></p>

**Bon à savoir**

- La bande porte la mention **Démo** et reste au-dessus de chaque écran : vous ne pouvez donc pas la confondre avec un espace réel.
- Voir le même écran en tant que propriétaire, administrateur et membre est le moyen le plus rapide de comprendre ce que chaque rôle peut faire.
- La démo reste sur cet appareil. La quitter ne crée pas de compte.
- **Découvrir** dans Moi liste l'espace de démonstration, ses deux voisins inventés Le Quai Numérique et La Fabrique des Halles, et les autres lieux de la démo. Lisez une page et ses **Formules et tarifs**, demandez à rejoindre ou **Envoyer un message** aux hôtes : c'est la démo qui répond, et personne de réel ne reçoit quoi que ce soit. En propriétaire ou en administrateur, **Messages** contient une demande de visite d'une inconnue, à laquelle répondre.

**Voir aussi:** [Ce qu'est DesKilo et qui fait quoi](#ce-quest-deskilo-et-qui-fait-quoi) · [Créer un compte ou se connecter](#créer-un-compte-ou-se-connecter)

<!-- anchor: user.start.join -->
### Rejoindre un espace

**Public:** Tout le monde

On vous a donné un identifiant d'espace, un QR code ou un message d'invitation, et vous voulez entrer. Vous demandez à rejoindre l'espace comme membre, et un administrateur vous accepte.

<p><img src="images/user-start-join.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Connectez-vous et ouvrez [Mes lieux](https://fdittgen-png.github.io/deskilo/#/me/spaces), puis choisissez **Rejoindre avec un code**. Un nouveau compte trouve **J'ai un code d'invitation** sur sa première page. Depuis l'écran de connexion, **Rejoindre sur invitation** vous y mène dès que vous avez un compte.
2. Sur **Bienvenue sur DesKilo**, laissez **Rejoindre un espace** sélectionné.
3. Saisissez l'identifiant de l'espace dans **Code d'invitation**, ou collez tout le message d'invitation : l'identifiant est trouvé automatiquement. **Coller** le lit dans le presse-papiers, et **Scanner un QR code** ouvre l'appareil photo sur un code imprimé.
4. Touchez **Vérifier l’invitation**. La carte **Vérifiez avant d’adhérer** indique l'espace, son serveur, le rôle proposé et si un administrateur doit approuver.
5. Touchez **Rejoindre l’espace**.

**Bon à savoir**

- Tant qu'un administrateur n'a pas approuvé, vous voyez **Adhésion à l’espace en attente d’approbation**. **Vérifier à nouveau** actualise l'écran, et vos autres espaces ainsi que votre compte restent disponibles.
- Vous rejoignez l'espace avec exactement le rôle que porte l'invitation. L'identifiant d'espace fait toujours entrer comme membre ; un code administrateur personnel ne sert qu'une fois, pour entrer comme administrateur.
- Un code expiré ou remplacé est expliqué à l'écran : demandez-en un à jour à son expéditeur.
- Dans un navigateur, l'appareil photo ne peut pas scanner : saisissez l'identifiant ou collez le message à la place.
- Si la carte indique un autre serveur, **Utiliser ce serveur** y bascule cet appareil.

**Voir aussi:** [L'identifiant de l'espace](#lid-de-lespace) · [Moi : votre journée et vos lieux](#moi--votre-journée-et-vos-lieux)

<!-- anchor: user.start.create -->
### Créer un espace

**Public:** Tout le monde

Vous dirigez une petite entreprise ou animez une communauté et voulez un espace bien à vous. Vous en devenez aussitôt le propriétaire. L'application demande une chose par écran : le nom, le lieu, ce que vous faites, comment vous travaillez, votre plan si l'on réserve des places chez vous, puis montre tout une dernière fois avant de créer quoi que ce soit.

<p><img src="images/user-start-create.fr.b03cfc0ae.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Créer un espace](https://fdittgen-png.github.io/deskilo/#/onboarding), ou choisissez **Créer une entreprise** dans le menu à trois points de [Mes lieux](https://fdittgen-png.github.io/deskilo/#/me/spaces).
2. Répondez à chaque écran et touchez **Suivant**. Les parties ci-dessous disent ce que chacun demande ; **Retour** garde votre saisie.
3. Sur le dernier écran, lisez ce qui va être créé et touchez **Créer l'espace**.

**Bon à savoir**

- Le sélecteur démarre sur **Un espace de test**, sans risque pour essayer : chaque écran et chaque document le signale, et il n'y a aucune facturation réelle. Un espace réel émet des factures qui sont dues.
- La paire vous donne deux espaces du même nom, l'un pour essayer et l'autre réel. Vous êtes propriétaire des deux.
- Si la réponse se perd en chemin, l'application conserve votre saisie et propose **Relancer telle quelle** : vous ne créez donc jamais l'espace deux fois.
- Le nouvel espace s'ouvre dès qu'il existe. Sa mise en place est détaillée dans les chapitres destinés aux propriétaires.
- Un serveur peut être plein ou fermé aux nouvelles entreprises. La première étape vous le dit alors : demandez à l'exploitant du serveur ou connectez un autre serveur.

**Voir aussi:** [Configurer une entreprise avec le guide de configuration de l'application](#configurer-une-entreprise-avec-le-guide-de-configuration-de-lapplication) · [L'identifiant de l'espace](#lid-de-lespace)

<!-- anchor: user.start.create.name -->
#### Nom

Saisissez le **Nom de l'espace**. **Utiliser les réglages proposés** garde le pays, la devise et le fuseau horaire proposés par l'application et mène directement à **Que faites-vous ?** : vous seul pouvez y répondre.

<!-- anchor: user.start.create.where -->
#### Où

Choisissez le **Pays** ; la **Devise** et le **Fuseau horaire** s'y adaptent, et vous pouvez les modifier. Sous **Que créer**, choisissez **Un espace de test**, **Un espace réel** ou **Une paire liée test et réel**.

<p><img src="images/user-start-create--where.fr.b03cfc0ae.jpg" width="280"></p>

<!-- anchor: user.start.create.kind -->
#### Que faites-vous ?

Choisissez l'activité qui vous décrit le mieux. Un commerce indique aussi son type. Si vous faites plusieurs choses, ouvrez **Nous faisons aussi …** et cochez les autres : chacune apporte ses propres questions.

<p><img src="images/user-start-kind.fr.b03cfc0ae.jpg" width="280"></p>

<!-- anchor: user.start.create.work -->
#### Comment travaillez-vous ?

Les questions sont remplies avec ce qui est habituel pour votre activité. Changez ce qui est différent chez vous. Le tableau dit ce que l'on demande à chaque activité ; **Vous facturez la TVA** est demandé à toutes, dans un pays qui a la TVA.

<p><img src="images/user-start-work.fr.b03cfc0ae.jpg" width="280"></p>

| Activité | Ce qui lui est demandé, en plus de la TVA |
|---|---|
| Espace de coworking | Vous donnez des cours ou des rendez-vous · Vous émettez des factures · Les membres vous doivent de l’argent (loyer, carnets, extras) · Vous vendez au comptoir |
| Studio | On réserve une place chez vous · Vous émettez des factures · Les membres vous doivent de l’argent (loyer, carnets, extras) · Vous vendez au comptoir |
| Cabinet | Rien d’autre |
| Salon | Vous émettez des factures · Vous vendez au comptoir · Vous gardez des marchandises en stock |
| Indépendant·e | Vous donnez des cours ou des rendez-vous · Vous faites des devis · Vous prenez des commandes · Vous menez des projets pour des clients |
| Commerce | Vous émettez des factures · Vous vendez au comptoir · Vous faites des devis · Vous prenez des commandes · Vous gardez des marchandises en stock |
| Entreprise de services | Vous donnez des cours ou des rendez-vous · Vous faites des devis · Vous prenez des commandes · Vous menez des projets pour des clients · Vous gardez des marchandises en stock |
| Association | Vous donnez des cours ou des rendez-vous · Vous émettez des factures · Les membres vous doivent de l’argent (loyer, carnets, extras) · Vous vendez au comptoir |

**Vous vendez au comptoir** n'est demandé que dans un pays dont l'application connaît les règles de caisse. Quand il ne reste rien à demander, cet écran n'apparaît pas.

Si vous répondez oui à **Vous facturez la TVA**, le taux habituel de votre pays devient le vôtre. Si vous répondez non, vous commencez comme petite entreprise sous le seuil de votre pays, une association comme hors du champ de la TVA, et vos factures impriment la phrase de ce motif. L'étape **Identité légale** du [guide de configuration](#configurer-une-entreprise-avec-le-guide-de-configuration-de-lapplication) vous montre cette phrase avant la première facture et vous laisse donner un autre motif.

<!-- anchor: user.start.create.plan -->
#### Votre plan

Vous ne voyez cet écran que là où l'on réserve des places : dans un espace de coworking, et dans une entreprise qui répond oui à **On réserve une place chez vous**. Chaque plan est une image. **Plan vide** vient en premier et c'est lui qui est choisi ; touchez un autre plan pour partir de celui-ci. **Voir le contenu** montre ce qu'un plan apporte.

<p><img src="images/user-start-plan.fr.b03cfc0ae.jpg" width="280"></p>

<!-- anchor: user.start.create.confirm -->
#### Confirmer

Lisez le nom, le lieu, l'activité, votre réponse sur la TVA, le plan, et les listes **S’active** et **Reste désactivé**. **Modifier**, à côté du nom, du lieu ou de l'activité, vous ramène à cet écran, et **Suivant** vous fait revenir ici. Rien n'est créé avant que vous touchiez **Créer l'espace**.

<p><img src="images/user-start-confirm.fr.b03cfc0ae.jpg" width="280"></p>

<!-- anchor: user.start.find -->
### Trouver un espace

**Public:** Tout le monde

Vous n'avez pas de code mais aimeriez trouver un lieu près de chez vous. Les entreprises qui publient une page figurent dans un annuaire public.

<p><img src="images/user-start-find.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Touchez **Trouver un lieu** sur l'écran de connexion, ou ouvrez [Découvrir](https://fdittgen-png.github.io/deskilo/#/me/discover) dans Moi.
2. Saisissez une ville, un service ou un nom dans le champ de recherche en haut.
3. Choisissez un type d'entreprise sur la ligne en dessous, ou gardez **Tous les types**. Au bout de la ligne du dessus, **Enregistrés** n'affiche que les lieux que vous avez gardés, et **Filtres** sert à choisir les équipements et l'accessibilité.
4. Passez de la **Liste** à la **Carte** et inversement.
5. Touchez un lieu pour lire sa page publique. Sur un grand écran, elle s’ouvre à côté de la liste. Les actions proposées dépendent de ce que l’entreprise prend en charge ; **Demander à rejoindre** sollicite une adhésion et **Entrer** ouvre une entreprise dont vous faites déjà partie.

De chaque lieu, vous voyez l’image, l’emplacement et le type d’activité. Sa page regroupe les informations publiées : la présentation, les équipements, l’accessibilité, les horaires habituels, les informations complémentaires et les moyens de contact. **Non publié** signifie inconnu : cela ne veut pas dire qu’un équipement est absent ou que le lieu est inaccessible. Les horaires utilisent le fuseau de l’entreprise et ne garantissent pas une disponibilité réelle. Si l’actualisation échoue, un avis signale les informations conservées et **Réessayer** interroge à nouveau la même source.

**Filtres** affine Découvrir selon ce que les entreprises publient : équipements et accessibilité, avec le type d’entreprise et les mots saisis. Choisissez les points qui vous importent ; une entreprise n’apparaît que si elle les publie tous. Une entreprise qui ne publie rien sur un point n’apparaît pas pour ce critère, car ce qui n’est pas publié est inconnu. Si un annuaire ne sait pas filtrer selon ces critères, un avis dit qu’il n’a pas été interrogé : ses entreprises manquent au résultat, elles n’en sont pas absentes. Votre recherche, vos filtres et votre sélection restent quand vous ouvrez une page puis revenez, ou quand vous passez à une autre page de Moi et revenez.

**Bon à savoir**

- Seules les entreprises qui ont choisi d'être visibles sont listées. Dans la démo, la carte montre l'espace de démonstration et deux voisins inventés ; leur page, une demande pour les rejoindre et un message à leurs hôtes restent dans la démo.
- Vous pouvez regarder sans compte ; pour rejoindre un espace, il en faut un.

**Voir aussi:** [Rejoindre un espace](#rejoindre-un-espace)

<!-- anchor: user.me.home -->
### Moi : votre journée et vos lieux

**Public:** Tout le monde

Vous voulez un endroit unique qui montre ce qui vient ensuite, ce qui vous attend et ce que vous devez, dans toutes les entreprises dont vous faites partie. **Moi** est à vous seul. Il ne prend jamais l'apparence d'une entreprise ; chaque entreprise garde une seule couleur sur toutes les pages de Moi.

<p><img src="images/user-me-home.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Moi](https://fdittgen-png.github.io/deskilo/#/me). Vous arrivez sur **Aujourd'hui**. **À venir** montre la réservation ou le cours qui vient en premier, avec la couleur de l'entreprise, et en dessous les cours pour lesquels vous êtes sur liste d'attente.
2. Lisez **Vous attend** : les factures à payer, les demandes en attente et les messages non lus, chacun avec le bouton pour s'en occuper. **Argent** additionne ce que vous avez à payer, une somme par devise ; la liste se trouve dans **Mes finances**. Touchez l'œil pour montrer les sommes ; elles sont de nouveau masquées dès que vous quittez l'application.
3. Ouvrez [Mes lieux](https://fdittgen-png.github.io/deskilo/#/me/spaces) pour entrer dans une entreprise. Touchez **Ouvrir**, ou **Ouvrir l'entreprise de test** pour le côté où s'entraîner. L'écran se remplit de la couleur, du motif et du logo de l'entreprise, puis l'entreprise s'ouvre. La recherche restreint vos lieux par leur nom et dit combien elle en montre ; si elle n'en trouve aucun, **Chercher dans Découvrir** y demande les mêmes mots.
4. Pour ajouter un lieu, choisissez **Rejoindre avec un code** en haut, ou **Créer une entreprise** dans le menu à trois points.

<p><img src="images/user-me-home--card.fr.bee5c9eb1.jpg" width="280"></p>

Moi compte cinq pages : **Aujourd'hui**, **Agenda**, **Mes lieux**, **Messages** et **Découvrir**. Ce qui vous concerne en tant que personne s'ouvre depuis votre photo, sous **Votre compte** : **Mes données**, **Confidentialité et compte**, et **Aide et assistant**. Toutes les pages sont construites de la même façon : leur nom et leurs boutons en haut, en dessous une ou deux lignes pour affiner ce que vous voyez, puis les entrées. Touchez une entrée pour la lire. Sur un grand écran, elle s'ouvre à côté de la page ; sur un téléphone, par-dessus.

**Bon à savoir**

- Tant qu'une entreprise ouvre le pointage, **S'installer** figure à côté de la réservation ou du cours dans **À venir**. Si l'entreprise le refuse (trop tôt, ou l'équipe vous a noté absent), le message dit pourquoi.
- Si vous faites partie de plusieurs entreprises, **Vous attend** nomme aussi chacune de celles où quelque chose vous attend : combien de choses à décider et depuis quand. **Ouvrir** mène à la liste de cette entreprise. Une entreprise de test est signalée comme telle et vient en dernier.
- Le nombre à côté d'un lieu compte ce qui vous y attend. Un lieu où votre demande est encore ouverte affiche **Demande envoyée · en attente de réponse** à la place de votre rôle.
- Un lieu hébergé sur un autre serveur figure sous le nom de ce serveur et s'ouvre là-bas, avec le compte que vous y avez.
- Une entreprise figure dans un carré aux coins arrondis, une personne dans un cercle. Une entreprise d’un autre serveur ne montre que les premières lettres de son nom, jamais son image (voir [Icône de l’entreprise](#icône-de-lentreprise)).

**Voir aussi:** [Mettre de l'ordre dans vos lieux](#mettre-de-lordre-dans-vos-lieux) · [Profils : un compte, plusieurs espaces](#profils--un-compte-plusieurs-espaces)

<!-- anchor: user.me.organise -->
### Mettre de l'ordre dans vos lieux

**Public:** Tout le monde

Vous appartenez à plusieurs entreprises et voulez votre propre ordre. Les cœurs, les groupes, les étoiles et l'ordre n'appartiennent qu'à vous : aucune entreprise ne les voit.

<p><img src="images/user-me-organise.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Mes lieux](https://fdittgen-png.github.io/deskilo/#/me/spaces) et touchez les trois points à côté d'un lieu.
2. Choisissez **Ajouter aux favoris** : le lieu passe dans **Favoris**.
3. Choisissez **Déplacer vers un groupe…** pour le ranger dans un autre groupe. **Nouveau groupe** s'y trouve aussi, ainsi que dans le menu à trois points en haut de la page.
4. Choisissez **Mon avis** et donnez une à cinq étoiles, ou **Aucune note** pour les effacer.
5. Saisissez quelques lettres dans **Rechercher mes lieux** pour en trouver un. Le bouton de tri propose **Mon ordre**, **Utilisés récemment**, **Mieux notés** et **A–Z** ; **Tous**, **Actifs**, **Demandes et visites** et **Passés** choisissent lesquels s'affichent.

<p><img src="images/user-me-organise--favourite.fr.bee5c9eb1.jpg" width="280"></p>

**Bon à savoir**

- Tant que vous n'avez déplacé aucun lieu, les lieux utilisés en dernier sont en tête. Votre premier déplacement garde l'ordre que vous voyez et en fait **Mon ordre**.
- Dans **Mon ordre**, maintenez un lieu appuyé une seconde pour le faire glisser, ou utilisez **Monter** et **Descendre** dans son menu.
- Touchez le nom d'un groupe pour le replier. Les groupes que vous avez créés peuvent être renommés ou supprimés depuis leur menu ; **Favoris** et **Autres** sont toujours là.
- **Quitter ce lieu** se trouve à la fin du menu d'un lieu. Vous cessez d'être membre ; les réservations, les factures et les messages restent dans l'entreprise. Les propriétaires transmettent d'abord l'entreprise.

**Voir aussi:** [Profils : un compte, plusieurs espaces](#profils--un-compte-plusieurs-espaces) · [Effacer mes données](#effacer-mes-données)

<!-- anchor: user.me.calendar -->
### Votre agenda

**Public:** Tout le monde

Un seul agenda réunit les dates de toutes les entreprises auxquelles vous êtes lié : vos réservations et les cours que vous suivez ou donnez, les demandes en attente et les décisions prises, et les factures et relances qu'une entreprise vous a envoyées, même si vous n'en êtes pas membre. Il est toujours là. Si vous ne l'utilisez pas, masquez-le pour vous-même dans [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account), sous **Ce que Moi affiche** : au même endroit se masquent **Réunions partagées**, **Export et abonnement de l'agenda**, **Découvrir** et **Messages**. Une fonction masquée quitte votre menu et vos pages sur tous vos appareils, et revient telle quelle quand vous l'affichez à nouveau. **Aujourd'hui**, **Mes lieux** et **Mes données**, où se trouvent les factures reçues, restent toujours là.

[Simulation en anglais](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=fr-calendar) · Sam réserve un bureau à 9 h et donne un cours de yoga à 18 h. Comparez son agenda avec la réservation visible chez North Desk.

<p><img src="images/user-me-calendar.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Dans Moi, ouvrez l'[Agenda](https://fdittgen-png.github.io/deskilo/#/me/calendar).
2. Choisissez **Jour**, **3 jours**, **Semaine** ou **Mois**, en **Calendrier** ou en **Liste**, et avancez avec les flèches ou **Aujourd'hui**.
3. Chaque date nomme son entreprise, dans la couleur de celle-ci. Une réunion à laquelle vous n'avez pas répondu porte **Pas encore confirmé**, une réunion annulée **Annulé**.
4. Limitez les dates à une seule entreprise (ou **Toutes les entreprises**), et affinez avec **Réservations et présence**, **Alertes et messages** ou **Finances**. Vos demandes et les décisions prises ne s'affichent que sous **Alertes et messages**.
5. Touchez une date pour lire son entreprise, son heure et, pour un document reçu, son numéro et son montant, puis ouvrez-la de là : dans son entreprise, ou dans **Mes finances** quand une autre entreprise vous l'a envoyée.

Un cours que vous animez y figure une fois, comme **Cours que vous donnez** ou **Cours que vous organisez**. Dans une entreprise dont vous pouvez lire les projets, leurs dates y figurent aussi : un travail avec une heure à cette heure, un autre travail ainsi que le premier et le dernier jour d'un projet en tête de la journée, comme **Toute la journée**, **Premier jour** ou **Dernier jour**. Chacune donne le titre et l'entreprise, jamais un montant ni un client. **Projets** affine l'agenda sur ces dates, et en ouvrir une mène au projet dans son entreprise. Votre adresse d'agenda transmet ces jours comme des dates sans heure, et les laisse de côté tant qu'elle montre seulement quand vous êtes occupé.

**Déplacer une réunion.** Faites glisser une réunion que vous organisez vers sa nouvelle heure, ou tirez sur sa fin ; chaque invité est interrogé de nouveau. Sur un téléphone, gardez le doigt dessus jusqu'à ce qu'elle se soulève, puis déplacez-la. Toute autre date se déplace dans son entreprise. Au clavier, T va à aujourd'hui, D, W et M choisissent le jour, la semaine et le mois, A la liste ; les flèches vont d'une date à l'autre et Entrée en ouvre une.

**Votre agenda ailleurs.** **Enregistrer comme fichier d'agenda**, dans le menu à trois points en haut, enregistre les dates affichées dans un fichier d'agenda (.ics) qu'Outlook, Calendrier Apple ou Google Agenda importent, chaque date en entier. Pour tenir un autre agenda à jour, choisissez au même endroit **S'abonner depuis un autre agenda**, puis touchez **Créer mon adresse** : elle montre les **Heures occupées seulement** (quand vous êtes pris, sous le mot « Occupé », et rien d'autre), sauf si vous choisissez **Chaque date en entier**. L'adresse n'est montrée qu'une fois : **Copier l'adresse**, puis ajoutez-la comme abonnement dans votre autre agenda. Elle suit ce qui change ici. **Nouvelle adresse** la remplace (l'actuelle cesse de fonctionner), et **Supprimer l'adresse** y met fin. Passer une adresse en service à tous les détails, créer une nouvelle adresse ou la supprimer demande d’abord confirmation, en disant ce qui change.

**Réunions.** Pour rencontrer des personnes hors de toute entreprise, touchez **Nouvelle réunion** en haut : indiquez **Quoi**, le **Jour**, le **Début** et la **Fin**, **Où** ou un **Lien pour rejoindre** (une adresse commençant par https://), une **Remarque**, puis **Inviter des personnes**. Vous pouvez inviter les personnes avec qui vous partagez une entreprise et qui l'acceptent. La réunion entre dans l'agenda de chaque invité, qui l'ouvre pour l'**Accepter** ou la **Refuser** ; une réunion refusée quitte son agenda. Ouvrez une réunion que vous organisez pour voir la réponse de chaque invité, pour **Modifier la réunion** (un nouvel horaire redemande à chaque invité) ou pour l'**Annuler** : elle reste dans l'agenda de chaque invité, marquée **Annulée**, jusqu'à ce que l'invité la refuse. Un invité voit les autres invités dont il peut voir le nom, et seulement le nombre des autres. Votre adresse d'abonnement porte les réunions que vous organisez ou avez acceptées. Une réunion qui passe minuit ou dure plusieurs jours se termine le jour choisi dans **Se termine le**, une semaine au plus.

**Cours.** Dans Moi › **Découvrir**, **Cours** montre les cours que vous pouvez réserver, une semaine à la fois, en **Liste** ou en **Calendrier**. **Filtres** les réduit à un cours, un intervenant ou un niveau, quand il y a un choix. **Réserver** réserve votre place aussitôt ; la confirmation nomme l’établissement, l’heure dans le fuseau horaire de cet établissement et jusqu’à quand l’annulation est sans frais, et **Ajouter à l'agenda de cet appareil** enregistre le cours comme fichier d’agenda. Touchez un cours pour tout lire à son sujet et pour l’enregistrer de nouveau. **Annuler la réservation** dit d’abord quel cours, dans quel établissement et quand.

**Vos cours dans votre liste.** Dans [Mes données](https://fdittgen-png.github.io/deskilo/#/me/data?view=reservations) › **Réservations**, vos cours figurent sous vos réservations de places, dans **Cours**. **À venir**, **Passées** et **Annulées**, la période et l’établissement affinent les deux listes. Chaque cours indique son jour et ses heures dans le fuseau horaire de son établissement, qui le donne, où, et où vous en êtes : réservé (avec jusqu’à quand l’annulation est sans frais), votre rang sur la liste d’attente, une place gardée pour vous jusqu’à une heure, **Suivi** ou **Manqué**. Touchez un cours pour le lire et pour utiliser **Annuler la réservation** ou **Renoncer** ; **Prendre la place** figure sur le cours lui-même. Les trois agissent dans l’établissement où le cours a été lu, après avoir dit quel cours, dans quel établissement et quand ; **Garder ma place** ne change rien. Si l’établissement refuse, le cours dit pourquoi avec **Réessayer** ; si la réponse n’est pas arrivée, **Renvoyer** renvoie la même demande, jamais une seconde réservation. Un établissement dont les cours n’ont pas pu être lus le dit avec **Réessayer**. Avec un lecteur d’écran, chaque bouton nomme son cours, son jour, son heure et son établissement.

<p><img src="images/user-me-reservations.fr.bee5c9eb1.jpg" width="280"></p>

**Bon à savoir**

- Une facture reçue montre son numéro et son montant. Rien d'autre de cette entreprise n'apparaît.
- Un fichier d'agenda et l'adresse de votre agenda ne contiennent ni demandes ni décisions.
- Vous seul lisez votre agenda. Un assistant qui agit pour vous ne le lit pas.
- Un assistant qui agit pour vous ne peut ni créer, ni modifier, ni répondre à une réunion.
- Si les dates ne peuvent pas être lues, l'agenda le dit et propose **Réessayer**.

**Voir aussi :** [Mettre de l'ordre dans vos lieux](#mettre-de-lordre-dans-vos-lieux)

<!-- anchor: user.sessions.absences -->
### Absences

**Public:** Membre

**Étapes**

1. Dans **Moi**, ouvrez l’[Agenda](https://fdittgen-png.github.io/deskilo/#/me/calendar), touchez les trois points en haut et choisissez **Absences**. Qui donne des cours trouve la même chose dans la semaine de la page des présences.
2. Touchez **Demander une absence**, choisissez les jours, ou le matin ou l’après-midi d’un jour, et un motif. Envoyez.
3. Si vous ne pouvez pas venir, touchez **Signaler que je suis absent**. Cela vaut aussitôt, sans fin, jusqu’à ce que vous touchiez **Je suis de retour**.
4. Lisez où en est chaque demande. **Prolonger l’absence** demande d’autres jours, **Retirer** reprend ce qui n’a pas commencé.

**Bon à savoir**

- Une demande sans réponse n’est pas approuvée. La page le dit.
- Seuls vous et la personne qui décide lisez le motif. Les autres personnes qui planifient voient le mot « absent ».
- Une absence ne change aucun cours d’elle-même. Qui planifie trouve les séances sans professeur dans ce qui l’attend et ouvre la liste de là.
- Qui décide se règle dans les validations, sous **Absence d’un membre**.

<!-- anchor: user.sessions.my-fees -->
### Mes honoraires

**Public:** Membre

Un intervenant indépendant lit ici ce que ses séances d'un mois lui ont rapporté, dès que l'entreprise a confirmé le relevé.

**Étapes**

1. Dans **Moi**, ouvrez l'[Agenda](https://fdittgen-png.github.io/deskilo/#/me/calendar), touchez les trois points en haut et choisissez **Mes honoraires**. L'entrée apparaît dès qu'un relevé avec vos séances est confirmé.
2. Lisez chaque mois, le plus récent en premier : chaque séance avec son jour, sa prestation, ses minutes, les présences, le tarif et les honoraires, puis le total. Une séance annulée figure à 0. Les ajustements et les corrections indiquent leur raison.

**Bon à savoir**

- Vous ne lisez que vos propres lignes : rien d'un autre intervenant, ni aucun chiffre de l'entreprise.
- Si quelque chose est inexact, dites-le à l'entreprise. Un mois confirmé ne change pas : la correction figure sur le relevé suivant.

<!-- anchor: user.profile.profiles -->
### Profils : un compte, plusieurs espaces

**Public:** Tout le monde

Un compte peut appartenir à de nombreux espaces. Chaque espace vous donne un profil : votre rôle et vos propres données. La liste des profils les affiche tous et décide avec lequel l'application s'ouvre.

<p><img src="images/user-profile-profiles--row.fr.b7202cc01.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Profils](https://fdittgen-png.github.io/deskilo/#/profiles), ou choisissez **Gérer les entreprises de ce serveur** dans le menu à trois points de [Mes lieux](https://fdittgen-png.github.io/deskilo/#/me/spaces).
2. Lisez chaque ligne : le nom de l'espace, votre rôle et l'environnement concerné.
3. Touchez une ligne pour basculer sur ce profil. La coche indique le **Profil actif**. L'application s'ouvrira avec lui la prochaine fois, sur tous vos appareils.
4. Pour que l'application ouvre d'abord un profil sans y passer maintenant, touchez la maison (**Ouvrir en premier**) ; elle se remplit et dit **S'ouvre en premier**. Touchez-la encore pour l'annuler.
5. Pour rejoindre ou créer un espace de plus, passez par [Mes lieux](https://fdittgen-png.github.io/deskilo/#/me/spaces).

**Bon à savoir**

- Un espace avec un jumeau de test affiche une seule ligne qui se déplie en deux choix, **Entreprise de test** et **Entreprise réelle**. Touchez celui que vous voulez ; la coche suit.
- Tout ce que vous voyez dans l'application appartient à l'espace actif.
- Votre compte, votre photo et votre langue ne font pas partie d'un profil : ils se trouvent dans Moi et sont les mêmes partout.

**Voir aussi:** [Moi : votre journée et vos lieux](#moi--votre-journée-et-vos-lieux) · [Rejoindre un espace](#rejoindre-un-espace)

<!-- anchor: user.start.navigation -->
### S'orienter dans l'application

**Public:** Tout le monde

Vous êtes dans un espace et voulez atteindre un écran. Tout est dans un seul menu, et quelques boutons se trouvent en haut.

<p><img src="images/user-start-navigation--menu.fr.bb6f8a2ed.jpg" width="280"></p>

**Étapes**

1. Touchez le bouton ☰ en haut à gauche. Le menu s'ouvre avec le nom de votre espace, **Retour à Moi** et les destinations du quotidien : **Réserver**, **Calendrier**, **Membres**, **Mes finances**.
2. Touchez une destination pour l'ouvrir. Un nombre bleu à côté indique ce qui vous y attend.
3. Sous **Gérer**, ouvrez **Reporting**, **Membres et accès**, **Ventes et encaissements**, **Trésorerie et comptabilité** ou **Configurer l’espace** pour voir les outils d'administration que votre rôle autorise. Un groupe liste ses pages du quotidien directement sous son nom ; ce qui se consulte attend sous **Rapports** et ce qui se configure sous **Paramétrage**, un niveau plus bas. Le nombre à côté de **Rapports** ou **Paramétrage** compte ses pages. Un groupe montre toutes ses pages, aussi celle d'une de vos activités principales : **Caisse** est aussi dans **Ventes et encaissements**, **Emploi du temps** dans **Cours et rendez-vous**. Une seule des deux lignes est mise en évidence : celle du groupe tant que le groupe est ouvert, sinon celle de l'activité principale. Un seul groupe est ouvert à la fois : en ouvrir un autre referme celui qui l'était, sauf s'il contient la page affichée.
4. En bas, sous **Cet espace**, **Assistant de tâches**, **Bibliothèque de documents**, **Confidentialité et données** et **Réglages** restent toujours à portée de main.
5. Touchez l'avatar en haut à droite, ou **Retour à Moi**, pour quitter l'espace et revenir à [Moi](https://fdittgen-png.github.io/deskilo/#/me).

<p><img src="images/user-start-navigation--groups.fr.bb6f8a2ed.jpg" width="280"></p>

**Bon à savoir**

- Les destinations vont et viennent selon les fonctionnalités que le propriétaire a activées et selon votre rôle. Un simple membre ne voit aucun des groupes d'administration.
- Le menu et la barre commencent par vos activités principales, dans l'ordre où votre rôle travaille : un membre commence par **Réserver**, puis le **Calendrier** et les cours ; l'équipe commence par le **Calendrier**, puis **Réserver**, les cours et la caisse ; les propriétaires commencent par la vue d'ensemble. Là où le menu montre aussi **Cours et rendez-vous**, les cours à réserver s'appellent **Réserver un cours** : la page porte ce nom et c'est la première page du groupe, son chemin se lit donc **Cours et rendez-vous › Réserver un cours**. Avec **Activité principale en tête** activé, l'entreprise choisit dans les paramètres celle qui vient en premier pour son équipe et pour ses membres.
- Une entreprise s'ouvre sur la première de ces activités, quel que soit le chemin par lequel vous y entrez : depuis **Moi**, depuis **Mes entreprises**, après l'avoir créée ou rejointe, ou au démarrage de l'application. Qui gère une entreprise dont la vue d'ensemble est activée commence par la vue d'ensemble ; sans elle, par l'activité suivante de l'entreprise. Un lien que vous ouvrez passe avant, de même que la dernière page quittée sur cet appareil.
- Lorsque votre espace a activé Événements, **Événements** en haut à droite (l'icône de plateau avec un compteur) rassemble ce qui s'est passé et ce qui attend votre décision ; lorsque le Calendrier contient les alertes, utilisez sa vue **Alertes**. **Scanner un code d'espace** et **Modifier l'espace** apparaissent sur l'écran Réserver quand vous pouvez les utiliser.
- Sur une fenêtre large, le menu reste ouvert en barre latérale. Une fenêtre étroite ou un texte agrandi utilisent le menu ☰.
- Dans les applications pour téléphones et ordinateurs, le [Style de navigation](#style-de-navigation) dans Réglages permet de choisir la barre classique en bas avec le bouton rond **Réserver**. Faites glisser cette barre vers le bas pour un affichage plein écran ; faites glisser vers le haut, ou appuyez longuement sur le bouton **Réserver**, pour la faire revenir. Un navigateur utilise toujours le menu.

<p><img src="images/user-start-navigation--header.fr.bb6f8a2ed.jpg" width="280"></p>

<p><img src="images/user-start-navigation--sidebar.fr.b5d6c3db6.jpg" width="560"></p>

**Voir aussi:** [Style de navigation](#style-de-navigation) · [Moi : votre journée et vos lieux](#moi--votre-journée-et-vos-lieux)

<!-- anchor: user.start.workspace-overview -->
### La vue d'ensemble de l'espace

**Public:** Administrateur·rice · Propriétaire

Vous ouvrez l'espace et voulez voir d'abord ce qui vous attend, puis les chiffres que vous pouvez lire.

<!-- image: user-start-workspace-overview -->

**Étapes**

1. Ouvrez [Vue d'ensemble](https://fdittgen-png.github.io/deskilo/#/workspace-overview).
2. Lisez **À traiter** : ce qui vous attend, et une ligne qui compte les demandes que personne n'a encore décidées dans l'espace. « Rien ne vous attend » signifie qu'il n'y a rien.
3. Lisez **Indicateurs clés** : les quatre chiffres qui en disent le plus sur votre type d'activité viennent en premier. Touchez une tuile pour ouvrir l'endroit d'où vient son chiffre.
4. Touchez **Autres chiffres** pour les autres, groupés en **Capacité**, **Ventes**, **Achats**, **Trésorerie** et **Personnes**.
5. Touchez **Personnaliser** pour épingler les tuiles que vous voulez, dans votre ordre.
6. Touchez **Tous les indicateurs** pour la page d'analyse complète.

**Bon à savoir**

- Dans une activité sans lieux, la page commence par **Votre activité** : **Facturer un client**, **Devis**, **Clients**, **Factures** et **Moi**, chacun seulement quand sa fonction est activée et que votre rôle peut l’utiliser.
- Vous ne voyez que les chiffres que votre rôle peut lire. Un chiffre qui n'a pas pu être lu le dit et propose **Réessayer** ; un chiffre que l'espace ne peut pas connaître affiche **Non disponible**. Aucun des deux n'est jamais zéro.
- Les quatre premiers dépendent du type d'activité choisi :
  - Studio : **Places réservées ces prochains jours**, **Cartes bientôt terminées**, **Facturé**, **Reste à encaisser**.
  - Cabinet et salon : **Rendez-vous à venir**, **Reste à encaisser**, **Facturé**, **À payer**.
  - Commerce : **Ventes du jour**, **Articles à recommander**, **À payer**, **Reste à encaisser**.
  - Indépendant·e et entreprise de services : **Facturé**, **Reste à encaisser**, **Devis en attente**, **À payer**.
  - Association : **Adhésions actives**, **Reste à encaisser**, **En attente d’une décision**, **À payer**.
  - Espace de coworking, et activité sans type choisi : **Occupation des places**, **Adhésions actives**, **Facturé**, **Reste à encaisser**.
- Un chiffre dont la fonction est désactivée, que votre rôle ne peut pas lire ou qui n'a pas de réponse ne fait pas partie des quatre : le suivant pour votre type d'activité prend sa place. Celui qui n'a pas de réponse se trouve sous **Autres chiffres** et dit pourquoi.
- Les tuiles que vous épinglez viennent avant les quatre, et chacune n'y figure qu'une fois.
- La façon dont un chiffre est compté se lit sur la page d'analyse, sous **Comment c'est compté**.
- **Adhésions actives** compte les personnes actives qui ont une formule supérieure à 0 ou un abonnement du studio en cours, chacune une fois ; le nombre de personnes actives figure en dessous. **Créances échues** laisse de côté les factures sans échéance prouvée ou en attente, et les compte à part. Ce sont des chiffres du jour : aucun historique n'est conservé.
- **Entrées en banque** et **Sorties de banque** additionnent les comptes d'une même devise. Avec plusieurs comptes, les virements entre vos propres comptes sont exclus, et la tuile le dit. Deux devises figurent sur deux lignes et ne sont jamais additionnées. **Partiel** signifie que certains jours n'ont pas de relevé.
- **Places réservées, 7 prochains jours** compte les places prises des cours à partir d'aujourd'hui, sans les cours annulés ni les rendez-vous. **Cartes bientôt terminées** compte les cartes en cours auxquelles il reste peu de cours ou peu de jours ; la tuile dit combien. Chacun ouvre sa liste et n'est là que si votre rôle peut ouvrir cette liste et si la fonction est activée.
- **Personnaliser** demande le droit de lire les chiffres de l'espace et le concepteur de rapports.
- Le ou la propriétaire active la page sous **Vue d'ensemble de l'espace** parmi les fonctionnalités. Désactivée, la liste d'attention et la page d'analyse restent telles quelles.

**Voir aussi:** [S'orienter dans l'application](#sorienter-dans-lapplication)

<!-- anchor: user.start.get-started -->
### La carte Premiers pas et les astuces

**Public:** Tout le monde

Vous ouvrez un espace et ne savez pas par où commencer. La carte **Premiers pas** vous indique une prochaine étape, et de courtes astuces expliquent chaque écran.

<p><img src="images/user-start-get-started--card.fr.b7202cc01.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Réserver](https://fdittgen-png.github.io/deskilo/#/reserve). La carte **Premiers pas dans** votre espace apparaît en haut du plan.
2. Suivez l'action proposée, par exemple **Choisir un créneau**.
3. Touchez **Pas maintenant** pour la mettre de côté.
4. Pour la faire revenir, ouvrez le menu d'affichage en haut du plan, celui qui indique **Plan**, et choisissez **Premiers pas**.

**Bon à savoir**

- Pour un propriétaire ou un administrateur, la carte indique ce qui manque avant que quiconque puisse réserver, avec **Terminer la mise en place**.
- Les astuces sont de petites cartes sur chaque écran. **Masquer l'astuce** en cache une, et **Astuce suivante** en montre une autre.
- Vous pouvez réafficher toutes les astuces masquées avec [Rétablir les astuces](#rétablir-les-astuces).

**Voir aussi:** [Rétablir les astuces](#rétablir-les-astuces) · [S'orienter dans l'application](#sorienter-dans-lapplication)

<!-- anchor: user.start.questionnaire -->
### Configurer une entreprise avec le guide de configuration de l'application

**Public:** Propriétaire

Le guide de mise en place mène votre entreprise à son premier objectif, par exemple la première facture, la première réservation ou le premier devis. Deux étapes au plus l’en séparent. Tout le reste peut attendre.

<p><img src="images/user-start-guide-goal.fr.b7202cc01.jpg" width="280"></p>

<p><img src="images/user-start-guide-goal--wide.fr.b7202cc01.jpg" width="560"></p>

**Étapes**

1. Créez ou ouvrez votre entreprise dans l’application.
2. Ouvrez **Configurer l’espace** > **Configurer l’espace**. Le titre nomme votre premier objectif et, dessous, pour un objectif qui a des étapes, une ligne dit où vous en êtes : « 0 sur 2 fait ».
3. La prochaine étape figure sur une carte. Touchez **Continuer**, remplissez la page et enregistrez.
4. Quand la carte affiche **Valeurs habituelles**, l’application a choisi ce que prennent la plupart des entreprises de votre genre. Touchez **Garder** pour accepter, ou **Modifier** pour indiquer les vôtres.
5. Faites l’autre étape de l’objectif. La ligne dit maintenant « 1 sur 2 fait ».
6. Quand la carte affiche **Vous pouvez prendre votre première réservation.** ou la même chose pour un autre objectif, touchez son bouton. Il ouvre la page où vous le faites : une nouvelle facture, un nouveau devis, le calendrier, le plan, les cotisations ou la page où l’on saisit du temps.

**Prêt** signifie que la première chose peut vraiment se faire maintenant. Une phrase comme **Vous pouvez prendre votre première réservation.** ne s’affiche que si DesKilo vient de le vérifier. Sinon, le guide nomme la seule chose qui manque, par exemple **Tous les cours sont complets.**, avec le bouton vers la page où vous y remédiez. **Impossible de vérifier** signifie que personne ne le sait pour le moment ; ce n’est donc pas un oui : touchez **Réessayer**. La même phrase se trouve dans l’aperçu et sous **Vérifier et ouvrir**.

**Choisir un autre premier objectif**

Le genre de votre activité ne fait que suggérer un objectif. C’est vous qui décidez.

1. Dans le guide de mise en place, allez à la carte **Que voulez-vous faire en premier ?** et touchez **Changer**. La carte n’apparaît pas quand il n’y a pas d’autre objectif à choisir, ni une fois l’objectif suggéré atteint.
2. Cochez un objectif. **Suggéré** figure sous celui qui est habituel pour votre genre d’activité.
3. Touchez **Commencer par là**. Le guide mène maintenant à cet objectif.

La liste contient les objectifs dont la fonctionnalité est activée. Choisir un objectif n’active aucune fonctionnalité. Deux objectifs demandent une fonctionnalité que toutes les entreprises n’ont pas :

- **Envoyez votre premier devis** demande **Devis clients**. Son étape est **Identité légale**, et il faut un client.
- **Saisissez votre premier temps** demande **Temps des membres**. Il n’a pas d’étape ; il faut un projet ouvert.

Un indépendant et une entreprise de services les trouvent juste après la facture.

Votre choix est aussi un réglage : **Valeurs des réglages** > **Activité** > **Ce qu’il faut faire d’abord**. Vous pouvez y revenir à **Ce qui convient au type d’activité** ou prendre **Plus d’objectif**.

Quand votre objectif est atteint, une carte le dit, par exemple **Votre premier devis est envoyé.**, et propose le suivant. Touchez **Ensuite : Envoyez votre première facture** pour continuer, ou **Rien de plus** pour un guide sans objectif. Rien ne s’ouvre tout seul.

*L’objectif que l’application suggère à chaque genre d’activité*

| Genre d’activité | Objectif suggéré | Ses étapes |
|---|---|---|
| **Espace de coworking** | Prenez la première réservation d’une place | **Places sur le plan** · **Tarifs et formules** |
| **Studio** | Prenez la première réservation d’un cours | **Cours et rendez-vous** · **Planning hebdomadaire** |
| **Cabinet** · **Salon** | Prenez votre premier rendez-vous | **Cours et rendez-vous** · **Intervenants et horaires** |
| **Commerce** · **Indépendant·e** · **Entreprise de services** | Envoyez votre première facture | **Identité légale** · **Comment recevoir vos paiements** |
| **Association** | Facturez la première cotisation | **Tarifs et formules** · **Inviter des membres** |

**Bon à savoir**

- Une étape qui en attend une autre dit laquelle. Si une fonctionnalité est désactivée, ses étapes disparaissent et l’objectif suivant qui convient à votre entreprise prend la place.
- **Plus tard** contient les étapes qui peuvent attendre, **Fait** celles qui sont terminées. Les deux sont repliés ; le nombre après le nom dit combien il y en a.
- Après **Garder**, **Annuler** retire votre accord jusqu’à la fermeture de l’application.
- Une fois l’objectif atteint, son titre disparaît. Les étapes sous **Plus tard** restent là pour le jour où vous en aurez besoin.
- Ouvrir une étape ne la termine pas. Ce que vous enregistrez, si.
- Sous la liste, **Ce que fait votre entreprise** change les fonctionnalités que vous utilisez, et **Vérifier et ouvrir** montre ce qui est prêt, ce qui reste à faire et ce qui est public. **Réglages avancés** se trouve replié en dessous.
- Sur un téléphone, une barre en bas ramène au guide et mène à l’étape suivante. Dans une fenêtre large, la liste reste à côté de la page de l’étape.
- Quand vous choisissez le pays, dans **Nom, pays et fuseau horaire** ou pour une autre entreprise, une phrase dit si les factures, les factures électroniques et la déclaration de TVA y sont prêtes. **Plus** ouvre les détails.
- Le guide de mise en place en ligne est une documentation, pas un formulaire de configuration séparé.

**Voir aussi:** [Créer un espace](#créer-un-espace) · [Importer l'espace (XML)](#importer-lespace-xml)

<!-- anchor: user.reserve.overview -->
## Réserver

Réserver une place est le cœur de DesKilo : vous regardez le plan de votre espace, vous choisissez un jour et une heure, vous touchez une place libre et vous confirmez. Ce chapitre suit ce chemin, puis présente ce qui l'entoure : les règles que vous rencontrez, le check-in et le check-out, la modification d'une réservation, et le Calendrier où tout ce qui est daté est rassemblé.

Dans ce chapitre :
- [Le hub Réserver et le plan](#le-hub-réserver-et-le-plan)
- [Se repérer sur le plan](#se-repérer-sur-le-plan)
- [Voir les places sous forme de liste](#voir-les-places-sous-forme-de-liste)
- [Choisir le jour et l'heure](#choisir-le-jour-et-lheure)
- [Vue Jour](#vue-jour)
- [Vue Semaine](#vue-semaine)
- [Vue Mois](#vue-mois)
- [Réserver une place](#réserver-une-place)
- [La feuille de réservation](#la-feuille-de-réservation)
- [S'installer tout de suite quand vous êtes déjà sur place](#sinstaller-tout-de-suite-quand-vous-êtes-déjà-sur-place)
- [Réserver une table, une salle ou un niveau entier](#réserver-une-table-une-salle-ou-un-niveau-entier)
- [Réserver pour quelqu'un d'autre](#réserver-pour-quelquun-dautre)
- [Répéter une réservation](#répéter-une-réservation)
- [Les règles que vous rencontrez en réservant](#les-règles-que-vous-rencontrez-en-réservant)
- [Jours de fermeture et jours fériés](#jours-de-fermeture-et-jours-fériés)
- [Check-in et check-out](#check-in-et-check-out)
- [Scanner un code d'espace](#scanner-un-code-despace)
- [Modifier ou annuler une réservation](#modifier-ou-annuler-une-réservation)
- [Quand une réservation attend une confirmation](#quand-une-réservation-attend-une-confirmation)
- [L'onglet Calendrier](#longlet-calendrier)
- [Jour, semaine, mois et liste dans le Calendrier](#jour-semaine-mois-et-liste-dans-le-calendrier)
- [Déplacer ou prolonger une réservation dans le Calendrier](#déplacer-ou-prolonger-une-réservation-dans-le-calendrier)
- [Les décisions qui vous attendent dans le Calendrier](#les-décisions-qui-vous-attendent-dans-le-calendrier)
- [Filtrer le Calendrier](#filtrer-le-calendrier)
- [Enregistrer une réservation dans votre propre calendrier](#enregistrer-une-réservation-dans-votre-propre-calendrier)

<!-- anchor: user.reserve.hub -->
### Le hub Réserver et le plan

**Public:** Membre · Administrateur·rice · Propriétaire

Vous voulez voir quelles places sont libres. Le hub Réserver s'ouvre sur le plan d'un niveau de votre espace, dessiné pour le jour et l'heure que vous regardez.

<p><img src="images/user-reserve-hub.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Réserver](https://fdittgen-png.github.io/deskilo/#/reserve).
2. Lisez le plan : chaque place porte son nom, un petit symbole et une couleur qui dit où elle en est.
3. Touchez une place pour agir dessus. Une place libre ouvre la feuille de réservation ; votre propre place propose le check-in et l'annulation ; la place de quelqu'un d'autre indique qui l'occupe et jusqu'à quand.
4. La légende sous la date explique les couleurs. Elle est identique sur le plan et dans les vues Jour, Semaine et Mois.

| État | Ce que cela signifie |
|---|---|
| **Libre** | Personne ne détient la place sur le créneau choisi. |
| **Réservée** | Quelqu'un l'a réservée. |
| **Présent** | La personne qui l'a réservée est arrivée. |
| **La mienne** | C'est votre réservation. |
| **Bloquée** | La place est hors service, par exemple pour maintenance. |
| **Jour fermé** | L'espace est fermé ce jour-là (vues Jour, Semaine et Mois). |

**Bon à savoir**

- Une place occupée montre qui s'y trouve : une initiale, ou une photo lorsque la personne en a mis une et que votre espace affiche les photos sur le plan. Un petit point vert signifie qu'elle utilise l'application en ce moment.
- Une table, une salle ou un niveau entier réservé le dit sur le plan, avec le nom de la personne qui le détient.
- Certains espaces affichent moins d'états : une place réservée et une place où l'on est arrivé ont alors le même aspect, et le blocage s'affiche **Indisponible**.
- Quand les dernières disponibilités n'ont pas pu être chargées, une bannière indique **Hors ligne** avec l'heure des dernières données et un bouton **Réessayer**, car une place affichée libre a pu être prise entre-temps.

**Voir aussi:** [Choisir le jour et l'heure](#choisir-le-jour-et-lheure) · [La feuille de réservation](#la-feuille-de-réservation)

<!-- anchor: user.reserve.plan-levels -->
### Se repérer sur le plan

**Public:** Membre · Administrateur·rice · Propriétaire

Vous voulez atteindre l'étage, la salle ou le bureau que vous avez en tête. Le plan peut être déplacé, agrandi et changé d'un niveau à l'autre.

<p><img src="images/user-reserve-plan-levels.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Touchez le nom du niveau en haut à droite du plan, par exemple *Premier étage*, et choisissez un autre niveau. Votre choix est conservé pour la prochaine ouverture du hub.
2. Zoomez avec deux doigts, ou avec **Zoom avant** et **Zoom arrière**. Faites glisser les barres de défilement le long des bords pour vous déplacer.
3. Touchez **Ajuster le plan à l'écran** pour ramener tout le niveau dans la vue.
4. Lisez le nom des salles dans le coin de chacune. Touchez une place à l'intérieur pour la réserver.

**Bon à savoir**

- Le sélecteur de niveau ne propose un menu que lorsque votre espace compte plus d'un niveau.
- Un niveau, une salle ou un bureau qui peut être réservé en entier a son propre bouton ou un double appui : voir [Réserver une table, une salle ou un niveau entier](#réserver-une-table-une-salle-ou-un-niveau-entier).

**Voir aussi:** [Voir les places sous forme de liste](#voir-les-places-sous-forme-de-liste) · [Vue Jour](#vue-jour)

<!-- anchor: user.reserve.list -->
### Voir les places sous forme de liste

**Public:** Membre · Administrateur·rice · Propriétaire

Vous préférez des lignes à un dessin, ou le plan est difficile à lire sur un petit écran. La liste montre les mêmes places, niveau par niveau et bureau par bureau.

<p><img src="images/user-reserve-list.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans [Réserver](https://fdittgen-png.github.io/deskilo/#/reserve), touchez **Vue liste**, le bouton à côté du menu d'affichage.
2. Trouvez la place. Chaque ligne la nomme et dit si elle est libre, réservée ou à vous.
3. Touchez **Réserver** sur une ligne libre pour ouvrir la feuille de réservation.
4. Pour revenir au dessin, touchez **Vue plan**.

**Bon à savoir**

- La liste suit le jour et l'heure que vous avez choisis, exactement comme le plan.
- Quand les favoris et les notes sont activés, chaque ligne porte aussi un cœur (**Ajouter aux favoris**) et des étoiles.

**Voir aussi:** [Choisir le jour et l'heure](#choisir-le-jour-et-lheure) · [La feuille de réservation](#la-feuille-de-réservation)

<!-- anchor: user.reserve.when -->
### Choisir le jour et l'heure

**Public:** Membre · Administrateur·rice · Propriétaire

Vous voulez réserver pour un autre jour, ou pour un moment qui n'est pas maintenant. Les deux rangées de commandes en haut du hub indiquent ce que vous regardez et quand.

<p><img src="images/user-reserve-when.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Touchez la date, par exemple 14 mai, et choisissez un jour dans le calendrier. Vous pouvez regarder jusqu'à un an à l'avance.
2. Choisissez l'heure. Si votre espace réserve à la demi-journée, touchez **Matin**, **Après-midi** ou **Journée entière**. S'il réserve à l'heure ou sur une plage libre, touchez la première heure pour définir **De** et la seconde pour définir **À**.
3. Lisez la ligne sous les commandes : elle nomme le jour, la période et les heures dans le fuseau horaire de l'espace, et dans le vôtre quand il diffère.
4. Pour revenir à aujourd'hui, touchez **Maintenant**.

**Bon à savoir**

- Les commandes que vous voyez suivent les règles de l'espace : certains espaces réservent à la demi-journée, d'autres à la journée seulement, d'autres à n'importe quelle heure sur une grille.
- Sur un téléphone, les pastilles de la partie de journée sont de petites icônes de demi-journée ou de journée entière. Maintenez-en une appuyée pour lire son nom et ses heures.
- Le plan répond pour l'heure que vous avez choisie : une place affichée libre l'est sur toute la durée.
- Lorsque les réservations se font à la demi-journée, la période sur laquelle vous commencez est votre période habituelle, définie dans [Période de réservation par défaut](#période-de-réservation-par-défaut).

**Voir aussi:** [Le hub Réserver et le plan](#le-hub-réserver-et-le-plan) · [Réserver une place](#réserver-une-place)

<!-- anchor: user.reserve.day-view -->
### Vue Jour

**Public:** Membre · Administrateur·rice · Propriétaire

Vous voulez voir qui est où pendant la journée, et pas seulement à un instant donné. La vue **Jour** dispose chaque place en ligne le long des heures.

<p><img src="images/user-reserve-day-view.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans [Réserver](https://fdittgen-png.github.io/deskilo/#/reserve), ouvrez le menu d'affichage, qui indique d'abord **Plan**, et choisissez **Jour**.
2. Choisissez le jour avec le bouton de date. Choisissez un niveau avec les pastilles au-dessus des lignes : **Tous les étages** ou un seul niveau.
3. Lisez les barres. Chacune est une réservation, avec le nom de la personne qui la détient ; les vôtres ressortent dans la couleur de **La mienne**.
4. Touchez un créneau libre d'une ligne pour réserver cette place à l'heure que vous avez choisie. Touchez votre propre réservation pour ouvrir son détail ; touchez celle d'une autre personne pour voir qui l'occupe et jusqu'à quand.

**Bon à savoir**

- Un jour fermé est dessiné comme fermé et ne peut pas être réservé.
- Le menu derrière la commande **Vue** contient aussi **Semaine** et **Mois**.

**Voir aussi:** [Vue Semaine](#vue-semaine) · [Modifier ou annuler une réservation](#modifier-ou-annuler-une-réservation)

<!-- anchor: user.reserve.week-view -->
### Vue Semaine

**Public:** Membre · Administrateur·rice · Propriétaire

Vous voulez trouver une matinée ou un après-midi libre dans les jours qui viennent. La vue **Semaine** montre les places sur le côté et les jours de la semaine en travers.

<p><img src="images/user-reserve-week-view.fr.b8fa17aa9.jpg" width="420"></p>

**Étapes**

1. Ouvrez le menu d'affichage et choisissez **Semaine**.
2. Trouvez votre jour. Chaque jour compte deux cases côte à côte, le matin et l'après-midi. Une case remplie montre l'initiale de la personne qui la détient.
3. Touchez une case vide pour réserver cette moitié de journée sur cette place.
4. Touchez le nom d'un jour en haut pour passer à ce jour dans la vue **Jour**.

**Bon à savoir**

- Les jours fermés sont grisés et portent une marque de fermeture.
- Choisissez **Tous les étages** ou un seul niveau avec les pastilles au-dessus de la grille.

**Voir aussi:** [Vue Jour](#vue-jour) · [Vue Mois](#vue-mois)

<!-- anchor: user.reserve.month-view -->
### Vue Mois

**Public:** Membre · Administrateur·rice · Propriétaire

Vous voulez savoir quels jours ont de la place. La vue **Mois** compte les places libres pour chaque jour.

<p><img src="images/user-reserve-month-view.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez le menu d'affichage et choisissez **Mois**.
2. Lisez chaque jour : le nombre de places libres sur le total, par exemple 6/6. Les jours fermés indiquent **Fermé**.
3. Touchez un jour pour l'ouvrir dans la vue **Jour**, où vous voyez qui a réservé.

**Bon à savoir**

- Le décompte couvre tous les niveaux de l'espace.
- Aujourd'hui est entouré.

**Voir aussi:** [Jours de fermeture et jours fériés](#jours-de-fermeture-et-jours-fériés) · [Vue Jour](#vue-jour)

<!-- anchor: user.reserve.book -->
### Réserver une place

**Public:** Membre · Administrateur·rice · Propriétaire

Vous voulez une place pour un jour et une heure donnés. Depuis le plan, quelques touches suffisent : le jour, l'heure, la place et une confirmation.

[Simulation en anglais](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=fr-desk) · Voyez la réservation du bureau 14 par Sam du côté de North Desk. La liste des élèves de Willow Yoga reste privée.

**Étapes**

1. Ouvrez [Réserver](https://fdittgen-png.github.io/deskilo/#/reserve) et choisissez le jour et l'heure, comme décrit dans [Choisir le jour et l'heure](#choisir-le-jour-et-lheure).
2. Choisissez le niveau, si votre espace en compte plusieurs.
3. Touchez une place libre. La feuille de réservation s'ouvre dessus.
4. Vérifiez la ligne qui nomme la place et la période, modifiez ce qu'il faut, puis touchez **Réserver**.
5. Un message confirme la réservation. Touchez **Détails** dedans pour ouvrir la nouvelle réservation.

**Bon à savoir**

- Rien n'est réservé tant que vous n'avez pas touché **Réserver**.
- Si la place a été prise il y a une seconde, l'application vous le dit au lieu de la réserver deux fois.
- Si la connexion tombe après votre appui, l'écran **Votre demande de réservation** vous permet de vérifier ce qui s'est passé, de reprendre la même demande ou d'y renoncer. Une demande n'est jamais réservée deux fois.
- Un jour fermé, le plan indique **Fermé ce jour-là** et propose le prochain jour d'ouverture.

**Voir aussi:** [La feuille de réservation](#la-feuille-de-réservation) · [Les règles que vous rencontrez en réservant](#les-règles-que-vous-rencontrez-en-réservant)

<!-- anchor: user.reservations.booking-sheet -->
### La feuille de réservation

**Public:** Membre · Administrateur·rice · Propriétaire

Vous avez touché une place libre et la feuille s'ouvre. Elle montre ce que vous allez réserver et vous laisse l'ajuster avant de confirmer. La feuille ne fait que proposer : les règles de l'espace sont vérifiées à la confirmation.

<p><img src="images/user-reservations-booking-sheet.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Lisez le résumé : l'espace, le niveau, le bureau et la place, la personne pour qui la réservation est faite, le jour, les heures et la répétition.
2. Ajustez la période. En demi-journées, touchez **Matin**, **Après-midi** ou **Journée entière**. Sur une grille horaire, définissez **De** et **Jusqu'à** ; sur une grille à la minute, un curseur nommé **Durée** règle la longueur. Quand vous déplacez **De**, la durée reste et **Jusqu'à** suit, jusqu'à la réservation suivante ou la fin de la journée.
3. Ouvrez **Plus d'options** pour répéter la réservation.
4. Si vous le souhaitez, ajoutez la place à vos favoris avec le cœur, ou notez-la avec les étoiles.
5. Touchez **Réserver**.

**Bon à savoir**

- Si la période choisie n'est pas autorisée, une ligne rouge sous la période en donne la raison et **Réserver** reste grisé.
- Sous votre choix figure ce que cette réservation utilise : des demi-journées du plan, par exemple « Dans le plan : 13 sur 46 demi-journées », des demi-journées d'un carnet, ou le montant de ce qui est hors plan. Quand le plan n'en accepte plus, c'est dit au même endroit, avec ce qu'il faut faire. Si vous réservez pour quelqu'un d'autre, son nom est placé devant. Une répétition le dit pour chaque mois.
- Lorsqu'un chiffre manque, par exemple parce que vous ne pouvez pas voir les carnets du membre, la feuille indique que le montant figure sur le relevé.
- Si une autre réservation suit sur la même place, la feuille indique que la place est réservée à partir de cette heure et arrête votre réservation là.
- Les administrateurs voient **Réserver pour** et, pour bloquer une place, **Gérer la ressource**.
- Quand la période choisie inclut l'instant présent, un interrupteur **Pointer tout de suite** apparaît, désactivé par défaut.

**Voir aussi:** [S'installer tout de suite quand vous êtes déjà sur place](#sinstaller-tout-de-suite-quand-vous-êtes-déjà-sur-place) · [Répéter une réservation](#répéter-une-réservation) · [Réserver pour quelqu'un d'autre](#réserver-pour-quelquun-dautre)

<!-- anchor: user.reserve.walk-up -->
### S'installer tout de suite quand vous êtes déjà sur place

**Public:** Membre · Administrateur·rice · Propriétaire

Vous êtes devant une place libre et voulez la prendre tout de suite. Sur le plan du jour, la feuille de réservation propose deux actions côte à côte.

<p><img src="images/user-reserve-walk-up.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Réserver](https://fdittgen-png.github.io/deskilo/#/reserve) sur aujourd'hui, sans autre heure choisie, et touchez une place libre.
2. En haut de la feuille, choisissez **Réserver** ou **S'installer maintenant**.
3. **Réserver** garde la période que vous avez choisie. **S'installer maintenant** passe à la période en cours et vous marque présent.
4. Touchez **S'installer** pour confirmer.

**Bon à savoir**

- Le check-in s'arrête là où commence la réservation suivante sur cette place, et la feuille vous l'indique.
- Un check-in sur place doit commencer aujourd'hui.
- Lorsque les réservations se font à la demi-journée, le check-in se termine avec la demi-journée en cours, ou avec la journée quand votre période habituelle est la journée entière.

**Voir aussi:** [Check-in et check-out](#check-in-et-check-out) · [Les règles que vous rencontrez en réservant](#les-règles-que-vous-rencontrez-en-réservant)

<!-- anchor: user.reserve.whole-space -->
### Réserver une table, une salle ou un niveau entier

**Public:** Membre · Administrateur·rice · Propriétaire

Il vous faut toute la table, toute la salle ou tout l'étage, pour une réunion ou une journée. Les espaces configurés pour cela peuvent être réservés d'un seul tenant.

<p><img src="images/user-reserve-whole-space.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Sur le plan, touchez deux fois le bureau, la salle ou l'étage vide. Pour un niveau, vous pouvez aussi toucher **Réserver le niveau**, le bouton sous le sélecteur de niveau.
2. La feuille nomme l'espace, la période et le **Prix par demi-journée** lorsqu'il y en a un.
3. Touchez **S'installer** pour le prendre maintenant, ou **Réserver** pour le réserver sur la période affichée.
4. Dans la feuille de réservation qui s'ouvre, choisissez la période et touchez **Réserver**.

**Bon à savoir**

- Un membre a besoin du droit de réserver des espaces entiers ; les propriétaires et les administrateurs l'ont. Sans lui, la feuille indique **Vous n'êtes pas autorisé à réserver une table, un bureau ou un niveau entier.**
- Un espace entier ne peut pas être réservé tant qu'une de ses places est prise sur cette période, et aucune place ne peut être réservée tant que sa table, sa salle ou son niveau est réservé en entier.
- Lorsque le propriétaire exige une approbation, la réservation d'un espace entier bloque l'espace immédiatement et attend les validateurs ; s'ils la rejettent, elle est annulée.

**Voir aussi:** [Quand une réservation attend une confirmation](#quand-une-réservation-attend-une-confirmation) · [Scanner un code d'espace](#scanner-un-code-despace)

<!-- anchor: user.reserve.for-someone -->
### Réserver pour quelqu'un d'autre

**Public:** Administrateur·rice · Propriétaire

Vous voulez réserver une place au nom d'un membre. Les administrateurs peuvent choisir le membre dans la feuille de réservation.

<p><img src="images/user-reserve-for-someone.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Touchez une place libre dans [Réserver](https://fdittgen-png.github.io/deskilo/#/reserve) pour ouvrir la feuille de réservation.
2. Ouvrez **Réserver pour** et choisissez le membre.
3. Le résumé indique maintenant **Réservation pour** ce membre, et le bouton devient **Envoyer pour confirmation**.
4. Touchez **Envoyer pour confirmation**. Un message indique « Envoyé à » ce membre « pour confirmation ».

**Bon à savoir**

- Pour une personne sans compte, le bouton indique **Réserver** : elle ne peut pas confirmer, la réservation est donc valable aussitôt et un message dit pour qui elle est faite.
- Le membre doit accepter avant que la réservation existe. Il retrouve la demande dans son Calendrier et dans ses notifications.
- Une réservation faite pour quelqu'un d'autre n'est jamais pointée et ne peut pas être répétée.
- Le champ **Réserver pour** n'apparaît que si le propriétaire autorise les administrateurs à réserver pour des membres. Pour un niveau entier, le propriétaire décide qui peut l'attribuer.

**Voir aussi:** [Quand une réservation attend une confirmation](#quand-une-réservation-attend-une-confirmation) · [Les décisions qui vous attendent dans le Calendrier](#les-décisions-qui-vous-attendent-dans-le-calendrier)

<!-- anchor: user.reserve.series -->
### Répéter une réservation

**Public:** Membre · Administrateur·rice · Propriétaire

Vous êtes à la même place chaque mardi, ou chaque jour ouvré pendant un mois. Une réservation répétée crée toutes les dates d'un coup.

<p><img src="images/user-reserve-series.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez la feuille de réservation sur une place libre et le premier jour voulu.
2. Ouvrez **Plus d'options**.
3. Dans **Répéter**, choisissez **Tous les jours**, **Tous les jours ouvrés** ou **Chaque semaine**. Par défaut, c'est **Ne se répète pas**.
4. Définissez **Répéter jusqu'au**, la dernière date. La feuille propose quatre semaines plus tard.
5. Touchez **Réserver**. Une boîte de dialogue indique combien de réservations ont été créées.

**Bon à savoir**

- Les dates qui n'ont pas pu être réservées sont listées dans la boîte de dialogue et ignorées. Les autres sont maintenues.
- Pour annuler une réservation répétée, ouvrez l'une de ses dates et choisissez **Annuler cette occurrence** ou **Annuler celle-ci et les suivantes**.
- Vous pouvez aussi transformer une réservation unique en réservation répétée depuis **Modifier l'horaire** dans son détail.
- La répétition n'est pas proposée quand vous réservez pour quelqu'un d'autre.

**Voir aussi:** [Modifier ou annuler une réservation](#modifier-ou-annuler-une-réservation) · [La feuille de réservation](#la-feuille-de-réservation)

<!-- anchor: user.reserve.policies -->
### Les règles que vous rencontrez en réservant

**Public:** Membre · Administrateur·rice · Propriétaire

Vous avez essayé de réserver et l'application a refusé, ou vous vous demandez ce qui est permis. Votre propriétaire fixe les règles de l'espace ; voici ce que vous en voyez.

| Règle | Ce que vous voyez |
|---|---|
| Heures d'ouverture et jours ouvrés | Le plan et les vues suivent la journée de travail, de 08:00 à 17:00 par défaut, avec la coupure de demi-journée à 12:00. Un jour fermé indique **Fermé ce jour-là**. |
| En dehors des heures d'ouverture | Dépend de l'espace. Désactivé : **Les réservations en dehors des heures d'ouverture ne sont pas autorisées.** Spontané seulement : vous pouvez vous installer sur place mais pas réserver à l'avance. Libre : autorisé, jamais compté ni facturé. Facturé : autorisé et compté comme utilisation, sauf un jour où vous détenez déjà une réservation ordinaire. |
| Réservations passées | Une réservation un jour déjà terminé est refusée, sauf si le propriétaire autorise les réservations passées : **Cette réservation est entièrement dans le passé.** Plus tôt le même jour, elle est enregistrée comme une visite passée. |
| Limites | Une réservation a un horizon maximal (**Trop loin**, 90 jours par défaut), une durée minimale et une durée maximale (**Trop court**, **Trop long**) et se termine le jour où elle commence. |
| Une place à la fois | Par défaut, vous pouvez détenir une seule réservation sur une période donnée : **Vous avez déjà une réservation sur cette période**. Un administrateur peut vous en autoriser davantage. |
| Limite de réservations | **Limite de réservations atteinte** quand vous détenez le maximum de réservations ouvertes autorisé. |
| Jours de votre formule | Quand les jours de votre formule sont épuisés, le réglage du propriétaire pour vous s'applique : les réservations peuvent s'arrêter, on peut vous proposer d'acheter un forfait, ou les jours supplémentaires sont facturés. La feuille de réservation le dit avant que vous ne touchiez **Réserver**. |

**Étapes**

1. Quand une période est refusée, lisez la ligne rouge sous elle dans la feuille de réservation.
2. Changez le jour, l'heure ou la place, ou demandez à un administrateur.
3. Si vos jours sont épuisés, ouvrez [Finances](https://fdittgen-png.github.io/deskilo/#/money) pour voir votre formule et, lorsque c'est proposé, touchez **Demander des demi-journées supplémentaires**.

**Bon à savoir**

- Les mêmes règles s'appliquent sur le plan, dans le hub Réserver, sur un code scanné et à la borne murale.
- L'application vérifie une période avant de vous la proposer : la plupart des refus apparaissent donc dans la feuille et non après votre appui.

**Voir aussi:** [Politiques de réservation](#règles-de-réservation) · [Réservations simultanées](#réservations-simultanées) · [Limite de réservations](#limite-de-réservations)

<!-- anchor: user.reserve.closed-days -->
### Jours de fermeture et jours fériés

**Public:** Membre · Administrateur·rice · Propriétaire

Vous voulez savoir pourquoi un jour ne peut pas être réservé. Votre espace est fermé certains jours de la semaine et les jours de fermeture que le propriétaire a ajoutés, comme les jours fériés.

<p><img src="images/user-reserve-closed-days.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Choisissez le jour dans [Réserver](https://fdittgen-png.github.io/deskilo/#/reserve). Un jour fermé affiche une bannière, **Fermé ce jour-là**.
2. Touchez le raccourci de la bannière, qui indique « Afficher » et le prochain jour d'ouverture, pour y aller.
3. Dans **Mois**, les jours fermés indiquent **Fermé** ; dans **Semaine**, ils sont grisés avec une marque ; dans **Jour**, ils sont marqués comme fermés, sous l'entrée de légende **Jour fermé**.
4. Dans le Calendrier, les jours fermés sont ombrés, et un jour que le propriétaire a fermé pour une raison la nomme.

**Bon à savoir**

- Un jour fermé, les places portent le symbole de blocage et ne peuvent être ni réservées ni pointées.
- Les jours fériés apparaissent exactement comme n'importe quel autre jour de fermeture.

**Voir aussi:** [Vue Mois](#vue-mois) · [Jours de fermeture](#jours-de-fermeture) · [Jours d'ouverture](#jours-douverture)

<!-- anchor: user.reserve.check-in -->
### Check-in et check-out

**Public:** Membre · Administrateur·rice · Propriétaire

Vous arrivez à votre place, et plus tard vous partez. Le check-in dit que vous êtes là ; le check-out libère ce dont vous n'avez plus besoin.

<p><img src="images/user-reserve-check-in.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Réserver](https://fdittgen-png.github.io/deskilo/#/reserve), trouvez le jour de votre réservation et touchez votre propre place, celle marquée **La mienne**.
2. Touchez **S'installer**. S'il est grisé, il indique quand il ouvre, par exemple « Le check-in ouvre le 14 mai ».
3. Quand vous partez, touchez de nouveau votre place et touchez **Partir**. Le reste de la réservation est aussitôt libéré pour les autres.
4. La réservation indique alors **Terminée : départ enregistré à** l'heure du départ.

**Bon à savoir**

- Le check-in ouvre 15 minutes avant le début, ou un pas de grille avant lorsque la grille est plus large. Lorsque les réservations se font à la demi-journée, à la journée ou à l'heure réelle, il ouvre pour toute la journée de la réservation.
- Il se ferme à la fin de la réservation : **Cette réservation est terminée — s'installer n'est plus possible.**
- Si vous êtes encore pointé ailleurs, faites d'abord votre check-out là-bas.
- Avec le check-in et le check-out automatiques, une réservation que personne n'a pointée à l'arrivée ou au départ se termine d'elle-même une fois son heure passée. Sans eux, une réservation sans check-in indique **Cette période est terminée sans arrivée enregistrée.**
- À une borne murale, vous pointez avec votre badge ; voir [Votre badge](#votre-badge) et [Check-in par badge NFC](#pointage-par-badge-nfc).

**Voir aussi:** [Scanner un code d'espace](#scanner-un-code-despace) · [Modifier ou annuler une réservation](#modifier-ou-annuler-une-réservation)

<!-- anchor: user.reserve.scan -->
### Scanner un code d'espace

**Public:** Membre · Administrateur·rice · Propriétaire

Vous êtes devant un bureau, une salle ou une place qui porte une carte QR, ou une chaise avec une étiquette NFC. Scanner montre ce que vous pouvez faire là, sans chercher sur le plan.

<p><img src="images/user-reserve-scan.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans [Réserver](https://fdittgen-png.github.io/deskilo/#/reserve), touchez **Scanner un code d'espace**, l'icône de scanner en haut de l'écran.
2. Pointez l'appareil photo vers la carte, ou saisissez le numéro imprimé dans **Code** et touchez **Confirmer**. Approchez votre téléphone de l'étiquette NFC d'une chaise lorsque l'appareil le permet.
3. Pour une place, choisissez **Arrivée**, **Réserver** ou **Départ**, les mêmes actions qu'à la borne, sans l'étape du badge.
4. Pour une table, un bureau ou un niveau, la feuille montre son état, sa période et son **Prix par demi-journée** ; touchez **Arrivée**, **Réserver** ou **Voir sur le plan**.

**Bon à savoir**

- Si quelqu'un d'autre détient l'espace, la feuille dit qui et propose d'écrire à cette personne.
- Un code qui n'est pas de cet espace de travail indique **Ce n'est pas un code d'espace de cet espace de travail.** Un espace supprimé indique **Ce code ne correspond plus à aucun espace ici.**
- Dans un navigateur, l'appareil photo n'est pas disponible : saisissez le code à la place. Une étiquette NFC n'identifie que des places.
- L'icône de scanner n'apparaît que lorsque votre espace utilise des codes QR.

**Voir aussi:** [Réserver une table, une salle ou un niveau entier](#réserver-une-table-une-salle-ou-un-niveau-entier) · [Check-in et check-out](#check-in-et-check-out)

<!-- anchor: user.reserve.change -->
### Modifier ou annuler une réservation

**Public:** Membre · Administrateur·rice · Propriétaire

Vos plans ont changé. Vous pouvez déplacer une réservation, la raccourcir, la prolonger ou l'annuler, tant qu'elle n'a pas été utilisée.

<p><img src="images/user-reserve-change.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez la réservation : touchez-la dans la vue **Jour** ou **Semaine**, dans le Calendrier, ou touchez **Détails** dans le message qui suit une réservation.
2. Pour une réservation qui n'a pas commencé, touchez **Modifier l'horaire** pour choisir une autre période, ou **Annuler la réservation** pour la supprimer. Dans le Calendrier, vous pouvez aussi [la faire glisser vers son nouvel horaire](#déplacer-ou-prolonger-une-réservation-dans-le-calendrier).
   Une réservation de place propose aussi **Changer de place** : touchez une place libre sur le plan, et la réservation y est déplacée en une seule étape, avec son horaire. Rien n'est annulé, la place que vous aviez ne se perd donc pas en route.
3. Pour une réservation répétée, choisissez **Annuler cette occurrence** ou **Annuler celle-ci et les suivantes**.
4. Pour une réservation pour laquelle vous êtes pointé, **Rester plus longtemps** et **Terminer plus tôt** apparaissent lorsque les règles de l'espace autorisent une fin plus tardive ou plus précoce. Le début ne bouge pas.
5. Pour une réservation commencée, pointée ou terminée, et si votre espace autorise les demandes de suppression, touchez **Demander la suppression**, donnez un motif si vous le souhaitez, puis touchez **Envoyer la demande**.

**Bon à savoir**

- **Demander la suppression** ne supprime rien : un propriétaire ou un administrateur décide si le check-in a seulement été oublié, auquel cas la réservation reste, ou si la réservation n'a jamais été utilisée, auquel cas elle est supprimée.
- Un administrateur, ou toute personne qui a le droit de gérer les réservations, fait de même avec la réservation de quelqu'un d'autre : depuis le plan, le Calendrier ou la page du membre, la même fiche s'ouvre. Elle indique à qui est la réservation et propose **Modifier l'horaire**, **Changer de place** et **Annuler la réservation**. Le membre en est informé. Une réservation louée peut seulement être annulée ainsi.
- Quand le loyer d'une réservation figure déjà sur une facture, l'application nomme cette facture avant l'annulation.
- Une réservation qui attend une décision garde d'ici là sa place et ses horaires. Elle peut être annulée.
- Là où la réservation d'un bureau entier, d'une salle ou d'un étage demande une approbation, une telle réservation ne reçoit pas plus de temps : faites une nouvelle réservation.
- **Voir sur le plan** conduit à la place sur le plan.

**Voir aussi:** [Check-in et check-out](#check-in-et-check-out) · [Enregistrer une réservation dans votre propre calendrier](#enregistrer-une-réservation-dans-votre-propre-calendrier) · [Répéter une réservation](#répéter-une-réservation)

<!-- anchor: user.reserve.awaiting -->
### Quand une réservation attend une confirmation

**Public:** Membre · Administrateur·rice · Propriétaire

Une réservation ou une demande indique **en attente de confirmation**. Cela ne signifie pas que quelque chose s'est mal passé : quelqu'un doit encore dire oui.

**Étapes**

1. Regardez ce qui attend : le Calendrier le liste avec les mots **en attente de confirmation**, et une décision qui vous est adressée se trouve sous **Alertes**. La réservation elle-même affiche **En attente d'une décision** dans le Calendrier, dans vos réservations et sur la page du membre.
2. Si c'est à vous de décider, touchez-y **Accepter** ou la croix.
3. Si vous attendez quelqu'un d'autre, rien n'est demandé de votre part ; la réponse arrive par notification et dans le Calendrier.

Ce qui attend une confirmation :

- Une réservation qu'un administrateur a faite pour vous : vous la confirmez.
- Une réservation d'espace entier, quand le propriétaire demande aux validateurs de l'approuver. L'espace reste bloqué en attendant, et un rejet annule la réservation.
- Une demande de suppression d'une réservation déjà commencée, pointée ou terminée.

**Bon à savoir**

- Qui peut valider et combien de personnes doivent être d'accord relève de la règle du propriétaire ; voir [Règles de validation](#règles-de-validation-domaine-par-domaine).
- Une demande montre son avancement, par exemple 1/2 validations, puis son issue : validée, refusée, rejetée ou expirée.

**Voir aussi:** [Réserver pour quelqu'un d'autre](#réserver-pour-quelquun-dautre) · [Les décisions qui vous attendent dans le Calendrier](#les-décisions-qui-vous-attendent-dans-le-calendrier)

<!-- anchor: user.reserve.calendar -->
### L'onglet Calendrier

**Public:** Membre · Administrateur·rice · Propriétaire

Vous voulez tout ce qui est daté au même endroit : vos réservations, vos cours, vos alertes, vos messages, vos paiements à venir. Le Calendrier montre chaque élément à son jour et à son heure, et chacun ouvre sa source.

<p><img src="images/user-reserve-calendar.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Calendrier](https://fdittgen-png.github.io/deskilo/#/calendar). **Mon calendrier** contient vos propres dates ; **Emplacements** montre qui a quelle place. Qui planifie les cours a aussi **Cours**.
2. Avancez avec les flèches, ou balayez de côté sur un téléphone. **Aujourd'hui** vous ramène.
3. Touchez un élément pour l'ouvrir : une réservation ouvre son détail, un message sa conversation, une facture sa fiche.
4. Pour réserver, touchez un créneau libre dans **Emplacements** : **Nouvelle réservation** s'ouvre avec la place et l'heure.

**Bon à savoir**

- Tout le monde dans l'espace voit les réservations dans **Emplacements**, car le plan montre l'occupation à tous. Les messages et l'argent restent privés pour vous et pour les personnes que les règles de l'espace autorisent.
- Avec la permission sur les finances ou sur les membres, vous ouvrez le calendrier d'un autre membre dans **Filtres**. Ce que le serveur n'autorise pas est nommé au-dessus des jours et ne ressemble jamais à un jour vide.
- Le travail de projet figure dans le Calendrier à son jour et ouvre son projet : le travail avec une heure à cette heure, un événement sans heure en tête de sa journée. Si vous émettez des factures depuis les Ventes, vous voyez le travail de toute l'entreprise. Les autres membres d'une équipe voient leurs propres événements et temps, qui mènent à la page **Temps**.
- Votre espace peut limiter le Calendrier aux réservations, ou à une liste.

**Voir aussi:** [Jour, semaine, mois et liste dans le Calendrier](#jour-semaine-mois-et-liste-dans-le-calendrier) · [Déplacer ou prolonger une réservation dans le Calendrier](#déplacer-ou-prolonger-une-réservation-dans-le-calendrier) · [Enregistrer une réservation dans votre propre calendrier](#enregistrer-une-réservation-dans-votre-propre-calendrier)

<!-- anchor: user.reserve.calendar-views -->
### Jour, semaine, mois et liste dans le Calendrier

**Public:** Membre · Administrateur·rice · Propriétaire

Vous voulez voir un jour, une semaine ou un mois d'un coup d'œil, ou les lire en liste.

<p><img src="images/user-reserve-calendar-views.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Choisissez **Jour**, **3 jours**, **Semaine** ou **Mois** au-dessus des jours. Quand la place manque, ces choix se trouvent derrière le bouton **Vue**.
2. Choisissez la forme : **Calendrier** place les éléments sur leurs heures, **Liste** les met les uns sous les autres et, dans **Emplacements**, **Par emplacement** donne une ligne à chaque place.
3. Dans **Mois**, touchez un jour : sur un téléphone, ses éléments figurent sous le mois ; sur un ordinateur, le jour s'ouvre.
4. Les jours et les heures de fermeture sont ombrés ; un jour fermé pour une raison la nomme.

**Bon à savoir**

- Les éléments d'une même heure figurent côte à côte. Quand un jour en contient plus qu'il n'y a de place, un nombre indique combien ; touchez-le pour les voir tous.
- Le Calendrier montre aussi la date d'échéance d'un paiement et chaque dépense programmée qui arrive à échéance.
- Au clavier : T va à aujourd'hui, D, W et M choisissent le jour, la semaine et le mois, A la liste. Les flèches vont d'un élément à l'autre, et Entrée en ouvre un.
- Maintenez Ctrl et tournez la molette de la souris pour agrandir ou réduire les heures.

**Voir aussi:** [L'onglet Calendrier](#longlet-calendrier) · [Jours de fermeture et jours fériés](#jours-de-fermeture-et-jours-fériés)

<!-- anchor: user.reserve.calendar-move -->
### Déplacer ou prolonger une réservation dans le Calendrier

**Public:** Membre · Administrateur·rice · Propriétaire

Vos plans ont changé. Prenez la réservation dans le Calendrier et posez-la là où elle doit être ; rien n'est annulé en chemin.

**Étapes**

1. Ouvrez [Calendrier](https://fdittgen-png.github.io/deskilo/#/calendar) et affichez les jours dont vous avez besoin.
2. Faites glisser la réservation vers son nouveau jour ou sa nouvelle heure. Sur un téléphone, gardez le doigt dessus jusqu'à ce qu'elle se soulève, puis déplacez-la.
3. Pour l'allonger ou la raccourcir, tirez sur sa fin.
4. Pour une autre place, choisissez **Par emplacement** dans **Emplacements** et faites glisser la réservation sur la ligne de cette place.
5. Un message confirme le nouvel horaire. **Annuler** remet la réservation à sa place.

**Bon à savoir**

- Tant que vous la tenez, le Calendrier dit si elle convient. Si la place est prise ou l'espace fermé, rien ne change.
- Vous déplacez vos propres réservations. Qui a le droit de gérer les réservations déplace celles de tous ; l'application demande d'abord, car le membre en est informé.
- Une réservation commencée garde son début et sa place. Celle qui attend une décision et celle qui est louée restent telles quelles.
- Au clavier : la barre d'espace prend la réservation, les flèches la portent, avec Maj sa fin seulement, la barre d'espace la pose et Échap la remet.

**Voir aussi:** [Modifier ou annuler une réservation](#modifier-ou-annuler-une-réservation) · [Jour, semaine, mois et liste dans le Calendrier](#jour-semaine-mois-et-liste-dans-le-calendrier)

<!-- anchor: user.reserve.calendar-decisions -->
### Les décisions qui vous attendent dans le Calendrier

**Public:** Membre · Administrateur·rice · Propriétaire

On vous a demandé de confirmer quelque chose. Le nombre sur **Alertes** dans le Calendrier indique combien de décisions vous attendent.

<p><img src="images/user-reserve-calendar-decisions.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Calendrier](https://fdittgen-png.github.io/deskilo/#/calendar) et choisissez **Alertes**. Chaque décision en attente est une carte avec un court texte et la date d'envoi.
2. Lisez la carte. Elle peut indiquer le nombre de validations, par exemple 1/2 validations.
3. Touchez **Accepter** pour approuver, ou la croix pour refuser.

**Bon à savoir**

- Une fois que vous avez répondu, la décision reste dans la liste avec son issue.
- Si votre Calendrier n'a pas d'**Alertes**, les décisions figurent au-dessus de **Mon calendrier**, sous **À décider**.

**Voir aussi:** [Quand une réservation attend une confirmation](#quand-une-réservation-attend-une-confirmation) · [Règles de validation](#règles-de-validation-domaine-par-domaine)

<!-- anchor: user.reserve.calendar-filters -->
### Filtrer le Calendrier

**Public:** Membre · Administrateur·rice · Propriétaire

Vous ne cherchez que des réservations, ou une seule salle. **Filtres** montre ce qu'il vous faut et laisse le reste de côté.

<p><img src="images/user-reserve-calendar-filters.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Ouvrez **Mon calendrier**, **Emplacements** ou **Cours** et touchez **Filtres**.
2. Dans **Mon calendrier**, choisissez un ou plusieurs types, comme **Réservations**, **Cours** ou **Échéances** ; **Tous** montre tous les types. Dans **Emplacements**, choisissez le niveau, le type de place, le membre ou l'état ; dans **Cours**, le cours, l'intervenant ou la salle.
3. Ce que vous avez choisi figure au-dessus des jours. Touchez sa croix pour l'enlever. Si vous venez d'un lieu précis, par exemple depuis le bail, **Lieu** y figure avec son nom.

**Bon à savoir**

- Les types proposés dépendent de ce que votre espace a activé, par exemple les validations.
- Avec les cours activés, **Cours** montre les cours que vous avez réservés, que vous attendez ou que vous donnez, avec leur salle et leur heure. Touchez-en un pour l'ouvrir.
- Un lien vers la page ouvre les mêmes jours dans la même vue.

**Voir aussi:** [L'onglet Calendrier](#longlet-calendrier) · [Jour, semaine, mois et liste dans le Calendrier](#jour-semaine-mois-et-liste-dans-le-calendrier)

<!-- anchor: user.reserve.calendar-file -->
### Enregistrer une réservation dans votre propre calendrier

**Public:** Membre · Administrateur·rice · Propriétaire

Vous voulez une réservation, ou tout ce qui est à l'écran, dans le calendrier de votre téléphone ou de votre ordinateur. L'application écrit un fichier calendrier standard que Google, Outlook, Apple et d'autres savent importer.

<p><img src="images/user-reserve-calendar-file.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Pour une réservation, ouvrez-la et touchez **Enregistrer le fichier calendrier**. Lisez l'aperçu : l'**Événement**, **Quand**, **Lieu**, **Statut** et le nom du **Fichier**. Ouvrez **Contenu du fichier** pour lire le fichier lui-même.
2. Touchez **Enregistrer**. L'application enregistre le fichier, en général dans votre dossier de téléchargements, et vous indique où ; ouvrez-le avec votre calendrier.
3. Pour tout ce qui est à l'écran, ouvrez le [Calendrier](https://fdittgen-png.github.io/deskilo/#/calendar), choisissez les jours et les filtres, puis touchez **Enregistrer comme fichier d'agenda** dans le menu au-dessus des jours.

**Bon à savoir**

- Le fichier d'une réservation contient l'heure, le lieu, le nom de l'espace et si la réservation est confirmée ou annulée. Aucun montant, aucun nom, aucune adresse e-mail. Le fichier du Calendrier dit ce que dit l'écran, noms et montants compris.
- C'est un instantané : si une réservation change plus tard, un fichier déjà enregistré ne change pas.
- Si la réservation a changé entre l'aperçu et **Enregistrer**, rien n'est écrit et l'aperçu s'actualise.
- Votre propriétaire peut désactiver cette fonctionnalité.

**Voir aussi:** [Modifier ou annuler une réservation](#modifier-ou-annuler-une-réservation) · [L'onglet Calendrier](#longlet-calendrier)

<!-- anchor: user.collaborate.overview -->
## Collaborer : membres, demandes, messages et réseau élargi

Dans ce chapitre :
- [L'annuaire des membres](#lannuaire-des-membres) et [la page d'un membre](#la-page-dun-membre)
- [Écrire à un membre](#écrire-à-un-membre)
- [Événements et confirmations](#événements-et-confirmations), [accepter ou refuser](#accepter-ou-refuser-une-demande) et [Ce qui vous attend](#ce-qui-vous-attend)
- [Règles de validation, domaine par domaine](#règles-de-validation-domaine-par-domaine) (administrateurs et propriétaires)
- [Messages](#messages), [nouvelles conversations et groupes](#démarrer-une-conversation-ou-un-groupe), [demandes de message](#demandes-de-message) et [blocage](#bloquer-quelquun)
- [Notifications](#notifications)
- [Découvrir](#découvrir), [votre profil public](#votre-profil-public) et [vos visites en tant qu'invité](#vos-visites-en-tant-quinvité)

<!-- anchor: user.collaborate.directory -->
### L'annuaire des membres

**Public:** Membre · Administrateur·rice · Propriétaire

Vous voulez voir qui fait partie de votre espace, qui est là aujourd'hui et qui va bientôt arriver.

<p><img src="images/user-collaborate-directory.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Membres](https://fdittgen-png.github.io/deskilo/#/directory) depuis le menu (ou depuis la barre du bas si vous avez choisi le style de navigation classique).
2. Lisez chaque carte : photo ou initiales, nom, badge de rôle (**Propriétaire** ou **Administrateur** ; les simples membres n'en ont pas), la ligne de statut de la personne et deux petites pastilles.
3. Lisez les pastilles. La première concerne la réservation : **Sur place** avec la place, **Réservé maintenant**, ou la prochaine réservation (jour, heure, place). La seconde indique **En ligne**, ou quand la personne a été vue pour la dernière fois.
4. Touchez une carte pour ouvrir [la page du membre](#la-page-dun-membre).
5. Tirez la liste vers le bas pour l'actualiser.

**Bon à savoir**

- Seuls les membres actifs sont listés, par ordre alphabétique.
- La liste ne montre aucune adresse e-mail. Les administrateurs et les propriétaires trouvent une personne par son adresse et la lisent sur la page de cette personne. Les membres ne voient aucune adresse : entre membres, le contact reste facultatif.
- Les groupes WhatsApp qui vous sont destinés se trouvent au-dessus de la liste. Un appui ouvre le groupe dans WhatsApp ; le menu de la ligne contient **J'en fais partie** et **Le lien ne fonctionne pas**.
- Si vous dites **J'en fais partie**, votre nom est donné plus tard à celles et ceux qui gèrent les groupes quand le groupe ne vous est plus destiné. DesKilo demande avant de le noter.

**Voir aussi:** [La page d'un membre](#la-page-dun-membre) · [Écrire à un membre](#écrire-à-un-membre)

<!-- anchor: user.collaborate.member-page -->
### La page d'un membre

**Public:** Membre · Administrateur·rice · Propriétaire

Vous voulez savoir si un collègue est là, quand il viendra la prochaine fois et comment le joindre.

<p><img src="images/user-collaborate-member-page.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Touchez une carte dans [Membres](https://fdittgen-png.github.io/deskilo/#/directory).
2. Lisez la carte du haut : photo, rôle, présence et la ligne de statut de la personne. Plus bas, vous voyez depuis combien de temps elle est membre.
3. Lisez **En ce moment** : si la personne est pointée, détient une réservation à cette minute, ou quand a lieu sa prochaine réservation. Touchez une réservation pour l'ouvrir.
4. Utilisez les boutons : **Messages**, **Discuter sur WhatsApp** et, pour les administrateurs, **E-mail**.

**Bon à savoir**

- **Contact** n'affiche un numéro WhatsApp que si la personne a choisi de le partager.
- Là où vous avez le droit de les voir, les chiffres financiers (factures ouvertes, paiements, mois en cours) figurent sur la même page. Vous voyez toujours les vôtres ; ceux d'une autre personne, seulement avec le droit de consulter les finances.
- Les administrateurs et les propriétaires ont aussi une zone **Gérer** avec **Adhésion**, **Règles de réservation**, **Facturation** et **Badges et accès**, chaque ligne montrant sa valeur actuelle.

**Voir aussi:** [Écrire à un membre](#écrire-à-un-membre) · [Les actions du membre](#les-actions-sur-le-membre)

<!-- anchor: user.collaborate.contact -->
### Écrire à un membre

**Public:** Membre · Administrateur·rice · Propriétaire

Vous voulez poser une question à un collègue sans quitter l'espace.

<p><img src="images/user-collaborate-contact.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Membres](https://fdittgen-png.github.io/deskilo/#/directory), touchez une carte pour ouvrir la page du membre, puis touchez **Messages**.
2. Saisissez votre texte dans le champ **Votre message**.
3. Touchez **Envoyer**.

**Bon à savoir**

- Les messages se lisent du plus ancien au plus récent, sous des séparateurs de jour. Une coche sous votre message signifie qu'il a été remis ; une double coche bleue signifie qu'il a été lu.
- Touchez **…** à côté d'une bulle pour les actions sur le message (réagir avec un emoji, mettre en favori, copier, modifier dans les 15 minutes, transférer, supprimer). Le bouton trombone joint une réservation ou un espace ; l'autre personne voit un lien qui l'ouvre.
- Cela nécessite la fonctionnalité **Notifications entre membres** de votre espace.

**Voir aussi:** [Messages](#messages)

<!-- anchor: user.collaborate.events -->
### Événements et confirmations

**Public:** Membre · Administrateur·rice · Propriétaire

Vous voulez voir ce qui s'est passé dans l'espace, et ce qui attend une réponse.

<p><img src="images/user-collaborate-events.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Touchez **Événements** dans la barre du haut (l'icône de plateau avec un nombre), ou ouvrez [Événements](https://fdittgen-png.github.io/deskilo/#/events) depuis le menu. La page s'ouvre sur **Alertes**.
2. Lisez **À décider** en haut : les demandes qui ont besoin de vous. Ce qui attend quelqu'un d'autre est replié sous **En attente d'autres personnes** ; touchez-le pour voir qui.
3. Lisez le fil en dessous. Chaque ligne dit ce qui s'est passé ; un sablier signifie en attente, une coche verte signifie confirmé. Les lignes d'argent indiquent qui les a validées et quand.
4. Touchez **Filtrer** et réduisez le fil avec les pastilles : **Tous**, **Messages**, **Réservation**, **Check-ins**, **Finances**, **Membres**, puis **Non lus** ou **Lus**.
5. Touchez **Type**, **Date** ou **Membre** à côté de **Regrouper par** pour replier le fil en groupes ; touchez le symbole de groupe pour revenir à la liste à plat.

**Bon à savoir**

- Un événement est créé chaque fois que quelque chose est réservé, modifié ou annulé, qu'un paiement ou une dépense est enregistré, que des demi-journées supplémentaires ou une suppression sont demandées, qu'un rôle change ou que quelqu'un rejoint l'espace.
- Les membres voient leurs propres événements ; les administrateurs et les propriétaires voient ceux de tout le monde.
- Votre filtre est mémorisé. Le bouton Filtrer dit combien de pastilles sont actives. Le nombre sur le bouton Événements est ce que vous avez à décider plus ce qui est nouveau ; la page affiche le même nombre.
- **Ouvrir ma messagerie**, à côté du filtre, vous mène à vos [conversations](#messages).

**Voir aussi:** [Accepter ou refuser une demande](#accepter-ou-refuser-une-demande) · [Règles de validation](#règles-de-validation-domaine-par-domaine)

<!-- anchor: user.collaborate.accept -->
### Accepter ou refuser une demande

**Public:** Membre · Administrateur·rice · Propriétaire

Quelqu'un vous a demandé de confirmer quelque chose, et vous voulez répondre.

<p><img src="images/user-collaborate-accept.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Événements](https://fdittgen-png.github.io/deskilo/#/events).
2. Trouvez la demande sous **À décider**.
3. Touchez **Accepter**. Ou touchez la croix rouge, écrivez un **Motif (facultatif)** et touchez **Refuser**.

**Bon à savoir**

- **Le motif d'un refus** peut être donné pour chaque type de demande, et rester vide. La personne qui a demandé le lit avec sa demande, comme toutes les autres personnes qui peuvent voir cette demande.
- Quand un administrateur fait quelque chose pour vous (réserve une place, enregistre votre paiement), cela reste en attente jusqu'à ce que vous confirmiez. Ce que vous faites pour vous-même n'a jamais besoin de votre propre confirmation.
- Personne ne confirme sa propre demande : elle attend une autre personne, ou l'exception prévue par la règle. La seule autre exception : un propriétaire qui est la seule personne à pouvoir décider en décide ([règles de validation](#règles-de-validation-domaine-par-domaine)).
- Votre propre demande en attente indique ce qui a été proposé et **En attente de :** avec les noms. Si **Retirer** s'affiche, vous pouvez la reprendre tant qu'elle n'est pas décidée : rien ne change, et plus personne n'est sollicité. Une réservation ou une dépense se reprend là où vous l'avez faite ; annuler une réservation retire aussi sa demande.
- Si vous êtes le propriétaire et que personne d'autre ne peut décider, la demande propose **Décider vous-même**, et la liste de ce qui vous attend la montre. La décision est enregistrée comme prise seul. Une personne invitée qui n'a pas encore rejoint l'espace, un membre en pause et un membre sans compte de connexion ne comptent pas. Dès qu'une deuxième personne peut décider, votre prochaine demande l'attend.
- Sur un côté test qui n'a jamais été réel, le propriétaire décide sa propre demande même si une autre personne le pouvait : voir [À quoi sert un espace de test](#à-quoi-sert-un-espace-de-test).
- Une réservation, un paiement, un service ou la suppression d'un relevé d'utilisation que vous saisissez pour une personne qui a un compte attend cette personne, même si elle est en pause ou partie. La demande le dit, et vous pouvez la reprendre.
- Après sept jours sans réponse, un acte qui crée ou modifie quelque chose (un administrateur qui réserve pour vous, par exemple) est confirmé automatiquement ; une suppression, un débit ou le temps d'un membre sur un projet expire à la place.
- Une ligne peut afficher un avancement comme « 1/2 validations » lorsque la règle en demande plusieurs.

**Voir aussi:** [Événements et confirmations](#événements-et-confirmations) · [Validations requises](#validations-requises)

<!-- anchor: user.collaborate.attention -->
### Ce qui vous attend

**Public:** Membre · Administrateur·rice · Propriétaire

Vous voulez un seul endroit qui répond : quelque chose a-t-il besoin de moi aujourd'hui ?

**Étapes**

1. Ouvrez [Ce qui vous attend](https://fdittgen-png.github.io/deskilo/#/attention) depuis le menu. Sur la vue d'ensemble, **À traiter** montre les cinq premières lignes et dit combien de tâches cela fait (« 5 tâches affichées sur 6 ») ; « Voir les 6 » ouvre la liste entière.
2. Lisez le résumé en haut (« 3 choses vous attendent »), puis les lignes sous leurs titres : **L’argent qui sort**, **Une personne qui attend**, **Le travail qui attend**, **Un mois qui se clôt**, **Une configuration qui ne fait pas ce qu’elle dit** et, en dernier, **Pour vous**. Chaque titre indique combien de lignes il compte. Les retards les plus coûteux viennent d'abord, et sous un titre ce qui est en retard ou attend depuis le plus longtemps vient en premier.
3. Touchez une ligne pour la traiter : elle ouvre l'écran où le travail se fait.

**Bon à savoir**

- Cet écran n'existe que lorsque votre espace a activé la fonctionnalité **Ce qui vous attend** ; sans elle, l'adresse ramène à la page d'accueil, et la vue d'ensemble montre ses premières lignes sans le bouton « Voir les … ».
- Une ligne représente un type de travail : « Admettre 2 personnes qui demandent à rejoindre » est une ligne pour deux personnes, tandis que chaque demande à confirmer est une ligne à part. Quand rien n'attend, l'écran indique **Rien ne vous attend**.
- Vous ne voyez que le travail que vous pouvez faire : une ligne demande que sa fonctionnalité soit activée et la permission de l'écran qu'elle ouvre. Outre les demandes à confirmer et les personnes qui demandent à rejoindre, la liste rassemble l'argent (documents d'achat à décider, places de cours à régler, mouvements bancaires à rapprocher, déclarations de TVA à déposer, rapports de règlement et factures électroniques fournisseur à examiner, le « À faire » de la facturation), le stock (articles à leur seuil de commande, inventaires à approuver ou à faire, transferts à recevoir) et les personnes (demandes sur les données personnelles, liaisons demandées par d'autres entreprises).
- **Pour vous** rassemble votre propre travail dans cette entreprise, après tout ce que l'entreprise attend : une place de cours qui vous est proposée, à prendre avant la fin de l'offre (elle ouvre les cours) ; une de vos réservations restée sans réponse (elle ouvre la page de réservation, qui interroge à nouveau le serveur) ; vos documents de cette entreprise encore à payer, celui qui est dû le premier décidant de la place de la ligne (elle ouvre vos finances pour cette entreprise) ; les demandes de message à accepter ou ignorer (elles ouvrent vos messages) ; et votre accès aux assistants qui prend bientôt fin. Un membre sans aucune autre permission ne voit que cette section.
- Quand une partie de la liste n'a pas pu être lue, une ligne au-dessus des titres le dit (« 1 partie n’a pas pu être lue : il peut manquer quelque chose ») ; touchez la ligne de cette partie pour la relire. Le reste de la liste s'affiche quand même.
- Il liste aussi la configuration inachevée : « À configurer : … » pour chaque domaine obligatoire de la liste de mise en place qui n'est pas prêt (seulement pour qui configure l'espace), et « … fonctionnalités activées attendent « … » » quand une fonctionnalité désactivée en retient d'autres. Un appui ouvre l'écran où cela se règle, ou **Fonctionnalités**.

**Voir aussi:** [Événements et confirmations](#événements-et-confirmations)

<!-- anchor: user.validation.overview -->
### Règles de validation, domaine par domaine

**Public:** Propriétaire

Vous décidez, pour chaque type d'acte, si une personne doit d'abord le confirmer, et laquelle.

<p><img src="images/user-validation-overview.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Règles de validation](https://fdittgen-png.github.io/deskilo/#/validation) (elles se trouvent aussi dans Réglages).
2. Lisez les trois groupes : **Finances**, **Réservations** et **Personnes et rôles**. Chacun indique ce qui reste inchangé tant que l'acte n'est pas accepté.
3. Lisez une carte de gauche à droite : quelqu'un demande, les personnes qui peuvent valider, puis c'est appliqué. Une carte indique **Hérite de la règle par défaut** ou **Personnalisée**.
4. Touchez une carte pour modifier sa règle. Touchez **Règle par défaut** pour changer ce dont toutes les autres cartes héritent.

**Bon à savoir**

- Une règle couvre des actes comme les paiements, les dépenses, les services, les demi-journées supplémentaires, les suppressions de réservation, les réservations, les pointages tardifs à un cours, les remplaçants pour une séance, les changements de rôle, les nouveaux membres, les factures, les remboursements et les changements d'abonnement.
- Chaque décision est un événement : qui a décidé, quand, et sur quoi. Rien n'est validé en silence.
- La bannière du haut s'applique à toutes les règles : **Personne ne valide le sien**. Un propriétaire qui est la seule personne à pouvoir décider le fait, et c'est enregistré.
- Chaque carte indique qui peut décider maintenant : **Peuvent décider maintenant :** avec les noms, ou **Vous seul : vous décidez des vôtres**. Une règle qui demande plus de personnes que vous n'en avez reste telle que vous l'avez écrite, et sa carte le dit, par exemple « 2 approbations, mais seule 1 personne peut approuver ».
- Vous avez besoin de la permission de configurer les règles de validation ; les propriétaires l'ont toujours.

**Voir aussi:** [Validations requises](#validations-requises) · [La matrice des rôles](#la-matrice-des-rôles)

<!-- anchor: user.validation.required-count -->
### Validations requises

**Public:** Propriétaire

Vous choisissez combien de personnes doivent confirmer avant que l'acte soit appliqué.

<p><img src="images/user-validation-required-count.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Touchez une carte dans [Règles de validation](https://fdittgen-png.github.io/deskilo/#/validation).
2. Touchez le plus ou le moins à côté de **Validations requises**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Une est le cas habituel ; deux est courant pour l'argent.
- Si vous demandez plus de validations qu'il n'y a de personnes pouvant les donner, la feuille avertit **Pas assez de validateurs éligibles** et n'enregistre pas : une règle que personne ne peut satisfaire bloquerait l'acte pour toujours.

**Voir aussi:** [Qui peut valider](#qui-peut-valider)

<!-- anchor: user.validation.who-may -->
### Qui peut valider

**Public:** Propriétaire

Vous choisissez quelles personnes ont le droit de donner la confirmation.

<p><img src="images/user-validation-who-may.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Touchez une carte dans [Règles de validation](https://fdittgen-png.github.io/deskilo/#/validation).
2. Sous **Qui valide**, choisissez **Les admins**, **Personnes désignées** ou **Tous les membres**.
3. Pour **Les admins**, laissez **Les admins peuvent valider** activé et choisissez **Tous les admins** ou touchez les noms d'administrateurs précis. Désactivez-le et seuls les propriétaires valident.
4. Pour **Personnes désignées**, choisissez exactement les personnes voulues.
5. Touchez **Enregistrer**.

**Bon à savoir**

- Le propriétaire peut toujours valider.
- Une liste nommée est un choix délibéré : quelqu'un qui devient administrateur plus tard n'y est pas ajouté.
- Le choix de la portée apparaît lorsque votre espace a activé la fonctionnalité des portées de validation ; sinon, une règle fonctionne avec les administrateurs.

**Voir aussi:** [Un propriétaire est requis](#un-propriétaire-est-requis)

<!-- anchor: user.validation.owner-required -->
### Un propriétaire est requis

**Public:** Propriétaire

Pour certains actes, l'approbation d'un administrateur ne suffit pas.

<p><img src="images/user-validation-owner-required.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Touchez une carte dans [Règles de validation](https://fdittgen-png.github.io/deskilo/#/validation).
2. Activez **Le propriétaire doit toujours valider**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Au moins l'une des confirmations vient alors d'un propriétaire, quel que soit le nombre requis. La carte affiche « et le propriétaire, toujours ».

**Voir aussi:** [Validations requises](#validations-requises) · [Un propriétaire peut confirmer sa propre demande](#un-propriétaire-peut-confirmer-sa-propre-demande)

<!-- anchor: user.validation.owner-self -->
### Un propriétaire peut confirmer sa propre demande

**Public:** Propriétaire

D'autres pourraient décider, et vous voulez tout de même, en tant que propriétaire, régler vos propres demandes. Si vous êtes seul dans votre espace, aucun interrupteur n'est nécessaire : la demande propose **Décider vous-même**.

<p><img src="images/user-validation-owner-self.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Touchez une carte dans [Règles de validation](https://fdittgen-png.github.io/deskilo/#/validation).
2. Activez **Le propriétaire peut valider le sien**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Désactivé, la demande d'un propriétaire attend quelqu'un d'autre, sauf si personne d'autre ne peut en décider et que la règle demande une seule personne : le propriétaire en décide alors, et c'est enregistré. Activé, le propriétaire la règle lui-même, même quand quelqu'un d'autre le pourrait.
- C'est la seule exception du propriétaire : un administrateur ne valide jamais son propre acte.
- L'interrupteur apparaît lorsque votre espace a activé la fonctionnalité de chaîne de validation.

**Voir aussi:** [Valider automatiquement la demande d'un propriétaire](#valider-automatiquement-la-demande-dun-propriétaire)

<!-- anchor: user.validation.sequential -->
### L'une après l'autre

**Public:** Propriétaire

Vous voulez que les confirmations soient recueillies dans l'ordre, pour que la deuxième personne voie la décision de la première.

<p><img src="images/user-validation-sequential.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Touchez une carte dans [Règles de validation](https://fdittgen-png.github.io/deskilo/#/validation).
2. Activez **L'une après l'autre**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- La validation suivante est demandée une fois la précédente passée, et le suivi des validations numérote chaque étape.
- C'est plus lent ; utilisez-le quand l'ordre compte.
- Sur les règles d'argent, vous pouvez aussi définir **Seulement au-delà de ce montant** : les montants plus petits s'appliquent directement. Le montant est dans la devise de votre espace, avec ses décimales. Un texte qui n'est pas un montant n'est pas enregistré.

**Voir aussi:** [Validations requises](#validations-requises)

<!-- anchor: user.validation.auto-validate-owner -->
### Valider automatiquement la demande d'un propriétaire

**Public:** Propriétaire

Vous ne voulez pas d'une alerte pour une question déjà réglée.

<p><img src="images/user-validation-auto-validate-owner.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans [Règles de validation](https://fdittgen-png.github.io/deskilo/#/validation), touchez la carte **Suppression de réservation**.
2. Activez **Les propriétaires suppriment sans validation**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- La demande de suppression d'un propriétaire se règle alors d'elle-même et reste marquée **Validé automatiquement** dans le fil, de sorte que la trace est continue.
- Cet interrupteur n'existe que sur la règle **Suppression de réservation**, et il est désactivé par défaut.

**Voir aussi:** [Valider automatiquement la demande d'un administrateur](#valider-automatiquement-la-demande-dun-administrateur)

<!-- anchor: user.validation.auto-validate-admin -->
### Valider automatiquement la demande d'un administrateur

**Public:** Propriétaire

Vous voulez que les administrateurs suppriment leurs propres réservations sans attendre.

<p><img src="images/user-validation-auto-validate-admin.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans [Règles de validation](https://fdittgen-png.github.io/deskilo/#/validation), touchez la carte **Suppression de réservation**.
2. Activez **Les admins suppriment sans validation**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Il est indépendant de l'interrupteur du propriétaire : chaque propriétaire est aussi administrateur, donc un seul interrupteur ne pourrait pas dire « propriétaires oui, administrateurs non ».
- Désactivé par défaut, et uniquement pour les suppressions de réservation.

**Voir aussi:** [Valider automatiquement la demande d'un propriétaire](#valider-automatiquement-la-demande-dun-propriétaire)

<!-- anchor: user.collaborate.messages -->
### Messages

**Public:** Tout le monde

Vous voulez toutes vos conversations dans une seule liste, quelle que soit l'entreprise ou le serveur dont elles dépendent.

<p><img src="images/user-collaborate-messages.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Messages](https://fdittgen-png.github.io/deskilo/#/me/messages) dans Moi.
2. Lisez chaque ligne : avec qui vous échangez, où se tient la conversation (une entreprise dans sa couleur, « De personne à personne » ou « Groupe »), le dernier message et le nombre de non lus. Ce que vous avez épinglé vient en premier, puis **Aujourd'hui**, **Hier** et **Plus tôt**.
3. Affinez la liste avec **Tous**, **Non lus** ou **Archivés**, avec une seule entreprise, ou avec **De personne à personne**. Saisissez quelques lettres dans **Rechercher** pour trouver une conversation ou les mots d'un message.
4. Maintenez une ligne appuyée, ou cliquez dessus avec le bouton droit de la souris, pour **Épingler en haut**, **Couper les notifications**, **Marquer comme non lu** ou **Archiver**.
5. Touchez une ligne pour ouvrir la conversation. Sur un grand écran, elle s'ouvre à côté de la liste. Maintenez un message appuyé pour le **Mettre en favori**, le **Transférer** ou le copier, et pour **Modifier** ou supprimer les vôtres.

**Bon à savoir**

- **Favoris**, dans le menu à trois points en haut, réunit les messages que vous avez mis en favori.
- Les conversations de vos autres serveurs connectés apparaissent dans la même liste, avec le serveur nommé.
- Seules les personnes d'une conversation peuvent l'ouvrir ; les propriétaires et les administrateurs d'une entreprise ne peuvent pas la lire. Les messages ne sont pas chiffrés de bout en bout : la personne qui fait tourner le serveur où vit une conversation peut techniquement y accéder. Voir [Vos données, vos droits](#vos-données-vos-droits).
- Un message que vous avez écrit affiche une coche lorsqu'il est remis et une double coche en couleur une fois lu. Une conversation archivée garde son historique. Une conversation en sourdine reste silencieuse mais est toujours comptée.
- Depuis l'espace, **Ouvrir ma messagerie** (dans Alertes) mène ici.
- Dans une conversation à deux, **Continuer sur WhatsApp** ouvre WhatsApp avec le numéro de l'autre personne, si elle vous le laisse voir. Vous lisez et modifiez le texte avant. DesKilo ne sait pas ce que vous y écrivez.
- Une conversation de groupe liée à un groupe WhatsApp montre **Continuer sur WhatsApp** aux personnes à qui ce groupe s'adresse. Vous modifiez le texte, le copiez et le collez dans le groupe. Les derniers messages ne partent avec lui que si vous activez **Emporter les derniers messages**. Qui administre la conversation choisit le groupe dans ses détails, sous **Groupe WhatsApp**.
- De retour dans DesKilo, vous pouvez noter que vous avez continué là-bas, ou écrire ce qui a été convenu. Sans votre réponse, rien n'est écrit.
- Si vous ne voyez pas de numéro, vous pouvez le demander une fois par semaine et partager en même temps le vôtre avec cette seule personne. **Votre numéro est partagé**, dans la conversation, permet de le reprendre.

**Voir aussi:** [Écrire à un membre](#écrire-à-un-membre) · [Démarrer une conversation ou un groupe](#démarrer-une-conversation-ou-un-groupe)

<!-- anchor: user.collaborate.messages-new -->
### Démarrer une conversation ou un groupe

**Public:** Tout le monde

Vous voulez écrire à quelqu'un de nouveau, ou à plusieurs personnes à la fois.

<p><img src="images/user-collaborate-messages-new.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Dans [Messages](https://fdittgen-png.github.io/deskilo/#/me/messages), touchez **Nouvelle conversation**.
2. Saisissez un nom : des personnes apparaissent dès la première lettre.
3. Touchez la personne ; la conversation s'ouvre.
4. Pour un groupe, choisissez **Nouveau groupe** dans le menu à trois points en haut, donnez-lui un **Nom du groupe**, ajoutez des personnes avec **Ajouter des personnes** et touchez **Créer le groupe**.

<p><img src="images/user-collaborate-messages-group.fr.bee5c9eb1.jpg" width="280"></p>

**Bon à savoir**

- Vous trouvez les personnes qui ont choisi d'être joignables : chacune décide sous **Qui peut m’écrire ?**.
- Dans un groupe, touchez son nom pour voir les membres ; un administrateur peut ajouter ou retirer des personnes, le renommer ou n'autoriser que les administrateurs à écrire (**Seuls les admins peuvent écrire**). Chacun peut **Quitter le groupe**.
- Un long message est limité à 4 000 caractères.
- Un espace n'est listé qu'une fois. Si vous ne partagez que son côté test, son nom porte la marque **Test**, comme chaque conversation qui s'y tient.
- La personne qui gère les membres lit aussi combien de personnes de l'espace n'ont pas de compte : elles ne reçoivent aucun message. **Les inviter** en donne la liste, **Écrire un e-mail** ouvre votre propre messagerie avec leurs adresses en copie cachée.

**Voir aussi:** [Demandes de message](#demandes-de-message)

<!-- anchor: user.collaborate.message-requests -->
### Demandes de message

**Public:** Tout le monde

Quelqu'un dont vous n'aviez pas choisi de recevoir des nouvelles vous a écrit, et vous décidez de la suite.

**Étapes**

1. Ouvrez [Messages](https://fdittgen-png.github.io/deskilo/#/me/messages). **Demandes de message** figure au-dessus de vos conversations lorsqu'il y en a une.
2. Lisez le premier message.
3. Touchez **Accepter** pour en faire une conversation, **Ignorer** pour la masquer, ou **Bloquer** pour mettre fin à tout contact.

**Bon à savoir**

- La page le dit clairement : ces personnes ne font pas partie de celles par qui vous avez choisi d'être joignable, et elles ne sont pas informées de votre décision.
- Qui peut vous écrire en premier se règle dans [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account), sous **Qui peut m’écrire ?**.

**Voir aussi:** [Bloquer quelqu'un](#bloquer-quelquun) · [Qui peut voir mes données](#confidentialité--qui-peut-voir-mes-données)

<!-- anchor: user.collaborate.block -->
### Bloquer quelqu'un

**Public:** Tout le monde

Vous voulez qu'une personne cesse de vous voir et de vous écrire.

<p><img src="images/user-collaborate-me-privacy--blocked.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Touchez **Bloquer** sur une demande de message, ou **Bloquer cette personne** dans une conversation.
2. Confirmez.
3. Pour annuler, ouvrez [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account), allez à **Personnes bloquées** et touchez **Débloquer** à côté du nom.

**Bon à savoir**

- Un blocage fonctionne dans les deux sens : ni l'un ni l'autre ne se voit ni ne se joint.
- La personne n'est pas informée.

**Voir aussi:** [Demandes de message](#demandes-de-message)

<!-- anchor: user.collaborate.notifications -->
### Notifications

**Public:** Tout le monde

Vous voulez savoir ce qui vous alerte, et couper les alertes sur cet appareil si vous préférez.

<p><img src="images/user-collaborate-notifications.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Confidentialité et données](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Utilisez l'interrupteur **Notifications push sur cet appareil** pour activer ou désactiver les notifications push.
3. Pour faire taire une seule conversation, maintenez-la appuyée dans [Messages](https://fdittgen-png.github.io/deskilo/#/me/messages) et choisissez **Couper les notifications**.

**Bon à savoir**

- Vous êtes alerté des demandes qui attendent votre confirmation et des messages : dans le fil et sur la cloche, par push si votre installation a configuré le push et, dans l'application installée (pas dans le navigateur), par un rappel sur votre appareil 15 minutes avant une réservation pour laquelle vous ne vous êtes pas encore enregistré.
- DesKilo n'envoie aucun e-mail de lui-même : les seuls e-mails sont ceux de votre compte (confirmation d'inscription, réinitialisation du mot de passe).
- La cloche et l'icône de l'application affichent le même nombre : vos confirmations en attente, les nouveautés que vous n'avez pas encore ouvertes et les messages non lus adressés à tout l'espace. Les messages directs sont comptés dans [Messages](https://fdittgen-png.github.io/deskilo/#/me/messages).
- Désactivé, l'application continue de fonctionner ; rien n'est envoyé à cet appareil. Il n'y a pas d'interrupteurs séparés par catégorie. Si votre système bloque les notifications de l'application, autorisez-les dans les réglages du système. Un navigateur qui a reçu un non ne pose plus la question : autorisez-les dans les réglages de la page, à côté de son adresse.

**Voir aussi:** [Événements et confirmations](#événements-et-confirmations) · [Vos données, vos droits](#vos-données-vos-droits)

<!-- anchor: user.collaborate.discover -->
### Découvrir

**Public:** Tout le monde

Vous voulez trouver des entreprises qui se publient, et écrire à leurs hôtes.

<p><img src="images/user-collaborate-discover.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Découvrir](https://fdittgen-png.github.io/deskilo/#/me/discover) dans Moi.
2. Saisissez une ville, un service ou un nom dans le champ de recherche en haut, ou choisissez un type d'entreprise sur la ligne en dessous.
3. Passez de la **Liste** à la **Carte** et inversement. Sur la carte, touchez une épingle ou faites défiler les fiches pour aller d'un lieu à l'autre.
4. Touchez un lieu pour lire sa page publique : description, adresse, contacts, site web, plan public. Sur un grand écran, elle s'ouvre à côté de la liste.
5. Utilisez **Envoyer un message**, le bouton de discussion à côté d'un hôte, **Demander à rejoindre** ou **Entrer**, selon ce que l'entreprise propose. Le signet garde un lieu pour plus tard : **Enregistrés** n'affiche que ces lieux-là.

**Bon à savoir**

- Seules les entreprises dont le propriétaire a choisi **Visible dans l’annuaire public** apparaissent. Si aucune ne correspond, la page le dit et propose de revenir en arrière.
- Écrire à quelqu'un ou demander à rejoindre vous connecte d'abord au serveur de cette entreprise, et vous demande votre accord avant que quoi que ce soit soit envoyé.
- Vos messages avec des personnes d'autres serveurs apparaissent dans [Messages](#messages) ; gérez ces serveurs sous **Serveurs connectés** dans [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account).
- Les propriétaires publient leur page depuis leurs réglages.
- Une entreprise de test porte la marque **Test** : rien n'y est réservé ni facturé pour de vrai. Une entreprise publiée avec son côté de test apparaît une seule fois, comme la vraie.

**Voir aussi:** [Trouver un espace](#trouver-un-espace) · [Démarrer une conversation ou un groupe](#démarrer-une-conversation-ou-un-groupe)

<!-- anchor: user.collaborate.availability-search -->
### Recherche de disponibilités

**Public:** Tout le monde

Vous voulez savoir lesquelles des entreprises listées dans Découvrir ont un poste, une salle, une place de parking ou un bureau libre pour vous, et comparer leurs prix.

**Étapes**

1. Cherchez dans [Découvrir](https://fdittgen-png.github.io/deskilo/#/me/discover) les entreprises à interroger.
2. Touchez les trois points en haut et choisissez **Rechercher des disponibilités chez ces entreprises**.
3. Choisissez **Quoi**, **Pour combien de personnes** et les dates (demain si vous ne les changez pas), puis touchez **Rechercher**. Touchez **Arrêter** pour ne garder que ce qui est déjà revenu.
4. Lisez la réponse de chaque entreprise sous son nom : **Disponible**, **Disponible, prix catalogue**, **Pas de place à ces dates**, **Ne répond pas à cette recherche**, **N’a pas répondu** ou **Réponse expirée : recherchez à nouveau**.
5. Touchez **Ouvrir** à côté d’une offre pour lire la page de l’entreprise et y réserver. Les réponses restent ouvertes derrière cette page.

**Bon à savoir**

- Chaque entreprise répond pour elle-même. Une recherche ne réserve rien : l’entreprise confirme ses horaires, ses règles et son accord quand vous réservez.
- Les prix ne sont côte à côte que pour la même chose : la même unité, ce qui est proposé, pour combien, qui peut en profiter, le même traitement de la taxe et les frais. **Le moins cher** désigne le plus bas prix devisé encore valable ; une offre qui ne peut être comparée dit pourquoi.
- Quand une entreprise ne répond pas, la page dit que la recherche est incomplète. Ce n’est jamais la même chose que « pas de place ».
- L’installation décide si cette recherche est proposée.

<!-- anchor: user.collaborate.public-profile -->
### Votre profil public

**Public:** Tout le monde

Vous voulez que des personnes extérieures à vos espaces puissent lire quelques mots sur vous.

<p><img src="images/user-collaborate-me-privacy--public-profile.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account) et allez à **Qui me voit**.
2. Activez **Profil public** et confirmez **Publier**.
3. Touchez **Copier le lien** et partagez-le.
4. Désactivez-le à tout moment pour le retirer.

**Bon à savoir**

- Toute personne qui a le lien, connectée ou non, lit votre nom. Votre métier et votre présentation n'y figurent que tant que **Métier et présentation** est montré à **Toute personne connectée**. Les coordonnées, la présence et les espaces restent privés.
- Le lien vers un profil retiré ou inconnu indique **Ce profil n'est pas public.**
- **Comment les autres me voient** donne un aperçu de ce que voit chaque public.

**Voir aussi:** [Qui peut voir mes données](#confidentialité--qui-peut-voir-mes-données)

<!-- anchor: user.collaborate.guest-visits -->
### Vos visites en tant qu'invité

**Public:** Tout le monde

Vous avez demandé à visiter un espace sans en devenir membre, et vous voulez suivre la demande.

**Étapes**

1. Ouvrez [Mes lieux](https://fdittgen-png.github.io/deskilo/#/me/spaces) et allez à **Mes visites**. Avec **Demandes et visites**, elles s'affichent sans les lieux.
2. Lisez chaque visite : l'entreprise, le jour et les heures, et où elle en est (**Demandée**, **Confirmée**, **Refusée**, **Annulée** ou **Expirée**).
3. Pour retirer une visite encore à venir, touchez-la, choisissez **Annuler cette visite** et confirmez.

**Bon à savoir**

- Une visite n'est pas une adhésion : elle ne donne ni rôle ni abonnement.
- La liste n'apparaît que si vous avez des visites, et seulement là où l'espace a activé la fonctionnalité **Visites d'invités**.

**Voir aussi:** [Découvrir](#découvrir)

<!-- anchor: user.settings.overview -->
## Réglages et profil, et vos données

Tout ce qui est personnel dans DesKilo se trouve à deux endroits : **Moi**, qui est à vous dans chaque espace, et **Réglages**, où un espace donné conserve ce qui est propre à votre adhésion. Ce qui est à vous tient sur une seule page de Moi, [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account), qui s'ouvre depuis votre photo. Ce chapitre parcourt les deux, puis vos droits en matière de confidentialité et la possibilité de faire tourner votre propre serveur.

Dans ce chapitre :
- [Comment les Réglages sont organisés](#comment-les-réglages-sont-organisés) et [l'interrupteur propre à un espace](#choisir-un-réglage-uniquement-pour-cet-espace)
- Votre compte : [photo](#votre-compte-et-votre-photo), [informations personnelles](#informations-personnelles), [adresse](#votre-adresse), [numéro de TVA](#votre-numéro-de-tva), [conditions de paiement](#vos-conditions-de-paiement), [WhatsApp](#votre-numéro-whatsapp), [statut](#votre-ligne-de-statut), [période de réservation par défaut](#période-de-réservation-par-défaut)
- Votre badge : [le badge](#votre-badge) et [son code](#le-code-de-votre-badge)
- L'aspect et la lecture de l'application : [langue](#langue-de-lapplication), [thème](#thème), [navigation](#style-de-navigation), [nombres et dates](#nombres-et-dates), [horloge](#horloge), [fuseau horaire](#afficher-les-heures-dans-mon-fuseau), [astuces](#rétablir-les-astuces), [caméra avant](#caméra-avant-pour-scanner), [comptes liés](#comptes-liés)
- Confidentialité et vos données : [qui peut voir mes données](#confidentialité--qui-peut-voir-mes-données), [qui me voit](#choisir-qui-me-voit), [profil public](#publier-un-profil-public), [export](#exporter-mes-données), [effacement](#effacer-mes-données), [demandes d'exercice de droits](#demandes-dexercice-de-droits), [notifications push](#notifications-push-sur-cet-appareil), [rapports d'erreur](#envoyer-les-rapports-derreur), [vos droits](#vos-données-vos-droits)
- [Votre propre serveur](#votre-propre-serveur)

<!-- anchor: user.settings.organisation -->
### Comment les Réglages sont organisés

**Public:** Tout le monde

Vous voulez savoir où se trouve un réglage avant de le chercher partout.

<p><img src="images/user-settings-overview.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Réglages](https://fdittgen-png.github.io/deskilo/#/settings). Si votre espace l'appelle **Mon compte**, c'est le même écran.
2. Restez sur **Mes réglages** pour tout ce qui vous concerne. Les propriétaires et les administrateurs voient aussi **Gérer l’espace**, qui contient la configuration de l'espace ; les membres qui n'administrent rien ne voient pas de second onglet.
3. Sur un téléphone, utilisez les trois raccourcis sous les onglets pour sauter directement : **Mon compte**, **Mon adhésion**, **Avancé**. Sur un ordinateur, chaque section est une carte de la page, côte à côte : son nom, une ligne sur votre situation (votre nom, votre rôle) et ses entrées.
4. Ouvrez **Retour à Moi** pour revenir à votre page Moi.

**Bon à savoir**

- **Mon compte** est une courte carte : elle renvoie vers Moi, où se trouvent votre photo, votre langue, votre thème et vos connexions, pour tous les espaces.
- **Mon adhésion** concerne uniquement cet espace : ce que vous pouvez y faire, votre badge et votre code, votre statut, votre période de réservation par défaut, vos conditions de paiement et les documents.
- **Avancé** démarre replié. Il concerne cet appareil : le serveur, les notifications push, la caméra avant.
- Sous les sections, vous trouvez aussi **Aide**, la version de l'application, la politique de confidentialité et **Se déconnecter**.

**Voir aussi:** [L'interrupteur propre à un espace](#choisir-un-réglage-uniquement-pour-cet-espace) · [Votre propre serveur](#votre-propre-serveur)

<!-- anchor: user.settings.scope -->
### Choisir un réglage uniquement pour cet espace

**Public:** Tout le monde

Vous voulez l'anglais dans un espace et le français dans les autres, ou un thème sombre dans un seul d'entre eux.

<p><img src="images/user-settings-scope.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Réglages](https://fdittgen-png.github.io/deskilo/#/settings) et regardez **Mon compte**.
2. Activez **Uniquement pour cet espace**. Les lignes de langue, de thème et de formats régionaux apparaissent juste là.
3. Modifiez ce que vous voulez. Cela ne s'applique qu'à cet espace.
4. Pour annuler, touchez **Utiliser mes valeurs par défaut**.

**Bon à savoir**

- Interrupteur désactivé, vous modifiez vos valeurs par défaut, celles qui s'appliquent partout.
- Un réglage que vous avez modifié uniquement pour cet espace est listé sous **Dans cet espace** dans la carte.
- L'interrupteur couvre la langue, l'apparence et les formats régionaux, rien d'autre.

**Voir aussi:** [Langue de l'application](#langue-de-lapplication) · [Thème](#thème) · [Nombres et dates](#nombres-et-dates)

<!-- anchor: user.profile.settings.photo -->
### Votre compte et votre photo

**Public:** Tout le monde

Vous voulez que l'on vous reconnaisse dans l'annuaire, sur le plan et dans les messages.

<p><img src="images/user-profile-settings-photo.fr.bee5c9eb1.jpg" width="280"></p>
<p><img src="images/user-profile-settings-photo-sheet.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account) dans Moi. La page a cinq parties : **Profil**, **Qui me voit**, **Préférences**, **Connexions** et **Aide**. La ligne en haut mène à chacune.
2. Touchez **Photo**.
3. Choisissez **Choisir une photo** et sélectionnez une image, ou choisissez **Supprimer la photo**.

**Bon à savoir**

- La ligne indique **Toucher pour ajouter une photo** tant que vous n'en avez pas, puis **Toucher pour changer**.
- Qui voit votre photo, c'est vous qui le décidez : voir [Qui me voit](#choisir-qui-me-voit).
- Votre compte est le vôtre dans tous les espaces ; votre situation dans un espace se trouve dans ses Réglages.

**Voir aussi:** [Profils](#profils--un-compte-plusieurs-espaces) · [Qui me voit](#choisir-qui-me-voit)

<!-- anchor: user.profile.settings.personal-info -->
### Informations personnelles

**Public:** Tout le monde

Vous voulez que vos factures et vos courriers portent correctement votre nom et vos coordonnées.

<p><img src="images/user-profile-settings-personal-info.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account) et touchez **Informations personnelles**.
2. Choisissez une **Formule d’appel** si vous en voulez une imprimée avant votre nom, puis remplissez **Prénom**, **Nom**, **Société (facultatif)**, l'adresse, **Téléphone** et **E-mail pour les documents**.
3. Vérifiez **Sur vos documents**, qui montre comment cela sera imprimé.
4. Répondez aux éventuelles questions que votre espace ajoute sous son propre titre, puis touchez **Enregistrer**.

**Bon à savoir**

- Votre nom de famille et votre ville sont écrits en capitales, comme sur un courrier officiel.
- Un formulaire vide indique **Pas encore renseignées**.
- Les réponses aux questions de votre espace sont des données personnelles : elles font partie de votre export et sont effacées quand vous quittez l'espace.

**Voir aussi:** [Votre adresse](#votre-adresse) · [Votre numéro de TVA](#votre-numéro-de-tva)

<!-- anchor: user.profile.settings.address -->
### Votre adresse

**Public:** Tout le monde

Vous voulez que les factures soient envoyées au bon endroit.

<p><img src="images/user-profile-settings-address.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account) et touchez **Informations personnelles**.
2. Remplissez **Rue et numéro**, **Code postal** et **Ville**.
3. Choisissez votre **Pays**, puis touchez **Enregistrer**.

**Bon à savoir**

- Lorsque votre espace n'utilise pas le formulaire d'informations personnelles, la page affiche à la place une ligne **Adresse** plus simple avec un choix de **Pays**.
- L'adresse est imprimée sur vos factures.

**Voir aussi:** [Informations personnelles](#informations-personnelles)

<!-- anchor: user.profile.settings.vat-id -->
### Votre numéro de TVA

**Public:** Tout le monde

Vous êtes facturé en tant qu'entreprise et voulez que la facture indique votre numéro de TVA.

<p><img src="images/user-profile-settings-vat-id.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account) et touchez **Informations personnelles**.
2. Saisissez votre numéro dans **N° de TVA (facultatif)**.
3. Ajoutez votre **SIRET / identifiant (facultatif)** si vous en avez un, puis touchez **Enregistrer**.

**Bon à savoir**

- Laissez le champ vide si vous êtes un particulier.
- Qu'une facture porte de la TVA ou non dépend de ce numéro et du pays ; l'espace applique ses propres règles.

**Voir aussi:** [Informations personnelles](#informations-personnelles)

<!-- anchor: user.profile.settings.payment-terms -->
### Vos conditions de paiement

**Public:** Membre

Vous voulez savoir à quelles conditions vous êtes facturé.

<p><img src="images/user-profile-settings-payment-terms.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Réglages](https://fdittgen-png.github.io/deskilo/#/settings) et, sous **Mon adhésion**, touchez **Conditions de paiement**.
2. Lisez le badge : **Par défaut de l'espace**, ou **Propres au membre** si des conditions ont été convenues avec vous.
3. Lisez les conditions : vous ne pouvez pas les modifier vous-même. Pour les faire changer, adressez-vous à un administrateur.

**Bon à savoir**

- Un administrateur ou un propriétaire disposant de l'autorisation propose un changement depuis votre fiche de membre : **Demander un changement**, uniquement les champs à modifier (un champ laissé vide garde la formulation de l'espace), un **Motif (facultatif)**, puis **Envoyer la demande**.
- L'espace fixe ces conditions ; un changement passe par sa validation et s'applique une fois validé.

**Voir aussi:** [Votre numéro de TVA](#votre-numéro-de-tva)

<!-- anchor: user.profile.settings.whatsapp -->
### Votre numéro WhatsApp

**Public:** Tout le monde

Vous voulez que vos collègues puissent vous joindre sur WhatsApp, ou cesser de partager le numéro.

<p><img src="images/user-profile-settings-whatsapp.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account) et touchez **WhatsApp**.
2. Saisissez votre numéro dans **Numéro WhatsApp**, avec l'indicatif du pays.
3. Touchez **Enregistrer**. Pour cesser de le partager, videz le champ et enregistrez.

**Bon à savoir**

- La ligne indique **Non partagé** tant que vous ne l'avez pas renseigné.
- Qui voit le numéro se règle sous **Qui peut voir mes coordonnées ?** dans [Qui me voit](#choisir-qui-me-voit).
- Vous pouvez aussi partager le numéro avec une seule personne, depuis votre conversation avec elle, quel que soit ce choix. **Partagé avec … personnes** dans [Qui me voit](#choisir-qui-me-voit) les énumère, chacune avec **Reprendre**.

**Voir aussi:** [Qui me voit](#choisir-qui-me-voit)

<!-- anchor: user.profile.settings.status -->
### Votre ligne de statut

**Public:** Membre

Vous voulez une courte ligne à côté de votre nom, comme « En appel · de retour à 14:00 ».

<p><img src="images/user-profile-settings-status.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Réglages](https://fdittgen-png.github.io/deskilo/#/settings) et, sous **Mon adhésion**, touchez **Statut**.
2. Saisissez votre ligne dans **Statut**.
3. Touchez **Enregistrer**. Pour l'effacer, videz le champ et enregistrez.

**Bon à savoir**

- Elle est facultative et courte ; le champ vous arrête à sa limite.
- Les membres de vos espaces la voient dans l'annuaire des membres.
- Elle indique **Aucun statut** tant que vous n'en écrivez pas.

**Voir aussi:** [Qui me voit](#choisir-qui-me-voit)

<!-- anchor: user.profile.settings.default-period -->
### Période de réservation par défaut

**Public:** Membre

Vous réservez habituellement la même demi-journée et voulez qu'elle soit déjà choisie.

**Étapes**

1. Ouvrez [Réglages](https://fdittgen-png.github.io/deskilo/#/settings) et, sous **Mon adhésion**, touchez **Période de réservation par défaut**.
2. Choisissez **Matin**, **Après-midi**, **Journée entière** ou **Sans préférence (journée complète)**.

**Bon à savoir**

- Cela ne fait que présélectionner : vous pouvez toujours changer la période à chaque réservation.
- La ligne n'apparaît que lorsque la configuration des réservations de votre espace offre un choix.

**Voir aussi:** [La feuille de réservation](#la-feuille-de-réservation)

<!-- anchor: user.profile.settings.badge -->
### Votre badge

**Public:** Membre

Vous voulez un badge ou une carte pour vous identifier à la porte ou à la borne.

<p><img src="images/user-profile-settings-badge.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Réglages](https://fdittgen-png.github.io/deskilo/#/settings) et, sous **Mon adhésion**, touchez **Mon badge**.
2. Touchez **Nouveau badge** pour obtenir votre code QR, puis **Enregistrer en PDF** pour l'imprimer, ou touchez **Enregistrer une carte** et approchez votre carte RFID ou NFC du dos de l'appareil.
3. Pour retirer un badge, touchez **Révoquer**.

**Bon à savoir**

- Un nouveau code QR n'est affiché qu'une seule fois : enregistrez-le tout de suite.
- Un badge révoqué cesse de fonctionner aussitôt. Émettez-en un nouveau plutôt que de chercher l'ancien.
- **Me connecte** est désactivé par défaut : un badge qui vous pointe ne vous connecte pas tant que vous ne l'avez pas activé, et il faut d'abord un code.
- **Nouveau badge** demande la fonction **Badges QR** et **Enregistrer une carte** la fonction **Badges RFID / NFC** ; votre espace peut n'en proposer qu'une.

**Voir aussi:** [Le code de votre badge](#le-code-de-votre-badge)

<!-- anchor: user.profile.settings.badge-pin -->
### Le code de votre badge

**Public:** Membre

Vous voulez vous connecter en scannant votre badge plutôt qu'en saisissant votre e-mail.

<p><img src="images/user-profile-settings-badge-pin.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Réglages](https://fdittgen-png.github.io/deskilo/#/settings) et, sous **Mon adhésion**, touchez **Mon code**.
2. Choisissez **Définir un code**, saisissez-le dans **Nouveau code**, répétez-le dans **Répétez-le** et enregistrez.
3. Ouvrez **Mon badge** et activez **Me connecte** pour le badge voulu.

**Bon à savoir**

- La ligne indique **Pas encore de code** ou **Code défini**.
- Vous seul pouvez le définir, et personne, pas même un propriétaire, ne peut le relire.
- **Modifier le code** le remplace ; **Supprimer le code** désactive la connexion par badge pour tous vos badges.
- Un badge vous connecte à son propre espace. Le propriétaire ou l'administrateur d'un autre espace se connecte avec son mot de passe, pas avec le badge.

**Voir aussi:** [Votre badge](#votre-badge)

<!-- anchor: user.profile.settings.language -->
### Langue de l'application

**Public:** Tout le monde

Vous voulez l'application dans votre langue.

<p><img src="images/user-profile-settings-language.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account) et touchez **Langue**.
2. Choisissez une langue, ou **Par défaut du système** pour suivre votre téléphone.

**Bon à savoir**

- Elle s'applique à tous les espaces, sauf si vous en choisissez une pour un seul espace avec [Uniquement pour cet espace](#choisir-un-réglage-uniquement-pour-cet-espace).
- Chaque langue est écrite dans son propre nom, vous pouvez donc toujours retrouver la vôtre.

**Voir aussi:** [Nombres et dates](#nombres-et-dates)

<!-- anchor: user.profile.settings.theme -->
### Thème

**Public:** Tout le monde

Vous voulez l'application plus claire ou plus sombre.

<p><img src="images/user-profile-settings-theme.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account) et touchez **Thème**.
2. Choisissez **Par défaut du système**, **Clair** ou **Sombre**.

**Bon à savoir**

- **Par défaut du système** suit le réglage clair ou sombre de votre téléphone.
- Comme la langue, il peut être défini pour un seul espace.

**Voir aussi:** [Langue de l'application](#langue-de-lapplication)

<!-- anchor: user.profile.settings.navigation -->
### Style de navigation

**Public:** Tout le monde

Vous préférez la barre du bas, ou le menu que vous connaissez du web.

**Étapes**

1. Ouvrez [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account) et touchez **Navigation**.
2. Choisissez **Par défaut pour cet appareil**, **Classique : la barre du bas et le bouton rond** ou **Menu : le hamburger, comme sur le web**.

**Bon à savoir**

- La ligne est masquée dans la version web, qui utilise toujours le menu, et n'apparaît que si votre espace la propose.
- Quand votre entreprise permet de choisir l'ordre des activités principales, les Paramètres d'un espace montrent aussi **Ce qui ouvre votre menu** : mettez l'une de vos activités principales en tête sur cet appareil, ou gardez **Comme votre entreprise l'a réglé**.

**Voir aussi:** [Comment les Réglages sont organisés](#comment-les-réglages-sont-organisés)

<!-- anchor: user.profile.settings.regional-formats -->
### Nombres et dates

**Public:** Tout le monde

Vous voulez que les montants et les dates soient écrits comme vous les lisez, quelle que soit la langue de l'application.

<p><img src="images/user-profile-settings-regional-formats.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Région et formats](https://fdittgen-png.github.io/deskilo/#/formats).
2. Touchez **Nombres et dates** et choisissez une région, ou **Automatique** pour suivre la langue de l'application.
3. Vérifiez la ligne d'aperçu au-dessus : elle montre un montant, une date et une heure tels que vous les verrez.

**Bon à savoir**

- Il est indépendant de la langue : une application en anglais peut écrire des dates à la française.
- Il peut être défini pour un seul espace avec [Uniquement pour cet espace](#choisir-un-réglage-uniquement-pour-cet-espace).
- La ligne n'apparaît que si votre espace utilise **Région et formats**.

**Voir aussi:** [Horloge](#horloge)

<!-- anchor: user.profile.settings.clock -->
### Horloge

**Public:** Tout le monde

Vous préférez les heures sur 24 heures ou sur 12 heures.

<p><img src="images/user-profile-settings-clock.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Région et formats](https://fdittgen-png.github.io/deskilo/#/formats).
2. Sous **Horloge**, choisissez **Auto**, **24h** ou **12h**.

**Bon à savoir**

- **Auto** fait comme votre région.
- Cela change la façon d'écrire les heures, jamais leur sens.
- La ligne n'apparaît que si votre espace utilise **Région et formats**.

**Voir aussi:** [Afficher les heures dans mon fuseau](#afficher-les-heures-dans-mon-fuseau)

<!-- anchor: user.profile.settings.device-zone -->
### Afficher les heures dans mon fuseau

**Public:** Tout le monde

Vous voyagez et voulez les heures telles que votre propre horloge les montre.

<p><img src="images/user-profile-settings-device-zone.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Région et formats](https://fdittgen-png.github.io/deskilo/#/formats).
2. Activez **Afficher les heures dans mon fuseau**.

**Bon à savoir**

- Désactivé, les heures sont dans le fuseau de l'espace, celui dans lequel les réservations se font. C'est le réglage par défaut.
- Activé, les heures suivent votre appareil et sont signalées partout où elles diffèrent de celles de l'espace.
- La ligne n'apparaît que si votre espace utilise **Région et formats**.

**Voir aussi:** [Horloge](#horloge)

<!-- anchor: user.profile.settings.restore-hints -->
### Rétablir les astuces

**Public:** Tout le monde

Vous avez masqué les astuces d'aide et vous voulez les retrouver.

<p><img src="images/user-profile-settings-restore-hints.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account) et allez à **Préférences**.
2. Touchez **Réafficher les astuces d'aide**.

**Bon à savoir**

- Un message le confirme : **Les astuces d'aide seront de nouveau affichées.**
- Rien d'autre n'est réinitialisé.
- La ligne n'apparaît que si votre espace utilise des astuces d'aide.

**Voir aussi:** [Comment les Réglages sont organisés](#comment-les-réglages-sont-organisés)

<!-- anchor: user.profile.settings.front-camera -->
### Caméra avant pour scanner

**Public:** Tout le monde

Vous scannez des badges avec une tablette fixée au mur dont la caméra arrière fait face au mur.

<p><img src="images/user-profile-settings-front-camera.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Réglages](https://fdittgen-png.github.io/deskilo/#/settings) et ouvrez **Avancé**.
2. Activez **Scanner avec la caméra avant** pour utiliser la caméra côté écran, ou désactivez-le pour la caméra arrière.

**Bon à savoir**

- Il est activé par défaut et ne s'applique qu'à cet appareil.

**Voir aussi:** [Votre badge](#votre-badge)

<!-- anchor: user.profile.settings.linked-accounts -->
### Comptes liés

**Public:** Tout le monde

Vous voulez vous connecter avec une autre identité, comme un compte Google, en plus de votre e-mail.

<p><img src="images/user-profile-settings-linked-accounts.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account) et touchez **Comptes liés**.
2. Touchez **Lier** à côté d'un fournisseur et terminez dans le navigateur.
3. Pour en retirer un, touchez **Délier**.

**Bon à savoir**

- Une identité liée affiche **Lié**.

**Voir aussi:** [Profils](#profils--un-compte-plusieurs-espaces)

<!-- anchor: user.privacy.visibility -->
### Confidentialité : qui peut voir mes données

**Public:** Tout le monde

Vous voulez savoir qui peut lire quoi à votre sujet, et qui a réellement regardé.

<p><img src="images/user-privacy-overview.fr.bee5c9eb1.jpg" width="280"></p>
<p><img src="images/user-privacy-visibility.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Confidentialité et données](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Touchez **Qui peut voir mes données**. Si vous appartenez à plusieurs entreprises, ouvrez **Confidentialité et données** depuis Moi et choisissez-y d'abord l'entreprise : le panneau la nomme et répond pour elle, quelle que soit celle qui est ouverte.
3. Lisez la règle de chaque catégorie, les personnes qu'elle désigne aujourd'hui, et **Qui a consulté vos données**.

**Bon à savoir**

- Vos données ne sont jamais suivies ni vendues. Ce sont les rôles qui décident qui les lit, et le serveur le fait respecter.
- La feuille énonce la règle ; il n'y a rien à activer dessus. Pour choisir ce que les autres membres voient de votre profil, utilisez [Qui me voit](#choisir-qui-me-voit).

**Voir aussi:** [Qui me voit](#choisir-qui-me-voit) · [Vos données, vos droits](#vos-données-vos-droits)

<!-- anchor: user.privacy.audiences -->
### Choisir qui me voit

**Public:** Tout le monde

Vous voulez décider, élément par élément, qui voit votre nom, votre présentation, vos coordonnées et votre présence.

<p><img src="images/user-privacy-audiences--card.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account) et allez à **Qui me voit**.
2. Sous chaque élément se trouvent ses publics : **Nom et photo**, **Métier et présentation**, **Qui peut voir mes coordonnées ?**, **Présent sur place aujourd'hui**, **Qui peut m’écrire ?** et **Mes heures prises**.
3. Touchez un public, par exemple **Personne** ou **Membres de mes lieux** : il s'applique aussitôt. **Membres de lieux choisis** ouvre la liste de vos lieux ; cochez-en et touchez **Enregistrer**.
4. Vérifiez **Comment les autres me voient** : votre profil y apparaît tel que chacun d'eux le lit.

**Bon à savoir**

- Rien n'est public tant que vous ne le choisissez pas.
- Élargir un public vous demande d'abord de confirmer.
- **Personnes bloquées**, plus bas, liste les personnes que vous avez bloquées ; elles ne peuvent ni vous voir ni vous joindre, et vous ne pouvez pas les joindre. Touchez **Débloquer** pour annuler.
- **Toute personne connectée** n'est proposé que pour certains éléments, comme **Nom et photo** et **Métier et présentation**. **Qui peut voir mes coordonnées ?** et **Présent sur place aujourd'hui** ne vont jamais au-delà de vos propres lieux. Même avec **Personne**, les administrateurs de vos entreprises voient ce dont votre adhésion a besoin ; **Voir quelles entreprises me connaissent**, sous la réponse, mène à la liste.

**Voir aussi:** [Profil public](#publier-un-profil-public) · [Qui peut voir mes données](#confidentialité--qui-peut-voir-mes-données)

<!-- anchor: user.privacy.business-sees -->
### Voir quelles entreprises me connaissent

**Public:** Tout le monde

Vous voulez savoir quelles entreprises vous connaissent, à quel titre et depuis quand, et quelles parties de votre profil leur parviennent.

**Étapes**

1. Ouvrez [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account) et allez à **Qui me voit**.
2. Allez à **Entreprises qui me connaissent**. Chaque entreprise y figure une fois, avec ce que vous êtes pour elle : **Membre**, **Demande à rejoindre**, **Intervenant**, **Accès aux factures** ou **Invité d’un cours**.
3. Touchez une entreprise. **À quel titre elle vous connaît** donne les jours de chaque titre, **Ce qui lui parvient de votre profil** les parties qu'elle peut lire.
4. Mettez fin à ce qui dépend de vous : **Quitter ce lieu** pour une adhésion, **Mettre fin à cet accès** pour un accès aux factures, **Retirer** pour une partie dont vous avez choisi l'entreprise. La question indique les places que vous y avez réservées et les factures ouvertes, ou dit qu'on ne les connaît pas. Si vous y enseignez, quitter le lieu met aussi fin au lien avec votre fiche d'enseignant, qui reste chez l'entreprise. Confirmez.

**Bon à savoir**

- Ce qui est terminé reste dans la liste, avec le jour de la fin. Si l'entreprise n'a pas enregistré le jour, la liste le dit.
- Les parties suivent vos choix dans **Qui me voit** : changez-en un, et la liste change avec lui.
- La liste concerne cette installation. Une réservation faite en tant qu'invité sans vous connecter n'y figure pas, et les autres installations que vous avez connectées répondent pour elles-mêmes.
- Quand vous demandez à la rejoindre, l'entreprise voit votre nom et votre photo. Votre adresse e-mail n'accompagne pas la demande.
- Une fois membre, tout le monde dans l'espace voit votre nom et votre photo. Votre numéro WhatsApp, votre statut et votre dernière présence suivent vos choix dans **Qui me voit**.
- Les administrateurs qui vous facturent ou tiennent le registre des membres voient ce dont ils ont besoin pour vous facturer : nom, société, adresse, téléphone, e-mail, numéro de TVA, identifiant légal et langue préférée. Votre date d'anniversaire, si vous l'avez indiquée, n'est vue que par ceux qui tiennent le registre des membres.
- Mettre fin à quelque chose n'annule ni réservation ni facture. Cela ne vaut que pour cette entreprise : votre compte et les autres titres restent.
- C'est l'entreprise qui met fin à un engagement, pas vous, et c'est elle qui répond à une demande d'adhésion. Le propriétaire transmet l'entreprise avant de partir.
- Trois choses sont distinctes : un accès que vous arrêtez ici prend fin aussitôt ; une demande à une entreprise d'une autre installation reste en chemin jusqu'à sa réponse ; et l'entreprise conserve les factures et documents qu'elle a l'obligation de garder.
- Les entreprises dont vous faites partie voient toujours votre nom et votre photo. Le choix à **Nom et photo** concerne toutes les autres personnes.
- **Mes heures prises** concerne un établissement où vous enseignez. Choisissez-le, et il apprend quand vous êtes pris dans un autre établissement de ce serveur : le début et la fin, rien d’autre. Il ne propose alors aucun rendez-vous et ne déplace aucun cours sur ces heures. Un établissement d’un autre serveur reçoit la réponse « non connu », jamais « libre ». Désactivez ce choix, et plus rien n’est communiqué dès cet instant.

**Voir aussi:** [Choisir qui me voit](#choisir-qui-me-voit)

<!-- anchor: user.privacy.public-profile -->
### Publier un profil public

**Public:** Tout le monde

Vous voulez une page avec votre nom et quelques mots que l'on puisse lire sans compte.

<p><img src="images/user-privacy-public-profile.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account), allez à **Qui me voit** et trouvez **Profil public**.
2. Activez-le et confirmez avec **Publier**.
3. Touchez **Copier le lien** pour le partager.

**Bon à savoir**

- Toute personne qui a le lien lit votre nom, votre profession et votre présentation. Les coordonnées, la présence et les espaces restent privés.
- Désactivé, les personnes non connectées ne voient rien de vous.

**Voir aussi:** [Choisir qui me voit](#choisir-qui-me-voit)

<!-- anchor: user.privacy.export -->
### Exporter mes données

**Public:** Tout le monde

Vous voulez une copie de tout ce que DesKilo détient à votre sujet.

<p><img src="images/user-privacy-export.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Confidentialité et données](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Touchez **Exporter mes données**.
3. Enregistrez ou partagez le fichier produit.

**Bon à savoir**

- C'est un seul fichier JSON, construit au moment où vous le demandez.
- La ligne n'apparaît que si votre espace propose l'export des données.

**Voir aussi:** [Demandes d'exercice de droits](#demandes-dexercice-de-droits)

<!-- anchor: user.privacy.erase -->
### Effacer mes données

**Public:** Tout le monde

Vous voulez quitter un espace et faire effacer vos données.

<p><img src="images/user-privacy-erase.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Confidentialité et données](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Touchez **Quitter … et effacer mes données**. La ligne nomme l'entreprise concernée. Si vous appartenez à plusieurs, ouvrez **Confidentialité et données** depuis Moi et choisissez-y d'abord l'entreprise ; celle qui est ouverte le reste.
3. Lisez ce que cela va faire, saisissez le mot de confirmation et touchez **Effacer**.

**Bon à savoir**

- Cela annule vos réservations en cours et supprime les messages que vous avez envoyés dans cette entreprise. Les messages de personne à personne, hors de toute entreprise, restent jusqu'à ce que vous les supprimiez. Les réservations passées restent comme registre d'occupation de l'entreprise.
- Votre profil est effacé quand rien d'autre n'en a besoin. Il reste tant que vous êtes membre d'une autre entreprise, même en pause, tant qu'une demande d'adhésion attend sa réponse ou tant que vous avez accès à des factures. Avant d'effacer, la question indique pourquoi il reste.
- Pour disparaître partout, effacez vos données dans chaque entreprise, même là où votre adhésion est en pause. La dernière efface le profil.
- Si vous appartenez à plusieurs entreprises et en quittez une qui n'est pas ouverte, vous restez connecté et dans l'entreprise que vous avez ouverte. Si vous quittez celle qui est ouverte, ou la seule que vous ayez, vous êtes déconnecté.
- Ce que cet appareil gardait de l'entreprise quittée disparaît avec elle, y compris un chronomètre en marche et des temps pas encore enregistrés. Enregistrez-les d'abord si l'entreprise doit les avoir.
- Les pièces comptables sont conservées pendant la durée légale de conservation, par identifiant et non par nom.
- La ligne est toujours là, que l'export des données soit activé ou non. **Effacer** n'est proposé qu'une fois le mot de confirmation tapé exactement ; un mot erroné n'envoie rien. Si votre espace traite lui-même les demandes sur les données, il vous est indiqué de déposer plutôt une demande d'exercice de droits. La ligne est grisée pour un propriétaire, qui doit d'abord transmettre l'espace, sous Copropriété.

**Voir aussi:** [Exporter mes données](#exporter-mes-données)

<!-- anchor: user.privacy.requests -->
### Demandes d'exercice de droits

**Public:** Tout le monde

Vous voulez demander à l'espace une copie, une correction, une limitation ou un effacement, et en garder une trace.

<p><img src="images/user-privacy-requests.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Confidentialité et données](https://fdittgen-png.github.io/deskilo/#/privacy) et touchez **Mes demandes d'exercice de droits**.
2. Touchez **Faire une demande** et choisissez ce que vous demandez : voir une copie de vos données, les emporter ailleurs, les corriger, en limiter l'usage, vous opposer à un usage, ou les effacer.
3. Ajoutez des **Précisions (facultatif)** et touchez **Envoyer la demande**.

**Bon à savoir**

- L'espace répond dans un délai d'un mois civil ; la feuille indique la date.
- Chaque demande indique si elle a été reçue, prolongée (avec la nouvelle date et le motif), traitée ou refusée.

**Voir aussi:** [Exporter mes données](#exporter-mes-données) · [Effacer mes données](#effacer-mes-données)

<!-- anchor: user.privacy.push -->
### Notifications push sur cet appareil

**Public:** Tout le monde

Vous voulez cesser d'envoyer des notifications à cet appareil, ou les réactiver.

<p><img src="images/user-privacy-push.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Confidentialité et données](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Désactivez ou activez **Notifications push sur cet appareil**.

**Bon à savoir**

- Désactivé, l'application continue de fonctionner et rien n'est envoyé à cet appareil.
- Activé, l'adresse de cet appareil et chaque notification passent par le service de notifications push.

**Voir aussi:** [Vos données, vos droits](#vos-données-vos-droits)

<!-- anchor: user.privacy.error-reports -->
### Envoyer les rapports d'erreur

**Public:** Tout le monde

Vous voulez savoir ce que l'application envoie quand quelque chose se passe mal, ou l'en empêcher.

<!-- image: user-privacy-error-reports -->

**Étapes**

1. Ouvrez [Confidentialité et données](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Désactivez ou activez **Envoyer les rapports d'erreur**. Il reste activé tant que vous ne le désactivez pas, et le choix est conservé sur cet appareil.

**Bon à savoir**

- Un rapport part uniquement vers l'installation à laquelle vous êtes connecté, jamais vers une autre société. Son opérateur le lit ; les entreprises dont vous êtes membre ne le voient pas.
- Il indique la version de l'application, la plateforme, le type d'erreur, l'endroit de l'application où elle s'est produite et le nom que le programme donne lui-même à la partie en échec. Il ne contient jamais ce que vous avez saisi, le texte de l'erreur, une adresse e-mail, le nom d'une personne ou une clé.
- Un refus auquel l'application s'attend, par exemple une place déjà prise, n'est pas une erreur et n'est pas envoyé.
- Chaque personne envoie au plus un nombre fixé de rapports par heure, un rapport a une taille maximale, et l'installation supprime les rapports après un nombre de jours fixé. L'opérateur règle les trois.
- Désactivé, rien ne quitte l'appareil : l'erreur reste dans le journal de cet appareil. Un assistant relié à votre compte n'envoie jamais de rapport.
- Là où une entreprise active **Temps des formulaires**, ce même réglage permet aussi à l'app d'envoyer le temps qu'a mis chaque formulaire à s'afficher et ce qu'il a attendu : le modèle d'adresse du formulaire, le nom de ce qu'il a chargé et la durée de chaque partie. Jamais un identifiant, une saisie, une adresse e-mail ou un nom ; l'installation les nettoie encore avant de les garder. Désactivé, aucun temps ne quitte l'appareil.

**Voir aussi:** [Vos données, vos droits](#vos-données-vos-droits)

<!-- anchor: user.privacy.consent -->
### Vos données, vos droits

**Public:** Tout le monde

Vous voulez relire ce que vous avez accepté au sujet de vos données.

<p><img src="images/user-privacy-consent.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Confidentialité et données](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Touchez **Vos données, vos droits**.
3. Lisez le texte : ce qui est traité et où, ce qui n'est jamais fait, qui voit quoi, les messages, les notifications push, qui est responsable, pendant combien de temps, et vos droits.

**Bon à savoir**

- Il indique la date et la version que vous avez acceptées ; si le texte change, votre acceptation est de nouveau demandée.
- **Politique de confidentialité**, juste en dessous, ouvre la politique complète en ligne.
- Le texte dit aussi ce que reçoit un autre serveur quand une entreprise se connecte à une entreprise là-bas : voir [Se connecter à une entreprise sur un autre serveur](#se-connecter-à-une-entreprise-sur-un-autre-serveur).

**Voir aussi:** [Qui peut voir mes données](#confidentialité--qui-peut-voir-mes-données)

<!-- anchor: user.backend.server -->
### Votre propre serveur

**Public:** Tout le monde

Par défaut, l'application utilise le service de DesKilo. Votre communauté peut faire tourner son propre serveur, et vous voulez vous y connecter.

<p><img src="images/user-backend-server.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Réglages](https://fdittgen-png.github.io/deskilo/#/settings), puis **Avancé**, puis **Serveur**.
2. Choisissez **Rejoindre une organisation existante**.
3. Touchez **Scanner un QR de serveur**, ou collez le code dans **Code serveur**.
4. Enregistrez. L'application vous déconnecte et utilise le nouveau serveur à sa prochaine ouverture.

**Bon à savoir**

- Vous n'avez jamais besoin d'une clé d'administrateur.
- **Utiliser le serveur de l'app** vous ramène au serveur par défaut à tout moment.
- Votre compte vit sur un serveur, c'est pourquoi en changer vous déconnecte.

**Voir aussi:** [Comment faire tourner le vôtre](#comment-faire-tourner-le-vôtre)

<!-- anchor: user.backend.how -->
### Comment faire tourner le vôtre

**Public:** Tout le monde

Vous animez une communauté et voulez héberger DesKilo vous-même.

<p><img src="images/user-backend-how.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez l'écran **Serveur** et touchez **Utiliser votre propre serveur**.
2. Suivez les quatre étapes affichées : créez un projet sur supabase.com, installez le schéma, copiez l'URL du projet et la clé publiable, puis collez-les et **Tester la connexion**.
3. Ou touchez **Créer une nouvelle instance** pour la mise en place guidée.

**Bon à savoir**

- Le test vous dit ce qui ne va pas : adresse injoignable, clé refusée ou tables manquantes.
- Les membres rejoignent le même serveur en scannant le QR de cet écran.
- Le côté opérateur, les environnements et le déploiement, se trouve dans le chapitre avancé.

**Voir aussi:** [Votre propre serveur](#votre-propre-serveur)

<!-- anchor: user.money.overview -->
## Finances

Tout ce que vous devez, ce que vous avez payé et ce qui vous a été facturé se trouve dans l'onglet **Mes finances** : un seul endroit pour lire le mois, le régler, retrouver une facture et demander une modification.

Dans ce chapitre :
- [Lire votre relevé](#lire-votre-relevé) et [ce que change une facture](#quand-un-mois-a-été-facturé)
- [Payer ce que vous devez](#payer-ce-que-vous-devez) et [enregistrer un paiement](#enregistrer-un-paiement)
- [Vos factures](#vos-factures) et [ce que chaque réservation a coûté](#ce-que-chaque-réservation-a-coûté)
- [Les alertes financières](#les-alertes-financières), [les rapports](#les-rapports--aperçu-rapide-téléchargement-partage) et [vos conditions négociées](#vos-conditions-négociées)
- [Ouvrir un document](#ouvrir-un-document-de-la-bibliothèque) de la bibliothèque
- [Soumettre une dépense](#soumettre-une-dépense) et [l'approuver ou la refuser](#approuver-ou-refuser-une-dépense)
- [Coûts récurrents](#coûts-récurrents) : ce que l'entreprise paie régulièrement à ses fournisseurs
- [Importer des données d’un fichier](#importer-des-données-dun-fichier) : clients, fournisseurs, articles et stock initial d’un autre logiciel
- [Comment les montants sont affichés](#comment-les-montants-sont-affichés) et [vos finances dans tous vos espaces](#vos-finances-dans-tous-vos-espaces)
- Pour les administrateurs facturation : [La facturation en un coup d'œil](#la-facturation-en-un-coup-dœil)

<!-- anchor: user.money.statement -->
### Lire votre relevé

**Public:** Membre

Vous voulez savoir où en est le mois : ce que vous avez utilisé, ce que cela coûte et ce qui reste à régler.

<p><img src="images/user-money-statement--top.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Mes finances](https://fdittgen-png.github.io/deskilo/#/money) et restez sur **Relevé**.
2. Utilisez les flèches à côté du nom du mois pour parcourir les autres mois.
3. Lisez d'abord **Solde** : **À régler** en rouge signifie que vous devez cette somme, **Réglé** signifie qu'il ne reste rien.
4. Lisez ensuite **Ce mois-ci** : les jours utilisés sur les jours inclus dans votre formule, puis les jours restants.
5. Lisez les cartes suivantes : votre abonnement, les demi-journées supplémentaires, les services, les forfaits, les positions ouvertes et **Paiements et crédits**.

**Bon à savoir**

- Une matinée ou un après-midi réservé compte pour une demi-journée : vous pouvez donc voir des valeurs comme 0,5 jour.
- Sans formule, la page indique **Vous n'avez pas de formule** et n'affiche ni montant mensuel ni demi-journées, seulement le solde et ce que vous avez utilisé.
- La carte indique aussi la règle de votre formule. En paiement à l'usage, elle affiche toujours le tarif des jours en plus ; avec les deux autres règles, elle vous invite à demander à un administrateur ou à acheter un forfait une fois tous vos jours utilisés.
- Une ligne marquée « en attente de validation » attend qu'une personne la confirme et n'est pas encore comptée.
- Touchez l'icône PDF à côté du mois pour exporter la facture.

**Voir aussi:** [Payer ce que vous devez](#payer-ce-que-vous-devez) · [Ce que chaque réservation a coûté](#ce-que-chaque-réservation-a-coûté)

<!-- anchor: user.money.statement.invoiced -->
### Quand un mois a été facturé

**Public:** Membre

Vous voulez savoir quel chiffre croire une fois que l'espace vous a envoyé une facture pour un mois.

<p><img src="images/user-money-statement-invoiced--card.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Mes finances](https://fdittgen-png.github.io/deskilo/#/money) et remontez jusqu'au mois facturé avec la flèche de gauche.
2. Repérez la carte nommée **Facture** (ou **Avoir** quand le total est négatif) suivie de son numéro.
3. Lisez l'état sur la carte, puis **Total de la facture** ; une facture partiellement payée affiche aussi **Déjà réglé** et **Restant dû**.

**Bon à savoir**

- Dès qu'un mois est facturé, c'est la facture qui dit s'il est réglé. Le paiement qui la solde arrive en général un mois plus tard : le solde du mois lui-même n'est donc plus la référence.
- Un avoir indique « L'espace vous doit ce montant » : vous n'avez rien à payer. S'il a seulement réduit une facture que vous n'aviez pas entièrement payée, il indique qu'il n'y a rien à rembourser.

**Voir aussi:** [Vos factures](#vos-factures)

<!-- anchor: user.money.payments -->
### Payer ce que vous devez

**Public:** Membre

Vous voulez régler votre solde et savoir comment l'espace attend l'argent.

<p><img src="images/user-money-payments.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Mes finances](https://fdittgen-png.github.io/deskilo/#/money) et choisissez **Paiements**.
2. Vérifiez **Solde** sous **Payer** ; les factures en retard, toutes périodes confondues, sont signalées au-dessus.
3. Lisez les **Instructions de paiement** : les coordonnées bancaires, la référence de paiement à indiquer et les autres moyens que l'espace accepte. Touchez un IBAN ou une valeur pour la copier.
4. Si le bouton est là, touchez **Payer en ligne**.
5. Une fois que vous avez payé autrement, [enregistrez le paiement](#enregistrer-un-paiement).

**Bon à savoir**

- Les instructions n'apparaissent que tant qu'une somme est due, et seulement si l'espace les a renseignées. S'il n'y a rien, demandez à votre administrateur comment payer.
- Un paiement en ligne que le prestataire n'a pas confirmé s'affiche comme **Paiement en ligne en attente** : le solde continue d'afficher ce qui est dû jusqu'à la confirmation.
- Sous **Demandes**, vous pouvez aussi soumettre une dépense, **Demander des demi-journées supplémentaires** ou, si votre formule fonctionne avec des forfaits, **Acheter un forfait**.

**Voir aussi:** [Enregistrer un paiement](#enregistrer-un-paiement) · [Soumettre une dépense](#soumettre-une-dépense)

<!-- anchor: user.money.payments.record -->
### Enregistrer un paiement

**Public:** Membre

Vous avez payé par virement, en espèces ou autrement, et vous voulez que l'espace le sache.

<p><img src="images/user-money-payments-record.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Mes finances](https://fdittgen-png.github.io/deskilo/#/money), choisissez **Paiements** et touchez **Enregistrer un paiement**.
2. Saisissez le **Montant**.
3. Touchez le moyen utilisé : **Virement**, **Espèces**, **PayPal**, **TWINT**, **Carte**, **Wero**, **Lydia**, **Wise**, **Chèque** ou **Autre**. Touchez-le à nouveau pour l'effacer.
4. Vérifiez **Date du paiement** et **S’applique à**, le mois que ce paiement règle.
5. Ajoutez une **Note (facultatif)**, puis touchez **Soumettre pour confirmation**.

**Bon à savoir**

- Votre paiement n'est pas définitif à l'envoi. Il reste « en attente de validation » jusqu'à ce que les personnes choisies par l'espace le confirment, selon les [Règles de validation](#règles-de-validation-domaine-par-domaine). Alors seulement, il règle votre solde.
- Si vous avez payé plus que ce qu'une facture demandait, l'entreprise peut garder le reste comme avoir à votre nom. Tant que cela attend une approbation, l'avoir figure dans votre solde mais ne paie rien ; si le paiement est rejeté, l'avoir est repris. Une fois l'approbation donnée, l'entreprise l'affecte à l'une de vos factures.
- Tant que votre paiement attend, il indique **En attente de :** avec les noms. Si vous êtes le propriétaire et que personne d'autre ne peut décider, il propose **Décider vous-même**, et la décision est enregistrée comme prise seul.
- La date de votre paiement ne peut pas être dans le futur. **S’applique à** peut aller jusqu'à un mois plus tard, pour payer d'avance.

**Voir aussi:** [Payer ce que vous devez](#payer-ce-que-vous-devez) · [Les alertes financières](#les-alertes-financières)

<!-- anchor: user.money.invoices -->
### Vos factures

**Public:** Membre

Vous voulez retrouver une facture, voir si elle est payée et obtenir son PDF.

<p><img src="images/user-money-invoices.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Mes finances](https://fdittgen-png.github.io/deskilo/#/money) et choisissez **Factures**.
2. Lisez la liste, de la plus récente à la plus ancienne. Chaque ligne indique le numéro, une pastille d'état, le mois, la date et le montant.
3. Touchez une facture pour l'ouvrir.
4. Touchez **Aperçu rapide** pour la lire à l'écran, **Télécharger le PDF** pour l'enregistrer ou **Partager le PDF** pour l'envoyer.

<p><img src="images/user-money-invoices-detail.fr.b8fa17aa9.jpg" width="280"></p>

**Bon à savoir**

- Les états sont **En cours**, **En attente de validation**, **Payée**, **Partiellement payée**, **Partiellement payée · solde annulé** et **Remboursée**. Une facture en cours indique son échéance ou son nombre de jours de retard, et combien de rappels vous avez reçus. Le jour même de l’échéance, elle indique **Échéance aujourd’hui** ; elle est en retard à partir du lendemain.
- Touchez l'icône de paiement sur une facture en cours pour aller à **Paiements**.
- Une facture ouverte en euros se paie par virement sans rien saisir : touchez **Copier les coordonnées de paiement**, ou scannez le code avec l’app de votre banque. Le code figure aussi sur la facture et sur un rappel, et demande ce qui reste à payer.
- Si la liste est vide, l'espace ne vous a pas encore facturé ; il facture un mois une fois celui-ci clôturé.
- Les factures ne se modifient pas. Une facture erronée est marquée **Erronée** et remplacée par une nouvelle, et l'erronée disparaît de votre liste. Quand des factures sont regroupées en une seule, la facture regroupée les remplace dans votre liste.
- Une ligne facturée à l'heure, au jour ou au poids (par exemple *1.5 h à 90 EUR*, ou *0.75 kg à 12.5 EUR pour 10 kg*) affiche sous son libellé la quantité exacte, son unité et le prix saisi, comme le PDF les imprime ; son montant est celui fixé à l'émission de la facture. Une ligne enregistrée par une version plus récente de l'application est affichée telle quelle et indique qu'elle ne peut pas être utilisée ici : mettez l'application à jour pour la traiter.

**Voir aussi:** [Payer ce que vous devez](#payer-ce-que-vous-devez) · [Vos finances dans tous vos espaces](#vos-finances-dans-tous-vos-espaces)

<!-- anchor: user.money.usage -->
### Ce que chaque réservation a coûté

**Public:** Membre · Administrateur·rice

Vous voulez voir, réservation par réservation, ce qui a été facturé ce mois-ci.

<p><img src="images/user-money-usage.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Mes finances](https://fdittgen-png.github.io/deskilo/#/money) et choisissez **Usage**.
2. Choisissez le mois avec les flèches.
3. Lisez chaque carte : le jour, l'heure, la place, puis **Réservé**, **Présent** et **Facturé**.
4. Pour une réservation que vous avez quittée plus tôt, touchez **Facturer le temps où j'étais là**, ajoutez un motif si vous le souhaitez et touchez **Demander**.
5. Pour un récapitulatif du mois, touchez **Rapport de consommation du mois**.

**Bon à savoir**

- Une réservation où personne ne s'est enregistré est facturée en entier, et la carte le précise.
- Vous ne décidez jamais vous-même de votre demande : quelqu'un d'autre l'accepte ou la refuse. Une ligne corrigée continue d'afficher ce qu'elle était avant.
- Les administrateurs peuvent demander à **Supprimer ce relevé**.

**Voir aussi:** [Les rapports](#les-rapports--aperçu-rapide-téléchargement-partage) · [La fiche de réservation](#la-feuille-de-réservation)

<!-- anchor: user.money.alerts -->
### Les alertes financières

**Public:** Membre · Administrateur·rice

Vous voulez voir ce qui vous attend côté argent, sans lire tout le fil.

<p><img src="images/user-money-alerts.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Mes finances](https://fdittgen-png.github.io/deskilo/#/money).
2. Touchez **Alertes financières**, la ligne tout en haut. Le nombre sur la cloche indique combien d'alertes attendent.
3. Lisez la liste : les demandes que vous devez confirmer viennent en premier, puis les événements financiers.

**Bon à savoir**

- C'est la vue habituelle des alertes de [Événements](https://fdittgen-png.github.io/deskilo/#/events), déjà filtrée sur l'argent.
- Les paiements, dépenses et demi-journées supplémentaires que vous avez soumis apparaissent ici tant qu'ils attendent une confirmation, avec le nom de la personne qui les a validés ou refusés.
- La ligne apparaît quand la fonction **Onglet Événements** est activée.

**Voir aussi:** [Approuver ou refuser une dépense](#approuver-ou-refuser-une-dépense)

<!-- anchor: user.money.reports -->
### Les rapports : aperçu rapide, téléchargement, partage

**Public:** Membre

Vous voulez un document sur votre propre argent, à lire, à garder ou à envoyer à votre comptable.

<p><img src="images/user-money-reports.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Mes finances](https://fdittgen-png.github.io/deskilo/#/money) et choisissez **Documents**.
2. Choisissez le mois avec les flèches, pour les rapports qui dépendent d'un mois.
3. Touchez un rapport : **Mes conditions**, **Rapport des paiements**, **Rapport de consommation** ou **Relevé du mois (PDF)**.
4. Choisissez **Aperçu rapide**, **Télécharger le PDF** ou **Partager le PDF**.

<p><img src="images/user-money-reports-actions.fr.b8fa17aa9.jpg" width="280"></p>

**Bon à savoir**

- Les trois mêmes choix apparaissent sur chaque rapport et chaque facture.
- **Aperçu rapide** affiche le document à l'écran sans rien enregistrer.
- Un rapport que vous ne voyez pas n'est pas activé dans votre espace.

**Voir aussi:** [Vos factures](#vos-factures) · [Vos conditions négociées](#vos-conditions-négociées)

<!-- anchor: user.money.negotiation -->
### Vos conditions négociées

**Public:** Membre

Vous voulez savoir si vous payez le tarif de l'espace ou un prix convenu rien que pour vous.

<p><img src="images/user-money-negotiation--card.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Mes finances](https://fdittgen-png.github.io/deskilo/#/money) et choisissez **Documents**.
2. Lisez **Mes conditions négociées**. Vos prix se présentent en trois groupes : **Chaque mois** est ce que vous devez tous les mois, **Seulement à l’usage** est ce que coûte une demi-journée au-delà de votre part, un service, un forfait ou une place, et quand, **Compris** est ce que vous avez sans payer plus. **Mes conditions** imprime les mêmes groupes ; son titre est **Aperçu des prix** tant qu'aucun accord n'est confirmé, puis **Accord**.
3. Touchez **Qui peut voir ceci** pour savoir qui peut lire vos prix.

**Bon à savoir**

- « Vous êtes au tarif de l'espace » signifie qu'aucun accord ne s'applique ; les prix sont ceux de l'espace. **Non fixé** signifie que personne n'a encore fixé ce prix.
- Quand un accord s'applique, la carte indique depuis quel jour, et vos propres prix remplacent le tarif.
- Un accord proposé pour vous attend « en attente de validation » et ne s'applique qu'une fois validé.
- Un nouvel accord confirmé qui commence plus tard est annoncé sous les prix, avec son jour. Jusque-là, les prix affichés s'appliquent.
- Vous ne pouvez pas modifier un accord ici ; c'est un administrateur qui le propose. Voir [Négociation tarifaire](#négociation-tarifaire).

**Voir aussi:** [Lire votre relevé](#lire-votre-relevé)

<!-- anchor: user.money.documents.library -->
### Ouvrir un document de la bibliothèque

**Public:** Membre

Vous voulez les statuts, un guide ou les comptes que votre espace a partagés.

**Étapes**

1. Ouvrez [Mes finances](https://fdittgen-png.github.io/deskilo/#/money), choisissez **Documents** et touchez **Bibliothèque de documents**, ou allez directement à [Bibliothèque de documents](https://fdittgen-png.github.io/deskilo/#/documents).
2. Trouvez votre document dans sa catégorie : **Statuts et juridique**, **États financiers**, **Comptes rendus**, **Guides et manuels** ou **Autres documents**.
3. Touchez-le. Il s'ouvre dans votre navigateur depuis l'endroit où il est stocké.

**Bon à savoir**

- Vous ne voyez que les documents que votre rôle peut lire ; un cadenas marque ceux réservés aux **Admins et propriétaires** ou aux **Propriétaires uniquement**.
- La bibliothèque contient des liens. Qui peut ouvrir le fichier se décide là où il est stocké, pas dans DesKilo.
- Les administrateurs qui en ont l'autorisation ajoutent et retirent des documents ; voir [Titre du document](#intitulé-du-document).

**Voir aussi:** [Les rapports](#les-rapports--aperçu-rapide-téléchargement-partage)

<!-- anchor: user.money.expense -->
### Soumettre une dépense

**Public:** Membre

Vous avez payé quelque chose pour l'espace et vous voulez que l'espace vous rembourse.

<p><img src="images/user-money-expense.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Mes finances](https://fdittgen-png.github.io/deskilo/#/money), choisissez **Paiements** et touchez **Soumettre une dépense**.
2. Saisissez le **Montant**.
3. Choisissez une **Catégorie** : **Café et cuisine**, **Équipement**, **Fournitures** ou **Autre**.
4. Écrivez une **Description**.
5. Si vous avez acheté quelque chose que les membres utiliseront, activez **C'est une fourniture pour l'espace** (l'option apparaît quand votre espace a activé **Fournitures via les dépenses**) et indiquez l'article, la quantité et le prix unitaire.
6. Touchez **Soumettre pour confirmation**.

**Bon à savoir**

- Vous voyez « Dépense soumise — en attente d'approbation ». La dépense ne compte qu'une fois confirmée.
- Une fourniture confirmée est mise en rayon comme un service : les membres qui l'utilisent la paient.
- Dans un espace assujetti à la TVA où **TVA déductible** est activée, choisissez la **TVA sur cette dépense** et la **Part déductible (%)** — 100 % sauf si une partie de la dépense est privée ou sert une activité exonérée. Une fois la dépense approuvée, sa TVA déductible est retranchée sur la déclaration de TVA du mois de l'approbation. Activez **Une immobilisation** pour un équipement que l'espace garde et amortit : sa TVA est déclarée sur sa propre ligne (ligne 19 de la CA3). Une dépense programmée pose la même question une fois, et chaque échéance la reprend.
- Ce que vous avancez régulièrement a sa propre entrée, **Dépenses programmées**, à côté de ce bouton. Ce que l'entreprise paie régulièrement à un fournisseur se saisit sous [Coûts récurrents](#coûts-récurrents).

**Voir aussi:** [Approuver ou refuser une dépense](#approuver-ou-refuser-une-dépense)

<!-- anchor: user.money.expenses.vat -->
### La TVA d'une dépense

**Public:** Membre · Administrateur·rice · Propriétaire

Une dépense contient de la TVA, et vous voulez que l'espace en déduise la bonne part.

**Étapes**

1. Dans le formulaire de dépense, ou dans **Dépenses programmées**, choisissez la **TVA sur cette dépense** : un taux, ou **Sans TVA**.
2. Saisissez la **Part déductible (%)** : 100, sauf si une partie de la dépense est privée ou sert une activité exonérée.
3. Activez **Une immobilisation** pour un équipement que l'espace garde et amortit.
4. Pour un service acheté à l'étranger sans TVA de votre pays, activez **Acheté auprès d'un fournisseur à l'étranger**. Le montant saisi est alors la base : l'espace doit l'impôt sur les acquisitions sur ce montant et en déduit sa part.

**Bon à savoir**

- Les champs apparaissent quand l'espace est assujetti à la TVA et que **TVA déductible** est activée.
- **Acheté auprès d'un fournisseur à l'étranger** n'apparaît que si la déclaration de votre pays a une case pour cet impôt, par exemple le décompte suisse (chiffre 383).
- Une dépense programmée pose la question une fois, et chaque occurrence reprend la réponse.
- La TVA déductible compte dans le mois où la dépense est approuvée.

**Voir aussi:** [Soumettre une dépense](#soumettre-une-dépense) · [Le décompte suisse : chiffres 205 et 383](#le-décompte-suisse--chiffres-205-et-383)

<!-- anchor: user.money.expense.approve -->
### Approuver ou refuser une dépense

**Public:** Administrateur·rice · Propriétaire

Une dépense attend et vous décidez si l'espace la paie.

<p><img src="images/user-money-expense-approve.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Événements](https://fdittgen-png.github.io/deskilo/#/events), ou touchez **Alertes financières** dans [Mes finances](https://fdittgen-png.github.io/deskilo/#/money).
2. Cherchez sous **À décider** la ligne qui indique le montant et le membre.
3. Touchez **Accepter** pour la confirmer, ou la croix pour **Refuser**.

**Bon à savoir**

- Certaines dépenses demandent plus d'une validation. La ligne indique combien sont faites, par exemple « 1/2 validations ».
- Qui peut valider, et combien de validations sont nécessaires, se règle dans les [Règles de validation](#règles-de-validation-domaine-par-domaine).
- Chaque décision reste sur la ligne : qui a confirmé ou refusé, et quand. Le membre voit le résultat.
- **Alertes financières** dans Finances n'apparaît que lorsque la fonction **Onglet Événements** est activée.

**Voir aussi:** [Les alertes financières](#les-alertes-financières)

<!-- anchor: user.money.sales -->
### La page Ventes

**Public:** Administrateur·rice · Propriétaire

Vous voulez trouver au même endroit tout ce que l'espace vend et facture.

<!-- image: user-money-sales -->

**Étapes**

1. Ouvrez [Ventes](https://fdittgen-png.github.io/deskilo/#/money/sales), ou touchez **Ventes** dans [Mes finances](https://fdittgen-png.github.io/deskilo/#/money).
2. Touchez **Services** pour changer ce que les membres peuvent acheter. La ligne apparaît si vous pouvez gérer les services.
3. Touchez **Factures** pour émettre et suivre les factures.
4. Touchez **Pass invités** pour les pass vendus à l'accueil, si l'espace en vend.
5. Touchez **Registre des factures** pour la liste de toutes les factures émises, ou **Tarifs et forfaits** pour changer les prix. **Tarifs et forfaits** apparaît si vous pouvez gérer les règles de facturation.

**Bon à savoir**

- Chaque ligne ouvre l'écran qu'elle a toujours ouvert, avec les mêmes droits. La page ne fait que les rassembler.
- La page apparaît quand la facturation est activée dans l'espace et que vous êtes administrateur·rice.

**Voir aussi:** [La facturation en un coup d'œil](#la-facturation-en-un-coup-dœil) · [La page Achats et Ajouter un achat / une dépense](#la-page-achats-et-ajouter-un-achat--une-dépense)

<!-- anchor: user.money.guest-passes -->
### Vendre et révoquer un pass invité

**Public:** Administrateur·rice · Propriétaire

Un invité qui n'est pas membre prend une place pour une journée ou quelques heures, paie à l'accueil et reçoit une facture.

<p><img src="images/user-money-guest-passes--sale.en.b37e2c0fb.jpg" width="280"></p>

*Pass vendus*

<details>
<summary>Capture complète (en anglais)</summary>

<p><img src="images/user-money-guest-passes.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Étapes**

1. Ouvrez [Pass invités](https://fdittgen-png.github.io/deskilo/#/money/guest-passes), ou **Pass invités** sur la page [Ventes](https://fdittgen-png.github.io/deskilo/#/money/sales).
2. La première fois, touchez **Ajouter un pass** : son **Nom**, **Par jour** ou **Par heure**, le **Prix par unité**, et **En vente**.
3. Touchez **Vendre un pass**, choisissez le **Pass** et la **Place**, les jours (**De**, **À**) et le nom et le contact de l'invité, et cochez **Payé à l'accueil** s'il a payé.
4. **Pass vendus** liste chaque pass avec ce qui a été **Utilisé**. Pour reprendre des pass, sélectionnez-les et touchez **Révoquer**, puis confirmez.

**Bon à savoir**

- L'invité ne devient pas membre ; son nom et son contact sont imprimés sur la facture.
- Révoquer annule les réservations qui n'ont pas encore commencé. Les jours déjà commencés restent, et aucun argent ne bouge : corrigez la facture de l'invité sur sa page s'il doit être remboursé.
- **Révoqués, facture non corrigée** liste les pass révoqués dont la facture attend encore sa correction ; **Ouvrir la facture** vous y mène.
- Un pass à l'heure vaut pour une journée ; un pass à la journée dure de 1 à 31 jours.

**Voir aussi:** [La page Ventes](#la-page-ventes) · [Suivre une facture](#suivre-une-facture)

<!-- anchor: user.money.purchases -->
### La page Achats et Ajouter un achat / une dépense

**Public:** Membre · Administrateur·rice · Propriétaire

Vous avez acheté quelque chose pour l'espace, ou un fournisseur a envoyé une facture, et vous voulez l'enregistrer.

<!-- image: user-money-purchases -->

**Étapes**

1. Ouvrez [Achats](https://fdittgen-png.github.io/deskilo/#/money/purchases), ou touchez **Achats** dans [Mes finances](https://fdittgen-png.github.io/deskilo/#/money).
2. Touchez **Ajouter un achat / une dépense**.
3. Si vous pouvez saisir les factures fournisseur, répondez à **Qui a payé ?** :
   - **J'ai payé moi-même** : le formulaire de dépense s'ouvre. Une fois la dépense approuvée, l'espace vous la doit.
   - **Pas encore payé** : une facture fournisseur que l'espace doit encore payer.
   - **L'espace a déjà payé** : saisissez la facture. Une fois approuvée, enregistrez son paiement depuis **À payer**.
   - **Avoir d'un fournisseur** : le fournisseur reprend une partie d'une facture. Voir [Enregistrer l'avoir d'un fournisseur](#enregistrer-lavoir-dun-fournisseur).
4. Remplissez le formulaire qui s'ouvre et enregistrez-le.

**Bon à savoir**

- Sans le droit de saisir les factures fournisseur, la question est sautée et le formulaire de dépense s'ouvre.
- Les autres boutons de la page ouvrent **Fournisseurs**, **Achats** (la liste des pièces d'achat), les [coûts récurrents](#coûts-récurrents), le bail, l'équipement et les salles louées, chacun quand l'espace s'en sert.
- **Achats** liste les factures fournisseur et les justificatifs que les membres ont payés pour l'espace, une pièce chacun. Les onglets sont **Documents** et **À payer**.

**Voir aussi:** [Soumettre une dépense](#soumettre-une-dépense) · [Une facture fournisseur, de la saisie à l'approbation](#une-facture-fournisseur-de-la-saisie-à-lapprobation)

<!-- anchor: user.money.purchases.bills -->
### Une facture fournisseur, de la saisie à l'approbation

**Public:** Administrateur·rice · Propriétaire

Un fournisseur a envoyé une facture et vous voulez que l'espace la doive, avec l'approbation d'une seconde personne.

**Étapes**

1. Après une livraison, ouvrez la commande et touchez **Saisir la facture du fournisseur** : le formulaire s'ouvre avec les lignes de la commande. Sans commande, touchez **Ajouter une facture fournisseur** dans **Achats**, ou passez par **Ajouter un achat / une dépense**.
2. Remplissez le formulaire : voir [Remplir une facture fournisseur](#remplir-une-facture-fournisseur).
3. Touchez **Enregistrer le brouillon**. La page de la facture indique : « Un brouillon : envoyez-le pour approbation une fois complet. »
4. Touchez **Envoyer pour approbation**.
5. Une autre personne ouvre [Factures fournisseurs à approuver](https://fdittgen-png.github.io/deskilo/#/money/purchases/approvals) et touche **Approuver**, ou **Refuser** en donnant la raison. Vous travaillez seul ? Ouvrez-la vous-même.
6. Une fois approuvée, la facture est due au fournisseur jusqu'à son paiement.

**Bon à savoir**

- Une facture a besoin de son fournisseur, de sa date et d'un montant avant d'être envoyée. Jusque-là, vous pouvez la corriger : voir [Modifier une facture en brouillon](#modifier-une-facture-en-brouillon).
- Le bouton de la page de la commande est là dès que de la marchandise a été acceptée et tant qu'aucune facture ne nomme la commande.
- Une autre personne décide d'une facture que vous avez saisie ou envoyée : sa page montre **En attente de :** et les noms de celles qui le peuvent.
- Si personne d'autre ne peut décider, c'est vous : le bouton indique **Approuver (vous êtes la seule personne à pouvoir le faire)**. Une personne invitée qui n'a pas encore rejoint l'espace, un membre en pause et un membre sans compte de connexion ne comptent pas. La décision reste sur la page de la facture, sous **Décidé par la seule personne qui le pouvait**, et dans les événements. Dès qu'une deuxième personne peut décider, votre prochaine facture l'attend.
- Sur un côté test qui n'a jamais été réel, le propriétaire approuve et paie seul sa propre facture, même si une autre personne le pouvait. La page dit qui déciderait du côté réel : voir [À quoi sert un espace de test](#à-quoi-sert-un-espace-de-test).
- **Vous l'autoriser jusqu'à un montant**, sur une facture en attente, ouvre le réglage **Une seule personne peut approuver une facture de moins de**. En dessous, vous décidez de vos propres factures, avoirs et remboursements, si vous en avez le droit. Un montant dans une autre devise compte au taux de change qu'une autre personne a enregistré pour lui ; sinon, une autre personne décide. 0 conserve la règle selon laquelle une autre personne décide. Refuser la vôtre demande toujours une autre personne, sauf si vous êtes la seule.
- Un mot dit où en est la facture, sur sa page et dans la liste : voir [Où en est une facture fournisseur](#où-en-est-une-facture-fournisseur).
- Une facture qui demande plus que les marchandises acceptées est **En attente** une fois approuvée. Quand le fournisseur la corrige, touchez **Enregistrer l'avoir** sur sa page : voir [Enregistrer l'avoir d'un fournisseur](#enregistrer-lavoir-dun-fournisseur).
- Saisir une facture demande **Saisir les factures fournisseur**. La décider demande **Approuver les dépenses**.

**Voir aussi:** [Ce que l'espace doit : À payer](#ce-que-lespace-doit--à-payer) · [Soldes des fournisseurs](#soldes-des-fournisseurs)

<!-- anchor: user.money.purchases.bill-state -->
### Où en est une facture fournisseur

**Public:** Administrateur·rice · Propriétaire

Vous voulez voir d'un coup d'œil ce qu'attend une facture fournisseur, et faire l'étape suivante.

**Étapes**

1. Ouvrez [Achats](https://fdittgen-png.github.io/deskilo/#/money/purchases) et touchez **Achats**. La colonne **État** dit où en est chaque facture ; sur un téléphone, l'état est sur la carte de la facture.
2. Touchez la facture. La première ligne de sa page dit le même état, avec l'étape suivante en dessous.
3. Faites ce que demande l'état, comme l'indique le tableau.

| État | Ce qu'il signifie | Ce qu'il faut faire |
|---|---|---|
| **Brouillon** | La facture n'est pas encore envoyée. | Touchez **Modifier** pour la corriger, puis **Envoyer pour approbation**. |
| **En attente d'approbation** | Une autre personne décide. La page nomme qui le peut. | Qui le peut touche **Approuver** ou **Refuser**. |
| **En attente** | La facture diffère des marchandises acceptées, et rien n'est payé tant que vous n'avez pas décidé. | Touchez le bouton qui commence par **Débloquer et devoir** et donnez la raison : le montant entier est alors dû. Ou touchez **Enregistrer l'avoir**. |
| **À payer** | Vous lisez ce qu'il reste et l'échéance. | Touchez **Enregistrer le paiement**. |
| **Payée** | Il ne reste rien. Vous lisez le jour du dernier paiement. | Rien. |
| **Réglée par avoir** | Il ne reste rien, et un avoir a réglé le reste. | Rien. Ce que le fournisseur vous doit encore peut payer sa prochaine facture. |

**Quand le fournisseur vous doit de l'argent.** Un avoir peut reprendre plus que ce qu'il restait de sa facture. La prochaine facture de ce fournisseur à l'état **À payer** le dit alors, par exemple « Atelier Plume vous doit 97,59 € ». Touchez **L'utiliser pour cette facture**, vérifiez le montant et confirmez. La page dit ce qu'il reste ensuite à payer, et ce que le fournisseur vous doit encore.

**Bon à savoir**

- Rien n'est réglé avant votre confirmation, et vous pouvez n'utiliser qu'une partie de l'avoir. De plusieurs avoirs, le plus ancien est proposé d'abord, un à la fois. Un avoir paie les factures dans sa propre devise.
- Une facture payée en partie reste **À payer** et dit ce qu'il reste.
- Un avoir utilisé par erreur se reprend comme un paiement, avec **Annuler**.
- Débloquer une facture demande **Approuver les dépenses**, enregistrer un avoir **Saisir les factures fournisseur**, et payer ou utiliser un avoir **Enregistrer les paiements aux membres**.

**Voir aussi:** [Une facture fournisseur, de la saisie à l'approbation](#une-facture-fournisseur-de-la-saisie-à-lapprobation) · [Ce que l'espace doit : À payer](#ce-que-lespace-doit--à-payer)

<!-- anchor: user.money.purchases.bill-form -->
### Remplir une facture fournisseur

**Public:** Administrateur·rice · Propriétaire

Vous avez le papier du fournisseur devant vous et vous voulez enregistrer ce qu'il facture, ainsi que la TVA que l'entreprise peut déduire.

**Étapes**

1. Choisissez le **Fournisseur**.
2. Saisissez le **Numéro de facture** et la **Date de la facture** inscrits sur le papier.
3. Si la facture règle une commande, choisissez-la sous **Bon de commande**. Ses lignes sont remplies pour vous.
4. Saisissez le **Total TTC** de la ligne.
5. Choisissez le taux sous **TVA sur cette dépense**, ou **Sans TVA**.
6. Sous **À quoi cela sert-il ?**, dites pourquoi vous l'avez acheté : par exemple **Usage courant**, **Prestation achetée**, **Marchandises à revendre** ou **Équipement durable**.
7. Si une partie de la TVA ne peut pas être déduite, touchez **Plus de détails sur cette ligne** et baissez la **Part déductible (%)**.
8. Touchez **Ajouter une ligne** pour chaque autre chose inscrite sur le papier.
9. Comparez **TVA** et **Total**, sous les lignes, avec le papier.
10. Choisissez la **Catégorie**, vérifiez l'**Échéance** et touchez **Enregistrer le brouillon**.

**Bon à savoir**

- **Ce que l'application propose.** Le taux de TVA, la part déductible et l'usage viennent de la commande, de l'article, de la dernière facture de ce fournisseur ou de la catégorie. Ce que vous choisissez vous-même reste, même si vous changez ensuite autre chose. Pour un fournisseur à l'étranger, seule la commande ou une facture précédente propose un taux ; sinon, choisissez-le vous-même.
- **Ce qui est déduit.** La phrase sous une ligne donne son taux, sa TVA et la part de cette TVA qui est déductible. Une facture dont une ligne n'a pas de taux de TVA ne déduit rien tant que sa TVA n'est pas indiquée : voir [Les factures absentes de la déclaration de TVA](#les-factures-absentes-de-la-déclaration-de-tva).
- **Plus de détails sur cette ligne** contient aussi **Dont taxe**, pour un papier qui diffère d'un centime, la **Description**, l'**Article acheté** avec sa quantité et son unité, et **Où imputer le coût**. Les deux derniers sont là quand l'entreprise s'en sert.
- **La commande.** Les montants partent de ce que la marchandise acceptée laisse à facturer, factures précédentes déduites ; tant que rien n'est accepté, du total de la commande. Corrigez-les d'après le papier. Les lignes que vous aviez saisies restent à côté de celles de la commande : supprimez ce qui serait compté deux fois. Sous **Comparaison avec la commande**, une ligne qui facture plus que l'accepté propose **Reprendre la quantité acceptée**.
- **L'échéance** est calculée d'après la date de la facture et le délai de paiement du fournisseur, sinon le délai habituel de l'entreprise. Un jour que vous saisissez vous-même reste.
- Une entreprise sans TVA ne voit ni taux, ni part, ni total de TVA.
- **Les jours d'une facture.** Depuis un prélèvement, le formulaire dit quand la banque a payé, par exemple **Payée le 3 janvier 2027, par la banque**. Ce n'est pas encore la date de la facture : saisissez la **Date de la facture**, ou touchez **La facture porte la même date**. Sans sa date, la facture reste un brouillon ; en attendant, vous pouvez noter son arrivée sous **Reçue le**.
- **Cela revient régulièrement** fait d'une facture un coût récurrent de son fournisseur : voir [Coûts récurrents](#coûts-récurrents).

**Voir aussi:** [La catégorie d'une facture fournisseur](#la-catégorie-dune-facture-fournisseur) · [Catégories de dépenses](#catégories-de-dépenses) · [Enregistrer une livraison](#enregistrer-une-livraison)

<!-- anchor: user.money.purchases.bill-draft -->
### Modifier une facture en brouillon

**Public:** Administrateur·rice · Propriétaire

Vous avez enregistré une facture fournisseur et vous voulez la corriger avant de l'envoyer pour approbation.

**Étapes**

1. Ouvrez le brouillon dans **Achats** et touchez **Modifier**. Le formulaire montre tout ce que vous avez enregistré.
2. Corrigez ce qui est faux et touchez **Enregistrer le brouillon**.
3. Touchez **Envoyer pour approbation** quand la facture est complète.

**Bon à savoir**

- **Quelqu'un d'autre a modifié le brouillon entre-temps.** Rien n'est enregistré, et le formulaire le dit. Vos saisies sont toujours là : notez ce dont vous avez besoin, touchez **Recharger et abandonner mes saisies** et saisissez-le de nouveau.
- **Quelqu'un a envoyé le brouillon entre-temps.** Ce n'est plus un brouillon : le formulaire se ferme et indique que vos saisies n'ont pas été enregistrées.
- **Une facture sans date n'est pas envoyée.** L'application indique que la date manque. Touchez **Modifier**, saisissez la **Date de la facture** inscrite sur le papier, enregistrez et envoyez de nouveau la facture.
- Seul un brouillon peut être modifié, et cela demande **Saisir les factures fournisseur**.

**Voir aussi:** [Une facture fournisseur, de la saisie à l'approbation](#une-facture-fournisseur-de-la-saisie-à-lapprobation) · [Remplir une facture fournisseur](#remplir-une-facture-fournisseur)

<!-- anchor: user.money.purchases.delivery -->
### Enregistrer une livraison

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Les marchandises d’une commande sont arrivées ; vous voulez dire ce qui est arrivé et l’avoir en stock.

**Étapes**

1. Ouvrez la commande envoyée et touchez **Enregistrer une réception**.
2. Si tout est arrivé comme commandé, vérifiez le jour sous **Arrivé le** et touchez **Enregistrer la livraison**. C’est tout.
3. Sinon, touchez **Quelque chose est différent**. Chaque ligne montre ce qui a été commandé ; saisissez sous **Arrivé** ce qui est arrivé et sous **Refusé** ce que vous en avez refusé, avec la raison.
4. Pour un autre emplacement, un lot ou un autre coût d’une ligne, touchez **Autre emplacement, lot ou coût**.

**Bon à savoir**

- **Des marchandises achetées et rapportées par vous-même** ne demandent pas de commande préalable : sous **Nouvelle commande**, choisissez le fournisseur, les articles et les quantités, puis touchez **Déjà là**. La commande est enregistrée et marquée comme envoyée, sans e-mail, et ce formulaire s’ouvre. Si vous le fermez, la commande attend sa livraison.
- **Une commande que vous avez déjà passée**, par téléphone ou dans la boutique du fournisseur : terminez le formulaire par **Enregistrer et marquer comme envoyée**. La commande est enregistrée et marquée comme envoyée en une seule étape, sans e-mail, et sa page s’ouvre. Si le marquage échoue, le brouillon est conservé et la page dit pourquoi : touchez-y **Marquer comme envoyée**.
- Une ligne d’une nouvelle commande commence avec l’unité, le prix et la TVA d’achat de l’article ; pour un fournisseur à l’étranger, vous choisissez la TVA. **Dernier prix payé** montre le prix de la dernière facture. Si vous changez le prix, **Retenir pour ce fournisseur** le garde pour la prochaine commande dès que celle-ci est envoyée. Une entreprise non assujettie à la TVA ne se voit demander aucun taux : le prix d’une ligne est ce qu’elle paie, taxe comprise.
- Est accepté ce qui est arrivé, moins ce qui est refusé. Les marchandises refusées n’entrent jamais en stock.
- **Mettre les marchandises en stock** est activé quand l’entreprise tient en stock un article de la commande. Les marchandises vont à l’emplacement habituel de chaque article, au prix de la commande. Désactivez-le pour n’enregistrer que la livraison.
- **La TVA que vous ne pouvez pas déduire** fait partie du coût de ces marchandises. Douze sachets à 6,35 font 76,20 hors TVA ; une fois approuvée la facture du fournisseur avec 4,19 de cette TVA, ils coûtent 80,39. La facture doit appartenir à la commande et nommer l’article. Un coût que vous avez saisi vous-même, et un prix qui comprend déjà la TVA, restent tels quels.
- **Emplacement pour toute la livraison** envoie chaque ligne au même emplacement. Avec un seul emplacement, le champ n’apparaît pas.
- Une commande dans une autre devise n’a pas de coût connu : saisissez le total dans votre devise, ou laissez-le.
- Si la connexion se coupe pendant l’enregistrement, le formulaire dit que la livraison est peut-être enregistrée. Touchez **Vérifier** : la commande est relue.
- La page de la commande montre chaque article une fois : ce qui est commandé, reçu, refusé et en stock, son prix et son total hors TVA, ou taxe comprise si l’entreprise n’est pas assujettie à la TVA. Touchez la quantité en stock pour voir où sont allées les marchandises.
- Un brouillon n’a pas encore de numéro. Il indique le jour où il a été commencé, ses lignes et son total, pour distinguer deux brouillons.
- Dès que des marchandises sont acceptées et qu’aucune facture ne nomme la commande, **Saisir la facture du fournisseur** ouvre la facture avec le fournisseur et la commande choisis.
- Une facture enregistrée pour la commande figure sur sa page avec son numéro, son état et son montant, tout comme un avoir. Touchez-la pour l’ouvrir ; **Retour** ramène à la commande. Une facture retirée n’est pas nommée.
- Le fournisseur a facturé des marchandises refusées ? Une fois cette facture approuvée, la commande montre **Enregistrer l'avoir** : voir [Enregistrer l'avoir d'un fournisseur](#enregistrer-lavoir-dun-fournisseur).
- **Ce que deviennent les marchandises que vous refusez.** Si la commande n'est pas liée, le formulaire demande **Que deviennent les marchandises refusées ?** Choisissez **Le fournisseur les livre de nouveau** : cette quantité est de nouveau ouverte sur la commande, et vous la recevez plus tard comme toute autre livraison. Ou choisissez **L'affaire est close**. Vous pouvez changer votre réponse sur la page de la commande : **Elles sont finalement livrées de nouveau** ou **Elles ne viennent plus**. Si la commande est liée, le formulaire ne demande rien : votre fournisseur dit si les marchandises sont livrées de nouveau, et votre commande l'affiche.
- Pour des marchandises qui reviennent, il n'y a ni seconde facture ni avoir. Pour celles qui ne viennent plus, le fournisseur vous doit un avoir si elles ont été facturées.

**Voir aussi:** [Une facture fournisseur, de la saisie à l'approbation](#une-facture-fournisseur-de-la-saisie-à-lapprobation)

<!-- anchor: user.money.purchases.credit-note -->
### Enregistrer l'avoir d'un fournisseur

**Public:** Administrateur·rice · Propriétaire

Un fournisseur reprend une partie d'une facture, par exemple des marchandises que vous avez refusées, et vous voulez que ce qui est dû soit de nouveau juste.

**Étapes**

1. Partez de là où vous êtes. Sur la page d'une facture bloquée, ou de la commande dont les marchandises refusées ont été facturées, touchez **Enregistrer l'avoir**. Pour toute autre facture approuvée, touchez **Ajouter un achat / une dépense** dans **Achats**, choisissez **Avoir d'un fournisseur**, puis le **Fournisseur** et la facture sous **Quelle facture corrige-t-il ?**.
2. Saisissez le **Numéro de l'avoir** et vérifiez la **Date de l'avoir** : les deux figurent sur le papier.
3. Comparez **Ce qui est repris** avec le papier. Les marchandises facturées mais non acceptées sont déjà remplies ; toute autre ligne part de zéro. Corrigez la **Quantité reprise** ou, sur une ligne sans quantité, le **Montant repris, TVA comprise**.
4. Lisez la dernière ligne. Elle dit ce qu'il restera à payer sur la facture, ou ce que le fournisseur vous devra.
5. Touchez **Enregistrer et imputer**. L'avoir compte aussitôt et sa page s'ouvre. Pour l'imputer plus tard, touchez **Enregistrer le brouillon**.

**Bon à savoir**

- **Vous ne pouvez pas l'imputer vous-même ?** Alors seul **Enregistrer le brouillon** est là, et le formulaire dit qui peut l'imputer. Cette personne ouvre le brouillon dans **Achats** et touche **Appliquer à sa facture**. Enregistrer l'avoir demande **Saisir les factures fournisseur**, l'imputer demande **Approuver les dépenses**.
- **Une facture bloquée** se débloque d'elle-même dès que ce qu'elle facture encore correspond aux marchandises acceptées.
- **Une facture payée** reste payée : le fournisseur vous doit ce que l'avoir reprend. Quand l'argent arrive, choisissez l'avoir sur ce mouvement : voir [Affecter les mouvements bancaires](#affecter-les-mouvements-bancaires).
- **La facture et ses avoirs se nomment l'un l'autre.** La facture les liste sous **Avoirs de cette facture**, chacun comme **Imputé**, **Pas encore imputé** ou **Retiré** ; l'avoir nomme la facture qu'il corrige. Touchez l'un pour l'ouvrir. Tant qu'un brouillon reprend déjà toutes les marchandises refusées, la commande montre **Ouvrir le brouillon de l'avoir** à la place.

**Voir aussi:** [Une facture fournisseur, de la saisie à l'approbation](#une-facture-fournisseur-de-la-saisie-à-lapprobation) · [Enregistrer une livraison](#enregistrer-une-livraison)

<!-- anchor: user.money.purchases.linked -->
### Une facture d’une entreprise liée

**Public:** Administrateur·rice · Propriétaire

Une entreprise liée qui vous fournit vous envoie sa facture directement. Personne ne la ressaisit : vous la regardez, vous la reprenez, et elle devient un brouillon dans vos achats.

**Étapes**

1. La facture figure sous [Ce qui vous attend](https://fdittgen-png.github.io/deskilo/#/attention), avec son numéro, l’entreprise et le montant. Plusieurs factures y tiennent sur une seule ligne. Dans [Achats](https://fdittgen-png.github.io/deskilo/#/money/purchases), elles attendent sous **Factures d’entreprises liées**.
2. Touchez la facture. La page est remplie avec les lignes, la TVA et l’échéance telles que le vendeur les indique, et le fournisseur est votre propre fiche de cette entreprise.
3. Lisez ce qui est dit en haut : **À vérifier** et **Nouveau compte**, quand il y a quelque chose.
4. Choisissez **Reprendre**. La facture est maintenant un brouillon d’achat, et sa page s’ouvre. De là, elle est envoyée pour approbation et payée comme toute autre facture.

**Bon à savoir**

- **À vérifier** nomme ce qu’il faut regarder : une autre facture avec ce numéro est déjà là, le numéro fiscal n’est pas celui que vous avez enregistré, ou la facture est arrivée deux fois avec des comptes à payer différents. Vous pouvez tout de même reprendre la facture.
- **Nouveau compte.** L’application dit **Nouveau compte. Demandez à … avant de payer** avec le nom de l’entreprise quand vous n’avez encore décidé d’aucune facture de cette entreprise avec ce compte. Demandez par un moyen que vous connaissez déjà, pas avec les coordonnées de la facture. **Écrire** envoie un message à l’entreprise : la facture reste ouverte telle que vous l’avez laissée, et **Ouvrir la conversation** vous y conduit. La fiche du fournisseur n’est pas modifiée. La mention figure aussi sur la page de l’achat jusqu’à son approbation ou son refus.
- **Un avoir** s’ouvre avec la facture qu’il corrige. Si l’application ne trouve chez vous aucune facture approuvée, choisissez-la sous **Quelle facture corrige-t-il ?**. Enregistrez-le ensuite comme dans [Enregistrer l'avoir d'un fournisseur](#enregistrer-lavoir-dun-fournisseur).
- **Reprise une seule fois.** Si quelqu’un a été plus rapide, l’application le dit et ouvre ce brouillon.
- **Sans le droit d’enregistrer des achats** (**Saisir les factures fournisseur**), vous pouvez lire la facture, et une personne qui gère les achats la reprend. Pour la voir, il vous faut **Consulter les finances de l'espace**.
- Rien n’est approuvé, comptabilisé ni payé tout seul, et le vendeur n’apprend pas ce que vous faites de la facture.

**Voir aussi:** [Envoyer une facture directement à une entreprise liée](#envoyer-une-facture-directement-à-une-entreprise-liée) · [Travailler avec une entreprise liée](#travailler-avec-une-entreprise-liée) · [Une facture fournisseur, de la saisie à l'approbation](#une-facture-fournisseur-de-la-saisie-à-lapprobation)

<!-- anchor: user.money.purchases.category -->
### La catégorie d'une facture fournisseur

**Public:** Administrateur·rice · Propriétaire

Vous voulez classer chaque facture fournisseur selon ce qu'elle a payé, pour retrouver ensemble les achats d'un même genre.

**Étapes**

1. Quand vous saisissez une facture, choisissez sa **Catégorie** (facultative) parmi les catégories de dépenses de l'entreprise, ou **Sans catégorie**. Dès que vous choisissez le **Fournisseur**, la catégorie de la dernière facture de ce fournisseur est proposée : « Proposée d'après la dernière facture de ce fournisseur ».
2. Pour retrouver les factures d'un même genre, ouvrez **Achats** et choisissez une **Catégorie** au-dessus de la liste des pièces. **Toutes les catégories** montre de nouveau toutes les pièces.
3. Pour changer la catégorie d'une facture en brouillon, ouvrez-la depuis la liste et choisissez une autre **Catégorie** dans son détail. Seule la catégorie change ; le reste du brouillon reste tel quel.

**Bon à savoir**

- Les catégories sont la même liste que pour les dépenses, tenue dans **Catégories de dépenses**. Sans cette fonction, une facture n'a pas de catégorie et la liste n'a pas de filtre.
- La proposition suit le fournisseur jusqu'à ce que vous choisissiez vous-même une catégorie. Une catégorie retirée depuis cette dernière facture n'est pas proposée.
- Une fois la facture envoyée pour approbation, sa catégorie ne change plus : son détail l'affiche. La changer sur un brouillon demande **Saisir les factures fournisseur**.
- Un brouillon garde une catégorie retirée après qu'elle a été choisie ; une catégorie retirée n'est proposée pour aucune autre facture. Le filtre propose aussi les catégories retirées, pour retrouver les factures plus anciennes classées dessous.

**Voir aussi:** [Catégories de dépenses](#catégories-de-dépenses) · [Une facture fournisseur, de la saisie à l'approbation](#une-facture-fournisseur-de-la-saisie-à-lapprobation)

<!-- anchor: user.money.purchases.to-pay -->
### Ce que l'espace doit : À payer

**Public:** Administrateur·rice · Propriétaire

Vous voulez voir ce que l'espace doit encore, et enregistrer ce qui a été payé.

**Étapes**

1. Dans **Achats**, ouvrez l'onglet **À payer**, ou ouvrez [Trésorerie](https://fdittgen-png.github.io/deskilo/#/money/cash) et touchez **À payer**.
2. Lisez **Dû aux fournisseurs** pour les factures approuvées et **Dû aux membres** pour les remboursements des justificatifs approuvés.
3. Touchez **Enregistrer le paiement** sur une ligne. Saisissez le **Montant versé**, la date (**Payé le**), le **Mode de paiement** et, si vous le souhaitez, une **Référence (facultatif)**.
4. Pour un membre qui doit aussi de l'argent à l'espace, touchez plutôt **Compenser avec une facture**. Choisissez la **Facture** : la créance règle cette facture ouverte au lieu d'être versée.
5. Pour appliquer un avoir fournisseur, touchez **Appliquer à sa facture** sur l'avoir. Pour en saisir un, voir [Enregistrer l'avoir d'un fournisseur](#enregistrer-lavoir-dun-fournisseur).

**Bon à savoir**

- N'enregistrez que de l'argent réellement versé. Le paiement est déclaré par vous ; il n'est pas confirmé par la banque.
- Un paiement erroné n'est jamais supprimé. Touchez **Annuler** et donnez la raison. Un paiement déjà appliqué à une facture ne peut pas être annulé.
- Une compensation garde les ventes et la TVA de la facture ; seul son paiement est expliqué.
- Un avoir s'applique à une facture approuvée du même fournisseur, même en attente ou payée, et ne reprend jamais plus que ce qu'elle a facturé. Ce qui dépasse le montant ouvert, le fournisseur vous le doit: voir [Où en est une facture fournisseur](#où-en-est-une-facture-fournisseur). Une autre personne que celle qui l'a saisi l'applique, et une autre personne que le membre à qui il est dû paie, compense ou annule un remboursement, sauf si personne d'autre ne le peut ou si le montant est inférieur à celui du réglage **Une seule personne peut approuver une facture de moins de**. Ce montant est dans la devise de l'espace ; un remboursement ou un avoir dans une autre devise compte au taux de change qu'une autre personne a enregistré pour lui.
- Dans les paramètres de l'espace, **Une seconde personne enregistre les paiements à partir de** signifie qu'un paiement d'au moins ce montant ne peut pas être enregistré par la personne qui a approuvé la facture qu'il paie. Un montant dans une autre devise compte au taux de change qu'une autre personne a enregistré pour lui ; sinon, une autre personne enregistre le paiement. 0 désactive la règle. Si la personne qui a approuvé est la seule à pouvoir enregistrer des paiements, elle l'enregistre, et cela reste dans les événements.
- Enregistrer un paiement demande **Enregistrer les paiements aux membres** ; une compensation demande **Émettre les factures et rapprocher les paiements**.

**Voir aussi:** [La page Trésorerie](#la-page-trésorerie)

<!-- anchor: user.money.purchases.recurring -->
### Coûts récurrents

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

L'entreprise paie régulièrement un fournisseur, pour l'internet ou une assurance, et vous voulez voir ce qui est attendu à chaque fois.

**Étapes**

1. Ouvrez [Achats](https://fdittgen-png.github.io/deskilo/#/money/purchases) et touchez [Coûts récurrents](https://fdittgen-png.github.io/deskilo/#/money/recurring-costs). La liste montre chaque contrat en cours avec son fournisseur, son prix et la prochaine date attendue. **Terminés** montre ceux qui sont finis.
2. Touchez **Nouveau coût récurrent**. Aucune facture n'est nécessaire.
3. Choisissez le **Fournisseur**, dites de quoi il s'agit, puis saisissez le **Montant** et le jour du premier paiement.
4. Réglez la fréquence sous **Tous les**. Sous **Fin**, dites quand cela s'arrête : **Quand vous y mettez fin**, **Après un nombre de fois** ou **À une date**.
5. Touchez **Programmer**.

**Bon à savoir**

- **Depuis l'endroit où vous êtes.** **Cela revient régulièrement** ouvre le même formulaire avec ce qui y est connu : sur la page d'un fournisseur, dans une facture fournisseur et sur une sortie d'argent de la banque. Une facture approuvée qu'un prélèvement a payée propose **Cela revient chaque mois**.
- **Un premier jour dans le passé.** Le formulaire dit combien d'échéances passées seront attendues une fois enregistré. Vous rapprochez leurs factures ensuite.
- **Un fournisseur avec un contrat en cours.** Depuis une facture, un prélèvement ou le fournisseur, DesKilo demande d'abord s'il s'agit de l'une de ses factures. Touchez le contrat pour la rapprocher, par exemple **Rapprocher de Internet, 24,99 €**, ou **Un autre** pour saisir un second contrat.
- Les loyers ne figurent pas ici : voir [Le bail des locaux](#le-bail-des-locaux) et [Salles louées](#salles-louées). Ce que vous avancez vous-même et qui vous est remboursé est autre chose : voir [Dépenses programmées](#dépenses-programmées).
- Il faut **Saisir les factures fournisseur**, et **Dépenses programmées** activé dans [Fonctionnalités](#un-interrupteur-de-fonctionnalité).

**Voir aussi:** [Rapprocher les factures d'un coût récurrent](#rapprocher-les-factures-dun-coût-récurrent) · [Changer le prix d'un coût récurrent, ou y mettre fin](#changer-le-prix-dun-coût-récurrent-ou-y-mettre-fin)

<!-- anchor: user.money.purchases.recurring-bills -->
### Rapprocher les factures d'un coût récurrent

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Une facture ou un prélèvement est arrivé, et vous voulez qu'il prenne la place de ce que le contrat attendait.

**Étapes**

1. Ouvrez [Coûts récurrents](https://fdittgen-png.github.io/deskilo/#/money/recurring-costs) et touchez le contrat. Sous **Échéances**, chaque échéance est **Attendu**, **En partie rapproché** ou **Rapproché**.
2. Touchez **Rapprocher une facture** sur une échéance. Choisissez la **Facture** et la **Ligne de la facture**, puis saisissez le **Montant couvert**.
3. Si seul le prélèvement est là, ouvrez son mouvement dans [Relevés bancaires](https://fdittgen-png.github.io/deskilo/#/money/bank). Sous **Attendu par un contrat**, choisissez l'échéance qu'il paie, puis touchez **Saisir la facture du fournisseur**.
4. Le formulaire nomme l'échéance. Une fois enregistrée, la facture part en approbation et est rapprochée de cette échéance.

**Bon à savoir**

- Une facture rapprochée remplace ce qui était attendu ; elle n'ajoute jamais un second coût.
- **Ne pas rapprocher de cette échéance** dans le formulaire en fait une facture comme les autres.
- Si la facture a été enregistrée sans être rapprochée, DesKilo le dit. Rapprochez-la sur la page du contrat.
- Une facture qui diffère du prix et un rapprochement erroné se traitent comme pour un loyer : voir [Les échéances de loyer et les factures qui les règlent](#les-échéances-de-loyer-et-les-factures-qui-les-règlent).

**Voir aussi:** [Remplir une facture fournisseur](#remplir-une-facture-fournisseur) · [Affecter les mouvements bancaires](#affecter-les-mouvements-bancaires)

<!-- anchor: user.money.purchases.recurring-change -->
### Changer le prix d'un coût récurrent, ou y mettre fin

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Le fournisseur facture un nouveau prix, ou le contrat est terminé.

**Étapes**

1. Ouvrez [Coûts récurrents](https://fdittgen-png.github.io/deskilo/#/money/recurring-costs) et touchez le contrat.
2. Pour un autre prix, touchez **Nouveau prix**. Saisissez le **Montant** et, sous **Valable à partir du**, le premier jour. Le formulaire dit à partir de quelle échéance le prix compte. Touchez **Enregistrer le nouveau prix**.
3. Pour arrêter le contrat, touchez **Terminer**, choisissez le **Dernier jour** et, si vous le souhaitez, un motif. Touchez de nouveau **Terminer**.

**Bon à savoir**

- Les échéances précédentes gardent leur prix. La page du contrat liste tous les prix sous **Prix**.
- Une échéance déjà rapprochée d'une facture, ou qui a son propre prix, le garde : choisissez un jour plus tardif pour le nouveau prix.
- Ce qui est attendu après le dernier jour disparaît. Les échéances rapprochées d'une facture restent.

**Voir aussi:** [Coûts récurrents](#coûts-récurrents)

<!-- anchor: user.money.purchases.lease -->
### Le bail des locaux

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

L'espace loue ses locaux, et vous voulez enregistrer une seule fois le loyer et les charges qu'il doit, avec leur historique.

<!-- image: user-money-purchases-lease -->

**Étapes**

1. Ouvrez [Achats](https://fdittgen-png.github.io/deskilo/#/money/purchases) et touchez **Bail des locaux**.
2. Touchez **Ajouter un bail**. Un bail s'enregistre en trois étapes. Dans **Les locaux**, choisissez le **Bailleur (un fournisseur)** et écrivez les **Locaux (adresse)**. Ajoutez **Ferme jusqu’au**, **Préavis en mois** et le **Dépôt de garantie** si le bail en prévoit ; le reste est replié sous **Surface et indexation**.
3. Dans **Ce qu’il couvre**, cochez les étages ou les salles que vous louez : voir [Les lieux couverts par un bail](#les-lieux-couverts-par-un-bail).
4. Dans **Début et loyer**, indiquez le **Début**, le **Premier montant** et la fréquence (**Payé**). **Les premières périodes** montrent ce qui sera dû et pour quels jours. Touchez **Activer le bail**, et le bail est en cours. Ou touchez **Enregistrer le brouillon** et terminez un autre jour avec **Continuer le brouillon**.
5. Pour les charges, ou quand le loyer change, touchez **Nouveau montant** sous **Loyer et charges**. Choisissez la **Charge** (**Loyer**, **Provision sur charges** ou **Autre charge**), le **Montant**, la fréquence (**Payé**) et la date de départ (**À partir du**). Il remplace le montant en vigueur de la même charge ; l'ancien reste dans l'historique.
6. Pour mettre fin au bail, touchez **Donner congé**. Saisissez **Congé donné le**, **Le bail se termine le** et **Pourquoi se termine-t-il ?**. Ce qui est encore prévu dans les lieux est alors affiché : voir [Comment les lieux d'un bail sont utilisés](#comment-les-lieux-dun-bail-sont-utilisés).
7. Quand le bailleur facture les charges de l'année, touchez **Régulariser les charges**. Saisissez la période, le **Montant facturé** et le jour de paiement (**Échéance le**).

**Bon à savoir**

- Enregistrez d'abord le bailleur comme fournisseur.
- Après le congé, les montants programmés s'arrêtent au jour de fin du bail. Les échéances déjà présentées sont conservées.
- Une régularisation déduit les provisions payées sur la période : un solde est dû au jour choisi, un excédent est enregistré comme crédit. Une période n'est régularisée qu'une fois.
- Enregistrer le bail demande **Enregistrer le bail des locaux** ; l'espace doit avoir activé **Bail des locaux**.
- **Répartition du loyer**, sur un bail en cours, dit quelle règle partage le loyer entre vos salles, ou qu'aucune ne le fait, que deux règles le visent, ou que la facture nomme elle-même le lieu. C'est lu sur la dernière facture approuvée liée au loyer. Touchez la ligne pour ouvrir la règle, si vous pouvez modifier les règles. Vous voyez la ligne si vous pouvez lire le bail et les chiffres des coûts. Plus dans le [guide du propriétaire](#charges-échéances-et-charges-partagées-dans-lanalyse).

**Voir aussi:** [Les échéances de loyer et les factures qui les règlent](#les-échéances-de-loyer-et-les-factures-qui-les-règlent) · [Soldes des fournisseurs](#soldes-des-fournisseurs)

<!-- anchor: user.money.purchases.lease.places -->
### Les lieux couverts par un bail

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez savoir quelle salle relève de quel bail, et ne jamais louer deux fois la même salle.

**Étapes**

1. Ouvrez [Achats](https://fdittgen-png.github.io/deskilo/#/money/purchases) et touchez **Bail des locaux**. Enregistrez un nouveau bail, ou touchez **Modifier** sur un bail en cours.
2. Sous **Lieux couverts**, cochez ce que vous louez : un étage, une salle, une table ou une place, ou un site entier si vous en avez plusieurs. Un étage comprend toutes ses salles. Si vous n'en louez que certaines, cochez-les, et pas l'étage.
3. Quand un lieu est refusé, la raison s'affiche sous le choix. Si le lieu relève d'un autre bail en cours, décochez-le ici, ou donnez-lui d'abord un dernier jour dans l'autre bail.
4. Quand un lieu quitte un bail en cours, touchez **Modifier** sur le bail, décochez le lieu et choisissez son dernier jour. Il fait partie du bail jusqu'à ce jour inclus.

**Bon à savoir**

- Vous pouvez laisser les lieux de côté et les indiquer plus tard. Le bail est en cours malgré tout.
- Un brouillon ne bloque personne : deux brouillons peuvent indiquer la même salle. Un bail en cours garde ses lieux jusqu'à son dernier jour, et aucun autre bail ne peut les prendre pour les mêmes jours, même en brouillon.
- Indiquer des lieux ne répartit pas le loyer entre eux. Le loyer reste un seul coût du bail.
- Un lieu ajouté à un bail en cours en fait partie à partir d'aujourd'hui. S'il prend la suite d'un lieu qui s'en va, il commence le lendemain.

**Voir aussi:** [Le bail des locaux](#le-bail-des-locaux) · [Comment les lieux d'un bail sont utilisés](#comment-les-lieux-dun-bail-sont-utilisés) · [Salles louées](#salles-louées)

<!-- anchor: user.money.purchases.lease.use -->
### Comment les lieux d'un bail sont utilisés

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez savoir à quoi sert une salle louée, et ce qui y est encore prévu quand le bail se termine.

**Étapes**

1. Ouvrez [Achats](https://fdittgen-png.github.io/deskilo/#/money/purchases) et touchez **Bail des locaux**. Sur un bail en cours qui indique ses lieux, touchez **Comment il est utilisé**. La semaine d'aujourd'hui s'ouvre.
2. Passez à une autre semaine avec les flèches **Semaine précédente** et **Semaine suivante**, ou touchez **Choisir un jour**.
3. Lisez ce qui figure sous chaque lieu : s'il peut être réservé, ses salles de cours, puis les cours et les réservations de la semaine avec le jour et l'heure. **Inutilisé cette semaine** indique que rien n'y est prévu.
4. Touchez **Voir dans le calendrier** pour ouvrir un lieu dans le calendrier, à la même semaine. Vous voyez ce lieu, ce qui en fait partie et les réservations qui le prennent avec elles. Au-dessus des jours figure **Lieu** avec son nom ; touchez sa croix pour revoir tous les lieux.
5. Quand vous avez donné congé, ou retiré un lieu d'un bail en cours, **Ce qui se termine avec lui** s'ouvre. Vous y trouvez les cours, les cours hebdomadaires et les réservations encore prévus dans les lieux après leur dernier jour.

**Bon à savoir**

- Rien n'est annulé et personne n'est prévenu. Vous décidez de la suite pour les cours et les réservations.
- Ce qu'un autre bail en cours, ou un autre lieu de ce bail, couvre encore ne figure pas dans la liste. Un brouillon ne couvre rien.
- Vous pouvez relire la liste sous **Comment il est utilisé**, en dessous des lieux.
- Si le congé attend une décision, vous voyez la liste pour la fin demandée. Le bail continue tant que le congé n'est pas accepté.
- Vous ne voyez pas ici qui a réservé, seulement le lieu et l'heure.
- La page d'un lieu indique le bail qui le couvre, et son dernier jour s'il y en a un. Seules les personnes qui peuvent lire le bail le voient.

**Voir aussi:** [Le bail des locaux](#le-bail-des-locaux) · [Les lieux couverts par un bail](#les-lieux-couverts-par-un-bail) · [Filtrer le Calendrier](#filtrer-le-calendrier)

<!-- anchor: user.money.purchases.commitments -->
### Les échéances de loyer et les factures qui les règlent

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Le bail ou une salle louée attend un loyer chaque mois, et vous voulez rapprocher chaque mois de la facture du bailleur, sans compter le coût deux fois.

**Étapes**

1. Dans **Bail des locaux** ou **Salles louées**, touchez **Échéances**.
2. Lisez chaque mois : **Attendu**, **En partie rapproché** ou **Rapproché**.
3. Touchez **Rapprocher une facture** sur un mois. Choisissez la **Facture** et la **Ligne de la facture**, puis saisissez le **Montant couvert**.
4. Si la facture diffère de ce que le mois attend, touchez **Accepter l'écart** et écrivez **Pourquoi la facture diffère**.
5. Un rapprochement erroné s'annule avec **Annuler** et sa raison.

**Bon à savoir**

- Une facture rapprochée d'un mois remplace l'attente de ce mois ; elle n'ajoute jamais un second coût.
- Seules les factures fournisseur du bailleur, en attente ou approuvées, se rapprochent, jusqu'à ce que le mois attend encore.
- Un écart accepté part aux validateurs : rien ne change avant leur décision.

**Voir aussi:** [Le bail des locaux](#le-bail-des-locaux) · [Salles louées](#salles-louées)

<!-- anchor: user.money.purchases.rented-rooms -->
### Salles louées

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

L'espace loue des salles à un bailleur, et vous voulez que les membres ne les réservent que pendant la location, et seulement ceux que vous choisissez.

<!-- image: user-money-purchases-rented-rooms -->

**Étapes**

1. Dans le plan, ouvrez **Réservable en entier** sur l'étage et activez **Cet étage nous est loué par quelqu’un d’autre** ; ou activez-le dans **Salles louées**, sous **Étages**. Ses salles ne se réservent alors que dans une location.
2. Ouvrez [Achats](https://fdittgen-png.github.io/deskilo/#/money/purchases), touchez **Salles louées**, puis **Louer cette salle** sur une salle.
3. Choisissez le **Bailleur**, le **Premier jour** et, si la location se termine, le **Dernier jour (facultatif)**. Saisissez le **Coût mensuel pour l'espace** et le **Tarif par demi-journée pour un membre (facultatif)**.
4. Choisissez qui peut réserver : **Ouverte à tous les membres**, ou **Aussi ouverte à ces membres**, **Aussi ouverte à ces rôles** ou **Aussi ouverte à ces formules**, chacun avec son propre tarif si vous le souhaitez.
5. Pour louer la salle à vos clients, activez **Louer à des clients**. Le réglage est là quand l'espace loue des lieux à des clients. Vérifiez d'abord votre bail : c'est lui qui dit si le bailleur le permet.
6. Mettez l'**État** sur **Active : réservable** et touchez **Enregistrer**.

**Bon à savoir**

- Une salle louée ne se réserve que pendant sa période de location, et seulement par les personnes choisies. Personne d'autre ne la voit.
- **Louer à des clients** ne montre la salle à personne et ne permet à personne de la réserver soi-même : seule la personne qui met les lieux en location la réserve pour un client, pendant la période de location. Si vous le désactivez, les locations déjà réservées restent ; les nouvelles sont refusées.
- Tant que l'état est **Brouillon : non réservable**, personne ne peut la réserver. Une fois la location **Terminée**, la salle n'est plus réservable jusqu'à une nouvelle location.
- Le coût mensuel apparaît dans **Échéances**, à rapprocher des factures du bailleur.
- Gérer les salles louées demande **Gérer les sites et modifier le plan** ; l'espace doit avoir activé **Salles louées**.

**Voir aussi:** [Les échéances de loyer et les factures qui les règlent](#les-échéances-de-loyer-et-les-factures-qui-les-règlent)

<!-- anchor: user.money.purchases.equipment -->
### Le registre des équipements

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

L'espace a acheté un équipement durable, et vous voulez l'enregistrer et le traiter comme votre expert-comptable le décide.

<!-- image: user-money-purchases-equipment -->

**Étapes**

1. Sur l'achat, classez la ligne comme équipement durable.
2. Ouvrez [Achats](https://fdittgen-png.github.io/deskilo/#/money/purchases), touchez **Équipements** puis **Enregistrer un équipement**. Choisissez la **Ligne d'achat** et donnez le **Nom de l'équipement**.
3. Touchez **Décider du traitement**. Choisissez **Immobiliser comme équipement** ou **Passer en charge**, écrivez le **Fondement de la décision**, et ajoutez **Mise en service le** seulement si vous la connaissez.
4. Pour garder les chiffres de votre expert-comptable, touchez **Valorisations de l'expert-comptable** puis **Importer un fichier** (ou **Saisir un bien**). Vérifiez l'aperçu et touchez **Confirmer**.

**Bon à savoir**

- Chaque équipement montre son état : **En attente de traitement**, **Immobilisé, en service**, **Passé en charge** ou **Sorti de l'actif**.
- Le coût est connu une fois la part de TVA déductible de l'achat qualifiée.
- Les valorisations sont des pièces justificatives : rien n'est comptabilisé à partir d'elles, et un chiffre vide reste inconnu. Un lot ultérieur remplace le précédent et dit pourquoi.
- Enregistrer demande **Saisir les factures fournisseur** ; décider du traitement et les valorisations demandent **Gérer les tarifs et règles de facturation** et **Consulter les finances de l'espace**.

**Voir aussi:** [Une facture fournisseur, de la saisie à l'approbation](#une-facture-fournisseur-de-la-saisie-à-lapprobation)

<!-- anchor: user.money.cash -->
### La page Trésorerie

**Public:** Administrateur·rice · Propriétaire

Vous voulez voir l'argent enregistré en entrée et en sortie, et ce qui reste à payer.

<!-- image: user-money-cash -->

**Étapes**

1. Ouvrez [Trésorerie](https://fdittgen-png.github.io/deskilo/#/money/cash), ou touchez **Trésorerie** dans [Mes finances](https://fdittgen-png.github.io/deskilo/#/money).
2. Touchez **Entrées et sorties par mois** pour les paiements enregistrés, mois par mois.
3. Touchez **À payer** pour ce que l'espace doit encore.
4. Touchez **Relevés bancaires** pour importer un relevé et rapprocher ses lignes, si l'espace s'en sert.

**Bon à savoir**

- La page montre des paiements enregistrés, pas un solde bancaire rapproché.
- Elle apparaît pour les administrateur·rices quand l'état de l'espace ou les achats sont activés.

**Voir aussi:** [Ce que l'espace doit : À payer](#ce-que-lespace-doit--à-payer)

<!-- anchor: user.money.bank.accounts -->
### Comptes bancaires

**Public:** Administrateur·rice · Propriétaire

Un compte bancaire est un seul enregistrement de l'entreprise : le compte dans lequel ses relevés sont importés, quel que soit le nom que lui donnent les fichiers de la banque.

**Étapes**

1. Ouvrez **Réglages**, puis **Données de base**, puis **Comptes bancaires**.
2. Touchez **Ajouter un compte bancaire** et indiquez son **Nom**, son **IBAN**, d'éventuels **Autres identifiants** et les noms sous lesquels il est **Aussi appelé** (un par ligne), sa **Devise** et, si l'entreprise tient sa comptabilité ici, son **Compte comptable**.
3. À l'import d'un relevé, choisissez son compte : un fichier d'un même compte sous deux noms n'importe jamais deux fois un mouvement.

**Bon à savoir**

- **Relevés sans compte** liste les noms sous lesquels des relevés ont été importés et qu'aucun compte ne porte encore. Touchez **Ajouter à un compte** pour ajouter un nom à son compte : ses relevés sont alors de ce compte.
- Un nom, un IBAN ou un identifiant n'appartient qu'à un seul compte.
- Un compte qui ne sert plus est archivé : ses relevés le gardent.

<!-- anchor: user.money.bank.lines -->
### Affecter les mouvements bancaires

**Public:** Administrateur·rice · Propriétaire

Chaque mouvement d'un relevé importé attend qu'une personne dise ce qu'il est. Une suggestion n'est qu'une proposition : rien n'est décidé tant que vous ne l'avez pas confirmée.

**Étapes**

1. Ouvrez [Relevés bancaires](https://fdittgen-png.github.io/deskilo/#/money/bank) et touchez un relevé : ses mouvements sont listés sous **2 · Affecter les mouvements**. La tâche **Rapprocher 17 mouvements bancaires** sous **À traiter**, et **Lignes bancaires à rapprocher** dans la comptabilité, mènent droit à ce travail : si un seul relevé a des mouvements à traiter, il s'ouvre avec ceux-ci en haut et les mouvements traités en dessous. Si plusieurs en ont, ces relevés viennent en premier, chacun avec son nombre à traiter.
2. Argent reçu : touchez le mouvement et choisissez la facture qu'il règle. Les plus probables viennent d'abord, chacune avec sa raison : *Montant égal, numéro dans le texte, 2 jours d'écart*. **Vérifier le paiement** s'ouvre et montre, pour chaque facture, ce qui est dû, ce que ce paiement couvre et ce qui reste dû. Vérifiez et touchez le bouton qui nomme le montant, par exemple **Confirmer 150,00 € pour 2 factures**. Si des factures font ensemble exactement le montant reçu, elles sont déjà choisies. Quand DesKilo est sûr de certains mouvements, un bouton les nomme avec leur total, par exemple **Confirmer les 3 rapprochements sûrs · 1 234,00 €**. Sûr veut dire : le texte de la banque nomme une seule facture ouverte, par son numéro ou sa référence, et le montant est exactement ce qu'elle doit encore. La liste s'ouvre avant que rien ne soit écrit ; décochez ce que vous ne voulez pas et confirmez. Un rapprochement qui échoue est nommé avec sa raison, les autres restent faits, et **Réessayer** n'envoie que ce qui reste.
3. Argent reçu d'un client sans facture pour l'instant : touchez le mouvement, puis **Pas une facture** et **Pas encore de facture : paiement d'un client**, choisissez le **Client** et touchez **Enregistrer le paiement**. Le mouvement se lit alors comme le paiement de ce client, à affecter dans Factures.
4. Un paiement de client en attente d'affectation : touchez-le, puis **Ouvrir Factures** pour l'affecter sous **À faire** à une ou plusieurs factures, **Rapprocher d'une facture** pour régler ici une facture, ou **Reprendre** si ce n'est pas l'argent de ce client.
5. Argent sorti : touchez le mouvement. Choisissez le paiement déjà enregistré comme effectué ou, sous **Factures ouvertes qu'il règle**, la facture du fournisseur. DesKilo montre ce que la facture doit, ce que ce mouvement paie et ce qui reste dû. Touchez le bouton qui nomme le montant, par exemple **Confirmer 300,00 € pour la facture F-2041**. Une facture est suggérée quand l'argent est allé à l'IBAN du fournisseur, ou que le mouvement nomme le fournisseur, et qu'il paie exactement ce qui reste dû.
6. Un mouvement qui ressemble à celui d'un autre relevé : touchez-le et dites **C'est un doublon** ou **Le conserver**.
7. Argent reçu d'un prestataire de paiement : touchez le mouvement, puis **Pas une facture** et **Un versement d'un prestataire est arrivé**. Choisissez le versement et touchez **Le marquer arrivé**. Un versement du même montant est suggéré quand lui seul est attendu dans les jours de la fenêtre de rapprochement.
8. Une sortie d'argent sans facture, comme des frais bancaires : touchez le mouvement, puis **Pas une facture**. Sous **Frais bancaires ou autre charge**, la catégorie **Frais bancaires** et **Sans TVA** sont déjà choisies. Touchez le bouton qui indique le montant, par exemple **Comptabiliser 18,90 € en Frais bancaires** : la charge est dans les livres à la date de la banque. Pour une autre charge, choisissez d'abord sa **Catégorie** ; ajoutez une **Remarque** si vous le souhaitez.
9. Des intérêts, ou un autre encaissement qui ne paie aucune facture : touchez le mouvement, puis **Pas une facture**. Sous **Intérêts ou autre produit**, touchez le bouton qui indique le montant, par exemple **Comptabiliser 4,20 € en Intérêts ou autre produit**. Un produit avec TVA demande une facture : **Ouvrir Factures** vous y mène.
10. Un mouvement semblable à un précédent : en dessous figure *Comme la dernière fois*, avec le jour et ce qu'il était alors, et un bouton qui refait la même chose, par exemple **Comptabiliser 18,90 € en Frais bancaires**. Une seule pression suffit, et rien n'est comptabilisé sans elle. Une charge est ainsi comptabilisée sans TVA. Une catégorie qui n'est plus utilisée est seulement nommée : choisissez-en une autre.
11. Un mouvement que vous ne pouvez pas encore expliquer : touchez-le, puis **Pas une facture** et **Mettre de côté**. **Ce que c'est** indique déjà **À éclaircir**. Écrivez dans la **Remarque** ce que vous devez trouver et touchez **Mettre de côté**. Le mouvement reste à faire et figure avec sa remarque en haut de la liste. Quand vous savez ce que c'est, touchez-le et décidez comme pour tout autre.
12. Un impôt, un virement entre comptes propres ou un mouvement privé : touchez le mouvement, puis **Pas une facture** et **Mettre de côté**. Sous **Ce que c'est**, choisissez **Impôt ou taxe**, **Virement entre comptes propres**, **Privé** ou **Autre**, ajoutez une **Remarque** (nécessaire pour **Autre**) et touchez **Mettre de côté**. La remarque saisie à l'étape précédente est déjà là.
13. Un encaissement déjà déclaré par un client, et que vous avez accepté : touchez le mouvement. Sous **Paiements déclarés par le client**, le paiement du même montant apparaît en premier, avec le jour où il dit avoir payé et le nombre de factures qu'il a réglées ; il est déjà choisi s'il est le seul. Touchez **Confirmer**.
14. Un décaissement qui a remboursé un avoir : touchez le mouvement, choisissez l'avoir sous **Remboursements d'avoirs** et touchez le bouton qui nomme le montant. Un avoir remboursé en plusieurs parts figure une fois pour chaque part : chaque mouvement rembourse une part, et DesKilo montre ce qui reste à rembourser.
15. Un virement entre vos propres comptes : touchez le mouvement qui a quitté un compte. **Un virement entre vos propres comptes ?** propose les mouvements de vos autres comptes du même montant dans les jours de la fenêtre de rapprochement, les virements de la banque d'abord, le premier choisi. Touchez **Les apparier**, ou **Décider autrement** pour passer aux autres choix.
16. De l'argent revenu : touchez le mouvement entrant. **Un paiement revenu ?** propose les paiements sortis du même compte du même montant, le jour le plus proche d'abord, et vient en premier quand le libellé de la banque indique un prélèvement retourné. Remplissez **Pourquoi il est revenu** et touchez **Confirmer le retour**, ou **Décider autrement** pour passer aux autres choix.
17. Argent reçu qu'un fournisseur vous rembourse : touchez le mouvement. **Un fournisseur vous rembourse ?** liste ce que vos fournisseurs doivent encore à la suite de leurs avoirs, ceux du payeur d'abord, chacun avec son montant : *Remboursement de Fibre Nord, avoir GS-7*. Touchez celui qui est remboursé et le mouvement est rapproché, ou **Décider autrement** pour passer aux autres choix. Dans une fenêtre large, les mêmes avoirs figurent à côté du mouvement, au-dessus des factures.
18. Argent sorti pour une facture qui ne peut pas encore être payée : touchez le mouvement. DesKilo nomme la facture de ce fournisseur pour le même montant et dit pourquoi elle attend, par exemple *FN-9, 49,90 €, est bloquée : elle diffère des marchandises acceptées*. Touchez **Ouvrir la facture** pour la lire. Débloquez-la, approuvez-la ou complétez-la dans [Achats](https://fdittgen-png.github.io/deskilo/#/money/purchases), puis confirmez le paiement ici. **Saisir la facture du fournisseur** sert pour une facture que vous n'avez pas encore saisie.
19. Argent sorti pour une facture juste et payée : enregistrez-la depuis le mouvement avec **Saisir la facture du fournisseur**, ou ouvrez le mouvement depuis lequel elle a été saisie, puis touchez **La facture est juste et payée · 793,43 €**. La facture est approuvée et le mouvement en est rapproché. Le bouton est là quand vous pouvez approuver cette facture et que la facture a sa date, la devise du mouvement et exactement le montant qui en reste. Sinon, DesKilo dit pourquoi, par exemple *La facture est plus élevée de 10,00 €.* ou *En attente de : Marc, pour approuver la facture*. Si quelqu'un modifie la facture entre-temps, rien n'est approuvé et vous voyez la facture telle qu'elle est maintenant.

Des frais bancaires, la catégorie est déjà choisie :

<p><img src="images/user-money-bank-cost--f.fr.b7eabd466.jpg" width="280"></p>

Un mouvement comme celui du mois dernier, avec le bouton qui le comptabilise de la même façon :

<p><img src="images/user-money-bank-list--f.fr.b7eabd466.jpg" width="280"></p>

Un mouvement encore à éclaircir, en haut de la liste :

<p><img src="images/user-money-bank-clarify--f.fr.b7eabd466.jpg" width="280"></p>

Un versement de cartes avec les frais que la banque a retenus :

<p><img src="images/user-money-bank-fee--f.fr.b7eabd466.jpg" width="280"></p>

**Bon à savoir**

- Au-dessus de chaque relevé, une ligne dit s'il est complet : *Début 100,00 € + mouvements 40,00 € = fin 140,00 € · Le compte est juste*. En dessous figure **Fait suite au dernier relevé** ou combien il manque, par exemple *50,00 € manquent entre deux relevés* : importez alors le relevé entre les deux. *5 expliqués sur 6* compte les mouvements qui n'attendent plus personne. L'aperçu dit la même chose avant l'import d'un fichier.
- Le **Rapport de rapprochement bancaire** commence par cette ligne, puis liste les mouvements sous **Rapprochés**, **Mis de côté**, **À éclaircir** et **Ouverts**, chaque liste avec son total. Une charge ou un produit comptabilisé figure sous **Rapprochés**. Ce que le rapport ne peut pas savoir figure une seule fois, à la fin.
- Pendant la vérification d'un paiement, vous pouvez modifier un montant, retirer une facture ou toucher **Ajouter une autre facture**. **Changer de facture** revient à la liste, **Changer de client** recommence avec un autre client.
- Un paiement qui couvre moins que la facture laisse le reste dû, sans demander de remarque. Ce qui est payé au-delà des factures reste en avoir du client. Pour une seule facture, vous pouvez aussi créer un avoir pour l'excédent, ou accepter quand même le paiement en le justifiant.
- Si l'enregistrement échoue, la vérification reste ouverte avec tout ce que vous avez saisi : touchez **Réessayer**, le paiement n'est tout de même enregistré qu'une fois. Après **Pas encore de réponse**, touchez **Vérifier à nouveau** : DesKilo relit le mouvement et dit si le paiement est enregistré.
- Un encaissement qui a payé plusieurs factures, ou laissé un avoir, l'indique : *2 factures · 150,00 € affectés · 0,00 € en avoir*. Touchez un mouvement affecté pour voir chaque facture qu'il a payée, y compris par un avoir, avec son montant et ce qui reste dû ; touchez une facture pour l'ouvrir. **Annuler le rapprochement** y est un bouton à part et demande une raison.
- **Un paiement pour plusieurs clients.** Le versement d'un terminal de carte, par exemple 245,00 €, contient souvent l'argent de plusieurs clients. Quand les factures de ce jour ou de la veille donnent le montant exact d'une seule façon, le mouvement les propose avec tous les noms : vérifiez-les et confirmez une fois. Sans proposition, choisissez la première facture et ajoutez les autres avec **Ajouter une autre facture** ; cherchez par nom, numéro ou montant. Ce qui reste est libre sur le mouvement : la liste indique *2 factures · 235,00 € affectés · 10,00 € libres* et le compte toujours comme à faire. Touchez-le pour ajouter la facture suivante ou annuler la part d'un client. Un mouvement enregistré comme paiement d'un client doit être repris avant de servir à un autre.
- **Les frais que la banque a retenus d'un versement de cartes.** Les clients ont payé 250,00 € par carte et la banque verse 245,00 €. Choisissez les factures de 250,00 € et cochez **La banque a retenu des frais de 5,00 €** : le montant est la différence, vous ne le saisissez pas. Le bouton indique alors les deux, par exemple **Régler 3 factures · comptabiliser 5,00 € en Frais bancaires**. Les factures sont payées en entier et les frais sont une charge. Sans la coche, une partie des factures reste ouverte. Si seuls les frais sont passés, la page le dit : réessayez avec les factures, ou touchez **Annuler les frais**.
- Une facture parmi plusieurs s'annule seule : touchez le mouvement, puis le symbole d'annulation à côté de la facture, et dites pourquoi. Cette facture doit de nouveau le montant, les autres restent payées, et l'argent est libre pour une autre facture du même client : **Affecter les … restants**, avec le montant, le lui affecte. Un rapprochement qui a créé un avoir ne s'annule pas ainsi.
- Chaque décision s'annule depuis le mouvement, avec une raison qui reste consignée : **Annuler le rapprochement** rouvre la facture ou le paiement sortant. Annuler une facture payée depuis un mouvement la laisse payée, sauf si vous activez aussi **Annuler aussi le paiement de la facture : la facture est de nouveau ouverte**.
- Ce que vous avez comptabilisé en charge, en frais ou en produit s'annule aussi depuis le mouvement : touchez-le, puis le symbole d'annulation à côté de l'écriture, et dites pourquoi. Une contre-écriture du même jour le retire des livres, la raison reste consignée et le mouvement est de nouveau à faire. Des frais dont les paiements du mouvement ont besoin ne s'annulent qu'après eux. Rien n'est comptabilisé ni annulé dans une période close des livres.
- **Reprendre** annule le paiement d'un client par une correction sur son compte et rouvre le mouvement. Un paiement déjà affecté à une facture s'annule d'abord là-bas.
- **La TVA d'une charge, et quand une facture vaut mieux.** Si le document de la banque porte de la TVA et que votre entreprise travaille avec la TVA, choisissez le taux sous **TVA** avant de comptabiliser : la part récupérable compte comme TVA déductible. Si un fournisseur vous envoie une facture pour cet argent, utilisez **Saisir la facture du fournisseur** au lieu de comptabiliser une charge, afin que la facture elle-même soit dans les livres.
- **Une deuxième personne pour une charge.** À partir du montant du réglage **Une seule personne peut approuver une facture de moins de**, une autre personne doit approuver une charge ou des frais, sauf si vous êtes la seule à pouvoir le faire ; à 0, ce sont toutes les charges. DesKilo ne comptabilise alors rien et le dit. Touchez **Saisir la facture du fournisseur** : une facture peut attendre son approbation. Sans les frais, les factures d'un versement de cartes peuvent tout de même être payées en partie.
- Une facture est payée depuis un mouvement à la date de valeur de la banque, par virement, et seulement pour un montant qu'elle doit encore.
- Le nombre de mouvements à affecter ne compte pas le paiement d'un client : il compte dans Factures, **À faire**, jusqu'à son affectation.
- Un versement marqué arrivé n'inscrit rien dans les livres : les paiements qu'il porte et le versement lui-même sont enregistrés depuis le relevé du prestataire. Un versement arrive par un seul mouvement.
- Un mouvement mis de côté n'inscrit rien non plus : ni dépense, ni virement entre comptes. Il quitte seulement les mouvements à affecter. **À éclaircir** est l'exception : le mouvement reste à faire. Des frais bancaires sont comptabilisés en charge et non mis de côté. Ceux que vous avez mis de côté auparavant comme **Frais bancaires** gardent ce nom ; pour les avoir dans les livres, rouvrez-les avec **Rouvrir** et comptabilisez la charge.
- **Rouvrir** rouvre l'arrivée d'un versement ou un mouvement mis de côté, avec une raison qui reste consignée.
- Deux mouvements appariés comme virement entre vos propres comptes n'enregistrent rien en comptabilité : les deux sont mis de côté comme tel et se nomment l'un l'autre. Les apparier demande à la fois **Émettre les factures et rapprocher les paiements** et **Enregistrer les paiements aux membres**. Rouvrir l'un rouvre les deux.
- Un retour annule chaque paiement fait par le mouvement sortant, avec votre motif, et une facture qu'il a payée est de nouveau due ; les deux mouvements sont mis de côté comme paiement revenu et se nomment l'un l'autre. Rouvrir l'un rouvre les deux ; les paiements restent annulés.
- Un mouvement rattaché à un paiement déclaré n'enregistre rien de nouveau : le paiement a déjà réglé ses factures. Deux paiements déclarés du même montant sont tous deux affichés et aucun n'est choisi pour vous. **Détacher** rouvre le mouvement, avec une raison qui reste enregistrée ; le paiement garde ses factures.
- Une facture ou un remboursement dont le numéro figure dans le libellé de la banque est déjà choisi à l'ouverture du mouvement : vérifiez le montant avant de confirmer. Si seul le montant correspond, la mention **Proposé** l'indique et le choix vous revient.
- Le mouvement d'un remboursement n'enregistre rien de nouveau non plus : le remboursement est déjà enregistré sur l'avoir, et lui-même, ou l'une de ses parts, doit être confirmé pour ce montant. L'annulation rouvre le mouvement avec une raison ; le remboursement reste.
- Payer une facture ou annuler ce paiement demande **Enregistrer les paiements aux membres** ; rapprocher l'argent reçu ou enregistrer le paiement d'un client demande **Émettre les factures et rapprocher les paiements**. Comptabiliser ou annuler une charge demande aussi **Enregistrer les paiements aux membres** ; un produit et les frais retenus d'un versement demandent **Émettre les factures et rapprocher les paiements**. Seul un mouvement dans la monnaie de votre entreprise peut être comptabilisé en charge ou en produit.
- Le remboursement d'un fournisseur prend le plus petit des deux montants : ce qui reste du mouvement ou ce qui reste de l'avoir. Un mouvement plus grand reste ouvert avec le reste, pour un autre avoir du même fournisseur. Aucune charge ni TVA n'est comptabilisée : l'avoir l'a déjà fait. Pour revenir en arrière, touchez le mouvement, puis **Annuler le remboursement** si une partie est encore ouverte, et dites pourquoi : le fournisseur doit de nouveau le montant. Dans une période comptable clôturée, ni l'un ni l'autre n'est possible. Les deux demandent **Enregistrer les paiements aux membres**.

<!-- anchor: user.money.use.catalogue -->
### Catalogue des abonnements et carnets

**Public:** Administrateur·rice · Propriétaire

Tout ce qu'un client achète pour utiliser l'entreprise figure sur une seule page : les abonnements, les carnets d'un nombre d'usages et les usages uniques, ceux du coworking comme ceux du studio. Chaque entrée indique ce qu'est un usage (une demi-journée, une séance, un jour ou une heure), combien d'usages elle contient ou quelle part du mois un abonnement permet, combien de temps les usages restent valables, et le prix.

**Étapes**

1. Activez **Catalogue des abonnements et carnets** dans **Paramètres**, puis **Fonctionnalités**.
2. Ouvrez **Paramètres**, puis **Données de base**, puis **Catalogue des abonnements et carnets**. **Abonnements**, **Carnets** et **Usages uniques** listent ce qui est proposé ; **Plus proposés** liste le reste.
3. Touchez un carnet ou un abonnement du studio pour le modifier ici ; **Ajouter un produit** en crée un, le bouton d'archive cesse de le proposer et **Proposer de nouveau** le remet en vente. Les parts et tranches tarifaires, les carnets, les forfaits de jours et les pass invités ouvrent toujours la page où ils se modifient.
4. Sur la fiche d'un membre, **Ce qu'il détient** montre son abonnement en cours et les usages qu'il lui reste dans chaque unité.
5. Avec la caisse activée, le bouton de caisse d'un carnet ou d'un forfait de jours désigne l'article de caisse qui le vend. Vendre cet article à la caisse donne au client le carnet ou les demi-journées en plus du mois ; un ticket corrigé les reprend.

**Bon à savoir**

- Catalogue activé, un carnet compté en heures paie un rendez-vous selon sa durée : un rendez-vous de deux heures en utilise deux, et l'annuler les rend.
- Un abonnement à une part est tarifé selon la tranche où tombe sa part : changer une tranche change son prix ici.
- Un forfait de jours est valable jusqu'à la fin du mois de son achat ; un carnet pendant ses mois, ou sans limite.
- Catalogue activé, une réservation de place au-delà de la part du mois utilise les carnets du membre comptés en demi-journées, ceux qui expirent le plus tôt d'abord ; annuler ou déplacer la réservation rend les demi-journées.
- La page sert à lire et à retrouver : une entrée se modifie toujours sur la page qui la tient.
- Dans chaque liste, les carnets et les abonnements du studio sont réunis sous l'[activité](#une-catégorie-qui-est-une-activité) à laquelle ils servent, après les entrées du coworking. Il en va de même quand un carnet est vendu, ou qu'une place dans un cours est achetée avec un carnet.

<!-- anchor: user.money.expense.categories -->
### Catégories de dépenses

**Public:** Administrateur·rice · Propriétaire

Les catégories sous lesquelles une dépense, un justificatif ou une facture fournisseur est classé forment la liste propre de l’entreprise, avec ses propres mots. Une entreprise commence avec sept : Café et cuisine, Fournitures, Équipement, Loyer, Abonnements, Frais bancaires et Autre.

**Étapes**

1. Ouvrez **Paramètres**, puis **Données de référence**, puis **Catégories de dépenses**.
2. Touchez **Nouvelle catégorie**, donnez son **Nom** et enregistrez. Touchez une catégorie pour la renommer, ou utilisez **Monter** et **Descendre** pour les ranger dans l’ordre où le formulaire de dépense les propose.
3. Si l’entreprise facture la TVA, vous pouvez aussi saisir le **Taux de TVA habituel (%)** et la **Part déductible habituelle (%)** des factures classées ici. Les deux sont facultatifs.
4. Touchez **Retirer** sur une catégorie qui ne sert plus : elle n’est plus proposée pour une nouvelle dépense. **Catégories retirées** les liste, avec **Rétablir**.

**Bon à savoir**

- Une dépense garde la catégorie sous laquelle elle a été classée : renommer ou retirer une catégorie ne change jamais ce qui est déjà classé.
- Une catégorie intégrée se lit avec les mots de l’application jusqu’à ce que vous lui donniez un nom à vous ; enregistrer un nom vide rend les mots de l’application.
- Deux catégories actives ne peuvent pas porter le même nom. Une catégorie n’est jamais supprimée, seulement retirée.
- Le formulaire de dépense, celui du justificatif et celui d’une facture fournisseur ne proposent que les catégories de cette liste.
- **Le taux de TVA habituel** est rempli sur une facture fournisseur de cette catégorie quand ni la commande, ni l’article, ni la dernière facture de ce fournisseur ne donnent un taux. S’il est vide, c’est le taux normal de l’entreprise. Pour un fournisseur à l’étranger, il n’est pas proposé.
- **La part déductible habituelle** est remplie quand la dernière facture de ce fournisseur n’en donne pas. Si elle est vide, toute la TVA est déductible.
- Sur la facture, vous pouvez choisir autre chose, et votre choix reste. Un nouveau taux habituel ou une nouvelle part habituelle ne change aucune facture déjà enregistrée.

**Voir aussi:** [Remplir une facture fournisseur](#remplir-une-facture-fournisseur)

<!-- anchor: user.money.service.categories -->
### Catégories de services

**Public:** Administrateur·rice · Propriétaire

Les catégories sous lesquelles les services sont présentés, sur la page des services et sur la page publique, forment la liste propre de l’entreprise, avec ses propres mots. Une entreprise commence avec les textes que ses services portaient déjà.

**Étapes**

1. Ouvrez **Paramètres**, puis **Données de référence**, puis **Catégories de services**.
2. Touchez **Nouvelle catégorie**, donnez son **Nom** et enregistrez. Touchez une catégorie pour la renommer, ou utilisez **Monter** et **Descendre** pour les ranger.
3. Touchez **Retirer** sur une catégorie qui ne sert plus : elle n’est plus proposée à un autre service. **Catégories retirées** les liste, avec **Rétablir**.
4. Dans la fiche d’un service, choisissez sa **Catégorie** dans cette liste, ou **Aucune catégorie**.

**Bon à savoir**

- Un service garde sa catégorie : renommer une catégorie change son nom sur tous les services qui la portent, et en retirer une la laisse sur eux.
- Dans la fiche d’un service déjà enregistré, **Unité de vente** est l’unité dans laquelle une ligne le vend. Laissée vide, elle suit le groupe du service ; le choix vide la rend au groupe.
- Deux catégories actives ne peuvent pas porter le même nom. Une catégorie n’est jamais supprimée, seulement retirée.
- La fiche d’un service ne propose que les catégories de cette liste.

<!-- anchor: user.money.service.categories.activity -->
#### Une catégorie qui est une activité

Quand **Cours et rendez-vous** est activé, une catégorie peut être une activité : ce que vous enseignez ou soignez, comme le yoga, le français ou le massage. Touchez la catégorie, ou **Nouvelle catégorie**. Sous le nom, sa fiche a quatre parties. Chacune peut rester vide, et ce qui est vide reste comme dans l’entreprise.

- **Type d’activité** est l’un des types proposés, par exemple **École de langues** ou **Cabinet de kinésithérapie**, et apporte les mots de ce type. Avec **Aucun : une catégorie comme les autres**, la catégorie reste un nom.
- **Mots propres** dit comment cette activité appelle ses cours, qui les donne et qui vient, dans la langue où est l’application pendant que vous écrivez. Un champ vide garde le mot qui s’y lit.
- **Salles et enseignants** dit où l’activité a lieu et qui la donne. Sans choix, ce sont **Toutes les salles** et **Toutes les personnes qui donnent ses prestations**.
- **Règles de réservation** dit quand la réservation ouvre et ferme, le délai pour annuler, ce que coûte une annulation tardive ou une absence, le nombre minimum de participants, les places qu’une personne peut réserver et la liste d’attente. La règle de l’entreprise se lit sous chaque champ ; ne remplissez que ce qui diffère ici.

Chaque service de la catégorie parle alors avec les mots de son activité : sur la carte d’un cours, sur la page de réservation, sur la liste d’appel et dans les avis. Dans une entreprise qui donne du yoga et du soutien scolaire, le soutien a un professeur particulier et des élèves, le yoga un professeur et des participants. Un cours ou un rendez-vous n’a lieu que dans les salles de son activité et avec ses personnes : un autre choix n’est pas enregistré, et la raison se lit à la salle ou à la personne. Les cartes sont réunies sous l’activité à laquelle elles servent.

**Voir aussi:** [Cartes et abonnements](#cartes-et-abonnements) · [Salles des séances](#salles-des-séances) · [Quelles séances proposez-vous ?](Guide-de-demarrage#quelles-séances-proposez-vous)

<!-- anchor: user.money.accounting.export.profiles -->
### Profils d’export comptable

**Public:** Administrateur·rice · Propriétaire

Les numéros dont le fichier d’un comptable a besoin sont conservés une fois pour chaque émetteur au lieu d’être saisis à chaque export. Pour DATEV : les numéros de conseiller et de client, la longueur des comptes et les premiers comptes de débiteurs et de créanciers. Un export part de son profil, et le journal des exports nomme le profil utilisé.

**Étapes**

1. Ouvrez **Paramètres**, puis **Données de référence**, puis **Profils d’export comptable**.
2. Touchez **Nouveau profil**, choisissez l’**Émetteur** (un site, ou l’ensemble de l’entreprise), remplissez les numéros et enregistrez. Touchez un profil pour changer ses numéros.
3. Touchez **Retirer** sur un profil qui ne sert plus : aucun export n’en part. **Profils retirés** les liste, avec **Rétablir**.
4. À l’export DATEV, choisissez le **Profil** : les numéros sont remplis. Activez **Conserver ces numéros** pour garder ce que vous avez saisi pour l’export suivant.

**Bon à savoir**

- Chaque émetteur a un profil DATEV actif.
- Un export parti d’un profil le montre dans le journal des exports, quoi qu’il arrive ensuite au profil.
- Le numéro de conseiller compte de 1 à 7 chiffres et le numéro de client de 1 à 5 ; la longueur des comptes va de 4 à 8.

<!-- anchor: user.money.vat.filing.profiles -->
### Profils de déclaration de TVA

**Public:** Administrateur·rice · Propriétaire

Qui dépose les déclarations de TVA est conservé par pays, avec le jour à partir duquel chaque ensemble d’informations s’applique : le service des impôts, le numéro fiscal allemand (Steuernummer), la périodicité, le déclarant italien et les indicateurs espagnols. Chaque déclaration garde les informations avec lesquelles elle a été préparée : le fichier d’une déclaration déposée ne change pas quand l’entreprise ou ses informations changent ensuite.

**Étapes**

1. Ouvrez **Paramètres**, puis **Données de référence**, puis **Profils de déclaration de TVA**.
2. Touchez **Ajouter des informations de déclaration**, choisissez le **Pays** et le jour à partir duquel les informations s’appliquent, remplissez ce que le pays demande et enregistrez.
3. Pour changer les informations, touchez une ligne : une nouvelle ligne part de ses informations avec un jour qui lui est propre. La ligne précédente reste pour les déclarations préparées avec elle.
4. Touchez **Retirer** sur une ligne qui ne s’applique plus. **Profils retirés** les liste, avec **Rétablir**.

**Bon à savoir**

- Une déclaration enregistre, quand elle est préparée, l’entreprise telle qu’elle est et la ligne en vigueur le dernier jour de la période. Préparée de nouveau, elle les reprend ; déposée, elle les garde.
- La première fois qu’un fichier de TVA demande les informations du pays (le déclarant italien, les indicateurs espagnols, la Steuernummer), les réponses sont conservées ici à partir du premier jour de la période : le fichier suivant ne demande plus rien.
- Une déclaration déposée avant cette fonction n’a pas d’informations enregistrées : son fichier les demande de nouveau et le dit.

<!-- anchor: user.money.payment.term.profiles -->
### Profils de paiement

**Public:** Administrateur·rice · Propriétaire

Un profil de paiement dit quand une facture ou une facture fournisseur est due : les jours après sa date, puis jusqu’à la fin de ce mois ou non. Il porte aussi un escompte (un pourcentage et ses jours), la pénalité de retard en taux annuel et l’indemnité de recouvrement. Un profil est celui de l’entreprise par défaut ; un membre ou un fournisseur peut avoir le sien.

**Étapes**

1. Ouvrez **Paramètres**, puis **Données de référence**, puis **Profils de paiement**.
2. Touchez **Nouveau profil**, indiquez **Nom** et **Jours avant échéance**, activez **Puis jusqu'à la fin de ce mois** s’il y a lieu, et remplissez **Escompte (%)** avec **Escompte sous (jours)**, **Pénalité de retard (% par an)** et **Indemnité de recouvrement** si l’entreprise les indique. Activez **Par défaut pour l'entreprise** pour le profil que suit un membre ou un fournisseur qui n’a pas le sien.
3. Sur un profil, touchez l’étoile pour en faire le profil par défaut, ou **Retirer** pour ne plus le proposer ; un profil retiré revient avec **Rétablir**.
4. Pour un membre, ouvrez sa page : la carte **Conditions de paiement** nomme le profil selon lequel ses factures sont dues. Un administrateur qui peut changer les conditions de paiement choisit un autre **Profil de paiement** et touche **Demander ce profil** ; le changement passe en validation comme un changement du texte des conditions.
5. Pour un fournisseur, ouvrez ses **Contacts** et choisissez son **Profil de paiement** sous les conditions convenues avec lui.
6. Sur un devis ou une facture libre, **Conditions de paiement** affiche **Conditions du client** ; choisissez un autre profil lorsque ce document seul est payable autrement. Une facture propose alors son échéance d'après ce profil.

**Bon à savoir**

- Une facture est due selon le profil de son membre, sinon le profil par défaut, sinon les jours des réglages de relance. La date est fixée à l’émission : changer un profil ensuite ne déplace aucune facture émise.
- L'impression suit aussi le profil : une facture, un brouillon ou une proforma, le relevé, la convention et la lettre de paiement d'un membre impriment les clauses de paiement du profil en vigueur (celui du membre, sinon le profil par défaut), et le rapport de l'entreprise celles du profil par défaut. Le texte de loi des pénalités de retard et de l'indemnité de recouvrement est cité pour le pays de l'entreprise. Une clause que l'entreprise a rédigée elle-même dans ses mentions de facture l'emporte toujours.
- Une facture fournisseur propose son échéance d’après le profil de son fournisseur, sinon d’après les jours du fournisseur.
- Le profil par défaut ne se retire jamais : faites d’abord d’un autre le profil par défaut. Un profil n’est jamais supprimé.
- Les textes que l’entreprise imprimait déjà comme conditions de paiement sont gardés dans un profil intégré, **Les conditions de l'entreprise**, qui est le profil par défaut là où les réglages de relance indiquent leurs jours.
- Un devis garde le profil avec lequel il a été envoyé ; un avenant part de celui-ci, et la facture du devis accepté est émise sous ce profil. La facture émise imprime les conditions de ce profil, non celles du client, et le devis lui-même aussi.

<!-- anchor: user.money.supplier.contacts -->
### Contacts et conditions des fournisseurs

**Public:** Administrateur·rice · Propriétaire

Un fournisseur a des contacts, chacun avec un rôle, et l’un d’eux est son contact d’achat préféré. Il porte aussi ce qui a été convenu une fois : la devise de ses commandes, les jours d’échéance de ses factures et les jours de livraison de ses commandes.

[Simulation en anglais](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=fr-order) · Willow Yoga commande douze tapis. Comparez l’achat du studio et la vente du fournisseur. Celui-ci n’a pas besoin des coordonnées des élèves.

**Étapes**

1. Ouvrez **Achats**, puis **Fournisseurs**, et touchez **Contacts** sur un fournisseur. Pour un fournisseur que vous n'avez pas encore, touchez **Ajouter un fournisseur**. Si le fournisseur est peut-être déjà ici, le formulaire le dit : [Qui est déjà ici](#qui-est-déjà-ici).
2. Touchez **Nouveau contact**, indiquez **Nom**, **Rôle**, **E-mail** et **Téléphone**, et activez **Contact d’achat préféré** pour la personne à qui une nouvelle commande est adressée. Un autre contact préféré ne l’est plus.
3. Sous **Conditions convenues avec ce fournisseur**, saisissez **Devise de ses commandes**, **Jours d’échéance d’une facture après sa date** et **Jours de livraison attendus d’une commande après son envoi**, puis enregistrez.
4. Ouvrez **Paramètres**, puis **Données de référence**, puis **Rôles des contacts** pour ajouter, renommer, ordonner ou retirer les rôles.

**Bon à savoir**

- Le contact d’achat préféré a une adresse e-mail. Une nouvelle commande au fournisseur démarre avec cette adresse comme destinataire et avec le délai comme jour attendu ; ce que vous saisissez par-dessus reste.
- Un contact retiré n’est plus préféré et peut être rétabli. Un contact n’est jamais supprimé.
- Si quelqu’un d’autre a modifié une valeur du fournisseur, de ses conditions ou d’un contact pendant que votre formulaire était ouvert, rien n’est écrasé : le formulaire reste ouvert avec votre saisie et montre la valeur enregistrée maintenant, qui l’a modifiée et quand. Touchez **Prendre** ou **Garder ma saisie**, puis enregistrez. Les modifications de valeurs différentes sont toutes conservées.
- L’ancien texte de contact d’un fournisseur peut devenir son premier contact avec **Faire un contact de l’ancien texte de contact**.
- Les rôles sont Commandes, Factures et paiements, Livraison, Comptabilité et Autre jusqu’à ce que vous teniez votre propre liste.
- Une nouvelle facture du fournisseur propose son échéance : la date de la facture (ou aujourd’hui) plus les jours d’échéance. Le bon de commande et son e-mail nomment le contact d’achat préféré.
- L'association d'un article du fournisseur à un article en stock (**Stock → Articles → Modifier les articles fournisseur**) porte aussi ce qu'un achat demande, le tout facultatif : une **Description d'achat**, le **Prix hors TVA** d'une unité d'achat, la **Quantité minimale de commande** (un multiple du **Multiple de commande**) et le **Délai en jours**. Quand vous choisissez cet article sur une commande au fournisseur, une ligne vide part de ces valeurs : la description, l'unité, la quantité portée au minimum et au multiple, le prix et, d'après le délai, la date attendue (la plus longue des lignes, sinon celle du fournisseur). Ce que vous avez saisi reste, et la commande garde ce avec quoi elle a démarré : une modification ultérieure de l'article ne la réécrit jamais. Un prix dans une autre devise que celle de la commande est montré sous le champ et n'est pas appliqué.

<!-- anchor: user.money.suppliers.balance -->
### Soldes des fournisseurs

**Public:** Administrateur·rice · Propriétaire

**Fournisseurs** est dans le menu dès que **Achats** ou **Fournitures via les dépenses** est activé. Ouvrez **Achats**, puis **Fournisseurs**. Le solde dû à chaque fournisseur est distinct des achats enregistrés pour l'année ; les devises sont affichées séparément. Un montant en attente fait partie du solde dû, mais n'est pas payable actuellement.

Choisissez **Voir les dettes fournisseur** pour consulter ses factures et les montants restants. Utilisez **Charger plus** si proposé. Si le solde ou la liste est indisponible, réessayez au lieu de le considérer comme nul. La fonction Achats doit être activée et vous devez pouvoir voir les finances ou gérer les achats.

Un fournisseur qui est aussi l'un de vos membres ou clients facturés (un enseignant qui vous vend des tapis, une entreprise que vous facturez et qui répare vos lampes) peut leur être lié comme la même personne : sur la fiche du fournisseur, choisissez **Lier à un membre ou un client** puis le membre ou le client ; celui qui porte le nom du fournisseur est proposé en premier. La fiche indique alors **Aussi membre** ou **Aussi client facturé**, et la fiche du membre ou du client **Aussi fournisseur**. Le lien ne déplace aucun argent : ce que vous devez au fournisseur et ce que la personne vous doit restent deux montants séparés. Lier et délier demandent les droits sur les achats et les clients facturés ; si quelqu'un a modifié le lien entre-temps, vous en êtes averti et le lien est affiché tel qu'il est maintenant. Avant qu'un fournisseur lié soit archivé, la tâche nomme les autres rôles que garde la personne ; voir [Rôles ici](#rôles-ici).

Un fournisseur ou un enseignant qui a sa propre entreprise sur DesKilo peut aussi être lié à cette entreprise, avec son accord. Sa fiche l’affiche alors sous **Entreprise liée** : voir [Travailler avec une entreprise liée](#travailler-avec-une-entreprise-liée).

Une fois le lien d'un enseignant avec son entreprise confirmé, vous pouvez aussi permettre à cette entreprise de lire les cours que l'enseignant a donnés chez vous, pour vous facturer : sur le lien de l'enseignant, activez **Partager les cours donnés et leurs heures avec …**. Elle lit, mois par mois, chaque cours achevé donné pour elle, avec son jour, ses horaires et sa prestation, et les heures en tout ; rien d'autre de votre entreprise : ni salle, ni participants, ni prix. Désactivez-le pour retirer le partage. Dans l'entreprise de l'enseignant, les cours apparaissent sur votre fiche de client facturé, sous **Cours donnés pour ce client**, dès que ce client est lié à votre entreprise.

Les cours donnés pour une entreprise sont ceux que l'enseignant a donnés sous un engagement dont cette entreprise est le fournisseur, pendant les jours de cet engagement. Il faut deux choses : sur la fiche de l'enseignant, sous **Formes d’engagement**, un engagement avec ce fournisseur, et sur la fiche du fournisseur, son propre lien avec l'entreprise. Tant que l'une manque, le lien de l'enseignant dit laquelle, avec le chemin pour y aller, et l'entreprise lit qu'il n'y a pas encore d'engagement. Le partage commence aujourd'hui et affiche **Partagées à partir du …** ; dans **Premier jour partagé**, saisissez un jour antérieur et choisissez **Enregistrer**. Un partage d'avant ce choix compte à partir du jour où le lien a été confirmé. Un lien terminé puis refait ne partage rien tant que vous ne l'activez pas de nouveau.

<!-- anchor: user.money.customers.billing -->
### Clients facturés

**Public:** Administrateur·rice · Propriétaire

Ouvrez **Ventes et encaissements** puis **Clients facturés**. C'est ici que vous gardez les personnes et entreprises que vous facturez, avec ou sans compte. Ce ne sont pas des membres : elles n'ont pas de compte, ne voient rien de votre activité et ne comptent pas parmi vos membres.

Choisissez **Ajouter un client** et indiquez une société ou un nom, l'adresse postale, le pays (n'importe quel pays, choisi dans une liste dans votre langue ; si le pays a une liste de régions, la région y est choisie aussi), le numéro de TVA et une adresse e-mail pour la facture. Un nouveau client commence avec votre propre pays, et seul le nom est obligatoire : ce qu'il faut de plus à une facture est demandé quand vous la faites. Avec **Vérification du numéro de TVA (VIES)** activée, **Rechercher par numéro de TVA** interroge le registre de l'UE et remplit le nom et l'adresse qu'il détient ; vous les vérifiez et pouvez les modifier avant d'enregistrer. Un numéro saisi à la main n'est contrôlé que dans sa forme. **Facturé comme** (entreprise ou particulier) détermine les mentions légales et le traitement de la taxe ; seule une personne autorisée à émettre des factures peut le modifier. Choisissez un client pour ouvrir sa fiche, puis **Modifier** pour le changer. Si quelqu'un d'autre l'a modifié depuis votre ouverture, rien n'est enregistré et il vous est demandé de le rouvrir. Si la liste ne peut pas être lue, réessayez plutôt que de la croire vide. Modifier un client ne réécrit jamais une facture déjà émise : chacune garde le nom et l'adresse avec lesquels elle a été émise. Si le client est peut-être déjà ici, le formulaire le dit : [Qui est déjà ici](#qui-est-déjà-ici).

Un client ajouté par erreur n'est jamais supprimé : ouvrez-le et choisissez **Archiver**. Après une question, il est marqué **Archivé** et n'est plus proposé pour un nouveau devis, une nouvelle prestation ou une nouvelle facture ; les documents déjà faits le nomment toujours, et **Reprendre** le propose de nouveau. Un membre qui a choisi une identité de facturation apparaît dans la même liste, marqué **Membre** ; son identité de facturation se modifie avec le membre, elle ne s'archive pas ici. Qui peut seulement lire les clients ouvre chacun et en lit tous les champs. Avant cela, la tâche nomme les autres rôles que garde la personne ; voir [Rôles ici](#rôles-ici). Si un client est en double, vous pouvez réunir les deux fiches ; voir [Deux fiches d'une même personne](#deux-fiches-dune-même-personne).

**Un client devient membre.** Ouvrez le client et choisissez **En faire un membre** (il vous faut le droit de gérer les clients et celui de gérer les membres) : il apparaît parmi les membres, et son numéro, ses factures, ses cartes et ses réservations restent. Si quelqu’un a accès à ses factures, la page demande si cet accès reste ou prend fin ; il n’est pas possible d’y revenir en arrière.

Qui est parti comme membre et reste client figure dans la même liste, avec la ligne « Était membre jusqu'en » et le mois. La personne est proposée partout où vous choisissez un client et facturée sur la fiche qu'elle avait ; elle ne peut rien réserver. Comment on y arrive : [Mettre fin à une adhésion](#mettre-fin-à-une-adhésion).

**Groupes de clients.** Classez vos clients dans vos propres groupes : ouvrez **Paramètres**, puis **Données de référence**, puis **Groupes de clients**, touchez **Nouveau groupe** et donnez un **Code** (20 caractères au plus, jamais deux fois le même) et un **Nom**. Dès qu’un groupe existe, la fiche d’un client propose **Groupe de clients**, et la liste a une pastille par groupe qui ne garde que ses clients. Un groupe devenu inutile s’archive : il reste sur les clients qui l’ont et n’est donné à aucun autre, jusqu’à ce que **Reprendre** le propose de nouveau. Créer et modifier des groupes demande le droit de gérer les clients facturés.

**Autres adresses.** La fiche d’un client présente, sous **Autres adresses**, les lieux que vous gardez en plus de son adresse de facturation, comme un entrepôt ou une seconde boutique. Choisissez **Nouvelle adresse** et indiquez le **Nom de l’adresse**, le **Destinataire**, l’adresse postale, le pays et, si besoin, un téléphone et une note. Activez **Par défaut pour la livraison** sur celle où vont d’ordinaire les marchandises : un client a au plus une adresse par défaut, et une nouvelle la remplace. **Archiver** garde l’adresse dans la fiche, marquée **Archivé** ; une adresse par défaut archivée laisse le client sans aucune, et **Reprendre** la ramène sans la remettre par défaut. Ces adresses ne changent jamais une facture : elle nomme l’adresse de facturation du client. Les ajouter et les modifier demande le droit de gérer les clients facturés.

Un client peut aussi être l'un de vos fournisseurs. Si vous pouvez gérer les achats et les clients facturés, sa fiche demande **Ce client est-il aussi l'un de vos fournisseurs ?** : choisissez **Lier à un fournisseur** puis le fournisseur ; un fournisseur du nom du client est proposé en premier. La fiche indique alors **Aussi fournisseur** et ce que vous devez à ce fournisseur, une ligne par devise ; ce montant n'est jamais déduit de ce que le client vous doit. Choisissez la ligne pour ouvrir le fournisseur, et revenez en arrière pour retrouver le client. Seul qui peut ouvrir les fournisseurs voit cela.

Un client qui utilise lui aussi DesKilo peut être lié à son entreprise : voir [Travailler avec une entreprise liée](#travailler-avec-une-entreprise-liée).

<!-- anchor: user.money.customers.access -->
### Accès par compte d'un client facturé

**Public:** Administrateur·rice · Propriétaire

Ouvrez **Ventes et encaissements** puis **Clients facturés**, ouvrez un client et choisissez **Gérer** sous **Accès par compte**. C'est ici que vous permettez à un client de lire ses propres factures depuis son propre compte, sans en faire un membre. Il faut le droit de gérer les clients facturés.

Choisissez **Créer un code d'invitation**. Le code s'affiche une seule fois, avec son dernier jour : remettez-le au client tout de suite, car il ne peut plus être relu. Le client le saisit dans **Utiliser un code de facturation** sous **Mes finances**, vérifie qui l'invite et accepte. D'ici là, l'invitation attend. Un code ne sert qu'à un compte ; un client peut être lu par plusieurs comptes, invités chacun à part, et un compte peut lire plusieurs clients : une personne qui achète pour elle-même et pour une entreprise garde donc deux débiteurs distincts.

La liste montre chaque invitation comme invitée, en lecture, expirée ou terminée. **Mettre fin à l'accès** arrête la lecture à partir de là ; rien n'est effacé, les factures et leur historique restent tels quels. Le client n'est jamais un membre : aucune réservation, aucun annuaire, aucune communauté, aucun rôle ni forfait ne découle de l'accès. Si la liste ne peut pas être lue, réessayez plutôt que de la croire vide ; si une réponse n'arrive pas, choisissez à nouveau **Créer un code d'invitation** : la même demande donne la même invitation, jamais une seconde.

**Voir aussi:** [Clients facturés](#clients-facturés)

<!-- anchor: user.money.customers.link -->
### Travailler avec une entreprise liée

**Public:** Administrateur·rice · Propriétaire

Lorsqu’un client, un fournisseur ou un enseignant est une entreprise qui utilise aussi DesKilo, vous pouvez lier les deux. Un lien dit qui est qui et ne donne à aucune des parties un droit dans l’entreprise de l’autre : ce qu’un client lit de vos factures vient toujours de l’**Accès par compte**.

**Étapes**

1. Demandez à l’autre entreprise un code de liaison. Son administrateur ouvre **Espace**, puis **Codes de liaison pour les fournisseurs**, choisit **Créer un code** et le copie avec **Copier le code**. Le code n’est affiché qu’à ce moment ; il sert une fois, pendant deux semaines.
2. Pour un client ou un fournisseur que vous avez déjà, choisissez **Gérer** sous **Entreprise liée**, saisissez le code et choisissez **Demander à l’entreprise**. Pour un enseignant, faites de même dans sa fiche.
3. Si vous ne l’avez pas encore, commencez un nouveau client ou fournisseur, saisissez le code sous **Cette entreprise est-elle sur DesKilo ? Saisissez son code** et choisissez **Demander le lien**. La fiche est créée avec le seul nom ; les autres données suivent avec la confirmation.
4. L’autre entreprise est prévenue dans sa boîte de réception. Son administrateur ouvre **Espace**, puis **Entreprises liées**, et choisit **Confirmer** ou **Refuser**. À la confirmation, il lui est demandé s’il vous ajoute à ses fournisseurs ou à ses clients : une nouvelle fiche, une fiche existante ou **Ne pas l’ajouter**. Une seule réponse lie alors les deux sens.
5. Vous recevez la réponse. La fiche dit ensuite avec quelle entreprise elle est liée et depuis quand.

**Bon à savoir**

- **Ses données.** Si la fiche dit autre chose que ce que l’entreprise déclare d’elle-même, elle affiche **Ses propres données sont différentes**, les deux côte à côte. **Utiliser les siennes** les enregistre dans votre fiche ; rien ne change tout seul. Une facture déjà émise garde ce qu’elle disait. Les coordonnées bancaires ne passent jamais par un lien : prenez-les sur la facture. Une nouvelle fiche créée en confirmant un lien porte ses données aussitôt si l’administrateur de l’autre entreprise a demandé le lien ; sinon, elle ne porte que le nom jusqu’à l’accord de cet administrateur.
- **Écrire.** **Écrire** sur la fiche envoie un message à la personne qui a accepté le lien. Le menu d’une facture, d’une commande ou d’une facture fournisseur le propose aussi ; le message commence alors par le numéro du document.
- **Affaires avec ce client.** La fiche d’un client affiche **Doit** (ce qui reste dû, avant les paiements pas encore rapprochés), **Commandes en cours** (brouillons et confirmées) et **Nouveau**, qui commence un devis, une commande ou une facture pour ce client.
- **Commandes d’une entreprise liée.** Au lien d’un client ou d’un fournisseur, un interrupteur reprend automatiquement ce que cette entreprise envoie sur les commandes. Il est désactivé au départ : voir [Reprendre automatiquement ce qu’une entreprise liée envoie](#reprendre-automatiquement-ce-quune-entreprise-liée-envoie).
- **Ce que vous louez.** Si une entreprise vous a comme client lié, **Entreprises liées** affiche sous **Ce que vous louez aux entreprises liées** chaque place réservée en location ou avec des frais de location, l’horaire et le montant facturé, à partir du jour où le lien a été confirmé. Il faut le droit de gérer les achats.
- Demander requiert le droit de gérer les clients facturés pour un client, les achats pour un fournisseur et les prestations pour un enseignant.
- Un code mal saisi, utilisé, expiré ou révoqué est refusé avec les mêmes mots. Redemander après une réponse perdue ne demande qu’une fois ; après un refus, utilisez un nouveau code.
- Chaque partie met fin au lien avec **Mettre fin au lien**. Ses données, les messages depuis la fiche et la liste de ce qui est loué s’arrêtent alors. Vos fiches et vos documents restent.
- Si votre entreprise peut aussi se connecter à d’autres serveurs, le bouton s’appelle **Connecter l’entreprise** au lieu de **Gérer** et demande d’abord où se trouve l’autre entreprise : choisissez **Sur ce serveur**. Pour l’autre voie, voir [Se connecter à une entreprise sur un autre serveur](#se-connecter-à-une-entreprise-sur-un-autre-serveur).

**Voir aussi:** [Clients facturés](#clients-facturés) · [Accès par compte d'un client facturé](#accès-par-compte-dun-client-facturé) · [Une facture d’une entreprise liée](#une-facture-dune-entreprise-liée) · [Commandes avec des entreprises liées](#commandes-avec-des-entreprises-liées)

<!-- anchor: user.money.customers.other-server -->
### Se connecter à une entreprise sur un autre serveur

**Public:** Administrateur·rice · Propriétaire

Un de vos fournisseurs ou clients utilise aussi DesKilo, mais sur un autre serveur. Vous connectez les deux entreprises : chacune confirme qui est l’autre et sur quel serveur elle travaille.

> **Attention** C’est à l’essai. Les commandes et leurs réponses passent entre les deux serveurs, voir [Ce qui passe entre deux serveurs](#ce-qui-passe-entre-deux-serveurs). Les livraisons, les factures et les paiements pas encore : faites-les comme aujourd’hui.

**Étapes**

1. Les exploitants des deux serveurs indiquent d’abord chacun le serveur de l’autre, voir [Diagnostic](#diagnostic). Avant cela, l’application ne propose pas de connexion.
2. Activez **Commandes avec des entreprises liées**, puis **Entreprises sur d'autres serveurs**, dans les [Fonctionnalités](https://fdittgen-png.github.io/deskilo/#/features).
3. Ouvrez le fournisseur ou le client et choisissez **Connecter l’entreprise** sous **Entreprise liée**.
4. Sous **Sur un autre serveur**, choisissez **Créer une invitation** ou **Ouvrir une invitation**. Une entreprise la crée, l’autre l’ouvre et donne son accord ; puis la première donne le sien.

**Bon à savoir**

- **Qui peut le faire.** Créer et ouvrir une invitation demande le droit **Saisir les factures fournisseur** pour un fournisseur et **Gérer les clients facturés** pour un client. Seul un admin de l’entreprise peut donner son accord.
- **Ce que voit l’autre entreprise.** Le nom, le pays et le numéro fiscal de votre entreprise, l’adresse de votre serveur, et s’il s’agit d’une entreprise réelle ou de test. Tant que vous ne lui envoyez pas de commande, rien d’autre de votre entreprise.
- Une entreprise réelle ne se connecte qu’à une entreprise réelle, une entreprise de test qu’à une entreprise de test.
- Pour une entreprise sur votre propre serveur, choisissez **Sur ce serveur** et [travaillez avec une entreprise liée](#travailler-avec-une-entreprise-liée).

**Voir aussi:** [Inviter une entreprise sur un autre serveur](#inviter-une-entreprise-sur-un-autre-serveur) · [Ouvrir une invitation](#ouvrir-une-invitation-dun-autre-serveur) · [Voir et donner mon accord](#voir-et-donner-mon-accord) · [Suspendre, renouveler ou terminer une connexion](#suspendre-renouveler-ou-terminer-une-connexion) · [Commander à un fournisseur sur un autre serveur](#commander-à-un-fournisseur-sur-un-autre-serveur) · [Répondre à une commande d’un autre serveur](#répondre-à-une-commande-dun-autre-serveur)

<!-- anchor: user.money.customers.other-server.invite -->
### Inviter une entreprise sur un autre serveur

**Public:** Administrateur·rice · Propriétaire

Vous créez une invitation et l’envoyez à l’autre entreprise par un moyen auquel vous faites confiance.

**Étapes**

1. Ouvrez le fournisseur ou le client, choisissez **Connecter l’entreprise**, puis **Créer une invitation**, et confirmez avec **Créer une invitation**.
2. La page montre l’invitation sous forme de texte et de code. Utilisez **Copier** ou **Partager**, ou laissez l’autre entreprise scanner le code sur votre écran.
3. Ne l’envoyez qu’à la personne concernée, par un moyen auquel vous faites confiance, par exemple au numéro ou à l’adresse que vous avez déjà utilisés avec elle.
4. Quand l’autre entreprise a donné son accord, la fiche du fournisseur ou du client affiche **En attente de votre accord**, et l’application vous le rappelle : **Donner votre accord à la connexion avec une entreprise sur un autre serveur**. Continuez avec [Voir et donner mon accord](#voir-et-donner-mon-accord).

**Bon à savoir**

- L’invitation n’est montrée que cette fois-là. Elle sert une fois, pendant sept jours, sauf si l’exploitant a fixé une autre durée. Si vous ne l’avez plus, choisissez **En créer une autre** : l’ancienne ne fonctionne alors plus.
- Quiconque a l’invitation peut lire le nom, le pays et le numéro fiscal de votre entreprise et l’adresse de votre serveur, et peut répondre à la place de l’entreprise concernée. C’est pourquoi vous comparez les données avant de donner votre accord.
- Si elle est arrivée chez la mauvaise personne, choisissez **Retirer l’invitation**. Dès lors, elle n’ouvre plus rien.

**Voir aussi:** [Se connecter à une entreprise sur un autre serveur](#se-connecter-à-une-entreprise-sur-un-autre-serveur)

<!-- anchor: user.money.customers.other-server.open -->
### Ouvrir une invitation d’un autre serveur

**Public:** Administrateur·rice · Propriétaire

Une autre entreprise vous a envoyé une invitation. Vous regardez qui elle est et donnez votre accord.

**Étapes**

1. Ouvrez le fournisseur ou le client concerné, choisissez **Connecter l’entreprise**, puis **Ouvrir une invitation**. Si vous n’avez pas encore de fiche, ouvrez **Espace**, puis **Entreprises liées**, et choisissez-y **Ouvrir une invitation**.
2. Collez le texte sous **Invitation**, ou utilisez **Scanner le code** si votre appareil a une caméra pour cela.
3. Choisissez **Voir l’entreprise**. Vous voyez les données sous **Reçu de** et le nom de l’autre serveur.
4. Si la page demande quel fournisseur ou client c’est, choisissez-en un ou créez-en un ; un nouveau est rempli avec ces données.
5. Comparez les données comme décrit sous [Voir et donner mon accord](#voir-et-donner-mon-accord). Ensuite un admin choisit **Donner mon accord**, et la fiche affiche **En attente de l’autre entreprise**.

**Bon à savoir**

- **Voir l’entreprise** indique au serveur d’où vient l’invitation seulement l’adresse et le numéro technique de votre serveur, et si la vôtre est une entreprise de test. Le nom, le pays et le numéro fiscal de votre entreprise n’y partent que lorsqu’un admin choisit **Donner mon accord**.
- Si l’autre entreprise veut être votre fournisseur, ouvrez l’invitation chez un fournisseur ; si elle veut être votre client, chez un client. La page le dit quand ce n’est pas le bon.
- Une invitation déjà utilisée, retirée, périmée ou incomplète ne peut pas être ouverte. Demandez-en une nouvelle.

**Voir aussi:** [Se connecter à une entreprise sur un autre serveur](#se-connecter-à-une-entreprise-sur-un-autre-serveur)

<!-- anchor: user.money.customers.other-server.agree -->
### Voir et donner mon accord

**Public:** Administrateur·rice · Propriétaire

Avant de donner votre accord, vous vous assurez que l’entreprise derrière l’invitation est bien celle que vous connaissez.

**Étapes**

1. Ouvrez le fournisseur ou le client et choisissez **Voir et donner mon accord**. Si vous avez ouvert une invitation, les mêmes données figurent sur cette page-là.
2. Lisez ce qui figure sous **Reçu de** : le nom, le pays, le **Numéro fiscal**, le serveur et s’il s’agit d’une **Entreprise réelle**.
3. Demandez à l’entreprise si tout cela est juste, par un contact que vous connaissez déjà, par exemple au téléphone. N’utilisez pas un numéro ou une adresse arrivés avec l’invitation.
4. Si tout est juste, un admin choisit **Donner mon accord**. La fiche affiche **Connectée** dès que l’autre serveur a répondu.

**Bon à savoir**

- **Reçu de** nomme le serveur qui a envoyé les données. Personne n’a vérifié si le nom et le numéro fiscal sont exacts : votre appel sert à cela.
- Si l’autre entreprise donne entre-temps d’autres informations, rien n’est convenu. La page montre les nouvelles données et nomme ce qui est **Différent maintenant**. Comparez à nouveau.
- Si quelque chose ne va pas, ne donnez pas votre accord. Choisissez **Terminer la connexion** sur la fiche et prévenez l’entreprise que vous connaissez.

**Voir aussi:** [Inviter une entreprise sur un autre serveur](#inviter-une-entreprise-sur-un-autre-serveur) · [Suspendre, renouveler ou terminer une connexion](#suspendre-renouveler-ou-terminer-une-connexion)

<!-- anchor: user.money.customers.other-server.state -->
### Suspendre, renouveler ou terminer une connexion

**Public:** Administrateur·rice · Propriétaire

La fiche du fournisseur ou du client montre où en est la connexion avec l’autre serveur, et vous décidez de la suite.

| Ce qui s’affiche | Ce que cela veut dire |
|---|---|
| **En attente de votre accord** | L’autre entreprise a donné son accord. Un admin de votre entreprise regarde et donne le sien. |
| **En attente de l’autre entreprise** | Vous avez donné votre accord ; la réponse de l’autre côté manque encore. |
| **Connectée** | Les deux ont donné leur accord. |
| **Suspendue par vous**, **Suspendue par l’autre entreprise** | La connexion reste, mais rien n’est échangé tant que le côté qui l’a suspendue ne la reprend pas. |
| **Terminée** | La connexion est finie. Une nouvelle demande une nouvelle invitation. |

**Étapes**

1. Pour une pause, choisissez **Suspendre**. **Reprendre** remet la connexion en marche.
2. Pour de nouvelles clés, choisissez **Renouveler les clés** et envoyez la nouvelle invitation comme la première. L’autre entreprise l’ouvre, et les deux donnent à nouveau leur accord. D’ici là, les anciennes clés restent valables.
3. Pour arrêter tout à fait, choisissez **Terminer la connexion** et confirmez. L’autre entreprise en est informée. Votre fournisseur ou client et tous les documents restent. Ce que deviennent les commandes en route : [Ce qui passe entre deux serveurs](#ce-qui-passe-entre-deux-serveurs).

**Bon à savoir**

- **Quand il faut de nouvelles clés.** Un téléphone ou une boîte mail contenant l’invitation est tombé entre de mauvaises mains, ou l’autre entreprise a changé de serveur. En cas de soupçon, choisissez d’abord **Suspendre**, puis **Renouveler les clés**, et **Reprendre** quand les deux ont donné leur accord.
- **Un autre serveur.** La page indique alors **Cette entreprise a maintenant un autre serveur.** et montre l’ancienne adresse et la nouvelle. Interrogez l’entreprise sur la nouvelle adresse par un contact que vous connaissez avant de donner votre accord.
- **Un message n’est pas arrivé.** Si l’autre serveur se tait longtemps, le message est renvoyé tout seul : demandez à l’entreprise si son serveur fonctionne. Si l’autre serveur n’a pas accepté le message, demandez à l’entreprise de voir cela avec son exploitant ; de nouvelles clés aident souvent.
- **Suspendre** et **Terminer la connexion** restent possibles après l’arrêt de **Entreprises sur d'autres serveurs**.

**Voir aussi:** [Se connecter à une entreprise sur un autre serveur](#se-connecter-à-une-entreprise-sur-un-autre-serveur) · [Ce qui passe entre deux serveurs](#ce-qui-passe-entre-deux-serveurs)

<!-- anchor: user.money.customers.other-server.order -->
### Commander à un fournisseur sur un autre serveur

**Public:** Administrateur·rice · Propriétaire

Vous envoyez une commande directement au serveur de votre fournisseur. Elle y arrive comme commande, et personne ne la saisit une deuxième fois.

Le fournisseur est [connecté](#se-connecter-à-une-entreprise-sur-un-autre-serveur), et les deux entreprises ont activé **Entreprises sur d'autres serveurs** dans [Fonctionnalités](https://fdittgen-png.github.io/deskilo/#/features). Vous utilisez aussi **Commander auprès des fournisseurs**, le fournisseur **Commandes clients**. Il vous faut le droit **Saisir les factures fournisseur**.

**Étapes**

1. Rédigez la commande comme d’habitude et ouvrez le brouillon dans [Bons de commande](https://fdittgen-png.github.io/deskilo/#/money/purchase-orders).
2. Choisissez **Envoyer au serveur du fournisseur**. La commande est maintenant **Envoyée**, et son contenu est figé.
3. Lisez sur la commande la suite : d’abord **En attente de remise**, puis **Reçue**.
4. Attendez **Confirmée**. Reçue ne veut pas dire acceptée : la commande compte dès que le fournisseur la confirme.

**Bon à savoir**

- **Ce que reçoit l’autre serveur.** Le numéro de la commande et le jour souhaité, chaque ligne avec son texte, son code article, sa quantité, son unité, son prix net et son taux de TVA, ainsi que le nom et l’adresse de votre entreprise. Rien de votre stock ni de vos notes.
- **Une seule voie à la fois.** Une commande partie vers le serveur du fournisseur ne part pas aussi par e-mail. Si un e-mail de cette commande est peut-être en route, dites d’abord s’il est arrivé. Après un refus ou une reprise, vous choisissez à nouveau la voie.
- **Quand vous ne pouvez pas envoyer.** Les deux côtés doivent avoir accepté la connexion, et elle ne doit pas être suspendue ; la page le dit. Une commande a de 1 à 100 lignes, dans la devise dans laquelle le fournisseur prend les commandes.

**Voir aussi:** [Où en est une commande vers un autre serveur](#où-en-est-une-commande-vers-un-autre-serveur) · [Quand une commande indique À vérifier](#quand-une-commande-indique-à-vérifier) · [Ce qui passe entre deux serveurs](#ce-qui-passe-entre-deux-serveurs)

<!-- anchor: user.money.customers.other-server.order-state -->
### Où en est une commande vers un autre serveur

**Public:** Administrateur·rice · Propriétaire

Votre commande dit où elle en est sur le serveur du fournisseur, et depuis quand. Dans la liste des bons de commande, vous le lisez sous **Serveur**.

| Ce qui est écrit | Ce que cela veut dire |
|---|---|
| **En attente de remise** | La commande est en route vers le serveur du fournisseur. |
| **Reçue** | Le serveur du fournisseur l’a. Personne ne l’a encore acceptée. |
| **Confirmée** | Le fournisseur accepte la commande telle que vous l’avez envoyée. Elle compte. |
| **Refusée** | Le fournisseur ne la prend pas ; le motif est écrit à côté. La commande est de nouveau un brouillon. |
| **Reprise en cours** | Vous la reprenez, et le serveur du fournisseur n’a pas encore répondu. |
| **Reprise** | Le fournisseur n’a plus la commande. Elle est de nouveau un brouillon. |
| **À vérifier** | Quelqu’un doit la regarder, voir [Quand une commande indique À vérifier](#quand-une-commande-indique-à-vérifier). |

**Étapes**

1. Pour reprendre une commande que personne n’a confirmée, choisissez **Reprendre la commande** et confirmez. Le fournisseur peut la confirmer avant que cela ne lui parvienne : la commande reste alors valable et indique **Confirmée**.
2. Si le fournisseur a refusé, lisez le motif, modifiez le brouillon et choisissez encore une fois **Envoyer au serveur du fournisseur**. Vous pouvez aussi l’envoyer autrement.
3. Si le fournisseur a confirmé, regardez sous **Ce qui a été choisi** : pour chaque ligne que son serveur n’a pas pu reconnaître, vous y lisez l’article choisi par le fournisseur, ou que la ligne est vendue telle qu’écrite.

**Bon à savoir**

- **Ce qui a été choisi** n’apparaît pas quand chaque ligne était claire.
- Une commande confirmée ne peut plus être reprise. Si vous l’annulez, prévenez vous-même le fournisseur.
- **Dans la démo,** avec le regard **Le propriétaire**, les bons de commande au torréfacteur montrent la plupart de ces états.

**Voir aussi:** [Commander à un fournisseur sur un autre serveur](#commander-à-un-fournisseur-sur-un-autre-serveur) · [Répondre à une commande d’un autre serveur](#répondre-à-une-commande-dun-autre-serveur) · [Quand une commande indique À vérifier](#quand-une-commande-indique-à-vérifier)

<!-- anchor: user.money.customers.other-server.order-answer -->
### Répondre à une commande d’un autre serveur

**Public:** Administrateur·rice · Propriétaire

Un client sur un autre serveur a commandé chez vous. La commande est déjà un brouillon parmi vos commandes clients ; vous la confirmez ou la refusez.

Il vous faut le droit **Émettre les factures et rapprocher les paiements**, et **Commandes clients** et **Entreprises sur d'autres serveurs** activées dans [Fonctionnalités](https://fdittgen-png.github.io/deskilo/#/features).

**Étapes**

1. Ouvrez la commande depuis [Ce qui vous attend](https://fdittgen-png.github.io/deskilo/#/attention), où il est écrit **Répondre à la commande de …**, ou depuis [Commandes clients](https://fdittgen-png.github.io/deskilo/#/money/orders), où il est écrit **Attend votre réponse**. Elle dit qui l’a envoyée et quand.
2. Une ligne que votre serveur n’a pas pu reconnaître dit pourquoi : aucun article n’a ce code, plusieurs conviennent, la variante manque, ou l’unité n’est pas connue ici. Choisissez **Choisir** à côté.
3. Cherchez l’article demandé et indiquez sa variante s’il en a, ou choisissez **Vendre tel qu'écrit**.
4. Quand plus aucune ligne n’attend, choisissez **Confirmer la commande**. L’acheteur lit qu’elle compte et ce que vous avez choisi.
5. Si vous ne prenez pas la commande, choisissez **Refuser** et écrivez **Pourquoi vous refusez**. L’acheteur lit le motif, et le brouillon d’ici disparaît.

**Bon à savoir**

- **Où va la marchandise.** La commande indique **À livrer à** avec l'adresse de l'acheteur. Le brouillon ne la reprend pas de lui-même : saisissez-la si vous livrez.
- **Vous confirmez ce qui a été commandé.** Le texte, la quantité et le prix restent tels que l’acheteur les a envoyés, sans remise et sans les frais que DesKilo ajoute sinon de lui-même. Si autre chose doit valoir, refusez et dites ce que vous pouvez proposer.
- **Vendre tel qu'écrit** ne rattache la ligne à aucun de vos articles ; votre stock ne la compte donc pas.
- **Reprise.** Si l’acheteur reprend la commande avant votre réponse, le brouillon disparaît de lui-même. Une fois que vous avez confirmé, aucun des deux côtés ne peut modifier la commande tant que la connexion dure.
- **Dans la démo,** avec le regard **Le propriétaire**, une commande d’Atelier Lumi attend parmi les commandes clients, avec une ligne à choisir.

**Voir aussi:** [Où en est une commande vers un autre serveur](#où-en-est-une-commande-vers-un-autre-serveur) · [Quand une commande indique À vérifier](#quand-une-commande-indique-à-vérifier) · [Ce qui passe entre deux serveurs](#ce-qui-passe-entre-deux-serveurs)

<!-- anchor: user.money.customers.other-server.order-check -->
### Quand une commande indique À vérifier

**Public:** Administrateur·rice · Propriétaire

Il s’est passé quelque chose qu’aucun serveur ne peut décider à votre place. La commande dit pourquoi, et [Ce qui vous attend](https://fdittgen-png.github.io/deskilo/#/attention) l’affiche sous **Vérifier la commande avec …**.

| Ce qui s’est passé | Ce que vous faites |
|---|---|
| Les deux serveurs ont des commandes différentes sous le même nom. | Comparez les lignes avec l’autre entreprise et convenez de celle qui compte. |
| Une réponse est arrivée qui ne correspond pas à la commande. Rien n’a été changé. | Demandez à l’autre entreprise ce qu’elle voit chez elle. |
| La connexion a pris fin alors que la commande était en route. | Demandez à l’autre entreprise si elle a la commande avant tout nouvel envoi. |
| La commande était confirmée, puis elle a été annulée ici. | Prévenez l’autre entreprise : elle ne l’apprend pas d’elle-même. |
| L’autre entreprise ne prend pas de commandes d’autres serveurs pour le moment. | Demandez-lui de l’activer, ou envoyez la commande autrement. |
| Le fournisseur prend les commandes dans une autre devise. | Changez la devise, ou envoyez la commande autrement. |
| L’autre serveur accepte moins de lignes. | Répartissez la commande en plusieurs. |
| Le serveur du fournisseur n’a pas pu en faire un brouillon. | Demandez au fournisseur ce qui manque, puis renvoyez-la. |
| L’un des côtés est une entreprise réelle, l’autre une entreprise de test. | Connectez-vous au bon côté de l’autre entreprise. |
| L’autre serveur n’a pas pu lire le message. | Demandez aux deux exploitants de comparer leurs versions, et réglez la commande directement en attendant. |

**Étapes**

1. Ouvrez la commande et lisez la phrase sous **À vérifier**.
2. Réglez la question comme le dit le tableau.
3. Choisissez **J'ai vérifié**. La commande quitte alors **Ce qui vous attend** ; rien d’autre ne change.

**Bon à savoir**

- **Le serveur du fournisseur ne l’a pas prise.** La commande est alors de nouveau un brouillon : modifiez-la et renvoyez-la, ou envoyez-la autrement.
- **La connexion est terminée.** Une commande qui n’est jamais partie est de nouveau un brouillon ; une commande déjà partie reste **Envoyée**. Chez le fournisseur, le brouillon reste : il peut être confirmé ou supprimé comme d’habitude, mais l’acheteur ne l’apprend pas de lui-même.

**Voir aussi:** [Où en est une commande vers un autre serveur](#où-en-est-une-commande-vers-un-autre-serveur) · [Répondre à une commande d’un autre serveur](#répondre-à-une-commande-dun-autre-serveur) · [Se connecter à une entreprise sur un autre serveur](#se-connecter-à-une-entreprise-sur-un-autre-serveur)

<!-- anchor: user.money.customers.other-server.exchange -->
### Ce qui passe entre deux serveurs

**Public:** Administrateur·rice · Propriétaire

Deux entreprises connectées sur des serveurs différents échangent des commandes, mais pas encore tout ce qui en découle. Le reste, vous le faites comme avant.

| Quoi | Entre deux serveurs |
|---|---|
| Une commande | Va au fournisseur ; l’acheteur peut la reprendre tant qu’elle n’est pas confirmée. |
| La réponse du fournisseur | Va à l’acheteur : confirmée, ou refusée avec le motif. |
| La modification ou l’annulation d’une commande confirmée | Ne passe pas. Convenez-en directement ; celui qui annule prévient l’autre. |
| Devis, livraisons, factures, avoirs et paiements | Ne passent pas encore. Envoyez-les et enregistrez-les comme aujourd’hui. |

**Bon à savoir**

- **Suspendue.** Rien ne passe, dans aucun sens. Une commande ou une réponse en route attend et part après **Reprendre**. Une nouvelle commande peut partir par e-mail entre-temps.
- **Terminée.** Les commandes auxquelles personne n’avait répondu indiquent **À vérifier** des deux côtés. Les commandes confirmées restent telles quelles.
- **L’autre serveur se tait.** Le message est renvoyé tout seul. Vous n’avez pas à envoyer la commande une deuxième fois.
- **Désactivé.** Sans **Entreprises sur d'autres serveurs**, plus aucune commande ne part ni n'est reçue. Une commande en route peut encore recevoir sa réponse ou être reprise sur sa page.

**Voir aussi:** [Commander à un fournisseur sur un autre serveur](#commander-à-un-fournisseur-sur-un-autre-serveur) · [Répondre à une commande d’un autre serveur](#répondre-à-une-commande-dun-autre-serveur) · [Se connecter à une entreprise sur un autre serveur](#se-connecter-à-une-entreprise-sur-un-autre-serveur)

<!-- anchor: user.money.invoices.linked -->
### Envoyer une facture directement à une entreprise liée

**Public:** Administrateur·rice · Propriétaire

Votre client est une entreprise liée, et votre facture doit y arriver sans passer par un PDF. Il vous faut le droit d'émettre des factures, et le lien doit être confirmé.

**Étapes**

1. Préparez la facture ou l'avoir comme d'habitude, jusqu'à la dernière étape avant l'émission.
2. Regardez la ligne cochée **Va directement à** avec le nom de l'entreprise. Laissez-la cochée pour remettre la facture ; décochez-la pour l'envoyer vous-même. Si le client est lié à plusieurs entreprises, l'application demande à la place **À quelle entreprise va-t-elle ?** et nomme chacune d'elles : choisissez-en une, ou **À aucune d’elles**.
3. Émettez la facture. Elle est remise aussitôt après, et l'application affiche **Remise à** avec le nom de l'entreprise.
4. Ouvrez la facture plus tard pour savoir où elle en est : **Remise à** avec le nom et le jour, ou **Non remise** avec **Renvoyer**.

**Bon à savoir**

- **Non remise.** La facture est émise et reste telle quelle ; seul le chemin vers l'autre entreprise n'a pas abouti, ou la ligne a été décochée. **Renvoyer** la remet ; quel que soit le nombre d'envois, l'autre entreprise ne l'a qu'une fois.
- **Pas de factures reçues là-bas.** Si l'autre entreprise ne tient pas ses achats dans DesKilo, l'application dit qu'elle ne reçoit pas de factures ici. Envoyez le PDF comme avant.
- **Une facture plus ancienne.** Une facture émise avant la confirmation du lien ne part pas d'elle-même. Ouvrez-la, choisissez **Plus**, puis **Envoyer à** avec le nom de l'entreprise.
- **Plusieurs entreprises liées.** L'application n'en choisit aucune pour vous. Sans réponse, la facture est émise, ne va nulle part, et l'application affiche **Non remise : choisissez sur la facture à quelle entreprise elle va**. Ouvrez la facture et choisissez **Envoyer à** avec le nom de l'entreprise ; il y a un bouton pour chacune. C'est aussi possible après **À aucune d’elles**. Dès qu'une entreprise a la facture, celle-ci ne va à aucune autre.
- **L'avoir suit sa facture.** Il va à l'entreprise qui a la facture, et l'application ne pose pas la question une seconde fois.
- **Quand le lien a pris fin.** L'entreprise garde la facture qu'elle a. Un avoir sur cette facture affiche **Ne va pas à … : la liaison a pris fin**, avec le nom de l'entreprise, et ne va à aucune autre. Envoyez-le en PDF.
- **Plusieurs factures à la fois.** Chaque client a sa propre ligne, et les factures sont remises l'une après l'autre. Celles qui n'ont pas été remises sont nommées.
- Vous voyez que la facture a été remise, et rien d'autre : si l'autre entreprise l'a lue, approuvée ou payée, c'est elle qui vous le dit.
- La ligne manque tant que le lien attend sa réponse. Une facture annulée ne peut pas être envoyée.

**Voir aussi:** [Travailler avec une entreprise liée](#travailler-avec-une-entreprise-liée) · [Une facture client sans mois](#une-facture-client-sans-mois) · [Une facture d’une entreprise liée](#une-facture-dune-entreprise-liée)

<!-- anchor: user.money.invoices.standalone -->
### Une facture client sans mois

**Public:** Administrateur·rice · Propriétaire

Vous avez rendu un service à un client désigné aujourd'hui (une consultation, un cours, un livrable convenu) et vous voulez le facturer tout de suite, sans réservation, sans abonnement ni mois derrière. Il faut le droit d'émettre des factures et la fonction **Factures ponctuelles**.

[Simulation en anglais](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=fr-invoice) · Sam facture un cours à Willow Yoga. Comparez la facture de vente de Sam et la facture fournisseur enregistrée par le studio.

**Étapes**

1. Ouvrez **Factures**, touchez **Nouvelle** et choisissez **Facture de biens ou de services**. L’autre choix, **Facture du mois d’un membre**, concerne un mois de réservations et de services ; si votre entreprise ne peut utiliser que l’un des deux, il s’ouvre directement.
2. Choisissez le **client**. La liste montre d'abord vos clients à facturer, puis les membres ; à partir de huit noms, vous pouvez chercher par nom ou par ville. **Nouveau client**, la dernière ligne, en ajoute un et revient avec lui déjà choisi. Le nom, l'adresse et le numéro de TVA figurent ensuite sous le champ, puis sur la facture vérifiée ; **Modifier** ouvre la fiche d'où ils viennent. Indiquez ensuite la date de la prestation et l'échéance.
3. Ajoutez les lignes : une description, une quantité, une unité et un prix. Choisir un article du catalogue est facultatif : une prestation ponctuelle s'écrit en toutes lettres. Un article apporte son prix, **Le prix est TTC** et son taux. Sous le prix figure son origine : **Prix négocié** avec ce client, ou **Prix catalogue**. Les lignes forment le même tableau que sur [un devis](#devis) : la touche Entrée dans le prix unitaire de la dernière ligne commence la suivante.
4. Choisissez **Vérifier la facture**. L'aperçu montre les montants et la taxe exactement comme ils seront émis, ou ce qui manque encore.
5. Choisissez **Émettre la facture** pour confirmer. La facture est numérotée, conservée telle qu'émise et ouverte.

**Bon à savoir**

- Un autre client ou une autre date de prestation apporte le prix qui vaut pour eux. Un prix que vous avez saisi reste, tout comme le prix d’un brouillon enregistré. Un prix qui n’a pas pu être lu est signalé sous le prix.
- Le taux de TVA montre toujours son chiffre et son origine : l’article, le service ou le taux habituel de l’entreprise. Une entreprise qui ne facture pas de TVA ne voit aucun taux, seulement le motif en vigueur.
- **Travaux sur un bâtiment ou un terrain à l'étranger.** Ils sont taxés là où se trouve le bâtiment. Une ligne issue d'un projet de ce type de prestation, ou d'un service dont le **Lieu de prestation** est **Rattaché aux locaux**, demande le **Pays du bâtiment** sous **Plus sur cette ligne**. Il commence par votre propre pays ; chez vous, rien ne change. Pour un autre pays, activez **Le client doit la TVA dans ce pays** une fois que vous savez que c'est le cas.
- **Tant que ce n'est pas confirmé, la facture n'est pas émise.** La ligne dit ce qu'il faut faire, et **Aller au champ** y mène. Seule une entreprise peut être facturée ainsi : si le client en est une, réglez **Facturé comme** sur **Professionnel** dans sa fiche. Pour un client particulier, vous devrez peut-être vous immatriculer à la TVA dans ce pays. L'application ne vous immatricule nulle part et ne donne aucun taux de TVA d'un autre pays : en cas de doute, demandez à un conseiller fiscal.
- **Quand la question revient.** Un autre client, un autre pays ou un autre type de prestation annule la confirmation. Un client dont vous avez réglé le **Traitement TVA** sur **TVA nationale** est aussi concerné par la question pour un bâtiment à l'étranger.
- **La raison d'une ligne sans TVA** figure à côté d'elle sur la facture vérifiée. Une entreprise de Cologne qui repeint un bureau à Strasbourg pour une entreprise française lit : « Sans TVA : le bâtiment se trouve dans ce pays : France, la TVA y est due ».
- **Un devis ne demande pas encore le pays**, une commande client non plus. Quand vous en faites la facture, vérifiez sur la ligne le pays du bâtiment avant de l'émettre.
- Une entreprise française qui facture la TVA voit **Bien ou service ?** sur une ligne écrite en toutes lettres. Sa facture indique alors si elle porte sur des biens, des services ou les deux ; tant qu’une ligne reste sans réponse, elle n’indique rien. Un article ou un service du catalogue et une location le disent d’eux-mêmes.
- La liste **Unité** contient les unités de votre entreprise et, avec elles, heure, jour, semaine, mois, année et forfait. Une nouvelle ligne commence à la pièce.
- Le prix convenu avec un client vaut aussi sur une facture, même si l’entreprise n’utilise ni devis ni commandes. Si le prix ne peut pas être lu, un prix que vous avez saisi reste, et la ligne indique **Le prix configuré n'a pas pu être lu. Réessayez.** ; aucun autre prix ne prend sa place.
- Le même champ client figure sur un devis et sur une commande. Un **Client sans nom** n'a pas encore de nom : choisissez-le, et sa fiche s'ouvre pour que vous puissiez le saisir.
- La facture n'a pas de mois de facturation : une seconde facture distincte du même client le même mois est sa propre facture, et la facture mensuelle, s'il y en a une, reste intacte.
- Les montants et la taxe sont toujours calculés par le serveur, jamais repris de l'écran ; le prix est dans la devise de l'établissement.
- Votre brouillon reste tel quel quand vous redimensionnez la fenêtre ou qu'une vérification est refusée. Si la réponse à **Émettre la facture** n'arrive pas, la même confirmation n'émet jamais une seconde facture : cherchez-la à nouveau.
- Modifier ensuite le catalogue ou le client ne change jamais une facture émise.
- Quand le client paie, ouvrez la facture et touchez **Paiement reçu** : voir [Suivre une facture](#suivre-une-facture).
- Une ligne vendue depuis le stock démarre dans l’unité de vente de l’article : le sélecteur **Unité** propose les unités dont l’article se convertit (ses unités de vente, d’achat et de stock et celles qui s’y convertissent), les mêmes que la facture acceptera. Une ligne sans article, ou un article non suivi en stock, propose les unités de l’entreprise. Le même sélecteur et la même règle servent les ventes, devis, achats, réceptions et missions Pour une unité dont l’article ne se convertit pas encore, un membre qui peut modifier l’article a **Ajouter une conversion…** en fin de liste : choisissez l’unité, indiquez combien d’unités de l’article elle contient (1 carton = 12 pièces), et la ligne la prend. Les unités se créent dans la page Données de référence..
- Quand il manque l'adresse, la réponse sur la TVA ou un numéro de votre entreprise, **Le saisir maintenant** ouvre **Ce que vos factures doivent indiquer**. Rien d'autre n'est demandé ; touchez **Enregistrer** et vous revenez à la facture.

**Voir aussi:** [Clients facturés](#clients-facturés) · [Payer des factures sans mois](#payer-des-factures-sans-mois)

<!-- anchor: user.money.invoices.goods -->
### Des biens sur une facture

**Public:** Administrateur·rice · Propriétaire

Une ligne marquée **Vendu depuis le stock** sur une facture sans mois (ou sur un devis accepté que vous facturez) vend un article que vous gardez en stock. Le stock suit la facture.

**Bon à savoir**

- L'émission fait sortir les biens. Quand vous choisissez **Émettre la facture**, les biens partent du lieu nommé dans **Réglages du stock** → **Règles du stock** → **Lieu d’où partent les biens vendus sur facture**, dans la même étape que la numérotation de la facture. Un article suivi par lot part du lot que la ligne nomme, sinon de la date de péremption la plus proche ; un article suivi pièce par pièce part avec les pièces que la ligne nomme.
- Un manque est signalé avant l'émission. **Vérifier la facture** nomme la ligne dont les biens ne sont pas disponibles. Son émission est refusée, et rien n'est numéroté, sauf si l'entreprise autorise **Le stock peut passer sous zéro**. Même alors, un article suivi par lot ou pièce par pièce ne passe jamais sous zéro.
- Marquer la facture comme erronée fait revenir les biens. **Marquer comme erronée** les ramène au lieu d'où ils sont partis, avec leur lot et leurs pièces, enregistrés comme un retour client de cette facture. Les biens que le client a déjà rendus par le stock ne reviennent pas une seconde fois.
- Une facture mensuelle ne porte aucun article en stock, et son stock n'est pas touché.
- La marchandise qui part dans un autre pays, ou chez un client sans pays, est vérifiée avant l’émission. [Commandes clients](#commandes-clients) dit ce qui est demandé et qui peut répondre.

**Voir aussi:** [Une facture client sans mois](#une-facture-client-sans-mois) · [Choisir une ligne parmi vos services](#choisir-une-ligne-parmi-vos-services)

<!-- anchor: user.money.invoices.credit-note -->
### Avoirs

**Public:** Administrateur·rice · Propriétaire

Un avoir corrige une facture sans mois émise à bon droit : le client rend deux articles sur trois, ou une prestation s'est révélée plus petite. C'est un document numéroté à part entière qui cite la facture et les lignes et quantités qu'il crédite, aux prix et à la TVA facturés. Il vous faut le droit d'émettre des factures et la fonctionnalité **Avoirs sur factures**.

**Étapes**

1. Ouvrez la facture et choisissez **Plus** → **Corrections** → **Émettre un avoir**.
2. Indiquez, ligne par ligne, la quantité à créditer. Chaque ligne dit ce qui reste à créditer ; **Tout créditer** les remplit toutes.
3. Choisissez le **Motif** : **Endommagé**, **Mauvais article**, **Prix convenu après coup**, ou **Autre motif** pour l'écrire avec vos propres mots.
4. Si la facture contient des marchandises, choisissez sous **Où vont les marchandises ?** : **Retour à leur emplacement**, **Un autre emplacement** ou **Le client les garde**.
5. Touchez **Vérifier les montants** et lisez **HT**, **TVA** et **Total**. En dessous figure **Reste à payer ensuite** ou **À rembourser**. **Modifier la saisie** ramène en arrière, et ce que vous avez saisi est gardé.
6. Choisissez **Émettre l’avoir**. Il prend son numéro dans la série des avoirs et apparaît dans la liste des factures.

**Bon à savoir**

- Un avoir ou marquer comme erronée. **Marquer comme erronée** dit que la facture n'aurait jamais dû être émise, et une facture de remplacement suit. Un avoir garde la facture telle quelle et en corrige une partie ou la totalité. Dès qu'une facture a un avoir, ce sont ses avoirs qui la corrigent : elle ne peut plus être marquée comme erronée, et **Annuler cette facture, émise par erreur** n'est plus proposé.
- Jamais plus que ce qui a été facturé. Une ligne peut être créditée en plusieurs avoirs, mais jamais au-delà de sa quantité facturée ; l'avoir qui prend le reste d'une ligne prend exactement ce qui reste de son montant.
- Il réduit la facture une seule fois. Ce que l'avoir déduit n'est plus demandé : ni sur la facture, ni dans une relance, ni au rapprochement d'un paiement. Une facture soldée par les deux indique par exemple **Soldée : 3 559,20 € payés, 177,60 € crédités**, et son avoir **Déduit de la facture**.
- Seul ce que le client a payé en trop est remboursé. **Rembourser les avoirs** sous **À faire** ne cite un avoir que tant qu'il reste quelque chose à rembourser, et le client porte alors **Vous devez** avec le montant.
- Où le trouver. Le filtre **Avoirs** au-dessus de la liste des factures les montre tous, chacun nommé et avec un montant négatif, ou de 0,00 quand la marchandise rendue et sa consigne s'annulent ; ils réduisent le chiffre **Facturé** de leur mois. Sous **Ce qui s’est passé**, la facture nomme ses avoirs et l'avoir sa facture : touchez l'un pour l'ouvrir. Dessous figurent le motif, s'il a été enregistré, et ce qui a été remboursé et quand.
- Les marchandises vont où vous le choisissez. Pour des marchandises endommagées, **Le client les garde** est proposé, sinon **Retour à leur emplacement**. Celles qui reviennent sont enregistrées comme un retour client de l'avoir, jamais plus que ce qui est encore chez le client : les biens déjà rendus par le stock comptent.
- Ce qui est imprimé. Le client lit la facture corrigée, les lignes créditées avec leur TVA et le motif.
- Avoirs désactivés. **Plus** montre alors **Émettre un avoir (désactivé)**. Touchez-le et choisissez **Activer et continuer**. Il faut pour cela le droit **Modifier les réglages de l'espace** ; sans lui, vous lisez qui peut le faire.
- Un passage en perte prend le montant qui reste dû après les avoirs.
- La facture électronique cite la facture. La facture électronique d'un avoir (UBL, ou le CII contenu dans le Factur-X) indique le numéro et la date de la facture qu'il crédite. Si cette facture ne peut pas être lue, la facture électronique n'est pas produite et vous en êtes averti.
- Si la réponse à **Émettre l’avoir** n'arrive pas, cherchez-le d'abord. Tant qu'elle n'est pas connue, les données restent telles qu'envoyées, et les renvoyer ne crédite jamais deux fois.

**Voir aussi:** [Rembourser un avoir au client](#rembourser-un-avoir-au-client) · [Une facture client sans mois](#une-facture-client-sans-mois) · [Des biens sur une facture](#des-biens-sur-une-facture)

<!-- anchor: user.money.invoices.pay-back -->
### Rembourser un avoir au client

**Public:** Administrateur·rice · Propriétaire

L'entreprise doit de l'argent à un client sur un avoir. Vous enregistrez combien est remboursé, quel jour et de quelle façon, en une fois ou en plusieurs parties.

**Étapes**

1. Ouvrez l'avoir et touchez **Rembourser**. Vous le trouvez aussi sous **À faire**, dans **Rembourser les avoirs**.
2. Vérifiez le **Montant**. Tout ce qui est dû est proposé ; saisissez moins pour rembourser une partie.
3. Choisissez le **Jour** : du jour de l'avoir à aujourd'hui.
4. Choisissez le **Mode de remboursement** : **Espèces**, **Virement**, **Carte** ou **Autre**. Pour ne pas verser d'argent, [gardez le montant en crédit](#garder-le-montant-en-crédit).
5. Lisez la ligne du bas : elle dit ce qui restera à rembourser. Touchez **Rembourser**.

**Bon à savoir**

- Le reste demeure ouvert. L'avoir reste dans **Rembourser les avoirs** jusqu'à ce que tout soit remboursé. Sa page cite chaque partie avec son montant, son jour et son mode.
- DesKilo enregistre le remboursement, mais n'envoie pas l'argent. Faites le virement auprès de votre banque.
- Une seconde personne doit parfois valider, selon la règle pour **Remboursement** dans les [Règles de validation](#règles-de-validation-domaine-par-domaine). Le remboursement compte dès qu'il est validé ; d'ici là, aucun autre ne peut être saisi pour cet avoir.
- Le seuil **Seulement au-delà de ce montant** compte toutes les parties d'un avoir ensemble. Même une petite partie demande donc la validation dès que les parties atteignent le seuil.

**Voir aussi:** [Avoirs](#avoirs) · [Garder le montant en crédit](#garder-le-montant-en-crédit)

<!-- anchor: user.money.invoices.keep-credit -->
### Garder le montant en crédit

**Public:** Administrateur·rice · Propriétaire

Le client achètera de nouveau et accepte d'utiliser le montant d'un avoir pour la prochaine facture.

**Étapes**

1. Ouvrez l'avoir et touchez **Rembourser**.
2. Saisissez le **Montant** : la totalité ou une partie.
3. Sous **Mode de remboursement**, choisissez **Garder en crédit pour la prochaine facture**, puis touchez **Garder en crédit**.
4. Une fois la prochaine facture émise, ouvrez-la, choisissez **Plus** → **Rapprocher un paiement**, puis le crédit.

**Bon à savoir**

- Aucun argent ne sort. Le montant ne compte ni comme versé ni, quand il paie la prochaine facture, comme encaissé.
- Vous choisissez la facture. Le crédit n'est pas déduit d'une facture de lui-même.
- Pour la seconde personne, les règles sont les mêmes que pour un remboursement.

**Voir aussi:** [Rembourser un avoir au client](#rembourser-un-avoir-au-client) · [Rapprocher un paiement reçu](#rapprocher-un-paiement-reçu)

<!-- anchor: user.money.quotes -->
### Devis

**Public:** Administrateur·rice · Propriétaire

Ouvrez **Ventes et encaissements** puis **Devis**. C'est ici que vous faites une offre à un client facturé avant de le facturer.

Choisissez **Nouveau devis**, le client, les dates et ajoutez les lignes. **Enregistrer le brouillon** le garde ; **Envoyer** fige cette révision, prend la référence suivante de la série des devis et calcule les montants d'après vos propres réglages fiscaux. Un brouillon n'affiche aucun montant : ils n'existent qu'une fois le devis envoyé. Un devis envoyé ne change jamais : **Modifier** crée une autre révision et **Annuler le devis** le retire. Une offre dont la date est passée est lue comme expirée. Un devis ne facture, ne comptabilise et n'encaisse rien ; la facturation d'un devis accepté vient ensuite.

**Les lignes forment un tableau.** Sur un ordinateur ou une tablette, chaque ligne est une rangée : **Description**, **Quantité**, **Unité**, **Prix unitaire**, **Taux de TVA** et **Total** ; **Souhaitée pour le** n'est une colonne que si les lignes ont leurs propres jours. Sur un téléphone, chaque ligne est une carte. Une ligne que vous n'avez pas commencée propose tout de suite son article et son service. Ce qu'une ligne peut avoir d'autre (son article, son service et sa variante, où va la marchandise, **Le prix est TTC**, pour combien d'unités vaut le prix, d'où vient le prix) s'ouvre dessous avec le bouton **Plus sur cette ligne** ; une marque sur le bouton dit que quelque chose y est renseigné, et une ligne à laquelle il en manque un élément s'ouvre d'elle-même. Sous un prix unitaire TTC, il est écrit **TVA comprise**. La touche Tab parcourt la rangée dans l'ordre de lecture, et la touche Entrée dans le prix unitaire de la dernière ligne, ou dans son numéro, commence la suivante. Une commande et une facture sans mois s'écrivent de la même façon.

<p><img src="images/user-money-quotes.fr.ba30ca6c4.jpg" width="560"></p>

**Un brouillon peut attendre inachevé.** **Enregistrer le brouillon** garde aussi un devis dont les lignes n'ont pas encore de texte, d'article, de variante, de quantité, de prix ou d'unité. Rien n'est rempli à votre place : un prix que vous laissez de côté reste vide, il n'est pas de 0, et un article dont les variantes ont leurs propres prix n'a pas de prix tant que vous n'avez pas choisi la variante. À la place du total, le devis indique alors **Total dès que chaque ligne a un prix**. La page nomme la première ligne à laquelle il manque quelque chose et dit quoi y faire ; **Aller au champ** vous y conduit. **Envoyer** n'envoie rien tant qu'il manque une partie, ni dans l'éditeur ni sur la page du devis, où **Aller au champ** ouvre l'éditeur sur ce champ.

Si le client veut les articles pour un jour précis, indiquez **Souhaitée pour le**. Ce jour vaut alors pour chaque ligne : chacune l'affiche, verrouillé, jusqu'à ce que vous l'effaciez pour donner aux lignes leurs propres jours. Il ne peut pas précéder la date du devis. Une commande faite du devis reprend ce jour, sauf s'il est déjà passé.

**D'où vient le prix d'une ligne.** Une ligne qui vend un article ou une prestation de votre catalogue prend son prix configuré, pour le client et la date du document, et indique sous la ligne d'où il vient. Un prix convenu avec ce client pour l'article passe en premier (**Prix négocié**). Sinon, c'est le plus bas entre la promotion du jour (**Prix promotionnel**), ou le **Prix catalogue** sans promotion, et le prix catalogue moins le pourcentage convenu avec le client (**Remise négociée**). Le prix catalogue, et le pourcentage s'il y en a un, figurent à côté. Touchez l'origine du prix pour voir le prix appliqué, le prix catalogue qu'il remplace et le premier jour de l'accord avec le client. Saisissez un autre prix et la ligne affiche **Prix saisi à la main** : il reste, même quand vous changez la quantité, jusqu'à ce que vous choisissiez **Reprendre le prix configuré**. Quand **Négociations tarifaires** ou **Promotions** est désactivé, cette partie ne compte pas. Si un prix configuré a changé depuis l'enregistrement du brouillon, l'envoi du devis est refusé avec les deux prix : ouvrez le brouillon et enregistrez-le pour reprendre les nouveaux, vérifiez-les, puis envoyez-le.

Quand le client a répondu, choisissez **Enregistrer la réponse** sur un devis envoyé : vous enregistrez sa réponse comme émetteur (accepté ou refusé, la date, comment elle vous est parvenue) ; c'est votre trace, pas sa signature, et une offre dont la date est passée ne peut plus être acceptée. Pour un devis accepté, choisissez **Facturer ce devis**, fixez les dates et **Vérifier la facture** : la facture est prévisualisée d'après la révision acceptée et comparée à ce qui a été accepté. Si elle diffère (la date, les données du client ou les faits fiscaux ont changé), vous confirmez que vous l'avez revue ; ce qui ne peut pas encore être émis est nommé. Puis **Émettre la facture** : un devis donne une seule facture, en plus de celle de son acompte, quoi qu'il arrive ensuite à cette facture. Pour être payé d'une partie avant de facturer, voyez [Un acompte sur un devis](#un-acompte-sur-un-devis).

La durée pendant laquelle un nouveau devis reste valable quand vous n’indiquez pas de date de fin, et la validité la plus longue que vous acceptez, sont vos propres réglages : **Un nouveau devis est valable pendant** (30 jours au départ) et **Un devis peut être valable au maximum** (365 jours au départ), dans les paramètres de l’espace. Une validité plus longue est refusée à l’enregistrement du devis.

**Numéros de ligne.** Chaque ligne d'un devis ou d'une commande client porte un numéro de quatre chiffres au plus, et les lignes se suivent dans l'ordre de leurs numéros. Un nouveau document numérote ses lignes 0010, 0020, 0030 ; une ligne ajoutée à la fin prend le dernier numéro plus 10. Les flèches à côté du numéro d'une ligne la montent ou la descendent : elle prend un numéro entre ses nouvelles voisines (la moitié du premier tout en haut) et les autres lignes gardent le leur. Seulement quand aucun numéro n'y est libre, les lignes suivantes avancent d'un, jusqu'au prochain écart, et une note nomme les lignes modifiées. Vous pouvez saisir un numéro vous-même, écrit comme vous le voulez (007 reste 007) : des chiffres uniquement, de 1 à 9999, et aucun numéro qu'une autre ligne porte déjà (007 et 0007 sont le même numéro). **Renuméroter les lignes** remet chaque ligne à 0010, 0020, …. Une commande faite d'un devis garde les numéros du devis, et le devis et la confirmation de commande imprimés les montrent. L'écart de 10 est votre réglage **Les lignes des devis et commandes sont numérotées par pas de**, dans les paramètres de l'espace.

Quand votre client commande avec ses propres numéros, ils vous mènent à l’article : voir [Codes des clients](#codes-des-clients).

Sur un devis envoyé, **Partager le PDF** ouvre l’offre comme un document : un devis, avec sa propre référence et sa durée de validité, le client, les lignes et ce qu’elles représentent telles qu’elles ont été figées à l’envoi (le net, la TVA par taux et le total). Ce n’est jamais une facture et il ne porte aucun numéro de facture. Vous pouvez le consulter, l’enregistrer ou le partager.

<!-- anchor: user.money.quotes.deposit -->
### Un acompte sur un devis

**Public:** Administrateur·rice · Propriétaire

Votre client a accepté un devis et règle une partie avant que vous commenciez. Cette partie a sa propre facture, avec sa TVA, et la facture finale la déduit.

**Étapes**

1. Ouvrez le devis accepté, ou la commande confirmée, avec ou sans devis derrière elle, et choisissez **Demander un acompte** sous **Plus**. Sur la commande, le formulaire **Enregistrer un paiement** le propose aussi, sous son indication.
2. Choisissez **Un pourcentage** (30 % est proposé) ou **Un montant**, TVA comprise. Fixez la **Date d’échéance** et touchez **Vérifier la facture** : vous lisez le HT, la TVA et le total, répartis entre les taux du devis. Rien n'est encore émis.
3. Touchez **Émettre la facture**, puis **Ouvrir la facture** pour l'envoyer comme toute autre.
4. Une fois l'acompte payé, touchez **Facturer le reste**, à la place de **Facturer ce devis**. La vérification montre les lignes convenues, en dessous l'acompte déduit, puis ce qui reste.

**Ce que reçoit le client.** Une facture avec son propre numéro, qui cite le devis et, si vous avez demandé un pourcentage, ce pourcentage. En France, l'acompte d'un client particulier s'appelle *arrhes*. La facture finale cite le numéro de la facture d'acompte. Son titre est **Facture finale**.

**Ce que dit le devis.** Le devis montre **Acompte** avec son montant et sa facture, qui s'ouvre de là. La commande le liste sous **Acomptes**, avec sa TVA. En dessous figure l'état du paiement : pas encore payé et le jour de l'échéance, payé en partie et ce qui reste dû, **Un paiement attend une validation.** ou le jour du paiement.

**S'il n'est pas payé.** Le reste ne peut être facturé qu'une fois l'acompte entièrement payé. D'ici là, **Vérifier la facture** dit ce qui reste dû et propose deux issues : **Enregistrer un paiement**, ou **Annuler la facture d’acompte** par un avoir. Ensuite vous facturez le tout, ou vous demandez un nouvel acompte. Si un paiement attend une validation, il doit d'abord être validé.

**Le rendre.** Tant que le reste n'est pas facturé, émettez un avoir sur la facture d'acompte et remboursez l'argent. Ensuite, la facture finale est créditée d'abord : tout ce qui est revenu dans un seul avoir, avec la ligne qui déduit l'acompte. La facture d'acompte peut alors être créditée.

**Quand le taux de TVA change après l'acompte.** En France et au Royaume-Uni, la part payée d'avance garde le taux auquel elle a été payée. Sous ce qui est vendu, la facture finale montre cette part deux fois : retirée au taux du jour, puis au taux auquel elle a été payée. Ensuite, elle déduit l'acompte. Un exemple, avec un acompte de 110,00 à 10 % et un taux désormais de 12 % :

| Ligne | TVA comprise |
|---|---|
| Vendu : 1 000,00 hors TVA, à 12 % | 1 120,00 |
| Part payée d'avance, au taux du jour | −112,00 |
| Part payée d'avance, à 10 % de TVA | 110,00 |
| Moins la facture d'acompte | −110,00 |
| **À payer** | **1 008,00** |

La déclaration de TVA indique chaque part à son propre taux. Un avoir reprend ensemble les lignes de cet acompte, dans la même quantité.

- **France :** c'est le jour où l'argent a été reçu qui compte. Si le client paie l'acompte après le changement, la facture finale ne peut pas être établie. Si un acompte n'est pas encore payé quand le taux change, annulez donc sa facture par un avoir et demandez l'acompte à nouveau. Si votre entreprise a choisi de devoir la TVA dès la facture, c'est le jour de la facture d'acompte qui compte.
- **Royaume-Uni :** c'est le jour de la facture d'acompte qui compte, même si l'argent arrive plus tard. L'application ne propose pas le choix du nouveau taux pour la part déjà payée.

**Après un tel changement en Allemagne.** Le nouveau taux s'applique à toute la vente : ce qui est vendu figure au nouveau taux, et l'acompte est déduit avec son propre montant et sa propre TVA. Avec les mêmes chiffres : 1 000,00 hors TVA à 12 % font 1 120,00, moins l'acompte de 110,00 à 10 %, il reste 1 010,00 à payer, dont 110,00 de TVA (120,00 moins les 10,00 de l'acompte). La déclaration de la période de la facture finale porte les 120,00 et retire les 10,00.

**En Autriche**, l'application n'établit pas de facture finale après un tel changement ; la vérification vous le dit.

**Bon à savoir**

- Un devis a un seul acompte à la fois, supérieur à zéro et inférieur à son total. Une fois qu'il a été entièrement crédité, vous pouvez en demander un autre. Une commande peut en avoir plusieurs, l'un après l'autre : le suivant quand le précédent est payé, et ensemble jamais plus que son total.
- Si la commande est devenue plus petite que son acompte, le reste ne peut pas être facturé : annulez la facture d'acompte et facturez le tout.
- La facture finale ne peut pas être établie quand la part payée ne peut pas garder son taux : en France quand elle a été payée après le changement, et quand un nouveau taux a été saisi en retard, après un acompte qui aurait déjà dû l'avoir. En Autriche, cela vaut après tout changement. La vérification le dit ; un conseiller fiscal peut dire comment facturer cette vente.
- L'acompte sur un devis est possible là où le pays de votre entreprise le facture : aujourd'hui la France, le Royaume-Uni, l'Allemagne et l'Autriche. En Espagne, l'application n'établit une facture d'acompte que pour l'argent déjà reçu sur une commande ; demandée sur un devis, elle est refusée, comme dans tout autre pays, et vous facturez le devis en entier.
- Il vous faut le droit d'émettre des factures et, pour un acompte sur un devis, les **Devis clients** activés. Quand ils sont désactivés, la commande montre encore un acompte déjà demandé, et le reste se facture de là.

**Voir aussi:** [Suivre une facture](#suivre-une-facture) · [Avoirs](#avoirs) · [Rembourser un avoir au client](#rembourser-un-avoir-au-client)

<!-- anchor: user.money.orders -->
### Commandes clients

**Public:** Administrateur·rice · Propriétaire

Ouvrez **Ventes et encaissements** puis **Commandes clients**. C'est ici que vous notez ce qu'un client facturé a commandé (par téléphone, par e-mail ou au comptoir) avant de le livrer et de le facturer. La fonction est désactivée tant que vous ne l'activez pas dans **Fonctionnalités** ; elle a besoin des clients facturés.

Choisissez **Nouvelle commande**, le client, la date **Commandée le** et, si le client a demandé un jour, **Souhaitée pour le**, la **Référence du client** s'il en a donné une, puis les lignes. **Enregistrer le brouillon** la garde ; **Confirmer la commande** fige cette révision, prend le numéro suivant de la série des commandes (ORD- et l'année, pour commencer) et calcule les montants selon vos propres réglages fiscaux. Un brouillon n'affiche aucun montant : ils n'existent qu'une fois la commande confirmée. Les prix de ses lignes fonctionnent comme sur [un devis](#devis), selon le client de la commande et **Commandée le**, et sont vérifiés de la même façon à la confirmation ; une ligne issue d'un devis accepté garde le prix du devis.

**D'abord le type et le projet.** Le **Type de commande** se trouve à côté du client et le **Projet** en dessous. Quand un seul projet est en cours pour le client choisi, une nouvelle commande le propose : elle devient une **Commande de projet**, et le champ dit que c'est le seul projet en cours de ce client. Choisissez **Pour aucun projet** pour le refuser ; il reste alors refusé, même si vous changez de client. Tant que vous n'avez pas choisi, un autre client amène sa propre proposition, ou aucune. Avec plusieurs projets en cours, rien n'est proposé. Un brouillon que vous rouvrez garde ce que vous avez enregistré. Quand les projets n'ont pas pu être lus, le champ le dit et rien n'est proposé : **Réessayer** les relit. La devise, le **Moyen de paiement**, la remise, la livraison et l'**Interlocuteur** se trouvent sous les lignes, dans **Plus sur cette commande**.

Une commande peut attendre inachevée comme un devis : **Enregistrer le brouillon** la garde, la page nomme ce qui manque, **Aller au champ** y conduit, et **Confirmer la commande** ne confirme rien tant que chaque ligne n'est pas complète.

Une commande confirmée ne change jamais. Sous **Corrections**, **Modifier** ouvre une autre révision à modifier et confirmer, **Supprimer le brouillon** abandonne une révision dont vous ne voulez plus (une commande jamais confirmée disparaît avec elle) et **Annuler la commande** retire une commande confirmée, avec le motif que vous donnez. Une commande confirmée n'est jamais supprimée. Chaque ligne garde le prix auquel elle a été confirmée, même quand vous changez sa quantité, son jour ou son texte. Seule une nouvelle ligne, ou une ligne dont vous changez l'article, la variante ou l'unité, prend le prix configuré du jour. Pour donner le prix du jour à une ligne conservée, choisissez **Reprendre le prix configuré** sous son prix.

**Où elle en est.** Une commande pas encore confirmée affiche **Ouverte**, une commande retirée **Annulée**. Une commande confirmée dit sur la première ligne de sa page et dans la liste ce qui est livré et ce qui reste à payer, par exemple **12 sur 20 livrés · non facturé** ou **Livré · INV-0098, 288,00 € à payer**, puis **Terminé** quand tout est livré et payé. Une commande de services seuls ne dit rien de la livraison, et les biens d'unités différentes se comptent en lignes. Une commande dont la modification n'est pas encore confirmée affiche **Révision 2 en brouillon** dans la liste et **Confirmée · modification en cours** sur sa page : sa révision confirmée reste en vigueur jusqu'à ce que la modification soit confirmée ou abandonnée. Les filtres au-dessus de la liste trient par état et disent combien de commandes chacun compte. Sur la commande, **Historique** indique qui l'a créée, qui a ouvert chaque modification, confirmé chaque révision, livré, facturé ou annulé la commande, et quand, du plus récent au plus ancien ; **Afficher les précédents** ajoute les événements d'avant. Une livraison et la facture qui y sont nommées sont des liens : la livraison mène à sa ligne sur la même page, la facture à sa propre page.

**Du devis accepté à la facture payée.** La page d'un devis et d'une commande propose l'étape suivante sur son bouton plein, et à côté une autre étape possible. Un devis envoyé propose **Enregistrer la réponse**. Un devis accepté avec des biens propose **Créer la commande** tant que les commandes clients sont activées, avec **Facturer ce devis** à côté ; un devis de services seuls propose d'abord **Facturer ce devis**. Une commande confirmée dont il reste des biens à livrer propose par exemple **Livrer · reste 12 sur 20**, avec **Facturer cette commande** à côté ; quand il ne reste rien, ou pour des services seuls, elle propose **Facturer cette commande**. Une commande facturée et livrée propose **Ouvrir la facture**. Qui ne peut pas émettre de factures ne trouve pas de bouton pour ces étapes : la page nomme la suivante et dit qui peut la faire.

**Quand il manque de la marchandise.** Quand une commande demande plus que ce que vous avez, sa page affiche la carte **Encore nécessaire** sous les lignes, aussi sur un brouillon : vous le voyez avant de confirmer. Pour chaque ligne à laquelle il manque quelque chose, elle dit ce qu'il reste à livrer et combien en est en stock ou en route, par exemple **Il manque encore 8 sur 12 : 4 en stock**. Ce qui est promis à d'autres commandes est déduit d'abord. Qui peut acheter voit aussi, pour chaque fournisseur enregistré sur l'article, la quantité à acheter, son prix et le jour où elle arriverait par rapport au jour souhaité ; pour les autres, la carte dit ce qu'ils coûtent de plus ou de moins que le premier et combien de jours plus tôt ou plus tard ils livrent. Choisissez-en un par ligne et appuyez sur **Créer un brouillon de commande** : un brouillon est créé par fournisseur choisi, rien n'est commandé ni envoyé, et la carte dit ensuite ce qui figure déjà dans un brouillon. Qui ne peut pas acheter ne lit que les quantités, sans fournisseur ni prix. Rien n'est réservé, et la commande peut être confirmée malgré tout. La carte est destinée à qui peut voir le stock ou acheter, quand **Stock : articles, emplacements, livraisons, mouvements** est activé ; créer le brouillon demande aussi **Commander auprès des fournisseurs** et **Seuils de réapprovisionnement**.

**Ce qu'un devis ou une commande rapporterait.** Qui peut voir les coûts trouve une ligne fermée **Marge estimée** sur la page d'un devis et d'une commande qui vend de la marchandise. Fermée, elle ne montre aucun chiffre, et elle est de nouveau fermée à chaque ouverture de la page, car un client peut se trouver à côté de vous. Ouverte, elle dit par exemple **252,00 €, 46,7 % de la vente nette**, puis la vente nette, ce qui vient de votre stock et à quel coût, ce qui est déjà livré et ce qu'il reste à acheter au fournisseur préféré. Le transport, la main-d'œuvre et les taxes n'y sont pas. Quand un coût manque, elle dit **Incomplet** et nomme la marchandise ; elle ne donne alors ni somme ni pourcentage. Enregistrez le coût à la réception ou un prix sur l'article du fournisseur, et la ligne est complète. Elle n'est jamais imprimée ni envoyée, et qui ne peut pas voir les coûts ne la trouve pas.

**Livrer, puis facturer.** Le formulaire de livraison commence par le jour et le lieu d'où partent les biens, par exemple **Aujourd’hui · depuis MAIN** : une livraison se fait aujourd'hui, depuis le lieu d'où votre entreprise vend (un paramètre de l'espace). Quand tout est parti, les biens figurent sous **Livré** au lieu de **À livrer**. Vous pouvez facturer d'abord : **Vérifier la facture** indique alors sous le total convenu ce qui n'est pas encore parti, par exemple **126 sur 126 encore à livrer**. Cela ne vous arrête pas.

**Un autre jour, un autre lieu, des lots et des pièces.** Touchez **Modifier le jour ou le lieu** pour saisir sous **Livré le** une livraison d’un jour passé, jamais avant la confirmation de la commande, ou pour choisir un autre lieu sous **Depuis**. Si tout se trouve dans un seul lieu, le bouton indique **Modifier le jour**. Si les biens se trouvent dans un seul autre lieu, le formulaire le propose ; s’ils sont dans plusieurs lieux et pas dans le lieu habituel, il vous le demande. Pour les biens suivis par lot ou pièce par pièce, utilisez **Scannez ou saisissez un lot ou une pièce** : chaque code va à sa ligne. Un lot peut rester sans nom, celui qui expire le premier part alors le premier ; chaque pièce doit être nommée. Si un code est refusé, le formulaire dit pourquoi et garde ce que vous avez scanné. Nommer des biens demande le droit de voir le stock. **Tout livrer et facturer** s’arrête à ces pièces, ouvre ce formulaire et continue ensuite vers la facture. Quand tout est livré, la facture propose le jour de la dernière livraison comme **Date de la prestation** ; vous pouvez le modifier.

**Reprendre des marchandises.** Votre client a refusé une partie ? Touchez **Reprendre des marchandises** à côté de la livraison, saisissez la quantité revenue et répondez à **Que deviennent ces marchandises ?** Rien n'est choisi d'avance.

- **Elles sont livrées de nouveau :** la quantité est de nouveau ouverte sur la commande, et sur celle de votre client si les deux sont liées. Vous la livrez comme d'habitude. La facture reste telle quelle : ni avoir, ni seconde facture.
- **L'affaire est close :** les marchandises ne sont pas rouvertes. Si elles ont été facturées, établissez un avoir.

*Exemple :* vous livrez 8 sachets, votre client en accepte 5 et en refuse 3. Reprenez les 3 et choisissez **Elles sont livrées de nouveau** : les deux commandes affichent 3 à livrer. Livrez les 3 bons sachets. À la fin, 8 sont livrés, 8 acceptés et 8 facturés.

- Ce qu'un client lié a accepté n'est pas livré de nouveau. Si vous le reprenez, l'affaire est close et vous établissez un avoir.
- Si la commande nomme les pièces d'une ligne, seule la ligne entière peut être livrée de nouveau.
- Si tout ce que vous avez livré est revenu pour être livré de nouveau, vous pouvez encore annuler la commande. Si la commande liée de votre client est déjà complète ou close, ce n'est pas possible.
- Une fois la commande close ou annulée, le retour ne peut plus être corrigé.

**Tout en une fois.** Quand toutes les marchandises d'un devis accepté ou d'une commande confirmée se trouvent au lieu d'où vous vendez, le bouton plein est **Tout livrer et facturer**, avec les étapes séparées à côté ou sous **Plus**. Sa fiche dit ce qui sera fait, par exemple **Commande, livraison de 3 lignes aujourd'hui depuis MAIN, facture 3 736,80 € TTC** ; appuyez sur son bouton, ou choisissez **Quelque chose est différent** pour revenir aux étapes séparées. La commande, la livraison et la facture gardent chacune leur numéro et leur place dans l'historique, et l'envoi de la facture reste une étape à part. Si une étape n'aboutit pas, les précédentes restent acquises : la fiche dit ce qui manque et pourquoi, et son bouton fait le reste, jamais rien deux fois. Si la facture s'élevait à un autre montant que celui annoncé, rien n'est facturé et sa vérification s'ouvre. Le bouton n'est pas proposé quand le stock est insuffisant, quand des articles sont souhaités pour un jour ultérieur ou vont à plusieurs adresses, quand la commande a un acompte, pour une commande de retour, quand une ligne de marchandises ne nomme aucun article ou est dans une autre unité que celle de votre stock, ou quand vous n'avez pas le droit de voir le stock.

**Modifier ce qui est envoyé ou confirmé.** Sous **Plus**, **Modifier** ouvre l'éditeur sur la révision suivante, une copie de la dernière. Tant que cette révision n'est pas partie, la page dit qu'elle est un brouillon et quelle révision le client a ou est en vigueur, et garde le total de celle-ci, par exemple **Révision 1 : 240,00 € TTC** (sans le dernier mot quand il n'y a pas de TVA). Le bouton plein est **Continuer la modification** ; à côté se trouvent **Envoyer la révision 2** sur un devis et **Confirmer la révision 2** sur une commande. La liste affiche **Révision 2 en brouillon**.

**De quel type elle est.** Une commande est une **Commande de vente**, une **Commande de retour**, une **Commande de projet** ou une **Commande comptoir** ; choisissez-le sous **Type de commande** dans l'éditeur. Une commande issue d'un devis, et toute commande prise avant l'existence des types, est une commande de vente. Le type peut changer jusqu'à la première confirmation de la commande, puis il est fixé, même quand vous la modifiez. Une **commande de retour** désigne, sous **Commande retournée**, une commande confirmée ou facturée du même client, et ne reprend que des lignes de cette commande, pas plus que ce qui a été livré et pas encore repris par une autre commande de retour ; une commande de retour annulée libère ce qu'elle tenait. Pour l'instant une commande de retour est un document : vous la confirmez, l'imprimez et l'annulez, mais aucune marchandise n'est livrée sur elle et elle n'est pas facturée. Une **commande de projet** désigne l'un de vos projets et n'est proposée que si le carnet de projets est disponible (factures hors mois activées). Une **commande comptoir** est prise au comptoir pour plus tard. Tous les types partagent les numéros de commande. La liste se filtre par type avec le sélecteur au-dessus, et la commande comme son titre imprimé nomment le type (« Commande de retour » et son numéro).

**Frais de livraison.** Le port et l’emballage arrivent sur la commande comme des lignes à part, automatiquement ou à la main : voir [Frais de livraison](#frais-de-livraison).

**Sa devise.** Une commande est dans la devise de votre entreprise : tous ses prix sont dans cette devise, affichée sous **Devise** dans l'éditeur et sur la commande. Une fois la commande confirmée, sa devise est fixée, même quand vous la modifiez. Une ligne n'a pas de devise propre. La liste montre le montant de chaque commande dans sa propre devise et n'additionne que des montants d'une même devise : des commandes confirmées dans deux devises donnent deux totaux, jamais un seul.

**Comment elle est payée.** Un client peut avoir un moyen de paiement habituel : choisissez-le sous **Moyen de paiement habituel** dans l'éditeur du client (affiché tant que les commandes clients sont activées). Une nouvelle commande de ce client l'affiche sous **Moyen de paiement** et le prend, sauf si vous choisissez un autre moyen ou **Aucun**. La commande garde son moyen quand celui du client change ensuite, et une fois la commande confirmée son moyen est fixé avec elle ; une modification le garde. La commande et sa confirmation imprimée indiquent **Moyen de paiement :** à côté des conditions de paiement. Une fois la commande facturée, la commande et la liste disent si sa facture est **Non payée**, **Payée en partie** avec ce qui reste, ou **Payée** : c'est lu sur la facture et ses paiements, si bien qu'un paiement repris la rouvre. Une facture que vous avez annulée affiche **Facture annulée** et ne doit plus rien ; la commande reste facturée. Un avoir réduit ce qui reste à payer, et une facture entièrement créditée affiche **Créditée**. Avant la facture rien n'est affiché. La facture de la commande reprend le moyen : elle imprime la même mention **Moyen de paiement :** à côté de ses conditions de paiement, et sa forme électronique l'indique aussi, avec votre compte pour un virement seulement. Une facture sans commande, ou émise auparavant, n'indique aucun moyen. Le moyen est une information : il n'ajoute aucuns frais et ne déclenche aucun paiement.

**Payée d'avance.** Quand de l'argent arrive avant la facture, ouvrez la commande confirmée et choisissez **Enregistrer un paiement** : le client est celui de la commande, le moyen de paiement celui qui y est convenu, et le montant ce qui reste de son total ; changez ce qui diffère. Les paiements d'une commande ne dépassent jamais son total. Comme tout paiement que vous enregistrez pour quelqu'un d'autre, il attend sa confirmation, et d'ici là la commande dit que le montant l'attend. Un client sans compte ne peut pas le confirmer, vos valideurs le font : quelqu'un d'autre que vous, ou vous en tant que propriétaire si la règle de validation des paiements dit **Le propriétaire peut valider le sien**. Ensuite la commande dit combien a été reçu d'avance, et l'argent est un crédit sur le compte du client. Là où le pays de votre entreprise facture les acomptes, le paiement reçoit sa propre facture : voyez plus bas **Une facture d'acompte pour l'argent reçu**. Ailleurs, le formulaire dit avant l'enregistrement que la TVA sur cet argent peut être exigible dès qu'il est reçu et que l'application n'établit pas de document pour cela dans votre pays ; le paiement figure alors dans une liste à côté de la déclaration de TVA, voir [Les factures absentes de la déclaration de TVA](#les-factures-absentes-de-la-déclaration-de-tva). Une entreprise sans TVA ne lit pas cette phrase. Une fois la commande facturée, elle propose **Affecter … à cette facture**, qui ouvre le paiement avec les factures ouvertes du client ; rien n'est affecté tout seul. Si vous annulez la commande, le crédit reste sur le compte du client. Une fois la commande facturée, un paiement s'enregistre sur sa facture, comme sur toute autre : ouvrez-la et touchez **Paiement reçu** ; le même moyen de paiement et ce qui reste dû sont déjà remplis, voir [Suivre une facture](#suivre-une-facture).

**Une facture d'acompte pour l'argent reçu.** Aujourd'hui en France, au Royaume-Uni, en Allemagne, en Autriche et en Espagne, avec **Factures ponctuelles** activé, un paiement que vous enregistrez sur une commande confirmée reçoit une facture d'acompte de son montant exact dès qu'il est confirmé, qu'il y ait ou non un devis derrière la commande. En Espagne, il n'y a de facture d'acompte que pour l'argent reçu sur une commande, une par paiement, et aucune qui demande l'argent avant qu'il n'arrive ; faites vérifier par votre conseiller fiscal la première que vous établissez. Si vous en faites un avoir, la déclaration de TVA et les registres des factures émises la retirent le mois où vous avez rendu l'argent. Avant l'enregistrement, le formulaire dit le montant et la TVA de cette facture. Si l'argent est arrivé avant le jour de cette facture, le document dit quel jour. La commande liste ses factures d'acompte sous **Acomptes**, chacune avec son montant, sa TVA et l'état de son paiement, et la facture finale les déduit toutes. S'il manque quelque chose pour la facture, une adresse par exemple, le paiement est enregistré quand même et reste un crédit : la commande dit ce qui manque, propose **Compléter le client** ou **Compléter les informations de l'entreprise**, puis **Établir la facture d'acompte**. Pour demander de l'argent qui n'est pas encore arrivé, choisissez **Demander un acompte** : voyez [Un acompte sur un devis](#un-acompte-sur-un-devis). Tant qu'un tel acompte n'est pas payé, **Enregistrer un paiement** enregistre l'argent sur sa facture. Un paiement daté dans une période comptable clôturée n'est pas enregistré ; choisissez un jour d'une période ouverte. Si un paiement est repris, la facture d'acompte qui en est issue est créditée ; si la facture finale l'a déjà déduite, ou si une partie en a été créditée, ce qui en reste est de nouveau impayé. Si vous annulez la commande, ses factures d'acompte restent valables : quand vous rendez l'argent, annulez-les par un avoir. En Allemagne et en Autriche, la déclaration de TVA indique une facture d'acompte au jour où son argent est arrivé : rien tant qu'elle n'est pas payée, et une partie au jour de cette partie. La facture finale déduit l'acompte dans sa propre période.

**Quand le taux de TVA change entre-temps.** Ce que porte alors la facture finale dépend du pays de votre entreprise, et en Autriche l'application n'en établit pas : voir [Un acompte sur un devis](#un-acompte-sur-un-devis). **Vérifier la facture** le dit avant toute émission.

**Une remise sur la commande.** Sous **Remise sur la commande** dans l'éditeur, donnez un pourcentage de 0 à 100 sur toute la commande. Chaque ligne qui vend un élément de votre catalogue coûte alors son prix catalogue moins ce pourcentage, et affiche **Remise sur la commande** avec le prix catalogue et le pourcentage à côté. Elle remplace ce qui est convenu avec le client et une promotion, même quand ceux-ci sont plus bas : à côté de la ligne, vous lisez toujours ce que **le prix négocié serait**. Les prix saisis à la main restent, tout comme les lignes qui ne vendent rien du catalogue, des frais de livraison par exemple, et les articles sans prix catalogue. La remise est toujours déduite du prix catalogue : elle compte une seule fois, quel que soit le nombre d'enregistrements. Videz le champ et enregistrez : les lignes reprennent leurs prix configurés. Une modification garde la remise et les prix confirmés ; changez-y la remise et ses lignes sont recalculées. La remise maximale autorisée est le réglage **Remise maximale sur une commande**. Un devis n'a pas de telle remise.

**À qui s'adresser.** La fiche d'un client liste, sous **Contacts**, les personnes que vous connaissez chez ce client (affichée tant que les commandes clients sont activées). Qui gère les clients en ajoute une avec **Nouveau contact** : un nom, une fonction, un e-mail, un téléphone et une note, et peut en faire le **Contact préféré**. **Retirer** garde un contact sur les commandes qui le nomment mais ne le propose plus pour rien de nouveau, et **Rétablir** l'annule ; **Effacer** retire les données de la personne du client, et une commande qui la nommait garde sa propre copie. Dans l'éditeur de commande, **Contact** propose les contacts du client, le préféré d'abord, puis, quand le client est lié à une autre entreprise, les personnes de la carte publiée de cette entreprise. Choisissez **Autre personne** pour saisir quelqu'un, et **Enregistrer comme contact** pour le garder comme contact du client. La commande garde une copie de la personne ; une fois la commande confirmée, cette copie est figée, si bien qu'un contact modifié ou effacé plus tard la laisse telle quelle. La page de la commande indique **Contact :**, et le partage de sa confirmation propose d'abord l'e-mail du contact, sinon celui du client.

**Un client de passage.** Quand **Clients occasionnels** est activé (sous les commandes clients), une nouvelle commande propose l'interrupteur **Client occasionnel** au-dessus du client : il remplace la liste des clients par la fiche d'identité du client, sur la commande même, avec les mêmes champs et contrôles que l'éditeur d'un client. Un nom ou une société suffit ; un e-mail ou un pays qui ne convient pas est signalé sous son champ, et rien n'est enregistré tant qu'il ne convient pas. Le premier enregistrement de la commande crée le client, que la liste des clients et les sélecteurs laissent ensuite de côté, tandis que la commande, son impression et sa facture le nomment. En créer un demande le droit de gérer les clients. Une **Commande comptoir** s'ouvre sur cette fiche. Tant que la commande n'a pas été confirmée, vous pouvez encore corriger le client dans l'éditeur de la commande ; ensuite ses coordonnées sont figées avec elle. Abandonner le brouillon supprime à nouveau le client, sauf si autre chose le nomme déjà. Sur la page de la commande, **Client occasionnel** l'indique, et qui gère les clients peut choisir **Garder comme client** pour le lister comme les autres.

Une commande n'est pas une facture : rien n'est dû, comptabilisé ni payé par elle, et elle ne prend aucun numéro de facture. Qui émet les factures prend et confirme les commandes ; qui lit les finances les voit.

**À partir d'un devis.** Quand le client a accepté un devis, ouvrez-le et choisissez **Créer la commande** : la commande est écrite en brouillon pour le même client, avec les lignes acceptées, le bon de commande du client comme référence et les notes du devis. Vérifiez-la et confirmez-la comme toute commande. La commande affiche **Issue du devis** et le numéro du devis, à un geste du devis ; le devis propose alors **Ouvrir la commande** au lieu de **Facturer ce devis**, car il est facturé par sa commande, jamais à côté. Un devis a au plus une commande : redemander, ou une seconde personne qui demande, ouvre la même commande. Si la commande est annulée, le devis peut de nouveau être facturé directement. Sans les commandes clients, un devis accepté est facturé comme avant.

**Facturée.** Une commande confirmée propose **Facturer cette commande**. Indiquez les dates de prestation et d'échéance et choisissez **Vérifier la facture** : la facture est calculée selon vos propres réglages fiscaux et comparée au total figé par la commande ; si elle diffère (la date, les coordonnées du client ou les faits fiscaux ont changé), vous confirmez l'avoir examinée. **Émettre la facture** l'émet une seule fois : redemander, ou une seconde personne qui demande, donne la même facture, et une réponse qui n'est pas revenue est recherchée dans la commande avant que quoi que ce soit d'autre soit proposé. La facture reprend la référence du client et les **Conditions de paiement** que nomme la commande ; la commande est alors facturée et ouvre sa facture ; elle ne peut plus être modifiée ni annulée. Une commande dont une modification est ouverte est facturée une fois la modification confirmée ou abandonnée. Quand la commande vient d'un devis, le devis est facturé avec elle, par la même facture.

**Livrée.** Quand les marchandises sortent par des livraisons à part, une commande confirmée affiche ses lignes de marchandises avec ce qui reste de chacune ; **Livrer** sort du stock tout ou partie d'une ligne, jamais plus que ce qui reste, et une commande déjà facturée peut encore être livrée. Ce qui a été livré compte sur toute la chaîne : ce que le devis a livré avant la commande, ce que la commande a livré et ce que sa facture a livré sont comptés une seule fois, si bien que rien ne sort deux fois et que la facture ne sort rien. Un devis qui a une commande livre par sa commande. Une commande dont quelque chose a été livré ne s'annule pas : facturez-la, et un avoir ramène ce qui est rendu. Dans la liste, **À livrer** montre les commandes dont des marchandises restent à livrer.

**Comment la marchandise est remise, et où elle va.** Quand les livraisons de marchandises sont activées, un devis et une commande disent comment la marchandise est remise : en l’état, au comptoir, retirée par le client ou livrée à une adresse. Un nouveau document reprend ce que dit **Remise de la marchandise des nouveaux devis et commandes** dans les réglages ; une commande comptoir est remise au comptoir. Pour une livraison, vous choisissez une adresse du client : la sienne ou une adresse enregistrée dans sa fiche. Le document garde cette adresse telle qu’elle était au moment du choix, même si la fiche change ensuite. Une commande de marchandise à livrer n’est confirmée qu’avec une adresse ; la confirmation imprime les deux, et une commande issue d’un devis reprend les deux. L’adresse sur la facture reste celle du client, où que parte la marchandise.

**La condition de livraison.** Pour une marchandise retirée ou livrée, un devis et une commande peuvent dire jusqu’où vous la transportez : choisissez un code sous **Condition de livraison** et saisissez le lieu sous **Lieu de la condition de livraison**, par exemple DAP et Lyon. Sous le champ, l’application dit en une ligne qui transporte la marchandise et jusqu’où. Une commande faite à partir d’un devis reprend la condition, et la facture faite à partir de l’un ou de l’autre la conserve. Le devis, la confirmation de commande et la facture l’impriment en une ligne, exactement comme vous l’avez saisie : « Condition de livraison : DAP Lyon ». Un avoir et la facture électronique ne la mentionnent pas. La condition ne décide d’aucune TVA. Quand vous confirmez la TVA de votre pays, elle propose seulement **Qui expédie la marchandise** : avec EXW le client, avec FCA, FAS ou FOB un transporteur commandé par le client. Avec toute autre condition, c’est votre entreprise qui expédie, et vous choisissez si vous le faites vous-mêmes ou par un transporteur. Vous pouvez toujours choisir un autre expéditeur. Laissez **Aucune** si vous n’avez convenu d’aucune condition : rien n’est alors imprimé.

**Marchandise qui part à l’étranger : l’avis avant l’enregistrement.** Pendant que vous choisissez le client, la marchandise et l’adresse, le formulaire d’un devis ou d’une commande dit si cette marchandise peut être facturée ; la page du document enregistré le dit aussi, de même qu’une facture sans mois. **Il manque une information pour facturer cette marchandise** nomme ce qui manque ; **Cette marchandise ne peut pas encore être facturée** dit pourquoi. Un brouillon peut toujours être enregistré, mais le devis n’est pas envoyé, la commande pas confirmée et la facture pas émise tant que ce n’est pas réglé. Si le formulaire dit qu’il n’a pas pu vérifier la marchandise, choisissez **Réessayer** : d’ici là, il ne connaît pas la réponse.

**Le client ou l’adresse n’a pas de pays.** Le pays du client décide de la TVA de la marchandise, c’est pourquoi DesKilo ne le devine pas. Choisissez **Ajouter le pays** dans l’avis : le pays est conservé dans la fiche du client ou avec l’adresse de livraison. Il faut pour cela le droit de gérer les clients. Une personne qui gère elle-même ses données ajoute le pays dans son profil.

**Marchandise pour un client du pays qui va dans un autre pays ou en vient.** Quelqu’un doit dire que la TVA de votre pays est la bonne. Enregistrez le document, choisissez **Confirmer la TVA du pays** sur sa page, puis indiquez qui expédie la marchandise et pourquoi la TVA du pays est la bonne. Toute personne qui peut émettre des factures peut le confirmer ; en cas de doute, demandez d’abord à votre conseil fiscal. Le nom, le jour et la raison figurent ensuite sur le devis, la commande et la facture, pour ceux qui émettent des factures ou voient les finances. Le document imprimé pour le client et la facture électronique ne les montrent pas. Si la marchandise prend plus tard un autre chemin, la question vous est posée de nouveau.

**Marchandise pour un client à l’étranger.** Une entreprise en France ou en Allemagne la facture sans TVA quand toutes les conditions sont remplies ; l’avis du formulaire nomme chacune de celles qui manquent. [Marchandise pour un autre pays, sans TVA](#marchandise-pour-un-autre-pays-sans-tva) explique les conditions et ce qui reste refusé. Un client du pays dont le **Traitement TVA** n’est pas celui d’un client du pays reste refusé : s’il a été réglé par erreur, corrigez-le dans la fiche du client.

**Une ligne qui va ailleurs, le transporteur et son numéro de suivi.** Dans un document livré, chaque ligne de marchandise peut nommer une autre adresse du client sous **Adresse de livraison de cette ligne** ; une ligne qui n’en nomme pas suit le document. Une livraison va à une seule adresse : la fenêtre de livraison groupe donc les lignes par adresse et enregistre une livraison pour chacune. Une livraison garde l’adresse où elle est allée, même si la fiche du client change ensuite. Une fois la marchandise partie, **Transporteur et numéro de suivi** sur la livraison reçoit le nom du transporteur et le numéro, que vous pouvez changer ou vider plus tard ; l’historique de la commande le montre. Le bon de livraison imprime l’adresse, le transporteur et le numéro.

**Livrée en partie ou en entier.** La livraison partielle est autorisée tant que vous ne dites rien d'autre. Interdisez-la pour toute l'entreprise dans les réglages, sous **Livrer les commandes en plusieurs fois**, ou choisissez **Livraison partielle** sur un groupe de clients, un client, une commande ou une de ses lignes : **Autorisée**, **Interdite : livraison complète**, ou hérité. Le niveau le plus proche l'emporte : la ligne avant la commande, la commande avant le client, le client avant son groupe, le groupe avant l'entreprise ; un choix hérité dit d'où il vient, par exemple « Hérité : interdite (groupe de clients) ». Quand une ligne est interdite de livraison partielle, **Livrer** inscrit tout ce qu'il en reste, verrouille la quantité et dit pourquoi. Si seule cette ligne est concernée, vous pouvez la laisser pour une livraison ultérieure ; si c'est la commande elle-même, tout ce qui reste à livrer part ensemble, sauf les lignes qui autorisent les parties. Ce que disent la commande et ses lignes est figé à la confirmation ; ce que disent le client, son groupe et l'entreprise est lu le jour de la livraison. Les clients et les groupes sont réglés par qui gère les clients de facturation.

**Ce qui reste.** La liste dit **Livrée en partie** ou **Livrée** à côté de chaque commande, et le filtre **Livrée en partie** ne montre que les commandes parties en partie. **Reste à livrer**, au-dessus de la liste, la change en une rangée par ligne dont il reste quelque chose, le jour souhaité le plus proche d'abord ; touchez une rangée pour ouvrir sa commande. Dans la Démo, Atelier Lumi, un client d'un groupe, a commandé six tasses et en a reçu quatre : il en reste deux.

**Quand le reste ne viendra pas.** Une commande confirmée et livrée en partie peut être soldée : ouvrez-la et choisissez **Solder le reste** sous **Plus**, avec le motif. La commande indique alors **Soldée · 6 sur 8 livrés**, quitte **Reste à livrer**, et sa facture reprend ce qui a été livré. Avant que vous confirmiez, l'application montre le total de la commande, actuel et après la clôture. Les frais de livraison gardent le montant convenu et sont répartis de nouveau sur les biens livrés. Une commande qui a déjà une facture garde son reste. Si le client a versé d'avance plus que le prix des biens livrés, l'application nomme la différence : remboursez-la d'abord.

**La confirmation de commande.** Une commande confirmée a son document : sous **Confirmation de commande**, choisissez **Voir** pour l'afficher, l'enregistrer ou la partager, comme pour un devis. Elle porte le numéro de la commande, le jour où elle a été prise et le jour souhaité, la référence propre de votre client, le devis dont elle est issue, les lignes avec leur montant tel qu'il a été confirmé, la TVA par taux et les conditions de paiement que nomme la commande. Ce n'est pas une facture et elle ne porte aucun numéro de facture. Quand la norme de lettre est activée, l'adresse de votre client se place dans la fenêtre de l'enveloppe. Quand un prix est inférieur au prix catalogue, celui-ci figure à côté, avec le pourcentage déduit s'il y en a un. S'il y a une remise sur la commande, elle est imprimée sous les dates de la commande. La confirmation porte aussi le code que votre client donne à un article : voir [Codes des clients](#codes-des-clients).

<!-- anchor: user.money.goods-abroad -->
### Marchandise pour un autre pays, sans TVA

**Public:** Administrateur·rice · Propriétaire

Vous vendez de la marchandise à un client dans un autre pays et vous voulez une facture sans TVA, avec tout ce que l’administration fiscale demande. Cela vaut pour les entreprises en France et en Allemagne. La TVA est la taxe sur ce que vous vendez ; « sans TVA » veut dire que vous n’en facturez pas, parce que la marchandise est taxée là où elle arrive.

**Quand une vente est sans TVA**

- **Vers un autre pays de l’Union européenne.** La marchandise quitte votre pays pour celui-là. Le client est une entreprise et possède un numéro de TVA valable d’un autre pays de l’Union que le vôtre. Le numéro de TVA est celui que l’administration donne à une entreprise pour cette taxe ; il commence par les lettres de son pays.
- **Hors de l’Union européenne.** Vous expédiez la marchandise vous-même, ou avec un transporteur que vous avez commandé.

DesKilo ne retire la TVA que si chacune de ces informations est là. Il ne tient rien pour acquis et nomme ce qui manque.

**Étapes**

1. Faites un devis ou une commande pour le client, avec la marchandise et l’adresse de livraison. Les adresses ont besoin d’un pays et d’un code postal complet.
2. Sous **Qui expédie la marchandise**, choisissez **Nous l’expédions nous-mêmes**, **Un transporteur commandé par nous**, **Un transporteur commandé par le client** ou **Le client l’emporte lui-même**.
3. Faites ce que l’avis demande. **Vérifier le numéro de TVA** interroge le service de vérification de l’Union européenne.
4. Quand l’avis dit **Cette marchandise peut être facturée** et qu’elle est sans TVA, envoyez le devis ou confirmez la commande.
5. Faites la facture à partir du devis ou de la commande. Le numéro de TVA est vérifié de nouveau pour le jour de la facture. Si le service ne répond pas, la facture attend : réessayez plus tard.

**Exemple.** Votre entreprise est en France. Vous vendez 100 tasses à 9,50 € à une entreprise de Hambourg, et un transporteur que vous avez commandé les y apporte. Avec 20 % de TVA, la facture serait de 1 140,00 €. Sans TVA, elle est de 950,00 €. La Démo montre cette vente dans Atelier du Marché.

**Bon à savoir**

- **Ce que dit la facture.** Elle ne compte pas de TVA et dit pourquoi. Pour une vente à l’intérieur de l’Union, elle porte aussi votre numéro de TVA et celui du client. La vente entre dans votre déclaration de TVA et dans la liste des ventes vers les autres pays de l’Union.
- **Plusieurs numéros de TVA.** Un client enregistré dans plusieurs pays les a tous dans sa fiche, sous **Numéros de TVA dans d’autres pays**. Un devis ou une commande prend le numéro du pays où va la marchandise. **Numéro de TVA du client**, dans le formulaire, permet d’en choisir un autre.
- **Ce qui reste refusé.** La marchandise pour un particulier dans un autre pays de l’Union ; celle qui quitte l’Union et que le client ou son transporteur vient chercher ; un acompte pour de la marchandise qui part à l’étranger ; les lieux qui ont leurs propres règles de TVA, comme certaines îles ; la marchandise qui va dans un troisième pays, qui n’est pas celui du client ; et une facture pour cette marchandise faite sans devis ni commande. Les entreprises d’autres pays que la France et l’Allemagne ne peuvent pas encore facturer ici de la marchandise à un client à l’étranger.
- **La déclaration française des ventes.** Pour un mois avec une facture de marchandise vendue à l’étranger, DesKilo ne peut pas encore écrire le fichier **E-reporting (ventes aux particuliers, international, encaissements)** ; il nomme cette facture. La facture est juste et ne demande aucune correction : déclarez ce mois avec votre comptable.
- **Ce que vous pouvez faire alors.** Gardez le devis ou la commande en brouillon et établissez la facture de la marchandise en dehors de DesKilo, avec votre comptable. Les prestations pour le même client peuvent figurer sur un document à part. Au lieu d’un acompte, facturez la marchandise en entier une fois livrée.
- **Vous restez responsable.** DesKilo vérifie les informations qu’il connaît ; il ne remplace pas un conseil. En cas de doute, c’est votre conseil fiscal qui décide. Faites-lui voir aussi l’export comptable de ces ventes avant de vous y fier.

**Voir aussi:** [Commandes clients](#commandes-clients) · [Les documents qui prouvent le transport](#les-documents-qui-prouvent-le-transport)

<!-- anchor: user.money.goods-proofs -->
### Les documents qui prouvent le transport

**Public:** Administrateur·rice · Propriétaire

Vous avez facturé de la marchandise sans TVA et vous devez pouvoir montrer qu’elle est vraiment partie. Sans cette preuve, l’administration fiscale peut vous demander la TVA plus tard. DesKilo vous dit quels documents manquent et note ce que dit chacun.

**Étapes**

1. Ouvrez la facture. **Preuve du transport** montre chaque pays où la marchandise est allée, ce qui manque et le jour où il faut l’avoir.
2. Touchez **Ajouter un document**. Choisissez le type, puis indiquez qui l’a établi, son numéro et sa date.
3. Gardez le document lui-même avec les papiers de votre entreprise : DesKilo ne conserve que ce qu’il dit.
4. **Factures sans tous les documents de transport** liste chaque facture à laquelle il en manque un. **Ce qui vous attend** les compte et y mène.

**Quels documents**

- **À l’intérieur de l’Union européenne :** deux documents qui concordent et viennent de deux émetteurs indépendants de vous, du client et l’un de l’autre, par exemple le document de transport et le paiement du transport. Si le client expédie la marchandise ou a commandé le transporteur, sa déclaration écrite est nécessaire aussi. Ayez-les au plus tard le 10 du mois qui suit la livraison.
- **Un vendeur en Allemagne** peut prendre à la place la confirmation d’arrivée du client : elle suffit à elle seule.
- **Hors de l’Union européenne :** le certificat électronique de sortie, que la douane donne quand la marchandise quitte l’Union, ou un autre document que votre administration accepte.

**Exemple.** Pour les 100 tasses envoyées à Hambourg, le document du transporteur est enregistré. Le second document manque, la facture figure donc dans la liste. Dès que le paiement du transport est enregistré, elle en disparaît.

**Bon à savoir**

- Un document manquant ne change pas la facture par lui-même. Ce qu’il signifie pour votre TVA, vous le décidez avec votre conseil fiscal.
- Un document enregistré ne se modifie pas. Avec **Retirer**, vous le retirez en donnant une raison, puis vous ajoutez le bon ; celui qui est retiré reste lisible.
- Les personnes qui peuvent émettre des factures enregistrent les documents ; celles qui voient les finances peuvent les lire. Une facture annulée ou entièrement créditée n’en demande aucun.

**Voir aussi:** [Marchandise pour un autre pays, sans TVA](#marchandise-pour-un-autre-pays-sans-tva) · [Ce qui vous attend](#ce-qui-vous-attend)

<!-- anchor: user.money.delivery-charges -->
### Frais de livraison

**Public:** Administrateur·rice · Propriétaire

Vous voulez le port, l’emballage ou la manutention sur vos devis et vos commandes, avec la bonne TVA et sans y penser à chaque fois. La fonction est désactivée tant que vous n’activez pas **Frais de livraison** dans **Fonctionnalités** ; elle a besoin des commandes clients.

**Étapes**

1. Ouvrez **Réglages**, puis **Données de base**, puis [Frais de livraison](https://fdittgen-png.github.io/deskilo/#/money/delivery-charges), et touchez **Ajouter des frais de livraison**. Indiquez le **Code des frais**, le **Nom sur le document** et la **TVA**.
2. Activez **S’ajoute tout seul** si chaque devis et chaque commande avec livraison doit recevoir ces frais, et saisissez le **Montant hors TVA**. Sous **Offert à partir de cette valeur de marchandises hors TVA**, vous dites quand ils disparaissent.
3. Dans un devis ou une commande, les frais se trouvent sous les lignes, dans **Frais de livraison**. Ceux qui s’ajoutent tout seuls sont calculés à l’enregistrement. **Ajouter des frais** en ajoute à la main, avec le montant que vous saisissez.
4. Pour vous en passer, retirez-les à cet endroit : ils ne reviennent pas sur ce document tant que vous ne les ajoutez pas à nouveau. Pour vous en passer toujours, choisissez **Non facturés** sous **Frais de livraison** d’un client ou d’un groupe de clients. Une seule commande ou une seule ligne s’exclut de la même façon.

**Bon à savoir**

- **TVA comme les marchandises** signifie que les frais ont le taux des marchandises qu’ils accompagnent. Si celles-ci ont plusieurs taux, les frais sont répartis selon leur valeur et occupent une ligne par taux. Des frais avec **Un taux propre** ne sont jamais répartis.
- Pour la TVA, des frais de livraison font partie des marchandises qu’ils accompagnent : leur TVA devient exigible le même jour, et les rapports les comptent avec elles. Des frais avec un taux propre ont le choix **Nature des frais**. Choisissez **Un service à part** seulement si les marchandises voyagent aux risques du client et que vous refacturez le transport exactement à son coût.
- Les frais sont une ligne comme les autres : ils sont imprimés, confirmés et facturés avec le reste. Ils ne sont jamais livrés, et ni une liste de prix ni une remise ne les change.
- Là où les frais sont bloqués, le document dit par quoi, et ceux ajoutés à la main sont refusés à l’enregistrement. Pour toute l’entreprise, c’est le réglage **Facturer la livraison** qui décide.
- Quand vous modifiez ou désactivez des frais qui s’ajoutent tout seuls, un brouillon en tient compte au prochain enregistrement. Ceux ajoutés à la main gardent leur montant. Une commande confirmée garde ceux avec lesquels elle a été confirmée jusqu’à ce que vous la modifiiez.

**Voir aussi:** [Devis](#devis) · [Commandes clients](#commandes-clients)

<!-- anchor: user.money.customer-codes -->
### Codes des clients

**Public:** Administrateur·rice · Propriétaire

Votre client commande avec les numéros qu’il utilise lui-même. Vous voulez retrouver votre article par un tel numéro, et que votre client le lise sur ce qu’il reçoit.

**Étapes**

1. Activez **Codes des clients** dans **Fonctionnalités**. La fonction a besoin des clients facturés et du stock.
2. Ouvrez un client dans [Clients facturés](https://fdittgen-png.github.io/deskilo/#/money/customers) et touchez **Ajouter un code** sous **Codes propres**. Ou ouvrez un article dans [Articles](https://fdittgen-png.github.io/deskilo/#/stock/items) : les mêmes codes y figurent sous **Codes des clients**.
3. Choisissez l’**Article** et le **Type de code**, saisissez le **Code** et, s’il figure sur un carton et non sur la pièce, l’**Unité qui porte le code**. Activez **Code préféré** pour celui que votre client doit lire.
4. Dans un devis ou une commande, choisissez le client et utilisez **Scannez ou saisissez un code** au-dessus des lignes. L’article vient sur une ligne, et sous le champ se lit à qui est ce code. La liste des articles le trouve aussi par le code du client.

**Bon à savoir**

- Vos propres codes et étiquettes passent d’abord. Quand un code désigne plusieurs articles, vous choisissez lequel. Un article qui figure déjà sur une ligne vous est montré, et rien n’est modifié.
- La commande, sa confirmation et le bon de livraison nomment le code préféré sous la ligne, par exemple **Votre article : LUMI-MUG**. Un code pour l’unité de la ligne passe avant un code sans unité. Une ligne sans code préféré ne dit rien, et une facture n’en nomme jamais.
- Une commande confirmée garde les codes avec lesquels elle a été confirmée, même si vous les modifiez ensuite. Tant que la fonction est désactivée, aucun document ne nomme de code ; les codes sont conservés.
- Qui peut voir les clients facturés voit les codes. Pour en ajouter ou en modifier, il faut aussi **Entrer et sortir des marchandises du stock**. Un code dont vous ne voulez plus n’est pas supprimé : désactivez **Utilisé**, et il ne trouve plus rien.

**Voir aussi:** [Devis](#devis) · [Commandes clients](#commandes-clients) · [Livrer les marchandises à part de la facture](#livrer-les-marchandises-à-part-de-la-facture)

<!-- anchor: user.money.orders.linked -->
### Commandes avec des entreprises liées

**Public:** Administrateur·rice · Propriétaire

Votre client ou votre fournisseur utilise aussi DesKilo, et votre devis ou votre commande doit y arriver sans être saisi une deuxième fois.

Les deux entreprises sont liées dans les deux sens : l’une est le client, l’autre le fournisseur (voir [Travailler avec une entreprise liée](#travailler-avec-une-entreprise-liée)). Toutes deux ont activé **Commandes avec des entreprises liées** dans [Fonctionnalités](https://fdittgen-png.github.io/deskilo/#/features). Pour un devis ou une commande client, il vous faut le droit **Émettre les factures et rapprocher les paiements** ; pour un bon de commande, le droit **Saisir les factures fournisseur**.

<!-- image: user-money-orders-linked -->

**Étapes**

1. Envoyez le devis, confirmez la commande client ou envoyez le bon de commande comme toujours. Sa page porte alors une carte au nom de l’entreprise liée.
2. Choisissez **Envoyer à … dans DesKilo**. Si le client ou le fournisseur est lié à plusieurs entreprises, il y a un bouton pour chacune. L’autre entreprise lit les conditions : le numéro, les lignes avec leurs quantités et leurs prix hors taxes, et les dates. Elle ne lit rien d’autre du document.
3. La carte dit où en est le document : depuis quand il attend et dans quelle version, qu’il a été accepté, qu’il a été renvoyé et pourquoi, ou que le lien a pris fin.
4. Quand le document a une nouvelle version, choisissez **Envoyer la nouvelle version**. Jusque-là, l’autre entreprise a la version précédente.

**Bon à savoir**

- **Une fois accepté.** L’autre entreprise a alors sa propre commande. À partir d’un devis accepté, vous créez votre commande client avec **Créer la commande**, comme toujours. Dès lors, la carte dit si les deux documents concordent : voir [Quand une commande commune change](#quand-une-commande-commune-change).
- **S’il est renvoyé.** Modifiez d’abord le devis et envoyez sa nouvelle version. Une commande peut aussi repartir telle quelle, avec **Envoyer à nouveau**.
- **Un article, plusieurs tailles.** Quand le fournisseur a un code pour chaque taille et aucun pour l’article, votre commande n’indique aucun code. La ligne vous demande alors de préciser la taille dans le texte ; si vous êtes le fournisseur, une ligne dont l’article a plusieurs tailles attend dans votre brouillon que vous en ayez choisi une.
- **Montants hors taxes.** Tous les montants sont hors taxes ; votre propre TVA figure dans votre propre document. Une ligne dont le total ne vient pas d’un prix en centimes entiers ne peut pas être envoyée : l’app nomme la ligne, et rien n’est envoyé.
- **Une entreprise réelle et une entreprise de test** n’échangent rien, dans aucun sens : ni devis ni commande. L’application affiche **Une entreprise réelle et une entreprise de test n’échangent pas de commandes.**
- **Quand le lien prend fin,** les documents des deux entreprises restent tels quels. Ce qui attendait encore ne peut plus être accepté.

**Voir aussi:** [Envoyé par des entreprises liées](#envoyé-par-des-entreprises-liées) · [Travailler avec une entreprise liée](#travailler-avec-une-entreprise-liée) · [Devis](#devis) · [Commander à un fournisseur sur un autre serveur](#commander-à-un-fournisseur-sur-un-autre-serveur)

<!-- anchor: user.money.orders.received -->
### Envoyé par des entreprises liées

**Public:** Administrateur·rice · Propriétaire

Un fournisseur lié vous a envoyé un devis ou une commande, ou un client lié a commandé chez vous. Vous lisez, vous répondez, et votre propre commande est créée à partir de là. Ce que l’une d’elles demande de modifier dans une commande que vous avez toutes les deux attend au même endroit : voir [Quand une commande commune change](#quand-une-commande-commune-change).

<!-- image: user-money-orders-received -->

**Étapes**

1. Ouvrez [Bons de commande](https://fdittgen-png.github.io/deskilo/#/money/purchase-orders) pour ce qu’un fournisseur a envoyé, ou [Commandes clients](https://fdittgen-png.github.io/deskilo/#/money/orders) pour ce qu’un client a envoyé. Cela figure au-dessus de la liste, sous **Envoyé par des entreprises liées**, avec le total hors taxes. Si vous faites partie de plusieurs entreprises, **Vous attend** dans Moi le compte parmi ce qui est à décider dans celle-ci.
2. Touchez-le pour lire les lignes, le total hors taxes et les dates. S’il a été envoyé plus d’une fois, **Versions envoyées** dit ce que chaque version a changé.
3. Choisissez **Accepter**. Votre propre document est créé : à partir d’un devis, votre bon de commande, déjà marqué **Envoyée** ; à partir d’une commande client, le brouillon d’un bon de commande ; à partir d’un bon de commande, le brouillon d’une commande client.
4. Ou choisissez **Demander une modification** pour un devis, **Renvoyer** pour une commande, et écrivez le motif sous **Ce qui doit changer**. L’autre entreprise le lit et peut envoyer une nouvelle version.

**Bon à savoir**

- **Qui peut répondre.** Qui peut écrire la commande : avec le droit **Saisir les factures fournisseur**, à ce que les fournisseurs envoient ; avec **Émettre les factures et rapprocher les paiements**, à ce que les clients envoient. Les autres ne le voient pas.
- **Ajouter à mes articles.** Une ligne d’un fournisseur qui n’est pas encore un de vos articles le devient avec **Ajouter à mes articles**. L’article n’est pas en vente : donnez-lui un prix de vente et activez **Peut être vendu** quand vous voulez le vendre. Si le fournisseur donne un code article, la prochaine commande trouve l’article d’elle-même. Le bouton est là tant que **Stock : articles, emplacements, livraisons, mouvements** est activé, pour qui peut aussi gérer les services et le stock, et pas sur la ligne d’une prestation.
- **Une nouvelle version pendant votre lecture.** La page l’affiche et le dit. Rien n’est répondu tant que vous n’avez pas répondu à cette version.
- **Dans la démo,** avec le regard **Le propriétaire**, un devis de Kessler Conseil envoyé deux fois attend dans les bons de commande de l’Atelier du Marché.

**Voir aussi:** [Commandes avec des entreprises liées](#commandes-avec-des-entreprises-liées) · [Enregistrer une livraison](#enregistrer-une-livraison) · [Une facture d’une entreprise liée](#une-facture-dune-entreprise-liée)

<!-- anchor: user.money.orders.changes -->
### Quand une commande commune change

**Public:** Administrateur·rice · Propriétaire

Une entreprise liée et vous avez chacune votre propre document de la même commande. Quand un côté modifie ou annule le sien, l’autre est consulté et répond.

**Étapes**

1. Ouvrez [Bons de commande](https://fdittgen-png.github.io/deskilo/#/money/purchase-orders) ou [Commandes clients](https://fdittgen-png.github.io/deskilo/#/money/orders). Ce qui attend votre réponse figure au-dessus de la liste, sous **Envoyé par des entreprises liées**. Si vous faites partie de plusieurs entreprises, **Vous attend** dans Moi le compte parmi ce qui est à décider dans celle-ci.
2. Touchez-le. Votre commande s’ouvre, et la carte au nom de l’entreprise dit ce qui doit changer et pourquoi. Sur un bon de commande, la carte se trouve au-dessus des lignes.
3. Choisissez **Accepter**. Un bon de commande est modifié aussitôt. Pour une commande client, un brouillon modifié est créé ; il compte dès que quelqu’un choisit **Confirmer la commande**.
4. Ou choisissez **Renvoyer** et écrivez pourquoi sous **Votre motif**. L’autre entreprise le lit, et votre commande reste telle quelle.

**Bon à savoir**

- **Ce que dit la carte.** Les deux documents disent la même chose, un côté attend la réponse de l’autre, ou les deux diffèrent et pourquoi.
- **Quand vous modifiez la vôtre.** Confirmez la commande client modifiée comme toujours : l’acheteur est consulté. Pour un bon de commande envoyé, voir [Demander à un fournisseur de modifier une commande](#demander-à-un-fournisseur-de-modifier-une-commande).
- **Annuler et solder le reste.** Choisissez **Annuler la commande** ou **Solder le reste** comme toujours. L’autre entreprise est invitée à suivre et lit le motif que vous avez écrit. Si l’on vous demande d’annuler, choisissez **Annuler aussi ma commande**. Cela n’est possible que tant que rien n’est arrivé, n’a été livré ni ne figure sur une facture ; sinon, la commande reste.
- **Dans la démo,** avec le regard **Le propriétaire**, Kessler Conseil demande de modifier un bon de commande de l’Atelier du Marché, celui dont le numéro finit par 0007 : 16 coussins de méditation (« Meditation cushion ») au lieu de 20, et une semaine plus tard.

**Voir aussi:** [Quand les deux documents diffèrent](#quand-les-deux-documents-diffèrent) · [Reprendre automatiquement ce qu’une entreprise liée envoie](#reprendre-automatiquement-ce-quune-entreprise-liée-envoie) · [Envoyé par des entreprises liées](#envoyé-par-des-entreprises-liées)

<!-- anchor: user.money.orders.shipment -->
### Quand un fournisseur lié expédie

**Public:** Administrateur·rice · Propriétaire

Un fournisseur lié indique quel jour il expédie votre commande et ce qu’il a déjà expédié. Vous lisez les deux sur votre bon de commande. Seul compte comme reçu ce que vous enregistrez vous-même.

**Étapes**

1. Ouvrez la commande dans [Bons de commande](https://fdittgen-png.github.io/deskilo/#/money/purchase-orders). Au-dessus des lignes figurent le jour pour lequel vous souhaitez la marchandise et celui où le fournisseur annonce l’expédition. Une ligne expédiée un autre jour a sa propre phrase.
2. Sous **En route**, vous lisez chaque livraison : le jour de l’expédition, combien de quelle ligne, le transporteur et le numéro de suivi. Le symbole à côté du numéro le copie.
3. Une fois la marchandise arrivée, choisissez **Enregistrer une réception**. Le formulaire commence par les quantités qui sont en route. Vérifiez-les avec ce qui est arrivé et corrigez ce qui diffère.

**Bon à savoir**

- **Rien ne se fait tout seul.** Ce que le fournisseur indique ne change ni votre commande ni votre stock.
- **Quand tout est arrivé.** Les livraisons restent sur la commande, désormais sous **Ce qui a été expédié**.
- **Marchandise renvoyée.** La livraison avec laquelle elle est venue dit combien en a été renvoyé.
- **Marchandises que vous avez refusées.** Ce que vous avez refusé et que le fournisseur a repris compte une fois. S'il le livre de nouveau, c'est rouvert sur votre commande, et dès le départ vous le lisez comme en route.
- **Quand le fournisseur, c’est vous.** Ouvrez la commande dans [Commandes clients](https://fdittgen-png.github.io/deskilo/#/money/orders), choisissez **Fixer les dates d'expédition** et saisissez chaque livraison avec **Livrer**. **Transporteur et numéro de suivi**, sur la livraison, reçoit le numéro dès que vous l’avez. Le client lié lit les trois, et les formulaires le disent avec son nom.
- **Dans la démo,** avec le regard **Le propriétaire**, le bon de commande dont le numéro finit par 0009 a trois rouleaux de massage sur cinq (« Foam roller ») en route.

**Voir aussi:** [Enregistrer une livraison](#enregistrer-une-livraison) · [Livrer les marchandises à part de la facture](#livrer-les-marchandises-à-part-de-la-facture) · [Quand une commande commune change](#quand-une-commande-commune-change)

<!-- anchor: user.money.orders.wish -->
### Demander à un fournisseur de modifier une commande

**Public:** Administrateur·rice · Propriétaire

Vous avez envoyé un bon de commande à un fournisseur lié et il vous faut plus, moins ou une autre date. Votre commande reste telle quelle jusqu’à ce que le fournisseur confirme la modification.

**Étapes**

1. Ouvrez la commande dans [Bons de commande](https://fdittgen-png.github.io/deskilo/#/money/purchase-orders) et choisissez **Demander une modification** sur la carte au nom du fournisseur.
2. Changez une **Quantité** ou la date sous **Souhaité pour le**, enlevez une ligne avec **Retirer la ligne** ou ajoutez-en une avec **Ajouter une ligne**. Vous n’indiquez pas de prix : les prix viennent du fournisseur.
3. Choisissez **Envoyer à …**. La carte dit alors que votre modification attend la réponse.

**Bon à savoir**

- **Une fois acceptée.** Le fournisseur a un brouillon modifié de sa commande client. Dès qu’il le confirme comme vous l’avez demandé, votre commande est modifiée. S’il confirme autre chose, cela attend votre réponse.
- **Si elle est refusée.** La carte affiche le motif du fournisseur, et votre commande reste telle quelle.
- **Ce qui n’est plus possible.** Une quantité inférieure à ce qui est arrivé ou figure sur une facture. Une ligne dont quelque chose est arrivé reste dans la commande.
- **Une autre modification.** Tant qu’une modification attend, le formulaire part d’elle, et ce que vous envoyez alors prend sa place.

**Voir aussi:** [Quand une commande commune change](#quand-une-commande-commune-change) · [Enregistrer une livraison](#enregistrer-une-livraison)

<!-- anchor: user.money.orders.differ -->
### Quand les deux documents diffèrent

**Public:** Administrateur·rice · Propriétaire

Une modification a été refusée, ou l’une des deux commandes n’a pas pu la recevoir. La carte affiche alors les deux documents et dit ce qui s’y oppose, par exemple des marchandises arrivées ou une facture.

**Étapes**

1. Ouvrez la commande et comparez **Mon document** avec celui de l’autre entreprise.
2. Si le leur est juste, choisissez **Reprendre leur version**. Un bon de commande est modifié aussitôt ; pour une commande client, un brouillon modifié est créé, que quelqu’un confirme.
3. Si le vôtre est juste, choisissez **Envoyer la mienne**. L’autre entreprise est consultée et répond.
4. Si l’un des deux est annulé, choisissez **Annuler aussi ma commande**, ou **Demander à … d’annuler aussi** quand c’est la vôtre qui est annulée.

**Bon à savoir**

- **Si vous ne faites rien,** les deux documents restent tels quels, et la carte continue de dire qu’ils diffèrent.
- **Un bouton manque.** Il n’est là que tant que l’étape est possible. Réglez le reste avec l’autre entreprise.
- **Dans la démo,** avec le regard **Le propriétaire**, c’est le bon de commande de l’Atelier du Marché dont le numéro finit par 0008 : 30 bandes d’exercice (« Exercise band »), commandées à 6,50 et confirmées par Kessler Conseil à 7,20. Chaque côté lit le motif que l’autre a donné.

**Voir aussi:** [Quand une commande commune change](#quand-une-commande-commune-change) · [Commandes avec des entreprises liées](#commandes-avec-des-entreprises-liées)

<!-- anchor: user.money.orders.automatic -->
### Reprendre automatiquement ce qu’une entreprise liée envoie

**Public:** Administrateur·rice · Propriétaire

Vous acceptez de toute façon chaque commande et chaque modification d’une entreprise liée. Un interrupteur au lien le fait sans que personne n’appuie sur un bouton.

**Étapes**

1. Ouvrez le client ou le fournisseur et choisissez **Gérer** sous **Entreprise liée**.
2. Activez **Reprendre automatiquement ce que … envoie sur les commandes**. En dessous figure depuis quand c’est activé et par qui.
3. Désactivez-le au même endroit quand vous le souhaitez.

**Bon à savoir**

- **Qui peut l’activer.** C’est désactivé au départ. Pour un client, il vous faut le droit **Émettre les factures et rapprocher les paiements** ; pour un fournisseur, le droit **Saisir les factures fournisseur**.
- **Ce qui est repris.** Une commande qui arrive devient votre brouillon. La modification d’un fournisseur entre dans votre bon de commande ; celle d’un client donne un brouillon modifié de votre commande client. Une annulation est suivie. La carte dit alors **Repris automatiquement.**
- **Ce qui vous attend.** Un devis, toujours ; et rien n’est confirmé automatiquement. Ce qui ne peut pas être repris attend aussi, par exemple une modification de marchandises qui figurent sur une facture, et tout attend dès que la personne qui l’a activé est partie ou a perdu le droit.
- **Quand cela prend fin.** Avec le lien.

**Voir aussi:** [Travailler avec une entreprise liée](#travailler-avec-une-entreprise-liée) · [Quand une commande commune change](#quand-une-commande-commune-change)

<!-- anchor: user.money.lines.service -->
### Choisir une ligne parmi vos services

**Public:** Administrateur·rice · Propriétaire

Sur un devis et sur une facture sans mois, chaque ligne peut être choisie dans votre catalogue de services au lieu d’être écrite de zéro. Dans la ligne, ouvrez **Service du catalogue** et choisissez-en un. La ligne est remplie avec le nom du service (quand la description est vide ou porte encore le nom du service choisi avant), son prix en prix TTC, son taux de TVA et ce qu’il fournit, et elle retient de quel service elle vient. Choisissez **Aucun service (ligne libre)** pour écrire une ligne avec vos propres mots : les deux sortes peuvent se mêler dans un même document.

**Bon à savoir**

- Le service apporte l’unité pour laquelle vaut son prix : celle dans laquelle il se vend, sinon un jour pour un service de 8 heures et une heure pour un service de 60 minutes. Un service de toute autre durée compte pour une pièce, au prix de l’ensemble. Une unité que vous choisissez ensuite reste. Quand votre entreprise ne propose pas l’unité, la ligne compte des pièces et le dit.
- **Nouveau service**, à la fin de la liste, crée un service depuis la ligne, pour qui peut gérer les services. Vous revenez à la ligne avec le nouveau service choisi, et ce que vous aviez saisi reste.
- Tout ce que le service a rempli reste modifiable sur la ligne. Ce qui reste sur la ligne, c’est ce que vous avez convenu avec le client.
- Modifier ou retirer ensuite le service du catalogue ne change jamais un devis, un brouillon ou une facture déjà écrits. Un service retiré reste affiché sur la ligne qui le porte et n’est plus proposé pour une nouvelle ligne.
- Les articles gardés en stock ne sont pas des services : choisissez-les avec **Vendu depuis le stock** sur la ligne.
- Un service qui n’est pas l’un de vos services actifs est refusé à l’enregistrement du devis ou du brouillon, et la ligne est nommée.

<!-- anchor: user.money.goods-delivery -->
### Livrer les marchandises à part de la facture

**Public:** Administrateur·rice · Propriétaire

Vous facturez des marchandises maintenant et les remettez plus tard, en une fois ou en plusieurs, ou vous les livrez sur un devis accepté avant de le facturer.

Avec **Livraisons de marchandises** activé (avec le stock), émettre une facture ne sort rien du stock : chaque ligne de marchandise garde sa quantité **À livrer**. La facture émise et le devis accepté listent leurs lignes de marchandise avec ce qui reste de chacune, et une personne qui émet des factures appuie sur **Livrer**, saisit ce qui part maintenant sur chaque ligne et confirme. Une ligne ne prend pas plus que ce qui reste ; une quantité nulle n'est simplement pas livrée. Les marchandises sortent du stock avec la livraison, comme la facture les sortait, et les livraisons sont listées sous les lignes. Les marchandises livrées sur un devis comptent quand le devis devient sa facture, qui ne sort alors plus rien. Annuler la facture ou avoir une ligne ne fait revenir que ce qui a été livré.

Certains clients veulent un code à eux sur chaque unité reçue. Cela s’active sur le code du client pour l’article : sur la page de l’article sous **Codes des clients** ou dans la fiche du client sous **Codes propres**, ouvrez le code, activez **Code préféré** puis **Un code sur chaque unité**. À la livraison, sous une telle ligne figurent alors **Code de chaque unité** et le nombre déjà saisi, par exemple 2 sur 3 : scannez ou tapez un code et appuyez sur Entrée, puis le suivant, ou collez une liste entière. Ces codes sont la numérotation du client et ne sont pas cherchés parmi les vôtres ; chacun figure une seule fois dans une livraison, et il en faut autant que d’unités qui partent. Ensuite, la ligne de la liste des **Livraisons** indique par exemple 3 codes ; ouvrez-les pour les copier ensemble ou choisissez **Imprimer des étiquettes** : une étiquette par unité avec le nom de l’article et le code en code-barres, aux formats d’étiquette que vous utilisez déjà, sans prix. Un code qui ne tient dans aucun code-barres s’imprime en texte, et la fenêtre le dit avant. Dans la démo, Atelier Lumi veut un code sur chaque tasse.

Chaque livraison imprime son **Bon de livraison** : le client dans la fenêtre, le jour où les marchandises sont parties, la facture ou le devis sur lequel elles ont été vendues, chaque ligne avec ce que cette livraison a pris et ce qui en reste, et aucun prix. Sous la ligne figurent un lot avec son jour d’expiration, une pièce avec son code ; la liste des **Livraisons** montre la même chose. Dans la démo, l'entreprise de référence a facturé vingt tasses et en a livré douze : huit restent à livrer. Le bon de livraison d’une commande client porte aussi le code que votre client donne à un article : voir [Codes des clients](#codes-des-clients).

<!-- anchor: user.money.engagements -->
### Prestations suivies

**Public:** Administrateur·rice · Propriétaire

Ouvrez **Ventes et encaissements** puis **Prestations suivies**. C'est ici que vous suivez chaque prestation commandée, de la commande au travail terminé.

Ouvrez le suivi d'une ligne de devis accepté avec **Suivre cette prestation** sur le devis, ou choisissez **Nouvelle prestation** pour en engager une directement, avant tout devis ou facture : le client, ce qui est commandé et en quelle quantité. Une prestation est **Commandée**, puis **Commencée**, puis **Terminée** ; avant qu'elle soit terminée, vous pouvez **Annuler la prestation**, en en donnant le motif. Chaque étape reste dans son historique.

Le devis, la facture et les paiements restent exactement tels quels à côté : la prestation montre les factures sur lesquelles elle est facturée, ce qui a été payé et toute correction, mais suivre le travail ne facture, n'encaisse et ne change rien. Il n'existe qu'une prestation par ligne commandée, quel que soit le chemin : depuis le devis, ou depuis la facture qui l'a facturée.

Une prestation engagée directement se facture depuis sa page. **La facturer** ouvre une nouvelle facture où le client et la ligne de la prestation sont déjà écrits : indiquez le prix, vérifiez-la et **Émettre la facture** ; la ligne émise est liée à la prestation, qui s'ouvre de nouveau avec la facture sous **Facturée sur**. Si vous l'avez facturée autrement, **Lier une facture** liste les lignes des factures émises à ce client : choisissez celle qui l'a facturée. Une ligne déjà liée à une autre prestation, ou celle d'un autre client, est refusée, et rien n'est lié.

Si une étape est refusée parce que la prestation a évolué entre-temps, elle est relue et vous réessayez ; si aucune réponse n'est arrivée, la même demande est renvoyée et le serveur ne la traite qu'une fois.

<!-- anchor: user.money.from-file -->
### Importer des données d’un fichier

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous venez d’un autre logiciel et voulez retrouver ici vos clients, vos fournisseurs et vos marchandises sans les saisir un par un.

<p><img src="images/user-money-from-file.fr.b4b5360e5.jpg" width="280"></p>

**Étapes**

1. Ouvrez **Données de base** et touchez [Importer des données d’un fichier](https://fdittgen-png.github.io/deskilo/#/settings/master-data/files).
2. Sur la carte de ce que vous importez, touchez **Obtenir le modèle**.
3. Écrivez une ligne par fiche et enregistrez le tableau en classeur Excel (.xlsx) ou en CSV.
4. Sur la même carte, touchez **Choisir un fichier** et prenez votre tableau.
5. Touchez le bouton qui dit combien de lignes ont été lues, par exemple **Vérifier 8 lignes**.
6. Lisez le résultat : ce qui peut être importé, ce qui existe déjà et les lignes refusées. Rien n’est encore écrit.
7. Touchez le bouton qui dit combien de fiches sont importées, par exemple **Importer 6 clients** ou **Mettre 5 articles en stock**.

<p><img src="images/user-money-from-file-checked.fr.b4b5360e5.jpg" width="280"></p>

<p><img src="images/user-money-from-file-checked--wide.fr.b4b5360e5.jpg" width="560"></p>

**L’ordre.** La page montre quatre sortes de données dans l’ordre où vous les importez : **Clients**, **Fournisseurs**, **Articles**, **Stock initial**. Les articles viennent avant le stock, car une ligne de stock désigne son article par son numéro dans l’ancien système.

**Le modèle.** Sa première ligne nomme les colonnes ; laissez-la telle quelle. Les deux lignes suivantes commencent par # et ne sont pas lues : les titres dans votre langue, et un exemple. Écrivez vos propres lignes en dessous.

**Les lignes refusées.** Chacune dit pourquoi, par exemple parce qu’un nom manque ou qu’un numéro figure deux fois. Les autres lignes peuvent être importées sans elle. **Enregistrer les lignes refusées** vous donne un tableau de ces seules lignes, chacune avec sa ligne dans votre fichier et la raison. Corrigez-les dans ce tableau et importez-le comme tout autre.

**Qui est déjà ici.** Une ligne sur quelqu’un que votre activité connaît le dit dans les mots des formulaires, avec qui c’est et à quel titre : **Probablement la même personne ou entreprise**, **Peut-être la même personne ou entreprise**, ou le nom seul sur une petite ligne. Touchez-la pour ouvrir la fiche existante, et choisissez **Avec une remarque** pour ne voir que ces lignes. La note ne fusionne rien et ne refuse rien : la ligne est importée si vous ne la retirez pas du fichier. Voir [Qui est déjà ici](#qui-est-déjà-ici).

**Les articles sans prix.** Une ligne dont le prix est vide est importée comme article non vendu. Le résultat dit combien il y en a et nomme les premiers. Écrivez 0 pour ce qui est gratuit. Pour vendre un tel article plus tard, ouvrez-le, choisissez **Modifier l’article** et activez **Je vends cet article** : le formulaire demande le prix.

**Anciens et nouveaux numéros.** Quand des clients, des fournisseurs ou des articles sont importés, **Enregistrer les anciens et nouveaux numéros** vous donne un tableau avec le numéro dans l’ancien système à côté du numéro actuel. Pour un article, c’est le code-barres.

**Annuler l’import d’un fichier.** Ouvrez le fichier sous **Fichiers déjà importés**, puis choisissez **Plus** → **Annuler l’import de ce fichier**. L’application demande **Annuler l’import de ce fichier ?** et dit ce qui se passe. Choisissez **Annuler l’import** ou **Laisser tel quel**. Les clients et les fournisseurs passent aux archives, les articles sont désactivés, et les quantités quittent de nouveau le stock par un mouvement distinct. Rien n’est supprimé, et le même fichier peut être importé de nouveau. Tant qu’une des fiches est utilisée, par exemple un client qui a une facture, l’import n’est pas annulé, et la page liste ce qui l’empêche.

**Bon à savoir**

- Vous voyez les cartes de ce que vous pouvez aussi créer à la main : les clients avec **Gérer les clients facturés**, les fournisseurs avec **Saisir les factures fournisseur**, les articles avec **Entrer et sortir des marchandises du stock**, le stock initial avec ce droit et **Approuver les ajustements de stock**.
- Les membres, les réservations, les factures et les listes de prix ne s’importent pas d’un fichier, et les colonnes sont celles du modèle.
- Un fichier a d’ordinaire 10 000 lignes au plus ; partagez un fichier plus long. Le contenu des lignes reste d’ordinaire 30 jours sur le serveur ; ensuite, il ne reste que le numéro dans l’ancien système, le résultat et la fiche. Qui détient **Modifier les réglages de l'espace** change les deux dans [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=business) : **Lignes d’un fichier venu d’un autre système** et **Jours de conservation des valeurs d’un tel fichier**.
- Si la connexion est coupée, rien n’est perdu : **Continuer** reprend là où cela s’est arrêté, et rien n’est importé deux fois.

> **Astuce** Dans la Démo, **Prendre un exemple** sur chaque carte apporte un tableau déjà rempli.

**Voir aussi:** [Données de base](#données-de-base) · [Stock](#stock)

<!-- anchor: user.money.stock -->
### Stock

**Public:** Administrateur·rice · Propriétaire

Ouvrez **Stock** dans le menu, juste sous **Achats et fournisseurs**. Tout ce qui touche aux articles et au stock s'y trouve, et ne se règle que là. Ses pages de tous les jours sont directement sous son nom ; **Rapports** réunit la valeur du stock et le rapport de péremption, et **Paramétrage** les emplacements, les unités de manutention, les groupes d'articles et les réglages du stock.

- **Stock** montre ce qui est en stock par article, variante, lot et emplacement, avec la quantité exacte. La page a deux onglets, **En stock** et **Mouvements**. **Mouvements** est le journal de chaque mouvement ; ouvrez-en un pour voir ce qui a bougé, tel que stocké et tel que saisi.
- **Transferts** montre les marchandises en route entre deux sites ; c'est là que vous déplacez des marchandises, réceptionnez ce qui est arrivé et sortez des marchandises.
- **Articles** est le registre des articles : les réglages de stock de chacun, ses variantes et ses articles fournisseur.
- **Emplacements** réunit les sites, zones, étagères et bacs avec leurs adresses.
- **Réglages du stock** garde tous les paramètres du stock sur une page : les fonctions du stock avec leurs interrupteurs, et les règles du stock. Un réglage du stock trouvé ailleurs renvoie ici. Chaque règle se change avec son propre droit (la plupart avec **Modifier les réglages de l'espace**, les règles de comptage et de péremption avec **Entrer et sortir des marchandises du stock**) ; une règle que vous ne pouvez pas changer montre sa valeur et nomme le droit qui la change.

**Quand rien n’est encore en stock.** Sans emplacement ou sans article, la page **Stock** propose **Ajouter votre premier emplacement** et **Ajouter votre premier article**. Avec les deux, elle dit *Rien n’est encore en stock.* et propose deux façons de commencer : **Saisir ce qui est sur vos étagères**, pour les marchandises que vous avez déjà, et **Nouveau bon de commande**, pour en commander à un fournisseur. Chaque bouton n’apparaît que si votre rôle le permet, et la commande seulement là où *Commander auprès des fournisseurs* est activé. L’onglet vide **Mouvements** dit *Chaque livraison, transfert, vente et correction de vos marchandises apparaîtra ici.*

**Ce qui est sur vos étagères le premier jour.** **Saisir ce qui est sur vos étagères** affiche chaque article qui n’a jamais bougé, une ligne pour chacun. Saisissez l’emplacement, la quantité et ce qu’une unité a coûté hors TVA. Laissez le coût vide si personne ne le connaît : les marchandises sont en stock malgré tout, et la valeur du stock les nomme sous *Coût inconnu*. Un article suivi par lot, par date de péremption ou avec une puce sur chaque pièce le demande dans sa ligne, et chaque variante a sa propre ligne. **Confirmer** enregistre ce que vous avez saisi ; une ligne qui ne peut pas être enregistrée reste affichée et dit pourquoi. Un article ajouté plus tard propose **Stock d'ouverture** sous **Articles** tant qu’il n’a jamais bougé.

<p><img src="images/user-stock-opening.fr.b4cc9279a.jpg" width="280"></p>

Saisir le stock d’ouverture demande deux droits, **Entrer et sortir des marchandises du stock** et **Approuver les ajustements de stock**. Avec le premier seul, le bouton ouvre un nouveau comptage de stock, là où *Inventaires de stock* est activé : choisissez l’article et l’emplacement, saisissez la quantité qui s’y trouve et enregistrez-la. Une fois le comptage appliqué, les marchandises sont en stock. Un comptage ne demande pas ce qu’elles ont coûté, et un article suivi par lot ou avec des variantes entre plutôt par une livraison.

**Déplacer des marchandises.** Sur **Transferts**, **Déplacer des marchandises** prend un article d'un emplacement pour le mettre sur un autre. Deux emplacements d'un même site déplacent les marchandises immédiatement ; des emplacements de sites différents les chargent « en route », et elles y restent, visibles sur **Transferts**, jusqu'à leur réception par l'autre site. **Réceptionner** sur un chargement en prend tout ou partie sur un emplacement du site de destination ; ce que vous laissez de côté reste en route. Une quantité est exacte telle que vous la saisissez, et une demande de plus que le stock disponible est refusée en entier : rien ne bouge.

**Sortir des marchandises.** Lorsque la fonction *Sortir des marchandises* est activée et que votre rôle peut déplacer le stock, **Sortir des marchandises** enregistre ce que l'entreprise a utilisé ou perdu, et cela quitte le stock définitivement. Une perte dit pourquoi : choisissez sa cause — date dépassée, abîmée, avariée, manquante ou autre — et ajoutez une remarque si vous le souhaitez ; une perte sans cause n'est pas enregistrée. La cause et la remarque s'affichent avec le mouvement.

Une vente qui ne peut pas être confirmée parce que le magasin principal contient moins que demandé indique ce que contient le magasin et propose **Ouvrir le stock** pour cet article.

Une entrée n'apparaît que lorsque sa fonction est activée et que votre rôle autorise sa page : qui peut seulement consulter voit les pages, pas les réglages. Les achats gardent ce qui s'achète ; les ventes, ce qui se vend.

<!-- anchor: user.money.stock.places -->
### Emplacements et adresses

**Public:** Administrateur·rice · Propriétaire

Vous voulez dire où les choses sont rangées, pour que la réception, l’inventaire et le prélèvement sachent où aller.

Ouvrez **Stock → Paramétrage → Emplacements**. Un emplacement a un niveau : **Site** (une succursale ou un dépôt central), **Zone** (une surface de vente, une réserve, une cour), **Allée**, **Travée** et **Étagère** ou **Bac**. Un emplacement se place seulement sous le niveau juste au-dessus : une zone sous un site, une allée sous une zone, une travée sous une allée, une étagère sous une travée. Un comptoir, une cuisine, un véhicule, une machine ou un casier se place n’importe où. Un entrepôt créé avant les niveaux compte comme un site.

Chaque emplacement a une **adresse**, écrite avec les codes de ses parents : `MAIN-SALES-A03-B02-S4` est le magasin principal, la surface de vente, l’allée 3, la travée 2, l’étagère 4. Le code d’un emplacement doit seulement différer de ses voisins sous le même parent : chaque travée peut avoir son étagère `S4`. Renommez un emplacement et les adresses en dessous suivent. Saisissez une partie d’une adresse, un nom ou un code-barres dans la recherche pour trouver un emplacement. Un emplacement est lu par son adresse partout où il apparaît : dans le stock, les mouvements, le trajet d’un transfert et les emplacements qu’un déplacement propose. **Imprimer les étiquettes** crée un PDF des emplacements affichés, une étiquette chacun : l’adresse en grand, le nom dessous et un code-barres (celui de l’emplacement, sinon son adresse) qu’un scan retrouve.

**Où il se trouve** indique dans quelle partie du bâtiment est un emplacement : un étage, une salle ou une table de votre plan, par exemple le placard du studio. Un emplacement qui n’est dans aucun autre peut aussi se trouver sur un site entier. Un emplacement placé dans un autre se trouve là où est celui-ci, tant que vous n’en choisissez pas un pour lui. Si un lieu du plan porte le même nom, le formulaire le propose et un toucher suffit. La liste montre où se trouve chaque emplacement. Cela ne déplace aucune marchandise et ne donne aucun droit. Une entreprise sans plan n’est pas interrogée.

**Bon à savoir**
- Un site indique s’il **reçoit des fournisseurs** ; désactivé, les marchandises n’y arrivent que par transfert depuis un autre site.
- Un emplacement sous un site est **prélèvement** (en rayon) ou **réserve** (surstock) ; c’est un conseil, jamais une quantité.
- Le caractère entre les niveaux est le paramètre de l’entreprise **Séparateur dans l’adresse d’un emplacement** (un tiret, un point, une barre oblique ou deux-points) ; seule l’écriture de l’adresse change. Il se règle dans **Réglages du stock**.

<!-- anchor: user.money.stock.reorder -->
### Réapprovisionnement : ce qui est bas et ce qu'il faut commander

**Public:** Administrateur·rice · Propriétaire

Vous voulez voir ce qui va manquer et le commander sans passer en revue les rayons.

Quand un article tombe à son seuil, qui peut gérer le stock ou les achats reçoit **un avis** dans la boîte de réception (sous Argent) : l’article, le site, ce qui est en stock et le seuil. Il n’est donné qu’une fois tant que le stock reste bas, et dit quand le stock repasse au-dessus du seuil. Le toucher ouvre cette page.

Ouvrez **Stock → Réapprovisionnement** (la fonction *Seuils de réapprovisionnement* doit être activée). La page a deux listes.

- **Stock bas** liste chaque article ou variante au niveau de son seuil ou en dessous, ou qui le sera une fois ses commandes comptées, par site. Trois chiffres figurent dessous : ce qui est **en stock**, ce qui est **en commande** (envoyé à un fournisseur et pas encore livré) et ce qui est **promis** (à livrer encore sur les commandes de vos clients). Ce qui est dans des brouillons de commande est dit à part. Quand un article a un seuil sur plusieurs sites, en commande et promis valent pour tous les lieux ensemble et la proposition ne les compte pas. Une ligne de commande dans une unité sans conversion vers celle de l’article n’est pas comptée, et la page le dit. La liste est lue dans le registre du stock, exactement, dans l’unité de l’article ; un article sans seuil n’est jamais listé. Un emplacement en transit ne compte pas comme stock disponible.
- **Que commander** regroupe ce qui est bas par fournisseur dont l’article est marqué **préféré**, dans l’unité d’achat de cet article, arrondi à l’unité entière supérieure. Un article sans article fournisseur préféré figure sous **Aucun fournisseur choisi** : marquez-en un dans les articles fournisseur de l’article. Un article bas qu’une commande envoyée couvre déjà indique **En route** à la place du bouton.

**Créer un brouillon de commande** crée un brouillon de commande d’achat à partir d’un groupe. Il reprend le prix, la description, le minimum et le multiple de commande de l’article fournisseur, et attend la marchandise après le délai le plus long. Une ligne dont l’article n’a pas de prix dans la devise de la commande reste à 0 : la page dit combien de lignes ont besoin d’un prix, et **Ouvrir le brouillon de commande** vous y mène. Ce n’est qu’un brouillon : rien n’est commandé ni envoyé tant que vous ne le confirmez pas dans les commandes d’achat. Il faut le droit de gérer les achats ; demander deux fois le même brouillon ne le crée qu’une fois. Si la commande est pour le projet d’un client, choisissez-le sous **Projet** dans le brouillon : la commande et sa facture figurent alors sur [la page du projet](#mener-un-projet-client).

**Quand le reste d'une livraison ne viendra pas.** Ouvrez la commande d'achat arrivée en partie et choisissez **Solder le reste**, avec le motif. La commande indique alors **Soldée · 6 sur 8 reçus**, et le stock n'attend plus les biens manquants. Plus rien ne peut y être reçu : ce qui arrive encore se commande à nouveau.

Les **seuils de réapprovisionnement** (sous les deux listes) font qu’un article est bas. Chacun montre l’article, le site, le seuil et ce qu’il faut commander alors : une quantité, *jusqu’à* un niveau, ou rien (il signale seulement). Qui peut gérer le stock en ajoute un avec **Ajouter un seuil** ou ouvre un seuil pour le modifier. Le seuil et la quantité sont des nombres exacts (la virgule décimale convient) ; un niveau à atteindre doit être au-dessus du seuil, un seuil donne une quantité ou un niveau, pas les deux, et un article a un seuil par site (et par variante). L’article, la variante et le site d’un seuil ne se changent pas ensuite : créez-en un autre. Un seuil désactivé est conservé et ne signale rien.
<!-- anchor: user.money.stock.registry -->
### Le registre des articles

**Public:** Administrateur·rice · Propriétaire

Vous voulez une seule liste qui dise, pour chaque article et chaque variante, ce que c’est, ce que cela coûte et se vend, où c’est rangé et combien il y en a.

Ouvrez **Stock → Articles**. Chaque article montre son nom, son prix, ce qui est en stock et son emplacement de rangement, et un badge quand l’article attend quelque chose : *Stock bas* ou *Sans prix*. Sur un téléphone, chaque article est une carte ; sur une tablette tenue à l’horizontale ou un ordinateur, les articles forment un tableau aux colonnes **Nom**, **Prix TTC**, **TVA**, **En stock**, **Emplacement de rangement**, **Groupe** et **Statut**, trié d’un clic sur **Nom**, **Prix TTC** ou **En stock**. Une entreprise qui ne facture pas de TVA voit **Prix** et aucune colonne **TVA**. Un seul clic sur un article l’ouvre, pour tout voir et tout modifier ([La page d’un article](#la-page-dun-article)) ; vous pouvez aussi agir depuis la liste ([Agir sur un article depuis la liste](#agir-sur-un-article-depuis-la-liste)).

- **Filtrez** par un emplacement pour voir ce qui y est rangé et dans les emplacements en dessous, ou choisissez la puce *Sans emplacement de rangement* pour voir ce qui n’en a pas. La puce n’apparaît que tant que vous avez plus d’un emplacement, tout comme le *Pas d’emplacement de rangement* en gris sur un article : ce n’est pas un avertissement.
- **Non vendu et gratuit.** Un article que vous ne vendez pas affiche **Non vendu** à la place d’un prix. La puce *Gratuit* garde les articles actifs que vous vendez au prix de 0 ; *Tous les articles* ramène les autres.
- **Recherchez** par nom, code-barres ou adresse. Saisir ou scanner un code-barres dans la recherche et valider ouvre cet article.
- Les longues listes se chargent par pages : choisissez *Afficher plus*.
- Tant qu’il n’y a aucun article, la page dit *Aucun article pour l’instant. Ajoutez ce que vous vendez ou tenez en stock.* et propose **Ajouter un article**.
- Le dernier coût connu n’apparaît sur la page de l’article que si votre rôle peut voir les finances ou gérer les achats ; sinon elle indique *coût non affiché*. Un coût qu’aucune livraison n’a encore donné reste *coût inconnu*, jamais zéro.

<!-- anchor: user.money.stock.actions -->
### Agir sur un article depuis la liste

**Public:** Administrateur·rice · Propriétaire

Vous voulez changer une chose d’un article — son prix, son emplacement, son groupe — sans ouvrir sa page.

- **Sur un téléphone**, chaque carte se termine par une rangée de puces, chacune une icône et un mot : **Modifier** (nom, prix et TVA), **Emplacement**, **Groupe**, **Puces**, **Réglages**, **Variantes** et **Fournisseurs**. Faites glisser la rangée de côté quand elle ne tient pas. Une puce ouvre le même éditeur que la page de l’article ; touchez la carte elle-même pour ouvrir la page.
- **Sur une tablette tenue à l’horizontale ou un ordinateur**, cochez la case au début d’une ligne. La barre au-dessus du tableau nomme alors l’article et propose **Modifier l’article**, **Emplacement**, **Groupe**, **Puces**, **Réglages du stock**, **Variantes**, **Articles fournisseur** et **Ouvrir**. La case ne fait que choisir l’article pour la barre ; un clic ailleurs sur la ligne ouvre l’article à côté de la liste. Les flèches parcourent les lignes, Espace en coche une et Entrée l’ouvre ; **Effacer la sélection** retire la coche. Les mêmes actions figurent dans le menu de chaque ligne : cliquez sur ses trois points, ou faites un clic droit sur la ligne.
- Si rien n’est coché, la barre dit *Cochez un article pour agir dessus* et propose **Ajouter un article**. La recherche, l’emplacement et *Sans emplacement de rangement* sont à sa gauche.

**Bon à savoir**

- Seul ce que votre rôle permet est proposé : sur un téléphone et dans le menu d’une ligne, les autres actions n’apparaissent pas, celui qui peut seulement voir le stock n’en a donc aucune ; dans la barre, sur un ordinateur, elles sont grisées. **Modifier l’article** demande le droit de gérer les services ou celui de gérer le stock, le reste celui de gérer le stock.
- Après un enregistrement, la liste relit l’article : la ligne reste cochée et montre ses nouvelles valeurs.
- **Groupe** et **Puces** apparaissent là où l’entreprise utilise les groupes d’articles et les puces.

**Voir aussi:** [Le registre des articles](#le-registre-des-articles) · [La page d’un article](#la-page-dun-article)

<!-- anchor: user.money.stock.item -->
### La page d’un article

**Public:** Administrateur·rice · Propriétaire

Vous voulez tout ce qui concerne un article au même endroit, et modifier chaque partie là où vous la lisez.

Sur un téléphone, touchez la carte d’un article dans **Stock → Articles** : il s’ouvre comme une page à part. Sur une tablette tenue à l’horizontale ou un ordinateur, cliquez sur sa ligne ou appuyez sur Entrée : il s’ouvre à côté de la liste, qui garde sa recherche, ses filtres et la coche. L’adresse nomme l’article ouvert : un lien ou un rechargement ouvre le même, et revenir en arrière le ferme. Chaque partie de la page a sa propre action, nommée d’après ce qu’elle modifie :

- **Aperçu** : le prix, la TVA, l’unité, le code-barres et le dernier coût connu. **Modifier l’article** ouvre [le formulaire du même nom](#nouvel-article-et-modifier-larticle).
- **Stock** : ce qui est en stock et l’emplacement de rangement, de l’article ou de chaque variante, et **Où il se trouve** : les premiers emplacements qui le contiennent (**Voir tous les emplacements** les montre tous). **Changer l’emplacement de rangement** dit où l’article est rangé : son allée, son étagère ou son bac. C’est un conseil pour le rangement, l’inventaire et le prélèvement : le stock peut être ailleurs, et le changer ne déplace rien. **Modifier les unités, les codes et le suivi** ouvre les réglages du stock de l’article.
- **Groupe et puces**, là où l’entreprise les utilise : le groupe de l’article. **Changer de groupe** le déplace et montre d’où vient chaque réglage ; **Modifier les puces** lie ou retire ses puces.
- **Variantes** : les variantes en vente, avec leurs propres prix. **Modifier les variantes** en ajoute ou les change.
- **Composé de**, là où l’entreprise s’en sert : les composants d’un plat ou d’un lot, et combien on peut encore en faire. **Modifier les composants** les change. Lisez [De quoi un article est fait](#de-quoi-un-article-est-fait).
- **Articles fournisseur** : les articles de fournisseurs qui désignent cet article. **Modifier les articles fournisseur** en associe un autre. Un article qui ne nomme pas d'unité propre suit l'unité dans laquelle le groupe de son article l'achète ; le premier choix de la liste, **Du groupe de l'article**, ramène au groupe. **Que commander** et la commande brouillon qui en est tirée achètent dans cette unité, en unités entières. Le prix est dans la devise des commandes à ce fournisseur, sinon dans celle de votre entreprise ; **Autre devise** la change. La liste dit ce que demande chaque fournisseur, par exemple **Atelier Plume · AP-204 · 215,00 € par pièce · 5 jours**. **Ne plus utiliser cet article** prend effet aussitôt, et **Annuler** revient en arrière : un article arrêté figure sous **Plus utilisés**, ne propose ni prix ni commande, et **Utiliser de nouveau cet article** le remet en usage.

**Bon à savoir**

- **Modifier l’article** demande le droit de gérer les services ou celui de gérer le stock ; toute autre action, le droit de gérer le stock. Qui peut seulement voir le stock lit l’aperçu, le stock et les variantes, sans aucune action.
- **Unité de vente** et **Unité d'achat**, dans l'éditeur de l'article, sont les unités dans lesquelles une ligne démarre. Laissées vides, elles suivent le groupe de l'article en direct : le champ indique *Groupe : <unité>*. Celle que vous choisissez est celle de l'article, et **Reprendre celle du groupe** la rend. L'unité de stock est figée dès que le stock a bougé dans cette unité.
- Les badges en haut de la page disent ce que l’article attend encore.
- Après un enregistrement, la page montre aussitôt la nouvelle valeur, la liste aussi.

**Voir aussi:** [Le registre des articles](#le-registre-des-articles) · [Groupes d’articles](#groupes-darticles)

<!-- anchor: user.money.stock.composition -->
### De quoi un article est fait

**Public:** Administrateur·rice · Propriétaire

Vous vendez quelque chose que vous assemblez vous-même, un plat ou un coffret cadeau, et vous voulez savoir combien vous pouvez encore en faire avec le stock.

Ouvrez l’article dans **Stock → Articles** (il faut la fonction *De quoi un article est fait*). La carte **Composé de** énumère ses composants.

1. Choisissez **Modifier les composants**, puis le premier **Composant**. Saisissez la **Quantité** qui entre dans une unité de l’article, son **Unité** et la **Perte (%)**.
2. **Ajouter un composant** ajoute le suivant, **Retirer ce composant** en enlève un.
3. Enregistrez. La carte montre les composants et, par exemple, **Suffit pour 14**.

- **Quantité et unité.** Vous pouvez employer toute unité à partir de laquelle le composant se convertit, par exemple des grammes d’une farine tenue en kilos.
- **La perte** est ce qui se perd en route. Elle s’ajoute à la quantité : 0,25 kg avec 2 % de perte demandent 0,255 kg.
- **Suffit pour** est calculé sur ce qui se trouve dans vos propres emplacements, perte comprise. Le composant qui s’épuise le premier décide. Seules les personnes qui peuvent voir le stock lisent ce nombre. Quand une unité n’est plus convertible, la carte le dit au lieu d’afficher un nombre.
- **Variantes.** Une variante sans composants propres est faite **Comme pour tout l’article**. **Modifier les composants** sous la variante lui en donne.
- **Des articles faits d’articles.** Un composant peut lui-même être composé : les articles peuvent être imbriqués sur cinq niveaux au plus, et chaque composant figure une seule fois dans une liste.
- **Pas de stock propre.** Un article composé n’est pas tenu en stock. Tant qu’il en reste, le formulaire refuse les composants et dit combien il y en a : écoulez-le ou sortez-le d’abord. Une fois le dernier composant retiré, c’est de nouveau un article ordinaire.

**Bon à savoir**

- Quand vous vendez un tel article, ses composants sortent du stock : à la caisse, sur une facture, avec une livraison ou à la confirmation d’une consommation. Ce sont les composants du jour de la vente qui comptent. Ce qui périme en premier sort en premier.
- S’il manque un composant, rien n’est vendu et rien ne sort du stock. Le message nomme ce composant.
- Un retour remet en stock ce qui est sorti à la vente, même si vous avez changé les composants depuis.
- L’article lui-même n’est jamais reçu, compté ni déplacé. Faites-le avec ses composants.
- Des composants enregistrés ne sont jamais écrasés : chaque enregistrement est une nouvelle liste, qui vaut à partir de son jour.
- Changer les composants demande le droit de gérer les prestations ou celui de gérer le stock. Qui peut seulement voir le stock lit la carte, sans le bouton.
- Quand quelqu’un d’autre a enregistré les composants entre-temps, votre saisie reste dans le formulaire. **Relire les composants** montre les siens.

**Voir aussi:** [La page d’un article](#la-page-dun-article) · [Le registre des articles](#le-registre-des-articles)

<!-- anchor: user.money.stock.item-form -->
### Nouvel article et Modifier l’article

**Public:** Administrateur·rice · Propriétaire

Vous voulez dire ce qu’est un article, combien il coûte, et si vous le vendez, l’achetez ou les deux.

**Nouvel article** et **Modifier l’article** sont un seul formulaire. Il demande le nom, si vous vendez et achetez l’article, le **Prix TTC** avec le **Taux de TVA** à côté, l’unité dans laquelle l’article est **compté**, son code-barres et son emplacement d’origine. Sous le prix figure ce qui reste hors TVA, calculé pendant la saisie ; une entreprise qui ne facture pas de TVA voit un prix et aucun taux. Un nouvel article commence avec le taux du dernier article créé et, s’il n’y a qu’un emplacement, avec celui-ci.

**À quoi sert l’article.** Deux interrupteurs le disent ; pour un nouvel article, les deux sont activés.

- **Je vends cet article** le propose sur une facture, un devis et une commande client, et à la caisse. Désactivez-le pour ce que vous consommez vous-même : le formulaire ne demande alors aucun prix, et la liste indique **Non vendu**. Un prix déjà saisi est conservé et réapparaît quand vous le réactivez.
- **J’achète cet article** le propose sur un bon de commande et sur une facture fournisseur.
- Une ligne qui contient déjà l’article le garde et indique **N’est plus vendu** ou **N’est plus acheté**. Rien de ce que vous avez écrit ne change.

**Le prix.** Un article que vous vendez en a besoin. Si vous le laissez vide, le formulaire demande : *Combien coûte-t-il ? Saisissez 0 s’il est gratuit.* Avec 0, l’article est gratuit : la liste, la page de l’article, la caisse et votre page publique indiquent **Gratuit**. Une facture, un devis et un ticket affichent le montant.

**Ce qui ne change plus.** Dès que le stock a bougé, vous ne pouvez plus changer l’unité dans laquelle l’article est compté, ni son suivi. Le formulaire et **Modifier les unités, les codes et le suivi** disent depuis quand.

**Un code déjà utilisé.** Si un autre article a déjà ce code, le formulaire nomme cet article. **L’ouvrir** l’affiche par-dessus votre formulaire, qui garde ce que vous avez saisi.

**Depuis un bon de commande.** La liste **Article du catalogue** d’une ligne se termine par **Nouvel article**, qui ouvre ce formulaire, et **Nouveau service**, pour ce que vous ne gardez pas en stock. Votre rôle décide de ce que vous voyez. Ce que vous créez figure aussitôt sur la ligne. S’il manque un article dans la liste, son interrupteur **J’achète cet article** est désactivé : le bon indique sous ses lignes combien d’articles ne sont pas achetés, et **Articles** vous y mène.

- **Plus** affiche la **Description** et l’**Unité de vente**, qui suit l’unité tant que vous n’en choisissez pas une autre. Pour un article existant, **Catégorie, promotion et page publique** ouvre le reste par-dessus le formulaire : ce que vous avez saisi reste en place et est enregistré avec le formulaire.
- **Si une partie seulement a été enregistrée**, le formulaire reste ouvert et indique ce qui est enregistré, ce qui ne l’est pas et pourquoi. Enregistrez à nouveau : seul le reste est envoyé.
- **Si quelqu’un d’autre a modifié entre-temps l’unité, le code-barres ou un interrupteur**, le formulaire indique ce qui est enregistré maintenant. Un champ que vous n’avez pas touché prend la nouvelle valeur. Vérifiez les champs et enregistrez à nouveau.
- **Si quelqu’un d’autre a modifié entre-temps le nom, le prix, le taux de TVA ou la description**, rien n’est écrasé. Le formulaire reste ouvert et indique sous le champ ce qui est enregistré maintenant et ce que vous avez vu. **Prendre 4,80 €** met la valeur enregistrée dans le champ, et vous enregistrez comme d’habitude. **Garder ma saisie** enregistre ce que vous avez saisi ; le formulaire s’enregistre de lui-même dès qu’aucune question de ce genre n’est ouverte. D’ici là, rien d’autre du formulaire n’est enregistré ; seul un article que vous retirez de la vente l’est tout de suite.
- **Si les taux de TVA ou les emplacements ne peuvent pas être lus**, le formulaire le dit et propose **Réessayer**.
- **Qui peut modifier quoi.** Le nom, le prix, le taux et la description demandent le droit de gérer les services, le reste celui de gérer le stock. Ce que vous ne pouvez pas modifier est grisé, avec le droit nécessaire.

**Voir aussi:** [La page d’un article](#la-page-dun-article) · [Le registre des articles](#le-registre-des-articles)

<!-- anchor: user.money.stock.groups -->
### Groupes d’articles

**Public:** Administrateur·rice · Propriétaire

Vous voulez dire une fois ce qu’une famille d’articles a en commun — combien de temps elle se garde, comment elle est suivie, à quelle fréquence elle est comptée — et que chaque article suive.

Ouvrez **Stock → Paramétrage → Groupes d’articles** (il faut la fonction *Groupes d’articles* sous la gestion du stock). Un groupe a un nom, se place au sommet ou dans un autre groupe (un seul niveau de sous-groupes) et porte les réglages que vous choisissez : **suivi**, **durée de conservation**, **mode de puce**, **unité de stock**, **compter tous les n jours**, **âge minimum** et **vendu au poids**. Un réglage laissé *Non défini* n’est pas décidé à ce niveau.

- **Un article suit son groupe tant qu’il n’a pas sa propre valeur.** La valeur en vigueur est celle de l’article s’il en a une, sinon celle de son sous-groupe, sinon celle de son groupe. Ouvrez un article dans **Stock → Articles** et choisissez **Changer de groupe** pour voir d’où vient chaque réglage (*Du groupe Boissons depuis le 3 déc.* ou *Valeur propre*), le déplacer dans un autre groupe et rendre une valeur propre avec **Utiliser la valeur du groupe**. Dans les **réglages de stock** de l’article, *Valeur propre* s’affiche à côté d’un réglage pour lequel l’article garde sa propre valeur face à son groupe (suivi, durée de conservation, unité de stock).
- **Chaque changement est prévisualisé.** En enregistrant un groupe, vous voyez d’abord ce que le changement atteint : *s’applique à 1, 1 gardent leur propre valeur, 0 ne peuvent pas être atteints*. Rien n’est appliqué avant un deuxième enregistrement ; toute modification entre-temps demande un nouvel aperçu. Un article que le changement ne peut pas atteindre (par exemple une unité sur un article qui a déjà des mouvements) est listé, et le changement du groupe est enregistré pour les autres.
- **Propositions et prix.** Un groupe peut proposer à un nouvel article une **unité d'achat par défaut** avec son facteur (un nombre ou une fraction comme 1/3), un **seuil et une quantité de réapprovisionnement** et une **zone de rangement** : ils sont copiés dans un nouvel article comme point de départ et n'atteignent aucun article existant. Le **taux de TVA**, la **nature de la prestation**, l'**arrondi du prix** et la **marge cible sur le coût** ne sont montrés et réglés que par qui peut gérer les services et voir les finances ; pour tous les autres, ils ne sont ni montrés ni modifiés par un enregistrement.
- **Taxe et unité de réception.** Un groupe nomme aussi la **TVA à la vente**, la **TVA à l'achat** (chacune choisie parmi les taux de l'entreprise) et l'**Unité de réception des marchandises** avec son facteur. Comme les unités du groupe, elles sont suivies en direct : un article sans valeur propre lit la valeur actuelle de son groupe et le dit, une modification du groupe l'atteint aussitôt, et un article peut prendre la sienne et la rendre au groupe. Une nouvelle ligne de commande ou de facture pour l'article démarre sous ce taux, et une réception de marchandises propose l'unité de réception en plus des unités de la ligne. Elles ne sont montrées et modifiées que par qui peut gérer les services et voir les finances.
- **Historique.** La feuille du groupe liste chaque changement avec le nombre d’articles atteints ; la ligne d’origine d’un article dit depuis quand.
- Un sous-groupe ne peut pas avoir de sous-groupes ; les puces par pièce demandent un suivi à la pièce ; un groupe encore utilisé par des articles ne se supprime pas (déplacez-les d’abord). Ce qui est déjà enregistré — factures, réceptions, mouvements — ne change jamais.
- Modifier les groupes demande le droit de gérer le stock ; les lire, celui de le voir.
<!-- anchor: user.money.stock.labels -->
### Étiquettes de rayon et étiquettes de prix

**Public:** Administrateur·rice · Propriétaire

Vous voulez que les rayons affichent le nom, le prix et le code-barres de chaque article, imprimés à partir de ce que DesKilo sait déjà.

Il faut la fonction *Étiquettes de rayon et étiquettes de prix* sous la gestion du stock. Un groupe d'articles, ou un article qui garde le sien, nomme un **format d'étiquette** choisi dans une liste :

- **Étiquettes de rayon, A4, 2 × 7** et **Étiquettes de rayon, A4, 3 × 8** : une feuille d'étiquettes, faite en PDF et envoyée à l'impression ou au partage du système.
- **Étiquette de prix, rouleau de 58 mm** et **Étiquette de prix, rouleau de 80 mm** : des étiquettes imprimées l'une après l'autre sur l'imprimante de la caisse de cet appareil.

Choisissez le format dans la fiche du groupe (**Format d'étiquette**), ou pour un article dans **Changer de groupe** (**Format d'étiquette de cet article**). Un article suit le format de son groupe, sauf s'il garde le sien.

Pour imprimer, ouvrez **Stock → Articles** et choisissez **Imprimer des étiquettes**. Cochez les articles (ou **Tous ceux affichés**), réglez les exemplaires de chacun (un par défaut) et vérifiez le **Format de cette impression** : il part du format qu'ont la plupart des articles cochés. **Aperçu** montre les étiquettes telles qu'elles s'imprimeront — les pages A4 dans la grille du format, ou les étiquettes à la largeur du rouleau — et **Imprimer** les imprime.

- **Ce que dit une étiquette.** Le nom de l'article ; son prix tel que la caisse le vend, dans la devise de l'entreprise ; quand il se vend dans une autre unité que son unité de stock (une bouteille de 0,75 l), le prix par unité de stock (par l, kg ou pièce) ; et son code-barres : son GTIN en EAN-13, sinon son propre code en Code 128.
- **Seul ce que cet appareil peut imprimer est proposé.** Sans imprimante de caisse définie sur cet appareil, les étiquettes de prix ne sont pas proposées ; sur une imprimante de 58 mm, seule celle de 58 mm l'est.
- **Articles d'un autre format.** Les articles dont le format propre diffère s'impriment dans celui choisi pour cette impression, et la fenêtre dit combien.
- **Format à choisir à nouveau.** Un format d'étiquette saisi en texte libre avant que les formats soient une liste garde son format quand son texte en nomme un ; tout autre est effacé, et le groupe ou l'article affiche *Format à choisir à nouveau* avec le texte qu'il contenait, jusqu'à ce qu'un format soit choisi.
- Imprimer des étiquettes demande le droit de voir le stock. Fonction désactivée, aucun format n'est proposé et rien n'est imprimé ; un format déjà défini est conservé.

<!-- anchor: user.money.stock.scanning -->
### Travailler avec un scanner

**Public:** Administrateur·rice · Propriétaire

Vous voulez recevoir, déplacer et sortir des marchandises en scannant, sans toucher un champ.

Un scanner de codes-barres en mode clavier (il saisit le code puis appuie sur Entrée) fonctionne dans les feuilles de déplacement et de sortie, au rangement d’une livraison, et sous **Stock → Articles** et **Stock → Paramétrage → Emplacements**. Il n’est pas nécessaire de toucher un champ d’abord. Un champ de texte qui a le focus garde sa propre saisie : ce que vous tapez n’est jamais pris pour un scan.

- **Scannez l’emplacement, puis les articles.** Un code d’emplacement fixe l’emplacement courant ; il reste jusqu’à ce que vous en scanniez un autre et s’affiche en haut (*Rangement dans …*). Pour un déplacement, le premier emplacement est la source et le second la destination. Un code d’article, de variante ou de conditionnement désigne l’article et le compte : un code de carton ajoute la quantité exacte du carton (par exemple 12 pièces), une étiquette de lot fixe le lot.
- **Un scan répété** en ajoute un de plus ou, si votre entreprise l’a choisi dans les réglages du stock (*Scan répété*), vous place sur le champ de quantité.
- **Un code qui ne désigne rien** affiche *Code … inconnu — l’ajouter à un article ?* ; qui peut gérer le stock ouvre les articles et le donne à l’un d’eux. Un emplacement qui ne peut pas recevoir de marchandises, ou un article non tenu en stock, est refusé en toutes lettres et rien n’est rempli.
- **Un scan n’envoie rien.** Il remplit seulement le formulaire ; le bouton que vous pressez exécute la même commande, avec les mêmes droits, que sans scanner.
- **La caméra.** Sur un téléphone ou une tablette, **Scanner avec la caméra** (dans la barre de scan d’une feuille de marchandises) ouvre la caméra comme scanner : codes-barres de produits (EAN-13, EAN-8, UPC-A/E, Code 128) et étiquettes 2D des emplacements et des produits GS1 (DataMatrix, QR). Chaque code suit le même chemin qu’avec un scanner qui tape, et la caméra reste ouverte pour des scans répétés, en disant combien de codes elle a lus et la dernière ligne. Un code-barres dont la clé de contrôle est fausse est *mal lu* : scannez à nouveau, rien n’est envoyé. Une étiquette GS1 fixe l’article et, quand l’article suit les lots ou la péremption, le lot et la date de péremption. La confirmation d’une lecture (rien, une vibration, un clic) est un réglage de l’appareil sous **Stock → Paramétrage → Réglages du stock → Scanner**. Si la caméra ne démarre pas, autorisez l’accès à la caméra pour DesKilo dans les réglages de l’appareil ; dans un navigateur ou sur un ordinateur, saisissez le code ou utilisez un scanner matériel.
- **Réglages.** L’usage du scanner dépend de la fonction *Scanner* de l’entreprise, sous la gestion du stock. Le plus long intervalle entre deux touches d’un scan (une personne tape moins vite qu’un scanner) et ce qui termine un code (Entrée, Tab ou les deux) sont propres à l’appareil, sous **Stock → Paramétrage → Réglages du stock → Scanner**.

<!-- anchor: user.money.stock.nfc -->
### Puces avec le NFC du téléphone

**Public:** Administrateur·rice · Propriétaire

Vous voulez associer une puce NFC à un article ou à un emplacement, et lire des puces en travaillant, avec le téléphone que vous avez déjà.

Avec la fonction *Puces* activée et un téléphone qui lit le NFC, **Modifier les puces** sur la page d’un article et le bouton de puces de chaque ligne de **Stock → Paramétrage → Emplacements** lisent une puce, et la barre de scan d’une feuille de marchandises affiche **Lire une puce**. Le bouton est absent sur un appareil sans NFC (un ordinateur, la plupart des tablettes, un téléphone dont le NFC est coupé) : utilisez-y un scanner ou un lecteur portable.

- **Associer une puce.** Ouvrez les puces d’un article ou d’un emplacement, touchez **Lire une puce** et approchez la puce du dos du téléphone. Une lecture associe une puce. Relire la même puce indique qu’elle était déjà associée ici et n’associe rien de nouveau ; une puce associée à autre chose est refusée et dit à quoi. Un propriétaire peut porter plusieurs puces. Le serveur accepte le code en majuscules ou minuscules, avec espaces, deux-points ou tirets.
- **Retirer une puce** perdue, abîmée ou remplacée : choisissez le motif. Une puce retirée récemment ne peut pas être associée de nouveau tout de suite (le délai est un réglage du stock), et une puce sur une pièce encore en stock ne peut pas être retirée.
- **Lire dans une feuille de marchandises.** Une puce se lit comme un code scanné : une puce d’emplacement fixe l’emplacement courant, une puce d’article compte l’article. Une puce lue deux fois dans une feuille est ignorée (*déjà lue*) ; une puce qui ne désigne rien dit *Puce inconnue*.
- **Les étiquettes UHF** ne sont pas lisibles par un téléphone. Un article qui n’en a que de telles dit *utilisez le lecteur RFID*.
- Associer demande le droit de gérer le stock ; lire, celui de le voir.

<!-- anchor: user.money.till -->
### Caisse

**Public:** Administrateur·rice · Propriétaire

Vous servez des clients au comptoir et voulez que chaque vente soit faite en quelques secondes, numérotée et payée en espèces.

Ouvrez **Caisse** dans le menu des ventes (elle demande la fonction tickets de caisse et le droit d'émettre des factures). Les articles sont des touches : un appui en enregistre un, un second en ajoute un. Touchez une ligne pour saisir exactement la **Quantité vendue**, par exemple 0,350 pour un article pesé (une virgule est lue comme un point ; la quantité doit être supérieure à zéro, avec six décimales au plus). Le serveur tarife le panier, taxe comprise, et la caisse affiche **Total à payer** ; rien n'est calculé sur le téléphone.

Appuyez sur **Encaisser en espèces** et saisissez les **Espèces remises** (ou **Compte juste**). Moins que le total est refusé avant tout envoi. Le serveur numérote la vente et la caisse indique la monnaie à rendre ; **Client suivant** repart d'un panier vide. Envoyer deux fois la même vente ne la vend jamais deux fois.

Là où votre pays n'autorise pas encore la caisse, elle nomme l'opération manquante et ne propose rien : rien n'est numéroté ni encaissé. Une ligne de marchandise demande la gestion de stock ; un refus du serveur est dit en mots.

Un article tracé indique d'où il a été pris. Quand vous vendez un article suivi par lot sans choisir de lot, la vente le prend dans les lots en stock, celui qui expire le premier d'abord et jamais un lot périmé ; sous la ligne vendue, la caisse affiche le code de chaque lot tel qu'il a été reçu, avec la quantité prise, par exemple **Lot SUP-A × 2 · Lot SUP-B × 1**, et chaque pièce par son étiquette. Si l'entreprise utilise un lecteur, scannez l'étiquette d'une pièce pour l'ajouter : la vente prend exactement les pièces scannées, et la même pièce deux fois est refusée. Ces identifiants de traçabilité sont figés avec le ticket : modifier plus tard un lot ou une étiquette ne change jamais un ticket déjà émis. Dans le stock, la traçabilité d'un lot ou d'une pièce indique le ticket qui l'a vendu. La caisse prend les marchandises dans son lieu de vente et dans tous les lieux qui en dépendent — le magasin principal `MAIN`, sauf si vous en choisissez un autre : par caisse en modifiant la caisse, ou pour toute l'entreprise dans le réglage *Lieu d'où la caisse vend*. Un lieu voisin, comme une réserve, ne sert pas à la vente.

Pour choisir le lot vous-même, appuyez sur **Choisir le lot** sur la ligne : les lots en stock sont listés avec leur date et ce qu'il en reste, le premier à expirer en premier. Un lot dont la date est dépassée est affiché et ne peut pas être choisi. **Le premier à expirer (choisi par le stock)** rend le choix au stock. Un article qui n'est pas suivi par lot dit qu'il n'a pas de lot à choisir.

**Stock sur les touches.** Un article dont le réglage **Afficher le stock à la caisse** est activé, sur son groupe d'articles ou sur l'article lui-même, indique sur sa touche combien il y en a en stock, dans son unité de stock (**12 en stock**). Le nombre compte les emplacements de l'entreprise qui tiennent du stock, ni les pertes ni la marchandise en route, et il est relu après chaque vente. C'est une information : la caisse vend toujours un article à 0. C'est une fonction à demander : activez d'abord **Stock sur les touches de caisse** dans l'écran **Fonctionnalités**.

<!-- anchor: user.money.till.basket -->
#### Panier

Le **Panier** liste ce que le client achète, dans l'ordre de saisie ; vide, il dit *Touchez un article pour commencer une vente.* Touchez une ligne pour changer sa **Quantité vendue**, ou retirez-la avec *Retirer … du panier*, tant qu'elle n'est pas payée. Le serveur recalcule le prix de chaque ligne après un changement, et la caisse affiche **Total à payer**, taxes comprises.

**Nommer le client** sous les lignes choisit le membre à qui la vente est faite, trouvé par son nom ; le ticket est alors le sien, et imprime son nom sous la date, comme chacun de ses duplicatas. **Client** le change tant que la vente n'est pas payée, et **Aucun client** le retire. Là où l'entreprise nomme un client à chaque vente (le réglage du comptoir **Ventes sans client nommé**), la caisse le dit tant qu'aucun n'est nommé, et refuse le paiement sans client. Le client suivant commence sans. Pendant la vente hors ligne, une vente ne garde aucun client.

**Ajouter une note** sous les lignes écrit la note du client de la vente : jusqu'à 500 caractères, imprimée sur le ticket sous le paiement. Changez-la avec **Note sur le ticket** tant que la vente n'est pas payée ; enregistrée vide, elle disparaît. Le client suivant commence sans note. Pendant la vente hors ligne, une vente ne garde aucune note.

<!-- anchor: user.money.till.keys -->
#### Touches rapides

Chaque article vendu au comptoir est une touche, dans la couleur que lui donne son groupe d'articles. Quand les articles ont une catégorie de caisse, des puces au-dessus des touches montrent une catégorie à la fois ; **Tous** montre toutes les touches. Un lecteur tape dans **Scanner un code** : un code scanné enregistre son article comme une touche, et le scanner de nouveau en ajoute un. Un code qui ne désigne rien, ou un article qui n'est pas une touche, est refusé en mots. Sur un téléphone ou une tablette, le bouton de la caméra à côté du champ (**Scanner avec la caméra**) lit les codes de la même façon et reste ouvert pour le suivant ; ce que la caisse fait de chaque code est dit sous la caméra. Si la caméra ne démarre pas, autorisez l'accès à la caméra pour DesKilo dans les réglages de l'appareil. Une caisse dont les touches sont disposées montre les touches que sa disposition place ; les pastilles apparaissent sur une caisse sans disposition. Sur un téléphone, une commande dont la place est trop petite, comme **Pavé numérique** ou **Calculatrice**, est une seule touche : touchez-la et elle s'ouvre en grand.

**Quand il n'y a encore rien à vendre.** Une caisse sans article en vente affiche **Rien à vendre pour l’instant**, et une catégorie sans article le dit à sa place. **Choisir les articles** ouvre la liste des articles gérés en stock qui ont un prix : une coche met un article en vente à la caisse, l'enlever le retire de la vente, et rien ne change que vous n'ayez coché ou décoché vous-même. Après **Enregistrer**, les touches sont aussitôt sur la caisse et la vente commencée reste. **Nouvel article** crée un article et revient à la caisse. Un article avec des tailles ou des couleurs ne se vend pas à la caisse, mais avec une facture. La disposition de la caisse reste la même : un article qui n'y a pas de touche se trouve sous **Tous les articles**. Pour choisir les articles, il faut le droit de gérer le stock ; sans lui, la caisse dit à qui s'adresser.

<!-- anchor: user.money.till.weighed -->
#### Articles pesés

Un article vendu au poids demande son **Poids en** kg (dans l'unité de l'article) quand on touche sa touche : tapez le poids exact de la balance, par exemple 0,350. Aucun poids, ou un poids de 0, est refusé avec *Pesez d'abord cet article.* Peser de nouveau le même article ajoute exactement ce poids à sa ligne.

Pour le vendre **Au prix**, touchez ce choix et tapez le **Montant demandé**, par exemple 5,00 de fromage : la caisse affiche le poids exact qu'il donne au prix de l'article et enregistre ce poids, et la ligne garde *5,00 demandé*. Quand aucun poids ne fait exactement le montant, la caisse indique le montant que fait le poids. Un montant de 0 est refusé sous son champ.

<!-- anchor: user.money.till.pay -->
#### Encaisser en espèces

**Encaisser en espèces** demande les **Espèces remises** ; les billets proposés sont calculés à partir de la devise, et **Compte juste** prend le total. Un montant inférieur au total est refusé avant tout envoi. La caisse indique ensuite la monnaie à rendre, et **Client suivant** ouvre un panier vide. Quand le paiement par carte est configuré, **Encaisser par carte** règle le même panier par carte. Sur un téléphone, le total, sa taxe et les deux touches restent visibles en bas, quel que soit le défilement ; seule une disposition qui tient entière à l'écran les garde à leur place.

<!-- anchor: user.money.till.invoice -->
### Payer une facture

**Public:** Administrateur·rice · Propriétaire

Un client paie à la caisse une facture déjà émise. Ce n'est pas une nouvelle vente : la facture est réglée de ce qui est payé.

**Étapes**

1. Dans **Caisse**, touchez **Payer une facture**.
2. Choisissez la **Facture** : la caisse liste celles encore dues, du client de la vente s'il est nommé.
3. Saisissez le **Montant** payé, au plus ce qui reste dû, et choisissez **Payé par**.
4. Touchez **Encaisser** : la caisse indique le ticket et ce qui reste dû.

**Bon à savoir**

- Un paiement est un ticket à part et n'ajoute pas de chiffre d'affaires : la clôture du jour le compte dans le tiroir, pas dans les ventes.
- Chaque paiement partiel a son propre ticket ; la facture est payée quand ils atteignent ce qui était dû.
- Un paiement en espèces est confirmé aussitôt ; un paiement autrement attend sa validation, comme tout paiement.
- En France le paiement est journalisé comme paiement, hors des totaux des ventes. En Allemagne, sous l'obligation de caisse enregistreuse, la TSE le signe d'abord comme encaissement d'une créance, avec le montant par moyen de paiement et sans ventilation de TVA (la TVA figurait sur la facture) ; son ticket porte les valeurs de la TSE et le code QR, ou la panne. Un paiement annulé est signé et journalisé de la même façon, sur un ticket à part qui cite le paiement et montre le montant en négatif.
- Pour défaire un paiement, ouvrez son ticket dans **Tickets de caisse** et touchez **Annuler ce paiement** : ses moyens de paiement sont rendus depuis le tiroir de la caisse ouverte et le montant est de nouveau dû sur la facture. Le paiement le plus récent d'une facture s'annule en premier ; rien n'est supprimé des comptes.

<!-- anchor: user.money.till-printer -->
### Imprimer le ticket et ouvrir le tiroir

**Public:** Administrateur·rice · Propriétaire

Vous vendez au comptoir avec une imprimante de tickets sur votre réseau (80 ou 58 mm, ESC/POS), peut-être avec un tiroir-caisse branché dessus.

Activez **Imprimante de tickets** (il faut les sessions de caisse). L'appareil de chaque caisse règle sa propre imprimante : après une vente, appuyez sur **Configurer l'imprimante de tickets**, ou ouvrez **Imprimante de tickets**, puis saisissez l'adresse de l'imprimante sur votre réseau (Adresse de l'imprimante) et son port (9100 sauf indication contraire de l'imprimante), la largeur du papier, la page de codes, si un tiroir-caisse y est relié et si une vente s'imprime d'elle-même, après demande ou seulement à la demande. **Impression d'essai** imprime une page de test.

Après une vente en espèces, le tiroir s'ouvre. **Imprimer le ticket** imprime le ticket ; **Imprimer une copie** l'imprime de nouveau marqué **DUPLICATA 1**, **DUPLICATA 2**, etc. : un duplicata est compté et ne prend jamais un nouveau numéro de ticket. La touche **Ouvrir le tiroir** d'une disposition de caisse ouvre le tiroir hors vente. Quand l'imprimante est injoignable, la caisse affiche **Ticket non imprimé — la vente est terminée. Imprimez à nouveau, ou affichez le ticket pour le partager.** : la vente est terminée dans tous les cas, et le ticket peut être affiché et partagé. Dans un navigateur rien ne s'imprime : l'impression demande l'application.

Dans un navigateur, la caisse n'a pas d'imprimante à elle : **Imprimer le ticket** ouvre la fenêtre d'impression du navigateur avec le ticket sur une page de la largeur du rouleau de la caisse (80 ou 58 mm, d'après **Imprimante de tickets**), et **Imprimer une copie** l'imprime de nouveau marqué comme copie, comptée de la même façon. Un ticket ouvert plus tard, et le rapport de journée, offrent la même chose. Le tiroir ne s'ouvre pas depuis un navigateur.

Testé à ce jour : les octets par rapport aux fichiers de référence et un récepteur local. Aucun modèle d'imprimante n'a encore été essayé.

<!-- anchor: user.money.till-drawer -->
### Ouvrir la caisse, compter et fermer

**Public:** Administrateur·rice · Propriétaire

Vous tenez un tiroir-caisse et voulez savoir que l'argent qu'il contient est juste en fin de journée.

Ouvrez **Caisses et tiroirs** dans le menu des ventes (il demande la fonction sessions de caisse et le droit d'émettre des factures ou de voir les finances). Chaque caisse de l'entreprise est listée avec son état. Une personne qui gère les sites ajoute une caisse avec **Ajouter une caisse** et peut la renommer ou la désactiver. Dans la fiche d'une caisse, **Billets et pièces de ce tiroir** fixe ceux avec lesquels elle est comptée ; un tiroir sans pièces de 1 et 2 centimes, par exemple, ne les liste jamais. Un comptage qui nomme un billet ou une pièce que la caisse ne porte pas est refusé.

Une nouvelle caisse se règle dans la même fiche qu’une caisse existante : son **Site**, **Ticket après une vente**, ce qui ouvre son tiroir et **Billets et pièces de ce tiroir**. La caisse entière est enregistrée d’un coup : quand une partie est refusée, la fiche dit laquelle et rien de la caisse ne change. Un tiroir garde au moins un billet ou une pièce.

**Ticket après une vente**, dans la fiche d'une caisse, fixe ce que la caisse fait du ticket une fois la vente faite : **L'imprimer** l'imprime de lui-même sur l'imprimante de tickets de la caisse, **L'ouvrir pour le partager** l'ouvre pour être partagé, **Rien de lui-même** le laisse au caissier. **Selon l'imprimante de tickets de cet appareil** s'en remet au réglage **Imprimante de tickets** de l'appareil. Quel que soit le choix, le caissier peut toujours imprimer ou montrer le ticket.

**Le tiroir s'ouvre par**, dans la fiche d'une caisse, désigne ce qui ouvre le tiroir de la caisse, un seul choix par caisse pour qu'une imprimante et un terminal n'ouvrent jamais le même tiroir : **L'imprimante de tickets** l'ouvre après une vente en espèces, **Le terminal de caisse** le laisse au terminal de la caisse et aucune imprimante ne l'ouvre, **Rien : il s'ouvre à la main** ne l'ouvre par rien. **Selon l'imprimante de cet appareil** le laisse au réglage **Imprimante de tickets** de l'appareil, comme avant. L'imprimante et le terminal ne sont proposés que si l'entreprise les utilise. La touche **Ouvrir le tiroir** le dit quand le tiroir de la caisse n'est pas celui de son imprimante.

**Console du terminal**, sur la même page, montre ce qu'un terminal de caisse enregistre en ce moment : la vente ouverte la plus récente de l'entreprise, ligne par ligne, avec le prix, la taxe et le total que Deskilo lui donne. Elle ne fait que montrer la vente ; rien n'y est vendu ni payé. Sans vente ouverte sur un terminal, elle le dit.

<!-- anchor: user.money.till-drawer.open -->
#### Ouvrir la caisse

Appuyez sur **Ouvrir la caisse**, saisissez le **Fond de caisse** (ou, si votre entreprise compte par coupure, le nombre de chaque billet et de chaque pièce que la caisse liste ; une devise dont l'application ne connaît pas les billets se compte en saisissant la valeur de chacun) et confirmez. Une caisse n'a qu'une session ouverte à la fois, et avec les sessions de caisse la caisse ne vend que sur une session ouverte : sans session ouverte, elle propose **Ouvrir la caisse** au lieu de vendre.

**Entrée ou sortie d'espèces** enregistre l'argent mis dans le tiroir ou retiré, avec un **Motif** choisi dans la liste de votre entreprise : seuls les motifs utilisés pour ce sens sont proposés, par leur nom. Une sortie au-delà de la limite de l'entreprise est enregistrée par une personne qui peut enregistrer des paiements sortants.

<!-- anchor: user.money.till-drawer.count -->
#### Compter et fermer

**Compter et fermer** demande les **Espèces comptées dans le tiroir** et ce qui est **Déposé à la banque**. Quand l'entreprise compte à l'aveugle, les espèces attendues ne s'affichent pas avant le comptage ; une personne qui peut voir les finances les voit, ainsi que l'écart pendant la saisie.

<!-- anchor: user.money.till-drawer.difference -->
#### Écart de comptage

Un comptage qui diffère des espèces attendues ne se ferme qu'avec son motif, que la caisse demande : un des motifs de l'entreprise pour un **Écart de comptage**. Après la fermeture, la caisse indique ce qui était attendu, ce qui a été compté et l'écart. Les paiements par carte sans réponse sont listés à part et jamais comptés comme espèces. Un comptage fermé ne change jamais : l'argent retrouvé plus tard s'enregistre par **Entrée ou sortie d'espèces** dans la session suivante de la caisse.

**Une deuxième personne pour un écart.** Sous **Deuxième personne pour un écart de caisse** dans les réglages, l'entreprise choisit **Jamais**, **Toujours** ou **Au-dessus de la limite**, avec le montant dans **Limite d’écart de caisse sans deuxième personne** ; le trop compte comme le manque. Une clôture qui en demande une est refusée, et rien n'en est gardé, jusqu'à ce qu'une autre personne qui peut voir les finances saisisse son code PIN ; le comptage et son motif restent tels que vous les avez saisis. La clôture et le rapport du jour nomment ensuite qui a approuvé, ou indiquent que la décision a été prise seul parce que personne d'autre ne le pouvait. L'argent retiré à la main avec **Entrée ou sortie d'espèces** a sa propre limite, **Plus grand retrait sans autorisation** : au-delà, seule une personne qui peut enregistrer des paiements sortants l'enregistre.

**Ventes pas encore envoyées**. Les espèces que cet appareil a vendues hors ligne dans la session et pas encore envoyées ne sont pas dans les espèces attendues. La fermeture dit combien de ventes et combien d'espèces attendent sur cet appareil, et qu'un écart qu'elles expliquent est cet argent ; **Les envoyer maintenant** les envoie et relit les espèces attendues. Tant qu'elles attendent, seul un responsable ferme, avec **Clôturer quand même : les ventes restent sur cet appareil pour un responsable**. La fermeture ne parle que de cet appareil : un autre appareil de la session garde ses propres ventes et les envoie lui-même.

**Motifs d'espèces**. Les motifs se gèrent dans **Données de base** › **Motifs d'espèces**, où une personne qui peut configurer les caisses les modifie. Chaque entreprise a **Monnaie**, **Dépense**, **Erreur de comptage** et **Autre**, nommés par l'application dans chaque langue. **Ajouter un motif** en crée un à vous avec son **Nom** (tel que vous le tapez) et ce pour quoi il est **Utilisé pour** : **Entrée**, **Sortie** ou un **Écart de comptage**. Un motif **Archivé** n'est plus proposé ; les mouvements enregistrés avec lui le gardent. Les motifs qu'une entreprise tapait en une liste sont devenus ses motifs une fois, ses propres mots tels qu'elle les avait tapés. Fonction **Motifs d'espèces** désactivée, la caisse propose les motifs tels quels, et aucun n'est modifié. Un motif peut aussi servir à un **Prix modifié** ou à un **Écart de comptage de stock** : **Geste commercial** et **Abîmé** viennent pour un prix modifié, et **Erreur de comptage** et **Autre** servent aussi au comptage de stock. Avec **Motifs de comptage de stock** activé, un comptage qui diffère en nomme un dans **Motif** à côté de ses mots.

<!-- anchor: user.money.till-drawer.day-close -->
#### Clôture de la journée

**Clôture de la journée.** Une personne qui peut voir les finances ouvre **Clôture de la journée** depuis le tiroir-caisse et appuie sur **Clôturer la journée** quand chaque caisse est fermée (une caisse encore ouverte est nommée et refuse la clôture). Les sessions fermées du jour forment un rapport numéroté : chaque session avec l'attendu, le compté, l'écart et son motif, les encaissements par moyen de paiement et par taux de taxe, les espèces entrées et sorties, les remboursements et la plage des numéros de tickets. **Journées clôturées** liste les rapports déjà faits ; une journée clôturée ne change jamais. C'est le registre propre de l'entreprise ; le contenu légal qu'un pays demande à une clôture de journée vient avec son propre module.

**Enregistrer en A4 pour la comptabilité** enregistre le rapport en PDF sur une feuille A4, sur tout appareil et quel que soit le papier de la caisse. Dans la Démo, le samedi du comptoir est déjà clôturé : ouvert avec 150,00, vingt ventes (dix-neuf en espèces, une par carte dont la réponse s'était perdue et a été relue dans le journal du terminal ; deux avec du café pesé sur la balance, une avec une remise qu'un responsable a approuvée), 12,40 de lait d'avoine payés depuis le tiroir pour sa facture, et 952,14 comptés pour 952,64 attendus, les 0,50 manquants fermés avec **Coin dropped**.

<!-- anchor: user.money.till-drawer.tse -->
#### TSE (Allemagne)

En Allemagne, une vente en caisse est définitive dès qu'une TSE (dispositif technique de sécurité) la signe. Avec **TSE à la caisse (Allemagne)** activée, une entreprise allemande connecte sa TSE cloud de fiskaly SIGN DE : le tiroir-caisse propose **Module de signature** à qui gère les sites, et seul le propriétaire la connecte. Le propriétaire saisit l'**ID de la TSS** que fiskaly affiche pour la TSS, choisit **Test** ou **Production**, et saisit une fois la **Clé d'API**, le **Secret d'API** et le **PIN admin de la TSS** : ils restent sur le serveur et ne sont plus jamais affichés. À la réouverture, chacun indique qu'il est défini ; laissé vide, il garde celui qui l'est. Une autre personne qui gère les sites voit si la TSE est connectée, combien de caisses signent et combien de pannes de la TSE sont ouvertes, et apprend que seul le propriétaire la connecte.

Chaque vente d'une caisse allemande a alors une transaction TSE dès sa première ligne : le premier article mis dans le panier la démarre, chaque modification du panier met à jour la même transaction, et le paiement la termine et signe la vente. Une fois le paiement demandé, le panier attend la réponse de la TSE : pour le modifier, le paiement de la vente est d'abord annulé, et une vente signée est finalisée telle qu'elle a été signée. Une vente abandonnée avant son paiement (panier vidé, ou laissé pour le client suivant) voit sa transaction annulée auprès de la TSE, et une vente encore ouverte à la clôture de la session de caisse est annulée à ce moment ; ce qui n'a pas pu atteindre la TSE y est annulé dès qu'elle répond de nouveau. Si la caisse n'a pas encore atteint la TSE, elle la sollicite une fois de plus avant de refuser la vente, jamais en boucle. Le ticket imprime la transaction TSE, son début et sa fin, le compteur de signatures, la signature, le numéro de série de la TSE et celui de la caisse, et le code QR de la TSE. Quand la TSE est injoignable, la vente reste définitive, la panne est enregistrée, et le ticket imprime **Panne de la TSE : ce ticket n'est pas signé par la TSE**. Une correction d'une vente allemande (un retour ou l'annulation de ses lignes) est signée de la même façon, comme sa propre transaction avec les montants qu'elle crédite, négatifs, et son ticket les imprime ; la TSE injoignable, elle est définitive avec sa panne. L'argent rendu pour une correction et les espèces entrées dans le tiroir ou sorties de celui-ci sont signés aussi, chacun comme sa propre transaction ; la TSE injoignable, ils sont enregistrés avec la panne. Dans la Démo, la caisse de la maison de Leipzig est allemande : une tasse signée par la TSE puis reprise, le retour signé lui aussi, et une seconde vendue pendant que la TSE était injoignable.

**Mise en service.** Une caisse ne vend qu'une fois mise en service là où elle se trouve. La disponibilité de la caisse (le bouton liste de contrôle de la caisse) indique, sous **Mise en service**, ce que demande le pays : en France sous l'obligation de caisse le **Certificat ou attestation de la version de l'app** et l'**Identifiant d'installation de la caisse** ; en Allemagne la **Certification de la TSE** de la TSS connectée, l'**Enregistrement de la caisse comme client chez le fournisseur TSE** pour chaque caisse, et une TSE connectée en production (une TSS de test ne met rien en service). Le propriétaire enregistre chacune avec **Enregistrer une preuve** : sa référence, la version de l'app qu'elle couvre le cas échéant, et éventuellement sa date de fin de validité. Une preuve enregistrée pour une autre version, un autre site ou une autre TSS, ou échue, ne compte plus. Sans elle, le propriétaire peut **Accorder une exemption** avec son **Motif** et le jour où elle **Expire le**, tous deux obligatoires ; la disponibilité indique alors **Exemptée jusqu'au** ce jour, et ensuite la caisse n'est plus mise en service. La mise en service est vérifiée à nouveau à l'ouverture d'une caisse et avant que chaque vente soit numérotée. Un caissier voit l'état et ses dates ; les preuves, le motif de l'exemption et la raison d'une panne sont montrés au propriétaire et à qui gère les sites. En Allemagne, une caisse dont la TSE ne répond pas continue de vendre, chaque ticket imprimant l'échec de la TSE et le début de la panne ; une fois la panne plus ancienne que ne le permet **La caisse continue sans sa TSE pendant** (un réglage du comptoir, 48 heures par défaut : une valeur du produit, pas un seuil légal, à faire confirmer par un conseiller fiscal), les nouvelles ventes sont refusées jusqu'à ce que la TSE réponde ou que le propriétaire choisisse **Rouvrir les ventes** avec un **Motif**, ce qui rouvre les ventes pour une période de plus. Par défaut, la mise en service ne fait qu'avertir : une caisse non mise en service continue d'ouvrir et de vendre sous un avis disant ce qui manque, chaque session et ticket l'enregistre, et le délai de panne ne fait qu'avertir lui aussi. Le propriétaire passe **Mise en service des caisses** à **Imposer** avec **Changer le mode de mise en service**, accepté seulement une fois les preuves ou une exemption en place ; les refus ci-dessus s'appliquent alors.

La disponibilité indique aussi combien d'articles peuvent être vendus. Elle ne dit la caisse prête que si les règles du pays sont respectées et qu'au moins un article peut être vendu ; un article gratuit compte aussi. S'il n'y en a aucun, elle affiche **Aucun article ne peut encore être vendu** et propose **Choisir les articles**.

<!-- anchor: user.money.till-drawer.dsfinvk -->
#### Export fiscal et fiche de déclaration (Allemagne)

Avec **TSE à la caisse (Allemagne)** activé, qui peut exporter les données (le propriétaire et la comptabilité) trouve **Export fiscal** sur la page des caisses. Choisissez la période **Du** et **Au**, joignez l'export de votre fournisseur de TSE avec **Joindre l'export du fournisseur de la TSE** si vous l'avez téléchargé, et appuyez sur **Exporter** : l'application écrit les données de caisse au format de l'administration fiscale (DSFinV-K) dans un fichier à enregistrer, avec les données de base, chaque ticket avec ses lignes, paiements et valeurs de la TSE, les entrées et sorties d'espèces, les remboursements et les clôtures journalières. Chaque enregistrement est écrit dans la version DSFinV-K du jour où il a été enregistré : 2.4 jusqu'au 31 décembre 2028, 3.0 ensuite ; une période qui traverse ce jour donne un dossier par version. L'export du fournisseur est joint sans modification. Chaque export est consigné avec son auteur, la période et son empreinte ; la même période exportée à nouveau donne les mêmes octets, et l'application le dit. Une période dont une session de caisse est encore ouverte est refusée : **Fermez d'abord chaque caisse**.

**Fiche de déclaration** montre ce que l'entreprise déclare à l'administration fiscale pour chaque caisse et chaque TSE (§ 146a(4) AO) : la caisse, le numéro de série et le type de la TSE, et quand chacune a été mise en service et retirée, d'après ce que l'application a gardé. La déclaration se fait par vous via ELSTER ; l'application ne transmet rien, copiez le résumé avec **Copier**. La documentation de procédure de la caisse, en allemand, se trouve dans les documents du dépôt (docs/domain/de-verfahrensdokumentation-kasse.md).

<!-- anchor: user.money.till-journal -->
### Tenir le journal de caisse (France)

**Public:** Administrateur·rice · Propriétaire

Une entreprise française soumise à la caisse sécurisée garde chaque enregistrement de caisse inaltérable, chaîné et clôturé par période (art. 286 I 3° bis CGI).

Activez **Journal de caisse (France)** dans les fonctions ; il n'est proposé qu'en France, avec les sessions de caisse. Dès lors, chaque vente, correction, réimpression (marquée duplicata avec son numéro), ouverture ou fermeture de caisse, entrée d'espèces, modification d'une caisse ou d'un paramètre de caisse et clôture du jour est écrite une fois dans le journal. Chaque écriture est chaînée à la précédente et signée avec la clé de l'entreprise, et personne ne peut la modifier ni la supprimer, pas même le propriétaire. Les totaux perpétuels de chaque caisse ne font que croître. Tant qu'une entreprise française déclare une obligation de caisse enregistreuse, sa caisse ne vend, ne compte et ne clôture qu'avec le journal activé ; sans lui, la caisse indique où l'activer.

Une personne qui peut voir les finances ouvre **Journal de caisse** depuis le tiroir-caisse. Le premier bouton clôture le mois dernier, le second l'année dernière : une période se clôture une seule fois, après sa fin, et seulement quand toutes ses écritures sont signées (les signatures arrivent en une ou deux minutes). Chaque période clôturée est listée ; **Enregistrer l'archive** la garde comme un fichier que l'entreprise conserve. **Vérifier une archive** relit une archive conservée et dit si chaque écriture est encore chaînée à la précédente et si chaque signature est valide avec la clé publique de l'entreprise : une écriture supprimée, modifiée ou déplacée est détectée.

Un mois se clôture une fois chacune de ses sessions de caisse fermée et comprise dans une clôture journalière, et un exercice une fois chacun de ses mois clôturé. L'exercice court sur douze mois à partir du **Mois de début de l'exercice** (un paramètre de la caisse, janvier par défaut) et porte le nom de l'année où il commence ; un exercice qui en chevauche un déjà clôturé est refusé. Une clôture fige ce que contient sa période, caisse par caisse : une écriture faite après la fin de la période et avant sa clôture (une clôture journalière plus tardive, un paramètre modifié) entre dans l'archive comme preuve seulement, pour que la chaîne atteigne la clôture, et ne compte jamais dans les totaux de la période. L'archive contient toutes les clés publiques que l'entreprise a utilisées et une notice en français pour la vérifier sans l'application. **Vérifier une archive** dit alors, à part, si elle fait preuve fiscale : la clôture est signée, chaque écriture est signée par une clé que l'entreprise publie, et les écritures et les totaux sont exactement ceux que déclare la clôture. Un paiement de facture à la caisse est journalisé comme un paiement : chaîné et signé comme toute écriture, jamais compté comme une vente.

Voici ce que couvre le journal : les conditions techniques d'une caisse inaltérable. Ce n'est pas une certification : aucun certificat (NF 525 ou équivalent) n'existe pour ce logiciel, et l'état de préparation de la caisse le dit. Dans la démo, l'entreprise de référence clôture le mois dernier de son comptoir et vérifie l'archive.

<!-- anchor: user.money.till-categories -->
### Regrouper les touches de la caisse en catégories

**Public:** Administrateur·rice · Propriétaire

Vous vendez beaucoup d'articles au comptoir et voulez que la caisse les présente sous quelques puces — café, frais, cadeaux — dans l'ordre que vous choisissez.

La caisse regroupe ses touches sous des puces, une par **Catégorie de caisse**, dans l'ordre de la liste de votre entreprise ; **Tous** montre toutes les touches. Un groupe choisit sa catégorie dans sa fiche (**Catégorie en caisse**), et un article sans catégorie propre montre celle de son groupe. Seule une catégorie de la liste peut être choisie, jamais un mot tapé : deux orthographes du même mot font toujours une seule puce.

Activez **Catégories de caisse** (cela demande les sessions de caisse) et ouvrez **Données de base** › **Catégories de caisse**, où une personne qui peut configurer les caisses les modifie. **Ajouter une catégorie** en crée une avec son **Nom** ; une autre catégorie active du même nom est refusée. Les flèches montent ou descendent une catégorie : c'est l'ordre des puces en caisse. Une catégorie **Archivée** n'est plus proposée ; les groupes et les articles qui la portent la gardent, et sa puce reste tant qu'une touche la porte. Les catégories qu'une entreprise tapait sur ses groupes et ses articles sont devenues sa liste une fois : les orthographes qui ne diffèrent que par les majuscules ou les espaces ont formé une seule catégorie, nommée comme elle était le plus souvent écrite. Fonction désactivée, la caisse et la fiche du groupe utilisent la liste telle quelle, et aucune n'est modifiée.

<!-- anchor: user.money.till-layout -->
### Disposer votre caisse

**Public:** Administrateur·rice · Propriétaire

Vous vendez au comptoir et voulez une caisse adaptée à votre façon de vendre : de grandes touches pour le pain pesé, des pages par catégorie pour un bar, un champ de scan d'abord pour une quincaillerie.

Activez **Dispositions de caisse** (il faut les sessions de caisse). Dans **Caisses et tiroirs**, une personne qui peut disposer les caisses (par défaut les propriétaires et les administrateurs) appuie sur le bouton de disposition d'une caisse. Une caisse sans disposition part d'un modèle : **Commerce**, **Boulangerie et produits pesés**, **Café et bar**, **Accueil de studio** ou **Quincaillerie et catalogue**.

La disposition a une grille pour chaque largeur où la caisse est utilisée : **Largeur téléphone**, **Largeur tablette** et **Largeur bureau**. **Ajouter un élément** place une touche article, une touche de fonction (comme **Encaisser en espèces** ou **Client suivant**), un pavé numérique, une calculatrice, le panier, le total et la monnaie ou un autre outil à la première place libre où il tient. Touchez un élément pour le sélectionner ; les boutons sous la grille le déplacent et l'élargissent, le rétrécissent, l'allongent ou le raccourcissent d'un pas à la fois. Un pas qui sortirait de la grille, chevaucherait un autre élément ou rendrait un outil trop petit n'est pas proposé.

Le bouton d'orientation à côté des tailles passe de la grille en **Paysage** à la grille en **Portrait** : le téléphone et la tablette se disposent dans les deux sens, le bureau seulement en largeur. Une taille pas encore disposée dans l'autre sens part de sa grille habituelle, tournée, et est gardée dès que vous la modifiez ; d'ici là, une caisse tenue ainsi montre la grille habituelle, comme avant. Une caisse tenue en hauteur ou en largeur montre la grille correspondante quand la page en a une.

**Enregistrer** garde un brouillon ; **Publier sur la caisse** en fait la disposition de la caisse. Une disposition publiée pendant une vente ne change pas cette vente : dès que le panier est vide, la caisse propose **Charger la nouvelle disposition** et affiche la nouvelle disposition quand vous appuyez dessus. Si quelqu'un d'autre a modifié la disposition depuis que vous l'avez ouverte, l'enregistrement est refusé avec **Quelqu'un a modifié cette disposition ; rechargez-la.** Une disposition que le serveur ne peut pas accepter est refusée avec son premier problème. Une caisse sans disposition publiée garde les touches qu'elle génère à partir de vos articles. Une disposition sans touche d'article ni de catégorie ne vend rien : la caisse et son boîtier gardent les touches qu'ils font de vos articles, et l'éditeur le dit avant que vous la publiiez.

Un terminal de caisse affiche au plus 6 pages d'une disposition, et 24 touches par page. Dans l'éditeur d'une caisse qui a un terminal, une disposition plus grande le dit : le terminal garde la disposition qu'il avait jusqu'à ce que celle publiée tienne.

À la caisse, les touches agissent comme vous les avez placées. Le **pavé numérique** saisit une quantité avec le séparateur décimal de votre langue (1,5) ; la touche d'article suivante vend cette quantité, et un article pesé la prend comme poids au lieu de la demander. **Quantité ×** place plutôt la quantité saisie sur la dernière ligne. La **calculatrice** compte exactement, et **Sur la ligne choisie** fait de son résultat la quantité de cette ligne : celle que vous avez touchée dans le panier, sinon la dernière. Pour un membre qui a le droit de modifier un prix, **Prendre comme prix** propose le résultat comme prix de la ligne et en demande la raison. Le pavé saisit dans le champ qui a le focus (un code-barres dans le champ de lecture), et un poids, un prix ou l'espèces remises reprennent le même pavé dans leur fenêtre. Une **touche de catégorie** ouvre la page qu'elle nomme.

**Copier sur une autre caisse** enregistre la disposition comme brouillon d'une autre caisse, à publier là-bas. **Revenir aux touches générées** supprime, après confirmation, la disposition et le brouillon de cette caisse : la caisse utilise de nouveau les touches qu'elle crée à partir de vos articles. Dans la démo, le **Bakery counter** montre le modèle Boulangerie avec son pavé et sa calculatrice.

**Changer un prix** modifie le prix de la dernière ligne : saisissez le nouveau prix (ou d'abord sur le pavé) et un **Motif**, que le ticket conserve à côté du prix de l'article. Il faut le droit **Modifier un prix à la caisse** (propriétaires et administrateurs par défaut) ; sans lui, la caisse le dit et la ligne reste au prix de l'article. **Remise sur une ligne** retire un pourcentage du prix de l'article de la dernière ligne, au plus **Remise maximale à la caisse** (0 par défaut, soit aucune remise à la caisse) ; une remise plus forte est refusée en nommant la limite. Une ligne prend une remise ou un prix modifié, pas les deux. Une vente que la caisse envoie après avoir vendu hors ligne garde son prix, dans la tolérance de prix hors ligne. Les motifs de votre entreprise utilisés pour un prix modifié sont proposés au-dessus du motif : touchez-en un et son nom devient les mots, que vous pouvez encore changer ; le ticket garde les deux.

Une remise au-delà de **Remise maximale à la caisse** demande quelqu'un qui détient le droit **Accorder une remise au-delà de la limite à la caisse** (titulaires et administrateurs par défaut). Un caissier qui le détient accorde la remise ; un autre touche **Demander à un responsable** sous le refus, choisit quelqu'un qui le détient, et cette personne tape son code PIN. La remise vaut alors pour cette vente, cet article et au plus ce pourcentage, et la ligne nomme qui l'a approuvée. Un code PIN erroné est refusé et la ligne garde son prix ; après trop de codes erronés, les approbations de cette personne attendent, comme un badge ; une vente qui a changé entre-temps est redemandée.

**Réimprimer le dernier ticket** affiche de nouveau le ticket de la dernière vente, marqué **DUPLICATA 1**, **DUPLICATA 2**, etc. Un duplicata ne prend jamais un nouveau numéro de ticket, et chaque duplicata imprimé est compté.

**Retour de consigne** reprend la consigne du dernier article enregistré (les bouteilles d'un pack d'eau, par exemple) : saisissez d'abord le nombre sur le pavé, sinon une seule est reprise. La consigne est déduite de la vente et figure comme **Consigne reprise** sur le ticket ; elle revient en stock quand la vente est faite. Il faut le droit **Modifier un prix à la caisse**, ce n'est pas possible hors ligne, une consigne suivie par lot ou étiquette n'est pas reprise à la caisse, et une vente dont le total ne serait pas supérieur à zéro n'est pas faite (remboursez alors les consignes depuis le tiroir).

<!-- anchor: user.money.till-layout.canvas -->
#### La grille

Chaque élément est placé sur la grille de la largeur choisie au-dessus. Faites un appui long sur un élément puis faites-le glisser ailleurs (avec une souris, appuyez et faites glisser) : un contour montre où il arrive, en rouge là où il ne peut pas aller, et il revient à sa place si vous le lâchez là. La poignée au coin de l'élément sélectionné l'agrandit ou le réduit. Les boutons sous la grille font la même chose pas à pas, et au clavier les flèches déplacent l'élément sélectionné et Maj avec une flèche le redimensionne. Un élément ne sort jamais de la grille, ne recouvre jamais un autre élément et ne devient jamais plus petit que ce que son outil demande.

<!-- anchor: user.money.till-layout.catalogue -->
#### Les éléments à ajouter

**Ajouter un élément** liste tout ce qu'une caisse peut afficher : touches d'article, touches de catégorie, touches de fonction, pavé numérique, calculatrice, champ de scan, panier, total et monnaie, billets suggérés, et client et note. Une touche d'article demande l'article qu'elle vend ; une touche de fonction demande la fonction qu'elle lance.

À la caisse, ces éléments suivent la vente. **Total et monnaie** affiche le total à payer, puis la monnaie à rendre une fois la vente payée en espèces. Le panier affiche le nombre de lignes de la vente et leur montant ; les lignes se modifient dans le panier à côté des touches. **Billets suggérés** propose les billets qu'un client peut tendre : touchez-en un et la vente est payée en espèces avec ce billet, et la caisse indique la monnaie. Le champ de scan prend la place de son élément ; une disposition sans lui garde le champ de scan au-dessus des touches.

**Abonnements du studio** montre une touche par carte, cours d'essai ou séance à l'unité que l'entreprise vend en caisse, lorsque la fonction **Cartes de séances** est activée. Un produit n'apparaît qu'une fois qu'il indique l'article sous lequel il est **Vendu en caisse comme** (Données de base › Cartes et abonnements). Une touche l'ajoute comme un article ; choisissez d'abord le client, car la carte lui revient une fois la vente payée.

<!-- anchor: user.money.till-layout.preview -->
#### Aperçu

L'aperçu montre la page à la largeur choisie telle que la caisse la dispose, aux proportions de la caisse, et ne réagit à aucun toucher. Sur un grand écran il est à côté de la grille ; sur un téléphone, **Afficher l'aperçu** l'ouvre sous la grille.

<!-- anchor: user.money.till-offline -->
### Quand la caisse est hors ligne

**Public:** Administrateur·rice · Propriétaire

Vous vendez au comptoir et la connexion est perdue : vous voulez continuer à vendre et être sûr que rien ne se perd ni ne se compte deux fois.

Activez **Vendre hors ligne, en espèces seulement** (elle suppose la fonction des sessions de caisse). Quand un appel au serveur reste sans réponse, la caisse indique **Hors ligne — espèces uniquement. Les ventes sont conservées sur cet appareil et envoyées au retour de la connexion.** et continue à vendre en espèces uniquement, aux prix qu'elle avait lors de sa dernière connexion ; un article dont l'appareil n'a pas le prix n'est pas vendu. Chaque vente est conservée sur l'appareil sous le numéro suivant de sa session de caisse ; le reçu porte **Enregistrée hors ligne** avec ce numéro et **Non signé. Il est envoyé au serveur au retour de la connexion.** : il n'a pas de numéro de reçu tant que le serveur ne l'a pas reçu.

La caisse cherche d'elle-même sa connexion, et **Chercher la connexion maintenant** le fait aussitôt. Quand la connexion revient, les ventes sont envoyées dans l'ordre, chacune sous le numéro avec lequel elle a été faite : une vente déjà reçue n'est donc jamais comptée deux fois. La caisse indique alors combien ont été enregistrées et, pour chaque vente refusée par le serveur, pourquoi (par exemple le prix a changé au-delà de ce qui est permis, ou l'article n'est plus vendu) ; les espèces d'une vente refusée restent dans le comptage du tiroir. Si la session a été fermée entre-temps, la caisse dit : « La session a été fermée : ces ventes restent sur l'appareil pour un responsable. » Les ventes restent sur l'appareil jusqu'à ce qu'un responsable les ait traitées.

Trois réglages de l'entreprise bornent ce qui est accepté : **La caisse peut vendre sans connexion pendant**, **Ventes sans connexion par session de caisse, au plus** et **Le prix d'une vente sans connexion peut différer de**. Si les données hors ligne de l'appareil sont illisibles, rien ne se vend hors ligne, et la caisse dit pourquoi. Des données écrites par une version plus récente de l'application attendent sa mise à jour : rien n'est supprimé. Si le stockage de l'appareil n'a pas répondu, **Relire** essaie à nouveau. Des données lisibles mais incohérentes sont réparées par un responsable avec **Réparer les données hors ligne** : chaque vente identifiable est gardée une fois et envoyée, et deux ventes différentes sous un même numéro sont retenues. Des données illisibles sont supprimées par un responsable avec **Supprimer les données hors ligne**, après un avertissement : leurs ventes ne sont pas envoyées. Avant une réparation ou une suppression, les données sont mises de côté sur l'appareil telles quelles, avec qui a décidé ; sans place pour cette copie, rien n'est supprimé. Seul qui peut configurer les caisses répare ou supprime ; un caissier apprend qu'un responsable décide.

**Où les ventes sont gardées, et ce qui a été testé.** Garder une vente, rouvrir l'application, deux fenêtres ouvertes et la réparation ont été essayés sur le stockage que l'application utilise vraiment :

| Appareil | Gardé dans | Testé |
| --- | --- | --- |
| Chrome | le stockage du navigateur, chiffré | automatiquement, à chaque modification de l'application |
| Edge sur un Mac | le stockage du navigateur, chiffré | à la main |
| Safari et Firefox | le stockage du navigateur, chiffré | pas encore |
| L'application sur Android, iPhone et iPad | le trousseau de clés de l'appareil | pas encore |
| L'application sur un ordinateur Mac, Windows ou Linux | le trousseau de clés de l'appareil | pas encore |

Là où le tableau dit « pas encore », les mêmes règles s'appliquent, mais essayez une fois avec une petite vente avant de vous y fier.

<!-- anchor: user.money.till.receipts -->
### Tickets et réponses de carte à la caisse

**Public:** Administrateur·rice · Propriétaire

Vous encaissez par carte au comptoir, ou une vente doit être corrigée après coup, et vous voulez voir ce que la caisse a fait et ce qui attend encore.

**Encaisser par carte** demande le total au terminal ; la réponse du terminal décide de la vente : **Acceptée** la conclut, **Refusée** laisse le panier à payer autrement, et **Pas de réponse** laisse la vente sous **En attente d'une réponse de carte** dans les **Tickets de caisse** (ouverts par **Tickets** depuis la caisse), où la carte n'est jamais redemandée. Qui peut voir les finances enregistre ce que le terminal a affiché, et la vente est conclue une seule fois.

Les **Tickets de caisse** listent ce que la caisse a fait. **Corriger cette vente** émet une correction comme un nouveau ticket qui cite l'original, pour la quantité de chaque ligne indiquée (au plus ce qu'il reste à la ligne) avec un **Motif**. **Rembourser** rend le montant d'une correction (au plus ce qu'elle crédite) et les articles repris sont enregistrés contre elle ; rien n'est jamais rendu deux fois.

**Une deuxième personne pour un remboursement.** Votre entreprise peut demander que quelqu'un d'autre approuve l'argent rendu : sous **Deuxième personne pour un remboursement** dans les réglages, c'est **Jamais** (tant que personne ne choisit autre chose), **Toujours** ou **Au-dessus de la limite**, avec le montant dans **Limite de remboursement sans deuxième personne**. Compte tout ce qui a été rendu pour la même vente, toutes corrections comprises, et pour le paiement d'une facture repris, tout ce qui a été rendu à la caisse pour cette facture. La caisse ouvre alors l'approbation : choisissez qui approuve, et cette personne saisit son code PIN sur cet appareil. Le remboursement se poursuit aussitôt. **Annuler** laisse le remboursement ouvert avec tout ce que vous avez saisi. Seules les personnes qui peuvent enregistrer des paiements sortants sont proposées, et jamais vous-même ; après plusieurs codes PIN erronés, leurs approbations sont bloquées un moment. Si personne d'autre ne peut approuver, vous poursuivez seul, et le journal d'activité et la piste d'audit l'indiquent. Une caisse sans connexion ne rend pas d'argent : le remboursement attend qu'elle soit de nouveau en ligne.

<!-- anchor: user.money.till-tags -->
### Les pièces étiquetées en caisse

**Public:** Administrateur·rice · Propriétaire

Vous vendez des marchandises qui portent une étiquette, une par pièce ou une par lot, et voulez que la caisse les enregistre par leur étiquette et les reprenne de la même façon.

- **Une pièce par son étiquette.** En caisse, l'étiquette d'une pièce enregistre cette pièce : une ligne de son article, qui la nomme. Une deuxième pièce du même article rejoint la ligne. La même étiquette lue deux fois est refusée, car une pièce se vend une fois. Une fois la vente payée, la pièce sort du stock comme vendue. Une pièce qui n'est pas en stock, ou qu'une autre caisse a vendue avant, est refusée et la caisse le dit.
- **Un lot par son étiquette.** Avec *Étiquettes en caisse* activé (Paramètres → Fonctionnalités, sous les sessions de caisse), l'étiquette d'un lot enregistre un article de ce lot ; chaque nouvelle lecture en ajoute un à la même ligne.
- **Le NFC du téléphone.** Avec *Étiquettes en caisse* activé, et là où l'entreprise utilise les étiquettes, le lecteur NFC du téléphone se trouve à côté du champ de scan. Une étiquette lue va là où va un code scanné.
- **Reprendre une pièce.** Après une correction, **Reprendre** liste les étiquettes des pièces que la ligne a vendues. Cochez les pièces revenues : il en revient autant que vous en cochez, et chaque pièce revient une fois. Une pièce jamais vendue, ou déjà revenue, est refusée avec son étiquette. Une pièce revenue puis vendue à nouveau appartient à la nouvelle vente.
- Vendre et reprendre une pièce par son étiquette fonctionne que *Étiquettes en caisse* soit activé ou non : un article suivi pièce par pièce ne se vend pas autrement.

<!-- anchor: user.money.stock.rfid -->
### Puces RFID : une par lot ou une par pièce

**Public:** Administrateur·rice · Propriétaire

Vous décidez si une puce sur un article désigne un lot ou une pièce, et ce que compte une lecture en masse.

Avec la fonction *Puces* activée, un article a un **mode de puce**, posé sur son groupe et gardé par l'article tant qu'il n'a pas de valeur propre. Ouvrez les réglages de groupe d'un article (**Changer de groupe** sur sa page dans **Stock → Articles**) et lisez **Étiquette sur cet article** : elle dit d'où vient la valeur (*De Boissons depuis le 3 déc.* ou *Valeur propre*), laisse donner à l'article une valeur propre, et **Reprendre la valeur du groupe** la rend.

- **Pas de puce.** L'article ne porte pas de puce.
- **Une puce par lot.** Une puce désigne un lot ou un colis : une caisse, un seau, un carton. La lire compte un lot, jamais une pièce.
- **Une puce par pièce.** Une puce désigne une pièce, ce qui demande que l'article soit suivi pièce par pièce. Sous **Puces** de l'article, **Pièces étiquetées une à une (n)** liste chaque pièce avec sa puce.

- Une lecture en masse ne compte des pièces que pour les articles à une puce par pièce. Pour un article à une puce par lot, elle compte des lots et montre la quantité enregistrée du lot à côté du compte, jamais comme un chiffre compté.
- Le mode d'un article qui a déjà des puces ne change pas tant que ses puces ne sont pas retirées ou que son stock n'est pas nul ; le changement d'un groupe saute alors l'article et le liste comme conservé. Une puce sur un emplacement désigne toujours un seul emplacement.
- Un code de puce est une étiquette UHF (EPC ; un SGTIN-96 est lu par le serveur comme GTIN et numéro de série) ou une puce NFC, enregistré en hexadécimal majuscule et unique dans l'entreprise entre articles, pièces et emplacements. Lier et retirer demandent le droit de gérer le stock ; lire demande celui de le voir.

<!-- anchor: user.money.stock.units -->
### Unités de manutention

**Public:** Administrateur·rice · Propriétaire

Vous voulez que les marchandises voyagent dans la palette ou le carton où elles sont arrivées, ou dans des boîtes à vous, et savoir quand même où est chaque lot et chaque pièce.

Avec la fonction *Unités de manutention* activée, ouvrez **Stock → Paramétrage → Unités de manutention**. Une unité a un code à vous (et l'étiquette du fournisseur quand elle est arrivée sur une palette étiquetée), un genre (palette, carton, caisse, boîte), un emplacement et un contenu : des articles avec leur lot, leur quantité et leurs pièces. La liste montre les unités ouvertes, à un emplacement ou partout.

- **Créer une unité.** Appuyez sur *Créer une unité* : son code, son genre, son emplacement et son contenu. Une unité ne réclame que du stock **en vrac** à cet emplacement (ce que l'emplacement détient moins ce que d'autres unités y détiennent déjà) ; en demander plus est refusé et dit combien est en vrac.
- **Déplacer.** *Déplacer* emmène tout le contenu vers un autre emplacement en une seule demande : chaque lot et chaque pièce garde sa trace. Si quelqu'un a déplacé ou défait l'unité depuis votre lecture, le déplacement est refusé et vous relisez.
- **Défaire.** *Défaire* laisse le contenu où il est, en vrac, et l'unité n'est plus ouverte.
- **Reconditionner en boîtes.** *Reconditionner en boîtes* sort une quantité d'une unité et la met dans des boîtes à vous (un nombre de boîtes, une quantité dans chacune). Ce qui entre est exactement ce qui est sorti : le total du stock ne change jamais, et un lot suivi à travers le reconditionnement se retrouve des deux côtés. Un reconditionnement se fait en un emplacement ; déplacez ensuite les nouvelles boîtes.

- Un stock emballé dans une unité ne peut pas être sorti en vrac : le serveur refuse et nomme l'unité. Déplacez ou défaites d'abord l'unité.
- Le suivi d'un article se choisit par article (ou s'hérite de son groupe) : non suivi, par lot (avec date limite là où elle est posée) ou par pièce (une puce par pièce).

<!-- anchor: user.money.stock.expiry -->
### Le rapport de péremption

**Public:** Administrateur·rice · Propriétaire

Vous voulez savoir, à une date choisie, ce qui est périmé en stock et ce qui est sur le point de l'être, et l'imprimer.

Avec la fonction *Rapport de péremption* activée, ouvrez **Stock → Rapports → Rapport de péremption**. Il liste chaque lot en stock, et chaque pièce d'un article suivi pièce par pièce, **périmé** à la date de référence (sa date limite est antérieure) ou qui **périme** à partir de cette date, une ligne chacun avec l'article, le lot, l'emplacement, la quantité dans son unité et l'écart de sa date à la date de référence (*il y a 6 j*, *aujourd'hui*, *dans 9 j*). La liste est triée par date puis par emplacement ; un lot dont il ne reste rien n'y figure pas, et une pièce montre sa puce.

- **Date de référence.** Aujourd'hui dans le calendrier de l'entreprise, jusqu'à ce que vous choisissiez un autre jour.
- **Ce qu'il faut lister.** *Périmé*, *Bientôt périmé* ou *Périmé et bientôt périmé*.
- **Horizon.** Combien de jours après la date comptent comme « bientôt périmé ». Vide, le réglage de l'entreprise s'applique (30 jours sauf changement).
- **Emplacement et groupe d'articles.** Ne garder que ce qu'un emplacement contient, ou les articles d'un groupe (sous-groupes compris).

- **Imprimer le rapport** ouvre le moteur de rapports : aperçu rapide, enregistrer ou partager. Le rapport est le document `stock_expiry` : sa mise en page se modifie comme celle de tout rapport dans le concepteur de rapports, qui liste aussi ses mots et ses champs de données.
- Une liste de plus de 2 000 lignes est coupée et le dit : restreignez la date, l'emplacement ou le groupe. Pouvoir voir le stock suffit pour le consulter et l'imprimer.

<!-- anchor: user.money.stock.bulkread -->
### Lecture de nombreuses étiquettes

**Public:** Membre

Avec les fonctions *Étiquettes* et *Lecture d'étiquettes* activées, une tâche de comptage propose **Lire de nombreuses étiquettes**. Dirigez un lecteur UHF (il tape comme un clavier) vers l'étagère : chaque étiquette est gardée une fois, même lue souvent, jusqu'au nombre maximal d'étiquettes d'une lecture (**500** sauf autre valeur fixée par votre administrateur). La feuille montre, pendant la lecture, combien de pièces de chaque article ont été trouvées ; les étiquettes inconnues, les pièces qui ne sont pas en stock et les étiquettes qui ne désignent aucune pièce sont listées à part.

- Appuyez sur **Arrêter la lecture** pour figer le total, puis sur **Remplir le comptage**. Rien ne change avant, et une nouvelle tentative ne répond qu'une fois.
- Une ligne d'un article suivi à la pièce est comptée par les pièces de son article lues à son emplacement ; les autres lignes restent ouvertes. La première lecture d'une ligne est définitive : l'étiquette d'une ligne déjà comptée est écartée.
- Qui ne peut que compter voit ce qui a été lu, jamais ce qui était attendu. Qui gère le stock voit aussi quelles pièces attendues n'ont pas été lues.
- Le comptage attend ensuite son approbation comme tout comptage ; aucun solde ne bouge.
<!-- anchor: user.money.stock.whereis -->
### Où est-ce

**Public:** Membre

Ouvrez une ligne du **Stock** pour voir **Où est-ce** pour cet article (ou ce lot) : tous les emplacements qui le tiennent, avec la quantité, la variante et le lot. Les marchandises chargées pour un autre site disent de quel emplacement à quel emplacement. Ce qui est parti chez un client ou en perte, ou revenu, est montré à part avec le mouvement qui l'a déplacé : chaque emplacement extérieur dit combien y est sorti ou en est entré. Les pièces d'un article suivi à la pièce sont listées avec leur emplacement, leur état et leurs étiquettes.

- **Maintenant** est ce que le stock tient à cet instant ; **À une date…** montre ce qu'il tenait à la fin de ce jour, rejoué depuis les mouvements. Regarder ne change rien.
- La quantité en haut est ce qui est sur place : les emplacements de l'entreprise s'y additionnent. Les marchandises chargées pour un autre site comptent à part, en route, et une seule fois.
- À un jour passé, les marchandises en route sont montrées en une seule quantité, sans les transferts qui les portent ; les pièces le sont, depuis le jour où elles sont suivies (une pièce faite avant n'a pas d'historique avant).
- Touchez un emplacement qui tient un lot pour voir **Tous les mouvements** de ce lot, de la livraison par laquelle il est arrivé jusqu'à sa sortie ; le bouton chronologie d'une pièce montre **Tous les mouvements de cette pièce**. Un document que vous ne pouvez pas voir est nommé par son type, jamais omis.
- **Retrouver un code de traçabilité** (le bouton code en haut du **Stock**) prend un code de lot tel que reçu, le code de l'étiquette d'un lot ou l'étiquette d'une pièce, saisi ou scanné. Il liste les lots et les pièces qui le portent et les ventes qui les ont pris. Touchez un lot ou une pièce pour tous ses mouvements ; touchez une vente pour voir ce que cette ligne de ticket a pris : chaque lot avec sa quantité, chaque pièce par son étiquette. Un ticket que vous ne pouvez pas voir est nommé par son type et ne s'ouvre pas. Si rien n'est trouvé, c'est dit ; une recherche refusée ou en échec le dit et peut être relancée.

<!-- anchor: user.money.stock.value -->
### Valeur du stock et origine des marchandises

**Public:** Administrateur·rice · Propriétaire

Vous voulez voir ce que vaut le stock en main, et d’où vient une livraison et si elle a été payée.

Ouvrez **Stock → Rapports → Valeur du stock** (il faut le droit de gérer les achats ou de lire les finances). La page montre le **coût connu** de ce qui est en stock, à une date, avec le moment du calcul et le nombre de mouvements. C’est une *valeur opérationnelle* : les mouvements enregistrés au coût enregistré de chaque lot. Ce n’est pas un solde comptabilisé du stock et elle n’indique aucun coût des marchandises.

Les marchandises au coût **inconnu** (un lot reçu sans coût, ou sans lot) sont listées par quantité et ne sont **pas** dans le total ; la page indique *Incomplet* tant qu’il en existe, et un coût connu de zéro est une ligne valorisée, pas un coût inconnu. Un mouvement enregistré plus tard avec une date antérieure change un calcul ultérieur, jamais les faits enregistrés avant.

Ouvrez un mouvement (**Stock → Mouvements**) et lisez **D’où cela vient** : la réception, la commande, les factures fournisseur liées à cette commande, ce que doit chacune et les paiements et annulations qui la règlent. Seul ce qui est enregistré est montré ; rien n’est rapproché par un nom, une date ou un montant. Une partie que vous ne pouvez pas voir indique *ne vous est pas montré* (ce n’est pas la même chose que impayé) ; une partie sans rien d’enregistré indique *non lié* ; une liste tronquée le dit. Lier une facture ne change jamais le coût de la marchandise. L’ouvrir ne change rien.

<!-- anchor: user.money.stock.reversals -->
### Retours, corrections et comptages

**Public:** Administrateur·rice · Propriétaire

Vous voulez reprendre des marchandises, annuler un mouvement ou corriger un chiffre faux sur l’étagère, sans réécrire l’historique.

Ouvrez un mouvement dans **Stock → Mouvements**. Là où la fonction *Retours et corrections* est activée et où votre rôle peut déplacer du stock, la page dit combien de ce mouvement peut encore être annulé et propose : **Retour du client** (pour une vente), **Retour au fournisseur** (pour une livraison) ou **Corriger ce mouvement** (pour les autres). Le formulaire montre ce qui a bougé et ce qui reste avant de confirmer. Un retour au fournisseur part du lieu où se trouvent les marchandises ; celles qui reviennent d’un client rentrent au lieu que vous choisissez. Une correction est un mouvement inverse, et une correction peut elle-même être corrigée.

Si les marchandises sont parties avec une livraison d'une commande qui accepte encore des livraisons, un retour du client demande aussi **Que deviennent ces marchandises ?** Avec **Elles sont livrées de nouveau**, la quantité est de nouveau ouverte sur la commande ; avec **L'affaire est close**, non. Le mouvement liste chaque retour et dit quelles marchandises sont livrées de nouveau. Le même formulaire s'ouvre depuis la commande : voir [Commandes clients](#commandes-clients).

**Comptages.** Là où la fonction *Comptages de stock* est activée, **Stock → Comptages de stock** liste ce qui a été compté face à ce que le registre contenait. **Compter** enregistre un article à un endroit et ne déplace rien : le comptage attend quelqu’un qui peut approuver les ajustements, et l’indique. L’approbation applique exactement l’écart, et seulement si le stock n’a pas bougé depuis le comptage ; sinon elle dit qu’il faut recompter. Celui qui a compté n’approuve pas son propre comptage tant qu’un autre peut le faire ; le propriétaire d’une entreprise d’une seule personne fait les deux.

**Bon à savoir**

- Un retour ou une correction ne dépasse jamais ce que permet le mouvement qu’il annule, quel que soit le nombre d’envois.
- Aucun paiement, remboursement ni avoir n’est fait : si de l’argent est en jeu, corrigez-le dans la facture ou le paiement du fournisseur.
- Renvoyer le même formulaire après une réponse perdue ne l’enregistre qu’une fois.

<!-- anchor: user.money.stock.cycle -->
### Inventaires tournants

**Public:** Administrateur·rice · Propriétaire

Vous voulez contrôler des parties du stock selon un calendrier, boutique ouverte, sans inventaire complet.

Ouvrez **Stock → Inventaires tournants** (les fonctions *Inventaires du stock* et *Inventaires tournants* doivent être actives). La page a jusqu’à trois onglets.

- **À compter** liste les tâches. Toute personne qui a le droit de compter (ou qui gère le stock) ouvre une tâche et la compte **à l’aveugle** : chaque ligne dit quoi compter et où, jamais ce que le stock enregistré attend, pour que le chiffre n’influence pas le comptage. Scannez ou saisissez un code-barres pour trouver la ligne, puis **Compter** et saisissez ce que vous avez trouvé, ou **Passer** avec une raison. Qui ne peut que compter apprend que la ligne est comptée, rien de plus ; qui gère le stock apprend l’écart. La tâche est terminée quand chaque ligne est comptée ou passée.
- **Plans** (pour qui gère le stock) disent quoi compter et quand : *Emplacements* (avec tout ce qu’ils contiennent), *Articles* ou *Forte valeur* (marchandises valant au moins un seuil, le vôtre ou celui de l’entreprise), une fois ou tous les n jours à partir d’un jour d’échéance. Quand un plan est dû, il crée une tâche listant ses lignes ; le même jour n’en crée jamais deux.
- **Historique** dit, pour chaque article à chaque emplacement, quand il a été compté pour la dernière fois et combien de comptages étaient exacts.

Une ligne comptée est un comptage des *Inventaires du stock* : il attend quelqu’un qui peut approuver les ajustements, et seul un comptage approuvé change un solde, en appliquant exactement son écart et seulement si le stock n’a pas bougé depuis. Une tâche encore ouverte après les jours de retard de l’entreprise déclenche un avis dans la boîte de réception, qui ouvre cette page ; il s’éteint quand la tâche est terminée.

<!-- anchor: user.money.amounts -->
### Comment les montants sont affichés

**Public:** Tout le monde

Vous voulez lire un chiffre sans vous demander ce qu'il inclut.

**Bon à savoir**

- Les montants utilisent la devise de votre espace et votre format de nombres. Une facture garde la devise dans laquelle elle a été émise.
- Sur le relevé, les charges portent un signe moins, les paiements et les crédits un signe plus. Un solde en rouge est une somme que vous devez.
- Quand un prix inclut la TVA, il le dit, par exemple « TVA 20 % incluse ». Le PDF de la facture détaille la TVA qu'elle contient.
- Si votre espace ne facture pas la TVA, aucune TVA n'est affichée.
- Les jours sont affichés en jours entiers et en demi-journées.

**Voir aussi:** [Lire votre relevé](#lire-votre-relevé) · [Vos factures](#vos-factures)

<!-- anchor: user.money.finances -->
### Vos finances dans tous vos espaces

**Public:** Membre

Vous appartenez à plusieurs espaces et vous voulez toutes vos factures, vos paiements et vos rappels au même endroit.

<p><img src="images/user-money-finances.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Mes finances](https://fdittgen-png.github.io/deskilo/#/me/data?view=finances) dans Moi : elles se trouvent sur la page **Mes données**, qui s'ouvre depuis votre photo. Depuis les finances d'un espace, la carte **Vos finances dans tous vos espaces** y mène aussi.
2. Choisissez **À payer**, **Payées**, **Paiements** ou **Rappels**.
3. Si vous appartenez à plusieurs entreprises, touchez-en une sur la même ligne pour ne voir que ses documents. La période et le type de document se trouvent au-dessus, au bout de la ligne.
4. Touchez une facture pour l'ouvrir dans son entreprise. **Payer** sert à la régler en ligne ; dans son menu à trois points, **J’ai payé** signale que vous l'avez payée autrement. Sur un téléphone, **Payer** se trouve aussi dans ce menu.

**Bon à savoir**

- **À payer** met en premier ce qui est en retard, puis ce qui reste à payer. « Rien à payer — vous êtes à jour » s'affiche quand vous ne devez rien.
- **Votre avoir** y vient en dernier : les avoirs qu'une entreprise doit encore vous rembourser, chacun avec ce qu'il en reste, et leur somme au-dessus de la liste. Un avoir qui a seulement réduit une facture que vous n'aviez pas payée se trouve sous **Payées** et indique **Déduit de la facture**.
- **Rappels** liste les rappels que vous avez reçus, avec leur niveau.
- L'historique complet, l'usage et les autres serveurs sont accessibles depuis le même écran.
- Une facture encore à payer affiche **Référence à indiquer** : la référence imprimée sur la facture, fixée à son émission. Copiez-la avec le bouton de copie et indiquez-la dans votre virement, pour que l'entreprise retrouve votre paiement sur son relevé. Une facture plus ancienne, ou venant d'un serveur qui ne la donne pas, n'en affiche aucune.
- Quand vous choisissez **J'ai payé**, la confirmation demande le **Jour du virement** : aujourd'hui, dans le fuseau horaire de l'entreprise, sauf si vous le changez. Un jour à venir est refusé.

**Voir aussi:** [Vos factures](#vos-factures)

<!-- anchor: user.money.finances.billed -->
### Factures qu'une entreprise a établies à votre nom en tant que client

**Public:** Membre

Une entreprise qui vous facture peut vous remettre un code, pour que vous lisiez ses factures depuis votre propre compte, sans la rejoindre.

**Étapes**

1. Ouvrez [Mes finances](https://fdittgen-png.github.io/deskilo/#/me/data?view=finances), touchez les trois points en haut et choisissez **Utiliser un code de facturation**.
2. Saisissez le code et choisissez **Vérifier le code**. Vous voyez quelle entreprise vous invite et à quel nom ses factures sont établies.
3. Choisissez **Accepter**. Les factures apparaissent sous **Facturé en tant que client**.

**Bon à savoir**

- Les factures sont listées par entreprise et par débiteur : une personne qui achète pour elle-même et pour une entreprise a deux listes, et deux débiteurs d'une même entreprise ne sont jamais additionnés. Les montants de devises différentes ne le sont pas non plus.
- Ces factures ne sont pas comptées avec ce que vous devez en tant que membre, et ne figurent ni dans vos listes de membre ni dans vos exports.
- Un code inutilisable (erroné, expiré, retiré ou déjà pris par un autre compte) reçoit toujours la même réponse : demandez-en un nouveau à l'entreprise.
- Accepter ne fait pas de vous un membre de l'entreprise. L'entreprise peut mettre fin à l'accès, et vous aussi ; rien n'est effacé à la fin.
- Si vous avez payé, choisissez **Déclarer comme payé** à côté du débiteur et confirmez : les factures ouvertes sont déclarées payées pour ce débiteur, et l'entreprise confirme le paiement. Si l'entreprise refuse, la raison s'affiche et rien n'est enregistré ; si la réponse se perd, déclarez à nouveau.
- Pour payer en ligne, choisissez **Payer** à côté du débiteur et confirmez : le paiement s'ouvre pour ce débiteur au montant que ses factures ouvertes doivent encore, chez le prestataire de paiement de l'entreprise. Si l'entreprise ne prend pas de paiements en ligne, cela vous est dit ; un paiement interrompu peut être repris depuis les mêmes factures.

**Voir aussi:** [Vos finances dans tous vos espaces](#vos-finances-dans-tous-vos-espaces)

<!-- anchor: user.money.finances.standalone -->
### Payer des factures sans mois

**Public:** Membre

Une entreprise vous a émis des factures qui n'appartiennent à aucun mois. Réglez chacune avec son propre bouton **Payer**, ou plusieurs ensemble.

**Étapes**

1. Ouvrez [Mes finances](https://fdittgen-png.github.io/deskilo/#/me/data?view=finances) et cochez les factures sans mois que vous voulez payer ensemble. Elles relèvent d'une seule entreprise et d'une seule devise.
2. La page indique combien vous en avez cochées et leur total : à côté de la liste sur un grand écran, en dessous sur un téléphone. Choisissez **Payer** pour payer en ligne, ou **J’ai payé** si vous avez déjà payé autrement.
3. La confirmation liste les factures et un seul total. Confirmez : un paiement en ligne s'ouvre, ou une seule déclaration est envoyée.

**Bon à savoir**

- Les factures sans mois et les factures mensuelles ne se règlent jamais ensemble : une fois un type coché, l'autre ne peut plus l'être, et une ligne le dit. Si l'entreprise refuse tout de même un mélange, vous en êtes informé et rien n'est débité.
- Le montant est ce que les factures doivent encore. S'il a changé, actualisez et recommencez.
- Si la réponse s'est perdue en route, choisissez à nouveau **Payer** : c'est le même paiement, retrouvé, jamais un second. Un paiement n'est affiché comme payé qu'une fois reçu par l'entreprise.
- L'argent est comptabilisé le mois où il arrive. Ce qu'une facture ne prend pas reste votre crédit auprès de l'entreprise jusqu'à son affectation.
- Une entreprise dont le service de paiement est trop ancien le dit avant tout envoi.

**Voir aussi:** [Vos finances entre espaces](#vos-finances-dans-tous-vos-espaces)

<!-- anchor: user.money.businesses -->
### Vos entreprises en un coup d'œil

**Public:** Administrateur·rice · Propriétaire

Vous dirigez ou gérez une ou plusieurs entreprises et vous voulez voir, depuis Moi, ce que chacune doit encore recevoir et ce que chacune doit payer.

**Étapes**

1. Ouvrez [Mes finances](https://fdittgen-png.github.io/deskilo/#/me/data?view=finances) dans Moi.
2. Choisissez **Mes entreprises**, à côté de **Rappels**. Ce choix apparaît si vous pouvez lire les finances d'une entreprise. Chaque entreprise a une carte avec un bloc par devise : **À encaisser**, **Déclaré, en attente de confirmation**, **Reçu, pas encore rapproché** et **En attente d'approbation**.
3. Touchez un montant pour voir les factures qui le composent, **Afficher plus** s'il y en a davantage, et touchez une facture pour l'ouvrir dans son entreprise.
4. Sous **À payer**, **Fournisseurs** et **Notes de frais dues aux membres** sont listés à part ; touchez l'un ou l'autre pour voir les obligations qui le composent.

**Bon à savoir**

- Les devises ne sont jamais additionnées, et rien n'est compensé avec ce que l'entreprise doit. Un remboursement dû aux clients (**Remboursements dus aux clients**) est une ligne à part.
- Un montant à payer mis en attente fait partie de ce qui reste, il ne s'y ajoute pas.
- Une entreprise qui n'a pas pu être lue le dit, avec **Réessayer** ; cela ne veut pas dire que rien n'est dû. Une entreprise dont vous ne pouvez pas lire les finances n'apparaît pas.
- Être client d'une entreprise ne donne aucun accès à ses chiffres. Ouvrir une ligne vous amène seulement à l'entreprise : ce que vous pouvez y faire dépend de votre rôle.

**Voir aussi:** [Vos finances dans tous vos espaces](#vos-finances-dans-tous-vos-espaces)

<!-- anchor: user.money.invoicing -->
### La facturation en un coup d'œil

**Public:** Administrateur·rice facturation · Propriétaire

Vous émettez et relancez les factures de tout l'espace et voulez savoir par où commencer.

<p><img src="images/user-money-invoicing--summary.en.b37e2c0fb.jpg" width="280"></p>

*À recevoir*

<details>
<summary>Capture complète (en anglais)</summary>

<p><img src="images/user-money-invoicing.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Étapes**

1. Ouvrez [Facturation](https://fdittgen-png.github.io/deskilo/#/invoices).
2. Lisez **À recevoir** : ce qui est **En retard** et ce qui est **Pas encore échu**.
3. Avancez dans **À faire** : chaque entrée s'ouvre avec **Voir**, jusqu'à ce qu'elle indique **Tout est à jour.**
4. En dessous, lisez les clients et leurs factures ; touchez **Nouvelle** pour une seule facture et **Plus** pour les autres outils.

**Bon à savoir**

- Une facture ne se modifie ni ne se supprime. Une facture fausse est corrigée par une facture de remplacement.
- Toute la routine, de la facturation du mois au rapprochement des paiements et au remboursement des avoirs, est au chapitre 08 : commencez par [L'écran Facturation](#lécran-facturation).

**Voir aussi:** [Facturer le mois](#facturer-le-mois) · [Règles de relance](#règles-de-relance)

<!-- anchor: user.space.overview -->
## Votre espace, configuré par vous (Réglages de l'espace)

Ce chapitre s'adresse aux personnes qui font vivre un espace : propriétaires, copropriétaires et administrateurs à qui ils confient les réglages. Vous y dessinez les étages, décidez qui peut entrer et quand, choisissez les fonctionnalités qui existent, donnez à l'espace son aspect et ses mots, et gardez une copie de tout.

Dans ce chapitre :
- [Dessiner vos étages, vos pièces et vos tables](#éditeur-despace--ajouter-renommer-et-supprimer-des-étages)
- [Inviter des personnes avec l'ID de l'espace](#lid-de-lespace)
- [Dire quand l'espace est ouvert](#jours-douverture)
- [Activer et désactiver des fonctionnalités](#activer-ou-désactiver-des-processus-entiers)
- [Remplir les réglages de l'espace](#pays)
- [Donner à l'espace ses couleurs et ses mots](#vocabulaire)
- [Décider qui peut faire quoi](#la-matrice-des-rôles)
- [Faire tourner une tablette murale et des badges](#mode-borne--une-tablette-murale-pour-le-pointage)
- [Tenir une bibliothèque de documents](#ajouter-un-document-à-la-bibliothèque)
- [Exporter et importer l'espace](#exporter-lespace-xml)

> **Astuce** La plupart des écrans de ce chapitre se trouvent dans le menu, sous **Espace**, **Disponibilité**, **Fonctionnalités** et **Rôles**. Chaque entrée n'apparaît que pour les personnes qui détiennent la permission nécessaire, et certaines seulement quand leur fonctionnalité est activée. Un administrateur ne voit ces écrans que si le propriétaire lui en a donné l'autorisation dans la matrice des rôles.

<!-- anchor: user.space.editor.levels -->
### Éditeur d'espace : ajouter, renommer et supprimer des étages

**Public:** Propriétaire · Administrateur·rice

Vous voulez donner au bâtiment ses étages, dans l'ordre que l'on attend. L'**Éditeur d'espace** liste tous les étages de l'espace.

<p><img src="images/user-space-editor-levels.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez l'[Éditeur d'espace](https://fdittgen-png.github.io/deskilo/#/editor), ou touchez **Modifier l'espace** sur l'écran Réserver.
2. Touchez **Ajouter un étage**, saisissez le nom et touchez **Enregistrer**.
3. Faites glisser la poignée à gauche d'un étage pour changer l'ordre.
4. Touchez les trois points (**Actions de l'étage**) pour **Renommer** ou **Supprimer** un étage.
5. Touchez un étage pour y dessiner.

**Bon à savoir**

- Supprimer un étage supprime tous les bureaux, tables et places qui s'y trouvent. La confirmation indique ce que deviennent les réservations qui les concernent.
- La ligne sous chaque étage indique s'il est **Réservable en entier** ou **Non réservable en entier**.
- Sans aucun étage, l'éditeur affiche **Aucun étage pour l'instant. Ajoutez le premier étage de votre espace.**

**Voir aussi:** [Réserver un étage entier](#laisser-les-membres-réserver-un-étage-entier) · [Dessiner pièces, tables et places](#dessiner-pièces-tables-et-places)

<!-- anchor: user.space.editor.level-booking -->
### Laisser les membres réserver un étage entier

**Public:** Propriétaire · Administrateur·rice

Vous voulez qu'une équipe puisse prendre un étage complet pour une journée.

<p><img src="images/user-space-editor-level-booking.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans l'[Éditeur d'espace](https://fdittgen-png.github.io/deskilo/#/editor), touchez le bouton de couches sur la ligne de l'étage.
2. Activez **Réservable en entier**.
3. Saisissez le **Prix par demi-journée**.
4. Touchez **Enregistrer**.

**Bon à savoir**

- Le bouton de couches est plein quand l'étage est réservable en entier.
- Réserver un étage, un bureau ou une table en entier demande aussi la fonctionnalité **Réservations de table, bureau et niveau**. Chaque membre doit avoir le droit de réserver un niveau ; les administrateurs l'ont automatiquement. Voir [Un interrupteur de fonctionnalité](#un-interrupteur-de-fonctionnalité).

**Voir aussi:** [Propriétés d'un bureau ou d'une table](#nommer-un-bureau-ou-une-table-et-y-mettre-un-prix)

<!-- anchor: user.space.editor.rooms -->
### Dessiner pièces, tables et places

**Public:** Propriétaire · Administrateur·rice

Vous voulez que le plan à l'écran ressemble à l'étage réel. Tout se place dans une pièce : vous dessinez une pièce, y mettez des tables, puis des places sur les tables.

<p><img src="images/user-space-editor-rooms.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez un étage depuis l'[Éditeur d'espace](https://fdittgen-png.github.io/deskilo/#/editor). Un étage vide propose **Dessiner la première pièce**.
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

**Voir aussi:** [Propriétés d'une place](#configurer-une-place) · [Transparence des tables](#transparence-des-tables)

<!-- anchor: user.space.editor.office -->
### Nommer un bureau ou une table et y mettre un prix

**Public:** Propriétaire · Administrateur·rice

Vous voulez qu'une pièce ou une table porte son propre nom et puisse être réservée d'un seul bloc.

<p><img src="images/user-space-editor-office.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Sélectionnez le bureau ou la table sur l'étage et touchez **Propriétés**.
2. Modifiez **Nom du bureau** (ou **Nom de la table**).
3. Activez **Réservable en entier** si l'on peut le réserver au complet, avec tout ce qu'il contient.
4. Saisissez le **Prix par demi-journée** qui apparaît.
5. Touchez **Enregistrer**.

**Bon à savoir**

- Le champ du prix n'apparaît que lorsque l'interrupteur est activé.
- Une pièce réservable en entier ne peut être réservée que si rien de ce qu'elle contient n'est réservé.

**Voir aussi:** [Réserver un étage entier](#laisser-les-membres-réserver-un-étage-entier) · [Propriétés d'une place](#configurer-une-place)

<!-- anchor: user.space.rental -->
### Louer un espace

**Public:** Propriétaire · Administrateur·rice facturation

Vous louez un niveau, un bureau, une table ou une place de votre entreprise à une société qui n’est pas membre, pour un nombre d’heures, de demi-journées, de jours, de semaines, de mois ou d’années, ou pour un temps libre, et voulez le réserver et le facturer en une fois.

**Étapes**

1. Activez **Location d’espaces** (avec **Clients facturés**) sur la page des fonctions.
2. Ouvrez [Espaces et locations](https://fdittgen-png.github.io/deskilo/#/money/space-rental), sous **Ventes et encaissements** ou depuis la carte **Tarifs de location** de la page **Données de base**, et touchez l’espace sous **Espaces et tarifs**. **Ajouter un tarif** pour chaque ligne de sa grille : une **Unité**, la tranche qu’elle couvre (**De**, **À** ; un **À** vide est sans fin), **À l’unité** ou **Au total**, et son **Prix**. Par exemple : jour 1–4 à 120 € l’unité, jour à partir de 5 à 100 € l’unité, semaine à partir de 1 à 450 € l’unité.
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
- Avec **Louer et facturer**, la facture d’une location répétée prend les dates du mois de la première. Les dates suivantes attendent : une fois leur jour venu, le client figure sous **À faire** dans la [Facturation](https://fdittgen-png.github.io/deskilo/#/invoices).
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

<p><img src="images/user-space-editor-seat.fr.b8fa17aa9.jpg" width="280"></p>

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

**Voir aussi:** [Pointage par badge NFC](#pointage-par-badge-nfc)

<!-- anchor: user.workspace.code -->
### L'ID de l'espace

**Public:** Propriétaire · Administrateur·rice

Vous voulez que l'on trouve votre espace et que l'on demande à le rejoindre. L'écran **ID de l'espace et QR** présente l'invitation de membre : un code QR et l'ID qui s'y cache.

<p><img src="images/user-workspace-code.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [ID de l'espace et QR](https://fdittgen-png.github.io/deskilo/#/workspace-code). L'onglet **Invitation membre** s'affiche.
2. Touchez **Copier l'ID** pour le coller où vous voulez, ou **Partager en PNG** pour imprimer ou afficher le code QR.
3. Pour choisir un ID facile à retenir, touchez **Changer l'ID de l'espace**, saisissez 4 à 20 lettres ou chiffres et touchez **Enregistrer**.

**Bon à savoir**

- L'ID est unique dans tout DesKilo. S'il est déjà pris, ou s'il n'a pas 4 à 20 lettres ou chiffres, l'application répond **ID refusé**.
- Toute personne qui scanne le code ou saisit l'ID demande à rejoindre l'espace comme membre. Personne n'entre sans approbation.
- Une fois l'ID changé, l'ancien cesse de fonctionner. Imprimez de nouveau le code QR.
- L'onglet **Invitation administrateur·rice** est réservé aux propriétaires et copropriétaires.

**Voir aussi:** [Invitation administrateur](#inviter-un-administrateur) · [Inviter quelqu'un](#inviter-quelquun-par-message)

<!-- anchor: user.workspace.code.admin -->
### Inviter un administrateur

**Public:** Propriétaire

Vous voulez accueillir une personne qui vous aidera à faire vivre l'espace. L'onglet **Invitation administrateur·rice** vous donne un code valable pour une seule personne.

<p><img src="images/user-workspace-code-admin.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [ID de l'espace et QR](https://fdittgen-png.github.io/deskilo/#/workspace-code) et touchez **Invitation administrateur·rice**.
2. Remettez le code, ou son QR, à la personne concernée.
3. Pour l'administrateur suivant, touchez **Nouveau code administrateur·rice**.

**Bon à savoir**

- Le code admet une seule personne comme administrateur, puis il expire.
- Il n'y a pas d'invitation de propriétaire. Seul un propriétaire peut accorder la propriété, dans **Membres et forfaits**.

**Voir aussi:** [L'ID de l'espace](#lid-de-lespace) · [La matrice des rôles](#la-matrice-des-rôles)

<!-- anchor: user.workspace.code.invite -->
### Inviter quelqu'un par message

**Public:** Propriétaire · Administrateur·rice

Vous voulez envoyer une invitation chaleureuse et toute prête plutôt qu'un simple code.

<p><img src="images/user-workspace-code-invite.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Sur [ID de l'espace et QR](https://fdittgen-png.github.io/deskilo/#/workspace-code), touchez **Inviter quelqu'un**.
2. Remplissez **Prénom (facultatif)**, **Nom (facultatif)** et, si vous le souhaitez, le numéro de téléphone.
3. Sous **Rôles à l'arrivée**, touchez chaque rôle que cette personne doit recevoir en rejoignant l'espace.
4. Choisissez la **Langue du message**.
5. Envoyez-le avec **WhatsApp**, **SMS** ou **Partager…**.

**Bon à savoir**

- Le message explique les étapes : télécharger, créer un compte, rejoindre. Il est écrit dans la langue que vous choisissez, et part de celle définie comme [Langue de l'espace](#langue-de-lespace).
- Chaque message porte son propre code personnel. Vous pouvez écrire votre propre texte sous [Message d'invitation](#message-dinvitation).

**Voir aussi:** [L'ID de l'espace](#lid-de-lespace)

<!-- anchor: user.workspace.availability.open-weekdays -->
### Jours d'ouverture

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que l'espace ne soit ouvert que les jours où vous travaillez. L'écran **Disponibilité** commence par les jours de la semaine.

<p><img src="images/user-workspace-availability--open-weekdays.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Disponibilité](https://fdittgen-png.github.io/deskilo/#/availability).
2. Sous **Jours d'ouverture**, touchez un jour pour l'ouvrir ou le fermer.

**Bon à savoir**

- Au moins un jour de la semaine doit rester ouvert.
- Une réservation qui touche un jour fermé est refusée, et le plan dessine ce jour comme fermé.

**Voir aussi:** [Jours de fermeture](#jours-de-fermeture) · [Granularité](#granularité)

<!-- anchor: user.workspace.availability.granularity -->
### Granularité

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que les réservations suivent un rythme qui convient à votre espace : demi-journées, journées entières, ou à l'heure que l'on veut.

<p><img src="images/user-workspace-availability--granularity.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Disponibilité](https://fdittgen-png.github.io/deskilo/#/availability).
2. Sous **Granularité de réservation**, choisissez la forme d'une réservation.

**Bon à savoir**

- Les choix sont **Plage horaire libre**, **Créneaux de 5 minutes**, **Créneaux de 15 minutes**, **Créneaux de 30 minutes**, **Créneaux d'une heure**, **Demi-journées (matin et après-midi)**, **Journées entières uniquement** et **Heures réelles (de–à exact, demi/journées en raccourcis)**. **Heures réelles** apparaît quand la fonctionnalité **Horaires de travail** est activée.
- Le plan, la feuille de réservation, un code scanné et la borne ne proposent que ce que la granularité permet.

**Voir aussi:** [Horaires de travail](#horaires-de-travail)

<!-- anchor: user.workspace.availability.working-hours -->
### Horaires de travail

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez qu'une matinée, un après-midi et une journée signifient la même chose partout.

<p><img src="images/user-workspace-availability--working-hours.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Disponibilité](https://fdittgen-png.github.io/deskilo/#/availability).
2. Sous **Horaires de travail**, touchez **Début de journée**, **Limite de demi-journée** et **Fin de journée** et réglez chaque heure.
3. Avec la granularité **Heures réelles**, réglez aussi **Heures facturées comme demi-journée** et **Heures facturées comme journée complète**.

**Bon à savoir**

- Les fenêtres de demi-journée et de journée dans les réservations, le pointage et la facturation suivent ces horaires.
- La petite étiquette sous le titre indique si les horaires sont ceux du produit, viennent d'un modèle ou sont les vôtres. **Revenir au modèle** et **Revenir à la valeur par défaut** les rétablissent.
- La journée doit suivre l'ordre : début, puis limite de demi-journée, puis fin.
- Cette section fait partie de la fonctionnalité **Horaires de travail**.

**Voir aussi:** [En dehors des heures d'ouverture](#en-dehors-des-heures-douverture)

<!-- anchor: user.workspace.availability.closure-days -->
### Jours de fermeture

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez fermer l'espace pour un jour férié, une semaine d'août ou le passage du plombier, sans que personne ne puisse réserver.

<p><img src="images/user-workspace-availability--closure-days.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Disponibilité](https://fdittgen-png.github.io/deskilo/#/availability) et allez à **Jours de fermeture**.
2. Touchez **Ajouter un jour de fermeture**, choisissez la date et, si vous le souhaitez, un **Motif (facultatif)**.
3. Pour en retirer un, touchez la corbeille à côté.

**Bon à savoir**

- Une réservation un jour de fermeture est refusée et le motif s'affiche.
- Les jours déjà facturés ne peuvent pas être transformés en jours de fermeture par le générateur de jours fériés.

**Voir aussi:** [Jours fériés](#jours-fériés)

<!-- anchor: user.workspace.availability.public-holidays -->
### Jours fériés

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez créer d'un coup tous les jours fériés d'une année comme jours de fermeture.

**Étapes**

1. Dans [Disponibilité](https://fdittgen-png.github.io/deskilo/#/availability), sous **Jours de fermeture**, touchez **Ajouter les jours fériés**.
2. Utilisez les flèches pour choisir l'année. La feuille liste les dates qui deviendraient des jours de fermeture.
3. Touchez le bouton du bas pour les créer.
4. Vous préférez une liste de données ouvertes ? Touchez **Importer les jours fériés (données ouvertes)**, choisissez la région et confirmez.

**Bon à savoir**

- Rien n'est créé avant votre confirmation, et les jours qui existent déjà sont signalés.
- Les mois déjà facturés sont ignorés.
- Ces entrées apparaissent quand la fonctionnalité **Jours fériés** est activée. **Importer les jours fériés (données ouvertes)** demande aussi la fonctionnalité **Importer les jours fériés**.
- Réimporter la même année et la même région montre d’abord ce que la source open data a changé : jours renommés, jours qu’elle ne liste plus (ils restent jusqu’à ce que vous les retiriez) et dates listées deux fois. Vos propres jours de fermeture ne sont jamais écrasés, et les nouveaux jours ne sont pas cochés : un jour férié où vous restez ouvert le reste. Chaque jour importé indique sa source, son année, sa région et sa dernière confirmation.

**Voir aussi:** [Jours de fermeture](#jours-de-fermeture)

<!-- anchor: user.workspace.availability.policies -->
### Règles de réservation

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez assouplir ou durcir les règles de réservation. Ce que vous réglez ici vaut pour toutes les façons de réserver : l'application, un code scanné et la borne.

<p><img src="images/user-workspace-availability--policies.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Disponibilité](https://fdittgen-png.github.io/deskilo/#/availability) et allez à **Règles de réservation**.
2. Activez ou désactivez les règles voulues.
3. Sous **En dehors des heures d'ouverture** et **Limites de réservation**, réglez le reste.

**Bon à savoir**

- Les deux interrupteurs sont désactivés par défaut.
- Cette section fait partie de la fonctionnalité **Règles de réservation**.
- La ligne **Ce que le plan distingue** en dessous explique les états que les membres voient sur le plan.

**Voir aussi:** [Autoriser les réservations passées](#autoriser-les-réservations-passées) · [Les admins peuvent faire le check-out des membres](#les-administrateurs-peuvent-faire-le-check-out) · [Limites de réservation](#limites-de-réservation)

<!-- anchor: user.workspace.availability.allow-past -->
### Autoriser les réservations passées

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que les membres puissent enregistrer une réservation après coup, pour un espace qui note les présences plus tard.

**Étapes**

1. Dans [Disponibilité](https://fdittgen-png.github.io/deskilo/#/availability), sous **Règles de réservation**, activez **Autoriser les réservations passées**.

**Bon à savoir**

- Désactivé, une réservation déjà terminée un jour antérieur est refusée.
- Réserver un créneau antérieur le même jour est toujours permis.

**Voir aussi:** [Règles de réservation](#règles-de-réservation)

<!-- anchor: user.workspace.availability.admin-checkout -->
### Les administrateurs peuvent faire le check-out

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que l'équipe ferme la salle le soir et termine les pointages que l'on a oublié de clore.

**Étapes**

1. Dans [Disponibilité](https://fdittgen-png.github.io/deskilo/#/availability), sous **Règles de réservation**, activez **Les admins peuvent faire le check-out des membres**.

**Bon à savoir**

- Désactivé, le check-out est strictement personnel.
- Activé, un administrateur peut terminer le pointage en cours d'un membre.

**Voir aussi:** [Règles de réservation](#règles-de-réservation)

<!-- anchor: user.workspace.availability.outside-hours -->
### En dehors des heures d'ouverture

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez dire ce qui se passe quand quelqu'un arrive tôt ou reste tard. Une seule réponse vaut pour toutes les granularités.

<p><img src="images/user-workspace-availability--outside-hours.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans [Disponibilité](https://fdittgen-png.github.io/deskilo/#/availability), trouvez **En dehors des heures d'ouverture**.
2. Choisissez **Désactivé**, **Spontané uniquement**, **Libre** ou **Facturé**.

**Bon à savoir**

- **Désactivé** : rien en dehors des horaires, ni réservation à l'avance, ni arrivée spontanée.
- **Spontané uniquement** : les pointages sans réservation restent possibles, heures supplémentaires du soir comprises, mais réserver à l'avance en dehors des horaires est refusé.
- **Libre** : permis, jamais compté et jamais facturé.
- **Facturé** : permis et compté comme un usage ordinaire, sauf un jour où le membre a déjà une réservation classique.
- Une réservation qui touche les horaires de travail est une réservation ordinaire.

**Voir aussi:** [Horaires de travail](#horaires-de-travail)

<!-- anchor: user.workspace.availability.limits -->
### Limites de réservation

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez dire jusqu'à quand à l'avance on peut réserver, quelle durée minimale et maximale une réservation peut avoir, et combien on peut en détenir en même temps.

<p><img src="images/user-workspace-availability--limits.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans [Disponibilité](https://fdittgen-png.github.io/deskilo/#/availability), trouvez **Réservations simultanées par membre** et utilisez les boutons moins et plus.
2. Sous **Limites de réservation**, réglez **Horizon de réservation**, **Série la plus longue**, **Durée minimale** et **Durée maximale**.

**Bon à savoir**

- **Série la plus longue** est le nombre de jours après sa première réservation pendant lesquels une réservation récurrente peut durer (180 jours sauf si vous le changez). Une fin plus tardive est refusée.
- **Réservations simultanées par membre** est le nombre de réservations qui se chevauchent qu'un membre peut détenir. 1 garde une seule place à la fois.
- Une réservation se termine le jour où elle commence : une journée entière est donc le maximum.
- Le minimum ne peut pas dépasser le maximum, sinon aucune réservation ne serait acceptée. L'écran vous avertit.
- Chaque refus nomme la limite et sa valeur.

**Voir aussi:** [Règles de réservation](#règles-de-réservation)

<!-- anchor: user.features.processes -->
### Activer ou désactiver des processus entiers

**Public:** Propriétaire · Copropriétaire

Vous voulez une vue d'ensemble de ce que l'espace sait faire, et activer d'un coup tout un domaine. L'écran **Fonctionnalités** s'ouvre sur une carte par processus métier.

<p><img src="images/user-features-processes.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Fonctionnalités](https://fdittgen-png.github.io/deskilo/#/features). La vue **Processus** s'affiche.
2. Lisez chaque carte : son état, combien de sous-processus sont actifs et combien de fonctionnalités sont activées.
3. Ouvrez une carte et touchez **Activer** ou **Désactiver** pour le processus entier ou un sous-processus.
4. Lisez l'aperçu, puis confirmez.

**Bon à savoir**

- Une carte est **Active** quand toutes ses fonctionnalités marchent, **Partiel** quand certaines marchent, **Disponible** quand aucune n'est encore activée, et **À examiner** quand une fonctionnalité est activée mais attend un prérequis désactivé.
- Les pastilles **Tous**, **Actif**, **Disponible** et **À examiner** réduisent les cartes, et **Rechercher processus et fonctionnalités** atteint tout.
- L'aperçu liste ce qui est activé, ce qui est **Également nécessaires** venant d'un autre processus et ce qui est déjà activé. Désactiver quelque chose dont d'autres fonctionnalités ont besoin est refusé tant que vous n'avez pas choisi ce qu'elles deviennent.

**Voir aussi:** [Un interrupteur de fonctionnalité](#un-interrupteur-de-fonctionnalité)

<!-- anchor: user.features.switch -->
### Un interrupteur de fonctionnalité

**Public:** Propriétaire · Copropriétaire

Vous voulez activer ou désactiver une seule fonctionnalité.

<p><img src="images/user-features-switches.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Fonctionnalités](https://fdittgen-png.github.io/deskilo/#/features) et touchez **Interrupteurs**.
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

**Voir aussi:** [Activer ou désactiver des processus entiers](#activer-ou-désactiver-des-processus-entiers)

<!-- anchor: user.workspace.settings.business-kind -->
### Quel genre d’activité est-ce ?

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous tenez un studio, un cabinet ou un salon plutôt qu’un espace de coworking, et voulez que l’application s’y adapte. Le guide de mise en place le demande à sa première étape ; vous pouvez le changer ici plus tard.

<p><img src="images/user-workspace-settings--business-kind.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=business), rubrique **Activité**.
2. Touchez **Quel genre d’activité est-ce ?**, choisissez un genre et, si l’activité est plusieurs choses, cochez d’autres genres en dessous (facultatif).
3. Lisez les listes **S’active** et **Se désactive**, décochez ce que vous ne voulez pas, puis touchez **Utiliser cela**. Si l’entreprise donne des cours ou des rendez-vous, la fiche demande aussi [Quelles séances proposez-vous ?](Guide-de-demarrage#quelles-séances-proposez-vous)

**Bon à savoir**

- Chaque genre reçoit ce qu’il faut pour son premier jour : les prestations avec leurs catégories et leurs prix, **Clients facturés**, les factures du mois et **Factures ponctuelles**, **Avoirs sur factures**, **Gestion de la TVA**, **Achats** et **Fournitures via les dépenses**. **Studio**, **Cabinet**, **Salon** et **Entreprise de services** reçoivent aussi le paiement en ligne, les messages et une page publique.
- Avec **Cours et rendez-vous**, les membres réservent les cours de l’emploi du temps ([Cours](#cours)) et, avec **Rendez-vous**, une heure libre ([Rendez-vous](#prendre-rendez-vous)) ; vous pouvez aussi réserver pour un client ([Réserver pour un client](#réserver-pour-un-client)). Avec **Cartes de séances**, vous vendez les cartes, les essais et les séances uniques avec leur facture ([Cartes et abonnements](#cartes-et-abonnements)).
- Un genre sans places désactive tout ce qui concerne les places — sièges, plan, borne, salles. Ce qui reste figure sous **Reste activé**.
- Rien ne change avant **Enregistrer** ; **Annuler** laisse tout tel quel. Choisir un genre plus tard propose à nouveau et ne change jamais rien en silence.
- Une fonction pas encore stable n’est activée que si vous la cochez ; sinon activez-la plus tard dans **Fonctions**.
- Le coworking propose ses places, et désactiver les places ne supprime rien : réactivez-les et le plan et les réservations reviennent.

- **Indépendant** est pour une personne seule qui vend des services à des clients : il garde les lieux désactivés et active la facturation, les clients de facturation, les devis et les achats, jamais un prestataire, des messages ni une page publique.
- **Commerce** est pour une entreprise qui achète, tient en stock et vend des marchandises. Il garde les lieux désactivés et propose le stock (réception, sortie, lots par date, seuils de réapprovisionnement), les prestations comme catalogue, les achats et les commandes. Vous choisissez aussi le **type de commerce** — épicerie, boulangerie, boucherie, fleuriste, supérette, commerce de gros ou autre commerce : il change les mots et les exemples, jamais ce que fait l’application. Si vous vendez au poids, activez **Les marchandises se vendent au poids** dans les réglages du stock : un nouvel article est alors proposé en kilogrammes. La caisse (**Tickets de caisse**, **Sessions de caisse et clôture de journée**) est proposée à chaque commerce et activée en France, en Allemagne, en Espagne et au Royaume-Uni, les pays où l’application a une caisse ; les puces RFID sont offertes, jamais proposées.
- **Association** est pour un club, une association ou une coopérative. Elle garde les lieux désactivés et propose une cotisation par membre, les factures, les achats, les messages, les documents et les événements. Une dépense ou un paiement attend une décision ; qui est seul décide seul.
- Me nomme le type que chacune de vos activités a choisi, à côté de son pays et de sa devise.
- La même rubrique a la ligne **Icône de l’entreprise**, une image ou des lettres qui accompagnent son nom : voir [Icône de l’entreprise](#icône-de-lentreprise).

**Voir aussi:** [Fonctions](#activer-ou-désactiver-des-processus-entiers)

<!-- anchor: user.workspace.settings.country -->
### Pays

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que l'espace sache où il est établi. **Espace** présente la liste de ses rubriques : sur un ordinateur, la liste reste à côté de la rubrique que vous lisez ; sur un téléphone, la liste vient d'abord et une rubrique s'ouvre à sa place.

<p><img src="images/user-workspace-settings--country.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=general), rubrique **Informations générales**.
2. Choisissez le **Pays**.
3. Touchez **Enregistrer** en bas.

**Bon à savoir**

- Le pays propose la devise et le fuseau horaire, et détermine les taux de TVA proposés.
- Dès que l'espace a émis un document ou enregistré de l'argent, le pays ne peut plus être changé : l'enregistrement indique « La devise et le pays sont figés dès que l'espace a émis un document ou enregistré de l'argent. Rien n'a été enregistré. »
- **Enregistrer** écrit tout le formulaire d'un coup. Si quelqu'un a modifié ces réglages entre-temps, rien n'est enregistré et ce que vous avez saisi reste à l'écran.

**Voir aussi:** [Devise et fuseau horaire](#devise-et-fuseau-horaire)

<!-- anchor: user.workspace.settings.currency-timezone -->
### Devise et fuseau horaire

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que les prix et les jours soient comptés comme votre espace les compte.

<p><img src="images/user-workspace-settings--currency-timezone.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Dans [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=general), sous **Informations générales**, choisissez la **Devise**.
2. Recherchez le **Fuseau horaire** et choisissez-le.
3. Touchez **Enregistrer**.

**Bon à savoir**

- La devise est proposée d'après le pays. Vous pouvez la changer tant que l'espace n'a émis aucun document ni enregistré d'argent ; ensuite, elle est figée.
- Le fuseau horaire n'est pas décoratif : un jour ouvré, une limite de demi-journée et un jour de fermeture sont tous comptés dedans, si bien qu'un membre à l'étranger voit la journée de l'espace plutôt que la sienne.

**Voir aussi:** [Pays](#pays)

<!-- anchor: user.workspace.settings.language -->
### Langue de l'espace

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que les invitations et les documents parlent la langue de votre communauté.

<p><img src="images/user-workspace-settings--language.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Dans [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=general), sous **Informations générales**, ouvrez **Langue de l'espace**.
2. Choisissez une langue, ou **Langue de l'app de l'expéditeur**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Les invitations sont écrites par défaut dans cette langue.
- Ce n'est pas la langue de votre propre application. Celle-ci ne change que ce que vous voyez, et se trouve dans vos réglages personnels.

**Voir aussi:** [Message d'invitation](#message-dinvitation)

<!-- anchor: user.workspace.settings.paper -->
### Papier des documents

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que vos factures et vos lettres s'impriment sur le papier qu'utilise votre pays.

<p><img src="images/user-workspace-settings--paper.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Dans [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=general), sous **Informations générales**, ouvrez **Papier des documents**.
2. Gardez le papier usuel de votre pays, ou choisissez-en un autre qu'il permet.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Les États-Unis et le Canada impriment sur Lettre US ; les autres pays sur A4, sauf si vous choisissez Lettre US.
- En Suisse, seul l'A4 est proposé : une facture se termine par une section paiement imprimée sur A4.
- Sur Lettre US, l'adresse s'imprime pour une enveloppe à fenêtre américaine n° 10 (4 1/8 × 9 1/2 po, une fenêtre à gauche) : pliez la lettre en trois, le panneau d'adresse vers l'extérieur, et glissez-la au bas de l'enveloppe. Une fenêtre à gauche et une à droite désignent cette seule fenêtre ; le destinataire a la place de cinq lignes ; une adresse plus longue s'imprime en entier au début du texte, et la fenêtre reste vide.
- Une facture garde le papier de son émission. Changer de papier change les factures émises ensuite.
- Une lettre, une relance, un relevé ou un rapport s'imprime sur le papier choisi au moment où vous l'imprimez.
- Si l'espace passe dans un pays qui n'utilise pas le papier choisi, il suit le papier usuel de ce pays.

**Voir aussi:** [Pays](#pays)

<!-- anchor: user.workspace.settings.master-data -->
### Données de base

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Les données de base sont les listes avec lesquelles votre entreprise est configurée et que ses sélecteurs lisent : les unités, les taux de TVA, les articles, les fournisseurs et le reste. **Données de base** montre chaque sorte en un seul endroit, par groupe. Chaque carte nomme la sorte, dit en une ligne ce qu’elle est et combien d’enregistrements elle contient, et ouvre l’écran qui la modifie.

**Étapes**

1. Dans [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=appearance), ouvrez **Données de base**, ou choisissez **Données de base** sous **Configurer l’espace** dans le menu.
2. Tapez dans **Rechercher** pour ne garder que les cartes dont le nom correspond.
3. Touchez une carte et modifiez ses enregistrements dans l’écran qu’elle ouvre.

**Bon à savoir**

- Vous ne voyez une carte que si vous pouvez ouvrir son écran : sa fonctionnalité est activée et vous détenez son autorisation.
- Un nombre qui ne peut pas être lu le dit, avec **Réessayer** ; il n’est jamais affiché comme 0.

**Voir aussi:** [Importer des données d’un fichier](#importer-des-données-dun-fichier)

<!-- anchor: user.workspace.master-data.measures -->
#### Mesures et taxes

**Unités de mesure** avec leurs conversions, et **Taux de TVA**. Les unités sont toujours là, que la fonctionnalité **Unités de mesure** soit activée ou non.

<!-- anchor: user.workspace.master-data.catalogue -->
#### Catalogue de vente

**Articles**, **Groupes d’articles** et **Services** : ce que l’entreprise stocke et vend.

<!-- anchor: user.workspace.master-data.places -->
#### Emplacements et stock

**Emplacements**, où les marchandises sont rangées, et **Caisses** : les caisses du comptoir, chacune avec la disposition de ses touches, et **Appareils** : les terminaux de caisse, chacun relié par son code QR ou son code (voir [Appareils](#appareils)).

**Salles des séances** : voir [Salles des séances](#salles-des-séances).

<!-- anchor: user.workspace.master-data.partners -->
#### Partenaires

**Fournisseurs**, **Clients facturés** et **Groupes de clients**.

<!-- anchor: user.workspace.master-data.organisation -->
#### Organisation

**Sites** : les adresses de l’entreprise et les niveaux de chacune.

**Intervenants** : voir [Intervenants](#intervenants).

**Séquences de numérotation** : comment chaque journal numérote ses documents (préfixe, date, chiffres, remise à zéro du compteur), quand la fonction **Séquences de numérotation** est active et que vous avez **Gérer les tarifs et règles de facturation**. La carte ouvre [Séquences de numérotation](https://fdittgen-png.github.io/deskilo/#/settings/number-sequences).

**Politiques de conservation** et **Stockages de données**, quand l’entreprise tient ses registres de confidentialité (voir [Registres de confidentialité](#registres-de-confidentialité)).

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

**Voir aussi:** [Intervenants](#intervenants)

<!-- anchor: user.sessions.practitioners -->
### Intervenants

**Public:** Administrateur·rice · Propriétaire

Vous tenez qui donne vos séances, les prestations de chacun et ses horaires.

**Étapes**

1. Ouvrez **Données de base** et touchez **Intervenants**.
2. Touchez **Ajouter un intervenant**, remplissez **Nom affiché** et **Quelques lignes de présentation**, et choisissez les **Prestations assurées**. Si la personne est peut-être déjà ici, le formulaire le dit : [Qui est déjà ici](#qui-est-déjà-ici).
3. Ajoutez ses horaires et ses exceptions (ci-dessous), puis enregistrez.

**Bon à savoir**

- Seules les prestations proposées en séance peuvent être choisies : s'il n'y en a aucune, la fiche le dit.
- La page publique ne montre un intervenant qu'une fois qu'il y a consenti lui-même ; changer le nom ou les lignes redemande son accord.
- Un intervenant n'est jamais supprimé : retirez-le, et rétablissez-le depuis la liste des retirés. Avant cela, la tâche nomme les autres rôles que garde la personne ; voir [Rôles ici](#rôles-ici).
- **Compte** relie la personne à son adhésion : ouvrez sa fiche, touchez **Modifier**, puis choisissez un membre actif qui n’est pas encore intervenant. Elle retrouve alors les cours qu’elle donne parmi les siens et en est avertie ; **Retirer le lien** y met fin, et les relevés confirmés pour elle restent les siens. C’est écrit aussitôt, sans **Enregistrer**, et demande le droit de gérer les services et le droit de gérer les membres.
- Un enseignant qui a sa propre entreprise dans l'application peut y être lié, avec son accord : ouvrez l'enseignant et utilisez **Entreprise liée** (pour le code, voir [Travailler avec une entreprise liée](#travailler-avec-une-entreprise-liée)).

<!-- anchor: user.sessions.practitioners.hours -->
#### Horaires et exceptions

**Horaires de la semaine** : chaque ligne est un jour avec un début et une fin ; **Ajouter des horaires** ajoute le jour suivant sur la journée de travail de l'entreprise. **Exceptions aux horaires** : une date avec un début et une fin, et **Travaille à ces heures** activé pour des heures en plus ou désactivé pour des heures non travaillées. Deux lignes d'un même jour peuvent se toucher (9:00–12:00 et 12:00–14:00) mais jamais se chevaucher ; une exception a besoin de sa date. Une ligne qui enfreint une règle le dit sous elle, et rien n'est enregistré avant la correction.

**Pris ailleurs** : une personne qui enseigne chez vous peut faire savoir à votre établissement quand elle est prise dans un autre établissement du même serveur. Vous n’apprenez que le début et la fin, comme un temps d’absence : aucun rendez-vous n’est alors proposé, et aucun cours n’y est déplacé. D’un établissement d’un autre serveur, rien n’est connu, ce qui ne signifie jamais que la personne est libre. **Minutes nécessaires entre deux lieux** (de 0 à 240) : quand un cours déplacé laisse moins de temps, la planification dit que le temps pour venir est court. Continuez avec un motif, conservé avec la modification, ou revenez au brouillon. Les clients ne sont pas concernés.

<!-- anchor: user.sessions.practitioners.engagements -->
#### Engagements

Comment la personne travaille pour l'entreprise, chacun avec ses dates ; plusieurs peuvent courir en même temps. Touchez **Ajouter un engagement**, choisissez **Comment la personne travaille ici** — **Propriétaire**, **Salarié** (lié à un membre de l'entreprise), **Indépendant** ou **Mis à disposition par une autre entreprise** (chacun lié à l'un de vos fournisseurs) — et le jour où il commence **À partir du** ; **Terminer** en termine un aujourd'hui. Deux engagements d'un même type ne se chevauchent jamais, mais l'un qui se termine un jour et le suivant qui commence ce jour-là, si. Un indépendant ou une personne mise à disposition demande les **Achats** : tant qu'ils sont désactivés, ces deux choix sont grisés avec la raison. **Aussi salarié** ouvre le membre et **Aussi fournisseur** le fournisseur, pour qui peut les lire : le membre avec le droit sur la paie, le fournisseur avec le droit sur les achats. Une personne d'avant, ou sans engagement, se lit **Non indiqué**. Rien ici ne facture ni ne paie personne. Sous **Prestations de cet engagement**, un engagement peut nommer les prestations que la personne assure à ce titre — salariée pour les cours, indépendante pour les leçons particulières ; aucune choisie les couvre toutes. Pour les changer, terminez l'engagement et ajoutez-en un autre ce jour-là.

Un engagement peut aussi nommer des salles et des horaires, à l'ajout ou plus tard : touchez **Salles et horaires** sur l'engagement. Avec des **Salles** choisies, la personne ne donne de séances à ce titre que dans ces salles ; sans choix, dans **Toutes les salles**. Avec ses propres **Horaires de la semaine**, ce sont eux qui comptent pour les séances données à ce titre ; sinon, ceux de l'intervenant. La ligne de l'engagement nomme alors ses salles et indique **horaires propres**.

**Voir aussi:** [Salles des séances](#salles-des-séances) · [Proposée en séance](#proposée-en-séance)

<!-- anchor: user.sessions.practitioners.waiting -->
#### Séances en attente d’un engagement

Sous les intervenants, les séances à venir dont l'engagement est à choisir. Une séance est donnée sous l'engagement de son intervenant en vigueur ce jour-là qui couvre sa prestation, et le prend d'elle-même quand il n'y en a qu'un ; **Non indiqué** ne compte que si aucun engagement indiqué ne la couvre. Une séance attend quand **Plusieurs engagements conviennent** — choisissez-en un sous **Donnée comme** —, quand son engagement a pris fin d'ici là (terminer un engagement liste ses séances à venir), ou quand **Aucun engagement ne couvre cette prestation ce jour-là** : modifiez alors les engagements de l'intervenant. Un choix fait par-dessus celui de quelqu'un d'autre est refusé et la liste est relue. Une séance terminée garde l'engagement sous lequel elle a été donnée, même s'il prend fin plus tard. Le vendeur d'une séance est toujours l'entreprise ; rien ici ne facture ni ne paie personne.

<!-- anchor: user.sessions.timetable -->
### Emploi du temps

**Public:** Administrateur·rice · Propriétaire

Vous mettez vos cours une fois dans la semaine ; leurs séances sont créées pour les semaines à venir.

**Étapes**

1. Ouvrez **Données de base** et touchez **Emploi du temps**.
2. Touchez **Ajouter un cours à la semaine**, choisissez le **Cours** ou **Nouveau cours** (voir [Votre premier cours](#votre-premier-cours)), les **Enseignants et organisateurs** (ou l'**Intervenant**, quand une seule personne mène chaque cours), la **Salle** ou **Pas encore de salle**, et le **Jour**. Réglez l'**Heure de début**.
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

**Voir aussi:** [Planifier les cours dans le Calendrier](#planifier-les-cours-dans-le-calendrier) · [Intervenants](#intervenants) · [Salles des séances](#salles-des-séances)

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

**Voir aussi:** [Proposée en séance](#proposée-en-séance) · [Intervenants](#intervenants) · [Salles des séances](#salles-des-séances)

<!-- anchor: user.sessions.timetable.course -->
#### Un cycle dans l'emploi du temps

Un cycle est une suite de séances que l'on réserve et que l'on règle comme un tout : six lundis soir pour un seul prix, par exemple.

1. Proposez la prestation en **Un cycle** (voir [Proposée en séance](#proposée-en-séance)).
2. Dans **Emploi du temps**, touchez **Ajouter un cours à la semaine** et choisissez cette prestation. Le formulaire demande alors aussi le cycle.
3. Remplissez **Titre du cycle** et **Nombre de séances**.
4. Dans **Prix de ce cycle**, indiquez ce que coûte le cycle entier. Laissé vide, il coûte ce que coûte sa prestation.
5. Réglez le jour, l'heure et le **Premier jour**, puis enregistrez.

- Le cycle a une séance par semaine à partir de son premier jour. Un jour de fermeture est sauté : le cycle garde son nombre de séances.
- Le cycle compte au moins autant de séances qu'il y en a déjà eu ou qu'il y en a de réservées.
- Un nouveau prix vaut pour qui réserve ensuite. Qui a réservé garde le montant accepté.

**Voir aussi:** [Réserver un cycle](#réserver-un-cycle) · [Liste d'appel](#liste-dappel)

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

**Voir aussi:** [Intervenants](#intervenants) · [Liste d'appel](#liste-dappel)

<!-- anchor: user.sessions.planner -->
### Planifier les cours dans le Calendrier

**Public:** Administrateur·rice · Propriétaire

Une semaine n'est pas comme les autres : un enseignant est absent, une salle est prise, un cours s'ajoute. Modifiez-la dans le Calendrier ; qui réserve n'en voit rien avant votre publication.

**Étapes**

1. Ouvrez le [Calendrier](https://fdittgen-png.github.io/deskilo/#/calendar) et choisissez **Cours**. Affichez les jours en calendrier, **Par salle**, **Par intervenant** ou en **Liste**.
2. Faites glisser un cours vers son nouveau jour, sa nouvelle heure, sa nouvelle salle ou son nouvel intervenant. Le Calendrier demande si seule cette date change, ou chaque semaine à partir d'elle.
3. Touchez un créneau libre, ou **Nouveau cours**, pour en ajouter un. Touchez un cours pour changer ses personnes ou ses places à cette date, ou pour choisir **Annuler cette date**.
4. Chaque modification figure dans le brouillon, sous les jours. Touchez **Vérifier** pour lire les modifications ou en retirer une, puis **Publier**.

**Bon à savoir**

- Qui a réservé la date que vous déplacez suit le cours et en est informé une fois, sauf si les **Avis de séance** sont désactivés. Sous **Vérifier**, vous pouvez choisir autrement : **Garder le cours tel quel**, **Le déplacer avec les personnes inscrites** ou **L’annuler pour les personnes inscrites**, ce qui rend ce qui a payé leur place. Une modification pour chaque semaine laisse telles quelles les dates déjà réservées.
- **Publier** applique toutes les modifications ou aucune : si l'une ne convient plus, le brouillon reste et la nomme. Ensuite, une liste nomme les cours réservés qui ont été gardés, déplacés ou annulés, et chaque date qui n'a pas été modifiée parce que sa salle est prise.
- **Copier la semaine dernière** ajoute chaque cours de la semaine précédente que l'emploi du temps ne ramène pas de lui-même. Un cours déjà copié n'est pas copié de nouveau.
- **Par projet** donne à chaque projet une ligne avec son travail daté ; un appui ouvre le projet. C'est proposé à qui émet des factures depuis les Ventes.

**Voir aussi:** [Emploi du temps](#emploi-du-temps) · [Réserver une salle](#réserver-une-salle) · [Jour, semaine, mois et liste dans le Calendrier](#jour-semaine-mois-et-liste-dans-le-calendrier)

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
- Quand l'une de vos catégories de services est une [activité](#une-catégorie-qui-est-une-activité), les cartes sont réunies sous l'activité à laquelle elles servent : à la vente, à l'achat d'une place dans un cours, et sur cette page, que le catalogue soit activé ou non. Une carte pour plus d'une activité figure sous **Plusieurs activités**, une carte pour tout sous **Toutes les activités**.
- Une modification vaut pour la prochaine vente. Ce qu'une personne détient déjà garde les conditions de sa vente.
- Deux produits actifs ne sont jamais vendus comme le même article de caisse.
- Si quelqu'un a modifié le produit depuis que vous l'avez ouvert, votre modification est refusée et la liste est relue.
- Un produit n'est jamais supprimé : touchez **Retirer** pour ne plus le vendre, et **Rétablir** depuis la liste **Retirés**.

**Voir aussi:** [Salles des séances](#salles-des-séances)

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
- Un cycle se réserve en entier : toutes ses séances, ou aucune ([Réserver un cycle](#réserver-un-cycle)).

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

**Voir aussi:** [Cours](#cours) · [Demander à participer à un cours](#demander-à-participer-à-un-cours)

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
- Un cycle se demande une fois, pour toutes ses séances, avec **Demander le cycle** ([Réserver un cycle](#réserver-un-cycle)).
- Si la réponse n’arrive pas, envoyez à nouveau : la demande n’est jamais envoyée deux fois.

**Voir aussi:** [Cours](#cours)

<!-- anchor: user.sessions.held -->
### Mes cartes et abonnements

**Public:** Membre · Administrateur·rice · Propriétaire

Vos cartes, cours d'essai, séances à l'unité et abonnements dans l'entreprise où vous êtes : ce qu'il reste et jusqu'à quand, et vos abonnements mensuels.

**Étapes**

1. Ouvrez **Cours** et touchez **Mes cartes et abonnements**, ou choisissez-le dans le menu à trois points de [Mes finances](https://fdittgen-png.github.io/deskilo/#/me/data?view=finances).
2. Chaque carte montre les séances restantes sur celles vendues, et le jour jusqu'auquel elle est valable ; un abonnement avec un quota montre les séances utilisées cette semaine ou ce mois-ci.
3. Sous **Abonnements mensuels**, chacun montre son prix par mois, le prochain mois facturé, et le jour où une suspension, une résiliation ou une fin prend effet.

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
- **Mettre fin à l’emploi** à son dernier jour. Les conditions qui commenceraient plus tard sont annulées ; le formulaire les nomme. Avant cela, la tâche nomme les autres rôles que garde la personne ; voir [Rôles ici](#rôles-ici).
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
- Les présences closent 30 minutes après la fin par défaut (réglage **Cours : les présences restent ouvertes après la fin pendant**) : plus personne n'est pointé ni marqué ensuite, et qui n'est pas venu compte alors comme absent selon la règle d'absence de l'entreprise.
- Après la clôture, une personne marquée absente qui était bien là peut encore compter : touchez **Signaler un pointage tardif** sur sa ligne. C'est une demande que les validateurs décident (règle de validation **Pointage tardif à un cours**) ; la ligne reste **N'est pas venu** tant qu'elle n'est pas acceptée. Acceptée, la personne compte comme pointée et ce que sa place a consommé revient une fois ; refusée, rien ne change. Une place est examinée une seule fois, et la demande n'a pas de délai.
- Sur une séance de **Les miennes** encore à venir, touchez **Demander un remplaçant** si vous ne pouvez pas l'assurer. Ajoutez une note si vous le souhaitez et touchez **Envoyer la demande** : les personnes qui planifient les séances la reçoivent une fois et en décident (règle de validation **Remplaçant pour une séance**). Vous restez l'intervenant de la séance jusqu'à ce que la planification le change ; tant qu'une demande est ouverte, une seconde pour la même séance est refusée.
- Au-dessus des personnes d'une séance figure sa **Note de la séance** : une courte note logistique (la salle a changé, les tapis à apporter), de 500 caractères au plus. Touchez **Écrire une note** ou **Modifier la note**, puis **Enregistrer la note** ; la note indique qui l'a écrite en dernier et quand, et une note vide la supprime. L'intervenant de la séance et les personnes qui réservent pour tout intervenant la lisent et l'écrivent ; un autre intervenant n'en voit rien. La santé d'un client ou les détails de son dossier n'y figurent jamais : ils relèvent du dossier client.
- Le mot pour les personnes suit le type d'entreprise (participants, ou clients pour un cabinet ou un salon) et peut être renommé dans **Vocabulaire**.
- Une personne sans réservation prend une place de la séance, et l'absence de carte n'arrête personne à la porte : une séance payante prend ce que la personne possède et, s'il n'y a rien à prendre, la place reste **à régler**. Il en va de même quand vous réservez une séance pour quelqu'un d'autre. Une personne qui réserve ou s'ajoute elle-même a besoin d'une carte, comme avant, de même que toute personne ajoutée par votre assistant.
- Qui gère la facturation ou les services lit sous chaque nom ce qui a payé, **Carte · 9 restantes** ou **Abonnement**, ou bien **Sans carte · 20,00 € TTC à régler**, et au-dessus des personnes combien de places restent à régler et pour quel montant. Les autres ne voient aucun montant ni rien sur le paiement. Une place à régler se règle de trois façons, dans le menu de la ligne sur un téléphone : **Utiliser une carte** quand la personne en a une, **Vendre une carte**, dont la facture doit être payée avant que la carte compte, ou **Facturer cette séance**, qui émet une seule facture de la séance à son prix TTC et demande le droit d'émettre des factures. Une place n'est jamais facturée deux fois. Annuler la facture rend la place à régler ; un avoir ne le fait pas. Une place annulée à temps ne doit rien, et une facture déjà émise pour elle fait l'objet d'un avoir ; une place annulée tard sans carte ne doit rien non plus. Qui n'est pas venu doit la séance, sauf si vos règles disent qu'une absence ne coûte rien. Les places réservées avant que la séance ait un prix restent gratuites.
- Une place d'un cycle nomme le cycle et son montant unique, **Cycle : Breathwork · 90,00 £ à régler pour le cycle entier**. **Facturer ce cycle** émet une seule facture du cycle entier ; réglé depuis un soir, il est payé sur tous. Une carte ne paie pas un cycle. Un cycle que quelqu'un a annulé et doit encore figure sous les personnes de sa première séance, sous **Cycles annulés, encore à régler**, et s'y facture.
- Qui gère la facturation et voit les listes d'appel trouve aussi les places à régler dans **Ce qui vous attend** : combien il y en a et ce qu'elles doivent ensemble, TVA comprise, celles des jours passés aussi. La ligne ouvre le cours qui attend depuis le plus longtemps et disparaît quand chaque place est réglée. Un cycle compte une fois, avec son montant entier.
- Un nouveau client est enregistré avec son seul nom : sans connexion, sans abonnement, sans adhésion. Deux clients du même nom restent deux personnes : choisissez celui qui a été trouvé avant d'en ajouter un nouveau. Si quelqu'un de ce nom est peut-être déjà ici, le formulaire le dit : [Qui est déjà ici](#qui-est-déjà-ici).
- Si la connexion tombe, touchez à nouveau **Ajouter et pointer** : la personne n'est jamais ajoutée deux fois.

<!-- anchor: user.sessions.reserve-room -->
### Réserver une salle

**Public:** Administrateur·rice · Propriétaire

Un intervenant garde une salle pour un moment, et personne d'autre n'y reçoit de cours, de rendez-vous ni de réservation.

**Étapes**

1. Ouvrez **Liste d'appel**, ou **Cours** dans le [Calendrier](https://fdittgen-png.github.io/deskilo/#/calendar), allez au jour voulu et touchez **Réserver une salle**.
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

**Voir aussi:** [Liste d'appel](#liste-dappel) · [Emploi du temps](#emploi-du-temps)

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

**Voir aussi:** [Liste d'appel](#liste-dappel)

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
- Un nouveau client est enregistré avec son seul nom : sans connexion, sans abonnement, sans adhésion. Si quelqu'un de ce nom est peut-être déjà ici, le formulaire le dit : [Qui est déjà ici](#qui-est-déjà-ici).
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
4. Pour vendre avant toute réservation, touchez **Vendre une carte**. Saisissez le nom du client et choisissez-le, choisissez le produit (chacun montre son prix TVA comprise et ce qu'il donne), puis touchez **Vendre une carte**. La facture est émise, et la carte compte dès qu'elle est payée.
5. Pour une nouvelle personne, touchez **Nouveau client** (sur un téléphone, sous ⋮) et réservez son premier cours ou rendez-vous. Elle est ensuite dans la liste, et vous pouvez lui vendre une carte.
6. Pour sa facture, ouvrez la personne et touchez **Adresse et informations fiscales** : le formulaire de sa fiche existante s’ouvre. Une personne qui a un compte tient les deux dans son propre profil, et la page le dit.

**Bon à savoir**

- L'équipe qui a **Gérer les réservations des autres** ou **Gérer les services et forfaits** voit tous les clients : une personne apparaît dès qu'elle est inscrite à une séance ou détient quelque chose. Sous **Détient**, une carte montre les séances restantes, une carte suspendue le jour où sa suspension finit, et une carte vendue et pas encore payée le dit.
- Un praticien avec **Voir les listes de présence des cours**, **Pointer les présences aux cours** ou **Réserver des rendez-vous pour mes clients** ne voit que ses propres clients, avec leur dernière visite avec lui. Il ne voit rien de ce qu'un client détient, ni annulation tardive ni absence.
- La colonne **Restant** et le filtre **Avec un montant ouvert** n'apparaissent que pour qui a **Consulter les finances de l'espace** ou **Émettre les factures et rapprocher les paiements**. Chaque devise a sa propre ligne ; des montants en deux devises ne sont jamais additionnés.
- Un produit manquant se crée depuis la vente avec **Nouvelle carte ou abonnement**, si vous pouvez gérer les prestations. Une vente émet une facture : tant que les factures aux clients sont désactivées, elle est refusée et le dit. Si la connexion tombe, touchez **Vendre une carte** à nouveau : elle n'est vendue qu'une fois.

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

<p><img src="images/user-workspace-settings--units.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Dans [Unités de mesure](https://fdittgen-png.github.io/deskilo/#/settings/units), atteint depuis **Données de base**, touchez **Nouvelle unité**.
2. Renseignez **Code de l’unité** (il ne pourra plus changer), **Votre nom pour l’unité**, **Elle mesure** et **Une unité vaut** dans l’unité de base de ce qu’elle mesure : 1000 pour un km compté en m, 0,001 pour un mm.
3. Si vous le souhaitez, renseignez **Code UN/ECE (pour les factures électroniques)**, que portent les factures électroniques (KMT pour un km).
4. Touchez **Enregistrer**.

**Bon à savoir**

- Une unité de base garde sa dimension et son facteur ; vous pouvez lui donner votre propre nom.
- Une unité utilisée (un article compté avec elle, un mouvement de stock, un devis ou une ligne de facture) garde pour toujours sa dimension et son facteur : une correction est une nouvelle unité. Une unité que personne n’utilise peut être archivée (**Archiver**) puis affichée de nouveau (**Afficher de nouveau**).
- Une conversion est exacte : 2,5 km font 2500 m. Deux sortes d’unités ne se convertissent jamais, et un résultat que six décimales ne peuvent pas contenir est refusé, jamais arrondi.
- Seuls le propriétaire et les administrateurs autorisés à modifier les réglages de l’espace tiennent les unités.
- Les unités sont toujours là. La fonctionnalité **Unités de mesure** sous **Fonctionnalités** décide si les devis et les factures proposent vos propres unités et si les sélecteurs d’un article proposent toutes les unités ; tant qu’elle est désactivée, ils ne proposent que les unités habituelles.

**Voir aussi:** [Papier des documents](#papier-des-documents)

<!-- anchor: user.workspace.settings.devices -->
### Appareils

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Un terminal de caisse est le petit écran du comptoir qui encaisse. Vous le reliez à votre entreprise depuis **Appareils** : l'application lit le code QR du terminal, indique de quel terminal il s'agit et vous donne le code qui le relie à une caisse. Le terminal attend ensuite votre approbation.

**Étapes**

1. Activez **Terminaux de caisse** sous **Fonctionnalités** (il demande **Sessions de caisse et clôture de journée** et reste désactivé tant que vous ne le demandez pas).
2. Sur le terminal, maintenez le bouton **BOOT** 3 secondes : il affiche son code QR et son code, par exemple 3DNGP-UN9CG. Un terminal pas encore configuré les affiche de lui-même.
3. Dans [Appareils](https://fdittgen-png.github.io/deskilo/#/settings/devices), présentez le code QR à la caméra. Comparez le terminal et son **Empreinte** avec l'écran du terminal.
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

1. Branchez le terminal sur cet appareil avec un câble USB qui transmet les données. Il apparaît sous **Terminaux sur cet appareil** dans [Appareils](https://fdittgen-png.github.io/deskilo/#/settings/devices).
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

1. Branchez le terminal sur cet appareil avec un câble USB qui transmet les données. Il apparaît sous **Terminaux sur cet appareil** dans [Appareils](https://fdittgen-png.github.io/deskilo/#/settings/devices) et indique le micrologiciel qu'il exécute.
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

1. Dans [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=business), sous **Activité**, ouvrez **Organisation**.
2. Si l'entreprise n'est encore dans aucune organisation, touchez **Faire de cette entreprise la tête d’une organisation** et donnez-lui un nom.
3. Touchez **Ajouter une de mes entreprises** pour faire d'une autre entreprise dont vous êtes propriétaire une maison de l'organisation.
4. Touchez **Retirer de l’organisation** à côté d'une maison pour en refaire une entreprise indépendante.
5. Touchez **En faire la tête** à côté d'une maison dont vous êtes propriétaire pour en faire la tête. Le propriétaire d'une autre maison voit **Quitter l’organisation** à côté de celle-ci.
6. Touchez **Ajouter une maison à l’étranger** pour créer une entreprise à part entière dans un autre pays ou une autre devise : choisissez d'abord son pays ; sa devise, son fuseau horaire et la langue de ses documents en sont proposés. Le formulaire dit ce qui voyage, ce qui arrive inactif à tarifer et ce qui ne voyage pas. Touchez **Créer la maison** : vous y arrivez, et son accueil montre une fois comment elle a commencé.
7. Dans la nouvelle maison, l'accueil affiche sa première tâche : d'abord les taux de taxe de son pays, puis **Fixer vos prix** pour les services et forfaits arrivés inactifs. Donnez à chacun un prix (0 le rend gratuit) et un taux, puis activez-le ; les tranches de cotisation, la mise en page et les liens des documents, les instructions de paiement et le compte bancaire sont propres à la maison. Touchez **Terminé** quand il ne reste rien.
8. Dans une maison dont vous êtes propriétaire, activez **Les membres des autres maisons sont les bienvenus ici** pour accueillir immédiatement un membre d'une autre maison de l'organisation qui le demande, aux conditions de cette maison pour un nouveau membre. Désactivé, la demande attend votre décision, qui nomme la maison d'où vient la personne.

**Bon à savoir**

- Chaque maison indique son pays, sa devise et votre propre rôle. Qui d'autre en est propriétaire se lit dans la maison elle-même.
- Un membre d'une maison voit les autres maisons de l'organisation dans [Mes lieux](https://fdittgen-png.github.io/deskilo/#/me/spaces), sous **Autres maisons de** l'organisation, et touche **Demander à rejoindre**. Une question dit d'abord ce que cela implique : son profil devient visible pour cette maison, qui est une activité à part entière avec ses propres conditions, prix et devise.
- Dans Mes lieux, les maisons sont regroupées sous le nom de l'organisation : la tête d'abord, puis par pays.
- Dans une maison, touchez le nom de l'entreprise en haut pour passer à une autre maison de l'organisation.
- Les montants dans des devises différentes sont affichés côte à côte et jamais additionnés.
- La tête part en dernier : retirez d'abord les autres maisons.
- Seul un propriétaire de l'entreprise et de la tête peut modifier l'organisation.

**Voir aussi:** [Pays](#pays)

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

**Voir aussi:** [Organisation](#organisation-1)

<!-- anchor: user.workspace.settings.address -->
### Adresse d'en-tête

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez votre adresse postale sur le papier que l'espace envoie.

<p><img src="images/user-workspace-settings--address.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Dans [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=general), sous **Informations générales**, touchez **Adresse de l'espace** : [Identité légale et facturation électronique](https://fdittgen-png.github.io/deskilo/#/legal-identity) s'ouvre.
2. Remplissez la rue, le code postal et la ville, puis touchez **Enregistrer**.

**Bon à savoir**

- L'adresse se saisit une seule fois : les courriers, les factures et les factures électroniques la prennent là.
- Seul un propriétaire peut la modifier. Les autres personnes qui ouvrent cette page la lisent.

**Voir aussi:** [Pays](#pays)

<!-- anchor: user.workspace.settings.whatsapp-group -->
### Groupe WhatsApp

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous avez un ou plusieurs groupes WhatsApp, et chaque personne doit trouver ceux qui lui sont destinés.

<p><img src="images/user-workspace-settings-community--whatsapp-group.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Dans [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=community), ouvrez **Communauté et invitations**.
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

**Voir aussi:** [Message d'invitation](#message-dinvitation)

<!-- anchor: user.workspace.settings.invitation-message -->
### Message d'invitation

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que les invitations vous ressemblent, dans chaque langue que vous utilisez.

<p><img src="images/user-workspace-settings-community--invitation-message.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Dans [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=community), ouvrez **Communauté et invitations**.
2. Sous **Langue du message**, choisissez la langue du texte que vous modifiez.
3. Écrivez le texte. Touchez une balise comme {firstName} ou {inviteLink} pour l'insérer à l'endroit du curseur.
4. Touchez **Enregistrer**.

**Bon à savoir**

- Laissez la zone vide pour utiliser le message intégré dans cette langue.
- La ligne **Langue du message** indique seulement quel brouillon est à l'écran. Elle n'est pas enregistrée et s'ouvre chaque fois sur la langue de l'espace.
- Les balises sont remplies à l'envoi d'une invitation. Le code et le lien viennent de l'application : ne les collez donc pas vous-même.

**Voir aussi:** [Inviter quelqu'un par message](#inviter-quelquun-par-message)

<!-- anchor: user.workspace.settings.new-members -->
### Faire démarrer les nouveaux membres de la même façon

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que chaque personne qui rejoint l'espace commence avec le même abonnement et la même règle quand ses jours sont épuisés.

<p><img src="images/user-workspace-settings-members--defaults.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Dans [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=membership), ouvrez **Nouveaux membres**.
2. Réglez le pourcentage d'**Abonnement** avec les boutons moins et plus.
3. Choisissez **Bloqué une fois épuisé**, **Paiement à l'usage** ou **Doit acheter un forfait**.
4. Touchez **Enregistrer**.

**Bon à savoir**

- Tant que vous n'avez pas choisi, une personne qui rejoint l'espace d'elle-même commence à 100 %, avec les réservations bloquées une fois le droit épuisé. Dans un espace sans places à réserver, elle commence sans formule.
- Mettez le pourcentage à 0 et il affiche **Aucune formule** : les nouveaux membres ne paient alors aucun montant mensuel.
- Une personne que vous ajoutez vous-même commence sans formule, sauf si vous en choisissez une dans le formulaire.
- L'abonnement propre à un membre se règle plus tard, sur la page du membre.

**Voir aussi:** [L'abonnement d'un membre](#labonnement-dun-membre)

<!-- anchor: user.workspace.settings.calendar -->
### Régler les calendriers

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Un studio planifie par pas de cinq minutes, un bureau réserve à la demi-journée. Dites une fois à quoi ressemblent les calendriers de votre entreprise et quand ils demandent. Cela vaut pour le Calendrier, l'emploi du temps, les rendez-vous et les cours à réserver.

**Étapes**

1. Ouvrez [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings), touchez **Activité** → **Valeurs des réglages** et allez à **Réservations**.
2. Choisissez les **Heures affichées** et les **Jours d’une semaine**, puis ce qui s'ouvre d'abord : **Première vue sur ordinateur** et **Première vue sur téléphone**.
3. Réglez **Pas de déplacement** et **Durée d’un nouvel élément** sur les minutes de votre entreprise.
4. Sous **Ce que représente une couleur**, choisissez si une couleur désigne le cours, la personne ou la salle.

**Bon à savoir**

- **Demander avant de déplacer** est d'abord sur **Quand cela concerne d’autres** : votre propre réservation se déplace aussitôt, celle d'une autre personne après une question. **Annuler** défait un déplacement.
- Quand **Modifier les éléments sur le calendrier même** est désactivé, un élément s'ouvre pour être modifié et rien ne se déplace à la main.
- **Place pour chaque heure** peut montrer davantage de la journée d'un coup. Sur un ordinateur, Ctrl et la molette agrandissent ou réduisent les heures pour vous seul.

**Voir aussi:** [Jour, semaine, mois et liste dans le Calendrier](#jour-semaine-mois-et-liste-dans-le-calendrier) · [Emploi du temps](#emploi-du-temps)

<!-- anchor: user.workspace.settings.wording -->
### Vocabulaire

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que l'application emploie vos mots : un autre nom pour une place, pour un état sur le plan, pour un onglet.

<p><img src="images/user-workspace-settings-wording.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Dans [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=appearance), ouvrez **Apparence et libellés** et touchez **Vocabulaire**.
2. Trouvez un mot avec **Rechercher un mot**, ou touchez **Modifiés seulement** pour voir ce que vous avez renommé.
3. Touchez le crayon à côté du mot et saisissez le vôtre, pour chaque langue.

**Bon à savoir**

- Le mot du produit reste affiché sous le vôtre, pour que vous voyiez ce que vous remplacez.
- **Réinitialiser** supprime votre mot au lieu de copier celui du produit. Le terme suit alors le produit quand son vocabulaire change.
- Les termes sont regroupés selon l'endroit où ils apparaissent : **Légende**, **L'espace**, **Navigation**, **Réservation**, et **Séances** quand votre activité propose des séances.
- **Séances** regroupe ce que vous proposez et qui le donne. Votre type d'activité apporte ses propres mots : les intervenants d'un studio sont des professeurs ; un cabinet donne des rendez-vous avec des thérapeutes ; un salon donne des rendez-vous avec des coiffeurs. Un mot que vous saisissez remplace celui de votre type d'activité. Sous chaque mot, **Mot de votre genre d’activité** signale le mot de votre type d'activité et **Mot du produit** celui du produit.

**Voir aussi:** [Couleurs](#couleurs)

<!-- anchor: user.workspace.settings.colours -->
### Couleurs

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que l'application porte votre couleur. Choisissez-en une et l'application en déduit ses thèmes clair et sombre.

<p><img src="images/user-workspace-settings-colours--colours.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Dans [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=appearance), ouvrez **Apparence et libellés** et touchez **Couleurs**. La ligne est là tant que **Couleurs de l’espace** est activée dans les fonctionnalités.
2. Touchez l'une des couleurs, ou saisissez un code comme #0F766E dans **Couleur**.
3. Vérifiez **Ce que cela donne**, en **Clair** et en **Sombre**.
4. Touchez **Enregistrer**. **Couleurs du produit** supprime les vôtres.

**Bon à savoir**

- L'application garde son propre contraste. Si une couleur était illisible quelque part, elle est refusée et l'écran nomme la paire concernée.
- Sous **Couleurs des salles**, vous pouvez ajouter jusqu'à huit couleurs à vous pour les pièces du plan.
- Le logo DesKilo, les couleurs des états des places et le bandeau qui dit si un espace est réel ou de test ne sont jamais modifiés.

**Voir aussi:** [Motif](#motif) · [Icône de l’entreprise](#icône-de-lentreprise)

<!-- anchor: user.workspace.settings.pattern -->
### Motif

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que votre espace se distingue facilement des autres auxquels une personne appartient.

<p><img src="images/user-workspace-settings-colours--pattern.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Couleurs](https://fdittgen-png.github.io/deskilo/#/settings/colours).
2. Sous **Motif**, touchez **Uni**, **Rayures**, **Pois**, **Quadrillage** ou **Vagues**.

**Bon à savoir**

- Le motif dessine votre couleur sur la pastille de cet espace et pendant l'ouverture de l'espace. Dans Moi, en revanche, chaque entreprise porte l'une de quelques couleurs fixes, pour que l'on distingue les dates des unes et des autres.
- Il s'enregistre dès que vous le touchez.

**Voir aussi:** [Couleurs](#couleurs)

<!-- anchor: user.workspace.settings.branding -->
### Icône de l’entreprise

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez que l’on voie d’un coup d’œil de quelle entreprise il s’agit. Chaque entreprise a une seule icône : son image, ou une ou deux lettres sur une couleur, ou, tant que rien n’est choisi, les premières lettres de son nom.

<p><img src="images/user-workspace-settings-branding.fr.bc048e278.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=business), rubrique **Activité**, et touchez **Icône de l’entreprise**. L’étape **Nom, pays et fuseau horaire** du [guide de mise en place](#configurer-une-entreprise-avec-le-guide-de-configuration-de-lapplication) a la même ligne, et [Couleurs](https://fdittgen-png.github.io/deskilo/#/settings/colours) propose le même choix plus bas.
2. Pour une image, allez à **Image**, touchez **Choisir une image** et prenez un logo ou une photo.
3. **Choisir le carré** s’ouvre. Faites glisser l’image ou déplacez-la avec les flèches, et changez la **Taille de l’image**, jusqu’à ce que le carré contienne l’essentiel. Pour un logo large, activez **Montrer l’image entière, avec de l’espace autour**. En dessous, vous voyez l’icône en trois tailles, en **Clair** et en **Sombre**. Touchez **Utiliser cette image**.
4. Pour des lettres, saisissez-en une ou deux sous **Lettres**, touchez une couleur, puis **Enregistrer**.
5. **Retirer** enlève l’image ou les lettres. **Terminé** ferme le formulaire.

<p><img src="images/user-workspace-settings-branding-square.fr.bc048e278.jpg" width="280"></p>

**Bon à savoir**

- L’image passe avant les lettres, et les lettres passent avant les premières lettres du nom. Vous pouvez choisir les deux : une fois l’image retirée, vos lettres reviennent.
- L’icône accompagne le nom dans [Mes lieux](https://fdittgen-png.github.io/deskilo/#/me/spaces), là où vous passez d’une entreprise à l’autre, dans les messages, et à côté des réservations, des dates et des cours. Le menu montre aussi l’image sous le nom de l’entreprise. Elle ne remplace jamais le logo DesKilo.
- Une entreprise est toujours un carré aux coins arrondis, une personne un cercle. L’icône aide à distinguer les entreprises ; elle ne prouve rien sur l’identité d’une entreprise.
- Deux entreprises n’ont jamais les mêmes lettres sur la même couleur : l’application en demande alors d’autres. Qui ne fait pas partie de l’entreprise ne voit que les premières lettres de son nom. Les détails propres à une photo, comme le lieu de la prise de vue, ne sont pas conservés.

**Voir aussi:** [Couleurs](#couleurs) · [Mes lieux](#moi--votre-journée-et-vos-lieux)

<!-- anchor: user.workspace.settings.desk-transparency -->
### Transparence des tables

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous avez dessiné le plan sur une photo et voulez que la pièce apparaisse à travers le mobilier.

<p><img src="images/user-workspace-settings-appearance--desk-transparency.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Dans [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=appearance), ouvrez **Apparence et libellés**.
2. Faites glisser le curseur **Transparence des tables**. La valeur s'affiche comme **Opacité**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Baissez l'opacité pour que la photo de fond d'un étage apparaisse à travers les tables.
- Remontez-la à 100 % quand les places comptent plus que la pièce.

**Voir aussi:** [Dessiner pièces, tables et places](#dessiner-pièces-tables-et-places)

<!-- anchor: user.workspace.settings.public-page -->
### Page publique de l'espace

**Public:** Propriétaire

Vous voulez que les personnes extérieures à votre espace le trouvent et voient ce qu'il propose.

Choisissez **Équipements** et **Accessibilité** uniquement pour des faits que vous pouvez confirmer. Une case non cochée ne publie aucune information sur ce point ; elle ne signifie pas que l’entreprise est inaccessible. Les **Horaires d’ouverture** suivent les jours, les heures et le fuseau configurés pour une entreprise avec des places réservables. Utilisez **Modifier les disponibilités** pour les changer. Tant que ces horaires ne sont pas configurés, la page indique **Non publié**. Une entreprise sans places réservables peut rédiger une note sur ses horaires habituels dans son propre fuseau. Il ne s’agit ni d’une disponibilité en temps réel ni d’une liste de fermetures. Modifier un autre champ conserve ces faits ; décocher un choix le retire de la liste publiée.

<p><img src="images/user-workspace-settings-public-page.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Ouvrez la [Page publique de l'espace](https://fdittgen-png.github.io/deskilo/#/settings/public-page), ou touchez-la dans **Espace**, sous **Activité**.
2. Activez **Visible dans l’annuaire public**.
3. Choisissez le type d'hôte, et complétez **Description**, **Adresse publique**, **E-mail public**, **Téléphone public** et **Site internet**.
4. Touchez **Enregistrer et voir la vue externe**.

**Bon à savoir**

- Les champs marqués **Repris des informations de l’espace** suivent les informations propres à l'espace. **Utiliser les informations de l’espace** les rétablit après modification.
- **Rétablir toutes les données publiques depuis les informations de l’espace** remplace chaque champ qui a un équivalent dans l'espace.
- Les administrateurs peuvent choisir eux-mêmes s'ils sont affichés comme administrateurs publics.
- La page d'une entreprise de test porte la marque **Test** pour chaque visiteur. Tant que le côté réel est publié aussi, Découvrir ne montre que celui-ci ; la page du côté de test s'ouvre toujours par son adresse.

**Voir aussi:** [Découvrir et le réseau public](#découvrir)

<!-- anchor: user.roles.matrix -->
### La matrice des rôles

**Public:** Propriétaire · Copropriétaire

Vous voulez décider des permissions que détient chaque rôle. **Rôles** montre une carte par rôle, avec une coche pour chaque permission détenue.

[Simulation en anglais](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=fr-access) · Sam peut donner un cours sans accéder aux comptes du studio. Comparez ce rôle avec son espace de travail indépendant.

<p><img src="images/user-roles-matrix.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Rôles](https://fdittgen-png.github.io/deskilo/#/roles).
2. Sur la carte d'un rôle, cochez ou décochez une permission comme **Gérer les rôles et permissions**, **Gérer les membres**, **Modifier les réglages de l'espace** ou **Émettre les factures et rapprocher les paiements**.

**Bon à savoir**

- Chacun a exactement un rôle de base : Utilisateur, Administrateur, Copropriétaire ou Propriétaire. Les autres rôles s'y ajoutent et ne retirent jamais rien.
- Le propriétaire détient toujours toutes les permissions, cette carte est donc verrouillée. Un copropriétaire peut en détenir moins.
- Toute personne qui ne peut pas gérer les rôles voit la matrice en lecture seule, avec **Votre rôle** en surbrillance.
- Une permission est vérifiée par le serveur partout : la décocher la retire donc partout à la fois.
- L'entrée **Rôles** s'affiche quand la fonctionnalité **Gestion des rôles** est activée.

**Voir aussi:** [Les rôles que cet espace définit](#les-rôles-que-cet-espace-définit) · [Copropriétaires](#copropriétaires)

<!-- anchor: user.roles.space -->
### Les rôles que cet espace définit

**Public:** Propriétaire · Copropriétaire

Vous voulez des rôles adaptés à votre espace, comme un hôte ou un comptable, en plus des rôles de base.

<p><img src="images/user-roles-space.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans [Rôles](https://fdittgen-png.github.io/deskilo/#/roles), touchez **Les rôles de cet espace**, ou ouvrez [Les rôles de cet espace](https://fdittgen-png.github.io/deskilo/#/settings/roles-of-this-space). Cet écran apparaît quand la fonctionnalité **Rôles définis par cet espace** est activée.
2. Touchez **Ajouter un rôle**.
3. Donnez un nom au rôle, puis choisissez **Ce qu'il ajoute**.
4. Touchez **Enregistrer le rôle**.
5. Pour le donner à un membre, ouvrez la page du membre, trouvez **Rôles** et touchez **Ajouter un rôle**.

**Bon à savoir**

- Chaque rôle ajoute des permissions à ce que ses titulaires peuvent déjà faire. Aucun ne retire quoi que ce soit, et le propriétaire garde toujours toutes les permissions.
- Un rôle dont vous ne voulez plus peut être mis de côté en désactivant **En usage**.
- La clé du rôle ne change jamais : les personnes qui le détiennent y sont rattachées.
- Personne ne peut se donner un rôle à soi-même. Un rôle qui gère les rôles ne peut être donné que par le propriétaire.

**Voir aussi:** [La matrice des rôles](#la-matrice-des-rôles)

<!-- anchor: user.roles.co-owners -->
### Copropriétaires

**Public:** Propriétaire

Vous voulez que l'espace survive si vous vous retirez un jour.

**Étapes**

1. Ouvrez [Membres et forfaits](https://fdittgen-png.github.io/deskilo/#/members) et choisissez le membre.
2. Sous **Copropriété**, choisissez un copropriétaire actif ou un successeur.
3. Pour transmettre tout de suite, choisissez **Promouvoir propriétaire maintenant**.

**Bon à savoir**

- Un copropriétaire actif a dès maintenant les permissions du propriétaire. Un successeur, signalé par **Successeur**, attend et devient propriétaire quand il est activé ou quand le propriétaire part.
- Si le dernier propriétaire part, le meilleur copropriétaire devient propriétaire automatiquement, actif avant successeur.
- Les copropriétaires font partie de la fonctionnalité **Copropriétaires**.

**Voir aussi:** [Copropriété](#copropriété) · [La matrice des rôles](#la-matrice-des-rôles)

<!-- anchor: user.kiosk.mode -->
### Mode borne : une tablette murale pour le pointage

**Public:** Propriétaire · Administrateur·rice

Vous voulez une tablette près de la porte où l'on pointe avec un badge.

**Étapes**

1. Créez un compte pour la tablette, rejoignez l'espace avec lui et, dans [Membres et forfaits](https://fdittgen-png.github.io/deskilo/#/members), utilisez **Transformer en borne** sur ce membre.
2. Vérifiez que le **Mode borne** est activé dans [Fonctionnalités](https://fdittgen-png.github.io/deskilo/#/features).
3. Sur la tablette, ouvrez l'application. Elle demande **Démarrer le mode borne ?**. Touchez **Démarrer le mode borne**.
4. Un membre touche une place, ou **Ce niveau**, et présente un badge : une carte, ou un code QR imprimé.

**Bon à savoir**

- Le mode borne ne démarre jamais tout seul. **Pas maintenant — ouvrir l'appli normalement** ouvre l'application comme d'habitude, ce qui est pratique pour la mise en place.
- En mode borne, la tablette n'affiche que le plan. Pour en sortir, vous redémarrez la tablette. Pour redonner au compte son statut de membre ordinaire, utilisez **Appareil borne** sous **Réglages** sur l'appareil ou **Rétablir comme membre** dans **Membres et forfaits**.
- La feuille qui s'ouvre nomme la règle qu'elle suit. Un jour de fermeture, la borne indique d'emblée que l'espace est fermé aujourd'hui.
- Le badge fait office de confirmation : il identifie le membre, exécute l'action et l'écran se vide pour la personne suivante. Une place tenue par quelqu'un d'autre montre qui la tient et renvoie vers l'application.
- Là où l'entreprise décide des espaces entiers, un niveau réservé sur la tablette attend cette décision, comme dans l'application. La tablette affiche alors **Réservé. L'entreprise doit encore en décider.**
- Les badges ont leurs propres fonctionnalités, **Badges RFID / NFC** et badges QR, toutes deux sous **Mode borne**.
- Une tablette murale ne peut pas être montrée ici : la borne ne démarre que sur un appareil marqué comme tel.
- Avec **Cours et rendez-vous** activés, la tablette enregistre aussi l’arrivée aux séances. Une entreprise avec des places garde son plan et propose **Pointage des séances** dans le coin ; un studio sans places affiche le pointage seul. La personne présente son badge et son arrivée est enregistrée sur sa place dans la séance ouverte en ce moment. Un badge inconnu ou retiré, une personne sans séance ouverte et une tablette qui n’est plus une borne sont refusés, chacun avec sa raison. Si la réponse n’arrive pas, présenter à nouveau le badge est sans risque : personne n’est enregistré deux fois.

**Voir aussi:** [Pointage par badge NFC](#pointage-par-badge-nfc) · [Codes QR des espaces (PDF)](#codes-qr-des-espaces-pdf)

<!-- anchor: user.badges.nfc -->
### Pointage par badge NFC

**Public:** Propriétaire · Administrateur·rice

Vous voulez que les membres pointent en approchant une carte, sans téléphone.

<p><img src="images/user-badges-nfc.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Badges RFID / NFC](https://fdittgen-png.github.io/deskilo/#/nfc-config).
2. Activez **Activer le pointage par badge NFC**.
3. Lisez la ligne **Cet appareil** : elle dit si cet appareil sait lire les cartes.
4. Donnez une carte à chaque membre dans [Membres et forfaits](https://fdittgen-png.github.io/deskilo/#/members) : ouvrez les badges du membre, touchez **Enregistrer une carte**, puis tenez la carte contre le dos de l'appareil.

**Bon à savoir**

- Il faut un appareil Android avec NFC. Les iPad n'ont pas de NFC, et les badges QR y fonctionnent quand même.
- Le gestionnaire de badges permet aussi d'émettre un **Nouveau badge**, d'en **Révoquer** un et de l'**Enregistrer en PDF** pour l'imprimer. Un badge révoqué peut être supprimé définitivement.
- **Me connecte** est désactivé par défaut : un badge qui vous pointe ne vous connecte pas tant que le membre ne le choisit pas.
- Chaque membre peut aussi créer son propre badge dans ses réglages personnels.
- Sécurité de la connexion par badge : les échecs de PIN de toutes les cartes de l’espace partagent un plafond, de 50 par défaut pendant la fenêtre de blocage (15 minutes par défaut). Dans les paramètres de l’espace → Sécurité, un propriétaire peut abaisser ce plafond entre 1 et 50. Lorsqu’il est atteint, la connexion par badge est suspendue jusqu’à la sortie des tentatives de cette fenêtre et les propriétaires reçoivent une alerte dans les événements. Les autres espaces restent disponibles.
- Lorsque vous gérez les badges d’un membre, un avis demande de renouveler le PIN si sa longueur enregistrée est inférieure au minimum actuel ou inconnue parce qu’il a été créé avant le suivi de longueur. Les anciens PIN restent utilisables jusqu’à leur modification par leur propriétaire ; le gestionnaire ne révèle ni le PIN ni son empreinte.

**Voir aussi:** [Une tablette murale pour le pointage](#mode-borne--une-tablette-murale-pour-le-pointage)


<!-- anchor: user.documents.add -->
### Ajouter un document à la bibliothèque

**Public:** Propriétaire · Administrateur·rice

Vous voulez réunir vos statuts, guides, états financiers et comptes rendus au même endroit pour les membres qui en ont besoin. La bibliothèque contient des liens, pas des fichiers.

<p><img src="images/user-documents-add.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Documents](https://fdittgen-png.github.io/deskilo/#/documents) et touchez le bouton plus.
2. Remplissez **Intitulé** et **Lien (https://…)**.
3. Choisissez **Stocké sur**, **Catégorie** et **Visible par**.
4. Touchez **Enregistrer**.

**Bon à savoir**

- La bibliothèque demande la fonctionnalité **Bibliothèque de documents**, et la permission de la gérer.
- Retirez un document avec sa corbeille : elle demande d'abord **Retirer le document ?**
- Les membres autorisés à ouvrir la bibliothèque voient les documents auxquels ils ont droit, regroupés par catégorie.

**Voir aussi:** [Intitulé du document](#intitulé-du-document) · [Lien](#lien) · [Visible par](#visible-par)

<!-- anchor: user.documents.title -->
### Intitulé du document

**Public:** Propriétaire · Administrateur·rice

Vous voulez que les membres reconnaissent un document au premier coup d'œil.

**Étapes**

1. Dans le formulaire d'ajout de document, saisissez l'**Intitulé**.

**Bon à savoir**

- Un document a besoin d'un intitulé et d'un lien https://, sinon **Enregistrer** est refusé.
- Écrivez-le pour le lecteur : c'est la ligne qu'il voit dans la bibliothèque.

**Voir aussi:** [Ajouter un document à la bibliothèque](#ajouter-un-document-à-la-bibliothèque)

<!-- anchor: user.documents.url -->
### Lien

**Public:** Propriétaire · Administrateur·rice

Vous voulez que le document s'ouvre là où il se trouve déjà.

**Étapes**

1. Collez le lien de partage de votre espace de stockage dans **Lien (https://…)**.

**Bon à savoir**

- DesKilo conserve le lien, pas le fichier. Les droits d'accès restent gérés là où se trouve le document.
- Le lien doit commencer par https://.

**Voir aussi:** [Stocké sur](#stocké-sur)

<!-- anchor: user.documents.provider -->
### Stocké sur

**Public:** Propriétaire · Administrateur·rice

Vous voulez que les membres voient où le document est conservé.

**Étapes**

1. Choisissez **Stocké sur** : Google Drive, OneDrive, SharePoint, Dropbox, Nextcloud ou **Lien**.

**Bon à savoir**

- C'est une étiquette avec une icône. Rien n'est récupéré pour vous.

**Voir aussi:** [Lien](#lien)

<!-- anchor: user.documents.category -->
### Catégorie

**Public:** Propriétaire · Administrateur·rice

Vous voulez que la bibliothèque se lise comme une étagère bien rangée.

**Étapes**

1. Choisissez une **Catégorie** : **Statuts et juridique**, **Guides et manuels**, **États financiers**, **Comptes rendus** ou **Autres documents**.

**Bon à savoir**

- La bibliothèque regroupe les documents sous ces rubriques, et n'affiche une rubrique que si elle contient un document.

**Voir aussi:** [Visible par](#visible-par)

<!-- anchor: user.documents.role -->
### Visible par

**Public:** Propriétaire · Administrateur·rice

Vous voulez certains documents pour tout le monde et d'autres pour le bureau seulement.

**Étapes**

1. Choisissez **Visible par** : **Tous les membres**, **Admins et propriétaires** ou **Propriétaires uniquement**.

**Bon à savoir**

- Le serveur le fait respecter. Un membre qui n'a pas le droit de voir un document ne le reçoit pas du tout.

**Voir aussi:** [Ajouter un document à la bibliothèque](#ajouter-un-document-à-la-bibliothèque)

<!-- anchor: user.workspace.export.space-xml -->
### Exporter l'espace (XML)

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez un fichier contenant le plan et les réglages, pour le garder en sauvegarde, le réutiliser ou le déplacer vers un autre espace.

<p><img src="images/user-workspace-settings-tools--tools.fr.b254ff59b.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=tools) et allez à **Modèles et données**.
2. Touchez **Exporter l'espace (XML)**.

**Bon à savoir**

- Il contient les réglages et le plan. Il ne contient jamais de membres, de réservations ni de données financières, ni le code d'invitation ou les identifiants de paiement.
- Avec **Configuration dans le fichier de l'espace** activée, le fichier contient aussi les tarifs, les taux de TVA, les règles, les rôles, vos propres unités, vos activités, services et carnets, et les salles des cours. Un professeur, un client, un carnet vendu et un compteur ne voyagent jamais, et un prix garde sa devise : un espace qui compte dans une autre indique les siens.
- Les listes que vous préparez voyagent aussi : groupes et variantes d'articles, catégories de dépenses, groupes de clients, conditions de paiement, frais, pass invités et prix des places. Les codes d'articles, les recettes, les rapports et tout ce qui touche à la caisse restent, comme un prix convenu avec un professeur.
- Le fichier est enregistré sur votre appareil.

**Voir aussi:** [Importer l'espace (XML)](#importer-lespace-xml)

<!-- anchor: user.workspace.export.space-import -->
### Importer l'espace (XML)

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez appliquer un fichier exporté à un espace.

**Étapes**

1. Dans [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=tools), sous **Modèles et données**, touchez **Importer l'espace (XML)**.
2. Choisissez le fichier et lisez l'aperçu : étages, bureaux, tables, places et configuration.
3. Touchez **Remplacer et importer**.

**Bon à savoir**

- Cela remplace le plan actuel et écrase les réglages. Impossible de revenir en arrière.
- Ce que cet espace a sous le même nom reste tel quel, comme ce qui a été modifié ici. L'aperçu nomme chaque ligne qui n'arrive pas et pourquoi, et ensuite **Non appliqué** les nomme de nouveau, avec **Configurer** à côté de ce que vous complétez ici. Un modèle appliqué à un espace répond de la même façon et cite sous **Encore à faire ici** les cours qui attendent encore un professeur.
- Dès qu'un espace a des réservations, seule la configuration est appliquée. Le plan est conservé, et l'application le dit.
- Un fichier illisible, ou qui ne vient pas de DesKilo, est refusé avec un message clair.
- Quand le fichier contient une configuration et que **Configuration dans le fichier de l'espace** est désactivée dans cet espace, l'application demande d'abord : **Activer et appliquer** l'applique, **Importer sans la configuration** importe le reste, et l'aperçu indique alors « Configuration : non appliquée. » Seule une personne qui peut modifier la configuration se voit proposer de l'activer.

**Voir aussi:** [Exporter l'espace (XML)](#exporter-lespace-xml)

<!-- anchor: user.workspace.export.library -->
### Bibliothèque d'espaces

**Public:** Propriétaire · Copropriétaire · Administrateur·rice avec l'autorisation

Vous voulez partir d'une configuration que quelqu'un a préparée, ou garder la vôtre sous un nom. La bibliothèque montre les deux, et vous pouvez regarder dans chacune avant de prendre quoi que ce soit.

**Étapes**

1. Activez **Bibliothèque d'espaces** dans [Fonctionnalités](https://fdittgen-png.github.io/deskilo/#/features).
2. Ouvrez [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=tools), allez à **Modèles et données** et touchez **Bibliothèque d'espaces**.
3. Sous **Partir de la bibliothèque**, vous trouvez ce que l'application apporte et ce que d'autres vous proposent. Sous **Vos modèles**, vous trouvez ce que vous avez enregistré.
4. Touchez **Voir le contenu** sur une carte. Vous lisez ce que la configuration apporte, et **Tous les réglages** les cite un par un.

**Bon à savoir**

- Une carte dit combien d'étages, de tables et de places viennent avec elle, ou **Sans plan**. En dessous, vous lisez une description et qui peut la voir.
- Regarder ne change rien dans votre espace.
- Toute personne qui peut ouvrir les réglages de l'espace voit la bibliothèque. Seul un propriétaire ou un copropriétaire actif enregistre, prend et partage.

**Voir aussi:** [Enregistrer cet espace comme modèle](#enregistrer-cet-espace-comme-modèle) · [Prendre une configuration dans la bibliothèque](#prendre-une-configuration-dans-la-bibliothèque) · [Partager une configuration](#partager-une-configuration)

<!-- anchor: user.workspace.export.library-save -->
### Enregistrer cet espace comme modèle

**Public:** Propriétaire · Copropriétaire

Vous voulez garder la façon dont votre espace est configuré, pour une deuxième maison ou pour quelqu'un qui commence.

**Étapes**

1. Dans la [bibliothèque](https://fdittgen-png.github.io/deskilo/#/library), touchez **Créer un modèle**.
2. Saisissez un **Nom du modèle**.
3. Sous **Ce qui voyage**, décochez les parties qui doivent rester chez vous.
4. Lisez ce qui figure sous **Jamais publié**, et les noms qui partent avec le plan.
5. Choisissez sous **Qui peut le voir**, puis touchez **Enregistrer**.

**Bon à savoir**

- Vos prix voyagent. Un espace qui compte dans une autre devise ne les prend pas.
- Les personnes ne voyagent jamais, ni ce qu'elles ont réservé ou acheté, ni qui donne un cours. Votre adresse, vos numéros fiscaux et légaux, vos coordonnées bancaires, vos sites, la mise en page de vos documents et les liens vers vos documents restent aussi chez vous. Les **Textes d'invitation** ne voyagent que si vous les cochez.
- Quand un texte nomme une personne ou contient une adresse, un numéro ou un compte, rien n'est enregistré. L'application dit où il se trouve : retirez-le là, puis enregistrez de nouveau.
- Enregistrer de nouveau sous le même nom crée la version suivante, à la place de la précédente. Qui peut le voir ne change pas, sauf si vous le modifiez sous **Qui peut le voir**.

**Voir aussi:** [Partager une configuration](#partager-une-configuration) · [Exporter l'espace (XML)](#exporter-lespace-xml)

<!-- anchor: user.workspace.export.library-take -->
### Prendre une configuration dans la bibliothèque

**Public:** Propriétaire · Copropriétaire

Vous voulez utiliser une configuration préparée sans perdre ce que vous avez. Un aperçu montre d'abord chaque partie, et vous décidez.

**Étapes**

1. Dans la [bibliothèque](https://fdittgen-png.github.io/deskilo/#/library), touchez **Voir les changements** sur la carte.
2. Lisez l'état de chaque partie : **Nouveau**, **Modifie l'existant**, **Déjà identique** ou **À examiner**.
3. Cochez ce que vous voulez. Ce qui est nouveau est déjà coché. Ce qui modifierait l'existant ne l'est pas, ni une partie que vous avez changée ici : elle porte **Personnalisé ici**.
4. Touchez le bouton qui compte vos changements. Pour les prix et les rôles, l'application demande encore une fois.

**Bon à savoir**

- Ce que vous avez créé vous-même sous le même nom reste tel quel, et l'aperçu le cite.
- Quand vous avez renommé ou retiré quelque chose qu'une version précédente avait apporté, l'aperçu le cite sous « Renommé ou retiré ici ». Cochez cette partie et cela arrive à nouveau, à côté de ce que vous avez.
- Ce qui arrive sans prix reste désactivé jusqu'à ce que vous en fixiez un. Ensuite, **Non appliqué** cite ce qui n'est pas arrivé, et **Encore à faire ici** ce qui reste à faire.
- Quand une version plus récente est là, la carte le dit et cite la version que vous utilisez. **Voir les nouveautés** ouvre le même aperçu : rien n'est mis à jour tout seul. Une place qui porte un autre nom dans la nouvelle version arrive à côté de l'ancienne.

**Voir aussi:** [Bibliothèque d'espaces](#bibliothèque-despaces) · [Importer l'espace (XML)](#importer-lespace-xml)

<!-- anchor: user.workspace.export.library-share -->
### Partager une configuration

**Public:** Propriétaire · Copropriétaire

Vous voulez que quelqu'un d'autre travaille comme vous : une personne, une entreprise à laquelle vous êtes lié, ou toutes les maisons de votre organisation.

**Étapes**

1. Dans la [bibliothèque](https://fdittgen-png.github.io/deskilo/#/library), ouvrez le menu de la configuration sous **Vos modèles** et choisissez **Les personnes que j'invite**. L'application montre ce qu'elle contient et vous demande de confirmer.
2. Ouvrez de nouveau le menu et touchez **Partager…**.
3. Saisissez une **Adresse e-mail** et touchez **Inviter**, touchez une entreprise sous **Entreprises liées**, ou activez « Toutes les maisons de » suivi du nom de votre organisation.
4. Pour la reprendre, touchez la croix à côté du nom, ou désactivez les maisons.

**Bon à savoir**

- Avec **Moi seulement**, personne d'autre ne la lit, même si des noms figurent dans la liste. La fenêtre le dit et propose de l'ouvrir. Avec **Tout le monde (la bibliothèque)**, toute personne qui se connecte ici peut la lire.
- Une personne invitée la lit dès qu'elle se connecte avec cette adresse. Dans une entreprise liée et dans les maisons, ceux qui les configurent la lisent. Un propriétaire ou un copropriétaire actif peut l'y prendre.
- Quand le lien prend fin ou qu'une maison quitte l'organisation, l'accès s'arrête aussitôt. Ce qui a été pris avant reste.
- Ce que d'autres ont pris leur appartient. Quand vous enregistrez une nouvelle version, leur bibliothèque le leur dit, et ils décident.

**Voir aussi:** [Enregistrer cet espace comme modèle](#enregistrer-cet-espace-comme-modèle) · [Organisation](#organisation-1)

<!-- anchor: user.workspace.export.config-pdf -->
### Exporter la configuration (PDF)

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez un document de tous les paramètres, à lire, à signer ou à remettre à un comptable.

<p><img src="images/user-workspace-export-reports.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Rapports](https://fdittgen-png.github.io/deskilo/#/reports?section=documents) et choisissez **Documents de l’espace**.
2. Touchez **Exporter la configuration (PDF)**.

**Bon à savoir**

- C'est un instantané complet des réglages, des membres et du plan. C'est un justificatif, pas une sauvegarde : seul le XML peut être réimporté.

**Voir aussi:** [Exporter l'espace (XML)](#exporter-lespace-xml)

<!-- anchor: user.workspace.export.workspace-report -->
### Rapport de l'espace

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez l'espace sous forme de document : ses places, ses prix et ses règles.

**Étapes**

1. Ouvrez [Rapports](https://fdittgen-png.github.io/deskilo/#/reports?section=documents) et choisissez **Documents de l’espace**.
2. Touchez **Rapport de l'espace**.

**Bon à savoir**

- Il est produit par le modèle d'espace de l'éditeur de rapports, son aspect suit donc la mise en page que vous avez choisie.

**Voir aussi:** [Exporter la configuration (PDF)](#exporter-la-configuration-pdf)

<!-- anchor: user.workspace.export.space-qr -->
### Codes QR des espaces (PDF)

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez une carte QR sur chaque place, table, bureau et étage, pour que l'on réserve ou pointe en la scannant.

**Étapes**

1. Ouvrez [Rapports](https://fdittgen-png.github.io/deskilo/#/reports?section=documents) et choisissez **Documents de l’espace**.
2. Touchez **Codes QR des espaces (PDF)**.
3. Choisissez **Taille de la carte**, **Taille du code QR** et **Informations sur la carte**, puis touchez **Enregistrer**.
4. Imprimez, découpez et collez chaque carte sur sa place.

**Bon à savoir**

- Il faut la fonctionnalité **Codes QR des espaces**.
- Scanner une carte ouvre la même feuille que celle de la borne.

**Voir aussi:** [Une tablette murale pour le pointage](#mode-borne--une-tablette-murale-pour-le-pointage)

<!-- anchor: user.workspace.export.excel -->
### Exporter les données (Excel)

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous voulez vos chiffres dans un tableur pour votre propre analyse.

**Étapes**

1. Ouvrez [Rapports](https://fdittgen-png.github.io/deskilo/#/reports?section=documents) et choisissez **Documents de l’espace**.
2. Touchez **Exporter les données (Excel)**.

**Bon à savoir**

- Il arrive sous forme d'un seul ZIP : un classeur avec un onglet pour les réservations, les paiements, les factures, les membres et le plan, un manifeste qui compte les lignes, et les fichiers stockés de l'espace.
- L'original de chaque facture électronique reçue se trouve inchangé, en XML ou en PDF, dans le dossier **e-invoices-received** du ZIP. Si l'un d'eux n'a pas pu être lu, le fichier **manifest.json** le nomme et dit pourquoi.
- Il faut la fonctionnalité **Export des données (Excel)** et l'autorisation d'exporter les données. C'est un export seulement : rien ne le relit.

**Voir aussi:** [Exporter l'espace (XML)](#exporter-lespace-xml)

<!-- anchor: user.workspace.sites -->
### Sites

**Public:** Propriétaire · Administrateur·rice

Vous gérez plus d'une adresse et voulez que chaque étage et chaque membre appartienne au bon site.

**Étapes**

1. Activez **Sites** dans [Fonctionnalités](https://fdittgen-png.github.io/deskilo/#/features).
2. Ouvrez [Sites](https://fdittgen-png.github.io/deskilo/#/settings/sites) et touchez **Ajouter un site**.
3. Remplissez **Nom du site**, **Rue et numéro**, **Code postal**, **Ville** et **Pays**. Le formulaire commence par l'adresse de votre entreprise : remplacez-la par celle du site. Seul le nom est obligatoire.
4. Enregistrez, puis choisissez les étages qui en font partie. **À partir de quand ?** demande le jour où l'étage change de site ; aujourd'hui est proposé.

**Bon à savoir**

- **Sites** n’a pas besoin de places : un studio ou un commerce qui a une deuxième adresse l’active aussi. Seule une activité avec des places a des niveaux à choisir.
- Le site par défaut porte l'adresse de l'espace. Le site d'attache d'un membre est l'adresse figurant sur ses documents.
- Un étage reste sur son site si deux baux en cours devaient alors couvrir le même lieu. Donnez d'abord au lieu un dernier jour dans l'un des baux : voir [Les lieux couverts par un bail](#les-lieux-couverts-par-un-bail).
- Ce qui précède ce jour reste à l'ancien site : ses coûts et ses réservations. **Sites précédents**, sous l'étage, nomme chacun avec ses jours.
- Un étage change de site aujourd'hui ou à un jour passé, jamais dans une période close des livres. Le refus indique le premier jour ouvert.
- **Connu depuis** signifie que le site d'avant ce jour n'a pas été enregistré. Les coûts d'un jour antérieur figurent au premier site connu.
- **Supprimer ce site** renvoie ses étages et ses membres au site par défaut.
- Un site qui est sa propre entité juridique peut porter son propre numéro d'immatriculation et de TVA.

<!-- anchor: user.people.overview -->
## Membres, formules et facturation

Ce chapitre s'adresse aux propriétaires et aux administrateurs facturation. Il suit l'argent de la personne jusqu'à la grille de prix : qui fait partie de votre espace et avec quelle formule, comment chaque formule est tarifée, ce que vous vendez d'autre, comment les membres vous paient, et les coûts que vous payez vous-même.

Dans ce chapitre :
- [Membres et forfaits](#membres-et-forfaits) : la liste, la page d'un membre et tout ce que vous pouvez régler pour une personne
- [Facturation](#paliers-tarifaires) : paliers tarifaires, niveaux d'abonnement, forfaits de jours et calendrier de facturation
- [Services et accessoires](#un-service) : les extras que vous vendez
- [Instructions de paiement et paiements en ligne](#moyens-de-paiement-et-instructions) : comment les membres vous paient
- [Dépenses programmées](#dépenses-programmées) : les coûts qui reviennent d'eux-mêmes

<!-- anchor: user.members.list -->
### Membres et forfaits

**Public:** Administrateur·rice · Propriétaire

Vous voulez voir qui fait partie de votre espace, avec quelle formule, et ouvrir n'importe quelle fiche pour en changer les réglages.

<p><img src="images/user-members-list.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Membres et forfaits](https://fdittgen-png.github.io/deskilo/#/members) depuis le menu.
2. Lisez chaque ligne : le nom, la part de la formule (ou **Sans abonnement**), le rôle, et un état quand il sort de l'ordinaire : **En attente**, **En pause** ou **Parti**.
3. Touchez une ligne pour ouvrir la [page du membre](#la-page-du-membre).

**Bon à savoir**

- Quand des personnes ont une formule complète que personne n'a choisie, une ligne au-dessus de la liste indique leur nombre et le coût mensuel de ces formules. **Les voir** les nomme ; **Retirer ces formules** met fin aux formules. Les mois déjà facturés restent inchangés.
- Quand des prestations ou des paiements d'une personne sans compte n'ont jamais été comptabilisés, une carte au-dessus de la liste indique leur nombre, la personne et le montant. **Tout comptabiliser** comptabilise exactement ce montant ; **Tout abandonner** ne comptabilise rien. Ce qu'une de vos règles de validation laisse à quelqu'un d'autre reste en attente, et un message dit de qui. Si quelque chose a changé depuis l'ouverture de la page, rien n'est comptabilisé et la carte affiche le nouveau montant.
- Une ligne affiche aussi des pastilles **max** et **à la fois** quand vous avez fixé une [limite de réservations](#limite-de-réservations) ou plus d'une [réservation simultanée](#réservations-simultanées).
- La liste ne montre aucune adresse e-mail ; vous trouvez une personne par son adresse et la lisez sur sa page. Sur un ordinateur, **Colonnes** au-dessus du tableau ajoute la colonne de l'e-mail, pour vous seul.
- Une tablette murale connectée en kiosque porte la mention **Appareil**, et une entreprise que vous gérez comme profil géré la mention **Entreprise**. Les filtres **Personnes**, **Appareils** et **Entreprises** au-dessus de la liste n'en montrent qu'une sorte à la fois.
- Selon les fonctionnalités activées, la barre du haut (des boutons-icônes avec info-bulle) propose **Notifier tous les admins**, **Ajouter un profil géré** et, pour les propriétaires, **Inviter un membre** et **Facturation**.
- Les administrateurs accèdent aussi à cet écran ; les commandes qui touchent à l'argent ou aux rôles restent au propriétaire.

**Voir aussi:** [Inviter un membre](#inviter-un-membre) · [Facturation](#paliers-tarifaires)

<!-- anchor: user.members.invite -->
### Inviter un membre

**Public:** Propriétaire

Vous voulez qu'une personne rejoigne votre espace.

**Étapes**

1. Dans [Membres et forfaits](https://fdittgen-png.github.io/deskilo/#/members), touchez **Inviter un membre**.
2. Partagez l'identifiant de l'espace ou son code QR, comme décrit dans [L'identifiant de l'espace](#lid-de-lespace).
3. Quand la personne demande à rejoindre l'espace, sa ligne apparaît avec **En attente**. Ouvrez-la et choisissez **Approuver l'adhésion** ou **Refuser l'adhésion**.

**Bon à savoir**

- Un refus vous permet d'ajouter un court commentaire.
- Tant que vous n'avez pas décidé, la personne n'a aucun accès à l'espace.

**Voir aussi:** [Membres en attente et en pause](#membres-en-attente-et-en-pause) · [Ajouter un profil géré](#ajouter-un-profil-géré)

<!-- anchor: user.members.managed -->
### Ajouter un profil géré

**Public:** Administrateur·rice · Propriétaire

Quelqu'un n'a pas encore de compte, mais vous voulez réserver, facturer et gérer à sa place. Vous créez un profil, vous le gérez vous-même, et vous le remettez à la personne quand elle rejoint l'espace.

<p><img src="images/user-members-managed.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans [Membres et forfaits](https://fdittgen-png.github.io/deskilo/#/members), touchez **Ajouter un profil géré**.
2. Renseignez l'identité de la personne et enregistrez. La page du membre porte alors une pastille **Géré**. Dans un espace qui réserve des places, **Formule** indique avec quoi la personne commence : **Aucune formule**, sauf si vous choisissez un niveau avec son prix par mois. Si la personne est peut-être déjà ici, le formulaire le dit : [Qui est déjà ici](#qui-est-déjà-ici).
3. Pour corriger les informations plus tard, ouvrez la page du membre et choisissez **Modifier l'identité**.
4. Quand la personne est prête, choisissez **Remettre à la personne**. Cela crée un code personnel lié à ce profil.
5. Vous avez changé d'avis avant l'utilisation du code ? Choisissez **Annuler la remise**.

**Bon à savoir**

- Si votre espace demande une approbation pour les changements de formule, une formule choisie ici l'attend aussi : jusque-là, la personne n'a pas de formule.
- Celui qui utilise le code reprend le profil, avec ses réservations, ses factures et son abonnement, dès que vous approuvez l'adhésion.
- Personne ne peut envoyer de message à un membre géré, puisque personne ne le lirait.
- La fonctionnalité doit être activée dans [Fonctionnalités](#un-interrupteur-de-fonctionnalité).

**Voir aussi:** [La page du membre](#la-page-du-membre)

<!-- anchor: user.members.already-here -->
### Qui est déjà ici

**Public:** Administrateur·rice · Propriétaire

Vous ajoutez une personne ou une entreprise que votre activité connaît peut-être déjà. Le formulaire le dit avant l'enregistrement, pour que personne ne figure deux fois dans vos listes.

**Étapes**

1. Remplissez le formulaire d'un nouveau client facturé, d'un profil géré, d'un client, d'un intervenant ou d'un fournisseur. Chaque fois que vous quittez un champ, DesKilo compare votre saisie avec les fiches de votre activité.
2. Lisez la ligne sous le champ. Elle dit qui est déjà ici, et à quel titre : « Sophie Martin est déjà ici : client depuis mars 2026, 3 factures ». **Probablement la même personne ou entreprise** figure au-dessus quand le numéro de TVA, le numéro d'immatriculation ou l'adresse e-mail correspond ; **Peut-être la même personne ou entreprise** quand le téléphone correspond, ou le nom et le code postal.
3. Si c'est la même, choisissez **Prendre cette fiche**. Vous continuez avec la fiche existante au lieu d'en créer une deuxième. Si la personne est ici à un autre titre, vous lui ajoutez le rôle qui manque.
4. Sinon, choisissez **C’est quelqu’un d’autre**. La ligne disparaît et, dès que vous enregistrez, DesKilo retient que ce ne sont pas les mêmes.

**Bon à savoir**

- Rien n'est fusionné : aucun des deux boutons ne réunit deux fiches. Pour réunir deux fiches qui existent déjà, voyez [Deux fiches d'une même personne](#deux-fiches-dune-même-personne).
- Quand seul le nom correspond, la ligne est petite et ne demande rien, car beaucoup de gens portent le même nom. Prenez la fiche si c'est la bonne, ou continuez simplement.
- La ligne ne vous arrête jamais : vous pouvez enregistrer sans répondre.
- Une entreprise pour laquelle la personne travaille peut-être, ou une personne qui est peut-être un contact de l'entreprise, est seulement nommée.
- Les lignes [d’un fichier que vous importez](#importer-des-données-dun-fichier) sont comparées de la même façon, et chacune dit qui est déjà ici.

**Voir aussi:** [Clients facturés](#clients-facturés) · [Ajouter un profil géré](#ajouter-un-profil-géré) · [Intervenants](#intervenants)

<!-- anchor: user.members.page -->
### La page du membre

**Public:** Administrateur·rice · Propriétaire

Vous voulez tout savoir d'une personne sur une seule page : qui elle est, ce qu'elle a réservé, comment la joindre, ce qu'elle doit, et chaque réglage que vous pouvez modifier.

<p><img src="images/user-members-page--top.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Touchez un membre dans [Membres et forfaits](https://fdittgen-png.github.io/deskilo/#/members).
2. Lisez le haut de la page : **En ce moment** montre les prochaines réservations, puis viennent les coordonnées et la situation financière.
3. Utilisez les boutons sous le nom pour une action rapide. Selon les fonctionnalités et vos droits, vous verrez certains de ceux-ci : **Messages**, **E-mail**, **Ajouter un service** ou **Envoyer l'accord financier**.
4. Allez à **Gérer** pour modifier les réglages de la personne, regroupés en **Adhésion**, **Règles de réservation**, **Facturation** et **Badges et accès**.

**Bon à savoir**

- Chaque ligne de réglage affiche sa valeur actuelle : il est rare qu'il faille l'ouvrir pour connaître la réponse.
- Votre propre page est plus courte : personne ne peut s'accorder des droits à soi-même.
- Si la page n'est pas activée pour votre espace, les mêmes actions apparaissent dans une liste quand vous touchez la ligne.
- **Rôles ici** montre ce que la personne est pour votre entreprise et permet d'ajouter un rôle ; voir [Rôles ici](#rôles-ici). Quand un membre part, ceux qui gèrent les membres sont informés des rôles qui restent sans lui.
- **En double ?** réunit deux fiches de la même personne ou société ; voir [Deux fiches d'une même personne](#deux-fiches-dune-même-personne).

**Voir aussi:** [Les actions sur le membre](#les-actions-sur-le-membre) · [Rôles et copropriétaires](#la-matrice-des-rôles)

<!-- anchor: user.members.roles-here -->
### Rôles ici

**Public:** Administrateur·rice · Propriétaire

Une personne peut être plusieurs choses pour votre entreprise : membre, client, enseignante, salariée, fournisseur. Vous voulez tout voir ensemble, ajouter un rôle sans ressaisir le nom, et mettre fin à l'un sans toucher aux autres.

**Étapes**

1. Ouvrez la [page du membre](#la-page-du-membre) ou la fiche d'un [client facturé](#clients-facturés) et cherchez **Rôles ici**. Chaque rôle a une ligne, avec ses dates quand elles sont connues ; touchez une ligne qui porte une flèche pour ouvrir la fiche.
2. Pour donner un rôle de plus à la personne, choisissez-le sous **Ajouter un rôle**. Le formulaire habituel s'ouvre, déjà rempli et lié à la personne.
3. Pour mettre fin à un rôle, allez là où il a toujours pris fin. Avant cela, la tâche nomme les rôles qui restent et, pour l'enseignement, le nombre de cours encore prévus.
4. Cochez un rôle de cette liste pour y mettre fin aujourd'hui aussi. Les cases sont vides au départ : ce que vous ne cochez pas reste tel quel.

**Bon à savoir**

- Vous ne voyez que les rôles que vous avez le droit de lire. **Ajouter un rôle** ne propose que ce qui manque, ce qui est activé et ce que vous pouvez donner.
- Un rôle ne donne ni accès à l'espace ni droit dans l'application.
- Qui enseigne ou est salarié est d'abord membre : ces deux rôles sont proposés sur la page d'un membre actif.
- Si un rôle coché ne peut pas prendre fin, il est nommé et vous pouvez réessayer. Ce qui a déjà pris fin le reste.
- Quand un membre part, sa fiche d'intervenant reste, sans lien avec la personne.

**Voir aussi:** [Mettre fin à une adhésion](#mettre-fin-à-une-adhésion) · [Emploi et salariés](#emploi-et-salariés)

<!-- anchor: user.members.two-records -->
### Deux fiches d'une même personne

**Public:** Administrateur·rice · Propriétaire

La même personne ou société figure deux fois dans vos listes, par exemple comme membre et comme client facturé. Vous voulez une seule fiche qui montre tout, sans modifier aucun document.

**Étapes**

1. Ouvrez l'une des deux : sa [page de membre](#la-page-du-membre), ou sa fiche parmi les [clients facturés](#clients-facturés). Sous **En double ?**, choisissez **Réunir avec une autre fiche**.
2. Choisissez la seconde fiche. Vous pouvez chercher parmi les membres, les anciens membres et les clients facturés ; ceux qui partagent un mot du nom viennent en premier.
3. Lisez **Ce qui diffère entre les deux**. Le nom, la société, l'adresse, le pays, le numéro de TVA, le numéro d'immatriculation, l'adresse e-mail, le téléphone et le moyen de paiement sont comparés. Ce que vous n'avez pas le droit de lire est nommé, mais pas montré.
4. Choisissez sous **Quelle fiche reste ?**. Cette fiche garde ses propres données. L'autre y est intégrée et garde aussi les siennes : rien n'y est supprimé. Un numéro de TVA ou d'immatriculation que la fiche qui reste n'a pas est repris de l'autre. Si la fiche qui reste a sa propre connexion et aucune donnée de facturation, le numéro reste où il est : seule cette personne remplit son profil. La séparation le retire, sauf s'il a été modifié depuis.
5. Lisez **Ce qui se passe**, puis choisissez **Réunir**. La fiche qui reste s'ouvre, avec une ligne pour celle qui y a été intégrée.

**Ce qui est transféré.** Ce qui est à venir passe à la fiche qui reste : cours à venir, cycles qui ont encore des cours, cartes avec des séances restantes, abonnements en cours, places réservées, brouillons de factures, de devis et de commandes, ainsi que les contacts, les autres adresses et les codes d'article.

**Ce qui reste avec l'ancienne fiche.** Les factures émises, les paiements, les cartes épuisées et les cours passés restent là où ils ont été inscrits. Vous les voyez avec ceux de la fiche qui reste, et son montant dû compte les deux. Une facture émise n'est jamais réécrite : elle garde son numéro, son nom et son adresse. Un paiement peut régler une facture de l'une ou de l'autre fiche, mais [Regrouper des factures en une seule](#regrouper-des-factures-en-une-seule) ne prend que les factures d'une fiche à la fois.

**Quand c'est refusé.** La page donne chaque raison. Si c'est possible dans l'autre sens, elle le dit.

- Vous avez choisi deux fois la même fiche, ou une fiche qui ne représente ni personne ni société : choisissez-en une autre. Si l'une est déjà réunie, choisissez la fiche qui l'a intégrée, ou séparez-la d'abord.
- Les deux ont leur propre connexion, l'une des deux enseigne ici ou l'une est salariée ici : les fiches restent séparées.
- La fiche intégrée possède la connexion ou est celle d'un membre : faites rester cette fiche. Vous pouvez aussi mettre d'abord fin à une adhésion.
- La fiche intégrée a un rôle avec des droits : retirez d'abord le rôle.
- L'une est votre propre fiche, a des dossiers que vous ne pouvez pas lire ou des données que vous ne voyez pas : demandez à une personne qui y a droit.
- Les numéros de TVA ou d'immatriculation diffèrent : corrigez celui qui est faux sur sa fiche.
- L'une est une personne, l'autre une société : si c'est la même, indiquez la société sur les deux fiches ou sur aucune.
- Les deux sont liées à une entreprise dans DesKilo : mettez d'abord fin à l'une des deux liaisons.
- Les deux sont inscrites au même cours, ou une place réservée ne va pas avec les réservations de la fiche qui reste : annulez l'une des deux ; une place peut aussi être déplacée.
- Quelque chose est encore en cours sur la fiche intégrée : une commande, un devis envoyé ou accepté, des frais sur aucune facture, une demande qui attend une décision, un paiement en cours ou une salle louée pour un jour à venir. Terminez-le d'abord.
- Un élément doit légalement rester inchangé : cette obligation doit d'abord prendre fin.
- L'application ne sait pas nommer la raison : mettez-la à jour et regardez à nouveau.

**Séparer à nouveau.** Sur la fiche qui reste, choisissez **Séparer à nouveau** dans la ligne de la réunion. L'autre redevient une fiche à part, et ce qui avait été transféré lui revient. Ce que vous avez ajouté depuis à la fiche qui reste y demeure. Si un élément transféré a été utilisé ou modifié, par exemple une carte, les deux restent réunies et la page le nomme.

**Bon à savoir**

- **Clients facturés** doit être activé, et il vous faut les droits **Gérer les membres** et **Gérer les clients facturés**. Qui gère seulement les membres voit les réunions, sans pouvoir les modifier.
- Aucune connexion, aucun rôle et aucun accès ne passe à l'autre fiche. Si quelqu'un avait [accès aux factures](#accès-par-compte-dun-client-facturé) de la fiche intégrée, cet accès prend fin, et la séparation ne le rétablit pas.
- La fiche intégrée n'est plus proposée dans les listes et les recherches. Un ancien lien vers elle dit qu'elle a été réunie, et **Aller à cette fiche** ouvre celle qui reste.
- Un e-mail au sujet d'une ancienne facture, comme un rappel, part à l'adresse e-mail de la fiche qui reste, si elle en a une.

**Voir aussi:** [Rôles ici](#rôles-ici) · [Clients facturés](#clients-facturés) · [Mettre fin à une adhésion](#mettre-fin-à-une-adhésion)

<!-- anchor: user.members.actions -->
### Les actions sur le membre

**Public:** Administrateur·rice · Propriétaire

Vous voulez savoir quel réglage se trouve où, et qui peut le modifier.

<p><img src="images/user-members-actions--membership.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez la [page d'un membre](#la-page-du-membre) et allez à **Gérer**.
2. Dans **Adhésion**, choisissez **Mettre l'adhésion en pause** ou **Réactiver l'adhésion**, réglez la [Copropriété](#copropriété), choisissez **Transformer en borne** ou **Mettre fin à l’adhésion** (voir [Mettre fin à une adhésion](#mettre-fin-à-une-adhésion)).
3. Dans **Règles de réservation**, réglez la [Limite de réservations](#limite-de-réservations), les [Réservations simultanées](#réservations-simultanées) et le [Traitement TVA](#traitement-tva) ; l'interrupteur **Réservations d'un espace entier** apparaît quand la fonctionnalité est activée.
4. Dans **Facturation**, réglez l'[Abonnement](#labonnement-dun-membre), [Quand les jours sont épuisés](#quand-les-jours-sont-épuisés) et la [Négociation tarifaire](#négociation-tarifaire).
5. Dans **Badges et accès**, ouvrez **Badges** pour délivrer ou révoquer les badges de la personne.

**Bon à savoir**

- Les changements de facturation et d'adhésion relèvent du propriétaire. Les administrateurs fixent les limites de réservation.
- Vous ne pouvez jamais modifier vos propres limites ni votre propre copropriété.
- La plupart de ces lignes ne sont proposées que pour les membres actifs.

**Voir aussi:** [Règles de réservation](#limite-de-réservations) · [Groupe Facturation](#labonnement-dun-membre)

<!-- anchor: user.members.pending -->
### Membres en attente et en pause

**Public:** Administrateur·rice · Propriétaire

Un nouvel arrivant attend votre décision, ou un membre fait une pause, et vous voulez que l'espace le traite en conséquence.

<p><img src="images/user-members-pending--membership.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez le membre dont la ligne indique **En attente**.
2. Sous **Adhésion**, choisissez **Approuver l'adhésion** pour laisser entrer la personne, ou **Refuser l'adhésion** pour la refuser.
3. Pour mettre un membre actif en suspens, ouvrez sa page et choisissez **Mettre l'adhésion en pause**.
4. Pour le faire revenir, choisissez **Réactiver l'adhésion**.

**Bon à savoir**

- La décision sur un nouveau membre peut aussi passer par les règles de validation, comme décrit dans [Règles de validation](#règles-de-validation-domaine-par-domaine).
- La mise en pause est réservée aux propriétaires et conserve tout l'historique.
- Un membre parti affiche **Parti** et ne peut pas être mis en pause.
- Une suspension et un changement de part comptent par mois entiers, à partir du premier mois dont le premier jour tombe à leur date ou après ; rien n'est calculé au prorata. Un mois déjà facturé garde ce que dit sa facture ; un changement compte à partir du premier mois pas encore facturé. Un mois suspendu dès son premier jour ne doit aucun abonnement et n'inclut aucune demi-journée ; une suspension qui commence le 15 laisse ce mois facturé en entier et libère le suivant. L'onglet **Formule** d'un membre liste les changements programmés, avec les mois facturés et libérés, et le premier relevé où figure un changement de part. Pour changer une formule, choisissez **Dès que possible** ou **À partir du premier d'un mois** ; une suspension prend le jour où elle commence et, s'il est connu, le jour **De nouveau actif le**. Avant d'appliquer, la tâche dit ce que le changement signifie en argent et combien de réservations tombent dans les mois libérés ; une date impossible est refusée avec la plus proche possible.

**Voir aussi:** [Inviter un membre](#inviter-un-membre)

<!-- anchor: user.members.leaving -->
### Mettre fin à une adhésion

**Public:** Administrateur·rice · Propriétaire

Quelqu'un quitte votre espace. Vous mettez fin à son adhésion et décidez si vous continuez à lui adresser des factures.

**Étapes**

1. Ouvrez la [page du membre](#la-page-du-membre), allez à **Gérer** et choisissez **Mettre fin à l’adhésion**. Il vous faut le droit de gérer les membres.
2. Lisez ce qui prend fin et ce qui reste. L'adhésion prend fin aujourd'hui : la personne ne peut plus ouvrir l'espace, y utiliser un badge ni réserver, et un changement de formule ou une pause prévus sont annulés. Les factures émises et les montants dus restent tels quels ; les réservations déjà faites restent jusqu'à ce que quelqu'un les annule.
3. Sous **Toujours client ?**, choisissez **Oui, garder comme client** pour continuer à facturer la personne sur la même fiche, ou **Non, plus client**. Oui est proposé quand une facture est encore ouverte ou une commande encore en cours, et la raison figure sous la question.
4. Choisissez **Mettre fin à l’adhésion**.

**Bon à savoir**

- **Le dernier mois est encore facturé.** Qui part est facturé pour le mois de son dernier jour : la formule qu'il avait le premier jour de ce mois, pour le mois entier, et l'utilisation telle que réservée. Qui part le premier d'un mois doit ce mois ; qui était en pause le premier ne doit que l'utilisation. Les mois suivants ne sont pas facturés. Une fois le mois terminé, la personne figure dans [Facturer le mois](#facturer-le-mois) jusqu'à ce qu'il soit facturé ; s'il manque des informations, la liste le dit.
- Avant cela, la tâche nomme les autres rôles que garde la personne ; voir [Rôles ici](#rôles-ici).
- La question est posée quand **Clients facturés** est activé et que vous pouvez gérer à la fois les membres et les clients facturés. Qui est déjà client le reste, et la tâche le dit. Un client n'a pas accès à l'espace et ne peut rien réserver.
- Si votre espace demande qu'un valideur confirme, la personne reste membre jusqu'à la décision. Votre choix attend avec la demande ; si elle est refusée, il est abandonné.
- Vous pouvez décider plus tard : sur la page de la personne partie, choisissez **Garder comme client**, ou **Reprendre comme client** quand sa fiche a été archivée. L'adhésion reste terminée. Ce n'est pas proposé si les données de la personne ont été effacées.
- Personne ne met fin ici à sa propre adhésion, et un propriétaire transmet d'abord l'espace.

**Voir aussi:** [Clients facturés](#clients-facturés) · [Membres en attente et en pause](#membres-en-attente-et-en-pause)

<!-- anchor: user.members.subscription -->
### L'abonnement d'un membre

**Public:** Propriétaire

Vous voulez fixer la part des jours du mois à laquelle un membre a droit. La part détermine le palier tarifaire, et le palier fixe le prix mensuel.

<p><img src="images/user-members-subscription.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez la page du membre, allez à **Facturation** et touchez **Abonnement**.
2. Choisissez **Sans abonnement**, l'un des niveaux que vous proposez, ou saisissez un nombre dans **Personnalisé (1–100)**.
3. Touchez un niveau pour l'appliquer, ou **Enregistrer** pour une valeur personnalisée.

**Bon à savoir**

- Les niveaux proposés sont ceux que vous avez choisis dans [Niveaux d'abonnement](#niveaux-dabonnement).
- En tant que propriétaire, vous pouvez toujours saisir une valeur personnalisée.
- **Sans abonnement** convient aux visiteurs qui achètent des carnets. Il ne se combine pas avec le paiement à l'usage : choisissez d'abord un bloc ou un forfait.

**Voir aussi:** [Paliers tarifaires](#paliers-tarifaires) · [Quand les jours sont épuisés](#quand-les-jours-sont-épuisés)

<!-- anchor: user.members.overage-policy -->
### Quand les jours sont épuisés

**Public:** Propriétaire

Vous voulez décider ce qui se passe quand un membre a utilisé tout son quota mensuel.

<p><img src="images/user-members-overage-policy.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez la page du membre, allez à **Facturation** et touchez **Quand les jours sont épuisés**.
2. Choisissez **Bloquer toute réservation**, **Facturer le dépassement (à l'usage)** ou **Exiger l'achat d'un forfait**.

**Bon à savoir**

- Le paiement à l'usage est grisé pour un membre sans abonnement, car il lui permettrait de réserver gratuitement.
- Le prix du dépassement vient du [palier tarifaire](#dépassement) ; les forfaits viennent des [Forfaits de jours](#forfaits-de-jours).

**Voir aussi:** [L'abonnement d'un membre](#labonnement-dun-membre)

<!-- anchor: user.members.reservation-limit -->
### Limite de réservations

**Public:** Administrateur·rice · Propriétaire

Vous voulez plafonner le nombre total de réservations ouvertes qu'un membre peut détenir.

<p><img src="images/user-members-reservation-limit.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez la page du membre, allez à **Règles de réservation** et touchez **Limite de réservations**.
2. Touchez **Sans limite**, une valeur prédéfinie (1, 2, 3, 5 ou 10), ou saisissez un nombre dans **Personnalisé (1–100)**.
3. Touchez **Enregistrer** pour un nombre personnalisé.

**Bon à savoir**

- La limite compte toutes les réservations ouvertes, quelle que soit leur date. Ce n'est pas la même chose que les [réservations simultanées](#réservations-simultanées), qui comptent les chevauchements.
- La liste affiche **max** et le nombre à côté du membre.
- Vous ne pouvez pas fixer votre propre limite.

**Voir aussi:** [Limites de réservation](#limites-de-réservation)

<!-- anchor: user.members.simultaneous -->
### Réservations simultanées

**Public:** Administrateur·rice · Propriétaire

Vous voulez autoriser un membre à détenir des réservations qui se chevauchent dans le temps, par exemple deux places à la fois.

<p><img src="images/user-members-simultaneous.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez la page du membre, allez à **Règles de réservation** et touchez **Réservations simultanées**.
2. Choisissez **Par défaut de l'espace**, ou un nombre : 1, 2, 3 ou 5.

**Bon à savoir**

- **Par défaut de l'espace** suit le nombre fixé dans [Disponibilité](#règles-de-réservation) ; un signifie une place à la fois.
- Ce n'est pas la même chose que la [limite de réservations](#limite-de-réservations), qui compte toutes les réservations ouvertes.
- Vous ne pouvez pas fixer la vôtre.

**Voir aussi:** [Règles de réservation](#règles-de-réservation)

<!-- anchor: user.members.vat-treatment -->
### Traitement TVA

**Public:** Administrateur·rice · Propriétaire

Vous voulez indiquer à l'app qui est ce membre au regard de la TVA, pour que ses factures portent la bonne taxe.

<p><img src="images/user-members-vat-treatment.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez la page du membre, allez à **Règles de réservation** et touchez **Traitement TVA**.
2. Choisissez **Automatique**, **TVA nationale**, **Autoliquidation**, **Hors UE** ou **Acheteur exonéré**.
3. Pour **Acheteur exonéré**, saisissez le **Motif d'exonération (imprimé sur la facture)**.
4. Touchez **Enregistrer**.

**Bon à savoir**

- **Automatique** applique le lieu de prestation : un poste, un bureau ou une salle porte votre TVA pour tout client ; seule une prestation générale (voir [Lieu de prestation d'un service](#lieu-de-prestation-dun-service)) est autoliquidée par une entreprise d'un autre pays de l'UE, ou hors champ pour une entreprise hors de l'UE. Un consommateur paie votre TVA où qu'il vive. La boîte de dialogue montre ce que le traitement choisi fait de chaque type de ligne.
- **Autoliquidation** ne convient qu'à un membre qui achète des services non rattachés aux locaux : elle s'applique à toutes les lignes.
- Le même groupe propose **Qualité du client** (**Professionnel**, **Consommateur** ou **Non précisée**), qui détermine les clauses de paiement qu'une facture imprime. Elle demande le droit d'émettre des factures.
- **Autoliquidation**, **Hors UE** et **Acheteur exonéré** sont enregistrés, mais les factures de ces membres ne peuvent pas encore être émises dans l'app : elles sont émises hors de l'app avec votre comptable.
- La fonctionnalité **TVA selon le client** doit être activée pour que la ligne Traitement de la TVA apparaisse, pour les administrateurs et les propriétaires ; les taux se règlent dans [Taux de TVA](#définir-les-taux).

**Voir aussi:** [Régime de TVA](#régime-de-tva)

<!-- anchor: user.members.negotiation -->
### Négociation tarifaire

**Public:** Administrateur·rice facturation · Propriétaire

Vous avez convenu avec un membre d'un prix différent de votre tarif, et vous voulez l'enregistrer comme un accord plutôt que de saisir par-dessus le tarif.

<p><img src="images/user-members-negotiation.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez la page du membre, allez à **Facturation** et touchez **Négociation tarifaire**.
2. Lisez le tableau : la première ligne est l'**Abonnement mensuel**, avec ce que le membre paie actuellement et le nouveau prix à côté. **Ajouter un service** apporte une ligne pour un service ou un forfait, et **Ajouter** une ligne pour **Dépassement par demi-journée** ou **Remise sur les suppléments**. Ne changez que les prix qui diffèrent ; l'**Occupation** se trouve au-dessus du tableau.
3. Ajoutez une **Note** si c'est utile.
4. Touchez **Proposer pour validation**.

**Bon à savoir**

- Une ligne égale au tarif ne propose rien. Ce qui est convenu aujourd'hui revient sous forme de lignes, avec le tarif à côté. Le nouvel abonnement mensuel figure au-dessus du bouton.
- L'accord attend sa validation avant de s'appliquer, comme décrit dans [Règles de validation](#règles-de-validation-domaine-par-domaine).
- Un seul accord vaut pour un mois entier : le dernier confirmé parmi ceux qui avaient commencé au premier jour du mois. Un accord ultérieur prend le relais à partir de son propre premier mois, avec son taux d'occupation ; les mois précédents gardent le leur. Le relevé et la facture d'un mois comptent la même chose.
- Tant qu'un prix proposé attend, les prix du membre indiquent ce qui a été proposé, depuis quand et **En attente de :** avec les noms. **Retirer** reprend votre propre proposition. Si vous êtes le propriétaire et que personne d'autre ne peut décider, **Décider vous-même** la règle, et c'est enregistré.
- Une fois actif, le membre le voit sur sa page financière, avec **Qui peut voir ceci**. Les personnes qui peuvent seulement consulter les négociations le voient en **Lecture seule**.

**Voir aussi:** [Paliers tarifaires](#paliers-tarifaires)

<!-- anchor: user.members.co-ownership -->
### Copropriété

**Public:** Propriétaire

Vous voulez que quelqu'un partage la propriété avec vous, ou la reprenne si vous partez.

<p><img src="images/user-members-co-ownership.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez la page du membre, allez à **Adhésion** et touchez **Copropriété**.
2. Choisissez **Aucune copropriété**, **Copropriétaire actif**, ou **Successeur**.
3. Pour faire d'un copropriétaire un propriétaire à part entière tout de suite, choisissez **Promouvoir propriétaire maintenant**.

**Bon à savoir**

- Un copropriétaire actif a dès maintenant les permissions de propriétaire, et reprend automatiquement la place si vous partez.
- Un successeur devient propriétaire quand il est promu ou quand le propriétaire part.
- La ligne affiche **Copropriétaire** ou **Successeur** dans la liste des membres.
- Elle demande que la fonctionnalité **Copropriétaires** soit activée, et vous ne pouvez pas modifier votre propre copropriété.

**Voir aussi:** [La matrice des rôles](#la-matrice-des-rôles)

<!-- anchor: user.money.billing.fee-bands -->
### Paliers tarifaires

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez fixer le prix de vos formules : ce que coûte un mois pour chaque part des jours, et ce que coûte une demi-journée en plus.

**Sans places**, la page demande un seul montant : **Tarif mensuel**, ce qu'un membre paie chaque mois. Il n'y a alors ni parts ni niveaux d'abonnement. **Forfaits de jours** et le prix d'une demi-journée supplémentaire n'apparaissent que là où l'on réserve des places. Une entreprise qui a déjà plusieurs paliers garde son tableau.

<p><img src="images/user-money-billing-fee-bands--bands.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Facturation](https://fdittgen-png.github.io/deskilo/#/billing) depuis le menu.
2. Sous **Paliers tarifaires**, le tableau montre la plage, l'abonnement mensuel et le dépassement de chaque palier. Touchez un palier pour régler **Jusqu'à %**, **Abonnement mensuel** et **Dépassement** à côté du tableau, puis touchez **Appliquer**.
3. Touchez **Ajouter un palier** pour scinder le dernier palier. Pour retirer un palier, ouvrez-le et touchez **Supprimer le palier**.
4. Si vous facturez la TVA, choisissez le **Taux de TVA** auquel le tarif est taxé. Il est enregistré avec la page. Une entreprise non assujettie à la TVA n'est interrogée sur aucun taux, nulle part.
5. Touchez **Enregistrer** pour enregistrer les paliers.

**Bon à savoir**

- Chaque ligne commence où la précédente se termine, et la dernière se termine toujours à 100 %. Si les paliers ne s'additionnent pas, l'écran affiche « Les paliers doivent croître et se terminer à 100 %. »
- Les prix sont TTC : la TVA est comprise, lorsque votre espace en facture.
- Retirer un palier fusionne sa plage avec celle d'avant.

**Voir aussi:** [L'abonnement d'un membre](#labonnement-dun-membre) · [Niveaux d'abonnement](#niveaux-dabonnement)

<!-- anchor: user.money.billing.band-to -->
#### Jusqu'à %

Le haut du palier, de 1 à 100. Le palier suivant commence où celui-ci se termine : un pourcentage tombe donc toujours dans un seul palier. Le dernier palier est fixé à 100.

<!-- anchor: user.money.billing.band-fee -->
#### Abonnement mensuel

Ce que coûte un mois dans ce palier. Quand vous facturez la TVA, la ligne affiche la part de TVA comprise.

<!-- anchor: user.money.billing.band-overage -->
#### Dépassement

Le prix d'une demi-journée au-delà du quota, pour les membres dont la règle est le paiement à l'usage.

<!-- anchor: user.money.billing.levels -->
### Niveaux d'abonnement

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez choisir les pourcentages que vous proposez quand vous donnez une formule à quelqu'un.

<p><img src="images/user-money-billing-fee-bands--levels.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans [Facturation](https://fdittgen-png.github.io/deskilo/#/billing), repérez **Niveaux d'abonnement**.
2. Le tableau liste les niveaux proposés (25 %, 50 %, 75 %, 100 %) et les vôtres. Touchez un niveau proposé pour l'offrir ou non, puis touchez **Appliquer**.
3. Pour ajouter le vôtre, touchez **Ajouter un niveau**, saisissez un nombre dans **Niveau (1–100)** et touchez à nouveau **Ajouter un niveau**.
4. Touchez **Enregistrer**.

**Bon à savoir**

- Une entreprise sans places, où tout le monde paie la même chose, n'a pas de niveaux : elle fixe un seul [Tarif mensuel](#paliers-tarifaires).
- Les niveaux que vous retenez sont ceux proposés dans l'[Abonnement](#labonnement-dun-membre) d'un membre.
- Pour retirer un niveau que vous avez ajouté, ouvrez-le et touchez **Retirer le niveau**.

**Voir aussi:** [Paliers tarifaires](#paliers-tarifaires)

<!-- anchor: user.money.billing.level-value -->
#### Valeur du niveau

Un pourcentage de 1 à 100 : la part des jours du mois que la formule inclut.

<!-- anchor: user.money.billing.custom-level -->
#### Autoriser une valeur négociée

L'interrupteur **Autoriser une valeur libre négociée** est enregistré avec les niveaux. En tant que propriétaire, vous pouvez toujours saisir un pourcentage personnalisé dans l'**Abonnement** d'un membre, quel que soit l'état de cet interrupteur.

<!-- anchor: user.money.billing.packages -->
### Forfaits de jours

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez vendre des blocs de jours aux membres qui épuisent leur quota.

<p><img src="images/user-money-billing-fee-bands--packages.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans [Facturation](https://fdittgen-png.github.io/deskilo/#/billing), repérez **Forfaits de jours**. Le tableau montre les jours, le prix et le taux de TVA de chaque forfait, et un interrupteur. Touchez un forfait pour le corriger à côté du tableau.
2. Désactivez un forfait pour arrêter de le vendre, ou activez-le pour le vendre à nouveau.
3. Pour créer un forfait, suivez [Nouveau forfait](#nouveau-forfait).

**Bon à savoir**

- **Forfaits de jours** n'apparaît que là où l'on réserve des places.
- Les membres dont la règle est **Exiger l'achat d'un forfait** achètent ceux-ci quand leurs jours sont épuisés.
- Un forfait déjà vendu conserve son prix, ses jours et son taux. Pour les changer, désactivez-le et ajoutez-en un nouveau.

**Voir aussi:** [Quand les jours sont épuisés](#quand-les-jours-sont-épuisés)

<!-- anchor: user.money.billing.package-new -->
### Nouveau forfait

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez ajouter un bloc de jours à votre grille de prix.

<p><img src="images/user-money-billing-fee-bands--new.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans [Facturation](https://fdittgen-png.github.io/deskilo/#/billing), sous **Forfaits de jours**, touchez **Ajouter un forfait**. Saisissez le nom, les jours et le prix.
2. Si vous facturez la TVA, choisissez son **Taux de TVA**.
3. Touchez **Ajouter un forfait** pour l'ajouter.

**Bon à savoir**

- Le forfait est en vente dès qu'il apparaît, activé.
- Lorsque la fonctionnalité des carnets est activée, un tableau **Carnets** se trouve en dessous. Touchez un carnet pour le corriger, ou ajoutez-en un de la même façon.
- Pour vendre un carnet, ouvrez la page du membre et touchez **Vendre un carnet**. Choisissez-le dans la liste, qui montre son prix TTC et sa durée de validité ; le bouton nomme le montant avant que vous ne le touchiez.

**Voir aussi:** [Forfaits de jours](#forfaits-de-jours)

<!-- anchor: user.money.billing.package-name -->
#### Nom du forfait

Ce que les membres voient à l'achat, et ce que dit la ligne de facture.

<!-- anchor: user.money.billing.package-days -->
#### Jours du forfait

Combien de jours le forfait accorde, un ou plus.

<!-- anchor: user.money.billing.package-price -->
#### Prix du forfait

Le prix de l'ensemble du forfait, TTC. La ligne affiche les jours, le prix et, quand la TVA s'applique, la TVA comprise.

<!-- anchor: user.money.billing.schedule -->
### Calendrier de facturation

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez choisir quand partent les deux factures automatiques : l'abonnement avant le mois, et la consommation du mois après.


**Étapes**

1. Ouvrez [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=payments) et le groupe **Paiements et facturation**.
2. Touchez **Calendrier de facturation**.
3. Sous **Abonnement, à l’avance**, activez ou désactivez **Émettre automatiquement** et choisissez **Jours avant le début du mois**. La ligne en dessous indique la date obtenue.
4. Sous **Le mois qui vient de finir**, activez ou désactivez **Émettre automatiquement**. Activez **Même s’il n’y a rien à payer** pour envoyer un document à zéro.
5. Touchez **Enregistrer**.

**Bon à savoir**

- Chaque moitié demande que sa fonctionnalité soit activée dans [Fonctionnalités](#un-interrupteur-de-fonctionnalité) : « Factures d'abonnement » et « Factures de fin de mois ».
- La facture d'abonnement peut donc porter sur un mois qui n'a pas encore commencé.
- Les factures partent la nuit, d’elles-mêmes. Une nuit où le passage n’a pas eu lieu est rattrapée tant que le mois dure. Rien n’est émis pour les mois d’avant : facturez-les vous-même dans [L'écran Facturation](#lécran-facturation).
- Sous les jours, vous lisez quand le dernier passage a eu lieu, combien de factures il a émises et combien il n’a pas pu émettre. Touchez ce nombre, ou **Voir les raisons**, pour voir pour qui et pourquoi. Le passage suivant réessaie.
- La même liste nomme les dépenses prévues qui n’ont pas été saisies et les passages qui ont échoué. Vous ne voyez les dépenses prévues que si vous pouvez voir les dépenses.

**Voir aussi:** [Règles de rappel](#règles-de-relance) · [Paliers tarifaires](#paliers-tarifaires)

<!-- anchor: user.money.services.overview -->
### Un service

**Public:** Propriétaire · Administrateur·rice facturation

Vous vendez autre chose qu'une place : un casier, de l'impression, du café. Vous le listez une fois et l'ajoutez au mois d'un membre en un geste.

<p><img src="images/user-money-services-overview.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Services](https://fdittgen-png.github.io/deskilo/#/services) depuis le menu.
2. Touchez un service pour le modifier, ou le bouton plus pour créer un **Nouveau service**.
3. Renseignez le [Nom](#nom-du-service), le [Prix](#prix-du-service) et, quand vous facturez la TVA, le **Taux de TVA**.
4. Touchez **Enregistrer**.

**Bon à savoir**

- Un service n'est jamais supprimé, seulement désactivé, car des factures s'y réfèrent.
- Si quelqu'un d'autre a modifié le même champ d'un service pendant que vous l'aviez ouvert, rien n'est écrasé : le formulaire indique sous le champ ce qui est enregistré maintenant et ce que vous avez vu, et vous prenez cette valeur ou gardez la vôtre.
- Un service issu d'un stock indique combien il en reste, ou **Épuisé**.
- Pour en enregistrer un pour un membre, utilisez **Ajouter un service** sur sa page. Choisissez le service et la quantité ; le bouton nomme le montant. Le mois est celui en cours ; **Un autre mois** permet de revenir en arrière.
- **Afficher sur notre page publique** : la page publique, sa fiche dans Découvrir et la recherche par service reprennent les 12 premiers services publics, dans l'ordre de la liste des services (catégorie, puis nom). La liste indique combien de services sont publics et signale ceux que la page n'affiche pas.
- **Conditions de comparaison** : une fois un service public, indiquez par quoi son prix s'entend, ce qu'il propose, pour combien de personnes, qui peut en bénéficier et les frais en plus. Les visiteurs ne comparent son prix avec celui d'un autre lieu que si chacune de ces conditions est indiquée, dans la même devise ; une condition laissée à **Non indiqué** présente le service seul, jamais classé.

**Voir aussi:** [Accessoires](#accessoires) · [La page du membre](#la-page-du-membre)

<!-- anchor: user.money.services.name -->
#### Nom du service

Ce que dit la ligne de facture. Renommez-le et seuls les nouveaux documents changent.

<!-- anchor: user.money.services.price -->
#### Prix du service

Le prix d'une unité, TTC : le membre paie exactement cette somme, TVA comprise. Le **Taux de TVA** décide seulement quelle part en est de la taxe.

<!-- anchor: user.money.services.supply -->
#### Lieu de prestation d'un service

Où la TVA de ce service est due. **Rattaché aux locaux**, la valeur par défaut d'une activité qui réserve des espaces, garde votre TVA pour tout client : un poste, un bureau, une salle et ce qui s'utilise sur place sont imposés là où se trouve l'immeuble. Choisissez **Prestation générale (non rattachée aux locaux)** uniquement pour ce qui n'est pas lié à l'immeuble, comme le traitement du courrier ou la domiciliation : pour une entreprise d'un autre pays de l'UE, cette ligne est alors autoliquidée, et pour une entreprise hors de l'UE elle est hors champ ; un consommateur paie toujours votre TVA. Chaque prestation enregistrée garde le choix en vigueur à ce moment. Une activité qui ne réserve aucun espace commence au contraire un nouveau service comme prestation générale, une valeur par défaut que vous confirmez : chaque choix de la liste indique comment il est imposé. Un service existant garde sa classe quand vous activez ou désactivez la réservation d'espaces. Le champ apparaît quand vous facturez la TVA et que la fonctionnalité **Lieu de prestation par service** est activée, ou quand votre activité ne réserve aucun espace. Il se trouve derrière **Plus**, dont la ligne indique le choix actuel.

<!-- anchor: user.money.services.active -->
#### Actif

Quand vous modifiez un service, l'interrupteur **Actif** décide s'il peut encore être vendu. Désactivez-le pour ce qui est arrêté ; la liste le grise et écrit **Inactif**.

<!-- anchor: user.money.services.session -->
#### Proposée en séance

Avec la fonction **Cours et rendez-vous** active, **Proposée en** dit si la prestation est **Un cours collectif**, **Un rendez-vous** ou **Un cycle**, ou **Pas une séance**. Le type d'entreprise décide laquelle vient en premier : un **Studio** propose d'abord **Un cours collectif**, un **Cabinet** ou un **Salon** **Un rendez-vous**. Une séance a une durée, et la **Capacité habituelle** va de 1 à 1000. **Niveau**, **Type de salle** et **Donnée en ligne** sont facultatifs. Une façon de proposer que cette version ne connaît pas s'affiche **Proposée autrement** et reste telle quelle. Une nouvelle prestation commence par cette façon ; choisissez-en une autre dans la liste. **Niveau** et **Type de salle** se choisissent parmi ceux déjà utilisés, avec **Nouveau niveau** et **Nouveau type** en fin de liste ; **Toutes les salles** n’en demande aucun. Quand aucune salle en service n’est de ce type, la prestation le dit, dans la liste et dans son formulaire, avec **Choisir un type de salle** : un rendez-vous ne peut alors pas être réservé, un cours peut toujours être planifié sans salle.

Un cours collectif du planning coûte ce que coûte sa prestation, TVA comprise : une carte, un abonnement ou un essai paie la place. Un nouveau prix vaut pour les cours à venir que personne n'a réservés ; un cours réservé garde le prix auquel il a été réservé. Un cours à 0 est gratuit, et une séance d'un cycle n'a pas de prix à elle. Qui réserve lit ce prix à côté du cours, avec son taux de TVA, ou que sa carte le couvre. Les places encore impayées figurent dans **Ce qui vous attend** pour qui gère la facturation.

Avec la fonction **Cours sur demande** active, un cours ou un cycle a aussi une **Manière de participer** : **Comme le fixe l’entreprise** (le réglage Cours : manière de participer, **Réserver une place** sauf si vous le changez), **Réserver une place** ou **Sur demande**. Sur demande, une personne envoie une demande et qui réserve pour tous l’accepte ou la refuse ; une demande acceptée réserve la place en vérifiant de nouveau les règles du cours, et une demande en attente ne retient aucune place. Un rendez-vous se réserve toujours. Les réglages disent quand les demandes se clôturent avant le début (24 heures sauf si vous le changez), la longueur du message d’une demande, qui décide (aussi l’intervenant, pour ses séances, si vous le souhaitez) et ce que fait l’acceptation quand le cours est complet.

<!-- anchor: user.money.services.promotion -->
#### Promotion

Avec la fonction **Prix promotionnels** active, une prestation ou un article peut porter un **Prix promotionnel**, avec un **Premier jour** et un **Dernier jour**, tous deux facultatifs : vide, il n’y a pas de limite de ce côté. Tant que la date de votre entreprise est entre les deux, la caisse facture le prix promotionnel, une ligne de devis ou de facture choisie dans le catalogue le prend, et une étiquette de prix l’affiche avec le prix normal au-dessus, barré. Une remise à la caisse se calcule sur le prix promotionnel. Le prix promotionnel est supérieur à zéro et inférieur au prix normal, et le dernier jour tombe le premier jour ou après ; un prix normal abaissé en dessous est refusé. Un ticket ou une facture garde le prix facturé : une correction rembourse ce prix, la promotion terminée ou non. Videz le prix promotionnel pour mettre fin à une promotion.

<!-- anchor: user.money.accessories -->
### Accessoires

**Public:** Administrateur·rice · Propriétaire

Vous louez du matériel avec une place, comme un écran ou une chaise, et vous facturez un supplément par demi-journée.

<p><img src="images/user-money-accessories-edit.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Accessoires](https://fdittgen-png.github.io/deskilo/#/accessories) depuis le menu.
2. Touchez un accessoire, ou le bouton plus pour **Nouvel accessoire**.
3. Renseignez **Libellé** et **Supplément par demi-journée** ; choisissez le **Taux de TVA** si votre espace facture la TVA.
4. Désactivez **Actif** pour ne plus le proposer, puis touchez **Enregistrer**.

**Bon à savoir**

- La liste affiche chaque supplément comme un montant « par demi-journée », ou **Sans supplément**.
- Comme les services, les accessoires sont désactivés, jamais supprimés.
- La fonctionnalité doit être activée dans [Fonctionnalités](#un-interrupteur-de-fonctionnalité).

**Voir aussi:** [Un service](#un-service)

<!-- anchor: user.money.payments.methods -->
### Moyens de paiement et instructions

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez que les membres sachent comment vous payer par virement ou par portefeuille électronique, sans devoir leur envoyer les coordonnées à chaque fois.

<p><img src="images/user-money-payments-methods.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Instructions de paiement](https://fdittgen-png.github.io/deskilo/#/payment-methods) depuis le menu.
2. Renseignez ce qui s'applique : **IBAN**, **Nom de la banque**, **Numéro de compte**, le code banque, **BIC / SWIFT**.
3. Ajoutez les portefeuilles que vous acceptez : **Lien ou identifiant PayPal.me**, **Numéro de téléphone Wero**, **Numéro de téléphone ou identifiant Lydia**, **Wisetag ou lien de paiement Wise**.
4. Ajoutez une **Indication de référence de paiement** si les membres doivent rappeler quelque chose.
5. Touchez **Enregistrer**.

**Bon à savoir**

- Les membres voient ces coordonnées sur un relevé impayé. Laissez tout vide pour ne rien afficher.
- Le champ du code banque porte le nom en usage dans votre pays : sort code, routing number ou code banque.
- Il s'agit d'un paiement manuel. Pour laisser les membres payer par carte dans l'app, voir [Le prestataire de paiement](#le-prestataire-de-paiement).

**Voir aussi:** [Identifiants du prestataire](#identifiants-du-prestataire)

<!-- anchor: user.money.payments.provider -->
### Le prestataire de paiement

**Public:** Propriétaire

Vous voulez que les membres règlent une facture en cours en ligne, sur votre propre compte chez le prestataire.

<p><img src="images/user-money-payments-provider.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Activez la fonctionnalité de paiements en ligne dans [Fonctionnalités](#un-interrupteur-de-fonctionnalité).
2. Ouvrez [Paiements en ligne](https://fdittgen-png.github.io/deskilo/#/payment-config) depuis le menu.
3. Repérez le prestataire que vous utilisez : **PayPal**, **Carte bancaire (Stripe)**, **Mollie — iDEAL, Bancontact…** ou **Wero (via Mollie)**.
4. Renseignez ses clés, comme décrit dans [Identifiants du prestataire](#identifiants-du-prestataire), et touchez **Enregistrer**.
5. Vérifiez que la carte indique **Configuré**.

**Bon à savoir**

- Chaque prestataire est une carte distincte avec une pastille d'état, **Configuré** ou **Non configuré**.
- Wero est payé via Mollie : saisissez la même clé API Mollie et la même URL de retour sur la carte Wero que sur la carte Mollie.
- Les prestataires prélèvent leurs propres frais. Le virement manuel reste gratuit.
- **Retirer** efface un prestataire.

**Voir aussi:** [Moyens de paiement](#moyens-de-paiement-et-instructions)

<!-- anchor: user.money.payments.credentials -->
#### Identifiants du prestataire

Les clés viennent du tableau de bord du prestataire : **Client ID**, **Secret**, **Environnement**, **ID du webhook** et **URL de retour** pour PayPal ; **Clé secrète**, **Secret de signature du webhook** et **URL de retour** pour Stripe ; **Clé API** et **URL de retour** pour Mollie et Wero. Gardez les clés de test et de production séparées : toutes les clés que vous saisissez doivent appartenir au même mode.

Un espace réel n'encaisse qu'avec des clés de production : avec des clés de test, le paiement en ligne d'un membre est refusé. Pour Stripe, le point de terminaison du webhook écoute aussi **charge.dispute.created** et **charge.refunded** : un paiement que le prestataire annule (un remboursement ou une contestation) est alors marqué annulé, et vous corrigez le solde du membre. Tant qu'une personne qui voit les finances ne l'a pas marqué **Examiné** sous **Annulés par le prestataire** sur l'écran des paiements, l'aperçu indique combien d'annulations attendent.

Une installation qui ne fait que répéter les paiements peut définir `DESKILO_ALLOW_TEST_PAYMENTS=true` dans l'environnement de ses fonctions : les commandes s'ouvrent alors avec des clés de test et les événements en mode test sont traités ; ce réglage ne doit jamais être défini sur une installation qui encaisse de vrais paiements.

Les secrets sont stockés sur le serveur et ne sont plus jamais affichés. Un secret enregistré indique **Défini — laisser vide pour conserver** ; saisissez une nouvelle valeur pour le remplacer.

<!-- anchor: user.money.expenses.schedule -->
### Dépenses programmées

**Public:** Membre · Administrateur·rice · Propriétaire

Vous payez quelque chose qui revient, comme internet ou l'électricité. Vous la décrivez une fois et l'app vous présente chaque échéance.

<p><img src="images/user-money-expenses-schedule.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Finances](https://fdittgen-png.github.io/deskilo/#/money) et la face **Paiements**.
2. Touchez **Dépenses programmées**. Les programmations existantes affichent leur montant, leur règle, leur état et leur prochaine date.
3. Touchez **Programmer une dépense récurrente** et remplissez le formulaire, comme décrit dans [Quoi](#quoi) et les champs qui suivent.
4. Touchez **Programmer**.

**Bon à savoir**

- Une nouvelle programmation est **En attente de validation** jusqu'à ce que les validateurs la confirment, puis **Active**. Elle peut aussi finir **Rejetée** ou **Terminée**.
- Chaque échéance vous est ensuite présentée avant de compter : confirmez-la au montant validé, ou à un autre montant avec une explication, qui est validé à nouveau.
- Touchez **Terminer cette programmation** pour en arrêter une. Les programmations terminées sont listées sous **Terminées et refusées**.
- Si vous pouvez saisir les factures fournisseur, le formulaire demande **Qui paie**. **Je l'avance et suis remboursé** est la programmation décrite ici. **L'entreprise paie le fournisseur** crée à la place un contrat de l'entreprise, que personne ne valide et dont les factures sont approuvées : voir [Coûts récurrents](#coûts-récurrents).
- La fonctionnalité doit être activée dans [Fonctionnalités](#un-interrupteur-de-fonctionnalité).

**Voir aussi:** [Règles de validation](#règles-de-validation-domaine-par-domaine)

<!-- anchor: user.money.expenses.what -->
#### Quoi

<p><img src="images/user-money-expenses-what.fr.b8fa17aa9.jpg" width="280"></p>

Le nom que porte chaque occurrence, par exemple Internet. Écrivez-le comme vous voulez le relire plus tard. **Montant** est ce que coûte une occurrence, et **Description** est un texte facultatif pour la personne qui valide.

<!-- anchor: user.money.expenses.amount -->
#### Montant

Ce que coûte une occurrence, dans la devise de votre espace. Un montant différent à la confirmation demande une explication et est validé à nouveau.

<!-- anchor: user.money.expenses.description -->
#### Description

Texte facultatif pour les validateurs, comme un numéro de contrat ou une référence fournisseur.

<!-- anchor: user.money.expenses.starts-on -->
#### Première échéance

La date à laquelle la première échéance tombe. Toutes les dates suivantes se comptent à partir d'ici.

<!-- anchor: user.money.expenses.every -->
#### Tous les

L'intervalle, un nombre et une unité : jours, semaines, mois ou années. Tous les 1 mois se lit « mensuel ».

<!-- anchor: user.money.expenses.times -->
#### Nombre de fois

Le champ **Répétitions (vide = jusqu'à la date de fin)** : combien d'occurrences générer.

<!-- anchor: user.money.expenses.ends-on -->
#### Jusqu'au

**Jusqu'au (facultatif)** est la date après laquelle plus rien n'est généré. Avec à la fois un nombre et une date, la série s'arrête au premier des deux atteint. Sans aucun des deux, elle continue jusqu'à ce que vous y mettiez fin.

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
| Marchandise vendue à un client à l’étranger, par une entreprise en France ou en Allemagne | Facturée sans TVA quand [toutes les conditions](#marchandise-pour-un-autre-pays-sans-tva) sont remplies | Les cas refusés, avec votre comptable |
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

**Voir aussi:** [Émettre une facture](#émettre-une-facture) · [La plateforme de facturation électronique](#la-plateforme-de-facturation-électronique) · [Exports comptables](#exports-comptables) · [Régime de TVA](#régime-de-tva)

<!-- anchor: user.money.legal.identity -->
### Votre identité légale

**Public:** Propriétaire

Vous voulez que vos factures vous désignent correctement : qui vous êtes, comment vous êtes immatriculé et comment vous facturez la TVA.

**Étapes**

1. Ouvrez [Espace](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=payments) et touchez **Identité légale et facturation électronique**, ou allez directement à [Identité légale et facturation électronique](https://fdittgen-png.github.io/deskilo/#/legal-identity).
2. Avancez de haut en bas : le régime de TVA d'abord, puis les identifiants, l'adresse et les **Mentions de facturation**.
3. Touchez **Enregistrer** : le bouton reste visible sous la page et n'est proposé qu'une fois quelque chose modifié. Dans une fenêtre large, le nom de chaque section se tient à côté de ses champs.

**Bon à savoir**

- L'écran n'affiche que les champs dont votre régime de TVA a besoin : le motif d'absence de TVA n'est demandé que si vous n'en facturez pas. Changez de régime et le formulaire suit.
- Les pénalités de retard, l'indemnité forfaitaire de recouvrement et l'escompte apparaissent là où la loi de votre pays les exige sur la facture d'un client professionnel (la France, par exemple).
- Un champ que votre régime ou votre pays n'utilise pas reste visible tant qu'il contient une valeur : rien d'enregistré n'est jamais masqué.
- Les factures déjà émises gardent l'identité avec laquelle elles ont été signées. Un changement s'applique aux suivantes.
- Seuls les propriétaires peuvent ouvrir cet écran.

**Voir aussi:** [Régime de TVA](#régime-de-tva) · [Type d'organisation](#type-dorganisation) · [Facturation électronique](#la-plateforme-de-facturation-électronique)

<!-- anchor: user.money.legal.seller-kind -->
### Type d'organisation

**Public:** Propriétaire

Vous dirigez soit une entreprise, soit une association à but non lucratif, et vos factures doivent le refléter.

<p><img src="images/user-money-legal-seller-kind--f.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Identité légale et facturation électronique](https://fdittgen-png.github.io/deskilo/#/legal-identity) et descendez jusqu'à **Mentions de facturation**.
2. Choisissez **Entreprise** ou **Association (loi 1901)**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Pour une association, les textes d'exemple changent (par exemple une immatriculation de type RNA plutôt qu'un registre du commerce). Les clauses de paiement imprimées dépendent de votre pays et de la qualité du client, pas du type d'organisation.
- Une association sans activité commerciale est normalement hors du champ de la TVA. L'écran vous avertit si vous choisissez « exonéré » pour une association ; confirmez le bon choix avec votre comptable.

**Voir aussi:** [Qualité du client](#qualité-du-client-par-défaut) · [Régime de TVA](#régime-de-tva)

<!-- anchor: user.money.legal.customer-capacity -->
### Qualité du client par défaut

**Public:** Propriétaire

Les clients professionnels et les particuliers n'ont pas droit aux mêmes clauses de paiement. Vous fixez la valeur par défaut de l'espace.

<p><img src="images/user-money-legal-customer-capacity--f.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans **Mentions de facturation**, repérez **Qualité du client par défaut**.
2. Choisissez **Non précisée**, **Professionnel** ou **Consommateur**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Les valeurs légales par défaut des pénalités de retard, de l'indemnité de recouvrement et de l'escompte ne s'appliquent qu'aux clients professionnels d'un espace établi en France ; pour les autres pays, rien n'est imprimé sauf ce que vous avez écrit. Un consommateur ne reçoit jamais l'indemnité de recouvrement.
- La qualité propre à un membre l'emporte sur cette valeur par défaut.
- Chaque facture conserve les clauses avec lesquelles elle a été émise.

**Voir aussi:** [Pénalités de retard](#pénalités-de-retard) · [Indemnité de recouvrement](#indemnité-de-recouvrement)

<!-- anchor: user.money.legal.legal-form -->
### Forme juridique et capital

**Public:** Propriétaire

Vos factures indiquent la forme juridique de votre entreprise et, le cas échéant, son capital social.

<p><img src="images/user-money-legal-legal-form--f.fr.b8fa17aa9.jpg" width="280"></p>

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

**Voir aussi:** [Registre du commerce](#registre-du-commerce-rcs)

<!-- anchor: user.money.legal.registration -->
### Registre du commerce (RCS)

**Public:** Propriétaire

Vous indiquez où votre organisation est immatriculée.

<p><img src="images/user-money-legal-registration--f.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans **Mentions de facturation**, touchez **Registre du commerce (RCS)**.
2. Saisissez la ligne d'immatriculation, par exemple « RCS Saint-Brieuc 680 357 910 ». Une association peut indiquer un numéro RNA, et un SIRET si elle en a un.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Cette ligne est une mention imprimée sur le document. L'identifiant dont la facture électronique elle-même a besoin est le [numéro d'immatriculation](#numéro-dimmatriculation) ou le [numéro de TVA](#numéro-de-tva), selon votre régime.

**Voir aussi:** [Forme juridique et capital](#forme-juridique-et-capital)

<!-- anchor: user.money.legal.payment-terms -->
### Modalités de règlement

**Public:** Propriétaire

Vous indiquez quand les factures sont dues.

<p><img src="images/user-money-legal-payment-terms--f.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans **Mentions de facturation**, touchez **Modalités de règlement**.
2. Saisissez vos conditions, par exemple « Paiement sous 30 jours à compter de la date de facture ».
3. Touchez **Enregistrer**.

**Bon à savoir**

- Laissé vide, les factures impriment « Règlement à réception. »
- Un membre peut avoir ses propres modalités de règlement ; elles s'impriment alors sur ses documents à la place.
- Les relances ne lisent pas ce texte : elles comptent à partir de la date de la facture plus **Jours pour payer avant la première relance** dans les règles de relance. Les conditions de paiement sont seulement ce que le document imprime. La première est due le lendemain.

**Voir aussi:** [Règles de relance](#règles-de-relance)

<!-- anchor: user.money.legal.late-penalty -->
### Pénalités de retard

**Public:** Propriétaire

Vous indiquez la pénalité en cas de paiement tardif.

<p><img src="images/user-money-legal-late-penalty--f.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans **Mentions de facturation**, touchez **Pénalités de retard**.
2. Saisissez votre clause, ou laissez le champ vide.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Laissé vide, rien n'est inventé à votre place, sauf pour un espace établi en France qui facture un client professionnel : la formulation légale s'imprime alors (trois fois le taux d'intérêt légal).
- Confirmez avec votre comptable la clause qui s'applique à votre pays.

**Voir aussi:** [Qualité du client par défaut](#qualité-du-client-par-défaut)

<!-- anchor: user.money.legal.recovery -->
### Indemnité de recouvrement

**Public:** Propriétaire

Vous indiquez l'indemnité forfaitaire pour frais de recouvrement.

<p><img src="images/user-money-legal-recovery--f.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans **Mentions de facturation**, touchez **Indemnité de recouvrement**.
2. Saisissez votre clause, ou laissez le champ vide.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Laissée vide, l'indemnité forfaitaire de 40 € ne s'imprime que sur les factures d'un espace établi en France à un client professionnel.
- Un consommateur ne reçoit jamais cette mention.

**Voir aussi:** [Qualité du client par défaut](#qualité-du-client-par-défaut)

<!-- anchor: user.money.legal.escompte -->
### Escompte

**Public:** Propriétaire

Vous indiquez si un paiement anticipé donne droit à une remise.

<p><img src="images/user-money-legal-escompte--f.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans **Mentions de facturation**, touchez **Escompte**.
2. Saisissez les conditions de votre escompte, ou laissez le champ vide.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Laissées vides, les factures d'un espace établi en France à un client professionnel impriment « Aucun escompte pour paiement anticipé. » ; ailleurs, la ligne est omise sauf si vous en rédigez une.

**Voir aussi:** [Modalités de règlement](#modalités-de-règlement)

<!-- anchor: user.money.legal.insurance -->
### Assurance professionnelle

**Public:** Propriétaire

Si votre activité vous oblige à indiquer votre assurance professionnelle, elle s'imprime sur vos factures.

<p><img src="images/user-money-legal-insurance--f.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans **Mentions de facturation**, touchez **Assurance professionnelle**.
2. Saisissez l'assureur, le contrat et la couverture géographique tels qu'ils doivent se lire.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Il n'y a pas de valeur par défaut : un champ vide n'imprime rien.
- L'obligation de l'indiquer dépend de votre activité. Demandez à votre comptable.

**Voir aussi:** [Mentions particulières](#mentions-particulières)

<!-- anchor: user.money.legal.special-mentions -->
### Mentions particulières

**Public:** Propriétaire

Une ligne de votre choix qui doit figurer sur chaque facture.

<p><img src="images/user-money-legal-special-mentions--f.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans **Mentions de facturation**, touchez **Mentions particulières**.
2. Saisissez le texte.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Rien ne s'imprime quand le champ est vide.
- Sous les mentions, lorsque la fonctionnalité **Fenêtre d'adresse** est activée, **Fenêtre d'adresse** règle l'emplacement de l'adresse du destinataire pour qu'elle apparaisse dans une enveloppe à fenêtre.

**Voir aussi:** [Le modèle PDF de facture](#le-modèle-pdf-de-facture)

<!-- anchor: user.money.vat.regime -->
### Régime de TVA

**Public:** Propriétaire

Vous déclarez la situation de votre organisation au regard de la TVA. Ce choix détermine le numéro dont vos documents ont besoin.

<p><img src="images/user-money-vat-regime--f.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Identité légale et facturation électronique](https://fdittgen-png.github.io/deskilo/#/legal-identity).
2. Sous **Facturez-vous la TVA ?**, choisissez **Notre activité est hors du champ de la TVA (association, organisme public)**, **Nous sommes sous le seuil des petites entreprises (franchise en base)** ou **Nous facturons la TVA**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Hors du champ de la TVA : aucun numéro de TVA n'est imprimé ; c'est le numéro d'immatriculation qui vous identifie.
- Sous le seuil des petites entreprises : votre numéro de TVA si vous en avez un, sinon votre numéro d'immatriculation. Si vous facturez la TVA, votre numéro de TVA est demandé.
- Choisir le régime est une décision fiscale, pas un réglage logiciel. Confirmez-le avec votre comptable avant d'émettre des factures.
- Dans cette version, l'app émet elle-même les factures pour les espaces établis dans les États membres de l'Union européenne, au Royaume-Uni, en Suisse et au Canada, à des clients nationaux, quelle que soit votre réponse parmi les trois. En Espagne, en Italie, en Pologne et en Roumanie, la plateforme nationale de facturation doit d'abord être ouverte pour votre entreprise. Ailleurs, gardez les relevés ici et émettez les factures en dehors de l'app.

**Voir aussi:** [Numéro de TVA](#numéro-de-tva) · [Numéro d'immatriculation](#numéro-dimmatriculation)

<!-- anchor: user.money.vat.flat-rate -->
### Régime forfaitaire en Italie

**Public:** Propriétaire

Une entreprise italienne qui ne facture pas la TVA indique le régime forfaitaire dont elle relève. La réponse détermine la mention de ses factures et le code du régime dans ses factures électroniques.

**Étapes**

1. Ouvrez [Identité légale et facturation électronique](https://fdittgen-png.github.io/deskilo/#/legal-identity).
2. Sous **Facturez-vous la TVA ?**, choisissez une des deux réponses sans TVA.
3. Sous **Quel régime forfaitaire est le vôtre ?**, gardez **Le régime ordinaire, ou aucun**, ou choisissez **Celui des associations (art. 86 du décret législatif 117/2017)**.
4. Touchez **Enregistrer**.

**Bon à savoir**

- La question n'apparaît que pour une entreprise en Italie qui ne facture pas la TVA. Sans choix de votre part, le régime ordinaire s'applique.
- L'art. 86 concerne les organisations de bénévoles et les associations de promotion sociale inscrites qui l'ont choisi. L'application ne le vérifie pas : décidez-en avec votre conseil.
- Avec l'art. 86, la facture imprime la référence à cet article. Une facture électronique écrite à partir du 11 janvier 2027 indique le code RF21 ; écrite avant ce jour, elle indique RF19, car le format n'en connaît pas d'autre jusque-là.
- Une facture garde le régime avec lequel elle a été émise, et son avoir dit la même chose, quel que soit votre choix ultérieur.

**Voir aussi:** [Motif de non-application de la TVA](#motif-de-non-application-de-la-tva) · [Régime de TVA](#régime-de-tva)

<!-- anchor: user.money.vat.reverse-charge -->
### Autoliquidation pour les entreprises de l'UE

**Public:** Propriétaire

Quand vous facturez la TVA et que vous facturez une entreprise établie dans un autre pays de l'UE, la taxe peut être due par le client.

<p><img src="images/user-money-vat-reverse-charge--f.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Choisissez **Assujetti à la TVA (facture la TVA)** comme régime.
2. Activez ou désactivez **Autoliquidation pour les entreprises de l'UE**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Activée : une prestation générale (non rattachée aux locaux) à une entreprise d'un autre pays de l'UE est autoliquidée. Un poste, un bureau ou une salle ne l'est jamais : il porte votre TVA, quel que soit le numéro de TVA du client. L'app émet une telle facture une fois le numéro de TVA du client trouvé valide dans [VIES](#vérification-du-numéro-de-tva-vies) ; sinon, ou si cette fonctionnalité est désactivée, vous l'émettez hors de l'app avec votre comptable.
- Désactivée : désactivez-la si vous ne facturez jamais d'entreprises à l'étranger.
- L'option n'apparaît que pour le régime des assujettis à la TVA.

**Voir aussi:** [Traitement TVA d'un membre](#traitement-tva)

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

<p><img src="images/user-money-vat-due--f.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Choisissez **Assujetti à la TVA (facture la TVA)** comme régime.
2. Dans **Exigibilité de la TVA**, gardez la première option, la règle légale de votre pays, ou choisissez l'option que votre pays permet : **Sur les débits (à la facture)** en France, **Sur les encaissements (au paiement)** ailleurs.
3. Touchez **Enregistrer**.

**Bon à savoir**

- La règle légale pour les prestations de services : les encaissements en France ; le mois où la prestation est exécutée en Allemagne et en Espagne, les acomptes à leur encaissement ; la facture ou le paiement, au premier des deux, en Italie, au Royaume-Uni et au Canada ; la facture en Suisse.
- Sur les encaissements, une facture payée en plusieurs fois tombe dans autant de périodes que de paiements. Un avoir compte à son émission (sur les encaissements, à son remboursement), jamais dans la période de la facture qu'il corrige.
- Le choix est imprimé sur chaque facture — l'option pour les débits avec la mention légale — et pilote à l'identique la [déclaration de TVA](#préparer-la-déclaration-de-tva), le rapport de TVA et les exports FEC et DATEV. Un espace français qui n'avait jamais choisi suit les encaissements pour les services et les livraisons pour les biens, et son propriétaire en est averti une fois.
- L'option qui vous concerne est une question fiscale pour votre comptable.
- Une facture garde la règle qu'elle a imprimée : émise sur les encaissements, elle attend le paiement ; portant l'option pour les débits, elle est exigible dès son émission, quel que soit le choix ultérieur de l'espace.
- En Italie, si vous versez la TVA à l'encaissement, la facture électronique le dit aussi : le régime RF17 et une TVA exigible plus tard. Elle suit la règle avec laquelle la facture a été émise, comme la mention imprimée.

**Voir aussi:** [Préparer la déclaration de TVA](#préparer-la-déclaration-de-tva) · [Biens et services en France](#biens-et-services-en-france)

<!-- anchor: user.money.vat.due-goods -->
### Biens et services en France

**Public:** Propriétaire

Vous vendez des biens et des services en France et vous voulez savoir quel mois la TVA de chacun devient exigible. Ils suivent deux jours différents, même quand une facture contient les deux :

- Les biens : à leur livraison, même si la facture n'est pas payée.
- Les frais de livraison : avec les biens qu'ils accompagnent, sauf si les frais sont **Un service à part** : voir [Frais de livraison](#frais-de-livraison).
- Les services : à leur encaissement. Le paiement d'une partie de la facture compte pour les services selon leur part dans celle-ci.
- Un acompte : à son encaissement, même pour des biens.

**Étapes**

1. Ouvrez [Identité légale et facturation électronique](https://fdittgen-png.github.io/deskilo/#/legal-identity). Dans **Exigibilité de la TVA**, gardez **Services à l'encaissement, biens à la livraison**. Si vous avez opté pour les débits, choisissez **Sur les débits (à la facture)** : biens et services ont alors un seul jour, celui de la facture.
2. Facturez les biens et les services comme vous le souhaitez, séparément ou ensemble.
3. Ouvrez [Déclaration de TVA](https://fdittgen-png.github.io/deskilo/#/vat-declarations) et préparez celle du mois : elle contient les biens livrés dans le mois et l'argent reçu pour les services.

Par exemple, une facture de décembre contient 600,00 € de biens et 600,00 € de services, TVA de 20 % comprise, et la moitié est payée en janvier. La TVA due est de 100,00 € en décembre, pour les biens, et de 50,00 € en janvier, pour la moitié des services. Les derniers 50,00 € suivent avec le reste de l'argent.

**Bon à savoir**

- La facture le dit. Avec des services seulement : « TVA acquittée sur les encaissements. » Avec des biens et des services : « TVA sur les prestations de services acquittée sur les encaissements. » Avec des biens seulement, elle ne dit rien du jour.
- Une facture émise avant cette règle garde celle qu'elle a imprimée. Un avoir suit la facture qu'il crédite.
- La règle suit les textes officiels (CGI, art. 269, 2). Aucun professionnel ne l'a encore confirmée : faites-la confirmer par votre comptable pour votre entreprise.

**Voir aussi:** [Exigibilité de la TVA](#exigibilité-de-la-tva) · [Préparer la déclaration de TVA](#préparer-la-déclaration-de-tva)

<!-- anchor: user.money.vat.account -->
### Compte de TVA

**Public:** Propriétaire

Votre comptable veut que la TVA collectée soit comptabilisée sur un compte précis.

<p><img src="images/user-money-vat-account--f.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Choisissez **Assujetti à la TVA (facture la TVA)** comme régime.
2. Saisissez votre numéro de compte dans **Compte de TVA**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- L'export comptable comptabilise la TVA collectée sur ce compte. Laissé vide, il utilise le 445710.

**Voir aussi:** [Exports comptables](#exports-comptables)

<!-- anchor: user.money.vat.number -->
### Numéro de TVA

**Public:** Propriétaire

Votre numéro d'identification à la TVA figure sur vos factures et vos factures électroniques.

<p><img src="images/user-money-vat-number--f.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Identité légale et facturation électronique](https://fdittgen-png.github.io/deskilo/#/legal-identity).
2. Saisissez le numéro dans **Numéro de TVA**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Le champ se trouve à côté du numéro d'immatriculation, quelle que soit votre réponse sur la TVA. Hors du champ de la TVA, c'est le numéro d'immatriculation qui vous identifie.
- Vos membres ont leur propre numéro de TVA dans leurs réglages, pour leurs documents.

**Voir aussi:** [Numéro d'immatriculation](#numéro-dimmatriculation)

<!-- anchor: user.money.vat.exemption-reason -->
### Motif de non-application de la TVA

**Public:** Propriétaire

Quand aucune TVA n'est facturée, la loi exige généralement que le motif soit imprimé sur la facture.

<p><img src="images/user-money-vat-exemption-reason--f.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Identité légale et facturation électronique](https://fdittgen-png.github.io/deskilo/#/legal-identity).
2. Sous **Facturez-vous la TVA ?**, lisez la phrase que vos factures impriment. L'app la tire de votre réponse et de votre pays.
3. Pour un autre motif, touchez **Utiliser un autre texte** et saisissez-le dans **Motif de non-application de la TVA**.
4. Touchez **Enregistrer**.

**Bon à savoir**

- L'app propose la phrase habituelle. Votre comptable confirme que c'est bien celle qui s'applique à vous.
- La phrase est imprimée sur chaque facture sans TVA, y compris celles d'une petite entreprise. L'app émet elle-même ces factures.
- En Italie, les mentions du régime forfaitaire et de la TVA à l'encaissement citent la nouvelle loi à partir du 1er janvier 2027. Un document émis jusqu'au 31 décembre 2026 garde sa mention, aussi sur une copie et sur un avoir établi plus tard.

**Voir aussi:** [Régime de TVA](#régime-de-tva)

<!-- anchor: user.money.legal.legal-id -->
### Numéro d'immatriculation

**Public:** Propriétaire

Si vous êtes hors du champ de la TVA, votre numéro d'immatriculation vous identifie sur les factures électroniques.

<p><img src="images/user-money-legal-legal-id--f.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Sous **Facturez-vous la TVA ?**, choisissez **Notre activité est hors du champ de la TVA (association, organisme public)**.
2. Saisissez le numéro dans **Numéro d'immatriculation**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Le champ se trouve à côté du numéro de TVA, quelle que soit votre réponse sur la TVA.
- Une association utilise en général son immatriculation (par exemple le RNA, ou le SIRET s'il est attribué).

**Voir aussi:** [Registre du commerce](#registre-du-commerce-rcs)

<!-- anchor: user.money.legal.address -->
### Adresse structurée

**Public:** Propriétaire

Une facture électronique a besoin de votre adresse en plusieurs parties distinctes, et non d'un bloc de texte.

<p><img src="images/user-money-legal-address--f.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Identité légale et facturation électronique](https://fdittgen-png.github.io/deskilo/#/legal-identity).
2. Remplissez **Rue**, **Code postal** et **Ville**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- La rue part de l'adresse déjà présente dans les réglages de votre espace : vous la complétez au lieu de la ressaisir.
- Les factures ne peuvent pas être émises sans l'adresse postale de l'espace.

**Voir aussi:** [Adresse du papier à en-tête](#adresse-den-tête)

<!-- anchor: user.money.vat.rates -->
### Définir les taux

**Public:** Propriétaire · Administrateur·rice facturation

Vous listez les taux de TVA que vos factures peuvent utiliser. Ce que paient les membres ne change pas : les prix incluent la TVA, et la taxe en est extraite.

<p><img src="images/user-money-vat-rates--f.fr.b8fa17aa9.jpg" width="320"></p>

**Étapes**

1. Ouvrez [TVA](https://fdittgen-png.github.io/deskilo/#/vat) (depuis **Identité légale et facturation électronique**, touchez **Taux de TVA**).
2. Sur une liste vide, touchez **Utiliser les taux usuels** (si votre pays dispose d'un catalogue) pour partir des taux de votre pays, ou **Ajouter un taux** et renseignez le nom et **Taux %** (de 0 à 99,99).
3. Touchez l'étoile sur un seul taux pour en faire le taux par défaut.
4. Touchez **Enregistrer**.

**Bon à savoir**

- Les taux usuels sont un point de départ. Savoir quelle prestation relève de quel taux est une question pour votre comptable.
- Le taux par défaut est utilisé par les abonnements et par tout ce qui n'a pas de taux propre.
- Un taux encore utilisé par une facture ou un service est conservé, désactivé, plutôt que supprimé.
- Sans taux par défaut en vigueur alors que vous êtes assujetti à la TVA, aucune facture ne peut être émise ; l'écran d'identité légale vous en avertit.
- Cet écran demande la fonctionnalité **Gestion de la TVA** ; l'entrée Taux de TVA de l'écran d'identité légale n'apparaît que pour le régime des assujettis à la TVA.

**Voir aussi:** [Groupes de TVA](#groupes-de-tva) · [Changement par la loi](#changer-un-taux-par-la-loi)

<!-- anchor: user.money.vat.groups -->
### Groupes de TVA

**Public:** Propriétaire · Administrateur·rice facturation

Un groupe dit de quel type de taux il s'agit, pour que la facture le range dans la bonne catégorie.

<p><img src="images/user-money-vat-groups.fr.b8fa17aa9.jpg" width="320"></p>

**Étapes**

1. Ouvrez [TVA](https://fdittgen-png.github.io/deskilo/#/vat).
2. Sur chaque taux, lorsque la fonctionnalité **Groupes de TVA** est activée, choisissez un **Groupe** : **Normal**, **Intermédiaire**, **Réduit**, **Super-réduit**, **Taux zéro**, **Exonéré**, **Non assujetti**, **Consigne (hors TVA)** ou **Produit à accises**.
3. Pour un groupe exonéré ou non assujetti, choisissez la **Mention d'exonération** qui apparaît : l'article de la directive TVA qui l'exonère, ou **Non soumis à la TVA**. La facture en imprime la formule légale dans la langue de vos documents ; une mention saisie avant la liste reste affichée tant que vous n'en choisissez pas une.
4. Touchez **Enregistrer**.

**Bon à savoir**

- **Ce qui relève de chaque groupe** liste des exemples pour votre pays, à titre indicatif seulement.
- Une ligne hors TVA, comme une consigne remboursable, ne peut pas figurer sur le même document que des lignes taxées ; émettez-la séparément.

**Voir aussi:** [Définir les taux](#définir-les-taux)

<!-- anchor: user.money.vat.ch-return -->
### Le décompte suisse : chiffres 205 et 383

**Public:** Propriétaire · Administrateur·rice facturation

Votre espace est en Suisse, et vous voulez les prestations pour lesquelles vous avez opté et l'impôt sur les acquisitions dans les bonnes cases.

**Étapes**

1. Dans [Identité légale et facturation électronique](https://fdittgen-png.github.io/deskilo/#/legal-identity), sous **Location et option (Suisse)**, activez **Nous ne louons que des locaux nus** si vous louez des locaux sans services. Activez ensuite **Nous avons opté (art. 22 LTVA)** si vous avez opté, et saisissez **Option effective dès (AAAA-MM-JJ)**.
2. Enregistrez une dépense achetée à l'étranger avec **Acheté auprès d'un fournisseur à l'étranger** activé.
3. Ouvrez [Déclaration de TVA](https://fdittgen-png.github.io/deskilo/#/vat-declarations) et préparez la période.
4. Téléchargez **Décompte TVA, XML eCH-0217 (téléversement ePortal)** et déposez-le sur l'ePortal.

**Bon à savoir**

- Le chiffre 205 est la part de votre chiffre d'affaires (chiffre 200) qui est une location nue imposée parce que vous avez opté. Les lignes immobilières de la facture donnent cette part. Le décompte la compte toujours dans le chiffre 200.
- Le chiffre 383 est l'impôt sur les acquisitions. Il est déclaré comme impôt dû, et sa part déductible compte avec l'impôt préalable. Il ne fait pas partie du chiffre d'affaires.
- Dans le fichier eCH-0217, les prestations optées sont écrites `opted`, et l'impôt sur les acquisitions un élément `acquisitionTax` par taux.
- Un·e opérateur·rice qui modifie les cases dans **Données de référence fiscales** nomme les lignes supplémentaires d'une case dans **Autres catégories de lignes qu'elle additionne (séparées par des virgules, p. ex. acquisition)**. Le chiffre 383 porte `acquisition`.

**Voir aussi:** [Préparer la déclaration de TVA](#préparer-la-déclaration-de-tva) · [La TVA d'une dépense](#la-tva-dune-dépense)

<!-- anchor: user.money.vat.change-by-law -->
### Changer un taux par la loi

**Public:** Propriétaire · Administrateur·rice facturation

Un taux change à partir d'une date donnée. Les anciennes prestations gardent l'ancienne valeur ; la nouvelle s'applique à partir de ce jour.

<p><img src="images/user-money-vat-change-by-law.fr.b8fa17aa9.jpg" width="320"></p>

**Étapes**

1. Ouvrez [TVA](https://fdittgen-png.github.io/deskilo/#/vat) et vérifiez que le taux est enregistré.
2. Touchez le bouton **Changement par la loi** sur le taux.
3. Saisissez **Nouveau taux %** et la **Date d'effet**, écrite comme vous écrivez les dates ou choisie dans le calendrier. Un jour qui ne suit pas le début du taux actuel est signalé sous le champ ; rien de ce que vous avez saisi n'est perdu.
4. Touchez **Enregistrer** dans le panneau (une feuille sur un téléphone), puis **Enregistrer** sur l'écran.

**Bon à savoir**

- L'ancien taux se clôt à cette date et un nouveau s'ouvre, avec l'étoile déplacée s'il était le taux par défaut.
- Rien de ce qui a déjà été émis n'est modifié.
- Après un changement de taux, ce qu'un client a payé d'avance garde le taux auquel il l'a payé en France et au Royaume-Uni ; en Allemagne, le nouveau taux s'applique à toute la vente : voir [Un acompte sur un devis](#un-acompte-sur-un-devis).

**Voir aussi:** [Définir les taux](#définir-les-taux)

<!-- anchor: user.money.vat.declaration -->
### Préparer la déclaration de TVA

**Public:** Propriétaire

Vous voulez la TVA d'une période calculée à partir de vos factures et de vos encaissements, prête à déposer auprès de l'administration fiscale ou à remettre à votre comptable. Qui lit les finances ouvre la page, lit les déclarations et en exporte les fichiers ; seul le propriétaire prépare et dépose une déclaration.

Ce que vous vendez à la caisse n’est pas encore dans les chiffres de la déclaration. La page dit combien de ventes et de corrections de la période manquent et leur total ; **Ouvrir les rapports de journée** montre les chiffres pour vos comptes.

<p><img src="images/user-money-vat-declaration.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Déclaration de TVA](https://fdittgen-png.github.io/deskilo/#/vat-declarations).
2. Choisissez la **Période** et touchez **Préparer**.
3. Ouvrez le résultat avec **PDF** ou **Export XML**, ou consultez **Rapport de TVA (PDF)** et **Rapport de TVA (CSV)**.
4. Déposez vous-même la déclaration auprès de l'administration fiscale (ou par votre comptable), puis touchez **Marquer comme déposée** et saisissez la **Référence de l’accusé de réception de l’administration fiscale**.

**Bon à savoir**

- **Des factures peuvent manquer dans une déclaration.** Elle nomme chacune d'elles, et l'application vous interroge avant le dépôt : voir [Les factures absentes de la déclaration de TVA](#les-factures-absentes-de-la-déclaration-de-tva).
- Elle n'existe que sous le régime des assujettis à la TVA. La note en haut indique quand la TVA de la période devient exigible.
- Le serveur calcule les montants, à partir des factures, des encaissements enregistrés un à un et de l'exigibilité de chaque facture. Chaque taux est ventilé par catégorie : taux normal, autoliquidation, exonération et taux zéro restent séparés. Les factures de regroupement sont écartées ; leur paiement compte pour les factures qu'elles regroupent.
- **Les ventes sans TVA** figurent séparément selon leur nature dans les déclarations de l'Allemagne, de la France, de la Suisse et de l'Espagne : biens vendus à l'étranger, services pour des clients à l'étranger, travaux sur des immeubles à l'étranger, ventes pour lesquelles le client doit la TVA et ventes exonérées. Les déclarations du Royaume-Uni et de l'Italie comptent les travaux sur des immeubles à l'étranger dans le total des ventes. Une déclaration déjà déposée garde ses cases. Si une déclaration est préparée mais pas déposée, préparez-la de nouveau.
- Dans les autres pays, **les travaux sur des immeubles à l'étranger** figurent sur une ligne à part, avec leur montant hors TVA. Ils sont taxés là où se trouve l'immeuble et ne figurent dans aucune case de la déclaration. Inscrivez ce montant là où votre administration fiscale le demande ; en cas de doute, demandez à votre conseiller fiscal.
- Une déclaration passe de **Brouillon** à **Préparée** puis **Déposée**. La préparer à nouveau remplace les montants ; une fois déposée, plus rien ne la modifie. Si une facture ou un encaissement de la période a changé depuis la préparation, l'application refuse de la marquer déposée tant qu'elle n'a pas été préparée à nouveau.
- La liste **Période** ne propose que des périodes de la durée choisie sous **Périodicité de la déclaration de TVA** dans [Identité légale et facturation électronique](https://fdittgen-png.github.io/deskilo/#/legal-identity) — mensuelle, trimestrielle ou annuelle ; trimestrielle tant que vous n'avez pas choisi. Une période qui chevauche une déclaration déposée ne peut pas être préparée.
- **PDF** et **Export XML** listent les cases du formulaire de votre pays — la CA3, l'UStVA allemande, la déclaration britannique, le décompte TVA suisse, la déclaration TPS/TVH canadienne, le Modelo 303 espagnol, la liquidation périodique italienne — chaque montant arrondi comme ce formulaire le veut : à l'euro sur la CA3, à l'euro sans les centimes pour les bases de l'UStVA, à la livre pour les cases 6 à 9 britanniques. Les ventes sont ventilées par catégorie (exportations, services intracommunautaires, exonérations), la TVA déductible sur immobilisations à part du reste. Les autres pays reçoivent une case par taux.
- En Allemagne et en France, **Fichier ELSTER (UStVA)** et **Fichier EDI-TVA (CA3)** écrivent la déclaration préparée au format que prend le canal de dépôt, à partir des mêmes cases que le PDF. Remettez le fichier ELSTER à votre logiciel de transmission ou à votre conseiller fiscal, le fichier EDI-TVA à votre partenaire EDI ; l'application ne transmet rien. Le fichier ELSTER demande la Steuernummer à chaque fois (ce n'est pas le numéro de TVA) et couvre un mois ou un trimestre ; le fichier EDI-TVA prend le SIREN dans le numéro d'immatriculation ou dans un numéro de TVA français.
- Une période déposée est verrouillée. Si quelque chose y change ensuite — une facture annulée, un encaissement enregistré tardivement à une date antérieure — la déclaration déposée reste telle quelle, et la prochaine déclaration que vous préparez porte la différence comme **Régularisation de** cette période, sur une ligne à part. Déposer cette déclaration enregistre la régularisation : elle n'est déclarée qu'une fois. Sur la CA3, les régularisations vont aux lignes 15 (TVA à reverser) et 21 (autre TVA à déduire) ; ailleurs, elles s'ajoutent aux cases du taux de la période en cours.
- Avec **TVA déductible** activée, la déclaration liste aussi la **TVA déductible** des dépenses approuvées dans la période, par taux, à part des ventes, et les totaux indiquent la **TVA à payer** ou le **Crédit de TVA**. Sur les formulaires, elle va à la ligne 20 de la CA3, à la Kz 66 de l'UStVA, à la case 4 britannique, au chiffre 400 suisse et à la ligne 108 canadienne.
- L'application ne télétransmet pas de déclaration : la France dépose par EDI-TVA ou l'espace professionnel d'impots.gouv, l'Allemagne par ELSTER. La plateforme de facturation électronique ne transporte que les factures.
- C'est une aide au dépôt, pas un conseil fiscal. Vérifiez-la avec votre comptabilité avant de la déposer.

**Voir aussi:** [Exigibilité de la TVA](#exigibilité-de-la-tva) · [Exports comptables](#exports-comptables)

<!-- anchor: user.money.vat.left-out -->
### Les factures absentes de la déclaration de TVA

**Public:** Administrateur·rice · Propriétaire

Vous voulez que chaque facture fournisseur approuvée compte dans la déclaration de TVA. DesKilo laisse une facture de côté tant que sa TVA n'est pas certaine, vous la nomme et vous permet d'indiquer ce qui manque.

**Étapes**

1. Ouvrez [Déclaration de TVA](https://fdittgen-png.github.io/deskilo/#/vat-declarations) et touchez **Ouvrir la déclaration**. Au-dessus des cases, vous lisez par exemple : « 1 facture n'est pas dans cette déclaration : TVA 444,00 € ». Chaque facture suit, avec son fournisseur, son numéro et la raison.
2. Touchez **Indiquer la TVA déductible** à côté de la facture.
3. Vérifiez pour chaque ligne le taux de TVA, la TVA et la **Part déductible (%)**, et activez **Prestation achetée** si la ligne en est une. Si la facture n'a pas de date, saisissez la **Date figurant sur le document**.
4. Touchez **Enregistrer**. La facture quitte la liste.
5. Si la déclaration était déjà préparée, touchez de nouveau **Préparer**, pour que ses montants comprennent la facture.

**Bon à savoir**

- **Pourquoi une facture est laissée de côté.** Elle porte de la TVA, mais quelque chose manque ou ne va pas : « Aucun taux de TVA n'est indiqué. », « La part déductible n'est pas indiquée. » ou « La TVA ne correspond pas à son taux. » Cela se répare ici. Si le taux de change manque, ou si la déduction de la TVA est désactivée pour l'entreprise, indiquer la TVA n'y change rien et aucun bouton n'est proposé.
- **Une facture sans date est comptée**, au jour de son approbation. Elle est nommée à part, pour que vous puissiez saisir la date du papier.
- **Où la trouver encore.** **Indiquer la TVA déductible** se trouve aussi sur la page de la facture et dans **Achats**. Dans le tableau d'un grand écran, la facture porte un signe à côté de son fournisseur, et le bouton est dans sa ligne. La liste des factures absentes apparaît aussi sous [La période est-elle juste ?](#la-période-est-elle-juste) une fois la période vérifiée.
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

**Voir aussi:** [Préparer la déclaration de TVA](#préparer-la-déclaration-de-tva) · [Remplir une facture fournisseur](#remplir-une-facture-fournisseur)

<!-- anchor: user.money.einvoice.overview -->
### La plateforme de facturation électronique

**Public:** Propriétaire · Administrateur·rice facturation

Vous indiquez à DesKilo où déposer vos factures sous forme de fichiers lisibles par une machine.

<p><img src="images/user-money-einvoice-overview--f.fr.bf4131303.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Plateforme de facturation électronique](https://fdittgen-png.github.io/deskilo/#/einvoice-config) (accessible aussi depuis **Identité légale et facturation électronique**).
2. Renseignez **URL de dépôt** et **Jeton ou identifiant**, ainsi que les deux champs facultatifs si votre plateforme les demande.
3. Touchez **Enregistrer**. **Supprimer la plateforme** efface les réglages.

**Bon à savoir**

- Toute plateforme qui accepte un envoi avec un jeton fonctionne : une plateforme agréée, un point d'accès Peppol, une plateforme nationale.
- Le jeton est stocké sur le serveur et n'est plus jamais affiché.
- Le fichier valide est une facture EN 16931. Savoir si votre pays impose une plateforme, et laquelle, est à confirmer avec votre comptable.
- Déposer le fichier est la deuxième de trois étapes : voir [Ce que l'application émet, et ce qui reste chez votre comptable](#ce-que-lapplication-émet-et-ce-qui-reste-chez-votre-comptable).
- En Italie, en Espagne, en Pologne et en Roumanie, aucune facture réelle n'est émise avant que l'opérateur de l'installation ait enregistré l'autorisation de production de la plateforme nationale (en Italie le SdI) : sa référence et son jour, sous **Canaux nationaux de facturation électronique**, que l'opérateur trouve derrière les trois points de [Mes lieux](https://fdittgen-png.github.io/deskilo/#/me/spaces). Vérifiez d'abord la connexion : **Envoyer un document de test** dans l'étape facturation électronique du guide de configuration : la facture pro forma du mois en cours d'un membre, avec un numéro de test, part vers l'environnement de test de la plateforme avec ses identifiants de test. Rien n'est émis, numéroté ni comptabilisé. Une fois la plateforme d'accord, l'étape dit que le test est accepté ; il n'ouvre pas l'émission réelle. De nouveaux identifiants ou une autre identité du vendeur demandent un nouveau test et un nouvel enregistrement. Un espace qui émettait déjà sur un test continue d'émettre jusqu'à ce que l'opérateur enregistre son autorisation.

**Voir aussi:** [Envoyer une facture électronique](#envoyer-une-facture-électronique) · [Recevoir les factures électroniques de vos fournisseurs](#recevoir-les-factures-électroniques-de-vos-fournisseurs) · [Identité légale](#votre-identité-légale)

<!-- anchor: user.money.einvoice.endpoint -->
### URL de dépôt

**Public:** Propriétaire · Administrateur·rice facturation

L'adresse à laquelle votre plateforme reçoit les factures.

<p><img src="images/user-money-einvoice-endpoint--f.fr.bf4131303.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Plateforme de facturation électronique](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. Collez l'adresse dans **URL de dépôt**, exactement comme votre plateforme la documente.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Elle figure dans la documentation de votre plateforme ou chez votre prestataire.

**Voir aussi:** [Jeton ou identifiant](#jeton-ou-identifiant)

<!-- anchor: user.money.einvoice.token -->
### Jeton ou identifiant

**Public:** Propriétaire · Administrateur·rice facturation

Le secret qui prouve à la plateforme que l'envoi vient bien de vous.

<p><img src="images/user-money-einvoice-token--f.fr.bf4131303.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Plateforme de facturation électronique](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. Collez la clé dans **Jeton ou identifiant**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Une fois enregistré, l'écran indique « Un jeton est enregistré ». N'en saisissez un nouveau que pour le remplacer.
- Il est conservé sur le serveur et n'en ressort jamais.

**Voir aussi:** [En-tête d'authentification](#en-tête-dauthentification)

<!-- anchor: user.money.einvoice.auth-header -->
### En-tête d'authentification

**Public:** Propriétaire · Administrateur·rice facturation

Le nom de l'en-tête qui porte le jeton.

<p><img src="images/user-money-einvoice-auth-header--f.fr.bf4131303.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Plateforme de facturation électronique](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. Si votre plateforme attend un autre en-tête que l'en-tête standard, saisissez son nom dans **En-tête d’authentification (Authorization par défaut)**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Laissé vide, `Authorization` est utilisé.

**Voir aussi:** [Nom du champ fichier](#nom-du-champ-fichier)

<!-- anchor: user.money.einvoice.file-field -->
### Nom du champ fichier

**Public:** Propriétaire · Administrateur·rice facturation

Le nom du champ de formulaire qui porte le fichier de la facture.

<p><img src="images/user-money-einvoice-file-field--f.fr.bf4131303.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Plateforme de facturation électronique](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. Si votre plateforme attend un autre nom de champ, saisissez-le dans **Nom du champ fichier (file par défaut)**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Laissé vide, `file` est utilisé.

**Voir aussi:** [URL de dépôt](#url-de-dépôt)

<!-- anchor: user.money.einvoice.customer-delivery -->
### Service de remise au client

**Public:** Propriétaire · Administrateur·rice facturation

Votre client peut recevoir ses factures ailleurs que sur une plateforme gouvernementale : son propre point d'accès Peppol, un portail ou un service de dépôt convenu.

<p><img src="images/user-money-einvoice-customer-delivery--f.fr.bf4131303.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Plateforme de facturation électronique](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. Dans **Service de remise au client**, renseignez les mêmes quatre champs que ci-dessus.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Il est distinct de la plateforme gouvernementale. Les deux peuvent être configurés, et chaque facture propose les deux envois.

**Voir aussi:** [Envoyer une facture électronique](#envoyer-une-facture-électronique)

<!-- anchor: user.money.einvoice.uat -->
### Point de terminaison et jeton UAT

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez faire une répétition avant d'envoyer de vraies factures.

<p><img src="images/user-money-einvoice-uat--f.fr.bf4131303.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Plateforme de facturation électronique](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. Sous **Environnements de test (UAT / Dev)**, renseignez **URL d’envoi UAT** et **Jeton ou identifiant UAT**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Le choix de l'environnement n'apparaît à l'envoi que tant que le mode développeur est activé.
- Un envoi de test est enregistré comme un envoi de test.

**Voir aussi:** [Point de terminaison et jeton Dev](#point-de-terminaison-et-jeton-dev)

<!-- anchor: user.money.einvoice.dev -->
### Point de terminaison et jeton Dev

**Public:** Propriétaire · Administrateur·rice facturation

Un second point de terminaison de test, pour le développement.

<p><img src="images/user-money-einvoice-dev--f.fr.bf4131303.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Plateforme de facturation électronique](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. Sous **Environnements de test (UAT / Dev)**, renseignez **URL d’envoi Dev** et **Jeton ou identifiant Dev**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Mêmes règles que pour l'UAT. Le véritable dépôt part toujours vers le point de terminaison de production.

**Voir aussi:** [Point de terminaison et jeton UAT](#point-de-terminaison-et-jeton-uat)

<!-- anchor: user.money.einvoice.send -->
### Envoyer une facture électronique

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez remettre une facture émise sous sa forme lisible par une machine.

**Étapes**

1. Ouvrez une facture dans [Facturation](https://fdittgen-png.github.io/deskilo/#/invoices) et touchez **Facture électronique (XML)**.
2. Lisez le contrôle en haut de la feuille : il indique si le fichier est prêt ou ce qui manque.
3. Touchez **Envoyer à la plateforme gouvernementale**, **Envoyer au service du client**, ou téléchargez ou partagez le fichier (**Télécharger le Factur-X (PDF)** porte le XML à l'intérieur du PDF).

**Bon à savoir**

- Si quelque chose manque, la feuille le liste. **Compléter l'identité légale** vous mène à l'écran qui le corrige.
- Une facture signée avant que vous ayez complété votre identité garde ce avec quoi elle a été émise. Marquez-la comme erronée et émettez-en une de remplacement si cela compte.
- Le canal que doit utiliser un client dépend de votre pays et du client. Confirmez avec votre comptable.
- Si la réponse de la plateforme se perd alors que le document a peut-être été envoyé, la facture affiche **résultat inconnu** et **Envoyer** n'est plus proposé. Vérifiez l'enregistrement de la plateforme, puis touchez **Consigner ce qui s'est passé** et indiquez ce que vous avez constaté, pourquoi vous en êtes sûr et ce que vous avez vérifié. Une personne autorisée à émettre des factures peut le faire une fois ; rien n'est envoyé par ce geste.
- Une facture déjà partie n'est pas réécrite : si vous l'envoyez de nouveau, c'est le fichier parti qui vaut, même si les règles ont changé depuis. Si la plateforme l'a refusée, corrigez l'erreur et envoyez-la de nouveau : un nouveau fichier part, et le fichier refusé est conservé.

**Voir aussi:** [La plateforme de facturation électronique](#la-plateforme-de-facturation-électronique) · [L'écran Facturation](#lécran-facturation)

<!-- anchor: user.money.einvoice.receive -->
### Recevoir les factures électroniques de vos fournisseurs

**Public:** Propriétaire · Administrateur·rice avec l'autorisation

Vous connectez votre plateforme française une seule fois. Ensuite, les factures électroniques de vos fournisseurs arrivent d'elles-mêmes dans DesKilo.

<p><img src="images/user-money-einvoice-receive--f.fr.bf4131303.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Plateforme de facturation électronique](https://fdittgen-png.github.io/deskilo/#/einvoice-config) et choisissez **Plateforme agréée (PA)** sous **Canal**.
2. Sous **Plateforme française**, choisissez SUPER PDP et saisissez l'**Identifiant client** et le **Secret client** de votre compte. **Ouvrir un compte chez SUPER PDP** vous mène à sa page. Avec **Une autre plateforme avec l’interface standard**, saisissez aussi ses adresses.
3. Touchez **Enregistrer**, puis **Vérifier la connexion**. Vous lisez à quelle entreprise appartient le compte, et s'il s'agit d'un compte réel ou d'un compte de test.
4. Regardez **Recevoir les factures des fournisseurs**. La première vérification réussie de votre propre compte réel l'active. Avec un compte de test, activez-le vous-même.

**Bon à savoir**

- Tant que c'est activé, DesKilo demande chaque heure à la plateforme s'il y a de nouvelles factures. Sous l'interrupteur, vous lisez quand il a demandé pour la dernière fois, et ce qui n'a pas marché le cas échéant.
- Si vous désactivez l'interrupteur, il le reste : une vérification ultérieure ne le réactive pas. Du côté test d'une entreprise, il est désactivé jusqu'à ce que vous l'activiez là.
- Si la vérification dit que le numéro d'entreprise n'est pas le vôtre, utilisez le compte de votre propre entreprise, ou corrigez le numéro dans votre identité légale.
- La réception fonctionne dès que le serveur de votre entreprise dispose de cette fonction ; d'ici là, la vérification dit que la connexion ne peut pas encore être vérifiée. **Remise des factures au client** doit être activée, et seule une personne ayant l'autorisation **Gérer les intégrations** peut connecter la plateforme.

**Voir aussi:** [Factures électroniques reçues](#factures-électroniques-reçues) · [La plateforme de facturation électronique](#la-plateforme-de-facturation-électronique)

<!-- anchor: user.money.einvoice.received -->
### Factures électroniques reçues

**Public:** Propriétaire · Administrateur·rice facturation

Vous trouvez les factures électroniques de vos fournisseurs au même endroit et décidez de chacune.

<p><img src="images/user-money-einvoice-received--f.fr.bf4131303.jpg" width="280"></p>

**Étapes**

1. Ouvrez **Factures électroniques reçues** depuis [Comptabilité et TVA](https://fdittgen-png.github.io/deskilo/#/money/accounting), ou touchez la ligne sur les factures électroniques des fournisseurs dans **Ce qui vous attend**. Si vous vous occupez aussi des connexions, la page s'appelle **Plateforme de facturation électronique** et les factures se trouvent sous les réglages.
2. Regardez sous **Factures fournisseurs**. Ce que votre plateforme a remis est lu à l'ouverture de la page et s'y trouve avec la mention **À traiter**. Rien n'est approuvé ni payé pour autant.
3. Pour ajouter une facture que vous avez reçue vous-même, touchez **Ajouter une facture fournisseur (XML ou PDF)** ou déposez le fichier sur la page. DesKilo lit un fichier XML aussitôt ; dans un PDF, il cherche les données de facture qui l'accompagnent. Il dit ensuite si la facture est dans votre boîte, y était déjà ou a été mise de côté.
4. Touchez **Rapprocher d’une dépense** si la dépense a déjà été déposée, ou **Rejeter** et donnez un motif.
5. Regardez aussi sous **Arrivées, hors de votre boîte** : ce qui s'y trouve n'est pas encore parmi vos factures, et la raison est indiquée. Touchez **Enregistrer le fichier** pour le regarder, et **Classer quand même** si la facture est bien pour vous.

**Bon à savoir**

- Une facture adressée à une autre entreprise est mise de côté, tout comme une facture déjà présente : même fournisseur, même numéro. Elle y attend qu'une personne décide.
- Un fichier illisible y reste avec sa raison : un PDF sans données de facture, un fichier endommagé, des totaux qui ne concordent pas. Enregistrez le fichier et saisissez la facture à la main.
- Un PDF peut peser 10 Mo au plus. Si vous ajoutez à nouveau le même PDF, il n'est pas gardé deux fois.
- Votre fournisseur n'apprend pas par DesKilo que vous avez rejeté une facture. Refusez-la aussi sur votre plateforme.
- Qui voit les finances peut lire cette page sans s'occuper des connexions. Pour classer, rapprocher et rejeter, il faut aussi l'autorisation **Approuver les dépenses** : ce qui est arrivé attend qu'une personne ayant les deux ouvre la page.

**Voir aussi:** [Recevoir les factures électroniques de vos fournisseurs](#recevoir-les-factures-électroniques-de-vos-fournisseurs) · [La plateforme de facturation électronique](#la-plateforme-de-facturation-électronique)

<!-- anchor: user.money.reports.invoice-template -->
### Le modèle PDF de facture

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez que vos factures soient à votre image : logo, mise en page, formulations.

<p><img src="images/user-money-reports-invoice-template.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Rapports](https://fdittgen-png.github.io/deskilo/#/reports?section=templates) et l'onglet **Modèles**.
2. Touchez **Éditeur de rapports**.

**Bon à savoir**

- Le modèle ne change que le PDF. Le XML de la facture électronique n'est jamais modifié.
- Une facture émise garde l'original avec lequel elle a été émise : un modèle modifié ensuite ne change que les factures émises après. Des images qui rendent une facture plus lourde qu'un original ne peut l'être empêchent de conserver son original ; utilisez des images plus légères.
- Toute personne autorisée à concevoir des documents peut le faire.
- Un modèle qui ne s'affiche pas ne bloque jamais un document : la mise en page intégrée prend le relais. Elle imprime sous les totaux les mentions exigées par la loi, comme l'exigibilité de la TVA, les conditions de paiement et les pénalités de retard ; les factures regroupées imprimées derrière une facture aussi.

**Voir aussi:** [L'éditeur de rapports](#léditeur-de-rapports)

<!-- anchor: user.money.reports.editor -->
### L'éditeur de rapports

**Public:** Propriétaire · Administrateur·rice facturation

Vous concevez un document sur une page, sans écrire de code.

<p><img src="images/user-money-reports-editor.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Éditeur de rapports](https://fdittgen-png.github.io/deskilo/#/report-editor).
2. Choisissez le document avec les pastilles (Facture, Proforma, Relevé, relances et les autres rapports).
3. Dans **Conception**, touchez une ligne pour la modifier, ajoutez des lignes, ou faites-les glisser pour les réordonner. Touchez **Aperçu** pour voir le résultat avec vos données.
4. Touchez **Enregistrer**.

**Bon à savoir**

- Le mode **Balisage** modifie les mêmes bandes sous forme de texte.
- **Insérer une image** place un logo, un tampon ou une signature depuis la bibliothèque d'images.
- **Aperçu rapide** s'affiche instantanément avec votre facture la plus récente, ou des données d'exemple s'il n'y en a pas. **Réinitialiser au modèle par défaut** rétablit la mise en page intégrée.
- **Exporter cette maquette** et **Importer une maquette** font entrer et sortir une maquette sous forme de fichier. **Maquette positionnée (XML)** sert aux documents qui doivent correspondre à une enveloppe à fenêtre ou à un formulaire national.
- Quitter avec un travail non enregistré demande d'abord confirmation.

**Voir aussi:** [Modèles prêts à l'emploi](#modèles-prêts-à-lemploi) · [Langues](#une-maquette-par-langue)

<!-- anchor: user.money.reports.presets -->
### Modèles prêts à l'emploi

**Public:** Propriétaire · Administrateur·rice facturation

Vous partez d'une maquette terminée et vous changez ce que vous voulez.

<p><img src="images/user-money-reports-presets.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Éditeur de rapports](https://fdittgen-png.github.io/deskilo/#/report-editor) et choisissez un document.
2. Touchez **Modèles** et choisissez **Professionnel**, **Classique**, **Simple**, **Détaillé** ou **Lettre formelle**.
3. Confirmez le remplacement si l'app le demande, puis modifiez et **Enregistrer**.

**Bon à savoir**

- Le remplacement d'une mise en page peut être annulé avec **Annuler**.
- Les rapports structurels (plan comptable, badges, cartes QR) ont une seule mise en page fournie.
- Les modèles de facture portent déjà vos mentions légales. Ils n'impriment toujours que ce que vous avez saisi sous [Mentions de facturation](#votre-identité-légale).

**Voir aussi:** [L'éditeur de rapports](#léditeur-de-rapports)

<!-- anchor: user.money.reports.languages -->
### Une maquette par langue

**Public:** Propriétaire · Administrateur·rice facturation

Vos membres lisent leurs documents dans leur propre langue.

<p><img src="images/user-money-reports-languages--f.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Éditeur de rapports](https://fdittgen-png.github.io/deskilo/#/report-editor).
2. Sous le document, choisissez **Par défaut (toutes langues)** ou l'une des langues **EN**, **FR**, **DE**, **ES**, **IT**.
3. Modifiez les bandes pour cette langue et **Enregistrer**. **Utiliser le défaut pour cette langue** supprime une maquette propre.

**Bon à savoir**

- Un point sur une langue signifie qu'elle a sa propre maquette ; sinon elle hérite de celle par défaut.
- Le document d'un membre s'imprime dans sa langue quand une maquette existe pour elle, sinon dans la langue par défaut de l'espace.

**Voir aussi:** [Langue de l'espace](#langue-de-lespace)

<!-- anchor: user.invoicing.hub -->
### L'écran Facturation

**Public:** Propriétaire · Administrateur·rice facturation

Vous ouvrez la facturation et voyez ce qu'on vous doit, ce qu'il reste à faire et les factures de chaque client.

<p><img src="images/user-invoicing-hub--tasks.en.b37e2c0fb.jpg" width="280"></p>

*À faire*

<details>
<summary>Capture complète (en anglais)</summary>

<p><img src="images/user-invoicing-hub.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Étapes**

1. Ouvrez [Facturation](https://fdittgen-png.github.io/deskilo/#/invoices).
2. Lisez **À recevoir** : ce qui est **En retard**, ce qui est **Pas encore échu**, et ce qui a été **Facturé en** et **Encaissé en** ce mois-ci.
3. Avancez dans **À faire** : chaque entrée dit quoi faire, pour combien, et s'ouvre avec **Voir**. Quand il ne reste rien, elle indique **Tout est à jour.**
4. En dessous, choisissez **Ouvertes**, **En retard**, **À confirmer**, **Payées** ou **Avoirs**, et lisez la liste par **Clients** ou par **Factures**. **Rechercher** trouve un client ou un numéro.
5. Touchez **Nouvelle** pour une seule facture, et **Plus** pour **Factures payées et closes**, **Mes propres factures**, **Registre des factures**, **Modèle PDF des factures** et **Comment fonctionne la facturation**.

**Bon à savoir**

- Un client dont des locations jusqu’à aujourd’hui ne sont sur aucune facture a sa propre entrée sous **À faire** : son nom, le nombre de locations, le montant et **Facturer**. Le bouton ouvre une nouvelle facture avec ces locations ; la page du client montre la même ligne. Les dates suivantes d’une location répétée attendent que leur jour soit venu.
- Une facture qui n’a pas été émise d’elle-même a une entrée sous **À faire** ; les dépenses prévues et les passages qui n’ont pas abouti en ont une seconde. **Voir les raisons** ouvre la liste : le client, le mois, la raison et un bouton. **Ouvrir le client** mène à l’adresse manquante ; de retour dans la liste, touchez **Émettre**. La ligne disparaît dès que la facture existe. Voir [Calendrier de facturation](#calendrier-de-facturation).
- Un avoir que l'entreprise doit n'est jamais compté dans ce qu'on vous doit : il attend dans **Rembourser les avoirs**.
- Chaque statut est un mot autant qu'une couleur : **Échéance aujourd’hui**, **Paiement reçu · à rapprocher**, **En attente de la confirmation du client**, **Suspendue**. Une facture est en retard à partir du lendemain de son échéance : c’est seulement alors qu’elle compte les jours de retard et qu’une relance est proposée.
- Vos propres factures sont dans vos finances, sous **Mes propres factures**.
- Une facture ne se modifie ni ne se supprime : une facture fausse est corrigée par une facture de remplacement.
- Tant que la liste est en cours de lecture, elle indique **Tout n’est pas encore lu.** au lieu d'un nombre ; elle compte quand tout est là.
- Dans le menu, le nombre à côté de **Factures** compte ce qui vous attend dans les factures de l'entreprise. Celui à côté de **Mes finances** ne concerne que votre propre argent.

**Voir aussi:** [Facturer le mois](#facturer-le-mois) · [Suivre une facture](#suivre-une-facture)

<!-- anchor: user.invoicing.month -->
### Facturer le mois

**Public:** Propriétaire · Administrateur·rice facturation

Le mois qui vient de s'achever a des clients encore à facturer, et vous les facturez en une fois.

<p><img src="images/user-invoicing-month--review.en.b37e2c0fb.jpg" width="280"></p>

*À compléter*

<details>
<summary>Capture complète (en anglais)</summary>

<p><img src="images/user-invoicing-month.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Étapes**

1. Dans [Facturation](https://fdittgen-png.github.io/deskilo/#/invoices), trouvez **Facturer** et le mois dans **À faire**, et touchez **Voir**.
2. Lisez la liste : chaque client qui a quelque chose à facturer est coché, avec son montant. **Tous** coche ou décoche tout ensemble.
3. Un client marqué **À compléter** dit ce qui manque. Touchez **Compléter**, complétez, puis revenez : le client est relu.
4. Touchez **Émettre** avec le nombre et le montant.
5. Lisez ce qui s'est passé (**Émise**, **Attend une validation** ou **Non fait**) et touchez **Terminé**.

**Bon à savoir**

- Un mois dont les crédits dépassent les frais émet un avoir : l'entreprise le doit, et il attend dans **Rembourser les avoirs**.
- Une information qui manque à votre entreprise est dite une seule fois, en haut, avec un seul **Compléter** ; rien n'est émis tant qu'elle manque.
- Ce qui n'a pas été fait reste dans **À faire**, et **Réessayer pour celles-ci** réessaie sans rien émettre deux fois.
- Qui est parti figure aussi dans la liste, avec « Était membre jusqu'en » et le mois, jusqu'à ce que son dernier mois soit facturé. Ce qui est facturé pour ce mois : [Mettre fin à une adhésion](#mettre-fin-à-une-adhésion).
- **Voir la proforma** montre la facture d'un client avant qu'elle n'existe.

**Voir aussi:** [L'écran Facturation](#lécran-facturation) · [Rembourser un avoir](#rembourser-un-avoir)

<!-- anchor: user.invoicing.new-invoice -->
### Émettre une facture

**Public:** Propriétaire · Administrateur·rice facturation

Vous facturez un membre pour un mois.

<p><img src="images/user-invoicing-new-invoice.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans [Facturation](https://fdittgen-png.github.io/deskilo/#/invoices), touchez **Nouvelle**. Pour facturer tout un mois, voyez [Facturer le mois](#facturer-le-mois).
2. Choisissez le **Membre** et le mois. Les positions viennent de ce qui a été suivi.
3. Activez **Inclure l'annexe détaillée (présences, services, paiements)** si vous la souhaitez.
4. Touchez **Émettre la facture**.

**Bon à savoir**

- Les factures sont dérivées des données suivies et ne se composent pas à la main. La dernière ligne est le **Solde**.
- Un mois ne peut être facturé qu'une fois par membre, et un mois encore en cours vous avertit que les positions peuvent changer.
- Vous pouvez choisir une personne partie pour les mois où elle était membre. Les mois suivants ne sont pas facturés ici : faites-lui une [facture de biens ou de services](#une-facture-client-sans-mois).
- Si une information obligatoire manque, **Complétez ces informations avant d'émettre** la liste (adresse, numéro de TVA, fondement de l'exonération, taux de TVA ; aussi le pays de l'espace, qui doit être un État membre de l'Union européenne, le Royaume-Uni, la Suisse ou le Canada).
- Dans cette version, l'émission dans l'app est disponible pour les espaces établis dans les États membres de l'Union européenne, au Royaume-Uni, en Suisse et au Canada, y compris pour des clients à l'étranger : un poste, un bureau ou une salle porte votre TVA où que vive le client. Les factures à un acheteur exonéré, celles de marchandise pour l'étranger qui ne remplit pas [toutes les conditions](#marchandise-pour-un-autre-pays-sans-tva), et une autoliquidation sans vérification VIES valide, sont émises hors de l'app avec votre comptable, et une prestation générale à un client à l'étranger demande d'abord sa qualité (professionnel ou consommateur).
- Une facture émise est signée et immuable.

**Voir aussi:** [Assistant de clôture](#lassistant-de-clôture)

<!-- anchor: user.invoicing.projects -->
### Mener un projet client

**Public:** Propriétaire · Administrateur·rice facturation

Vous créez un projet pour un client, vous saisissez le travail effectué et vous voyez ce qu'il rapporte et ce qu'il coûte.

<p><img src="images/user-invoicing-project-desk.fr.b6547715b.jpg" width="560"></p>

**Étapes**

1. Dans **Ventes et encaissements**, ouvrez [Projets](https://fdittgen-png.github.io/deskilo/#/money/projects) et touchez **Nouveau projet**.
2. Saisissez le **Nom** et choisissez le **Client**. Un client absent de la liste se crée avec **Nouveau client**, à la fin de celle-ci. Le reste est facultatif.
3. Touchez **Enregistrer**.

**Bon à savoir**

- **La page d'un projet a trois onglets.** **Aperçu** : où en est le projet. **Travail** : tout ce qui a été saisi, avec les boutons pour en ajouter. **Équipe** : le client, qui dirige le projet, les membres et les fournisseurs. Sur un grand écran, la page s'ouvre à côté de la liste. Tant que **Jalons de projet** est activé, il y en a un quatrième : [Jalons](#jalons-et-prix-fixes).

<p><img src="images/user-invoicing-project-overview.fr.b6547715b.jpg" width="280"></p>

- **Ce que disent les chiffres.** **Temps** : travaillé jusqu'à aujourd'hui, sur les **Heures prévues**. **Budget** : prêt à facturer, sur un brouillon ou facturé, sur le **Budget HT**. **À facturer** : ce que vous pouvez facturer maintenant. **Non réglé** : facturé et non payé, TVA comprise ; tous les autres sont hors TVA. **Commandes clients** : ce que représentent les commandes confirmées de ce projet, et la part déjà facturée ; ce chiffre apparaît dès qu'il existe une telle commande. **Marge** : les ventes et les commandes clients facturées, moins les coûts.
- Le coût et la marge ne sont visibles qu'avec le droit **Saisir les factures fournisseur**. Quand un coût a été saisi avec la TVA, **Inconnu** remplace la marge.
- Une entrée dont la facture a été annulée ou entièrement créditée ne compte pas comme vente et n'est plus proposée. La page dit combien il y en a.
- **Ce qui compte, et combien de fois.** Une facture fournisseur qui suit un bon de commande du projet est un coût dès que vous la soumettez ; quand un travail enregistré nomme la même facture, seul le coût de ce travail compte. Les documents dans une autre devise ne sont pas compris dans les chiffres, sauf une facture fournisseur dont le taux de change est enregistré, et la page dit combien il en manque.
- **Documents**, sous les chiffres, liste les commandes clients, les factures et les avoirs adressés au client, les bons de commande et les factures fournisseur : d'abord les cinq plus récents, et **Tous les documents** montre les autres. Chacun ouvre sa propre page. Sans le droit **Saisir les factures fournisseur**, vous ne voyez ni bons de commande ni factures fournisseur.
- **Commander pour le projet.** **Nouveau bon de commande**, en haut de l'aperçu, ouvre une commande où le **Projet** est déjà rempli ; il est proposé à qui peut commander, tant que le projet est ouvert. Sur chaque brouillon, vous pouvez choisir le **Projet** vous-même ; les projets clôturés ne sont pas proposés. La facture du fournisseur rejoint le projet par sa commande : indiquez celle-ci dans la facture, sous **Bon de commande**.
- La **Chronologie** montre ce qui vient ensuite et ce qui a été fait en dernier. **Tout le travail** ouvre l'onglet **Travail**.
- Dans l'onglet **Travail**, touchez **+ Temps**, **+ Vente**, **+ Achat**, **+ Personne** ou **+ Événement**. Le projet est déjà choisi. Au milieu de votre journée, touchez un travail dans le [Calendrier](https://fdittgen-png.github.io/deskilo/#/calendar) : son projet s'ouvre sur cet onglet, là où se trouve ce travail.
- **Qui fait quoi.** Dès que l'entreprise a plusieurs membres actifs, un événement et un temps disent qui s'en charge. Un événement ouvert dont personne ne s'occupe indique **encore personne**. Dans le formulaire, le champ s'appelle **Qui s’en charge** ; avec **Attribuer**, vous confiez un événement à quelqu'un d'autre.
- **Terminé** garde, sur un événement, le jour où il a été fait ; **Rouvrir** l'annule.
- **Où un événement a lieu.** Un événement a un champ **Lieu (facultatif)**, par exemple « Chantier, 12 rue du Moulin ». Le lieu figure alors sur la ligne de l'événement, dans le calendrier et chez le membre qui s'en charge. Quand l'événement devient un temps, la note de ce temps nomme le lieu.
- **Réserver un espace.** Dans l'onglet **Travail**, **Réserver un espace** ouvre la [page de réservation](#réserver-une-place) pour le projet. Choisissez l'espace et l'horaire comme d'habitude. Dès que la réservation est confirmée, le projet montre un événement avec son jour et ses horaires. **Réserver sans le projet** ne fait qu'une réservation. Le bouton est là tant que les réservations sont activées et que vous pouvez en faire.
- **Une réservation, un événement.** Un événement avec un espace réservé prend son jour et ses horaires de la réservation : modifiez-les là, avec **Ouvrir la réservation**. Si la réservation est annulée, l'événement reste et le dit. Si vous retirez l'événement, la réservation reste. Qui ne peut pas voir la réservation lit seulement **Un espace est réservé**.
- **Une réservation sans projet.** Une réservation qui attendait une décision, ou qui n'a pas pu entrer dans le projet, figure sous **Réservations sans projet**. **Lier cette réservation au projet** crée son événement, une seule fois même si vous insistez.
- **Déjà pris ?** Si vous saisissez un événement à une heure où cette personne a un autre travail, le formulaire indique **Aussi prévu** avec ce travail. C'est une indication ; vous pouvez enregistrer quand même.
- Dans l'onglet **Équipe**, **Ajouter à l’équipe** fait entrer un membre ou un fournisseur, avec ce qu'il fait. Un fournisseur ne reçoit pas de compte pour autant. Qui peut commander ouvre un **Nouveau bon de commande** depuis la fiche d'un fournisseur de l'équipe ; le fournisseur et le projet sont déjà choisis.
- **Le tarif d'un membre.** Tant que **Temps des membres** est activé, les membres de l'équipe [saisissent leur temps eux-mêmes](#saisir-votre-temps-sur-un-projet). Dans l'onglet **Équipe**, **Définir le tarif** fixe le prix auquel une de leurs heures est facturée. Sans tarif, un membre ne peut pas saisir de temps ; un nouveau tarif ne vaut que pour le temps saisi ensuite.
- **Le temps en attente.** Dans l'onglet **Travail**, **En attente d'une décision** liste le temps des membres que personne n'a encore accepté ou qui leur a été renvoyé. Il ne compte dans aucun total et n'arrive sur aucune facture. Tant que du temps attend, le projet ne peut pas être clôturé : qui peut décider l'accepte ou le refuse dans [Événements](https://fdittgen-png.github.io/deskilo/#/events).

<p><img src="images/user-invoicing-project-waiting.fr.b2f8d7b70.jpg" width="280"></p>

- Écrivez une durée comme vous la dites : « 2 j », « 7,5 h », « 1:30 » ou « 90 min ». Une journée compte huit heures, et le champ montre comment il a lu la saisie, par exemple « 2 jours = 16 h ». Un nombre seul compte des heures.
- Quand un indépendant fait le travail, choisissez le fournisseur et saisissez le **Coût HT / h** à côté de votre prix. Le champ reprend ce que ce fournisseur a demandé en dernier sur ce projet, sinon sur un autre.
- **Choisir le travail d'une facture.** Touchez **Facturer le temps et les ventes** en haut de l'aperçu. Tout ce qui est prêt jusqu'à aujourd'hui est coché, 100 lignes au plus ; le travail d'un jour à venir se trouve sous **Prévu pour plus tard**, sans coche, et un événement planifié n'est pas proposé. En dessous figurent le **Total hors TVA** de ce qui est coché et la **Date de la prestation**, le dernier jour coché. **Créer le brouillon** ouvre le brouillon ; vérifiez-le et émettez-le comme toute facture.
- **Ce que vous ne cochez pas reste prêt** pour la prochaine facture. Une ligne que vous retirez du brouillon est prête à nouveau, elle aussi. Rien n'est facturé deux fois.
- **La facture du fournisseur est préparée en même temps.** Sous le total, une seule coche crée un brouillon de facture pour chaque fournisseur dont le travail est coché, avec une ligne par entrée. Sans cette coche, vous créez la facture plus tard avec **Créer le brouillon** sur l'entrée.
- Cette facture ajoute la TVA, au taux de la dernière facture de ce fournisseur, sinon à votre propre taux normal. Comparez-la au document avant de la soumettre. Le projet continue de compter le coût que vous avez saisi, même si la facture indique un autre montant. Le travail des fournisseurs et ses factures ne sont visibles qu'avec le droit **Saisir les factures fournisseur**.
- **Non facturable**, sur un temps ou une vente encore à facturer, l'écarte de toute facture ; son coût compte quand même. **Facturable** annule ce choix. Dès que le travail est sur un brouillon, aucun des deux n'est proposé.
- **Des articles dans une vente.** Si vous tenez un stock, **Vendu depuis le stock**, dans le formulaire d'une vente, remplit le nom, l'unité et le prix hors TVA d'une unité. C'est le prix fixé pour le jour de la vente : un autre jour le redemande, sauf si vous avez saisi le vôtre. Les articles quittent le stock avec la facture.
- **Clôturer le projet**, en haut de l'aperçu, met fin au travail : plus rien ne peut être ajouté ni facturé, et tout reste lisible. Tant que du travail est encore à facturer ou sur un brouillon, le projet reste ouvert et dit combien il en reste : facturez-le ou marquez-le **Non facturable**, émettez les brouillons, puis clôturez. **Rouvrir** annule la clôture.
- Le **Début** est aujourd'hui tant que vous ne le changez pas. Indiquez la **Fin** ou une **Durée** en jours, semaines ou mois : la dernière saisie compte et calcule l'autre. Un nouveau début laisse la fin où elle est.
- **Plus**, dans le formulaire, contient la catégorie, le **Responsable** (un membre actif, dès qu'il y en a plusieurs) et, avec le droit **Saisir les factures fournisseur**, le **Budget de coûts**. Quand l'entreprise facture la TVA, deux champs s'y ajoutent : le **Type de prestation**, qui détermine la TVA de quel pays s'applique aux clients à l'étranger, et le **Taux de TVA** des brouillons de facture.

<p><img src="images/user-invoicing-project-more.fr.b74cb7135.jpg" width="280"></p>

- **Travaux sur un bâtiment à l'étranger.** Ces travaux sont taxés là où se trouve le bâtiment, et non là où est établi le client. Choisissez **Travaux sur un bâtiment ou un terrain** comme **Type de prestation** : un champ de pays apparaît, **Pays du bâtiment**. Il commence par votre propre pays ; chez vous, rien ne change. Pour un autre pays, activez **Le client doit la TVA dans ce pays** une fois que vous savez que c'est le cas. Les brouillons de facture du projet reprennent les deux.
- **Un exemple.** Un peintre de Cologne repeint un bureau à Strasbourg pour une entreprise française, pour 1 200,00 hors TVA. Il choisit la France et active **Le client doit la TVA dans ce pays**. La facture s'élève à 1 200,00, sans TVA.
- **Pas confirmé, ou un client particulier.** Le projet peut être enregistré, mais sa facture n'est pas émise. Confirmez-le sur la ligne, ou corrigez le pays. Un client particulier ne peut pas être facturé ainsi : vous devrez peut-être vous immatriculer à la TVA dans ce pays. L'application ne vous immatricule nulle part et ne donne aucun taux de TVA d'un autre pays. En cas de doute, demandez à un conseiller fiscal avant de facturer.
- **Un autre client, un autre pays ou un autre type de prestation** annule la confirmation. Vérifiez alors et activez-la de nouveau.
- **Nouvelle catégorie**, sous **Plus**, crée une catégorie, pour qui peut modifier les paramètres de l'entreprise. Pour en ajouter ou en renommer une plus tard, ouvrez **Paramètres**, puis **Données de base**, puis **Catégories de services**. Un projet plus ancien garde ses propres mots jusqu'à ce que vous choisissiez une catégorie.
- Pour modifier un projet, touchez **Modifier le projet** dans l'aperçu. Si la modification est refusée, par exemple parce qu'une nouvelle période laisserait du travail enregistré en dehors, le formulaire dit pourquoi et garde votre saisie.
- **Quand quelqu'un d'autre a modifié le projet entre-temps.** Des modifications de champs différents restent toutes les deux. Si vous avez modifié le même champ, le formulaire le nomme et n'enregistre rien. Touchez de nouveau **Enregistrer** pour garder votre saisie, ou **Recharger le projet** pour voir l'état actuel ; votre saisie est alors perdue.

**Voir aussi:** [Émettre une facture](#émettre-une-facture)

<!-- anchor: user.invoicing.project-time -->
### Saisir votre temps sur un projet

**Public:** Membre · Administrateur·rice · Propriétaire

Vous avez travaillé sur un projet et vos heures doivent compter pour lui. Vous les mesurez au chronomètre ou les saisissez vous-même, et vous voyez si elles ont été acceptées. La page ne vous montre ni tarif ni client.

<p><img src="images/user-invoicing-project-time.fr.b13c41ead.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Temps](https://fdittgen-png.github.io/deskilo/#/time) dans le menu et touchez **Démarrer**.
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
- **Qui peut saisir.** **Temps** figure dans le menu tant que **Temps des membres** est activé sous [Fonctionnalités](https://fdittgen-png.github.io/deskilo/#/features), pour qui a le droit **Saisir son temps sur les projets**. Le formulaire propose les projets ouverts dont l'équipe vous nomme. S'il dit que votre tarif manque, demandez à la personne qui suit le projet.
- **Une salle pour votre travail.** **Réserver un espace** sur la page **Temps** ouvre la [page de réservation](#réserver-une-place) ; votre réservation apparaît ensuite sous **Mes tâches**. **Lier cette réservation à un projet** fait de même pour une réservation antérieure. Le temps que vous en saisissez prend son jour et ses horaires de la réservation.
- **Ce que le formulaire refuse.** Un jour à venir, un jour en dehors des dates du projet et plus de 24 heures dans une saisie. Il le dit au champ, avant tout envoi.
- **Tant qu'il n'est pas accepté.** Sous **Mon temps**, il indique **En attente d'une décision** ; **Retirer** vous le rend. Un temps refusé, ou resté sept jours sans réponse, vous revient aussi : il indique **Pas encore compté : corrigez-le ou retirez-le**, avec le motif s'il y en a un. Touchez **Corriger et renvoyer** ou **Retirer** : d'ici là, il ne compte pas.
- **Accepté**, le temps compte pour le projet et vous ne pouvez plus le modifier. Si votre activité ne demande aucune décision, votre temps est accepté dès que vous l'enregistrez.

**Voir aussi:** [Accepter ou refuser une demande](#accepter-ou-refuser-une-demande) · [Mener un projet client](#mener-un-projet-client)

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
- Le planning contient les tâches et les jalons. Un événement avec son jour et son **Lieu (facultatif)**, par exemple une réunion de chantier, se trouve dans l'onglet **Travail** et dans le [Calendrier](https://fdittgen-png.github.io/deskilo/#/calendar).
- Un jalon peut porter le jour que vous avez **Promis pour le** ; s'il recule, le diagramme continue de montrer ce jour. La **Fin** du projet est son **Échéance** dans le diagramme.
- Quand une tâche est faite, saisissez **Réellement commencé le** et **Réellement terminé le** : ce qui l'attend est planifié à partir de ces jours.
- Le planning existe dès que **Planning de projet** est activé, sous [Fonctionnalités](https://fdittgen-png.github.io/deskilo/#/features). **Enregistrer comme fichier d'agenda** transmet ses jours à Outlook, Calendrier Apple ou Google Agenda.

**Voir aussi:** [Mener un projet client](#mener-un-projet-client) · [Jour, semaine, mois et liste dans le Calendrier](#jour-semaine-mois-et-liste-dans-le-calendrier)

<!-- anchor: user.invoicing.project-milestones -->
### Jalons et prix fixes

**Public:** Propriétaire · Administrateur·rice facturation

Vous avez convenu avec un client de ce qu'un projet livre et pour quand, peut-être chaque partie à un prix fixe. Les jalons disent combien est livré et mettent le prix sur une facture une fois la partie terminée.

**Étapes**

1. Activez **Jalons de projet** sous [Fonctions](https://fdittgen-png.github.io/deskilo/#/features). La page d'un projet a alors l'onglet **Jalons**.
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

**Voir aussi:** [Mener un projet client](#mener-un-projet-client) · [Planifier un projet](#planifier-un-projet)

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
- **Sur tous les projets**, l'[Analyse d'activité](https://fdittgen-png.github.io/deskilo/#/bi) montre **Heures sur les projets** et **Marge des projets** pour la période choisie ; une ligne mène à son projet. La marge demande les droits de voir les finances et de saisir les factures fournisseur. Une facture y compte en entier, y compris ses lignes saisies à la main : la marge peut donc différer de celle de la page du projet.

**Voir aussi:** [Mener un projet client](#mener-un-projet-client) · [Jalons et prix fixes](#jalons-et-prix-fixes) · [Saisir votre temps](#saisir-votre-temps-sur-un-projet)

<!-- anchor: user.invoicing.open -->
### Suivre une facture

**Public:** Propriétaire · Administrateur·rice facturation

Vous ouvrez une facture et voyez où elle en est, ce qui s'est passé et la seule chose à faire maintenant.

<p><img src="images/user-invoicing-open--history.en.b37e2c0fb.jpg" width="280"></p>

*Ce qui s’est passé*

<details>
<summary>Capture complète (en anglais)</summary>

<p><img src="images/user-invoicing-open.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Étapes**

1. Dans [Facturation](https://fdittgen-png.github.io/deskilo/#/invoices), touchez un client, puis la facture (ou touchez-la dans la liste par **Factures**).
2. Lisez le haut : ce qui reste dû sur le total et l'échéance, ou **Payée en totalité**.
3. Lisez **Ce qui s’est passé** : l'émission, si et quand elle a été envoyée par e-mail, l'échéance, chaque relance, un paiement déclaré par le client, le paiement.
4. Utilisez l'action du bas : **Paiement reçu**, **Partager la relance** avec son niveau, **Confirmer le paiement**, **Rapprocher le paiement** ou **Rembourser**.
5. Touchez **Plus** pour le PDF (**Voir le PDF**, **Télécharger le PDF**, **Partager le PDF**), **Suspendre les relances**, **Rapprocher un paiement** et les **Corrections** : **Corriger par une facture de remplacement**, **Annuler cette facture, émise par erreur**, **Passer le reste en perte**.

**Enregistrer un paiement.** Le client paie au comptoir ou l'argent est sur votre compte : touchez **Paiement reçu** sur la facture. Le **Montant** est ce qui reste dû, le **Jour** est aujourd'hui ; modifiez l'un ou l'autre s'il était différent, mais le jour n'est jamais après aujourd'hui. Le paiement compte ce jour-là, aussi dans la déclaration de TVA, tant que le mois est ouvert et que sa déclaration n'est pas déposée ; sinon il compte à partir d'aujourd'hui. Il ne compte jamais avant le jour de la facture. Choisissez le **Mode de paiement** : **Espèces**, **Carte**, **Virement**, **Chèque** ou un autre ; celui convenu sur la facture, ou le dernier utilisé, est déjà choisi. **Ajouter une note** si besoin, puis touchez **Enregistrer**. La facture d'une commande se paie de la même façon, sur sa propre page.

**Une partie, ou plus que le montant dû.** Avant d'enregistrer, le formulaire dit à quoi mène le montant : **La facture est payée**, combien reste à payer, ou combien reste en crédit pour le client. Après une partie, **Paiement reçu** reste sur la page pour le reste. Un crédit paie une autre facture dès que vous l'en rapprochez.

**Quand le paiement attend.** Sans règle de validation pour les paiements, un paiement que vous enregistrez pour un client compte tout de suite. Avec une règle, il peut attendre : la page indique alors **En attente de la confirmation du client** ou, si le client n'a pas d'accès, **Attend une seconde validation**. La seconde personne le trouve sous **En attente de votre confirmation**, voir [Accepter ou refuser une demande](#accepter-ou-refuser-une-demande). Un paiement sur votre propre facture attend quelqu'un d'autre, qui touche **Confirmer le paiement** ou **Non reçu** sur la facture ; si vous êtes propriétaire et que la règle dit **Le propriétaire peut valider le sien** et ne demande qu'une personne, ou si personne d'autre ne peut décider, il compte tout de suite. Tant qu'un paiement attend, aucun autre ne peut être enregistré sur cette facture.

**Bon à savoir**

- **Par e-mail** envoie la facture à l'adresse de la fiche de facturation du client. Si elle n'en porte aucune, la facture part à l'adresse du compte du client ou, pour un membre sans compte, à celle du profil que vous tenez pour lui. **Renvoyer** l'envoie une fois de plus, à l'adresse qui y figure alors. Les relances partent à la même adresse. Un e-mail accepté par le fournisseur ne prouve pas qu'il a été lu.
- Quand la page dit que le client n'a pas d'adresse, ou qu'une adresse n'est pas complète, **Saisir l'adresse e-mail** ouvre la fiche où elle se saisit. Un client qui a un compte tient lui-même son adresse à jour.
- Depuis le côté test, la facture vous parvient à vous, pas au client, et la page le dit avant l'envoi : voir [À quoi sert un espace de test](#à-quoi-sert-un-espace-de-test).
- Suspendue, aucune relance ne part tant que vous ne la levez pas.
- Le remplacement ou l'annulation sont proposés tant que rien n'est rapproché de la facture, **Passer le reste en perte** dès qu'une partie a été payée. Une facture ne se modifie jamais.
- Un client qui dit avoir payé attend votre réponse : vérifiez votre banque, puis **Confirmer le paiement** ou **Non reçu**. Seule une personne qui peut en décider maintenant a ces boutons ; les autres lisent **Attend une seconde validation**.
- **Règles fiscales appliquées**, replié sous les montants, nomme les règles fiscales datées selon lesquelles la facture ou l'avoir a été établi : la règle, le jour où sa version commence et le jour auquel elle a été lue. Un avoir nomme celles de la facture qu'il corrige. Un document plus ancien n'a pas cette partie. Pour imprimer ces lignes, placez le champ `tax_rules` dans votre modèle de facture ; aucun modèle prêt à l'emploi ne les imprime.

**Voir aussi:** [Partager les relances](#partager-les-relances) · [Rapprocher un paiement reçu](#rapprocher-un-paiement-reçu)

<!-- anchor: user.invoicing.reminders -->
### Partager les relances

**Public:** Propriétaire · Administrateur·rice facturation

Dans votre espace, les relances se partagent à la main, et certaines sont dues.

<p><img src="images/user-invoicing-reminders--queue.en.b37e2c0fb.jpg" width="280"></p>

*Relances à partager*

<details>
<summary>Capture complète (en anglais)</summary>

<p><img src="images/user-invoicing-reminders.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Étapes**

1. Dans [Facturation](https://fdittgen-png.github.io/deskilo/#/invoices), trouvez **Partager les relances à la main** dans **À faire** et touchez **Voir**.
2. Chaque ligne nomme le client, le montant et le retard, avec son niveau (Relance 1, …). **Aperçu** montre la lettre.
3. Touchez **Partager** sur une ligne et envoyez la lettre comme vous le souhaitez ; le bouton sous la liste partage la suivante.
4. Quand le client a une adresse e-mail, **Envoyer par e-mail** l'envoie ; un bouton à la fin envoie par e-mail chaque ligne qui a une adresse.
5. Touchez **Terminé** quand la file dit ce qui a été partagé.

**Bon à savoir**

- Une relance n'est enregistrée sur sa facture que si elle a vraiment été partagée ou envoyée. Un partage que vous avez fermé n'enregistre rien.
- Si de l'argent reçu n'est pas encore affecté, la file vous demande de le vérifier d'abord (**À vérifier d'abord : argent reçu et non affecté**) : le client a peut-être payé.
- Quand les relances partent d'elles-mêmes, cette entrée n'est pas dans **À faire** ; **Règles** dit comment elles fonctionnent.
- **Rapprocher** ouvre les paiements de ce client dans une page au-dessus des relances ; Retour y ramène, telles que vous les avez laissées.

**Voir aussi:** [Règles de relance](#règles-de-relance) · [Relances automatiques](#relances-automatiques)

<!-- anchor: user.invoicing.payments -->
### Rapprocher un paiement reçu

**Public:** Propriétaire · Administrateur·rice facturation

Un paiement est déjà sur le compte du client, par exemple depuis le relevé bancaire, et vous dites quelles factures il paie. Pour enregistrer l'argent reçu pour une facture, utilisez **Paiement reçu** sur la facture : voir [Suivre une facture](#suivre-une-facture).

<p><img src="images/user-invoicing-payments--payment.en.b37e2c0fb.jpg" width="280"></p>

*Paiements à rapprocher*

<p><img src="images/user-invoicing-payments--assignment.en.b37e2c0fb.jpg" width="280"></p>

*Affecter aux factures*

<details>
<summary>Capture complète (en anglais)</summary>

<p><img src="images/user-invoicing-payments.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Étapes**

1. Dans [Facturation](https://fdittgen-png.github.io/deskilo/#/invoices), trouvez **Rapprocher des paiements** dans **À faire** et touchez **Voir**, puis **Rapprocher** sur le client.
2. **Paiements à rapprocher** montre chaque paiement reçu avec les factures qu'il peut payer ; **Même montant** marque celle qui correspond.
3. Touchez cette facture pour la rapprocher, ou **Affecter aux factures** pour répartir un paiement sur plusieurs.
4. Dans **Affecter aux factures**, cochez les factures et vérifiez les montants ; la plus ancienne est payée d'abord. Touchez **Affecter aux factures** pour confirmer.

**Bon à savoir**

- Ce qui reste du paiement reste en avoir pour le client, et la feuille dit combien.
- Une facture payée en partie demande une note.
- Un rapprochement peut attendre une seconde approbation quand une règle le demande. D'ici là, un avoir gardé d'un trop-perçu figure dans le solde du client mais ne paie rien. Rejeter le paiement reprend cet avoir et rouvre la facture.
- Une fois l'approbation donnée, une personne affecte cet avoir à une facture ; aucune facture mensuelle ne le déduit d'elle-même. Un paiement dont l'avoir paie déjà une facture ne peut pas être rejeté tant que cela n'est pas annulé.
- Rien n'est enregistré si quelque chose a changé entre-temps : la page relit le paiement et dit pourquoi.
- **Paiements à rapprocher** est une page avec sa propre adresse : Retour ramène d'où vous venez. Après le dernier paiement, elle reste ouverte et dit qu'il n'y a plus rien à rapprocher.

**Voir aussi:** [Suivre une facture](#suivre-une-facture) · [La page d'un client et son relevé](#la-page-dun-client-et-son-relevé)

<!-- anchor: user.invoicing.refunds -->
### Rembourser un avoir

**Public:** Propriétaire · Administrateur·rice facturation

L'entreprise doit de l'argent à un client sur un avoir, et vous enregistrez qu'il a été remboursé.

<p><img src="images/user-invoicing-refunds--refund.en.b254ff59b.jpg" width="280"></p>

*L’entreprise doit ce remboursement*

<details>
<summary>Capture complète (en anglais)</summary>

<p><img src="images/user-invoicing-refunds.en.b254ff59b.jpg" width="280"></p>

</details>

**Étapes**

1. Dans [Facturation](https://fdittgen-png.github.io/deskilo/#/invoices), trouvez **Rembourser les avoirs** dans **À faire** et touchez **Voir**.
2. Touchez le client, puis l'avoir : il indique **Remboursement dû** et **L’entreprise doit ce remboursement**.
3. Touchez **Rembourser**, vérifiez le montant, le jour et le mode, puis touchez **Rembourser**. [Rembourser un avoir au client](#rembourser-un-avoir-au-client) explique le formulaire.

**Bon à savoir**

- Un avoir n'est jamais compté dans **À recevoir**.
- Une fois tout remboursé, l'avoir indique **Remboursée** et quitte **À faire**.

**Voir aussi:** [Facturer le mois](#facturer-le-mois)

<!-- anchor: user.invoicing.customer -->
### La page d'un client et son relevé

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez tout sur un client : ce qu'il doit, ses factures et un relevé à lui envoyer.

<p><img src="images/user-invoicing-customer--balance.en.b37e2c0fb.jpg" width="280"></p>

*Doit*

<p><img src="images/user-invoicing-customer--story.en.b37e2c0fb.jpg" width="280"></p>

*Historique*

<details>
<summary>Capture complète (en anglais)</summary>

<p><img src="images/user-invoicing-customer.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Étapes**

1. Dans [Facturation](https://fdittgen-png.github.io/deskilo/#/invoices), touchez le client.
2. Lisez ce qu'il **Doit**, ou **Rien à payer**, et son avoir éventuel : les paiements qu'aucune facture n'a encore pris.
3. Lisez les **Factures** et l'**Historique** : émissions, paiements, relances partagées, paiements déclarés.
4. Touchez **Relevé de compte** pour les éléments ouverts à ce jour, ou **Relevé sur une période** pour les mouvements entre deux dates avec le solde d'ouverture et de clôture.

**Bon à savoir**

- Un relevé est dans une seule devise ; s'il y en a plusieurs, vous choisissez laquelle.
- S'il n'y a rien d'ouvert, il n'y a pas de relevé à ce jour à imprimer.
- Dans un relevé sur une période, les soldes avant le premier jour enregistré sont reconstitués à partir des données d'aujourd'hui, et le relevé le dit.
- Un paiement figure au jour où l'argent est arrivé. Le relevé d'un jour passé, imprimé à nouveau, peut donc montrer un paiement que vous avez saisi depuis.

**Voir aussi:** [Rapprocher un paiement reçu](#rapprocher-un-paiement-reçu)

<!-- anchor: user.invoicing.wizard -->
### L'assistant de clôture

**Public:** Propriétaire · Administrateur·rice facturation

Un seul parcours guidé pour la routine financière : émettre, envoyer, relancer, enregistrer les paiements, rapprocher et clôturer.

<p><img src="images/user-invoicing-wizard.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans [Facturation](https://fdittgen-png.github.io/deskilo/#/invoices), touchez **Plus** puis **Assistant de clôture** (ou ouvrez l'[Assistant de facturation](https://fdittgen-png.github.io/deskilo/#/invoicing/wizard)).
2. Choisissez la passe : **Début de mois** (abonnements que les membres paient d'avance, pour le mois à venir) ou **Fin de mois** (usage, consommation et frais supplémentaires du mois qui vient de s'achever). La date en propose une.
3. Suivez les étapes : **Revue**, **Émettre**, **Envoyer**, **Relancer**, **Paiements**, **Rapprocher**, **Clôturer**, **Récapitulatif**.
4. Touchez **Suivant** à chaque étape, et **Terminer** à la fin.

**Bon à savoir**

- Vous pouvez décocher un membre pour l'exclure d'un lot ; les membres déjà traités apparaissent comme faits.
- **Récapitulatif** liste ce que la passe a fait, ce qui reste ouvert et à qui c'est le tour.
- Une étape sans rien à faire le dit.

**Voir aussi:** [L'écran Facturation](#lécran-facturation) · [Regrouper des factures](#regrouper-des-factures-en-une-seule)

<!-- anchor: user.invoicing.settlement -->
### Regrouper des factures en une seule

**Public:** Propriétaire · Administrateur·rice facturation

Un membre a plusieurs factures ouvertes et ne doit en payer qu'une.

<p><img src="images/user-invoicing-settlement.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans [Facturation](https://fdittgen-png.github.io/deskilo/#/invoices), touchez **Plus** puis **Regrouper des factures en une**.
2. Choisissez au moins deux factures ouvertes du même membre.
3. Confirmez. On vous demande si vous voulez joindre les factures regroupées.

**Bon à savoir**

- La nouvelle facture est celle qui est due et relancée. Les originales restent lisibles derrière elle.
- Les lignes et la TVA sont reprises ; la déclaration de TVA compte les originales une seule fois.

**Voir aussi:** [Factures en cours](#suivre-une-facture)

<!-- anchor: user.invoicing.shared-expense -->
### Répartir une dépense partagée

**Public:** Propriétaire · Administrateur·rice facturation

Un coût partagé par la communauté est réparti entre les membres.

<p><img src="images/user-invoicing-shared-expense.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Mes finances](https://fdittgen-png.github.io/deskilo/#/money) et touchez **Répartir une dépense**, à côté de **Achats**.
2. Décrivez **La dépense**, puis choisissez **Répartir selon** : **Parts égales**, **Abonnement**, **Usage** ou **Clé personnalisée**.
3. Vérifiez les **Parts**, décochez toute personne à **Exclure**, et touchez **Comptabiliser les parts**.

**Bon à savoir**

- Une fois comptabilisées (après validation, si une règle l'exige), les parts arrivent en lignes sur la prochaine facture d'usage de chaque membre.
- **Annulation — rendre sous forme d'avoirs** restitue l'argent.
- **Mémoriser cette règle** reproposera la règle ajustée le mois suivant.

**Voir aussi:** [L'assistant de clôture](#lassistant-de-clôture)

<!-- anchor: user.money.reminders.rules -->
### Règles de relance

**Public:** Propriétaire · Administrateur·rice facturation

Vous décidez quand et à quelle fréquence une facture en retard est relancée.

<p><img src="images/user-money-reminders-rules.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans [Facturation](https://fdittgen-png.github.io/deskilo/#/invoices), touchez **Plus** puis **Règles de relance**.
2. Réglez **Nombre de niveaux de relance**, **Jours pour payer avant la première relance** et **Jours entre les relances**.
3. Touchez **Enregistrer**.

**Bon à savoir**

- Les relances impriment les mentions de paiement que vous avez configurées.
- Une relance est enregistrée sur la facture et apparaît comme un badge **Rappelé**.

**Voir aussi:** [Relances automatiques](#relances-automatiques) · [Modalités de règlement](#modalités-de-règlement)

<!-- anchor: user.money.reminders.automatic -->
### Relances automatiques

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez que les relances partent toutes seules.

<p><img src="images/user-money-reminders-automatic.fr.b8fa17aa9.jpg" width="280"></p>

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

**Voir aussi:** [Règles de relance](#règles-de-relance)

<!-- anchor: user.invoicing.register -->
### Le registre des factures

**Public:** Propriétaire · Administrateur·rice facturation

Toutes les factures dans une seule liste triable.

<p><img src="images/user-invoicing-register.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Registre des factures](https://fdittgen-png.github.io/deskilo/#/invoice-register).
2. Choisissez l'**Année** ou **Toutes les années**.
3. Triez par **Numéro**, **Date**, **Nom** ou **Montant** ; le total est en bas.

**Bon à savoir**

- Les membres voient les leurs ; les personnes qui émettent des factures voient celles de l'espace.
- L'export comptable part d'ici.

**Voir aussi:** [Exports comptables](#exports-comptables)

<!-- anchor: user.money.accounting-journals -->
### Vos journaux comptables

**Public:** Propriétaire

Le logiciel de votre comptable connaît vos journaux sous ses propres codes, et vous voulez que chaque export les utilise.

<!-- image: user-money-accounting-journals -->

**Étapes**

1. Ouvrez [Comptabilité et TVA](https://fdittgen-png.github.io/deskilo/#/money/accounting) et touchez **Journaux comptables**.
2. Pour **Ventes**, **Banque**, **Achats** et **Opérations diverses**, saisissez le **Code** et le **Libellé** qu'utilise votre comptable.
3. Touchez **Enregistrer**. **Utiliser les codes standard** remet les codes standard du pays.

**Bon à savoir**

- Chaque export comptable de l'application les utilise : le FEC, le journal générique, les grands livres SAF-T et les livres imprimés.
- Un code n'a ni saut de ligne, ni tabulation, ni |, et deux journaux n'ont jamais le même code ; le formulaire dit quel champ corriger.
- Un code modifié change aussi les numéros d'écriture d'une période exportée à nouveau.
- Les envois vers Pennylane et Business Central utilisent aussi ces codes ; le journal doit y exister sous le même code.

**Voir aussi:** [Exports comptables](#exports-comptables)

<!-- anchor: user.invoicing.accounting-export -->
### Exports comptables

**Public:** Propriétaire · Administrateur·rice facturation

Vous remettez à votre comptable les factures et les paiements de l'année.

Ce que vous vendez à la caisse n’est pas encore dans ces fichiers. Avant que vous choisissiez un fichier, l’application dit combien de ventes manquent et leur total, et le dossier pour votre comptable le dit aussi ; le rapport de journée a les chiffres pour les comptes.

<p><img src="images/user-invoicing-accounting-export.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Registre des factures](https://fdittgen-png.github.io/deskilo/#/invoice-register) et touchez **Export comptable**.
2. Dans **Export comptable**, choisissez un format, comme **FEC (France, exigé en cas de contrôle)**, **SAF-T (XML, international)**, **CSV comptable**, **Piste d’audit** ou **Archive de l'exercice (zip)**. La liste dépend de votre pays ; quelques pays ajoutent le leur, comme **DATEV (Buchungsstapel)**.
3. Dans **Avant d’enregistrer**, lisez le contrôle, puis touchez **Enregistrer le fichier et le rapport**. Si vous tenez des livres dans DesKilo, le CSV comptable montre d'abord [si l'année est juste](#la-période-est-elle-juste).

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

**Voir aussi:** [Compte de TVA](#compte-de-tva) · [Le registre des factures](#le-registre-des-factures)

<!-- anchor: user.money.accounting.period-check -->
### La période est-elle juste ?

**Public:** Propriétaire · Administrateur·rice facturation

Avant que les chiffres partent chez votre comptable, vous voyez si une période est juste : ce que les clients devaient au début, ce qui a changé et ce qu'ils doivent à la fin.

Ce que vous vendez à la caisse n’est pas encore vérifié ici. À côté du résultat, même quand tout concorde, vous lisez combien de ventes manquent et leur total ; le rapport de journée a les chiffres pour les comptes.

**Étapes**

1. Ouvrez [Comptabilité et TVA](https://fdittgen-png.github.io/deskilo/#/money/accounting) et allez à **La période est-elle juste ?**.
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
- La vérification montre seulement. Elle ne corrige rien et n'enregistre aucune écriture.
- Avec plusieurs sites, les écritures et les exports ne concernent que le site choisi. Les autres parties concernent toute l'entreprise.

**Voir aussi:** [Exports comptables](#exports-comptables) · [Transferts](#transferts--le-lien-numérique-vers-votre-système-comptable)

<!-- anchor: user.invoicing.transfers -->
### Transferts : le lien numérique vers votre système comptable

**Public:** Propriétaire · Administrateur·rice facturation

Vous tenez vos registres de TVA dans un autre système comptable, et vous devez montrer comment les chiffres y sont arrivés, par exemple pour le Making Tax Digital britannique.

**Étapes**

1. Ouvrez [Comptabilité et TVA](https://fdittgen-png.github.io/deskilo/#/money/accounting) et touchez **Systèmes comptables**.
2. Lisez **Transferts** : chaque fichier remis et chaque document livré à une connexion sur la période, chacun avec le SHA-256 de ce qui a été transmis.
3. Remettez le **CSV comptable** à votre comptable. Son `report.json` cite la liste des Transferts de l'année.

**Bon à savoir**

- Un lien numérique est un fichier ou une livraison par connexion enregistré dans **Transferts**. Recopier des chiffres à la main dans l'autre système n'est pas un lien numérique.
- Le SHA-256 prouve que le fichier reçu par l'autre système est celui que DesKilo a remis.
- Une liste vide indique « Rien n'a été remis ni envoyé dans cette période. »

**Voir aussi:** [Exports comptables](#exports-comptables) · [Où les registres sont conservés](#où-les-registres-sont-conservés)

<!-- anchor: user.invoicing.accounting-maps -->
### Relier vos éléments au système comptable

**Public:** Propriétaire · Administrateur·rice facturation

Vous remettez des documents à Pennylane ou à Business Central, et l'autre système doit savoir quel compte, quel code de taxe et quel client représente chacun de vos éléments.

**Étapes**

1. Ouvrez [Comptabilité et TVA](https://fdittgen-png.github.io/deskilo/#/money/accounting), touchez **Systèmes comptables**, puis les correspondances de la connexion.
2. Touchez **Ajouter une correspondance** et choisissez **Ce qui est mis en correspondance** : un compte, un code de TVA, un client ou un article.
3. Choisissez l'élément dans votre propre comptabilité : le **Rôle dans la comptabilité** de votre plan comptable, le **Taux de TVA**, ou le **Membre, site ou fournisseur**.
4. Indiquez le **Code dans le système** (ou son identifiant) que l'autre système utilise, puis enregistrez.

**Bon à savoir**

- Vous ne saisissez jamais de clé. L'application la déduit de l'élément choisi : un élément renommé garde sa correspondance.
- Un taux de TVA garde sa correspondance quand son pourcentage change ; un document est remis avec le code du taux en vigueur à sa date.
- Un rôle n'est proposé que si votre plan comptable a un compte derrière lui.
- Une correspondance dont l'élément a été désactivé, supprimé ou jamais retrouvé est listée avec **Retiré — à relier de nouveau**, **Disparu — à relier de nouveau** ou **Non relié à un élément — choisissez-en un**. Elle reste lue lors des remises ; ouvrez-la et choisissez un élément pour la relier de nouveau.

**Voir aussi:** [Transferts : le lien numérique vers votre système comptable](#transferts--le-lien-numérique-vers-votre-système-comptable)

<!-- anchor: user.invoicing.chart-of-accounts -->
### La comptabilité

**Public:** Propriétaire · Administrateur·rice facturation

Vous tenez les comptes dans DesKilo, ou votre comptable les tient, et vous voulez les fichiers de l’année avec chaque document.

**Étapes**

1. Ouvrez [Comptabilité](https://fdittgen-png.github.io/deskilo/#/money/accounting/chart) sous **Caisse et comptabilité**, ou par sa carte de la page **Données de base**. La page montre quatre étapes avec leur état et s’ouvre à la première à faire. Avec plusieurs sites, choisissez le site dans la barre.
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

1. Ouvrez [Comptabilité](https://fdittgen-png.github.io/deskilo/#/money/accounting/chart) et choisissez **Frais des prestataires de paiement**. Un prestataire sans choix affiche **À faire**.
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

**Voir aussi:** [La période est-elle juste ?](#la-période-est-elle-juste) · [La comptabilité](#la-comptabilité)

<!-- anchor: user.invoicing.records-location -->
### Où les registres sont conservés

**Public:** Propriétaire · Administrateur·rice facturation · Opérateur·rice

Certains pays disent où une entreprise conserve ses livres, et vous voulez savoir ce que l'application indique pour la vôtre.

**Étapes**

1. Ouvrez [Comptabilité](https://fdittgen-png.github.io/deskilo/#/money/accounting/chart) et choisissez **Qui tient les comptes**.
2. Lisez **Où les registres sont conservés**, à côté des durées de conservation.
3. Pour une entreprise canadienne dont les registres sont conservés hors du Canada, saisissez **Autorisation de l'ARC de conserver les registres hors du Canada** dans les paramètres de l'espace, sous **Lieu de conservation des registres**.

**Bon à savoir**

- L'opérateur·rice de l'installation déclare **Pays où cette installation conserve ses données**, comme le contrat d'hébergement l'indique. L'application ne le devine jamais. Non déclaré, la tuile le dit et n'indique aucun lieu.
- Le Canada fait conserver les livres au Canada sauf autorisation de l'ARC ; l'Allemagne fait conserver les livres électroniques dans l'UE. La tuile avertit quand le pays déclaré ne convient pas.
- Une archive britannique, irlandaise, canadienne ou américaine contient ses tables avec un `tables/README.txt` qui décrit en anglais chaque table et chaque colonne, et dit où les registres sont conservés.

**Voir aussi:** [Transferts : le lien numérique vers votre système comptable](#transferts--le-lien-numérique-vers-votre-système-comptable)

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

**Voir aussi :** [Exports comptables](#exports-comptables)

<!-- anchor: user.invoicing.bi -->
### Analyse d'activité

**Public:** Propriétaire · Administrateur·rice facturation

Vous regardez comment l'espace se porte.

**Étapes**

1. Ouvrez [Analyse d’activité](https://fdittgen-png.github.io/deskilo/#/bi), ou **Reporting** dans le menu.
2. Choisissez la **Durée de la période** (**Semaine**, **Mois**, **Trimestre**, **Année**), une comparaison, et un regroupement là où il est proposé.
3. Lisez les analyses par domaine, comme **Finances** (**Facturé**, **Encaissé**) et **Espaces et capacité**.
4. Enregistrez une vue sous **Vues**, ou touchez **Exporter en PDF**.

<p><img src="images/user-invoicing-bi--week.fr.b7eabd466.jpg" width="280"></p>

**Analyses affichées** choisit les analyses que la page montre et leur ordre : cochez celles que vous voulez et faites glisser la poignée d’une ligne pour la déplacer (les flèches à côté font de même au clavier). Votre choix est mémorisé pour vous dans cet espace, sur tout appareil, et s’ouvre de nouveau la fois suivante ; une adresse qui nomme des analyses, ou une vue que vous ouvrez, l’emporte pour cette visite. **Retour au standard** l’efface.

**Bon à savoir**

- Vous ne voyez que les analyses que vous avez le droit de lire.
- « Encaissé » désigne les paiements rapprochés des factures. Ce n'est pas un bénéfice : aucun coût n'entre dans le chiffre.
- La période en cours est partielle ; ses chiffres changent encore.
- Sous un chiffre se trouve au plus une ligne : celle qui en change le sens, par exemple que la période n'est pas terminée ou que quelque chose n'est pas compté.
- **Comment c'est compté**, à la fin de la page, ouvre tout le reste : d'abord, une seule fois, ce que les chiffres ont en commun, puis les remarques propres à chaque chiffre sous son nom. Le PDF imprime les remarques avec chaque chiffre.

**Voir aussi:** [L'écran Facturation](#lécran-facturation)

<!-- anchor: user.invoicing.bi-classes -->
### Les cours dans l'analyse

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez savoir si vos cours étaient remplis, ce qu'ils ont rapporté et combien de temps chaque enseignant a donné cours.

**Étapes**

1. Ouvrez [Analyse d’activité](https://fdittgen-png.github.io/deskilo/#/bi) et choisissez la période. **Semaine** va du lundi au dimanche.
2. Dans le domaine de l'espace et de la capacité, lisez **Remplissage des cours**, **Présence**, **Absents**, **Annulations tardives** et **Encore en attente au début**.
3. Dans le domaine des finances, lisez **Facturé pour les cours**, **Encaissé pour les cours** et **Valeur des cours**.
4. Touchez un chiffre, ou **Afficher les lignes derrière**, pour voir les cours, documents, paiements ou places qui le composent. Une ligne avec une flèche ouvre son cours. Si vous avez convenu d'honoraires avec des enseignants indépendants, **Honoraires du cours** figure à côté de la valeur d'un cours ; ils n'en sont pas déduits.
5. Choisissez **Enseignant** sous **Regrouper par** pour comparer les enseignants.
6. Sous **Remplissage des cours**, touchez **Heures données par enseignant** pour les heures de chaque enseignant sur la période.

<p><img src="images/user-invoicing-bi-classes--rows.fr.b7eabd466.jpg" width="280"></p>

**Bon à savoir**

- **Valeur des cours** est ce qu'avaient coûté les places utilisées. Ce n'est pas une seconde recette, et aucun coût n'en est retiré.
- Un enseignant payé au pourcentage voit ce que valait le cours.
- Les chiffres de quelques clients ne sont pas montrés un par un.
- Les heures vont du début à la fin de chaque cours donné. Un cours à deux enseignants compte en entier pour les deux ; les rendez-vous ne sont pas comptés. Les noms sont dans l'ordre alphabétique.
- Les montants demandent le droit de voir les finances ; les enseignants et leurs heures, celui de voir les données personnelles.
- Un fichier contient les chiffres de la période avec leurs notes : **Exporter en PDF** pour la page, et un rapport enregistré aussi en **CSV (données)** ou **Classeur (XLSX)**. Les lignes derrière un chiffre et les heures par enseignant se lisent sur la page et ne sont dans aucun fichier. Une semaine ne peut pas être exportée.

**Voir aussi:** [Analyse d'activité](#analyse-dactivité)

<!-- anchor: user.invoicing.bi-costs -->
### Charges, échéances et charges partagées dans l'analyse

**Public:** Propriétaire · Administrateur·rice facturation

Vous voulez le côté achats de l'analyse : ce que l'espace a dépensé, doit encore et s'attend encore à payer, et comment les charges partagées pèsent sur chaque ressource.

**Étapes**

1. Ouvrez [Analyse d’activité](https://fdittgen-png.github.io/deskilo/#/bi) et choisissez les mois.
2. Lisez **Charges d'exploitation (enregistrées)**, **Facturé moins charges d'exploitation enregistrées**, **Amortissements comptables (enregistrés)** et **Équipement acquis (immobilisé)**.
3. Lisez **Payé (enregistré)**, **Reste à facturer (contrats)** et **À payer attendu (dû + contrats)** pour la trésorerie.
4. Lisez **Charges partagées par ressource**, et touchez **Règles de répartition** pour dire comment une catégorie d'achat se répartit sur les étages et les bureaux.
5. Dans une règle, choisissez la **Catégorie d'achat** (ou **Une ligne d'achat**), les **Poids (nombres entiers ; vide ou 0 : aucune part)**, la **Base (pourquoi ces poids)** et **En vigueur à partir du**, puis enregistrez. **Arrêter la règle** y met fin à partir de ce mois.

**Bon à savoir**

- Une règle peut nommer un **site** entier, pas seulement un étage, une salle, une table ou une place. La part du site va à ses salles à parts égales, au centime près ; une salle qui a aussi son propre poids reçoit les deux. Un étage qui ne nomme aucun site compte pour le site par défaut. Pour partager autrement le loyer d'un bâtiment, par exemple selon la surface, retirez le site de la règle et donnez un poids à chaque salle.
- Un site sans aucune salle garde sa part. Dans les lignes derrière les montants, elle figure sous le site, avec la règle qui l'y a laissée. Les salles d'un site sont celles du plan d'aujourd'hui, aussi pour les mois passés.
- Les chiffres disent ce qu'ils comptent. **Facturé moins charges d'exploitation enregistrées** n'est pas un bénéfice : ni amortissements, ni salaires, et seulement les frais bancaires que vous avez enregistrés. **Payé (enregistré)** reprend les paiements enregistrés, pas un solde bancaire rapproché. En dessous, la carte dit combien en a confirmé la banque : la part de ces paiements que portent les lignes bancaires importées, comptée dans le mois où chaque paiement a été déclaré, même si la banque l'a comptabilisé plus tard. Un paiement revenu n'est pas confirmé.
- Les amortissements ne sont connus que si les valeurs comptables confirmées par votre expert-comptable couvrent exactement les mois choisis ; sinon ils sont inconnus, jamais 0.
- Une charge qu'aucune règle ne répartit reste non affectée, jamais partagée à parts égales. La répartition est une analyse : aucun membre n'est facturé et aucun document ne change.
- Chaque ligne de coût est répartie une seule fois : un trimestre est donc, au centime près, la somme de ses mois. Une ligne d'achat qui nomme son poste, son bureau ou son étage y est comptée avant toute règle de catégorie ; une ligne qui ne nomme que son site et qu'aucune règle ne répartit est comptée sur le site. **Lignes derrière les montants** ouvre, pour chaque ressource et chaque site, les lignes de coût qui font son montant, avec la règle et la révision qui ont réparti chacune.
- Les règles de répartition demandent **Gérer les tarifs et règles de facturation**.

**Voir aussi:** [Analyse d'activité](#analyse-dactivité) · [Le registre des équipements](#le-registre-des-équipements)

<!-- anchor: user.advanced.overview -->
## Avancé

**Public:** Propriétaire · Opérateur·rice

Ce qui entoure le travail de tous les jours : le côté test d'un espace et le côté réel, les assistants, l'enregistreur de tâches et ses visites guidées, la démo, les applis sur chaque appareil, et que faire quand quelque chose ne fonctionne pas.

Dans ce chapitre :
- [Un espace a deux côtés](#un-espace-a-deux-côtés) · [Entrer d'un côté](#entrer-côté-réel-ou-côté-test) · [Un espace de test](#à-quoi-sert-un-espace-de-test) · [Qui peut déployer](#qui-peut-déployer-et-entrer-du-côté-réel) · [Déployer entre les côtés](#déployer-entre-les-deux-côtés) · [Situation de l'espace et archive de l'exercice](#situation-de-lespace-et-archive-de-lexercice)
- [Votre propre serveur](#faire-tourner-votre-propre-serveur) · [Quand une installation exige une application plus récente](#quand-une-installation-exige-une-application-plus-récente) · [Publier une nouvelle version](#publier-une-nouvelle-version--le-serveur-dabord)
- [Les assistants](#les-assistants--ce-que-cest) · [Connecter un assistant](#connecter-un-assistant) · [Les autorisations](#autorisations-et-confirmations-pour-les-assistants) · [Ce que les assistants peuvent faire](#ce-que-les-assistants-peuvent-faire-dans-un-espace) · [Rapports d'erreur](#rapports-derreur)
- [L'enregistreur de tâches](#lenregistreur-de-tâches-et-les-visites-guidées) · [Enregistrer une tâche](#enregistrer-une-tâche) · [Relire un enregistrement](#relire-modifier-et-exporter-un-enregistrement) · [Créer un guide](#créer-un-guide-à-partir-dun-enregistrement) · [Suivre un guide](#suivre-un-guide) · [Le menu rond](#le-menu-rond) · [Modifier un guide](#modifier-ou-réparer-un-guide) · [Confidentialité des enregistrements](#ce-quun-enregistrement-conserve)
- [L'espace de démonstration](#lespace-de-démonstration) · [Mode tournage](#mode-tournage)
- [Les plateformes](#deskilo-sur-vos-appareils) · [Détails pour l'assistance](#détails-pour-lassistance) · [Quand quelque chose ne fonctionne pas](#quand-quelque-chose-ne-fonctionne-pas)
- [Les mots de l'app](#les-mots-de-lapp) · [Accessibilité et clavier](#accessibilité-et-clavier) · [Plus d'aide](#où-trouver-plus-daide)

<!-- anchor: user.advanced.environments -->
### Un espace a deux côtés

**Public:** Propriétaire

Vous voulez un endroit pour essayer des choses sans toucher aux vraies réservations ni aux vraies factures. Un espace peut venir en paire : un côté test et un côté réel, avec le même nom.

<p><img src="images/user-advanced-environments.fr.bee5c9eb1.jpg" width="280"></p>

**Étapes**

1. Quand vous créez un espace, laissez coché **Créer la paire test et réel**. Les deux côtés vous appartiennent dès la première seconde.
2. Vous avez déjà un espace seul ? Ouvrez [Réglages](https://fdittgen-png.github.io/deskilo/#/settings), allez à **Gouvernance** et touchez **Créer son jumeau**. La configuration est copiée une fois.
3. À partir de là, les deux côtés sont indépendants. Seul un déploiement fait passer quelque chose de l'un à l'autre.

**Bon à savoir**

- Le côté test s'appelle **Test — pour essayer**. Le côté réel s'appelle **Réel — les factures sont dues**.
- Tout document imprimé du côté test porte un filigrane, pour qu'on ne le prenne pas pour un vrai.
- **Créer son jumeau** n'apparaît que lorsque la fonctionnalité **Paires d'environnements** est activée, et seulement pour le propriétaire. Le déploiement entre les côtés revient aux titulaires des droits de déploiement.
- Les membres, les réservations, les factures et les paiements ne sont jamais copiés d'un côté à l'autre.

**Voir aussi:** [Entrer d'un côté](#entrer-côté-réel-ou-côté-test) · [Un espace de test](#à-quoi-sert-un-espace-de-test)

<!-- anchor: user.advanced.enter-environment -->
### Entrer côté réel ou côté test

**Public:** Tout le monde

Vous voulez ouvrir un espace du côté dont vous avez besoin. Votre compte voit les deux côtés d'une paire, chacun avec son propre bouton.

**Étapes**

1. Ouvrez [Mes lieux](https://fdittgen-png.github.io/deskilo/#/me/spaces) et repérez l'entreprise.
2. Touchez **Ouvrir** pour le côté réel, ou **Ouvrir l'entreprise de test** pour le côté où s'entraîner.
3. Ou ouvrez [Profils](https://fdittgen-png.github.io/deskilo/#/profiles) : la paire forme une seule carte. Touchez-la, puis **Choisir un environnement** entre **Test** et **Réel**.

**Bon à savoir**

- Un côté où vous n'avez pas le droit d'entrer est grisé et ne fait rien.
- Une personne membre du côté réel est toujours membre du côté test aussi.
- Les réservations et les factures du côté test sont des essais. **Moi** signale chaque entreprise qui contient des données de test et ne compte jamais ses factures dans ce que vous devez.

**Voir aussi:** [Qui peut déployer](#qui-peut-déployer-et-entrer-du-côté-réel)

<!-- anchor: user.advanced.test-space -->
### À quoi sert un espace de test

**Public:** Propriétaire

Vous allez changer des prix, des règles ou le plan et vous voulez d'abord voir l'effet. Faites-le sur l'espace de test.

**Étapes**

1. Entrez côté test avec **Ouvrir l'entreprise de test**, dans [Mes lieux](https://fdittgen-png.github.io/deskilo/#/me/spaces).
2. Configurez, importez un fichier d'espace, invitez un collègue, émettez une facture d'essai, déplacez des places, imprimez.
3. Quand c'est bon, [déployez-le côté réel](#déployer-entre-les-deux-côtés).

**Bon à savoir**

- L'interrupteur **Type d’espace** dans [Réglages](https://fdittgen-png.github.io/deskilo/#/settings) (sous **Gouvernance**) indique de quel type est un espace. Seuls les propriétaires le voient.
- Déclarer un espace réel demande **Déclarer cet espace réel ?** — la bannière disparaît et les documents perdent leur filigrane. Les factures déjà émises gardent le filigrane qu'elles avaient.
- Ne déclarez l'espace réel que lorsque les factures qui quittent l'espace sont vraiment dues.
- **Décider comme deuxième personne (côté test)** : sur un côté test qui n'a jamais été réel, son propriétaire prend les décisions qui attendent une deuxième personne : une demande, une facture de fournisseur, un paiement, une créance, un avoir. La page nomme qui déciderait du côté réel, et l'historique indique que la décision a été prise seul du côté test. Un espace qui a été réel continue de demander à sa deuxième personne, même après son passage en test.
- Une facture, une relance ou une commande que vous envoyez par e-mail depuis le côté test vous parvient à vous, jamais au client ni au fournisseur. Son objet commence par [Test], et la page le dit avant l'envoi. Une notification du côté test dit dès le début qu'il s'agit d'un test.
- Sous l'interrupteur **Type d’espace**, le côté test d'une paire dit ce qu'il contient. **Afficher ici des noms inventés** remplace à l'écran les noms, les adresses et les photos par des inventés, de ce côté seulement ; rien de ce qui est enregistré ne change.
- Quand vous invitez quelqu'un, vous pouvez choisir s'il accède aussi à l'espace réel : **Donner aussi accès à l'espace réel**. Dans les deux cas, il rejoint l'espace de test.

**Voir aussi:** [Un espace a deux côtés](#un-espace-a-deux-côtés)

<!-- anchor: user.advanced.deploy-permissions -->
### Qui peut déployer et entrer du côté réel

**Public:** Propriétaire · Copropriétaire

Vous décidez qui peut toucher au côté réel. Trois permissions de la matrice des rôles en décident.

**Étapes**

1. Ouvrez [Rôles](https://fdittgen-png.github.io/deskilo/#/roles).
2. Repérez **Entrer dans l'espace réel**, **Déployer vers le côté test** et **Déployer vers le côté réel**.
3. Activez chacune pour les rôles qui en ont besoin.

**Bon à savoir**

- Les propriétaires et les copropriétaires détiennent les trois. Les administrateurs détiennent **Déployer vers le côté test** et **Entrer dans l'espace réel**. Les membres n'en ont aucune tant que vous ne la leur donnez pas.
- Qui peut déployer vers le côté réel peut toujours déployer vers le côté test.
- Un rôle n'entre du côté réel que tant qu'il détient **Entrer dans l'espace réel** : une invitation ou une adhésion du côté réel est refusée sinon, et l'app dit pourquoi.

**Voir aussi:** [La matrice des rôles](#la-matrice-des-rôles) · [Déployer entre les côtés](#déployer-entre-les-deux-côtés)

<!-- anchor: user.advanced.deploy -->
### Déployer entre les deux côtés

**Public:** Propriétaire · Copropriétaire · Administrateur·rice

Vous avez stabilisé la configuration d'un côté et vous voulez que l'autre l'ait aussi.

**Étapes**

1. Placez-vous du côté que vous voulez écrire, et ouvrez [Réglages](https://fdittgen-png.github.io/deskilo/#/settings) → **Gouvernance** → [Déploiement](https://fdittgen-png.github.io/deskilo/#/deployment).
2. Cochez ce qui doit voyager. Les entités sont regroupées en **Configuration**, **Données de base** et **Rapports** ; ce dont une entité a **besoin** est coché avec elle.
3. Touchez **Tirer depuis le réel…** (depuis le côté test) ou **Tirer depuis le test…** (depuis le côté réel).
4. Lisez l'aperçu : **Ce qui change côté réel**, ou côté test. Quand les deux côtés concordent, il indique **Aucun changement**.
5. Confirmez. La question nomme le côté qui est écrit : **Déployer dans cette entreprise de test ?** ou **Déployer dans cette entreprise réelle ?**

**Bon à savoir**

- Un déploiement va toujours dans le côté où vous vous trouvez. Rien ne peut être poussé par erreur sur l'autre côté.
- L'aperçu nomme chaque ligne qui n'arrive pas, avec la raison ; après le déploiement, vous lisez la même chose.
- Chaque déploiement est consigné dans le **Journal**. **Revenir en arrière** sur le dernier remet ce que le côté contenait avant.
- Les plans sont fusionnés : ce que seul ce côté possède est conservé, car une place peut porter une réservation. Les étiquettes de badge ne voyagent jamais.
- Les membres, les réservations, les factures, les paiements, les événements et les identifiants ne voyagent jamais.
- L'entrée n'apparaît que lorsque la fonctionnalité **Déploiements** est activée, que l'espace a un jumeau et que vous détenez une permission de déploiement.

**Voir aussi:** [Qui peut déployer](#qui-peut-déployer-et-entrer-du-côté-réel)

<!-- anchor: user.advanced.status-archive -->
### Situation de l'espace et archive de l'exercice

**Public:** Propriétaire · Administrateur·rice · Administrateur·rice facturation

Vous voulez un coup d'œil sur ce que l'espace a facturé et encaissé, et un fichier complet de l'année pour vos archives.

**Étapes**

1. Ouvrez [Situation de l'espace](https://fdittgen-png.github.io/deskilo/#/money/status). Choisissez les mois dans **Du** et **Au**.
2. Lisez **Facturé**, **Avoirs**, **Paiements lettrés**, **Paiements reçus**, **Dépenses remboursées**, **Dépenses réparties** et **Crédits accordés** ; **Net** fait la synthèse. Touchez l'imprimante pour **Imprimer la situation**.
3. Pour le fichier annuel, choisissez **Archive de l'exercice (zip)** dans les exports de factures.

**Bon à savoir**

- **Net** n'est ni un bénéfice ni un solde bancaire. Les paiements lettrés et les paiements reçus se recoupent : ne les additionnez pas.
- La situation apparaît lorsque la fonctionnalité **Situation de l'espace** est activée.
- Un espace de test produit des fichiers marqués DEV : ce ne sont pas les vrais livres.

**Voir aussi:** [Rapport de l'espace](#rapport-de-lespace)

<!-- anchor: user.advanced.own-server -->
### Faire tourner votre propre serveur

**Public:** Opérateur·rice · Propriétaire

Vous voulez les données de votre communauté sur un serveur que vous maîtrisez, ou vous faites partie d'une organisation qui en gère un.

**Étapes**

1. Lisez comment un serveur est installé dans [Comment faire tourner le vôtre](#comment-faire-tourner-le-vôtre).
2. Sur chaque appareil, pointez l'app vers lui : [Votre propre serveur](#votre-propre-serveur).
3. Vérifiez dans [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account) → **Serveurs connectés** : la liste indique les serveurs que ce compte utilise.

**Bon à savoir**

- L'app pointe vers un seul serveur pour la connexion ; **Cet appareil utilise** indique lequel. Les autres serveurs auxquels vous appartenez apparaissent sous **Serveurs connectés**.
- Une invitation n'est vérifiée que sur son propre serveur : rejoignez donc un espace pendant que l'app pointe vers le serveur qui l'a émise.
- Un opérateur peut activer les assistants pour toute l'installation — voir [Les autorisations](#autorisations-et-confirmations-pour-les-assistants).

**Voir aussi:** [Votre propre serveur](#votre-propre-serveur)

<!-- anchor: user.advanced.app-floor -->
### Quand une installation exige une application plus récente

**Public:** Opérateur·rice · Propriétaire

Une installation peut indiquer que seule une application plus récente peut l'utiliser. Vous voulez savoir quand c'est justifié et ce que verront vos testeurs et vos membres.

**Étapes**

1. Relevez le seuil seulement quand une ancienne application serait fausse, et non simplement incomplète : un correctif de sécurité, ou un changement de sens des données enregistrées. Une fonction manquante n'est pas une raison.
2. Relevez-le dans une modification à part, et seulement après que l'application plus récente a été disponible pour tous les testeurs et membres pendant la période de prise en charge. Les testeurs de l'installation de référence sont bloqués dès que le seuil est relevé.
3. Dites d'abord aux personnes quelle application installer et où : le store d'origine, la page des versions, ou le rechargement de l'application web.
4. Ensuite, ouvrez l'application sur un ancien appareil et vérifiez que **Cette application doit être mise à jour** apparaît.

**Bon à savoir**

- Une application sous le seuil voit un seul écran, **Cette application doit être mise à jour**, avec la façon de la mettre à jour sur sa plateforme, **Vérifier à nouveau**, **Réglages du serveur** et **Se déconnecter**. L'aide, la confidentialité et la démo restent ouvertes.
- Le seuil appartient à une seule installation : la même application continue de fonctionner sur toutes les autres installations de la personne. Quand seule l'installation d'une entreprise refuse l'application, seule cette entreprise affiche l'écran, qui propose alors aussi **Retour à Moi** ; vos autres entreprises restent ouvertes.
- Si le seuil ne peut pas être lu, l'application n'est pas bloquée. Un refus déjà lu reste en place jusqu'à ce qu'une réponse plus récente le lève, et l'application redemande au retour.
- Le seuil est une courtoisie pour les applications qui le connaissent, pas un verrou : les règles d'argent et de droits sont décidées par le serveur, quelle que soit l'application.

**Voir aussi :** [Faire tourner votre propre serveur](#faire-tourner-votre-propre-serveur) · [Plateformes](#deskilo-sur-vos-appareils)

<!-- anchor: user.advanced.releases -->
### Publier une nouvelle version : le serveur d'abord

**Public:** Opérateur·rice

Vous exploitez une installation et une nouvelle version de l'application arrive. Le serveur est toujours mis à jour avant l'application, et une ancienne application n'est jamais écartée sans prévenir.

**Étapes**

1. Mettez d'abord le serveur à jour : appliquez ses nouvelles migrations, puis ses fonctions. Rien ne change pour les membres : une application déjà installée continue de fonctionner, car le serveur ne fait qu'ajouter.
2. Publiez l'application. Avant tout envoi, le train de publication lit l'installation qu'il dessert et s'arrête, en nommant les migrations manquantes, quand l'installation est en retard, refuse la nouvelle application ou ne peut pas être lue. Une fois l'application publiée, la version du serveur y indique *À jour*, et une ancienne application indique *Le serveur est plus récent que cette app — mettez l'app à jour dès que possible*.
3. Enregistrez le jour où la nouvelle application est disponible sur chaque canal : [Profils](https://fdittgen-png.github.io/deskilo/#/profiles) → **Tous les espaces (opérateur de la plateforme)** → **Disponibilité des applications** → **Ajouter un justificatif**, un justificatif par canal, avec sa preuve. Les canaux comptés sont ceux promis sous **Réglages de la plateforme (valeurs par défaut)** → **Technique**.
4. Lisez le relèvement au plus tôt dans **Disponibilité des applications** : le jour où l'application est devenue disponible sur le dernier canal promis, plus le **Délai de prise en charge des anciennes applications**. Tant qu'un canal promis n'a pas de justificatif, le numéro indique *Pas encore dû* avec les canaux qui manquent.
5. À partir de ce jour, relevez l'application la plus ancienne acceptée par l'installation, dans une migration à part qui appelle d'abord `public.app_floor_raise_check(<numéro>)`. Avant ce jour, ou tant qu'un canal promis n'a pas de justificatif, la migration est refusée (DKY01) et rien n'en est appliqué. Une application sous le nouveau plancher affiche **Cette application doit être mise à jour** avec la façon de la mettre à jour sur sa plateforme ; rien de ce que le membre a saisi n'est perdu.

**Bon à savoir**

- Une application plus récente que son serveur indique *Mise à jour nécessaire : cette app a besoin du schéma …*. C'est le cas que l'ordre « le serveur d'abord » évite.
- Pour annuler un relèvement, abaissez de nouveau l'application la plus ancienne acceptée, ou supprimez ce seuil, dans une nouvelle migration : une application bloquée refonctionne à son prochain démarrage ou à son retour au premier plan.
- Le train de publication ne fait que lire l'installation : il n'applique aucune migration et ne change pas qui peut publier.
- Ne relevez jamais l'application la plus ancienne acceptée dans la migration qui a besoin de la nouvelle application : les testeurs de cette installation seraient bloqués dès qu'elle est appliquée.

**Voir aussi:** [Faire tourner votre propre serveur](#faire-tourner-votre-propre-serveur) · [Disponibilité des applications](#disponibilité-des-applications)

<!-- anchor: user.advanced.app-availability -->
### Disponibilité des applications

**Public:** Opérateur·rice

Vous exploitez l'installation et enregistrez depuis quand chaque application est disponible sur chaque canal où vous la promettez. Le jour où l'application la plus ancienne acceptée peut être relevée se compte à partir de ces justificatifs.

<!-- image: user-advanced-app-availability -->

**Étapes**

1. Ouvrez [Profils](https://fdittgen-png.github.io/deskilo/#/profiles) → **Tous les espaces (opérateur de la plateforme)** → **Disponibilité des applications**. Le haut nomme les canaux promis et le délai de prise en charge.
2. Quand une application est disponible sur un canal, touchez **Ajouter un justificatif** et saisissez son **Numéro de compatibilité**, le **Canal**, **Disponible depuis** (aujourd'hui au plus tard, compté en UTC) et la **Preuve** : une fiche de boutique, une page de version ou un commit servi.
3. Sous chaque numéro de compatibilité, du plus récent au plus ancien, lisez ses justificatifs et soit *Relèvement du plancher au plus tôt* avec sa date, soit *Pas encore dû* avec les canaux promis qui n'ont aucun justificatif de ce numéro ou d'un plus récent.
4. Pour rectifier un justificatif, touchez **Corriger** : le même formulaire, avec son numéro et son canal, enregistre un nouveau justificatif qui désigne celui qu'il corrige.

**Bon à savoir**

- Seul le propriétaire de la plateforme lit et enregistre les justificatifs.
- Le relèvement au plus tôt est le jour où une application de ce numéro ou d'un plus récent est devenue disponible sur le dernier canal promis, plus le délai de prise en charge.
- Un justificatif n'est jamais modifié ni supprimé. Parmi les justificatifs d'un même numéro et d'un même canal, le jour le plus tardif compte : une correction n'avance jamais le relèvement.
- Les canaux promis sont les réglages **Technique** sous **Réglages de la plateforme (valeurs par défaut)**. Sans canal promis, aucun jour n'est calculé et une migration qui relève le plancher est toujours refusée.

**Voir aussi:** [Publier une nouvelle version : le serveur d'abord](#publier-une-nouvelle-version--le-serveur-dabord)

<!-- anchor: user.advanced.assistants -->
### Les assistants : ce que c'est

**Public:** Tout le monde

Un assistant IA tel que Claude ou ChatGPT peut vérifier et réserver des choses pour vous dans DesKilo. Il agit en votre nom, uniquement dans les espaces et pour les actions que vous autorisez.

<p><img src="images/user-advanced-assistants-policy.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Assistants](https://fdittgen-png.github.io/deskilo/#/assistants). **Où vous en êtes ici** liste ce qui vous manque encore : **Connexion Google**, **Identité pour les assistants**, **Approbation de la base de données**, **Offre de l'espace de travail**, **Votre rôle**, **Votre consentement**, **Serveur**.
2. Descendez la liste ; chaque ligne dit qui fait l'étape suivante.

**Bon à savoir**

- Plusieurs personnes interviennent : vous, le propriétaire ou un administrateur de l'espace, un administrateur de la base et l'opérateur de l'installation. Personne ne peut tout ouvrir à lui seul.
- Activer les assistants n'accorde rien à personne par lui-même.
- Sous **Assistants connectés**, vous voyez ce qui est connecté et vous pouvez le **Déconnecter**. **Votre utilisation des assistants aujourd'hui** compte les **Demandes**, **Refusé**, **Appliquées** et **En attente de validation**.

**Voir aussi:** [Connecter un assistant](#connecter-un-assistant)

<!-- anchor: user.advanced.assistants-connect -->
### Connecter un assistant

**Public:** Membre · Administrateur·rice · Propriétaire

Vous voulez que votre assistant travaille avec vos propres réservations et votre compte.

**Étapes**

1. Ouvrez [Connecter un assistant](https://fdittgen-png.github.io/deskilo/#/assistants/connect). Sous **Avant de connecter**, chaque ligne doit indiquer **Fait**.
2. Sous **Quel assistant utilisez-vous ?**, choisissez **Claude**, **Claude Code**, **ChatGPT**, **Cursor**, **VS Code** ou **Autre**. Copiez-y **Votre adresse DesKilo pour les assistants** comme l'indiquent les étapes.
3. Connectez-vous quand l'assistant le demande, puis choisissez cet espace et ce que l'assistant peut y faire.
4. Touchez **Tester la connexion** et demandez à votre assistant : « Avec DesKilo, quelles sont mes réservations cette semaine ? »

**Bon à savoir**

- L'assistant lui-même vous demande d'approuver l'espace et chaque type d'opération ; rien n'est choisi à votre place.
- La connexion demande la fonctionnalité **Interface MCP** dans l'espace. Si elle est désactivée, l'écran vous renvoie vers Assistants.
- Ça ne marche pas ? **Tester la connexion** dit ce qu'elle attend encore.
- **Déconnecter** retire l'assistant de tous les espaces de cette base de données. Ce qu'il a déjà lu n'est pas repris.
- Si votre activité propose des cours ou des rendez-vous, votre assistant peut les lister, en réserver un pour vous (ou vous inscrire sur sa liste d'attente), annuler votre réservation et lister vos réservations et vos carnets. Il n'agit que pour vous, selon les mêmes règles que l'app : un cours pas encore ouvert, un cours complet sans liste d'attente ou un cours que rien de ce que vous détenez ne paie est refusé, avec la raison. Quand un cours se rejoint sur demande, votre assistant peut envoyer votre demande, avec un court message si vous le souhaitez, et la retirer tant qu'elle attend ; seule l'entreprise l'accepte ou la refuse, jamais un assistant.
- Si vous pouvez lire la liste des inscrits ou enregistrer les arrivées, votre assistant peut le faire pour vous aussi : lister les cours et les rendez-vous de votre journée, voir qui est inscrit à un cours, enregistrer l'arrivée d'une personne, marquer une personne comme absente et ajouter une personne sans réservation. Si vous prenez des rendez-vous pour des clients, il peut trouver l'un de vos clients par son nom et lui prendre un rendez-vous. Il demande les mêmes droits que l'app et donne les mêmes raisons quand il refuse. Un nouveau client n'est créé qu'après votre confirmation dans l'app. Si vous réservez des salles, il peut en réserver une pour vous, pour l'établissement ou pour votre propre travail, une fois que vous l'avez confirmé dans l'app.

**Voir aussi:** [Les autorisations](#autorisations-et-confirmations-pour-les-assistants)

<!-- anchor: user.advanced.assistants-approve -->
### Autorisations et confirmations pour les assistants

**Public:** Propriétaire · Opérateur·rice

Les assistants sont autorisés par couches, pour qu'une personne ne puisse pas en activer un seule.

**Étapes**

1. Le propriétaire de l'espace (ou celui qui gère les intégrations) ouvre [Configuration des assistants](https://fdittgen-png.github.io/deskilo/#/settings/assistant-setup) et la descend : **Activer les assistants pour cet espace de travail**, **Choisir ce que les assistants peuvent faire**.
2. Chaque membre demande une fois : **Demander l'autorisation**. Un administrateur de la base décide dans [Autorisations des assistants](https://fdittgen-png.github.io/deskilo/#/database/assistant-approvals) avec **Approuver** ou **Rejeter**.
3. L'opérateur de l'installation ouvre [Installation : assistants](https://fdittgen-png.github.io/deskilo/#/installation/assistants) et touche **Activer pour tous les espaces**. La page liste aussi les **Administrateurs de la base** et les **Clients d'assistant**, chacun **Approuvé**, **Bloqué** ou **En attente d'approbation**.
4. Quand un assistant envoie une demande à fort impact, on vous demande : **Confirmer une demande d'assistant**. **Confirmer** lui laisse envoyer cette demande précise une seule fois ; **Refuser** ne fait rien.

**Bon à savoir**

- Les autorisations et les modifications de l'installation demandent votre second facteur.
- L'autorisation expire ; l'écran indique les jours restants et vous la demandez à nouveau.
- Une demande confirmée suit toujours les règles de validation de l'espace.
- Sans autre administrateur de la base, l'opérateur autorise l'accès, avec un motif, pour 30 jours au plus.
- Sous **Adresse de l'appelant**, l'opérateur indique quel en-tête de requête donne l'adresse d'un visiteur de la recherche de disponibilités : **Derrière Cloudflare**, **Votre proxy** ou **Aucun**. La limite par visiteur ne lit que cet en-tête ; avec **Aucun**, seul le plafond de chaque entreprise s'applique.

**Voir aussi:** [Ce que les assistants peuvent faire](#ce-que-les-assistants-peuvent-faire-dans-un-espace)

<!-- anchor: user.advanced.assistants-policy -->
### Ce que les assistants peuvent faire dans un espace

**Public:** Propriétaire · Administrateur·rice

Vous décidez quels services un espace propose aux assistants.

**Étapes**

1. Ouvrez [Accès des assistants](https://fdittgen-png.github.io/deskilo/#/settings/assistants).
2. Activez **Proposer les services d'assistant**.
3. Sous **Données sur lesquelles un assistant peut agir**, choisissez **Ses propres données** ou **Tout l'espace**.
4. Cochez les opérations, par groupes : **Réservations et compte personnels**, **Demandes financières**, **Demandes d'adhésion**, **Validations**, **Cours, rendez-vous et clients**.
5. Touchez **Enregistrer**.

**Bon à savoir**

- Les opérations se lisent comme « Voir les places libres », « Réserver une place pour vous », « Vous enregistrer à l'arrivée » ou « Annuler vos réservations qui n'ont pas commencé ».
- Les assistants reçoivent des réponses réduites au minimum. **Détails facultatifs** permet d'en autoriser davantage ; chaque personne choisit tout de même pour elle-même.
- Les assistants déjà connectés ne reçoivent de nouveaux services que lorsque chaque personne approuve à nouveau.
- Activez d'abord la fonctionnalité **Interface MCP** dans [Fonctionnalités](https://fdittgen-png.github.io/deskilo/#/features). Elle est désactivée par défaut.
- C'est réservé aux personnes qui détiennent la permission d'intégrations ; les propriétaires l'ont toujours.

**Voir aussi:** [Un interrupteur de fonctionnalité](#un-interrupteur-de-fonctionnalité)

<!-- anchor: user.advanced.error-reports -->
### Rapports d'erreur

**Public:** Opérateur·rice

Vous exploitez l'installation et voulez voir ce qui s'est mal passé dans les applications qui y sont connectées.

<!-- image: user-advanced-error-reports -->

**Étapes**

1. Ouvrez [Installation : assistants](https://fdittgen-png.github.io/deskilo/#/installation/assistants).
2. Touchez **Rapports d'erreur**. Les plus récents viennent en premier.
3. Touchez un rapport pour lire sa pile, masquée par l'application. **Rapports plus anciens** lit les suivants.

**Bon à savoir**

- Un rapport a pour titre le nom que le programme donne à la partie en échec ; une application plus ancienne n'en envoie pas, et le type d'erreur prend alors sa place. En dessous figurent le type d'erreur et l'endroit de l'application, la version de l'application, la plateforme, l'heure et son code. Il ne contient jamais ce qu'une personne a saisi, une adresse e-mail, le nom d'une personne ou une clé.
- Seul l'opérateur de l'installation les lit ; les entreprises de l'installation ne les voient jamais.
- Dans les paramètres, **Rapports d'erreur par personne et par heure**, **Taille maximale d'un rapport d'erreur** et **Durée de conservation des rapports d'erreur** fixent combien en arrivent, leur taille et leur durée. Chaque personne peut désactiver les rapports sur son appareil.

**Voir aussi:** [Envoyer les rapports d'erreur](#envoyer-les-rapports-derreur)

<!-- anchor: user.advanced.diagnostics -->
### Diagnostic

**Public:** Opérateur·rice

Vous gérez l'installation et voulez voir, au même endroit, ce qui s'est mal passé dans les apps et où passe le temps de chaque formulaire.

**Étapes**

1. Ouvrez **Lieux**. En tant qu'opérateur de l'installation, vous voyez **Diagnostic** à côté de **Créer une entreprise**.
2. **Erreurs** liste les rapports d'erreur, les plus récents d'abord, comme sous Rapports d'erreur.
3. **Temps de chargement** liste les formulaires ouverts dans la période choisie (le dernier jour, la dernière semaine ou les deux dernières), les plus lents d'abord : combien de fois chacun a été ouvert, le temps habituel d'affichage et celui des ouvertures lentes.
4. Touchez un formulaire pour voir où son temps est passé : les données chargées, les appels au serveur, les tâches comme un PDF et les images lentes, chacun avec son total, son cas lent et son plus long, puis les attentes les plus longues du formulaire.
5. **Entreprises** montre à quel point le serveur est rempli : combien d'entreprises il héberge et combien il en accepte, la taille de la base de données, les personnes ayant un compte et les tables les plus grandes. **Modifier la limite** fixe le nombre et, avec **Accepter de nouvelles entreprises**, ferme ou ouvre le serveur. Votre second facteur est demandé. En dessous, **Autres serveurs avec lesquels ce serveur travaille** nomme les serveurs dont les entreprises peuvent se connecter à celles d’ici : **Ajouter un serveur** et **Retirer le serveur** changent la liste.

**Bon à savoir**

- Les temps n'arrivent que des entreprises qui ont activé **Temps des formulaires**, et seulement des personnes dont le réglage Confidentialité autorise les rapports d'erreur.
- Un temps nomme le formulaire par son modèle d'adresse et ce qu'il a attendu par son nom, jamais un identifiant, une saisie, une adresse e-mail ou un nom ; l'installation les nettoie encore avant de les garder.
- Dans les paramètres, **Temps de formulaires par personne et par heure**, **Plus court temps de formulaire conservé**, **Conserver les temps de formulaires** et **Temps de formulaires par envoi** fixent combien en arrivent et pour combien de temps.
- Un serveur accepte 50 entreprises tant que vous ne changez pas ce nombre ; une entreprise et sa copie de test comptent pour une. Vous recevez un avis à 80 pour cent et quand le serveur est plein. Un nombre plus bas ou un serveur fermé bloque seulement les nouvelles entreprises : celles qui existent continuent.

**Voir aussi:** [Rapports d'erreur](#rapports-derreur)

<!-- anchor: user.advanced.recorder -->
### L'enregistreur de tâches et les visites guidées

**Public:** Tout le monde

Vous voulez montrer à quelqu'un comment se fait une tâche, ou qu'on vous la montre. Enregistrez la tâche une fois, transformez-la en guide et suivez-la pas à pas sur la vraie app.

<p><img src="images/user-advanced-wizard.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez l'[Assistant de tâches](https://fdittgen-png.github.io/deskilo/#/task-wizard) : dans le menu sur un grand écran, ou sous **Aide** dans [Confidentialité et compte](https://fdittgen-png.github.io/deskilo/#/me/account).
2. **Guides** contient vos propres guides et ceux qui viennent avec l'app, comme **Réserver une place**.
3. **Enregistrements** liste les tâches que vous avez enregistrées, et **Enregistrer une tâche** en commence une nouvelle.
4. **Outils** ouvre un fichier de tâche sans compte.

**Bon à savoir**

- Tout reste sur votre appareil jusqu'à ce que vous l'exportiez.
- L'enregistreur de tâches est une fonctionnalité (**Enregistreur de tâches**). Quand elle est désactivée, l'assistant de tâches n'apparaît pas dans les menus.
- Vous devez être connecté pour enregistrer ou suivre un guide.

**Voir aussi:** [Enregistrer une tâche](#enregistrer-une-tâche) · [Suivre un guide](#suivre-un-guide)

<!-- anchor: user.advanced.recorder-record -->
### Enregistrer une tâche

**Public:** Tout le monde

Vous voulez garder la trace de ce que vous faites, pour en tirer un document ou un guide.

<p><img src="images/user-advanced-record.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Dans l'[Enregistreur de tâches](https://fdittgen-png.github.io/deskilo/#/task-recorder), lisez **Avant d'enregistrer**.
2. Touchez **Commencer l'enregistrement**.
3. Faites la tâche comme d'habitude, sur n'importe quel écran de l'espace ou de [Moi](https://fdittgen-png.github.io/deskilo/#/me).
4. Utilisez la barre qui affiche **Enregistrement en cours** pour **Pause**, **Reprendre**, **Ajouter une note** ou **Arrêter**.

**Bon à savoir**

- Un enregistrement dure jusqu'à 500 étapes ou 30 minutes, et il est supprimé de l'appareil après 30 jours. Un fichier que vous avez exporté reste là où vous l'avez enregistré. La suppression a lieu au prochain démarrage de l’application, pas pendant que vous consultez la liste. Un enregistrement illisible reste dans la liste jusqu’à ce que vous le supprimiez.
- Chaque étape nomme l'écran, l'action et ce que l'app a répondu, comme **Réservé** ou **Refusé**.
- La connexion, le paiement, les messages et les autres écrans protégés ne laissent qu'un repère.
- Si vous passez à un autre compte ou à un autre espace, l'enregistrement s'arrête.
- La page d'un devis, d'une commande, d'un article ou d'une facture s'enregistre aussi. L'enregistrement dit qu'un devis était ouvert, jamais lequel.

**Voir aussi:** [Confidentialité des enregistrements](#ce-quun-enregistrement-conserve)

<!-- anchor: user.advanced.recorder-review -->
### Relire, modifier et exporter un enregistrement

**Public:** Tout le monde

Vous voulez vérifier ce qui a été capturé avant de le partager.

**Étapes**

1. Dans l'[Assistant de tâches](https://fdittgen-png.github.io/deskilo/#/task-wizard), touchez un enregistrement sous **Enregistrements**.
2. Lisez les étapes. Touchez **Exclure de l'export** sur toute étape dont vous ne voulez pas ; **Remettre** la rétablit.
3. Regardez **Ce que le fichier contiendra**.
4. Choisissez **Exporter un fichier**, **Exporter un paquet de tâche** ou **Exporter en document Word**.

**Bon à savoir**

- Exclure une étape ne change que l'export. L'enregistrement sur l'appareil reste inchangé.
- Pour lire un fichier venant de quelqu'un d'autre, utilisez **Ouvrir un fichier de tâche** dans l'[Atelier de tâches](https://fdittgen-png.github.io/deskilo/#/task-workbench). Rien n'est envoyé, et aucun compte n'est nécessaire.
- Un fichier abîmé, ou créé par une version plus récente, est refusé avec un message clair.
- **Supprimer de cet appareil** supprime l'enregistrement ; les fichiers exportés ne sont pas touchés.

**Voir aussi:** [Créer un guide](#créer-un-guide-à-partir-dun-enregistrement)

<!-- anchor: user.advanced.guide-make -->
### Créer un guide à partir d'un enregistrement

**Public:** Tout le monde

Vous voulez que d'autres suivent une tâche que vous avez enregistrée.

**Étapes**

1. Dans l'[Assistant de tâches](https://fdittgen-png.github.io/deskilo/#/task-wizard), touchez **Créer un guide** à côté d'un enregistrement. Ou choisissez **Ajouter un guide** → **À partir d'un de mes enregistrements** ou **À partir d'un fichier ou paquet de tâche**.
2. Vérifiez le brouillon. Chaque étape est écrite comme le lecteur la verra.
3. Donnez-lui un nom sous **Nom du guide**.
4. Touchez **Ajouter à mes guides**.

**Bon à savoir**

- Le guide est conservé sur votre appareil sous **Guides**. Un guide peut être modifié ou supprimé : **Supprimer ce guide** ne touche pas à son enregistrement.
- Un guide contient au plus 100 étapes. Si l'enregistrement en compte davantage, l'application indique combien et vous choisissez celles à reprendre sous **Choisir les étapes**. L'enregistrement les garde toutes.
- Si une action a été refusée puis refaite, le guide ne la demande qu'une fois.
- Une étape qui réserve attend la vraie réponse. Rien n'est fait à la place du lecteur.
- **Enregistrer le guide** l'écrit dans un fichier que vous pouvez transmettre.

**Voir aussi:** [Modifier un guide](#modifier-ou-réparer-un-guide)

<!-- anchor: user.advanced.guide-play -->
### Suivre un guide

**Public:** Tout le monde

Vous voulez être guidé dans une tâche sur les vrais écrans.

**Étapes**

1. Dans l'[Assistant de tâches](https://fdittgen-png.github.io/deskilo/#/task-wizard), touchez **Lancer le guide** à côté de l'un des guides.
2. Un panneau affiche Étape 1 sur … et ce qu'il faut faire, par exemple « Touchez « Réserver ». » ou « Remplissez « … », puis quittez le champ. »
3. Touchez **Ouvrir et mettre en évidence** pour aller au bon écran et voir le contrôle repéré.
4. Faites l'étape vous-même. Le guide s'en aperçoit et passe à la suivante. Pour une étape de lecture, touchez **Fait**.

**Bon à savoir**

- Utilisez **Retour** et **Passer**, et ouvrez **Toutes les étapes** pour voir chacune comme **À faire**, **En attente**, **Fait**, **Pris en compte** ou **Passé**.
- Une étape facultative propose **Passer** ; toute autre, **Continuer sans cette étape**. Vous pouvez travailler dans un autre ordre : une étape que le guide n'a pas vue est **Non vue**, et la fin dit combien ont été laissées de côté.
- Une étape qui réserve attend la réponse : **En attente du résultat…**. Si elle est refusée, le guide dit quoi essayer ; si aucune réponse n'est venue, il vous demande de vérifier avant de réessayer.
- Une étape sur un élément précis vous demande de l'ouvrir, par exemple « Ouvrez le devis voulu. », et son bouton ouvre la liste. Une fois l'élément ouvert, le guide y reste.
- Si vous avez saisi quelque chose sans l'enregistrer, le guide demande avant d'ouvrir une autre page.
- **Arrêter le guide** y met fin. Rien n'est annulé.
- Le guide appartient à l'espace où vous avez fait sa première étape. Dans un autre, il se met en pause et nomme les deux ; revenez et touchez **Reprendre**. Il se met aussi en pause quand le compte change ou quand l'enregistreur de tâches est désactivé.

**Voir aussi:** [Le menu rond](#le-menu-rond)

<!-- anchor: user.advanced.guide-circle -->
### Le menu rond

**Public:** Tout le monde

Vous avez besoin de tout l'écran pour travailler, mais vous voulez garder le guide à portée de main. Réduisez-le.

**Étapes**

1. Dans le panneau du guide, touchez **Réduire le guide**. Il se réduit en un petit rond.
2. Touchez le rond pour un menu : Afficher le guide (étape … sur …), **Ouvrir et mettre en évidence**, un bouton vers la page de l'étape, **Fait**, **Passer**, **Retour**, **Reprendre** et **Arrêter le guide**.
3. Choisissez **Afficher le guide** pour rouvrir le panneau.

**Bon à savoir**

- Le menu ne propose que ce qui a du sens maintenant : **Reprendre** seulement pendant une pause, **Fait** seulement pour une étape de lecture.
- **Fermer** sur le panneau le masque ; le guide lui-même reste où il en était.
- Ouvrir et mettre en évidence vous emmène à la page de l'étape et désigne le contrôle ; le bouton de page vous emmène à la page seulement.

**Voir aussi:** [Suivre un guide](#suivre-un-guide)

<!-- anchor: user.advanced.guide-edit -->
### Modifier ou réparer un guide

**Public:** Tout le monde

Un guide se lit mal, ou une étape pointe vers la mauvaise page. Corrigez-le dans le brouillon.

**Étapes**

1. Dans l'[Assistant de tâches](https://fdittgen-png.github.io/deskilo/#/task-wizard), touchez **Modifier** à côté de votre guide.
2. Sur une étape, touchez **Écrire le texte** et saisissez votre propre texte.
3. Sous **Destination de l’étape**, choisissez la page à laquelle l'étape renvoie. Touchez **Ouvrir et mettre en évidence** pour vérifier.
4. Avec les boutons d’une étape, déplacez-la vers le haut ou le bas, ajoutez une note en dessous, réunissez-la avec l’étape suivante ou supprimez-la. Sous **En cas de refus**, écrivez ce qu’il faut faire alors. **Annuler** revient sur la dernière modification.
5. Activez **Le lecteur peut la passer** pour une étape facultative.
6. Touchez **Enregistrer les modifications**.

**Bon à savoir**

- Quitter avec des modifications pose d’abord la question. Démarrer le guide ou montrer une étape conserve vos modifications : l’[assistant de tâches](https://fdittgen-png.github.io/deskilo/#/task-wizard) les affiche sous **Pas encore enregistré**. Fermer l’application les perd ; enregistrez-les à la fin.
- Une étape marquée **Une instruction encore à écrire** attend vos mots. **Une étape que l'enregistreur ne sait pas décrire** et **Faites cette étape vous-même** sont faites par le lecteur.
- Les étapes sur des écrans protégés, comme le paiement, demandent au lecteur de les faire seul.
- Vous ne pouvez pas faire attendre à un guide un résultat que son action n'a pas ; cette partie est fixée.
- Un guide qui nomme des étapes que cette version ne connaît pas peut être lu, mais pas suivi.

**Voir aussi:** [Créer un guide](#créer-un-guide-à-partir-dun-enregistrement)

<!-- anchor: user.advanced.recorder-privacy -->
### Ce qu'un enregistrement conserve

**Public:** Tout le monde

Vous voulez savoir exactement ce qui ne laisse aucune trace.

**Étapes**

1. Ouvrez l'[Enregistreur de tâches](https://fdittgen-png.github.io/deskilo/#/task-recorder).
2. Lisez **Avant d'enregistrer**.
3. Laissez **Enregistrer les valeurs (pour un rapport de problème)** désactivé, sauf si un développeur vous l'a demandé.

**Bon à savoir**

- Normalement, un enregistrement ne conserve jamais ce que vous saisissez, ni les noms, montants, messages, codes ou mots de passe.
- Avec les valeurs activées, il conserve aussi ce que vous saisissez et choisissez, pour qu'un développeur puisse reproduire un problème. Les mots de passe, les données de paiement, les adresses e-mail et les numéros de téléphone ne sont toujours jamais conservés. L'exporter demande **Cet enregistrement contient des valeurs**.
- Rien n'est envoyé : vous décidez de ce que vous exportez.
- Ne partagez un fichier qu'avec des personnes qui peuvent voir ce que vous avez saisi.

**Voir aussi:** [Enregistrer une tâche](#enregistrer-une-tâche)

<!-- anchor: user.advanced.demo -->
### L'espace de démonstration

**Public:** Tout le monde

Vous voulez regarder autour de vous avant de vous engager. La démo est un espace inventé, ouvert à tous, sans compte.

**Étapes**

1. Sur l'écran de connexion, touchez **Explorer l'espace de démonstration**.
2. Lisez la courte note, puis touchez **Commencer**.
3. Touchez **Voir en tant que** dans la bande en haut : les quatre regards se déplient, **Le propriétaire**, **Un administrateur**, **Un membre** et **La tablette d’accueil**, l’actuel marqué. Choisissez-en un pour voir le même espace à travers lui.
4. Touchez **Réinitialiser la démo** et confirmez pour la remettre comme au départ (ce que vous y avez fait est perdu), ou touchez **Quitter la démo**.

**Bon à savoir**

- Tout est inventé : les personnes, les réservations et les factures. Rien n'atteint un vrai espace et rien ne quitte votre appareil.
- Une bannière indique **Démo** sur chaque écran.
- Fermer l'app oublie la session.
- L'offre n'apparaît que lorsque la fonctionnalité **L'espace de démonstration** est activée.

**Voir aussi:** [Mode tournage](#mode-tournage)

<!-- anchor: user.advanced.filming -->
### Mode tournage

**Public:** Propriétaire

Vous devez montrer votre vrai espace — dans une vidéo, une image ou une présentation — sans montrer ses membres.

**Étapes**

1. Ouvrez [Fonctionnalités](https://fdittgen-png.github.io/deskilo/#/features) et cherchez **Mode tournage**.
2. Activez-le. Une bannière indique **Mode tournage — personnes inventées** sur chaque écran.
3. Filmez. Quand vous avez fini, désactivez-le.

**Bon à savoir**

- Chaque nom, e-mail, numéro de téléphone, adresse et photographie devient une personne inventée, la même partout. Le plan, les réservations et les chiffres restent réels.
- Tant qu'il est activé, les formulaires d'identité refusent d'enregistrer, pour que des données inventées ne puissent pas écraser les vraies.
- Il ne peut pas masquer ce que quelqu'un a saisi, comme un message ou le libellé d'une place. Relisez l'écran avant de filmer.
- Pour une image qui n'a pas besoin de montrer cet espace, utilisez [la démo](#lespace-de-démonstration).

**Voir aussi:** [Un interrupteur de fonctionnalité](#un-interrupteur-de-fonctionnalité)

<!-- anchor: user.advanced.platforms -->
### DesKilo sur vos appareils

**Public:** Tout le monde

Vous voulez utiliser DesKilo là où vous travaillez. Le même compte et les mêmes données vous suivent.

**Étapes**

1. **Android :** rejoignez le test fermé sur Google Play.
2. iPhone et iPad : rejoignez la bêta via TestFlight.
3. **Ordinateur :** une image disque macOS ou un installateur Windows depuis la page des versions ; ou ouvrez simplement l'app web.
4. **Navigateur :** ouvrez l'adresse que publie votre espace. Rien à installer.

**Bon à savoir**

- Une place réservée sur un téléphone apparaît un instant plus tard dans un onglet du navigateur.
- L'image disque macOS de la page des versions est signée et notariée par Apple ; ouvrez-la normalement.
- L'installateur Windows n'est pas signé : Windows SmartScreen signale un éditeur inconnu ; choisissez Informations complémentaires, puis Exécuter quand même.
- La lecture d'une étiquette de chaise fonctionne dans les navigateurs Chromium sur Android (HTTPS et un toucher nécessaires) ; les apps Android et iPhone lisent directement les étiquettes.
- Une version sans services Google, sans notifications push dans le cloud, est préparée pour F-Droid ; si elle peut déjà être installée depuis F-Droid, la [page d'état F-Droid](https://github.com/fdittgen-png/deskilo/blob/master/docs/guides/fdroid.md#status) le dit. Sur cette version, les notifications sont locales et la boîte de réception fait foi.
- Les mises à jour arrivent par le canal depuis lequel vous avez installé l'app : Google Play, TestFlight, la page des versions, ou en rechargeant l'app web.

**Voir aussi:** [Votre badge](#votre-badge)

<!-- anchor: user.advanced.support -->
### Détails pour l'assistance

**Public:** Tout le monde

Vous contactez l'assistance et vous voulez envoyer ce qui l'aide, sans rien exposer de privé.

<p><img src="images/user-advanced-support.fr.b8fa17aa9.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Aide](https://fdittgen-png.github.io/deskilo/#/help) et touchez l'icône d'assistance (**Détails pour l’assistance**).
2. Choisissez **Dernière heure** ou **Dernières 24 heures**.
3. Touchez **Préparer l’aperçu** et lisez ce qu'il contient : Aperçu : … octets.
4. Touchez **Enregistrer**, puis envoyez le fichier.

**Bon à savoir**

- Seuls des comptages d'événements bornés et des vérifications connues sont inclus. Les identités, les adresses de serveur, les identifiants, les données métier et les journaux bruts sont exclus.
- Un fichier partagé ne peut pas être révoqué.
- Si le contexte a changé, l'écran vous demande de préparer un nouvel aperçu.
- Un opérateur peut lancer `doctor --support-json` pour le côté serveur.

**Voir aussi:** [Quand quelque chose ne fonctionne pas](#quand-quelque-chose-ne-fonctionne-pas)

<!-- anchor: user.advanced.troubleshooting -->
### Quand quelque chose ne fonctionne pas

**Public:** Tout le monde

Quelque chose semble anormal. Essayez ceci, dans l'ordre.

**Étapes**

1. Cherchez un message à l'écran ; la plupart disent quoi faire. « Une erreur est survenue. Veuillez réessayer. » mérite un nouvel essai.
2. Vérifiez que vous êtes du côté que vous croyez : **Ouvrir** ou **Ouvrir l'entreprise de test** dans [Mes lieux](https://fdittgen-png.github.io/deskilo/#/me/spaces).
3. Vérifiez [Fonctionnalités](https://fdittgen-png.github.io/deskilo/#/features) : une fonction absente du menu est généralement une fonctionnalité désactivée. Seul un propriétaire peut la changer.
4. Vérifiez le serveur sous [Votre propre serveur](#votre-propre-serveur) : **Cet appareil utilise** le nomme.
5. Préparez les [Détails pour l'assistance](#détails-pour-lassistance) et envoyez-les.

**Bon à savoir**

- Ce que vous voyez dépend de votre rôle : un écran absent peut être une question de permission. Demandez à votre propriétaire.
- Les administrateurs peuvent activer le **Mode développeur** sous **Avancé** dans [Réglages](https://fdittgen-png.github.io/deskilo/#/settings). Il ajoute un écran [Développeur](https://fdittgen-png.github.io/deskilo/#/developer) où **Exporter le journal** et **Vider le journal** aident l'assistance. Il s'applique à tous les membres de l'espace.
- Vous pouvez aussi signaler un bug depuis la section À propos de l'app : **Signaler un bug / suggérer une fonctionnalité**.
- Un guide bloqué sur **En attente du résultat…** signifie qu'aucune réponse n'est arrivée : vérifiez le résultat avant de réessayer.

**Voir aussi:** [Détails pour l'assistance](#détails-pour-lassistance)

<!-- anchor: user.advanced.glossary -->
### Les mots de l'app

**Public:** Tout le monde

Les mots que vous rencontrez le plus, et ce qu'ils signifient ici.

| Mot | Ce que cela signifie |
|---|---|
| **Espace** (aussi appelé espace de travail) | Un lieu géré par une communauté : son plan, ses membres, ses règles et son argent. Vous pouvez en rejoindre plusieurs. |
| **Moi** | Votre propre compte : profil, messages, espaces et réglages, dans tous vos espaces. |
| **Plan** | Soit le plan au sol à partir duquel vous réservez, soit une formule d'adhésion — voir **Membres et forfaits**. |
| **Niveau** | Un étage ou une zone du plan. Un niveau peut être réservé en entier quand la fonctionnalité est activée. |
| **Table** | Une place réservable. Les bureaux et les salles regroupent des tables. |
| Demi-journée | L'unité dans laquelle les réservations et les abonnements sont comptés. |
| **Validation** | Une règle qui dit qu'une action demande une ou plusieurs confirmations avant de compter. |
| **Événements** | Le fil de ce qui s'est passé, avec en haut les décisions qui vous attendent. |
| **Borne** | Une tablette partagée à la porte où les personnes s'enregistrent avec un badge. |
| Fonctionnalité | Une fonction que le propriétaire active ou désactive pour tout l'espace. |
| **Rôle** | Ce qu'une personne peut faire dans un espace. Les permissions se règlent par rôle. |
| **Environnement** | Le côté test ou le côté réel d'un espace. |
| Jumeau | L'autre côté d'une paire. |
| **Déploiement** | Faire passer la configuration d'un côté d'une paire à l'autre. |
| **Assistant** | Un outil d'IA connecté à votre compte, qui n'agit que comme vous l'autorisez. |
| Opérateur·rice | La personne qui fait tourner l'installation avec laquelle l'app communique. |

**Bon à savoir**

- Les propriétaires peuvent changer les mots qu'un espace utilise sous **Vocabulaire** ; l'app affiche alors ceux de l'espace.

**Voir aussi:** [Vocabulaire](#vocabulaire)

<!-- anchor: user.advanced.accessibility -->
### Accessibilité et clavier

**Public:** Tout le monde

Vous voulez que l'app s'adapte à votre façon de travailler.

**Étapes**

1. Choisissez un aspect sous [Réglages](https://fdittgen-png.github.io/deskilo/#/settings) : **Thème**, **Langue**, **Nombres et dates**.
2. Pour des écrans plus calmes, activez le réglage de réduction des animations de votre appareil.
3. Sur un ordinateur, appuyez sur Échap dans un assistant pour revenir en arrière.

**Bon à savoir**

- Le réglage de réduction des animations de l'appareil l'emporte toujours sur la fonctionnalité **Animations de l'interface** ; un propriétaire peut aussi désactiver cette fonctionnalité.
- Quitter un assistant avec des modifications non enregistrées demande d'abord confirmation : **Continuer** ou **Abandonner**.
- Les commandes portent des libellés textuels, afin qu'un lecteur d'écran les annonce.
- Sur le web et sur un ordinateur, une fenêtre large affiche le menu à côté du contenu.

**Voir aussi:** [Thème](#thème) · [Langue de l'application](#langue-de-lapplication)

<!-- anchor: user.advanced.help -->
### Où trouver plus d'aide

**Public:** Tout le monde

Vous êtes bloqué sur un champ ou sur un écran.

**Étapes**

1. Touchez le **?** à côté d'un champ : le guide s'ouvre sur ce champ.
2. Ouvrez [Aide](https://fdittgen-png.github.io/deskilo/#/help) pour tout le guide ; **Sommaire** saute à un chapitre.
3. Les astuces d'un écran peuvent être écartées avec **Masquer l'astuce** ; **Astuce suivante** et **Astuce précédente** les font défiler, **En savoir plus** ouvre le guide.
4. Pour revoir les astuces écartées, utilisez **Réafficher les astuces d'aide** dans vos réglages.

**Bon à savoir**

- Le guide fonctionne hors ligne, dans votre langue.
- Votre administrateur peut répondre aux questions sur votre espace ; les Détails pour l'assistance aident quand il s'agit de l'app.

**Voir aussi:** [Réafficher les astuces](#rétablir-les-astuces) · [Détails pour l'assistance](#détails-pour-lassistance)
