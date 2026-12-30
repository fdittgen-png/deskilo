// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Two servers hold the same business, and the selection goes from one to the other while the owner decides: while the second one is read,
// while the second factor is asked for, while the name is typed, and between saving the file and saying so. Only the first server is told, or
// none; the second one is never answered with what was read or typed for the first.
import 'dart:async';

import 'package:deskilo/app/demo_business_move.dart';
import 'package:deskilo/app/demo_old_records.dart';
import 'package:deskilo/core/demo/data/mcp_admin_repository.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/features/mcp/presentation/business_moved_screen.dart';
import 'package:deskilo/features/mcp/presentation/old_records_screen.dart';
import 'package:deskilo/features/mcp/providers/business_move_providers.dart';
import 'package:deskilo/features/workspace/domain/business_move.dart';
import 'package:deskilo/features/workspace/domain/business_old_records.dart';
import 'package:deskilo/features/workspace/providers/move_server_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// Where both servers say the business went.
final _away = BusinessMoved(name: 'New', address: 'https://new-server.example.com', country: 'DE', movedAt: DateTime.utc(2026, 11, 29));

/// The old records on one server; [waits]: its answer to the first question is held back.
class _Records extends FakeOldRecordsRepository {
  _Records(String name, {bool ready = true})
    : super(current: FakeOldRecordsRepository.asked(DateTime.utc(2026, 12, 29), fileReady: ready), serverName: name);

  Completer<void>? waits;

  /// How often it was told that the file is saved or not needed.
  int filesDone = 0;

  @override
  Future<OldRecords> read(String workspaceId) async {
    await waits?.future;
    return super.read(workspaceId);
  }

  @override
  Future<void> fileDone(String workspaceId, int? lines) {
    filesDone++;
    return super.fileDone(workspaceId, lines);
  }
}

/// The move on one server; [waits]: its answer is held back.
class _Move extends FakeBusinessMoveRepository {
  Completer<void>? waits;

  @override
  Future<BusinessMoved?> moved(String workspaceId) async {
    await waits?.future;
    return super.moved(workspaceId);
  }
}

/// Which of the two servers is selected.
class _Selected extends Notifier<bool> {
  @override
  bool build() => true;

  /// Goes to the second server.
  void second() => state = false;
}

final _firstIsSelected = NotifierProvider<_Selected, bool>(_Selected.new);

/// Both servers, and the page of the owner on the first.
class _Two {
  _Two({bool ready = true}) : a = _Records('first.example.com', ready: ready), b = _Records('second.example.com', ready: ready);

  final _Records a;
  final _Records b;
  final _Move moveA = _Move()..gone = _away;
  final _Move moveB = _Move()..gone = _away;

  /// The file dialog: it stays open until this is completed.
  final saved = Completer<SaveOutcome>();

  late final _first = MoveServer(move: moveA, oldRecords: a);
  late final _second = MoveServer(move: moveB, oldRecords: b);

  /// Shows [page]; [factor]: the second factor is asked for.
  Future<void> show(WidgetTester tester, Widget page, {bool factor = false}) async {
    await pumpApp(tester, page, size: const Size(1000, 1400), locale: const Locale('en'), overrides: [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
        secondFactor: FakeSecondFactorRepository(verifiedTotpId: 'factor'),
      ),
      moveAsksSecondFactorProvider.overrideWithValue(factor),
      selectedMoveServerProvider.overrideWith((ref) => ref.watch(_firstIsSelected) ? _first : _second),
      fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
      typedFileSaverProvider.overrideWithValue(({required bytes, required fileName}) => saved.future),
    ]);
    await tester.pumpAndSettle();
  }

  /// Selects the second server, which holds the same business.
  Future<void> change(WidgetTester tester) async {
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(_firstIsSelected.notifier).second();
    await tester.pump();
    await tester.pump();
  }
}

/// Taps the widget of [key].
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  // a dialog or a server can stay open: no settling
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('while the second server is read, nothing of the first one can be pressed', (tester) async {
    final two = _Two(ready: false)..b.waits = Completer();
    await two.show(tester, const OldRecordsScreen());
    expect(find.text('Atelier Nord on the server first.example.com'), findsOneWidget);
    await two.change(tester);
    for (final key in ['old-records-yes', 'old-records-no', 'old-records-file-save', 'old-records-file-skip', 'old-records-where']) {
      expect(find.byKey(ValueKey(key)), findsNothing, reason: key);
    }
    two.b.waits!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Atelier Nord on the server second.example.com'), findsOneWidget);
    expect([...two.a.answers, ...two.b.answers], isEmpty);
  });

  testWidgets('the page of the move: no code of the first server while the second is read', (tester) async {
    final two = _Two()..moveB.waits = Completer();
    await two.show(tester, const BusinessMovedScreen());
    expect(find.byKey(const ValueKey('business-moved-code-show')), findsOneWidget);
    await two.change(tester);
    expect(find.byKey(const ValueKey('business-moved-code-show')), findsNothing);
    expect(find.byKey(const ValueKey('business-moved-to')), findsNothing);
    two.moveB.waits!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('business-moved-code-show')), findsOneWidget);
  });

  for (final step in ['old-records-no', 'old-records-file-skip']) {
    testWidgets('$step: the server changes while the second factor is open', (tester) async {
      final two = _Two(ready: false);
      await two.show(tester, const OldRecordsScreen(), factor: true);
      await _tap(tester, step);
      expect(find.byKey(const ValueKey('mfa-code')), findsOneWidget);
      await two.change(tester);
      await tester.enterText(find.descendant(of: find.byKey(const ValueKey('mfa-code')), matching: find.byType(EditableText)), '123456');
      await _tap(tester, 'mfa-verify');
      await tester.pumpAndSettle();
      expect(two.b.answers, isEmpty);
      expect(two.b.filesDone, 0);
    });
  }

  testWidgets('the name typed for the first server never agrees on the second', (tester) async {
    final two = _Two();
    await two.show(tester, const OldRecordsScreen(), factor: true);
    await _tap(tester, 'old-records-yes');
    expect(tester.widget<Text>(find.byKey(const ValueKey('old-records-form-here'))).data, 'Atelier Nord on the server first.example.com');
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('old-records-name')), matching: find.byType(EditableText)), 'Atelier Nord');
    await two.change(tester);
    await _tap(tester, 'old-records-yes-send');
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('mfa-code')), matching: find.byType(EditableText)), '123456');
    await _tap(tester, 'mfa-verify');
    await tester.pumpAndSettle();
    expect(two.a.answers, ['yes: Atelier Nord']);
    expect(two.b.answers, isEmpty);
  });

  testWidgets('the server changes between saving the file and saying so', (tester) async {
    final two = _Two(ready: false);
    await two.show(tester, const OldRecordsScreen());
    await _tap(tester, 'old-records-file-save');
    await two.change(tester);
    two.saved.complete(const SavedFile('old-records.json'));
    await tester.pumpAndSettle();
    expect(two.a.filesDone, 1, reason: 'the file is of the first server');
    expect(two.b.filesDone, 0);
    expect(find.byKey(const ValueKey('old-records-file-first')), findsOneWidget, reason: 'the second one still waits for its own file');
  });
}
