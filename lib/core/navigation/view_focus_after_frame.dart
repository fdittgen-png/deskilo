// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The keyboard comes back to a page that is complete. A browser reports that
// the app took or lost the keyboard at the moment it happens, and with the
// accessibility tree on that can be in the middle of a frame: the frame
// replaces the page's elements, the browser moves the keyboard off a removed
// element and onto a new one, and says so before the frame is over. The
// controls the frame removed are off the page by then but not yet out of the
// focus tree (the framework drops them as the frame's last step), so its
// search for the first control asks one of them for its place and fails, and
// the keyboard is left without a starting point. The report therefore waits
// for the end of the frame it arrives in.
import 'dart:collection';
import 'dart:ui' show ViewFocusChangeCallback, ViewFocusEvent;

import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/widgets.dart';

/// Hands the platform's reports about the keyboard on to the framework, one
/// that arrives while a frame is drawn as soon as that frame is complete.
@visibleForTesting
class ViewFocusAfterFrame {
  ViewFocusAfterFrame(this._deliver);

  final ViewFocusChangeCallback _deliver;

  /// The reports of the frame being drawn, oldest first.
  final _waiting = Queue<ViewFocusEvent>();

  /// Takes a report of the platform.
  void report(ViewFocusEvent event) {
    final binding = WidgetsBinding.instance;
    final drawing =
        binding.schedulerPhase == SchedulerPhase.persistentCallbacks;
    // A report behind one that still waits waits too: "lost" and "taken" in
    // the wrong order would leave the app without the keyboard.
    if (!drawing && _waiting.isEmpty) return _deliver(event);
    _waiting.add(event);
    if (_waiting.length == 1) {
      binding.addPostFrameCallback((_) => _deliverWaiting());
    }
  }

  /// Hands on what waited, in the order it arrived.
  void _deliverWaiting() {
    while (_waiting.isNotEmpty) {
      _deliver(_waiting.removeFirst());
    }
  }
}

/// Puts [ViewFocusAfterFrame] between the platform and the framework's
/// [binding], so the keyboard returns to a complete page only.
void installViewFocusAfterFrame(WidgetsBinding binding) {
  binding.platformDispatcher.onViewFocusChange = ViewFocusAfterFrame(
    binding.handleViewFocusChanged,
  ).report;
}
