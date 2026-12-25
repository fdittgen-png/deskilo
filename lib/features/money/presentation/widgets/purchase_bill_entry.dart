// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the form of a supplier's bill holds and works out: the choices of its page, the presets that follow them, the lines of
// an order, the due day, and the draft all of it makes. The page itself is purchase_dialogs.dart.
import 'dart:async';

import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/expected_bill_match.dart';
import '../../application/linked_invoice_take_over.dart';
import '../../application/saved_bill.dart';
import '../../domain/bank/bank_expected.dart';
import '../../domain/bank/bank_records.dart' show BankBillProposal;
import '../../domain/purchase.dart';
import '../../domain/purchase_bill_due.dart';
import '../../domain/purchase_order.dart';
import '../../providers/credit_providers.dart';
import '../../providers/expense_schedule_providers.dart';
import 'payee_supplier.dart';
import 'purchase_bill_lines.dart';
import 'purchase_bill_problems.dart';
import 'purchase_bill_start.dart';
import 'purchase_exchange_rate.dart';
import 'recurring_cost_form.dart';
import 'supplier_order_defaults.dart';

/// The entries of the form. Tells its listeners when a choice changes what the page shows.
class PurchaseBillEntry extends ChangeNotifier {
  /// An empty bill of today, one with what the bank line of [proposal] says, or the draft [saved] with everything it holds.
  /// [orderText] names an order, for a bill whose lines the order does not give.
  PurchaseBillEntry(this._ref, this.workspaceId, {required this.orderText, this.proposal, this.saved, this.delivered}) {
    if (saved case (:final draft, :final orderId)) {
      supplierId = draft.supplierId;
      this.orderId = orderId;
      categoryId = draft.categoryId;
      reference.text = draft.reference;
      money = (currency: draft.currency, rate: draft.exchangeRate);
      invoiceDate = (date: draft.originalDate, problem: null);
      receivedOn = (date: draft.receivedOn, problem: null);
      _due = BillDue.typed(draft.dueOn);
      dueDate = (date: draft.dueOn, problem: null);
      if (draft.lines.isNotEmpty) _gone.addAll(lines.replaceUntouched([for (final l in draft.lines) BillLineEntry.ofSaved(l)]));
    } else if (delivered case final d?) {
      _takeDelivered(d);
    } else if (proposal case final p?) {
      lines.all.first.propose(cents: p.grossCents, text: p.description);
      // the bank's day is no date of the bill: a person states that one
      invoiceDate = (date: null, problem: null);
    }
    for (final l in lines.all) {
      l.item.addListener(_itemChanged);
    }
  }

  /// Fills the form with the invoice of [d], as its seller wrote it. The due day is proposed only where the invoice names none.
  void _takeDelivered(LinkedInvoiceTakeOver d) {
    final document = d.entry.document;
    supplierId = document.supplierId;
    orderId = d.orderId;
    reference.text = d.shown.document.number;
    final own = _ref.read(spaceCurrencyProvider);
    money = (currency: document.currency.isEmpty || document.currency == own ? null : document.currency, rate: null);
    invoiceDate = (date: DateTime.tryParse(document.issueDate), problem: null);
    if (DateTime.tryParse(document.dueDate ?? '') case final due?) {
      _due = BillDue.typed(due);
      dueDate = (date: due, problem: null);
    }
    _gone.addAll(lines.replaceUntouched([for (final l in d.entry.purchaseLines) BillLineEntry.ofDelivered(l)]));
  }

  final WidgetRef _ref;
  final String workspaceId;
  final String Function(PurchaseOrder order) orderText;
  final BankBillProposal? proposal;

  /// The draft being changed; null for a new bill.
  final SavedBill? saved;

  /// The invoice of a linked business the form was filled from; null for any other bill.
  final LinkedInvoiceTakeOver? delivered;

  /// The periods of a contract the bill is for: those of the debit's proposal, or the one the person named.
  late List<ExpectedOccurrence> periods = proposal?.expected ?? const [];
  ExpectedBillMatch? _match;

  final reference = TextEditingController();
  final lines = BillLines();
  String? supplierId;

  /// The order the bill charges, when one is picked.
  String? orderId;
  String? categoryId;
  PurchaseCurrencyChoice money = (currency: null, rate: null);
  late DateRead invoiceDate = (date: SupplierOrderDefaults.today(_ref), problem: null);

  /// The day the bill came in, asked where the bill has no date of its own: today for a new bill.
  late DateRead receivedOn = (date: SupplierOrderDefaults.today(_ref), problem: null);
  DateRead dueDate = (date: null, problem: null);
  BillDue _due = const BillDue.proposed(null);

  /// Bumped when the due date is proposed, so its field shows it.
  int dueProposed = 0;

  int _followTurn = 0;
  bool _disposed = false;

  /// Lines that left the form, whose fields may still be on the page.
  final _gone = <BillLineEntry>[];

  /// What is still being read for the form.
  final _reading = <Future<void>>{};

  /// Starts what a new bill is proposed, [order] being the one it charges. A saved draft is proposed nothing.
  void start(PurchaseOrder? order) {
    if (saved != null) return;
    if (order != null) takeOrder(order);
    follow();
    if (delivered != null) reads(_proposeDue());
    if (proposal case final p?) reads(_takeNames(p));
  }

  /// Picks what the movement of [p] names: the one supplier its payee is, and the one order whose number it carries. The
  /// amount stays what the bank paid: the lines of that order are not copied.
  Future<void> _takeNames(BankBillProposal p) async {
    final id = await supplierOfPayee(_ref, workspaceId, p);
    if (!_disposed && id != null && supplierId == null) pickSupplier(id);
    final order = await orderNamedBy(_ref, workspaceId, p);
    if (_disposed || order == null || orderId != null) return;
    if (supplierId != null && supplierId != order.supplierId) return;
    orderId = order.id;
    supplierId == null ? pickSupplier(order.supplierId) : notifyListeners();
  }

  /// Keeps [read] among what a save waits for.
  void reads(Future<void> read) {
    late final Future<void> kept;
    kept = read.whenComplete(() => _reading.remove(kept));
    _reading.add(kept);
  }

  /// Completes once nothing is being read any more, also what was started meanwhile.
  Future<void> settled() async {
    while (_reading.isNotEmpty && !_disposed) {
      await Future.wait(_reading.toList());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    reference.dispose();
    lines.dispose();
    for (final l in _gone) {
      l.dispose();
    }
    super.dispose();
  }

  /// Nobody said the date of the bill yet; a date that cannot be read is said under its field instead.
  bool get isUndated => invoiceDate.date == null && invoiceDate.problem == null;

  /// The person says that the bill is right and paid: it is approved once it is saved.
  bool rightAndPaid = false;

  /// The bill is sent on with its save, to be matched to its period or approved: that needs its date.
  bool get isSentOn => periods.isNotEmpty || rightAndPaid;

  /// Whether the form asks the day the bill came in: without a date the lists place it there. A draft keeps the day it has.
  bool get asksReceived => isUndated || saved?.draft.receivedOn != null;

  /// The bill's currency: the one picked for it, else the business's own, [space].
  String currencyIn(String space) => money.currency ?? space;

  /// The names of the fields the bill is refused for, in the form's order: the summary names them, and nothing is saved
  /// while any remains.
  List<BillFieldProblem> problems(AppLocalizations l10n, AppFormat format) {
    final withVat = _ref.read(businessChargesVatProvider);
    String labelOf(BillLineProblem p) => switch (p) {
      BillLineProblem.gross => l10n.purchasesGross,
      BillLineProblem.vat => l10n.expenseVatRate,
      BillLineProblem.tax => l10n.purchasesTaxField,
      BillLineProblem.share => l10n.expenseVatDeductible,
      BillLineProblem.quantity => l10n.purchasesQuantity,
    };
    return [
      if (invoiceDate.problem != null || (isUndated && isSentOn)) (field: 'invoiceDate', label: l10n.purchasesInvoiceDate),
      if (asksReceived && receivedOn.problem != null) (field: 'receivedOn', label: l10n.purchaseBillReceivedOn),
      // Another currency than the space's is captured with its rate.
      if (money.currency != null && money.rate == null) (field: 'fxRate', label: l10n.purchasesFxTitle),
      for (final (i, line) in lines.all.indexed)
        for (final p in line.problems(format, currencyIn(format.currencyCode), withVat: withVat))
          (field: billLineKey(p.name, i), label: labelOf(p)),
      if (dueDate.problem != null) (field: 'dueDate', label: l10n.purchasesDueDate),
    ];
  }

  /// The lines as entered, without those that have no amount yet.
  List<PurchaseLineDraft> entered(AppFormat format) {
    final withVat = _ref.read(businessChargesVatProvider);
    return [for (final l in lines.all) ?l.draft(format, currencyIn(format.currencyCode), withVat: withVat)];
  }

  /// The number of the bill as it is saved. A delivered invoice keeps its seller's own where the page shows an invented one and
  /// nobody typed another.
  String get _savedReference {
    final typed = reference.text.trim();
    return delivered?.numberOf(typed) ?? typed;
  }

  /// The bill as it is sent, once [problems] names nothing.
  PurchaseBillDraft draft(AppFormat format) => PurchaseBillDraft.withLines(
    lines: entered(format),
    purchaseId: saved?.draft.purchaseId,
    expectedRevision: saved?.draft.expectedRevision ?? 0,
    supplierId: supplierId,
    reference: _savedReference,
    originalDate: invoiceDate.date,
    receivedOn: asksReceived ? receivedOn.date : null,
    dueOn: dueDate.date,
    currency: money.currency,
    exchangeRate: money.rate,
    sourceBankLineId: proposal?.lineId,
    categoryId: categoryId,
  );

  /// What a recurring cost started from this bill is proposed: its supplier, its total in the business's currency, and the day
  /// it was debited, else the date of the bill.
  RecurringCostFacts recurringFacts(AppFormat format, Iterable<Supplier> suppliers) {
    final total = entered(format).fold(0, (sum, l) => sum + l.grossCents);
    return (
      supplierId: supplierId,
      title: suppliers.where((s) => s.id == supplierId).firstOrNull?.name ?? '',
      amountCents: money.currency == null && total > 0 ? total : null,
      startsOn: proposal?.day ?? invoiceDate.date,
    );
  }

  /// Records the bill for [chosen]; for none it is a plain bill again.
  void takePeriods(List<ExpectedOccurrence> chosen) {
    periods = chosen;
    _match = null;
    notifyListeners();
  }

  /// Sends the saved bill [purchaseId] to approval and matches it to its periods. False when it has some and was not matched.
  /// The same match is kept for a retry, which is answered once.
  Future<bool> matchSaved(String purchaseId) async {
    if (periods.isEmpty) return true;
    final match = _match ??= _ref.read(recurringCostMatchingProvider).matchTo(periods);
    final matched = await match(workspaceId, purchaseId);
    if (!_disposed) unawaited(savedTo(_ref, const ['expense_schedules']));
    return matched;
  }

  /// Whether the bill charges another order than it was saved with.
  bool get orderChanged => orderId != saved?.orderId;

  /// Takes the currency and its rate.
  void pickMoney(PurchaseCurrencyChoice choice) {
    money = choice;
    notifyListeners();
  }

  /// Files the bill under the category [id].
  void pickCategory(String? id) {
    categoryId = id;
    follow();
  }

  /// Takes the date of the paper; the due day goes with it.
  void pickDate(DateRead date) {
    invoiceDate = date;
    notifyListeners();
    reads(_proposeDue());
  }

  /// Takes the day the bill came in.
  void typeReceived(DateRead date) => receivedOn = date;

  /// Takes the due day a person typed.
  void typeDue(DateRead date) {
    dueDate = date;
    _due = BillDue.typed(date.date);
  }

  /// Takes the supplier [id]; its presets and its term follow.
  void pickSupplier(String? id) {
    supplierId = id;
    notifyListeners();
    follow();
    reads(_proposeDue());
  }

  /// Another item on a line can change its purpose and its VAT.
  void _itemChanged() => follow();

  /// Works the presets out again after a choice; only what nobody touched follows.
  void follow() => reads(_readPresets(++_followTurn));

  Future<void> _readPresets(int turn) async {
    final withItems = lines.all.any((l) => l.item.value.itemId != null);
    final found = await BillPresetReads.read(_ref, workspaceId, supplierId, withItems: withItems);
    if (_disposed || turn != _followTurn) return;
    lines.change(() {
      for (final l in lines.all) {
        final itemId = l.item.value.itemId;
        if (!l.purposeTouched) {
          final start = found.purposeOf(itemId);
          l.purpose = start.purpose;
          // whether it is goods or a service the seller said
          if (!l.isDelivered) l.isService = start.isService;
        }
        l.follow(found.vatOf(purpose: l.purpose, itemId: itemId, categoryId: categoryId, orderLine: l.orderLine));
      }
    });
  }

  /// Adds an empty line.
  void addLine() {
    lines.add();
    lines.all.last.item.addListener(_itemChanged);
    follow();
  }

  /// Removes line [index].
  void removeLine(int index) => _gone.add(lines.removeAt(index));

  /// Puts [next] in place of the lines nobody touched.
  void _replaceLines(List<BillLineEntry> next) {
    for (final l in next) {
      l.item.addListener(_itemChanged);
    }
    final before = lines.all.toSet();
    _gone.addAll(lines.replaceUntouched(next));
    if (next.isEmpty && !before.contains(lines.all.last)) lines.all.last.item.addListener(_itemChanged);
  }

  /// Takes the picked order's supplier and lines; the bill's own figures stay editable, as the supplier wrote them.
  void takeOrder(PurchaseOrder? order) {
    orderId = order?.id;
    // the lines stay those of the invoice: the order's would charge them twice
    if (delivered != null) return notifyListeners();
    if (order == null) {
      _replaceLines(const []);
      pickSupplier(supplierId);
      return;
    }
    pickSupplier(order.supplierId);
    reads(_copyLines(order));
  }

  /// Copies what [order] has left to charge, line by line. Where that could not be read no amount is proposed.
  Future<void> _copyLines(PurchaseOrder order) async {
    final found = await readBillOrder(_ref, workspaceId, order);
    if (_disposed || orderId != order.id) return;
    const use = (purpose: PurchasePurpose.operating, isService: false, deductiblePct: 100.0);
    // the copies are made in the order of its lines; a line with nothing left has none
    final entries = <BillLineEntry>[];
    if (found != null) {
      for (final l in order.lines) {
        final only = billLinesOf(found.of, useOf: (_) => use, unitStep: found.step, only: l.lineNo);
        entries.addAll([for (final d in only) BillLineEntry(orderLine: l)..fill(d)]);
      }
    }
    _replaceLines(entries);
    lines.change(() {
      if (entries.isEmpty) lines.all.last.propose(text: orderText(order));
    });
    await _readPresets(++_followTurn);
  }

  /// Charges the accepted quantity of the order line of [c] on the line that charges it, at the ordered price.
  void takeAccepted(LineComparison c) => lines.charging(c.line).take(c.line, c.available);

  /// The due day after the bill's date and its supplier's term, until a person types one; a failed read leaves it as it was.
  Future<void> _proposeDue() async {
    final (supplier, date) = (supplierId, invoiceDate.date);
    if (supplier == null || _due.isTyped) return;
    final DateTime? day;
    try {
      day = date == null ? null : await SupplierOrderDefaults.dueOn(_ref, workspaceId, supplier, from: date);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the due date was not proposed', error: e, stackTrace: st);
      return; // the person enters it as before
    }
    if (_disposed || supplierId != supplier || invoiceDate.date != date || _due.isTyped) return;
    _due = _due.follow(day);
    dueDate = (date: _due.day, problem: null);
    dueProposed++;
    notifyListeners();
  }
}
