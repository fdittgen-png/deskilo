// SPDX-License-Identifier: AGPL-3.0-or-later
//
// While the app is filmed no page about a business that moved shows its real name or the real address of its new server, and
// what a page does still works: the owner's yes reaches the server under the real name.
import 'package:deskilo/app/demo_business_move.dart';
import 'package:deskilo/app/demo_old_records.dart';
import 'package:deskilo/core/demo/data/instance_repository.dart';
import 'package:deskilo/core/demo/data/mcp_admin_repository.dart';
import 'package:deskilo/core/instance/instance_bundle_asset.dart';
import 'package:deskilo/core/instance/instance_doctor.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/mcp/presentation/business_moved_screen.dart';
import 'package:deskilo/features/mcp/presentation/diagnostics_screen.dart';
import 'package:deskilo/features/mcp/presentation/old_records_screen.dart';
import 'package:deskilo/features/mcp/providers/business_move_providers.dart';
import 'package:deskilo/features/profile/presentation/widgets/instance_doctor_panel.dart';
import 'package:deskilo/features/workspace/domain/business_move.dart';
import 'package:deskilo/features/workspace/domain/instance_responsibles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_supabase_management.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _name = 'Atelier Nord';
const _host = 'new-server.example.com';
final _day = DateTime.utc(2026, 12, 29, 10);

/// One business that moved, as the server tells the operator, with [more].
OperatorOldRecords _row(String id, Map<String, Object?> more) => OperatorOldRecords.fromJson({
  'business': id,
  'name': _name,
  'address': 'https://$_host',
  'moved_at': '2025-11-20T09:00:00Z',
  'asks_at': '2025-12-20T09:00:00Z',
  'rows_gone': 0,
  ...more,
});

/// Where the business is; [gone] once its records go here.
BusinessMoved _moved({bool gone = false}) => BusinessMoved(
  name: 'Nordlicht Server',
  address: 'https://$_host',
  country: 'DE',
  movedAt: DateTime.utc(2026, 11, 29, 10),
  business: gone ? _name : '',
  gone: gone,
);

/// Shows [page] while the app is filmed.
Future<void> _film(WidgetTester tester, Widget page, List<Override> overrides) async {
  await pumpApp(tester, page, size: const Size(390, 2400), locale: const Locale('en'), overrides: [...overrides, recordingPrivacyProvider.overrideWithValue(true)]);
  await tester.pumpAndSettle();
}

/// Presses [key] and lets the page settle.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

/// No text on the page holds the real name or the real address.
void _nothingReal() {
  expect(find.textContaining(_name, findRichText: true, skipOffstage: false), findsNothing);
  expect(find.textContaining(_host, findRichText: true, skipOffstage: false), findsNothing);
}

void main() {
  testWidgets("the operator's list: name, address, a notice of a business that is back, and a note this app does not know", (tester) async {
    final server = FakeInstanceRepository()
      ..moved = [
        _row('rests', {'back': true, 'trouble': 'back'}),
        _row('open', {'back': false}),
        _row('odd', {'trouble': 'comet: $_name at $_host'}),
        _row('known', {'trouble': 'tables: new_table'}),
      ];
    await _film(tester, const DiagnosticsScreen(), standardTestOverrides(instance: server, secondFactor: FakeSecondFactorRepository(aal2: true, verifiedTotpId: 'factor')));
    await _tap(tester, 'diagnostics-tab-businesses');
    _nothingReal();
    expect(find.textContaining(recordingName('open', _name)), findsWidgets);
    expect(find.textContaining(recordingReference('https://$_host')), findsWidgets);
    expect(find.byKey(const ValueKey('operator-records-back-rests')), findsOneWidget, reason: 'the notice is not lost with the name');
    expect(find.textContaining('new_table'), findsOneWidget, reason: 'the name of a table is nobody');
  });

  testWidgets("the owner's page: an invented name is shown and typed, the server gets the real one", (tester) async {
    final server = FakeOldRecordsRepository(current: FakeOldRecordsRepository.asked(_day, fileReady: true), serverName: _host, now: () => _day);
    await _film(tester, const OldRecordsScreen(), [
      ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), oldRecords: server, businessMove: FakeBusinessMoveRepository()..gone = _moved()),
      moveAsksSecondFactorProvider.overrideWithValue(false),
    ]);
    _nothingReal();
    await _tap(tester, 'old-records-yes');
    _nothingReal();
    final shown = recordingName('ws-1', _name);
    expect(find.textContaining(shown), findsWidgets);
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('old-records-name')), matching: find.byType(EditableText)), shown);
    await _tap(tester, 'old-records-yes-send');
    expect(server.answers, ['yes: $_name']);
    _nothingReal();
  });

  testWidgets("the members' page does not name a business that is gone here", (tester) async {
    await _film(tester, const BusinessMovedScreen(elsewhere: (server: '', business: 'ws-gone')), [
      ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), businessMove: FakeBusinessMoveRepository()..gone = _moved(gone: true)),
    ]);
    _nothingReal();
    expect(find.text(recordingName('ws-gone', _name)), findsOneWidget);
  });

  testWidgets("the members' page does not name the selected business", (tester) async {
    final workspaces = FakeWorkspaceRepository.withWorkspace();
    final selected = (await workspaces.fetchMyWorkspaces()).single;
    await _film(tester, const BusinessMovedScreen(), standardTestOverrides(workspace: workspaces, businessMove: FakeBusinessMoveRepository()..gone = _moved()));
    _nothingReal();
    expect(find.textContaining(selected.name), findsNothing);
    expect(find.text(recordingName(selected.id, selected.name)), findsOneWidget);
  });

  testWidgets("the full check of the server does not name a business that is back", (tester) async {
    await _film(tester, Scaffold(body: SingleChildScrollView(child: InstanceDoctorPanel(api: FakeSupabaseManagement(), projectRef: 'abc'))), [
      ...standardTestOverrides(),
      instanceDoctorRunnerProvider.overrideWithValue(
        (api, ref) async => const [
          DoctorFinding.typed(DoctorLevel.warn, DoctorWords.movedBack, facts: [_name, 'https://$_host', true]),
        ],
      ),
    ]);
    await _tap(tester, 'instance-doctor-run');
    _nothingReal();
    expect(find.textContaining(recordingName(_name, _name)), findsOneWidget);
  });
}
