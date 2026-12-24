// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether the recorder's live layer is needed: one flag, readable before the
// recorder itself is there.
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the recorder was opened or a guide was started in this run. Until
/// then the app's frame shows its child and nothing else; from then on the live
/// layer stays until the app ends.
final recorderOpenedProvider = NotifierProvider<RecorderOpened, bool>(
  RecorderOpened.new,
);

/// Holds the flag of [recorderOpenedProvider].
class RecorderOpened extends Notifier<bool> {
  @override
  bool build() => false;

  /// The recorder's page opened, or a guide started.
  void open() => state = true;

  /// Every opening is heard, also a second one: a live layer that could not be
  /// fetched the first time is asked for again.
  @override
  bool updateShouldNotify(bool previous, bool next) => true;
}
