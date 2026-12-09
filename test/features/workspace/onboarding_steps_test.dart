// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the creation wizard's rules and its template outline, apart from the onboarding screen.
import 'dart:async';

import 'package:deskilo/core/ui/wizard_progress.dart';
import 'package:deskilo/features/workspace/domain/template_outline.dart';
import 'package:deskilo/features/workspace/domain/template_preview.dart';
import 'package:deskilo/features/workspace/presentation/screens/onboarding/onboarding_steps.dart';
import 'package:deskilo/features/workspace/presentation/screens/onboarding/onboarding_template_outline.dart';
import 'package:flutter_test/flutter_test.dart';

const _usable = TemplateOutline(compatibility: TemplateCompatibility.supported, groups: []);
const _refused = TemplateOutline(compatibility: TemplateCompatibility.notSupported, groups: []);

WizardStepState _state(int step, {int current = 0, Set<int> completed = const {}, Set<int> skipped = const {},
        bool valid = true}) =>
    onboardingStepState(step,
        current: current, passed: (completed: completed, skipped: skipped), nameValid: valid, whereValid: valid);

void main() {
  group('the step after', () {
    test('one at a time, ending on the confirmation', () {
      expect(onboardingStepAfter(onboardingNameStep, hosted: false), onboardingWhereStep);
      expect(onboardingStepAfter(onboardingWhereStep, hosted: false), onboardingStartStep);
      expect(onboardingStepAfter(onboardingConfirmStep, hosted: false), onboardingConfirmStep);
    });
    test("on an enrolled host the template step is skipped: the host's templates are not this server's", () {
      expect(onboardingStepAfter(onboardingWhereStep, hosted: true), onboardingConfirmStep);
      expect(onboardingStepOpens(onboardingStartStep, hosted: true), isFalse);
      expect(onboardingStepOpens(onboardingStartStep, hosted: false), isTrue);
    });
  });

  test('a step behind is always reachable; one ahead only once the name and the place are valid', () {
    expect(onboardingStepReachable(0, current: 2, valid: false), isTrue);
    expect(onboardingStepReachable(3, current: 1, valid: false), isFalse);
    expect(onboardingStepReachable(3, current: 1, valid: true), isTrue);
  });

  group('what the progress shows', () {
    test('a skipped step is skipped', () {
      expect(_state(2, skipped: {2}, completed: {2}), WizardStepState.skipped);
    });
    test('a completed step stays completed only while what it asked is valid', () {
      expect(_state(0, current: 1, completed: {0}), WizardStepState.completed);
      expect(_state(0, current: 1, completed: {0}, valid: false), WizardStepState.available);
    });
    test('a step ahead is unavailable while the name or the place is not valid', () {
      expect(_state(3, current: 1, valid: false), WizardStepState.unavailable);
      expect(_state(3, current: 1), WizardStepState.available);
    });
  });

  group('the place after a new country (#1636)', () {
    const derived = (currency: 'EUR', timezone: 'Europe/Paris');
    const next = (currency: 'GBP', timezone: 'Europe/London');
    test('values still at their derived default follow the country', () {
      expect(placeAfterCountry((currency: 'EUR', timezone: 'Europe/Paris'), derived: derived, next: next), next);
    });
    test("an owner's own choice stays", () {
      expect(placeAfterCountry((currency: 'CHF', timezone: 'Europe/Paris'), derived: derived, next: next),
          (currency: 'CHF', timezone: 'Europe/London'));
    });
  });

  group('the template outline', () {
    test('read once per chosen template; what arrives belongs to that template', () async {
      final reads = <String>[];
      final outlines = OnboardingTemplateOutline((id) async {
        reads.add(id);
        return _usable;
      });
      var arrived = 0;
      await outlines.of('t-1', onArrived: () => arrived++);
      await outlines.of('t-1', onArrived: () => arrived++);
      expect(reads, ['t-1']);
      expect(arrived, 1);
      expect(outlines.valueFor('t-1'), isNotNull);
      expect(outlines.valueFor('t-2'), isNull);
    });
    test('an answer for a template no longer chosen is dropped', () async {
      final first = Completer<TemplateOutline>();
      final outlines = OnboardingTemplateOutline((id) => id == 't-1' ? first.future : Future.value(_usable));
      var arrived = 0;
      final late = outlines.of('t-1', onArrived: () => arrived++);
      await outlines.of('t-2', onArrived: () => arrived++);
      first.complete(_refused);
      await late;
      expect(arrived, 1);
      expect(outlines.refuses('t-2'), isFalse);
    });
    test('a refused outline refuses only its own template', () async {
      final outlines = OnboardingTemplateOutline((_) async => _refused);
      expect(outlines.refuses('t-1'), isFalse, reason: 'not asked yet');
      await outlines.of('t-1', onArrived: () {});
      expect(outlines.refuses('t-1'), isTrue);
      expect(outlines.refuses('t-2'), isFalse);
      expect(outlines.refuses(null), isFalse);
    });
  });
}
