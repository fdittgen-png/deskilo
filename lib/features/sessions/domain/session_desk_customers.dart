// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The studio's customers at the desk: the people the business gives sessions to, with what they hold and until when,
// their last visit, and how often they cancelled late or did not come. The server decides what a reader sees: the desk
// (who books for any practitioner) reads every customer and every figure; a practitioner reads only their own clients,
// with the name and the last visit with them. No money is read here: the open amount is the finance readers' own read.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import '../../workspace/domain/workspace_permission.dart';
import 'session_products.dart';
import 'session_roster.dart' show RosterPlaceState;

/// The state a cancelled booking carries on the wire.
const _cancelledWire = 'cancelled';

/// A calendar date of the business (`date` columns), as a date-only value; null when absent.
DateTime? _dayOrNull(String? text) {
  if (text == null) return null;
  final d = DateTime.parse(text);
  return DateTime(d.year, d.month, d.day);
}

/// Which customers and which figures a reader of the desk table was given.
enum DeskCustomerScope {
  /// Every customer, with what they hold, the late cancellations and the no-shows: who books for any practitioner.
  all,

  /// The reader's own clients, the name and the last visit with them only: a practitioner.
  own;

  /// The scope the server names; a scope this app does not know is read as the narrower one, so no figure is shown
  /// that the server did not mean to give.
  static DeskCustomerScope of(String? wire) => wire == all.name ? all : own;
}

/// One thing a customer holds now: a pass, a trial, a single session or a membership.
@immutable
class DeskHolding {
  const DeskHolding({
    required this.name,
    this.entitlementId,
    this.kind,
    this.pending = false,
    this.sessionsLeft,
    this.validUntil,
    this.frozenUntil,
  });

  /// Reads one entry of a row's `holdings`.
  factory DeskHolding.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_desk_customers_v1.holdings');
    return DeskHolding(
      name: r.stringOr('name'),
      entitlementId: r.stringOrNull('entitlement_id'),
      kind: SessionProductKind.of(r.stringOr('kind')),
      pending: r.stringOr('state') == 'pending',
      sessionsLeft: r.intOrNull('sessions_left'),
      validUntil: _dayOrNull(r.stringOrNull('valid_until')),
      frozenUntil: _dayOrNull(r.stringOrNull('frozen_until')),
    );
  }

  /// The product's name when it was sold or granted.
  final String name;

  /// The held entitlement, which the desk freezes by its id; null when the answer does not name it.
  final String? entitlementId;

  /// Null for a kind this app does not know; the name still says what it is.
  final SessionProductKind? kind;

  /// Sold, waiting for its payment to settle.
  final bool pending;

  /// The sessions left; null for a membership.
  final int? sessionsLeft;

  /// Its last valid day; null when it runs until the business ends it.
  final DateTime? validUntil;

  /// The last day of the freeze it is in today; null when it is not frozen.
  final DateTime? frozenUntil;
}

/// One customer of the desk table.
@immutable
class DeskCustomer {
  const DeskCustomer({
    required this.memberId,
    required this.name,
    this.hasAccount = false,
    this.lastVisit,
    this.holdings,
    this.lateCancellations,
    this.noShows,
  });

  /// Reads one row of `session_desk_customers_v1`; the desk's figures are null when the row does not carry them.
  factory DeskCustomer.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_desk_customers_v1');
    final holdings = r.raw('holdings');
    return DeskCustomer(
      memberId: r.string('member_id'),
      name: r.stringOr('name'),
      hasAccount: r.isTrue('has_account'),
      lastVisit: r.dateTimeOrNull('last_visit'),
      holdings: holdings is List ? [for (final h in holdings) DeskHolding.fromJson(h)] : null,
      lateCancellations: r.intOrNull('late_cancellations'),
      noShows: r.intOrNull('no_shows'),
    );
  }

  final String memberId;
  final String name;

  /// Whether the customer signs in; one without an account is a record the business keeps.
  final bool hasAccount;

  /// The start of the last session they came to (for a practitioner, with them); null when they never came.
  final DateTime? lastVisit;

  /// What they hold now, the one that ends first first; null when the reader is not given it.
  final List<DeskHolding>? holdings;

  /// How often they cancelled late and did not come; null when the reader is not given them.
  final int? lateCancellations;
  final int? noShows;

  /// The last day of what they hold that ends first; null when nothing they hold ends.
  DateTime? get heldUntil {
    DateTime? first;
    for (final h in holdings ?? const <DeskHolding>[]) {
      final until = h.validUntil;
      if (until != null && (first == null || until.isBefore(first))) first = until;
    }
    return first;
  }
}

/// The desk table's read: its scope, its customers by name, and whether they are all of them.
@immutable
class DeskCustomers {
  const DeskCustomers({required this.scope, required this.customers, this.complete = true});

  /// Reads the answer of `session_desk_customers_v1`.
  factory DeskCustomers.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_desk_customers_v1');
    return DeskCustomers(
      scope: DeskCustomerScope.of(r.stringOrNull('scope')),
      customers: [for (final c in r.list('customers')) DeskCustomer.fromJson(c)],
      complete: r.boolOr('complete', fallback: true),
    );
  }

  final DeskCustomerScope scope;
  final List<DeskCustomer> customers;

  /// False when the business has more customers than one read gives.
  final bool complete;
}

/// One session booking of a customer, as the desk reads it in the customer's pane.
@immutable
class DeskCustomerBooking {
  const DeskCustomerBooking({
    required this.id,
    required this.startsAt,
    required this.service,
    required this.state,
    this.sessionId = '',
    this.cancelled = false,
    this.cancelledLate = false,
  });

  /// Reads one row of `session_bookings` with its session's start and its service's name.
  factory DeskCustomerBooking.fromRow(Object? row) {
    final r = JsonReader.of(row, context: 'session_bookings');
    final session = JsonReader.of(r.objectOrEmpty('sessions'), context: 'session_bookings.sessions');
    return DeskCustomerBooking(
      id: r.string('id'),
      sessionId: session.stringOr('id'),
      startsAt: session.dateTimeOrNull('starts_at') ?? DateTime.fromMillisecondsSinceEpoch(0),
      service: JsonReader.of(session.objectOrEmpty('services'), context: 'sessions.services').stringOr('name'),
      state: RosterPlaceState.of(r.stringOrNull('state')),
      cancelled: r.stringOrNull('state') == _cancelledWire,
      cancelledLate: r.isTrue('cancelled_late'),
    );
  }

  final String id;

  /// The session it holds a place in; empty when it could not be read.
  final String sessionId;
  final DateTime startsAt;

  /// The service's name; empty when it could not be read.
  final String service;

  /// Where the place stands on the roster's terms; unknown for a state the roster has no word for (a cancellation).
  final RosterPlaceState state;

  /// The booking was cancelled; [cancelledLate] says whether after the deadline.
  final bool cancelled;
  final bool cancelledLate;
}

/// The tabs a customer's pane declares, in their order. A module adds its tab here; each tab says who sees it.
enum DeskCustomerTab {
  /// The customer's session bookings.
  bookings,

  /// What the customer holds, with the desk's tasks on each.
  holds,

  /// The customer's invoices and what they owe.
  invoices,

  /// The slot of the client records: empty until that module gives the tab.
  clientRecords,
}

/// The tabs of a customer's pane for a reader holding [held], in their declared order. The bookings and what is held
/// are read through rows only whoever manages the services may read; the invoices are the finance readers'.
List<DeskCustomerTab> deskCustomerTabsFor(Set<WorkspacePermission> held) => [
  for (final tab in DeskCustomerTab.values)
    if (switch (tab) {
      DeskCustomerTab.bookings || DeskCustomerTab.holds => held.contains(WorkspacePermission.manageServices),
      DeskCustomerTab.invoices =>
        held.contains(WorkspacePermission.viewFinances) || held.contains(WorkspacePermission.issueInvoices),
      // the client records' module fills this slot; until then the tab is not there
      DeskCustomerTab.clientRecords => false,
    })
      tab,
];

/// Where the desk's customers are read: the server, or the Demo.
abstract interface class DeskCustomersPort {
  /// The customers of [workspaceId] the caller may read, as the server scopes them; refused without a right to.
  Future<DeskCustomers> read(String workspaceId);

  /// The session bookings of [memberId], the latest first; only the rows the caller may read.
  Future<List<DeskCustomerBooking>> bookingsOf(String workspaceId, String memberId);
}
