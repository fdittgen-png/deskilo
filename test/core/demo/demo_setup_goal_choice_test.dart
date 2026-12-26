// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo answers the choice of the first goal as the server does: what there is to choose from, what the owner chose,
// what comes after it, and whether time can be recorded, from its own projects.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_space_quotes.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/workspace/domain/local_setup.dart';
import 'package:deskilo/features/workspace/domain/setup_first_goal.dart' show setupGoalSettingKey;
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/local_setup_providers.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_visit.dart';

/// A fresh visit to the Demo.
ProviderContainer _visit() {
  final container = ProviderContainer(overrides: demoOverrides(DemoFixture.build()));
  addTearDown(container.dispose);
  return container;
}

/// The Demo's setup guide of a fresh visit.
LocalSetupRepository _guide() => _visit().read(localSetupRepositoryProvider);

void main() {
  // the settings are read from the app's own assets
  TestWidgetsFlutterBinding.ensureInitialized();
  final home = DemoSpaceKey.home.id;

  test('the owner chooses the quote, which is sent already, and is offered what has not happened', () async {
    final guide = _guide();
    final before = await guide.setupStatus(home);
    expect(before.goalChoices.goals.first, SetupGoal.placeBooking);
    expect(before.goalChoices.goals, contains(SetupGoal.quote));
    expect(before.goalChoices.chosen, isFalse);
    await guide.chooseFirstGoal(home, SetupGoal.quote);
    final after = await guide.setupStatus(home);
    expect(after.firstGoal?.goal, SetupGoal.quote);
    expect(after.firstGoal?.reached, isTrue);
    expect(after.goalChoices.chosen, isTrue);
    expect(after.goalChoices.next, isNot(anyOf(SetupGoal.quote, SetupGoal.placeBooking)));
  });

  test('the guide knows without opening the quotes which business starts with one that was sent', () async {
    final visit = DemoFixture.build();
    for (final key in DemoSpaceKey.values) {
      expect(await visit.stores.at(key).customerQuotes.hasSent(key.id), demoSeedsSentQuote(key), reason: key.id);
    }
  });

  test('reading the guide writes no invoice', () async {
    final visit = DemoFixture.build();
    final container = ProviderContainer(overrides: demoOverrides(visit));
    addTearDown(container.dispose);
    final before = visit.money.invoices.length;
    await container.read(localSetupRepositoryProvider).setupStatus(home);
    expect(visit.money.invoices, hasLength(before));
  });

  test('a choice made in the guide shows in the settings, and one made in the settings in the guide', () async {
    final container = _visit();
    final guide = container.read(localSetupRepositoryProvider);
    final settings = container.read(settingsRepositoryProvider);
    await guide.chooseFirstGoal(home, SetupGoal.quote);
    expect((await settings.load(home)).effective[setupGoalSettingKey], SetupGoal.quote.code);
    await settings.setValue(workspaceId: home, key: setupGoalSettingKey, value: SetupGoal.invoice.code);
    expect((await guide.setupStatus(home)).firstGoal?.goal, SetupGoal.invoice);
    await settings.setValue(workspaceId: home, key: setupGoalSettingKey, value: '');
    expect((await guide.setupStatus(home)).goalChoices.chosen, isFalse);
  });

  test('the freelancer of the Demo has a guide with the goals of its kind, for the person who owns the business', () async {
    final look = await DemoVisit().lookAs(DemoPersona.member);
    final status = await look.read(localSetupRepositoryProvider).setupStatus(demoFreelancerSpaceId);
    expect(status.steps, isNotEmpty);
    expect(status.firstGoal?.goal, SetupGoal.invoice);
    expect(status.goalChoices.goals, [SetupGoal.invoice, SetupGoal.quote]);
  });

  test('no goal any more is an answer too, and is kept', () async {
    final guide = _guide();
    await guide.chooseFirstGoal(home, null);
    final status = await guide.setupStatus(home);
    expect(status.firstGoal, isNull);
    expect(status.goalChoices.none, isTrue);
    expect(status.goalChoices.goals, isNotEmpty);
  });

  test('every goal a business of the Demo can choose is checked', () async {
    final guide = _guide();
    var asked = 0;
    for (final key in DemoSpaceKey.values) {
      for (final goal in (await guide.setupStatus(key.id)).goalChoices.goals) {
        await guide.chooseFirstGoal(key.id, goal);
        final first = (await guide.setupStatus(key.id)).firstGoal;
        expect(first?.goal, goal, reason: key.id);
        expect(first!.reached || first.can is SetupGoalCan || first.can is SetupGoalLacks, isTrue, reason: '${key.id} ${goal.code}');
        asked++;
      }
    }
    expect(asked, greaterThan(3));
  });

  test('a goal whose function is off waits, and the suggestion counts', () {
    SetupStatus of(Set<WorkspaceFeature> features) => const SetupStatus().withGoalOfKind('freelancer', features: features, wish: 'time');
    expect(of({WorkspaceFeature.projectTime}).firstGoal?.goal, SetupGoal.time);
    final off = of({WorkspaceFeature.sessions});
    expect(off.goalChoices.chosen, isFalse);
    expect(off.goalChoices.goals, [SetupGoal.classBooking]);
  });
}
