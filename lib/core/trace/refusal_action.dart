// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:ui' show VoidCallback;

/// What a person can do about a refusal: the words of its button, and the page
/// it opens or the act it runs. The feature that owns the refusal words the
/// button; the notice (`AppSnack`) shows it and waits until it is used or
/// closed.
final class RefusalAction {
  /// A button named [label] that opens the page at [route].
  const RefusalAction.open(this.label, String this.route, {this.ofPage = false}) : run = null;

  /// A button named [label] that runs [run].
  const RefusalAction.run(this.label, VoidCallback this.run) : route = null, ofPage = false;

  /// The words of the button, in the reader's language.
  final String label;

  /// The page the button opens; null when it runs [run].
  final String? route;

  /// What the button runs; null when it opens [route].
  final VoidCallback? run;

  /// Whether the refusal is about the page the person is on, so that its notice goes when they leave that page.
  final bool ofPage;
}
