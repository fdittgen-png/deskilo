// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "The bill is right and paid" on a movement out: one press for the approval and the match, or why there is none.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/bank_bill_paid.dart';
import '../../application/bank_import_commands.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/purchase.dart';
import '../../providers/purchase_approval_provider.dart';
import '../../providers/purchase_providers.dart';
import '../own_decision_words.dart';
import 'bank_review_sending.dart';

/// The one press for the bill [purchaseId] on the movement [line]. A person who may not approve reads for whom the bill
/// waits; a bill over another amount says by how much. Nothing is shown while the bill is read: the ways beside it stand.
class BankBillPaidPress extends ConsumerStatefulWidget {
  const BankBillPaidPress({
    required this.workspaceId,
    required this.purchaseId,
    required this.line,
    required this.commands,
    required this.page,
    this.entered,
    super.key,
  });

  final String workspaceId;
  final String purchaseId;
  final StoredBankLine line;
  final BankImportCommands commands;
  final BankReviewPage page;

  /// The bill as the person typed it, when they pressed the button in its form: the steps start by themselves here, once.
  final BillAsSeen? entered;

  @override
  ConsumerState<BankBillPaidPress> createState() => _BankBillPaidPressState();
}

class _BankBillPaidPressState extends ConsumerState<BankBillPaidPress> with BankReviewSending<BankBillPaidPress> {
  ({String workspaceId, String purchaseId}) get _key => (workspaceId: widget.workspaceId, purchaseId: widget.purchaseId);

  /// The steps, kept with their request ids for as long as the review is open.
  late final _steps = BankBillPaid(
    workspaceId: widget.workspaceId,
    purchaseId: widget.purchaseId,
    purchases: ref.read(purchaseCommandProvider),
    decisions: ref.read(purchaseDecisionReadsProvider),
    bank: widget.commands,
    readBill: () => ref.refresh(purchaseDetailProvider(_key).future),
    readLine: () async => (await page.readAgain()).items.where((i) => i.line.id == widget.line.id).firstOrNull?.line,
  );

  /// The bill the person said is right; kept over a retry, and null until they press or once it was changed meanwhile.
  late BillAsSeen? _seen = widget.entered;

  @override
  BankReviewPage get page => widget.page;

  @override
  void initState() {
    super.initState();
    if (widget.entered != null) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? unawaited(send()) : null);
  }

  /// Sends the steps for [shown], the bill beside the button. A retry stays with the bill of the first press.
  Future<void> _press(PurchaseDetail? shown) async {
    if (shown != null) _seen ??= BillAsSeen.read(shown);
    await send();
  }

  @override
  Future<BankLineStatus?> book() async {
    final seen = _seen;
    if (seen == null) return null;
    final saves = SavedTables(ref, const ['purchase_documents']);
    try {
      final status = await _steps.run(seen, line: widget.line, ownCurrency: appFormatOf(context).currencyCode);
      // the next press is about the bill as the page shows it then
      if (_steps.stop == BillPaidStop.changed) _seen = null;
      return status;
    } finally {
      // the pages of the bill show what was done, also when the match is still missing
      unawaited(saves.readAgain());
    }
  }

  @override
  Future<BankLineStatus?> bookedStatus() => _steps.matchedStatus();

  @override
  String bookedText({required bool waits}) => context.l10n.bankReviewSettles(_name);

  /// Says where the bill stands before anything else: approved without the match, waiting, or over another amount.
  @override
  void failed(String words) => super.failed(switch (_steps.stop) {
    BillPaidStop.waits => _waitsFor(_steps.waits),
    BillPaidStop.held => context.l10n.purchasesApprovedHeld,
    BillPaidStop.otherAmount => _difference(_bill) ?? words,
    BillPaidStop.otherCurrency => context.l10n.bankBillOtherCurrency,
    BillPaidStop.changed => context.l10n.bankBillChanged,
    null => _steps.approved ? context.l10n.bankBillApprovedNotMatched(words) : words,
  });

  /// The bill as last read; null while it was not.
  PurchaseDetail? get _bill =>
      ref.read(purchaseDetailProvider(_key)).shownRead(keep: ref.read(keepsShownPeopleProvider)).value;

  /// How the bill is called: its number, else its supplier.
  String get _name {
    final number = _bill?.summary.reference ?? '';
    return number.isEmpty ? _bill?.supplierName ?? '' : number;
  }

  /// What the person says is right: the supplier, the number, the date and the total of [bill].
  String _facts(PurchaseDetail bill) {
    final format = appFormatOf(context);
    final (currency, date) = (bill.summary.currency, bill.summary.originalDate);
    return [
      ?bill.supplierName,
      if (bill.summary.reference.isNotEmpty) bill.summary.reference,
      if (date != null) format.dates(DateShape.date).format(date),
      format.moneyIn(currency.isEmpty ? format.currencyCode : currency).formatMinor(bill.summary.grossCents),
    ].join(' · ');
  }

  String _amount(int cents) => appFormatOf(context).moneyIn(widget.line.currency).formatMinor(cents);

  /// For whom the bill waits, named as the page of approvals names them.
  String _waitsFor(DecisionWaits waits) {
    final who = decisionPeople(context.l10n, waits, filming: ref.read(recordingPrivacyProvider));
    return who.isEmpty ? context.l10n.decideNobody : context.l10n.bankBillWaitsFor(who);
  }

  /// By how much [bill] differs from what is left of the movement; null when it does not.
  String? _difference(PurchaseDetail? bill) => switch ((bill?.summary.grossCents ?? 0) - widget.line.leftCents) {
    > 0 && final more => context.l10n.bankBillHigher(_amount(more)),
    < 0 && final less => context.l10n.bankBillLower(_amount(-less)),
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final bill = ref.watch(purchaseDetailProvider(_key)).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value;
    final sends = sending != BankSending.no;
    final started = sends || problem != null;
    // a bill that was changed is judged anew, as before the first press
    final changed = _steps.stop == BillPaidStop.changed;
    final (:says, :may) = started && (sends || !changed) ? (says: null, may: sends || _steps.stop == null) : _before(bill);
    if (says == null && !may && !started) return const SizedBox.shrink();
    final amount = _amount(widget.line.leftCents);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (says != null) Text(says, key: const ValueKey('bank-bill-paid-why')),
        ...sendingNotes(),
        if (bill != null && (may || changed)) Text(_facts(bill), key: const ValueKey('bank-bill-paid-facts')),
        if (may)
          sendingButton(
            key: 'bank-bill-paid',
            label: _steps.approved ? context.l10n.bankBillMatchNow(amount) : context.l10n.bankBillRightAndPaid(amount),
            retry: _steps.approved
                ? context.l10n.bankBillMatchNow(amount)
                : (changed ? context.l10n.bankBillRightAndPaid(amount) : null),
            act: () => _press(bill),
          ),
        const FormGap.small(),
      ],
    );
  }

  /// What stands here before the first press: whether the person may press, or what the movement waits for. A bill that is
  /// approved already is matched in the list below, and one without a date is completed on its page.
  ({String? says, bool may}) _before(PurchaseDetail? bill) {
    const nothing = (says: null, may: false);
    if (bill == null) return nothing;
    // a bill that names no currency is in the business's own
    final currency = bill.summary.currency;
    if ((currency.isEmpty ? appFormatOf(context).currencyCode : currency) != widget.line.currency) return nothing;
    final other = _difference(bill);
    switch (bill.summary.state) {
      case PurchaseState.draft when other == null:
        final may = bill.summary.originalDate != null && ref.watch(purchaseApprovalAccessProvider(widget.workspaceId));
        return (says: null, may: may);
      case PurchaseState.pending when other == null:
        final now = ref.watch(purchaseDecisionProvider(_key)).value;
        if (now == null) return nothing;
        return now.canApprove ? (says: null, may: true) : (says: _waitsFor(now.waits), may: false);
      case PurchaseState.draft || PurchaseState.pending:
        return (says: other, may: false);
      default:
        return nothing;
    }
  }
}
