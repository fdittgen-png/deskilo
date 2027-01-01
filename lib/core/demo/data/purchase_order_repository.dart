// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3307 — the Demo's purchase orders, in memory, by the server's rules
// (0681): numbered per year, only a draft is edited, a request id replays
// its answer, a stale revision and an unknown supplier are refused, a
// received or cancelled order is final. Nothing leaves the device: an
// e-mail is simulated (0683's rules — the mail configured, a draft naming
// its recipient, one attempt that may have left, the same attempt id
// replayed) and recorded as accepted, the order sent by e-mail; an order
// whose e-mail may be on its way is frozen. A delivery
// follows 0684: only a sent or partly received order at its revision, no
// line beyond what was ordered, never dated after today.
import 'dart:convert';

import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/money/domain/purchase_order_receipt.dart';
import '../../codes/dk_code.dart';
import '../../codes/pg_code.dart';
import '../demo_table.dart';
import '../seed/demo_offer_domain.dart' show ServiceItem;
import '../seed/purchasing/demo_purchasing_domain.dart';
import 'purchases/demo_purchase_rules.dart' show demoFieldRefused, demoRefused;

/// What the purchase order [orderId] still brings of one item, in the line's own unit; [draft]: it is not ordered yet.
typedef DemoOpenOrderLine = ({
  String orderId,
  String itemId,
  String unit,
  ExactQuantity left,
  bool draft,
  DateTime? expectedOn,
});

/// A line of what is low, as a draft order takes it from the supplier's article.
typedef DemoReplenishedLine = ({
  String itemId,
  String? variantId,
  String description,
  String unit,
  ExactQuantity quantity,
  int unitPriceCents,
});

/// How the variants of an item are read: their names and whether they are in use.
typedef DemoVariantsOf =
    Future<List<({String id, String label, bool active})>> Function(String workspaceId, String itemId);

class FakePurchaseOrderRepository implements PurchaseOrderRepository {
  FakePurchaseOrderRepository({
    required this.suppliers,
    required this.services,
    required this.now,
    this.currency = 'EUR',
  });

  /// #4964 -- the bills [billOrders] files under an order, read at each call from the space's purchase documents.
  List<MatchBill> Function(Map<String, String> billOrders, String orderId)? orderBills;

  /// #5002 -- the next number of the space's purchase-order series (`demoDrawNumber`), drawn when a draft is sent;
  /// unset (the money-less tests), an order shows its own reference.
  String Function(String journal)? drawNumber;

  /// Where a mail to a supplier's address goes now: from the test side to the signed-in person. Unset: to the supplier.
  String Function(String address)? mailGoesTo;

  /// The variants of an item with their names and whether they are in use. Unset, a line keeps the variant it names, without a name.
  DemoVariantsOf? variantsOf;

  /// Whether a project of the business is closed, by its id; null for one it does not have. Unset, there are no projects.
  bool? Function(String workspaceId, String projectId)? projectClosed;

  /// Whether who saves may read the project book, without which an order's project is not theirs to change.
  bool Function() readsProjects = () => true;

  /// The space's suppliers and catalogue, read at each call.
  final List<Supplier> Function() suppliers;
  final List<ServiceItem> Function() services;
  final DateTime Function() now;
  final String currency;

  final orders = DemoTable<PurchaseOrder>((o) => o.id);
  final sends = DemoTable<PurchaseOrderSend>((s) => s.id);
  final List<PurchaseOrderReceipt> receipts = [];

  /// What the draft, sent and partly received orders still bring: ordered less accepted and refused, and what is sent again for refused goods.
  Iterable<DemoOpenOrderLine> get openLines sync* {
    const open = {PurchaseOrderState.draft, PurchaseOrderState.sent, PurchaseOrderState.partlyReceived};
    for (final o in orders.where((o) => open.contains(o.state))) {
      for (final l in o.lines) {
        final left = l.remaining;
        if (l.serviceId case final item? when left > ExactQuantity.zero) {
          yield (
            orderId: o.id,
            itemId: item,
            unit: l.unit,
            left: left,
            draft: o.state == PurchaseOrderState.draft,
            expectedOn: o.expectedDayOf(l),
          );
        }
      }
    }
  }

  /// The supplier the business last ordered [itemId] from; null when it never did.
  ({String id, String name})? lastSupplierOf(String itemId) {
    final last = orders.where((o) => o.lines.any((l) => l.serviceId == itemId)).lastOrNull;
    return last == null ? null : (id: last.supplierId, name: last.supplierName);
  }

  /// Saves the draft order of what is low from [supplierId], expected [leadDays] from today, once per request.
  Future<({String id, String number})> saveReplenishment(
    String workspaceId,
    String requestId, {
    required String supplierId,
    required List<DemoReplenishedLine> lines,
    required int leadDays,
  }) async {
    final today = now();
    final saved = await save(
      workspaceId,
      requestId,
      PurchaseOrderDraft(
        supplierId: supplierId,
        expectedOn: DateTime(today.year, today.month, today.day + leadDays),
        lines: [
          for (final l in lines)
            PurchaseOrderLineDraft(
              serviceId: l.itemId,
              variantId: l.variantId,
              saysVariant: l.variantId != null,
              description: l.description,
              quantity: double.parse(l.quantity.text),
              unit: l.unit,
              unitPriceCents: l.unitPriceCents,
            ),
        ],
      ),
    );
    return (id: saved.id, number: saved.reference);
  }

  /// The order each draft bill names (#3307), by the bill's id.
  final Map<String, String> billOrders = {};

  /// How the Demo space e-mails its orders; null until configured. The
  /// Demo keeps no key: it only knows one was given.
  PurchaseOrderMailSettings? mail;
  final Map<String, PurchaseOrder> _requests = {};

  /// The server's refusal of a closing, or of a command on a closed order, for [reason].
  static PostgrestException _restRefused(String reason) => PostgrestException(
    message: 'the rest is not closed, or the order is closed: $reason',
    code: DkCode.dkg32,
    details: jsonEncode({'reason': reason}),
  );

  static PostgrestException _refused(String message, [String code = PgCode.invalidParameterValue]) =>
      PostgrestException(message: message, code: code);

  @override
  Future<List<PurchaseOrder>> fetchOrders(String workspaceId) async =>
      [...orders]..sort((a, b) => compareDocumentNumbers(b.reference, a.reference));

  int _index(String id) => orders.indexOfId(id);

  /// 0681: an order whose e-mail may be on its way is not edited, marked
  /// sent or cancelled.
  void _noSendInFlight(String orderId) {
    if (sends.any(
      (s) =>
          s.orderId == orderId &&
          (s.state == PurchaseOrderSendState.pending ||
              s.state == PurchaseOrderSendState.unconfirmed),
    )) {
      throw _refused('an e-mail of this order may be on its way', PgCode.objectNotInPrerequisiteState);
    }
  }

  /// Told when an order was cancelled or its rest closed, with the reason: the business it is shared with is asked to follow.
  Future<void> Function(String workspaceId, String orderId, String reason)? onEnded;

  /// Told when a draft was sent to its supplier: a linked one may have said already when it ships.
  Future<void> Function(String workspaceId)? onSent;

  /// Tells [onSent] that the order [orderId] of [workspaceId] was sent, and answers it as it stands after that.
  Future<PurchaseOrder> _sent(String workspaceId, String orderId) async {
    await onSent?.call(workspaceId);
    return orders[_index(orderId)];
  }

  /// Writes the days the linked seller says into the order [orderId]: [day] for the order and those of its [lines] by their
  /// number, none where it said none. The day wanted and the revision stay. An order that takes no goods any more takes no
  /// day either.
  void sellerShips(String orderId, DateTime? day, Map<int, DateTime> lines) {
    final i = _index(orderId);
    if (!const {PurchaseOrderState.sent, PurchaseOrderState.partlyReceived}.contains(orders[i].state)) return;
    orders[i] = _with(
      orders[i],
      days: (wanted: orders[i].expectedOn, ships: day, told: true),
      lines: [for (final l in orders[i].lines) _lineWith(l, ships: (on: lines[l.lineNo]))],
    );
  }

  /// [l] with the day its seller [ships] it, where one is given, and with what [arrived] and was [rejected] now added; [replaced] is how much of
  /// what was refused comes again.
  PurchaseOrderLine _lineWith(
    PurchaseOrderLine l, {
    ({DateTime? on})? ships,
    ExactQuantity? arrived,
    ExactQuantity? rejected,
    ExactQuantity? replaced,
  }) => PurchaseOrderLine(
    lineNo: l.lineNo,
    serviceId: l.serviceId,
    variantId: l.variantId,
    variant: l.variant,
    description: l.description,
    quantity: l.quantity,
    unit: l.unit,
    unitPriceCents: l.unitPriceCents,
    priceGross: l.priceGross,
    vatRatePercent: l.vatRatePercent,
    vatRateId: l.vatRateId,
    sellerShipsOn: ships == null ? l.sellerShipsOn : ships.on,
    severalCodes: l.severalCodes,
    // #4963: exactly what was checked, added as the server's numeric adds it
    receivedQuantity: l.receivedQuantity + (arrived ?? ExactQuantity.zero),
    rejectedQuantity: l.rejectedQuantity + (rejected ?? ExactQuantity.zero),
    replacedQuantity: replaced ?? l.replacedQuantity,
  );

  /// Writes the [lines] and the day both linked businesses agreed on into the order [orderId]; its state follows from what
  /// arrived of them.
  void agreed(String orderId, List<PurchaseOrderLine> lines, {required DateTime? expectedOn}) {
    final i = _index(orderId);
    final o = orders[i];
    final arrived = lines.any((l) => !l.receivedQuantity.isZero);
    orders[i] = _with(
      o,
      lines: lines,
      days: (wanted: expectedOn, ships: o.sellerShipsOn, told: false),
      state: switch (o.state) {
        PurchaseOrderState.draft => PurchaseOrderState.draft,
        _ when lines.every((l) => l.receivedQuantity >= l.ordered) => PurchaseOrderState.received,
        _ => arrived ? PurchaseOrderState.partlyReceived : PurchaseOrderState.sent,
      },
    );
  }

  /// [o] with what is given here in place of its own, as its next revision; [days] that the seller told are none.
  PurchaseOrder _with(
    PurchaseOrder o, {
    ({DateTime? wanted, DateTime? ships, bool told})? days,
    PurchaseOrderState? state,
    ({DateTime at, String via})? sent,
    String? reason,
    List<PurchaseOrderLine>? lines,
  }) => PurchaseOrder(
    id: o.id,
    reference: o.reference,
    supplierId: o.supplierId,
    supplierName: o.supplierName,
    state: state ?? o.state,
    currency: o.currency,
    revision: days?.told ?? false ? o.revision : o.revision + 1,
    lines: lines ?? o.lines,
    expectedOn: days == null ? o.expectedOn : days.wanted,
    sellerShipsOn: days == null ? o.sellerShipsOn : days.ships,
    note: o.note,
    recipientEmail: o.recipientEmail,
    sentAt: sent?.at ?? o.sentAt,
    sentVia: sent?.via ?? o.sentVia,
    cancelledAt: state == PurchaseOrderState.cancelled ? now() : o.cancelledAt,
    // the reason belongs to the state it brings
    cancelReason: state == PurchaseOrderState.cancelled ? reason ?? '' : o.cancelReason,
    closeReason: state == PurchaseOrderState.closed ? reason ?? '' : o.closeReason,
    createdAt: o.createdAt,
    projectId: o.projectId,
    // #5002 -- as the server's trigger: a draft leaving for its supplier takes the next number of its series
    documentNumber: o.documentNumber ??
        (o.state == PurchaseOrderState.draft && state != null && state != PurchaseOrderState.cancelled &&
                state != PurchaseOrderState.draft
            ? drawNumber?.call('purchase_order')
            : null),
  );

  /// The variant of each line of [draft], as the server settles it: one that is not of the item, or is out of use and not on the
  /// order [was] already, is refused; a line that says nothing of it keeps the one stored at its place for the same item.
  Future<List<({String id, String label, bool active})?>> _variantsFor(
    String workspaceId,
    PurchaseOrderDraft draft,
    PurchaseOrder? was,
  ) async {
    final out = <({String id, String label, bool active})?>[];
    for (final (i, l) in draft.lines.indexed) {
      final item = l.serviceId;
      final before = was != null && i < was.lines.length ? was.lines[i] : null;
      final stored = before?.serviceId == item ? before?.variantId : null;
      final id = l.saysVariant ? l.variantId : stored;
      if (item == null || id == null) {
        out.add(null);
        continue;
      }
      final known = variantsOf == null ? [(id: id, label: '', active: true)] : await variantsOf!(workspaceId, item);
      final found = known.where((v) => v.id == id).firstOrNull;
      if (found == null || !(found.active || (was?.lines.any((o) => o.variantId == id) ?? false))) {
        throw demoFieldRefused('lines[$i].variant_id', 'variant_unknown', 'the variant is not one of the item');
      }
      out.add(found);
    }
    return out;
  }

  @override
  Future<PurchaseOrder> save(
    String workspaceId,
    String requestId,
    PurchaseOrderDraft draft,
  ) async {
    if (_requests[requestId] case final done?) return done;
    if (requestId.isEmpty) throw demoFieldRefused('request_id', 'missing', 'an order and a request id are required');
    final supplier = suppliers()
        .where((s) => s.id == draft.supplierId && s.isActive)
        .firstOrNull;
    if (supplier == null) {
      throw demoFieldRefused('supplier_id', 'unknown', 'an order goes to an active supplier of the space');
    }
    final problems = draft.problems;
    if (problems.contains(PurchaseOrderProblem.recipientEmail)) {
      const said = 'the address the order is e-mailed to is not an e-mail address';
      throw demoFieldRefused('recipient_email', 'invalid', said);
    }
    if (problems.contains(PurchaseOrderProblem.noLines)) {
      throw demoFieldRefused('lines', 'count', 'an order has between 1 and 200 lines');
    }
    final was = draft.orderId == null ? null : _editable(draft.orderId!, draft.expectedRevision);
    final projectId = _projectOf(workspaceId, draft, was);
    _checkLines(draft);
    // what no field of the server's answer names, such as a VAT rate that was not decided
    if (problems.isNotEmpty) throw _refused('invalid purchase order');
    final variants = await _variantsFor(workspaceId, draft, was);
    final names = {for (final s in services()) s.id: s.name};
    final lines = [
      for (final (i, l) in draft.lines.indexed)
        PurchaseOrderLine(
          lineNo: i + 1,
          serviceId: l.serviceId,
          variantId: variants[i]?.id,
          variant: variants[i]?.label ?? '',
          description: l.description.trim().isEmpty
              ? (names[l.serviceId] ?? '')
              : l.description.trim(),
          quantity: l.quantity,
          unit: l.unit.trim(),
          unitPriceCents: l.unitPriceCents,
          priceGross: l.priceGross ?? _keepsGross(was, l),
          vatRatePercent: l.vatRatePercent,
          vatRateId: l.vatRateId,
        ),
    ];
    final PurchaseOrder saved;
    if (was != null) {
      saved = PurchaseOrder(
        id: was.id,
        reference: was.reference,
        supplierId: supplier.id,
        supplierName: supplier.name,
        state: was.state,
        currency: was.currency,
        revision: was.revision + 1,
        lines: lines,
        expectedOn: draft.expectedOn,
        note: draft.note.trim(),
        recipientEmail: draft.recipientEmail.trim(),
        createdAt: was.createdAt,
        projectId: projectId,
        sellerShipsOn: was.sellerShipsOn,
      );
      orders[_index(was.id)] = saved;
    } else {
      final year = now().year;
      final number =
          orders.where((o) => o.reference.startsWith('$year-')).length + 1;
      saved = PurchaseOrder(
        id: 'demo-order-${orders.length + 1}',
        reference: '$year-${number.toString().padLeft(4, '0')}',
        supplierId: supplier.id,
        supplierName: supplier.name,
        state: PurchaseOrderState.draft,
        currency: currency,
        revision: 1,
        lines: lines,
        expectedOn: draft.expectedOn,
        note: draft.note.trim(),
        recipientEmail: draft.recipientEmail.trim(),
        createdAt: now(),
        projectId: projectId,
      );
      orders.add(saved);
    }
    return _requests[requestId] = saved;
  }

  /// The draft [id] as it is changed from [revision]; refused as the server refuses an order that is gone, no draft any
  /// more, changed meanwhile or on its way by e-mail.
  PurchaseOrder _editable(String id, int revision) {
    final i = _index(id);
    if (i < 0) throw demoFieldRefused('order_id', 'unknown', 'unknown purchase order');
    final was = orders[i];
    if (was.state != PurchaseOrderState.draft) {
      throw demoRefused(DkCode.dkg32, 'only a draft purchase order is edited', {
        'reason': 'not_draft',
        // the server keeps the state of an order whose rest was closed
        'state': was.state == PurchaseOrderState.closed ? PurchaseOrderState.partlyReceived.wire : was.state.wire,
      });
    }
    if (was.revision != revision) throw _refused('stale revision', PgCode.serializationFailure);
    _noSendInFlight(was.id);
    return was;
  }

  /// The project the order names once [draft] is saved: the one it had, [was], where the draft says nothing of it or the
  /// same. Another is refused as the server refuses it.
  String? _projectOf(String workspaceId, PurchaseOrderDraft draft, PurchaseOrder? was) {
    final said = draft.project;
    if (said == null || said.id == was?.projectId) return was?.projectId;
    if (!readsProjects()) {
      const why = {'field': 'project_id', 'reason': 'project_book'};
      throw demoRefused(DkCode.dkn01, 'the project book is required', why);
    }
    final id = said.id;
    if (id == null) return null;
    final closed = projectClosed?.call(workspaceId, id);
    if (closed == null) throw demoFieldRefused('project_id', 'unknown', 'unknown project');
    if (closed) throw demoFieldRefused('project_id', 'closed', 'the project is closed');
    return id;
  }

  /// Whether [l], which says nothing of it, keeps the VAT in its price: a line of the order as it [was] has the same
  /// words, price and rate.
  static bool _keepsGross(PurchaseOrder? was, PurchaseOrderLineDraft l) =>
      was?.lines.any(
        (w) =>
            w.priceGross &&
            w.description == l.description.trim() &&
            w.unitPriceCents == l.unitPriceCents &&
            w.vatRatePercent == l.vatRatePercent,
      ) ??
      false;

  /// Refuses the first line of [draft] the server would not take, naming its field. An order book that was given no
  /// catalogue cannot tell which items exist and takes each as named.
  void _checkLines(PurchaseOrderDraft draft) {
    final items = {for (final s in services()) s.id};
    for (final (i, l) in draft.lines.indexed) {
      if (l.serviceId case final item? when items.isNotEmpty && !items.contains(item)) {
        throw demoFieldRefused('lines[$i].service_id', 'unknown', 'unknown item');
      }
      if (l.serviceId == null && l.description.trim().isEmpty) {
        throw demoFieldRefused('lines[$i].description', 'missing', 'a line names an item or describes what is ordered');
      }
      if (l.quantity <= 0) {
        throw demoFieldRefused('lines[$i].quantity', 'invalid', 'a line is ordered in a quantity above zero');
      }
      if (l.unitPriceCents < 0) {
        throw demoFieldRefused('lines[$i].unit_price_cents', 'missing', 'a line has a unit price');
      }
      if ((l.priceGross ?? false) && l.vatRatePercent == null) {
        const why = 'a price with VAT in it needs the rate of the line';
        throw demoFieldRefused('lines[$i].price_gross', 'unexpected', why);
      }
    }
  }

  @override
  Future<PurchaseOrder> markSent(String workspaceId, String orderId, int revision, String requestId) async {
    if (_requests[requestId] case final done?) return done;
    await _markSent(orderId, revision, requestId, 'print');
    return _requests[requestId] = await _sent(workspaceId, orderId);
  }

  /// Marks the draft [orderId] as sent through the link: the order an accepted quote of a linked business becomes.
  Future<PurchaseOrder> markSentByLink(String orderId, int revision, String requestId) =>
      _markSent(orderId, revision, requestId, 'linked');

  /// The order [orderId] is a draft again: its supplier on another server declined it, or it was taken back in time.
  void cameBack(String orderId) {
    final i = _index(orderId);
    if (i < 0 || orders[i].state != PurchaseOrderState.sent) return;
    orders[i] = _with(orders[i], state: PurchaseOrderState.draft);
  }

  /// The draft [orderId] at its [revision] is sent, [via] the way it went.
  Future<PurchaseOrder> _markSent(String orderId, int revision, String requestId, String via) async {
    if (_requests[requestId] case final done?) return done;
    final i = _index(orderId);
    if (i < 0) throw _refused('unknown purchase order');
    final o = orders[i];
    if (o.state != PurchaseOrderState.draft) {
      throw _refused('only a draft purchase order is sent');
    }
    if (o.revision != revision) throw _refused('stale revision', PgCode.serializationFailure);
    _noSendInFlight(o.id);
    return _requests[requestId] = orders[i] = _with(
      o,
      state: PurchaseOrderState.sent,
      sent: (at: now(), via: via),
    );
  }

  @override
  Future<PurchaseOrder> cancel(
    String workspaceId,
    String orderId,
    int revision,
    String reason,
    String requestId,
  ) async {
    if (_requests[requestId] case final done?) return done;
    if (reason.trim().isEmpty) throw _refused('a cancelled order says why');
    final i = _index(orderId);
    if (i < 0) throw _refused('unknown purchase order');
    final o = orders[i];
    if (o.state == PurchaseOrderState.closed) throw _restRefused(RestRefusalWords.closed);
    if (!o.state.open || o.state == PurchaseOrderState.received) {
      throw _refused('a ${o.state.wire} purchase order is not cancelled');
    }
    if (o.revision != revision) throw _refused('stale revision', PgCode.serializationFailure);
    _noSendInFlight(o.id);
    final done = _requests[requestId] = orders[i] = _with(
      o,
      state: PurchaseOrderState.cancelled,
      reason: reason.trim(),
    );
    await onEnded?.call(workspaceId, orderId, reason.trim());
    return done;
  }

  /// Closes the rest as the server does: once per request, only of an order of which a part was kept.
  @override
  Future<PurchaseOrder> closeRest(
    String workspaceId,
    String orderId,
    int revision,
    String reason,
    String requestId,
  ) async {
    if (_requests[requestId] case final done?) return done;
    if (reason.trim().isEmpty) throw _restRefused(RestRefusalWords.noReason);
    final i = _index(orderId);
    if (i < 0) throw _restRefused(RestRefusalWords.unknown);
    final o = orders[i];
    if (!o.restClosable) {
      throw _restRefused(switch (o.state) {
        PurchaseOrderState.closed => RestRefusalWords.closed,
        PurchaseOrderState.received => RestRefusalWords.nothingLeft,
        PurchaseOrderState.cancelled => RestRefusalWords.cancelled,
        _ => RestRefusalWords.nothingReceived,
      });
    }
    if (o.revision != revision) throw _refused('stale revision', PgCode.serializationFailure);
    _noSendInFlight(o.id);
    final done = _requests[requestId] = orders[i] = _with(o, state: PurchaseOrderState.closed, reason: reason.trim());
    await onEnded?.call(workspaceId, orderId, reason.trim());
    return done;
  }

  /// Whether the supplier of an order says itself which refused goods it sends again, as a linked one does. Unset, none does.
  Future<bool> Function(String orderId)? supplierSays;

  /// Told when goods of the lines of an order were booked, accepted or refused. Unset, nobody is told.
  Future<void> Function(String orderId, Iterable<int> lines)? onBooked;

  /// Refuses what the buyer says of [orderId] when its supplier says it itself.
  Future<void> _refuseLinked(String orderId) async {
    if (!await (supplierSays?.call(orderId) ?? Future.value(false))) return;
    throw demoRefused(DkCode.dkg32, 'the supplier says itself which refused goods it sends again', {
      'reason': 'linked',
    });
  }

  /// The linked seller sends the quantities [again], by line, for what was refused on [orderId]: they are open on the order.
  /// An order that is closed or cancelled stays as it is.
  void sellerSendsAgain(String orderId, Map<int, ExactQuantity> again) {
    final o = orders.byId(orderId);
    const arrived = {PurchaseOrderState.partlyReceived, PurchaseOrderState.received};
    if (o == null || !arrived.contains(o.state)) return;
    if (o.lines.every((l) => (again[l.lineNo] ?? l.replacedQuantity) == l.replacedQuantity)) return;
    final lines = [for (final l in o.lines) _lineWith(l, replaced: again[l.lineNo])];
    orders[_index(orderId)] = _with(
      o,
      days: (wanted: o.expectedOn, ships: o.sellerShipsOn, told: true),
      lines: lines,
      state: _arrivalOf(lines),
    );
  }

  /// Says how much of the refused goods comes again as the server does: once per request, no more than was refused and no less
  /// than already arrived in their place.
  @override
  Future<PurchaseOrder> goodsAgain(
    String workspaceId,
    String orderId,
    int lineNo,
    ExactQuantity quantity,
    String requestId,
  ) async {
    if (_requests[requestId] case final done?) return done;
    final i = _index(orderId);
    if (i < 0) throw _restRefused(RestRefusalWords.unknown);
    final o = orders[i];
    if (o.state == PurchaseOrderState.closed) throw _restRefused(RestRefusalWords.closed);
    if (o.state == PurchaseOrderState.cancelled) throw _restRefused(RestRefusalWords.cancelled);
    if (o.state == PurchaseOrderState.draft) throw _refused('only a sent order receives its goods');
    await _refuseLinked(orderId);
    final line = o.lines.where((l) => l.lineNo == lineNo).firstOrNull;
    if (line == null || quantity.isNegative || quantity > line.rejectedQuantity) {
      throw _refused('no more comes again than was refused', DkCode.dkx12);
    }
    if (line.receivedQuantity + line.rejectedQuantity - quantity > line.ordered) {
      throw demoRefused(DkCode.dkx12, 'others already arrived in their place', {
        'line_no': lineNo,
        'problem': 'came_again',
      });
    }
    final lines = [for (final l in o.lines) if (l.lineNo == lineNo) _lineWith(l, replaced: quantity) else l];
    return _requests[requestId] = orders[i] = _with(o, lines: lines, state: _arrivalOf(lines));
  }

  /// How far the goods of [lines] arrived: complete once nothing of them is to come.
  PurchaseOrderState _arrivalOf(List<PurchaseOrderLine> lines) =>
      lines.every((l) => l.remaining.isZero) ? PurchaseOrderState.received : PurchaseOrderState.partlyReceived;

  @override
  Future<List<PurchaseOrderSend>> fetchSends(String workspaceId) async =>
      sends.reversed.toList();

  @override
  Future<PurchaseOrderMailSettings?> fetchMailSettings(
    String workspaceId,
  ) async => mail;

  @override
  Future<PurchaseOrderMailSettings> saveMailSettings(
    String workspaceId,
    PurchaseOrderMailDraft draft,
  ) async {
    if (!draft.validFor(mail)) throw _refused('invalid mail settings');
    if (mail != null && mail!.revision != draft.revision) {
      throw _refused('stale revision', PgCode.serializationFailure);
    }
    return mail = PurchaseOrderMailSettings(
      senderEmail: draft.senderEmail.trim(),
      senderName: draft.senderName.trim(),
      hasApiKey: true,
      revision: (mail?.revision ?? 0) + 1,
    );
  }

  @override
  Future<PurchaseOrderSend> sendByEmail(
    String workspaceId,
    PurchaseOrder order,
    String attemptId,
    PurchaseOrderMail mail,
  ) async {
    if (sends.byId(attemptId) case final done?) {
      return done;
    }
    final i = _index(order.id);
    if (i < 0) throw _refused('unknown purchase order');
    final o = orders[i];
    if (o.state != PurchaseOrderState.draft) {
      throw _refused('only a draft purchase order is sent');
    }
    if (o.revision != order.revision) throw _refused('stale revision', PgCode.serializationFailure);
    if (!o.emailable) {
      throw _refused('the order names no address to e-mail it to');
    }
    if (this.mail?.hasApiKey != true) {
      throw _refused('this space has not configured how it e-mails its orders');
    }
    if (sends.any(
      (s) =>
          s.orderId == o.id &&
          (s.awaitsDecision || s.state == PurchaseOrderSendState.pending),
    )) {
      throw _refused(
        'an earlier send of this order has no confirmed outcome',
        PgCode.objectNotInPrerequisiteState,
      );
    }
    final send = PurchaseOrderSend(
      id: attemptId,
      orderId: o.id,
      state: PurchaseOrderSendState.accepted,
      recipient: mailGoesTo?.call(o.recipientEmail.trim()) ?? o.recipientEmail.trim(),
      providerId: 'demo-$attemptId',
      createdAt: now(),
    );
    sends.add(send);
    orders[i] = _with(
      o,
      state: PurchaseOrderState.sent,
      sent: (at: now(), via: 'email'),
    );
    await onSent?.call(workspaceId);
    return send;
  }

  @override
  Future<PurchaseOrderSend> resolveSend(
    String workspaceId,
    String attemptId, {
    required bool delivered,
  }) async {
    final i = sends.indexOfId(attemptId);
    if (i < 0) throw _refused('unknown send attempt');
    final s = sends[i];
    if (!s.awaitsDecision) {
      throw _refused('only an unconfirmed send is decided by hand');
    }
    final resolved = PurchaseOrderSend(
      id: s.id,
      orderId: s.orderId,
      state: delivered
          ? PurchaseOrderSendState.delivered
          : PurchaseOrderSendState.notDelivered,
      recipient: s.recipient,
      createdAt: s.createdAt,
    );
    sends[i] = resolved;
    final o = _index(s.orderId);
    if (delivered && o >= 0 && orders[o].state == PurchaseOrderState.draft) {
      orders[o] = _with(
        orders[o],
        state: PurchaseOrderState.sent,
        sent: (at: now(), via: 'email'),
      );
      await onSent?.call(workspaceId);
    }
    return resolved;
  }

  @override
  Future<List<PurchaseOrderReceipt>> fetchReceipts(String workspaceId) async =>
      [...receipts]..sort((a, b) => b.receivedOn.compareTo(a.receivedOn));

  @override
  Future<PurchaseOrder> recordReceipt(
    String workspaceId,
    String requestId,
    PurchaseOrderReceiptDraft draft,
  ) async {
    if (_requests[requestId] case final done?) return done;
    final i = _index(draft.order.id);
    if (i < 0) throw _refused('unknown purchase order');
    final o = orders[i];
    final problems = PurchaseOrderReceiptDraft(
      order: o,
      receivedOn: draft.receivedOn,
      quantities: draft.quantities,
      rejected: draft.rejected,
      note: draft.note,
    ).problemsOn(now());
    if (o.state == PurchaseOrderState.closed) throw _restRefused(RestRefusalWords.closed);
    if (problems.contains(PurchaseOrderReceiptProblem.notReceivable)) {
      throw _refused('only a sent order receives its goods');
    }
    // #4963: a quantity of a line the order does not have is refused, as the server refuses it
    if (problems.contains(PurchaseOrderReceiptProblem.unknownLine)) throw _refused('unknown order line');
    if (o.revision != draft.order.revision) {
      throw _refused('stale revision', PgCode.serializationFailure);
    }
    // #4968: a line's quantities and its rejection are refused as the server refuses them
    if (problems.isNotEmpty) throw _refused('invalid delivery', DkCode.dkx12);
    if (draft.rejected.values.any((r) => r.again ?? false)) await _refuseLinked(o.id);
    final lines = [
      for (final l in o.lines)
        _lineWith(
          l,
          arrived: draft.quantities[l.lineNo],
          rejected: draft.rejected[l.lineNo]?.quantity,
          replaced: switch (draft.rejected[l.lineNo]) {
            ReceiptRejection(again: true, :final quantity) => l.replacedQuantity + quantity,
            _ => null,
          },
        ),
    ];
    receipts.add(
      PurchaseOrderReceipt(
        id: 'demo-receipt-${receipts.length + 1}',
        orderId: o.id,
        receivedOn: DateTime.parse(isoDay(draft.receivedOn)),
        note: draft.note.trim(),
        lines: {
          for (final e in draft.toLines())
            e['line_no']! as int: ExactQuantity.parse(e['quantity']! as String),
        },
        rejected: {
          for (final e in draft.rejected.entries)
            if (e.value.quantity > ExactQuantity.zero) e.key: e.value,
        },
        lineIds: {
          for (final e in draft.toLines())
            e['line_no']! as int: 'demo-receipt-${receipts.length + 1}:${e['line_no']}',
        },
      ),
    );
    orders[i] = _with(o, lines: lines, state: _arrivalOf(lines));
    await onBooked?.call(o.id, {...draft.quantities.keys, ...draft.rejected.keys});
    return _requests[requestId] = orders[i];
  }

  @override
  Future<void> linkBill(
    String workspaceId,
    String purchaseId,
    String? orderId,
  ) async {
    if (orderId == null) {
      billOrders.remove(purchaseId);
      return;
    }
    final i = _index(orderId);
    if (i < 0) throw _refused('unknown purchase order');
    final state = orders[i].state;
    if (state == PurchaseOrderState.draft ||
        state == PurchaseOrderState.cancelled) {
      throw _refused('a bill charges an order that was sent');
    }
    billOrders[purchaseId] = orderId;
  }

  @override
  Future<String?> billOrderId(String workspaceId, String purchaseId) async => billOrders[purchaseId];

  @override
  Future<OrderBills?> fetchOrderBills(String workspaceId, String orderId) async {
    final i = _index(orderId);
    if (i < 0) return null;
    return OrderBills(
      order: orders[i],
      receipts: [for (final r in receipts) if (r.orderId == orderId) r],
      bills: orderBills?.call(billOrders, orderId) ?? const [],
    );
  }
}
