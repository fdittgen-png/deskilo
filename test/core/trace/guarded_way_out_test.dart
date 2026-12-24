// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A guarded action that is refused shows the way out its feature gave, in that
// feature's own words, and the notice waits; a lost connection has no way out.
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/trace/feature_refusals.dart';
import 'package:deskilo/core/trace/guarded.dart';
import 'package:deskilo/core/trace/refusal_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/pump_app.dart';

/// A code no feature of the app words; the table below does, during a test.
const _code = PgCode.exclusionViolation;

/// Whether the test's table answers: tables are never taken out again, and
/// other test files may share this process.
var _registered = false;

/// A page whose button runs a guarded action that throws [error].
GoRouter _router(Exception error) => GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (context, _) => Scaffold(
        body: TextButton(
          onPressed: () => runGuarded(
            context,
            domain: 'test',
            message: 'save failed',
            errorText: 'generic',
            action: () async => throw error,
          ),
          child: const Text('save'),
        ),
      ),
    ),
    GoRoute(path: '/shelf', builder: (_, _) => const Scaffold(body: Text('the shelf'))),
  ],
);

void main() {
  setUpAll(
    () => FeatureRefusals.register(
      (l10n, code, details) => _registered && code == _code ? 'The shelf is full.' : null,
      link: (l10n, code, details) =>
          _registered && code == _code ? const RefusalAction.open('Open the shelf', '/shelf') : null,
    ),
  );
  setUp(() => _registered = true);
  tearDown(() => _registered = false);

  testWidgets('the button says what the feature named it and opens its page', (tester) async {
    final router = _router(const PostgrestException(message: 'full', code: _code));
    addTearDown(router.dispose);
    await pumpApp(tester, null, router: router);
    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('The shelf is full.'), findsOneWidget);
    await tester.tap(find.text('Open the shelf'));
    await tester.pumpAndSettle();
    expect(find.text('the shelf'), findsOneWidget);
    expect(find.text('The shelf is full.'), findsNothing);
  });

  testWidgets('a refusal without a way out keeps closing by itself', (tester) async {
    final router = _router(const PostgrestException(message: 'no', code: PgCode.checkViolation));
    addTearDown(router.dispose);
    await pumpApp(tester, null, router: router);
    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();
    expect(find.text('generic'), findsOneWidget);
    expect(find.byType(SnackBarAction), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('generic'), findsNothing);
  });
}
