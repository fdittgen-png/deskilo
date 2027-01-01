// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A refusal because a function is switched off names the function; who may change functions gets the way to it, everybody
// else reads whom to ask. What is said belongs to the page it was asked on: it waits there and is on no other page.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/core/trace/guarded.dart';
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/feature_names.dart';
import 'package:deskilo/features/workspace/presentation/screens/features_screen.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';

PostgrestException _off([String? details]) =>
    PostgrestException(message: 'this function is off in this business', code: DkCode.dkg01, details: details);

/// The app in a business without messages between members, seen by its owner or by a plain member, who writes one.
Future<void> _writeWhileOff(WidgetTester tester, {required bool owner}) async {
  final space = FakeWorkspaceRepository.withWorkspace(featureFlags: const {'memberNotifications': false});
  if (!owner) space.myMember = space.myMember.copyWith(isOwner: false, isAdmin: false, status: MemberStatus.active);
  await tester.pumpWidget(
    ProviderScope(overrides: standardTestOverrides(workspace: space), child: const DeskiloApp()),
  );
  await tester.pumpAndSettle();
  final context = tester.element(find.byType(Scaffold).first);
  unawaited(runGuarded(
    context,
    domain: 'workspace',
    message: 'send failed',
    errorText: context.l10n.workspaceGenericError,
    action: () => space.sendMemberNote('ws-1', toMemberId: 'member-2', body: 'Hello'),
  ));
  await tester.pumpAndSettle();
}

void main() {
  final AppLocalizations en = AppLocalizationsEn();

  test('the function is named, in the language of the reader', () {
    final refusal = _off('{"feature": "nfcBadges"}');
    expect(knownRefusalText(en, refusal), '${featureName(en, WorkspaceFeature.nfcBadges)} is switched off in this business.');
    final de = AppLocalizationsDe();
    expect(knownRefusalText(de, refusal),
        'Die Funktion „${featureName(de, WorkspaceFeature.nfcBadges)}“ ist in diesem Unternehmen ausgeschaltet.');
  });

  test('without a function it says what it said, and nothing wrong for one it does not know', () {
    for (final details in [null, '', 'not json', '{"reason": "x"}']) {
      expect(knownRefusalText(en, _off(details)), en.refusalStockOff, reason: '$details');
    }
    expect(knownRefusalText(en, _off('{"feature": "ofTomorrow"}')), isNull);
    expect(refusalLinkOf(en, _off('{"feature": "ofTomorrow"}')), isNull);
  });

  testWidgets('the owner switches it on from there', (tester) async {
    await _writeWhileOff(tester, owner: true);
    expect(find.text(en.refusalFunctionOff(featureName(en, WorkspaceFeature.memberNotifications))), findsOneWidget);
    await tester.tap(find.text(en.closedPageSwitchOn));
    await tester.pumpAndSettle();
    expect(find.byType(FeaturesScreen), findsOneWidget);
  });

  testWidgets('it waits on the page it was asked on and goes with it', (tester) async {
    await _writeWhileOff(tester, owner: true);
    final said = find.text(en.refusalFunctionOff(featureName(en, WorkspaceFeature.memberNotifications)));
    await tester.pump(const Duration(minutes: 1));
    expect(said, findsOneWidget);
    ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider).go('/members');
    await tester.pumpAndSettle();
    expect(said, findsNothing);
  });

  testWidgets('a member reads whom to ask, without a button that would refuse them', (tester) async {
    await _writeWhileOff(tester, owner: false);
    expect(find.text(en.refusalFunctionOffAskOwner(featureName(en, WorkspaceFeature.memberNotifications))), findsOneWidget);
    expect(find.text(en.closedPageSwitchOn), findsNothing);
  });
}
