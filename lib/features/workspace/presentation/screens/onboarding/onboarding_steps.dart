// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the creation wizard's rules, apart from the onboarding screen's state: its four steps, which one
// follows, which may be opened, what each shows in the progress, and how the place follows a new country.
// No widget, no provider.
import '../../../../../core/ui/wizard_progress.dart' show WizardStepState;

/// The creation wizard's steps: the name, the place, the template to start from, the confirmation.
const onboardingNameStep = 0;
const onboardingWhereStep = 1;
const onboardingStartStep = 2;
const onboardingConfirmStep = 3;

/// The step after [step]. #2562 C2c -- on an enrolled host the template step is skipped: the host's templates
/// are not this server's.
int onboardingStepAfter(int step, {required bool hosted}) =>
    (step + (hosted && step == onboardingWhereStep ? 2 : 1)).clamp(onboardingNameStep, onboardingConfirmStep);

/// Whether [step] may be opened at all: on an enrolled host, never the template step.
bool onboardingStepOpens(int step, {required bool hosted}) => !(hosted && step == onboardingStartStep);

/// A tapped step: a step already passed always; one ahead only once the name and the place are valid.
bool onboardingStepReachable(int step, {required int current, required bool valid}) => step <= current || valid;

/// What the progress shows for [step]: skipped, completed (while what it asked is still valid), unavailable
/// (ahead, while the name or the place is not), or available.
WizardStepState onboardingStepState(
  int step, {
  required int current,
  required ({Set<int> completed, Set<int> skipped}) passed,
  required bool nameValid,
  required bool whereValid,
}) {
  if (passed.skipped.contains(step)) return WizardStepState.skipped;
  if (passed.completed.contains(step) &&
      (step != onboardingNameStep || nameValid) &&
      (step != onboardingWhereStep || whereValid)) {
    return WizardStepState.completed;
  }
  return step > current && (!nameValid || !whereValid) ? WizardStepState.unavailable : WizardStepState.available;
}

/// #1636 — a new country: a currency or time zone still at its derived default follows it; an owner's own
/// choice stays. [derived] is what the previous country suggested, [next] what the new one does.
({String currency, String timezone}) placeAfterCountry(
  ({String currency, String timezone}) typed, {
  required ({String currency, String timezone}) derived,
  required ({String currency, String timezone}) next,
}) =>
    (
      currency: typed.currency.trim() == derived.currency ? next.currency : typed.currency,
      timezone: typed.timezone.trim() == derived.timezone ? next.timezone : typed.timezone,
    );
