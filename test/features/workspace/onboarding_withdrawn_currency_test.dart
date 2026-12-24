// SPDX-License-Identifier: AGPL-3.0-or-later
// #5287: the server refuses a currency already withdrawn on the new workspace's day (DKR04, 1218). The form says so in
// the person's language, keeps every value typed, is not left waiting on an unconfirmed creation, and a second try with
// the same request is sent.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/ui/wizard_navigation.dart';
import 'package:deskilo/features/workspace/application/creation_intent.dart';
import 'package:deskilo/features/workspace/domain/business_start.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/presentation/screens/onboarding_screen.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';

const _withdrawn = PostgrestException(
  message: 'the currency BGN was withdrawn on 2026-01-01',
  code: DkCode.dkr04,
  details: '{"currency": "BGN", "withdrawn_on": "2026-01-01"}',
);

class _RefusingCreation extends FakeWorkspaceRepository {
  bool refuse = true;
  final sent =
      <({String? requestId, String name, String currency, String timezone})>[];

  @override
  Future<String> createWorkspace({
    required String name,
    required String countryCode,
    required String currencyCode,
    required String timezone,
    WorkspaceEnvironment environment = WorkspaceEnvironment.development,
    bool withTwin = true,
    String? requestId,
    String? templateId,
    BusinessStart? start,
  }) async {
    sent.add((
      requestId: requestId,
      name: name,
      currency: currencyCode,
      timezone: timezone,
    ));
    if (refuse) throw _withdrawn;
    return super.createWorkspace(
      name: name,
      countryCode: countryCode,
      currencyCode: currencyCode,
      timezone: timezone,
      environment: environment,
      withTwin: withTwin,
      requestId: requestId,
      templateId: templateId,
      start: start,
    );
  }
}

void main() {
  test('DKR04 is read as a withdrawn currency, whatever its sentence', () {
    expect(isCurrencyWithdrawnRefusal(_withdrawn), isTrue);
    expect(
      isCurrencyWithdrawnRefusal(
        const PostgrestException(
          message: 'the currency BGN was withdrawn',
          code: DkCode.dkr01,
        ),
      ),
      isFalse,
    );
    expect(isTemplateRefusal(_withdrawn), isFalse);
  });

  testWidgets(
    'a withdrawn currency is refused on the form, which keeps what was typed',
    (tester) async {
      final repo = _RefusingCreation();
      final navigation = WizardNavigationController();
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            onExit: (_, _) => navigation.requestExit(),
            builder: (_, _) => OnboardingScreen(navigation: navigation),
          ),
          GoRoute(path: '/setup', builder: (_, _) => const SizedBox()),
          GoRoute(path: '/reserve', builder: (_, _) => const SizedBox()),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: standardTestOverrides(workspace: repo),
          child: MaterialApp.router(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
          ),
        ),
      );
      await tester.pump();
      final l10n = lookupAppLocalizations(const Locale('en'));
      await tester.enterText(
        find.byKey(const ValueKey('onboarding-name')),
        'Lev house',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('onboarding-use-suggested')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final create = find.byKey(const ValueKey('onboarding-create'));
      await tester.tap(create);
      await tester.pump();
      await tester.pump();

      expect(repo.sent, hasLength(1));
      final first = repo.sent.single;
      final banner = find.byKey(const ValueKey('onboarding-error'));
      expect(banner, findsOneWidget);
      expect(
        find.descendant(
          of: banner,
          matching: find.text(l10n.refusalCurrencyWithdrawn),
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('could not be confirmed'),
        findsNothing,
        reason: 'nothing was created: the creation is refused, not uncertain',
      );
      expect(
        find.text('Lev house'),
        findsWidgets,
        reason: 'the typed name stays',
      );
      expect(find.byKey(const ValueKey('onboarding-confirm')), findsOneWidget);

      // The person picks another currency; meanwhile the values sent the first time are the ones typed, and a second
      // try carries the same request and the same values: nothing was reset.
      repo.refuse = false;
      await tester.ensureVisible(create);
      await tester.tap(create);
      await tester.pump();
      await tester.pump();
      expect(repo.sent, hasLength(2));
      final second = repo.sent.last;
      expect(second.requestId, first.requestId);
      expect(
        (second.name, second.currency, second.timezone),
        (first.name, first.currency, first.timezone),
      );
      expect(second.name, 'Lev house');
      expect(repo.workspaces.single.name, 'Lev house');
      expect(tester.takeException(), isNull);
    },
  );
}
