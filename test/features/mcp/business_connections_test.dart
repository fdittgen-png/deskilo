// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a moved business connects again, on the page of its owner: a line changes when the server says so, never by a press; the old
// server says what will have to be connected and which payments arrived late.
import 'package:deskilo/app/demo_business_move.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/mcp/presentation/business_move_screen.dart';
import 'package:deskilo/features/mcp/providers/business_connections_providers.dart';
import 'package:deskilo/features/workspace/domain/business_connections.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// A server that keeps no list.
class _OlderServer extends FakeBusinessMoveRepository {
  @override
  Future<BusinessConnections> connections(String workspaceId) => throw const PostgrestException(message: 'unknown', code: PgCode.pgrstFunctionNotFound);
}

/// The answer of a server, as it writes it.
BusinessConnections _read({required bool arrived, int? now, bool atRest = false}) => BusinessConnections.fromJson({
  'arrived': arrived,
  'at_rest': atRest,
  'known': true,
  'connections': [
    {'kind': 'payments', 'group': 'payments', 'name': 'stripe', 'had': 1, 'now': now},
    {'kind': 'something_new', 'group': 'x', 'name': '', 'had': 1, 'now': now},
  ],
  'first_run': atRest ? {'invoices': 3, 'reminders': 2, 'entries': 5} : null,
  'late': arrived
      ? <Object?>[]
      : [
          {'provider': 'stripe', 'number': 'cs_1', 'kind': 'payment', 'day': '2026-12-02', 'by_itself': true},
          {'provider': 'paypal', 'number': 'PP-2', 'kind': 'refund', 'day': '2026-12-03', 'by_itself': false},
        ],
});

/// Shows the page of the move over [server].
Future<void> _open(WidgetTester tester, FakeBusinessMoveRepository server, {Size size = const Size(390, 844), Locale? locale, double? textScale}) async {
  await pumpApp(tester, const BusinessMoveScreen(), size: size, locale: locale, textScale: textScale,
      overrides: standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), businessMove: server));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a line turns to connected again when the server says so, without a press', (tester) async {
    final server = FakeBusinessMoveRepository()..connected = _read(arrived: true, now: 0);
    await _open(tester, server);
    expect(find.text('Waits'), findsOneWidget);
    expect(find.byKey(const ValueKey('move-connection-open-payments')), findsOneWidget);
    expect(find.text('Tills and boards'), findsNothing, reason: 'the business never had a till');

    server.connected = _read(arrived: true, now: 1);
    ProviderScope.containerOf(tester.element(find.byType(BusinessMoveScreen))).invalidate(businessConnectionsProvider);
    await tester.pumpAndSettle();
    expect(find.text('Connected again'), findsWidgets);
    expect(find.text('Waits'), findsNothing);
    expect(find.byKey(const ValueKey('move-connection-open-payments')), findsNothing);
  });

  testWidgets('before the start: what the first run does, what waits, and nothing can be connected yet', (tester) async {
    await _open(tester, FakeBusinessMoveRepository()..connected = _read(arrived: true, now: 0, atRest: true));
    expect(find.textContaining('Invoices: 3. Reminders: 2. Recurring entries: 5.'), findsOneWidget);
    expect(find.text('This waits until it is connected again: Payment account.'), findsOneWidget);
    expect(find.byKey(const ValueKey('move-connections-at-rest')), findsOneWidget);
    expect(find.byKey(const ValueKey('move-connection-open-payments')), findsNothing);
  });

  testWidgets('the old server says what will be connected, and what arrived late', (tester) async {
    await _open(tester, FakeBusinessMoveRepository()..connected = _read(arrived: false));
    expect(find.text('What you will connect again'), findsOneWidget);
    expect(find.text('Waits'), findsNothing);
    expect(find.textContaining('Payment cs_1, stripe'), findsOneWidget);
    expect(find.text('The new server books it by itself.'), findsOneWidget);
    expect(find.textContaining('Refund PP-2, paypal'), findsOneWidget);
    expect(find.text('Compare it by hand with the books on the new server.'), findsOneWidget);
  });

  testWidgets('a copy that did not say it, and a server that keeps no list', (tester) async {
    await _open(tester, FakeBusinessMoveRepository()..connected = const BusinessConnections(arrived: true, known: false, connections: []));
    expect(find.byKey(const ValueKey('move-connections-unknown')), findsOneWidget);
    await _open(tester, _OlderServer());
    expect(find.byKey(const ValueKey('move-connections-unknown')), findsNothing);
    expect(find.byKey(const ValueKey('move-connections-retry')), findsNothing);
  });

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('German with large text fits ${size.width}', (tester) async {
      await _open(tester, FakeBusinessMoveRepository(), size: size, locale: const Locale('de'), textScale: 2);
      await tester.ensureVisible(find.byKey(const ValueKey('move-late')));
      expect(tester.takeException(), isNull);
    });
  }
}
