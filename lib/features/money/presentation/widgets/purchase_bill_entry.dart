// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the form of a supplier's bill holds and works out: the choices of its page, the presets that follow them, the lines of
// an order, the due day, and the draft all of it makes. The page itself is purchase_dialogs.dart.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/features/enabled_feature_keys.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bank/bank_records.dart' show BankBillProposal;
import '../../domain/purchase.dart';
import '../../domain/purchase_bill_due.dart';
import '../../domain/purchase_order.dart';
import '../../providers/credit_providers.dart';
import '../../providers/purchase_order_providers.dart';
import '../../providers/purchase_providers.dart';
import '../../providers/supplier_providers.dart';
import 'purchase_bill_lines.dart';
import 'purchase_bill_problems.dart';
import 'purchase_bill_start.dart';
import 'purchase_exchange_rate.dart';
import 'supplier_order_defaults.dart';

/// A draft bill as it is opened to be changed: what it says, and the order it charges.
typedef SavedBill = ({PurchaseBillDraft draft, String? orderId});

/// Reads what the page of the draft [bill] does not hold: its order and its exchange rate. A failed read is thrown: a form
/// without them would save the bill without them.
Future<SavedBill> readSavedBill(WidgetRef ref, String workspaceId, PurchaseDetail bill) async {
  final id = bill.summary.id;
  final space = ref.read(spaceCurrencyProvider) ?? '';
  final ordersOn = featureOn(ref.read(enabledFeatureKeysProvider), purchaseOrdersKey, byDefault: false);
  final orderId = ordersOn ? await ref.read(purchaseOrderRepositoryProvider).billOrderId(workspaceId, id) : null;
  final currency = bill.summary.currency;
  final rate = currency.isEmpty || currency == space ? null : await ref.read(purchaseRepositoryProvider).fetchExchangeRate(workspaceId, id);
  return (draft: PurchaseBillDraft.ofDetail(bill, businessCurrency: space, exchangeRate: rate?.entry), orderId: orderId);
}

/// The entries of the form. Tells its listeners when a choice changes what the page shows.
class PurchaseBillEntry extends ChangeNotifier {
  /// An empty bill of today, one with what the bank line of [proposal] says, or the draft [saved] with everything it holds.
  /// [orderText] names an order, for a bill whose lines the order does not give.
  PurchaseBillEntry(this._ref, this.workspaceId, {required this.orderText, this.proposal, this.saved}) {
    if (saved case (:final draft, :final orderId)) {
      supplierId = draft.supplierId;
      this.orderId = orderId;
      categoryId = draft.categoryId;
      reference.text = draft.reference;
      money = (currency: draft.currency, rate: draft.exchangeRate);
      invoiceDate = (date: draft.originalDate, problem: null);
      _due = BillDue.typed(draft.dueOn);
      dueDate = (date: draft.dueOn, problem: null);
      if (draft.lines.isNotEmpty) _gone.addAll(lines.replaceUntouched([for (final l in draft.lines) BillLineEntry.ofSaved(l)]));
    } else if (proposal case final p?) {
      lines.all.first.propose(cents: p.grossCents, text: p.description);
      invoiceDate = (date: p.day, problem: null);
    }
    for (final l in lines.all) {
      l.item.addListener(_itemChanged);
    }
  }

  final WidgetRef _ref;
  final String workspaceId;
  final String Function(PurchaseOrder order) orderText;
  final BankBillProposal? proposal;

  /// The draft being changed; null for a new bill.
  final SavedBill? saved;

  final reference = TextEditingController();
  final lines = BillLines();
  String? supplierId;

  /// The order the bill charges, when one is picked.
  String? orderId;
  String? categoryId;
  PurchaseCurrencyChoice money = (currency: null, rate: null);
  late DateRead invoiceDate = (date: SupplierOrderDefaults.today(_ref), problem: null);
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
    if (proposal case final p?) reads(_findSupplier(p));
  }

  /// Picks the one supplier the payee of [p] names.
  Future<void> _findSupplier(BankBillProposal p) async {
    try {
      final all = await _ref.read(suppliersAsSentProvider(workspaceId).future);
      final id = p.supplierAmong([for (final s in all) if (s.isActive) (id: s.id, name: s.name)]);
      if (!_disposed && id != null && supplierId == null) pickSupplier(id);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the supplier of the bank line was not proposed', error: e, stackTrace: st);
    }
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
      if (invoiceDate.problem != null || invoiceDate.date == null) (field: 'invoiceDate', label: l10n.purchasesInvoiceDate),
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

  /// The bill as it is sent, once [problems] names nothing.
  PurchaseBillDraft draft(AppFormat format) => PurchaseBillDraft.withLines(
    lines: entered(format),
    purchaseId: saved?.draft.purchaseId,
    expectedRevision: saved?.draft.expectedRevision ?? 0,
    supplierId: supplierId,
    reference: reference.text.trim(),
    originalDate: invoiceDate.date,
    dueOn: dueDate.date,
    currency: money.currency,
    exchangeRate: money.rate,
    sourceBankLineId: proposal?.lineId,
    categoryId: categoryId,
  );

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
    reads(_proposeDue());
  }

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
          l
            ..purpose = start.purpose
            ..isService = start.isService;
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
