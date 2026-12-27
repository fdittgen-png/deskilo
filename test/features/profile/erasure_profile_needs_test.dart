// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Before somebody erases their data in one business, the question says whether their profile goes, and if not, what it stays for.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/profile_repository.dart';
import 'package:deskilo/features/profile/domain/rights_request.dart';
import 'package:deskilo/features/profile/providers/profile_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_visit.dart';
import '../../helpers/fake_calendar_repository.dart';
import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/which_me.dart';

final _en = AppLocalizationsEn();

/// The answer of `preview_my_erasure` for a profile that is kept for [needs], or goes when there are none.
ErasurePreview _answer(List<Map<String, Object?>> needs) => ErasurePreview.fromJson({
  'removed': [
    {'store': 'messages_sent', 'count': 2},
    {'store': 'profile', 'count': needs.isEmpty ? 1 : 0},
  ],
  'retained': [
    if (needs.isNotEmpty) {'store': 'profile', 'count': 1, 'kept_for': needs},
  ],
});

/// Opens the question about erasing in `Test Space`, which the server answers with [preview].
Future<FakeCalendarRepository> _ask(WidgetTester tester, ErasurePreview preview) async {
  final space = FakeWorkspaceRepository.withWorkspace()
    ..myMember = const Member(
      id: 'member-1', workspaceId: 'ws-1', userId: 'user-1', isAdmin: false, isOwner: false, status: MemberStatus.active,
    );
  final server = FakeCalendarRepository();
  tester.view
    ..physicalSize = const Size(800, 2400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          workspace: space,
          calendar: server,
          floorPlan: FakeFloorPlanRepository()..seedSmallPlan(),
          profile: FakeProfileRepository()..erasurePreview = preview,
        ),
        newMe(),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/me/account/privacy');
  await tester.pumpAndSettle();
  final row = find.byKey(const ValueKey('privacy-erase'));
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
  return server;
}

void main() {
  testWidgets('a profile that stays is under what is kept, with what needs it, and Cancel erases nothing', (tester) async {
    final server = await _ask(
      tester,
      _answer([
        {'why': 'member', 'business': 'House C'},
        {'why': 'paused', 'business': 'House B'},
        {'why': 'request'},
        {'why': 'invoices'},
        {'why': 'something_new'},
      ]),
    );
    for (final words in [
      _en.erasureProfileMember('House C'),
      _en.erasureProfilePaused('House B'),
      _en.erasureProfileRequest,
      _en.erasureProfileInvoices,
      _en.erasureProfileOther,
      _en.erasureProfileCleared,
    ]) {
      expect(find.text(words), findsOneWidget);
    }
    expect(find.textContaining(_en.erasureStoreProfile), findsOneWidget, reason: 'it is not among what is removed as well');
    await tester.tap(find.byKey(const ValueKey('privacy-erase-cancel')));
    await tester.pumpAndSettle();
    expect(server.erased, isFalse);
  });

  testWidgets('a profile nothing else needs is under what is removed, and the word erases', (tester) async {
    final server = await _ask(tester, _answer(const []));
    expect(find.textContaining(_en.erasureStoreProfile), findsOneWidget);
    expect(find.byKey(const ValueKey('erasure-profile-needs')), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('privacy-erase-phrase')), 'ERASE');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('privacy-erase-confirm')));
    await tester.pumpAndSettle();
    expect(server.erased, isTrue);
  });

  test('the Demo names the other businesses of its visitor, not the one that is left', () async {
    final look = await DemoVisit().startOver();
    addTearDown(look.dispose);
    final mine = await look.read(myWorkspacesProvider.future);
    final left = mine.first;
    final preview = await look.read(profileRepositoryProvider).previewMyErasure(left.id);
    final needs = [for (final store in [...preview.removed, ...preview.retained]) ...store.keptFor];
    expect([for (final need in needs) need.business], [for (final w in mine) if (w.id != left.id) w.name]);
  });
}
