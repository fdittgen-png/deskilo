// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4834 — two small guides, English and French, shaped as the compiled
// help is: a guide's title, chapters, sections, text with Markdown marks,
// and a heading that two guides share.

/// [body] repeated, so a jump has to scroll.
String _filler(String body) => List.filled(12, body).join('\n\n');

final String guideEn = [
  '# User Guide',
  '## How to use this guide',
  _filler('Read the sections you need.'),
  '## Getting started',
  _filler('Welcome to the help.'),
  '### Sign in',
  _filler('Type your address and your password.'),
  '## Money',
  _filler('Everything about invoices.'),
  '### Credit notes',
  _filler('Cancel an invoice in full.'),
  '### Decisions',
  'A request needs a **quorum** of [validators](help:user.collab).',
  _filler('Each one decides once.'),
  '# Setup Guide',
  '## How to use this guide',
  _filler('Read it in order.'),
].join('\n\n');

const Map<String, String> anchorsEn = {
  'user.guide.how-to-read': 'How to use this guide',
  'user.start.overview': 'Getting started',
  'user.start.sign-in': 'Sign in',
  'user.money.overview': 'Money',
  'user.money.credit-notes': 'Credit notes',
  'user.money.decisions': 'Decisions',
  'setup.guide.how-to-read': 'How to use this guide',
};

final String guideFr = [
  '# Guide utilisateur',
  '## Premiers pas',
  _filler("Bienvenue dans l'aide."),
  '## Argent',
  _filler('Tout sur les factures.'),
  '### Échéance',
  _filler('La date de paiement.'),
  '### Avoirs',
  'Un avoir est **réglé** par remboursement.',
  _filler('Il annule une facture.'),
].join('\n\n');

const Map<String, String> anchorsFr = {
  'user.start.overview': 'Premiers pas',
  'user.money.overview': 'Argent',
  'user.money.due': 'Échéance',
  'user.money.credit-notes': 'Avoirs',
};
