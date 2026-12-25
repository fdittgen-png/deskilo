// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import 'me_kit/me_face.dart';
import 'me_kit/me_tokens.dart';

/// The sign before a row that a business's settings and Me both show: in Me on the ground everything there stands on, by
/// itself in a business.
class RowSign extends StatelessWidget {
  const RowSign(this.icon, {super.key, this.color});

  final IconData icon;

  /// In place of the usual colour: that of an act that ends something.
  final Color? color;

  @override
  Widget build(BuildContext context) => Theme.of(context).extension<MeTokens>() == null
      ? Icon(icon, color: color)
      : MeFace.sign(icon, hue: color);
}
