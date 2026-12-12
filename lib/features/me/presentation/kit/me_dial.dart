// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S5 -- Me's dial: a short choice of a few answers, each a pill with its glyph and its words, the chosen one filled
// with the accent. It is how "Who sees me" picks an audience for a part of the profile, and how the public card picks
// whose eyes it looks through. The pills wrap rather than shrink, so a large text size or a 320 dp phone keeps every
// word whole; each pill is at least a finger high.
import 'package:flutter/material.dart';

import 'me_tokens.dart';

/// One answer of a [MeDial].
@immutable
class MeDialOption<T> {
  const MeDialOption(this.value, this.label, this.icon);

  final T value;
  final String label;
  final IconData icon;
}

class MeDial<T> extends StatelessWidget {
  const MeDial({
    super.key,
    required this.id,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
  });

  /// Names the pills: `<id>-<the option's value>` (an enum by its name).
  final String id;
  final List<MeDialOption<T>> options;
  final T selected;

  /// The pill tapped, the chosen one included (it may open a detail, such as the chosen places).
  final ValueChanged<T> onSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: MeSpace.s2,
    runSpacing: MeSpace.s2,
    children: [
      for (final option in options)
        _Pill(
          key: ValueKey(
            '$id-${option.value is Enum ? (option.value as Enum).name : option.value}',
          ),
          option: option,
          chosen: option.value == selected,
          onTap: enabled ? () => onSelected(option.value) : null,
        ),
    ],
  );
}

class _Pill<T> extends StatelessWidget {
  const _Pill({
    super.key,
    required this.option,
    required this.chosen,
    required this.onTap,
  });

  final MeDialOption<T> option;
  final bool chosen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    final ink = chosen ? t.onAccent : t.text;
    final style = Theme.of(context).textTheme.labelLarge;
    return Semantics(
      button: true,
      selected: chosen,
      inMutuallyExclusiveGroup: true,
      excludeSemantics: true,
      label: option.label,
      // recorder-key-exempt: the pill keys itself (`<dial id>-<value>`); this is its semantics
      onTap: onTap,
      child: AnimatedContainer(
        duration: MeMotion.quickOf(context),
        curve: MeMotion.quickCurve,
        constraints: const BoxConstraints(minHeight: MeLayout.minTarget),
        decoration: BoxDecoration(
          color: chosen ? t.accent : t.subtle,
          borderRadius: MeRadius.pillAll,
          boxShadow: chosen ? MeElevation.e1(t) : const [],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const StadiumBorder(),
            // recorder-key-exempt: the pill keys itself (`<dial id>-<value>`)
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: MeSpace.s4,
                vertical: MeSpace.s2,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedScale(
                    duration: MeMotion.standardOf(context),
                    curve: MeMotion.playfulCurve,
                    scale: chosen ? MeMotion.liftScale : 1,
                    child: Icon(option.icon, size: MeSpace.s5, color: ink),
                  ),
                  const SizedBox(width: MeSpace.s2),
                  Flexible(
                    child: Text(
                      option.label,
                      style: chosen
                          ? style?.meSelected.copyWith(color: ink)
                          : style?.meResting.copyWith(color: ink),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
