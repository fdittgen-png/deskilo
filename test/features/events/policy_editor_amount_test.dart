// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The amount above which a validation is asked, in the editor of a rule: read and written in the currency of the business,
// kept as it is stored when nobody touches it, and refused in words when it is no amount.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/features/events/domain/validation_policy.dart';
import 'package:deskilo/features/events/presentation/widgets/policy_editor_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/screens/validation_settings.dart';

final _field = find.byKey(const Key('validation-min-amount'));
final _text = find.descendant(of: _field, matching: find.byType(EditableText));

/// The rule on payments with the amount [cents] in the smallest unit of the currency.
ValidationPolicy _rule(int cents) => ValidationPolicy(
  workspaceId: 'ws-1',
  eventType: 'payment',
  requiredCount: 1,
  adminsMayValidate: true,
  eligibleAdminIds: const [],
  ownerRequired: false,
  validatorScope: 'members',
  sequential: true,
  minAmountCents: cents,
);

/// Opens the editor of [_rule] in a business that keeps its books in [currency]; the list returned receives what is saved.
Future<List<ValidationPolicy>> _open(WidgetTester tester, String currency, int cents, {Size? size, double? textScale, Locale? locale}) async {
  final saved = <ValidationPolicy>[];
  await pumpApp(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            final rule = await showModalBottomSheet<ValidationPolicy>(
              context: context,
              isScrollControlled: true,
              builder: (_) => PolicyEditorSheet(
                title: 'Payment',
                initial: _rule(cents),
                admins: const [],
                people: const [],
                ownerCount: 1,
                currency: currency,
                scopesOn: true,
                chainOn: true,
              ),
            );
            if (rule != null) saved.add(rule);
          },
          child: const Text('Open'),
        ),
      ),
    ),
    overrides: [if (locale != null) appFormatProvider.overrideWithValue(AppFormat(locale: locale.languageCode, currencyCode: currency))],
    size: size ?? const Size(900, 1600),
    textScale: textScale,
    locale: locale,
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
  return saved;
}

/// Enters [text] as the amount, when given, and saves.
Future<void> _save(WidgetTester tester, [String? text]) async {
  if (text != null) await tester.enterText(_text, text);
  await tester.ensureVisible(find.text('Save'));
  await tester.tap(find.text('Save'));
  await tester.pumpAndSettle();
}

/// What the amount field shows.
String _shown(WidgetTester tester) => tester.widget<EditableText>(_text).controller.text;

void main() {
  for (final (currency, typed, stored) in [('JPY', '5000', 5000), ('EUR', '50.25', 5025), ('KWD', '1.234', 1234)]) {
    testWidgets('$typed $currency is stored as $stored and read back as it was typed', (tester) async {
      final saved = await _open(tester, currency, 0);
      expect(_shown(tester), isEmpty);
      expect(find.descendant(of: _field, matching: find.textContaining(currency)), findsWidgets);
      await _save(tester, typed);
      expect(saved.single.minAmountCents, stored);

      final again = await _open(tester, currency, stored);
      expect(_shown(tester).replaceAll(',', ''), typed);
      await _save(tester);
      expect(again.single.minAmountCents, stored);
    });
  }

  testWidgets('a stored rule in yen reads as what it means and stays as it is stored', (tester) async {
    final saved = await _open(tester, 'JPY', 500000);
    expect(_shown(tester).replaceAll(',', ''), '500000');
    await _save(tester);
    expect(saved.single.minAmountCents, 500000);
  });

  testWidgets('an amount is read as the language writes it', (tester) async {
    final saved = await _open(tester, 'EUR', 5025, locale: const Locale('de'));
    expect(_shown(tester), '50,25');
    await tester.enterText(_text, '60,50');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(saved.single.minAmountCents, 6050);
  });

  testWidgets('an emptied field asks for every amount', (tester) async {
    final saved = await _open(tester, 'EUR', 5000);
    await _save(tester, '');
    expect(saved.single.minAmountCents, 0);
  });

  for (final (currency, typed, words) in [
    ('EUR', 'abc', 'abc'),
    ('EUR', '-5', '-5'),
    ('JPY', '50.5', '50.5'),
  ]) {
    testWidgets('"$typed" in $currency is refused under the field and can be corrected', (tester) async {
      final saved = await _open(tester, currency, 700);
      await _save(tester, typed);
      expect(saved, isEmpty);
      expect(_shown(tester), words);
      expect(tester.widget<TextField>(find.descendant(of: _field, matching: find.byType(TextField))).decoration!.errorText, isNotEmpty);
      await _save(tester, '80');
      expect(saved.single.minAmountCents, currency == 'JPY' ? 80 : 8000);
    });
  }

  testWidgets('on a phone with large text the refusal is brought into view', (tester) async {
    final saved = await _open(tester, 'KWD', 0, size: const Size(360, 640), textScale: 2);
    await tester.ensureVisible(_field);
    await _save(tester, '1.2345');
    expect(saved, isEmpty);
    expect(tester.takeException(), isNull);
    final place = tester.getRect(_field);
    expect(place.top < 640 && place.bottom > 0, isTrue, reason: 'the field stands at $place');
    await _save(tester, '1.234');
    expect(saved.single.minAmountCents, 1234);
  });

  testWidgets('a rule opened and saved on the page keeps its amount, its people and its order', (tester) async {
    final events = await pumpValidationSettings(tester, policies: [_rule(5000)], featureFlags: const {'validationChain': true, 'validationScopes': true});
    await tester.tap(find.text('Payment'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final stored = events.policies.last;
    expect((stored.minAmountCents, stored.validatorScope, stored.sequential), (5000, 'members', true));
  });
}
