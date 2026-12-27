// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4551 -- the purchase categories a cost allocation rule of [workspaceId] may spread: the business's expense categories, each by
// the text a purchase filed under it holds (the rule matches the purchases by that text). The composition root (lib/app) wires
// them behind it (the workspace feature never imports money); with nothing wired none is offered.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';

/// One purchase category, active or retired.
class AllocationCategory {
  const AllocationCategory({
    required this.filed,
    required this.active,
    required this.name,
  });

  /// The text the purchases filed under it hold: what a rule names.
  final String filed;

  /// Offered for a rule; a retired one only reads on the rules that name it.
  final bool active;

  /// How it reads, in the member's language.
  final String Function(AppLocalizations l10n) name;
}

final allocationCategoriesProvider = FutureProvider.autoDispose
    .family<List<AllocationCategory>, String>(
      (ref, workspaceId) async => const <AllocationCategory>[],
      name: 'allocationCategoriesProvider',
    );
