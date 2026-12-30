// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What of a project of the Demo goes on an invoice, by the rules of the server's `project_invoice_entries`: which time
// and sales are ready, one sales draft of the chosen ones, one bill draft for each supplier, what is not billable, the
// goods of a sale, and when a project may be closed.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies, ExactDecimal, ExactQuantity;

import '../../codes/dk_code.dart';
import '../../failure/app_failure.dart';
import '../../format/decimal_input.dart';
import 'demo_project_overview.dart';
import 'demo_project_team.dart';
import 'money/demo_standalone_invoice_commands.dart';
import 'money/standalone/demo_standalone_domain.dart';
import 'purchases/demo_purchases_domain.dart';

/// One JSON object of the projects door.
typedef DemoProjectRow = Map<String, Object?>;

/// Where the documents of a project are made, the VAT a supplier's bill states, whether the person manages purchases and
/// so may bill the work of a supplier, and the currency of the business when it is known.
typedef DemoProjectDocuments = ({
  StandaloneInvoiceCommands Function() sales,
  PurchaseRepository Function() purchases,
  double vatPercent,
  bool buys,
  String? currency,
});

/// The requests carried out, by operation and id: what each one held, the draft it made and the bills beside it.
typedef DemoProjectRequests = Map<String, ({String content, String? draft, List<String> bills})>;

/// The operations a closed project refuses.
const _asksOpenProject = {'add', 'convert', 'rate', 'invoice', 'bill'};

/// The most lines one invoice of a project takes, and the most a supplier's bill does, as on the server.
const _mostInvoiced = 100, _mostBilled = 200;

/// Refuses [op] with [data] on a closed [project], unless it is a request that was answered before ([answered]): that one
/// gets its answer again.
void demoCheckProjectOpen(DemoProjectRow project, String op, DemoProjectRow data, {required bool answered}) {
  if (project['closed_on'] == null || answered) return;
  if (_asksOpenProject.contains(op) || op == 'set_billable' && data['billable'] == true) {
    throw demoProjectRefused('project', 'closed');
  }
}

/// What the door's list says of how far the entry [e] is: its state, and no draft for one that stands on none any more.
DemoProjectRow demoProjectStateShown(DemoProjectRow e, StandaloneInvoiceCommands Function() sales) =>
    switch (demoProjectEntryState(e, sales)) {
      null => const {},
      final state && (demoEntryReady || demoEntryNotBillable) => {'state': state, 'invoice': null},
      final state => {'state': state},
    };

/// What a sale may say of its goods.
const _goodsFields = ['quantity', 'unit', 'item', 'variant'];

/// The most a sale's quantity may be, how many decimals it has, and how long the name of its unit is, as on the server.
const _largestQuantity = 999999999999, _quantityDecimals = 6, _longestUnit = 20;

/// Refuses what the new entry [data] says of its goods where the server does: only a sale has any, its item is one of the
/// business's [goods], and its quantity a positive number an invoice line can hold.
void demoCheckGoods(DemoProjectRow data, DemoInvoiceGoods? Function() goods) {
  final said = _goodsFields.where((f) => data[f] != null);
  if (data['kind'] != 'Sale' && said.isNotEmpty) throw demoProjectRefused(said.first, 'unexpected');
  final unit = (data['unit'] as String?)?.trim();
  if ((unit?.length ?? 0) > _longestUnit) throw demoProjectRefused('unit', 'too_long');
  if (data['item'] case final String item) {
    final kept = goods();
    if (kept == null) throw demoProjectRefused('item', 'goods_off');
    if (!kept.sells(item)) throw demoProjectRefused('item', 'unknown');
    // the items of the Demo's ledger have no variants
    if (data['variant'] != null) throw demoProjectRefused('variant', 'unknown');
    if (unit != null && unit.isNotEmpty && kept.inInventoryUnit(item, unit, ExactQuantity.parse('1')) == null) {
      throw demoProjectRefused('unit', 'unknown');
    }
  } else if (data['variant'] != null) {
    throw demoProjectRefused('item', 'missing');
  }
  if (data['quantity'] case final quantity?) _checkQuantity('$quantity');
}

/// Refuses the [quantity] of a sale that is not positive, too large or finer than an invoice line holds.
void _checkQuantity(String quantity) {
  final read = num.parse(quantity);
  if (read <= 0) throw demoProjectRefused('quantity', 'not_positive');
  if (read > _largestQuantity) throw demoProjectRefused('quantity', 'too_large');
  if (ExactDecimal.parse(withoutEmptyDecimals(quantity)).scale > _quantityDecimals) {
    throw demoProjectRefused('quantity', 'precision', digits: _quantityDecimals);
  }
}

/// The goods of the new entry [data] as the book keeps them: the quantity is a number, and an item brings its own unit
/// when none was sent.
DemoProjectRow demoGoodsKept(DemoProjectRow data, DemoInvoiceGoods? Function() goods) {
  final unit = (data['unit'] as String?)?.trim();
  return {
    if (data['quantity'] case final quantity?) 'quantity': num.parse('$quantity'),
    'unit': unit != null && unit.isNotEmpty
        ? unit
        : switch (data['item']) {
            final String item => goods()?.unitOf(item),
            _ => null,
          },
  };
}

/// Makes the documents of one project of the Demo, and says what of it is still to be invoiced.
class DemoProjectInvoicing {
  /// The [_project] of the business [_w] with its entries [_work]; its documents are made in [_documents].
  const DemoProjectInvoicing(this._w, this._project, this._work, this._documents);

  final String _w;
  final DemoProjectRow _project;
  final List<DemoProjectRow> _work;
  final DemoProjectDocuments _documents;

  /// How far the entry [e] is; null for one that is neither time nor a sale.
  String? stateOf(DemoProjectRow e) => demoProjectEntryState(e, _documents.sales);

  /// The draft of the chosen entries of [data], or of what is ready, under its request: made once and kept in [asked],
  /// and answered as it stands when asked again.
  Future<DemoProjectRow> invoice(DemoProjectRow data, DemoProjectRequests asked) async {
    // the same choice is the same request, in whatever order it was sent
    final chosen = switch (data['entries']) {
      final List<Object?> ids => {...ids.cast<String>()}.toList()..sort(),
      _ => null,
    };
    final request = 'invoice:${data['request_id']}';
    final content = '${_project['id']}${chosen == null ? '' : ':${chosen.join(',')}'}';
    if (asked[request] case final before?) {
      if (before.content != content) {
        throw const Refusal(code: DkCode.dkg30, message: 'this id was used for another invoice');
      }
      return {...draft(before.draft), if (_documents.buys) 'bills': before.bills, 'replayed': true};
    }
    final work = chosen == null ? _ready() : _chosen(chosen);
    if (work.isEmpty) throw demoProjectRefused('entries', 'none_open');
    final made = await _sell(work);
    final billed = _documents.buys && data['bills'] != false;
    final bills = billed ? await _buy(work, joining: true) : const <String>[];
    if (data['request_id'] != null) asked[request] = (content: content, draft: made, bills: bills);
    return {...draft(made), if (_documents.buys) 'bills': bills};
  }

  /// Makes what is missing of the documents of the one entry [e]: the sales draft while it is ready, and its supplier's
  /// bill.
  Future<void> bill(DemoProjectRow e) async {
    if (stateOf(e) == demoEntryReady) await _sell([e]);
    if (_documents.buys) await _buy([e], joining: false);
  }

  /// The sales draft [id] as it stands now, in the words the invoice editor reads; one that is gone is refused.
  DemoProjectRow draft(String? id) {
    final commands = _documents.sales();
    if (commands is! DemoStandaloneInvoiceCommands) throw StateError('Unknown action');
    final d = commands.drafts[id];
    if (d == null) throw demoProjectRefused('draft', 'unknown');
    return {
      'issued': d.invoiceId,
      'draft_id': id,
      'customer': d.draft.subjectMemberId,
      'day': d.draft.serviceDay,
      'due': d.draft.dueDay,
      'order': d.draft.purchaseOrder,
      'reference': d.draft.buyerReference,
      'revision': d.revision,
      'lines': d.draft.linesWire(),
    };
  }

  /// Says of [e] whether it is billable, as [data] does; whether it was so already. Work on a document is refused. Time
  /// without a price takes the one of [data] when it becomes billable; the price an entry has is not changed.
  bool setBillable(DemoProjectRow e, DemoProjectRow data) {
    final state = stateOf(e), billable = data['billable'] as bool?;
    if (state == null) throw demoProjectRefused('id', 'not_billable_kind');
    if (billable == null) throw demoProjectRefused('billable', 'missing');
    final billed = (e['billable'] ?? true) == true, stands = e['sell'] as num?;
    final asked = data['sell'] == null ? null : num.parse('${data['sell']}');
    if (asked != null && (!billable || stands != null && (!billed || stands != asked))) {
      throw demoProjectRefused('sell', 'unexpected');
    }
    if (billed == billable) return true;
    if (state != demoEntryReady && state != demoEntryNotBillable) {
      throw demoProjectRefused('id', 'not_ready', more: {'state': state});
    }
    if (stands == null) {
      if (asked == null) throw demoProjectRefused('sell', 'missing');
      if (asked <= 0) throw demoProjectRefused('sell', 'not_positive');
      e['sell'] = asked;
    }
    e['billable'] = billable;
    return false;
  }

  /// Closes the project on the day of [data], or on [today]; whether it was closed already, so that its first day stays.
  /// Refused with the counts while work is ready or on a draft, times of members wait or [milestones] wait for the customer.
  bool close(DemoProjectRow data, String today, {int awaiting = 0, int milestones = 0}) {
    if (_project['closed_on'] != null) return true;
    final day = data['day'] as String? ?? today;
    if (day.compareTo(today) > 0) throw demoProjectRefused('day', 'in_future');
    final states = [for (final e in _work) stateOf(e)];
    final ready = states.where((s) => s == demoEntryReady).length;
    final inReview = states.where((s) => s == demoEntryInReview).length;
    if (ready + inReview + awaiting + milestones > 0) {
      throw demoProjectRefused(
        'project',
        'open_work',
        more: {
          'ready': ready,
          'in_review': inReview,
          'awaiting': awaiting,
          if (milestones > 0) 'milestones': milestones,
        },
      );
    }
    _project['closed_on'] = day;
    return false;
  }

  /// Opens the project again; whether it was open already.
  bool reopen() {
    if (_project['closed_on'] == null) return true;
    _project['closed_on'] = null;
    return false;
  }

  /// What is ready and the person may bill, by day: as much as one invoice takes.
  List<DemoProjectRow> _ready() {
    final open = [
      for (final e in _work)
        if (stateOf(e) == demoEntryReady && (_documents.buys || e['supplier'] == null)) e,
    ]..sort((a, b) => _byText(a, b, const ['day', 'id']));
    return open.take(_mostInvoiced).toList();
  }

  /// The entries of [ids], every one of them ready; else all that are not are refused together. Who does not manage
  /// purchases learns of a supplier's work that it is one, not how far it is.
  List<DemoProjectRow> _chosen(List<String> ids) {
    if (ids.length > _mostInvoiced) {
      throw demoProjectRefused('entries', 'too_many', more: {'most': _mostInvoiced});
    }
    final held = {for (final e in _work) e['id']: e};
    final wrong = <DemoProjectRow>[];
    for (final id in ids) {
      final e = held[id], state = e == null ? null : stateOf(e);
      final word = state == null || e == null
          ? 'unknown'
          : e['supplier'] != null && !_documents.buys
          ? 'supplier'
          : state;
      if (word == demoEntryReady) continue;
      final documented = word == demoEntryInReview || word == demoEntryInvoiced;
      wrong.add({'id': id, 'state': word, if (documented) 'draft': e?['invoice']});
    }
    if (wrong.isNotEmpty) throw demoProjectRefused('entries', 'not_ready', more: {'entries': wrong});
    return [for (final id in ids) held[id]!];
  }

  /// Puts [work] on one sales draft of its last day and answers its id: the time first, then the sales. Each entry keeps
  /// which line is its own.
  Future<String> _sell(List<DemoProjectRow> work) async {
    final last = DateTime.parse(work.map((e) => e['day']! as String).reduce((a, b) => a.compareTo(b) >= 0 ? a : b));
    final saved = await _documents.sales().saveDraft(
      workspaceId: _w,
      draft: StandaloneDraft(
        subjectMemberId: _project['customer']! as String,
        serviceDate: last,
        dueOn: last,
        lines: [for (final e in _inOrder(work)) _line(e)],
      ),
    );
    for (final e in work) {
      e['invoice'] = saved.draftId;
      e['invoice_line'] = _lineIdOf(e);
    }
    return saved.draftId;
  }

  /// The id of the line of [e] on its draft.
  static String _lineIdOf(DemoProjectRow e) => 'project-line-${e['id']}';

  /// What a line of [e] is called on every document.
  String _descriptionOf(DemoProjectRow e) => '${_project['title']} · ${e['label']}';

  /// The line [e] is on a sales draft.
  StandaloneLine _line(DemoProjectRow e) {
    final (code, label, unEce) = switch ((e['kind'], e['unit'])) {
      ('Time', _) => ('hour', 'h', 'HUR'),
      (_, null || 'piece') => ('piece', 'pc', 'C62'),
      (_, final unit) => ('$unit', '$unit', ''),
    };
    return StandaloneLine(
      lineId: _lineIdOf(e),
      description: _descriptionOf(e),
      quantity: demoProjectQuantity(e),
      unitCode: code,
      unitLabel: label,
      unEceCode: unEce,
      unitPrice: '${e['sell']}',
      supply: e['item'] == null ? _project['supply'] as String? ?? 'general' : 'goods',
      itemId: e['item'] as String?,
      variantId: e['variant'] as String?,
      vatRateId: _project['vat_rate_id'] as String?,
    ).withPlace(_project['place_country'] as String?, owes: _project['place_vat_reviewed'] == true);
  }

  /// Puts the suppliers' part of [work] that has no bill yet on one bill draft for each supplier, a line each, and answers
  /// the ids of those bills. [joining] adds to the supplier's open draft of this project, if there is one.
  Future<List<String>> _buy(List<DemoProjectRow> work, {required bool joining}) async {
    final bySupplier = <String, List<DemoProjectRow>>{};
    for (final e in _inOrder(work)) {
      if (e['supplier'] case final String supplier when e['bill'] == null) (bySupplier[supplier] ??= []).add(e);
    }
    final bills = <String>[];
    for (final supplier in bySupplier.keys.toList()..sort()) {
      final entries = bySupplier[supplier]!;
      final open = joining ? await _openBill(supplier, entries.length) : null;
      final bill = await _documents.purchases().saveDraft(
        _w,
        entries.map((e) => e['id']).join('+'),
        PurchaseBillDraft.withLines(
          supplierId: supplier,
          purchaseId: open?.purchaseId,
          expectedRevision: open?.expectedRevision ?? 0,
          reference: open?.reference ?? '',
          originalDate: open?.originalDate,
          receivedOn: open?.receivedOn,
          dueOn: open?.dueOn,
          categoryId: open?.categoryId,
          lines: [...?open?.lines, for (final e in entries) _billLine(e)],
        ),
      );
      for (final e in entries) {
        e['bill'] = bill;
      }
      bills.add(bill);
    }
    return bills;
  }

  /// The open bill draft of [supplier] with work of this project that has room for [adding] lines more; null without one.
  /// One in another currency is not ours to add to.
  Future<PurchaseBillDraft?> _openBill(String supplier, int adding) async {
    final known = {
      for (final e in _work)
        if (e['supplier'] == supplier) ?e['bill'],
    };
    if (known.isEmpty) return null;
    final purchases = _documents.purchases();
    for (final p in await purchases.fetchPurchases(_w)) {
      if (!known.contains(p.id) || p.state != PurchaseState.draft) continue;
      final held = PurchaseBillDraft.ofDetail(
        await purchases.fetchDetail(_w, p.id),
        businessCurrency: _documents.currency ?? p.currency,
      );
      if (held.currency == null && held.lines.length + adding <= _mostBilled) return held;
    }
    return null;
  }

  /// The line [e] is on its supplier's bill: a cost before VAT states its VAT, a cost with VAT is the bill's own amount.
  PurchaseLineDraft _billLine(DemoProjectRow e) {
    final net = e['cost_net'] != null, rate = _documents.vatPercent;
    final asked = demoProjectAmount(e, net ? 'cost_net' : 'cost', _decimals);
    final tax = !net || rate == 0 ? null : (asked * rate / 100).round();
    return PurchaseLineDraft(grossCents: asked + (tax ?? 0), taxCents: tax, description: _descriptionOf(e));
  }

  /// The decimals of the business's currency; two while it is not known.
  int get _decimals => switch (_documents.currency) {
    final code? => Currencies.minorDigits(code),
    null => 2,
  };

  /// [work] as documents list it: the time first, then the sales, each as it was done.
  static List<DemoProjectRow> _inOrder(List<DemoProjectRow> work) => [...work]
    ..sort((a, b) {
      final kind = '${b['kind']}'.compareTo('${a['kind']}');
      if (kind != 0) return kind;
      final day = _byText(a, b, const ['day']);
      if (day != 0) return day;
      final time = switch ((a['at_time'], b['at_time'])) {
        (final String x, final String y) => DateTime.parse(x).compareTo(DateTime.parse(y)),
        (null, null) => 0,
        (null, _) => 1,
        _ => -1,
      };
      return time != 0 ? time : _byText(a, b, const ['id']);
    });

  /// Compares [a] and [b] as text by the first of [keys] in which they differ.
  static int _byText(DemoProjectRow a, DemoProjectRow b, List<String> keys) =>
      keys.map((k) => '${a[k]}'.compareTo('${b[k]}')).firstWhere((c) => c != 0, orElse: () => 0);
}
