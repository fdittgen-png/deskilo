// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A person let in while the app is open gets the settings of the business at once: before that the server gave them the
// platform's own values, and those must not stay until the app is started again.
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

/// The memberships as the server has them now.
var _mine = const <Member>[];

/// Counts how often the settings of a business are read.
class _Settings implements SettingsSource {
  int loads = 0;

  @override
  Future<SettingsSet> load(String? workspaceId) async {
    loads++;
    return SettingsSet.defaults(const []);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// This person's row in the business, let in or still waiting.
Member _row(MemberStatus status) =>
    Member(id: 'm-1', workspaceId: 'ws-1', userId: 'user-1', isAdmin: false, isOwner: false, status: status);

/// Opens the settings and the memberships as the app does, then changes the memberships from [before] to [after]; the
/// reads of the settings before and after the change.
Future<(int, int)> _change(List<Member> before, List<Member> after) async {
  _mine = before;
  final settings = _Settings();
  final container = ProviderContainer(
    overrides: [
      ...standardTestOverrides(),
      settingsSourceProvider.overrideWithValue(settings),
      myMembershipsProvider.overrideWith((ref) async => _mine),
    ],
  );
  addTearDown(container.dispose);
  final open = [
    container.listen(myMembershipsProvider, (_, _) {}),
    container.listen(settingsSetProvider('ws-1'), (_, _) {}),
  ];
  await container.read(authStateProvider.future);
  await container.read(myMembershipsProvider.future);
  await container.read(settingsSetProvider('ws-1').future);
  await pumpEventQueue();
  final first = settings.loads;
  _mine = after;
  container.invalidate(myMembershipsProvider);
  await container.read(myMembershipsProvider.future);
  await pumpEventQueue();
  expect(open, hasLength(2));
  return (first, settings.loads);
}

void main() {
  test('let in while the app is open: the settings are read again', () async {
    final (before, after) = await _change([_row(MemberStatus.pending)], [_row(MemberStatus.active)]);
    expect(after, before + 1);
  });

  test('a row that appears as active counts as let in', () async {
    final (before, after) = await _change(const [], [_row(MemberStatus.active)]);
    expect(after, before + 1);
  });

  test('memberships read again without a change of standing read no settings', () async {
    final (before, after) = await _change([_row(MemberStatus.active)], [_row(MemberStatus.active)]);
    expect(after, before);
  });
}
