// SPDX-License-Identifier: AGPL-3.0-or-later
// #4532 — Master data › Accounting export profiles on a phone and on a desk: a business starts with none; one is added through its sheet,
// its numbers changed, retired and brought back; a number that is no number is said, never silent.
import 'package:deskilo/features/money/presentation/screens/accounting_export_profiles_screen.dart';
import 'package:deskilo/features/money/providers/accounting_export_profile_providers.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart' show currentWorkspaceProvider;
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/record_row_action.dart';

const _workspace = Workspace(
  id: 'ws-1',
  name: 'Atelier',
  countryCode: 'DE',
  currencyCode: 'EUR',
  timezone: 'Europe/Berlin',
  inviteCode: 'x',
);

Future<InMemoryAccountingExportProfiles> _pump(WidgetTester tester, Size size) async {
  final repo = InMemoryAccountingExportProfiles();
  await pumpApp(
    tester,
    const AccountingExportProfilesScreen(),
    size: size,
    overrides: [
      currentWorkspaceProvider.overrideWith((ref) async => _workspace),
      accountingExportProfileRepositoryProvider.overrideWithValue(repo),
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
  await tester.enterText(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText)), text);
  await tester.pump();
}

/// #4795 -- a profile's numbers: in its card's line on a phone, in their own columns at the desk.
void _saysNumbers(Size size, String consultant, String client) {
  if (size.width < 600) {
    expect(find.text('Consultant $consultant, client $client'), findsOneWidget);
  } else {
    expect(find.text(consultant), findsOneWidget);
    expect(find.text(client), findsOneWidget);
  }
}

void main() {
  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    group('on a $name', () {
      testWidgets('a business starts with none', (tester) async {
        await _pump(tester, size);
        expect(find.byKey(const ValueKey('export-profiles-none')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('one is added through its sheet, and its numbers are said back', (tester) async {
        final repo = await _pump(tester, size);
        await _tap(tester, const ValueKey('export-profile-add'));
        await _type(tester, 'export-profile-consultant', '1234567');
        await _type(tester, 'export-profile-client', '12345');
        await _tap(tester, const ValueKey('export-profile-save'));
        _saysNumbers(size, '1234567', '12345');
        expect((await repo.profiles('ws-1')).single.settings.clientNumber, '12345');
      });

      testWidgets('a number that is no number is said, and nothing is kept', (tester) async {
        final repo = await _pump(tester, size);
        await _tap(tester, const ValueKey('export-profile-add'));
        await _type(tester, 'export-profile-consultant', '12345678');
        await _type(tester, 'export-profile-client', '12345');
        await _tap(tester, const ValueKey('export-profile-save'));
        expect(find.text('The consultant number is 1 to 7 digits.'), findsOneWidget);
        expect(await repo.profiles('ws-1'), isEmpty);
      });

      testWidgets('its numbers are changed, and it is retired and brought back', (tester) async {
        final repo = await _pump(tester, size);
        await _tap(tester, const ValueKey('export-profile-add'));
        await _type(tester, 'export-profile-consultant', '1234567');
        await _type(tester, 'export-profile-client', '12345');
        await _tap(tester, const ValueKey('export-profile-save'));
        final id = (await repo.profiles('ws-1')).single.id;
        if (size.width >= 600) {
          expect(find.byTooltip('More actions for The whole business: Consultant 1234567, client 12345'), findsOneWidget);
        }

        await _tap(tester, ValueKey('export-profile-open-$id'));
        await _type(tester, 'export-profile-client', '99999');
        await _tap(tester, const ValueKey('export-profile-save'));
        _saysNumbers(size, '1234567', '99999');

        await tapRowAction(tester, 'export-profile', 'retire', id);
        expect((await repo.profiles('ws-1')).single.retired, isTrue);
        await tapRowAction(tester, 'export-profile', 'restore', id);
        expect((await repo.profiles('ws-1')).single.retired, isFalse);
      });
    });
  }
}
