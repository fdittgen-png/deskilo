// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/backend/sent_requests.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/progress_mark.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/bank_bill_paid.dart';
import '../../application/linked_invoice_take_over.dart';
import '../../application/purchase_order_commands.dart';
import '../../application/saved_bill.dart';
import '../../domain/bank/bank_records.dart' show BankBillProposal;
import '../../domain/purchase.dart';
import '../../domain/purchase_order.dart';
import '../../domain/recurring_cost.dart';
import '../../providers/credit_providers.dart';
import '../../providers/money_providers.dart';
import '../../providers/purchase_providers.dart';
import '../../providers/supplier_providers.dart';
import 'linked_invoice_notes.dart';
import 'linked_invoice_parts.dart';
import 'linked_invoice_words.dart';
import 'purchase_bill_category_field.dart';
import 'purchase_bill_days.dart';
import 'purchase_bill_entry.dart';
import 'purchase_bill_line_fields.dart';
import 'purchase_bill_order_field.dart';
import 'purchase_bill_paid_action.dart';
import 'purchase_bill_period.dart';
import 'purchase_bill_problems.dart';
import 'purchase_bill_supplier_field.dart';
import 'purchase_bill_totals.dart';
import 'purchase_exchange_rate.dart';
import 'purchase_labels.dart';
import 'purchase_line_match_section.dart';
import 'recurring_cost_form.dart';
import 'supplier_order_defaults.dart';

/// Captures a supplier bill as a draft and saves it. True once the server
/// has it; a refusal keeps the dialog and every entry, and a retry of the
/// same entries sends the same request id, so it never saves twice.
/// #5201 -- [proposal]: a bank debit's amount, day, text, supplier and line; never a reference or a tax.
/// [order]: the purchase order the bill charges, chosen with its supplier from the start.
/// [saved]: a draft to be changed and saved over its revision; true also once it was found to be sent or decided meanwhile, so
/// that its page is read again.
/// [onRightAndPaid]: offers "The bill is right and paid" too, and is told the bill saved by that press.
Future<bool?> showPurchaseBillDialog(
  BuildContext context,
  String workspaceId, {
  BankBillProposal? proposal,
  PurchaseOrder? order,
  SavedBill? saved,
  ValueChanged<BillAsSeen>? onRightAndPaid,
}) =>
    showTask<bool>(
      context,
      size: TaskSize.wide,
      builder: (_) => _BillDialog(workspaceId: workspaceId, proposal: proposal, order: order, saved: saved, onRightAndPaid: onRightAndPaid),
    );

/// The same page filled from an invoice a linked business sent; its save takes the invoice over, and [delivered] then says the draft.
Future<bool?> showDeliveredBillDialog(BuildContext context, LinkedInvoiceTakeOver delivered) => showTask<bool>(
  context,
  size: TaskSize.wide,
  builder: (_) => _BillDialog(workspaceId: delivered.workspaceId, delivered: delivered),
);

class _BillDialog extends ConsumerStatefulWidget {
  const _BillDialog({required this.workspaceId, this.proposal, this.order, this.saved, this.onRightAndPaid, this.delivered});

  final String workspaceId;
  final BankBillProposal? proposal;
  final PurchaseOrder? order;

  /// The invoice of a linked business the form is filled from.
  final LinkedInvoiceTakeOver? delivered;

  /// The draft to be changed; null for a new bill.
  final SavedBill? saved;

  /// Told the bill that was saved as right and paid; null where the form does not offer it.
  final ValueChanged<BillAsSeen>? onRightAndPaid;

  @override
  ConsumerState<_BillDialog> createState() => _BillDialogState();
}

class _BillDialogState extends ConsumerState<_BillDialog> {
  /// What the form holds; another one once a draft was loaded again.
  late PurchaseBillEntry _entry = _open(widget.saved);

  /// The entries a draft loaded again took the place of, whose fields may still be on the page.
  final _left = <PurchaseBillEntry>[];
  bool _invalid = false;

  /// While a save waits for what is being read, and is sent.
  bool _busy = false;

  /// Somebody changed the draft since it was opened: nothing was saved.
  bool _stale = false;

  /// Why the delivered invoice was not taken over, in words.
  String? _refusal;

  // The entries of the last attempt and the id they were sent under.
  PurchaseBillDraft? _attempted;
  String _requestId = newRequestId();

  /// #4065 — the focus of each field the summary names.
  final Map<String, FocusNode> _focus = {};

  FocusNode _nodeFor(String key) => _focus.putIfAbsent(key, FocusNode.new);

  /// The entries of a new bill, or those of the draft [saved].
  PurchaseBillEntry _open(SavedBill? saved) => PurchaseBillEntry(
    ref,
    widget.workspaceId,
    orderText: (order) => context.l10n.purchaseBillForOrder(purchaseOrderNumberText(context.l10n, order)),
    proposal: widget.proposal,
    saved: saved,
    delivered: widget.delivered,
  )..addListener(_show);

  /// Shows [change], or what the entries tell.
  void _show([VoidCallback? change]) {
    if (mounted) setState(change ?? () {});
  }

  @override
  void initState() {
    super.initState();
    // the words of the order's description need the page's language, which is not there yet
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _entry.start(widget.order) : null);
  }

  @override
  void dispose() {
    for (final e in [_entry, ..._left]) {
      e.dispose();
    }
    for (final node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  /// Saves the bill once everything it is worked out from was read. [paid]: as right and paid, which needs its date.
  Future<void> _save({bool paid = false}) async {
    if (_busy) return;
    _show(() {
      _busy = true;
      _entry.rightAndPaid = paid;
    });
    await _entry.settled();
    if (!mounted) return;
    final format = appFormatOf(context);
    if (_entry.problems(context.l10n, format).isNotEmpty) {
      _show(() {
        _invalid = true;
        _busy = false;
      });
      return;
    }
    _show(() {
      _invalid = false;
      _refusal = null;
    });
    final draft = _entry.draft(format);
    // Same entries: same id (a lost answer is replayed, not doubled); changed entries: a new request.
    if (_attempted == null || !_same(_attempted!, draft)) {
      _requestId = newRequestId();
    }
    _attempted = draft;
    final navigator = Navigator.of(context);
    var (stale, sent, matched) = (false, false, true);
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'purchase draft save failed',
      requestId: _requestId,
      errorText: context.l10n.purchasesRefused,
      action: () async {
        final String? id;
        try {
          id = await _send(draft);
        } on Object catch (e, st) {
          final why = _entry.saved == null ? null : knownRefusalOf(e);
          if (why != KnownRefusal.changedMeanwhile && why != KnownRefusal.alreadyDecided) rethrow;
          TraceLogger.instance.warn('money', 'the draft bill was changed meanwhile', error: e, stackTrace: st);
          // a changed draft is said in the form, with the way out beside it; one that is no draft any more has none
          (stale, sent) = (why == KnownRefusal.changedMeanwhile, why == KnownRefusal.alreadyDecided);
          return;
        }
        if (id == null) return;
        matched = await _follow(id);
        if (paid) widget.onRightAndPaid?.call(BillAsSeen.entered(id, draft));
      },
    );
    if (sent && mounted) return _closeSent();
    if (ok && !stale && _refusal == null && mounted) {
      navigator.pop(true);
      if (!matched) await tellBillNotMatched(navigator.context);
      return;
    }
    _show(() {
      _busy = false;
      _stale = stale;
    });
  }

  /// Sends [draft] and answers the id it is saved under. A delivered invoice is taken over with it; where that was refused, or
  /// somebody else did it before, there is nothing more to do: null.
  Future<String?> _send(PurchaseBillDraft draft) async {
    final delivered = widget.delivered;
    if (delivered == null) return ref.read(purchaseCommandProvider).saveBill(widget.workspaceId, _requestId, draft);
    try {
      final taken = await delivered.send(draft);
      return taken.created ? taken.purchaseId : null;
    } on Object catch (e, st) {
      if (!serverAnswered(e)) rethrow;
      _refuse(e, st);
      return null;
    }
  }

  /// Links the saved bill [id] to the order chosen and matches it to its periods; false when that match failed.
  Future<bool> _follow(String id) async {
    if (_entry.orderChanged) {
      await afterFirstWrite(() => ref.read(purchaseOrderCommandsProvider).linkBill(widget.workspaceId, id, _entry.orderId));
    }
    return _entry.matchSaved(id);
  }

  /// Keeps in words why the invoice was not taken over; everything entered stays.
  void _refuse(Object error, StackTrace stack) {
    TraceLogger.instance.warn('money', 'a delivered invoice was not taken over', error: error, stackTrace: stack);
    if (mounted) _refusal = linkedInvoiceRefusal(context.l10n, error);
  }

  /// Records the bill for the open period of [cost] nearest its day. Nothing is saved by that: false.
  Future<bool> _matchTo(BuildContext context, RecurringCost cost) async {
    final day = widget.proposal?.day ?? _entry.invoiceDate.date ?? SupplierOrderDefaults.today(ref);
    final period = await RecurringCostFlow(ref).openPeriod(context, cost, day);
    if (period != null && mounted) _entry.takePeriods([period]);
    return false;
  }

  /// Closes the form of a draft that was sent or decided meanwhile, and says why. Its page is read again.
  void _closeSent() {
    AppSnack.error(context, context.l10n.purchaseBillNoDraft);
    Navigator.of(context).pop(true);
  }

  /// Fills the form with the draft as it is now; what was typed is gone. One that is no draft any more closes the form.
  Future<void> _loadAgain() async {
    final id = widget.saved?.draft.purchaseId;
    if (id == null) return;
    SavedBill? fresh;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'the draft bill was not loaded again',
      errorText: context.l10n.purchaseBillReadFailed,
      action: () async {
        final bill = await ref.refresh(purchaseDetailProvider((workspaceId: widget.workspaceId, purchaseId: id)).future);
        if (bill.summary.state == PurchaseState.draft && mounted) fresh = await readSavedBill(ref, widget.workspaceId, bill);
      },
    );
    if (!ok || !mounted) return;
    if (fresh == null) return _closeSent();
    _show(() {
      _left.add(_entry);
      _entry = _open(fresh);
      _stale = _invalid = false;
      _attempted = null;
    });
  }

  /// What the page is: a new bill, a draft to change, or the invoice a linked business sent.
  String _title(AppLocalizations l10n) => switch (widget.delivered) {
    final d? => linkedInvoiceTitle(l10n, d.shown),
    null => _entry.saved == null ? l10n.purchasesAddBill : l10n.purchaseBillEditTitle,
  };

  /// The word on the button that saves.
  String _saveWord(AppLocalizations l10n) => widget.delivered == null ? l10n.purchasesSave : l10n.linkedInvoiceTakeOver;

  /// The same entries: what the server would be sent is the same.
  static bool _same(PurchaseBillDraft a, PurchaseBillDraft b) => jsonEncode(a.toPayload()) == jsonEncode(b.toPayload());

  /// #4065 — one heading of the form and its fields, the kit's gap between.
  Widget _section(String title, List<Widget> fields) => FormSection(
    title: title,
    children: [
      for (final (i, field) in fields.indexed) ...[
        if (i > 0) const FormGap(),
        field,
      ],
    ],
  );

  /// The currency, the lines with their totals, and the category of the whole bill.
  Widget _amountSection(AppLocalizations l10n, String space) =>
      _section(l10n.purchaseBillSectionAmount, [
        // A bill in another currency, with its rate (when switched on);
        // otherwise each amount names the space's currency.
        PurchaseCurrencyFields(
          // recorder-key-exempt: a data callback; the fields are keyed.
          onChanged: _entry.pickMoney,
          initial: _entry.money,
        ),
        ListenableBuilder(
          listenable: _entry.lines,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.md,
            children: [
              if (_entry.lines.kept) Text(l10n.purchaseBillLinesKept, key: const ValueKey('purchase-lines-kept')),
              for (final (i, line) in _entry.lines.all.indexed)
                PurchaseBillLineFields(
                  key: ObjectKey(line),
                  workspaceId: widget.workspaceId,
                  line: line,
                  index: i,
                  currency: _entry.currencyIn(space),
                  withVat: ref.watch(businessChargesVatProvider),
                  rates: ref.watch(vatRatesProvider).value ?? const [], // empty-ok: without the rates none is named
                  showProblems: _invalid,
                  // recorder-key-exempt: a data callback; the fields are keyed.
                  onChanged: _entry.follow,
                  onRemove: _entry.lines.all.length < 2 ? null : () => _entry.removeLine(i),
                ),
              if (widget.delivered != null) LinkedInvoiceUnknownRates(lines: _entry.lines.all, currency: _entry.currencyIn(space)),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const ValueKey('purchase-add-line'),
                  onPressed: _entry.addLine,
                  icon: const Icon(Icons.add),
                  label: Text(l10n.purchaseOrderAddLine),
                ),
              ),
              PurchaseBillTotals(lines: _entry.lines.all, currency: _entry.currencyIn(space), withVat: ref.watch(businessChargesVatProvider)),
            ],
          ),
        ),
        PurchaseBillCategoryField(
          workspaceId: widget.workspaceId,
          supplierId: _entry.supplierId,
          // recorder-key-exempt: a data callback; the dropdown is keyed.
          onChanged: _entry.pickCategory,
          onReading: _entry.reads,
          saved: _entry.saved != null,
          initial: _entry.categoryId,
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final space = format.currencyCode;
    final suppliers = [
      for (final s
          in ref.watch(suppliersProvider(widget.workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value ??
              const <Supplier>[])
        if (s.isActive || s.id == _entry.saved?.draft.supplierId) s,
    ];
    final optional = l10n.purchaseBillOptional;
    return TaskChoice(
      title: _title(l10n),
      content: FormErrorsScope(
        errors: const {},
        onEdit: (_) {},
        focusNodeFor: _nodeFor,
        child: Column(
          key: ObjectKey(_entry), // a draft loaded again fills every field anew
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_stale) PurchaseBillChanged(onLoadAgain: _busy ? null : _loadAgain),
            if (_refusal case final why?) LinkedInvoiceRefusalText(why),
            if (widget.delivered case final d?)
              LinkedInvoiceNotes(workspaceId: widget.workspaceId, entry: d.shown),
            if (_invalid) PurchaseBillProblems(problems: _entry.problems(l10n, format), onGo: (field) => _nodeFor(field).requestFocus()),
            _section(l10n.purchaseBillSectionSupplier, [
              // the seller is the linked supplier: nobody else's invoice is taken over
              if (widget.delivered case final d?) Text(l10n.labelWithValue(l10n.purchasesSupplier, d.shown.seller)) else PurchaseBillSupplierField(
                key: ValueKey('purchase-supplier-of-${_entry.supplierId ?? ''}'), // an order picked below sets it: rebuilt with it
                suppliers: suppliers,
                supplierId: _entry.supplierId,
                // recorder-key-exempt: a data callback; the dropdown is keyed.
                onChanged: _entry.pickSupplier,
              ),
              AppTextField(
                key: const ValueKey('purchase-reference'),
                controller: _entry.reference,
                label: optional(l10n.purchasesReference),
                maxLength: TextLimits.purchaseReference,
              ),
              PurchaseBillDays(entry: _entry, showProblems: _invalid),
              PurchaseBillOrderField(
                workspaceId: widget.workspaceId,
                supplierId: _entry.supplierId,
                orderId: _entry.orderId,
                // recorder-key-exempt: a data callback; the dropdown is keyed.
                onChanged: _entry.takeOrder,
              ),
              // a bill recorded for an expected period has its contract already
              if (_entry.periods.isNotEmpty)
                PurchaseBillPeriod(periods: _entry.periods, onDrop: () => _entry.takePeriods(const []))
              else if (_entry.supplierId != null)
                RecurringCostStart(
                  keyName: 'purchase-bill-recurring',
                  facts: () => _entry.recurringFacts(format, suppliers),
                  onMatch: _matchTo,
                ),
              // #4964 -- the bill as entered, compared with the order's lines.
              if (_entry.orderId case final order?)
                ListenableBuilder(
                  listenable: _entry.lines,
                  builder: (context, _) => ListenableBuilder(
                    listenable: Listenable.merge([for (final l in _entry.lines.all) l.changes]),
                    builder: (context, _) => PurchaseBillEntryMatch(
                    workspaceId: widget.workspaceId,
                    orderId: order,
                    currency: _entry.currencyIn(space),
                    proposed: [for (final l in _entry.entered(format)) MatchBillLine.ofDraft(l)],
                    onTakeAccepted: _entry.takeAccepted,
                  ),
                  ),
                ),
            ]),
            _amountSection(l10n, space),
            _section(l10n.invoicePageMorePayment, [
              KeyedSubtree(
                key: ValueKey('purchase-due-proposed-${_entry.dueProposed}'),
                child: AppDateField(
                    key: const ValueKey('purchase-due-date'),
                    fieldKey: 'dueDate',
                    label: optional(l10n.purchasesDueDate),
                    value: _entry.dueDate.date,
                    pickerHelpText: l10n.purchasesPickDate,
                    showProblem: _invalid,
                    onChanged: _entry.typeDue,
                    onSubmitted: (_) => _save(),
                  ),
              ),
            ]),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('purchase-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('purchase-save'),
          onPressed: _busy ? null : _save,
          child: _busy
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: AppSpacing.sm,
                  children: [
                    const ProgressMark(key: ValueKey('purchase-save-working')),
                    Flexible(child: Text(_saveWord(l10n))),
                  ],
                )
              : Text(_saveWord(l10n)),
        ),
        if (widget.onRightAndPaid != null)
          PurchaseBillPaidAction(
            key: const ValueKey('purchase-paid-action'),
            workspaceId: widget.workspaceId,
            entry: _entry,
            onPressed: _busy ? null : () => _save(paid: true),
          ),
      ],
    );
  }
}
