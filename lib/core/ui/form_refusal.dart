// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why a form was refused, above its buttons, with the one thing that helps where something does.
import 'package:flutter/material.dart';

import 'inline_banner.dart';

/// What helps with a refusal the form shows: the button in its banner, and what it does. It answers null when it helped
/// (the refusal goes, the form stays open), or why not.
typedef FormRemedy = ({String label, Key key, Future<String?> Function() run});

/// The words of a refusal and the button of its [remedy]. Taller than [maxHeight] (a long sentence in large text), it
/// scrolls inside it, so the buttons below stay in view.
class FormRefusal extends StatelessWidget {
  const FormRefusal({
    super.key,
    required this.text,
    required this.bannerKey,
    required this.maxHeight,
    this.remedy,
    this.onHelp,
  });

  final String text;

  /// The key of the banner itself (the form's error key).
  final Key bannerKey;
  final double maxHeight;
  final FormRemedy? remedy;

  /// Runs [remedy].
  final ValueChanged<FormRemedy>? onHelp;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: maxHeight),
    child: SingleChildScrollView(
      child: InlineBanner(
        key: bannerKey,
        icon: Icons.error_outline,
        text: text,
        actionLabel: remedy?.label,
        onAction: switch (remedy) {
          final help? => () => onHelp?.call(help),
          null => null,
        },
        actionKey: remedy?.key ?? const ValueKey('inline-banner-action'),
      ),
    ),
  );
}
