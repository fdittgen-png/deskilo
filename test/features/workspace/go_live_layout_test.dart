// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the check page says about going live fits a phone and a desk in five languages, with text twice as large: the
// sample data to clear first (the longest state), the four reasons why a person finds no way, the button with a milestone
// in its words, and on the real side the deployment that is switched off. Every way it offers can be reached and pressed.
// Both questions say all they have to say in their window.
import 'package:deskilo/app/demo_workspace_clock.dart';
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/features/workspace/domain/sample_data.dart';
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/domain/workspace_clock.dart';
import 'package:deskilo/features/workspace/presentation/screens/setup_launch_screen.dart';
import 'package:deskilo/features/workspace/providers/sample_data_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/launch_page.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The goal is not reached yet, taking bookings is.
final _bookingsOnly = SetupStatus.fromJson({
  'steps': [
    {
      'step': 'places',
      'milestone': 'bookable',
      'required': true,
      'state': 'ready',
      'route': '/editor',
    },
    {
      'step': 'invoicing',
      'milestone': 'invoice',
      'required': true,
      'state': 'needs_configuration',
      'route': '/money',
    },
  ],
  'milestones': [
    {
      'milestone': 'bookable',
      'applies': true,
      'required': 1,
      'ready': 1,
      'reached': true,
    },
    {
      'milestone': 'invoice',
      'applies': true,
      'required': 1,
      'ready': 0,
      'reached': false,
    },
  ],
});

/// A business that had a chosen date and is back on the real one.
Future<WorkspaceClockRepository> _hadAChosenDate() async {
  final clocks = DemoWorkspaceClockRepository(now: () => kTestNow);
  final tomorrow = kTestNow.add(const Duration(days: 1));
  await clocks.choose('ws-1', tomorrow, revision: 0);
  await clocks.reset('ws-1', revision: 1);
  return clocks;
}

/// A test business and its real side, where Deployment is off. The person owns the test side.
FakeWorkspaceRepository _pair({
  bool ownsTheRealSide = true,
  bool onTheRealSide = false,
}) {
  final server = oneTestBusiness();
  final test = server.workspaces[0].copyWith(pairId: 'pair-1');
  final real = test.copyWith(
    id: 'ws-real',
    environment: 'prod',
    featureFlags: {'deployments': false},
  );
  final there = server.myMember.copyWith(
    id: 'm-real',
    workspaceId: real.id,
    isOwner: ownsTheRealSide,
  );
  if (onTheRealSide) {
    server.extraMyMemberships.add(server.myMember);
    server.myMember = there;
  } else {
    server.extraMyMemberships.add(there);
  }
  server.workspaces
    ..clear()
    ..addAll(onTheRealSide ? [real, test] : [test, real]);
  server.serverDefaultWorkspaceId = server.workspaces.first.id;
  return server;
}

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    final l10n = lookupAppLocalizations(locale);
    for (final size in const [Size(390, 844), Size(1280, 900)]) {
      Future<void> show(
        WidgetTester tester,
        FakeWorkspaceRepository workspaces, {
        SetupStatus? status,
        SampleDataBatch? batch,
        WorkspaceClockRepository? clocks,
      }) => pumpApp(
        tester,
        const SetupLaunchScreen(),
        overrides: [
          ...standardTestOverrides(
            workspace: workspaces,
            localSetup: FakeLocalSetupRepository(
              status: status ?? everythingReady,
            ),
            workspaceClocks: clocks,
          ),
          sampleDataRepositoryProvider.overrideWithValue(
            SampleDataOnServer(batch: batch),
          ),
        ],
        locale: locale,
        size: size,
        textScale: 2,
      );

      /// Brings [what] onto the page and checks that it stands inside its width.
      Future<void> fits(WidgetTester tester, Finder what) async {
        await tester.pumpAndSettle();
        final page = find
            .descendant(
              of: find.byKey(const ValueKey('setup-launch-list')),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(what, 120, scrollable: page);
        await tester.pumpAndSettle();
        final box = tester.getRect(what);
        expect(box.left, greaterThanOrEqualTo(0));
        expect(box.right, lessThanOrEqualTo(size.width));
        expect(tester.takeException(), isNull);
      }

      testWidgets(
        '$locale at ${size.width.toInt()}: every sentence and button fits',
        (tester) async {
          await show(
            tester,
            oneTestBusiness(),
            batch: const SampleDataBatch(
              id: 'b',
              counts: {
                'members': 12,
                'reservations': 120,
                'ledger_entries': 24,
              },
            ),
          );
          await fits(tester, find.text(l10n.refusalSampleData));
          final clear = find.byKey(const ValueKey('sample-data-clear'));
          await fits(tester, clear);
          await tester.tap(clear);
          final sure = find.byKey(const ValueKey('sample-data-clear-confirm'));
          await fits(tester, find.text(l10n.sampleDataClearAsk(12, 120, 24)));
          await fits(tester, sure);
          await tester.tap(sure);
          await fits(
            tester,
            find.byKey(const ValueKey('setup-launch-go-live')),
          );

          await tester.pumpWidget(const SizedBox.shrink());
          final notOwner = oneTestBusiness();
          notOwner.myMember = notOwner.myMember.copyWith(isOwner: false);
          await show(tester, notOwner);
          await fits(tester, find.text(l10n.setupLaunchOwnerOnly));

          await tester.pumpWidget(const SizedBox.shrink());
          final half = oneTestBusiness();
          half.workspaces[0] = half.workspaces[0].copyWith(pairId: 'pair-1');
          await show(tester, half);
          await fits(tester, find.text(l10n.setupLaunchRealSideNotOpen));

          await tester.pumpWidget(const SizedBox.shrink());
          await show(tester, oneTestBusiness(), clocks: await _hadAChosenDate());
          await fits(tester, find.text(l10n.refusalClockStaysTest));

          await tester.pumpWidget(const SizedBox.shrink());
          await show(tester, _pair(ownsTheRealSide: false));
          await fits(tester, find.text(l10n.deploymentNeedsProdPermission));

          await tester.pumpWidget(const SizedBox.shrink());
          await show(tester, oneTestBusiness(), status: _bookingsOnly);
          await fits(
            tester,
            find.byKey(const ValueKey('setup-launch-open-lower')),
          );
        },
      );

      testWidgets(
        '$locale at ${size.width.toInt()}: both questions are said whole',
        (tester) async {
          /// Opens the question behind "Go live" and checks that it is said whole and can be answered.
          Future<void> asks(String question, String yes) async {
            final goLive = find.byKey(const ValueKey('setup-launch-go-live'));
            await fits(tester, goLive);
            await tester.tap(goLive);
            await tester.pumpAndSettle();
            final said = tester.renderObject<RenderParagraph>(
              find.descendant(
                of: find.text(question),
                matching: find.byType(RichText),
              ),
            );
            expect(said.didExceedMaxLines, isFalse);
            expect(find.byKey(ValueKey(yes)).hitTestable(), findsOneWidget);
            expect(tester.takeException(), isNull);
          }

          await show(tester, oneTestBusiness());
          await asks(
            l10n.environmentProdConfirmBody,
            'workspace-environment-confirm-yes',
          );

          await tester.pumpWidget(const SizedBox.shrink());
          await show(tester, _pair());
          await asks(l10n.setupLaunchGoLiveBody, 'setup-launch-confirm-yes');
        },
      );

      testWidgets(
        '$locale at ${size.width.toInt()}: the deployment of the real side and its switch fit',
        (tester) async {
          await show(tester, _pair(onTheRealSide: true));
          await fits(
            tester,
            find.byKey(const ValueKey('setup-launch-deployment')),
          );
          final switchOn = find.byKey(
            const ValueKey('feature-needed-switch-on-deployments'),
          );
          await fits(tester, switchOn);
          expect(switchOn.hitTestable(), findsOneWidget);
        },
      );
    }
  }
}
