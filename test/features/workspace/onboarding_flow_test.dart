// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Onboarding: create or join leads into the shell, an invalid code stays
// put, a member with a workspace never sees it.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/shell/shell_bottom_bar.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/workspace/domain/template_outline.dart';
import 'package:deskilo/features/workspace/domain/template_preview.dart';
import 'package:deskilo/features/workspace/presentation/screens/setup_guide_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/onboarding_flow.dart';
import '../../helpers/which_me.dart';


/// #1652 — the review, then the explicit Join.
Future<void> reviewAndJoin(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('invitation-review-button')));
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('invitation-review')), findsOneWidget);
  await tester.ensureVisible(find.byKey(const ValueKey('invitation-join')));
  await tester.tap(find.byKey(const ValueKey('invitation-join')));
  await tester.pumpAndSettle();
}

/// #1303 S2 — the name step's shortcut to the confirm step.
Future<void> useSuggested(WidgetTester tester) async {
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('onboarding-use-suggested')));
  await tester.pumpAndSettle();
  await goToConfirm(tester);
}

void main() {
  testWidgets('signed-in user without workspace opens onboarding from Me',
      (tester) async {
    await pumpWithoutWorkspace(tester);

    expect(find.text('Welcome to DesKilo'), findsOneWidget);
    expect(find.byType(ShellBottomBar), findsNothing);
  });

  testWidgets('creating a workspace leads into the shell', (tester) async {
    final repo = await pumpWithoutWorkspace(tester);

    await tester.enterText(
      find.byType(TextFormField).first,
      'Kraftwerk Coworking',
    );

    await useSuggested(tester);
    // #987 — the pair checkbox pushed the button below the fold.
    await tester.ensureVisible(find.text('Create workspace'));
    await tester.tap(find.text('Create workspace'));
    await tester.pumpAndSettle();

    expect(repo.workspaces, hasLength(1));
    expect(repo.workspaces.single.name, 'Kraftwerk Coworking');
    expect(repo.workspaces.single.countryCode, 'DE');
    expect(repo.workspaces.single.currencyCode, 'EUR');
    // #2869 — the setup guide opens over the shell; back returns to it.
    expect(find.byType(SetupGuideScreen), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ShellBottomBar), findsOneWidget);
  });

  testWidgets('#1303 — a retry after a failed creation sends the SAME '
      'request id, so the server can answer with one workspace', (tester) async {
    final repo = await pumpWithoutWorkspace(tester)
      ..createFailure = Exception('the response was lost');

    await tester.enterText(find.byType(TextFormField).first, 'Kraftwerk');

    await useSuggested(tester);
    await tester.ensureVisible(find.text('Create workspace'));
    await tester.tap(find.text('Create workspace'));
    await tester.pumpAndSettle();
    expect(repo.workspaces, isEmpty, reason: 'the first attempt failed');
    // The error snack sits over the button; let it leave.
    ScaffoldMessenger.of(tester.element(find.text('Create workspace')))
        .hideCurrentSnackBar();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Create workspace'));
    await tester.tap(find.text('Create workspace'));
    await tester.pumpAndSettle();

    expect(repo.createRequests, hasLength(2));
    final ids = {for (final r in repo.createRequests) r.requestId};
    expect(ids, hasLength(1), reason: 'one creation, one id, however often asked');
    expect(ids.single, matches(RegExp(r'^[0-9a-f-]{36}$')));
    expect(repo.workspaces, hasLength(1));
  });

  testWidgets('#1303 — the template travels WITH the creation request, not '
      'as a second call that can fail on its own', (tester) async {
    final repo = await pumpWithoutWorkspace(tester);
    await tester.enterText(find.byType(TextFormField).first, 'Kraftwerk');
    await confirmWithTinyPlan(tester);
    await tester.ensureVisible(find.text('Create workspace'));
    await tester.tap(find.text('Create workspace'));
    await tester.pumpAndSettle();

    expect(repo.createRequests.single.requestId, isNotNull);
    expect(repo.createRequests.single.templateId, 'tpl-tiny',
        reason: 'the plan the person chose rides the creation');
    expect(repo.appliedTemplates, isEmpty,
        reason: 'no separate apply call after the workspace exists');
  });

  testWidgets('#1303 — the form starts in the device\'s country, with its '
      'currency and time zone, not in Germany', (tester) async {
    final repo = FakeWorkspaceRepository();
    await tester.pumpWidget(ProviderScope(
      overrides: [...standardTestOverrides(
          workspace: repo, deviceLocale: const Locale('fr', 'FR')), newMe(), kindsOfServer],
      child: const DeskiloApp(),
    ));
    await tester.pumpAndSettle();
    await tapWayToAPlace(tester, 'create');
    await tester.enterText(find.byType(TextFormField).first, 'Pézenas');
    await useSuggested(tester);
    await tester.ensureVisible(find.text('Create workspace'));
    await tester.tap(find.text('Create workspace'));
    await tester.pumpAndSettle();

    final created = repo.workspaces.single;
    expect(created.countryCode, 'FR');
    expect(created.currencyCode, 'EUR');
    expect(created.timezone, 'Europe/Paris');
  });

  testWidgets('joining with a valid invite code leads into the shell',
      (tester) async {
    await pumpWithoutWorkspace(tester);

    await tester.tap(find.text('Join a workspace'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'GOODCODE22');
    await reviewAndJoin(tester);

    expect(find.byType(ShellBottomBar), findsOneWidget);
  });

  testWidgets(
      'pasting the WHOLE invitation message joins too — the ID is '
      'extracted automatically (0049 smart paste)', (tester) async {
    await pumpWithoutWorkspace(tester);

    await tester.tap(find.text('Join a workspace'));
    await tester.pumpAndSettle();
    const message = 'Hi! You are invited to join "Pezenas" on DesKilo.\n'
        '3. Choose "Join a workspace" and enter the workspace ID:\n'
        'GOODCODE22\n'
        '(or scan the invite QR — deskilo://join?role=user&code=GOODCODE22)\n'
        'See you soon!';
    await tester.enterText(find.byType(TextFormField).first, message);
    await reviewAndJoin(tester);

    expect(find.byType(ShellBottomBar), findsOneWidget);
  });

  testWidgets('an unknown code is named as such, joins nothing and stays',
      (tester) async {
    final repo = await pumpWithoutWorkspace(tester);

    await tester.tap(find.text('Join a workspace'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'BADCODE99');
    await tester.tap(find.byKey(const ValueKey('invitation-review-button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('invitation-invalid')), findsOneWidget);
    expect(find.byKey(const ValueKey('invitation-join')), findsNothing);
    expect(repo.joinByInvitationCalls, 0);
    expect(find.byType(ShellBottomBar), findsNothing);
  });

  testWidgets('member with a workspace never sees onboarding',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...standardTestOverrides(), newMe(), kindsOfServer],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ShellBottomBar), findsOneWidget);
    expect(find.text('Welcome to DesKilo'), findsNothing);
  });

  // ── QR join (#572) ─────────────────────────────────────────────────

  testWidgets(
      'the scan screen SURVIVES the no-workspace redirect: scanning an '
      'invite URL joins and lands in the shell', (tester) async {
    // The regression: /scan-join was evicted back to onboarding by the
    // "no workspace → onboarding" redirect — its only audience is
    // exactly the user with zero workspaces.
    final repo = FakeWorkspaceRepository();
    final scanner = FakeQrScanner();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...standardTestOverrides(workspace: repo, qrScan: scanner), newMe(), kindsOfServer],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tapWayToAPlace(tester, 'join');
    await tester.tap(find.text('Scan QR code'));
    await tester.pumpAndSettle();

    // The camera screen is REACHED, not bounced back to the join form.
    expect(find.byKey(const ValueKey('scan-join-camera')), findsOneWidget);

    scanner.emit('deskilo://join?role=user&code=GOODCODE22');
    await tester.pumpAndSettle();

    // #1652 — a scan fills the field and shows the review; only the
    // explicit Join joins.
    expect(find.byKey(const ValueKey('invitation-review')), findsOneWidget);
    expect(repo.joinByInvitationCalls, 0);
    expect(repo.workspaces, isEmpty);
    await tester.tap(find.byKey(const ValueKey('invitation-join')));
    await tester.pumpAndSettle();

    expect(find.byType(ShellBottomBar), findsOneWidget);
  });

  testWidgets('an unrelated QR is ignored and the scanner stays open',
      (tester) async {
    final scanner = FakeQrScanner();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...standardTestOverrides(
          workspace: FakeWorkspaceRepository(),
          qrScan: scanner,
        ), newMe(), kindsOfServer],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tapWayToAPlace(tester, 'join');
    await tester.tap(find.text('Scan QR code'));
    await tester.pumpAndSettle();

    scanner.emit('https://example.com/not-an-invite');
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('scan-join-camera')), findsOneWidget);
    expect(find.byType(ShellBottomBar), findsNothing);
  });

  group('#1303 S2 — creating is staged, and nothing typed is lost', () {
    testWidgets('a step that is not filled in does not advance',
        (tester) async {
      await pumpWithoutWorkspace(tester);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Required'), findsOneWidget);
      expect(find.byKey(const ValueKey('onboarding-name')), findsOneWidget);
    });

    testWidgets('Back keeps the name and the chosen country; confirm shows '
        'what will be created', (tester) async {
      final repo = await pumpWithoutWorkspace(tester);
      await tester.enterText(find.byType(TextFormField).first, 'Kraftwerk');
      await tester.pump();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('onboarding-currency')), 'CHF');
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Kraftwerk'), findsOneWidget);

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('onboarding-currency')),
          matching: find.text('CHF'),
        ),
        findsOneWidget,
        reason: 'the where step kept it',
      );
      await goToConfirm(tester);

      expect(find.byKey(const ValueKey('onboarding-confirm')), findsOneWidget);
      expect(find.text('Kraftwerk'), findsOneWidget);
      expect(find.textContaining('CHF'), findsOneWidget);
      expect(find.byKey(const ValueKey('onboarding-confirm-template')), findsNothing);

      await tester.tap(find.text('Create workspace'));
      await tester.pumpAndSettle();
      expect(repo.workspaces.single.currencyCode, 'CHF');
    });

    testWidgets('#1636 — a creation the server refused FOR ITS TEMPLATE '
        'offers to create without one', (tester) async {
      final repo = await pumpWithoutWorkspace(tester)
        ..createFailure =
            const PostgrestException(message: 'not supported: this server has no entity forms', code: PgCode.raiseException);
      await tester.enterText(find.byType(TextFormField).first, 'Kraftwerk');
      await confirmWithTinyPlan(tester);
      await tester.tap(find.text('Create workspace'));
      await tester.pumpAndSettle();
      expect(repo.workspaces, isEmpty);

      repo.createFailure = null;
      ScaffoldMessenger.of(tester.element(find.text('Create workspace')))
          .hideCurrentSnackBar();
      await tester.pumpAndSettle();
      final without =
          find.byKey(const ValueKey('onboarding-create-without-template'));
      await tester.ensureVisible(without);
      await tester.tap(without);
      await tester.pumpAndSettle();

      expect(repo.workspaces, hasLength(1));
      expect(repo.createRequests.last.templateId, isNull);
    });
  });

  group('#1303 S3 — the confirm step says what the template sets up', () {
    String tinyId(FakeWorkspaceRepository repo) =>
        repo.templates.firstWhere((t) => t.key == 'tiny').id;

    testWidgets('the groups the server outlines are named before Create',
        (tester) async {
      final repo = await pumpWithoutWorkspace(tester);
      repo.templateOutlines[tinyId(repo)] = const TemplateOutline(
        compatibility: TemplateCompatibility.supported,
        groups: [TemplateGroup.space, TemplateGroup.hoursBooking],
      );
      await tester.enterText(find.byType(TextFormField).first, 'Kraftwerk');
      await confirmWithTinyPlan(tester);

      expect(find.text('Sets up: Space & plan, Hours & booking'),
          findsOneWidget);
      expect(find.byKey(const ValueKey('onboarding-template-refused')),
          findsNothing);
    });

    testWidgets('a template this server refuses holds Create back and '
        'offers to create without it', (tester) async {
      final repo = await pumpWithoutWorkspace(tester);
      repo.templateOutlines[tinyId(repo)] = const TemplateOutline(
        compatibility: TemplateCompatibility.notSupported,
        reason: 'this server has no entity forms',
        groups: [],
      );
      await tester.enterText(find.byType(TextFormField).first, 'Kraftwerk');
      await confirmWithTinyPlan(tester);

      expect(find.byKey(const ValueKey('onboarding-template-refused')),
          findsOneWidget);
      expect(find.textContaining('this server has no entity forms'),
          findsOneWidget);
      expect(
          tester
              .widget<ButtonStyleButton>(find.descendant(
                  of: find.byKey(const ValueKey('onboarding-create')),
                  matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
                  matchRoot: true))
              .onPressed,
          isNull,
          reason: 'Create is held back');

      final without =
          find.byKey(const ValueKey('onboarding-create-without-template'));
      await tester.ensureVisible(without);
      await tester.tap(without);
      await tester.pumpAndSettle();
      expect(repo.workspaces, hasLength(1));
      expect(repo.createRequests.last.templateId, isNull);
    });

    testWidgets('going back to the empty plan shows no outline', (tester) async {
      final repo = await pumpWithoutWorkspace(tester);
      await tester.enterText(find.byType(TextFormField).first, 'Kraftwerk');
      await tester.pump();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await pressKey(tester, 'business-kind-coworking');
      await pressKey(tester, 'wizard-next');
      await pressKey(tester, 'wizard-next');
      for (final plan in ['template-tiny', 'template-empty']) {
        await tester.ensureVisible(find.byKey(ValueKey(plan)));
        await tester.tap(find.byKey(ValueKey(plan)));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('onboarding-confirm-groups')),
          findsNothing);
      await tester.tap(find.text('Create workspace'));
      await tester.pumpAndSettle();
      expect(repo.createRequests.last.templateId, isNull);
    });
  });

  testWidgets('a freelancer never sees a floor plan', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = await pumpWithoutWorkspace(tester, deviceLocale: const Locale('fr', 'FR'));
    await tester.enterText(find.byKey(const ValueKey('onboarding-name')), 'Atelier');

    final passed = await goToConfirm(tester, kind: 'freelancer');

    expect(passed, ['name', 'where', 'kind', 'work', 'confirm']);
    await pressKey(tester, 'onboarding-create');
    final start = repo.businessStarts[repo.workspaces.single.id]!;
    expect(start.kind.kind, 'freelancer');
    expect(start.flags['placeBooking'], isNot(true));
    expect(repo.createRequests.single.templateId, isNull);
  });
}
