// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A whole level booked at the tablet: the receipt says that the business still decides when the server's answer says so,
// and shows the booking as done when the answer has no such field. The answer goes through the app's own adapter.
import 'dart:convert';

import 'package:deskilo/features/reservations/data/supabase_reservation_repository.dart';
import 'package:deskilo/features/reservations/domain/reservation_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/fake_reservation_repository.dart';
import '../../helpers/mock_providers.dart' show InMemoryCacheStore;
import '../../helpers/screens/kiosk_screen.dart' show pumpKiosk;

/// The demo's bookings whose acts at the tablet the app's own adapter sends, to a server that answers [_answer].
class _ActsThroughAdapter extends FakeReservationRepository {
  _ActsThroughAdapter(this._answer);

  final Map<String, Object?> _answer;

  /// The bodies the server received.
  final sent = <Map<String, dynamic>>[];

  late final _real = SupabaseReservationRepository(
    SupabaseClient(
      'http://127.0.0.1:54321',
      'sb_publishable_test',
      httpClient: MockClient((request) async {
        sent.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response(jsonEncode(_answer), 200,
            request: request, headers: {'content-type': 'application/json'});
      }),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    ),
    InMemoryCacheStore(),
  );

  @override
  Future<KioskAnswer> kioskAct({
    required String workspaceId,
    required String badgeToken,
    required String action,
    String? seatId,
    String? levelId,
    DateTime? startsAt,
    DateTime? endsAt,
  }) => _real.kioskAct(
    workspaceId: workspaceId,
    badgeToken: badgeToken,
    action: action,
    seatId: seatId,
    levelId: levelId,
    startsAt: startsAt,
    endsAt: endsAt,
  );
}

/// Frames enough for a sheet and an answer of the server; the kiosk's clock keeps a frame scheduled.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 7; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

/// Reserves the whole level at the tablet of a server that answers [answer], up to the receipt.
Future<void> _reserveLevel(WidgetTester tester, Map<String, Object?> answer) async {
  final bookings = _ActsThroughAdapter(answer);
  await pumpKiosk(tester, repo: bookings, bookableLevel: true, featureFlags: const {'levelBooking': true});
  for (final key in const ['kiosk-level-button', 'kiosk-reserve']) {
    await tester.tap(find.byKey(ValueKey(key)));
    await _frames(tester);
  }
  await tester.enterText(find.byKey(const ValueKey('kiosk-badge-field')), 'badge-token-9');
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await _frames(tester);
  expect(bookings.sent.single['p_level_id'], isNotNull);
  expect(find.byKey(const ValueKey('kiosk-success-card')), findsOneWidget);
}

/// Lets the receipt close by itself.
Future<void> _closeReceipt(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await _frames(tester);
  expect(find.byKey(const ValueKey('kiosk-success-card')), findsNothing);
}

void main() {
  testWidgets('a level that waits for a decision: the receipt says so', (tester) async {
    await _reserveLevel(tester, const {'action': 'reserve', 'reservation_id': 'res-9', 'pending': true});
    expect(find.text('Booked. The business still decides about it.'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsNothing);
    await _closeReceipt(tester);
  });

  testWidgets('an answer that does not speak of waiting: the receipt shows the booking as done', (tester) async {
    await _reserveLevel(tester, const {'action': 'reserve', 'reservation_id': 'res-9'});
    expect(find.text('Booked. The business still decides about it.'), findsNothing);
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
    await _closeReceipt(tester);
  });
}
