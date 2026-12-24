// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:ui' show SemanticsHitTestBehavior;

import 'package:flutter/material.dart';

/// A dialog whose words are heard as well as seen.
///
/// Flutter's [Dialog] gathers the loose texts under it into the one node that says "this is a dialog", and in a browser
/// that node never passes its words on: a title or a total beside the buttons was drawn, and no screen reader said it.
/// Here every text keeps a node of its own, as in Flutter's [AlertDialog], and a press between two of them stays in the
/// dialog instead of reaching what closes it from behind. A dialog of the app is built from this class, never from
/// [Dialog] (test/lint/modal_once_test.dart).
class AppDialog extends StatelessWidget {
  /// A dialog as large as its [child], in the middle of the window or at [alignment].
  const AppDialog({super.key, this.alignment, required this.child}) : _fullscreen = false;

  /// A dialog that covers the whole window.
  const AppDialog.fullscreen({super.key, required this.child}) : _fullscreen = true, alignment = null;

  /// Where the dialog stands; null is the middle. A dialog that covers the window has none.
  final AlignmentGeometry? alignment;

  /// What the dialog shows.
  final Widget child;

  final bool _fullscreen;

  @override
  Widget build(BuildContext context) {
    final heard = Semantics(
      container: true,
      explicitChildNodes: true,
      hitTestBehavior: SemanticsHitTestBehavior.opaque,
      child: child,
    );
    return _fullscreen ? Dialog.fullscreen(child: heard) : Dialog(alignment: alignment, child: heard);
  }
}
