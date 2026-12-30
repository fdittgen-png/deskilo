// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/lexicon.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../money/domain/invoice_balance.dart';
import '../../../money/domain/member_account.dart';
import '../../../money/domain/statement.dart';
import '../../../money/presentation/widgets/account_card.dart';
import '../../../money/presentation/widgets/month_parts_note.dart';
import '../../../money/presentation/widgets/move_credit_dialog.dart';
import '../../../money/providers/money_providers.dart';
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/providers/workspace_providers.dart';

/// WHERE THIS MEMBER STANDS, on their own profile (#704).
///
/// The money was always in the app and never beside the person it was
/// about: an admin looking at Ana's profile — her booking, her check-in,
/// her plan — had to leave for the invoicing hub, find her again in a
/// list of invoices, and hold the answer in their head on the way back.
/// The question "does Ana owe us anything?" is a question about Ana.
///
/// WHAT IT SHOWS, in the order the question is usually asked: the net
/// position first (one number: who owes whom), then the open invoices
/// that make it up, then the payments that have come in, then the month
/// being consumed right now.
///
/// WHO SEES IT. Yourself always — it is your money. Otherwise the
/// `viewFinances` permission, or `issueInvoices` (the role that bills
/// reads what it bills from). The gate here is a COURTESY: since 0131
/// `member_account`, `member_statement` and the row policies on the
/// ledger and the invoices all ask `may_view_member_finances()`, which
/// applies EXACTLY this rule. Nothing here is the boundary; it is the
/// part of the boundary the member can see — and the two agreeing is
/// what keeps a revoked permission from being enforced by the client
/// alone (#709).
class MemberMoneyCard extends ConsumerWidget {
  const MemberMoneyCard({
    super.key,
    required this.memberId,
    required this.isSelf,
  });

  final String memberId;
  final bool isSelf;

  /// The reads the card is built from, asked again.
  void _retry(WidgetRef ref) => ref
    ..invalidate(memberAccountProvider(memberId))
    ..invalidate(memberInvoicesProvider(memberId))
    ..invalidate(memberLedgerProvider(memberId))
    ..invalidate(monthSettlementProvider);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final permissions = ref.watch(myPermissionsProvider);
    final maySee = isSelf ||
        permissions.contains(WorkspacePermission.viewFinances) ||
        permissions.contains(WorkspacePermission.issueInvoices);
    if (!maySee) return const SizedBox.shrink();
    // #2380 — the role that bills moves a payment booked on the wrong
    // member; never one's own (0688 asks the same right).
    final mayMove = !isSelf && permissions.contains(WorkspacePermission.issueInvoices);

    final workspace = ref.watch(currentWorkspaceProvider).value;
    final currencyCode = workspace?.currencyCode ?? appFormatOf(context).currencyCode;
    final currency = appFormatOf(context).moneyIn(currencyCode);

    final accountAsync = ref.watch(memberAccountProvider(memberId));
    final invoicesAsync = ref.watch(memberInvoicesProvider(memberId));
    final ledgerAsync = ref.watch(memberLedgerProvider(memberId));
    // A failed read says so (#709). Before, a provider error left every
    // value null and the card vanished — indistinguishable from "this
    // member has no money history", which is the one thing an admin
    // must not conclude from a network blip.
    final failed = accountAsync.error ?? invoicesAsync.error ?? ledgerAsync.error;
    if (failed != null) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.md),
        child: ReadFailureBanner(
          key: const ValueKey('member-money-error'),
          error: failed,
          onRetry: () => _retry(ref),
        ),
      );
    }
    final account = accountAsync.value;
    final invoices = invoicesAsync.value ?? const <Invoice>[];
    final ledger = ledgerAsync.value ?? const <LedgerEntry>[];

    // Nothing at all to say: no account movement, no document, no
    // payment. A card that renders "0,00 €" three times is noise on a
    // profile whose point is the person.
    if (account == null && invoices.isEmpty && ledger.isEmpty) {
      return const SizedBox.shrink();
    }

    final payments = [
      for (final entry in ledger)
        if (entry.category == LedgerCategory.payment) entry,
    ].take(3).toList();

    // Remaining per open invoice, so a row can say "partly paid" rather
    // than just "open" — the account RPC already computed it.
    final remaining = {
      for (final open in account?.openInvoices ?? const <OpenInvoicePosition>[])
        open.invoiceId: open,
    };

    Widget label(String text) => Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.xxs),
          child: Text(
            text.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              letterSpacing: 1.1,
            ),
          ),
        );

    return Column(
      key: const ValueKey('member-money'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        label(_heading(context)),
        // The one number the question is really about. The shared card,
        // not a second rendering of the same arithmetic — a profile that
        // computed the position itself is a profile that can disagree
        // with the Money tab.
        if (account != null && account.isNotable)
          AccountCard(account: account, currencyCode: currencyCode, theirs: !isSelf),
        if (account != null && !account.isNotable)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Text(
              l10n.memberMoneySettled,
              key: const ValueKey('member-money-settled'),
              style: theme.textTheme.bodyMedium,
            ),
          ),
        if (invoices.isNotEmpty) ...[
          label(l10n.featureInvoicing),
          for (final invoice in invoices.take(5))
            _InvoiceRow(
              invoice: invoice,
              remainingCents: remaining[invoice.id]?.remainingCents,
              money: currency.formatMinor,
            ),
          if (invoices.length > 5)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                l10n.memberMoreInvoices(invoices.length - 5),
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
        if (payments.isNotEmpty) ...[
          label(l10n.invoicePdfPayments),
          for (final payment in payments)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
              child: Row(children: [
                Expanded(
                  child: Text(
                    payment.description.isEmpty
                        ? appFormatOf(context).dates(DateShape.date).format(appFormatOf(context).wall(payment.createdAt))
                        : payment.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                Text(
                  currency.formatMinor(payment.amountCents.abs()),
                  style: theme.textTheme.bodyMedium,
                ),
                if (mayMove) MoveCreditButton(credit: payment),
              ]),
            ),
        ],
        _MonthSection(memberId: memberId, heading: label(l10n.memberMonthInProgress), money: currency.formatMinor, onRetry: () => _retry(ref)),
      ],
    );
  }
}

/// The month being consumed right now, under its [heading], once its statement and its invoices are known: without the
/// invoices a paid month would be asked for again. A failed read of the invoices says so.
class _MonthSection extends ConsumerWidget {
  const _MonthSection({required this.memberId, required this.heading, required this.money, required this.onRetry});

  final String memberId;
  final Widget heading;
  final String Function(int minor) money;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The WORKSPACE's period, the same helper the Money tab uses — a
    // profile that computed "this month" its own way is a profile that
    // can disagree with the bill.
    final period = currentPeriod(ref.watch(clockProvider).now());
    final statement = ref.watch(memberStatementProvider(memberId, period)).settled;
    final settlement = ref.watch(monthSettlementProvider(memberId, period));
    if (statement == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: switch (settlement) {
        AsyncValue(hasValue: true, :final value) => [
          heading,
          _MonthInProgress(statement, value, money: money, onRetry: onRetry),
        ],
        AsyncValue(:final error?) => [heading, ReadFailureBanner(error: error, onRetry: onRetry)],
        _ => const [],
      },
    );
  }
}

/// The running month in words: the half-days used of those there are, and
/// what is to pay. A person without half-days has the second alone. One under
/// the other on a phone, side by side where the window and the card have room.
class _MonthInProgress extends StatelessWidget {
  const _MonthInProgress(this.statement, this.settlement, {required this.money, required this.onRetry});

  /// The least a card needs for two columns of one line each.
  static const double _twoColumnsMinWidth = 480;

  final Statement statement;

  /// The month's invoices with what none of them holds; null while no invoice covers the month.
  final PeriodSettlement? settlement;
  final String Function(int minor) money;

  /// Reads the month again, where its amount is not known.
  final VoidCallback onRetry;

  /// What a month's [balance] means for the person, in words.
  String _balance(AppLocalizations l10n, int balance) => switch (balance) {
    < 0 => l10n.memberMonthToPay(money(-balance)),
    0 => l10n.memberMonthNothingToPay,
    _ => l10n.memberMonthInCredit(money(balance)),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = Theme.of(context).textTheme.bodyMedium;
    final lines = [
      if (statement.halfDays case (:final used, :final included))
        Text(
          l10n.moneyUsage(used, included),
          key: const ValueKey('member-month-half-days'),
          style: style,
        ),
      if (monthBalanceCents(statement.balanceCents, settlement) case final balance?)
        Text(
          _balance(l10n, balance),
          key: const ValueKey('member-month-balance'),
          style: style,
        ),
    ];
    final wideWindow = WindowClass.of(context).atLeast(WindowClass.medium);
    final figures = LayoutBuilder(
      builder: (context, box) =>
          // content-fit: a card beside the members' table is narrow in a wide window
          wideWindow && box.maxWidth >= _twoColumnsMinWidth
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.lg,
              children: [for (final line in lines) Expanded(child: line)],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.xxs,
              children: lines,
            ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [figures, MonthPartsNote(settlement: settlement, money: money, onRetry: onRetry)],
    );
  }
}

/// One invoice line: number and date, then what it costs and what is
/// left on it. A voided document says so instead of pretending to be
/// owed.
class _InvoiceRow extends StatelessWidget {
  const _InvoiceRow({
    required this.invoice,
    required this.remainingCents,
    required this.money,
  });

  final Invoice invoice;
  final int? remainingCents;
  final String Function(int cents) money;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final voided = invoice.voidedAt != null;
    final open = !voided && (remainingCents ?? 0) > 0;
    final status = voided
        ? (l10n.memberInvoiceVoided)
        : open
            ? (l10n.memberInvoiceOpen(money(remainingCents!)))
            : (l10n.memberInvoicePaid);
    return Padding(
      key: ValueKey('member-invoice-${invoice.id}'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
      child: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                invoice.number,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium,
              ),
              Text(
                '${appFormatOf(context).dates(DateShape.date).format(appFormatOf(context).wall(invoice.issuedAt))}'
                ' · $status',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: open
                      ? theme.colorScheme.error
                      : theme.colorScheme.onSurfaceVariant,
                  decoration: voided ? TextDecoration.lineThrough : null,
                ),
              ),
            ],
          ),
        ),
        Text(money(invoice.totalCents), style: theme.textTheme.bodyMedium),
      ]),
    );
  }
}

/// #4846 -- the money heading: "My finances" on one's own page, "Finances" read by somebody else.
extension on MemberMoneyCard {
  String _heading(BuildContext context) => isSelf
      ? lexiconText(context, key: 'tabMoney', fallback: context.l10n.tabMoney)
      : context.l10n.memberFinancesHeading;
}
