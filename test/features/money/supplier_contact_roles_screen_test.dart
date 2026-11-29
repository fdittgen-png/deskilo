// SPDX-License-Identifier: AGPL-3.0-or-later
// #4518 — Master data › Contact roles on a phone and on a desk: the five a business starts with read in the app's words; one is added
// through its sheet, a name already taken is said, one is retired and brought back.
import 'package:deskilo/features/money/data/in_memory_supplier_contact_repository.dart';
import 'package:deskilo/features/money/presentation/screens/supplier_contact_roles_screen.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart' show currentWorkspaceProvider;
import 'package:deskilo/features/money/providers/supplier_contact_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

const _workspace = Workspace(
  id: 'ws-1',
  name: 'Atelier',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'x',
);

Future<InMemorySupplierContacts> _pump(WidgetTester tester, Size size) async {
  final repo = InMemorySupplierContacts();
  await pumpApp(
    tester,
    const SupplierContactRolesScreen(),
    size: size,
    overrides: [
      currentWorkspaceProvider.overrideWith((ref) async => _workspace),
      supplierContactRepositoryProvider.overrideWithValue(repo),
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

Future<void> _name(WidgetTester tester, String text) async {
  await tester.enterText(
    find.descendant(of: find.byKey(const ValueKey('supplier-contact-role-name')), matching: find.byType(EditableText)),
    text,
  );
  await tester.pump();
}

void main() {
  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    group('on a $name', () {
      testWidgets('a business starts with five roles in the app\'s words', (tester) async {
        await _pump(tester, size);
        for (final words in ['Orders', 'Invoices and payments', 'Delivery', 'Accounting', 'Other']) {
          expect(find.text(words), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('one is added through its sheet, and a name already taken is said', (tester) async {
        final repo = await _pump(tester, size);
        await _tap(tester, const ValueKey('supplier-contact-role-add'));
        await _name(tester, 'Quality');
        await _tap(tester, const ValueKey('supplier-contact-role-save'));
        expect(find.text('Quality'), findsOneWidget);
        expect((await repo.roles('ws-1')).where((r) => r.label == 'Quality'), hasLength(1));

        await _tap(tester, const ValueKey('supplier-contact-role-add'));
        await _name(tester, ' quality ');
        await _tap(tester, const ValueKey('supplier-contact-role-save'));
        expect(find.text('Another active role already has this name.'), findsOneWidget);
        expect((await repo.roles('ws-1')).where((r) => r.label.toLowerCase() == 'quality'), hasLength(1));
      });

      testWidgets('a role is retired into its own section and brought back', (tester) async {
        final repo = await _pump(tester, size);
        final other = (await repo.roles('ws-1')).firstWhere((r) => r.code == 'other');
        await _tap(tester, ValueKey('supplier-contact-role-retire-${other.id}'));
        expect(find.text('Retired roles'), findsOneWidget);
        await _tap(tester, ValueKey('supplier-contact-role-restore-${other.id}'));
        expect(find.text('Retired roles'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    });
  }
}
