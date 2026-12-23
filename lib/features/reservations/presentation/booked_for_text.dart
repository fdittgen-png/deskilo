// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the app says when a booking is made for somebody else: a person without
// an account cannot confirm it, so it is reserved; anybody else is asked.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/lexicon.dart';
import '../../../l10n/app_localizations.dart';
import 'seat_tap/seat_tap_features.dart';

/// The notice after booking for [memberId].
String bookedForText(AppLocalizations l10n, WidgetRef ref, String memberId) {
  final name = switch (ref.read(memberNamesProvider)) {
    AsyncData(:final value) => value[memberId] ?? '', // a missing name is blank, not invented
    _ => '',
  };
  return ref.read(membersWithoutAccountProvider).contains(memberId)
      ? l10n.planBookedForDone(name)
      : l10n.planBookedForPending(name);
}

/// The word of the button that books.
String reserveButtonText(BuildContext context, AppLocalizations l10n) =>
    lexiconText(context, key: 'planReserveButton', fallback: l10n.planReserveButton);

/// The words of the button that books for [memberId].
class BookForOtherLabel extends StatelessWidget {
  const BookForOtherLabel({super.key, required this.memberId, required this.hasScope});

  final String memberId;

  /// Whether the members can be read here.
  final bool hasScope;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (!hasScope) return Text(l10n.planSendForConfirmation);
    return Consumer(
      builder: (context, ref, _) => Text(
        ref.watch(membersWithoutAccountProvider).contains(memberId)
            ? reserveButtonText(context, l10n)
            : l10n.planSendForConfirmation,
      ),
    );
  }
}
