// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The icon of a business: a square with round corners at every size, never the circle of a person. It says which business
// is meant and proves nothing about who that is, so the name stands beside it wherever there is room.
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../text/initials.dart';
import 'me_tokens.dart';

/// The one drawing of a business: its picture, else the letters it chose, else the first letters of its name.
class BusinessIcon extends StatelessWidget {
  const BusinessIcon({
    super.key,
    required this.name,
    required this.hue,
    this.letters,
    this.picture,
    this.size = MeLayout.faceSize,
  });

  /// How round its corners are, as a share of it: a fixed corner would make a circle of a small one.
  static const double _corner = 0.28;

  /// How tall its letters are, as a share of it; a small one needs them larger to be read.
  static const double _letters = 0.35, _smallLetters = 0.45, _small = 32;

  /// The first and the last sign of the Arabic script, and the sign that keeps two of them from joining.
  static const int _arabicFirst = 0x0600, _arabicLast = 0x077F, _nonJoiner = 0x200C;

  final String name;

  /// The colour of the business, the ground of its letters.
  final Color hue;

  /// The one or two letters it chose with that colour; null for the first letters of its name.
  final String? letters;

  /// The bytes of its picture; null or empty while there is none.
  final Uint8List? picture;
  final double size;

  /// The corners of an icon of [size], for what is drawn in its place.
  static BorderRadius cornersOf(double size) => BorderRadius.circular(size * _corner);

  /// The letters as they are drawn: two Arabic ones stand apart, as initials do, instead of growing into a word.
  String get _shown {
    final said = letters ?? initialsOf(name);
    return said.runes.any((sign) => sign >= _arabicFirst && sign <= _arabicLast)
        ? said.characters.join(String.fromCharCode(_nonJoiner))
        : said;
  }

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context), corners = cornersOf(size), picture = this.picture;
    final edge = Border.all(color: Theme.of(context).colorScheme.outline);
    final lettered = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: hue, borderRadius: corners, border: edge),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          _shown,
          key: const ValueKey('business-icon-letters'),
          textScaler: TextScaler.noScaling,
          maxLines: 1,
          style: Theme.of(context).textTheme.labelLarge?.meSelected.copyWith(
            // the colours a business can choose are the same in the light and in the dark, and all of them carry white
            color: letters == null ? t.surface : Colors.white,
            fontSize: size * (size < _small ? _smallLetters : _letters),
          ),
        ),
      ),
    );
    // a picture of the name that stands beside it: a screen reader says the name once
    return ExcludeSemantics(
      child: picture == null || picture.isEmpty
          ? lettered
          : Image.memory(
              picture,
              width: size,
              height: size,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
              errorBuilder: (_, _, _) => lettered,
              // the letters stand until the first frame is there, in the same square
              frameBuilder: (context, image, frame, atOnce) => !atOnce && frame == null
                  ? lettered
                  : Container(
                      width: size,
                      height: size,
                      decoration: BoxDecoration(color: t.surface, borderRadius: corners),
                      // the edge is drawn over the picture, which may fill the square to its rim
                      foregroundDecoration: BoxDecoration(borderRadius: corners, border: edge),
                      clipBehavior: Clip.antiAlias,
                      child: image,
                    ),
            ),
    );
  }
}
