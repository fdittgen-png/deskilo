// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who is to be taken out of a WhatsApp group stands under What needs you for those who manage the groups, with the name the pages show,
// and goes with one tap.
import 'package:deskilo/app/attention_sources/people_attention_sources.dart';
import 'package:deskilo/features/members/domain/whatsapp_group.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/widgets/attention_lines.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/attention_sources.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/whatsapp_groups.dart';

const _leavers = [
  WhatsappLeaver(id: 'k1', memberId: 'm-ana', group: 'Team'),
  WhatsappLeaver(id: 'k2', memberId: 'm-ben', group: 'Yoga', place: 'Yoga Flow'),
];

/// Counts how often the list of the server was asked for.
class _Asked implements WhatsappGroupRepository {
  _Asked(this._groups);

  final WhatsappGroupRepository _groups;
  int times = 0;

  @override
  Future<List<WhatsappLeaver>> toTakeOut(String workspaceId) {
    times++;
    return _groups.toTakeOut(workspaceId);
  }

  @override
  Future<void> takenOut(String workspaceId, String leaverId) => _groups.takenOut(workspaceId, leaverId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  /// Shows the list of What needs you with this one source, for a person who holds [held].
  Future<_Asked> show(WidgetTester tester, Set<WorkspacePermission> held, {Locale locale = const Locale('en')}) async {
    final groups = _Asked(groupsFor('admin', leavers: _leavers));
    await pump(
      tester,
      Consumer(builder: (context, ref, _) => SizedBox(height: 700, child: AttentionSections(lines: ref.watch(attentionProvider).value ?? const []))),
      groups,
      locale: locale,
      more: [
        currentWorkspaceProvider.overrideWith((ref) async => const Workspace(id: 'w', name: 'House', inviteCode: 'x', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris')),
        attentionSourcesProvider.overrideWithValue([for (final source in peopleAttentionSources) if (source.id == 'whatsappLeavers') source]),
        enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.whatsappIntegration}),
        myPermissionsProvider.overrideWithValue(held),
        memberNamesProvider.overrideWith((ref) async => const {'m-ana': 'Ana', 'm-ben': 'Ben'}),
      ],
    );
    return groups;
  }

  testWidgets('each person is named with the group, and leaves the list with one tap', (tester) async {
    await show(tester, const {WorkspacePermission.workspaceSettings});
    expect(find.text('Take Ana out of the group Team'), findsOneWidget);
    expect(find.text('Ben has no place in Yoga Flow any more. Is Ben still to be in the group Yoga?'), findsOneWidget);
    expect(find.text('DesKilo does not know who is in the WhatsApp group.'), findsNWidgets(2));
    await tester.tap(find.byKey(const ValueKey('attention-leaver-done-k1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ana'), findsNothing);
    expect(find.textContaining('Ben'), findsOneWidget);
  });

  testWidgets('who does not manage the groups has no line, and the server is not asked', (tester) async {
    final groups = await show(tester, const {WorkspacePermission.manageMembers});
    expect(find.textContaining('Ana'), findsNothing);
    expect(groups.times, 0);
  });

  testWidgets('the lines fit a telephone in five languages with large text', (tester) async {
    addTearDown(tester.view.reset);
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(390, 900);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final language in const ['en', 'de', 'fr', 'es', 'it']) {
      await show(tester, const {WorkspacePermission.workspaceSettings}, locale: Locale(language));
      expect(find.byKey(const ValueKey('attention-leaver-k1')), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
