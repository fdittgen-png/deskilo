// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business that was just made stands under "My places" at once, also when live updates are away.
import 'package:deskilo/core/cache/read_retry.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/me/domain/personal_workspace_refs.dart';
import 'package:deskilo/features/me/providers/me_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

Workspace _business(String id, {String? name}) => Workspace(
  id: id,
  name: name ?? id,
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'GOODCODE22',
);

/// Counts how often the places of the account were read.
class _Places extends FakeMeRepository {
  int reads = 0;

  @override
  Future<PersonalWorkspaceRefs> myWorkspaceRefs() async {
    reads++;
    return PersonalWorkspaceRefs.none;
  }
}

void main() {
  test('the places are read again when a business is made or left, and not for a new name', () async {
    var mine = [_business('a')];
    final places = _Places();
    final c = ProviderContainer(
      retry: readRetry,
      overrides: [
        authStateProvider.overrideWith((ref) => Stream.value('user-1')),
        myWorkspacesProvider.overrideWith((ref) async => mine),
        meRepositoryProvider.overrideWithValue(places),
      ],
    );
    addTearDown(c.dispose);
    addTearDown(c.listen(personalWorkspaceRefsProvider, (_, _) {}).close);
    Future<int> readsWith(List<Workspace> now) async {
      mine = now;
      c.invalidate(myWorkspacesProvider);
      await pumpEventQueue();
      return places.reads;
    }

    await pumpEventQueue();
    final first = places.reads;
    expect(await readsWith([_business('a', name: 'Renamed')]), first);
    expect(await readsWith([_business('a'), _business('b')]), first + 1);
    expect(await readsWith([_business('b')]), first + 2);
  });
}
