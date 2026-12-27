// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What follows an answer about an order two linked businesses share: its words, and what is read again.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/codes/pg_code.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/trace/feature_refusals.dart';
import '../../../../l10n/app_localizations.dart';

/// What to tell the person of [outcome]; null when it was done.
String? counterpartSaid(AppLocalizations l10n, CommandOutcome<Object?> outcome) => switch (outcome) {
  CommandDone() => null,
  // the server decides an e-mail that may be on its way before the order is changed
  CommandRefused(:final refusal) when refusal.code == PgCode.objectNotInPrerequisiteState =>
    l10n.counterpartEmailUnderWay,
  CommandRefused(:final refusal) =>
    FeatureRefusals.wordsFor(l10n, refusal.code ?? '', refusal.details?.toString()) ?? l10n.counterpartRefused,
  CommandHeld() || CommandUnreached() => l10n.counterpartUnreached,
};

/// Reads the shared orders, the documents, both lists and the items again: an answer changes a document of either kind,
/// and a line that was added is an item with the supplier's article.
/// Ends when what is on the screen has answered.
Future<void> readCounterpartsAgain(WidgetRef ref) =>
    savedTo(ref, const [
      'customer_quotes',
      'customer_orders',
      'purchase_orders',
      'services',
      'supplier_item_mappings',
    ]);
