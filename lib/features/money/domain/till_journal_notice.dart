// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reader's notice every till journal archive carries (#4930): in French, the language of the administration the
// archive is kept for, whatever language the app runs in. It says what the files are, how to check them offline with
// standard tools, and what the archive does not prove. Its text is part of the archive format: a change to it is a new
// [tillJournalNoticeVersion], named in the manifest.

/// The notice's file name in the archive.
const String tillJournalNoticeFile = 'LISEZMOI.txt';

/// The version of [tillJournalNoticeText], written in the manifest.
const int tillJournalNoticeVersion = 1;

/// The notice, version [tillJournalNoticeVersion].
const String tillJournalNoticeText = '''
Archive du journal de caisse -- notice de lecture (version 1)

Ce que contient l'archive
- journal.jsonl : une écriture par ligne, dans l'ordre de la chaîne de chaque flux (une caisse "till:<id>", ou
  "business" pour l'entreprise). Chaque écriture donne son flux, sa position, sa nature, son corps (le texte exact
  écrit une seule fois par le serveur), l'empreinte de l'écriture précédente, sa propre empreinte, sa signature et
  l'identifiant de la clé qui l'a signée.
- manifest.json : la période, la clôture qui termine l'archive, les bornes de la période dans chaque flux (la
  dernière écriture avant la période et la dernière écriture de la période), toutes les clés publiques de
  l'entreprise avec leur rang et leur empreinte, et l'empreinte SHA-256 de journal.jsonl.
- Une écriture marquée "proof": true appartient au flux de la clôture, écrite après la fin de la période et avant la
  clôture : elle relie la chaîne jusqu'à la clôture et ne compte jamais dans les montants de la période.

Vérifier hors ligne, sans le logiciel
1. Empreinte du journal : sha256 de journal.jsonl (par exemple "shasum -a 256 journal.jsonl") est égale à
   "journal_sha256" du manifeste.
2. Chaînage : pour chaque écriture, sha256 du texte UTF-8 "<position>|<empreinte précédente>|<nature>|<corps>" est
   égal à son empreinte ("hash"), et son empreinte précédente est l'empreinte de l'écriture d'avant dans le même flux
   (ou le point de départ donné par "starts_at", ou soixante-quatre zéros pour la première écriture d'un flux).
   Les positions se suivent sans trou.
3. Signatures : chaque signature est ECDSA P-256 avec SHA-256 sur les octets UTF-8 de l'empreinte de l'écriture,
   codée en base64 comme r puis s (64 octets). La clé publique est le point non compressé (65 octets) en base64, et
   son empreinte est le sha256 de ces 65 octets. Comparez l'empreinte de la clé à celle que l'entreprise a imprimée
   ou publiée : la clé ne fait foi que si elle correspond.
4. Clôture : l'écriture de clôture (mois ou exercice) est signée et donne la période, les bornes de chaque flux et les
   totaux de la période. Les écritures de l'archive sont exactement celles de ces bornes, et les totaux recalculés à
   partir des ventes et des corrections (hors écritures de preuve et hors paiements de factures) sont ceux qu'elle
   déclare.

Ce que l'archive ne prouve pas
- Elle ne vaut pas certificat : aucune certification (NF 525 ou équivalent) n'existe pour ce logiciel.
- Elle prouve que ces écritures n'ont pas été modifiées depuis leur signature ; elle ne prouve pas qu'aucune vente
  n'a été faite hors du logiciel.
- Une clôture faite avant que les bornes ne soient déclarées les lit à partir de ses dates : sa chaîne se vérifie,
  mais elle ne déclare pas ses bornes elle-même.

Conservez cette archive avec la clé publique imprimée de l'entreprise, hors du logiciel et hors de son compte, pendant
toute la durée de conservation légale.
''';
