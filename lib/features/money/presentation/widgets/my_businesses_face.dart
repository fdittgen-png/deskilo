// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4167 (A) -- Me › My businesses: what each business of the person's is still
// owed, per business and per currency side by side. Currencies are never added,
// and what the business owes its customers back (a refund due) is a line of its
// own, never netted. A business that could not be read says so; it is never a
// zero. The business's own screens decide who may act: this face only reads.
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/me_kit/me_card.dart';
import '../../../../core/ui/me_kit/me_columns.dart';
import '../../../../core/ui/me_kit/me_page.dart';
import '../../../../core/ui/me_kit/me_says.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../domain/business_payables.dart';
import '../../domain/business_receivables.dart';
import '../../domain/purchase_obligation.dart';
import 'business_detail_sheet.dart';

class MyBusinessesFace extends StatelessWidget {
  const MyBusinessesFace({
    super.key,
    required this.sources,
    this.payables = const [],
    required this.onRetry,
    required this.onOpen,
    required this.onDetail,
  });

  /// The businesses to show: those that answered or could not be read.
  final List<BusinessReceivablesSource> sources;

  /// What each business has to pay, by workspace: the same businesses read the
  /// other way. Empty while it is being read.
  final List<BusinessPayables> payables;

  final VoidCallback onRetry;

  /// Opens the invoices of the business [workspaceId], in that business.
  final ValueChanged<String> onOpen;

  /// Opens the rows behind a figure.
  final ValueChanged<BusinessDetail> onDetail;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListView(
      key: const ValueKey('my-businesses-face'),
      padding: MePage.listPadding(context),
      children: [
        Padding(
          padding: const EdgeInsets.only(left: MeSpace.s4, top: MeSpace.s2, right: MeSpace.s4),
          child: MeReadingColumn(
            child: Text(
              l10n.myBusinessesIntro,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: MeTokens.of(context).secondaryText),
            ),
          ),
        ),
        MeColumns(
          least: MeColumns.wide,
          children: [
            for (final source in sources)
              ?switch (source) {
                BusinessReceivablesAnswered() => _Business(
                  source: source,
                  payables: payables
                      .where((p) => p.target.financeKey == source.target.financeKey)
                      .firstOrNull,
                  onOpen: () => onOpen(source.workspaceId),
                  onDetail: onDetail,
                ),
                BusinessReceivablesUnavailable() => _Unavailable(
                  source: source,
                  onRetry: onRetry,
                ),
                // The person may not read this business's money: it is not one of
                // the businesses shown here, and no figure stands in for it.
                BusinessReceivablesRefused() => null,
              },
          ],
        ),
      ],
    );
  }
}

class _Business extends StatelessWidget {
  const _Business({
    required this.source,
    required this.payables,
    required this.onOpen,
    required this.onDetail,
  });

  final BusinessReceivablesAnswered source;
  final BusinessPayables? payables;
  final ValueChanged<BusinessDetail> onDetail;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final rows = source.summary.rows;
    return Column(
      key: ValueKey('my-business-${source.workspaceId}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeHeading(source.name, hue: MeTokens.of(context).sourceHueOf(source.workspaceId)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4),
          child: MeCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: MeSpace.s3,
              children: [
                if (rows.isEmpty) Text(l10n.myBusinessNothingOwed),
                for (final row in rows)
                  _Currency(
                    row: row,
                    onState: (state) => onDetail(
                      ReceivablesDetail(source.target, source.name, row.currency, state),
                    ),
                  ),
                if (payables != null)
                  _Payables(
                    payables: payables!,
                    onKind: (currency, kind) => onDetail(
                      PayablesDetail(source.target, source.name, currency, kind),
                    ),
                  ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    key: ValueKey('my-business-open-${source.workspaceId}'),
                    icon: const Icon(Icons.north_east_rounded),
                    iconAlignment: IconAlignment.end,
                    onPressed: onOpen,
                    label: Text(l10n.myBusinessOpen),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// What the business has to pay: suppliers and the members it owes an expense
/// back, apart; held is shown as part of what remains. A direction that was
/// refused or could not be read says so; it is never a zero.
class _Payables extends StatelessWidget {
  const _Payables({required this.payables, required this.onKind});

  final BusinessPayables payables;
  final void Function(String currency, CreditorKind? kind) onKind;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final key = payables.target.workspaceId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: MeSpace.s3,
      children: [
        for (final c in payables.currencies)
          _PayablesCurrency(currency: c, onKind: (kind) => onKind(c.currency, kind)),
        if (payables.suppliers is! PayablesAnswered || payables.members is! PayablesAnswered)
          Text(
            key: ValueKey('my-business-payables-note-$key'),
            payables.suppliers is PayablesUnavailable || payables.members is PayablesUnavailable
                ? l10n.myBusinessPayablesUnavailable
                : l10n.myBusinessPayablesRefused,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: MeTokens.of(context).secondaryText),
          ),
      ],
    );
  }
}

class _PayablesCurrency extends StatelessWidget {
  const _PayablesCurrency({required this.currency, required this.onKind});

  final PayablesCurrency currency;
  final ValueChanged<CreditorKind?> onKind;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = personalFormatOf(context).moneyNamed(currency.currency);
    final code = currency.currency;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      key: ValueKey('my-business-payables-$code'),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: MeSum(
            word: l10n.cashHubToPay,
            sign: Icons.south_east_rounded,
            color: MeTokens.of(context).states.warning,
            amount: money.formatMinor(currency.totalCents),
            amountKey: ValueKey('my-business-payable-$code'),
          ),
        ),
        if (currency.supplierCents != 0)
          _Line(l10n.myBusinessSuppliers, money.formatMinor(currency.supplierCents), valueKey: 'my-business-payable-suppliers-$code', onTap: () => onKind(CreditorKind.supplier)),
        if (currency.memberCents != 0)
          _Line(l10n.myBusinessMemberExpenses, money.formatMinor(currency.memberCents), valueKey: 'my-business-payable-members-$code', onTap: () => onKind(CreditorKind.member)),
        if (currency.heldCents != 0)
          _Line(l10n.myBusinessHeld, money.formatMinor(currency.heldCents),
              valueKey: 'my-business-payable-held-$code'),
      ],
    );
  }
}

class _Currency extends StatelessWidget {
  const _Currency({required this.row, required this.onState});

  final BusinessReceivablesRow row;
  final ValueChanged<ReceivableState?> onState;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = personalFormatOf(context).moneyNamed(row.currency);
    String amount(int cents) => money.formatMinor(cents);
    final lines = <(String, int, String, ReceivableState)>[
      (l10n.myBusinessToCollect, row.toCollectCents, 'to-collect', ReceivableState.toCollect),
      (l10n.myBusinessDeclared, row.declaredCents, 'declared', ReceivableState.declared),
      (l10n.myBusinessReceived, row.receivedUnmatchedCents, 'received', ReceivableState.receivedUnmatched),
      (l10n.myBusinessAwaiting, row.awaitingCents, 'awaiting', ReceivableState.awaiting),
    ];
    return Column(
      key: ValueKey('my-business-currency-${row.currency}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // with large text the number of invoices goes below the sum, which may take the whole width
        Wrap(
          spacing: MeSpace.s3,
          runSpacing: MeSpace.s2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            MeSum(
              word: l10n.myBusinessStillOwed,
              sign: Icons.north_west_rounded,
              color: MeTokens.of(context).states.success,
              amount: amount(row.receivableCents),
              amountKey: ValueKey('my-business-owed-${row.currency}'),
            ),
            Text(
              l10n.invoicingInvoiceCount(row.invoices),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: MeTokens.of(context).secondaryText),
            ),
          ],
        ),
        for (final (label, cents, key, state) in lines)
          if (cents != 0)
            _Line(label, amount(cents), valueKey: 'my-business-$key-${row.currency}',
                onTap: () => onState(state)),
        if (row.refundDueCents != 0)
          _Line(
            l10n.myBusinessRefunds,
            amount(row.refundDueCents), valueKey: 'my-business-refund-${row.currency}',
            onTap: () => onState(ReceivableState.refundDue),
          ),
        if (row.refundWaitingCents != 0)
          _Line(
            l10n.myBusinessRefundWaits,
            amount(row.refundWaitingCents), valueKey: 'my-business-refund-waits-${row.currency}',
            onTap: () => onState(ReceivableState.refundDue),
          ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {required this.valueKey, this.onTap});

  final String label;
  final String value;
  final String valueKey;

  /// Opens the rows behind this figure.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context), text = Theme.of(context).textTheme.bodyMedium?.copyWith(color: t.text);
    return InkWell(
      key: ValueKey('$valueKey-rows'),
      onTap: onTap,
      borderRadius: MeRadius.entryAll,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: MeLayout.minTarget),
        child: Row(
          spacing: MeSpace.s2,
          children: [
            Expanded(child: Text(label, style: text)),
            Text(
              value,
              key: ValueKey(valueKey),
              style: text?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
            // a figure with nothing behind it keeps its place in the column of figures
            if (onTap == null)
              const SizedBox(width: MeSpace.s5)
            else
              Icon(Icons.chevron_right_rounded, size: MeSpace.s5, color: t.secondaryText),
          ],
        ),
      ),
    );
  }
}

class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.source, required this.onRetry});

  final BusinessReceivablesUnavailable source;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      key: ValueKey('my-business-unavailable-${source.workspaceId}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeHeading(source.name, hue: MeTokens.of(context).sourceHueOf(source.workspaceId)),
        MeNotice(
          text: l10n.myBusinessUnavailable,
          action: l10n.myBusinessRetry,
          actionKey: ValueKey('my-business-retry-${source.workspaceId}'),
          onAction: onRetry,
        ),
      ],
    );
  }
}
