// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The operator sends a refused status message again: the same one, once, also when the button is tapped twice. Or records that it was
// settled with the operator of the other server: a note is required, nothing is sent, and the page keeps what was settled.
import 'dart:async';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/fake_stopped_outside.dart';
import 'package:deskilo/core/demo/data/mcp_admin_repository.dart';
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/features/mcp/presentation/diagnostics_screen.dart';
import 'package:deskilo/features/mcp/presentation/widgets/refused_statuses.dart';
import 'package:deskilo/features/mcp/presentation/widgets/settle_statuses_form.dart';
import 'package:deskilo/features/workspace/domain/stopped_outside.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _again = ValueKey('refused-statuses-again-s-1');
const _settle = ValueKey('refused-statuses-settle-s-1');
const _note = ValueKey('settle-statuses-note');
const _save = ValueKey('settle-statuses-save');

/// Refuses to send while [refuses].
class _Server extends FakeStoppedOutside {
  _Server({required bool inTime, ServerMessageKind kind = ServerMessageKind.status})
    : super(
        now: DateTime.now,
        servers: [
          RefusedStatuses(id: 's-1', server: 'https://partner.example', count: 1, again: inTime, kind: kind, since: DateTime.utc(2026, 12), messages: const ['m-1']),
        ],
      );

  bool refuses = false;

  /// How often it was asked to send, whatever it answered.
  int asked = 0;

  /// The notes it was asked to keep, whatever it answered.
  final notes = <String>[];

  @override
  Future<int> settle(List<String> messages, String note) {
    notes.add(note);
    return super.settle(messages, note);
  }

  /// Where set, the answer waits for it, as over a slow line.
  Completer<void>? answers;

  @override
  Future<StatusesAgain> sendAgain(String id) async {
    asked++;
    await answers?.future;
    if (refuses) throw const PostgrestException(message: 'no', code: PgCode.raiseException);
    return super.sendAgain(id);
  }
}

/// Shows the list of [server].
Future<void> _open(WidgetTester tester, _Server server) async {
  await pumpApp(tester, const Scaffold(body: SingleChildScrollView(child: RefusedStatusesPart())), overrides: standardTestOverrides(
    stoppedOutside: server,
    secondFactor: FakeSecondFactorRepository(aal2: true, verifiedTotpId: 'factor'),
  ));
  await tester.pumpAndSettle();
}

/// Taps what has [key] and lets the page settle.
Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

void main() {
  final l10n = AppLocalizationsEn();

  testWidgets('two taps send it once, and then the server is gone from the list', (tester) async {
    final server = _Server(inTime: true);
    await _open(tester, server);
    expect(find.text(l10n.attentionRefusedStatus('https://partner.example', 1)), findsOneWidget);
    final answers = server.answers = Completer<void>();
    // twice before the page is drawn again, and once more while the answer is awaited
    await tester.tap(find.byKey(_again));
    await tester.tap(find.byKey(_again));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(_again), warnIfMissed: false);
    await tester.pump();
    expect(server.asked, 1, reason: 'the server is asked once');
    answers.complete();
    await tester.pumpAndSettle();
    expect(server.sentAgain, ['s-1']);
    expect(find.byKey(_again), findsNothing);
    expect(find.text(l10n.refusedStatusesSent('https://partner.example')), findsOneWidget);
  });

  testWidgets('the page of the server holds it, at the other servers', (tester) async {
    await pumpApp(tester, const DiagnosticsScreen(businesses: true), overrides: standardTestOverrides(
      stoppedOutside: _Server(inTime: true),
      secondFactor: FakeSecondFactorRepository(aal2: true, verifiedTotpId: 'factor'),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(_again), findsOneWidget);
  });

  testWidgets('one past its time has no button and says why', (tester) async {
    await _open(tester, _Server(inTime: false));
    expect(find.byKey(_again), findsNothing);
    expect(find.text(l10n.attentionRefusedStatusLate('https://partner.example', 1)), findsOneWidget);
    expect(find.textContaining('send it again'), findsNothing, reason: 'no promise of a button that is not there');
  });

  testWidgets('a failed sending says so and can be tried again', (tester) async {
    final server = _Server(inTime: true)..refuses = true;
    await _open(tester, server);
    await _tap(tester, _again);
    expect(find.text(l10n.refusedStatusesNotSent), findsOneWidget);
    server.refuses = false;
    await _tap(tester, _again);
    expect(server.sentAgain, ['s-1']);
  });

  testWidgets('settled with its operator: the note is required, nothing is sent, and the page keeps it', (tester) async {
    final server = _Server(inTime: false);
    await _open(tester, server);
    expect(find.text(l10n.settledStatusesTitle), findsNothing);
    await _tap(tester, _settle);
    expect(find.byType(SettleStatusesForm), findsOneWidget);
    expect(find.text(l10n.settledStatusesMeaning('https://partner.example')), findsOneWidget);
    expect(find.text(l10n.settledStatusesNoteHelp), findsOneWidget);

    await tester.enterText(find.byKey(_note), '   ');
    await _tap(tester, _save);
    expect(find.text(l10n.settledStatusesNoteMissing), findsOneWidget);
    expect(server.notes, isEmpty, reason: 'blanks do not reach the server');

    await tester.enterText(find.byKey(_note), ' by telephone ');
    await tester.tap(find.byKey(_save));
    await _tap(tester, _save);
    expect(server.notes, ['by telephone']);
    expect(server.sentAgain, isEmpty);
    expect(find.byKey(const ValueKey('refused-statuses-s-1')), findsNothing);
    expect(find.text(l10n.settledStatusesLine('https://partner.example', 1)), findsOneWidget);
    expect(find.textContaining(RegExp(r'^by telephone\n.*Ada Lindqvist$')), findsOneWidget);
    expect(find.byType(SettleStatusesForm), findsNothing);
    expect(find.text(l10n.settledStatusesDone), findsOneWidget);
  });

  for (final (kind, says, meaning, kept) in [
    (ServerMessageKind.membership, 'sent again by itself', l10n.settledMembershipsMeaning, l10n.settledMembershipsLine),
    (ServerMessageKind.endedMembership, 'not sent again', l10n.settledStatusesMeaning, l10n.settledEndedMembershipsLine),
  ]) {
    testWidgets('a refused ${kind.name} has no button to send, and settled the list says what it was', (tester) async {
      final server = _Server(inTime: false, kind: kind);
      await _open(tester, server);
      expect(find.textContaining(says), findsOneWidget);
      expect(find.text(l10n.refusedStatusesAgain), findsNothing);
      await _tap(tester, _settle);
      expect(find.text(meaning('https://partner.example')), findsOneWidget);
      await tester.enterText(find.byKey(_note), 'by telephone');
      await _tap(tester, _save);
      expect(find.byKey(const ValueKey('refused-statuses-s-1')), findsNothing);
      expect(find.text(kept('https://partner.example', 1)), findsOneWidget);
    });
  }

  testWidgets('one a second operator settled meanwhile keeps its first note', (tester) async {
    final server = _Server(inTime: true);
    await _open(tester, server);
    await _tap(tester, _settle);
    await server.settle(['m-1'], 'by letter');
    await tester.enterText(find.byKey(_note), 'by telephone');
    await _tap(tester, _save);
    expect(find.text(l10n.settledStatusesBefore), findsOneWidget);
    expect(find.textContaining('by letter'), findsOneWidget);
    expect(find.textContaining('by telephone'), findsNothing);
  });

  test('the refusals of a note are said in words', () async {
    final server = _Server(inTime: true);
    Future<String?> said(String note) async {
      try {
        await server.settle(['m-1'], note);
      } on PostgrestException catch (e) {
        return knownRefusalText(l10n, e);
      }
      return null;
    }

    expect(await said(' '), l10n.settledStatusesNoteMissing);
    expect(await said('x' * (settledNoteLength + 1)), l10n.refusalRestNote);
    expect(server.servers, hasLength(1), reason: 'a refusal settles nothing');
  });
}
