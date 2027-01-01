// SPDX-License-Identifier: AGPL-3.0-or-later

/// The waits the app's screens share, by what they are for (#2388): a
/// debounce written as a literal in each screen drifted (200, 250, 300 ms
/// for the same job). Animation timings live in `AppMotion`/`MotionTokens`.
abstract final class AppDurations {
  /// Typing in a search field: the query runs once the person pauses.
  static const Duration searchDebounce = Duration(milliseconds: 300);

  /// The pause after the last key before the example in the form of an item is worked out: longer than for a search,
  /// because half a price would give a wrong example.
  static const Duration exampleDebounce = Duration(milliseconds: 500);

  /// A burst of realtime changes: one refresh after it settles.
  static const Duration realtimeDebounce = Duration(milliseconds: 300);

  /// A page that opens: what it holds from before is read again once the page it replaces has slid away.
  static const Duration pageSettled = Duration(milliseconds: 400);

  /// Editing a setup step: its draft is saved once the person pauses.
  static const Duration draftAutosave = Duration(milliseconds: 800);

  /// #4421 -- a camera sees the same label in many frames: the same text within this is one read.
  static const Duration scanRepeat = Duration(milliseconds: 1500);

  /// #4421 -- a bulk reader types a burst of tags: the tally is asked once this long after the last one.
  static const Duration bulkReadQuiet = Duration(milliseconds: 600);

  /// #4849 -- how long a notice (snackbar) stays: Flutter's own default.
  static const Duration notice = Duration(milliseconds: 4000);

  /// #4849 -- a notice with a follow-up, read by a screen reader: long enough to reach its action.
  static const Duration assistedNotice = Duration(seconds: 10);

  /// How long the explanation of a fact, opened by a tap, stays: long enough to read a sentence or two.
  static const Duration explanation = Duration(seconds: 10);
}
