// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4182 -- a customer's client records as a writer meets them: the records listed, one opened on its notes, a note
// added through its sheet and shown; a page closed to the reader says only that; a consent recorded by staff says
// where it was given; the record rights decide whether the tab is offered at all.
import 'package:deskilo/features/members/domain/client_record_repository.dart';
import 'package:deskilo/features/members/presentation/widgets/client_records_tab.dart';
import 'package:deskilo/features/members/providers/client_record_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/mock_providers.dart';
import '../../../helpers/pump_app.dart';
import 'fake_client_record_repository.dart';

final _en = AppLocalizationsEn();

Future<FakeClientRecordRepository> _pump(WidgetTester tester, {Set<String> closed = const {}}) async {
  final repo = FakeClientRecordRepository()
    ..records['record-1'] = 'carla'
    ..closedFor.addAll(closed);
  await pumpApp(
    tester,
    const Scaffold(
      body: ClientRecordsTab(
        workspaceId: 'ws-1',
        memberId: 'carla',
        rights: ClientRecordRights(canWrite: true, canRecordConsent: true, isCustomer: false),
      ),
    ),
    size: const Size(900, 1400),
    overrides: [
      ...standardTestOverrides(),
      clientRecordRepositoryProvider.overrideWithValue(repo),
    ],
  );
  await tester.pumpAndSettle();
  return repo;
}

/// Enough frames for a sheet to open or leave.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('a writer opens a record and adds a note, shown when the record is read again', (tester) async {
    final repo = await _pump(tester);
    expect(find.byKey(const ValueKey('client-record-record-1')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('client-record-record-1')));
    await tester.pumpAndSettle();
    expect(find.byType(ClientRecordNotes), findsOneWidget, reason: 'the row opens the record on its notes');
    expect(find.text(_en.clientRecordNotesNone), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('client-note-add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(of: find.byKey(const ValueKey('client-note-body')), matching: find.byType(EditableText)),
      'Prefers mornings',
    );
    await tester.tap(find.byKey(const ValueKey('client-note-save')));
    await tester.pumpAndSettle();
    expect(repo.notes.values.single, ['Prefers mornings']);
    expect(find.text('Prefers mornings'), findsOneWidget);
  });

  testWidgets('a writer opens a new record (showClientRecordCreate): a purpose is required, then the record is listed',
      (tester) async {
    final repo = await _pump(tester);
    final before = repo.records.length;
    await tester.tap(find.byKey(const ValueKey('client-records-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('client-record-create-save')));
    await tester.pump();
    expect(find.text(_en.clientRecordPurposeRequired), findsOneWidget, reason: 'nothing is sent without a purpose');
    expect(repo.records.length, before);
    await tester.enterText(
      find.descendant(of: find.byKey(const ValueKey('client-record-purpose')), matching: find.byType(EditableText)),
      'Treatment follow-up',
    );
    await tester.tap(find.byKey(const ValueKey('client-record-create-save')));
    await tester.pumpAndSettle();
    expect(repo.records.length, before + 1);
  });

  testWidgets('a server too slow to save says that nothing was saved, and the next save opens the record', (tester) async {
    final repo = await _pump(tester);
    final before = repo.records.length;
    repo.stop = true;
    await tester.tap(find.byKey(const ValueKey('client-records-new')));
    await _frames(tester);
    await tester.enterText(
      find.descendant(of: find.byKey(const ValueKey('client-record-purpose')), matching: find.byType(EditableText)),
      'Treatment follow-up',
    );
    await tester.tap(find.byKey(const ValueKey('client-record-create-save')));
    await _frames(tester);
    expect(find.text('The server was too slow and stopped. Nothing was saved. Try again.'), findsOneWidget);
    expect(find.text(_en.clientRecordNotReached), findsNothing);
    repo.stop = false;
    await tester.tap(find.byKey(const ValueKey('client-record-create-save')));
    await _frames(tester);
    expect(repo.records.length, before + 1);
  });

  testWidgets('a page closed to the reader says only that', (tester) async {
    await _pump(tester, closed: {'carla'});
    expect(find.byKey(const ValueKey('client-records-closed')), findsOneWidget);
    expect(find.text(_en.clientRecordsClosed), findsOneWidget);
    expect(find.byKey(const ValueKey('client-records-new')), findsNothing);
  });

  testWidgets('staff record a consent with where it was given', (tester) async {
    final repo = await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('client-consent-record')));
    await tester.pumpAndSettle();
    Future<void> type(String key, String text) => tester.enterText(
      find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText)),
      text,
    );
    await type('client-consent-purpose', 'Photos');
    await type('client-consent-document', 'v1');
    await tester.tap(find.byKey(const ValueKey('client-consent-save')));
    await tester.pumpAndSettle();
    expect(find.text(_en.clientConsentEvidenceRequired), findsOneWidget, reason: 'nothing is sent without it');
    expect(repo.consents, isEmpty);
    await type('client-consent-evidence', 'Signed paper form');
    await tester.tap(find.byKey(const ValueKey('client-consent-save')));
    await tester.pumpAndSettle();
    expect(repo.consents['carla']!.single.version, 1);
    expect(find.text(_en.clientConsentByStaff('Signed paper form')), findsOneWidget);
  });

  test('the tab is offered only with the feature on and one of the record rights', () {
    expect(clientRecordsShown(featureOn: true, held: {WorkspacePermission.readClientRecords}), isTrue);
    expect(clientRecordsShown(featureOn: false, held: {WorkspacePermission.administerClientRecords}), isFalse);
    expect(clientRecordsShown(featureOn: true, held: {WorkspacePermission.auditClientRecords}), isTrue);
    expect(clientRecordsShown(featureOn: false, held: {WorkspacePermission.auditClientRecords}), isFalse);
    expect(clientRecordsReadable({WorkspacePermission.auditClientRecords}), isFalse,
        reason: 'the right to see who read opens no record');
    expect(clientRecordsShown(featureOn: true, held: {WorkspacePermission.viewFinances, WorkspacePermission.viewRoster}),
        isFalse, reason: 'billing, finances and rosters give no access');
  });
}
