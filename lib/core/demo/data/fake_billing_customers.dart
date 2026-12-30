// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4164 A2 -- the in-memory billing customers: the Demo's reference
// organisations and the widget tests read this, with the server's own rules
// (the revision check, the right, a customer only).
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import '../../text/collation.dart';
import 'demo_customer_to_member.dart';
import 'demo_orders_domain.dart';
import 'demo_preferred_on_move.dart';
import 'fake_billing_access.dart';
import 'fake_customer_order_seams.dart' show DemoOneTimeCustomers;
import 'fake_customer_vat_numbers.dart';
import 'fake_member_terms.dart' show DemoStanding;
import 'fake_sales_policies.dart';

class FakeBillingCustomerRepository implements BillingCustomerRepository, DemoOneTimeCustomers {
  FakeBillingCustomerRepository({this.mayManage = _always});

  static bool _always() => true;

  /// Whether the signed-in person holds `manageBillingCustomers`.
  bool Function() mayManage;

  /// Refuses while the customers are off in the business named; the Demo wires it, a test that wires none has them on.
  void Function(String workspaceId)? requireCustomers;

  /// The members of this business; a test that wires none has a business where a customer may become one.
  /// The members are then answered with the rows of these customers, as the server answers them.
  DemoCustomerToMember? get members => _members;
  set members(DemoCustomerToMember? value) {
    _members = value?..listCustomers(of);
  }

  DemoCustomerToMember? _members;

  /// Who has access to the invoices of these customers; unset, nobody has.
  FakeBillingAccessRepository? access;

  /// What each request that made a member said about the access, for tests.
  final List<bool?> keepAnswers = [];

  /// The id of each request to make a member, in the order they came, for tests.
  final List<String> memberRequests = [];

  final Map<String, List<BillingParty>> _byWorkspace = {};

  /// The groups of these customers: a customer is listed with the group it is in now.
  @override
  late final FakeCustomerGroupRepository groups = FakeCustomerGroupRepository(
    mayManage: () => mayManage(),
    isCustomer: (workspaceId, subjectId) =>
        of(workspaceId).any((p) => p.subjectId == subjectId && p.keepsRecord),
    requireCustomers: (workspaceId) => requireCustomers?.call(workspaceId),
  );

  /// The way the space's settings hand over the goods of a new quote or order; unset, the default holds.
  DeliveryMode Function() handoverMode = () => defaultDeliveryModeOf(null);

  /// The other addresses of these customers.
  @override
  late final FakeCustomerAddressRepository addresses = FakeCustomerAddressRepository(
    mayManage: () => mayManage(),
    isCustomer: groups.isCustomer,
    requireCustomers: groups.requireCustomers,
  );

  /// The VAT numbers these customers have in other countries.
  @override
  late final FakeCustomerVatNumberRepository vatNumbers = FakeCustomerVatNumberRepository(
    mayManage: () => mayManage(),
    isCustomer: (workspaceId, subjectId) => of(workspaceId).any((p) => p.subjectId == subjectId),
    recordOf: (workspaceId, subjectId) {
      final record = of(workspaceId).where((p) => p.subjectId == subjectId).firstOrNull?.draft;
      return record == null
          ? personOf(workspaceId, subjectId)
          : (vatId: record.vatId, country: record.countryCode);
    },
  );

  /// The VAT number and the country a person keeps in their own profile; unset (the widget tests), none.
  CustomerVatId Function(String workspaceId, String subjectId) personOf = (_, _) => (vatId: '', country: '');

  /// Whether these customers and their groups allow partial deliveries.
  @override
  late final FakeSalesPolicyRepository policies = FakeSalesPolicyRepository(
    mayManage: () => mayManage(),
    isCustomer: groups.isCustomer,
    groupIdOf: (workspaceId, subjectId) => groups.groupOf(workspaceId, subjectId)?.id,
  );
  int _next = 1;

  /// An error the next call raises, once (a refusal or a transport failure).
  Object? failNext;

  /// The calls the screen made, for tests.
  final List<String> calls = [];

  /// The addresses a quote or an order of [subjectId] keeps, as the server copies them: the saved one [addressId], the
  /// customer's own with [own], or without a choice its default one, else its own. None when the customer has no address;
  /// refused when [addressId] is not one of its addresses in use.
  ({Map<String, Object?>? addresses, bool refused}) documentAddresses(
    String workspaceId,
    String subjectId, {
    String? addressId,
    bool own = false,
  }) {
    final party = of(workspaceId).where((c) => c.subjectId == subjectId).firstOrNull;
    final kept = addresses.inUse(workspaceId, subjectId);
    final saved = kept
        .where((a) => addressId == null ? !own && a.draft.defaultForDelivery : a.id == addressId)
        .firstOrNull;
    if (addressId != null && saved == null) return (addresses: null, refused: true);
    final d = party?.draft ?? const BillingPartyDraft();
    final mine = {
      'recipient': party?.displayName ?? '',
      'street': d.street,
      'postal_code': d.postalCode,
      'city': d.city,
      'subdivision': d.subdivision,
      'country_code': d.countryCode,
    };
    if (saved == null && d.street.isEmpty && d.postalCode.isEmpty && d.city.isEmpty) {
      return (addresses: null, refused: false);
    }
    final wire = saved?.draft.toWire();
    return (
      addresses: {
        'invoice': mine,
        'delivery': wire == null
            ? {...mine, 'source': 'customer'}
            : {
                ...wire..remove('default_for_delivery'),
                if (wire['recipient'] == '') 'recipient': mine['recipient'],
                'source': 'saved',
                'address_id': saved?.id,
              },
      },
      refused: false,
    );
  }

  List<BillingParty> of(String workspaceId) =>
      _byWorkspace.putIfAbsent(workspaceId, () => []);

  /// The records joined into another: the list of customers leaves them out.
  bool Function(String subjectId) isJoined = (_) => false;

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
        if ((includeOneTime || !p.oneTime) && !isJoined(p.subjectId))
          // whether they are a member is said by the business, not by the billing record
          _copy(
            p,
            oneTime: p.oneTime,
            group: groups.groupOf(workspaceId, p.subjectId),
            standing: _standing(p.subjectId),
          ),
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

  /// Writes the numbers a joining brings to, or takes from, the billing details of [subjectId], as the server does; null keeps
  /// the one that stands there. False where the record has no billing details.
  bool enterNumbers(String workspaceId, String subjectId, {String? vatId, String? legalId}) {
    final rows = of(workspaceId);
    if (!rows.any((p) => p.subjectId == subjectId)) return false;
    final at = _at(rows, subjectId, null);
    final current = rows[at];
    final d = current.draft;
    rows[at] = BillingParty(
      subjectId: current.subjectId,
      revision: current.revision + 1,
      draft: BillingPartyDraft(
        courtesy: d.courtesy,
        firstName: d.firstName,
        lastName: d.lastName,
        company: d.company,
        street: d.street,
        postalCode: d.postalCode,
        city: d.city,
        subdivision: d.subdivision,
        countryCode: d.countryCode,
        vatId: vatId ?? d.vatId,
        legalId: legalId ?? d.legalId,
        email: d.email,
        phone: d.phone,
      ),
      status: current.status,
      capacity: current.capacity,
      archived: current.archived,
      paymentMethod: current.paymentMethod,
      oneTime: current.oneTime,
      formerMember: current.formerMember,
      leftOn: current.leftOn,
    );
    return true;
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
      formerMember: current.formerMember,
      leftOn: current.leftOn,
    );
  }

  @override
  bool isOneTime(String workspaceId, String subjectId) =>
      of(workspaceId).any((p) => p.subjectId == subjectId && p.oneTime);

  /// Gives the customer [subjectId] the country [code] its record lacks, at the record's next revision.
  void giveCountry(String workspaceId, String subjectId, String code) {
    final rows = of(workspaceId);
    for (final (at, p) in rows.indexed) {
      if (p.subjectId != subjectId || p.draft.countryCode.isNotEmpty) continue;
      rows[at] = _copy(p, oneTime: p.oneTime, group: p.group, country: code);
      return;
    }
  }

  /// Removes the one-time customer [subjectId] whose draft order was discarded; a regular customer stays.
  @override
  void releaseOneTime(String workspaceId, String subjectId) =>
      of(workspaceId).removeWhere((p) => p.subjectId == subjectId && p.oneTime);

  /// [p] with its one-time mark set to [oneTime] and listed in [group], with the [country] it lacked, everything else kept.
  static BillingParty _copy(
    BillingParty p, {
    required bool oneTime,
    CustomerGroup? group,
    DemoStanding? standing,
    String? country,
  }) => BillingParty(
    subjectId: p.subjectId,
    revision: country == null ? p.revision : p.revision + 1,
    draft: country == null ? p.draft : _draftIn(p.draft, country),
    status: standing?.status ?? p.status,
    capacity: p.capacity,
    archived: p.archived,
    paymentMethod: p.paymentMethod,
    oneTime: oneTime,
    group: group,
    formerMember: standing == null ? p.formerMember : standing.left && standing.wasMember,
    leftOn: standing == null ? p.leftOn : (standing.left ? standing.leftOn : null),
  );

  /// [d] in the country [code].
  static BillingPartyDraft _draftIn(BillingPartyDraft d, String code) => BillingPartyDraft(
    courtesy: d.courtesy, firstName: d.firstName, lastName: d.lastName, company: d.company, street: d.street,
    postalCode: d.postalCode, city: d.city, subdivision: d.subdivision, countryCode: code, vatId: d.vatId,
    legalId: d.legalId, email: d.email, phone: d.phone,
  );

  /// How the member [id] stands today; null for a customer who never was a member.
  DemoStanding? _standing(String id) => members?.standingOf(id);

  /// Who had their data erased when they left: none of them is made a customer.
  final Set<String> erased = {};

  /// Whether an invoice of a member is not paid yet; the Demo reads its own invoices.
  bool Function(String memberId) hasOpenInvoice = (_) => false;

  /// Whether an order of a member is confirmed and not finished; the Demo reads its own orders.
  bool Function(String memberId) hasRunningOrder = (_) => false;

  /// The id of each request to keep somebody as a customer, in the order they came, for tests.
  final List<String> staysRequests = [];

  /// What the next request to keep somebody as a customer answers instead of being carried out, once.
  Object? failNextStays;

  /// What the next read of a former member answers instead, once.
  Object? failFacts;

  /// The rights and the function, asked in the server's order.
  void _checkFormer(String workspaceId) {
    if (!mayManage()) _refuse(BillingCustomerRefusalKind.notAllowed);
    members?.requireRight(workspaceId);
    requireCustomers?.call(workspaceId);
  }

  /// What the server says of a member who leaves or left.
  @override
  Future<FormerMemberFacts> formerMemberFacts(String workspaceId, String memberId) async {
    calls.add('formerMemberFacts');
    final failure = failFacts;
    failFacts = null;
    if (failure != null) Error.throwWithStackTrace(failure, StackTrace.current);
    _checkFormer(workspaceId);
    final standing = _standing(memberId) ?? _refuse(BillingCustomerRefusalKind.unknownCustomer);
    final party = of(workspaceId).where((p) => p.subjectId == memberId).firstOrNull;
    return FormerMemberFacts(
      record: switch (party?.archived) {
        null => FormerMemberRecord.none,
        false => FormerMemberRecord.live,
        true => FormerMemberRecord.archived,
      },
      revision: party?.revision ?? 0,
      possible: standing.left ? standing.wasMember && !erased.contains(memberId) : standing.here,
      leftOn: standing.left ? standing.leftOn : null,
      openInvoice: hasOpenInvoice(memberId),
      runningOrder: hasRunningOrder(memberId),
    );
  }

  /// Keeps somebody who left as a customer as the server does: an answered request first, then whether they left, then the
  /// record. While the leaving waits the choice waits with it.
  @override
  Future<bool> staysCustomer(
    String workspaceId,
    String memberId, {
    required int expectedRevision,
    required String requestId,
  }) async {
    calls.add('staysCustomer');
    staysRequests.add(requestId);
    final failure = failNextStays;
    failNextStays = null;
    if (failure != null) Error.throwWithStackTrace(failure, StackTrace.current);
    _checkFormer(workspaceId);
    final content = [workspaceId, memberId, expectedRevision].join('|');
    if (_requests[requestId] case final done?) {
      if (done.content != content) _refuse(BillingCustomerRefusalKind.other);
      return _standing(memberId)?.waits ?? false;
    }
    final standing = _standing(memberId) ?? _refuse(BillingCustomerRefusalKind.unknownCustomer);
    if (standing.left) {
      if (erased.contains(memberId)) _refuse(BillingCustomerRefusalKind.erased);
      if (!standing.wasMember) _refuse(BillingCustomerRefusalKind.unknownCustomer);
    } else if (!standing.waits) {
      _refuse(BillingCustomerRefusalKind.notLeft);
    }
    final rows = of(workspaceId);
    final kept = rows.where((p) => p.subjectId == memberId).firstOrNull;
    if ((kept?.revision ?? 0) != expectedRevision) _refuse(BillingCustomerRefusalKind.stale);
    final known = kept?.draft ?? members!.knownOf(memberId);
    if (kept == null && validateBillingParty(known).containsKey(billingPartyNameProblem)) {
      _refuse(BillingCustomerRefusalKind.nameNeeded);
    }
    _requests[requestId] = (content: content, id: memberId);
    if (standing.waits) return true;
    if (kept == null) {
      rows.add(BillingParty(subjectId: memberId, revision: 1, draft: known, status: 'exited', formerMember: true));
    } else if (kept.archived) {
      rows[rows.indexOf(kept)] = BillingParty(
        subjectId: memberId,
        revision: kept.revision + 1,
        draft: kept.draft,
        status: 'exited',
        capacity: kept.capacity,
        paymentMethod: kept.paymentMethod,
        formerMember: true,
      );
    }
    return false;
  }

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
  }) => _make(workspaceId, draft, requestId: requestId, capacity: capacity);

  /// Makes the customer of one line of a file: the take-over of files has a switch of its own, so the customers may be off.
  Future<String> createFromFile(
    String workspaceId,
    BillingPartyDraft draft, {
    required String requestId,
    String? capacity,
  }) => _make(workspaceId, draft, requestId: requestId, capacity: capacity, fromFile: true);

  /// Makes a customer once per [requestId]; one that is not [fromFile] is refused while the customers are off.
  Future<String> _make(
    String workspaceId,
    BillingPartyDraft draft, {
    required String requestId,
    String? capacity,
    bool fromFile = false,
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
    if (!fromFile) requireCustomers?.call(workspaceId);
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
      status: current.status,
      capacity: capacity ?? current.capacity,
      archived: current.archived,
      paymentMethod: current.paymentMethod,
      oneTime: current.oneTime,
      formerMember: current.formerMember,
      leftOn: current.leftOn,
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
    final at = _at(rows, subjectId, expectedRevision);
    final current = rows[at];
    // who left as a member is archived as any customer, a member's identity is not
    final left = _standing(subjectId)?.left ?? current.formerMember;
    if (!current.isCustomerOnly && !left) _refuse(BillingCustomerRefusalKind.unknownCustomer);
    rows[at] = BillingParty(
      subjectId: current.subjectId,
      revision: current.revision + 1,
      draft: current.draft,
      status: current.status,
      capacity: current.capacity,
      archived: archived,
      paymentMethod: current.paymentMethod,
      oneTime: current.oneTime,
      formerMember: current.formerMember,
      leftOn: current.leftOn,
    );
  }

  /// Makes a customer a member as the server does: the rights and the function first, then an answered request, then the
  /// record, and an access to the invoices that nobody answered for is refused.
  @override
  Future<void> becomeMember(
    String workspaceId,
    String subjectId, {
    required int expectedRevision,
    required String requestId,
    bool? keepAccess,
  }) async {
    calls.add('becomeMember');
    memberRequests.add(requestId);
    _check();
    if (!mayManage()) _refuse(BillingCustomerRefusalKind.notAllowed);
    requireCustomers?.call(workspaceId);
    members?.require(workspaceId);
    final content = [workspaceId, subjectId, expectedRevision, keepAccess].join('|');
    if (_requests[requestId] case final done?) {
      if (done.content != content) _refuse(BillingCustomerRefusalKind.other);
      return;
    }
    final rows = of(workspaceId);
    final at = _at(rows, subjectId, expectedRevision, customerOnly: true);
    final current = rows[at];
    if (current.archived) _refuse(BillingCustomerRefusalKind.archived);
    if (current.oneTime) _refuse(BillingCustomerRefusalKind.metOnce);
    final open = access?.openGrantIds(workspaceId, subjectId) ?? const <String>[];
    if (open.isNotEmpty && keepAccess == null) _refuse(BillingCustomerRefusalKind.accessUnanswered);
    if (current.displayName.isEmpty) _refuse(BillingCustomerRefusalKind.nameNeeded);
    keepAnswers.add(keepAccess);
    if (keepAccess == false) {
      for (final id in open) {
        await access?.revoke(id);
      }
    }
    members?.takeIn(workspaceId, current);
    rows[at] = BillingParty(
      subjectId: current.subjectId,
      revision: current.revision,
      draft: current.draft,
      status: 'active',
      capacity: current.capacity,
      paymentMethod: current.paymentMethod,
    );
    _requests[requestId] = (content: content, id: subjectId);
    final lost = loseNextAnswer;
    if (lost != null) {
      loseNextAnswer = null;
      Error.throwWithStackTrace(lost, StackTrace.current);
    }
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
      formerMember: current.formerMember,
      leftOn: current.leftOn,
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

/// The customer groups of the Demo's businesses, with the server's own rules: the right, a code unique whatever its case,
/// the revision, a billing customer only, an archived group given to no other. A refusal carries the server's code, so
/// the commands word it as they word the server's.
class FakeCustomerGroupRepository implements CustomerGroupRepository {
  FakeCustomerGroupRepository({required this.mayManage, required this.isCustomer, this.requireCustomers});

  /// Whether the signed-in person manages the billing customers.
  final bool Function() mayManage;

  /// Refuses while the customers are off in the business named.
  final void Function(String workspaceId)? requireCustomers;

  /// Whether a subject is a billing customer of a business.
  final bool Function(String workspaceId, String subjectId) isCustomer;

  final Map<String, Map<String, CustomerGroup>> _groups = {};
  final Map<String, String> _groupOf = {};
  final Map<String, CustomerGroup> _done = {};
  int _next = 1;

  /// An error the next call raises, once (a refusal or a transport failure).
  Object? failNext;

  /// An error every read of the groups raises while it is set.
  Object? failReads;

  Map<String, CustomerGroup> _of(String workspaceId) => _groups.putIfAbsent(workspaceId, () => {});

  /// The group [subjectId] is in, as it stands now; null for none.
  CustomerGroup? groupOf(String workspaceId, String subjectId) => _of(workspaceId)[_groupOf[subjectId]];

  /// Adds [group] to [workspaceId] with the customers [members] in it.
  void seed(String workspaceId, CustomerGroup group, {List<String> members = const []}) {
    _of(workspaceId)[group.id] = group;
    for (final subjectId in members) {
      _groupOf[subjectId] = group.id;
    }
  }

  Never _refuse(String code, [String? detail]) =>
      throw PostgrestException(message: 'customer group: $code', code: code, details: detail);

  void _check() {
    final failure = failNext;
    failNext = null;
    if (failure != null) Error.throwWithStackTrace(failure, StackTrace.current);
    if (!mayManage()) _refuse(DkCode.dkn01);
  }

  /// The group [id] of [workspaceId] at [revision]; an unknown one and an old revision are refused.
  CustomerGroup _at(String workspaceId, String id, int revision) {
    final held = _of(workspaceId)[id] ?? _refuse(DkCode.dku12);
    if (held.revision != revision) _refuse(DkCode.dku05);
    return held;
  }

  @override
  Future<List<CustomerGroup>> groups(String workspaceId) async {
    if (failReads case final failure?) Error.throwWithStackTrace(failure, StackTrace.current);
    return _of(workspaceId).values.toList()
      ..sort((a, b) => a.archived == b.archived ? compareNames(a.name, b.name) : (a.archived ? 1 : -1));
  }

  @override
  Future<CustomerGroup> save(
    String workspaceId, {
    CustomerGroup? existing,
    required String code,
    required String name,
    required String requestId,
  }) async {
    _check();
    if (_done[requestId] case final done?) return done;
    if (existing == null) requireCustomers?.call(workspaceId);
    final broken = validateCustomerGroup(code: code, name: name).keys;
    if (broken.isNotEmpty) _refuse(DkCode.dku10, broken.first);
    final held = existing == null ? null : _at(workspaceId, existing.id, existing.revision);
    final wanted = code.trim().toLowerCase();
    if (_of(workspaceId).values.any((g) => g.id != held?.id && g.code.toLowerCase() == wanted)) {
      _refuse(DkCode.dku11);
    }
    final saved = CustomerGroup(
      id: held?.id ?? 'customer-group-${_next++}',
      code: code.trim(),
      name: name.trim(),
      archived: held?.archived ?? false,
      revision: (held?.revision ?? 0) + 1,
    );
    return _done[requestId] = _of(workspaceId)[saved.id] = saved;
  }

  @override
  Future<void> setArchived(
    String workspaceId,
    CustomerGroup group, {
    required bool archived,
    required String requestId,
  }) async {
    _check();
    final held = _at(workspaceId, group.id, group.revision);
    _of(workspaceId)[held.id] = CustomerGroup(
      id: held.id,
      code: held.code,
      name: held.name,
      archived: archived,
      revision: held.revision + 1,
    );
  }

  @override
  Future<void> give(String workspaceId, String subjectId, String? groupId) async {
    _check();
    if (groupId != null) requireCustomers?.call(workspaceId);
    if (!isCustomer(workspaceId, subjectId)) _refuse(DkCode.dku04);
    if (groupId == null) {
      _groupOf.remove(subjectId);
      return;
    }
    final group = _of(workspaceId)[groupId] ?? _refuse(DkCode.dku12);
    if (group.archived && _groupOf[subjectId] != groupId) _refuse(DkCode.dku13);
    _groupOf[subjectId] = groupId;
  }
}

/// The other addresses of the Demo's customers, with the server's own rules: the right, a billing customer only, the
/// revision, one default per customer, an archived address never the default. A refusal carries the server's code, so
/// the commands word it as they word the server's.
class FakeCustomerAddressRepository implements CustomerAddressRepository {
  FakeCustomerAddressRepository({required this.mayManage, required this.isCustomer, this.requireCustomers});

  /// Whether the signed-in person manages the billing customers.
  final bool Function() mayManage;

  /// Refuses while the customers are off in the business named.
  final void Function(String workspaceId)? requireCustomers;

  /// Whether a subject is a billing customer of a business.
  final bool Function(String workspaceId, String subjectId) isCustomer;

  final Map<String, Map<String, CustomerAddress>> _addresses = {};
  final Map<String, CustomerAddress> _done = {};
  int _next = 1;

  /// An error the next save raises after it was made, once: the save arrived, its caller hears this instead.
  Object? loseNextAnswer;

  /// An error every read of the addresses raises while it is set.
  Object? failReads;

  Map<String, CustomerAddress> _of(String workspaceId) => _addresses.putIfAbsent(workspaceId, () => {});

  /// The addresses of [subjectId] that are not archived.
  List<CustomerAddress> inUse(String workspaceId, String subjectId) =>
      [for (final a in _of(workspaceId).values) if (a.subjectId == subjectId && !a.archived) a];

  /// Adds [address] to [workspaceId].
  void seed(String workspaceId, CustomerAddress address) => _of(workspaceId)[address.id] = address;

  /// The country of the address [id], '' while it says none or is gone.
  String countryOf(String workspaceId, String id) => _of(workspaceId)[id]?.draft.countryCode ?? '';

  /// The town and the postal code of the address [id], '' while it says none or is gone.
  ({String town, String postal}) placeOf(String workspaceId, String id) =>
      (town: _of(workspaceId)[id]?.draft.city ?? '', postal: _of(workspaceId)[id]?.draft.postalCode ?? '');

  /// Gives the address [id] the country [code] it lacks, at its next revision; a country that stands is kept.
  void giveCountry(String workspaceId, String id, String code) {
    final all = _of(workspaceId);
    final a = all[id];
    if (a == null || a.draft.countryCode.isNotEmpty) return;
    final d = a.draft;
    all[id] = CustomerAddress(
      id: id,
      subjectId: a.subjectId,
      draft: CustomerAddressDraft(
        label: d.label, recipient: d.recipient, street: d.street, postalCode: d.postalCode, city: d.city,
        subdivision: d.subdivision, countryCode: code, phone: d.phone, note: d.note,
        defaultForDelivery: d.defaultForDelivery,
      ),
      archived: a.archived,
      revision: a.revision + 1,
    );
  }

  final _preferred = DemoPreferredOnMove();

  /// Whether [subjectId] has the address [id] too: the same street, postal code and recipient.
  bool hasTwin(String workspaceId, String id, String subjectId) {
    ({String street, String postalCode, String recipient}) place(CustomerAddressDraft d) =>
        (street: d.street.trim().toLowerCase(), postalCode: d.postalCode, recipient: d.recipient.toLowerCase());
    final held = _of(workspaceId)[id];
    return held != null && inUse(workspaceId, subjectId).any((a) => place(a.draft) == place(held.draft));
  }

  /// Gives the address [id] to [subjectId]; whoever has a default one keeps theirs.
  void move(String workspaceId, String id, String subjectId) {
    final all = _of(workspaceId);
    final a = all[id];
    if (a == null) return;
    final d = a.draft;
    final taken = all.values.any((o) => o.id != id && o.subjectId == subjectId && o.draft.defaultForDelivery);
    all[id] = CustomerAddress(
      id: id,
      subjectId: subjectId,
      draft: CustomerAddressDraft(
        label: d.label, recipient: d.recipient, street: d.street, postalCode: d.postalCode, city: d.city,
        subdivision: d.subdivision, countryCode: d.countryCode, phone: d.phone, note: d.note,
        defaultForDelivery: _preferred.after(id, a.revision, preferred: d.defaultForDelivery, taken: taken),
      ),
      archived: a.archived,
      revision: a.revision,
    );
  }

  /// How the address [id] stands: how often it was saved, whether it is the default one and whether it is in use.
  String stands(String workspaceId, String id) => switch (_of(workspaceId)[id]) {
    final a? => '${a.revision} ${a.draft.defaultForDelivery} ${a.archived}',
    null => '',
  };

  Never _refuse(String code, [String? detail]) =>
      throw PostgrestException(message: 'customer address: $code', code: code, details: detail);

  /// [address] as the business holds it now, at the revision it was read; an unknown one and an old revision are refused.
  CustomerAddress _held(String workspaceId, CustomerAddress address) {
    final held = _of(workspaceId)[address.id] ?? _refuse(DkCode.dku15);
    if (held.revision != address.revision) _refuse(DkCode.dku05);
    return held;
  }

  /// [a] at its next revision, archived or not, and never the default by this change.
  static CustomerAddress _freed(CustomerAddress a, {required bool archived}) => CustomerAddress(
    id: a.id,
    subjectId: a.subjectId,
    draft: CustomerAddressDraft(
      label: a.draft.label,
      recipient: a.draft.recipient,
      street: a.draft.street,
      postalCode: a.draft.postalCode,
      city: a.draft.city,
      subdivision: a.draft.subdivision,
      countryCode: a.draft.countryCode,
      phone: a.draft.phone,
      note: a.draft.note,
    ),
    archived: archived,
    revision: a.revision + 1,
  );

  /// The server's order: those in use first, the default first among them, then by label.
  static int _inUseFirst(CustomerAddress a, CustomerAddress b) {
    if (a.archived != b.archived) return a.archived ? 1 : -1;
    if (a.draft.defaultForDelivery != b.draft.defaultForDelivery) return a.draft.defaultForDelivery ? -1 : 1;
    return compareNames(a.draft.label, b.draft.label);
  }

  @override
  Future<List<CustomerAddress>> addresses(String workspaceId, String subjectId) async {
    if (failReads case final failure?) Error.throwWithStackTrace(failure, StackTrace.current);
    if (!isCustomer(workspaceId, subjectId)) _refuse(DkCode.dku04);
    return _of(workspaceId).values.where((a) => a.subjectId == subjectId).toList()..sort(_inUseFirst);
  }

  @override
  Future<CustomerAddress> save(
    String workspaceId,
    String subjectId,
    CustomerAddressDraft draft, {
    CustomerAddress? existing,
    required String requestId,
  }) async {
    if (!mayManage()) _refuse(DkCode.dkn01);
    if (_done[requestId] case final done?) return done;
    if (existing == null) requireCustomers?.call(workspaceId);
    if (!isCustomer(workspaceId, subjectId)) _refuse(DkCode.dku04);
    final all = _of(workspaceId);
    final held = existing == null ? null : _held(workspaceId, existing);
    if (validateCustomerAddress(draft).keys.firstOrNull case final field?) _refuse(DkCode.dku14, field);
    if (draft.defaultForDelivery && (held?.archived ?? false)) _refuse(DkCode.dku16);
    if (draft.defaultForDelivery) {
      for (final a in all.values.toList()) {
        if (a.subjectId == subjectId && a.draft.defaultForDelivery && a.id != held?.id) {
          all[a.id] = _freed(a, archived: a.archived);
        }
      }
    }
    final wire = draft.toWire();
    final saved = CustomerAddress.fromJson({
      ...wire,
      'id': held?.id ?? 'customer-address-${_next++}',
      'subject_id': subjectId,
      'archived': held?.archived ?? false,
      'revision': (held?.revision ?? 0) + 1,
    });
    _done[requestId] = all[saved.id] = saved;
    final lost = loseNextAnswer;
    loseNextAnswer = null;
    if (lost != null) Error.throwWithStackTrace(lost, StackTrace.current);
    return saved;
  }

  @override
  Future<void> setArchived(
    String workspaceId,
    CustomerAddress address, {
    required bool archived,
    required String requestId,
  }) async {
    if (!mayManage()) _refuse(DkCode.dkn01);
    _of(workspaceId)[address.id] = _freed(_held(workspaceId, address), archived: archived);
  }
}
