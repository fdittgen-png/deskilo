// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5227 -- a threshold of the tax reference store is typed as money of its own currency, never in minor units: the list
// shows it as money, the form starts from the stored amount in the reader's format, refuses more decimals than the
// currency holds under the field, and the store still receives integer minor units. At a phone (390) and a desk (1440).
import 'package:deskilo/core/demo/data/tax_reference_repository.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/instance/tax_reference_bundle_asset.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/money/presentation/screens/tax_reference_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/tax_reference_threshold_fields.dart';
import 'package:deskilo/features/money/providers/tax_reference_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _en = AppLocalizationsEn();

const _stampDuty = TaxReferenceRow(
  id: 'b1',
  country: 'IT',
  key: 'bollo',
  validFrom: '2020-01-01',
  value: ThresholdValue(cents: 7747, effect: 'stamp_duty', currency: 'EUR', chargeCents: 200),
  source: 'DPR 642/1972',
  confirmed: true,
);

FakeTaxReferenceRepository _store() => FakeTaxReferenceRepository([_stampDuty]);

Future<void> _pump(WidgetTester tester, FakeTaxReferenceRepository store, Size size) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(ProviderScope(
    overrides: [
      authStateProvider.overrideWith((ref) => Stream.value('admin-1')),
      taxReferenceRepositoryProvider.overrideWithValue(store),
      taxReferenceBundleLoaderProvider.overrideWithValue(() async => const TaxReferenceSet([])),
      clockProvider.overrideWithValue(FixedClock(DateTime.utc(2026, 10, 13))), realClockProvider.overrideWithValue(FixedClock(DateTime.utc(2026, 10, 13))),
    ],
    child: const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: Locale('en'),
      home: TaxReferenceScreen(canEdit: true),
    ),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('tax-reference-domain-threshold')));
  await tester.pumpAndSettle();
}

Future<void> _openForm(WidgetTester tester) async {
  final row = find.byKey(const ValueKey('tax-reference-threshold-IT-bollo'));
  await tester.ensureVisible(row);
  await tester.tap(row);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  final field = find.descendant(of: find.byKey(ValueKey('tax-ref-$key')), matching: find.byType(EditableText));
  await tester.ensureVisible(field.first);
  await tester.enterText(field.first, text);
}

Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('tax-reference-save')));
  await tester.tap(find.byKey(const ValueKey('tax-reference-save')));
  await tester.pumpAndSettle();
}

FormControllers _fields(Map<String, String> texts) => FormControllers(texts);

void main() {
  const en = AppFormat(locale: 'en_US', currencyCode: 'EUR');
  const fr = AppFormat(locale: 'fr_FR', currencyCode: 'EUR');

  group('a threshold read as money of its currency', () {
    test('the stored amounts start the form in the reader\'s format', () {
      expect(thresholdTexts(_stampDuty.value, en), {'cents': '77.47', 'charge_cents': '2.00'});
      expect(thresholdTexts(_stampDuty.value, fr), {'cents': '77,47', 'charge_cents': '2,00'});
      expect(thresholdTexts(const ThresholdValue(cents: 1000000, effect: 'next_year', currency: 'JPY'), en),
          {'cents': '1000000', 'charge_cents': ''}, reason: 'yen has no decimals; no charge stays blank');
    });

    test('typed amounts reach the store as minor units of the row\'s currency', () {
      const choice = 'stamp_duty';
      final eur = thresholdValueOf(_fields({'cents': '77.47', 'charge_cents': '2', 'currency': 'eur'}), choice, en);
      expect((eur.cents, eur.chargeCents, eur.currency), (7747, 200, 'EUR'));
      final comma = thresholdValueOf(_fields({'cents': '85 000,00', 'charge_cents': '', 'currency': 'EUR'}), choice, fr);
      expect((comma.cents, comma.chargeCents), (8500000, 0), reason: 'a blank charge is none');
      final yen = thresholdValueOf(_fields({'cents': '1000000', 'charge_cents': '', 'currency': 'JPY'}), choice, en);
      expect(yen.cents, 1000000, reason: 'the row\'s currency decides the minor units, not the business\'s');
    });

    test('too many decimals, a blank threshold and a missing currency are refused', () {
      final l10n = _en;
      expect(thresholdFieldErrors(l10n, _fields({'cents': '77.475', 'charge_cents': '2.001', 'currency': 'EUR'}), en), {
        'cents': l10n.amountFieldTooManyDecimals(2, 'EUR'),
        'charge_cents': l10n.amountFieldTooManyDecimals(2, 'EUR'),
      });
      expect(thresholdFieldErrors(l10n, _fields({'cents': '1.5', 'charge_cents': '', 'currency': 'JPY'}), en),
          {'cents': l10n.amountFieldTooManyDecimals(0, 'JPY')});
      expect(thresholdFieldErrors(l10n, _fields({'cents': '', 'charge_cents': '', 'currency': 'EUR'}), en),
          {'cents': l10n.taxRefInvalidNumber});
      expect(thresholdFieldErrors(l10n, _fields({'cents': '10', 'charge_cents': '', 'currency': ''}), en),
          {'currency': l10n.taxRefRequired}, reason: 'until a currency is named the business\'s reads the amount');
      expect(thresholdFieldErrors(l10n, _fields({'cents': '77.47', 'charge_cents': '2', 'currency': 'EUR'}), en), isEmpty);
    });

    test('the amounts wait for a currency when neither the row nor the business names one', () {
      const none = AppFormat(locale: 'en_US', currencyCode: '');
      expect(thresholdFieldErrors(_en, _fields({'cents': '10', 'charge_cents': '', 'currency': ''}), none),
          {'cents': _en.taxRefInvalidNumber, 'currency': _en.taxRefRequired}, reason: 'nothing is read without a currency');
      expect(thresholdValueOf(_fields({'cents': '1.5', 'charge_cents': '', 'currency': 'chf'}), 'next_year', en).cents, 150,
          reason: 'the row\'s currency, not the business\'s');
    });
  });

  for (final (name, size) in [('phone', const Size(390, 2000)), ('desk', const Size(1440, 2000))]) {
    group('on a $name', () {
      testWidgets('#5227 the list shows the threshold as money, never minor units', (tester) async {
        await _pump(tester, _store(), size);
        expect(find.textContaining('77.47'), findsOneWidget);
        expect(find.textContaining('7747'), findsNothing);
        expect(find.textContaining('minor units'), findsNothing);
      });

      testWidgets('#5227 the form refuses too many decimals under the field and saves minor units', (tester) async {
        final store = _store();
        await _pump(tester, store, size);
        await _openForm(tester);
        expect(find.text(_en.taxRefCents), findsOneWidget);
        expect(find.textContaining('minor units'), findsNothing);
        expect(find.text('77.47'), findsOneWidget, reason: 'the stored 7747 cents, as money');

        await _type(tester, 'cents', '77.475');
        await _type(tester, 'valid_from', '2027-01-01');
        await _type(tester, 'source', 'Legge di bilancio 2027');
        await _save(tester);
        expect(find.text(_en.amountFieldTooManyDecimals(2, 'EUR')), findsOneWidget);
        expect(store.rows, hasLength(1), reason: 'nothing is saved while an amount is refused');

        await _type(tester, 'cents', '80');
        await _type(tester, 'charge_cents', '2.50');
        await _save(tester);
        expect(store.rows, hasLength(2));
        final saved = store.rows.last.value as ThresholdValue;
        expect((saved.cents, saved.chargeCents, saved.currency), (8000, 250, 'EUR'));
        expect(tester.takeException(), isNull);
      });
    });
  }
}
