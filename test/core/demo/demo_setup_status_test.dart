// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2872 — the demo spaces show the setup guide at two ends, read from what
// each space's fixture holds: Pézenas has every step that applies to it,
// Leipzig takes bookings and has not yet set its prices. The levels and
// the acknowledgements are each space's own.
import 'package:deskilo/core/demo/data/floor_plan_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_london_seed.dart';
import 'package:deskilo/core/demo/seed/demo_second_space_seed.dart';
import 'package:deskilo/features/workspace/domain/local_setup.dart';
import 'package:deskilo/features/workspace/domain/setup_level_change.dart';
import 'package:deskilo/features/workspace/domain/setup_levels.dart';
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/local_setup_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The demo's setup repository over a fresh [fixture], as the guide reads it.
LocalSetupRepository _guideOver(DemoFixture fixture) {
  final container = ProviderContainer(overrides: demoOverrides(fixture));
  addTearDown(container.dispose);
  return container.read(localSetupRepositoryProvider);
}

SetupStepState _state(SetupStatus s, String step) =>
    s.steps.singleWhere((x) => x.step == step).state;

void main() {
  test('Pézenas holds every step that applies to it', () async {
    final s = await _guideOver(DemoFixture.build()).setupStatus('ws-1');
    expect({
      for (final x in s.steps)
        if (x.state != SetupStepState.notApplicable &&
            x.state != SetupStepState.ready)
          x.step: x.state,
    }, isEmpty);
    expect({
      for (final x in s.steps)
        if (x.value !=
            (x.state == SetupStepState.notApplicable
                ? null
                : SetupStepValue.set))
          x.step: x.value,
    }, isEmpty, reason: 'its owner set up everything it holds');
    expect(s.firstGoal?.goal, SetupGoal.placeBooking);
    expect(s.firstGoal?.done, 3, reason: 'the places, the prices and what members may do');
    expect(s.firstGoal?.reached, isTrue);
    expect(s.nextMilestone, isNull);
    expect(s.milestones.where((m) => m.applies), hasLength(4));
    expect(
      _state(s, 'assistant'),
      SetupStepState.ready,
      reason: 'the reference business has its assistant connected (#3962)',
    );
  });

  test('the step about VAT needs a rate in use, or the confirmed answer that the business charges none', () async {
    final fixture = DemoFixture.build();
    final money = fixture.space(DemoSpaceKey.home).money;
    final guide = _guideOver(fixture);
    Future<SetupStepState> vat({required String regime, DateTime? confirmed}) async {
      final rows = fixture.workspaces.workspaces;
      final at = rows.indexWhere((w) => w.id == 'ws-1');
      rows[at] = rows[at].copyWith(vatRegime: regime, vatRegimeConfirmedAt: confirmed);
      return _state(await guide.setupStatus('ws-1'), 'vat');
    }

    expect(await vat(regime: 'vat_registered', confirmed: DateTime.utc(2026)), SetupStepState.ready);
    money.vatRates = [for (final r in money.vatRates) r.copyWith(active: false)];
    expect(await vat(regime: 'vat_registered', confirmed: DateTime.utc(2026)), isNot(SetupStepState.ready));
    expect(await vat(regime: 'not_subject'), isNot(SetupStepState.ready), reason: 'nobody confirmed it');
    expect(await vat(regime: 'not_subject', confirmed: DateTime.utc(2026)), SetupStepState.ready);
  });

  test('Leipzig takes bookings, and its prices come next', () async {
    final s = await _guideOver(DemoFixture.build())
        .setupStatus(demoSecondSpaceId);
    final reached = {
      for (final m in s.milestones)
        if (m.applies) m.milestone: m.reached,
    };
    expect(reached, {
      'bookable': true,
      'money': false,
      'invoice': false,
      'live': false,
    });
    expect(s.nextMilestone?.milestone, 'money');
    expect(s.nextStep?.step, 'pricing');
    final payment = s.steps.singleWhere((x) => x.step == 'payment_methods');
    expect(payment.state, SetupStepState.blocked);
    expect(payment.blockedBy, ['pricing']);
    expect(
      _state(s, 'first_booking'),
      SetupStepState.ready,
      reason: 'members already book in Leipzig',
    );
    expect(
      _state(s, 'vat'),
      SetupStepState.notApplicable,
      reason: 'a small business exempt from VAT has no VAT step',
    );
  });

  test(
    'a level changed in Leipzig is Leipzig\'s, and its guide follows',
    () async {
      final fixture = DemoFixture.build();
      final guide = _guideOver(fixture);
      Set<WorkspaceFeature> on(String id) => resolveEnabledFeatures(
        fixture.workspaces.workspaces
            .singleWhere((w) => w.id == id)
            .featureFlags,
      );
      final pezenas = currentSetupLevels(on('ws-1'));
      expect(
        _state(await guide.setupStatus(demoSecondSpaceId), 'kiosk'),
        SetupStepState.notApplicable,
      );

      // #3704 -- the kiosk belongs to the door tablet, an addition beside the measured bookings level.
      final change = planSetupLevels(
        stored: on(demoSecondSpaceId),
        current: currentSetupLevels(on(demoSecondSpaceId)),
        chosen: {
          ...currentSetupLevels(on(demoSecondSpaceId)),
          SetupProcess.bookings: 'measured',
        },
        additions: const {'door_tablet': true},
      );
      await fixture.secondSpace.workspaces.setFeatureFlags(
        demoSecondSpaceId,
        change.flags,
        expected: change.expected,
      );

      expect(
        currentSetupLevels(on(demoSecondSpaceId))[SetupProcess.bookings],
        'measured',
      );
      expect(
        currentSetupLevels(on('ws-1')),
        pezenas,
        reason: 'Pézenas keeps its own levels',
      );
      expect(
        _state(await guide.setupStatus(demoSecondSpaceId), 'kiosk'),
        SetupStepState.needsConfiguration,
        reason: 'the kiosk now applies, and Leipzig has no tablet yet',
      );
    },
  );

  test('Later and Mark as done are each space\'s own, and refused where the '
      'server refuses them', () async {
    final guide = _guideOver(DemoFixture.build());
    await guide.acknowledgeStep(demoSecondSpaceId, 'recovery');
    await guide.acknowledgeStep(demoSecondSpaceId, 'new_members');
    var leipzig = await guide.setupStatus(demoSecondSpaceId);
    expect(_state(leipzig, 'recovery'), SetupStepState.deferred);
    expect(_state(leipzig, 'new_members'), SetupStepState.ready);
    final pezenas = await guide.setupStatus('ws-1');
    expect(_state(pezenas, 'recovery'), SetupStepState.ready);

    await guide.clearStepAcknowledgement(demoSecondSpaceId, 'new_members');
    leipzig = await guide.setupStatus(demoSecondSpaceId);
    expect(_state(leipzig, 'new_members'), SetupStepState.needsConfiguration);
    expect(_state(leipzig, 'recovery'), SetupStepState.deferred);

    await expectLater(
      guide.acknowledgeStep(demoSecondSpaceId, 'pricing'),
      throwsStateError,
      reason: 'a required step the server verifies cannot be set aside',
    );
    await expectLater(
      guide.acknowledgeStep('ws-1', 'recovery'),
      throwsStateError,
      reason: 'a step with nothing left to do cannot be set aside',
    );
  });

  test('a reset starts the guide over', () async {
    final guide = _guideOver(DemoFixture.build());
    await guide.acknowledgeStep(demoSecondSpaceId, 'recovery');
    final fresh = _guideOver(DemoFixture.build());
    expect(
      _state(await fresh.setupStatus(demoSecondSpaceId), 'recovery'),
      SetupStepState.needsConfiguration,
    );
  });

  // #3282 — the guide's "places" and Reserve's plan read the same: ready
  // only while every site Reserve can open has a seat on its plan.
  Future<bool> everySiteSeated(
    String id,
    FakeWorkspaceRepository ws,
    FakeFloorPlanRepository plan,
  ) async {
    final sites = await ws.fetchSites(id);
    final levels = await plan.fetchLevels(id);
    if (sites.isEmpty) {
      for (final l in levels) {
        if ((await plan.fetchPlan(l.id)).seats.isNotEmpty) return true;
      }
      return false;
    }
    for (final site in sites) {
      var seats = 0;
      for (final l in levels) {
        final at = l.siteId ?? sites.firstWhere((x) => x.isDefault).id;
        if (at == site.id) seats += (await plan.fetchPlan(l.id)).seats.length;
      }
      if (seats == 0) return false;
    }
    return true;
  }

  test(
    'each space\'s places step agrees with the plans Reserve reads',
    () async {
      final f = DemoFixture.build();
      final guide = _guideOver(f);
      for (final (id, ws, plan) in [
        ('ws-1', f.workspaces, f.floorPlan),
        (demoSecondSpaceId, f.secondSpace.workspaces, f.secondSpace.floorPlan),
        (demoLondonSpaceId, f.london.workspaces, f.london.floorPlan),
      ]) {
        final ready =
            _state(await guide.setupStatus(id), 'places') ==
            SetupStepState.ready;
        expect(ready, await everySiteSeated(id, ws, plan), reason: id);
      }
    },
  );

  test('a site with an empty plan keeps the places step open', () async {
    final f = DemoFixture.build();
    final plan = f.london.floorPlan;
    final sites = await f.london.workspaces.fetchSites(demoLondonSpaceId);
    final empty = sites.firstWhere((s) => !s.isDefault);
    final levels = {
      for (final l in await plan.fetchLevels(demoLondonSpaceId))
        if (l.siteId == empty.id) l.id,
    };
    final offices = {
      for (final o in plan.offices)
        if (levels.contains(o.levelId)) o.id,
    };
    final desks = {
      for (final d in plan.desks)
        if (offices.contains(d.officeId)) d.id,
    };
    plan.seats.removeWhere((x) => desks.contains(x.deskId));
    expect(
      await everySiteSeated(demoLondonSpaceId, f.london.workspaces, plan),
      isFalse,
    );
    final s = await _guideOver(f).setupStatus(demoLondonSpaceId);
    expect(
      _state(s, 'places'),
      isNot(SetupStepState.ready),
      reason: '${empty.name} has no seat: its plan would contradict "ready"',
    );
  });
}
