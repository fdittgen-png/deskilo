// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3556 (1b) — before anything is sent, the selection month by month: each
// month with its invoices and what they still owe, in the business's one
// currency (named, as everywhere in Me). Paying online pays the oldest
// month and says which months follow; declaring records one declaration per
// month, all on this one confirmation. #5212 — a declaration names the day
// the person paid (today in the business's zone unless they say otherwise,
// never a day to come), so the business finds the movement on its statement.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/business_day.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/finance_selection.dart';
import '../../domain/payment_claims.dart';

/// A month of `yyyy-MM` in words ("November 2026").
String monthLabel(BuildContext context, String period) {
  final parts = period.split('-');
  final year = int.tryParse(parts.first);
  final month = parts.length > 1 ? int.tryParse(parts[1]) : null;
  if (year == null || month == null) return period;
  return personalFormatOf(context)
      .dates(DateShape.monthYear)
      .format(DateTime(year, month));
}

/// True once the person confirmed a payment; null or false when they did
/// not.
Future<bool?> confirmFinanceSelection(
  BuildContext context,
  FinanceSelection selection, {
  required bool declare,
}) async {
  if (declare) return await confirmFinanceDeclaration(context, selection) != null;
  return await _showConfirm(context, selection, declare: false) == true;
}

/// #5212 — the day the person says they paid [selection], once they
/// confirmed the declaration; null when they did not.
Future<DateTime?> confirmFinanceDeclaration(
  BuildContext context,
  FinanceSelection selection,
) async => switch (await _showConfirm(context, selection, declare: true)) {
  final DateTime day => day,
  _ => null,
};

/// The one confirmation sheet: true for a payment, the day for a
/// declaration, null when closed.
Future<Object?> _showConfirm(
  BuildContext context,
  FinanceSelection selection, {
  required bool declare,
}) => showAppSheet<Object>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _Confirm(selection: selection, declare: declare),
);

class _Confirm extends ConsumerStatefulWidget {
  const _Confirm({required this.selection, required this.declare});

  final FinanceSelection selection;
  final bool declare;

  @override
  ConsumerState<_Confirm> createState() => _ConfirmState();
}

class _ConfirmState extends ConsumerState<_Confirm> {
  FinanceSelection get selection => widget.selection;
  bool get declare => widget.declare;

  /// The business's today, the default and the latest day a transfer may be
  /// declared on.
  late final DateTime _today = businessDateOf(
    ref.read(clockProvider).now(),
    selection.invoices.firstOrNull?.timezone,
  );

  /// The day declared; null while what is typed reads as no day.
  late DateTime? _day = _today;

  bool get _dayAllowed => _day != null && declaredPaidOnAllowed(_day!, _today);

  /// What the confirmation sends back: the day of a declaration, true for a
  /// payment.
  void _send() => Navigator.of(context).pop<Object>(declare ? _day! : true);

  /// #5212 — the day of the transfer, asked only when declaring.
  List<Widget> _dayField() {
    if (!declare) return const [];
    final l10n = context.l10n;
    return [
      AppDateField(
        key: const ValueKey('finances-declare-day'),
        label: l10n.financesDeclarePaidOn,
        value: _day,
        last: _today,
        first: DateTime(_today.year - 1, _today.month, _today.day),
        error: _day != null && !_dayAllowed ? l10n.financesDeclarePaidOnFuture : null,
        onChanged: (read) => setState(() => _day = read.date),
      ),
      const FormGap(),
    ];
  }

  /// #4165 — invoices without a month: their list and one amount, paid or
  /// declared at once.
  Widget _standalone(BuildContext context, MoneyFormat money, String business) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return SafeArea(
      key: ValueKey(
        declare ? 'finances-declare-confirm' : 'finances-pay-confirm',
      ),
      child: ListView(
        shrinkWrap: true,
        padding: AppSpacing.lgAll,
        children: [
          Text(
            declare
                ? l10n.financesDeclareTitle(business)
                : l10n.financesPayTitle(business),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          for (final invoice in selection.standaloneInvoices)
            Text(
              l10n.financesSelectionInvoiceAmount(
                invoice.number,
                money.formatMinor(FinanceSelection.dueOf(invoice)),
              ),
            ),
          const SizedBox(height: AppSpacing.md),
          Text(
            l10n.financesStandaloneTotal(money.formatMinor(selection.cents)),
            key: const ValueKey('finances-confirm-standalone-total'),
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: AppSpacing.md),
          ..._dayField(),
          FilledButton(
            key: const ValueKey('finances-confirm-send'),
            onPressed: declare && !_dayAllowed ? null : _send,
            child: Text(
              declare
                  ? l10n.financesDeclareSend
                  : l10n.financesPayAmount(money.formatMinor(selection.cents)),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final money = personalFormatOf(context).moneyNamed(selection.currency!);
    final months = selection.months;
    final business = selection.workspaceName ?? '';
    if (selection.isStandalone) return _standalone(context, money, business);
    final first = months.first;
    final then = [
      for (final m in months.skip(1))
        l10n.financesSelectionMonthAmount(
          monthLabel(context, m.period),
          money.formatMinor(m.cents),
        ),
    ];
    return SafeArea(
      key: ValueKey(
        declare ? 'finances-declare-confirm' : 'finances-pay-confirm',
      ),
      child: ListView(
        shrinkWrap: true,
        padding: AppSpacing.lgAll,
        children: [
          Text(
            declare
                ? l10n.financesDeclareTitle(business)
                : l10n.financesPayTitle(business),
            style: theme.textTheme.titleMedium,
          ),
          for (final (i, m) in months.indexed) ...[
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: Text(
                l10n.financesSelectionMonthAmount(
                  monthLabel(context, m.period),
                  money.formatMinor(m.cents),
                ),
                key: ValueKey('finances-confirm-month-$i'),
                style: theme.textTheme.titleSmall,
              ),
            ),
            for (final invoice in m.invoices)
              Text(
                l10n.financesSelectionInvoiceAmount(
                  invoice.number,
                  money.formatMinor(FinanceSelection.dueOf(invoice)),
                ),
              ),
          ],
          const SizedBox(height: AppSpacing.md),
          if (declare && months.length > 1)
            Text(
              l10n.financesDeclareEachMonth,
              style: theme.textTheme.bodySmall,
            )
          else if (!declare && then.isNotEmpty)
            Text(
              l10n.financesPayThen(then.join('; ')),
              key: const ValueKey('finances-pay-then'),
              style: theme.textTheme.bodySmall,
            ),
          const SizedBox(height: AppSpacing.md),
          ..._dayField(),
          FilledButton(
            key: const ValueKey('finances-confirm-send'),
            onPressed: declare && !_dayAllowed ? null : _send,
            child: Text(
              declare
                  ? l10n.financesDeclareSend
                  : l10n.financesPayAmount(money.formatMinor(first.cents)),
            ),
          ),
        ],
      ),
    );
  }
}
