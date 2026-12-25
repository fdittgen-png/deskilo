// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A refused decision on one's own names the people who can take it the same way as the page it stands on.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/core/trace/guarded.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  /// What a page says after the server refused a decision on one's own and named Ada Holm.
  Future<void> refuse(WidgetTester tester, {bool? recording}) async {
    final page = MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => runGuarded(
              context,
              domain: 'money',
              message: 'release failed',
              errorText: 'Not released.',
              action: () async => throw const PostgrestException(
                message: 'own decision',
                code: DkCode.dkx11,
                details: '{"problem": "self", "who": ["Ada Holm"], "more": 0}',
              ),
            ),
            child: const Text('release'),
          ),
        ),
      ),
    );
    if (recording == null) {
      await tester.pumpWidget(page);
    } else {
      await tester.pumpWidget(
        ProviderScope(overrides: [recordingPrivacyProvider.overrideWithValue(recording)], child: page),
      );
    }
    await tester.tap(find.text('release'));
    await tester.pump();
  }

  testWidgets('the refusal of a release names people as the page beside it does', (tester) async {
    await refuse(tester, recording: true);
    expect(find.textContaining('Ada Holm'), findsNothing);
    expect(find.textContaining(recordingName('Ada Holm', 'Ada Holm')), findsOneWidget);
  });

  testWidgets('otherwise, and without a scope, the names stand as the server gave them', (tester) async {
    await refuse(tester, recording: false);
    expect(find.textContaining('Ada Holm'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await refuse(tester);
    expect(find.textContaining('Ada Holm'), findsOneWidget);
  });
}
