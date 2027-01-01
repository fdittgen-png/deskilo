// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person reads when the server was too slow or its database went away: "nothing was saved" only when that is
// certain, "we do not know" when it is not, and no business reason for either.
import 'package:deskilo/core/backend/write_may_be_saved.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/data/app_failure_from.dart';
import 'package:deskilo/core/trace/guarded.dart';
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/core/trace/server_answer_text.dart';
import 'package:deskilo/features/reservations/domain/reservation_refusal.dart';
import 'package:deskilo/features/reservations/presentation/booking_error_text.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _tooSlow = 'The server was too slow and stopped. Nothing was saved. Try again.';
const _noAnswer = 'The server did not answer. We do not know whether it was saved. Look before you try again.';

const _undone = [
  PgCode.queryCanceled,
  PgCode.tooManyConnections,
  PgCode.pgrstNoConnection,
  PgCode.pgrstInternalConnection,
  PgCode.pgrstSchemaCacheConnection,
  PgCode.pgrstPoolTimeout,
];
const _broken = [PgCode.adminShutdown, PgCode.crashShutdown, PgCode.cannotConnectNow, '08006'];

/// The database's answer with [code]; its details hold the words of a lost connection, as a gateway writes them.
PostgrestException _answer(String code) =>
    PostgrestException(message: 'the server said', code: code, details: 'connection refused');

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  /// Every place that words a failure, by its name.
  final Map<String, String? Function(Object error)> words = {
    'serverAnswerText': (e) => serverAnswerText(en, e),
    'guardedFailureText': (e) => guardedFailureText(en, e, otherwise: 'generic'),
    'bookingErrorText': (e) => bookingErrorText(en, e, 'generic'),
  };
  for (final MapEntry(key: name, value: say) in words.entries) {
    test('$name: too slow says nothing was saved, a broken connection says it is not known', () {
      for (final code in _undone) {
        expect(say(_answer(code)), _tooSlow, reason: code);
        expect(say(appFailureFrom(_answer(code))), _tooSlow, reason: '$code, converted');
      }
      for (final code in _broken) {
        expect(say(_answer(code)), _noAnswer, reason: code);
      }
    });
  }

  test('knownRefusalText: too slow says it; a broken connection does not, for it words failed reads too', () {
    for (final code in _undone) {
      expect(knownRefusalText(en, _answer(code)), _tooSlow, reason: code);
      expect(knownRefusalText(en, appFailureFrom(_answer(code))), _tooSlow, reason: '$code, converted');
    }
    for (final code in _broken) {
      expect(knownRefusalText(en, _answer(code)), isNull, reason: code);
    }
  });

  test('a booking the server stopped, as the booking commands raise it, says so too', () {
    final stopped = _answer(PgCode.queryCanceled);
    final refused = ReservationRefused(ReservationRefusal.fromServer(code: stopped.code, message: stopped.message), cause: stopped);
    expect(bookingErrorText(en, refused, 'generic'), _tooSlow);
    const taken = PostgrestException(message: 'no', code: DkCode.dkk19);
    final full = ReservationRefused(ReservationRefusal.fromServer(code: taken.code, message: taken.message), cause: taken);
    expect(bookingErrorText(en, full, 'generic'), isNot(anyOf(_tooSlow, _noAnswer, 'generic')));
  });

  test('a refusal and a lost socket keep their own words', () {
    const refusal = PostgrestException(message: 'no', code: DkCode.dki07);
    expect(serverAnswerText(en, refusal), isNull);
    expect(serverAnswerText(en, StateError('no')), isNull);
    expect(serverAnswerText(en, const PostgrestException(message: 'bad gateway', code: '502')), isNull);
    final lost = ClientException('Connection closed');
    expect(serverAnswerText(en, lost), isNull);
    expect(guardedFailureText(en, lost, otherwise: 'generic'), en.errorConnectionLost);
    expect(guardedFailureText(en, StateError('no'), otherwise: 'generic'), 'generic');
  });

  test('the two sentences are two in every language', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      final slow = serverAnswerText(l10n, _answer(PgCode.queryCanceled));
      final gone = serverAnswerText(l10n, _answer(PgCode.adminShutdown));
      expect(slow, isNotEmpty, reason: '$locale');
      expect(gone, isNotEmpty, reason: '$locale');
      expect(slow, isNot(gone), reason: '$locale');
      if (locale.languageCode != 'en') expect(slow, isNot(_tooSlow), reason: '$locale is translated');
    }
  });

  test('serverAnswered: a server that stopped answered; a broken connection did not', () {
    for (final code in _undone) {
      expect(serverAnswered(_answer(code)), isTrue, reason: code);
      expect(serverAnswered(appFailureFrom(_answer(code))), isTrue, reason: '$code, converted');
      expect(serverAnswered(afterUnknown(_answer(code), earlier: true)), isFalse, reason: '$code, after a lost answer');
    }
    for (final code in _broken) {
      expect(serverAnswered(_answer(code)), isFalse, reason: code);
      expect(serverAnswered(appFailureFrom(_answer(code))), isFalse, reason: '$code, converted');
    }
    expect(serverAnswered(const PostgrestException(message: 'bad gateway', code: '502')), isTrue, reason: 'as before');
    expect(serverAnswered(const PostgrestException(message: 'no', code: DkCode.dki07)), isTrue);
    expect(serverAnswered(ClientException('Connection closed')), isFalse);
  });

  test('writeMayBeSaved: never after everything was undone, always after a broken connection', () {
    for (final code in _undone) {
      expect(writeMayBeSaved(_answer(code)), isFalse, reason: code);
      expect(writeMayBeSaved(appFailureFrom(_answer(code))), isFalse, reason: '$code, converted');
    }
    for (final code in _broken) {
      expect(writeMayBeSaved(_answer(code)), isTrue, reason: code);
    }
    expect(writeMayBeSaved(const PostgrestException(message: 'bad gateway', code: '502')), isTrue);
    expect(writeMayBeSaved(const PostgrestException(message: 'no', code: DkCode.dki07)), isFalse);
  });

  testWidgets('a guarded action says it, not its own text and not "no connection"', (tester) async {
    Object thrown = _answer(PgCode.queryCanceled);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => runGuarded(
                context,
                domain: 'test',
                message: 'thing failed',
                errorText: 'generic',
                action: () async => Error.throwWithStackTrace(thrown, StackTrace.current),
              ),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text(_tooSlow), findsOneWidget);
    // the first notice leaves before the next is shown
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    thrown = _answer(PgCode.adminShutdown);
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text(_noAnswer), findsOneWidget);
    expect(find.text('generic'), findsNothing);
  });

  test('a request sent again and stopped is worded as not known, by every text that words a server that stopped', () {
    for (final code in _undone) {
      final again = afterUnknown(_answer(code), earlier: true);
      expect(knownRefusalText(en, again), _noAnswer, reason: code);
      expect(serverAnswerText(en, again), _noAnswer, reason: code);
    }
  });
}
