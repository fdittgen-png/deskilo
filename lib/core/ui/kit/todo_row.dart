// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3587 R1-a -- one entry of a "To do" card: an icon tile, what to do, for
// how many, and one labelled button. The first entry's button is filled, the
// others tonal, so the screen has one filled button.
import 'package:flutter/material.dart';

import '../../theme/app_radius.dart';
import 'kit_metrics.dart';

/// The most of a To do row's width its button takes; a button with longer
/// words stands under the row's own.
const double _buttonShare = 0.45;

/// The room a button takes beside its words, on both sides.
// content-fit: the platform's padding of a button with words alone
const double _buttonPadding = 48;

/// One thing to do: what, for how many, and the button that does it, at the
/// end of the line or, where its words do not fit there, on a line of its own.
class TodoRow extends StatelessWidget {
  const TodoRow({
    super.key,
    required this.icon,
    required this.title,
    required this.caption,
    required this.buttonLabel,
    required this.onPressed,
    required this.buttonKey,
    this.primary = false,
    this.alert = false,
  });

  final IconData icon;
  final String title;
  final String caption;
  final String buttonLabel;

  /// Null while the entry waits for a read: its button is shown, disabled.
  final VoidCallback? onPressed;
  final Key buttonKey;

  /// The first entry: its button is the screen's filled one.
  final bool primary;

  /// Something failed: the tile takes the error tint.
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (tileBg, tileFg) = alert
        ? (scheme.errorContainer, scheme.onErrorContainer)
        : (scheme.primaryContainer, scheme.onPrimaryContainer);
    final label = Text(buttonLabel, textAlign: TextAlign.center);
    final button = primary
        ? FilledButton(key: buttonKey, onPressed: onPressed, child: label)
        : FilledButton.tonal(
            key: buttonKey,
            onPressed: onPressed,
            child: label,
          );
    final words = Row(
      children: [
        SizedBox.square(
          dimension: KitMetrics.tile,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tileBg,
              borderRadius: AppRadius.lgAll,
            ),
            child: Icon(icon, size: 20, color: tileFg),
          ),
        ),
        const SizedBox(width: KitMetrics.gap),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleSmall),
              Text(
                caption,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // Not a flex child: sharing the free space with the words took half
        // of it from them and could leave the button under 48 dp.
        if (_buttonWidth(context) <= constraints.maxWidth * _buttonShare) {
          return Row(
            children: [
              Expanded(child: words),
              const SizedBox(width: KitMetrics.gap),
              button,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            words,
            const SizedBox(height: KitMetrics.gap),
            Align(alignment: AlignmentDirectional.centerEnd, child: button),
          ],
        );
      },
    );
  }

  /// How wide the button is with its words on one line, at the reader's text
  /// size.
  double _buttonWidth(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(
        text: buttonLabel,
        style: Theme.of(context).textTheme.labelLarge,
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width + _buttonPadding;
    painter.dispose();
    return width;
  }
}
