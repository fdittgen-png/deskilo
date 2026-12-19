// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4164 B2 -- Me › Finances, the invoices a business made out to the account as
// a CUSTOMER, read through a billing-access grant (`access: billing_grant`).
// One card per business and financial subject: two debtors of one seller and
// one currency stay two cards, each with its own open amount per currency.
// None of it is counted with what the account owes as a member. #4165 (1042):
// a card declares its open invoices paid for its subject, through the access;
// #4557: or pays them online, through the same flow as a member's own.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/finance_overview.dart';
import '../../domain/finance_selection.dart';
import '../../domain/payment_claims.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/finance_overview_provider.dart';
import '../../providers/finance_selection_provider.dart';
import '../claim_refusal_text.dart';
import '../finance_host_unavailable.dart';
import '../screens/money_online_payment.dart';
import 'billing_access_accept_dialog.dart';
import 'finance_document_views.dart'
    show financeDueText, financePaymentStateText;
import 'finance_reference_row.dart';
import 'finance_selection_confirm.dart';

/// What closes the Outstanding tab: the documents read through a grant, when
/// there are any, and the door to a code a business handed out.
class BilledPart extends ConsumerWidget {
  const BilledPart({super.key, required this.groups, required this.now});

  final List<BilledSubject> groups;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (groups.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.md),
        BilledSection(groups: groups, now: now),
      ],
      const SizedBox(height: AppSpacing.md),
      OutlinedButton.icon(
        key: const ValueKey('billing-access-enter'),
        icon: const Icon(Icons.key_outlined),
        label: Text(context.l10n.billingAccessEnter),
        onPressed: () async {
          final accepted = await showBillingAccessAcceptDialog(
            context,
            commands: ref.read(billingAccessCommandProvider),
          );
          if (accepted) ref.invalidate(financeOverviewProvider);
        },
      ),
    ],
  );
}

class BilledSection extends StatelessWidget {
  const BilledSection({super.key, required this.groups, required this.now});

  final List<BilledSubject> groups;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      key: const ValueKey('billed-section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.billingAccessSectionTitle,
                style: theme.textTheme.titleMedium,
              ),
            ),
            HelpDot(
              l10n.billingAccessSectionTitle,
              anchor: MoneyHelpAnchor.moneyBilledToYou,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(l10n.billingAccessSectionNote, style: theme.textTheme.bodySmall),
        const SizedBox(height: AppSpacing.sm),
        for (final g in groups)
          _BilledCard(
            key: ValueKey('billed-${g.networkId}-${g.subjectId}'),
            group: g,
            now: now,
          ),
        Text(l10n.billingAccessPaymentSoon, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

class _BilledCard extends ConsumerStatefulWidget {
  const _BilledCard({super.key, required this.group, required this.now});

  final BilledSubject group;
  final DateTime now;

  @override
  ConsumerState<_BilledCard> createState() => _BilledCardState();
}

class _BilledCardState extends ConsumerState<_BilledCard> {
  bool _busy = false;

  BilledSubject get group => widget.group;
  DateTime get now => widget.now;

  /// #4165 — the card's open invoices a declaration may name: of the
  /// business's currency, in no payment, at most one payment's worth.
  FinanceSelection get _declarable {
    var s = FinanceSelection.none;
    for (final i in group.invoices) {
      if (s.count < maxClaimedInvoices && s.accepts(i)) s = s.toggled(i);
    }
    return s;
  }

  /// #4557 — pays [selection] online for this card's subject, after its one
  /// confirmation, through the same payment flow as a member's own invoices;
  /// the business's payment service checks the access. The rows are read
  /// again whatever happened.
  Future<void> _pay(FinanceSelection selection) async {
    if (_busy) return;
    final commands = ref.read(financeSelectionCommandsProvider);
    final confirmed = await confirmFinanceSelection(context, selection, declare: false);
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final captured = await commands.capture(selection);
      if (captured == null) {
        if (mounted) {
          showFinanceHostUnavailable(context, group.workspaceName, retry: () => _pay(selection));
        }
        return;
      }
      try {
        if (!mounted) return;
        await MoneyOnlinePayment(this, ref).pay(
          selection.cents, '',
          invoiceIds: [for (final i in selection.standaloneInvoices) i.id],
          captured: captured,
          standalone: true,
        );
      } finally {
        captured.release();
      }
      await refreshMyFinances(ref);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Declares [selection] paid for this card's subject, after its one
  /// confirmation; a refusal is said in its own words.
  Future<void> _declare(FinanceSelection selection) async {
    if (_busy) return;
    final l10n = context.l10n;
    final commands = ref.read(financeSelectionCommandsProvider);
    // #5212 — the confirmation asks the day the person paid.
    final paidOn = await confirmFinanceDeclaration(context, selection);
    if (paidOn == null || !mounted) return;
    setState(() => _busy = true);
    ClaimRefusal? refused;
    bool? done;
    try {
      await runGuarded(
        context,
        domain: 'money',
        message: 'declare billed invoices failed',
        errorText: l10n.financesDeclareFailed,
        action: () async {
          try {
            done = await commands.declare(selection, paidOn: paidOn);
          } on ClaimRefused catch (r, st) {
            TraceLogger.instance.warn('money', 'billed claim refused: ${r.reason.code}', error: r, stackTrace: st);
            refused = r.reason;
          }
        },
      );
      await refreshMyFinances(ref);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    if (refused case final r?) {
      AppSnack.error(context, claimRefusalText(l10n, r));
    } else if (done == false) {
      AppSnack.error(context, l10n.financesDeclareFailed);
    } else if (done == true) {
      AppSnack.success(context, l10n.financesDeclaredSent(group.workspaceName));
    }
  }

  /// #4950 -- the debtor as the business names it; without a name, the
  /// business and the card's number among its cards, never a part of an id.
  String _title(AppLocalizations l10n) => group.billedAs.isEmpty
      ? l10n.billingAccessGroupTitle(group.workspaceName, '${group.position}')
      : l10n.billingAccessGroupNamed(group.billedAs, group.workspaceName);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final money = personalFormatOf(context);
    final declarable = _declarable;
    final dates = money.dates(DateShape.date);
    final open = group.openByCurrency;
    return Card(
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _title(l10n),
              style: theme.textTheme.titleSmall,
            ),
            Text(
              open.isEmpty
                  ? l10n.billingAccessGroupSettled
                  : l10n.billingAccessGroupOpen(
                      [
                        for (final e in open.entries)
                          money.moneyNamed(e.key).formatMinor(e.value),
                      ].join(' · '),
                    ),
              key: ValueKey(
                'billed-open-${group.networkId}-${group.subjectId}',
              ),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final i in group.invoices) ...[
              ListTile(
                key: ValueKey('billed-invoice-${i.id}'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(i.number),
                subtitle: Text(
                  i.state.owed && i.dueOn != null
                      ? financeDueText(l10n, i, dates.format(i.dueOn!), now)
                      : financePaymentStateText(l10n, i),
                ),
                trailing: Text(
                  money
                      .moneyNamed(i.currency)
                      .formatMinor(
                        i.state.owed ? i.remainingCents : i.totalCents,
                      ),
                ),
              ),
              // #5212 — the reference to quote, with its copy action.
              FinanceReferenceRow(i),
            ],
            if (!declarable.isEmpty)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton.icon(
                      key: ValueKey('billed-declare-${group.networkId}-${group.subjectId}'),
                      icon: const Icon(Icons.task_alt_outlined),
                      label: Text(l10n.billingAccessDeclare),
                      onPressed: _busy ? null : () => _declare(declarable),
                    ),
                    FilledButton(
                      key: ValueKey('billed-pay-${group.networkId}-${group.subjectId}'),
                      onPressed: _busy ? null : () => _pay(declarable),
                      child: Text(l10n.financesPayAmount(
                        money.moneyNamed(declarable.currency ?? '').formatMinor(declarable.cents),
                      )),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
