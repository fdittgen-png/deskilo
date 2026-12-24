// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5253 -- a session's logistical note on its roster: in memory as 1230 keeps it (the practitioner of the session with
// viewRoster, or whoever books for any practitioner; nobody else; at most 500 characters; empty removes it; who wrote it
// and when kept), the server's answer read, the refusal decoded, the Demo's note, and on the roster at a phone's and a
// tablet's width: the note written and read by its practitioner, the sheet saying what the note is for, and nothing of
// it for a practitioner of another session.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_session_notes.dart';
import 'package:deskilo/core/demo/demo_names.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_note.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/session_note.dart';
import 'package:deskilo/features/sessions/domain/session_roster_refusal.dart';
import 'package:deskilo/features/sessions/providers/session_note_providers.dart';
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';

const _yoga = 'demo-roster-session-yoga';
const _barre = 'demo-roster-session-barre';
const _practitioner = {WorkspacePermission.viewRoster};
const _planner = {WorkspacePermission.manageServices};

InMemorySessionRoster _roster() {
  final seed = demoSessionRosters(kTestNow);
  return InMemorySessionRoster(
    sessions: seed.sessions,
    mine: seed.mine,
    now: () => kTestNow,
  );
}

Matcher _refused(String code, [String? reason]) => isA<PostgrestException>()
    .having((e) => e.code, 'code', code)
    .having(
      (e) => e.details,
      'details',
      reason == null ? anything : contains('"$reason"'),
    );

Future<void> _pump(
  WidgetTester tester,
  Size size,
  String session,
  SessionNotePort port,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final roster = _roster();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionRoster: roster),
        sessionNotePortProvider.overrideWithValue(port),
        enabledFeaturesSyncProvider.overrideWithValue(
          WorkspaceFeature.values.toSet(),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .push(Routes.sessionRosterOf(session)),
  );
  await tester.pumpAndSettle();
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// The notes, whose first answer to a save runs out of time after the note was saved.
class _LosesFirst extends InMemorySessionNotes {
  _LosesFirst(super._roster, {required super.rights, required super.writer});

  bool _lost = false;

  @override
  Future<SessionNote> write(String workspaceId, {required String sessionId, required String text}) async {
    final saved = await super.write(workspaceId, sessionId: sessionId, text: text);
    if (_lost) return saved;
    _lost = true;
    throw TimeoutException('no answer');
  }
}

void main() {
  group('in memory, as 1230 keeps it', () {
    test('the practitioner of the session writes and reads it; who and when are kept; empty removes it', () async {
      final port = InMemorySessionNotes(
        _roster(),
        rights: _practitioner,
        writer: 'Inès Morel',
      );
      expect((await port.read('ws-1', sessionId: _yoga)).isWritten, isFalse);
      await port.write(
        'ws-1',
        sessionId: _yoga,
        text: '  Room changed: Studio 2  ',
      );
      final note = await port.read('ws-1', sessionId: _yoga);
      expect(
        (note.text, note.writtenBy, note.writtenAt),
        ('Room changed: Studio 2', 'Inès Morel', kTestNow),
      );
      await port.write('ws-1', sessionId: _yoga, text: '   ');
      expect((await port.read('ws-1', sessionId: _yoga)).isWritten, isFalse);
    });

    test('refused: another practitioner\'s session, no roster right, an unknown session, a longer note', () async {
      final port = InMemorySessionNotes(_roster(), rights: _practitioner);
      expect(
        port.read('ws-1', sessionId: _barre),
        throwsA(_refused(DkCode.dko14, SessionRosterRefusal.notAssigned.wire)),
      );
      expect(
        port.write('ws-1', sessionId: _barre, text: 'x'),
        throwsA(_refused(DkCode.dko14, SessionRosterRefusal.notAssigned.wire)),
      );
      expect(
        InMemorySessionNotes(
          _roster(),
          rights: const {},
        ).read('ws-1', sessionId: _yoga),
        throwsA(_refused(DkCode.dkn01)),
      );
      expect(
        port.read('ws-1', sessionId: 'nowhere'),
        throwsA(_refused(DkCode.dko14, SessionRosterRefusal.unknown.wire)),
      );
      expect(
        port.write(
          'ws-1',
          sessionId: _yoga,
          text: 'x' * (sessionNoteMaxLength + 1),
        ),
        throwsA(_refused(DkCode.dko14, SessionRosterRefusal.note.wire)),
      );
      await port.write(
        'ws-1',
        sessionId: _yoga,
        text: 'x' * sessionNoteMaxLength,
      );
    });

    test('whoever books for any practitioner reads and writes every session\'s note', () async {
      final port = InMemorySessionNotes(_roster(), rights: _planner);
      await port.write('ws-1', sessionId: _barre, text: 'Bring the blocks');
      expect(
        (await port.read('ws-1', sessionId: _barre)).text,
        'Bring the blocks',
      );
    });
  });

  test(
    'the server\'s answer is read, a note or none, and its refusal decoded',
    () {
      final note = SessionNote.fromJson(const {
        'session_id': 's1',
        'note': 'Bring mats',
        'written_by': 'Ana',
        'written_at': '2026-12-20T08:00:00Z',
      });
      expect(
        (note.sessionId, note.text, note.writtenBy, note.writtenAt),
        ('s1', 'Bring mats', 'Ana', DateTime.utc(2026, 12, 20, 8)),
      );
      expect(
        SessionNote.fromJson(const {'session_id': 's1', 'note': null})
            .isWritten,
        isFalse,
      );
      expect(
        SessionRosterRefusal.of('not_assigned'),
        SessionRosterRefusal.notAssigned,
      );
    },
  );

  test(
    'the Demo\'s class under way carries a note in the visitor\'s language',
    () async {
      final roster = _roster();
      final container = ProviderContainer(
        overrides: [
          sessionRosterPortProvider.overrideWithValue(roster),
          myPermissionsProvider.overrideWithValue(
            WorkspacePermission.values.toSet(),
          ),
          sessionNoteSeedProvider.overrideWithValue(
            demoSessionNotes(kTestNow, SessionNote.new),
          ),
        ],
      );
      addTearDown(container.dispose);
      final note = await container
          .read(sessionNotePortProvider)
          .read('ws-1', sessionId: _yoga);
      expect(
        (note.text, note.writtenBy),
        (DemoNames.of(DemoName.sessionNote), 'Inès Morel'),
      );
    },
  );

  for (final (name, size) in [
    ('phone', const Size(390, 844)),
    ('tablet', const Size(1024, 1366)),
  ]) {
    testWidgets(
      'showSessionNoteSheet: on a $name, the practitioner writes the note of their session and reads it back',
      (tester) async {
        final port = InMemorySessionNotes(
          _roster(),
          rights: _practitioner,
          writer: 'Inès Morel',
        );
        await _pump(tester, size, _yoga, port);
        expect(find.text('No note for this session.'), findsOneWidget);
        await tester.tap(_key('session-note-edit'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('belong in the client records'),
          findsOneWidget,
        );
        await tester.enterText(
          find.byType(TextField).last,
          'Room changed: Studio 2. Bring mats.',
        );
        await tester.tap(_key('session-note-save'));
        await tester.pumpAndSettle();
        expect(
          _key('session-note-save'),
          findsNothing,
          reason: 'the sheet closed',
        );
        expect(
          find.text('Room changed: Studio 2. Bring mats.'),
          findsOneWidget,
        );
        expect(find.textContaining('Written by Inès Morel'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('a note whose answer ran out of time is not called refused, and is saved again', (tester) async {
    final port = _LosesFirst(_roster(), rights: _practitioner, writer: 'Inès Morel');
    await _pump(tester, const Size(390, 844), _yoga, port);
    await tester.tap(_key('session-note-edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Bring mats.');
    await tester.tap(_key('session-note-save'));
    await tester.pumpAndSettle();
    expect(find.text(AppLocalizationsEn().sessionNoteLost), findsOneWidget);
    await tester.tap(_key('session-note-save'));
    await tester.pumpAndSettle();
    expect(_key('session-note-save'), findsNothing, reason: 'the sheet closed');
    expect(find.text('Bring mats.'), findsOneWidget);
  });

  testWidgets('a practitioner of another session sees nothing of its note', (
    tester,
  ) async {
    final port = InMemorySessionNotes(_roster(), rights: _practitioner);
    await _pump(tester, const Size(390, 844), _barre, port);
    expect(
      _key('roster-service'),
      findsOneWidget,
      reason: 'the roster itself stands',
    );
    expect(_key('session-note'), findsNothing);
    expect(_key('session-note-edit'), findsNothing);
  });
}
