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
import 'package:schedule_board/schedule_board.dart' show WordsAndButton;

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/me_kit/me_columns.dart';
import '../../../../core/ui/me_kit/me_entry.dart';
import '../../../../core/ui/me_kit/me_face.dart';
import '../../../../core/ui/me_kit/me_says.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../../core/ui/private_value.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/finance_overview.dart';
import '../../domain/finance_selection.dart';
import '../../domain/payment_claims.dart';
import '../../providers/finance_overview_provider.dart';
import '../../providers/finance_selection_provider.dart';
import '../claim_refusal_text.dart';
import '../finance_host_unavailable.dart';
import '../screens/money_online_payment.dart';
import 'finance_document_views.dart'
    show FinanceAmount, financeDueText, financePaymentStateText;
import 'finance_reference_row.dart';
import 'finance_selection_confirm.dart';

class BilledSection extends StatelessWidget {
  const BilledSection({super.key, required this.groups, required this.nowOf, required this.roomy});

  final List<BilledSubject> groups;
  /// The present moment of a business: the date chosen for a test business, else real time.
  final DateTime Function(String businessId) nowOf;

  /// Whether the window is not read over a shoulder: amounts are then in plain sight.
  final bool roomy;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      key: const ValueKey('billed-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: MeSpace.s4),
        MeHeading(
          l10n.billingAccessSectionTitle,
          end: HelpDot(l10n.billingAccessSectionTitle, anchor: MoneyHelpAnchor.moneyBilledToYou),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4),
          child: MeReadingColumn(
            child: DefaultTextStyle.merge(
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: MeTokens.of(context).secondaryText),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: MeSpace.s1,
                children: [Text(l10n.billingAccessSectionNote), Text(l10n.billingAccessPaymentSoon)],
              ),
            ),
          ),
        ),
        for (final g in groups)
          _BilledCard(key: ValueKey('billed-${g.networkId}-${g.subjectId}'), group: g, now: nowOf(g.networkId), roomy: roomy),
      ],
    );
  }
}

class _BilledCard extends ConsumerStatefulWidget {
  const _BilledCard({super.key, required this.group, required this.now, required this.roomy});

  final BilledSubject group;
  final DateTime now;
  final bool roomy;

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
    final l10n = context.l10n, t = MeTokens.of(context), money = personalFormatOf(context);
    final declarable = _declarable, dates = money.dates(DateShape.date), hue = t.sourceHueOf(group.networkId);
    final id = '${group.networkId}-${group.subjectId}', hides = !widget.roomy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeHeading(_title(l10n), hue: hue),
        for (final i in group.invoices)
          MeEntry(
            key: ValueKey('billed-invoice-${i.id}'),
            title: i.number,
            hue: hue,
            face: MeFace.sign(i.isCreditNote ? Icons.undo_rounded : Icons.receipt_long_outlined, hue: hue),
            corner: FinanceAmount(
              i.shownCents,
              currency: i.currency,
              id: i.id,
              hides: hides,
            ),
            lines: [
              Text(
                // a credit note says where it stands, not a day to pay by
                i.isOpen && !i.isCreditNote && i.dueOn != null
                    ? financeDueText(l10n, i, dates.format(i.dueOn!), now)
                    : financePaymentStateText(l10n, i) ?? l10n.financesTypeCreditNote,
                style: i.overdueAt(now) ? TextStyle(color: t.states.danger).meSelected : null,
              ),
              // #5212 — the reference to quote, with its copy action.
              FinanceReferenceRow(i),
            ],
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4, vertical: MeSpace.s1),
          child: WordsAndButton(
            words: Padding(
              key: ValueKey('billed-open-$id'),
              padding: const EdgeInsets.symmetric(vertical: MeSpace.s2),
              child: _open(context, id, hides: hides),
            ),
            button: declarable.isEmpty
                ? null
                : Wrap(
                    spacing: MeSpace.s2,
                    runSpacing: MeSpace.s2,
                    children: [
                      TextButton(
                        key: ValueKey('billed-declare-$id'),
                        onPressed: _busy ? null : () => _declare(declarable),
                        child: Text(l10n.billingAccessDeclare),
                      ),
                      FilledButton.tonal(
                        key: ValueKey('billed-pay-$id'),
                        onPressed: _busy ? null : () => _pay(declarable),
                        child: Text(
                          hides
                              ? l10n.meNeedsVerbPay
                              : l10n.financesPayAmount(
                                  money.moneyNamed(declarable.currency ?? '').formatMinor(declarable.cents),
                                ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  /// What stays open with this subject, per currency; on a phone it waits until it is asked for, as its documents do.
  Widget _open(BuildContext context, String id, {required bool hides}) {
    final l10n = context.l10n, money = personalFormatOf(context), open = group.openByCurrency;
    final quiet = Theme.of(context).textTheme.bodySmall?.copyWith(color: MeTokens.of(context).secondaryText);
    if (open.isEmpty) return Text(l10n.billingAccessGroupSettled, style: quiet);
    final said = Text(
      l10n.billingAccessGroupOpen(
        [for (final e in open.entries) money.moneyNamed(e.key).formatMinor(e.value)].join(' · '),
      ),
      style: quiet,
    );
    return hides
        ? PrivateValue(
            revealKey: ValueKey('billed-open-show-$id'),
            maskedText: l10n.billingAccessGroupOpen(open.keys.map(l10n.financesAmountMasked).join(' · ')),
            hiddenLabel: l10n.financesAmountHidden,
            showLabel: l10n.financesShowAmount,
            hideLabel: l10n.financesHideAmount,
            inLine: true,
            child: said,
          )
        : said;
  }
}
