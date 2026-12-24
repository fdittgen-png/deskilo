// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The main action of a line where only a sign has room. The theme gives every icon button the page's grey ink, the filled
// one too, and on its fill that ink cannot be seen: this one wears the ink made for the fill.
import 'package:flutter/material.dart';

class FilledSignButton extends StatelessWidget {
  const FilledSignButton({required this.icon, required this.tooltip, required this.onPressed, super.key});

  final IconData icon;

  /// What it does, for who rests on it and for a screen reader.
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton.filled(
    onPressed: onPressed,
    tooltip: tooltip,
    style: IconButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onPrimary),
    icon: Icon(icon),
  );
}
