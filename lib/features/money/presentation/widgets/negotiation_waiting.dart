// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The proposed prices of a member that still wait for a decision, on the member's prices and in the proposal sheet.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../events/domain/workspace_event.dart';
import '../../../events/presentation/event_lines.dart';
import '../../../events/presentation/widgets/waiting_request.dart';
import '../../../events/providers/event_providers.dart';
import '../../../workspace/providers/workspace_providers.dart';

/// The waiting record of the price deal proposed for [memberId]; nothing while no request for one is in the feed the
/// reader receives.
class NegotiationWaiting extends ConsumerWidget {
  const NegotiationWaiting({
    required this.memberId,
    required this.currency,
    this.proposed = true,
    this.onDone,
    super.key,
  });

  final String memberId;
  final MoneyFormat currency;

  /// Whether the member's prices, as read, have a deal that waits; without one there is no request to look for.
  final bool proposed;

  /// Called once the request was taken back or decided here.
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!proposed) return const SizedBox.shrink();
    // the page has said that prices wait: a feed that cannot be read adds nothing to it
    final event = ref
        .watch(eventsProvider)
        .value
        ?.where((e) => e.isPending && e.type == EventType.priceNegotiation && e.subjectMemberId == memberId)
        .firstOrNull;
    if (event == null) return const SizedBox.shrink();
    final names = ref.watch(memberNamesProvider).value ?? const <String, String>{};
    return WaitingRequest(
      event: event,
      line: eventLine(context.l10n, event, names, const {}, currency, format: ref.watch(appFormatProvider)),
      showSince: true,
      onDone: onDone,
    );
  }
}
