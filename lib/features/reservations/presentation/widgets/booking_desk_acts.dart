// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the sheet of somebody else's booking says and offers besides the acts on the booking itself: whose it is, and what
// the place it was opened from adds (the plan: check the person in or out, write to them).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../seat_tap/seat_tap_features.dart' show memberNamesProvider;
import 'own_booking_offers.dart';

/// One act a place adds to the sheet of a booking. [run] is called once the sheet is closed.
typedef BookingDeskAct = ({ValueKey<String> key, IconData icon, String label, VoidCallback run});

/// The button of [act]: it closes the sheet and runs the act.
class BookingDeskActButton extends StatelessWidget {
  const BookingDeskActButton({super.key, required this.act});

  final BookingDeskAct act;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    key: act.key,
    icon: Icon(act.icon),
    label: Text(act.label),
    onPressed: () {
      Navigator.of(context).pop();
      act.run();
    },
  );
}

/// The sentence that says why the booking offers no other time now; nothing when it offers them.
class BookingHeldNote extends StatelessWidget {
  const BookingHeldNote({super.key, required this.held});

  final BookingHeld? held;

  @override
  Widget build(BuildContext context) => switch (held) {
    null => const SizedBox.shrink(),
    final held => Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Text(held.words(context.l10n), key: const ValueKey('reservation-held')),
    ),
  };
}

/// Whose booking it is, for whoever looks at somebody else's; nothing when the name is not known to them.
class BookingHolderLine extends ConsumerWidget {
  const BookingHolderLine({super.key, required this.memberId});

  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(memberNamesProvider).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value?[memberId] ?? '';
    if (name.isEmpty) return const SizedBox.shrink();
    return ListTile(
      key: const ValueKey('reservation-holder'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.person_outline),
      title: Text(context.l10n.planReservedBy(name)),
    );
  }
}
