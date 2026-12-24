// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:deskilo_task_recording/task_guide.dart';

import '../../../../l10n/app_localizations.dart';
import '../../guide/app_guides.dart';
import '../../guide/guide_session.dart';
import 'guide_step_text.dart';

/// The words of the guide in the language of the app, for the guide as
/// [_session] has it now.
class AppGuideWords extends GuideWords {
  /// The words of [_l10n]; [_session] says why a paused guide waits.
  const AppGuideWords(this._l10n, this._session);

  final AppLocalizations _l10n;
  final GuideSessionState _session;

  @override
  String get untitled => _l10n.guideHostTitle;

  @override
  String stepOf(int current, int total) =>
      _l10n.guideHostStepOf(current, total);

  @override
  String restore(int current, int total) =>
      _l10n.guideHostRestore(current, total);

  @override
  String step(GuideStep step) => guideStepText(_l10n, step);

  @override
  String page(String page) => guideDestinationLabel(_l10n, page);

  @override
  String status(GuideStepStatus status) => switch (status) {
    GuideStepStatus.pending => _l10n.guideHostStatusPending,
    GuideStepStatus.waiting => _l10n.guideHostStatusWaiting,
    GuideStepStatus.done => _l10n.guideHostStatusDone,
    GuideStepStatus.acknowledged => _l10n.guideHostStatusAcknowledged,
    GuideStepStatus.skipped => _l10n.guideHostStatusSkipped,
    GuideStepStatus.passed => _l10n.guideHostStatusPassed,
  };

  @override
  String get minimize => _l10n.guideHostMinimize;

  @override
  String get close => _l10n.guideHostClose;

  @override
  String get stop => _l10n.guideHostStop;

  @override
  String get resume => _l10n.guideHostResume;

  @override
  String get back => _l10n.guideHostBack;

  @override
  String skip(GuideStep step) => guideSkipLabel(_l10n, step);

  @override
  String get showMe => _l10n.guideHostShowMe;

  @override
  String get done => _l10n.guideHostDone;

  @override
  String get allSteps => _l10n.guideHostSteps;

  @override
  String get completed => _l10n.guideHostCompleted;

  @override
  String goneThrough(int leftOut) => _l10n.guideHostGoneThrough(leftOut);

  @override
  String get stopped => _l10n.guideHostStopped;

  @override
  String get paused => switch (_session) {
    GuideSessionState(pauseReason: GuidePauseReason.featureOff) =>
      _l10n.guideHostPausedFeature,
    GuideSessionState(
      pauseReason: GuidePauseReason.businessChanged,
      :final business?,
      :final elsewhere,
    ) =>
      elsewhere == null
          ? _l10n.guideHostPausedBack(business)
          : _l10n.guideHostPausedBusiness(business, elsewhere),
    _ => _l10n.guideHostPausedScope,
  };

  @override
  String get blocked => _l10n.guideHostBlocked;

  @override
  String get noDestination => _l10n.guideHostDestinationMissing;

  @override
  String get recovery => _l10n.guideHostRecovery;

  @override
  String get uncertain => _l10n.guideHostUncertain;

  @override
  String get waiting => _l10n.guideHostWaiting;

  @override
  String openRecord(String page) => guideOpenRecordText(_l10n, page);

  @override
  String get severalControls => _l10n.guideHostTwice;

  @override
  String get notOnScreen => _l10n.guideHostNotOnScreen;
}
