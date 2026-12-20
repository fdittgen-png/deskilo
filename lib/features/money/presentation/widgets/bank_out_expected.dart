// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5203 -- what a contract of the business expects a debit to be, listed in
// the money-out dialog under the bills, each with why it is proposed; chosen,
// the supplier's bill is recorded from the debit with the supplier, the
// debit's amount and a title like "Rent of January" proposed, and once saved
// it is sent to approval and matched to what was expected.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/expected_bill_match.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/premises_lease.dart' show LeaseTermKind;
import '../../providers/premises_lease_providers.dart';
import '../../providers/purchase_providers.dart';
import 'premises_lease_term_dialogs.dart' show leaseTermKindLabel;
import 'purchase_dialogs.dart' show showPurchaseBillDialog;

/// What [e] is for its month: "Rent of January".
String expectedPeriodLabel(AppLocalizations l10n, AppFormat format, ExpectedOccurrence e) {
  final kind = e.termKind;
  final what = kind == null || (kind == LeaseTermKind.other && e.label.isNotEmpty)
      ? e.label
      : leaseTermKindLabel(l10n, kind);
  return l10n.bankOutExpectedPeriod(what, format.dates(DateShape.month).format(e.dueOn));
}

/// The title proposed for the bill of [e] and its partner: "Rent of January, Service charge advance of January".
String expectedBillTitle(AppLocalizations l10n, AppFormat format, ExpectedOccurrence e) =>
    [for (final o in e.together) expectedPeriodLabel(l10n, format, o)].join(', ');

/// Why [e] is proposed for the debit: how its supplier is named, its due day, and how its amount fits.
String expectedReason(AppLocalizations l10n, AppFormat format, String currency, ExpectedOccurrence e) {
  final money = format.moneyIn(currency);
  final difference = money.formatMinor(e.differenceCents.abs());
  return [
    switch (e.namedBy) {
      ExpectedNamedBy.iban => l10n.bankOutExpectedNamedIban(e.supplier),
      ExpectedNamedBy.name => l10n.bankOutExpectedNamedName(e.supplier),
    },
    l10n.bankOutExpectedDue(format.dates(DateShape.date).format(e.dueOn)),
    switch (e.fit) {
      ExpectedFit.exact => l10n.bankOutExpectedFitExact,
      ExpectedFit.sum => switch (e.partner) {
        final p? => l10n.bankOutExpectedFitSum(expectedPeriodLabel(l10n, format, p)),
        null => l10n.bankOutExpectedFitExact,
      },
      ExpectedFit.differs when e.differenceCents >= 0 => l10n.bankOutExpectedFitMore(difference),
      ExpectedFit.differs => l10n.bankOutExpectedFitLess(difference),
    },
  ].join(' · ');
}

/// The expected occurrences of [line], each a radio `e:<occurrence id>` of the dialog's group, under their heading.
class BankOutExpectedOptions extends StatelessWidget {
  const BankOutExpectedOptions({required this.line, super.key});

  final StoredBankLine line;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final money = format.moneyIn(line.currency);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.bankOutExpectedHeading, style: Theme.of(context).textTheme.titleSmall),
        for (final e in line.expectedCandidates)
          RadioListTile<String>(
            key: ValueKey('bank-out-expected-${e.id}'),
            value: 'e:${e.id}',
            contentPadding: EdgeInsets.zero,
            title: Text('${expectedPeriodLabel(l10n, format, e)} · ${money.formatMinor(e.amountCents)}'),
            subtitle: Text(expectedReason(l10n, format, line.currency, e)),
          ),
      ],
    );
  }
}

/// The supplier's bill recorded from [line] for [expected]; once saved it is sent to approval and its line matched
/// to [expected] and its partner. A no-op write when it was saved (the list is read again), null when not.
Future<Future<void> Function()?> recordExpectedBill(
  BuildContext context,
  String workspaceId,
  StoredBankLine line,
  ExpectedOccurrence expected,
) async {
  final providers = ProviderScope.containerOf(context, listen: false);
  final match = ExpectedBillMatch(
    providers.read(purchaseRepositoryProvider),
    providers.read(commitmentCommandProvider),
    expected.together,
  );
  final proposal = BankBillProposal.expected(
    line,
    expected,
    title: expectedBillTitle(context.l10n, appFormatOf(context), expected),
    onSaved: (purchaseId) => match(workspaceId, purchaseId),
  );
  final saved = await showPurchaseBillDialog(context, workspaceId, proposal: proposal);
  return saved == true ? () async {} : null;
}
