// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:convert';

import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/backend/sent_requests.dart';
import '../../../../core/format/cents.dart';
import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/time/clock.dart';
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
import '../../domain/purchase_order.dart';
import '../../providers/purchase_providers.dart';
import '../../providers/supplier_providers.dart';
import '../screens/money_view_data.dart';
import 'purchase_bill_accounting.dart';
import 'purchase_bill_order_field.dart';
import 'purchase_bill_start.dart';
import 'purchase_bill_supplier_field.dart';
import 'purchase_exchange_rate.dart';
import 'purchase_item_fields.dart';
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
      // #3615 — a standard task: a side panel beside the purchases at the desk.
      context,
      size: TaskSize.standard,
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
  final _description = TextEditingController();
  final _gross = TextEditingController();
  final _tax = TextEditingController();
  String? _supplierId;

  /// #3307 — the order the bill charges, when one is picked.
  String? _orderId;
  final _item = ValueNotifier<PurchaseItemEntry>((itemId: null, quantity: '', unit: ''));
  BillAccounting _booked = (purpose: 'unresolved', place: null, categoryId: null);
  PurchaseCurrencyChoice _money = (currency: null, rate: null);
  late DateRead _invoiceDate = (date: ref.read(clockProvider).now(), problem: null);
  DateRead _dueDate = (date: null, problem: null);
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
    final p = widget.proposal;
    if (p == null) return;
    _gross.text = centsToMajor(p.grossCents);
    _description.text = p.description;
    _invoiceDate = (date: p.day, problem: null);
    unawaited(ref.read(suppliersAsSentProvider(widget.workspaceId).future).then((all) { // the one supplier the payee names
      final id = p.supplierAmong([for (final s in all) if (s.isActive) (id: s.id, name: s.name)]);
      if (mounted && id != null && _supplierId == null) _pickSupplier(id);
    }));
  }

  @override
  void dispose() {
    for (final c in [_reference, _description, _gross, _tax]) {
      c.dispose();
    }
    _item.dispose();
    for (final node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  /// The bill's currency: the one picked for it, else the space's.
  String get _currency => _money.currency ?? appFormatOf(context).currencyCode;

  double? get _quantity =>
      parseDecimalInput(_item.value.quantity, grouping: false)?.toDouble();

  /// #4065 — the fields the bill is refused for, in the form's order: the
  /// summary names them, and nothing is saved while any remains.
  List<_Problem> _problems() {
    final format = appFormatOf(context);
    final gross = format
        .readAmount(_gross.text, currency: _currency, allowNegative: false)
        .minor;
    final tax =
        format.readAmount(_tax.text, currency: _currency, allowNegative: false);
    final taxMinor = tax.minor;
    return [
      if (_invoiceDate.problem != null || _invoiceDate.date == null) _Problem.invoiceDate,
      // Another currency than the space's is captured with its rate.
      if (_money.currency != null && _money.rate == null) _Problem.fxRate,
      if (gross == null || gross <= 0) _Problem.gross,
      if (tax.problem != null ||
          (taxMinor != null && gross != null && taxMinor > gross))
        _Problem.tax,
      if (_dueDate.problem != null) _Problem.dueDate,
      // #3294 — an item is bought in a quantity above zero.
      if (_item.value.itemId != null && !((_quantity ?? 0) > 0)) _Problem.quantity,
    ];
  }

  /// The label a problem is named by in the summary.
  String _problemLabel(AppLocalizations l10n, _Problem p) => switch (p) {
    _Problem.invoiceDate => l10n.purchasesInvoiceDate,
    _Problem.fxRate => l10n.purchasesFxTitle,
    _Problem.gross => l10n.purchasesGross,
    _Problem.tax => l10n.purchasesTaxField,
    _Problem.dueDate => l10n.purchasesDueDate,
    _Problem.quantity => l10n.purchasesQuantity,
  };

  PurchaseBillDraft? _draft() {
    if (_problems().isNotEmpty) return null;
    final format = appFormatOf(context);
    final gross = format
        .readAmount(_gross.text, currency: _currency, allowNegative: false)
        .minor!;
    final tax = format
        .readAmount(_tax.text, currency: _currency, allowNegative: false)
        .minor;
    final item = switch (_item.value.itemId) {
      final id? => PurchaseItem(
        serviceId: id,
        quantity: _quantity!,
        unit: _item.value.unit.trim(),
      ),
      null => null,
    };
    return PurchaseBillDraft(
      grossCents: gross,
      supplierId: _supplierId,
      reference: _reference.text.trim(),
      description: _description.text.trim(),
      originalDate: _invoiceDate.date,
      dueOn: _dueDate.date,
      taxCents: tax,
      recognitionKind: _booked.purpose,
      place: _booked.place,
      currency: _money.currency,
      exchangeRate: _money.rate,
      item: item,
      sourceBankLineId: widget.proposal?.lineId,
      categoryId: _booked.categoryId,
    );
  }

  /// #4964 -- the one line as entered, as the comparison reads it; null before its amount is.
  MatchBillLine? _proposedLine() {
    final format = appFormatOf(context);
    final gross = format.readAmount(_gross.text, currency: _currency, allowNegative: false).minor;
    if (gross == null) return null;
    final tax = format.readAmount(_tax.text, currency: _currency, allowNegative: false).minor;
    return MatchBillLine(
      serviceId: _item.value.itemId,
      description: _description.text,
      quantity: orderQuantityOf(_item.value.itemId == null ? 1 : _quantity ?? 0),
      unit: _item.value.unit.trim(),
      netCents: lineNetCents(grossCents: gross, taxCents: tax),
      advance: const {PurchasePurpose.prepayment, PurchasePurpose.deposit}.contains(PurchasePurpose.fromWire(_booked.purpose)),
    );
  }

  Future<void> _save() async {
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

  /// Puts [amounts] into the bill's amount and its tax.
  void _putAmounts(BillAmounts amounts) {
    _gross.text = centsToMajor(amounts.grossCents);
    _tax.text = centsToMajor(amounts.taxCents);
  }

  /// #3307 — takes the picked order's supplier and amounts; the bill's own
  /// figures stay editable, as the supplier wrote them.
  void _takeOrder(PurchaseOrder? order) {
    _orderId = order?.id;
    if (order == null) return;
    _gross.clear();
    _tax.clear();
    unawaited(_startAmounts(order));
    if (_description.text.trim().isEmpty) {
      _description.text = context.l10n.purchaseBillForOrder(purchaseOrderNumberText(context.l10n, order));
    }
    _pickSupplier(order.supplierId);
  }

  /// Starts the bill at what [order] has left to charge, unless an amount was typed meanwhile.
  Future<void> _startAmounts(PurchaseOrder order) async {
    final start = await readBillStart(ref, widget.workspaceId, order);
    if (start != null && mounted && _orderId == order.id && _gross.text.isEmpty) _putAmounts(start);
  }

  /// Charges the accepted quantity of the order line of [c] in place of the one typed, at the ordered price.
  void _takeAccepted(LineComparison c) {
    _item.value = (itemId: c.line.serviceId, quantity: c.available.text, unit: c.line.unit);
    _putAmounts(billAmountsOf(c.line, c.available));
  }

  void _pickSupplier(String? id) {
    setState(() => _supplierId = id);
    if (id != null) unawaited(_proposeDue(id));
  }

  /// #4518 -- the due date a supplier's agreed term gives; only where none was entered, and a failed read leaves the field as it was.
  Future<void> _proposeDue(String supplier) async {
    if (!MoneyViewData.gates(ref).supplierContactsOn || _dueDate.date != null) return;
    final DateTime? due;
    try {
      due = await SupplierOrderDefaults.dueOn(ref, widget.workspaceId, supplier, from: _invoiceDate.date);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the due date was not proposed', error: e, stackTrace: st);
      return; // the person enters it as before
    }
    if (!mounted || due == null || _supplierId != supplier || _dueDate.date != null) return;
    setState(() {
      _dueDate = (date: due, problem: null);
      _dueProposed++;
    });
  }

  /// The same entries: what the server would be sent is the same.
  static bool _same(PurchaseBillDraft a, PurchaseBillDraft b) => jsonEncode(a.toPayload()) == jsonEncode(b.toPayload());

  /// #4065 — what is in error, at the top: each field named, a link to it.
  List<Widget> _summary(AppLocalizations l10n) {
    if (!_invalid) return const [];
    final problems = _problems();
    return [
      FormErrorSummary(
        count: problems.length,
        onGoToFirst: () => _nodeFor(problems.first.name).requestFocus(),
        problems: [
          for (final p in problems)
            (
              key: ValueKey('purchase-problem-${p.name}'),
              label: _problemLabel(l10n, p),
              onGo: () => _nodeFor(p.name).requestFocus(),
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
                onChanged: (d) => _invoiceDate = d,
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
                  listenable: Listenable.merge([_gross, _tax, _description, _item]),
                  builder: (context, _) => PurchaseBillEntryMatch(
                    workspaceId: widget.workspaceId,
                    orderId: order,
                    currency: _currency,
                    proposed: _proposedLine(),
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
              AppAmountField(
                key: const ValueKey('purchase-gross'),
                fieldKey: 'gross',
                controller: _gross,
                label: l10n.purchasesGross,
                currency: _currency,
                allowNegative: false,
                showProblem: _invalid,
                textInputAction: TextInputAction.next,
              ),
              AppAmountField(
                key: const ValueKey('purchase-tax'),
                fieldKey: 'tax',
                controller: _tax,
                label: optional(l10n.purchasesTaxField),
                helper: l10n.purchasesTaxFieldHelper,
                currency: _currency,
                allowNegative: false,
                showProblem: _invalid,
                textInputAction: TextInputAction.next,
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
                    onChanged: (d) => _dueDate = d,
                    onSubmitted: (_) => _save(),
                  ),
              ),
            ]),
            PurchaseBillAccounting(
              workspaceId: widget.workspaceId,
              supplierId: _supplierId,
              initial: _booked,
              // recorder-key-exempt: a data callback; the fields are keyed.
              onChanged: (c) => _booked = c,
            ),
            _section(l10n.purchaseBillSectionDescription, [
              AppTextField(
                key: const ValueKey('purchase-description'),
                controller: _description,
                label: optional(l10n.purchasesDescription),
                maxLength: TextLimits.purchaseLineDescription,
              ),
              // #3294 — the item the line bought, with the purchase figures on.
              PurchaseItemFields(workspaceId: widget.workspaceId, entry: _item),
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

/// #4418 -- the fields a bill is refused for; each name is its field key.
enum _Problem { invoiceDate, fxRate, gross, tax, dueDate, quantity }
