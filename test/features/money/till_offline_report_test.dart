// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4941 -- the reconnect report names each session apart: two sessions each with a refused sale 1, one with a missing number and a
// failed send, are shown under their own heading, so nothing of one is read as the other's.
import 'package:deskilo/features/money/domain/till_offline.dart';
import 'package:deskilo/features/money/domain/till_offline_queue.dart';
import 'package:deskilo/features/money/presentation/till_offline_mode.dart';
import 'package:deskilo/features/money/presentation/till_offline_report.dart';
import 'package:deskilo/features/workspace/providers/workspace_clock_providers.dart' show businessHadDateProvider;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

OfflineSaleResult _refused(String id) => OfflineSaleResult(seq: 1, requestId: id, accepted: false, reason: 'price', number: '', replayed: false);

void main() {
  final t0 = DateTime.utc(2026, 11, 24, 7);

  /// Shows [report], in a business that [hadDate] when it once had a chosen date.
  Future<void> open(WidgetTester tester, OfflineReport report, {bool hadDate = false}) async {
    await pumpApp(
      tester,
      Builder(builder: (c) => TextButton(onPressed: () => showOfflineReport(c, report), child: const Text('open'))),
      locale: const Locale('en'),
      overrides: [businessHadDateProvider.overrideWithValue(hadDate)],
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder inSession(int i, String key) => find.descendant(of: find.byKey(ValueKey('till-offline-session-$i')), matching: find.byKey(ValueKey(key)));

  testWidgets('a sale made before the date was set back says so; in a real business the reason is the clock of the device', (tester) async {
    const refused = OfflineSaleResult(seq: 1, requestId: 'a1', accepted: false, reason: 'clock', number: '', replayed: false);
    for (final (hadDate, said) in [(true, 'The date of this business was set back after the sale.'), (false, 'The device clock was ahead.')]) {
      await open(tester, OfflineReport(sessions: [OfflineSessionSync(sessionId: 'A', offlineSince: t0, results: const [refused])]), hadDate: hadDate);
      expect(tester.widget<Text>(find.byKey(const ValueKey('till-offline-refused-1'))).data, contains(said));
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('two sessions are reported apart, each under its own heading', (tester) async {
    await open(
      tester,
      OfflineReport(
        sessions: [
          OfflineSessionSync(sessionId: 'A', offlineSince: t0, results: [_refused('a1')], gaps: const [2], failure: StateError('no connection'), kept: 1),
          OfflineSessionSync(sessionId: 'B', offlineSince: t0.add(const Duration(hours: 3)), results: [_refused('b1')]),
        ],
      ),
    );
    expect(find.byKey(const ValueKey('till-offline-session-title')), findsNWidgets(2));
    expect(inSession(0, 'till-offline-refused-1'), findsOneWidget);
    expect(inSession(1, 'till-offline-refused-1'), findsOneWidget);
    expect(inSession(0, 'till-offline-gaps'), findsOneWidget);
    expect(inSession(1, 'till-offline-gaps'), findsNothing, reason: 'A\'s missing number is not B\'s');
    expect(inSession(0, 'till-offline-failure'), findsOneWidget);
    expect(inSession(0, 'till-offline-kept'), findsOneWidget);
    expect(inSession(1, 'till-offline-kept'), findsNothing);
  });

  testWidgets('one session is reported as before, without a heading', (tester) async {
    await open(tester, OfflineReport(sessions: [OfflineSessionSync(sessionId: 'A', offlineSince: t0, results: [_refused('a1')])]));
    expect(find.byKey(const ValueKey('till-offline-session-title')), findsNothing);
    expect(find.byKey(const ValueKey('till-offline-refused-1')), findsOneWidget);
  });
}
