// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Classes joined on request: what the person and the staff read when the server refuses a request, its decision or a
// direct booking of such a class, and the account lines of a decision (the person's notice and the staff's audit).
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_lines.dart';
import 'package:deskilo/features/sessions/presentation/session_refusal_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// The line of an event of [type] with [payload] about Bea: the person's own notice names her as its actor, the staff's
/// audit entry names Ana, who decided.
String _line(AppLocalizations l10n, EventType type, Map<String, dynamic> payload) => eventLine(
  l10n,
  WorkspaceEvent(
    id: 'e1',
    workspaceId: 'ws',
    type: type,
    action: EventAction.created,
    actorMemberId: type == EventType.sessionJoinRequest ? 'ana' : 'bea',
    subjectMemberId: 'bea',
    payload: payload,
    status: EventStatus.applied,
    createdAt: DateTime.utc(2026, 12, 21),
  ),
  const {'ana': 'Ana', 'bea': 'Bea'},
  const {},
  MoneyFormat('EUR', locale: null),
);

void main() {
  late AppLocalizations l10n;
  setUpAll(() async {
    registerSessionRefusals();
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });

  String? refused(String code, String details) =>
      knownRefusalText(l10n, PostgrestException(message: 'refused', code: code, details: details));

  test('each refusal of a request is said in the words of the issue, with the numbers the server names', () {
    expect(refused(DkCode.dko08, '{"reason": "request_needed"}'), 'This class takes requests — send a request');
    expect(refused(DkCode.dko08, '{"reason": "request_direct"}'), 'This class is booked directly — book a place');
    expect(refused(DkCode.dko08, '{"hours": 12, "reason": "requests_closed"}'), 'Requests close 12 hours before the start');
    expect(refused(DkCode.dko08, '{"reason": "request_waiting"}'), 'Your request is already waiting');
    expect(refused(DkCode.dko08, '{"reason": "request_full"}'), 'The class is full — your request was not accepted');
    expect(refused(DkCode.dko08, '{"max": 140, "reason": "message_too_long"}'), l10n.refusalSessionRequestMessageLong(140));
    expect(refused(DkCode.dko08, '{"reason": "already_booked"}'), l10n.refusalSessionRequestBooked);
    expect(refused(DkCode.dko08, '{"reason": "own_request"}'), l10n.refusalSessionRequestOwn);
    expect(refused(DkCode.dko08, '{"state": "lapsed", "reason": "request_decided"}'), l10n.refusalSessionRequestDecided);
    expect(refused(DkCode.dko08, '{"max": 500, "reason": "reason_too_long"}'), 'The reason may hold at most 500 characters.');
    expect(refused(DkCode.dko08, '{"reason": "reason_too_long"}'), l10n.refusalSessionRequestReasonLong(500));
  });

  test('a withdrawal after the decision says so; any other unknown cancellation reads as before', () {
    expect(refused(DkCode.dko09, '{"state": "accepted", "reason": "request_decided"}'), l10n.refusalSessionRequestDecided);
    expect(refused(DkCode.dko09, '{"reason": "unknown"}'), l10n.refusalSessionCancelUnknown);
  });

  test('requests closed without a number falls back to the business default', () {
    expect(refused(DkCode.dko08, '{"reason": "requests_closed"}'), 'Requests close 24 hours before the start');
  });

  test('the person reads what the decision gave them, and the reason of a refusal', () {
    expect(_line(l10n, EventType.sessionRequestAccepted, {'request': {'outcome': 'booked'}}),
        'Your request was accepted: your place is booked');
    expect(_line(l10n, EventType.sessionRequestAccepted, {'request': {'outcome': 'waiting'}}),
        'Your request was accepted: you are on the waiting list');
    expect(_line(l10n, EventType.sessionRequestDeclined, {'request': {'reason': 'Advanced level only'}}),
        'Your request was not accepted: Advanced level only');
    expect(_line(l10n, EventType.sessionRequestDeclined, {'request': {'reason': '  '}}), 'Your request was not accepted');
  });

  test('the staff read who decided, or that the request lapsed', () {
    expect(_line(l10n, EventType.sessionJoinRequest, {'state': 'accepted', 'service': 'Yoga'}),
        'Ana accepted a request to join Yoga for Bea');
    expect(_line(l10n, EventType.sessionJoinRequest, {'state': 'declined', 'service': 'Yoga'}),
        'Ana declined a request to join Yoga for Bea');
    expect(_line(l10n, EventType.sessionJoinRequest, {'state': 'lapsed', 'service': 'Yoga'}),
        'A request to join Yoga lapsed unanswered for Bea');
  });

  test('the three types are read from the wire', () {
    expect(EventType.fromDb('session_request_accepted'), EventType.sessionRequestAccepted);
    expect(EventType.fromDb('session_request_declined'), EventType.sessionRequestDeclined);
    expect(EventType.fromDb('session_join_request'), EventType.sessionJoinRequest);
  });
}
