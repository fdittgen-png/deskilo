// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The app reads the answers a business cannot do without as the server gives
// them. contracts/consumer/answers notes for each of these functions what
// kinds of value an answer is made of, case by case, and the database tests
// hold real answers to the notes. Here each noted case becomes a sample that
// goes through the reader the app uses:
//
// - it reads every case without an error,
// - it asks for no name the notes do not know,
// - every function of the notes has its reader in the table below.
import 'dart:async';
import 'dart:io';

import 'package:deskilo/core/demo/data/stores.dart';
import 'package:deskilo/core/devices/data/supabase_device_boards.dart';
import 'package:deskilo/core/instance/data/app_availability_rows.dart';
import 'package:deskilo/core/validation/pending_validation.dart';
import 'package:deskilo/features/auth/domain/identity_binding.dart';
import 'package:deskilo/features/money/data/invoice_preview_decoder.dart';
import 'package:deskilo/features/money/data/supabase_counter_till.dart';
import 'package:deskilo/features/money/data/supabase_payment_gateway_repository.dart';
import 'package:deskilo/features/money/data/tse_lifecycle.dart';
import 'package:deskilo/features/money/domain/business_receivables.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/customer_statement.dart';
import 'package:deskilo/features/money/domain/guest_pass.dart';
import 'package:deskilo/features/money/domain/invoice_commands.dart';
import 'package:deskilo/features/money/domain/invoice_mail.dart';
import 'package:deskilo/features/money/domain/member_account.dart';
import 'package:deskilo/features/money/domain/previewed_document.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/money/domain/till_day.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo/features/money/domain/till_invoice_payment.dart';
import 'package:deskilo/features/profile/data/supabase_profile_repository.dart';
import 'package:deskilo/features/reservations/data/supabase_reservation_repository.dart';
import 'package:deskilo/features/reservations/data/supabase_series_previewer.dart';
import 'package:deskilo/features/reservations/domain/booking_price.dart';
import 'package:deskilo/features/reservations/domain/my_reservations.dart';
import 'package:deskilo/features/reservations/domain/reservation_repository.dart';
import 'package:deskilo/features/reservations/domain/series_preview.dart';
import 'package:deskilo/features/sessions/data/supabase_session_booking.dart';
import 'package:deskilo/features/sessions/domain/appointments.dart';
import 'package:deskilo/features/sessions/domain/class_feed_from_json.dart';
import 'package:deskilo/features/sessions/domain/my_sessions.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/domain/session_door.dart';
import 'package:deskilo/features/sessions/domain/session_room_reservations.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/visits/domain/guest_participation.dart';
import 'package:deskilo/features/workspace/data/supabase_business_start.dart';
import 'package:deskilo/features/workspace/data/supabase_feature_choices.dart';
import 'package:deskilo/features/workspace/data/supabase_kiosk_devices.dart';
import 'package:deskilo/features/workspace/data/supabase_workspace_repository.dart';
import 'package:deskilo/features/workspace/domain/business_kind.dart';
import 'package:deskilo/features/workspace/domain/business_start.dart';
import 'package:deskilo/features/workspace/domain/invitation_answer.dart';
import 'package:deskilo/features/workspace/domain/workspace_readiness.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../tool/consumer_contract/answer_blocks.dart';
import '../../../tool/consumer_contract/answer_notes.dart';
import '../../helpers/answer_samples.dart';

/// Reads an answer as the app does.
typedef _Reader = FutureOr<Object?> Function(Object? answer);

/// A server that answers every function with [answer], and every table with no
/// rows.
class _Server implements SupabaseClient {
  _Server(this.answer);

  final Object? answer;

  @override
  PostgrestFilterBuilder<T> rpc<T>(String fn, {Map<String, dynamic>? params, dynamic get = false}) => _Rows<T>(answer as T);

  @override
  SupabaseQueryBuilder from(String table) => _Table();

  @override
  Object? noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

/// A table without rows.
class _Table implements SupabaseQueryBuilder {
  @override
  PostgrestFilterBuilder<PostgrestList> select([String columns = '*']) => _Rows<PostgrestList>([]);

  @override
  Object? noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

/// A request that has its [answer] already; what narrows it changes nothing.
class _Rows<T> implements PostgrestFilterBuilder<T> {
  _Rows(this.answer);

  final T answer;

  @override
  Future<U> then<U>(FutureOr<U> Function(T value) onValue, {Function? onError}) =>
      Future.value(answer).then(onValue, onError: onError);

  @override
  Object? noSuchMethod(Invocation invocation) => this;
}

/// Reads each element of a list with [read].
_Reader _each(Object? Function(Object? row) read) => (a) => [for (final row in a! as List) read(row)];

/// Reads through [ask], a call of a repository, with a server that gives the
/// answer.
_Reader _by(Future<Object?> Function(SupabaseClient client) ask) => (a) => ask(_Server(a));

/// [answer] as the object it is.
Map<String, dynamic> _row(Object? answer) => (answer! as Map).cast<String, dynamic>();

/// The reservations as [client] serves them.
SupabaseReservationRepository _reservations(SupabaseClient client) =>
    SupabaseReservationRepository(client, InMemoryCacheStore());

final _day = DateTime.utc(2026, 1, 5, 9);

/// The reader of each function of the notes.
final _readers = <String, _Reader>{
  // sign-in and businesses
  'app_availability_v1': appAvailabilityFromJson,
  'create_business_v1': _by((c) => SupabaseBusinessStart(c).create(
    const {},
    const BusinessStart(kind: ReviewedKind(kind: 'shop', moreKinds: [], version: 1, digest: 'd'), flags: {}),
  )),
  'feature_choices_v1': _by((c) => SupabaseFeatureChoices(c).choices('w')),
  'finalize_identity_binding': IdentityBindingStatus.fromJson,
  'invitation_preview': InvitationAnswer.fromJson,
  'join_by_invitation': InvitationAnswer.fromJson,
  'list_all_workspaces': _by((c) => SupabaseWorkspaceRepository(c).fetchAllWorkspaces()),
  'member_profiles': _by((c) => SupabaseProfileRepository(c).fetchProfiles('w', ['u'])),
  'my_database_capabilities': DatabaseCapabilities.fromJson,
  'my_identity_status': IdentityBindingStatus.fromJson,
  'workspace_readiness': ReadinessSection.listFromJson,
  // bookings
  'book_appointment_once': AppointmentAnswer.fromJson,
  'book_session_once': SessionBookingAnswer.fromJson,
  'booking_prices': _each(BookingPrice.fromRow),
  'cancel_session_booking': SessionBookingAnswer.fromJson,
  'class_feed_v1': classFeedFromJson,
  'convert_to_series': _by((c) => _reservations(c).convertToSeries(
    'r', start: _day, end: _day, pattern: SeriesPattern.weekly, until: _day,
  )),
  'create_series': _by((c) => _reservations(c).createSeries(
    workspaceId: 'w', firstStart: _day, firstEnd: _day, pattern: SeriesPattern.weekly, until: _day,
  )),
  'my_reservations_page_v1': (a) => MyReservationsPage.decode(a, source: 'here'),
  'my_sessions_page_v1': MySessionsPage.decode,
  'preview_series': _by((c) => SupabaseSeriesPreviewer(c).preview(SeriesAsk(
    workspaceId: 'w', firstStart: _day, firstEnd: _day, pattern: SeriesPattern.weekly, until: _day,
  ))),
  'reservation_request_outcome': RequestOutcome.fromJson,
  'reserve_session_room_once': RoomReservationAnswer.fromJson,
  'session_free_times_v1': _each(FreeTime.fromJson),
  'session_places_v1': _by((c) => SupabaseSessionBooking(c).upcoming('w', from: _day, to: _day)),
  // doors
  'enrol_kiosk_device_v1': _by((c) => SupabaseKioskDevices(c).enrol('w', 'n')),
  'issue_my_badge': _by((c) => SupabaseWorkspaceRepository(c).issueMyBadge('w')),
  'kiosk_act': _by((c) => _reservations(c).kioskAct(workspaceId: 'w', badgeToken: 'b', action: 'check_in')),
  'kiosk_devices_v1': _by((c) => SupabaseKioskDevices(c).list('w')),
  'kiosk_identify': _by((c) => _reservations(c).kioskIdentify(workspaceId: 'w', badgeToken: 'b')),
  'my_guest_participations': GuestParticipation.listFromJson,
  'sell_guest_pass': (a) => GuestPassSale.fromJson(_row(a)),
  'session_check_in_door_v1': DoorCheckIn.fromJson,
  'session_check_in_me_v1': SessionBookingAnswer.fromJson,
  'session_check_in_v1': RosterAnswer.fromJson,
  'session_late_check_in_v1': RosterAnswer.fromJson,
  'session_mark_attendance_v1': RosterAnswer.fromJson,
  'session_roster_v1': SessionRoster.fromJson,
  'session_walk_in_v1': RosterAnswer.fromJson,
  // invoices and payments
  'apply_payment_to_invoices': PaymentApplied.fromJson,
  'business_receivables_page_v1': (a) => ReceivablesPage.fromJson(a, clock: (at) => at),
  'customer_statement_v1': (a) => CustomerStatement.fromJson(a, clock: (at) => at),
  'invoice_email_state_v1': InvoiceMailView.fromJson,
  'issue_standalone_invoice_v1': StandaloneIssued.fromJson,
  'member_account': (a) => MemberAccount.fromJson(_row(a)),
  'member_statement': (a) => Statement.fromRpc(_row(a)),
  'payment_credentials_status': _by((c) => SupabasePaymentGatewayRepository(c).fetchPaymentGatewayStatus('w')),
  'payment_invoice_capacity_v1': _each(InvoiceCapacity.fromJson),
  'preview_invoice': decodeInvoicePreview,
  'preview_standalone_invoice_v1': PreviewedDocument.fromJson,
  'request_invoice_issue_v1': _issued,
  'resolve_invoice_email_v1': InvoiceMailSend.fromJson,
  'take_invoice_payment_v1': InvoicePaymentTaken.fromJson,
  // the till
  'counter_day_close_v1': DayReport.fromJson,
  'counter_day_report_v1': DayReport.fromJson,
  'counter_invoice_payment_v1': TillInvoicePaid.fromJson,
  'counter_item_lots_v1': tillLotsOf,
  'counter_readiness_v1': TillReadiness.fromJson,
  'counter_receipt_draft_v1': (a) => (tseSyncOf(a), TillDraft.fromJson(a)),
  'counter_receipt_finalize_v1': TillSold.fromJson,
  'counter_selling_places_v1': TillSellingPlaces.fromJson,
  'counter_session_close_v1': DrawerClosed.fromJson,
  'counter_session_expected_v1': DrawerCash.fromJson,
  'counter_session_open_v1': DrawerOpened.fromJson,
  'counter_tender_request_v1': TillCardAsked.fromJson,
  'counter_tender_resolve_v1': _by((c) => SupabaseCounterTill(c).resolveCard(
    'w', requestId: 'r', tenderId: 't', outcome: 'accepted',
  )),
  'till_terminals_v1': _each(SupabaseTillBoards.boardOf),
};

/// An invoice that is issued, or waits for somebody's approval: that comes as
/// an exception and is an answer the app shows.
Object? _issued(Object? answer) {
  try {
    return applyOrPending(answer);
  } on PendingValidationException catch (e) {
    return e;
  }
}

/// The values that mean something to a reader, by function and path. With any
/// other it would stop before it has read the rest.
const _words = <String, Map<String, Object>>{
  'booking_prices': {'[].kind': 'charge'},
  'feature_choices_v1': {'choices[].key': 'services', 'choices[].source': 'by_hand'},
  'finalize_identity_binding': {'status': 'verified'},
  'my_database_capabilities': {'mcp_eligibility': 'requested'},
  'my_identity_status': {'status': 'verified'},
  'my_reservations_page_v1': {'items[].status': 'reserved', 'items[].place_kind': 'seat'},
  'my_sessions_page_v1': {'items[].state': 'booked'},
  'request_invoice_issue_v1': {'pending@it waits for approval': true},
  'till_terminals_v1': {'[].status': 'paired'},
};

/// The keys of the objects whose names are data, where the reader knows them.
const _keys = <String, List<String>>{
  'payment_credentials_status': ['paypal', 'stripe'],
};

/// Every name that stands in quotes in the files of the readers of [function].
Set<String> _namesIn(Iterable<String> files) => {
  for (final f in files)
    for (final m in RegExp("'([a-z][a-z0-9_]*)'").allMatches(File(f).readAsStringSync())) m[1]!,
};

void main() {
  final notes = notesByFunction();
  // Which files read the answer of a function: the newest contract says so.
  final contract = answersOfNewestRelease();

  test('every function of the notes has its reader here, and no other', () {
    expect(_readers.keys.toSet(), notes.keys.toSet());
  });

  notes.forEach((function, note) {
    test('$function is read in every case', () async {
      final files = {for (final reader in contract[function]?.keys ?? const <String>[]) reader.split(' ').last};
      final others = _namesIn(files.where((f) => File(f).existsSync()));
      var asked = 0;
      for (final c in note.cases) {
        final sample = AnswerSample(note, c, words: _words[function] ?? const {}, keys: _keys[function] ?? const ['key'], others: others);
        try {
          await _readers[function]!(sample.answer);
        } on Object catch (e, st) {
          Error.throwWithStackTrace(TestFailure('$function, "$c": the app does not read what the notes say: $e'), st);
        }
        expect(
          sample.unknown,
          isEmpty,
          reason:
              '$function, "$c": the app asks for names no noted answer has. Does the server give them? Then ask for them '
              'in ${testOfFunction(function)} and take the notes again (tool/consumer_answers.dart)',
        );
        asked += sample.asked;
      }
      expect(asked, greaterThan(0), reason: 'nothing was read');
    });
  });

  group('a sample', () {
    final note = AnswerNotes({'only'}.toList(), {
      root: Note('object'),
      'on': Note('flag'),
      'inner': Note('object'),
      'inner.id': Note('text'),
    });

    test('tells a name that is not there from a value that is false', () {
      final sample = AnswerSample(note, 'only');
      final r = JsonReader.of(sample.answer);
      expect(r.isTrue('on'), isFalse);
      expect(sample.unknown, isEmpty);
      expect(r.isTrue('off'), isFalse);
      expect(sample.unknown, {'off'});
    });

    test('names what is asked for in a copy of an object within the answer', () {
      final sample = AnswerSample(note, 'only', others: {'id', 'gone'});
      final inner = JsonReader.of(sample.answer).objectOrNull('inner')!;
      expect(inner.string('id'), 'text');
      expect(
        () => inner.stringOrNull('gone'),
        throwsA(isA<JsonShapeException>().having((e) => '$e', 'words', allOf(contains('inner.gone'), contains('NameNotNoted')))),
      );
    });
  });
}
