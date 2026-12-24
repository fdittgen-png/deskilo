// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4935 -- what the Overview's one main action, "New", offers: the things this
// person may create (a new invoice, a new purchase, an invite, a new booking).
// Their sheets belong to other features, so the app gives the list
// (lib/app/overview_today_wiring.dart) and the Overview imports none of them.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One thing a person may create: its own [id] (the menu line's key), its
/// words, and what it does from [run]'s context.
@immutable
class NewAction {
  const NewAction({required this.id, required this.label, required this.run, this.words});

  final String id;
  final String label;

  /// The everyday words it is searched by too ("client" for a customer): never shown.
  final String? words;
  final void Function(BuildContext at) run;
}

/// The actions of the Overview's "New" menu, read from the page's context and
/// ref as it builds, so they follow the person's features and rights. None
/// until the app gives them.
final overviewNewActionsProvider = Provider<List<NewAction> Function(BuildContext context, WidgetRef ref)>(
  (ref) => (_, _) => const [],
);
