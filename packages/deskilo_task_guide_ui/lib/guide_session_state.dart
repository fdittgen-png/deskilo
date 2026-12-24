// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:deskilo_task_recording/guide_run.dart';
import 'package:deskilo_task_recording/task_guide.dart';

/// Why a run is paused.
enum GuidePauseReason {
  /// The account or installation changed under the guide.
  scopeChanged,

  /// The person went to another business than the one the guide belongs to.
  businessChanged,

  /// The workspace turned the task recorder off.
  featureOff,
}

/// What the host's session says of the guide a person follows. The run in it
/// goes on by itself; each new state says that something a person sees changed.
class GuideSessionState {
  /// The state of [run]; without one no guide is open.
  const GuideSessionState({
    this.run,
    this.pauseReason,
    this.revision = 0,
    this.business,
    this.elsewhere,
  });

  /// The person's way through the guide; null while none is open.
  final GuideRun? run;

  /// Why the run is paused; null while it is not.
  final GuidePauseReason? pauseReason;

  /// The name of the business the run belongs to; null until its first step
  /// on a business page.
  final String? business;

  /// While paused for it: the name of the other business the person is in.
  /// Null once they are back in [business], where the guide can go on.
  final String? elsewhere;

  /// Whether going on is worth offering while the run is paused.
  bool get canResume =>
      pauseReason != GuidePauseReason.businessChanged || elsewhere == null;

  /// Bumps on every change of what a person sees: the run itself is mutable.
  final int revision;

  /// Whether a guide is being followed: it runs or is paused.
  bool get active =>
      run != null &&
      (run!.state == GuideRunState.running ||
          run!.state == GuideRunState.paused);

  /// The guide that is open.
  TaskGuide? get guide => run?.guide;
}
