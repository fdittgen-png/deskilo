// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Recording mode as a test switches it while a page is open.
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

/// Whether the app is being filmed, as the test last said.
class RecordingSwitch extends Notifier<bool> {
  RecordingSwitch({this.start = false});

  /// What the page opens with.
  final bool start;

  @override
  bool build() => start;

  /// Switches recording [on] or off.
  void turn({required bool on}) => state = on;
}

/// The switch, and the override that lets the app follow it.
typedef RecordingOverride = ({NotifierProvider<RecordingSwitch, bool> filming, Override override});

/// The switch a test holds, with the app's own recording flag following it.
RecordingOverride recordingSwitch({bool start = false}) {
  final filming = NotifierProvider<RecordingSwitch, bool>(() => RecordingSwitch(start: start));
  return (filming: filming, override: recordingPrivacyProvider.overrideWith((ref) => ref.watch(filming)));
}
