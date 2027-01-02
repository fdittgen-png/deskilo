// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person reads about the money before they press: price, length, practitioner and deposit of an appointment in the
// word of its invoice, and what its cancellation does to a deposit or to the price.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/sessions/domain/appointment_terms.dart';
import 'package:deskilo/features/sessions/domain/appointments.dart';
import 'package:deskilo/features/sessions/presentation/appointment_terms_lines.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _service = AppointmentService(
  id: 's1',
  name: 'Massage',
  durationMinutes: 60,
  practitioners: [AppointmentPractitioner(id: 'p1', name: 'Ana')],
);

/// The texts of the lines above the button, in French, for what the server answers.
Future<List<String>> _lines(WidgetTester tester, Map<String, Object?> answer) async {
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [appointmentTermsProvider.overrideWith((ref, key) async => AppointmentTerms.fromJson(answer))],
      child: const MaterialApp(
        locale: Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: AppointmentTermsLines(workspaceId: 'w', service: _service, practitionerId: 'p1')),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final shown = find.descendant(of: find.byKey(const ValueKey('appointment-terms')), matching: find.byType(Text));
  return [for (final t in tester.widgetList<Text>(shown)) t.data!];
}

/// The French sentences of a cancellation for what the server answers.
List<String> _said(Map<String, Object?> answer) => cancelTermsLines(
  lookupAppLocalizations(const Locale('fr')),
  const AppFormat(locale: 'fr', currencyCode: 'EUR'),
  CancelTerms.fromJson({'currency': 'EUR', ...answer}),
);

void main() {
  const france = <String, Object?>{
    'price_minor': 6000,
    'currency': 'EUR',
    'deposit_minor': 1500,
    'hold_until': '2027-01-04T09:30:00Z',
    'arrhes': true,
  };

  testWidgets('before the press: price, length, practitioner, and the deposit with the day it is due', (tester) async {
    final lines = await _lines(tester, france);
    expect(lines, hasLength(4));
    expect(lines[0], allOf(startsWith('Prix'), contains('60')));
    expect(lines[1], contains('60 min'));
    expect(lines[2], 'Avec Ana');
    expect(lines[3], allOf(startsWith('Arrhes'), contains('15'), matches(RegExp(r'\b4\b'))));
  });

  testWidgets('elsewhere the deposit keeps its ordinary word, and without one nothing is said of it', (tester) async {
    expect((await _lines(tester, {...france, 'arrhes': false})).last, startsWith('Acompte'));
    expect(await _lines(tester, {'price_minor': 3000, 'currency': 'EUR', 'deposit_minor': 0}), hasLength(3));
  });

  testWidgets('a price nobody gave is not called free', (tester) async {
    final lines = await _lines(tester, {'price_minor': 0, 'currency': 'EUR'});
    expect(lines.first, 'Aucun prix n’est indiqué pour cette prestation.');
  });

  test('the cancellation says what happens to the deposit, and why', () {
    expect(
      _said({'late': false, 'deposit_minor': 1500, 'arrhes': true}).single,
      allOf(contains('arrhes'), contains('rendues'), contains('encore gratuite')),
    );
    expect(
      _said({'late': true, 'deposit_minor': 1500, 'deposit_kept': true, 'arrhes': true}).single,
      allOf(contains('garde les arrhes'), contains('terminée')),
    );
    expect(_said({'late': true, 'deposit_minor': 1500, 'charged_minor': 6000}), hasLength(2));
  });

  test('without a deposit no word about one: late the price may be charged, in time nothing is said', () {
    expect(_said({'late': true, 'charged_minor': 3000}).single, allOf(contains('30,00'), isNot(contains('acompte'))));
    expect(_said({'late': false}), isEmpty);
  });

  test('terms that could not be read are said so, never guessed', () {
    const format = AppFormat(locale: 'en', currencyCode: 'EUR');
    final said = cancelTermsLines(lookupAppLocalizations(const Locale('en')), format, null);
    expect(said.single, contains('could not be read'));
  });
}
