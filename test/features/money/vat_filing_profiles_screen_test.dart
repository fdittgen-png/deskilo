// SPDX-License-Identifier: AGPL-3.0-or-later
// #4533 — Master data › VAT filing profiles on a phone and on a desk: a business starts with none; an Italian row is added with its tax
// office and declarant; a malformed fiscal code is said and nothing is kept; a row is retired and brought back.
import 'package:deskilo/features/money/domain/vat_filing_profile.dart';
import 'package:deskilo/features/money/presentation/screens/vat_filing_profiles_screen.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart' show currentWorkspaceProvider;
import 'package:deskilo/features/money/providers/vat_filing_profile_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/record_row_action.dart';

const _workspace = Workspace(
  id: 'ws-1',
  name: 'Bottega',
  countryCode: 'IT',
  currencyCode: 'EUR',
  timezone: 'Europe/Rome',
  inviteCode: 'x',
);

Future<InMemoryVatFilingProfiles> _pump(WidgetTester tester, Size size) async {
  final repo = InMemoryVatFilingProfiles();
  await pumpApp(
    tester,
    const VatFilingProfilesScreen(),
    size: size,
    overrides: [
      currentWorkspaceProvider.overrideWith((ref) async => _workspace),
      vatFilingProfileRepositoryProvider.overrideWithValue(repo),
    ],
  );
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.enterText(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText)), text);
  await tester.pump();
}

void main() {
  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    group('on a $name', () {
      testWidgets('a business starts with none', (tester) async {
        await _pump(tester, size);
        expect(find.byKey(const ValueKey('vat-filers-none')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('an Italian row is added with its tax office and declarant', (tester) async {
        final repo = await _pump(tester, size);
        await _tap(tester, const ValueKey('vat-filer-add'));
        expect(find.byKey(const ValueKey('vat-filer-tax-number')), findsNothing, reason: 'Italy files under the VAT number: no Steuernummer');
        await _type(tester, 'vat-filer-office', 'Milano 1');
        await _type(tester, 'vat-filer-it-cf', 'rssmra80a01f205x');
        await _tap(tester, const ValueKey('vat-filer-save'));
        final row = (await repo.profiles('ws-1')).single;
        expect(row.countryCode, 'IT');
        expect(row.facts.taxOffice, 'Milano 1');
        expect(row.facts.text(VatFilingFactKeys.declarantFiscalCode), 'RSSMRA80A01F205X', reason: 'kept as the register writes it');
        expect(find.text('Milano 1'), findsOneWidget);
      });

      testWidgets('a malformed fiscal code is said, and nothing is kept', (tester) async {
        final repo = await _pump(tester, size);
        await _tap(tester, const ValueKey('vat-filer-add'));
        await _type(tester, 'vat-filer-it-cf', 'ABC');
        await _tap(tester, const ValueKey('vat-filer-save'));
        expect(find.textContaining('16 letters and digits'), findsOneWidget);
        expect(await repo.profiles('ws-1'), isEmpty);
      });

      testWidgets('a row is retired and brought back', (tester) async {
        final repo = await _pump(tester, size);
        await _tap(tester, const ValueKey('vat-filer-add'));
        await _type(tester, 'vat-filer-office', 'Milano 1');
        await _tap(tester, const ValueKey('vat-filer-save'));
        final id = (await repo.profiles('ws-1')).single.id;
        await tapRowAction(tester, 'vat-filer', 'retire', id);
        expect((await repo.profiles('ws-1')).single.retired, isTrue);
        await tapRowAction(tester, 'vat-filer', 'restore', id);
        expect((await repo.profiles('ws-1')).single.retired, isFalse);
      });
    });
  }
}
