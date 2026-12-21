// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The studio's customers at the desk in memory, for the Demo and the tests: the answer given, as the server would scope
// it for the reader.
import '../domain/session_desk_customers.dart';

/// Answers the desk's customers it was given, in the server's order (by name).
class InMemoryDeskCustomers implements DeskCustomersPort {
  /// [answer] is what the reader is given: the desk's scope with every figure, or a practitioner's own clients.
  /// [bookings] are each customer's bookings by member id, the latest first.
  InMemoryDeskCustomers(this.answer, {this.bookings = const {}});

  final DeskCustomers answer;
  final Map<String, List<DeskCustomerBooking>> bookings;

  @override
  Future<DeskCustomers> read(String workspaceId) async => answer;

  @override
  Future<List<DeskCustomerBooking>> bookingsOf(String workspaceId, String memberId) async =>
      bookings[memberId] ?? const []; // empty-ok: a customer without bookings has none to show
}
