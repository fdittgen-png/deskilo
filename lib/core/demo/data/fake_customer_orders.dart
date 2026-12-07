// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- the in-memory sales orders the Demo and the widget tests read,
// with the server's own rules (1115): a draft has no amounts and no number, a
// confirmation freezes the revision and takes the next reference, an amendment
// is another revision, a stale version is refused, a confirmed order is
// cancelled with its reason and never deleted.
import '../../../features/money/domain/customer_order.dart';
import '../../../features/money/domain/standalone_invoice.dart';
import '../demo_table.dart';
import 'demo_frozen_lines.dart';

class FakeCustomerOrderRepository implements CustomerOrderRepository {
  FakeCustomerOrderRepository({this.mayIssue = _always, this.vatPercent = 20, this.currency = 'EUR', required this._clock});

  static bool _always() => true;

  /// Whether the signed-in person holds the right to issue invoices.
  bool Function() mayIssue;

  /// The Demo seller's one VAT rate.
  final int vatPercent;
  final String currency;
  final DateTime Function() _clock;

  final Map<String, DemoTable<_Order>> _byWorkspace = {};
  int _next = 1;
  int _reference = 1;
  int _line = 1;

  /// An error the next call raises, once.
  Object? failNext;

  /// The calls the screens made, for tests.
  final List<String> calls = [];

  DemoTable<_Order> _of(String workspaceId) =>
      _byWorkspace.putIfAbsent(workspaceId, () => DemoTable<_Order>((o) => o.id));

  void _check(String call, {bool write = false}) {
    calls.add(call);
    final failure = failNext;
    if (failure != null) {
      failNext = null;
      Error.throwWithStackTrace(failure, StackTrace.current);
    }
    if (write && !mayIssue()) throw const OrderRefusal(OrderRefusalKind.notAllowed);
  }

  _Order _find(String workspaceId, String id) =>
      _of(workspaceId).byId(id) ?? (throw const OrderRefusal(OrderRefusalKind.state));

  DateTime get _today {
    final now = _clock();
    return DateTime(now.year, now.month, now.day);
  }

  /// Seeds a draft (never confirmed) for [subjectId].
  void seedDraft(String workspaceId, {required String subjectId, required List<StandaloneLine> lines, required DateTime orderedOn}) {
    final o = _Order('order-${_next++}', subjectId)..revisions.add(_Rev(1, orderedOn, _withIds(lines)));
    _of(workspaceId).add(o);
  }

  /// Seeds a confirmed order (revision 1) for [subjectId], taken on [orderedOn], with the day it is wanted by, the
  /// customer's reference and the notes in [extras].
  void seedConfirmed(
    String workspaceId, {
    required String subjectId,
    required List<StandaloneLine> lines,
    required DateTime orderedOn,
    ({DateTime? requestedOn, String buyerReference, String notes}) extras = (requestedOn: null, buyerReference: '', notes: ''),
  }) {
    final rev = _Rev(1, orderedOn, _withIds(lines))
      ..requestedOn = extras.requestedOn
      ..buyerReference = extras.buyerReference
      ..notes = extras.notes;
    _freeze(rev);
    final o = _Order('order-${_next++}', subjectId)
      ..revisions.add(rev)
      ..reference = _newReference(orderedOn)
      ..status = OrderStatus.confirmed;
    _of(workspaceId).add(o);
  }

  String _newReference(DateTime on) => 'ORD-${on.year}-${(_reference++).toString().padLeft(4, '0')}';

  void _freeze(_Rev rev) {
    rev
      ..confirmed = true
      ..frozen = [for (final l in rev.lines) demoFrozenLine(l, vatPercent: vatPercent, currency: currency)];
    rev.totalCents = demoFrozenTotal(rev.frozen);
  }

  static String _day(DateTime d) => d.toIso8601String().substring(0, 10);

  /// The order as `customer_order_v1` answers it, read back through the same
  /// reader the real repository uses: the Demo cannot drift from the shape.
  CustomerOrder _view(_Order o) => CustomerOrder.fromJson({
    'order_id': o.id,
    'subject_id': o.subjectId,
    'reference': o.reference,
    'status': o.status.name,
    'origin_quote_id': null,
    'cancel_reason': o.cancelReason,
    'revisions': [
      for (final r in o.revisions)
        {
          'revision': r.revision,
          'status': r.confirmed ? 'confirmed' : 'draft',
          'draft_version': r.version,
          'ordered_on': _day(r.orderedOn),
          'requested_on': r.requestedOn == null ? null : _day(r.requestedOn!),
          'buyer_reference': r.buyerReference,
          'notes': r.notes,
          'lines': r.confirmed ? r.frozen : [for (final l in r.lines) l.toWire()],
          'totals': r.confirmed ? {'total_cents': r.totalCents, 'currency': currency} : null,
          'superseded': r.superseded,
        },
    ],
  });

  @override
  Future<List<CustomerOrder>> orders(String workspaceId) async {
    _check('orders');
    return [for (final o in _of(workspaceId).reversed) _view(o)];
  }

  @override
  Future<CustomerOrder> order(String workspaceId, String orderId) async {
    _check('order');
    return _view(_find(workspaceId, orderId));
  }

  List<StandaloneLine> _withIds(List<StandaloneLine> lines) => [
    for (final l in lines)
      if (l.lineId == null) l.withLineId('order-line-${_line++}') else l,
  ];

  @override
  Future<OrderSaved> saveDraft(
    String workspaceId, {
    required OrderDraftInput input,
    String? orderId,
    int? expectedVersion,
  }) async {
    _check('saveDraft', write: true);
    final on = input.orderedOn ?? _today;
    final wanted = input.requestedOn;
    if (wanted != null && (wanted.isBefore(on) || wanted.isAfter(on.add(const Duration(days: 366))))) {
      throw const OrderRefusal(OrderRefusalKind.incomplete, missing: ['requested_on']);
    }
    final o = orderId == null
        ? (_Order('order-${_next++}', input.subjectId)..revisions.add(_Rev(1, on, const [])))
        : _find(workspaceId, orderId);
    if (o.subjectId != input.subjectId) throw const OrderRefusal(OrderRefusalKind.state);
    final rev = o.revisions.last;
    if (rev.confirmed) throw const OrderRefusal(OrderRefusalKind.state);
    if (orderId != null && expectedVersion != rev.version) throw const OrderRefusal(OrderRefusalKind.stale);
    rev
      ..orderedOn = on
      ..requestedOn = wanted
      ..buyerReference = input.buyerReference
      ..notes = input.notes
      ..lines = _withIds(input.lines);
    if (orderId == null) {
      _of(workspaceId).add(o);
    } else {
      rev.version++;
    }
    return OrderSaved(orderId: o.id, revision: rev.revision, version: rev.version);
  }

  @override
  Future<OrderConfirmed> confirm(String workspaceId, String orderId, {required int revision, required int version}) async {
    _check('confirm', write: true);
    final o = _find(workspaceId, orderId);
    final rev = o.revisions.where((r) => r.revision == revision).firstOrNull;
    if (rev == null) throw const OrderRefusal(OrderRefusalKind.state);
    if (rev.confirmed) {
      return OrderConfirmed(orderId: o.id, reference: o.reference ?? '', revision: revision, replayed: true);
    }
    if (o.status != OrderStatus.draft && o.status != OrderStatus.confirmed) {
      throw const OrderRefusal(OrderRefusalKind.state);
    }
    if (rev.version != version) throw const OrderRefusal(OrderRefusalKind.stale);
    if (rev.lines.isEmpty || rev.lines.any((l) => l.description.isEmpty || l.quantity.isEmpty || l.unitPrice.isEmpty)) {
      throw const OrderRefusal(OrderRefusalKind.incomplete, missing: ['line_1']);
    }
    for (final earlier in o.revisions.where((r) => r.confirmed)) {
      earlier.superseded = true;
    }
    _freeze(rev);
    o
      ..reference ??= _newReference(rev.orderedOn)
      ..status = OrderStatus.confirmed;
    return OrderConfirmed(orderId: o.id, reference: o.reference!, revision: revision, replayed: false);
  }

  @override
  Future<OrderSaved> amend(String workspaceId, String orderId) async {
    _check('amend', write: true);
    final o = _find(workspaceId, orderId);
    if (o.status != OrderStatus.confirmed || !o.revisions.last.confirmed) {
      throw const OrderRefusal(OrderRefusalKind.state);
    }
    final last = o.revisions.last;
    final next = _Rev(last.revision + 1, last.orderedOn, last.lines)
      ..requestedOn = last.requestedOn
      ..buyerReference = last.buyerReference
      ..notes = last.notes;
    o.revisions.add(next);
    return OrderSaved(orderId: o.id, revision: next.revision, version: next.version);
  }

  @override
  Future<void> cancel(String workspaceId, String orderId, {required String reason}) async {
    _check('cancel', write: true);
    final o = _find(workspaceId, orderId);
    if (o.status != OrderStatus.confirmed) throw const OrderRefusal(OrderRefusalKind.state);
    o
      ..revisions.removeWhere((r) => !r.confirmed)
      ..status = OrderStatus.cancelled
      ..cancelReason = reason;
  }

  @override
  Future<void> discardDraft(String workspaceId, String orderId) async {
    _check('discardDraft', write: true);
    final o = _find(workspaceId, orderId);
    final draft = o.revisions.where((r) => !r.confirmed).lastOrNull;
    if (draft == null) throw const OrderRefusal(OrderRefusalKind.state);
    o.revisions.remove(draft);
    if (o.status == OrderStatus.draft) _of(workspaceId).remove(o);
  }
}

class _Order {
  _Order(this.id, this.subjectId);

  final String id;
  final String subjectId;
  String? reference;
  OrderStatus status = OrderStatus.draft;
  String cancelReason = '';
  final List<_Rev> revisions = [];
}

class _Rev {
  _Rev(this.revision, this.orderedOn, List<StandaloneLine> lines) : lines = [...lines];

  final int revision;
  DateTime orderedOn;
  DateTime? requestedOn;
  List<StandaloneLine> lines;
  String buyerReference = '';
  String notes = '';
  int version = 1;
  bool confirmed = false;
  bool superseded = false;
  int totalCents = 0;

  /// The invoice line snapshots of a confirmed revision.
  List<Map<String, Object?>> frozen = const [];
}
