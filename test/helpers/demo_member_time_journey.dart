// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The journey of a member's own time in the reference business, through the app's providers on a Demo scope for each person:
// shared by the scenario checklist.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/seed/demo_member_time_seed.dart';
import 'package:deskilo/features/projects/application/member_time_actions.dart';
import 'package:deskilo/features/projects/domain/member_time.dart';
import 'package:deskilo/features/projects/providers/member_time_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _ws = 'ws-1';

/// Bruno records two hours on the open house and they wait; Ada declines them and says why, he corrects them, and once she
/// accepts them they count.
Future<bool> memberTimeJourney() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fixture = DemoFixture.build()..becomePersona(DemoPersona.member);
  final c = ProviderContainer(overrides: demoOverrides(fixture));
  try {
    c
      ..listen(myPermissionsProvider, (_, _) {})
      ..listen(enabledFeaturesSyncProvider, (_, _) {})
      ..listen(myMemberProvider, (_, _) {})
      ..listen(memberTimeProvider(_ws), (_, _) {});
    await c.read(currentWorkspaceProvider.future);
    await c.read(myMemberProvider.future);
    await Future<void>.delayed(Duration.zero);
    final filing = MemberTimeFiling.fresh(), actions = c.read(memberTimeActionsProvider);

    final day = (await c.read(memberTimeProvider(_ws).future)).newestFirst.first.day;

    /// The time as Bruno reads it now.
    Future<MemberTime> read() async {
      c.invalidate(memberTimeProvider(_ws));
      return (await c.read(memberTimeProvider(_ws).future)).times.firstWhere((t) => t.id == filing.id);
    }

    /// Ada answers the request that waits, declining it with [words].
    Future<void> answer({String? words}) async {
      final request = fixture.events.events.last.id;
      fixture.becomePersona(DemoPersona.owner);
      words == null
          ? await fixture.events.respond(request, accept: true)
          : await fixture.events.decline(request, words);
      fixture.becomePersona(DemoPersona.member);
    }

    MemberTimeDraft draft(String label) => MemberTimeDraft(
      id: filing.id,
      project: demoOpenHouseId,
      day: day,
      minutes: 120,
      label: label,
    );
    await actions.save(_ws, draft('Chairs'), filing);
    final waits = await read();
    await answer(words: 'Which chairs?');
    final back = await read();
    await actions.save(_ws, draft('Chairs for the talk'), MemberTimeFiling.of(back));
    await answer();
    final counts = await read();
    return waits.state == MemberTimeState.awaiting &&
        back.state == MemberTimeState.returned &&
        back.reason == 'Which chairs?' &&
        counts.state == MemberTimeState.posted &&
        counts.label == 'Chairs for the talk';
  } finally {
    c.dispose();
  }
}
