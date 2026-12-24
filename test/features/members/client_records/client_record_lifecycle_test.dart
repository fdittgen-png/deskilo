// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A client's tab from who read the record to its export: the list is asked for only when it is opened and only with its
// right, says who, when, on what ground and how much, and goes on page by page; whoever may see nothing else is told of
// nothing else; the export keeps its reason, is one export however often it is sent, and claims no file it did not hand
// out. At a phone's and a desk's width, in German, and with doubled text.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/app/feature_sheets_wiring.dart' show clientRecordRightsHeld;
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/members/data/in_memory_client_records.dart';
import 'package:deskilo/features/members/domain/client_consent.dart';
import 'package:deskilo/features/members/domain/client_record.dart';
import 'package:deskilo/features/members/domain/client_record_reads.dart';
import 'package:deskilo/features/members/domain/client_record_repository.dart';
import 'package:deskilo/features/members/presentation/widgets/client_record_reads_list.dart';
import 'package:deskilo/features/members/presentation/widgets/client_records_tab.dart';
import 'package:deskilo/features/members/providers/client_record_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../helpers/mock_providers.dart';
import '../../../helpers/pump_app.dart';

const _phone = Size(390, 844);
const _desk = Size(1440, 900);

/// Every right on the records.
const _all = {
  WorkspacePermission.readClientRecords,
  WorkspacePermission.administerClientRecords,
  WorkspacePermission.recordClientConsent,
  WorkspacePermission.auditClientRecords,
};

/// The store, saying what it was asked and failing on demand.
class _Door extends InMemoryClientRecords {
  _Door({required super.now, required super.writer, required super.held, required super.nameOf});

  final asked = <String>[];
  final requests = <String>[];

  /// The next list of reads does not come.
  Exception? failReads;

  /// The next export is made and its answer lost.
  bool loseExport = false;

  @override
  Future<List<ClientRecordSummary>> recordsOf(String workspaceId, String memberId) {
    asked.add('records');
    return super.recordsOf(workspaceId, memberId);
  }

  @override
  Future<ClientRecord> read(String workspaceId, String recordId) {
    asked.add('record');
    return super.read(workspaceId, recordId);
  }

  @override
  Future<List<ClientConsent>> consentsOf(String workspaceId, String memberId) {
    asked.add('consents');
    return super.consentsOf(workspaceId, memberId);
  }

  @override
  Future<ClientRecordReadsPage> reads(String workspaceId, ClientRecordReadsBy by, String id, {Object? after}) async {
    asked.add('reads');
    final failure = failReads;
    failReads = null;
    if (failure != null) throw failure;
    return super.reads(workspaceId, by, id, after: after);
  }

  @override
  Future<ClientRecordExport> export(
    String workspaceId, {
    required String memberId,
    required String reason,
    required String requestId,
  }) async {
    asked.add('export');
    requests.add(requestId);
    final answer = await super.export(workspaceId, memberId: memberId, reason: reason, requestId: requestId);
    if (loseExport) {
      loseExport = false;
      throw const SocketException('the answer was lost');
    }
    return answer;
  }
}

/// One client's tab on a store with a record, a note and [reads] openings by Ada, the last by someone erased.
class _Tab {
  _Tab(this.tester);

  final WidgetTester tester;
  Set<WorkspacePermission> held = _all;
  String me = 'm-ada';
  late final _Door door;

  /// The files handed out, and what the saver answers.
  final files = <(String, Uint8List)>[];
  SaveOutcome saved = const SavedFile('/tmp/client.json');

  Future<void> open(
    Size size, {
    Set<WorkspacePermission> rights = _all,
    int reads = 1,
    Locale? locale,
    double? textScale,
    Map<String, String> names = const {'m-client': 'Carla Client'},
    bool filmed = false,
  }) async {
    var minute = 0;
    door = _Door(
      now: () => DateTime.utc(2026, 12, 18, 9, minute ~/ 60, minute % 60),
      writer: () => me,
      held: (_) => clientRecordRightsHeld(held),
      nameOf: (_, id) => id == 'm-ada' ? 'Ada Lindner' : null,
    );
    final id = await door.create('ws-1',
        memberId: 'm-client', purpose: 'Follow-up', category: ClientRecordCategory.operational, requestId: 'c');
    await door.writeNote(
        'ws-1',
        ClientNoteDraft(
            recordId: id,
            noteId: 'n',
            expectedRevision: 0,
            category: ClientRecordCategory.operational,
            body: 'Prefers mornings'),
        requestId: 'w');
    for (var i = 0; i < reads; i++) {
      minute = i;
      await door.read('ws-1', id);
    }
    me = 'm-gone';
    minute = reads;
    await door.recordsOf('ws-1', 'm-client');
    me = 'm-ada';
    minute++;
    door.asked.clear();
    held = rights;
    await pumpApp(
      tester,
      Scaffold(
        body: ClientRecordsTab(
          workspaceId: 'ws-1',
          memberId: 'm-client',
          rights: ClientRecordRights(
            canWrite: false,
            canRecordConsent: rights.contains(WorkspacePermission.recordClientConsent),
            isCustomer: false,
            seesRecords: clientRecordsReadable(rights),
            canAudit: rights.contains(WorkspacePermission.auditClientRecords),
            canExport: rights.contains(WorkspacePermission.administerClientRecords),
          ),
        ),
      ),
      size: size,
      locale: locale,
      textScale: textScale,
      overrides: [
        ...standardTestOverrides(),
        clientRecordRepositoryProvider.overrideWithValue(door),
        memberNamesProvider.overrideWith((ref) async => names),
        recordingPrivacyProvider.overrideWithValue(filmed),
        fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
        typedFileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
          files.add((fileName, bytes));
          return saved;
        }),
      ],
    );
    await frames();
  }

  /// Enough frames for a sheet to open or leave.
  Future<void> frames() async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Finder key(String key) => find.byKey(ValueKey(key));

  Future<void> tap(String k) async {
    await tester.ensureVisible(key(k).first);
    await tester.pump();
    await tester.tap(key(k).first);
    await frames();
  }

  Future<void> reason(String text) =>
      tester.enterText(find.descendant(of: key('client-record-export-reason'), matching: find.byType(EditableText)), text);

  /// The rows of the list on top, as their texts.
  Finder row(String text) => find.descendant(of: key('client-record-reads'), matching: find.textContaining(text));
}

void main() {
  final en = AppLocalizationsEn();

  for (final size in [_phone, _desk]) {
    group('at ${size.width.toInt()}', () {
      testWidgets('the list (showClientRecordReads) is asked for when it is opened, newest first, in words, and opens no record', (tester) async {
        final tab = _Tab(tester);
        await tab.open(size);
        expect(tab.door.asked, ['records', 'consents'], reason: 'neither the list nor the export is asked with the tab');
        tab.door.asked.clear();
        await tab.tap('client-record-reads-open');
        expect(tab.door.asked, ['reads']);
        expect(find.byType(ClientRecordReadsList), findsOneWidget);
        expect(tab.row('Ada Lindner'), findsWidgets);
        expect(tab.row(en.clientRecordReaderErased), findsOneWidget);
        expect(tab.row(en.clientRecordReadKindRecord), findsOneWidget);
        expect(tab.row(en.clientRecordGroundAdministrator), findsWidgets);
        expect(tab.row(en.clientRecordReadRevisions(1)), findsOneWidget);
        expect(tab.row(en.clientRecordReadRevisions(0)), findsNothing);
        expect(tester.getTopLeft(tab.row(en.clientRecordReadKindConsents)).dy,
            lessThan(tester.getTopLeft(tab.row(en.clientRecordReadKindRecord)).dy));
        expect(find.textContaining('Prefers mornings'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('with the right to the list alone nothing of a record is asked or said to be there', (tester) async {
        final tab = _Tab(tester);
        await tab.open(size, rights: {WorkspacePermission.auditClientRecords});
        expect(tab.door.asked, isEmpty);
        for (final word in [en.clientRecordsEmpty, en.clientConsentsTitle, en.clientConsentsNone, en.clientRecordsClosed]) {
          expect(find.text(word), findsNothing);
        }
        expect(find.text('Follow-up'), findsNothing);
        expect(tab.key('client-record-export-open'), findsNothing);
        await tab.tap('client-record-reads-open');
        expect(tab.row('Ada Lindner'), findsWidgets);
        expect(tab.door.asked, ['reads']);
      });

      testWidgets('without the right there is no line to the list, without administering none to the export', (tester) async {
        final tab = _Tab(tester);
        await tab.open(size, rights: {WorkspacePermission.readClientRecords});
        expect(find.text('Follow-up'), findsOneWidget);
        expect(tab.key('client-record-reads-open'), findsNothing);
        expect(tab.key('client-record-export-open'), findsNothing);
      });

      testWidgets('the export (showClientRecordExport) asks a reason, hands out the file and names neither client nor reason', (tester) async {
        final tab = _Tab(tester);
        await tab.open(size);
        await tab.tap('client-record-export-open');
        expect(find.text(en.clientRecordExportKept), findsOneWidget);
        await tab.tap('client-record-export-send');
        expect(find.text(en.clientRecordExportReasonRequired), findsOneWidget);
        expect(tab.door.requests, isEmpty);
        await tab.reason('Asked by letter');
        await tab.tap('client-record-export-send');
        final (name, bytes) = tab.files.single;
        expect(name, matches(RegExp(r'^deskilo-client-record-\d{4}-\d{2}-\d{2}\.json$')));
        final json = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
        expect((json['notes']! as List<Object?>).single, containsPair('body', 'Prefers mornings'));
        expect(json['left_out'], hasLength(2));
        expect(tab.key('client-record-export-reason'), findsNothing, reason: 'the form is done');
        expect(find.textContaining('/tmp/client.json'), findsOneWidget);
      });
    });
  }

  testWidgets('more loads the next page; a page that fails keeps the reads and is asked again', (tester) async {
    final tab = _Tab(tester);
    await tab.open(_desk, reads: 60);
    await tab.tap('client-record-reads-open');
    Finder list() => find.descendant(of: tab.key('client-record-reads'), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(tab.key('client-record-reads-more'), 600, scrollable: list(), maxScrolls: 100);
    tab.door.failReads = const SocketException('gone');
    await tab.tap('client-record-reads-more');
    expect(tab.key('client-record-reads-more-failed'), findsOneWidget);
    final retry = find.descendant(of: tab.key('client-record-reads-more-failed'), matching: find.text(en.commonRetry));
    await tester.ensureVisible(retry);
    await tester.pump();
    await tester.tap(retry);
    await tab.frames();
    expect(tab.key('client-record-reads-more-failed'), findsNothing);
    await tester.scrollUntilVisible(tab.key('client-record-read-client-read-000000000'), 600,
        scrollable: list(), maxScrolls: 100);
    expect(tab.key('client-record-reads-more'), findsNothing, reason: 'the oldest read is the end');
  });

  testWidgets('a list that does not come is a failure with its retry; a closed one says only that', (tester) async {
    final tab = _Tab(tester);
    await tab.open(_phone);
    tab.door.failReads = const SocketException('gone');
    await tab.tap('client-record-reads-open');
    expect(find.text(en.clientRecordReadsNone), findsNothing);
    tab.door.failReads = const PostgrestException(message: 'closed', code: DkCode.dkn01);
    await tester.tap(find.text(en.commonRetry));
    await tab.frames();
    expect(find.text(en.clientRecordsClosed), findsOneWidget);
    expect(find.text(en.commonRetry), findsNothing);
  });

  testWidgets('a reader leads to what they read; a client whose name is not shown is a client', (tester) async {
    final tab = _Tab(tester);
    await tab.open(_phone);
    await tab.tap('client-record-reads-open');
    await tester.tap(tab.row('Ada Lindner').first);
    await tab.frames();
    expect(find.text(en.clientRecordReadsOfReader('Ada Lindner')), findsOneWidget);
    expect(tab.row('Carla Client'), findsWidgets);
    expect(tab.door.asked.where((a) => a == 'record'), isEmpty);
  });

  testWidgets('a client the names do not hold is named by a neutral word', (tester) async {
    final tab = _Tab(tester);
    await tab.open(_phone, names: const {});
    await tab.tap('client-record-reads-open');
    await tester.tap(tab.row('Ada Lindner').first);
    await tab.frames();
    expect(tab.row(en.clientRecordReadsClientUnnamed), findsWidgets);
    expect(tab.row('m-client'), findsNothing);
  });

  testWidgets('while the app is filmed a reader has an invented name, and one who is erased has none', (tester) async {
    final tab = _Tab(tester);
    await tab.open(_phone, filmed: true);
    await tab.tap('client-record-reads-open');
    expect(tab.row('Ada Lindner'), findsNothing);
    expect(tab.row(recordingName('m-ada', 'Ada Lindner')), findsWidgets);
    expect(tab.row(en.clientRecordReaderErased), findsOneWidget);
  });

  testWidgets('a lost answer sent again is the same export, and what was typed stays', (tester) async {
    final tab = _Tab(tester);
    await tab.open(_phone);
    await tab.tap('client-record-export-open');
    await tab.reason('Asked by letter');
    tab.door.loseExport = true;
    await tab.tap('client-record-export-send');
    expect(find.text(en.clientRecordExportNotReached), findsOneWidget);
    expect(find.text('Asked by letter'), findsOneWidget);
    expect(tab.files, isEmpty);
    await tab.tap('client-record-export-send');
    expect(tab.files, hasLength(1));
    expect(tab.door.requests.toSet(), hasLength(1));
  });

  testWidgets('a file that was not saved is not said to be, and the next try is the same export', (tester) async {
    final tab = _Tab(tester)..saved = const SaveCancelled();
    await tab.open(_desk);
    await tab.tap('client-record-export-open');
    await tab.reason('Asked by letter');
    await tab.tap('client-record-export-send');
    expect(find.text(en.clientRecordExportNotDelivered), findsOneWidget);
    expect(find.textContaining('/tmp/client.json'), findsNothing);
    tab.saved = const SavedFile('/tmp/client.json');
    await tab.tap('client-record-export-send');
    expect(find.textContaining('/tmp/client.json'), findsOneWidget);
    expect(tab.door.requests.toSet(), hasLength(1));
  });

  testWidgets('a refused export says only that the page is closed, and keeps the reason', (tester) async {
    final tab = _Tab(tester);
    await tab.open(_phone);
    await tab.tap('client-record-export-open');
    await tab.reason('Asked by letter');
    tab.held = {WorkspacePermission.readClientRecords};
    await tab.tap('client-record-export-send');
    expect(find.text(en.clientRecordsClosed), findsOneWidget);
    expect(find.text('Asked by letter'), findsOneWidget);
    expect(tab.files, isEmpty);
  });

  for (final size in [_phone, _desk]) {
    testWidgets('in German with doubled text the list and the form are whole at ${size.width.toInt()}', (tester) async {
      final AppLocalizations de = AppLocalizationsDe();
      final tab = _Tab(tester);
      await tab.open(size, locale: const Locale('de'), textScale: 2);
      await tab.tap('client-record-reads-open');
      await tester.scrollUntilVisible(tab.row(de.clientRecordReaderErased), 200,
          scrollable: find.descendant(of: tab.key('client-record-reads'), matching: find.byType(Scrollable)).first);
      expect(tab.row(de.clientRecordReaderErased), findsOneWidget);
      expect(tester.takeException(), isNull);
      Navigator.of(tester.element(tab.key('client-record-reads'))).pop();
      await tab.frames();
      await tab.tap('client-record-export-open');
      expect(find.text(de.clientRecordExportKept), findsOneWidget);
      await tab.reason('Per Brief');
      await tab.tap('client-record-export-send');
      expect(tab.files, hasLength(1));
      expect(tester.takeException(), isNull);
    });
  }
}
