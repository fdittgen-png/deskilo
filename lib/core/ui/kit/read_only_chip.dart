// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A chip that states something: the shape of Material's chip, the semantics
// of plain text. On the web Material's chip carries a checked state, false
// when nothing selects it, so a chip that only states "Integrity verified" is
// announced as an unticked checkbox. This one is its words: no role, no
// state, no action.
import 'package:flutter/material.dart';

/// A read-only chip: [label] in a chip's shape, announced as text.
class ReadOnlyChip extends StatelessWidget {
  const ReadOnlyChip({
    required this.label,
    this.avatar,
    this.compact = false,
    this.look,
    super.key,
  });

  /// The words the chip states, read out as they are shown.
  final String label;

  /// A symbol before the words; decoration only, never read out.
  final Widget? avatar;

  /// Whether it takes the compact density of a chip inside a row.
  final bool compact;

  /// Its label style, its edge and its fill, where the row's meaning gives
  /// them; null fields keep the chip theme's.
  final ChipThemeData? look;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: label,
    excludeSemantics: true,
    child: Chip(
      avatar: avatar,
      label: Text(label),
      labelStyle: look?.labelStyle,
      side: look?.side,
      backgroundColor: look?.backgroundColor,
      visualDensity: compact ? VisualDensity.compact : null,
    ),
  );
}
