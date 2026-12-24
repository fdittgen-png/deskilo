// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_task_guide_ui/recording_ports.dart';

import '../../../../l10n/app_localizations.dart';

/// What the bar of a live recording says, in the language of the person.
class AppRecordingWords implements RecordingWords {
  /// The words of [_l10n].
  const AppRecordingWords(this._l10n);

  final AppLocalizations _l10n;

  @override
  String get paused => _l10n.memberStatusPaused;
  @override
  String get recording => _l10n.taskRecorderRecording;
  @override
  String recordingWith(int steps) => _l10n.taskRecorderIndicator(steps);
  @override
  String get pause => _l10n.taskRecorderPause;
  @override
  String get resume => _l10n.taskRecorderResume;
  @override
  String get stop => _l10n.taskRecorderStop;
  @override
  String get pageMissing => _l10n.taskRecorderEndReferenceMissing;
  @override
  String get close => _l10n.guideHostClose;
}
