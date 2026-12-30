// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/purchase.dart';
import '../../domain/purchase_status.dart';
import '../../domain/to_pay.dart';
import '../../providers/money_providers.dart';
import '../../providers/purchase_providers.dart';
import '../../providers/supplier_balance_provider.dart';
import '../own_decision_words.dart';
import 'purchase_bill_state.dart';
import 'purchase_labels.dart';
import 'purchase_offset_dialog.dart';
import 'purchase_payment_dialogs.dart';

/// Where a claim stands, in words the person can act on: a supplier's as the
/// state of its bill, a member's as "Open · 50.00 remaining", "Applied to
/// invoice N" or "Paid".
String claimStatusLabel(
  AppLocalizations l10n,
  PurchaseObligation o,
  AppFormat format,
) {
  if (o.state == ObligationState.cancelled) return l10n.purchasesClaimCancelled;
  if (o.creditorKind == CreditorKind.supplier) {
    return billStateText(l10n, format, owedStateOf([o]), currency: o.currency);
  }
  if (o.state == ObligationState.held) return l10n.purchasesClaimHeld;
  final invoice = o.appliedInvoice;
  if (invoice != null && o.remainingCents == 0) {
    return l10n.purchasesClaimApplied(invoice.number);
  }
  if (o.remainingCents == 0) return l10n.billStatePaid;
  return l10n.purchasesClaimOpen(
    format.moneyIn(o.currency).formatMinor(o.remainingCents),
  );
}

/// Whether the next step on [o] waits for another person because it is a decision on the reader's own.
bool payableWaits(PurchaseObligation o) => (o.payable || o.releasable) && !o.stepAllowed;

/// Who would take the next step on [o] on the live side, when the reader may only because this is the test side; null
/// when there is no step or another reason allows it.
String? payableLiveText(AppLocalizations l10n, PurchaseObligation o, {bool filming = false}) =>
    o.payable || o.releasable
    ? liveDecisionText(l10n, o.own?.rule, o.own?.live ?? noDecisionWaits, filming: filming)
    : null;

/// The To-pay page: what the space still owes for approved purchases, one group per kind of creditor with its total, and
/// what is paid under a heading of its own that is closed at first. A row opens the document behind it, where a payment
/// can be taken back; the bill then stands among the open ones again.
class PurchasePayablesView extends StatelessWidget {
  const PurchasePayablesView({
    required this.workspaceId,
    required this.onOpen,
    this.canPay = false,
    this.canOffset = false,
    this.supplierId,
    super.key,
  });

  final String workspaceId;
  final void Function(String purchaseId) onOpen;

  /// The signed-in person holds recordOutgoingPayments; the server decides
  /// again on every write.
  final bool canPay;

  /// The signed-in person may also settle an invoice (issueInvoices).
  final bool canOffset;

  /// The only supplier shown, on the page of a supplier; null shows members and suppliers.
  final String? supplierId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    Widget list(ToPayList list, CreditorKind? kind) => _ToPayRows(
      // another list starts at its first page again
      key: ValueKey((workspaceId, supplierId, list, kind)),
      workspaceId: workspaceId,
      question: (list: list, kind: kind, supplierId: supplierId),
      canPay: canPay,
      canOffset: canOffset,
      onOpen: onOpen,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // the sentence speaks of members too: it stands where both are shown
        if (supplierId == null) ...[
          Text(
            l10n.purchasesToPayIntro,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(l10n.purchasesOwedMembers, style: theme.textTheme.titleSmall),
          list(ToPayList.open, CreditorKind.member),
          const SizedBox(height: AppSpacing.md),
        ],
        Text(l10n.purchasesOwedSuppliers, style: theme.textTheme.titleSmall),
        list(ToPayList.open, CreditorKind.supplier),
        const SizedBox(height: AppSpacing.md),
        // its rows are built, and so read, only while it is open
        ExpansionTile(
          key: const ValueKey('payables-paid'),
          tilePadding: EdgeInsets.zero,
          title: Text(l10n.toPayPaidHeading, style: theme.textTheme.titleSmall),
          children: [list(ToPayList.paid, supplierId == null ? null : CreditorKind.supplier)],
        ),
      ],
    );
  }
}

/// One of the lists of the To-pay page: the total of the open ones, the rows read so far, and the button that reads on.
class _ToPayRows extends ConsumerStatefulWidget {
  const _ToPayRows({
    required this.workspaceId,
    required this.question,
    required this.canPay,
    required this.canOffset,
    required this.onOpen,
    super.key,
  });

  final String workspaceId;
  final ToPayQuestion question;
  final bool canPay;
  final bool canOffset;
  final void Function(String purchaseId) onOpen;

  @override
  ConsumerState<_ToPayRows> createState() => _ToPayRowsState();
}

/// Holds how many pages the person asked for.
class _ToPayRowsState extends ConsumerState<_ToPayRows> {
  var _pages = 1;

  bool get _paid => widget.question.list == ToPayList.paid;

  /// The word that tells the keys of this list from those of the others.
  String get _name => _paid ? 'paid' : (widget.question.kind?.wire ?? 'all');

  /// Opens [dialog] for a claim, then reads again what a payment changes, saved or not: a lost answer may have landed.
  /// Says [saved] when it was.
  Future<void> _settle(Future<bool?> Function() dialog, String saved, {bool invoices = false}) async {
    final done = await dialog();
    if (!mounted) return;
    ref
      ..invalidate(payablesProvider(widget.workspaceId))
      ..invalidate(supplierBalancesProvider(widget.workspaceId))
      ..invalidate(toPayProvider);
    if (done != true) return;
    if (invoices) ref.invalidate(invoiceMatchesProvider);
    AppSnack.success(context, saved);
  }

  /// What is owed in all in one currency, also on pages not read yet; an amount nobody could read makes it unknown.
  Widget _total(ToPayTotal total) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(total.currency);
    return Text(
      switch ((total.remainingCents, total.heldCents ?? 0)) {
        (null, _) => l10n.toPayTotalUnknown(total.currency),
        (final left?, 0) => l10n.toPayTotal(money.formatMinor(left)),
        (final left?, final held) => l10n.toPayTotalHeld(money.formatMinor(left), money.formatMinor(held)),
      },
      key: ValueKey('payables-total-$_name-${total.currency}'),
      style: Theme.of(context).textTheme.bodyMedium,
    );
  }

  /// Where the claim [o] stands; on the paid list with the day of payment, where the words do not name it.
  String _standing(PurchaseObligation o, DateTime? paidOn) {
    final format = appFormatOf(context);
    final words = claimStatusLabel(context.l10n, o, format);
    if (paidOn == null) return words;
    final day = format.dates(DateShape.date).format(paidOn);
    if (words == context.l10n.billStatePaid) return context.l10n.billStatePaidOn(day);
    return words.contains(day) ? words : '$words · $day';
  }

  /// What is left of the claim [o], with the whole amount below it when a part is paid; the whole amount once all is.
  Widget _amount(PurchaseObligation o) {
    final money = appFormatOf(context).moneyIn(o.currency);
    if (_paid || o.remainingCents == o.amountCents) return Text(money.formatMinor(o.amountCents));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(money.formatMinor(o.remainingCents)),
        Text(context.l10n.toPayOfWhole(money.formatMinor(o.amountCents)), style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }

  /// One purchase: whom it is owed to, where it stands, its amount and the steps the reader may take.
  Widget _row(PayableRow r) {
    final l10n = context.l10n;
    final o = r.obligation;
    final filming = ref.watch(recordingPrivacyProvider);
    final name = o.creditorName ?? ref.watch(memberLabelsProvider)[o.creditorId] ?? l10n.seatDayMine;
    return ListTile(
      key: ValueKey('payable-${o.id}'),
      contentPadding: EdgeInsets.zero,
      title: Text(_paid ? l10n.toPayPaidTo(name) : l10n.purchasesClaimOwedTo(name)),
      subtitle: Text(
        [
          purchaseKindLabel(l10n, r.purchase.kind),
          if (r.purchase.category.isNotEmpty) r.purchase.category,
          _standing(o, r.paidOn),
          if (payableWaits(o)) decisionWaitingText(l10n, o.own!.waits, filming: filming),
          ?payableLiveText(l10n, o, filming: filming),
        ].join(' · '),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _amount(o),
          if (widget.canPay && o.payable && o.stepAllowed)
            IconButton(
              key: ValueKey('payable-pay-${o.id}'),
              tooltip: ownActionLabel(l10n, l10n.purchasesPayAction, o.own?.rule),
              icon: const Icon(Icons.payments_outlined),
              onPressed: () => _settle(() => showReimbursementDialog(context, widget.workspaceId, o), l10n.purchasesPaySaved),
            ),
          if (widget.canPay && widget.canOffset && o.payable && o.offsetAllowed && o.creditorKind == CreditorKind.member)
            IconButton(
              key: ValueKey('payable-offset-${o.id}'),
              tooltip: ownActionLabel(l10n, l10n.purchasesOffsetAction, o.own?.offsetRule),
              icon: const Icon(Icons.swap_horiz),
              onPressed: () =>
                  _settle(() => showOffsetDialog(context, widget.workspaceId, o), l10n.purchasesOffsetSaved, invoices: true),
            ),
        ],
      ),
      onTap: () => widget.onOpen(r.purchase.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final keep = ref.watch(keepsShownPeopleProvider);
    AsyncValue<ToPayPage> read(int pages) => ref
        .watch(toPayProvider((workspaceId: widget.workspaceId, question: widget.question, pages: pages)))
        .shownRead(keep: keep);
    final asked = read(_pages);
    // while one page more is read, or when that failed, the rows before it stay
    final page = asked.value ?? (_pages > 1 ? read(_pages - 1).value : null);
    final failure = switch (asked.error) {
      final error? => ReadFailureBanner(
        error: error,
        retryKey: ValueKey('payables-retry-$_name'),
        onRetry: () => ref.invalidate(toPayProvider),
      ),
      null => null,
    };
    // A failed read is said, never shown as nothing owed.
    if (page == null) return failure ?? const SizedBox(height: AppSpacing.xl, child: LoadingView());
    final all = page.totals.fold<int>(0, (sum, t) => sum + t.count);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final t in page.totals) _total(t),
        if (page.rows.isEmpty)
          Text(_paid ? l10n.toPayPaidEmpty : l10n.purchasesOwedEmpty, key: ValueKey('payables-empty-$_name')),
        for (final r in page.rows) _row(r),
        ?failure,
        if (page.next != null) ...[
          if (all > page.rows.length)
            Text(l10n.toPayShown(page.rows.length, all), key: ValueKey('payables-shown-$_name')),
          TextButton(
            key: ValueKey('payables-more-$_name'),
            onPressed: asked.isLoading || failure != null ? null : () => setState(() => _pages++),
            child: Text(l10n.suppliersLoadMore),
          ),
        ],
      ],
    );
  }
}
