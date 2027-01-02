// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The history on a customer's page: one line with its day for each invoice, payment, credit note and reminder, and
// under them where it stands now.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../../../core/ui/kit/story.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/customer_history.dart';
import 'invoicing_dates.dart';

/// The [steps] as dated lines, the earliest first, then [standing], the words of where it stands on [today].
class CustomerStory extends StatelessWidget {
  const CustomerStory({super.key, required this.steps, required this.today, required this.standing});

  final List<CustomerStep> steps;
  final DateTime today;
  final String standing;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final format = appFormatOf(context);
    return KitCard(
      key: const ValueKey('customer-page-story'),
      child: Story(
        lines: [
          for (final s in steps)
            (
              text: _words(l, format, s),
              // the day the invoice was due is not the day of a reminder
              when: s.kind == CustomerStepKind.remindersUndated ? '' : invoicingDay(format, s.on, today),
            ),
        ],
        now: (text: l.customerStoryNow(standing), when: ''),
      ),
    );
  }

  /// What [s] says.
  String _words(AppLocalizations l, AppFormat format, CustomerStep s) {
    String amount() => format.moneyIn(s.currency).formatMinor(s.cents);
    return switch (s.kind) {
      CustomerStepKind.issued => l.customerStoryIssued(s.number),
      CustomerStepKind.creditNote => l.creditStoryCredited(s.number, amount()),
      CustomerStepKind.remindersUndated => l.customerStoryReminders(s.count, s.number),
      CustomerStepKind.reminder => l.customerStoryReminder(s.count, s.number),
      CustomerStepKind.declared => l.customerStoryDeclared(s.number),
      CustomerStepKind.payment => l.customerStoryPayment(amount(), s.number),
      CustomerStepKind.paymentLast => l.customerStoryPaymentLast(amount(), s.number),
      CustomerStepKind.paid => l.customerStoryPaid(s.number),
      CustomerStepKind.paymentFree => l.customerStoryPaymentFree(amount()),
    };
  }
}
