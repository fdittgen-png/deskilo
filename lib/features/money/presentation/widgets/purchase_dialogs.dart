// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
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
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_error_summary.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/purchase_order_commands.dart';
import '../../domain/bank/bank_records.dart' show BankBillProposal;
import '../../domain/purchase.dart';
import '../../domain/purchase_bill_due.dart';
import '../../domain/purchase_order.dart';
import '../../providers/credit_providers.dart';
import '../../providers/money_providers.dart';
import '../../providers/purchase_providers.dart';
import '../../providers/supplier_providers.dart';
import 'purchase_bill_category_field.dart';
import 'purchase_bill_line_fields.dart';
import 'purchase_bill_lines.dart';
import 'purchase_bill_order_field.dart';
import 'purchase_bill_start.dart';
import 'purchase_bill_supplier_field.dart';
import 'purchase_bill_totals.dart';
import 'purchase_exchange_rate.dart';
import 'purchase_labels.dart';
import 'purchase_line_match_section.dart';
import 'supplier_order_defaults.dart';

/// Captures a supplier bill as a draft and saves it. True once the server
/// has it; a refusal keeps the dialog and every entry, and a retry of the
/// same entries sends the same request id, so it never saves twice.
/// #5201 -- [proposal]: a bank debit's amount, day, text, supplier and line; never a reference or a tax.
/// [order]: the purchase order the bill charges, chosen with its supplier from the start.
Future<bool?> showPurchaseBillDialog(BuildContext context, String workspaceId, {BankBillProposal? proposal, PurchaseOrder? order}) =>
    showTask<bool>(
      context,
      size: TaskSize.wide,
      builder: (_) => _BillDialog(workspaceId: workspaceId, proposal: proposal, order: order),
    );

class _BillDialog extends ConsumerStatefulWidget {
  const _BillDialog({required this.workspaceId, this.proposal, this.order});

  final String workspaceId;
  final BankBillProposal? proposal;
  final PurchaseOrder? order;

  @override
  ConsumerState<_BillDialog> createState() => _BillDialogState();
}

class _BillDialogState extends ConsumerState<_BillDialog> {
  final _reference = TextEditingController();
  final _lines = BillLines();
  String? _supplierId;

  /// #3307 — the order the bill charges, when one is picked.
  String? _orderId;
  String? _categoryId;
  PurchaseOrder? _order;

  /// Whether typed lines stayed beside those of the order picked last.
  bool _linesKept = false;

  /// The presets being read; a save waits for them.
  Future<void> _following = Future.value();
  int _followTurn = 0;

  /// Lines that left the form, whose fields may still be on the page.
  final _gone = <BillLineEntry>[];
  PurchaseCurrencyChoice _money = (currency: null, rate: null);
  late DateRead _invoiceDate = (date: SupplierOrderDefaults.today(ref), problem: null);
  DateRead _dueDate = (date: null, problem: null);
  BillDue _due = const BillDue.proposed(null);
  bool _invalid = false;

  /// Bumped when the due date is proposed, so its field shows it.
  int _dueProposed = 0;

  // The entries of the last attempt and the id they were sent under.
  PurchaseBillDraft? _attempted;
  String _requestId = newRequestId();

  /// #4065 — the focus of each field the summary names.
  final Map<String, FocusNode> _focus = {};

  FocusNode _nodeFor(String key) => _focus.putIfAbsent(key, FocusNode.new);

  @override
  void initState() {
    super.initState();
    if (widget.order case final order?) {
      // the words of the order's description need the page's language, which is not there yet
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _takeOrder(order) : null);
    }
    _lines.all.first.item.addListener(_itemChanged);
    final p = widget.proposal;
    if (p != null) {
      _lines.all.first.propose(cents: p.grossCents, text: p.description);
      _invoiceDate = (date: p.day, problem: null);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _follow() : null);
    if (p == null) return;
    unawaited(ref.read(suppliersAsSentProvider(widget.workspaceId).future).then((all) { // the one supplier the payee names
      final id = p.supplierAmong([for (final s in all) if (s.isActive) (id: s.id, name: s.name)]);
      if (mounted && id != null && _supplierId == null) _pickSupplier(id);
    }));
  }

  @override
  void dispose() {
    _reference.dispose();
    _lines.dispose();
    for (final l in _gone) {
      l.dispose();
    }
    for (final node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  /// The bill's currency: the one picked for it, else the space's.
  String get _currency => _money.currency ?? appFormatOf(context).currencyCode;

  /// The names of the fields the bill is refused for, in the form's order: the summary names them, and nothing is saved
  /// while any remains.
  List<({String field, String label})> _problems(AppLocalizations l10n) {
    final format = appFormatOf(context);
    final withVat = ref.read(businessChargesVatProvider);
    String labelOf(BillLineProblem p) => switch (p) {
      BillLineProblem.gross => l10n.purchasesGross,
      BillLineProblem.vat => l10n.expenseVatRate,
      BillLineProblem.tax => l10n.purchasesTaxField,
      BillLineProblem.share => l10n.expenseVatDeductible,
      BillLineProblem.quantity => l10n.purchasesQuantity,
    };
    return [
      if (_invoiceDate.problem != null || _invoiceDate.date == null) (field: 'invoiceDate', label: l10n.purchasesInvoiceDate),
      // Another currency than the space's is captured with its rate.
      if (_money.currency != null && _money.rate == null) (field: 'fxRate', label: l10n.purchasesFxTitle),
      for (final (i, line) in _lines.all.indexed)
        for (final p in line.problems(format, _currency, withVat: withVat)) (field: billLineKey(p.name, i), label: labelOf(p)),
      if (_dueDate.problem != null) (field: 'dueDate', label: l10n.purchasesDueDate),
    ];
  }

  /// The lines as entered, without those that have no amount yet.
  List<PurchaseLineDraft> _entered() {
    final format = appFormatOf(context);
    final withVat = ref.read(businessChargesVatProvider);
    return [for (final l in _lines.all) ?l.draft(format, _currency, withVat: withVat)];
  }

  PurchaseBillDraft? _draft() {
    if (_problems(context.l10n).isNotEmpty) return null;
    return PurchaseBillDraft.withLines(
      lines: _entered(),
      supplierId: _supplierId,
      reference: _reference.text.trim(),
      originalDate: _invoiceDate.date,
      dueOn: _dueDate.date,
      currency: _money.currency,
      exchangeRate: _money.rate,
      sourceBankLineId: widget.proposal?.lineId,
      categoryId: _categoryId,
    );
  }

  /// Another item on a line can change its purpose and its VAT.
  void _itemChanged() => unawaited(_follow());

  /// Works the presets out again after a choice; only what nobody touched follows.
  Future<void> _follow() => _following = _readPresets(++_followTurn);

  Future<void> _readPresets(int turn) async {
    final withItems = _lines.all.any((l) => l.item.value.itemId != null);
    final reads = await BillPresetReads.read(ref, widget.workspaceId, _supplierId, withItems: withItems);
    if (!mounted || turn != _followTurn) return;
    setState(() {
      for (final l in _lines.all) {
        final itemId = l.item.value.itemId;
        if (!l.purposeTouched) {
          final start = reads.purposeOf(itemId);
          l
            ..purpose = start.purpose
            ..isService = start.isService;
        }
        l.follow(reads.vatOf(purpose: l.purpose, itemId: itemId, categoryId: _categoryId, orderLine: l.orderLine));
      }
    });
  }

  /// Puts [next] in place of the lines nobody touched.
  void _replaceLines(List<BillLineEntry> next) {
    for (final l in next) {
      l.item.addListener(_itemChanged);
    }
    _gone.addAll(_lines.replaceUntouched(next));
    _linesKept = next.isNotEmpty && _lines.all.length > next.length;
    if (next.isEmpty) _lines.all.last.item.addListener(_itemChanged);
  }

  Future<void> _save() async {
    await _following;
    if (!mounted) return;
    final draft = _draft();
    if (draft == null) {
      setState(() => _invalid = true);
      return;
    }
    setState(() => _invalid = false);
    // Same entries: same id (a lost answer is replayed, not doubled); changed entries: a new request.
    if (_attempted == null || !_same(_attempted!, draft)) {
      _requestId = newRequestId();
    }
    _attempted = draft;
    final navigator = Navigator.of(context);
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'purchase draft save failed',
      requestId: _requestId,
      errorText: context.l10n.purchasesRefused,
      action: () async {
        final id = await ref
            .read(purchaseCommandProvider)
            .saveBill(widget.workspaceId, _requestId, draft);
        if (id != null && _orderId != null) {
          await afterFirstWrite(
            () => ref
                .read(purchaseOrderCommandsProvider)
                .linkBill(widget.workspaceId, id, _orderId),
          );
        }
        if (id != null) await widget.proposal?.onSaved?.call(id); // #5203 -- sent and matched to what was expected
      },
    );
    if (ok && mounted) navigator.pop(true);
  }

  /// Takes the picked order's supplier and lines; the bill's own figures stay editable, as the supplier wrote them.
  void _takeOrder(PurchaseOrder? order) {
    _order = order;
    _orderId = order?.id;
    if (order == null) {
      setState(() => _replaceLines(const []));
      unawaited(_follow());
      return;
    }
    _pickSupplier(order.supplierId);
    _following = _copyLines(order);
  }

  /// Copies what [order] has left to charge, line by line. Where that could not be read no amount is proposed.
  Future<void> _copyLines(PurchaseOrder order) async {
    final found = await readBillOrder(ref, widget.workspaceId, order);
    if (!mounted || _order != order) return;
    const use = (purpose: PurchasePurpose.operating, isService: false, deductiblePct: 100.0);
    // the copies are made in the order of its lines; a line with nothing left has none
    final entries = <BillLineEntry>[];
    if (found != null) {
      for (final l in order.lines) {
        final only = billLinesOf(found.of, useOf: (_) => use, unitStep: found.step, only: l.lineNo);
        entries.addAll([for (final d in only) BillLineEntry(orderLine: l)..fill(d)]);
      }
    }
    setState(() {
      _replaceLines(entries);
      if (entries.isEmpty) _lines.all.last.propose(text: context.l10n.purchaseBillForOrder(purchaseOrderNumberText(context.l10n, order)));
    });
    await _readPresets(++_followTurn);
  }

  /// Charges the accepted quantity of the order line of [c] on the line that charges it, at the ordered price.
  void _takeAccepted(LineComparison c) => _lines.charging(c.line).take(c.line, c.available);

  void _pickSupplier(String? id) {
    setState(() => _supplierId = id);
    unawaited(_follow());
    unawaited(_proposeDue());
  }

  /// The due day after the bill's date and its supplier's term, until a person types one; a failed read leaves it as it was.
  Future<void> _proposeDue() async {
    final (supplier, date) = (_supplierId, _invoiceDate.date);
    if (supplier == null || _due.isTyped) return;
    final DateTime? day;
    try {
      day = date == null ? null : await SupplierOrderDefaults.dueOn(ref, widget.workspaceId, supplier, from: date);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the due date was not proposed', error: e, stackTrace: st);
      return; // the person enters it as before
    }
    if (!mounted || _supplierId != supplier || _invoiceDate.date != date || _due.isTyped) return;
    setState(() {
      _due = _due.follow(day);
      _dueDate = (date: _due.day, problem: null);
      _dueProposed++;
    });
  }

  /// The same entries: what the server would be sent is the same.
  static bool _same(PurchaseBillDraft a, PurchaseBillDraft b) => jsonEncode(a.toPayload()) == jsonEncode(b.toPayload());

  /// #4065 — what is in error, at the top: each field named, a link to it.
  List<Widget> _summary(AppLocalizations l10n) {
    if (!_invalid) return const [];
    final problems = _problems(l10n);
    return [
      FormErrorSummary(
        count: problems.length,
        onGoToFirst: () => _nodeFor(problems.first.field).requestFocus(),
        problems: [
          for (final p in problems)
            (
              key: ValueKey('purchase-problem-${p.field}'),
              label: p.label,
              onGo: () => _nodeFor(p.field).requestFocus(),
            ),
        ],
      ),
      Text(
        l10n.purchasesInvalid,
        key: const ValueKey('purchase-invalid'),
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ];
  }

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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final suppliers = [
      for (final s
          in ref.watch(suppliersProvider(widget.workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value ??
              const <Supplier>[])
        if (s.isActive) s,
    ];
    final optional = l10n.purchaseBillOptional;
    return TaskChoice(
      title: l10n.purchasesAddBill,
      content: FormErrorsScope(
        errors: const {},
        onEdit: (_) {},
        focusNodeFor: _nodeFor,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ..._summary(l10n),
            _section(l10n.purchaseBillSectionSupplier, [
              PurchaseBillSupplierField(
                key: ValueKey('purchase-supplier-of-${_supplierId ?? ''}'), // an order picked below sets it: rebuilt with it
                suppliers: suppliers,
                supplierId: _supplierId,
                // recorder-key-exempt: a data callback; the dropdown is keyed.
                onChanged: _pickSupplier,
              ),
              AppTextField(
                key: const ValueKey('purchase-reference'),
                controller: _reference,
                label: optional(l10n.purchasesReference),
                maxLength: TextLimits.purchaseReference,
              ),
              AppDateField(
                key: const ValueKey('purchase-invoice-date'),
                fieldKey: 'invoiceDate',
                label: l10n.purchasesInvoiceDate,
                isRequired: true,
                value: _invoiceDate.date,
                pickerHelpText: l10n.purchasesPickDate,
                showProblem: _invalid,
                textInputAction: TextInputAction.next,
                onChanged: (d) {
                  _invoiceDate = d;
                  unawaited(_proposeDue());
                },
              ),
              PurchaseBillOrderField(
                workspaceId: widget.workspaceId,
                supplierId: _supplierId,
                orderId: _orderId,
                // recorder-key-exempt: a data callback; the dropdown is keyed.
                onChanged: _takeOrder,
              ),
              // #4964 -- the bill as entered, compared with the order's lines.
              if (_orderId case final order?)
                ListenableBuilder(
                  listenable: Listenable.merge([for (final l in _lines.all) l.changes]),
                  builder: (context, _) => PurchaseBillEntryMatch(
                    workspaceId: widget.workspaceId,
                    orderId: order,
                    currency: _currency,
                    proposed: [for (final l in _entered()) MatchBillLine.ofDraft(l)],
                    onTakeAccepted: _takeAccepted,
                  ),
                ),
            ]),
            _section(l10n.purchaseBillSectionAmount, [
              // A bill in another currency, with its rate (when switched on);
              // otherwise each amount names the space's currency.
              PurchaseCurrencyFields(
                // recorder-key-exempt: a data callback; the fields are keyed.
                onChanged: (m) => setState(() => _money = m),
              ),
              if (_linesKept) Text(l10n.purchaseBillLinesKept, key: const ValueKey('purchase-lines-kept')),
              for (final (i, line) in _lines.all.indexed)
                PurchaseBillLineFields(
                  key: ObjectKey(line),
                  workspaceId: widget.workspaceId,
                  line: line,
                  index: i,
                  currency: _currency,
                  withVat: ref.watch(businessChargesVatProvider),
                  rates: ref.watch(vatRatesProvider).value ?? const [], // empty-ok: without the rates none is named
                  showProblems: _invalid,
                  // recorder-key-exempt: a data callback; the fields are keyed.
                  onChanged: _follow,
                  onRemove: _lines.all.length < 2 ? null : () => setState(() => _gone.add(_lines.removeAt(i))),
                ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const ValueKey('purchase-add-line'),
                  onPressed: () {
                    setState(_lines.add);
                    _lines.all.last.item.addListener(_itemChanged);
                    unawaited(_follow());
                  },
                  icon: const Icon(Icons.add),
                  label: Text(l10n.purchaseOrderAddLine),
                ),
              ),
              PurchaseBillTotals(lines: _lines.all, currency: _currency, withVat: ref.watch(businessChargesVatProvider)),
              PurchaseBillCategoryField(
                workspaceId: widget.workspaceId,
                supplierId: _supplierId,
                // recorder-key-exempt: a data callback; the dropdown is keyed.
                onChanged: (c) {
                  _categoryId = c;
                  unawaited(_follow());
                },
              ),
            ]),
            _section(l10n.invoicePageMorePayment, [
              KeyedSubtree(
                key: ValueKey('purchase-due-proposed-$_dueProposed'),
                child: AppDateField(
                    key: const ValueKey('purchase-due-date'),
                    fieldKey: 'dueDate',
                    label: optional(l10n.purchasesDueDate),
                    value: _dueDate.date,
                    pickerHelpText: l10n.purchasesPickDate,
                    showProblem: _invalid,
                    onChanged: (d) {
                      _dueDate = d;
                      _due = BillDue.typed(d.date);
                    },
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
          onPressed: _save,
          child: Text(l10n.purchasesSave),
        ),
      ],
    );
  }
}
