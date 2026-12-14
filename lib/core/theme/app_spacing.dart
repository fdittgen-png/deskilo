// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/widgets.dart';

/// Canonical spacing tokens (#210) — the padding/gap analog of [AppRadius].
///
/// Pick a token instead of writing a raw `EdgeInsets` literal wherever the
/// value maps cleanly (2→xxs, 4→xs, 8→sm, 12→md, 16→lg, 24→xl). Screen-level
/// bodies and ListViews use [screenGutter]; modal edit sheets use [xl].
/// Pinned by test/core/theme/app_spacing_test.dart.
abstract final class AppSpacing {
  /// #4795 -- the hairline step: between a label and the line under it, inside a dense row.
  static const double xxs = 2;

  /// Hairline gaps: chip spacing inside a row, icon-to-text micro gaps.
  static const double xs = 4;

  /// Small gaps: within-group element spacing.
  static const double sm = 8;

  /// Medium gaps: compact list gutters, card padding.
  static const double md = 12;

  /// The canonical screen gutter and between-group spacing.
  static const double lg = 16;

  /// Hero spacing: modal sheet gutters, empty-state padding.
  static const double xl = 24;

  /// Horizontal gutter of screen-level bodies and ListViews.
  static const double screenGutter = lg;

  // Ready-made EdgeInsets so call sites stay `const` one-liners.
  static const EdgeInsets gutterAll = EdgeInsets.all(screenGutter);
  static const EdgeInsets gutterH =
      EdgeInsets.symmetric(horizontal: screenGutter);

  static const EdgeInsets xsAll = EdgeInsets.all(xs);
  static const EdgeInsets smAll = EdgeInsets.all(sm);
  static const EdgeInsets mdAll = EdgeInsets.all(md);
  static const EdgeInsets lgAll = EdgeInsets.all(lg);
  static const EdgeInsets xlAll = EdgeInsets.all(xl);

  static const EdgeInsets xsH = EdgeInsets.symmetric(horizontal: xs);
  static const EdgeInsets smH = EdgeInsets.symmetric(horizontal: sm);
  static const EdgeInsets mdH = EdgeInsets.symmetric(horizontal: md);
  static const EdgeInsets lgH = EdgeInsets.symmetric(horizontal: lg);
  static const EdgeInsets xlH = EdgeInsets.symmetric(horizontal: xl);
}

/// #1181 — the room a list leaves at its bottom so a floating action
/// button cannot cover its last row.
///
/// A `FloatingActionButton` is 56 dp and sits 16 dp from the edge; an
/// extended one is the same height. 88 clears both with a breath left
/// over, on every screen that floats a button over a scrolling list.
const double kFabSafeBottom = 88;
