// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page "What your business does" as each kind of business sees it, on a phone and on a wide screen: only its own
// questions, in words, and under a yes that cannot come yet what it needs first.
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/setup_journey.dart';
import 'package:deskilo/features/workspace/domain/setup_question.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/screens/setup_levels_screen.dart';
import 'package:deskilo/features/workspace/providers/business_kind_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/setup_answer_plans.dart';

/// The switch of the question [id].
Finder _question(String id) => find.byKey(ValueKey('setup-question-$id'));

/// A business an assistant set up: its levels are stored, and nobody has answered a question.
class _LevelsWithoutAnswers extends FakeLocalSetupRepository {
  @override
  Future<SetupJourney?> setupJourney(String workspaceId) async =>
      SetupJourney.fromJson(const {'answers': <String, Object?>{}, 'levels': <String, Object?>{}, 'version': 1});
}

/// Taps [target] where it stands on the page and lets a fold or a notice take its time.
Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

/// Opens the page at [width] for a business of [kind] (null: it never said one) that has the [stored] features, and
/// unfolds its groups.
Future<void> _open(
  WidgetTester tester,
  double width, {
  required KnownBusinessKind? kind,
  required Set<WorkspaceFeature> stored,
  FakeLocalSetupRepository? setup,
}) async {
  final repo = FakeWorkspaceRepository.withWorkspace(
    featureFlags: {for (final f in WorkspaceFeature.values) f.name: stored.contains(f)},
  );
  await pumpApp(
    tester,
    const SetupLevelsScreen(),
    size: Size(width, 900),
    overrides: [
      ...standardTestOverrides(workspace: repo, localSetup: setup),
      saidBusinessKindsProvider.overrideWith((ref) async => kind == null ? null : {kind}),
    ],
  );
  await tester.pumpAndSettle();
  for (final area in [SetupQuestionArea.money, SetupQuestionArea.operations]) {
    await _tap(tester, find.byKey(ValueKey('setup-questions-${area.name}')));
  }
}

void main() {
  for (final width in const [390.0, 1440.0]) {
    group('at ${width.toInt()} px', () {
      testWidgets('a studio an assistant set up is asked with the usual answers of its kind, marked as proposals', (
        tester,
      ) async {
        await _open(
          tester,
          width,
          kind: KnownBusinessKind.studio,
          stored: newBusinessOf(KnownBusinessKind.studio),
          setup: _LevelsWithoutAnswers(),
        );
        expect(tester.widget<SwitchListTile>(_question('vat_registered')).value, isTrue);
        expect(find.text('Suggested by your kind of business: confirm or change it.'), findsWidgets);
        expect(find.text('Answered before answers said where they came from: confirm or change it.'), findsNothing);
      });

      testWidgets('a shop sees the counter and the stock, and nothing of places, members or a door tablet', (
        tester,
      ) async {
        await _open(tester, width, kind: KnownBusinessKind.shop, stored: newBusinessOf(KnownBusinessKind.shop));
        for (final id in ['sells_at_counter', 'keeps_stock', 'takes_orders', 'issue_invoices']) {
          expect(_question(id), findsOneWidget, reason: id);
        }
        for (final id in [
          'books_places',
          'several_rooms_or_sites',
          'approve_bookings',
          'members_owe_money',
          'door_tablet',
          'association',
        ]) {
          expect(_question(id), findsNothing, reason: id);
        }
        expect(find.text('You keep goods in stock'), findsOneWidget);
        expect(find.textContaining(RegExp(r'^[a-z]+(_[a-z]+)+$')), findsNothing, reason: 'no id stands on the page');
        expect(tester.takeException(), isNull);
      });

      testWidgets('a studio that gives no classes and books no places is not asked about approvals', (tester) async {
        await _open(tester, width, kind: KnownBusinessKind.studio, stored: newBusinessOf(KnownBusinessKind.studio));
        expect(_question('approve_bookings'), findsOneWidget);
        for (final id in ['gives_sessions', 'books_places']) {
          if (tester.widget<SwitchListTile>(_question(id)).value) await _tap(tester, _question(id));
        }
        expect(_question('approve_bookings'), findsNothing);
        expect(_question('gives_sessions'), findsOneWidget, reason: 'the question itself stays, to be answered again');
        await _tap(tester, _question('gives_sessions'));
        expect(_question('approve_bookings'), findsOneWidget);
      });

      testWidgets('a business that never said its kind sees every question', (tester) async {
        await _open(tester, width, kind: null, stored: newBusinessOf(KnownBusinessKind.coworking));
        for (final id in setupQuestions) {
          expect(_question(id), findsOneWidget, reason: id);
        }
      });

      testWidgets('an answer left open is counted, and applying waits for it', (tester) async {
        await _open(tester, width, kind: KnownBusinessKind.shop, stored: newBusinessOf(KnownBusinessKind.shop));
        await _tap(tester, find.byKey(const ValueKey('setup-question-keeps_stock-unknown')));
        expect(find.byKey(const ValueKey('setup-question-keeps_stock-note')), findsOneWidget);
        await _tap(tester, find.byKey(const ValueKey('form-error-summary-go')));
        expect(Focus.of(tester.element(find.text('You keep goods in stock').last)).hasFocus, isTrue);
        final apply = tester.widget<FilledButton>(find.byKey(const ValueKey('setup-levels-apply')));
        expect(apply.onPressed, isNull);
        await _tap(tester, find.byKey(const ValueKey('setup-question-keeps_stock-unknown')));
        expect(find.byKey(const ValueKey('form-error-summary-go')), findsNothing);
      });

      testWidgets('a yes to the door tablet says what it needs first, as the advanced choices do', (tester) async {
        // places can be booked, but the rest of the simplest level is off: the tablet has nothing to stand on
        await _open(tester, width, kind: KnownBusinessKind.coworking, stored: const {WorkspaceFeature.placeBooking});
        final line = find.byKey(const ValueKey('setup-question-door_tablet-needs'));
        expect(line, findsNothing);
        await _tap(tester, _question('door_tablet'));
        final said = tester.widget<Text>(line).data!;
        expect(said, 'It needs first: Bookings, Shared places');
        await _tap(tester, find.byKey(const ValueKey('setup-choices-advanced')));
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('setup-addition-door_tablet')),
            matching: find.textContaining(said),
          ),
          findsOneWidget,
        );
        await _tap(tester, _question('door_tablet'));
        expect(line, findsNothing, reason: 'a no needs nothing');
      });
    });
  }
}
