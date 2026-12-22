// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4164 A2 -- the in-memory billing customers: the Demo's reference
// organisations and the widget tests read this, with the server's own rules
// (the revision check, the right, a customer only).
import 'package:deskilo/features/money/domain/billing_customer.dart';

import 'fake_customer_groups.dart';
import 'fake_customer_order_seams.dart' show DemoOneTimeCustomers;
import 'fake_sales_policies.dart';

class FakeBillingCustomerRepository implements BillingCustomerRepository, DemoOneTimeCustomers {
  FakeBillingCustomerRepository({this.mayManage = _always});

  static bool _always() => true;

  /// Whether the signed-in person holds `manageBillingCustomers`.
  bool Function() mayManage;

  final Map<String, List<BillingParty>> _byWorkspace = {};

  /// The groups of these customers: a customer is listed with the group it is in now.
  @override
  late final FakeCustomerGroupRepository groups = FakeCustomerGroupRepository(
    mayManage: () => mayManage(),
    isCustomer: (workspaceId, subjectId) =>
        of(workspaceId).any((p) => p.subjectId == subjectId && p.isCustomerOnly),
  );

  /// Whether these customers and their groups allow partial deliveries.
  @override
  late final FakeSalesPolicyRepository policies = FakeSalesPolicyRepository((
    mayManage: () => mayManage(),
    isCustomer: groups.isCustomer,
    groupIdOf: (workspaceId, subjectId) => groups.groupOf(workspaceId, subjectId)?.id,
  ));
  int _next = 1;

  /// An error the next call raises, once (a refusal or a transport failure).
  Object? failNext;

  /// The calls the screen made, for tests.
  final List<String> calls = [];

  List<BillingParty> of(String workspaceId) =>
      _byWorkspace.putIfAbsent(workspaceId, () => []);

  void seed(String workspaceId, BillingParty party) =>
      of(workspaceId).add(party);

  Never _refuse(BillingCustomerRefusalKind kind) =>
      throw BillingCustomerRefusal(kind);

  void _check() {
    final failure = failNext;
    if (failure != null) {
      failNext = null;
      Error.throwWithStackTrace(failure, StackTrace.current);
    }
  }

  @override
  Future<List<BillingParty>> fetch(String workspaceId, {bool includeOneTime = false}) async {
    calls.add('fetch');
    _check();
    // as the server: a customer met once is listed only when asked for
    return [
      for (final p in of(workspaceId))
        if (includeOneTime || !p.oneTime) _copy(p, oneTime: p.oneTime, group: groups.groupOf(workspaceId, p.subjectId)),
    ];
  }

  /// Keeps a one-time customer as the server does: the right first, then a customer of the business; a regular one
  /// answers the same.
  @override
  Future<void> keepOneTime(String workspaceId, String subjectId) async {
    calls.add('keepOneTime');
    _check();
    if (!mayManage()) _refuse(BillingCustomerRefusalKind.notAllowed);
    final rows = of(workspaceId);
    final at = _at(rows, subjectId, null, customerOnly: true);
    rows[at] = _copy(rows[at], oneTime: false);
  }

  /// Makes the one-time customer of an order once per [requestId], as the order's save makes it on the server: a
  /// request asked again answers the customer it made.
  @override
  Future<String> makeOneTime(String workspaceId, BillingPartyDraft draft, {required String requestId}) async {
    final again = _requests.containsKey(requestId);
    final id = await create(workspaceId, draft, requestId: requestId);
    if (!again) {
      final rows = of(workspaceId);
      final at = _at(rows, id, null);
      rows[at] = _copy(rows[at], oneTime: true);
    }
    return id;
  }

  /// Edits the party of the one-time customer [subjectId] in place, as a draft order's save does.
  @override
  Future<void> editOneTime(String workspaceId, String subjectId, BillingPartyDraft draft) async {
    if (!mayManage()) _refuse(BillingCustomerRefusalKind.notAllowed);
    if (validateBillingParty(draft).containsKey('company')) _refuse(BillingCustomerRefusalKind.nameNeeded);
    final rows = of(workspaceId);
    final at = _at(rows, subjectId, null, customerOnly: true);
    final current = rows[at];
    rows[at] = BillingParty(
      subjectId: current.subjectId,
      revision: current.revision + 1,
      draft: _normalised(draft),
      status: current.status,
      capacity: current.capacity,
      archived: current.archived,
      paymentMethod: current.paymentMethod,
      oneTime: current.oneTime,
    );
  }

  @override
  bool isOneTime(String workspaceId, String subjectId) =>
      of(workspaceId).any((p) => p.subjectId == subjectId && p.oneTime);

  /// Removes the one-time customer [subjectId] whose draft order was discarded; a regular customer stays.
  @override
  void releaseOneTime(String workspaceId, String subjectId) =>
      of(workspaceId).removeWhere((p) => p.subjectId == subjectId && p.oneTime);

  /// [p] with its one-time mark set to [oneTime] and listed in [group], everything else kept.
  static BillingParty _copy(BillingParty p, {required bool oneTime, CustomerGroup? group}) => BillingParty(
    subjectId: p.subjectId,
    revision: p.revision,
    draft: p.draft,
    status: p.status,
    capacity: p.capacity,
    archived: p.archived,
    paymentMethod: p.paymentMethod,
    oneTime: oneTime,
    group: group,
  );

  /// What each request made, by request id (1099): its content and its customer.
  final Map<String, ({String content, String id})> _requests = {};

  /// An answer the next create loses after it made its customer, once: the
  /// create arrived, its caller hears [loseNextAnswer] instead.
  Object? loseNextAnswer;

  @override
  Future<String> create(
    String workspaceId,
    BillingPartyDraft draft, {
    required String requestId,
    String? capacity,
  }) async {
    calls.add('create');
    _check();
    if (!mayManage()) _refuse(BillingCustomerRefusalKind.notAllowed);
    if (validateBillingParty(draft).containsKey('company')) {
      _refuse(BillingCustomerRefusalKind.nameNeeded);
    }
    final content = [workspaceId, ..._normalised(draft).toWire().values, capacity ?? ''].join('\u001f');
    if (_requests[requestId] case final done?) {
      if (done.content != content) _refuse(BillingCustomerRefusalKind.other);
      return done.id;
    }
    final id = 'billing-customer-${_next++}';
    _requests[requestId] = (content: content, id: id);
    of(workspaceId).add(
      BillingParty(
        subjectId: id,
        revision: 1,
        draft: _normalised(draft),
        capacity: capacity,
      ),
    );
    final lost = loseNextAnswer;
    if (lost != null) {
      loseNextAnswer = null;
      Error.throwWithStackTrace(lost, StackTrace.current);
    }
    return id;
  }

  @override
  Future<BillingParty> save(
    String workspaceId,
    String subjectId,
    BillingPartyDraft draft, {
    required int expectedRevision,
    String? capacity,
  }) async {
    calls.add('save');
    _check();
    if (!mayManage()) _refuse(BillingCustomerRefusalKind.notAllowed);
    final rows = of(workspaceId);
    final at = _at(rows, subjectId, expectedRevision);
    final current = rows[at];
    final saved = BillingParty(
      subjectId: subjectId,
      revision: current.revision + 1,
      draft: _normalised(draft),
      capacity: capacity ?? current.capacity,
      archived: current.archived,
      paymentMethod: current.paymentMethod,
      oneTime: current.oneTime,
    );
    rows[at] = saved;
    return saved;
  }

  /// #4642 -- a billing customer archived or taken back over the revision read (1102); a member's own identity is
  /// answered as an unknown customer.
  @override
  Future<void> archive(
    String workspaceId,
    String subjectId, {
    required bool archived,
    required int expectedRevision,
  }) async {
    calls.add('archive');
    _check();
    if (!mayManage()) _refuse(BillingCustomerRefusalKind.notAllowed);
    final rows = of(workspaceId);
    final at = _at(rows, subjectId, expectedRevision, customerOnly: true);
    final current = rows[at];
    rows[at] = BillingParty(
      subjectId: current.subjectId,
      revision: current.revision + 1,
      draft: current.draft,
      status: current.status,
      capacity: current.capacity,
      archived: archived,
      paymentMethod: current.paymentMethod,
      oneTime: current.oneTime,
    );
  }

  /// How a customer usually pays, set as the server sets it: the right first, then a customer of the business; the
  /// revision of the identity does not move, since the method is no part of it.
  @override
  Future<void> setPaymentMethod(String workspaceId, String subjectId, PaymentMethod? method) async {
    calls.add('setPaymentMethod');
    _check();
    if (!mayManage()) _refuse(BillingCustomerRefusalKind.notAllowed);
    final rows = of(workspaceId);
    final at = _at(rows, subjectId, null);
    final current = rows[at];
    rows[at] = BillingParty(
      subjectId: current.subjectId,
      revision: current.revision,
      draft: current.draft,
      status: current.status,
      capacity: current.capacity,
      archived: current.archived,
      paymentMethod: method,
      oneTime: current.oneTime,
    );
  }

  /// Where [subjectId] is in [rows], at [expectedRevision] (null: whichever): an unknown customer (or, with
  /// [customerOnly], a member) and an old revision are refused as the server refuses them.
  int _at(List<BillingParty> rows, String subjectId, int? expectedRevision, {bool customerOnly = false}) {
    final at = rows.indexWhere((p) => p.subjectId == subjectId && (!customerOnly || p.isCustomerOnly));
    if (at < 0) _refuse(BillingCustomerRefusalKind.unknownCustomer);
    if (expectedRevision != null && rows[at].revision != expectedRevision) _refuse(BillingCustomerRefusalKind.stale);
    return at;
  }

  static BillingPartyDraft _normalised(BillingPartyDraft d) {
    final wire = d.toWire();
    return BillingPartyDraft(
      courtesy: wire['courtesy']!,
      firstName: wire['first_name']!,
      lastName: wire['last_name']!,
      company: wire['company']!,
      street: wire['street']!,
      postalCode: wire['postal_code']!,
      city: wire['city']!,
      subdivision: wire['subdivision']!,
      countryCode: wire['country_code']!,
      vatId: wire['vat_id']!,
      legalId: wire['legal_id']!,
      email: wire['email']!,
      phone: wire['phone']!,
    );
  }
}
