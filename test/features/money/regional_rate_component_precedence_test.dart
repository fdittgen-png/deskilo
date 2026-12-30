// SPDX-License-Identifier: AGPL-3.0-or-later
// test-inventory: pure rules and one editor flow — the split of a combined rate has one answer on a day
//
// #5117 -- the components of a combined rate are chosen by the seller's country and the rate, never by a subdivision
// of an address. A second split of one rate in force on a common day is refused: by the server when it is written
// (1226, pgTAP 914, DKL02 `rate_component_conflict`) and by the editor's form before it is sent, with the same words.
// The preview reads the rows as the server does: of those in force, the latest start answers. Synthetic rows.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/tax_reference_repository.dart';
import 'package:deskilo/core/instance/tax_reference_bundle_asset.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/money/data/supabase_tax_reference_repository.dart';
import 'package:deskilo/features/money/presentation/screens/tax_reference_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/tax_reference_component_fields.dart';
import 'package:deskilo/features/money/providers/tax_reference_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _gst = RateComponent(scheme: 'GST', authority: 'CA', percent: 5);
const _pst = [_gst, RateComponent(scheme: 'PST', authority: 'CA-PST', percent: 7)];
const _bc = [_gst, RateComponent(scheme: 'PST', authority: 'CA-BC', percent: 7)];

TaxReferenceRow _row(String key, double percent, List<RateComponent> parts,
        {String country = 'CA', String validFrom = '1900-01-01', String? validTo, String id = ''}) =>
    TaxReferenceRow(
      id: id,
      country: country,
      key: key,
      validFrom: validFrom,
      validTo: validTo,
      value: RateComponentValue(percent: percent, components: parts),
      source: 'test 5117',
      confirmed: true,
    );

String? _conflict(TaxReferenceSet set, String key, double percent, List<RateComponent> parts, String from,
        {String country = 'CA'}) =>
    set.rateComponentConflict(country: country, key: key, percent: percent, components: parts, validFrom: from);

void main() {
  final seeded = TaxReferenceSet([_row('12', 12, _pst), _row('16-old', 16, const [
    RateComponent(scheme: 'HST', authority: 'CA', percent: 16),
  ], validFrom: '2000-01-01', validTo: '2030-01-01')]);

  group('the form refuses what the server refuses (pgTAP 914)', () {
    test('two subdivisions of one country: a second split of 12 % names the value in force', () {
      expect(_conflict(seeded, 'BC-12', 12, _bc, '2031-01-01'), '12');
      expect(_conflict(seeded, ' bc-12 ', 12, _bc, '2031-01-01', country: 'ca'), '12', reason: 'as the server trims');
    });

    test('the same abbreviation in another country, the same split, and a version of the key are not competitors', () {
      expect(_conflict(seeded, '12', 12, const [RateComponent(scheme: 'ST', authority: 'US-CA', percent: 12)],
          '2031-01-01', country: 'US'), isNull);
      expect(_conflict(seeded, '12-copy', 12, _pst, '2031-01-01'), isNull);
      expect(_conflict(seeded, '12', 12, _bc, '2031-01-01'), isNull);
      expect(_conflict(seeded, 'BC-11', 11, _bc.take(1).toList(), '2031-01-01'), isNull, reason: 'another rate');
    });

    test('an effective-date change: the new split starts the day the old one ends, not before', () {
      const split = [_gst, RateComponent(scheme: 'PST', authority: 'CA-PST', percent: 11)];
      expect(_conflict(seeded, '16-new', 16, split, '2029-06-01'), '16-old');
      expect(_conflict(seeded, '16-new', 16, split, '2030-01-01'), isNull);
    });
  });

  group('the preview reads the rows as the server does', () {
    test('of two rows of one rate in force, the latest start answers', () {
      final set = TaxReferenceSet([
        _row('9-a', 9, const [RateComponent(scheme: 'HST', authority: 'CA', percent: 9)], validFrom: '2020-01-01'),
        _row('9-b', 9, const [_gst, RateComponent(scheme: 'PST', authority: 'CA-PST', percent: 4)],
            validFrom: '2025-01-01'),
      ]);
      String schemes(String day) =>
          vatComponentsOf('CA', 9, 1000, 90, reference: set, asOf: day).map((c) => c.scheme).join(' ');
      expect(schemes('2024-06-01'), 'HST');
      expect(schemes('2026-06-01'), 'GST PST');
      expect(vatComponentsOf('CA', 9, 1000, 90, reference: TaxReferenceSet(set.rows.reversed.toList()),
          asOf: '2026-06-01').map((c) => c.scheme).join(' '), 'GST PST', reason: 'whatever the order of the rows');
    });

    test('a country with no override is unchanged', () {
      expect(vatComponentsOf('DE', 19, 1000, 190, reference: ActiveTaxReference.current), isEmpty);
      expect(vatComponentsOf('CA', 13, 1000, 130, reference: ActiveTaxReference.current).single.scheme, 'HST');
    });
  });

  test('the server\'s refusal is decoded once and reads with the form\'s words; any other failure does not', () {
    final l10n = AppLocalizationsEn();
    const refused = PostgrestException(message: 'another split of the same rate is in force', code: DkCode.dkl02,
        details: '{"key": "12", "reason": "rate_component_conflict"}');
    final conflict = rateComponentConflictOf(refused);
    expect(conflict?.key, '12');
    expect(rateComponentRefusalText(l10n, conflict!), l10n.taxRefRateComponentConflict('12'));
    expect(rateComponentConflictOf(const PostgrestException(message: 'x', code: DkCode.dkl02, details: '{"reason": "country"}')),
        isNull);
    expect(rateComponentConflictOf(const PostgrestException(message: 'x', code: DkCode.dkl04)), isNull);
    expect(rateComponentRefusalText(l10n, StateError('offline')), isNull);
  });

  testWidgets('the editor names the competing value and sends nothing', (tester) async {
    final store = FakeTaxReferenceRepository([
      _row('12', 12, _pst, id: 'r12'),
      _row('BC-12', 12, _pst, id: 'rbc'),
    ]);
    await tester.binding.setSurfaceSize(const Size(800, 2000));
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
    await tester.tap(find.byKey(const ValueKey('tax-reference-domain-rate_component')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tax-reference-rate_component-CA-BC-12')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('tax-ref-components')), 'GST, CA, 5\nPST, CA-BC, 7');
    await tester.enterText(find.byKey(const ValueKey('tax-ref-valid_from')), '2027-01-01');
    await tester.ensureVisible(find.byKey(const ValueKey('tax-reference-save')));
    await tester.tap(find.byKey(const ValueKey('tax-reference-save')));
    await tester.pumpAndSettle();

    expect(find.text(AppLocalizationsEn().taxRefRateComponentConflict('12')), findsOneWidget);
    expect(store.rows, hasLength(2), reason: 'nothing was sent');
    expect(store.rows.every((r) => r.validTo == null), isTrue);
  });
}
