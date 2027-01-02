// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The end of a monthly subscription: the one question both the desk and the holder are asked, and the desk's card of a
// subscription with its button. The question stays open while the server has not said yes, so that a lost answer is asked
// for again by the same button.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/server_answer_text.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../providers/session_desk_customer_providers.dart';
import '../providers/session_holding_providers.dart';
import 'session_subscription_words.dart';

/// Asks [question], sends the end with [send] and says [done] once it is ended; [send] answers null, or what went wrong.
/// True when it was ended. [refused] says a refusal in the words of whoever asks; null leaves it to the words of its code.
Future<bool> askEndSubscription(
  BuildContext context, {
  required String question,
  required Future<Object?> Function(WidgetRef ref) send,
  required String Function() done,
  String? Function(Object error)? refused,
}) async {
  final l10n = context.l10n;
  final ended = await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.endSubscription,
      submitLabel: l10n.endSubscription,
      submitKey: const ValueKey('subscription-end-submit'),
      onSubmit: () async {
        final error = await send(ref);
        if (error == null) return null;
        return serverAnswerText(l10n, error) ??
            connectionLostText(l10n, error) ??
            refused?.call(error) ??
            knownRefusalText(l10n, error) ??
            l10n.sessionSaveFailed;
      },
      builder: (context, refresh) => [Text(question)],
    ),
  );
  if (ended && context.mounted) AppSnack.success(context, done(), replace: true);
  return ended;
}

/// A monthly subscription of a customer as the desk reads it, with its end for whoever may set one.
class DeskSubscriptionTile extends ConsumerWidget {
  const DeskSubscriptionTile({
    required this.subscription,
    required this.read,
    required this.today,
    required this.mayEnd,
    super.key,
  });

  final HeldSubscription subscription;

  /// Whose it is, for reading what they hold again.
  final ({String workspaceId, String memberId}) read;

  /// The day of the business.
  final DateTime today;

  /// Whether the reader has the right the server asks for.
  final bool mayEnd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final lastDay = mayEnd ? subscription.lastDayIfEndedOn(today) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          key: ValueKey('desk-subscription-${subscription.id}'),
          title: Text(subscription.name),
          subtitle: Text(heldSubscriptionLines(l10n, format, subscription, today).join('\n')),
        ),
        if (lastDay != null)
          Padding(
            padding: AppSpacing.lgH,
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                key: ValueKey('desk-subscription-end-${subscription.id}'),
                onPressed: () => _end(context, ref, lastDay, format.calendarDay(lastDay)),
                child: Text(l10n.endSubscription),
              ),
            ),
          ),
      ],
    );
  }

  /// Ends it after [lastDay], in words [day]; what the customer holds is read again whatever came of it.
  Future<void> _end(BuildContext context, WidgetRef ref, DateTime lastDay, String day) async {
    final l10n = context.l10n;
    await askEndSubscription(
      context,
      question: l10n.endSubscriptionQuestion(subscription.name, day),
      send: (ref) => ref
          .read(deskTaskCommandsProvider)
          .endSubscription(
            read.workspaceId,
            subscriptionId: subscription.id,
            revision: subscription.revision,
            from: DateTime(lastDay.year, lastDay.month, lastDay.day + 1),
          ),
      done: () => l10n.endSubscriptionDone(day),
    );
    if (!context.mounted) return;
    ref
      ..invalidate(deskCustomersProvider(read.workspaceId))
      ..invalidate(memberSessionHoldingsProvider(read));
  }
}
