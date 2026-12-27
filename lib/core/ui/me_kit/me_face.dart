// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whom a thing is from. A person stands in a circle; a group and a business stand in a square with round corners, as
// everywhere in DesKilo: a shape is seen before a colour is, and by whoever does not see the colour. The colour of a
// business is its own, a person has none: in Me the colour says which business, the face who.
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../text/initials.dart';
import '../business_icon.dart';
import 'me_tokens.dart';

class MeFace extends StatelessWidget {
  /// A person, by the first letters of [name].
  const MeFace.person(String this.name, {super.key, this.size = MeLayout.faceSize})
    : icon = null,
      hue = null,
      letters = null,
      picture = null;

  /// Several people.
  const MeFace.group({super.key, this.size = MeLayout.faceSize})
    : name = null,
      icon = Icons.groups_outlined,
      hue = null,
      letters = null,
      picture = null;

  /// What is neither a person nor a business: an invoice, a booked room, a step to take.
  const MeFace.sign(IconData this.icon, {super.key, this.hue, this.size = MeLayout.faceSize})
    : name = null,
      letters = null,
      picture = null;

  /// The business [name] in its colour [hue], with the [letters] and the [picture] it chose. A page that knows the id of
  /// the business shows a BusinessFace, which looks these up.
  const MeFace.business(
    String this.name, {
    super.key,
    required Color this.hue,
    this.letters,
    this.picture,
    this.size = MeLayout.faceSize,
  }) : icon = null;

  /// How tall its letters are, as a share of it.
  static const double _letters = 0.35;

  /// How much of its colour the ground of a sign takes.
  static const double _signGround = 0.14;

  final String? name;
  final IconData? icon;
  final Color? hue;

  /// What a business chose for its icon; null for everything else.
  final String? letters;
  final Uint8List? picture;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context), hue = this.hue, icon = this.icon, person = hue == null && icon == null;
    if (icon == null && hue != null) {
      return BusinessIcon(name: name!, hue: hue, letters: letters, picture: picture, size: size);
    }
    // the letters are a picture of the name that stands beside them
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          // a sign's ground is seen on a block of the same colour too
          color: icon != null ? (hue ?? t.accent).withValues(alpha: _signGround) : hue ?? t.accentTint,
          shape: person ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: person ? null : MeRadius.controlAll,
        ),
        child: icon != null
            ? Icon(icon, size: size / 2, color: hue ?? t.accent)
            : Text(
                initialsOf(name!),
                textScaler: TextScaler.noScaling,
                style: Theme.of(context).textTheme.labelLarge?.meSelected.copyWith(
                  color: t.accent,
                  fontSize: size * _letters,
                ),
              ),
      ),
    );
  }
}
