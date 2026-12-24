// SPDX-License-Identifier: AGPL-3.0-or-later

/// Every word the bar of a live recording shows or reads out.
abstract interface class RecordingWords {
  /// The recording is paused.
  String get paused;

  /// A task is being recorded.
  String get recording;

  /// A task is being recorded, with [steps] steps so far: what is read out.
  String recordingWith(int steps);

  /// The button that pauses.
  String get pause;

  /// The button that goes on after a pause.
  String get resume;

  /// The button that ends the recording.
  String get stop;

  /// The recording ended by itself: a step was on no page it knows.
  String get pageMissing;

  /// The button that puts [pageMissing] away.
  String get close;
}

/// What the bar asks of the host when a person uses it.
abstract interface class RecordingCommands {
  /// Opens the recorder's own page.
  void open();

  /// Leaves out what is done from now on.
  void pause();

  /// Notes again what is done.
  void resume();

  /// Ends the recording and keeps it.
  Future<void> stop();
}
