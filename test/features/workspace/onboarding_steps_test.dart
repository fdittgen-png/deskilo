// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the way through the screens of the creation and its template outline, apart from the onboarding screen.
import 'dart:async';

import 'package:deskilo/core/ui/wizard_progress.dart';
import 'package:deskilo/features/workspace/domain/template_outline.dart';
import 'package:deskilo/features/workspace/domain/template_preview.dart';
import 'package:deskilo/features/workspace/presentation/screens/onboarding/onboarding_screens.dart';
import 'package:deskilo/features/workspace/presentation/screens/onboarding/onboarding_steps.dart';
import 'package:deskilo/features/workspace/presentation/screens/onboarding/onboarding_template_outline.dart';
import 'package:deskilo/features/workspace/presentation/screens/onboarding/onboarding_way.dart';
import 'package:flutter_test/flutter_test.dart';

const _usable = TemplateOutline(compatibility: TemplateCompatibility.supported, groups: []);
const _refused = TemplateOutline(compatibility: TemplateCompatibility.notSupported, groups: []);

const _all = OnboardingScreenId.values;

void main() {
  test('one screen at a time, ending on the confirmation; back the same way', () {
    final way = OnboardingWay();
    final passed = [way.current];
    for (var i = 0; i < _all.length; i++) {
      way.next(_all);
      passed.add(way.current);
    }
    expect(passed, [..._all, OnboardingScreenId.confirm]);
    way.back(_all);
    expect(way.current, OnboardingScreenId.plan);
  });

  test('"Use the suggested ..." skips the place and goes on where the kind is asked; on a host to the end', () {
    final way = OnboardingWay()..useSuggested(_all);
    expect(way.current, OnboardingScreenId.kind);
    expect(way.stateOf(OnboardingScreenId.where, incomplete: {}), WizardStepState.skipped);
    final hosted = OnboardingWay()
      ..useSuggested(const [OnboardingScreenId.name, OnboardingScreenId.where, OnboardingScreenId.confirm]);
    expect(hosted.current, OnboardingScreenId.confirm);
  });

  test('"Change" leads to a screen and the next "Next" returns, once', () {
    final way = OnboardingWay()
      ..resumeAt(OnboardingScreenId.confirm, _all)
      ..change(OnboardingScreenId.where);
    expect(way.current, OnboardingScreenId.where);
    way.next(_all);
    expect(way.current, OnboardingScreenId.confirm);
    way
      ..open(OnboardingScreenId.where)
      ..next(_all);
    expect(way.current, OnboardingScreenId.kind);
  });

  test('a screen that went away counts as the one before it', () {
    final way = OnboardingWay()..resumeAt(OnboardingScreenId.work, _all);
    expect(way.indexIn([for (final s in _all) if (s != OnboardingScreenId.work) s]), 2);
  });

  test('a screen behind always opens; one ahead only while none before it misses something', () {
    final way = OnboardingWay()..next(_all);
    const missing = {OnboardingScreenId.kind};
    expect(way.opens(OnboardingScreenId.name, incomplete: missing), isTrue);
    expect(way.opens(OnboardingScreenId.kind, incomplete: missing), isTrue);
    expect(way.stateOf(OnboardingScreenId.work, incomplete: missing), WizardStepState.unavailable);
    expect(way.stateOf(OnboardingScreenId.name, incomplete: missing), WizardStepState.completed);
    expect(way.stateOf(OnboardingScreenId.name, incomplete: {OnboardingScreenId.name}), WizardStepState.available);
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
