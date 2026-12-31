// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The operator sends a refused status message again: the same one, once, also when the button is tapped twice.
import 'dart:async';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/fake_stopped_outside.dart';
import 'package:deskilo/core/demo/data/mcp_admin_repository.dart';
import 'package:deskilo/features/mcp/presentation/diagnostics_screen.dart';
import 'package:deskilo/features/mcp/presentation/widgets/refused_statuses.dart';
import 'package:deskilo/features/workspace/domain/stopped_outside.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _again = ValueKey('refused-statuses-again-s-1');

/// Refuses to send while [refuses].
class _Server extends FakeStoppedOutside {
  _Server({required bool inTime})
    : super(
        now: DateTime.now,
        servers: [
          RefusedStatuses(id: 's-1', server: 'https://partner.example', count: 1, again: inTime, since: DateTime.utc(2026, 12)),
        ],
      );

  bool refuses = false;

  /// How often it was asked to send, whatever it answered.
  int asked = 0;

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
    await tester.tap(find.byKey(_again));
    await tester.pumpAndSettle();
    expect(find.text(l10n.refusedStatusesNotSent), findsOneWidget);
    server.refuses = false;
    await tester.tap(find.byKey(_again));
    await tester.pumpAndSettle();
    expect(server.sentAgain, ['s-1']);
  });
}
