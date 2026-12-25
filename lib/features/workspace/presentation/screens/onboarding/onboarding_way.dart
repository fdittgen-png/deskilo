// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way through the screens of the creation: where the person is, which screens are behind, and where "Next", "Back", a
// tapped step and "Change" lead. The list of screens follows from what was said, so every move is given it. No widget.
import '../../../../../core/ui/wizard_progress.dart' show WizardStepState;
import 'onboarding_screens.dart';

/// Where a person is in the creation.
class OnboardingWay {
  OnboardingScreenId _current = OnboardingScreenId.name;
  final Set<OnboardingScreenId> _done = {}, _skipped = {};

  /// Whether "Change" on the last screen led here, so that "Next" returns to it.
  bool _returns = false;

  /// The screen shown.
  OnboardingScreenId get current => _current;

  /// Whether a screen is behind already.
  bool get isUnderWay => _done.isNotEmpty;

  /// The place of the screen shown among [screens]. An answer or a country can take a screen away while it is behind; one
  /// that went away under the person counts as the screen before it.
  int indexIn(List<OnboardingScreenId> screens) => screens.lastIndexWhere((s) => s.index <= _current.index);

  /// The screen shown is complete: on to the next one, or back to the last one where "Change" led here.
  void next(List<OnboardingScreenId> screens) {
    _done.add(_current);
    _move(_returns ? screens.last : screens[(indexIn(screens) + 1).clamp(0, screens.length - 1)]);
  }

  /// To the screen before.
  void back(List<OnboardingScreenId> screens) => _move(screens[(indexIn(screens) - 1).clamp(0, screens.length - 1)]);

  /// To [screen], which the person tapped.
  void open(OnboardingScreenId screen) => _move(screen);

  /// To [screen] from the last one; the next "Next" returns there.
  void change(OnboardingScreenId screen) {
    _move(screen);
    _returns = true;
  }

  /// "Use the suggested ...": the name is enough, the place keeps what is suggested.
  void useSuggested(List<OnboardingScreenId> screens) {
    _done.add(OnboardingScreenId.name);
    _skipped.add(OnboardingScreenId.where);
    _current = screens[screens.indexOf(OnboardingScreenId.where) + 1];
  }

  /// A kept draft: the person goes on at [screen], with every one of [screens] before it done.
  void resumeAt(OnboardingScreenId screen, List<OnboardingScreenId> screens) {
    _done.addAll(screens.where((s) => s.index < screen.index));
    _move(screen);
  }

  /// Whether [screen] can be opened: a screen behind always, one ahead while none before it is [incomplete].
  bool opens(OnboardingScreenId screen, {required Set<OnboardingScreenId> incomplete}) =>
      screen.index <= _current.index || !incomplete.any((s) => s.index < screen.index);

  /// What the line of steps shows for [screen], while [incomplete] screens miss something.
  WizardStepState stateOf(OnboardingScreenId screen, {required Set<OnboardingScreenId> incomplete}) {
    if (_skipped.contains(screen)) return WizardStepState.skipped;
    if (_done.contains(screen) && !incomplete.contains(screen)) return WizardStepState.completed;
    return opens(screen, incomplete: incomplete) ? WizardStepState.available : WizardStepState.unavailable;
  }

  /// Shows [screen]. The last one ends the detour of "Change".
  void _move(OnboardingScreenId screen) {
    _current = screen;
    _skipped.remove(screen);
    if (screen == OnboardingScreenId.confirm) _returns = false;
  }
}
