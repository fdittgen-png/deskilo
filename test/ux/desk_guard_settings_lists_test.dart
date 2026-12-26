// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 3, part 2 -- the settings lists on the master-data recipe (MasterListPage), measured at 390 and 1440:
// the retention policies, the data stores, the units of measure and the customer links, each a Records page with its
// rows on it (seeded fakes), its worded "New" in the page's bar where it has one, no floating button, and a table
// across the work area at the desk while a phone shows cards. With SHEET=1 each case writes its sheet to
// build/sheets/settings/.
import 'package:deskilo/core/demo/data/demo_unit_conversions.dart';
import 'package:deskilo/core/demo/data/demo_workspace_units.dart';
import 'package:deskilo/core/demo/data/fake_billing_party_links.dart';
import 'package:deskilo/core/ui/kit/master_list_page.dart';
import 'package:deskilo/core/ui/kit/records_table_parts.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo/features/money/presentation/screens/customer_links_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/profile/data/in_memory_privacy_record_repository.dart';
import 'package:deskilo/features/profile/domain/privacy_records.dart';
import 'package:deskilo/features/profile/presentation/screens/privacy_records_screen.dart';
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:deskilo/features/stock/presentation/units_of_measure_screen.dart';
import 'package:deskilo/features/stock/providers/workspace_units_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/mock_providers.dart';
import '../helpers/pump_app.dart';
import 'desk_walk_kit.dart';
import 'experience_guards.dart';

const _desk = Size(1440, 900);
const _phone = Size(390, 844);

/// One list: its address, its page, the key of its "New", and the sheet's name.
typedef _List = ({String path, Widget page, String create, String sheet});

const List<_List> _lists = [
  (
    path: '/settings/retention-policies',
    page: PrivacyRecordsScreen(kind: PrivacyRecordKind.policies, workspaceId: 'ws-1'),
    create: 'privacy-policies-add',
    sheet: 'retention-policies',
  ),
  (
    path: '/settings/data-stores',
    page: PrivacyRecordsScreen(kind: PrivacyRecordKind.stores, workspaceId: 'ws-1'),
    create: 'privacy-stores-add',
    sheet: 'data-stores',
  ),
  (path: '/settings/units', page: UnitsOfMeasureScreen(), create: 'measure-units-new', sheet: 'units'),
  (
    path: '/settings/customer-links',
    page: CustomerLinksScreen(),
    create: 'customer-link-code-make',
    sheet: 'customer-links',
  ),
];

const List<Type> _rowTypes = [
  RecordRow<RetentionPolicy>,
  RecordsHeader<RetentionPolicy>,
  RecordRow<PrivacyDataStore>,
  RecordsHeader<PrivacyDataStore>,
  RecordRow<WorkspaceUnit>,
  RecordsHeader<WorkspaceUnit>,
  RecordRow<AskedBillingPartyLink>,
  RecordsHeader<AskedBillingPartyLink>,
  RecordRow<BillingPartyLinkCode>,
  RecordsHeader<BillingPartyLinkCode>,
];

const List<Type> _tableTypes = [
  RecordsHeader<RetentionPolicy>,
  RecordsHeader<PrivacyDataStore>,
  RecordsHeader<WorkspaceUnit>,
  RecordsHeader<AskedBillingPartyLink>,
];

/// The lists' pages at their addresses, over fakes each holding rows, then [path] at [size].
Future<void> _open(WidgetTester tester, String path, Size size) async {
  final records = InMemoryPrivacyRecords();
  await records.savePolicy('ws-1', name: 'Contracts', periodMonths: 120, basis: 'Commercial code', requestId: 'r1');
  final policy = (await records.policies('ws-1')).single;
  await records.saveStore('ws-1', name: 'Member files', purpose: 'Memberships', policyId: policy.id, requestId: 'r2');
  final conversions = DemoUnitConversions();
  final units = DemoWorkspaceUnits()..onSaved = conversions.unitSaved;
  conversions.unitsOf = units.heldBy;
  final router = GoRouter(
    initialLocation: path,
    routes: [for (final l in _lists) GoRoute(path: l.path, builder: (_, _) => l.page)],
  );
  await pumpApp(
    tester,
    null,
    router: router,
    size: size,
    overrides: [
      ...standardTestOverrides(
        privacyRecords: records,
        // the units have their "New unit" while their function is on
        workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: const {'unitsOfMeasure': true}),
      ),
      workspaceUnitsProvider.overrideWithValue(units),
      unitConversionsProvider.overrideWithValue(conversions),
      billingPartyLinkRepositoryProvider.overrideWith(
        (ref) => FakeBillingPartyLinkRepository(businesses: {'ws-seller': 'Kessler Conseil', 'ws-1': 'Here'})
          ..seed(
            'ws-seller',
            'Lindner Beratung',
            BillingPartyLink(
              id: 'link-1',
              subjectId: 'c-lindner',
              targetWorkspaceId: 'ws-1',
              state: BillingPartyLinkState.requested,
              requestedAt: DateTime.utc(2026, 11, 20),
            ),
          ),
      ),
    ],
  );
  await tester.pumpAndSettle();
}

Finder _inAppBar(Finder f) => find.descendant(of: find.byType(AppBar), matching: f);

void main() {
  setUpAll(() => loadSheetFonts(always: true));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final l in _lists) {
    testWidgets('${l.path} at 1440: a records table across the work area, "New" worded in the bar', (tester) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, l.path, _desk);
      final details = <String>[];
      expect(
        deskGuardProblems(
          tester,
          kind: PageKind.records,
          size: _desk,
          rowTypes: _rowTypes,
          tableTypes: _tableTypes,
          details: details,
        ),
        isEmpty,
        reason: details.join('\n'),
      );
      expect(find.byType(MasterListPage), findsOneWidget);
      expect(_tableTypes.any((t) => find.byType(t).evaluate().isNotEmpty), isTrue, reason: 'a table, not cards');
      expect(_inAppBar(find.byKey(ValueKey(l.create))), findsOneWidget, reason: 'the main action is worded in the bar');
      expect(find.byType(FloatingActionButton), findsNothing);
      await writeSheet(tester, sheet: 'settings', name: '${l.sheet}-1440');
      semantics.dispose();
    });

    testWidgets('${l.path} at 390: cards, the same "New" in the bar', (tester) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, l.path, _phone);
      final details = <String>[];
      expect(phoneProblems(tester, details), isEmpty, reason: details.join('\n'));
      expect(find.byKey(const ValueKey('records-rows')), findsNothing, reason: 'cards on a phone');
      expect(_inAppBar(find.byKey(ValueKey(l.create))), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
      await writeSheet(tester, sheet: 'settings', name: '${l.sheet}-390');
      semantics.dispose();
    });
  }

  testWidgets('/settings/units at 320 with text at 1.3: the cards, the filter and the conversions below hold', (tester) async {
    final semantics = tester.ensureSemantics();
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester, '/settings/units', const Size(320, 700));
    final details = <String>[];
    expect(phoneProblems(tester, details), isEmpty, reason: details.join('\n'));
    semantics.dispose();
  });
}
