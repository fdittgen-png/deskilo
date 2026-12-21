// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The studio's customers at the desk in memory, for the Demo and the tests: the answer given, as the server would scope
// it for the reader.
import '../domain/session_desk_customers.dart';

/// Answers the desk's customers it was given, in the server's order (by name).
class InMemoryDeskCustomers implements DeskCustomersPort {
  /// [answer] is what the reader is given: the desk's scope with every figure, or a practitioner's own clients.
  InMemoryDeskCustomers(this.answer);

  final DeskCustomers answer;

  @override
  Future<DeskCustomers> read(String workspaceId) async => answer;
}
