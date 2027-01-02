// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4414 -- the shared failed read: worded by its kind, or by a typed
// refusal's own words, and Try again repeats the read either way.
import 'dart:async';
import 'dart:io';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/ui/async_read_body.dart';
import 'package:deskilo/features/workspace/presentation/widgets/note_record_open.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

final _en = AppLocalizationsEn();

Future<void> _pump(WidgetTester tester, Widget banner) => tester.pumpWidget(
  MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: banner),
  ),
);

/// A read the server stopped at its time limit, and one the app gave up on.
final _tooLong = <Object>[
  const PostgrestException(message: 'canceling statement', code: PgCode.queryCanceled),
  TimeoutException('no answer'),
];

void main() {
  testWidgets('a read that took too long says so, not that there is no connection', (tester) async {
    for (final error in _tooLong) {
      var retried = 0;
      await _pump(tester, ReadFailureBanner(error: error, onRetry: () => retried++));
      expect(find.text('This part took too long'), findsOneWidget, reason: '$error');
      expect(find.text(_en.readStateOffline), findsNothing);
      await tester.tap(find.byKey(const ValueKey('inline-banner-action')));
      expect(retried, 1);
    }
  });

  testWidgets('no network still reads as no connection', (tester) async {
    await _pump(tester, ReadFailureBanner(error: const SocketException('no route'), onRetry: () {}));
    expect(find.text(_en.readStateOffline), findsOneWidget);
  });

  testWidgets('a message about a read that took too long uses the same words', (tester) async {
    await _pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showRecordReadFailed(context, _tooLong.first, () {}),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    expect(find.text('This part took too long'), findsOneWidget);
    expect(find.text(_en.commonRetry), findsOneWidget);
  });

  testWidgets(
    'a plain failure is worded by its kind, and Try again asks again',
    (tester) async {
      var retried = 0;
      await _pump(
        tester,
        ReadFailureBanner(error: StateError('x'), onRetry: () => retried++),
      );
      expect(find.textContaining(_en.readStateFailed), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('inline-banner-action')));
      expect(retried, 1);
    },
  );

  testWidgets('a typed refusal is said in its own words, with the same retry', (
    tester,
  ) async {
    var retried = 0;
    await _pump(
      tester,
      ReadFailureBanner(
        error: StateError('x'),
        refusal: 'This quote is not yours to see.',
        retryKey: const ValueKey('quote-retry'),
        onRetry: () => retried++,
      ),
    );
    expect(find.text('This quote is not yours to see.'), findsOneWidget);
    expect(find.textContaining(_en.readStateFailed), findsNothing);
    await tester.tap(find.byKey(const ValueKey('quote-retry')));
    expect(retried, 1);
  });
}
