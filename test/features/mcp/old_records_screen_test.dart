// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question about the old records of a business that moved: the owner reads what goes and what stays, settles the file, says yes with
// the typed name or no, and takes the yes back; members read the day; and once the records go the page says where the business is.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/demo_business_move.dart';
import 'package:deskilo/app/demo_old_records.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/storage/active_workspace_store.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/mcp/presentation/business_moved_screen.dart';
import 'package:deskilo/features/mcp/presentation/old_records_screen.dart';
import 'package:deskilo/features/mcp/providers/business_move_providers.dart';
import 'package:deskilo/features/mcp/providers/old_records_providers.dart';
import 'package:deskilo/features/workspace/domain/business_move.dart';
import 'package:deskilo/features/workspace/domain/business_old_records.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/widgets/ended_access.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_journey.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _day = DateTime.utc(2026, 12, 29, 10);

/// Where the business is, with what is said about its old records.
BusinessMoved _moved({bool gone = false, DateTime? asked, DateTime? goes}) => BusinessMoved(
  name: 'Nordlicht Server',
  address: 'https://new-server.example.com',
  country: 'DE',
  movedAt: DateTime.utc(2026, 11, 29, 10),
  business: gone ? 'Atelier Nord' : '',
  gone: gone,
  recordsAskedAt: asked,
  recordsGoAt: goes,
);

/// What the server refuses with, by its [reason].
PostgrestException _refusal(String reason) => PostgrestException(message: 'no', code: DkCode.dkr27, details: '{"reason": "$reason"}');

Finder _key(String key) => find.byKey(ValueKey(key));

/// Shows the page of the owner over [server]; [saved] collects the files.
Future<void> _open(
  WidgetTester tester,
  FakeOldRecordsRepository server, {
  FakeBusinessMoveRepository? move,
  List<String>? saved,
  SaveOutcome Function(String name)? save,
  Size size = const Size(390, 844),
  Locale? locale,
  double? textScale,
}) async {
  await pumpApp(tester, const OldRecordsScreen(), size: size, locale: locale, textScale: textScale, overrides: [
    ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), oldRecords: server, businessMove: move ?? (FakeBusinessMoveRepository()..gone = _moved())),
    moveAsksSecondFactorProvider.overrideWithValue(false),
    fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
    typedFileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
      saved?.add(fileName);
      return save?.call(fileName) ?? const SaveCancelled();
    }),
  ]);
  await tester.pumpAndSettle();
}

/// Brings the widget of [key] into view and taps it.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

void main() {
  test('a state this app does not know is a failed read, never "nothing to do"', () {
    expect(() => OldRecords.fromJson(const {'state': 'someday'}), throwsFormatException);
    expect(OldRecords.fromJson(const {'state': 'none'}).state, OldRecordsState.none);
  });

  testWidgets('yes waits for the file, then takes the typed name, and is taken back', (tester) async {
    final server = FakeOldRecordsRepository(current: FakeOldRecordsRepository.asked(_day), now: () => _day);
    await _open(tester, server);
    expect(_key('old-records-file-first'), findsOneWidget);
    expect(tester.widget<FilledButton>(_key('old-records-yes')).onPressed, isNull);
    await _tap(tester, 'old-records-file-skip');
    expect(_key('old-records-file-ready'), findsOneWidget);
    await _tap(tester, 'old-records-yes');
    await tester.enterText(find.descendant(of: _key('old-records-name'), matching: find.byType(EditableText)), 'Atelier Süd');
    await _tap(tester, 'old-records-yes-send');
    expect(server.answers, isEmpty, reason: 'another name is no yes');
    await tester.enterText(find.descendant(of: _key('old-records-name'), matching: find.byType(EditableText)), 'Atelier Nord');
    await _tap(tester, 'old-records-yes-send');
    expect(server.answers, ['yes: Atelier Nord']);
    expect(_key('old-records-agreed'), findsOneWidget);
    await _tap(tester, 'old-records-no');
    expect(server.answers.last, 'no');
    expect(_key('old-records-waits'), findsOneWidget);
    expect(_key('old-records-yes'), findsNothing);
  });

  testWidgets('a file that was not saved does not count, a saved one does', (tester) async {
    final server = FakeOldRecordsRepository(current: FakeOldRecordsRepository.asked(_day));
    final saved = <String>[];
    SaveOutcome? outcome;
    await _open(tester, server, saved: saved, save: (_) => outcome ?? const SaveCancelled());
    await _tap(tester, 'old-records-file-save');
    expect(_key('old-records-file-problem'), findsOneWidget);
    expect(server.current.fileReady, isFalse);
    outcome = const SavedFile('old-records.json');
    await _tap(tester, 'old-records-file-save');
    expect(server.current.fileReady, isTrue);
    expect(saved.last, startsWith('old-records-'));
  });

  testWidgets('a refused answer is said, and changes nothing', (tester) async {
    final server = FakeOldRecordsRepository(current: FakeOldRecordsRepository.asked(_day, fileReady: true));
    await _open(tester, server, locale: const Locale('en'));
    server.refused = _refusal('not_asked');
    await _tap(tester, 'old-records-no');
    expect(find.textContaining('The question has not come yet'), findsWidgets);
    expect(server.answers, isEmpty);
  });

  testWidgets('once the records go the page says where the business is, not that the owner is none', (tester) async {
    final server = FakeOldRecordsRepository()..refused = _refusal('not_owner');
    await _open(tester, server, move: FakeBusinessMoveRepository()..gone = _moved(gone: true));
    expect(_key('old-records-gone'), findsOneWidget);
    expect(find.textContaining('https://new-server.example.com'), findsOneWidget);
  });

  testWidgets('nobody but the owner is asked, and a failed read is tried again', (tester) async {
    final server = FakeOldRecordsRepository()..refused = _refusal('not_owner');
    await _open(tester, server, locale: const Locale('en'));
    expect(find.text('Only the owner decides where the business goes.'), findsOneWidget);
    server.refused = Exception('no line');
    await _open(tester, server);
    expect(_key('old-records-retry'), findsOneWidget);
    server.refused = null;
    await _tap(tester, 'old-records-retry');
    expect(_key('old-records-none'), findsOneWidget);
  });

  testWidgets('a server from before the question says so', (tester) async {
    await _open(tester, FakeOldRecordsRepository()..refused = const PostgrestException(message: 'unknown', code: PgCode.pgrstFunctionNotFound));
    expect(_key('old-records-unknown'), findsOneWidget);
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('it stands in German with large text at ${width.round()} px', (tester) async {
      await _open(tester, FakeOldRecordsRepository(current: FakeOldRecordsRepository.asked(_day)), size: Size(width, 900), locale: const Locale('de'), textScale: 2);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(_key('old-records-no'));
      expect(find.text('Nein, behalten'), findsOneWidget);
    });
  }

  group('what members read', () {
    /// Shows the page of the moved business, or the one of the business with the number [business].
    Future<void> open(WidgetTester tester, BusinessMoved moved, {String? business}) async {
      await pumpApp(tester, BusinessMovedScreen(elsewhere: business == null ? null : (server: 'inst-home', business: business)), size: const Size(390, 844), locale: const Locale('en'), overrides: [
        ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), businessMove: FakeBusinessMoveRepository()..gone = moved),
        enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.businessesOnOtherServers}),
      ]);
      await tester.pumpAndSettle();
    }

    testWidgets('nothing while the question is far, then the day of the question, then the day of the deletion', (tester) async {
      await open(tester, _moved());
      expect(_key('business-moved-records'), findsNothing);
      await open(tester, _moved(asked: DateTime.utc(2027, 1, 5, 10)));
      expect(find.textContaining('From Jan 5, 2027 on, the owner is asked'), findsOneWidget);
      expect(_key('business-moved-code-show'), findsOneWidget);
      await open(tester, _moved(asked: DateTime.utc(2027, 1, 5, 10), goes: DateTime.utc(2027, 1, 12, 10)));
      expect(find.textContaining('are deleted from Jan 12, 2027 on'), findsOneWidget);
    });

    testWidgets('once they are gone: where it is and whom to ask, no code and no way into it', (tester) async {
      await open(tester, _moved(gone: true), business: 'ws-gone');
      expect(find.text('Atelier Nord'), findsOneWidget);
      expect(_key('business-moved-to'), findsOneWidget);
      expect(find.textContaining('ask the owner of the business to let you in'), findsOneWidget);
      expect(_key('business-moved-code-show'), findsNothing);
      expect(_key('business-moved-look'), findsNothing);
    });

    testWidgets('the personal page names the business that was opened last and is gone', (tester) async {
      await pumpApp(tester, const Scaffold(body: EndedAccess()), locale: const Locale('en'), overrides: [
        ...standardTestOverrides(
          workspace: FakeWorkspaceRepository.withWorkspace(),
          businessMove: FakeBusinessMoveRepository()..gone = _moved(gone: true),
          activeWorkspace: _LastOpened(),
        ),
        currentAccountIdProvider.overrideWithValue('account-1'),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Atelier Nord has moved to another server.'), findsOneWidget);
    });
  });

  testWidgets('the Demo: the line under What needs you opens the question, and it is answered both ways', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // the Demo has clocks that never stand still
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    final journey = DemoJourney.start();
    addTearDown(journey.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
    await settle();
    final scope = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    final server = scope.read(oldRecordsRepositoryProvider) as FakeOldRecordsRepository
      ..current = FakeOldRecordsRepository.asked(scope.read(clockProvider).now(), fileReady: true);
    (scope.read(businessMoveRepositoryProvider) as FakeBusinessMoveRepository).gone = _moved();
    // the function of the move is off in every business until its owner switches it on
    final business = (await scope.read(currentWorkspaceProvider.future))!;
    final id = business.id;
    await scope.read(workspaceRepositoryProvider).setFeatureFlags(id, {...Map<String, bool>.from(business.featureFlags), WorkspaceFeature.businessesOnOtherServers.dbKey: true});
    scope
      ..invalidate(myWorkspacesProvider)
      ..read(oldRecordsCommandsProvider).readAgain(id);
    await settle();
    await tester.ensureVisible(_key('business-moved-look'));
    await tester.tap(_key('business-moved-look'));
    await settle();
    final router = scope.read(routerProvider)..go(Routes.attention);
    await settle();
    final line = find.textContaining(RegExp('(old records of|alten Daten von) Atelier Nord'));
    await tester.scrollUntilVisible(line, 200, scrollable: find.byType(Scrollable).last);
    await tester.pump();
    await tester.tap(line);
    await settle();
    expect(router.state.uri.path, Routes.oldRecords);
    await tester.ensureVisible(_key('old-records-no'));
    await tester.tap(_key('old-records-no'));
    await settle();
    expect(server.answers, ['no']);
    server.current = FakeOldRecordsRepository.asked(scope.read(clockProvider).now(), fileReady: true);
    scope.read(oldRecordsCommandsProvider).readAgain(id);
    await settle();
    await tester.ensureVisible(_key('old-records-yes'));
    await tester.tap(_key('old-records-yes'));
    await settle();
    await tester.enterText(find.descendant(of: _key('old-records-name'), matching: find.byType(EditableText)), 'Atelier Nord');
    await tester.tap(_key('old-records-yes-send'));
    await settle();
    expect(server.answers.last, 'yes: Atelier Nord');
  });
}

/// A device on which a business was opened last that is on no list any more.
class _LastOpened implements ActiveWorkspaceStore {
  @override
  Future<String?> read(String account) async => 'ws-gone';

  @override
  Future<void> write(String account, String? workspaceId) async {}
}
