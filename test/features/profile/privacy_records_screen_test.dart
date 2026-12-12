// SPDX-License-Identifier: AGPL-3.0-or-later
// #4534 — Master data › Retention policies and › Data stores on a phone and on a desk: a business starts with none; a policy is added
// through its sheet with its period and basis, retired and brought back; a period that is no period is said, never silent; a store names
// an active policy, and keeps the one it named after that policy is retired.
import 'package:deskilo/features/profile/presentation/screens/privacy_records_screen.dart';
import 'package:deskilo/features/profile/providers/profile_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/record_row_action.dart';

Future<InMemoryPrivacyRecords> _pump(
  WidgetTester tester,
  Size size,
  PrivacyRecordKind kind, {
  InMemoryPrivacyRecords? records,
}) async {
  final repo = records ?? InMemoryPrivacyRecords();
  await pumpApp(
    tester,
    PrivacyRecordsScreen(kind: kind, workspaceId: 'ws-1'),
    size: size,
    overrides: [
      privacyRecordRepositoryProvider.overrideWithValue(repo),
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

Future<void> _addPolicy(WidgetTester tester, String name, String months, String basis) async {
  await _tap(tester, const ValueKey('privacy-policies-add'));
  await _type(tester, 'privacy-policy-name', name);
  await _type(tester, 'privacy-policy-period', months);
  await _type(tester, 'privacy-policy-basis', basis);
  await _tap(tester, const ValueKey('privacy-policy-save'));
}

/// #4795 -- a record's two facts: in its card's line on a phone, in their own columns at the desk.
void _says(Size size, String first, String second) {
  if (size.width < 600) {
    expect(find.text('$first · $second'), findsOneWidget);
  } else {
    expect(find.text(first), findsOneWidget);
    expect(find.text(second), findsOneWidget);
  }
}

void main() {
  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    group('on a $name', () {
      testWidgets('a business starts with no policy', (tester) async {
        await _pump(tester, size, PrivacyRecordKind.policies);
        expect(find.byKey(const ValueKey('privacy-records-none')), findsOneWidget);
        expect(find.text('No retention policy yet.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a policy is added with its period and basis, retired and brought back', (tester) async {
        final repo = await _pump(tester, size, PrivacyRecordKind.policies);
        await _addPolicy(tester, 'Contracts', '120', 'Commercial code');
        _says(size, '120 months', 'Commercial code');
        final id = (await repo.policies('ws-1')).single.id;

        await tapRowAction(tester, 'privacy-record', 'retire', id);
        expect((await repo.policies('ws-1')).single.retired, isTrue);
        expect(find.text('Retired'), findsWidgets); // #4795 -- marked in its row, after those in use
        await tapRowAction(tester, 'privacy-record', 'restore', id);
        expect((await repo.policies('ws-1')).single.retired, isFalse);
      });

      testWidgets('a policy without a period reads as the basis\'s own term', (tester) async {
        await _pump(tester, size, PrivacyRecordKind.policies);
        await _addPolicy(tester, 'Claims', '', 'Limitation of claims');
        _says(size, 'As long as the basis requires', 'Limitation of claims');
      });

      testWidgets('a period that is no period is said, and nothing is kept', (tester) async {
        final repo = await _pump(tester, size, PrivacyRecordKind.policies);
        await _addPolicy(tester, 'Forever', '1201', 'No end');
        expect(find.text('A period is a whole number of months from 1 to 1200, or empty.'), findsOneWidget);
        expect(await repo.policies('ws-1'), isEmpty);
      });

      testWidgets('a store names an active policy, and keeps it once the policy is retired', (tester) async {
        final records = InMemoryPrivacyRecords();
        await records.savePolicy('ws-1', name: 'Members', periodMonths: 24, basis: 'Contract', requestId: 'r1');
        final policy = (await records.policies('ws-1')).single;
        await records.saveStore('ws-1', name: 'Member files', purpose: 'Memberships', policyId: policy.id, requestId: 'r2');
        await records.setPolicyRetired('ws-1', policy.id, retired: true, requestId: 'r3');

        await _pump(tester, size, PrivacyRecordKind.stores, records: records);
        _says(size, 'Memberships', 'Members'); // a retired policy stays on the store that names it
        expect(
          () => records.saveStore('ws-1', name: 'Mailing', purpose: 'News', policyId: policy.id, requestId: 'r4'),
          throwsA(anything),
          reason: 'a new store names an active policy only',
        );
      });
    });
  }
}
