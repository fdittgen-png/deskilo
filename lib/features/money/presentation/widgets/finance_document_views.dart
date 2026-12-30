// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2557 C4 — one document of mine as an entry of Me: its number and its amount, the business it comes from and when it is
// due, then what it is and where it stands. Document state and payment state are separate facts: an issued invoice can be
// unpaid, a credit note can be refunded. A tap opens it in its business; what can be paid has a box to select it by and,
// where there is room, its Pay. Export writes that one document's line to a CSV file — never a payment and never a delivery
// confirmation. C5: on a phone its amount waits (the currency stays) until its reveal action shows it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/time/business_day.dart';
import '../../../../core/ui/me_kit/me_business_date.dart';
import '../../../../core/ui/me_kit/me_entry.dart';
import '../../../../core/ui/me_kit/me_face.dart';
import '../../../../core/ui/me_kit/me_menu.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../../core/ui/private_value.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/finance_overview.dart';
import '../../domain/finance_selection.dart';
import '../../providers/finance_selection_provider.dart';
import '../../providers/invoice_group_providers.dart';
import 'dev_label.dart';
import 'finance_claim_state.dart';
import 'finance_reference_row.dart';
import 'invoice_group_sheet.dart';

/// The payment state, as the server derived it. A credit note is never an unpaid debt of mine: it is a credit not used yet
/// while something is to be paid back, whatever was paid back already, and else it was taken off its invoice. Null where the
/// host does not say what is to be paid back: then no word is said about it.
String? financePaymentStateText(AppLocalizations l10n, FinanceInvoice invoice) =>
    switch (invoice.state) {
      FinanceState.awaitingValidation when invoice.isOpen => l10n.financesAwaitingValidation,
      _ when invoice.isCreditNote && invoice.isOpen => invoice.openCents == null ? null : l10n.financesStateCreditOpen,
      final state when invoice.isCreditNote && state.owed => l10n.invoicingStatusTakenOff,
      FinanceState.open => l10n.financesStateUnpaid,
      FinanceState.awaitingValidation => l10n.financesAwaitingValidation,
      FinanceState.partiallyPaid => l10n.financesPartlyPaid,
      FinanceState.paid => l10n.financesStatePaid,
      FinanceState.refunded => l10n.refStatusRefunded,
      FinanceState.closed => l10n.financesStateClosed,
    };

/// What the page does when one of its documents asks for it.
typedef FinanceActs = ({
  ValueChanged<FinanceInvoice> open,
  ValueChanged<FinanceInvoice> export,
  ValueChanged<FinanceSelection> pay,
  ValueChanged<FinanceSelection> declare,

  /// Whether a payment is on its way: no other is started meanwhile.
  bool busy,
});

/// The day something happened, for the time column of an entry under the heading of its month: its number, its weekday.
({String from, String to}) financeDayOf(AppFormat format, DateTime at) {
  final day = format.wall(at);
  return (from: format.dates(DateShape.day).format(day), to: format.dates(DateShape.weekday).format(day));
}

/// The amount of an entry. On a phone, which is read where others can see it, it waits until it is asked for, with its
/// currency in sight.
class FinanceAmount extends StatelessWidget {
  const FinanceAmount(this.cents, {super.key, required this.currency, required this.id, required this.hides});

  final int cents;
  final String currency;

  /// What the key of its reveal ends with.
  final String id;
  final bool hides;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final amount = Text(
      personalFormatOf(context).moneyNamed(currency).formatMinor(cents),
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(color: MeTokens.of(context).text, fontFeatures: const [FontFeature.tabularFigures()])
          .meSelected,
    );
    return hides
        ? PrivateValue(
            revealKey: ValueKey('finances-amount-$id'),
            maskedText: l10n.financesAmountMasked(currency),
            hiddenLabel: l10n.financesAmountHidden,
            showLabel: l10n.financesShowAmount,
            hideLabel: l10n.financesHideAmount,
            inLine: true,
            child: amount,
          )
        : amount;
  }
}

/// The colour of a business of mine; a development space's documents wear that of test data, never one of a business.
Color financeHueOf(BuildContext context, String workspaceId, {required bool isTest}) => isTest
    ? AppEnvironmentColors.developmentOf(Theme.of(context).brightness)
    : MeTokens.of(context).sourceHueOf(workspaceId);

class FinanceDocumentEntry extends ConsumerWidget {
  const FinanceDocumentEntry({
    super.key,
    required this.invoice,
    required this.now,
    required this.acts,
    required this.roomy,
    this.isTest = false,
    this.dated = false,
  });

  final FinanceInvoice invoice;
  final DateTime now;
  final FinanceActs acts;

  /// Whether the window has room for what a phone keeps in the menu, and is not read over a shoulder.
  final bool roomy;

  /// A development space's document: labelled DEV.
  final bool isTest;

  /// Whether it stands under its month, with its day before it.
  final bool dated;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, hue = financeHueOf(context, invoice.workspaceId, isTest: isTest);
    final selection = ref.watch(financeSelectionControllerProvider);
    final selectable = FinanceSelection.selectable(invoice), held = selectable && selection.holds(invoice);
    final day = dated ? financeDayOf(personalFormatOf(context), invoice.issuedAt) : null;
    final waits = invoice.inPayment || invoice.paymentReceived || (invoice.state.owed && !invoice.toPay && !invoice.isCreditNote);
    return KeyedSubtree(
      key: ValueKey('finances-invoice-${invoice.id}'),
      child: MeEntry(
        key: ValueKey('finances-open-${invoice.id}'),
        title: invoice.number,
        hue: hue,
        standing: waits ? MeStanding.waiting : MeStanding.settled,
        open: held,
        from: day?.from,
        to: day?.to,
        face: day != null
            ? null
            : SizedBox.square(
                dimension: MeLayout.minTarget,
                child: selectable
                    ? _tick(ref, held: held, joins: held || selection.accepts(invoice), l10n: l10n)
                    : Center(child: MeFace.sign(_sign(waits), hue: hue)),
              ),
        corner: FinanceAmount(
          invoice.shownCents,
          currency: invoice.currency,
          id: invoice.id,
          hides: !roomy,
        ),
        lines: [
          _whereAndWhen(context, ref),
          _whatItIs(context),
          FinanceClaimState(invoice),
          FinanceReferenceRow(invoice),
        ],
        button: _acts(context, ref, selectable: selectable),
        onTap: invoice.target == null ? null : () => acts.open(invoice),
      ),
    );
  }

  /// What it is and where it stands. Under its month its day takes the place of its face: a credit note then has its sign
  /// before these words.
  Widget _whatItIs(BuildContext context) {
    final l10n = context.l10n;
    final words = Text(
      [
        if (invoice.isCreditNote) l10n.financesTypeCreditNote else l10n.invoicePdfTitle,
        ?financePaymentStateText(l10n, invoice),
        if (invoice.reminderCount > 0 && invoice.isOpen) l10n.financesRemindedTimes(invoice.reminderCount),
      ].join(' · '),
    );
    if (!dated || !invoice.isCreditNote) return words;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: MeSpace.s1,
      children: [
        Icon(_sign(false), size: MeSpace.s4, color: MeTokens.of(context).secondaryText),
        Flexible(child: words),
      ],
    );
  }

  /// The box that puts the invoice into the selection. One of another business or currency than the selection cannot join
  /// it: a tap says so, and does not open the invoice.
  Widget _tick(WidgetRef ref, {required bool held, required bool joins, required AppLocalizations l10n}) {
    final box = Checkbox(
      key: ValueKey('finances-select-${invoice.id}'),
      semanticLabel: l10n.financesSelectInvoice(invoice.number),
      value: held,
      onChanged: joins ? (_) => ref.read(financeSelectionControllerProvider.notifier).toggle(invoice) : null,
    );
    if (joins) return box;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      // recorder-key-exempt: nothing happens here, the tap is only kept from the entry around it
      onTap: () {},
      child: Tooltip(message: l10n.financesSelectionHint, triggerMode: TooltipTriggerMode.tap, child: box),
    );
  }

  IconData _sign(bool waits) => invoice.isCreditNote
      ? Icons.undo_rounded
      : waits
      ? MeStanding.waiting.sign!
      : Icons.receipt_long_outlined;

  /// Its business, then when it is due, or how late it is, while it is open; the day it was issued where it has no other.
  Widget _whereAndWhen(BuildContext context, WidgetRef ref) {
    final states = MeTokens.of(context).states, format = personalFormatOf(context);
    final date = format.dates(DateShape.date), due = invoice.dueOn;
    final when = invoice.isOpen && due != null
        ? TextSpan(
            text: financeDueText(context.l10n, invoice, date.format(due), now),
            style: invoice.overdueAt(now)
                ? TextStyle(color: states.danger).meSelected
                : invoice.dueTodayAt(now)
                ? TextStyle(color: states.warning).meSelected
                : null,
          )
        : dated
        ? null
        : TextSpan(text: context.l10n.financesIssuedOn(date.format(format.wall(invoice.issuedAt))));
    if (isTest) {
      return Wrap(
        spacing: MeSpace.s2,
        children: [
          DevLabel(name: invoice.workspaceName, small: true),
          if (when != null) Text.rich(when),
          if (businessDateWords(ref, context.l10n, format, invoice.workspaceId) case final there?) Text(there),
        ],
      );
    }
    return Text.rich(
      TextSpan(
        text: invoice.workspaceName,
        children: [
          if (when != null) ...[const TextSpan(text: ' · '), when],
        ],
      ),
    );
  }

  /// Pay, and behind the three dots what is asked for less often; on a phone all of it.
  Widget? _acts(BuildContext context, WidgetRef ref, {required bool selectable}) {
    final l10n = context.l10n, id = invoice.id, alone = FinanceSelection([invoice]);
    final groupRef = ref.watch(invoiceRefResolverProvider)(invoice);
    final menu = [
      if (selectable) ...[
        if (!roomy)
          MeMenuEntry<VoidCallback>(
            key: ValueKey('finances-pay-$id'),
            value: () => acts.pay(alone),
            icon: Icons.payments_outlined,
            enabled: !acts.busy,
            child: Text(l10n.meNeedsVerbPay),
          ),
        MeMenuEntry<VoidCallback>(
          key: ValueKey('finances-declare-$id'),
          value: () => acts.declare(alone),
          icon: Icons.check_circle_outline,
          enabled: !acts.busy,
          child: Text(l10n.financesIHavePaid),
        ),
      ],
      // #3556 — files the document in my own groups, where its installation can be told
      if (groupRef != null)
        MeMenuEntry<VoidCallback>(
          key: ValueKey('finances-group-$id'),
          value: () => showInvoiceGroupSheet(context, invoice, groupRef),
          icon: Icons.folder_outlined,
          startsGroup: selectable,
          child: Text(l10n.financesGroupAdd),
        ),
      if (invoice.target != null)
        MeMenuEntry<VoidCallback>(
          key: ValueKey('finances-export-$id'),
          value: () => acts.export(invoice),
          icon: Icons.download_outlined,
          startsGroup: selectable && groupRef == null,
          child: Text(l10n.financesExportDocument),
        ),
    ];
    if (menu.isEmpty) return null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (roomy && selectable)
          FilledButton.tonal(
            key: ValueKey('finances-pay-$id'),
            onPressed: acts.busy ? null : () => acts.pay(alone),
            child: Text(l10n.meNeedsVerbPay),
          ),
        MeMenuButton<VoidCallback>(
          key: ValueKey('finances-more-$id'),
          tooltip: MaterialLocalizations.of(context).moreButtonTooltip,
          icon: Icons.more_horiz_rounded,
          entries: menu,
          onSelected: (act) => act(),
        ),
      ],
    );
  }
}

/// #3659 — the due line on the issuing business's day: late, due, or its
/// calendar unknown; the business's zone named when it is not the device's.
String financeDueText(
  AppLocalizations l10n,
  FinanceInvoice invoice,
  String date,
  DateTime now,
) {
  final text = invoice.dueDayUnknownAt(now)
      ? l10n.financesDueCalendarUnknown(date)
      : invoice.overdueAt(now)
      ? l10n.financesOverdueSince(date)
      : invoice.dueTodayAt(now)
      ? l10n.invoicingStatusDueToday
      : l10n.financesDueOn(date);
  final zone = zoneToNameAt(now, invoice.timezone);
  return zone == null ? text : l10n.financesDueInZone(text, zone);
}
