// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How every control of Me looks (docs/design/ME_DESIGN_LANGUAGE.md §5.6). It is said once, in the theme the Me layer wears,
// so a page that was written for a business and is shown in Me too is drawn like Me's own pages.
import 'package:flutter/material.dart';

import '../../theme/button_room.dart';
import '../../theme/personal_theme.dart';
import 'me_tokens.dart';

/// The Me layer's theme over [base]: the personal layer's derivation in Me's colours, with [MeTokens] beside it. What is
/// chosen is tinted in the accent with the accent's words, a button is a pill, a sign has no frame, and a bar lies on the
/// canvas.
ThemeData meThemeFrom(ThemeData base) {
  final t = MeTokens.forBrightness(base.brightness);
  final derived = personalThemeFrom(base, tokens: t.personal), text = derived.textTheme;
  // a line of a business's page passes into Me while the page leaves: only styles that are complete can pass into each other
  final whole = derived.typography.englishLike.merge(text);
  const pill = StadiumBorder();
  WidgetStateProperty<T> chosen<T>(T on, T off) =>
      WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? on : off);
  final floating = WidgetStatePropertyAll<OutlinedBorder>(
    RoundedRectangleBorder(borderRadius: MeRadius.controlAll, side: BorderSide(color: t.decorativeBorder)),
  );
  return derived.copyWith(
    extensions: [...derived.extensions.values, t],
    // a page that brings a bar of its own stands under the same head as every other
    appBarTheme: derived.appBarTheme.copyWith(
      backgroundColor: t.canvas,
      shape: const Border(),
      toolbarHeight: MeLayout.headHeight,
      titleTextStyle: text.titleLarge?.copyWith(color: t.text).meDisplay,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: withButtonRoom(const ButtonStyle(shape: WidgetStatePropertyAll(pill))),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: withButtonRoom(
        OutlinedButton.styleFrom(
          shape: pill,
          foregroundColor: t.text,
          side: BorderSide(color: t.interactiveBorder),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: pill, foregroundColor: t.accent)),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: t.secondaryText,
        // drawn smaller than the room it takes, which is a full target
        minimumSize: const Size.square(MeSpace.s10),
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: const CircleBorder(),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: chosen(t.accentTint, t.surface),
        foregroundColor: chosen(t.accent, t.text),
        iconColor: chosen(t.accent, t.secondaryText),
        side: WidgetStatePropertyAll(BorderSide(color: t.interactiveBorder)),
      ),
    ),
    chipTheme: derived.chipTheme.copyWith(
      shape: pill,
      backgroundColor: t.surface,
      selectedColor: t.accentTint,
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: MeSpace.s2, vertical: MeSpace.s1 + MeSpace.hair),
      iconTheme: IconThemeData(color: t.secondaryText, size: MeSpace.s4),
      labelStyle: text.labelLarge?.copyWith(
        color: WidgetStateColor.resolveWith((states) => states.contains(WidgetState.selected) ? t.accent : t.text),
      ),
      side: WidgetStateBorderSide.resolveWith(
        (states) => BorderSide(color: states.contains(WidgetState.selected) ? t.accent : t.interactiveBorder),
      ),
    ),
    // a line of a list: rounded where it is pointed at, its second line quiet
    listTileTheme: derived.listTileTheme.copyWith(
      shape: const RoundedRectangleBorder(borderRadius: MeRadius.entryAll),
      titleTextStyle: whole.bodyLarge?.copyWith(color: t.text),
      subtitleTextStyle: whole.bodySmall?.copyWith(color: t.secondaryText),
    ),
    // what stands behind a line opens under it, with no rule around the two
    expansionTileTheme: ExpansionTileThemeData(
      shape: const RoundedRectangleBorder(borderRadius: MeRadius.entryAll),
      collapsedShape: const RoundedRectangleBorder(borderRadius: MeRadius.entryAll),
      textColor: t.text,
      iconColor: t.secondaryText,
      collapsedIconColor: t.secondaryText,
    ),
    // a field is a frame on the surface; a search, which says so itself, is a filled pill
    inputDecorationTheme: derived.inputDecorationTheme.copyWith(
      filled: true,
      fillColor: t.surface,
      border: WidgetStateInputBorder.resolveWith((states) {
        final focused = states.contains(WidgetState.focused);
        return OutlineInputBorder(
          borderRadius: MeRadius.controlAll,
          borderSide: BorderSide(
            color: states.contains(WidgetState.error)
                ? derived.colorScheme.error
                : states.contains(WidgetState.disabled)
                ? t.decorativeBorder
                : (focused ? t.accent : t.interactiveBorder),
            width: focused ? MeSpace.hair : 1,
          ),
        );
      }),
    ),
    badgeTheme: derived.badgeTheme.copyWith(backgroundColor: t.accent, textColor: t.onAccent),
    progressIndicatorTheme: derived.progressIndicatorTheme.copyWith(
      color: t.accent,
      linearTrackColor: t.subtle,
      circularTrackColor: MeTokens.none,
    ),
    dialogTheme: derived.dialogTheme.copyWith(
      constraints: const BoxConstraints(minWidth: MeLayout.searchWidth, maxWidth: MeLayout.dialogWidth),
      backgroundColor: t.surface,
      shape: const RoundedRectangleBorder(borderRadius: MeRadius.panelAll),
    ),
    // what is said and done over the days of a period
    datePickerTheme: derived.datePickerTheme.copyWith(rangePickerHeaderForegroundColor: t.accent),
    bottomSheetTheme: derived.bottomSheetTheme.copyWith(
      backgroundColor: t.surface,
      modalBackgroundColor: t.surface,
      dragHandleColor: t.interactiveBorder,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(MeRadius.panel)),
      ),
    ),
    snackBarTheme: derived.snackBarTheme.copyWith(
      shape: const RoundedRectangleBorder(borderRadius: MeRadius.controlAll),
    ),
    popupMenuTheme: derived.popupMenuTheme.copyWith(color: t.surface, shape: floating.value),
    menuTheme: MenuThemeData(
      style: MenuStyle(backgroundColor: WidgetStatePropertyAll(t.surface), shape: floating),
    ),
  );
}
