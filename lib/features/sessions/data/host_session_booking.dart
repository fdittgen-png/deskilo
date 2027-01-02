// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 PR 3b -- the booking port of one host the person's account names: every call goes through THAT host's own
// verified client (never the selected workspace's), its lease released after, so a place waited for in Me is taken or
// given back where it was read, whatever business is open. The calls are the booking page's own (1078, 1093), and the
// person's check-in to their own class (1097).
import '../../../core/backend/context_clients.dart' show ResolvedWorkspaceHost;
import '../../../core/data/host_read.dart';
import '../../../core/data/host_read_rpc.dart';
import '../domain/appointment_terms.dart';
import '../domain/session_booking.dart';
import 'supabase_session_booking.dart';

class HostSessionBooking implements SessionBookingPort, CancelTermsPort {
  HostSessionBooking(this._source, this._hostOf);

  final PersonalSource _source;
  final Future<ResolvedWorkspaceHost> Function(PersonalSource source) _hostOf;

  Future<T> _on<T>(Future<T> Function(SessionBookingPort port) call) async {
    final host = await verifiedPersonalHost(_hostOf, _source);
    try {
      return await call(SupabaseSessionBooking(host.client));
    } finally {
      host.lease?.release();
    }
  }

  @override
  Future<List<BookableSession>> upcoming(String workspaceId, {required DateTime from, required DateTime to}) =>
      _on((port) => port.upcoming(workspaceId, from: from, to: to));

  @override
  Future<Map<String, SessionTeacher>> teachers(String workspaceId) => _on((port) => port.teachers(workspaceId));

  @override
  Future<List<MySessionBooking>> bookingsOf(String workspaceId, String memberId) =>
      _on((port) => port.bookingsOf(workspaceId, memberId));

  @override
  Future<SessionBookingAnswer> book(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required String memberId,
  }) => _on((port) => port.book(workspaceId, requestId: requestId, sessionId: sessionId, memberId: memberId));

  @override
  Future<CancelTerms> cancelTerms(String workspaceId, {required String bookingId}) => _on(
    (port) => switch (port) {
      final CancelTermsPort terms => terms.cancelTerms(workspaceId, bookingId: bookingId),
      _ => throw UnsupportedError('this host does not say what a cancellation costs'),
    },
  );

  @override
  Future<SessionBookingAnswer> cancel(String workspaceId, {required String requestId, required String bookingId}) =>
      _on((port) => port.cancel(workspaceId, requestId: requestId, bookingId: bookingId));

  @override
  Future<SessionBookingAnswer> move(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required String sessionId,
  }) => _on((port) => port.move(workspaceId, requestId: requestId, bookingId: bookingId, sessionId: sessionId));

  @override
  Future<SessionBookingAnswer> checkIn(String workspaceId, {required String requestId, required String bookingId}) =>
      _on((port) => port.checkIn(workspaceId, requestId: requestId, bookingId: bookingId));
}
