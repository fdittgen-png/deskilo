// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 -- the Me design language's tokens (docs/design/ME_DESIGN_LANGUAGE.md §5): what the Me layer wears under the
// personal shell, and nothing a space, a workspace page or a printed report reads. The colours extend the personal
// layer's semantic table (PersonalTheme): [MeTokens.personal] is that table in Me's colours, which the Me layer's theme
// carries, so every Me page that already asks PersonalTheme.of gets Me's colours and a workspace page keeps its own.
//
// Every pair is measured, not hoped: test/features/me/kit/me_tokens_test runs the contrast audit over the text pairs, the
// component pairs, the accent gradient and the eight source hues, in both schemes.
import 'package:flutter/material.dart';

import '../../../../core/motion/motion.dart' show motionDuration;
import '../../../../core/theme/personal_theme.dart';

/// The Me layer's colours, light and dark (§5.1).
@immutable
class MeTokens extends ThemeExtension<MeTokens> {
  const MeTokens({
    required this.canvas,
    required this.surface,
    required this.subtle,
    required this.raisedInPeek,
    required this.text,
    required this.secondaryText,
    required this.accent,
    required this.accent2,
    required this.onAccent,
    required this.accentTint,
    required this.interactiveBorder,
    required this.decorativeBorder,
    required this.sourceHues,
    required this.onSource,
    required this.shadowInk,
    required this.states,
  });

  /// #4921 S9 -- nothing painted: a surface that only takes taps, a button without its own fill.
  static const Color none = Color(0x00000000);

  /// A place's stars, the one warm mark Me keeps from the places' own rating: drawn and lit (a star being chosen).
  static const Color star = Color(0xFFFFA000);
  static const Color starLit = Color(0xFFFFB300);

  static const MeTokens light = MeTokens(
    canvas: Color(0xFFF6F5FB),
    surface: Color(0xFFFFFFFF),
    subtle: Color(0xFFEFEDF8),
    raisedInPeek: Color(0xFFF6F5FB),
    text: Color(0xFF191A2E),
    secondaryText: Color(0xFF5B5E78),
    accent: Color(0xFF6D3FE0),
    accent2: Color(0xFF3454D1),
    onAccent: Color(0xFFFFFFFF),
    accentTint: Color(0xFFEFE9FF),
    interactiveBorder: Color(0xFF7D7F98),
    decorativeBorder: Color(0xFFE4E2F0),
    sourceHues: [
      Color(0xFF3454D1),
      Color(0xFF0F7B6C),
      Color(0xFFB4540A),
      Color(0xFFC2185B),
      Color(0xFF6D3FE0),
      Color(0xFF2E7D32),
      Color(0xFF8D5A00),
      Color(0xFF00737D),
    ],
    onSource: Color(0xFFFFFFFF),
    shadowInk: Color(0xFF191A2E),
    states: PersonalTheme.light,
  );

  static const MeTokens dark = MeTokens(
    canvas: Color(0xFF0E0F1A),
    surface: Color(0xFF171A2B),
    subtle: Color(0xFF20243A),
    raisedInPeek: Color(0xFF2A2F4A),
    text: Color(0xFFF2F2FA),
    secondaryText: Color(0xFFB9BCD6),
    accent: Color(0xFFB9A3FF),
    accent2: Color(0xFFA9BCFF),
    onAccent: Color(0xFF1A1240),
    accentTint: Color(0xFF2C2452),
    interactiveBorder: Color(0xFF8A8DAA),
    decorativeBorder: Color(0xFF2C3150),
    sourceHues: [
      Color(0xFF8FA6FF),
      Color(0xFF5FD3C1),
      Color(0xFFF0A85E),
      Color(0xFFF48FB1),
      Color(0xFFB9A3FF),
      Color(0xFF81C784),
      Color(0xFFE0B654),
      Color(0xFF5FD4E0),
    ],
    onSource: Color(0xFF0E0F1A),
    shadowInk: Color(0xFF000000),
    states: PersonalTheme.dark,
  );

  /// Behind everything.
  final Color canvas;

  /// Cards, the dock, the peek.
  final Color surface;

  /// A selected row, the dock's hover, chips.
  final Color subtle;

  /// A box inside the peek, which must stand out from the peek's own tone.
  final Color raisedInPeek;
  final Color text;
  final Color secondaryText;

  /// Me's own colour: focus, the selected destination, the primary action.
  final Color accent;

  /// The second stop of the accent gradient; links.
  final Color accent2;

  /// Text on the accent or on the gradient.
  final Color onAccent;

  /// The selected destination's pill, a highlighted day.
  final Color accentTint;

  /// An input's or a control's edge: 3:1 on every surface.
  final Color interactiveBorder;

  /// A card's hairline in the light scheme; decorative only.
  final Color decorativeBorder;

  /// The eight hues a business is told apart by, never alone (§5.1).
  final List<Color> sourceHues;

  /// Text and marks on a source hue.
  final Color onSource;

  /// The colour shadows are made of (light) — the dark scheme shows depth by tone.
  final Color shadowInk;

  /// The states (success, warning, danger, info and their tints), unchanged from the personal layer.
  final PersonalTheme states;

  bool get isDark => identical(this, dark) || canvas == dark.canvas;

  /// The tokens of [brightness].
  static MeTokens forBrightness(Brightness brightness) => brightness == Brightness.dark ? dark : light;

  /// The Me tokens in scope, or those of the ambient brightness.
  static MeTokens of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<MeTokens>() ?? forBrightness(theme.brightness);
  }

  /// The hue of the business [id]: stable for the id, the same on every device.
  Color sourceHueOf(String id) => sourceHues[sourceIndexOf(id)];

  /// The index into [sourceHues] of the business [id] (a stable string hash, not [String.hashCode], which may differ
  /// between runs on the web).
  static int sourceIndexOf(String id) {
    var h = 0;
    for (final unit in id.codeUnits) {
      h = (h * 31 + unit) & 0x7fffffff;
    }
    return h % 8;
  }

  /// The accent gradient, reserved for the greeting band, the primary action and the person's own avatar ring.
  LinearGradient get gradient => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, accent2],
  );

  /// The personal layer's semantic table in Me's colours: the Me layer's theme carries it, so a Me page asking
  /// PersonalTheme.of reads these.
  PersonalTheme get personal => PersonalTheme(
    canvas: canvas,
    surface: surface,
    subtle: subtle,
    text: text,
    secondaryText: secondaryText,
    primary: accent,
    onPrimary: onAccent,
    primaryTint: accentTint,
    decorativeBorder: decorativeBorder,
    interactiveBorder: interactiveBorder,
    success: states.success,
    successTint: states.successTint,
    warning: states.warning,
    warningTint: states.warningTint,
    danger: states.danger,
    dangerTint: states.dangerTint,
    info: states.info,
    infoTint: states.infoTint,
  );

  /// `(name, foreground, background)` of every text pair Me shows: 4.5:1.
  List<(String, Color, Color)> get textPairs => [
    ...personal.textPairs,
    ('text on raised-in-peek', text, raisedInPeek),
    ('secondary text on raised-in-peek', secondaryText, raisedInPeek),
    ('on accent on accent', onAccent, accent),
    ('on accent on accent2', onAccent, accent2),
    ('accent2 on surface', accent2, surface),
    for (final (i, hue) in sourceHues.indexed) ('on source on hue $i', onSource, hue),
  ];

  /// `(name, foreground, background)` of every boundary and mark: 3:1.
  List<(String, Color, Color)> get componentPairs => [
    ...personal.componentPairs,
    ('accent focus ring on surface', accent, surface),
    ('accent focus ring on canvas', accent, canvas),
    for (final (i, hue) in sourceHues.indexed) ('source hue $i on surface', hue, surface),
  ];

  /// The table is normative and whole: the copy a ThemeExtension promises is the table itself.
  @override
  MeTokens copyWith() => this;

  @override
  MeTokens lerp(MeTokens? other, double t) => other == null || t < 0.5 ? this : other;
}

/// The 4-point spacing scale (§5.3).
abstract final class MeSpace {
  /// The hairline gap: a ring's inset, a badge's vertical padding.
  static const double hair = 2;
  static const double s1 = 4;
  static const double s2 = 8;
  static const double s3 = 12;
  static const double s4 = 16;
  static const double s5 = 20;
  static const double s6 = 24;
  static const double s8 = 32;
  static const double s10 = 40;
  static const double s14 = 56;
}

/// The radii (§5.3).
abstract final class MeRadius {
  static const double control = 12;
  static const double card = 20;
  static const double panel = 28;
  static const BorderRadius controlAll = BorderRadius.all(Radius.circular(control));
  static const BorderRadius cardAll = BorderRadius.all(Radius.circular(card));
  static const BorderRadius panelAll = BorderRadius.all(Radius.circular(panel));
  static const BorderRadius pillAll = BorderRadius.all(Radius.circular(999));
}

/// The Me layer's dimensions (§4).
abstract final class MeLayout {
  /// The dock's width with labels (from 1200).
  static const double dockWidth = 232;

  /// The dock as a rail (840 to 1199).
  static const double dockCompactWidth = 88;

  /// The dock's inset from the window's edges.
  static const double dockInset = 12;

  /// The widest the canvas grows.
  static const double canvasMaxWidth = 1120;

  /// The peek, pinned from 1440.
  static const double peekWidth = 380;

  /// The command bar (⌘K): wide enough for a result and its group, narrow enough to read at a glance.
  static const double commandWidth = 560;

  /// How far the command bar sits below the window's top: the page's head stays in view behind it.
  static const double commandTop = 96;

  /// The narrowest a money pill is, so two currencies line up.
  static const double pillMinWidth = 140;

  /// Every control's hit area on touch, however it is drawn.
  static const double minTarget = 48;

  /// A destination of the rail: its icon over its label.
  static const double railItemHeight = 64;

  /// A destination of the phone's floating bar.
  static const double barItemHeight = 56;

  /// The person's avatar in a header and on the rail; on the dock's head, beside the greeting.
  static const double avatarRadius = 16;
  static const double avatarRadiusLarge = 22;
}

/// The elevation levels (§5.4): shadows in the light scheme, tones in the dark.
abstract final class MeElevation {
  /// e1: a hovered card, the dock.
  static List<BoxShadow> e1(MeTokens t) => t.isDark
      ? const []
      : [
          BoxShadow(color: t.shadowInk.withValues(alpha: 0.06), offset: const Offset(0, 1), blurRadius: 2),
          BoxShadow(color: t.shadowInk.withValues(alpha: 0.06), offset: const Offset(0, 4), blurRadius: 12),
        ];

  /// e2: the peek, a dragged item.
  static List<BoxShadow> e2(MeTokens t) => t.isDark
      ? const []
      : [BoxShadow(color: t.shadowInk.withValues(alpha: 0.10), offset: const Offset(0, 8), blurRadius: 24)];

  /// e3: the command bar, dialogs.
  static List<BoxShadow> e3(MeTokens t) => t.isDark
      ? const []
      : [BoxShadow(color: t.shadowInk.withValues(alpha: 0.16), offset: const Offset(0, 16), blurRadius: 40)];
}

/// The motion tokens (§5.5). Each goes through [motionDuration], so reduced motion makes every one zero.
abstract final class MeMotion {
  static const Duration tap = Duration(milliseconds: 90);

  /// How a thing being carried is left behind: a ghost of itself.
  static const double draggedOpacity = 0.4;
  static const Duration quick = Duration(milliseconds: 150);
  static const Duration standard = Duration(milliseconds: 240);
  static const Duration emphasis = Duration(milliseconds: 360);
  static const Duration staggerStep = Duration(milliseconds: 30);
  // not-mirrored: how many list items stagger in on entry; a look, never a bound the server holds
  static const int staggerMaxItems = 6;
  static const Duration celebrate = Duration(milliseconds: 600);

  /// How long a place is held before it can be carried to a group: a gesture's threshold, not motion, so it is the
  /// same under reduced motion (zero would make every tap a hold).
  static const Duration holdToMove = Duration(seconds: 1);

  static const Curve tapCurve = Curves.easeOut;
  static const Curve quickCurve = Curves.easeOutCubic;
  static const Curve standardCurve = Curves.easeInOutCubicEmphasized;

  /// The pill gliding to a destination, a glyph popping: a small overshoot, the playful part of Me's motion.
  static const Curve playfulCurve = Curves.easeOutBack;

  /// How much a glyph grows when hovered, focused or chosen.
  static const double liftScale = 1.12;

  static Duration tapOf(BuildContext context) => motionDuration(context, tap);
  static Duration quickOf(BuildContext context) => motionDuration(context, quick);
  static Duration standardOf(BuildContext context) => motionDuration(context, standard);
  static Duration emphasisOf(BuildContext context) => motionDuration(context, emphasis);
  static Duration celebrateOf(BuildContext context) => motionDuration(context, celebrate);
}

/// The Me layer's theme over [base]: the personal layer's derivation in Me's colours, with [MeTokens] beside it.
ThemeData meThemeFrom(ThemeData base) {
  final t = MeTokens.forBrightness(base.brightness);
  final derived = personalThemeFrom(base, tokens: t.personal);
  return derived.copyWith(extensions: [...derived.extensions.values, t]);
}

/// #4921 -- Me's type weights: the display weight of a headline (bold and round, the young voice of Me), the label
/// weight of a selected item, and the resting weight beside it.
extension MeTextWeight on TextStyle {
  TextStyle get meDisplay => copyWith(fontWeight: FontWeight.w800);
  TextStyle get meSelected => copyWith(fontWeight: FontWeight.w700);
  TextStyle get meResting => copyWith(fontWeight: FontWeight.w500);
}

/// #4921 -- a colour at no opacity: the start of a fade, never seen as itself.
Color meClear(Color c) => c.withValues(alpha: 0);
