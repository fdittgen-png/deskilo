// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The hire of rooms where a test speaks of no price: nothing costs anything, and nobody is invoiced.
import 'package:deskilo/features/money/domain/standalone_invoice.dart' show StandaloneIssued;
import 'package:deskilo/features/sessions/domain/session_room_hire.dart';
import 'package:deskilo/features/sessions/domain/session_room_reservations.dart';

/// The prices of the reservations kept by [reservations] when it knows them, else those of a business without any.
SessionRoomHirePort roomHireOver(SessionRoomReservationPort reservations) => switch (reservations) {
  final SessionRoomHirePort hire => hire,
  _ => const NoRoomHire(),
};

/// A business whose rooms cost nothing.
class NoRoomHire implements SessionRoomHirePort {
  const NoRoomHire();

  @override
  Future<RoomHireQuote> quote(RoomHireAsk ask) async => const RoomHireNothing();

  @override
  Future<RoomHireRecord> record(String workspaceId, String reservationId) async => const RoomHireRecord();

  @override
  Future<Map<String, String>> customers(String workspaceId) async => const {};

  @override
  Future<void> linkCustomer(String workspaceId, String practitionerId, String? memberId) async {}

  @override
  Future<StandaloneIssued> invoice(String workspaceId, {required String reservationId, required String requestId}) =>
      throw StateError('nothing is invoiced where rooms cost nothing');
}
