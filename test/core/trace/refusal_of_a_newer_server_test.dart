// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A server newer than the app refuses with a code the app has no words for, or
// with details of a shape it does not know. A person then still reads a
// sentence of the app: never the server's own text, never the code alone, and
// the page stays as it was. The words of all features are registered
// (test/flutter_test_config.dart), as in the app.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/trace/guarded.dart';
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// A code of the server's own form that no server has.
const _unknownCode = 'DKZ99';

/// The server's words, which nobody is to read.
const _serverSaid = 'raise_exception at plpgsql line 12';

/// What the page says when it knows nothing better.
const _generic = 'Something went wrong. Please try again.';

/// Details this app does not know: none, another object, another kind of value, and no JSON at all.
const _oddDetails = [null, '', '{"since_later": {"a": [1]}}', '[1, 2]', '7', 'null', '{"reason": 3, "number": {}}', 'not JSON {'];

/// The refusal [code] as the server sends it.
PostgrestException _refused(String code, String? details) =>
    PostgrestException(message: _serverSaid, code: code, details: details);

/// Shows a page with one button whose action is refused with [error], and presses it.
Future<void> _refuseOnPage(WidgetTester tester, Exception error) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => runGuarded(
              context,
              domain: 'test',
              message: 'thing failed',
              errorText: _generic,
              action: () async => throw error,
            ),
            child: const Text('go'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('go'));
  await tester.pumpAndSettle();
}

/// The page still stands, and neither the server's words nor [code] are on it.
void _pageStands(WidgetTester tester, String code) {
  expect(tester.takeException(), isNull);
  expect(find.text('go'), findsOneWidget);
  expect(find.textContaining(_serverSaid), findsNothing);
  expect(find.textContaining(code), findsNothing);
}

void main() {
  test('the code is one no server has', () => expect(DkCode.known, isNot(contains(_unknownCode))));

  for (final MapEntry(key: language, value: l10n) in {
    for (final l in AppLocalizations.supportedLocales) l.languageCode: lookupAppLocalizations(l),
  }.entries) {
    test('$language: a code without words leaves the sentence to the page, whatever its details are', () {
      for (final details in _oddDetails) {
        final error = _refused(_unknownCode, details);
        expect(knownRefusalText(l10n, error), isNull, reason: '$details');
        expect(refusalLinkOf(l10n, error), isNull, reason: '$details');
        expect(guardedFailureText(l10n, error, otherwise: _generic), _generic, reason: '$details');
      }
    });

    test('$language: a known code keeps a sentence of the app when its details are not known', () {
      for (final code in DkCode.known) {
        for (final details in _oddDetails) {
          final said = guardedFailureText(l10n, _refused(code, details), otherwise: _generic);
          refusalLinkOf(l10n, _refused(code, details));
          expect(said.trim(), isNotEmpty, reason: '$code $details');
          expect(said, isNot(anyOf(contains(_serverSaid), equals(code))), reason: '$code $details');
        }
      }
    });
  }

  testWidgets('an action refused with a code without words says the words of its page', (tester) async {
    await _refuseOnPage(tester, _refused(_unknownCode, '{"since_later": 1}'));
    expect(find.text(_generic), findsOneWidget);
    _pageStands(tester, _unknownCode);
  });

  for (final code in [DkCode.dkr04, DkCode.dkr05]) {
    testWidgets('$code says its own sentence with details of any shape', (tester) async {
      final l10n = lookupAppLocalizations(const Locale('en'));
      final sentence = code == DkCode.dkr04 ? l10n.refusalCurrencyWithdrawn : l10n.refusalServerTakesNoBusiness;
      for (final details in _oddDetails) {
        await _refuseOnPage(tester, _refused(code, details));
        expect(find.text(sentence), findsOneWidget, reason: '$details');
        _pageStands(tester, code);
        await tester.pumpWidget(const SizedBox());
      }
    });
  }
}
