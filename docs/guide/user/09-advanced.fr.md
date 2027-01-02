<!-- anchor: user.advanced.overview -->
## Avancé

**Public:** Propriétaire · Opérateur·rice

Ce qui entoure le travail de tous les jours : le côté test d'un espace et le côté réel, les assistants, l'enregistreur de tâches et ses visites guidées, la démo, les applis sur chaque appareil, et que faire quand quelque chose ne fonctionne pas.

Dans ce chapitre :
- [Un espace a deux côtés](help:user.advanced.environments) · [Entrer d'un côté](help:user.advanced.enter-environment) · [Un espace de test](help:user.advanced.test-space) · [Qui peut déployer](help:user.advanced.deploy-permissions) · [Déployer entre les côtés](help:user.advanced.deploy) · [Situation de l'espace et archive de l'exercice](help:user.advanced.status-archive)
- [Votre propre serveur](help:user.advanced.own-server) · [Quand une installation exige une application plus récente](help:user.advanced.app-floor) · [Publier une nouvelle version](help:user.advanced.releases)
- [Les assistants](help:user.advanced.assistants) · [Connecter un assistant](help:user.advanced.assistants-connect) · [Les autorisations](help:user.advanced.assistants-approve) · [Ce que les assistants peuvent faire](help:user.advanced.assistants-policy) · [Rapports d'erreur](help:user.advanced.error-reports)
- [L'enregistreur de tâches](help:user.advanced.recorder) · [Enregistrer une tâche](help:user.advanced.recorder-record) · [Relire un enregistrement](help:user.advanced.recorder-review) · [Créer un guide](help:user.advanced.guide-make) · [Suivre un guide](help:user.advanced.guide-play) · [Le menu rond](help:user.advanced.guide-circle) · [Modifier un guide](help:user.advanced.guide-edit) · [Confidentialité des enregistrements](help:user.advanced.recorder-privacy)
- [L'espace de démonstration](help:user.advanced.demo) · [Mode tournage](help:user.advanced.filming)
- [Les plateformes](help:user.advanced.platforms) · [Détails pour l'assistance](help:user.advanced.support) · [Quand quelque chose ne fonctionne pas](help:user.advanced.troubleshooting)
- [Les mots de l'app](help:user.advanced.glossary) · [Accessibilité et clavier](help:user.advanced.accessibility) · [Plus d'aide](help:user.advanced.help)

<!-- anchor: user.advanced.environments -->
### Un espace a deux côtés

**Public:** Propriétaire

Vous voulez un endroit pour essayer des choses sans toucher aux vraies réservations ni aux vraies factures. Un espace peut venir en paire : un côté test et un côté réel, avec le même nom.

<p><img src="images/user-advanced-environments.fr.jpg" width="280"></p>

**Étapes**

1. Quand vous créez un espace, laissez coché **Créer la paire test et réel**. Les deux côtés vous appartiennent dès la première seconde.
2. Vous avez déjà un espace seul ? Ouvrez [Réglages](app:/settings), allez à **Gouvernance** et touchez **Créer son jumeau**. La configuration est copiée une fois.
3. À partir de là, les deux côtés sont indépendants. Seul un déploiement fait passer quelque chose de l'un à l'autre.

**Bon à savoir**

- Le côté test s'appelle **Test — pour essayer**. Le côté réel s'appelle **Réel — les factures sont dues**.
- Tout document imprimé du côté test porte un filigrane, pour qu'on ne le prenne pas pour un vrai.
- **Créer son jumeau** n'apparaît que lorsque la fonctionnalité **Paires d'environnements** est activée, et seulement pour le propriétaire ou un copropriétaire. Le déploiement entre les côtés revient aux titulaires des droits de déploiement.
- Les membres, les réservations, les factures et les paiements ne sont jamais copiés d'un côté à l'autre.

**Voir aussi:** [Entrer d'un côté](help:user.advanced.enter-environment) · [Un espace de test](help:user.advanced.test-space)

<!-- anchor: user.advanced.enter-environment -->
### Entrer côté réel ou côté test

**Public:** Tout le monde

Vous voulez ouvrir un espace du côté dont vous avez besoin. Votre compte voit les deux côtés d'une paire, chacun avec son propre bouton.

**Étapes**

1. Ouvrez [Mes lieux](app:/me/spaces) et repérez l'entreprise.
2. Touchez **Ouvrir** pour le côté réel, ou **Ouvrir l'entreprise de test** pour le côté où s'entraîner.
3. Ou ouvrez [Profils](app:/profiles) : la paire forme une seule carte. Touchez-la, puis **Choisir un environnement** entre **Test** et **Réel**.

**Bon à savoir**

- Un côté où vous n'avez pas le droit d'entrer est grisé et ne fait rien.
- Une personne membre du côté réel est toujours membre du côté test aussi.
- Les réservations et les factures du côté test sont des essais. **Moi** signale chaque entreprise qui contient des données de test et ne compte jamais ses factures dans ce que vous devez.

**Voir aussi:** [Qui peut déployer](help:user.advanced.deploy-permissions)

<!-- anchor: user.advanced.test-space -->
### À quoi sert un espace de test

**Public:** Propriétaire

Vous allez changer des prix, des règles ou le plan et vous voulez d'abord voir l'effet. Faites-le sur l'espace de test.

**Étapes**

1. Entrez côté test avec **Ouvrir l'entreprise de test**, dans [Mes lieux](app:/me/spaces).
2. Configurez, importez un fichier d'espace, invitez un collègue, émettez une facture d'essai, déplacez des places, imprimez.
3. Quand c'est bon, [déployez-le côté réel](help:user.advanced.deploy).

**Bon à savoir**

- L'interrupteur **Type d’espace** dans [Réglages](app:/settings) (sous **Gouvernance**) indique de quel type est un espace. Seuls le propriétaire et les copropriétaires le voient.
- Déclarer un espace réel demande **Déclarer cet espace réel ?** — la bannière disparaît et les documents perdent leur filigrane. Les factures déjà émises gardent le filigrane qu'elles avaient.
- Ne déclarez l'espace réel que lorsque les factures qui quittent l'espace sont vraiment dues.
- **Décider comme deuxième personne (côté test)** : sur un côté test qui n'a jamais été réel, son propriétaire prend les décisions qui attendent une deuxième personne : une demande, une facture de fournisseur, un paiement, une créance, un avoir. La page nomme qui déciderait du côté réel, et l'historique indique que la décision a été prise seul du côté test. Un espace qui a été réel continue de demander à sa deuxième personne, même après son passage en test.
- Une facture, une relance ou une commande que vous envoyez par e-mail depuis le côté test vous parvient à vous, jamais au client ni au fournisseur. Son objet commence par [Test], et la page le dit avant l'envoi. Une notification du côté test dit dès le début qu'il s'agit d'un test.
- Sous l'interrupteur **Type d’espace**, le côté test d'une paire dit ce qu'il contient. **Afficher ici des noms inventés** remplace à l'écran les noms, les adresses et les photos par des inventés, de ce côté seulement ; rien de ce qui est enregistré ne change.
- Quand vous invitez quelqu'un, vous pouvez choisir s'il accède aussi à l'espace réel : **Donner aussi accès à l'espace réel**. Dans les deux cas, il rejoint l'espace de test.

**Voir aussi:** [Un espace a deux côtés](help:user.advanced.environments)

<!-- anchor: user.advanced.deploy-permissions -->
### Qui peut déployer et entrer du côté réel

**Public:** Propriétaire · Copropriétaire

Vous décidez qui peut toucher au côté réel. Trois permissions de la matrice des rôles en décident.

**Étapes**

1. Ouvrez [Rôles](app:/roles).
2. Repérez **Entrer dans l'espace réel**, **Déployer vers le côté test** et **Déployer vers le côté réel**.
3. Activez chacune pour les rôles qui en ont besoin.

**Bon à savoir**

- Les propriétaires et les copropriétaires détiennent les trois. Les administrateurs détiennent **Déployer vers le côté test** et **Entrer dans l'espace réel**. Les membres n'en ont aucune tant que vous ne la leur donnez pas.
- Qui peut déployer vers le côté réel peut toujours déployer vers le côté test.
- Un rôle n'entre du côté réel que tant qu'il détient **Entrer dans l'espace réel** : une invitation ou une adhésion du côté réel est refusée sinon, et l'app dit pourquoi.

**Voir aussi:** [La matrice des rôles](help:user.roles.matrix) · [Déployer entre les côtés](help:user.advanced.deploy)

<!-- anchor: user.advanced.deploy -->
### Déployer entre les deux côtés

**Public:** Propriétaire · Copropriétaire · Administrateur·rice

Vous avez stabilisé la configuration d'un côté et vous voulez que l'autre l'ait aussi.

**Étapes**

1. Placez-vous du côté que vous voulez écrire, et ouvrez [Réglages](app:/settings) → **Gouvernance** → [Déploiement](app:/deployment).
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

**Voir aussi:** [Qui peut déployer](help:user.advanced.deploy-permissions)

<!-- anchor: user.advanced.status-archive -->
### Situation de l'espace et archive de l'exercice

**Public:** Propriétaire · Administrateur·rice · Administrateur·rice facturation

Vous voulez un coup d'œil sur ce que l'espace a facturé et encaissé, et un fichier complet de l'année pour vos archives.

**Étapes**

1. Ouvrez [Situation de l'espace](app:/money/status). Choisissez les mois dans **Du** et **Au**.
2. Lisez **Facturé**, **Avoirs déduits**, **Paiements lettrés**, **Paiements reçus**, **Dépenses remboursées**, **Dépenses réparties** et **Crédits accordés** ; **Net** fait la synthèse. Touchez l'imprimante pour **Imprimer la situation**.
3. Pour le fichier annuel, choisissez **Archive de l'exercice (zip)** dans les exports de factures.

**Bon à savoir**

- **Facturé** est ce que dit aussi chaque autre page pour ces mois : les avoirs sont déjà déduits et figurent à côté.
- **Net** n'est ni un bénéfice ni un solde bancaire. Les paiements lettrés et les paiements reçus se recoupent : ne les additionnez pas.
- La situation apparaît lorsque la fonctionnalité **Situation de l'espace** est activée.
- Un espace de test produit des fichiers marqués DEV : ce ne sont pas les vrais livres.

**Voir aussi:** [Rapport de l'espace](help:user.workspace.export.workspace-report)

<!-- anchor: user.advanced.own-server -->
### Faire tourner votre propre serveur

**Public:** Opérateur·rice · Propriétaire

Vous voulez les données de votre communauté sur un serveur que vous maîtrisez, ou vous faites partie d'une organisation qui en gère un.

**Étapes**

1. Lisez comment un serveur est installé dans [Comment faire tourner le vôtre](help:user.backend.how).
2. Sur chaque appareil, pointez l'app vers lui : [Votre propre serveur](help:user.backend.server).
3. Vérifiez dans [Confidentialité et compte](app:/me/account) → **Serveurs connectés** : la liste indique les serveurs que ce compte utilise.

**Bon à savoir**

- L'app pointe vers un seul serveur pour la connexion ; **Cet appareil utilise** indique lequel. Les autres serveurs auxquels vous appartenez apparaissent sous **Serveurs connectés**.
- Une invitation n'est vérifiée que sur son propre serveur : rejoignez donc un espace pendant que l'app pointe vers le serveur qui l'a émise.
- Un opérateur peut activer les assistants pour toute l'installation — voir [Les autorisations](help:user.advanced.assistants-approve).

**Voir aussi:** [Votre propre serveur](help:user.backend.server)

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

**Voir aussi :** [Faire tourner votre propre serveur](help:user.advanced.own-server) · [Plateformes](help:user.advanced.platforms)

<!-- anchor: user.advanced.releases -->
### Publier une nouvelle version : le serveur d'abord

**Public:** Opérateur·rice

Vous exploitez une installation et une nouvelle version de l'application arrive. Le serveur est toujours mis à jour avant l'application, et une ancienne application n'est jamais écartée sans prévenir.

**Étapes**

1. Mettez d'abord le serveur à jour : appliquez ses nouvelles migrations, puis ses fonctions. Rien ne change pour les membres : une application déjà installée continue de fonctionner, car le serveur ne fait qu'ajouter.
2. Publiez l'application. Avant tout envoi, le train de publication lit l'installation qu'il dessert et s'arrête, en nommant les migrations manquantes, quand l'installation est en retard, refuse la nouvelle application ou ne peut pas être lue. Une fois l'application publiée, la version du serveur y indique *À jour*, et une ancienne application indique *Le serveur est plus récent que cette app — mettez l'app à jour dès que possible*.
3. Enregistrez le jour où la nouvelle application est disponible sur chaque canal : [Profils](app:/profiles) → **Tous les espaces (opérateur de la plateforme)** → **Disponibilité des applications** → **Ajouter un justificatif**, un justificatif par canal, avec sa preuve. Les canaux comptés sont ceux promis sous **Réglages de la plateforme (valeurs par défaut)** → **Technique**.
4. Lisez le relèvement au plus tôt dans **Disponibilité des applications** : le jour où l'application est devenue disponible sur le dernier canal promis, plus le **Délai de prise en charge des anciennes applications**. Tant qu'un canal promis n'a pas de justificatif, le numéro indique *Pas encore dû* avec les canaux qui manquent.
5. À partir de ce jour, relevez l'application la plus ancienne acceptée par l'installation, dans une migration à part qui appelle d'abord `public.app_floor_raise_check(<numéro>)`. Avant ce jour, ou tant qu'un canal promis n'a pas de justificatif, la migration est refusée (DKY01) et rien n'en est appliqué. Une application sous le nouveau plancher affiche **Cette application doit être mise à jour** avec la façon de la mettre à jour sur sa plateforme ; rien de ce que le membre a saisi n'est perdu.

**Bon à savoir**

- Une application plus récente que son serveur indique *Mise à jour nécessaire : cette app a besoin du schéma …*. C'est le cas que l'ordre « le serveur d'abord » évite.
- Pour annuler un relèvement, abaissez de nouveau l'application la plus ancienne acceptée, ou supprimez ce seuil, dans une nouvelle migration : une application bloquée refonctionne à son prochain démarrage ou à son retour au premier plan.
- Le train de publication ne fait que lire l'installation : il n'applique aucune migration et ne change pas qui peut publier.
- Ne relevez jamais l'application la plus ancienne acceptée dans la migration qui a besoin de la nouvelle application : les testeurs de cette installation seraient bloqués dès qu'elle est appliquée.

**Voir aussi:** [Faire tourner votre propre serveur](help:user.advanced.own-server) · [Disponibilité des applications](help:user.advanced.app-availability)

<!-- anchor: user.advanced.app-availability -->
### Disponibilité des applications

**Public:** Opérateur·rice

Vous exploitez l'installation et enregistrez depuis quand chaque application est disponible sur chaque canal où vous la promettez. Le jour où l'application la plus ancienne acceptée peut être relevée se compte à partir de ces justificatifs.

<!-- image: user-advanced-app-availability -->

**Étapes**

1. Ouvrez [Profils](app:/profiles) → **Tous les espaces (opérateur de la plateforme)** → **Disponibilité des applications**. Le haut nomme les canaux promis et le délai de prise en charge.
2. Quand une application est disponible sur un canal, touchez **Ajouter un justificatif** et saisissez son **Numéro de compatibilité**, le **Canal**, **Disponible depuis** (aujourd'hui au plus tard, compté en UTC) et la **Preuve** : une fiche de boutique, une page de version ou un commit servi.
3. Sous chaque numéro de compatibilité, du plus récent au plus ancien, lisez ses justificatifs et soit *Relèvement du plancher au plus tôt* avec sa date, soit *Pas encore dû* avec les canaux promis qui n'ont aucun justificatif de ce numéro ou d'un plus récent.
4. Pour rectifier un justificatif, touchez **Corriger** : le même formulaire, avec son numéro et son canal, enregistre un nouveau justificatif qui désigne celui qu'il corrige.

**Bon à savoir**

- Seul le propriétaire de la plateforme lit et enregistre les justificatifs.
- Le relèvement au plus tôt est le jour où une application de ce numéro ou d'un plus récent est devenue disponible sur le dernier canal promis, plus le délai de prise en charge.
- Un justificatif n'est jamais modifié ni supprimé. Parmi les justificatifs d'un même numéro et d'un même canal, le jour le plus tardif compte : une correction n'avance jamais le relèvement.
- Les canaux promis sont les réglages **Technique** sous **Réglages de la plateforme (valeurs par défaut)**. Sans canal promis, aucun jour n'est calculé et une migration qui relève le plancher est toujours refusée.

**Voir aussi:** [Publier une nouvelle version : le serveur d'abord](help:user.advanced.releases)

<!-- anchor: user.advanced.assistants -->
### Les assistants : ce que c'est

**Public:** Tout le monde

Un assistant IA tel que Claude ou ChatGPT peut vérifier et réserver des choses pour vous dans DesKilo. Il agit en votre nom, uniquement dans les espaces et pour les actions que vous autorisez.

<p><img src="images/user-advanced-assistants-policy.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Assistants](app:/assistants). **Où vous en êtes ici** liste ce qui vous manque encore : **Connexion Google**, **Identité pour les assistants**, **Approbation de la base de données**, **Offre de l'espace de travail**, **Votre rôle**, **Votre consentement**, **Serveur**.
2. Descendez la liste ; chaque ligne dit qui fait l'étape suivante.

**Bon à savoir**

- Plusieurs personnes interviennent : vous, le propriétaire ou un administrateur de l'espace, un administrateur de la base et l'opérateur de l'installation. Personne ne peut tout ouvrir à lui seul.
- Activer les assistants n'accorde rien à personne par lui-même.
- Sous **Assistants connectés**, vous voyez ce qui est connecté et vous pouvez le **Déconnecter**. **Votre utilisation des assistants aujourd'hui** compte les **Demandes**, **Refusé**, **Appliquées** et **En attente de validation**.

**Voir aussi:** [Connecter un assistant](help:user.advanced.assistants-connect)

<!-- anchor: user.advanced.assistants-connect -->
### Connecter un assistant

**Public:** Membre · Administrateur·rice · Propriétaire

Vous voulez que votre assistant travaille avec vos propres réservations et votre compte.

**Étapes**

1. Ouvrez [Connecter un assistant](app:/assistants/connect). Sous **Avant de connecter**, chaque ligne doit indiquer **Fait**.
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

**Voir aussi:** [Les autorisations](help:user.advanced.assistants-approve)

<!-- anchor: user.advanced.assistants-approve -->
### Autorisations et confirmations pour les assistants

**Public:** Propriétaire · Opérateur·rice

Les assistants sont autorisés par couches, pour qu'une personne ne puisse pas en activer un seule.

**Étapes**

1. Le propriétaire de l'espace (ou celui qui gère les intégrations) ouvre [Configuration des assistants](app:/settings/assistant-setup) et la descend : **Activer les assistants pour cet espace de travail**, **Choisir ce que les assistants peuvent faire**.
2. Chaque membre demande une fois : **Demander l'autorisation**. Un administrateur de la base décide dans [Autorisations des assistants](app:/database/assistant-approvals) avec **Approuver** ou **Rejeter**.
3. L'opérateur de l'installation ouvre [Installation : assistants](app:/installation/assistants) et touche **Activer pour tous les espaces**. La page liste aussi les **Administrateurs de la base** et les **Clients d'assistant**, chacun **Approuvé**, **Bloqué** ou **En attente d'approbation**.
4. Quand un assistant envoie une demande à fort impact, on vous demande : **Confirmer une demande d'assistant**. **Confirmer** lui laisse envoyer cette demande précise une seule fois ; **Refuser** ne fait rien.

**Bon à savoir**

- Les autorisations et les modifications de l'installation demandent votre second facteur.
- L'autorisation expire ; l'écran indique les jours restants et vous la demandez à nouveau.
- Une demande confirmée suit toujours les règles de validation de l'espace.
- Sans autre administrateur de la base, l'opérateur autorise l'accès, avec un motif, pour 30 jours au plus.
- Sous **Adresse de l'appelant**, l'opérateur indique quel en-tête de requête donne l'adresse d'un visiteur de la recherche de disponibilités : **Derrière Cloudflare**, **Votre proxy** ou **Aucun**. La limite par visiteur ne lit que cet en-tête ; avec **Aucun**, seul le plafond de chaque entreprise s'applique.

**Voir aussi:** [Ce que les assistants peuvent faire](help:user.advanced.assistants-policy)

<!-- anchor: user.advanced.assistants-policy -->
### Ce que les assistants peuvent faire dans un espace

**Public:** Propriétaire · Administrateur·rice

Vous décidez quels services un espace propose aux assistants.

**Étapes**

1. Ouvrez [Accès des assistants](app:/settings/assistants).
2. Activez **Proposer les services d'assistant**.
3. Sous **Données sur lesquelles un assistant peut agir**, choisissez **Ses propres données** ou **Tout l'espace**.
4. Cochez les opérations, par groupes : **Réservations et compte personnels**, **Finances**, **Demandes d'adhésion**, **Validations**, **Mise en place de l'espace**, **Cours, rendez-vous et clients**.
5. Touchez **Enregistrer**.

**Bon à savoir**

- Les opérations se lisent comme « Voir les places libres », « Réserver une place pour vous », « Vous enregistrer à l'arrivée » ou « Annuler vos réservations qui n'ont pas commencé ».
- Les assistants reçoivent des réponses réduites au minimum. **Détails facultatifs** permet d'en autoriser davantage ; chaque personne choisit tout de même pour elle-même.
- Les assistants déjà connectés ne reçoivent de nouveaux services que lorsque chaque personne approuve à nouveau.
- Activez d'abord la fonctionnalité **Interface MCP** dans [Fonctionnalités](app:/features). Elle est désactivée par défaut.
- C'est réservé aux personnes qui détiennent la permission d'intégrations ; les propriétaires l'ont toujours.

**Voir aussi:** [Un interrupteur de fonctionnalité](help:user.features.switch)

<!-- anchor: user.advanced.error-reports -->
### Rapports d'erreur

**Public:** Opérateur·rice

Vous exploitez l'installation et voulez voir ce qui s'est mal passé dans les applications qui y sont connectées.

<!-- image: user-advanced-error-reports -->

**Étapes**

1. Ouvrez [Installation : assistants](app:/installation/assistants).
2. Touchez **Rapports d'erreur**. Les plus récents viennent en premier.
3. Touchez un rapport pour lire sa pile, masquée par l'application. **Rapports plus anciens** lit les suivants.

**Bon à savoir**

- Un rapport a pour titre le nom que le programme donne à la partie en échec ; une application plus ancienne n'en envoie pas, et le type d'erreur prend alors sa place. En dessous figurent le type d'erreur et l'endroit de l'application, la version de l'application, la plateforme, l'heure et son code. Il ne contient jamais ce qu'une personne a saisi, une adresse e-mail, le nom d'une personne ou une clé.
- **Chercher un numéro** montre le rapport du numéro qu'une personne vous a lu. La même erreur dans l'heure envoie un seul rapport et garde son numéro. Sans rapport, la personne a désactivé les rapports, utilise une application plus ancienne, ou le rapport n'est plus conservé. Si une fonction du serveur a échoué, la ligne est aussi dans son journal : l'identifiant de la requête y commence par ce numéro.
- Seul l'opérateur de l'installation les lit ; les entreprises de l'installation ne les voient jamais.
- Dans les paramètres, **Rapports d'erreur par personne et par heure**, **Taille maximale d'un rapport d'erreur** et **Durée de conservation des rapports d'erreur** fixent combien en arrivent, leur taille et leur durée. Chaque personne peut désactiver les rapports sur son appareil.

**Voir aussi:** [Envoyer les rapports d'erreur](help:user.privacy.error-reports)

<!-- anchor: user.advanced.diagnostics -->
### Diagnostic

**Public:** Opérateur·rice

Vous gérez l'installation et voulez voir, au même endroit, ce qui s'est mal passé dans les apps et où passe le temps de chaque formulaire.

**Étapes**

1. Ouvrez **Lieux**. En tant qu'opérateur de l'installation, vous voyez **Diagnostic** à côté de **Créer une entreprise**.
2. **Erreurs** liste les rapports d'erreur, les plus récents d'abord, comme sous Rapports d'erreur.
3. **Temps de chargement** liste les formulaires ouverts dans la période choisie (le dernier jour, la dernière semaine ou les deux dernières), les plus lents d'abord : combien de fois chacun a été ouvert, le temps habituel d'affichage et celui des ouvertures lentes.
4. Touchez un formulaire pour voir où son temps est passé : les données chargées, les appels au serveur, les tâches comme un PDF et les images lentes, chacun avec son total, son cas lent et son plus long, puis les attentes les plus longues du formulaire.
5. **Entreprises** montre à quel point le serveur est rempli : combien d'entreprises il héberge et combien il en accepte, la taille de la base de données, les personnes ayant un compte et les tables les plus grandes. **Modifier la limite** fixe le nombre et, avec **Accepter de nouvelles entreprises**, ferme ou ouvre le serveur. Votre second facteur est demandé. En dessous, **Autres serveurs avec lesquels ce serveur travaille** nomme les serveurs dont les entreprises peuvent se connecter à celles d’ici : **Ajouter un serveur** et **Retirer le serveur** changent la liste. **Exemples pour les visiteurs** laisse chacun regarder dans des entreprises inventées : [Montrer des entreprises inventées aux visiteurs](help:user.advanced.visitors).
6. **Tâches** montre ce que le serveur fait de lui-même, la dernière exécution de chaque tâche et ce qui est bloqué : [Les tâches de l'installation](help:user.advanced.jobs).

**Bon à savoir**

- Les temps n'arrivent que des entreprises qui ont activé **Temps des formulaires**, et seulement des personnes dont le réglage Confidentialité autorise les rapports d'erreur.
- Un temps nomme le formulaire par son modèle d'adresse et ce qu'il a attendu par son nom, jamais un identifiant, une saisie, une adresse e-mail ou un nom ; l'installation les nettoie encore avant de les garder.
- Dans les paramètres, **Temps de formulaires par personne et par heure**, **Plus court temps de formulaire conservé**, **Conserver les temps de formulaires** et **Temps de formulaires par envoi** fixent combien en arrivent et pour combien de temps.
- Un serveur accepte 50 entreprises tant que vous ne changez pas ce nombre ; une entreprise et sa copie de test comptent pour une. Vous recevez un avis à 80 pour cent et quand le serveur est plein. Un nombre plus bas ou un serveur fermé bloque seulement les nouvelles entreprises : celles qui existent continuent.

**Voir aussi:** [Rapports d'erreur](help:user.advanced.error-reports)

<!-- anchor: user.advanced.jobs -->
### Les tâches de l'installation

**Public:** Opérateur·rice

Votre serveur fait une partie du travail de lui-même, à heures fixes : rappels de paiement, factures à émettre, places de cours libres pour la liste d'attente. Vous voulez voir qu'il le fait, et savoir quoi faire sinon.

**Étapes**

1. Ouvrez **Diagnostic**, puis **Tâches**. Celles que quelqu'un doit regarder figurent sous **À regarder**, les autres sous **Rien à faire**. Chacune dit ce qu'elle fait, sa dernière exécution et, quand elle compte, combien elle a traité. Une entreprise de test dont la date choisie est bloquée sur un jour figure au-dessus ; appuyez dessus pour ouvrir sa page de la date.
2. Cherchez dans ce tableau ce que dit la tâche :

| Ce qu'elle dit | Ce que cela signifie | Que faire |
|---|---|---|
| **Ce serveur ne fait rien de lui-même** | La base de données n'a pas de planificateur, la partie qui lance les tâches à leur heure. Il s'appelle pg_cron. | Activez-le (étape 3), puis inscrivez les tâches (étape 4). |
| **Non planifiée** | Le planificateur ne connaît pas cette tâche, par exemple parce qu'il a été activé après l'installation du serveur. | Inscrivez les tâches manquantes (étape 4). |
| **Désactivée dans le planificateur** | Quelqu'un a mis la tâche en pause. | Réactivez-la (étape 5), sauf si c'est voulu. |
| **En retard** | Aucune exécution n'a commencé pendant deux fois l'intervalle prévu. | Une seule tâche : une longue exécution est peut-être en cours, revenez une heure plus tard. Plusieurs tâches : le planificateur est à l'arrêt, redémarrez la base de données dans son tableau de bord. |
| **a échoué et a tout annulé** | La dernière exécution s'est interrompue, et rien de ce qu'elle avait commencé n'est resté. | L'exécution suivante réessaie. Si elle échoue aussi, lisez le journal de la base de données à l'heure indiquée (tableau de bord Supabase, Logs, Postgres) : l'erreur complète s'y trouve. |
| **bloqué** ou **bloqués** | La tâche a fait tout le reste. Elle réessaie ces éléments à chaque exécution. | Touchez la tâche : chaque élément montre son genre, la raison et un identifiant à copier. Dites à l'entreprise ce qu'il faut corriger. Si la raison renvoie au journal, regardez-y à l'heure de la dernière exécution. |
| **Sa fonction serveur a échoué pour la dernière fois le** | Le planificateur a transmis le travail, et la fonction de votre serveur a répondu par un échec. | L'exécution suivante réessaie. Si l'heure avance à chaque exécution, ouvrez le journal des fonctions du serveur (tableau de bord Supabase, Edge Functions, Logs) et cherchez le numéro : l'identifiant de la requête commence par lui. |
| **Pas configurée sur ce serveur** | La tâche appelle une fonction de votre serveur, dont l'adresse ou le secret manque. Ce n'est pas une erreur tant que personne ne s'en sert. | Pour l'utiliser, suivez [les étapes pour les opérateurs](https://github.com/fdittgen-png/deskilo/blob/master/docs/guides/OPERATIONS.md#the-jobs-of-the-installation) (en anglais). |

3. Pour activer le planificateur : tableau de bord Supabase, Database, Extensions, pg_cron. Chaque projet Supabase l'a. Sur votre propre serveur Postgres, pg_cron doit d'abord être installé et démarrer avec le serveur. Les exécutions suivantes font alors ce qui est dû : les rappels et les factures en attente partent.
4. Pour inscrire les tâches manquantes, exécutez ceci dans l'éditeur SQL. Les tâches déjà présentes restent telles quelles : `select cron.schedule(j.job, j.schedule, j.command) from public.scheduled_jobs() j where not exists (select 1 from cron.job c where c.jobname = j.job);`
5. Pour réactiver les tâches en pause, exécutez ceci dans l'éditeur SQL : `select cron.alter_job(jobid, active := true) from cron.job where jobname like 'deskilo-%' and not active;`

**Bon à savoir**

- La page ne nomme ni entreprise ni personne, seulement des identifiants. Le serveur la refuse à tous sauf à son opérateur.
- Sans planificateur, une partie du travail se fait quand quelqu'un ouvre les Finances ; la tâche indique alors **Se fait quand quelqu'un ouvre les Finances**. Les autres attendent.
- **fichiers trouvés, rien de supprimé** n'est pas une erreur : le nettoyage signale seulement les fichiers qui n'appartiennent à aucune facture.
- Une tâche avec un nom technique au lieu d'une phrase vient d'un serveur plus récent que votre application. Mettez l'application à jour.
- Le contrôle du serveur signale la même chose : **Lancer le contrôle de sécurité** dans l'application, ou `dart run tool/instance.dart doctor` dans un terminal.

**Voir aussi:** [Diagnostic](help:user.advanced.diagnostics) · [Qui fait quoi](help:setup.before.who)

<!-- anchor: user.advanced.visitors -->
### Montrer des entreprises inventées aux visiteurs

**Public:** Opérateur·rice

Qui pense à utiliser DesKilo veut voir une entreprise au travail avant d’ouvrir un compte. Vous pouvez laisser chacun regarder dans des entreprises inventées sur votre serveur. Les visiteurs voient chaque page, comme propriétaire ou comme membre, et ne peuvent rien changer.

**Étapes**

1. Créez les entreprises comme entreprises de test, avec des personnes inventées seulement. Chaque adresse e-mail doit finir par `.example`, `.test` ou `.invalid`, ou par `example.com`, `example.net` ou `example.org`. Le serveur refuse une entreprise qui contient une autre adresse et dit où elle se trouve.
2. Écrivez le fichier du scénario. Il nomme les entreprises, dit en cinq langues au plus ce que chacune fait, et contient le pays, la monnaie, le fuseau horaire et les jours. Partez de [cet exemple](https://github.com/fdittgen-png/deskilo/blob/master/docs/examples/island-harbour.scenario.json) ; [les étapes pour opérateurs](https://github.com/fdittgen-png/deskilo/blob/master/docs/guides/OPERATIONS.md#examples-for-visitors) expliquent chaque ligne (en anglais).
3. Ouvrez **Diagnostic**, puis **Entreprises**. Sous **Exemples pour les visiteurs**, appuyez sur **Charger un scénario** et choisissez le fichier.
4. Sous **Au repos**, mettez chaque entreprise au repos, avec **Une autre raison**. Elle doit porter le même nom que dans le fichier.
5. Sous **Pourraient être montrées**, appuyez sur **Montrer aux visiteurs** près de l’entreprise, lisez ce que cela signifie et confirmez.
6. Regardez la ligne de l’entreprise. **Ouverte aux visiteurs depuis** et un jour : les visiteurs entrent. **Encore fermée** : elle traite avec une entreprise qui n’est pas montrée, et une facture la nommerait. Montrez aussi les entreprises indiquées.

**Bon à savoir**

- **Retirer** ferme une entreprise aussitôt, aussi pour les visiteurs qui s’y trouvent. Elle reste au repos, et vous pouvez la montrer de nouveau.
- Pour changer quelque chose dans une entreprise, réveillez-la sous **Au repos**. Elle est alors retirée aux visiteurs. Ensuite, remettez-la au repos et montrez-la de nouveau.
- Sous **Visiteurs**, vous lisez combien sont venus chacun des derniers jours. Le serveur ne garde aucune adresse.
- Dans les paramètres, **Visites des exemples par jour**, **Visites des exemples par visiteur et par jour**, **Minutes que dure une visite des exemples** et **Appels de visiteurs traités en même temps** gardent le serveur rapide pour vos entreprises. Avec 0 visite par jour, personne n’entre. **Les moteurs de recherche peuvent lister les exemples** est désactivé tant que vous ne l’activez pas.
- Une personne qui gère le serveur ne peut pas être le propriétaire ou le membre dont les visiteurs empruntent le regard.
- Qui est connecté à votre serveur trouve aussi les exemples dans Moi, sous [Mes lieux](app:/me/spaces).

**Voir aussi:** [Diagnostic](help:user.advanced.diagnostics)

<!-- anchor: user.advanced.recorder -->
### L'enregistreur de tâches et les visites guidées

**Public:** Tout le monde

Vous voulez montrer à quelqu'un comment se fait une tâche, ou qu'on vous la montre. Enregistrez la tâche une fois, transformez-la en guide et suivez-la pas à pas sur la vraie app.

<p><img src="images/user-advanced-wizard.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez l'[Assistant de tâches](app:/task-wizard) : dans le menu sur un grand écran, ou sous **Aide** dans [Confidentialité et compte](app:/me/account).
2. **Guides** contient vos propres guides et ceux qui viennent avec l'app, comme **Réserver une place**.
3. **Enregistrements** liste les tâches que vous avez enregistrées, et **Enregistrer une tâche** en commence une nouvelle.
4. **Outils** ouvre un fichier de tâche sans compte.

**Bon à savoir**

- Tout reste sur votre appareil jusqu'à ce que vous l'exportiez.
- L'enregistreur de tâches est une fonctionnalité (**Enregistreur de tâches**). Quand elle est désactivée, l'assistant de tâches n'apparaît pas dans les menus.
- Vous devez être connecté pour enregistrer ou suivre un guide.

**Voir aussi:** [Enregistrer une tâche](help:user.advanced.recorder-record) · [Suivre un guide](help:user.advanced.guide-play)

<!-- anchor: user.advanced.recorder-record -->
### Enregistrer une tâche

**Public:** Tout le monde

Vous voulez garder la trace de ce que vous faites, pour en tirer un document ou un guide.

<p><img src="images/user-advanced-record.fr.jpg" width="280"></p>

**Étapes**

1. Dans l'[Enregistreur de tâches](app:/task-recorder), lisez **Avant d'enregistrer**.
2. Touchez **Commencer l'enregistrement**.
3. Faites la tâche comme d'habitude, sur n'importe quel écran de l'espace ou de [Moi](app:/me).
4. Utilisez la barre qui affiche **Enregistrement en cours** pour **Pause**, **Reprendre**, **Ajouter une note** ou **Arrêter**.

**Bon à savoir**

- Un enregistrement dure jusqu'à 500 étapes ou 30 minutes, et il est supprimé de l'appareil après 30 jours. Un fichier que vous avez exporté reste là où vous l'avez enregistré. La suppression a lieu au prochain démarrage de l’application, pas pendant que vous consultez la liste. Un enregistrement illisible reste dans la liste jusqu’à ce que vous le supprimiez.
- Chaque étape nomme l'écran, l'action et ce que l'app a répondu, comme **Réservé** ou **Refusé**.
- La connexion, le paiement, les messages et les autres écrans protégés ne laissent qu'un repère.
- Si vous passez à un autre compte ou à un autre espace, l'enregistrement s'arrête.
- La page d'un devis, d'une commande, d'un article ou d'une facture s'enregistre aussi. L'enregistrement dit qu'un devis était ouvert, jamais lequel.

**Voir aussi:** [Confidentialité des enregistrements](help:user.advanced.recorder-privacy)

<!-- anchor: user.advanced.recorder-review -->
### Relire, modifier et exporter un enregistrement

**Public:** Tout le monde

Vous voulez vérifier ce qui a été capturé avant de le partager.

**Étapes**

1. Dans l'[Assistant de tâches](app:/task-wizard), touchez un enregistrement sous **Enregistrements**.
2. Lisez les étapes. Touchez **Exclure de l'export** sur toute étape dont vous ne voulez pas ; **Remettre** la rétablit.
3. Regardez **Ce que le fichier contiendra**.
4. Choisissez **Exporter un fichier**, **Exporter un paquet de tâche** ou **Exporter en document Word**.

**Bon à savoir**

- Exclure une étape ne change que l'export. L'enregistrement sur l'appareil reste inchangé.
- Pour lire un fichier venant de quelqu'un d'autre, utilisez **Ouvrir un fichier de tâche** dans l'[Atelier de tâches](app:/task-workbench). Rien n'est envoyé, et aucun compte n'est nécessaire.
- Un fichier abîmé, ou créé par une version plus récente, est refusé avec un message clair.
- **Supprimer de cet appareil** supprime l'enregistrement ; les fichiers exportés ne sont pas touchés.

**Voir aussi:** [Créer un guide](help:user.advanced.guide-make)

<!-- anchor: user.advanced.guide-make -->
### Créer un guide à partir d'un enregistrement

**Public:** Tout le monde

Vous voulez que d'autres suivent une tâche que vous avez enregistrée.

**Étapes**

1. Dans l'[Assistant de tâches](app:/task-wizard), touchez **Créer un guide** à côté d'un enregistrement. Ou choisissez **Ajouter un guide** → **À partir d'un de mes enregistrements** ou **À partir d'un fichier ou paquet de tâche**.
2. Vérifiez le brouillon. Chaque étape est écrite comme le lecteur la verra.
3. Donnez-lui un nom sous **Nom du guide**.
4. Touchez **Ajouter à mes guides**.

**Bon à savoir**

- Le guide est conservé sur votre appareil sous **Guides**. Un guide peut être modifié ou supprimé : **Supprimer ce guide** ne touche pas à son enregistrement.
- Un guide contient au plus 100 étapes. Si l'enregistrement en compte davantage, l'application indique combien et vous choisissez celles à reprendre sous **Choisir les étapes**. L'enregistrement les garde toutes.
- Si une action a été refusée puis refaite, le guide ne la demande qu'une fois.
- Une étape qui réserve attend la vraie réponse. Rien n'est fait à la place du lecteur.
- **Enregistrer le guide** l'écrit dans un fichier que vous pouvez transmettre.

**Voir aussi:** [Modifier un guide](help:user.advanced.guide-edit)

<!-- anchor: user.advanced.guide-play -->
### Suivre un guide

**Public:** Tout le monde

Vous voulez être guidé dans une tâche sur les vrais écrans.

**Étapes**

1. Dans l'[Assistant de tâches](app:/task-wizard), touchez **Lancer le guide** à côté de l'un des guides.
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

**Voir aussi:** [Le menu rond](help:user.advanced.guide-circle)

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

**Voir aussi:** [Suivre un guide](help:user.advanced.guide-play)

<!-- anchor: user.advanced.guide-edit -->
### Modifier ou réparer un guide

**Public:** Tout le monde

Un guide se lit mal, ou une étape pointe vers la mauvaise page. Corrigez-le dans le brouillon.

**Étapes**

1. Dans l'[Assistant de tâches](app:/task-wizard), touchez **Modifier** à côté de votre guide.
2. Sur une étape, touchez **Écrire le texte** et saisissez votre propre texte.
3. Sous **Destination de l’étape**, choisissez la page à laquelle l'étape renvoie. Touchez **Ouvrir et mettre en évidence** pour vérifier.
4. Avec les boutons d’une étape, déplacez-la vers le haut ou le bas, ajoutez une note en dessous, réunissez-la avec l’étape suivante ou supprimez-la. Sous **En cas de refus**, écrivez ce qu’il faut faire alors. **Annuler** revient sur la dernière modification.
5. Activez **Le lecteur peut la passer** pour une étape facultative.
6. Touchez **Enregistrer les modifications**.

**Bon à savoir**

- Quitter avec des modifications pose d’abord la question. Démarrer le guide ou montrer une étape conserve vos modifications : l’[assistant de tâches](app:/task-wizard) les affiche sous **Pas encore enregistré**. Fermer l’application les perd ; enregistrez-les à la fin.
- Une étape marquée **Une instruction encore à écrire** attend vos mots. **Une étape que l'enregistreur ne sait pas décrire** et **Faites cette étape vous-même** sont faites par le lecteur.
- Les étapes sur des écrans protégés, comme le paiement, demandent au lecteur de les faire seul.
- Vous ne pouvez pas faire attendre à un guide un résultat que son action n'a pas ; cette partie est fixée.
- Un guide qui nomme des étapes que cette version ne connaît pas peut être lu, mais pas suivi.

**Voir aussi:** [Créer un guide](help:user.advanced.guide-make)

<!-- anchor: user.advanced.recorder-privacy -->
### Ce qu'un enregistrement conserve

**Public:** Tout le monde

Vous voulez savoir exactement ce qui ne laisse aucune trace.

**Étapes**

1. Ouvrez l'[Enregistreur de tâches](app:/task-recorder).
2. Lisez **Avant d'enregistrer**.
3. Laissez **Enregistrer les valeurs (pour un rapport de problème)** désactivé, sauf si un développeur vous l'a demandé.

**Bon à savoir**

- Normalement, un enregistrement ne conserve jamais ce que vous saisissez, ni les noms, montants, messages, codes ou mots de passe.
- Avec les valeurs activées, il conserve aussi ce que vous saisissez et choisissez, pour qu'un développeur puisse reproduire un problème. Les mots de passe, les données de paiement, les adresses e-mail et les numéros de téléphone ne sont toujours jamais conservés. L'exporter demande **Cet enregistrement contient des valeurs**.
- Rien n'est envoyé : vous décidez de ce que vous exportez.
- Ne partagez un fichier qu'avec des personnes qui peuvent voir ce que vous avez saisi.

**Voir aussi:** [Enregistrer une tâche](help:user.advanced.recorder-record)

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

**Voir aussi:** [Mode tournage](help:user.advanced.filming)

<!-- anchor: user.advanced.filming -->
### Mode tournage

**Public:** Propriétaire

Vous devez montrer votre vrai espace — dans une vidéo, une image ou une présentation — sans montrer ses membres.

**Étapes**

1. Ouvrez [Fonctionnalités](app:/features) et cherchez **Mode tournage**.
2. Activez-le. Une bannière indique **Mode tournage — personnes inventées** sur chaque écran.
3. Filmez. Quand vous avez fini, désactivez-le.

**Bon à savoir**

- Chaque nom, e-mail, numéro de téléphone, adresse et photographie devient une personne inventée, la même partout. Le plan, les réservations et les chiffres restent réels.
- Tant qu'il est activé, les formulaires d'identité refusent d'enregistrer, pour que des données inventées ne puissent pas écraser les vraies.
- Il ne peut pas masquer ce que quelqu'un a saisi, comme un message ou le libellé d'une place. Relisez l'écran avant de filmer.
- Pour une image qui n'a pas besoin de montrer cet espace, utilisez [la démo](help:user.advanced.demo).

**Voir aussi:** [Un interrupteur de fonctionnalité](help:user.features.switch)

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

**Voir aussi:** [Votre badge](help:user.profile.settings.badge)

<!-- anchor: user.advanced.support -->
### Détails pour l'assistance

**Public:** Tout le monde

Vous contactez l'assistance et vous voulez envoyer ce qui l'aide, sans rien exposer de privé.

<p><img src="images/user-advanced-support.fr.jpg" width="280"></p>

**Étapes**

1. Ouvrez [Aide](app:/help) et touchez l'icône d'assistance (**Détails pour l’assistance**).
2. Choisissez **Dernière heure** ou **Dernières 24 heures**.
3. Touchez **Préparer l’aperçu** et lisez ce qu'il contient : Aperçu : … octets.
4. Touchez **Enregistrer**, puis envoyez le fichier.

**Bon à savoir**

- Seuls des comptages d'événements bornés et des vérifications connues sont inclus. Les identités, les adresses de serveur, les identifiants, les données métier et les journaux bruts sont exclus.
- Un fichier partagé ne peut pas être révoqué.
- Si le contexte a changé, l'écran vous demande de préparer un nouvel aperçu.
- Un opérateur peut lancer `doctor --support-json` pour le côté serveur.

**Voir aussi:** [Quand quelque chose ne fonctionne pas](help:user.advanced.troubleshooting)

<!-- anchor: user.advanced.troubleshooting -->
### Quand quelque chose ne fonctionne pas

**Public:** Tout le monde

Quelque chose semble anormal. Essayez ceci, dans l'ordre.

**Étapes**

1. Cherchez un message à l'écran ; la plupart disent quoi faire. « Une erreur est survenue. Veuillez réessayer. » mérite un nouvel essai.
2. Vérifiez que vous êtes du côté que vous croyez : **Ouvrir** ou **Ouvrir l'entreprise de test** dans [Mes lieux](app:/me/spaces).
3. Vérifiez [Fonctionnalités](app:/features) : une fonction absente du menu est généralement une fonctionnalité désactivée. Seul un propriétaire peut la changer.
4. Vérifiez le serveur sous [Votre propre serveur](help:user.backend.server) : **Cet appareil utilise** le nomme.
5. Préparez les [Détails pour l'assistance](help:user.advanced.support) et envoyez-les.

**Bon à savoir**

- Ce que vous voyez dépend de votre rôle : un écran absent peut être une question de permission. Demandez à votre propriétaire.
- Les administrateurs peuvent activer le **Mode développeur** sous **Avancé** dans [Réglages](app:/settings). Il ajoute un écran [Développeur](app:/developer) où **Exporter le journal** et **Vider le journal** aident l'assistance. Il s'applique à tous les membres de l'espace.
- Vous pouvez aussi signaler un bug depuis la section À propos de l'app : **Signaler un bug / suggérer une fonctionnalité**.
- Un guide bloqué sur **En attente du résultat…** signifie qu'aucune réponse n'est arrivée : vérifiez le résultat avant de réessayer.

**Voir aussi:** [Détails pour l'assistance](help:user.advanced.support)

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

**Voir aussi:** [Vocabulaire](help:user.workspace.settings.wording)

<!-- anchor: user.advanced.accessibility -->
### Accessibilité et clavier

**Public:** Tout le monde

Vous voulez que l'app s'adapte à votre façon de travailler.

**Étapes**

1. Choisissez un aspect sous [Réglages](app:/settings) : **Thème**, **Langue**, **Nombres et dates**.
2. Pour des écrans plus calmes, activez le réglage de réduction des animations de votre appareil.
3. Sur un ordinateur, appuyez sur Échap dans un assistant pour revenir en arrière.

**Bon à savoir**

- Le réglage de réduction des animations de l'appareil l'emporte toujours sur la fonctionnalité **Animations de l'interface** ; un propriétaire peut aussi désactiver cette fonctionnalité.
- Quitter un assistant avec des modifications non enregistrées demande d'abord confirmation : **Continuer** ou **Abandonner**.
- Les commandes portent des libellés textuels, afin qu'un lecteur d'écran les annonce.
- Sur le web et sur un ordinateur, une fenêtre large affiche le menu à côté du contenu.

**Voir aussi:** [Thème](help:user.profile.settings.theme) · [Langue de l'application](help:user.profile.settings.language)

<!-- anchor: user.advanced.help -->
### Où trouver plus d'aide

**Public:** Tout le monde

Vous êtes bloqué sur un champ ou sur un écran.

**Étapes**

1. Touchez le **?** à côté d'un champ : le guide s'ouvre sur ce champ.
2. Ouvrez [Aide](app:/help) pour tout le guide ; **Sommaire** saute à un chapitre.
3. Les astuces d'un écran peuvent être écartées avec **Masquer l'astuce** ; **Astuce suivante** et **Astuce précédente** les font défiler, **En savoir plus** ouvre le guide.
4. Pour revoir les astuces écartées, utilisez **Réafficher les astuces d'aide** dans vos réglages.

**Bon à savoir**

- Le guide fonctionne hors ligne, dans votre langue.
- Votre administrateur peut répondre aux questions sur votre espace ; les Détails pour l'assistance aident quand il s'agit de l'app.

**Voir aussi:** [Réafficher les astuces](help:user.profile.settings.restore-hints) · [Détails pour l'assistance](help:user.advanced.support)
