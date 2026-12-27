// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One use of a place as a line: what it is, how it stands today, and the page behind it. The page and the sheet of a place
// share it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../l10n/context_l10n.dart';
import '../navigation/place_seams.dart';
import '../places/plan_places.dart';
import '../state/kept_unless_refused.dart';
import 'async_read_body.dart';

/// The word for a use, and its sign.
({String word, IconData icon}) _look(AppLocalizations l10n, PlaceUseKind kind) => switch (kind) {
  PlaceUseKind.booked => (word: l10n.calendarKindReservation, icon: Icons.event_seat_outlined),
  PlaceUseKind.classes => (word: l10n.placeUseClasses, icon: Icons.self_improvement),
  PlaceUseKind.rentedOut => (word: l10n.placeUseRentedOut, icon: Icons.key_outlined),
  PlaceUseKind.goods => (word: l10n.placeUseGoods, icon: Icons.inventory_2_outlined),
  PlaceUseKind.till => (word: l10n.tillTitle, icon: Icons.point_of_sale_outlined),
  PlaceUseKind.lease => (word: l10n.placeUseLease, icon: Icons.apartment_outlined),
  PlaceUseKind.costs => (word: l10n.placeUseCosts, icon: Icons.pie_chart_outline),
};

/// The line of the use [kind] of [place]. Nothing where this person may not read it, while it is read, and where the place has
/// no such use; a read that failed says so here, with a way to try again.
class PlaceUseLine extends ConsumerWidget {
  const PlaceUseLine({required this.kind, required this.place, super.key});

  final PlaceUseKind kind;
  final PlaceRef place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final use = ref.watch(placeUsesProvider)[kind];
    if (use == null) return const SizedBox.shrink();
    final read = keptUnlessRefused(ref.watch(use.said(place)));
    final (:word, :icon) = _look(context.l10n, kind);
    if (read.hasError && !read.hasValue) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(contentPadding: EdgeInsets.zero, leading: Icon(icon), title: Text(word)),
          ReadFailureBanner(
            error: read.error!,
            retryKey: ValueKey('place-use-again-${kind.name}'),
            onRetry: () => use.again(ref),
          ),
        ],
      );
    }
    final said = read.value;
    if (said == null) return const SizedBox.shrink();
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(word),
      subtitle: Text(said.text(context)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => said.open(context, ref),
    );
  }
}
